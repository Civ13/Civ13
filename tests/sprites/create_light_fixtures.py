"""Period light fixtures: ceiling, wall, floor and table lights for every epoch.

Writes icons/obj/light_fixtures.dmi. Every pixel is placed by this script from
the fixed palettes below (Pillow only); no external or generated artwork. The
candle wax and flame colours follow icons/obj/candle.dmi, the outline and the
stone/fat tones follow icons/obj/fat_lights.dmi.

State names: "X" is unlit with candles or oil in it, "X_on" is lit (a short
flicker loop with a warm glow), "X_empty" is a candle holder with no candles.

  ceiling (1 dir, all pixels in the top rows so a person below stays clickable)
    hanging_fat_lamp, hanging_bronze_lamp, candle_wheel, crystal_chandelier
  wall (4 dirs in BYOND order S, N, E, W; the dir is the side the wall is on)
    wall_oil_lamp, candle_sconce, mirror_sconce
  floor (1 dir)
    bronze_lampstand, pricket_stand, floor_candelabrum
  table / handheld (1 dir)
    clay_oil_lamp, rushlight, candlestick, brass_candelabrum

Run with Pillow to rebuild the sheet. `--check` verifies the committed sheet,
`--preview <png>` writes an enlarged labelled review sheet. Released under
Civ13 AGPL-3.0.
"""
import math
import struct
import sys
import zlib
from pathlib import Path
from PIL import Image, ImageDraw, ImageOps, PngImagePlugin

ROOT = Path(__file__).resolve().parents[2]
SHEET = ROOT / 'icons' / 'obj' / 'light_fixtures.dmi'

SIZE = 32
FRAMES = 3             # frames in a lit state
DELAY = 3              # deciseconds per frame
CEILING_ROWS = 13      # ceiling lights stay inside rows 0..12

OUT = (40, 30, 32)
# dark, mid, light, highlight
STONE = [(78, 74, 72), (112, 108, 104), (146, 142, 136), (180, 176, 168)]
BRONZE = [(96, 62, 30), (150, 100, 44), (196, 146, 70), (234, 198, 122)]
IRON = [(48, 48, 56), (72, 72, 82), (104, 104, 116), (146, 146, 160)]
BRASS = [(126, 90, 24), (186, 142, 40), (228, 188, 72), (255, 234, 144)]
CLAY = [(122, 60, 38), (170, 88, 54), (204, 122, 80), (230, 160, 114)]
WOOD = [(88, 58, 34), (124, 86, 52), (156, 114, 72), (182, 142, 96)]
FIBRE = [(108, 82, 54), (146, 122, 84), (170, 148, 108)]
FAT = [(214, 198, 146), (236, 224, 180)]
MOSS = (70, 92, 48)
RUSH = [(170, 156, 100), (208, 198, 142)]
WAX = [(214, 194, 152), (238, 224, 190), (250, 244, 214)]   # shade, body, light
WICK = (71, 71, 71)
HOLE = (58, 30, 24)
GLASS = (196, 224, 240, 150)
GLASS_DIM = (176, 208, 228, 70)
DROP = [(150, 190, 214, 235), (204, 230, 244, 235), (255, 255, 255, 255)]
MIRROR = [(132, 156, 190), (176, 200, 226), (226, 238, 250)]
CORE, LYEL, YEL, ORG = (255, 244, 196), (255, 231, 145), (255, 220, 94), (250, 170, 60)
BLUE = (145, 197, 255)
GLOW = (255, 196, 96)
FLICKER = [1.0, 0.78, 0.9]


def X(d, s):
    """Column d steps (1 = nearest) right (s > 0) or left of the tile centre."""
    return 15 + d if s > 0 else 16 - d


