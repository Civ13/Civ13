#!/usr/bin/env python3
"""Rocket ships: the crewed lander, the rockets that fly to orbit, their capsules, and the station's reboost thruster.

They used to borrow the nuclear missile's picture. Every one is a small solid (create_solid_models.py), drawn from every
side for the 2.5D view. The flat view shows it from the front: what stands on legs or lies down at the flat view's own
angle (create_lander_gear.py), and a rocket upright at its full height.

    icons/obj/rocket_ships.dmi, rocket_ships_tilt.dmi    the lander, the four rockets, the capsules and the thruster
    icons/obj/rocket_stack.dmi                           the pieces of a rocket stacked on its launch stand, one over the other
                                                         (rocket_looks.dm). They are round, so one side does for every view.

White, steel, copper and heat shield brown: the colours of the rocket sections (create_rocket_sections.py). No warning
signs, stars or red noses, which belong to the missile. Drawn by this file alone.

    python3 tests/sprites/create_rocket_ships.py                     write the sheets
    python3 tests/sprites/create_rocket_ships.py --check             exit 1 if one is stale
    python3 tests/sprites/create_rocket_ships.py --preview out.png   all of them, flat and tilted
"""
import math
import multiprocessing
import sys
from pathlib import Path

import numpy as np
from PIL import Image

sys.path.insert(0, str(Path(__file__).resolve().parent))
import create_lander_gear as gear  # noqa: E402
import create_solid_models as solids  # noqa: E402
from create_lander_gear import FLAT_RISE, S, WAYS  # noqa: E402
from create_solid_models import Solid, mix  # noqa: E402

OUT = solids.ROOT / "icons" / "obj"
SHIP, SHIP_FOOT = (96, 192), 42       # one picture of a ship, and how far up it the middle of its tile is
PIECE, PIECE_FOOT = (64, 80), 16      # one of a piece of a stack
MIDDLE = 16                           # of the tile a ship stands on
RISE = FLAT_RISE + .2                 # how much of a height the flat view shows of what is low: enough of its front to know it by

INK, DARK, STEEL, PALE = (28, 30, 36), (58, 62, 72), (132, 140, 152), (186, 192, 200)
WHITE, SEAM, PANEL = (232, 234, 238), (176, 182, 192), (208, 212, 218)
COPPER, SOOT, SHIELD = (184, 102, 58), (112, 112, 118), (112, 68, 46)
GOLD, GOLD_DARK, ORANGE, BLUE = (206, 162, 66), (160, 118, 44), (222, 124, 44), (58, 98, 172)
GLASS, GLINT, LAMP = (52, 78, 98), (132, 172, 190), (246, 236, 196)
FRAMES = {"": ((150, 156, 166), DARK), "_s": ((118, 126, 138), DARK), "_a": (WHITE, BLUE), "_t": ((168, 160, 176), ORANGE), "_c": ((78, 82, 92), PALE)}


# ------------------------------------------------------------ building with round bodies

def turned(body, x, y, k, low, high, radius, colour):
    """A round body turned about an upright axis at x, y, from low to high; k is how much of a height is shown.

    radius is a number or gives one at a height. colour is one colour, or gives one at a height and an angle in degrees,
    0 at the front and more to the east."""
    at = radius if callable(radius) else lambda t: radius
    yy, xx = np.mgrid[0:body.d, 0:body.w] + .5
    far = np.hypot(xx - x, yy - y)
    angle = np.degrees(np.arctan2(xx - x, y - yy))
    for z in range(max(0, round(low * k)), min(body.h, round(high * k))):
        t = (z + .5) / k
        r = at(t)
        if r <= 0:
            continue
        there = far <= r
        body.c[z][there] = (*(int(v) for v in (colour(t, 0) if callable(colour) else colour)), 255)
        if callable(colour):
            for row, column in zip(*np.nonzero(there & (far > r - 2))):
                body.c[z, row, column] = (*(int(v) for v in colour(t, angle[row, column])), 255)
        body.out[z][there] = np.stack(((xx - x) / np.maximum(far, .01), (yy - y) / np.maximum(far, .01)), -1)[there]
        lean = (at(t - .5) - at(t + .5)) if callable(radius) else 0
        body.up[z][there] = min(1, lean / math.hypot(1, lean)) if lean > .05 else 0
    return body


def bell(body, x, y, k, low, high, wide, colour=COPPER):
    """An engine: its bell, dark inside and ringed, and the neck over it."""
    tall = high - low
    neck = low + tall * .68
    turned(body, x, y, k, low, neck, lambda t: wide * (1 - .55 * (t - low) / (neck - low)), lambda t, a: mix(colour, INK, .35) if round((t - low) / 2) % 2 else colour)
    return turned(body, x, y, k, neck, high, wide * .5, DARK)


