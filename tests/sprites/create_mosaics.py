"""Original scripted 32px art for mosaic floors and loose tesserae.

Every pixel is placed by the rules and stamps in this file; there is no
external, traced or generated artwork. The game paints a mosaic floor tile as
an 8x8 grid of flat-coloured 4x4 px tesserae and lays these overlays on top.
Light comes from the top-left. Released under Civ13's AGPL-3.0 licence. Run
with Pillow from the repository root:

    python3 tests/sprites/create_mosaics.py [--preview sheet.png]

It writes icons/obj/mosaics.dmi (all states 32x32, one direction, one frame):
  mosaic_grout - overlay. Each 4x4 cell keeps its colour; the cell's right
      column and bottom row (x % 4 == 3, y % 4 == 3) are dark semi-transparent
      grout, its top row and left column carry a faint white highlight and the
      row and column next to the grout a faint shade. It tiles seamlessly.
  mosaic_edge_north / _south / _east / _west - an opaque 2px dark stone border
      strip on that edge of the tile, for the outside of a mosaic.
  tesserae - item: a small heap of mixed stone and glass cubes.

To change the look, edit this script and rerun it; do not hand-edit the DMI.
"""
import sys
from pathlib import Path
from PIL import Image, ImageDraw, PngImagePlugin

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / 'icons/obj/mosaics.dmi'
S = 32
CELL = 4  # tessera pitch in pixels; 8 x 8 tesserae per tile

GROUT = (28, 24, 20)
EDGE = {'a': (126, 120, 110), 'b': (98, 93, 86), 'c': (70, 66, 62), 'd': (48, 45, 43)}

# Loose cubes: (light, mid, dark) per material.
CUBES = {
    'r': ((214, 110, 84), (176, 70, 52), (112, 40, 34)),     # terracotta
    'b': ((108, 150, 226), (52, 92, 180), (28, 50, 112)),    # lapis glass
    'y': ((240, 206, 110), (206, 158, 58), (136, 96, 34)),   # ochre
    'w': ((248, 246, 236), (214, 210, 196), (150, 146, 136)),  # marble
    'g': ((120, 206, 150), (50, 150, 100), (26, 92, 66)),    # green glass
    'k': ((104, 100, 106), (62, 60, 66), (30, 28, 34)),      # basalt
}
# Heap, back row first so nearer cubes overlap: (x, y, material).
HEAP = (
    (13, 17, 'w'), (17, 16, 'b'), (10, 19, 'k'), (15, 19, 'r'), (19, 19, 'y'),
    (12, 21, 'g'), (17, 21, 'w'), (21, 21, 'k'), (8, 22, 'y'), (14, 23, 'b'),
    (19, 23, 'r'), (10, 24, 'r'), (16, 25, 'y'), (22, 24, 'g'), (6, 25, 'w'),
    (12, 26, 'k'), (20, 26, 'b'), (24, 26, 'w'),
)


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


def jitter(x, y):
    """A fixed pseudo-random 0-15 for a cell, so the grout looks hand-laid."""
    return (x * 73 + y * 151 + (x ^ y) * 29 + 7) * 2654435761 >> 13 & 15


def grout():
    img = Image.new('RGBA', (S, S))
    for y in range(S):
        for x in range(S):
            lx, ly, j = x % CELL, y % CELL, jitter(x // CELL, y // CELL)
            if lx == CELL - 1 or ly == CELL - 1:
                px(img, x, y, GROUT + (150 + j * 3,))
            elif lx == 0 or ly == 0:
                px(img, x, y, (255, 255, 255, 30 + j * 2))
            elif lx == CELL - 2 or ly == CELL - 2:
                px(img, x, y, (0, 0, 0, 24 + j))
    return img


def edge(side):
    """A 2px strip of dark dressed stone with block joints every 8px."""
    strip = Image.new('RGBA', (S, S))
    for along in range(S):
        joint = along % 8 == 7
        px(strip, along, 0, EDGE['d'] if joint else EDGE['a' if (along // 8) % 2 == 0 else 'b'])
        px(strip, along, 1, EDGE['d'] if joint else EDGE['c'])
    if side == 'north':
        return strip
    if side == 'south':  # same strip: lit face on top, shade below
        return _shift(strip, 0, S - 2)
    column = strip.transpose(Image.TRANSPOSE)  # rows become columns, lit side to the left
    return column if side == 'west' else _shift(column, S - 2, 0)


def _shift(img, dx, dy):
    out = Image.new('RGBA', (S, S))
    out.paste(img, (dx, dy))
    return out


def tesserae():
    img = Image.new('RGBA', (S, S))
    for x in range(6, 28):  # soft ground shadow
        for y in (28, 29):
            if (x + y) % 2 == 0 or y == 28:
                px(img, x, y, (0, 0, 0, 46 if y == 28 else 26))
    for x, y, m in HEAP:
        light, mid, dark = CUBES[m]
        stamp(img, x, y, ('ll#', 'lmd', 'mdd'), {'l': light, 'm': mid, 'd': dark, '#': mid})
        px(img, x, y, tuple(min(255, c + 18) for c in light))
    return img


def demo(states, with_edges):
    """A tile the way the game would paint it: flat 4x4 cells, then the overlays."""
    palette = ((196, 70, 52), (240, 232, 210), (52, 92, 180), (206, 158, 58), (40, 40, 46), (50, 150, 100))
    base = Image.new('RGBA', (S, S))
    for cy in range(8):
        for cx in range(8):
            ring = max(abs(cx * 2 - 7), abs(cy * 2 - 7)) // 2
            colour = palette[(ring + (cx == cy or cx + cy == 7)) % len(palette)]
            for y in range(CELL):
                for x in range(CELL):
                    px(base, cx * CELL + x, cy * CELL + y, colour)
    tiles = [base, states['mosaic_grout']]
    if with_edges:
        tiles += [states['mosaic_edge_' + s] for s in ('north', 'south', 'east', 'west')]
    return layer(*tiles)


def main(argv):
    states = {'mosaic_grout': grout()}
    for side in ('north', 'south', 'east', 'west'):
        states['mosaic_edge_' + side] = edge(side)
    states['tesserae'] = tesserae()
    write_dmi(OUT, states, cols=3)
    print('wrote', OUT.relative_to(ROOT), 'with', len(states), 'states')
    if '--preview' in argv:
        tiles = list(states.items())
        tiles.append(('demo: cells + grout', demo(states, False)))
        tiles.append(('demo: cells + grout + 4 edges', demo(states, True)))
        white = Image.new('RGBA', (S, S), (236, 230, 214, 255))
        tiles.append(('demo: grout on plain white', layer(white, states['mosaic_grout'])))
        preview(tiles, argv[argv.index('--preview') + 1])


if __name__ == '__main__':
    main(sys.argv[1:])
