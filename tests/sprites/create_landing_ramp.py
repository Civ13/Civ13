#!/usr/bin/env python3
"""The bow ramp of a steel landing craft, for the modular steel boats.

A ship frame draws each of its walls as an overlay "[prefix][wall_type]" from
icons/obj/vehicles/vehicleparts_boats.dmi in the wall's direction (see
code/modules/1713/machinery/modular_vehicles/ships/frame_icons.dm): the NORTH
picture of a state is a wall on the north edge of the tile, and so on. Steel
frames use the prefix "M". This script owns two such states:

  Mboat_ramp       4 dirs, 1 frame. The ramp raised and latched: a heavy
                   steel plate standing on the edge, its deck face ribbed with
                   three anti-slip cleats, a lifting eye in each top corner, a
                   parting line at each end where it meets the hull, and three
                   hinge barrels with their pins along the foot.
  Mboat_ramp_open  4 dirs, 1 frame. The ramp lowered: the hinge barrels on
                   the edge line and the plate lying flat beside them as a low
                   ribbed strip, 8px deep instead of the wall's 17, so the
                   deck shows through and the edge reads as open.

Both are drawn pixel by pixel in the greys of Mboat_port0 and Mboat_floor1
(Pillow only, no external or generated artwork). The north picture is drawn;
south is its mirror and east and west its quarter turns, the way the Mboat_port
walls are laid out.

Every other state in the sheet is carried through untouched: its metadata
lines are kept as they are and its frames are copied pixel for pixel. Eight
more frames no longer fit the 15x15 sheet, so the frames are laid out again
on a wider sheet; OTHER_STATES_SHA256 pins the names, metadata and pixels of
all the other states, and the script refuses to write (and --check fails) if
they would differ. Rerunning replaces the two states in place.

Usage:
  python3 tests/sprites/create_landing_ramp.py             rewrite the sheet
  python3 tests/sprites/create_landing_ramp.py --check     verify the committed sheet
  python3 tests/sprites/create_landing_ramp.py --preview out.png
        6x review sheet: closed and open ramp beside Mboat_port0 on the steel
        deck (Mboat_floor1) in all four directions, and a small landing craft
        bow with the ramp up and down.
"""
import hashlib
import math
import sys
from pathlib import Path
from PIL import Image
from PIL.PngImagePlugin import PngInfo

ROOT = Path(__file__).resolve().parents[2]
SHEET = ROOT / 'icons' / 'obj' / 'vehicles' / 'vehicleparts_boats.dmi'
T = 32
OWNED = ('Mboat_ramp', 'Mboat_ramp_open')
# names, metadata lines and frame pixels of every state this script does not own
OTHER_STATES_SHA256 = 'c3a99e5566b4b8c5af6f0177ae77d18b57880cbcb0a6eb520b7d52580011e9ef'

# the steel boat palette (Mboat_port0 and Mboat_floor1)
LIP = (77, 77, 77, 255)        # lit edges and rails
BRIGHT = (63, 63, 63, 255)     # deck plate glint
PLATE_HI = (48, 48, 48, 255)   # deck plate
PLATE = (41, 41, 41, 255)
WALL = (28, 28, 28, 255)       # wall body
WALL_COOL = (28, 21, 28, 255)
SEAM = (22, 22, 22, 255)       # deck seams
DEEP = (3, 0, 17, 255)         # cut lines
BLACK = (0, 0, 0, 255)

HINGES = ((4, 10), (13, 19), (22, 28))   # x spans of the three hinge barrels


def hinge_row(put, y, tall):
    """The hinge barrels along the foot of the ramp, `tall` pixels high from y."""
    for x0, x1 in HINGES:
        for x in range(x0, x1):
            for k in range(tall):
                c = LIP if k == 0 else (BRIGHT if k < tall - 1 else PLATE)
                put(x, y + k, c)
        # the pin heads at each end of a barrel
        for k in range(tall):
            put(x0 - 1, y + k, DEEP)
            put(x1, y + k, DEEP)
        put(x0, y + tall - 1, DEEP)
        put(x1 - 1, y + tall - 1, DEEP)


def ramp_closed():
    """Wall on the north edge of the tile: rows 0-16, like Mboat_port0."""
    im = Image.new('RGBA', (T, T), (0, 0, 0, 0))
    px = im.load()

    def put(x, y, c):
        px[x, y] = c

    for x in range(T):
        put(x, 0, LIP)                         # the top edge of the plate, lit
        for y in range(1, 12):
            put(x, y, PLATE)                   # the heavy plate, deck face
        put(x, 12, DEEP)
        for y in range(13, 16):
            put(x, y, WALL_COOL)               # the sill the hinges sit on
        put(x, 16, BLACK)
    # where the plate parts from the hull on each side
    for y in range(1, 12):
        for x in (0, 1, 30, 31):
            put(x, y, WALL if y >= 5 else WALL_COOL)
        put(2, y, DEEP)
        put(29, y, DEEP)
    # three anti-slip cleats across the deck face
    for y in (3, 6, 9):
        for x in range(5, 27):
            put(x, y, LIP)
            put(x, y + 1, DEEP)
        put(4, y, BRIGHT)
        put(27, y, BRIGHT)
    # a lifting eye in each top corner
    for x0 in (4, 26):
        put(x0, 1, LIP)
        put(x0 + 1, 1, LIP)
        put(x0, 2, DEEP)
        put(x0 + 1, 2, DEEP)
    hinge_row(put, 13, 3)
    return im


