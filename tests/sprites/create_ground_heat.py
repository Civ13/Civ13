#!/usr/bin/env python3
"""Draw the ground-heat fixtures in icons/obj/ground_heat.dmi.

All states are 32x32, single direction:

  earth_tube     mouth of a buried clay earth tube: a fired-clay pipe with a bell
                 collar standing in a mortared footing, an iron grille over the bore
  heat_pump      ground-source heat pump: off-white metal cabinet on legs, louvred
                 front, control panel, two insulated ground-loop pipes going down
                 into floor collars; switched off, panel dark
  heat_pump_on   the same unit running: green display and power lamp, lit flow
                 (warm) and return (cool) marks, bright bands on the two pipes

Everything is plain scripted pixel work lit from the top left with a one pixel
dark outline. The cabinet uses the warm off-white enamel of postwar_home.dmi
"air_conditioner" and the console greys of smart_home.dmi; the drawing helpers
come from create_smart_home_icons.py. Nothing is random, so a rerun writes the
same bytes.

  python3 tests/sprites/create_ground_heat.py                  write the sheet
  python3 tests/sprites/create_ground_heat.py --check          verify the committed sheet
  python3 tests/sprites/create_ground_heat.py --preview <png>  also write a 4x review sheet
"""
import math
import sys
from pathlib import Path
from PIL import Image

sys.path.insert(0, str(Path(__file__).resolve().parent))
from create_water_animation import SIZE, write_dmi  # noqa: E402
from create_smart_home_icons import (  # noqa: E402
    INK, NAVY, SLATE, STEEL, blank, check_drawing, check_sheet, dmi_states, mix, option, outline, put, with_shadow)

ROOT = Path(__file__).resolve().parents[2]
SHEET = ROOT / 'icons/obj/ground_heat.dmi'
FLOORS = ROOT / 'icons/turf/floors.dmi'
PREVIEW_FLOORS = ('wood', 'dark')

# fired clay, dark to light
CLAY = [(96, 46, 32), (128, 62, 40), (158, 80, 50), (184, 102, 64), (206, 126, 82), (226, 154, 108)]
CLAY_EDGE = (58, 30, 26)
BORE = (30, 18, 18)
IRON = [(50, 48, 52), (84, 82, 86), (122, 120, 122)]
MORTAR = [(92, 86, 76), (122, 115, 102), (150, 142, 126), (176, 168, 150)]
# off-white enamel of postwar_home.dmi "air_conditioner"
ENAMEL = [(89, 84, 71), (131, 124, 104), (174, 164, 138), (197, 186, 156), (223, 210, 176), (237, 224, 188)]
ENAMEL_EDGE = (52, 48, 44)
FOAM = [(44, 44, 48), (66, 66, 72), (96, 96, 104)]
WARM = [(96, 44, 40), (214, 74, 52), (255, 150, 96)]
COOL = [(40, 58, 96), (60, 132, 220), (150, 206, 255)]
GREEN = [(50, 84, 56), (70, 200, 96), (190, 255, 200)]


# --- earth tube ------------------------------------------------------------

def clay_tone(u):
    """Tone across a clay cylinder lit from the left; u runs -1..1."""
    return 2 if u < -0.82 else 5 if u < -0.5 else 4 if u < -0.1 else 3 if u < 0.35 else 2 if u < 0.72 else 1


