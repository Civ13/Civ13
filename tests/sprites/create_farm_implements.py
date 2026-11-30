"""Hand-placed sprites for the drawn farm implements: the horse-drawn seed
drill and mechanical reaper, the tractor gang plough and the pull-type combine
harvester. Every pixel is placed by this script from a fixed palette (Pillow
only); no external or generated artwork. Lit from the upper left, in a dark
outline, to sit beside the slip scraper in earthworking_tools.dmi.

    python3 tests/sprites/create_farm_implements.py [--check] [--preview sheet.png]

It writes icons/obj/farm_implements.dmi, every state in 4 directions with the
pole or drawbar leading (dir is the way the implement is pulled):

  seed_drill     seed hopper on two spoked, iron-tyred wheels, a row of seed
                 tubes and coulters trailing, shafts forward
  reaper         bull wheel, platform, cutter bar and slatted reel out to the
                 implement's left, pole forward
  reaper_full    the same with tied sheaves piled on the platform
  gang_plough    steel frame, three mouldboard bottoms in a diagonal row, land
                 wheel, levers, short drawbar
  combine        painted body with grain tank and spout, header and reel out
                 to the implement's left, drawbar forward

The east and west frames of the reaper and combine are drawn apart, so the
header stays on the implement's left in both.

`--check` writes nothing and fails when the committed sheet differs from what
this script draws. `--preview <png>` writes an enlarged review sheet of every
state and direction. Released under Civ13 AGPL-3.0.
"""
import math
import sys
from pathlib import Path
from PIL import Image, ImageDraw

sys.path.insert(0, str(Path(__file__).resolve().parent))
from create_clay_lime_fire import Frame, OUT, TIMBER, IRON, SOOT, grain  # noqa: E402
from create_machine_shop import STEEL, BELT  # noqa: E402
from create_mechanical_power import line  # noqa: E402
from create_earthworking_tools import (DIRS, mirror, shaft, build, write_dmi, matches,  # noqa: E402
                                       figure_frames, scraper_dirs)

ROOT = Path(__file__).resolve().parents[2]
SHEET = ROOT / 'icons/obj/farm_implements.dmi'

# ripe straw and grain: glint, light, mid, shade
STRAW = [(236, 208, 122), (212, 176, 88), (174, 138, 62), (128, 98, 46)]
# seed corn in the drill's hopper
SEED = [(226, 204, 150), (196, 170, 112)]
# worn implement paint, a muted red: glint, light, mid, shade
RED = [(186, 92, 70), (154, 66, 52), (118, 48, 42), (84, 34, 34)]
# rubber tyre
RUBBER = [(86, 84, 88), (56, 54, 60), (36, 34, 40)]

STEEL_KEY = {'H': STEEL[0], 'S': STEEL[1], 'M': STEEL[2], 'I': IRON[1], 'D': IRON[2]}


def stamp(f, x0, y0, rows, key, flip=False):
    for j, row in enumerate(rows):
        if flip:
            row = row[::-1]
        for i, ch in enumerate(row):
            if ch != '.':
                f.put(x0 + i, y0 + j, key[ch])


def spoked_wheel(f, cx, cy, r, spokes=8, rim=IRON, spoke=TIMBER[1], back=TIMBER[4], hub=IRON[0], tyre=1.0):
    """A wheel seen side on: a tyre lit from the upper left over straight
    spokes, or a plain disc when it has none."""
    rays = [math.radians(k * 360.0 / spokes) for k in range(spokes)]
    for y in range(cy - r, cy + r + 1):
        for x in range(cx - r, cx + r + 1):
            dx, dy = x - cx, y - cy
            d = math.hypot(dx, dy)
            if d > r + 0.4:
                continue
            if d > r - tyre:
                lit = -(dx * 0.6 + dy * 0.8) / r
                c = rim[0] if lit > 0.35 else rim[2] if lit < -0.35 else rim[1]
            elif d <= 1.2:
                c = hub
            else:
                c = back
                for a in rays:
                    if dx * math.cos(a) + dy * math.sin(a) > 0 and abs(dy * math.cos(a) - dx * math.sin(a)) <= 0.5:
                        c = spoke
            f.put(x, y, c)


