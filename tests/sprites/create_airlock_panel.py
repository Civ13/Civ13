#!/usr/bin/env python3
"""Draw the airlock cycling controller and the room air alarm in icons/obj/structures/airlock_panel.dmi.

32x32 tiles, single direction. The controller is a small grey steel box that
hangs on the wall beside a one-tile airlock chamber: a dark screen with a fan
glyph and a pressure bar, two round buttons (in, out) and a column of three
lamps (green, amber, red; one lit at a time, so the state never rests on colour
alone). The air alarm is a smaller box with a pressure bar and a red beacon on
top of it, with no buttons, so the two are told apart at a glance.

  panel_idle       1 frame   green lamp, full pressure bar: the chamber holds air
  panel_vacuum     1 frame   red lamp, empty bar with one red pip: open to space
  panel_cycling    4 frames  amber lamp blinking, the bar stepping, the fan turning
  air_alarm        1 frame   dark beacon, full green bar: the room's air is good
  air_alarm_alert  2 frames  the beacon flashes over a short red bar

panel_cycling uses delay 3 a frame and air_alarm_alert delay 5.

Colours are the aluminium greys of icons/obj/structures/ils.dmi and the scope
greens and ambers of radar_station.dmi and control_tower.dmi
(tests/sprites/create_ils_sprites.py, create_radar_station.py). Plain pixel
work with Pillow; nothing is random, so a rerun gives the same sheet.

  python3 tests/sprites/create_airlock_panel.py                  write the sheet
  python3 tests/sprites/create_airlock_panel.py --check          verify the committed sheet
  python3 tests/sprites/create_airlock_panel.py --preview <png>  also write a labelled 6x review sheet
"""
import sys
from pathlib import Path
from PIL import Image, ImageDraw

sys.path.insert(0, str(Path(__file__).resolve().parent))
from create_water_animation import SIZE, read_dmi, write_dmi  # noqa: E402
from create_ils_sprites import (Canvas, M0, M1, M2, M3, M4, M5,  # noqa: E402
                                LAMP_OFF, LAMP_ON, LAMP_HOT, PILOT_OFF, PILOT_ON)
from create_radar_station import SCOPE_RIM, SCOPE_ON, SCOPE_LINE, SCOPE_HOT, same  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
SHEET = ROOT / 'icons/obj/structures/airlock_panel.dmi'
CYCLE_FRAMES, CYCLE_DELAY = 4, 3
ALARM_FRAMES, ALARM_DELAY = 2, 5

AMBER, AMBER_HOT, AMBER_OFF = (232, 170, 64), (255, 232, 170), (92, 70, 36)
SCREEN_LIT = (20, 58, 40)
BAR_EMPTY = (34, 70, 48)
BUTTON_IN, BUTTON_OUT = (96, 150, 108), (176, 132, 66)
BEACON_DARK, BEACON_DIM, BEACON_MID = (70, 22, 22), (104, 32, 30), (156, 48, 42)

# lamp name -> (row of its top pixel, off, on, hot)
LAMPS = {'green': (13, PILOT_OFF, PILOT_ON, SCOPE_HOT),
         'amber': (16, AMBER_OFF, AMBER, AMBER_HOT),
         'red': (19, LAMP_OFF, LAMP_ON, LAMP_HOT)}
BAR_COLOUR = {'green': SCOPE_LINE, 'amber': AMBER, 'red': LAMP_ON}


def lamps(c, lit):
    """Three 2x2 lamps in a column at x 19..20; the lit one gets a soft halo."""
    c.box(18, 12, 21, 21, M2)                            # recessed lamp strip
    c.v(18, 12, 21, M1)
    for name, (y, off, on, hot) in LAMPS.items():
        if name != lit:
            c.box(19, y, 20, y + 1, off)
            continue
        for gx, gy in ((18, y), (18, y + 1), (21, y), (21, y + 1),
                       (19, y - 1), (20, y - 1), (19, y + 2), (20, y + 2)):
            c.tint(gx, gy, on, 110)
        c.box(19, y, 20, y + 1, on)
        c.dot(19, y, hot)


def fan(c, x, y, turn, colour):
    """3x3 fan glyph with its top left corner at (x, y): a plus or a cross around a hub."""
    blades = ((1, 0), (0, 1), (2, 1), (1, 2)) if turn % 2 == 0 else ((0, 0), (2, 0), (0, 2), (2, 2))
    for dx, dy in blades:
        c.dot(x + dx, y + dy, colour)
    c.dot(x + 1, y + 1, SCOPE_HOT)


