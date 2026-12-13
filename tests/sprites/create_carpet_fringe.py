#!/usr/bin/env python3
"""Draw the wool fringe for the patterned carpets in icons/turf/flooring/carpet.dmi.

Adds one four-direction 32x32 state per carpet colour:

  <colour>_fringe  tassels along one side of the tile (SOUTH, NORTH, EAST, WEST)

The game lays it over the "<colour>_edges" border band on the two short ends of
a carpet run (code/modules/1713/carpet_trim.dm). The band's outer six pixels are
woven stripes; the fringe covers only the outer three, so the inner stripes and
the patterned part of the band stay visible. Each tassel is two pixels wide with
a two pixel gap: a knot against the carpet, then a strand that ends two or three
pixels out, so the tips are ragged. The gaps are a soft dark shadow, which makes
the strands read as loose wool lying past the weave on any floor. The wool is
undyed cream, a little greyer and darker on the white carpet so it stands out
against the white band. Plain pixel work with Pillow; nothing is random.

Every other state in the sheet is kept pixel for pixel; a rerun replaces the
fringe states and never adds them twice.

  python3 tests/sprites/create_carpet_fringe.py                  write the sheet
  python3 tests/sprites/create_carpet_fringe.py --check          verify the committed sheet
  python3 tests/sprites/create_carpet_fringe.py --preview <dir>  also write preview.png (3x) and preview-1x.png
"""
import sys
from pathlib import Path
from PIL import Image

sys.path.insert(0, str(Path(__file__).resolve().parent))
from create_water_animation import SIZE, write_dmi  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
SHEET = ROOT / 'icons/turf/flooring/carpet.dmi'
BASES = ('carpet', 'bcarpet', 'blucarpet', 'turcarpet', 'sblucarpet', 'gaycarpet',
         'purcarpet', 'oracarpet', 'wcarpet')
SUFFIX = '_fringe'
SOUTH, NORTH, EAST, WEST = 1, 2, 4, 8
DIRS4 = (SOUTH, NORTH, EAST, WEST)
DIRS8 = DIRS4 + (SOUTH | EAST, SOUTH | WEST, NORTH | EAST, NORTH | WEST)
STEP = {SOUTH: (0, 1), NORTH: (0, -1), EAST: (1, 0), WEST: (-1, 0)}

# wool tones: knot, strand lit, strand shaded, tip
CREAM = ((150, 128, 92), (244, 236, 210), (214, 200, 164), (190, 174, 136))
# the white carpet's band is white and black, so its wool is a darker oatmeal
OATMEAL = ((112, 96, 72), (226, 208, 168), (192, 172, 130), (164, 144, 104))
WOOL = {'wcarpet': OATMEAL}
GAP = ((20, 14, 8, 150), (20, 14, 8, 105), (20, 14, 8, 60))  # shadow between strands, fading out
CORD = (96, 78, 52)  # the knotted cord between strands
DEPTH = 4
PERIOD = 2  # one pixel of strand, one of gap; sixteen strands to a tile


def fringe_south(base):
    """The fringe along the bottom of the tile; the other sides are turns of it."""
    knot, lit, shaded, tip = WOOL.get(base, CREAM)
    im = Image.new('RGBA', (SIZE, SIZE))
    top = SIZE - DEPTH
    for x in range(SIZE):
        strand = x // PERIOD
        if x % PERIOD == 0:
            body = lit if strand % 4 != 3 else shaded
            reach = DEPTH - (1 if strand % 3 == 1 else 0)  # every third strand is a pixel shorter
            im.putpixel((x, top), knot + (255,))
            for row in range(1, DEPTH):
                if row >= reach:
                    im.putpixel((x, top + row), GAP[-1])
                elif row == reach - 1:
                    im.putpixel((x, top + row), (shaded if body == lit else tip) + (255,))
                else:
                    im.putpixel((x, top + row), body + (255,))
        else:
            # the knot row is a solid cord; below it the gaps are shadow, fading outward
            im.putpixel((x, top), CORD + (255,))
            for row in range(1, DEPTH):
                im.putpixel((x, top + row), GAP[row - 1])
    return im


def fringe_frames(base):
    south = fringe_south(base)
    return [south,
            south.transpose(Image.FLIP_TOP_BOTTOM),      # NORTH
            south.transpose(Image.ROTATE_90),            # EAST: bottom edge turns to the right
            south.transpose(Image.ROTATE_270)]           # WEST