class Art:
    def __init__(self, mode, frame):
        self.on = mode == 'on'
        self.candles = mode != 'empty'
        self.frame = frame
        self.px = {}
        self.hot = set()       # flame pixels, never tinted
        self.flames = []       # (x, y, radius, alpha)
        self.drops = []

    # ---- primitives
    def p(self, x, y, c):
        if 0 <= x < SIZE and 0 <= y < SIZE and c is not None:
            self.px[x, y] = c if len(c) == 4 else c + (255,)

    def h(self, x0, x1, y, c):
        for x in range(min(x0, x1), max(x0, x1) + 1):
            self.p(x, y, c)

    def v(self, x, y0, y1, c):
        for y in range(y0, y1 + 1):
            self.p(x, y, c)

    def sym(self, d, y, c):
        self.p(X(d, 1), y, c)
        self.p(X(d, -1), y, c)

    def symh(self, d0, d1, y, c):
        for d in range(d0, d1 + 1):
            self.sym(d, y, c)

    def shaded(self, x0, x1, y, pal, base=1):
        """A row lit from the upper left: lighter left end, darker right end."""
        n = x1 - x0 + 1
        for i in range(n):
            t = i / max(1, n - 1)
            k = base + (1 if t < 0.3 else -1 if t > 0.72 else 0)
            self.p(x0 + i, y, pal[max(0, min(len(pal) - 1, k))])

    def line(self, x0, y0, x1, y1, colours):
        """Bresenham line cycling through `colours` (a chain or a cord)."""
        if isinstance(colours, tuple):
            colours = [colours]
        dx, dy = abs(x1 - x0), -abs(y1 - y0)
        sx, sy = (1 if x0 < x1 else -1), (1 if y0 < y1 else -1)
        err, i = dx + dy, 0
        while True:
            self.p(x0, y0, colours[i % len(colours)])
            i += 1
            if (x0, y0) == (x1, y1):
                return
            e2 = 2 * err
            if e2 >= dy:
                err += dy
                x0 += sx
            if e2 <= dx:
                err += dx
                y0 += sy

    def zigzag(self, y0, y1, colours):
        """A chain hanging down the middle of the tile."""
        for y in range(y0, y1 + 1):
            self.p(15 + (y & 1), y, colours[y & 1])

    def outline(self, colour=OUT):
        solid = [k for k, c in self.px.items() if c[3] == 255]
        for x, y in solid:
            for nx, ny in ((x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)):
                if (nx, ny) not in self.px:
                    self.p(nx, ny, colour)

    # ---- candles and flames
    def candle(self, x, y0, y1, w=1):
        if w == 1:
            self.v(x, y0, y1, WAX[1])
            self.p(x, y0, WAX[2])
        else:
            self.v(x, y0, y1, WAX[2])
            self.v(x + 1, y0, y1, WAX[0])
            self.p(x, y1, WAX[1])
            if not self.on:
                self.p(x, y0 - 1, WICK)

    def flame(self, x, y, big=False):
        """A flame whose lowest row is y; `big` is two pixels wide from x."""
        ph = (self.frame + len(self.flames)) % FRAMES
        if big:
            rows = [
                [(LYEL, CORE), (CORE, YEL), (YEL, None)],
                [(LYEL, CORE), (CORE, YEL), (YEL, YEL), (None, ORG)],
                [(CORE, LYEL), (YEL, CORE), (None, YEL)],
            ][ph]
            for i, (a, b) in enumerate(rows):
                for j, c in enumerate((a, b)):
                    if c:
                        self.p(x + j, y - i, c)
                        self.hot.add((x + j, y - i))
            self.flames.append((x + 0.5, y - 1.0, 4.2, 96))
        else:
            rows = [[CORE, YEL], [CORE, YEL, ORG], [YEL, ORG]][ph]
            for i, c in enumerate(rows):
                self.p(x, y - i, c)
                self.hot.add((x, y - i))
            self.flames.append((x, y - 0.5, 3.0, 104))

    def light(self, x, y0, y1, w=1, spike=None):
        """A candle standing on row y1 + 1, its flame, or the bare spike."""
        if not self.candles:
            if spike:
                self.v(x, y1 - 1, y1, spike)
            return
        self.candle(x, y0, y1, w)
        if self.on:
            self.flame(x, y0 - 1, big=(w == 2))

    def oil_flame(self, x, y, big=False, wick=WICK):
        """An oil lamp's wick at (x, y), or its flame standing on that pixel."""
        if self.on:
            self.flame(x, y, big)
        else:
            self.p(x, y, wick)
            if big:
                self.p(x + 1, y, wick)

    def drop(self, x, y0, y1):
        """A hanging glass drop; lit, the drops take turns to sparkle."""
        self.v(x, y0, y1, DROP[1])
        self.p(x, y1, DROP[0])
        if self.on and (len(self.drops) + self.frame) % 3 == 0:
            self.p(x, y0 if y1 > y0 else y1, DROP[2])
        self.drops.append((x, y0))

    # ---- finish
    def image(self, max_row=SIZE - 1):
        im = Image.new('RGBA', (SIZE, SIZE))
        out = im.load()
        flick = FLICKER[self.frame]
        for (x, y), c in self.px.items():
            if y > max_row:
                raise ValueError('pixel below row %d' % max_row)
            out[x, y] = c
        if not self.flames:
            return im
        for y in range(max_row + 1):
            for x in range(SIZE):
                if (x, y) in self.hot:
                    continue
                best = 0.0
                for fx, fy, r, alpha in self.flames:
                    d = math.hypot(x - fx, (y - fy) * 1.15)
                    c = self.px.get((x, y))
                    if c is None:
                        if d < r:
                            best = max(best, alpha * flick * (1 - d / r) ** 1.4)
                    elif d < r + 2.0:
                        best = max(best, 0.42 * flick * (1 - d / (r + 2.0)))
                c = self.px.get((x, y))
                if c is None:
                    if best >= 10:
                        out[x, y] = GLOW + (int(best),)
                elif best > 0.03 and c[:3] != OUT and c[:3] not in WAX:
                    out[x, y] = tuple(int(round(v + (g - v) * best)) for v, g in zip(c[:3], GLOW)) + (c[3],)
        return im


