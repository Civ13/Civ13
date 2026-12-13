#!/usr/bin/env python3
"""Add the joining pieces of the buildable fences to icons/obj/fence.dmi.

A fence tile used to be one whole picture, so a run never turned a corner. The
game now draws a post at the middle of the tile and lays an arm of fence over
it toward every neighbouring fence. For each style and damage suffix this
script appends five single-direction states:

  <style><damage>_post   the post at the join, standing a little taller than
                         the fence (the icon_state)
  <style><damage>_e/_w   the fence from the post to the east / west tile edge,
                         seen from the front. Cut from the style's own
                         east-west picture, so a run still looks like it did
                         and still meets the fence gates of material_doors.dmi
                         rail for rail.
  <style><damage>_n/_s   the fence from the post to the north / south tile
                         edge: a narrow strip, the top of the fence seen going
                         up the screen. The south arm lies over the face of
                         the post, since that fence stands in front of it, and
                         leaves only the post's head showing.

Styles: fence (old wooden), picket, steel_picket with damage "", "2", "3", and
iron_fence with "" only. The arms never share a pixel with each other, so they
can be overlaid in any order above the post. An arm meets the opposite arm of
the next tile at the edge: the east and west arms are the two ends of one
tiling picture, and the north and south strips are one pattern down the rows.

Every older state of the sheet is copied through untouched, in its old order,
and pinned by a checksum. The drawing is plain pixel work with Pillow, reusing
the colours and boards of the existing pictures; nothing is random.

  python3 tests/sprites/create_fence_joins.py                  write the sheet
  python3 tests/sprites/create_fence_joins.py --check          verify the committed sheet
  python3 tests/sprites/create_fence_joins.py --preview <dir>  also write review sheets
"""
import hashlib
import sys
from pathlib import Path
from PIL import Image, ImageDraw

sys.path.insert(0, str(Path(__file__).resolve().parent))
from create_water_animation import SIZE, write_dmi  # noqa: E402
from create_bollards import option  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
SHEET = ROOT / 'icons/obj/fence.dmi'
GATES = ROOT / 'icons/obj/doors/material_doors.dmi'
FLOORS = ROOT / 'icons/turf/floors.dmi'

STYLES = {'fence': ('', '2', '3'), 'picket': ('', '2', '3'), 'steel_picket': ('', '2', '3'),
          'iron_fence': ('',)}
PARTS = ('_post', '_n', '_s', '_e', '_w')
NEW = tuple(s + d + p for s, ds in STYLES.items() for d in ds for p in PARTS)
# which direction of the old state holds the east-west run seen from the front
FRONT = {'fence': 2, 'picket': 2, 'steel_picket': 2, 'iron_fence': 0}
# the post's columns, its top and bottom row, and how many rows of its head a south arm leaves
POST = {'fence': (14, 17, 3, 29, 5), 'picket': (14, 17, 2, 28, 5), 'steel_picket': (14, 17, 4, 30, 5),
        'iron_fence': (16, 18, 2, 30, 4)}
# sha256 of the names, keys and pixels of the 31 states the sheet had before the joins
OLD_SUM = 'cd3225943e89f64a555d8d01514823646e991a07d2871d679d8114107917968a'
OLD_COUNT = 31

WOOD = {'o': (66, 33, 0), 'd': (112, 64, 0), 'm': (132, 90, 33), 'l': (154, 115, 63), 'h': (187, 149, 91)}
STEEL = {'o': (63, 55, 50), 'd': (48, 44, 40), 'm': (69, 64, 58), 'l': (85, 78, 72), 'h': (104, 94, 84)}
IRON = {'o': (6, 6, 8), 'm': (30, 31, 36), 'l': (58, 60, 67), 'h': (104, 108, 116)}
SHADE = (5, 5, 5, 51)   # the shadow pixel the old iron fence already uses


# --- reading the sheet ----------------------------------------------------------

