#!/usr/bin/env python3
"""Draw the seismic survey set in icons/obj/seismic_survey_set.dmi.

One single-direction 32x32 state, `seismic_survey_set`: the field outfit of a
1920s-1940s oil geophysicist. A wooden carrying case with brass corners and a
leather handle has its front open on the recorder: a paper-wrapped drum with
two inked squiggly traces between brass end plates, and under it a small
galvanometer dial, a knob and a cable terminal. A coil of black rubber cable
leans against the case's right foot, two spike geophones are planted behind
the coil and a third lies on the ground in front of the case.

The set is lit from the top left, has a one pixel dark outline and a soft
ground shadow. The drawing is plain pixel work with Pillow; nothing is random,
so a rerun writes the same bytes.

  python3 tests/sprites/create_seismic_survey_set.py                  write the sheet
  python3 tests/sprites/create_seismic_survey_set.py --check          verify the committed sheet
  python3 tests/sprites/create_seismic_survey_set.py --out <dmi>      write the sheet somewhere else
  python3 tests/sprites/create_seismic_survey_set.py --preview <png>  also write an 8x review sheet
"""
import sys
from pathlib import Path
from PIL import Image

sys.path.insert(0, str(Path(__file__).resolve().parent))
from create_water_animation import SIZE, write_dmi  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
SHEET = ROOT / 'icons/obj/seismic_survey_set.dmi'
STATE = 'seismic_survey_set'
LIGHT_GROUND = (196, 178, 140)   # dry sand
DARK_GROUND = (58, 44, 34)       # dark soil

OUTLINE = (22, 18, 18)
WOOD = [(58, 38, 24), (92, 60, 36), (112, 71, 43), (131, 86, 52), (152, 104, 66), (174, 126, 84)]
IRON = [(26, 27, 30), (56, 58, 63), (78, 81, 87), (112, 116, 123), (150, 155, 162), (196, 201, 207)]
BRASS = [(96, 70, 22), (140, 104, 34), (172, 132, 44), (200, 162, 60), (224, 192, 88), (244, 222, 132)]
LEATHER = [(48, 28, 18), (74, 44, 26), (100, 62, 36), (128, 82, 48)]
PAPER = [(168, 160, 136), (204, 196, 170), (236, 230, 208), (250, 247, 232)]
INK = [(34, 40, 74), (150, 44, 36)]
RUBBER = [(18, 18, 20), (36, 36, 40), (58, 58, 64), (92, 92, 100)]
PAINT = [(44, 56, 40), (66, 82, 56), (92, 110, 74), (124, 142, 100)]   # geophone cans, drab green
INSIDE = [(24, 20, 20), (40, 32, 28)]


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


def case(px):
    """Wooden carrying case, x 2-20: top y 6-8, front y 9-26, handle y 3-5."""
    # leather handle on two brass lugs
    rect(px, 8, 3, 14, 3, LEATHER[3])
    dot(px, LEATHER[2], (7, 4), (15, 4), (14, 3))
    dot(px, LEATHER[1], (7, 5), (15, 5))
    dot(px, LEATHER[3], (7, 4), (8, 3))
    # top face, seen from slightly above
    rect(px, 2, 6, 20, 8, WOOD[4])
    rect(px, 2, 6, 20, 6, WOOD[5])
    rect(px, 2, 8, 20, 8, WOOD[3])
    dot(px, WOOD[3], (5, 7), (6, 7), (12, 7), (13, 7), (14, 7), (18, 7))   # grain
    dot(px, BRASS[3], (7, 6), (15, 6))                                     # handle lugs
    dot(px, BRASS[1], (7, 7), (15, 7))
    # front face
    rect(px, 2, 9, 20, 26, WOOD[3])
    rect(px, 2, 9, 2, 26, WOOD[4])                   # lit left edge
    rect(px, 20, 9, 20, 26, WOOD[1])                 # shaded right edge
    rect(px, 2, 26, 20, 26, WOOD[1])                 # shaded foot
    rect(px, 3, 9, 19, 9, WOOD[2])                   # shadow under the lid lip
    dot(px, WOOD[2], (3, 15), (3, 16), (3, 22), (19, 13), (19, 14), (19, 23))
    # brass corner plates
    for x, y, sx, sy in ((2, 6, 1, 1), (20, 6, -1, 1), (2, 26, 1, -1), (20, 26, -1, -1)):
        dot(px, BRASS[3], (x, y), (x + sx, y), (x, y + sy))
    dot(px, BRASS[5], (2, 6))
    dot(px, BRASS[1], (20, 26), (19, 26), (20, 25), (20, 7))


