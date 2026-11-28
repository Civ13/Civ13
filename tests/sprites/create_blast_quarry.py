"""Hand-placed sprites for blast quarrying in icons/obj/blast_quarry.dmi.

The blasted rock cluster is a heap of angular, freshly broken blocks that
dwindles as it is worked: `cluster_<rock>4` (the tall heap a hard band
leaves) down to `cluster_<rock>1` (the last two blocks and their chips), in
ordinary grey stone, marble and sandstone, coloured like the blocks in
`icons/obj/materials.dmi`. The same blocks stand in the same places in
every stage, so a heap loses its top first and never jumps about.

`vein_<ore><stage>` is an overlay of ore streaks for a cluster that still
holds ore-bearing rubble; its pixels lie only on the faces of that stage's
blocks. `rubble_<ore>` with its `_2` and `_3` piles is the ore-bearing
rubble a cluster gives up: grey chunks with the same streaks. The streak
colours come from each ore's own sprite. Plain `rubble` is the untyped base.

Every pixel is placed by this script from the fixed palettes below (Pillow
only); no external or generated artwork. Run it to write the sheet.
`--check` verifies the committed sheet, `--preview <png>` writes a 4x review
sheet on dirt with every row again at game size.
Released under Civ13 AGPL-3.0.
"""
import math
import sys
from pathlib import Path
from PIL import Image, ImageDraw

sys.path.insert(0, str(Path(__file__).resolve().parent))
from create_clay_lime_fire import grain  # noqa: E402
from create_tatara import DIRT, ground  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
DMI = ROOT / 'icons/obj/blast_quarry.dmi'
SIZE = 32

# rock: glint, lit, mid, shade, deep, then the outline
ROCKS = {
    'stone': [(226, 226, 226), (204, 204, 204), (172, 172, 172),
              (134, 134, 134), (100, 100, 100), (52, 52, 54)],
    'marble': [(255, 255, 255), (244, 242, 235), (222, 219, 210),
               (192, 189, 180), (154, 150, 141), (92, 88, 82)],
    'sandstone': [(232, 212, 184), (214, 184, 142), (192, 152, 98),
                  (158, 118, 70), (122, 88, 50), (66, 44, 26)],
}
# the host rock of loose rubble: a little darker, so pale ores still show
RUBBLE = [(206, 206, 204), (180, 180, 178), (148, 148, 148),
          (114, 114, 116), (86, 86, 90), (44, 44, 48)]

# ore streaks: bright, body, dark - taken from each ore's own sprite
ORES = {
    'copper': [(214, 140, 66), (78, 137, 112), (136, 85, 38)],
    'tin': [(240, 214, 170), (150, 100, 62), (68, 42, 30)],
    'iron': [(158, 62, 54), (121, 47, 47), (75, 20, 20)],
    'zinc': [(240, 248, 240), (146, 194, 180), (70, 112, 116)],
    'coal': [(58, 58, 62), (23, 23, 23), (10, 10, 10)],
    'lead': [(204, 210, 224), (104, 112, 130), (44, 48, 62)],
    'saltpeter': [(255, 240, 190), (255, 219, 125), (176, 160, 104)],
    'sulphur': [(255, 232, 60), (255, 204, 0), (188, 131, 5)],
    'silver': [(255, 255, 255), (220, 224, 232), (104, 108, 120)],
    'gold': [(255, 222, 96), (249, 181, 21), (160, 96, 5)],
    'diamond': [(200, 246, 252), (0, 225, 240), (0, 140, 186)],
    'bauxite': [(236, 204, 144), (196, 136, 72), (140, 64, 40)],
    'nickel': [(230, 198, 122), (194, 158, 86), (106, 82, 48)],
    'cobalt': [(244, 176, 204), (204, 118, 160), (112, 104, 140)],
    'chromite': [(120, 116, 124), (60, 58, 66), (24, 22, 28)],
    'obsidian': [(110, 108, 112), (39, 36, 33), (13, 12, 11)],
}
# the untyped base: a dull rusty streak
PLAIN = [(150, 124, 100), (116, 92, 76), (72, 58, 52)]

