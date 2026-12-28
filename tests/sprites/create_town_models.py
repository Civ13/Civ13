#!/usr/bin/env python3
"""Assembly benches, anvils and the furniture of towns, drawn from every side for the 2.5D view.

They are solid models (create_solid_models.py) in the colours of their own 2D pictures. Each
stands for the icon_state of the same name, so whatever shows that one has its pictures.

  python3 tests/sprites/create_town_models.py icons/effects/tilt_town.dmi
"""
from __future__ import annotations

import argparse
import math
from functools import partial
from pathlib import Path

from create_furnace_models import dmi_bytes
from create_solid_models import FOOT, OBJ, SIZE, SQUASH, TILE, Picture, Solid, mix

WOOD, LIGHT, BROWN, DEEP, SHADE = (124, 84, 48), (156, 110, 66), (92, 60, 34), (62, 40, 24), (46, 31, 20)
PINE, PALE_PINE, OAK = (204, 170, 116), (232, 204, 152), (160, 126, 80)
STEEL, BRIGHT, GREY, SLATE, IRON = (164, 170, 184), (206, 212, 222), (116, 122, 138), (84, 88, 100), (50, 52, 64)
LEATHER, TAN, HIDE = (156, 100, 58), (190, 132, 82), (118, 72, 40)
FIRE, GLOW = (253, 133, 0), (255, 178, 52)
TOP = 12  # how high the top of a bench is


# ---------------------------------------------------------------- benches
def bench(top=LIGHT, edge=WOOD):
    """A bench with four legs, a rail all round under its top and a shelf near the floor."""
    s = Solid(32, 23, 46, 0, 5)
    for x in (3, 26):
        for y in (2, 17):
            s.box(x - 1, y - 1, 0, x + 4, y + 4, 1, SHADE).box(x, y, 1, x + 3, y + 3, 10, lambda px, py, pz, x=x: BROWN if px > x else WOOD)
    s.box(4, 3, 3, 28, 19, 4, lambda x, y, z: BROWN if (y - 3) % 8 else DEEP)
    s.box(4, 2, 7, 28, 4, 10, BROWN).box(4, 18, 7, 28, 20, 10, BROWN).box(3, 4, 7, 5, 18, 10, BROWN).box(27, 4, 7, 29, 18, 10, BROWN)
    return s.box(1, 0, 10, 31, 22, TOP, lambda x, y, z: mix(top, edge, 0.35) if y in (7, 15) and z == TOP - 1 else top if z == TOP - 1 else edge)


def block(s, x, y, w, d, h, colour, z=TOP):
    return s.box(x, y, z, x + w, y + d, z + h, colour)


def heap(s, cx, cy, rx, ry, h, colours, z=TOP):
    """Shavings or feathers swept together."""
    for up in range(h):
        k = 1 - up / h * 0.8
        s.drum(cx, cy, rx * k, ry * k, z + up, z + up + 1, lambda x, y, z_, out: colours[(x * 5 + y * 3 + z_ * 7) % len(colours)])
    return s


def tool_bench():
    s = bench()
    block(s, 2, 3, 6, 6, 7, lambda x, y, z: LIGHT if z == TOP + 6 else WOOD).box(1, 3, TOP + 1, 2, 9, TOP + 5, SLATE)  # the vice, its steel jaw outside
    block(s, 8, 5, 11, 5, 1, PALE_PINE)
    for i in range(6):  # a plane with its iron standing out of it
        block(s, 17, 11, 3 if i < 3 else 2, 7 - i, 1, STEEL if i < 3 else BRIGHT, TOP + i)
    block(s, 6, 13, 9, 3, 1, OAK)
    block(s, 23, 7, 6, 5, 4, lambda x, y, z: WOOD if z < TOP + 3 else LIGHT).box(25, 9, TOP + 4, 27, 11, TOP + 12, PINE)  # a mallet on its head
    return s.box(8, 6, 4, 13, 13, 7, GREY).box(15, 5, 4, 24, 12, 6, OAK)


