"""Hand-placed sprites for explosives chemistry in icons/obj/explosives_chemistry.dmi.

Inventory and ground sprites, one direction each, 32x32: a glass stirring
rod, the period charges (clay thunderclap, cast-iron grenado, petard, canvas
satchel charge, bangalore section, hollow shaped charge, empty plastic
explosive wrapper), their firing gear (blasting cap, clockwork time fuse,
plunger blasting machine, radio detonator) and the iron-banded powder
magazine chest.

Colours are the ones nearby sheets already use: the wood, iron and dark
outline of the keg bomb in `icons/obj/grenade.dmi` and the chests in
`icons/obj/storage.dmi`, the olive of the grenade casings, the plastic
explosive green, the crate greys for steel, and the see-through glass tones
of `icons/obj/chemical.dmi`. Light comes from the top left.

Every pixel is placed by this script from the fixed palettes below (Pillow
only); no external or generated artwork. Run it to write the sheet.
`--check` verifies the committed sheet, `--preview <png>` writes a labelled
4x review sheet on a neutral background with every state again at game size.
Released under Civ13 AGPL-3.0.
"""
import math
import sys
from pathlib import Path
from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parents[2]
DMI = ROOT / 'icons/obj/explosives_chemistry.dmi'
SIZE = 32

OUT = (31, 20, 27)
# five tones each, lit to deep
IRON = [(153, 138, 138), (102, 102, 102), (70, 72, 83), (55, 44, 58), (31, 30, 30)]
CAST = [(99, 99, 99), (66, 66, 66), (43, 43, 43), (36, 36, 36), (20, 20, 20)]
WOOD = [(128, 99, 57), (91, 63, 42), (73, 57, 30), (59, 46, 26), (43, 33, 22)]
CLAY = [(214, 142, 100), (184, 108, 70), (150, 82, 52), (114, 58, 40), (80, 40, 30)]
ROPE = [(191, 184, 146), (158, 147, 107), (128, 99, 57)]
OLIVE = [(114, 127, 89), (101, 113, 79), (76, 85, 59), (67, 75, 52), (50, 51, 38), (34, 38, 26)]
PLASTIC = [(66, 95, 61), (53, 79, 48), (48, 70, 42), (38, 57, 33), (26, 39, 23)]
STEEL = [(163, 167, 168), (132, 136, 138), (114, 118, 120), (90, 95, 97),
         (74, 77, 82), (62, 64, 71), (43, 44, 51)]
COPPER = [(232, 150, 92), (196, 112, 60), (156, 82, 42), (112, 56, 30), (74, 36, 22)]
BRASS = [(240, 208, 112), (212, 170, 66), (170, 126, 40), (122, 86, 28), (80, 54, 20)]
BLACK = [(62, 62, 62), (39, 39, 39), (24, 24, 24)]
GLASS = [(255, 255, 255, 215), (204, 255, 255, 185), (187, 187, 187, 185)]
GLASS_EDGE = (62, 64, 71)
DIAL = [(226, 222, 204), (194, 189, 163)]
RED = [(255, 170, 150), (255, 52, 56), (166, 0, 24), (119, 0, 18), (91, 6, 6)]
YELLOW = (126, 126, 41)
HOLLOW = [(20, 16, 10), (15, 12, 8)]
COMPOUND = [(160, 158, 152), (118, 116, 112)]
# the lit fuse: bright, flame, ember - as on the keg bomb
SPARK = [(252, 218, 124), (236, 146, 12), (206, 114, 30)]


def noise(x, y, seed=0):
    """A fixed value in 0..99, the same on every run."""
    return ((x * 73856093) ^ (y * 19349663) ^ (seed * 83492791)) % 100


