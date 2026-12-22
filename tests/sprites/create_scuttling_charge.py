#!/usr/bin/env python3
"""Draw the scuttling charge and its keys in icons/obj/structures/scuttling_charge.dmi.

All 32x32, single direction.

  charge           1 frame   an upright steel drum with a yellow and black band, a dark display, a
                             red key switch and four clamps folded up against its sides
  charge_clamped   1 frame   the same drum with its clamps swung out and biting the deck
  charge_armed     2 frames  clamped, the display lit red and a red lamp on top blinking (delay 5)
  wires            1 frame   overlay: the panel cover off, showing three wires
  wires_cut        1 frame   overlay: the same wires cut through
  arming_key       1 frame   item: a red-handled key with a steel bit
  boat_key         1 frame   item: a plain steel key on a round steel tag

Colours are the aluminium greys of icons/obj/structures/ils.dmi (tests/sprites/create_ils_sprites.py).
Plain pixel work with Pillow; nothing is random, so a rerun gives the same sheet.

  python3 tests/sprites/create_scuttling_charge.py                  write the sheet
  python3 tests/sprites/create_scuttling_charge.py --check          verify the committed sheet
  python3 tests/sprites/create_scuttling_charge.py --preview <png>  also write an 8x review sheet
"""
import sys
from pathlib import Path
from PIL import Image, ImageDraw

sys.path.insert(0, str(Path(__file__).resolve().parent))
from create_water_animation import SIZE, read_dmi, write_dmi  # noqa: E402
from create_ils_sprites import (Canvas, M0, M1, M2, M3, M4, M5,  # noqa: E402
                                LAMP_OFF, LAMP_ON, LAMP_HOT)
from create_radar_station import same  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
SHEET = ROOT / 'icons/obj/structures/scuttling_charge.dmi'
BLINK_FRAMES, BLINK_DELAY = 2, 5

YELLOW, YELLOW_DARK = (226, 186, 52), (150, 120, 34)
RED, RED_LIT, RED_DARK = (188, 42, 36), (232, 88, 72), (112, 24, 24)
GLASS, GLASS_LIT = (24, 22, 26), (74, 18, 16)
WIRE = ((206, 60, 48), (64, 126, 206), (222, 190, 64))
COPPER = (226, 150, 92)

X0, X1, Y0, Y1 = 9, 22, 6, 27                              # the drum
# grey of each drum column from left to right: lit from the left
SHADE = [M1, M3, M4, M4, M3, M3, M3, M3, M2, M2, M2, M2, M1, M1]


def drum(c):
    for i, x in enumerate(range(X0, X1 + 1)):
        c.v(x, Y0 + 1, Y1 - 1, SHADE[i])
    c.h(X0 + 1, X1 - 1, Y0, M4)                            # the lid
    c.h(X0 + 2, X1 - 2, Y0 - 1, M5)
    c.h(X0 + 1, X1 - 1, Y1, M1)
    for y in (Y0 + 3, Y1 - 3):                             # rolled hoops
        for i, x in enumerate(range(X0, X1 + 1)):
            c.dot(x, y, M5 if SHADE[i] in (M4, M3) else M3)
            c.dot(x, y + 1, M1)
    c.v(X0 - 1, Y0 + 1, Y1 - 1, M0)                        # outline
    c.v(X1 + 1, Y0 + 1, Y1 - 1, M0)
    c.h(X0 + 1, X1 - 1, Y1 + 1, M0)
    c.h(X0 + 2, X1 - 2, Y0 - 2, M0)
    for x, y in ((X0, Y0), (X1, Y0), (X0 + 1, Y0 - 1), (X1 - 1, Y0 - 1), (X0, Y1), (X1, Y1)):
        c.dot(x, y, M0)
    for y in range(20, 23):                                # warning band, slanted stripes
        for x in range(X0, X1 + 1):
            on = (x + y) % 6 < 3
            c.dot(x, y, (YELLOW if x < 18 else YELLOW_DARK) if on else M0)


def panel(c, lit):
    c.box(11, 11, 20, 18, M1)                              # the bolted cover
    c.h(11, 20, 11, M4)
    c.v(11, 11, 18, M3)
    c.box(12, 12, 17, 15, GLASS_LIT if lit else GLASS)     # the display
    if lit:
        for x in (12, 14, 16):
            c.v(x, 13, 14, LAMP_ON)
        c.dot(15, 13, LAMP_HOT)
    else:
        c.dot(12, 12, M3)
    c.box(18, 13, 19, 16, RED)                             # the key switch
    c.v(18, 13, 16, RED_LIT)
    c.dot(19, 15, M0)
    c.h(12, 16, 17, M2)


def clamps(c, out):
    if not out:                                            # folded up against the sides
        for x, side in ((X0 - 2, -1), (X1 + 2, 1)):
            c.v(x, 14, 25, M2)
            c.v(x + side, 15, 24, M0)
            c.dot(x, 14, M4)
            c.box(min(x, x - side), 25, max(x, x - side), 26, M3)
        return
    for x, side in ((X0 - 1, -1), (X1 + 1, 1)):            # swung out, biting the deck
        for i in range(5):
            c.dot(x + side * i, 23 + i, M4)
            c.dot(x + side * i, 24 + i, M2)
        fx = x + side * 5
        c.box(min(fx, fx + side), 27, max(fx, fx + side), 30, M3)
        c.v(fx, 27, 30, M4)
        c.v(fx + side * 2, 28, 30, M0)
        c.dot(fx, 31, M0)
    for x in (12, 19):                                     # and two in front
        c.box(x - 1, 27, x, 30, M3)
        c.v(x - 1, 27, 30, M4)
        c.v(x + 1, 28, 30, M0)
        c.h(x - 1, x, 31, M0)