def fin(body, x, y, k, way, near, out, low, high, tip, colour, thick=2):
    """A flat fin standing out at way degrees from the front, from near to out, sloping from high down to tip."""
    a = math.radians(way)
    for step in range(math.ceil((out - near) * 2) + 1):
        far = near + step / 2
        share = min(1, step / 2 / (out - near))
        top = high + (tip - high) * share
        for side in range(-thick, thick + 1):
            px, py = x + math.sin(a) * far + math.cos(a) * side / 2, y - math.cos(a) * far + math.sin(a) * side / 2
            for z in range(round(low * k), round(top * k)):
                body.set(px, py, z, mix(colour, INK, .3) if share > .9 else colour)
    return body


def ogive(low, high, wide, blunt=0):
    """The radius of a pointed round nose from low to high."""
    return lambda t: max(blunt * (t < high), wide * math.sqrt(max(0, 1 - ((t - low) / (high - low)) ** 1.8)))


def off(a, way):
    """How many degrees a is from way."""
    return abs((a - way + 180) % 360 - 180)


def window(t, a, way, height, wide=9, tall=3):
    """The colour of a round window at a height and an angle, or None off it."""
    far = math.hypot(off(a, way) / wide, (t - height) / tall)
    return None if far > 1 else STEEL if far > .72 else GLINT if t > height + .5 and (a - way) % 360 > 180 else GLASS


# ------------------------------------------------------------ the ships

def lander(flat):
    """Four seats on four wide legs: a gold foil landing stage with its engine, and a small grey cabin with a dish."""
    k = RISE if flat else 1
    body = Solid(88, 88, round(70 * k) + 4, x=MIDDLE - 44, y=MIDDLE - 44)
    c = 44
    up = lambda z: round(z * k)
    yy, xx = np.mgrid[0:88, 0:88] + .5 - c
    corner = np.maximum(np.maximum(np.abs(xx), np.abs(yy)), (np.abs(xx) + np.abs(yy)) / 1.36)  # eight sides
    for dx, dy in ((0, -1), (0, 1), (1, 0), (-1, 0)):
        foot = (c + dx * 35, c + dy * 35)
        for side in (-7, 7):
            body.line((c + dx * 20 + dy * side, c + dy * 20 + dx * side, up(16)), (c + dx * 31, c + dy * 31, up(8)), STEEL, 2)
        body.line((c + dx * 20, c + dy * 20, up(27)), (foot[0] - 1, foot[1] - 1, 2), GOLD_DARK, 3)
        body.drum(*foot, 6.5, 6.5, 0, up(3), lambda x, y, z, out: DARK if out > .8 else STEEL)
    bell(body, c, c, k, 4, 15, 10)
    for z in range(up(13), up(28)):                                               # the landing stage
        t = z / k
        layer, there = body.c[z], corner <= (22 if t > 15 else 19)
        crease = (np.floor(xx * .55 + t * .5) + np.floor(yy * .5 - t * .6)) % 5 == 0
        layer[there] = (*GOLD, 255)
        layer[there & crease] = (*(int(v) for v in mix(GOLD, GOLD_DARK, .6)), 255)
        if t < 15 or t > 26:
            layer[there] = (*GOLD_DARK, 255)
    body.box(c - 9, c - 23, up(15), c + 9, c - 21, up(25), lambda x, y, z: DARK if x in (c - 9, c + 8) or z in (up(15), up(25) - 1) else STEEL)
    for z in range(up(28), up(56)):                                               # the cabin
        t = z / k
        size = 17 if t < 47 else 17 - (t - 47) * .9
        there = np.maximum(np.maximum(np.abs(xx), np.abs(yy)), (np.abs(xx) + np.abs(yy)) / 1.3) <= size
        layer = body.c[z]
        layer[there] = (*(DARK if t < 30 else SEAM if 38.6 < t < 40 else PALE if t < 47 else WHITE), 255)
        if t >= 47:                                                             # one smooth light over its sloping roof
            far = np.maximum(np.hypot(xx, yy), .01)
            body.out[z][there], body.up[z][there] = np.stack((xx / far, yy / far), -1)[there], .65
        front = there & (yy < -size + 2)
        for column in np.flatnonzero(front.any(axis=0)):
            x = column + .5 - c
            colour = None
            if abs(x) < 6 and t < 41:
                colour = INK if abs(x) > 5 or t > 39.8 else ORANGE if 34 < t < 35.6 and x > 2 else WHITE       # the hatch
            elif 43 < t < 50 and abs(x) < 11:                                                                   # one wide window over it
                colour = INK if t > 48.8 or t < 44 or abs(x) > 10 or abs(x) < .8 else GLINT if -8 < x + t - 46 < -4 else GLASS
            if colour:
                layer[front[:, column], column] = (*colour, 255)
    for sx, sy in ((1, 1), (1, -1), (-1, 1), (-1, -1)):                             # a cluster of small jets at each corner
        x, y = c + sx * 14, c + sy * 14
        body.box(x - 2, y - 2, up(38), x + 2, y + 2, up(43), DARK)
        body.box(x - 1 + sx * 3, y - 1, up(39), x + 1 + sx * 3, y + 1, up(42), ORANGE)
        body.box(x - 1, y - 1 + sy * 3, up(39), x + 1, y + 1 + sy * 3, up(42), ORANGE)
    turned(body, c, c + 2, k, 55, 58, 6.5, lambda t, a: DARK if a % 60 < 10 else STEEL)
    turned(body, c, c + 2, k, 58, 59.4, 4, DARK)
    body.line((c - 11, c + 7, up(48)), (c - 11, c + 7, up(59)), STEEL, 2)
    turned(body, c - 10, c + 6, k, 58, 63, lambda t: 1.5 + (t - 58) * 1.1, lambda t, a: SEAM if t > 61.6 else WHITE)
    body.line((c + 10, c + 6, up(50)), (c + 10, c + 6, up(68)), INK)
    for z in range(up(4), up(28)):                                                # the ladder down the front leg
        y = c - 22 - round((28 - z / k) * .42)
        for x in (c - 4, c + 3):
            body.set(x, y, z, PALE)
        if round(z / k) % 4 == 0:
            body.box(c - 4, y, z, c + 4, y + 1, z + 1, PALE)
    return body


