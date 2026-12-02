"""The anatomy table in icons/obj/anatomy_table.dmi.

The anatomy table used to borrow the dark `wood_table` of
icons/obj/structures.dmi, so nothing told it apart from a dining table. Here
it gets its own top: pale scrubbed planks with a blood gutter cut a little
way in from every open edge, stained dark where it has run, on a lighter
timber frame. The lone table also has a drain at its foot, an old stain on
the boards and a slop bucket standing under the drain.

A table joins its neighbours, so the sheet has the same states as every other
table: `anatomy_table`, `_dir` (8 dirs), `_1tilethick` (8), `_1tileendtable`
(4), `_middle`, `_dir2` (4), `_dir3` (8) and `anatomy_table-flipped` (4).
The outline of every frame (where the top, the front board, the legs and the
dark edge sit) is read from the matching `wood_table` frame, so an anatomy
table lines up with any table built beside it; every colour inside that
outline is placed by this script from a fixed palette (Pillow only). No
external or generated artwork. Rerun it if `wood_table` is ever reshaped.

`--check` verifies the committed sheet, `--preview <png>` writes a before and
after review sheet with every frame and a few joined layouts.
Released under Civ13 AGPL-3.0.
"""
import sys
from pathlib import Path
from PIL import Image, ImageDraw, PngImagePlugin

sys.path.insert(0, str(Path(__file__).resolve().parent))
from create_clay_lime_fire import OUT, TIMBER, IRON, grain  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
SHEET = ROOT / 'icons/obj/anatomy_table.dmi'
SOURCE = ROOT / 'icons/obj/structures.dmi'

# (suffix, dirs) in sheet order; the same set every joining table has
STATES = [('', 1), ('_dir', 8), ('_1tilethick', 8), ('_1tileendtable', 4),
          ('_middle', 1), ('_dir2', 4), ('_dir3', 8), ('-flipped', 4)]

# scrubbed, bleached boards: glint, light, mid, shade, seam
BOARD = [(232, 212, 172), (214, 191, 149), (198, 173, 130), (172, 145, 104), (140, 112, 78)]
# the gutter: cut wood, and where blood has dried in it
GUTTER = [(146, 112, 82), (128, 78, 62), (108, 58, 50)]
# an old stain the scrubbing never lifted
STAIN = [(202, 168, 132), (188, 146, 116)]
# the frame under the top: lit, mid, shade
FRAME = [(134, 96, 58), (110, 76, 44), (84, 56, 32)]
# the two flat darks wood_table uses for its seams, front board and legs
OLD_DARKS = ((57, 25, 20), (38, 16, 13))
SEAMS = (0, 5, 10)          # board seams, repeating every 16 rows
RIM = 3                     # the gutter lies this many pixels in from an edge