def armor_bench():
    s = bench()
    for i, y in enumerate((4, 5, 6)):  # folded hides
        block(s, 2, y, 9 - i, 9 - i, 1, ((160, 146, 118), (202, 188, 158), (232, 222, 196))[i], TOP + i)
    s.box(15, 10, TOP, 17, 12, TOP + 4, BROWN).box(12, 8, TOP, 20, 14, TOP + 1, DEEP)

    def coat(x, y, z, out):
        up = z - TOP
        if out > 0.8 and up in (6, 11) and (x + y) % 3 == 0:
            return BRIGHT
        return HIDE if up in (3, 8) else TAN if x < 14 else LEATHER

    s.drum(16, 11, 5.4, 3.6, TOP + 3, TOP + 5, coat).drum(16, 11, 4.6, 3.2, TOP + 5, TOP + 9, coat).drum(16, 11, 5.6, 3.6, TOP + 9, TOP + 14, coat)
    s.box(9, 9, TOP + 11, 12, 13, TOP + 14, LEATHER).box(20, 9, TOP + 11, 23, 13, TOP + 14, HIDE).drum(16, 11, 2.4, 2.2, TOP + 14, TOP + 16, HIDE)
    s.line((23, 5, TOP), (28, 9, TOP + 1), SLATE, 2)  # a hammer and an awl
    return s.box(27, 8, TOP, 30, 12, TOP + 3, STEEL).line((22, 15, TOP), (28, 14, TOP), GREY)


def grindstone(s, cx, y, cz):
    for x in (cx - 5, cx + 4):
        s.box(x, y - 2, TOP, x + 2, y + 5, cz + 1, BROWN)
    s.roll(cx + 0.5, cz + 0.5, 5.2, y, y + 3, lambda x, y_, z, out: (122, 120, 114) if out < 0.35 else (156, 154, 146) if out < 0.8 else (190, 188, 180))
    return s.line((cx - 4, y + 1, cz), (cx + 5, y + 1, cz), SLATE)


def weapon_bench():
    s = bench()
    s.box(1, 16, TOP, 3, 19, TOP + 10, BROWN).box(15, 16, TOP, 17, 19, TOP + 10, BROWN).box(1, 16, TOP + 7, 17, 18, TOP + 9, WOOD)
    for x, up in ((4, 14), (8, 11), (12, 14)):  # spears in their rack
        s.box(x, 14, TOP, x + 1, 15, TOP + up, PINE).box(x - 1, 14, TOP + up, x + 2, 15, TOP + up + 3, BRIGHT).box(x, 14, TOP + up + 3, x + 1, 15, TOP + up + 5, STEEL)
    return grindstone(s, 23, 8, TOP + 6)


def fletcher_bench():
    s = bench().drum(6, 13, 4, 3.6, TOP, TOP + 7, lambda x, y, z, out: (214, 150, 110) if z == TOP + 6 else (184, 116, 80))
    for k, (x, y) in enumerate(((3, 12), (5, 14), (7, 12), (8, 14), (5, 11))):  # arrows, feathers up
        s.box(x, y, TOP + 6, x + 1, y + 1, TOP + 13, PINE)
        s.box(x, y - 1, TOP + 12, x + 1, y + 2, TOP + 17, (246, 244, 236) if k % 2 else (206, 64, 52))
    s.box(12, 4, TOP, 27, 5, TOP + 1, PALE_PINE).box(27, 3, TOP, 30, 6, TOP + 1, BRIGHT).box(11, 3, TOP, 14, 6, TOP + 2, (206, 64, 52))
    for x in (15, 20, 25):  # white feathers stuck in a strip of wood
        s.line((x, 13, TOP + 1), (x + 2, 13, TOP + 5), (246, 244, 236), 2)
    return s.box(14, 12, TOP, 29, 15, TOP + 1, OAK).box(12, 2, 7, 20, 3, 10, OAK)


