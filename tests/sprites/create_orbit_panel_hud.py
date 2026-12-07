#!/usr/bin/env python3
"""Draw the orbit instrument panel: icons/mob/screen/orbit_panel.dmi.

The panel is a block of HUD tiles shown to whoever stands at a spacecraft's
orbital helm or rides a module pod (code/_onclick/hud/hud_orbit.dm). Every
tile is built on the blank vehicle HUD tile, with the palette, lamps and
buttons of the train driver's and the tank crew's panels
(create_train_cab_hud.py, create_tank_crew_hud.py); the propellant dial, the
turn buttons and the range window are the tank sheet's own states, used
as they are. "Overlay" states are transparent except for the part they light.

  blank                nothing: the holder for the lines of text
  thrust_n .. thrust_w buttons: fire the thrusters that way (a cream arrow
                       with a jet behind it); thrust_n is also "push ahead"
  brake                button: the amber stop button
  scope                button: open the docking view (a small green scope with
                       an amber dock box)
  compass              heading dial: a dark face, N at the top, a mark each
                       45 degrees
  head_0 .. head_15    overlay: the craft's nose, a green pointer from the
                       centre, clockwise in 22.5 degree steps from north
  drift_0 .. drift_15  overlay: the way she drifts, an amber wedge on the rim
  dock                 a docking collar seen end on with an empty lamp socket
  dock_0 .. dock_2     overlay: the lamp: 0 not lined up (red), 1 part way
                       (amber), 2 ready to dock (green)
  thrusters            a thruster quad with an empty lamp socket
  thrusters_0 .. 2     overlay: the lamp: 0 sound (green), 1 worn (amber),
                       2 failing (red)

  python3 tests/sprites/create_orbit_panel_hud.py                  write the sheet
  python3 tests/sprites/create_orbit_panel_hud.py --check          verify the committed sheet
  python3 tests/sprites/create_orbit_panel_hud.py --preview <png>  also write a labelled design preview
"""
import math
import sys
from pathlib import Path
from PIL import Image, ImageDraw

sys.path.insert(0, str(Path(__file__).resolve().parent))
from create_water_animation import SIZE, read_dmi  # noqa: E402
from create_train_cab_hud import (  # noqa: E402
    AMBER, AMBER_DIM, AMBER_HOT, CENTRE, CREAM, CREAM_EDGE, FACE, GREEN, GREEN_DIM, GREEN_HOT, INK, MARK,
    RED, RED_HOT, STEEL, STEEL_DARK, STEEL_LIT, blank, blank_tile, font, lamp, put, rect, same, write_sheet)
from create_tank_crew_hud import disc  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
SHEET = ROOT / 'icons/mob/screen/orbit_panel.dmi'
SOURCE = ROOT / 'icons/mob/screen/vehicle.dmi'
TANK = ROOT / 'icons/mob/screen/tank.dmi'
POINTS = 16
JET, JET_HOT = (120, 196, 240), (220, 244, 255)
LAMP = (24, 6)
STATUS = ((GREEN, GREEN_HOT), (AMBER, AMBER_HOT), (RED, RED_HOT))


def layer():
    return Image.new('RGBA', (SIZE, SIZE), (0, 0, 0, 0))


def over(tile, top):
    im = tile.copy()
    im.alpha_composite(top)
    return im


def turned(im, quarter_turns):
    """Turn a layer clockwise by quarter turns, keeping it on the pixel grid."""
    for _ in range(quarter_turns % 4):
        im = im.transpose(Image.Transpose.ROTATE_270)
    return im


def thrust_arrow():
    """A cream arrow pointing up with a blue jet below it: the way she goes."""
    im = layer()
    px = im.load()
    # the head
    for i in range(7):
        rect(px, 15 - i, 6 + i, 16 + i, 6 + i, CREAM)
        put(px, 16 + i, 6 + i, CREAM_EDGE)
    # the shaft
    rect(px, 13, 13, 18, 19, CREAM)
    rect(px, 18, 13, 18, 19, CREAM_EDGE)
    rect(px, 13, 19, 18, 19, CREAM_EDGE)
    # the jet
    for i, half in enumerate((2, 2, 1, 1, 0)):
        rect(px, 15 - half, 21 + i, 16 + half, 21 + i, JET)
    rect(px, 15, 21, 16, 22, JET_HOT)
    return im


def brake(tile):
    """A domed amber push button in a steel collar, a stop bar across it."""
    im = tile.copy()
    px = im.load()
    disc(px, CENTRE, CENTRE, 10.6, INK)
    disc(px, CENTRE, CENTRE, 9.8, lambda x, y: STEEL_LIT if x + y < 26 else STEEL if x + y < 38 else STEEL_DARK)
    disc(px, CENTRE, CENTRE, 7.9, INK)
    disc(px, CENTRE, CENTRE, 7.1, lambda x, y: AMBER if x + y < 37 else AMBER_DIM)
    rect(px, 11, 14, 20, 17, INK)
    rect(px, 12, 15, 19, 16, CREAM)
    disc(px, 12.0, 11.0, 1.0, AMBER_HOT)
    return im


