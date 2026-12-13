"""Script-drawn water treatment works for icons/obj/water_treatment.dmi and
the water tower for icons/obj/water_tower.dmi.

Every pixel is placed by this script from fixed palettes (Pillow only); no
external or generated artwork. The stone, concrete, iron, brass, paint and
water colours are the ones create_sewers.py and create_aqueducts.py use, so
the works sit beside a drain, a cistern or a channel as the same masonry.
The pieces are seen three-quarters from above with the light from the upper
left and are transparent outside the drawn work.

icons/obj/water_treatment.dmi, all 32x32, 1 dir, 1 frame:

  sand_filter            A slow sand filter bed: a stone-walled basin of
                         pale sand. A small inlet notch on the west wall and
                         an outlet notch on the east wall, on the line of
                         the aqueduct channel (rows 12-19). Dry.
  sand_filter_wet        The same with water ponded over the sand.
  sand_filter_clogged    The same with a brown scum mat over the sand.
  chlorinator            A green chlorine cylinder with a brass valve and a
                         cabinet with a glass flow tube, on a steel skid.
  chlorinator_on         The flow tube lit and bubbling, the lamp on.
  leach_field            A drain field: a gravel trench running east-west
                         with a perforated clay pipe showing through, edged
                         with turf. Flush with the ground.
  trickling_filter       A round stone tank of dark clinker with a rotating
                         sprinkler arm across it.
  trickling_filter_on    Water spraying from the arm.
  aeration_basin         A concrete basin of brown-grey activated sludge
                         with an air header and three diffuser lines.
  aeration_basin_on      Bubbles and froth over the diffuser lines.

icons/obj/water_tower.dmi, 32 wide x 64 tall, 1 dir, 1 frame:

  water_tower            A riveted steel tank on four braced legs with a
                         ladder, a riser pipe and a level gauge board. The
                         bottom 32px are the footprint tile.
  water_tower_low        The gauge reading low.

Run from anywhere:

  python3 tests/sprites/create_water_treatment.py
      rewrites icons/obj/water_treatment.dmi and icons/obj/water_tower.dmi
      (safe to rerun). Outside a checkout it writes water_treatment.dmi,
      water_tower.dmi and sprites-preview.png to the current directory.
  --treatment <dmi>  --tower <dmi>   write the sheets somewhere else
  --preview <png>                    write a labelled 4x review sheet
  --check                            only verify the sheets on disk are what
                                     this script draws
Released under Civ13 AGPL-3.0.
"""
import argparse
import math
import sys
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont, PngImagePlugin

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1] if len(HERE.parents) > 1 else HERE
IN_REPO = HERE.name == 'sprites' and (ROOT / 'icons' / 'obj').is_dir()

SIZE = 32
TALL = 64

# ---------------------------------------------------------------- palettes
# shared with create_sewers.py / create_aqueducts.py
SLAB = [(198, 194, 180), (172, 168, 155), (160, 156, 144), (146, 142, 131)]
SLAB_SHADE = (116, 112, 103)
MORTAR = (94, 88, 78)
BED = [(158, 150, 134), (144, 136, 121), (126, 119, 106)]
BED_SHADE = (98, 92, 82)
IRON = [(112, 114, 118), (82, 84, 88), (58, 60, 64), (38, 39, 43)]
ROCK = [(176, 172, 162), (140, 137, 129), (106, 103, 98), (76, 73, 70)]
BRASS = [(226, 188, 96), (184, 142, 62), (128, 94, 40)]
PAINT = [(112, 148, 100), (80, 116, 74), (56, 86, 56), (36, 58, 40)]
CONCRETE = [(188, 188, 180), (168, 168, 161), (150, 150, 144), (114, 114, 109)]
VALVE = [(226, 92, 70), (188, 52, 42), (120, 30, 28)]
LAMP_LIT = [(255, 232, 150), (255, 176, 56)]
LAMP_DARK = [(132, 84, 34), (92, 56, 26)]
FLOW = [(206, 226, 226), (142, 180, 190), (96, 140, 156)]
CLEAR = [(110, 156, 166), (94, 140, 152), (80, 126, 140), (58, 98, 114)]
TERRA = [(222, 150, 104), (196, 118, 78), (160, 88, 58), (118, 62, 44)]
LEAD = [(170, 174, 182), (136, 140, 150), (104, 108, 118), (72, 75, 84)]
SHADOW = (20, 18, 16)
# new for this sheet
SAND = [(228, 216, 176), (214, 200, 158), (198, 182, 140), (168, 152, 116)]
SCUM = [(142, 118, 76), (122, 98, 62), (100, 80, 50), (80, 62, 40)]
ALGAE = (116, 120, 84)
TURF = [(108, 148, 76), (86, 128, 62), (68, 106, 52), (52, 84, 44)]
SOIL = [(104, 78, 52), (82, 60, 40)]
GRAVEL = [(190, 184, 170), (160, 154, 142), (130, 124, 114), (100, 95, 88), (150, 132, 108)]
CLINKER = [(96, 88, 80), (72, 66, 62), (54, 50, 48), (38, 36, 36), (104, 70, 54)]
LIQUOR = [(140, 124, 98), (124, 108, 84), (108, 94, 74), (92, 80, 62)]
FROTH = [(232, 226, 204), (204, 196, 168), (170, 158, 128)]
STEEL = [(184, 188, 190), (152, 156, 160), (120, 124, 130), (90, 93, 100), (62, 64, 70)]
RUST = [(150, 98, 62), (118, 74, 50)]
OUTLINE = (34, 34, 38)
ENAMEL = [(206, 204, 190), (176, 174, 162), (142, 140, 130), (104, 102, 96)]
GLASS_OFF = [(120, 146, 150), (74, 96, 102), (50, 68, 76)]
GLASS_ON = [(236, 246, 170), (190, 222, 112), (140, 186, 84)]
GAUGE_BOARD = [(232, 228, 210), (196, 190, 172)]
GAUGE_WATER = (62, 122, 176)