# The heap, back to front: (cx, cy, rx, ry, seed, smallest stage it is in).
HEAP = [
    (16.0, 7.5, 3.6, 3.2, 11, 4),
    (12.5, 11.5, 4.4, 3.8, 12, 4),
    (20.0, 12.0, 4.2, 3.6, 13, 4),
    (16.5, 14.5, 4.0, 3.4, 14, 3),
    (9.0, 17.5, 4.6, 4.0, 15, 3),
    (23.5, 17.5, 4.4, 3.8, 16, 3),
    (16.0, 19.5, 4.8, 4.0, 17, 2),
    (5.5, 23.5, 3.6, 3.4, 18, 3),
    (27.0, 23.5, 3.4, 3.2, 19, 2),
    (11.0, 24.0, 4.6, 3.8, 20, 1),
    (21.0, 24.5, 4.4, 3.6, 21, 2),
    (16.5, 26.5, 2.6, 2.2, 22, 1),
]
# chips on the ground: (x, y, smallest stage that hides it under the heap)
CHIPS = [(3, 27, 9), (7, 29, 9), (13, 30, 9), (24, 29, 9), (29, 27, 9),
         (27, 29, 9), (20, 29, 9), (5, 21, 3), (25, 21, 2), (22, 23, 2),
         (8, 19, 3), (18, 21, 2), (27, 24, 2), (4, 25, 3)]
# rubble piles by size
PILES = {
    '': [(14.0, 19.0, 5.0, 4.2, 31), (21.5, 22.0, 3.0, 2.6, 32)],
    '_2': [(17.0, 15.5, 4.4, 3.8, 33), (11.0, 20.5, 4.8, 4.0, 34),
           (21.5, 21.0, 4.2, 3.6, 35), (16.0, 24.5, 2.6, 2.2, 36)],
    '_3': [(16.0, 10.5, 4.0, 3.4, 37), (11.5, 15.0, 4.6, 3.8, 38),
           (20.5, 15.5, 4.4, 3.8, 39), (7.5, 21.5, 4.4, 3.8, 40),
           (24.5, 21.5, 4.2, 3.6, 41), (16.0, 22.5, 4.8, 3.8, 42),
           (12.0, 26.0, 2.4, 2.0, 43), (21.0, 26.0, 2.2, 1.8, 44)],
}
PILE_CHIPS = {'': [(9, 24), (24, 25)], '_2': [(6, 24), (26, 25), (20, 27)],
              '_3': [(3, 25), (28, 26), (17, 28)]}


def rnd(seed, n):
    """A fixed value in 0..1, the same on every run."""
    return grain(seed * 13 + n, n * 7 + 3, seed) / 10.0


def side(p, a, b):
    return (b[0] - a[0]) * (p[1] - a[1]) - (b[1] - a[1]) * (p[0] - a[0])


def block(cx, cy, rx, ry, seed):
    """One broken block as {(x, y): tone 0..4}: flat facets round a high
    corner, lit from the top left."""
    n = 6 + (seed % 2)
    turn = rnd(seed, 0) * 6.283
    verts = []
    for i in range(n):
        a = turn + 6.283 * (i + (rnd(seed, i + 1) - 0.5) * 0.5) / n
        r = 0.8 + 0.3 * rnd(seed, i + 20)
        verts.append((cx + math.cos(a) * rx * r, cy + math.sin(a) * ry * r))
    peak = (cx - rx * (0.15 + 0.2 * rnd(seed, 40)),
            cy - ry * (0.2 + 0.2 * rnd(seed, 41)))
    tones = []
    for i in range(n):
        a, b = verts[i], verts[(i + 1) % n]
        mx, my = (a[0] + b[0]) / 2 - peak[0], (a[1] + b[1]) / 2 - peak[1]
        d = math.hypot(mx, my) or 1.0
        light = (-0.55 * mx - 0.84 * my) / d
        tones.append(1 if light > 0.35 else 2 if light > -0.35 else
                     3 if light > -0.88 else 4)
    out = {}
    for y in range(int(cy - ry - 2), int(cy + ry + 3)):
        for x in range(int(cx - rx - 2), int(cx + rx + 3)):
            p = (x + 0.5, y + 0.5)
            for i in range(n):
                a, b = verts[i], verts[(i + 1) % n]
                s = (side(p, peak, a), side(p, a, b), side(p, b, peak))
                if min(s) >= 0 or max(s) <= 0:
                    out[(x, y)] = tones[i]
                    break
    # a glint along the high corner, and a little grit in the faces
    for (x, y), t in list(out.items()):
        if t == 1 and (x, y - 1) not in out and grain(x, y, seed) < 5:
            out[(x, y)] = 0
        elif t in (2, 3) and grain(x, y, seed + 5) == 0:
            out[(x, y)] = t + 1
    return out


