#!/usr/bin/env python3
"""The furniture of Hotel Delphine, seen from its one fixed view (tools/discord_activity/public/hotel-room.js).

Its map is turned by 45 degrees and squashed like every tilted view, and never turns. So a thing needs only one
picture for each way it can face, which are the four directions of its state. Chairs, the piano and other things the
game already has solid models of come from create_solid_models.py; the rest are built here the same way.

  python3 tests/sprites/create_hotel_models.py icons/effects/hotel_models.dmi
"""
from __future__ import annotations

import argparse
import io
import math
import sys
from functools import partial
from pathlib import Path

from PIL import Image, PngImagePlugin

sys.path.insert(0, str(Path(__file__).resolve().parent))
from create_solid_models import SEATS, THINGS, Solid, mix  # noqa: E402

SIZE, FOOT = (96, 112), 30
WAYS = (0, 2, 1, 3)  # quarter turns counterclockwise from facing south, in the order an icon keeps them: south, north, east, west
WOOD, WOOD_DARK, WOOD_LIGHT = (122, 74, 44), (84, 48, 30), (156, 102, 62)
BRASS, BRASS_DARK = (214, 168, 84), (150, 108, 48)
LEAF, LEAF_DARK, LEAF_LIGHT = (62, 122, 76), (38, 88, 60), (98, 156, 88)
LINEN, LINEN_SHADE = (240, 234, 222), (212, 203, 190)
CORAL, CORAL_DARK, CORAL_LIGHT = (196, 92, 78), (150, 62, 56), (220, 124, 104)
TEAL, TEAL_DARK = (48, 108, 112), (32, 78, 84)


def grain(base, amount=5):
    """Wood: a few long, faint streaks."""
    return lambda x, y, z: mix(base, (0, 0, 0), ((x * 5 + z * 3 + y) % 7 == 0) * amount / 100)


def sofa(left, right):
    """One tile of a sofa that faces south, with an arm at each closed end."""
    s = Solid(32, 24, 28, 0, 5)
    s.box(0, 1, 2, 32, 22, 9, CORAL_DARK).box(0, 0, 9, 32, 17, 14, lambda x, y, z: CORAL_LIGHT if z == 13 else CORAL)
    s.box(0, 16, 9, 32, 23, 26, lambda x, y, z: CORAL if y < 19 else CORAL_DARK).box(0, 16, 26, 32, 23, 27, CORAL_LIGHT)
    for x, closed in ((0, left), (28, right)):
        if closed:
            s.box(x, 0, 2, x + 4, 22, 18, CORAL).box(x, 0, 18, x + 4, 22, 19, CORAL_LIGHT)
        s.box(x + 1, 2, 0, x + 3, 4, 2, BRASS).box(x + 1, 19, 0, x + 3, 21, 2, BRASS)
    return s


def coffee_table():
    s = Solid(26, 26, 13, 3, 3).drum(13, 13, 12.5, 12.5, 10, 12, WOOD).drum(13, 13, 11, 11, 12, 13, lambda x, y, z, out: WOOD_LIGHT)
    for x, y in ((6, 6), (18, 6), (6, 18), (18, 18)):
        s.box(x, y, 0, x + 2, y + 2, 10, BRASS_DARK)
    return s


def counter(bell=False):
    """A tile of the front desk, its panelled side to the south."""
    def front(x, y, z):
        return BRASS if z in (3, 20) and y < 1 else grain(WOOD)(x, y, z)

    s = Solid(32, 20, 29, 0, 6).box(0, 1, 0, 32, 19, 24, front).box(0, 1, 0, 32, 2, 3, WOOD_DARK).box(0, 0, 24, 32, 20, 26, lambda x, y, z: LINEN if z == 25 else LINEN_SHADE)
    if bell:
        s.drum(16, 9, 3.6, 3.6, 26, 27, WOOD_DARK).drum(16, 9, 3, 3, 27, 28, BRASS).drum(16, 9, 1.2, 1.2, 28, 29, BRASS_DARK)
    return s


def bed():
    """Two tiles long, the pillow at the north end. Its own tile is the southern one."""
    s = Solid(30, 62, 30, 1, 1).box(0, 0, 3, 30, 60, 8, WOOD).box(0, 60, 0, 30, 62, 28, grain(WOOD_DARK)).box(2, 60, 28, 28, 62, 30, BRASS)
    s.box(1, 1, 8, 29, 59, 13, LINEN).box(0, 1, 7, 30, 38, 14, lambda x, y, z: TEAL if z == 13 else TEAL_DARK).box(0, 35, 13, 30, 40, 15, LINEN)
    for x in (0, 27):
        s.box(x, 1, 0, x + 3, 4, 3, BRASS_DARK)
    return s.box(4, 46, 13, 26, 58, 17, lambda x, y, z: LINEN_SHADE if z < 15 or x in (4, 25) or y in (46, 57) else (252, 249, 242))


