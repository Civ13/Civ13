"""Hand-placed sprites for the station's thorium molten-salt reactor, its salt
canisters and the heat radiator wing:

  icons/obj/reactor_msr.dmi (32x32, one direction per state).

  Structures
      msr_reactor           a squat Hastelloy-grey reactor vessel standing in a
                            dark shielded cell (concrete side walls and lintel,
                            a black steel back wall, a steel drip pan for a
                            floor): a bolted lid, a round sight port, a green
                            canned pump motor on top, the salt loop running
                            from the pump round to the vessel's side with a
                            thin copper trace-heater wire wound round it, a
                            drain line with a blue freeze plug, a lamp box on
                            the left wall. Cold and filled: the sight port
                            shows dull salt, the lamps are dark.
      msr_reactor_on        3 frames, delay 3: a faint orange glow at the lid
                            seam, the girth seam and the sight port, the
                            trace wire warm, the upper (run) lamp green.
      msr_reactor_drained   the sight port dark, the trace wire cold, the lower
                            (drain) lamp blue.
      msr_reactor_frozen    a pale whitish-grey crust of frozen salt on the
                            pipes and lid, the sight port clouded, the lower
                            lamp a pale frost blue.
      msr_reactor_melted    the vessel cracked open and sooty, the pump motor
                            knocked over, the loop broken, greenish-white
                            frozen salt run down the wall and heaped in the
                            drip pan round the base.
      msr_reactor_entombed  the cell poured full: a grey concrete block with a
                            capped upper step and a yellow-black trefoil sign.
      heat_radiator         seen from above: a radiator wing panel, a flat
                            array of dark fins between two silver coolant
                            headers, a tie bar across the middle.
      heat_radiator_on      3 frames, delay 4: the fins glowing a dull red,
                            hottest by the inlet header.
      heat_radiator_damaged the panel holed and bent: fins missing, others
                            kinked, a puncture, the tie bar snapped, a header
                            dented.

  Items
      fuel_salt             a small upright steel canister of fuel salt with a
                            screw cap and a yellow band edged and marked in
                            magenta (the radiation sign's colours).
      fuel_salt_spent       the same, scorched and heat-stained, the band
                            faded.
      thorium_salt          a squat steel canister with a bail handle and a
                            green band (thorium fluoride salt).

Every pixel is placed by this script from the fixed palettes below (Pillow
only); no external or generated artwork. The drawing helpers, the iron,
concrete, steel and lamp colours and the sheet writer are copied from
tests/sprites/create_reactors.py, so the vessel stands beside the other
reactors. Light comes from the upper left; each object gets the same
near-black outline. The lamp box tells its states by place as well as colour:
the upper lamp is "running", the lower lamp "drained" or "frozen".

Run with Pillow to reproduce the sheet:

    python3 tests/sprites/create_reactor_msr.py [--out icons/obj/reactor_msr.dmi]
        [--check] [--preview <png>]

`--check` rebuilds the sheet in memory and verifies the one at --out matches
(exit 1 if not). Released under Civ13 AGPL-3.0.
"""
import io
import math
import sys
from pathlib import Path
from PIL import Image, ImageDraw, PngImagePlugin

ROOT = Path(__file__).resolve().parents[2]
DEFAULT_OUT = ROOT / 'icons/obj/reactor_msr.dmi'

SIZE = 32
FRAMES = 3
DELAY = 3
RADIATOR_DELAY = 4

# ---- copied from create_reactors.py ----
IRON = [(112, 112, 112), (95, 95, 95), (81, 81, 81), (69, 69, 69), (60, 60, 60), (49, 49, 49), (40, 40, 40),
        (28, 28, 28)]
OUTLINE = (21, 21, 21)
PLATE = [(98, 91, 80), (81, 75, 66), (72, 67, 60), (56, 54, 54), (40, 37, 34)]
BRASS = [(214, 182, 96), (160, 128, 58), (104, 84, 44)]
HOLE = (14, 12, 12)
FIRE = [(255, 226, 110), (250, 160, 40), (214, 86, 22), (132, 40, 14)]
GLOW = (246, 132, 36)
SOOT = (12, 11, 11)
CONC = [(172, 171, 169), (160, 160, 160), (142, 139, 138), (126, 124, 122), (109, 108, 107), (86, 84, 79),
        (64, 62, 59)]
STEEL = [(206, 210, 214), (176, 182, 188), (146, 152, 160), (118, 124, 132), (92, 98, 106), (68, 72, 80),
         (46, 50, 56)]
SPENT = [(150, 146, 150), (124, 118, 122), (100, 94, 100), (80, 74, 82), (62, 58, 66), (46, 42, 50),
         (32, 30, 36)]
