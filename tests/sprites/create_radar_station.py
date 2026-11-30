#!/usr/bin/env python3
"""Draw the 1940s early-warning radar set in icons/obj/structures/radar_station.dmi.

One 32x32 tile, single direction. A tapered lattice mast carries a rectangular
"bedspring" dipole array (rows of bright dipoles in front of a mesh reflector);
an olive operator cabinet with a round scope and a warning lamp stands at its foot.

  radar_off    1 frame   no power: the array rests facing the viewer, dark scope
  radar_on     8 frames  the array turns once per loop (45 degrees a frame, shown
                         by its width foreshortening and by its front and back
                         faces), the scope glows green with a turning sweep line
  radar_alert  8 frames  radar_on with the red cabinet lamp blinking

Animated states use delay 2 a frame, so one turn takes 1.6 s.

Colours are the aluminium greys and olive greens of icons/obj/structures/ils.dmi
(tests/sprites/create_ils_sprites.py). The drawing is plain pixel work with
Pillow; nothing is random, so a rerun gives the same sheet.

  python3 tests/sprites/create_radar_station.py                  write the sheet
  python3 tests/sprites/create_radar_station.py --check          verify the committed sheet
  python3 tests/sprites/create_radar_station.py --preview <png>  also write a labelled 4x review sheet
  python3 tests/sprites/create_radar_station.py --mock <png>     also write it on game turfs at 1x and 4x
"""
import math
import sys
from pathlib import Path
from PIL import Image, ImageDraw

sys.path.insert(0, str(Path(__file__).resolve().parent))
from create_water_animation import SIZE, read_dmi, write_dmi  # noqa: E402
from create_ils_sprites import (Canvas, lamp, M0, M1, M2, M3, M4, M5,  # noqa: E402
                                O0, O1, O2, O3, O4)

ROOT = Path(__file__).resolve().parents[2]
SHEET = ROOT / 'icons/obj/structures/radar_station.dmi'
FRAMES, DELAY = 8, 2

SCOPE_OFF, SCOPE_RIM = (26, 40, 32), (20, 22, 22)
SCOPE_ON, SCOPE_LINE, SCOPE_HOT = (38, 120, 62), (120, 240, 110), (214, 255, 200)
KNOB = (222, 200, 70)

CX = 11            # mast and array centre line
HALF = 11          # half width of the array seen square on
TOP, BOTTOM = 1, 11  # array rows
DIPOLE_ROWS = (3, 5, 7, 9)


def mast(c):
    """Tapered four-legged lattice tower, 11 wide at the feet and 3 at the head."""
    y0, y1 = 12, 28
    for y in range(y0, y1 + 1):
        k = (y - y0) / float(y1 - y0)
        left, right = CX - 1 - round(4 * k), CX + 1 + round(4 * k)
        c.dot(left, y, M4)
        c.dot(right, y, M2)
        if y in (16, 20, 24, 28):       # horizontal girts
            c.h(left + 1, right - 1, y, M3)
    for ya, yb in ((16, 20), (20, 24), (24, 28)):  # cross bracing in each bay
        ka, kb = (ya - y0) / 16.0, (yb - y0) / 16.0
        la, ra = CX - 1 - round(4 * ka), CX + 1 + round(4 * ka)
        lb, rb = CX - 1 - round(4 * kb), CX + 1 + round(4 * kb)
        c.line(la + 1, ya + 1, rb - 1, yb - 1, M1)
        c.line(ra - 1, ya + 1, lb + 1, yb - 1, M2)
    c.v(CX, 12, 15, M1)                 # drive shaft up to the turning head
    c.h(CX - 6, CX - 4, 29, M0)         # feet
    c.h(CX + 4, CX + 6, 29, M0)
    c.box(CX - 2, 12, CX + 2, 13, M2)   # turning head
    c.h(CX - 2, CX + 2, 12, M4)
    c.h(CX - 2, CX + 2, 14, M0)


