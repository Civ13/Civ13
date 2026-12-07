#!/usr/bin/env python3
"""Draw the train driver's instrument panel: icons/mob/screen/train.dmi.

The panel is a block of HUD tiles shown while somebody stands at a
locomotive's controls (code/_onclick/hud/hud_trains.dm). Every tile is built
on the blank vehicle HUD tile cut from icons/mob/screen/vehicle.dmi, so the
panel matches the driving buttons the other vehicles use.

  dial_pressure        boiler pressure gauge, brass: red below the pressure the
                       engine needs to move, green from working pressure up
  dial_speed_brass     speedometer for steam engines
  dial_speed_steel     speedometer for diesel, electric and motor engines
  dial_fuel            fuel gauge, steel: red near empty, E and F
  dial_line            line voltmeter for electric engines: red when dead
  needle_0 .. needle_20  the needle, laid over any dial; 0 is the bottom left
                       stop, 10 straight up and 20 the bottom right stop
  tubes                three gauge glasses for a steam engine: B boiler water,
                       T tank water, F fire
  glass_0 .. glass_10  boiler water level (the red line is the low mark)
  tank_0 .. tank_10    tank water level
  fire_0 .. fire_10    how full the firebox is
  inj_on               green lamp on the tubes tile: the injector feeds the boiler
  notch_0 .. notch_3   the regulator handle on its quadrant
  thr_down, thr_up     close or open the throttle one notch
  brake_off, brake_on  the engine brake
  rev_f, rev_b         the reverser: forward or backward
  whistle, horn        sound the warning
  sand, sand_on        sand the rails; lit while sand is running
  lamp_off, lamp_on    the headlamp
  bell                 ring the bell
  mfd                  open a cab display window (code/modules/mfd/): a small screen
                       showing a line of track, with soft keys under it
  blank                nothing: the holder for the lines of text under the panel

  python3 tests/sprites/create_train_cab_hud.py                  write the sheet
  python3 tests/sprites/create_train_cab_hud.py --check          verify the committed sheet
  python3 tests/sprites/create_train_cab_hud.py --preview <png>  also write a labelled design preview
"""
import math
import sys
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont, PngImagePlugin

sys.path.insert(0, str(Path(__file__).resolve().parent))
from create_water_animation import SIZE, read_dmi  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
SHEET = ROOT / 'icons/mob/screen/train.dmi'
SOURCE = ROOT / 'icons/mob/screen/vehicle.dmi'
COLS = 8
NEEDLES = 21  # positions over the sweep
SWEEP = 120.0  # degrees either side of straight up
LEVELS = 11  # tube fill states, 0 to 10
CENTRE = 15.5
FACE_R = 11.6

TAN, TAN_DARK = (153, 135, 118), (109, 89, 72)
CREAM, CREAM_EDGE = (240, 232, 196), (150, 142, 104)
INK = (24, 18, 12)
FACE = (20, 24, 22)
MARK = (176, 180, 176)
BRASS_LIT, BRASS, BRASS_DARK = (232, 196, 104), (176, 136, 56), (92, 66, 24)
STEEL_LIT, STEEL, STEEL_DARK = (132, 138, 144), (58, 62, 66), (34, 34, 36)
RED, RED_HOT, RED_DIM = (196, 52, 44), (255, 150, 130), (96, 34, 30)
GREEN, GREEN_HOT, GREEN_DIM = (96, 200, 92), (214, 255, 200), (30, 58, 34)
AMBER, AMBER_HOT, AMBER_DIM = (240, 176, 48), (255, 236, 170), (64, 50, 22)
WATER, WATER_LIT = (88, 156, 208), (176, 216, 240)
TANK, TANK_LIT = (52, 104, 168), (120, 168, 216)
FIRE, FIRE_LIT = (232, 120, 40), (255, 212, 96)
GLASS = (30, 36, 38)