GRAPHITE = [(74, 76, 80), (58, 60, 64), (44, 46, 50), (32, 33, 37)]
YELLOW = [(255, 232, 92), (240, 204, 40), (206, 164, 22), (160, 122, 16), (112, 84, 14)]
SIGN_Y = (238, 200, 36)
SIGN_K = (22, 20, 16)
GREEN = [(66, 98, 74), (51, 77, 58), (43, 66, 49), (37, 56, 44), (32, 47, 35), (24, 35, 27)]
LAMP_ON = (96, 236, 104)
LAMP_OFF = (28, 60, 34)
# ---- new for this sheet ----
# Hastelloy: a nickel alloy, a touch warmer and duller than the stainless ramp
HAST = [(196, 196, 186), (168, 168, 160), (142, 143, 137), (116, 117, 113), (92, 93, 92), (68, 69, 71),
        (48, 49, 53)]
CELL = [(44, 45, 50), (36, 37, 41), (29, 30, 33), (23, 23, 26)]     # the black steel back wall
COPPER_COLD, COPPER, COPPER_HOT = (124, 82, 58), (176, 104, 58), (255, 176, 84)
SALT_COLD = (126, 116, 74)                           # solid fuel salt behind the sight port
# frozen salt: greenish white
SALT = [(232, 242, 220), (204, 222, 192), (170, 194, 162), (132, 158, 130), (98, 122, 102)]
FROST = [(236, 239, 240), (210, 216, 220), (180, 190, 198), (148, 160, 170)]
BLUE_ON, BLUE_OFF = (72, 138, 255), (26, 40, 76)
FROST_LAMP = (178, 226, 255)
PLUG = [(120, 168, 214), (78, 122, 176), (50, 82, 128)]
MAGENTA = [(226, 64, 168), (184, 40, 132), (132, 28, 96)]
BAND_GREEN = [(132, 208, 104), (92, 172, 76), (64, 132, 56), (44, 96, 42), (30, 66, 32)]
DULL_RED, HOT_RED = (132, 34, 26), (190, 66, 36)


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

    def clear(self, x, y):
        if 0 <= x < SIZE and 0 <= y < SIZE:
            self.px[x, y] = (0, 0, 0, 0)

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

    def outline(self, col=OUTLINE):
        """Ring the drawn shape with the near-black edge the other machines have."""
        edge = []
        for y in range(SIZE):
            for x in range(SIZE):
                if self.px[x, y][3]:
                    continue
                if any(self.get(x + dx, y + dy) is not None for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1))):
                    edge.append((x, y))
        for x, y in edge:
            self.put(x, y, col)
        return edge


def concrete(t, x0, y0, x1, y1, base, seed, lifts=0):
    """A cast concrete face: weathered, lit on its left arris, lift lines of the pour."""
    for y in range(y0, y1 + 1):
        for x in range(x0, x1 + 1):
            s = base
            if x == x0:
                s -= 1
            elif x == x1:
                s += 1
            col = step(CONC, s)
            n = noise(x, y, seed)
            if n < 40:
                col = mix(col, CONC[6], 0.16)
            elif n > 222:
                col = mix(col, CONC[0], 0.22)
            if lifts and (y - y0) % lifts == lifts - 1:
                col = mix(col, CONC[6], 0.18)
            t.put(x, y, col)


def round_shade(nx):
    """Shade index across an upright round body, -1 at its left edge to 1 at its right."""
    for limit, s in ((-0.84, 3), (-0.60, 1), (-0.28, 0), (0.02, 1), (0.34, 2), (0.62, 3), (0.84, 4)):
        if nx < limit:
            return s
    return 5


def drum(t, cx, rx, top, bot, ry, shade):
    """An upright cylinder wall; shade(nx, w, x) gives the colour w pixels below the top."""
    for x in range(int(math.floor(cx - rx)), int(math.ceil(cx + rx))):
        nx = (x + 0.5 - cx) / rx
        if abs(nx) > 1:
            continue
        e = ry * math.sqrt(max(0.0, 1 - nx * nx))
        for y in range(SIZE):
            d = y + 0.5 - e
            if top <= d < bot:
                t.put(x, y, shade(nx, d - top, x))


def disc(t, cx, cy, rx, ry, colour):
    """A filled ellipse; colour(fx, fy, r) with fx, fy in -1..1."""
    for y in range(int(math.floor(cy - ry)) - 1, int(math.ceil(cy + ry)) + 1):
        for x in range(int(math.floor(cx - rx)) - 1, int(math.ceil(cx + rx)) + 1):
            fx, fy = (x + 0.5 - cx) / rx, (y + 0.5 - cy) / ry
            r = math.hypot(fx, fy)
            if r <= 1.0:
                col = colour(fx, fy, r)
                if col is not None:
                    t.put(x, y, col)