def toolsmith_bench():
    s = bench((128, 132, 144), SLATE)
    for x, y, z, colour in ((2, 6, 0, BRIGHT), (6, 6, 0, (240, 160, 104)), (10, 6, 0, STEEL), (4, 6, 2, (240, 160, 104)), (8, 6, 2, BRIGHT), (6, 6, 4, STEEL)):  # ingots
        block(s, x, y, 3, 7, 2, colour, TOP + z)
    block(s, 13, 4, 6, 3, 1, PINE)
    block(s, 18, 9, 3, 5, 5, lambda x, y, z: GREY if z == TOP + 4 else SLATE)
    s.box(24, 10, TOP, 26, 12, TOP + 14, PINE).box(22, 10, TOP + 13, 29, 12, TOP + 15, STEEL)  # a pickaxe on its handle
    s.box(20, 10, TOP + 12, 23, 12, TOP + 14, BRIGHT).box(28, 10, TOP + 12, 31, 12, TOP + 14, GREY)
    return s.line((10, 6, 4), (13, 12, 4), GREY).line((13, 6, 4), (10, 12, 4), GREY).box(17, 6, 4, 23, 13, 7, HIDE)


def bow(s, x, y, z, high, out, colour):
    """A bow standing on its end, its string to the left."""
    for i in range(high):
        s.box(x + round(out * math.sin(math.pi * (i + 0.5) / high)), y, z + i, x + 2 + round(out * math.sin(math.pi * (i + 0.5) / high)), y + 2, z + i + 1, colour)
    return s.box(x, y, z, x + 1, y + 1, z + high, PALE_PINE)


def bowyer_bench():
    s = bench().box(3, 9, TOP, 10, 15, TOP + 1, BROWN).box(6, 11, TOP, 8, 13, TOP + 16, WOOD)  # a crossbow on its stand
    for way in (-1, 1):
        for i in range(6):
            x = 7 + way * (1 + i)
            s.box(min(x, x + way), 11, TOP + 14 - i, max(x, x + way) + 1, 13, TOP + 15 - i, PINE)
        s.line((7 + way * 6, 12, TOP + 8), (7, 12, TOP + 5), PALE_PINE)
    heap(s, 15.5, 8, 4.5, 4, 3, (PALE_PINE, PINE, (190, 168, 118)))
    bow(s, 23, 11, TOP, 18, 5, BROWN)
    return s.box(8, 6, 4, 22, 11, 6, OAK)


def little_anvil(s, x, y, z):
    s.box(x + 2, y + 1, z, x + 6, y + 4, z + 1, SLATE).box(x + 3, y + 1, z + 1, x + 5, y + 4, z + 3, GREY)
    return s.box(x, y, z + 3, x + 8, y + 5, z + 5, lambda px, py, pz: STEEL if pz == z + 4 else GREY)


def armourer_bench():
    s = bench()
    block(s, 2, 7, 7, 7, 4, lambda x, y, z: LIGHT if z == TOP + 3 else WOOD)
    little_anvil(s, 1, 8, TOP + 4)
    s.box(4, 9, TOP + 9, 10, 11, TOP + 10, PINE).box(3, 8, TOP + 9, 5, 12, TOP + 11, STEEL)
    s.box(12, 7, TOP, 22, 16, TOP + 1, SLATE)
    # a breastplate on its stand: hips, waist, chest and an open neck
    for z, (wide, deep) in enumerate(((5.4, 4), (4.8, 3.6), (3.9, 3), (3.8, 2.9), (4.4, 3.2), (5, 3.6), (5.4, 3.8), (5.6, 3.8), (5.6, 3.6), (5, 3.2), (3.6, 2.6)), 1):
        s.drum(17, 11.5, wide, deep, TOP + z, TOP + z + 1, lambda x, y, z_, out: LEATHER if z_ == TOP + 3 else IRON if z_ == TOP + 11 and out < 0.7 else GREY if x == 17 and y < 11 else BRIGHT if x < 17 else STEEL)
    s.box(10, 10, TOP + 8, 13, 13, TOP + 11, BRIGHT).box(21, 10, TOP + 8, 24, 13, TOP + 11, GREY)
    for z in range(6):  # a helmet with bars before the face
        s.drum(26.5, 10, 3.5 - max(0, z - 3) * 0.9, 3.5 - max(0, z - 3) * 0.9, TOP + z, TOP + z + 1, lambda x, y, z_, out: SLATE if y < 8 and z_ < TOP + 4 and x % 2 else BRIGHT if x < 26 else STEEL)
    s.box(8, 0, 5, 15, 1, TOP, lambda x, y, z: mix(GREY, STEEL, (z % 3) * 0.3)).box(8, 0, TOP, 15, 5, TOP + 1, GREY)  # mail hung over the edge
    return s.box(18, 4, 4, 23, 9, 7, HIDE).box(24, 5, 4, 27, 9, 5, (236, 200, 96))


