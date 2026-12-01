"""Hand-placed sprites for civil defence:

  icons/obj/civil_defence.dmi (32x32).

      air_raid_siren      (1 dir) an electric mechanical siren on a steel post:
                          a ported rotor drum under a rain cap with a horn
                          either side, and a junction box with a lamp.
      air_raid_siren_on   (1 dir) 4 frames, delay 1: the rotor ports sweep
                          round and the red lamp is lit.
      shelter_hatch       (1 dir) a round steel blast hatch with a hand wheel,
                          set flush in a concrete collar; seen from above.
      shelter_hatch_open  (1 dir) the lid swung back on its hinge and the dark
                          shaft with its ladder rungs showing.
      blast_door          (4 dirs) a heavy steel door in a concrete frame.
                          dir is the side the wheel face looks to. SOUTH is
                          the outer face (hinges, wheel, warning stripe on the
                          lintel), NORTH the inner face with its locking bar.
                          EAST and WEST are the door in a north-south wall,
                          seen from above between its two jambs.
      blast_door_open     (4 dirs) the leaf swung aside; the doorway is clear.
      air_filter          (4 dirs) a hand-cranked air filtration unit: a
                          green cabinet with a filter canister and duct on
                          top, a crank on the front (dir) and a lamp.
      air_filter_on       (4 dirs) 2 frames, delay 4: the crank turned round
                          and the lamp lit.
      ration_box          (1 dir) a taped cardboard ration carton with the
                          civil defence roundel, and a tin of drinking water.

Every pixel is placed by this script from the fixed palettes below (Pillow
only); no external or generated artwork. The colours are taken from sheets
already in the game, with in-between steps added to a ramp where it needed
them: the concrete halfwall greys of icons/obj/structures.dmi, the canal
lock's wrought iron for steel, the military cart green and the carton and
wood browns of icons/obj/crate.dmi, the lift yellow of icons/obj/lifts.dmi
and the reds of icons/obj/firefighting.dmi.

Everything is lit from above, so a WEST view is the EAST view mirrored.

Run with Pillow to reproduce the sheet:

    python3 tests/sprites/create_civil_defence.py [--out icons/obj/civil_defence.dmi]
        [--check] [--preview <png>] [--repo <Civ13 checkout for the ground backdrop>]

`--check` verifies the sheet at --out matches. Released under Civ13 AGPL-3.0.
"""
import math
import re
import sys
from pathlib import Path
from PIL import Image, ImageDraw, PngImagePlugin

ROOT = Path(__file__).resolve().parents[2]
DEFAULT_OUT = Path('icons/obj/civil_defence.dmi')
BACKDROP, BACKDROP_FLAT = 'dirt', (76, 61, 40)

SIREN_FRAMES, SIREN_DELAY = 4, 1
FILTER_FRAMES, FILTER_DELAY = 2, 4

OUTLINE = (30, 22, 16)
# concrete halfwall greys, light to dark
CONC = [(184, 183, 180), (160, 160, 160), (141, 139, 138), (124, 122, 121), (109, 108, 107), (86, 84, 79),
        (64, 62, 59), (44, 43, 41)]
# steel (the canal lock's wrought iron)
STEEL = [(186, 190, 200), (150, 154, 166), (116, 120, 134), (86, 90, 104), (62, 64, 78), (42, 44, 54),
         (28, 29, 36)]
# cabinet green, light to dark
GRN = [(125, 164, 87), (104, 136, 72), (86, 112, 60), (70, 98, 52), (55, 85, 45), (40, 60, 34)]
# carton board, light to dark
CARD = [(244, 234, 225), (230, 206, 185), (220, 188, 156), (200, 162, 124), (164, 124, 88), (129, 81, 46)]
WOOD = [(186, 119, 68), (148, 94, 54), (94, 60, 32)]
INK = (94, 60, 32)
NAVY = (34, 66, 92)
YEL = [(236, 200, 96), (204, 160, 70)]
HOLE = (23, 23, 23)
RED_OFF = [(132, 38, 34), (100, 30, 28)]
RED_ON = [(255, 170, 150), (218, 64, 46), (176, 56, 44)]
GREEN_OFF = (40, 60, 34)
GREEN_ON = [(214, 255, 170), (120, 232, 84)]