# 3x5 letters for the labels cut into the tiles.
FONT = {
    'B': ('##.', '#.#', '##.', '#.#', '##.'),
    'T': ('###', '.#.', '.#.', '.#.', '.#.'),
    'F': ('###', '#..', '##.', '#..', '#..'),
    'E': ('###', '#..', '##.', '#..', '###'),
    'V': ('#.#', '#.#', '#.#', '#.#', '.#.'),
}


def blank():
    return Image.new('RGBA', (SIZE, SIZE))


def blank_tile(sheet):
    """The vehicle HUD tile with its number rubbed out."""
    im = sheet['speed_1'].copy()
    px = im.load()
    for y in range(6, 27):
        for x in range(6, 26):
            px[x, y] = px[7, y]
    return im


def put(px, x, y, colour, alpha=255):
    if 0 <= x < SIZE and 0 <= y < SIZE:
        px[x, y] = tuple(colour) + (alpha,)


def rect(px, x0, y0, x1, y1, colour):
    for y in range(y0, y1 + 1):
        for x in range(x0, x1 + 1):
            put(px, x, y, colour)


def letter(px, char, x, y, colour):
    for dy, row in enumerate(FONT[char]):
        for dx, c in enumerate(row):
            if c == '#':
                put(px, x + dx, y + dy, colour)


def line(px, x0, y0, x1, y1, colour):
    steps = int(max(abs(x1 - x0), abs(y1 - y0)) * 2) + 1
    for i in range(steps + 1):
        t = i / steps
        put(px, int(round(x0 + (x1 - x0) * t)), int(round(y0 + (y1 - y0) * t)), colour)


def polar(angle, radius):
    """A point on the dial: angle in degrees clockwise from straight up."""
    a = math.radians(angle)
    return CENTRE + math.sin(a) * radius, CENTRE - math.cos(a) * radius


def share_angle(share):
    return -SWEEP + 2 * SWEEP * share


def dial(tile, metal, zones=(), ticks=5, letters=()):
    """A round gauge set into the tile. zones: (from share, to share, colour)."""
    lit, mid, dark = metal
    im = tile.copy()
    px = im.load()
    for y in range(SIZE):
        for x in range(SIZE):
            d = math.hypot(x - CENTRE, y - CENTRE)
            if d <= FACE_R:
                px[x, y] = FACE + (255,)
            elif d <= FACE_R + 1.0:
                # the bezel, lit from the top left
                px[x, y] = (lit if x + y < 28 else mid if x + y < 36 else dark) + (255,)
            elif d <= FACE_R + 1.8:
                px[x, y] = dark + (255,)
    # coloured bands just inside the bezel
    for lo, hi, colour in zones:
        a = share_angle(lo)
        while a <= share_angle(hi) + 0.01:
            for r in (10.9, 10.2):
                x, y = polar(a, r)
                put(px, int(round(x)), int(round(y)), colour)
            a += 1.5
    for i in range(ticks):
        a = share_angle(i / (ticks - 1))
        for r in (9.0, 8.1):
            x, y = polar(a, r)
            put(px, int(round(x)), int(round(y)), MARK)
    for char, x, y, colour in letters:
        letter(px, char, x, y, colour)
    return im


def needle(index):
    im = blank()
    px = im.load()
    a = share_angle(index / (NEEDLES - 1))
    tip = polar(a, 8.6)
    tail = polar(a + 180, 2.0)
    # a darker edge beside the needle gives it some body on the dark face
    ox, oy = (1, 0) if abs(math.sin(math.radians(a))) < 0.7 else (0, 1)
    line(px, tail[0] + ox, tail[1] + oy, tip[0] + ox, tip[1] + oy, CREAM_EDGE)
    line(px, tail[0], tail[1], tip[0], tip[1], CREAM)
    for x in (15, 16):
        for y in (15, 16):
            put(px, x, y, RED)
    put(px, 15, 15, RED_HOT)
    return im


TUBE_X = {'glass': 7, 'tank': 14, 'fire': 21}  # left edge of each 4px bore
TUBE_TOP, TUBE_BOTTOM = 5, 20  # bore rows, 16 high
TUBE_COLOURS = {'glass': (WATER, WATER_LIT), 'tank': (TANK, TANK_LIT), 'fire': (FIRE, FIRE_LIT)}


