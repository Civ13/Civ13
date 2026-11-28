#!/usr/bin/env python3
"""Draw the outdoor pigeon loft in icons/obj/pigeon_loft.dmi.

One single-direction 32x32 state, `pigeon_loft`: a small wooden dovecote on a
post, seen from the front. A shingled gable roof overhangs a plank box with two
tiers of arched entrance holes; each tier has a landing ledge (the upper one a
plank across the front, the lower one the floor board the box stands on), and
the gable has one more hole with a perch peg. Two short braces carry the floor
board on the post.

The loft is lit from the top left, has a one pixel dark outline and a soft
ground shadow falling to the lower right, like the other pole-mounted
structures. The drawing is plain pixel work with Pillow; nothing is random, so
a rerun writes the same bytes.

  python3 tests/sprites/create_pigeon_loft.py                  write the sheet
  python3 tests/sprites/create_pigeon_loft.py --check          verify the committed sheet
  python3 tests/sprites/create_pigeon_loft.py --preview <png>  also write a review sheet
"""
import re
import sys
from pathlib import Path
from PIL import Image

sys.path.insert(0, str(Path(__file__).resolve().parent))
from create_water_animation import SIZE, write_dmi  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
SHEET = ROOT / 'icons/obj/pigeon_loft.dmi'
STATES = ('pigeon_loft',)

OUTLINE = (46, 30, 20)
WOOD = [(58, 38, 24), (92, 60, 36), (112, 71, 43), (131, 86, 52), (152, 104, 66), (174, 126, 84)]
SHINGLE = [(40, 33, 29), (66, 56, 49), (87, 75, 65), (108, 94, 81), (131, 115, 99), (156, 139, 120)]
HOLE = (24, 16, 12)
HOLE_LIT = (44, 30, 21)


def noise(x, y, seed):
    n = (x * 73856093) ^ (y * 19349663) ^ (seed * 83492791)
    n = (n ^ (n >> 13)) * 1274126177 & 0xFFFFFFFF
    return ((n ^ (n >> 16)) & 0xFFFF) / 65535.0


def roof_edge(y):
    """Outer left and right x of the gable roof on row y (apex on row 1)."""
    reach = ((y - 1) * 4 + 1) // 3
    return 15 - reach, 16 + reach


