#!/usr/bin/env python3
"""Draw the offshore survey kit in icons/obj/offshore_survey_kit.dmi.

One single-direction 32x32 state, `offshore_survey_kit`: an open wooden
instrument case of the early oil years. The raised lid carries a steel core
sampler tube and a brass extension rod under leather straps beside a brass
depth gauge; the box holds a coiled hemp sounding line that runs over the rim
to a lead sounding weight standing beside the case.

The kit is lit from the top left, has a one pixel dark outline and a soft
ground shadow. The drawing is plain pixel work with Pillow; nothing is random,
so a rerun writes the same bytes.

  python3 tests/sprites/create_offshore_survey_kit.py                  write the sheet
  python3 tests/sprites/create_offshore_survey_kit.py --check          verify the committed sheet
  python3 tests/sprites/create_offshore_survey_kit.py --preview <png>  also write an 8x review sheet
"""
import sys
from pathlib import Path
from PIL import Image

sys.path.insert(0, str(Path(__file__).resolve().parent))
from create_water_animation import SIZE, write_dmi  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
SHEET = ROOT / 'icons/obj/offshore_survey_kit.dmi'
STATE = 'offshore_survey_kit'
LIGHT_GROUND = (196, 178, 140)   # dry sand
DARK_GROUND = (58, 44, 34)       # wet deck planking

OUTLINE = (22, 18, 18)
WOOD = [(58, 38, 24), (92, 60, 36), (112, 71, 43), (131, 86, 52), (152, 104, 66), (174, 126, 84)]
STEEL = [(26, 27, 30), (56, 58, 63), (78, 81, 87), (112, 116, 123), (150, 155, 162), (196, 201, 207)]
LEAD = [(38, 42, 50), (62, 68, 78), (84, 91, 102), (108, 116, 128), (136, 144, 156), (170, 177, 188)]
BRASS = [(96, 70, 22), (140, 104, 34), (172, 132, 44), (200, 162, 60), (224, 192, 88), (244, 222, 132)]
ROPE = [(104, 82, 48), (140, 114, 70), (170, 144, 94), (198, 174, 122), (220, 200, 152), (236, 222, 184)]
FELT = [(24, 36, 30), (34, 50, 41), (44, 64, 52)]
LEATHER = (74, 44, 26)
HOLLOW = (34, 23, 16)
DIAL = (236, 230, 208)
DIAL_SHADE = (204, 196, 170)
NEEDLE = (176, 44, 36)


def rect(px, x0, y0, x1, y1, colour):
    for y in range(y0, y1 + 1):
        for x in range(x0, x1 + 1):
            px[x, y] = colour + (255,)


def dot(px, colour, *points):
    for x, y in points:
        px[x, y] = colour + (255,)


def shadow(im, cx, cy, rx, ry, strength=88):
    px = im.load()
    for y in range(SIZE):
        for x in range(SIZE):
            d = ((x - cx) / rx) ** 2 + ((y - cy) / ry) ** 2
            if d <= 1.0:
                px[x, y] = (0, 0, 0, int(strength * (1.0 - 0.6 * d)))


def lid(px):
    """Raised lid, x 3-22, y 4-13: a wooden frame round a felt lining."""
    rect(px, 3, 4, 22, 13, WOOD[3])
    rect(px, 3, 4, 22, 4, WOOD[5])       # lit top edge
    rect(px, 3, 5, 3, 13, WOOD[4])       # lit left stile
    rect(px, 22, 5, 22, 13, WOOD[1])     # shaded right stile
    rect(px, 4, 5, 21, 13, FELT[1])
    rect(px, 4, 5, 21, 5, FELT[0])       # shadow under the frame
    rect(px, 4, 6, 4, 13, FELT[2])
    # steel core sampler tube
    rect(px, 5, 7, 12, 7, STEEL[5])
    rect(px, 5, 8, 12, 8, STEEL[3])
    rect(px, 5, 9, 12, 9, STEEL[1])
    dot(px, STEEL[4], (6, 7), (7, 7))
    rect(px, 5, 7, 5, 9, STEEL[0])       # open cutting end
    dot(px, STEEL[2], (5, 8))
    rect(px, 12, 7, 12, 9, STEEL[2])     # driving cap
    # brass extension rod
    rect(px, 5, 11, 12, 11, BRASS[4])
    rect(px, 5, 12, 12, 12, BRASS[1])
    dot(px, BRASS[5], (6, 11))
    dot(px, BRASS[0], (12, 12), (5, 12))
    # leather straps over both
    for x in (7, 10):
        rect(px, x, 6, x, 12, LEATHER)
        dot(px, BRASS[3], (x, 10))       # buckle
    # brass depth gauge, centre (17, 9)
    for y in range(5, 14):
        for x in range(13, 22):
            d = ((x - 17) ** 2 + (y - 9) ** 2) ** 0.5
            if d <= 3.3:
                lit = (x - 17) + (y - 9) < 0
                px[x, y] = (BRASS[4] if lit else BRASS[1]) + (255,)
            if d <= 2.3:
                px[x, y] = (DIAL if (x - 17) + (y - 9) <= 0 else DIAL_SHADE) + (255,)
    dot(px, BRASS[5], (15, 6), (14, 7))
    dot(px, BRASS[0], (19, 12), (20, 11))
    dot(px, NEEDLE, (17, 9), (18, 8), (19, 7))
    dot(px, OUTLINE, (16, 10))           # needle hub


