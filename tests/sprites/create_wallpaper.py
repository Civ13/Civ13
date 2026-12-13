"""Hand-placed sprites for wall coverings in icons/obj/wallpaper.dmi: twelve
seamless wallpaper patterns, three glazed wall tile patterns, the peeling
overlays with their cut-out masks, and the wallpaper roll and loose tile
items. Everything is grayscale so the game can tint it with a pigment colour.
Every pixel is placed by this script from fixed shapes and stamps with a
seeded random source (Pillow only); no external or generated artwork.

The pattern and tile states fill the whole 32x32 tile and repeat seamlessly;
the game masks them to the wall's own alpha. `wallpaper_peel*` draw only the
curled paper and its shadow, and `wallpaper_gone*` are the matching alpha
masks (white where paper remains).

Run with Pillow to reproduce the sheet. `--out <dmi>` writes elsewhere,
`--check` verifies the sheet matches and `--preview <png>` writes an
enlarged, labelled review sheet (tiled 3x3, tinted and masked to a wall).
Released under Civ13 AGPL-3.0.
"""
import argparse
import math
import random
import sys
from pathlib import Path
from PIL import Image, ImageDraw, PngImagePlugin


def find_root():
    here = Path(__file__).resolve()
    for p in here.parents:
        if (p / 'civ13.dme').exists():
            return p
    return here.parents[2] if len(here.parents) > 2 else here.parent


ROOT = find_root()
SHEET = ROOT / 'icons/obj/wallpaper.dmi'
WALLS = ROOT / 'icons/obj/earth_building.dmi'

GROUND = 214    # paper ground
DARK = 104      # strongest motif tone
MID = 138       # main motif tone
SOFT = 166      # lightest motif tone
OUT = 62        # item outline


def clamp(v):
    return max(0, min(255, int(round(v))))


class Paper:
    """A 32x32 grayscale tile that wraps on both axes."""

    def __init__(self, ground=GROUND):
        self.v = [[ground] * 32 for _ in range(32)]

    def put(self, x, y, v):
        self.v[int(y) % 32][int(x) % 32] = v

    def get(self, x, y):
        return self.v[int(y) % 32][int(x) % 32]

    def stamp(self, art, x0, y0, tones, flip=False):
        for j, row in enumerate(art):
            if flip:
                row = row[::-1]
            for i, ch in enumerate(row):
                if ch in tones:
                    self.put(x0 + i, y0 + j, tones[ch])

    def line(self, x0, y0, x1, y1, v):
        n = int(max(abs(x1 - x0), abs(y1 - y0)))
        for k in range(n + 1):
            t = k / n if n else 0
            self.put(round(x0 + (x1 - x0) * t), round(y0 + (y1 - y0) * t), v)

    def region(self, test, fill=None, edge=None):
        """Fill the wrapped pixels where test(x, y) holds; edge tones the rim."""
        inside = [[bool(test(x, y)) for x in range(32)] for y in range(32)]
        for y in range(32):
            for x in range(32):
                if not inside[y][x]:
                    continue
                rim = not all(inside[(y + dy) % 32][(x + dx) % 32]
                              for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)))
                if rim and edge is not None:
                    self.put(x, y, edge)
                elif fill is not None:
                    self.put(x, y, fill)

    def finish(self, seed, grain=3, wear=4, shade=3):
        """Paper grain, uneven print and a faint top light; returns an image."""
        rng = random.Random(seed)
        im = Image.new('RGBA', (32, 32))
        fibre = [[0] * 32 for _ in range(32)]
        for _ in range(26):
            x, y, n, d = rng.randrange(32), rng.randrange(32), rng.randint(2, 4), rng.choice((-3, -2, 2))
            for i in range(n):
                fibre[y][(x + i) % 32] = d
        for y in range(32):
            for x in range(32):
                v = self.v[y][x]
                d = rng.randint(-grain, grain) if v >= GROUND - 12 else rng.randint(-wear, wear)
                v += d + fibre[y][x] + shade - (2 * shade) * y / 31.0
                g = clamp(v)
                im.putpixel((x, y), (g, g, g, 255))
        return im


def wrapd(a, b):
    """Shortest wrapped distance between two coordinates on the 32px torus."""
    d = (a - b) % 32
    return d - 32 if d > 16 else d


# --------------------------------------------------------------- patterns

def painted_cloth():
    """Stencilled diamonds with dots, a little uneven like hand painting."""
    p = Paper()
    for cx, cy in ((8, 8), (24, 8), (8, 24), (24, 24)):
        for dy in range(-5, 6):
            for dx in range(-5, 6):
                m = abs(dx) + abs(dy)
                if m == 5:
                    p.put(cx + dx, cy + dy, DARK)
                elif m in (2, 3):
                    p.put(cx + dx, cy + dy, MID)
                elif m == 0:
                    p.put(cx, cy, DARK)
    for cx, cy in ((0, 0), (16, 0), (0, 16), (16, 16)):
        for dx, dy in ((0, 0), (1, 0), (0, 1), (-1, 0), (0, -1)):
            p.put(cx + dx, cy + dy, DARK if (dx, dy) == (0, 0) else MID)
    for cx, cy in ((0, 8), (16, 8), (8, 0), (8, 16), (0, 24), (16, 24), (24, 0), (24, 16)):
        p.put(cx, cy, MID)
    return p.finish(11, wear=9)


