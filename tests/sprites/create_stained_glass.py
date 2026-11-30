"""Original scripted 32px art for a stained glass window and its paper design.

Every pixel is placed by the rules and stamps in this file; there is no
external, traced or generated artwork. The window is a full-tile, front-on
piece that stands in a wall gap like /obj/structure/window/classic. The game
fills the pane cell by cell with player-chosen colours, then lays the lead and
shine overlays on top. Light comes from the top-left. Released under Civ13's
AGPL-3.0 licence. Run with Pillow from the repository root:

    python3 tests/sprites/create_stained_glass.py [--preview sheet.png]

PANE GEOMETRY (pixels from the image's top-left corner, 0-based, y down):
  leaded pane rectangle  x 3..28, y 2..27   (26 x 26 px, lead border included)
  cells                  5 columns x 5 rows, each 4 x 4 px, pitch 5 px
  first cell top-left    x = 4, y = 3
  cell (col, row) fills  x = 4 + 5*col .. 7 + 5*col,  y = 3 + 5*row .. 6 + 5*row
  lead                   1px border at x = 3 and 28, y = 2 and 27, and 1px
                         lines at x = 8, 13, 18, 23 and y = 7, 12, 17, 22
  (4px cells because 3px cells with 1px lead give an odd pane width that
  cannot be centred in 32px, and because 4px cells keep more colour showing.)

It writes icons/obj/stained_glass.dmi (all states 32x32, one direction, one
frame):
  stained_frame - stone frame and sill; the whole pane rectangle is transparent.
  stained_lead  - overlay: dark lead came, pane border plus the cell grid.
  stained_shine - overlay: faint white streaks inside the cells only.
  glass_cartoon - item: a rolled paper design, part unrolled.

To change the look, edit this script and rerun it; do not hand-edit the DMI.
"""
import sys
from pathlib import Path
from PIL import Image, ImageDraw, PngImagePlugin

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / 'icons/obj/stained_glass.dmi'
S = 32

PANE_X, PANE_Y = 3, 2      # top-left of the leaded pane rectangle (its lead border)
COLS, ROWS = 5, 5
CELL, PITCH = 4, 5
PANE_W, PANE_H = COLS * PITCH + 1, ROWS * PITCH + 1   # 26 x 26


def cell_origin(col, row):
    return PANE_X + 1 + col * PITCH, PANE_Y + 1 + row * PITCH


# Dressed stone, lightest first; close to the stone window frames in windows.dmi.
STONE = {'a': (168, 168, 166), 'b': (140, 140, 139), 'c': (116, 116, 116), 'd': (91, 91, 92), 'e': (64, 64, 67)}
LEAD = {'l': (72, 74, 82), 'm': (46, 47, 54), 'd': (28, 28, 34)}

PAPER = {'h': (250, 244, 224), 'p': (232, 222, 194), 's': (196, 182, 148), 'o': (120, 104, 78),
         'k': (70, 60, 50), 'r': (190, 70, 60), 'b': (70, 110, 190), 'y': (220, 176, 70),
         'g': (80, 150, 100), 't': (150, 52, 46)}
# A design sheet hanging from its roll; the ink sketch is a small leaded rose.
CARTOON = (7, 6, (
    '.oooooooooooooooo.',
    'ohhhhhhhhhhhhhhhhoo',
    'ohppppppttppppppsok',
    'opppppppttpppppssok',
    'osssssssttssssssso.',
    '.oooooooooooooooo..',
    '..ohppppppppppso...',
    '..ohpkkkkkkkkpso...',
    '..ohpkbbkyykrkso...',
    '..ohpkbkyyykrkso...',
    '..ohpkkyyrykkkso...',
    '..ohpkgkyyykbkso...',
    '..ohpkggkykbbkso...',
    '..ohpkkkkkkkkpso...',
    '..ohppppppppppso...',
    '..ohpppppppppsso...',
    '..ohppppppppsso....',
    '..osspppppssoo.....',
    '...ooossssoo.......',
    '......oooo.........',
))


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