class Canvas:
    def __init__(self):
        self.p = {}

    def put(self, x, y, c):
        if 0 <= x < SIZE and 0 <= y < SIZE:
            self.p[(x, y)] = tuple(c) if len(c) == 4 else tuple(c) + (255,)

    def cut(self, x, y):
        self.p.pop((x, y), None)

    def rect(self, x0, y0, x1, y1, c):
        for y in range(y0, y1 + 1):
            for x in range(x0, x1 + 1):
                self.put(x, y, c)

    def dots(self, c, *points):
        for x, y in points:
            self.put(x, y, c)

    def line(self, x0, y0, x1, y1, c):
        n = max(abs(x1 - x0), abs(y1 - y0), 1)
        for i in range(n + 1):
            self.put(round(x0 + (x1 - x0) * i / n), round(y0 + (y1 - y0) * i / n), c)

    def ball(self, cx, cy, rx, ry, pal):
        """A shaded ellipse lit from the top left; five tones of pal."""
        for y in range(SIZE):
            for x in range(SIZE):
                dx, dy = (x - cx) / rx, (y - cy) / ry
                d = dx * dx + dy * dy
                if d > 1.0:
                    continue
                light = -(dx * 0.62 + dy * 0.78) - 0.25 * d
                tone = (0 if light > 0.52 else 1 if light > 0.18 else
                        2 if light > -0.28 else 3 if light > -0.7 else 4)
                self.put(x, y, pal[tone])

    def column_shade(self, y, x0, x1, pal, tones=(2, 0, 1, 3, 4), shift=0):
        """One row of a turned (round) body: edge, glint, lit, shade, deep."""
        wide = max(x1 - x0, 1)
        for x in range(x0, x1 + 1):
            f = (x - x0) / wide
            t = (tones[0] if f < 0.1 else tones[1] if f < 0.3 else
                 tones[2] if f < 0.55 else tones[3] if f < 0.82 else tones[4])
            self.put(x, y, pal[min(t + shift, len(pal) - 1)])

    def darker(self, pal, *points):
        """Step each listed pixel one tone down its palette."""
        full = [tuple(c) + (255,) for c in pal]
        for at in points:
            if self.p.get(at) in full:
                self.p[at] = full[min(full.index(self.p[at]) + 1, len(full) - 1)]

    def planks(self, x0, y0, x1, y1, seed=0, dark=0):
        """Board grain in the keg and chest wood: three-row boards."""
        for y in range(y0, y1 + 1):
            base = 1 + (y - y0) % 3
            for x in range(x0, x1 + 1):
                n = noise(x, y, seed)
                t = base + (1 if n < 24 else -1 if n > 86 and base > 1 else 0)
                self.put(x, y, WOOD[max(1, min(4, t + dark))])

    def outline(self, c=OUT):
        edge = set()
        for (x, y) in self.p:
            for at in ((x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)):
                if at not in self.p:
                    edge.add(at)
        for x, y in edge:
            self.put(x, y, c)

    def dim(self, k):
        for at, (r, g, b, a) in self.p.items():
            self.p[at] = (int(r * k), int(g * k), int(b * k), a)

    def transposed(self):
        other = Canvas()
        for (x, y), c in self.p.items():
            other.put(y, x, c)
        return other

    def spark(self, x, y):
        """A burning fuse end, drawn over the outline so it glows."""
        self.dots(SPARK[1], (x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1))
        self.dots(SPARK[2], (x + 1, y - 1), (x - 1, y + 1))
        self.dots(SPARK[0], (x, y), (x + 1, y + 1))

    def image(self):
        im = Image.new('RGBA', (SIZE, SIZE))
        for at, c in self.p.items():
            im.putpixel(at, c)
        return im


def stirring_rod():
    c = Canvas()
    c.line(11, 26, 20, 8, GLASS[1])
    for (x, y) in list(c.p):
        if 11 < y < 23 and (x + y) % 5:
            c.put(x, y, GLASS[0])
    c.dots(GLASS[2], (11, 26), (20, 8))
    c.outline(GLASS_EDGE)
    return c


def thunderclap(lit=False):
    c = Canvas()
    c.ball(16, 19, 8.2, 7.6, CLAY)
    # a scored band round the belly and a thrown foot
    c.darker(CLAY, *[(x, 17) for x in range(8, 25)])
    c.darker(CLAY, *[(x, 26) for x in range(11, 22)])
    c.rect(13, 10, 19, 11, CLAY[2])
    c.dots(CLAY[1], (13, 10), (14, 10), (14, 11))
    c.dots(CLAY[3], (18, 10), (19, 10), (19, 11), (18, 11))
    c.rect(12, 8, 20, 9, CLAY[1])
    c.dots(CLAY[0], (12, 8), (13, 8), (14, 8), (15, 8))
    c.dots(CLAY[3], (18, 9), (19, 9), (20, 9), (20, 8))
    # the pitch seal and the rope wick through it
    c.dots(IRON[4], (15, 8), (16, 8), (17, 8))
    c.dots(ROPE[1], (16, 7), (17, 5))
    c.dots(ROPE[0], (16, 6), (18, 4))
    c.outline()
    if lit:
        c.spark(19, 3)
    return c