def screen(c, level, colour, turn):
    """Screen, 10x7 with its rim, top left corner at (11, 5).

    level is how many of the eight bar pixels are filled; turn is the fan's
    step, or None for a fan that stands still."""
    x, y = 11, 5
    c.box(x, y, x + 9, y + 6, SCOPE_RIM)
    c.box(x + 1, y + 1, x + 8, y + 5, SCREEN_LIT)
    fan(c, x + 1, y + 1, turn or 0, SCOPE_ON if turn is None else SCOPE_LINE)
    c.h(x + 5, x + 6, y + 1, SCOPE_ON)                   # a line of text beside the fan
    c.h(x + 5, x + 8, y + 2, SCOPE_ON)
    for i in range(8):                                   # the pressure bar, two pixels tall
        fill = colour if i < level else BAR_EMPTY
        c.dot(x + 1 + i, y + 4, fill)
        c.dot(x + 1 + i, y + 5, fill)


def button(c, x, y, face):
    """Round 3x3 button with its top left corner at (x, y), in a dark collar."""
    c.box(x, y, x + 2, y + 2, M0)
    c.dot(x + 1, y, face)
    c.h(x, x + 2, y + 1, face)
    c.dot(x + 1, y + 2, tuple(v * 2 // 3 for v in face))
    c.dot(x + 1, y + 1, M5)
    for cx, cy in ((x, y), (x + 2, y), (x, y + 2), (x + 2, y + 2)):
        c.dot(cx, cy, M1)


def panel(lit, level, turn, bar=None):
    c = Canvas()
    # the steel box, x 9..22, y 3..23: lit top and left edges, shaded right and foot
    c.box(9, 3, 22, 23, M3)
    c.h(9, 22, 3, M5)
    c.v(9, 4, 23, M4)
    c.v(22, 4, 23, M1)
    c.h(9, 22, 23, M1)
    c.h(10, 21, 24, M0)                                  # outline under the box
    c.dot(9, 3, M4)
    c.dot(22, 3, M2)
    for sx, sy in ((10, 4), (21, 4), (10, 22), (21, 22)):  # corner screws
        c.dot(sx, sy, M1)
    screen(c, level, BAR_COLOUR[bar or lit], turn)
    lamps(c, lit)
    # in and out buttons with an arrow under each
    button(c, 11, 14, BUTTON_IN)
    button(c, 14, 18, BUTTON_OUT)
    c.h(15, 16, 15, M1)                                  # arrow in: points left, at the in button
    c.dot(15, 14, M1)
    c.dot(15, 16, M1)
    c.h(11, 12, 19, M1)                                  # arrow out: points right, at the out button
    c.dot(12, 18, M1)
    c.dot(12, 20, M1)
    # conduit up into the wall and a soft shadow on the wall below
    c.box(15, 1, 16, 2, M2)
    c.v(15, 1, 2, M3)
    c.dot(15, 0, M1)
    c.dot(16, 0, M0)
    c.shadow(11, 22, 25, 55)
    c.v(23, 5, 24, M0, 55)
    return c.im


def beacon(c, flash):
    """The red dome of the air alarm in its wire guard, x 12..19, y 4..11."""
    body, edge, shine = (LAMP_ON, BEACON_MID, LAMP_HOT) if flash else (BEACON_DIM, BEACON_DARK, BEACON_MID)
    c.h(14, 17, 4, edge)
    c.h(13, 18, 5, body)
    c.box(12, 6, 19, 11, body)
    c.v(12, 6, 11, edge)
    c.v(19, 6, 11, edge)
    c.dot(13, 5, edge)
    c.dot(18, 5, edge)
    c.h(13, 18, 11, edge)
    c.v(14, 6, 8, shine)                                 # glint down the left side
    c.dot(15, 5, shine)
    if flash:
        c.box(15, 7, 17, 9, LAMP_HOT)                    # the bulb showing through
        c.dot(16, 8, (255, 244, 224))
        for x in range(13, 19):                          # halo on the wall
            c.tint(x, 3, LAMP_ON, 120)
            c.tint(x, 2, LAMP_ON, 50)
        for y in range(5, 12):
            c.tint(11, y, LAMP_ON, 120)
            c.tint(20, y, LAMP_ON, 120)
            c.tint(10, y, LAMP_ON, 50)
            c.tint(21, y, LAMP_ON, 50)
        for x, y in ((12, 4), (19, 4), (11, 4), (20, 4), (12, 3), (19, 3)):
            c.tint(x, y, LAMP_ON, 70)
    else:
        c.dot(16, 8, BEACON_MID)
    c.h(12, 19, 8, M1, 150)                              # wire guard across the dome


def alarm(level, colour, flash):
    """Room air alarm: a steel box, x 10..21, y 12..23, with a screen, and the beacon standing on it.

    level is how many of the eight bar pixels are filled, in colour."""
    c = Canvas()
    beacon(c, flash)
    c.box(10, 12, 21, 23, M3)
    c.h(10, 21, 12, M5)
    c.v(10, 13, 23, M4)
    c.v(21, 13, 23, M1)
    c.h(10, 21, 23, M1)
    c.h(11, 20, 24, M0)                                  # outline under the box
    c.box(11, 14, 20, 19, SCOPE_RIM)                     # the screen
    c.box(12, 15, 19, 18, SCREEN_LIT)
    c.h(12, 14, 15, SCOPE_ON)                            # a line of text over the bar
    c.h(16, 18, 15, SCOPE_ON)
    for i in range(8):
        c.v(12 + i, 17, 18, colour if i < level else BAR_EMPTY)
    c.box(12, 21, 13, 21, PILOT_ON if not flash and level == 8 else PILOT_OFF)
    for x in (15, 17, 19):                               # sounder slots
        c.dot(x, 21, M0)
    c.shadow(12, 21, 25, 55)
    c.v(22, 14, 24, M0, 55)
    return c.im


def build():
    cycle = {'dirs': '1', 'frames': str(CYCLE_FRAMES), 'delay': ','.join([str(CYCLE_DELAY)] * CYCLE_FRAMES)}
    flash = {'dirs': '1', 'frames': str(ALARM_FRAMES), 'delay': ','.join([str(ALARM_DELAY)] * ALARM_FRAMES)}
    levels = (2, 4, 6, 4)
    return [('panel_idle', {'dirs': '1', 'frames': '1'}, [panel('green', 8, None)]),
            ('panel_vacuum', {'dirs': '1', 'frames': '1'}, [panel('red', 1, None)]),
            ('panel_cycling', cycle,
             [panel('amber' if i % 2 == 0 else None, levels[i], i, 'amber') for i in range(CYCLE_FRAMES)]),
            ('air_alarm', {'dirs': '1', 'frames': '1'}, [alarm(8, SCOPE_LINE, False)]),
            ('air_alarm_alert', flash, [alarm(2, LAMP_ON, i == 0) for i in range(ALARM_FRAMES)])]


def preview(path, states, scale=6):
    """Every frame of every state on a steel wall, a dark hull wall and a white wall, with labels."""
    pad, label_w, head = 6, 96, 14
    cell = SIZE * scale + pad
    grounds = (('steel wall', (104, 108, 112)), ('dark wall', (52, 52, 56)), ('white wall', (198, 200, 196)))
    out = Image.new('RGB', (label_w + CYCLE_FRAMES * cell + pad,
                            head + len(states) * len(grounds) * cell + pad), (40, 40, 44))
    draw = ImageDraw.Draw(out)
    for i in range(CYCLE_FRAMES):
        draw.text((label_w + i * cell + 4, 2), 'frame %d' % (i + 1), fill=(230, 230, 230))
    row = 0
    for name, keys, images in states:
        for ground_name, ground in grounds:
            y = head + row * cell
            draw.text((4, y + 40), name, fill=(230, 230, 230))
            draw.text((4, y + 54), ground_name, fill=(170, 170, 170))
            draw.text((4, y + 68), 'delay %s' % keys.get('delay', '-').split(',')[0], fill=(170, 170, 170))
            for i, im in enumerate(images):
                tile = Image.new('RGBA', (SIZE, SIZE), ground + (255,))
                tile.alpha_composite(im)
                out.paste(tile.resize((SIZE * scale, SIZE * scale), Image.NEAREST).convert('RGB'),
                          (label_w + i * cell, y))
            row += 1
    Path(path).parent.mkdir(parents=True, exist_ok=True)
    out.save(path)


def main(argv):
    states = build()
    if '--check' in argv:
        if not SHEET.exists() or not same(read_dmi(SHEET), states):
            sys.exit('FAIL: %s does not match this script; run it without --check' % SHEET)
        print('PASS: %s matches (%d states)' % (SHEET.name, len(states)))
    else:
        SHEET.parent.mkdir(parents=True, exist_ok=True)
        write_dmi(SHEET, states)
        if not same(read_dmi(SHEET), states):
            sys.exit('FAIL: the written sheet does not read back the same')
        print('wrote %s (%d states)' % (SHEET, len(states)))
    if '--preview' in argv:
        preview(argv[argv.index('--preview') + 1], states)


if __name__ == '__main__':
    main(sys.argv[1:])