class Pile:
    """Blocks laid back to front, each ringed by the outline colour."""

    def __init__(self, pal):
        self.pal = pal
        self.px = {}
        self.face = {}   # (x, y) -> index of the block whose face shows

    def put(self, x, y, c):
        # keep 1px clear all round the tile
        if 1 <= x < SIZE - 1 and 1 <= y < SIZE - 1:
            self.px[(x, y)] = c
            self.face.pop((x, y), None)

    def add(self, spec, index):
        lump = block(*spec)
        for (x, y) in lump:
            for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                if (x + dx, y + dy) not in lump:
                    self.put(x + dx, y + dy, self.pal[5])
        for (x, y), t in lump.items():
            self.put(x, y, self.pal[t])
            if (x, y) in self.px:
                self.face[(x, y)] = index

    def chip(self, x, y):
        if (x, y) in self.px:
            return
        self.put(x, y, self.pal[2])
        if (x + 1, y) not in self.px:
            self.put(x + 1, y, self.pal[4])

    def inner(self, x, y):
        """A face pixel with the same block all round it."""
        i = self.face.get((x, y))
        return i is not None and all(
            self.face.get((x + dx, y + dy)) == i
            for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)))

    def veins(self, ore, seed, share=1.0):
        """Short streaks of ore on the block faces: {(x, y): colour}."""
        out = {}
        blocks = sorted(set(self.face.values()))
        for i in blocks:
            if rnd(seed + i, 3) > share:
                continue
            spots = sorted(p for p, b in self.face.items()
                           if b == i and self.inner(*p))
            if len(spots) < 6:
                continue
            for k in range(1 + (len(spots) > 26)):
                x, y = spots[int(rnd(seed + i, 5 + k) * 0.999 * len(spots))]
                lean = 1 if rnd(seed + i, 9 + k) < 0.5 else -1
                run = [(x, y), (x + 1, y + lean), (x + 2, y + lean),
                       (x + 1, y), (x - 1, y - lean)]
                for j, p in enumerate(run[:3 + int(rnd(seed + i, 12 + k) * 2.9)]):
                    if self.inner(*p):
                        out[p] = ore[0 if j == 0 else 1 if j < 3 else 2]
                under = (x + 1, y + lean + 1)
                if self.inner(*under) and under not in out:
                    out[under] = ore[2]
        return out

    def image(self, extra=None):
        im = Image.new('RGBA', (SIZE, SIZE))
        for (x, y), c in self.px.items():
            im.putpixel((x, y), c + (255,))
        for (x, y), c in (extra or {}).items():
            im.putpixel((x, y), c + (255,))
        return im


def cluster(rock, stage):
    f = Pile(ROCKS[rock])
    for i, spec in enumerate(HEAP):
        if stage >= spec[5]:
            f.add(spec[:5], i)
    for x, y, hidden in CHIPS:
        if stage < hidden:
            f.chip(x, y)
    return f


def rubble(size):
    f = Pile(RUBBLE)
    for i, spec in enumerate(PILES[size]):
        f.add(spec, i)
    for x, y in PILE_CHIPS[size]:
        f.chip(x, y)
    return f


def overlay(pixels):
    im = Image.new('RGBA', (SIZE, SIZE))
    for (x, y), c in pixels.items():
        im.putpixel((x, y), c + (255,))
    return im


def build():
    """{state: image}, in sheet order."""
    states = {}
    heaps = {}
    for rock in ROCKS:
        for stage in (4, 3, 2, 1):
            heaps[stage] = cluster(rock, stage)
            states['cluster_%s%d' % (rock, stage)] = heaps[stage].image()
    for ore, pal in ORES.items():
        for stage in (4, 3, 2, 1):
            # the faces are the same for every rock, so one overlay serves
            states['vein_%s%d' % (ore, stage)] = overlay(
                heaps[stage].veins(pal, 50, share=0.7))
    for ore, pal in [('', PLAIN)] + list(ORES.items()):
        for size in PILES:
            f = rubble(size)
            name = 'rubble%s%s' % ('_' + ore if ore else '', size)
            states[name] = f.image(f.veins(pal, 70))
    return states


