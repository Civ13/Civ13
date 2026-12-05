"""Hand-placed 32px art for component-level vehicle maintenance: loose car
body parts (panel, door, glazed door, window, windshield), a car battery, a
headlight, a screw jack and a hydraulic jack, plus four overlays (fuel leak,
worn wheel, worn track, jacked corner) and three fitted-headlamp overlays
(headlight_off, headlight_on, headlight_smashed). Wheel upgrades follow:
four loose items (snow_chains, mud_tyre, runflat_tyre, grousers) and three
fitted overlays (chains_on and mud_on over a tyre, grousers_on over a track).
Last comes armour_plate, a loose thick armour plate in the banded steel of
c_armoredwall.

Every pixel is placed by this script (Pillow only) from the palette of the
car states of icons/obj/vehicles/vehicleparts.dmi: the body greys of c_wall /
c_door, the tinted glass of c_window / c_windshield, the blue-black rubber of
wheel_t_dark and the olive drab of the fueltank states. No external or
generated artwork. Lit from the upper left, objects ringed with a dark
outline like the car doors.

"wheel_worn" and "track_worn" have four directions (S, N, E, W) because the
sprites they lie over, "wheel_t_dark" and "tracks", do: S/N is the tread seen
end on, E/W the side view; "chains_on", "mud_on" (over "wheel_t_dark") and
"grousers_on" (over "tracks") have the same four for the same reason. The
fitted-headlamp overlays also have four directions (S, N, E, W): the
direction is the vehicle's facing and the lamp sits on that edge of the
frame tile (S bottom, N top, E right, W left).
Every other state has one direction.

    python3 create_vehicle_maintenance.py --out <dir> [--repo <Civ13 checkout>]

writes <dir>/vehicle_maintenance.dmi and <dir>/preview.png. With --repo the
preview also shows each overlay on the existing sprite it is meant for.
Released under Civ13 AGPL-3.0.
"""
import argparse
import math
import re
from pathlib import Path
from PIL import Image, ImageDraw, PngImagePlugin

COLUMNS = 5

# car body steel (c_wall, c_door): glint, lit, face, inner edge, mid, outline, door outline
B_GL, B_LI, B_FA, B_IN, B_MD, B_OL, B_DK = ((214, 214, 214), (189, 189, 189), (160, 160, 160),
                                            (142, 142, 142), (113, 115, 117), (84, 84, 84), (43, 43, 43))
BLACK = (26, 26, 26)
# glass (c_window / c_windshield tint, a little more solid for a loose pane)
GLASS, GLASS_D, GLINT, GLINT2 = (24, 42, 42), (8, 18, 18), (74, 104, 104), (128, 158, 158)
GLASS_A = 205
# rubber and battery case (wheel_t_dark)
R = [(12, 14, 15), (18, 22, 23), (29, 34, 36), (48, 54, 57), (77, 87, 92)]
# olive drab (fueltank)
OD = [(38, 38, 38), (57, 56, 51), (74, 73, 66), (86, 85, 78), (98, 97, 87)]
LEAD = [(176, 176, 172), (124, 124, 122)]
RED, RED_D = (168, 50, 42), (112, 34, 30)
LENS = [(255, 250, 222), (230, 226, 196), (198, 194, 164), (160, 156, 132)]
FUEL, FUEL_E, SHEEN, SHEEN2 = (104, 78, 30), (60, 43, 16), (186, 156, 76), (232, 210, 136)
RUST = (120, 76, 44)
CORD = (150, 132, 100)


class Frame:
    def __init__(self):
        self.px = {}

    def put(self, x, y, c, a=255):
        if 0 <= x < 32 and 0 <= y < 32:
            self.px[(x, y)] = (c[0], c[1], c[2], a)

    def pts(self, c, *points, a=255):
        for x, y in points:
            self.put(x, y, c, a)

    def rect(self, x0, y0, x1, y1, c, a=255):
        for y in range(y0, y1 + 1):
            for x in range(x0, x1 + 1):
                self.put(x, y, c, a)

    def hline(self, x0, x1, y, c, a=255):
        self.rect(x0, y, x1, y, c, a)

    def vline(self, x, y0, y1, c, a=255):
        self.rect(x, y0, x, y1, c, a)

    def line(self, x0, y0, x1, y1, c, a=255):
        n = max(abs(x1 - x0), abs(y1 - y0), 1)
        for i in range(n + 1):
            self.put(round(x0 + (x1 - x0) * i / n), round(y0 + (y1 - y0) * i / n), c, a)

    def tint(self, c, *points, a=255):
        for p in points:
            if p in self.px:
                self.put(p[0], p[1], c, a)

    def rim(self, c):
        """Recolour the outermost drawn pixels (an inner border)."""
        for (x, y) in [p for p in self.px
                       if any(n not in self.px for n in ((p[0] - 1, p[1]), (p[0] + 1, p[1]),
                                                         (p[0], p[1] - 1), (p[0], p[1] + 1)))]:
            self.put(x, y, c)
        return self

    def outline(self, c, a=255):
        edge = set()
        for (x, y) in self.px:
            for n in ((x - 1, y), (x + 1, y), (x, y - 1), (x, y + 1)):
                if n not in self.px:
                    edge.add(n)
        for x, y in edge:
            self.put(x, y, c, a)
        return self

    def over(self, other):
        self.px.update(other.px)
        return self

    def image(self):
        im = Image.new('RGBA', (32, 32), (0, 0, 0, 0))
        for (x, y), c in self.px.items():
            im.putpixel((x, y), c)
        return im


# ------------------------------------------------------------ body parts