def nightstand():
    s = Solid(22, 18, 22, 5, 12).box(1, 1, 3, 21, 17, 17, grain(WOOD)).box(0, 0, 17, 22, 18, 19, WOOD_LIGHT)
    for z in (6, 12):
        s.box(3, 0, z, 19, 1, z + 4, WOOD_DARK).box(9, 0, z + 1, 13, 1, z + 2, BRASS)
    for x in (1, 19):
        for y in (1, 15):
            s.box(x, y, 0, x + 2, y + 2, 3, WOOD_DARK)
    return s


def shade(s, cx, cy, low, high, wide, narrow):
    for z in range(low, high):
        r = wide + (narrow - wide) * (z - low) / (high - low)
        s.drum(cx, cy, r, r, z, z + 1, lambda x, y, z, out: (255, 236, 190) if z < high - 1 else (244, 214, 160))
    return s


def floor_lamp():
    s = Solid(20, 20, 54, 6, 6).drum(10, 10, 6, 6, 0, 2, BRASS_DARK).drum(10, 10, 1.4, 1.4, 2, 42, BRASS)
    return shade(s, 10, 10, 38, 52, 9, 6)


def table_lamp():
    """On a nightstand."""
    s = Solid(22, 18, 40, 5, 12)
    stand = nightstand()
    s.c[:stand.h] = stand.c
    s.drum(11, 9, 3, 3, 19, 21, BRASS_DARK).drum(11, 9, 1.8, 1.8, 21, 28, BRASS)
    return shade(s, 11, 9, 27, 38, 7, 4.5)


def palm():
    s = Solid(40, 40, 62, -4, -4).drum(20, 20, 8, 8, 0, 12, lambda x, y, z, out: LINEN if z > 9 else LINEN_SHADE).drum(20, 20, 6.5, 6.5, 11, 12, (70, 50, 38))
    for z in range(12, 40):
        s.drum(20 + math.sin(z / 9) * 1.5, 20, 1.6, 1.6, z, z + 1, WOOD if z % 5 else WOOD_DARK)
    for k in range(9):
        way, tall = k * 2 * math.pi / 9, 1 if k % 2 else 0.55
        before = None
        for step in range(13):
            out = step * 1.4
            x, y, z = 20 + math.cos(way) * out, 20 + math.sin(way) * out, 40 + math.sin(step / 12 * math.pi * 0.95) * 17 * tall - step * step * 0.07
            if before:
                s.line(before, (x, y, z), LEAF_LIGHT if step < 5 else LEAF, 2)
                half = 3.4 * math.sin(step / 12 * math.pi)
                for side in (-1, 1):
                    s.line((x, y, z), (x - math.sin(way) * half * side, y + math.cos(way) * half * side, z - half * 0.8), LEAF if side > 0 else LEAF_DARK)
            before = (x, y, z)
    return s


def fern():
    s = Solid(30, 30, 34, 1, 1).drum(15, 15, 6.5, 6.5, 0, 10, lambda x, y, z, out: TEAL if z > 7 else TEAL_DARK).drum(15, 15, 5, 5, 9, 10, (70, 50, 38))
    for k in range(14):
        way, tall = k * 2.4, 10 + k % 4 * 4
        s.line((15, 15, 9), (15 + math.cos(way) * 5, 15 + math.sin(way) * 5, 10 + tall), LEAF_DARK if k % 3 else LEAF, 2)
        s.line((15 + math.cos(way) * 5, 15 + math.sin(way) * 5, 10 + tall), (15 + math.cos(way) * 12, 15 + math.sin(way) * 12, 7 + tall), LEAF if k % 2 else LEAF_LIGHT, 2)
    return s


def wardrobe():
    s = Solid(30, 20, 58, 1, 11).box(0, 1, 3, 30, 20, 56, grain(WOOD)).box(0, 0, 55, 30, 20, 58, WOOD_LIGHT).box(1, 2, 0, 29, 19, 3, WOOD_DARK)
    for x in (2, 16):
        s.box(x, 0, 6, x + 12, 1, 53, WOOD_DARK).box(x + 1, 0, 8, x + 11, 1, 51, WOOD_LIGHT)
    return s.box(13, 0, 27, 14, 1, 33, BRASS).box(16, 0, 27, 17, 1, 33, BRASS)