def recorder(px):
    """Recorder drum in the open front, x 4-18, y 10-19, and controls y 21-24."""
    rect(px, 4, 10, 18, 19, INSIDE[0])               # the dark opening
    rect(px, 4, 10, 18, 10, INSIDE[1])
    # paper wrapped round the drum, a cylinder lying left to right
    rect(px, 6, 11, 16, 18, PAPER[2])
    rect(px, 6, 11, 16, 11, PAPER[1])
    rect(px, 6, 12, 16, 12, PAPER[3])                # highlight along the top of the drum
    rect(px, 6, 17, 16, 17, PAPER[1])
    rect(px, 6, 18, 16, 18, PAPER[0])
    # two inked traces, quiet at the ends and kicking in the middle
    dot(px, INK[0], (6, 13), (7, 13), (8, 13), (9, 12), (10, 14), (11, 13),
        (12, 13), (13, 12), (14, 13), (15, 13), (16, 13))
    dot(px, INK[0], (6, 16), (7, 16), (8, 16), (9, 16), (10, 15), (11, 17),
        (12, 15), (13, 16), (14, 16), (15, 16), (16, 16))
    # brass end plates carrying the drum
    rect(px, 5, 11, 5, 18, BRASS[3])
    rect(px, 17, 11, 17, 18, BRASS[2])
    dot(px, BRASS[5], (5, 11), (5, 12))
    dot(px, BRASS[1], (5, 18), (17, 17), (17, 18))
    dot(px, IRON[1], (5, 15), (17, 15))              # axle ends
    dot(px, BRASS[4], (17, 11))
    # control strip under the opening
    rect(px, 4, 21, 18, 24, WOOD[2])
    rect(px, 4, 21, 18, 21, WOOD[1])
    # galvanometer dial
    rect(px, 5, 22, 8, 24, PAPER[2])
    dot(px, PAPER[3], (5, 22), (6, 22))
    dot(px, PAPER[0], (8, 24), (7, 24))
    dot(px, INK[1], (6, 24), (7, 23))                # needle
    # knob
    rect(px, 11, 22, 12, 23, IRON[1])
    dot(px, IRON[4], (11, 22))
    dot(px, IRON[0], (12, 23))
    # cable terminals
    dot(px, BRASS[4], (15, 22), (17, 22))
    dot(px, BRASS[1], (15, 23), (17, 23))


def geophone_planted(px, x, y):
    """Spike geophone standing on its spike: can x..x+3, y..y+4, spike below."""
    rect(px, x, y + 1, x + 3, y + 4, PAINT[1])
    rect(px, x, y + 1, x, y + 4, PAINT[3])           # lit side
    rect(px, x + 1, y + 1, x + 1, y + 4, PAINT[2])
    rect(px, x + 3, y + 1, x + 3, y + 4, PAINT[0])   # shaded side
    rect(px, x, y + 4, x + 3, y + 4, PAINT[0])
    dot(px, PAINT[2], (x, y + 4))
    rect(px, x, y, x + 3, y, IRON[3])                # cap
    dot(px, IRON[5], (x, y), (x + 1, y))
    dot(px, IRON[1], (x + 3, y))
    dot(px, BRASS[4], (x + 2, y))                    # terminal on the cap
    rect(px, x + 1, y + 5, x + 2, y + 6, IRON[3])    # spike shoulder
    dot(px, IRON[5], (x + 1, y + 5))
    dot(px, IRON[1], (x + 2, y + 6))
    rect(px, x + 1, y + 7, x + 1, y + 9, IRON[4])    # spike
    dot(px, IRON[2], (x + 1, y + 9))


def geophone_lying(px):
    """Third geophone on its side in front of the case, x 3-13, y 28-30."""
    rect(px, 4, 28, 8, 30, PAINT[1])
    rect(px, 4, 28, 8, 28, PAINT[3])
    rect(px, 4, 30, 8, 30, PAINT[0])
    rect(px, 3, 28, 3, 30, IRON[3])                  # cap
    dot(px, IRON[5], (3, 28))
    dot(px, IRON[1], (3, 30))
    dot(px, PAINT[2], (5, 29), (6, 29))
    rect(px, 9, 28, 10, 30, IRON[3])                 # spike shoulder
    dot(px, IRON[5], (9, 28), (10, 28))
    dot(px, IRON[1], (9, 30), (10, 30))
    rect(px, 11, 29, 14, 29, IRON[4])                # spike
    dot(px, IRON[5], (11, 29))
    dot(px, IRON[2], (14, 29))


def coil(px):
    """Coil of rubber cable leaning on the case's right foot, x 17-30, y 18-29."""
    cx, cy, rx, ry = 23.5, 23.5, 6.6, 5.6
    for y in range(17, 30):
        for x in range(16, 31):
            d = ((x - cx) / rx) ** 2 + ((y - cy) / ry) ** 2
            hole = ((x - cx) / (rx - 3.4)) ** 2 + ((y - cy) / (ry - 3.4)) ** 2
            if d <= 1.0 and hole > 1.0:
                # lit from the top left: bright on the upper left of the ring
                side = (x - cx) / rx + (y - cy) / ry
                shade = 3 if side < -0.75 else 2 if side < -0.1 else 1 if side < 0.8 else 0
                px[x, y] = RUBBER[shade] + (255,)
    # turns of cable: a dark groove round the middle of the ring
    for y in range(17, 30):
        for x in range(16, 31):
            mid = ((x - cx) / (rx - 1.7)) ** 2 + ((y - cy) / (ry - 1.7)) ** 2
            if 0.86 <= mid <= 1.14 and (x + y) % 5 != 0:
                px[x, y] = RUBBER[0] + (255,)
    dot(px, RUBBER[3], (19, 20), (20, 19), (18, 22))
    # a binding of friction tape, and the lead running up to the case terminal
    dot(px, PAPER[1], (23, 27), (23, 28))
    dot(px, PAPER[0], (23, 29), (24, 27))
    dot(px, RUBBER[1], (18, 21), (17, 22))
    dot(px, RUBBER[2], (17, 23))
    dot(px, BRASS[4], (17, 22))                      # plugged-in lead end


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
    geophone_planted(px, 23, 8)
    geophone_planted(px, 27, 10)
    case(px)
    recorder(px)
    coil(px)
    geophone_lying(px)
    add_outline(body)
    im = Image.new('RGBA', (SIZE, SIZE))
    shadow(im, 16.5, 29.4, 15.0, 2.2)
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
        problems += check_sheet(option('--sheet') or option('--out') or SHEET, states)
        for line in problems:
            print(line)
        print('seismic survey set: %s' % ('FAILED' if problems else 'ok'))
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
