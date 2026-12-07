#!/usr/bin/env python3
"""Draw the tank crew's instrument panel: icons/mob/screen/tank.dmi.

The panel is a block of HUD tiles shown to the crew of a tank. Every tile is
built on the blank vehicle HUD tile cut from icons/mob/screen/vehicle.dmi, so
the panel matches the driving buttons, and it shares its palette, dial and
lamps with the train driver's panel (tests/sprites/create_train_cab_hud.py).
The game writes its numbers as maptext over or under the tiles; "overlay"
states are transparent except for the part they light and are laid over their
base tile.

  blank                nothing: the holder for the lines of text
  dial_fuel            fuel gauge, steel: red near empty, E and F
  needle_0 .. needle_10  overlay: the fuel needle; 0 is the bottom left stop
                       (empty), 5 straight up and 10 the bottom right stop
  hull                 the hull from above, nose up, a track on each side; the
                       middle is left plain
  hull_front_0 .. 3    overlays: one armour side in its state: 0 intact
  hull_back_0 .. 3       (green), 1 damaged (amber), 2 critical (red),
  hull_left_0 .. 3       3 breached (black, edged red, with a crack)
  hull_right_0 .. 3
  track_left_out       overlays: that side's track thrown, red and parted
  track_right_out
  engine               engine block with an empty lamp socket; the bottom rows
                       are left clear for the speed line
  engine_off           overlay: unlit lamp
  engine_on            overlay: green lamp
  engine_broken        overlay: red lamp and smoke over the block
  bearing              gun bearing dial: sixteen marks round a small hull that
                       always points nose up
  gun_0 .. gun_15      overlay: the gun barrel from the centre outward, clockwise
                       in 22.5 degree steps; 0 is over the nose, 4 right,
                       8 over the back, 12 left
  traverse_left        button: turn the turret anticlockwise
  traverse_right       button: turn the turret clockwise
  range_down           button: shorten the range (crosshair, red chevrons down)
  range_up             button: lengthen the range (crosshair, green chevrons up)
  weapon_switch        button: two different rounds and a pair of swap arrows
  fire                 button: the red firing button
  range                rangefinder window; the middle is dark and empty for
                       the range number
  breech               the gun's breech from behind, chamber open, with an
                       empty lamp socket
  breech_loaded        overlay: green lamp and the brass base of a shell
  breech_empty         overlay: red lamp, chamber empty
  breech_loading       overlay: amber lamp
  crew                 four seat lamps: D driver, G gunner, L loader,
                       C commander
  crew_driver_0 .. 2   overlays: that seat's lamp: 0 empty seat (grey),
  crew_gunner_0 .. 2     1 crewed and fit (green), 2 crewman down (red)
  crew_loader_0 .. 2
  crew_commander_0 .. 2
  mfd                  button: open a crew display window (code/modules/mfd/): a
                       small screen showing the hull from above with its gun,
                       and soft keys under it; the train cab's display key
                       with a tank on the glass

  python3 tests/sprites/create_tank_crew_hud.py                  write the sheet
  python3 tests/sprites/create_tank_crew_hud.py --check          verify the committed sheet
  python3 tests/sprites/create_tank_crew_hud.py --preview <png>  also write a labelled design preview
"""
import math
import sys
from pathlib import Path
from PIL import Image, ImageDraw

sys.path.insert(0, str(Path(__file__).resolve().parent))
from create_water_animation import SIZE, read_dmi  # noqa: E402
import create_train_cab_hud as train  # noqa: E402
from create_train_cab_hud import (  # noqa: E402
    AMBER, AMBER_HOT, BRASS, BRASS_DARK, BRASS_LIT, CENTRE, CREAM, CREAM_EDGE, FACE, GREEN, GREEN_DIM,
    GREEN_HOT, INK, MARK, RED, RED_DIM, RED_HOT, STEEL, STEEL_DARK, STEEL_LIT, TAN_DARK,
    blank, blank_tile, dial, font, lamp, line, outlined, polar, put, rect, same, write_sheet)

