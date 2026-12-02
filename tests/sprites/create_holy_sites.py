"""Hand-placed holy sites a religion can dedicate. Every pixel is placed by
this script from a fixed palette (Pillow only); no external or generated
artwork. The outline, wood and stone tones are the ones
create_stone_age_rites.py uses, lit from the upper left, drawn without a tile
background so the floor shows around them.

icons/obj/holy_sites.dmi (32x32):
  menhir, ribbons (overlay for the foot of a tree), offering_niche,
  offering_box (a wooden alms box with a coin slot),
  handprints (overlay for a cave wall), fire_altar, fire_altar_lit (4 frames),
  shrine_wall, shrine_wall_icon, shrine_wall_lamp (2 frames) - each shrine in
  4 directions, the direction being the side of its own tile the wall is on,
  as the wall lights in icons/obj/lighting.dmi do - prayer_wheel and
  prayer_wheel_spin (4 frames).
icons/obj/holy_sites_64.dmi (64x64, one state per structure, as
icons/obj/plankage_64.dmi does for the large saw mill):
  stupa (2x2 tiles: bound_width = 64, bound_height = 64) and
  torii (2 tiles wide: bound_width = 64, bound_height = 32; the gate stands
  on the lower row and its lintel rises over the tile behind).

Run with Pillow to reproduce both sheets. `--check` verifies the committed
sheets match, `--preview <png>` writes a labelled 4x review sheet.
Released under Civ13 AGPL-3.0.
"""
import math
import sys
from pathlib import Path
from PIL import Image, ImageDraw, PngImagePlugin

ROOT = Path(__file__).resolve().parents[2]
SHEET_32 = ROOT / 'icons/obj/holy_sites.dmi'
SHEET_64 = ROOT / 'icons/obj/holy_sites_64.dmi'

OUT = (62, 49, 34)
# wood, light to dark
WD = [(198, 151, 106), (168, 122, 76), (122, 84, 50), (92, 61, 34)]
# bark / dark roof wood
BK = [(134, 100, 68), (108, 78, 51), (84, 59, 38), (66, 47, 31)]
# field stone: neutral, a cooler and a warmer grey
ST = [(170, 168, 160), (136, 134, 128), (104, 102, 98), (76, 74, 72)]
SC = [(160, 166, 168), (126, 132, 136), (96, 100, 106), (70, 72, 78)]
SW = [(190, 178, 156), (156, 144, 124), (120, 108, 92), (86, 76, 66)]
# lichen and grass
LI = [(196, 198, 132), (150, 160, 92)]
LF = [(122, 156, 70), (90, 126, 52), (62, 94, 40), (44, 70, 32)]
# fired clay
CL = [(198, 124, 84), (164, 94, 62), (124, 68, 46), (90, 48, 34)]
# flame, core to tip, and charcoal
FL = [(255, 246, 180), (255, 204, 72), (244, 136, 36), (204, 68, 26)]
CH = [(96, 88, 84), (62, 56, 54), (40, 36, 36)]
# whitewash
WH = [(248, 244, 232), (226, 219, 202), (192, 183, 166), (152, 143, 130)]
# gilding and brass
GO = [(252, 226, 120), (224, 178, 60), (174, 126, 40), (122, 86, 32)]
# vermilion lacquer
VR = [(232, 96, 60), (200, 56, 38), (154, 36, 30), (108, 26, 26)]
# black lacquer / roof
BL = [(98, 88, 90), (64, 56, 60), (42, 36, 40)]
# ribbon cloths: light, dark
RIBBON = [((222, 62, 58), (160, 34, 44)), ((244, 240, 228), (196, 190, 176)), ((70, 120, 200), (44, 78, 150)),
          ((240, 200, 70), (190, 146, 44)), ((92, 170, 96), (56, 120, 66))]
# ochres: red, dark red, yellow
OC = [(190, 92, 48), (150, 62, 36), (214, 160, 72)]
# wax
WX = [(246, 238, 214), (214, 202, 172)]
# preview backgrounds
GRASS = (86, 128, 62)
DIRT = (134, 102, 70)
DARK = (30, 32, 36)


def noise(x, y, seed=0):
    """A fixed 0..1 value per pixel, so the sheets are reproducible."""
    n = (x * 374761393 + y * 668265263 + seed * 2147483647) & 0xFFFFFFFF
    n = ((n ^ (n >> 13)) * 1274126177) & 0xFFFFFFFF
    return ((n ^ (n >> 16)) & 0xFFFF) / 65535.0


class Frame:
    def __init__(self, w=32, h=32):
        self.w, self.h = w, h
        self.px = {}

    def put(self, x, y, c, a=255):
        if 0 <= x < self.w and 0 <= y < self.h:
            self.px[(x, y)] = (c[0], c[1], c[2], a)

    def pts(self, c, *points):
        for x, y in points:
            self.put(x, y, c)

    def outline(self, c=OUT, a=255):
        """Ring every drawn shape with the dark outline colour."""
        edge = set()
        for (x, y) in self.px:
            for n in ((x - 1, y), (x + 1, y), (x, y - 1), (x, y + 1)):
                if n not in self.px:
                    edge.add(n)
        for x, y in edge:
            self.put(x, y, c, a)
        return self

    def over(self, other):
        """Lay `other` on top of this frame."""
        self.px.update(other.px)
        return self

    def under(self, other):
        """Slip `other` beneath this frame."""
        for k, v in other.px.items():
            self.px.setdefault(k, v)
        return self

    def glow(self, x, y, c, a):
        """A soft light pixel that only falls on empty air."""
        if (x, y) not in self.px:
            self.put(x, y, c, a)

    def mirrored(self):
        f = Frame(self.w, self.h)
        for (x, y), c in self.px.items():
            f.px[(self.w - 1 - x, y)] = c
        return f

    def copy(self):
        f = Frame(self.w, self.h)
        f.px = dict(self.px)
        return f

    def image(self):
        im = Image.new('RGBA', (self.w, self.h), (0, 0, 0, 0))
        for (x, y), c in self.px.items():
            im.putpixel((x, y), c)
        return im