def ramp_open():
    """The ramp lowered on the north edge: a strip 8px deep, rows 0-7."""
    im = Image.new('RGBA', (T, T), (0, 0, 0, 0))
    px = im.load()

    def put(x, y, c):
        px[x, y] = c

    for x in range(T):
        put(x, 0, LIP)                         # the edge the plate folds over
        for y in range(1, 5):
            put(x, y, PLATE_HI if y % 2 else PLATE)
        put(x, 5, DEEP)                        # the hinge line
        put(x, 6, WALL_COOL)
        put(x, 7, SEAM)
    # the cleats, seen end on: a short rib every fourth pixel
    for x in range(1, 31):
        if x % 4 == 1:
            for y in range(1, 5):
                put(x, y, BRIGHT)
        elif x % 4 == 2:
            for y in range(1, 5):
                put(x, y, SEAM)
    hinge_row(put, 5, 2)
    return im


def four_dirs(north):
    """BYOND order south, north, east, west, as the Mboat_port walls are laid out."""
    return [north.transpose(Image.FLIP_TOP_BOTTOM), north,
            north.transpose(Image.ROTATE_270), north.transpose(Image.ROTATE_90)]


def owned_states():
    return {'Mboat_ramp': four_dirs(ramp_closed()), 'Mboat_ramp_open': four_dirs(ramp_open())}


# ---- reading and writing the sheet ----

