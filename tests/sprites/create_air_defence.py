"""Hand-placed 32px Cold War air-defence sprites for icons/obj/air_defence.dmi:
a surface-to-air missile, a shoulder-fired launcher (loaded and empty), an
emplaced twin-rail missile launcher on a squat turntable (two, one and no
missiles, in the four facings of the other stationary weapons: side elevation
east and west, from the nose south, from behind the tail north), an aircraft
rocket pod, a countermeasure flare dispenser and an ejection seat.

Every pixel is placed by this script from a fixed palette (Pillow only); no
external or generated artwork. The frame helper, palette and DMI writer follow
tests/sprites/create_aa_gun.py so the set sits beside the 40mm gun.

Run with Pillow to reproduce icons/obj/air_defence.dmi. `--preview <png>`
also writes a labelled review sheet (6x, every state and direction, with a 1x
strip underneath). Released under Civ13 AGPL-3.0.
"""
import math
import sys
from pathlib import Path
from PIL import Image, ImageDraw, PngImagePlugin

ROOT = Path(__file__).resolve().parents[2]

OUT = (16, 18, 20)
# olive drab, light to dark
OD = [(132, 142, 108), (104, 114, 84), (80, 89, 66), (58, 65, 49), (40, 45, 35)]
# dark steel, light to dark
G = [(122, 126, 128), (92, 96, 99), (66, 69, 72), (44, 46, 49), (28, 29, 32)]
# bare light alloy (seeker noses, pod faces), light to dark
AL = [(214, 218, 220), (176, 181, 185), (136, 141, 146), (98, 103, 108)]
# warning yellow, cartridge red, seat webbing
YEL, YEL2 = (232, 196, 52), (176, 140, 30)
RED, RED2 = (188, 58, 44), (122, 36, 30)
WEB = [(168, 150, 112), (126, 110, 80)]
# seat cushion
CUSH = [(92, 98, 82), (70, 76, 64), (50, 55, 47)]
FLOOR = (120, 124, 112)


class Frame:
    def __init__(self):
        self.px = {}

    def put(self, x, y, c, a=255):
        if 0 <= x < 32 and 0 <= y < 32:
            self.px[(x, y)] = (c[0], c[1], c[2], a)

    def pts(self, c, *points):
        for x, y in points:
            self.put(x, y, c)

    def h(self, y, x0, x1, c):
        for x in range(x0, x1 + 1):
            self.put(x, y, c)

    def v(self, x, y0, y1, c):
        for y in range(y0, y1 + 1):
            self.put(x, y, c)

    def box(self, x0, y0, x1, y1, c):
        for y in range(y0, y1 + 1):
            self.h(y, x0, x1, c)

    def shaded(self, x0, y0, x1, y1, ramp):
        """A box lit from the upper left: ramp is (light, mid, dark)."""
        self.box(x0, y0, x1, y1, ramp[1])
        self.h(y0, x0, x1, ramp[0]); self.v(x0, y0, y1, ramp[0])
        self.h(y1, x0 + 1, x1, ramp[2]); self.v(x1, y0 + 1, y1, ramp[2])

    def along(self, px, py, deg, fn):
        """Paint fn(u, v) over the frame: u runs along a line climbing to
        the right at deg degrees from (px, py), v across it towards the lit
        upper side."""
        ca, sa = math.cos(math.radians(deg)), math.sin(math.radians(deg))
        for y in range(32):
            for x in range(32):
                dx, dy = x + 0.5 - px, y + 0.5 - py
                c = fn(dx * ca - dy * sa, -dx * sa - dy * ca)
                if c:
                    self.put(x, y, c)

    def outline(self, c=OUT):
        """Ring every drawn shape with the dark outline colour."""
        edge = set()
        for (x, y) in self.px:
            for n in ((x - 1, y), (x + 1, y), (x, y - 1), (x, y + 1)):
                if n not in self.px:
                    edge.add(n)
        for x, y in edge:
            self.put(x, y, c)
        return self

    def mirrored(self):
        m = Frame()
        for (x, y), c in self.px.items():
            m.px[(31 - x, y)] = c
        return m

    def image(self):
        im = Image.new('RGBA', (32, 32), (0, 0, 0, 0))
        for (x, y), c in self.px.items():
            im.putpixel((x, y), c)
        return im


# ------------------------------------------------------------ the missile

