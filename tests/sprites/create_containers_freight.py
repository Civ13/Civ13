"""Hand-placed sprites for container freight handling:

  icons/obj/containers_freight.dmi (32x32). Every state has four directions
  (SOUTH, NORTH, EAST, WEST).

      shipping_container       a rust-red corrugated steel ISO box seen from
                               above and the south like the crates. dir is the
                               door end: twin doors with locking bars.
      shipping_container_open  the doors swung out and the dark hold showing.
      forklift                 a small yellow diesel fork truck in plan: forks
                               and mast at the dir end, seat under an overhead
                               guard, counterweight behind.
      forklift_loaded          the same with a wooden crate on the forks.
      container_crane          the portal leg section of a quay gantry crane in
                               yellow lattice steel, with the trolley, cab and
                               spreader. dir is the way the boom reaches: side
                               on for EAST and WEST, from the front for SOUTH
                               and from behind the machinery house for NORTH.
                               The boom runs to the tile edge.
      container_crane_on       3 frames, delay 3: the warning lamp flashes, the
                               hoist cables run and the spreader dips.

Every pixel is placed by this script from the fixed palettes below (Pillow
only); no external or generated artwork. The colours are taken from sheets
already in the game, with in-between steps added to a ramp where it needed
them: the reds of icons/obj/firefighting.dmi and the boxcar browns of
icons/obj/vehicles/trains.dmi for the container, the yellows of
icons/obj/lifts.dmi and firefighting.dmi for the machines, the canal lock's
wrought iron for steel and the wooden crate of icons/obj/crate.dmi for the
load.

The container and crane are lit from above so the WEST view is the EAST view
mirrored. The forklift is a plan drawn once facing NORTH and turned.

Run with Pillow to reproduce the sheet:

    python3 tests/sprites/create_containers_freight.py [--out icons/obj/containers_freight.dmi]
        [--check] [--preview <png>] [--repo <Civ13 checkout for the ground backdrop>]

`--check` verifies the sheet at --out matches. Released under Civ13 AGPL-3.0.
"""
import re
import sys
from pathlib import Path
from PIL import Image, ImageDraw, PngImagePlugin

ROOT = Path(__file__).resolve().parents[2]
DEFAULT_OUT = Path('icons/obj/containers_freight.dmi')
BACKDROP, BACKDROP_FLAT = 'concrete1', (174, 176, 174)

FRAMES = 3
DELAY = 3

OUTLINE = (30, 22, 16)
# container paint, light to dark
RUST = [(214, 92, 70), (196, 74, 57), (176, 56, 44), (154, 47, 39), (132, 38, 34), (100, 30, 28)]
BROWN = [(119, 82, 62), (79, 59, 49)]            # rust streaks
# machine yellow, light to dark
YEL = [(244, 212, 116), (236, 200, 96), (204, 160, 70), (158, 120, 50), (114, 84, 50)]
# steel (the canal lock's wrought iron)
STEEL = [(186, 190, 200), (150, 154, 166), (116, 120, 134), (86, 90, 104), (62, 64, 78), (42, 44, 54),
         (28, 29, 36)]
WOOD = [(197, 140, 98), (186, 119, 68), (164, 104, 60), (148, 94, 54), (108, 69, 40), (94, 60, 32),
        (69, 44, 24)]
TYRE = [(65, 65, 65), (51, 51, 51), (37, 37, 37), (23, 23, 23)]
SEAT = [(124, 84, 48), (92, 60, 34), (62, 40, 24)]
HOLE = (23, 23, 23)
PLATE = (220, 188, 156)
GLASS = [(168, 206, 222), (104, 160, 190)]
RED = [(218, 64, 46), (172, 36, 32)]
LAMP_OFF = (114, 84, 50)
LAMP_ON = [(255, 214, 92), (204, 160, 70)]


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


# -------------------------------------------------------------- container --

def roof_cell(x, y, across):
    """Roof sheet: shallow corrugations across the box, a few rust blooms."""
    rib = (x if across else y) % 2
    if noise(x, y, 1) < 12:
        return BROWN[0]
    return RUST[1] if rib else RUST[2]


def wall_cell(x, y, top, bottom):
    """Side sheet: upright corrugations, rails top and bottom, rust runs from the top rail."""
    if y == top:
        return RUST[2]
    if y == bottom:
        return RUST[5]
    if noise(x, 0, 2) < 56 and y - top <= 1 + noise(x, 1, 2) % 6:
        return BROWN[1] if x % 2 else BROWN[0]
    return RUST[3] if x % 2 else RUST[4]