FLEUR = [
    '.....#.....',
    '....###....',
    '....#+#....',
    '...##+##...',
    '.##.#+#.##.',
    '#++##+##++#',
    '#+.##+##.+#',
    '##..#+#..##',
    '.#..###..#.',
    '.#########.',
    '....#+#....',
    '..##.#.##..',
    '.....#.....',
]


def fleur():
    """Lilies on a half-drop repeat with small dots between."""
    p = Paper()
    tones = {'#': DARK, '+': SOFT}
    p.stamp(FLEUR, 3, 2, tones)
    p.stamp(FLEUR, 19, 18, tones)
    for cx, cy in ((24, 8), (8, 24)):
        for dx, dy in ((0, 0), (1, 0), (-1, 0), (0, 1), (0, -1)):
            p.put(cx + dx, cy + dy, MID)
        p.put(cx, cy, GROUND)
    for cx, cy in ((0, 0), (16, 0), (0, 16), (16, 16)):
        p.put(cx, cy, MID)
    return p.finish(12)


def damask():
    """A mirrored ogee medallion with a second small motif at the corners."""
    p = Paper()

    def a(x, y):
        return abs(x - 15.5), abs(y - 15.5)

    def ogee(ax, ay, w, h):
        return ay < h and ax < w * 0.5 * (1 + math.cos(math.pi * ay / h))

    p.region(lambda x, y: ogee(*a(x, y), 11.5, 14.5), fill=SOFT + 22, edge=DARK)
    p.region(lambda x, y: ogee(*a(x, y), 7.0, 10.5), fill=MID, edge=DARK)
    for y in range(32):
        for x in range(32):
            ax, ay = a(x, y)
            # eye of the medallion and its four petals
            if ax + ay < 2.5:
                p.put(x, y, GROUND)
            elif ax + ay < 4.5 and ogee(ax, ay, 7.0, 10.5):
                p.put(x, y, DARK)
            elif ax < 1 and 5 < ay < 8:
                p.put(x, y, GROUND)
            # scrolls in the band between the two ogees
            elif 6.2 < math.hypot(ax - 6.5, ay - 3.5) * 2.4 < 9 and ax > 5 and not ogee(ax, ay, 7.0, 10.5) \
                    and ogee(ax, ay, 9.5, 13):
                p.put(x, y, DARK)
            # corner flower shared with the neighbouring tiles
            bx, by = 15.5 - ax, 15.5 - ay
            if bx + by < 2.5:
                p.put(x, y, DARK)
            elif 4.5 <= bx + by < 5.5 and not ogee(ax, ay, 11.5, 14.5):
                p.put(x, y, MID)
            # bud at the middle of each side
            if bx + ay < 2.5 or (by < 1.6 and ax < 1 and False):
                p.put(x, y, MID)
    return p.finish(13)


COTTAGE = [
    '.......##....',
    '..+....##....',
    '...#########.',
    '..###########',
    '.############',
    '..#.......#..',
    '..#.##.++.#..',
    '..#.##.++.#..',
    '..#.##....#..',
]
OAK = [
    '..+##..',
    '.#####.',
    '###+###',
    '#######',
    '.##+##.',
    '..###..',
    '...#...',
    '...#...',
    '...#...',
]
POPLAR = [
    '.#.',
    '.#.',
    '###',
    '###',
    '###',
    '###',
    '###',
    '.#.',
    '.#.',
]
SHEEP = [
    '.###.#',
    '#####.',
    '.#.#..',
]


def toile():
    """Two sparse engraved vignettes: a cottage under an oak, and a meadow."""
    p = Paper()
    t = {'#': MID - 14, '+': SOFT}
    p.stamp(OAK, 1, 2, t)
    p.stamp(COTTAGE, 7, 2, t)
    for x in range(0, 22):
        if x % 5 != 4:
            p.put(x, 11, MID)
    for x in (3, 4, 12, 13, 14, 19):
        p.put(x, 13, SOFT)
    # birds
    p.put(24, 3, MID); p.put(25, 4, MID); p.put(26, 3, MID)
    p.put(28, 6, MID); p.put(29, 7, MID); p.put(30, 6, MID)
    # meadow, half a tile down and across
    p.stamp(POPLAR, 17, 17, t)
    p.stamp(POPLAR, 21, 19, t)
    p.stamp(SHEEP, 26, 24, t)
    p.stamp(SHEEP, 9, 25, t, flip=True)
    for x in range(14, 34):
        if x % 6 != 3:
            p.put(x, 27, MID)
    for x in (6, 7, 8, 9, 10, 11, 12):
        p.put(x, 28, MID if x % 3 else SOFT)
    for x in (18, 19, 27, 28, 29):
        p.put(x, 29, SOFT)
    # fence beside the meadow
    for x in range(1, 7):
        p.put(x, 21, MID)
        if x % 2:
            p.put(x, 20, MID); p.put(x, 22, MID)
    return p.finish(14)


PLUM = [
    '..##...',
    '.#++#.#',
    '.#++##+',
    '##+o+++',
    '#++#+##',
    '#++#+#.',
    '.##.#..',
]
PLUM_SMALL = [
    '.#.#.',
    '#+#+#',
    '.#o#.',
    '#+#+#',
    '.#.#.',
]