SIZE = 32
DIRS = ('S', 'N', 'E', 'W')          # BYOND order inside a DMI


def noise(x, y, seed=0):
    """A fixed pseudo-random number 0..255, the same on every run."""
    v = ((x * 73856093) ^ (y * 19349663) ^ (seed * 2654435761)) & 0xffffffff
    v = ((v ^ (v >> 13)) * 1274126177) & 0xffffffff
    return ((v ^ (v >> 16)) >> 4) & 255


def step(ramp, i):
    return ramp[max(0, min(len(ramp) - 1, int(i)))]


class Frame:
    """One 32x32 icon as a dictionary of placed pixels."""

    def __init__(self):
        self.px = {}

    def put(self, x, y, c, a=255):
        if 0 <= x < SIZE and 0 <= y < SIZE:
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

    def bevel(self, x0, y0, x1, y1, ramp, i):
        """A slab lit from above: ramp[i] with a lighter top and left, darker bottom and right."""
        self.box(x0, y0, x1, y1, step(ramp, i))
        self.v(x1, y0, y1, step(ramp, i + 1))
        self.h(y1, x0, x1, step(ramp, i + 2))
        self.v(x0, y0, y1 - 1, step(ramp, i - 1))
        self.h(y0, x0, x1, step(ramp, i - 1))

    def line(self, x0, y0, x1, y1, c):
        n = max(abs(x1 - x0), abs(y1 - y0), 1)
        for i in range(n + 1):
            self.put(int(round(x0 + (x1 - x0) * i / float(n))), int(round(y0 + (y1 - y0) * i / float(n))), c)

    def clear(self, x, y):
        self.px.pop((x, y), None)

    def glow(self, x, y, c, a):
        """Tint a pixel towards c; an empty pixel takes c at alpha a."""
        if not (0 <= x < SIZE and 0 <= y < SIZE):
            return
        old = self.px.get((x, y))
        if old and old[3] == 255:
            t = a / 255.0
            self.px[(x, y)] = tuple(int(round(old[i] + (c[i] - old[i]) * t)) for i in range(3)) + (255,)
        elif not old:
            self.px[(x, y)] = (c[0], c[1], c[2], a)

    def outline(self, c=None):
        """A one pixel dark edge around everything opaque."""
        c = c or OUTLINE
        solid = [p for p, col in self.px.items() if col[3] == 255]
        for x, y in solid:
            for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                q = (x + dx, y + dy)
                if q not in self.px:
                    self.put(q[0], q[1], c)
        return self

    def mirror(self):
        out = Frame()
        out.px = dict(((SIZE - 1 - x, y), c) for (x, y), c in self.px.items())
        return out

    def turn(self, d):
        """A plan drawn facing NORTH turned to face d."""
        out = Frame()
        for (x, y), c in self.px.items():
            if d == 'S':
                x, y = SIZE - 1 - x, SIZE - 1 - y
            elif d == 'E':
                x, y = SIZE - 1 - y, x
            elif d == 'W':
                x, y = y, SIZE - 1 - x
            out.px[(x, y)] = c
        return out

    def image(self):
        im = Image.new('RGBA', (SIZE, SIZE))
        px = im.load()
        for (x, y), c in self.px.items():
            px[x, y] = c
        return im


def ring(f, cx, cy, r0, r1, ramp, lo, hi):
    """A wheel rim: light on its upper left, dark on its lower right."""
    for y in range(SIZE):
        for x in range(SIZE):
            dx, dy = x + 0.5 - cx, y + 0.5 - cy
            if r0 <= math.hypot(dx, dy) <= r1:
                f.put(x, y, step(ramp, lo if dx + dy < 0 else hi))


def wheel(f, cx, cy, r=4.6):
    """A hand wheel with four spokes and its shadow on the plate behind."""
    ring(f, cx + 1, cy + 1, r - 1.3, r, STEEL, 5, 5)
    ring(f, cx, cy, r - 1.3, r, STEEL, 0, 1)
    n = int(r - 1)
    for i in range(1, n):
        for dx, dy in ((i, 0), (-i - 1, 0), (0, i), (0, -i - 1)):
            f.put(int(cx + dx), int(cy + dy), STEEL[1])
    f.box(int(cx) - 1, int(cy) - 1, int(cx), int(cy), STEEL[4])
    f.put(int(cx) - 1, int(cy) - 1, STEEL[0])


