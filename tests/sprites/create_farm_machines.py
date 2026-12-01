"""Hand-placed sprites for the 1900s farm and tailoring machines:

  icons/obj/farm_machines.dmi (32x32).

      sewing_machine        4 dirs. A black cast-iron treadle sewing machine
                            with gold decals on a wooden table over an iron
                            treadle base. dir is the side the operator sits
                            on: SOUTH shows the front (needle left, balance
                            wheel right), NORTH the back, EAST the needle end
                            and WEST the wheel end with the big treadle wheel.
      sewing_machine_on     4 dirs, 3 frames, delay 1: the needle bar strokes,
                            the balance and treadle wheels turn and the
                            treadle rocks.
      threshing_machine     4 dirs. A red-painted wooden threshing box on iron
                            wheels with a flat belt between two pulleys on its
                            side. dir is the end the straw chute points to;
                            the feeder hopper is at the other end.
      threshing_machine_on  4 dirs, 3 frames, delay 2: the belt runs, the
                            pulleys turn and straw and chaff puff out of the
                            chute.
      pesticide_sprayer     a knapsack crop sprayer: steel tank, brass cap,
                            pump lever, carrying strap, hose and lance.
      pesticide_jug         a small olive metal can with a yellow hazard label.
      herbicide_jug         the same can with a green leaf label.
      fertilizer_sack       a white paper sack with a blue band.
      crop_duster_hopper    a funnel-shaped steel spray hopper on a bolted
                            mounting plate, to hang under an aircraft wing.

Every pixel is placed by this script from the fixed palettes below (Pillow
only); no external or generated artwork. The ramps are the ones the existing
sheets use, so the set sits beside them: the black cast iron of
create_bollards.py, the timber of create_clay_lime_fire.py, the implement red
and straw of create_farm_implements.py, the leather belt of
create_machine_shop.py, the wrought iron of create_canal_lock.py, the gold and
blue of create_balloons.py, the green of create_earthworks.py, the warning
yellow of create_air_defence.py, the paper white of create_hopper_machines.py
and the olive of the jerrycan in icons/obj/barrel.dmi.

Run with Pillow to reproduce the sheet:

    python3 tests/sprites/create_farm_machines.py [--out icons/obj/farm_machines.dmi]
        [--check] [--preview <png>] [--repo <Civ13 checkout for the dirt backdrop>]

`--check` verifies the sheet at --out matches. Released under Civ13 AGPL-3.0.
"""
import math
import re
import sys
from pathlib import Path
from PIL import Image, ImageDraw, PngImagePlugin

ROOT = Path(__file__).resolve().parents[2]
DEFAULT_OUT = ROOT / 'icons/obj/farm_machines.dmi'

SIZE = 32
DIRS = ('S', 'N', 'E', 'W')          # BYOND order inside a DMI
FRAMES = 3
SEW_DELAY = 1
THRESH_DELAY = 2

# black cast iron, dark to light
CAST = [(10, 10, 12), (26, 27, 30), (40, 42, 46), (56, 58, 63), (78, 81, 87), (112, 116, 123)]
# wrought iron and steel, light to dark
STEEL = [(186, 190, 200), (150, 154, 166), (116, 120, 134), (86, 90, 104), (62, 64, 78), (42, 44, 54),
         (28, 29, 36)]
# timber, light to dark
TIMBER = [(186, 140, 90), (156, 110, 66), (124, 84, 48), (92, 60, 34), (62, 40, 24)]
# worn implement paint: glint, light, mid, shade
RED = [(186, 92, 70), (154, 66, 52), (118, 48, 42), (84, 34, 34)]
STRAW = [(236, 208, 122), (212, 176, 88), (174, 138, 62), (128, 98, 46)]
GOLD = [(244, 216, 134), (216, 176, 90), (170, 128, 56), (116, 84, 36)]
BELT = [(150, 104, 62), (108, 72, 42)]
PIT = (40, 28, 20)                   # the dark inside of a box
# jerrycan olive, light to dark
OLIVE = [(120, 128, 108), (94, 101, 86), (84, 90, 78), (74, 79, 68), (65, 69, 60)]
YEL = [(232, 196, 52), (176, 140, 30)]
GREEN = [(96, 150, 96), (62, 112, 66), (40, 78, 46)]
BLUE = [(140, 172, 210), (100, 136, 186), (68, 100, 152), (46, 68, 112)]
# sack paper, light to dark
PAPER = [(244, 238, 222), (232, 220, 190), (198, 184, 152), (144, 132, 110)]
INK = (16, 18, 20)
THREAD = [(214, 84, 70), (150, 46, 44)]