# ------------------------------------------------------------------ ceiling

def hanging_fat_lamp(a):
    """Stone Age: a hollowed stone dish of fat with a moss wick, on a fibre cord."""
    a.symh(1, 6, 7, STONE[2])
    a.symh(1, 6, 8, STONE[1])
    a.symh(1, 5, 9, STONE[1])
    a.symh(1, 3, 10, STONE[0])
    a.h(10, 13, 7, STONE[3])
    a.h(11, 13, 8, STONE[2])
    a.h(18, 21, 8, STONE[0])
    a.h(17, 20, 9, STONE[0])
    a.p(14, 9, STONE[2])
    a.outline()
    a.h(13, 18, 6, FAT[1])
    a.p(13, 6, FAT[0])
    a.p(18, 6, FAT[0])
    a.p(15, 0, FIBRE[2])
    a.p(16, 0, FIBRE[0])
    for i in range(6):
        a.p(X(i + 1, -1), i + 1, FIBRE[2 if i % 2 else 1])
        a.p(X(i + 1, 1), i + 1, FIBRE[0 if i % 2 else 1])
    a.oil_flame(15, 5, big=True, wick=MOSS)


def hanging_bronze_lamp(a):
    """Classical: a three-spouted bronze oil lamp on three thin chains."""
    a.shaded(10, 21, 7, BRONZE, 2)
    a.shaded(10, 21, 8, BRONZE, 1)
    a.shaded(11, 20, 9, BRONZE, 1)
    a.h(13, 18, 10, BRONZE[0])
    for s in (-1, 1):                      # the side spouts
        a.h(X(7, s), X(9, s), 7, BRONZE[2 if s < 0 else 1])
        a.h(X(7, s), X(8, s), 8, BRONZE[1 if s < 0 else 0])
    a.h(14, 17, 9, BRONZE[3])              # the spout that points at the viewer
    a.h(15, 16, 10, BRONZE[2])
    a.outline()
    links = [BRONZE[2], BRONZE[0]]
    a.line(14, 0, 11, 6, links)
    a.line(17, 0, 20, 6, links)
    a.zigzag(0, 6, [BRONZE[3], BRONZE[1]])
    for s in (-1, 1):
        a.oil_flame(X(9, s), 6)
    a.oil_flame(15, 8)
    if not a.on:
        a.p(16, 8, WICK)


def candle_wheel(a):
    """Medieval: a dark iron hoop on chains with six candles on spikes."""
    a.h(9, 22, 8, IRON[0])                 # far side of the hoop
    a.h(6, 8, 9, IRON[1])
    a.h(23, 25, 9, IRON[0])
    a.shaded(7, 24, 10, IRON, 2)           # near side
    a.h(9, 12, 10, IRON[3])
    a.h(8, 23, 11, IRON[0])
    a.p(7, 11, OUT)
    a.p(24, 11, OUT)
    links = [IRON[2], IRON[0]]
    a.line(12, 0, 7, 8, links)
    a.line(19, 0, 24, 8, links)
    a.zigzag(0, 7, [IRON[3], IRON[1]])
    for x, foot in ((13, 8), (18, 8), (6, 9), (25, 9), (11, 10), (20, 10)):
        a.light(x, foot - 3, foot - 1, spike=IRON[3])


