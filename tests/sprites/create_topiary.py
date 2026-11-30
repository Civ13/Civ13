"""Original scripted 32px art for garden hedges, topiary and flowerbeds.

Every pixel is placed by the shapes, rules and stamps in this file; there is
no external, traced or generated artwork. The leaf greens sit close to the
bushes in icons/obj/flora/ausflora.dmi. Light comes from the top-left.
Released under Civ13's AGPL-3.0 licence. Run with Pillow from the repository
root:

    python3 tests/sprites/create_topiary.py [--preview sheet.png]

It writes icons/obj/topiary.dmi (all states 32x32, one direction, one frame):
  hedge_untrimmed - a shaggy bush, the starting point;
  topiary_ball, topiary_cone, topiary_spiral, topiary_tiers, topiary_bird -
      the same greens clipped into neat shapes on a short trunk;
  flowerbed_soil - a full-tile tilled bed with a low stone edging;
  flowerbed_leaves - overlay: stems and leaves of twelve plants;
  flowerbed_bloom - overlay: petals only, in white and light greys, for the
      game to tint with the chosen flower colour;
  flowerbed_wilted - overlay: brown dry stems in the same places.

To change the look, edit this script and rerun it; do not hand-edit the DMI.
"""
import sys
from pathlib import Path
from PIL import Image, ImageDraw, PngImagePlugin

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / 'icons/obj/topiary.dmi'
S = 32

LEAF = ((150, 178, 62), (104, 146, 40), (68, 108, 30), (40, 72, 24))   # light, mid, dark, outline
TRUNK = ((112, 82, 44), (78, 52, 24), (48, 30, 12))
SOIL = ((122, 88, 56), (98, 68, 42), (74, 50, 32), (52, 36, 24))
STONE = ((176, 172, 162), (140, 136, 128), (100, 97, 92), (66, 64, 62))
STEM = ((120, 168, 60), (72, 124, 40), (44, 84, 30))
DRY = ((176, 140, 84), (132, 98, 54), (88, 62, 36))
PETAL = ((255, 255, 255), (232, 232, 232), (198, 198, 198), (160, 160, 160))

# Plant positions in the bed (x of the stem, y of the soil line), back row first.
PLANTS = [(x + (3 if row % 2 else 0), y) for row, y in enumerate((11, 19, 27)) for x in (5, 12, 19, 26)]
PLANTS = [(min(x, 27), y) for x, y in PLANTS]


def px(img, x, y, colour):
    if 0 <= x < S and 0 <= y < S:
        img.putpixel((x, y), colour if len(colour) == 4 else colour + (255,))


def stamp(img, left, top, rows, key):
    for y, row in enumerate(rows):
        for x, ch in enumerate(row):
            if ch != '.':
                px(img, left + x, top + y, key[ch])