def missile_col(u, v, length, r, far=False, fin=3.4):
    """Side elevation of the missile with its tail at u = 0: olive tube,
    cruciform tail fins, small steering fins behind the grey seeker nose."""
    od = OD[1:] if far else OD
    nose = length - 3.6
    if u < 0 or u > length:
        return None
    if u > nose:                                           # seeker dome
        if abs(v) <= r * math.sqrt(max(0.0, 1 - ((u - nose) / 3.6) ** 2)) + 0.15:
            return AL[0] if v > r * 0.3 else AL[1] if v > -r * 0.4 else AL[3]
        return None
    if abs(v) <= r:
        if nose - 1.2 < u:                                 # seeker collar
            return G[1] if v > 0 else G[3]
        if nose - 4.2 < u <= nose - 3.0:                   # marking band
            return YEL if v > 0 else YEL2
        if u < 1.0:                                        # motor nozzle ring
            return G[2] if v > 0 else G[4]
        return od[0] if v > r * 0.35 else od[1] if v > -r * 0.3 else od[3]
    if 0.3 <= u <= 5.2 and abs(v) <= r + fin - max(0.0, u - 2.0) * fin * 0.31:   # tail fins
        return od[1] if v > 0 else od[3]
    if nose - 7.6 <= u <= nose - 5.2 and abs(v) <= r + fin * 0.6 - (u - (nose - 7.6)) * fin * 0.24:   # steering fins
        return od[1] if v > 0 else od[3]
    return None


def sam_missile():
    f = Frame()
    f.along(16.0, 16.0, 45, lambda u, v: missile_col(u + 15.5, v, 31.0, 1.75))
    # the fin standing towards the viewer, as a lit ridge on the tube
    f.along(16.0, 16.0, 45, lambda u, v: OD[0] if -14.9 <= u <= -11.2 and abs(v) < 0.5 else None)
    return f.outline()


# ----------------------------------------------------------- the launcher

def sam_launcher(loaded):
    """Shoulder launcher lying muzzle right: tube, sight unit on top, the
    gripstock under it and the battery coolant unit under the muzzle."""
    f = Frame()
    # launch tube
    f.box(2, 12, 28, 16, OD[2])
    f.h(12, 2, 28, OD[0]); f.h(13, 2, 28, OD[1]); f.h(15, 2, 28, OD[3]); f.h(16, 2, 28, OD[4])
    # rear blast cap and the two tube bands
    f.box(1, 11, 3, 17, G[2]); f.v(1, 11, 17, G[1]); f.h(11, 1, 3, G[0]); f.h(17, 1, 3, G[4]); f.v(3, 12, 16, G[3])
    for x in (9, 21):
        f.v(x, 12, 16, OD[3]); f.pts(OD[1], (x, 12)); f.pts(OD[4], (x, 16))
    # muzzle ring
    f.box(27, 11, 29, 17, OD[1]); f.h(11, 27, 29, OD[0]); f.h(17, 27, 29, OD[4]); f.v(27, 12, 16, OD[3])
    if loaded:
        # seeker dome standing out of the muzzle
        f.v(30, 12, 16, AL[1]); f.pts(AL[0], (30, 12), (30, 13)); f.pts(AL[3], (30, 16))
        f.v(31, 13, 15, AL[2]); f.pts(AL[0], (31, 13)); f.pts(AL[3], (31, 15))
        f.v(29, 12, 16, G[1]); f.pts(G[0], (29, 12)); f.pts(G[3], (29, 16))
    else:
        # open mouth: the lit lip and the dark of the bore
        f.v(29, 12, 16, G[4]); f.v(28, 13, 15, G[4]); f.pts(OD[0], (29, 11), (28, 11)); f.pts(OD[1], (29, 17))
        f.pts(G[3], (28, 12), (28, 16))
    # sight unit: folded open frame sight and its base
    f.box(13, 10, 19, 11, G[2]); f.h(10, 13, 19, G[0]); f.pts(G[3], (19, 11), (18, 11))
    f.v(14, 7, 9, G[1]); f.v(18, 6, 9, G[1]); f.pts(G[0], (14, 7), (18, 6)); f.h(6, 15, 17, G[2])
    f.pts(G[3], (15, 9), (17, 9))
    # gripstock: electronics box, trigger guard and pistol grip
    f.shaded(11, 17, 19, 20, (G[1], G[2], G[4]))
    f.pts(G[0], (12, 18), (13, 18)); f.pts(RED, (17, 18))
    f.box(13, 21, 15, 25, G[3]); f.v(13, 21, 25, G[2]); f.pts(G[4], (15, 24), (15, 25), (14, 25)); f.pts(G[1], (13, 21))
    f.pts(G[3], (17, 21), (18, 22), (17, 23), (16, 23))
    # battery coolant unit: cylinder with its gas bottle ball, plugged in ahead of the grip
    f.box(22, 17, 24, 21, G[2]); f.v(22, 17, 21, G[0]); f.v(24, 17, 21, G[3]); f.h(19, 22, 24, G[4])
    f.box(21, 22, 25, 25, AL[2]); f.h(22, 22, 24, AL[1]); f.pts(AL[0], (22, 23), (22, 22)); f.pts(AL[3], (25, 24), (24, 25), (25, 23), (23, 25))
    f.px.pop((21, 22), None); f.px.pop((25, 22), None); f.px.pop((21, 25), None); f.px.pop((25, 25), None)
    # sling swivels
    f.pts(G[1], (6, 17), (25, 17))
    return f.outline()


