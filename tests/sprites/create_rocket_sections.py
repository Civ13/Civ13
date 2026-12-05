"""Hand-placed sprites for the modular rocket parts in icons/obj/rocket_sections.dmi
(code/modules/space/rocket_works.dm, rocket_reuse.dm). Every section used the
whole-rocket decal, the launch stand a catwalk and the overhaul kit an air
filter canister. Each section is now its own heavy piece standing on the works
floor waiting for the hoist, seen from the front and a little above with the
light at the upper left:

  section_e      sea-level engine: a short power head over a wide ribbed bell
  section_v      vacuum engine: a small power head over a long narrow bell
  section_n      nuclear thermal engine: a thick shadow shield over a reactor
                 drum with a trefoil plate, and a stub nozzle
  section_t      propellant tank: a tall domed drum with weld bands
  section_d      decoupler: an open ring with red explosive bolts
  section_m      service module: a white drum with radiator panels and a
                 small retro nozzle
  section_c      crew capsule: a white cone with a hatch window and two
                 ports (three seats), on a dark base ring
  section_k      cargo bay: a drum with a pair of long doors standing ajar
  section_q      probe bus: a gold-foil box with a dish and solar panels
  section_x      heat shield: a shallow tan ablative dish
  section_y      heavy heat shield: a thick charred dish on a steel ring
  section_r      parachutes: a pack with an orange and white canopy stowed
                 under straps
  section_l      landing rockets: a ring carrying small red motors
  section_g      landing legs: a collar with the legs folded up, pads on top
  section_b      strap-on solid booster: a slim white round with a red nose
                 (boosters are only a count today; drawn for later use)

The framed pieces come in every frame material: section_t_s and section_d_s in
steel (the plain section_t and section_d are the same pictures), section_t_a
and section_d_a in bright aluminium, section_t_t and section_d_t in titanium
(a blue-violet gunmetal with heat-tinted welds) and section_t_c and section_d_c in
composite (a charcoal lay-up with a woven surface and no stringers).

  launch_stand   a steel launch mount flat on the ground: a deck of plate
                 around an opening over the flame trench, four yellow
                 hold-down clamps and a hazard border
  overhaul_kit   an open red toolbox of engine spares: seal rings, an
                 injector plate and an igniter

Every pixel is placed by this script from a fixed palette (Pillow only); no
external or generated artwork. Each sprite keeps 1px clear on the left, right
and bottom of the tile.

Run with Pillow to reproduce the sheet. `--check` verifies the committed sheet
matches and `--preview <png>` writes an enlarged, labelled review sheet with
the old placeholders beside the new art.
Released under Civ13 AGPL-3.0.
"""
import sys
from pathlib import Path
from PIL import Image, ImageDraw, PngImagePlugin

sys.path.insert(0, str(Path(__file__).resolve().parent))
from create_clay_lime_fire import Frame, IRON, grain  # noqa: E402
from create_submarine_pen import CON, DARK, HULL, HAZ_Y, HAZ_K  # noqa: E402
from create_vehicle_presses import (BEACON, BRASS, ENV, GLASS, GOLD, ORANGE, SOLAR, WHITE,  # noqa: E402
                                    YEL)

ROOT = Path(__file__).resolve().parents[2]
SHEET = ROOT / 'icons/obj/rocket_sections.dmi'
CX = 15.5

# five-step ramps: glint, light, mid, shade, deep
# frame steel, a heavy dark grey; frame aluminium is the airship's ENV silver
STEEL = [(150, 158, 168), (116, 124, 136), (88, 96, 108), (62, 70, 82), (42, 48, 58)]
# a regeneratively cooled bell, coppery
BELL = [(236, 170, 116), (198, 124, 80), (158, 90, 60), (116, 62, 46), (78, 42, 36)]
# a radiatively cooled niobium bell, blue-black
NIOB = [(150, 164, 190), (104, 116, 146), (72, 82, 110), (48, 56, 80), (30, 34, 52)]
# reactor casing, a drab green
DRAB = [(170, 182, 140), (136, 150, 108), (104, 118, 84), (76, 88, 66), (52, 62, 50)]
# lead and tungsten shadow shield
LEAD = [(138, 136, 150), (106, 104, 120), (80, 78, 94), (58, 56, 70), (40, 38, 50)]
# ablative resin in its honeycomb: a pale tan, and the heavy shield's char
CORK = [(220, 206, 176), (190, 174, 144), (158, 142, 116), (122, 108, 90), (90, 78, 68)]
CHAR = [(140, 104, 84), (108, 76, 62), (82, 56, 48), (60, 40, 38), (42, 28, 30)]
# toolbox enamel
BOX = [(232, 96, 76), (196, 62, 52), (150, 42, 42), (106, 30, 36)]
# frame titanium: a blue-violet gunmetal with a warm glint, its welds
# heat-tinted straw, purple and blue
TITAN = [(206, 196, 184), (150, 152, 170), (108, 112, 136), (76, 78, 104), (52, 52, 76)]
HEAT = [(196, 156, 100), (132, 100, 144), (84, 106, 164)]
# frame composite: a matte charcoal lay-up; WEAVE is the lighter tow of its cloth
CARBON = [(104, 108, 114), (70, 73, 80), (48, 50, 57), (34, 36, 42), (24, 25, 31)]
RAMPS = {'s': STEEL, 'a': ENV, 't': TITAN, 'c': CARBON}
FRAMES = ('s', 'a', 't', 'c')
FRAME_NAMES = {'s': 'steel', 'a': 'aluminium', 't': 'titanium', 'c': 'composite'}