def crystal_chandelier(a):
    """Imperial: a brass chandelier with glass drops and twelve candles."""
    a.zigzag(0, 2, [BRASS[3], BRASS[1]])
    a.h(14, 17, 3, BRASS[2])               # crown
    a.p(15, 4, BRASS[2])
    a.p(16, 4, BRASS[0])
    for y in (6, 7, 8):                    # the turned body
        a.p(14, y, BRASS[2])
        a.p(15, y, BRASS[3])
        a.p(16, y, BRASS[1])
        a.p(17, y, BRASS[0])
    a.p(15, 9, BRASS[2])
    a.p(16, 9, BRASS[0])
    # the upper arms sweep up at their ends
    a.h(8, 23, 5, BRASS[1])
    a.h(14, 17, 5, BRASS[2])
    a.h(5, 7, 4, BRASS[1])
    a.h(24, 26, 4, BRASS[1])
    upper = [(5, 4), (9, 5), (13, 5), (18, 5), (22, 5), (26, 4)]
    lower = [(2, 10), (7, 10), (11, 10), (20, 10), (24, 10), (29, 10)]
    # the lower arms: a cup under each candle, swags of brass between them
    for x in (4, 5, 9, 22, 26, 27):
        a.p(x, 11, BRASS[1])
    a.h(13, 18, 11, BRASS[1])
    a.h(14, 17, 10, BRASS[2])
    for x, bar in lower:
        a.h(x - 1, x + 1, bar, BRASS[2])
    for x, bar in upper + lower:
        a.p(x, bar, BRASS[3])              # the candle cup
    # glass drops under both tiers and the finial
    for x, bar in upper:
        a.drop(x, bar + 1, bar + 2)
    for x, bar in lower:
        a.drop(x, bar + 1, bar + 2)
    for x in (15, 16):
        a.drop(x, 12, 12)
    for x, bar in upper + lower:
        a.light(x, bar - 2, bar - 1)


# --------------------------------------------------------------------- wall

def wall_oil_lamp(a, d):
    """Classical: a terracotta lamp on a small wooden shelf with an iron bracket."""
    if d == 'N':
        a.h(10, 21, 10, WOOD[2])
        a.h(10, 13, 10, WOOD[3])
        a.h(10, 21, 11, WOOD[0])
        a.h(14, 17, 12, IRON[1])
        a.h(15, 16, 13, IRON[0])
        a.h(12, 16, 6, CLAY[2])            # the lamp, spout to the right
        a.h(13, 14, 6, HOLE)
        a.shaded(11, 20, 7, CLAY, 2)
        a.shaded(11, 20, 8, CLAY, 1)
        a.h(12, 17, 9, CLAY[0])
        a.p(12, 7, CLAY[3])
        a.p(13, 7, CLAY[3])
        a.p(9, 6, CLAY[1])                 # handle
        a.p(10, 6, CLAY[1])
        a.p(9, 8, CLAY[0])
        a.p(10, 8, CLAY[1])
        a.p(8, 7, CLAY[1])
        a.outline()
        a.px.pop((9, 7), None)
        a.oil_flame(20, 6)
    elif d == 'S':
        a.h(11, 20, 28, WOOD[3])           # the shelf from above
        a.h(11, 20, 29, WOOD[2])
        a.h(11, 20, 30, WOOD[1])
        a.h(11, 20, 31, WOOD[0])
        a.h(13, 17, 27, CLAY[3])           # the lamp from above
        a.shaded(12, 20, 28, CLAY, 2)
        a.h(13, 17, 29, CLAY[1])
        a.h(14, 15, 28, HOLE)
        a.p(11, 28, CLAY[0])
        a.outline()
        a.oil_flame(20, 27)
    else:
        a.h(25, 31, 13, WOOD[2])
        a.h(25, 26, 13, WOOD[3])
        a.h(25, 31, 14, WOOD[0])
        for i in range(4):                 # the bracket
            a.p(28 + i, 15 + i, IRON[1])
        a.v(31, 15, 18, IRON[0])
        a.h(26, 29, 9, CLAY[2])            # the lamp, spout away from the wall
        a.p(27, 9, HOLE)
        a.shaded(23, 30, 10, CLAY, 2)
        a.shaded(24, 30, 11, CLAY, 1)
        a.h(26, 29, 12, CLAY[0])
        a.p(31, 10, CLAY[0])
        a.outline()
        a.oil_flame(23, 9)


def candle_sconce(a, d):
    """Medieval: a dark iron back plate with a drip cup and one candle."""
    if d == 'N':
        a.h(14, 17, 3, IRON[1])
        for y in range(4, 11):
            a.p(13, y, IRON[2])
            a.h(14, 17, y, IRON[1])
            a.p(18, y, IRON[0])
        a.h(14, 17, 11, IRON[0])
        a.h(15, 16, 12, IRON[0])
        a.p(14, 4, IRON[3])                # rivets
        a.p(17, 4, IRON[3])
        a.h(12, 19, 10, IRON[2])           # drip cup
        a.h(12, 14, 10, IRON[3])
        a.h(13, 18, 11, IRON[1])
        a.outline()
        a.light(15, 6, 9, w=2, spike=IRON[3])
    elif d == 'S':
        a.h(13, 18, 31, IRON[0])           # top edge of the plate
        a.h(13, 18, 30, IRON[2])
        a.h(15, 16, 29, IRON[1])           # the arm
        a.h(13, 18, 26, IRON[3])           # the cup from above
        a.h(12, 19, 27, IRON[2])
        a.h(14, 17, 27, IRON[0])
        a.h(13, 18, 28, IRON[1])
        a.outline()
        a.light(15, 24, 27, w=2, spike=IRON[3])
    else:
        a.v(30, 4, 13, IRON[2])
        a.v(31, 4, 13, IRON[0])
        a.p(30, 4, IRON[3])
        a.h(27, 29, 12, IRON[1])           # the arm
        a.p(29, 13, IRON[0])
        a.h(23, 28, 11, IRON[2])           # drip cup
        a.h(23, 24, 11, IRON[3])
        a.h(24, 27, 12, IRON[1])
        a.outline()
        a.light(25, 7, 10, w=2, spike=IRON[3])