def box(px):
    """Open box: hinge line y 14, hollow y 15-19, front face y 20-28."""
    rect(px, 3, 14, 22, 14, WOOD[0])                 # hinge shadow
    dot(px, STEEL[3], (6, 14), (7, 14), (18, 14), (19, 14))
    rect(px, 3, 15, 22, 19, HOLLOW)
    rect(px, 3, 15, 3, 19, WOOD[4])                  # side rims
    rect(px, 22, 15, 22, 19, WOOD[2])
    # coiled sounding line, seen from above: two turns round a dark eye
    rect(px, 6, 15, 15, 15, ROPE[5])                 # outer turn, far side
    rect(px, 6, 19, 15, 19, ROPE[2])                 # outer turn, near side
    dot(px, ROPE[4], (4, 16), (5, 16), (4, 17))
    dot(px, ROPE[3], (4, 18), (5, 18), (16, 16), (17, 16), (17, 17))
    dot(px, ROPE[2], (16, 18), (17, 18))
    rect(px, 7, 16, 14, 16, ROPE[4])                 # inner turn
    rect(px, 7, 18, 14, 18, ROPE[2])
    dot(px, ROPE[3], (6, 17), (7, 17), (14, 17), (15, 17))
    dot(px, ROPE[0], (6, 16), (15, 16), (5, 17), (16, 17), (6, 18), (15, 18))  # lay between the turns
    dot(px, ROPE[1], (9, 15), (12, 15), (8, 19), (11, 19), (14, 19), (10, 16), (13, 16), (9, 18), (12, 18))  # strand twist
    # front face
    rect(px, 3, 20, 22, 28, WOOD[3])
    rect(px, 3, 20, 22, 20, WOOD[5])                 # lit front rim
    rect(px, 3, 21, 22, 21, WOOD[4])
    rect(px, 3, 24, 22, 24, WOOD[1])                 # plank seam
    rect(px, 3, 25, 22, 25, WOOD[4])
    rect(px, 3, 28, 22, 28, WOOD[1])
    rect(px, 19, 21, 22, 28, WOOD[2])                # shaded right end
    rect(px, 19, 24, 22, 24, WOOD[0])
    rect(px, 19, 20, 22, 20, WOOD[4])
    dot(px, WOOD[2], (6, 22), (7, 22), (15, 23), (16, 23), (8, 26), (9, 26), (14, 27))  # grain
    # steel corner plates
    for x0, hi, lo in ((3, STEEL[4], STEEL[2]), (21, STEEL[3], STEEL[1])):
        rect(px, x0, 20, x0 + 1, 22, hi)
        rect(px, x0, 26, x0 + 1, 28, hi)
        dot(px, lo, (x0 + 1, 22), (x0, 22), (x0, 28), (x0 + 1, 28))
        dot(px, STEEL[0], (x0, 21) if x0 == 3 else (x0 + 1, 21), (x0, 27) if x0 == 3 else (x0 + 1, 27))  # rivets
    # brass latch
    rect(px, 12, 20, 13, 22, BRASS[3])
    dot(px, BRASS[5], (12, 20))
    dot(px, BRASS[0], (13, 22), (12, 22))
    # leather carrying handle
    rect(px, 9, 26, 16, 26, LEATHER)
    dot(px, LEATHER, (9, 25), (16, 25))
    dot(px, BRASS[3], (9, 25), (16, 25))
    dot(px, OUTLINE, (10, 27), (11, 27), (12, 27), (13, 27), (14, 27), (15, 27))