def weave(x, y, nx, ramp):
    """The cloth of a composite lay-up: a twill of lighter tows over the body."""
    c = shade(nx, ramp)
    if (x + y) % 4 == 0 or (x - y) % 4 == 1:
        return shade(max(-0.6, nx - 0.5), ramp) if nx > -0.5 else ramp[1]
    return c


def heat(nx):
    """A heat-tinted titanium weld: straw in the light, purple, then blue."""
    return HEAT[0] if nx < -0.1 else HEAT[1] if nx < 0.45 else HEAT[2]


def shade(nx, ramp):
    """Colour across a round body, -1 at the left edge to 1 at the right."""
    if nx < -0.82:
        return ramp[2]
    if nx < -0.5:
        return ramp[0]
    if nx < -0.1:
        return ramp[1]
    if nx < 0.38:
        return ramp[2]
    if nx < 0.76:
        return ramp[3]
    return ramp[4]


def body(f, y0, y1, r0, r1, ramp, cx=CX, sag=0.0, band=None):
    """The side of a round body from radius r0 at y0 to r1 at y1, its foot
    sagging `sag` pixels at the centre as a round thing seen from above does.
    band(x, y, nx, c) may repaint a pixel."""
    span = max(1, y1 - y0)
    for y in range(y0, y1 + int(sag) + 2):
        t = min(1.0, (y - y0) / span)
        r = r0 + (r1 - r0) * t
        x = int(cx - r) - 1
        while x <= cx + r + 1:
            if abs(x - cx) <= r:
                nx = (x - cx) / r
                edge = y1 + sag * (1.0 - nx * nx) ** 0.5 if sag else y1
                if y <= edge + 0.5:
                    c = shade(nx, ramp)
                    if band:
                        c = band(x, y, nx, c)
                    f.put(x, y, c)
            x += 1


def cap(f, y, r, ry, ramp, cx=CX, well=None):
    """The top face of a round body: a lit ellipse, or a dark well into it."""
    for yy in range(int(y - ry) - 1, int(y + ry) + 2):
        for x in range(int(cx - r) - 1, int(cx + r) + 2):
            nx, ny = (x - cx) / r, (yy - y) / ry
            d = nx * nx + ny * ny
            if d <= 1.0:
                c = ramp[0] if ny < -0.2 and nx < 0.3 else ramp[1]
                if d > 0.62:
                    c = ramp[1] if nx < 0 else ramp[2]
                if well and d <= 0.5:
                    c = well[0] if ny < 0.1 else well[1]
                f.put(x, yy, c)


def bell(f, y0, y1, r0, r1, ramp, cx=CX, ribs=3, curve=0.6):
    """An engine bell flaring down to the floor, with stiffening ribs."""
    span = y1 - y0
    for y in range(y0, y1 + 3):
        t = min(1.0, (y - y0) / span)
        r = r0 + (r1 - r0) * t ** curve
        for x in range(int(cx - r) - 1, int(cx + r) + 2):
            if abs(x - cx) <= r:
                nx = (x - cx) / r
                if y > y1 + 1.6 * (1.0 - nx * nx) ** 0.5 + 0.5:
                    continue
                c = shade(nx, ramp)
                if ribs and y < y1 and (y - y0) % ribs == ribs - 1:
                    c = shade(min(1.0, nx + 0.5), ramp)
                f.put(x, y, c)


def bolts(f, y, r, n, c, cx=CX, dark=None):
    """A row of bolt heads round the visible half of a ring."""
    for i in range(n):
        nx = -0.86 + 1.72 * i / (n - 1)
        x = int(round(cx + nx * r))
        f.put(x, y, c)
        if dark:
            f.put(x, y + 1, dark)


def finish(f):
    f.outline()
    return f.image()


# ------------------------------------------------------------- engines --

def power_head(f, y0, y1, r, plate):
    """A thrust plate over the pump and chamber of an engine."""
    body(f, y0, y0 + 1, plate, plate, STEEL)
    cap(f, y0, plate, 1.6, [STEEL[0], STEEL[1], STEEL[2]])
    body(f, y0 + 2, y1, r, r, [IRON[0], IRON[0], IRON[1], IRON[2], IRON[2]])
    # the turbopump on the left with its exhaust duct, a feed line on the right
    left = int(CX - r) - 2
    f.rect(left, y0 + 3, left + 2, y1 - 1, BRASS[1])
    f.vline(left, y0 + 3, y1 - 1, BRASS[0])
    f.put(left + 1, y0 + 3, BRASS[0])
    right = int(CX + r) + 2
    f.vline(right, y0 + 2, y1, STEEL[1])
    f.put(right - 1, y1, STEEL[2])


def engine_sea():
    f = Frame()
    power_head(f, 6, 14, 4.0, 7.0)
    bell(f, 15, 27, 4.5, 13.0, BELL, ribs=3, curve=0.55)
    f.hline(11, 20, 15, BELL[4])             # the throat
    return finish(f)


