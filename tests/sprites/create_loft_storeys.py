#!/usr/bin/env python3
"""Draw the loft and crawlspace pieces in icons/obj/loft_storeys.dmi (32x32).

  folding_stairs         4 dirs. A fold-down attic stair let down from a
                         ceiling hatch: wooden treads between dark iron
                         stringers, seen from above. It climbs the way it
                         faces: the hatch opening is at that edge of the tile
                         and the foot, with its shadow, at the opposite edge.
                         The stair is drawn a little wider at the top, which is
                         nearer the eye.
  folding_stairs_folded  4 dirs. The same stair folded into the ceiling. Drawn
                         on the floor tile but meant to read as overhead: a
                         faint outline of the shut hatch panel, hinged at the
                         edge the stair climbs to, with a pull cord and ring
                         hanging from its free end. Mostly clear pixels.
  crawl_hatch            1 dir. A small square floor hatch with an iron ring
                         pull, flush in a wooden floor.
  crawl_slats            1 dir. An overlay for someone lying under the
                         floorboards: dark boards with thin clear gaps between
                         them. It tiles with itself on every side.

Wood colours come from wood2_stairs in icons/obj/stairs.dmi, iron from
trapdoor_shut in icons/obj/castle_defences.dmi. BYOND dir order is S, N, E, W.

  python3 tests/sprites/create_loft_storeys.py                  write the sheet
  python3 tests/sprites/create_loft_storeys.py --check          verify the committed sheet
  python3 tests/sprites/create_loft_storeys.py --preview <png>  also write a review sheet on a wooden floor
"""
import re
import sys
from pathlib import Path
from PIL import Image, PngImagePlugin

ROOT = Path(__file__).resolve().parents[2]
SHEET = ROOT / 'icons/obj/loft_storeys.dmi'
SIZE = 32

# wood2_stairs
WOOD_DARK = (81, 51, 35, 255)
WOOD_SHADE = (102, 67, 47, 255)
WOOD = (123, 75, 47, 255)
WOOD_LIGHT = (148, 97, 73, 255)
# trapdoor_shut ironwork
IRON_BLACK = (24, 20, 18, 255)
IRON_DARK = (40, 41, 46, 255)
IRON = (66, 68, 74, 255)
IRON_LIGHT = (104, 106, 112, 255)
IRON_SHINE = (150, 152, 158, 255)
VOID = (8, 7, 10, 255)
CORD = (198, 162, 114)
UNDERFLOOR = (9, 11, 20)


def blank():
    return Image.new('RGBA', (SIZE, SIZE))


def stairs_north():
    """The stair climbing north: hatch at the top edge, foot at the bottom."""
    im = blank()
    px = im.load()
    # The ceiling opening the stair hangs from.
    for x in range(6, 26):
        px[x, 0] = WOOD_DARK
        px[x, 1] = WOOD_SHADE
        px[x, 5] = WOOD_DARK
    for y in range(0, 6):
        px[6, y] = WOOD_DARK
        px[25, y] = WOOD_DARK
        px[7, y] = WOOD_SHADE
        px[24, y] = WOOD_SHADE
    for y in range(2, 5):
        for x in range(8, 24):
            px[x, y] = VOID
    for x in (10, 21):
        px[x, 5] = IRON
    # Stringers: 16px apart at the top, 12px at the foot.
    def rails(y):
        inset = (y - 3) // 13 if y > 3 else 0
        return 8 + inset, 23 - inset
    for y in range(3, 30):
        left, right = rails(y)
        px[left, y] = IRON_DARK
        px[left + 1, y] = IRON if y % 6 else IRON_LIGHT
        px[right, y] = IRON_BLACK
        px[right - 1, y] = IRON_DARK if y % 6 else IRON
    # Treads, brighter toward the top, with a cast shadow under each.
    for i, y in enumerate(range(7, 28, 4)):
        left, right = rails(y)
        high = i < 2
        for x in range(left + 2, right - 1):
            px[x, y] = WOOD_LIGHT
            px[x, y + 1] = WOOD if high or (x + i) % 5 else WOOD_SHADE
            px[x, y + 2] = WOOD_DARK
            if y + 3 < 30:
                px[x, y + 3] = (0, 0, 0, 70)
        px[left + 2, y] = WOOD
        px[right - 2, y] = WOOD
    # Feet on the floor and the shadow they throw.
    left, right = rails(29)
    for x in (left, left + 1, right - 1, right):
        px[x, 30] = IRON_BLACK
    for x in range(left - 1, right + 2):
        if px[x, 30][3] == 0:
            px[x, 30] = (0, 0, 0, 60)
        px[x, 31] = (0, 0, 0, 36)
    return im