def joiner_bench():
    s = bench()
    block(s, 2, 5, 5, 8, 7, lambda x, y, z: LIGHT if z == TOP + 6 else WOOD).box(7, 7, TOP + 3, 12, 9, TOP + 5, PINE)
    block(s, 8, 14, 8, 3, 1, STEEL)
    for x in (14, 20):  # a stool in the making
        for y in (7, 13):
            s.box(x, y, TOP, x + 2, y + 2, TOP + 8, PALE_PINE if y < 10 else PINE)
    s.box(13, 6, TOP + 8, 23, 16, TOP + 10, lambda x, y, z: PALE_PINE if z == TOP + 9 else PINE).box(14, 8, TOP + 3, 22, 9, TOP + 4, OAK)
    s.box(14, 14, TOP + 10, 16, 16, TOP + 18, PALE_PINE).box(16, 14, TOP + 15, 17, 16, TOP + 18, OAK)
    heap(s, 27, 11, 3.6, 5, 4, (PALE_PINE, PINE, OAK))
    s.box(7, 0, 5, 16, 2, 10, lambda x, y, z: LIGHT if z == 9 else WOOD).box(11, 0, 2, 12, 1, 9, PALE_PINE)  # its vice, in front
    return heap(s, 12, 6, 4, 3, 1, (PALE_PINE, PINE), 0)


# ---------------------------------------------------------------- anvils
def hot(s, x, y, z, wide, deep):
    """A piece of hot iron on the face of an anvil. sparks() fly from it."""
    s.hot = (s.x + x + wide / 2, s.y + y + deep / 2, z + 1)
    return s.box(x, y, z, x + wide, y + deep, z + 1, lambda px, py, pz: GLOW if x < px < x + wide - 1 else FIRE)


def sparks(view, at, angle, frame):
    """-> a copy of the picture with what flies from the blow of a hammer, as in the 2D pictures: up, out, down and gone."""
    view, (cx, cy, z) = view.copy(), at
    for n in range(6 if frame < 3 else 0):
        way = n * math.pi / 3 + 0.4
        out, up = (3, 2 + n % 2) if frame == 0 else (5.5, 4 + n % 3) if frame == 1 else (8, 1 + 4 * (n % 2))
        x, y = cx - TILE / 2 + out * math.cos(way), cy - TILE / 2 + out * math.sin(way)
        across, away = x * math.cos(angle) - y * math.sin(angle), x * math.sin(angle) + y * math.cos(angle)
        view.putpixel((math.floor(across + SIZE[0] / 2), math.floor(SIZE[1] - FOOT - away * SQUASH - z - up)), (*FIRE, 255))
    return view


def horn(s, first, last, middle, top, small, big, colour, face, power=0.8):
    """The pointed end of an anvil, from its tip at first to its body at last."""
    for x in range(first, last):
        half = small + (big - small) * ((x - first) / (last - first)) ** power
        for y in range(s.d):
            for z in range(top - 8, top):
                if math.hypot(y + 0.5 - middle, (z + 0.5 - top) * 0.62) <= half:
                    s.set(x, y, z, face if z == top - 1 else colour)
    return s


def iron_anvil(steel_face=False, use=False):
    body, dark, face = (64, 64, 66), (43, 43, 45), (80, 80, 83)
    s = Solid(32, 12, 24, 1, 10).box(9, 1, 0, 22, 11, 2, dark)
    for z, wide, deep in ((2, 5, 4), (3, 4, 3), (4, 3.5, 2.6), (5, 3.5, 2.6), (6, 4, 3), (7, 5, 3.4), (8, 6.5, 4)):
        s.box(round(15.5 - wide), round(6 - deep), z, round(15.5 + wide), round(6 + deep), z + 1, dark if z == 2 else body)
    s.box(10, 2, 9, 29, 10, 13, body).box(10, 2, 13, 29, 10, 14, face)
    horn(s, 0, 10, 6, 13, 0.9, 4, body, face)
    if steel_face:
        s.box(10, 2, 13, 29, 10, 14, lambda x, y, z: (182, 194, 208)).box(10, 2, 12, 29, 10, 13, (138, 150, 166))
    s.box(26, 5, 13, 28, 7, 14, dark)  # the square hole at its heel
    return hot(s, 14, 4, 14, 5, 4) if use else s