# --------------------------------------------------------- the missile site

ELEV = 32


def turntable_side(f):
    """Squat drum turntable on its ground ring, the yoke above it."""
    f.h(30, 4, 26, G[3]); f.h(29, 5, 25, G[1]); f.pts(G[0], (5, 29), (6, 29), (7, 29)); f.pts(G[4], (4, 30), (26, 30))
    f.box(7, 25, 23, 28, OD[2]); f.h(25, 7, 23, OD[0]); f.v(7, 25, 28, OD[0]); f.v(8, 26, 28, OD[1])
    f.v(22, 26, 28, OD[3]); f.v(23, 25, 28, OD[4]); f.h(28, 9, 22, OD[3])
    for x in (11, 15, 19):
        f.pts(OD[4], (x, 27)); f.pts(OD[0], (x, 26))
    f.h(24, 9, 21, G[1]); f.pts(G[0], (9, 24), (10, 24)); f.pts(G[3], (20, 24), (21, 24))
    # yoke carrying the elevation trunnion
    f.box(11, 19, 17, 23, OD[2]); f.v(11, 19, 23, OD[0]); f.v(12, 19, 23, OD[1]); f.v(17, 19, 23, OD[4]); f.v(16, 20, 23, OD[3])
    f.pts(OD[1], (13, 18), (14, 18), (15, 18)); f.pts(OD[0], (12, 18))


def site_side(count):
    """Facing EAST: both rails climbing to the right, the far rail drawn a
    little above the near one."""
    f = Frame()
    turntable_side(f)
    px, py = 14.5, 19.5

    def rail(u, v, off, far):
        g = G[1:] if far else G
        if -9.0 <= u <= 13.0 and off - 2.0 <= v <= off:
            return g[0] if v > off - 1.0 else g[2]
        if (abs(u + 8.0) <= 0.8 or abs(u - 12.0) <= 0.8) and off <= v <= off + 1.0:   # launch shoes
            return g[0]
        return None

    # far rail and missile first, then the near pair over them
    f.along(px, py, ELEV, lambda u, v: rail(u, v, 5.0, True))
    if count >= 2:
        f.along(px, py, ELEV, lambda u, v: missile_col(u + 9.5, v - 6.7, 25.0, 1.5, True, 2.0))
    f.along(px, py, ELEV, lambda u, v: rail(u, v, 0.4, False))
    if count >= 1:
        f.along(px, py, ELEV, lambda u, v: missile_col(u + 9.5, v - 2.1, 25.0, 1.5, False, 2.0))
    # cross-beam end joining the rails, trunnion pin, elevating ram
    f.along(px, py, ELEV, lambda u, v: (OD[1] if u < 0 else OD[3]) if abs(u) <= 1.6 and -2.4 <= v <= -0.9 else None)
    f.pts(G[0], (14, 20)); f.pts(G[3], (15, 21), (15, 20), (14, 21))
    f.pts(AL[1], (18, 22), (19, 21), (20, 20)); f.pts(AL[3], (19, 22), (20, 21), (21, 20)); f.pts(G[2], (17, 23), (18, 23))
    # blast deflector behind the rails
    f.pts(G[2], (4, 23), (4, 24), (5, 22), (5, 23)); f.pts(G[1], (3, 23), (4, 22)); f.pts(G[3], (5, 24), (6, 24))
    return f.outline()


