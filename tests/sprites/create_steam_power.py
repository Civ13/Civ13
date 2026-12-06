"""Hand-placed sprites for steam power plant machines:

  icons/obj/steam_power.dmi (32x32, one direction per state).

      firetube_boiler           a horizontal riveted iron shell (Lancashire /
                                Cornish style) on a brick seating: firedoor,
                                pressure gauge and water glass on the front
                                end, a steam dome and a lever safety valve on
                                top, a flanged pipe stub at the far end. Cold.
      firetube_boiler_on        3 frames, delay 2: fire behind the firedoor
                                with a warm glow around it and a white steam
                                wisp from the safety valve.
      firetube_boiler_cracked   the shell split by a dark jagged tear, scorched
                                with soot, gauge dead, no steam.
      watertube_boiler          a taller brick-and-steel casing with a
                                horizontal steam drum on top (gauge on the
                                drum) and the inclined tube bank showing
                                through an open panel. Cold.
      watertube_boiler_on       3 frames, delay 2: glow behind the tube bank
                                and a steam wisp from the drum valve.
      watertube_boiler_cracked  burst tubes, a split drum, soot.
      condenser                 a squat upright tank of cooling tubes (the
                                tube plate shows on top) with a flanged inlet
                                and outlet and a small water tap, steel grey
                                with a bluish wet sheen.

Every pixel is placed by this script from the fixed palettes below (Pillow
only); no external or generated artwork. The iron greys are those of the iron
furnace in icons/obj/engines32.dmi and the pipes in icons/obj/machines/pipes.dmi,
the brick is the dark red of the steam engine's flywheel there, so the boilers
stand beside the existing furnace, engine and pipework. Light comes from the
upper left; each machine gets the same near-black outline as its neighbours.

Run with Pillow to reproduce the sheet:

    python3 tests/sprites/create_steam_power.py [--out icons/obj/steam_power.dmi]
        [--check] [--preview <png>]

`--check` verifies the sheet at --out matches. Released under Civ13 AGPL-3.0.
"""
import io
import math
import sys
from pathlib import Path
from PIL import Image, ImageDraw, PngImagePlugin

ROOT = Path(__file__).resolve().parents[2]
DEFAULT_OUT = Path('icons/obj/steam_power.dmi')

SIZE = 32
FRAMES = 3
DELAY = 2

# furnace / pipe iron, light to dark
IRON = [(112, 112, 112), (95, 95, 95), (81, 81, 81), (69, 69, 69), (60, 60, 60), (49, 49, 49), (40, 40, 40),
        (28, 28, 28)]
OUTLINE = (21, 21, 21)
# the furnace's warm cast plates
PLATE = [(98, 91, 80), (81, 75, 66), (72, 67, 60), (56, 54, 54), (40, 37, 34)]
# firebrick (the steam engine's dark red, with two lighter faces)
BRICK = [(124, 60, 40), (98, 44, 28), (80, 34, 21), (66, 27, 17), (49, 20, 13)]
MORTAR = (58, 44, 38)
BRASS = [(214, 182, 96), (160, 128, 58), (104, 84, 44)]
DIAL = [(226, 226, 214), (150, 150, 142)]
GLASS = [(170, 208, 220), (96, 142, 164)]
HOLE = (14, 12, 12)
FIRE = [(255, 226, 110), (250, 160, 40), (214, 86, 22), (132, 40, 14)]
GLOW = (246, 132, 36)
SOOT = (12, 11, 11)
TORN = (156, 156, 152)                             # bright torn metal at a split
# condenser shell: steel with a blue cast
WETSTEEL = [(150, 166, 182), (118, 132, 148), (94, 106, 122), (74, 84, 98), (58, 66, 78), (44, 50, 60),
            (31, 35, 43)]
SHEEN = (176, 206, 226)
WATER = [(140, 196, 228), (78, 140, 190)]


def noise(x, y, seed=0):
    """A fixed pseudo-random number 0..255, the same on every run."""
    v = ((x * 73856093) ^ (y * 19349663) ^ (seed * 2654435761)) & 0xffffffff
    v = ((v ^ (v >> 13)) * 1274126177) & 0xffffffff
    return ((v ^ (v >> 16)) >> 4) & 255


def step(ramp, i):
    return ramp[max(0, min(len(ramp) - 1, int(i)))]


