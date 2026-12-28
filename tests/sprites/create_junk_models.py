#!/usr/bin/env python3
"""The junk heaps of towns, drawn from every side for the 2.5D view.

Each is a heap of solid things (create_solid_models.py), those its 2D picture in icons/obj/junk.dmi
shows and in its colours. States of that file with the same picture share one (tilt_look() of
/obj/structure/props/junk), so only the first of them is here.

  python3 tests/sprites/create_junk_models.py icons/effects/tilt_junk.dmi
"""
from __future__ import annotations

import argparse
import math
import random
from pathlib import Path

import numpy as np

from create_furnace_models import dmi_bytes
from create_solid_models import FOOT, SIZE, Solid, mix

ORANGE, RUST, DARK_RUST = (208, 96, 28), (166, 74, 22), (94, 46, 16)
STEEL, BRIGHT, GREY, SLATE, IRON, BLACK = (168, 168, 170), (206, 206, 208), (128, 128, 130), (92, 92, 95), (62, 62, 66), (36, 36, 40)
WOOD, PLANK, DEEP, BARK = (138, 84, 38), (112, 70, 40), (78, 48, 26), (96, 54, 24)
CREAM, SAND, PAPER, PALE = (186, 180, 134), (214, 206, 170), (226, 226, 222), (242, 242, 240)
RED, DARK_RED, BRICK, PINK = (188, 40, 40), (128, 28, 32), (160, 90, 72), (206, 150, 140)
OLIVE, MOSS, GREEN, LEAF = (84, 92, 38), (56, 66, 34), (62, 138, 72), (24, 110, 56)
NAVY, BLUE, YELLOW, MUSTARD, TAN = (44, 62, 92), (112, 160, 198), (236, 188, 40), (156, 122, 24), (170, 134, 74)


def lump(s, at, half, colour, yaw=0, pitch=0, roll=0, kind="box"):
    """A body turned any way: a box, a rod (round along its length), a disc (round about its upright) or a ball.

    at is its middle and half its half length, width and height. yaw turns it about the upright, pitch lifts
    its far end and roll turns it about its length. A colour rule gets the place along, across and up in it."""
    a, b, c = (math.radians(v) for v in (yaw, pitch, roll))
    along = np.array((math.cos(b) * math.cos(a), math.cos(b) * math.sin(a), math.sin(b)))
    side = np.array((-math.sin(a), math.cos(a), 0.0))
    top = np.cross(along, side)
    side, top = side * math.cos(c) + top * math.sin(c), top * math.cos(c) - side * math.sin(c)
    axes, half = np.array((along, side, top)), np.array(half, float)
    reach = np.abs(axes.T) @ half + 1
    low = [max(0, math.floor(p - r)) for p, r in zip(at, reach)]
    high = [max(l, min(n, math.ceil(p + r))) for p, r, n, l in zip(at, reach, (s.w, s.d, s.h), low)]
    z, y, x = (grid.ravel() for grid in np.mgrid[low[2]:high[2], low[1]:high[1], low[0]:high[0]])
    place = (np.stack((x, y, z), 1) + 0.5 - at) @ axes.T
    if kind == "box":
        out = np.abs(place / half).max(1)
        face = (np.abs(place) - half).argmax(1)
        normal = axes[face] * np.where(place[np.arange(len(place)), face] >= 0, 1, -1)[:, None]
    elif kind == "ball":
        out = np.linalg.norm(place / half, axis=1)
        normal = (place / half / half) @ axes
    else:
        last = 0 if kind == "rod" else 2  # which way its flat ends face
        ring = np.linalg.norm(np.delete(place / half, last, 1), axis=1)
        out = np.maximum(ring, np.abs(place[:, last] / half[last]))
        round_it = (place / half / half) * (np.arange(3) != last)
        ends = (half[last] - np.abs(place[:, last]) < 1) & (ring < 0.9)
        normal = np.where(ends[:, None], axes[last] * np.where(place[:, last] >= 0, 1, -1)[:, None], round_it @ axes)
    normal = normal / np.maximum(np.linalg.norm(normal, axis=1), 1e-6)[:, None]
    flat = np.hypot(normal[:, 0], normal[:, 1])
    for i in np.flatnonzero(out <= 1):
        spot = z[i], y[i], x[i]
        s.set(x[i], y[i], z[i], colour(*place[i]) if callable(colour) else colour)
        s.out[spot] = normal[i, :2] / flat[i] if flat[i] > 0.05 else 0
        s.up[spot] = normal[i, 2] if normal[i, 2] > 0.05 else 0
    return s