def grenado(lit=False):
    c = Canvas()
    c.ball(16, 19.5, 7.6, 7.6, CAST)
    c.dots(IRON[0], (12, 15), (13, 14))
    c.dots((189, 189, 189), (12, 14))
    # the casting seam
    c.darker(CAST, *[(x, 20) for x in range(9, 24, 2)])
    # the wooden fuse plug driven into the filling hole
    c.rect(14, 8, 18, 12, WOOD[2])
    c.rect(14, 8, 14, 12, WOOD[1])
    c.rect(17, 8, 18, 12, WOOD[3])
    c.rect(14, 8, 18, 8, WOOD[1])
    c.dots(WOOD[0], (14, 8), (15, 8))
    c.dots(WOOD[4], (18, 11), (18, 12), (16, 8))
    c.dots(ROPE[1], (16, 7))
    c.dots(ROPE[0], (16, 6))
    c.outline()
    if lit:
        c.spark(17, 5)
    return c


def petard_upright():
    """The bell mouth-down on its plank, the fuse at the breech on top."""
    c = Canvas()
    half = {12: 3, 13: 4, 14: 4, 15: 5, 16: 5, 17: 5, 18: 6, 19: 6, 20: 6,
            21: 7, 22: 8, 23: 8}
    for y, hw in half.items():
        shift = 1 if y in (16, 22) else 0
        c.column_shade(y, 16 - hw, 15 + hw, IRON, shift=shift)
    c.column_shade(11, 14, 17, IRON, shift=1)
    # breech knob with the touch hole, and the lugs the plank is bound to
    c.rect(15, 9, 16, 10, IRON[2])
    c.dots(IRON[1], (15, 9))
    c.dots(IRON[1], (8, 22), (23, 22))
    c.dots(ROPE[1], (17, 8), (19, 7))
    c.dots(ROPE[0], (18, 7))
    # the plank
    c.planks(5, 24, 26, 27, seed=3)
    c.rect(5, 24, 26, 24, WOOD[1])
    c.dots(WOOD[0], *[(x, 24) for x in range(6, 26, 3)])
    c.rect(5, 27, 26, 27, WOOD[4])
    for x in (7, 24):
        c.dots(IRON[1], (x, 25))
        c.dots(IRON[2], (x, 26))
    return c


def petard(placed=False):
    c = petard_upright()
    if placed:
        c.dim(0.82)
        c.outline()
        c.spark(20, 6)
        return c
    c = c.transposed()
    c.outline()
    return c


