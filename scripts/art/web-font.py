"""Build Godot's small offline Chinese UI font from Noto Sans SC (SIL OFL).

Python 3.12, fonttools==4.61.1. Supply NotoSansSC-VF.ttf as the only argument.
The redistributable derivative, Cat Cafe SC, ships beside its license.
"""
import sys
from pathlib import Path

from fontTools import subset
from fontTools.pens.ttGlyphPen import TTGlyphPen
from fontTools.ttLib import TTFont
from fontTools.ttLib.tables._c_m_a_p import CmapSubtable
from fontTools.varLib.instancer import instantiateVariableFont

GAME = Path(__file__).resolve().parents[2] / "godot-game"
OUT = GAME / "assets" / "fonts"
PAW = 0x1F43E


def repertoire():
    codes = set(range(32, 127))
    for folder in ("scripts", "scenes", "data"):
        for path in (GAME / folder).rglob("*"):
            if path.suffix in (".gd", ".tscn", ".tres", ".json", ".csv"):
                codes.update(ord(c) for c in path.read_text("utf-8-sig") if c.isprintable())
    return codes


def draw_paw(font):
    """Original monochrome paw for the login label, absent in the CJK font."""
    pen = TTGlyphPen(None)
    for x, y, w, h in [(179, 457, 87, 115), (383, 625, 99, 130),
                       (617, 625, 99, 130), (821, 457, 87, 115)]:
        pen.moveTo((x, y + h))
        pen.qCurveTo((x + w, y + h), (x + w, y))
        pen.qCurveTo((x + w, y - h), (x, y - h))
        pen.qCurveTo((x - w, y - h), (x - w, y))
        pen.qCurveTo((x - w, y + h), (x, y + h))
        pen.closePath()
    pen.moveTo((500, 430))
    pen.qCurveTo((605, 430), (663, 322))
    pen.qCurveTo((688, 278), (759, 225))
    pen.qCurveTo((843, 146), (787, 45))
    pen.qCurveTo((741, -43), (625, -8))
    pen.qCurveTo((500, 36), (375, -8))
    pen.qCurveTo((259, -43), (213, 45))
    pen.qCurveTo((157, 146), (241, 225))
    pen.qCurveTo((312, 278), (337, 322))
    pen.qCurveTo((395, 430), (500, 430))
    pen.closePath()
    name = "catPaw"
    font["glyf"][name] = pen.glyph()
    font["hmtx"][name] = (1000, 92)
    if "vmtx" in font:
        font["vmtx"][name] = (1000, 125)
    cmap = CmapSubtable.newSubtable(12)
    cmap.platformID, cmap.platEncID, cmap.language = 3, 10, 0
    cmap.cmap = {**font.getBestCmap(), PAW: name}
    font["cmap"].tables = [t for t in font["cmap"].tables
                           if (t.platformID, t.platEncID) != (3, 10)] + [cmap]


def build(source):
    font = TTFont(source, recalcTimestamp=False)
    if (font["name"].getDebugName(1) != "Noto Sans SC" or
            "SIL Open Font License" not in font["name"].getDebugName(13) or
            font["head"].unitsPerEm != 1000):
        raise ValueError("Expected the OFL-licensed Noto Sans SC variable TTF")
    codes = repertoire()
    opts = subset.Options()
    opts.name_IDs = [0, 1, 2, 3, 4, 5, 6, 8, 9, 13, 14]
    opts.hinting = False
    opts.layout_features = []
    sub = subset.Subsetter(options=opts)
    sub.populate(unicodes=codes - {PAW})
    sub.subset(font)
    instantiateVariableFont(font, {"wght": 700}, inplace=True)
    if PAW in codes:
        draw_paw(font)
    font["name"].names = [n for n in font["name"].names if n.nameID in (0, 5, 8, 9)]
    for key, value in {
        1: "Cat Cafe SC", 2: "Bold", 3: "CatCafeSC-Bold-1.0",
        4: "Cat Cafe SC Bold", 6: "CatCafeSC-Bold",
        13: (OUT / "OFL.txt").read_text("utf-8"), 14: "https://openfontlicense.org/",
    }.items():
        font["name"].setName(value, key, 3, 1, 1033)
    font["head"].macStyle |= 1
    font["OS/2"].fsSelection = (font["OS/2"].fsSelection & ~64) | 32
    target = OUT / "CatCafeSC.ttf"
    font.save(target)
    check = TTFont(target)
    missing = codes - set(check.getBestCmap())
    if missing:
        raise ValueError("Missing UI characters: " + "".join(map(chr, sorted(missing))))
    print(f"{target.name}: {len(codes)} UI characters, {target.stat().st_size} bytes")


if __name__ == "__main__":
    build(sys.argv[1])