def beam(s, a, b, wide, thick, colour, kind="box", roll=0):
    """A lump from one place to another."""
    dx, dy, dz = (q - p for p, q in zip(a, b))
    middle = [(p + q) / 2 for p, q in zip(a, b)]
    return lump(s, middle, (math.dist(a, b) / 2, wide / 2, thick / 2), colour, math.degrees(math.atan2(dy, dx)), math.degrees(math.atan2(dz, math.hypot(dx, dy))), roll, kind)


def litter(seed, colours, reach=14, high=3):
    """-> an empty heap with scraps trodden flat under it, higher towards its middle."""
    s, rng = Solid(34, 30, 34, -1, 1), random.Random(seed)
    for _ in range(26):
        way, far = rng.uniform(0, 2 * math.pi), reach * math.sqrt(rng.random())
        x, y = 17 + far * math.cos(way) * 0.95, 15 + far * math.sin(way) * 0.8
        lump(s, (x, y, rng.uniform(0.2, high * (1 - far / reach * 0.8))), (rng.uniform(1.5, 4), rng.uniform(1.2, 2.6), rng.uniform(0.6, 1.2)), rng.choice(colours), rng.uniform(0, 180), rng.uniform(-14, 14))
    return s


def can(s, x, y, z, r, high, colour, lid=STEEL):
    return s.drum(x, y, r, r, z, z + high, lambda px, py, pz, out: lid if pz == z + high - 1 else colour)