def turntable_end(f):
    f.h(30, 4, 27, G[3]); f.h(29, 5, 26, G[1]); f.pts(G[0], (5, 29), (6, 29), (7, 29)); f.pts(G[4], (4, 30), (27, 30))
    f.box(7, 25, 24, 28, OD[2]); f.h(25, 7, 24, OD[0]); f.v(7, 25, 28, OD[0]); f.v(8, 26, 28, OD[1])
    f.v(23, 26, 28, OD[3]); f.v(24, 25, 28, OD[4]); f.h(28, 9, 23, OD[3])
    for x in (11, 15, 16, 20):
        f.pts(OD[4], (x, 27)); f.pts(OD[0], (x, 26))
    f.h(24, 10, 21, G[1]); f.pts(G[0], (10, 24), (11, 24)); f.pts(G[3], (20, 24), (21, 24))
    # yoke cheeks and the cross-beam the two rails hang from
    f.box(13, 20, 18, 23, OD[2]); f.v(13, 20, 23, OD[0]); f.v(18, 20, 23, OD[4]); f.v(17, 20, 23, OD[3])
    f.box(6, 17, 25, 19, OD[2]); f.h(17, 6, 25, OD[0]); f.h(19, 6, 25, OD[4]); f.v(6, 17, 19, OD[0]); f.v(25, 17, 19, OD[4])
    f.pts(G[0], (15, 18)); f.pts(G[3], (16, 18))


RAIL_X = (7, 20)        # left edge of each 5px rail position


def site_south(count):
    """Noses towards the viewer and up: the seeker domes are looked into."""
    f = Frame()
    turntable_end(f)
    for i, x0 in enumerate(RAIL_X):
        # rail, foreshortened, climbing away behind the cross-beam
        f.v(x0 + 1, 7, 16, G[1]); f.v(x0 + 2, 7, 16, G[2]); f.v(x0 + 3, 7, 16, G[3])
        f.pts(G[0], (x0 + 1, 7), (x0 + 2, 7)); f.pts(G[4], (x0 + 2, 9), (x0 + 2, 12), (x0 + 2, 15))
        # the right-hand rail (the layer's far side) fires first
        if count >= 2 or (count == 1 and i == 0):
            cx = x0 + 2.5
            # tail fins showing either side of the tube, low down
            f.pts(OD[1], (x0 - 1, 15), (x0 - 1, 14), (x0, 14), (x0, 13)); f.pts(OD[3], (x0 + 5, 13), (x0 + 5, 14), (x0 + 6, 14), (x0 + 6, 15))
            # tube foreshortened towards us
            f.box(x0 + 1, 8, x0 + 4, 15, OD[2]); f.v(x0 + 1, 8, 15, OD[0]); f.v(x0 + 2, 8, 15, OD[1]); f.v(x0 + 4, 8, 15, OD[4])
            f.h(15, x0 + 1, x0 + 4, G[3])
            # steering fins, then the dome nearest the eye
            f.pts(OD[1], (x0 - 1, 6), (x0, 6)); f.pts(OD[3], (x0 + 5, 6), (x0 + 6, 6))
            for x in range(x0 - 1, x0 + 6):
                for y in range(1, 9):
                    d = math.hypot(x + 0.5 - cx, y + 0.5 - 4.5)
                    if d <= 2.9:
                        lit = math.hypot(x + 0.5 - (cx - 1.2), y + 0.5 - 3.2)
                        f.put(x, y, AL[0] if lit < 1.3 else AL[1] if lit < 2.6 else AL[2] if lit < 3.8 else AL[3])
            f.pts(G[3], (x0 + 2, 4), (x0 + 3, 5)); f.pts(G[4], (x0 + 3, 4), (x0 + 2, 5))   # seeker window
    return f.outline()


