#!/usr/bin/env python3
"""Draw the prospector's kit in icons/obj/prospector_kit.dmi.

One single-direction 32x32 state, `prospector_kit`: the field roll of a
steam-age oil prospector. An unrolled canvas tool roll, its spare end still
rolled up at the right, carries a short T-handled hand auger (iron rod, twisted
bit, wooden cross handle), two corked glass sample jars - one of crude, one of
oil sand - and a leather-bound field notebook, all held down by one buckled
leather strap. The auger's handle and bit stick out past the canvas.

The kit is lit from the top left, has a one pixel dark outline and a soft
ground shadow. The drawing is plain pixel work with Pillow; nothing is random,
so a rerun writes the same bytes.

  python3 tests/sprites/create_prospector_kit.py                  write the sheet
  python3 tests/sprites/create_prospector_kit.py --check          verify the committed sheet
  python3 tests/sprites/create_prospector_kit.py --preview <png>  also write an 8x review sheet
"""
import sys
from pathlib import Path
from PIL import Image

sys.path.insert(0, str(Path(__file__).resolve().parent))
from create_water_animation import SIZE, write_dmi  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
SHEET = ROOT / 'icons/obj/prospector_kit.dmi'
STATE = 'prospector_kit'
LIGHT_GROUND = (196, 178, 140)   # dry sand
DARK_GROUND = (58, 44, 34)       # dark soil

OUTLINE = (22, 18, 18)
WOOD = [(58, 38, 24), (92, 60, 36), (112, 71, 43), (131, 86, 52), (152, 104, 66), (174, 126, 84)]
IRON = [(26, 27, 30), (56, 58, 63), (78, 81, 87), (112, 116, 123), (150, 155, 162), (196, 201, 207)]
BRASS = [(96, 70, 22), (140, 104, 34), (172, 132, 44), (200, 162, 60), (224, 192, 88), (244, 222, 132)]
CANVAS = [(96, 84, 60), (128, 114, 82), (156, 141, 104), (178, 163, 124), (198, 184, 146), (218, 206, 170)]
LEATHER = [(48, 28, 18), (74, 44, 26), (100, 62, 36), (128, 82, 48)]
COVER = [(60, 22, 20), (88, 32, 28), (114, 44, 36), (140, 60, 48)]
GLASS = [(96, 128, 128), (140, 172, 168), (180, 208, 202), (226, 240, 236)]
CORK = [(120, 86, 50), (164, 124, 78), (196, 158, 106)]
CRUDE = [(20, 16, 14), (44, 34, 26)]
SAND = [(120, 88, 40), (160, 122, 58)]
PAPER = [(204, 196, 170), (236, 230, 208)]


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


def roll(px):
    """Canvas roll: flat sheet x 2-25, y 10-26, rolled-up end x 26-29."""
    rect(px, 2, 10, 25, 26, CANVAS[3])
    rect(px, 2, 10, 25, 10, CANVAS[5])               # lit top hem
    rect(px, 2, 11, 2, 26, CANVAS[4])                # lit left hem
    rect(px, 2, 26, 25, 26, CANVAS[1])               # shaded bottom hem
    for x in range(4, 25, 2):                        # hem stitching
        dot(px, CANVAS[2], (x, 11), (x, 25))
    dot(px, CANVAS[2], (11, 14), (12, 14), (18, 22), (14, 23), (9, 21), (22, 13))  # weave flecks
    # rolled-up spare end, a cylinder lying top to bottom
    rect(px, 26, 9, 29, 27, CANVAS[3])
    rect(px, 26, 9, 26, 27, CANVAS[1])               # crease where the roll meets the sheet
    rect(px, 27, 9, 27, 27, CANVAS[5])
    rect(px, 28, 9, 28, 27, CANVAS[4])
    rect(px, 29, 9, 29, 27, CANVAS[1])
    dot(px, CANVAS[2], (27, 9), (28, 9), (28, 27), (27, 27))
    for y in (12, 23):                               # leather ties round the roll
        rect(px, 26, y, 29, y, LEATHER[1])
        dot(px, LEATHER[3], (27, y))
        dot(px, LEATHER[0], (29, y))


