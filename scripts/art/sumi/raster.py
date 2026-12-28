"""Offline orthographic rest-coordinate rasterizer for Sumi.

Requires NumPy and a C++ compiler on the art workstation only. The first draw
compiles raster.cpp into a temporary cache. For a manual build in this folder:
  Linux:  c++ -O3 -std=c++14 -fPIC -shared raster.cpp -o raster.so
  Windows x64 VS Developer Prompt:  cl /O2 /MT /LD raster.cpp /Fe:raster.dll
"""
import ctypes as ct
from functools import lru_cache
import hashlib
import operator
import os
from pathlib import Path
import platform
import secrets
import shutil
import subprocess
import tempfile

import numpy as np


def _msvc_env():
    if shutil.which("cl") and os.environ.get("INCLUDE"):
        return os.environ.copy()
    vswhere = Path(os.environ["ProgramFiles(x86)"]) / "Microsoft Visual Studio/Installer/vswhere.exe"
    if not vswhere.is_file():
        raise RuntimeError("Install Visual Studio C++ build tools with the Windows SDK.")
    installation = subprocess.check_output([
        str(vswhere), "-latest", "-products", "*", "-requires",
        "Microsoft.VisualStudio.Component.VC.Tools.x86.x64", "-property", "installationPath", "-utf8",
    ], encoding="utf-8").strip()
    if not installation:
        raise RuntimeError("Visual Studio x64 C++ tools not found.")
    env = subprocess.check_output(
        ["cmd.exe", "/d", "/u", "/c", "vcvars64.bat >nul && set"],
        cwd=Path(installation) / "VC/Auxiliary/Build", encoding="utf-16le")
    return dict(line.split("=", 1) for line in env.splitlines()
                if "=" in line and not line.startswith("="))


def _compile(source, library):
    # Compile away from the destination so parallel workers never load a partial file.
    # Inherit the cache ACL; an owner-only Windows temp directory can block
    # subprocesses running under a restricted token.
    work = library.parent / secrets.token_hex(12)
    work.mkdir()
    try:
        if os.name == "nt":
            env = _msvc_env()
            path = next(value for key, value in env.items() if key.upper() == "PATH")
            compiler = shutil.which("cl.exe", path=path)
            if not compiler:
                raise RuntimeError("Unable to find cl.exe in the Visual Studio environment.")
            subprocess.run([compiler, "/nologo", "/O2", "/MT", "/LD", str(source),
                            "/Fe:" + library.name], cwd=work, env=env, check=True)
        else:
            shared = "-dynamiclib" if platform.system() == "Darwin" else "-shared"
            subprocess.run([os.environ.get("CXX", "c++"), "-O3", "-std=c++14", "-fPIC",
                            shared, str(source), "-o", library.name], cwd=work, check=True)
        try:
            (work / library.name).replace(library)
        except PermissionError:  # Another worker already loaded the DLL on Windows.
            if not library.is_file():
                raise
    finally:
        shutil.rmtree(work)


@lru_cache(maxsize=1)
def _native():
    source = Path(__file__).resolve().with_suffix(".cpp")
    key = hashlib.sha256(source.read_bytes()).hexdigest()[:20]
    suffix = ".dll" if os.name == "nt" else ".so"
    cache = Path(tempfile.gettempdir()) / ("sumi-raster-x64" if os.name == "nt"
                                           else f"sumi-raster-{os.getuid()}")
    cache.mkdir(mode=0o777 if os.name == "nt" else 0o700, exist_ok=True)
    if os.name != "nt":
        info = cache.lstat()
        if cache.is_symlink() or info.st_uid != os.getuid() or info.st_mode & 0o077:
            raise PermissionError(f"Expected a private cache directory at {cache}")
    library = cache / f"raster-{platform.machine()}-{key}{suffix}"
    if not library.is_file():
        _compile(source, library)
    fn = ct.CDLL(str(library)).rasterize
    fn.argtypes = [ct.c_void_p, ct.c_void_p, ct.c_void_p, ct.c_size_t,
                   ct.c_int, ct.c_int, ct.c_void_p, ct.c_void_p]
    fn.restype = None
    return fn


def draw(vertices, faces, rest, width, height):
    """Sample at (x+.5, y+.5) from the top left. Larger z is closer.

    vertices and rest are Nx3, faces are Mx3 zero-based triangle indices.
    Returns a boolean coverage mask and float32 interpolated rest coordinates
    (height, width, 3). Uncovered pixels have zero coordinates.
    """
    width, height = operator.index(width), operator.index(height)
    if not (0 < width <= 2**31-1 and 0 < height <= 2**31-1):
        raise ValueError("Expected positive int32 image dimensions")
    vertices = np.require(vertices, np.float32, ["C", "A"])
    rest = np.require(rest, np.float32, ["C", "A"])
    faces = np.asarray(faces)
    if vertices.ndim != 2 or vertices.shape[1] != 3 or rest.shape != vertices.shape:
        raise ValueError("Expected Nx3 projected and rest vertices")
    if faces.ndim != 2 or faces.shape[1] != 3 or faces.dtype.kind not in "iu":
        raise ValueError("Expected Mx3 integer faces")
    if faces.size and (faces.min() < 0 or faces.max() >= min(len(vertices), 2**31)):
        raise IndexError("Invalid triangle vertex index")
    faces = np.require(faces, np.int32, ["C", "A"])
    depth = np.full((height, width), -np.inf, np.float32)
    xyz = np.zeros((height, width, 3), np.float32)
    _native()(vertices.ctypes.data, faces.ctypes.data, rest.ctypes.data, len(faces),
              width, height, depth.ctypes.data, xyz.ctypes.data)
    return np.isfinite(depth), xyz
