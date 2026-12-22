#!/usr/bin/env python3
"""The hulls round the ships of the Voyage map: icons/obj/vehicles/voyage_hulls.dmi.

The Voyage ship and the ships she meets are laid on the map as square walls and
decks. This file reads their shapes from the maps and draws one hull round each:
a curved bow with a stem and head rails, planked sides with their gun ports, a
stern with its windows, a rudder and a bowsprit. The picture is cut into 32x32
tiles; code/game/objects/map_metadata/voyage_hull.dm puts them on the water
round the ship, and on the open air over the lower deck's walls.

    <ship>_hull_<x>_<y>     the hull, x tiles east and y tiles north of the
                            south-west corner of the box round the ship's decks
    <ship>_spar_<x>_<y>     her bowsprit, over the hull
    <ship>_foam_<x>_<y>     the water she throws up while she sails (the
                            players' own ship only: the others lie still)

Each ship heads east. Drawn by this file, no outside art.

    python3 tests/sprites/create_voyage_hulls.py             write the sheet
    python3 tests/sprites/create_voyage_hulls.py --check     exit 1 if it is stale
"""
import math
import re
import sys
from pathlib import Path

import numpy as np
from PIL import Image
from PIL.PngImagePlugin import PngInfo

ROOT = Path(__file__).resolve().parents[2]
SHEET = ROOT / 'icons' / 'obj' / 'vehicles' / 'voyage_hulls.dmi'
MAPS = ROOT / 'maps'
SHIPS = {
    'voyage': MAPS / 'special' / 'voyage.dmm',
    'ship1': MAPS / 'zones' / 'voyage' / 'south' / 'ship1_spanish.dmm',
    'ship2': MAPS / 'zones' / 'voyage' / 'south' / 'ship2_spanish.dmm',
    'ship3': MAPS / 'zones' / 'voyage' / 'south' / 'ship3_spanish.dmm',
    'ship5': MAPS / 'zones' / 'voyage' / 'south' / 'ship5_spanish.dmm',
    'ship6': MAPS / 'zones' / 'voyage' / 'south' / 'ship6_spanish.dmm',
}
T = 32
WEST, EAST, NORTH, SOUTH = 4, 9, 2, 3     # empty tiles kept round a ship's box
DEEP, SHALLOW = 42, 26                    # how much of her side shows under the rail

LINE = (3, 3, 10)
NAVY = [(8, 3, 31), (6, 3, 20), (0, 5, 27), (12, 8, 42)]
OCHRE = [(114, 91, 44), (103, 82, 39), (96, 76, 36), (84, 66, 31)]
TRIM = [(212, 170, 86), (203, 160, 76), (163, 126, 58)]
WOOD = [(120, 78, 44), (104, 66, 37), (90, 56, 31), (72, 44, 24), (54, 33, 19)]
DECK = [(96, 66, 42), (84, 56, 35), (76, 50, 31), (50, 32, 20)]
SPAR = [(150, 103, 58), (128, 84, 45), (106, 67, 34), (74, 45, 22)]
ROPE = (178, 150, 98)
CANVAS = [(226, 220, 204), (204, 197, 180), (170, 163, 147)]
IRON = [(112, 118, 130), (78, 84, 96)]
GLASS = [(255, 214, 120), (232, 172, 74)]
FOAM = (206, 224, 230)
WHITE = (240, 248, 251)