def car_panel():
    """Pressed-steel side panel: flanged sheet with a swage line, a wheel
    arch cut out of the lower rear corner and four bolt holes."""
    f = Frame()
    for y in range(9, 23):
        for x in range(3, 29):
            if (x - 21.5) ** 2 + (y - 24.5) ** 2 < 6.2 ** 2:
                continue  # wheel arch
            c = B_LI
            if y == 9:
                c = B_GL
            elif y in (13, 14):
                c = B_FA  # swage line, like the band of c_wall
            elif y >= 19:
                c = B_FA
            f.put(x, y, c)
    f.hline(4, 14, 22, B_IN)
    f.pts(B_IN, (28, 20), (28, 21), (28, 22))
    # arch lip: the pressed edge catches the light
    for (x, y) in list(f.px):
        if y > 16 and 6.2 ** 2 <= (x - 21.5) ** 2 + (y - 24.5) ** 2 < 7.3 ** 2:
            f.put(x, y, B_IN)
    f.pts(B_OL, (5, 11), (26, 11), (5, 20), (12, 20))
    f.hline(7, 12, 16, B_FA)  # shallow pressing
    f.hline(7, 12, 17, B_GL)
    return f.outline(B_OL)


def door_shell():
    f = Frame()
    for y in range(6, 27):
        right = 23 if y >= 14 else 23 - (14 - y) // 2  # raked window frame
        left = 8 if y >= 8 else 9
        for x in range(left, right + 1):
            f.put(x, y, B_LI if y < 16 else B_FA)
    f.rim(B_IN)
    f.hline(9, 22, 20, B_LI)  # pressed crease
    f.hline(9, 22, 26, B_MD)
    # handle, the L of c_door
    f.hline(18, 21, 16, B_OL)
    f.put(21, 17, B_OL)
    f.hline(18, 20, 15, B_GL)
    return f


def hinges(f):
    for y in (10, 22):
        f.rect(5, y, 7, y + 1, B_MD)
        f.put(5, y, B_GL)
        f.put(6, y + 1, B_OL)
    return f