def weight(px):
    """Lead sounding weight standing right of the case, x 26-29, y 17-28."""
    shape = {17: (27, 28), 18: (27, 28), 19: (27, 28), 20: (26, 29), 21: (26, 29), 22: (26, 29),
             23: (26, 29), 24: (26, 29), 25: (26, 29), 26: (26, 29), 27: (26, 29), 28: (27, 28)}
    for y, (x0, x1) in shape.items():
        for x in range(x0, x1 + 1):
            tone = {26: 4, 27: 5, 28: 3, 29: 1}[x]
            if x1 - x0 == 1:
                tone = 4 if x == 27 else 2
            if y >= 27:
                tone -= 1
            px[x, y] = LEAD[tone] + (255,)
    dot(px, LEAD[2], (27, 20), (26, 20))             # shoulder under the neck
    dot(px, LEAD[0], (27, 17), (28, 17))             # eye for the line
    dot(px, LEAD[2], (27, 24), (28, 24))             # stamped fathom band
    dot(px, LEAD[1], (29, 24))


def add_outline(im):
    px = im.load()
    solid = {(x, y) for y in range(SIZE) for x in range(SIZE) if px[x, y][3] == 255}
    for x, y in solid:
        for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            p = (x + dx, y + dy)
            if p not in solid and 0 <= p[0] < SIZE and 0 <= p[1] < SIZE:
                px[p] = OUTLINE + (255,)


def draw():
    body = Image.new('RGBA', (SIZE, SIZE))
    px = body.load()
    lid(px)
    box(px)
    weight(px)
    add_outline(body)
    # the sounding line leaves the coil, crosses the rim and drops to the lead
    dot(px, ROPE[4], (18, 15), (19, 15), (20, 15), (21, 15))
    dot(px, ROPE[3], (22, 15), (23, 15), (24, 15), (25, 14), (26, 14), (27, 15))
    dot(px, ROPE[2], (27, 16), (28, 15))
    for p in ((24, 14), (25, 13), (26, 13), (27, 14), (28, 14), (29, 15), (29, 16), (26, 15),
              (25, 15), (24, 16), (26, 16)):
        if px[p][3] == 0:
            px[p] = OUTLINE + (255,)
    im = Image.new('RGBA', (SIZE, SIZE))
    shadow(im, 17.0, 29.4, 14.0, 2.0)
    im.alpha_composite(body)
    return im


def build():
    return [(STATE, {'dirs': '1', 'frames': '1'}, [draw()])]


def check_drawing(states):
    problems = []
    for name, _, (im,) in states:
        used = sum(1 for a in im.getchannel('A').tobytes() if a == 255)
        if im.size != (SIZE, SIZE) or not 300 <= used <= 700:
            problems.append('%s: covers %d pixels' % (name, used))
    return problems


def check_sheet(path, states):
    path = Path(path)
    if not path.exists():
        return ['%s is missing' % path]
    sheet = Image.open(path)
    text = sheet.info.get('Description', '')
    names = [line.split('"')[1] for line in text.splitlines() if line.startswith('state = ')]
    problems = []
    if names != [STATE]:
        problems.append('%s lists %s' % (path.name, names))
    sheet = sheet.convert('RGBA')
    for n, (name, _, (im,)) in enumerate(states):
        if sheet.crop((n * SIZE, 0, (n + 1) * SIZE, SIZE)).tobytes() != im.tobytes():
            problems.append('%s: committed pixels differ from the drawing' % name)
    return problems


def write_preview(path, states, scale=8):
    """The state on a light and a dark ground, side by side."""
    path = Path(path)
    path.parent.mkdir(parents=True, exist_ok=True)
    im = states[0][2][0]
    pad = 4
    cell = SIZE + 2 * pad
    strip = Image.new('RGBA', (cell * 2, cell), LIGHT_GROUND + (255,))
    strip.paste(DARK_GROUND + (255,), (cell, 0, cell * 2, cell))
    for n in range(2):
        strip.alpha_composite(im, (n * cell + pad, pad))
    strip.convert('RGB').resize((strip.width * scale, strip.height * scale), Image.NEAREST).save(path)


def option(name):
    return sys.argv[sys.argv.index(name) + 1] if name in sys.argv else None


def main():
    states = build()
    problems = check_drawing(states)
    if '--check' in sys.argv:
        problems += check_sheet(option('--sheet') or SHEET, states)
        for line in problems:
            print(line)
        print('offshore survey kit: %s' % ('FAILED' if problems else 'ok'))
        return 1 if problems else 0
    if problems:
        print('\n'.join(problems))
        return 1
    write_dmi(option('--out') or SHEET, states)
    if option('--preview'):
        write_preview(option('--preview'), states)
    return 0


if __name__ == '__main__':
    sys.exit(main())