ROOT = Path(__file__).resolve().parents[2]
SHEET = ROOT / 'icons/mob/screen/tank.dmi'
SOURCE = ROOT / 'icons/mob/screen/vehicle.dmi'
NEEDLES = 11  # fuel needle positions, 0 to 10
BEARINGS = 16  # gun directions
SMOKE, SMOKE_DARK = (150, 150, 150), (84, 84, 88)
GREY, GREY_LIT = (96, 100, 104), (150, 154, 158)
PLATE = (85, 65, 49), (91, 71, 54)  # the tile's own scan lines: odd rows, even rows

# 3x5 letters for the labels cut into the tiles.
FONT = dict(train.FONT)
FONT.update({
    'D': ('##.', '#.#', '#.#', '#.#', '##.'),
    'G': ('.##', '#..', '#.#', '#.#', '.##'),
    'L': ('#..', '#..', '#..', '#..', '###'),
    'C': ('.##', '#..', '#..', '#..', '.##'),
})

STATUS = (  # armour and lamp colours: fill, highlight
    (GREEN, GREEN_HOT),
    (AMBER, AMBER_HOT),
    (RED, RED_HOT),
)


def letter(px, char, x, y, colour):
    for dy, row in enumerate(FONT[char]):
        for dx, c in enumerate(row):
            if c == '#':
                put(px, x + dx, y + dy, colour)


def disc(px, cx, cy, radius, colour, inner=-1.0):
    """Every pixel whose centre is between inner and radius from the centre."""
    for y in range(SIZE):
        for x in range(SIZE):
            if inner < math.hypot(x - cx, y - cy) <= radius:
                put(px, x, y, colour(x, y) if callable(colour) else colour)


def mirrored(im):
    """The same tile flipped left to right; the blank tile is symmetric."""
    return im.transpose(Image.FLIP_LEFT_RIGHT)


# ------------------------------------------------------------------ fuel gauge