def end_wheel(f, x0, x1, y0, y1, ramp=IRON, tread=False):
    """A wheel seen edge on."""
    f.rect(x0, y0, x1, y1, ramp[1])
    f.vline(x0, y0, y1, ramp[0])
    f.vline(x1, y0, y1, ramp[2])
    if tread:
        for y in range(y0 + 1, y1, 2):
            f.hline(x0 + 1, x1, y, ramp[2])


def reel_front(f, x0, x1, cy, r=4):
    """The reel seen along the cut: slats one above the other between two
    end spiders, on an iron shaft."""
    f.hline(x0, x1, cy, IRON[1])
    for dy, c in ((-r, TIMBER[0]), (-r // 2, TIMBER[2]), (r // 2, TIMBER[1]), (r, TIMBER[2])):
        f.hline(x0 + 1, x1 - 1, cy + dy, c)
    for x in (x0, x1):
        f.vline(x, cy - r, cy + r, TIMBER[3])
        f.put(x, cy - r, TIMBER[1])
        f.put(x, cy, IRON[0])


def reel_end(f, cx, cy, r):
    """The reel seen from its end: six arms with a slat at each tip."""
    for k in range(6):
        a = math.radians(60 * k)
        tx, ty = round(cx + r * math.cos(a)), round(cy + r * math.sin(a))
        line(f, cx, cy, tx, ty, TIMBER[2] if ty <= cy else TIMBER[3])
        f.put(tx, ty, TIMBER[0])
    f.put(cx, cy, IRON[0])


def sheaf(f, x, y, n, heads_right=True):
    """A tied sheaf lying on its side: three rows of straw, a band, and the
    ears splayed at one end."""
    for i in range(n):
        for j in range(3):
            c = STRAW[j]
            if grain(x + i, y + j, 7) == 0:
                c = STRAW[j + 1]
            f.put(x + i, y + j, c)
    band = x + (n // 3 if heads_right else n - 1 - n // 3)
    f.vline(band, y, y + 2, STRAW[3])
    ears = x + n - 1 if heads_right else x
    f.put(ears, y - 1, STRAW[0])
    f.put(ears, y + 3, STRAW[2])


# --------------------------------------------------------------- seed drill --

def hopper_plan(f):
    """The open hopper from above, with seed in it."""
    f.rect(7, 9, 24, 14, TIMBER[1])
    f.hline(7, 24, 9, TIMBER[0])
    f.vline(7, 9, 14, TIMBER[0])
    f.vline(24, 9, 14, TIMBER[2])
    for y in range(10, 14):
        for x in range(8, 24):
            c = SEED[0] if grain(x, y, 4) > 3 else SEED[1]
            if y == 10 or x == 8:
                c = TIMBER[4]
            f.put(x, y, c)


def hopper_wall(f, dark):
    """The hopper wall nearest the viewer, leaning in toward the seed outlets."""
    k = 1 if dark else 0
    for i, y in enumerate(range(15, 21)):
        inset = i // 2
        f.hline(7 + inset, 24 - inset, y, TIMBER[2 + k])
        f.put(7 + inset, y, TIMBER[1 + k])
        f.put(24 - inset, y, TIMBER[3 + k])
    f.hline(8, 23, 17, TIMBER[3 + k])
    f.hline(9, 22, 20, TIMBER[4])


def drill_south():
    """Drawn toward the viewer: shafts below, the coulters away at the top."""
    f = Frame()
    f.hline(8, 23, 6, TIMBER[3])                # coulter bar
    for x in (9, 13, 18, 22):
        f.vline(x, 4, 8, IRON[1])
        f.put(x, 3, STEEL[1])
    f.hline(5, 26, 19, IRON[1])                 # axle
    end_wheel(f, 3, 5, 8, 25)
    end_wheel(f, 26, 28, 8, 25)
    hopper_plan(f)
    hopper_wall(f, False)
    shaft(f, 11, 21, 10, 30)
    shaft(f, 20, 21, 21, 30)
    f.pts(TIMBER[0], (10, 30), (21, 30))
    f.outline()
    return f


def drill_north():
    """Drawn away from the viewer: shafts above, seed tubes and coulters below."""
    f = Frame()
    shaft(f, 10, 1, 11, 9)
    shaft(f, 21, 1, 20, 9)
    f.pts(TIMBER[0], (10, 1), (21, 1))
    f.hline(5, 26, 18, IRON[1])
    end_wheel(f, 3, 5, 7, 24)
    end_wheel(f, 26, 28, 7, 24)
    hopper_plan(f)
    hopper_wall(f, True)
    f.hline(8, 23, 23, TIMBER[2])               # coulter bar
    for x in (9, 13, 18, 22):
        f.vline(x, 21, 25, IRON[0])
        f.pts(STEEL[0], (x, 26))
        f.pts(STEEL[2], (x, 27))
    f.outline()
    return f


def drill_east():
    """Side on: coulters to the left, shafts to the right."""
    f = Frame()
    # coulter beam, standard and share, with the seed tube down to it
    f.hline(3, 14, 20, TIMBER[2])
    f.hline(3, 14, 21, TIMBER[3])
    line(f, 4, 22, 5, 26, IRON[1])
    f.pts(STEEL[0], (5, 27), (6, 27))
    line(f, 10, 14, 6, 21, IRON[0])
    # hopper, narrower at the foot
    for y in range(5, 15):
        inset = (y - 5) // 3
        x0, x1 = 8 + inset, 22 - inset
        f.hline(x0, x1, y, TIMBER[2])
        f.put(x0, y, TIMBER[1])
        f.put(x1, y, TIMBER[3])
    f.hline(8, 22, 5, TIMBER[0])
    f.hline(9, 21, 6, TIMBER[1])
    f.hline(10, 20, 10, TIMBER[3])
    f.hline(10, 20, 4, SEED[1])
    f.pts(SEED[0], (11, 4), (14, 4), (15, 4), (18, 4))
    spoked_wheel(f, 15, 20, 7)
    # shafts rising to the horse
    line(f, 21, 17, 30, 13, TIMBER[1])
    line(f, 21, 18, 30, 14, TIMBER[3])
    f.pts(TIMBER[0], (30, 13))
    f.outline()
    return f


def drill_dirs():
    east = drill_east()
    return [drill_south(), drill_north(), east, mirror(east)]


# ------------------------------------------------------------------- reaper --
# The platform and cutter bar are on the implement's left: screen right when it
# comes toward the viewer, screen left going away, the far side heading east.

def platform(f, x0, x1, y0, y1):
    for y in range(y0, y1 + 1):
        for x in range(x0, x1 + 1):
            c = TIMBER[2]
            if y == y0:
                c = TIMBER[4]
            elif (x - x0) % 4 == 3:
                c = TIMBER[3]
            elif grain(x, y, 2) == 0:
                c = TIMBER[1]
            f.put(x, y, c)


def knife(f, x0, x1, y_bar, y_teeth):
    f.hline(x0, x1, y_bar, STEEL[1])
    for x in range(x0, x1 + 1, 2):
        f.put(x, y_teeth, STEEL[0])


def reaper_south(full):
    f = Frame()
    end_wheel(f, 4, 7, 8, 25)
    for y in range(10, 25, 3):
        f.hline(4, 7, y, STEEL[2])              # cleats
    f.rect(8, 16, 12, 17, TIMBER[2])
    f.hline(8, 12, 16, TIMBER[1])
    platform(f, 13, 28, 13, 19)
    if full:
        sheaf(f, 14, 14, 8)
        sheaf(f, 20, 16, 8, False)
        sheaf(f, 16, 12, 9)
    knife(f, 13, 29, 20, 21)
    f.vline(30, 15, 22, TIMBER[1])              # divider
    f.put(30, 23, TIMBER[0])
    f.vline(13, 8, 12, TIMBER[3])
    f.vline(29, 8, 19, TIMBER[3])
    reel_front(f, 13, 29, 8)
    shaft(f, 10, 18, 10, 30)
    f.pts(TIMBER[0], (10, 30))
    f.outline()
    return f


def reaper_north(full):
    f = Frame()
    shaft(f, 20, 1, 20, 14)
    f.pts(TIMBER[0], (20, 1))
    end_wheel(f, 23, 26, 7, 24)
    for y in range(9, 24, 3):
        f.hline(23, 26, y, STEEL[2])
    f.rect(19, 15, 22, 16, TIMBER[2])
    f.hline(19, 22, 15, TIMBER[1])
    f.vline(1, 9, 20, TIMBER[1])                # divider
    f.put(1, 8, TIMBER[0])
    knife(f, 2, 18, 13, 12)
    platform(f, 3, 18, 14, 21)
    f.hline(3, 18, 22, TIMBER[1])
    f.hline(3, 18, 23, TIMBER[3])
    if full:
        sheaf(f, 4, 15, 8)
        sheaf(f, 9, 18, 9, False)
        sheaf(f, 6, 13, 9)
    f.vline(2, 7, 13, TIMBER[3])
    f.vline(18, 7, 13, TIMBER[3])
    reel_front(f, 2, 18, 7)
    f.outline()
    return f


def reaper_side(full, near):
    """Heading right. `near` puts the platform, knife and reel in front of the
    bull wheel (the west frame, before it is mirrored)."""
    f = Frame()

    def header(base):
        """Platform edge on row `base`, with the knife, divider and reel."""
        x0 = 2 if near else 1
        f.hline(x0, 23, base, TIMBER[1])
        f.hline(x0, 23, base + 1, TIMBER[2])
        f.hline(x0, 23, base + 2, TIMBER[3])
        if full:
            sheaf(f, x0, base - 3, 9)
            sheaf(f, x0 + 1, base - 6, 8)
            if near:
                sheaf(f, 12, base - 3, 9)
        line(f, 22, base - 1, 23, base - 12, TIMBER[3])     # reel post
        line(f, 22, base - 2, 27, base + 1, TIMBER[1])      # divider
        f.hline(24, 28, base + 2, STEEL[1])
        f.put(29, base + 2, STEEL[0])
        reel_end(f, 23, base - 12, 5)

    def wheel_and_pole():
        spoked_wheel(f, 16, 19, 7, spoke=IRON[0], back=(44, 40, 44), hub=STEEL[1])
        line(f, 23, 18, 30, 16, TIMBER[1])
        line(f, 23, 19, 30, 17, TIMBER[3])
        f.put(30, 16, TIMBER[0])

    if near:
        wheel_and_pole()
        header(24)
    else:
        header(20)
        wheel_and_pole()
    f.outline()
    return f


def reaper_dirs(full):
    return [reaper_south(full), reaper_north(full), reaper_side(full, False), mirror(reaper_side(full, True))]


# -------------------------------------------------------------- gang plough --

MOULD_FRONT = (
    '..HHS..',
    '.HHSSM.',
    'HHSSMM.',
    'HSSMM..',
    'SSMM...',
    '.SMMI..',
    '..MII..',
    '...I...',
)

MOULD_BACK = (
    '.SSM...',
    'SSMMI..',
    'SMMMII.',
    '.MMIII.',
    '..MIID.',
    '...ID..',
)

MOULD_SIDE = (
    'HH.......',
    'HHS......',
    '.HSS.....',
    '.HSSM....',
    '..SSMM...',
    '..SMMMMH.',
    '...IIIIHH',
)


def lever(f, x0, y0, x1, y1):
    line(f, x0, y0, x1, y1, IRON[0])
    f.put(x1, y1, STEEL[0])


def plough_south():
    """Drawn toward the viewer: the bottoms show their bright faces."""
    f = Frame()
    f.hline(5, 8, 8, IRON[2])
    end_wheel(f, 3, 4, 5, 11)                   # furrow wheel
    f.hline(23, 25, 18, IRON[2])
    end_wheel(f, 26, 28, 13, 22)                # land wheel
    f.vline(27, 14, 21, RED[2])
    for x, top in ((9, 4), (15, 8), (21, 12)):
        f.vline(x, top + 6, 21, RED[0])
        f.vline(x + 1, top + 6, 21, RED[2])
    for x, top in ((9, 4), (15, 8), (21, 12)):
        stamp(f, x - 3, top, MOULD_FRONT, STEEL_KEY)
    f.hline(7, 24, 22, RED[0])
    f.hline(7, 24, 23, RED[2])
    lever(f, 6, 21, 6, 14)
    lever(f, 13, 21, 12, 16)
    line(f, 11, 24, 15, 28, IRON[1])
    line(f, 20, 24, 16, 28, IRON[1])
    f.rect(15, 28, 16, 30, IRON[0])
    f.put(15, 30, STEEL[0])
    f.outline()
    return f


def plough_north():
    """Drawn away from the viewer: the backs of the mouldboards trail."""
    f = Frame()
    f.rect(15, 1, 16, 3, IRON[0])
    f.put(15, 1, STEEL[0])
    line(f, 15, 4, 11, 8, IRON[1])
    line(f, 16, 4, 20, 8, IRON[1])
    f.hline(6, 8, 14, IRON[2])
    end_wheel(f, 3, 5, 9, 18)                   # land wheel
    f.vline(4, 10, 17, RED[2])
    f.hline(23, 26, 24, IRON[2])
    end_wheel(f, 27, 28, 21, 27)                # furrow wheel
    f.hline(7, 24, 9, RED[0])
    f.hline(7, 24, 10, RED[2])
    for x, end in ((9, 14), (15, 18), (21, 22)):
        f.vline(x, 11, end + 1, RED[1])
        f.vline(x + 1, 11, end + 1, RED[2])
    for x, end in ((9, 14), (15, 18), (21, 22)):
        stamp(f, x - 2, end, MOULD_BACK, STEEL_KEY)
    lever(f, 24, 9, 25, 3)
    lever(f, 18, 9, 19, 5)
    f.outline()
    return f


def plough_east():
    """Side on: three bottoms under the beam, the nearest lowest."""
    f = Frame()
    spoked_wheel(f, 25, 21, 4, spokes=4, spoke=RED[1], back=(44, 40, 44))
    for x0, top in ((16, 16), (9, 18), (2, 20)):
        f.vline(x0 + 3, 13, top + 1, IRON[1])
        f.vline(x0 + 4, 13, top + 1, IRON[2])
        stamp(f, x0, top, MOULD_SIDE, STEEL_KEY)
    f.hline(3, 24, 11, RED[0])
    f.hline(3, 24, 12, RED[2])
    line(f, 24, 12, 29, 17, IRON[0])
    line(f, 24, 13, 28, 17, IRON[1])
    f.pts(STEEL[0], (30, 18))
    f.pts(IRON[0], (29, 18))
    lever(f, 13, 10, 10, 4)
    lever(f, 17, 10, 16, 5)
    f.outline()
    return f


def plough_dirs():
    east = plough_east()
    return [plough_south(), plough_north(), east, mirror(east)]


# ------------------------------------------------------------------ combine --
# Header on the implement's left, as on the reaper.

def tank_plan(f, x0, x1, spout_left):
    """The grain tank standing on the body, grain showing, spout out the side."""
    if spout_left:
        line(f, x0, 5, x0 - 5, 3, STEEL[1])
        line(f, x0, 6, x0 - 5, 4, STEEL[2])
    else:
        line(f, x1, 5, x1 + 5, 3, STEEL[1])
        line(f, x1, 6, x1 + 5, 4, STEEL[2])
    f.rect(x0, 2, x1, 8, STEEL[1])
    f.hline(x0, x1, 2, STEEL[0])
    f.vline(x0, 2, 8, STEEL[0])
    f.vline(x1, 2, 8, STEEL[2])
    f.hline(x0, x1, 8, STEEL[2])
    for x in range(x0 + 1, x1):
        f.put(x, 3, STRAW[0] if grain(x, 3, 1) > 4 else STRAW[1])
        f.put(x, 4, STRAW[2])


def combine_south():
    f = Frame()
    end_wheel(f, 1, 3, 17, 26, RUBBER, tread=True)
    # header: pan, knife and reel
    f.rect(16, 18, 29, 22, RED[1])
    f.hline(16, 29, 18, RED[0])
    f.hline(16, 29, 22, RED[3])
    knife(f, 16, 29, 23, 24)
    f.vline(30, 13, 24, RED[2])
    f.put(30, 25, RED[0])
    f.vline(16, 13, 17, IRON[1])
    reel_front(f, 16, 30, 13)
    # body
    f.rect(4, 8, 15, 12, RED[0])
    f.hline(4, 15, 12, RED[1])
    f.rect(4, 13, 15, 23, RED[1])
    f.vline(4, 13, 23, RED[0])
    f.vline(15, 13, 23, RED[2])
    f.hline(4, 15, 23, RED[3])
    f.rect(7, 15, 12, 19, RED[2])               # access door
    f.hline(7, 12, 15, RED[3])
    f.put(11, 17, STEEL[1])
    f.hline(5, 14, 21, STRAW[2])                # trim line
    tank_plan(f, 6, 13, True)
    f.rect(9, 24, 10, 29, IRON[0])
    f.vline(10, 24, 29, IRON[1])
    f.pts(STEEL[0], (9, 30), (10, 30))
    f.outline()
    return f


def combine_north():
    f = Frame()
    f.rect(21, 1, 22, 7, IRON[0])
    f.vline(22, 1, 7, IRON[1])
    f.pts(STEEL[0], (21, 1))
    end_wheel(f, 28, 30, 17, 26, RUBBER, tread=True)
    # header from behind: reel over the back of the pan
    f.vline(1, 12, 22, RED[1])
    f.put(1, 11, RED[0])
    f.vline(15, 11, 16, IRON[1])
    reel_front(f, 2, 15, 11)
    f.rect(2, 17, 15, 22, RED[2])
    f.hline(2, 15, 17, RED[1])
    f.hline(2, 15, 22, RED[3])
    # body, with straw coming off the walkers at the back
    f.rect(16, 8, 27, 12, RED[0])
    f.hline(16, 27, 12, RED[1])
    f.rect(16, 13, 27, 23, RED[2])
    f.vline(16, 13, 23, RED[1])
    f.vline(27, 13, 23, RED[3])
    f.hline(16, 27, 23, RED[3])
    f.rect(18, 15, 25, 21, SOOT)
    f.hline(19, 24, 21, STRAW[2])
    f.hline(20, 23, 20, STRAW[1])
    f.pts(STRAW[0], (21, 19), (23, 20))
    f.pts(STRAW[2], (20, 22), (22, 22), (23, 23))
    tank_plan(f, 18, 25, False)
    f.outline()
    return f


def combine_side(near):
    """Heading right. `near` puts the header in front of the body (the west
    frame, before it is mirrored)."""
    f = Frame()

    def header(dy):
        f.vline(25, 13 + dy, 19 + dy, IRON[1])
        f.rect(21, 19 + dy, 28, 22 + dy, RED[1])
        f.hline(21, 28, 19 + dy, RED[0])
        f.hline(21, 28, 22 + dy, RED[3])
        f.hline(29, 30, 22 + dy, STEEL[0])
        reel_end(f, 25, 13 + dy, 4)

    def body():
        # spout up and back from the tank
        line(f, 9, 4, 3, 1, STEEL[1])
        line(f, 9, 5, 3, 2, STEEL[2])
        f.rect(9, 3, 17, 8, STEEL[1])
        f.hline(9, 17, 3, STEEL[0])
        f.vline(17, 3, 8, STEEL[2])
        f.hline(10, 16, 2, STRAW[1])
        f.pts(STRAW[0], (11, 2), (14, 2))
        for y in range(9, 22):
            x0 = 4 + max(0, 2 - (y - 9))        # the straw hood slopes back
            x1 = 20 + max(0, (y - 12) // 2)     # the feeder house runs down to the header
            f.hline(x0, x1, y, RED[1])
            f.put(x0, y, RED[0])
            f.put(x1, y, RED[2])
        f.hline(6, 20, 9, RED[0])
        f.hline(5, 25, 21, RED[3])
        f.hline(6, 19, 19, STRAW[2])            # trim line
        # belt between two pulleys
        line(f, 8, 16, 16, 13, BELT[1])
        f.rect(15, 12, 17, 14, IRON[1])
        f.put(16, 13, STEEL[0])
        f.rect(7, 15, 8, 16, IRON[1])
        f.put(7, 15, STEEL[1])
        spoked_wheel(f, 11, 23, 4, spokes=0, rim=RUBBER, back=RED[2], hub=STEEL[1], tyre=1.9)
        f.hline(21, 29, 23, IRON[0])
        f.hline(21, 29, 24, IRON[2])
        f.put(30, 23, STEEL[0])

    if near:
        body()
        header(3)
    else:
        header(0)
        body()
    f.outline()
    return f


def combine_dirs():
    return [combine_south(), combine_north(), combine_side(False), mirror(combine_side(True))]


# -------------------------------------------------------------------- sheet --

def states():
    """[(state, dirs, [frame][dir] frames, delay)] in sheet order."""
    return [
        ('seed_drill', 4, [drill_dirs()], 0),
        ('reaper', 4, [reaper_dirs(False)], 0),
        ('reaper_full', 4, [reaper_dirs(True)], 0),
        ('gang_plough', 4, [plough_dirs()], 0),
        ('combine', 4, [combine_dirs()], 0),
    ]


def check_drawing():
    """Nothing may be cut off by the tile, and every drawing keeps its outline."""
    made = {name: frames[0] for name, _, frames, _ in states()}
    for name, frames in made.items():
        assert len(frames) == 4, name
        for d, f in enumerate(frames):
            assert len(f.px) > 120, '%s %s is nearly empty' % (name, DIRS[d])
            for (x, y), c in f.px.items():
                if c != OUT:
                    assert 0 < x < 31 and 0 < y < 31, '%s %s is cut off at %d,%d' % (name, DIRS[d], x, y)
    for d in range(4):
        empty, full = made['reaper'][d].px, made['reaper_full'][d].px
        straw = [p for p, c in full.items() if c in STRAW and empty.get(p) != c]
        assert len(straw) >= 30, 'reaper_full %s shows too little grain' % DIRS[d]


# ------------------------------------------------------------------ preview --

def preview(path, scale=6):
    """Every state and direction on grass and dirt, with the slip scraper and
    a figure for scale, and the whole set again at 2x and 1x."""
    grass, dirt = (98, 122, 78, 255), (124, 100, 74, 255)
    body = figure_frames()
    rows = [(name + '  S N E W | on dirt', [f.image() for f in frames[0]] * 2) for name, _, frames, _ in states()]
    rows.append(('for scale: slip_scraper S N E W | figure', [f.image() for f in scraper_dirs(False)] + body))
    pad, label_h, wide = 6, 14, 8
    cell = 32 * scale + pad
    out = Image.new('RGBA', (pad + wide * cell + pad + wide * (64 + pad) + wide * (32 + pad),
                             pad + len(rows) * (cell + label_h) + pad), (24, 24, 24, 255))
    draw = ImageDraw.Draw(out)
    y = pad
    for label, tiles in rows:
        draw.text((pad, y), label, fill=(230, 230, 230, 255))
        y += label_h
        for i, tile in enumerate(tiles):
            bg = Image.new('RGBA', (32, 32), grass if i < 4 else dirt)
            bg.alpha_composite(tile)
            out.paste(bg.resize((32 * scale, 32 * scale), Image.NEAREST), (pad + i * cell, y))
            x2 = pad + wide * cell + pad
            out.paste(bg.resize((64, 64), Image.NEAREST), (x2 + i * (64 + pad), y))
            out.paste(bg, (x2 + wide * (64 + pad) + i * (32 + pad), y))
        y += cell
    out.save(path)


def main():
    check_drawing()
    if '--check' in sys.argv:
        if not matches(SHEET, states()):
            sys.exit('stale sheet: ' + str(SHEET.relative_to(ROOT)))
        print('farm implement sheet matches')
    else:
        write_dmi(SHEET, states())
    if '--preview' in sys.argv[1:-1]:
        target = Path(sys.argv[sys.argv.index('--preview') + 1])
        target.parent.mkdir(parents=True, exist_ok=True)
        preview(target)


if __name__ == '__main__':
    main()
