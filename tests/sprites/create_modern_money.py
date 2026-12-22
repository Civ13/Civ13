#!/usr/bin/env python3
"""Modern money for the Extraction mode: icons/obj/modern_money.dmi.

Roubles (a 10 coin and 50 to 5000 notes), the dollar notes items.dmi lacks
(10, and the 50 and 100 piles) and a brass Bitcoin coin. Dollars and coin piles
are recoloured from the existing notes and coins in icons/obj/items.dmi; the
rouble notes are drawn here at the same 26 pixel width, with the real notes'
colours and landmarks reduced to a silhouette.

Every state has the pile steps the stack code asks for: none, _2 (50 or more),
_3 (100), _4 (300) and _5 (500).

  python3 tests/sprites/create_modern_money.py [--preview out.png]
"""
from pathlib import Path
import sys

from PIL import Image, PngImagePlugin

ROOT = Path(__file__).resolve().parents[2]
ITEMS = ROOT / 'icons/obj/items.dmi'
OUT = ROOT / 'icons/obj/modern_money.dmi'
CLEAR = (0, 0, 0, 0)
PILES = ('', '_2', '_3', '_4', '_5')
THICK = (0, 1, 2, 3, 4)  # rows of note edges under the top note


def items_states():
    """State name -> first 32x32 frame of icons/obj/items.dmi."""
    sheet = Image.open(ITEMS)
    lines = sheet.info['Description'].splitlines()
    sheet = sheet.convert('RGBA')
    across, index, result, name, dirs = sheet.width // 32, 0, {}, '', 1
    for line in map(str.strip, lines):
        if line.startswith('state ='):
            name, dirs = line.split('"')[1], 1
        elif line.startswith('dirs'):
            dirs = int(line.split('=')[1])
        elif line.startswith('frames'):
            x, y = index % across * 32, index // across * 32
            result.setdefault(name, sheet.crop((x, y, x + 32, y + 32)))
            index += dirs * int(line.split('=')[1])
    return result


def recolour(image, change):
    out = image.copy()
    px = out.load()
    for y in range(32):
        for x in range(32):
            if px[x, y][3]:
                px[x, y] = change(*px[x, y][:3]) + (255,)
    return out


def tint(rgb, colour, amount):
    return tuple(round(a + (b - a) * amount) for a, b in zip(rgb, colour))


def shade(colour, factor):
    return tuple(max(0, min(255, round(v * factor))) for v in colour)


# ---------------------------------------------------------------- roubles
LEFT, TOP, WIDE, HIGH = 3, 11, 26, 11
# Landmark silhouettes, 9 wide and 7 high, drawn in the note's dark ink.
LANDMARKS = {
    50: ('....#....', '....#....', '...###...', '....#....', '...###...', '..#####..', '#########'),      # Rostral column
    100: ('....#....', '...###...', '.#######.', '#########', '.#.#.#.#.', '.#.#.#.#.', '#########'),     # Bolshoi Theatre
    500: ('..#...#..', '.###.###.', '..#...#..', '.#######.', '.#.#.#.#.', '#########', '#.#.#.#.#'),     # Solovetsky monastery
    1000: ('....#....', '...###...', '...#.#...', '...###...', '..##.##..', '..#####..', '.#######.'),    # Yaroslavl chapel
    5000: ('.........', '#.......#', '#.#...#.#', '#########', '.#.#.#.#.', '.#.#.#.#.', '#########'),    # Khabarovsk bridge
}
INKS = {50: (62, 104, 158), 100: (164, 104, 52), 500: (134, 72, 140), 1000: (44, 128, 112), 5000: (196, 72, 44)}


def rouble_note(face, pile):
    ink = INKS[face]
    paper, wash = tint(ink, (250, 246, 236), 0.86), tint(ink, (250, 246, 236), 0.52)
    dark = shade(ink, 0.62)
    im = Image.new('RGBA', (32, 32), CLEAR)
    px = im.load()
    top = TOP - (1 if pile > 2 else 0)
    for y in range(HIGH):
        for x in range(WIDE):
            colour = paper if x < 8 else wash
            if y in (0, HIGH - 1) or x in (0, WIDE - 1):
                colour = ink if (x + y) % 2 else tint(ink, paper, 0.35)
            elif x == 8:
                colour = tint(ink, paper, 0.6)
            elif x > 8 and (x + 2 * y) % 7 == 0:
                colour = tint(wash, ink, 0.22)
            px[LEFT + x, top + y] = colour + (255,)
    # Value block and watermark window on the white margin.
    for x, y in ((2, 2), (3, 2), (4, 2), (2, 3), (4, 3), (2, 4), (3, 4), (4, 4)):
        px[LEFT + x, top + y] = ink + (255,)
    for x in range(2, 7):
        px[LEFT + x, top + 7] = tint(ink, paper, 0.45) + (255,)
    for y, row in enumerate(LANDMARKS[face]):
        for x, cell in enumerate(row):
            if cell == '#':
                px[LEFT + 13 + x, top + 2 + y] = (dark if y > 3 else ink) + (255,)
    for row in range(THICK[pile]):
        for x in range(WIDE):
            edge = paper if x < 8 else wash
            px[LEFT + x, top + HIGH + row] = shade(edge, 0.86 if row % 2 == 0 else 0.74) + (255,)
    if pile:  # the bank's paper strap
        for y in range(HIGH + THICK[pile]):
            under = y >= HIGH
            for x, factor in ((10, 0.9), (11, 1.0), (12, 0.8)):
                px[LEFT + x, top + y] = shade(tint(ink, (236, 226, 204), 0.55), factor * (0.72 if under else 1)) + (255,)
    return im


