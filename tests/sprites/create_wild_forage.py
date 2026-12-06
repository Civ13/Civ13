"""Original hand-placed art for wild forage plants and their food items.

Every pixel comes from the fixed palettes and the shape tables in this file;
there is no external, traced or generated artwork. Small variation comes from
a fixed-seed counter (Roll), so every run draws the same sheets. The palettes
follow the muted greens of icons/farming/humanity_wild_herbs.dmi. Released
under Civ13's AGPL-3.0 licence. Run with Pillow from the repository root:

    python3 tests/sprites/create_wild_forage.py [--check] [--preview sheet.png]

It writes two 32x32, one-direction, one-frame sheets:

- icons/obj/flora/wild_forage.dmi: the plants standing on the ground. Each
  forage plant has a full state and a picked "<name>_bare" state: wild_garlic,
  nettle, chanterelle, fire_morel, acorns, cattail, fiddlehead. fern1..fern3
  are forest-floor scenery.
- icons/obj/food/wild_forage.dmi: the held items, raw and "<name>_roasted":
  wild_garlic, nettle_leaves, chanterelles, morels, acorns, cattail_root,
  fiddleheads.

Light comes from the top-left. To change the look, edit this script and rerun
it; do not hand-edit the sheets.
"""
import math
import sys
from pathlib import Path
from PIL import Image, ImageDraw, PngImagePlugin

ROOT = Path(__file__).resolve().parents[2]
FLORA = ROOT / 'icons/obj/flora/wild_forage.dmi'
FOOD = ROOT / 'icons/obj/food/wild_forage.dmi'
S = 32


def rgb(c):
    return (int(c[1:3], 16), int(c[3:5], 16), int(c[5:7], 16), 255)


def ramp(*cols):
    return [rgb(c) for c in cols]


# Ramps run shade -> body -> lit -> highlight.
GARLIC = ramp('#2c5420', '#447e2a', '#66a83a', '#93cc58')
NETTLE = ramp('#1d3619', '#2c5023', '#40702c', '#5a9040')
FERN = ramp('#1f3a1c', '#2d5424', '#3f7230', '#5c9642')
FERN_BACK = ramp('#18301a', '#223f1f', '#2e5527', '#3d6c2f')
YOUNG = ramp('#33601f', '#52902c', '#7cbc42', '#b0e070')
REED = ramp('#35561f', '#4f7f2a', '#74a83a', '#a6cf5c')
STEM = ramp('#2b4020', '#435c2c', '#6f8244', '#a8b878')
HEAD = ramp('#3a2210', '#5a3618', '#7e5028', '#a87840')
GOLD = ramp('#9a4e0c', '#d07c18', '#f0a42c', '#fcd468')
GOLD_ROAST = ramp('#5a2a08', '#8e4c10', '#b8701c', '#e0a84c')
MOREL = ramp('#33200f', '#6e4c28', '#b08650', '#d6b27a')        # pit, edge, ridge, lit ridge
MOREL_ROAST = ramp('#1c110a', '#472c16', '#7a5228', '#a87c48')
PALE = ramp('#a08c64', '#c8b68c', '#e4d6b0', '#f6eed4')
PALE_ROAST = ramp('#5e3a16', '#8e5c26', '#b88440', '#deb878')
NUT = ramp('#5a2c10', '#94501c', '#c27c2c', '#f2c474')
CAP = ramp('#2a1c0e', '#4a3620', '#6c5434', '#8e7650')
LITTER_DARK = ramp('#3a2814', '#54391a', '#6c4c22', '#86602c')
KERNEL = ramp('#6a4018', '#a06c2c', '#c89848', '#eccc88')
LITTER = ramp('#4a3216', '#6e4c20', '#8e662c', '#b0843c')
ASH = ramp('#0f0c0a', '#1c1713', '#2e2721', '#48413a')
ASH_FLECK = ramp('#5e584f', '#8a847a', '#b4aea2')
WILT = ramp('#2e2610', '#4c3f18', '#6e5c24', '#a89448')        # roasted greens
DARK_GREENS = ramp('#141c10', '#243218', '#384822', '#5a6c34')
WHITE = ramp('#b9c4a6', '#dfe4d0', '#fbfbf0')
CHAR = rgb('#1a120c')
GLOSS = rgb('#f4e2b0')
OUTLINE = rgb('#1c1810')


class Roll:
    """A fixed sequence: the same numbers on every run and Python version."""

    def __init__(self, seed):
        self.n = seed * 7919 + 104729

    def __call__(self, low, high):
        self.n = (self.n * 1103515245 + 12345) % 2147483648
        return low + (self.n >> 8) % (high - low + 1)


