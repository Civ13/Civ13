"""Original hand-placed art for the wild bamboo clumps.

Every pixel comes from the fixed palettes and the stand tables in this file;
there is no external, traced or generated artwork. The small variation between
culms comes from a fixed-seed counter (roll), so every run draws the same
sheet. Released under Civ13's AGPL-3.0 licence. Run with Pillow from the
repository root:

    python3 tests/sprites/create_bamboo.py [--check] [--preview sheet.png [--before old.dmi]]

It writes icons/obj/flora/bamboo.dmi (64x96 cells, one direction):

- "bamboowall1".."bamboowall3": a broad clump of standing bamboo.
- "bamboowall_single1".."bamboowall_single3": a slim clump.
- "bamboowall_destroyed", "bamboowall_single_destroyed": the cut stools.

Each clump stands on the middle of its cell (pixel column 32), so
/obj/structure/wild/bamboo shifts the sprite 16 pixels west to centre it on
its tile (tests/sprites/test_bamboo_sheet.py pins that). The sun shadow is
this sprite laid over (code/modules/1713/sun_shadows.dm), so the foot of every
state stays centred too. Light comes from the top-left, as on the trees. To
change the look, edit this script and rerun it; do not hand-edit the sheet.
"""
import sys
from pathlib import Path
from PIL import Image, ImageDraw, PngImagePlugin

ROOT = Path(__file__).resolve().parents[2]
SHEET = ROOT / 'icons/obj/flora/bamboo.dmi'
W, H, CX, FOOT = 64, 96, 32, 93


def rgb(c):
    return (int(c[1:3], 16), int(c[3:5], 16), int(c[5:7], 16), 255)


OUT = rgb('#1c2a14')
# Culm ramps run shade -> mid -> light -> highlight.
GREEN = [rgb(c) for c in ('#35561f', '#4f7f2a', '#74a83a', '#a6cf5c')]
YOUNG = [rgb(c) for c in ('#3c6426', '#5c9434', '#86bf48', '#b9e070')]
OLD = [rgb(c) for c in ('#5a5720', '#857f2e', '#b0a848', '#d6cf7a')]
BACK = [rgb(c) for c in ('#27401c', '#365a24', '#46722c', '#5a8a36')]
NODE = rgb('#22331a')
# Leaf ramps run under -> body -> lit.
LEAF = [rgb(c) for c in ('#2f5220', '#4c8a2c', '#79b83e')]
LEAF_BACK = [rgb(c) for c in ('#24401c', '#356426', '#4a8030')]
LITTER = [rgb(c) for c in ('#6b5a2c', '#8a7a40', '#4a4020')]
SHEATH = rgb('#8c6a3a')


class Roll:
    """A fixed sequence: the same numbers on every run and Python version."""

    def __init__(self, seed):
        self.n = seed * 7919 + 104729

    def __call__(self, low, high):
        self.n = (self.n * 1103515245 + 12345) % 2147483648
        return low + (self.n >> 8) % (high - low + 1)


def leaf(px, x, y, side, length, ramp):
    """A drooping lance leaf from (x, y), pointing left (-1) or right (1)."""
    for i in range(length):
        lx = x + side * i
        ly = y + (i * i) // (length + 1)
        px[(lx, ly)] = ramp[2] if (i < length - 1 and side < 0) or i == 0 else ramp[1]
        if 0 < i < length - 1:
            px[(lx, ly + 1)] = ramp[0]


def spray(px, x, y, side, roll, ramp, size):
    """A twig at a node with a fan of leaves."""
    px[(x + side, y - 1)] = ramp[0]
    px[(x + side * 2, y - 2)] = ramp[0]
    tx, ty = x + side * 2, y - 2
    for n in range(size):
        leaf(px, tx + side * (n % 2), ty - 2 + n * 2 + roll(0, 1), side, roll(4, 6), ramp)
    if size > 1:
        leaf(px, tx, ty - 3, -side, roll(3, 4), ramp)


