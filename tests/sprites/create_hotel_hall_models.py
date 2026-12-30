#!/usr/bin/env python3
"""The furniture and stage gear of the Rave Hall in Hotel Delphine, seen from the hotel's one fixed view.

It is drawn as create_hotel_models.py explains, a little larger, since speakers and trusses are tall. What the game has a
solid model of comes from there; the rest is built here. Everything is plain: no checks, no bold stripes.

  python3 tests/sprites/create_hotel_hall_models.py            write icons/effects/hotel_hall.dmi
  python3 tests/sprites/create_hotel_hall_models.py --check    compare with it
"""
from __future__ import annotations

import argparse
import io
import math
import sys
from functools import partial
from multiprocessing import Pool
from pathlib import Path

from PIL import Image, PngImagePlugin

sys.path.insert(0, str(Path(__file__).resolve().parent))
from create_concert_solids import THINGS as GEAR  # noqa: E402
from create_hotel_models import BRASS, BRASS_DARK, CORAL, LINEN, LINEN_SHADE, TEAL, TEAL_DARK, WAYS, WOOD, WOOD_DARK, WOOD_LIGHT, grain  # noqa: E402
from create_solid_models import CASE, INK, PALE, ROOT, STEEL, WHITE, Solid, desktop, mix  # noqa: E402
from create_solid_models import THINGS as GAME  # noqa: E402
from dmi_compare import same_dmi  # noqa: E402

SHEET, SIZE, FOOT = ROOT / "icons/effects/hotel_hall.dmi", (112, 144), 40
BRIGHT, DULL, LACE = (104, 108, 122), (60, 62, 73), (78, 81, 94)  # painted steel of the rig, as in the film
GLASS, GLASS_EDGE = (120, 160, 172), (178, 214, 222)
NAVY, NAVY_DARK, NAVY_LIGHT = (52, 64, 98), (36, 45, 72), (76, 92, 132)
VIOLET, SEA, ROSE = (122, 92, 255), (34, 166, 200), (198, 75, 154)
BOTTLES = ((92, 132, 88), (168, 108, 56), (150, 62, 56), (112, 150, 168), (196, 160, 92))


def legs(s, places, high, colour, wide=2):
    for x, y in places:
        s.box(x, y, 0, x + wide, y + wide, high, colour)
    return s


def bottle(s, x, y, z, colour):
    s.box(x, y, z, x + 2, y + 2, z + 4, colour).box(x, y, z + 4, x + 1, y + 1, z + 6, mix(colour, (0, 0, 0), 0.3))


def mug(s, x, y, z):
    s.drum(x, y, 1.7, 1.7, z, z + 4, (206, 158, 74)).drum(x, y, 1.7, 1.7, z + 4, z + 5, LINEN)


# ---------------------------------------------------------------- the stage
def guitar_amp():
    s = Solid(28, 16, 30, 2, 8).box(0, 0, 1, 28, 16, 30, CASE).box(2, 0, 3, 26, 1, 22, (66, 62, 70)).box(2, 0, 23, 26, 1, 28, (92, 84, 74))
    for x in range(5, 24, 4):
        s.box(x, 0, 25, x + 2, 1, 27, LINEN_SHADE)
    s.set(24, 0, 25, CORAL)
    return s.box(9, 5, 29, 19, 9, 30, STEEL)


def mic_stand():
    s = Solid(16, 16, 40, 8, 8).drum(8, 8, 6, 6, 0, 1, INK).drum(8, 8, 1.1, 1.1, 1, 33, STEEL)
    return s.line((8, 8, 32), (8, 11, 35), STEEL).box(7, 10, 34, 10, 14, 37, INK).box(7, 13, 34, 10, 15, 38, (150, 154, 166))


def hazer():
    s = Solid(24, 18, 14, 4, 7).box(0, 0, 1, 24, 18, 12, CASE).box(0, 0, 12, 24, 18, 13, (62, 63, 74)).drum(12, 9, 4, 4, 13, 14, DULL)
    return s.box(8, 0, 4, 16, 1, 9, INK).box(20, 0, 5, 21, 1, 6, (112, 196, 120))


def confetti():
    s = Solid(24, 24, 32, 4, 4).drum(12, 12, 9, 9, 0, 4, DULL)
    s.line((5, 12, 3), (5, 12, 18), STEEL, 2).line((18, 12, 3), (18, 12, 18), STEEL, 2)
    for z in range(8, 30):
        s.drum(12, 14 - (z - 8) * 0.25, 5, 5, z, z + 1, (74, 82, 112) if z < 27 else BRIGHT)
    return s.drum(12, 8.5, 3.6, 3.6, 29, 30, INK)


