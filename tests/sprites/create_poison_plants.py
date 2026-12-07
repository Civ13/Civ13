"""Original hand-placed 32px art for the wild poison plants and their picked parts.

Every pixel comes from the fixed palette and the stamps and coordinates in this
file; there is no external, traced or generated artwork. Released under Civ13's
AGPL-3.0 licence. Run with Pillow from the repository root:

    python3 tests/sprites/create_poison_plants.py [--check] [--preview sheet.png]

It owns icons/farming/poison_plants.dmi (77 states, one direction, one frame):

- hemlock, aconite, nightshade, foxglove, death_cap, strychnos: the wild patch,
  drawn loose and unoutlined in the muted greens of the wild herbs in
  icons/farming/humanity_wild_herbs.dmi.
- hemlock_sprig, aconite_sprig, nightshade_sprig, foxglove_sprig,
  death_cap_sprig, strychnos_sprig: the picked part a player holds, small and
  centred like the herb sprigs in icons/obj/food/food.dmi.

- <plant>-grow1 .. <plant>-grow6, <plant>-harvest, <plant>-dead: the farmed
  crop on a field tile, framed like the crops in icons/farming/plants.dmi (one
  tile, ground row at y=23, transparent background), built from the same
  stamps and palette as the wild patch.
- <plant>seeds: the loose seeds of the seed stack, scattered like the seeds in
  icons/farming/seeds.dmi (death_capseeds is a spore print).
- castor, castor_sprig, castor-grow1 .. castor-dead, castorseeds: the castor
  oil plant, added later and so appended after the six plants above (the
  sheet positions of the older states never move). castor_sprig is a handful
  of the mottled beans.

--check verifies the committed sheet against this script, --preview writes a
4x review sheet of the actual sprite pixels (not a gameplay screenshot).
To change the look, edit this script and rerun it; do not hand-edit the DMI.
"""
import math
import sys
from pathlib import Path
from PIL import Image, ImageDraw, PngImagePlugin

ROOT = Path(__file__).resolve().parents[2]
DMI = ROOT / 'icons/farming/poison_plants.dmi'
S = 32

PAL = {
    # muted herb greens, creams and browns from icons/farming/humanity_wild_herbs.dmi
    '1': '#25321e', '2': '#344723', '3': '#435c2c', '4': '#567035', '5': '#6f8244',
    'S': '#8b985e', 'W': '#a8ad79',
    '6': '#f0e5bc', '7': '#d7c99d', '8': '#c6b178', '9': '#ad965f',
    'u': '#3d3425', 'U': '#625138',
    # hemlock: pale hollow stem and its purple blotches
    'h': '#7f9257', 'H': '#9aa76c', 'z': '#6e3a5e',
    # aconite: violet-blue hoods, near-black tuber
    'i': '#2c2659', 'I': '#4a4088', 'j': '#6f64b0', 'J': '#9d94cf', 'w': '#241c14',
    # nightshade: dull purple bells, black berries, purplish twig
    'n': '#55384f', 'N': '#7d5474', 'm': '#a17a94', 'k': '#141218', 'K': '#2d2a38',
    'x': '#a3a1bd', 'q': '#4b3b33',
    # foxglove: pink-purple bells, pale spotted throat
    'f': '#8a3d74', 'F': '#b65c9a', 'p': '#d68dbb', 'P': '#f1cfe0', 'o': '#5a264c',
    # death cap: greenish cap, white gills and stem, leaf litter
    'c': '#8b9660', 'C': '#aeb77e', 'D': '#cbd09f', 'E': '#e3e5c4',
    'g': '#f1eddb', 'G': '#d0cab0', 'y': '#a49e84',
    'l': '#4b3a25', 'L': '#6f5635', 'M': '#8f7142',
    # strychnos: woody vine, glossy leaves, orange fruit, red-brown bark
    'b': '#3a2716', 'B': '#5d4026', 'd': '#85603a',
    't': '#25402a', 'T': '#386036', 'v': '#557f48', 'V': '#88a86c',
    'r': '#a45716', 'R': '#d78226', 'Y': '#f1b04f',
    'e': '#572818', 'a': '#84422a', 'A': '#a65e3b', 'O': '#c98b60',
    # castor: red-purple stems, bronze young leaves, red spiny capsules
    'Q': '#5c1f33', 'X': '#8f3247', '0': '#5a3a2c',
    's': '#a3282e', 'Z': '#d9574a',
}

PATCHES = ['hemlock', 'aconite', 'nightshade', 'foxglove', 'death_cap', 'strychnos']
STATES = PATCHES + [name + '_sprig' for name in PATCHES]
CROP_STAGES = ['grow1', 'grow2', 'grow3', 'grow4', 'grow5', 'grow6', 'harvest', 'dead']
CROP_STATES = [s for name in PATCHES
               for s in ['%s-%s' % (name, st) for st in CROP_STAGES] + [name + 'seeds']]
# plants added after the first six: their states are appended, plant by plant,
# so the older states keep their sheet positions
LATER = ['castor']
LATER_STATES = [s for name in LATER
                for s in [name, name + '_sprig'] + ['%s-%s' % (name, st) for st in CROP_STAGES]
                + [name + 'seeds']]
PLANTS = PATCHES + LATER
BASE = 23  # ground row used by the crops in icons/farming/plants.dmi

# withered crops: every living colour becomes one of the palette's browns
DEAD = {
    '1': 'L', '2': 'M', '3': 'M', '4': '9', '5': '9', 'S': '8', 'W': '8',
    '6': '8', '7': '9', '8': 'M',
    'h': '9', 'H': '8', 'z': 'L',
    'i': 'l', 'I': 'L', 'j': 'U', 'J': '9',
    'n': 'L', 'N': 'M', 'm': '9', 'k': 'w', 'K': 'u', 'x': 'U', 'q': 'M',
    'f': 'L', 'F': 'A', 'p': '9', 'P': '8', 'o': 'l',
    'c': 'U', 'C': 'M', 'D': '9', 'E': '8', 'g': '8', 'G': '9', 'y': 'L',
    'B': 'd', 't': 'L', 'T': 'M', 'v': '9', 'V': '8',
    'r': 'e', 'R': 'a', 'Y': 'A',
    'Q': 'L', 'X': 'M', '0': 'L', 's': 'a', 'Z': 'A',
}


def rgba(c):
    c = PAL[c]
    return (int(c[1:3], 16), int(c[3:5], 16), int(c[5:7], 16), 255)