def tubes(tile):
    im = tile.copy()
    px = im.load()
    for name, x in TUBE_X.items():
        rect(px, x - 1, TUBE_TOP - 2, x + 4, TUBE_BOTTOM + 2, BRASS_DARK)
        rect(px, x - 1, TUBE_TOP - 2, x + 4, TUBE_TOP - 2, BRASS_LIT)
        rect(px, x - 1, TUBE_BOTTOM + 2, x + 4, TUBE_BOTTOM + 2, BRASS)
        rect(px, x, TUBE_TOP - 1, x + 3, TUBE_BOTTOM + 1, BRASS)
        rect(px, x, TUBE_TOP, x + 3, TUBE_BOTTOM, GLASS)
    # the low water mark on the boiler glass: a quarter full
    low = TUBE_BOTTOM - 4
    put(px, TUBE_X['glass'] - 2, low, RED)
    put(px, TUBE_X['glass'] + 5, low, RED)
    for char, name in (('B', 'glass'), ('T', 'tank'), ('F', 'fire')):
        letter(px, char, TUBE_X[name], 24, CREAM)
    # the injector lamp, unlit
    rect(px, 26, 24, 27, 25, GREEN_DIM)
    return im


def tube_level(name, level):
    im = blank()
    px = im.load()
    colour, lit = TUBE_COLOURS[name]
    x = TUBE_X[name]
    rows = round(16 * level / (LEVELS - 1))
    for i in range(rows):
        y = TUBE_BOTTOM - i
        rect(px, x, y, x + 3, y, colour)
        put(px, x, y, lit)
    if rows:
        rect(px, x, TUBE_BOTTOM - rows + 1, x + 3, TUBE_BOTTOM - rows + 1, lit)
    if name == 'glass' and level <= 2:
        # an empty or nearly empty boiler glass shows red at its foot
        rect(px, x, TUBE_BOTTOM + 1, x + 3, TUBE_BOTTOM + 1, RED)
    return im


def lamp(px, x, y, colour, hot):
    for gx, gy in ((x - 1, y), (x - 1, y + 1), (x + 2, y), (x + 2, y + 1),
                   (x, y - 1), (x + 1, y - 1), (x, y + 2), (x + 1, y + 2)):
        put(px, gx, gy, colour, 120)
    rect(px, x, y, x + 1, y + 1, colour)
    put(px, x, y, hot)


def injector_lamp():
    im = blank()
    lamp(im.load(), 26, 24, GREEN, GREEN_HOT)
    return im


def notch(tile, n):
    """The regulator: a handle swinging over a quadrant with four stops."""
    im = tile.copy()
    px = im.load()
    pivot = (15.5, 24.5)
    angles = (-48, -16, 16, 48)
    a = -60.0
    while a <= 60.0:
        r = math.radians(a)
        put(px, int(round(pivot[0] + math.sin(r) * 15)), int(round(pivot[1] - math.cos(r) * 15)), TAN_DARK)
        a += 2
    for i, angle in enumerate(angles):
        r = math.radians(angle)
        x = int(round(pivot[0] + math.sin(r) * 17))
        y = int(round(pivot[1] - math.cos(r) * 17))
        colour = (AMBER if i else GREEN) if i <= n else TAN_DARK
        rect(px, x, y, x + 1, y + 1, colour)
    r = math.radians(angles[n])
    tip = (pivot[0] + math.sin(r) * 13, pivot[1] - math.cos(r) * 13)
    line(px, pivot[0] + 1, pivot[1], tip[0] + 1, tip[1], CREAM_EDGE)
    line(px, pivot[0], pivot[1], tip[0], tip[1], CREAM)
    grip = (int(round(tip[0])), int(round(tip[1])))
    rect(px, grip[0] - 1, grip[1] - 1, grip[0] + 1, grip[1] + 1, RED)
    put(px, grip[0] - 1, grip[1] - 1, RED_HOT)
    rect(px, 14, 23, 17, 26, BRASS)
    rect(px, 15, 24, 16, 25, BRASS_LIT)
    return im