def noise(x, y, seed=0):
    """A fixed pseudo-random number 0..255, the same on every run."""
    v = ((x * 73856093) ^ (y * 19349663) ^ (seed * 2654435761)) & 0xffffffff
    v = ((v ^ (v >> 13)) * 1274126177) & 0xffffffff
    return ((v ^ (v >> 16)) >> 4) & 255


class Frame:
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

    def line(self, x0, y0, x1, y1, c):
        n = max(abs(x1 - x0), abs(y1 - y0), 1)
        for i in range(n + 1):
            self.put(int(round(x0 + (x1 - x0) * i / n)), int(round(y0 + (y1 - y0) * i / n)), c)

    def wheel(self, cx, cy, r, turn=0.0, spokes=4, rim=None, hub=None, web=None):
        """A spoked iron wheel seen face on; cx, cy is the centre between pixels."""
        rim = rim or (CAST[1], CAST[2], CAST[4])
        for y in range(SIZE):
            for x in range(SIZE):
                dx, dy = x + 0.5 - cx, y + 0.5 - cy
                d = math.hypot(dx, dy)
                if d > r:
                    continue
                if d > r - 1.25:
                    lit = -dx - dy
                    self.put(x, y, rim[2] if lit > r * 0.7 else rim[0] if lit < -r * 0.7 else rim[1])
                elif d < 1.2:
                    self.put(x, y, hub or STEEL[1])
                elif spokes:
                    a = (math.atan2(dy, dx) - turn) % (2 * math.pi / spokes)
                    a = min(a, 2 * math.pi / spokes - a)
                    if a * d < 0.55:
                        self.put(x, y, CAST[4] if web else CAST[3])
                    elif web:
                        self.put(x, y, web)
                elif web:
                    self.put(x, y, web)

    def mirror(self):
        out = Frame()
        for (x, y), c in self.px.items():
            out.px[(SIZE - 1 - x, y)] = c
        return out

    def outline(self, c=INK):
        """A dark line round the silhouette, as the held items of the game have."""
        solid = set(self.px)
        for (x, y) in solid:
            for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                if (x + dx, y + dy) not in solid:
                    self.put(x + dx, y + dy, c)
        return self

    def image(self):
        im = Image.new('RGBA', (SIZE, SIZE))
        px = im.load()
        for (x, y), c in self.px.items():
            px[x, y] = c
        return im


def cyl(ramp, t):
    """The shade of an upright cylinder at t (0 left edge .. 1 right edge), lit from the left."""
    i = 3 if t < 0.07 else 1 if t < 0.2 else 0 if t < 0.34 else 1 if t < 0.5 else 2 if t < 0.72 else 3 \
        if t < 0.9 else 4
    return ramp[min(i, len(ramp) - 1)]


# ---------------------------------------------------------- sewing machine --

def table(f, x0, x1):
    f.h(13, x0, x1, TIMBER[0])
    f.h(14, x0, x1, TIMBER[1])
    f.h(15, x0, x1, TIMBER[2])
    f.h(16, x0 + 1, x1 - 1, TIMBER[3])
    f.pts(TIMBER[1], (x0, 13), (x1, 13))
    for x in range(x0 + 2, x1, 5):
        f.put(x, 14, TIMBER[2])          # grain


