"""Hand-placed sprites for the nuclear fuel cycle: the graphite pile reactor, the
uranium mill, the fuel bench, the spent fuel pool, the dry cask and their items:

  icons/obj/reactors.dmi (32x32, one direction per state).

  Structures
      graphite_pile           a 1940s graphite pile: a cube of thick grey
                              concrete shield, its steel-framed loading face a
                              grid of small square fuel-channel mouths, three
                              control rod ends standing out of the right side,
                              a charging catwalk and ladder, a lamp box. Idle.
      graphite_pile_on        3 frames, delay 3: a faint blue-white glow deep
                              in a few channels, the lamp lit green, warm air
                              shimmering over the top.
      graphite_pile_melted    the shield cracked, a corner fallen away, soot,
                              glowing orange-red slag oozing out of the
                              channels and pooling at the foot, the catwalk
                              broken, the rods bent, a wisp of smoke.
      graphite_pile_entombed  the pile buried under a stepped grey concrete
                              sarcophagus with a yellow-black trefoil sign.
      uranium_mill            a small ore mill on a concrete plinth: a hopper
                              over a jaw crusher, a round leach tank with its
                              stirrer, a brick drying kiln with a short iron
                              chimney; yellow dust on everything.
      fuel_bench              a steel workbench carrying a glovebox (a glass
                              box with two black glove ports), a small hand
                              press and slug cans.
      fuel_pool               seen from above, floor level: a sunken pool of
                              deep blue water inside a steel rim at the cell
                              edges, an empty fuel rack on the bottom.
      fuel_pool_full          the same with fuel elements in the rack glowing
                              a faint Cherenkov blue.
      dry_cask                a squat upright concrete cask with a bolted steel
                              lid, two lifting lugs and a trefoil sign.
      dry_cask_open           the same with the lid lying beside it and the
                              dark steel liner showing.
      debris                  floor level: scattered scorched rubble with a few
                              glowing specks; most of the tile is clear.

  Items
      fuel_slug               a short uranium slug in its aluminium can.
      fuel_slug_spent         the same, discoloured, with a faint blue-white
                              glow round it.
      yellowcake              a small open drum heaped with yellow powder.
      waste                   a lumpy grey sack with a trefoil, a faint orange
                              glow at its tied mouth.

Every pixel is placed by this script from the fixed palettes below (Pillow
only); no external or generated artwork. The iron, plate, brick and concrete
ramps are those of tests/sprites/create_steam_power.py (the furnace iron of
icons/obj/engines32.dmi, the concrete halfwall of icons/obj/structures.dmi), so
the reactor stands beside the boilers and turbines it feeds. Light comes from
the upper left; each object gets the same near-black outline. The pool and the
debris lie under people: the pool keeps its rim at the cell edges.

Run with Pillow to reproduce the sheet:

    python3 tests/sprites/create_reactors.py [--out icons/obj/reactors.dmi]
        [--check] [--preview <png> [--preview-states <prefix,prefix,...>]]

`--check` verifies the sheet at --out matches. Released under Civ13 AGPL-3.0.
"""
import io
import math
import sys
from pathlib import Path
from PIL import Image, ImageDraw, PngImagePlugin

ROOT = Path(__file__).resolve().parents[2]
DEFAULT_OUT = ROOT / 'icons/obj/reactors.dmi'

SIZE = 32
FRAMES = 3
DELAY = 3

# furnace / pipe iron, light to dark
IRON = [(112, 112, 112), (95, 95, 95), (81, 81, 81), (69, 69, 69), (60, 60, 60), (49, 49, 49), (40, 40, 40),
        (28, 28, 28)]
OUTLINE = (21, 21, 21)
PLATE = [(98, 91, 80), (81, 75, 66), (72, 67, 60), (56, 54, 54), (40, 37, 34)]
BRICK = [(124, 60, 40), (98, 44, 28), (80, 34, 21), (66, 27, 17), (49, 20, 13)]
MORTAR = (58, 44, 38)
BRASS = [(214, 182, 96), (160, 128, 58), (104, 84, 44)]
HOLE = (14, 12, 12)
FIRE = [(255, 226, 110), (250, 160, 40), (214, 86, 22), (132, 40, 14)]
GLOW = (246, 132, 36)
SOOT = (12, 11, 11)
# poured concrete: the greys of the concrete halfwall in icons/obj/structures.dmi
CONC = [(172, 171, 169), (160, 160, 160), (142, 139, 138), (126, 124, 122), (109, 108, 107), (86, 84, 79),
        (64, 62, 59)]
# bright machined / stainless steel
STEEL = [(206, 210, 214), (176, 182, 188), (146, 152, 160), (118, 124, 132), (92, 98, 106), (68, 72, 80),
         (46, 50, 56)]
# the aluminium fuel can
ALU = [(232, 234, 236), (204, 208, 212), (174, 178, 184), (142, 146, 154), (110, 114, 122), (80, 84, 92),
       (56, 58, 66)]
# a spent can: heat-stained, dull
SPENT = [(150, 146, 150), (124, 118, 122), (100, 94, 100), (80, 74, 82), (62, 58, 66), (46, 42, 50),
         (32, 30, 36)]
GRAPHITE = [(74, 76, 80), (58, 60, 64), (44, 46, 50), (32, 33, 37)]
GLASS = [(196, 226, 232), (150, 196, 208), (112, 160, 176), (84, 128, 146)]
RUBBER = [(48, 46, 46), (26, 25, 25), (12, 12, 12)]
# pool water, shallow to deep
WATER = [(70, 140, 206), (44, 108, 184), (30, 84, 160), (22, 64, 134), (16, 48, 106), (11, 34, 80),
         (8, 24, 58)]
