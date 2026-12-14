"""Period light fixtures: ceiling, wall, floor and table lights for every epoch.

Writes icons/obj/light_fixtures.dmi. Every pixel is placed by this script from
the fixed palettes below (Pillow only); no external or generated artwork. The
candle wax and flame colours follow icons/obj/candle.dmi, the outline and the
stone/fat tones follow icons/obj/fat_lights.dmi.

State names: "X" is unlit with candles or oil in it, "X_on" is lit (a short
flicker loop with a warm glow), "X_empty" is a candle holder with no candles.
The 19th-century kerosene and gas lights have no "_empty" state; a gas flame
burns steadier and whiter than a candle, with a blue base. The 20th-century
electric lights are steady, so their "X_on" is a single frame with a cooler
white glow, and their "X_empty" has no bulb or tube fitted. The 21st-century
LED lights are steady too, with a cool white glow and plain white and grey
steel bodies; their "X_empty" has no LED module fitted. The spare LED bulb and
tube are items with a single state. The wall light switch has no glow and no
"_empty": "light_switch" has its toggle down (off), "light_switch_on" has it up
with a small lit indicator. Its plate sits at the tile edge facing its wall, at
the same spot as wall_outlet in icons/obj/power_distribution.dmi, so the game's
pixel offsets put outlets and switches in line on a wall face.

  ceiling (1 dir, all pixels in the top rows so a person below stays clickable)
    hanging_fat_lamp, hanging_bronze_lamp, candle_wheel, crystal_chandelier,
    kerosene_pendant, gasolier, electric_pendant, electric_chandelier,
    tube_fitting, led_panel, led_downlight
  wall (4 dirs in BYOND order S, N, E, W; the dir is the side the wall is on)
    wall_oil_lamp, candle_sconce, mirror_sconce, kerosene_wall_lamp, gas_bracket,
    electric_sconce, led_wall_light
  wall switch (4 dirs as above; "X" off and "X_on" only, one frame, no glow)
    light_switch
  floor (1 dir)
    bronze_lampstand, pricket_stand, floor_candelabrum, gas_standard,
    electric_standard, led_street_lamp
  table / handheld (1 dir)
    clay_oil_lamp, rushlight, candlestick, brass_candelabrum,
    kerosene_table_lamp
  items (1 dir, one state each, no "_on" or "_empty")
    led_bulb, led_tube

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
ENAMEL = [(150, 156, 166), (200, 204, 210), (234, 236, 236), (255, 255, 255)]
TIN = [(104, 112, 122), (156, 166, 176), (204, 212, 220), (246, 250, 252)]
FROST = [(150, 166, 178), (198, 210, 218), (232, 240, 242)]     # shade, body, light
FROST_LIT = [(250, 208, 132), (255, 236, 178), (255, 250, 224)]
GAS_CORE, GAS_BASE = (255, 255, 244), (168, 206, 255)
GAS_GLOW = (255, 216, 140)
GAS_FLICKER = [1.0, 0.93, 0.97]
GLASS_EDGE = (84, 120, 150)      # the side of a chimney in front of bright metal
BULB = [(132, 150, 166), (204, 220, 230), (246, 250, 252)]      # shade, body, light
BULB_LIT = [(255, 238, 176), (255, 252, 232), (255, 255, 255)]
ELEC_FROST_LIT = [(236, 220, 172), (255, 246, 212), (255, 255, 244)]
ELEC_GLOW = (255, 244, 212)      # a steady cool-warm white, not flame orange
TUBE = [(160, 170, 182), (222, 228, 234), (250, 252, 252)]
TUBE_LIT = [(170, 208, 255), (226, 242, 255), (255, 255, 255)]
TUBE_GLOW = (198, 226, 255)
GREEN = [(20, 66, 50), (34, 100, 74), (58, 138, 102), (132, 196, 160)]
FLEX = [(66, 46, 34), (112, 84, 58)]
CREAM = [(170, 142, 100), (208, 186, 144), (234, 218, 182), (248, 240, 214)]
CREAM_LIT = [(236, 184, 108), (255, 222, 150), (255, 240, 192), (255, 252, 228)]
SOCKET = (36, 26, 24)            # the dark mouth of an empty lampholder
STEEL = [(84, 90, 100), (124, 132, 144), (166, 174, 186), (210, 216, 226)]
LED_LENS = [(168, 178, 192), (212, 220, 230), (240, 244, 250)]  # shade, body, light
LED_LIT = [(208, 226, 255), (244, 248, 255), (255, 255, 255)]
LED_GLOW = (244, 248, 255)       # cool white, cooler than a filament bulb
LED_CHIP = (238, 204, 92)        # the yellow phosphor of an unlit LED
RECESS = [(24, 26, 32), (46, 50, 60)]      # an open ceiling recess, deep and near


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
        self.gas = False       # a steady, whiter gas glow
        self.glow = None       # an electric light's own glow colour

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

    # ---- glass and gas
    def glaze(self, x, y, c):
        """Glass in front of whatever is already drawn at (x, y)."""
        old = self.px.get((x, y))
        if old is None or old[:3] == OUT or old[3] < 255:
            self.p(x, y, c)
        else:
            n, t = (GLASS_EDGE, 0.5) if c == GLASS else (c[:3], c[3] / 255.0 * 0.6)
            self.p(x, y, tuple(int(round(o + (v - o) * t)) for o, v in zip(old[:3], n)))

    def gas_light(self, cells, cx, cy, radius, alpha):
        """Frosted glass (pixel: 0 shade, 1 body, 2 light) around a gas flame
        whose blue base is at (cx, cy); a list for cx is a two-pixel flame."""
        pal = FROST_LIT if self.on else FROST
        for (x, y), k in cells.items():
            self.p(x, y, pal[k])
        if not self.on:
            return
        self.gas = True
        cols = cx if isinstance(cx, list) else [cx]
        tip = (self.frame + len(self.flames)) % FRAMES == 1
        for x in cols:
            self.p(x, cy, GAS_BASE)
            self.p(x, cy - 1, GAS_CORE)
        self.p(cols[0], cy - 2, GAS_CORE if not tip else pal[2])
        self.hot.update(cells)
        self.flames.append((sum(cols) / len(cols), cy - 1.0, radius, alpha))

    def tulip(self, x0, x1, y0, y1):
        """A frosted glass tulip shade, open at the top, its foot on row y1."""
        cells = {}
        for y in range(y0, y1 + 1):
            lo, hi = (x0 + 1, x1 - 1) if y == y1 else (x0, x1)
            for x in range(lo, hi + 1):
                cells[x, y] = 2 if x == lo or y == y0 else 0 if x == hi else 1
            cells[hi, y] = 0
        mid = (x0 + x1) // 2
        self.gas_light(cells, [mid, mid + 1] if (x1 - x0) % 2 else mid, y1 - 1, 5.0, 112)

    # ---- electric
    def bulb(self, x, y, halves, radius, alpha):
        """A glass bulb around columns x and x + 1, halves[i] wide each side on
        row y + i. Nothing is drawn when no bulb is fitted."""
        if not self.candles:
            return
        pal = BULB_LIT if self.on else BULB
        last = len(halves) - 1
        for i, w in enumerate(halves):
            lo, hi = x + 1 - w, x + w
            for xx in range(lo, hi + 1):
                k = 2 if xx == lo else 0 if xx == hi or (i == last and last) else 1
                self.p(xx, y + i, pal[k])
                if self.on:
                    self.hot.add((xx, y + i))
        if not self.on and len(halves) > 2:
            self.p(x, y + 1, BULB[2])          # the glint on a clear bulb
            self.p(x + 1, y + 1, BULB[0])      # and the filament behind it
        if self.on:
            self.glow = ELEC_GLOW
            self.flames.append((x + 0.5, y + last / 2.0, radius, alpha))

    def bell(self, x, y, halves):
        """A frosted glass shade around columns x and x + 1 that opens downward;
        with no bulb its mouth is dark."""
        pal = ELEC_FROST_LIT if self.on else FROST
        last = len(halves) - 1
        for i, w in enumerate(halves):
            lo, hi = x + 1 - w, x + w
            for xx in range(lo, hi + 1):
                k = 2 if xx == lo or (i == 0 and xx < hi) else 0 if xx == hi or i == last else 1
                self.p(xx, y + i, pal[k])
                if self.on:
                    self.hot.add((xx, y + i))
        if not self.candles:
            self.h(x, x + 1, y + last, SOCKET)

    # ---- finish
    def image(self, max_row=SIZE - 1):
        im = Image.new('RGBA', (SIZE, SIZE))
        out = im.load()
        flick = (GAS_FLICKER if self.gas else FLICKER)[self.frame]
        glow = self.glow or (GAS_GLOW if self.gas else GLOW)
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
                        out[x, y] = glow + (int(best),)
                elif best > 0.03 and c[:3] != OUT and c[:3] not in WAX:
                    out[x, y] = tuple(int(round(v + (g - v) * best)) for v, g in zip(c[:3], glow)) + (c[3],)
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


# ------------------------------------------------- kerosene and gas (1800s)

def lamp_chimney(a, y0, y1, bulge=()):
    """A glass chimney over the middle of the tile, wider on the `bulge` rows."""
    for y in range(y0, y1 + 1):
        w = 3 if y in bulge else 2
        a.glaze(X(w, -1), y, GLASS)
        a.glaze(X(w, 1), y, GLASS)
        for dd in range(1, w):
            a.glaze(X(dd, -1), y, GLASS_DIM)
            a.glaze(X(dd, 1), y, GLASS_DIM)
    a.glaze(X(2, -1), y0 + 1, (240, 250, 255, 210))
    a.glaze(X(2, -1), y0 + 2, (240, 250, 255, 210))


def burner(a, y):
    """A brass kerosene burner with its wick-winder knob on the right."""
    a.shaded(14, 17, y, BRASS, 2)
    a.p(18, y, BRASS[1])
    a.p(19, y, BRASS[3])


def kerosene_pendant(a):
    """Industrial: a hanging kerosene lamp under a wide white enamel shade."""
    a.h(14, 17, 1, ENAMEL[2])              # the shade
    a.h(14, 15, 1, ENAMEL[3])
    a.shaded(11, 20, 2, ENAMEL, 2)
    a.h(12, 15, 2, ENAMEL[3])
    a.shaded(8, 23, 3, ENAMEL, 2)
    a.h(9, 13, 3, ENAMEL[3])
    a.shaded(5, 26, 4, ENAMEL, 1)
    a.h(6, 11, 4, ENAMEL[2])
    burner(a, 8)
    a.shaded(11, 20, 9, BRASS, 2)          # the font
    a.h(12, 14, 9, BRASS[3])
    a.shaded(11, 20, 10, BRASS, 1)
    a.h(13, 18, 11, BRASS[0])
    a.outline()
    for s in (-1, 1):                      # the wire harp that carries the font
        a.v(X(6, s), 5, 8, BRASS[1 if s < 0 else 0])
        a.p(X(6, s), 5, BRASS[3 if s < 0 else 1])
    a.zigzag(0, 0, [BRASS[3], BRASS[1]])
    lamp_chimney(a, 5, 7)
    a.oil_flame(15, 7, big=True)


def kerosene_wall_lamp(a, d):
    """Industrial: a kerosene lamp in an iron bracket with a tin reflector."""
    if d == 'N':
        half = {1: 2, 2: 4, 3: 5, 4: 5, 5: 5, 6: 5, 7: 5, 8: 5, 9: 4, 10: 2}
        for y, w in half.items():          # the reflector disc
            a.symh(1, w, y, TIN[2])
            inner = min(half.get(y - 1, 0), half.get(y + 1, 0))
            for dd in range(1, w + 1):
                if dd == w or dd > inner:
                    a.p(X(dd, -1), y, TIN[2 if y < 6 else 1])
                    a.p(X(dd, 1), y, TIN[1 if y < 6 else 0])
        for x, y in ((12, 3), (13, 3), (12, 4), (13, 2), (12, 5)):
            a.p(x, y, TIN[3])
        for x, y in ((19, 7), (19, 8), (18, 8), (18, 9)):
            a.p(x, y, TIN[1])
        if a.on:                           # the flame mirrored in the tin
            for x, y, c in ((12, 6, LYEL), (12, 7, CORE), (19, 6, LYEL), (19, 7, CORE)):
                a.p(x, y, c)
                a.hot.add((x, y))
        burner(a, 10)
        a.shaded(12, 19, 11, BRASS, 2)     # the font
        a.h(13, 14, 11, BRASS[3])
        a.shaded(11, 20, 12, BRASS, 1)
        a.shaded(12, 19, 13, BRASS, 1)
        a.h(13, 18, 14, IRON[1])           # the bracket ring
        a.h(13, 14, 14, IRON[2])
        a.h(15, 16, 15, IRON[0])
        a.outline()
        lamp_chimney(a, 3, 9)
        a.oil_flame(15, 9, big=True)
    elif d == 'S':
        a.h(10, 21, 30, TIN[2])            # the rim of the reflector
        a.h(10, 13, 30, TIN[3])
        a.h(10, 21, 31, TIN[0])
        burner(a, 27)
        a.shaded(11, 20, 28, BRASS, 2)     # the font
        a.h(12, 14, 28, BRASS[3])
        a.shaded(12, 19, 29, BRASS, 1)
        a.outline()
        lamp_chimney(a, 21, 26, bulge=(24, 25))
        a.oil_flame(15, 26, big=True)
    else:
        a.v(31, 12, 19, IRON[0])           # wall plate, arm and brace
        a.h(22, 30, 15, IRON[2])
        a.h(22, 23, 15, IRON[3])
        for i in range(3):
            a.p(28 + i, 16 + i, IRON[1])
        a.v(28, 3, 11, TIN[2])             # the reflector seen edge on
        a.v(29, 2, 12, TIN[0])
        a.p(28, 3, TIN[3])
        a.p(27, 3, TIN[2])
        a.p(27, 11, TIN[1])
        a.v(29, 13, 14, IRON[1])
        a.h(23, 25, 11, BRASS[2])          # burner, knob away from the wall
        a.p(22, 11, BRASS[1])
        a.p(21, 11, BRASS[3])
        a.shaded(22, 26, 12, BRASS, 2)     # the font
        a.shaded(21, 27, 13, BRASS, 1)
        a.p(22, 13, BRASS[3])
        a.shaded(22, 26, 14, BRASS, 1)
        a.outline()
        chimney(a, 24, 5, 10)
        if a.on:
            a.p(27, 7, CORE)
            a.p(27, 8, LYEL)
            a.hot.update(((27, 7), (27, 8)))
        a.oil_flame(24, 10)


def kerosene_table_lamp(a):
    """Industrial: a brass font on a short pedestal under a tall glass chimney."""
    a.shaded(11, 20, 25, BRASS, 1)         # foot
    a.shaded(12, 19, 24, BRASS, 2)
    shaft(a, BRASS, 22, 23, knops=(22,))
    a.shaded(12, 19, 18, BRASS, 2)         # the font
    a.h(13, 15, 18, BRASS[3])
    a.shaded(11, 20, 19, BRASS, 2)
    a.shaded(11, 20, 20, BRASS, 1)
    a.h(13, 18, 21, BRASS[0])
    burner(a, 17)
    a.outline()
    lamp_chimney(a, 8, 16, bulge=(13, 14, 15))
    a.oil_flame(15, 16, big=True)


def gasolier(a):
    """Industrial: a brass gas chandelier with three frosted tulip shades."""
    a.h(14, 17, 0, BRASS[1])               # ceiling rose and gas pipe
    shaft(a, BRASS, 1, 6, knops=(3, 6))
    for s in (-1, 1):                      # the swept arms
        pal = BRASS[2] if s < 0 else BRASS[1]
        a.p(X(3, s), 7, pal)
        a.p(X(4, s), 8, pal)
        a.h(X(5, s), X(10, s), 9, pal)
        a.p(X(11, s), 8, pal)
        a.h(X(10, s), X(12, s), 7, BRASS[2])       # the burner cup
        a.p(X(12 if s < 0 else 10, s), 7, BRASS[3])
    a.h(14, 17, 11, BRASS[2])              # the near arm's cup
    a.p(14, 11, BRASS[3])
    a.p(17, 11, BRASS[0])
    a.tulip(X(13, -1), X(9, -1), 3, 6)
    a.tulip(13, 18, 7, 10)
    a.tulip(X(9, 1), X(13, 1), 3, 6)
    a.outline()


def gas_bracket(a, d):
    """Industrial: a jointed brass gas arm with one frosted tulip shade."""
    if d == 'N':
        a.h(10, 11, 9, BRASS[2])           # the wall rose
        a.shaded(9, 12, 10, BRASS, 2)
        a.shaded(9, 12, 11, BRASS, 1)
        a.h(10, 11, 12, BRASS[0])
        a.p(10, 10, BRASS[3])
        a.h(13, 20, 11, BRASS[1])          # the arm and its joint
        a.v(15, 10, 12, BRASS[3])
        a.v(16, 10, 12, BRASS[1])
        a.v(20, 10, 11, BRASS[2])          # the elbow, with the tap under it
        a.v(21, 10, 11, BRASS[0])
        a.p(18, 12, BRASS[1])
        a.h(17, 19, 13, BRASS[2])
        a.h(19, 22, 9, BRASS[2])           # the burner cup
        a.p(19, 9, BRASS[3])
        a.tulip(18, 23, 4, 8)
        a.outline()
    elif d == 'S':
        a.h(13, 18, 31, BRASS[0])          # top edge of the wall rose
        a.h(13, 18, 30, BRASS[2])
        a.h(14, 15, 30, BRASS[3])
        a.v(15, 28, 29, BRASS[2])          # the arm and its joint
        a.v(16, 28, 29, BRASS[0])
        a.p(14, 28, BRASS[3])
        a.p(17, 28, BRASS[1])
        a.h(14, 17, 27, BRASS[2])          # the burner cup
        a.p(14, 27, BRASS[3])
        a.tulip(13, 18, 22, 26)
        a.outline()
    else:
        a.v(30, 9, 15, BRASS[2])           # the wall rose seen edge on
        a.v(31, 8, 16, BRASS[0])
        a.p(30, 9, BRASS[3])
        a.h(22, 29, 12, BRASS[1])          # the arm and its joint
        a.v(26, 11, 13, BRASS[3])
        a.v(27, 11, 13, BRASS[1])
        a.p(22, 11, BRASS[2])              # the elbow, with the tap under the arm
        a.p(24, 13, BRASS[1])
        a.h(23, 25, 14, BRASS[2])
        a.h(21, 23, 10, BRASS[2])          # the burner cup
        a.p(21, 10, BRASS[3])
        a.tulip(20, 24, 5, 9)
        a.outline()


def gas_standard(a):
    """Industrial: a fluted cast-iron gas column with a frosted glass globe."""
    a.shaded(9, 22, 30, IRON, 1)           # the round base
    a.shaded(10, 21, 29, IRON, 2)
    a.h(11, 14, 29, IRON[3])
    a.shaded(12, 19, 28, IRON, 1)
    flutes = [IRON[2], IRON[3], IRON[1], IRON[0]]
    for i, c in enumerate(flutes):         # the fluted column
        a.v(14 + i, 13, 27, c)
    for y in (13, 20, 27):                 # capital, ring and plinth
        a.shaded(13, 18, y, IRON, 2)
    a.h(14, 17, 12, IRON[1])
    a.shaded(13, 18, 11, BRASS, 2)         # the gallery that holds the globe
    a.shaded(14, 17, 10, BRASS, 1)
    half = {2: 2, 3: 3, 4: 4, 5: 4, 6: 4, 7: 4, 8: 3, 9: 2}
    cells = {}
    for y, w in half.items():
        for x in range(X(w, -1), X(w, 1) + 1):
            cells[x, y] = 0 if x >= 18 or y == 9 else 1
    for x, y in ((14, 2), (13, 3), (14, 3), (12, 4), (13, 4), (12, 5), (13, 5)):
        cells[x, y] = 2
    a.gas_light(cells, [15, 16], 8, 6.5, 120)
    a.outline()


# --------------------------------------------------------- electric (1900s)

def electric_pendant(a):
    """Modern: a green enamel coolie shade on a twisted flex over a pear bulb."""
    a.zigzag(0, 2, [FLEX[1], FLEX[0]])
    a.h(14, 17, 3, GREEN[2])               # the shade
    a.h(14, 15, 3, GREEN[3])
    a.shaded(11, 20, 4, GREEN, 2)
    a.h(12, 14, 4, GREEN[3])
    a.shaded(8, 23, 5, GREEN, 1)
    a.h(9, 12, 5, GREEN[3])
    a.shaded(5, 26, 6, GREEN, 1)
    a.h(6, 10, 6, GREEN[2])
    a.h(8, 23, 7, ENAMEL[0 if not a.on else 2])    # its white inside, in shadow
    a.h(8, 12, 7, ENAMEL[1 if not a.on else 3])
    a.h(14, 17, 7, BRASS[1])               # the lampholder
    a.h(15, 16, 8, BRASS[2])
    a.p(15, 8, BRASS[3])
    if not a.candles:
        a.h(15, 16, 9, SOCKET)
    a.bulb(15, 9, [2, 3, 2], 6.0, 128)
    a.outline()


def electric_chandelier(a):
    """Modern: a brass electrolier, five arms with a bulb in a frosted tulip each."""
    a.h(13, 18, 0, BRASS[1])               # ceiling rose and stem
    a.h(14, 15, 0, BRASS[3])
    shaft(a, BRASS, 1, 7, knops=(1, 5))
    lamps = [(1, 1, 3), (7, 3, 5), (13, 5, 7)]     # (distance out, arm row, cup row)
    for s in (-1, 1):
        for d, arm, cup in lamps[:2]:
            pal = BRASS[2] if s < 0 else BRASS[1]
            a.h(X(3, s), X(d + 1 if d > 1 else 12, s), arm, pal)
        a.p(X(12, s), 2, BRASS[2 if s < 0 else 1])     # the outer arm turns down
        a.p(X(3, s), 1, BRASS[2 if s < 0 else 1])
    spots = [(X(14, -1), 3), (X(9, -1), 5), (15, 7), (X(8, 1), 5), (X(13, 1), 3)]
    for x, cup in spots:
        a.h(x - 1, x + 2, cup, BRASS[2])   # the cup that holds the tulip
        a.p(x - 1, cup, BRASS[3])
        a.p(x + 2, cup, BRASS[0])
        a.bell(x, cup + 1, [1, 2, 2])
        a.bulb(x, cup + 4, [1], 3.6, 110)
    a.outline()


def tube_fitting(a):
    """Modern: a white enamel batten with a fluorescent tube between two holders."""
    for x in (8, 23):                      # the ceiling fixings
        a.p(x - 1, 0, TIN[1])
        a.p(x, 0, TIN[0])
    a.h(1, 30, 1, ENAMEL[3])               # the batten that houses the choke
    a.shaded(1, 30, 2, ENAMEL, 1)
    a.h(13, 18, 1, ENAMEL[1])              # the starter's cover plate
    a.p(15, 1, TIN[0])
    for s in (-1, 1):                      # the two tube holders
        a.v(X(14, s), 3, 9, TIN[2] if s < 0 else TIN[1])
        a.v(X(13, s), 3, 9, TIN[1] if s < 0 else TIN[0])
        if not a.candles:
            a.v(X(12, s), 6, 8, TIN[0])    # the empty lampholder and its pin slot
            a.p(X(12, s), 7, SOCKET)
    if a.candles:
        pal = TUBE_LIT if a.on else TUBE
        a.h(4, 27, 6, pal[1 if a.on else 2])
        a.h(4, 27, 7, pal[2 if a.on else 1])
        a.h(4, 27, 8, pal[1 if a.on else 0])
        for x in (4, 27):                  # the end caps
            a.v(x, 6, 8, TIN[3 if x == 4 else 1])
        for x in (5, 26):                  # the dark ends of the tube's coating
            a.v(x, 6, 8, pal[0])
        if a.on:
            a.glow = TUBE_GLOW
            for x in range(5, 27):
                for y in range(6, 9):
                    a.hot.add((x, y))
            for x in range(6, 27, 2):
                a.flames.append((x, 7.0, 6.5, 170))
    a.outline()


def electric_sconce(a, d):
    """Modern: a brass wall plate and swan-neck arm, a bulb in a frosted shade."""
    if d == 'N':
        a.h(14, 17, 1, BRASS[2])           # the wall plate
        for y in range(2, 14):
            a.shaded(13, 18, y, BRASS, 1)
        a.v(13, 2, 13, BRASS[2])
        a.h(14, 17, 14, BRASS[0])
        a.p(14, 2, BRASS[3])               # its screws
        a.p(17, 13, BRASS[3])
        a.h(14, 17, 4, BRASS[2])           # the arm, end on, and the lampholder
        a.h(14, 15, 4, BRASS[3])
        a.h(14, 17, 5, BRASS[1])
        a.p(14, 5, BRASS[3])
        a.bell(15, 6, [2, 3, 4, 4])
        if not a.candles:
            a.h(15, 16, 10, BRASS[0])
        a.bulb(15, 10, [2, 1], 5.0, 130)
        a.outline()
    elif d == 'S':
        a.h(13, 18, 31, BRASS[0])          # top edge of the wall plate
        a.h(13, 18, 30, BRASS[2])
        a.h(14, 15, 30, BRASS[3])
        a.v(15, 19, 29, BRASS[2])          # the arm rising over the shade
        a.v(16, 19, 29, BRASS[0])
        a.h(14, 17, 20, BRASS[2])          # the lampholder
        a.p(14, 20, BRASS[3])
        a.p(17, 20, BRASS[0])
        a.bell(15, 21, [2, 3, 4, 4])
        if not a.candles:
            a.h(15, 16, 25, BRASS[0])
        a.bulb(15, 25, [2, 1], 5.0, 130)
        a.outline()
    else:
        a.v(30, 5, 16, BRASS[2])           # the wall plate seen edge on
        a.v(31, 4, 17, BRASS[0])
        a.p(30, 5, BRASS[3])
        a.h(26, 29, 7, BRASS[1])           # the swan-neck arm
        a.h(24, 26, 6, BRASS[2])
        a.p(24, 6, BRASS[3])
        a.v(23, 7, 8, BRASS[2])
        a.v(24, 7, 8, BRASS[0])
        a.h(22, 25, 9, BRASS[2])           # the lampholder
        a.p(22, 9, BRASS[3])
        a.p(25, 9, BRASS[0])
        a.bell(23, 10, [2, 3, 4, 4])
        if not a.candles:
            a.h(23, 24, 14, BRASS[0])
        a.bulb(23, 14, [2, 1], 5.0, 130)
        a.outline()


def electric_standard(a):
    """Modern: a slim brass standard lamp with a cream fabric drum shade."""
    a.shaded(10, 21, 30, BRASS, 1)         # the round base
    a.shaded(11, 20, 29, BRASS, 2)
    a.h(12, 14, 29, BRASS[3])
    a.shaded(13, 18, 28, BRASS, 1)
    shaft(a, BRASS, 14, 27, knops=(20, 27))
    a.h(14, 17, 13, BRASS[1])              # the lampholder under the shade
    a.h(14, 15, 13, BRASS[3])
    pal = CREAM_LIT if a.on else CREAM
    inside = (255, 246, 214) if a.on else (92, 72, 54)
    cells = {}
    for y in range(3, 13):                 # the drum, a little wider at the foot
        w = 6 if y < 6 else 7
        for x in range(X(w, -1), X(w, 1) + 1):
            t = (x - X(w, -1)) / float(2 * w - 1)
            if a.on:                       # brightest where the bulb is behind
                k = 3 if 0.3 < t < 0.7 and 5 <= y <= 9 else 2 if 0.14 < t < 0.86 else 1
            else:
                k = 3 if 0.1 < t < 0.3 else 2 if t < 0.6 else 1 if t < 0.86 else 0
            cells[x, y] = pal[k]
    for x in range(X(6, -1), X(6, 1) + 1):         # the trim bands
        cells[x, 3] = pal[2 if x < 16 else 1] if not a.on else pal[1]
    for x in range(X(7, -1), X(7, 1) + 1):
        cells[x, 12] = pal[0] if not a.on or x in (X(7, -1), X(7, 1)) else pal[1]
    for x in range(X(5, -1), X(5, 1) + 1):         # the open top: far rim, inside
        cells[x, 1] = pal[1]
    for x in range(X(6, -1), X(6, 1) + 1):
        cells[x, 2] = inside
    for xy, c in cells.items():
        a.p(xy[0], xy[1], c)
    if a.on:
        a.hot.update(cells)
    if a.candles:                          # the crown of the bulb in the opening
        a.bulb(15, 1, [1, 2], 5.0, 110)
    else:
        a.h(15, 16, 2, BRASS[2])
        a.p(16, 2, BRASS[0])
    if a.on:                               # the light that spills under the shade
        a.flames.append((15.5, 14.5, 9.5, 160))
    a.outline()

# ------------------------------------------------------------------ LED
def led_cells(a, cells, flames):
    """An LED lens or diffuser (pixel: 0 shade, 1 body, 2 light); with no module
    fitted the opening is dark."""
    pal = LED_LIT if a.on else LED_LENS
    for (x, y), k in cells.items():
        a.p(x, y, pal[k] if a.candles else RECESS[0])
    if a.on:
        a.glow = LED_GLOW
        a.hot.update(cells)
        a.flames.extend(flames)


def led_panel(a):
    """2020s: a flat square panel recessed in the ceiling, a white diffuser."""
    x0, x1, y0, y1 = 7, 24, 1, 10
    a.h(x0, x1, y0, ENAMEL[3])             # the white frame
    a.h(x0, x1, y1, ENAMEL[1])
    a.v(x0, y0, y1, ENAMEL[3])
    a.v(x1, y0, y1, ENAMEL[1])
    a.p(x0, y1, ENAMEL[2])
    a.p(x1, y0, ENAMEL[2])
    cells = {}
    for y in range(y0 + 1, y1):
        for x in range(x0 + 1, x1):
            if a.on:
                edge = x in (x0 + 1, x1 - 1) or y in (y0 + 1, y1 - 1)
                cells[x, y] = 1 if edge else 2
            else:                          # the frame's shadow, then a soft sheen
                k = 0 if y == y0 + 1 or x == x0 + 1 else 1
                if k and 3 <= (x - x0) + (y - y0) * 2 - 8 <= 5:
                    k = 2
                cells[x, y] = k
    led_cells(a, cells, [(x, 6.5, 9.5, 190) for x in range(x0 + 1, x1, 2)])
    if not a.candles:
        a.h(x0 + 1, x1 - 1, y1 - 1, RECESS[1])     # the far side of the recess
        a.h(x0 + 1, x1 - 1, y1 - 2, RECESS[1])
        a.h(14, 17, 5, ENAMEL[1])          # the driver plug left hanging
        a.h(14, 15, 5, ENAMEL[2])
        a.v(18, 3, 5, STEEL[1])
        for x in (x0 + 2, x1 - 2):         # the spring clips
            a.p(x, 3, STEEL[2])
    a.outline()


def led_downlight(a):
    """2020s: a small round downlight flush in the ceiling, a lens in a white rim."""
    rim = [(13, 18), (11, 20), (10, 21), (10, 21), (10, 21), (10, 21), (11, 20), (13, 18)]
    lens = {2: (14, 17), 3: (12, 19), 4: (12, 19), 5: (12, 19), 6: (12, 19), 7: (14, 17)}
    for i, (lo, hi) in enumerate(rim):
        a.shaded(lo, hi, 1 + i, ENAMEL, 2 if i < 4 else 1)
    cells = {}
    for y, (lo, hi) in lens.items():
        for x in range(lo, hi + 1):
            if a.on:
                cells[x, y] = 2 if lo < x < hi and 2 < y < 7 else 1
            else:
                cells[x, y] = 0 if y == 2 or x == lo else 2 if y == 7 or x == hi else 1
    led_cells(a, cells, [(15.5, 5.0, 10.5, 215)])
    if a.candles and not a.on:
        for x, y in ((15, 4), (16, 4), (15, 5), (16, 5)):      # the LED chip
            a.p(x, y, LED_CHIP)
        a.p(13, 3, LED_LENS[2])            # a glint on the lens
    if not a.candles:
        a.h(13, 18, 6, RECESS[1])
        a.h(14, 17, 7, RECESS[1])
        a.h(15, 16, 4, ENAMEL[1])          # the plug for the module
        a.p(15, 4, ENAMEL[2])
        a.p(17, 3, STEEL[1])
    a.outline()


def led_wall_light(a, d):
    """2020s: a slim brushed-steel wall light that shines up and down the wall."""
    if d == 'E':
        a.v(31, 7, 14, STEEL[0])           # the wall plate seen edge on
        a.v(30, 8, 13, STEEL[1])
        for x, k in ((26, 3), (27, 2), (28, 2), (29, 1)):
            a.v(x, 6, 15, STEEL[k])
        a.h(26, 29, 15, STEEL[1])
        a.p(26, 6, STEEL[3])
        ends, xs = (5, 16), (27, 28)
    else:
        top = 4 if d == 'N' else 21
        for y in range(top, top + 8):
            a.shaded(13, 18, y, STEEL, 2)
        a.h(14, 17, top + 7, STEEL[1])
        a.p(18, top + 7, STEEL[0])
        ends, xs = (top - 1, top + 8), (14, 17)
    cells = {}
    for y in ends:
        for x in range(xs[0], xs[1] + 1):
            cells[x, y] = 2 if a.on else 1 if x < xs[1] else 0
    mid = (xs[0] + xs[1]) / 2.0
    led_cells(a, cells, [(mid, ends[0] - 2.0, 7.0, 200), (mid, ends[1] + 2.0, 7.0, 200)])
    a.outline()


def led_street_lamp(a):
    """2020s: a slender grey steel post, a flat LED head on a short arm."""
    a.shaded(12, 19, 30, STEEL, 1)         # the base plate and its collar
    a.shaded(13, 18, 29, STEEL, 2)
    a.h(14, 17, 28, STEEL[1])
    a.p(14, 28, STEEL[2])
    a.v(15, 4, 27, STEEL[2])               # the post
    a.v(16, 4, 27, STEEL[0])
    a.p(15, 3, STEEL[2])
    for y in (10, 18):                     # a highlight down its length
        a.v(15, y, y + 4, STEEL[3])
    a.h(16, 19, 2, STEEL[2])               # the arm
    a.h(16, 19, 3, STEEL[1])
    a.h(20, 28, 1, STEEL[3])               # the head
    a.h(20, 28, 2, STEEL[2])
    a.h(20, 28, 3, STEEL[1])
    a.p(28, 1, STEEL[2])
    a.v(28, 2, 3, STEEL[0])
    a.p(20, 4, STEEL[1])
    a.p(28, 4, STEEL[0])
    cells = {(x, 4): (2 if a.on else 1 if x < 26 else 0) for x in range(21, 28)}
    led_cells(a, cells, [(x, 6.0, 9.0, 190) for x in (22, 24, 26)])
    a.outline()


def led_bulb(a):
    """2020s: a spare LED bulb, a frosted dome and white neck on a screw cap."""
    dome = [(14, 17), (13, 18), (12, 19), (12, 19), (12, 19), (12, 19), (13, 18)]
    for i, (lo, hi) in enumerate(dome):
        for x in range(lo, hi + 1):
            k = 0 if x >= hi - (1 if 1 < i else 0) or i == 6 else 2 if x <= lo + 1 or i == 0 else 1
            a.p(x, 9 + i, LED_LIT[2] if k == 2 else LED_LENS[k + 1 if k else 0])
    a.h(13, 15, 11, LED_LIT[2])            # the glint on the dome
    a.p(13, 12, LED_LIT[2])
    a.h(13, 18, 15, LED_LENS[0])           # the seam under the dome
    a.shaded(13, 18, 16, ENAMEL, 1)        # the plastic neck
    a.shaded(14, 17, 17, ENAMEL, 1)
    for y in (18, 19, 20):                 # the screw cap and its thread
        a.shaded(14, 17, y, TIN, 2 if y != 19 else 1)
    a.h(15, 16, 21, TIN[0])                # the contact
    a.outline()


def led_tube(a):
    """2020s: a spare LED tube lying aslant, its row of LEDs showing."""
    a.p(24, 5, TIN[1])                     # the pins and end caps
    a.h(23, 25, 6, TIN[2])
    a.h(22, 26, 7, TIN[2])
    a.p(22, 7, TIN[3])
    a.p(26, 7, TIN[0])
    for y in range(8, 23):
        x = 29 - y
        for i, c in enumerate((LED_LIT[2], LED_LENS[2], LED_LENS[2], LED_LENS[1], LED_LENS[0])):
            a.p(x + i, y, c)
        if y % 2 == 1:
            a.p(x + 2, y, LED_CHIP)
    a.h(6, 10, 23, TIN[2])
    a.p(6, 23, TIN[3])
    a.p(10, 23, TIN[0])
    a.h(5, 9, 24, TIN[1])
    a.h(6, 8, 25, TIN[1])
    a.p(7, 26, TIN[0])
    a.outline()


def light_switch(a, d):
    """1900s on: a cream wall plate with a dark toggle, down for off, up for on.
    Placed like wall_outlet: centred on the edge of the tile that faces the wall."""
    up = a.on
    lamp = (255, 150, 60)                  # the indicator, lit only when on
    if d in ('N', 'S'):
        top = 2 if d == 'N' else 24        # the plate face is rows top..top + 6
        for y in range(top, top + 7):
            a.p(14, y, CREAM[3])
            a.h(15, 16, y, CREAM[2])
            a.p(17, y, CREAM[1])
        a.h(14, 16, top, CREAM[3])
        a.h(15, 17, top + 6, CREAM[1])
        a.outline()
        a.h(15, 16, top + 1, CREAM[0])     # the slot the toggle travels in
        a.h(15, 16, top + 4, CREAM[0])
        t = top + (1 if up else 3)
        a.p(15, t, IRON[2])                # the toggle
        a.p(16, t, IRON[1])
        a.h(15, 16, t + 1, IRON[0])
        a.p(15, top + 5, lamp if up else CREAM[0])
    else:
        for y in range(12, 19):            # the plate seen side-on, three wide
            a.p(27, y, CREAM[3])
            a.p(28, y, CREAM[2])
            a.p(29, y, CREAM[1])
        a.h(27, 28, 12, CREAM[3])
        a.h(28, 29, 18, CREAM[1])
        a.outline()
        a.p(28, 13, CREAM[0])
        a.p(28, 16, CREAM[0])
        t = 13 if up else 15
        a.p(28, t, IRON[2])
        a.p(28, t + 1, IRON[0])
        a.p(28, 17, lamp if up else CREAM[0])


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
    'kerosene_pendant': (kerosene_pendant, False, False, CEILING_ROWS),
    'kerosene_wall_lamp': (kerosene_wall_lamp, False, True, SIZE),
    'kerosene_table_lamp': (kerosene_table_lamp, False, False, SIZE),
    'gasolier': (gasolier, False, False, CEILING_ROWS),
    'gas_bracket': (gas_bracket, False, True, SIZE),
    'gas_standard': (gas_standard, False, False, SIZE),
    'electric_pendant': (electric_pendant, True, False, CEILING_ROWS),
    'electric_chandelier': (electric_chandelier, True, False, CEILING_ROWS),
    'tube_fitting': (tube_fitting, True, False, CEILING_ROWS),
    'electric_sconce': (electric_sconce, True, True, SIZE),
    'electric_standard': (electric_standard, True, False, SIZE),
    'led_panel': (led_panel, True, False, CEILING_ROWS),
    'led_downlight': (led_downlight, True, False, CEILING_ROWS),
    'led_wall_light': (led_wall_light, True, True, SIZE),
    'led_street_lamp': (led_street_lamp, True, False, SIZE),
    'led_bulb': (led_bulb, False, False, SIZE),
    'led_tube': (led_tube, False, False, SIZE),
    'light_switch': (light_switch, False, True, SIZE),
}
STEADY = {'electric_pendant', 'electric_chandelier', 'tube_fitting', 'electric_sconce',
          'electric_standard', 'led_panel', 'led_downlight', 'led_wall_light',
          'led_street_lamp',        # electric light: "_on" is one frame
          'light_switch'}           # a switch does not flicker either
ITEMS = {'led_bulb', 'led_tube'}    # spare parts: one state, never lit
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
        modes = [('', 'off')] if name in ITEMS else [('', 'off'), ('_on', 'on')]
        modes += [('_empty', 'empty')] if empty else []
        for suffix, mode in modes:
            frames = FRAMES if mode == 'on' and name not in STEADY else 1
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
        ('CEILING (1800s)', ['kerosene_pendant', 'gasolier']),
        ('WALL (1800s)', ['kerosene_wall_lamp']), ('WALL (1800s)', ['gas_bracket']),
        ('FLOOR, TABLE / HANDHELD (1800s)', ['gas_standard', 'kerosene_table_lamp']),
        ('CEILING (1900s)', ['electric_pendant', 'electric_chandelier', 'tube_fitting']),
        ('WALL (1900s)', ['electric_sconce']),
        ('FLOOR (1900s)', ['electric_standard']),
        ('CEILING, FLOOR (2020s LED)', ['led_panel', 'led_downlight', 'led_street_lamp']),
        ('WALL (2020s LED)', ['led_wall_light']),
        ('ITEMS (2020s LED)', ['led_bulb', 'led_tube']),
        ('WALL SWITCH (down = off, up = on)', ['light_switch']),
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