def folded_north():
    """The shut hatch overhead, hinged at the north end."""
    im = blank()
    px = im.load()
    edge = WOOD_LIGHT[:3] + (150,)
    inner = WOOD_LIGHT[:3] + (34,)
    seam = WOOD_DARK[:3] + (70,)
    x0, x1, y0, y1 = 8, 23, 2, 23
    for y in range(y0, y1 + 1):
        for x in range(x0, x1 + 1):
            rim = x in (x0, x1) or y in (y0, y1)
            corner = x in (x0, x1) and y in (y0, y1)
            if corner:
                continue
            if rim:
                px[x, y] = edge
            elif x in (x0 + 5, x1 - 5):
                px[x, y] = seam
            else:
                px[x, y] = inner
    for x in (x0 + 2, x0 + 3, x1 - 3, x1 - 2):
        px[x, y0] = IRON[:3] + (200,)
        px[x, y0 + 1] = IRON_DARK[:3] + (170,)
    return im, (16, y1)


def folded(direction):
    im, (ax, ay) = folded_north()
    im, (ax, ay) = turn(im, direction), turn_point(ax, ay, direction)
    px = im.load()
    # The cord hangs toward the viewer whichever way the panel lies, so on the
    # south-facing panel it crosses the panel from its free north end.
    for i in range(1, 6):
        px[ax, ay + i] = CORD + (215,)
    ring = ay + 6
    for dx, dy in ((0, 0), (-1, 1), (1, 1), (0, 2)):
        px[ax + dx, ring + dy] = IRON_LIGHT[:3] + (235,)
    px[ax - 1, ring + 1] = IRON_SHINE[:3] + (235,)
    return im


def turn(im, direction):
    if direction == 'N':
        return im
    if direction == 'S':
        return im.transpose(Image.FLIP_TOP_BOTTOM)
    if direction == 'E':
        return im.transpose(Image.ROTATE_270)
    return im.transpose(Image.ROTATE_270).transpose(Image.FLIP_LEFT_RIGHT)


def turn_point(x, y, direction):
    if direction == 'N':
        return x, y
    if direction == 'S':
        return x, SIZE - 1 - y
    if direction == 'E':
        return SIZE - 1 - y, x
    return y, x


def crawl_hatch():
    im = blank()
    px = im.load()
    x0, y0, x1, y1 = 7, 7, 24, 24
    for y in range(y0, y1 + 1):
        for x in range(x0, x1 + 1):
            rim = x in (x0, x1) or y in (y0, y1)
            if rim:
                px[x, y] = IRON_BLACK
                continue
            board = (x - x0 - 1) // 4
            col = (x - x0 - 1) % 4
            if col == 3:
                px[x, y] = WOOD_DARK
            elif y == y0 + 1:
                px[x, y] = WOOD_LIGHT
            elif y == y1 - 1:
                px[x, y] = WOOD_SHADE
            elif col == 0 and (y + board * 3) % 7 < 4:
                px[x, y] = WOOD_LIGHT
            elif (y * 3 + board * 5) % 11 == 0:
                px[x, y] = WOOD_SHADE
            else:
                px[x, y] = WOOD
    # Two iron battens holding the boards together.
    for y in (10, 21):
        for x in range(x0 + 1, x1):
            px[x, y] = IRON
            px[x, y + 1] = IRON_DARK
        for x in (x0 + 2, x0 + 6, x0 + 10, x0 + 14):
            px[x, y] = IRON_LIGHT
    # Ring pull lying on the hatch, on its staple.
    cx, cy = 16, 16
    ring = ((-1, -2), (0, -2), (1, -2), (-2, -1), (2, -1), (-2, 0), (2, 0), (-2, 1), (2, 1), (-1, 2), (0, 2), (1, 2))
    for dx, dy in ring:
        px[cx + dx, cy + dy + 1] = WOOD_DARK
    for dx, dy in ring:
        px[cx + dx, cy + dy] = IRON_LIGHT if dy < 0 or dx < 0 else IRON
    px[cx - 1, cy - 2] = IRON_SHINE
    px[cx, cy - 2] = IRON_BLACK
    px[cx, cy - 3] = IRON_DARK
    return im


SLAT_GAPS = (3, 4, 11, 19, 20, 27)


def crawl_slats():
    im = blank()
    px = im.load()
    r, g, b = UNDERFLOOR
    for y in range(SIZE):
        if y in SLAT_GAPS:
            continue
        board = sum(1 for gap in (3, 11, 19, 27) if y > gap) % 4
        beside = (y - 1) % SIZE in SLAT_GAPS or (y + 1) % SIZE in SLAT_GAPS
        alpha = 128 if beside else (164, 156, 168, 152)[board]
        for x in range(SIZE):
            px[x, y] = (r + 14, g + 12, b + 8, alpha) if beside else (r, g, b, alpha)
    # Board ends: a short clear crack where two boards butt.
    for x, rows in ((9, range(5, 11)), (22, range(12, 19)), (14, range(21, 27))):
        for y in rows:
            px[x, y] = (r, g, b, 60)
    return im