def source_frames(prefix='wood_table'):
    """{state suffix: [32x32 RGBA frame per dir]} cut from structures.dmi."""
    sheet = Image.open(SOURCE)
    rgba = sheet.convert('RGBA')
    cols = rgba.size[0] // 32
    out, at, name, dirs, frames = {}, 0, None, 1, 1

    def close():
        nonlocal at
        if name is None:
            return
        if name.startswith(prefix):
            suffix = name[len(prefix):]
            if any(suffix == s for s, _ in STATES):
                out[suffix] = [rgba.crop(((i % cols) * 32, (i // cols) * 32,
                                          (i % cols) * 32 + 32, (i // cols) * 32 + 32))
                               for i in range(at, at + dirs)]
        at += dirs * frames

    for line in sheet.info['Description'].split('\n'):
        line = line.strip()
        if line.startswith('state = '):
            close()
            name, dirs, frames = line[9:-1], 1, 1
        elif line.startswith('dirs = '):
            dirs = int(line[7:])
        elif line.startswith('frames = '):
            frames = int(line[9:])
    close()
    return out


def parts(src):
    """Sort a wood_table frame into its top, its frame timbers and its edge.
    Black is the edge. The top is every patch inside it that holds board
    colours (its seams share the two flat darks); a patch of nothing but the
    flat darks is a front board or a leg. Returns (top, {pixel: colour}, edge)."""
    edge, rest = set(), {}
    for y in range(32):
        for x in range(32):
            r, g, b, a = src.getpixel((x, y))
            if not a:
                continue
            if (r, g, b) == (0, 0, 0):
                edge.add((x, y))
            else:
                rest[(x, y)] = (r, g, b) not in OLD_DARKS
    top, timber, seen = set(), {}, set()
    for start in sorted(rest):
        if start in seen:
            continue
        patch, todo = [], [start]
        seen.add(start)
        while todo:
            x, y = todo.pop()
            patch.append((x, y))
            for n in ((x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)):
                if n in rest and n not in seen:
                    seen.add(n)
                    todo.append(n)
        if any(rest[q] for q in patch):
            top.update(patch)
            continue
        xs, ys = [q[0] for q in patch], [q[1] for q in patch]
        tall = max(ys) - min(ys) > max(xs) - min(xs)
        for (x, y) in patch:
            if tall:                                    # a leg, lit on its left
                timber[(x, y)] = FRAME[1] if x == min(xs) else FRAME[2]
            else:                                       # a front board, lit on top
                timber[(x, y)] = FRAME[0] if y == min(ys) else FRAME[1]
    return top, timber, edge


def board(u, v):
    """One pixel of the scrubbed top; u runs along the boards, v across."""
    row = v % 16
    if row in SEAMS:
        return BOARD[4] if grain(u // 2, v, 5) < 2 else BOARD[3]
    plank = (v // 16) * 3 + sum(1 for s in SEAMS if s < row)
    if plank % 2 == 0 and (u + plank * 7) % 32 == 9:    # a butt joint
        return BOARD[3]
    g = grain(u // 3, v, 2)
    if (row - 1) in SEAMS:                              # lit edge under a seam
        return BOARD[0] if g < 4 else BOARD[1]
    if g == 0:
        return BOARD[3]
    if g < 4:
        return BOARD[2]
    return BOARD[0] if g == 10 else BOARD[1]


def depth(top):
    """How far each top pixel lies from the nearest open edge of the top.
    The tile edge is not an edge: the top carries on into the next table."""
    d = {}
    for (x, y) in top:
        best = 99
        for r in range(1, RIM + 3):
            hit = False
            for dy in range(-r, r + 1):
                for dx in range(-r, r + 1):
                    if max(abs(dx), abs(dy)) != r:
                        continue
                    nx, ny = x + dx, y + dy
                    if 0 <= nx < 32 and 0 <= ny < 32 and (nx, ny) not in top:
                        hit = True
            if hit:
                best = r
                break
        d[(x, y)] = best
    return d


def paint(src, upright=True, sideways=False, lone=False):
    """Repaint one wood_table frame as the anatomy table."""
    top, timber, edge = parts(src)
    im = Image.new('RGBA', (32, 32))
    px = dict(timber)
    for p in edge:
        px[p] = OUT
    deep = depth(top) if upright else {}
    for (x, y) in top:
        c = board(y, x) if sideways else board(x, y)
        if upright:
            d = deep[(x, y)]
            if d == RIM:
                g = grain(x // 2, y // 2, 9)
                c = GUTTER[2] if g == 0 else GUTTER[1] if g < 5 else GUTTER[0]
            elif d == RIM + 1 and (x, y - 1) in deep and deep[(x, y - 1)] == RIM:
                c = BOARD[0]                             # light catching the far lip
        px[(x, y)] = c
    if lone:
        lone_details(px, deep)
    for (x, y), c in px.items():
        im.putpixel((x, y), c + (255,))
    return im


def lone_details(px, deep):
    """The drain, the stain and the slop bucket of a table standing alone."""
    foot = max(y for (x, y), d in deep.items() if d == RIM)
    # an old stain spreading toward the foot of the table
    for x, y in ((13, 12), (14, 12), (15, 12), (12, 13), (13, 13), (14, 13), (15, 13), (16, 13),
                 (13, 14), (14, 14), (15, 14), (16, 14), (17, 14), (14, 15), (15, 15), (16, 15),
                 (15, 16), (16, 17), (16, 19)):
        if px.get((x, y)) in BOARD[:3]:
            px[(x, y)] = STAIN[0]
    for x, y in ((14, 13), (15, 13), (14, 14), (15, 14), (16, 14), (15, 15)):
        px[(x, y)] = STAIN[1]
    # the drain hole where the gutter gathers
    for x in (15, 16):
        px[(x, foot)] = OUT
    px[(14, foot)] = GUTTER[2]
    px[(17, foot)] = GUTTER[2]
    # the bucket under it, standing clear between the legs
    for x in range(13, 19):
        px[(x, 29)] = TIMBER[0] if x in (13, 18) else GUTTER[2] if x < 16 else OUT
        px[(x, 30)] = IRON[0] if x < 15 else IRON[1]
        px[(x, 31)] = TIMBER[1] if x < 15 else TIMBER[2]


def build():
    source = source_frames()
    frames = []
    text = '# BEGIN DMI\nversion = 4.0\n\twidth = 32\n\theight = 32\n'
    for suffix, dirs in STATES:
        assert len(source[suffix]) == dirs, suffix
        for i, src in enumerate(source[suffix]):
            if suffix == '-flipped':
                frames.append(paint(src, upright=False, sideways=i >= 2))
            else:
                frames.append(paint(src, lone=suffix == ''))
        text += 'state = "anatomy_table%s"\n\tdirs = %d\n\tframes = 1\n' % (suffix, dirs)
    text += '# END DMI\n'
    cols = int(len(frames) ** 0.5 + 0.999)
    rows = (len(frames) + cols - 1) // cols
    im = Image.new('RGBA', (cols * 32, rows * 32))
    for i, fr in enumerate(frames):
        im.paste(fr, ((i % cols) * 32, (i // cols) * 32))
    return im, text, frames


def write_dmi():
    im, text, _ = build()
    meta = PngImagePlugin.PngInfo()
    meta.add_text('Description', text, zip=True)
    im.save(SHEET, 'PNG', pnginfo=meta, optimize=True)


def check():
    im, text, _ = build()
    old = Image.open(SHEET)
    return old.info.get('Description') == text and old.convert('RGBA').tobytes() == im.tobytes()


# ---------- review sheet ----------

DIR_ORDER = (2, 1, 4, 8, 6, 10, 5, 9)      # the order a DMI stores its dirs in
STEP = {1: (0, -1), 2: (0, 1), 4: (1, 0), 8: (-1, 0), 5: (1, -1), 6: (1, 1), 9: (-1, -1), 10: (-1, 1)}
CARDINAL = (1, 2, 4, 8)


def joined(cells, x, y):
    """The state suffix and dir /obj/structure/table/update_icon() picks for
    the table at (x, y); `cells` is the set of tiles that hold a table."""
    def has(d):
        return (x + STEP[d][0], y + STEP[d][1]) in cells

    dir_sum = 0
    for d, add in ((1, 1), (2, 2), (4, 4), (8, 8), (5, 16), (6, 32), (9, 128), (10, 64)):
        if has(d):
            dir_sum += add
    kind = 0
    if dir_sum % 16 in CARDINAL:
        kind = 1
        dir_sum %= 16
    if dir_sum % 16 in (3, 12):
        kind = 2
        if dir_sum % 16 == 3:
            dir_sum = 2
        if dir_sum % 16 == 12:
            dir_sum = 4
    if dir_sum % 16 in (5, 6, 9, 10):
        kind = 3 if has(dir_sum % 16) else 2
        dir_sum %= 16
    if dir_sum % 16 in (13, 14, 7, 11):
        kind = 5
        low = dir_sum % 16
        table = {7: ((23, 8), (39, 4), (55, 119, 247, 183), 4),
                 11: ((75, 5), (139, 9), (203, 219, 251, 235), 8),
                 13: ((29, 10), (141, 6), (189, 221, 253, 157), 1),
                 14: ((46, 1), (78, 2), (110, 254, 238, 126), 2)}[low]
        if dir_sum == table[0][0]:
            kind, dir_sum = 6, table[0][1]
        elif dir_sum == table[1][0]:
            kind, dir_sum = 6, table[1][1]
        elif dir_sum in table[2]:
            kind, dir_sum = 3, table[3]
        else:
            dir_sum = table[3]
    if dir_sum % 16 == 15:
        kind = 4
    suffix = ('', '_1tileendtable', '_1tilethick', '_dir', '_middle', '_dir2', '_dir3')[kind]
    return suffix, dir_sum if dir_sum in DIR_ORDER else 2


def pick(frames, suffix, d):
    fr = frames[suffix]
    i = DIR_ORDER.index(d)
    return fr[i] if i < len(fr) else fr[0]


def scene(rows, new, old):
    """Lay out a little room: A is an anatomy table, W a plain wooden one."""
    cells = {(x, y): ch for y, row in enumerate(rows) for x, ch in enumerate(row) if ch != '.'}
    im = Image.new('RGBA', (len(rows[0]) * 32, len(rows) * 32))
    for (x, y), ch in cells.items():
        suffix, d = joined(set(cells), x, y)
        im.alpha_composite(pick(new if ch == 'A' else old, suffix, d), (x * 32, y * 32))
    return im


def preview(path, scale=4):
    _, _, flat = build()
    old = source_frames()
    new, at = {}, 0
    for suffix, dirs in STATES:
        new[suffix] = flat[at:at + dirs]
        at += dirs
    floor = (112, 116, 108, 255)
    ink, pad, label = (236, 236, 228), 6, 14
    cell = 32 * scale + pad
    rows_h = len(STATES) * (cell + label)
    scenes = [
        ('alone', ['...', '.A.', '...']),
        ('bench of three', ['.....', '.AAA.', '.....']),
        ('down a wall', ['...', '.A.', '.A.', '.A.', '...']),
        ('block of six', ['.....', '.AAA.', '.AAA.', '.....']),
        ('corner', ['.....', '.AAA.', '.A...', '.A...', '.....']),
        ('beside a wooden table', ['......', '.AAWW.', '......']),
    ]
    sc_scale = 3
    sc = [(t, scene(r, new, old)) for t, r in scenes]
    sc_w = sum(s.size[0] * sc_scale + pad for _, s in sc) + pad
    sc_h = max(s.size[1] for _, s in sc) * sc_scale + label + pad
    w = max(pad + 16 * cell + 40, sc_w)
    im = Image.new('RGBA', (w, label + rows_h + sc_h + label + pad), floor)
    dr = ImageDraw.Draw(im)
    half = pad + 8 * cell + 40
    dr.text((pad, 1), 'before: wood_table', fill=ink)
    dr.text((half, 1), 'after: anatomy_table', fill=ink)
    y = label
    for suffix, dirs in STATES:
        dr.text((pad, y + 1), 'anatomy_table' + suffix, fill=ink)
        for i in range(dirs):
            for x0, fr in ((pad, old[suffix][i]), (half, new[suffix][i])):
                big = fr.resize((32 * scale, 32 * scale), Image.NEAREST)
                im.alpha_composite(big, (x0 + i * cell, y + label))
        y += cell + label
    x = pad
    for title, s in sc:
        dr.text((x, y + 1), title, fill=ink)
        big = s.resize((s.size[0] * sc_scale, s.size[1] * sc_scale), Image.NEAREST)
        im.alpha_composite(big, (x, y + label))
        x += big.size[0] + pad
    im.save(path)


if __name__ == '__main__':
    if '--check' in sys.argv:
        ok = check()
        print('anatomy_table.dmi matches' if ok else 'anatomy_table.dmi differs: rerun create_anatomy_table.py')
        sys.exit(0 if ok else 1)
    write_dmi()
    if '--preview' in sys.argv:
        preview(sys.argv[sys.argv.index('--preview') + 1])
