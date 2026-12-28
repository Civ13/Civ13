#!/usr/bin/env python3
"""The sides of walls for the 2.5D view (code/modules/free_view/walls_raised.dm).

A wall is seen from above in its own icon and stands up in one plain colour. These
pictures go over that colour: what a wall is built of, one tile wide and one storey (64
pixels) high, with the ground in the lowest row. The game multiplies the wall's colour by
them, so they are light greys without a hue, save for the paint on printed walls. They stay soft on purpose: a wall fills a lot of the
screen, and fine lines of high contrast on it tire the eyes.

  python3 tests/sprites/create_wall_sides.py icons/effects/tilt_walls.dmi
  python3 tests/sprites/create_wall_sides.py --empty icons/effects/tilt_empty_window.dmi

The second holds the window whose broken glass was knocked out, under the name "broken": the shared core asks for that
state for every window frame, and the game hands it this icon instead (free_view/tilt.dm).
"""
from __future__ import annotations

import argparse
import io
import random
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, PngImagePlugin

sys.path.insert(0, str(Path(__file__).resolve().parent))
from create_solid_models import Picture  # noqa: E402

WIDE, HIGH = 32, 64
FULL, JOINT, SHADE, LIGHT = 246, 214, 230, 255


def blank(v=FULL):
    return Image.new("RGBA", (WIDE, HIGH), (v, v, v, 255))


def line(d, x1, y1, x2, y2, v):
    d.rectangle((x1, y1, x2, y2), fill=(v, v, v, 255))


