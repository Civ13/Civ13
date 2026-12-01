"""Original hand-placed 32px art for the wild poison plants and their picked parts.

Every pixel comes from the fixed palette and the stamps and coordinates in this
file; there is no external, traced or generated artwork. Released under Civ13's
AGPL-3.0 licence. Run with Pillow from the repository root:

    python3 tests/sprites/create_poison_plants.py [--check] [--preview sheet.png]

It owns icons/farming/poison_plants.dmi (12 states, one direction, one frame):

- hemlock, aconite, nightshade, foxglove, death_cap, strychnos: the wild patch,
  drawn loose and unoutlined in the muted greens of the wild herbs in
  icons/farming/humanity_wild_herbs.dmi.
- hemlock_sprig, aconite_sprig, nightshade_sprig, foxglove_sprig,
  death_cap_sprig, strychnos_sprig: the picked part a player holds, small and
  centred like the herb sprigs in icons/obj/food/food.dmi.

--check verifies the committed sheet against this script, --preview writes a
4x review sheet of the actual sprite pixels (not a gameplay screenshot).
To change the look, edit this script and rerun it; do not hand-edit the DMI.
"""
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
}

PATCHES = ['hemlock', 'aconite', 'nightshade', 'foxglove', 'death_cap', 'strychnos']
STATES = PATCHES + [name + '_sprig' for name in PATCHES]


def rgba(c):
    c = PAL[c]
    return (int(c[1:3], 16), int(c[3:5], 16), int(c[5:7], 16), 255)


class Canvas:
    def __init__(self):
        self.im = Image.new('RGBA', (S, S))
        self.p = self.im.load()

    def px(self, x, y, c):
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


# ------------------------------------------------------------- DMI plumbing
def build():
    fns = {
        'hemlock': hemlock, 'aconite': aconite, 'nightshade': nightshade,
        'foxglove': foxglove, 'death_cap': death_cap, 'strychnos': strychnos,
        'hemlock_sprig': hemlock_sprig, 'aconite_sprig': aconite_sprig,
        'nightshade_sprig': nightshade_sprig, 'foxglove_sprig': foxglove_sprig,
        'death_cap_sprig': death_cap_sprig, 'strychnos_sprig': strychnos_sprig,
    }
    return [(name, fns[name]()) for name in STATES]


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
    backs = [('on grass', (96, 128, 72, 255)), ('on a light background', (222, 220, 208, 255))]
    width = 8 + cell_w * 6 + 4
    block = 22 + 2 * cell_h + 6
    img = Image.new('RGBA', (width, 6 + block * len(backs)), (58, 62, 60, 255))
    d = ImageDraw.Draw(img)
    y = 6
    for title, fill in backs:
        d.text((8, y), 'icons/farming/poison_plants.dmi %s - wild patch above, picked part below' % title,
               fill='white')
        y += 22
        for i, (name, frame) in enumerate(states):
            x = 8 + (i % 6) * cell_w
            yy = y + (i // 6) * cell_h
            d.text((x, yy), name, fill=(235, 235, 220))
            d.rectangle((x, yy + 13, x + S * z - 1, yy + 13 + S * z - 1), fill=fill)
            img.alpha_composite(frame.resize((S * z, S * z), Image.NEAREST), (x, yy + 13))
        y += 2 * cell_h + 6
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