def chimney(a, x, y0, y1):
    """A glass chimney three pixels wide around column x."""
    a.v(x - 1, y0, y1, GLASS)
    a.v(x + 1, y0, y1, GLASS)
    a.v(x, y0, y1, GLASS_DIM)
    a.p(x - 1, y0 + 1, (240, 250, 255, 210))


def mirror_sconce(a, d):
    """Imperial: a gilt sconce with an oval mirror and two candles in chimneys."""
    if d == 'N':
        half = {1: 2, 2: 3, 3: 4, 4: 4, 5: 4, 6: 4, 7: 4, 8: 3, 9: 2}
        for y, w in half.items():
            a.symh(1, w, y, MIRROR[1])
        for y, w in half.items():          # the gilt frame
            inner = min(half.get(y - 1, 0), half.get(y + 1, 0))
            for dd in range(1, w + 1):
                if dd == w or dd > inner:
                    a.p(X(dd, -1), y, BRASS[2 if y < 6 else 1])
                    a.p(X(dd, 1), y, BRASS[1 if y < 6 else 0])
        a.p(14, 3, MIRROR[2])
        a.p(15, 3, MIRROR[2])
        a.p(14, 4, MIRROR[2])
        a.p(13, 5, MIRROR[2])
        a.p(17, 6, MIRROR[0])
        a.p(18, 6, MIRROR[0])
        a.p(17, 7, MIRROR[0])
        a.p(16, 7, MIRROR[0])
        if a.on:
            a.p(15, 5, CORE)
            a.p(16, 5, LYEL)
            a.p(15, 6, LYEL)
        a.p(15, 1, BRASS[3])
        a.h(14, 17, 10, BRASS[1])          # boss and arms
        a.h(15, 16, 10, BRASS[3])
        a.symh(3, 7, 11, BRASS[1])
        a.symh(6, 8, 10, BRASS[2])
        a.sym(7, 10, BRASS[3])
        a.outline()
        for s in (-1, 1):
            chimney(a, X(7, s), 5, 9)
            a.light(X(7, s), 7, 9)
    elif d == 'S':
        a.h(12, 19, 31, BRASS[0])          # top of the mirror frame
        a.h(13, 18, 30, BRASS[2])
        a.h(14, 15, 30, BRASS[3])
        a.symh(5, 7, 30, BRASS[1])         # the arms
        a.sym(7, 29, BRASS[1])
        a.symh(6, 8, 28, BRASS[2])
        a.sym(7, 28, BRASS[3])
        a.outline()
        for s in (-1, 1):
            chimney(a, X(7, s), 23, 27)
            a.light(X(7, s), 25, 27)
    else:
        a.v(30, 3, 9, BRASS[2])            # the mirror seen edge on
        a.v(31, 2, 10, BRASS[0])
        a.p(30, 2, BRASS[3])
        a.p(30, 10, BRASS[1])
        a.h(26, 28, 10, BRASS[1])          # far cup
        a.p(29, 11, BRASS[1])
        a.h(22, 24, 11, BRASS[2])          # near cup and arm
        a.p(23, 11, BRASS[3])
        a.h(24, 29, 12, BRASS[1])
        a.p(30, 11, BRASS[1])
        a.outline()
        chimney(a, 27, 5, 9)
        a.light(27, 7, 9)
        chimney(a, 23, 6, 10)
        a.light(23, 8, 10)


# -------------------------------------------------------------------- floor

def tripod(a, pal, top):
    """Three splayed feet under a shaft that ends on row `top`."""
    for i in range(3):
        a.sym(2 + i, top + 1 + i, pal[1])
    a.sym(5, top + 4, pal[2])
    a.sym(6, top + 4, pal[2])
    a.v(15, top + 1, top + 4, pal[2])
    a.v(16, top + 1, top + 4, pal[0])


