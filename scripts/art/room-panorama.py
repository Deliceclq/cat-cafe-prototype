"""Reframe the original artwork (Pillow, NumPy; cafe fittings use Node + sharp)."""
import argparse
import io
import subprocess
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

ASSETS = Path(__file__).resolve().parents[2] / "godot-game" / "assets"
SCALE = .67


def clear_counter(image):
    clean = Image.open(ASSETS / "scenes" / "cattery.png").convert("RGB")
    # The two illustrations have the same floor perspective. Subdue the
    # window highlights and restore the darker cafe baseboard above them.
    boards = np.array(clean.crop((925, 555, 2200, 840)), dtype=float)
    blend = np.clip((boards[:, :, 1:2] - 184) / 48, 0, 1)
    boards += blend * (np.array([213, 169, 119]) - boards) * .87
    patch = Image.fromarray(boards.astype("uint8"))
    mask = Image.new("L", patch.size)
    ImageDraw.Draw(mask).rectangle((38, -10, 1200, 222), 255)
    mask = mask.filter(ImageFilter.GaussianBlur(21))
    ImageDraw.Draw(mask).rectangle((63, 0, 1080, 184), 255)
    image.paste(patch, (925, 555), mask)
    image.paste(image.crop((864, 516, 958, 563)).resize((519, 47)), (976, 514))
    image.paste(image.crop((2050, 509, 2180, 557)).resize((536, 48)), (1489, 509))
    return image