def array(c, step):
    """The bedspring array turned by step * 45 degrees; step 0 faces the viewer."""
    angle = step * math.pi / 4
    cos, sin = math.cos(angle), math.sin(angle)
    hw = int(round(HALF * abs(cos)))
    front = cos > 0.01
    if hw < 2:
        # edge on: the frame is a thin post with the dipoles standing off one side
        side = 1 if sin > 0 else -1
        c.v(CX - 1, TOP, BOTTOM, M0)
        c.v(CX, TOP, BOTTOM, M3)
        c.v(CX + 1, TOP, BOTTOM, M0)
        c.dot(CX, TOP, M4)
        for y in DIPOLE_ROWS:
            c.dot(CX + side, y, M2)
            c.dot(CX + 2 * side, y, M5)
            c.dot(CX - side, y, M1)
        return
    # which end of the array is nearer the viewer: it is lit and a pixel taller
    near = 0 if abs(sin) < 0.01 else (1 if (sin > 0) == front else -1)
    for sx in range(-hw, hw + 1):
        u = sx * HALF / float(hw)            # position across the flat array
        t = sx * near / float(hw)            # 1 at the near end, -1 at the far end
        top = TOP + (1 if t < -0.45 else 0)
        bottom = BOTTOM - (1 if t < -0.45 else 0)
        x = CX + sx
        edge = abs(sx) == hw
        post = edge or abs(abs(u) - 5.5) < (0.55 if hw > 8 else 0.75) or abs(u) < 0.5
        for y in range(top, bottom + 1):
            rim = y in (top, bottom)
            if front:
                if edge or rim:
                    colour = M1 if (rim and y == bottom) else M3
                    if edge and t > 0.5:
                        colour = M4
                elif post:
                    colour = M0
                elif y in DIPOLE_ROWS:
                    colour = M4 if t > -0.2 else M3
                else:
                    colour = M2 if (sx + y) % 2 == 0 else M1
            else:
                if edge or rim:
                    colour = M0 if (rim and y == bottom) else M1
                    if edge and t > 0.5:
                        colour = M3
                elif post:
                    colour = M3
                elif y == 6:
                    colour = M3                  # horizontal back girder
                else:
                    colour = M1 if (sx + y) % 2 == 0 else M0
            c.dot(x, y, colour)
    if not front:
        # the back shows the hub and the yoke that carries the frame
        c.box(CX - 1, 5, CX + 1, 7, O2)
        c.h(CX - 1, CX + 1, 5, O4)
        c.h(CX - 1, CX + 1, 8, O0)
        c.v(CX, 9, 11, M4)


def scope(c, x, y, step):
    """5x5 round cathode ray tube with its top left corner at (x, y)."""
    for dy in range(5):
        for dx in range(5):
            if (dx in (0, 4)) and (dy in (0, 4)):
                continue
            rim = dx in (0, 4) or dy in (0, 4)
            c.dot(x + dx, y + dy, SCOPE_RIM if rim else (SCOPE_OFF if step is None else SCOPE_ON))
    if step is None:
        c.dot(x + 1, y + 1, (52, 70, 58))   # dull glint on the dead glass
        return
    ox, oy = ((1, 0), (1, 1), (0, 1), (-1, 1), (-1, 0), (-1, -1), (0, -1), (1, -1))[step]
    c.dot(x + 2, y + 2, SCOPE_LINE)
    c.dot(x + 2 + ox, y + 2 + oy, SCOPE_HOT)  # sweep line turns with the array
    for gx, gy in ((x + 2, y - 1), (x + 2, y + 5), (x - 1, y + 2), (x + 5, y + 2),
                   (x + 1, y - 1), (x + 3, y - 1), (x - 1, y + 1), (x - 1, y + 3),
                   (x + 5, y + 1), (x + 5, y + 3), (x + 1, y + 5), (x + 3, y + 5)):
        c.tint(gx, gy, SCOPE_LINE, 70)


