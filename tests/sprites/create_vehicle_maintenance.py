"""Hand-placed 32px art for component-level vehicle maintenance: loose car
body parts (panel, door, glazed door, window, windshield), a car battery, a
headlight, a screw jack and a hydraulic jack, plus four overlays (fuel leak,
worn wheel, worn track, jacked corner) and three fitted-headlamp overlays
(headlight_off, headlight_on, headlight_smashed). Wheel upgrades follow:
four loose items (snow_chains, mud_tyre, runflat_tyre, grousers) and three
fitted overlays (chains_on and mud_on over a tyre, grousers_on over a track).
Then comes armour_plate, a loose thick armour plate in the banded steel of
c_armoredwall. Aircraft maintenance follows: two loose parts (propeller, a
two-blade laminated wooden airscrew with brass tip caps, and rotor_blades, a
strapped bundle of metal helicopter rotor blades), two damage overlays for
any aircraft section tile of lightplane.dmi, huey_airframe.dmi or
r4_airframe.dmi (airframe_worn: scuffs, dents and small bullet holes;
airframe_torn: torn skin with the ribs showing, holes and soot),
canopy_cracked (a crack star for cockpit glass, centred on the tile) and
the broken stopped propellers prop_broken, twin_prop_left_broken and
twin_prop_right_broken, drawn INSTEAD of "prop", "twin_prop_left" and
"twin_prop_right" of lightplane.dmi. Vehicle gun mounts come last, in the
steel greys of armour_plate and the jacks: two loose items with no gun in
them (gun_mount, the roof mount: a bolted hatch ring with a short pintle
post and an empty swivel cradle; gun_mount_rear, the same post and cradle
on a screw clamp) and the two fitted mounts drawn under the emplaced gun,
seen from straight above, one state for each heading of the vehicle
(sunroof_ring_north/south/east/west: a raised ring round a dark sunroof
opening, lid open toward the vehicle's front; gun_mount_rear_north/south/
east/west: a clamp bar on the rear roof edge with a half-round shelf hung
off the back), and last the gun itself as it shows on a fitted mount,
without tripod or carriage, seen from straight above with its pivot at the
tile centre, in the gunmetal of icons/obj/guns/mgs.dmi (mounted_heavy,
mounted_water, mounted_medium, mounted_autocannon, mounted_gatling: four
directions each, S, N, E, W, the direction being the gun's aim. Two
overlays for an airship deck tile close the sheet, the same pair for the
wood_ship planks of icons/turf/floors.dmi and the airship_deck_aluminium
and airship_deck_steel plates of airship_hull.dmi: air_deck_worn (scuffs,
dents, a hairline crack and a sliver torn out along a plank edge) and
air_deck_holed (a ragged hole with the dark drop below, a splintered rim
and cracks running out); both use only dark shade, pale glints and neutral
greys so they read on all three decks.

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
frame tile (S bottom, N top, E right, W left). The three broken propellers
have four directions (S, N, E, W) too, on the same rows, columns and hub as
the lightplane.dmi propeller each replaces: one blade is snapped off near
the hub and the other has lost its tip, with pale splintered wood at both
breaks. The aircraft overlays keep their marks toward the middle of the
tile and use dark and light pixels side by side, so they read on the light
grey plane skin and on olive drab alike.
Every other state has one direction.

    python3 create_vehicle_maintenance.py --out <dir> [--repo <Civ13 checkout>]

writes <dir>/vehicle_maintenance.dmi and <dir>/preview.png. With --repo the
preview also shows each overlay on the existing sprite it is meant for, and
--planes-preview <png> writes a review sheet of the aircraft states alone,
on the aircraft sections, beside the normal propellers and (from the rotor
sheets of scripts/draw_huey.py and create_r4_helicopter.py) rotor_broken
beside rotor.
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


def pintle(f, foot):
    """A short pintle post from row 11 down to row foot, and on it a swivel
    cradle: an empty U-shaped yoke with a trunnion pin hole in each arm."""
    f.rect(14, 11, 17, foot, B_FA)            # post: lit left, shaded right
    f.vline(14, 11, foot, B_GL)
    f.vline(15, 11, foot, B_LI)
    f.vline(17, 11, foot, B_MD)
    f.hline(14, 17, 14, B_OL)                 # swivel joint
    f.hline(14, 17, 15, B_IN)
    f.pts(B_GL, (14, 15))
    f.rect(9, 9, 22, 11, B_FA)                # cradle: the bridge of the yoke ...
    f.hline(9, 22, 9, B_LI)
    f.hline(9, 22, 11, B_MD)
    for x0 in (9, 20):                        # ... and its two arms
        f.rect(x0, 3, x0 + 2, 9, B_FA)
        f.vline(x0, 3, 9, B_GL if x0 == 9 else B_LI)
        f.vline(x0 + 2, 3, 8, B_MD)
        f.put(x0 + 1, 5, B_DK)                # trunnion pin hole
        f.put(x0 + 1, 4, B_GL)
    f.hline(12, 19, 8, B_DK)                  # empty seat of the cradle
    f.pts(B_DK, (15, 10), (16, 10))           # head of the pivot bolt
    f.put(15, 9, B_GL)


def gun_mount():
    """Loose roof gun mount, seen from above and a little from the front
    like armour_plate: the steel hatch ring that goes round a sunroof, lying
    on the ground (the ground shows through it), bolted all round, with a
    short pintle post and its empty swivel cradle standing on a lug at the
    far side of the ring."""
    f = Frame()
    cx, cy = 15.5, 22.0
    hole = set()
    for y in range(32):                       # the ring, an annulus seen at a slant
        for x in range(32):
            d = ((x - cx) / 13.2) ** 2 + ((y - cy) / 7.4) ** 2
            i = ((x - cx) / 8.6) ** 2 + ((y - cy) / 3.9) ** 2
            if i < 1.0:
                hole.add((x, y))
            elif d < 1.0:
                far = (x - cx) * 0.6 + (y - cy) < 0
                c = B_FA if far else B_IN
                if d > 0.84:                  # outer bevel: lit far-left rim, shaded near-right
                    c = B_LI if (x - cx) * 0.6 + (y - cy) < -1 else B_OL
                f.put(x, y, c)
    for (x, y) in sorted(hole):               # the ring's inner wall: dark at the far side, lit near
        if (x, y - 1) not in hole:
            f.put(x, y, B_DK)
        elif (x, y - 2) not in hole and 9 < x < 22:
            f.put(x, y, B_OL)
        elif (x, y + 1) not in hole:
            f.put(x, y, B_GL if x < 16 else B_LI)
    for x in range(3, 29):                    # the ring's thickness, along its near edge
        y = max(p[1] for p in f.px if p[0] == x)
        if y > 24:
            f.put(x, y + 1, B_FA if x < 17 else B_MD)
    f.hline(8, 12, 16, B_GL)                  # glint on the far rim
    for (x, y) in ((4, 21), (8, 26), (22, 26), (26, 21), (22, 17), (8, 17)):
        f.put(x, y, B_GL)                     # bolts, heads catching the light
        f.put(x + 1, y, B_DK)
        f.put(x, y + 1, B_DK)
        f.put(x + 1, y + 1, B_DK)
    f.rect(12, 15, 19, 17, B_FA)              # lug on the far rim, the foot of the post
    f.hline(12, 19, 15, B_LI)
    f.hline(12, 19, 18, B_OL)
    f.pts(B_OL, (12, 17), (19, 17))
    f.pts(B_OL, (20, 17), (20, 18), (21, 18))  # its shadow on the ring
    pintle(f, 16)
    return f.outline(B_DK)


def gun_mount_rear():
    """Loose rear gun mount, seen from the side: the same pintle post and
    empty cradle on a bolt-on screw clamp - a C-shaped jaw, open to the
    right, with a clamp screw, its pad and a T handle."""
    f = Frame()
    f.rect(6, 18, 25, 21, B_FA)               # upper jaw, the shelf the post stands on
    f.hline(6, 25, 18, B_GL)
    f.hline(7, 25, 19, B_LI)
    f.hline(10, 25, 21, B_MD)
    f.rect(6, 19, 9, 28, B_FA)                # spine
    f.vline(6, 19, 28, B_LI)
    f.vline(9, 22, 25, B_MD)
    f.rect(6, 26, 22, 28, B_IN)               # lower jaw
    f.hline(10, 22, 26, B_FA)
    f.hline(6, 22, 28, B_MD)
    f.pts(B_DK, (7, 20), (7, 27))             # rivets at the corners of the C
    f.pts(B_GL, (8, 20), (8, 27))
    for (x, y) in ((21, 19), (24, 19)):       # bolt heads on the shelf
        f.put(x, y, B_DK)
        f.put(x, y + 1, B_GL)
    f.rect(18, 23, 19, 30, B_IN)              # clamp screw, threaded
    for y in (23, 25, 29):
        f.hline(18, 19, y, B_OL)
    f.vline(18, 24, 24, B_GL)
    f.rect(16, 22, 21, 22, B_LI)              # its pad, under the upper jaw's grip
    f.rect(15, 30, 22, 30, B_FA)              # T handle
    f.pts(B_GL, (15, 30), (16, 30))
    f.pts(B_MD, (22, 30))
    f.rect(12, 16, 19, 17, B_FA)              # collar round the foot of the post
    f.hline(12, 19, 16, B_LI)
    f.pts(B_OL, (12, 17), (19, 17))
    pintle(f, 16)
    return f.outline(B_DK)


def bevel(f, lit, shade):
    """Light a flat shape seen from above from the upper left: its edge
    pixels facing up or left take lit, those facing down or right shade."""
    px = set(f.px)
    for (x, y) in px:
        if (x, y - 1) not in px or (x - 1, y) not in px:
            f.put(x, y, lit)
        elif (x, y + 1) not in px or (x + 1, y) not in px:
            f.put(x, y, shade)
    return f


def turned_point(x, y, facing):
    """One pixel of a north-facing frame, as turn() moves it."""
    return {'S': (31 - x, 31 - y), 'E': (31 - y, x), 'W': (y, 31 - x)}.get(facing, (x, y))


def sunroof_ring(facing):
    """Fitted roof gun mount, seen from straight above on the vehicle's
    roof and centred on the tile: a raised steel ring with rounded corners
    round a square sunroof, the opening dark so a gunner reads as standing
    up through it, and the hatch lid swung up and open toward the vehicle's
    front, standing on two hinges at that edge of the ring. facing is the
    vehicle's heading; the light stays upper left whichever way it faces."""
    ring = Frame()
    for y in range(5, 27):
        for x in range(5, 27):
            if (x in (5, 26)) and (y in (5, 26)):
                continue                      # rounded corners
            if not (8 <= x <= 23 and 8 <= y <= 23):
                ring.put(x, y, B_FA)
    bevel(ring, B_GL, B_MD)
    for (x, y) in ((6, 6), (25, 6), (6, 25), (25, 25)):
        ring.put(x, y, B_FA)
    ring.outline(B_DK)                        # also rims the opening
    f = Frame()
    f.rect(8, 8, 23, 23, BLACK)               # the opening
    f.hline(9, 23, 8, R[0])                   # deep shadow under the lit side of the ring
    f.vline(8, 8, 23, R[0])
    f.hline(10, 22, 23, B_DK)                 # the far wall of the cut catches a little light
    f.vline(23, 10, 22, B_DK)
    f.over(ring)
    lid = Frame()                             # the lid on edge, drawn for a north heading
    lid.rect(6, 1, 25, 3, B_FA)
    for (x, y) in ((9, 4), (10, 4), (21, 4), (22, 4)):
        lid.put(x, y, B_OL)                   # hinge knuckles on the ring
    lid = turn(lid, facing)
    bevel(lid, B_GL, B_MD)
    for (x, y) in ((9, 4), (10, 4), (21, 4), (22, 4)):
        lid.put(*turned_point(x, y, facing), B_OL)
    for (x, y) in ((14, 2), (15, 2), (16, 2), (17, 2)):
        lid.put(*turned_point(x, y, facing), B_DK)   # grab handle
    lid.outline(B_DK)
    for p, c in lid.px.items():               # the lid's outline does not cut into the ring's lit rim
        if c[:3] != B_DK or p not in f.px:
            f.px[p] = c
    for (x, y) in ((9, 4), (10, 4), (21, 4), (22, 4)):
        f.put(*turned_point(x, y, facing), B_OL)
    return f