def read_sheet(path):
    """[(name, [metadata lines after the state line], [frames])], header lines."""
    im = Image.open(path)
    desc = im.info.get('Description')
    if desc is None:
        raise SystemExit('%s: no DMI description' % path)
    im = im.convert('RGBA')
    lines = desc.splitlines()
    header, blocks = [], []
    for line in lines:
        if line.startswith('state = '):
            blocks.append((line.split('=', 1)[1].strip().strip('"'), []))
        elif line.strip() == '# END DMI':
            break
        elif blocks:
            blocks[-1][1].append(line)
        else:
            header.append(line)
    size = {}
    for line in header:
        if '=' in line:
            k, v = [s.strip() for s in line.split('=', 1)]
            size[k] = v
    if size.get('width') != str(T) or size.get('height') != str(T):
        raise SystemExit('%s: expected %dx%d frames' % (path, T, T))
    per_row = im.width // T
    states, i = [], 0
    for name, meta in blocks:
        dirs = frames = 1
        for line in meta:
            k, v = [s.strip() for s in line.split('=', 1)]
            if k == 'dirs':
                dirs = int(v)
            elif k == 'frames':
                frames = int(v)
        cells = []
        for _ in range(dirs * frames):
            x, y = (i % per_row) * T, (i // per_row) * T
            cells.append(im.crop((x, y, x + T, y + T)))
            i += 1
        states.append((name, meta, cells))
    if i > per_row * (im.height // T):
        raise SystemExit('%s: metadata lists more frames than the sheet holds' % path)
    return header, states


def digest_others(states):
    h = hashlib.sha256()
    for name, meta, cells in states:
        if name in OWNED:
            continue
        h.update(('state %s\n' % name).encode())
        h.update(('\n'.join(meta) + '\n').encode())
        for c in cells:
            h.update(c.tobytes())
    return h.hexdigest()


def with_ramps(states):
    """The states with the two owned ones redrawn in place, or appended."""
    art = owned_states()
    meta = ['\tdirs = 4', '\tframes = 1']
    out, seen = [], set()
    for name, m, cells in states:
        if name in art:
            if name in seen:
                continue
            seen.add(name)
            out.append((name, list(meta), art[name]))
        else:
            out.append((name, m, cells))
    for name in OWNED:
        if name not in seen:
            out.append((name, list(meta), art[name]))
    return out


def write_sheet(path, header, states):
    n = sum(len(c) for _, _, c in states)
    cols = max(1, math.ceil(math.sqrt(n)))
    rows = (n + cols - 1) // cols
    sheet = Image.new('RGBA', (cols * T, rows * T), (0, 0, 0, 0))
    desc = list(header)
    i = 0
    for name, meta, cells in states:
        desc.append('state = "%s"' % name)
        desc += meta
        for c in cells:
            sheet.paste(c, ((i % cols) * T, (i // cols) * T))
            i += 1
    desc.append('# END DMI')
    info = PngInfo()
    info.add_text('Description', '\n'.join(desc) + '\n', zip=True)
    sheet.save(path, format='PNG', pnginfo=info, optimize=True)


def same(a, b):
    return a.size == b.size and a.tobytes() == b.tobytes()


def verify(path, before=None):
    """Problems with the sheet at `path`; `before` is the states it was built from."""
    problems = []
    header, states = read_sheet(path)
    names = [n for n, _, _ in states]
    if len(names) != len(set(names)):
        problems.append('duplicate state names')
    got = digest_others(states)
    if got != OTHER_STATES_SHA256:
        problems.append('the other states changed (sha256 %s)' % got)
    art = owned_states()
    by_name = {n: (m, c) for n, m, c in states}
    for name in OWNED:
        if name not in by_name:
            problems.append('%s is missing' % name)
            continue
        meta, cells = by_name[name]
        if [s.strip() for s in meta] != ['dirs = 4', 'frames = 1']:
            problems.append('%s: metadata %r' % (name, meta))
        elif len(cells) != 4 or not all(same(a, b) for a, b in zip(cells, art[name])):
            problems.append('%s: pixels differ from this script' % name)
    if before is not None:
        old = [(n, m, c) for n, m, c in before if n not in OWNED]
        new = [(n, m, c) for n, m, c in states if n not in OWNED]
        if [n for n, _, _ in old] != [n for n, _, _ in new]:
            problems.append('state order changed')
        for (n, m1, c1), (_, m2, c2) in zip(old, new):
            if m1 != m2 or len(c1) != len(c2) or not all(same(a, b) for a, b in zip(c1, c2)):
                problems.append('%s changed' % n)
    return problems, states


# ---- preview ----

def preview(out):
    _, states = read_sheet(SHEET)
    by_name = {n: c for n, _, c in with_ramps(states)}
    deck = by_name['Mboat_floor1'][0]
    water = (58, 92, 120, 255)
    gap = 4

    def tile(wall=None, d=0, base=True):
        t = Image.new('RGBA', (T, T), water)
        if base:
            t.alpha_composite(deck)
        if wall:
            t.alpha_composite(by_name[wall][d])
        return t

    rows = ('Mboat_port0', 'Mboat_ramp', 'Mboat_ramp_open')
    w = 4 * (T + gap) + gap + 3 * T + 2 * gap + 3 * T + gap
    h = gap + 3 * (T + gap) + T + gap
    bg = Image.new('RGBA', (w, h), (36, 40, 46, 255))
    for r, name in enumerate(rows):
        for d in range(4):                      # south, north, east, west
            bg.paste(tile(name, d), (gap + d * (T + gap), gap + r * (T + gap)))
    # a landing craft bow, three wide and three long, heading north: ramp up, ramp down
    for k, front in enumerate(('Mboat_ramp', 'Mboat_ramp_open')):
        ox = 4 * (T + gap) + 2 * gap + k * (3 * T + gap)
        for ty in range(3):
            for tx in range(3):
                t = tile()
                if ty == 0:
                    t.alpha_composite(by_name[front][1])
                if tx == 0:
                    t.alpha_composite(by_name['Mboat_port0'][3])
                if tx == 2:
                    t.alpha_composite(by_name['Mboat_port0'][2])
                if ty == 2:
                    t.alpha_composite(by_name['Mboat_port0'][0])
                bg.paste(t, (ox + tx * T, gap + ty * T))
    # the same four directions of each ramp state with no deck, on water
    for k, name in enumerate(OWNED):
        for d in range(4):
            bg.paste(tile(name, d, base=False), (gap + (k * 4 + d) * (T + gap) % (8 * (T + gap)), gap + 3 * (T + gap)))
    bg.resize((bg.width * 6, bg.height * 6), Image.NEAREST).convert('RGB').save(out)


def main():
    if '--preview' in sys.argv:
        out = sys.argv[sys.argv.index('--preview') + 1]
        preview(out)
        print('wrote %s' % out)
        return 0
    if '--check' in sys.argv:
        problems, states = verify(SHEET)
        for p in problems:
            print('FAIL: %s' % p)
        if problems:
            return 1
        print('ok: %s holds %d states; Mboat_ramp and Mboat_ramp_open match this script '
              'and the other %d states match their pinned checksum'
              % (SHEET.relative_to(ROOT), len(states), len(states) - len(OWNED)))
        return 0
    header, before = read_sheet(SHEET)
    got = digest_others(before)
    if got != OTHER_STATES_SHA256:
        print('refusing to write: the other states do not match the pinned checksum (sha256 %s)' % got)
        return 1
    write_sheet(SHEET, header, with_ramps(before))
    problems, after = verify(SHEET, before)
    for p in problems:
        print('FAIL: %s' % p)
    if problems:
        return 1
    print('wrote %s: %d states, %d frames; %d other states read back pixel-identical'
          % (SHEET.relative_to(ROOT), len(after), sum(len(c) for _, _, c in after), len(after) - len(OWNED)))
    return 0


if __name__ == '__main__':
    sys.exit(main())
