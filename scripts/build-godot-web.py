"""Create an optimized Godot Web site from a clean checkout. Python 3.10+."""
import argparse
import gzip
import hashlib
import io
import json
from pathlib import Path
import re
import shutil
import struct
import subprocess
import tarfile
import tempfile
import zipfile

ROOT = Path(__file__).resolve().parents[1] / "godot-game"
ENGINE_DIR = Path(__file__).resolve().parent / "godot-web"
TEMPLATE = ENGINE_DIR / "cat-cafe-4.8-web.zip"
ROOMS = {"cafe": "cafe.png", "house": "cattery.png"}
MOTION = {f"m{i}": f"cat_roster/poses/pose-{i}.png" for i in range(30 * 5)}
POSE_SIZE = (1760, 1936)
IDLE = {f"i{i}": f"cat_roster/idle/idle-{i}.png" for i in range(len(MOTION))}
IDLE_SIZE = (1536, 1792)
PROFILE_PAGES = [f"cat_roster/profiles/profile-{i}.png" for i in range(10)]
PROFILE_SIZE = (1920, 2688)
PORTRAITS = {f"p{i}": f"profile-{i}" for i in range(len(MOTION))}
STARTERS = {0, 16, 5}  # Ordinary Shorthair, good Ragdoll, ordinary Orange
KINDS = ("bed", "litter_box", "cat_tree", "coffee_table", "window", "plant")
FURNITURE = {kind + suffix: f"room_furniture/{kind}{suffix}.png"
             for kind in KINDS for suffix in ("", "_90", "_180", "_270")}


def configure_export(project):
    # Only change the scratch project's release preset. A normal F5 or export
    # from the editor continues to use the developer's installed engine.
    expected = (ENGINE_DIR / "template.sha256").read_text(encoding="ascii").strip()
    if hashlib.sha256(TEMPLATE.read_bytes()).hexdigest() != expected:
        raise ValueError("Unexpected Godot template. Check scripts/godot-web/README.md")
    preset = project / "export_presets.cfg"
    text = preset.read_text(encoding="utf-8")
    if text.count('custom_template/release=""') != 1 or text.count('exclude_filter="') != 1:
        raise ValueError("Unexpected Web preset. Check custom template and exclusions.")
    extra = ",".join("assets/ui/" + path for path in (*ROOMS.values(), *MOTION.values(), *IDLE.values()))
    text = text.replace('exclude_filter="', f'exclude_filter="{extra},')
    text = text.replace('custom_template/release=""', f'custom_template/release="{TEMPLATE.as_posix()}"')
    preset.write_text(text, encoding="utf-8")


def verify_engine(wasm):
    # Catch an editor upgrade silently reverting to the full export template.
    with zipfile.ZipFile(TEMPLATE) as template:
        if wasm != template.read("godot.wasm") or not wasm.startswith(b"\x00asm\x01\x00\x00\x00"):
            raise ValueError("Export does not contain the project's single-thread Web engine")
    compressed = len(gzip.compress(wasm, compresslevel=6, mtime=0))
    print(f"Godot Web: {len(wasm)} bytes, {compressed} bytes with gzip -6", flush=True)
    if compressed > 6_500_000:
        raise ValueError("Godot Web exceeds the compressed engine budget of 6.5 MB")


def write_webp(site, stem, webp):
    name = f"{stem}-{hashlib.sha256(webp).hexdigest()[:16]}.webp"
    (site / name).write_bytes(webp)
    return name


def lossless_preview(site, stem, image, method):
    from PIL import Image
    output = io.BytesIO()
    image.save(output, "WEBP", lossless=True, exact=True, method=method, quality=100)
    data = output.getvalue()
    if len(data) > 2 * 1024 * 1024:
        raise ValueError(f"{stem}: exceeds the WebArt download limit")
    with Image.open(io.BytesIO(data)) as decoded:
        if (data[12:16] != b"VP8L" or decoded.size != image.size or
                decoded.convert("RGBA").tobytes() != image.tobytes()):
            raise ValueError(f"Lossless preview source mismatch: {stem}")
    return write_webp(site, stem, data)