def tower(body, c, k, low, legs=4):
    """The escape tower over a capsule: a lattice, and the small rocket that pulls it clear."""
    up = lambda z: round(z * k)
    for sx, sy in ((1, 1), (1, -1), (-1, 1), (-1, -1)):
        body.line((c + sx * legs, c + sy * legs, up(low)), (c + sx * 1, c + sy * 1, up(low + 12)), ORANGE)
    turned(body, c, c, k, low + 11, low + 24, lambda t: 2.6 if t < low + 21 else 2.6 - (t - low - 21) * .7, lambda t, a: DARK if t < low + 13 else WHITE)
    return body


def cone(low, high, wide, top):
    return lambda t: wide + (top - wide) * (t - low) / (high - low)


def capsule_shade(low, high, hatch=True, ways=(-52, 52)):
    """A crew capsule's skin: white panels, a hatch at the front, a window each side of it."""
    middle = low + (high - low) * .5

    def shade(t, a):
        for way in ways:
            glass = window(t, a, way, middle + 2, 13, 2.8)
            if glass:
                return glass
        if hatch and off(a, 0) < 21 and low + 3 < t < low + (high - low) * .72:
            return INK if off(a, 0) > 16 or t < low + 4.2 else GLASS if t > middle + 1 and off(a, 0) < 9 else PANEL
        if t < low + 1.5 or t > high - 1.2:
            return STEEL
        return SEAM if off(a % 45, 22.5) > 20.5 or abs(t - middle) < .6 else WHITE
    return shade


def orbital(flat):
    """Two stages, a three-seat capsule and its escape tower."""
    k = 1
    body, c = Solid(56, 56, 150, x=MIDDLE - 28, y=MIDDLE - 28), 28
    for sx, sy in ((1, 1), (1, -1), (-1, 1), (-1, -1)):
        bell(body, c + sx * 7, c + sy * 7, k, 0, 10, 5.5)
    for way in (45, 135, 225, 315):
        fin(body, c, c, k, way, 13, 23, 3, 22, 9, PALE)

    def first(t, a):
        if t < 10 or 58 < t < 61:
            return DARK
        if 24 < t < 26 or 44 < t < 45.4:
            return SEAM
        if t < 24:
            return PALE if a % 90 < 45 else WHITE
        return SEAM if a % 60 < 4 else WHITE
    turned(body, c, c, k, 7, 62, 15, first)
    turned(body, c, c, k, 62, 69, cone(62, 69, 15, 12.5), lambda t, a: DARK if a % 30 < 8 else STEEL)

    def second(t, a):
        if t < 72 or 92 < t < 94:
            return ORANGE if t > 90 else DARK
        return SEAM if a % 60 < 5 else WHITE
    turned(body, c, c, k, 69, 95, 12.5, second)
    turned(body, c, c, k, 95, 100, 11.5, lambda t, a: DARK if a % 45 < 7 else PALE)
    turned(body, c, c, k, 100, 103, 13, SHIELD)
    turned(body, c, c, k, 103, 123, cone(103, 123, 12.5, 4.5), capsule_shade(103, 123))
    return tower(body, c, k, 121)