def mix(a, b, t):
    return tuple(int(round(a[i] + (b[i] - a[i]) * t)) for i in range(3))


class Tile(object):
    """A 32x32 canvas of opaque pixels; soft effects are laid on afterwards."""

    def __init__(self):
        self.im = Image.new('RGBA', (SIZE, SIZE))
        self.px = self.im.load()

    def put(self, x, y, col, alpha=255):
        if 0 <= x < SIZE and 0 <= y < SIZE:
            self.px[x, y] = tuple(col) + (alpha,)

    def get(self, x, y):
        if 0 <= x < SIZE and 0 <= y < SIZE and self.px[x, y][3]:
            return self.px[x, y][:3]
        return None

    def rect(self, x0, y0, x1, y1, col):
        for y in range(y0, y1 + 1):
            for x in range(x0, x1 + 1):
                self.put(x, y, col)

    def tint(self, x, y, col, t):
        """Shift an existing pixel toward a colour; clear pixels stay clear."""
        old = self.get(x, y)
        if old is not None:
            self.put(x, y, mix(old, col, t))

    def outline(self):
        """Ring the drawn shape with the near-black edge the other machines have."""
        edge = []
        for y in range(SIZE):
            for x in range(SIZE):
                if self.px[x, y][3]:
                    continue
                if any(self.get(x + dx, y + dy) is not None for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1))):
                    edge.append((x, y))
        for x, y in edge:
            self.put(x, y, OUTLINE)

    def veil(self, x, y, col, alpha):
        """Lay a translucent pixel over whatever is there (steam)."""
        if not (0 <= x < SIZE and 0 <= y < SIZE):
            return
        old = self.px[x, y]
        if old[3] == 255:
            self.put(x, y, mix(old[:3], col, alpha / 255.0))
        elif alpha > old[3]:
            self.put(x, y, col, alpha)


# ------------------------------------------------------------ shared parts --