def bottle(s, x, y, z, r, high, glass, label, band, cap):
    """A standing bottle: its body, a label with a band round it, a neck and a cap."""
    body = round(high * 0.62)
    s.drum(x, y, r, r, z, z + body, lambda px, py, pz, out: band if pz - z == body // 2 else label if 1 < pz - z < body - 1 else glass)
    for up in range(body, high):
        k = max(0.4, 1 - (up - body + 1) / (high - body) * 0.9)
        s.drum(x, y, max(1, r * k), max(1, r * k), z + up, z + up + 1, cap if up >= high - 2 else glass)
    return s


def drum_and_pot():
    s = litter(1, (DEEP, PLANK, CREAM, SLATE, NAVY))
    beam(s, (4, 23, 1), (19, 18, 17), 5, 2, lambda u, v, w: DEEP if abs(v) > 1.6 else PLANK)
    beam(s, (9, 25, 0), (14, 16, 18), 4, 2, lambda u, v, w: PLANK if v > 0 else mix(PLANK, BRICK, 0.4))
    lump(s, (15, 12, 4), (5, 4, 5), lambda u, v, w: SAND if (u + w) % 5 < 1 else CREAM, 30, kind="ball")
    lump(s, (12, 17, 6), (4, 3.4, 4), GREY, 10, 20, kind="ball")
    lump(s, (15, 8, 2.4), (3.4, 2.6, 2.4), NAVY, 40, kind="ball")

    def shell(x, y, z, out):  # an oil drum with its lid cut out
        return RUST if z in (0, 1, 15) else mix(ORANGE, (255, 170, 90), 0.35) if z in (5, 10) else ORANGE

    s.drum(24, 13, 6.6, 6.6, 0, 16, shell)
    s.drum(24, 13, 5.4, 5.4, 13, 16, None).drum(24, 13, 5.4, 5.4, 12, 13, DARK_RUST)
    beam(s, (24, 12, 12), (22, 15, 20), 1.6, 1.6, STEEL, "rod")
    lump(s, (26, 14, 13), (2.6, 2, 1.6), SLATE, 25, 20)
    s.drum(7.5, 9, 5, 5, 0, 7, lambda x, y, z, out: IRON if z in (0, 6) else BLACK)  # a pot of rubbish
    for (x, y), colour in zip(((6, 8), (9, 10), (7, 11), (10, 7), (5, 11)), (PALE, ORANGE, STEEL, NAVY, CREAM)):
        lump(s, (x, y, 7.4), (2, 1.6, 1.5), colour, x * 40, kind="ball")
    return beam(s, (5, 12, 6), (2, 15, 18), 1.6, 1.6, IRON, "rod")


def scrap_metal():
    s = litter(2, (IRON, SLATE, DARK_RED, DEEP, CREAM))
    lump(s, (10, 20, 9), (5, 4, 9), lambda u, v, w: MUSTARD if w > 7.6 else IRON if abs(u) > 3.6 or abs(w) > 7 else SLATE, 12, roll=-4)
    beam(s, (5, 19, 17), (14, 22, 21), 6, 1.6, SLATE)
    lump(s, (20, 21, 7.5), (5, 1.8, 7.5), lambda u, v, w: BLACK if abs(w) > 6 else GREY if round(u) % 3 else IRON, 6, roll=-10)  # a radiator
    lump(s, (25, 17, 5), (4, 3, 5), lambda u, v, w: RED if w > 3.4 else DARK_RED, -20)
    lump(s, (17, 13, 5), (7.5, 5, 5.4), lambda u, v, w: SAND if (u * 0.6 + w) % 4 < 1 else CREAM, -8, kind="ball")
    lump(s, (9, 9, 5), (5.4, 3.6, 4), lambda u, v, w: BRIGHT if abs(w) < 1.6 and int(u + 9) in (6, 9) else GREY if abs(w) < 2.8 else IRON, 5)  # an engine block
    lump(s, (25, 11, 4), (6, 3.4, 1), SLATE, -35, -18)
    beam(s, (13, 17, 14), (30, 7, 1), 2, 2, WOOD)  # an axe thrown on it
    lump(s, (29, 7.5, 2), (2.6, 1.4, 2), IRON, 60)
    lump(s, (11, 3.8, 1.5), (6, 1.8, 1.5), lambda u, v, w: mix(BRICK, PINK, 0.3) if w > 0.4 else BRICK, 4)
    lump(s, (21, 5, 1), (2.6, 1.4, 1), YELLOW, 20)
    return lump(s, (25, 4, 1), (2.6, 1.6, 1), NAVY, -14)


def blade(s, at, r, yaw, pitch, face, teeth):
    """A saw blade: its hub, its face and its teeth."""
    def shade(u, v, w):
        out = math.hypot(u, v)
        way = int(math.atan2(v, u) * 9 / math.pi + 18)
        return IRON if out < 1.1 else PALE if out < 2.4 else teeth if out > r - 1.2 and way % 2 else mix(face, PALE, 0.4) if out > r - 1.2 else face

    return lump(s, at, (r, r, 0.9), shade, yaw, pitch, kind="disc")


def saw_yard():
    s = litter(3, (BARK, DEEP, IRON, SLATE, WOOD))
    blade(s, (9, 20, 9.5), 8.2, 80, -68, (176, 176, 178), BRIGHT)
    blade(s, (25, 17, 8), 8, 105, -62, (188, 188, 188), PINK)
    for k, (x, y, z) in enumerate(((16, 20, 11), (18, 18, 9), (15, 17, 7), (19, 21, 6), (17, 15, 5), (21, 16, 3), (13, 15, 3))):  # a heap of chain
        lump(s, (x, y, z), (3, 2.4, 2.2), lambda u, v, w: STEEL if (round(u) + round(v) + round(w)) % 4 == 0 else IRON, 50 * k, 20, kind="ball")

    def bark(u, v, w):
        if abs(u) > 11.6:
            return WOOD if math.hypot(v, w) < 2.6 else BARK
        return DEEP if int(math.atan2(v, w) * 2.4 + 9) % 3 == 0 else WOOD if (int(u + 20) // 3 + int(v + 9)) % 3 else BARK

    beam(s, (3, 6, 3.4), (28, 9, 5.5), 7.4, 7.2, bark, "rod")
    beam(s, (6, 11, 2.4), (24, 14, 2.6), 5, 5, bark, "rod")
    lump(s, (15, 3, 1.2), (3, 1.6, 1.2), SLATE, 10)
    return lump(s, (5, 2.6, 1), (2.4, 1.2, 1), IRON, -20)


def low_scraps():
    s = litter(4, (DEEP, PINK, BRICK, MUSTARD, OLIVE), 14, 1.6)
    beam(s, (5, 13, 2), (27, 17, 3), 4.6, 1.8, lambda u, v, w: DEEP if abs(v) > 1.6 else (104, 78, 40))
    beam(s, (9, 21, 1.4), (24, 8, 1.8), 4, 1.6, lambda u, v, w: PLANK if v > 0 else mix(PLANK, BRICK, 0.5))
    lump(s, (7, 9, 1.4), (5, 3, 1.4), lambda u, v, w: mix(PINK, PALE, 0.4) if (u + v) % 5 < 1 else PINK, 12, kind="ball")
    can(s, 10, 15, 3, 2.5, 4, SAND, (236, 130, 60))
    can(s, 14.5, 11.5, 3, 2.4, 4, RED, BRIGHT)
    can(s, 19, 15, 3, 2.7, 7, STEEL, GREY)
    bottle(s, 14, 18, 2, 2, 9, MUSTARD, MUSTARD, YELLOW, (206, 200, 90))
    beam(s, (24, 13, 2), (24, 14, 10), 1.6, 1.6, LEAF, "rod")
    beam(s, (24, 14, 10), (28, 13, 11), 1.6, 1.6, LEAF, "rod")
    lump(s, (26, 17, 2.4), (2.4, 2, 2), NAVY, 20)
    beam(s, (18, 5, 1.6), (26, 4, 1.6), 3.2, 3, lambda u, v, w: (176, 198, 150) if u > 2 else (128, 152, 86), "rod")
    return lump(s, (13, 5, 0.8), (4, 1.6, 0.8), YELLOW, -12)


def cooker():
    s = litter(5, (IRON, SLATE, DARK_RUST, PLANK, STEEL))
    case, trim = (142, 122, 110), (164, 146, 134)

    def shade(u, v, w):
        if v < -5.4:  # its front: the window, the clock and the buttons
            if abs(w) > 5.6 or abs(u) > 9.4:
                return IRON
            if u < 3.6:
                return BLACK if abs(w) > 3.8 or u < -7.8 or u > 2 else (54, 54, 58) if abs(w) > 2.4 or u < -6.4 or u > 0.6 else (74, 74, 78)
            return (26, 74, 34) if w > 2.6 else SLATE if round(w) % 2 == 0 and 5 < u < 8.6 else BLACK
        rust = math.sin(u * 0.9 + 1) + math.sin(v * 1.1) + math.sin(w * 0.8 + 2)
        return (112, 82, 66) if rust > 1.7 else trim if w > 5.8 else case

    lump(s, (19, 17, 7.4), (10.6, 6.4, 6.8), shade, -4)
    lump(s, (6.6, 7.5, 7), (1, 5, 6.2), lambda u, v, w: PALE if abs(v) > 3.6 or abs(w) > 4.8 else (206, 206, 206), 14)  # its door, open
    for z in range(0, 25):  # a length of stove pipe
        s.drum(6, 22, 2.9, 2.9, z, z + 1, SLATE if z % 5 else IRON)
    s.drum(6, 22, 1.8, 1.8, 23, 25, None).drum(6, 22, 1.8, 1.8, 22, 23, BLACK)
    bottle(s, 14, 6, 0, 2.4, 10, (204, 96, 20), PALE, (222, 24, 56), RUST)
    lump(s, (24, 6, 1.4), (4, 2.2, 1.4), PLANK, 24, 8)
    return lump(s, (28, 9, 1.4), (2.6, 2, 1.6), STEEL, 60, kind="ball")


def band_left_over():
    s = litter(6, (MOSS, OLIVE, IRON, BLACK, DEEP))
    lump(s, (8, 21, 6), (5, 4, 6), lambda u, v, w: MOSS if w % 4 < 1 else OLIVE, 15, kind="ball")
    lump(s, (6, 23, 11), (2.6, 2.4, 2.6), GREY, kind="ball")

    def works(u, v, w):  # what hangs out of a broken field radio
        if v > -3.4:
            return MOSS if abs(w) > 3.4 else OLIVE
        for at, up, r, ring, middle in ((-3, 1, 2.2, BRIGHT, (222, 24, 24)), (3, 1, 2.2, MUSTARD, YELLOW)):
            if math.hypot(u - at, w - up) < r:
                return middle if math.hypot(u - at, w - up) < 1.2 else ring
        return SAND if w < -2 and -5 < u < 2 else DARK_RED if w < -2 and abs(u) < 7 else OLIVE

    lump(s, (9, 9, 5), (8, 4.4, 5), works, 6)
    lump(s, (24, 11, 4.5), (7, 5, 4.5), lambda u, v, w: (74, 78, 84) if w > 3 and (round(u) + 2 * round(v)) % 4 == 0 else (44, 48, 54), -6)  # a typewriter
    lump(s, (24, 15, 9.6), (6, 1.6, 1.6), BLACK, -6, kind="rod")
    lump(s, (11, 17, 9), (4.4, 3.8, 1.6), lambda u, v, w: BARK if math.hypot(u - 2, v) < 1.3 else (206, 124, 62), 25, 30, kind="disc")  # a guitar
    lump(s, (15, 18.6, 11.6), (3.4, 3, 1.5), (190, 106, 50), 25, 30, kind="disc")
    beam(s, (16, 19, 12.4), (26, 23.6, 19), 2, 1.6, lambda u, v, w: SAND if round(u) % 4 == 0 else DEEP)
    beam(s, (26, 23.6, 19), (29, 25, 21), 3, 2, DARK_RED)
    bottle(s, 25, 21, 0, 3.4, 15, PALE, PALE, (206, 110, 120), (150, 24, 40))
    return lump(s, (16, 4, 1), (3, 1.4, 1), DARK_RED, 10)


def wireless():
    s = litter(8, (DEEP, BARK, BLACK, SLATE, MUSTARD))

    def front(u, v, w):
        if v < -3.2:
            far = math.hypot(u + 3, w + 0.4)
            if far < 4.4:
                return STEEL if far < 1.3 else IRON if far < 3.2 else (112, 74, 52)
            if u > 2.6 and abs(w) < 3 and round(u) % 2 == 0:
                return (112, 88, 44)
            if w > 5 and round(u) % 3 == 0:
                return SAND
        return (142, 110, 56) if abs(w) > 5.8 or abs(u) > 8.6 else TAN

    lump(s, (19, 19, 7), (9.6, 4.4, 7), front, -5)
    for a, b in (((13, 19.6, 13), (14, 19.6, 17)), ((14, 19.6, 17), (23, 18.8, 17)), ((23, 18.8, 17), (24, 18.8, 13))):
        beam(s, a, b, 1.5, 1.5, IRON, "rod")
    bottle(s, 6.5, 12, 0, 3.4, 17, (62, 26, 14), (226, 170, 34), (190, 36, 30), BLACK)
    lump(s, (18, 9, 4), (6.4, 4.2, 4.4), lambda u, v, w: BLACK if (u + v) % 4 > 1 else (52, 52, 56), 14, kind="ball")  # a leather jacket
    beam(s, (20, 7, 2), (8, 5, 2), 3, 3, BLACK, "rod")
    lump(s, (8, 4.6, 1.2), (2, 1.2, 1.2), (40, 120, 220), 10)
    lump(s, (27, 11, 5), (3, 3.4, 5.4), lambda u, v, w: BARK if v % 3 < 1 else (66, 42, 14), 10, roll=18, kind="ball")  # a boot
    return lump(s, (28, 6, 1.4), (3.4, 2, 1.6), DEEP, 20, kind="ball")


def washing_powder():
    s = litter(9, (SLATE, SAND, STEEL, NAVY, PLANK))

    def packet(u, v, w):
        if w > 6.2 or w < -6.8:
            return (222, 102, 28)
        if v < -2.4 and math.hypot(u, w + 0.5) < 3.4:
            return (236, 140, 80) if (round(u) + round(w)) % 3 else (222, 102, 28)
        return GREY if v < -2.4 and round(w) == 5 and round(u) % 2 else PALE

    lump(s, (18, 23, 6.5), (6, 3, 6.5), SLATE, -8)
    beam(s, (16, 20, 0), (17, 22, 20), 3.2, 3.2, STEEL, "rod")
    beam(s, (22, 19, 0), (21, 22, 19), 3.2, 3.2, GREY, "rod")
    lump(s, (8.5, 13, 8.2), (6.4, 3.4, 8.2), packet, 12, roll=-5)
    for x, y, z, r in ((17, 12, 4, 5), (26, 17, 5, 5), (28, 11, 3, 3.6), (21, 15, 8, 3.8), (13, 6, 2, 3)):  # crumpled paper
        lump(s, (x, y, z), (r, r * 0.86, r * 0.86), lambda u, v, w: PALE if math.sin(u * 1.4) + math.sin(v * 1.6 + 1) + math.sin(w * 1.5) > -0.6 else (196, 194, 184), x * 9, kind="ball")
    return bottle(s, 23, 7, 0, 2.4, 11, (52, 82, 104), (30, 30, 48), (150, 32, 44), RED)


def gas_and_tools():
    s = litter(10, (MOSS, SLATE, BARK, STEEL, IRON))
    for z in range(19):  # a gas bottle, rounded at its top
        r = 6 if z < 13 else 6 * math.sqrt(max(0.08, 1 - ((z - 13) / 6.4) ** 2))
        s.drum(9, 18, r, r, z, z + 1, mix(GREEN, (20, 60, 30), 0.35) if z in (0, 1, 12) else GREEN)
    s.drum(9, 18, 1.8, 1.8, 18, 22, SLATE).box(7, 17, 21, 12, 20, 23, MUSTARD)

    def mask(u, v, w):
        if v < -0.4 and w > 0 and 1 < abs(u) < 3.2 and w < 2.4 or v < -0.4 and -3 < w < -1.4 and abs(u) < 2.4 and round(u) % 2 == 0:
            return BLACK
        return SLATE if math.hypot(u / 4.2, w / 5) > 0.82 else GREY

    lump(s, (8.6, 11, 7), (4.4, 2.6, 5.2), mask, 4, kind="ball")  # a welder's mask
    beam(s, (10, 13, 20), (28, 7, 3), 2, 2, WOOD)  # two sledgehammers
    beam(s, (13, 14, 19), (24, 6, 1), 2, 2, PLANK)
    lump(s, (10, 13, 20), (2.4, 4, 2.4), lambda u, v, w: STEEL if abs(v) > 3 else SLATE, 10, 30)
    beam(s, (17, 19, 7), (30, 16, 9), 3.6, 4.4, lambda u, v, w: (122, 62, 24) if w > 0.6 else (92, 44, 16))  # the stock of a gun
    lump(s, (18, 20, 6), (4, 4, 6), SLATE, 25, kind="ball")

    def arm(u, v, w):  # an arm of steel
        return IRON if round(u) in (-5, 3, 9) else BRIGHT if u < 3 else GREY if round(u) % 2 else PALE

    beam(s, (6, 6, 3.2), (29, 5, 4), 5, 5, arm, "rod")
    lump(s, (5, 6, 3.4), (3.2, 3, 3.2), lambda u, v, w: STEEL if w > 0 else GREY, kind="ball")
    return lump(s, (20, 11, 2.4), (5, 3, 2.4), IRON, -20, kind="ball")


def papers():
    s = litter(11, (DARK_RED, STEEL, PAPER, SLATE, BRICK))

    def sheet(blue):
        def shade(u, v, w):
            if abs(u) > 6.4 or abs(v) > 4.6:
                return STEEL
            return BLUE if blue and math.hypot(u + 2, v - 1) < 2.6 else PALE if (round(v) + 9) % 3 else PAPER
        return shade

    lump(s, (12, 21, 9), (7.4, 5.4, 0.9), sheet(True), 100, -62)  # sheets that lean on what lies behind
    lump(s, (21, 22, 9), (7.4, 5.4, 0.9), sheet(False), 80, -58)
    lump(s, (26, 19, 6), (7.4, 5.4, 0.9), sheet(True), 60, -40)
    lump(s, (17, 20, 5), (9, 5, 5), PAPER, 4, kind="ball")
    for k, (x, y, yaw) in enumerate(((26, 9, 20), (25, 10, -14), (26, 8, 50))):
        lump(s, (x, y, 1 + k * 1.2), (6.6 - k, 4.8 - k * 0.6, 0.8), sheet(k == 2), yaw)
    lump(s, (9.5, 10, 4), (8, 5, 4), lambda u, v, w: DARK_RED if abs(w) > 3 else RED, -8)  # a tool box, its lid off
    lump(s, (9.5, 10, 7.6), (7, 4, 1), lambda u, v, w: YELLOW if (round(u) + round(v)) % 4 else IRON, -8)
    lump(s, (9.5, 9.4, 9), (5.4, 2.8, 1.8), lambda u, v, w: PALE if abs(w) < 1 else STEEL, 14, 6, kind="rod")

    def stained(u, v, w):  # a pillow with blood on it
        return (196, 66, 66) if math.sin(u * 1.3) + math.sin(v * 1.7 + 2) > 1.15 and u > -3 else (170, 170, 172)

    return lump(s, (20, 14, 9), (7.4, 5.2, 3), stained, 24, 14, kind="ball")


HEAPS = {
    "Junk_1": drum_and_pot,
    "Junk_2": scrap_metal,
    "Junk_3": saw_yard,
    "Junk_4": low_scraps,
    "Junk_5": cooker,
    "Junk_7": band_left_over,
    "Junk_8": wireless,
    "Junk_9": washing_powder,
    "Junk_10": gas_and_tools,
    "Junk_11": papers,
}


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("icon", type=Path, help="the icon file to write")
    args = parser.parse_args()
    args.icon.write_bytes(dmi_bytes({f"{name}-{step}": [view] for name, heap in HEAPS.items() for step, view in enumerate(heap().views(SIZE, FOOT, 32))}, 1))


if __name__ == "__main__":
    main()
