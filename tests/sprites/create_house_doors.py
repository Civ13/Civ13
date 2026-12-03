"""The wooden privacy door and the wooden house door in
icons/obj/doors/house_doors.dmi.

Both used to share one borrowed frame in material_doors_fwoosh.dmi, tinted
brown by the wood material. Every pixel here is placed by this script from a
fixed palette (Pillow only); no external or generated artwork.

Each door is a full-tile doorway seen from the front: a dark oak case (two
jambs and a lintel) that meets the walls on either side, a stone sill, and a
leaf hung on the left jamb.

- `private`: a six-panel pine leaf with an iron slide bolt over a brass knob.
- `housedoor`: a darker oak leaf with four glazed lights over two raised
  panels, a brass knob and a keyhole. The glass is partly clear, so the floor
  behind shows through it, as the door does not block sight.

`<name>opening` and `<name>closing` (7 frames of 2 ds, played once) swing the
leaf inward on its hinges: it narrows toward the left jamb, its free edge
drawing in at top and bottom as it goes away, and falls into shade.
`<name>open` leaves it edge-on against the jamb with the doorway clear.

`--check` verifies the committed sheet, `--preview <png>` writes a before and
after review sheet. To change the look, edit this script and rerun it; do not
hand-edit the DMI. Released under Civ13 AGPL-3.0.
"""
import sys
from pathlib import Path
from PIL import Image, ImageDraw, PngImagePlugin

sys.path.insert(0, str(Path(__file__).resolve().parent))
from create_clay_lime_fire import IRON, STONE, grain  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
SHEET = ROOT / 'icons/obj/doors/house_doors.dmi'
OLD_SHEET = ROOT / 'icons/obj/doors/material_doors_fwoosh.dmi'
OLD_TINT = (0x82, 0x4B, 0x28)       # the wood material colour the old frames were multiplied by

# the door case, dark oak: highlight, light, mid, dark, deep
CASE = [(150, 104, 62), (122, 82, 46), (96, 62, 34), (70, 44, 24), (44, 28, 16)]
# the privacy door, pine: highlight, light, mid, dark, deep
PINE = [(206, 160, 104), (182, 134, 80), (154, 108, 60), (120, 82, 44), (80, 52, 28)]
# the house door, oak: highlight, light, mid, dark, deep
OAK = [(172, 116, 64), (144, 92, 48), (116, 70, 36), (86, 50, 26), (54, 32, 18)]
# brass: glint, lit, body, shade
BRASS = [(250, 228, 150), (222, 180, 84), (176, 132, 52), (118, 84, 34)]
# window glass (with alpha): glint, pane, low pane
GLASS = [(226, 244, 252, 180), (118, 190, 232, 125), (84, 150, 204, 145)]

LEFT, RIGHT, TOP, SILL = 4, 27, 4, 31      # the opening between the jambs
LEAF_W, LEAF_H = RIGHT - LEFT + 1, SILL - TOP   # 24 x 27
# how wide the leaf shows at each step of the swing, and how far its free edge draws in
SWING = ((22, 0), (19, 0), (16, 1), (13, 1), (10, 1), (7, 2), (5, 2))
OPEN = (3, 2)