CHERENKOV = [(214, 246, 255), (130, 214, 255), (72, 170, 250), (44, 124, 226)]
YELLOW = [(255, 232, 92), (240, 204, 40), (206, 164, 22), (160, 122, 16), (112, 84, 14)]
SIGN_Y = (238, 200, 36)
SIGN_K = (22, 20, 16)
SACK = [(158, 158, 152), (134, 134, 130), (112, 112, 110), (92, 92, 92), (72, 72, 74), (54, 54, 58)]
RED = [(196, 56, 42), (146, 36, 28), (94, 24, 20)]
LIQUOR = [(214, 206, 70), (170, 160, 44), (122, 116, 36)]
TANK = [(132, 150, 140), (106, 124, 116), (84, 100, 94), (66, 80, 76), (50, 62, 60), (38, 46, 46)]
# the steam engine's dark machine green (engines32.dmi)
GREEN = [(66, 98, 74), (51, 77, 58), (43, 66, 49), (37, 56, 44), (32, 47, 35), (24, 35, 27)]
LAMP_ON = (96, 236, 104)
LAMP_OFF = (28, 60, 34)
SMOKE = (70, 68, 68)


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

    def veil(self, x, y, col, alpha):
        """Lay a translucent pixel over whatever is there (steam, glow)."""
        if not (0 <= x < SIZE and 0 <= y < SIZE):
            return
        old = self.px[x, y]
        if old[3] == 255:
            self.put(x, y, mix(old[:3], col, alpha / 255.0))
        elif alpha > old[3]:
            self.put(x, y, col, alpha)


# ------------------------------------------------------------ shared parts --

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