def steel_anvil(use=False):
    body, dark, face = (77, 83, 91), (56, 56, 70), (98, 106, 114)
    s = Solid(32, 14, 26, 1, 9)
    for x in (6, 20):
        for y in (1, 9):
            s.box(x, y, 0, x + 5, y + 4, 3, dark)
    s.box(7, 2, 1, 24, 12, 4, dark).box(10, 4, 4, 21, 10, 9, body).box(9, 3, 9, 23, 11, 11, body)
    s.box(7, 2, 11, 25, 12, 16, lambda x, y, z: face if z == 15 else body)
    horn(s, 1, 7, 7, 16, 2, 5, body, face, 1)
    s.box(22, 6, 15, 24, 8, 16, dark)
    return hot(s, 13, 5, 16, 6, 4) if use else s


def stone_anvil(use=False):
    s = Solid(24, 18, 22, 4, 7)
    shades = ((92, 92, 92), (82, 82, 82), (72, 72, 72))
    for z in range(13):
        k = 1 if z < 4 else 1 - ((z - 4) / 9) ** 2 * 0.45

        def grain(x, y, z_, out):
            return shades[0] if z_ == 12 else shades[int((math.sin(x * 0.9) + math.sin(y * 1.1 + 2) + math.sin(z_ * 0.8 + 1) + 3) / 2.01)]

        s.drum(12, 8.5, 10.4 * k, 7.4 * k, z, z + 1, grain)
    return hot(s, 9, 7, 13, 5, 4) if use else s