def read_states(path):
    """Returns [(name, keys, frames)] in sheet order."""
    sheet = Image.open(path)
    text = sheet.info['Description']
    sheet = sheet.convert('RGBA')
    cols = sheet.width // SIZE
    states, index = [], 0
    for line in text.splitlines():
        line = line.strip()
        if line.startswith('state = '):
            states.append([line.split('"')[1], {}, []])
        elif states and ' = ' in line:
            key, value = line.split(' = ', 1)
            states[-1][1][key] = value
    for state in states:
        count = int(state[1]['dirs']) * int(state[1].get('frames', 1))
        for _ in range(count):
            x, y = (index % cols) * SIZE, (index // cols) * SIZE
            state[2].append(sheet.crop((x, y, x + SIZE, y + SIZE)))
            index += 1
    return [tuple(state) for state in states]


def clean(im):
    """Pixel bytes with the colour of fully transparent pixels ignored."""
    raw = im.convert('RGBA').tobytes()
    return b''.join(raw[i:i + 4] if raw[i + 3] else b'\0\0\0\0' for i in range(0, len(raw), 4))


def rebuild(states):
    kept = [s for s in states if not s[0].endswith(SUFFIX)]
    made = [(base + SUFFIX, {'dirs': '4', 'frames': '1'}, fringe_frames(base)) for base in BASES]
    return kept + made


def same(a, b):
    return len(a) == len(b) and all(
        x[0] == y[0] and x[1] == y[1] and len(x[2]) == len(y[2])
        and all(clean(p) == clean(q) for p, q in zip(x[2], y[2])) for x, y in zip(a, b))


# --- preview: the overlay rules of carpet_trim.dm -------------------------------------

def run_span(cells, x, y, d):
    n, (dx, dy) = 0, STEP[d]
    while (x + dx * (n + 1), y + dy * (n + 1)) in cells:
        n += 1
    return n


def draw_run(out, table, base, cells, ox, oy):
    def frame(state, d):
        return table[state][DIRS8.index(d)]
    for (x, y) in sorted(cells):
        tile = Image.new('RGBA', (SIZE, SIZE))
        tile.alpha_composite(table[base][0])
        opened = 0
        for d in DIRS4:
            if (x + STEP[d][0], y + STEP[d][1]) not in cells:
                opened |= d
        for d in DIRS4:
            if opened & d:
                tile.alpha_composite(frame(base + '_edges', d))
        for d in DIRS8[4:]:
            sides = d & opened
            diagonal = (x + (1 if d & EAST else -1), y + (1 if d & SOUTH else -1))
            if sides == d:
                tile.alpha_composite(frame(base + '_edges', d))
            elif not sides and diagonal not in cells:
                tile.alpha_composite(frame(base + '_corners', d))
        row = 1 + run_span(cells, x, y, EAST) + run_span(cells, x, y, WEST)
        column = 1 + run_span(cells, x, y, NORTH) + run_span(cells, x, y, SOUTH)
        fringe = opened & ((EAST | WEST) if row >= column else (NORTH | SOUTH))
        for d in DIRS4:
            if fringe & d:
                tile.alpha_composite(frame(base + SUFFIX, d))
        out.alpha_composite(tile, (ox + x * SIZE, oy + y * SIZE))


def block(w, h, x0=0, y0=0):
    return {(x0 + x, y0 + y) for x in range(w) for y in range(h)}


def floor(width, height):
    """Plain planks, so the fringe shadow is judged on a real-looking floor."""
    im = Image.new('RGBA', (width, height))
    for y in range(height):
        for x in range(width):
            board = y // 8
            seam = y % 8 == 7 or (x + board * 13) % 32 == 0
            tone = (104, 76, 50) if seam else ((142, 106, 70) if board % 2 else (134, 100, 66))
            im.putpixel((x, y), tone + (255,))
    return im


def preview(states, folder):
    table = {name: frames for name, _, frames in states}
    pad = 12
    column = 4 * SIZE + pad + 2 * SIZE + pad
    out = floor(pad + 5 * column, 2 * (5 * SIZE + pad))
    ell = block(4, 2, 0, 3) | block(2, 3, 2, 0)   # an L: inner corner, both fringe axes
    ell2 = block(5, 2, 0, 0) | block(2, 3, 0, 2)
    slots = [(base, None) for base in BASES] + [('carpet', ell)]
    for i, (base, shape) in enumerate(slots):
        ox, oy = pad + (i % 5) * column, pad + (i // 5) * (5 * SIZE + pad)
        if shape:
            draw_run(out, table, base, shape, ox, oy)
            continue
        draw_run(out, table, base, block(4, 3), ox, oy + SIZE)
        draw_run(out, table, base, block(2, 5), ox + 4 * SIZE + pad, oy)
    wide = Image.new('RGBA', (out.width, out.height + 5 * SIZE + pad))
    wide.alpha_composite(floor(wide.width, wide.height))
    wide.alpha_composite(out)
    draw_run(wide, table, 'bcarpet', ell2, pad, out.height + 0)
    draw_run(wide, table, 'wcarpet', ell2, pad + 6 * SIZE, out.height + 0)
    draw_run(wide, table, 'turcarpet', block(1, 1), pad + 12 * SIZE, out.height + SIZE)
    draw_run(wide, table, 'blucarpet', block(3, 1), pad + 14 * SIZE, out.height + SIZE)
    draw_run(wide, table, 'gaycarpet', block(1, 3), pad + 18 * SIZE, out.height)
    folder = Path(str(folder))
    folder.mkdir(parents=True, exist_ok=True)
    wide.convert('RGB').save(folder / 'preview-1x.png')
    wide.resize((wide.width * 3, wide.height * 3), Image.NEAREST).convert('RGB').save(folder / 'preview.png')


def main(argv):
    states = read_states(SHEET)
    wanted = rebuild(states)
    if '--check' in argv:
        if not same(states, wanted):
            print('carpet.dmi fringe states are out of date; rerun create_carpet_fringe.py')
            return 1
        print('carpet.dmi fringe states match (%d states)' % len(states))
        return 0
    if not same(states, wanted):
        write_dmi(SHEET, wanted)
        back = read_states(SHEET)
        if not same(back, wanted):
            print('carpet.dmi did not read back as written')
            return 1
    if '--preview' in argv:
        preview(read_states(SHEET), argv[argv.index('--preview') + 1])
    print('carpet.dmi: %d states, %d fringe' % (len(wanted), len(BASES)))
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