def engine_vacuum():
    f = Frame()
    power_head(f, 2, 7, 2.6, 4.6)
    bell(f, 8, 27, 2.6, 8.4, NIOB, ribs=4, curve=0.8)
    f.hline(13, 18, 8, NIOB[4])
    # a bright extension joint low on the skirt
    for x in range(8, 24):
        if (x, 20) in f.px:
            f.put(x, 20, NIOB[0] if x < 14 else NIOB[1])
    return finish(f)


def engine_nuclear():
    f = Frame()
    # shadow shield: a thick slab wider than the reactor
    body(f, 4, 8, 11.6, 11.6, LEAD, sag=1.0)
    cap(f, 4, 11.6, 2.0, [LEAD[0], LEAD[1], LEAD[2]])
    f.rect(14, 2, 17, 3, STEEL[1])           # the thrust spigot
    f.hline(14, 17, 2, STEEL[0])
    # reactor drum with control-drum actuators
    def drum(x, y, nx, c):
        if y in (11, 20):
            return DRAB[4] if nx > 0.3 else DRAB[3]
        return c
    body(f, 10, 20, 8.6, 8.6, DRAB, sag=1.0, band=drum)
    for x in (9, 13, 21):
        f.vline(x, 12, 19, DRAB[4] if x > 15 else DRAB[3])
        f.put(x, 12, STEEL[0])
    # the trefoil plate
    f.rect(15, 13, 19, 17, HAZ_Y[0])
    f.pts(HAZ_K, (17, 13), (15, 16), (19, 16), (16, 17), (18, 17), (17, 15))
    f.pts(HAZ_Y[1], (15, 13), (19, 13))
    # stub nozzle
    bell(f, 22, 27, 4.0, 8.4, NIOB, ribs=3, curve=0.7)
    f.hline(12, 19, 22, NIOB[4])
    return finish(f)


# ----------------------------------------------------- framed sections --