def sew_front(frame=None, back=False):
    """The long side. frame None is the machine at rest."""
    f = Frame()
    on = frame is not None
    k = frame if on else 1
    # treadle base: splayed legs, a brace with a gilt badge, the rocking treadle
    for x0, x1 in ((5, 3), (26, 28)):
        f.line(x0, 17, x1, 29, CAST[2])
        f.line(x0 + 1, 17, x1 + 1, 29, CAST[1])
    f.h(30, 2, 5, CAST[1]); f.h(30, 27, 30, CAST[1])
    f.pts(CAST[4], (5, 17), (5, 18), (26, 17), (26, 18))
    f.h(21, 6, 20, CAST[2]); f.h(22, 6, 20, CAST[0])
    f.line(6, 22, 9, 26, CAST[1]); f.line(20, 22, 17, 26, CAST[1])
    if not back:
        f.pts(GOLD[1], (11, 21), (13, 21), (15, 21))
        f.pts(GOLD[2], (12, 21), (14, 21))
    tilt = (0, -1, 1)[frame] if on else 0
    for x in range(8, 19):
        y = 27 + (tilt if x < 12 else -tilt if x > 14 else 0)
        f.put(x, y, CAST[4] if x % 2 else CAST[3])
        f.put(x, y + 1, CAST[1])
    f.pts(CAST[2], (13, 26), (13, 29))   # the treadle's pivot
    # the big treadle wheel, seen edge on, with the leather belt round it
    f.v(22, 18, 28, CAST[4]); f.v(23, 17, 29, BELT[1]); f.v(24, 18, 28, CAST[2])
    f.pts(CAST[3], (22, 18), (22, 28))
    f.put(22, (20, 23, 26)[k], CAST[5])
    f.put(23, (25, 19, 22)[k], BELT[0])
    f.line(19, 26 + (-tilt), 21, 23, CAST[2])    # the pitman rod
    # table with a drawer under the front
    table(f, 3, 28)
    if not back:
        f.box(10, 17, 17, 19, TIMBER[2])
        f.h(19, 10, 17, TIMBER[4]); f.h(17, 10, 17, TIMBER[1])
        f.pts(GOLD[1], (13, 18), (14, 18))
    # the head: bed, pillar, arm, needle end
    f.h(11, 6, 24, CAST[3]); f.h(12, 6, 24, CAST[1])
    f.box(17, 5, 20, 10, CAST[1]); f.v(17, 6, 10, CAST[3]); f.v(20, 6, 10, CAST[0])
    f.h(3, 8, 19, CAST[4]); f.h(4, 7, 20, CAST[2]); f.h(5, 7, 20, CAST[1]); f.h(6, 11, 16, CAST[0])
    f.pts(CAST[5], (9, 3), (10, 3))
    f.box(7, 5, 10, 8, CAST[1]); f.v(7, 4, 8, CAST[3]); f.h(9, 8, 9, CAST[0])
    if back:
        f.pts(GOLD[2], (18, 7), (19, 8))
        f.h(4, 10, 15, CAST[3])
    else:
        f.pts(GOLD[1], (11, 4), (12, 4), (14, 4), (15, 4), (19, 7), (18, 8), (19, 9))
        f.pts(GOLD[0], (13, 4))
        f.pts(GOLD[2], (10, 4), (16, 4))
        f.pts(STEEL[1], (8, 5), (8, 6), (9, 6))          # the face plate
    # spool of thread on the arm
    f.pts(THREAD[0], (13, 1), (14, 1)); f.pts(THREAD[1], (13, 2), (14, 2)); f.put(14, 0, STEEL[2])
    # needle bar and presser foot
    drop = (0, 1, 2)[k]
    f.v(8, 9, 9 + drop, STEEL[0])
    f.pts(STEEL[3], (10, 9), (10, 10)); f.put(9, 10, STEEL[2])
    # balance wheel, edge on, belt in its groove
    f.v(22, 3, 10, CAST[4]); f.v(23, 3, 10, BELT[1]); f.v(24, 4, 9, CAST[1])
    f.pts(CAST[2], (22, 3), (22, 10))
    f.put(21, 6, STEEL[2]); f.put(21, 7, CAST[1])
    f.put(22, (4, 6, 8)[k], STEEL[0])
    f.put(23, (8, 4, 6)[k], BELT[0])
    return f.mirror() if back else f


def sew_end(frame=None, wheel_end=False):
    """The narrow end: the needle end (dir EAST) or the wheel end (dir WEST)."""
    f = Frame()
    on = frame is not None
    k = frame if on else 1
    turn = math.radians(30 * frame) if on else math.radians(15)
    # the treadle wheel sits at the wheel end, so it is behind the frame from the needle end
    if not wheel_end:
        f.wheel(16, 23, 5.2, turn, rim=(CAST[0], CAST[1], CAST[2]), hub=CAST[2])
    # ornate cast side frame
    for x0, x1 in ((10, 8), (21, 23)):
        f.line(x0, 17, x1, 29, CAST[2])
    f.pts(CAST[4], (10, 17), (10, 18), (21, 17))
    f.h(30, 7, 10, CAST[1]); f.h(30, 21, 24, CAST[1])
    f.line(10, 18, 21, 27, CAST[2]); f.line(21, 18, 10, 27, CAST[2])
    f.h(27, 9, 22, CAST[1])
    tilt = (0, -1, 1)[frame] if on else 0
    f.h(28 + tilt, 11, 20, CAST[3] if not wheel_end else CAST[1])
    if wheel_end:
        f.wheel(16, 23, 5.2, turn)
        f.pts(BELT[1], (13, 17), (18, 17))
    else:
        f.pts(GOLD[1], (15, 22), (16, 22)); f.pts(GOLD[2], (15, 23), (16, 23))
    table(f, 8, 23)
    f.h(11, 11, 20, CAST[3]); f.h(12, 11, 20, CAST[1])
    if wheel_end:
        f.pts(BELT[1], (13, 10), (18, 10), (13, 9), (18, 9), (13, 13), (18, 13))
        f.pts(THREAD[0], (15, 2), (16, 2)); f.put(16, 1, STEEL[2])
        f.wheel(16, 7, 3.6, turn, spokes=0, rim=(CAST[1], CAST[3], STEEL[1]))
        f.box(14, 5, 17, 8, CAST[2])
        a = math.radians((0, 120, 240)[k] - 60)
        f.put(int(16 + 1.2 * math.cos(a)), int(7 + 1.2 * math.sin(a)), CAST[4])
        f.pts(GOLD[1], (15, 6), (16, 7)); f.pts(GOLD[2], (16, 6), (15, 7))
    else:
        # balance wheel rim shows either side of the needle end
        f.v(12, 5, 9, CAST[2]); f.v(19, 5, 9, CAST[1])
        f.put(12, (5, 7, 9)[k], CAST[4])
        f.box(13, 3, 18, 8, CAST[1]); f.v(13, 3, 8, CAST[3]); f.h(3, 14, 17, CAST[4])
        f.h(9, 14, 17, CAST[0])
        f.box(15, 4, 16, 7, STEEL[2]); f.v(15, 4, 6, STEEL[1])
        f.pts(GOLD[1], (14, 5), (17, 6))
        f.pts(THREAD[0], (15, 1), (16, 1)); f.pts(THREAD[1], (15, 2), (16, 2))
        drop = (0, 1, 2)[k]
        f.v(15, 9, 9 + drop, STEEL[0])
        f.pts(STEEL[3], (17, 10), (16, 10))
    return f