# preview
GRASS = (86, 128, 62)
PAVING = (120, 112, 100)
DARK = (30, 32, 36)


def noise(x, y, seed=0):
    """A fixed 0..1 value per pixel, so the sheets are reproducible."""
    n = (x * 374761393 + y * 668265263 + seed * 2147483647) & 0xFFFFFFFF
    n = ((n ^ (n >> 13)) * 1274126177) & 0xFFFFFFFF
    return ((n ^ (n >> 16)) & 0xFFFF) / 65535.0


def mix(a, b, t):
    return tuple(int(round(a[i] + (b[i] - a[i]) * t)) for i in range(3))


class Tile:
    def __init__(self, w=SIZE, h=SIZE):
        self.w, self.h, self.p = w, h, {}

    def put(self, x, y, c):
        if 0 <= x < self.w and 0 <= y < self.h:
            self.p[(x, y)] = c if len(c) == 4 else tuple(c) + (255,)

    def under(self, x, y, c):
        if (x, y) not in self.p:
            self.put(x, y, c)

    def get(self, x, y):
        return self.p.get((x, y))

    def rect(self, x0, y0, x1, y1, c):
        for y in range(y0, y1 + 1):
            for x in range(x0, x1 + 1):
                self.put(x, y, c)

    def line(self, x0, y0, x1, y1, c):
        steps = max(abs(x1 - x0), abs(y1 - y0), 1)
        for i in range(steps + 1):
            self.put(int(round(x0 + (x1 - x0) * i / steps)), int(round(y0 + (y1 - y0) * i / steps)), c)

    def bevel(self, x0, y0, x1, y1, pal, seed=0):
        """A block lit from the upper left: pal is light, two mids, dark."""
        for y in range(y0, y1 + 1):
            for x in range(x0, x1 + 1):
                lit = x == x0 or y == y0
                dark = x == x1 or y == y1
                if lit and not dark:
                    c = pal[0]
                elif dark and not lit:
                    c = pal[3]
                else:
                    c = pal[1] if noise(x, y, seed) < 0.6 else pal[2]
                self.put(x, y, c)

    def shadow(self, cx, cy, rx, ry, alpha=70):
        for y in range(self.h):
            for x in range(self.w):
                if ((x - cx) / rx) ** 2 + ((y - cy) / ry) ** 2 <= 1.0:
                    self.under(x, y, SHADOW + (alpha,))

    def copy(self):
        t = Tile(self.w, self.h)
        t.p = dict(self.p)
        return t

    def image(self):
        im = Image.new('RGBA', (self.w, self.h), (0, 0, 0, 0))
        for (x, y), c in self.p.items():
            im.putpixel((x, y), c)
        return im


# ------------------------------------------------------------- basin walls

BX0, BY0, BX1, BY1 = 1, 2, 30, 29          # outside of a basin wall
TH = 3                                      # wall thickness
IX0, IY0, IX1, IY1 = BX0 + TH, BY0 + TH, BX1 - TH, BY1 - TH


def stone_wall(t, seed):
    """A ring of cut stones, each lit from the upper left."""
    pal = SLAB[:3] + [SLAB_SHADE]
    cuts = [BX0 + TH, 10, 16, 22, BX1 - TH + 1]
    for y0 in (BY0, BY1 - TH + 1):                      # north and south courses
        t.bevel(BX0, y0, BX0 + TH - 1, y0 + TH - 1, pal, seed)
        t.bevel(BX1 - TH + 1, y0, BX1, y0 + TH - 1, pal, seed)
        for a, b in zip(cuts, cuts[1:]):
            t.bevel(a, y0, b - 1, y0 + TH - 1, pal, seed)
    rows = [BY0 + TH, 11, 14, 18, 21, BY1 - TH + 1]
    for x0 in (BX0, BX1 - TH + 1):                      # west and east courses
        for a, b in zip(rows, rows[1:]):
            t.bevel(x0, a, x0 + TH - 1, b - 1, pal, seed)


def notches(t, wet=False):
    """Inlet (west) and outlet (east) on the line of the aqueduct channel."""
    for x0, x1 in ((0, BX0 + TH - 1), (BX1 - TH + 1, 31)):
        for x in range(x0, x1 + 1):
            for y in range(14, 18):
                c = BED[1] if noise(x, y, 5) < 0.6 else BED[0]
                if y == 14:
                    c = BED_SHADE
                if wet and y > 14:
                    c = CLEAR[1] if noise(x, y, 6) < 0.7 else CLEAR[0]
                t.put(x, y, c)
    for x in (0, 31):                                    # kerb ends of the stub
        t.put(x, 13, SLAB[1])
        t.put(x, 18, SLAB_SHADE)


def inner_shadow(t, pal_dark, depth=2):
    """The north and west walls shade the bed below them."""
    for y in range(IY0, IY1 + 1):
        for x in range(IX0, IX1 + 1):
            if y - IY0 < depth or x - IX0 < depth - 1:
                c = t.get(x, y)
                t.put(x, y, mix(c[:3], pal_dark, 0.45))


