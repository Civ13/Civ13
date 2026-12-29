"""Hand-placed sprites for rolled metal in icons/obj/rolled_metal.dmi: beams,
sheets and steel pipes from the rolling mill, the metal pillar, and sheet metal
roofing with its roof. Every pixel is placed by this script from a fixed
palette (Pillow only); no external or generated artwork. The pipes are those
of create_sand_casting.py in steel.

Run with Pillow to write the sheet. `--check` verifies the committed sheet,
`--preview <png>` writes an 8x review sheet on grass.
Released under Civ13 AGPL-3.0.
"""
import sys
from pathlib import Path
from PIL import Image, PngImagePlugin

sys.path.insert(0, str(Path(__file__).resolve().parent))
from create_sand_casting import Canvas, tubes  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
SHEET = ROOT / 'icons/obj/rolled_metal.dmi'
SIZE = 32
COLUMNS = 6

EDGE = (32, 34, 40)
STEEL = [(178, 184, 192), (146, 152, 162), (114, 120, 130), (82, 88, 98)]
# The roof keeps close tones, so that a whole roof of it stays quiet.
ROOF = [(140, 146, 152), (132, 138, 144), (122, 128, 134), (98, 104, 112)]
NORTH, SOUTH, EAST, WEST = 1, 2, 4, 8


def beam(c, x, y, length):
    """An I beam lying on its side, seen a little from above, its end to the left."""
    for i in range(length):
        c.put(x + i, y, STEEL[0])
        c.put(x + i, y + 1, STEEL[1])
        c.put(x + i, y + 2, STEEL[3])
        c.put(x + i, y + 3, STEEL[2])
        c.put(x + i, y + 4, STEEL[2])
        c.put(x + i, y + 5, STEEL[1])
        c.put(x + i, y + 6, STEEL[3])
    for dy, wide in ((0, 3), (1, 3), (2, 1), (3, 1), (4, 1), (5, 3), (6, 3)):
        for dx in range(3):
            c.put(x + dx, y + dy, STEEL[0] if wide == 3 or dx == 1 else EDGE)


def beams(places):
    c = Canvas()
    for x, y in places:
        beam(c, x, y, 26)
    c.outline(EDGE)
    return c


def sheets(count):
    """Thin plates in a pile, the upper face lit."""
    c = Canvas()
    foot = 24
    for i in range(count):
        y = foot - i * 2
        shift = (i * 5) % 3 - 1
        for row in range(10):
            left = 9 - row * 5 // 9 + shift
            right = 28 - row * 5 // 9 + shift
            for x in range(left, right + 1):
                shine = (x + row * 2) % 23 in (4, 5, 6)
                c.put(x, y - 10 + row, STEEL[0] if shine else STEEL[1])
        for x in range(4 + shift, 24 + shift):
            c.put(x, y, STEEL[3])
    c.outline(EDGE)
    return c


def steel_pipes():
    c = Canvas()
    tubes(c, STEEL, 13, 4)
    c.outline(EDGE)
    return c


def pillar():
    """A beam on end between a head plate and a foot plate."""
    c = Canvas()
    for y in range(4, 28):
        for x, tone in ((11, 0), (12, 1), (13, 3), (14, 2), (15, 2), (16, 2), (17, 2), (18, 3), (19, 1), (20, 2)):
            c.put(x, y, STEEL[tone])
    for top in (1, 28):
        for x in range(8, 24):
            c.put(x, top, STEEL[0])
            c.put(x, top + 1, STEEL[1])
            c.put(x, top + 2, STEEL[3])
    for x in (9, 22):
        c.put(x, 29, EDGE)
        c.put(x, 2, EDGE)
    c.outline(EDGE)
    return c


def roofing():
    """A bundle of folded sheets with raised seams."""
    c = Canvas()
    for i, y in enumerate((20, 13)):
        for row in range(7):
            for x in range(4 + i, 27 + i):
                seam = (x - i) % 8 == 6
                c.put(x, y + row, STEEL[0] if seam else STEEL[3] if row == 6 else STEEL[2] if (x - i) % 8 == 7 else STEEL[1])
    c.outline(EDGE)
    return c


def roof(joins):
    """One tile of roof: folded seams running down it, and an edge on each side where the roof ends."""
    c = Canvas()
    for y in range(SIZE):
        for x in range(SIZE):
            fold = x % 16
            c.put(x, y, ROOF[0] if fold == 7 else ROOF[2] if fold == 8 else ROOF[1])
    for i in range(SIZE):
        for side, near, inner in ((NORTH, (i, 0), (i, 1)), (SOUTH, (i, 31), (i, 30)), (EAST, (31, i), (30, i)), (WEST, (0, i), (1, i))):
            if not joins & side:
                c.put(*inner, ROOF[2])
                c.put(*near, ROOF[3])
    return c


STATES = [
    ('metal_beam', lambda: beams([(3, 14)])),
    ('metal_beam_2', lambda: beams([(4, 9), (2, 17)])),
    ('metal_beam_3', lambda: beams([(5, 4), (3, 12), (1, 20)])),
    ('sheet_metal', lambda: sheets(1)),
    ('sheet_metal_2', lambda: sheets(3)),
    ('sheet_metal_3', lambda: sheets(6)),
    ('steel_pipes', steel_pipes),
    ('metal_pillar', pillar),
    ('sheet_roofing', roofing),
] + [('roof_%d' % n, lambda n=n: roof(n)) for n in range(16)]


def build():
    frames, text = [], '# BEGIN DMI\nversion = 4.0\n\twidth = 32\n\theight = 32\n'
    for name, make in STATES:
        frames.append(make().im)
        text += f'state = "{name}"\n\tdirs = 1\n\tframes = 1\n'
    rows = (len(frames) + COLUMNS - 1) // COLUMNS
    im = Image.new('RGBA', (COLUMNS * SIZE, rows * SIZE))
    for i, frame in enumerate(frames):
        im.paste(frame, (i % COLUMNS * SIZE, i // COLUMNS * SIZE))
    return im, text + '# END DMI\n'


def preview(path, scale=8):
    im, _ = build()
    out = Image.new('RGBA', im.size, (98, 122, 78, 255))
    out.alpha_composite(im)
    out.resize((im.width * scale // 2, im.height * scale // 2), Image.NEAREST).save(path)


if __name__ == '__main__':
    sheet, description = build()
    if '--check' in sys.argv:
        old = Image.open(SHEET)
        if old.info.get('Description') != description or old.convert('RGBA').tobytes() != sheet.tobytes():
            sys.exit('stale sheet: ' + str(SHEET))
        print('rolled metal sheet matches')
    else:
        meta = PngImagePlugin.PngInfo()
        meta.add_text('Description', description, zip=True)
        sheet.save(SHEET, 'PNG', pnginfo=meta, optimize=True)
    if '--preview' in sys.argv:
        preview(sys.argv[sys.argv.index('--preview') + 1])
