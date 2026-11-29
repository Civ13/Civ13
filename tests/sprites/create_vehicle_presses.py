"""Hand-placed sprites for the vehicle presses in icons/obj/vehicle_presses.dmi.
They all used the shared grey `workbench` state of icons/obj/structures.dmi.
Each is now a small works building seen from the front and a little above,
with the light at the upper left, in the manner of the submarine pen
(create_submarine_pen.py), and shows what it builds in its doorway:

  car_workshop   a red-brick garage under a tin roof with a rolled shutter
                 and a motor car nose on in the door
  hangar         an arched corrugated-iron hangar with a light plane nose on,
                 and a windsock
  shipyard       an open slipway: a yellow gantry crane over a ship's bow on
                 the stocks, shored with timber
  airship_yard   a tall boarded shed with an airship's silver nose in the
                 door, her car slung below, and a mooring mast
  rover_bay      a white panelled bay with an orange band and a wire-wheeled
                 rover in the door
  rail_works     a sooty stock-brick engine shed under a slate roof with a
                 smoke vent, a locomotive's smokebox and red buffer beam in
                 its round-headed door, and a semaphore signal
  rocket_works   a tall steel-clad assembly hall with a rocket standing in
                 its high door

Each has a four-frame `_on` loop for when the press is working: welding
flashes, the switch cabinet's lamp winking amber and the floodlight lit; the
hangar turns the plane's airscrew instead of welding.

Every pixel is placed by this script from a fixed palette (Pillow only); no
external or generated artwork. Each sprite keeps 1px clear on the left, right
and bottom of the tile.

Run with Pillow to reproduce the sheet. `--check` verifies the committed sheet
matches, `--preview <png>` writes a before and after review sheet and
`--gif <gif>` writes the working loops enlarged.
Released under Civ13 AGPL-3.0.
"""
import math
import sys
from pathlib import Path
from PIL import Image, ImageDraw, PngImagePlugin

sys.path.insert(0, str(Path(__file__).resolve().parent))
from create_clay_lime_fire import Frame, TIMBER, IRON, FIRE, grain  # noqa: E402
from create_submarine_pen import (CON, DARK, HULL, HAZ_Y, HAZ_K, CAB, LAMP_G, LAMP_A,  # noqa: E402
                                  LAMP_OFF, FLOOD_OFF, FLOOD_ON, ARC, old_frame)

ROOT = Path(__file__).resolve().parents[2]
SHEET = ROOT / 'icons/obj/vehicle_presses.dmi'
DELAY = 2

# fired brick: light, mid, shade, deep; and its mortar
BRICK = [(190, 104, 82), (160, 80, 64), (126, 60, 52), (92, 44, 42)]
MORTAR = (176, 160, 140)
# galvanised tin: glint, light, mid, shade, deep
TIN = [(206, 212, 214), (170, 178, 182), (136, 146, 152), (102, 112, 120), (72, 80, 90)]
# painted corrugated iron, a faded service green: glint, light, mid, shade, deep
GREEN = [(158, 176, 140), (126, 146, 112), (98, 118, 90), (72, 90, 70), (50, 64, 54)]
# motor car enamel: glint, light, mid, shade
CAR = [(120, 170, 214), (64, 116, 170), (44, 84, 132), (30, 58, 96)]
GLASS = [(190, 222, 232), (92, 128, 150), (52, 76, 98)]
CHROME = [(236, 240, 242), (170, 178, 186)]
HEAD = [(255, 248, 200), (236, 208, 120)]
TYRE = [(58, 56, 58), (34, 32, 36)]
# doped aeroplane fabric: glint, light, mid, shade
DOPE = [(246, 236, 196), (224, 206, 150), (190, 168, 112), (146, 126, 84)]
SOCK = [(240, 132, 44), (244, 240, 230)]
# crane yellow: light, mid, shade
YEL = [(246, 206, 70), (214, 168, 44), (160, 118, 34)]
# ship's bottom paint: light, mid, shade
RED = [(196, 84, 64), (156, 56, 48), (112, 38, 40)]
BOOT = (232, 232, 222)
# airship envelope, aluminium dope: glint, light, mid, shade, deep
ENV = [(246, 246, 240), (216, 220, 220), (178, 186, 192), (136, 146, 158), (98, 108, 124)]
BEACON = [(255, 120, 100), (190, 44, 40), (96, 34, 36)]
# enamelled panel: glint, light, mid, shade, deep
WHITE = [(250, 250, 248), (226, 230, 232), (194, 202, 208), (152, 162, 172), (112, 122, 134)]
ORANGE = [(246, 150, 54), (210, 112, 36)]
GOLD = [(250, 222, 120), (226, 180, 70), (176, 130, 46), (120, 86, 36)]
SOLAR = [(92, 132, 206), (50, 80, 150), (30, 48, 100)]
CYAN = (150, 236, 240)
# sooty yellow stock brick: light, mid, shade, deep
STOCK = [(196, 170, 112), (164, 138, 90), (128, 106, 72), (92, 76, 58)]
SLATE = [(132, 140, 156), (100, 108, 126), (74, 80, 98), (52, 56, 72)]
LOCO = [(96, 100, 108), (62, 64, 72), (40, 42, 50), (24, 24, 30)]
BUFFER = [(214, 70, 54), (166, 44, 40)]
BRASS = [(250, 214, 110), (196, 150, 60)]
# sheet steel cladding, a cold blue grey: glint, light, mid, shade, deep
CLAD = [(196, 208, 220), (160, 174, 190), (126, 140, 158), (94, 106, 126), (66, 76, 96)]