# ------------------------------------------------------------------ siren --

def siren(frame=None):
    f = Frame()
    turn = frame or 0
    f.box(12, 29, 19, 30, CONC[3])               # footing
    f.h(29, 12, 19, CONC[1])
    f.v(15, 13, 28, STEEL[2])                    # post
    f.v(16, 13, 28, STEEL[4])
    f.v(18, 14, 19, STEEL[5])                    # conduit down to the box
    f.put(17, 14, STEEL[5])
    f.bevel(11, 20, 20, 26, STEEL, 2)            # junction box
    f.v(16, 21, 25, STEEL[3])
    f.put(18, 23, STEEL[5])
    if frame is None:
        f.box(13, 22, 14, 23, RED_OFF[0])
        f.put(14, 23, RED_OFF[1])
    else:
        f.box(13, 22, 14, 23, RED_ON[1])
        f.put(13, 22, RED_ON[0])
    f.box(13, 12, 18, 13, STEEL[4])              # mounting yoke
    f.h(12, 13, 18, STEEL[3])
    for side in (0, 1):                          # the two horns
        for i, (y0, y1) in enumerate(((6, 9), (6, 9), (5, 10), (5, 10), (4, 11))):
            x = (8 - i) if side == 0 else (23 + i)
            f.v(x, y0, y1, STEEL[2 if side == 0 else 3])
            f.put(x, y0, STEEL[1 if side == 0 else 2])
            f.put(x, y1, STEEL[4])
        x = 4 if side == 0 else 27
        f.v(x, 5, 10, STEEL[1 if side == 0 else 2])           # the bell mouth rim
        f.v(x + (1 if side == 0 else -1), 6, 9, STEEL[6])     # and the dark throat
    for x in range(9, 23):                       # the stator drum and the rotor ports in it
        shade = (2, 1, 0, 0, 1, 1, 2, 2, 2, 3, 3, 3, 4, 4)[x - 9]
        f.put(x, 4, step(STEEL, shade + 1))
        f.put(x, 11, step(STEEL, shade + 2))
        port = (x + turn) % 4 < 2
        for y in range(5, 11):
            f.put(x, y, STEEL[6] if port else step(STEEL, shade))
        if port and frame is not None:
            f.put(x, 5 + (x + turn) % 3 * 2, STEEL[4])        # a rotor vane passing the port
    f.h(3, 8, 23, STEEL[2])                      # rain cap
    f.h(2, 10, 21, STEEL[1])
    f.h(1, 13, 18, STEEL[1])
    f.pts(STEEL[0], (11, 2), (12, 2), (13, 1), (14, 1))
    f.h(3, 18, 23, STEEL[3])
    f.outline()
    if frame is not None:
        for x, y in ((12, 22), (12, 23), (15, 22), (15, 23), (13, 21), (14, 21), (13, 24), (14, 24)):
            f.glow(x, y, RED_ON[1], 110 if frame % 2 == 0 else 70)
    return f


# ------------------------------------------------------------------ hatch --