def auger(px):
    """T-handled hand auger: handle x 2-10 y 3-5, rod x 5-6, bit y 19-30."""
    # cast shadow on the canvas
    rect(px, 7, 10, 7, 26, CANVAS[1])
    # iron rod
    rect(px, 5, 6, 5, 18, IRON[4])
    rect(px, 6, 6, 6, 18, IRON[2])
    dot(px, IRON[5], (5, 8), (5, 9), (5, 13))
    # eye / collar under the handle
    rect(px, 4, 6, 7, 6, IRON[3])
    dot(px, IRON[5], (4, 6))
    dot(px, IRON[1], (7, 6))
    # twisted bit: flights step out left and right down the shank
    rect(px, 5, 19, 6, 29, IRON[2])
    for n, y in enumerate(range(19, 29, 2)):
        if n % 2 == 0:
            dot(px, IRON[5], (4, y), (5, y))
            dot(px, IRON[4], (6, y))
            dot(px, IRON[1], (5, y + 1), (6, y + 1), (7, y + 1))
        else:
            dot(px, IRON[5], (5, y))
            dot(px, IRON[4], (6, y), (7, y))
            dot(px, IRON[1], (4, y + 1), (5, y + 1), (6, y + 1))
    dot(px, IRON[4], (5, 29))
    dot(px, IRON[1], (6, 29))
    # wooden cross handle
    rect(px, 2, 3, 10, 5, WOOD[3])
    rect(px, 2, 3, 10, 3, WOOD[5])
    rect(px, 2, 5, 10, 5, WOOD[1])
    dot(px, WOOD[4], (2, 4), (3, 4))
    dot(px, WOOD[2], (10, 4), (9, 4), (7, 4))
    dot(px, WOOD[1], (10, 3))
    dot(px, IRON[3], (5, 4), (6, 4))                 # rod end peened through the handle
    dot(px, IRON[5], (5, 4))


def jar(px, x, fill, level):
    """Corked glass jar four pixels wide at x, standing y 12-24."""
    rect(px, x + 4, 15, x + 4, 24, CANVAS[1])        # cast shadow
    rect(px, x + 1, 12, x + 2, 13, CORK[1])
    dot(px, CORK[2], (x + 1, 12))
    dot(px, CORK[0], (x + 2, 13))
    rect(px, x + 1, 14, x + 2, 14, GLASS[1])         # neck
    rect(px, x, 15, x + 3, 24, GLASS[2])
    rect(px, x, 15, x, 24, GLASS[3])                 # lit side
    rect(px, x + 3, 15, x + 3, 24, GLASS[0])         # shaded side
    dot(px, GLASS[3], (x + 1, 15), (x + 1, 16))
    dot(px, GLASS[1], (x, 15), (x + 3, 15))          # shoulders
    rect(px, x, level, x + 3, 24, fill[1])
    rect(px, x + 2, level, x + 3, 24, fill[0])
    rect(px, x, 24, x + 3, 24, fill[0])
    dot(px, GLASS[2], (x, level + 1), (x, level + 2))  # glint through the sample


def notebook(px):
    """Leather-bound field notebook, x 19-24, y 12-24."""
    rect(px, 25, 13, 25, 25, CANVAS[1])              # cast shadow
    rect(px, 19, 25, 24, 25, CANVAS[1])
    rect(px, 19, 12, 24, 24, COVER[2])
    rect(px, 19, 12, 19, 24, COVER[0])               # spine
    rect(px, 20, 12, 24, 12, COVER[3])
    rect(px, 24, 13, 24, 23, PAPER[1])               # fore-edge of the pages
    dot(px, PAPER[0], (24, 14), (24, 16), (24, 20), (24, 22))
    rect(px, 20, 24, 24, 24, PAPER[0])               # tail edge
    dot(px, COVER[1], (20, 24))
    rect(px, 21, 20, 22, 21, PAPER[1])               # pasted label
    dot(px, PAPER[0], (22, 21))
    rect(px, 20, 23, 23, 23, COVER[1])               # shaded foot of the cover
    dot(px, BRASS[3], (23, 13))                      # corner stud
    dot(px, COVER[1], (20, 14), (20, 15), (22, 15))


def strap(px):
    """One leather strap across everything, buckled between auger and jars."""
    rect(px, 2, 17, 25, 18, LEATHER[2])
    rect(px, 2, 17, 25, 17, LEATHER[3])
    rect(px, 2, 18, 25, 18, LEATHER[1])
    for x in (2, 3, 4, 8, 9, 14):                    # shadow under the strap, on bare canvas only
        dot(px, CANVAS[1], (x, 19))
    dot(px, LEATHER[0], (3, 18), (14, 18), (25, 18)) # stitched-down points
    rect(px, 8, 16, 9, 19, BRASS[3])                 # buckle
    dot(px, BRASS[5], (8, 16))
    dot(px, BRASS[1], (9, 19), (8, 19))
    dot(px, LEATHER[0], (8, 17), (8, 18))
    dot(px, BRASS[4], (9, 17))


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
    roll(px)
    auger(px)
    jar(px, 10, CRUDE, 20)
    jar(px, 15, SAND, 21)
    notebook(px)
    strap(px)
    add_outline(body)
    im = Image.new('RGBA', (SIZE, SIZE))
    shadow(im, 16.0, 28.6, 15.0, 2.2)
    im.alpha_composite(body)
    return im


def build():
    return [(STATE, {'dirs': '1', 'frames': '1'}, [draw()])]


def check_drawing(states):
    problems = []
    for name, _, (im,) in states:
        used = sum(1 for a in im.getchannel('A').tobytes() if a == 255)
        if im.size != (SIZE, SIZE) or not 300 <= used <= 800:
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
        print('prospector kit: %s' % ('FAILED' if problems else 'ok'))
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