# where the welder's arc sits in each working frame, and the sparks from it
ARCS = ((8, 23), (16, 22), (8, 26), (16, 26))
SPARKS = (
    ((6, 21), (6, 25), (9, 20)),
    ((18, 20), (18, 25), (15, 19), (19, 23)),
    ((6, 27), (10, 28), (5, 24)),
    ((18, 27), (19, 24), (14, 28), (17, 21)),
)


# ------------------------------------------------------------ shared bits --

def mouth(f, y0, x0=4, x1=20):
    """The dark of an open doorway down to the sill."""
    for y in range(y0, 30):
        for x in range(x0, x1 + 1):
            c = DARK[0] if y < y0 + 5 else DARK[1]
            if x in (x0, x1):
                c = DARK[2]
            if y >= 28:
                c = DARK[3] if x not in (x0, x1) else DARK[2]
            f.put(x, y, c)


def cabinet(f, step):
    """The press's switch cabinet against the right of the building."""
    f.rect(25, 20, 29, 29, CAB[1])
    f.hline(25, 29, 20, CAB[0])
    f.vline(25, 21, 29, CAB[0])
    f.vline(29, 20, 29, CAB[2])
    f.hline(25, 29, 29, CAB[2])
    f.rect(26, 24, 28, 25, (222, 222, 208))  # the dial
    f.put(27, 24, HAZ_K)
    f.pts(IRON[2], (26, 27), (28, 27))       # switches
    f.put(27, 27, IRON[0])
    if step is None:
        f.put(27, 22, LAMP_G[0])
        f.put(28, 22, LAMP_G[1])
    elif step % 2 == 0:
        f.put(27, 22, LAMP_A[0])
        f.put(28, 22, LAMP_A[1])
    else:
        f.pts(LAMP_OFF, (27, 22), (28, 22))


def floodlight(f, step, top=6):
    """A floodlight on a mast behind the cabinet."""
    f.vline(27, top + 3, 19, IRON[1])
    f.rect(25, top, 28, top + 2, IRON[1])
    f.hline(25, 28, top, IRON[0])
    f.put(29, top + 1, IRON[2])
    if step is not None:
        f.pts(FLOOD_ON[0], (25, top + 2), (26, top + 2))
        f.pts(FLOOD_ON[1], (25, top + 1), (24, top + 2), (24, top + 3), (25, top + 3))
    else:
        f.pts(FLOOD_OFF, (25, top + 2), (26, top + 2))


def weld(im, step, box=(5, 16, 19, 28), arcs=ARCS, sparks=SPARKS):
    """Lay a welding arc, its glow and its sparks over a finished frame."""
    ax, ay = arcs[step]
    px = im.load()
    for dx in range(-2, 3):
        for dy in range(-2, 3):
            x, y = ax + dx, ay + dy
            if abs(dx) + abs(dy) > 2 or not (box[0] <= x <= box[2] and box[1] <= y <= box[3]):
                continue
            r, g, b, a = px[x, y]
            if not a:
                continue
            k = 0.55 if abs(dx) + abs(dy) == 1 else 0.3
            px[x, y] = (int(r + (ARC[2][0] - r) * k), int(g + (ARC[2][1] - g) * k),
                        int(b + (ARC[2][2] - b) * k), 255)
    px[ax, ay] = ARC[0] + (255,)
    px[ax + (1 if step % 2 else -1), ay] = ARC[1] + (255,)
    for i, (x, y) in enumerate(sparks[step]):
        if px[x, y][3]:
            px[x, y] = (FIRE[0] if i == 0 else FIRE[1] if i < 3 else FIRE[2]) + (255,)


def ball(v, ramp):
    """Ramp step for a rounded surface; v runs from lit (-1) to shaded (1)."""
    if v < -0.7:
        return ramp[0]
    if v < -0.3:
        return ramp[1]
    if v < 0.25:
        return ramp[2]
    if v < 0.7:
        return ramp[3]
    return ramp[4]


# ------------------------------------------------- automobile workshop --