def tank(frame='s'):
    ramp = RAMPS[frame]
    f = Frame()

    def bands(x, y, nx, c):
        if frame == 'c':                     # wound in one piece: cloth, two joints
            if y in (9, 26):
                return ramp[4] if nx > 0.3 else ramp[3]
            return weave(x, y, nx, ramp)
        if frame == 't' and y in (9, 18, 26):
            return heat(nx)
        if y in (9, 18, 26):                 # weld bands
            return shade(min(1.0, nx + 0.45), ramp)
        if frame == 's' and y in (10, 19) and nx < 0.3:
            return ramp[1] if nx < -0.1 else c
        if x in (9, 14, 20) and y not in (8, 17, 25):   # stringers
            return shade(min(1.0, nx + 0.3), ramp)
        return c
    body(f, 6, 27, 11.6, 11.6, ramp, sag=1.6, band=bands)
    # the domed end
    for y in range(1, 7):
        r = 11.6 * (1.0 - ((6 - y) / 5.6) ** 2) ** 0.5 if y < 6 else 11.6
        for x in range(2, 30):
            if abs(x - CX) <= r:
                nx = (x - CX) / 11.6
                c = shade(nx - 0.12 * (6 - y), ramp)
                if frame == 'c':
                    c = weave(x, y, nx - 0.12 * (6 - y), ramp)
                f.put(x, y, c)
    f.rect(14, 1, 17, 1, IRON[1])            # the vent valve
    f.pts(IRON[0], (14, 1))
    # a fill port and the stencilled band
    f.rect(11, 13, 12, 14, IRON[2])
    f.put(11, 13, IRON[0])
    if frame == 's':
        for x in range(4, 28):
            if (x, 22) in f.px:
                f.put(x, 22, HAZ_Y[0] if (x // 2) % 2 == 0 else HAZ_K)
    elif frame == 't':
        pass                                 # bare metal: the welds are its marking
    elif frame == 'c':
        for x in range(4, 28):
            if (x, 22) in f.px:
                f.put(x, 22, WHITE[1] if x < 14 else WHITE[3] if x < 22 else WHITE[4])
    else:
        for x in range(4, 28):
            if (x, 22) in f.px:
                f.put(x, 22, SOLAR[0] if x < 20 else SOLAR[1])
    return finish(f)


def decoupler(frame='s'):
    ramp = RAMPS[frame]
    f = Frame()

    def seam(x, y, nx, c):
        if y == 24 - int(round(1.6 * (1.0 - nx * nx) ** 0.5)) + 2:
            return HAZ_K                     # the separation plane
        if frame == 'c':
            return weave(x, y, nx, ramp)
        if frame == 't' and y == 27 + int(round(1.6 * (1.0 - nx * nx) ** 0.5)):
            return heat(nx)                  # the heat-tinted foot weld
        return c
    body(f, 18, 27, 12.6, 12.6, ramp, sag=1.6, band=seam)
    cap(f, 18, 12.6, 4.2, [ramp[0], ramp[1], ramp[2]], well=(DARK[0], DARK[2]))
    # explosive bolts in their red housings round the upper flange
    for i in range(6):
        nx = -0.84 + 1.68 * i / 5
        x = int(round(CX + nx * 12.6))
        y = 23 + int(round(1.6 * (1.0 - nx * nx) ** 0.5))
        f.put(x, y, BEACON[0] if nx < 0.2 else BEACON[1])
        f.put(x, y + 1, BEACON[1] if nx < 0.2 else BEACON[2])
        f.put(x, y - 1, HAZ_Y[0])
    return finish(f)


# ------------------------------------------------------------ payloads --

def service_module():
    f = Frame()

    def trim(x, y, nx, c):
        if y in (6, 7):
            return GOLD[1] if nx < 0.2 else GOLD[2]
        if y == 20:
            return WHITE[4]
        return c
    body(f, 5, 20, 10.6, 10.6, WHITE, sag=1.4, band=trim)
    cap(f, 5, 10.6, 2.6, [WHITE[0], WHITE[1], WHITE[2]])
    # radiator panels, louvred
    for x0 in (7, 14, 21):
        for y in range(10, 19):
            for x in range(x0, x0 + 5):
                if (x, y) not in f.px:
                    continue
                c = SOLAR[2] if (y % 2) else SLAB[1]
                if x0 == 7 and y % 2 == 0:
                    c = SLAB[0]
                f.put(x, y, c)
    # thruster quad
    f.pts(IRON[2], (5, 13), (5, 15))
    f.put(5, 14, IRON[0])
    # the retro nozzle it stands on
    f.rect(14, 22, 17, 23, IRON[1])
    f.vline(14, 22, 23, IRON[0])
    bell(f, 24, 27, 2.6, 5.6, NIOB, ribs=0, curve=0.8)
    return finish(f)


# radiator slats: light, mid
SLAB = [(132, 150, 176), (92, 108, 138)]


def capsule():
    f = Frame()

    def skin(x, y, nx, c):
        if y >= 25:
            return shade(nx, CHAR)            # the base ring
        if y == 24:
            return WHITE[4]
        if y == 9:
            return WHITE[3] if nx > -0.4 else WHITE[2]
        return c
    body(f, 5, 27, 4.0, 12.6, WHITE, sag=1.6, band=skin)
    cap(f, 5, 4.0, 1.4, [IRON[0], IRON[1], IRON[2]])     # docking collar
    f.rect(13, 3, 18, 4, IRON[1])
    f.hline(13, 18, 3, IRON[0])
    f.vline(18, 3, 4, IRON[2])
    # the hatch with its window
    f.rect(13, 12, 18, 21, WHITE[2])
    f.vline(13, 12, 21, WHITE[4])
    f.vline(18, 12, 21, WHITE[4])
    f.hline(13, 18, 12, WHITE[4])
    f.hline(13, 18, 21, WHITE[4])
    f.rect(14, 14, 17, 17, GLASS[2])
    f.pts(GLASS[0], (14, 14), (15, 14), (14, 15))
    f.pts(GLASS[1], (16, 14), (15, 15), (14, 16))
    f.put(17, 19, HAZ_Y[0])                  # the handle
    # a port either side: three seats behind three panes
    for x0 in (8, 21):
        f.rect(x0, 17, x0 + 2, 19, GLASS[2])
        f.put(x0, 17, GLASS[0])
        f.put(x0 + 1, 17, GLASS[1])
    # roll thrusters
    f.pts(HAZ_K, (6, 22), (25, 22))
    return finish(f)


def cargo_bay():
    f = Frame()

    def skin(x, y, nx, c):
        if y in (5, 6, 26, 27):
            return shade(min(1.0, nx + 0.45), STEEL)
        return c
    body(f, 5, 27, 11.6, 11.6, WHITE, sag=1.6, band=skin)
    cap(f, 5, 11.6, 3.0, [WHITE[0], WHITE[1], WHITE[2]])
    # the doors, standing ajar on a dark hold
    for y in range(9, 25):
        for x in range(8, 24):
            c = WHITE[1] if x < 14 else WHITE[2] if x < 19 else WHITE[3]
            if x in (8, 23) or y in (9, 24):
                c = WHITE[4]
            if x in (15, 16):
                c = DARK[0] if y > 9 else WHITE[4]
            if x == 14 and 9 < y < 24:
                c = WHITE[0]
            if y in (14, 19) and x not in (15, 16) and 8 < x < 23:
                c = WHITE[3] if x < 19 else WHITE[4]
            f.put(x, y, c)
    f.pts(ORANGE[0], (16, 12), (16, 21))     # a crate glimpsed inside
    f.pts(ORANGE[1], (16, 13), (16, 22))
    # hinges and latches
    f.pts(IRON[2], (8, 11), (8, 16), (8, 22), (23, 11), (23, 16), (23, 22))
    f.pts(HAZ_Y[0], (13, 16), (13, 17), (18, 16), (18, 17))
    return finish(f)


def probe():
    f = Frame()
    # solar panels on their booms
    for x0, x1 in ((2, 9), (22, 29)):
        for y in range(14, 22):
            for x in range(x0, x1 + 1):
                c = SOLAR[0] if (y < 17 and x0 == 2) else SOLAR[1]
                if (x - x0) % 3 == 2 or y in (17,):
                    c = SOLAR[2]
                f.put(x, y, c)
        f.hline(x0, x1, 13, WHITE[1])
        f.hline(x0, x1, 22, WHITE[4])
    f.hline(10, 21, 17, IRON[1])
    # the bus, wrapped in foil
    for y in range(12, 24):
        for x in range(11, 21):
            c = GOLD[1] if x < 15 else GOLD[2]
            if y == 12 or x == 11:
                c = GOLD[0]
            if x >= 19 or y == 23:
                c = GOLD[3]
            if grain(x, y, 7) == 0 and 11 < x < 19:
                c = GOLD[0]
            f.put(x, y, c)
    f.rect(13, 15, 16, 18, DARK[1])          # the camera
    f.pts(GLASS[0], (14, 16))
    f.pts(GLASS[1], (15, 16), (14, 17))
    f.put(18, 21, BEACON[0])
    # the dish
    f.ellipse(15.5, 6.5, 6.6, 3.6, lambda x, y, nx, ny: WHITE[0] if nx < -0.2 and ny < 0.3 else
              WHITE[1] if nx < 0.4 else WHITE[3])
    f.ellipse(15.5, 6.0, 4.4, 2.0, lambda x, y, nx, ny: WHITE[3] if ny < 0 else WHITE[2])
    f.vline(15, 3, 6, IRON[1])               # the feed
    f.put(15, 2, BEACON[0])
    f.rect(15, 10, 16, 11, IRON[1])
    # a whip aerial and the stand
    f.vline(21, 7, 11, IRON[0])
    f.pts(IRON[1], (12, 24), (11, 25), (10, 26), (10, 27), (19, 24), (20, 25), (21, 26), (21, 27))
    f.hline(9, 11, 28, IRON[2])
    f.hline(20, 22, 28, IRON[2])
    f.hline(13, 18, 24, IRON[2])
    return finish(f)


# ------------------------------------------------------------ fittings --

def dish(f, top, thick, ramp, rise, speck=True):
    """A blunt heat shield lying face up on the floor."""
    r = 12.6
    for y in range(top, 29):
        for x in range(2, 30):
            nx = (x - CX) / r
            if abs(nx) > 1.0:
                continue
            arc = (1.0 - nx * nx) ** 0.5
            crown = top + rise * (1.0 - arc) + 0.3
            foot = 26 + 1.8 * arc
            if y < crown or y > foot + 0.5:
                continue
            if y >= foot - thick:
                c = shade(nx, ramp[1:] + ramp[4:])       # the rim
            else:
                c = shade(nx * 0.9 + (y - top) / 26.0 - 0.1, ramp)
                if speck and grain(x, y, 3) < 2:
                    c = shade(min(1.0, nx + 0.4), ramp)
            f.put(x, y, c)


def heat_shield():
    f = Frame()
    dish(f, 19, 2.0, CORK, 5.0, speck=False)
    for x in range(2, 30):
        nx = (x - CX) / 12.6
        if abs(nx) > 1.0:
            continue
        foot = int(round(26 + 1.8 * (1.0 - nx * nx) ** 0.5))
        for y in range(20, foot - 2):        # the honeycomb's cells
            if (x, y) in f.px and (x + 2 * y) % 4 == 0:
                f.put(x, y, shade(min(1.0, nx + 0.45), CORK))
        f.put(x, foot, shade(nx, STEEL))     # the steel attach rim
    return finish(f)


def heavy_heat_shield():
    f = Frame()
    dish(f, 12, 3.0, CHAR, 7.0)
    # a steel carrier ring under it, and the tile joints
    for x in range(2, 30):
        nx = (x - CX) / 12.6
        if abs(nx) > 1.0:
            continue
        foot = int(round(26 + 1.8 * (1.0 - nx * nx) ** 0.5))
        for y in (foot - 1, foot):
            f.put(x, y, shade(nx, STEEL))
        f.put(x, foot - 5, CHAR[4])
    for x in (7, 12, 19, 24):
        for y in range(14, 23):
            if (x, y) in f.px and y % 5 != 1:
                f.put(x, y, CHAR[4] if x > 15 else CHAR[3])
    for y in (16,):
        for x in range(4, 28):
            if (x, y) in f.px:
                f.put(x, y, CHAR[4] if x > 15 else CHAR[3])
    return finish(f)


def parachutes():
    f = Frame()
    # the canister
    body(f, 19, 27, 9.6, 9.6, STEEL, sag=1.4)
    # the stowed canopy heaped over its rim in orange and white gores
    for y in range(9, 21):
        for x in range(4, 28):
            nx = (x - CX) / 10.6
            if abs(nx) > 1.0:
                continue
            arc = (1.0 - nx * nx) ** 0.5
            if y < 19.5 - 9.5 * arc or y > 19 + 1.6 * arc:
                continue
            gore = ((x + (y // 3)) // 3) % 2
            if gore:
                c = ORANGE[0] if nx < 0.1 else ORANGE[1]
            else:
                c = WHITE[0] if nx < -0.2 else WHITE[1] if nx < 0.4 else WHITE[3]
            if y % 3 == 2 and gore == 0:
                c = WHITE[3]
            if y % 3 == 2 and gore == 1:
                c = ORANGE[1]
            f.put(x, y, c)
    # pack straps and the riser shackle
    for x in (11, 20):
        for y in range(9, 27):
            if (x, y) in f.px:
                f.put(x, y, HAZ_K if y < 20 else IRON[2])
    f.rect(14, 7, 17, 9, IRON[1])
    f.hline(14, 17, 7, IRON[0])
    f.pts(DARK[0], (15, 8), (16, 8))
    f.rect(14, 22, 17, 24, HAZ_Y[0])         # the pull label
    f.pts(HAZ_K, (15, 23), (16, 23))
    return finish(f)


def landing_rockets():
    f = Frame()
    # the mounting ring
    body(f, 14, 18, 12.6, 12.6, STEEL, sag=1.6)
    cap(f, 14, 12.6, 3.6, [STEEL[0], STEEL[1], STEEL[2]], well=(DARK[0], DARK[2]))
    # four small solid motors hung from it, nozzles down
    for cx, ramp in ((5.5, BEACON), (12.0, BEACON), (19.0, BEACON), (25.5, BEACON)):
        lit = cx < 14
        for y in range(18, 25):
            for x in range(int(cx - 1.5), int(cx + 1.5) + 1):
                c = ramp[0] if x < cx - 0.6 and lit else ramp[1] if x < cx + 1 else ramp[2]
                if y == 18:
                    c = WHITE[1] if lit else WHITE[3]
                if y == 21:
                    c = HAZ_K
                f.put(x, y, c)
        for y in range(25, 29):
            half = 1.0 + (y - 25) * 0.5
            for x in range(int(cx - half + 0.5), int(cx + half + 0.5) + 1):
                f.put(x, y, NIOB[1] if x < cx else NIOB[3])
    return finish(f)


def landing_legs():
    f = Frame()
    # the collar
    body(f, 22, 27, 9.6, 9.6, STEEL, sag=1.4)
    cap(f, 22, 9.6, 2.6, [STEEL[0], STEEL[1], STEEL[2]], well=(DARK[0], DARK[2]))
    # three legs folded up against the centre, foot pads at the top
    for foot, hip, lit in ((6, 9, True), (15, 15, True), (25, 22, False)):
        for y in range(6, 24):
            t = (y - 6) / 17.0
            x = int(round(foot + (hip - foot) * t))
            f.put(x, y, ENV[1] if lit else ENV[3])
            f.put(x + 1, y, ENV[3] if lit else ENV[4])
            if y in (12, 13):                # the shock strut's sleeve
                f.put(x, y, GOLD[0] if lit else GOLD[2])
                f.put(x + 1, y, GOLD[2] if lit else GOLD[3])
        # the pad, a dished gold plate
        f.hline(foot - 2, foot + 3, 4, GOLD[0] if lit else GOLD[1])
        f.hline(foot - 2, foot + 3, 5, GOLD[2] if lit else GOLD[3])
        f.hline(foot - 1, foot + 2, 3, GOLD[1] if lit else GOLD[2])
    # the cross braces
    for x in range(8, 24):
        if x not in (15, 16):
            f.put(x, 17, IRON[1])
    f.pts(HAZ_Y[0], (9, 25), (15, 26), (22, 25))         # the release pins
    return finish(f)


def booster():
    f = Frame()

    def paint(x, y, nx, c):
        if y in (10, 11):
            return BEACON[1] if nx < 0.3 else BEACON[2]
        if y in (17, 24):
            return WHITE[4]
        if 13 <= y <= 15 and nx < -0.1 and (x + y) % 2 == 0:
            return HAZ_K
        return c
    body(f, 7, 25, 5.6, 5.6, WHITE, band=paint)
    for y in range(1, 7):                    # the nose
        r = 0.8 + (y - 1) * 0.96
        for x in range(8, 24):
            if abs(x - CX) <= r:
                f.put(x, y, shade((x - CX) / max(r, 1.0), [BEACON[0], BEACON[0], BEACON[1], BEACON[2],
                                                             BEACON[2]]))
    # the strap fittings that take the core
    for y in (9, 22):
        f.rect(21, y, 23, y + 1, STEEL[2])
        f.hline(21, 23, y, STEEL[0])
    bell(f, 26, 27, 3.0, 5.6, NIOB, ribs=0, curve=0.8)
    f.hline(13, 18, 26, NIOB[4])
    return finish(f)


# ------------------------------------------------------ stand and kit --

def launch_stand():
    f = Frame()
    for y in range(1, 30):
        for x in range(2, 30):
            # deck plate, lit from the upper left
            c = STEEL[2]
            if (x + y * 3) % 6 == 0:
                c = STEEL[1]                 # tread
            if y == 1 or x == 2:
                c = STEEL[0]
            if y == 29 or x == 29:
                c = STEEL[4]
            if y == 28 and x > 2:
                c = STEEL[3]
            # the hazard border
            if (y in (2, 3) or y in (26, 27) or x in (3, 4) or x in (27, 28)) and 2 < x < 29 and 1 < y < 28:
                c = HAZ_Y[0] if ((x + y) // 2) % 2 == 0 else HAZ_K
            f.put(x, y, c)
    # the opening over the flame trench: far wall lit, then the scorched deep
    for y in range(8, 23):
        for x in range(9, 23):
            if y < 11:
                c = CON[2] if x < 16 else CON[3]
            elif y < 14:
                c = CON[4] if grain(x, y, 5) > 2 else DARK[3]
            else:
                c = DARK[1] if grain(x, y, 9) > 1 else DARK[0]
            if x == 9:
                c = DARK[2]
            if x == 22 and y >= 11:
                c = DARK[0]
            f.put(x, y, c)
    f.hline(8, 23, 7, STEEL[4])              # the lip
    f.vline(8, 7, 23, STEEL[4])
    f.hline(8, 23, 23, STEEL[0])
    f.vline(23, 8, 23, STEEL[1])
    # the deflector's glow-scorched crown down in the trench
    f.pts(BELL[3], (13, 18), (14, 17), (15, 17), (16, 17), (17, 17), (18, 18))
    f.pts(BELL[4], (12, 19), (19, 19), (14, 18), (17, 18))
    # four hold-down clamps reaching over the opening
    for cx, cy, dx, dy in ((15, 6, 0, 1), (15, 24, 0, -1), (6, 15, 1, 0), (24, 15, -1, 0)):
        for y in range(cy - 1, cy + 3):
            for x in range(cx - 1, cx + 3):
                c = YEL[1]
                if y == cy - 1 or x == cx - 1:
                    c = YEL[0]
                if y == cy + 2 or x == cx + 2:
                    c = YEL[2]
                f.put(x, y, c)
        # the jaw
        for k in (2, 3):
            for s in (0, 1):
                x = cx + (dx * k if dx else s) + (0 if dx >= 0 else 1)
                y = cy + (dy * k if dy else s) + (0 if dy >= 0 else 1)
                f.put(x, y, IRON[0] if k == 2 else IRON[2])
        f.put(cx, cy, HAZ_K)                 # the pin
    # umbilical plate and bolts at the corners
    f.pts(STEEL[4], (6, 6), (25, 6), (6, 24), (25, 24))
    f.pts(STEEL[0], (5, 5), (24, 5), (5, 23), (24, 23))
    f.outline()
    return f.image()


def overhaul_kit():
    f = Frame()
    # the open lid standing behind
    for y in range(9, 18):
        for x in range(6, 26):
            c = BOX[2]
            if y == 9 or x == 6:
                c = BOX[1]
            if x == 25:
                c = BOX[3]
            if 11 <= y <= 15 and 8 <= x <= 23:
                c = DARK[2]                  # the lining
            f.put(x, y, c)
    # a spanner and a gauge clipped in the lid
    f.hline(9, 16, 13, STEEL[0])
    f.pts(STEEL[1], (9, 12), (9, 14), (16, 12), (16, 14))
    f.rect(19, 12, 21, 14, WHITE[1])
    f.put(20, 13, BEACON[1])
    # the tray of spares
    for y in range(18, 22):
        for x in range(5, 27):
            c = DARK[1] if y > 18 else DARK[3]
            f.put(x, y, c)
    # seal rings
    for cx in (8, 12):
        f.pts(ORANGE[0], (cx, 18), (cx + 1, 18), (cx - 1, 19), (cx - 1, 20), (cx, 21), (cx + 1, 21))
        f.pts(ORANGE[1], (cx + 2, 19), (cx + 2, 20))
    # the injector plate, drilled
    f.rect(16, 18, 20, 21, BRASS[1])
    f.hline(16, 20, 18, BRASS[0])
    f.pts(HAZ_K, (17, 19), (19, 19), (18, 20), (17, 21), (19, 21))
    # the igniter
    f.rect(23, 18, 24, 21, WHITE[1])
    f.put(23, 18, BEACON[0])
    f.put(24, 18, BEACON[1])
    # the box front
    for y in range(22, 30):
        for x in range(5, 27):
            c = BOX[1]
            if y == 22:
                c = BOX[0]
            if x == 5:
                c = BOX[0]
            if x >= 25 or y == 29:
                c = BOX[3]
            elif y >= 27:
                c = BOX[2]
            f.put(x, y, c)
    f.rect(14, 24, 17, 25, STEEL[1])         # the latch
    f.hline(14, 17, 24, STEEL[0])
    f.pts(HAZ_Y[0], (8, 24), (8, 25), (9, 24))           # the maker's plate
    f.pts(STEEL[4], (6, 23), (25, 23))
    f.outline()
    return f.image()


# ---------------------------------------------------------------- sheet --

SECTIONS = (('e', engine_sea), ('v', engine_vacuum), ('n', engine_nuclear), ('t', tank),
            ('d', decoupler), ('m', service_module), ('c', capsule), ('k', cargo_bay), ('q', probe),
            ('x', heat_shield), ('y', heavy_heat_shield), ('r', parachutes), ('l', landing_rockets),
            ('g', landing_legs), ('b', booster))
FRAMED = {'t': tank, 'd': decoupler}
NAMES = {'e': 'sea-level engine', 'v': 'vacuum engine', 'n': 'nuclear thermal engine', 't': 'propellant tank',
         'd': 'decoupler', 'm': 'service module', 'c': 'crew capsule', 'k': 'cargo bay', 'q': 'probe bus',
         'x': 'heat shield', 'y': 'heavy heat shield', 'r': 'parachutes', 'l': 'landing rockets',
         'g': 'landing legs', 'b': 'solid booster'}


def states():
    """[(state, image)] in sheet order."""
    out = [('section_' + key, draw()) for key, draw in SECTIONS]
    for key, draw in FRAMED.items():
        for frame in FRAMES:
            out.append(('section_%s_%s' % (key, frame), draw(frame)))
    out.append(('launch_stand', launch_stand()))
    out.append(('overhaul_kit', overhaul_kit()))
    return out


def build():
    table = states()
    cols = 7
    rows = (len(table) + cols - 1) // cols
    sheet = Image.new('RGBA', (cols * 32, rows * 32))
    text = '# BEGIN DMI\nversion = 4.0\n\twidth = 32\n\theight = 32\n'
    for i, (name, im) in enumerate(table):
        sheet.paste(im, ((i % cols) * 32, (i // cols) * 32))
        text += 'state = "%s"\n\tdirs = 1\n\tframes = 1\n' % name
    text += '# END DMI\n'
    return sheet, text


def write_dmi():
    sheet, text = build()
    for name, im in states():
        box = im.getbbox()
        assert box[0] >= 1 and box[2] <= 31 and box[3] <= 31, (name, box)
    meta = PngImagePlugin.PngInfo()
    meta.add_text('Description', text, zip=True)
    sheet.save(SHEET, 'PNG', pnginfo=meta, optimize=True)


def check():
    sheet, text = build()
    old = Image.open(SHEET)
    return old.info.get('Description') == text and old.convert('RGBA').tobytes() == sheet.tobytes()


def old_state(sheet, state):
    """The first frame of a state in another sheet, cut to its own size."""
    im = Image.open(ROOT / sheet)
    w = h = 32
    index, dirs, found = 0, 1, False
    for line in im.info['Description'].split('\n'):
        if line.startswith('\twidth'):
            w = int(line.split('=')[1])
        elif line.startswith('\theight'):
            h = int(line.split('=')[1])
        elif line.startswith('state = '):
            if line[9:-1] == state:
                found = True
                break
            dirs = 1
        elif line.startswith('\tdirs'):
            dirs = int(line.split('=')[1])
        elif line.startswith('\tframes'):
            index += dirs * int(line.split('=')[1])
    if not found:
        return Image.new('RGBA', (w, h))
    cols = im.size[0] // w
    x, y = (index % cols) * w, (index // cols) * h
    return im.convert('RGBA').crop((x, y, x + w, y + h))


# a works floor of concrete, a launch pad's paving, and grass
GROUNDS = ((120, 118, 112, 255), (150, 146, 136, 255), (98, 122, 78, 255))


def preview(path, scale=6):
    """The old placeholders, then every state enlarged on a works floor with
    its name, and the whole set at 1x on three grounds."""
    pad, label = 8, 28
    big = 32 * scale
    cell = big + pad
    table = states()
    cols = 6
    befores = (('rocket_section, was the 96x96 decals_wider.dmi "rocket"',
                old_state('icons/obj/decals_wider.dmi', 'rocket')),
               ('rocket_stand, was structures.dmi "catwalk" (no such state: it drew nothing)',
                old_state('icons/obj/structures.dmi', 'catwalk')),
               ('engine_overhaul_kit, was "airfilter_canister"',
                old_state('icons/obj/modern_structures.dmi', 'airfilter_canister')))
    rows = (len(table) + cols - 1) // cols
    top = pad + label + big + pad * 2
    strip = top + rows * (label + cell)
    out = Image.new('RGBA', (pad + cols * cell + 96, strip + 3 * 40 + pad + 16), (24, 24, 24, 255))
    draw = ImageDraw.Draw(out)
    for n, (text, im) in enumerate(befores):
        x = pad + n * 2 * cell
        draw.text((x, pad), 'BEFORE: ' + text[:text.index(',') + 1], fill=(240, 200, 120, 255))
        draw.text((x, pad + 12), text[text.index(',') + 2:], fill=(240, 200, 120, 255))
        tile = Image.new('RGBA', (big, big), GROUNDS[0])
        tile.alpha_composite(im.resize((big, big), Image.NEAREST))
        out.paste(tile, (x, pad + label))
    for i, (name, im) in enumerate(table):
        gx, gy = pad + (i % cols) * cell, top + (i // cols) * (label + cell)
        key = name[8:9] if name.startswith('section_') else ''
        draw.text((gx, gy), 'AFTER ' + name, fill=(230, 230, 230, 255))
        framed = name[9:10] == '_' and name[8:9] in FRAMED
        draw.text((gx, gy + 12), NAMES.get(key, '') + (' (%s)' % FRAME_NAMES[name[10:]] if framed else ''),
                  fill=(160, 170, 180, 255))
        ground = GROUNDS[1] if name == 'launch_stand' else GROUNDS[0]
        tile = Image.new('RGBA', (big, big), ground)
        tile.alpha_composite(im.resize((big, big), Image.NEAREST))
        out.paste(tile, (gx, gy + label))
    draw.text((pad, strip), '1x on works concrete, pad paving and grass', fill=(230, 230, 230, 255))
    for g, ground in enumerate(GROUNDS):
        for i, (name, im) in enumerate(table):
            small = Image.new('RGBA', (32, 32), ground)
            small.alpha_composite(im)
            out.paste(small, (pad + i * 36, strip + 16 + g * 40))
    out.save(path)


if __name__ == '__main__':
    if '--check' in sys.argv:
        if not check():
            sys.exit('stale sheet: ' + str(SHEET))
        print('rocket section sheet matches')
    else:
        write_dmi()
    if '--preview' in sys.argv:
        preview(sys.argv[sys.argv.index('--preview') + 1])