def container_side(opened):
    """Lying east-west, doors at the east end."""
    f = Frame()
    x0, x1 = 1, 28
    for x in range(x0, x1 + 1):
        for y in range(6, 17):
            f.put(x, y, roof_cell(x, y, True))
        for y in range(17, 27):
            f.put(x, y, wall_cell(x, y, 17, 26))
    f.h(6, x0, x1, RUST[0])                      # the far top rail catches the light
    f.h(16, x0, x1, RUST[1])
    f.v(x0, 7, 15, RUST[1])
    f.v(x0, 17, 26, RUST[4])
    for x in (x1 - 1, x1):                       # the door frame
        f.v(x, 7, 15, RUST[1])
        f.v(x, 18, 25, RUST[4])
    for x in (x0, x1 - 1):                       # corner castings
        f.h(6, x, x + (x == x0), STEEL[3])
        f.h(16, x, x + (x == x0), STEEL[3])
        f.box(x, 25, x + (x == x0), 26, STEEL[5])
        f.h(17, x, x + (x == x0), STEEL[3])
    f.h(25, 8, 10, RUST[5])                      # fork pockets
    f.h(25, 19, 21, RUST[5])
    f.box(4, 19, 10, 21, RUST[4])                # the stencilled number panel
    f.h(19, 5, 9, PLATE)
    f.pts(PLATE, (5, 21), (6, 21), (8, 21))
    if opened:
        f.box(29, 7, 30, 25, HOLE)               # the hold, seen past the end frame
        f.h(25, 29, 30, WOOD[5])
        f.v(29, 7, 8, RUST[5])
        for y0, y1 in ((1, 5), (26, 30)):        # the two leaves stand out square to the box
            f.box(29, y0, 30, y1, RUST[3])
            f.h(y0, 29, 30, RUST[0])
            f.h(y1, 29, 30, RUST[5])
            f.put(30, (y0 + y1) // 2, STEEL[1])
    else:
        f.pts(STEEL[1], (29, 8), (29, 11), (29, 14))      # locking bar heads
        f.v(29, 19, 24, STEEL[3])
        f.put(29, 21, STEEL[1])
    return f.outline()


def container_end(doors, opened):
    """Lying north-south. doors: the door end faces the viewer (SOUTH) or is the far end (NORTH)."""
    f = Frame()
    x0, x1 = 8, 23
    for x in range(x0, x1 + 1):
        for y in range(2, 21):
            f.put(x, y, roof_cell(x, y, False))
        for y in range(21, 31):
            f.put(x, y, wall_cell(x, y, 21, 30))
    f.h(2, x0, x1, RUST[0])
    f.h(20, x0, x1, RUST[1])
    f.v(x0, 3, 19, RUST[1])
    f.v(x1, 3, 19, RUST[2])
    for x in (x0, x1):
        f.v(x, 22, 29, RUST[4])                  # corner posts
        f.pts(STEEL[3], (x, 2), (x, 20), (x, 21))
        f.put(x, 30, STEEL[5])
    if doors:
        if opened:
            f.box(x0 + 1, 22, x1 - 1, 29, HOLE)
            f.v(x0 + 1, 22, 29, RUST[5])         # the inside of the walls
            f.v(x1 - 1, 22, 29, RUST[5])
            f.h(22, x0 + 1, x1 - 1, RUST[5])
            f.h(29, x0 + 2, x1 - 2, WOOD[5])     # plank floor
            f.h(28, x0 + 4, x1 - 4, WOOD[6])
            leaves(f, 21, 30, 1, False)
        else:
            f.box(x0 + 1, 22, x1 - 1, 29, RUST[3])
            f.h(22, x0 + 1, x1 - 1, RUST[2])
            f.v(15, 22, 29, RUST[5])             # where the leaves meet
            for x in (11, 13, 18, 20):           # locking bars
                f.v(x, 22, 29, STEEL[1])
                f.put(x, 22, STEEL[0])
                f.put(x, 29, STEEL[3])
            f.pts(STEEL[3], (12, 26), (19, 26), (10, 26), (21, 26))
            f.pts(STEEL[4], (9, 23), (9, 28), (22, 23), (22, 28))     # hinges
    else:
        if opened:
            leaves(f, 2, 11, -1, True)
        else:
            f.pts(STEEL[2], (11, 1), (13, 1), (18, 1), (20, 1))       # bar heads over the far edge
    return f.outline()


def leaves(f, top, bottom, lean, outside):
    """Door leaves flared out past the corner posts; each column further out sits `lean` lower."""
    for side in (-1, 1):
        for i in range(5):
            x = (7 - i) if side < 0 else (24 + i)
            drop = lean * ((i + 1) // 2)
            for y in range(top + drop, bottom + drop + 1):
                col = RUST[4] if outside else RUST[2]
                if y == top + drop:
                    col = RUST[1]
                elif y == bottom + drop:
                    col = RUST[5]
                elif i == 4:
                    col = RUST[4]
                elif outside and i == 2:
                    col = STEEL[1]               # a locking bar on the outer face
                elif not outside and y % 3 == 0:
                    col = RUST[3]
                f.put(x, y, col)


def container(d, opened=False):
    if d == 'S':
        return container_end(True, opened)
    if d == 'N':
        return container_end(False, opened)
    f = container_side(opened)
    return f if d == 'E' else f.mirror()


# --------------------------------------------------------------- forklift --

def forklift(d, loaded=False):
    """Plan facing NORTH, then turned."""
    f = Frame()
    for x in (11, 19):                           # the tines
        f.v(x, 1, 9, STEEL[1])
        f.v(x + 1, 1, 9, STEEL[3])
        f.put(x, 1, STEEL[0])
    f.box(9, 10, 22, 11, STEEL[4])               # carriage and load backrest
    f.h(10, 9, 22, STEEL[3])
    f.pts(STEEL[1], (10, 10), (13, 10), (16, 10), (18, 10), (21, 10))
    f.box(10, 12, 21, 14, STEEL[5])              # mast channels and lift cylinder
    for x in (10, 19):
        f.box(x, 12, x + 2, 14, STEEL[2])
        f.v(x, 12, 14, STEEL[1])
    f.box(15, 12, 16, 14, STEEL[0])
    f.pts(STEEL[3], (13, 13), (18, 13))
    for x in (6, 23):                            # drive wheels
        f.box(x, 12, x + 2, 18, TYRE[1])
        for y in (13, 15, 17):
            f.h(y, x, x + 2, TYRE[0])
    for x in (7, 23):                            # steer wheels
        f.box(x, 22, x + 1, 26, TYRE[2])
        f.h(23, x, x + 1, TYRE[0])
        f.h(25, x, x + 1, TYRE[0])
    f.box(9, 15, 22, 25, YEL[2])                 # the body
    f.h(15, 9, 22, YEL[0])
    f.v(9, 16, 25, YEL[1])
    f.v(22, 16, 25, YEL[3])
    f.box(12, 17, 19, 18, STEEL[4])              # footwell, steering wheel, levers
    f.box(14, 16, 17, 18, OUTLINE)
    f.h(17, 15, 16, STEEL[2])
    f.put(19, 17, RED[0])
    f.put(12, 17, STEEL[1])
    f.box(13, 20, 18, 22, SEAT[1])               # seat and its backrest
    f.h(20, 13, 18, SEAT[0])
    f.h(23, 13, 18, SEAT[2])
    f.box(10, 26, 21, 29, YEL[3])                # engine cover and counterweight
    f.h(26, 10, 21, YEL[1])
    f.clear(10, 29)
    f.clear(21, 29)
    for x in (13, 15, 17):
        f.v(x, 27, 28, OUTLINE)                  # radiator slots
    for x in range(11, 21):
        f.put(x, 29, OUTLINE if (x // 2) % 2 else YEL[0])   # warning stripes
    f.put(20, 27, STEEL[4])                      # exhaust
    # the overhead guard: a frame on four posts with stub slats, the driver's place seen through it
    for x in (10, 21):
        f.v(x, 15, 25, STEEL[5])
    for y in (15, 25):
        f.h(y, 10, 21, STEEL[5])
    for x in (11, 20):
        f.put(x, 19, STEEL[4])
        f.put(x, 22, STEEL[4])
    f.pts(STEEL[2], (10, 15), (21, 15), (10, 25), (21, 25))
    f.box(15, 25, 16, 25, LAMP_ON[1])            # amber beacon
    if loaded:
        f.box(6, 1, 25, 9, WOOD[2])              # a crate: boards, a frame and corner braces
        for y in (3, 6):
            f.h(y, 7, 24, WOOD[3])
        for x in range(6, 26):
            if noise(x, 0, 3) < 60:
                f.v(x, 2, 8, WOOD[1])
        f.h(1, 6, 25, WOOD[0])
        f.h(9, 6, 25, WOOD[5])
        f.v(6, 2, 8, WOOD[1])
        f.v(25, 2, 8, WOOD[4])
        for x in (12, 19):
            f.v(x, 2, 8, WOOD[4])
            f.v(x + 1, 2, 8, WOOD[1])
        f.pts(OUTLINE, (7, 2), (24, 2), (7, 8), (24, 8))          # nail heads
        for x in range(6, 26):                   # the pallet's deck boards under it
            f.put(x, 10, WOOD[6] if x % 4 == 3 else WOOD[4])
    return f.outline().turn(d)


# ------------------------------------------------------------------ crane --

def lattice(f, x0, x1, y, shade=0):
    """A truss four pixels deep: chords with a zigzag between; the gaps stay clear."""
    f.h(y, x0, x1, YEL[1 + shade])
    f.h(y + 3, x0, x1, YEL[3])
    for x in range(x0, x1 + 1):
        f.put(x, y + (1, 2, 2, 1)[x % 4], YEL[2 + shade])


def leg(f, x, y0, y1):
    f.box(x, y0, x + 2, y1, YEL[2])
    f.v(x, y0, y1, YEL[1])
    f.v(x + 2, y0, y1, YEL[3])


def bogie(f, x0, x1):
    f.box(x0, 28, x1, 30, STEEL[5])
    f.h(28, x0, x1, STEEL[3])
    f.pts(STEEL[2], (x0 + 1, 30), (x1 - 1, 30))


def lamp(f, x, y, frame):
    """A 2x2 warning lamp: unlit, or frame 0 bright with a halo, 1 dim, 2 dark."""
    if frame is None or frame == 2:
        f.box(x, y, x + 1, y + 1, LAMP_OFF)
        return
    f.box(x, y, x + 1, y + 1, LAMP_ON[frame])
    if frame == 0:
        f.put(x, y, (255, 244, 200))


def halo(f, x, y):
    for px, py in ((x - 1, y), (x - 1, y + 1), (x + 2, y), (x + 2, y + 1), (x, y - 1), (x + 1, y - 1),
                   (x, y + 2), (x + 1, y + 2)):
        f.glow(px, py, LAMP_ON[0], 150)


def cable(f, x, y0, y1, frame):
    for y in range(y0, y1 + 1):
        if frame is None:
            f.put(x, y, STEEL[4])
        else:
            f.put(x, y, STEEL[2] if (y - frame) % 3 == 0 else STEEL[5])


def dip(frame):
    return 0 if frame is None else (0, 1, 2)[frame] % 2 + (frame == 2)   # 0, 1, 1


def crane_side(frame):
    """Boom reaching east."""
    f = Frame()
    sy = 19 + dip(frame)
    lattice(f, 1, 31, 4)
    for x in (4, 17):
        leg(f, x, 8, 24)
    for a, b in ((9, 16), (17, 24)):             # cross bracing between the legs
        f.line(7, a, 16, b - 1, YEL[3])
        f.line(16, a, 7, b - 1, YEL[3])
    f.h(16, 7, 16, YEL[2])
    f.box(3, 25, 20, 27, YEL[2])                 # sill beam with warning stripes
    f.h(25, 3, 20, YEL[1])
    f.h(27, 3, 20, YEL[3])
    for x in range(4, 20):
        if x % 4 < 2:
            f.put(x, 26, OUTLINE)
    bogie(f, 3, 8)
    bogie(f, 15, 20)
    f.box(2, 0, 10, 3, STEEL[3])                 # machinery house
    f.h(0, 2, 10, STEEL[1])
    f.h(2, 4, 5, GLASS[1])
    f.v(8, 1, 2, STEEL[5])
    lamp(f, 12, 2, frame)
    f.box(21, 8, 27, 9, STEEL[4])                # trolley, cab hung below it
    f.h(8, 21, 27, STEEL[3])
    f.box(21, 10, 24, 13, STEEL[2])
    f.h(13, 21, 24, STEEL[4])
    f.box(23, 11, 24, 12, GLASS[0])
    f.put(24, 12, GLASS[1])
    cable(f, 25, 10, sy - 3, frame)
    cable(f, 27, 10, sy - 3, frame)
    f.box(25, sy - 2, 27, sy - 1, STEEL[3])      # headblock and the spreader end on
    f.box(23, sy, 29, sy + 2, YEL[2])
    f.h(sy, 23, 29, YEL[0])
    f.h(sy + 2, 23, 29, YEL[3])
    f.pts(STEEL[5], (23, sy + 3), (29, sy + 3))
    f.outline()
    if frame == 0:
        halo(f, 12, 2)
    return f


def crane_front(back, frame):
    """Boom reaching towards the viewer (SOUTH), or away with the machinery house in front (NORTH)."""
    f = Frame()
    sy = 20 + dip(frame)
    for x in (3, 26):
        leg(f, x, 10, 24)
        f.box(x - 1, 25, x + 3, 27, YEL[2])
        f.h(25, x - 1, x + 3, YEL[1])
        f.pts(OUTLINE, (x, 26), (x + 2, 26))
        bogie(f, x - 1, x + 3)
    f.line(6, 16, 11, 11, YEL[3])                # knee braces
    f.line(25, 16, 20, 11, YEL[3])
    lattice(f, 2, 29, 6)
    cable(f, 12, 10, sy - 3, frame)
    cable(f, 19, 10, sy - 3, frame)
    f.box(13, sy - 2, 18, sy - 1, STEEL[3])      # headblock
    f.h(sy - 2, 13, 18, STEEL[2])
    f.box(6, sy, 25, sy + 2, YEL[2])             # the spreader, long way on
    f.h(sy, 6, 25, YEL[0])
    f.h(sy + 2, 6, 25, YEL[3])
    f.pts(OUTLINE, (10, sy + 1), (15, sy + 1), (16, sy + 1), (21, sy + 1))
    f.pts(STEEL[5], (6, sy + 3), (7, sy + 3), (24, sy + 3), (25, sy + 3))
    if back:
        f.box(10, 2, 21, 9, STEEL[3])            # machinery house, its door and louvres
        f.h(2, 10, 21, STEEL[1])
        f.v(21, 3, 9, STEEL[4])
        f.box(14, 4, 17, 9, STEEL[4])
        f.put(16, 7, STEEL[1])
        for y in (4, 6):
            f.h(y, 11, 12, STEEL[5])
            f.h(y, 19, 20, STEEL[5])
        f.box(12, 10, 19, 12, STEEL[5])          # counterweight
        f.h(10, 12, 19, STEEL[4])
        for y in range(11, 24, 2):               # ladder up the leg
            f.h(y, 26, 28, STEEL[4])
    else:
        f.box(12, 2, 19, 6, STEEL[5])            # the boom truss end on
        f.box(12, 2, 19, 2, YEL[1])
        f.v(12, 3, 6, YEL[2])
        f.v(19, 3, 6, YEL[3])
        f.line(13, 3, 18, 6, YEL[3])
        f.line(18, 3, 13, 6, YEL[3])
        f.h(6, 12, 19, YEL[3])
        f.box(11, 10, 20, 14, STEEL[2])          # trolley and cab, windows forward
        f.h(10, 11, 20, STEEL[4])
        f.h(14, 11, 20, STEEL[4])
        f.box(13, 11, 18, 12, GLASS[0])
        f.h(12, 13, 18, GLASS[1])
        f.v(15, 11, 12, STEEL[4])
    lamp(f, 15, 0, frame)
    f.outline()
    if frame == 0:
        halo(f, 15, 0)
    return f


def crane(d, frame=None):
    if d == 'S':
        return crane_front(False, frame)
    if d == 'N':
        return crane_front(True, frame)
    f = crane_side(frame)
    return f if d == 'E' else f.mirror()


def all_states():
    """[(name, frames[frame][dir], delay)]"""
    def row(draw, *a):
        return [draw(d, *a).image() for d in DIRS]
    return [
        ('shipping_container', [row(container)], 0),
        ('shipping_container_open', [row(container, True)], 0),
        ('forklift', [row(forklift)], 0),
        ('forklift_loaded', [row(forklift, True)], 0),
        ('container_crane', [row(crane)], 0),
        ('container_crane_on', [row(crane, fr) for fr in range(FRAMES)], DELAY),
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