def scope(tile):
    """A round green scope in a steel bezel with an amber dock box off centre."""
    im = tile.copy()
    px = im.load()
    disc(px, CENTRE, CENTRE, 12.6, INK)
    disc(px, CENTRE, CENTRE, 11.8, lambda x, y: STEEL_LIT if x + y < 26 else STEEL if x + y < 38 else STEEL_DARK)
    disc(px, CENTRE, CENTRE, 10.0, FACE)
    disc(px, CENTRE, CENTRE, 8.6, GREEN_DIM, 7.8)
    disc(px, CENTRE, CENTRE, 4.6, GREEN_DIM, 3.8)
    rect(px, 7, 15, 24, 15, GREEN_DIM)
    rect(px, 15, 7, 15, 24, GREEN_DIM)
    # her own mark in the middle and the dock box she steers for
    rect(px, 15, 15, 16, 16, GREEN_HOT)
    for x0, y0, x1, y1 in ((19, 9, 23, 9), (19, 13, 23, 13), (19, 9, 19, 13), (23, 9, 23, 13)):
        rect(px, x0, y0, x1, y1, AMBER)
    put(px, 17, 14, GREEN)
    put(px, 18, 13, GREEN)
    return im


def compass(tile):
    """A dark dial in a steel bezel: N at the top and a mark each 45 degrees."""
    im = tile.copy()
    px = im.load()
    disc(px, CENTRE, CENTRE, 13.6, INK)
    disc(px, CENTRE, CENTRE, 12.8, lambda x, y: STEEL_LIT if x + y < 26 else STEEL if x + y < 38 else STEEL_DARK)
    disc(px, CENTRE, CENTRE, 11.0, FACE)
    for i in range(8):
        a = math.radians(i * 45)
        for r in ((9.4, 10.4) if i % 2 == 0 else (10.0, 10.4)):
            put(px, int(round(CENTRE + math.sin(a) * r)), int(round(CENTRE - math.cos(a) * r)), AMBER if i == 0 else MARK)
    for dy, row in enumerate(('#..#', '##.#', '#.##', '#..#', '#..#')):  # a 4x5 N
        for dx, bit in enumerate(row):
            if bit == '#':
                put(px, 14 + dx, 7 + dy, AMBER)
    return im


def pointer(index, colour, hot, r0, r1, width):
    """A wedge along a direction, index sixteenths of a turn clockwise from north."""
    big = Image.new('RGBA', (SIZE * 4, SIZE * 4), (0, 0, 0, 0))
    draw = ImageDraw.Draw(big)
    a = math.radians(index * 360.0 / POINTS)
    c = (CENTRE + 0.5) * 4
    ux, uy = math.sin(a), -math.cos(a)
    vx, vy = -uy, ux
    tip = (c + ux * r1 * 4, c + uy * r1 * 4)
    left = (c + ux * r0 * 4 + vx * width * 4, c + uy * r0 * 4 + vy * width * 4)
    right = (c + ux * r0 * 4 - vx * width * 4, c + uy * r0 * 4 - vy * width * 4)
    draw.polygon([tip, left, right], fill=colour + (255,))
    small = big.resize((SIZE, SIZE), Image.Resampling.BOX)
    im = layer()
    px, sp = im.load(), small.load()
    for y in range(SIZE):
        for x in range(SIZE):
            if sp[x, y][3] >= 110:
                px[x, y] = colour + (255,)
    tx, ty = int(round(CENTRE + ux * (r1 - 1.2))), int(round(CENTRE + uy * (r1 - 1.2)))
    if px[tx, ty][3]:
        px[tx, ty] = hot + (255,)
    return im


def head(index):
    im = pointer(index, GREEN, GREEN_HOT, 0.0, 8.4, 1.7)
    px = im.load()
    rect(px, 15, 15, 16, 16, GREEN_HOT)
    return im


def drift(index):
    return pointer(index, AMBER, AMBER_HOT, 8.2, 11.2, 1.9)


def socket(px):
    x, y = LAMP
    rect(px, x - 2, y - 2, x + 3, y + 3, INK)
    rect(px, x - 1, y - 1, x + 2, y + 2, STEEL_DARK)


def status_lamp(state):
    im = layer()
    px = im.load()
    colour, hot = STATUS[state]
    lamp(px, LAMP[0], LAMP[1], colour, hot)
    return im


def dock(tile):
    """A docking collar seen end on: two steel rings, four latches, a hatch."""
    im = tile.copy()
    px = im.load()
    cx, cy = 13.5, 17.5
    disc(px, cx, cy, 10.6, INK)
    disc(px, cx, cy, 9.8, lambda x, y: STEEL_LIT if x + y < 26 else STEEL if x + y < 36 else STEEL_DARK)
    disc(px, cx, cy, 7.4, INK)
    disc(px, cx, cy, 6.6, FACE)
    disc(px, cx, cy, 4.4, STEEL_DARK, 3.6)
    for dx, dy in ((0, -8), (0, 8), (-8, 0), (8, 0)):
        x, y = int(cx + 0.5 + dx), int(cy + 0.5 + dy)
        rect(px, x - 1, y - 1, x, y, CREAM)
    rect(px, 13, 16, 14, 19, MARK)
    socket(px)
    return im