def crowd_barrier():
    s = Solid(32, 14, 28, 0, 9).box(0, 5, 2, 32, 7, 24, (92, 96, 110)).box(0, 4, 24, 32, 8, 27, (42, 42, 50))
    for x in (0, 30):
        s.box(x, 4, 0, x + 2, 8, 24, DULL)
    for x in (4, 26):
        s.line((x, 7, 20), (x, 13, 1), DULL, 2)
    return s.box(0, 0, 0, 32, 5, 1, DULL)


def lamp_head(s, x, y, z, front=0):
    """A round lamp of five by five that looks to the south."""
    s.box(x, y + 1, z, x + 8, y + 8, z + 8, CASE).box(x + 1, y, z + 1, x + 7, y + 1, z + 7, (206, 214, 240)).box(x + 1, y + 8, z + 2, x + 7, y + 9, z + 6, DULL)


def light_stand():
    s = Solid(30, 24, 62, 1, 4).drum(15, 12, 1.4, 1.4, 4, 50, STEEL)
    for a in range(3):
        s.line((15, 12, 12), (15 + 9 * math.cos(a * 2.1 + 0.5), 12 + 9 * math.sin(a * 2.1 + 0.5), 0), DULL, 2)
    s.box(2, 11, 50, 28, 13, 52, STEEL)
    for x in (1, 11, 21):
        lamp_head(s, x, 7, 52)
    return s


def follow_spot():
    s = Solid(24, 28, 40, 4, 3).drum(12, 14, 1.8, 1.8, 3, 26, STEEL)
    for a in range(3):
        s.line((12, 14, 10), (12 + 9 * math.cos(a * 2.1 + 0.5), 14 + 9 * math.sin(a * 2.1 + 0.5), 0), DULL, 2)
    s.box(5, 12, 24, 7, 16, 32, DULL).box(17, 12, 24, 19, 16, 32, DULL).box(5, 12, 24, 19, 16, 26, DULL)
    return s.roll(12, 32, 5.5, 3, 26, CASE).roll(12, 32, 4.5, 2, 3, (232, 236, 250)).box(9, 24, 37, 15, 26, 39, DULL)


# ---------------------------------------------------------------- bars and lounges
def back_shelf(wine=False):
    """The shelf behind a bar, a dark back with three rows of bottles."""
    s = Solid(32, 14, 46, 0, 18).box(0, 11, 0, 32, 14, 46, WOOD_DARK).box(0, 1, 0, 32, 11, 14, grain(WOOD)).box(0, 0, 14, 32, 14, 16, WOOD_LIGHT)
    s.box(0, 1, 16, 2, 11, 46, WOOD_DARK).box(30, 1, 16, 32, 11, 46, WOOD_DARK).box(0, 1, 44, 32, 14, 46, WOOD)
    for z in (28, 36):
        s.box(2, 3, z, 30, 11, z + 1, WOOD_LIGHT)
    for row, z in enumerate((16, 29, 37)):
        for i in range(5):
            if wine and row:  # lying bottles, their necks to the front
                s.roll(6 + i * 5, z + 2.5, 1.9, 4, 10, (74, 34, 46) if (i + row) % 2 else (52, 74, 56))
            else:
                bottle(s, 4 + i * 5, 5, z, BOTTLES[(i * 3 + row * 2 + wine) % 5])
    return s


def high_table():
    s = Solid(28, 28, 32, 2, 2).drum(14, 14, 7, 7, 0, 2, DULL).drum(14, 14, 2, 2, 2, 25, STEEL).drum(14, 14, 12.5, 12.5, 25, 27, lambda x, y, z, out: (226, 222, 214) if out < 0.92 else (178, 172, 162))
    mug(s, 9, 13, 27)
    s.drum(19, 17, 1.6, 1.6, 27, 30, GLASS_EDGE)
    return s


def keg():
    s = Solid(22, 22, 32, 5, 5).drum(11, 11, 9, 9, 0, 26, lambda x, y, z, out: (124, 128, 140) if z in (0, 8, 17, 25) else (176, 180, 190))
    return s.drum(11, 11, 6.5, 6.5, 25, 26, (96, 100, 112)).drum(11, 11, 1.5, 1.5, 26, 31, STEEL)