def write_dmi(path, states, cols=5):
    """states: name -> image, or name -> list of images (one per direction, S N E W)."""
    frames = []
    text = '# BEGIN DMI\nversion = 4.0\n\twidth = %d\n\theight = %d\n' % (S, S)
    for name, value in states.items():
        tiles = value if isinstance(value, list) else [value]
        frames.extend(tiles)
        text += 'state = "%s"\n\tdirs = %d\n\tframes = 1\n' % (name, len(tiles))
    text += '# END DMI\n'
    sheet = Image.new('RGBA', (S * cols, S * ((len(frames) + cols - 1) // cols)))
    for i, tile in enumerate(frames):
        sheet.paste(tile, ((i % cols) * S, (i // cols) * S))
    meta = PngImagePlugin.PngInfo()
    meta.add_text('Description', text, zip=True)
    sheet.save(path, format='PNG', pnginfo=meta, optimize=True)


def tint(img, colour):
    """What BYOND's `color` does: multiply every channel."""
    out = img.copy()
    p = out.load()
    for y in range(S):
        for x in range(S):
            r, g, b, a = p[x, y]
            p[x, y] = (r * colour[0] // 255, g * colour[1] // 255, b * colour[2] // 255, a)
    return out


def layer(*tiles):
    out = Image.new('RGBA', (S, S))
    for tile in tiles:
        out.alpha_composite(tile)
    return out


def preview(tiles, out, scale=4, per=4):
    """(label, image) tiles at 4x and 1x, each on a dark and a light ground."""
    grounds = ((34, 34, 40, 255), (196, 188, 170, 255))
    cell, label_h = S * scale, 14
    cw, ch = cell * 2 + 8, cell + label_h + S + 8
    img = Image.new('RGBA', (per * cw, ((len(tiles) + per - 1) // per) * ch), (70, 70, 76, 255))
    d = ImageDraw.Draw(img)
    for i, (name, tile) in enumerate(tiles):
        x0, y0 = (i % per) * cw, (i // per) * ch
        for j, ground in enumerate(grounds):
            d.rectangle((x0 + j * cell, y0, x0 + j * cell + cell - 1, y0 + cell + label_h + S + 3), fill=ground)
            img.alpha_composite(tile.resize((cell, cell), Image.NEAREST), (x0 + j * cell, y0))
            img.alpha_composite(tile, (x0 + j * cell + cell // 2 - S // 2, y0 + cell + label_h))
        d.text((x0 + 3, y0 + cell), name, fill=(255, 255, 255, 255))
    img.save(out)


def noise(x, y, salt=0):
    return ((x * 374761393 + y * 668265263 + salt * 2147483647) ^ (x * y + 11)) * 2654435761 >> 11 & 255


def ellipse(cx, cy, rx, ry):
    return lambda x, y: ((x - cx) / rx) ** 2 + ((y - cy) / ry) ** 2 <= 1.0


def any_of(*shapes):
    return lambda x, y: any(s(x, y) for s in shapes)


def triangle(ax, ay, bx, by, cx, cy):
    def inside(x, y):
        d1 = (x - bx) * (ay - by) - (ax - bx) * (y - by)
        d2 = (x - cx) * (by - cy) - (bx - cx) * (y - cy)
        d3 = (x - ax) * (cy - ay) - (cx - ax) * (y - ay)
        return not ((d1 < 0 or d2 < 0 or d3 < 0) and (d1 > 0 or d2 > 0 or d3 > 0))
    return inside


def foliage(img, shape, salt=0, shaggy=False):
    """Fill a shape with leaves: lit from the top-left, speckled, dark rim."""
    mask = {(x, y) for y in range(S) for x in range(S) if shape(x + 0.0, y + 0.0)}
    if shaggy:   # ragged rim and stray shoots
        ragged = set()
        for x, y in mask:
            edge = any((x + dx, y + dy) not in mask for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)))
            if not (edge and noise(x, y, salt) < 96):
                ragged.add((x, y))
            if edge and noise(x, y, salt + 5) < 60:
                dx, dy = ((-1, -1), (1, -1), (0, -1), (-1, 0), (1, 0))[noise(x, y, salt + 9) % 5]
                ragged.add((x + dx, y + dy))
                if noise(x, y, salt + 3) < 110:
                    ragged.add((x + 2 * dx, y + 2 * dy))
        mask = ragged

    def run(x, y, dx, dy):
        n = 0
        while (x + dx, y + dy) in mask:
            x, y, n = x + dx, y + dy, n + 1
        return n

    for x, y in mask:
        if not (0 <= x < S and 0 <= y < S):
            continue
        to_light, to_dark = run(x, y, -1, -1), run(x, y, 1, 1)
        t = to_light / (to_light + to_dark + 0.001)
        tone = 0 if t < 0.28 else (1 if t < 0.66 else 2)
        n = noise(x, y, salt + 1)
        if n < 46:
            tone = min(2, tone + 1)
        elif n > 214:
            tone = max(0, tone - 1)
        rim = any((x + dx, y + dy) not in mask for dx, dy in ((1, 0), (0, 1)))
        lit_rim = any((x + dx, y + dy) not in mask for dx, dy in ((-1, 0), (0, -1)))
        if rim:
            tone = 3
        elif lit_rim and tone > 1:
            tone = 1
        px(img, x, y, LEAF[tone])


def trunk(img, top, bottom=29, x=15):
    for y in range(top, bottom + 1):
        px(img, x, y, TRUNK[0])
        px(img, x + 1, y, TRUNK[1])
    # a little mound of soil and a soft shadow at the foot
    stamp(img, x - 3, bottom, ('..abbc..', '.abbccd.', 'sssssssss'),
          {'a': SOIL[0], 'b': SOIL[1], 'c': SOIL[2], 'd': SOIL[3], 's': (0, 0, 0, 50)})
    px(img, x, bottom, TRUNK[1])
    px(img, x + 1, bottom, TRUNK[2])


def hedge_untrimmed():
    img = Image.new('RGBA', (S, S))
    for x in range(6, 27):
        px(img, x, 30, (0, 0, 0, 50))
    stamp(img, 13, 25, ('.ab..b.', '..abb..', '..abc..', '..abc..', '.abbcc.'),
          {'a': TRUNK[0], 'b': TRUNK[1], 'c': TRUNK[2]})
    foliage(img, any_of(ellipse(15.5, 15, 10.5, 9), ellipse(9, 18, 5.5, 6), ellipse(22, 17, 6, 7),
                        ellipse(13, 9, 6, 5.5), ellipse(20, 8.5, 4.5, 4.5)), salt=3, shaggy=True)
    return img


def topiary_ball():
    img = Image.new('RGBA', (S, S))
    trunk(img, 21)
    foliage(img, ellipse(15.5, 12.5, 9.6, 9.6), salt=1)
    return img


def topiary_cone():
    img = Image.new('RGBA', (S, S))
    trunk(img, 25)
    foliage(img, any_of(triangle(15.5, -1.5, 5.2, 25.4, 25.8, 25.4), ellipse(15.5, 24, 9.8, 2.2)), salt=2)
    return img


def topiary_spiral():
    img = Image.new('RGBA', (S, S))
    trunk(img, 2)
    cone = any_of(triangle(15.5, -2.0, 4.6, 26.4, 26.4, 26.4), ellipse(15.5, 25, 10, 2.0))
    # a helix: slanted bands of foliage with the trunk showing in the gaps
    foliage(img, lambda x, y: cone(x, y) and (y + (x - 15.5) * 0.42 + 1.5) % 7.0 < 4.6, salt=4)
    return img


def topiary_tiers():
    img = Image.new('RGBA', (S, S))
    trunk(img, 4)
    foliage(img, ellipse(15.5, 21.5, 8.6, 5.6), salt=5)
    foliage(img, ellipse(15.5, 11.5, 6.2, 4.4), salt=6)
    foliage(img, ellipse(15.5, 3.8, 3.8, 3.3), salt=7)
    return img


def topiary_bird():
    img = Image.new('RGBA', (S, S))
    trunk(img, 18)
    foliage(img, any_of(
        ellipse(14.5, 14.0, 8.4, 5.2),                       # body
        triangle(9.5, 10.5, 9.0, 16.5, 0.8, 4.2),            # raised tail
        triangle(2.0, 3.5, 0.6, 7.5, 7.5, 10.5),
        triangle(18.5, 15.0, 20.5, 6.5, 24.5, 9.5),          # neck
        ellipse(22.5, 6.6, 3.5, 3.3),                        # head
        triangle(25.0, 5.2, 25.0, 8.4, 29.6, 7.4),           # beak
    ), salt=8)
    px(img, 23, 6, LEAF[3])                                  # eye
    return img


def flowerbed_soil():
    img = Image.new('RGBA', (S, S))
    for y in range(S):
        for x in range(S):
            if x < 2 or x > 29 or y < 2 or y > 29:            # edging stones
                outer = x == 31 or y == 31
                lit = x == 0 or y == 0
                joint = ((x if (y < 2 or y > 29) else y) % 6 == 5)
                tone = 3 if joint else (0 if lit else (2 if outer else 1))
                px(img, x, y, STONE[tone])
                continue
            n = noise(x, y, 12)
            furrow = (y - 2) % 4
            tone = (2, 1, 1, 3)[furrow] if furrow in (0, 3) else (1 if n < 200 else 0)
            if furrow == 0:
                tone = 2
            if furrow == 1 and n > 150:
                tone = 0                                       # lit crest of each ridge
            if n < 14:
                tone = 3
            if x == 2 or y == 2:
                tone = 3                                       # the edging's shadow on the bed
            px(img, x, y, SOIL[tone])
    return img


def flowerbed_leaves():
    img = Image.new('RGBA', (S, S))
    for i, (x, y) in enumerate(PLANTS):
        stamp(img, x - 2, y - 6, (
            '.....',
            '..b..',
            'a.b.b',
            '.aba.',
            'a.b.c',
            '.abc.',
            '..c..',
        ) if i % 2 == 0 else (
            '.....',
            '..b..',
            '..b.a',
            'a.bb.',
            '.ab.a',
            '.abc.',
            '..c..',
        ), {'a': STEM[0], 'b': STEM[1], 'c': STEM[2]})
    return img


def flowerbed_bloom():
    img = Image.new('RGBA', (S, S))
    for i, (x, y) in enumerate(PLANTS):
        stamp(img, x - 1, y - 8, (('.w.', 'wgf', '.f.') if i % 3 else ('ww.', 'wgf', '.fe')),
              {'w': PETAL[0], 'g': PETAL[1], 'f': PETAL[2], 'e': PETAL[3]})
    return img


def flowerbed_wilted():
    img = Image.new('RGBA', (S, S))
    for i, (x, y) in enumerate(PLANTS):
        stamp(img, x - 2, y - 6, (
            '.....',
            '.....',
            '.ab..',
            'a.b..',
            'c.b.a',
            '..bb.',
            '..c..',
        ) if i % 2 == 0 else (
            '.....',
            '.....',
            '..ba.',
            '..b.a',
            'a.b.c',
            '.bb..',
            '..c..',
        ), {'a': DRY[0], 'b': DRY[1], 'c': DRY[2]})
    return img


def main(argv):
    states = {
        'hedge_untrimmed': hedge_untrimmed(), 'topiary_ball': topiary_ball(), 'topiary_cone': topiary_cone(),
        'topiary_spiral': topiary_spiral(), 'topiary_tiers': topiary_tiers(), 'topiary_bird': topiary_bird(),
        'flowerbed_soil': flowerbed_soil(), 'flowerbed_leaves': flowerbed_leaves(),
        'flowerbed_bloom': flowerbed_bloom(), 'flowerbed_wilted': flowerbed_wilted(),
    }
    write_dmi(OUT, states, cols=4)
    print('wrote', OUT.relative_to(ROOT), 'with', len(states), 'states')
    if '--preview' in argv:
        tiles = list(states.items())
        soil, leaves = states['flowerbed_soil'], states['flowerbed_leaves']
        for label, colour in (('red', (226, 52, 60)), ('yellow', (250, 214, 60)), ('violet', (170, 96, 226)),
                              ('white', (255, 255, 255))):
            tiles.append(('demo: bed in bloom, ' + label, layer(soil, leaves, tint(states['flowerbed_bloom'], colour))))
        tiles.append(('demo: bed, leaves only', layer(soil, leaves)))
        tiles.append(('demo: bed, wilted', layer(soil, states['flowerbed_wilted'])))
        grass = Image.new('RGBA', (S, S), (86, 122, 52, 255))
        for name in ('hedge_untrimmed', 'topiary_spiral', 'topiary_bird'):
            tiles.append(('demo: %s on grass green' % name, layer(grass, states[name])))
        preview(tiles, argv[argv.index('--preview') + 1])


if __name__ == '__main__':
    main(sys.argv[1:])