def satchel(lit=False):
    c = Canvas()
    x0, x1, y0, y1 = 6, 23, 14, 26
    c.rect(x0, y0, x1, y1, OLIVE[2])
    c.rect(x0, y0, x0, y1, OLIVE[1])
    c.rect(x1 - 1, y0, x1, y1, OLIVE[3])
    c.rect(x0, y1 - 1, x1, y1, OLIVE[3])
    c.rect(x0 + 2, y1, x1, y1, OLIVE[4])
    for x in range(x0 + 1, x1 - 1):
        for y in range(21, y1 - 1):
            if noise(x, y, 5) < 14:
                c.put(x, y, OLIVE[3])
    # the flap
    c.rect(x0, y0, x1, 19, OLIVE[1])
    c.rect(x0, y0, x1, y0, OLIVE[0])
    c.rect(x1 - 1, y0 + 1, x1, 19, OLIVE[2])
    c.rect(x0 + 1, 20, x1 - 1, 20, OLIVE[5])
    c.dots(OLIVE[3], (x0, 19), (x1, 19))
    for x in range(x0 + 1, x1, 2):
        c.put(x, 18, OLIVE[3])
    # two leather closing straps with brass buckles
    for x in (10, 18):
        c.rect(x, 16, x + 1, 23, WOOD[1])
        c.rect(x + 1, 16, x + 1, 23, WOOD[3])
        c.dots(BRASS[1], (x, 21))
        c.dots(BRASS[3], (x + 1, 21))
        c.dots(WOOD[4], (x, 24), (x + 1, 24))
    for at in ((x0, y0), (x1, y0), (x0, y1), (x1, y1)):
        c.cut(*at)
    # the shoulder strap
    strap = [(8, 13), (8, 12), (8, 11), (9, 10), (10, 9), (11, 8), (12, 8), (13, 8),
             (14, 8), (15, 8), (16, 8), (17, 8), (18, 8), (19, 9), (20, 10), (21, 11),
             (21, 12), (21, 13)]
    for i, at in enumerate(strap):
        c.put(at[0], at[1], OLIVE[3] if i < 9 else OLIVE[4])
    # the fuse cord out from under the flap
    c.dots(ROPE[1], (24, 18), (25, 17), (26, 15))
    c.dots(ROPE[0], (26, 16), (27, 14))
    c.outline()
    if lit:
        c.spark(28, 13)
    return c


def bangalore(lit=False):
    c = Canvas()
    tube = {29: 1, 30: 0, 31: 1, 32: 3, 33: 5}
    collar = {28: 3, 29: 2, 30: 1, 31: 3, 32: 4, 33: 5, 34: 6}
    for y in range(SIZE):
        for x in range(SIZE):
            s, u = x + y, x - y
            if -18 <= u <= 17 and s in tube:
                t = tube[s]
                if u in (-1, 0):           # the seam where two lengths screw up
                    t = min(t + 2, 6)
                c.put(x, y, STEEL[t])
            elif 18 <= u <= 20 and s in collar:
                c.put(x, y, STEEL[collar[s]])      # the nose cap
            elif u == 21 and 29 <= s <= 33:
                c.put(x, y, STEEL[collar[s]])
            elif u == 22 and 30 <= s <= 32:
                c.put(x, y, STEEL[4])
            elif -21 <= u <= -19 and s in collar:
                c.put(x, y, STEEL[collar[s]])      # the tail socket
            elif u == -22 and 29 <= s <= 33:
                c.put(x, y, STEEL[6] if 30 <= s <= 32 else STEEL[4])
    c.dots(ROPE[1], (4, 27))
    c.dots(ROPE[0], (3, 28))
    c.outline()
    if lit:
        c.spark(2, 29)
    return c


def shaped_charge(lit=False):
    c = Canvas()
    # the igniter neck
    c.rect(15, 5, 16, 8, IRON[2])
    c.rect(15, 5, 15, 8, IRON[1])
    c.rect(14, 4, 17, 4, IRON[2])
    c.dots(IRON[0], (14, 4), (15, 4))
    c.dots(IRON[3], (17, 4), (16, 8))
    # the cone
    for y in range(9, 21):
        hw = 2 + int((y - 9) * 0.6)
        c.column_shade(y, 16 - hw, 15 + hw, STEEL, tones=(2, 0, 1, 3, 5))
    # the base ring
    c.column_shade(21, 7, 24, STEEL, tones=(1, 0, 0, 2, 4))
    c.column_shade(22, 7, 24, STEEL, tones=(3, 1, 2, 4, 5))
    c.rect(7, 23, 24, 23, STEEL[5])
    c.dots(STEEL[6], (22, 23), (23, 23), (24, 23))
    for x in (10, 15, 20):
        c.put(x, 22, STEEL[6])
    # three short legs
    c.dots(STEEL[3], (8, 24), (8, 25), (7, 26), (7, 27), (23, 24), (23, 25))
    c.dots(STEEL[5], (24, 26), (24, 27), (15, 24), (15, 25), (15, 26), (16, 24),
           (16, 25), (16, 26))
    c.dots(STEEL[4], (6, 28), (7, 28), (24, 28), (25, 28), (15, 27), (16, 27))
    c.outline()
    if lit:
        c.rect(14, 4, 17, 4, RED[1])
        c.dots(RED[0], (15, 4))
        c.dots(RED[2], (17, 4), (15, 5), (16, 5))
        c.dots(RED[2], (15, 3), (16, 3))
        c.dots(RED[1], (15, 2))
    return c


