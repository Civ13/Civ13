#!/usr/bin/env python3
"""Draw the station supply console, cargo pad and budget display in icons/obj/structures/station_cargo.dmi.

All 32x32, single direction.

  order_console     1 frame   a desk terminal on a stand, the same body as id_console in
                              station_access.dmi: amber screen with a crate glyph and an order
                              list, and a receipt printer with a paper tongue beside the screen
  order_console_on  3 frames  the same, a highlight bar stepping down the order list and the
                              cursor blinking (delay 4)
  order_console_ok  1 frame   the same, screen green with a tick
  cargo_pad         1 frame   a floor plate seen from above: steel tread plate, yellow and black
                              hazard chevrons round the edge, a clamp lug on each corner, dark
                              lamps in the border; flat, no cast shadow, so things stand on it
  cargo_pad_active  3 frames  the same, every third border lamp lit amber, running clockwise
                              (delay 3)
  budget_display    1 frame   a wall panel in the upper half of the tile: dark case, green
                              credit sign at the left of a dark green screen; the rest of the
                              screen is empty, the game draws the live figure there as maptext

The ok screen changes its picture (list to tick) as well as its colour, and the active pad moves
its lamps, so no state rests on colour alone.

Colours are the aluminium greys of icons/obj/structures/ils.dmi and the scope greens of
radar_station.dmi, as in tests/sprites/create_station_access.py, plus the amber of its reader
lamp. Plain pixel work with Pillow; nothing is random, so a rerun gives the same sheet.

  python3 tests/sprites/create_station_cargo.py                  write the sheet
  python3 tests/sprites/create_station_cargo.py --check          verify the committed sheet (decoded pixels and metadata)
  python3 tests/sprites/create_station_cargo.py --preview <png>  also write a labelled 6x review sheet
"""
import sys
from pathlib import Path
from PIL import Image, ImageDraw

sys.path.insert(0, str(Path(__file__).resolve().parent))
from create_water_animation import SIZE, read_dmi, write_dmi  # noqa: E402
from create_ils_sprites import Canvas, M0, M1, M2, M3, M4, M5, PILOT_ON  # noqa: E402
from create_radar_station import SCOPE_RIM, SCOPE_ON, SCOPE_LINE, SCOPE_HOT, same  # noqa: E402
from create_station_access import AMBER, AMBER_HOT, AMBER_OFF, SCREEN_LIT  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
SHEET = ROOT / 'icons/obj/structures/station_cargo.dmi'
CONSOLE_FRAMES, CONSOLE_DELAY = 3, 4
PAD_FRAMES, PAD_DELAY = 3, 3

AMBER_SCREEN, AMBER_DIM = (56, 36, 14), (164, 108, 38)
PAPER, PAPER_SHADE = (232, 235, 238), (176, 182, 188)
HAZARD, HAZARD_LIT, HAZARD_DARK = (226, 186, 48), (244, 214, 96), (40, 38, 34)
PLATE, PLATE_LIT, PLATE_SEAM = (96, 100, 104), (118, 123, 128), (70, 73, 77)

LIST_ROWS = (8, 10, 12)                 # the order lines on the console screen
PAD0, PAD1 = 2, 29                      # the pad plate
BORDER = 3                              # width of its hazard border

# the 3x5 credit sign on the budget display, rows top to bottom
CREDIT_SIGN = ('111', '100', '100', '100', '111')


