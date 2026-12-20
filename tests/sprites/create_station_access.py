#!/usr/bin/env python3
"""Draw the station ID badge, door card reader and ID console in icons/obj/structures/station_access.dmi.

All 32x32, single direction.

  id_badge         1 frame   item: a plastic ID card (12x8) with a photo, a chip, two lines of
                             print and a white stripe along the bottom; the body stays neutral grey
  id_badge_stripe  1 frame   overlay: only the stripe pixels of id_badge, pure white, for the
                             game to tint per department with `color`
  reader           1 frame   overlay for a door tile: a 5x7 wall card reader in the upper right
                             corner, dark body, card slot, amber idle lamp
  reader_deny      2 frames  the same reader, lamp red then dark (delay 3)
  reader_ok        1 frame   the same reader, lamp green
  id_console       2 frames  a desk terminal on a stand: screen with a list of names and a badge
                             outline, card slot beside it, cursor blinking (delay 8)

The reader lamp sits at a different height for each meaning (amber middle, red top, green
bottom), so the state never rests on colour alone.

Colours are the aluminium greys of icons/obj/structures/ils.dmi and the scope greens of
radar_station.dmi (tests/sprites/create_ils_sprites.py, create_radar_station.py). Plain pixel
work with Pillow; nothing is random, so a rerun gives the same sheet.

  python3 tests/sprites/create_station_access.py                  write the sheet
  python3 tests/sprites/create_station_access.py --check          verify the committed sheet
  python3 tests/sprites/create_station_access.py --preview <png>  also write a labelled 6x review sheet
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
SHEET = ROOT / 'icons/obj/structures/station_access.dmi'
DENY_FRAMES, DENY_DELAY = 2, 3
CONSOLE_FRAMES, CONSOLE_DELAY = 2, 8

WHITE = (255, 255, 255)
CARD, CARD_LIT, CARD_EDGE = (206, 210, 214), (232, 235, 238), (120, 126, 132)
PHOTO_BACK, PHOTO_FACE, PHOTO_COAT = (96, 108, 122), (214, 178, 150), (58, 66, 78)
CHIP, CHIP_DARK = (222, 200, 70), (150, 128, 44)
AMBER, AMBER_HOT, AMBER_OFF = (232, 170, 64), (255, 232, 170), (92, 70, 36)
SCREEN_LIT = (20, 58, 40)

# the card: x 10..21, y 12..19; its stripe is the two rows above the bottom edge
CARD_X0, CARD_Y0, CARD_X1, CARD_Y1 = 10, 12, 21, 19
STRIPE = [(x, y) for y in (17, 18) for x in range(CARD_X0 + 1, CARD_X1)]


def badge():
    c = Canvas()
    c.box(CARD_X0, CARD_Y0, CARD_X1, CARD_Y1, CARD)
    c.h(CARD_X0 + 1, CARD_X1 - 1, CARD_Y0, CARD_LIT)       # lit top edge
    c.v(CARD_X0, CARD_Y0 + 1, CARD_Y1 - 1, CARD_LIT)
    c.v(CARD_X1, CARD_Y0 + 1, CARD_Y1 - 1, CARD_EDGE)      # shaded right edge and foot
    c.h(CARD_X0 + 1, CARD_X1 - 1, CARD_Y1, CARD_EDGE)
    for x, y in ((CARD_X0, CARD_Y0), (CARD_X1, CARD_Y0), (CARD_X0, CARD_Y1), (CARD_X1, CARD_Y1)):
        c.dot(x, y, CARD_EDGE, 150)                        # rounded corners
    c.box(11, 13, 13, 15, PHOTO_BACK)                      # the photo: a head over shoulders
    c.dot(12, 14, PHOTO_FACE)
    c.h(11, 13, 15, PHOTO_COAT)
    c.h(15, 16, 13, CARD_EDGE)                             # two lines of print
    c.h(15, 17, 15, CARD_EDGE)
    c.box(19, 13, 20, 15, CHIP)                            # the chip
    c.dot(20, 15, CHIP_DARK)
    c.dot(19, 14, CHIP_DARK)
    for x, y in STRIPE:
        c.dot(x, y, WHITE)
    c.shadow(CARD_X0 + 1, CARD_X1, CARD_Y1 + 1, 60)
    return c.im


def badge_stripe():
    c = Canvas()
    for x, y in STRIPE:
        c.dot(x, y, WHITE)
    return c.im


# lamp name -> (row, off, on, hot); the lamp is the two pixels x 28..29 of that row
READER_LAMPS = {'red': (3, LAMP_OFF, LAMP_ON, LAMP_HOT),
                'amber': (4, AMBER_OFF, AMBER, AMBER_HOT),
                'green': (5, PILOT_OFF, PILOT_ON, SCOPE_HOT)}


def reader(lit):
    """Wall card reader, x 26..30, y 2..8; lit names the lamp that is on, or None."""
    c = Canvas()
    c.box(26, 2, 30, 8, M1)
    c.h(26, 30, 2, M2)                                     # lit top, shaded right and foot
    c.v(30, 3, 8, M0)
    c.h(26, 30, 8, M0)
    c.dot(26, 2, M1)
    c.v(27, 3, 5, M0)                                      # lamp window
    c.box(28, 3, 29, 5, M0)
    for name, (y, off, on, hot) in READER_LAMPS.items():
        if name != lit:
            continue
        c.h(28, 29, y, on)
        c.dot(28, y, hot)
        c.tint(27, y, on, 120)
        if y > 3:
            c.tint(28, y - 1, on, 60)
        if y < 5:
            c.tint(29, y + 1, on, 60)
    if lit is None:
        c.h(28, 29, 3, LAMP_OFF)                           # the red lamp between flashes
    c.h(27, 29, 7, SCOPE_RIM)                              # card slot with a bright lip over it
    c.h(27, 29, 6, M3)
    c.v(31, 3, 8, M0, 55)                                  # soft shadow on the wall
    c.h(27, 30, 9, M0, 55)
    return c.im


def console(cursor):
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
    c.box(7, 7, 20, 16, SCREEN_LIT)
    c.h(8, 12, 8, SCOPE_LINE)                              # heading, then the list of names
    for y, x1 in ((10, 11), (12, 13), (14, 10)):
        c.dot(8, y, SCOPE_LINE)                            # bullet
        c.h(10, x1 + 2, y, SCOPE_ON)
    c.h(10, 12, 12, SCOPE_LINE)                            # the picked name is brighter
    if cursor:
        c.dot(15, 12, SCOPE_HOT)                   # cursor after the picked name
    c.h(17, 20, 13, SCOPE_ON)                              # badge outline, 4x4, lower right of the screen
    c.h(17, 20, 16, SCOPE_ON)
    c.v(17, 13, 16, SCOPE_ON)
    c.v(20, 13, 16, SCOPE_ON)
    c.dot(18, 14, SCOPE_LINE)                              # its photo
    c.dot(19, 15, SCOPE_LINE)                              # its stripe
    c.dot(18, 15, SCOPE_LINE)
    # card slot and lamp to the right of the screen
    c.box(23, 7, 25, 11, M2)
    c.h(23, 25, 9, SCOPE_RIM)                              # the slot
    c.h(23, 25, 8, M4)                                     # its lip
    c.h(23, 24, 10, CARD_LIT)                              # a card edge showing in the slot
    c.box(23, 14, 24, 15, PILOT_ON)                        # power lamp
    c.dot(23, 14, SCOPE_HOT)
    c.tint(25, 14, PILOT_ON, 90)
    c.tint(25, 15, PILOT_ON, 90)
    c.dot(25, 17, M1)                                      # screw
    c.shadow(9, 23, 31, 60)
    return c.im


def build():
    one = {'dirs': '1', 'frames': '1'}
    deny = {'dirs': '1', 'frames': str(DENY_FRAMES), 'delay': ','.join([str(DENY_DELAY)] * DENY_FRAMES)}
    blink = {'dirs': '1', 'frames': str(CONSOLE_FRAMES),
             'delay': ','.join([str(CONSOLE_DELAY)] * CONSOLE_FRAMES)}
    return [('id_badge', dict(one), [badge()]),
            ('id_badge_stripe', dict(one), [badge_stripe()]),
            ('reader', dict(one), [reader('amber')]),
            ('reader_deny', deny, [reader('red'), reader(None)]),
            ('reader_ok', dict(one), [reader('green')]),
            ('id_console', blink, [console(i == 0) for i in range(CONSOLE_FRAMES)])]


def tinted_badges(states):
    """Preview only: id_badge with id_badge_stripe multiplied by a department colour, as `color` does."""
    by_name = {name: images for name, _, images in states}
    out = []
    for colour in ((200, 60, 50), (60, 110, 210), (230, 190, 50), (70, 170, 90)):
        im = by_name['id_badge'][0].copy()
        stripe = by_name['id_badge_stripe'][0]
        tint = Image.new('RGBA', (SIZE, SIZE), colour + (255,))
        im.paste(tint, (0, 0), stripe.getchannel('A'))
        out.append(im)
    return out


def preview(path, states, scale=6):
    """Every frame of every state on a steel wall, a dark hull wall and a white wall, with labels."""
    pad, label_w, head = 6, 104, 14
    cell = SIZE * scale + pad
    grounds = (('steel wall', (104, 108, 112)), ('dark wall', (52, 52, 56)), ('white wall', (198, 200, 196)))
    rows = list(states) + [('stripe tinted', {'delay': 'preview only'}, tinted_badges(states))]
    cols = max(len(images) for _, _, images in rows)
    out = Image.new('RGB', (label_w + cols * cell + pad, head + len(rows) * len(grounds) * cell + pad),
                    (40, 40, 44))
    draw = ImageDraw.Draw(out)
    for i in range(cols):
        draw.text((label_w + i * cell + 4, 2), 'frame %d' % (i + 1), fill=(230, 230, 230))
    row = 0
    for name, keys, images in rows:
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