def site_north(count):
    """From behind: motor nozzles and tail fins, the tubes climbing away."""
    f = Frame()
    # rails and missiles first, the mount drawn over their feet
    for i, x0 in enumerate(RAIL_X):
        f.v(x0 + 1, 4, 16, G[1]); f.v(x0 + 2, 4, 16, G[2]); f.v(x0 + 3, 4, 16, G[3])
        f.pts(G[0], (x0 + 1, 4), (x0 + 2, 4)); f.pts(G[4], (x0 + 2, 7), (x0 + 2, 10), (x0 + 2, 13))
        if count >= 2 or (count == 1 and i == 1):
            # tube thinning with distance to the dome at the top
            f.box(x0 + 1, 3, x0 + 4, 12, OD[2]); f.v(x0 + 1, 3, 12, OD[0]); f.v(x0 + 2, 3, 12, OD[1]); f.v(x0 + 4, 3, 12, OD[4])
            f.h(4, x0 + 1, x0 + 4, YEL2); f.pts(YEL, (x0 + 1, 4))
            f.pts(G[1], (x0 + 1, 2), (x0 + 2, 2)); f.pts(G[3], (x0 + 3, 2), (x0 + 4, 2))
            f.pts(AL[0], (x0 + 2, 1)); f.pts(AL[2], (x0 + 3, 1))
            f.pts(OD[1], (x0, 6)); f.pts(OD[3], (x0 + 5, 6))
            # cruciform tail fins about the nozzle, nearest the eye
            for d in range(1, 4):
                f.pts(OD[0], (x0 + 2 - d, 13 - d)); f.pts(OD[1], (x0 + 3 + d, 13 - d))
                f.pts(OD[2], (x0 + 2 - d, 14 + d - 1)); f.pts(OD[3], (x0 + 3 + d, 14 + d - 1))
            f.box(x0, 11, x0 + 5, 16, OD[2])
            f.h(11, x0 + 1, x0 + 4, OD[0]); f.v(x0, 12, 15, OD[0]); f.v(x0 + 5, 12, 15, OD[4]); f.h(16, x0 + 1, x0 + 4, OD[4])
            for p in ((x0, 11), (x0 + 5, 11), (x0, 16), (x0 + 5, 16)):
                f.px.pop(p, None)
            f.box(x0 + 1, 12, x0 + 4, 15, G[2]); f.box(x0 + 2, 13, x0 + 3, 14, G[4])
            f.pts(G[0], (x0 + 1, 12), (x0 + 2, 12)); f.pts(G[3], (x0 + 4, 15), (x0 + 3, 15), (x0 + 4, 14))
    turntable_end(f)
    # blast deflector plate behind the mount, and the firing cable box
    f.box(11, 21, 20, 23, G[2]); f.h(21, 11, 20, G[0]); f.h(23, 11, 20, G[4]); f.pts(G[3], (20, 22))
    f.pts(RED, (13, 22)); f.pts(YEL, (15, 22))
    return f.outline()


def site_group(count):
    east = site_side(count)
    return [site_south(count), site_north(count), east, east.mirrored()]   # S, N, E, W


# ------------------------------------------------------- aircraft fittings

def rocket_pod():
    """Unguided rocket pod, nose towards the right and a little towards the
    viewer so the honeycomb of tubes on the front face shows."""
    f = Frame()
    cy = 17.5
    # tail fairing, then the drum
    for x in range(1, 22):
        r = 6.5 if x >= 7 else 2.2 + (x - 1) * 0.72
        for y in range(32):
            v = cy - (y + 0.5)
            if abs(v) <= r:
                t = v / r
                c = OD[0] if t > 0.55 else OD[1] if t > 0.1 else OD[2] if t > -0.45 else OD[3] if t > -0.8 else OD[4]
                f.put(x, y, c)
    for x in (7, 14):                                      # skin joints
        for y in range(11, 24):
            if (x, y) in f.px:
                f.put(x, y, OD[3] if y < 20 else OD[4])
    f.pts(OD[0], (7, 11), (14, 11))
    # stencil band
    f.v(18, 12, 22, YEL2); f.pts(YEL, (18, 12), (18, 13), (18, 14))
    # front face: an ellipse of light alloy with the tube mouths
    fx = 24.5
    for x in range(19, 31):
        for y in range(9, 26):
            ex, ey = (x + 0.5 - fx) / 5.4, (y + 0.5 - cy) / 7.0
            if ex * ex + ey * ey <= 1.0:
                rim = ex * ex + ey * ey > 0.72
                f.put(x, y, (AL[2] if ex + ey > 0.2 else AL[0]) if rim else AL[1])
    for row, y in enumerate((10, 13, 16, 19, 22)):
        for x in ((23, 26), (21, 24, 27), (22, 25, 28), (21, 24, 27), (23, 26))[row]:
            f.put(x, y, G[4]); f.put(x, y + 1, G[3])
    # hang lugs and the sway brace pad on top
    f.box(9, 9, 16, 10, G[2]); f.h(9, 9, 16, G[0]); f.pts(G[3], (16, 10))
    for x in (10, 14):
        f.v(x, 6, 8, G[1]); f.v(x + 1, 6, 8, G[3]); f.pts(G[0], (x, 6))
    return f.outline()


