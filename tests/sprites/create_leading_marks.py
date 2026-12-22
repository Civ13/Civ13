#!/usr/bin/env python3
"""Draw the leading marks in icons/obj/leading_marks.dmi.

Three 32x32 states:

  daymark           a tarred wooden post on a heap of stones, carrying a
                    whitewashed board of upright planks with an ochre middle
  radio, radio_off  a short lattice mast on a concrete foot with an olive
                    transmitter box and a ring aerial; the lamp on its top is
                    lit while it has power

The metal, olive and lamp colours are those of create_ils_sprites.py, the
stones those of the cairn in icons/obj/stone_age_rites.dmi. Nothing is random,
so a rerun gives the same sheet.

  python3 tests/sprites/create_leading_marks.py                  write the sheet
  python3 tests/sprites/create_leading_marks.py --check          verify the committed sheet
  python3 tests/sprites/create_leading_marks.py --preview <png>  also write an 8x review sheet
"""
import sys
from pathlib import Path
from PIL import Image

sys.path.insert(0, str(Path(__file__).resolve().parent))
from create_ils_sprites import (  # noqa: E402
    Canvas, M0, M1, M2, M3, M4, O0, O1, O2, O4, lamp, same)
from create_water_animation import SIZE, read_dmi, write_dmi  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
SHEET = ROOT / 'icons/obj/leading_marks.dmi'

EDGE = (38, 28, 24)
TAR = [(58, 42, 34), (84, 62, 46), (112, 84, 60)]
WASH = [(150, 146, 134), (196, 192, 178), (226, 223, 210), (244, 242, 232)]
OCHRE = [(98, 40, 30), (128, 54, 38), (158, 70, 46), (182, 90, 60)]
STONE = [(54, 54, 60), (92, 94, 102), (124, 127, 134), (156, 160, 164)]


def stone(c, x0, y0, w, h):
    """One stone of the heap: outlined, lit from the upper left."""
    c.box(x0, y0, x0 + w - 1, y0 + h - 1, STONE[1])
    c.h(x0 + 1, x0 + w - 2, y0, STONE[3])
    c.h(x0, x0 + w - 2, y0 + 1, STONE[2])
    c.h(x0, x0 + w - 1, y0 + h - 1, STONE[0])
    c.v(x0 + w - 1, y0 + 1, y0 + h - 1, STONE[0])


def daymark():
    c = Canvas()
    # post, seen above, between and below the boards
    c.box(15, 1, 17, 27, TAR[1])
    c.v(15, 1, 27, TAR[2])
    c.v(17, 1, 27, TAR[0])
    c.h(15, 17, 0, EDGE)
    c.v(14, 1, 27, EDGE)
    c.v(18, 1, 27, EDGE)
    # the board: five upright planks, the middle one ochre, nailed to two battens
    ends = ((3, 18), (2, 19), (2, 18), (3, 19), (2, 18))
    for i, (top, low) in enumerate(ends):
        x0 = 6 + i * 4 + (1 if i > 2 else 0)
        wide = 5 if i == 2 else 4
        shades = OCHRE if i == 2 else WASH
        for x in range(x0, x0 + wide):
            c.v(x, top, low, shades[3 if x == x0 else 2])
        c.v(x0 + wide - 1, top, low, shades[0])
        c.h(x0, x0 + wide - 2, low, shades[1])
        c.h(x0, x0 + wide - 1, top - 1, EDGE)
        c.h(x0, x0 + wide - 1, low + 1, EDGE)
        # nails, and a worn patch where the wash has gone
        for y in (6, 15):
            c.dot(x0 + 1, y, EDGE)
        c.dot(x0 + 1 + i % 2, 9 + (i * 2) % 5, shades[1])
        c.dot(x0 + 1 + i % 2, 10 + (i * 2) % 5, shades[1])
    c.v(5, 3, 18, EDGE)
    c.v(27, 2, 18, EDGE)
    # stones wedged round the foot
    for x, y, w, h in ((8, 26, 6, 4), (19, 26, 6, 4), (11, 24, 5, 4), (17, 24, 5, 4), (13, 27, 7, 4)):
        stone(c, x, y, w, h)
    c.shadow(7, 26, 30)
    c.shadow(9, 24, 31, 45)
    return c.im


def radio(on):
    c = Canvas()
    # concrete foot
    c.box(9, 27, 22, 30, STONE[2])
    c.h(9, 22, 27, STONE[3])
    c.h(9, 22, 30, STONE[0])
    c.v(22, 28, 30, STONE[1])
    # lattice mast, narrowing upward
    for y in range(6, 27):
        spread = 1 + (y - 6) // 7
        c.dot(15 - spread, y, M4)
        c.dot(16 + spread, y, M2)
    for y in range(8, 26, 6):
        s0, s1 = 1 + (y - 6) // 7, 1 + (y + 4 - 6) // 7
        c.line(15 - s0, y, 16 + s1, y + 4, M3)
        c.line(16 + s0, y, 15 - s1, y + 4, M1)
        c.h(15 - s0, 16 + s0, y, M3)
    # ring aerial round the mast head
    for x in range(8, 24):
        c.dot(x, 9 if 10 <= x <= 21 else 8, M4 if x < 16 else M3)
        c.dot(x, 6 if 10 <= x <= 21 else 7, M2)
    c.v(7, 7, 8, M3)
    c.v(24, 7, 8, M1)
    # transmitter box and its cable
    c.box(11, 19, 20, 25, O2)
    c.h(11, 20, 19, O4)
    c.v(20, 20, 25, O1)
    c.h(11, 20, 25, O0)
    c.box(13, 21, 15, 22, M0)
    c.dot(13, 21, M2)
    c.dot(18, 21, M0)
    c.dot(18, 23, M0)
    c.line(20, 26, 25, 30, M0)
    # lamp
    c.v(15, 4, 5, M3)
    c.v(16, 4, 5, M1)
    lamp(c, 15, 2, on)
    c.shadow(8, 25, 31)
    return c.im


def build():
    keys = {'dirs': '1', 'frames': '1'}
    return [(name, dict(keys), [im]) for name, im in
            (('daymark', daymark()), ('radio', radio(True)), ('radio_off', radio(False)))]


def preview(path, states, scale=8):
    """Every state at 8x on grass and on sand."""
    cell = SIZE * scale
    out = Image.new('RGB', (cell * len(states), cell * 2))
    for g, ground in enumerate(((92, 112, 70), (194, 178, 128))):
        for i, (_, _, images) in enumerate(states):
            tile = Image.new('RGBA', (SIZE, SIZE), ground + (255,))
            tile.alpha_composite(images[0])
            out.paste(tile.resize((cell, cell), Image.NEAREST).convert('RGB'), (i * cell, g * cell))
    Path(path).parent.mkdir(parents=True, exist_ok=True)
    out.save(path)


def main(argv):
    states = build()
    if '--check' in argv:
        if not SHEET.exists() or not same(read_dmi(SHEET), states):
            sys.exit('FAIL: %s does not match this script; run it without --check' % SHEET)
        print('PASS: %s matches (%d states)' % (SHEET.name, len(states)))
    else:
        write_dmi(SHEET, states)
        if not same(read_dmi(SHEET), states):
            sys.exit('FAIL: the written sheet does not read back the same')
        print('wrote %s (%d states)' % (SHEET, len(states)))
    if '--preview' in argv:
        preview(argv[argv.index('--preview') + 1], states)


if __name__ == '__main__':
    main(sys.argv[1:])