def car_workshop(step=None):
    f = Frame()
    # tin roof seen from above, its corrugations running front to back
    for y in range(3, 10):
        for x in range(2, 25):
            c = TIN[1] if x % 2 == 0 else TIN[2]
            if y == 3:
                c = TIN[0] if x % 2 == 0 else TIN[1]
            if y == 9:
                c = TIN[3]
            if x >= 23:
                c = TIN[3]
            f.put(x, y, c)
    f.pts((150, 112, 90), (8, 5), (8, 6), (17, 7), (18, 7), (18, 8))   # rust
    f.hline(2, 24, 10, TIN[4])               # the eave's shadow
    # brick front
    for y in range(11, 30):
        course = (y - 11) // 3
        for x in range(2, 25):
            if (y - 11) % 3 == 2:
                c = MORTAR
            elif (x + course * 2) % 4 == 0:
                c = MORTAR
            else:
                c = BRICK[1] if grain(x // 2, course, 4) % 3 else BRICK[2]
            if x <= 3 and c != MORTAR:
                c = BRICK[0]
            if x >= 23:
                c = BRICK[3] if c != MORTAR else (140, 126, 112)
            if y == 11:
                c = BRICK[3]
            if y == 29:
                c = BRICK[3]
            f.put(x, y, c)
    # the rolled shutter over the door
    for x in range(4, 21):
        f.put(x, 13, TIN[1])
        f.put(x, 14, TIN[3])
        f.put(x, 15, TIN[2])
    f.hline(4, 20, 12, TIN[4])
    mouth(f, 16)
    # --- a motor car nose on ---
    f.rect(8, 17, 16, 18, CAR[1])            # roof
    f.hline(8, 16, 17, CAR[0])
    f.put(16, 17, CAR[1])
    f.rect(8, 19, 16, 21, GLASS[1])          # windscreen
    f.pts(GLASS[0], (9, 19), (10, 19), (9, 20), (13, 21), (14, 20))
    f.vline(8, 19, 21, CAR[1])
    f.vline(16, 19, 21, CAR[3])
    f.vline(12, 19, 21, GLASS[2])            # the centre bar
    f.rect(6, 22, 18, 23, CAR[1])            # bonnet and wings
    f.hline(6, 17, 22, CAR[0])
    f.pts(CAR[2], (17, 23), (18, 23), (18, 22))
    f.rect(6, 24, 18, 25, CAR[2])
    f.pts(CAR[3], (18, 24), (18, 25))
    f.rect(10, 24, 14, 25, DARK[0])          # radiator
    f.pts(CHROME[1], (10, 24), (12, 24), (14, 24), (11, 25), (13, 25))
    for x0 in (7, 16):                       # headlamps
        f.put(x0, 24, HEAD[0])
        f.put(x0 + 1, 24, HEAD[1])
        f.put(x0, 25, HEAD[1])
        f.put(x0 + 1, 25, CHROME[1])
    f.hline(6, 18, 26, CHROME[1])            # bumper
    f.hline(6, 12, 26, CHROME[0])
    for x0 in (6, 17):                       # tyres
        f.rect(x0, 27, x0 + 1, 28, TYRE[0])
        f.put(x0 + 1, 28, TYRE[1])
    f.hline(8, 16, 27, DARK[0])              # her shadow
    cabinet(f, step)
    floodlight(f, step)
    f.outline()
    im = f.image()
    if step is not None:
        weld(im, step)
    return im


# ------------------------------------------------------ aircraft hangar --

def arch_top(x, cx=13.0, half=11.6, crown=6, spring=15):
    """The y of an arch's crown line at column x."""
    t = (x - cx) / half
    return int(round(spring - (spring - crown) * math.sqrt(max(0.0, 1.0 - t * t))))


# airscrew blade cells about the hub at (12, 22), a quarter turn in four steps
BLADES = (
    ((0, -1), (0, -2), (0, -3), (0, -4), (0, 1), (0, 2), (0, 3), (0, 4)),
    ((1, -1), (2, -2), (3, -3), (-1, 1), (-2, 2), (-3, 3)),
    ((1, 0), (2, 0), (3, 0), (4, 0), (-1, 0), (-2, 0), (-3, 0), (-4, 0)),
    ((-1, -1), (-2, -2), (-3, -3), (1, 1), (2, 2), (3, 3)),
)


def hangar(step=None):
    f = Frame()
    # the curved roof going back, seen over the front arch
    for x in range(2, 25):
        top = arch_top(x) - 3
        for y in range(top, arch_top(x)):
            c = GREEN[1] if (y - top) != 0 else GREEN[0]
            if x % 3 == 0:
                c = GREEN[2]
            if x >= 21:
                c = GREEN[3]
            f.put(x, y, c)
    # the front gable in corrugated iron
    for x in range(2, 25):
        for y in range(arch_top(x), 30):
            c = GREEN[2] if x % 2 == 0 else GREEN[3]
            if y == arch_top(x):
                c = GREEN[4]                 # the rim's shadow
            if x <= 3 and c == GREEN[2]:
                c = GREEN[1]
            if x >= 23:
                c = GREEN[4]
            if y == 29:
                c = GREEN[4]
            f.put(x, y, c)
    # the door: an arch of its own, with a hazard-painted rim
    for x in range(4, 21):
        top = max(11, arch_top(x, 12.0, 8.6, 11, 19))
        f.put(x, top - 1, HAZ_Y[0] if (x // 2) % 2 == 0 else HAZ_K)
        for y in range(top, 30):
            c = DARK[0] if y < 18 else DARK[1]
            if x in (4, 20):
                c = DARK[2]
            if y >= 28:
                c = DARK[3] if x not in (4, 20) else DARK[2]
            f.put(x, y, c)
    # --- a light plane nose on ---
    f.hline(5, 19, 21, DOPE[1])              # the wing
    f.hline(5, 12, 21, DOPE[0])
    f.hline(5, 19, 22, DOPE[3])
    f.pts(DOPE[2], (5, 22), (6, 22), (7, 22))
    f.vline(12, 16, 18, DOPE[2])             # the fin, behind
    f.put(12, 16, DOPE[1])
    f.hline(10, 14, 18, DOPE[3])             # the tailplane, behind
    # cowling
    for y in range(19, 26):
        for x in range(9, 16):
            nx, ny = (x - 12) / 3.3, (y - 22) / 3.3
            if nx * nx + ny * ny <= 1.0:
                f.put(x, y, ball(nx * 0.55 + ny * 0.85, [DOPE[0], DOPE[1], DOPE[2], DOPE[3], DOPE[3]]))
    f.pts(DARK[0], (11, 21), (13, 21), (11, 23), (13, 23), (12, 20), (12, 24))   # cylinders
    f.pts(GLASS[0], (11, 19), (12, 19))      # the windscreen over the cowl
    f.put(13, 19, GLASS[1])
    # undercarriage
    f.pts(IRON[1], (10, 25), (9, 26), (14, 25), (15, 26))
    for x0 in (8, 15):
        f.rect(x0, 27, x0 + 1, 28, TYRE[0])
        f.put(x0 + 1, 28, TYRE[1])
    f.hline(10, 14, 28, DARK[1])
    # airscrew
    for i, (dx, dy) in enumerate(BLADES[0 if step is None else step]):
        f.put(12 + dx, 22 + dy, TIMBER[1] if i % 4 < 2 else TIMBER[2])
    f.put(12, 22, CHROME[0])
    cabinet(f, step)
    # windsock on a pole, blowing over the roof
    f.vline(27, 6, 19, IRON[1])
    f.pts(SOCK[0], (26, 6), (26, 7), (25, 6), (25, 7), (22, 7), (21, 7))
    f.pts(SOCK[1], (24, 6), (24, 7), (23, 7), (23, 6))
    f.outline()
    im = f.image()
    if step is not None and step % 2 == 1:
        weld(im, step, arcs=((0, 0), (17, 25), (0, 0), (7, 25)),
             sparks=((), ((18, 27), (19, 24), (16, 27)), (), ((6, 27), (5, 24), (8, 27))))
    return im


# ------------------------------------------------------------- shipyard --

def lattice(f, x0, y0, y1):
    """A crane leg four pixels wide in braced angle iron."""
    for y in range(y0, y1 + 1):
        f.put(x0, y, YEL[0])
        f.put(x0 + 3, y, YEL[2])
        k = (y - y0) % 4
        f.put(x0 + 1 + (k in (1, 2)), y, YEL[1]) if k != 3 else f.hline(x0 + 1, x0 + 2, y, YEL[2])
    f.hline(x0, x0 + 3, y1, YEL[2])


def shipyard(step=None):
    f = Frame()
    lattice(f, 2, 7, 29)
    lattice(f, 21, 7, 29)
    # the gantry beam, with hazard ends and the crab on it
    f.rect(2, 3, 24, 6, YEL[1])
    f.hline(2, 24, 3, YEL[0])
    f.hline(2, 24, 6, YEL[2])
    for x in range(2, 25):
        if (x // 2) % 4 == 0:
            f.put(x, 4, HAZ_K)
            f.put(x + 1, 5, HAZ_K)
    f.rect(11, 2, 15, 3, IRON[1])            # the crab
    f.hline(11, 15, 2, IRON[0])
    f.vline(13, 7, 8, IRON[2])               # the fall and hook
    f.pts(IRON[0], (13, 9), (12, 10))
    # --- a ship's bow on the stocks ---
    for y in range(11, 29):
        t = (y - 11) / 17.0
        half = 6.4 * (1.0 - t ** 1.7) + 0.6
        for x in range(6, 21):
            d = x - 13
            if abs(d) > half:
                continue
            side = d / max(half, 1.0)
            if y >= 21:
                c = RED[0] if side < -0.35 else RED[1] if side < 0.4 else RED[2]
            elif y == 20:
                c = BOOT if side < 0.4 else (176, 178, 174)
            else:
                c = HULL[1] if side < -0.35 else HULL[2] if side < 0.4 else HULL[3]
            f.put(x, y, c)
    f.hline(7, 19, 11, HULL[0])              # the bulwark rail
    f.pts(HULL[1], (18, 11), (19, 11))
    f.vline(13, 12, 19, HULL[0])             # the stem
    f.vline(13, 21, 27, RED[0])
    f.pts(HULL[4], (10, 14), (16, 14))       # hawse pipes
    f.pts(IRON[0], (10, 15), (16, 15))       # the anchors, catted
    f.pts(IRON[2], (9, 16), (10, 16), (11, 16), (15, 16), (16, 16), (17, 16))
    # shores and keel blocks
    for i in range(6):
        f.put(8 - (i + 1) // 2, 23 + i, TIMBER[1])
        f.put(18 + (i + 1) // 2, 23 + i, TIMBER[3])
    f.rect(12, 28, 14, 29, TIMBER[2])
    f.hline(12, 14, 28, TIMBER[1])
    f.hline(6, 20, 29, TIMBER[3])            # the slip
    f.pts(TIMBER[2], (7, 29), (10, 29), (16, 29), (19, 29))
    cabinet(f, step)
    floodlight(f, step, top=8)
    f.outline()
    im = f.image()
    if step is not None:
        weld(im, step, box=(6, 11, 20, 28),
             arcs=((9, 17), (17, 18), (10, 23), (16, 23)),
             sparks=(((7, 20), (8, 22), (10, 19)), ((19, 21), (18, 23), (16, 20)),
                     ((8, 26), (9, 27), (11, 25)), ((18, 26), (17, 27), (15, 25))))
    return im


# --------------------------------------------------------- airship yard --

def shed_top(x):
    """A tall parabolic shed front."""
    t = (x - 13) / 11.6
    return int(round(2 + 12 * t * t))


def airship_yard(step=None):
    f = Frame()
    for x in range(2, 25):
        top = shed_top(x)
        for y in range(top, 30):
            c = TIMBER[2] if x % 3 else TIMBER[3]      # upright boards
            if y - top < 2:
                c = TIMBER[0] if y == top else TIMBER[1]   # the roof's lit edge
            elif grain(x, y // 3, 7) == 0:
                c = TIMBER[3]
            if x <= 3 and y - top >= 2:
                c = TIMBER[1]
            if x >= 23:
                c = TIMBER[4]
            if y == 29:
                c = TIMBER[4]
            f.put(x, y, c)
    # the tall door
    for x in range(4, 21):
        t = (x - 12) / 8.6
        top = int(round(6 + 9 * t * t))
        f.put(x, top - 1, TIMBER[4])
        for y in range(top, 30):
            c = DARK[0] if y < 20 else DARK[1]
            if x in (4, 20):
                c = DARK[2]
            if y >= 28:
                c = DARK[3] if x not in (4, 20) else DARK[2]
            f.put(x, y, c)
    # --- an airship nose on ---
    f.pts(ENV[3], (12, 7), (12, 8))          # upper fin, behind
    f.pts(ENV[4], (4, 16), (5, 16), (19, 16), (20, 16))   # side fins
    for y in range(9, 24):
        for x in range(5, 20):
            nx, ny = (x - 12) / 6.6, (y - 16) / 6.6
            if nx * nx + ny * ny > 1.0:
                continue
            c = ball(nx * 0.55 + ny * 0.85, ENV)
            # gores running back from the nose
            a = math.degrees(math.atan2(y - 16, x - 12)) % 45
            if (nx * nx + ny * ny) > 0.12 and (a < 5 or a > 40) and c != ENV[0]:
                c = ENV[min(4, ENV.index(c) + 1)]
            f.put(x, y, c)
    f.pts(ENV[4], (12, 16))                  # the mooring cone
    f.pts(ENV[0], (11, 15), (12, 15), (11, 16))
    # the car slung below
    f.pts(IRON[0], (10, 23), (14, 23))
    f.rect(10, 24, 14, 26, TIMBER[1])
    f.hline(10, 14, 24, TIMBER[0])
    f.vline(14, 24, 26, TIMBER[3])
    f.pts(GLASS[0], (11, 25), (13, 25))
    f.put(12, 25, GLASS[1])
    f.pts(TYRE[0], (12, 27))                 # the landing wheel
    f.hline(9, 15, 28, DARK[1])
    cabinet(f, step)
    # mooring mast with a beacon
    for y in range(5, 20):
        f.put(26, y, IRON[0])
        f.put(28, y, IRON[2])
        f.put(27, y, IRON[1] if (y % 3) == 0 else DARK[2])
    f.hline(26, 28, 5, IRON[0])
    f.vline(27, 3, 4, IRON[1])
    if step is None:
        f.put(27, 2, BEACON[1])
    else:
        f.put(27, 2, BEACON[0] if step % 2 == 0 else BEACON[2])
    f.outline()
    im = f.image()
    if step is not None:
        weld(im, step, box=(5, 9, 19, 28),
             arcs=((9, 25), (15, 25), (9, 22), (15, 22)),
             sparks=(((7, 27), (8, 24), (6, 26)), ((17, 27), (16, 24), (18, 26)),
                     ((7, 24), (8, 26)), ((17, 24), (16, 26))))
    return im


# ------------------------------------------------------------ rover bay --

def rover_bay(step=None):
    f = Frame()
    # panelled roof seen from above, with a dish
    for y in range(3, 10):
        for x in range(2, 25):
            c = WHITE[1]
            if y == 3:
                c = WHITE[0]
            elif x % 6 == 1 or y == 6:
                c = WHITE[2]
            if x >= 23:
                c = WHITE[2]
            if y == 9:
                c = WHITE[3]
            f.put(x, y, c)
    f.rect(16, 4, 19, 5, WHITE[3])           # the dish
    f.hline(16, 19, 4, WHITE[0])
    f.pts(IRON[1], (17, 6), (18, 6))
    f.pts(WHITE[3], (20, 6), (19, 7), (20, 7))
    # panelled front with an orange band
    for y in range(10, 30):
        for x in range(2, 25):
            c = WHITE[2]
            if x % 6 == 1:
                c = WHITE[3]
            if x <= 3:
                c = WHITE[1]
            if x >= 23:
                c = WHITE[4]
            if y in (11, 12):
                c = ORANGE[0] if y == 11 else ORANGE[1]
            if y == 10 or y == 29:
                c = WHITE[4]
            f.put(x, y, c)
    f.hline(4, 20, 14, WHITE[4])
    for x in range(4, 21):                   # a strip light over the door
        f.put(x, 15, CYAN if x % 3 else WHITE[4])
    mouth(f, 16)
    # --- a rover nose on ---
    f.vline(12, 17, 19, IRON[0])             # camera mast
    f.rect(11, 16, 13, 17, IRON[1])
    f.put(12, 17, GLASS[0])
    f.put(11, 16, IRON[0])
    f.hline(7, 17, 20, SOLAR[1])             # the solar deck, edge on
    f.pts(SOLAR[0], (7, 20), (9, 20), (11, 20), (13, 20))
    f.put(17, 20, SOLAR[2])
    f.rect(8, 21, 16, 24, GOLD[1])           # the foil-wrapped body
    f.hline(8, 16, 21, GOLD[0])
    f.vline(16, 21, 24, GOLD[3])
    f.hline(8, 16, 24, GOLD[2])
    f.pts(GOLD[0], (9, 22), (12, 23), (10, 23))
    f.pts(GOLD[2], (11, 22), (14, 22), (13, 23), (15, 23))
    f.pts(HEAD[0], (9, 23))                  # lamps
    f.pts(HEAD[1], (15, 22))
    f.hline(7, 17, 25, IRON[2])              # the axle beam
    for x0 in (5, 17):                       # wire mesh wheels
        for y in range(22, 29):
            for x in range(x0, x0 + 3):
                c = WHITE[3] if (x + y) % 2 == 0 else IRON[1]
                if x == x0:
                    c = WHITE[2] if (x + y) % 2 == 0 else IRON[0]
                if x == x0 + 2:
                    c = IRON[2]
                f.put(x, y, c)
    f.hline(8, 16, 28, DARK[1])
    cabinet(f, step)
    floodlight(f, step)
    f.outline()
    im = f.image()
    if step is not None:
        weld(im, step, arcs=((9, 22), (15, 22), (9, 24), (15, 24)))
    return im


# ----------------------------------------------------------- rail works --

def rail_works(step=None):
    f = Frame()
    # slate roof seen from above with a raised smoke vent along the ridge
    for y in range(3, 10):
        for x in range(2, 25):
            c = SLATE[1] if (x + (y % 2) * 2) % 4 else SLATE[2]
            if y == 3:
                c = SLATE[0]
            if y == 9:
                c = SLATE[3]
            if x >= 23:
                c = SLATE[3]
            f.put(x, y, c)
    f.rect(8, 4, 17, 6, SLATE[2])            # the vent
    f.hline(8, 17, 4, SLATE[0])
    f.hline(9, 16, 5, DARK[0])
    f.hline(9, 18, 7, SLATE[3])
    f.hline(2, 24, 10, SLATE[3])
    # stock brick front
    for y in range(11, 30):
        course = (y - 11) // 3
        for x in range(2, 25):
            if (y - 11) % 3 == 2 or (x + course * 2) % 4 == 0:
                c = STOCK[2]
            else:
                c = STOCK[1] if grain(x // 2, course, 6) % 3 else STOCK[2]
            if x <= 3:
                c = STOCK[0] if c == STOCK[1] else STOCK[1]
            if x >= 23:
                c = STOCK[3]
            if y == 11 or y == 29:
                c = STOCK[3]
            f.put(x, y, c)
    # soot over the door
    f.pts(STOCK[3], (10, 12), (11, 12), (12, 12), (13, 12), (14, 12), (12, 13), (11, 13), (13, 13))
    # the round-headed door with a red-brick arch ring
    for x in range(4, 21):
        top = arch_top(x, 12.0, 8.6, 13, 20)
        f.put(x, top - 1, BRICK[1] if x % 2 else BRICK[2])
        for y in range(top, 30):
            c = DARK[0] if y < 20 else DARK[1]
            if x in (4, 20):
                c = DARK[2]
            if y >= 28:
                c = DARK[3] if x not in (4, 20) else DARK[2]
            f.put(x, y, c)
    # --- a locomotive nose on ---
    f.rect(11, 14, 13, 16, LOCO[1])          # chimney
    f.hline(10, 14, 14, LOCO[0])
    f.vline(13, 15, 16, LOCO[2])
    for y in range(17, 25):                  # smokebox
        for x in range(8, 17):
            nx, ny = (x - 12) / 4.3, (y - 20.5) / 4.3
            if nx * nx + ny * ny <= 1.0:
                f.put(x, y, ball(nx * 0.55 + ny * 0.85, [LOCO[0], LOCO[0], LOCO[1], LOCO[2], LOCO[3]]))
    f.pts(LOCO[3], (10, 20), (11, 19), (12, 19), (13, 19), (14, 20), (14, 21), (13, 22), (12, 22), (11, 22), (10, 21))
    f.put(12, 20, BRASS[0])                  # the door handle
    f.put(12, 21, BRASS[1])
    f.pts(HEAD[0], (12, 17))                 # the top lamp
    f.rect(6, 25, 18, 26, BUFFER[0])         # buffer beam
    f.hline(6, 18, 26, BUFFER[1])
    for x0 in (7, 16):                       # buffers
        f.put(x0, 25, CHROME[0])
        f.put(x0 + 1, 25, CHROME[1])
    f.pts(IRON[2], (12, 25), (12, 26))       # the coupling hook
    f.pts(HEAD[1], (9, 24), (15, 24))        # lamps on the beam
    for x0 in (8, 15):                       # wheels behind the beam
        f.rect(x0, 27, x0 + 1, 27, LOCO[2])
    # the rails out of the shed
    f.pts(IRON[0], (8, 28), (8, 29), (16, 28), (16, 29))
    f.pts(TIMBER[3], (6, 29), (7, 29), (9, 29), (10, 29), (11, 29), (12, 29), (13, 29), (14, 29),
          (15, 29), (17, 29), (18, 29))
    cabinet(f, step)
    # a semaphore signal: the arm drops while the works is busy
    f.vline(27, 6, 19, WHITE[2])
    f.put(27, 5, LOCO[2])
    if step is None:
        f.rect(24, 7, 26, 8, BUFFER[0])
        f.vline(24, 7, 8, WHITE[0])
        f.put(28, 8, BEACON[0])
    else:
        f.pts(BUFFER[0], (26, 8), (26, 9), (25, 9), (25, 10), (24, 10), (24, 11))
        f.pts(WHITE[0], (24, 11))
        f.put(28, 8, LAMP_G[0] if step % 2 == 0 else LAMP_G[1])
    f.outline()
    im = f.image()
    if step is not None:
        weld(im, step, box=(5, 14, 19, 28),
             arcs=((8, 23), (16, 23), (9, 26), (15, 26)),
             sparks=(((6, 21), (6, 25), (7, 27)), ((18, 21), (18, 25), (17, 27)),
                     ((6, 27), (7, 24), (10, 28)), ((18, 27), (17, 24), (14, 28))))
    return im


# --------------------------------------------------------- rocket works --

def rocket_works(step=None):
    f = Frame()
    # flat roof seen from above
    for y in range(2, 6):
        for x in range(2, 25):
            c = CLAD[1]
            if y == 2:
                c = CLAD[0]
            elif x % 4 == 0:
                c = CLAD[2]
            if x >= 23 or y == 5:
                c = CLAD[3]
            f.put(x, y, c)
    f.rect(19, 3, 21, 3, IRON[1])            # a roof vent
    # ribbed steel front
    for y in range(6, 30):
        for x in range(2, 25):
            c = CLAD[2] if x % 2 == 0 else CLAD[3]
            if x <= 3:
                c = CLAD[1]
            if x >= 23:
                c = CLAD[4]
            if y == 6 or y == 29:
                c = CLAD[4]
            f.put(x, y, c)
    # the high door, hazard-striped down both jambs
    for y in range(8, 30):
        for x in range(6, 19):
            c = DARK[0] if y < 16 else DARK[1]
            if x in (6, 18):
                c = HAZ_Y[0] if (y // 2) % 2 == 0 else HAZ_K
            if y >= 28 and x not in (6, 18):
                c = DARK[3]
            f.put(x, y, c)
    f.hline(6, 18, 7, CLAD[4])
    # --- a rocket on its stand ---
    for y in range(9, 13):                   # nose cone
        half = (y - 8) * 0.55
        for x in range(10, 15):
            if abs(x - 12) <= half:
                f.put(x, y, BUFFER[0] if x <= 12 else BUFFER[1])
    for y in range(13, 26):                  # body, with roll checks
        for x in range(10, 15):
            c = WHITE[0] if x == 10 else WHITE[1] if x <= 12 else WHITE[3] if x == 13 else WHITE[4]
            if y in (15, 16) and x in (10, 11):
                c = HAZ_K
            if y in (17, 18) and x in (12, 13):
                c = HAZ_K
            if y == 21:
                c = WHITE[4]                 # a stage joint
            f.put(x, y, c)
    f.pts(WHITE[2], (9, 24), (9, 25), (8, 25))        # fins
    f.pts(WHITE[4], (15, 24), (15, 25), (16, 25))
    f.pts(IRON[2], (11, 26), (12, 26), (13, 26))      # the engine bell
    f.pts(IRON[1], (11, 27), (13, 27))
    f.pts(IRON[0], (10, 27))
    f.pts(IRON[2], (12, 27), (14, 27))
    # the service tower beside her
    for y in range(11, 28):
        f.put(16, y, YEL[1])
        if y % 3 == 0:
            f.put(15, y, YEL[2])
    f.hline(8, 16, 28, IRON[1])              # the stand
    f.pts(IRON[0], (8, 28), (9, 28))
    cabinet(f, step)
    floodlight(f, step, top=7)
    f.outline()
    im = f.image()
    if step is not None:
        weld(im, step, box=(7, 8, 17, 28),
             arcs=((9, 22), (15, 14), (9, 17), (15, 22)),
             sparks=(((8, 24), (7, 21), (8, 20)), ((16, 16), (17, 13), (17, 17)),
                     ((8, 19), (7, 16), (8, 15)), ((16, 24), (17, 21), (17, 25))))
    return im


# ---------------------------------------------------------------- sheet --

PRESSES = (('car_workshop', car_workshop), ('hangar', hangar), ('shipyard', shipyard),
           ('airship_yard', airship_yard), ('rover_bay', rover_bay), ('rail_works', rail_works),
           ('rocket_works', rocket_works))


def states():
    """[(state, [frame images])] in sheet order."""
    out = []
    for name, draw in PRESSES:
        out.append((name, [draw()]))
        out.append((name + '_on', [draw(i) for i in range(4)]))
    return out


def build():
    frames = [im for _, ims in states() for im in ims]
    cols = 5
    rows = (len(frames) + cols - 1) // cols
    sheet = Image.new('RGBA', (cols * 32, rows * 32))
    for i, im in enumerate(frames):
        sheet.paste(im, ((i % cols) * 32, (i // cols) * 32))
    text = '# BEGIN DMI\nversion = 4.0\n\twidth = 32\n\theight = 32\n'
    for name, ims in states():
        text += 'state = "%s"\n\tdirs = 1\n\tframes = %d\n' % (name, len(ims))
        if len(ims) > 1:
            text += '\tdelay = %s\n' % ','.join([str(DELAY)] * len(ims))
    text += '# END DMI\n'
    return sheet, text


def write_dmi():
    sheet, text = build()
    for name, ims in states():
        for im in ims:
            box = im.getbbox()
            assert box[0] >= 1 and box[2] <= 31 and box[3] <= 31, (name, box)
    meta = PngImagePlugin.PngInfo()
    meta.add_text('Description', text, zip=True)
    sheet.save(SHEET, 'PNG', pnginfo=meta, optimize=True)


def check():
    sheet, text = build()
    old = Image.open(SHEET)
    return old.info.get('Description') == text and old.convert('RGBA').tobytes() == sheet.tobytes()


# grass, paving, a plank dock and sand
GROUNDS = ((98, 122, 78, 255), (120, 118, 112, 255), (132, 100, 66, 255), (204, 186, 140, 255))
SITES = {'car_workshop': 1, 'hangar': 0, 'shipyard': 2, 'airship_yard': 0, 'rover_bay': 3, 'rail_works': 1,
         'rocket_works': 1}


def preview(path, scale=6):
    """The old shared sprite, then a row for each press: idle and the four
    working frames on the ground it usually stands on, idle on two other
    grounds, and idle and working at 1x."""
    pad, label = 8, 16
    big = 32 * scale
    cell = big + pad
    out = Image.new('RGBA', (pad + 8 * cell + 48, pad + len(PRESSES) * (label + cell)), (24, 24, 24, 255))
    draw = ImageDraw.Draw(out)
    old = old_frame('workbench')
    table = dict(states())
    for r, (name, _) in enumerate(PRESSES):
        y = pad + r * (label + cell)
        draw.text((pad, y), name + ': BEFORE; AFTER idle and the four working frames; idle on other ground; 1x',
                  fill=(230, 230, 230, 255))
        y += label
        home = GROUNDS[SITES[name]]
        others = [g for g in GROUNDS if g != home][:2]
        idle = table[name][0]
        shown = [(old, home), (idle, home)] + [(im, home) for im in table[name + '_on']] + \
                [(idle, others[0]), (idle, others[1])]
        for i, (fr, bg) in enumerate(shown):
            tile = Image.new('RGBA', (big, big), bg)
            tile.alpha_composite(fr.resize((big, big), Image.NEAREST))
            out.paste(tile, (pad + i * cell, y))
        for i, fr in enumerate((old, idle, table[name + '_on'][0])):
            small = Image.new('RGBA', (32, 32), home)
            small.alpha_composite(fr)
            out.paste(small, (pad + 8 * cell + 4, y + i * 40))
    out.save(path)


def gif(path, scale=6):
    big = 32 * scale
    table = dict(states())
    frames = []
    for i in range(4):
        strip = Image.new('RGBA', (len(PRESSES) * (big + 8) + 8, big + 16), (24, 24, 24, 255))
        for n, (name, _) in enumerate(PRESSES):
            tile = Image.new('RGBA', (big, big), GROUNDS[SITES[name]])
            tile.alpha_composite(table[name + '_on'][i].resize((big, big), Image.NEAREST))
            strip.paste(tile, (8 + n * (big + 8), 8))
        frames.append(strip.convert('P', palette=Image.ADAPTIVE))
    frames[0].save(path, save_all=True, append_images=frames[1:], duration=DELAY * 100, loop=0)


if __name__ == '__main__':
    if '--check' in sys.argv:
        if not check():
            sys.exit('stale sheet: ' + str(SHEET))
        print('vehicle press sheet matches')
    else:
        write_dmi()
    if '--preview' in sys.argv:
        preview(sys.argv[sys.argv.index('--preview') + 1])
    if '--gif' in sys.argv:
        gif(sys.argv[sys.argv.index('--gif') + 1])