def sign(tile, plus):
    im = tile.copy()
    px = im.load()
    rect(px, 9, 14, 22, 17, CREAM)
    rect(px, 9, 17, 22, 17, CREAM_EDGE)
    if plus:
        rect(px, 14, 9, 17, 22, CREAM)
        rect(px, 14, 22, 17, 22, CREAM_EDGE)
        rect(px, 9, 14, 22, 16, CREAM)
    return im


def brake(tile, on):
    """A wheel on its rail with a brake block: off stands clear, on is hard against it."""
    im = tile.copy()
    px = im.load()
    cx, cy = 13.5, 15.5
    for y in range(SIZE):
        for x in range(SIZE):
            d = math.hypot(x - cx, y - cy)
            if 5.6 <= d <= 7.4:
                put(px, x, y, MARK if x + y < 28 else STEEL_LIT)
            elif d <= 1.6:
                put(px, x, y, MARK)
    for a in range(0, 360, 60):
        r = math.radians(a)
        line(px, cx, cy, cx + math.sin(r) * 6, cy - math.cos(r) * 6, STEEL_LIT)
    rect(px, 6, 24, 25, 24, TAN)
    gap = 0 if on else 2
    colour, lit = (RED, RED_HOT) if on else (TAN, CREAM)
    for dy in range(-4, 5):
        x = 21 + gap + (1 if abs(dy) > 2 else 0)
        rect(px, x, 15 + dy, x + 2, 15 + dy, colour)
        put(px, x, 15 + dy, lit)
    if on:
        lamp(px, 24, 6, RED, RED_HOT)
    else:
        rect(px, 24, 6, 25, 7, RED_DIM)
    return im


def reverser(tile, forward):
    im = tile.copy()
    px = im.load()
    colour, edge = (GREEN, GREEN_DIM) if forward else (AMBER, AMBER_DIM)
    for i in range(7):
        y = (8 + i) if forward else (23 - i)
        rect(px, 15 - i, y, 16 + i, y, colour)
    y0, y1 = (15, 23) if forward else (8, 16)
    rect(px, 14, y0, 17, y1, colour)
    rect(px, 17, y0, 17, y1, edge)
    return im


def whistle(tile):
    """A brass steam whistle with its plume."""
    im = tile.copy()
    px = im.load()
    rect(px, 13, 12, 18, 19, BRASS)
    rect(px, 13, 12, 14, 19, BRASS_LIT)
    rect(px, 18, 12, 18, 19, BRASS_DARK)
    rect(px, 12, 11, 19, 11, BRASS_LIT)
    rect(px, 13, 15, 18, 15, INK)
    rect(px, 14, 20, 17, 21, BRASS_DARK)
    rect(px, 15, 22, 16, 25, BRASS)
    rect(px, 12, 25, 19, 25, BRASS_DARK)
    for x, y in ((15, 8), (16, 8), (14, 7), (17, 6), (13, 6), (18, 8), (20, 9), (11, 9), (10, 7), (21, 7), (15, 5), (16, 6)):
        put(px, x, y, CREAM)
    return im


def horn(tile):
    """An air horn: a trumpet with its sound."""
    im = tile.copy()
    px = im.load()
    for i in range(9):
        half = 1 + i // 2
        x = 8 + i
        rect(px, x, 16 - half, x, 16 + half, STEEL_LIT if i < 8 else MARK)
    rect(px, 6, 15, 8, 17, STEEL_LIT)
    rect(px, 17, 10, 18, 22, MARK)
    for x, y0, y1 in ((21, 13, 19), (23, 11, 21), (25, 9, 23)):
        rect(px, x, y0, x, y1, CREAM)
        put(px, x - 1, y0 - 1, CREAM)
        put(px, x - 1, y1 + 1, CREAM)
    return im