def bricks(t, x0, y0, x1, y1, seed=0):
    """Courses two pixels high, joints staggered, lit on the top edge."""
    for y in range(y0, y1 + 1):
        course = (y - y0) // 2
        upper = (y - y0) % 2 == 0
        for x in range(x0, x1 + 1):
            joint = (x - x0 + course * 3) % 5 == 0
            tone = 2 + (noise((x - x0 + course * 3) // 5, course, 20 + seed) % 3 == 0)
            if joint:
                col = MORTAR
            else:
                col = step(BRICK, tone - 1 if upper else tone + 1)
            t.put(x, y, col)


def shell(t, x0, y0, x1, y1, ramp, bands=(), cap=True):
    """A horizontal cylinder seen from the side: bright below the top, dark underneath."""
    h = y1 - y0 + 1
    for y in range(y0, y1 + 1):
        f = (y - y0 + 0.5) / h                       # 0 top .. 1 bottom
        if f < 0.10:
            s = 4
        elif f < 0.20:
            s = 2
        elif f < 0.36:
            s = 0
        elif f < 0.50:
            s = 1
        elif f < 0.64:
            s = 2
        elif f < 0.76:
            s = 3
        elif f < 0.88:
            s = 5
        else:
            s = 6
        for x in range(x0, x1 + 1):
            if cap:                                  # the dished far end
                inset = x1 - x
                edge = min(y - y0, y1 - y)
                if inset + edge < 2:
                    continue
            k = s
            if x in bands:
                k = s + 2                            # a lap seam
            elif (x + 1) in bands and (y - y0) % 2 == 1:
                k = s - 2 if s > 1 else s + 2        # its rivet heads
            t.put(x, y, step(ramp, k))


def end_face(t, cx, cy, rx, ry, ramp):
    """The flat front end of a shell, turned a little toward the viewer."""
    for y in range(int(cy - ry) - 1, int(cy + ry) + 2):
        for x in range(int(cx - rx) - 1, int(cx + rx) + 2):
            fx, fy = (x + 0.5 - cx) / rx, (y + 0.5 - cy) / ry
            r = math.hypot(fx, fy)
            if r > 1.0:
                continue
            if r > 0.78:
                col = step(ramp, 1 if (fx + fy) < -0.35 else 6 if (fx + fy) > 0.55 else 3)
            else:
                col = step(ramp, 4)
            t.put(x, y, col)


def gauge(t, x, y, dead=False):
    """A brass-cased dial three pixels across."""
    for dx, dy in ((0, 0), (1, 0), (2, 0), (0, 1), (2, 1), (0, 2), (1, 2), (2, 2)):
        t.put(x + dx, y + dy, step(BRASS, 0 if dx + dy < 2 else 1 if dx + dy < 4 else 2))
    t.put(x + 1, y + 1, IRON[7] if dead else DIAL[0])
    if not dead:
        t.put(x + 1, y, DIAL[1])


def pipe_stub(t, x0, y0, x1, y1, flange_x):
    """A short horizontal pipe with a bolted flange."""
    h = y1 - y0 + 1
    for y in range(y0, y1 + 1):
        s = (1, 0, 2, 4, 5, 6)[min(5, int((y - y0) * 6.0 / h + 0.5))] if h > 2 else (1, 4)[y - y0]
        for x in range(x0, x1 + 1):
            t.put(x, y, step(IRON, s + 1))
    for y in range(y0 - 1, y1 + 2):
        t.put(flange_x, y, step(IRON, 0 if y <= y0 else 2 if y < y1 else 5))


def safety_valve(t, x, y):
    """A brass valve body at (x, y..y+2) under a weighted lever."""
    t.put(x, y + 1, BRASS[0])
    t.put(x + 1, y + 1, BRASS[1])
    t.put(x, y + 2, BRASS[1])
    t.put(x + 1, y + 2, BRASS[2])
    for dx in range(-1, 5):
        t.put(x + dx, y, step(IRON, 1 if dx < 3 else 3))
    t.put(x + 4, y + 1, IRON[4])                     # the weight
    t.put(x + 3, y + 1, IRON[2])


WISPS = (
    # (dx, dy, alpha) from the valve seat, one list per frame, rising and thinning
    ((0, -1, 210), (0, -2, 170), (1, -2, 120), (1, -3, 110), (0, -3, 70), (1, -4, 60)),
    ((0, -1, 190), (1, -1, 110), (1, -2, 180), (1, -3, 130), (2, -3, 90), (2, -4, 80), (1, -4, 50)),
    ((0, -1, 170), (0, -2, 190), (-1, -2, 80), (0, -3, 140), (1, -3, 100), (1, -4, 90), (2, -4, 45)),
)


def wisp(t, x, y, frame):
    for dx, dy, a in WISPS[frame]:
        t.veil(x + dx, y + dy, (244, 246, 246), a)


def glow(t, cx, cy, radius, strength, skip=()):
    """Warm firelight on the metal and brick around an opening."""
    for y in range(SIZE):
        for x in range(SIZE):
            if (x, y) in skip:
                continue
            r = math.hypot(x + 0.5 - cx, y + 0.5 - cy)
            if r < radius and t.get(x, y) not in (None, OUTLINE):
                t.tint(x, y, GLOW, strength * (1.0 - r / radius))


def flames(t, x0, y0, x1, y1, frame, seed):
    """Fire filling an opening: white-yellow at the bed, red tongues above."""
    h = y1 - y0 + 1
    for y in range(y0, y1 + 1):
        for x in range(x0, x1 + 1):
            up = (y1 - y) / float(h)
            n = noise(x + frame * 7, y - frame * 3, seed) / 255.0
            v = up * 2.6 + n * 1.8 - 0.5
            t.put(x, y, step(FIRE, v))


def soot(t, cx, cy, radius, seed, strength=0.62):
    for y in range(SIZE):
        for x in range(SIZE):
            r = math.hypot((x + 0.5 - cx), (y + 0.5 - cy) * 0.8)
            if r < radius and t.get(x, y) is not None:
                n = noise(x, y, seed) / 255.0
                k = (1.0 - r / radius) * (0.6 + n * 0.7)
                t.tint(x, y, SOOT, min(0.85, strength * k * 1.6))


def tear(t, points, lip):
    """A jagged split: black through the metal, a bright torn lip on its lit side."""
    cells = []
    for (xa, ya), (xb, yb) in zip(points, points[1:]):
        n = max(abs(xb - xa), abs(yb - ya), 1)
        for i in range(n + 1):
            cells.append((int(round(xa + (xb - xa) * i / float(n))), int(round(ya + (yb - ya) * i / float(n)))))
    cells = list(dict.fromkeys(cells))
    for i, (x, y) in enumerate(cells):
        if (x - 1, y) not in cells and t.get(x - 1, y) is not None and i % 3 != 2:
            t.put(x - 1, y, lip)
    for i, (x, y) in enumerate(cells):
        t.put(x, y, HOLE)
        if 1 < i < len(cells) - 2 and i % 2 == 0:
            t.put(x + 1, y, HOLE)                    # the split gapes in the middle


# ---------------------------------------------------------------- firetube --

FT_DOOR = (5, 15, 8, 19)                             # the firedoor opening
FT_VALVE = (22, 5)


def firetube(mode='cold', frame=0):
    t = Tile()
    # brick seating, the shell sunk into it
    bricks(t, 4, 21, 28, 29)
    for x in range(4, 29):                           # a lit coping course
        t.tint(x, 21, BRICK[0], 0.35)
    t.rect(11, 26, 14, 29, HOLE)                     # ash pit arch
    t.put(11, 26, BRICK[4])
    t.put(14, 26, BRICK[4])
    # the shell and its rivet seams
    shell(t, 7, 8, 27, 21, IRON, bands=(13, 20, 26))
    for x in range(8, 27, 2):                        # the long seam
        if x not in (12, 13, 20, 26):
            t.put(x, 15, IRON[1])
    # front end with the firedoor, gauge and water glass
    end_face(t, 7.0, 15.0, 4.0, 7.0, PLATE)
    x0, y0, x1, y1 = FT_DOOR
    t.rect(x0 - 1, y0 - 1, x1 + 1, y1 + 1, PLATE[4])
    t.put(x0 - 1, y0 - 1, PLATE[2])
    t.put(x1 + 1, y0 - 1, PLATE[2])
    for x in range(x0, x1 + 1):
        t.put(x, y0 - 1, PLATE[0])                   # the door frame catches the light
    t.rect(x0, y0, x1, y1, HOLE)
    if mode == 'on':
        flames(t, x0, y0, x1, y1, frame, 31)
    else:
        for x in range(x0, x1 + 1):                  # cold grate bars
            t.put(x, y1 - 1, IRON[6])
    gauge(t, 5, 10, dead=(mode == 'cracked'))
    for y in range(10, 14):                          # water glass between brass cocks
        t.put(9, y, GLASS[0] if y < 12 else GLASS[1])
    t.put(9, 9, BRASS[1])
    t.put(9, 14, BRASS[2])
    if mode == 'cracked':
        t.put(9, 11, HOLE)
        t.put(9, 12, IRON[5])
    # steam dome
    for y in range(3, 9):
        for x in range(14, 20):
            if y == 3 and x in (14, 19):
                continue
            s = (1, 0, 1, 2, 4, 5)[x - 14] + (y == 3)
            t.put(x, y, step(IRON, s))
    for x in range(13, 21):                          # its riveted base ring
        t.put(x, 8, step(IRON, 1 if x % 2 else 3))
    t.put(16, 2, BRASS[1])                           # a brass finial
    t.put(17, 2, BRASS[2])
    safety_valve(t, FT_VALVE[0], FT_VALVE[1])
    pipe_stub(t, 28, 12, 29, 15, 30)
    if mode == 'cracked':
        soot(t, 17.5, 14.5, 8.5, 41, 0.4)
        soot(t, 17.0, 6.0, 4.0, 42, 0.3)
        tear(t, ((15, 9), (17, 11), (16, 13), (19, 15), (18, 17), (20, 19), (19, 21)), TORN)
        t.put(21, 14, HOLE)                          # a side branch of the split
        t.put(22, 13, HOLE)
        t.put(14, 17, HOLE)
        t.put(13, 18, HOLE)
    t.outline()
    if mode == 'on':
        cx, cy = (x0 + x1 + 1) / 2.0, (y0 + y1 + 1) / 2.0
        door = set((x, y) for x in range(x0, x1 + 1) for y in range(y0, y1 + 1))
        glow(t, cx, cy, 6.5 - (frame == 1), 0.62 if frame != 1 else 0.5, skip=door)
        wisp(t, FT_VALVE[0], FT_VALVE[1] + 1, frame)
    return t.im


# --------------------------------------------------------------- watertube --

WT_PANEL = (10, 17, 20, 26)
WT_VALVE = (18, 3)


def tube_bank(t, mode, frame):
    x0, y0, x1, y1 = WT_PANEL
    t.rect(x0, y0, x1, y1, HOLE)
    if mode == 'on':                                 # the furnace glowing behind the bank
        for y in range(y0, y1 + 1):
            for x in range(x0, x1 + 1):
                depth = (y - y0) / float(y1 - y0)
                n = noise(x + frame * 5, y - frame * 2, 33) / 255.0
                v = depth * 1.15 + n * 0.5
                if v > 1.25:
                    col = FIRE[0]
                elif v > 0.95:
                    col = FIRE[1]
                elif v > 0.62:
                    col = FIRE[2]
                elif v > 0.34:
                    col = FIRE[3]
                else:
                    col = mix(HOLE, FIRE[3], 0.45)
                t.put(x, y, col)
    burst = {(14, 0), (15, 0), (16, 1), (17, 1), (18, 1), (12, 2), (13, 2), (15, 3), (18, 2), (19, 2)}
    for k in range(4):                               # the tubes climb to the right
        for x in range(x0 + 1, x1):
            y = y0 + 5 + k * 3 - (x - x0) // 2
            if not y0 <= y <= y1:
                continue
            if mode == 'cracked' and (x, k) in burst:
                continue
            if mode == 'on':                         # dark bars against the fire
                t.put(x, y, (46, 30, 24) if (x - x0) % 2 else (64, 38, 26))
                continue
            t.put(x, y, IRON[0] if (x - x0) % 2 else IRON[2])
            if y + 1 <= y1 and t.get(x, y + 1) == HOLE:
                t.put(x, y + 1, IRON[4])
    if mode == 'cracked':                            # torn tube ends curl away
        for x, y, c in ((14, 19, 1), (16, 23, 1), (18, 22, 2), (13, 26, 2), (17, 25, 1)):
            t.put(x, y, step(IRON, c))
    for y in range(y0, y1 + 1):                      # the headers either side
        t.put(x0, y, step(IRON, 2 if y % 2 else 4))
        t.put(x1, y, step(IRON, 3 if y % 2 else 5))


def watertube(mode='cold', frame=0):
    t = Tile()
    # brick casing in a steel frame
    bricks(t, 3, 13, 28, 30, seed=1)
    for y in range(13, 31):                          # the right-hand side falls into shade
        for x in range(25, 29):
            t.tint(x, y, BRICK[4], 0.3)
    for y in range(13, 31):                          # corner buckstays
        t.put(3, y, IRON[1])
        t.put(4, y, IRON[4])
        t.put(27, y, IRON[3])
        t.put(28, y, IRON[6])
    for x in range(3, 29):                           # top and sill beams
        t.put(x, 13, IRON[2] if x % 4 else IRON[0])
        t.put(x, 14, IRON[5])
        t.put(x, 29, IRON[3] if x % 4 else IRON[1])
        t.put(x, 30, IRON[6])
    x0, y0, x1, y1 = WT_PANEL
    t.rect(x0 - 1, y0 - 1, x1 + 1, y1 + 1, PLATE[3])  # the panel frame
    for x in range(x0 - 1, x1 + 2):
        t.put(x, y0 - 1, PLATE[0])
    for y in range(y0, y1 + 2):
        t.put(x0 - 1, y, PLATE[1])
    tube_bank(t, mode, frame)
    # the swung-open panel door, edge on, at the right
    for y in range(y0 - 1, y1 + 2):
        t.put(x1 + 2, y, step(IRON, 1 if y < y0 + 2 else 2))
        t.put(x1 + 3, y, IRON[5])
    t.put(x1 + 2, y0 + 4, BRASS[1])
    # steam drum on top with its end cover, gauge and valve
    shell(t, 5, 5, 27, 12, IRON, bands=(14, 22))
    end_face(t, 5.0, 9.0, 2.5, 4.0, PLATE)
    t.put(4, 8, IRON[6])                             # manhole dog
    t.put(4, 9, IRON[6])
    gauge(t, 9, 7, dead=(mode == 'cracked'))
    t.put(WT_VALVE[0], WT_VALVE[1] + 1, BRASS[0])
    t.put(WT_VALVE[0] + 1, WT_VALVE[1] + 1, BRASS[2])
    t.put(WT_VALVE[0], WT_VALVE[1], BRASS[1])
    t.put(WT_VALVE[0] - 1, WT_VALVE[1], IRON[1])
    t.put(WT_VALVE[0] + 1, WT_VALVE[1], IRON[2])
    t.put(WT_VALVE[0] + 2, WT_VALVE[1], IRON[4])
    pipe_stub(t, 28, 7, 29, 9, 30)                   # steam outlet
    if mode == 'cracked':
        soot(t, 15.5, 14.5, 7.5, 43, 0.34)
        soot(t, 19.0, 8.0, 6.0, 44, 0.4)
        tear(t, ((17, 5), (19, 7), (18, 9), (20, 10), (19, 12)), TORN)
        t.put(21, 8, HOLE)
        for x, y in ((11, 13), (15, 14), (18, 13), (20, 14), (13, 14)):
            t.tint(x, y, SOOT, 0.7)
    t.outline()
    if mode == 'on':
        panel = set((x, y) for x in range(x0, x1 + 1) for y in range(y0, y1 + 1))
        glow(t, 15.5, 25.0, 10.0 - (frame == 1), 0.5 if frame != 1 else 0.4, skip=panel)
        wisp(t, WT_VALVE[0], WT_VALVE[1], frame)
    return t.im


# --------------------------------------------------------------- condenser --

CD_CX, CD_TOP, CD_BOT, CD_RX, CD_RY = 16.0, 9.5, 21.5, 9.0, 4.0


def condenser():
    t = Tile()
    # feet
    for x in (9, 10, 21, 22):
        t.rect(x, 25, x, 27, IRON[6])
    t.put(9, 27, IRON[4])
    t.put(21, 27, IRON[4])
    # flanged steam inlet (high, left) and outlet (low, right), and the water tap
    pipe_stub(t, 3, 12, 8, 15, 2)
    pipe_stub(t, 24, 16, 28, 19, 29)
    t.rect(4, 21, 8, 22, BRASS[1])
    t.put(4, 21, BRASS[0])
    t.put(5, 21, BRASS[0])
    t.put(4, 23, BRASS[2])
    t.put(5, 20, IRON[2])                            # tap handle
    t.put(6, 20, IRON[4])
    t.put(4, 25, WATER[0])                           # a drip
    t.put(4, 27, WATER[1])
    # the shell: an upright drum, lit from the left, hooped at the top and bottom
    for x in range(int(CD_CX - CD_RX), int(CD_CX + CD_RX)):
        nx = (x + 0.5 - CD_CX) / CD_RX
        e = CD_RY * math.sqrt(max(0.0, 1 - nx * nx))
        for y in range(SIZE):
            d = y + 0.5 - e                          # height along the wall, bent to the drum
            if not CD_TOP <= d < CD_BOT:
                continue
            if nx < -0.86:
                s = 3
            elif nx < -0.62:
                s = 1
            elif nx < -0.34:
                s = 0
            elif nx < -0.05:
                s = 1
            elif nx < 0.28:
                s = 2
            elif nx < 0.58:
                s = 3
            elif nx < 0.84:
                s = 4
            else:
                s = 5
            w = d - CD_TOP
            if w < 1 or 10 <= w < 11:
                s = max(0, s - 1)                    # hoop, top edge
            elif 1 <= w < 2 or w >= 11:
                s += 2                               # under a hoop
            elif int(w) % 2 == 0 and (x % 3 == 0):
                s += 1                               # the tube rows showing through the lagging
            col = step(WETSTEEL, s)
            if -0.6 < nx < -0.2 and 3 <= w < 9 and noise(x, int(w), 51) < 120:
                col = mix(col, SHEEN, 0.55)          # the wet sheen
            if 0.3 < nx < 0.45 and 4 <= w < 8:
                col = mix(col, SHEEN, 0.22)
            t.put(x, y, col)
    # the tube plate on top: a bolted ring round the tube ends
    for y in range(int(CD_TOP - CD_RY) - 1, int(CD_TOP + CD_RY) + 2):
        for x in range(int(CD_CX - CD_RX) - 1, int(CD_CX + CD_RX) + 1):
            fx, fy = (x + 0.5 - CD_CX) / CD_RX, (y + 0.5 - CD_TOP) / CD_RY
            r = math.hypot(fx, fy)
            if r > 1.0:
                continue
            if r > 0.80:
                col = step(WETSTEEL, 0 if fy < -0.1 else 2 if fx < 0.3 else 3)
                if (x + y) % 3 == 0:
                    col = step(WETSTEEL, 4)          # bolt heads
            elif (x + (y % 2)) % 2 == 0:
                col = (20, 26, 36)                   # a tube mouth
            else:
                col = step(WETSTEEL, 1 if fx + fy < 0 else 2)
            t.put(x, y, col)
    for x, y in ((11, 15), (12, 18), (10, 20), (18, 16)):   # beads of water on the shell
        t.put(x, y, SHEEN)
        t.tint(x, y + 1, WATER[1], 0.5)
    t.outline()
    return t.im


# ------------------------------------------------------------------- sheet --

def all_states():
    """[(name, frames, delay)]"""
    return [
        ('firetube_boiler', [firetube()], 0),
        ('firetube_boiler_on', [firetube('on', f) for f in range(FRAMES)], DELAY),
        ('firetube_boiler_cracked', [firetube('cracked')], 0),
        ('watertube_boiler', [watertube()], 0),
        ('watertube_boiler_on', [watertube('on', f) for f in range(FRAMES)], DELAY),
        ('watertube_boiler_cracked', [watertube('cracked')], 0),
        ('condenser', [condenser()], 0),
    ]


def build(states):
    icons = [im for _, frames, _ in states for im in frames]
    cols = int(len(icons) ** 0.5 + 0.999)
    rows = (len(icons) + cols - 1) // cols
    sheet = Image.new('RGBA', (cols * SIZE, rows * SIZE))
    for i, im in enumerate(icons):
        sheet.paste(im, ((i % cols) * SIZE, (i // cols) * SIZE))
    text = '# BEGIN DMI\nversion = 4.0\n\twidth = %d\n\theight = %d\n' % (SIZE, SIZE)
    for name, frames, delay in states:
        text += 'state = "%s"\n\tdirs = 1\n\tframes = %d\n' % (name, len(frames))
        if len(frames) > 1:
            text += '\tdelay = %s\n' % ','.join(['%g' % delay] * len(frames))
    text += '# END DMI\n'
    return sheet, text


def encode(sheet, text):
    meta = PngImagePlugin.PngInfo()
    meta.add_text('Description', text, zip=True)
    buf = io.BytesIO()
    sheet.save(buf, format='PNG', pnginfo=meta, optimize=True)
    return buf.getvalue()


def write_dmi(path, sheet, text):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(encode(sheet, text))


def same(path, sheet, text):
    """Same metadata and pixels (the bytes can differ between Pillow/zlib builds)."""
    if not path.exists():
        return False
    old = Image.open(path)
    return old.info.get('Description') == text and old.size == sheet.size \
        and old.convert('RGBA').tobytes() == sheet.tobytes()


# ----------------------------------------------------------------- preview --

def preview(path, states, scale=4):
    floor = (104, 100, 92, 255)                      # a plain worn-floor backdrop
    pad, label_w, head = 8, 200, 18
    cell = SIZE * scale + pad
    width = label_w + FRAMES * cell + pad + SIZE + pad * 2
    out = Image.new('RGBA', (width, head + len(states) * cell + pad), (38, 40, 46, 255))
    draw = ImageDraw.Draw(out)
    draw.text((label_w + 4, 4), '4x, one cell per frame', fill=(220, 220, 220))
    draw.text((label_w + FRAMES * cell + 2, 4), '1x', fill=(220, 220, 220))
    y = head
    for name, frames, delay in states:
        label = name if len(frames) == 1 else '%s\n%d frames, delay %g' % (name, len(frames), delay)
        draw.text((6, y + cell // 2 - 12), label, fill=(235, 235, 235))
        for i, im in enumerate(frames):
            tile = Image.new('RGBA', (SIZE, SIZE), floor)
            tile.alpha_composite(im)
            out.paste(tile.resize((SIZE * scale,) * 2, Image.NEAREST), (label_w + i * cell, y))
        tile = Image.new('RGBA', (SIZE, SIZE), floor)
        tile.alpha_composite(frames[0])
        out.paste(tile, (label_w + FRAMES * cell + pad, y + (cell - SIZE) // 2))
        y += cell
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
        exact = out.read_bytes() == encode(sheet, text)
        print('%s matches%s' % (out, ' byte for byte' if exact else ' (pixels and metadata)'))
    else:
        write_dmi(out, sheet, text)
        print('wrote %s (%dx%d)' % (out, sheet.width, sheet.height))
    if '--preview' in argv:
        preview(arg(argv, '--preview', None), states)
        print('wrote preview %s' % arg(argv, '--preview', None))


if __name__ == '__main__':
    main(sys.argv[1:])