def step(pal, i, d):
    return pal[max(0, min(len(pal) - 1, i + d))]


def box(f, x0, x1, y0, y1, pal, top=True, foot=True):
    """A block face lit from the left: light edge, middle, shaded edge, with
    a lighter top row and a darker bottom row."""
    for y in range(y0, y1 + 1):
        for x in range(x0, x1 + 1):
            t = (x - x0) / max(1, x1 - x0)
            i = 0 if t < 0.22 else 1 if t < 0.68 else 2
            if top and y == y0:
                i -= 1
            if foot and y == y1 and y1 > y0:
                i += 1
            f.put(x, y, step(pal, i, 0))


def blob(f, cx, cy, rx, ry, pal, lx=-0.45, ly=-0.5):
    """A rounded lump shaded in bands away from a light spot."""
    for y in range(f.h):
        for x in range(f.w):
            u, v = (x + 0.5 - cx) / rx, (y + 0.5 - cy) / ry
            if u * u + v * v <= 1.0:
                d = math.hypot(u - lx, v - ly)
                f.put(x, y, pal[0] if d < 0.42 else pal[1] if d < 0.95 else pal[2] if d < 1.4 else pal[-1])


def shadow(f, cx, cy, rx, ry, a=64):
    """A soft ground shadow slipped under everything drawn so far."""
    s = Frame(f.w, f.h)
    for y in range(f.h):
        for x in range(f.w):
            u, v = (x + 0.5 - cx) / rx, (y + 0.5 - cy) / ry
            if u * u + v * v <= 1.0:
                s.put(x, y, (20, 16, 12), a)
    f.under(s)


def tuft(f, x, y, kind=0):
    """A small tuft of grass rooted at (x, y)."""
    blades = (((0, 0), (0, -1), (-1, -2), (1, -1), (2, -2)), ((0, 0), (0, -1), (0, -2), (-1, -1), (1, -2)),
              ((0, 0), (-1, -1), (1, -1), (1, -2)))[kind % 3]
    for i, (dx, dy) in enumerate(blades):
        f.put(x + dx, y + dy, LF[2] if dy == 0 else LF[0] if i % 2 else LF[1])


def flame(f, cx, base, height, width, k, seed=0):
    """A tongue of fire rising from (cx, base); `k` is the animation frame."""
    for y in range(base, base - height - 1, -1):
        t = (base - y) / height
        sway = math.sin(t * 3.4 + k * 1.57 + seed) * 1.5 * t
        half = width * (1.0 - t) ** 0.75 * (1.0 + 0.22 * math.sin(t * 7.0 + k * 2.1 + seed * 1.3)) + 0.35
        for x in range(f.w):
            d = abs(x + 0.5 - (cx + sway)) / half
            if d > 1.0:
                continue
            if d < 0.38 and t < 0.42:
                c = FL[0]
            elif d < 0.72 and t < 0.72:
                c = FL[1]
            elif t < 0.9:
                c = FL[2]
            else:
                c = FL[3]
            f.put(x, y, c)


# ------------------------------------------------------------------- menhir

#          y: (left, right) edges of the stone, hand-shaped
MENHIR = {2: (15, 17), 3: (14, 18), 4: (13, 19), 5: (13, 19), 6: (12, 19), 7: (12, 20), 8: (12, 20), 9: (11, 20),
          10: (11, 20), 11: (11, 21), 12: (11, 21), 13: (10, 21), 14: (10, 21), 15: (10, 21), 16: (10, 22),
          17: (10, 22), 18: (9, 22), 19: (9, 22), 20: (9, 22), 21: (9, 22), 22: (9, 23), 23: (9, 23), 24: (9, 23),
          25: (8, 23), 26: (8, 23), 27: (9, 23), 28: (10, 22)}


