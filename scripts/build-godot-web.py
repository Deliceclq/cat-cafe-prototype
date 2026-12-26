"""Create an optimized Godot Web site from a clean checkout. Python 3.10+."""
import argparse
import hashlib
import json
from pathlib import Path
import re
import shutil
import struct
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1] / "godot-game"
ROOMS = {"cafe": "cafe.png", "house": "cattery.png"}


def copy_room(project, site, image):
    # Take the imported VP8L bitstream as-is, including its alpha and color data.
    # Guard against format changes and accidental lossy reimports.
    source = project / "assets/ui" / image
    meta = source.with_suffix(".png.import").read_text(encoding="utf-8")
    imported = re.search(r'^path="res://([^"]+\.ctex)"', meta, re.MULTILINE)[1]
    raw = (project / imported).read_bytes()
    if (raw[:4] != b"GST2" or raw[56:60] != b"RIFF" or raw[64:72] != b"WEBPVP8L"
            or struct.unpack_from("<I", raw, 52)[0] != len(raw) - 56
            or struct.unpack_from("<II", raw, 8) != (2816, 1584)):
        raise ValueError(f"{image}: expected one full-size lossless WebP in Godot 4.8 CTEX")
    webp = raw[56:]
    name = f"{source.stem}-{hashlib.sha256(webp).hexdigest()[:16]}.webp"
    (site / name).write_bytes(webp)
    return name


def finalize(project, site, game):
    rooms = {key: copy_room(project, site, image) for key, image in ROOMS.items()}
    page = site / f"{game}.html"
    html = page.read_text(encoding="utf-8")
    prefix = "const config = "
    start = html.index(prefix) + len(prefix)
    cfg, length = json.JSONDecoder().raw_decode(html[start:])
    # A new gameplay build must not invalidate an unchanged engine download.
    runtime = [".wasm", ".js", ".audio.worklet.js", ".audio.position.worklet.js"]
    digest = hashlib.sha256()
    for suffix in runtime:
        digest.update((site / (game + suffix)).read_bytes())
    engine = "engine-" + digest.hexdigest()[:16]
    for suffix in runtime:
        (site / (game + suffix)).replace(site / (engine + suffix))
    cfg["executable"] = engine
    cfg["mainPack"] = game + ".pck"
    sizes = cfg["fileSizes"]
    sizes[engine + ".wasm"] = sizes.pop(game + ".wasm")
    html = html[:start] + json.dumps(cfg, separators=(",", ":")) + html[start + length:]
    html = html.replace(f'src="{game}.js"', f'src="{engine}.js"')
    html = html.replace("const roomFiles = null;", f"const roomFiles = {json.dumps(rooms)};")
    if f'src="{engine}.js"' not in html or not all(name in html for name in rooms.values()):
        raise ValueError("The web shell no longer matches the release configuration")
    if (site / cfg["mainPack"]).stat().st_size > 15_000_000:
        raise ValueError("Unexpected startup pack size. Check old badges and room exclusions.")
    (site / "index.html").write_text(html, encoding="utf-8")
    if page.name != "index.html":
        page.unlink()
    shutil.copyfile(project / "assets/ui/scene_badges/coin.png", site / "paw.png")
    shutil.copyfile(project / "assets/fonts/OFL.txt", site / "OFL.txt")
    shutil.copyfile(project / "web/NOTICE.txt", site / "NOTICE.txt")
    print(f"Engine {engine}, startup pack {cfg['mainPack']} ({sizes[cfg['mainPack']]} bytes), rooms {rooms}")


def build(godot, site, game):
    if not re.fullmatch(r"[a-zA-Z0-9_-]+", game):
        raise ValueError("Expected a file stem")
    site.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix="cat-web-") as tmp:
        project = Path(tmp) / "project"
        shutil.copytree(ROOT, project, ignore=shutil.ignore_patterns(".godot", "*.tmp"))
        # Ordinary editor exports stay self-contained. Only this temporary
        # project refers to the separately hosted panoramas.
        preset = project / "export_presets.cfg"
        text = preset.read_text(encoding="utf-8")
        extra = ",".join("assets/ui/" + path for path in ROOMS.values())
        preset.write_text(text.replace('exclude_filter="', f'exclude_filter="{extra},'), encoding="utf-8")
        cmd = [godot, "--headless", "--path", str(project)]
        subprocess.run(cmd + ["--import", "--quit"], check=True)
        subprocess.run(cmd + ["--export-release", "Web", str(site / (game + ".html"))], check=True)
        finalize(project, site, game)


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--godot", default="godot")
    parser.add_argument("--output", type=Path, default=Path("build/web/site"))
    parser.add_argument("--name", default="index")
    args = parser.parse_args()
    build(args.godot, args.output.resolve(), args.name)