class Canvas:
    def __init__(self, remap=None):
        self.im = Image.new('RGBA', (S, S))
        self.p = self.im.load()
        self.remap = remap or {}

    def px(self, x, y, c):
        c = self.remap.get(c, c)
        if 0 <= x < S and 0 <= y < S and c != '.':
            self.p[x, y] = rgba(c)

    def pts(self, c, *pts):
        for x, y in pts:
            self.px(x, y, c)

    def line(self, c, x0, y0, x1, y1):
        dx, dy = abs(x1 - x0), -abs(y1 - y0)
        sx, sy = (1 if x0 < x1 else -1), (1 if y0 < y1 else -1)
        err = dx + dy
        out = []
        while True:
            self.px(x0, y0, c)
            out.append((x0, y0))
            if x0 == x1 and y0 == y1:
                return out
            e2 = 2 * err
            if e2 >= dy:
                err += dy
                x0 += sx
            if e2 <= dx:
                err += dx
                y0 += sy

    def stamp(self, x, y, rows, flip=False):
        for j, row in enumerate(rows):
            if flip:
                row = row[::-1]
            for i, ch in enumerate(row):
                self.px(x + i, y + j, ch)

    def cstamp(self, cx, cy, rows, **kw):
        self.stamp(cx - len(rows[0]) // 2, cy - len(rows) // 2, rows, **kw)


def undergrowth(c, dark, mid, base):
    c.pts('2', *dark)
    c.pts('3', *mid)
    c.pts('1', *base)


# ------------------------------------------------------------------ hemlock
# Conium maculatum: tall pale hollow stems blotched purple, lacy fern-like
# leaves and flat compound umbels held on visible rays.
UMBEL_BIG = [
    '.66.676.676.66.',
    '676767767767676',
    '7.87.878.78.7.8',
    '.4..4..4..4..4.',
    '..4..4.4.4..4..',
    '....4.444.4....',
    '......444......',
]
UMBEL = [
    '.66.676.66.',
    '67677767676',
    '8.87.8.78.8',
    '.4.4.4.4.4.',
    '...44444...',
]
UMBEL_SMALL = [
    '.6.67.6.',
    '67676767',
    '8.8.78.8',
    '.4.44.4.',
    '...44...',
]


def frond(c, x0, y0, x1, y1, reach, cols='345'):
    """A lacy divided leaf: a midrib with pinnae that shorten toward the tip."""
    path = c.line(cols[0], x0, y0, x1, y1)
    steep = abs(y1 - y0) > abs(x1 - x0)
    n = len(path) - 1
    for k, (x, y) in enumerate(path):
        if k == 0 or k % 2:
            continue
        length = max(1, round(reach * (1 - k / (n + 1))))
        for j in range(1, length + 1):
            col = cols[2] if j == length and length > 1 else cols[1]
            for sign in (-1, 1):
                # pinnae sweep toward the tip as they leave the midrib
                lean = (j // 2) * (1 if (y1 < y0 if steep else x1 > x0) else -1)
                if steep:
                    c.px(x + sign * j, y - lean if y1 < y0 else y + abs(lean), col)
                else:
                    c.px(x + lean, y + sign * j, col)
    c.px(x1, y1, cols[2])


def hemlock_stem(c, xb, yb, xt, yt):
    path = c.line('h', xb, yb, xt, yt)
    for k, (x, y) in enumerate(path):
        if k < 2:
            c.px(x, y, '4')
        elif k % 4 in (1, 2) and k < len(path) - 4:
            c.px(x, y, 'z')  # the purple blotches
        elif k % 4 == 3:
            c.px(x, y, 'H')
    return path


def hemlock():
    c = Canvas()
    undergrowth(c,
                [(8, 29), (12, 30), (19, 29), (23, 30), (5, 30), (26, 29), (14, 27), (21, 27)],
                [(9, 30), (13, 28), (18, 30), (22, 28), (6, 28), (25, 27), (16, 29)],
                [(9, 31), (13, 31), (18, 31), (22, 31), (6, 31), (26, 31)])
    # leaves behind the stems
    frond(c, 9, 25, 2, 21, 3)
    frond(c, 22, 25, 29, 21, 3)
    frond(c, 9, 19, 4, 14, 2)
    frond(c, 23, 20, 28, 16, 2)
    frond(c, 15, 24, 19, 18, 2)
    frond(c, 13, 28, 6, 27, 2)
    frond(c, 19, 28, 26, 27, 2)
    hemlock_stem(c, 10, 31, 8, 13)
    hemlock_stem(c, 21, 31, 24, 14)
    hemlock_stem(c, 16, 31, 16, 9)
    c.stamp(3, 9, UMBEL)
    c.stamp(19, 10, UMBEL)
    c.stamp(9, 3, UMBEL_BIG)
    return c.im


def hemlock_sprig():
    c = Canvas()
    frond(c, 16, 20, 22, 15, 2)
    frond(c, 16, 23, 11, 19, 2)
    path = c.line('h', 16, 27, 16, 12)
    c.pts('z', (16, 25), (16, 24), (16, 21), (16, 17), (16, 16))
    c.pts('H', (16, 22), (16, 18), (16, 14))
    c.pts('4', (16, 27))
    c.stamp(11, 7, UMBEL)
    return c.im


# ------------------------------------------------------------------ aconite
# Aconitum: an upright spike of hooded violet-blue flowers over dark, deeply
# cut palmate leaves.
HOOD = ['.Jj', 'jII', 'Ii.']          # helmet, opening down and outward
HOOD_SMALL = ['jI', 'Ii']
PALM = [
    '2..3..2',
    '.2.3.2.',
    '1.232.1',
    '.12321.',
    '..121..',
]
PALM_LIT = [
    '3..4..3',
    '.3.4.3.',
    '2.343.2',
    '.23432.',
    '..232..',
]


def aconite_spike(c, xb, yb, xt, yt, flowers):
    path = c.line('2', xb, yb, xt, yt)
    top = path[-1]
    c.px(top[0], top[1], 'I')
    c.px(top[0], top[1] - 1, 'j')
    for n in range(flowers):
        k = len(path) - 3 - n * 2
        if k < 1:
            break
        x, y = path[k]
        left = n % 2 == 0
        if n == 0:
            c.stamp(x - 2 if left else x + 1, y - 1, HOOD_SMALL, flip=left)
        else:
            c.stamp(x - 3 if left else x + 1, y - 1, HOOD, flip=left)
        # an opposite bud keeps the spike dense
        c.px(x + (1 if left else -1), y, 'I')
        c.px(x + (1 if left else -1), y + 1, 'i')


def aconite():
    c = Canvas()
    undergrowth(c,
                [(7, 30), (11, 29), (20, 30), (24, 29), (15, 30), (5, 29), (27, 30)],
                [(9, 29), (13, 30), (18, 29), (22, 30)],
                [(8, 31), (12, 31), (16, 31), (20, 31), (24, 31), (5, 31), (27, 31)])
    aconite_spike(c, 9, 31, 7, 9, 5)
    aconite_spike(c, 23, 31, 25, 10, 5)
    for x, y, lit in ((3, 22, 0), (22, 22, 0), (12, 18, 0), (6, 26, 1), (19, 26, 1),
                      (25, 25, 0), (0, 26, 0), (12, 24, 1), (15, 21, 0)):
        c.stamp(x, y, PALM_LIT if lit else PALM)
    c.line('1', 16, 31, 16, 26)
    aconite_spike(c, 16, 25, 16, 4, 7)
    c.pts('1', (9, 31), (23, 31), (9, 30), (23, 30))
    return c.im


def aconite_sprig():
    c = Canvas()
    c.stamp(9, 6, [
        '.2...3...2....',
        '..2..3..2.....',
        '1..2.3.2..1...',
        '.1.23432.1....',
        '..1234321..3.3',
        '....232...3.3.',
        '.....2..23432.',
        '.....2.2.232..',
        '.....22.......',
        '.....2........',
        '....uUu.......',
        '...uUUuw......',
        '...uUuuw.ww...',
        '...wUuuwwUuw..',
        '.U..uuuw.uuw..',
        '..u.wuuw.wuw..',
        '....wuw..ww.U.',
        '..U..uw...w...',
        '.....w.u......',
        '....w.........',
    ])
    return c.im


# --------------------------------------------------------------- nightshade
# Atropa belladonna: a bushy plant of dull oval leaves on purplish stems, with
# drooping dull purple bells and shiny black berries sitting on green calyces.
OVAL = ['.345.', '345S4', '23453', '.223.']
OVAL_BIG = ['..345.', '.345S4', '345543', '234432', '.223..']
OVAL_DARK = ['.234.', '23432', '.122.']
BELL = ['.4.', 'NNn', 'NNn', 'm.N']
BERRY = ['4K4', 'kxK', 'kkk']


def nightshade():
    c = Canvas()
    undergrowth(c,
                [(9, 30), (13, 29), (19, 30), (23, 29), (6, 30), (26, 30)],
                [(11, 30), (15, 29), (21, 29), (17, 30)],
                [(10, 31), (14, 31), (18, 31), (22, 31), (7, 31), (25, 31)])
    c.line('q', 16, 31, 16, 24)
    for tx, ty in ((4, 20), (8, 12), (15, 8), (23, 11), (28, 19)):
        c.line('q', 16, 25, tx, ty)
    for x, y, kind, flip in (
            (5, 22, OVAL_DARK, 0), (22, 24, OVAL_DARK, 1), (12, 25, OVAL_DARK, 0),
            (1, 18, OVAL, 0), (26, 17, OVAL, 1), (6, 14, OVAL_BIG, 0), (20, 13, OVAL_BIG, 1),
            (12, 6, OVAL, 0), (5, 9, OVAL, 0), (22, 8, OVAL, 1), (15, 10, OVAL_BIG, 1),
            (9, 18, OVAL_BIG, 0), (17, 18, OVAL_BIG, 1), (24, 21, OVAL, 1), (3, 24, OVAL, 0),
            (14, 14, OVAL, 0), (17, 25, OVAL, 1), (8, 27, OVAL_DARK, 0), (20, 28, OVAL_DARK, 1)):
        c.stamp(x, y, kind, flip=bool(flip))
    c.stamp(11, 10, BELL)
    c.stamp(24, 13, BELL, flip=True)
    c.stamp(4, 18, BELL)
    c.stamp(14, 15, BERRY)
    c.stamp(21, 18, BERRY, flip=True)
    c.stamp(7, 21, BERRY)
    c.stamp(18, 22, BERRY)
    c.stamp(18, 6, BERRY, flip=True)
    return c.im


def nightshade_sprig():
    c = Canvas()
    c.line('q', 12, 26, 15, 18)
    c.line('q', 15, 18, 19, 9)
    c.line('q', 15, 19, 11, 14)
    c.line('q', 17, 14, 21, 14)
    c.stamp(16, 5, OVAL_BIG, flip=True)
    c.stamp(8, 10, OVAL_BIG)
    c.line('4', 16, 17, 19, 19)
    c.line('4', 14, 21, 11, 22)
    c.stamp(20, 14, BERRY, flip=True)
    c.stamp(18, 19, BERRY)
    c.stamp(9, 22, BERRY, flip=True)
    c.px(12, 27, 'u')
    return c.im


# ----------------------------------------------------------------- foxglove
# Digitalis purpurea: a tall one-sided spike of drooping pink-purple bells
# with pale spotted throats above a low rosette of soft leaves.
FOX_BELL = ['FF.', 'pFf', 'PoF', '.Pp']      # hangs down and to the right
FOX_BELL_SMALL = ['Ff', 'pF', 'Po']
ROSETTE_LEAF = ['..455S..', '.45S554.', '3454543.', '.3443...']
ROSETTE_LEAF_UP = ['.5S.', '45S4', '4554', '3454', '.34.']


def foxglove_spike(c, xb, yb, xt, yt, bells, side=1):
    path = c.line('3', xb, yb, xt, yt)
    tx, ty = path[-1]
    c.px(tx, ty, '5')
    c.px(tx, ty - 1, 'S')
    k = len(path) - 2
    n = 0
    while k > 0 and n < bells:
        x, y = path[k]
        right = (n % 3 != 2) if side > 0 else (n % 3 == 2)
        if n < 2:
            # tight buds at the tip
            c.px(x + (1 if right else -1), y, 'F' if n else '5')
            c.px(x + (1 if right else -1), y + 1, 'f' if n else '4')
            k -= 2
        elif n < 4:
            c.stamp(x + 1 if right else x - 2, y, FOX_BELL_SMALL, flip=not right)
            k -= 2
        else:
            c.stamp(x + 1 if right else x - 3, y, FOX_BELL, flip=not right)
            k -= 3 if right else 2
        n += 1


def foxglove():
    c = Canvas()
    undergrowth(c,
                [(8, 30), (12, 29), (20, 29), (24, 30), (16, 30)],
                [(10, 30), (14, 30), (18, 30), (22, 29)],
                [(9, 31), (13, 31), (17, 31), (21, 31), (25, 31), (6, 31)])
    c.stamp(5, 22, ROSETTE_LEAF)
    c.stamp(19, 22, ROSETTE_LEAF, flip=True)
    foxglove_spike(c, 21, 28, 23, 9, 7, side=1)
    foxglove_spike(c, 14, 29, 13, 2, 10, side=-1)
    c.stamp(2, 26, ROSETTE_LEAF)
    c.stamp(22, 26, ROSETTE_LEAF, flip=True)
    c.stamp(9, 25, ROSETTE_LEAF_UP)
    c.stamp(18, 25, ROSETTE_LEAF_UP, flip=True)
    c.stamp(13, 27, ['.5S.', '4554', '3453', '.33.'])
    return c.im


def foxglove_sprig():
    c = Canvas()
    foxglove_spike(c, 16, 27, 16, 6, 8, side=1)
    c.pts('2', (16, 27), (16, 26))
    c.stamp(12, 22, ['.45.', '3454', '.343'])
    return c.im


# ---------------------------------------------------------------- death cap
# Amanita phalloides: pale greenish caps, white gills, a skirt ring and a
# sack-like cup at the base, among fallen leaves.
CAP_BIG = [
    '....DEEDD....',
    '..DDEEDCCCC..',
    '.DDEDCCCCCCc.',
    'DDDCCCCcCCCcc',
    'cCCCCcCCCCccy',
    '.yggGgGgGgGy.',
    '.....gGy.....',
    '....gggGy....',
    '.....gGy.....',
    '.....gGy.....',
    '.....gGy.....',
    '....EgGGy....',
    '....yEGGy....',
]
CAP_MID = [
    '..DEEDCC..',
    '.DEDCCCCc.',
    'DDCCCcCCcc',
    '.ygGgGgGy.',
    '....gG....',
    '...ggGy...',
    '....gG....',
    '....gG....',
    '...EgGy...',
    '...yEGy...',
]
CAP_BUTTON = [
    '.DED.',
    'DECCc',
    'DCCcc',
    'EgGGy',
    'yEGGy',
    '.yGy.',
]
LITTER = ['.LMl..', 'LMMLl.', '.lLMLl', '...ll.']
LITTER_SMALL = ['.ML.', 'lLMl', '.ll.']


def death_cap():
    c = Canvas()
    for x, y, kind, flip in ((2, 27, LITTER, 0), (9, 28, LITTER, 1), (17, 28, LITTER, 0),
                             (24, 27, LITTER, 1), (6, 25, LITTER_SMALL, 0), (21, 25, LITTER_SMALL, 1),
                             (13, 26, LITTER_SMALL, 0), (27, 24, LITTER_SMALL, 0), (1, 24, LITTER_SMALL, 1)):
        c.stamp(x, y, kind, flip=bool(flip))
    c.pts('u', (5, 31), (11, 31), (16, 31), (22, 31), (27, 31), (8, 30), (19, 30), (25, 30))
    c.pts('3', (3, 23), (4, 22), (28, 22), (29, 23), (15, 24), (16, 23))  # grass poking through
    c.pts('4', (3, 22), (29, 22), (16, 22))
    c.stamp(18, 19, CAP_MID)
    c.stamp(5, 16, CAP_BIG)
    c.stamp(1, 24, CAP_BUTTON)
    c.pts('L', (8, 29), (13, 29), (21, 29), (25, 29))
    c.pts('l', (9, 30), (12, 30), (22, 30))
    return c.im


def death_cap_sprig():
    c = Canvas()
    c.stamp(10, 9, CAP_BIG)
    c.pts('y', (15, 22), (16, 22), (17, 22))  # the torn base of the cup
    return c.im


# ---------------------------------------------------------------- strychnos
# Strychnos: a low tangle of woody climbing stems with glossy three-veined
# oval leaves in pairs and round orange fruit.
VINE_LEAF = ['.TvV.', 'TvVvT', 'tTvTt', '.tT..']
VINE_LEAF_SMALL = ['.vV.', 'TvVT', '.tT.']
FRUIT = ['.RY.', 'RYYR', 'RRRr', '.rr.']


def vine(c, pts, thick=True):
    out = []
    for (x0, y0), (x1, y1) in zip(pts, pts[1:]):
        seg = c.line('B', x0, y0, x1, y1)
        out += seg
    for k, (x, y) in enumerate(out):
        if thick:
            c.px(x, y + 1, 'b')
        if k % 5 == 2:
            c.px(x, y, 'd')
    return out


def strychnos():
    c = Canvas()
    undergrowth(c,
                [(4, 30), (10, 30), (15, 29), (21, 30), (27, 30)],
                [(7, 30), (13, 30), (18, 30), (24, 29)],
                [(5, 31), (9, 31), (14, 31), (19, 31), (23, 31), (28, 31)])
    back = vine(c, [(27, 30), (24, 24), (19, 21), (14, 23), (9, 18), (4, 20), (2, 17)], thick=False)
    for x, y, kind, flip in ((0, 18, VINE_LEAF_SMALL, 0), (5, 14, VINE_LEAF, 0), (10, 19, VINE_LEAF_SMALL, 1),
                             (15, 17, VINE_LEAF, 1), (22, 19, VINE_LEAF_SMALL, 0), (24, 25, VINE_LEAF_SMALL, 1)):
        c.stamp(x, y, kind, flip=bool(flip))
    front = vine(c, [(5, 31), (7, 26), (12, 28), (16, 24), (21, 27), (25, 21), (29, 22), (30, 18)])
    for x, y, kind, flip in ((2, 23, VINE_LEAF, 0), (8, 22, VINE_LEAF_SMALL, 1), (10, 28, VINE_LEAF_SMALL, 0),
                             (16, 26, VINE_LEAF, 1), (19, 22, VINE_LEAF_SMALL, 0), (25, 16, VINE_LEAF, 0),
                             (26, 23, VINE_LEAF, 1), (12, 13, VINE_LEAF_SMALL, 1)):
        c.stamp(x, y, kind, flip=bool(flip))
    # a climbing shoot and its curled tendrils
    c.line('B', 9, 18, 12, 15)
    c.pts('B', (22, 15), (23, 14), (24, 14), (30, 17), (29, 16), (2, 16), (3, 15))
    c.stamp(12, 19, FRUIT)
    c.stamp(21, 23, FRUIT)
    c.stamp(5, 26, FRUIT)
    return c.im


def strychnos_sprig():
    c = Canvas()
    c.stamp(9, 8, [
        '.........eaa..',
        '........eaAAae',
        '.......eaAaOe.',
        '......eAAaOe..',
        '.....eaAeOO...',
        '....eaAaOe....',
        '....eAAOOe....',
        '...eaAaOe.....',
        '..eaAAOe......',
        '..eAeaOe......',
        '.eaAAOe.......',
        '.eaAOOe.......',
        'eaAaOe........',
        'eAAOe.........',
        '.eOe..........',
    ])
    c.stamp(8, 7, ['..TvV.', '.TvVvT', 'TvVvTt', 'tTvTt.', '.tTt..'])
    c.pts('B', (13, 11), (14, 12))  # the leaf stalk still on the bark
    return c.im


# ==================================================================== crops
# The farmed plants. Each crop(stage) draws one field-tile state with its foot
# on row BASE; stage is grow1..grow6, harvest or dead.
def sprout(c, x=16):
    c.pts('4', (x, BASE), (x, BASE - 1))
    c.pts('5', (x - 1, BASE - 2), (x + 1, BASE - 2))


UMBEL_BUD = ['.5.S.5.', '5S5S5S5', '.4.4.4.', '..444..']
UMBEL_BARE = ['8.8.8.8.8', '.8.8.8.8.', '..88888..']  # the dry rays after seeding


def hemlock_crop(stage):
    c = Canvas(DEAD if stage == 'dead' else None)
    if stage == 'grow1':
        sprout(c)
    elif stage == 'grow2':
        frond(c, 16, 23, 13, 20, 1)
        frond(c, 16, 23, 19, 20, 1)
        c.pts('4', (16, 22), (16, 21))
    elif stage == 'grow3':
        frond(c, 16, 23, 11, 19, 2)
        frond(c, 16, 23, 21, 19, 2)
        frond(c, 16, 23, 16, 17, 2)
    elif stage == 'grow4':
        frond(c, 15, 23, 9, 19, 2)
        frond(c, 17, 23, 23, 19, 2)
        frond(c, 16, 20, 11, 16, 2)
        frond(c, 16, 19, 21, 15, 2)
        hemlock_stem(c, 16, 23, 16, 13)
        c.pts('5', (16, 12), (15, 12), (17, 12))
    elif stage == 'grow5':
        frond(c, 13, 22, 7, 19, 2)
        frond(c, 19, 22, 25, 19, 2)
        frond(c, 13, 18, 8, 14, 2)
        frond(c, 19, 18, 24, 15, 2)
        hemlock_stem(c, 13, 23, 11, 14)
        hemlock_stem(c, 19, 23, 21, 15)
        hemlock_stem(c, 16, 23, 16, 11)
        c.stamp(13, 8, UMBEL_BUD)
        c.pts('5', (10, 13), (11, 13), (12, 13), (20, 14), (21, 14), (22, 14))
    elif stage == 'grow6':
        frond(c, 12, 22, 6, 19, 2)
        frond(c, 20, 22, 26, 19, 2)
        frond(c, 12, 17, 7, 14, 2)
        frond(c, 21, 18, 26, 15, 2)
        frond(c, 16, 20, 19, 16, 2)
        hemlock_stem(c, 12, 23, 10, 12)
        hemlock_stem(c, 20, 23, 22, 13)
        hemlock_stem(c, 16, 23, 16, 9)
        c.stamp(7, 9, UMBEL_BUD)
        c.stamp(19, 10, UMBEL_BUD)
        c.stamp(12, 5, UMBEL_SMALL)
    elif stage == 'harvest':
        frond(c, 12, 22, 5, 20, 2)
        frond(c, 20, 22, 27, 20, 2)
        frond(c, 11, 17, 6, 14, 2)
        frond(c, 22, 18, 27, 15, 2)
        frond(c, 16, 20, 19, 15, 2)
        hemlock_stem(c, 12, 23, 9, 11)
        hemlock_stem(c, 20, 23, 23, 12)
        hemlock_stem(c, 16, 23, 16, 8)
        c.stamp(4, 7, UMBEL)
        c.stamp(18, 8, UMBEL)
        c.stamp(9, 2, UMBEL_BIG)
    else:
        # brittle stems leaning apart, bare ray skeletons, a collapsed leaf
        hemlock_stem(c, 15, 23, 11, 11)
        hemlock_stem(c, 17, 23, 22, 14)
        c.line('h', 11, 11, 8, 12)
        c.stamp(4, 12, UMBEL_BARE[::-1])
        c.stamp(18, 11, UMBEL_BARE)
        frond(c, 14, 22, 8, 20, 1)
        frond(c, 18, 22, 25, 21, 1)
        c.pts('z', (13, 17), (19, 18))
    return c.im


def aconite_crop(stage):
    c = Canvas(DEAD if stage == 'dead' else None)
    if stage == 'grow1':
        sprout(c)
    elif stage == 'grow2':
        c.stamp(14, 20, ['2.3.2', '.232.', '..2..', '..2..'])
    elif stage == 'grow3':
        c.stamp(13, 18, PALM_LIT)
        c.pts('2', (16, 23))
    elif stage == 'grow4':
        c.stamp(9, 19, PALM)
        c.stamp(17, 19, PALM)
        c.stamp(13, 16, PALM_LIT)
        c.line('2', 16, 23, 16, 21)
    elif stage == 'grow5':
        c.line('2', 16, 23, 16, 12)
        c.pts('I', (16, 11), (15, 13))
        c.pts('j', (16, 10), (17, 12))
        c.pts('3', (15, 15), (17, 16))
        c.stamp(8, 19, PALM)
        c.stamp(18, 19, PALM)
        c.stamp(10, 15, PALM)
        c.stamp(16, 16, PALM_LIT)
        c.stamp(13, 19, PALM_LIT)
    elif stage == 'grow6':
        aconite_spike(c, 10, 23, 9, 13, 1)
        aconite_spike(c, 22, 23, 23, 14, 1)
        c.stamp(5, 18, PALM)
        c.stamp(20, 18, PALM)
        c.stamp(9, 15, PALM)
        c.stamp(17, 15, PALM)
        aconite_spike(c, 16, 23, 16, 7, 3)
        c.stamp(9, 19, PALM_LIT)
        c.stamp(16, 19, PALM_LIT)
    elif stage == 'harvest':
        aconite_spike(c, 10, 23, 8, 8, 4)
        aconite_spike(c, 22, 23, 24, 9, 4)
        c.stamp(4, 18, PALM)
        c.stamp(21, 18, PALM)
        c.stamp(10, 15, PALM)
        c.stamp(16, 16, PALM)
        aconite_spike(c, 16, 23, 16, 3, 6)
        c.stamp(8, 19, PALM_LIT)
        c.stamp(17, 19, PALM_LIT)
        c.stamp(12, 19, PALM)
    else:
        # spikes folded over, the hoods shrivelled to dark husks
        c.line('2', 16, 23, 15, 12)
        c.line('2', 15, 12, 11, 10)
        c.line('2', 11, 10, 8, 13)
        c.pts('I', (8, 14), (10, 11), (13, 10), (14, 13), (16, 15))
        c.pts('i', (7, 14), (9, 12), (16, 14))
        c.line('2', 19, 23, 22, 15)
        c.line('2', 22, 15, 25, 17)
        c.pts('I', (25, 18), (23, 16), (21, 18))
        c.stamp(9, 20, ['2.3.2..', '.232..2', '..2.23.'])
        c.stamp(18, 20, ['..2.3.2', '2..232.', '.32.2..'])
    return c.im


BERRY_GREEN = ['.4.', '5S5', '454']
SHADE_LEAVES = [
    (7, 20, OVAL_DARK, 0), (20, 20, OVAL_DARK, 1), (13, 20, OVAL_DARK, 0),
    (5, 18, OVAL, 0), (22, 18, OVAL, 1), (10, 16, OVAL_BIG, 0), (16, 16, OVAL_BIG, 1),
    (3, 14, OVAL, 0), (24, 14, OVAL, 1), (13, 13, OVAL, 0),
    (7, 11, OVAL_BIG, 0), (19, 11, OVAL_BIG, 1), (14, 9, OVAL_BIG, 1),
    (8, 7, OVAL, 0), (20, 7, OVAL, 1), (13, 5, OVAL, 0),
]


def nightshade_bush(c, top):
    c.line('q', 16, 23, 16, 19)
    for tx, ty in ((6, 16), (9, 9), (15, 6), (22, 9), (26, 16)):
        if ty >= top:
            c.line('q', 16, 20, tx, ty)
        else:
            c.line('q', 16, 20, (16 + tx) // 2, max(top + 2, (20 + ty) // 2))
    for x, y, kind, flip in SHADE_LEAVES:
        if y >= top:
            c.stamp(x, y, kind, flip=bool(flip))


def nightshade_crop(stage):
    c = Canvas(DEAD if stage == 'dead' else None)
    if stage == 'grow1':
        sprout(c)
    elif stage == 'grow2':
        c.line('q', 16, 23, 16, 21)
        c.stamp(11, 19, OVAL_DARK)
        c.stamp(16, 19, OVAL_DARK, flip=True)
    elif stage == 'grow3':
        c.line('q', 16, 23, 16, 19)
        c.stamp(10, 20, OVAL_DARK)
        c.stamp(17, 20, OVAL_DARK, flip=True)
        c.stamp(11, 17, OVAL)
        c.stamp(16, 16, OVAL, flip=True)
    elif stage == 'grow4':
        nightshade_bush(c, 16)
        c.stamp(13, 13, OVAL)
    elif stage == 'grow5':
        nightshade_bush(c, 11)
        c.stamp(13, 9, OVAL)
        c.stamp(8, 14, BELL)
        c.stamp(21, 15, BELL, flip=True)
    elif stage == 'grow6':
        nightshade_bush(c, 5)
        c.stamp(11, 9, BELL)
        c.stamp(23, 11, BELL, flip=True)
        c.stamp(5, 15, BELL)
        c.stamp(17, 6, BELL, flip=True)
        c.stamp(14, 13, BERRY_GREEN)
        c.stamp(20, 16, BERRY_GREEN)
        c.stamp(9, 18, BERRY_GREEN)
    elif stage == 'harvest':
        nightshade_bush(c, 5)
        c.stamp(11, 8, BELL)
        c.stamp(24, 11, BELL, flip=True)
        c.stamp(4, 15, BELL)
        c.stamp(14, 13, BERRY)
        c.stamp(20, 15, BERRY, flip=True)
        c.stamp(8, 18, BERRY)
        c.stamp(17, 19, BERRY)
        c.stamp(18, 6, BERRY, flip=True)
        c.stamp(9, 12, BERRY)
    else:
        # bare twigs with a few curled leaves and dried berries
        c.line('q', 16, 23, 16, 19)
        for tx, ty in ((7, 16), (10, 10), (16, 9), (22, 11), (25, 17)):
            c.line('q', 16, 20, tx, ty)
        for x, y, flip in ((5, 16, 0), (20, 11, 1), (22, 17, 1), (9, 19, 0), (8, 10, 0), (14, 8, 1), (18, 19, 1)):
            c.stamp(x, y, ['.34.', '2342', '.22.'], flip=bool(flip))
        c.pts('k', (10, 9), (16, 8), (13, 15), (20, 16))
        c.pts('K', (11, 9), (17, 8), (14, 15), (19, 16))
        c.pts('3', (8, 23), (11, 22), (22, 23), (19, 22))  # dropped leaves
    return c.im


def foxglove_crop(stage):
    c = Canvas(DEAD if stage == 'dead' else None)
    small = ['.45S.', '3454.', '.34..']
    if stage == 'grow1':
        sprout(c)
    elif stage == 'grow2':
        c.stamp(11, 21, small)
        c.stamp(16, 21, small, flip=True)
    elif stage == 'grow3':
        c.stamp(8, 20, ROSETTE_LEAF)
        c.stamp(16, 20, ROSETTE_LEAF, flip=True)
        c.stamp(14, 19, ROSETTE_LEAF_UP)
    elif stage == 'grow4':
        c.stamp(10, 17, ROSETTE_LEAF)
        c.stamp(15, 17, ROSETTE_LEAF, flip=True)
        c.stamp(6, 20, ROSETTE_LEAF)
        c.stamp(18, 20, ROSETTE_LEAF, flip=True)
        c.stamp(11, 19, ROSETTE_LEAF_UP)
        c.stamp(17, 19, ROSETTE_LEAF_UP, flip=True)
        c.stamp(14, 15, ROSETTE_LEAF_UP)
        c.stamp(14, 20, ['.5S.', '4554', '3453', '.33.'])
    elif stage in ('grow5', 'grow6', 'harvest'):
        c.stamp(9, 17, ROSETTE_LEAF)
        c.stamp(16, 17, ROSETTE_LEAF, flip=True)
        if stage == 'grow5':
            foxglove_spike(c, 16, 22, 16, 11, 3, side=1)
        elif stage == 'grow6':
            foxglove_spike(c, 16, 22, 16, 7, 6, side=1)
        else:
            foxglove_spike(c, 21, 22, 23, 9, 5, side=1)
            foxglove_spike(c, 15, 22, 14, 3, 8, side=-1)
        c.stamp(5, 20, ROSETTE_LEAF)
        c.stamp(19, 20, ROSETTE_LEAF, flip=True)
        c.stamp(11, 19, ROSETTE_LEAF_UP)
        c.stamp(17, 19, ROSETTE_LEAF_UP, flip=True)
        c.stamp(14, 20, ['.5S.', '4554', '3453', '.33.'])
    else:
        # the spike keeled over with its dry seed capsules, rosette gone limp
        c.line('3', 15, 23, 14, 13)
        c.line('3', 14, 13, 18, 9)
        c.line('3', 18, 9, 23, 10)
        c.pts('f', (13, 20), (15, 17), (13, 15), (16, 12), (17, 9), (20, 10), (22, 11), (24, 11))
        c.pts('F', (13, 19), (15, 16), (16, 11), (20, 9), (24, 10))
        c.stamp(6, 21, ['.344..', '34543.', '..3343'])
        c.stamp(18, 21, ['..443.', '.34543', '3433..'])
    return c.im


CAP_PIN = ['.DE.', 'DCCc', '.gG.', '.gGy']
CAP_SLUMP = [
    '...CCCCC...',
    '.CCDCCCCCc.',
    'CCCCCCCCccc',
    '.cGgGgGgGc.',
    '....gGy....',
    '...EgGy....',
]
CAP_FALLEN = ['..CCc.', '.CCCcc', 'gGCccc', '.gGcc.']


def death_cap_crop(stage):
    c = Canvas(DEAD if stage == 'dead' else None)
    if stage == 'grow1':
        c.stamp(14, 20, CAP_PIN)
    elif stage == 'grow2':
        c.stamp(11, 18, CAP_BUTTON)
        c.stamp(18, 20, CAP_PIN)
    elif stage == 'grow3':
        c.stamp(8, 18, CAP_BUTTON)
        c.stamp(15, 18, CAP_BUTTON, flip=True)
        c.stamp(22, 20, CAP_PIN)
    elif stage == 'grow4':
        c.stamp(15, 14, CAP_MID)
        c.stamp(8, 18, CAP_BUTTON)
        c.stamp(4, 20, CAP_PIN)
    elif stage == 'grow5':
        c.stamp(17, 14, CAP_MID, flip=True)
        c.stamp(6, 14, CAP_MID)
        c.stamp(14, 18, CAP_BUTTON)
        c.stamp(2, 20, CAP_PIN)
    elif stage == 'grow6':
        c.stamp(18, 14, CAP_MID, flip=True)
        c.stamp(6, 11, CAP_BIG)
        c.stamp(1, 18, CAP_BUTTON)
        c.stamp(16, 18, CAP_BUTTON, flip=True)
    elif stage == 'harvest':
        c.stamp(20, 12, CAP_MID, flip=True)
        c.pts('g', (24, 22), (24, 23))
        c.pts('G', (25, 22), (25, 23))
        c.stamp(0, 14, CAP_MID)
        c.stamp(8, 9, CAP_BIG)
        c.pts('g', (13, 22), (14, 23))
        c.pts('G', (14, 22), (15, 23), (15, 22))
        c.pts('E', (12, 22), (12, 23), (13, 23))
        c.pts('y', (16, 22), (16, 23))
        c.stamp(18, 18, CAP_BUTTON, flip=True)
        c.stamp(6, 18, CAP_BUTTON)
        c.stamp(27, 20, CAP_PIN)
    else:
        # slumped, darkened caps and one fallen on its side
        c.stamp(6, 18, CAP_SLUMP)
        c.stamp(19, 20, CAP_FALLEN)
        c.stamp(1, 21, ['.CC.', 'CCcc', '.gG.'])
        c.pts('y', (16, 23), (18, 22), (26, 23))
    return c.im


FRUIT_GREEN = ['.SW.', 'SWSS', '5SS5', '.55.']
STAKE_TOP = 5
VINE_PATH = [(13, 23), (18, 20), (14, 17), (19, 14), (14, 11), (18, 8), (15, 6), (13, 7)]
VINE_LEAVES = [  # (x, y, stamp, flip), from the foot upward
    (9, 20, VINE_LEAF_SMALL, 0), (19, 20, VINE_LEAF_SMALL, 1),
    (9, 15, VINE_LEAF, 0), (19, 16, VINE_LEAF_SMALL, 1),
    (20, 11, VINE_LEAF, 1), (9, 10, VINE_LEAF_SMALL, 0),
    (19, 5, VINE_LEAF, 1), (8, 5, VINE_LEAF, 0),
]


def stake(c):
    for y in range(STAKE_TOP, BASE + 1):
        c.px(16, y, 'U')
        c.px(17, y, 'u')
    c.pts('8', (16, STAKE_TOP))
    c.pts('9', (16, STAKE_TOP + 1), (16, 12), (16, 18))


def strychnos_crop(stage):
    c = Canvas(DEAD if stage == 'dead' else None)
    if stage == 'grow1':
        c.pts('B', (16, 23), (16, 22))
        c.pts('v', (15, 21), (17, 21))
        return c.im
    if stage == 'grow2':
        c.line('B', 15, 23, 16, 19)
        c.stamp(11, 19, VINE_LEAF_SMALL)
        c.stamp(17, 18, VINE_LEAF_SMALL, flip=True)
        c.pts('v', (16, 18))
        return c.im
    stake(c)
    if stage == 'dead':
        # the stake still stands; the vine hangs off it, leafless but for scraps
        vine(c, [(13, 23), (18, 20), (14, 17), (19, 14), (15, 12), (11, 14), (10, 18)], thick=False)
        for x, y, flip in ((19, 18, 1), (9, 18, 0), (19, 12, 1)):
            c.stamp(x, y, ['.vT.', 'TvT.', '.t..'], flip=bool(flip))
        c.stamp(11, 20, ['.RR.', 'rRRr', '.rr.'])
        c.pts('T', (21, 23), (8, 23), (23, 22))
        return c.im
    reach = {'grow3': 3, 'grow4': 4, 'grow5': 6, 'grow6': 8, 'harvest': 8}[stage]
    leaves = {'grow3': 2, 'grow4': 4, 'grow5': 6, 'grow6': 8, 'harvest': 8}[stage]
    path = vine(c, VINE_PATH[:reach], thick=False)
    for x, y, kind, flip in VINE_LEAVES[:leaves]:
        c.stamp(x, y, kind, flip=bool(flip))
    # the stake shows through where the vine passes behind it
    for k, (x, y) in enumerate(path):
        if x in (16, 17) and (y // 3) % 2:
            c.px(x, y, 'U' if x == 16 else 'u')
    tx, ty = path[-1]
    if reach < 8:
        c.pts('v', (tx, ty - 1))
        c.pts('V', (tx + (1 if tx < 16 else -1), ty - 2))
    if stage in ('grow6', 'harvest'):
        fruit = FRUIT if stage == 'harvest' else FRUIT_GREEN
        c.stamp(11, 12, fruit)
        c.stamp(19, 16, fruit)
        c.stamp(13, 18, fruit)
        if stage == 'harvest':
            c.stamp(21, 8, fruit)
    return c.im


# -------------------------------------------------------------------- seeds
# Loose seeds scattered over the tile like the seeds in icons/farming/seeds.dmi.
SCATTER = [(5, 7), (12, 4), (20, 6), (26, 9), (8, 13), (15, 11), (23, 14), (4, 19),
           (11, 18), (18, 20), (26, 21), (14, 25), (21, 26), (7, 25)]


def scatter(stamps, spots=SCATTER, shift=(0, 0)):
    c = Canvas()
    for k, (x, y) in enumerate(spots):
        c.stamp(x + shift[0], y + shift[1], stamps[k % len(stamps)], flip=k % 3 == 1)
    return c.im


def hemlockseeds():
    # small grey-brown ridged fruits, split in halves
    return scatter([['9M', 'ML'], ['M9M'], ['9', 'M', 'L'], ['.9', 'ML']])


def aconiteseeds():
    # angular, wrinkled, almost black
    return scatter([['wU', 'ww'], ['uw', '.w'], ['Uw.', '.ww']], shift=(1, 0))


def nightshadeseeds():
    # pale flat kidney-shaped seeds
    return scatter([['87', '9.'], ['78', '.9'], ['787'], ['8', '9']], shift=(0, 1))


def foxgloveseeds():
    # dust-fine red-brown seed, so many more grains
    spots = SCATTER + [(9, 9), (17, 15), (22, 10), (6, 22), (16, 22), (24, 18), (11, 27),
                       (19, 12), (13, 15), (2, 13), (28, 15), (17, 3), (24, 25), (9, 21)]
    return scatter([['a'], ['A'], ['ae'], ['a', 'e'], ['A']], spots=spots)


def death_capseeds():
    # a white spore print: the radiating gill pattern a cap leaves overnight
    c = Canvas()
    for y in range(S):
        for x in range(S):
            dx, dy = x - 16, y - 16
            r2 = dx * dx + dy * dy
            if r2 < 3 or r2 > 90:
                continue
            # 24 gill sectors, every other one dusted with spores
            sector = int((math.atan2(dy, dx) + math.pi) / (2 * math.pi) * 24 + 0.5) % 24
            if sector % 2:
                continue
            c.px(x, y, 'g' if r2 < 50 else ('G' if r2 < 75 else 'y'))
    c.pts('y', (16, 16), (15, 16), (17, 16), (16, 15), (16, 17))
    return c.im


def strychnosseeds():
    # nux vomica "buttons": flat grey discs with a silky sheen and a centre dimple
    disc = ['.GD.', 'GDyG', 'yGGy', '.yy.']
    disc2 = ['.DG.', 'GyGG', 'yGGy', '.yy.']
    spots = [(5, 5), (17, 4), (24, 11), (10, 13), (3, 20), (17, 19), (24, 23), (10, 25)]
    return scatter([disc, disc2], spots=spots)

# ------------------------------------------------------------------- castor
# Ricinus communis, the castor oil plant: a tall shrub on red-purple stems
# with big glossy star-shaped leaves, bronze-red when young, and upright
# clusters of spiny capsules that ripen from green to red. The beans are
# glossy ovals marbled brown, cream and red-brown.
STAR_BIG = [
    '.....V.....',
    '.v..vVv..v.',
    '.vv.vVv.vv.',
    'T.vvvVvvv.T',
    'TTvvVVVvvTT',
    '.TTTvVvTTT.',
    't.TTTvTTT.t',
    'tT.tTtTt.Tt',
    '.t..t.t..t.',
]
STAR = [
    '.v.V.v.',
    '.vvVvv.',
    'TvvVvvT',
    'TTvVvTT',
    '.tTvTt.',
    't.t.t.t',
]
STAR_SMALL = ['v.V.v', 'vvVvv', 'TTvTT', 't.T.t']
BRONZE = str.maketrans('tTvV', '0aaA')   # the young red-bronze leaves
SHADED = str.maketrans('TvV', 'tTv')     # leaves in the shade of the crown
CAPSULES = [          # an upright cluster of spiny capsules, ripe at the top
    '..s..',
    '.sZs.',
    'sZsss',
    '.sssZ',
    'sZs.s',
    'Zss5.',
    '.s5S5',
    '..X..',
]
CAPSULES_SMALL = ['.s.', 'sZs', 'Zss', '.s5', '.X.']
CAPSULES_GREEN = ['5.S', '.S5', '555', '.45']
CAPSULES_DRY = ['e.a', '.ae', 'aAa', '.e.']
BEAN = [              # one marbled bean, its pale end (caruncle) at the top
    '..77..',
    '.eAab.',
    'eAOaeb',
    'ea6Aab',
    'eAaeAb',
    'eaA7ab',
    'eAeaAb',
    '.eaab.',
    '..bb..',
]
BEAN_SIDE = [         # the same bean lying on its side
    '..eeeee..',
    '.eAaAeAa.',
    '7aO6aAeab',
    '7AaeA7aAb',
    '.eaAaeab.',
    '..bbbbb..',
]
BEAN_SEED = ['.77.', 'eAab', 'eO6b', 'eaAb', '.bb.']
BEAN_SEED_SIDE = ['.eee.', '7AOab', '7a6Ab', '.bbb.']


def tint(rows, table):
    return [row.translate(table) for row in rows]


def castor_stem(c, x0, y0, x1, y1):
    path = c.line('X', x0, y0, x1, y1)
    for k, (x, y) in enumerate(path):
        if k % 3 == 0:
            c.px(x, y, 'Q')
    return path


def castor():
    c = Canvas()
    undergrowth(c,
                [(7, 30), (11, 29), (20, 30), (24, 29), (5, 29), (27, 30), (14, 30)],
                [(9, 29), (13, 28), (18, 29), (22, 30), (26, 28), (6, 28)],
                [(8, 31), (12, 31), (20, 31), (24, 31), (5, 31), (27, 31)])
    # the branching red-purple stems
    castor_stem(c, 16, 31, 16, 12)
    castor_stem(c, 15, 31, 15, 24)
    castor_stem(c, 16, 27, 7, 22)
    castor_stem(c, 16, 26, 25, 21)
    castor_stem(c, 16, 21, 6, 13)
    castor_stem(c, 16, 20, 26, 12)
    castor_stem(c, 16, 13, 12, 6)
    castor_stem(c, 16, 13, 21, 6)
    # shaded lower leaves, then the glossy crown, then the bronze young leaves
    c.stamp(1, 21, tint(STAR, SHADED))
    c.stamp(24, 20, tint(STAR, SHADED))
    c.stamp(9, 22, tint(STAR_BIG, SHADED))
    c.stamp(0, 10, STAR_BIG)
    c.stamp(21, 9, STAR_BIG)
    c.stamp(10, 13, STAR_BIG)
    c.stamp(6, 3, tint(STAR, BRONZE))
    c.stamp(21, 24, tint(STAR_SMALL, BRONZE))
    # the spiny capsule clusters standing above the leaves
    c.stamp(14, 2, CAPSULES)
    c.stamp(21, 3, CAPSULES_SMALL)
    c.stamp(4, 18, CAPSULES_SMALL)
    return c.im


def castor_sprig():
    c = Canvas()
    c.stamp(7, 9, BEAN)
    c.stamp(19, 8, BEAN, flip=True)
    c.stamp(11, 12, BEAN_SIDE)
    c.stamp(14, 18, BEAN)
    c.stamp(6, 18, BEAN_SIDE, flip=True)
    c.stamp(20, 17, BEAN, flip=True)
    return c.im


def castor_crop(stage):
    c = Canvas(DEAD if stage == 'dead' else None)
    if stage == 'grow1':
        c.pts('X', (16, BASE), (16, BASE - 1))
        c.pts('5', (15, BASE - 2), (17, BASE - 2), (14, BASE - 2), (18, BASE - 2))
    elif stage == 'grow2':
        castor_stem(c, 16, 23, 16, 20)
        c.stamp(14, 17, tint(STAR_SMALL, BRONZE))
        c.pts('5', (14, 21), (18, 21), (13, 21), (19, 21))
    elif stage == 'grow3':
        castor_stem(c, 16, 23, 16, 17)
        c.stamp(9, 18, STAR_SMALL)
        c.stamp(18, 18, STAR_SMALL)
        c.stamp(13, 13, tint(STAR, BRONZE))
    elif stage == 'grow4':
        castor_stem(c, 16, 23, 16, 13)
        castor_stem(c, 16, 21, 10, 18)
        castor_stem(c, 16, 21, 22, 18)
        c.stamp(6, 16, STAR)
        c.stamp(19, 16, STAR)
        c.stamp(11, 12, STAR_BIG)
        c.stamp(14, 8, tint(STAR_SMALL, BRONZE))
    elif stage == 'grow5':
        castor_stem(c, 16, 23, 16, 10)
        castor_stem(c, 16, 21, 9, 17)
        castor_stem(c, 16, 21, 23, 17)
        castor_stem(c, 16, 16, 10, 11)
        castor_stem(c, 16, 16, 22, 11)
        c.stamp(4, 16, tint(STAR, SHADED))
        c.stamp(21, 16, tint(STAR, SHADED))
        c.stamp(4, 8, STAR_BIG)
        c.stamp(17, 8, STAR_BIG)
        c.stamp(11, 13, STAR_BIG)
        c.stamp(13, 5, tint(STAR, BRONZE))
    elif stage in ('grow6', 'harvest'):
        castor_stem(c, 16, 23, 16, 6)
        castor_stem(c, 16, 21, 8, 17)
        castor_stem(c, 16, 21, 24, 17)
        castor_stem(c, 16, 16, 9, 9)
        castor_stem(c, 16, 16, 23, 9)
        castor_stem(c, 16, 10, 20, 4)
        c.stamp(3, 16, tint(STAR, SHADED))
        c.stamp(22, 16, tint(STAR, SHADED))
        c.stamp(12, 17, tint(STAR, SHADED))
        c.stamp(2, 8, STAR_BIG)
        c.stamp(19, 9, STAR_BIG)
        c.stamp(10, 11, STAR_BIG)
        c.stamp(4, 3, STAR)
        c.stamp(22, 3, tint(STAR, BRONZE))
        c.stamp(11, 6, tint(STAR_SMALL, BRONZE))
        if stage == 'grow6':
            c.stamp(15, 3, CAPSULES_GREEN)
            c.stamp(19, 1, CAPSULES_GREEN)
            c.stamp(7, 13, CAPSULES_GREEN)
        else:
            c.stamp(14, 0, CAPSULES)
            c.stamp(20, 1, CAPSULES_SMALL)
            c.stamp(6, 12, CAPSULES_SMALL)
            c.stamp(25, 13, CAPSULES_SMALL)
    else:
        # bare leaning stems, a few leaves hanging limp, split dry capsules
        castor_stem(c, 16, 23, 15, 9)
        castor_stem(c, 16, 20, 9, 14)
        castor_stem(c, 15, 17, 22, 11)
        castor_stem(c, 15, 9, 11, 6)
        droop = ['.TvT.', 'T.v.T', 't.T.t', '..t..']
        c.stamp(6, 15, droop)
        c.stamp(20, 12, droop)
        c.stamp(13, 19, droop)
        c.stamp(8, 8, droop)
        c.stamp(18, 17, droop)
        c.stamp(9, 3, CAPSULES_DRY)
        c.stamp(14, 6, CAPSULES_DRY)
        c.stamp(22, 8, CAPSULES_DRY)
        c.pts('T', (8, 23), (11, 22), (22, 23), (24, 22))  # dropped leaves
    return c.im


def castorseeds():
    spots = [(5, 4), (17, 3), (24, 10), (10, 11), (3, 18), (17, 17), (24, 22), (10, 24)]
    return scatter([BEAN_SEED, BEAN_SEED_SIDE], spots=spots)


CROPS = {
    'hemlock': hemlock_crop, 'aconite': aconite_crop, 'nightshade': nightshade_crop,
    'foxglove': foxglove_crop, 'death_cap': death_cap_crop, 'strychnos': strychnos_crop,
    'castor': castor_crop,
}
SEEDS = {
    'hemlock': hemlockseeds, 'aconite': aconiteseeds, 'nightshade': nightshadeseeds,
    'foxglove': foxgloveseeds, 'death_cap': death_capseeds, 'strychnos': strychnosseeds,
    'castor': castorseeds,
}


# ------------------------------------------------------------- DMI plumbing
def build():
    fns = {
        'hemlock': hemlock, 'aconite': aconite, 'nightshade': nightshade,
        'foxglove': foxglove, 'death_cap': death_cap, 'strychnos': strychnos,
        'hemlock_sprig': hemlock_sprig, 'aconite_sprig': aconite_sprig,
        'nightshade_sprig': nightshade_sprig, 'foxglove_sprig': foxglove_sprig,
        'death_cap_sprig': death_cap_sprig, 'strychnos_sprig': strychnos_sprig,
        'castor': castor, 'castor_sprig': castor_sprig,
    }
    out = [(name, fns[name]()) for name in STATES]
    for name in PATCHES:
        for stage in CROP_STAGES:
            out.append(('%s-%s' % (name, stage), CROPS[name](stage)))
        out.append((name + 'seeds', SEEDS[name]()))
    for name in LATER:
        out.append((name, fns[name]()))
        out.append((name + '_sprig', fns[name + '_sprig']()))
        for stage in CROP_STAGES:
            out.append(('%s-%s' % (name, stage), CROPS[name](stage)))
        out.append((name + 'seeds', SEEDS[name]()))
    assert [n for n, _ in out] == STATES + CROP_STATES + LATER_STATES
    return out


def sheet_and_text(states, cols=6):
    sheet = Image.new('RGBA', (cols * S, -(-len(states) // cols) * S))
    lines = ['# BEGIN DMI', 'version = 4.0', '\twidth = 32', '\theight = 32']
    for i, (name, frame) in enumerate(states):
        sheet.paste(frame, ((i % cols) * S, (i // cols) * S))
        lines += ['state = "%s"' % name, '\tdirs = 1', '\tframes = 1']
    return sheet, '\n'.join(lines + ['# END DMI', ''])


def write_dmi(path, states):
    sheet, text = sheet_and_text(states)
    meta = PngImagePlugin.PngInfo()
    meta.add_text('Description', text, zip=True)
    sheet.save(path, format='PNG', pnginfo=meta, optimize=True)


def check(path, states):
    sheet, text = sheet_and_text(states)
    im = Image.open(path)
    if im.info.get('Description') != text:
        return 'metadata differs'
    if im.convert('RGBA').tobytes() != sheet.tobytes() or im.size != sheet.size:
        return 'pixels differ'
    return None


def preview(states, out):
    """Review sheet of the actual sprite pixels at 4x; not a gameplay screenshot."""
    z, cell_w, cell_h = 4, S * 4 + 12, S * 4 + 18
    frames = dict(states)
    grass, light, soil = (96, 128, 72, 255), (222, 220, 208, 255), (104, 78, 52, 255)
    backs = [('on grass', grass), ('on a light background', light)]
    cols = len(CROP_STAGES) + 1
    width = 8 + cell_w * cols + 4
    block = 22 + 2 * cell_h + 6
    crop_block = 22 + len(PLANTS) * cell_h + 6
    strip = 22 + len(PLANTS) * (S + 4) + 6
    n = len(PLANTS)
    top_states = PLANTS + [name + '_sprig' for name in PLANTS]
    img = Image.new('RGBA', (width, 6 + block * len(backs) + crop_block + strip), (58, 62, 60, 255))
    d = ImageDraw.Draw(img)
    y = 6
    for title, fill in backs:
        d.text((8, y), 'icons/farming/poison_plants.dmi %s - wild patch above, picked part below' % title,
               fill='white')
        y += 22
        for i, name in enumerate(top_states):
            x = 8 + (i % n) * cell_w
            yy = y + (i // n) * cell_h
            d.text((x, yy), name, fill=(235, 235, 220))
            d.rectangle((x, yy + 13, x + S * z - 1, yy + 13 + S * z - 1), fill=fill)
            img.alpha_composite(frames[name].resize((S * z, S * z), Image.NEAREST), (x, yy + 13))
        y += 2 * cell_h + 6
    d.text((8, y), 'farmed crops on field soil: grow1-6, harvest, dead; seeds on a light background',
           fill='white')
    y += 22
    for r, plant in enumerate(PLANTS):
        names = ['%s-%s' % (plant, st) for st in CROP_STAGES] + [plant + 'seeds']
        for i, name in enumerate(names):
            x, yy = 8 + i * cell_w, y + r * cell_h
            d.text((x, yy), name, fill=(235, 235, 220))
            d.rectangle((x, yy + 13, x + S * z - 1, yy + 13 + S * z - 1),
                        fill=light if name.endswith('seeds') else soil)
            img.alpha_composite(frames[name].resize((S * z, S * z), Image.NEAREST), (x, yy + 13))
    y += len(PLANTS) * cell_h + 6
    d.text((8, y), 'the same crop states at 1x on soil, and again on grass', fill='white')
    y += 22
    for r, plant in enumerate(PLANTS):
        names = ['%s-%s' % (plant, st) for st in CROP_STAGES] + [plant + 'seeds']
        for half, fill in enumerate((soil, grass)):
            for i, name in enumerate(names):
                x, yy = 8 + half * (len(names) * (S + 2) + 16) + i * (S + 2), y + r * (S + 4)
                d.rectangle((x, yy, x + S - 1, yy + S - 1), fill=fill)
                img.alpha_composite(frames[name], (x, yy))
    img.save(out)


if __name__ == '__main__':
    built = build()
    if '--check' in sys.argv:
        problem = check(DMI, built)
        if problem:
            sys.exit('%s is stale: %s; rerun without --check' % (DMI.relative_to(ROOT), problem))
        print('%s matches (%d states)' % (DMI.relative_to(ROOT), len(built)))
    else:
        write_dmi(DMI, built)
    if '--preview' in sys.argv:
        preview(built, sys.argv[sys.argv.index('--preview') + 1])