def chinoiserie():
    """A bough climbing across the tile with plum blossom, buds and leaves."""
    p = Paper()
    main = [(-3, 29), (3, 26), (9, 25), (14, 20), (20, 18), (24, 12), (27, 4), (29, -3)]
    for (x0, y0), (x1, y1) in zip(main, main[1:]):
        p.line(x0, y0, x1, y1, DARK)
        p.line(x0, y0 + 1, x1, y1 + 1, MID + 8)
    for tw in ([(14, 20), (11, 15), (9, 13)], [(20, 18), (24, 21), (27, 22)],
               [(24, 12), (19, 9), (17, 6)], [(9, 25), (12, 28), (14, 31)]):
        for (x0, y0), (x1, y1) in zip(tw, tw[1:]):
            p.line(x0, y0, x1, y1, MID - 8)
    # slim paired leaves
    for x, y, dx, dy in ((4, 23, 1, -1), (16, 21, 1, 1), (22, 14, -1, -1), (26, 9, 1, 1), (12, 17, 1, -1),
                         (21, 21, 1, -1), (29, 1, -1, 1), (0, 29, 1, 1), (20, 7, 1, -1), (11, 29, -1, 1)):
        for k in range(3):
            p.put(x + k * dx, y + k * dy, MID if k < 2 else SOFT)
        p.put(x + dx, y, SOFT)
    t = {'#': DARK + 8, '+': SOFT - 4, 'o': GROUND}
    p.stamp(PLUM, 4, 8, t)
    p.stamp(PLUM, 26, 19, t, flip=True)
    p.stamp(PLUM, 12, 0, t, flip=True)
    p.stamp(PLUM_SMALL, 15, 28, t)
    p.stamp(PLUM_SMALL, 28, 9, t)
    p.stamp(PLUM_SMALL, 1, 17, t)
    # buds
    for x, y in ((18, 14), (7, 20), (23, 27), (30, 27), (2, 4), (22, 3)):
        p.put(x, y, DARK); p.put(x + 1, y, MID); p.put(x, y - 1, MID); p.put(x + 1, y - 1, SOFT)
    return p.finish(15)


def regency_stripe():
    """Broad stripes with paired pinstripes between."""
    p = Paper()
    for y in range(32):
        for x in range(32):
            k = x % 16
            if k in (0, 6):
                p.put(x, y, DARK + 6)
            elif 1 <= k <= 5:
                p.put(x, y, SOFT - 14)
            elif k in (9, 13):
                p.put(x, y, MID)
            elif k == 11:
                p.put(x, y, SOFT + 22)
    return p.finish(16, wear=3)


ROSE = [
    '..####.',
    '.#++++#',
    '#+###+#',
    '#+#+#+#',
    '#+#++##',
    '#++###.',
    '.####..',
]
ROSEBUD = [
    '.###.',
    '#++##',
    '#+#+#',
    '##++#',
    '.###.',
]
LEAF = [
    '..###',
    '.#+##',
    '#+#+#',
    '##+#.',
    '###..',
]


def victorian_floral():
    """Dense cabbage roses and rosebuds bedded in leaves."""
    p = Paper()
    t = {'#': DARK - 12, '+': SOFT + 12}
    lt = {'#': MID - 4, '+': SOFT + 4}
    for x, y, flip in ((9, -1, 0), (-3, 9, 0), (9, 9, 1), (25, 15, 0), (13, 25, 0), (25, 25, 1),
                       (25, 0, 0), (15, 8, 0), (9, 16, 0), (-1, 24, 0), (26, 7, 1), (15, 2, 1),
                       (10, 21, 1), (-1, 15, 1)):
        p.stamp(LEAF, x, y, lt, flip=bool(flip))
    p.stamp(ROSE, 2, 2, t)
    p.stamp(ROSE, 18, 18, t)
    p.stamp(ROSEBUD, 20, 4, t)
    p.stamp(ROSEBUD, 4, 20, t)
    for x, y in ((30, 12), (14, 15), (20, 12), (6, 28), (23, 28), (1, 30), (18, 30), (30, 21)):
        p.put(x, y, DARK); p.put(x + 1, y, MID); p.put(x, y + 1, MID)
    return p.finish(17)


def trellis():
    """A diagonal garden lattice with tiny leaves at alternate crossings."""
    p = Paper()
    for y in range(32):
        for x in range(32):
            a, b = (x + y) % 16, (x - y) % 16
            if a == 0 or b == 0:
                p.put(x, y, MID)
            elif a == 1 or b == 15:
                p.put(x, y, SOFT + 22)
    for cx, cy in ((0, 0), (16, 16), (8, 8), (24, 24), (24, 8), (8, 24), (16, 0), (0, 16)):
        p.put(cx, cy, DARK)
    for cx, cy in ((8, 0), (24, 16)):
        # a sprig in the open diamond
        p.put(cx, cy + 1, DARK); p.put(cx, cy, MID); p.put(cx, cy - 1, MID)
        for s in (-1, 1):
            p.put(cx + s, cy - 1, DARK); p.put(cx + 2 * s, cy - 2, DARK); p.put(cx + 2 * s, cy - 1, MID)
            p.put(cx + s, cy + 1, MID)
    for cx, cy in ((24, 0), (8, 16)):
        p.put(cx, cy, DARK)
        for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            p.put(cx + dx, cy + dy, MID)
    return p.finish(18)