# ------------------------------------------------------------- primitives
def line(px, x0, y0, x1, y1, c):
    n = max(abs(x1 - x0), abs(y1 - y0), 1)
    for i in range(n + 1):
        px[(round(x0 + (x1 - x0) * i / n), round(y0 + (y1 - y0) * i / n))] = c


def bezier(x0, y0, x1, y1, bend, n):
    """Points of a curve from (x0, y0) to (x1, y1) bowed sideways by bend."""
    dx, dy = x1 - x0, y1 - y0
    length = math.hypot(dx, dy) or 1.0
    cx = (x0 + x1) / 2.0 - dy / length * bend
    cy = (y0 + y1) / 2.0 + dx / length * bend
    for i in range(n + 1):
        t = i / n
        yield (t, (1 - t) ** 2 * x0 + 2 * t * (1 - t) * cx + t * t * x1,
               (1 - t) ** 2 * y0 + 2 * t * (1 - t) * cy + t * t * y1)


def blade(px, x0, y0, x1, y1, bend, width, r, teeth=False, rib=False):
    """A lance leaf: narrow foot, widest past the middle, pointed tip."""
    flat = abs(x1 - x0) > abs(y1 - y0)
    n = 3 * max(abs(x1 - x0), abs(y1 - y0), 1)
    for t, x, y in bezier(x0, y0, x1, y1, bend, n):
        half = (width - 1) / 2.0 * math.sin(math.pi * (0.12 + 0.88 * t)) ** 0.8
        lo, hi = -int(round(half)), int(round(half))
        for k in range(lo, hi + 1):
            if rib and k == 0 and hi > 0:
                c = r[3] if t < 0.75 else r[2]
            elif k == lo and hi > 0:
                c = r[2]
            elif k == hi and hi > 0:
                c = r[0]
            else:
                c = r[1] if hi > 0 else r[2] if t > 0.5 else r[1]
            px[(round(x) + (0 if flat else k), round(y) + (k if flat else 0))] = c
        if teeth and hi > 0 and int(t * n / 3) % 2 == 0:
            for k in (lo - 1, hi + 1):
                p = (round(x) + (0 if flat else k), round(y) + (k if flat else 0))
                if p not in px:
                    px[p] = r[0]


def scatter(px, cx, cy, rx, ry, cols, roll, count):
    """Loose specks inside an ellipse."""
    for _ in range(count):
        x, y = roll(-rx, rx), roll(-ry, ry)
        if x * x * ry * ry + y * y * rx * rx <= rx * rx * ry * ry:
            px[(cx + x, cy + y)] = cols[roll(0, len(cols) - 1)]


def stamp(px, x, y, rows, key, flip=False):
    """Paint a small character map; '.' is clear."""
    for j, row in enumerate(rows):
        if flip:
            row = row[::-1]
        for i, ch in enumerate(row):
            if ch != '.':
                px[(x + i, y + j)] = key[ch]


def fallen_leaf(px, x, y, r, flip=False):
    stamp(px, x, y, ('.ab.b', 'ccdcb', '.a.aa'), {'a': r[0], 'b': r[2], 'c': r[1], 'd': r[0]}, flip)


def leaf_litter(px, roll, r, leaves, cy=27, rx=11):
    scatter(px, 16, cy, rx, 2, r[:2], roll, 26)
    for _ in range(leaves):
        x, y = roll(16 - rx, 16 + rx - 4), roll(cy - 3, cy)
        shade = roll(0, 1)
        fallen_leaf(px, x, y, [r[shade], r[shade + 1], r[shade + 2]], roll(0, 1) == 1)


# ------------------------------------------------------------- plant parts
def umbel(px, x, y):
    """A loose head of white star flowers."""
    for dx, dy in ((0, -2), (-2, -1), (0, 0), (2, -1), (-1, 1), (1, 1), (-3, 1), (3, 0)):
        px[(x + dx, y + dy)] = WHITE[2]
    for dx, dy in ((-1, -1), (1, -1), (0, 1), (2, 1), (-2, 0)):
        px[(x + dx, y + dy)] = WHITE[1]
    for dx, dy in ((1, 0), (-1, 0)):
        px[(x + dx, y + dy)] = GARLIC[2]
    px[(x, y + 2)] = WHITE[0]


def nettle_leaf(px, x, y, side, length, r):
    """A drooping saw-edged leaf from a stem node."""
    for i in range(length):
        lx, ly = x + side * (i + 1), y + i // 2
        px[(lx, ly)] = r[3] if (side < 0 and i in (1, 2)) else r[2]
        if 0 < i < length - 1 or length < 4:
            px[(lx, ly + 1)] = r[1]
        if i % 2 == 1 and i < length - 1:
            px[(lx, ly + 2)] = r[0]                                 # the teeth