def hatch(opened=False):
    f = Frame()
    cx, cy = 16.0, 17.0
    for y in range(SIZE):
        for x in range(SIZE):
            dx, dy = x + 0.5 - cx, y + 0.5 - cy
            r = math.hypot(dx, dy)
            light = -(dx + dy) / max(r, 1.0)     # +1.4 upper left .. -1.4 lower right
            if r > 14.2:
                continue
            if r > 13.2:                         # collar edge, chamfered
                col = step(CONC, 1 if light > 0.5 else 5 if light < -0.5 else 3)
            elif r > 11.0:                       # collar
                col = step(CONC, 2 + (noise(x, y, 1) < 46) - (noise(x, y, 2) < 20))
                if int(math.atan2(dy, dx) * 6 / math.pi + 12) % 3 == 0 and 11.6 < r < 12.8 and (x + y) % 2:
                    col = CONC[4]                # a ring of anchor bolts
            elif r > 10.0:                       # the seat the lid closes on
                col = STEEL[5] if light > 0 else STEEL[3]
            elif opened:
                col = HOLE
                if dy < -3 and r > 8.2:          # the far side of the shaft lining
                    col = CONC[6] if r > 9.1 else CONC[7]
            else:                                # the domed lid
                col = step(STEEL, 3.5 - light * 0.9 + (r > 9.0))
                if 6.6 < r < 7.6 and int(math.atan2(dy, dx) * 4 / math.pi + 8.5) % 2 == 0 and (x + y) % 2 == 0:
                    col = STEEL[0] if light > 0 else STEEL[5]     # rivets
            f.put(x, y, col)
    if opened:
        for x in (12, 19):                       # ladder stiles and rungs going down into the dark
            f.v(x, 10, 24, STEEL[5])
            f.v(x, 10, 13, STEEL[4])
        for i, y in enumerate((11, 14, 17, 20, 23)):
            f.h(y, 13, 18, step(STEEL, 2 + i))
        f.box(13, 6, 18, 8, STEEL[4])            # hinge
        f.h(6, 13, 18, STEEL[2])
        for y in range(0, 7):                    # the lid thrown back, its underside to the sky
            for x in range(SIZE):
                dx, dy = (x + 0.5 - 16.0) / 10.0, (y + 0.5 - 3.2) / 3.4
                r = math.hypot(dx, dy)
                if r <= 1.0:
                    col = STEEL[1] if r > 0.8 and dy < 0 else STEEL[5] if r > 0.8 else STEEL[3]
                    f.put(x, y, col)
        f.h(3, 9, 22, STEEL[4])                  # the locking spider and its hub
        f.v(15, 1, 5, STEEL[4])
        f.v(16, 1, 5, STEEL[4])
        f.box(15, 3, 16, 3, STEEL[1])
    else:
        f.box(13, 5, 18, 7, STEEL[4])            # hinge
        f.h(5, 13, 18, STEEL[2])
        f.pts(STEEL[0], (13, 6), (18, 6))
        wheel(f, cx, cy, 5.6)
    return f


# ------------------------------------------------------------- blast door --

def concrete(f, x0, y0, x1, y1, i=2):
    for y in range(y0, y1 + 1):
        for x in range(x0, x1 + 1):
            f.put(x, y, step(CONC, i + (noise(x, y, 4) < 40) - (noise(x, y, 5) < 22)))