def reusable(flat):
    """An eight-seat crew ship on a booster with grid fins and folded legs, scorched from its last landing."""
    k = 1
    body, c = Solid(56, 56, 146, x=MIDDLE - 28, y=MIDDLE - 28), 28
    for i in range(5):
        a = math.radians(72 * i)
        bell(body, c + 8.5 * math.sin(a), c - 8.5 * math.cos(a), k, 0, 9, 4.5, STEEL)
    bell(body, c, c, k, 0, 9, 4.5, STEEL)

    def booster(t, a):
        if t < 9 or t > 82:
            return DARK
        if 47 < t < 48.2 or 66 < t < 67.2:
            return SEAM
        clean = SEAM if a % 60 < 4 else WHITE
        return mix(SOOT, clean, max(0, min(1, (t - 10 - 3 * math.sin(a / 17)) / 34)))
    turned(body, c, c, k, 7, 84, 13.5, booster)
    for way in (45, 135, 225, 315):                                              # the legs, folded up along its foot
        fin(body, c, c, k, way, 12, 17.5, 4, 38, 10, DARK, 5)
    for way in (0, 90, 180, 270):                                                # the grid fins
        a = math.radians(way)
        for out in range(24, 44):
            for side in range(-9, 10):
                x, y = c + math.sin(a) * out / 2 + math.cos(a) * side / 2, c - math.cos(a) * out / 2 + math.sin(a) * side / 2
                for z in (76, 77, 78):
                    body.set(x, y, z, DARK if out > 41 or abs(side) > 7 or out % 10 < 2 else STEEL)

    def ship(t, a):
        if off(a, 180) < 62:
            return INK if t % 4 < 1 else DARK                                     # heat tiles down its back
        if t < 87 or 96 < t < 97.2:
            return STEEL
        for way in (-60, -30, 30, 60):
            glass = window(t, a, way, 112, 8, 2.6)
            if glass:
                return glass
        if off(a, 0) < 17 and 98 < t < 110:
            return INK if off(a, 0) > 13 or t < 99.2 or t > 108.8 else PANEL
        if 119 < t < 121:
            return BLUE
        return WHITE
    turned(body, c, c, k, 84, 118, 13.5, ship)
    turned(body, c, c, k, 118, 142, ogive(118, 142, 13.5), ship)
    for way in (90, 270):
        fin(body, c, c, k, way, 13, 20, 86, 102, 89, DARK)
        fin(body, c, c, k, way, 8, 14, 124, 134, 126, DARK)
    return body


def freighter(flat):
    """A stout uncrewed rocket: a short first stage under a wide hold with cargo doors."""
    k = 1
    body, c = Solid(56, 56, 122, x=MIDDLE - 28, y=MIDDLE - 28), 28
    for i in range(4):
        a = math.radians(45 + 90 * i)
        bell(body, c + 9 * math.sin(a), c - 9 * math.cos(a), k, 0, 11, 6)
    for way in (0, 90, 180, 270):
        fin(body, c, c, k, way, 14, 22, 3, 16, 7, STEEL, 3)

    def first(t, a):
        if t < 11:
            return DARK
        if 47 < t < 50:
            return ORANGE
        return DARK if 28 < t < 29.2 else (146, 152, 162) if a % 40 < 4 else (164, 170, 180)
    turned(body, c, c, k, 8, 51, 15.5, first)
    turned(body, c, c, k, 51, 57, cone(51, 57, 15.5, 18.5), DARK)

    def hold(t, a):
        door = off(a, 0)
        if t < 60 or t > 97:
            return STEEL
        if door < 58 and 63 < t < 94:                                              # two doors, and the bars that hold them shut
            if door < 2.5 or door > 54 or t < 64.4 or t > 92.6:
                return INK
            if 10 < door < 15:
                return GOLD if 72 < t < 75 or 83 < t < 86 else STEEL
            return SEAM if 78 < t < 79.2 or 33 < door < 36 else PANEL
        return SEAM if a % 30 < 4 else WHITE
    turned(body, c, c, k, 57, 99, 18.5, hold)
    turned(body, c, c, k, 99, 117, ogive(97, 117.5, 18.5), lambda t, a: DARK if t > 113 else SEAM if a % 60 < 3 else WHITE)
    turned(body, c, c, k, 116, 119, 3, DARK)
    return body