def read_map(path):
    """The tile definitions of a map: {(x, y, z): definition}."""
    text = path.read_text(encoding='utf-8', errors='replace')
    defs = dict(re.findall(r'^"(\w+)" = \((.*?)\)$', text, re.M | re.S))
    n = len(next(iter(defs)))
    out = {}
    for x0, y0, z, body in re.findall(r'\((\d+),(\d+),(\d+)\) = \{"\n(.*?)\n"\}', text, re.S):
        rows = body.split('\n')
        for j, row in enumerate(rows):
            for i in range(0, len(row), n):
                out[int(x0) + i // n, int(y0) + len(rows) - 1 - j, int(z)] = defs[row[i:i + n]]
    return out


class Ship:
    """One ship's shape, read from her map."""

    def __init__(self, path):
        cells = read_map(path)
        deck = {z: {k[:2] for k, d in cells.items() if k[2] == z and self.is_deck(d)} for z in (1, 2)}
        self.lower, self.upper = deck[1], deck[2]
        every = self.lower | self.upper
        self.x0, self.x1 = min(x for x, y in every), max(x for x, y in every)
        self.y0, self.y1 = min(y for x, y in every), max(y for x, y in every)
        self.ports = sorted({x for (x, y, z), d in cells.items() if z == 1 and re.search(r'/ship/aport\d(?!/north)', d)})
        self.w = self.x1 - self.x0 + 1 + WEST + EAST
        self.h = self.y1 - self.y0 + 1 + NORTH + SOUTH

    @staticmethod
    def is_deck(d):
        return '/obj/covers/repairedfloor/ship' in d or '/obj/covers/wood_ship' in d

    def cell(self, x, y):
        """The canvas column and row of a map tile."""
        return x - self.x0 + WEST, self.y1 + NORTH - y

    def mask(self, cells):
        out = np.zeros((self.h * T, self.w * T), bool)
        for x, y in cells:
            i, j = self.cell(x, y)
            out[j * T:j * T + T, i * T:i * T + T] = True
        return out


def smooth(v, reach, keep):
    """A line that never comes inside v (larger is further out), with its steps drawn out to gentle curves."""
    n = len(v)
    wide = np.array([v[max(0, i - reach):i + reach + 1].max() for i in range(n)], float)
    kernel = np.exp(-(np.arange(-reach, reach + 1) / (reach * .55)) ** 2)
    kernel /= kernel.sum()
    out = np.convolve(np.pad(wide, reach, mode='edge'), kernel, 'valid')
    return np.maximum(out, v) if keep else out


class Hull:
    """The curve of a hull: how far she reaches from her keel line on either side at every column, at a depth under the rail."""
    MARGIN = 5           # the rail stands this far outside the walls
    RAKE = 13            # her stem leans forward this much over the depth of her side

    def __init__(self, ship, depth):
        self.ship, self.depth = ship, depth
        north = ship.mask(ship.upper | ship.lower)
        # The lower deck of the Voyage ship is a tile wider to the south: that row is her side, seen from the upper deck.
        south = ship.mask(ship.upper)
        cols = np.nonzero(south.any(0))[0]
        self.stern, front = cols[0], cols[-1] + 1
        rows = np.nonzero(south[:, front - 1])[0]
        self.keel = (rows[0] + rows[-1] + 1) / 2
        n = ship.w * T
        up, down = np.zeros(n), np.zeros(n)
        for x in range(self.stern, front):
            r = np.nonzero(north[:, x] if x in cols else south[:, x])[0]
            up[x] = self.keel - r[0]
            down[x] = np.nonzero(south[:, x])[0][-1] + 1 - self.keel
        self.sides = [self.side(up, front), self.side(down, front)]
        self.tip = max(s[1] + s[2] for s in self.sides)
        self.front = front

    def side(self, v, front):
        """(line, start of the bow, length of the bow, half beam at its start) for one side."""
        m = self.MARGIN
        # the widest place near the front starts the bow
        near = v[front - 12 * T:front]
        beam = near[near > 0].max()
        start = front - 12 * T + np.nonzero(near == beam)[0][-1] + 1
        beam += m
        corners = [(x, v[x - 1]) for x in range(start + 1, front + 1) if x == front or v[x] < v[x - 1]]
        length = 2.2 * T
        while any(self.curve((x + m * .6 - start) / length) * beam < y + m * .6 for x, y in corners):
            length += 1
        line = v.copy()
        line[start:] = v[start - 1]
        line[:self.stern] = v[self.stern]
        line = smooth(line, 40, True) + m
        return line, start, length, beam

    @staticmethod
    def curve(u):
        """The plan of a bow: 1 where it starts, 0 at the stem."""
        return 1 - min(1, max(0, u)) ** 1.6

    def reach(self, side, x, down=0):
        """How far she stands out from the keel line at column x, down pixels under her rail; below 0 is clear of her."""
        line, start, _, beam = self.sides[side]
        k = down / self.depth
        stern = self.stern - self.MARGIN + 9 * k ** 1.5
        if x < stern:
            return -1
        length = self.tip - start - self.RAKE * k ** .8
        body = line[min(x, len(line) - 1)]
        if x > start:
            body = min(body, beam) if x > start + T else body
            u = (x - start) / length
            if u >= 1:
                return -1
            body = body * self.curve(u)
        # the quarters are rounded, not cut square
        q = (x - stern) / 10
        if q < 1:
            body -= 7 * (1 - q) ** 2
        return body - 3 * k


def grain(x, y, a, b):
    """A repeatable 0..1 noise for wood grain."""
    return ((x * a + y * b) ^ (x * 13 + y * 7) ^ (y * y * 3)) % 97 / 97


def strake(hull, x, down):
    """The colour of her side, down pixels under the rail."""
    d = hull.depth
    f = down / d
    if down <= 2:
        return TRIM[1] if down < 2 else TRIM[2]
    if down == 3:
        return LINE
    # From the rail: navy bulwark, ochre gun strake, black wale, bare planks, the wet line.
    a, b, c = .30, .66, .78
    seam = 6
    if f < a:
        c0 = NAVY[(down // 3) % 2]
        return c0
    if f < b:
        y = down - int(d * a)
        if y == 0:
            return TRIM[1]
        if y == 1:
            return TRIM[2]
        if y % seam == 0:
            return OCHRE[3]
        butt = (x + (y // seam) * 23) % 46 == 0
        return OCHRE[3] if butt else OCHRE[1 if grain(x // 5, y, 5, 11) > .3 else 2]
    if f < c:
        y = down - int(d * b)
        return TRIM[2] if y == 0 else NAVY[2] if y % 3 else NAVY[1]
    y = down - int(d * c)
    if y % 4 == 3:
        return WOOD[4]
    butt = (x + (y // 4) * 17) % 38 == 0
    return WOOD[4] if butt else WOOD[2 if grain(x // 6, y, 3, 17) > .4 else 3]


def deck_plank(x, y):
    """The colour of the bare deck between her bulwark and the walls: planks laid fore and aft, darker than the rooms' floors."""
    row = y // 7
    if y % 7 == 6 or (x + row * 41) % 96 == 0:
        return DECK[3]
    if (x + row * 41) % 96 in (3, 93) and y % 7 == 3:
        return DECK[3]                       # the nails at a plank's end
    shade = grain(row, (x + row * 41) // 96, 31, 17)
    return DECK[0 if y % 7 == 0 else 1 if shade > .45 or grain(x // 9, y, 5, 3) > .8 else 2]


def hull_picture(ship, depth):
    """Paints a ship's hull on a canvas of her box. Returns the picture and the bowsprit's own picture."""
    hull = Hull(ship, depth)
    h, w = ship.h * T, ship.w * T
    art = np.zeros((h, w, 4), np.uint8)
    keel = hull.keel

    # Stacked from the water up: each layer hides what is behind it.
    span = {}
    for down in range(depth, -1, -1):
        for x in range(w):
            up, low = hull.reach(0, x, down), hull.reach(1, x, down)
            if low < 0 or up < 0:
                continue
            top, bottom = int(round(keel - up)) + down, int(round(keel + low)) + down
            if bottom <= top:
                continue
            if down:
                art[max(top, 0):bottom, x] = (*strake(hull, x, down), 255)
            else:
                span[x] = top, bottom
    # Light falls from the north-west: the side darkens as it turns under the bow.
    # The rail and what lies inside it.
    solid = np.zeros((h, w), bool)
    for x, (top, bottom) in span.items():
        solid[top:bottom, x] = True
    inside = solid.copy()
    ring = [solid]
    for _ in range(8):
        p = np.pad(ring[-1], 1)
        ring.append(ring[-1] & p[:-2, 1:-1] & p[2:, 1:-1] & p[1:-1, :-2] & p[1:-1, 2:])
    for y, x in zip(*np.nonzero(solid)):
        if not ring[1][y, x]:
            c = LINE
        elif not ring[3][y, x]:
            c = TRIM[0] if not ring[2][y, x] else TRIM[2]
        elif not ring[4][y, x]:
            c = LINE
        elif not ring[-1][y, x]:
            c = NAVY[0]
        else:
            c = deck_plank(x, y)
        art[y, x] = (*c, 255)
    # Her bulwark throws its shade on the planks beside it.
    for x, (top, bottom) in span.items():
        for y in range(max(top + 6, 0), min(top + 13, bottom - 6)):
            if ring[-1][y, x]:
                art[y, x, :3] = (art[y, x, :3] * (.55 + .06 * (y - top - 6))).astype(np.uint8)
    return hull, art, span, inside


def put(art, x, y, c, a=255):
    if 0 <= y < art.shape[0] and 0 <= x < art.shape[1]:
        art[y, x] = (*c, a)


def box(art, x, y, w, h, fill, edge=LINE):
    for j in range(h):
        for i in range(w):
            put(art, x + i, y + j, edge if i in (0, w - 1) or j in (0, h - 1) else fill)


def line(art, x0, y0, x1, y1, c, sag=0):
    n = int(max(abs(x1 - x0), abs(y1 - y0))) + 1
    for i in range(n + 1):
        f = i / n
        put(art, int(round(x0 + (x1 - x0) * f)), int(round(y0 + (y1 - y0) * f + sag * 4 * f * (1 - f))), c)


def rail_at(hull, x):
    """The canvas row just under her south rail at column x."""
    return int(round(hull.keel + hull.reach(1, x, 0)))


def gun_port(art, x, y, small=False):
    """An open port with its lid raised."""
    w, h = (9, 7) if small else (11, 9)
    x -= w // 2
    box(art, x, y - 3, w, 4, OCHRE[0])
    for i in range(1, w - 1):
        put(art, x + i, y - 2, TRIM[0])
    box(art, x, y, w, h, (18, 14, 20))
    for i in range(1, w - 1):
        put(art, x + i, y + h - 2, (38, 28, 24))


def stern_windows(art, hull, n):
    """The great cabin's quarter lights."""
    big = hull.depth > 34
    w, h = (12, 11) if big else (9, 8)
    wide = n * (w + 2) + 4
    # where her side runs level, clear of the turn of her quarter
    x = next(x for x in range(hull.stern + 6, hull.front) if abs(rail_at(hull, x + 2) - rail_at(hull, x + wide)) < 2)
    top = rail_at(hull, x + 12) + (7 if big else 4)
    box(art, x, top - 2, wide, h + 5, OCHRE[1], TRIM[2])
    for i in range(wide):
        put(art, x + i, top - 2, TRIM[0])
        put(art, x + i, top + h + 2, LINE)
    for i in range(n):
        wx = x + 3 + i * (w + 2)
        box(art, wx, top, w, h, GLASS[1])
        for yy in range(1, h - 1):
            for xx in range(1, w - 1):
                bar = xx == w // 2 or yy == h // 2
                put(art, wx + xx, top + yy, WOOD[3] if bar else GLASS[0] if xx + yy < w - 2 else GLASS[1])


ANCHORS = {
    False: ["....##....",
            "...#oo#...",
            "...#oo#...",
            ".########.",
            ".#oooooo#.",
            ".##.oo###.",
            "....oo#...",
            "....oo#...",
            "#...oo#..#",
            "o#..oo#.#o",
            "oo#ooooooo",
            ".oooooooo.",
            "...####..."],
    True: ["......###......",
           ".....#o.o#.....",
           ".....#o.o#.....",
           "......#o#......",
           "..###########..",
           "..#wwwwwwwww#..",
           "..###########..",
           "......#o#......",
           "......#o#......",
           "......#o#......",
           "......#o#......",
           "#.....#o#.....#",
           "o#....#o#....#o",
           "oo#...#o#...#oo",
           "ooo##.#o#.##ooo",
           "#ooooo#o#ooooo#",
           ".#ooooooooooo#.",
           "..##ooooooo##..",
           "....#######...."]}


def anchor(art, hull):
    """A cathead on either bow, and an anchor hung from the starboard one against her side."""
    big = hull.depth > 34
    x = int(hull.sides[1][1] + hull.sides[1][2] * (.3 if big else .24))
    thick = 6 if big else 4
    south = rail_at(hull, x)
    north = int(round(hull.keel - hull.reach(0, x, 0)))
    for y0, y1 in ((north - 10, north + 7), (south - 7, south + 8)):
        for y in range(y0, y1):
            for i in range(thick):
                put(art, x + i, y, LINE if i in (0, thick - 1) or y in (y0, y1 - 1) else WOOD[0 if i == 1 else 2])
    picture = ANCHORS[big]
    left, top = x + thick // 2 - len(picture[0]) // 2, south + 9
    for j, row in enumerate(picture):
        for i, c in enumerate(row):
            if c != '.':
                put(art, left + i, top + j, {'#': LINE, 'o': IRON[(i + j) % 9 > 5], 'w': WOOD[1]}[c])
    for y in range(south + 3, top + 2):
        put(art, x + thick // 2, y, ROPE)


def rudder(art, hull):
    """Her rudder, hung on the sternpost and seen from above and beside: the head at the rail, the foot in the water."""
    x1 = hull.stern - hull.MARGIN + 1
    keel = int(hull.keel)
    foot = keel + hull.depth
    for y in range(keel + 4, foot + 1):
        k = (y - keel) / hull.depth
        wide = int(7 + 6 * k)
        for x in range(x1 - wide, x1 + 1):
            edge = x in (x1 - wide, x1) or y in (keel + 4, foot)
            iron = (y - keel) % 13 in (5, 6)
            c = LINE if edge else (70, 74, 84) if iron else WOOD[1 if (x1 - x) % 4 else 3]
            put(art, x, y, c)
    # the tiller head
    box(art, x1 - 6, keel - 1, 9, 6, WOOD[0])


def head(art, hull):
    """The beakhead: a grating between two carved rails that meet under the bowsprit, and a gilded figure."""
    keel, tip = hull.keel, hull.tip
    big = hull.depth > 34
    out = 30 if big else 20
    base = int(tip - (26 if big else 18))
    half = 13 if big else 9
    end = tip + out - 8
    for x in range(base, int(end) + 1):
        f = (x - base) / (end - base)
        r = half * (1 - f ** 2.2) + 2
        lift = -int(round(3 * f * f))
        lo, hi = int(round(keel - r)) + lift, int(round(keel + r)) + lift
        if x > tip - 14:
            # the knee of the head under it
            for d in range(1, int((13 if big else 9) * (1 - f)) + 5):
                put(art, x, hi + d, WOOD[3] if d % 4 else WOOD[4])
            put(art, x, hi + int((13 if big else 9) * (1 - f)) + 5, LINE)
        for y in range(lo, hi + 1):
            edge = min(y - lo, hi - y)
            c = LINE if edge == 0 else TRIM[1] if edge == 1 else TRIM[2] if edge == 2 else WOOD[2] if (x - base) % 5 else WOOD[4]
            put(art, x, y, c)
    # the figure: a gilded lion's breast and head, looking forward
    fx, fy = int(end) - 2, int(keel) - 4
    for dy, row in enumerate([".####..", "#OOOO#.", "#OGOOO#", "#OOOOO#", "#OOOO#.", ".#OO#..", "..##..."]):
        for dx, c in enumerate(row):
            if c != '.':
                put(art, fx + dx, fy + dy - 1, {'#': LINE, 'O': TRIM[0], 'G': TRIM[2]}[c])


def bowsprit(ship, hull):
    """Her bowsprit on a canvas of its own: it lies over the hull and the head."""
    h, w = ship.h * T, ship.w * T
    art = np.zeros((h, w, 4), np.uint8)
    big = hull.depth > 34
    heel, end = hull.front - 2, hull.tip + (118 if big else 74)
    thick = 6.2 if big else 4.4
    rise = 22 if big else 14
    keel = hull.keel - 2

    def middle(x):
        return keel - rise * ((x - heel) / (end - heel)) ** 1.1

    cap = heel + (end - heel) * .56
    for x in range(int(heel), int(end) + 1):
        f = (x - heel) / (end - heel)
        r = thick * (1 - .35 * f) if x < cap else thick * .5 * (1 - .45 * (f - .56) / .44)
        lo, hi = middle(x) - r, middle(x) + r
        for y in range(int(round(lo)), int(round(hi)) + 1):
            t = (y - lo) / max(hi - lo, 1)
            edge = y in (int(round(lo)), int(round(hi)))
            c = LINE if edge or x in (int(heel), int(end)) else SPAR[0] if t < .35 else SPAR[1] if t < .62 else SPAR[2] if t < .85 else SPAR[3]
            if not edge and grain(x // 7, y, 7, 5) > .82:
                c = tuple(int(v * .85) for v in c)
            put(art, x, y, c)
    # gammoning and wooldings
    for at in (heel + 12, heel + (end - heel) * .3, cap - 8):
        for x in range(int(at), int(at) + 8):
            r = thick * (1 - .35 * (x - heel) / (end - heel)) + .6
            for y in range(int(round(middle(x) - r)), int(round(middle(x) + r)) + 1):
                put(art, x, y, ROPE if (x - int(at)) % 3 < 2 else (112, 88, 52))
    # the jib, furled along the jib boom
    a, b = cap + 6, end - 10
    for x in range(int(a), int(b)):
        f = (x - a) / (b - a)
        r = (5.4 if big else 3.8) * math.sin(math.pi * min(1, .12 + f * .84)) ** .5
        r += .7 * math.sin(x * .9)
        cy = middle(x) - 2.5
        for y in range(int(round(cy - r)), int(round(cy + r)) + 1):
            t = (y - (cy - r)) / max(2 * r, 1)
            c = CANVAS[0] if t < .4 else CANVAS[1] if t < .75 else CANVAS[2]
            if int(x - a) % 11 in (0, 1):
                c = (150, 116, 70)
            put(art, x, y, c)
        put(art, x, int(round(cy - r)) - 1, (96, 88, 76))
        put(art, x, int(round(cy + r)) + 1, (96, 88, 76))
    # the bobstay to her stem and the guys to her bows
    under = np.zeros_like(art)
    line(under, cap, middle(cap), hull.tip + 3, hull.keel + hull.depth * .55, ROPE, 3)
    line(under, cap, middle(cap), hull.tip - 34, hull.keel + hull.reach(1, int(hull.tip - 34), 0) - 2, ROPE, 2)
    line(under, cap, middle(cap), hull.tip - 34, hull.keel - hull.reach(0, int(hull.tip - 34), 0) + 2, ROPE, 0)
    under[art[..., 3] > 0] = art[art[..., 3] > 0]
    return under


def draw(ship, depth):
    """Everything of one ship: her hull, her bowsprit and the water she throws up while she sails."""
    hull, art, span, inside = hull_picture(ship, depth)
    big = depth > 34
    # Under the turn of the bow her side falls into shade.
    for x in range(int(hull.sides[1][1]), int(hull.tip) + 1):
        f = (x - hull.sides[1][1]) / hull.sides[1][2]
        rail = rail_at(hull, x)
        for y in range(rail + 3, min(rail + depth + 1, art.shape[0])):
            if 0 <= x < art.shape[1] and art[y, x, 3]:
                art[y, x, :3] = (art[y, x, :3] * (1 - .34 * max(0, f) ** 1.3)).astype(np.uint8)
    for x in ship.ports:
        cx = (x - ship.x0 + WEST) * T + T // 2
        gun_port(art, cx, rail_at(hull, cx) + int(depth * .38), not big)
    stern_windows(art, hull, 4 if big else 3)
    rudder(art, hull)
    anchor(art, hull)
    head(art, hull)
    return hull, art, bowsprit(ship, hull)


FRAMES = 8                       # the bow wave and wake while she sails
LACE = 64                        # the foam's pattern comes back after this many pixels along her


def lace():
    """A pattern of drawn-out patches, 0..1 evenly spread, which joins itself on every side."""
    v = np.random.default_rng(1713).random((LACE * 8, LACE))
    for axis, reach in ((1, 2.6), (0, 1.1)):
        at = np.minimum(np.arange(v.shape[axis]), v.shape[axis] - np.arange(v.shape[axis]))
        kernel = np.exp(-(at / reach) ** 2 / 2)
        v = np.real(np.fft.ifft(np.fft.fft(v, axis=axis) * np.fft.fft(kernel / kernel.sum()).reshape((1, -1) if axis else (-1, 1)), axis=axis))
    return v.ravel().argsort().argsort().reshape(v.shape) / v.size


def foam(ship, hull, art, frame):
    """The water she throws up as she sails: a bow wave down either side and her wake."""
    h, w = art.shape[:2]
    out = np.zeros((h, w, 4), np.uint8)
    solid = art[..., 3] > 0
    tip, stern, keel = hull.tip, hull.stern - hull.MARGIN, hull.keel
    shift = frame * LACE // FRAMES
    pattern = lace()

    def drop(x, y, much):
        """Foam at one pixel, much of 1: thin lace when low, white water when high."""
        x, y = int(x), int(y)
        if much <= 0 or not (0 <= x < w and 0 <= y < h) or solid[y, x]:
            return
        n = pattern[y % (LACE * 8), (x + shift + y // 24 * 23) % LACE]
        if n < much:
            c, a = (WHITE, 235) if n < much - .5 else (FOAM, 205) if n < much * .55 else (FOAM, 130)
            if a > out[y, x, 3]:
                out[y, x] = (*c, a)

    for x in range(int(stern), int(tip) + 2):
        rows = np.nonzero(solid[:, min(x, w - 1)])[0]
        if not len(rows):
            continue
        back = tip - x
        # white water along her side, thickest under the bow
        thick = 3 + 9 * math.exp(-back / 80)
        for d in range(1, int(thick) + 2):
            much = (1 - (d - 1) / (thick + 1)) * (.62 + .6 * math.exp(-back / 80))
            drop(x, rows[0] - d, much)
            drop(x, rows[-1] + d, much)
        # the wave that rolls off either bow, with lace on the water behind its crest
        if 12 < back < 380:
            fade = min(1, (back - 12) / 24) * (1 - back / 380)
            off = 4 + back * .1
            for d in range(-9, 4):
                much = 1.5 * fade * (1 - d / 4) if d >= 0 else .9 * fade * (1 + d / 10)
                drop(x, rows[0] - off - d, much)
                drop(x, rows[-1] + off + d, much)
    # her wake
    half = hull.reach(1, int(hull.stern) + 12, 0)
    base = keel + hull.depth * .75
    for x in range(0, int(stern) + 12):
        f = (stern + 12 - x) / (stern + 12)
        for y in range(int(base - half), int(base + half) + 1):
            k = abs(y - base) / half
            edge = max(0, 1 - abs(k - .82 - .1 * f) * 7)
            core = max(0, 1 - k * 2.2)
            drop(x, y, (.95 * edge + .8 * core) * (1 - f) ** .7)
    return out


def outside(cells, w, h, ship):
    """The canvas tiles that are not a ship's deck and reach the open sea: her hatches and ladder wells do not."""
    deck = {ship.cell(x, y) for x, y in cells}
    seen, todo = set(), [(0, 0)]
    while todo:
        i, j = todo.pop()
        if (i, j) in seen or (i, j) in deck or not (0 <= i < w and 0 <= j < h):
            continue
        seen.add((i, j))
        todo += [(i + 1, j), (i - 1, j), (i, j + 1), (i, j - 1)]
    return seen


def tiles(pictures, ship, wanted=None):
    """Cuts pictures (the frames of one) into tiles: {(x, y) from her box's south-west corner: [frame, ...]}."""
    out = {}
    for j in range(ship.h):
        for i in range(ship.w):
            cut = [p[j * T:j * T + T, i * T:i * T + T] for p in pictures]
            if any(c[..., 3].any() for c in cut) and (wanted is None or (i, j) in wanted):
                out[i - WEST, ship.y1 - ship.y0 + NORTH - j] = cut
    return out


def states():
    out = {}
    for name, path in SHIPS.items():
        ship = Ship(path)
        hull, art, spar = draw(ship, DEEP if ship.y1 - ship.y0 > 12 else SHALLOW)
        sea = outside(ship.lower, ship.w, ship.h, ship) | outside(ship.upper, ship.w, ship.h, ship)
        for (x, y), cut in tiles([art], ship, sea).items():
            out[f'{name}_hull_{x}_{y}'] = cut
        for (x, y), cut in tiles([spar], ship).items():
            out[f'{name}_spar_{x}_{y}'] = cut
        if name == 'voyage':
            for (x, y), cut in tiles([foam(ship, hull, art, f) for f in range(FRAMES)], ship, sea).items():
                out[f'{name}_foam_{x}_{y}'] = cut
    return out


def save(art, check, path=SHEET):
    names = sorted(art)
    wide = 40
    total = sum(len(v) for v in art.values())
    sheet = np.zeros((math.ceil(total / wide) * T, wide * T, 4), np.uint8)
    text = ['# BEGIN DMI', 'version = 4.0', f'\twidth = {T}', f'\theight = {T}']
    n = 0
    for name in names:
        frames = art[name]
        text += [f'state = "{name}"', '\tdirs = 1', f'\tframes = {len(frames)}']
        if len(frames) > 1:
            text.append('\tdelay = ' + ','.join(['2'] * len(frames)))
        for f in frames:
            y, x = n // wide * T, n % wide * T
            sheet[y:y + T, x:x + T] = f
            n += 1
    text = '\n'.join(text + ['# END DMI']) + '\n'
    if check:
        if not path.is_file():
            return False
        old = Image.open(path)
        return old.text.get('Description') == text and np.array_equal(np.array(old.convert('RGBA')), sheet)
    info = PngInfo()
    info.add_text('Description', text, zip=True)
    Image.fromarray(sheet).save(path, 'PNG', pnginfo=info, optimize=True)
    print(path.name, len(names), 'states', path.stat().st_size, 'bytes')
    return True


if __name__ == '__main__':
    good = save(states(), '--check' in sys.argv)
    if '--check' in sys.argv:
        print('voyage hulls are up to date' if good else 'voyage_hulls.dmi is stale')
    sys.exit(0 if good else 1)