TREFOIL_7 = ('.YYYYY.',
             'YKKYKKY',
             'YYKYKYY',
             'YYYKYYY',
             'YYYYYYY',
             'YYYKYYY',
             '.YKKKY.')
TREFOIL_5 = ('KKYKK',
             'YKYKY',
             'YYYYY',
             'YYKYY',
             'YKKKY')


def trefoil(t, x, y, big=True):
    """The yellow-black radiation sign: a hub and three blades."""
    for dy, row in enumerate(TREFOIL_7 if big else TREFOIL_5):
        for dx, c in enumerate(row):
            if c != '.':
                t.put(x + dx, y + dy, SIGN_Y if c == 'Y' else SIGN_K)


def glow(t, cx, cy, radius, strength, col=GLOW, skip=()):
    """Light thrown on the surfaces around a bright spot."""
    for y in range(SIZE):
        for x in range(SIZE):
            if (x, y) in skip:
                continue
            r = math.hypot(x + 0.5 - cx, y + 0.5 - cy)
            if r < radius and t.get(x, y) not in (None, OUTLINE):
                t.tint(x, y, col, strength * (1.0 - r / radius))


def soot(t, cx, cy, radius, seed, strength=0.5):
    for y in range(SIZE):
        for x in range(SIZE):
            r = math.hypot((x + 0.5 - cx), (y + 0.5 - cy) * 0.8)
            if r < radius and t.get(x, y) is not None:
                k = (1.0 - r / radius) * (0.6 + noise(x, y, seed) / 255.0 * 0.7)
                t.tint(x, y, SOOT, min(0.85, strength * k * 1.6))


def crack(t, points, wide=False):
    """A jagged dark crack with a pale broken lip on its lit side."""
    cells = []
    for (xa, ya), (xb, yb) in zip(points, points[1:]):
        n = max(abs(xb - xa), abs(yb - ya), 1)
        for i in range(n + 1):
            cells.append((int(round(xa + (xb - xa) * i / float(n))), int(round(ya + (yb - ya) * i / float(n)))))
    cells = list(dict.fromkeys(cells))
    for i, (x, y) in enumerate(cells):
        if (x - 1, y) not in cells and t.get(x - 1, y) is not None and i % 3 == 0:
            t.tint(x - 1, y, CONC[0], 0.5)
    for i, (x, y) in enumerate(cells):
        if t.get(x, y) is not None:
            t.put(x, y, HOLE)
            if wide and 1 < i < len(cells) - 2 and i % 2 == 0 and t.get(x + 1, y) is not None:
                t.put(x + 1, y, HOLE)


def stain(col, x, y, seed):
    """Heat stain and oxide bloom on a spent can."""
    n = noise(x, y, seed)
    if n > 185:
        return mix(col, (112, 78, 52), 0.5)
    if n < 56:
        return mix(col, (52, 62, 96), 0.5)
    return col


# ------------------------------------------------------------- the reactor --

V_CX, V_RX, V_TOP, V_BOT, V_RY = 13.0, 8.0, 13.0, 23.0, 3.0      # the vessel wall and its lid
PORT = (8, 19)                                       # top-left of the sight port's 4x4 rim
LAMP = (1, 11)                                       # the lamp box on the left shield wall
MOTOR_X0, MOTOR_X1, MOTOR_TOP, MOTOR_BOT = 10, 15, 4, 8
# the salt loop: (kind, fixed coordinate of its first row/column, from, to)
LOOP = (('h', 6, 16, 25), ('v', 24, 6, 20), ('h', 19, 21, 25))
DRAIN = ('h', 24, 20, 27)
PULSE = (0.55, 0.85, 0.68)                           # how bright the glow is in each frame


def pipe_cells(run):
    """[(x, y, lit)] for a two-pixel pipe run; lit marks its upper or left row."""
    kind, at, a, b = run
    out = []
    for i in range(a, b + 1):
        for k in (0, 1):
            out.append((i, at + k, k == 0) if kind == 'h' else (at + k, i, k == 0))
    return out


def pipe(t, run, heat, skip=()):
    """A lagged-bare Hastelloy pipe with the trace-heater wire wound round it."""
    kind, at, a, b = run
    wire = {'cold': COPPER_COLD, 'warm': COPPER, 'hot': COPPER_HOT}.get(heat)
    for x, y, lit in pipe_cells(run):
        if (x, y) in skip:
            continue
        t.put(x, y, HAST[1] if lit else HAST[4])
        i = x if kind == 'h' else y
        if wire and (i - a) % 3 == (0 if lit else 1):    # the wire crosses the pipe on a slant
            t.put(x, y, wire if lit else mix(wire, HAST[6], 0.35))