def flare_dispenser():
    """Countermeasure dispenser: a shallow magazine block in its mounting
    frame, cartridge mouths in a grid, most still capped."""
    f = Frame()
    # mounting flange with its bolts
    f.shaded(4, 8, 27, 26, (G[0], G[1], G[3]))
    for p in ((5, 9), (26, 9), (5, 25), (26, 25), (15, 9), (16, 25)):
        f.pts(G[4], p)
    # magazine block standing proud of the flange, top face lit
    f.box(7, 7, 24, 9, OD[0]); f.h(7, 7, 24, (156, 166, 130)); f.h(9, 7, 24, OD[1])
    f.box(7, 10, 24, 24, OD[2]); f.v(7, 10, 24, OD[1]); f.v(24, 10, 24, OD[4]); f.h(24, 7, 24, OD[4])
    # 5 x 4 cartridge holes
    spent = {(1, 0), (4, 0), (3, 1), (0, 2), (4, 3), (2, 3)}
    for r in range(4):
        for c in range(5):
            x, y = 9 + c * 3, 11 + r * 3 + (1 if r >= 2 else 0)
            if (c, r) in spent:
                f.box(x, y, x + 1, y + 1, G[4]); f.pts(G[3], (x + 1, y + 1))
            else:
                f.box(x, y, x + 1, y + 1, RED); f.pts((228, 112, 88), (x, y)); f.pts(RED2, (x + 1, y + 1))
    # sequencer plug and its cable
    f.box(27, 14, 29, 18, G[2]); f.v(27, 14, 18, G[1]); f.v(29, 14, 18, G[4]); f.pts(G[0], (28, 14)); f.pts(YEL, (28, 16))
    f.pts(G[3], (29, 19), (30, 20), (30, 21), (29, 22))
    # hazard stripe along the bottom lip
    for x in range(8, 24):
        f.put(x, 25, YEL if (x // 2) % 2 == 0 else G[4])
    return f.outline()


def ejection_seat():
    """Ejection seat from the front: headbox with its face-blind handle, back
    pad and harness, seat pan, the striped firing handle between the knees,
    the guide rails running up behind."""
    f = Frame()
    # guide rails standing up behind the seat, with their roller slots
    for x in (9, 21):
        f.v(x, 1, 12, G[1]); f.v(x + 1, 1, 12, G[3]); f.pts(G[0], (x, 1), (x, 2))
        for y in (4, 8):
            f.pts(G[4], (x + 1, y)); f.pts(G[0], (x, y))
    # headbox (parachute container) and head pad
    f.shaded(12, 3, 19, 9, (G[0], G[2], G[4]))
    f.box(13, 5, 18, 8, CUSH[1]); f.h(5, 13, 18, CUSH[0]); f.v(18, 6, 8, CUSH[2]); f.h(8, 13, 18, CUSH[2])
    # face-blind firing handle over the headbox
    for x in range(12, 20):
        f.put(x, 1, YEL if ((x - 12) // 2) % 2 == 0 else G[4])
    f.pts(YEL2, (12, 2), (19, 2))
    # seat back, back pad and harness straps
    f.shaded(10, 10, 21, 20, (G[0], G[2], G[4]))
    f.box(12, 11, 19, 19, OD[2]); f.v(12, 11, 19, OD[1]); f.h(11, 12, 19, OD[1]); f.v(19, 12, 19, OD[3]); f.h(19, 13, 19, OD[3])
    for y in range(10, 17):
        f.pts(WEB[0], (13, y)); f.pts(WEB[1], (18, y))
    f.pts(WEB[0], (14, 17), (15, 18)); f.pts(WEB[1], (17, 17), (16, 18)); f.pts(AL[0], (15, 19)); f.pts(AL[2], (16, 19))
    # seat pan, wider than the back, with thigh guards and the survival pack cushion
    f.shaded(7, 21, 24, 27, (G[0], G[2], G[4]))
    f.v(7, 18, 20, G[1]); f.v(8, 19, 20, G[2]); f.v(24, 18, 20, G[3]); f.v(23, 19, 20, G[2]); f.pts(G[0], (7, 18))
    f.box(10, 21, 21, 25, OD[2]); f.h(21, 10, 21, OD[0]); f.v(10, 22, 25, OD[1]); f.h(25, 11, 21, OD[4]); f.v(21, 22, 25, OD[3])
    # seat-pan firing handle: yellow and black loop between the knees
    for i, p in enumerate(((14, 22), (15, 22), (16, 22), (17, 22), (17, 23), (17, 24), (17, 25), (17, 26),
                           (16, 26), (15, 26), (14, 26), (14, 25), (14, 24), (14, 23))):
        f.pts(YEL if i % 2 == 0 else G[4], p)
    f.box(15, 23, 16, 25, OD[4])
    # bucket base, harness release box and leg restraint garters
    f.box(9, 28, 22, 29, G[3]); f.h(28, 9, 22, G[2]); f.pts(G[1], (9, 28))
    f.pts(RED, (9, 23), (9, 24)); f.pts(WEB[0], (11, 28), (20, 28))
    return f.outline()


STATES = {
    'sam_missile': [sam_missile()],
    'sam_launcher': [sam_launcher(True)],
    'sam_launcher_empty': [sam_launcher(False)],
    'sam_site': site_group(2),
    'sam_site_one': site_group(1),
    'sam_site_empty': site_group(0),
    'rocket_pod': [rocket_pod()],
    'flare_dispenser': [flare_dispenser()],
    'ejection_seat': [ejection_seat()],
}


def write_dmi(path, states, cols=6):
    frames = [fr for g in states.values() for fr in g]
    rows = -(-len(frames) // cols)
    sheet = Image.new('RGBA', (32 * cols, 32 * rows), (0, 0, 0, 0))
    for i, fr in enumerate(frames):
        sheet.paste(fr.image(), (i % cols * 32, i // cols * 32))
    text = '# BEGIN DMI\nversion = 4.0\n\twidth = 32\n\theight = 32\n'
    for name, g in states.items():
        text += 'state = "%s"\n\tdirs = %d\n\tframes = 1\n' % (name, len(g))
    text += '# END DMI\n'
    meta = PngImagePlugin.PngInfo()
    meta.add_text('Description', text, zip=True)
    sheet.save(path, format='PNG', pnginfo=meta)


def write_preview(path, scale=6):
    """Labelled review sheet: one row of single-facing states, one row per
    four-facing state, and every frame again at 1x along the bottom."""
    cell, pad, label = 32 * scale, 10, 14
    single = [(n, g[0]) for n, g in STATES.items() if len(g) == 1]
    multi = [(n, g) for n, g in STATES.items() if len(g) == 4]
    cols = max(len(single), 4)
    step_x, step_y = cell + pad, cell + label + pad
    width = pad + cols * step_x
    height = pad + (1 + len(multi)) * step_y + 32 + pad
    sheet = Image.new('RGBA', (width, height), (30, 32, 36, 255))
    draw = ImageDraw.Draw(sheet)

    def tile(fr):
        t = Image.new('RGBA', (32, 32), FLOOR + (255,))
        t.alpha_composite(fr.image())
        return t

    def place(fr, name, col, row):
        x, y = pad + col * step_x, pad + row * step_y
        draw.text((x, y), name, fill=(230, 230, 230, 255))
        sheet.alpha_composite(tile(fr).resize((cell, cell), Image.NEAREST), (x, y + label))

    for i, (name, fr) in enumerate(single):
        place(fr, name, i, 0)
    for r, (name, g) in enumerate(multi):
        for d, fr in enumerate(g):
            place(fr, '%s %s' % (name, ('SOUTH', 'NORTH', 'EAST', 'WEST')[d]), d, r + 1)
    frames = [fr for g in STATES.values() for fr in g]
    for i, fr in enumerate(frames):
        sheet.alpha_composite(tile(fr), (pad + i * 36, height - 32 - pad))
    Path(path).parent.mkdir(parents=True, exist_ok=True)
    sheet.convert('RGB').save(path)


def main():
    write_dmi(ROOT / 'icons/obj/air_defence.dmi', STATES)
    if '--preview' in sys.argv[1:-1]:
        write_preview(sys.argv[sys.argv.index('--preview') + 1])


if __name__ == '__main__':
    main()