def culm(px, base_x, base_y, height, lean, ramp, wide, roll, back=False):
    """One cane: jointed, tapering, its top arching over with leaves."""
    leaves = LEAF_BACK if back else LEAF
    gap = roll(7, 9)
    joint = roll(3, gap)
    arch = max(10, height // 5)
    x = float(base_x)
    for i in range(height):
        y = base_y - i
        left = height - i
        if left <= arch:
            x += lean * (1.0 + (arch - left) * 0.1) * 0.12       # the top bows over
        else:
            x += lean * 0.045
        cx = int(round(x))
        width = wide if left > arch + 6 else (2 if left > 5 else 1)
        ring = (i + joint) % gap == 0 and i > 2
        for k in range(width):
            if ring:
                c = NODE
            elif (i + joint) % gap == 1 and i > 2:
                c = ramp[3] if k == 0 else ramp[2]                 # the swell above a joint
            elif width == 1:
                c = ramp[2]
            elif k == 0:
                c = ramp[2] if width == 2 else ramp[3] if (i + joint) % gap == gap // 2 else ramp[2]
            elif k == width - 1:
                c = ramp[0]
            else:
                c = ramp[1]
            px[(cx + k, y)] = c
        if not back and width > 1:
            edge = (cx + width, y)
            if edge not in px:
                px[edge] = OUT
        if ring and i > height * 0.42:
            side = -1 if (roll(0, 9) + (5 if lean < 0 else 0)) > 6 else 1
            if left <= arch:
                side = 1 if lean > 0 else -1
            at = cx if side < 0 else cx + width - 1
            spray(px, at, y, side, roll, leaves, 3 if i > height * 0.6 else 2)
            if roll(0, 2) == 0:
                spray(px, cx if side > 0 else cx + width - 1, y, -side, roll, leaves, 2)
    # the tip: a last plume of leaves
    tip_x, tip_y = int(round(x)), base_y - height
    side = 1 if lean >= 0 else -1
    leaf(px, tip_x, tip_y, side, 6, leaves)
    leaf(px, tip_x, tip_y + 2, side, 5, leaves)
    leaf(px, tip_x, tip_y - 1, -side, 4, leaves)


def ground(px, half, roll):
    """Soft shade and leaf litter at the foot."""
    for dy in range(-2, 3):
        reach = half - abs(dy) * 2
        for dx in range(-reach, reach + 1):
            at = (CX + dx, FOOT + dy)
            edge = abs(dx) > reach - 2 or abs(dy) == 2
            px[at] = (20, 28, 16, 60 if edge else 105)
    for _ in range(half // 2):
        at = (CX + roll(-half + 3, half - 3), FOOT + roll(-1, 2))
        px[at] = LITTER[roll(0, 2)]
        px[(at[0] + 1, at[1])] = LITTER[roll(0, 2)]


# Each stand lists its canes as (x offset, depth 0 back..2 front, height, lean -3..3, age).
STANDS = {
    'bamboowall1': (17, [(-14, 0, 60, -2, 'g'), (-7, 0, 76, -1, 'g'), (2, 0, 82, 1, 'g'), (11, 0, 66, 2, 'g'),
                         (-11, 1, 68, -2, 'g'), (-3, 1, 84, 0, 'o'), (6, 1, 74, 1, 'g'), (14, 1, 54, 3, 'y'),
                         (-16, 2, 44, -3, 'y'), (-6, 2, 62, -1, 'g'), (1, 2, 50, 1, 'y'), (9, 2, 58, 2, 'o')]),
    'bamboowall2': (17, [(-12, 0, 70, -2, 'g'), (-4, 0, 86, 0, 'g'), (5, 0, 78, 1, 'g'), (13, 0, 58, 3, 'g'),
                         (-15, 1, 52, -3, 'y'), (-8, 1, 78, -1, 'g'), (1, 1, 70, 1, 'g'), (10, 1, 72, 2, 'o'),
                         (-10, 2, 56, -2, 'o'), (-2, 2, 64, 0, 'g'), (6, 2, 46, 1, 'y'), (15, 2, 40, 3, 'y')]),
    'bamboowall3': (16, [(-13, 0, 78, -2, 'g'), (-5, 0, 68, -1, 'g'), (4, 0, 84, 1, 'g'), (12, 0, 72, 2, 'g'),
                         (-9, 1, 86, -1, 'g'), (-1, 1, 62, 0, 'y'), (8, 1, 80, 2, 'o'),
                         (-15, 2, 48, -3, 'g'), (-5, 2, 54, -1, 'o'), (3, 2, 66, 1, 'g'), (12, 2, 44, 3, 'y')]),
    'bamboowall_single1': (10, [(-6, 0, 72, -2, 'g'), (3, 0, 82, 1, 'g'), (-2, 1, 78, 0, 'o'), (7, 1, 60, 2, 'g'),
                                (-8, 2, 46, -3, 'y'), (1, 2, 56, 1, 'g')]),
    'bamboowall_single2': (9, [(-4, 0, 84, -1, 'g'), (5, 0, 66, 2, 'g'), (-7, 1, 62, -2, 'g'), (1, 1, 74, 1, 'g'),
                               (-2, 2, 48, -1, 'y'), (6, 2, 42, 3, 'o')]),
    'bamboowall_single3': (10, [(-7, 0, 64, -2, 'g'), (0, 0, 76, 0, 'g'), (6, 0, 70, 2, 'g'), (-3, 1, 86, -1, 'g'),
                                (4, 1, 58, 1, 'o'), (-8, 2, 40, -3, 'y'), (1, 2, 52, 1, 'y')]),
}
AGES = {'g': GREEN, 'y': YOUNG, 'o': OLD}


def stand(name):
    half, canes = STANDS[name]
    canes = [(dx * 4 // 5,) + tuple(rest) for dx, *rest in canes]
    roll = Roll(sum(ord(c) for c in name))
    px = {}
    ground(px, half, roll)
    for depth in (0, 1, 2):
        for dx, d, height, lean, age in canes:
            if d != depth:
                continue
            ramp = BACK if depth == 0 else AGES[age]
            culm(px, CX + dx, FOOT - 2 + depth * 2, height, lean, ramp, 2 if depth == 0 or age == 'y' else 3,
                 roll, back=depth == 0)
            if depth and age != 'y':
                # a dry sheath clinging to the foot
                px[(CX + dx - 1, FOOT - 2 + depth * 2)] = SHEATH
                px[(CX + dx - 1, FOOT - 3 + depth * 2)] = SHEATH
    return px


def stools(name):
    """The clump cut down: slanted stumps, a fallen cane and litter."""
    half, canes = STANDS[name]
    canes = [(dx * 4 // 5,) + tuple(rest) for dx, *rest in canes]
    roll = Roll(sum(ord(c) for c in name) + 1)
    px = {}
    ground(px, half, roll)
    for depth in (0, 1, 2):
        for dx, d, _, _, age in canes:
            if d != depth:
                continue
            ramp = BACK if depth == 0 else AGES[age]
            base_y, tall, wide = FOOT - 2 + depth * 2, roll(3, 8), 2 if depth == 0 else 3
            for i in range(tall):
                for k in range(wide):
                    c = ramp[2] if k == 0 else ramp[0] if k == wide - 1 else ramp[1]
                    if i == tall - 1:
                        c = rgb('#d8cf8a') if k < wide - 1 else rgb('#a89c58')      # the pale cut
                    elif i == tall - 4:
                        c = NODE
                    px[(CX + dx + k, base_y - i)] = c
                if depth:
                    px[(CX + dx + wide, base_y - i)] = OUT
            px[(CX + dx, base_y - tall)] = rgb('#d8cf8a')                          # the cut slants up
    # one cane left lying across the front
    for i in range(half + 4):
        x, y = CX - half // 2 + i, FOOT + 1 - i // 6
        px[(x, y)] = NODE if i % 7 == 3 else OLD[2]
        px[(x, y + 1)] = OLD[0]
    for _ in range(4):
        leaf(px, CX + roll(-half + 2, half - 6), FOOT + roll(-3, 1), 1 if roll(0, 1) else -1, 4, LITTER)
    return px


def image(px):
    im = Image.new('RGBA', (W, H))
    for (x, y), c in px.items():
        assert 0 <= x < W and 0 <= y < H, (x, y)
        im.putpixel((x, y), c)
    return im


def states():
    """[(state, image)] in sheet order (the order the game's sheet always had)."""
    return [
        ('bamboowall1', image(stand('bamboowall1'))),
        ('bamboowall_single1', image(stand('bamboowall_single1'))),
        ('bamboowall_destroyed', image(stools('bamboowall1'))),
        ('bamboowall_single_destroyed', image(stools('bamboowall_single1'))),
        ('bamboowall2', image(stand('bamboowall2'))),
        ('bamboowall3', image(stand('bamboowall3'))),
        ('bamboowall_single2', image(stand('bamboowall_single2'))),
        ('bamboowall_single3', image(stand('bamboowall_single3'))),
    ]


def build():
    made = states()
    im = Image.new('RGBA', (4 * W, 2 * H))
    for i, (_, fr) in enumerate(made):
        im.paste(fr, ((i % 4) * W, (i // 4) * H))
    text = '# BEGIN DMI\nversion = 4.0\n\twidth = %d\n\theight = %d\n' % (W, H)
    for name, _ in made:
        text += 'state = "%s"\n\tdirs = 1\n\tframes = 1\n' % name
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


def foot_centre(fr):
    """The middle of the lowest three drawn rows, as the sun shadow reads it."""
    box = fr.getbbox()
    low = fr.crop((0, box[3] - 3, W, box[3])).getbbox()
    return (low[0] + low[2] - 1) / 2.0


def preview(path, before=None, scale=4):
    """Each state on grass, then a small grove at actual tile spacing."""
    grass, ink, pad, label = (84, 118, 62, 255), (236, 236, 228), 6, 14
    rows = []
    if before:
        old = Image.open(before).convert('RGBA')
        rows.append(('before', [old.crop(((i % 4) * W, (i // 4) * H, (i % 4) * W + W, (i // 4) * H + H))
                                for i in (0, 4, 5, 1, 6, 7)]))
    new = dict(states())
    rows.append(('after: bamboowall1-3, bamboowall_single1-3',
                 [new[n] for n in ('bamboowall1', 'bamboowall2', 'bamboowall3',
                                   'bamboowall_single1', 'bamboowall_single2', 'bamboowall_single3')]))
    rows.append(('cut: bamboowall_destroyed, bamboowall_single_destroyed',
                 [new['bamboowall_destroyed'], new['bamboowall_single_destroyed']]))
    cell_w, cell_h = W * scale + pad, H * scale + label + pad
    grove_h = (H + 3 * 32) * 2 + label + pad
    out = Image.new('RGBA', (pad + 6 * cell_w, len(rows) * cell_h + grove_h + pad), (24, 24, 24, 255))
    dr = ImageDraw.Draw(out)
    y = 2
    for title, tiles in rows:
        dr.text((pad, y), title, fill=ink)
        for i, fr in enumerate(tiles):
            t = Image.new('RGBA', (W, H), grass)
            t.alpha_composite(fr)
            out.paste(t.resize((W * scale, H * scale), Image.NEAREST), (pad + i * cell_w, y + label))
        y += cell_h
    dr.text((pad, y), 'a grove on 32px tiles, sprites centred on their tiles (2x)', fill=ink)
    field = Image.new('RGBA', (11 * 32, H + 3 * 32), grass)
    for gx in range(11):
        for gy in range(4):
            if (gx + gy) % 2 == 0:
                ImageDraw.Draw(field).rectangle((gx * 32, H - 32 + gy * 32, gx * 32 + 31, H - 1 + gy * 32),
                                                fill=(80, 113, 59, 255))
    names = [n for n in STANDS]
    plan = ['B.BB..S...B', '.BB.S...S..', 'BBBB..B.S..']
    for gy, line in enumerate(plan):
        for gx, ch in enumerate(line):
            if ch == '.':
                continue
            pick = names[(gx * 5 + gy * 3) % 3 + (3 if ch == 'S' else 0)]
            # tile (gx, gy): its bottom edge is row H + 32 * (gy + 1) of the field
            field.alpha_composite(new[pick], (gx * 32 - 16, 32 * (gy + 1)), (0, 0)) if gx else \
                field.alpha_composite(new[pick].crop((16, 0, W, H)), (0, 32 * (gy + 1)))
    out.paste(field.resize((field.width * 2, field.height * 2), Image.NEAREST), (pad, y + label))
    out.save(path)


def main():
    if '--check' in sys.argv:
        ok = check()
        print('bamboo.dmi matches' if ok else 'bamboo.dmi differs from this script')
        return 0 if ok else 1
    if '--preview' in sys.argv:
        before = sys.argv[sys.argv.index('--before') + 1] if '--before' in sys.argv else None
        preview(sys.argv[sys.argv.index('--preview') + 1], before)
        return 0
    write_dmi()
    return 0


if __name__ == '__main__':
    sys.exit(main())