def sewing(d, frame=None):
    if d == 'S':
        return sew_front(frame)
    if d == 'N':
        return sew_front(frame, back=True)
    return sew_end(frame, wheel_end=(d == 'W'))


# -------------------------------------------------------- threshing machine --

def planks(f, x0, y0, x1, y1, seed):
    """A red-painted boarded side, lighter under the roof and darker at the sill."""
    for y in range(y0, y1 + 1):
        for x in range(x0, x1 + 1):
            c = RED[1]
            if y == y0:
                c = RED[0]
            elif y >= y1 - 1:
                c = RED[2]
            if (x - x0) % 4 == 3:
                c = RED[3] if y >= y1 - 1 else RED[2]
            elif noise(x, y, seed) < 14 and noise(x, y + 1, seed) >= 14:
                c = RED[0] if y < y1 - 1 else c          # a flake of worn paint
            f.put(x, y, c)


def road_wheel_edge(f, x, y0, y1):
    f.v(x, y0 + 1, y1 - 1, CAST[3]); f.v(x + 1, y0, y1, CAST[2]); f.v(x + 2, y0 + 1, y1 - 1, CAST[1])
    f.pts(CAST[4], (x, y0 + 2), (x, y0 + 3))


def puff(f, pts, frame, seed):
    """Loose chaff: of the listed (x, y) a different third shows each frame."""
    for i, (x, y) in enumerate(pts):
        if (i + frame) % 3 == 0:
            f.put(x, y, STRAW[noise(x, y, seed) % 2], 255)
        elif (i + frame) % 3 == 1:
            f.put(x, y, STRAW[0], 150)