def nettle_stem(px, x, foot, height, lean, roll):
    top_x = x
    for i in range(height):
        cx = x + (lean * i) // 7
        top_x = cx
        px[(cx, foot - i)] = STEM[1] if i % 3 else STEM[0]
    for n, i in enumerate(range(height - 2, 2, -4)):
        cx, y = x + (lean * i) // 7, foot - i
        size = min(3 + n, 6)
        for side in (-1, 1):
            nettle_leaf(px, cx, y, side, size - (1 if side * lean < 0 else 0), NETTLE)
        if n > 0:
            px[(cx + (1 if n % 2 else -1), y + 3)] = STEM[3]        # flower tassels
            px[(cx + (1 if n % 2 else -1), y + 4)] = STEM[2]
    px[(top_x, foot - height)] = NETTLE[3]
    px[(top_x - 1, foot - height + 1)] = NETTLE[3]
    px[(top_x + 1, foot - height + 1)] = NETTLE[2]


FUNNEL = {1: (1, 1, 3), 2: (1, 3, 3, 5), 3: (3, 3, 3, 5, 7), 4: (3, 3, 3, 5, 7, 9)}


def funnel_mushroom(px, x, foot, size, r):
    """A chanterelle: gills run down the flaring stem to a wavy cup rim."""
    widths = FUNNEL[size]
    for i, w in enumerate(widths):
        for k in range(w):
            if k == 0 and w > 1:
                c = r[2]
            elif w > widths[0] and k % 2 == 1:
                c = r[0]                                            # gill furrows
            elif k == w - 1 and w > 1:
                c = r[0]
            else:
                c = r[1]
            px[(x - w // 2 + k, foot - i)] = c
    rim = widths[-1] + 2
    y = foot - len(widths)
    for k in range(rim):
        px[(x - rim // 2 + k, y)] = r[3] if k < rim // 2 else r[2]
    for k in range(1, rim - 1):
        px[(x - rim // 2 + k, y - 1)] = r[1] if abs(k - rim // 2) <= max(0, size - 2) else r[2] if k > rim // 2 else r[3]
    px[(x - rim // 2, y - 1)] = r[2]                                # the rim curls up
    if size > 1:
        px[(x + rim // 2, y - 1)] = r[1]
        px[(x - rim // 2 - 1, y - 1)] = r[2]


MOREL_CAPS = {1: (3, 3, 3, 1), 2: (3, 5, 5, 5, 3, 3, 1), 3: (5, 7, 7, 7, 7, 5, 5, 3, 1)}


def morel(px, x, foot, size, r, stalk):
    """A pale hollow stalk under a pitted cone."""
    sw = 3 if size == 3 else 2
    for i in range(size + 1):
        for k in range(sw):
            px[(x - sw // 2 + k, foot - i)] = stalk[2] if k == 0 else stalk[1] if k < sw - 1 or sw == 2 else stalk[0]
    px[(x - sw // 2 + sw - 1, foot - size)] = stalk[0]
    base = foot - size - 1
    for i, w in enumerate(MOREL_CAPS[size]):
        for k in range(w):
            if w == 1:
                c = r[2]
            elif k == w - 1:
                c = r[1]
            elif (k + i * 2) % 3 == 1 or (w > 5 and (k + i) % 4 == 3):
                c = r[0]                                            # pits
            elif k <= w // 2:
                c = r[3]
            else:
                c = r[2]
            px[(x - w // 2 + k, base - i)] = c


def acorn(px, x, y, kind, flip=False):
    key = {'c': CAP[1], 'C': CAP[3], 'k': CAP[0], 'n': NUT[1], 'h': NUT[3], 'm': NUT[2], 'd': NUT[0]}
    shapes = {
        'up': ('.k.', 'CcC', 'hmn', 'hnd', '.d.'),
        'side': ('Cchmn.', 'cCmnnd', '.kdd..'),
        'big': ('...k...', '..CcC..', '.CcCcC.', 'CcCcCck', '.hmmnd.', '.hmnnd.', '.hmnnd.', '..mnd..', '...d...'),
        'cap': ('CcC', 'k.c'),
    }
    stamp(px, x, y, shapes[kind], key, flip)


CURL = ('.ooo.', 'o...o', 'o.dho', 'o....')
SNAIL = ('..ooo..', '.ollll.', 'olgggld', 'ollhgld', 'olgggld', '.dllldd', '..ddd..')


def crozier(px, x, y, side, r):
    """A stalk tip rolled into a tight curl; (x, y) is the top of the stalk."""
    stamp(px, x if side > 0 else x - 4, y - 3, CURL, {'o': r[2], 'd': r[1], 'h': r[3]}, side < 0)
    px[(x + side * 4, y - 1)] = r[1]
    px[(x + side * 2, y - 3)] = r[3]


def frond(px, x, y, angle, length, droop, reach, r, roll):
    """A fern frond: an arching midrib with a comb of leaflets, widest low down."""
    a = math.radians(angle)                                         # 0 is straight up
    fx, fy = float(x), float(y)
    rib = []
    for i in range(length):
        fx += math.sin(a)
        fy -= math.cos(a)
        a += math.radians(droop) * (0.5 + i / length)
        rib.append((fx, fy, a))
    for i, (bx, by, ba) in enumerate(rib):
        t = i / (length - 1.0)
        span = reach * min(1.0, 0.25 + t * 4.0) * (1.0 - t) ** 0.7
        for side in (-1, 1):
            pa = ba + side * math.radians(68)
            upper = math.cos(pa) > 0.15 or (side < 0) == (angle < 0)
            for k in range(1, int(round(span)) + 1):
                p = (int(round(bx + math.sin(pa) * k)), int(round(by - math.cos(pa) * k)))
                if i % 2 == 0:
                    c = r[2] if upper else r[1]
                else:
                    c = r[1] if upper else r[0]
                if k == int(round(span)) and upper and i % 2 == 0 and roll(0, 2) == 0:
                    c = r[3]
                px[p] = c
    for i, (bx, by, _) in enumerate(rib):
        px[(int(round(bx)), int(round(by)))] = r[0] if i < length - 2 else r[2]


def cut_stub(px, x, foot, height, r, lean=0):
    for i in range(height):
        px[(x + (lean * i) // 3, foot - i)] = r[1] if i < height - 1 else r[3]
    px[(x + 1 + (lean * (height - 1)) // 3, foot - height + 1)] = r[2]
    px[(x + 1, foot)] = r[0]


# ------------------------------------------------------------- ground plants
def wild_garlic(bare=False):
    px = {}
    if bare:
        for x, tx, ty in ((13, 10, 25), (15, 14, 23), (17, 18, 24), (19, 22, 26)):
            blade(px, x, 29, tx, ty, 0, 3, GARLIC)
            px[(tx, ty)] = YOUNG[3]
            px[(tx + 1, ty)] = STEM[3]
        blade(px, 16, 29, 25, 27, -1, 2, GARLIC)
        scatter(px, 16, 29, 5, 1, GARLIC[:1] + LITTER[:1], Roll(3), 8)
        return px
    for x0, tx, ty, bend, w in ((15, 4, 22, 2, 4), (17, 28, 21, -2, 4), (15, 8, 14, 2, 5), (17, 25, 13, -2, 5)):
        blade(px, x0, 29, tx, ty, bend, w, GARLIC, rib=True)
    for tx, ty in ((12, 12), (21, 11)):                             # flower stalks
        line(px, 16, 27, tx, ty, STEM[2])
    for x0, tx, ty, bend, w in ((16, 13, 13, 1, 5), (16, 19, 12, -1, 5), (15, 10, 22, 3, 4), (17, 23, 23, -3, 4)):
        blade(px, x0, 29, tx, ty, bend, w, GARLIC, rib=True)
    line(px, 16, 26, 17, 12, STEM[2])
    umbel(px, 12, 11)
    umbel(px, 21, 10)
    umbel(px, 17, 10)
    return px


def nettle(bare=False):
    px = {}
    roll = Roll(11)
    if bare:
        for x, h, lean in ((9, 4, -1), (13, 6, 0), (17, 5, 1), (21, 7, 0), (24, 3, 1)):
            cut_stub(px, x, 29, h, STEM, lean)
        nettle_leaf(px, 21, 25, 1, 3, NETTLE)
        nettle_leaf(px, 13, 26, -1, 3, NETTLE)
        return px
    for x, h, lean in ((7, 12, -1), (25, 13, 1), (20, 17, 0), (12, 18, 0), (16, 15, 1)):
        nettle_stem(px, x, 29, h, lean, roll)
    return px


def chanterelle(bare=False):
    px = {}
    leaf_litter(px, Roll(5), LITTER, 5, cy=28)
    px[(8, 26)] = FERN[2]
    px[(9, 25)] = FERN[3]                                           # a sprig of moss
    px[(24, 27)] = FERN[2]
    if bare:
        for x in (11, 16, 21):                                      # torn stem bases
            px[(x, 28)] = PALE[1]
            px[(x + 1, 28)] = GOLD[1]
        return px
    funnel_mushroom(px, 13, 25, 1, GOLD)
    funnel_mushroom(px, 22, 26, 2, GOLD)
    funnel_mushroom(px, 9, 28, 2, GOLD)
    funnel_mushroom(px, 16, 29, 3, GOLD)
    funnel_mushroom(px, 25, 29, 1, GOLD)
    return px


def fire_morel(bare=False):
    px = {}
    roll = Roll(23)
    for y in range(-3, 4):                                          # the ash smudge
        for x in range(-13, 14):
            d = x * x / 169.0 + y * y / 10.0
            if d <= 1.0 and not (d > 0.7 and (x + y * 3) % 3 == 0):
                px[(16 + x, 27 + y)] = ASH[0] if d < 0.3 else ASH[1] if (x + y) % 2 else ASH[2]
    scatter(px, 16, 27, 13, 3, ASH_FLECK[:2] + ASH[3:], roll, 22)
    scatter(px, 16, 27, 9, 2, ASH_FLECK[1:], roll, 5)
    line(px, 4, 29, 14, 24, ASH[0])                                 # the burnt twig
    line(px, 4, 28, 13, 24, ASH_FLECK[0])
    line(px, 9, 26, 8, 23, ASH[0])
    px[(8, 22)] = ASH_FLECK[1]
    px[(14, 23)] = ASH_FLECK[2]
    px[(15, 23)] = rgb('#c8501c')                                   # one last ember
    if bare:
        for x in (13, 20):
            px[(x, 28)] = PALE[1]
            px[(x + 1, 28)] = PALE[0]
        return px
    morel(px, 24, 26, 1, MOREL, PALE)
    morel(px, 13, 28, 3, MOREL, PALE)
    morel(px, 20, 29, 2, MOREL, PALE)
    return px


def acorns(bare=False):
    px = {}
    roll = Roll(31)
    leaf_litter(px, roll, LITTER_DARK, 9, cy=27, rx=12)
    fallen_leaf(px, 6, 23, LITTER_DARK[1:], False)
    fallen_leaf(px, 20, 22, LITTER_DARK[:3], True)
    if bare:
        acorn(px, 12, 27, 'cap')
        acorn(px, 21, 26, 'cap', True)
        return px
    for x, y, kind, flip in ((7, 24, 'side', False), (20, 22, 'up', False), (14, 24, 'up', False),
                             (21, 27, 'side', True), (10, 28, 'side', True)):
        w, h = (6, 3) if kind == 'side' else (3, 5)
        for i in range(1, w + 1):
            px[(x + i, y + h - (1 if kind == 'side' else 0))] = ASH[1]      # a contact shadow
        acorn(px, x, y, kind, flip)
    acorn(px, 17, 20, 'cap')
    return px


def cattail(bare=False):
    px = {}
    for x in range(8, 25):                                          # the wet foot
        if (x * 5) % 3:
            px[(x, 30)] = REED[0]
    if bare:
        for x, h, lean in ((10, 5, -1), (13, 8, 0), (16, 6, 0), (19, 9, 1), (22, 4, 1)):
            cut_stub(px, x, 30, h, REED, lean)
        blade(px, 15, 30, 7, 26, 1, 2, REED)
        return px
    for x0, tx, ty, bend in ((14, 4, 12, 2), (18, 28, 10, -2), (15, 8, 5, 1), (17, 25, 4, -1),
                             (16, 15, 6, 0), (15, 3, 21, 3), (17, 29, 20, -3), (16, 20, 8, -1)):
        blade(px, x0, 30, tx, ty, bend, 2, REED)
    for x, top, head in ((11, 2, 7), (21, 4, 7), (16, 9, 5)):       # stalks and seed heads
        line(px, 16 + (x - 16) // 3, 30, x, top + 3 + head, STEM[2])
        for i in range(3):
            px[(x, top + i)] = HEAD[3]
        for i in range(head):
            y = top + 3 + i
            end = i in (0, head - 1)
            px[(x, y)] = HEAD[2] if not end else HEAD[1]
            px[(x + 1, y)] = HEAD[1] if not end else HEAD[0]
            if not end:
                px[(x - 1, y)] = HEAD[3] if i < head // 2 else HEAD[2]
                px[(x + 2, y)] = HEAD[0]
    return px


def fiddlehead(bare=False):
    px = {}
    roll = Roll(41)
    if bare:
        frond(px, 15, 29, -52, 11, -3.0, 4, FERN, roll)
        frond(px, 17, 29, 48, 12, 3.0, 4, FERN, roll)
        frond(px, 16, 29, -6, 12, -1.0, 4, FERN, roll)
        for x in (13, 19):
            cut_stub(px, x, 29, 3, YOUNG)
        return px
    frond(px, 15, 29, -70, 8, -2.0, 3, FERN_BACK, roll)
    frond(px, 17, 29, 72, 8, 2.0, 3, FERN_BACK, roll)
    for x0, tx, ty, side in ((14, 7, 21, -1), (18, 26, 19, 1), (15, 12, 14, -1), (17, 20, 12, 1)):
        pts = [(round(bx), round(by)) for _, bx, by in bezier(x0, 29, tx, ty, -side * 1.5, 24)]
        for n, p in enumerate(pts):
            px[p] = YOUNG[1] if n % 7 else LITTER[2]                # papery brown scales
            if (p[0] + 1, p[1]) not in px:
                px[(p[0] + 1, p[1])] = YOUNG[0]
        crozier(px, tx, ty, side, YOUNG)
    return px


def fern(kind):
    px = {}
    roll = Roll(50 + kind)
    if kind == 1:                                                   # a full shuttlecock
        back = ((-82, 13, -2.5, 4), (80, 13, 2.5, 4), (-28, 16, -1.5, 4), (30, 15, 1.5, 4))
        front = ((-58, 15, -3.5, 5), (56, 15, 3.5, 5), (-12, 17, -2.0, 5), (14, 16, 2.0, 5), (-38, 12, -4.5, 4), (36, 11, 4.5, 4))
    elif kind == 2:                                                 # leaning, lopsided
        back = ((-70, 12, -2.0, 4), (40, 13, 2.0, 3), (-8, 14, 1.0, 4))
        front = ((-46, 14, -4.0, 5), (18, 15, 3.0, 5), (64, 11, 4.0, 4), (-24, 10, -3.0, 4))
    else:                                                           # low and spreading
        back = ((-86, 12, -1.5, 4), (86, 12, 1.5, 4), (0, 10, 0.5, 4))
        front = ((-66, 13, -4.5, 5), (66, 13, 4.5, 5), (-34, 11, -5.0, 5), (34, 11, 5.0, 5), (-10, 8, -3.0, 3))
    foot = 29
    for a, n, d, w in back:
        frond(px, 16, foot, a, n, d, w, FERN_BACK, roll)
    for a, n, d, w in front:
        frond(px, 16, foot, a, n, d, w, FERN, roll)
    for dx in (-1, 0, 1):
        px[(16 + dx, foot)] = FERN[0]
    return px


# ------------------------------------------------------------- held food
def outline(px):
    """A dark rim so the item reads on any inventory slot."""
    edge = {}
    for (x, y) in px:
        for p in ((x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)):
            if p not in px:
                edge[p] = OUTLINE
    edge.update(px)
    return edge


def sear(px, seed, chars, glints):
    """Char flecks and a few glossy highlights for the roasted items."""
    roll = Roll(seed)
    cells = sorted(px)
    for _ in range(chars):
        x, y = cells[roll(0, len(cells) - 1)]
        px[(x, y)] = CHAR
        if (x + 1, y) in px and roll(0, 1):
            px[(x + 1, y)] = CHAR
    for _ in range(glints):
        px[cells[roll(0, len(cells) - 1)]] = GLOSS


def food_wild_garlic(roasted=False):
    px = {}
    if roasted:
        for tx, ty, bend, w in ((7, 14, 4, 4), (25, 13, -4, 4), (11, 9, 3, 5), (21, 8, -3, 5), (16, 9, 1, 4)):
            blade(px, 16, 21, tx, ty, bend, w, WILT, rib=True)
        for tx in (14, 16, 18):
            line(px, 16, 21, tx, 25, PALE_ROAST[2])
            px[(tx, 25)] = PALE_ROAST[1]
        sear(px, 7, 7, 5)
    else:
        for tx, ty, bend, w in ((9, 9, 2, 5), (23, 8, -2, 5), (12, 6, 1, 5), (19, 6, -1, 5), (16, 5, 0, 5)):
            blade(px, 16, 21, tx, ty, bend, w, GARLIC, rib=True)
        for tx in (14, 16, 18):
            line(px, 16, 20, tx, 26, WHITE[2])
            px[(tx + 1, 25)] = WHITE[0]
            px[(tx, 26)] = PALE[2]
    for x in (15, 16, 17):
        px[(x, 21)] = LITTER[2] if x != 17 else LITTER[1]           # a twist of bast
    return outline(px)


def food_nettle(roasted=False):
    px = {}
    if roasted:                                                     # a wilted cooked heap
        for y in range(-5, 5):
            for x in range(-8, 9):
                if x * x / 64.0 + y * y / 22.0 <= 1.0 + ((x * 7 + y * 3) % 5) * 0.06:
                    n = (x * 3 + y * 5) % 7
                    px[(16 + x, 17 + y)] = DARK_GREENS[0 if n < 2 else 1 if n < 5 else 2]
        for x0, y0, x1, y1 in ((9, 16, 14, 13), (13, 18, 19, 15), (17, 14, 22, 13), (12, 20, 17, 20), (19, 18, 23, 17)):
            line(px, x0, y0, x1, y1, DARK_GREENS[2])
            px[(x0 + 1, y0 - 1)] = DARK_GREENS[3]
        sear(px, 9, 6, 6)
        return outline(px)
    for tx, ty, bend, w in ((7, 12, 2, 6), (25, 11, -2, 6), (16, 6, 0, 7)):
        line(px, 16, 25, (16 + tx) // 2, (25 + ty) // 2 + 2, STEM[2])
        blade(px, (16 + tx) // 2, (25 + ty) // 2 + 2, tx, ty, bend, w, NETTLE, teeth=True, rib=True)
    line(px, 16, 26, 16, 22, STEM[2])
    px[(17, 26)] = STEM[1]
    return outline(px)


def food_chanterelles(roasted=False):
    px = {}
    r = GOLD_ROAST if roasted else GOLD
    funnel_mushroom(px, 20, 16, 3, r)
    funnel_mushroom(px, 11, 20, 3, r)
    funnel_mushroom(px, 18, 24, 4, r)
    if roasted:
        sear(px, 13, 9, 6)
    return outline(px)


def food_morels(roasted=False):
    px = {}
    r, stalk = (MOREL_ROAST, PALE_ROAST) if roasted else (MOREL, PALE)
    morel(px, 20, 22, 2, r, stalk)
    morel(px, 12, 24, 3, r, stalk)
    morel(px, 21, 25, 1, r, stalk)
    if roasted:
        sear(px, 17, 3, 4)
    return outline(px)


def food_acorns(roasted=False):
    px = {}
    if roasted:                                                     # shelled, toasted kernels
        key = {'d': KERNEL[0], 'm': KERNEL[1], 'l': KERNEL[2], 'h': KERNEL[3]}
        whole = ('.lm.', 'hlmd', 'hlmd', 'llmd', 'lmmd', '.md.')
        half = ('.hl.', 'hhlm', 'hllm', 'hllm', 'llmd', '.md.')
        flat = ('.hllm.', 'hllmmd', 'lmmmdd', '.mdd..')
        stamp(px, 9, 9, whole, key)
        stamp(px, 15, 8, half, key, True)
        stamp(px, 20, 12, whole, key, True)
        stamp(px, 10, 17, flat, key)
        stamp(px, 17, 18, flat, key, True)
        stamp(px, 14, 14, half, key)
        sear(px, 19, 7, 3)
        return outline(px)
    acorn(px, 6, 8, 'big')
    acorn(px, 18, 7, 'big', True)
    acorn(px, 12, 15, 'big')
    return outline(px)


def food_cattail_root(roasted=False):
    px = {}
    r = PALE_ROAST if roasted else PALE
    for i in range(19):                                             # the rhizome, low left to high right
        x, y = 7 + i, 20 - (i * 9) // 18
        thick = 3 if i in (0, 18) else 4 if i in (1, 17) else 5
        for k in range(thick):
            c = r[3] if k == 0 else r[2] if k < thick - 2 else r[1] if k < thick - 1 else r[0]
            if i % 5 == 3 and k > 0:
                c = r[0] if not roasted else CHAR                   # node rings
            px[(x, y - thick // 2 + k)] = c
    for x, n in ((9, 3), (13, 4), (16, 2), (19, 4), (22, 3)):       # root hairs
        y = 20 - ((x - 7) * 9) // 18 + 3
        for k in range(n):
            px[(x - (k // 2), y + k)] = r[1] if k < n - 1 else r[0]
    shoot = WILT if roasted else REED
    blade(px, 25, 11, 27, 6, -1, 3, shoot)
    px[(6, 21)] = r[0]
    if roasted:
        sear(px, 21, 6, 5)
    return outline(px)


def food_fiddleheads(roasted=False):
    px = {}
    r = WILT if roasted else YOUNG
    key = {'o': r[2], 'l': r[1], 'd': r[0], 'h': r[3], 'g': CHAR if roasted else FERN[0]}
    for x, y, flip, tail in ((8, 8, False, (1, 1)), (17, 10, True, (-1, 1)), (11, 17, True, (1, 0))):
        sx, sy = (x + 5, y + 6) if tail[0] > 0 else (x + 1, y + 6)
        for i in range(7):                                          # the cut stalk
            p = (sx + tail[0] * i, sy + (tail[1] * i * 2) // 3)
            px[p] = r[1]
            px[(p[0], p[1] + 1)] = r[0]
        px[p] = PALE_ROAST[2] if roasted else PALE[2]
        stamp(px, x, y, SNAIL, key, flip)
        px[(x + (4 if flip else 2), y + 1)] = r[3]
        if not roasted:
            px[(x + 3, y)] = LITTER[2]                              # a papery scale
    if roasted:
        sear(px, 25, 8, 6)
    return outline(px)


# ------------------------------------------------------------- sheets
def render(px):
    im = Image.new('RGBA', (S, S), (0, 0, 0, 0))
    for (x, y), c in px.items():
        if 0 <= x < S and 0 <= y < S:
            im.putpixel((x, y), c)
    return im


def build():
    flora = []
    for name, fn in (('wild_garlic', wild_garlic), ('nettle', nettle), ('chanterelle', chanterelle),
                     ('fire_morel', fire_morel), ('acorns', acorns), ('cattail', cattail), ('fiddlehead', fiddlehead)):
        flora.append((name, render(fn())))
        flora.append((name + '_bare', render(fn(True))))
    flora += [('fern%d' % k, render(fern(k))) for k in (1, 2, 3)]
    food = []
    for name, fn in (('wild_garlic', food_wild_garlic), ('nettle_leaves', food_nettle), ('chanterelles', food_chanterelles),
                     ('morels', food_morels), ('acorns', food_acorns), ('cattail_root', food_cattail_root),
                     ('fiddleheads', food_fiddleheads)):
        food.append((name, render(fn())))
        food.append((name + '_roasted', render(fn(True))))
    return {FLORA: flora, FOOD: food}


def sheet_bytes(states, cols=6):
    """A DMI: the frames in a grid plus BYOND's zTXt Description block."""
    rows = -(-len(states) // cols)
    sheet = Image.new('RGBA', (cols * S, rows * S), (0, 0, 0, 0))
    text = ['# BEGIN DMI', 'version = 4.0', '\twidth = %d' % S, '\theight = %d' % S]
    for i, (name, im) in enumerate(states):
        sheet.paste(im, ((i % cols) * S, (i // cols) * S))
        text += ['state = "%s"' % name, '\tdirs = 1', '\tframes = 1']
    text += ['# END DMI', '']
    meta = PngImagePlugin.PngInfo()
    meta.add_text('Description', '\n'.join(text), zip=True)
    return sheet, meta


def preview(sheets, out):
    """Review sheet of the actual sprite pixels at 4x; not a gameplay screenshot."""
    z, per_row, pad, label = 4, 7, 6, 14
    cell_w, cell_h = S * z + pad, 2 * S * z + label + pad
    grounds = ((74, 112, 44, 255), (44, 36, 28, 255))               # grass, burned dirt
    height = sum(22 + -(-len(st) // per_row) * cell_h for st in sheets.values()) + 8
    im = Image.new('RGBA', (per_row * cell_w + pad, height), (24, 24, 24, 255))
    d = ImageDraw.Draw(im)
    y = 6
    for path, states in sheets.items():
        d.text((pad, y), '%s (top: grass, bottom: burned dirt)' % path.relative_to(ROOT).as_posix(), fill=(240, 240, 240, 255))
        y += 22
        for i, (name, frame) in enumerate(states):
            x0, y0 = pad + (i % per_row) * cell_w, y + (i // per_row) * cell_h
            for n, ground in enumerate(grounds):
                tile = Image.new('RGBA', (S, S), ground)
                tile.alpha_composite(frame)
                im.paste(tile.resize((S * z, S * z), Image.NEAREST), (x0, y0 + n * S * z))
            d.text((x0 + 2, y0 + 2 * S * z + 1), name, fill=(240, 240, 240, 255))
        y += -(-len(states) // per_row) * cell_h
    Path(out).parent.mkdir(parents=True, exist_ok=True)
    im.convert('RGB').save(out)


def main(argv):
    sheets = build()
    if '--check' in argv:
        stale = []
        for path, states in sheets.items():
            sheet, _ = sheet_bytes(states)
            if not path.exists():
                stale.append(path)
                continue
            old = Image.open(path)
            if old.convert('RGBA').tobytes() != sheet.tobytes() or 'state = "%s"' % states[0][0] not in old.info.get('Description', ''):
                stale.append(path)
        for path in stale:
            print('stale: %s' % path)
        return 1 if stale else 0
    for path, states in sheets.items():
        sheet, meta = sheet_bytes(states)
        path.parent.mkdir(parents=True, exist_ok=True)
        sheet.save(path, format='PNG', pnginfo=meta, optimize=True)
        print('wrote %s (%d states)' % (path.relative_to(ROOT), len(states)))
    if '--preview' in argv:
        out = argv[argv.index('--preview') + 1]
        preview(sheets, out)
        print('wrote %s' % out)
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