def read_sheet(path):
    """[(name, keys, [frames])] of a DMI, in sheet order."""
    sheet = Image.open(path)
    states = []
    for line in sheet.info['Description'].splitlines():
        line = line.strip()
        if line.startswith('state = '):
            states.append((line.split('"')[1], {}, []))
        elif states and ' = ' in line and not line.startswith('version'):
            key, value = line.split(' = ', 1)
            states[-1][1][key] = value
    sheet = sheet.convert('RGBA')
    cols, n = sheet.width // SIZE, 0
    for _, keys, frames in states:
        for _ in range(int(keys.get('dirs', 1)) * int(keys.get('frames', 1))):
            x, y = (n % cols) * SIZE, (n // cols) * SIZE
            frames.append(sheet.crop((x, y, x + SIZE, y + SIZE)))
            n += 1
    return states


def old_states(path):
    return [s for s in read_sheet(path) if s[0] not in NEW]


def checksum(states):
    h = hashlib.sha256()
    for name, keys, frames in states:
        h.update(repr((name, sorted(keys.items()))).encode())
        for im in frames:
            h.update(im.tobytes())
    return h.hexdigest()


# --- drawing --------------------------------------------------------------------

def blank():
    return Image.new('RGBA', (SIZE, SIZE))


def dim(colour, k):
    return tuple(min(255, int(c * k)) for c in colour[:3]) + (255,)


def put(im, x, y, colour):
    if 0 <= x < SIZE and 0 <= y < SIZE:
        im.putpixel((x, y), tuple(colour) if len(colour) == 4 else tuple(colour) + (255,))


def picket_column(front, x, y):
    """The picket board of the picture at column x, with the rails taken off it."""
    y = {11: 14, 12: 15, 13: 16, 21: 18, 22: 19, 23: 20}.get(y, y)
    return front.getpixel((x, min(max(y, 5), 27)))


def post(style, damage, front):
    x0, x1, top, foot, _ = POST[style]
    im = blank()
    if style in ('fence', 'steel_picket'):
        c = WOOD if style == 'fence' else STEEL
        for y in range(top, foot + 1):
            if y in (top, foot):
                row = (c['o'],) * 4
            elif y <= top + 2:
                row = (c['o'], c['h'], c['h'] if y == top + 1 else c['l'], c['o'])   # the lit head
            elif y == top + 3:
                row = (c['o'], c['d'], c['d'], c['o'])                               # a groove under it
            else:
                row = (c['o'], c['h'] if (y * 7) % 11 < 6 else c['l'], c['m'], c['o'])
            for n, colour in enumerate(row):
                put(im, x0 + n, y, colour)
        put(im, x0, top, (0, 0, 0, 0))
        put(im, x1, top, (0, 0, 0, 0))
    elif style == 'picket':   # the middle picket of the picture, taller and squarer
        for y in range(top, foot + 1):
            for x in range(x0, x1 + 1):
                colour = picket_column(front, x, y + 3 if y < top + 3 else y)
                k = 1.12 if x == x0 else 0.74 if x == x1 else 1.0
                if y <= top + 1:
                    k *= 1.16
                elif y == top + 3:
                    k *= 0.6
                elif y >= foot - 1:
                    k *= 0.7
                put(im, x, y, dim(colour, k))
    else:   # iron: a square bar under a ball
        c = IRON
        for y in range(top, foot + 1):
            put(im, x0, y, c['l'] if top + 3 < y < foot else c['o'])
            put(im, x0 + 1, y, c['o'])
            put(im, x1, y, c['o'])
        put(im, x0, top, (0, 0, 0, 0))
        put(im, x1, top, (0, 0, 0, 0))
        put(im, x0 + 1, top + 1, c['h'])
        put(im, x0, top + 1, c['l'])
        for x in range(x0 - 1, x1 + 2):
            put(im, x, foot, c['o'])
        put(im, x0 + 1, 31, SHADE)
    if damage == '3':     # a split head
        put(im, x1, top + 1, (0, 0, 0, 0))
        put(im, x1 - 1, top, (0, 0, 0, 0))
        put(im, x1 - 1, top + 1, im.getpixel((x0, foot)))
    return im


def east_west(style, front):
    """The two ends of the east-west picture, left and right of the post."""
    x0, x1 = POST[style][:2]
    west, east = blank(), blank()
    for y in range(SIZE):
        for x in range(SIZE):
            if x < x0:
                west.putpixel((x, y), front.getpixel((x, y)))
            elif x > x1:
                east.putpixel((x, y), front.getpixel((x, y)))
    return east, west


PICKET_TOPS = (1, 7, 14, 20, 27)                       # first row of each picket top down a tile
GAPS = {'': (), '2': ((14, 18),), '3': ((10, 17), (23, 27))}   # rows of boards a damaged strip lost


def strip_row(style, y, front):
    """The colours of one row of the north-south strip, left to right; None is clear."""
    if style in ('fence', 'steel_picket'):
        c = WOOD if style == 'fence' else STEEL
        return {0: (c['o'], c['h'], c['h'], c['o']), 1: (c['o'], c['h'], c['l'], c['o']),
                2: (c['o'], c['l'], c['m'], c['o']), 3: (c['o'], c['o'], c['o'], c['o'])}[y % 4]
    if style == 'picket':
        for start in PICKET_TOPS:
            if start <= y < start + 4:
                n = y - start
                row = [front.getpixel((14 + x, 6 + n)) for x in range(4)]
                k = (1.2, 1.08, 0.96, 0.66)[n]
                return tuple(dim(p, k * (0.8 if x == 3 else 1.0)) for x, p in enumerate(row))
        rail = front.getpixel((1, 12)), front.getpixel((1, 11))
        return (None, dim(rail[0], 1.0), dim(rail[1], 0.9), None)
    c = IRON
    if y % 4 == 1:
        return (c['h'], c['l'], c['o'])        # the glint of a spear point
    return (c['l'], c['o'], c['o'])


def north_south(style, damage, front, post_im, busy):
    """The strips above and below the post. `busy` rows keep the column east of the strip
    for the east arm."""
    x0, x1, top, foot, head = POST[style]
    north, south = blank(), blank()
    gaps = GAPS[damage]
    for y in range(SIZE):
        if y < top:
            im = north
        elif y >= top + head:
            im = south
        else:
            continue
        row = strip_row(style, y, front)
        lost = im is south and any(a <= y <= b for a, b in gaps)
        behind = top <= y <= foot    # the face of the post stands behind this row
        for n, colour in enumerate(row):
            x = x0 + n
            if lost:
                # the boards are gone: the post behind shows, in their shadow
                if behind:
                    put(im, x, y, dim(post_im.getpixel((x, y)), 0.5))
                continue
            if colour is None:
                if not behind:
                    continue
                colour = dim(post_im.getpixel((x, y)), 0.5)
            put(im, x, y, colour)
        if not lost and row[-1] is not None and y not in busy:   # a thin shadow on the east side
            put(im, x1 + 1, y, SHADE if style == 'iron_fence' else (0, 0, 0, 64))
    for a, b in gaps:   # splintered ends either side of a gap
        for y, x in ((a - 1, x0), (b + 1, x1)):
            if top + head <= y < SIZE and south.getpixel((x, y))[3] == 255:
                put(south, x, y, dim(post_im.getpixel((x, min(y, foot))), 0.5) if y <= foot else (0, 0, 0, 0))
    return north, south


def joins(olds):
    by_name = {name: frames for name, _, frames in olds}
    made = []
    for style, damages in STYLES.items():
        for damage in damages:
            front = by_name[style + damage][FRONT[style]]
            whole = by_name[style][FRONT[style]]
            p = post(style, damage, whole)
            x1 = POST[style][1]
            busy = {y for d in damages for y in range(SIZE)
                    if by_name[style + d][FRONT[style]].getpixel((x1 + 1, y))[3]}
            north, south = north_south(style, damage, whole, post(style, '', whole), busy)
            east, west = east_west(style, front)
            for part, im in zip(PARTS, (p, north, south, east, west)):
                made.append((style + damage + part, {'dirs': '1', 'frames': '1'}, [im]))
    return made


def build(path):
    olds = old_states(path)
    return olds, olds + joins(olds)


# --- checks ---------------------------------------------------------------------

def alpha(im):
    return im.getchannel('A')


def check_drawing(olds, states):
    problems = []
    if len(olds) != OLD_COUNT or checksum(olds) != OLD_SUM:
        problems.append('the older states of the sheet changed (%d states, %s)' % (len(olds), checksum(olds)))
    by_name = {name: frames for name, _, frames in states}
    for style, damages in STYLES.items():
        x0, x1, top, foot, head = POST[style]
        for damage in damages:
            s = style + damage
            p, n, so, e, w = (by_name[s + part][0] for part in PARTS)
            front = by_name[s][FRONT[style]]
            box = alpha(p).getbbox()
            if not box or box[0] < x0 - 1 or box[2] > x1 + 2:
                problems.append('%s_post: not a post at the middle' % s)
            arms = {'_n': n, '_s': so, '_e': e, '_w': w}
            for a in arms:
                for b in arms:
                    if a < b and any(pa and pb for pa, pb in zip(alpha(arms[a]).tobytes(), alpha(arms[b]).tobytes())):
                        problems.append('%s: %s and %s share pixels' % (s, a, b))
            for y in range(SIZE):
                if e.getpixel((31, y)) != front.getpixel((31, y)) or w.getpixel((0, y)) != front.getpixel((0, y)):
                    problems.append('%s: an east or west arm does not end like the old picture' % s)
                    break
            if alpha(n).getbbox()[1] != 0 or alpha(so).getbbox()[3] != SIZE:
                problems.append('%s: a north or south arm does not reach its edge' % s)
            if alpha(n).getbbox()[3] > top or alpha(so).getbbox()[1] < top + head:
                problems.append('%s: a north or south arm hides the head of the post' % s)
            if alpha(e).getbbox()[0] <= x1 or alpha(w).getbbox()[2] > x0:
                problems.append('%s: an east or west arm crosses the post' % s)
            # the strip is one pattern down the rows, so a south arm meets the next north arm
            plain = by_name[style + '_s'][0]
            for x in range(SIZE):
                a, b = so.getpixel((x, 31)), by_name[style + '_n'][0].getpixel((x, 0))
                if (a[3] == 255) != (b[3] == 255) or (plain.getpixel((x, 31))[3] == 255) != (a[3] == 255):
                    problems.append('%s: the south arm does not meet a north arm at the edge' % s)
                    break
            whole = Image.alpha_composite(Image.alpha_composite(p, e), w)
            same = sum(1 for a, b in zip(whole.tobytes(), front.tobytes()) if a == b)
            if same < SIZE * SIZE * 4 * 85 // 100:
                problems.append('%s: post and both side arms do not look like the old picture' % s)
    return problems


def check_sheet(path, states):
    committed = read_sheet(path)
    problems = []
    if [(n, k) for n, k, _ in committed] != [(n, k) for n, k, _ in states]:
        problems.append('%s: the states or their keys differ from the drawing' % Path(path).name)
        return problems
    for (name, _, a), (_, _, b) in zip(committed, states):
        if [im.tobytes() for im in a] != [im.tobytes() for im in b]:
            problems.append('%s: committed pixels differ from the drawing' % name)
    return problems


# --- preview --------------------------------------------------------------------

def sheet_frame(path, name, index=0):
    for state, _, frames in read_sheet(path):
        if state == name:
            return frames[index]
    raise KeyError(name)


# F a fence, G an east-west gate. Rows of the test yard:
LAYOUT = ('FFFFF.F.FFF.F',
          'F...F.F..F...',
          'F.FFFFFFFFF..',
          'F...F.F..F..F',
          'FFFFF.F.FGFF.',
          '......F......')
STEPS = {'_n': (0, -1), '_s': (0, 1), '_e': (1, 0), '_w': (-1, 0)}


def cell(x, y):
    return LAYOUT[y][x] if 0 <= y < len(LAYOUT) and 0 <= x < len(LAYOUT[y]) else '.'


def arms_for(x, y, lone):
    """The arms the game overlays: toward each neighbour; a lone tile runs along its own dir."""
    found = [a for a, (dx, dy) in STEPS.items() if cell(x + dx, y + dy) != '.']
    if not found:
        return lone
    if len(found) == 1:   # the end of a run stays a straight piece
        return ('_n', '_s') if found[0] in ('_n', '_s') else ('_e', '_w')
    return found


def yard(by_name, style, damage, grass, gate, old=False):
    im = Image.new('RGBA', (len(LAYOUT[0]) * SIZE, len(LAYOUT) * SIZE))
    lone = 0
    for y, line in enumerate(LAYOUT):
        for x, ch in enumerate(line):
            im.alpha_composite(grass[(x * 3 + y * 5) % len(grass)], (x * SIZE, y * SIZE))
    for y, line in enumerate(LAYOUT):
        for x, ch in enumerate(line):
            at = (x * SIZE, y * SIZE)
            if ch == 'G':
                im.alpha_composite(gate, at)
            elif ch == 'F' and old:   # a whole picture, turned the way its neighbours run
                arms = arms_for(x, y, ('_e', '_w'))
                upright = '_n' in arms or '_s' in arms
                run_dir = (0 if upright else 2) if FRONT[style] == 2 else (2 if upright else 0)
                im.alpha_composite(by_name[style + damage][run_dir], at)
            elif ch == 'F':
                arms = arms_for(x, y, (('_e', '_w'), ('_n', '_s'))[lone % 2])
                if not any(cell(x + dx, y + dy) != '.' for dx, dy in STEPS.values()):
                    lone += 1
                im.alpha_composite(by_name[style + damage + '_post'][0], at)
                for arm in ('_e', '_w', '_n', '_s'):
                    if arm in arms:
                        im.alpha_composite(by_name[style + damage + arm][0], at)
    return im


def write_previews(folder, states, scale=4):
    folder = Path(str(folder))
    folder.mkdir(parents=True, exist_ok=True)
    by_name = {name: frames for name, _, frames in states}
    grass = [sheet_frame(FLOORS, 'grass%d' % n) for n in range(4)]
    gates = {'fence': sheet_frame(GATES, 'fence', 2), 'picket': sheet_frame(GATES, 'picketfence', 2)}
    label = 12
    paths = []

    def save(name, rows):
        """rows: [(text, image)] stacked, scaled up."""
        width = max(im.width for _, im in rows)
        sheet = Image.new('RGBA', (width, sum(im.height + label for _, im in rows)), (34, 30, 28, 255))
        y, marks = 0, []
        for text, im in rows:
            marks.append((y, text))
            sheet.alpha_composite(im, (0, y + label))
            y += im.height + label
        big = sheet.convert('RGB').resize((sheet.width * scale, sheet.height * scale), Image.NEAREST)
        draw = ImageDraw.Draw(big)
        for my, text in marks:
            draw.text((6, my * scale + 16), text, fill=(240, 232, 214))
        big.save(folder / name)
        paths.append(folder / name)

    for style, damages in STYLES.items():
        gate = gates.get(style, gates['fence'] if style == 'steel_picket' else None)
        if gate is None:   # no iron gate: leave the gap
            gate = blank()
        save('fence_%s_layout.png' % style,
             [('%s%s: post + arms toward each neighbour (run, corners, tees, cross, lone pieces, a gate)'
               % (style, d), yard(by_name, style, d, grass, gate)) for d in damages])
    # before and after, intact
    rows = []
    for style in STYLES:
        gate = gates.get(style, gates['fence'] if style == 'steel_picket' else blank())
        if style == 'iron_fence':
            gate = blank()
        rows.append(('%s before: whole pictures' % style, yard(by_name, style, '', grass, gate, old=True)))
        rows.append(('%s after: post + arms' % style, yard(by_name, style, '', grass, gate)))
    save('fence_before_after.png', rows)
    # every new state on its own
    parts = Image.new('RGBA', (len(PARTS) * (SIZE + 2) + SIZE + 2, 10 * (SIZE + 2)), (34, 30, 28, 255))
    row = 0
    for style, damages in STYLES.items():
        for d in damages:
            for n, part in enumerate(PARTS + ('all',)):
                tile = grass[0].copy()
                for q in (PARTS if part == 'all' else (part,)):
                    tile.alpha_composite(by_name[style + d + q][0])
                parts.paste(tile, (n * (SIZE + 2) + 1, row * (SIZE + 2) + 1))
            row += 1
    save('fence_parts.png', [('each row: _post _n _s _e _w and all five; fence, picket, steel_picket (x3), iron_fence',
                              parts)])
    return paths


def main():
    path = option('--sheet') or SHEET
    olds, states = build(path)
    problems = check_drawing(olds, states)
    if '--check' in sys.argv:
        problems += check_sheet(path, states)
        for line in problems:
            print(line)
        print('fence joins: %s' % ('FAILED' if problems else 'ok'))
        return 1 if problems else 0
    if problems:
        print('\n'.join(problems))
        return 1
    write_dmi(option('--out') or SHEET, states)
    if option('--preview'):
        for p in write_previews(option('--preview'), states):
            print(p)
    return 0


if __name__ == '__main__':
    sys.exit(main())