def fuel_needle(index):
    return train.needle(index * (train.NEEDLES - 1) // (NEEDLES - 1))


# ---------------------------------------------------------------- hull diagram

HULL_X0, HULL_X1, HULL_Y0, HULL_Y1 = 10, 21, 7, 24  # the hull box; the nose adds row 6
TRACK_Y0, TRACK_Y1 = 6, 25
TRACK_X = {'left': 6, 'right': 23}  # left edge of each 3px track


def side_cells(side):
    """(x, y, on the outer edge) for each pixel of one armour side, and its crack."""
    if side == 'front':
        cells = [(x, 6, True) for x in range(12, 20)]
        cells += [(x, 7, x < 12 or x > 19) for x in range(HULL_X0, HULL_X1 + 1)]
        cells += [(x, 8, False) for x in range(HULL_X0, HULL_X1 + 1)]
        return cells, ((15, 8), (16, 9), (15, 10), (15, 11))
    if side == 'back':
        cells = [(x, y, y == HULL_Y1) for y in (23, 24) for x in range(HULL_X0, HULL_X1 + 1)]
        return cells, ((16, 23), (15, 22), (16, 21), (16, 20))
    if side == 'left':
        cells = [(x, y, x == HULL_X0) for y in range(9, 23) for x in (10, 11)]
        return cells, ((11, 15), (12, 16), (13, 15), (14, 15))
    cells, crack = side_cells('left')
    return [(31 - x, y, outer) for x, y, outer in cells], tuple((31 - x, y) for x, y in crack)


def track(px, side, thrown):
    x = TRACK_X[side]
    for y in range(TRACK_Y0, TRACK_Y1 + 1):
        link = y % 2 == 0
        if thrown:
            rect(px, x, y, x + 2, y, RED if link else RED_DIM)
        else:
            rect(px, x, y, x + 2, y, STEEL_LIT if link else STEEL_DARK)
    if thrown:
        # the track has parted: the plate shows through and a link lies loose
        for y in range(14, 18):
            rect(px, x, y, x + 2, y, PLATE[0] if y % 2 else PLATE[1])
        loose = x - 1 if side == 'left' else x + 3
        put(px, loose, 15, RED)
        put(px, loose, 16, RED_HOT)
        rect(px, x, 13, x + 2, 13, RED_HOT)
        rect(px, x, 18, x + 2, 18, RED_HOT)


def hull(tile):
    im = tile.copy()
    px = im.load()
    for side in ('left', 'right'):
        track(px, side, False)
    rect(px, HULL_X0, HULL_Y0, HULL_X1, HULL_Y1, STEEL)
    for side in ('front', 'back', 'left', 'right'):
        for x, y, outer in side_cells(side)[0]:
            put(px, x, y, STEEL_DARK if outer else INK)
    # the nose: a lighter lip so the front reads without a colour over it
    rect(px, 14, 6, 17, 6, MARK)
    return im


def hull_side(side, state):
    im = blank()
    px = im.load()
    cells, crack = side_cells(side)
    for x, y, outer in cells:
        if state == 3:
            put(px, x, y, RED if outer else INK)
        else:
            colour, hot = STATUS[state]
            put(px, x, y, colour)
    if state == 3:
        for x, y in crack:
            put(px, x, y, RED)
        put(px, crack[0][0], crack[0][1], RED_HOT)
    else:
        # a highlight along the middle of the outer edge
        edge = [(x, y) for x, y, outer in cells if outer]
        cx = sum(x for x, _ in edge) / len(edge)
        cy = sum(y for _, y in edge) / len(edge)
        for x, y in edge:
            if abs(x - cx) <= 2 and abs(y - cy) <= 2 and (side in ('left', 'right') or y in (6, HULL_Y1)):
                put(px, x, y, STATUS[state][1])
    return im


def track_out(side):
    im = blank()
    track(im.load(), side, True)
    return im


# ---------------------------------------------------------------------- engine

ENGINE_LAMP = (24, 6)


def engine(tile):
    """An engine block seen from the side: heads, block, sump, fan and exhaust."""
    im = tile.copy()
    px = im.load()
    rect(px, 10, 8, 19, 10, STEEL_LIT)  # cylinder heads
    rect(px, 10, 8, 19, 8, MARK)
    for x in (12, 15, 18):
        rect(px, x, 8, x, 10, STEEL_DARK)
    rect(px, 9, 11, 20, 16, STEEL)  # block
    rect(px, 9, 11, 20, 11, STEEL_LIT)
    rect(px, 9, 16, 20, 16, STEEL_DARK)
    rect(px, 20, 12, 20, 15, STEEL_DARK)
    for x in (11, 14, 17):
        rect(px, x, 13, x + 1, 14, INK)  # ports
    rect(px, 11, 17, 18, 17, STEEL_DARK)  # sump
    rect(px, 6, 11, 7, 16, MARK)  # fan
    rect(px, 8, 13, 8, 14, STEEL_LIT)
    put(px, 6, 11, STEEL_LIT)
    put(px, 6, 16, STEEL_LIT)
    rect(px, 21, 13, 23, 14, STEEL_DARK)  # exhaust stub
    put(px, 23, 13, STEEL_LIT)
    x, y = ENGINE_LAMP
    rect(px, x - 1, y - 1, x + 2, y + 2, TAN_DARK)
    rect(px, x, y, x + 1, y + 1, INK)
    return im


def engine_lamp(state):
    im = blank()
    px = im.load()
    x, y = ENGINE_LAMP
    if state == 'off':
        rect(px, x, y, x + 1, y + 1, STEEL)
        put(px, x, y, GREY)
    elif state == 'on':
        lamp(px, x, y, GREEN, GREEN_HOT)
    else:
        lamp(px, x, y, RED, RED_HOT)
        for sx, sy, colour, alpha in (
                (13, 7, SMOKE_DARK, 255), (14, 6, SMOKE, 255), (15, 7, SMOKE, 255), (15, 6, SMOKE_DARK, 255),
                (16, 5, SMOKE, 255), (17, 6, SMOKE, 255), (16, 6, SMOKE_DARK, 255), (18, 5, SMOKE, 200),
                (12, 6, SMOKE, 200), (13, 5, SMOKE, 160), (19, 6, SMOKE, 160), (17, 7, SMOKE_DARK, 255),
                (14, 5, SMOKE_DARK, 200)):
            put(px, sx, sy, colour, alpha)
        # a crack down the block
        for sx, sy in ((14, 11), (15, 12), (14, 13), (15, 14), (15, 15)):
            put(px, sx, sy, RED)
    return im


# ---------------------------------------------------------------- gun bearing

def bearing(tile):
    im = dial(tile, (STEEL_LIT, STEEL, STEEL_DARK), ticks=0)
    px = im.load()
    for i in range(BEARINGS):
        a = i * 360.0 / BEARINGS
        if i == 0:
            radii, colour = (10.6, 9.7), AMBER  # dead ahead
        elif i % 4 == 0:
            radii, colour = (10.6, 9.7), MARK
        elif i % 2 == 0:
            radii, colour = (10.6,), MARK
        else:
            radii, colour = (10.6,), GREY
        for r in radii:
            x, y = polar(a, r)
            put(px, int(round(x)), int(round(y)), colour)
    # the hull, fixed nose up: tracks either side and a lighter nose
    rect(px, 14, 12, 17, 19, GREY)
    for y in range(12, 20):
        put(px, 13, y, STEEL_LIT if y % 2 == 0 else STEEL)
        put(px, 18, y, STEEL_LIT if y % 2 == 0 else STEEL)
    rect(px, 14, 12, 17, 12, GREY_LIT)
    rect(px, 15, 11, 16, 11, GREY_LIT)
    return im


def gun(index):
    im = blank()
    px = im.load()
    a = index * 360.0 / BEARINGS
    tip = polar(a, 8.8)
    # a darker edge beside the barrel gives it some body on the dark face
    ox, oy = (1, 0) if abs(math.sin(math.radians(a))) < 0.7 else (0, 1)
    line(px, CENTRE + ox, CENTRE + oy, tip[0] + ox, tip[1] + oy, CREAM_EDGE)
    line(px, CENTRE, CENTRE, tip[0], tip[1], CREAM)
    rect(px, 14, 14, 17, 17, BRASS_DARK)  # the turret
    rect(px, 15, 14, 16, 17, BRASS)
    rect(px, 14, 15, 17, 16, BRASS)
    rect(px, 15, 15, 16, 16, BRASS_LIT)
    return im


# --------------------------------------------------------------------- buttons

def traverse(tile, clockwise):
    """A curved arrow round a small turret; drawn anticlockwise and mirrored."""
    im = tile.copy()
    px = im.load()
    cx, cy = 15.5, 16.0
    for y in range(SIZE):
        for x in range(SIZE):
            d = math.hypot(x - cx, y - cy)
            a = math.degrees(math.atan2(x - cx, cy - y))  # clockwise from straight up
            if 5.6 <= d <= 7.6 and -84 <= a <= 132:
                put(px, x, y, CREAM_EDGE if d > 7.0 and y > cy else CREAM)
    # the arrowhead, pointing down the left side
    for i, half in enumerate((4, 3, 2, 1, 0)):
        rect(px, 9 - half, 15 + i, 9 + half, 15 + i, CREAM)
        put(px, 9 + half, 15 + i, CREAM_EDGE)
    # the turret and its gun
    rect(px, 14, 15, 17, 18, MARK)
    rect(px, 14, 18, 17, 18, GREY)
    rect(px, 15, 11, 16, 14, MARK)
    return mirrored(im) if clockwise else im


def range_button(tile, up):
    """A crosshair with two chevrons: green up for further, red down for nearer."""
    im = tile.copy()
    px = im.load()
    cx, cy = 11, 16
    disc(px, cx, cy, 4.5, MARK, 3.4)
    for d in (2, 3, 5, 6):
        for dx, dy in ((d, 0), (-d, 0), (0, d), (0, -d)):
            put(px, cx + dx, cy + dy, CREAM)
    put(px, cx, cy, RED)
    colour, edge = (GREEN, GREEN_DIM) if up else (RED, RED_DIM)
    for top in (9, 16):
        for i in range(4):
            y = (top + i) if up else (top + 6 - i)
            for x in (21 - i, 22 + i):
                put(px, x, y, colour)
                put(px, x, y + 1, colour)
                put(px, x, y + 2, edge)
    return im


def shell(px, x, y, tip, tip_lit):
    """A round lying on its side, nose to the right: 12 wide, 4 high."""
    rect(px, x, y, x + 7, y + 3, BRASS)
    rect(px, x, y, x + 7, y, BRASS_LIT)
    rect(px, x, y + 3, x + 7, y + 3, BRASS_DARK)
    rect(px, x, y, x, y + 3, BRASS_DARK)  # the rim
    rect(px, x + 8, y, x + 10, y + 3, tip)
    rect(px, x + 8, y, x + 10, y, tip_lit)
    rect(px, x + 11, y + 1, x + 11, y + 2, tip)
    put(px, x + 11, y + 1, tip_lit)


def weapon_switch(tile):
    im = tile.copy()
    px = im.load()
    shell(px, 10, 6, STEEL_LIT, MARK)
    shell(px, 10, 22, RED, RED_HOT)
    # swap arrows between them: up on the left, down on the right
    for x, up in ((12, True), (19, False)):
        rect(px, x, 12, x + 1, 19, CREAM)
        rect(px, x + 1, 12, x + 1, 19, CREAM_EDGE)
        for i in range(3):
            y = (11 + i) if up else (20 - i)
            rect(px, x - i, y, x + 1 + i, y, CREAM)
            put(px, x + 1 + i, y, CREAM_EDGE)
    return im


def fire(tile):
    """A domed red push button in a steel collar."""
    im = tile.copy()
    px = im.load()
    disc(px, CENTRE, CENTRE, 10.6, INK)
    disc(px, CENTRE, CENTRE, 9.8, lambda x, y: STEEL_LIT if x + y < 26 else STEEL if x + y < 38 else STEEL_DARK)
    disc(px, CENTRE, CENTRE, 7.9, INK)
    disc(px, CENTRE, CENTRE, 7.1, lambda x, y: RED if x + y < 37 else RED_DIM)
    disc(px, 13.5, 13.5, 2.6, RED_HOT)
    disc(px, 13.0, 13.0, 1.0, CREAM)
    return im


# ----------------------------------------------------------------- rangefinder

def range_window(tile):
    """A dark window in a steel frame; the range is written in it."""
    im = tile.copy()
    px = im.load()
    rect(px, 3, 8, 28, 23, STEEL_DARK)
    rect(px, 3, 8, 28, 8, STEEL_LIT)
    rect(px, 3, 8, 3, 23, STEEL_LIT)
    rect(px, 4, 9, 27, 22, FACE)
    # index marks above and below, and a scale along the foot of the window
    for y, dy in ((5, 1), (26, -1)):
        rect(px, 14, y, 17, y, AMBER)
        rect(px, 15, y + dy, 16, y + dy, AMBER)
    for x in range(5, 27, 3):
        put(px, x, 22, GREY)
    return im


# ---------------------------------------------------------------------- breech

BREECH = (15.5, 14.5)
BREECH_LAMP = (24, 24)


def breech(tile):
    """The breech ring from behind with the chamber open."""
    im = tile.copy()
    px = im.load()
    cx, cy = BREECH
    disc(px, cx, cy, 9.6, INK)
    disc(px, cx, cy, 8.8, lambda x, y: STEEL_LIT if x + y < 25 else GREY if x + y < 35 else STEEL)
    disc(px, cx, cy, 5.6, STEEL_DARK)
    disc(px, cx, cy, 4.6, INK)
    for dx, dy in ((-5, -5), (4, -5), (-5, 4), (4, 4)):  # ring bolts
        rect(px, 15 + dx, 14 + dy, 16 + dx, 15 + dy, INK)
        put(px, 15 + dx, 14 + dy, MARK)
    x, y = BREECH_LAMP
    rect(px, x - 1, y - 1, x + 2, y + 2, TAN_DARK)
    rect(px, x, y, x + 1, y + 1, INK)
    return im


def breech_state(state):
    im = blank()
    px = im.load()
    cx, cy = BREECH
    x, y = BREECH_LAMP
    if state == 'loaded':
        lamp(px, x, y, GREEN, GREEN_HOT)
        disc(px, cx, cy, 4.6, lambda sx, sy: BRASS_LIT if sx + sy < 28 else BRASS if sx + sy < 33 else BRASS_DARK)
        disc(px, cx, cy, 3.4, BRASS)
        disc(px, cx, cy, 1.5, BRASS_DARK)  # the primer
        put(px, 15, 14, BRASS_LIT)
    elif state == 'empty':
        lamp(px, x, y, RED, RED_HOT)
    else:
        lamp(px, x, y, AMBER, AMBER_HOT)
        # a shell on its way in: only its rim shows yet
        disc(px, cx, cy, 4.6, lambda sx, sy: BRASS if sx + sy < 31 else BRASS_DARK, 3.6)
    return im


# ----------------------------------------------------------------- crew roster

SEATS = (  # state name, letter, lamp's top left corner
    ('driver', 'D', (8, 8)),
    ('gunner', 'G', (18, 8)),
    ('loader', 'L', (8, 19)),
    ('commander', 'C', (18, 19)),
)


def seat_lamp(px, x, y, colour, hot=None, glow=False):
    """A 4x4 lamp with its corners off."""
    for dy in range(4):
        for dx in range(4):
            if (dx in (0, 3)) and (dy in (0, 3)):
                if glow:
                    put(px, x + dx, y + dy, colour, 120)
                continue
            put(px, x + dx, y + dy, colour)
    if hot:
        put(px, x + 1, y + 1, hot)


def crew(tile):
    im = tile.copy()
    px = im.load()
    rect(px, 6, 16, 25, 16, TAN_DARK)  # a rule between the rows
    for _, char, (x, y) in SEATS:
        rect(px, x - 1, y - 1, x + 4, y + 4, TAN_DARK)
        for cx, cy in ((x - 1, y - 1), (x + 4, y - 1), (x - 1, y + 4), (x + 4, y + 4)):
            put(px, cx, cy, PLATE[0] if cy % 2 else PLATE[1])
        rect(px, x, y, x + 3, y + 3, INK)
        seat_lamp(px, x, y, STEEL_DARK)
        letter(px, char, x + 5, y, CREAM)
    return im


def crew_lamp(seat, state):
    im = blank()
    px = im.load()
    x, y = dict((name, at) for name, _, at in SEATS)[seat]
    if state == 0:
        seat_lamp(px, x, y, GREY, GREY_LIT)
    else:
        colour, hot = STATUS[0] if state == 1 else STATUS[2]
        seat_lamp(px, x, y, colour, hot, glow=True)
    return im


# --------------------------------------------------------------- crew display

def display(tile):
    """A crew display: the train cab's dark glass in a steel bezel, with the
    hull from above on it, nose up, its gun over the nose, and a row of soft
    keys under the glass."""
    im = tile.copy()
    px = im.load()
    # the bezel, lit from the top left like the dials
    rect(px, 6, 7, 25, 24, STEEL)
    rect(px, 6, 7, 25, 7, STEEL_LIT)
    rect(px, 6, 7, 6, 24, STEEL_LIT)
    rect(px, 25, 8, 25, 24, STEEL_DARK)
    rect(px, 6, 24, 25, 24, STEEL_DARK)
    # the glass
    rect(px, 8, 9, 23, 19, train.SCREEN)
    rect(px, 8, 9, 23, 9, train.SCREEN_LIT)
    # the tracks, the hull between them and its nose
    for x in (11, 19):
        for y in range(12, 19):
            put(px, x, y, train.TRACE_DIM if y % 2 else train.SCREEN_LIT)
    rect(px, 13, 12, 17, 18, train.TRACE_DIM)
    rect(px, 14, 13, 16, 17, train.SCREEN)
    rect(px, 14, 12, 16, 12, train.TRACE)
    # the turret and the gun over the nose
    rect(px, 14, 14, 16, 16, train.TRACE)
    rect(px, 15, 10, 15, 15, train.TRACE_HOT)
    # a lamp beside the hull
    rect(px, 21, 11, 22, 12, GREEN)
    put(px, 21, 11, GREEN_HOT)
    # soft keys, the first one lit
    for i, x in enumerate((8, 12, 16, 20)):
        rect(px, x, 21, x + 2, 22, train.TRACE if i == 0 else STEEL_DARK)
        if i:
            rect(px, x, 21, x + 2, 21, STEEL_LIT)
    return im


def build():
    sheet = {name: images[0] for name, _, images in read_dmi(SOURCE)}
    tile = blank_tile(sheet)
    steel = (STEEL_LIT, STEEL, STEEL_DARK)
    out = [('blank', blank())]
    out.append(('dial_fuel', dial(tile, steel, ((0, 0.15, RED),), letters=(('E', 9, 21, RED), ('F', 20, 21, CREAM)))))
    for i in range(NEEDLES):
        out.append(('needle_%d' % i, fuel_needle(i)))
    out.append(('hull', hull(tile)))
    for side in ('front', 'back', 'left', 'right'):
        for state in range(4):
            out.append(('hull_%s_%d' % (side, state), hull_side(side, state)))
    out.append(('track_left_out', track_out('left')))
    out.append(('track_right_out', track_out('right')))
    out.append(('engine', engine(tile)))
    for state in ('off', 'on', 'broken'):
        out.append(('engine_%s' % state, engine_lamp(state)))
    out.append(('bearing', bearing(tile)))
    for i in range(BEARINGS):
        out.append(('gun_%d' % i, gun(i)))
    out.append(('traverse_left', traverse(tile, False)))
    out.append(('traverse_right', traverse(tile, True)))
    out.append(('range_down', range_button(tile, False)))
    out.append(('range_up', range_button(tile, True)))
    out.append(('weapon_switch', weapon_switch(tile)))
    out.append(('fire', fire(tile)))
    out.append(('range', range_window(tile)))
    out.append(('breech', breech(tile)))
    for state in ('loaded', 'empty', 'loading'):
        out.append(('breech_%s' % state, breech_state(state)))
    out.append(('crew', crew(tile)))
    for seat, _, _ in SEATS:
        for state in range(3):
            out.append(('%s_%d' % ('crew_' + seat, state), crew_lamp(seat, state)))
    out.append(('mfd', display(tile)))
    return out


# ------------------------------------------------------------- design preview

WHITE, WARN_RED, OK_GREEN, WARN_AMBER = '#ffffff', '#ff6060', '#80ff80', '#ffc040'
GROUND = (88, 108, 68, 255)

SAMPLES = (
    ('Ready, gun over the nose', dict(
        fuel=9, sides=(0, 0, 0, 0), tracks=(), engine='on', speed='24 KM/H', gun=0, range='600', breech='loaded',
        crew=(1, 1, 1, 1), lines=(('AP 75MM  32 LEFT', WHITE),))),
    ('Fighting, turret to the right', dict(
        fuel=6, sides=(1, 0, 0, 2), tracks=(), engine='on', speed='11 KM/H', gun=3, range='850', breech='loading',
        crew=(1, 1, 1, 1), lines=(('LOADING HE', WARN_AMBER), ('RIGHT ARMOUR CRITICAL', WARN_RED)))),
    ('Track thrown, loader down', dict(
        fuel=4, sides=(2, 0, 1, 0), tracks=('left',), engine='on', speed='0 KM/H', gun=13, range='300',
        breech='empty', crew=(1, 1, 2, 1), lines=(('LEFT TRACK OUT', WARN_RED), ('NO LOADER', WARN_AMBER)))),
    ('Knocked out', dict(
        fuel=1, sides=(3, 1, 3, 2), tracks=('left', 'right'), engine='broken', speed='0 KM/H', gun=9, range='---',
        breech='empty', crew=(2, 0, 2, 1), lines=(('ENGINE DESTROYED', WARN_RED), ('LOW FUEL', WARN_AMBER)))),
)

BASES = (  # which base tile an overlay is shown on in the strip
    ('needle_', 'dial_fuel'), ('hull_', 'hull'), ('track_', 'hull'), ('engine_', 'engine'), ('gun_', 'bearing'),
    ('breech_', 'breech'), ('crew_', 'crew'),
)


def panel(by_name, s):
    """One panel in a sample arrangement of three columns; the game's HUD code
    decides the real one."""
    small = font(8)
    im = Image.new('RGBA', (3 * SIZE + 8, 6 * SIZE + 4), GROUND)
    draw = ImageDraw.Draw(im)
    ox, oy = 4, 2

    def tile(col, row, *states):
        for state in states:
            im.alpha_composite(by_name[state], (ox + col * SIZE, oy + row * SIZE))

    tile(0, 0, 'dial_fuel', 'needle_%d' % s['fuel'])
    front, back, left, right = s['sides']
    tile(1, 0, 'hull', 'hull_front_%d' % front, 'hull_back_%d' % back, 'hull_left_%d' % left,
         'hull_right_%d' % right, *('track_%s_out' % side for side in s['tracks']))
    tile(2, 0, 'engine', 'engine_%s' % s['engine'])
    outlined(draw, ox + 2 * SIZE + 16, oy + 18, s['speed'], (255, 255, 255), font(7))
    tile(0, 1, 'bearing', 'gun_%d' % s['gun'])
    tile(1, 1, 'range')
    outlined(draw, ox + SIZE + 16, oy + SIZE + 11, s['range'], (255, 255, 255), small)
    tile(2, 1, 'breech', 'breech_%s' % s['breech'])
    tile(0, 2, 'traverse_left')
    tile(1, 2, 'fire')
    tile(2, 2, 'traverse_right')
    tile(0, 3, 'range_down')
    tile(1, 3, 'weapon_switch')
    tile(2, 3, 'range_up')
    tile(1, 4, 'crew', *('crew_%s_%d' % (seat[0], state) for seat, state in zip(SEATS, s['crew'])))
    for i, (text, colour) in enumerate(s['lines']):
        outlined(draw, ox + SIZE + 16, oy + 5 * SIZE + 1 + i * 10, text, colour, small)
    return im


def preview(path, states, scale=4):
    """A design preview drawn by this script, not a game screenshot: the text is
    set in a stand-in font, the ground is a flat colour and the arrangement of
    the tiles is only an example."""
    by_name = dict(states)
    panels = [(title, panel(by_name, s)) for title, s in SAMPLES]
    pw, ph = panels[0][1].size
    per_row, pad, head, cap = 4, 14, 44, 20
    rows = (len(panels) + per_row - 1) // per_row
    # the whole sheet, labelled, under the panels
    zoom = 3
    cell = SIZE * zoom
    width = pad + per_row * (pw * scale + pad)
    strip_cols = (width - pad) // (cell + pad)
    strip_rows = (len(states) + strip_cols - 1) // strip_cols
    height = head + rows * (ph * scale + cap + pad) + 40 + strip_rows * (cell + 18) + pad
    out = Image.new('RGB', (width, height), (32, 32, 36))
    draw = ImageDraw.Draw(out)
    draw.text((pad, 6), 'Tank crew instrument panel - DESIGN PREVIEW drawn by '
              'tests/sprites/create_tank_crew_hud.py, not a game screenshot', fill=(255, 220, 120), font=font(15))
    draw.text((pad, 24), 'Sample arrangement only; the numbers and lines of text are maptext, shown here in a '
              'stand-in font on a stand-in ground.', fill=(200, 200, 200), font=font(12))
    for i, (title, im) in enumerate(panels):
        x = pad + (i % per_row) * (pw * scale + pad)
        y = head + (i // per_row) * (ph * scale + cap + pad)
        out.paste(im.resize((pw * scale, ph * scale), Image.NEAREST).convert('RGB'), (x, y))
        draw.text((x, y + ph * scale + 3), title, fill=(230, 230, 230), font=font(12))
    y0 = head + rows * (ph * scale + cap + pad) + 4
    draw.text((pad, y0), 'Every state in icons/mob/screen/tank.dmi at %dx. Overlay states (name in blue) are shown '
              'laid over their base tile; in the sheet they are transparent apart from the part they light.' % zoom,
              fill=(200, 200, 200), font=font(12))
    tiny = font(10)
    for i, (name, im) in enumerate(states):
        x = pad + (i % strip_cols) * (cell + pad)
        y = y0 + 22 + (i // strip_cols) * (cell + 18)
        back = Image.new('RGBA', (SIZE, SIZE), GROUND)
        base = next((b for prefix, b in BASES if name.startswith(prefix)), None)
        if base:
            back.alpha_composite(by_name[base])
        back.alpha_composite(im)
        out.paste(back.resize((cell, cell), Image.NEAREST).convert('RGB'), (x, y))
        draw.text((x, y + cell + 2), name, fill=(140, 190, 240) if base else (200, 200, 200), font=tiny)
    out.save(path)


def main():
    states = build()
    if '--check' in sys.argv:
        committed = [(name, images[0]) for name, _, images in read_dmi(SHEET)]
        if not same(states, committed):
            print('FAIL: icons/mob/screen/tank.dmi does not match this script')
            return 1
        print('PASS: %d states match' % len(states))
        return 0
    write_sheet(SHEET, states)
    print('wrote %s: %d states' % (SHEET.relative_to(ROOT), len(states)))
    if '--preview' in sys.argv:
        target = sys.argv[sys.argv.index('--preview') + 1]
        preview(target, states)
        print('wrote', target)
    return 0


if __name__ == '__main__':
    sys.exit(main())
