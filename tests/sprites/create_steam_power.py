"""Hand-placed sprites for steam power plant machines and power stations:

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
      turbo_alternator          a ribbed, tapering steam turbine casing coupled
                                to a finned green alternator on a steel
                                bedplate: steam inlet and stop valve on top, a
                                terminal box with an indicator lamp, a small
                                exciter on the shaft end. Idle.
      turbo_alternator_on       3 frames, delay 2: the lamp lit green, the
                                coupling a blur, a wisp at the gland.
      steam_turbine             a smaller turbine casing and gearbox driving a
                                big spoked belt pulley (for line shafts), on a
                                brick bed. Idle.
      steam_turbine_on          3 frames, delay 2: the pulley spokes turning
                                and a wisp at the gland.
      cooling_tower             a hyperboloid concrete tower - flared base,
                                narrow waist, open lipped top - on its ring of
                                legs over a dark water basin.
      furnace_open_off          the boiler firebox (state names as the furnace
                                code sets them): a brick setting between iron
                                buckstays with a cast firing mouth, the heavy
                                door swung wide, an ash pit, a flue collar and
                                a forced-draught scroll fan ducted under the
                                grate. Cold.
      furnace_open_on           3 frames, delay 2: fire in the mouth, its glow
                                on the brickwork, the fan runner a blur.
      geothermal_well           a cased bore on a rough concrete pad among
                                rock: master valve, flow cross, a wing valve on
                                the flow line to the right, red handwheels, a
                                pressure gauge and a vent cock on the cap. Idle.
      geothermal_well_on        3 frames, delay 2: steam hissing from the vent.
      supercritical_boiler      a boiler house block of steel cladding panels
                                with lagged risers, a lagged main header across
                                the top, a control panel (lamps, gauge,
                                switches), an inspection port and a vent. Idle.
      supercritical_boiler_on   3 frames, delay 2: lamps lit, heat glowing in
                                the inspection port, a wisp at the vent.
      supercritical_boiler_cracked  a cladding panel blown out over burst
                                tubes, the header and a riser split, soot,
                                lamps and gauge dead.
      atmospheric_engine        an early-1700s Newcomen engine: a tall narrow
                                brick engine house under a slate roof, its near
                                wall cut away to show the open-topped iron
                                cylinder standing on a low domed haystack
                                boiler in its brick setting; the great oak
                                beam with arch heads rocks on the bob wall and
                                hangs chain and pump rods down a stone-curbed
                                shaft mouth outside. Still.
      atmospheric_engine_on     4 frames, delay 3: the beam rocks (outer end
                                up, level, down, level), the pump rods and
                                their coupling moving with it, a faint puff at
                                the cylinder, a dim firebox glow.
      beam_engine               a 1770s-80s Watt rotative beam engine on a
                                stone bed: a fish-bellied iron beam on a
                                column, the cylinder and valve chest under one
                                end, a connecting rod from the other down to
                                the crank of a large five-armed flywheel. Still.
      beam_engine_on            4 frames, delay 2: the beam rocking, the crank
                                and flywheel arms turning, a faint wisp at the
                                cylinder.

Every pixel is placed by this script from the fixed palettes below (Pillow
only); no external or generated artwork. The iron greys are those of the iron
furnace in icons/obj/engines32.dmi and the pipes in icons/obj/machines/pipes.dmi,
the brick is the dark red of the steam engine's flywheel there, so the boilers
stand beside the existing furnace, engine and pipework; the alternator's green
is that steam engine's frame and the tower's concrete greys are the concrete
halfwall's in icons/obj/structures.dmi. The early engines add one oak ramp for
their timber; the beam engine's beam is that machine green and its flywheel rim
the firebrick red, as on the steam engine. Light comes from the
upper left; each machine gets the same near-black outline as its neighbours.

Run with Pillow to reproduce the sheet:

    python3 tests/sprites/create_steam_power.py [--out icons/obj/steam_power.dmi]
        [--check] [--preview <png> [--preview-states <prefix,prefix,...>]]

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
# the steam engine's dark machine green (engines32.dmi), one lighter face added
GREEN = [(66, 98, 74), (51, 77, 58), (43, 66, 49), (37, 56, 44), (32, 47, 35), (24, 35, 27), (17, 25, 19)]
# poured concrete: the greys of the concrete halfwall in icons/obj/structures.dmi
CONC = [(172, 171, 169), (160, 160, 160), (142, 139, 138), (126, 124, 122), (109, 108, 107), (86, 84, 79),
        (64, 62, 59)]
ROCK = [(128, 120, 108), (100, 94, 84), (76, 72, 66), (56, 53, 50), (42, 40, 38)]
# aluminium-clad pipe lagging
LAG = [(214, 214, 206), (186, 186, 178), (156, 156, 150), (126, 126, 122), (98, 98, 96), (74, 74, 74),
       (54, 54, 56)]
# machined turbine casings: the furnace iron, a step brighter
CAST = [(138, 138, 136), (116, 116, 116), (98, 98, 98), (83, 83, 83), (70, 70, 70), (57, 57, 57), (45, 45, 45),
        (32, 32, 32)]
RED = [(196, 56, 42), (146, 36, 28), (94, 24, 20)]            # valve handwheels
BELT = [(120, 86, 48), (83, 54, 8), (59, 38, 4)]              # leather belting (the turbine's browns)
WOOD = [(176, 128, 74), (144, 100, 54), (114, 77, 40), (86, 57, 29), (60, 40, 21)]    # oak beam and rods
LAMP_ON = {'g': (96, 236, 104), 'r': (244, 74, 54), 'a': (252, 196, 64)}
LAMP_OFF = {'g': (28, 60, 34), 'r': (76, 26, 22), 'a': (82, 62, 24)}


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


# ------------------------------------------------- station shared parts --

def roll(f):
    """Shade index down a horizontal round body, 0 at its top edge to 1 underneath."""
    for limit, s in ((0.10, 4), (0.20, 2), (0.36, 0), (0.50, 1), (0.64, 2), (0.76, 3), (0.88, 5)):
        if f < limit:
            return s
    return 6


def barrel(t, x0, x1, cy, half, ramp, ribs=(), fins=False):
    """A body of revolution on a horizontal axis at height cy; half(x) is its radius."""
    for x in range(x0, x1 + 1):
        h = half(x)
        for y in range(int(math.floor(cy - h + 0.5)), int(math.floor(cy + h + 0.5))):
            s = roll((y + 0.5 - (cy - h)) / (2.0 * h))
            if x in ribs:
                s = max(0, s - 1)                    # a raised rib or flange
            elif (x - 1) in ribs:
                s += 1                               # its shadow
            if fins and y % 2 == 0:
                s += 2                               # the gap between two cooling fins
            t.put(x, y, step(ramp, s))


def column(t, x0, x1, y0, y1, ramp, bands=()):
    """An upright pipe, lit from the left."""
    w = x1 - x0 + 1
    table = {1: (1,), 2: (0, 3), 3: (1, 0, 4), 4: (1, 0, 2, 5), 5: (2, 0, 1, 3, 5), 6: (2, 0, 1, 2, 4, 5)}[w]
    for y in range(y0, y1 + 1):
        for x in range(x0, x1 + 1):
            s = table[x - x0]
            if y in bands:
                s += 2
            elif (y + 1) in bands:
                s = max(0, s - 1)
            t.put(x, y, step(ramp, s))


def lamp(t, x, y, kind, lit, pulse=0):
    if lit:
        col = LAMP_ON[kind]
        t.put(x, y, mix(col, (255, 255, 255), 0.25 if pulse else 0.0))
    else:
        t.put(x, y, LAMP_OFF[kind])


def lamp_halo(t, x, y, kind, strength=0.32):
    for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
        if t.get(x + dx, y + dy) not in (None, OUTLINE):
            t.tint(x + dx, y + dy, LAMP_ON[kind], strength)


def handwheel_edge(t, x, y0, y1):
    """A red valve handwheel seen edge on."""
    for y in range(y0, y1 + 1):
        t.put(x, y, step(RED, 0 if y < y0 + 2 else 1 if y < y1 else 2))


def plume(t, x, y, frame, height=7, seed=61):
    """A hissing jet of steam from a vent at (x, y), spreading as it rises."""
    for dy in range(1, height + 1):
        spread = (dy + 1) // 3
        sway = (0, 1, -1)[(frame + dy // 3) % 3] if dy > 2 else 0
        for dx in range(-spread, spread + 1):
            n = noise(x + dx + frame * 5, dy + frame * 3, seed) / 255.0
            a = 235 - dy * 24 - abs(dx) * 38 + int(n * 50) - 25
            if dy > 3 and n < 0.22:
                continue
            if a > 30:
                t.veil(x + dx + sway, y - dy, (244, 246, 246), min(230, a))


# -------------------------------------------------------- turbo-alternator --

TA_CY = 18.0
TA_LAMP = (22, 9)


def turbo_alternator(mode='cold', frame=0):
    t = Tile()
    # bedplate and the pedestals standing on it
    t.rect(1, 27, 30, 27, IRON[2])
    t.rect(1, 28, 30, 28, IRON[5])
    t.rect(1, 29, 30, 29, IRON[6])
    for x in range(3, 30, 5):
        t.put(x, 27, IRON[0])                        # holding-down bolts
    for x0, x1, y0 in ((1, 3, 21), (6, 7, 24), (12, 14, 25), (19, 20, 25), (25, 26, 25), (28, 29, 22)):
        for y in range(y0, 27):
            for x in range(x0, x1 + 1):
                t.put(x, y, step(IRON, 3 if x == x0 else 5))
    # the turbine casing: small at the high-pressure end, swelling to the exhaust
    barrel(t, 4, 15, TA_CY, lambda x: 3.5 + (x - 4) * 3.5 / 11.0, CAST, ribs=(4, 7, 10, 13, 15))
    for x in range(4, 16):                           # the bolted joint along the centre line
        t.put(x, 17, CAST[0] if x % 2 else CAST[2])
        t.put(x, 18, CAST[6])
    # gland and bearing at the high-pressure end
    barrel(t, 1, 3, TA_CY, lambda x: 2.0, PLATE)
    t.put(3, 15, BRASS[1])                           # the gland
    # steam inlet from above, with its stop valve
    column(t, 6, 8, 5, 13, IRON)
    for x in range(5, 10):
        t.put(x, 5, step(IRON, 0 if x < 8 else 2))   # top flange
        t.put(x, 12, step(IRON, 1 if x < 8 else 3))  # chest flange
    t.put(6, 9, BRASS[0])
    t.put(7, 9, BRASS[1])
    t.put(8, 9, BRASS[2])
    t.put(9, 9, IRON[2])                             # valve spindle
    handwheel_edge(t, 10, 7, 11)
    # the coupling
    barrel(t, 16, 17, TA_CY, lambda x: 3.0, IRON)
    if mode == 'on':                                 # spinning: the bolt heads smear into bands
        for y in range(15, 21):
            k = (y + frame) % 3
            t.put(16, y, step(IRON, (0, 2, 4)[k]))
            t.put(17, y, step(IRON, (1, 3, 5)[k]))
    else:
        for y, c in ((15, 0), (16, 5), (18, 0), (19, 5)):
            t.put(16, y, IRON[c])
        t.put(17, 17, IRON[0])
        t.put(17, 20, IRON[6])
    # the alternator: finned green frame between two end bells
    barrel(t, 19, 26, TA_CY, lambda x: 6.5, GREEN, fins=True)
    barrel(t, 18, 18, TA_CY, lambda x: 5.5, IRON)
    barrel(t, 27, 27, TA_CY, lambda x: 5.5, IRON)
    # terminal box with the indicator lamp
    t.rect(20, 8, 25, 11, PLATE[2])
    for x in range(20, 26):
        t.put(x, 8, PLATE[0])
        t.put(x, 11, PLATE[4])
    lamp(t, TA_LAMP[0], TA_LAMP[1], 'g', mode == 'on', frame == 1)
    t.put(24, 9, BRASS[0])                           # terminals
    t.put(24, 10, BRASS[2])
    # the exciter on the shaft end
    barrel(t, 28, 30, TA_CY, lambda x: 3.0 if x < 30 else 2.0, PLATE, ribs=(28,))
    t.put(29, 17, BRASS[1])
    t.outline()
    if mode == 'on':
        lamp_halo(t, TA_LAMP[0], TA_LAMP[1], 'g')
        wisp(t, 2, 15, frame)
    return t.im


# ----------------------------------------------------------- steam turbine --

ST_HUB = (23.0, 16.0)
ST_R = 7.6


def pulley(t, cx, cy, r, angle):
    """A spoked belt pulley, face on."""
    for y in range(int(cy - r) - 1, int(cy + r) + 2):
        for x in range(int(cx - r) - 1, int(cx + r) + 2):
            fx, fy = x + 0.5 - cx, y + 0.5 - cy
            d = math.hypot(fx, fy)
            if d > r:
                continue
            lit = (fx + fy) / max(d, 0.01)           # -1.4 upper left .. 1.4 lower right
            if d > r - 1.1:
                col = step(BELT, 0 if lit < -0.5 else 1 if lit < 0.6 else 2)      # the belt on the rim
            elif d > r - 2.0:
                col = step(IRON, 0 if lit < -0.6 else 2 if lit < 0.5 else 5)
            elif d < 1.5:
                col = step(BRASS, 0 if lit < -0.3 else 1 if lit < 0.8 else 2)
            else:
                off = min(abs(fx * math.sin(angle + k * math.pi / 2) - fy * math.cos(angle + k * math.pi / 2))
                          for k in range(2))         # distance from the nearest of four spokes
                if off >= 0.62:
                    continue
                col = step(IRON, 1 if lit < 0 else 3)
            t.put(x, y, col)


def steam_turbine(mode='cold', frame=0):
    t = Tile()
    bricks(t, 2, 25, 29, 30, seed=2)
    for x in range(2, 30):
        t.tint(x, 25, BRICK[0], 0.35)
    # pedestals
    for x0, x1, y0 in ((2, 3, 20), (6, 7, 22), (11, 12, 22)):
        for y in range(y0, 25):
            for x in range(x0, x1 + 1):
                t.put(x, y, step(IRON, 3 if x == x0 else 5))
    # the pulley's bearing stand, behind the wheel
    for y in range(23, 25):
        for x in range(21, 25):
            t.put(x, y, step(IRON, 5 if x < 24 else 7))
    # the casing
    barrel(t, 4, 12, 17.0, lambda x: 3.5 + (x - 4) * 2.0 / 8.0, CAST, ribs=(4, 7, 10, 12))
    for x in range(4, 13):
        t.put(x, 16, CAST[0] if x % 2 else CAST[2])
        t.put(x, 17, CAST[6])
    barrel(t, 2, 3, 17.0, lambda x: 2.0, PLATE)
    t.put(3, 15, BRASS[1])
    # inlet and governor valve
    column(t, 6, 7, 7, 13, IRON)
    for x in range(5, 9):
        t.put(x, 7, step(IRON, 0 if x < 7 else 2))
    t.put(6, 10, BRASS[0])
    t.put(7, 10, BRASS[1])
    t.put(8, 10, IRON[2])
    handwheel_edge(t, 9, 8, 12)
    # gearbox and shaft to the wheel
    t.rect(13, 13, 15, 21, PLATE[2])
    for y in range(13, 22):
        t.put(13, y, PLATE[0])
        t.put(15, y, PLATE[4])
    for x in range(13, 16):
        t.put(x, 13, PLATE[0])
        t.put(x, 21, PLATE[4])
    t.put(14, 15, IRON[0])
    t.put(14, 19, IRON[0])
    for y in range(22, 25):
        t.put(13, y, IRON[3])
        t.put(14, y, IRON[5])
        t.put(15, y, IRON[5])
    pulley(t, ST_HUB[0], ST_HUB[1], ST_R, math.radians(15 + (frame * 30 if mode == 'on' else 0)))
    t.outline()
    if mode == 'on':
        wisp(t, 3, 14, frame)
    return t.im


# ------------------------------------------------------------ cooling tower --

CT_CX, CT_WAIST_Y, CT_WAIST, CT_K = 16.0, 9.0, 8.4, 13.6


def ct_half(y):
    return CT_WAIST * math.sqrt(1.0 + ((y + 0.5 - CT_WAIST_Y) / CT_K) ** 2)


def cooling_tower():
    t = Tile()
    # the basin: a low concrete wall round dark water
    for x in range(1, 31):
        t.put(x, 28, (24, 38, 54) if noise(x, 0, 71) > 60 else (58, 92, 122))
        t.put(x, 29, step(CONC, 1 if x < 12 else 2 if x < 22 else 4))
        t.put(x, 30, step(CONC, 4 if x < 22 else 5))
    # the shell
    for y in range(2, 26):
        h = ct_half(y)
        for x in range(int(math.floor(CT_CX - h + 0.5)), int(math.floor(CT_CX + h + 0.5))):
            nx = (x + 0.5 - CT_CX) / h
            if nx < -0.84:
                s = 3
            elif nx < -0.60:
                s = 1
            elif nx < -0.28:
                s = 0
            elif nx < 0.02:
                s = 1
            elif nx < 0.34:
                s = 2
            elif nx < 0.62:
                s = 3
            elif nx < 0.84:
                s = 4
            else:
                s = 5
            col = step(CONC, s)
            n = noise(x, y, 72)
            if n < 40:
                col = mix(col, CONC[6], 0.14)        # weathered concrete
            elif n > 225:
                col = mix(col, CONC[0], 0.25)
            if y % 5 == 1:
                col = mix(col, CONC[6], 0.16)        # the lift lines of the pour
            if y < 6:
                col = mix(col, CONC[6], 0.10 * (6 - y) / 4.0)
            t.put(x, y, col)
    for x, y0, y1 in ((11, 5, 12), (19, 4, 9), (22, 6, 15), (14, 4, 7)):      # rain streaks from the lip
        for y in range(y0, y1):
            t.tint(x, y, CONC[6], 0.22)
    # the open top: a dark throat inside a lit rim
    rx = ct_half(2)
    for y in range(0, 8):
        for x in range(SIZE):
            fx, fy = (x + 0.5 - CT_CX) / rx, (y + 0.5 - 3.5) / 2.5
            r = math.hypot(fx, fy)
            if r > 1.0:
                continue
            if r > 0.80 or (fy > 0 and r > 0.62):
                col = step(CONC, 0 if fy > 0 and fx < 0.5 else 1 if fy > 0 else 3)
            elif fy < -0.25:
                col = step(CONC, 5 if fx < 0.3 else 4)   # the far wall of the throat, in shade
            else:
                col = mix((38, 38, 42), CONC[6], max(0.0, -fy) * 2.0)
            t.put(x, y, col)
    # the legs it stands on, air between them
    for y in range(26, 28):
        h = ct_half(y)
        for x in range(int(math.floor(CT_CX - h + 0.5)), int(math.floor(CT_CX + h + 0.5))):
            k = (x + (y - 26)) % 3 if x < CT_CX else (x - (y - 26)) % 3
            t.put(x, y, step(CONC, 2 if x < 12 else 3 if x < 22 else 5) if k == 0 else (26, 28, 32))
    h = ct_half(25)
    for x in range(int(math.floor(CT_CX - h + 0.5)), int(math.floor(CT_CX + h + 0.5))):
        t.tint(x, 25, CONC[6], 0.3)                  # the ring beam's underside
    t.outline()
    return t.im


# ------------------------------------------------------------ boiler firebox --

FB_MOUTH = (8, 14, 16, 21)
FB_FAN = (26.5, 21.5)


def firebox(mode='off', frame=0):
    t = Tile()
    # brick setting between iron buckstays, on an iron plinth
    bricks(t, 3, 9, 21, 28, seed=3)
    for y in range(9, 29):
        for x in range(17, 22):
            t.tint(x, y, BRICK[4], 0.25)
        t.put(3, y, IRON[1])
        t.put(4, y, IRON[4])
        t.put(20, y, IRON[3])
        t.put(21, y, IRON[6])
    for x in range(3, 22):                           # tie bars
        t.put(x, 11, IRON[2] if x % 3 else IRON[0])
        t.put(x, 24, IRON[3] if x % 3 else IRON[1])
    t.rect(2, 29, 22, 29, IRON[3])
    t.rect(2, 30, 22, 30, IRON[6])
    # cast top plate and the flue collar
    for x in range(2, 23):
        t.put(x, 7, step(PLATE, 0 if x < 16 else 1))
        t.put(x, 8, PLATE[3])
    column(t, 9, 14, 2, 6, IRON, bands=(4,))
    for x in range(8, 16):
        t.put(x, 6, step(IRON, 0 if x < 12 else 3))
    for x in range(9, 15):
        t.put(x, 2, IRON[6] if 9 < x < 14 else IRON[2])   # looking into the flue
    # the firing mouth in its cast frame
    x0, y0, x1, y1 = FB_MOUTH
    t.rect(x0 - 2, y0 - 2, x1 + 2, y1 + 2, PLATE[3])
    for x in range(x0 - 2, x1 + 3):
        t.put(x, y0 - 2, PLATE[0])
        t.put(x, y1 + 2, PLATE[4])
    for y in range(y0 - 1, y1 + 2):
        t.put(x0 - 2, y, PLATE[1])
    for x, y in ((x0 - 1, y0 - 1), (x1 + 1, y0 - 1), (x0 - 1, y1 + 1), (x1 + 1, y1 + 1)):
        t.put(x, y, IRON[0])                         # frame bolts
    t.rect(x0, y0, x1, y1, HOLE)
    for y in range(y0, y1 + 1):                      # the firebrick lining, seen through the mouth
        t.put(x0, y, step(BRICK, 3 if (y - y0) % 2 else 4))
        t.put(x1, y, BRICK[4])
    for x in range(x0, x1 + 1):
        t.put(x, y0, BRICK[4] if x % 3 else MORTAR)
    if mode == 'on':
        flames(t, x0 + 1, y0 + 1, x1 - 1, y1 - 1, frame, 35)
        for x in range(x0 + 1, x1):
            t.put(x, y1, step(FIRE, 2 if x % 2 else 3))  # the bars glowing under the bed
        for y in range(y0, y1 + 1):
            t.tint(x0, y, GLOW, 0.45)
            t.tint(x1, y, GLOW, 0.3)
    else:
        for x in range(x0 + 1, x1):
            t.put(x, y1, IRON[5] if x % 2 else IRON[7])  # cold fire bars
            if noise(x, 1, 36) > 110:
                t.put(x, y1 - 1, (30, 28, 28))           # dead clinker
    # the heavy door, swung wide and seen edge on
    for y in range(y0 - 2, y1 + 3):
        t.put(4, y, step(IRON, 0 if y < y0 + 1 else 1))
        t.put(5, y, IRON[5])
    t.put(4, y0 + 3, BRASS[1])                       # latch
    t.put(5, y0 - 1, IRON[7])
    t.put(5, y1 + 1, IRON[7])                        # hinges
    # ash pit
    t.rect(9, 26, 15, 27, HOLE)
    for x in range(8, 17):
        t.put(x, 25, PLATE[1])
    t.put(8, 26, PLATE[3])
    t.put(8, 27, PLATE[3])
    t.put(16, 26, PLATE[4])
    t.put(16, 27, PLATE[4])
    # forced-draught fan: a scroll casing blowing under the grate
    t.rect(21, 24, 27, 27, IRON[3])                  # the duct into the ash pit
    for x in range(21, 28):
        t.put(x, 24, IRON[1])
        t.put(x, 27, IRON[6])
    t.put(23, 25, IRON[0])
    t.put(23, 26, IRON[5])                           # duct flange
    for x in (25, 29):
        for y in range(27, 31):
            t.put(x, y, IRON[5])
    cx, cy = FB_FAN
    for y in range(15, 28):
        for x in range(20, 32):
            fx, fy = x + 0.5 - cx, y + 0.5 - cy
            d = math.hypot(fx, fy)
            if d > 5.0:
                continue
            lit = (fx + fy) / max(d, 0.01)
            if d > 3.9:
                col = step(IRON, 0 if lit < -0.6 else 2 if lit < 0.5 else 5)
            elif d > 2.8:
                col = step(PLATE, 1 if lit < 0 else 3)
            elif d > 1.2:
                if mode == 'on':                     # the runner a blur
                    col = step(IRON, 5 + ((x + y + frame) % 2))
                else:
                    a = math.atan2(fy, fx)
                    col = IRON[4] if abs(math.sin(a * 2.0)) < 0.45 else IRON[7]
            else:
                col = step(BRASS, 0 if lit < 0 else 2)
            t.put(x, y, col)
    t.outline()
    if mode == 'on':
        mouth = set((x, y) for x in range(x0, x1 + 1) for y in range(y0, y1 + 1))
        glow(t, (x0 + x1 + 1) / 2.0, (y0 + y1 + 1) / 2.0, 9.0 - (frame == 1), 0.6 if frame != 1 else 0.48,
             skip=mouth)
    return t.im


# ----------------------------------------------------------- geothermal well --

GW_VENT = (15, 9)


def geothermal_well(mode='cold', frame=0):
    t = Tile()
    # a rough concrete pad among broken rock
    for x in range(3, 29):
        t.put(x, 27, step(CONC, 1 if noise(x, 0, 81) > 70 else 2))
        t.put(x, 28, step(CONC, 3 if noise(x, 1, 81) > 60 else 4))
        t.put(x, 29, step(CONC, 4 if noise(x, 2, 81) > 90 else 5))
        t.put(x, 30, CONC[6])
    for x, y in ((9, 28), (10, 29), (20, 28), (21, 28), (22, 29)):
        t.put(x, y, CONC[6])                         # cracks
    for bx, by, w, h, seed in ((1, 27, 5, 4, 1), (26, 26, 5, 5, 2), (6, 29, 3, 2, 3), (22, 29, 4, 2, 4)):
        for y in range(by, by + h):
            for x in range(bx, bx + w):
                if (x in (bx, bx + w - 1)) and y == by:
                    continue
                k = (y - by) + (x - bx) // 2 + (noise(x, y, 82 + seed) > 170)
                t.put(x, min(y, 30), step(ROCK, k - 1))
    # casing and casing head
    column(t, 14, 17, 24, 26, IRON)
    for x in range(11, 21):
        t.put(x, 25, step(IRON, 0 if x < 14 else 2 if x < 18 else 4))
        t.put(x, 26, step(IRON, 3 if x < 18 else 6))
    for x in (12, 15, 18):
        t.put(x, 25, IRON[6])                        # studs
    # master valve
    t.rect(13, 19, 18, 23, PLATE[2])
    for x in range(13, 19):
        t.put(x, 19, PLATE[0])
        t.put(x, 23, PLATE[4])
    for y in range(20, 23):
        t.put(13, y, PLATE[0])
        t.put(18, y, PLATE[4])
    t.put(15, 21, IRON[0])
    t.put(16, 21, IRON[5])
    t.rect(10, 21, 12, 21, IRON[1])                  # stem
    handwheel_edge(t, 9, 18, 24)
    # spool, then the flow cross
    column(t, 14, 17, 17, 18, IRON)
    t.rect(13, 13, 18, 16, PLATE[1])
    for x in range(13, 19):
        t.put(x, 13, PLATE[0])
        t.put(x, 16, PLATE[4])
    t.put(18, 14, PLATE[3])
    t.put(18, 15, PLATE[4])
    for x, y in ((13, 13), (18, 13), (13, 16), (18, 16)):
        t.put(x, y, IRON[6])
    # flow line to the right through a wing valve
    pipe_stub(t, 19, 13, 29, 15, 30)
    t.rect(21, 12, 25, 16, PLATE[2])
    for x in range(21, 26):
        t.put(x, 12, PLATE[0])
        t.put(x, 16, PLATE[4])
    t.put(25, 13, PLATE[4])
    t.put(25, 14, PLATE[4])
    t.put(25, 15, PLATE[4])
    t.put(23, 11, IRON[1])
    t.put(23, 10, IRON[2])                           # stem
    for x in range(21, 26):
        t.put(x, 9, step(RED, 0 if x < 23 else 1 if x < 25 else 2))   # its handwheel, from the side
    # pressure gauge on the left of the cross
    t.put(12, 14, BRASS[1])
    t.put(11, 14, BRASS[2])
    gauge(t, 8, 13)
    # upper spool, cap and the vent valve
    column(t, 14, 17, 11, 12, IRON)
    for x in range(13, 19):
        t.put(x, 10, step(IRON, 0 if x < 16 else 3))
    t.put(GW_VENT[0], GW_VENT[1], BRASS[0])
    t.put(GW_VENT[0] + 1, GW_VENT[1], BRASS[2])
    t.put(GW_VENT[0] + 2, GW_VENT[1], RED[0])        # vent cock
    t.outline()
    if mode == 'on':
        plume(t, GW_VENT[0], GW_VENT[1], frame, height=8)
        t.veil(GW_VENT[0] + 1, GW_VENT[1] - 1, (244, 246, 246), 150)
    return t.im


# ------------------------------------------------------ supercritical boiler --

SC_LAMPS = ((6, 20, 'r'), (8, 20, 'a'), (10, 20, 'g'))
SC_PORT = (15, 22)
SC_VENT = (5, 6)


def supercritical(mode='cold', frame=0):
    t = Tile()
    # the boiler house: steel cladding panels on a dark plinth
    for y in range(9, 29):
        for x in range(3, 29):
            s = 1 if x < 12 else 2 if x < 20 else 3
            if x in (3,):
                s = 0
            if x in (9, 15, 21):
                s += 2                               # panel joints
            elif x in (10, 16, 22):
                s -= 1
            if y in (15, 22):
                s += 2
            elif y in (16, 23):
                s = max(0, s - 1)
            if y == 9:
                s = 0
            t.put(x, y, step(WETSTEEL, s))
    t.rect(2, 29, 29, 29, IRON[4])
    t.rect(2, 30, 29, 30, IRON[6])
    for x in range(5, 9):                            # louvres
        for y in (11, 13):
            t.put(x, y, WETSTEEL[6])
    # insulated risers down the right-hand side
    for x0 in (20, 25):
        column(t, x0, x0 + 2, 8, 28, LAG, bands=(12, 18, 24))
        for y in range(9, 29):
            t.put(x0 + 3, y, WETSTEEL[5])            # their shadow on the cladding
    # the main header across the top, lagged, with bolted ends
    shell(t, 9, 2, 28, 8, LAG, bands=(14, 19, 24), cap=True)
    end_face(t, 9.0, 5.5, 2.0, 3.5, IRON)
    pipe_stub(t, 29, 4, 29, 6, 30)
    # the vent
    column(t, 4, 5, SC_VENT[1], 8, IRON)
    t.put(3, SC_VENT[1], IRON[1])
    t.put(6, SC_VENT[1], IRON[4])
    # control panel: three lamps, a gauge and switches
    t.rect(5, 18, 11, 26, IRON[6])
    t.rect(6, 19, 10, 25, IRON[5])
    for x in range(5, 12):
        t.put(x, 18, IRON[2])
    lit = mode == 'on'
    for i, (x, y, kind) in enumerate(SC_LAMPS):
        lamp(t, x, y, kind, lit and not (kind == 'a' and frame == 2), lit and (frame + i) % 3 == 0)
    if mode == 'cracked':
        for x, y, kind in SC_LAMPS:
            t.put(x, y, IRON[7])
    gauge(t, 6, 22, dead=(mode == 'cracked'))
    t.put(10, 22, DIAL[1])
    t.put(10, 24, DIAL[1])                           # switches
    t.put(10, 23, IRON[7])
    # inspection port
    px, py = SC_PORT
    for dx in range(-1, 3):
        for dy in range(-1, 3):
            if (dx in (-1, 2)) and (dy in (-1, 2)):
                continue
            t.put(px + dx, py + dy, step(BRASS, 0 if dx + dy < 1 else 1 if dx + dy < 3 else 2))
    for dx in range(2):
        for dy in range(2):
            if mode == 'on':
                t.put(px + dx, py + dy, step(FIRE, (dx + dy + frame) % 3 - (dx + dy == 0)))
            else:
                t.put(px + dx, py + dy, (28, 34, 42) if dx + dy else GLASS[1])
    if mode == 'cracked':
        soot(t, 15.0, 15.0, 9.5, 91, 0.42)
        soot(t, 18.0, 5.0, 5.0, 92, 0.4)
        # a cladding panel blown out, the burst tubes behind it
        for y in range(11, 20):
            for x in range(11, 19):
                edge = min(x - 11, 18 - x) + min(y - 11, 19 - y)
                if edge == 0 or (edge == 1 and noise(x, y, 93) > 120):
                    continue
                t.put(x, y, HOLE)
        for x, top, bot in ((12, 12, 14), (14, 11, 13), (16, 12, 15), (13, 17, 19), (15, 16, 19), (17, 17, 18)):
            for y in range(top, bot + 1):
                t.put(x, y, step(IRON, 1 if y == top or y == bot else 3))
        for x, y in ((13, 14), (15, 13), (17, 15), (14, 16), (16, 17)):
            t.put(x, y, TORN)                        # splayed tube ends
        t.put(px, py, HOLE)
        t.put(px + 1, py, IRON[6])                   # the port glass gone
        tear(t, ((21, 10), (20, 12), (22, 14), (21, 16)), TORN)
        tear(t, ((17, 2), (18, 4), (17, 6), (19, 8)), TORN)
        for x, y in ((10, 10), (19, 20), (11, 20), (18, 10)):
            t.tint(x, y, SOOT, 0.7)
    t.outline()
    if mode == 'on':
        for x, y, kind in SC_LAMPS:
            if not (kind == 'a' and frame == 2):
                lamp_halo(t, x, y, kind, 0.22)
        port = set((px + dx, py + dy) for dx in range(2) for dy in range(2))
        glow(t, px + 1.0, py + 1.0, 4.5 - (frame == 1) * 0.5, 0.6 if frame != 1 else 0.48, skip=port)
        wisp(t, SC_VENT[0], SC_VENT[1], frame)
    return t.im


# ------------------------------------------------------ early steam engines --

EARLY_FRAMES = 4
ROCK_K = (-2, 0, 2, 0)                               # the beam's outer end: up, level, down, level


def lean(x, pivot_x, arm, k):
    """How far a rocking beam's centre line sits below its pivot at column x."""
    return int(math.floor(k * (x - pivot_x) / float(arm) + 0.5))