def frame():
    img = Image.new('RGBA', (S, S))
    for y in range(S):
        for x in range(S):
            if PANE_X <= x < PANE_X + PANE_W and PANE_Y <= y < PANE_Y + PANE_H:
                continue
            if y >= PANE_Y + PANE_H:   # the sill, rows 28-31
                ch = 'aabd'[y - (PANE_Y + PANE_H)]
                if y == 31 and x in (0, 31):
                    ch = 'e'
            elif y == 0:
                ch = 'd' if x in (0, 31) else 'b'
            elif x == 0 or x == PANE_X + PANE_W:
                ch = 'a'              # lit left faces
            elif x == S - 1 or x == PANE_X - 1:
                ch = 'd'              # shaded right faces; the inner one sits by the pane
            else:
                ch = 'c' if y > 1 or x > 2 else 'b'
            if y == 1 and PANE_X <= x < PANE_X + PANE_W:
                ch = 'd'              # shadow line over the pane head
            px(img, x, y, STONE[ch])
    for y in (9, 18):                 # jamb block joints
        for x in (1, 30):
            px(img, x, y, STONE['d'])
    for x in (10, 21):                # sill block joints
        px(img, x, 29, STONE['c'])
        px(img, x, 30, STONE['d'])
    return img


def lead():
    img = Image.new('RGBA', (S, S))
    for y in range(PANE_Y, PANE_Y + PANE_H):
        for x in range(PANE_X, PANE_X + PANE_W):
            on_x, on_y = (x - PANE_X) % PITCH == 0, (y - PANE_Y) % PITCH == 0
            if not (on_x or on_y):
                continue
            border = x in (PANE_X, PANE_X + PANE_W - 1) or y in (PANE_Y, PANE_Y + PANE_H - 1)
            ch = 'd' if border else ('l' if on_x and on_y else 'm')  # soldered joints catch the light
            px(img, x, y, LEAD[ch])
    return img


def shine():
    """Two soft diagonal streaks; lead lines stay dark, so only cell pixels are lit."""
    img = Image.new('RGBA', (S, S))
    for row in range(ROWS):
        for col in range(COLS):
            ox, oy = cell_origin(col, row)
            for y in range(oy, oy + CELL):
                for x in range(ox, ox + CELL):
                    band = (x + y) % 22
                    alpha = {3: 34, 4: 78, 5: 110, 6: 78, 7: 34, 14: 30, 15: 56, 16: 30}.get(band, 0)
                    if x == ox and y == oy:
                        alpha = max(alpha, 44)   # a glint in each cell's top-left corner
                    if alpha:
                        px(img, x, y, (255, 255, 255, alpha))
    return img


def cartoon():
    img = Image.new('RGBA', (S, S))
    stamp(img, CARTOON[0], CARTOON[1], CARTOON[2], PAPER)
    return img


def demo(states, lit):
    """A window the way the game would paint it."""
    colours = {'r': (176, 34, 44), 'b': (40, 78, 180), 'y': (236, 184, 44), 'g': (34, 138, 84), 'w': (226, 232, 236)}
    design = ('bbybb', 'byryb', 'yrwry', 'byryb', 'ggygg')
    glass = Image.new('RGBA', (S, S))
    for row in range(ROWS):
        for col in range(COLS):
            ox, oy = cell_origin(col, row)
            for y in range(CELL):
                for x in range(CELL):
                    px(glass, ox + x, oy + y, colours[design[row][col]] + (215,))
    tiles = [glass, states['stained_frame'], states['stained_lead']]
    if lit:
        tiles.append(states['stained_shine'])
    return layer(*tiles)


def main(argv):
    states = {'stained_frame': frame(), 'stained_lead': lead(), 'stained_shine': shine(),
              'glass_cartoon': cartoon()}
    write_dmi(OUT, states, cols=2)
    print('wrote', OUT.relative_to(ROOT), 'with', len(states), 'states')
    print('pane: left x=%d top y=%d, %d cols x %d rows, cell %dx%d px, pitch %d px, first cell at (%d, %d)'
          % ((PANE_X, PANE_Y, COLS, ROWS, CELL, CELL, PITCH) + cell_origin(0, 0)))
    if '--preview' in argv:
        tiles = list(states.items())
        tiles.append(('demo: frame + lead', layer(states['stained_frame'], states['stained_lead'])))
        tiles.append(('demo: coloured cells', demo(states, False)))
        tiles.append(('demo: coloured cells + shine', demo(states, True)))
        preview(tiles, argv[argv.index('--preview') + 1])


if __name__ == '__main__':
    main(sys.argv[1:])