def cabinet(c, step, lamp_on):
    """Olive operator console, 12 wide: sloped desk top, scope, lamp, knobs, louvres."""
    x, y = 19, 15
    c.h(x + 1, x + 10, y, O4)                 # lit top edge
    c.box(x, y + 1, x + 11, y + 13, O2)
    c.v(x, y + 1, y + 13, O3)
    c.v(x + 11, y + 1, y + 13, O1)
    c.h(x, x + 11, y + 9, O0)                 # desk ledge
    c.h(x, x + 11, y + 8, O4)
    c.box(x + 1, y + 10, x + 10, y + 13, O1)  # shaded plinth under the desk
    for vy in (y + 11, y + 13):               # louvres
        c.h(x + 2, x + 6, vy, O0)
    c.dot(x + 8, y + 11, M0)                  # cable socket
    c.dot(x + 9, y + 11, M0)
    # outline
    c.v(x - 1, y + 1, y + 13, O0)
    c.v(x + 12, y + 1, y + 13, O0)
    c.h(x - 1, x + 12, y + 14, O0)
    c.dot(x, y, O0)
    c.dot(x + 11, y, O0)
    scope(c, x + 1, y + 2, step)
    lamp(c, x + 8, y + 2, lamp_on)
    c.dot(x + 7, y + 6, KNOB)                 # tuning knobs
    c.dot(x + 9, y + 6, M4)
    # feeder cable along the ground to the mast
    c.h(CX + 7, x - 2, 29, M0)


def frame(step, powered, lamp_on):
    c = Canvas()
    mast(c)
    array(c, step)
    cabinet(c, step if powered else None, lamp_on)
    c.shadow(CX - 6, CX + 8, 30)
    c.shadow(19, 31, 30, 60)
    c.shadow(CX - 4, 31, 31, 40)
    return c.im


def build():
    keys = {'dirs': '1', 'frames': str(FRAMES), 'delay': ','.join([str(DELAY)] * FRAMES)}
    return [('radar_off', {'dirs': '1', 'frames': '1'}, [frame(0, False, False)]),
            ('radar_on', dict(keys), [frame(i, True, False) for i in range(FRAMES)]),
            ('radar_alert', dict(keys), [frame(i, True, i % 4 < 2) for i in range(FRAMES)])]


def same(a, b):
    return len(a) == len(b) and all(
        x[0] == y[0] and x[1] == y[1] and [i.tobytes() for i in x[2]] == [i.tobytes() for i in y[2]]
        for x, y in zip(a, b))


def preview(path, states, scale=4):
    """Every frame of every state at 4x on grass and on a dark floor, with labels."""
    pad, label_w, head = 6, 84, 14
    cell = SIZE * scale + pad
    grounds = (('grass', (92, 112, 70)), ('dark floor', (52, 52, 56)))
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


def mock(path, states):
    """The set on real game turfs (3x2 tiles of grass and of dark floor) at 1x and 4x."""
    turfs = {name: images[0] for name, _, images in read_dmi(ROOT / 'icons/turf/floors.dmi')}
    picks = [next(s[2] for s in states if s[0] == n)
             for n in ('radar_off', 'radar_on', 'radar_alert')]
    shown = (picks[0][0], picks[1][3], picks[2][1])
    scenes = []
    for turf in ('grass0', 'dark'):
        scene = Image.new('RGBA', (SIZE * 3, SIZE * 2))
        for ty in range(2):
            for tx in range(3):
                scene.alpha_composite(turfs[turf].convert('RGBA'), (tx * SIZE, ty * SIZE))
        for i, im in enumerate(shown):
            scene.alpha_composite(im, (i * SIZE, SIZE // 2))
        scenes.append(scene)
    pad = 8
    w, h = SIZE * 3, SIZE * 2
    out = Image.new('RGB', (pad * 3 + w + w * 4, 14 + pad * 3 + h * 8), (40, 40, 44))
    draw = ImageDraw.Draw(out)
    draw.text((pad, 2), '1x', fill=(230, 230, 230))
    draw.text((pad * 2 + w, 2), '4x: radar_off, radar_on, radar_alert', fill=(230, 230, 230))
    for i, scene in enumerate(scenes):
        y = 14 + pad + i * (h * 4 + pad)
        out.paste(scene.convert('RGB'), (pad, y))
        out.paste(scene.resize((w * 4, h * 4), Image.NEAREST).convert('RGB'), (pad * 2 + w, y))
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
    if '--mock' in argv:
        mock(argv[argv.index('--mock') + 1], states)


if __name__ == '__main__':
    main(sys.argv[1:])