def launcher(flat):
    """A slim rocket under a round payload fairing that splits down the middle."""
    k = 1
    body, c = Solid(40, 40, 120, x=MIDDLE - 20, y=MIDDLE - 20), 20
    bell(body, c, c, k, 0, 9, 6.5)
    for way in (45, 135, 225, 315):
        fin(body, c, c, k, way, 7, 14, 3, 17, 7, BLUE)

    def body_shade(t, a):
        if t < 9 or 42 < t < 46:
            return DARK
        if 60 < t < 63:
            return BLUE
        return SEAM if a % 90 < 6 or 25 < t < 26.2 else WHITE
    turned(body, c, c, k, 6, 66, 8.5, body_shade)
    turned(body, c, c, k, 66, 72, cone(66, 72, 8.5, 12.5), STEEL)

    def fairing(t, a):
        if off(a, 0) < 4 or off(a, 180) < 4:
            return DARK                                                         # where its halves part
        if t < 74 or 90 < t < 91.2:
            return SEAM
        return WHITE
    turned(body, c, c, k, 72, 93, 12.5, fairing)
    return turned(body, c, c, k, 93, 115, ogive(93, 115, 12.5), fairing)


def capsule(flat):
    """The three-seat capsule in orbit: cone, heat shield, the ring with its retro-rockets and a docking collar on top."""
    k = RISE if flat else 1
    body, c = Solid(56, 56, round(54 * k) + 3, x=MIDDLE - 28, y=MIDDLE - 28), 28
    for way in (45, 135, 225, 315):
        a = math.radians(way)
        bell(body, c + 13 * math.sin(a), c - 13 * math.cos(a), k, 0, 7, 4, STEEL)
    turned(body, c, c, k, 4, 13, 19, lambda t, a: DARK if t < 5.5 or a % 45 < 5 else GOLD if a % 90 < 45 else PALE)
    turned(body, c, c, k, 13, 17, 21.5, lambda t, a: SHIELD if t > 14.5 else mix(SHIELD, INK, .35))
    turned(body, c, c, k, 17, 45, cone(17, 45, 21, 8), capsule_shade(17, 45))
    turned(body, c, c, k, 45, 50, 8, lambda t, a: GOLD if a % 60 < 12 else STEEL)
    return turned(body, c, c, k, 50, 51.5, 5, DARK)


def return_capsule(flat):
    """The way home from a station: a small capsule standing in its docking ring, latched to the floor."""
    k = RISE if flat else 1
    body, c = Solid(36, 36, round(38 * k) + 2, x=MIDDLE - 18, y=MIDDLE - 18), 18
    turned(body, c, c, k, 0, 4, 15.5, lambda t, a: DARK if t < 1.5 else STEEL)
    for way in (45, 135, 225, 315):
        a = math.radians(way)
        body.box(round(c + 14 * math.sin(a)) - 2, round(c - 14 * math.cos(a)) - 2, 0, round(c + 14 * math.sin(a)) + 2, round(c - 14 * math.cos(a)) + 2, round(7 * k), GOLD)
    turned(body, c, c, k, 4, 7, 13.5, SHIELD)

    def shade(t, a):
        if off(a, 0) < 32 and 9 < t < 24:
            return INK if off(a, 0) > 26 or t < 10.2 or t > 22.8 else LAMP if 19 < t < 21.5 and off(a, 0) < 14 else ORANGE if 14 < t < 15.6 and 5 < a < 20 else PANEL
        for way in (-68, 68):
            glass = window(t, a, way, 18, 15, 2.6)
            if glass:
                return glass
        return STEEL if t < 8.4 or t > 28.6 else SEAM if off(a % 45, 22.5) > 19.5 else WHITE
    turned(body, c, c, k, 7, 30, cone(7, 30, 13, 5.5), shade)
    turned(body, c, c, k, 30, 33, 6, lambda t, a: GOLD if a % 60 < 14 else STEEL)
    return turned(body, c, c, k, 33, 34.4, 3.8, DARK)