def gun_mount_rear_fitted(facing):
    """Fitted rear gun mount, seen from straight above. The gun's tile is
    centred two pixels inside the vehicle's back edge (GUN_MOUNT_REAR_PUSH
    in vehicle_conversions.dm), so for a north heading the edge runs under
    rows 17/18: a clamp bar bolted across the last pixels of the roof, and
    behind it, hung off the back, a half-round steel shelf with the pintle
    socket in it, where the gun's own tripod stands. facing is the
    vehicle's heading; the light stays upper left whichever way it faces."""
    shelf = Frame()
    for y in range(18, 32):                   # the shelf, behind the edge
        for x in range(32):
            if ((x - 15.5) / 12.6) ** 2 + ((y - 17.5) / 13.4) ** 2 < 1.0:
                shelf.put(x, y, B_MD)
    bar = Frame()
    bar.rect(4, 12, 27, 17, B_FA)             # the clamp bar, on the roof
    shelf, bar = turn(shelf, facing), turn(bar, facing)
    bevel(shelf, B_IN, B_OL)
    bevel(bar, B_GL, B_IN)
    f = Frame()
    f.over(shelf)
    for (x, y) in [(x, y) for y in range(20, 30, 2) for x in range(5 + (y // 2) % 2 * 2, 27, 4)]:
        p = turned_point(x, y, facing)        # tread plate
        if p in shelf.px and shelf.px[p][:3] == B_MD:
            f.put(p[0], p[1], B_IN)
    for y in range(19, 24):                   # pintle socket: a collar with a dark bore
        for x in range(13, 19):
            if (x in (13, 18)) and (y in (19, 23)):
                continue
            p = turned_point(x, y, facing)
            f.put(p[0], p[1], B_DK if (14 <= x <= 17 and 20 <= y <= 22) else B_LI)
    f.outline(B_DK)
    bar.outline(B_DK)
    f.over(bar)
    for x in (6, 11, 20, 25):                 # bolts through the bar into the roof edge
        p = turned_point(x, 14, facing)
        f.put(p[0], p[1], B_DK)
        f.put(p[0] + 1, p[1] + 1, B_GL)
        f.put(p[0] + 1, p[1], B_OL)
        f.put(p[0], p[1] + 1, B_OL)
    for x in (9, 22):                         # two gussets from the bar down onto the shelf
        for y in (18, 19):
            p = turned_point(x, y, facing)
            f.put(p[0], p[1], B_LI)
    return f


# --------------------------------------------------- aircraft maintenance

# gunmetal of the emplaced guns of icons/obj/guns/mgs.dmi: outline, deep, shade, face, lit, glint
GM = [(15, 15, 15), (25, 25, 25), (39, 39, 39), (56, 56, 56), (78, 78, 79), (110, 109, 105)]
CAN = [(38, 39, 18), (63, 63, 43), (81, 81, 53), (106, 118, 54)]      # olive ammo can (dshk, pkm)
BELT = [(241, 185, 67), (203, 167, 58)]                               # brass of a cartridge belt (vickers)
GRIP = [(126, 66, 0), (82, 68, 64), (51, 47, 44)]                     # wooden grips (pkm)
GRIP_D = [(82, 68, 64), (69, 62, 59), (51, 47, 44)]                   # dark grips (m2)
GAT_BRASS = [(204, 160, 70), (170, 126, 76), (100, 70, 26)]           # gatling.dmi breech casing


class MountedGun:
    """A gun seen from straight above, pivot at the tile centre. Parts are
    given for a gun aimed north (muzzle toward row 0, grips toward row 31,
    the gun's left at low x) and turned to the aim; each part is lit after
    turning, so the light stays upper left whichever way the gun points.
    The gun rides FORWARD pixels ahead of its drawn rows, on the back of
    its receiver, so the breech end stays short and the gunner standing
    just behind the pivot keeps his head clear of it."""
    FORWARD = 3

    def __init__(self, aim):
        self.aim = aim
        self.f = Frame()

    def box(self, x0, y0, x1, y1, face, lit, shade, fixed=False):
        part = Frame()
        d = 0 if fixed else self.FORWARD
        part.rect(x0, y0 - d, x1, y1 - d, face)
        self.f.over(bevel(turn(part, self.aim), lit, shade))

    def tube(self, x0, y0, x1, y1, ramp):
        """A round barrel or jacket lying along the gun: ramp runs across it
        from its lit side to its shaded side."""
        if self.aim in ('S', 'W'):            # turned, the gun's left is now right or bottom
            ramp = ramp[::-1]
        for x in range(x0, x1 + 1):
            for y in range(y0 - self.FORWARD, y1 - self.FORWARD + 1):
                if y >= 0:
                    self.f.put(*turned_point(x, y, self.aim), ramp[x - x0])

    def dots(self, c, *points):
        for x, y in points:
            self.f.put(*turned_point(x, y - self.FORWARD, self.aim), c)

    def swivel(self, half=4):
        """The short cradle stub the gun rides on, in the mount's own steel:
        two trunnion ears showing either side of the receiver at the pivot."""
        self.box(15 - half, 14, 16 + half, 17, B_IN, B_LI, B_OL, fixed=True)

    def done(self):
        return self.f.outline(GM[0])


def mounted_heavy(aim):
    """12.7 mm heavy machine gun on a pintle (M2 Browning, DShK, NSVT): a
    thick barrel in a perforated jacket, a big receiver, spade grips and an
    ammunition can hung on the gun's left with the belt running in."""
    g = MountedGun(aim)
    g.swivel(4)
    g.tube(15, 4, 16, 6, (GM[5], GM[3]))                  # barrel
    g.dots(GM[2], (15, 4), (16, 4))                       # muzzle
    g.tube(14, 6, 17, 11, (GM[5], GM[4], GM[3], GM[2]))   # perforated jacket
    g.dots(GM[1], (15, 7), (16, 9), (15, 11), (14, 8), (17, 10))
    g.box(8, 12, 12, 18, CAN[2], CAN[3], CAN[1])          # ammunition can
    g.dots(CAN[0], (9, 15), (10, 15), (11, 15))           # its lid seam ...
    g.dots(BELT[0], (12, 13), (13, 13))                   # ... and the belt into the feed
    g.dots(BELT[1], (12, 14))
    g.box(13, 12, 18, 20, GM[3], GM[5], GM[2])            # receiver
    g.box(14, 13, 17, 15, GM[4], GM[5], GM[3])            # feed cover
    g.dots(GM[1], (15, 17), (16, 17), (15, 19), (16, 19))  # top plate slot, rear sight
    g.dots(GM[5], (15, 18))
    g.box(13, 21, 14, 23, GRIP_D[1], GRIP_D[0], GRIP_D[2])      # spade grips
    g.box(17, 21, 18, 23, GRIP_D[1], GRIP_D[0], GRIP_D[2])
    g.dots(GM[2], (15, 21), (16, 21))                     # butterfly trigger
    return g.done()


def mounted_water(aim):
    """Water-cooled machine gun on a pintle (Maxim, MG08, Vickers): a fat
    round water jacket with end caps and a filler plug, a narrow receiver,
    spade grips and a belt box on the gun's right."""
    g = MountedGun(aim)
    g.swivel(4)
    g.tube(15, 4, 16, 5, (GM[4], GM[2]))                  # muzzle booster
    g.tube(13, 6, 18, 12, (GM[5], GM[4], GM[4], GM[3], GM[3], GM[2]))   # water jacket
    g.tube(13, 6, 18, 6, (BELT[0], BELT[1], BELT[1], GAT_BRASS[1], GAT_BRASS[1], GAT_BRASS[2]))  # brass end caps
    g.tube(13, 12, 18, 12, (BELT[0], BELT[1], BELT[1], GAT_BRASS[1], GAT_BRASS[1], GAT_BRASS[2]))
    g.dots(GM[1], (15, 8), (16, 8))                       # filler plug
    g.dots(GM[5], (15, 9))
    g.dots(GM[2], (14, 10), (16, 10), (14, 11), (16, 11))  # corrugations
    g.box(19, 12, 23, 17, CAN[2], CAN[3], CAN[1])         # belt box
    g.dots(CAN[0], (20, 14), (21, 14), (22, 14))
    g.dots(BELT[0], (18, 13), (19, 13), (20, 13))         # belt into the feed block
    g.dots(BELT[1], (19, 14))
    g.box(14, 13, 17, 20, GM[3], GM[5], GM[2])            # receiver
    g.dots(GM[1], (15, 16), (16, 16), (15, 18), (16, 18))
    g.dots(GM[5], (15, 17))
    g.box(13, 21, 14, 22, GRIP[1], GRIP[0], GRIP[2])      # spade grips
    g.box(17, 21, 18, 22, GRIP[1], GRIP[0], GRIP[2])
    g.dots(GM[2], (15, 21), (16, 21))                     # thumb trigger
    return g.done()


def mounted_medium(aim):
    """Air-cooled medium machine gun on a pintle (PKM, M1919, MG34, FN MAG
    and the like): a slim barrel in a slotted jacket with a flash hider, a
    narrow receiver, a small belt box on the left and a short grip."""
    g = MountedGun(aim)
    g.swivel(3)
    g.tube(15, 4, 16, 11, (GM[5], GM[3]))                 # barrel jacket
    g.dots(GM[1], (15, 6), (16, 8), (15, 10))             # cooling slots
    g.dots(GM[2], (15, 4), (16, 4))                       # flash hider
    g.box(10, 13, 13, 17, CAN[2], CAN[3], CAN[1])         # belt box
    g.dots(CAN[0], (11, 15), (12, 15))
    g.dots(BELT[0], (13, 13), (14, 13))                   # belt
    g.box(14, 12, 17, 19, GM[3], GM[5], GM[2])            # receiver
    g.dots(GM[1], (15, 15), (16, 15), (16, 17))
    g.dots(GM[5], (15, 16))
    g.box(15, 20, 16, 22, GRIP[1], GRIP[0], GRIP[2])      # pistol grip and stub of the butt
    return g.done()


def mounted_autocannon(aim):
    """20-30 mm autocannon on a pintle (autocannon, Bofors, Solothurn): a
    long heavy barrel stepped down to a slotted muzzle brake, a wide
    receiver with the magazine on top, and twin handles."""
    g = MountedGun(aim)
    g.swivel(5)
    g.tube(15, 6, 16, 7, (GM[5], GM[3]))                  # barrel
    g.tube(14, 3, 17, 5, (GM[5], GM[4], GM[3], GM[2]))    # muzzle brake ...
    g.dots(GM[0], (14, 4), (17, 4))                       # ... and its side slots
    g.tube(14, 8, 17, 11, (GM[5], GM[4], GM[3], GM[2]))   # recoil sleeve
    g.dots(GM[1], (14, 9), (15, 9), (16, 9), (17, 9))
    g.box(12, 12, 19, 21, GM[3], GM[5], GM[2])            # receiver
    g.box(13, 13, 18, 18, GM[1], GM[4], GM[0])            # magazine on top, a dark box
    g.dots(GM[2], (15, 15), (16, 15), (15, 16), (16, 16))  # ribbed lid
    g.dots(GM[1], (15, 20), (16, 20))                     # rear sight
    g.box(12, 22, 13, 23, GRIP_D[1], GRIP_D[0], GRIP_D[2])      # twin handles
    g.box(18, 22, 19, 23, GRIP_D[1], GRIP_D[0], GRIP_D[2])
    return g.done()


def mounted_gatling(aim):
    """Crank Gatling on a pintle: a cluster of barrels held by two plates,
    a brass breech casing, the magazine standing on top of it and the crank
    on the gun's right."""
    g = MountedGun(aim)
    g.swivel(4)
    barrels = (GM[5], GM[2], GM[4], GM[1], GM[4], GM[2])
    g.tube(13, 4, 18, 12, barrels)                        # three barrels show from above
    g.tube(13, 5, 18, 5, (GAT_BRASS[0],) * 3 + (GAT_BRASS[1],) * 2 + (GAT_BRASS[2],))   # front plate
    g.tube(13, 9, 18, 9, (GAT_BRASS[0],) * 3 + (GAT_BRASS[1],) * 2 + (GAT_BRASS[2],))   # middle plate
    g.box(12, 13, 19, 19, GAT_BRASS[1], GAT_BRASS[0], GAT_BRASS[2])   # breech casing
    g.box(15, 14, 16, 17, GM[1], GM[1], GM[1])            # magazine, end on
    g.dots(GM[4], (15, 15))
    g.box(20, 16, 22, 16, GM[3], GM[4], GM[2])            # crank arm ...
    g.box(22, 17, 22, 19, GRIP[1], GRIP[0], GRIP[2])      # ... and its wooden handle
    g.box(15, 20, 16, 22, GM[3], GM[5], GM[2])            # cascabel knob, the aiming handle
    return g.done()


MOUNTED = {'heavy': mounted_heavy, 'water': mounted_water, 'medium': mounted_medium,
           'autocannon': mounted_autocannon, 'gatling': mounted_gatling}


def mounted_state(family):
    return ([MOUNTED[family](k) for k in LAMP_DIRS], 4)


WOOD = [(226, 182, 116), (196, 148, 86), (160, 112, 60), (118, 78, 40), (70, 44, 24)]
BRASS = [(250, 226, 130), (214, 174, 70), (150, 112, 38)]
ALU = [(226, 230, 232), (188, 193, 198), (150, 156, 162), (112, 118, 124), (58, 62, 66)]
TIP_Y = (222, 200, 70)
# the lightplane.dmi propeller: black blade, yellow tips (create_twin_plane.py)
P_BLADE, P_SPLIT, P_SPLIT_D = (44, 44, 46), (214, 176, 116), (150, 108, 62)
SOOT = (14, 13, 12)
RIB, RIB_D = (150, 154, 148), (92, 96, 92)
BARE, BARE2 = (232, 234, 232), (170, 174, 176)
CRACK, CRACK_S = (232, 246, 246), (10, 22, 24)


def propeller():
    """Loose two-blade wooden airscrew lying flat: each blade has a
    straight leading edge and a curved trailing edge, the second blade being
    the first turned half a circle about the hub (so the left one shows its
    lit face and the right its shaded one). Laminations run along the
    blades, brass sheathing covers the tips, and a steel hub plate with six
    bolts sits in the middle."""
    f = Frame()
    cx, cy = 15.5, 15.5
    top = {1: 15, 2: 14, 3: 13, 4: 12, 5: 12, 6: 11, 7: 11, 8: 11, 9: 12, 10: 12, 11: 13, 12: 14,
           13: 14, 14: 14}                              # trailing edge of the left blade, by column
    for x, y0 in top.items():
        for y in range(y0, 18):
            c = WOOD[0] if y % 2 else WOOD[1]           # laminations
            c2 = WOOD[1] if y % 2 else WOOD[2]          # the same on the shaded blade
            if y == y0:
                c, c2 = WOOD[0], WOOD[3]
            if y == 17:
                c, c2 = WOOD[3], WOOD[1]
            if x <= 4:                                  # brass tip cap
                c = BRASS[0] if y == y0 else (BRASS[2] if y == 17 else BRASS[1])
                c2 = BRASS[2] if y == y0 else (BRASS[0] if y == 17 else BRASS[1])
            f.put(x, y, c)
            f.put(31 - x, 31 - y, c2)
    f.pts(WOOD[3], (5, 14), (5, 16), (26, 15), (26, 17))                   # the edge of the sheathing
    for y in range(11, 21):                             # hub plate
        for x in range(11, 21):
            d = math.hypot(x - cx, y - cy)
            if d < 3.4:
                c = B_LI if (x - cx) + (y - cy) < -1 else (B_FA if (x - cx) + (y - cy) < 3 else B_IN)
                if d < 1.2:
                    c = BLACK                           # shaft bore
                f.put(x, y, c)
    for deg in range(0, 360, 60):                       # bolts
        f.put(round(cx + 2.3 * math.cos(math.radians(deg))), round(cy + 2.3 * math.sin(math.radians(deg))),
              B_DK)
    f.pts(B_GL, (14, 13), (15, 13))
    return f.outline(WOOD[4])


def rotor_blades():
    """Three metal rotor blades strapped into a bundle, lying on a slant:
    lit leading edge, shaded trailing edge, a dark root cuff with its
    retaining-bolt hole at the near end and a yellow tip band at the far."""
    f = Frame()
    for k in range(3):
        x0, x1 = 1 + k, 27 + k
        for x in range(x0, x1 + 1):
            y = 19 - (x - 1) // 4 + (k - 1) * 4
            lit, face, shade = ALU[0], ALU[1], ALU[3]
            if x <= x0 + 3:
                lit, face, shade = ALU[2], ALU[3], ALU[4]   # root cuff
            elif x >= x1 - 1:
                lit, face, shade = BRASS[0], TIP_Y, BRASS[2]
            f.put(x, y - 1, lit)
            f.put(x, y, face)
            f.put(x, y + 1, shade)
        f.put(x0 + 1, 19 - x0 // 4 + (k - 1) * 4, BLACK)   # bolt hole
    f.outline(B_DK)
    for x in (9, 10, 21, 22):                               # two webbing straps
        for y in range(32):
            if (x, y) in f.px:
                f.put(x, y, CORD if x in (9, 21) else (112, 98, 72))
    return f


def dent(f, x, y, w=3):
    """A shallow dent lit from the upper left: shaded on its upper-left
    lip, bright on the lower right."""
    for i in range(w):
        f.put(x + i, y, (30, 34, 36), 105)
        f.put(x + i + 1, y + 2, (244, 246, 246), 125)
    f.put(x - 1, y + 1, (30, 34, 36), 105)
    f.put(x + w + 1, y + 1, (244, 246, 246), 125)


def bullet_hole(f, x, y, big=False):
    """A black hole with bare metal turned up on its lower-right rim."""
    f.put(x, y, BLACK)
    if big:
        f.pts(BLACK, (x + 1, y), (x, y + 1), (x + 1, y + 1))
        f.pts(BARE, (x + 2, y + 1), (x + 1, y + 2))
        f.pts(BARE2, (x + 2, y), (x, y + 2))
        f.put(x - 1, y, SOOT, 120)
        f.put(x, y - 1, SOOT, 120)
    else:
        f.put(x + 1, y, BARE)
        f.put(x, y + 1, BARE2)
        f.put(x - 1, y, SOOT, 110)


def airframe_worn():
    """Light damage over any aircraft section tile: paint scuffed through
    to primer and bare metal, three dents and three small bullet holes."""
    f = Frame()
    scuff, prime = (52, 56, 58), (214, 216, 212)
    for (x, y, n) in ((6, 7, 5), (19, 11, 4), (9, 22, 6), (22, 24, 3)):   # scuffs, down to the right
        for i in range(n):
            f.put(x + i, y + i // 2, scuff, 88)
            if i % 2 == 0:
                f.put(x + i, y + i // 2 + 1, prime, 120)
    f.pts(prime, (13, 9), (14, 9), (24, 17), (7, 16), (17, 26), a=110)     # chipped paint
    f.pts(scuff, (13, 10), (25, 17), (7, 17), (16, 26), a=80)
    dent(f, 12, 13)
    dent(f, 21, 19, 2)
    dent(f, 6, 26, 2)
    bullet_hole(f, 17, 16)
    bullet_hole(f, 20, 7)
    bullet_hole(f, 12, 19)
    return f


def gash(f, cx, cy, rx, ry, phase, ribs_vertical):
    """A torn opening: dark inside with the airframe ribs crossing it, the
    skin curled back bright along the lower-right edge, soot around it."""
    cells = set()
    for y in range(32):
        for x in range(32):
            d = ((x - cx) / rx) ** 2 + ((y - cy) / ry) ** 2
            d += 0.22 * math.sin(x * 1.9 + phase) + 0.2 * math.cos(y * 2.3 + phase * 2)
            if d < 1.0:
                cells.add((x, y))
            elif d < 1.9 and (x * 3 + y * 5) % 4 == 0:
                f.put(x, y, SOOT, 95)                       # dithered soot halo
    for (x, y) in cells:
        f.put(x, y, SOOT, 240)
    for (x, y) in cells:                                    # ribs and a stringer
        k = x if ribs_vertical else y
        j = y if ribs_vertical else x
        if (k + phase) % 4 == 0:
            f.put(x, y, RIB if (j % 3) else RIB_D, 245)
        elif j == (cy if ribs_vertical else cx) and (k + phase) % 4 == 2:
            f.put(x, y, RIB_D, 245)
    for (x, y) in cells:                                    # curled skin
        if (x + 1, y) not in cells and (x, y + 1) not in cells:
            f.put(x + 1, y + 1, BARE)
        elif (x + 1, y) not in cells and y % 2:
            f.put(x + 1, y, BARE2)
        elif (x, y + 1) not in cells and x % 2:
            f.put(x, y + 1, BARE2)
        if (x - 1, y) not in cells and (x, y - 1) not in cells:
            f.put(x - 1, y - 1, (30, 34, 36), 150)          # shadow under the lifted upper lip
    return cells


def airframe_torn():
    """Heavy damage over any aircraft section tile: two torn openings with
    ribs showing, four bullet holes and soot streaked aft of them."""
    f = Frame()
    for (x, y, n) in ((13, 15, 6), (22, 26, 4), (5, 20, 4)):  # soot streaks, under everything
        for i in range(n):
            f.put(x + (i % 2), y + i, SOOT, 120 - i * 16)
            f.put(x + 1 + (i % 2), y + i, SOOT, 70 - i * 9)
    gash(f, 11, 10, 5.2, 3.6, 1, True)
    gash(f, 21, 21, 3.8, 4.2, 2, False)
    bullet_hole(f, 23, 8, True)
    bullet_hole(f, 6, 22, True)
    bullet_hole(f, 14, 20)
    bullet_hole(f, 26, 14)
    bullet_hole(f, 11, 27)
    f.pts(BARE2, (17, 13), (18, 14), (15, 6), a=200)        # torn strips
    f.pts((30, 34, 36), (18, 13), (19, 14), a=170)
    return f


def canopy_cracked():
    """Crack star for cockpit glass, struck at the centre of the tile:
    kinked pale cracks, each with a dark edge below it so the star shows on
    blue perspex and on light skin alike, and two broken rings between."""
    f = Frame()
    cx, cy = 15.5, 15.5
    rays = ((8, 11.0, 0.5), (52, 7.0, -0.6), (97, 10.0, 0.4), (141, 12.0, -0.4), (188, 8.0, 0.5),
            (236, 11.0, -0.5), (281, 7.5, 0.6), (327, 10.5, -0.3))
    pale = {}
    for deg, length, kink in rays:
        a = math.radians(deg)
        for i in range(2, int(length) + 1):
            r = float(i)
            bend = kink * (r - length * 0.45) if r > length * 0.45 else 0.0   # each crack kinks once
            x = int(round(cx + r * math.cos(a) - bend * math.sin(a)))
            y = int(round(cy + r * math.sin(a) + bend * math.cos(a)))
            pale[(x, y)] = 225 if r < length * 0.7 else 150
    for (deg0, deg1, r) in ((8, 52, 5.0), (141, 188, 6.0), (236, 281, 5.0)):
        for deg in range(deg0 + 6, deg1 - 5, 8):                            # ring cracks, chords
            x = int(round(cx + r * math.cos(math.radians(deg))))
            y = int(round(cy + r * math.sin(math.radians(deg))))
            pale.setdefault((x, y), 130)
    for (x, y), a in pale.items():
        if (x, y + 1) not in pale:
            f.put(x, y + 1, CRACK_S, a // 2)
    for (x, y), a in pale.items():
        f.put(x, y, CRACK, a)
    f.rect(15, 15, 16, 16, CRACK_S)                                          # the strike
    f.pts((255, 255, 255), (14, 15), (17, 16), (15, 14), (16, 17))
    return f


# the stopped propellers of lightplane.dmi, north-facing: (blade row, first
# and last blade column, the two hub columns); the hub nub is one row aft
NOSE_PROP = (4, 1, 30, (15, 16))
TWIN_PROP = (20, 0, 25, (12, 13))       # twin_prop_left; the right one is its mirror


def turn(north, facing):
    """A north-facing frame turned to a BYOND direction, as create_twin_plane.turned does."""
    f = Frame()
    for (x, y), c in north.px.items():
        if facing == 'S':
            q = (31 - x, 31 - y)
        elif facing == 'E':
            q = (31 - y, x)
        elif facing == 'W':
            q = (y, 31 - x)
        else:
            q = (x, y)
        f.px[q] = c
    return f


def broken_prop(geometry, mirrored=False):
    """The stopped propeller with both blades broken, north-facing: the
    left blade snapped off a hand from the hub, the right one broken at
    two thirds with its tip gone, raw splintered wood at both breaks."""
    row, x0, x1, (h0, h1) = geometry
    f = Frame()
    f.rect(h0 - 2, row, h1 + 2, row + 1, P_BLADE)        # hub and blade roots
    f.hline(h0, h1, row + 2, P_BLADE)                    # the nub toward the engine
    # left stub: the two rows break at different lengths
    f.hline(h0 - 5, h0 - 3, row, P_BLADE)
    f.hline(h0 - 7, h0 - 3, row + 1, P_BLADE)
    f.put(h0 - 6, row, P_SPLIT)
    f.put(h0 - 8, row + 1, P_SPLIT)
    f.put(h0 - 7, row, P_SPLIT_D)
    f.put(h0 - 9, row + 1, P_SPLIT_D, 200)
    # right blade: sound to two thirds, then a long splintered break
    b = h1 + round((x1 - h1) * 0.62)
    f.hline(h1 + 3, b, row, P_BLADE)
    f.hline(h1 + 3, b - 3, row + 1, P_BLADE)
    f.put(b + 1, row, P_SPLIT)
    f.put(b + 2, row, P_SPLIT_D, 200)
    f.put(b - 2, row + 1, P_SPLIT)
    f.put(b - 1, row + 1, P_SPLIT_D)
    f.put(h1 + 5, row + 1, P_SPLIT_D)                    # a crack along the grain
    f.put(h1 + 6, row, P_SPLIT_D)
    if mirrored:
        m = Frame()
        m.px = {(31 - x, y): c for (x, y), c in f.px.items()}
        f = m
    return f


def prop_state(geometry, mirrored=False):
    north = broken_prop(geometry, mirrored)
    return ([turn(north, k) for k in LAMP_DIRS], 4)


WARM, WARM_HOT, WARM_EDGE, GLOW = (255, 246, 208), (255, 255, 244), (240, 214, 150), (255, 236, 160)
# ------------------------------------------------------------ airship deck

DECK_DK, DECK_LT = (30, 34, 36), (244, 246, 246)     # the shade and glint of dent()


def deck_crack(f, points, a=175, lip=95):
    """A hairline crack through the points given: dark, with a pale lip
    under it so it reads on dark steel as well as on pale aluminium."""
    for (x0, y0), (x1, y1) in zip(points, points[1:]):
        n = max(abs(x1 - x0), abs(y1 - y0), 1)
        for i in range(n + 1):
            x, y = round(x0 + (x1 - x0) * i / n), round(y0 + (y1 - y0) * i / n)
            if (x, y + 1) not in f.px:
                f.put(x, y + 1, DECK_LT, lip)
            f.put(x, y, DECK_DK, a)


def air_deck_worn():
    """Wear over any airship deck tile (wood_ship planks, riveted aluminium
    or steel plates): boot scuffs, two dents, a hairline crack, chips, and a
    sliver torn out along a plank edge with its splinters standing up. Only
    dark shade, pale glints and neutral greys, so it reads on all three."""
    f = Frame()
    for (x, y, n) in ((3, 4, 8), (19, 3, 7), (6, 24, 9), (21, 26, 6), (16, 11, 5)):   # scuffs, down to the right
        for i in range(n):
            f.put(x + i, y + i // 2, DECK_DK, 96 if 0 < i < n - 1 else 56)
            f.put(x + i, y + i // 2 + 1, DECK_LT, 46 if 0 < i < n - 1 else 24)
    f.pts(DECK_DK, (11, 4), (27, 9), (3, 13), (13, 28), (28, 20), (18, 7), a=120)     # chips
    f.pts(DECK_LT, (12, 5), (28, 10), (4, 14), (14, 29), (29, 21), a=90)
    dent(f, 23, 12, 2)
    dent(f, 3, 18, 2)
    deck_crack(f, ((4, 9), (7, 10), (9, 12), (12, 12), (14, 14)))
    deck_crack(f, ((11, 12), (11, 15)), a=140, lip=0)
    # the torn sliver: a dark wedge, deepest at the left, pale splinters at its ends
    f.hline(15, 24, 20, R[0], 235)
    f.hline(16, 22, 21, R[0], 235)
    f.hline(17, 20, 22, R[1], 215)
    f.hline(15, 23, 19, DECK_DK, 150)
    f.pts(R[2], (18, 21), (19, 21), (21, 20), a=235)
    f.pts(LEAD[0], (14, 19), (25, 21), (23, 22), (16, 22))                           # splinter tips
    f.pts(LEAD[1], (14, 20), (25, 20), (24, 22), (22, 23), (21, 23))
    f.pts(DECK_LT, (17, 23), (18, 23), (19, 23), (20, 23), (26, 22), a=110)          # lit lower lip
    deck_crack(f, ((25, 20), (27, 19), (29, 19)), a=150)
    deck_crack(f, ((14, 20), (12, 21), (10, 21)), a=150)
    return f


def gunner_hatch_mask():
    """Not drawn art: an alpha mask (MASK_INVERSE) that hides a roof gunner
    from the waist down, rows 20-31 from the top fully opaque."""
    f = Frame()
    for y in range(20, 32):
        for x in range(32):
            f.put(x, y, (255, 255, 255))
    return f


def air_deck_holed():
    """A ragged hole through any airship deck tile. The gap is the blue-black
    haze of a long drop (the wheel_t_dark rubber ramp), darkest under the
    upper-left lip; the broken edge is shaded on the upper left and stands
    up pale on the lower right, four long splinters reach into the gap,
    cracks run out from it and a broken strip hangs over the lower right."""
    f = Frame()
    cells = set()
    for y in range(32):
        for x in range(32):
            d = ((x - 15.5) / 9.0) ** 2 + ((y - 15.5) / 7.2) ** 2
            d += 0.16 * math.sin(x * 1.3 + 0.6) + 0.18 * math.cos(y * 1.5 + 1.3) + 0.08 * math.sin((x + y) * 0.9)
            if d < 1.0:
                cells.add((x, y))
    cells -= {(8, 13), (8, 12), (23, 20), (22, 21), (23, 21), (15, 9), (16, 9), (16, 10)}   # teeth left standing
    cells |= {(6, 17), (5, 17), (25, 12), (26, 12), (13, 23), (13, 24), (20, 8), (20, 7)}  # torn-out notches

    def depth(x, y):
        """How many cells of gap lie up and to the left of this one."""
        n = 0
        while (x - n - 1, y - n - 1) in cells and (x - n - 1, y) in cells and (x, y - n - 1) in cells:
            n += 1
        return n

    for (x, y) in sorted(cells):
        n = depth(x, y)
        f.put(x, y, R[0] if n < 1 else R[1] if n < 3 else R[2] if n < 5 else R[3])
    f.pts(R[4], (18, 17), (19, 18), (17, 19), (20, 16), (21, 17), (19, 20))            # haze far below
    for (x, y) in sorted(cells):                                                      # the broken edge
        right, below = (x + 1, y) not in cells, (x, y + 1) not in cells
        left, above = (x - 1, y) not in cells, (x, y - 1) not in cells
        if right and below:
            f.put(x + 1, y + 1, BARE)                                                 # lifted, lit corner
        if right and (x + 1, y) not in f.px:
            f.put(x + 1, y, LEAD[0])
        if below and (x, y + 1) not in f.px:
            f.put(x, y + 1, LEAD[0] if x % 4 else BARE)
        if left and (x - 1, y) not in f.px:
            f.put(x - 1, y, DECK_DK, 205)                                             # shaded upper-left lip
        if above and (x, y - 1) not in f.px:
            f.put(x, y - 1, DECK_DK, 205)
    # long splinters and bent tongues reaching into the gap, lit along the top
    for pts in (((7, 13), (9, 13), (11, 14), (12, 14)), ((16, 9), (16, 11), (17, 13)),
                ((24, 21), (22, 20), (20, 19), (19, 19)), ((12, 22), (13, 20), (13, 19))):
        for i, (x0, y0) in enumerate(pts[:-1]):
            f.line(x0, y0, pts[i + 1][0], pts[i + 1][1], LEAD[1])
        f.put(pts[-1][0], pts[-1][1], LEAD[0])
        f.put(pts[-2][0], pts[-2][1], LEAD[0])
    # a broken strip hanging over the lower right, its shadow on the deck
    f.line(25, 18, 29, 20, LEAD[0])
    f.line(25, 19, 28, 20, LEAD[1])
    f.put(29, 20, BARE)
    f.line(26, 20, 30, 21, DECK_DK, 150)
    # cracks running out from the hole
    deck_crack(f, ((5, 11), (3, 9), (2, 7), (0, 6)))
    deck_crack(f, ((22, 6), (24, 4), (24, 2), (26, 1)))
    deck_crack(f, ((10, 25), (8, 27), (8, 29), (6, 30)))
    deck_crack(f, ((21, 25), (22, 27), (24, 28)), a=150)
    deck_crack(f, ((3, 20), (1, 21), (0, 23)), a=150)
    f.pts(DECK_DK, (29, 8), (3, 27), (27, 27), (12, 3), a=120)                         # chips
    f.pts(DECK_LT, (30, 9), (4, 28), (28, 28), (13, 4), a=80)
    return f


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
        'propeller': ([propeller()], 1),
        'rotor_blades': ([rotor_blades()], 1),
        'airframe_worn': ([airframe_worn()], 1),
        'airframe_torn': ([airframe_torn()], 1),
        'canopy_cracked': ([canopy_cracked()], 1),
        'prop_broken': prop_state(NOSE_PROP),
        'twin_prop_left_broken': prop_state(TWIN_PROP),
        'twin_prop_right_broken': prop_state(TWIN_PROP, True),
        'gun_mount': ([gun_mount()], 1),
        'gun_mount_rear': ([gun_mount_rear()], 1),
        'sunroof_ring_north': ([sunroof_ring('N')], 1),
        'sunroof_ring_south': ([sunroof_ring('S')], 1),
        'sunroof_ring_east': ([sunroof_ring('E')], 1),
        'sunroof_ring_west': ([sunroof_ring('W')], 1),
        'gun_mount_rear_north': ([gun_mount_rear_fitted('N')], 1),
        'gun_mount_rear_south': ([gun_mount_rear_fitted('S')], 1),
        'gun_mount_rear_east': ([gun_mount_rear_fitted('E')], 1),
        'gun_mount_rear_west': ([gun_mount_rear_fitted('W')], 1),
        'mounted_heavy': mounted_state('heavy'),
        'mounted_water': mounted_state('water'),
        'mounted_medium': mounted_state('medium'),
        'mounted_autocannon': mounted_state('autocannon'),
        'mounted_gatling': mounted_state('gatling'),
        'air_deck_worn': ([air_deck_worn()], 1),
        'air_deck_holed': ([air_deck_holed()], 1),
        'gunner_hatch_mask': ([gunner_hatch_mask()], 1),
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


def sheet_state(path, name, size=32):
    """The cells of one state of any DMI (dirs x frames), or None."""
    path = Path(path)
    if not path.is_file():
        return None
    with Image.open(path) as im:
        text = im.info.get('Description', '')
        im = im.convert('RGBA')
    cols, index = im.width // size, 0
    for n, d, fr in re.findall(r'state = "([^"]*)"\n\tdirs = (\d+)\n\tframes = (\d+)', text):
        count = int(d) * int(fr)
        if n == name:
            return [im.crop(((index + k) % cols * size, (index + k) // cols * size,
                             (index + k) % cols * size + size, (index + k) // cols * size + size))
                    for k in range(count)]
        index += count
    return None


PLANE_STATES = ('propeller', 'rotor_blades', 'airframe_worn', 'airframe_torn', 'canopy_cracked',
                'prop_broken', 'twin_prop_left_broken', 'twin_prop_right_broken')
AIRFRAME_UNDER = (('lightplane.dmi', 'fuselage_center'), ('lightplane.dmi', 'wing_left'),
                  ('huey_airframe.dmi', 'huey_2_3'), ('huey_airframe.dmi', 'huey_1_3'),
                  ('r4_airframe.dmi', 'r4_2_3'))
CANOPY_UNDER = (('lightplane.dmi', 'cockpit'), ('huey_airframe.dmi', 'huey_2_1'), ('r4_airframe.dmi', 'r4_2_1'))
PROP_UNDER = (('prop', 'nose_center'), ('twin_prop_left', 'twin_engine_left'),
              ('twin_prop_right', 'twin_engine_right'))


def write_planes_preview(path, st, repo, scale=4):
    """Review sheet of the aircraft states: each alone, the overlays on the
    sections they are meant for, every broken propeller beside the normal
    one on its engine tile, and rotor_broken beside rotor (2x)."""
    vehicles = Path(repo) / 'icons/obj/vehicles'
    cell, pad, label = 32 * scale, 8, 14
    rows = [[]]
    for name in PLANE_STATES:
        group, dirs = st[name]
        if dirs > 1 and rows[-1]:
            rows.append([])
        for k in range(dirs):
            rows[-1].append((name + (' ' + DIRNAMES[k] if dirs > 1 else ''), group[k].image()))
    for names, unders in ((('airframe_worn', 'airframe_torn'), AIRFRAME_UNDER), (('canopy_cracked',), CANOPY_UNDER)):
        rows.append([])
        for sheet_name, base in unders:
            frames = sheet_state(vehicles / sheet_name, base)
            if not frames:
                continue
            rows[-1].append((base, frames[1].copy()))
            for name in names:
                under = frames[1].copy()                       # the north-facing tile
                under.alpha_composite(st[name][0][0].image())
                rows[-1].append((name.replace('airframe_', '') + ' on ' + base, under))
    for normal, tile in PROP_UNDER:
        rows.append([])
        base = sheet_state(vehicles / 'lightplane.dmi', tile)
        prop = sheet_state(vehicles / 'lightplane.dmi', normal)
        if not base or not prop:
            continue
        for k in range(4):
            for text, over in ((normal + ' ' + DIRNAMES[k], prop[k]), ('broken ' + DIRNAMES[k],
                                                                      st[normal + '_broken'][0][k].image())):
                under = base[k].copy()
                under.alpha_composite(over)
                rows[-1].append((text, under))
    rotors = []
    for sheet_name, size in (('huey_rotor.dmi', 224), ('r4_rotor.dmi', 160)):
        for name in ('rotor', 'rotor_broken'):
            frames = sheet_state(vehicles / sheet_name, name, size)
            if frames:
                rotors.append(('%s %s (2x)' % (sheet_name, name), frames[0]))
    bw, bh = cell + pad * 2, cell + pad * 2 + label
    width = max(max(len(r) for r in rows) * bw, sum(im.width * 2 + pad * 2 for _, im in rotors))
    height = bh * len(rows) + (max(im.height for _, im in rotors) * 2 + pad * 2 + label if rotors else 0)
    sheet = Image.new('RGBA', (width, height), BG + (255,))
    draw = ImageDraw.Draw(sheet)
    for j, row in enumerate(rows):
        for i, (text, im) in enumerate(row):
            x, y = i * bw, j * bh
            draw.rectangle((x + pad - 1, y + label + pad - 1, x + pad + cell, y + label + pad + cell),
                           outline=BG2)
            draw.text((x + pad, y + 3), text[:23], fill=INK)
            sheet.alpha_composite(im.resize((cell, cell), Image.NEAREST), (x + pad, y + label + pad))
    x, y = 0, bh * len(rows)
    for text, im in rotors:
        draw.text((x + pad, y + 3), text, fill=INK)
        sheet.alpha_composite(im.resize((im.width * 2, im.height * 2), Image.NEAREST), (x + pad, y + label + pad))
        x += im.width * 2 + pad * 2
    sheet.convert('RGB').save(path, format='PNG')


def main():
    ap = argparse.ArgumentParser(description=__doc__.split('\n\n')[0])
    ap.add_argument('--out', required=True, help='directory for vehicle_maintenance.dmi and preview.png')
    ap.add_argument('--repo', default=None, help='Civ13 checkout, to show overlays on existing sprites')
    ap.add_argument('--planes-preview', default=None, metavar='PNG',
                    help='with --repo: review sheet of the aircraft states on the aircraft sprites')
    args = ap.parse_args()
    out = Path(args.out)
    out.mkdir(parents=True, exist_ok=True)
    st = states()
    write_dmi(out / 'vehicle_maintenance.dmi', st)
    write_preview(out / 'preview.png', st, args.repo)
    if args.planes_preview and args.repo:
        write_planes_preview(args.planes_preview, st, args.repo)
    print('wrote %s (%d states) and preview.png' % (out / 'vehicle_maintenance.dmi', len(st)))


if __name__ == '__main__':
    main()