def minibar():
    drink = ((196, 92, 78), (98, 156, 88), (214, 168, 84), (92, 140, 170))
    s = Solid(26, 18, 34, 3, 12).box(0, 1, 2, 26, 18, 24, grain(WOOD_DARK)).box(0, 0, 24, 26, 18, 26, LINEN).box(2, 0, 4, 24, 1, 22, (60, 84, 92)).box(20, 0, 10, 22, 1, 16, BRASS)
    for k, colour in enumerate(drink):
        s.drum(5 + k * 5, 10, 1.8, 1.8, 26, 31, colour).drum(5 + k * 5, 10, 0.8, 0.8, 31, 34, mix(colour, (0, 0, 0), 0.3))
    return s


def bookshelf():
    covers = (CORAL_DARK, TEAL, (188, 160, 110), (70, 80, 110), LEAF_DARK, (140, 110, 90), TEAL_DARK, CORAL)
    s = Solid(32, 15, 56, 0, 16).box(0, 1, 0, 32, 15, 56, grain(WOOD)).box(0, 0, 54, 32, 15, 56, WOOD_LIGHT)
    for shelf in range(4):
        low = 3 + shelf * 13
        s.box(2, 1, low, 30, 9, low + 11, (52, 30, 20))
        s.c[low:low + 11, 1:6, 2:30] = 0
        x, k = 3, shelf * 3
        while x < 27:
            wide, tall = 2 + (k * 7 + shelf) % 2, 7 + (k * 5) % 3
            s.box(x, 2, low, min(29, x + wide), 7, low + tall, covers[k % len(covers)])
            x, k = x + wide, k + 1
            if k % 6 == 5:
                x += 3
    return s


def radio():
    """A tall wireless set."""
    s = Solid(24, 16, 38, 4, 14).box(0, 1, 2, 24, 16, 32, grain(WOOD)).box(2, 1, 32, 22, 16, 35, WOOD).box(5, 1, 35, 19, 16, 37, WOOD_LIGHT)
    s.box(3, 0, 4, 21, 1, 17, (172, 140, 96)).box(4, 0, 21, 20, 1, 28, (255, 226, 160))
    for x in (6, 11, 16):
        s.box(x, 0, 5, x + 1, 1, 16, WOOD_DARK)
    return s.box(5, 0, 18, 7, 1, 20, BRASS).box(17, 0, 18, 19, 1, 20, BRASS).box(1, 2, 0, 23, 15, 2, WOOD_DARK)


def tinted(build, colour):
    """An upholstered model is grey until the game colours it."""
    s = build()
    s.c[..., :3] = (s.c[..., :3].astype(float) * colour / 200).clip(0, 255).astype("uint8")
    return s


MODELS = {
    "sofa": partial(sofa, False, False), "sofa_left": partial(sofa, True, False), "sofa_right": partial(sofa, False, True), "sofa_one": partial(sofa, True, True),
    "armchair": partial(tinted, SEATS["chair_padding"], TEAL), "dining_chair": SEATS["wooden_chair_red"], "office_chair": SEATS["officechair_dark"],
    "bar_stool": THINGS["bar_stool_red"][0], "piano": THINGS["grand_piano"][0], "water_cooler": THINGS["water_cooler"][0],
    "coffee_table": coffee_table, "counter": counter, "counter_bell": partial(counter, True), "bed": bed, "nightstand": nightstand, "table_lamp": table_lamp,
    "floor_lamp": floor_lamp, "palm": palm, "fern": fern, "wardrobe": wardrobe, "minibar": minibar, "bookshelf": bookshelf, "radio": radio,
}


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("icon", type=Path, help="the icon file to write")
    parser.add_argument("--sheet", type=Path, help="also write a sheet to look at")
    args = parser.parse_args()
    (wide, high), shots = SIZE, []
    text = ["# BEGIN DMI", "version = 4.0", f"\twidth = {wide}", f"\theight = {high}"]
    for name, build in MODELS.items():
        model = build()
        faces = model.faces()
        shots += [model.view(faces, (0.25 + quarter * 0.5) * math.pi, SIZE, FOOT) for quarter in WAYS]
        text += [f'state = "{name}"', "\tdirs = 4", "\tframes = 1"]
    columns = 12
    sheet = Image.new("RGBA", (wide * columns, high * math.ceil(len(shots) / columns)))
    for at, view in enumerate(shots):
        sheet.paste(view, (at % columns * wide, at // columns * high))
    info = PngImagePlugin.PngInfo()
    info.add_text("Description", "\n".join([*text, "# END DMI", ""]), zip=True)
    out = io.BytesIO()
    sheet.save(out, "PNG", pnginfo=info, optimize=True)
    args.icon.write_bytes(out.getvalue())
    if args.sheet:
        back = Image.new("RGBA", sheet.size, (150, 140, 128, 255))
        back.alpha_composite(sheet)
        back.save(args.sheet)


if __name__ == "__main__":
    main()