def car_door():
    f = door_shell()
    # blank upper pressing where the glazed door has its window
    for y in range(8, 13):
        for x in range(11, 22 - (14 - y) // 2):
            f.put(x, y, B_FA)
    f.hline(11, 17, 8, B_IN)
    f.outline(B_DK)
    hinges(f)
    return ring_hinges(f)


def ring_hinges(f):
    for y in (10, 22):
        f.hline(5, 7, y - 1, B_DK)
        f.hline(5, 7, y + 2, B_DK)
        f.vline(4, y, y + 1, B_DK)
    return f


def glaze(f, cells, a=GLASS_A):
    """Tinted glass with two diagonal reflections."""
    cells = set(cells)
    for (x, y) in cells:
        f.put(x, y, GLASS, a)
    xs = [x for x, _ in cells]
    ys = [y for _, y in cells]
    x0, y0, y1 = min(xs), min(ys), max(ys)
    for k, (off, c) in enumerate(((3, GLINT2), (4, GLINT), (8, GLINT))):
        for y in range(y0, y1 + 1):
            p = (x0 + off + (y1 - y), y)
            if p in cells:
                f.put(p[0], p[1], c, a)
    for (x, y) in cells:
        if (x, y + 1) not in cells or (x + 1, y) not in cells:
            if f.px[(x, y)][:3] == GLASS:
                f.put(x, y, GLASS_D, a)


def car_door_glazed():
    f = door_shell()
    cells = [(x, y) for y in range(8, 14) for x in range(11, 22 - (14 - y) // 2)]
    for (x, y) in cells:
        f.put(x, y, B_DK)
    glaze(f, [(x, y) for (x, y) in cells if y < 13 and x > 11 and (x + 1, y) in cells])
    f.outline(B_DK)
    hinges(f)
    return ring_hinges(f)


def car_window():
    """Side glass in its rubber seal."""
    f = Frame()
    cells = []
    for y in range(9, 23):
        for x in range(6, 26):
            if (x in (6, 25)) and (y in (9, 22)):
                continue
            f.put(x, y, R[3])
            if 8 <= x <= 23 and 11 <= y <= 20 and not ((x in (8, 23)) and (y in (11, 20))):
                cells.append((x, y))
    f.rim(R[2])
    f.hline(8, 22, 10, R[4])  # lit top of the seal
    f.vline(7, 11, 19, R[4])
    glaze(f, cells)
    return f.outline(R[0])


def car_windshield():
    """Curved windscreen: the bowed shape of c_windshield, enlarged."""
    f = Frame()
    shape = set()
    for x in range(2, 30):
        t = ((x - 15.5) / 14.0) ** 2
        top = 9 + round(t * 5)
        bottom = 22 - round(t * 3)
        for y in range(top, bottom + 1):
            shape.add((x, y))
    for p in shape:
        f.put(p[0], p[1], R[3])
    inner = set(p for p in shape if all((p[0] + dx, p[1] + dy) in shape
                                         for dx in (-1, 0, 1) for dy in (-1, 0, 1)))
    inner = set(p for p in inner if all((p[0] + dx, p[1]) in shape for dx in (-2, 2)))
    f.rim(R[2])
    for (x, y) in shape - inner:
        if (x, y - 1) in shape and (x, y - 2) not in shape and 5 < x < 26:
            f.put(x, y, R[4])
    glaze(f, inner)
    # wiper rest mark and the lighter band of c_windshield
    for x in range(8, 15):
        if (x, 12) in inner:
            f.put(x, 12, (16, 28, 28), GLASS_A)
    return f.outline(R[0])


# ------------------------------------------------------- battery, headlight

def car_battery():
    f = Frame()
    f.rect(7, 12, 24, 15, R[4])     # top
    f.rect(7, 16, 24, 25, R[3])     # front
    f.hline(7, 24, 12, (104, 114, 120))
    f.hline(7, 24, 16, R[2])        # lid seam
    f.hline(7, 24, 25, R[2])
    f.vline(24, 16, 25, R[2])
    for x in (9, 12, 15, 18, 21):   # cell caps
        f.rect(x, 13, x + 1, 14, R[2])
        f.put(x, 13, R[3])
    for x in (10, 13, 16, 19, 22):  # case ribs
        f.vline(x, 18, 24, R[2])
    f.rect(9, 19, 17, 22, B_LI)     # label
    f.hline(9, 17, 19, RED)
    f.pts(B_OL, (10, 21), (11, 21), (13, 21), (14, 21), (16, 21))
    # terminals: positive (red collar) left, negative right
    for x, collar in ((9, RED), (21, R[1])):
        f.rect(x, 9, x + 1, 11, LEAD[0])
        f.vline(x + 1, 9, 11, LEAD[1])
        f.put(x, 9, (232, 232, 228))
        f.hline(x - 1, x + 2, 12, collar)
    f.outline(R[0])
    f.pts(RED, (5, 9), (4, 9), (6, 9), (5, 8), (5, 10))  # + mark
    f.pts(B_GL, (26, 9), (27, 9), (25, 9))               # - mark
    return f


def headlight():
    f = Frame()
    cx, cy = 15.5, 14.5
    for y in range(32):
        for x in range(32):
            d = math.hypot(x - cx, y - cy)
            if d < 9.3:
                if d >= 7.2:   # chrome bezel
                    c = B_GL if (x + y) < 26 else (B_LI if (x + y) < 33 else B_IN)
                elif d >= 6.2:
                    c = B_OL
                else:          # fluted lens
                    c = LENS[1] if x % 2 else LENS[2]
                    if y - cy > 2.5:
                        c = LENS[2] if x % 2 else LENS[3]
                    if math.hypot(x - cx, y - cy) < 2.2:
                        c = LENS[0]
                    if math.hypot(x - 12.5, y - 11.5) < 1.6:
                        c = (255, 255, 255)
                f.put(x, y, c)
    # mounting stud and pigtail lead
    f.rect(14, 24, 17, 26, B_MD)
    f.hline(14, 17, 24, B_OL)
    f.outline(B_DK)
    f.pts(R[0], (19, 26), (20, 27), (21, 27), (22, 27), (23, 26), (24, 25), (25, 25))
    f.pts(RED, (26, 25), (27, 24))
    f.pts(LEAD[0], (28, 24))
    return f


# ------------------------------------------------------------------ jacks

def scissor(f, cx2, top, half, height, lit=B_LI, shade=B_IN):
    """Four arms of a scissor jack; cx2 is twice the centre x."""
    cl, cr = cx2 // 2, cx2 // 2 + 1
    mid = top + height // 2
    bot = top + height
    for (xa, ya, xb, yb, c) in ((cl, top, cl - half, mid, lit), (cr, top, cr + half, mid, shade),
                                (cl - half, mid, cl, bot, lit), (cr + half, mid, cr, bot, shade)):
        f.line(xa, ya, xb, yb, c)
        f.line(xa, ya + 1, xb, yb + 1, c if c == shade else B_FA)
    return cl, cr, mid, bot


def screw_jack():
    f = Frame()
    cl, cr, mid, bot = scissor(f, 28, 9, 7, 14)
    f.rect(11, 7, 18, 8, B_LI)             # saddle
    f.hline(11, 18, 7, B_GL)
    f.pts(B_OL, (11, 6), (18, 6))
    f.put(11, 6, B_LI)
    f.put(18, 6, B_FA)
    f.rect(8, bot + 1, 21, bot + 2, B_FA)  # base plate
    f.hline(8, 21, bot + 1, B_LI)
    f.hline(8, 21, bot + 2, B_IN)
    # lead screw through both trunnions, crank on the right
    f.hline(5, 26, mid, LEAD[0])
    f.hline(5, 26, mid + 1, B_MD)
    for x in range(9, 22, 2):
        f.put(x, mid, B_MD)
        f.put(x, mid + 1, B_OL)
    for x in (6, 22):
        f.rect(x, mid - 1, x + 1, mid + 2, B_OL)
        f.put(x, mid - 1, B_IN)
    f.vline(27, mid, mid + 5, B_IN)        # crank throw
    f.hline(27, 30, mid + 5, B_IN)
    f.hline(28, 30, mid + 6, R[3])         # grip
    f.pts(B_DK, (cl, 9), (cr, 9), (cl, bot), (cr, bot))  # pivots
    return f.outline(B_DK)


def hydraulic_jack():
    f = Frame()
    # low olive chassis on four small wheels
    f.rect(4, 20, 22, 23, OD[4])
    f.hline(4, 22, 20, (120, 119, 106))
    f.hline(4, 22, 23, OD[2])
    f.rect(4, 22, 9, 23, OD[3])
    f.hline(2, 4, 21, OD[3])              # nose
    f.hline(2, 4, 22, OD[2])
    # lifting arm and saddle
    for i in range(9):
        x = 8 + i
        y = 19 - (i * 6) // 8
        f.rect(x, y, x + 1, y + 1, OD[3])
        f.put(x, y, OD[4])
    f.rect(14, 10, 21, 11, B_LI)
    f.hline(14, 21, 10, B_GL)
    f.hline(15, 20, 12, B_OL)
    f.rect(17, 13, 18, 14, B_FA)
    # ram (bright piston in a dark cylinder)
    f.rect(19, 15, 21, 19, R[3])
    f.vline(19, 15, 19, R[4])
    f.rect(19, 13, 20, 14, LEAD[0])
    # pump socket and long handle
    f.rect(23, 18, 25, 22, OD[2])
    f.put(23, 18, OD[4])
    f.line(24, 17, 29, 4, B_IN)
    f.line(25, 17, 30, 4, B_OL)
    f.line(29, 5, 30, 3, R[3])
    f.line(30, 5, 31, 3, R[2])
    f.outline(OD[0])
    for cx in (6, 20):                    # castors, over the outline
        f.rect(cx - 1, 24, cx + 1, 26, R[1])
        f.hline(cx - 1, cx + 1, 27, R[0])
        f.vline(cx - 2, 25, 26, R[0])
        f.vline(cx + 2, 25, 26, R[0])
        f.put(cx, 25, B_MD)
        f.put(cx - 1, 24, R[3])
    return f


# --------------------------------------------------------------- overlays

def jacked():
    """A small screw jack standing at the bottom of the tile with its
    saddle up against the sill, and its shadow on the ground."""
    f = Frame()
    cl, cr, mid, bot = scissor(f, 30, 21, 5, 8)
    f.rect(13, 19, 18, 20, B_LI)
    f.hline(13, 18, 19, B_GL)
    f.hline(11, 20, bot + 1, B_FA)
    f.hline(9, 23, mid, LEAD[0])
    f.pts(B_MD, (12, mid), (14, mid), (16, mid), (18, mid), (20, mid))
    f.vline(24, mid, mid + 3, B_IN)
    f.hline(24, 26, mid + 3, B_IN)
    f.outline(B_DK)
    for x in range(8, 25):
        if (x, 31) not in f.px:
            f.put(x, 31, (0, 0, 0), 111)
    for x in range(21, 27):
        if (x, 30) not in f.px:
            f.put(x, 30, (0, 0, 0), 70)
    return f


def fuel_leak():
    f = Frame()
    # puddle, ragged ellipse low on the tile
    for y in range(24, 32):
        for x in range(32):
            d = ((x - 15.5) / 10.5) ** 2 + ((y - 28.0) / 3.4) ** 2
            wob = 0.12 * math.sin(x * 1.7) + 0.1 * math.cos(x * 0.9 + y)
            if d + wob < 1.0:
                f.put(x, y, FUEL, 214)
    f.pts(FUEL, (4, 27), (27, 29), (26, 30), (6, 30), (3, 28), a=214)
    f.rim(FUEL_E)
    for p in list(f.px):
        f.px[p] = f.px[p][:3] + (228 if f.px[p][:3] == FUEL_E else 214,)
    # sheen on the surface
    f.tint(SHEEN, (10, 27), (11, 27), (12, 27), (13, 26), (14, 26), (19, 29), (20, 29), (21, 29),
           (22, 28), (9, 29), a=200)
    f.tint(SHEEN2, (12, 26), (11, 26), (20, 28), (21, 28), a=200)
    # a run down from the holed tank and falling drops
    f.vline(14, 13, 18, FUEL, 200)
    f.vline(15, 15, 20, FUEL_E, 220)
    f.put(14, 12, FUEL, 150)
    f.put(15, 14, FUEL, 170)
    for (x, y) in ((15, 22), (19, 17), (10, 20)):
        f.put(x, y, FUEL, 190)
        f.put(x, y + 1, FUEL_E, 225)
    f.vline(19, 14, 15, FUEL, 150)
    f.put(15, 21, SHEEN, 180)
    f.pts(FUEL_E, (2, 30), (29, 27), (24, 31), a=190)  # splashes
    return f


def wheel_worn_tread():
    """Over wheel_t_dark S/N (tyre end on, x12..18, y9..25): the tread
    blocks are rubbed flat down the middle and the cord shows through."""
    f = Frame()
    bald = (88, 92, 92)
    for y in range(12, 24):
        f.put(15, y, bald, 235)
        if y % 3:
            f.put(14 if y % 2 else 16, y, bald, 215)
    # the bright tread studs of the base sprite, dulled where worn
    f.pts(R[3], (13, 13), (17, 16), (13, 19), (17, 22), (15, 17), (15, 20))
    f.pts(CORD, (15, 15), (16, 19), a=230)
    f.pts(CORD, (14, 21), a=190)
    f.pts(R[0], (14, 14), (16, 17), (14, 18), (16, 22))  # cracks
    return f


def wheel_worn_side():
    """Over wheel_t_dark E/W (side view, tyre x7..24, y0..17): scuffed
    shoulder, sidewall cracks and a pale bald band on the tread edge."""
    f = Frame()
    bald = (88, 92, 92)
    cx, cy = 15.5, 8.5
    for deg in list(range(20, 80, 6)) + list(range(110, 160, 7)) + list(range(200, 250, 9)) \
            + list(range(285, 340, 8)):
        x = round(cx + 7.6 * math.cos(math.radians(deg)))
        y = round(cy + 7.6 * math.sin(math.radians(deg)))
        f.put(x, y, bald, 225)
    for deg, c, a in ((35, CORD, 230), (128, CORD, 200), (300, CORD, 215)):
        f.put(round(cx + 6.6 * math.cos(math.radians(deg))),
              round(cy + 6.6 * math.sin(math.radians(deg))), c, a)
    # radial cracks in the sidewall
    for deg in (65, 170, 235, 330):
        for r in (4.6, 5.6):
            f.put(round(cx + r * math.cos(math.radians(deg))),
                  round(cy + r * math.sin(math.radians(deg))), R[0], 255)
    f.pts((92, 96, 96), (11, 3), (12, 2), (20, 13), a=170)  # scuffs
    return f


def track_worn_tread():
    """Over tracks S/N (links seen from above, x4..25): polished wear
    stripes, rust, and gaps where link pins have gone."""
    f = Frame()
    for (x0, x1, y) in ((7, 10, 3), (15, 19, 8), (9, 13, 14), (17, 21, 19), (8, 11, 25), (14, 18, 29)):
        f.hline(x0, x1, y, (150, 150, 150), 150)
        f.put(x1 + 1, y, (120, 120, 120), 110)
    for (x0, x1, y) in ((5, 8, 10), (20, 24, 16), (11, 15, 22)):  # opened joints
        f.hline(x0, x1, y, (0, 0, 0), 235)
        f.hline(x0, x1 - 1, y + 1, (0, 0, 0), 120)
    f.pts(RUST, (6, 6), (22, 5), (12, 11), (23, 12), (7, 18), (16, 24), (21, 27), (10, 30), (19, 2),
          a=215)
    f.pts((88, 56, 34), (7, 6), (22, 6), (13, 11), (16, 25), (21, 28), a=200)
    return f


def track_worn_side():
    """Over tracks E/W (side view): the top run hangs slack between the
    return rollers, and the ground run shows rust and worn-down cleats."""
    f = Frame()
    for x in range(2, 30):
        sag = round(4.0 * math.sin(math.pi * ((x - 2) % 14) / 13.0))
        y = 5 + sag
        if sag:
            f.put(x, y, (139, 139, 139))
            f.put(x, y + 1, (0, 0, 0))
            for yy in range(5, y):
                f.put(x, yy, (57, 57, 57) if (x + yy) % 2 else (87, 87, 87))
    f.pts(RUST, (3, 28), (9, 28), (14, 28), (20, 28), (26, 28), (6, 2), (17, 1), (27, 3), a=220)
    f.pts((150, 150, 150), (11, 28), (12, 28), (23, 28), (24, 28), (30, 28), a=170)
    # cleats worn short: ground-coloured notches are left to the base art,
    # here the worn stubs are marked with rust instead
    f.pts(RUST, (3, 30), (8, 30), (13, 30), (23, 30), (28, 30), a=230)
    return f


# --------------------------------------------------------- wheel upgrades

STEEL = (B_GL, LEAD[0], B_MD)  # chain link: glint, face, shade


def chain_link(i):
    return STEEL[i % 3]


def snow_chains():
    """A set of tyre chains coiled on the floor: the two side chains lie
    as an outer and an inner loop with the cross chains between them like
    the rungs of a ladder, and the tensioner hook trails off to the right."""
    f = Frame()
    cx, cy = 14.5, 16.0

    def loop(rx, ry, phase):
        n = 0
        last = None
        for step in range(720):
            t = math.radians(step / 2.0)
            p = (round(cx + rx * math.cos(t)), round(cy + ry * math.sin(t)))
            if p != last:
                f.put(p[0], p[1], chain_link(n + phase))
                n += 1
                last = p

    loop(10.0, 7.0, 0)
    loop(5.0, 2.6, 1)
    for deg in range(15, 360, 45):  # cross chains
        t = math.radians(deg)
        for k, r in enumerate((0.62, 0.74, 0.86)):
            f.put(round(cx + 10.0 * r * math.cos(t)), round(cy + 7.0 * r * math.sin(t)),
                  (B_LI, B_MD, B_GL)[k])
    # loose tail and tensioner hook
    for k, (x, y) in enumerate(((24, 20), (25, 21), (26, 22), (27, 22), (28, 23), (29, 24))):
        f.put(x, y, chain_link(k))
    f.pts(B_IN, (29, 25), (29, 26), (28, 27), (27, 27))
    f.put(26, 26, B_GL)
    return f.outline(B_DK)


def tyre_disc(f, cx, cy, outer, inner):
    """Loose tyre seen from the side: sidewall lit from the upper left,
    open bead hole in the middle."""
    for y in range(32):
        for x in range(32):
            d = math.hypot(x - cx, y - cy)
            if inner <= d < outer:
                lit = (x - cx) + (y - cy)
                c = R[3] if lit < -3 else (R[2] if lit < 6 else R[1])
                f.put(x, y, c)
    for (x, y) in list(f.px):
        d = math.hypot(x - cx, y - cy)
        if d < inner + 1.0:   # bead
            f.put(x, y, R[4] if (x - cx) + (y - cy) > 0 else R[1])
        elif d >= outer - 1.0 and (x - cx) + (y - cy) < -5:
            f.put(x, y, R[4])  # lit tread shoulder
    return f


def mud_tyre():
    """Chunky off-road tyre: square lugs stand out all round the tread and
    run down the sidewall as shoulder bars."""
    f = Frame()
    cx, cy = 15.5, 15.5
    tyre_disc(f, cx, cy, 10.6, 4.6)
    for y in range(32):
        for x in range(32):
            dx, dy = x - cx, y - cy
            d = math.hypot(dx, dy)
            seg = (math.degrees(math.atan2(dy, dx)) + 7.5) % 30.0
            lug = seg < 15.0
            if 10.6 <= d < 12.7 and lug:      # lugs proud of the tread
                f.put(x, y, R[4] if dx + dy < -4 else (R[3] if dx + dy < 8 else R[2]))
            elif 7.6 <= d < 10.6:
                if not lug:                   # deep grooves between them
                    f.put(x, y, R[0])
                elif dx + dy < -4:
                    f.put(x, y, R[4])
    return f.outline(R[0])


def runflat_tyre():
    """Run-flat tyre: plain road tread, and inside the bead the solid
    support ring that carries the wheel when the air is gone."""
    f = Frame()
    cx, cy = 15.5, 15.5
    tyre_disc(f, cx, cy, 11.6, 6.6)
    for y in range(32):
        for x in range(32):
            dx, dy = x - cx, y - cy
            d = math.hypot(dx, dy)
            if 3.4 <= d < 6.6:                # the insert
                c = RED if dx + dy < -2 else RED_D
                if d >= 5.6:
                    c = R[0]                  # gap between insert and bead
                elif d < 4.4 and dx + dy > 1:
                    c = (232, 120, 104)       # lit inner lip
                f.put(x, y, c)
            elif 9.2 <= d < 10.2 and (math.degrees(math.atan2(dy, dx)) % 20.0) < 9.0:
                f.put(x, y, R[0])             # fine road tread sipes
    f.pts(B_GL, (9, 8), (10, 7))              # sidewall lettering glint
    f.pts(B_IN, (11, 6))
    return f.outline(R[0])


def grouser_bar(f, x0, y0, n=19):
    """One bolt-on track cleat: flat shoe with the raised bar along it."""
    f.rect(x0, y0, x0 + n, y0 + 4, B_FA)
    f.hline(x0, x0 + n, y0, B_GL)             # raised bar, lit edge
    f.hline(x0, x0 + n, y0 + 1, B_LI)
    f.hline(x0, x0 + n, y0 + 2, B_MD)         # its shadow on the shoe
    f.hline(x0, x0 + n, y0 + 4, B_IN)
    f.vline(x0 + n, y0, y0 + 4, B_IN)
    for x in (x0 + 2, x0 + n - 2):            # bolt holes
        f.put(x, y0 + 3, B_DK)
        f.put(x + 1, y0 + 3, B_GL)


def grousers():
    """Three steel grouser bars strapped into a bundle."""
    f = Frame()
    grouser_bar(f, 8, 9)
    grouser_bar(f, 4, 14)
    grouser_bar(f, 7, 19)
    f.outline(B_DK)
    for (x0, x1, y) in ((4, 28, 14), (7, 24, 19)):  # dark joint between bars
        for x in range(x0, x1):
            if (x, y - 1) in f.px and f.px[(x, y - 1)][:3] != B_DK:
                f.put(x, y - 1, B_OL)
    for x in (13, 14, 20, 21):                # two straps round the bundle
        for y in range(8, 25):
            if (x, y) in f.px:
                f.put(x, y, CORD if x in (13, 20) else (112, 98, 72))
    return f


def chains_tread():
    """Over wheel_t_dark S/N (tyre end on, x12..18, y9..25): cross chains
    over the tread, hooked to the side chains at both edges."""
    f = Frame()
    for y in (11, 15, 19, 23):
        for k, x in enumerate(range(13, 18)):
            f.put(x, y - (k % 2), B_GL if k % 2 == 0 else LEAD[0])
            f.put(x, y + 1 - (k % 2), R[0], 200)   # shadow under the links
        f.put(12, y, B_MD)                    # side chain, either edge
        f.put(18, y, B_MD)
        f.put(11, y, B_OL, 235)
        f.put(19, y, B_OL, 235)
    for y in (13, 17, 21):                    # side chain between the hooks
        f.put(12, y, B_OL, 220)
        f.put(18, y, B_OL, 220)
    return f


def chains_side():
    """Over wheel_t_dark E/W (side view, tyre x7..24, y0..17): the side
    chain as a ring on the sidewall and the ends of the cross chains
    running out over the tread edge."""
    f = Frame()
    cx, cy = 15.5, 8.5
    for y in range(18):
        for x in range(7, 25):
            dx, dy = x - cx, y - cy
            d = math.hypot(dx, dy)
            deg = math.degrees(math.atan2(dy, dx)) % 360.0
            if 5.0 <= d < 6.0:                # side chain ring
                f.put(x, y, chain_link(int(deg // 15)))
            elif 6.0 <= d < 9.0 and ((deg + 5.0) % 45.0) < 10.0:
                f.put(x, y, B_GL if d < 7.4 else LEAD[0])  # cross chain ends
    return f


def mud_tread():
    """Over wheel_t_dark S/N: staggered square lugs with deep grooves,
    the shoulder lugs standing proud of the tyre edge."""
    f = Frame()
    for y in range(10, 25):
        row = (y - 10) % 4
        left = row in (0, 1)                  # lugs alternate left / right
        for x in range(13, 18):
            f.put(x, y, R[0])
        if left:
            f.rect(12, y, 14, y, R[3] if row else R[4])
            f.put(16, y, R[2])
            f.put(11, y, R[0])
        else:
            f.rect(16, y, 18, y, R[3] if row == 3 else R[4])
            f.put(14, y, R[2])
            f.put(19, y, R[0])
    f.pts(R[0], (11, 9), (19, 12), (11, 13), (19, 16), (11, 17), (19, 20), (11, 21), (19, 24))
    return f


def mud_side():
    """Over wheel_t_dark E/W: blocky lugs round the tread edge with black
    grooves cut between them down into the sidewall."""
    f = Frame()
    cx, cy = 15.5, 8.5
    for y in range(18):
        for x in range(7, 25):
            dx, dy = x - cx, y - cy
            d = math.hypot(dx, dy)
            lug = ((math.degrees(math.atan2(dy, dx)) + 11.25) % 45.0) < 22.5
            if 6.2 <= d < 9.2:
                if not lug:
                    f.put(x, y, R[0])
                elif d >= 7.3:
                    f.put(x, y, R[4] if dx + dy < 2 else R[3])
    return f


def grousers_tread():
    """Over tracks S/N (links seen from above, x4..25, a link every four
    rows): a bright raised cleat bolted across every other link, a little
    wider than the track."""
    f = Frame()
    for y in (4, 12, 20, 28):
        f.hline(4, 25, y - 1, B_GL)
        f.hline(4, 25, y, B_LI)
        f.hline(4, 25, y + 1, BLACK, 215)     # shadow of the raised bar
        f.pts(B_IN, (4, y), (25, y))
        f.pts(B_DK, (3, y - 1), (3, y), (26, y - 1), (26, y))
        f.pts(B_DK, (8, y), (21, y))          # bolts
        f.pts(B_OL, (14, y), (15, y))
    return f


def grousers_side():
    """Over tracks E/W (side view): tall steel cleats on the ground run in
    place of the short pads, and their tops showing along the upper run."""
    f = Frame()
    for x in (3, 8, 13, 18, 23, 28):
        f.vline(x - 1, 28, 30, B_GL)
        f.vline(x, 28, 31, B_LI)
        f.vline(x + 1, 28, 30, B_IN)
        f.put(x - 1, 31, B_MD)
        f.put(x + 1, 31, B_OL)
        f.vline(x, 0, 1, B_GL)                # upper run
        f.put(x - 1, 0, B_GL)
        f.vline(x + 1, 0, 2, B_OL)
        f.put(x, 2, B_MD)
    return f


def armour_plate():
    """Loose armour plate lying flat: a thick slab seen from above and a
    little from the front. The top face is darker than car_panel, bevelled
    all round and bolted along its edges; the front edge shows the banded
    layers of c_armoredwall (outline grey between lit and face grey)."""
    f = Frame()
    for y in range(7, 20):                    # top face
        for x in range(4, 28):
            if (x in (4, 27)) and y == 7:
                continue                      # clipped corners
            f.put(x, y, B_IN if y < 14 else B_MD)
    f.hline(5, 26, 7, B_GL)                   # bevel: lit top and left ...
    f.hline(5, 26, 8, B_LI)
    f.vline(4, 8, 18, B_LI)
    f.vline(5, 9, 17, B_FA)
    f.hline(5, 27, 19, B_OL)                  # ... shaded bottom and right
    f.vline(27, 8, 19, B_OL)
    f.vline(26, 9, 18, B_MD)
    f.put(5, 8, B_GL)
    f.hline(8, 23, 13, B_FA)                  # rolling sheen across the face
    for (x, y) in ((7, 10), (12, 10), (17, 10), (22, 10), (7, 16), (12, 16), (17, 16), (22, 16),
                   (7, 13), (22, 13)):        # bolt holes, far rim catching light
        f.put(x, y, B_DK)
        f.put(x + 1, y, B_OL)
        f.put(x + 1, y + 1, B_GL)
    for y, c in ((20, B_LI), (21, B_OL), (22, B_LI), (23, B_OL), (24, B_FA), (25, B_OL)):
        f.hline(4 if y < 25 else 5, 27 if y < 25 else 26, y, c)  # banded front edge
    f.vline(27, 20, 24, B_OL)
    return f.outline(B_DK)


WARM, WARM_HOT, WARM_EDGE, GLOW = (255, 246, 208), (255, 255, 244), (240, 214, 150), (255, 236, 160)
SHARD = (190, 214, 214)
LAMP_DIRS = ('S', 'N', 'E', 'W')


def fitted_headlight(facing, mode):
    """A headlamp fitted on the front edge of a car frame tile, seen from
    above: grey bucket inboard, chrome rim, domed lens pointing out of the
    tile. Drawn once in lamp coordinates (u across 0..7, d = distance in
    from the tile edge) and turned to the facing; the lit side is always
    the upper or left one. mode is 'off', 'on' or 'smashed'."""
    f = Frame()

    def at(u, d):
        if facing == 'S':
            return 12 + u, 31 - d
        if facing == 'N':
            return 12 + u, d
        if facing == 'E':
            return 31 - d, 12 + u
        return d, 12 + u

    def put(u, d, c, a=255):
        x, y = at(u, d)
        f.put(x, y, c, a)

    # bucket (d 7..8), chrome rim (d 6 and the cheeks of the lens)
    for u in range(1, 7):
        put(u, 8, B_MD)
    for u in range(8):
        put(u, 7, B_LI if u < 3 else (B_FA if u < 6 else B_IN))
        put(u, 6, B_GL if u < 5 else B_LI)
    put(1, 8, B_FA)
    for d in (4, 5):
        put(0, d, B_GL)
        put(7, d, B_IN)
    put(1, 3, B_LI)
    put(6, 3, B_IN)
    lens = [(u, d) for d in (4, 5) for u in range(1, 7)] + [(u, 3) for u in range(2, 6)]
    if mode == 'off':
        for u, d in lens:
            put(u, d, GLASS_D if (d == 3 or u == 6) else GLASS)
        put(1, 5, GLINT2)
        put(2, 5, GLINT)
        put(2, 4, GLINT)
        put(4, 4, (16, 28, 28))
    elif mode == 'on':
        for u, d in lens:
            put(u, d, WARM)
        for u, d in ((3, 4), (4, 4), (3, 5), (4, 5), (3, 3)):
            put(u, d, WARM_HOT)
        put(1, 5, WARM_EDGE)
        put(6, 5, WARM_EDGE)
        put(6, 4, WARM_EDGE)
    else:
        for u, d in lens:
            put(u, d, BLACK if (u + d) % 2 else GLASS_D)
        # jagged glass left in the rim, and the bare bulb holder
        put(1, 5, SHARD)
        put(1, 4, GLINT2)
        put(2, 5, GLINT)
        put(6, 5, GLINT2)
        put(5, 3, SHARD)
        put(4, 5, GLINT)
        put(3, 4, B_MD)
        put(4, 4, B_OL)
    f.outline(B_DK)
    if mode == 'on':
        # glow fan widening toward the tile edge
        for d, u0, u1, a in ((2, 0, 7, 170), (1, -1, 8, 110), (0, -2, 9, 60)):
            for u in range(u0, u1 + 1):
                put(u, d, GLOW, a if u0 < u < u1 else a * 2 // 3)
        for u in (2, 3, 4, 5):
            put(u, 2, WARM, 215)
        put(-1, 3, GLOW, 70)
        put(8, 3, GLOW, 70)
    elif mode == 'smashed':
        # shards fallen in front of the lamp
        put(2, 1, SHARD, 240)
        put(5, 0, GLINT2, 240)
        put(6, 1, SHARD, 220)
        put(0, 0, GLINT2, 215)
    return f


def lamp_state(mode):
    return ([fitted_headlight(k, mode) for k in LAMP_DIRS], 4)


def states():
    """name -> (frames, dirs)"""
    return {
        'car_panel': ([car_panel()], 1),
        'car_door': ([car_door()], 1),
        'car_door_glazed': ([car_door_glazed()], 1),
        'car_window': ([car_window()], 1),
        'car_windshield': ([car_windshield()], 1),
        'car_battery': ([car_battery()], 1),
        'headlight': ([headlight()], 1),
        'screw_jack': ([screw_jack()], 1),
        'hydraulic_jack': ([hydraulic_jack()], 1),
        'fuel_leak': ([fuel_leak()], 1),
        'wheel_worn': ([wheel_worn_tread(), wheel_worn_tread(), wheel_worn_side(), wheel_worn_side()], 4),
        'track_worn': ([track_worn_tread(), track_worn_tread(), track_worn_side(), track_worn_side()], 4),
        'jacked': ([jacked()], 1),
        'headlight_off': lamp_state('off'),
        'headlight_on': lamp_state('on'),
        'headlight_smashed': lamp_state('smashed'),
        'snow_chains': ([snow_chains()], 1),
        'mud_tyre': ([mud_tyre()], 1),
        'runflat_tyre': ([runflat_tyre()], 1),
        'grousers': ([grousers()], 1),
        'chains_on': ([chains_tread(), chains_tread(), chains_side(), chains_side()], 4),
        'mud_on': ([mud_tread(), mud_tread(), mud_side(), mud_side()], 4),
        'grousers_on': ([grousers_tread(), grousers_tread(), grousers_side(), grousers_side()], 4),
        'armour_plate': ([armour_plate()], 1),
    }


# -------------------------------------------------------------------- dmi

def render(st):
    frames = [fr for group, _ in st.values() for fr in group]
    rows = -(-len(frames) // COLUMNS)
    sheet = Image.new('RGBA', (32 * COLUMNS, 32 * rows), (0, 0, 0, 0))
    for i, fr in enumerate(frames):
        sheet.paste(fr.image(), (i % COLUMNS * 32, i // COLUMNS * 32))
    text = '# BEGIN DMI\nversion = 4.0\n\twidth = 32\n\theight = 32\n'
    for name, (group, dirs) in st.items():
        text += 'state = "%s"\n\tdirs = %d\n\tframes = %d\n' % (name, dirs, len(group) // dirs)
    text += '# END DMI\n'
    return sheet, text


def write_dmi(path, st):
    sheet, text = render(st)
    meta = PngImagePlugin.PngInfo()
    meta.add_text('Description', text, zip=True)
    sheet.save(path, format='PNG', pnginfo=meta)


# ---------------------------------------------------------------- preview

BG, BG2, INK = (112, 116, 108), (96, 100, 94), (240, 240, 232)
UNDER = {  # overlay -> (existing state it lies on, per direction)
    'fuel_leak': 'frame_steel', 'wheel_worn': 'wheel_t_dark', 'track_worn': 'tracks',
    'jacked': 'frame_steel',
    'headlight_off': 'frame_steel', 'headlight_on': 'frame_steel', 'headlight_smashed': 'frame_steel',
    'chains_on': 'wheel_t_dark', 'mud_on': 'wheel_t_dark', 'grousers_on': 'tracks',
}
DIRNAMES = ('S', 'N', 'E', 'W')


def existing(repo, name):
    """The frames of one state of vehicleparts.dmi, or None."""
    path = Path(repo) / 'icons/obj/vehicles/vehicleparts.dmi' if repo else None
    if not path or not path.is_file():
        return None
    with Image.open(path) as im:
        text = im.info.get('Description', '')
        im = im.convert('RGBA')
    cols, index = im.width // 32, 0
    for n, d, fr in re.findall(r'state = "([^"]*)"\n\tdirs = (\d+)\n\tframes = (\d+)', text):
        count = int(d) * int(fr)
        if n == name:
            return [im.crop(((index + k) % cols * 32, (index + k) // cols * 32,
                             (index + k) % cols * 32 + 32, (index + k) // cols * 32 + 32))
                    for k in range(int(d))]
        index += count
    return None


def write_preview(path, st, repo=None, scale=4):
    cell, pad, label = 32 * scale, 8, 14
    boxes = []  # (label, image)
    for name, (group, dirs) in st.items():
        for k in range(dirs):
            boxes.append((name + (' ' + DIRNAMES[k] if dirs > 1 else ''), group[k].image()))
    for name, base in UNDER.items():
        frames = existing(repo, base)
        if not frames:
            continue
        group, dirs = st[name]
        for k in range(dirs):
            under = frames[k if dirs > 1 and len(frames) > k else 0].copy()
            under.alpha_composite(group[k].image())
            boxes.append(('%s%s on base' % (name, ' ' + DIRNAMES[k] if dirs > 1 else ''), under))
    per_row = 6
    rows = -(-len(boxes) // per_row)
    bw, bh = cell + pad * 2, cell + pad * 2 + label
    sheet = Image.new('RGBA', (bw * per_row, bh * rows), BG + (255,))
    draw = ImageDraw.Draw(sheet)
    for i, (text, im) in enumerate(boxes):
        x, y = i % per_row * bw, i // per_row * bh
        draw.rectangle((x + pad - 1, y + label + pad - 1, x + pad + cell, y + label + pad + cell),
                       outline=BG2)
        draw.text((x + pad, y + 3), text, fill=INK)
        sheet.alpha_composite(im.resize((cell, cell), Image.NEAREST), (x + pad, y + label + pad))
    sheet.convert('RGB').save(path, format='PNG')


def main():
    ap = argparse.ArgumentParser(description=__doc__.split('\n\n')[0])
    ap.add_argument('--out', required=True, help='directory for vehicle_maintenance.dmi and preview.png')
    ap.add_argument('--repo', default=None, help='Civ13 checkout, to show overlays on existing sprites')
    args = ap.parse_args()
    out = Path(args.out)
    out.mkdir(parents=True, exist_ok=True)
    st = states()
    write_dmi(out / 'vehicle_maintenance.dmi', st)
    write_preview(out / 'preview.png', st, args.repo)
    print('wrote %s (%d states) and preview.png' % (out / 'vehicle_maintenance.dmi', len(st)))


if __name__ == '__main__':
    main()