def sand(tile, running):
    """The sand pipe ahead of a wheel, with sand under it."""
    im = tile.copy()
    px = im.load()
    cx, cy = 19.5, 16.5
    for y in range(SIZE):
        for x in range(SIZE):
            d = math.hypot(x - cx, y - cy)
            if 5.0 <= d <= 6.6:
                put(px, x, y, MARK if x + y < 34 else STEEL_LIT)
    rect(px, 6, 24, 25, 24, TAN)
    line(px, 8, 8, 11, 19, TAN)
    line(px, 9, 8, 12, 19, TAN_DARK)
    grain, hot = (AMBER, AMBER_HOT) if running else (TAN, CREAM)
    for x, y in ((12, 21), (13, 23), (11, 23), (14, 22), (15, 23), (10, 22)):
        put(px, x, y, grain)
    put(px, 13, 23, hot)
    if running:
        lamp(px, 7, 6, AMBER, AMBER_HOT)
    return im


def headlamp(tile, lit):
    im = tile.copy()
    px = im.load()
    cx, cy = 12.5, 15.5
    for y in range(SIZE):
        for x in range(SIZE):
            d = math.hypot(x - cx, y - cy)
            if d <= 4.2:
                put(px, x, y, (AMBER_HOT if d < 2.4 else AMBER) if lit else (STEEL if d < 2.4 else STEEL_DARK))
            elif d <= 5.6:
                put(px, x, y, BRASS_LIT if x + y < 26 else BRASS_DARK)
    rect(px, 11, 22, 14, 23, BRASS_DARK)
    colour = AMBER if lit else TAN_DARK
    for dy in (-5, 0, 5):
        line(px, 20, 15 + dy * 0.6, 25, 15 + dy * 1.3, colour)
        line(px, 20, 16 + dy * 0.6, 25, 16 + dy * 1.3, colour)
    return im


def bell(tile):
    im = tile.copy()
    px = im.load()
    for i, half in enumerate((1, 2, 3, 3, 4, 4, 4, 5, 5, 6, 7)):
        y = 9 + i
        rect(px, 15 - half, y, 16 + half, y, BRASS)
        put(px, 15 - half, y, BRASS_LIT)
        put(px, 15 - half + 1, y, BRASS_LIT)
        put(px, 16 + half, y, BRASS_DARK)
    rect(px, 8, 20, 23, 20, BRASS_DARK)
    rect(px, 15, 7, 16, 8, BRASS_LIT)
    rect(px, 15, 21, 16, 23, CREAM)
    for x, y in ((6, 12), (5, 15), (6, 18), (25, 12), (26, 15), (25, 18)):
        put(px, x, y, CREAM)
    return im


SCREEN, SCREEN_LIT = (6, 20, 26), (14, 40, 50)
TRACE, TRACE_HOT, TRACE_DIM = (120, 220, 232), (230, 253, 255), (42, 110, 124)


def display(tile):
    """A cab display: a dark glass in a steel bezel, a line of track with a
    signal on it, and a row of soft keys under the glass."""
    im = tile.copy()
    px = im.load()
    # the bezel, lit from the top left like the dials
    rect(px, 6, 7, 25, 24, STEEL)
    rect(px, 6, 7, 25, 7, STEEL_LIT)
    rect(px, 6, 7, 6, 24, STEEL_LIT)
    rect(px, 25, 8, 25, 24, STEEL_DARK)
    rect(px, 6, 24, 25, 24, STEEL_DARK)
    # the glass
    rect(px, 8, 9, 23, 19, SCREEN)
    rect(px, 8, 9, 23, 9, SCREEN_LIT)
    # the line ahead: up from the foot, a bend to the left, on up
    line(px, 17, 18, 17, 15, TRACE)
    line(px, 17, 15, 14, 12, TRACE)
    line(px, 14, 12, 14, 10, TRACE)
    put(px, 17, 18, TRACE_HOT)
    # the leg not taken, and a signal beside the line
    put(px, 17, 13, TRACE_DIM)
    put(px, 17, 11, TRACE_DIM)
    rect(px, 20, 11, 21, 12, GREEN)
    put(px, 20, 11, GREEN_HOT)
    # a reading down the left edge
    for y in (11, 13, 15, 17):
        put(px, 10, y, TRACE_DIM)
    put(px, 11, 17, TRACE_DIM)
    # soft keys, the first one lit
    for i, x in enumerate((8, 12, 16, 20)):
        rect(px, x, 21, x + 2, 22, TRACE if i == 0 else STEEL_DARK)
        if i:
            rect(px, x, 21, x + 2, 21, STEEL_LIT)
    return im