def panel(wood, u, v, u0, v0, u1, v1):
    """A raised panel: a shaded groove round a lit field."""
    if u in (u0, u1) or v in (v0, v1):
        return wood[3] if (u == u0 or v == v0) else wood[0]
    if v == v1 - 1:
        return wood[2]
    return wood[2] if grain(u // 2, v, u0 + v0) == 0 else wood[1]


def body(wood, u, v, seed):
    """The stiles and rails of a leaf."""
    if u in (0, LEAF_W - 1) or v in (0, LEAF_H - 1):
        return wood[4]
    if u == 1 or v == 1:
        return wood[1]
    if u == LEAF_W - 2 or v == LEAF_H - 2:
        return wood[3]
    return wood[3] if grain(u, v // 3, seed) == 0 else wood[2]


def privacy_leaf(u, v):
    for u0, u1 in ((3, 10), (13, 20)):
        for v0, v1 in ((3, 7), (10, 16), (19, 23)):
            if u0 <= u <= u1 and v0 <= v <= v1:
                return panel(PINE, u, v, u0, v0, u1, v1)
    # the slide bolt on the middle rail, shot into the jamb
    if v == 8 and 17 <= u <= 22:
        return IRON[0] if u < 21 else IRON[1]
    if v == 9 and 17 <= u <= 22:
        return IRON[2]
    if (u, v) in ((19, 7), (17, 7)):
        return IRON[1]
    # the knob
    knob = {(21, 12): BRASS[1], (22, 12): BRASS[2], (21, 13): BRASS[0], (22, 13): BRASS[1],
            (21, 14): BRASS[2], (22, 14): BRASS[3]}
    if (u, v) in knob:
        return knob[(u, v)]
    return body(PINE, u, v, 3)


def house_leaf(u, v):
    # four lights
    for u0, u1 in ((3, 10), (13, 20)):
        for v0, v1 in ((3, 7), (9, 13)):
            if u0 <= u <= u1 and v0 <= v <= v1:
                if u == u0 or v == v0:
                    return OAK[4]
                if (u - u0, v - v0) in ((2, 2), (3, 1)):
                    return GLASS[0]
                return GLASS[2] if v == v1 else GLASS[1]
    # two raised panels below
    for u0, u1 in ((3, 10), (13, 20)):
        if u0 <= u <= u1 and 17 <= v <= 23:
            return panel(OAK, u, v, u0, 17, u1, 23)
    knob = {(21, 14): BRASS[1], (22, 14): BRASS[2], (21, 15): BRASS[0], (22, 15): BRASS[1],
            (21, 16): BRASS[3], (22, 16): BRASS[3], (22, 18): IRON[2], (22, 19): IRON[2]}
    if (u, v) in knob:
        return knob[(u, v)]
    return body(OAK, u, v, 7)


LEAVES = {'private': privacy_leaf, 'housedoor': house_leaf}


def shade(c, by):
    """A colour darkened by `by` (0 to 1); glass keeps its alpha."""
    rgb = tuple(int(round(ch * (1.0 - by))) for ch in c[:3])
    return rgb + (c[3] if len(c) > 3 else 255,)


def case(px):
    """The lintel, both jambs and the sill."""
    for x in range(32):
        px[(x, 0)] = CASE[4]
        px[(x, 1)] = CASE[0] if grain(x // 4, 1, 2) else CASE[1]
        px[(x, 2)] = CASE[2] if grain(x // 3, 2, 5) else CASE[3]
        px[(x, 3)] = CASE[4]
    for y in range(4, 32):
        for x0, cols in ((0, (CASE[4], CASE[1], CASE[2], CASE[4])), (28, (CASE[4], CASE[2], CASE[3], CASE[4]))):
            for i, c in enumerate(cols):
                if 0 < i < 3 and grain(x0 + i, y // 4, 9) == 0:
                    c = CASE[3]
                px[(x0 + i, y)] = c
    # the pegs that pin the joints
    for x in (2, 29):
        px[(x, 2)] = CASE[4]
    # the sill
    for x in range(LEFT, RIGHT + 1):
        px[(x, SILL)] = STONE[3] if grain(x // 2, 0, 4) else STONE[4]
    return {k: v + (255,) for k, v in px.items()}


def door(kind, width=LEAF_W, draw_in=0):
    """One frame: the case and the leaf showing `width` wide, its free edge
    drawn in by `draw_in` at top and bottom."""
    px = case({})
    leaf = LEAVES[kind]
    # the doorway behind the leaf: shade under the lintel and beside the leaf
    if width < LEAF_W:
        for x in range(LEFT + width, RIGHT + 1):
            px[(x, TOP)] = (0, 0, 0, 110)
            px[(x, TOP + 1)] = (0, 0, 0, 55)
        for y in range(TOP, SILL):
            if LEFT + width <= RIGHT:
                px[(LEFT + width, y)] = (0, 0, 0, 80 if width > OPEN[0] else 55)
    dark = 0.0 if width == LEAF_W else 0.08 + 0.42 * (LEAF_W - width) / (LEAF_W - OPEN[0])
    for i in range(width):
        u = i if width == LEAF_W else int(round(i * (LEAF_W - 1) / (width - 1)))
        cut = int(round(draw_in * i / (width - 1))) if width > 1 else 0
        tall = LEAF_H - 2 * cut
        for j in range(tall):
            v = j if not cut else int(round(j * (LEAF_H - 1) / (tall - 1)))
            c = leaf(u, v)
            px[(LEFT + i, TOP + cut + j)] = shade(c, dark)
        if cut:     # the doorway shows above the drawn-in edge
            for y in range(TOP, TOP + cut):
                px[(LEFT + i, y)] = (0, 0, 0, 110 if y == TOP else 55)
    return px


def image(px):
    im = Image.new('RGBA', (32, 32))
    for (x, y), c in px.items():
        im.putpixel((x, y), c)
    return im


def states():
    """[(state, frames, delay, loop)] in sheet order."""
    out = []
    for kind in ('private', 'housedoor'):
        swing = [door(kind, w, d) for w, d in SWING]
        out += [
            (kind, [door(kind)], 0, 0),
            (kind + 'opening', swing, 2, 1),
            (kind + 'open', [door(kind, *OPEN)], 0, 0),
            (kind + 'closing', swing[::-1], 2, 1),
        ]
    return out


def build():
    frames = [fr for _, frs, _, _ in states() for fr in frs]
    cols = int(len(frames) ** 0.5 + 0.999)
    rows = (len(frames) + cols - 1) // cols
    im = Image.new('RGBA', (cols * 32, rows * 32))
    for i, fr in enumerate(frames):
        im.paste(image(fr), ((i % cols) * 32, (i // cols) * 32))
    text = '# BEGIN DMI\nversion = 4.0\n\twidth = 32\n\theight = 32\n'
    for name, frs, delay, loop in states():
        text += 'state = "%s"\n\tdirs = 1\n\tframes = %d\n' % (name, len(frs))
        if len(frs) > 1:
            text += '\tdelay = %s\n' % ','.join([str(delay)] * len(frs))
            if loop:
                text += '\tloop = %d\n' % loop
    text += '# END DMI\n'
    return im, text


def write_dmi():
    im, text = build()
    meta = PngImagePlugin.PngInfo()
    meta.add_text('Description', text, zip=True)
    im.save(SHEET, 'PNG', pnginfo=meta, optimize=True)


def check():
    im, text = build()
    old = Image.open(SHEET)
    return old.info.get('Description') == text and old.convert('RGBA').tobytes() == im.tobytes()


def old_frames(state):
    """The frames of one state of the sheet both doors used to share, tinted
    by the wood colour as the game drew them."""
    sheet = Image.open(OLD_SHEET)
    rgba = sheet.convert('RGBA')
    cols = rgba.size[0] // 32
    at, name, dirs, frames = 0, None, 1, 1
    for row in sheet.info['Description'].split('\n') + ['state = ""']:
        row = row.strip()
        if row.startswith('state = '):
            if name == state:
                out = []
                for n in range(frames):
                    i = at + n * dirs
                    fr = rgba.crop(((i % cols) * 32, (i // cols) * 32, (i % cols) * 32 + 32, (i // cols) * 32 + 32))
                    r, g, b, a = fr.split()
                    out.append(Image.merge('RGBA', tuple(ch.point(lambda v, t=t: v * t // 255) for ch, t in zip((r, g, b), OLD_TINT)) + (a,)))
                return out
            if name is not None:
                at += dirs * frames
            name, dirs, frames = row[9:-1], 1, 1
        elif row.startswith('dirs = '):
            dirs = int(row[7:])
        elif row.startswith('frames = '):
            frames = int(row[9:])
    raise KeyError(state)


def preview(path, scale=5):
    """Before and after, each door closed, through its swing and open, set in a wall."""
    floor, wall, ink, pad, label = (150, 118, 82, 255), (104, 100, 96, 255), (236, 236, 228), 6, 14
    cell = 32 * scale + pad

    def tile(im):
        t = Image.new('RGBA', (48, 32), wall)
        t.paste(Image.new('RGBA', (32, 32), floor), (8, 0))
        t.alpha_composite(im, (8, 0))
        return t.resize((48 * scale, 32 * scale), Image.NEAREST)

    rows = []
    for kind, title in (('private', 'wooden privacy door'), ('housedoor', 'wooden house door')):
        rows.append(('before: ' + title, [old_frames(kind)[0]] + old_frames(kind + 'opening')[1::2] + [old_frames(kind + 'open')[0]]))
        new = dict((n, frs) for n, frs, _, _ in states())
        rows.append(('after: ' + title, [image(new[kind][0])] + [image(f) for f in new[kind + 'opening'][1::2]] + [image(new[kind + 'open'][0])]))
    wide = 48 * scale + pad
    out = Image.new('RGBA', (pad + 5 * wide + 3 * 70, label + len(rows) * (cell + label) + pad), (24, 24, 24, 255))
    dr = ImageDraw.Draw(out)
    y = 2
    for title, frs in rows:
        dr.text((pad, y), title + ' - closed, three steps of the swing, open; then actual size', fill=ink)
        for i, fr in enumerate(frs):
            out.paste(tile(fr), (pad + i * wide, y + label))
        for i, fr in enumerate((frs[0], frs[2], frs[-1])):
            small = Image.new('RGBA', (32, 32), floor)
            small.alpha_composite(fr)
            out.paste(small.resize((64, 64), Image.NEAREST), (pad + 5 * wide + i * 70, y + label))
        y += cell + label
    out.save(path)


if __name__ == '__main__':
    if '--check' in sys.argv:
        if not check():
            sys.exit('stale sheet: ' + str(SHEET))
        print('house doors sheet matches')
    else:
        write_dmi()
    if '--preview' in sys.argv:
        preview(sys.argv[sys.argv.index('--preview') + 1])