def thruster(flat):
    """A rocket engine lying on a short truss: the truss at the back, its tank in the middle, the bell to the front."""
    k = RISE if flat else 1
    body = Solid(32, 36, round(28 * k) + 3, y=-3)
    up = lambda z: round(z * k)
    high, low = up(22), up(5)
    for x in (7, 23):                                                             # the truss
        for z in (low, high):
            body.box(x, 13, z, x + 2, 35, z + 2, STEEL)
        for y in range(13, 35):
            share = (y - 13) % 11 / 11
            z = low + (high - low) * (share if (y - 13) // 11 % 2 else 1 - share)
            body.box(x, y, round(z), x + 2, y + 1, round(z) + 2, PALE)
    for y in (13, 33):
        for z in (low, high):
            body.box(7, y, z, 25, y + 2, z + 2, STEEL)
        for x in (7, 23):
            body.box(x, y, low, x + 2, y + 2, high, STEEL)
    c, mid = 16, 14
    for z in range(body.h):
        t = z / k
        for y in range(13, 31):
            for x in range(6, 26):                                                 # the tank
                if ((x + .5 - c) / 8) ** 2 + ((y + .5 - 22) / 9) ** 2 + ((t - mid) / 8) ** 2 <= 1:
                    body.set(x, y, z, GOLD if 20 < y < 24 else WHITE)
        for y in range(0, 15):
            r = 9 - y * .62 if y < 9 else 3.6                                      # the bell, and the neck behind it
            for x in range(4, 28):
                far = math.hypot(x + .5 - c, t - mid)
                if far <= r:
                    hollow = y < 2 and far < r - 1.8
                    body.set(x, y, z, None if hollow and y < 1 else INK if hollow else DARK if y > 8 else mix(COPPER, INK, .3) if y % 3 == 0 else COPPER)
    return body


# ------------------------------------------------------------ the pieces of a stack

ROUND = 13                            # the radius of a stacked rocket


def piece(build):
    """A piece of a stack as a solid in the middle of its tile, k = 1 for both views."""
    def made(flat=False):
        body = Solid(56, 56, 64, x=MIDDLE - 28, y=MIDDLE - 28)
        build(body, 28)
        return body
    return made


def tank_piece(frame):
    def build(body, c):
        skin, band = FRAMES[frame]
        turned(body, c, c, 1, 0, 16, ROUND, lambda t, a: DARK if t < 1 else band if 3 < t < 5 else mix(skin, INK, .22) if a % 60 < 4 or 10 < t < 11 else skin)
    return build


def decoupler_piece(frame):
    def build(body, c):
        skin, band = FRAMES[frame]
        turned(body, c, c, 1, 0, 8, ROUND, lambda t, a: ORANGE if 3 < t < 5.5 and a % 30 < 9 else DARK if t < 7 else mix(skin, INK, .2))
    return build


def sea_engine(body, c):
    for sx, sy in ((1, 1), (1, -1), (-1, 1), (-1, -1)):
        bell(body, c + sx * 6, c + sy * 6, 1, 0, 11, 5.5)
    turned(body, c, c, 1, 9, 16, ROUND, lambda t, a: DARK if t < 10.5 or a % 30 < 5 else STEEL)


def vacuum_engine(body, c):
    bell(body, c, c, 1, 0, 10, 9, STEEL)
    turned(body, c, c, 1, 9, 14, ROUND, lambda t, a: DARK if a % 45 < 6 else STEEL)


def nuclear_engine(body, c):
    bell(body, c, c, 1, 0, 9, 8, STEEL)
    turned(body, c, c, 1, 8, 18, 9, lambda t, a: DARK if t % 3 < 1 else (104, 122, 92))
    turned(body, c, c, 1, 17, 20, ROUND, DARK)


def two(engine):
    """Two or more engines at the foot of one stage: they sit side by side under one ring, not one over the other."""
    def build(body, c):
        if engine is sea_engine:
            for way in range(0, 360, 60):
                a = math.radians(way + 30)
                bell(body, c + 9.5 * math.sin(a), c - 9.5 * math.cos(a), 1, 0, 11, 4.6)
            bell(body, c, c, 1, 0, 11, 4.6)
            turned(body, c, c, 1, 9, 16, lambda t: ROUND + max(0, 13 - t) * .5, lambda t, a: DARK if t < 10.5 or a % 30 < 5 else STEEL)
            return
        for side in (-6, 6):
            if engine is vacuum_engine:
                bell(body, c + side, c, 1, 0, 10, 5.8, STEEL)
            else:
                bell(body, c + side, c, 1, 0, 9, 5.4, STEEL)
                turned(body, c + side, c, 1, 8, 18, 5.6, lambda t, a: DARK if t % 3 < 1 else (104, 122, 92))
        turned(body, c, c, 1, 9 if engine is vacuum_engine else 17, 14 if engine is vacuum_engine else 20, ROUND, lambda t, a: DARK if engine is nuclear_engine or a % 45 < 6 else STEEL)
    return build


def service_module(body, c):
    bell(body, c, c, 1, 0, 6, 6)
    turned(body, c, c, 1, 5, 17, ROUND, lambda t, a: DARK if t < 6 else BLUE if 8 < t < 14 and 14 < a % 60 < 46 else SEAM if a % 60 < 4 else WHITE)


def crew_capsule(body, c):
    turned(body, c, c, 1, 0, 22, cone(0, 22, ROUND, 5), capsule_shade(0, 22))
    turned(body, c, c, 1, 22, 24, 4, DARK)


def cargo_bay(body, c):
    def shade(t, a):
        door = off(a, 0)
        if t < 1 or t > 17.5:
            return DARK
        if door < 56 and 2.5 < t < 16:
            return INK if door < 3 or door > 51 or t < 3.6 or t > 15 else GOLD if 12 < door < 20 and 8 < t < 11 else PANEL
        return SEAM if a % 30 < 5 else WHITE
    turned(body, c, c, 1, 0, 18.6, ROUND, shade)


def probe_bus(body, c):
    turned(body, c, c, 1, 0, 3, 9, DARK)
    body.box(c - 7, c - 7, 3, c + 7, c + 7, 14, lambda x, y, z: GOLD_DARK if (x + z) % 5 == 0 else GOLD)
    for side in (-1, 1):
        x0 = c + (7 if side > 0 else -21)
        body.box(x0, c - 1, 4, x0 + 14, c + 1, 13, lambda x, y, z: PALE if (x - x0) % 7 == 0 or z in (4, 12) else BLUE)
    turned(body, c, c, 1, 14, 20, lambda t: 2 + (t - 14) * .9, WHITE)
    body.line((c, c, 19), (c, c, 24), INK)


def nose(body, c):
    """The cap over a load, where no capsule or probe tops the stack."""
    turned(body, c, c, 1, 0, 20, ogive(0, 20.5, ROUND), lambda t, a: DARK if t > 17 else SEAM if a % 60 < 4 or t < 1.4 else WHITE)


def shield(tall, colour):
    def build(body, c):
        turned(body, c, c, 1, 0, tall, ROUND + .9, lambda t, a: mix(colour, INK, .3) if a % 24 < 4 or t < 1 else colour)
    return build


def parachutes(body, c):
    turned(body, c, c, 1, 0, 7, lambda t: 5.6 - t * .35, lambda t, a: DARK if t < 1 else ORANGE if a % 60 < 30 else WHITE)


def parachutes_under(body, c):
    """The same with something mounted over them: a ring of struts holds it up."""
    parachutes(body, c)
    turned(body, c, c, 1, 0, 1.2, 7, DARK)
    for way in range(0, 360, 30):
        a = math.radians(way + 15)
        body.line((c + 6 * math.sin(a), c - 6 * math.cos(a), 0), (c + 11.5 * math.sin(a), c - 11.5 * math.cos(a), 6), STEEL, 2)


def landing_rockets(body, c):
    for way in range(0, 360, 45):
        a = math.radians(way + 22)
        turned(body, c + 10 * math.sin(a), c - 10 * math.cos(a), 1, 0, 4, 2.4, ORANGE)
    turned(body, c, c, 1, 3, 6, ROUND, DARK)


def landing_legs(body, c):
    turned(body, c, c, 1, 1, 5, ROUND, STEEL)
    for way in (45, 135, 225, 315):
        a = math.radians(way)
        x, y = c + 22 * math.sin(a), c - 22 * math.cos(a)
        body.line((c + 11 * math.sin(a), c - 11 * math.cos(a), 9), (x - 1, y - 1, 1), GOLD, 2)
        body.drum(x, y, 4, 4, 0, 2, DARK)


def booster(body, c):
    bell(body, c, c, 1, 0, 6, 4.6)
    turned(body, c, c, 1, 5, 46, 5.4, lambda t, a: DARK if t < 7 or 40 < t < 42 else SEAM if 18 < t < 19 or 30 < t < 31 else WHITE)
    turned(body, c, c, 1, 46, 56, ogive(46, 56, 5.4), ORANGE)


# name = (its solid, how much of the stack's height it takes)
PIECES = {
    "e": (sea_engine, 16), "v": (vacuum_engine, 14), "n": (nuclear_engine, 20), "m": (service_module, 17), "c": (crew_capsule, 24), "k": (cargo_bay, 18),
    "q": (probe_bus, 20), "x": (shield(3, SHIELD), 3), "y": (shield(5, (84, 52, 44)), 5), "r": (parachutes, 7), "l": (landing_rockets, 6), "g": (landing_legs, 5), "b": (booster, 0), "nose": (nose, 20),
    "e2": (two(sea_engine), 16), "v2": (two(vacuum_engine), 14), "n2": (two(nuclear_engine), 20), "r2": (parachutes_under, 7),
}
PIECES.update({f"t{frame}": (tank_piece(frame), 16) for frame in FRAMES})
PIECES.update({f"d{frame}": (decoupler_piece(frame), 8) for frame in FRAMES})

# name = (its solid, whether it looks another way when it is turned)
SHIPS = {
    "lander": (lander, False), "orbital_rocket": (orbital, False), "reusable_rocket": (reusable, False), "freighter": (freighter, False),
    "satellite_launcher": (launcher, False), "capsule": (capsule, False), "return_capsule": (return_capsule, False), "thruster": (thruster, True),
}
UPRIGHT = {"orbital_rocket", "reusable_rocket", "freighter", "satellite_launcher"}


# ------------------------------------------------------------ the sheets

def flat_views(name):
    build, turns = SHIPS[name]
    if name in UPRIGHT:
        body = build(True)
        return [body.view(body.faces(), 0, SHIP, SHIP_FOOT)]
    return [gear.flat_view(build, way, SHIP, SHIP_FOOT) for way in (WAYS if turns else (S,))]


def round_views(job):
    """A share of the pictures of a ship from all round: job = (its name, the first, how many apart)."""
    name, first, apart = job
    body = SHIPS[name][0](False)
    faces, sides = body.faces(), body.sides()
    return {step: body.view(faces, step * 2 * math.pi / sides, SHIP, SHIP_FOOT) for step in range(first, sides, apart)}


def piece_view(name):
    body = piece(PIECES[name][0])()
    return body.view(body.faces(), 0, PIECE, PIECE_FOOT)


def sheets():
    workers = min(4, multiprocessing.cpu_count())
    with multiprocessing.Pool(workers) as pool:
        flat = pool.map_async(flat_views, SHIPS)
        pieces = pool.map_async(piece_view, PIECES)
        jobs = [(name, first, workers) for name in SHIPS for first in range(workers)]
        parts = pool.map(round_views, jobs, 1)
        yield "rocket_ships.dmi", SHIP, list(zip(SHIPS, flat.get()))
        views = {name: {} for name in SHIPS}
        for (name, *_), part in zip(jobs, parts):
            views[name].update(part)
        yield "rocket_ships_tilt.dmi", SHIP, [(f"{name}-{step}", [views[name][step]]) for name in SHIPS for step in sorted(views[name])]
        yield "rocket_stack.dmi", PIECE, [(f"stack_{name}", [picture]) for name, picture in zip(PIECES, pieces.get())] + [("stack_none-0", [Image.new("RGBA", PIECE)])]


# ------------------------------------------------------------ a look at it all

STACKS = (("e", "t_a", "t_a", "d_a", "v", "t_a", "d_a", "m", "x", "c", "r"), ("e", "t_s", "t_s", "t_s", "d_s", "v", "t_s", "k", "nose"), ("e2", "t_c", "t_c", "d_c", "v2", "t_c", "d_c", "m", "g", "q"), ("e", "t_t", "t_t", "d_t", "n2", "t_t", "l", "y", "c", "r2", "m", "nose"))


def stacked(names, boosters=0):
    out = Image.new("RGBA", (96, 260))
    for side in (-1, 1)[:boosters]:
        out.alpha_composite(piece_view("b"), (16 + side * 18, 260 - 80))
    at = 0
    for name in names:
        out.alpha_composite(piece_view(name), (16, 260 - 80 - at))
        at += PIECES[name][1]
    return out


def preview(path):
    ground = (112, 116, 112, 255)
    out = Image.new("RGBA", (96 * len(SHIPS), 192 * 3 + 270), ground)
    for i, name in enumerate(SHIPS):
        out.alpha_composite(flat_views(name)[0], (96 * i, 0))
        body = SHIPS[name][0](False)
        faces = body.faces()
        for row, way in enumerate((0, 35)):
            out.alpha_composite(body.view(faces, math.radians(way), SHIP, SHIP_FOOT), (96 * i, 192 * (row + 1)))
    for i, names in enumerate(STACKS):
        out.alpha_composite(stacked(names, 2 * (i == 1)), (96 * i, 192 * 3 + 5))
    for i, way in enumerate(WAYS):
        out.alpha_composite(gear.flat_view(thruster, way, SHIP, SHIP_FOOT), (96 * (4 + i), 192 * 3 + 40))
    out.resize((out.width * 2, out.height * 2), Image.NEAREST).save(path)


def main():
    if "--preview" in sys.argv:
        preview(sys.argv[sys.argv.index("--preview") + 1])
        return 0
    check, good = "--check" in sys.argv, True
    for name, size, states in sheets():
        data = gear.dmi(size, states)
        if not check:
            (OUT / name).write_bytes(data)
            print(name, len(states), "states")
        elif not gear.same(OUT / name, data):
            print("stale:", name)
            good = False
    if check and good:
        print("the rocket ships are up to date")
    return 0 if good else 1


if __name__ == "__main__":
    sys.exit(main())