def shaft(a, pal, y0, y1, knops=()):
    a.v(15, y0, y1, pal[2])
    a.v(16, y0, y1, pal[0])
    for y in knops:
        a.p(14, y, pal[2])
        a.p(15, y, pal[3])
        a.p(16, y, pal[1])
        a.p(17, y, pal[0])


def bronze_lampstand(a):
    """Classical: a tall slender bronze tripod stand with a lamp dish on top."""
    shaft(a, BRONZE, 10, 26, knops=(12, 19, 25))
    tripod(a, BRONZE, 26)
    a.shaded(11, 20, 7, BRONZE, 2)
    a.h(11, 13, 7, BRONZE[3])
    a.shaded(12, 19, 8, BRONZE, 1)
    a.h(14, 17, 9, BRONZE[0])
    a.outline()
    a.oil_flame(15, 6, big=True)


def pricket_stand(a):
    """Medieval: a dark iron floor stand with three candles on spikes."""
    shaft(a, IRON, 10, 26, knops=(16, 22))
    tripod(a, IRON, 26)
    a.h(8, 23, 12, IRON[1])                # crossbar
    a.h(8, 12, 12, IRON[2])
    a.sym(2, 14, IRON[0])                  # braces
    a.sym(3, 13, IRON[0])
    a.h(7, 12, 11, IRON[2])                # drip pans
    a.h(7, 8, 11, IRON[3])
    a.h(19, 24, 11, IRON[1])
    a.p(19, 11, IRON[2])
    a.h(13, 18, 9, IRON[2])
    a.h(13, 14, 9, IRON[3])
    a.outline()
    a.light(9, 6, 10, w=2, spike=IRON[3])
    a.light(21, 6, 10, w=2, spike=IRON[3])
    a.light(15, 4, 8, w=2, spike=IRON[3])


def brass_arm(a, d_cup, y_cup, y_join):
    """A curved arm from the stem (row y_join) up to a cup centred d_cup out."""
    a.symh(d_cup - 1, d_cup + 2, y_cup, BRASS[2])
    a.sym(d_cup + 2, y_cup, BRASS[1])
    a.symh(d_cup, d_cup + 1, y_cup + 1, BRASS[1])
    d, y = d_cup - 1, y_cup + 2
    while y < y_join and d > 2:
        a.sym(d, y, BRASS[1])
        d -= 1
        y += 1
    a.symh(2, d, y_join, BRASS[1])
    for yy in range(y, y_join):
        a.sym(d, yy, BRASS[1])


def floor_candelabrum(a):
    """Imperial: a tall brass candelabrum with five branches."""
    a.shaded(10, 21, 30, BRASS, 1)
    a.shaded(11, 20, 29, BRASS, 2)
    a.shaded(13, 18, 28, BRASS, 2)
    shaft(a, BRASS, 8, 27, knops=(14, 18, 23, 26))
    a.shaded(14, 17, 7, BRASS, 2)
    brass_arm(a, 6, 10, 14)
    brass_arm(a, 11, 13, 18)
    a.outline()
    a.light(15, 3, 6, w=2)
    for s in (-1, 1):
        a.light(X(7, -1) if s < 0 else X(6, 1), 6, 9, w=2)
        a.light(X(12, -1) if s < 0 else X(11, 1), 9, 12, w=2)


# -------------------------------------------------------------------- table

def clay_oil_lamp(a):
    """Classical: a terracotta lamp with a spout and a ring handle."""
    a.h(12, 17, 15, CLAY[2])
    a.h(13, 15, 15, HOLE)
    a.shaded(10, 22, 16, CLAY, 2)
    a.shaded(9, 23, 17, CLAY, 1)
    a.shaded(9, 21, 18, CLAY, 1)
    a.h(10, 19, 19, CLAY[0])
    a.h(12, 18, 20, CLAY[0])
    a.h(11, 15, 17, CLAY[3])
    a.h(10, 12, 18, CLAY[2])
    a.h(13, 17, 21, CLAY[0])
    a.p(8, 15, CLAY[2])                    # handle
    a.p(9, 15, CLAY[2])
    a.p(7, 16, CLAY[2])
    a.p(7, 17, CLAY[1])
    a.p(8, 18, CLAY[0])
    a.outline()
    a.px.pop((8, 16), None)
    a.px.pop((8, 17), None)
    a.oil_flame(22, 15, big=True)


