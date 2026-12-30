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
        for path in (web.MOTION | web.IDLE).values():
            self.assertIn("assets/ui/" + path + ",", filters)
        for path in web.PROFILE_PAGES:
            self.assertNotIn(path, filters)
        self.assertNotIn("cat_roster/starters", filters)
        ui = self.project / "assets/ui"
        # A small transparent fixture checks every channel, including invisible RGB.
        fixture = Image.new("RGBA", (60, 84), (180, 50, 10, 0))
        fixture.putpixel((15, 10), (128, 90, 20, 196))
        for name in [*web.FURNITURE.values(), "main_menu.png"]:
            (ui / name).parent.mkdir(parents=True, exist_ok=True)
            fixture.save(ui / name)
            (ui / name).with_suffix(".png.import").write_text("mipmaps/generate=true\n", encoding="utf8")
        # Exercise each column, row and the tier boundary with distinct pixels
        # at opposite edges of the body, rare colour and odd-eye layers.
        pages = web.PROFILE_PAGES[:2]
        for page, name in enumerate(pages):
            sheet = Image.new("RGBA", (1920, 2688))
            for slot in range(15):
                index = 15 * page + slot
                x, y = slot % 5, slot // 5
                sheet.putpixel((384*x, 384*y), (index, 34, 76, 0))
                sheet.putpixel((384*x+383, 1152+384*y+383), (index, 96, 187, 168))
                sheet.putpixel((192*x+191, 2304+128*y+127), (index, 29, 44, 255))
            (ui / name).parent.mkdir(parents=True, exist_ok=True)
            sheet.save(ui / name)
        with patch.object(web, "PROFILE_PAGES", pages):
            files = web.stage_previews(self.project, self.site)
        for key, path in web.FURNITURE.items():
            data = (self.site / files[key]).read_bytes()
            digest = hashlib.sha256(data).hexdigest()[:16]
            self.assertEqual(files[key], f"{Path(path).stem}-{digest}.webp")
            with Image.open(io.BytesIO(data)) as full, Image.open(ui / path) as thumb:
                self.assertEqual(full.tobytes(), fixture.tobytes())
                self.assertEqual(thumb.size, (15, 21))
            meta = (ui / path).with_suffix(".png.import").read_text(encoding="utf8")
            self.assertEqual("mipmaps/generate=true" in meta, key in web.KINDS)
        for page in pages:
            with Image.open(ui / page) as thumb:
                self.assertEqual(thumb.size, (320, 448))
        starters = ui / "cat_roster/starters"
        self.assertEqual({path.name for path in starters.glob("*.png")}, {"cat-0.png", "cat-16.png", "cat-5.png"})
        for index in range(30):
            name = files[f"p{index}"]
            data = (self.site / name).read_bytes()
            self.assertEqual(name, f"profile-{index}-{hashlib.sha256(data).hexdigest()[:16]}.webp")
            with Image.open(io.BytesIO(data)) as full:
                self.assertEqual(full.size, (384, 896))
                self.assertEqual(full.getpixel((0, 0)), (index, 34, 76, 0))
                self.assertEqual(full.getpixel((383, 767)), (index, 96, 187, 168))
                self.assertEqual(full.getpixel((191, 895)), (index, 29, 44, 255))
                self.assertIsNone(full.crop((192, 768, 384, 896)).getbbox())
                if index in web.STARTERS:
                    with Image.open(starters / f"cat-{index}.png") as local:
                        self.assertEqual(local.size, full.size)
                        self.assertEqual(local.tobytes(), full.tobytes())

    def test_fixed_mobile_art_covers_display_size(self):
        ui = self.project / "assets/ui"
        sizes = {"flat_hud/window.png": (720, 620), "fortune/maneki_cat.png": (130, 146),
                 "fortune/tutorial_arrow.png": (84, 59)}
        for asset in sizes:
            (ui / asset).parent.mkdir(exist_ok=True, parents=True)
            (ui / asset).write_bytes((web.ROOT / "assets/ui" / asset).read_bytes())
        meta = ui / "flat_hud/window.png.import"
        meta.write_text("mipmaps/generate=true\n", encoding="utf8")
        web.stage_fixed_art(self.project)
        self.assertIn("mipmaps/generate=false", meta.read_text(encoding="utf8"))
        for asset, (width, height) in sizes.items():
            with Image.open(ui / asset) as mobile, Image.open(web.ROOT / "assets/ui" / asset) as full:
                self.assertEqual(mobile.mode, "RGBA")
                self.assertGreaterEqual(mobile.width, width)
                self.assertGreaterEqual(mobile.height, height)
                self.assertLess(mobile.width, full.width)

    def test_lift_parts_use_spare_motion_slots(self):
        ui = self.project / "assets/ui"
        lift = ui / "cat_roster/lift.png"
        page = ui / web.MOTION["m149"]
        page.parent.mkdir(parents=True)
        parts = Image.new("RGBA", (1600, 2304))
        colors = [(17, 34, 60, 255), (16, 140, 99, 255), (31, 84, 72, 144)]
        for i, color in enumerate(colors, 149):
            parts.putpixel((i % 10 * 160, i // 10 * 144), color)
        parts.save(lift)
        lift.with_suffix(".png.import").touch()
        sheet = Image.new("RGBA", web.POSE_SIZE)
        sheet.putpixel((1439, 863), colors[1])
        sheet.putpixel((1440, 720), colors[2])
        sheet.save(page)
        with patch.object(web, "MOTION", {"m149": web.MOTION["m149"]}):
            with self.assertRaisesRegex(ValueError, "already in use"):
                web.stage_lift_art(self.project)
            sheet.putpixel((1440, 720), (0, 0, 0, 0))
            sheet.save(page)
            web.stage_lift_art(self.project)
        self.assertFalse(lift.exists())
        with Image.open(page) as result:
            self.assertEqual(result.getpixel((1439, 863)), colors[1])
            for pos, color in zip([(1440, 720), (1600, 720), (1440, 1584)], colors):
                self.assertEqual(result.getpixel(pos), color)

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
                    for key, path in (web.PORTRAITS | web.FURNITURE | {"cover": "welcome"}).items()}

        def copy_sheet(project, site, path, mobile=False):
            return web.write_webp(site, Path(path).stem, b"x")

        archive = self.project / "site.tar.gz"
        with patch.object(web, "copy_sheet", copy_sheet), patch.object(web, "verify_engine"):
            web.finalize(web.ROOT, self.site, "game", archive, mobile_art=True, previews=previews)
        html = (self.site / "index.html").read_text(encoding="utf8")
        cfg, _ = json.JSONDecoder().raw_decode(html.split("const config = ", 1)[1])
        assets = cfg["motionFiles"]
        self.assertEqual(set(assets), {f"{key}{i}" for key in "mpi" for i in range(150)})
        for kind in ("bed", "cat_tree", "litter_box", "window", "coffee_table", "plant"):
            for suffix in ("", "_90", "_180", "_270"):
                name = kind + suffix
                self.assertRegex(cfg["houseFiles"][name], rf"^{name}-[0-9a-f]{{16}}\.webp$")
        self.assertEqual(len(cfg["houseFiles"]), 24)
        for key, name in assets.items():
            stem = {"m": "pose", "p": "profile", "i": "idle"}[key[0]]
            self.assertRegex(name, rf"^{stem}-{key[1:]}-[0-9a-f]{{16}}\.webp$")
        with tarfile.open(archive) as package:
            names = [name for name in package.getnames() if name.endswith(".webp")]
        expected = ["cat-cafe/" + item.name for item in self.site.glob("*.webp") if item.name != "stale.webp"]
        self.assertCountEqual(names, expected)


if __name__ == "__main__":
    unittest.main()