DIRS = ('S', 'N', 'E', 'W')


def states():
    """[(state name, [one image per dir])]"""
    climb = stairs_north()
    return [
        ('folding_stairs', [turn(climb, d) for d in DIRS]),
        ('folding_stairs_folded', [folded(d) for d in DIRS]),
        ('crawl_hatch', [crawl_hatch()]),
        ('crawl_slats', [crawl_slats()]),
    ]


def render(built):
    frames = [im for _, images in built for im in images]
    cols = 4
    rows = (len(frames) + cols - 1) // cols
    sheet = Image.new('RGBA', (SIZE * cols, SIZE * rows))
    for i, im in enumerate(frames):
        sheet.paste(im, (i % cols * SIZE, i // cols * SIZE))
    meta = '# BEGIN DMI\nversion = 4.0\n\twidth = %d\n\theight = %d\n' % (SIZE, SIZE)
    for name, images in built:
        meta += 'state = "%s"\n\tdirs = %d\n\tframes = 1\n' % (name, len(images))
    meta += '# END DMI\n'
    return sheet, meta


def write(built):
    sheet, meta = render(built)
    info = PngImagePlugin.PngInfo()
    info.add_text('Description', meta, zip=True)
    sheet.save(SHEET, format='PNG', pnginfo=info, optimize=True)


def check(built):
    sheet, meta = render(built)
    if not SHEET.exists():
        return '%s is missing' % SHEET.name
    with Image.open(SHEET) as committed:
        if committed.info.get('Description') != meta:
            return '%s metadata differs' % SHEET.name
        if committed.convert('RGBA').tobytes() != sheet.tobytes():
            return '%s pixels differ' % SHEET.name
    return None


def slats_tile(im):
    """The slats must meet themselves on every side."""
    px = im.load()
    for y in range(SIZE):
        if len({px[x, y] for x in (0, SIZE - 1)}) != 1:
            return 'crawl_slats row %d differs left to right' % y
    if 0 in SLAT_GAPS or SIZE - 1 in SLAT_GAPS:
        return 'crawl_slats has a gap on the tile edge'
    return None


def floor_tile():
    path = ROOT / 'icons/turf/flooring/wood.dmi'
    with Image.open(path) as im:
        meta = im.info['Description']
        index = 0
        for name, dirs, frames in re.findall(r'state = "(.*?)"\n\tdirs = (\d+)\n\tframes = (\d+)', meta):
            if name == 'wood':
                break
            index += int(dirs) * int(frames)
        cols = im.width // SIZE
        x, y = index % cols * SIZE, index // cols * SIZE
        return im.convert('RGBA').crop((x, y, x + SIZE, y + SIZE))


def preview(path, built, scale=6):
    """Each frame on a wooden floor, then a 3x3 field of the slats over a lit room."""
    floor = floor_tile()
    frames = [im for _, images in built for im in images]
    gap = 4
    cols = 4
    rows = (len(frames) + cols - 1) // cols
    out = Image.new('RGBA', (cols * (SIZE + gap) + gap + 3 * SIZE + gap, max(rows * (SIZE + gap) + gap, 3 * SIZE + gap * 2)), (52, 56, 60, 255))
    for i, im in enumerate(frames):
        tile = floor.copy()
        tile.alpha_composite(im)
        out.paste(tile, (gap + i % cols * (SIZE + gap), gap + i // cols * (SIZE + gap)))
    slats = built[-1][1][0]
    x0 = cols * (SIZE + gap) + gap
    for tx in range(3):
        for ty in range(3):
            room = Image.new('RGBA', (SIZE, SIZE), (150 + tx * 30, 140 + ty * 20, 110, 255))
            room.alpha_composite(slats)
            out.paste(room, (x0 + tx * SIZE, gap + ty * SIZE))
    out = out.resize((out.width * scale, out.height * scale), Image.NEAREST)
    Path(path).parent.mkdir(parents=True, exist_ok=True)
    out.save(path)


def main():
    args = sys.argv[1:]
    built = states()
    problem = slats_tile(built[-1][1][0])
    if problem:
        print('FAIL: ' + problem)
        return 1
    if '--check' in args:
        problem = check(built)
        if problem:
            print('FAIL: ' + problem)
            return 1
        print('loft storeys sheet matches its generator')
        return 0
    write(built)
    print('wrote %s (%d states)' % (SHEET.relative_to(ROOT), len(built)))
    if '--preview' in args:
        target = args[args.index('--preview') + 1]
        preview(target, built)
        print('wrote preview %s' % target)
    return 0


if __name__ == '__main__':
    sys.exit(main())