def rushlight(a):
    """Medieval: an iron nip on a wooden block holding a rush at an angle."""
    a.h(11, 20, 21, WOOD[3])
    a.h(11, 20, 22, WOOD[2])
    a.h(11, 20, 23, WOOD[0])
    a.h(13, 16, 22, WOOD[1])
    a.v(15, 13, 20, IRON[2])               # upright and fixed jaw
    a.p(15, 13, IRON[3])
    a.p(16, 13, IRON[2])                   # pivot, then the weighted arm
    a.p(17, 14, IRON[1])
    a.p(18, 15, IRON[1])
    a.p(18, 16, IRON[1])
    a.p(18, 17, IRON[3])
    a.outline()
    a.line(10, 17, 21, 8, [RUSH[1], RUSH[1], RUSH[0]])
    a.p(15, 13, IRON[3])
    if a.on:
        a.p(21, 8, ORG)
        a.flame(21, 7)
    else:
        a.p(21, 8, WICK)


def candlestick(a):
    """Medieval: a dark iron candlestick with a drip pan and one candle."""
    a.shaded(12, 19, 24, IRON, 1)
    a.shaded(13, 18, 23, IRON, 2)
    shaft(a, IRON, 18, 22, knops=(20,))
    a.shaded(11, 20, 17, IRON, 2)          # drip pan
    a.h(11, 13, 17, IRON[3])
    a.h(13, 18, 18, IRON[1])
    a.shaded(14, 17, 16, IRON, 1)          # socket
    a.outline()
    a.light(15, 10, 15, w=2)


def brass_candelabrum(a):
    """Imperial: a brass three-branch table candelabrum."""
    a.shaded(11, 20, 25, BRASS, 1)
    a.shaded(12, 19, 24, BRASS, 2)
    a.shaded(14, 17, 23, BRASS, 2)
    shaft(a, BRASS, 14, 22, knops=(16, 21))
    a.shaded(14, 17, 13, BRASS, 2)
    brass_arm(a, 6, 15, 19)
    a.outline()
    a.light(15, 9, 12, w=2)
    a.light(X(7, -1), 11, 14, w=2)
    a.light(X(6, 1), 11, 14, w=2)


# name: (draw, has an "_empty" state, wall light, row limit)
FIXTURES = {
    'hanging_fat_lamp': (hanging_fat_lamp, False, False, CEILING_ROWS),
    'hanging_bronze_lamp': (hanging_bronze_lamp, False, False, CEILING_ROWS),
    'candle_wheel': (candle_wheel, True, False, CEILING_ROWS),
    'crystal_chandelier': (crystal_chandelier, True, False, CEILING_ROWS),
    'wall_oil_lamp': (wall_oil_lamp, False, True, SIZE),
    'candle_sconce': (candle_sconce, True, True, SIZE),
    'mirror_sconce': (mirror_sconce, True, True, SIZE),
    'bronze_lampstand': (bronze_lampstand, False, False, SIZE),
    'pricket_stand': (pricket_stand, True, False, SIZE),
    'floor_candelabrum': (floor_candelabrum, True, False, SIZE),
    'clay_oil_lamp': (clay_oil_lamp, False, False, SIZE),
    'rushlight': (rushlight, False, False, SIZE),
    'candlestick': (candlestick, True, False, SIZE),
    'brass_candelabrum': (brass_candelabrum, True, False, SIZE),
}
DIRS = ['S', 'N', 'E', 'W']     # BYOND order for a 4-direction state


def draw(name, mode, frame, d=None):
    fn, _, wall, rows = FIXTURES[name]
    a = Art(mode, frame)
    if wall:
        fn(a, 'E' if d == 'W' else d)
    else:
        fn(a)
    im = a.image(rows - 1)
    return ImageOps.mirror(im) if d == 'W' else im


def build():
    """[(state, dirs, frames, [image, ...] in sheet order)]."""
    states = []
    for name, (_, empty, wall, _) in FIXTURES.items():
        modes = [('', 'off'), ('_on', 'on')] + ([('_empty', 'empty')] if empty else [])
        for suffix, mode in modes:
            frames = FRAMES if mode == 'on' else 1
            dirs = DIRS if wall else [None]
            images = [draw(name, mode, f, d) for f in range(frames) for d in dirs]
            states.append((name + suffix, len(dirs), frames, images))
    return states


def description(states):
    text = '# BEGIN DMI\nversion = 4.0\n\twidth = %d\n\theight = %d\n' % (SIZE, SIZE)
    for name, dirs, frames, _ in states:
        text += 'state = "%s"\n\tdirs = %d\n\tframes = %d\n' % (name, dirs, frames)
        if frames > 1:
            text += '\tdelay = %s\n' % ','.join([str(DELAY)] * frames)
    return text + '# END DMI\n'