def cell(t, seed=5):
    """The shielded cell: concrete lintel and side walls, black steel back, the drip pan."""
    for y in range(4, 27):                           # the back wall
        for x in range(4, 28):
            s = 2 - (noise(x, y, seed) > 215) + (noise(x, y, seed + 1) < 30)
            if (x - 4) % 8 == 7:
                s -= 1                               # plate joints
            if y == 4:
                s = 3                                # the lintel's shadow
            t.put(x, y, step(CELL, s))
    concrete(t, 1, 1, 30, 3, 4, seed + 2)            # the lintel
    for x in range(1, 31):
        t.tint(x, 1, CONC[1], 0.5)
        t.tint(x, 3, CONC[6], 0.45)
    concrete(t, 1, 4, 3, 29, 4, seed + 3, lifts=6)   # the side walls
    concrete(t, 28, 4, 30, 29, 5, seed + 4, lifts=6)
    for y in range(4, 27):
        t.tint(4, y, SOOT, 0.35)                     # the left wall shades the cell behind it
    for x in range(4, 28):                           # the drip pan: a lit lip, a dished floor
        t.put(x, 27, IRON[1] if x < 20 else IRON[2])
        t.put(x, 28, IRON[4] if noise(x, 1, seed) > 50 else IRON[5])
        t.put(x, 29, IRON[6])
    t.put(4, 28, IRON[2])
    t.put(27, 28, IRON[6])


def lamps(t, run=False, low=None):
    """The lamp box: the run lamp over the drain lamp, a brass switch between."""
    x, y = LAMP
    t.rect(x, y, x + 2, y + 6, PLATE[2])
    for dx in range(3):
        t.put(x + dx, y, PLATE[0])
        t.put(x + dx, y + 6, PLATE[4])
    t.put(x + 1, y + 1, LAMP_ON if run else LAMP_OFF)
    t.put(x + 1, y + 3, BRASS[1])
    t.put(x + 1, y + 5, low if low else BLUE_OFF)
    if run:
        for dx, dy in ((1, 0), (-1, 0), (0, -1)):
            t.tint(x + 1 + dx, y + 1 + dy, LAMP_ON, 0.3)
    if low:
        for dx, dy in ((1, 0), (-1, 0), (0, 1)):
            t.tint(x + 1 + dx, y + 5 + dy, low, 0.3)