def loft():
    im = Image.new('RGBA', (SIZE, SIZE))
    px = im.load()
    for y in range(SIZE):  # ground shadow
        for x in range(SIZE):
            d = ((x - 18.5) / 8.0) ** 2 + ((y - 28.8) / 2.4) ** 2
            if d <= 1.0:
                px[x, y] = (0, 0, 0, int(92 * (1.0 - 0.6 * d)))

    body = {}  # (x, y) -> colour; the rim is darkened into the outline afterwards
    keep = set()  # rim pixels that keep their own colour

    # post, with a damp foot
    for y in range(20, 30):
        for x, tone in zip(range(14, 18), (4, 4, 3, 2)):
            if noise(x, y, 5) < 0.14:
                tone -= 1
            if y >= 28:
                tone -= 1
            body[x, y] = WOOD[max(1, tone)]
    # braces from the post up to the floor board
    for x, y in ((13, 22), (13, 21), (12, 21), (12, 20), (11, 20)):
        body[x, y] = WOOD[2]
        body[31 - x, y] = WOOD[1]
        keep.update(((x, y), (31 - x, y)))

    # plank box: boards run upright, the right side falls into shade
    for y in range(9, 18):
        for x in range(8, 24):
            tone = 4 if x <= 14 else 3
            if x in (12, 16, 20):
                tone = 2  # seams between the boards
            elif x >= 22:
                tone = 2
            elif noise(x, y, 9) < 0.12:
                tone -= 1
            if y == 9:
                tone -= 1  # under the eaves
            body[x, y] = WOOD[max(1, tone)]

    # entrance holes: two tiers of two, arched
    for top in (10, 15):
        for left in (10, 19):
            for y in range(top, top + 3):
                for x in range(left, left + 3):
                    body[x, y] = HOLE
            body[left, top] = WOOD[1]
            body[left + 2, top] = WOOD[1]
            body[left + 2, top + 2] = HOLE_LIT  # light reaching the sill
    # upper landing ledge: a plank across the front, with its shadow beneath
    for x in range(7, 25):
        body[x, 13] = WOOD[5] if x <= 17 else WOOD[4]
        keep.add((x, 13))
        if 9 <= x <= 22:
            body[x, 14] = WOOD[1]
    body[7, 13] = WOOD[3]
    body[24, 13] = WOOD[2]

    # floor board and lower landing ledge
    for x in range(6, 26):
        body[x, 18] = WOOD[5] if x <= 17 else WOOD[4]
        body[x, 19] = WOOD[1]
        keep.add((x, 18))
    body[6, 18] = WOOD[3]
    body[25, 18] = WOOD[2]

    # gable: boards run across, one hole with a perch peg
    for y in range(4, 9):
        x0, x1 = roof_edge(y)
        for x in range(x0 + 3, x1 - 2):
            tone = 4 if x <= 15 else 3
            if y in (6, 8):
                tone -= 1
            body[x, y] = WOOD[tone]
    for x, y in ((15, 5), (16, 5), (15, 6), (16, 6)):
        body[x, y] = HOLE
    body[15, 7] = WOOD[5]
    body[16, 7] = WOOD[4]

    # shingled roof, lit on the left slope
    for y in range(1, 10):
        x0, x1 = roof_edge(y)
        for x in range(x0, x1 + 1):
            if x0 + 3 <= x <= x1 - 3 and y >= 4:
                continue
            left = x <= 15
            tone = 4 if left else 2
            if (left and x == x0 + 1) or (not left and x == x1 - 1):
                tone += 1  # weathered upper edge of the slope
            if (x + y * 2) % 4 == 0:
                tone -= 1  # shingle courses
            body[x, y] = SHINGLE[max(1, tone)]
    for x in range(8, 24):  # shadow line where the roof meets the box
        if (x, 9) in body and body[x, 9] in WOOD:
            body[x, 9] = WOOD[1]

    for (x, y), colour in body.items():
        rim = any((x + dx, y + dy) not in body for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)))
        if rim and (x, y) not in keep:
            lit = ((x - 1, y) not in body or (x, y - 1) not in body) and (x + 1, y) in body and (x, y + 1) in body
            colour = tuple((a + b) // 2 for a, b in zip(OUTLINE, colour)) if lit else OUTLINE
        px[x, y] = colour + (255,)
    return im


def build():
    return [('pigeon_loft', {'dirs': '1', 'frames': '1'}, [loft()])]


def check_drawing(states):
    problems = []
    for name, _, (im,) in states:
        solid = im.point(lambda v: 255 if v == 255 else 0).getchannel('A').getbbox()
        if solid[0] < 1 or solid[2] > SIZE - 1 or solid[3] > SIZE - 1:
            problems.append('%s: body touches the tile edge' % name)
        if im.getpixel((15, 29))[3] != 255:
            problems.append('%s: the post does not reach the ground' % name)
    return problems


def check_sheet(path, states):
    path = Path(path)
    if not path.exists():
        return ['%s is missing' % path]
    sheet = Image.open(path)
    text = sheet.info.get('Description', '')
    names = [line.split('"')[1] for line in text.splitlines() if line.startswith('state = ')]
    problems = []
    if names != list(STATES):
        problems.append('%s lists %s' % (path.name, names))
    sheet = sheet.convert('RGBA')
    for n, (name, _, (im,)) in enumerate(states):
        if sheet.crop((n * SIZE, 0, (n + 1) * SIZE, SIZE)).tobytes() != im.tobytes():
            problems.append('%s: committed pixels differ from the drawing' % name)
    return problems


def game_frame(path, state, frame=0):
    """One 32x32 frame of an existing game sheet, for the review backdrop."""
    sheet = Image.open(ROOT / path)
    index = 0
    for name, keys in re.findall(r'state = "(.*?)"\n((?:\t.*\n)*)', sheet.info['Description']):
        if name == state:
            break
        index += int(re.search(r'dirs = (\d+)', keys).group(1)) * int(re.search(r'frames = (\d+)', keys).group(1))
    else:
        raise SystemExit('%s has no state %s' % (path, state))
    index += frame
    cols = sheet.width // SIZE
    x, y = (index % cols) * SIZE, (index // cols) * SIZE
    return sheet.convert('RGBA').crop((x, y, x + SIZE, y + SIZE))


def write_preview(path, states, scale=6):
    """The loft on grass, snow and dirt, with a live pigeon beside it for scale."""
    path = Path(path)
    path.parent.mkdir(parents=True, exist_ok=True)
    im = states[0][2][0]
    # snow turfs name a missing "snow" state, so the game shows the sheet's default state
    grounds = (('icons/turf/floors.dmi', 'grass0'), ('icons/turf/snow.dmi', ''), ('icons/turf/floors.dmi', 'dirt'))
    pigeon = game_frame('icons/mob/animal.dmi', 'pigeon_grey', 3)
    strip = Image.new('RGBA', (SIZE * 2 * len(grounds) + SIZE, SIZE), (128, 128, 128, 255))
    for n, (sheet, state) in enumerate(grounds):
        tile = game_frame(sheet, state)
        for k in range(2):
            strip.paste(tile, ((n * 2 + k) * SIZE, 0))
        strip.alpha_composite(im, (n * 2 * SIZE, 0))
        strip.alpha_composite(pigeon, (n * 2 * SIZE + SIZE - 4, 0))
    strip.alpha_composite(im, (len(grounds) * 2 * SIZE, 0))
    big = strip.resize((strip.width * scale, strip.height * scale), Image.NEAREST)
    out = Image.new('RGBA', (big.width, big.height + SIZE), (128, 128, 128, 255))
    out.paste(big, (0, 0))
    out.paste(strip, (0, big.height))  # the same strip at 1x, as seen in game
    out.save(path)


def main(argv):
    states = build()
    problems = check_drawing(states)
    if '--check' in argv:
        problems += check_sheet(SHEET, states)
    for problem in problems:
        print('pigeon_loft: ' + problem, file=sys.stderr)
    if problems:
        return 1
    if '--check' not in argv:
        write_dmi(SHEET, states)
        print('wrote %s' % SHEET.relative_to(ROOT))
    if '--preview' in argv:
        write_preview(argv[argv.index('--preview') + 1], states)
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