def sheet_image(states):
    images = [im for _, _, _, ims in states for im in ims]
    cols = math.ceil(math.sqrt(len(images)))
    sheet = Image.new('RGBA', (cols * SIZE, ((len(images) + cols - 1) // cols) * SIZE))
    for i, im in enumerate(images):
        sheet.paste(im, ((i % cols) * SIZE, (i // cols) * SIZE))
    return sheet


def write_dmi(path, states):
    meta = PngImagePlugin.PngInfo()
    meta.add_text('Description', description(states), zip=True)
    sheet_image(states).save(path, format='PNG', pnginfo=meta, optimize=True)


def read_description(path):
    with open(path, 'rb') as fh:
        fh.read(8)
        while True:
            head = fh.read(8)
            if len(head) < 8:
                return None
            length, kind = struct.unpack('>I4s', head)
            data = fh.read(length)
            fh.read(4)
            if kind == b'zTXt' and data.startswith(b'Description\0'):
                return zlib.decompress(data[data.index(0) + 2:]).decode()


def check(states):
    if not SHEET.exists():
        return ['%s is missing' % SHEET.name]
    problems = []
    if read_description(SHEET) != description(states):
        problems.append('state list differs from the generator')
    want = sheet_image(states)
    have = Image.open(SHEET).convert('RGBA')
    if have.size != want.size or have.tobytes() != want.tobytes():
        problems.append('pixels differ from the generator')
    return problems


GROUNDS = [((118, 118, 118), 'mid grey'), ((26, 27, 34), 'dark')]


def write_preview(path, states, scale=4):
    """Every state and direction (first frame), on a mid-grey and a dark ground."""
    by = {name: (dirs, frames, images) for name, dirs, frames, images in states}
    tile, pad, label = SIZE * scale, 6, 24
    rows = [
        ('CEILING', ['hanging_fat_lamp', 'hanging_bronze_lamp', 'candle_wheel', 'crystal_chandelier']),
        ('WALL', ['wall_oil_lamp']), ('WALL', ['candle_sconce']), ('WALL', ['mirror_sconce']),
        ('FLOOR', ['bronze_lampstand', 'pricket_stand', 'floor_candelabrum']),
        ('TABLE / HANDHELD', ['clay_oil_lamp', 'rushlight', 'candlestick', 'brass_candelabrum']),
    ]
    row_h = label + 14 + tile + pad
    width = 12 * (tile + pad) + pad
    block = len(rows) * row_h + pad
    out = Image.new('RGBA', (width, block * len(GROUNDS)), (0, 0, 0, 255))
    pen = ImageDraw.Draw(out)
    for g, (ground, ground_name) in enumerate(GROUNDS):
        top = g * block
        pen.rectangle((0, top, width, top + block), fill=(70, 70, 76) if g == 0 else (12, 12, 16))
        for r, (kind, names) in enumerate(rows):
            y = top + pad + r * row_h
            x = pad
            pen.text((x, y), '%s - on %s' % (kind, ground_name), fill=(255, 255, 255))
            for name in names:
                for suffix in ('', '_on', '_empty'):
                    if name + suffix not in by:
                        if by[name][0] == 1:
                            x += tile + pad
                        continue
                    dirs, frames, images = by[name + suffix]
                    for di in range(dirs):
                        text = name + suffix + (' ' + DIRS[di] if dirs > 1 else '')
                        if dirs > 1 and di:
                            text = (suffix.strip('_') or 'unlit') + ' ' + DIRS[di]
                        pen.text((x, y + 12 + (10 if dirs == 1 and suffix == '_on' else 0)), text, fill=(230, 230, 160))
                        box = (x, y + label + 14)
                        pen.rectangle((box[0], box[1], box[0] + tile - 1, box[1] + tile - 1), fill=ground)
                        if dirs > 1:           # mark the wall side
                            edge = {'S': (0, tile - 3, tile, tile), 'N': (0, 0, tile, 3),
                                    'E': (tile - 3, 0, tile, tile), 'W': (0, 0, 3, tile)}[DIRS[di]]
                            pen.rectangle((box[0] + edge[0], box[1] + edge[1], box[0] + edge[2] - 1,
                                           box[1] + edge[3] - 1), fill=(170, 60, 60))
                        big = images[di].resize((tile, tile), Image.NEAREST)
                        out.alpha_composite(big, box)
                        x += tile + pad
    Path(path).parent.mkdir(parents=True, exist_ok=True)
    out.convert('RGB').save(path)


def main(argv):
    states = build()
    if '--check' in argv:
        problems = check(states)
        for problem in problems:
            print('FAIL: %s' % problem)
        if not problems:
            print('OK: %s matches the generator (%d states)' % (SHEET.name, len(states)))
        return 1 if problems else 0
    if '--preview' in argv:
        write_preview(argv[argv.index('--preview') + 1], states)
        return 0
    write_dmi(SHEET, states)
    print('wrote %s: %d states' % (SHEET.relative_to(ROOT), len(states)))
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