def c4_wrapper():
    c = Canvas()
    x0, x1, y0, y1 = 5, 26, 11, 22
    c.rect(x0, y0, x1, y1, PLASTIC[1])
    c.rect(x0, y0, x1, y0, PLASTIC[0])
    c.rect(x0, y1 - 1, x1, y1, PLASTIC[3])
    c.rect(x1, y0 + 1, x1, y1, PLASTIC[3])
    c.rect(x0 + 3, y1, x1, y1, PLASTIC[4])
    # slack folds of an empty sleeve
    c.line(10, 12, 13, 20, PLASTIC[2])
    c.line(11, 12, 14, 20, PLASTIC[0])
    c.line(15, 20, 16, 21, PLASTIC[3])
    c.line(8, 19, 11, 20, PLASTIC[2])
    c.dots(PLASTIC[0], (7, 13), (8, 13), (24, 20))
    # the open mouth at the left end
    c.rect(x0, 13, x0, 20, PLASTIC[4])
    c.rect(x0 + 1, 14, x0 + 1, 19, PLASTIC[3])
    c.dots(BLACK[2], (x0, 15), (x0, 16), (x0, 17), (x0, 18))
    # stencil marks
    c.dots(YELLOW, (8, 15), (9, 15), (8, 17), (9, 17), (10, 17))
    # the timer pocket, empty
    c.rect(17, 13, 24, 19, PLASTIC[3])
    c.rect(18, 14, 23, 18, BLACK[2])
    c.rect(18, 14, 23, 14, BLACK[1])
    c.rect(17, 13, 24, 13, PLASTIC[0])
    c.dots(PLASTIC[4], (17, 19), (24, 19), (24, 18), (24, 17))
    c.dots(BLACK[0], (19, 15))
    c.dots(PLASTIC[2], (17, 15), (17, 17), (20, 19), (22, 19))
    for at in ((x0, y0), (x1, y0), (x0, y1), (x1, y1)):
        c.cut(*at)
    c.outline()
    return c


def blasting_cap(filled=False):
    c = Canvas()
    rows = {14: 1, 15: 0, 16: 1, 17: 2, 18: 3}
    for y, t in rows.items():
        c.rect(8, y, 23, y, COPPER[t])
    c.cut(8, 14)
    c.cut(8, 18)
    c.rect(8, 15, 8, 17, COPPER[3])
    c.dots(COPPER[0], (10, 14), (11, 14), (12, 14))
    # the open end
    c.rect(22, 15, 23, 17, HOLLOW[0])
    c.dots(HOLLOW[1], (22, 16), (22, 17), (23, 17))
    c.rect(24, 15, 24, 17, COPPER[2])
    c.dots(COPPER[1], (24, 15))
    if filled:
        c.rect(22, 15, 23, 17, COMPOUND[1])
        c.dots(COMPOUND[0], (22, 15), (23, 15), (23, 16))
        # the crimp pinches the tube behind the charge
        for x in (17, 18):
            c.cut(x, 14)
            c.cut(x, 18)
            c.put(x, 15, COPPER[2])
            c.put(x, 16, COPPER[3])
            c.put(x, 17, COPPER[4])
        c.dots(COPPER[0], (19, 14), (16, 15))
    c.outline()
    return c