def thresh_side(frame=None):
    """Seen from the side, straw chute to the right (dir EAST)."""
    f = Frame()
    on = frame is not None
    k = frame if on else 0
    turn = math.radians(30 * k)
    # feeder hopper on the roof at the back, a sheaf going in
    f.h(3, 4, 11, TIMBER[0]); f.h(4, 5, 10, PIT)
    f.pts(TIMBER[1], (4, 4), (11, 4)); f.h(5, 5, 10, TIMBER[2]); f.h(6, 5, 10, TIMBER[3])
    f.pts(STRAW[1], (6, 2), (8, 2), (7, 1 + (k == 1)), (9, 1 + (k == 2)))
    f.pts(STRAW[2], (7, 2), (9, 2))
    # the box
    f.h(6, 11, 25, RED[0]); f.h(6, 5, 10, TIMBER[3])
    planks(f, 5, 7, 25, 20, 1)
    f.v(5, 7, 20, TIMBER[1]); f.v(25, 7, 20, TIMBER[2])
    f.h(21, 4, 26, TIMBER[2]); f.h(22, 4, 26, TIMBER[4])
    f.h(12, 6, 24, TIMBER[1])            # the waist rail
    # straw chute out of the dir end, sloping down
    for i in range(6):
        x, y = 26 + i, 8 + (i * 3) // 5
        f.put(x, y - 1, STRAW[2] if (i + k) % 3 == 0 else STRAW[1])
        f.put(x, y, STRAW[0] if (i + k) % 2 else STRAW[1])
        f.put(x, y + 1, TIMBER[0]); f.put(x, y + 2, TIMBER[2]); f.put(x, y + 3, TIMBER[4])
    f.line(26, 14, 29, 13, TIMBER[3])    # the chute's stay
    if on:
        puff(f, ((31, 15), (30, 17), (31, 19), (29, 16), (31, 22), (30, 20), (28, 5), (30, 6), (31, 8),
                 (29, 19), (30, 24), (31, 26)), frame, 2)
        puff(f, ((12, 4), (14, 3), (16, 4), (18, 2), (20, 4), (22, 3)), frame, 3)
    else:
        f.pts(STRAW[1], (30, 15), (31, 16))
    # road wheels
    f.wheel(9.5, 25.5, 4.4, turn)
    f.wheel(21.5, 25.5, 4.4, turn)
    # pulleys and the flat belt between them
    f.line(11, 13, 20, 15, BELT[1]); f.line(11, 19, 20, 18, BELT[1])
    f.line(11, 14, 20, 16, BELT[0] if not on else BELT[1])
    for i in range(10):
        if on and (i + k) % 3 == 0:
            f.put(11 + i, 13 + (i * 2 + 4) // 9, BELT[0])
            f.put(20 - i, 18 + (i + 4) // 9, BELT[0])
    f.wheel(11, 16.5, 3.6, turn, spokes=3, rim=(CAST[1], CAST[2], CAST[4]), web=CAST[0])
    f.wheel(20.5, 17, 2.2, 0, spokes=0, rim=(CAST[1], CAST[2], CAST[4]), hub=STEEL[2 if k == 1 else 1])
    return f


def thresh_end(frame=None, feeder=False):
    """Seen end on: the straw chute end (dir SOUTH) or the feeder end (dir NORTH)."""
    f = Frame()
    on = frame is not None
    k = frame if on else 0
    # axle and road wheels, edge on
    f.h(25, 7, 24, CAST[1])
    road_wheel_edge(f, 4, 20, 29); road_wheel_edge(f, 25, 20, 29)
    if feeder:
        # chaff rising from the far end
        if on:
            puff(f, ((9, 2), (12, 1), (15, 2), (18, 0), (21, 2), (23, 1), (11, 0), (20, 0), (16, 0)), frame, 4)
        f.h(6, 8, 23, RED[0])
        planks(f, 7, 7, 24, 20, 5)
        # the open feeder mouth with the beater bars turning inside
        f.box(10, 3, 21, 9, PIT)
        f.h(2, 9, 22, TIMBER[0]); f.v(9, 3, 9, TIMBER[1]); f.v(22, 3, 9, TIMBER[2])
        for x in range(11, 21):
            if (x + k) % 3 == 0:
                f.pts(STEEL[2], (x, 5)); f.pts(STEEL[4], (x, 7))
            elif (x + k) % 3 == 1:
                f.pts(STEEL[3], (x, 6))
        # feeder table reaching towards the viewer, a sheaf on it
        f.box(9, 10, 22, 12, TIMBER[0]); f.h(13, 9, 22, TIMBER[2]); f.h(14, 10, 21, TIMBER[4])
        f.v(9, 10, 12, TIMBER[1]); f.v(22, 10, 12, TIMBER[1])
        for x in range(12, 20):
            f.put(x, 10 + (x % 2), STRAW[noise(x, k if on else 0, 6) % 3])
        f.pts(STRAW[1], (13, 9), (16, 9), (18, 9))
    else:
        f.h(4, 10, 21, TIMBER[2]); f.h(3, 11, 20, TIMBER[1])     # hopper lip beyond the roof
        f.h(5, 8, 23, RED[0])
        planks(f, 7, 6, 24, 20, 7)
        # chute mouth and the straw sliding down it
        f.box(11, 8, 20, 11, PIT); f.h(7, 10, 21, TIMBER[1])
        for y in range(11, 20):
            w = (y - 11) // 5
            f.put(10 - w, y, TIMBER[1]); f.put(21 + w, y, TIMBER[2])
            for x in range(11 - w, 21 + w):
                n = noise(x, y - (k if on else 0) * 2, 8)
                f.put(x, y, STRAW[0] if n < 50 else STRAW[1] if n < 150 else STRAW[2] if n < 225 else STRAW[3])
        f.h(20, 9, 22, TIMBER[3])
        if on:
            puff(f, ((12, 21), (15, 22), (19, 21), (13, 24), (17, 23), (20, 24), (11, 26), (16, 26), (18, 27),
                     (14, 28), (21, 27), (9, 23), (22, 22), (10, 28), (20, 29)), frame, 9)
            puff(f, ((8, 3), (23, 2), (14, 1), (18, 1), (6, 6), (25, 5)), frame, 10)
        else:
            f.pts(STRAW[1], (13, 21), (16, 21), (17, 22), (19, 21))
            f.pts(STRAW[2], (14, 21), (18, 21))
    f.v(7, 6 + feeder, 20, TIMBER[1]); f.v(24, 6 + feeder, 20, TIMBER[2])
    f.h(21, 6, 25, TIMBER[2]); f.h(22, 6, 25, TIMBER[4])
    # pulleys edge on, the belt on the big one
    big, small = (3, 26) if feeder else (26, 3)
    f.v(big, 12, 19, CAST[3]); f.v(big + 1, 11, 20, BELT[1]); f.v(big + 2, 12, 19, CAST[1])
    f.put(big + 1, (13, 15, 17)[k] if on else 14, BELT[0])
    if on:
        f.put(big + 1, (18, 12, 14)[k], BELT[0])
    f.v(small + 1, 14, 18, CAST[2]); f.v(small + 2, 14, 18, BELT[1]) if feeder else f.v(small, 14, 18, BELT[1])
    f.put(small + 1, (14, 16, 18)[k] if on else 15, CAST[4])
    return f


def threshing(d, frame=None):
    if d == 'S':
        return thresh_end(frame)
    if d == 'N':
        return thresh_end(frame, feeder=True)
    side = thresh_side(frame)
    return side if d == 'E' else side.mirror()


# ------------------------------------------------------------------- items --

def sprayer():
    f = Frame()
    # carrying strap looped off the left shoulder of the tank
    for x, y in ((8, 10), (7, 10), (6, 11), (5, 12), (5, 13), (4, 14), (4, 15), (4, 16), (5, 17), (5, 18), (6, 19),
                 (7, 20)):
        f.put(x, y, BELT[0]); f.put(x + 1, y + 1, BELT[1])
    # tank
    for y in range(8, 25):
        x0, x1 = (10, 17) if y in (8, 24) else (9, 18)
        for x in range(x0, x1 + 1):
            c = cyl(STEEL, (x - 9) / 9.0)
            if y in (12, 21):
                c = STEEL[4] if x > 12 else STEEL[2]
            f.put(x, y, c)
    f.h(8, 11, 16, STEEL[1]); f.h(24, 10, 17, STEEL[5])
    f.pts(STEEL[0], (11, 14), (11, 15), (11, 16), (11, 17))
    # brass filler cap
    f.box(12, 5, 15, 7, GOLD[1]); f.h(5, 12, 15, GOLD[0]); f.v(15, 6, 7, GOLD[2]); f.h(4, 13, 14, GOLD[2])
    # pump lever up the right side to a wooden grip
    f.pts(STEEL[4], (19, 20), (20, 20), (19, 21))
    f.line(20, 19, 24, 11, STEEL[2]); f.line(21, 19, 25, 11, STEEL[4])
    f.box(24, 7, 25, 10, TIMBER[1]); f.v(25, 7, 10, TIMBER[3]); f.put(24, 7, TIMBER[0])
    # hose from the foot of the tank
    for x, y in ((9, 23), (8, 24), (7, 25), (6, 26), (6, 27), (7, 28)):
        f.put(x, y, CAST[2]); f.put(x - 1, y, CAST[1])
    # lance with a grip and trigger, brass nozzle at the tip
    f.line(7, 29, 28, 25, STEEL[1]); f.line(8, 30, 27, 26, STEEL[4])
    f.box(8, 28, 11, 29, TIMBER[2]); f.h(28, 8, 11, TIMBER[1]); f.put(12, 30, STEEL[3])
    f.pts(GOLD[1], (28, 24), (29, 24), (29, 23)); f.pts(GOLD[2], (29, 25), (30, 24)); f.put(30, 23, GOLD[0])
    return f.outline()


def jug(label, mark):
    """A small pressed-metal can with a screw cap, a carrying handle and a paper label."""
    f = Frame()
    for y in range(11, 28):
        x0, x1 = (11, 20) if y in (11, 27) else (10, 21)
        for x in range(x0, x1 + 1):
            c = OLIVE[1]
            if x == x0 or y == 11:
                c = OLIVE[0]
            elif x >= x1 - 1:
                c = OLIVE[3]
            if y >= 26:
                c = OLIVE[4]
            f.put(x, y, c)
    f.h(10, 12, 19, OLIVE[2]); f.h(9, 13, 18, OLIVE[0])
    f.pts(OLIVE[4], (11, 25), (12, 25), (19, 13), (20, 13))
    # screw cap
    f.box(12, 6, 14, 8, STEEL[2]); f.h(6, 12, 14, STEEL[0]); f.v(14, 7, 8, STEEL[4])
    # handle
    f.h(6, 16, 20, OLIVE[2]); f.h(5, 17, 19, OLIVE[0])
    f.pts(OLIVE[3], (16, 7), (16, 8), (20, 7), (20, 8))
    # label
    f.box(12, 14, 19, 23, label[0]); f.h(23, 12, 19, label[1]); f.v(19, 14, 23, label[1])
    for x, y in mark:
        f.put(x, y, INK)
    f.pts(label[1], (13, 22), (14, 22), (16, 22), (17, 22))
    return f.outline()


WARNING = ((15, 15), (16, 15), (15, 16), (16, 16), (15, 17), (16, 17), (15, 18), (16, 18), (15, 20), (16, 20))
LEAF = ((16, 15), (17, 15), (15, 16), (16, 16), (17, 16), (14, 17), (15, 17), (16, 17), (14, 18), (15, 18),
        (13, 19), (14, 20), (13, 20))


def sack():
    f = Frame()
    for y in range(7, 28):
        x0, x1 = (10, 21) if y in (7, 27) else (9, 22) if y in (8, 26) else (8, 23)
        for x in range(x0, x1 + 1):
            c = PAPER[0]
            if x == x0:
                c = PAPER[1]
            elif x >= x1 - 1 or y >= 26:
                c = PAPER[2]
            elif noise(x, y, 11) < 20:
                c = PAPER[1]
            if 14 <= y <= 19:
                c = BLUE[1] if c == PAPER[0] else BLUE[0] if x == x0 else BLUE[2]
            f.put(x, y, c)
    f.h(14, 9, 21, BLUE[0])
    f.h(19, 8, 23, BLUE[3])
    # stitched, folded top with its two ears
    f.h(7, 10, 21, PAPER[2]); f.h(8, 9, 22, PAPER[1])
    for x in range(10, 22, 2):
        f.put(x, 8, PAPER[3])
    f.pts(PAPER[1], (9, 6), (22, 6)); f.pts(PAPER[2], (10, 6), (21, 6))
    # print: a diamond mark above the band, the maker's lines in and below it
    f.pts(BLUE[2], (15, 10), (16, 10), (14, 11), (15, 11), (16, 11), (17, 11), (15, 12), (16, 12))
    for x in (11, 12, 13, 15, 16, 18, 19, 20):
        f.put(x, 16, PAPER[0])
    for x in (12, 13, 14, 16, 17, 19):
        f.put(x, 17, PAPER[1])
    for x in (11, 12, 14, 15, 16, 18, 19, 20):
        f.put(x, 22, PAPER[3])
    for x in (13, 14, 15, 17, 18):
        f.put(x, 24, PAPER[3])
    # creases where the sack slumps
    f.pts(PAPER[2], (10, 21), (11, 22), (20, 12), (21, 11), (12, 25), (19, 25))
    return f.outline()


def hopper():
    f = Frame()
    # mounting plate bolted to the wing, and the pylon neck
    f.h(4, 8, 23, STEEL[0]); f.h(5, 8, 23, STEEL[3])
    f.pts(STEEL[5], (9, 5), (14, 5), (17, 5), (22, 5))
    for x in (10, 20):                   # the two pylon struts
        f.box(x, 6, x + 1, 8, STEEL[2]); f.v(x + 1, 6, 8, STEEL[4])
    f.line(12, 8, 19, 6, STEEL[4])       # sway brace
    # the drum
    for y in range(9, 15):
        for x in range(8, 24):
            c = cyl(STEEL, (x - 8) / 15.0)
            if y == 9:
                c = STEEL[1] if x < 18 else STEEL[2]
            elif y == 14:
                c = STEEL[4] if x % 3 else STEEL[1]      # riveted seam
            f.put(x, y, c)
    f.pts(YEL[0], (14, 11), (15, 11), (16, 11), (17, 11), (14, 12), (17, 12))
    f.pts(YEL[1], (15, 12), (16, 12))
    # the funnel
    for y in range(15, 24):
        hw = 8.0 - (y - 14) * 0.55
        x0, x1 = int(round(16 - hw)), int(round(15 + hw))
        for x in range(x0, x1 + 1):
            f.put(x, y, cyl(STEEL, (x - x0) / float(max(1, x1 - x0))))
    f.line(11, 16, 13, 22, STEEL[0])
    # outlet throat with its gate lever, and the flared spreader
    f.box(13, 24, 18, 25, STEEL[3]); f.v(13, 24, 25, STEEL[1]); f.v(18, 24, 25, STEEL[5])
    f.h(24, 13, 18, STEEL[5])
    f.pts(STEEL[4], (19, 24), (20, 23), (21, 22)); f.pts(GOLD[1], (22, 21), (22, 22))
    f.h(26, 12, 19, STEEL[1]); f.h(27, 11, 20, STEEL[3]); f.h(28, 12, 19, PIT)
    f.pts(STEEL[0], (12, 26), (13, 26)); f.pts(STEEL[5], (20, 27), (19, 26))
    return f.outline()


# ------------------------------------------------------------------- sheet --

def all_states():
    """[(name, frames[frame][dir], delay)]"""
    one = lambda fr: [[fr.image()]]
    return [
        ('sewing_machine', [[sewing(d).image() for d in DIRS]], 0),
        ('sewing_machine_on', [[sewing(d, k).image() for d in DIRS] for k in range(FRAMES)], SEW_DELAY),
        ('threshing_machine', [[threshing(d).image() for d in DIRS]], 0),
        ('threshing_machine_on', [[threshing(d, k).image() for d in DIRS] for k in range(FRAMES)], THRESH_DELAY),
        ('pesticide_sprayer', one(sprayer()), 0),
        ('pesticide_jug', one(jug(YEL, WARNING)), 0),
        ('herbicide_jug', one(jug(GREEN, LEAF)), 0),
        ('fertilizer_sack', one(sack()), 0),
        ('crop_duster_hopper', one(hopper()), 0),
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
    """The game's dirt floor for the backdrop, or a flat neutral earth."""
    try:
        im = Image.open(Path(repo) / 'icons/turf/floors.dmi')
        text = im.info['Description']
        i = 0
        for m in re.finditer(r'state = "(.*?)"\n\tdirs = (\d+)\n\tframes = (\d+)', text):
            if m.group(1) == 'dirt':
                cols = im.width // SIZE
                x, y = (i % cols) * SIZE, (i // cols) * SIZE
                return im.convert('RGBA').crop((x, y, x + SIZE, y + SIZE))
            i += int(m.group(2)) * int(m.group(3))
    except (OSError, KeyError):
        pass
    return Image.new('RGBA', (SIZE, SIZE), (118, 104, 84, 255))


def preview(path, states, repo, scale=4):
    ground = ground_tile(repo)
    pad, label_w, head = 8, 200, 16
    cell = SIZE * scale + pad
    rows = sum(len(frames) for _, frames, _ in states if len(frames[0]) > 1)
    singles = [(n, fr) for n, fr, _ in states if len(fr[0]) == 1]
    width = label_w + max(4, len(singles)) * cell + pad
    strip = SIZE + pad * 2 + head
    out = Image.new('RGBA', (width, head + rows * cell + head + cell + 14 + strip), (38, 40, 46, 255))
    draw = ImageDraw.Draw(out)
    for i, name in enumerate(('SOUTH', 'NORTH', 'EAST', 'WEST')):
        draw.text((label_w + i * cell + 4, 3), 'dir ' + name, fill=(220, 220, 220))

    def show(im, x, y, s=scale):
        tile = ground.copy()
        tile.alpha_composite(im)
        out.paste(tile.resize((SIZE * s,) * 2, Image.NEAREST), (x, y))

    y = head
    for name, frames, delay in states:
        if len(frames[0]) == 1:
            continue
        for k, row in enumerate(frames):
            label = name if len(frames) == 1 else '%s  f%d (delay %g)' % (name, k + 1, delay)
            draw.text((6, y + cell // 2 - 6), label, fill=(235, 235, 235))
            for i, im in enumerate(row):
                show(im, label_w + i * cell, y)
            y += cell
    draw.text((6, y + cell // 2), 'held items (1 dir)', fill=(235, 235, 235))
    for i, (name, frames) in enumerate(singles):
        x = label_w + i * cell
        short = name.replace('pesticide_', 'pest._').replace('crop_duster_', 'duster_')
        draw.text((x, y + 2), short, fill=(235, 235, 235))
        show(frames[0][0], x, y + head)
    y += head + cell + 4
    # every icon once at game size
    draw.text((6, y), 'at 1x (still states):', fill=(235, 235, 235))
    x = label_w
    for name, frames, _ in states:
        if len(frames) > 1:
            continue
        for im in frames[0]:
            show(im, x, y, 1)
            x += SIZE + 2
    Path(path).parent.mkdir(parents=True, exist_ok=True)
    out.convert('RGB').save(path)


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
        preview(arg(argv, '--preview', None), states, arg(argv, '--repo', ROOT))
        print('wrote preview %s' % arg(argv, '--preview', None))


if __name__ == '__main__':
    main(sys.argv[1:])