def thrusters(tile):
    """Four nozzles of a thruster quad round a block, each with a short jet."""
    im = tile.copy()
    px = im.load()
    cx, cy = 13, 18
    rect(px, cx - 3, cy - 3, cx + 4, cy + 4, INK)
    rect(px, cx - 2, cy - 2, cx + 3, cy + 3, STEEL)
    rect(px, cx - 2, cy - 2, cx + 3, cy - 2, STEEL_LIT)
    rect(px, cx - 2, cy - 2, cx - 2, cy + 3, STEEL_LIT)
    for dx, dy in ((0, -1), (0, 1), (-1, 0), (1, 0)):
        for step, colour in ((5, STEEL_DARK), (6, STEEL_DARK), (7, MARK), (9, JET), (10, JET)):
            x = cx + dx * step + (1 if dx > 0 else 0)
            y = cy + dy * step + (1 if dy > 0 else 0)
            if dx:
                rect(px, x, cy, x, cy + 1, colour)
            else:
                rect(px, cx, y, cx + 1, y, colour)
    socket(px)
    return im


def build():
    sheet = {name: images[0] for name, _, images in read_dmi(SOURCE)}
    tile = blank_tile(sheet)
    out = [('blank', blank())]
    arrow = thrust_arrow()
    for turns, way in enumerate('nesw'):
        out.append(('thrust_%s' % way, over(tile, turned(arrow, turns))))
    out.append(('brake', brake(tile)))
    out.append(('scope', scope(tile)))
    out.append(('compass', compass(tile)))
    for i in range(POINTS):
        out.append(('head_%d' % i, head(i)))
    for i in range(POINTS):
        out.append(('drift_%d' % i, drift(i)))
    out.append(('dock', dock(tile)))
    for state, index in ((0, 2), (1, 1), (2, 0)):  # dock_0 red, dock_1 amber, dock_2 green
        out.append(('dock_%d' % state, status_lamp(index)))
    out.append(('thrusters', thrusters(tile)))
    for state in range(3):
        out.append(('thrusters_%d' % state, status_lamp(state)))
    return out


# ------------------------------------------------------------- design preview

def preview(path, states, scale=4):
    """The two panels laid out as the HUD lays them, then every state in a strip."""
    by_name = dict(states)
    tank = {name: images[0] for name, _, images in read_dmi(TANK)}

    def stack(*names):
        im = layer()
        for name in names:
            im.alpha_composite(by_name[name] if name in by_name else tank[name])
        return im

    helm = [[stack('dial_fuel', 'needle_4'), stack('thrust_n'), stack('range')],
            [stack('thrust_w'), stack('thrusters', 'thrusters_1'), stack('thrust_e')],
            [stack('scope'), stack('thrust_s'), stack('dock', 'dock_1')]]
    pod = [[stack('traverse_left'), stack('thrust_n'), stack('traverse_right')],
           [stack('dial_fuel', 'needle_2'), stack('compass', 'drift_12', 'head_13'), stack('brake')],
           [stack('scope'), stack('range'), stack('dock', 'dock_2')]]
    cell = SIZE * scale
    cols = 12
    rows = (len(states) + cols - 1) // cols
    width = max(cols * (cell + 8) + 8, 2 * (3 * cell + 60))
    height = 40 + 3 * cell + 60 + rows * (cell + 22) + 16
    sheet = Image.new('RGBA', (width, height), (40, 44, 48, 255))
    draw = ImageDraw.Draw(sheet)
    fnt = font(13)
    draw.text((8, 6), 'tests/sprites/create_orbit_panel_hud.py design preview, not a game screenshot', fill=(255, 220, 120), font=fnt)
    for p, (title, grid) in enumerate((('ORBITAL HELM', helm), ('MODULE POD', pod))):
        x0 = 20 + p * (3 * cell + 80)
        draw.text((x0, 24), title, fill=(230, 230, 230), font=fnt)
        for r, line_ in enumerate(grid):
            for c, im in enumerate(line_):
                big = im.resize((cell, cell), Image.Resampling.NEAREST)
                sheet.alpha_composite(big, (x0 + c * cell, 42 + r * cell))
    y0 = 42 + 3 * cell + 40
    for i, (name, im) in enumerate(states):
        x = 8 + (i % cols) * (cell + 8)
        y = y0 + (i // cols) * (cell + 22)
        draw.rectangle((x, y, x + cell - 1, y + cell - 1), fill=(88, 72, 60, 255))
        sheet.alpha_composite(im.resize((cell, cell), Image.Resampling.NEAREST), (x, y))
        draw.text((x, y + cell + 2), name, fill=(220, 220, 220), font=font(11))
    sheet.save(path)


def main():
    states = build()
    if '--check' in sys.argv:
        committed = [(name, images[0]) for name, _, images in read_dmi(SHEET)]
        if not same(states, committed):
            print('FAIL: icons/mob/screen/orbit_panel.dmi does not match this script')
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