def bezier(p0, p1, p2, n=40):
    out = []
    for k in range(n + 1):
        t = k / n
        out.append(((1 - t) ** 2 * p0[0] + 2 * t * (1 - t) * p1[0] + t * t * p2[0],
                    (1 - t) ** 2 * p0[1] + 2 * t * (1 - t) * p1[1] + t * t * p2[1], t))
    return out


def big_leaf(p, p0, p1, p2, width, fill, vein=True):
    """A broad leaf along a curved midrib, with rim, midrib and side veins."""
    rib = bezier(p0, p1, p2)
    hit = {}
    for y in range(32):
        for x in range(32):
            best = None
            for bx, by, t in rib:
                d = math.hypot(wrapd(x, bx), wrapd(y, by))
                if best is None or d < best[0]:
                    best = (d, t)
            d, t = best
            w = width * (math.sin(math.pi * min(1, t * 1.08)) ** 0.75) + 0.35
            if 0 < t < 1 and d <= w:
                hit[(x, y)] = (d, t, w)
    for (x, y), (d, t, w) in hit.items():
        rim = any(((x + dx) % 32, (y + dy) % 32) not in hit for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)))
        if rim:
            v = DARK
        elif d < 0.6 and vein:
            v = DARK + 12
        elif vein and int(t * 12) % 3 == 0 and d > 1.2:
            v = fill - 20
        else:
            v = fill
        p.put(x, y, v)


def leafy():
    """Large overlapping leaves on a winding stem, with berries."""
    p = Paper()
    stem = [(-3, 30), (4, 24), (9, 22), (14, 15), (20, 12), (24, 5), (29, -2)]
    for (x0, y0), (x1, y1) in zip(stem, stem[1:]):
        p.line(x0, y0, x1, y1, DARK)
        p.line(x0, y0 + 1, x1, y1 + 1, MID)
    big_leaf(p, (9, 22), (4, 12), (12, 3), 3.6, SOFT + 4)
    big_leaf(p, (14, 15), (24, 22), (25, 33), 3.8, SOFT - 12)
    big_leaf(p, (24, 5), (31, 8), (38, 17), 3.4, SOFT + 4)
    big_leaf(p, (20, 12), (17, 5), (20, -3), 2.6, SOFT - 12)
    big_leaf(p, (4, 24), (8, 30), (16, 31), 2.4, SOFT + 4, vein=False)
    for cx, cy in ((29, 24), (31, 27), (28, 28), (15, 23), (1, 4)):
        for dx, dy in ((0, 0), (1, 0), (0, 1), (1, 1)):
            p.put(cx + dx, cy + dy, DARK)
        p.put(cx, cy, SOFT)
    return p.finish(19)


def art_deco():
    """Sunburst fans on a half-drop repeat with stepped lines under each."""
    p = Paper()
    R = 11.5
    for cx, cy in ((15.5, 14), (-0.5, 30), (31.5, 30)):
        for y in range(int(cy - R) - 1, int(cy) + 1):
            for x in range(int(cx - R) - 1, int(cx + R) + 2):
                dx, dy = x - cx, cy - y
                r = math.hypot(dx, dy)
                if dy < 0 or r > R:
                    continue
                wedge = int(math.atan2(dy, dx) / (math.pi / 7.0001))
                if r > R - 1.2:
                    p.put(x, y, DARK)
                elif r < 3.6:
                    p.put(x, y, DARK if r > 2.4 else MID)
                elif r < 4.8:
                    pass
                elif wedge % 2 == 0:
                    p.put(x, y, MID if r < R - 2.4 else GROUND)
                elif 7.6 < r < 8.8:
                    p.put(x, y, SOFT)
        base = int(cy) + 1
        for x in range(int(cx - R), int(cx + R) + 2):
            p.put(x, base, DARK)
        for k, half in enumerate((8, 5, 2)):
            for x in range(-half, half + 2):
                p.put(int(cx - 0.5) + x, base + 2 + 2 * k, MID if k else DARK)
    return p.finish(20, wear=3)


def geometric():
    """Bold rounded squares and rings on a 16px chequer."""
    p = Paper()
    for cx, cy, kind in ((7.5, 7.5, 0), (23.5, 23.5, 0), (23.5, 7.5, 1), (7.5, 23.5, 1)):
        for y in range(int(cy - 7), int(cy + 8)):
            for x in range(int(cx - 7), int(cx + 8)):
                dx, dy = abs(x - cx), abs(y - cy)
                r = math.hypot(dx, dy)
                if kind == 0:
                    corner = dx > 4.6 and dy > 4.6 and math.hypot(dx - 4.5, dy - 4.5) > 2.2
                    if max(dx, dy) < 7 and not corner:
                        if r < 1.6:
                            p.put(x, y, DARK)
                        elif r < 4.3:
                            p.put(x, y, GROUND)
                        else:
                            p.put(x, y, DARK + 14)
                else:
                    if 4.4 < r < 6.9:
                        p.put(x, y, SOFT - 10)
                    elif max(dx, dy) < 2:
                        p.put(x, y, DARK + 14)
    return p.finish(21, wear=3)