def time_fuse():
    c = Canvas()
    c.ball(16, 18, 8.3, 8.3, BRASS)
    for y in range(SIZE):
        for x in range(SIZE):
            d = math.hypot(x - 16, y - 18)
            if d <= 5.3:
                c.put(x, y, DIAL[1] if (x - 16) + (y - 18) > 4 else DIAL[0])
            elif d <= 6.3:
                c.put(x, y, BRASS[3] if (x - 16) + (y - 18) < 0 else BRASS[4])
    # the hours, the setting hand and the red running hand
    c.dots(IRON[3], (16, 13), (16, 23), (11, 18), (21, 18))
    c.dots(IRON[1], (19, 14), (20, 21), (12, 21), (13, 14))
    c.line(16, 18, 18, 15, OUT)
    c.dots(RED[2], (15, 19), (14, 20), (13, 20))
    c.dots(OUT, (16, 18))
    # the knurled winding crown
    c.rect(15, 9, 17, 9, BRASS[3])
    for x in range(14, 19):
        c.put(x, 7, BRASS[0] if x % 2 == 0 else BRASS[2])
        c.put(x, 8, BRASS[1] if x % 2 == 0 else BRASS[3])
    # the socket the fuse cord fits
    c.rect(15, 27, 17, 28, BRASS[3])
    c.dots(BRASS[1], (15, 27))
    c.dots(BRASS[4], (17, 28), (16, 28))
    c.outline()
    return c


def blasting_machine(active=False):
    c = Canvas()
    x0, x1 = 5, 19
    # the lid, seen a little from above
    c.rect(x0, 15, x1, 16, WOOD[1])
    c.rect(x0, 15, x1, 15, WOOD[0])
    c.dots(WOOD[1], (9, 15), (13, 15), (17, 15))
    c.rect(x0, 17, x1, 17, WOOD[4])
    c.planks(x0, 18, x1, 27, seed=7)
    c.rect(x0, 27, x1, 27, WOOD[4])
    # iron corner straps and the maker's brass plate
    for x, t in ((x0, 1), (x1, 2)):
        c.rect(x, 15, x, 27, IRON[t])
        c.dots(IRON[0], (x, 16), (x, 26))
    c.rect(9, 21, 14, 23, BRASS[1])
    c.rect(9, 21, 14, 21, BRASS[0])
    c.dots(BRASS[3], (10, 22), (11, 22), (13, 22), (14, 23), (9, 23))
    # the plunger: collar, rack shaft and wooden T handle
    c.rect(10, 14, 13, 14, IRON[2])
    c.dots(IRON[0], (10, 14))
    top = 10 if active else 5
    c.rect(11, top + 2, 12, 13, STEEL[2])
    c.rect(12, top + 2, 12, 13, STEEL[5])
    for y in range(top + 3, 14, 2):
        c.put(11, y, STEEL[0])
    c.rect(7, top, 16, top + 1, WOOD[2])
    c.rect(7, top, 16, top, WOOD[0])
    c.dots(WOOD[4], (7, top + 1), (16, top + 1), (16, top))
    c.dots(WOOD[1], (7, top))
    # two brass terminals and the firing wire to its reel
    c.dots(BRASS[1], (16, 14), (18, 14))
    c.dots(BRASS[0], (16, 13), (18, 13))
    c.dots(COPPER[2], (19, 13), (20, 13), (21, 14), (22, 15), (23, 16), (24, 17), (25, 17))
    # the reel: two iron cheeks with the wire wound between them
    for x, t in ((22, 1), (28, 2)):
        c.rect(x, 18, x, 26, IRON[t])
        c.dots(IRON[0], (x, 18))
        c.dots(IRON[3], (x, 26))
    for y in range(19, 26):
        c.rect(23, y, 27, y, COPPER[1] if y % 2 else COPPER[2])
        c.put(23, y, COPPER[0] if y % 2 else COPPER[1])
        c.put(27, y, COPPER[3])
    c.dots(COPPER[2], (25, 18))
    c.outline()
    return c