def glass_table(wine=False):
    s = Solid(30, 26, 26, 1, 3)
    legs(s, ((3, 3), (25, 3), (3, 21), (25, 21)), 13, STEEL)
    s.box(3, 4, 4, 27, 22, 5, (96, 104, 112)).box(0, 0, 13, 30, 26, 15, lambda x, y, z: GLASS_EDGE if x in (0, 29) or y in (0, 25) else GLASS)
    if wine:
        s.drum(10, 14, 2, 2, 15, 21, (56, 84, 60)).drum(10, 14, 1, 1, 21, 25, (56, 84, 60))
        s.drum(20, 9, 1.8, 1.8, 15, 18, (158, 62, 74))
    else:
        s.drum(11, 10, 1.8, 1.8, 15, 19, PALE)
    return s.drum(20, 17, 1.8, 1.8, 15, 19, (222, 178, 96))


def card_table():
    s = Solid(32, 32, 24, 0, 0).drum(16, 16, 6, 6, 0, 3, WOOD_DARK).drum(16, 16, 3, 3, 3, 16, WOOD_DARK)
    s.drum(16, 16, 15.5, 15.5, 16, 19, WOOD).drum(16, 16, 13, 13, 18, 19, (48, 104, 82))
    for x, y in ((9, 10), (12, 8), (18, 20), (21, 21)):
        s.box(x, y, 19, x + 3, y + 4, 20, LINEN)
    for x, y, colour in ((15, 14, CORAL), (18, 13, NAVY_LIGHT), (14, 17, BRASS)):
        s.drum(x, y, 1.5, 1.5, 19, 21, colour)
    mug(s, 23, 10, 19)
    return s


def pool_table():
    """Two tiles long; its own tile is the western one."""
    s = Solid(62, 32, 26, 1, 0)
    legs(s, ((3, 3), (54, 3), (3, 24), (54, 24)), 12, WOOD_DARK, 5)
    s.box(0, 0, 12, 62, 32, 20, grain(WOOD)).box(0, 0, 20, 62, 32, 22, WOOD_LIGHT).box(4, 4, 19, 58, 28, 21, (54, 118, 116))
    for x in range(4, 58):
        for y in range(4, 28):
            s.set(x, y, 21, None)
    for x, y in ((3, 3), (29, 2), (55, 3), (3, 26), (29, 27), (55, 26)):
        s.box(x, y, 20, x + 4, y + 3, 22, INK)
    for i, (x, y) in enumerate(((40, 15), (43, 13), (43, 17), (46, 11), (46, 15), (46, 19), (18, 16))):
        s.drum(x + 1, y + 1, 1.4, 1.4, 21, 23, (246, 242, 232) if i == 6 else BOTTLES[i % 5])
    return s.line((10, 8, 23), (30, 21, 23), WOOD_LIGHT)


def rope_post():
    s = Solid(32, 32, 30, 0, 0).drum(16, 16, 5, 5, 0, 2, BRASS_DARK).drum(16, 16, 1.5, 1.5, 2, 25, BRASS).drum(16, 16, 2.6, 2.6, 25, 28, BRASS)
    for side in (-1, 1):  # half a rope to the next post on either side
        before = (16, 16, 22)
        for i in range(1, 9):
            now = (16, 16 + side * i * 2, 22 - 7 * math.sin(i / 16 * math.pi))
            s.line(before, now, (134, 44, 62), 2)
            before = now
    return s