def courses(high, long, seed, spread, joint=JOINT):
    """Bricks or blocks: rows of high pixels, each long, every other row half a brick on."""
    img, rnd = blank(), random.Random(seed)
    d = ImageDraw.Draw(img)
    for row in range(HIGH // high):
        y = HIGH - (row + 1) * high
        shift = long // 2 if row % 2 else 0
        for n in range(-1, WIDE // long + 1):
            x = n * long + shift
            rnd_n = random.Random(f"{seed}{row}{n % (WIDE // long)}")
            v = FULL + rnd_n.randint(-spread, spread // 2)
            line(d, x, y, x + long - 1, y + high - 1, v)
            line(d, x, y, x, y + high - 1, joint)
        line(d, 0, y + high - 1, WIDE - 1, y + high - 1, joint)
    return img


def boards(high, seed, joint=JOINT):
    """Boards laid flat, one over the other: planks, or siding whose lower edge casts a shade."""
    img = blank()
    d = ImageDraw.Draw(img)
    for row in range(HIGH // high):
        y = HIGH - (row + 1) * high
        v = FULL + random.Random(f"{seed}{row}").randint(-7, 5)
        line(d, 0, y, WIDE - 1, y + high - 1, v)
        line(d, 0, y, WIDE - 1, y, min(255, v + 7))
        line(d, 0, y + high - 1, WIDE - 1, y + high - 1, joint)
    return img


def planks():
    img = boards(8, "plank", 216)
    d = ImageDraw.Draw(img)
    for row, x in enumerate((9, 25, 14, 30, 5, 20, 11, 27)):
        line(d, x, HIGH - (row + 1) * 8, x, HIGH - row * 8 - 1, 222)
    return img


def logs():
    img = blank()
    d = ImageDraw.Draw(img)
    for row in range(HIGH // 11 + 1):
        for n, v in enumerate((236, 250, 255, 252, 248, 244, 238, 232, 226, 216, 202)):
            line(d, 0, HIGH - (row + 1) * 11 + n, WIDE - 1, HIGH - (row + 1) * 11 + n, v)
    return img


def upright():
    """Boards or stakes that stand."""
    img = blank()
    d = ImageDraw.Draw(img)
    for n in range(4):
        v = FULL + random.Random(f"up{n}").randint(-7, 5)
        line(d, n * 8, 0, n * 8 + 7, HIGH - 1, v)
        line(d, n * 8, 0, n * 8, HIGH - 1, 218)
    return img


def render():
    """Plaster, cob or cement: hardly anything, and a darker foot where rain splashes."""
    img = blank(249)
    d = ImageDraw.Draw(img)
    rnd = random.Random("render")
    for _ in range(26):
        x, y = rnd.randrange(WIDE), rnd.randrange(HIGH - 6)
        line(d, x, y, min(WIDE - 1, x + rnd.randint(1, 4)), y, 242)
    for n in range(5):
        line(d, 0, HIGH - 5 + n, WIDE - 1, HIGH - 5 + n, 240 - 4 * n)
    return img


def plates():
    img = blank()
    d = ImageDraw.Draw(img)
    for y in (0, 32):
        line(d, 0, y, WIDE - 1, y, 254)
        line(d, 0, y + 31, WIDE - 1, y + 31, 216)
        line(d, 0, y, 0, y + 31, 222)
    return img


def tiles():
    img = blank(250)
    d = ImageDraw.Draw(img)
    for n in range(0, WIDE, 16):
        line(d, n, 0, n, HIGH - 1, 230)
    for n in range(15, HIGH, 16):
        line(d, 0, n, WIDE - 1, n, 230)
    return img


def shingles():
    """A roof from above, one tile: rows that overlap."""
    img = Image.new("RGBA", (WIDE, HIGH))
    d = ImageDraw.Draw(img)
    for row in range(4):
        y = HIGH - (row + 1) * 8
        v = FULL + random.Random(f"sh{row}").randint(-5, 4)
        line(d, 0, y, WIDE - 1, y + 7, v)
        line(d, 0, y + 7, WIDE - 1, y + 7, 218)
        for n in range(4):
            x = n * 8 + (4 if row % 2 else 0)
            line(d, x, y + 3, x, y + 6, 230)
    return img


def rock():
    """Bare rock: the cave rock of the flat view in soft greys, turned over in the upper half so that it repeats less."""
    face = np.asarray(Picture.of("icons/turf/walls.dmi", "sandyrocky").px)[..., :3].mean(-1)
    face = 206 + (face - face.min()) / (face.max() - face.min()) * 46
    img = blank()
    img.paste(Image.fromarray(np.rint(face).astype(np.uint8)).convert("RGBA"), (0, 32))
    img.paste(Image.fromarray(np.rint(face[:, ::-1]).astype(np.uint8)).convert("RGBA"), (0, 0))
    return img


def window(broken=False, shards=True):
    """A window, 38 pixels tall over a row of nothing: frame, sill and two panes. A broken one has shards left in it."""
    img = Image.new("RGBA", (WIDE, HIGH))
    d = ImageDraw.Draw(img)
    top, low = HIGH - 38, HIGH - 1
    line(d, 4, top, 27, low - 2, 226)                      # the frame
    line(d, 6, top + 2, 25, low - 4, 40)                   # the dark behind it
    if not broken:
        d.rectangle((6, top + 2, 25, low - 4), fill=(96, 124, 140, 255))
        for n in range(9):                                 # the sky in it
            d.rectangle((9 + n, top + 14 - n, 11 + n, top + 14 - n), fill=(128, 156, 170, 255))
            d.rectangle((9 + n, top + 30 - n, 11 + n, top + 30 - n), fill=(116, 144, 158, 255))
    elif shards:
        for x, y, w, h in ((6, low - 9, 3, 6), (22, low - 11, 4, 8), (6, top + 2, 4, 5), (19, top + 2, 7, 4), (14, low - 7, 3, 4)):
            d.rectangle((x, y, x + w - 1, y + h - 1), fill=(96, 124, 140, 255))
    if not broken:
        line(d, 6, top + 17, 25, top + 18, 226)            # the bar where the halves meet
    line(d, 3, low - 2, 28, low, 204)                      # the sill
    line(d, 3, low, 28, low, 160)
    return img


def printed():
    """The Loom's bone white wall (landing_party/loom_room.dm): a seam, an ochre foot, a teal band and a patch."""
    img = blank(250)
    d = ImageDraw.Draw(img)
    line(d, 0, 0, 0, HIGH - 1, 226)
    line(d, 0, 0, WIDE - 1, 1, 255)
    d.rectangle((0, HIGH - 9, WIDE - 1, HIGH - 5), fill=(232, 172, 96, 255))        # over bone these come out as the Kettle's ochre and teal
    line(d, 0, HIGH - 4, WIDE - 1, HIGH - 1, 110)
    d.rectangle((0, HIGH - 47, WIDE - 1, HIGH - 45), fill=(104, 176, 186, 255))
    d.rectangle((19, HIGH - 36, 26, HIGH - 32), fill=(196, 186, 162, 255))
    for x in (21, 22, 24):
        line(d, x, HIGH - 34, x, HIGH - 34, 128)
    return img


def printed_roof():
    """Its roof from above, one tile: a seam to the next panel."""
    img = blank(250)
    d = ImageDraw.Draw(img)
    line(d, 0, HIGH - 1, WIDE - 1, HIGH - 1, 226)
    line(d, WIDE - 1, HIGH - 32, WIDE - 1, HIGH - 1, 226)
    return img


def pictures():
    return {
        "brick": courses(4, 8, "brick", 9, 222),
        "blocks": courses(16, 32, "blocks", 5, 220),
        "stone": courses(11, 16, "stone", 10, 212),
        "planks": planks(),
        "siding": boards(6, "siding", 220),
        "logs": logs(),
        "upright": upright(),
        "render": render(),
        "plates": plates(),
        "tiles": tiles(),
        "shingles": shingles(),
        "window": window(),
        "broken": window(True),
        "printed": printed(),
        "printed_roof": printed_roof(),
        "rock": rock(),
    }


def dmi_bytes(found):
    across = 5
    sheet = Image.new("RGBA", (WIDE * across, HIGH * -(-len(found) // across)))
    lines = ["# BEGIN DMI", "version = 4.0", f"\twidth = {WIDE}", f"\theight = {HIGH}"]
    for i, (name, img) in enumerate(found.items()):
        sheet.paste(img, (i % across * WIDE, i // across * HIGH))
        lines += [f'state = "{name}"', "\tdirs = 1", "\tframes = 1"]
    info = PngImagePlugin.PngInfo()
    info.add_text("Description", "\n".join(lines + ["# END DMI", ""]), zip=True)
    out = io.BytesIO()
    sheet.save(out, "PNG", pnginfo=info, optimize=True)
    return out.getvalue()


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    parser.add_argument("icon", type=Path)
    parser.add_argument("--empty", action="store_true", help="the window without any glass, instead of the walls")
    args = parser.parse_args()
    args.icon.write_bytes(dmi_bytes({"broken": window(True, shards=False)} if args.empty else pictures()))