def lamp(c, on):
    c.box(15, 2, 16, 3, LAMP_ON if on else LAMP_OFF)
    c.h(14, 17, 4, M2)
    if on:
        c.dot(15, 2, LAMP_HOT)
        for x, y in ((14, 2), (14, 3), (17, 2), (17, 3), (15, 1), (16, 1)):
            c.tint(x, y, LAMP_ON, 110)


def charge(out=False, lit=False, blink=False):
    c = Canvas()
    drum(c)
    lamp(c, blink)
    panel(c, lit)
    clamps(c, out)
    c.shadow(X0, X1, 29, 70)
    return c.im


def wires(cut):
    """The cover off: a dark opening under the display with three wires across it."""
    c = Canvas()
    c.box(11, 16, 17, 19, M0)
    c.h(11, 17, 19, M3)
    for i, colour in enumerate(WIRE):
        y = 16 + i
        c.h(11, 17, y, colour)
        if cut:
            c.h(13, 15, y, M0)
            c.dot(12, y, COPPER)
            c.dot(16, y, COPPER)
    return c.im


def arming_key():
    c = Canvas()
    c.box(8, 12, 15, 19, M0)                               # the handle, a red grip with a hole
    c.box(9, 13, 14, 18, RED)
    c.h(9, 14, 13, RED_LIT)
    c.v(9, 13, 18, RED_LIT)
    c.h(10, 14, 18, RED_DARK)
    c.box(10, 15, 11, 16, M0)
    for x, y in ((8, 12), (15, 12), (8, 19), (15, 19)):
        c.im.putpixel((x, y), (0, 0, 0, 0))
    c.box(16, 14, 24, 17, M0)                              # the shaft and its bit
    c.h(16, 24, 15, M5)
    c.h(16, 24, 16, M3)
    c.box(20, 17, 24, 20, M0)
    c.box(21, 17, 21, 19, M4)
    c.box(23, 17, 23, 18, M4)
    c.v(25, 15, 16, M0)
    return c.im


def boat_key():
    c = Canvas()
    c.box(8, 13, 13, 18, M0)                               # the bow
    c.box(9, 14, 12, 17, M4)
    c.box(10, 15, 11, 16, M0)
    for x, y in ((8, 13), (13, 13), (8, 18), (13, 18)):
        c.im.putpixel((x, y), (0, 0, 0, 0))
    c.box(14, 14, 21, 17, M0)
    c.h(13, 21, 15, M5)
    c.h(13, 21, 16, M3)
    c.box(18, 17, 21, 19, M0)
    c.dot(19, 17, M4)
    c.dot(19, 18, M4)
    c.dot(21, 17, M4)
    c.v(22, 15, 16, M0)
    c.dot(10, 18, M3)                                      # a ring and the round tag
    c.dot(10, 19, M4)
    c.box(8, 20, 13, 24, M0)
    c.box(9, 21, 12, 23, M3)
    c.h(9, 12, 21, M4)
    c.h(10, 11, 22, M1)
    for x, y in ((8, 20), (13, 20), (8, 24), (13, 24)):
        c.im.putpixel((x, y), (0, 0, 0, 0))
    return c.im


def build():
    one = {'dirs': '1', 'frames': '1'}
    blink = {'dirs': '1', 'frames': str(BLINK_FRAMES), 'delay': ','.join([str(BLINK_DELAY)] * BLINK_FRAMES)}
    return [('charge', dict(one), [charge()]),
            ('charge_clamped', dict(one), [charge(out=True)]),
            ('charge_armed', blink, [charge(True, True, True), charge(True, True, False)]),
            ('wires', dict(one), [wires(False)]),
            ('wires_cut', dict(one), [wires(True)]),
            ('arming_key', dict(one), [arming_key()]),
            ('boat_key', dict(one), [boat_key()])]


def preview(path, states, scale=8):
    """Every frame on dark plating and on a pale floor; the wires over the clamped charge too."""
    by_name = {name: images for name, _, images in states}
    tiles = [(name + (' %d' % (i + 1) if len(images) > 1 else ''), im)
             for name, _, images in states for i, im in enumerate(images)]
    for name in ('wires', 'wires_cut'):
        im = by_name['charge_clamped'][0].copy()
        im.alpha_composite(by_name[name][0])
        tiles.append((name + ' on charge', im))
    cell, columns = SIZE * scale + 6, 5
    grounds = ((58, 60, 64), (150, 154, 158))
    rows = (len(tiles) + columns - 1) // columns
    out = Image.new('RGB', (columns * cell, rows * len(grounds) * (cell + 14)), (40, 40, 44))
    draw = ImageDraw.Draw(out)
    for g, ground in enumerate(grounds):
        for i, (name, im) in enumerate(tiles):
            x, y = i % columns * cell, (i // columns + g * rows) * (cell + 14)
            tile = Image.new('RGBA', (SIZE, SIZE), ground + (255,))
            tile.alpha_composite(im)
            out.paste(tile.resize((SIZE * scale, SIZE * scale), Image.NEAREST).convert('RGB'), (x, y + 14))
            draw.text((x + 2, y + 1), name, fill=(230, 230, 230))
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