def door_face(d, opened):
    """SOUTH: the outer face. NORTH: the inner face."""
    f = Frame()
    inner = d == 'N'
    concrete(f, 0, 0, 31, 5)                     # lintel, jambs, threshold
    concrete(f, 0, 6, 4, 31)
    concrete(f, 27, 6, 31, 31)
    concrete(f, 5, 30, 26, 31, 3)
    f.h(0, 0, 31, CONC[0])
    f.v(0, 1, 31, CONC[1])
    f.v(31, 1, 31, CONC[4])
    f.h(5, 4, 27, CONC[5])                       # the rebate the door shuts into
    f.v(4, 6, 29, CONC[5])
    f.v(27, 6, 29, CONC[4])
    f.h(30, 5, 26, CONC[1])
    f.h(31, 0, 31, CONC[5])
    for x, y in ((2, 9), (2, 22), (29, 9), (29, 22)):         # formwork tie holes
        f.put(x, y, CONC[6])
    if not inner:
        for x in range(6, 26):                   # warning stripe
            for y in (2, 3):
                f.put(x, y, OUTLINE if (x + y) // 2 % 2 else YEL[0])
    else:
        f.box(13, 2, 18, 3, STEEL[3])            # a blank sign plate
        f.h(2, 13, 18, STEEL[1])
    hinge_x = 26 if inner else 5
    if opened:
        x0 = hinge_x - 3 if inner else hinge_x   # the leaf swung in, edge on against the jamb
        f.box(x0, 6, x0 + 3, 29, STEEL[3])
        f.v(x0, 6, 29, STEEL[1])
        f.v(x0 + 1, 6, 29, STEEL[2])
        f.v(x0 + 3, 6, 29, STEEL[5])
        f.h(6, x0, x0 + 3, STEEL[1])
        for y in (10, 25):
            f.h(y, x0, x0 + 3, STEEL[4])
        lo, hi = (5, x0 - 1) if inner else (x0 + 4, 26)
        f.v(x0 - 1 if inner else x0 + 4, 15, 20, STEEL[2])    # the wheel, edge on
        for x in range(lo, hi + 1):              # shade under the lintel
            f.px.setdefault((x, 6), (0, 0, 0, 120))
            f.px.setdefault((x, 7), (0, 0, 0, 60))
        return f
    f.bevel(5, 6, 26, 29, STEEL, 2)
    for x in range(7, 26, 3):                    # rivets round the edge
        f.pts(STEEL[0], (x, 7), (x, 28))
    for y in range(10, 27, 3):
        f.pts(STEEL[0], (6, y), (25, y))
    if inner:
        for x in (10, 21):                       # stiffeners
            f.v(x, 8, 27, STEEL[3])
            f.v(x - 1, 8, 27, STEEL[1])
        f.box(6, 17, 25, 18, STEEL[4])           # locking bar thrown by the wheel
        f.h(17, 6, 25, STEEL[3])
        f.box(5, 16, 6, 19, STEEL[5])
        f.box(25, 16, 26, 19, STEEL[5])
    else:
        for y in (10, 25):
            f.h(y, 6, 25, STEEL[3])
            f.h(y - 1, 6, 25, STEEL[1])
        for y in (12, 22):                       # dogs on the closing edge
            f.box(24, y, 26, y + 1, STEEL[5])
    for y in (8, 16, 25):                        # hinges
        f.box(hinge_x - (0 if inner else 1), y, hinge_x + (1 if inner else 0), y + 2, STEEL[5])
        f.h(y, hinge_x - (0 if inner else 1), hinge_x + (1 if inner else 0), STEEL[3])
    wheel(f, 16.0, 18.0, 4.6)
    return f


def door_edge(opened):
    """In a north-south wall, the wheel face to the EAST; seen from above between the jambs."""
    f = Frame()
    concrete(f, 12, 7, 19, 22, 5)                # threshold
    f.v(12, 7, 22, CONC[4])
    concrete(f, 10, 0, 21, 3, 1)                 # far jamb: top, then the face towards us
    concrete(f, 10, 4, 21, 6, 3)
    f.h(0, 10, 21, CONC[0])
    f.h(6, 10, 21, CONC[5])
    if opened:
        f.box(18, 1, 31, 3, STEEL[1])            # the leaf stands out to the east: top edge, then its face
        f.h(1, 18, 31, STEEL[0])
        f.box(18, 4, 31, 10, STEEL[2])
        f.h(10, 18, 31, STEEL[4])
        f.v(18, 4, 10, STEEL[4])
        f.pts(STEEL[0], (20, 5), (30, 5), (20, 9), (30, 9))
        ring(f, 25.0, 7.5, 1.4, 2.9, STEEL, 0, 5)
        f.box(18, 1, 19, 2, STEEL[5])            # hinge
    else:
        f.box(14, 7, 17, 22, STEEL[2])           # the top edge of the shut leaf
        f.v(14, 7, 22, STEEL[0])
        f.v(17, 7, 22, STEEL[4])
        for y in (9, 14, 20):
            f.h(y, 14, 17, STEEL[3])
        f.box(18, 13, 18, 16, STEEL[4])          # wheel spindle and the wheel edge on
        f.v(19, 11, 18, STEEL[1])
        f.pts(STEEL[3], (19, 11), (19, 18))
        f.box(13, 8, 13, 9, STEEL[5])            # hinge knuckles
        f.box(13, 19, 13, 20, STEEL[5])
    concrete(f, 10, 23, 21, 27, 1)               # near jamb
    concrete(f, 10, 28, 21, 31, 3)
    f.h(23, 10, 21, CONC[0])
    f.h(31, 10, 21, CONC[5])
    f.v(21, 0, 6, CONC[4])
    f.v(21, 23, 31, CONC[4])
    return f.outline()


def blast_door(d, opened=False):
    if d in ('S', 'N'):
        return door_face(d, opened)
    f = door_edge(opened)
    return f if d == 'E' else f.mirror()


# ------------------------------------------------------------- air filter --

def canister(f, x0):
    """The filter drum standing on the cabinet, eight pixels wide from x0."""
    for i in range(8):
        shade = (2, 1, 0, 1, 1, 2, 3, 4)[i]
        for y in range(3, 12):
            f.put(x0 + i, y, step(STEEL, shade + (y in (5, 10))))
        f.put(x0 + i, 7, YEL[0] if i < 5 else YEL[1])         # label band
        f.put(x0 + i, 8, YEL[1])
    f.h(2, x0 + 1, x0 + 6, STEEL[0])
    f.h(3, x0, x0 + 7, STEEL[1])
    f.box(x0 + 3, 1, x0 + 4, 1, STEEL[3])


def knob(f, x, y):
    f.box(x, y, x + 1, y + 1, WOOD[0])
    f.put(x + 1, y + 1, WOOD[1])


def status(f, x, y, frame):
    if frame is None:
        f.box(x, y, x + 1, y + 1, GREEN_OFF)
    else:
        f.box(x, y, x + 1, y + 1, GREEN_ON[1])
        f.put(x, y, GREEN_ON[frame])


def cabinet(f, x0, x1):
    f.box(x0, 10, x1, 13, GRN[1])                # top
    f.h(10, x0, x1, GRN[0])
    f.box(x0, 14, x1, 28, GRN[2])                # the face towards us
    f.h(14, x0, x1, GRN[3])
    f.v(x0, 15, 28, GRN[1])
    f.v(x1, 15, 28, GRN[4])
    f.h(28, x0, x1, GRN[5])
    f.box(x0 + 1, 29, x0 + 2, 29, STEEL[5])      # feet
    f.box(x1 - 2, 29, x1 - 1, 29, STEEL[5])


def filter_front(frame):
    f = Frame()
    canister(f, 8)
    f.box(16, 6, 21, 7, STEEL[3])                # duct from the drum into the cabinet
    f.h(6, 16, 21, STEEL[1])
    f.box(20, 8, 21, 9, STEEL[3])
    f.v(20, 8, 9, STEEL[2])
    cabinet(f, 7, 24)
    status(f, 22, 11, frame)
    f.v(16, 15, 27, GRN[4])                      # panel seam
    for y in (20, 22, 24, 26):                   # intake louvres
        f.h(y, 9, 14, HOLE)
        f.h(y + 1, 9, 14, GRN[3])
    f.box(9, 16, 12, 18, CARD[0])                # pressure gauge
    f.pts(INK, (10, 17), (11, 16))
    f.pts(GRN[5], (9, 16), (12, 16), (9, 18), (12, 18))
    f.pts(GRN[0], (18, 16), (22, 16), (18, 27), (22, 27))     # panel screws
    f.box(19, 21, 20, 22, STEEL[5])              # crank boss, arm and wooden grip
    if frame is None:
        f.v(20, 17, 20, STEEL[1])
        knob(f, 20, 15)
    elif frame == 0:
        f.h(21, 21, 24, STEEL[1])
        knob(f, 25, 20)
    else:
        f.v(19, 23, 26, STEEL[1])
        knob(f, 19, 26)
    f.pts(STEEL[0], (19, 21))
    return f.outline()


def filter_back(frame):
    f = Frame()
    canister(f, 16)
    f.box(10, 6, 15, 7, STEEL[3])
    f.h(6, 10, 15, STEEL[1])
    f.box(10, 8, 11, 9, STEEL[3])
    cabinet(f, 7, 24)
    status(f, 8, 11, frame)
    f.box(10, 17, 21, 25, GRN[4])                # outlet grille
    for y in range(18, 25, 2):
        f.h(y, 11, 20, HOLE)
    f.pts(GRN[0], (9, 16), (22, 16), (9, 26), (22, 26))
    f.box(13, 27, 18, 27, CARD[2])               # maker's plate
    return f.outline()


def filter_side(frame):
    """The crank face to the EAST."""
    f = Frame()
    canister(f, 11)
    cabinet(f, 10, 21)
    f.box(19, 8, 20, 9, STEEL[3])                # the duct elbow coming down behind the drum
    f.v(19, 8, 9, STEEL[2])
    status(f, 18, 11, frame)
    for y in (19, 21, 23):
        f.h(y, 12, 17, GRN[4])
    f.pts(GRN[0], (11, 16), (20, 16), (11, 26), (20, 26))
    f.box(22, 21, 22, 22, STEEL[4])              # the crank edge on
    if frame is None:
        f.v(23, 17, 22, STEEL[1])
        knob(f, 23, 15)
        f.box(25, 15, 25, 16, WOOD[1])
    elif frame == 0:
        f.v(23, 20, 23, STEEL[1])
        knob(f, 24, 21)
        f.box(26, 21, 26, 22, WOOD[1])
    else:
        f.v(23, 21, 26, STEEL[1])
        knob(f, 23, 27)
        f.box(25, 27, 25, 28, WOOD[1])
    return f.outline()


def air_filter(d, frame=None):
    if d == 'S':
        return filter_front(frame)
    if d == 'N':
        return filter_back(frame)
    f = filter_side(frame)
    return f if d == 'E' else f.mirror()


# ------------------------------------------------------------- ration box --

def ration_box():
    f = Frame()
    f.box(5, 11, 21, 15, CARD[1])                # top flaps
    f.h(11, 5, 21, CARD[0])
    f.h(13, 6, 20, CARD[3])
    f.box(5, 16, 21, 28, CARD[2])                # front
    f.h(16, 5, 21, CARD[3])
    f.v(21, 17, 28, CARD[4])
    f.h(28, 5, 21, CARD[5])
    f.box(12, 11, 14, 19, CARD[4])               # gummed tape over the seam and down the front
    f.v(12, 11, 19, CARD[3])
    for y in range(20, 26):                      # the roundel: a pale triangle on a dark disc
        for x in range(7, 13):
            if math.hypot(x - 9.5, y - 22.5) < 3.1:
                f.put(x, y, NAVY)
    f.pts(CARD[0], (9, 21), (10, 21), (9, 22), (10, 22), (8, 23), (9, 23), (10, 23), (11, 23))
    for y, x1 in ((21, 19), (23, 18), (25, 19)):              # stencilled lines
        f.h(y, 15, x1, INK)
    f.put(17, 23, CARD[2])
    for i in range(7):                           # the water tin in front of it
        shade = (2, 1, 0, 1, 2, 3, 4)[i]
        for y in range(19, 30):
            f.put(21 + i, y, step(STEEL, shade))
        for y in (23, 24, 25):
            f.put(21 + i, y, GRN[2] if i < 5 else GRN[4])
        f.put(21 + i, 29, STEEL[5])
    f.h(18, 22, 26, STEEL[1])
    f.h(19, 21, 27, STEEL[0])
    f.h(20, 21, 27, STEEL[3])
    f.pts(CARD[0], (23, 24), (24, 24))
    f.pts(STEEL[4], (24, 18))
    return f.outline()


def all_states():
    """[(name, frames[frame][dir], delay)]"""
    def row(draw, *a):
        return [draw(d, *a).image() for d in DIRS]
    return [
        ('air_raid_siren', [[siren().image()]], 0),
        ('air_raid_siren_on', [[siren(fr).image()] for fr in range(SIREN_FRAMES)], SIREN_DELAY),
        ('shelter_hatch', [[hatch().image()]], 0),
        ('shelter_hatch_open', [[hatch(True).image()]], 0),
        ('blast_door', [row(blast_door)], 0),
        ('blast_door_open', [row(blast_door, True)], 0),
        ('air_filter', [row(air_filter)], 0),
        ('air_filter_on', [row(air_filter, fr) for fr in range(FILTER_FRAMES)], FILTER_DELAY),
        ('ration_box', [[ration_box().image()]], 0),
    ]


def build(states):
    icons = [im for _, frames, _ in states for row in frames for im in row]
    cols = int(len(icons) ** 0.5 + 0.999)
    rows = (len(icons) + cols - 1) // cols
    sheet = Image.new('RGBA', (cols * SIZE, rows * SIZE))
    for i, im in enumerate(icons):
        sheet.paste(im, ((i % cols) * SIZE, (i // cols) * SIZE))
    text = '# BEGIN DMI\nversion = 4.0\n\twidth = %d\n\theight = %d\n' % (SIZE, SIZE)
    for name, frames, delay in states:
        text += 'state = "%s"\n\tdirs = %d\n\tframes = %d\n' % (name, len(frames[0]), len(frames))
        if len(frames) > 1:
            text += '\tdelay = %s\n' % ','.join(['%g' % delay] * len(frames))
    text += '# END DMI\n'
    return sheet, text


def write_dmi(path, sheet, text):
    meta = PngImagePlugin.PngInfo()
    meta.add_text('Description', text, zip=True)
    path.parent.mkdir(parents=True, exist_ok=True)
    sheet.save(path, format='PNG', pnginfo=meta, optimize=True)


def same(path, sheet, text):
    if not path.exists():
        return False
    old = Image.open(path)
    return old.info.get('Description') == text and old.size == sheet.size \
        and old.convert('RGBA').tobytes() == sheet.tobytes()


# ----------------------------------------------------------------- preview --

def ground_tile(repo):
    """The backdrop turf from a Civ13 checkout, or a flat ground colour."""
    try:
        im = Image.open(Path(repo) / 'icons/turf/floors.dmi')
        text = im.info['Description']
        i = 0
        for m in re.finditer(r'state = "(.*?)"\n\tdirs = (\d+)\n\tframes = (\d+)', text):
            if m.group(1) == BACKDROP:
                cols = im.width // SIZE
                x, y = (i % cols) * SIZE, (i // cols) * SIZE
                return im.convert('RGBA').crop((x, y, x + SIZE, y + SIZE))
            i += int(m.group(2)) * int(m.group(3))
    except (OSError, KeyError):
        pass
    return Image.new('RGBA', (SIZE, SIZE), BACKDROP_FLAT + (255,))


def preview_image(states, repo, scale=4):
    """Every state, direction and frame at `scale` on the ground backdrop, labelled."""
    ground = ground_tile(repo)
    pad, label_w, head = 8, 236, 16
    cell = SIZE * scale + pad
    rows = sum(len(frames) for _, frames, _ in states)
    out = Image.new('RGBA', (label_w + 4 * cell + pad, head + rows * cell + pad), (38, 40, 46, 255))
    draw = ImageDraw.Draw(out)
    for i, name in enumerate(('SOUTH', 'NORTH', 'EAST', 'WEST')):
        draw.text((label_w + i * cell + 4, 3), name, fill=(220, 220, 220))
    y = head
    for name, frames, delay in states:
        for f, row in enumerate(frames):
            label = name if len(frames) == 1 else '%s  f%d (delay %g)' % (name, f + 1, delay)
            draw.text((6, y + cell // 2 - 6), label, fill=(235, 235, 235))
            for i, im in enumerate(row):
                tile = ground.copy()
                tile.alpha_composite(im)
                out.paste(tile.resize((SIZE * scale,) * 2, Image.NEAREST), (label_w + i * cell, y))
            y += cell
    return out


def arg(argv, flag, default):
    return argv[argv.index(flag) + 1] if flag in argv else default


def main(argv):
    out = Path(arg(argv, '--out', DEFAULT_OUT))
    states = all_states()
    sheet, text = build(states)
    if '--check' in argv:
        if not same(out, sheet, text):
            print('%s does not match this script' % out)
            sys.exit(1)
        print('%s matches' % out)
    else:
        write_dmi(out, sheet, text)
        print('wrote %s (%dx%d)' % (out, sheet.width, sheet.height))
    if '--preview' in argv:
        path = Path(arg(argv, '--preview', None))
        path.parent.mkdir(parents=True, exist_ok=True)
        preview_image(states, arg(argv, '--repo', ROOT)).convert('RGB').save(path)
        print('wrote preview %s' % path)


if __name__ == '__main__':
    main(sys.argv[1:])