def render(states):
    cols = math.ceil(math.sqrt(len(states)))
    sheet = Image.new('RGBA', (cols * SIZE, math.ceil(len(states) / cols) * SIZE))
    text = '# BEGIN DMI\nversion = 4.0\n\twidth = %d\n\theight = %d\n' % (SIZE, SIZE)
    for i, (name, im) in enumerate(states.items()):
        sheet.paste(im, ((i % cols) * SIZE, (i // cols) * SIZE))
        text += 'state = "%s"\n\tdirs = 1\n\tframes = 1\n' % name
    return sheet, text + '# END DMI\n'


def write_dmi(path, states):
    from PIL import PngImagePlugin
    sheet, text = render(states)
    meta = PngImagePlugin.PngInfo()
    meta.add_text('Description', text, zip=True)
    sheet.save(path, format='PNG', pnginfo=meta, optimize=True)


def check(path, states):
    sheet, text = render(states)
    if not Path(path).is_file():
        return ['%s is missing' % path]
    with Image.open(path) as im:
        have_text = im.info.get('Description', '')
        have = im.convert('RGBA')
    problems = []
    if have_text != text:
        problems.append('state metadata differs')
    if have.size != sheet.size or have.tobytes() != sheet.tobytes():
        problems.append('pixels differ')
    for stage in (4, 3, 2, 1):
        faces = cluster('stone', stage)
        for ore in ORES:
            vein = states['vein_%s%d' % (ore, stage)]
            if not vein.getbbox():
                problems.append('vein_%s%d is empty' % (ore, stage))
            for y in range(SIZE):
                for x in range(SIZE):
                    if vein.getpixel((x, y))[3] and not faces.inner(x, y):
                        problems.append('vein_%s%d leaves the faces at %d,%d'
                                        % (ore, stage, x, y))
    return problems


def write_preview(path, states, scale=4):
    cell = SIZE * scale
    pad, label = 6, 12
    rows = []
    for rock in ROCKS:
        rows.append([('%s %d' % (rock, s), [states['cluster_%s%d' % (rock, s)]])
                     for s in (4, 3, 2, 1)])
    for group in (('iron', 'gold', 'coal', 'copper'),
                  ('silver', 'diamond', 'sulphur', 'cobalt')):
        rows.append([('%s + %s' % (rock, ore),
                      [states['cluster_%s%d' % (rock, s)], states['vein_%s%d' % (ore, s)]])
                     for ore, rock, s in zip(group, ('stone', 'stone', 'marble', 'sandstone'),
                                             (4, 3, 4, 2))])
    names = [''] + list(ORES)
    for at in range(0, len(names), 3):
        row = []
        for ore in names[at:at + 3]:
            for size in PILES:
                name = 'rubble%s%s' % ('_' + ore if ore else '', size)
                row.append((name, [states[name]]))
        rows.append(row)
    wide = max(len(r) for r in rows)
    sheet = Image.new('RGBA', (pad + wide * (cell + pad) + wide * (SIZE + 2) + pad,
                               pad + len(rows) * (cell + label + pad)), (46, 44, 42, 255))
    draw = ImageDraw.Draw(sheet)
    dirt = ground(DIRT, 1)
    for r, row in enumerate(rows):
        y = pad + r * (cell + label + pad)
        for c, (name, layers) in enumerate(row):
            x = pad + c * (cell + pad)
            tile = dirt.copy()
            for im in layers:
                tile.alpha_composite(im)
            sheet.paste(tile.resize((cell, cell), Image.NEAREST), (x, y))
            draw.text((x, y + cell), name, fill=(220, 214, 200, 255))
        # the whole row again at game size
        x = pad + wide * (cell + pad)
        for c, (_, layers) in enumerate(row):
            tile = dirt.copy()
            for im in layers:
                tile.alpha_composite(im)
            sheet.paste(tile, (x + c * (SIZE + 2), y))
    sheet.save(path)


def main():
    states = build()
    if '--check' in sys.argv:
        problems = check(DMI, states)
        for p in problems:
            print('blast_quarry.dmi: ' + p)
        if problems:
            sys.exit(1)
        print('blast_quarry.dmi matches (%d states)' % len(states))
    else:
        write_dmi(DMI, states)
    if '--preview' in sys.argv[1:-1]:
        write_preview(sys.argv[sys.argv.index('--preview') + 1], states)


if __name__ == '__main__':
    main()