def vinyl():
    """A faint embossed weave with a low dot every four pixels."""
    p = Paper(GROUND + 2)
    for y in range(32):
        for x in range(32):
            if x % 4 == 1 and y % 4 == 1:
                p.put(x, y, GROUND + 16)
            elif x % 4 == 2 and y % 4 == 2:
                p.put(x, y, GROUND - 30)
            elif (x % 4 == 2 and y % 4 == 1) or (x % 4 == 1 and y % 4 == 2):
                p.put(x, y, GROUND - 12)
            elif (x + y) % 8 == 7 and x % 4 == 3:
                p.put(x, y, GROUND - 7)
    return p.finish(22, grain=2, wear=2)


# ------------------------------------------------------------ glazed tiles

def glazed(w, h, bond, seed, bevel=True, gloss=True):
    """Ceramic tiles w by h (the last column and row are grout)."""
    rng = random.Random(seed)
    im = Image.new('RGBA', (32, 32))
    face = {}
    for y in range(32):
        row = y // h
        off = (bond if row % 2 else 0)
        for x in range(32):
            col = ((x + off) % 32) // w
            lx, ly = (x + off) % w, y % h
            key = (row, col)
            if key not in face:
                face[key] = 208 + rng.randint(-7, 7)
            f = face[key]
            if lx == w - 1 or ly == h - 1:
                v = 118 + rng.randint(-5, 5)
            elif bevel and (ly == 0 or lx == 0):
                v = f + 26 if not (ly == 0 and lx == w - 2) and not (lx == 0 and ly == h - 2) else f + 6
            elif bevel and (ly == h - 2 or lx == w - 2):
                v = f - 38
            else:
                v = f - (ly * 10) // h
                if gloss:
                    # a slanted window reflection near the upper left
                    if w >= 8 and ly in (2, 3) and lx in ((2, 3) if ly == 2 else (2,)):
                        v = 250
                    elif w >= 16 and ly == 2 and lx in (5, 6):
                        v = 240
                    elif w < 8 and lx == 0 and ly == 0:
                        v = 244
                    elif w < 8 and (lx == w - 2 or ly == h - 2):
                        v = f - 30
            g = clamp(v)
            im.putpixel((x, y), (g, g, g, 255))
    return im


# ---------------------------------------------------------- peeling stages