def earth_tube():
    im = blank()
    px = im.load()
    cx = 15.5
    # mortared footing where the pipe comes through the floor
    for y in range(SIZE):
        for x in range(SIZE):
            u, v = (x - cx) / 9.4, (y - 25.6) / 3.3
            d = u * u + v * v
            if d <= 1.0:
                tone = 3 if (u + v * 1.4) < -0.75 else 2 if (u + v) < 0.05 else 1 if (u + v) < 0.85 else 0
                if (x * 3 + y * 5) % 7 == 0 and tone:
                    tone -= 1  # grit
                put(px, x, y, MORTAR[tone])
    # pipe shaft
    shaft_rx, shaft_top, shaft_foot = 5.5, 14, 25.0
    for y in range(shaft_top, SIZE):
        for x in range(SIZE):
            u = (x - cx) / shaft_rx
            if abs(u) > 1.0:
                continue
            if y <= shaft_foot + 1.9 * math.sqrt(1.0 - u * u):
                tone = clay_tone(u)
                if y == shaft_top or y == shaft_top + 1:
                    tone = max(0, tone - 2)  # shade under the collar
                elif y in (19, 20) and (x + y) % 5 == 0:
                    tone = max(0, tone - 1)  # throwing marks
                put(px, x, y, CLAY[tone])
    # bell collar with the mouth on top
    rim_rx, rim_ry, rim_y, collar = 7.5, 3.0, 8.5, 5
    for y in range(SIZE):
        for x in range(SIZE):
            u = (x - cx) / rim_rx
            if abs(u) > 1.0:
                continue
            v = (y - rim_y) / rim_ry
            d = math.sqrt(u * u + v * v)
            if d <= 1.0:
                bu, bv = (x - cx) / 5.4, (y - rim_y) / 1.9
                if bu * bu + bv * bv <= 1.0:  # the bore, with an iron grille over it
                    bar = (x in (12, 15, 16, 19)) or y == 8
                    if bar:
                        put(px, x, y, IRON[2] if (x < 15 and y <= 8) else IRON[1])
                    else:
                        put(px, x, y, BORE if y <= 8 else mix(BORE, CLAY[0], 0.45))
                else:  # rim top
                    put(px, x, y, CLAY[5] if (u + v) < -0.35 else CLAY[4] if (u + v) < 0.7 else CLAY[3])
                continue
            foot = rim_y + collar + rim_ry * math.sqrt(1.0 - u * u) * 0.75
            if rim_y < y <= foot:
                tone = clay_tone(u)
                if y > foot - 1.0:
                    tone = max(0, tone - 1)  # lip of the bell
                put(px, x, y, CLAY[tone])
    outline(im, CLAY_EDGE)
    return with_shadow(im, cx + 2.0, 27.2, 12.0, 2.6, 78)


# --- heat pump -------------------------------------------------------------