def console(mode, step=0):
    """mode 'idle', 'on' (step 0..2 picks the highlighted order line) or 'ok'."""
    c = Canvas()
    # stand: a foot and a column
    c.box(10, 28, 21, 29, M2)
    c.h(10, 21, 28, M3)
    c.h(11, 20, 30, M0)
    c.dot(10, 29, M1)
    c.dot(21, 29, M1)
    c.box(14, 23, 17, 27, M2)
    c.v(14, 23, 27, M3)
    c.v(17, 23, 27, M1)
    # the terminal body, x 4..27, y 4..19
    c.box(4, 4, 27, 19, M3)
    c.h(4, 27, 4, M5)
    c.v(4, 5, 19, M4)
    c.v(27, 5, 19, M1)
    c.dot(4, 4, M4)
    c.dot(27, 4, M2)
    # sloped keyboard shelf under it, x 3..28, y 20..22
    c.box(3, 20, 28, 22, M2)
    c.h(3, 28, 20, M4)
    c.h(3, 28, 22, M0)
    c.dot(3, 21, M3)
    c.dot(28, 21, M1)
    for x in range(6, 21, 2):                              # a row of keys
        c.dot(x, 21, M4)
    c.h(22, 25, 21, M1)                                    # enter bar
    # the screen, x 6..21, y 6..17
    c.box(6, 6, 21, 17, SCOPE_RIM)
    if mode == 'ok':
        c.box(7, 7, 20, 16, SCREEN_LIT)
        c.box(8, 8, 19, 15, SCOPE_ON)                      # the flash: a lit field
        for x, y in ((10, 12), (11, 13), (12, 14), (13, 13), (14, 12), (15, 11), (16, 10), (17, 9)):
            c.dot(x, y, SCOPE_HOT)                         # the tick, two pixels thick
            c.dot(x, y - 1, SCOPE_LINE)
        c.dot(10, 11, SCOPE_HOT)
    else:
        c.box(7, 7, 20, 16, AMBER_SCREEN)
        # crate glyph, x 8..12, y 8..12: a box with a lid line and a strap
        c.h(8, 12, 8, AMBER)
        c.h(8, 12, 12, AMBER)
        c.v(8, 8, 12, AMBER)
        c.v(12, 8, 12, AMBER)
        c.h(9, 11, 10, AMBER_DIM)
        c.dot(10, 9, AMBER_DIM)
        c.dot(10, 11, AMBER_DIM)
        c.dot(10, 10, AMBER)
        # the order list, x 14..19, one line per row; widths differ so it reads as text
        for i, (y, x1) in enumerate(zip(LIST_ROWS, (19, 17, 18))):
            picked = mode == 'on' and i == step
            c.h(14, x1, y, AMBER_HOT if picked else AMBER_DIM)
            if picked:
                c.h(x1 + 1, 19, y, AMBER_DIM)              # the highlight bar runs the full row
        # the total under a rule, and the cursor after it
        c.h(8, 19, 14, AMBER_DIM)
        c.h(8, 10, 15, AMBER)
        c.h(15, 18, 15, AMBER)
        if mode == 'idle' or step != 1:
            c.dot(19, 15, AMBER_HOT)
    # receipt printer to the right of the screen: housing, slot, a paper tongue hanging out
    c.box(23, 7, 25, 9, M2)
    c.h(23, 25, 7, M4)                                     # its lip
    c.h(23, 25, 8, SCOPE_RIM)                              # the slot
    c.box(23, 9, 25, 12, PAPER)
    c.h(23, 24, 10, PAPER_SHADE)                           # print on the receipt
    c.dot(23, 11, PAPER_SHADE)
    c.dot(25, 12, PAPER_SHADE)                             # torn corner
    lamp = PILOT_ON if mode == 'ok' else AMBER
    c.box(23, 15, 24, 16, lamp)                            # power lamp
    c.dot(23, 15, SCOPE_HOT if mode == 'ok' else AMBER_HOT)
    c.tint(25, 15, lamp, 90)
    c.tint(25, 16, lamp, 90)
    c.dot(25, 18, M1)                                      # screw
    c.shadow(9, 23, 31, 60)
    return c.im


def pad_lamps():
    """Border lamp positions in clockwise order from the top left: the middle of each black chevron."""
    lo, hi = PAD0 + 1, PAD1 - 1
    spots = [i for i in range(PAD0 + 5, PAD1 - 4) if i % 6 == 4]
    return ([(x, lo) for x in spots] + [(hi, y) for y in spots] +
            [(x, hi) for x in reversed(spots)] + [(lo, y) for y in reversed(spots)])