def build():
    sheet = {name: images[0] for name, _, images in read_dmi(SOURCE)}
    tile = blank_tile(sheet)
    brass = (BRASS_LIT, BRASS, BRASS_DARK)
    steel = (STEEL_LIT, STEEL, STEEL_DARK)
    out = [('blank', blank())]
    # Pressure: no power below 15%, full power from 60% (BOILER_MIN_PRESSURE and
    # BOILER_WORKING_PRESSURE in code/modules/1713/trains.dm).
    out.append(('dial_pressure', dial(tile, brass, ((0, 0.15, RED), (0.6, 1, GREEN)))))
    out.append(('dial_speed_brass', dial(tile, brass, ticks=7)))
    out.append(('dial_speed_steel', dial(tile, steel, ticks=7)))
    out.append(('dial_fuel', dial(tile, steel, ((0, 0.15, RED),), letters=(('E', 9, 21, RED), ('F', 20, 21, CREAM)))))
    out.append(('dial_line', dial(tile, steel, ((0, 0.15, RED), (0.7, 1, GREEN)), letters=(('V', 14, 21, CREAM),))))
    for i in range(NEEDLES):
        out.append(('needle_%d' % i, needle(i)))
    out.append(('tubes', tubes(tile)))
    for name in ('glass', 'tank', 'fire'):
        for level in range(LEVELS):
            out.append(('%s_%d' % (name, level), tube_level(name, level)))
    out.append(('inj_on', injector_lamp()))
    for n in range(4):
        out.append(('notch_%d' % n, notch(tile, n)))
    out.append(('thr_down', sign(tile, False)))
    out.append(('thr_up', sign(tile, True)))
    out.append(('brake_off', brake(tile, False)))
    out.append(('brake_on', brake(tile, True)))
    out.append(('rev_f', reverser(tile, True)))
    out.append(('rev_b', reverser(tile, False)))
    out.append(('whistle', whistle(tile)))
    out.append(('horn', horn(tile)))
    out.append(('sand', sand(tile, False)))
    out.append(('sand_on', sand(tile, True)))
    out.append(('lamp_off', headlamp(tile, False)))
    out.append(('lamp_on', headlamp(tile, True)))
    out.append(('bell', bell(tile)))
    out.append(('mfd', display(tile)))
    return out