# ---------------------------------------------------------------- furniture
def cased(icon, state, lid, deep, left=0, right=0, side=None, foot=0):
    """A case with the picture's lower rows on its front and the first lid rows, which show it from above, on its top.

    left and right columns of the picture hang beside it, such as an open door."""
    pic = Picture.of(icon, state)
    wide, high = pic.w - left - right, pic.h - lid
    s = Solid(pic.w, deep + 8, high + 1, (TILE - wide) // 2 - left, (TILE - deep) // 2 - 4)
    edge = side or mix(pic.at(left + 1, pic.h - 4), pic.at(left + 1, lid + 2), 0.5)
    s.box(left, 4, foot, left + wide, 4 + deep, high, lambda x, y, z: mix(edge, (0, 0, 0), 0.12) if z == foot else edge)
    for x in range(wide):
        for y in range(deep):  # its top, drawn out to how deep it is
            s.set(left + x, 4 + y, high - 1, pic.at(left + x, lid - 1 - min(lid - 1, y * lid // deep)))
    if foot:
        for x in (left, left + wide - 2):
            for y in (4, 2 + deep):
                s.box(x, y, 0, x + 2, y + 2, foot, mix(edge, (0, 0, 0), 0.5))
    for row in range(lid, pic.h):
        for x in range(pic.w):
            if pic.solid(x, row):
                hangs = x < left or x >= left + wide
                s.set(x, 3 if hangs else 4, pic.h - 1 - row, pic.at(x, row))
    return s


def oil_drum(state):
    pic = Picture.of(OBJ + "junk.dmi", state)
    body, dark, lid = pic.at(pic.w // 2, 14), pic.at(pic.w // 2, pic.h - 2), pic.at(pic.w // 2, 4)
    s = Solid(24, 24, 24, 4, 4)
    for z in range(22):
        hoop = z in (0, 1, 20, 21)
        s.drum(12, 12, 9.6, 9.6, z, z + 1, dark if hoop else mix(body, (255, 255, 255), 0.12) if z in (7, 14) else body)
    s.drum(12, 12, 8.2, 8.2, 21, 22, lid)
    return s.box(7, 14, 21, 10, 16, 22, dark)


def crate(state):
    s = cased(OBJ + "storage.dmi", state, 14, 20)
    pic = Picture.of(OBJ + "storage.dmi", state)
    wood, trim = pic.at(8, 25), pic.at(1, 20)
    for z in range(0, s.h - 1):  # the same boards round its other sides
        for i in range(20):
            for x, y in ((0, 4 + i), (pic.w - 1, 4 + i)):
                s.set(x, y, z, trim if i in (0, 1, 18, 19) or z in (0, s.h - 2) else wood)
        for x in range(pic.w):
            s.set(x, 23, z, trim if x in (0, 1, pic.w - 2, pic.w - 1) or z in (0, s.h - 2) else wood)
    return s


def gun_bench():
    pic = Picture.of(OBJ + "structures.dmi", "gunbench1")
    s = Solid(pic.w, 24, 26, (TILE - pic.w) // 2, 5)
    wood, iron = pic.at(12, 14), pic.at(1, pic.h - 2)
    for x in (0, pic.w - 2):
        for y in (1, 19):
            s.box(x, y, 0, x + 2, y + 2, 10, iron)
    s.box(0, 1, 7, pic.w, 3, 10, iron).box(0, 19, 7, pic.w, 21, 10, iron)
    s.box(0, 0, 10, pic.w, 21, 12, lambda x, y, z: pic.at(x, 18 - min(8, y * 9 // 19)) if z == 11 else mix(wood, (0, 0, 0), 0.25))
    s.box(0, 20, 10, pic.w, 22, 23, mix(wood, (0, 0, 0), 0.2))  # the board its tools hang on
    for row in range(10):
        for x in range(pic.w):
            s.set(x, 20, 22 - row, pic.at(x, row))
    return s


THINGS = {
    "tool_bench": tool_bench,
    "armor_bench": armor_bench,
    "weapon_bench": weapon_bench,
    "fletcher_bench": fletcher_bench,
    "toolsmith_bench": toolsmith_bench,
    "bowyer_bench": bowyer_bench,
    "armourer_bench": armourer_bench,
    "joiner_bench": joiner_bench,
}
for _name, _anvil in (("iron", iron_anvil), ("steelfaced", partial(iron_anvil, True)), ("steel", steel_anvil), ("stone", stone_anvil)):
    THINGS[f"{_name}_anvil"] = _anvil
    THINGS[f"{_name}_anvil_use"] = partial(_anvil, use=True)


TOWN = OBJ + "modern_structures.dmi"
THINGS.update({
    **{f"barrel{n}": partial(oil_drum, f"barrel{n}") for n in range(1, 6)},
    "densecrate": partial(crate, "densecrate"),
    "densecrate_open": partial(crate, "densecrate_open"),
    "gunbench1": gun_bench,
    "stove": partial(cased, TOWN, "stove", 11, 18),
    "gasstove": partial(cased, TOWN, "gasstove", 13, 18),
    "TV": partial(cased, TOWN, "TV", 5, 15, side=(42, 42, 42), foot=1),
    "TV_b": partial(cased, TOWN, "TV_b", 5, 15, side=(42, 42, 42), foot=1),
    "TV_wn": partial(cased, TOWN, "TV_wn", 5, 15, side=(42, 42, 42), foot=1),
    **{f"washing_machine_{n}": partial(cased, TOWN, f"washing_machine_{n}", 7, 14, left=0 if n in (2, 4, 5) else 7) for n in range(1, 6)},
    "filingcabinet": partial(cased, OBJ + "bureaucracy.dmi", "filingcabinet", 8, 14),
    "tallcabinet": partial(cased, OBJ + "bureaucracy.dmi", "tallcabinet", 8, 14),
    "chestdrawer": partial(cased, OBJ + "bureaucracy.dmi", "chestdrawer", 7, 14),
})
ROUND = {f"barrel{n}" for n in range(1, 6)}  # the same from everywhere


def pictures(name):
    """-> its frames from every side: one, or four of an anvil in use."""
    s = THINGS[name]()
    views = s.views(SIZE, FOOT, 16 if name in ROUND else None)
    return [[sparks(view, s.hot, step * 2 * math.pi / len(views), frame) for frame in range(4)] if hasattr(s, "hot") else [view] for step, view in enumerate(views)]


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("icon", type=Path, help="the icon file to write")
    args = parser.parse_args()
    args.icon.write_bytes(dmi_bytes({f"{name}-{step}": frames for name in THINGS for step, frames in enumerate(pictures(name))}, 1))


if __name__ == "__main__":
    main()