# ---------------------------------------------------------------- coins
def grey(r, g, b):
    return (r * 30 + g * 59 + b * 11) / 100


def ramp(stops, value):
    value = max(0, min(255, value))
    for (a, low), (b, high) in zip(stops, stops[1:]):
        if value <= b:
            return tint(low, high, (value - a) / (b - a))
    return stops[-1][1]


STEEL_BRASS = ((0, (92, 72, 30)), (150, (150, 120, 56)), (210, (204, 176, 98)), (255, (240, 222, 158)))
BITCOIN = ((0, (110, 52, 6)), (130, (176, 92, 14)), (190, (240, 150, 30)), (255, (255, 214, 120)))


def coin(source, stops):
    return recolour(source, lambda r, g, b: ramp(stops, grey(r, g, b)))


B_MARK = ('.#.#.', '####.', '.#..#', '.###.', '.#..#', '####.', '.#.#.')


def bitcoin_coin(source):
    """A single coin, 15 across, with the B mark; the piles reuse the coin pile."""
    im = Image.new('RGBA', (32, 32), CLEAR)
    px = im.load()
    for y in range(32):
        for x in range(32):
            d = ((x - 15.5) ** 2 + (y - 15.5) ** 2) ** 0.5
            if d <= 8:
                lit = (15.5 - x) + (15.5 - y)
                rim = d > 6.4
                colour = (188, 100, 16) if rim and lit < 0 else (255, 196, 92) if rim else (240, 150, 30)
                px[x, y] = colour + (255,)
    for y, row in enumerate(B_MARK):
        for x, cell in enumerate(row):
            if cell == '#':
                px[13 + x, 12 + y] = (255, 246, 226, 255)
    return im


# ---------------------------------------------------------------- dollars
def dollar(source, colour, amount):
    """The same note with the coloured wash of its denomination on the middle."""
    out = source.copy()
    px = out.load()
    for y in range(32):
        for x in range(32):
            r, g, b, a = px[x, y]
            if a and r + g + b > 330 and 7 <= x <= 24:
                px[x, y] = tint((r, g, b), colour, amount) + (255,)
    return out


def states():
    base = items_states()
    result = {}
    for pile, suffix in enumerate(PILES):
        result['10rouble' + suffix] = coin(base['2euro' + suffix], STEEL_BRASS)
    for face in INKS:
        for pile, suffix in enumerate(PILES):
            result['%drouble%s' % (face, suffix)] = rouble_note(face, pile)
    for suffix in PILES:
        result['10dollar' + suffix] = dollar(base['20dollar' + suffix], (232, 168, 96), 0.38)
    for suffix in PILES:
        result['50dollar' + suffix] = base['50dollar'] if not suffix else dollar(base['5dollar' + suffix], (214, 140, 140), 0.34)
    for suffix, old in zip(PILES, ('', '50', '100', '300', '500')):
        result['100dollar' + suffix] = base['100dollar' + old]
    for suffix in PILES:
        source = base['goldcoin_pile' + suffix]
        result['bitcoin' + suffix] = coin(source, BITCOIN) if suffix else bitcoin_coin(source)
    return result


def write_dmi(path, made, cols=10):
    rows = -(-len(made) // cols)
    sheet = Image.new('RGBA', (32 * cols, 32 * rows), CLEAR)
    text = '# BEGIN DMI\nversion = 4.0\n\twidth = 32\n\theight = 32\n'
    for i, (name, image) in enumerate(made.items()):
        sheet.paste(image, (i % cols * 32, i // cols * 32))
        text += 'state = "%s"\n\tdirs = 1\n\tframes = 1\n' % name
    meta = PngImagePlugin.PngInfo()
    meta.add_text('Description', text + '# END DMI\n', zip=True)
    sheet.save(path, format='PNG', pnginfo=meta)


def write_preview(path, made, scale=4):
    names = list(made)
    cell, rows = 32 * scale + 6, -(-len(names) // 5)
    sheet = Image.new('RGBA', (cell * 5, cell * rows), (58, 60, 64, 255))
    for i, name in enumerate(names):
        big = made[name].resize((32 * scale, 32 * scale), Image.NEAREST)
        sheet.alpha_composite(big, (i % 5 * cell + 3, i // 5 * cell + 3))
    sheet.convert('RGB').save(path)


if __name__ == '__main__':
    made = states()
    write_dmi(OUT, made)
    if '--preview' in sys.argv:
        write_preview(sys.argv[sys.argv.index('--preview') + 1], made)