def arcade():
    s = Solid(28, 26, 52, 2, 4).box(0, 0, 0, 28, 26, 19, NAVY_DARK).box(0, 4, 19, 28, 26, 23, NAVY_DARK)
    s.box(0, 0, 19, 28, 9, 21, NAVY_LIGHT).box(0, 13, 23, 28, 26, 52, NAVY_DARK).box(0, 7, 42, 28, 26, 52, NAVY_DARK).box(0, 7, 23, 2, 26, 52, NAVY).box(26, 7, 23, 28, 26, 52, NAVY)
    s.box(2, 12, 25, 26, 13, 41, (54, 118, 150)).box(5, 11, 28, 23, 12, 38, (92, 170, 196)).box(8, 10, 30, 12, 11, 33, LINEN).box(16, 10, 33, 20, 11, 36, CORAL)
    s.box(2, 6, 44, 26, 7, 50, (196, 118, 176)).drum(8, 4, 1.2, 1.2, 21, 24, INK).drum(8, 4, 1.8, 1.8, 24, 26, CORAL)
    for x in (15, 19, 23):
        s.drum(x, 4, 1.4, 1.4, 21, 22, (BRASS, SEA, ROSE)[(x - 15) // 4])
    return s.box(10, 0, 5, 18, 1, 12, INK).box(12, 0, 8, 13, 1, 10, BRASS).box(15, 0, 8, 16, 1, 10, BRASS)


def machine(body, goods, lit):
    """A vending machine with a glass front."""
    s = Solid(30, 24, 54, 1, 7).box(0, 0, 2, 30, 24, 54, body).box(1, 1, 0, 29, 23, 2, INK).box(2, 0, 16, 21, 1, 48, (44, 52, 64)).box(2, 0, 49, 28, 1, 52, lit)
    for row, z in enumerate((18, 26, 34, 42)):
        colour = mix(goods[row % len(goods)], (44, 52, 64), 0.4)  # a whole shelf of one kind: no pattern that could trouble the eye
        for i in range(4):
            s.box(4 + i * 4, 0, z, 7 + i * 4, 1, z + 5, colour)
    s.box(23, 0, 30, 27, 1, 40, (54, 58, 70)).box(24, 0, 37, 26, 1, 39, (150, 214, 170)).box(24, 0, 32, 26, 1, 34, STEEL)
    return s.box(4, 0, 5, 19, 1, 11, INK)


# ---------------------------------------------------------------- back rooms
def clothes_rack():
    """Clothes of much the same shade, so that a row of racks makes no stripes."""
    s = Solid(32, 18, 46, 0, 7)
    for x in (1, 29):
        s.box(x, 8, 0, x + 2, 10, 44, STEEL).box(x, 1, 0, x + 2, 17, 2, DULL)
    s.box(1, 8, 42, 31, 10, 44, STEEL)
    for i, colour in enumerate(((62, 66, 98), (92, 70, 92), (74, 68, 102), (96, 78, 88), (66, 80, 98), (86, 72, 80))):
        x = 4 + i * 4
        s.box(x, 4, 12 + i % 3 * 3, x + 3, 14, 38, colour).box(x, 6, 38, x + 3, 12, 40, mix(colour, (0, 0, 0), 0.25)).box(x + 1, 8, 40, x + 2, 9, 44, BRIGHT)
    return s


def locker():
    paint, edge = (92, 112, 128), (70, 88, 104)
    s = Solid(30, 18, 54, 1, 13).box(0, 1, 0, 30, 18, 54, paint).box(0, 1, 0, 30, 18, 2, INK).box(0, 0, 53, 30, 18, 54, (116, 136, 150))
    for x in (0, 15):
        s.box(x + 1, 0, 3, x + 14, 1, 52, paint).box(x + 14, 0, 3, x + 15, 1, 52, edge).box(x + 11, 0, 26, x + 13, 1, 31, BRIGHT).box(x + 4, 0, 44, x + 10, 1, 45, edge).box(x + 4, 0, 47, x + 10, 1, 48, edge)
    return s


def stock_shelf():
    s = Solid(32, 20, 46, 0, 11)
    for x in (0, 30):
        for y in (0, 18):
            s.box(x, y, 0, x + 2, y + 2, 46, DULL)
    for z in (3, 18, 33):
        s.box(0, 0, z, 32, 20, z + 2, BRIGHT)
    card, tape = (176, 138, 96), (206, 176, 136)
    for x, z, w, h, colour in ((3, 5, 12, 10, card), (17, 5, 11, 8, NAVY_LIGHT), (4, 20, 10, 9, card), (15, 20, 13, 11, card), (3, 35, 15, 8, TEAL), (20, 35, 9, 10, card)):
        s.box(x, 3, z, x + w, 17, z + h, colour)
        if colour == card:
            s.box(x + w // 2 - 1, 2, z + 3, x + w // 2 + 1, 3, z + h, tape).box(x + w // 2 - 1, 3, z + h - 1, x + w // 2 + 1, 17, z + h, tape)
    return s


def table_top(top=WOOD_LIGHT, frame=WOOD_DARK, high=20):
    s = Solid(32, 20, 50, 0, 11).box(0, 0, high - 2, 32, 20, high, top)
    return legs(s, ((1, 1), (28, 1), (1, 16), (28, 16)), high - 2, frame, 3)


def dressing_table():
    s = table_top().box(3, 17, 22, 29, 19, 44, BRASS_DARK).box(5, 16, 24, 27, 17, 42, (156, 186, 198)).box(5, 16, 24, 27, 17, 25, (186, 210, 220))
    for z in (26, 32, 38):  # bulbs down both sides of the mirror
        for x in (3, 27):
            s.box(x, 15, z, x + 2, 16, z + 2, (255, 232, 178))
    s.box(6, 6, 20, 9, 9, 24, CORAL).box(11, 5, 20, 13, 7, 23, BRASS).box(20, 6, 20, 26, 10, 21, LINEN)
    return s


def desk_computer():
    s, top = table_top((120, 126, 138), DULL), desktop()
    for z, y, x in zip(*top.c[..., 3].nonzero()):
        s.set(x + 2, y * 17 // 20 + 1, 20 + z, top.c[z, y, x, :3])
    return s


def med_bed():
    """Two tiles long, the pillow at the north end. Its own tile is the southern one."""
    s = Solid(28, 60, 28, 2, 2)
    legs(s, ((2, 3), (23, 3), (2, 54), (23, 54)), 8, STEEL, 3)
    s.box(0, 0, 8, 28, 60, 10, BRIGHT).box(1, 1, 10, 27, 59, 14, WHITE).box(0, 2, 10, 28, 30, 15, (124, 168, 170)).box(0, 27, 14, 28, 31, 16, PALE)
    s.box(4, 46, 14, 24, 57, 17, PALE).box(0, 58, 8, 28, 60, 26, BRIGHT)
    return s.box(12, 57, 19, 16, 58, 24, CORAL).box(10, 57, 21, 18, 58, 23, CORAL)


def workbench():
    s = table_top((164, 126, 84), (96, 70, 48)).box(0, 18, 20, 32, 20, 24, WOOD_DARK).box(4, 8, 4, 28, 18, 6, WOOD)
    s.box(3, 4, 20, 10, 10, 25, STEEL).box(3, 2, 21, 10, 4, 25, BRIGHT).box(6, 0, 22, 7, 2, 23, BRIGHT)
    return s.box(15, 9, 20, 27, 15, 26, (168, 66, 54)).box(18, 11, 26, 24, 13, 28, INK).line((14, 5, 20), (22, 4, 20), BRIGHT)


def tool_rack():
    s = Solid(32, 8, 50, 0, 24).box(0, 5, 16, 32, 8, 50, (112, 92, 70)).box(0, 4, 16, 32, 8, 18, WOOD_DARK).box(0, 4, 48, 32, 8, 50, WOOD_DARK)
    for x, tip in ((5, STEEL), (11, CORAL), (17, BRIGHT), (23, BRASS)):
        s.box(x, 3, 24, x + 2, 5, 38, WOOD_LIGHT).box(x - 1, 3, 38, x + 4, 5, 43, tip)
    return s


def fridge():
    s = Solid(28, 24, 54, 2, 7).box(0, 1, 1, 28, 24, 54, PALE).box(1, 2, 0, 27, 23, 1, INK).box(0, 0, 2, 28, 1, 34, WHITE).box(0, 0, 36, 28, 1, 53, WHITE)
    return s.box(3, 0, 24, 5, 1, 32, STEEL).box(3, 0, 38, 5, 1, 44, STEEL)


def coffee_machine():
    s = table_top((150, 154, 164), DULL).box(6, 5, 20, 26, 18, 40, (74, 60, 56)).box(6, 5, 38, 26, 18, 40, BRIGHT).box(9, 2, 20, 23, 5, 21, STEEL).box(9, 3, 31, 23, 5, 36, BRIGHT)
    s.drum(13, 4, 1.8, 1.8, 21, 25, LINEN).drum(19, 4, 1.8, 1.8, 21, 25, LINEN)
    return s.box(22, 4, 36, 24, 5, 38, (112, 196, 120))


def linen_bin():
    s = Solid(26, 20, 26, 3, 9).box(0, 0, 2, 26, 20, 17, (112, 124, 146)).box(0, 0, 16, 26, 20, 18, (146, 158, 178)).box(1, 1, 17, 25, 19, 18, WHITE)
    legs(s, ((1, 1), (23, 1), (1, 17), (23, 17)), 2, INK)
    return s.box(4, 4, 18, 22, 16, 22, WHITE).box(5, 5, 22, 20, 14, 25, PALE)


def waste_bin():
    s = Solid(16, 16, 24, 8, 8).drum(8, 8, 7, 7, 0, 21, (74, 78, 92)).drum(8, 8, 7.8, 7.8, 21, 23, BRIGHT)
    return s.drum(8, 8, 5, 5, 22, 23, INK)


# ---------------------------------------------------------------- the roof
def air_handler():
    s = Solid(32, 28, 34, 0, 2).box(0, 0, 3, 32, 28, 30, (146, 152, 158)).box(2, 2, 0, 30, 26, 3, INK).box(3, 0, 7, 29, 1, 25, (98, 104, 112))
    return s.drum(16, 14, 11, 11, 30, 32, (112, 118, 126)).drum(16, 14, 9, 9, 31, 32, (64, 68, 76)).drum(16, 14, 2.5, 2.5, 31, 33, BRIGHT)


def roof_dish():
    s = Solid(32, 30, 40, 0, 1).box(8, 9, 0, 24, 23, 2, DULL).drum(16, 16, 2, 2, 2, 20, STEEL)
    for y in range(4, 14):  # it looks up to the south
        r = 13 * math.sqrt((y - 3) / 10) if y < 13 else 13
        s.roll(16, 24, r, 17 - y, 18 - y, lambda x, yy, z, out, y=y: None if y > 5 and out < 0.86 else (WHITE if out > 0.86 else PALE))
    return s.line((16, 13, 24), (16, 2, 24), STEEL).box(14, 1, 22, 18, 4, 26, DULL)


def bench():
    s = Solid(32, 18, 26, 0, 6)
    for x in (3, 26):
        s.box(x, 2, 0, x + 3, 15, 11, DULL).box(x, 14, 11, x + 3, 16, 25, DULL)
    for y in (1, 6, 11):
        s.box(0, y, 11, 32, y + 4, 13, WOOD)
    return s.box(0, 13, 16, 32, 15, 19, WOOD).box(0, 13, 21, 32, 15, 25, WOOD)


# ---------------------------------------------------------------- what hangs over the hall, and the stairs
def truss():
    """A tile of truss that runs from west to east. Its picture stands on the height it hangs at."""
    s = Solid(32, 9, 10, 0, 12)
    for y in (0, 7):
        for z in (0, 8):
            s.box(0, y, z, 32, y + 2, z + 2, BRIGHT if z else DULL)
    for y in (0, 8):
        for x in (0, 16):
            s.line((x, y, 1), (x + 8, y, 8), LACE).line((x + 8, y, 8), (x + 15, y, 1), LACE)
    return s


def mover():
    """A moving lamp under a truss."""
    s = Solid(14, 14, 18, 9, 9).box(2, 2, 14, 12, 12, 18, CASE).box(1, 5, 4, 3, 9, 15, DULL).box(11, 5, 4, 13, 9, 15, DULL)
    return s.drum(7, 7, 4, 4, 1, 12, CASE).drum(7, 7, 3.4, 3.4, 0, 1, (236, 238, 252))


def mirror_ball():
    s = Solid(26, 26, 44, 3, 3)
    for z in range(20):
        r = 11.5 * math.sqrt(max(0, 1 - ((z - 9.5) / 10) ** 2))
        if r > 0.5:
            s.drum(13, 13, r, r, z, z + 1, lambda x, y, z, out: mix((104, 114, 138), (214, 220, 234), z / 19))
    return s.box(11, 11, 19, 15, 15, 21, STEEL).box(12, 12, 21, 14, 14, 44, DULL)


def stairs():
    """A flight that climbs a whole storey towards the north, with a rail on either side."""
    s = Solid(32, 32, 90, 0, 0)
    for i in range(8):
        s.box(2, i * 4, i * 8 + 2, 30, i * 4 + 5, i * 8 + 8, (52, 52, 62)).box(2, i * 4, i * 8 + 7, 30, i * 4 + 1, i * 8 + 8, (108, 106, 128)).box(2, i * 4 + 1, i * 8 + 7, 30, i * 4 + 5, i * 8 + 8, (92, 94, 108))
    for x in (0, 30):
        for y in range(32):
            s.box(x, y, max(0, y * 2 - 4), x + 2, y + 1, min(90, y * 2 + 6), DULL).box(x, y, y * 2 + 22, x + 2, y + 1, y * 2 + 25, BRIGHT)
        for y in (0, 15, 30):
            s.box(x, y, y * 2, x + 2, y + 2, y * 2 + 23, DULL)
    return s


MODELS = {
    "speaker_tower": GEAR["tower"], "line_array": GEAR["line_array"], "subwoofer": GEAR["sub"], "wedge": GEAR["wedge"], "decks": GEAR["dj_decks"],
    "stage_keyboard": GEAR["stage_keyboard"], "drum_kit": GEAR["drum_kit"], "mic_stand": mic_stand, "guitar_amp": guitar_amp, "amp_rack": GEAR["amp_rack"],
    "flight_case": GEAR["flight_case"], "flight_case_cables": GEAR["flight_case_cables"], "flight_case_lamps": GEAR["flight_case_lamps"], "hazer": hazer, "confetti": confetti,
    "truss_leg": GEAR["truss_leg"], "crowd_barrier": crowd_barrier, "light_stand": light_stand, "follow_spot": follow_spot, "sound_desk": GEAR["sound_desk"], "light_desk": GEAR["light_desk"],
    "bottle_shelf": back_shelf, "wine_shelf": partial(back_shelf, True), "high_table": high_table, "keg": keg, "wine_table": partial(glass_table, True), "glass_table": glass_table,
    "card_table": card_table, "pool_table": pool_table, "rope_post": rope_post, "arcade": arcade,
    "drinks_machine": partial(machine, (146, 58, 66), ((86, 146, 176), (204, 164, 84), (120, 164, 108)), (236, 214, 196)),
    "snack_machine": partial(machine, (58, 96, 108), ((206, 128, 72), (188, 84, 84), (212, 184, 112)), (206, 230, 226)),
    "clothes_rack": clothes_rack, "locker": locker, "stock_shelf": stock_shelf, "dressing_table": dressing_table, "desk_computer": desk_computer, "med_bed": med_bed,
    "first_aid": GAME["first_aid"][0], "toilet": GAME["toilet"][0], "sink": GAME["sink"][0], "workbench": workbench, "tool_rack": tool_rack, "waste_bin": waste_bin,
    "linen_bin": linen_bin, "fridge": fridge, "coffee_machine": coffee_machine, "air_handler": air_handler, "water_tank": GAME["water_tank"][0],
    "roof_dish": roof_dish, "bench": bench,
    "truss": truss, "mover": mover, "mirror_ball": mirror_ball, "stairs": stairs,
}
#: Models whose own front isn't to the south: how many quarter turns further it is.
TURNED = {"stairs": 2}


def drawn(name):
    """-> its pictures from the hotel's corner: facing south, north, east and west."""
    model = MODELS[name]()
    faces = model.faces()
    return [model.view(faces, (0.25 + (quarter + TURNED.get(name, 0)) * 0.5) * math.pi, SIZE, FOOT) for quarter in WAYS]


def sheet_of(names):
    """-> an icon file with a state of four directions for each model."""
    with Pool() as pool:
        shots = [view for views in pool.map(drawn, names) for view in views]
    (wide, high), columns = SIZE, 16
    sheet = Image.new("RGBA", (wide * columns, high * math.ceil(len(shots) / columns)))
    for at, view in enumerate(shots):
        sheet.paste(view, (at % columns * wide, at // columns * high))
    text = ["# BEGIN DMI", "version = 4.0", f"\twidth = {wide}", f"\theight = {high}"]
    for name in names:
        text += [f'state = "{name}"', "\tdirs = 4", "\tframes = 1"]
    info = PngImagePlugin.PngInfo()
    info.add_text("Description", "\n".join([*text, "# END DMI", ""]), zip=True)
    out = io.BytesIO()
    sheet.save(out, "PNG", pnginfo=info, optimize=True)
    return out.getvalue()


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--check", action="store_true", help="only compare with the sheet")
    parser.add_argument("--only", nargs="*", help="draw these alone into --out, to look at them")
    parser.add_argument("--out", type=Path, default=SHEET)
    args = parser.parse_args()
    sheet = sheet_of(args.only or list(MODELS))
    if args.check:
        if not same_dmi(SHEET, sheet):
            sys.exit(f"{SHEET.name} is out of date: run tests/sprites/create_hotel_hall_models.py")
    else:
        args.out.write_bytes(sheet)


if __name__ == "__main__":
    main()