def render(name):
    cafe = name == "cafe"
    offset = (35 if cafe else 31) * 1584 / 1280
    bottom = 1422 if cafe else 1409
    source = Image.open(ASSETS / "scenes" / (name + ".png")).convert("RGB")
    width, height = source.size
    assert (width, height) == (2816, 1584)
    x = np.arange(width) + .5
    y = (np.arange(height) + .5 - offset) / SCALE
    # Continue the side walls and floor perspective past the old bottom
    # step. Keep the seams of each plank aligned at the join.
    tail = np.maximum(0, y - bottom)
    sy = np.where(y < 0, -y * .52, y) - tail * 1.37
    floor = 1408 + (x - 1408) * ((2200 - .37 * tail) / (2200 + tail))[:, None]
    # Keep a single vanishing point for the narrower central boards.
    span = 1330 * (2200 + y - bottom) / 2200
    radius = np.clip(np.abs(x - 1408) / span[:, None], 0, 1)
    floor += (floor - 1408) * .46 * (1 - radius**2)**3
    if cafe:
        wall = np.interp(x, [0, 585, 1061, 1408, 1661, 1752, 2250, 2816],
                         [0, 585, 968, 1486, 1864, 1999, 2250, 2816])
        sx = np.where(sy[:, None] < 530, wall, floor)
        # Rescale the wall cabinet separately from the counter beneath.
        wall_shelf = np.interp(x, [0, 585, 1061, 1408, 1661, 1995, 2260, 2816],
                              [0, 585, 968, 1486, 1864, 2241, 2260, 2816])
        mix = np.clip((450 - sy) / 48, 0, 1)
        # Preserve the original right-hand corner and clean the plaster
        # in the small margin between the shelf and the wall.
        sx += (wall_shelf - sx) * mix[:, None]
        corner = 2335 - np.maximum(y[:, None], 0.0) * .222
        sx = np.where(sy[:, None] < 531, np.where(x > corner - 14, x, np.minimum(sx, corner - 17)), sx)
        source = clear_counter(source)
    else:
        # Fill behind the three window cutouts with plaster from between
        # the curtains, stopping inside the two sloping wall corners.
        side = (x > 474 + sy[:, None] * .29) & (x < 2342 - sy[:, None] * .29)
        plaster = np.where(x < 1408, 1065, 1760) + 52 * np.sin(x / 61)
        sx = np.where(side & (sy[:, None] < 434), plaster, floor)
    source = np.asarray(source)
    output = np.empty_like(source)
    for row, pos in enumerate(sy):
        yi = max(0, pos - .5)
        j = int(yi)
        v = yi - j
        u = np.clip(sx[row] - .5, 0, width - 2)
        i = u.astype(int)
        w = (u - i)[:, None]
        strip = source[j] * (1 - v) + source[j + 1] * v
        if cafe and y[row] < 0:
            # Only the ceiling mount is visible above the lamp.
            strip[1370:1450] = strip[1290:1370]
        pixels = strip[i] * (1 - w) + strip[i + 1] * w
        shadow = min(.09, tail[row] * .00023)
        output[row] = pixels * (1 - shadow) + np.array([174, 112, 73]) * shadow + .5
    result = Image.fromarray(output)
    if not cafe:
        wall = Image.fromarray(source)
        soft = result.filter(ImageFilter.GaussianBlur(9))
        mask = Image.new("L", result.size)
        ImageDraw.Draw(mask).polygon([(481, 0), (2335, 0), (2207, 319), (609, 319)], 255)
        result.paste(soft, (0, 0), mask.filter(ImageFilter.GaussianBlur(8)))
        for start, end, at, vertices in [
            (1120, 1680, 1217, [(12, 16), (553, 16), (553, 420), (12, 420)]),
            (515, 996, 709, [(14, 22), (454, 22), (481, 419), (90, 419)]),
            (1827, 2288, 1775, [(42, 22), (449, 22), (366, 418), (0, 419)])]:
            pane = wall.crop((start, 0, end, 433))
            matte = Image.new("L", pane.size)
            ImageDraw.Draw(matte).polygon(vertices, 255)
            matte = matte.filter(ImageFilter.GaussianBlur(16))
            # Fade out the crop boundaries on the surrounding plaster.
            px, py = np.meshgrid(np.arange(pane.width), np.arange(pane.height))
            border = np.minimum.reduce([px, py, pane.width - 1 - px, pane.height - 1 - py])
            matte = Image.fromarray((np.asarray(matte) * np.clip(border / 32, 0, 1)).astype("uint8"))
            size = (round(pane.width * (SCALE if start == 1120 else .72)), round(pane.height * SCALE))
            result.paste(pane.resize(size, Image.Resampling.LANCZOS),
                         (at, round(offset)), matte.resize(size))
    else:
        desk = Image.open(ASSETS / "scenes" / "cafe.png").convert("RGB")
        box = (968, 285, 2016, 744)
        stamp = desk.crop(box)
        alpha = Image.new("L", desk.size)
        draw = ImageDraw.Draw(alpha)
        draw.polygon([(976, 291), (2010, 291), (2010, 487), (1974, 487),
                      (1995, 536), (1993, 563), (1983, 564), (1964, 704),
                      (1820, 704), (1817, 730), (1024, 730), (1018, 700),
                      (1012, 700), (1000, 539), (989, 538), (985, 492), (976, 487)], 255)
        size = tuple(round(k * SCALE) for k in stamp.size)
        matte = alpha.crop(box).filter(ImageFilter.GaussianBlur(1))
        dest = (round(1408 + (968 - 1486) * SCALE), round(offset + 285 * SCALE))
        shade = Image.new("L", result.size)
        ImageDraw.Draw(shade).polygon([(1090, 487), (1722, 470), (1824, 526),
                                        (1620, 549), (1100, 546)], 100)
        result.paste((85, 37, 14), (0, 0, width, height), shade.filter(ImageFilter.GaussianBlur(14)))
        result.paste(stamp.resize(size, Image.Resampling.LANCZOS), dest,
                     matte.resize(size, Image.Resampling.LANCZOS))
        # Restore the clear stretch of worktop between the grinder and the
        # display before adding the new equipment. Sample the original wood.
        for left, right in [(1265, 1310), (1434, 1474)]:
            strip = result.crop((1265, 273, 1276, 382))
            result.paste(strip.resize((right - left, 109)), (left, 273))
        front = subprocess.check_output(["node", str(Path(__file__).with_name("cafe-front.cjs"))])
        overlay = Image.open(io.BytesIO(front)).convert("RGBA")
        result.paste(overlay, mask=overlay.getchannel("A"))
    return result


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--room", choices=["cafe", "cattery"])
    selected = parser.parse_args().room
    for room in ([selected] if selected else ["cafe", "cattery"]):
        render(room).save(ASSETS / "ui" / (room + ".png"))