def radio_detonator(active=False):
    c = Canvas()
    x0, x1, y0, y1 = 11, 20, 12, 27
    c.rect(x0, y0, x1, y1, OLIVE[2])
    c.rect(x0, y0, x0, y1, OLIVE[1])
    c.rect(x0, y0, x1, y0, OLIVE[0])
    c.rect(x1 - 1, y0 + 1, x1, y1, OLIVE[4])
    c.rect(x0 + 1, y1, x1, y1, OLIVE[5])
    for at in ((x0, y0), (x1, y0), (x0, y1), (x1, y1)):
        c.cut(*at)
    # the black face plate and the firing button
    c.rect(13, 14, 18, 19, BLACK[2])
    c.rect(13, 14, 18, 14, BLACK[1])
    c.rect(13, 14, 13, 19, BLACK[1])
    c.dots(YELLOW, (14, 19), (15, 19), (17, 19))
    if active:
        c.rect(14, 15, 17, 18, RED[2])
        c.rect(15, 16, 16, 17, RED[1])
        c.dots(RED[1], (15, 15), (16, 15), (14, 16), (14, 17), (17, 16))
        c.dots(RED[0], (15, 16))
    else:
        c.rect(15, 16, 16, 17, RED[4])
        c.dots(RED[3], (15, 16))
    # grip ribs
    for y in (21, 23, 25):
        c.rect(13, y, 18, y, OLIVE[4])
        c.rect(13, y + 1, 17, y + 1, OLIVE[1])
    # the whip antenna
    c.rect(17, 10, 18, 11, STEEL[5])
    c.dots(STEEL[3], (17, 10))
    for y in range(4, 10):
        c.put(18, y, STEEL[3] if y % 2 else STEEL[1])
    c.put(18, 3, STEEL[0])
    c.outline()
    return c


STRAPS = (3, 9, 21, 27)      # left column of each two-pixel iron strap


def magazine_body(c):
    """The chest below the lid line: rows 15 to 30."""
    c.rect(2, 15, 29, 30, OUT)
    c.rect(3, 15, 28, 15, IRON[0])
    c.rect(3, 16, 28, 16, IRON[1])
    c.planks(3, 18, 28, 27, seed=11)
    c.rect(3, 28, 28, 28, OUT)
    c.rect(3, 29, 28, 29, IRON[2])
    for x in STRAPS:
        c.rect(x - 1, 17, x + 2, 28, OUT)
        c.rect(x, 18, x, 28, IRON[1])
        c.rect(x + 1, 18, x + 1, 28, IRON[2])
        c.dots(IRON[0], (x, 19), (x, 26))
        c.dots(IRON[1], (x, 29), (x + 1, 29))
    # the lock plate with its keyhole
    c.rect(13, 17, 18, 23, OUT)
    c.rect(14, 18, 17, 22, IRON[1])
    c.rect(14, 18, 17, 18, IRON[0])
    c.rect(17, 19, 17, 22, IRON[2])
    c.rect(15, 20, 16, 21, OUT)
    c.dots(OUT, (15, 22))


def powder_magazine(opened=False):
    c = Canvas()
    if not opened:
        c.rect(2, 7, 29, 14, OUT)
        c.planks(3, 8, 28, 12, seed=13)
        c.rect(3, 8, 28, 8, WOOD[1])
        for x in range(4, 28, 3):
            if noise(x, 8, 2) < 60:
                c.put(x, 8, WOOD[0])
        c.rect(3, 14, 28, 14, IRON[2])
        for x in STRAPS:
            c.rect(x - 1, 8, x + 2, 13, OUT)
            c.rect(x, 8, x, 13, IRON[1])
            c.rect(x + 1, 8, x + 1, 13, IRON[2])
            c.dots(IRON[0], (x, 8), (x, 11))
        magazine_body(c)
        # the hasp down from the lid over the lock plate
        c.rect(14, 13, 17, 17, OUT)
        c.rect(15, 13, 16, 17, IRON[1])
        c.dots(IRON[0], (15, 13), (15, 14))
        c.dots(IRON[2], (16, 16), (16, 17))
        return c
    # the lid stands open at the back, its underside to the viewer
    c.rect(2, 2, 29, 14, OUT)
    c.rect(3, 3, 28, 3, IRON[2])
    c.planks(3, 4, 28, 9, seed=17, dark=1)
    c.rect(3, 10, 28, 10, IRON[3])
    for x in STRAPS:
        c.rect(x, 4, x, 9, IRON[2])
        c.rect(x + 1, 4, x + 1, 9, IRON[3])
    c.dots(IRON[1], (15, 9), (16, 9))
    # the empty inside
    c.rect(3, 11, 28, 11, WOOD[4])
    c.rect(3, 12, 28, 12, HOLLOW[0])
    c.rect(3, 13, 28, 14, HOLLOW[1])
    magazine_body(c)
    return c