def bricks(t, x0, y0, x1, y1, seed=0):
    """Courses two pixels high, joints staggered, lit on the top edge."""
    for y in range(y0, y1 + 1):
        course = (y - y0) // 2
        upper = (y - y0) % 2 == 0
        for x in range(x0, x1 + 1):
            joint = (x - x0 + course * 3) % 5 == 0
            tone = 2 + (noise((x - x0 + course * 3) // 5, course, 20 + seed) % 3 == 0)
            t.put(x, y, MORTAR if joint else step(BRICK, tone - 1 if upper else tone + 1))


def round_shade(nx):
    """Shade index across an upright round body, -1 at its left edge to 1 at its right."""
    for limit, s in ((-0.84, 3), (-0.60, 1), (-0.28, 0), (0.02, 1), (0.34, 2), (0.62, 3), (0.84, 4)):
        if nx < limit:
            return s
    return 5


def roll(f):
    """Shade index down a horizontal round body, 0 at its top edge to 1 underneath."""
    for limit, s in ((0.10, 3), (0.22, 1), (0.40, 0), (0.54, 1), (0.66, 2), (0.78, 3), (0.90, 5)):
        if f < limit:
            return s
    return 6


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


def column(t, x0, x1, y0, y1, ramp):
    """An upright pipe, lit from the left."""
    table = {1: (1,), 2: (0, 3), 3: (1, 0, 4), 4: (1, 0, 2, 5)}[x1 - x0 + 1]
    for y in range(y0, y1 + 1):
        for x in range(x0, x1 + 1):
            t.put(x, y, step(ramp, table[x - x0]))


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


def smoke(t, x, y, height, seed):
    """A grey wisp drifting up and to the right from (x, y)."""
    for dy in range(height):
        drift = (dy * dy) // 14 + (noise(dy, 0, seed) > 150)
        spread = 1 if 1 < dy < height - 2 else 0
        for dx in range(-spread, spread + 1):
            n = noise(x + dx, dy, seed)
            if spread and n < 70:
                continue
            a = 200 - dy * (150 // max(1, height)) - abs(dx) * 50 + n // 8
            t.veil(x + drift + dx, y - dy, SMOKE if dy < height // 2 else (104, 102, 100), max(40, min(215, a)))


# ------------------------------------------------------------ graphite pile --

GP_X0, GP_X1 = 2, 25                                  # the shield block
GP_TOP, GP_FRONT, GP_BOT = 4, 9, 29
GP_COLS = (9, 12, 15, 18, 21)                         # channel mouths, two pixels square
GP_ROWS = (12, 15, 18, 21)
GP_RODS = (12, 16, 20)
GP_LAMP = (4, 12)
GP_LIT = ((1, 1), (3, 2), (2, 0), (0, 3))             # (col, row) of the channels seen glowing
GP_SLAG = ((1, 1, 5), (2, 2, 4), (3, 0, 9), (0, 3, 2), (4, 2, 3), (3, 3, 2))   # (col, row, run of the ooze)


def graphite_pile(mode='idle', frame=0):
    t = Tile()
    melted = mode == 'melted'
    # the shield: a lit top face and the front face below it
    concrete(t, GP_X0, GP_TOP, GP_X1, GP_FRONT - 1, 1, 11)
    for x in range(GP_X0, GP_X1 + 1):
        t.tint(x, GP_TOP, CONC[0], 0.6)
        t.tint(x, GP_FRONT - 1, CONC[3], 0.25)
    for x, y in ((8, 6), (13, 6), (18, 6)):          # plugged safety-rod ports in the top
        t.put(x, y, CONC[5])
        t.put(x + 1, y, CONC[3])
    concrete(t, GP_X0, GP_FRONT, GP_X1, GP_BOT, 3, 12, lifts=7)
    for x in range(GP_X0, GP_X1 + 1):
        t.put(x, GP_FRONT, CONC[0] if x < 20 else CONC[1])    # the top arris catches the light
    for y in range(GP_TOP, GP_BOT + 1):                       # the block turns away at the right
        t.tint(GP_X1, y, CONC[6], 0.35)
        t.tint(GP_X1 - 1, y, CONC[6], 0.15)
    # the loading face: graphite behind a steel frame, sunk into the shield
    t.rect(7, 10, 24, 24, IRON[2])
    for x in range(7, 25):
        t.put(x, 10, IRON[0])
        t.put(x, 24, IRON[5])
    for y in range(11, 24):
        t.put(7, y, IRON[1])
        t.put(24, y, IRON[5])
    t.rect(8, 11, 23, 23, GRAPHITE[1])
    for x in range(8, 24):
        t.put(x, 11, GRAPHITE[3])                    # the frame's shadow on the sunk face
    for y in range(11, 24):
        t.put(8, y, GRAPHITE[3])
    for ry in GP_ROWS:
        for cx in GP_COLS:
            t.rect(cx, ry, cx + 1, ry + 1, HOLE)
            t.put(cx, ry + 2, GRAPHITE[0])           # the lower lip of each mouth
            t.put(cx + 1, ry + 2, GRAPHITE[0])
            t.put(cx + 2, ry + 1, GRAPHITE[2])
    # control rod ends out of the right side, in their sleeves
    for i, y in enumerate(GP_RODS):
        t.put(26, y - 1, IRON[1])
        t.put(26, y, IRON[2])
        t.put(26, y + 1, IRON[5])
        if melted and i == 1:
            continue                                 # this one has gone
        droop = 1 if melted and i == 2 else 0
        for x in range(27, 30):
            d = droop * (x - 27)
            t.put(x, y + d, STEEL[0])
            t.put(x, y + 1 + d, STEEL[4])
        if not (melted and i == 0):
            t.put(30, y + droop * 3, RED[0])
            t.put(30, y + 1 + droop * 3, RED[2])
    # the lamp box
    t.rect(3, 11, 5, 14, PLATE[2])
    for x in range(3, 6):
        t.put(x, 11, PLATE[0])
        t.put(x, 14, PLATE[4])
    t.put(GP_LAMP[0], GP_LAMP[1], LAMP_ON if mode == 'on' else LAMP_OFF)
    if mode == 'on' and frame == 1:
        t.put(GP_LAMP[0], GP_LAMP[1], mix(LAMP_ON, (255, 255, 255), 0.3))
    t.put(GP_LAMP[0], GP_LAMP[1] + 1, BRASS[1])
    # the foot of the shield in the catwalk's shade, then the catwalk and ladder
    for y in range(27, GP_BOT + 1):
        for x in range(GP_X0, GP_X1 + 1):
            t.tint(x, y, CONC[6], 0.4)
    gap = range(13, 20) if melted else ()
    for x in range(1, 27):
        if x in gap:
            continue
        t.put(x, 25, STEEL[1] if x % 2 else STEEL[2])
        t.put(x, 26, IRON[6])
    for x in (7, 15, 23):                            # brackets under it
        if x not in gap:
            t.put(x, 27, IRON[6])
            t.put(x + 1, 27, IRON[7])
    for x in (1, 26):                                # the stubs of a handrail
        if not (melted and x == 26):
            for y in range(22, 25):
                t.put(x, y, STEEL[2] if y > 22 else STEEL[0])
    for y in range(26, 31):
        t.put(3, y, STEEL[1])
        t.put(5, y, STEEL[4])
        if y % 2 == 0:
            t.put(4, y, STEEL[2])
        else:
            t.put(4, y, CONC[6] if y < 30 else IRON[7])
    if mode == 'on':
        for i, (c, r) in enumerate(GP_LIT):
            x, y = GP_COLS[c], GP_ROWS[r]
            k = (i + frame) % 3                      # each channel breathes in its own time
            if i == 3 and frame == 2:
                continue                             # the faintest one drops out for a frame
            t.put(x, y, step(CHERENKOV, 1 + k))
            t.put(x + 1, y, step(CHERENKOV, 2 + (k == 2)))
            t.put(x, y + 1, step(CHERENKOV, 2 + (k > 0)))
            t.put(x + 1, y + 1, mix(CHERENKOV[3], HOLE, 0.3 + 0.2 * k))
    if melted:
        soot(t, 15.0, 17.0, 11.0, 91, 0.3)
        soot(t, 19.0, 6.0, 5.0, 92, 0.14)
        for x, y0, n in ((9, 9, 3), (12, 8, 4), (15, 9, 2), (18, 7, 5), (21, 9, 3)):
            for y in range(y0 - n + 2, y0 + 2):      # scorch licking up over the loading face
                t.tint(x, y, SOOT, 0.45)
                t.tint(x + 1, y + 1, SOOT, 0.3)
        pool = {}
        for c, r, run in GP_SLAG:
            x, y = GP_COLS[c], GP_ROWS[r]
            t.put(x, y, FIRE[0])
            t.put(x + 1, y, FIRE[1])
            t.put(x, y + 1, FIRE[1])
            t.put(x + 1, y + 1, FIRE[2])
            for d in range(run):                     # the ooze running down the face
                yy = y + 2 + d
                if yy > 29:
                    break
                t.put(x + (d % 5 == 4), yy, step(FIRE, 1 + (d * 3) // max(1, run)))
                if d < run // 2:
                    t.put(x + 1, yy, step(FIRE, 2 + (d > 1)))
            pool[x] = True
        for x in range(9, 23):                       # slag pooled at the foot
            h = 1 + (noise(x, 3, 93) > 90) + (11 < x < 20)
            for y in range(30 - h, 31):
                k = (30 - y) + (noise(x, y, 94) > 150)
                t.put(x, y, step(FIRE, 3 - min(3, k)) if y > 30 - h else FIRE[3])
        t.put(13, 26, FIRE[2])                       # the catwalk's sagging, glowing ends
        t.put(13, 27, FIRE[3])
        t.put(19, 26, FIRE[3])
        crack(t, ((5, 4), (6, 7), (4, 10), (6, 13), (5, 17), (7, 20)), wide=True)
        crack(t, ((16, 4), (17, 6), (15, 8), (16, 10)))
        crack(t, ((25, 12), (23, 14), (24, 17), (22, 20), (24, 24), (23, 28)), wide=True)
        crack(t, ((2, 22), (4, 23), (5, 26)))
        for x, y in ((25, 4), (24, 4), (25, 5), (23, 4), (25, 6), (24, 5), (25, 7), (22, 4)):
            t.clear(x, y)                            # a corner of the shield has fallen away
        t.put(24, 6, CONC[5])
        t.put(23, 5, CONC[5])
        t.put(GP_LAMP[0], GP_LAMP[1], HOLE)
    t.outline()
    if mode == 'on':
        for i, (c, r) in enumerate(GP_LIT):
            if i == 3 and frame == 2:
                continue
            x, y = GP_COLS[c], GP_ROWS[r]
            mouth = set((x + dx, y + dy) for dx in (0, 1) for dy in (0, 1))
            glow(t, x + 1.0, y + 1.0, 2.9, 0.42 - 0.08 * ((i + frame) % 3), CHERENKOV[2], skip=mouth)
        for dx, dy in ((1, 0), (-1, 0), (0, -1)):
            t.tint(GP_LAMP[0] + dx, GP_LAMP[1] + dy, LAMP_ON, 0.3)
        for x in range(4, 24):                       # warm air shimmering off the top
            for y in range(0, 3):
                n = noise(x + frame * 3, y * 5 + frame, 95)
                wave = math.sin((x + frame * 2.1) * 0.9 + y * 1.3)
                if wave > 0.25 and n > 60:
                    t.veil(x, y, (255, 214, 160), int((34 + 24 * y) * (0.6 + 0.4 * wave)))
    if melted:
        glow(t, 15.5, 29.0, 7.0, 0.4)
        smoke(t, 16, 3, 4, 96)
        smoke(t, 21, 5, 6, 97)
    return t.im


def entombed_pile():
    t = Tile()
    tiers = ((8, 23, 2, 4, 8, 21), (4, 27, 9, 11, 19, 22), (1, 30, 20, 22, 30, 23))
    for x0, x1, top, front, bot, seed in tiers:      # each step: a lit tread and a riser
        concrete(t, x0, top, x1, front - 1, 1, seed)
        for x in range(x0, x1 + 1):
            t.tint(x, top, CONC[0], 0.55)
        concrete(t, x0, front, x1, bot, 3, seed + 3, lifts=4)
        for x in range(x0, x1 + 1):
            t.put(x, front, CONC[0] if x < x0 + (x1 - x0) * 3 // 4 else CONC[1])
        for y in range(top, bot + 1):
            t.tint(x1, y, CONC[6], 0.35)
            t.tint(x1 - 1, y, CONC[6], 0.15)
        for x in range(x0 + 5, x1, 6):               # shutter joints between the pours
            for y in range(front + 1, bot + 1):
                t.tint(x, y, CONC[6], 0.22)
    for x0, x1, y in ((8, 23, 9), (4, 27, 20)):      # the step above shades the tread behind it
        for x in range(x0, x1 + 1):
            t.tint(x, y, CONC[6], 0.3)
    for x, y0, y1 in ((10, 5, 8), (20, 4, 7), (7, 12, 17), (24, 12, 19), (5, 23, 28), (16, 23, 26), (26, 23, 29)):
        for y in range(y0, y1):                      # rain streaks
            t.tint(x, y, CONC[6], 0.2)
    trefoil(t, 12, 12)
    for x in range(12, 20):                          # the sign's shadow
        t.tint(x, 19, CONC[6], 0.3)
    t.outline()
    return t.im


# ------------------------------------------------------------- uranium mill --

def dust(t, x, y, strength=0.6):
    t.tint(x, y, YELLOW[1], strength)


def uranium_mill():
    t = Tile()
    # concrete plinth
    for x in range(1, 31):
        t.put(x, 27, step(CONC, 1 if x < 20 else 2))
        t.put(x, 28, step(CONC, 3 if noise(x, 0, 31) > 60 else 4))
        t.put(x, 29, CONC[5])
    # the hopper over the jaw crusher
    for y in range(6, 12):
        inset = (0, 0, 1, 2, 2, 3)[y - 6]
        for x in range(1 + inset, 11 - inset):
            f = (x - 1 - inset) / float(9 - 2 * inset)
            t.put(x, y, step(STEEL, 1 if f < 0.15 else 2 if f < 0.5 else 3 if f < 0.8 else 5))
    for x in range(1, 11):
        t.put(x, 4, STEEL[0] if x < 8 else STEEL[1])  # the rim
        t.put(x, 5, IRON[7])                          # looking down into it
        t.put(x, 6, STEEL[1] if x < 8 else STEEL[3])
    t.put(1, 5, STEEL[1])
    t.put(10, 5, STEEL[4])
    for x, col in ((3, (120, 110, 92)), (4, (150, 134, 54)), (5, (96, 90, 76)), (6, (128, 118, 96)),
                   (7, (86, 80, 68)), (8, (150, 134, 54))):
        t.put(x, 5, col)                             # ore in the hopper
    for x, col in ((4, (128, 118, 96)), (5, (150, 140, 110)), (6, (104, 96, 80)), (7, (150, 134, 54))):
        t.put(x, 4 if x in (5, 6) else 5, col)
    t.put(5, 3, (120, 110, 92))
    t.rect(3, 12, 9, 21, GREEN[2])                   # crusher frame, machine green
    for y in range(12, 22):
        t.put(3, y, GREEN[0])
        t.put(9, y, GREEN[5])
    for x in range(3, 10):
        t.put(x, 12, GREEN[0])
        t.put(x, 21, GREEN[5])
    disc(t, 6.0, 16.5, 3.0, 3.0, lambda fx, fy, r: (                     # its flywheel
        step(IRON, 0 if fx + fy < -0.5 else 5 if fx + fy > 0.6 else 1) if r > 0.6
        else BRASS[0] if r < 0.3 else HOLE))
    t.put(6, 15, IRON[1])                            # two spokes
    t.put(5, 17, IRON[1])
    for x in (3, 4, 8, 9):                           # legs
        for y in range(22, 27):
            t.put(x, y, IRON[4] if x in (3, 8) else IRON[6])
    for i, (x, y) in enumerate(((5, 22), (6, 22), (5, 23), (6, 23), (7, 24), (6, 24), (5, 25), (6, 25), (7, 25),
                                (5, 26), (6, 26), (7, 26), (4, 26))):     # crushed ore under the jaws
        t.put(x, y, (150, 134, 54) if i % 3 == 0 else (96, 90, 72) if i % 3 == 1 else (70, 66, 56))
    # the leach tank: an upright drum, liquor showing in its open top
    cx, rx, top, ry = 16.0, 5.5, 13.5, 2.5

    def wall(nx, w, x):
        s = round_shade(nx)
        if 3 <= w < 4 or 9 <= w < 10:
            s = max(0, s - 1)                        # hoops
        elif 4 <= w < 5 or 10 <= w < 11:
            s += 2
        return step(TANK, s)

    drum(t, cx, rx, top, 24.5, ry, wall)
    disc(t, cx, top, rx, ry, lambda fx, fy, r: (
        step(TANK, 0 if fy < 0 else 1) if r > 0.78
        else step(LIQUOR, 0 if fx + fy < -0.3 else 2 if fx + fy > 0.6 else 1)))
    for y in range(7, 14):                           # stirrer shaft from its motor on a bridge
        t.put(16, y, STEEL[1] if y < 12 else STEEL[4])
    t.rect(14, 5, 18, 7, PLATE[2])
    for x in range(14, 19):
        t.put(x, 5, PLATE[0])
        t.put(x, 7, PLATE[4])
    t.put(15, 6, BRASS[0])
    for x in range(10, 23):                          # the bridge beam
        if t.get(x, 9) is None or x in (11, 12, 13, 14, 15, 17, 18, 19, 20, 21):
            t.put(x, 9, IRON[1] if x < 17 else IRON[3])
    for x in (11, 21):                               # its posts
        for y in range(10, 14):
            t.put(x, y, IRON[4])
    t.put(10, 9, IRON[1])
    for x, y in ((12, 15), (12, 16), (12, 17), (13, 16), (19, 17), (19, 18)):   # liquor slopped over the lip
        dust(t, x, y, 0.55)
    # the drying kiln and its chimney
    bricks(t, 22, 16, 30, 26, seed=4)
    for x in range(22, 31):
        t.put(x, 15, PLATE[0] if x < 28 else PLATE[1])    # iron top plate
        t.tint(x, 16, BRICK[0], 0.3)
    for y in range(16, 27):
        t.tint(30, y, BRICK[4], 0.4)
    t.rect(24, 20, 27, 24, PLATE[4])                 # the kiln mouth
    for x in range(24, 28):
        t.put(x, 19, PLATE[0])
    t.rect(25, 21, 26, 23, HOLE)
    t.put(25, 23, FIRE[2])                           # embers
    t.put(26, 23, FIRE[3])
    t.put(25, 22, YELLOW[2])                         # a tray of cake drying
    t.put(26, 22, YELLOW[3])
    column(t, 26, 28, 4, 14, IRON)
    for x in range(25, 30):
        t.put(x, 4, IRON[0] if x < 28 else IRON[2])   # the cap ring
        t.put(x, 14, IRON[1] if x < 28 else IRON[4])
    t.put(26, 3, HOLE)
    t.put(27, 3, HOLE)
    t.put(28, 3, IRON[5])
    for x in (22, 23, 24):                           # cake cooling on the top plate
        t.put(x, 14, YELLOW[0] if x < 24 else YELLOW[2])
    t.put(23, 13, YELLOW[1])
    # yellow dust over everything
    for x in range(1, 31):
        n = noise(x, 7, 33)
        if n > 96:
            dust(t, x, 27, 0.7 if n > 170 else 0.45)
        if n > 200:
            dust(t, x, 28, 0.4)
    for x, y in ((3, 8), (7, 10), (4, 20), (8, 13), (23, 17), (28, 18), (29, 24), (23, 25), (14, 20), (17, 22)):
        dust(t, x, y, 0.45)
    t.outline()
    return t.im


# --------------------------------------------------------------- fuel bench --

def can(t, x, y, h=4):
    """A small slug can standing on end, three pixels wide."""
    for dy in range(h):
        t.put(x, y + dy, ALU[1])
        t.put(x + 1, y + dy, ALU[0] if dy else ALU[3])
        t.put(x + 2, y + dy, ALU[4])
    t.put(x, y, ALU[2])
    t.put(x + 2, y, ALU[3])


def fuel_bench():
    t = Tile()
    # the bench: a steel top seen a little from above, an apron, four legs and a shelf
    for x in range(1, 31):
        t.put(x, 17, STEEL[0] if x < 22 else STEEL[1])
        t.put(x, 18, STEEL[1] if x < 22 else STEEL[2])
        t.put(x, 19, STEEL[4])
        t.put(x, 20, IRON[3] if x % 6 else IRON[1])
        t.put(x, 21, IRON[6])
    for x0 in (2, 27):
        for y in range(22, 30):
            t.put(x0, y, IRON[1])
            t.put(x0 + 1, y, IRON[3])
            t.put(x0 + 2, y, IRON[6])
    for x in range(5, 27):
        t.put(x, 26, STEEL[3] if x < 20 else STEEL[4])
        t.put(x, 27, IRON[6])
    for x in (7, 11, 20):                            # cans stored on the shelf
        can(t, x, 22)
    t.rect(14, 23, 18, 25, PLATE[2])                 # a tool box beside them
    for x in range(14, 19):
        t.put(x, 23, PLATE[0])
    t.put(16, 24, BRASS[1])
    # the glovebox: a steel frame round glass, two glove ports, an airlock on the side
    t.rect(2, 4, 17, 16, IRON[3])
    for x in range(2, 18):
        t.put(x, 4, STEEL[1])                        # its top, seen from above
        t.put(x, 5, STEEL[2] if x < 14 else STEEL[3])
        t.put(x, 6, IRON[0])
        t.put(x, 16, IRON[5])
    for y in range(6, 17):
        t.put(2, y, IRON[0])
        t.put(17, y, IRON[5])
    for y in range(7, 16):
        for x in range(3, 17):
            k = (x - 3) + (y - 7)
            s = 1 if k < 5 else 2 if k < 13 else 3
            if k in (6, 7) or k == 10:
                s = 0                                # the light across the pane
            t.put(x, y, step(GLASS, s))
    for x in range(3, 17):
        t.tint(x, 7, (40, 60, 70), 0.3)              # the frame's shadow on the glass
    for cx in (6, 13):                               # glove ports: a steel ring round black rubber
        for dy in range(-2, 3):
            for dx in range(-2, 3):
                r = math.hypot(dx, dy)
                if r > 2.3:
                    continue
                if r > 1.5:
                    col = step(STEEL, 0 if dx + dy < -1 else 4 if dx + dy > 1 else 2)
                else:
                    col = RUBBER[1] if dx + dy > -1 else RUBBER[0]
                t.put(cx + dx, 11 + dy, col)
    t.put(9, 9, ALU[1])                              # a slug on the work tray inside
    t.put(10, 9, ALU[3])
    t.rect(18, 9, 19, 14, IRON[2])                   # the airlock drum
    for y in range(9, 15):
        t.put(19, y, IRON[5])
    t.put(18, 9, IRON[0])
    t.put(19, 11, BRASS[1])
    # the hand press: a C frame, a ram and a long lever
    for x in range(21, 27):
        t.put(x, 16, IRON[5])                        # base
        t.put(x, 15, IRON[2] if x < 25 else IRON[3])
    column(t, 25, 26, 7, 14, IRON)
    t.rect(21, 6, 26, 8, IRON[2])
    for x in range(21, 27):
        t.put(x, 6, IRON[0])
        t.put(x, 8, IRON[5])
    for y in range(9, 12):                           # the ram
        t.put(22, y, STEEL[0])
        t.put(23, y, STEEL[3])
    t.put(22, 13, ALU[0])                            # the slug being pressed
    t.put(23, 13, ALU[3])
    t.put(22, 14, ALU[2])
    t.put(23, 14, ALU[5])
    for i, (x, y) in enumerate(((23, 5), (24, 4), (25, 4), (26, 3), (27, 3), (28, 2))):   # the lever
        t.put(x, y, STEEL[1] if i % 2 == 0 else STEEL[2])
    t.put(29, 1, RED[0])
    t.put(29, 2, RED[1])
    t.put(30, 1, RED[1])
    t.put(30, 2, RED[2])
    can(t, 28, 13)                                   # a can standing ready
    t.outline()
    return t.im


# ---------------------------------------------------------------- fuel pool --

FP_RACK = (6, 10, 14, 18, 22, 26)                    # rack bars; the cells between are 3x3
FP_EMPTY = ((0, 4), (3, 1), (4, 3), (1, 0))          # (col, row) cells with no element in the full pool


def fuel_pool(full=False):
    t = Tile()
    # the steel rim round the cell edge
    for y in range(SIZE):
        for x in range(SIZE):
            d = min(x, y, 31 - x, 31 - y)
            if d > 2:
                continue
            lit = (x <= 2 and x <= 31 - y) or (y <= 2 and y <= 31 - x)     # top and left runs
            if d == 0:
                col = IRON[6]
            elif d == 1:
                col = STEEL[1] if lit else STEEL[3]
            else:
                col = STEEL[3] if lit else STEEL[5]
            t.put(x, y, col)
    for x, y in ((1, 1), (30, 1), (1, 30), (30, 30), (16, 1), (16, 30), (1, 16), (30, 16)):
        t.put(x, y, STEEL[0] if x + y < 32 else STEEL[2])                 # bolts
        # water: the walls shade it on the top and left, the far walls show pale below the surface
    for y in range(3, 29):
        for x in range(3, 29):
            depth = min(x - 3, y - 3, 28 - x, 28 - y)
            s = 2 + min(depth, 2)                    # deepens away from the walls
            if x < 5 or y < 5:
                s += 2                               # the wall's shadow
            if (x == 28 or y == 28) and x > 4 and y > 4:
                s = 1                                # the lit far walls through the water
            col = step(WATER, s)
            n = noise(x, y, 41)
            if n < 30:
                col = mix(col, WATER[6], 0.2)
            t.put(x, y, col)
    # the rack on the bottom
    x0, x1 = FP_RACK[0], FP_RACK[-1]
    for y in range(x0, x1 + 1):
        for x in range(x0, x1 + 1):
            bar = x in FP_RACK or y in FP_RACK
            if bar:
                lit = (x in FP_RACK and y not in FP_RACK and x < 20) or (y in FP_RACK and y < 20)
                t.put(x, y, (58, 104, 150) if lit else (44, 84, 130))
            else:
                t.put(x, y, WATER[6] if not full else WATER[5])
    if full:
        for r in range(5):
            for c in range(5):
                if (c, r) in FP_EMPTY:
                    continue
                cx, cy = FP_RACK[c] + 2, FP_RACK[r] + 2
                for dy in (-1, 0, 1):
                    for dx in (-1, 0, 1):
                        k = abs(dx) + abs(dy)
                        t.put(cx + dx, cy + dy, step(CHERENKOV, 3 if k == 2 else 2))
                t.put(cx, cy, CHERENKOV[0] if noise(c, r, 42) > 110 else CHERENKOV[1])
                t.put(cx - 1, cy - 1, CHERENKOV[2])
        for y in range(x0, x1 + 1):                  # the glow lights the bars and the water round the rack
            for x in range(x0, x1 + 1):
                if x in FP_RACK or y in FP_RACK:
                    t.tint(x, y, CHERENKOV[2], 0.38)
        for y in range(3, 29):
            for x in range(3, 29):
                if not (x0 <= x <= x1 and x0 <= y <= x1):
                    t.tint(x, y, CHERENKOV[3], 0.3)
    # ripples on the surface
    for x, y, n in ((8, 5, 3), (20, 8, 4), (5, 13, 2), (15, 16, 3), (23, 20, 3), (9, 24, 4), (19, 27, 2),
                    (25, 12, 2), (12, 9, 2)):
        for i in range(n):
            t.tint(x + i, y, (190, 226, 250), 0.34 if 0 < i < n - 1 or n < 3 else 0.2)
    return t.im


# ----------------------------------------------------------------- dry cask --

DC_CX, DC_RX, DC_TOP, DC_BOT, DC_RY = 15.0, 9.0, 8.5, 27.0, 3.0


def lid_disc(t, cx, cy, rx, ry, thick, bolts=True):
    """The steel lid: a bolted disc with a rim `thick` pixels deep."""
    def side(nx, w, x):
        return step(STEEL, round_shade(nx) + 1 + (w >= thick - 1))

    drum(t, cx, rx, cy, cy + thick, ry, side)
    disc(t, cx, cy, rx, ry, lambda fx, fy, r: (
        step(STEEL, 0 if fx + fy < -0.5 else 3 if fx + fy > 0.7 else 1) if r > 0.72
        else step(STEEL, 1 if fx + fy < -0.2 else 2)))
    for a in range(0, 360 if bolts else 0, 45):      # bolt heads round the rim
        bx = int(cx + math.cos(math.radians(a + 22)) * (rx - 1.4))
        by = int(cy + math.sin(math.radians(a + 22)) * (ry - 0.9))
        t.put(bx, by, STEEL[5])


def lug(t, x, y):
    """A lifting lug: a small steel eye."""
    t.put(x, y, STEEL[0])
    t.put(x + 1, y, STEEL[2])
    t.put(x, y + 1, STEEL[1])
    t.put(x + 1, y + 1, STEEL[5])


def dry_cask(open_=False):
    t = Tile()

    def wall(nx, w, x):
        s = round_shade(nx) + 1
        if 2 <= w < 3 or 15 <= w < 16:
            return step(STEEL, round_shade(nx) + 1)  # steel bands
        if 3 <= w < 4 or 16 <= w < 17:
            s += 1
        col = step(CONC, s)
        n = noise(x, int(w), 51)
        if n < 40:
            col = mix(col, CONC[6], 0.16)
        elif n > 224:
            col = mix(col, CONC[0], 0.2)
        if w >= 17.5:
            col = mix(col, CONC[6], 0.25)
        return col

    drum(t, DC_CX, DC_RX, DC_TOP, DC_BOT, DC_RY, wall)
    for x in (9, 10, 15, 16, 20, 21):                # air vents round the foot
        e = DC_RY * math.sqrt(max(0.0, 1 - ((x + 0.5 - DC_CX) / DC_RX) ** 2))
        t.put(x, int(DC_BOT - 2 + e), HOLE)
    # the top of the concrete body
    disc(t, DC_CX, DC_TOP, DC_RX, DC_RY, lambda fx, fy, r: step(CONC, 0 if fy < 0.1 and fx < 0.5 else 1))
    if open_:
        disc(t, DC_CX, DC_TOP, DC_RX - 2.0, DC_RY - 0.8, lambda fx, fy, r: (
            step(STEEL, 3 if fy < 0 else 1) if r > 0.74             # the liner's lip
            else (30, 32, 38) if fy < -0.1 else HOLE))              # and the dark inside
        t.put(13, 8, (52, 56, 64))                                  # a glint down the liner wall
        t.put(14, 7, (44, 48, 56))
        lid_disc(t, 24.0, 26.5, 6.0, 2.4, 2, bolts=False)                        # the lid lying beside it
        lug(t, 21, 24)
        lug(t, 26, 24)
    else:
        lid_disc(t, DC_CX, DC_TOP - 2.0, DC_RX - 1.0, DC_RY - 0.4, 2)
        lug(t, 10, 4)
        lug(t, 19, 4)
    trefoil(t, 12, 15)
    t.outline()
    return t.im


# ------------------------------------------------------------------- debris --

DEBRIS = (
    # (x, y, rows of a chunk: G light grey, g grey, d dark, k charred)
    (4, 6, ('.Gg', 'ggd', '.dk')),
    (13, 3, ('gd', 'dk')),
    (22, 5, ('.Ggg.', 'Ggddk', '.dkk.')),
    (8, 13, ('.GGgg.', 'Gggddk', 'gddkkk', '.dkk..')),
    (18, 12, ('gd', 'kk')),
    (25, 15, ('.gd', 'gdk')),
    (3, 20, ('gg.', 'gdk', '.kk')),
    (14, 20, ('..Gg...', '.Gggdd.', 'Gggddkk', 'gddkkk.', '.kk....')),
    (24, 24, ('Gg', 'gd', 'dk')),
    (8, 27, ('gdd', '.kk')),
    (19, 28, ('gd.', 'dkk')),
    (28, 8, ('g', 'k')),
    (1, 13, ('gd',)),
)
DEBRIS_TONE = {'G': CONC[2], 'g': CONC[4], 'd': CONC[6], 'k': (30, 28, 27)}
DEBRIS_EMBERS = ((11, 15, 0), (16, 23, 1), (23, 6, 1), (5, 21, 2), (25, 25, 2), (19, 13, 0), (12, 29, 2))
DEBRIS_SOOT = ((7, 9), (8, 10), (15, 7), (20, 9), (21, 16), (22, 17), (6, 17), (12, 19), (13, 18), (22, 21),
               (10, 24), (17, 26), (27, 20), (28, 21), (3, 26), (15, 15), (16, 16), (26, 11), (5, 12))


def debris():
    t = Tile()
    for x, y, rows in DEBRIS:
        for dy, row in enumerate(rows):
            for dx, c in enumerate(row):
                if c != '.':
                    t.put(x + dx, y + dy, DEBRIS_TONE[c])
    t.outline()
    for x, y, k in DEBRIS_EMBERS:                    # still-glowing specks
        t.put(x, y, FIRE[k])
        for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            t.tint(x + dx, y + dy, GLOW, 0.35)
    for i, (x, y) in enumerate(DEBRIS_SOOT):         # scorch and grit on the floor between
        if t.get(x, y) is None:
            t.put(x, y, SOOT if i % 3 else (52, 50, 48), 150 if i % 2 else 105)
    return t.im


# -------------------------------------------------------------------- items --

def fuel_slug(spent=False):
    t = Tile()
    ramp = SPENT if spent else ALU
    x0, x1, y0, y1 = 9, 21, 13, 18
    h = y1 - y0 + 1
    for y in range(y0, y1 + 1):
        s = roll((y - y0 + 0.5) / h)
        for x in range(x0, x1 + 1):
            if x == x0 and y in (y0, y1):
                continue                             # the rounded far end
            k = s
            if x in (x0 + 2, x1 - 1):
                k += 2                               # the crimped seams of the can
            elif x in (x0 + 3,):
                k = max(0, k - 1)
            col = step(ramp, k)
            if spent:
                n = noise(x, y, 61)
                if n > 190:
                    col = mix(col, (112, 78, 52), 0.5)       # heat stain
                elif n < 50:
                    col = mix(col, (52, 62, 96), 0.45)       # oxide bloom
            t.put(x, y, col)
    # the near end: the dark slug showing in the can's mouth
    disc(t, x1 + 1.0, (y0 + y1 + 1) / 2.0, 1.6, h / 2.0, lambda fx, fy, r: (
        step(ramp, 2 if fy < 0 else 4) if r > 0.8 else (62, 62, 66) if fx + fy < 0 else (44, 44, 48)))
    edge = t.outline()
    if spent:                                        # a faint blue-white glow hugging it
        halo = set()
        for x, y in edge:
            t.put(x, y, mix(OUTLINE, CHERENKOV[3], 0.3))
            for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1), (1, 1), (-1, -1), (1, -1), (-1, 1)):
                if t.get(x + dx, y + dy) is None:
                    halo.add((x + dx, y + dy, abs(dx) + abs(dy)))
        for x, y, k in sorted(halo, key=lambda h_: -h_[2]):
            t.put(x, y, CHERENKOV[0] if k == 1 else CHERENKOV[1], 150 if k == 1 else 80)
    return t.im


def yellowcake():
    t = Tile()
    cx, rx, top, ry = 16.0, 5.5, 13.5, 2.0

    def wall(nx, w, x):
        s = round_shade(nx) + 1
        if 3 <= w < 4 or 7 <= w < 8:
            s = max(0, s - 2)                        # rolled ribs
        elif 4 <= w < 5 or 8 <= w < 9:
            s += 1
        return step(IRON, s)

    drum(t, cx, rx, top, 24.5, ry, wall)
    disc(t, cx, top, rx, ry, lambda fx, fy, r: step(STEEL, 1 if fy < 0 else 2) if r > 0.8 else YELLOW[2])
    for x in range(11, 21):                          # the powder heaped above the rim
        nx = (x + 0.5 - cx) / 5.0
        hgt = int(round(4.6 * (1 - nx * nx)))
        for i in range(hgt):
            y = 13 - i
            k = 1 + (nx > 0.1) + (i < 1) - (nx < -0.2 and i >= hgt - 2)
            if noise(x, y, 71) > 215:
                k += 1
            t.put(x, y, step(YELLOW, k))
    for x, y in ((14, 10), (15, 9), (13, 11)):
        t.put(x, y, YELLOW[0])
    for x, y, k in ((21, 25, 1), (22, 26, 2), (20, 26, 1), (23, 26, 3), (21, 26, 2), (10, 26, 2), (9, 26, 3),
                    (12, 17, 1), (12, 18, 2), (19, 16, 2)):
        t.put(x, y, YELLOW[k])                       # powder spilled down the side and on the floor
    t.outline()
    return t.im


WASTE_ROWS = ((8, 14, 17), (9, 14, 18), (10, 15, 17), (11, 13, 19), (12, 11, 21), (13, 10, 22), (14, 9, 23),
              (15, 9, 23), (16, 8, 23), (17, 8, 23), (18, 9, 24), (19, 9, 24), (20, 9, 23), (21, 8, 23),
              (22, 8, 23), (23, 9, 24), (24, 9, 23), (25, 10, 22), (26, 12, 21))
WASTE_FOLDS = ((12, 13, 17), (20, 12, 16), (11, 21, 25), (21, 20, 25), (16, 22, 26))


def waste():
    t = Tile()
    for y, x0, x1 in WASTE_ROWS:
        for x in range(x0, x1 + 1):
            fx = (x - x0) / float(max(1, x1 - x0))
            fy = (y - 8) / 18.0
            s = 0.4 + fx * 3.2 + fy * 1.6
            if x == x0:
                s = 1
            n = noise(x, y, 81)
            if n > 215:
                s -= 1
            elif n < 36:
                s += 1
            t.put(x, y, step(SACK, s))
    for x, y0, y1 in WASTE_FOLDS:                    # creases in the cloth
        for y in range(y0, y1):
            t.tint(x, y, SACK[5], 0.45)
            t.tint(x - 1, y, SACK[0], 0.3)
    for x in range(15, 18):                          # the tie
        t.put(x, 10, (122, 96, 58) if x < 17 else (84, 64, 38))
    t.put(18, 11, (122, 96, 58))
    t.put(15, 8, FIRE[1])                            # what is inside, glowing in the mouth
    t.put(16, 8, FIRE[0])
    t.put(15, 9, FIRE[2])
    t.put(16, 9, FIRE[1])
    t.put(17, 9, FIRE[3])
    trefoil(t, 14, 16, big=False)
    t.outline()
    for x, y, a in ((15, 7, 110), (16, 7, 130), (14, 7, 55), (17, 7, 70), (15, 6, 45), (16, 6, 55),
                    (13, 8, 60), (18, 8, 60)):
        t.veil(x, y, GLOW, a)
    for x, y in ((14, 9), (18, 9), (14, 11), (16, 11), (17, 11), (15, 11)):
        t.tint(x, y, GLOW, 0.35)
    return t.im


# ------------------------------------------------------------------- sheet --

def all_states():
    """[(name, frames, delay)]"""
    return [
        ('graphite_pile', [graphite_pile()], 0),
        ('graphite_pile_on', [graphite_pile('on', f) for f in range(FRAMES)], DELAY),
        ('graphite_pile_melted', [graphite_pile('melted')], 0),
        ('graphite_pile_entombed', [entombed_pile()], 0),
        ('uranium_mill', [uranium_mill()], 0),
        ('fuel_bench', [fuel_bench()], 0),
        ('fuel_pool', [fuel_pool()], 0),
        ('fuel_pool_full', [fuel_pool(True)], 0),
        ('dry_cask', [dry_cask()], 0),
        ('dry_cask_open', [dry_cask(True)], 0),
        ('debris', [debris()], 0),
        ('fuel_slug', [fuel_slug()], 0),
        ('fuel_slug_spent', [fuel_slug(True)], 0),
        ('yellowcake', [yellowcake()], 0),
        ('waste', [waste()], 0),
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
    most = max(len(frames) for _, frames, _ in states)
    width = label_w + most * cell + pad + SIZE + pad * 2
    out = Image.new('RGBA', (width, head + len(states) * cell + pad), (38, 40, 46, 255))
    draw = ImageDraw.Draw(out)
    draw.text((label_w + 4, 4), '4x, one cell per frame', fill=(220, 220, 220))
    draw.text((label_w + most * cell + 2, 4), '1x', fill=(220, 220, 220))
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
        out.paste(tile, (label_w + most * cell + pad, y + (cell - SIZE) // 2))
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
        only = arg(argv, '--preview-states', None)   # a comma-separated list of name prefixes
        if only:
            states = [st for st in states if st[0].startswith(tuple(only.split(',')))]
        preview(arg(argv, '--preview', None), states)
        print('wrote preview %s' % arg(argv, '--preview', None))


if __name__ == '__main__':
    main(sys.argv[1:])