def motor(t, dx=0, lean=0):
    """The canned pump motor: a dark green finned can on a steel coupling."""
    for y in range(MOTOR_TOP, MOTOR_BOT + 1):
        shift = dx + (lean * (MOTOR_BOT - y)) // 2
        for i, x in enumerate(range(MOTOR_X0, MOTOR_X1 + 1)):
            s = (1, 0, 1, 2, 3, 4)[i]
            if y == MOTOR_TOP:
                s = max(0, s - 1)
            elif (y - MOTOR_TOP) % 2 == 0:
                s += 1                               # cooling fins
            t.put(x + shift, y, step(GREEN, s))
    t.put(MOTOR_X0 + 1 + dx + (lean * 3) // 2, MOTOR_TOP + 2, BRASS[0])      # the maker's plate


def vessel(t, port, seam=0.0):
    """The reactor vessel. port: 'salt', 'dark', 'frozen' or a 0..1 glow; seam: 0..1 glow at the seams."""

    def wall(nx, w, x):
        s = round_shade(nx) + 1
        if w < 3:                                    # the lid flange
            s = max(0, s - 1)
        col = step(HAST, min(6, s))
        if 3 <= w < 4 or 7 <= w < 8:                 # under the flange; the girth weld
            col = step(HAST, min(6, s + 2))
            if seam:
                col = mix(col, GLOW, seam * (0.75 if abs(nx) < 0.8 else 0.4))
        elif seam and (2 <= w < 3 or 4 <= w < 5 or 6 <= w < 7 or 8 <= w < 9):
            col = mix(col, GLOW, seam * 0.16)
        return col

    t.rect(6, 26, 19, 26, IRON[6])                   # the support skirt
    t.rect(7, 26, 9, 26, IRON[4])
    drum(t, V_CX, V_RX, V_TOP, V_BOT, V_RY, wall)

    def lid(fx, fy, r):
        if r > 0.78:
            return step(HAST, 1 if fy < -0.2 else 4 if fy > 0.45 else 2)
        return step(HAST, 0 if fy < -0.35 and fx < 0.2 else 1 if fx + fy < 0.75 else 2)

    disc(t, V_CX, V_TOP, V_RX, V_RY, lid)
    for x, y in ((7, 13), (18, 13), (10, 15), (15, 15)):
        t.put(x, y, HAST[4])                         # lid studs
    t.rect(11, 9, 14, 12, STEEL[3])                  # the pump shaft housing on the lid
    for y in range(9, 13):
        t.put(11, y, STEEL[1])
        t.put(12, y, STEEL[0])
        t.put(14, y, STEEL[5])
    px, py = PORT                                    # the sight port: a brass ring round the glass
    for dy in range(4):
        for dx in range(4):
            if (dx in (0, 3)) and (dy in (0, 3)):
                continue
            rim = dx in (0, 3) or dy in (0, 3)
            if rim:
                t.put(px + dx, py + dy, BRASS[1] if dx + dy < 3 else BRASS[2])
            elif port == 'salt':
                t.put(px + dx, py + dy, SALT_COLD if dx + dy < 4 else mix(SALT_COLD, HOLE, 0.45))
            elif port == 'dark':
                t.put(px + dx, py + dy, HOLE)
            elif port == 'frozen':
                t.put(px + dx, py + dy, FROST[1] if dx + dy < 4 else FROST[3])
            else:
                t.put(px + dx, py + dy, mix(FIRE[2], FIRE[0], port) if dx + dy < 4 else mix(FIRE[3], FIRE[1], port))
    if port == 'dark':
        t.put(px + 1, py + 1, (44, 48, 56))          # a glint on the empty glass


def freeze_plug(t, cold=False):
    """The freeze plug on the drain line: a short fan-cooled collar."""
    for i, x in enumerate((22, 23, 24)):
        t.put(x, 23, PLUG[0] if i < 2 else PLUG[1])
        t.put(x, 24, PLUG[0] if i == 0 else PLUG[1])
        t.put(x, 25, PLUG[1] if i < 2 else PLUG[2])
        t.put(x, 26, PLUG[2])
    if cold:
        t.put(22, 23, FROST[0])
        t.put(23, 23, FROST[0])


def frost(t):
    """A crust of frozen salt on the pipes, the lid and the motor's shoulders."""
    for run in LOOP + (DRAIN,):
        kind = run[0]
        for x, y, lit in pipe_cells(run):
            if t.get(x, y) in (None,) or (run is DRAIN and 22 <= x <= 24):
                continue
            n = noise(x, y, 77)
            if lit:
                t.put(x, y, FROST[0] if n > 70 else FROST[1])
            elif n > 110:
                t.put(x, y, FROST[2] if n > 180 else FROST[3])
            if kind == 'h' and not lit and n % 4 == 0 and t.get(x, y + 1) in CELL:
                t.put(x, y + 1, FROST[2])            # a drip frozen under the run
                if n % 8 == 0 and t.get(x, y + 2) in CELL:
                    t.put(x, y + 2, FROST[3])
    for x in range(6, 21):                           # rime on the lid and flange
        for y in range(10, 17):
            n = noise(x, y, 78)
            if t.get(x, y) in HAST and n > 150:
                t.tint(x, y, FROST[0], 0.55 if n > 205 else 0.3)
    for x in range(MOTOR_X0, MOTOR_X1 + 1):
        t.tint(x, MOTOR_TOP, FROST[0], 0.5 if noise(x, 0, 79) > 90 else 0.2)


def msr_reactor(mode='idle', frame=0):
    t = Tile()
    on, frozen, melted = mode == 'on', mode == 'frozen', mode == 'melted'
    k = PULSE[frame] if on else 0.0
    cell(t)
    heat = 'hot' if on and frame == 1 else 'warm' if on else 'cold'
    broken = set((x, y) for x in (24, 25) for y in range(11, 16)) if melted else ()
    for run in LOOP:
        pipe(t, run, heat, skip=broken)
    pipe(t, DRAIN, None)
    t.rect(26, 6, 26, 7, HAST[5])                    # the elbow's shaded end caps
    t.rect(24, 21, 25, 21, HAST[6])
    if melted:
        vessel(t, 'dark')
        motor(t, dx=3, lean=-1)                      # knocked off its coupling
    else:
        vessel(t, 'frozen' if frozen else 'dark' if mode == 'drained' else k if on else 'salt', seam=k * 0.6)
        motor(t)
    freeze_plug(t, cold=frozen or mode == 'drained')
    lamps(t, run=on, low=FROST_LAMP if frozen else BLUE_ON if mode == 'drained' else None)
    if on:
        px, py = PORT
        port = set((px + dx, py + dy) for dx in (1, 2) for dy in (1, 2))
        glow(t, px + 2.0, py + 2.0, 4.5, 0.5 * k, skip=port)
        for x in range(6, 21):                       # warm light on the lid under the motor
            t.tint(x, 10, GLOW, 0.10 * k)
    if frozen:
        frost(t)
    if melted:
        melt(t)
    t.outline()
    return t.im


def melt(t):
    """The wreck: cracks, soot, the loop's broken ends, frozen salt run down and heaped in the pan."""
    t.put(24, 10, HAST[5])                           # torn pipe ends
    t.put(25, 11, HAST[3])
    t.put(25, 16, HAST[2])
    t.put(24, 15, HAST[6])
    soot(t, 13.0, 11.0, 8.0, 91, 0.34)
    soot(t, 24.0, 13.0, 4.0, 92, 0.4)
    crack(t, ((11, 10), (12, 14), (14, 17), (12, 21), (13, 25)), wide=True)
    crack(t, ((17, 15), (18, 18), (17, 20), (19, 23)))
    crack(t, ((28, 6), (29, 10), (28, 13)))
    crack(t, ((6, 18), (8, 19)))
    for x, y0, y1 in ((13, 19, 26), (14, 20, 26), (12, 22, 26), (18, 21, 25), (11, 24, 26), (15, 23, 26)):
        for y in range(y0, y1 + 1):                  # salt run down from the cracks
            t.put(x, y, step(SALT, 0 if y == y0 else 1 + (noise(x, y, 93) > 150) + (y - y0 > 4)))
    for y in range(16, 20):                          # a frozen dribble from the broken loop
        t.put(24, y, step(SALT, 1 + (y > 17)))
    t.put(24, 16, SALT[0])
    for x in range(4, 28):                           # the heap in the drip pan
        d = abs(x - 13.5)
        h = 1 + (d < 9) + (d < 5 and noise(x, 0, 94) > 60) + (noise(x, 2, 94) > 200)
        if x in (4, 27):
            h = 1
        for i in range(h):
            y = 28 - i
            s = 0 if i == h - 1 else 1 + (noise(x, y, 95) > 140)
            if i == 0:
                s = 3 if noise(x, y, 96) > 90 else 2
            t.put(x, y, step(SALT, s))
    for x, y in ((6, 26), (21, 26), (23, 27), (9, 25), (20, 25)):
        t.put(x, y, SALT[1])                         # splashes
    for x, y in ((8, 28), (16, 28), (22, 28), (12, 27)):
        t.put(x, y, SALT[4])                         # shadows between the lumps


def msr_entombed():
    t = Tile()
    tiers = ((6, 25, 3, 5, 11, 41), (1, 30, 12, 14, 29, 42))
    for x0, x1, top, front, bot, seed in tiers:      # each step: a lit tread and a riser
        concrete(t, x0, top, x1, front - 1, 1, seed)
        for x in range(x0, x1 + 1):
            t.tint(x, top, CONC[0], 0.55)
        concrete(t, x0, front, x1, bot, 3, seed + 3, lifts=5)
        for x in range(x0, x1 + 1):
            t.put(x, front, CONC[0] if x < x0 + (x1 - x0) * 3 // 4 else CONC[1])
        for y in range(top, bot + 1):
            t.tint(x1, y, CONC[6], 0.35)
            t.tint(x1 - 1, y, CONC[6], 0.15)
        for x in range(x0 + 5, x1, 6):               # shutter joints between the pours
            for y in range(front + 1, bot + 1):
                t.tint(x, y, CONC[6], 0.22)
    for x in range(6, 26):                           # the cap shades the tread behind it
        t.tint(x, 12, CONC[6], 0.3)
    t.rect(13, 3, 18, 4, STEEL[4])                   # the steel plug where the pump stood
    for x in range(13, 19):
        t.put(x, 3, STEEL[1] if x < 17 else STEEL[2])
    t.put(14, 4, STEEL[6])
    t.put(17, 4, STEEL[6])
    for x, y0, y1 in ((9, 6, 10), (22, 6, 9), (4, 15, 22), (26, 15, 24), (8, 24, 28), (23, 25, 29)):
        for y in range(y0, y1):                      # streaks
            t.tint(x, y, CONC[6], 0.2)
    trefoil(t, 12, 17)
    for x in range(12, 20):                          # the sign's shadow
        t.tint(x, 24, CONC[6], 0.3)
    t.outline()
    return t.im


# -------------------------------------------------------------------- items --

def canister(cx, rx, top, bot, ry, band, spent=False, seed=0):
    """An upright steel salt canister. band(w, s, x, y) gives a band colour or None."""
    t = Tile()
    steel = SPENT if spent else STEEL

    def wall(nx, w, x):
        s = round_shade(nx) + 1
        col = band(w, s, nx)
        if col is not None:
            return mix(col, SPENT[4], 0.5) if spent else col
        if w < 1 or w >= bot - top - 1:
            s += 1                                   # the rolled chimes
        col = step(steel, min(6, s))
        return stain(col, x, int(w), 500 + seed) if spent else col

    drum(t, cx, rx, top, bot, ry, wall)
    disc(t, cx, top, rx, ry, lambda fx, fy, r: (
        step(steel, 0 if fx + fy < -0.3 else 3 if fx + fy > 0.6 else 1) if r > 0.72
        else step(steel, 2 if fx + fy < 0.1 else 3)))
    return t, steel


def fuel_salt(spent=False):
    top = 11.0

    def band(w, s, nx):
        if 4 <= w < 5 or 10 <= w < 11:
            return step(MAGENTA, min(2, s // 2))
        if 5 <= w < 10:
            return step(YELLOW, min(4, (s * 2 + 1) // 3))
        return None

    t, steel = canister(16.0, 6.0, top, 24.0, 2.0, band, spent, seed=1)
    mark = MAGENTA[1] if not spent else mix(MAGENTA[1], SPENT[4], 0.5)
    for dy, row in enumerate(TREFOIL_5):             # the sign, magenta on the yellow
        for dx, c in enumerate(row):
            if c == 'K':
                t.put(14 + dx, 18 + dy, mark)
    for x, y, s in ((15, 7, 1), (16, 7, 2), (14, 8, 1), (15, 8, 0), (16, 8, 2), (17, 8, 4),
                    (14, 9, 2), (15, 9, 1), (16, 9, 3), (17, 9, 5), (15, 10, 3), (16, 10, 5)):
        t.put(x, y, step(steel, s))                  # the screw cap
    if spent:
        soot(t, 16.0, 9.0, 7.0, 97, 0.45)
        soot(t, 19.0, 24.0, 5.0, 98, 0.4)
    t.outline()
    return t.im


def thorium_salt():
    def band(w, s, nx):
        if 3 <= w < 7:
            if 4 <= w < 5 and abs(nx) < 0.55:
                return (226, 238, 214)               # a pale label strip
            return step(BAND_GREEN, min(4, (s * 2 + 1) // 3))
        return None

    t, steel = canister(16.0, 7.0, 15.0, 24.0, 2.3, band, seed=2)
    for x, y, s in ((12, 11, 2), (13, 10, 1), (14, 9, 1), (15, 9, 0), (16, 9, 0), (17, 9, 2), (18, 10, 3),
                    (19, 11, 4), (12, 12, 2), (19, 12, 5), (12, 13, 3), (19, 13, 5)):
        t.put(x, y, step(steel, s))                  # the bail handle
    t.rect(15, 14, 16, 15, steel[4])                 # the bung
    t.put(15, 14, steel[0])
    t.outline()
    return t.im


# ----------------------------------------------------------- heat radiator --

RAD_FINS = range(2, 30, 2)                           # left pixel of each fin
RAD_Y0, RAD_Y1 = 4, 27
RAD_GONE = {3: (4, 27), 4: (4, 13), 9: (15, 27), 10: (17, 27)}     # fin index: rows torn away
RAD_BENT = {5: (4, 12), 8: (17, 27), 11: (4, 10)}                  # fin index: rows kinked sideways
RAD_HOLE = (23.0, 19.0, 3.2)
RAD_PULSE = (0.50, 0.72, 0.60)


def heat_radiator(mode='idle', frame=0):
    t = Tile()
    on, damaged = mode == 'on', mode == 'damaged'
    k = RAD_PULSE[frame] if on else 0.0
    for i, x0 in enumerate(RAD_FINS):                # the fins: a lit edge, a shaded flank
        for y in range(RAD_Y0, RAD_Y1 + 1):
            x = x0
            if damaged:
                if i in RAD_GONE and RAD_GONE[i][0] <= y <= RAD_GONE[i][1]:
                    continue
                if i in RAD_BENT and RAD_BENT[i][0] <= y <= RAD_BENT[i][1]:
                    lo, hi = RAD_BENT[i]
                    x += 1 if lo < y < hi else 0
            lit = step(GRAPHITE, 0 if noise(x0, y, 21) > 40 else 1)
            dark = GRAPHITE[3] if noise(x0, y, 22) > 30 else GRAPHITE[2]
            if on:
                heat = k * (1.0 - 0.55 * (y - RAD_Y0) / float(RAD_Y1 - RAD_Y0))
                heat *= 0.85 + 0.15 * (noise(i, y // 3, 23 + frame) / 255.0)
                lit = mix(lit, HOT_RED, min(1.0, heat * 0.95))
                dark = mix(dark, DULL_RED, min(1.0, heat * 0.85))
            if t.get(x, y) is None or x == x0:
                t.put(x, y, lit)
            t.put(x + 1, y, dark)
    for y, ramp_at in ((1, 0), (28, 0)):             # the coolant headers
        for x in range(1, 31):
            for dy, s in enumerate((0, 2, 5)):
                if x in (1, 30):
                    s += 1
                if (x - 2) % 2 == 0 and dy == 2 and y == 1:
                    s = 4                            # the fin roots brazed on
                t.put(x, y + dy, step(STEEL, s))
    for x in (1, 2, 29, 30):                         # header end fittings
        for y in (1, 2, 3, 28, 29, 30):
            t.tint(x, y, STEEL[6], 0.3)
    for x in range(2, 30):                           # the tie bar
        t.put(x, 15, STEEL[3] if x % 2 == 0 else STEEL[4])
        t.put(x, 16, STEEL[6])
    if on:
        for x in range(1, 31):                       # the hot inlet header picks up the glow
            t.tint(x, 3, DULL_RED, 0.35 * k)
            t.tint(x, 2, DULL_RED, 0.12 * k)
            t.tint(x, 15, DULL_RED, 0.3 * k)
    if damaged:
        for x in list(range(6, 10)) + list(range(18, 23)):       # the tie bar snapped
            t.clear(x, 15)
            t.clear(x, 16)
        t.put(10, 16, STEEL[3])                      # its ends bent down
        t.put(17, 14, STEEL[2])
        cx, cy, r = RAD_HOLE
        for y in range(SIZE):                        # the puncture
            for x in range(SIZE):
                d = math.hypot(x + 0.5 - cx, y + 0.5 - cy) + (noise(x, y, 24) / 255.0 - 0.5) * 1.4
                if d < r:
                    t.clear(x, y)
                elif d < r + 1.6 and t.get(x, y) is not None:
                    t.tint(x, y, SOOT, 0.6)
        for x in range(8, 13):                       # a dent in the outlet header
            t.put(x, 28, STEEL[4])
            t.put(x, 29, STEEL[5])
            t.put(x, 30, STEEL[6])
        t.put(7, 28, STEEL[2])
        t.put(13, 28, STEEL[0])
        for x, y in ((8, 9), (9, 20), (20, 24), (21, 8)):        # scrap of torn fin left hanging
            t.put(x, y, GRAPHITE[1])
    t.outline()
    return t.im


# ------------------------------------------------------------------- sheet --

def all_states():
    """[(name, frames, delay)]"""
    return [
        ('msr_reactor', [msr_reactor()], 0),
        ('msr_reactor_on', [msr_reactor('on', f) for f in range(FRAMES)], DELAY),
        ('msr_reactor_drained', [msr_reactor('drained')], 0),
        ('msr_reactor_frozen', [msr_reactor('frozen')], 0),
        ('msr_reactor_melted', [msr_reactor('melted')], 0),
        ('msr_reactor_entombed', [msr_entombed()], 0),
        ('fuel_salt', [fuel_salt()], 0),
        ('fuel_salt_spent', [fuel_salt(True)], 0),
        ('thorium_salt', [thorium_salt()], 0),
        ('heat_radiator', [heat_radiator()], 0),
        ('heat_radiator_on', [heat_radiator('on', f) for f in range(FRAMES)], RADIATOR_DELAY),
        ('heat_radiator_damaged', [heat_radiator('damaged')], 0),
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
    """Every frame at 4x on a station floor, then frame 1 at 1x on the floor and on black space."""
    floor = (92, 96, 102, 255)
    space = (6, 6, 12, 255)
    pad, label_w, head = 8, 200, 18
    cell_w = SIZE * scale + pad
    most = max(len(frames) for _, frames, _ in states)
    width = label_w + most * cell_w + pad + (SIZE + pad) * 2 + pad
    out = Image.new('RGBA', (width, head + len(states) * cell_w + pad), (38, 40, 46, 255))
    draw = ImageDraw.Draw(out)
    draw.text((label_w + 4, 4), '4x, one cell per frame', fill=(220, 220, 220))
    draw.text((label_w + most * cell_w + 2, 4), '1x floor / space', fill=(220, 220, 220))
    y = head
    for name, frames, delay in states:
        label = '%s\n1 frame' % name if len(frames) == 1 else '%s\n%d frames, delay %g' % (name, len(frames), delay)
        draw.text((6, y + cell_w // 2 - 12), label, fill=(235, 235, 235))
        for i, im in enumerate(frames):
            tile = Image.new('RGBA', (SIZE, SIZE), floor)
            tile.alpha_composite(im)
            out.paste(tile.resize((SIZE * scale,) * 2, Image.NEAREST), (label_w + i * cell_w, y))
        for i, ground in enumerate((floor, space)):
            tile = Image.new('RGBA', (SIZE, SIZE), ground)
            tile.alpha_composite(frames[0])
            out.paste(tile, (label_w + most * cell_w + pad + i * (SIZE + pad), y + (cell_w - SIZE) // 2))
        y += cell_w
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