def portrait_layers(sheet, slot):
    # Match scripts/art/sumi/bake.py. Copy, don't blend, so even the RGB under
    # transparent pixels survives. Each portrait keeps its own coat and eyes.
    from PIL import Image
    row, column = divmod(slot, 5)
    portrait = Image.new("RGBA", (384, 896))
    for layer in range(2):
        x, y = column * 384, row * 384 + layer * 1152
        portrait.paste(sheet.crop((x, y, x + 384, y + 384)), (0, layer * 384))
    x, y = column * 192, 2304 + row * 128
    portrait.paste(sheet.crop((x, y, x + 192, y + 128)), (0, 768))
    return portrait


def stage_lift_art(project):
    """Place each coat's lift parts in the spare slots of its own mobile sheet."""
    from PIL import Image
    ui = project / "assets/ui"
    source = ui / "cat_roster/lift.png"
    with Image.open(source) as art:
        if art.mode != "RGBA" or art.size != (1600, 2304):
            raise ValueError("Rebuild the lift artwork with scripts/art/cat-lift.cjs")

        def tile(index):
            x, y = index % 10 * 160, index // 10 * 144
            return art.crop((x, y, x + 160, y + 144))

        hand, tint = tile(150), tile(151)
        for key, filename in MOTION.items():
            target = ui / filename
            with Image.open(target) as image:
                if image.size != POSE_SIZE or image.mode != "RGBA":
                    raise ValueError(f"{target.name}: unexpected room animation format")
                # Slots 0-63 belong to existing poses; never overwrite a new frame.
                if any(image.crop((1440, y, 1760, y + 144)).getbbox() for y in (720, 1584)):
                    raise ValueError(f"{target.name}: lift slots already in use")
                image.paste(tile(int(key[1:])), (1440, 720))
                image.paste(hand, (1600, 720))
                image.paste(tint, (1440, 1584))
                image.save(target, compress_level=1)
    # Only the scratch project is changed. The desktop game uses the full atlas.
    source.unlink()
    source.with_suffix(".png.import").unlink()


def stage_fixed_art(project):
    """Bound fixed-size decorations in the mobile pack to their on-screen needs."""
    from PIL import Image
    # The roster is 720x620. Allow room for the panorama's 1.35x maximum zoom
    # on both fortune sprites, which draw at 96x108 and 62x43 before zooming.
    for asset, bounds in (("flat_hud/window.png", (720, 620)),
                          ("fortune/maneki_cat.png", (156, 174)),
                          ("fortune/tutorial_arrow.png", (96, 68))):
        path = project / "assets/ui" / asset
        with Image.open(path) as source:
            image = source.convert("RGBA")
        # The 2x flat window scales by an exact factor of two. Box filtering
        # keeps its solid colours clean and avoids ringing around the line art.
        if asset == "flat_hud/window.png":
            image = image.resize(bounds, Image.Resampling.BOX)
            meta = path.with_suffix(".png.import")
            text = meta.read_text(encoding="utf-8")
            meta.write_text(text.replace("mipmaps/generate=true", "mipmaps/generate=false"), encoding="utf-8")
        else:
            image.thumbnail(bounds, Image.Resampling.LANCZOS)
        image.save(path)


