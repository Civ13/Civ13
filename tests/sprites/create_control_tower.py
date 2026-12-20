#!/usr/bin/env python3
"""Draw the control tower console in icons/obj/structures/control_tower.dmi.

One 32x32 tile, single direction. A grey steel controller's desk seen from the
front: a hooded back panel with a wide scope and a rack of paper flight
strips, a sloped desk with a row of keys and a desk microphone, on two
pedestals.

  tower_off  1 frame   no power: dark scope, dull lamps
  tower_on   4 frames  the scope glows with a runway, two blips that creep
                       along their tracks and a blinking call lamp

tower_on uses delay 5 a frame, so a loop takes 2 s.

Colours are the aluminium greys of icons/obj/structures/ils.dmi and the scope
greens of radar_station.dmi (tests/sprites/create_ils_sprites.py,
create_radar_station.py). Plain pixel work with Pillow; nothing is random, so
a rerun gives the same sheet.

  python3 tests/sprites/create_control_tower.py                  write the sheet
  python3 tests/sprites/create_control_tower.py --check          verify the committed sheet
  python3 tests/sprites/create_control_tower.py --preview <png>  also write a labelled 4x review sheet
"""
import sys
from pathlib import Path
from PIL import Image, ImageDraw

sys.path.insert(0, str(Path(__file__).resolve().parent))
from create_water_animation import SIZE, read_dmi, write_dmi  # noqa: E402
from create_ils_sprites import Canvas, lamp, M0, M1, M2, M3, M4, M5  # noqa: E402
from create_radar_station import SCOPE_OFF, SCOPE_RIM, SCOPE_ON, SCOPE_LINE, SCOPE_HOT, same  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
SHEET = ROOT / 'icons/obj/structures/control_tower.dmi'
FRAMES, DELAY = 4, 5

STRIP, STRIP_DIM, STRIP_INK = (226, 214, 160), (150, 144, 112), (92, 84, 60)
KEY_AMBER, KEY_GREEN, KEY_DULL = (232, 170, 64), (110, 214, 120), (70, 74, 78)
DESK_TOP, DESK_FRONT, DESK_SHADE = M4, M3, M2
RUNWAY = (214, 222, 226)


def scope(c, step):
    """Wide scope, 13x9, top left corner at (3, 6): runway, two blips, their tracks."""
    x, y = 3, 6
    c.box(x, y, x + 12, y + 8, SCOPE_RIM)
    c.box(x + 1, y + 1, x + 11, y + 7, SCOPE_OFF if step is None else (20, 58, 40))
    if step is None:
        c.dot(x + 2, y + 2, (52, 70, 58))
        c.dot(x + 3, y + 2, (44, 60, 50))
        return
    c.h(x + 5, x + 8, y + 5, RUNWAY)                     # the runway
    c.dot(x + 4, y + 5, SCOPE_ON)
    # a blip flying in from the left along the runway's line
    bx = x + 1 + step
    for t in range(1, 3):
        if bx - t > x:
            c.dot(bx - t, y + 5, SCOPE_ON)
    c.dot(bx, y + 5, SCOPE_HOT)
    # a second blip crossing the top right corner, with its track
    cx, cy = x + 11 - step, y + 1 + (step + 1) // 2
    c.dot(cx + 1, cy - (1 if step % 2 else 0), SCOPE_ON)
    c.dot(cx, cy, SCOPE_LINE)
    c.dot(x + 2, y + 7, SCOPE_ON)                        # scale tick
    c.dot(x + 3, y + 7, SCOPE_ON)
    for gx in range(x + 1, x + 12):                      # glow on the hood above
        c.tint(gx, y - 1, SCOPE_LINE, 40)


def strips(c, powered):
    """Rack of three paper flight strips to the right of the scope."""
    x, y = 18, 6
    c.box(x, y, x + 10, y + 8, M1)
    c.v(x, y, y + 8, M0)
    c.v(x + 10, y, y + 8, M0)
    for i, sy in enumerate((y + 1, y + 4, y + 7)):
        paper = STRIP if powered else STRIP_DIM
        c.h(x + 1, x + 9, sy, paper)
        c.h(x + 2, x + 4, sy, STRIP_INK)
        c.dot(x + 7 - i, sy, STRIP_INK)
    c.h(x + 1, x + 9, y + 2, M0)
    c.h(x + 1, x + 9, y + 5, M0)


def desk(c, step):
    powered = step is not None
    # hooded back panel
    c.h(2, 29, 3, M5)
    c.box(1, 4, 30, 15, M3)
    c.h(1, 30, 4, M4)
    c.v(1, 4, 15, M4)
    c.v(30, 4, 15, M1)
    c.h(1, 30, 15, M1)
    c.dot(1, 3, M2)
    c.dot(30, 3, M2)
    scope(c, step)
    strips(c, powered)
    # sloped desk: a lit top edge, a row of keys, a call lamp
    c.h(0, 31, 16, DESK_TOP)
    c.box(0, 17, 31, 20, DESK_FRONT)
    c.h(0, 31, 21, M1)
    for i, kx in enumerate(range(3, 17, 2)):
        lit = powered and (i + (step or 0)) % 4 == 0
        c.dot(kx, 18, (KEY_AMBER if i % 3 else KEY_GREEN) if lit else KEY_DULL)
        c.dot(kx, 19, M1)
    lamp(c, 19, 18, powered and step % 2 == 0)
    # desk microphone on a short stalk
    c.v(26, 13, 17, M0)
    c.box(25, 11, 27, 13, M1)
    c.dot(26, 12, M4)
    c.h(24, 28, 18, M0)
    c.h(25, 27, 17, M1)
    # two pedestals and the knee hole between them
    c.box(1, 22, 10, 29, DESK_SHADE)
    c.box(21, 22, 30, 29, DESK_SHADE)
    c.v(1, 22, 29, M3)
    c.v(21, 22, 29, M3)
    c.v(10, 22, 29, M1)
    c.v(30, 22, 29, M1)
    for py in (24, 27):                                  # drawer lines and pulls
        c.h(2, 9, py, M1)
        c.h(22, 29, py, M1)
        c.dot(5, py - 1, M5)
        c.dot(6, py - 1, M5)
        c.dot(25, py - 1, M5)
        c.dot(26, py - 1, M5)
    c.box(11, 22, 20, 23, M1)                            # the desk's underside
    c.h(11, 20, 24, M0, 150)
    # outline at the foot
    c.h(1, 10, 30, M0)
    c.h(21, 30, 30, M0)
    c.shadow(0, 31, 31, 60)
    c.shadow(11, 20, 30, 50)
    return c.im


def frame(step):
    return desk(Canvas(), step)


def build():
    keys = {'dirs': '1', 'frames': str(FRAMES), 'delay': ','.join([str(DELAY)] * FRAMES)}
    return [('tower_off', {'dirs': '1', 'frames': '1'}, [frame(None)]),
            ('tower_on', dict(keys), [frame(i) for i in range(FRAMES)])]


def preview(path, states, scale=6):
    """Every frame of every state on grass, a dark floor and a wooden floor, with labels."""
    pad, label_w, head = 6, 84, 14
    cell = SIZE * scale + pad
    grounds = (('grass', (92, 112, 70)), ('dark floor', (52, 52, 56)), ('wood', (128, 96, 62)))
    out = Image.new('RGB', (label_w + FRAMES * cell + pad, head + len(states) * len(grounds) * cell + pad),
                    (40, 40, 44))
    draw = ImageDraw.Draw(out)
    for i in range(FRAMES):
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