def heat_pump(lit):
    im = blank()
    px = im.load()
    left, right, top, bottom = 6, 25, 3, 21
    for y in range(top, bottom + 1):
        for x in range(left, right + 1):
            if y <= top + 1:  # cabinet top, seen from above
                colour = ENAMEL[5] if x < right - 1 else ENAMEL[4]
            elif y == top + 2:
                colour = ENAMEL[2]  # front edge of the lid
            elif x == left:
                colour = ENAMEL[5]
            elif x == right:
                colour = ENAMEL[1]
            elif y == bottom:
                colour = ENAMEL[1]  # plinth rail
            else:
                colour = ENAMEL[3] if x < right - 1 else ENAMEL[2]
            put(px, x, y, colour)
    # louvred service panel on the lower front
    for y in range(13, 20):
        for x in range(left + 2, right - 1):
            edge = x in (left + 2, right - 2) or y in (13, 19)
            put(px, x, y, ENAMEL[1] if edge else ENAMEL[0] if y % 2 == 0 else ENAMEL[2])
    put(px, left + 2, 13, ENAMEL[0])
    for x in range(left + 3, right - 2):
        put(px, x, 13, ENAMEL[0])
    # control panel: display, lamp, flow and return marks, maker's plate
    for y in range(7, 11):
        for x in range(left + 2, left + 10):
            put(px, x, y, INK if (y in (7, 10) or x in (left + 2, left + 9)) else NAVY)
    if lit:
        for x, y in ((left + 3, 8), (left + 4, 8), (left + 6, 8), (left + 7, 8), (left + 3, 9), (left + 4, 9),
                     (left + 7, 9), (left + 8, 9)):
            put(px, x, y, GREEN[1])
        put(px, left + 6, 9, GREEN[2])
        put(px, left + 8, 8, mix(NAVY, GREEN[1], 0.35))
    else:
        put(px, left + 3, 8, SLATE)  # dull reflection on the dark glass
        put(px, left + 4, 8, SLATE)
    put(px, right - 3, 7, GREEN[1] if lit else GREEN[0])  # power lamp
    put(px, right - 3, 8, ENAMEL[1])
    put(px, right - 7, 7, STEEL)  # two buttons
    put(px, right - 5, 7, STEEL)
    put(px, right - 7, 8, ENAMEL[1])
    put(px, right - 5, 8, ENAMEL[1])
    put(px, right - 7, 10, WARM[1] if lit else WARM[0])  # flow / return marks above their pipes
    put(px, right - 6, 10, WARM[2] if lit else WARM[0])
    put(px, right - 4, 10, COOL[1] if lit else COOL[0])
    put(px, right - 3, 10, COOL[2] if lit else COOL[0])
    for x in range(left + 2, left + 7):  # maker's plate
        put(px, x, 5, ENAMEL[2])
    outline(im, ENAMEL_EDGE)
    # legs
    for x0 in (left, right - 1):
        for y in range(bottom + 2, 28):
            put(px, x0 - 1, y, INK)
            put(px, x0, y, STEEL)
            put(px, x0 + 1, y, SLATE)
            put(px, x0 + 2, y, INK)
        for x in range(x0 - 1, x0 + 3):  # foot pad
            put(px, x, 28, NAVY)
            put(px, x, 29, INK)
    # the ground loop: two foam-lagged pipes down into collars in the floor
    for x0, band in ((10, WARM), (18, COOL)):
        for y in range(bottom + 2, 28):
            put(px, x0 - 1, y, INK)
            put(px, x0, y, FOAM[2])
            put(px, x0 + 1, y, FOAM[1])
            put(px, x0 + 2, y, FOAM[0])
            put(px, x0 + 3, y, INK)
        for n, x in enumerate(range(x0, x0 + 3)):  # coloured tape band
            colour = band[2 if n == 0 else 1]
            put(px, x, bottom + 4, colour if lit else mix(colour, FOAM[0], 0.45))
        for x in range(x0 - 1, x0 + 4):  # floor collar
            put(px, x, 27, IRON[2] if x < x0 + 2 else IRON[1])
            put(px, x, 28, IRON[1] if x < x0 + 3 else IRON[0])
            put(px, x, 29, INK)
        for y in (27, 28):
            put(px, x0 - 2, y, INK)
            put(px, x0 + 4, y, INK)
    return with_shadow(im, 17.0, 28.6, 13.0, 2.4, 78)


# --- sheet -----------------------------------------------------------------

def build():
    one = {'dirs': '1', 'frames': '1'}
    return [
        ('earth_tube', one, [earth_tube()]),
        ('heat_pump', one, [heat_pump(False)]),
        ('heat_pump_on', one, [heat_pump(True)]),
    ]


def write_preview(path, states, scale=4):
    """The states side by side at 4x: on a neutral backdrop, then on two floor tiles."""
    path = Path(path)
    path.parent.mkdir(parents=True, exist_ok=True)
    floors = dmi_states(FLOORS, PREVIEW_FLOORS)
    backs = [Image.new('RGBA', (SIZE, SIZE), (120, 110, 100, 255))]
    backs += [floors[name][0] for name in PREVIEW_FLOORS if name in floors]
    cell = SIZE * scale + 8
    sheet = Image.new('RGB', (len(states) * cell + 8, len(backs) * cell + 8), (34, 34, 38))
    for row, back in enumerate(backs):
        for col, (_, _, images) in enumerate(states):
            tile = back.copy()
            tile.alpha_composite(images[0])
            sheet.paste(tile.convert('RGB').resize((SIZE * scale, SIZE * scale), Image.NEAREST),
                        (8 + col * cell, 8 + row * cell))
    sheet.save(path)


def main():
    states = build()
    problems = check_drawing(states)
    if '--check' in sys.argv:
        problems += check_sheet(option('--sheet') or SHEET, states)
    elif not problems:
        write_dmi(SHEET, states)
        print('wrote %s (%d states)' % (SHEET.relative_to(ROOT), len(states)))
    preview = option('--preview')
    if preview and not problems:
        write_preview(preview, states)
        print('wrote %s' % preview)
    for problem in problems:
        print('FAIL: %s' % problem)
    return 1 if problems else 0


if __name__ == '__main__':
    sys.exit(main())