def faint_wisp(t, x, y, frame, strength=0.55):
    """A thin puff for the low-pressure engines; nothing on the fourth frame."""
    if frame < len(WISPS):
        for dx, dy, a in WISPS[frame]:
            t.veil(x + dx, y + dy, (244, 246, 246), int(a * strength))


def ashlar(t, x0, y0, x1, y1, seed=0):
    """Dressed stone blocks: courses two pixels high under a lit top edge."""
    for y in range(y0, y1 + 1):
        course = (y - y0 + 1) // 2
        for x in range(x0, x1 + 1):
            joint = (x - x0 + course * 4) % 7 == 0
            if y == y0:
                col = ROCK[0]
            elif joint:
                col = ROCK[4]
            else:
                tone = 1 + (noise((x - x0 + course * 4) // 7, course, 40 + seed) % 3 == 0)
                col = step(ROCK, tone + ((y - y0) % 2 == 0))
            t.put(x, y, col)


AE_PIVOT = (17, 8)
AE_ARM = 10
AE_IN_X, AE_OUT_X = 8, 27                            # where the two chains hang
AE_DOOR = (7, 27, 9, 29)
AE_DARK = (36, 23, 19)                               # the far wall, seen through the cut-away side


def atmospheric_engine(mode='cold', frame=0):
    on = mode == 'on'
    k = ROCK_K[frame] if on else 0
    px, py = AE_PIVOT
    t = Tile()
    # the house, its near wall cut away: far wall, end wall, bob wall, boiler setting
    for y in range(4, 31):
        for x in range(4, 19):
            t.put(x, y, AE_DARK if (y // 2 + x // 4) % 5 else (44, 28, 23))
    bricks(t, 1, 4, 3, 30, seed=5)
    bricks(t, 14, 11, 18, 30, seed=6)
    bricks(t, 4, 25, 13, 30, seed=7)
    for x in range(4, 14):
        t.tint(x, 25, BRICK[0], 0.35)
    for y in range(11, 31):
        t.tint(14, y, BRICK[0], 0.3)
        t.tint(18, y, BRICK[4], 0.45)
    # slate roof
    for y in range(1, 4):
        for x in range(1 if y == 1 else 0, 19 if y == 1 else 20):
            t.put(x, y, step(IRON, (3, 4, 6)[y - 1] + (x % 4 == 0 and y < 3)))
    # the haystack boiler, domed, in its setting, and the firedoor under it
    for y, x0, x1 in ((21, 7, 9), (22, 6, 10), (23, 5, 11), (24, 5, 11)):
        for x in range(x0, x1 + 1):
            f = (x - x0) / float(max(1, x1 - x0))
            t.put(x, y, step(PLATE, (0 if y < 23 else 1) + (0 if f < 0.3 else 1 if f < 0.65 else 3)))
    x0, y0, x1, y1 = AE_DOOR
    for y in range(y0 - 1, y1 + 1):
        for x in range(x0 - 1, x1 + 2):
            t.put(x, y, step(IRON, 3 if x == x0 - 1 or y == y0 - 1 else 6))
    for y in range(y0, y1 + 1):
        for x in range(x0, x1 + 1):
            if on:
                n = noise(x + frame * 3, y + frame * 5, 71) % 3
                t.put(x, y, mix(step(FIRE, 1 + n - (y == y1)), HOLE, 0.18))
            else:
                t.put(x, y, HOLE)
    # the open-topped iron cylinder standing on the boiler
    column(t, 6, 10, 15, 20, IRON, bands=(18,))
    for x in range(5, 12):
        t.put(x, 14, step(IRON, 0 if x < 8 else 1 if x < 10 else 3))
    t.put(11, 19, BRASS[0])                          # the injection cock
    t.put(12, 19, BRASS[1])
    # plummer block on the bob wall
    for x in range(16, 19):
        t.put(x, 10, step(IRON, 1 if x < 18 else 4))
    # chains and rods
    iy = py + lean(AE_IN_X, px, AE_ARM, k)
    oy = py + lean(AE_OUT_X, px, AE_ARM, k)
    for y in range(iy + 3, 14):
        t.put(AE_IN_X, y, IRON[0] if y >= 12 or (y - iy) % 2 else IRON[3])
    for y in range(oy + 3, 25):
        if y < oy + 6:
            t.put(AE_OUT_X, y, IRON[0] if (y - oy) % 2 else IRON[3])
        else:
            t.put(AE_OUT_X, y, WOOD[1] if (y - oy) % 5 else WOOD[3])
    for x in range(AE_OUT_X - 1, AE_OUT_X + 2):      # the rod coupling, moving with the beam
        t.put(x, oy + 9, step(IRON, 0 if x < AE_OUT_X + 1 else 3))
        t.put(x, oy + 10, step(IRON, 3 if x < AE_OUT_X + 1 else 5))
    # the great beam with its arch heads
    for x in range(AE_IN_X + 1, AE_OUT_X):
        y = py + lean(x, px, AE_ARM, k)
        strap = x in (11, 23)
        t.put(x, y - 1, IRON[1] if strap else WOOD[0])
        t.put(x, y, IRON[3] if strap else WOOD[1] if noise(x, 0, 73) % 4 else WOOD[2])
        t.put(x, y + 1, IRON[5] if strap else WOOD[3])
    for xe, face, back, cy in ((AE_IN_X, 0, 1, iy), (AE_OUT_X, 0, -1, oy)):
        for dy in range(-3, 4):
            t.put(xe + back, cy + dy, step(WOOD, 1 if dy < 0 else 2 if dy < 2 else 3))
            if abs(dy) < 3:
                t.put(xe + face, cy + dy, step(WOOD, 0 if back > 0 else 2) if abs(dy) < 2 or back > 0 else WOOD[3])
    t.put(px, py, IRON[0])
    t.put(px, py + 1, IRON[4])
    # the shaft: a stone curb round a black mouth
    ashlar(t, 23, 27, 31, 30, seed=3)
    for x in range(24, 31):
        t.put(x, 24, ROCK[1])
        t.put(x, 25, HOLE)
        t.put(x, 26, HOLE)
    for y in (25, 26):
        t.put(23, y, ROCK[0])
        t.put(31, y, ROCK[2])
        t.put(AE_OUT_X, y, WOOD[3])
    t.outline()
    if on:
        door = set((x, y) for x in range(x0, x1 + 1) for y in range(y0, y1 + 1))
        glow(t, 8.5, 28.5, 4.2 - (frame % 2) * 0.4, 0.34, skip=door)
        faint_wisp(t, 10, 14, frame)
    return t.im


BE_PIVOT = (15, 6)
BE_ARM = 10
BE_IN_X, BE_OUT_X = 5, 25
BE_HUB = (24.0, 19.0)
BE_R = 6.9
BE_THROW = 2.0


def flywheel(t, cx, cy, r, angle, crank):
    """A five-armed flywheel face on, with the crank on its shaft."""
    for y in range(int(cy - r) - 1, int(cy + r) + 2):
        for x in range(int(cx - r) - 1, int(cx + r) + 2):
            fx, fy = x + 0.5 - cx, y + 0.5 - cy
            d = math.hypot(fx, fy)
            if d > r:
                continue
            lit = (fx + fy) / max(d, 0.01)
            if d > r - 1.7:
                col = step(BRICK, 0 if lit < -0.6 else 1 if lit < 0.2 else 2 if lit < 0.9 else 3)
            elif d < 1.3:
                col = step(IRON, 1 if lit < 0 else 4)
            else:
                best = 9.0
                for n in range(5):
                    a = angle + n * 2 * math.pi / 5
                    along = fx * math.cos(a) + fy * math.sin(a)
                    if along > 0:
                        best = min(best, abs(fx * math.sin(a) - fy * math.cos(a)))
                if best >= 0.6:
                    continue
                col = step(IRON, 0 if lit < 0 else 2)
            t.put(x, y, col)
    pin = (int(math.floor(cx + math.cos(crank) * BE_THROW)), int(math.floor(cy + math.sin(crank) * BE_THROW)))
    return pin


def line(t, x0, y0, x1, y1, col):
    n = max(abs(x1 - x0), abs(y1 - y0), 1)
    for i in range(n + 1):
        t.put(int(math.floor(x0 + (x1 - x0) * i / float(n) + 0.5)),
              int(math.floor(y0 + (y1 - y0) * i / float(n) + 0.5)), col)


def beam_engine(mode='cold', frame=0):
    on = mode == 'on'
    phase = frame if on else 1                       # at rest: beam level, crank forward
    k = ROCK_K[phase]
    px, py = BE_PIVOT
    t = Tile()
    ashlar(t, 1, 26, 30, 30, seed=1)
    # the column and its capital
    column(t, 14, 16, 10, 25, IRON, bands=(12, 23))
    for x in range(13, 18):
        t.put(x, 9, step(IRON, 0 if x < 16 else 3))
        t.put(x, 25, step(IRON, 2 if x < 16 else 5))
    # the cylinder, lagged in iron, with its valve chest
    column(t, 3, 7, 14, 24, CAST, bands=(19,))
    for x in range(2, 9):
        t.put(x, 13, step(CAST, 0 if x < 5 else 2 if x < 7 else 4))
        t.put(x, 25, step(CAST, 3 if x < 7 else 6))
    for y in range(16, 23):
        t.put(9, y, PLATE[0] if y < 22 else PLATE[2])
        t.put(10, y, PLATE[2] if y < 22 else PLATE[4])
    t.put(9, 15, BRASS[0])
    t.put(10, 15, BRASS[1])
    t.put(9, 19, BRASS[1])
    for y in range(23, 26):
        t.put(9, y, IRON[4])
    cx, cy = BE_HUB
    crank = math.radians(-90 + 90 * phase)
    pin = flywheel(t, cx, cy, BE_R, crank + math.radians(36), crank)
    iy = py + lean(BE_IN_X, px, BE_ARM, k)
    oy = py + lean(BE_OUT_X, px, BE_ARM, k)
    # crank, connecting rod, piston rod
    line(t, int(cx), int(cy), pin[0], pin[1], IRON[0])
    line(t, BE_OUT_X, oy + 2, pin[0], pin[1], CAST[0])
    t.put(pin[0], pin[1], BRASS[0])
    for y in range(iy + 2, 13):
        t.put(BE_IN_X, y, CAST[0])
    t.put(BE_IN_X, 12, BRASS[0])
    # the fish-bellied iron beam
    for x in range(BE_IN_X - 1, BE_OUT_X + 2):
        y = py + lean(x, px, BE_ARM, k)
        h = 2 if abs(x - px) <= 5 else 1
        for dy in range(-h, h + 1):
            col = GREEN[0] if dy == -h else GREEN[5] if dy == h else GREEN[2 if dy < 0 else 3]
            t.put(x, y + dy, col)
    for xe, ye in ((BE_IN_X, iy), (BE_OUT_X, oy), (px, py)):
        t.put(xe, ye, BRASS[0] if xe == px else IRON[0])
    t.outline()
    if on:
        faint_wisp(t, 7, 13, frame)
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
        ('turbo_alternator', [turbo_alternator()], 0),
        ('turbo_alternator_on', [turbo_alternator('on', f) for f in range(FRAMES)], DELAY),
        ('steam_turbine', [steam_turbine()], 0),
        ('steam_turbine_on', [steam_turbine('on', f) for f in range(FRAMES)], DELAY),
        ('cooling_tower', [cooling_tower()], 0),
        ('furnace_open_off', [firebox('off')], 0),
        ('furnace_open_on', [firebox('on', f) for f in range(FRAMES)], DELAY),
        ('geothermal_well', [geothermal_well()], 0),
        ('geothermal_well_on', [geothermal_well('on', f) for f in range(FRAMES)], DELAY),
        ('supercritical_boiler', [supercritical()], 0),
        ('supercritical_boiler_on', [supercritical('on', f) for f in range(FRAMES)], DELAY),
        ('supercritical_boiler_cracked', [supercritical('cracked')], 0),
        ('atmospheric_engine', [atmospheric_engine()], 0),
        ('atmospheric_engine_on', [atmospheric_engine('on', f) for f in range(EARLY_FRAMES)], 3),
        ('beam_engine', [beam_engine()], 0),
        ('beam_engine_on', [beam_engine('on', f) for f in range(EARLY_FRAMES)], 2),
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