def build():
    """{state: image}, in sheet order."""
    states = {
        'stirring_rod': stirring_rod(),
        'thunderclap': thunderclap(),
        'thunderclap_lit': thunderclap(True),
        'grenado': grenado(),
        'grenado_lit': grenado(True),
        'petard': petard(),
        'petard_placed': petard(True),
        'satchel': satchel(),
        'satchel_lit': satchel(True),
        'bangalore': bangalore(),
        'bangalore_lit': bangalore(True),
        'shaped_charge': shaped_charge(),
        'shaped_charge_lit': shaped_charge(True),
        'c4_wrapper': c4_wrapper(),
        'blasting_cap': blasting_cap(),
        'blasting_cap_filled': blasting_cap(True),
        'time_fuse': time_fuse(),
        'blasting_machine': blasting_machine(),
        'blasting_machine_active': blasting_machine(True),
        'radio_detonator': radio_detonator(),
        'radio_detonator_active': radio_detonator(True),
        'powder_magazine': powder_magazine(),
        'powder_magazine_open': powder_magazine(True),
    }
    return {name: c.image() for name, c in states.items()}


def render(states):
    cols = math.ceil(math.sqrt(len(states)))
    sheet = Image.new('RGBA', (cols * SIZE, math.ceil(len(states) / cols) * SIZE))
    text = '# BEGIN DMI\nversion = 4.0\n\twidth = %d\n\theight = %d\n' % (SIZE, SIZE)
    for i, (name, im) in enumerate(states.items()):
        sheet.paste(im, ((i % cols) * SIZE, (i // cols) * SIZE))
        text += 'state = "%s"\n\tdirs = 1\n\tframes = 1\n' % name
    return sheet, text + '# END DMI\n'


def write_dmi(path, states):
    from PIL import PngImagePlugin
    sheet, text = render(states)
    meta = PngImagePlugin.PngInfo()
    meta.add_text('Description', text, zip=True)
    sheet.save(path, format='PNG', pnginfo=meta, optimize=True)


def check(path, states):
    sheet, text = render(states)
    if not Path(path).is_file():
        return ['%s is missing' % path]
    with Image.open(path) as im:
        have_text = im.info.get('Description', '')
        have = im.convert('RGBA')
    problems = []
    if have_text != text:
        problems.append('state metadata differs')
    if have.size != sheet.size or have.tobytes() != sheet.tobytes():
        problems.append('pixels differ')
    for name, im in states.items():
        if not im.getbbox():
            problems.append('%s is empty' % name)
    return problems


def write_preview(path, states, scale=4, wide=6):
    cell = SIZE * scale
    pad, label = 8, 14
    names = list(states)
    rows = math.ceil(len(names) / wide)
    strip = pad + SIZE + pad
    sheet = Image.new('RGBA', (pad + wide * (cell + pad),
                               pad + rows * (cell + label + pad) + strip),
                      (112, 112, 112, 255))
    draw = ImageDraw.Draw(sheet)
    for i, name in enumerate(names):
        x = pad + (i % wide) * (cell + pad)
        y = pad + (i // wide) * (cell + label + pad)
        tile = Image.new('RGBA', (SIZE, SIZE), (128, 128, 128, 255))
        tile.alpha_composite(states[name])
        sheet.paste(tile.resize((cell, cell), Image.NEAREST), (x, y))
        draw.text((x, y + cell + 1), name, fill=(245, 245, 245, 255))
    # every state again at game size
    y = pad + rows * (cell + label + pad)
    for i, name in enumerate(names):
        tile = Image.new('RGBA', (SIZE, SIZE), (128, 128, 128, 255))
        tile.alpha_composite(states[name])
        sheet.paste(tile, (pad + i * (SIZE + 1), y))
    sheet.save(path)


def main():
    states = build()
    if '--check' in sys.argv:
        problems = check(DMI, states)
        for p in problems:
            print('explosives_chemistry.dmi: ' + p)
        if problems:
            sys.exit(1)
        print('explosives_chemistry.dmi matches (%d states)' % len(states))
    else:
        write_dmi(DMI, states)
        print('wrote %s (%d states)' % (DMI, len(states)))
    if '--preview' in sys.argv[1:-1]:
        write_preview(sys.argv[sys.argv.index('--preview') + 1], states)


if __name__ == '__main__':
    main()