def write_sheet(path, states):
    sheet = Image.new('RGBA', (COLS * SIZE, ((len(states) + COLS - 1) // COLS) * SIZE))
    for i, (_, im) in enumerate(states):
        sheet.paste(im, ((i % COLS) * SIZE, (i // COLS) * SIZE))
    text = '# BEGIN DMI\nversion = 4.0\n\twidth = %d\n\theight = %d\n' % (SIZE, SIZE)
    for name, _ in states:
        text += 'state = "%s"\n\tdirs = 1\n\tframes = 1\n' % name
    text += '# END DMI\n'
    meta = PngImagePlugin.PngInfo()
    meta.add_text('Description', text, zip=True)
    sheet.save(path, format='PNG', pnginfo=meta, optimize=True)


# ------------------------------------------------------------- design preview

WHITE, GREY, WARN_RED, OK_GREEN, WARN_AMBER = '#ffffff', '#b0b0b0', '#ff6060', '#80ff80', '#ffc040'

SAMPLES = (
    ('Steam, standing in steam', dict(
        kind='steam', gauge=20, speed=0, kmh=0, tubes=(8, 9, 7), inj=True, notch=0, brake=True, rev=True, lamp=False,
        sand=False, lines=(('BRAKE ON', WHITE),))),
    ('Steam, running on notch 2', dict(
        kind='steam', gauge=17, speed=11, kmh=96, tubes=(6, 6, 5), inj=True, notch=2, brake=False, rev=True, lamp=True,
        sand=False, lines=(('SIGNAL CLEAR 8', OK_GREEN), ('SWITCH 14 STRAIGHT', WHITE)))),
    ('Steam, low water, signal at danger', dict(
        kind='steam', gauge=12, speed=6, kmh=52, tubes=(2, 1, 3), inj=False, notch=1, brake=False, rev=True, lamp=True,
        sand=True, lines=(('LOW WATER', WARN_RED), ('INJECTOR OFF', WARN_AMBER), ('SIGNAL DANGER 6', WARN_RED),
                          ('SWITCH 3 LEFT', WARN_AMBER)))),
    ('Steam, backing with the border ahead', dict(
        kind='steam', gauge=19, speed=4, kmh=36, tubes=(7, 5, 6), inj=True, notch=1, brake=False, rev=False,
        lamp=False, sand=False, lines=(('HANDBRAKES ON', WARN_AMBER), ('TRACK ENDS 9', WARN_RED)))),
    ('Diesel, border ahead and ready', dict(
        kind='diesel', gauge=14, speed=15, kmh=132, notch=3, brake=False, rev=True, lamp=True, sand=False,
        lines=(('EUROPE 22 READY', OK_GREEN),))),
    ('Diesel, far side still waking', dict(
        kind='diesel', gauge=3, speed=8, kmh=70, notch=2, brake=False, rev=True, lamp=False, sand=False,
        lines=(('LOW FUEL', WARN_AMBER), ('EUROPE 30 WAKE 40S', WARN_AMBER)))),
    ('Electric, off the wire', dict(
        kind='electric', gauge=0, speed=5, kmh=44, notch=2, brake=False, rev=True, lamp=True, sand=False,
        lines=(('NO LINE POWER', WARN_RED), ('STATION HARBOUR 7', WHITE)))),
    ("Fireman's side: gauges only", dict(
        kind='steam', gauge=9, speed=0, kmh=0, tubes=(5, 8, 2), inj=True, crew=True,
        lines=(('RAISING STEAM', WARN_AMBER),))),
)


def font(size):
    for path in ('/usr/share/fonts/truetype/liberation/LiberationSans-Regular.ttf',
                 '/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf'):
        if Path(path).exists():
            return ImageFont.truetype(path, size)
    return ImageFont.load_default()


def outlined(draw, cx, y, text, colour, fnt):
    x = cx - draw.textlength(text, font=fnt) / 2
    for dx in (-1, 0, 1):
        for dy in (-1, 0, 1):
            if dx or dy:
                draw.text((x + dx, y + dy), text, fill=(0, 0, 0), font=fnt)
    draw.text((x, y), text, fill=colour, font=fnt)


def panel(by_name, s):
    """One panel as the HUD lays it out: the display button at column 12 and the
    panel at columns 13-15, rows 15 (top) down."""
    small = font(8)
    im = Image.new('RGBA', (4 * SIZE + 8, 6 * SIZE + 4), (88, 108, 68, 255))
    draw = ImageDraw.Draw(im)
    ox, oy = 4 + SIZE, 2

    def tile(col, row, *states):
        for state in states:
            im.alpha_composite(by_name[state], (ox + col * SIZE, oy + row * SIZE))

    steam = s['kind'] == 'steam'
    first = {'steam': 'dial_pressure', 'diesel': 'dial_fuel', 'electric': 'dial_line'}[s['kind']]
    tile(-1, 0, 'mfd')
    tile(0, 0, first, 'needle_%d' % s['gauge'])
    tile(1, 0, 'dial_speed_brass' if steam else 'dial_speed_steel', 'needle_%d' % s['speed'])
    outlined(draw, ox + SIZE + 16, oy + 21, str(s['kmh']), (255, 255, 255), small)
    if steam:
        g, t, f = s['tubes']
        tile(2, 0, 'tubes', 'glass_%d' % g, 'tank_%d' % t, 'fire_%d' % f, *(['inj_on'] if s['inj'] else []))
    rows = 1
    if not s.get('crew'):
        tile(0, 1, 'thr_down')
        tile(1, 1, 'notch_%d' % s['notch'])
        tile(2, 1, 'thr_up')
        tile(0, 2, 'brake_on' if s['brake'] else 'brake_off')
        tile(1, 2, 'rev_f' if s['rev'] else 'rev_b')
        tile(2, 2, 'whistle' if steam else 'horn')
        tile(0, 3, 'sand_on' if s['sand'] else 'sand')
        tile(1, 3, 'lamp_on' if s['lamp'] else 'lamp_off')
        tile(2, 3, 'bell')
        rows = 4
    for i, (text, colour) in enumerate(s['lines']):
        outlined(draw, ox + SIZE + 16, oy + rows * SIZE + 1 + i * 10, text, colour, small)
    return im


def preview(path, states, scale=4):
    """A design preview drawn by this script, not a game screenshot: the text is
    set in a stand-in font and the ground is a flat colour."""
    by_name = dict(states)
    panels = [(title, panel(by_name, s)) for title, s in SAMPLES]
    pw, ph = panels[0][1].size
    per_row, pad, head, cap = 4, 14, 44, 20
    rows = (len(panels) + per_row - 1) // per_row
    # the whole sheet, labelled, under the panels
    strip_cols = 14
    strip_rows = (len(states) + strip_cols - 1) // strip_cols
    cell = SIZE * 2 + 6
    width = pad + per_row * (pw * scale + pad)
    height = head + rows * (ph * scale + cap + pad) + 24 + strip_rows * (cell + 14) + pad
    out = Image.new('RGB', (width, height), (32, 32, 36))
    draw = ImageDraw.Draw(out)
    big = font(15)
    draw.text((pad, 6), "Train driver's instrument panel - DESIGN PREVIEW drawn by "
              'tests/sprites/create_train_cab_hud.py, not a game screenshot', fill=(255, 220, 120), font=big)
    draw.text((pad, 24), 'HUD columns 13-15, rows 15 (top) to 12, with the lines of text under them; the display button at 12,15. '
              'Stand-in font and ground.', fill=(200, 200, 200), font=font(12))
    for i, (title, im) in enumerate(panels):
        x = pad + (i % per_row) * (pw * scale + pad)
        y = head + (i // per_row) * (ph * scale + cap + pad)
        out.paste(im.resize((pw * scale, ph * scale), Image.NEAREST).convert('RGB'), (x, y))
        draw.text((x, y + ph * scale + 3), title, fill=(230, 230, 230), font=font(12))
    y0 = head + rows * (ph * scale + cap + pad) + 4
    draw.text((pad, y0), 'Every state in icons/mob/screen/train.dmi at 2x', fill=(200, 200, 200), font=font(12))
    tiny = font(9)
    for i, (name, im) in enumerate(states):
        x = pad + (i % strip_cols) * (cell + (width - 2 * pad - strip_cols * cell) // (strip_cols - 1))
        y = y0 + 20 + (i // strip_cols) * (cell + 14)
        back = Image.new('RGBA', (SIZE, SIZE), (88, 108, 68, 255))
        back.alpha_composite(im)
        out.paste(back.resize((SIZE * 2, SIZE * 2), Image.NEAREST).convert('RGB'), (x, y))
        draw.text((x, y + SIZE * 2 + 1), name, fill=(170, 170, 170), font=tiny)
    out.save(path)


def same(a, b):
    return [n for n, _ in a] == [n for n, _ in b] and all(x[1].tobytes() == y[1].tobytes() for x, y in zip(a, b))


def main():
    states = build()
    if '--check' in sys.argv:
        committed = [(name, images[0]) for name, _, images in read_dmi(SHEET)]
        if not same(states, committed):
            print('FAIL: icons/mob/screen/train.dmi does not match this script')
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
