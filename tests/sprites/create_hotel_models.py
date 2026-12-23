#!/usr/bin/env python3
"""The furniture of Hotel Delphine, seen from its one fixed view (tools/discord_activity/public/hotel-room.js).

Its map is turned by 45 degrees and squashed like every tilted view, and never turns. So a thing needs only one
picture for each way it can face, which are the four directions of its state. Chairs, the piano and other things the
game already has solid models of come from create_solid_models.py; the rest are built here the same way.

Its walls and floors are flat pictures, 32 by 64 and 32 by 32 pixels, which the page lays along the walls and the
ground. A wall is grey where the room's own colour goes.

  python3 tests/sprites/create_hotel_models.py icons/effects/hotel_models.dmi --walls icons/effects/hotel_walls.dmi
"""
from __future__ import annotations

import argparse
import io
import math
import sys
from functools import partial
from pathlib import Path

from PIL import Image, ImageDraw, PngImagePlugin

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


def wall(*things):
    """One tile of wall: painted above, panelled below, with whatever hangs on it. Rows count from the top."""
    im = Image.new("RGBA", (32, 64), (200, 200, 200, 255))
    draw = ImageDraw.Draw(im)
    draw.rectangle((0, 0, 31, 2), LINEN)
    draw.rectangle((0, 3, 31, 3), LINEN_SHADE)
    draw.rectangle((0, 41, 31, 63), LINEN_SHADE)
    draw.rectangle((0, 40, 31, 41), LINEN)
    draw.rectangle((0, 42, 31, 42), (184, 174, 160))
    draw.rectangle((4, 46, 27, 57), (218, 210, 197), (196, 186, 172))
    draw.rectangle((0, 60, 31, 63), LINEN)
    for thing in things:
        thing(draw)
    return im


def lift(left):
    def door(draw):
        near, far = (31, 4) if left else (0, 27)
        draw.rectangle((min(near, far), 14, max(near, far), 63), BRASS_DARK)
        inner = (7, 17, 31, 63) if left else (0, 17, 24, 63)
        draw.rectangle(inner, BRASS)
        for x in range(inner[0] + 3, inner[2], 7):  # a fan of thin lines, as on a lift of the thirties
            draw.line((x, 20, x, 60), mix_ink(BRASS, 0.12))
        draw.line((31, 17, 31, 63) if left else (0, 17, 0, 63), BRASS_DARK)
        if left:
            draw.rectangle((1, 36, 2, 40), CORAL)
    return door


def mix_ink(colour, t):
    return tuple(int(v) for v in mix(colour, (0, 0, 0), t))


def room_door(draw):
    draw.rectangle((3, 12, 28, 63), WOOD_DARK)
    draw.rectangle((5, 14, 26, 63), WOOD)
    for box in ((8, 18, 23, 34), (8, 40, 23, 58)):
        draw.rectangle(box, WOOD, WOOD_DARK)
    draw.rectangle((22, 36, 24, 38), BRASS)


def window(draw):
    draw.rectangle((3, 9, 28, 36), LINEN)
    for y in range(11, 35):  # the sea at dusk
        t = (y - 11) / 14
        draw.line((5, y, 26, y), mix_ink(mix((64, 92, 132), (236, 170, 134), t), 0) if y < 25 else mix_ink(mix((70, 104, 128), (40, 66, 92), (y - 25) / 10), 0))
    draw.rectangle((15, 10, 16, 35), LINEN)
    draw.rectangle((1, 7, 4, 38), CORAL_DARK)
    draw.rectangle((27, 7, 30, 38), CORAL_DARK)
    draw.rectangle((1, 6, 30, 7), BRASS)


def picture(draw):
    draw.rectangle((5, 12, 26, 32), BRASS)
    draw.rectangle((7, 14, 24, 30), (232, 222, 200))
    draw.rectangle((7, 24, 24, 30), TEAL)
    draw.ellipse((13, 17, 18, 22), CORAL_LIGHT)


def mirror(draw):
    draw.rectangle((3, 10, 28, 36), BRASS_DARK)
    draw.rectangle((5, 12, 26, 34), (150, 178, 184))
    draw.line((8, 30, 16, 14), (188, 208, 210), 2)


def keys(draw):
    """Pigeonholes for keys and letters."""
    draw.rectangle((1, 8, 30, 36), WOOD_DARK)
    for row in range(3):
        for column in range(3):
            x, y = 3 + column * 9, 10 + row * 9
            draw.rectangle((x, y, x + 7, y + 7), mix_ink(WOOD_DARK, 0.35))
            if (row * 2 + column) % 3:
                draw.rectangle((x + 3, y + 1, x + 4, y + 5), BRASS)


WALLS = {"plain": (), "lift_left": (lift(True),), "lift_right": (lift(False),), "door": (room_door,), "window": (window,), "picture": (picture,), "mirror": (mirror,), "keys": (keys,)}


def floors():
    """Plain on purpose: no checks and no stripes that stand out."""
    boards, carpet = Image.new("RGBA", (32, 32), (168, 124, 84, 255)), Image.new("RGBA", (32, 32), (196, 178, 152, 255))
    draw = ImageDraw.Draw(boards)
    for y in range(0, 32, 8):
        draw.line((0, y, 31, y), (161, 118, 79))
        draw.line(((y * 5 + 7) % 32, y, (y * 5 + 7) % 32, y + 7), (161, 118, 79))
    draw = ImageDraw.Draw(carpet)
    for k in range(60):
        draw.point((k * 37 % 32, k * 53 % 32), (191, 173, 147))
    return {"boards": boards, "carpet": carpet}


def save(path, sheet, text):
    info = PngImagePlugin.PngInfo()
    info.add_text("Description", "\n".join([*text, "# END DMI", ""]), zip=True)
    out = io.BytesIO()
    sheet.save(out, "PNG", pnginfo=info, optimize=True)
    path.write_bytes(out.getvalue())


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("icon", type=Path, help="the icon file to write")
    parser.add_argument("--walls", type=Path, help="the icon file to write the walls and floors to")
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
    save(args.icon, sheet, text)
    if args.walls:
        flat = [*((name, wall(*things)) for name, things in WALLS.items()), *floors().items()]
        sheet = Image.new("RGBA", (32 * len(flat), 64))
        text = ["# BEGIN DMI", "version = 4.0", "\twidth = 32", "\theight = 64"]
        for at, (name, im) in enumerate(flat):
            sheet.paste(im, (at * 32, 64 - im.height))
            text += [f'state = "{name}"', "\tdirs = 1", "\tframes = 1"]
        save(args.walls, sheet, text)
    if args.sheet:
        back = Image.new("RGBA", sheet.size, (150, 140, 128, 255))
        back.alpha_composite(sheet)
        back.save(args.sheet)


if __name__ == "__main__":
    main()