def sand_bed(t):
    for y in range(IY0, IY1 + 1):
        for x in range(IX0, IX1 + 1):
            n = noise(x, y, 11)
            c = SAND[1]
            if n < 0.16:
                c = SAND[0]
            elif n > 0.86:
                c = SAND[2]
            if (y - IY0) % 5 == 4 and noise(x // 3, y, 12) < 0.55:      # faint rake lines
                c = SAND[2]
            t.put(x, y, c)


def sand_filter(kind):
    t = Tile()
    stone_wall(t, 1)
    sand_bed(t)
    if kind == 'wet':
        for y in range(IY0, IY1 + 1):
            for x in range(IX0, IX1 + 1):
                edge = min(x - IX0, IX1 - x, y - IY0, IY1 - y)
                n = noise(x, y, 21)
                w = CLEAR[1] if n < 0.55 else (CLEAR[0] if n < 0.85 else CLEAR[2])
                sand = t.get(x, y)[:3]
                k = 0.45 if edge == 0 else (0.7 if edge == 1 else 0.86)
                t.put(x, y, mix(sand, w, k))
        for gx, gy in ((8, 9), (9, 9), (19, 11), (13, 16), (14, 16), (22, 19), (9, 22), (17, 23), (18, 23)):
            t.put(gx, gy, FLOW[0])
        for gx, gy in ((10, 9), (20, 11), (15, 16), (23, 19), (10, 22)):
            t.put(gx, gy, FLOW[1])
    elif kind == 'clogged':
        for y in range(IY0, IY1 + 1):
            for x in range(IX0, IX1 + 1):
                edge = min(x - IX0, IX1 - x, y - IY0, IY1 - y)
                blot = noise(x // 3, y // 2, 31) * 0.6 + noise(x, y, 32) * 0.4
                if edge == 0 and noise(x, y, 33) < 0.45:
                    continue                                    # sand shows at the wall
                c = SCUM[1]
                if blot < 0.3:
                    c = SCUM[0]
                elif blot > 0.62:
                    c = SCUM[2]
                if noise(x, y, 34) > 0.95:
                    c = ALGAE
                t.put(x, y, c)
        for crack in (((7, 8), (11, 11), (10, 15)), ((20, 7), (18, 12), (23, 15), (21, 20)),
                      ((8, 20), (13, 22), (15, 25)), ((13, 13), (17, 15))):
            for a, b in zip(crack, crack[1:]):
                t.line(a[0], a[1], b[0], b[1], SCUM[3])
    inner_shadow(t, (70, 62, 50))
    notches(t, wet=kind == 'wet')
    return t


# -------------------------------------------------------------- chlorinator

def chlorinator(on):
    t = Tile()
    # steel skid
    t.rect(4, 26, 27, 27, IRON[1])
    t.rect(4, 26, 27, 26, IRON[0])
    t.rect(4, 28, 27, 28, IRON[3])
    for x in (5, 6, 25, 26):
        t.put(x, 29, IRON[2])
        t.put(x, 30, IRON[3])
    # back frame: a post and a rail holding the cylinder and the cabinet
    t.rect(15, 9, 16, 25, IRON[2])
    t.rect(15, 9, 15, 25, IRON[1])
    # chlorine cylinder
    cols = [OUTLINE, PAINT[1], PAINT[0], PAINT[0], PAINT[1], PAINT[2], PAINT[3], OUTLINE]
    for y in range(10, 26):
        for i, c in enumerate(cols):
            t.put(6 + i, y, c)
    for i, c in enumerate(cols[1:-1]):                    # shoulder
        t.put(7 + i, 9, c)
    t.put(6, 9, OUTLINE), t.put(13, 9, OUTLINE)
    for x, c in ((7, OUTLINE), (8, PAINT[0]), (9, PAINT[0]), (10, PAINT[1]), (11, PAINT[2]), (12, OUTLINE)):
        t.put(x, 8, c)
    for x in range(8, 12):
        t.put(x, 7, OUTLINE)
    t.rect(6, 25, 13, 25, PAINT[3])
    t.put(8, 12, (168, 196, 150)), t.put(8, 13, (168, 196, 150))        # glint
    for i in range(6):                                    # yellow marking band
        t.put(7 + i, 18, (212, 190, 96) if i < 3 else (166, 146, 70))
    for i in range(8):                                    # strap to the post
        t.put(6 + i, 14, IRON[3] if i in (0, 7) else IRON[1])
    t.put(14, 14, IRON[1])
    # neck, valve and handwheel
    t.rect(9, 5, 10, 7, BRASS[1])
    t.put(9, 5, BRASS[0]), t.put(9, 6, BRASS[0]), t.put(10, 7, BRASS[2])
    t.rect(8, 4, 11, 4, BRASS[1])
    t.put(8, 4, BRASS[0]), t.put(11, 4, BRASS[2])
    t.rect(7, 2, 12, 2, VALVE[0])
    t.rect(7, 3, 12, 3, VALVE[1])
    t.put(7, 3, VALVE[2]), t.put(12, 3, VALVE[2]), t.put(12, 2, VALVE[1])
    # gas line from the valve over to the cabinet
    for x in range(12, 21):
        t.put(x, 5, BRASS[1])
        t.put(x, 6, BRASS[2])
    t.put(12, 5, BRASS[0]), t.put(13, 5, BRASS[0])
    for y in range(6, 9):
        t.put(20, y, BRASS[1])
        t.put(21, y, BRASS[2])
    # cabinet
    t.rect(17, 9, 27, 25, OUTLINE)
    for y in range(10, 25):
        for x in range(18, 27):
            c = ENAMEL[1]
            if x == 18 or y == 10:
                c = ENAMEL[0]
            elif x == 26 or y == 24:
                c = ENAMEL[3]
            elif noise(x, y, 41) > 0.8:
                c = ENAMEL[2]
            t.put(x, y, c)
    # glass flow tube
    t.rect(19, 11, 23, 22, IRON[3])
    t.rect(20, 11, 22, 11, BRASS[1])
    t.rect(20, 22, 22, 22, BRASS[1])
    for y in range(12, 22):
        if on:
            t.put(20, y, GLASS_ON[0])
            t.put(21, y, GLASS_ON[1])
            t.put(22, y, GLASS_ON[2])
        else:
            t.put(20, y, GLASS_OFF[0] if y < 16 else GLASS_OFF[1])
            t.put(21, y, GLASS_OFF[1])
            t.put(22, y, GLASS_OFF[2])
    if on:
        for bx, by in ((21, 13), (22, 15), (20, 16), (21, 18), (22, 20), (20, 20)):
            t.put(bx, by, (255, 255, 236))
        t.put(21, 14, VALVE[0])                           # the float riding high
    else:
        t.put(21, 20, VALVE[1])                           # the float at rest
        t.put(21, 21, GLASS_OFF[2])
    # lamp, dial and knob
    lamp = LAMP_LIT if on else LAMP_DARK
    t.put(25, 12, lamp[0]), t.put(25, 13, lamp[1])
    t.put(24, 12, OUTLINE), t.put(26, 12, OUTLINE) if False else None
    t.rect(24, 16, 26, 18, ENAMEL[3])
    t.put(25, 17, GAUGE_BOARD[0]), t.put(25, 16, GAUGE_BOARD[0]), t.put(24, 17, GAUGE_BOARD[0])
    t.put(26, 17, GAUGE_BOARD[1]), t.put(25, 18, GAUGE_BOARD[1])
    t.put(25, 17, VALVE[1] if on else IRON[3])
    t.put(25, 21, BRASS[0]), t.put(25, 22, BRASS[2])
    # dosing line down and out to the pipe on the east side
    t.rect(21, 23, 22, 24, LEAD[2])
    for x in range(28, 32):
        t.put(x, 21, LEAD[0])
        t.put(x, 22, LEAD[1])
        t.put(x, 23, LEAD[3])
    t.put(29, 21, LEAD[1]), t.put(29, 20, LEAD[1]), t.put(29, 24, LEAD[3])   # joint collar
    t.shadow(16.5, 29.5, 13.5, 2.2, 75)
    return t


# -------------------------------------------------------------- leach field

def leach_field():
    t = Tile()
    for x in range(SIZE):
        top = 8 + (1 if noise(x, 0, 51) > 0.7 else 0)
        bot = 23 - (1 if noise(x, 1, 51) > 0.7 else 0)
        for y in range(top, bot + 1):
            n = noise(x, y, 52)
            big = noise(x // 2, y // 2, 53)
            c = GRAVEL[1]
            if n < 0.2:
                c = GRAVEL[0]
            elif n > 0.82:
                c = GRAVEL[3]
            elif n > 0.6:
                c = GRAVEL[2]
            elif big > 0.8:
                c = GRAVEL[4]
            t.put(x, y, c)
        t.put(x, top - 1, SOIL[1])
        t.put(x, top, mix(t.get(x, top)[:3], SOIL[1], 0.5))
        t.put(x, bot + 1, SOIL[0])
        # turf lapping over both edges
        for edge, step, seed in ((top - 2, -1, 54), (bot + 2, 1, 55)):
            height = 2 + int(noise(x, 7, seed) * 2.6)
            for i in range(height):
                n = noise(x, i, seed + 2)
                c = TURF[1] if n < 0.5 else (TURF[2] if n < 0.8 else TURF[0])
                if i == height - 1 and noise(x, 9, seed) < 0.5:
                    c = TURF[3] if step > 0 else TURF[0]
                t.put(x, edge + step * i, c)
        if noise(x, 3, 56) > 0.75:
            t.put(x, top - 1, TURF[2])
        if noise(x, 4, 56) > 0.75:
            t.put(x, bot + 1, TURF[2])
    # the perforated pipe, half bedded in the gravel
    for x in range(SIZE):
        for i, y in enumerate(range(14, 18)):
            buried = noise(x // 3, 0, 57) > 0.78 and noise(x, y, 59) > 0.25
            if buried:
                continue
            t.put(x, y, TERRA[i])
        if x % 8 == 3:                                    # joint collar
            t.put(x, 13, TERRA[1])
            t.put(x, 14, TERRA[0])
            t.put(x, 17, TERRA[3])
            t.put(x, 18, TERRA[3])
        if x % 4 == 1:
            t.put(x, 15, (48, 34, 28))                    # a weep hole
        if noise(x, 18, 58) < 0.6:
            t.put(x, 18, GRAVEL[3])                       # the pipe's shadow
    return t


# --------------------------------------------------------- trickling filter

TF_CX, TF_CY, TF_RX, TF_RY = 15.5, 13.5, 15.2, 11.4
TF_IRX, TF_IRY = 12.6, 8.9
TF_DROP = 5


def trickling_filter(on):
    t = Tile()

    def inside(x, y, rx, ry, cy=TF_CY):
        return ((x - TF_CX) / rx) ** 2 + ((y - cy) / ry) ** 2 <= 1.0

    for y in range(SIZE):
        for x in range(SIZE):
            if inside(x, y, TF_IRX, TF_IRY):
                n = noise(x, y, 61)
                big = noise(x // 2, (y + x // 2) // 2, 62)
                c = CLINKER[1]
                if n < 0.2:
                    c = CLINKER[0]
                elif n > 0.75:
                    c = CLINKER[3]
                elif n > 0.5:
                    c = CLINKER[2]
                if big > 0.86 and n > 0.3:
                    c = CLINKER[4]
                # the wall shades the upper left of the bed
                if not inside(x - 2, y - 2, TF_IRX, TF_IRY):
                    c = mix(c, (20, 18, 18), 0.45)
                t.put(x, y, c)
            elif inside(x, y, TF_RX, TF_RY):
                ang = math.atan2(y - TF_CY, (x - TF_CX) * TF_RY / TF_RX)
                seg = int((ang + math.pi) / (2 * math.pi) * 14 + 0.5)
                edge = abs(((ang + math.pi) / (2 * math.pi) * 14 + 0.5) % 1.0) < 0.12
                outer = not inside(x, y, TF_RX - 1.2, TF_RY - 1.1)
                inner = inside(x, y, TF_IRX + 1.2, TF_IRY + 1.1)
                lit = (x - TF_CX) + (y - TF_CY) * 1.3 < 0
                c = SLAB[1] if noise(seg, 0, 63) < 0.5 else SLAB[2]
                if noise(x, y, 64) > 0.85:
                    c = SLAB[3]
                if outer:
                    c = SLAB[0] if lit else SLAB[3]
                if inner:
                    c = SLAB[3] if lit else SLAB[0]
                if edge and not outer:
                    c = MORTAR
                t.put(x, y, c)
            elif any(inside(x, y, TF_RX, TF_RY, TF_CY + d) for d in range(1, TF_DROP + 1)):
                # the south face of the wall
                course = (y + int((x - TF_CX) ** 2 / 60.0)) % 3 == 0
                c = SLAB[3] if x < 20 else SLAB_SHADE
                if noise(x, y, 65) > 0.8:
                    c = SLAB_SHADE
                if course or (x + (y // 3) * 3) % 6 == 0:
                    c = MORTAR
                if not inside(x, y, TF_RX, TF_RY, TF_CY + 1) and inside(x, y, TF_RX, TF_RY, TF_CY + 2) and False:
                    c = SLAB_SHADE
                if not inside(x, y + 1, TF_RX, TF_RY, TF_CY + TF_DROP):
                    c = (70, 66, 60)
                t.put(x, y, c)
    # sprinkler arm: two pipes from the centre column, a little off level
    ax0, ay0, ax1, ay1 = 4, 16, 27, 11
    steps = ax1 - ax0
    arm = []
    for i in range(steps + 1):
        x = ax0 + i
        y = int(round(ay0 + (ay1 - ay0) * i / steps))
        arm.append((x, y))
    if on:
        for x, y in arm:
            side = 1 if x < 15 else -1                    # each arm sprays the way it trails
            if abs(x - 15.5) < 2:
                continue
            for d in range(2, 7):
                n = noise(x, d, 66)
                yy = y + side * d + (1 if side > 0 else 0)
                if not inside(x, yy, TF_IRX - 0.4, TF_IRY - 0.4):
                    continue
                if n < 0.62 - d * 0.07:
                    t.put(x, yy, FLOW[0] if n < 0.2 else FLOW[1])
                elif n > 0.8:
                    t.put(x, yy, mix(t.get(x, yy)[:3], FLOW[2], 0.55))
    for x, y in arm:
        if inside(x, y + 3, TF_IRX, TF_IRY) and not on:
            t.put(x, y + 3, mix(t.get(x, y + 3)[:3], (10, 10, 12), 0.5))
        t.put(x, y, STEEL[0] if x % 5 else STEEL[1])
        t.put(x, y + 1, IRON[2])
        if x % 5 == 0 and abs(x - 15.5) > 2:
            t.put(x, y + 1, IRON[3])                      # a nozzle
    # stay wires up to the mast head
    t.line(15, 7, 6, 15, IRON[1])
    t.line(16, 7, 25, 11, IRON[1])
    # centre column and mast
    t.rect(14, 12, 17, 16, OUTLINE)
    t.rect(14, 12, 16, 15, IRON[1])
    t.rect(14, 12, 16, 12, IRON[0])
    t.rect(14, 12, 14, 15, IRON[0])
    t.rect(15, 6, 16, 12, IRON[2])
    t.rect(15, 6, 15, 12, STEEL[1])
    t.put(15, 5, BRASS[0]), t.put(16, 5, BRASS[2])
    return t


# ----------------------------------------------------------- aeration basin

DIFFUSERS = (9, 15, 21)


def aeration_basin(on):
    t = Tile()
    pal = CONCRETE
    # a cast rim: one bevelled ring with a few day joints
    for y in range(BY0, BY1 + 1):
        for x in range(BX0, BX1 + 1):
            if IX0 <= x <= IX1 and IY0 <= y <= IY1:
                continue
            outer_lit = x == BX0 or y == BY0
            outer_dark = x == BX1 or y == BY1
            inner_lit = (x == IX1 + 1 and IY0 - 1 <= y <= IY1 + 1) or (y == IY1 + 1 and IX0 - 1 <= x <= IX1 + 1)
            inner_dark = (x == IX0 - 1 and IY0 - 1 <= y <= IY1 + 1) or (y == IY0 - 1 and IX0 - 1 <= x <= IX1 + 1)
            c = pal[1] if noise(x, y, 71) < 0.7 else pal[2]
            if outer_dark or inner_dark:
                c = pal[3]
            elif outer_lit or inner_lit:
                c = pal[0]
            t.put(x, y, c)
    for jx in (11, 21):
        for y in (BY0 + 1, BY1 - 1):
            t.put(jx, y, pal[3])
    for jy in (15,):
        for x in (BX0 + 1, BX1 - 1):
            t.put(x, jy, pal[3])
    # mixed liquor
    for y in range(IY0, IY1 + 1):
        for x in range(IX0, IX1 + 1):
            swirl = noise((x + y // 2) // 3, y // 2, 72) * 0.55 + noise(x, y, 73) * 0.45
            c = LIQUOR[1]
            if swirl < 0.3:
                c = LIQUOR[0]
            elif swirl > 0.64:
                c = LIQUOR[2]
            t.put(x, y, c)
    # diffuser lines lying on the floor, seen through the liquor
    for dx in DIFFUSERS:
        for y in range(IY0 + 2, IY1):
            t.put(dx, y, mix(LIQUOR[3], IRON[2], 0.5))
            t.put(dx + 1, y, LIQUOR[3])
            if (y - IY0) % 4 == 0:
                t.put(dx - 1, y, LIQUOR[3])
                t.put(dx + 2, y, LIQUOR[3])
    inner_shadow(t, (52, 44, 36))
    if on:
        for dx in DIFFUSERS:
            for y in range(IY0 + 1, IY1 + 1):
                for x in range(dx - 1, dx + 3):
                    if not (IX0 <= x <= IX1):
                        continue
                    n = noise(x, y, 74)
                    core = x in (dx, dx + 1)
                    if n < (0.62 if core else 0.14):
                        t.put(x, y, FROTH[0] if n < (0.3 if core else 0.04) else FROTH[1])
                    elif n > 0.93:
                        t.put(x, y, FROTH[2])
        for y in range(IY0, IY1 + 1):                     # froth drifting between the lines
            for x in range(IX0, IX1 + 1):
                if noise(x // 2, y // 2, 75) > 0.9 and noise(x, y, 76) < 0.6:
                    t.put(x, y, FROTH[2])
    # air header along the north rim, with a drop leg to each line
    for x in range(BX0 + 1, BX1 - 1):
        t.put(x, 3, IRON[0])
        t.put(x, 4, IRON[2])
    for dx in DIFFUSERS:
        for y in range(3, IY0 + 2):
            t.put(dx, y, IRON[0] if y == 3 else IRON[1])
            t.put(dx + 1, y, IRON[3])
        t.put(dx - 1, 3, STEEL[1]), t.put(dx - 1, 4, IRON[3])           # flange
    t.put(BX0 + 1, 3, BRASS[0]), t.put(BX0 + 1, 4, BRASS[2])             # air cock
    return t


# -------------------------------------------------------------- water tower

TANK_X0, TANK_X1, TANK_Y0, TANK_Y1 = 3, 28, 8, 33
GAUGE_X, GAUGE_Y0, GAUGE_Y1 = 23, 11, 30


def steel_tone(x):
    f = (x - TANK_X0) / float(TANK_X1 - TANK_X0)
    if f < 0.08:
        return 2
    if f < 0.38:
        return 0
    if f < 0.6:
        return 1
    if f < 0.82:
        return 2
    return 3


def water_tower(low):
    t = Tile(SIZE, TALL)
    # footings
    for x0, y0, x1, y1 in ((6, 56, 9, 57), (22, 56, 25, 57), (0, 60, 5, 62), (26, 60, 31, 62)):
        t.rect(x0, y0, x1, y1, CONCRETE[1])
        t.rect(x0, y0, x1, y0, CONCRETE[0])
        t.rect(x0, y1, x1, y1, CONCRETE[3])
    # rear legs and their struts, in shade
    for (x0, x1) in ((9, 7), (22, 24)):
        for y in range(36, 57):
            x = int(round(x0 + (x1 - x0) * (y - 36) / 20.0))
            t.put(x, y, STEEL[3])
            t.put(x + 1, y, STEEL[4])
    for y in (44, 52):
        t.rect(9, y, 22, y, STEEL[4])
    # riser pipe
    for y in range(36, 60):
        t.put(18, y, LEAD[1])
        t.put(19, y, LEAD[3])
        if y in (43, 51):
            t.put(17, y, LEAD[1]), t.put(20, y, LEAD[3])
    t.rect(17, 59, 20, 60, IRON[2])
    t.put(20, 57, VALVE[0]), t.put(21, 57, VALVE[1]), t.put(21, 58, VALVE[2])
    # cross bracing between the front legs
    for ya, yb in ((37, 44), (45, 52), (53, 59)):
        fa = (ya - 36) / 24.0
        fb = (yb - 36) / 24.0
        la, ra = 5 - 3 * fa, 26 + 3 * fa
        lb, rb = 5 - 3 * fb, 26 + 3 * fb
        t.line(int(round(la)) + 2, ya, int(round(rb)) - 1, yb, IRON[1])
        t.line(int(round(ra)) - 1, ya, int(round(lb)) + 2, yb, IRON[2])
    for y in (44, 52):
        f = (y - 36) / 24.0
        t.rect(int(round(5 - 3 * f)), y, int(round(26 + 3 * f)) + 1, y, STEEL[1])
        t.rect(int(round(5 - 3 * f)), y + 1, int(round(26 + 3 * f)) + 1, y + 1, STEEL[4])
    # front legs
    for (x0, x1) in ((5, 2), (26, 29)):
        for y in range(36, 61):
            x = int(round(x0 + (x1 - x0) * (y - 36) / 24.0))
            t.put(x, y, STEEL[0] if x0 < 16 else STEEL[1])
            t.put(x + 1, y, STEEL[3])
            if y % 6 == 2:
                t.put(x, y, STEEL[2])                     # a splice plate rivet
    # tank bottom, in the tank's own shade
    for y, x0, x1 in ((34, 4, 27), (35, 6, 25), (36, 9, 22)):
        for x in range(x0, x1 + 1):
            t.put(x, y, STEEL[4] if x > 14 else STEEL[3])
        t.put(x0, y, OUTLINE), t.put(x1, y, OUTLINE)
    # tank shell
    for y in range(TANK_Y0, TANK_Y1 + 1):
        for x in range(TANK_X0, TANK_X1 + 1):
            tone = steel_tone(x)
            if noise(x, y, 81) > 0.9:
                tone = min(tone + 1, 4)
            t.put(x, y, STEEL[tone])
        t.put(TANK_X0, y, OUTLINE)
        t.put(TANK_X1, y, OUTLINE)
    for i, y in enumerate((TANK_Y0, 16, 24, TANK_Y1)):   # riveted ring seams
        for x in range(TANK_X0 + 1, TANK_X1):
            t.put(x, y, STEEL[min(steel_tone(x) + 2, 4)])
            if y > TANK_Y0 and (x + i) % 3 == 0:
                t.put(x, y - 1, STEEL[max(steel_tone(x) - 1, 0)] if steel_tone(x) else (214, 216, 216))
    for y0, y1, xs in ((9, 15, (9, 20)), (17, 23, (14, 26)), (25, 32, (8, 19))):   # plate seams
        for x in xs:
            for y in range(y0, y1):
                t.put(x, y, STEEL[min(steel_tone(x) + 1, 4)])
    for x, y, n in ((6, 17, 3), (12, 25, 4), (17, 17, 2), (26, 25, 4), (10, 9, 2)):   # rust weeps
        for i in range(n):
            t.put(x, y + i, RUST[0] if i < n - 1 else RUST[1])
    # roof: a low cone with a finial
    for y in range(1, 8):
        half = 2.0 + (y - 1) * 2.0
        x0 = int(math.ceil(15.5 - half))
        x1 = int(math.floor(15.5 + half))
        for x in range(x0, x1 + 1):
            f = (x - x0) / float(max(x1 - x0, 1))
            tone = 1 if f < 0.12 else (0 if f < 0.45 else (2 if f < 0.75 else 3))
            if y == 7:
                tone = 4
            t.put(x, y, STEEL[tone])
        t.put(x0, y, OUTLINE), t.put(x1, y, OUTLINE)
    for i in range(1, 7):                                 # roof ribs
        t.put(int(round(15.5 - i * 0.9)), i, STEEL[2])
        t.put(int(round(15.5 + i * 0.95)), i, STEEL[4])
    t.rect(2, 7, 29, 7, OUTLINE)
    t.put(15, 0, BRASS[0]), t.put(16, 0, BRASS[2])
    # ladder, ground to roof
    for y in range(9, 61):
        t.put(11, y, IRON[1] if y > TANK_Y1 else IRON[2])
        t.put(14, y, IRON[3])
        if y % 2 == 0:
            t.put(12, y, IRON[2] if y <= TANK_Y1 else IRON[1])
            t.put(13, y, IRON[2] if y <= TANK_Y1 else IRON[1])
    # level gauge board on the shell
    t.rect(GAUGE_X - 1, GAUGE_Y0 - 1, GAUGE_X + 3, GAUGE_Y1 + 1, OUTLINE)
    level = 26 if low else 14
    for y in range(GAUGE_Y0, GAUGE_Y1 + 1):
        t.put(GAUGE_X, y, GAUGE_BOARD[0])
        t.put(GAUGE_X + 1, y, GAUGE_WATER if y > level else GAUGE_BOARD[0])
        t.put(GAUGE_X + 2, y, IRON[3] if (y - GAUGE_Y0) % 3 == 0 else GAUGE_BOARD[1])
        if y > level:
            t.put(GAUGE_X, y, mix(GAUGE_WATER, (255, 255, 255), 0.25))
    for x in range(GAUGE_X, GAUGE_X + 3):                 # the pointer
        t.put(x, level, VALVE[0])
        t.put(x, level - 1, VALVE[1] if x != GAUGE_X + 1 else VALVE[0])
    if low:
        t.put(GAUGE_X + 1, GAUGE_Y1, VALVE[2])
    t.shadow(16, 60.5, 16, 3.2, 70)
    return t


# ------------------------------------------------------------------ sheets

def treatment_states():
    return [
        ('sand_filter', sand_filter('dry')),
        ('sand_filter_wet', sand_filter('wet')),
        ('sand_filter_clogged', sand_filter('clogged')),
        ('chlorinator', chlorinator(False)),
        ('chlorinator_on', chlorinator(True)),
        ('leach_field', leach_field()),
        ('trickling_filter', trickling_filter(False)),
        ('trickling_filter_on', trickling_filter(True)),
        ('aeration_basin', aeration_basin(False)),
        ('aeration_basin_on', aeration_basin(True)),
    ]


def tower_states():
    return [('water_tower', water_tower(False)), ('water_tower_low', water_tower(True))]


def sheet(states, w, h, cols):
    out = Image.new('RGBA', (cols * w, ((len(states) + cols - 1) // cols) * h), (0, 0, 0, 0))
    for i, (_, tile) in enumerate(states):
        out.paste(tile.image(), ((i % cols) * w, (i // cols) * h))
    return out


def description(states, w, h):
    text = '# BEGIN DMI\nversion = 4.0\n\twidth = %d\n\theight = %d\n' % (w, h)
    for name, _ in states:
        text += 'state = "%s"\n\tdirs = 1\n\tframes = 1\n' % name
    return text + '# END DMI\n'


def write_dmi(path, states, w, h, cols):
    meta = PngImagePlugin.PngInfo()
    meta.add_text('Description', description(states, w, h), zip=True)
    path = Path(path)
    if path.parent and not path.parent.is_dir():
        path.parent.mkdir(parents=True)
    sheet(states, w, h, cols).save(path, format='PNG', pnginfo=meta, optimize=True)


def check_dmi(path, states, w, h, cols):
    try:
        im = Image.open(path)
        im.load()
    except OSError as error:
        return '%s: %s' % (path, error)
    if im.info.get('Description') != description(states, w, h):
        return '%s: metadata differs from what this script writes' % path
    if im.convert('RGBA').tobytes() != sheet(states, w, h, cols).tobytes():
        return '%s: pixels differ from what this script draws' % path
    return None


SHEETS = (('treatment', treatment_states, SIZE, SIZE, 5), ('tower', tower_states, SIZE, TALL, 2))


def preview(path):
    scale, pad, label = 4, 10, 14
    font = ImageFont.load_default()
    small = treatment_states()
    tall = tower_states()
    cell_w = SIZE * scale + pad * 2 + 24
    cols = 5
    row_h = SIZE * scale + label + pad * 2
    tall_h = TALL * scale + label + pad * 2
    strip_h = SIZE + pad * 2 + label
    width = cols * cell_w
    height = 2 * row_h + tall_h + strip_h
    out = Image.new('RGBA', (width, height), GRASS + (255,))
    draw = ImageDraw.Draw(out)
    for i in range(0, width, 8):                          # paved half, to judge both grounds
        pass
    draw.rectangle((0, row_h * 2, width, row_h * 2 + tall_h), fill=PAVING + (255,))
    draw.rectangle((0, row_h * 2 + tall_h, width, height), fill=GRASS + (255,))

    def place(tile, name, cx, cy):
        im = tile.image()
        big = im.resize((im.width * scale, im.height * scale), Image.NEAREST)
        x = cx + (cell_w - big.width) // 2
        out.alpha_composite(big, (x, cy + pad))
        draw.rectangle((cx + 2, cy + pad + big.height + 3, cx + cell_w - 3, cy + pad + big.height + label + 3),
                       fill=DARK + (255,))
        draw.text((cx + 5, cy + pad + big.height + 4), name, fill=(240, 240, 230, 255), font=font)

    for i, (name, tile) in enumerate(small):
        place(tile, name, (i % cols) * cell_w, (i // cols) * row_h)
    for i, (name, tile) in enumerate(tall):
        place(tile, name, i * cell_w, row_h * 2)
    for i, (name, tile) in enumerate(tall):               # and on grass
        im = tile.image()
        big = im.resize((im.width * scale, im.height * scale), Image.NEAREST)
        draw.rectangle(((2 + i) * cell_w + 6, row_h * 2 + 6, (3 + i) * cell_w - 6, row_h * 2 + tall_h - 6),
                       fill=GRASS + (255,))
        out.alpha_composite(big, ((2 + i) * cell_w + (cell_w - big.width) // 2, row_h * 2 + pad))
    # every state at 1x
    y = row_h * 2 + tall_h + pad
    x = pad
    draw.text((x, height - label - 2), '1x', fill=(240, 240, 230, 255), font=font)
    for name, tile in small:
        out.alpha_composite(tile.image(), (x, y))
        x += SIZE + 6
    ty = row_h * 2 + tall_h - TALL - pad
    for name, tile in tall:
        out.alpha_composite(tile.image(), (4 * cell_w + pad + (SIZE + 8) * tall.index((name, tile)), ty))
    draw.text((4 * cell_w + pad, ty - 14), '1x', fill=(240, 240, 230, 255), font=font)
    Path(path).parent.mkdir(parents=True, exist_ok=True)
    out.convert('RGB').save(path, format='PNG', optimize=True)


def main(argv=None):
    base = ROOT / 'icons' / 'obj' if IN_REPO else Path('.')
    parser = argparse.ArgumentParser(description='Draw the water treatment and water tower icon sheets.')
    parser.add_argument('--treatment', default=str(base / 'water_treatment.dmi'), help='water_treatment.dmi path')
    parser.add_argument('--tower', default=str(base / 'water_tower.dmi'), help='water_tower.dmi path')
    parser.add_argument('--preview', default=None if IN_REPO else 'sprites-preview.png',
                        help='also write a labelled 4x review sheet here')
    parser.add_argument('--check', action='store_true', help='verify the sheets on disk; write nothing')
    args = parser.parse_args(argv)
    paths = {'treatment': args.treatment, 'tower': args.tower}
    if args.check:
        failed = False
        for key, make, w, h, cols in SHEETS:
            problem = check_dmi(paths[key], make(), w, h, cols)
            print(problem or '%s: up to date' % paths[key])
            failed = failed or bool(problem)
        return 1 if failed else 0
    for key, make, w, h, cols in SHEETS:
        states = make()
        write_dmi(paths[key], states, w, h, cols)
        print('wrote %s (%d states, %dx%d)' % (paths[key], len(states), w, h))
    if args.preview:
        preview(args.preview)
        print('wrote %s' % args.preview)
    return 0


if __name__ == '__main__':
    sys.exit(main())
