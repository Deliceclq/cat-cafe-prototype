"""Check the Web asset manifest and static archive without invoking the editor."""
import hashlib
import importlib.util
import io
import json
from pathlib import Path
import struct
import tarfile
import tempfile
import unittest
from unittest.mock import patch

from PIL import Image

SCRIPT = Path(__file__).resolve().parents[1] / "scripts/build-godot-web.py"
spec = importlib.util.spec_from_file_location("web", SCRIPT)
web = importlib.util.module_from_spec(spec)
spec.loader.exec_module(web)


class WebArtTest(unittest.TestCase):
    def setUp(self):
        scratch = tempfile.TemporaryDirectory()
        self.addCleanup(scratch.cleanup)
        self.project = Path(scratch.name)
        self.site = self.project / "public"
        self.site.mkdir()

    def test_export_filter_and_thumbnails(self):
        preset = self.project / "export_presets.cfg"
        preset.write_text('custom_template/release=""\nexclude_filter="tests/*"\n', encoding="utf8")
        web.configure_export(self.project)
        filters = preset.read_text(encoding="utf8")
        for path in web.MOTION.values():
            self.assertIn("assets/ui/" + path + ",", filters)
        for path in web.PROFILES.values():
            self.assertNotIn(path, filters)
        ui = self.project / "assets/ui"
        # A small transparent fixture checks every channel, including invisible RGB.
        fixture = Image.new("RGBA", (60, 84), (180, 50, 10, 0))
        fixture.putpixel((15, 10), (128, 90, 20, 196))
        pictures = web.PROFILES | web.FURNITURE
        for name in [*pictures.values(), "main_menu.png"]:
            (ui / name).parent.mkdir(parents=True, exist_ok=True)
            fixture.save(ui / name)
        with patch.object(web, "PROFILE_SIZE", fixture.size):
            files = web.stage_previews(self.project, self.site)
        for key, path in pictures.items():
            data = (self.site / files[key]).read_bytes()
            digest = hashlib.sha256(data).hexdigest()[:16]
            self.assertEqual(files[key], f"{Path(path).stem}-{digest}.webp")
            with Image.open(io.BytesIO(data)) as full, Image.open(ui / path) as thumb:
                self.assertEqual(full.tobytes(), fixture.tobytes())
                self.assertEqual(thumb.size, (10, 14) if key in web.PROFILES else (15, 21))

    def test_only_full_size_lossless_motion_is_copied_verbatim(self):
        texture = self.project / "pose.ctex"
        sheet = web.MOTION["m149"]
        code = io.BytesIO()
        Image.new("RGBA", web.POSE_SIZE, (9, 32, 87, 215)).save(code, "WEBP", lossless=True)
        data = code.getvalue()
        raw = bytearray(56) + data
        raw[:4] = b"GST2"
        struct.pack_into("<II", raw, 8, *web.POSE_SIZE)
        struct.pack_into("<HH", raw, 40, *web.POSE_SIZE)
        struct.pack_into("<I", raw, 52, len(data))
        with patch.object(web, "imported_texture", return_value=texture):
            texture.write_bytes(raw)
            name = web.copy_sheet(self.project, self.site, sheet)
            self.assertEqual((self.site / name).read_bytes(), data)
            for offset, replacement in [(40, b"\x01"), (44, b"\x01"), (68, b"VP8 ")]:
                corrupt = raw.copy()
                corrupt[offset:offset + len(replacement)] = replacement
                texture.write_bytes(corrupt)
                with self.assertRaises(ValueError):
                    web.copy_sheet(self.project, self.site, sheet)

    def test_mobile_manifest_and_archive(self):
        page = (web.ROOT / "web/shell.html").read_text(encoding="utf8")
        config = {"fileSizes": {"game.wasm": 1, "game.pck": 1}}
        page = page.replace("$GODOT_CONFIG", json.dumps(config)).replace("$GODOT_URL", "game.js")
        (self.site / "game.html").write_text(page, encoding="utf8")
        for suffix in (".pck", ".wasm", ".js", ".audio.worklet.js", ".audio.position.worklet.js"):
            (self.site / ("game" + suffix)).write_bytes(b"x")
        (self.site / "stale.webp").write_bytes(b"x")
        previews = {key: web.write_webp(self.site, Path(path).stem, b"x")
                    for key, path in (web.PROFILES | web.FURNITURE | {"cover": "welcome"}).items()}

        def copy_sheet(project, site, path, mobile=False):
            return web.write_webp(site, Path(path).stem, b"x")

        archive = self.project / "site.tar.gz"
        with patch.object(web, "copy_sheet", copy_sheet), patch.object(web, "verify_engine"):
            web.finalize(web.ROOT, self.site, "game", archive, mobile_art=True, previews=previews)
        html = (self.site / "index.html").read_text(encoding="utf8")
        cfg, _ = json.JSONDecoder().raw_decode(html.split("const config = ", 1)[1])
        assets = cfg["motionFiles"]
        self.assertEqual(set(assets), {f"m{i}" for i in range(150)} | {f"p{i}" for i in range(10)})
        self.assertEqual(set(cfg["houseFiles"]), {"bed", "cat_tree", "litter_box"})
        for key, name in assets.items():
            stem = "pose" if key.startswith("m") else "profile"
            self.assertRegex(name, rf"^{stem}-{key[1:]}-[0-9a-f]{{16}}\.webp$")
        with tarfile.open(archive) as package:
            names = [name for name in package.getnames() if name.endswith(".webp")]
        expected = ["cat-cafe/" + item.name for item in self.site.glob("*.webp") if item.name != "stale.webp"]
        self.assertCountEqual(names, expected)


if __name__ == "__main__":
    unittest.main()