def menhir():
    """One tall standing stone, weathered and lichened, set in the turf."""
    f = Frame()
    for y, (x0, x1) in MENHIR.items():
        for x in range(x0, x1 + 1):
            s = (x - x0) / (x1 - x0)
            lit = s + (y - 2) / 26.0 * 0.18 + (noise(x // 2, y // 3, 3) - 0.5) * 0.14
            i = 0 if lit < 0.24 else 1 if lit < 0.62 else 2 if lit < 0.92 else 3
            n = noise(x, y, 5)
            if n > 0.95:
                i = min(3, i + 1)
            elif n < 0.04:
                i = max(0, i - 1)
            f.put(x, y, ST[i])
    # the slanting top catches the light
    f.pts(ST[0], (15, 2), (16, 2), (14, 3), (15, 3), (13, 4), (14, 4))
    # weathered cracks, each with a lit lip
    f.pts(ST[3], (15, 8), (15, 9), (16, 10), (16, 11), (17, 12), (13, 17), (14, 18), (14, 19), (15, 20), (19, 22),
          (19, 23), (18, 24))
    f.pts(ST[0], (14, 9), (15, 10), (15, 11), (12, 18), (13, 19))
    # cup marks pecked into the face
    f.pts(ST[3], (14, 14), (17, 16), (13, 23))
    f.pts(ST[0], (14, 15), (17, 17), (13, 24))
    f.pts(LI[0], (12, 12), (11, 21), (17, 6))
    f.pts(LI[1], (13, 12), (12, 13), (11, 22), (12, 22), (18, 6), (20, 18), (16, 26), (17, 26))
    f.outline()
    for i, (x, y) in enumerate(((8, 29), (12, 30), (20, 30), (24, 29), (16, 29))):
        tuft(f, x, y, i)
    shadow(f, 18.5, 29.0, 9.5, 2.2)
    return f


# ------------------------------------------------------------------ ribbons

def ribbons():
    """Cloth strips knotted to a cord round a tree trunk: an overlay for the
    foot of a tree tile (trunk at x 13-17), everything else left clear."""
    f = Frame()
    cord = (205, 185, 143), (156, 131, 96)
    for x in range(12, 20):                                 # the cord sags a little round the trunk
        y = 22 if x in (12, 19) else 23
        f.put(x, y, cord[0] if x < 16 else cord[1])
    #        knot x, cloth, the path the strip hangs along as (dx, dy) steps
    strips = ((12, 0, ((-1, 0), (-1, 1), (-1, 0), (-1, 1), (-1, 1), (0, 1), (-1, 1))),
              (13, 1, ((0, 1), (0, 1), (0, 1), (-1, 1), (0, 1), (0, 1))),
              (15, 3, ((0, 1), (0, 1), (0, 1), (0, 1), (0, 1), (1, 1), (0, 1))),
              (17, 2, ((0, 1), (0, 1), (0, 1), (1, 1), (0, 1))),
              (19, 4, ((1, 0), (1, 1), (1, 0), (1, 1), (1, 1), (0, 1))))
    for x, cloth, path in strips:
        light, dark = RIBBON[cloth]
        y = 22 if x in (12, 19) else 23
        f.put(x, y, dark)                                   # the knot
        for i, (dx, dy) in enumerate(path):
            x, y = x + dx, y + dy
            f.put(x, y, light)
            f.put(x + 1, y, dark if (x + 1, y) not in f.px or dy else light)   # two pixels of cloth, the far one shaded
        f.put(x, y + 1, dark)                               # the frayed end
    return f


# ----------------------------------------------------------- offering niche

def offering_niche():
    """A little dry-stone niche at the edge of the tile, for the bank of a
    spring or beside a well: a candle and a bowl of offerings inside."""
    f = Frame()
    # the arch: stones set round a dark recess
    for y in range(15, 30):
        for x in range(3, 16):
            u, v = (x + 0.5 - 9.5) / 6.4, (y + 0.5 - 22.0) / 7.2
            if y >= 22:
                inside = abs(u) <= 1.0
            else:
                inside = u * u + v * v <= 1.0
            if not inside:
                continue
            u2, v2 = (x + 0.5 - 9.5) / 3.6, (y + 0.5 - 23.0) / 4.6
            recess = (abs(u2) <= 1.0) if y >= 23 else (u2 * u2 + v2 * v2 <= 1.0)
            if recess and y <= 27:
                f.put(x, y, (44, 38, 36) if y < 21 or x < 8 else (58, 50, 44))
                continue
            pal = (ST, SW, SC)[(x // 3 + y // 3) % 3]
            lit = (x - 3) / 12.0 + (noise(x, y, 9) - 0.5) * 0.25
            f.put(x, y, pal[0] if lit < 0.28 or y == 15 else pal[1] if lit < 0.7 else pal[2])
    # joints between the stones
    f.pts(ST[3], (5, 19), (4, 22), (5, 25), (14, 20), (15, 23), (14, 26), (8, 16), (11, 16), (7, 28), (10, 29), (12, 28))
    # the sill
    for x in range(3, 16):
        f.put(x, 28, SW[0] if x < 9 else SW[1])
        f.put(x, 29, SW[2])
    # candle and its flame
    f.pts(WX[0], (8, 24), (8, 25), (8, 26), (8, 27))
    f.pts(WX[1], (9, 25), (9, 26), (9, 27))
    f.pts(FL[1], (8, 22), (8, 23))
    f.pts(FL[0], (8, 23))
    f.pts(FL[2], (8, 21))
    f.pts((112, 84, 52), (7, 22), (9, 22), (7, 23), (9, 23), (10, 24), (7, 24))      # the recess lit warm
    # offering bowl with a few berries and a sprig
    f.pts(CL[0], (10, 26)), f.pts(CL[1], (11, 26), (10, 27)), f.pts(CL[2], (12, 26), (11, 27))
    f.pts((214, 66, 72), (10, 25)), f.pts((240, 200, 70), (11, 25)), f.pts(LF[0], (12, 25))
    f.pts(LI[1], (4, 17), (13, 17), (15, 27))
    f.outline()
    shadow(f, 11.0, 30.2, 7.5, 1.4, 56)
    return f


# ------------------------------------------------------------- offering box

def offering_box():
    """A small iron-bound wooden alms box on stub feet, seen from the south:
    a coin slot in a brass plate on its lid, a hasp and padlock on the front."""
    f = Frame()
    IR = CH                                                 # iron: straps, hasp, lock
    for y in range(10, 18):                                 # lid, seen from above
        for x in range(8, 24):
            f.put(x, y, WD[0] if (x < 20 and y < 15) else WD[1])
    for x in range(8, 24):
        f.put(x, 17, WD[2] if x < 20 else WD[3])            # the lid's front lip
    box(f, 8, 23, 18, 26, WD[1:], top=False)                # front face
    for x in range(9, 23):                                  # plank joints
        f.put(x, 21, WD[3] if x > 18 else WD[2])
        f.put(x, 24, WD[3] if x > 18 else WD[2])
    for x in range(13, 19):                                 # the coin slot in a brass plate
        f.put(x, 13, (40, 30, 24))
        f.put(x, 12, GO[2]), f.put(x, 14, GO[1] if x < 17 else GO[2])
    f.pts(GO[2], (12, 13)), f.pts(GO[3], (19, 13))
    for x0 in (10, 20):                                     # iron straps over lid and front
        for y in range(10, 27):
            f.put(x0, y, IR[0] if y < 17 else IR[1])
            f.put(x0 + 1, y, IR[1] if y < 17 else IR[2])
        f.pts((150, 146, 140), (x0, 12), (x0, 19), (x0, 25))    # rivets
    f.pts(IR[0], (15, 18), (16, 18), (15, 19)), f.pts(IR[1], (16, 19))                 # hasp
    f.pts(GO[1], (15, 20), (15, 21)), f.pts(GO[2], (16, 20), (16, 21)), f.pts(GO[0], (14, 20))
    f.pts(GO[2], (14, 21), (17, 20)), f.pts(GO[3], (17, 21), (15, 22), (16, 22))        # padlock
    for x0 in (8, 21):                                      # stub feet
        f.pts(BK[2], (x0, 27), (x0 + 1, 27)), f.pts(BK[3], (x0 + 2, 27))
    f.outline()
    shadow(f, 17.0, 28.4, 9.5, 1.6)
    return f


# --------------------------------------------------------------- handprints

HAND = ('..#.#....',
        '#.#.#.#..',
        '#.#.#.#..',
        '#######..',
        '#######.#',
        '########.',
        '.######..',
        '..####...')


def handprints():
    """Ochre hands pressed and stencilled on a cave wall: an overlay, the
    rock showing through everywhere else."""
    f = Frame()

    def press(ox, oy, c, flip=False, seed=0):
        for j, row in enumerate(HAND):
            for i, ch in enumerate(row[::-1] if flip else row):
                if ch == '#' and noise(ox + i, oy + j, seed) > 0.1:      # the pigment did not take everywhere
                    f.put(ox + i, oy + j, c, 235 if noise(i, j, seed + 1) > 0.3 else 190)

    # a stencilled hand: pigment blown round it, the hand itself left bare
    for y in range(10, 30):
        for x in range(9, 30):
            d = math.hypot((x + 0.5 - 19.0) / 9.6, (y + 0.5 - 20.0) / 9.4)
            i, j = x - 15, y - 16
            bare = 0 <= j < len(HAND) and 0 <= i < 9 and HAND[j][i] == '#'
            if d < 1.0 and not bare and noise(x, y, 41) > d ** 4 * 1.1 - 0.04:
                f.put(x, y, (226, 196, 140), int(235 - 120 * d * d))
    press(2, 4, OC[0], seed=11)
    press(19, 3, OC[1], flip=True, seed=12)
    press(1, 20, OC[1], flip=True, seed=13)
    # finger dots in a row
    f.pts(OC[0], (12, 3), (14, 2), (16, 3), (12, 6), (14, 5), (16, 6), (12, 9), (14, 8), (16, 9))
    return f


# --------------------------------------------------------------- fire altar

def fire_altar_body(lit):
    """A stepped stone fire altar: plinth, waisted shaft and a broad table
    with the fire pit hollowed in its top."""
    f = Frame()
    box(f, 6, 25, 25, 28, ST)                               # plinth
    box(f, 9, 22, 22, 24, SW)
    box(f, 12, 19, 14, 21, ST, top=False, foot=False)       # shaft
    box(f, 9, 22, 12, 13, SW, top=False)
    box(f, 7, 24, 9, 11, ST)                                # table, front face
    for y in range(6, 9):                                   # table, top face
        for x in range(7, 25):
            f.put(x, y, ST[0] if x < 20 else ST[1])
    for x in range(12, 20):                                 # shade under the overhangs
        f.put(x, 14, ST[3] if x > 16 else ST[2])
        f.put(x, 21, step(ST, 2 if x > 16 else 1, 0))
    for x in range(9, 23):
        f.put(x, 12, SW[2] if x < 17 else SW[3])
    # carved rings on the shaft and a groove on the table edge
    for x in range(12, 20):
        f.put(x, 17, ST[2] if x < 17 else ST[3])
        f.put(x, 18, ST[0] if x < 14 else ST[1])
    for x in range(8, 24):
        f.put(x, 10, ST[2] if x < 19 else ST[3])
    # the fire pit
    for y in range(6, 9):
        for x in range(9, 23):
            u, v = (x + 0.5 - 16.0) / 6.6, (y + 0.5 - 7.5) / 1.6
            if u * u + v * v <= 1.0:
                if lit:
                    n = noise(x, y, 51)
                    f.put(x, y, FL[2] if n < 0.4 else FL[3] if n < 0.75 else CH[1])
                else:
                    n = noise(x, y, 52)
                    f.put(x, y, CH[2] if n < 0.45 else CH[1] if n < 0.8 else CH[0])
    if lit:
        for x in range(7, 25):                              # the table top glows
            for y in (6, 8):
                if f.px[(x, y)][:3] in (ST[0], ST[1]):
                    f.put(x, y, (226, 190, 140) if 10 < x < 22 else (190, 176, 150))
    f.pts(ST[3], (8, 27), (14, 26), (22, 26), (11, 23), (20, 23))                      # chips
    f.pts(ST[0], (8, 26), (14, 25))
    f.outline()
    if not lit:                                             # half-burnt sticks and ash
        f.pts(BK[2], (13, 6), (14, 6), (15, 7), (18, 7), (19, 6), (20, 6))
        f.pts(BK[3], (16, 7), (17, 6))
        f.pts((150, 146, 140), (12, 7), (17, 8), (20, 7))
    shadow(f, 17.0, 29.3, 11.5, 1.8)
    return f


def fire_altar_lit(k):
    f = fire_altar_body(True)
    fl = Frame()
    flame(fl, 13.4, 7, 5, 2.0, k, seed=2.0)
    flame(fl, 19.0, 7, 5, 2.1, k, seed=4.1)
    flame(fl, 16.0, 7, 7, 3.1, k, seed=0.6)
    f.over(fl)
    sparks = (((12, 1), (20, 2)), ((19, 0), (11, 3)), ((13, 0), (21, 1)), ((18, 1), (10, 2)))[k]
    for x, y in sparks:
        f.glow(x, y, FL[1], 255)
    for (x, y) in list(fl.px):                              # a faint halo round the fire
        for n in ((x - 1, y), (x + 1, y), (x, y - 1)):
            f.glow(n[0], n[1], FL[2], 70)
    return f


# ------------------------------------------------------------- wall shrines

def shrine_north(kind, k=0):
    """The shrine seen from the front, hung on the wall north of its tile: a
    shelf on two brackets under a little gabled roof."""
    f = Frame()
    box(f, 10, 21, 4, 12, WD[1:], top=False, foot=False)    # back board
    for y in range(5, 12):                                  # the recess
        for x in range(11, 21):
            f.put(x, y, BK[3] if y < 7 or x < 13 else BK[2])
    for x in range(8, 24):                                  # shelf
        f.put(x, 12, WD[0] if x < 19 else WD[1])
        f.put(x, 13, WD[2] if x < 19 else WD[3])
    f.pts(WD[2], (10, 14), (21, 14))                        # brackets
    f.pts(WD[3], (11, 14), (20, 14))
    for i in range(8):                                      # roof: two slopes meeting at the ridge
        y = 4 - (i + 1) // 2
        for yy in (y - 1, y):
            f.put(8 + i, yy, BK[0] if yy == y - 1 else BK[1])
            f.put(23 - i, yy, BK[1] if yy == y - 1 else BK[2])
    f.pts(GO[1], (15, 0), (16, 0))                          # ridge cap
    if kind == 'icon':
        for y in range(4, 12):                              # a framed painted icon
            for x in range(12, 20):
                edge = x in (12, 19) or y in (4, 11)
                f.put(x, y, (GO[0] if x < 15 or y == 4 else GO[2]) if edge else (48, 74, 132))
        f.pts(GO[0], (15, 5), (16, 5), (14, 6), (17, 6))                               # halo
        f.pts((232, 190, 150), (15, 6), (16, 6), (15, 7), (16, 7))                     # face
        f.pts((170, 44, 44), (14, 8), (15, 8), (16, 8), (17, 8), (14, 9), (15, 9), (16, 9), (17, 9), (13, 10), (14, 10),
              (15, 10), (16, 10), (17, 10), (18, 10))                                  # robe
        f.pts(GO[1], (15, 9), (16, 10))
    else:
        # a small clay figure and a sprig of green
        f.pts(CL[0], (14, 7), (14, 8), (14, 9), (13, 10), (14, 10), (13, 11), (14, 11))
        f.pts(CL[1], (15, 7), (15, 8), (15, 9), (15, 10), (16, 10), (15, 11), (16, 11))
        f.pts(CL[2], (16, 9), (13, 9))
        f.pts(LF[0], (11, 10), (12, 9)), f.pts(LF[1], (11, 11), (12, 10), (12, 11))
    if kind == 'lamp':
        f.pts(GO[1], (18, 11), (19, 11)), f.pts(GO[2], (20, 11)), f.pts(GO[0], (17, 11))   # brass oil lamp
        f.pts(FL[1], (18, 10)), f.pts(FL[0], (18, 9) if k == 0 else (19, 9)), f.pts(FL[2], (18, 8) if k == 0 else (19, 8))
        f.pts((126, 92, 54), (17, 9), (19, 10), (17, 10), (20, 10), (19, 9) if k == 0 else (18, 9))   # lit recess
    elif kind == 'plain':
        f.pts(CL[1], (18, 11), (19, 11)), f.pts((244, 240, 228), (18, 10), (19, 10))   # a bowl of rice
    f.outline()
    return f


def shrine_south(kind, k=0):
    """Hung on the wall south of its tile, so seen from behind and above:
    the back of the roof, low on the tile."""
    f = Frame()
    for x in range(8, 24):
        f.put(x, 27, BK[0] if x < 20 else BK[1])            # ridge
        for y in (28, 29):
            f.put(x, y, BK[1] if (x + y) % 4 else BK[2])    # shingles
        f.put(x, 30, BK[2] if x < 20 else BK[3])
        f.put(x, 31, BK[3])                                 # eave against the wall
    f.pts(GO[1], (15, 26), (16, 26))
    if kind == 'icon':
        f.pts(GO[0], (13, 26), (14, 26)), f.pts(GO[2], (17, 26), (18, 26))            # top of the frame
    f.outline()
    if kind == 'lamp':
        for x, y, a in ((18, 25, 150), (19, 25, 110), (17, 25, 90), (18, 24, 80) if k == 0 else (19, 24, 80)):
            f.glow(x, y, FL[1], a)
    return f


def shrine_east(kind, k=0):
    """Hung on the wall east of its tile, seen side on: the shelf juts left
    from the back board at the right edge."""
    f = Frame()
    for y in range(11, 26):                                 # back board
        f.put(30, y, WD[1]), f.put(31, y, WD[2])
    for x in range(24, 30):                                 # shelf
        f.put(x, 23, WD[0]), f.put(x, 24, WD[2])
    f.pts(WD[3], (26, 25), (27, 25), (28, 26), (29, 26), (29, 27))                    # bracket
    f.pts(WD[2], (28, 25), (29, 25))
    for i in range(8):                                      # one slope of the roof
        x = 23 + i
        y = 13 - (i + 1) // 3
        f.put(x, y, BK[0]), f.put(x, y + 1, BK[2])
    f.pts(GO[1], (30, 9), (31, 9))
    if kind == 'icon':
        for y in range(14, 23):                             # the icon leaning on the board, edge on
            f.put(28, y, GO[0]), f.put(29, y, GO[2])
        f.pts((48, 74, 132), (28, 16), (28, 17), (28, 18), (28, 19), (28, 20))
    else:
        f.pts(CL[0], (27, 18), (27, 19), (27, 20), (27, 21), (27, 22)), f.pts(CL[1], (28, 19), (28, 20), (28, 21), (28, 22))
        f.pts(CL[2], (28, 18))
    if kind == 'lamp':
        f.pts(GO[1], (24, 22), (25, 22)), f.pts(GO[2], (26, 22))
        f.pts(FL[1], (24, 21)), f.pts(FL[0], (24, 20) if k == 0 else (25, 20))
    elif kind == 'plain':
        f.pts(CL[1], (24, 22), (25, 22)), f.pts((244, 240, 228), (24, 21), (25, 21))
    f.outline()
    if kind == 'lamp':
        for x, y, a in ((23, 20, 90), (24, 19, 110), (25, 21, 90)):
            f.glow(x, y, FL[1], a)
    return f


def shrine_dirs(kind, k=0):
    """SOUTH, NORTH, EAST, WEST - the order a 4-direction DMI state stores."""
    east = shrine_east(kind, k)
    return [shrine_south(kind, k), shrine_north(kind, k), east, east.mirrored()]


# ------------------------------------------------------------- prayer wheel

GLYPH = ('###.#.##', '#.#.###.', '###.#.#.', '.#.##.##', '##.#..#.')


def prayer_wheel(k=0):
    """A brass prayer wheel turning on an iron spindle over a wooden post."""
    f = Frame()
    # post and its stone foot
    for y in range(19, 28):
        f.put(14, y, WD[0]), f.put(15, y, WD[1]), f.put(16, y, WD[1]), f.put(17, y, WD[2])
    f.pts(WD[3], (15, 22), (16, 25))
    box(f, 11, 20, 27, 29, ST)
    # the forked cradle under the drum
    for x in range(12, 20):
        f.put(x, 19, WD[1] if x < 17 else WD[2])
    # spindle and finial
    f.pts(CH[0], (15, 4), (15, 5)), f.pts(CH[1], (16, 4), (16, 5))
    f.pts(GO[0], (15, 2), (15, 3)), f.pts(GO[1], (16, 2)), f.pts(GO[2], (16, 3))
    # the drum
    for y in range(6, 19):
        for x in range(9, 23):
            u = (x + 0.5 - 16.0) / 7.0
            if y in (6, 18) and abs(u) > 0.74:
                continue                                    # rounded shoulders
            shade = 0 if -0.62 < u < -0.2 else 1 if u < 0.3 else 2 if u < 0.72 else 3
            if u <= -0.62:
                shade = 1
            if y in (6, 7, 17, 18):                         # lacquered rims
                c = VR[shade]
            elif y in (8, 16):                              # beaded edge
                c = GO[shade] if (x + k) % 2 else step(GO, shade, 1)
            else:                                           # the band of embossed script
                th = math.asin(max(-1.0, min(1.0, u)))
                s = int(math.floor(th / math.pi * 16.0 + 8.0 + k * 2.0)) % 8
                on = GLYPH[(y - 10) % 5][s] == '#' if 10 <= y <= 14 else False
                c = step(GO, shade, -1 if shade else 0) if on else step(CL, shade, 0)
                if on and shade == 0:
                    c = (255, 240, 170)
            f.put(x, y, c)
    f.pts(GO[0], (12, 5), (13, 5), (14, 5)), f.pts(GO[1], (17, 5), (18, 5)), f.pts(GO[2], (19, 5))   # domed lid
    f.outline()
    shadow(f, 17.0, 30.2, 6.5, 1.4)
    return f


# -------------------------------------------------------------------- stupa

def stupa():
    """A whitewashed stupa on a square stone terrace: drum, dome, the square
    harmika and a gilded spire of parasols. 64x64, two tiles each way."""
    f = Frame(64, 64)
    # terrace: top face then front face, with a stair up the middle
    for y in range(45, 50):
        for x in range(4, 60):
            f.put(x, y, SW[0] if (x + y) % 9 else SW[1])
    for y in range(50, 60):
        for x in range(4, 60):
            t = (x - 4) / 55.0
            i = 1 if t < 0.7 else 2
            if y == 50:
                i -= 1
            if y == 59:
                i += 1
            if (y - 50) % 3 == 2 or (x + ((y - 50) // 3) * 5) % 10 == 0:
                i += 1                                      # courses of dressed stone
            f.put(x, y, step(SW, i, 0))
    for j, y in enumerate(range(48, 60)):                   # the stair
        for x in range(26, 38):
            f.put(x, y, ST[0] if j % 3 == 0 else ST[1] if j % 3 == 1 else ST[3])
        f.put(25, y, SW[3]), f.put(38, y, SW[3])
    for x in list(range(5, 25, 4)) + list(range(40, 60, 4)):                           # railing posts
        f.put(x, 44, SW[1]), f.put(x, 45, SW[2]), f.put(x + 1, 44, SW[2]), f.put(x + 1, 45, SW[3])
    # drum
    for y in range(38, 49):
        for x in range(8, 56):
            u = (x + 0.5 - 32.0) / 23.0
            low = 44.0 + 3.6 * math.sqrt(max(0.0, 1.0 - u * u))
            if abs(u) <= 1.0 and y + 0.5 <= low:
                i = 0 if -0.7 < u < -0.2 else 1 if u < 0.35 else 2 if u < 0.8 else 3
                if y + 1.5 > low:
                    i += 1
                f.put(x, y, step(WH, i, 0))
    # dome
    for y in range(18, 43):
        for x in range(10, 54):
            u, v = (x + 0.5 - 32.0) / 20.5, (y + 0.5 - 41.0) / 21.5
            if u * u + v * v <= 1.0 and v <= 0.08:
                d = math.hypot(u + 0.42, v + 0.55)
                i = 0 if d < 0.5 else 1 if d < 0.95 else 2 if d < 1.32 else 3
                if noise(x, y, 61) > 0.955 and i < 3:
                    i += 1                                  # weathered plaster
                f.put(x, y, WH[i])
    # painted garland round the foot of the dome and a gilt band on the drum
    for x in range(10, 54):
        u = (x + 0.5 - 32.0) / 20.5
        if abs(u) < 0.985:
            y = int(37.2 + 3.4 * math.sqrt(1.0 - u * u))
            c = VR[1] if u < 0.3 else VR[2]
            f.put(x, y, c if (x // 2) % 2 else (GO[1] if u < 0.3 else GO[2]))
            if x % 4 == 1:
                f.put(x, y + 1, c)
    # the shrine niche facing the stair
    for y in range(37, 48):
        for x in range(28, 36):
            u, v = (x + 0.5 - 32.0) / 4.0, (y + 0.5 - 41.5) / 4.6
            if (y >= 41 and abs(u) <= 1.0) or u * u + v * v <= 1.0:
                rim = (y < 41 and u * u + v * v > 0.52) or x in (28, 35)
                f.put(x, y, (GO[1] if x < 32 else GO[2]) if rim else (52, 40, 44))
    f.pts(GO[0], (31, 42), (32, 42), (31, 43)), f.pts(GO[1], (32, 43), (30, 44), (31, 44), (32, 44), (33, 44))
    f.pts(GO[2], (30, 45), (31, 45), (32, 45), (33, 45))                               # the seated image
    f.pts(FL[1], (30, 47), (33, 47))                                                   # two butter lamps
    # harmika
    for x in range(26, 38):
        f.put(x, 14, WH[0]), f.put(x, 15, WH[0] if x < 34 else WH[1])
    box(f, 27, 36, 16, 20, SW)
    f.pts(SW[3], (30, 18), (33, 18)), f.pts(GO[1], (29, 17), (30, 17), (33, 17), (34, 17))
    # spire: thirteen parasols drawn as tapering gilt rings
    for j, y in enumerate(range(13, 3, -1)):
        half = 4.2 - j * 0.36
        for x in range(26, 38):
            u = (x + 0.5 - 32.0) / half
            if abs(u) <= 1.0:
                i = 0 if u < -0.3 else 1 if u < 0.4 else 2
                f.put(x, y, step(GO, i + (j % 2), 0))
    f.pts(GO[0], (31, 2), (31, 3), (31, 1)), f.pts(GO[2], (32, 2), (32, 3))
    f.pts(GO[1], (30, 2), (33, 2))                          # the parasol finial
    f.outline()
    # prayer flags strung from the spire to the terrace corners
    for side in (-1, 1):
        for i in range(1, 27):
            t = i / 27.0
            x = int(round(31.5 + side * (2.0 + t * 27.0)))
            y = int(round(6 + t * 38.0 + math.sin(t * math.pi) * 3.5))
            if y <= 21 and (x, y) in f.px:
                continue                                    # the cord starts behind the spire
            f.put(x, y, (120, 108, 92))
            if i % 3 == 0:                                  # the flags hang in front of the dome
                light, dark = RIBBON[(i // 3) % 5]
                f.put(x, y + 1, light)
                f.put(x, y + 2, dark)
    shadow(f, 34.0, 60.0, 29.5, 3.2)
    return f


# -------------------------------------------------------------------- torii

def torii():
    """A vermilion gate: two pillars on black footings, a tie beam, and a
    double lintel under a black roof that lifts at the ends. 64x64; the gate
    stands on the lower row of tiles."""
    f = Frame(64, 64)

    def lift(x):                                            # the upward curve toward both ends
        return int(round(3.0 * (abs(x - 31.5) / 29.5) ** 2.2))

    # pillars
    for x0 in (11, 47):
        for y in range(13, 60):
            for i in range(6):
                c = (VR[1], VR[0], VR[1], VR[1], VR[2], VR[3])[i]
                if y >= 54:
                    c = (BL[1], BL[0], BL[1], BL[1], BL[2], BL[2])[i]
                f.put(x0 + i, y, c)
        for y in range(55, 60):                             # the footing flares
            f.put(x0 - 1, y, BL[1]), f.put(x0 + 6, y, BL[2])
        for i in range(6):
            f.put(x0 + i, 53, GO[1] if i < 4 else GO[2])    # gilt collar
    # tie beam, running through both pillars
    for y in range(23, 28):
        for x in range(6, 58):
            c = VR[0] if y == 23 else VR[3] if y == 27 else VR[1] if x < 40 else VR[2]
            f.put(x, y, c)
    for x0 in (9, 18, 44, 53):                              # wedges
        f.pts(BL[1], (x0, 22), (x0 + 1, 22), (x0, 28), (x0 + 1, 28))
    # the strut and its tablet
    for y in range(14, 23):
        for x in range(28, 36):
            edge = x in (28, 35) or y in (14, 22)
            f.put(x, y, (GO[1] if x < 33 else GO[2]) if edge else BL[2])
    f.pts(GO[0], (31, 16), (32, 16), (31, 17), (31, 18), (32, 18), (32, 19), (31, 20), (32, 20), (30, 18), (33, 17))
    # lintels: red below, black above
    for x in range(2, 62):
        top = 9 - lift(x)
        inset = 0 if 3 < x < 60 else 1
        for y in range(top, top + 5):
            if y - top >= 3 and (x < 4 or x > 59):
                continue                                    # the ends are cut on a slant
            c = VR[0] if y == top else VR[3] if y == top + 4 else VR[1] if x < 40 else VR[2]
            f.put(x, y, c)
        for y in range(top - 3 + inset, top):
            c = BL[0] if y == top - 3 + inset else BL[2] if y == top - 1 else BL[1]
            f.put(x, y, c)
    for x in (0, 1, 62, 63):                                # the roof overhangs the lintel
        top = 9 - lift(x)
        f.put(x, top - 2, BL[0]), f.put(x, top - 1, BL[1])
    f.outline()
    shadow(f, 15.0, 60.5, 6.0, 2.0)
    shadow(f, 51.0, 60.5, 6.0, 2.0)
    return f


# ------------------------------------------------------------------- sheets

def one(frame):
    return {'dirs': 1, 'frames': [[frame]]}


# name -> dirs and frames; each frame is the list of its directions' images
STATES_32 = {
    'menhir': one(menhir()),
    'ribbons': one(ribbons()),
    'offering_niche': one(offering_niche()),
    'offering_box': one(offering_box()),
    'handprints': one(handprints()),
    'fire_altar': one(fire_altar_body(False)),
    'fire_altar_lit': {'dirs': 1, 'frames': [[fire_altar_lit(k)] for k in range(4)], 'delay': [2, 2, 2, 2]},
    'shrine_wall': {'dirs': 4, 'frames': [shrine_dirs('plain')]},
    'shrine_wall_icon': {'dirs': 4, 'frames': [shrine_dirs('icon')]},
    'shrine_wall_lamp': {'dirs': 4, 'frames': [shrine_dirs('lamp', k) for k in range(2)], 'delay': [4, 3]},
    'prayer_wheel': one(prayer_wheel(0)),
    'prayer_wheel_spin': {'dirs': 1, 'frames': [[prayer_wheel(k)] for k in range(4)], 'delay': [1, 1, 1, 1]},
}
STATES_64 = {
    'stupa': one(stupa()),
    'torii': one(torii()),
}


def build(states, size, columns):
    """The sheet image and its DMI description. Cells run frame by frame,
    each frame holding its directions in SOUTH, NORTH, EAST, WEST order."""
    cells = [fr for st in states.values() for frame in st['frames'] for fr in frame]
    rows = -(-len(cells) // columns)
    sheet = Image.new('RGBA', (size * columns, size * rows), (0, 0, 0, 0))
    for i, fr in enumerate(cells):
        sheet.paste(fr.image(), (i % columns * size, i // columns * size))
    text = '# BEGIN DMI\nversion = 4.0\n\twidth = %d\n\theight = %d\n' % (size, size)
    for name, st in states.items():
        text += 'state = "%s"\n\tdirs = %d\n\tframes = %d\n' % (name, st['dirs'], len(st['frames']))
        if 'delay' in st:
            text += '\tdelay = %s\n' % ','.join(str(d) for d in st['delay'])
    text += '# END DMI\n'
    return sheet, text


def write_dmi(path, states, size, columns):
    sheet, text = build(states, size, columns)
    meta = PngImagePlugin.PngInfo()
    meta.add_text('Description', text, zip=True)
    sheet.save(path, format='PNG', pnginfo=meta)


def check(path, states, size, columns):
    sheet, text = build(states, size, columns)
    have = Image.open(path)
    ok = have.info.get('Description') == text and have.convert('RGBA').tobytes() == sheet.tobytes()
    print('%s: %s' % (path.relative_to(ROOT), 'matches' if ok else 'DIFFERS from the generator'))
    return ok


# ------------------------------------------------------------------ preview

def ground(colour, seed, size=32):
    """A flat preview floor with a little fixed speckle."""
    tile = Image.new('RGBA', (size, size), colour + (255,))
    for y in range(size):
        for x in range(size):
            n = noise(x, y, seed)
            if n > 0.86 or n < 0.1:
                d = 9 if n > 0.5 else -9
                tile.putpixel((x, y), tuple(max(0, min(255, v + d)) for v in colour) + (255,))
    return tile


def game_state(dmi, name, size=32):
    """The first cell of a state in one of the game's own sheets, for the
    preview backdrops; None when it cannot be read."""
    try:
        im = Image.open(ROOT / dmi)
        index = 0
        for block in im.info.get('Description', '').split('state = ')[1:]:
            lines = block.split('\n')
            dirs = frames = 1
            for ln in lines[1:]:
                if ln.strip().startswith('dirs'):
                    dirs = int(ln.split('=')[1])
                if ln.strip().startswith('frames'):
                    frames = int(ln.split('=')[1])
            if lines[0].strip() == '"%s"' % name:
                cols = im.width // size
                x, y = index % cols * size, index // cols * size
                return im.convert('RGBA').crop((x, y, x + size, y + size))
            index += dirs * frames
    except (OSError, ValueError):
        pass
    return None


def write_preview(path, scale=4):
    """Every state, direction and frame at 4x on a fitting backdrop, labelled,
    with the 1x sprite beneath."""
    grass, dirt = ground(GRASS, 31), ground(DIRT, 32)
    tree = game_state('icons/obj/flora/wild.dmi', 'tree')
    rock = game_state('icons/turf/walls.dmi', 'rocky') or ground((96, 78, 62), 33)
    wall = game_state('icons/turf/walls.dmi', 'stone_brick') or ground((120, 120, 120), 34)
    floor = game_state('icons/turf/walls.dmi', 'b_wood_wall') and ground((150, 112, 74), 35)

    def backdrop(name, size):
        if name == 'ribbons' and tree:
            t = grass.copy()
            t.alpha_composite(tree)
            return t
        if name == 'handprints':
            return rock.copy()
        if name.startswith('shrine_wall'):
            return (floor or dirt).copy()
        if size == 64:
            t = Image.new('RGBA', (64, 64))
            for ox in (0, 32):
                for oy in (0, 32):
                    t.paste(grass, (ox, oy))
            return t
        return grass.copy()

    rows = []
    for states, size in ((STATES_32, 32), (STATES_64, 64)):
        for name, st in states.items():
            cells = []
            for k, frame in enumerate(st['frames']):
                for d, fr in enumerate(frame):
                    tile = backdrop(name, size)
                    if name.startswith('shrine_wall'):      # show the wall the shrine hangs on
                        big = Image.new('RGBA', (96, 96), DARK + (255,))
                        big.paste(tile, (32, 32))
                        big.paste(wall, ((32, 64), (32, 0), (64, 32), (0, 32))[d])
                        big.alpha_composite(fr.image(), (32, 32))
                        tile = big
                    else:
                        tile.alpha_composite(fr.image())
                    tag = ''
                    if st['dirs'] == 4:
                        tag = ('S', 'N', 'E', 'W')[d]
                    if len(st['frames']) > 1:
                        tag += ' f%d' % (k + 1)
                    cells.append((tile, tag.strip()))
            rows.append((name, st, size, cells))
    pad, label = 10, 16
    width = max(sum(c[0].width * scale + 6 for c in cells) for _, _, _, cells in rows) + pad * 2
    height = sum(label + max(c[0].height for c in cells) * (scale + 1) + 30 for _, _, _, cells in rows) + pad
    sheet = Image.new('RGBA', (width, height), DARK + (255,))
    draw = ImageDraw.Draw(sheet)
    y = pad
    for name, st, size, cells in rows:
        info = '%s   %dx%d, dirs %d, frames %d' % (name, size, size, st['dirs'], len(st['frames']))
        if 'delay' in st:
            info += ', delay %s' % ','.join(str(d) for d in st['delay'])
        draw.text((pad, y), info, fill=(232, 228, 214))
        x = pad
        tall = max(c[0].height for c in cells)
        for tile, tag in cells:
            sheet.alpha_composite(tile.resize((tile.width * scale, tile.height * scale), Image.NEAREST), (x, y + label))
            sheet.alpha_composite(tile, (x, y + label + tall * scale + 4))
            if tag:
                draw.text((x + tile.width + 6, y + label + tall * scale + 6), tag, fill=(150, 150, 140))
            x += tile.width * scale + 6
        y += label + tall * (scale + 1) + 30
    Path(path).parent.mkdir(parents=True, exist_ok=True)
    sheet.convert('RGB').save(path)


def main():
    args = sys.argv[1:]
    if '--check' in args:
        ok = check(SHEET_32, STATES_32, 32, 8) and check(SHEET_64, STATES_64, 64, 2)
        sys.exit(0 if ok else 1)
    write_dmi(SHEET_32, STATES_32, 32, 8)
    write_dmi(SHEET_64, STATES_64, 64, 2)
    if '--preview' in args[:-1]:
        write_preview(args[args.index('--preview') + 1])


if __name__ == '__main__':
    main()