def stage_previews(project, site):
    # Keep all thumbnails in the scratch project. Only the three starting
    # portraits also ship in full size for an immediate first roster.
    from PIL import Image
    ui = project / "assets/ui"
    starters = ui / "cat_roster/starters"
    starters.mkdir(parents=True, exist_ok=True)
    files = {}
    for page, image in enumerate(PROFILE_PAGES):
        path = ui / image
        with Image.open(path) as original:
            if original.size != PROFILE_SIZE or original.mode != "RGBA":
                raise ValueError(f"{image}: expected an RGBA profile sheet of size {PROFILE_SIZE}")
            for slot in range(15):
                index = page * 15 + slot
                key = f"p{index}"
                portrait = portrait_layers(original, slot)
                files[key] = lossless_preview(site, PORTRAITS[key], portrait, 3)
                if index in STARTERS:
                    portrait.save(starters / f"cat-{index}.png")
            thumb = original.resize((original.width // 6, original.height // 6), Image.Resampling.LANCZOS)
        thumb.save(path)
    for key, image in FURNITURE.items():
        path = ui / image
        with Image.open(path) as original:
            full = original.convert("RGBA")
        files[key] = lossless_preview(site, path.stem, full, 3)
        # Keep every direction usable on the first tap, before its HD sprite
        # arrives. Restrict the palette only on the embedded thumbnails.
        thumb = full.resize((full.width // 4, full.height // 4), Image.Resampling.LANCZOS)
        if key not in KINDS:
            thumb = thumb.quantize(colors=128, method=Image.Quantize.FASTOCTREE,
                                   dither=Image.Dither.NONE).convert("RGBA")
            # This placeholder is already close to the displayed size.
            # WebArt builds a fresh mip chain when it receives the full view.
            meta = path.with_suffix(".png.import")
            text = meta.read_text(encoding="utf-8")
            meta.write_text(text.replace("mipmaps/generate=true", "mipmaps/generate=false"), encoding="utf-8")
        thumb.save(path)
    # This tiny poster can paint before the engine script arrives. The actual
    # login screen keeps its full 792 x 1408 texture and native Godot controls.
    with Image.open(ui / "main_menu.png") as cover:
        poster = io.BytesIO()
        cover.resize((360, 640), Image.Resampling.LANCZOS).save(poster, "WEBP", quality=72, method=6)
        files["cover"] = write_webp(site, "welcome", poster.getvalue())
    return files


def mobile_login_art(project, godot, tmp):
    # Only change the staged copy. The title is fixed, unlike the two panoramas.
    script = Path(__file__).resolve().parent / "art/web-login.gd"
    login = project / "assets/ui/main_menu.png"
    reduced = Path(tmp) / "mobile-login.png"
    subprocess.run([godot, "--headless", "--path", tmp, "--script", str(script),
                    "--", str(login), str(reduced)], check=True)
    reduced.replace(login)
    meta = login.with_suffix(".png.import")
    text = meta.read_text(encoding="utf-8")
    for key, value in (("compress/mode", "1"), ("compress/lossy_quality", "0.94"),
                       ("mipmaps/generate", "false")):
        text, count = re.subn(rf"^{re.escape(key)}=.*$", f"{key}={value}", text, flags=re.MULTILINE)
        if count != 1:
            raise ValueError(f"Expected one {key} setting in {meta.name}")
    meta.write_text(text, encoding="utf-8")


def compact_texture(path):
    # Re-encode the embedded WebPs in the scratch project's Godot 4.8 texture.
    # Keep the header and every mip level, including RGB under transparent pixels.
    from PIL import Image
    raw = path.read_bytes()
    if raw[:4] != b"GST2" or raw[64:72] != b"WEBPVP8L":
        raise ValueError(f"Expected a lossless WebP texture in {path.name}")
    result = bytearray(raw[:52])
    pos = 52
    levels = struct.unpack_from("<I", raw, 44)[0] + 1
    for _ in range(levels):
        size = struct.unpack_from("<I", raw, pos)[0]
        stream = raw[pos + 4:pos + 4 + size]
        pos += 4 + size
        if len(stream) != size or stream[12:16] != b"VP8L":
            raise ValueError(f"Unexpected mip format in {path.name}")
        if size > 4096:
            with Image.open(io.BytesIO(stream)) as source:
                output = io.BytesIO()
                source.save(output, "WEBP", lossless=True, exact=True, method=6, quality=100)
                if output.tell() < size:
                    candidate = output.getvalue()
                    with Image.open(io.BytesIO(candidate)) as decoded:
                        if (decoded.size != source.size or
                                decoded.convert("RGBA").tobytes() != source.convert("RGBA").tobytes()):
                            raise ValueError(f"RGBA mismatch in {path.name}")
                    stream = candidate
        result.extend(struct.pack("<I", len(stream)))
        result.extend(stream)
    if pos != len(raw):
        raise ValueError(f"Unexpected data after mip levels in {path.name}")
    if len(result) < len(raw):
        path.write_bytes(result)
    return len(raw) - len(result)


def imported_texture(project, source):
    meta = source.with_suffix(".png.import").read_text(encoding="utf-8")
    imported = re.search(r'^path="res://([^"]+\.ctex)"', meta, re.MULTILINE)[1]
    return project / imported


def compact_atlases(project):
    ui = project / "assets/ui"
    # The external pose sheets are already lossless single-level WebPs.
    saved = sum(compact_texture(imported_texture(project, ui / path)) for path in PROFILE_PAGES)
    for folder in ("flat_hud", "cafe_guests", "room_furniture"):
        for source in sorted((ui / folder).glob("*.png")):
            saved += compact_texture(imported_texture(project, source))
    print(f"Lossless texture compression saved {saved} bytes", flush=True)


def copy_sheet(project, site, image, mobile_art=False):
    # Take the imported VP8L bitstream as-is, including its alpha and color data.
    # Guard against format changes and accidental lossy reimports.
    source = project / "assets/ui" / image
    raw = imported_texture(project, source).read_bytes()
    if (raw[:4] != b"GST2" or raw[56:60] != b"RIFF" or raw[64:72] != b"WEBPVP8L"
            or struct.unpack_from("<I", raw, 52)[0] != len(raw) - 56
            or struct.unpack_from("<I", raw, 60)[0] != len(raw) - 64):
        raise ValueError(f"{image}: expected one lossless WebP in Godot 4.8 CTEX")
    room = image in ROOMS.values()
    expected = (2816, 1584) if room else IDLE_SIZE if image in IDLE.values() else POSE_SIZE
    if (struct.unpack_from("<II", raw, 8) != expected or
            struct.unpack_from("<HHI", raw, 40) != (*expected, 0)):
        raise ValueError(f"{image}: expected a single level of size {expected}")
    webp = raw[56:]
    if not room and len(webp) > 2 * 1024 * 1024:
        raise ValueError(f"{image}: exceeds the scene motion download limit")
    if mobile_art:
        from PIL import Image
        # Keep the original 16:9 composition and the 1280px viewport height.
        with Image.open(io.BytesIO(webp)) as scene:
            output = io.BytesIO()
            scene.resize((2304, 1296), Image.Resampling.LANCZOS).save(
                output, "WEBP", quality=93, method=6)
            webp = output.getvalue()
        if webp[12:16] != b"VP8 " or len(webp) > 800_000:
            raise ValueError(f"{image}: unexpected mobile WebP format or size")
    return write_webp(site, source.stem, webp)


def finalize(project, site, game, archive=None, mobile_login=False, mobile_art=False, previews=None):
    rooms = {key: copy_sheet(project, site, image, mobile_art) for key, image in ROOMS.items()}
    motion = {key: copy_sheet(project, site, image) for key, image in (MOTION | IDLE).items()}
    previews = previews or {}
    page = site / f"{game}.html"
    html = page.read_text(encoding="utf-8")
    prefix = "const config = "
    start = html.index(prefix) + len(prefix)
    cfg, length = json.JSONDecoder().raw_decode(html[start:])
    # A new gameplay build must not invalidate an unchanged engine download.
    runtime = [".wasm", ".js", ".audio.worklet.js", ".audio.position.worklet.js"]
    digest = hashlib.sha256()
    for suffix in runtime:
        content = (site / (game + suffix)).read_bytes()
        if suffix == ".wasm":
            verify_engine(content)
        digest.update(content)
    engine = "engine-" + digest.hexdigest()[:16]
    for suffix in runtime:
        (site / (game + suffix)).replace(site / (engine + suffix))
    cfg["executable"] = engine
    cfg["mainPack"] = game + ".pck"
    cfg["motionFiles"] = motion.copy()
    if previews:
        cfg["motionFiles"].update({key: previews[key] for key in PORTRAITS})
        cfg["houseFiles"] = {key: previews[key] for key in FURNITURE}
    sizes = cfg["fileSizes"]
    sizes[engine + ".wasm"] = sizes.pop(game + ".wasm")
    if archive:
        # Static servers may not compress application/wasm. Keep the original
        # for older WebViews and use native client decompression when available.
        compressed = site / (engine + ".wasm.gz")
        with gzip.GzipFile(str(compressed), "wb", compresslevel=9, mtime=0) as output:
            output.write((site / (engine + ".wasm")).read_bytes())
        cfg["compressedWasmSize"] = compressed.stat().st_size
    html = html[:start] + json.dumps(cfg, separators=(",", ":")) + html[start + length:]
    html = html.replace(f'src="{game}.js"', f'src="{engine}.js"')
    html = html.replace("const roomFiles = null;", f"const roomFiles = {json.dumps(rooms)};")
    html = html.replace("<!-- cafe-preload -->",
                        f'<link rel="preload" href="{rooms["cafe"]}" as="fetch" crossorigin="anonymous">')
    if previews:
        html = html.replace('<img src="./paw.png" alt="">', '')
        html = html.replace('id="loader"', f'id="loader" class="illustrated" style="background-image:url({previews["cover"]})"')
    external = [*rooms.values(), *motion.values(), *previews.values()]
    if f'src="{engine}.js"' not in html or not all(name in html for name in external):
        raise ValueError("The web shell no longer matches the release configuration")
    budget = 4_000_000 if mobile_art else 9_000_000 if mobile_login else 15_000_000
    if (site / cfg["mainPack"]).stat().st_size > budget:
        raise ValueError(f"Startup pack exceeds {budget} bytes. Check login artwork and room exclusions.")
    (site / "index.html").write_text(html, encoding="utf-8")
    if page.name != "index.html":
        page.unlink()
    icon = project / "assets/ui/scene_badges/coin.png"
    if mobile_art:
        from PIL import Image
        with Image.open(icon) as src:
            src.thumbnail((64, 64), Image.Resampling.LANCZOS)
            src.save(site / "paw.png", optimize=True)
    else:
        shutil.copyfile(icon, site / "paw.png")
    shutil.copyfile(project / "assets/fonts/OFL.txt", site / "OFL.txt")
    shutil.copyfile(project / "web/NOTICE.txt", site / "NOTICE.txt")
    print(f"Engine {engine}, startup pack {cfg['mainPack']} ({sizes[cfg['mainPack']]} bytes), rooms {rooms}")
    if archive:
        if '"compressedWasmSize"' not in html or 'config.compressedWasmSize' not in html:
            raise ValueError("The Web shell does not support precompressed engines")
        # Only include files produced for this build, even in a reused site directory.
        names = ["index.html", cfg["mainPack"], "paw.png", "OFL.txt", "NOTICE.txt",
                 *external, compressed.name, *(engine + suffix for suffix in runtime)]
        archive.parent.mkdir(parents=True, exist_ok=True)
        with tarfile.open(str(archive), "w:gz", format=tarfile.USTAR_FORMAT) as package:
            for name in names:
                file = site / name
                info = tarfile.TarInfo("cat-cafe/" + name)
                info.size = file.stat().st_size
                info.mode = 0o644
                info.mtime = int(file.stat().st_mtime)
                with file.open("rb") as source:
                    package.addfile(info, source)
        print(f"Static site: {archive}, SHA256 {hashlib.sha256(archive.read_bytes()).hexdigest()}")


def build(godot, site, game, archive=None, mobile_login=False, mobile_art=False):
    if not re.fullmatch(r"[a-zA-Z0-9_-]+", game):
        raise ValueError("Expected a file stem")
    site.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix="cat-web-") as tmp:
        project = Path(tmp) / "project"
        shutil.copytree(ROOT, project, ignore=shutil.ignore_patterns(".godot", "*.tmp"))
        if mobile_art or mobile_login:
            mobile_login_art(project, godot, tmp)
        if mobile_art:
            stage_lift_art(project)
            stage_fixed_art(project)
        previews = stage_previews(project, site) if mobile_art else {}
        configure_export(project)
        cmd = [godot, "--headless", "--path", str(project)]
        subprocess.run(cmd + ["--import", "--quit"], check=True)
        if mobile_art:
            compact_atlases(project)
        subprocess.run(cmd + ["--export-release", "Web", str(site / (game + ".html"))], check=True)
        finalize(project, site, game, archive, mobile_login, mobile_art, previews)


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--godot", default="godot")
    parser.add_argument("--output", type=Path, default=Path("build/web/site"))
    parser.add_argument("--name", default="index")
    parser.add_argument("--mobile-login", action="store_true",
                        help="Encode only the fixed 792x1408 login art as a high-quality lossy WebP")
    parser.add_argument("--mobile-art", action="store_true",
                        help="Optimize the login, both panoramas and lossless sprite sheets (requires Pillow)")
    parser.add_argument("--static-archive", type=Path, metavar="FILE.tar.gz",
                        help="Also package cat-cafe/ for static hosting without server compression")
    args = parser.parse_args()
    build(args.godot, args.output.resolve(), args.name, args.static_archive, args.mobile_login, args.mobile_art)