def pad(phase):
    """phase None for the idle pad, else 0..2: which third of the border lamps is lit."""
    c = Canvas()
    mid = (PAD0 + PAD1) / 2.0
    for y in range(PAD0, PAD1 + 1):
        for x in range(PAD0, PAD1 + 1):
            edge = min(x - PAD0, y - PAD0, PAD1 - x, PAD1 - y)
            if edge >= BORDER:
                continue
            # chevrons three pixels wide, their points along the middle row of the border
            if edge in (y - PAD0, PAD1 - y):
                k = x + abs(edge - 1) * (1 if y < mid else -1)
            else:
                k = y + abs(edge - 1) * (-1 if x < mid else 1)
            c.dot(x, y, HAZARD if (k // 3) % 2 == 0 else HAZARD_DARK)
    for i in range(PAD0, PAD1 + 1):                        # worn lit edge up and left, dark edge down and right
        if c.px[i, PAD0][:3] == HAZARD:
            c.dot(i, PAD0, HAZARD_LIT)
        if c.px[PAD0, i][:3] == HAZARD:
            c.dot(PAD0, i, HAZARD_LIT)
    # the tread plate inside the border
    a, b = PAD0 + BORDER, PAD1 - BORDER
    c.box(a, a, b, b, PLATE)
    c.h(a, b, a, PLATE_SEAM)                               # it sits a hair below the border
    c.v(a, a, b, PLATE_SEAM)
    c.h(a + 1, b, b, PLATE_LIT)
    c.v(b, a + 1, b, PLATE_LIT)
    for y in range(a + 2, b - 1, 3):                       # tread studs, staggered
        for x in range(a + 2 + ((y - a) // 3 % 2), b - 1, 2):
            c.dot(x, y, PLATE_LIT)
            c.dot(x, y + 1, PLATE_SEAM)
    # landing mark: an open square with corner ticks in the middle
    for x0, y0, dx, dy in ((12, 12, 1, 1), (19, 12, -1, 1), (12, 19, 1, -1), (19, 19, -1, -1)):
        c.h(min(x0, x0 + 2 * dx), max(x0, x0 + 2 * dx), y0, HAZARD)
        c.v(x0, min(y0, y0 + 2 * dy), max(y0, y0 + 2 * dy), HAZARD)
    # corner clamp lugs: 5x5 blocks that stick one pixel out past the plate, each with a bolt
    for x0, y0 in ((PAD0 - 1, PAD0 - 1), (PAD1 - 3, PAD0 - 1), (PAD0 - 1, PAD1 - 3), (PAD1 - 3, PAD1 - 3)):
        c.box(x0, y0, x0 + 4, y0 + 4, M2)
        c.h(x0, x0 + 4, y0, M3)
        c.v(x0, y0, y0 + 4, M3)
        c.h(x0, x0 + 4, y0 + 4, M0)
        c.v(x0 + 4, y0, y0 + 4, M0)
        c.dot(x0 + 2, y0 + 2, M4)                          # bolt head
        c.dot(x0 + 3, y0 + 3, M1)
    # border lamps
    for i, (x, y) in enumerate(pad_lamps()):
        if phase is not None and i % 3 == phase:
            c.dot(x, y, AMBER_HOT)
            for gx, gy in ((x - 1, y), (x + 1, y), (x, y - 1), (x, y + 1)):
                if PAD0 <= gx <= PAD1 and PAD0 <= gy <= PAD1:
                    c.tint(gx, gy, AMBER, 230)
        else:
            c.dot(x, y, AMBER_OFF)
    return c.im


def budget_display():
    """Wall panel, x 5..26, y 3..14, in the upper half of the tile like a wall sign."""
    c = Canvas()
    c.box(5, 3, 26, 14, M1)
    c.h(5, 26, 3, M3)                                      # lit top, shaded right and foot
    c.v(5, 4, 14, M2)
    c.v(26, 4, 14, M0)
    c.h(5, 26, 14, M0)
    c.dot(5, 3, M2)
    c.dot(26, 3, M1)
    c.box(7, 5, 24, 11, SCOPE_RIM)                         # the window
    c.box(8, 5, 23, 11, SCREEN_LIT)
    c.h(8, 23, 5, SCOPE_RIM)
    c.h(8, 23, 11, SCOPE_RIM)
    # a 3x5 credit sign at the left edge, rows 6..10; x 12..23 of those rows stay plain screen,
    # where the game draws the live figure as maptext
    for dy, row in enumerate(CREDIT_SIGN):
        for dx, bit in enumerate(row):
            if bit == '1':
                c.dot(8 + dx, 6 + dy, SCOPE_LINE)
    c.dot(10, 8, SCOPE_ON)                                 # the bar in the credit sign
    # under the window: a nameplate bar and a pilot lamp
    c.h(8, 15, 13, M3)
    c.dot(22, 13, PILOT_ON)
    c.dot(23, 13, SCOPE_ON)
    c.dot(6, 4, M3)                                        # mounting screws
    c.dot(25, 4, M2)
    c.v(27, 4, 14, M0, 55)                                 # soft shadow on the wall
    c.h(6, 27, 15, M0, 55)
    return c.im


def build():
    one = {'dirs': '1', 'frames': '1'}
    scroll = {'dirs': '1', 'frames': str(CONSOLE_FRAMES),
              'delay': ','.join([str(CONSOLE_DELAY)] * CONSOLE_FRAMES)}
    run = {'dirs': '1', 'frames': str(PAD_FRAMES), 'delay': ','.join([str(PAD_DELAY)] * PAD_FRAMES)}
    return [('order_console', dict(one), [console('idle')]),
            ('order_console_on', scroll, [console('on', i) for i in range(CONSOLE_FRAMES)]),
            ('order_console_ok', dict(one), [console('ok')]),
            ('cargo_pad', dict(one), [pad(None)]),
            ('cargo_pad_active', run, [pad(i) for i in range(PAD_FRAMES)]),
            ('budget_display', dict(one), [budget_display()])]


def preview(path, states, scale=6):
    """Every frame of every state on a steel, a dark hull and a white ground, with labels."""
    pad_px, label_w, head = 6, 116, 14
    cell = SIZE * scale + pad_px
    grounds = (('steel', (104, 108, 112)), ('dark hull', (52, 52, 56)), ('white', (198, 200, 196)))
    cols = max(len(images) for _, _, images in states)
    out = Image.new('RGB', (label_w + cols * cell + pad_px, head + len(states) * len(grounds) * cell + pad_px),
                    (40, 40, 44))
    draw = ImageDraw.Draw(out)
    for i in range(cols):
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