class Peel:
    """Curled paper (underside tones), its shadow and the torn-away area."""

    def __init__(self):
        self.gone = set()
        self.flap = {}
        self.shadow = {}

    def tear(self, x, y):
        if 0 <= x < 32 and 0 <= y < 32:
            self.gone.add((x, y))

    def curl(self, x, y, v):
        if 0 <= x < 32 and 0 <= y < 32:
            self.flap[(x, y)] = v

    def shade(self, dx=-1, dy=2, alpha=84):
        for (x, y) in list(self.flap):
            for k, a in ((1, alpha), (2, alpha // 2)):
                q = (x + dx * (1 if k == 1 else 1), y + dy // 2 * k)
                if q not in self.flap and q not in self.gone and 0 <= q[0] < 32 and 0 <= q[1] < 32:
                    self.shadow[q] = max(self.shadow.get(q, 0), a)

    def overlay(self):
        im = Image.new('RGBA', (32, 32))
        for (x, y), a in self.shadow.items():
            im.putpixel((x, y), (0, 0, 0, a))
        for (x, y), v in self.flap.items():
            g = clamp(v)
            im.putpixel((x, y), (g, g, g, 255))
        return im

    def mask(self):
        im = Image.new('RGBA', (32, 32), (255, 255, 255, 255))
        for (x, y) in self.gone:
            im.putpixel((x, y), (0, 0, 0, 0))
        return im


def hanging_strip(pl, rng, x0, x1, top, tear_to, hang_to):
    """A strip torn from `top` down to `tear_to` that droops to `hang_to`."""
    for y in range(top, tear_to + 1):
        l = x0 + (rng.choice((0, 0, 1)) if y % 3 else 0)
        r = x1 - (rng.choice((0, 0, 1)) if y % 4 == 1 else 0)
        for x in range(l, r + 1):
            pl.tear(x, y)
    n = hang_to - tear_to + 3
    for k in range(n):
        y = tear_to - 2 + k
        t = k / (n - 1.0)
        sag = 1 if 0.25 < t < 0.8 else 0
        l, r = x0 + sag, x1 - (1 if t > 0.6 else 0) + sag
        for x in range(l, r + 1):
            v = 170 - 46 * t
            if k == 0:
                v = 190            # the fold catches the light
            elif x == l or x == r:
                v = 100
            elif x == l + 1:
                v += 12
            pl.curl(x, y, v)
    # the rolled end
    y = hang_to + 1
    for x in range(x0 + 1, x1 + 1):
        pl.curl(x, y, 176 if x < x1 else 110)
        pl.curl(x, y + 1, 96)


def peel(stage):
    rng = random.Random(40 + stage)
    pl = Peel()
    if stage == 1:
        # the top right corner has let go and folded down over the wall
        for y in range(0, 12):
            for x in range(20, 32):
                if x - y >= 21:
                    pl.tear(x, y)
        tip = (22.0, 10.0)
        a, b = (21.0, 0.0), (31.0, 10.0)

        def side(p, q, r):
            return (q[0] - p[0]) * (r[1] - p[1]) - (q[1] - p[1]) * (r[0] - p[0])

        for y in range(0, 13):
            for x in range(18, 32):
                c = (x, y)
                d1, d2, d3 = side(a, b, c), side(b, tip, c), side(tip, a, c)
                if (d1 >= 0 and d2 >= 0 and d3 >= 0) or (d1 <= 0 and d2 <= 0 and d3 <= 0):
                    fold = abs(x - y - 21) / 1.414     # distance from the fold
                    v = 178 - 9 * fold
                    if x - y in (20, 21):
                        v = 196
                    pl.curl(x, y, v)
        rim = [q for q in pl.flap if any((q[0] + dx, q[1] + dy) not in pl.flap and (q[0] + dx, q[1] + dy) not in pl.gone
                                         for dx, dy in ((-1, 0), (0, 1)))]
        for q in rim:
            pl.curl(q[0], q[1], 98)
        # a narrow strip torn out lower down, rolled at its foot
        for y in range(15, 25):
            l = 4 + (1 if y in (15, 19, 20) else 0)
            r = 6 - (1 if y in (16, 22) else 0) + (1 if y in (18,) else 0)
            for x in range(l, r + 1):
                pl.tear(x, y)
        for x in range(3, 8):
            pl.curl(x, 23, 182 if 3 < x < 7 else 120)
            pl.curl(x, 24, 150 if 3 < x < 7 else 104)
            pl.curl(x, 25, 100)
    else:
        hanging_strip(pl, rng, 4, 9, 0, 13, 22)
        hanging_strip(pl, rng, 18, 23, 0, 7, 14)
        # a bare patch where a piece came away altogether
        for y in range(20, 30):
            for x in range(19, 31):
                dx, dy = (x - 24.5) / 5.2, (y - 24.5) / 4.2
                if dx * dx + dy * dy + rng.uniform(-0.12, 0.12) < 1:
                    pl.tear(x, y)
        low = {}
        for (x, y) in pl.gone:
            if y >= 20 and x >= 19:
                low[x] = max(low.get(x, 0), y)
        for x, y in low.items():
            if 21 <= x <= 28:
                pl.curl(x, y, 168)
                pl.curl(x, y + 1, 104)
    pl.shade()
    return pl


# -------------------------------------------------------------------- items

class Item:
    def __init__(self):
        self.px = {}

    def put(self, x, y, v):
        if 0 <= x < 32 and 0 <= y < 32:
            self.px[(int(x), int(y))] = v

    def outline(self, v=OUT):
        for (x, y) in list(self.px):
            for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                q = (x + dx, y + dy)
                if q not in self.px and 0 <= q[0] < 32 and 0 <= q[1] < 32:
                    self.px[q] = ('o', v)
        for q, v2 in list(self.px.items()):
            if isinstance(v2, tuple):
                self.px[q] = v2[1]

    def image(self):
        im = Image.new('RGBA', (32, 32))
        for (x, y), v in self.px.items():
            g = clamp(v)
            im.putpixel((x, y), (g, g, g, 255))
        return im


def wallpaper_roll():
    """A roll lying at a slight angle, end spiral showing, a tail unrolled."""
    f = Item()
    rng = random.Random(51)

    def tilt(x):
        return int(round((16 - x) * 0.22))

    # the unrolled tail with the printed face up
    for x in range(4, 21):
        for k in range(0, 6):
            y = 20 + k + tilt(x)
            xx = x - k // 2
            v = 222 - 4 * k
            if (xx + 2 * k) % 5 == 0 and k in (1, 3):
                v = 140
            if k == 5:
                v = 176
            f.put(xx, y, v)
    # the roll body
    for x in range(5, 25):
        for k in range(0, 10):
            y = 10 + k + tilt(x)
            v = (236, 244, 232, 220, 208, 196, 182, 166, 148, 132)[k]
            if (x + (k // 3) * 3) % 6 == 0 and k % 3 == 1:
                v -= 62       # the pattern, wrapped round the roll
            elif (x + (k // 3) * 3) % 6 in (1, 5) and k % 3 == 1:
                v -= 26
            f.put(x, y, v + rng.randint(-2, 2))
    # the near end: paper edges wound in a spiral
    cx, cy = 25.0, 14.5 + tilt(25)
    for y in range(int(cy - 6), int(cy + 7)):
        for x in range(int(cx - 3), int(cx + 4)):
            ex, ey = (x - cx) / 2.9, (y - cy) / 5.2
            r = math.hypot(ex, ey)
            if r <= 1:
                v = 226 if r > 0.78 else (150 if r > 0.5 else (214 if r > 0.24 else 96))
                f.put(x, y, v)
    f.outline()
    return f.image()


def wall_tiles():
    """Four loose glazed tiles in an untidy stack."""
    f = Item()
    slabs = [(6, 21, 0), (8, 17, 1), (5, 13, 0), (8, 9, 1)]
    for i, (x0, y0, lean) in enumerate(slabs):
        cells = {}
        for k in range(6):
            sx = x0 + (5 - k) * 0.8
            for x in range(int(round(sx)), int(round(sx)) + 15):
                v = 226 - 3 * k
                if k == 0:
                    v = 240
                elif k in (1, 2) and int(round(sx)) + 2 <= x <= int(round(sx)) + 3 + (2 - k):
                    v = 254        # gloss
                elif k == 4 and x >= int(round(sx)) + 11:
                    v = 200
                cells[(x, y0 + k)] = v
        for x in range(x0, x0 + 15):
            cells[(x, y0 + 6)] = 168 if x < x0 + 13 else 150
            cells[(x, y0 + 7)] = 132
        # outline each slab so the stack reads as separate tiles
        for (x, y), v in cells.items():
            f.put(x, y, v)
        for (x, y) in cells:
            for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                if (x + dx, y + dy) not in cells:
                    f.put(x + dx, y + dy, OUT)
    return f.image()


# -------------------------------------------------------------------- sheet

PATTERNS = ['wallpaper_painted_cloth', 'wallpaper_fleur', 'wallpaper_damask', 'wallpaper_toile',
            'wallpaper_chinoiserie', 'wallpaper_regency_stripe', 'wallpaper_victorian_floral',
            'wallpaper_trellis', 'wallpaper_leafy', 'wallpaper_art_deco', 'wallpaper_geometric',
            'wallpaper_vinyl']
TILES = ['tiles_square', 'tiles_metro', 'tiles_small']


def states():
    p1, p2 = peel(1), peel(2)
    return [
        ('wallpaper_painted_cloth', painted_cloth()),
        ('wallpaper_fleur', fleur()),
        ('wallpaper_damask', damask()),
        ('wallpaper_toile', toile()),
        ('wallpaper_chinoiserie', chinoiserie()),
        ('wallpaper_regency_stripe', regency_stripe()),
        ('wallpaper_victorian_floral', victorian_floral()),
        ('wallpaper_trellis', trellis()),
        ('wallpaper_leafy', leafy()),
        ('wallpaper_art_deco', art_deco()),
        ('wallpaper_geometric', geometric()),
        ('wallpaper_vinyl', vinyl()),
        ('wallpaper_peel1', p1.overlay()),
        ('wallpaper_peel2', p2.overlay()),
        ('wallpaper_gone1', p1.mask()),
        ('wallpaper_gone2', p2.mask()),
        ('tiles_square', glazed(8, 8, 0, 31)),
        ('tiles_metro', glazed(16, 8, 8, 32)),
        ('tiles_small', glazed(4, 4, 0, 33, bevel=False)),
        ('wallpaper_roll', wallpaper_roll()),
        ('wall_tiles', wall_tiles()),
    ]


def build():
    sts = states()
    cols = int(len(sts) ** 0.5 + 0.999)
    rows = (len(sts) + cols - 1) // cols
    im = Image.new('RGBA', (cols * 32, rows * 32))
    text = '# BEGIN DMI\nversion = 4.0\n\twidth = 32\n\theight = 32\n'
    for i, (name, fr) in enumerate(sts):
        im.paste(fr, ((i % cols) * 32, (i // cols) * 32))
        text += 'state = "%s"\n\tdirs = 1\n\tframes = 1\n' % name
    text += '# END DMI\n'
    return im, text


def write_dmi(sheet):
    im, text = build()
    meta = PngImagePlugin.PngInfo()
    meta.add_text('Description', text, zip=True)
    Path(sheet).parent.mkdir(parents=True, exist_ok=True)
    im.save(sheet, 'PNG', pnginfo=meta, optimize=True)


def check(sheet):
    im, text = build()
    old = Image.open(sheet)
    return old.info.get('Description') == text and old.convert('RGBA').tobytes() == im.tobytes()


# ------------------------------------------------------------------ preview

TINTS = [('#8a2a2a', (0x8a, 0x2a, 0x2a)), ('#7d9a7a', (0x7d, 0x9a, 0x7a))]
BG = (46, 46, 48, 255)


def multiply(im, rgb):
    """BYOND `color` tint: each channel multiplied by the colour."""
    out = im.copy()
    px = out.load()
    for y in range(out.height):
        for x in range(out.width):
            r, g, b, a = px[x, y]
            px[x, y] = (r * rgb[0] // 255, g * rgb[1] // 255, b * rgb[2] // 255, a)
    return out


def cut(im, mask):
    """BYOND alpha mask filter: keep the image only where the mask is solid."""
    out = im.copy()
    px, mp = out.load(), mask.load()
    for y in range(out.height):
        for x in range(out.width):
            r, g, b, a = px[x, y]
            px[x, y] = (r, g, b, a * mp[x, y][3] // 255)
    return out


def tiled(im, n=3):
    out = Image.new('RGBA', (32 * n, 32 * n))
    for j in range(n):
        for i in range(n):
            out.paste(im, (i * 32, j * 32))
    return out


def big(im, scale):
    return im.resize((im.width * scale, im.height * scale), Image.NEAREST)


def wall_state(sheet, name):
    """One 32x32 state cut from another DMI by its metadata order."""
    im = Image.open(sheet)
    names = [l.split('"')[1] for l in im.info.get('Description', '').splitlines() if l.startswith('state = ')]
    i = names.index(name)
    cols = im.width // 32
    return im.convert('RGBA').crop(((i % cols) * 32, (i // cols) * 32, (i % cols) * 32 + 32, (i // cols) * 32 + 32))


def preview(path, walls=WALLS):
    sts = states()
    by = dict(sts)
    pad, label = 10, 14
    # block 1: every state enlarged
    s1, cols1 = 4, 11
    cw, ch = 32 * s1 + pad, 32 * s1 + pad + label
    rows1 = (len(sts) + cols1 - 1) // cols1
    h1 = label + rows1 * ch
    # block 2: each seamless state tiled 3x3, plain and in two tints
    s2 = 2
    seam = PATTERNS + TILES
    gw, gh = 3 * (96 * s2 + 6) + pad, 96 * s2 + pad + label
    cols2 = 3
    rows2 = (len(seam) + cols2 - 1) // cols2
    h2 = label + rows2 * gh
    # block 3: masked to real wall shapes, with the peeling stages
    s3 = 4
    h3 = label + 2 * (32 * s3 + pad + label)
    width = pad + max(cols1 * cw, cols2 * gw)
    out = Image.new('RGBA', (width, pad + h1 + pad + h2 + pad + h3 + pad), BG)
    draw = ImageDraw.Draw(out)
    white = (235, 235, 235, 255)

    y0 = pad
    draw.text((pad, y0), 'wallpaper.dmi - every state x4 (grey ground shows transparency)', fill=white)
    y0 += label
    for i, (name, im) in enumerate(sts):
        x, y = pad + (i % cols1) * cw, y0 + (i // cols1) * ch
        tile = Image.new('RGBA', (32 * s1, 32 * s1), (96, 110, 128, 255))
        tile.alpha_composite(big(im, s1))
        out.paste(tile, (x, y))
        draw.text((x, y + 32 * s1 + 1), name.replace('wallpaper_', 'wp_'), fill=white)

    y0 = pad + h1 + pad
    draw.text((pad, y0), 'seamless check: 3x3 tiled x2 - as drawn, tinted %s, tinted %s (multiply)'
              % (TINTS[0][0], TINTS[1][0]), fill=white)
    y0 += label
    for i, name in enumerate(seam):
        x, y = pad + (i % cols2) * gw, y0 + (i // cols2) * gh
        t = tiled(by[name])
        for k, im in enumerate([t, multiply(t, TINTS[0][1]), multiply(t, TINTS[1][1])]):
            out.paste(big(im, s2), (x + k * (96 * s2 + 6), y))
        draw.text((x, y + 96 * s2 + 1), name, fill=white)

    y0 = pad + h1 + pad + h2 + pad
    draw.text((pad, y0), 'masked to the wall alpha (earth_building.dmi) x4: bare wall, papered, peel1 + gone1, peel2 + gone2',
              fill=white)
    y0 += label
    demos = [('cob_wall', 'wallpaper_damask', TINTS[0][1]), ('cob_wall', 'wallpaper_leafy', TINTS[1][1]),
             ('cob_doorway', 'wallpaper_painted_cloth', TINTS[0][1]), ('cob_doorway', 'tiles_metro', TINTS[1][1])]
    if not Path(walls).exists():
        draw.text((pad, y0), 'wall sheet not found: %s' % walls, fill=white)
        demos = []
    for d, (wall, pat, rgb) in enumerate(demos):
        base = wall_state(walls, wall)
        paper = cut(multiply(by[pat], rgb), base)
        shots = [('bare ' + wall, None, None), (pat.replace('wallpaper_', 'wp_'), paper, None)]
        if not pat.startswith('tiles_'):
            for n in ('1', '2'):
                torn = cut(paper, by['wallpaper_gone' + n])
                shots.append(('peel' + n, torn, cut(multiply(by['wallpaper_peel' + n], rgb), base)))
        for k, (text, layer, over) in enumerate(shots):
            scene = Image.new('RGBA', (32, 32), (70, 92, 60, 255))
            scene.alpha_composite(base)
            if layer is not None:
                scene.alpha_composite(layer)
            if over is not None:
                scene.alpha_composite(over)
            col = (d % 2) * 4 + k
            x, y = pad + col * (32 * s3 + pad), y0 + (d // 2) * (32 * s3 + pad + label)
            out.paste(big(scene, s3), (x, y))
            draw.text((x, y + 32 * s3 + 1), text, fill=white)
    # the items tinted, as they would sit in a hand
    x = pad + 8 * (32 * s3 + pad) + pad
    for k, name in enumerate(('wallpaper_roll', 'wall_tiles')):
        for j, (_, rgb) in enumerate(TINTS):
            tile = Image.new('RGBA', (32, 32), (128, 128, 128, 255))
            tile.alpha_composite(multiply(by[name], rgb))
            out.paste(big(tile, s3), (x + j * (32 * s3 + pad), y0 + k * (32 * s3 + pad + label)))
        draw.text((x, y0 + k * (32 * s3 + pad + label) + 32 * s3 + 1), name + ' tinted', fill=white)
    Path(path).parent.mkdir(parents=True, exist_ok=True)
    out.save(path)


if __name__ == '__main__':
    ap = argparse.ArgumentParser(description=__doc__.split('\n\n')[0])
    ap.add_argument('--out', default=str(SHEET), help='sheet to write or check (default icons/obj/wallpaper.dmi)')
    ap.add_argument('--check', action='store_true', help='verify the sheet instead of writing it')
    ap.add_argument('--preview', metavar='PNG', help='also write an enlarged review sheet')
    ap.add_argument('--walls', default=str(WALLS), help='wall sheet used for the masked preview')
    args = ap.parse_args()
    if args.check:
        if not check(args.out):
            sys.exit('stale sheet: ' + args.out)
        print('wallpaper sheet matches')
    else:
        write_dmi(args.out)
    if args.preview:
        preview(args.preview, args.walls)
