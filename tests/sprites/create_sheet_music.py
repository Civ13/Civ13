"""Original hand-placed 32px art for sheet music and a songbook.

Every pixel comes from the fixed palettes and the character stamps in this
file; there is no external, traced or generated artwork. Light comes from the
top-left. Released under Civ13's AGPL-3.0 licence. Run with Pillow from the
repository root:

    python3 tests/sprites/create_sheet_music.py [--preview sheet.png]

It writes icons/obj/sheet_music.dmi (all states 32x32, one direction, one
frame):
  sheet_music - a sheet of paper with staves and notes;
  songbook - a bound book of sheet music with a note on the cover.

To change the look, edit this script and rerun it; do not hand-edit the DMI.
"""
import sys
from pathlib import Path
from PIL import Image, ImageDraw, PngImagePlugin

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / 'icons/obj/sheet_music.dmi'
S = 32

KEY = {
    # paper: highlight, paper, shade, edge; ink: stave line, note
    'h': (252, 248, 234), 'p': (238, 230, 208), 's': (208, 196, 168), 'o': (128, 112, 88),
    'l': (150, 138, 118), 'n': (40, 36, 44),
    # leather cover: light, mid, dark, outline; gilt: bright, dim
    'a': (170, 62, 54), 'b': (132, 40, 40), 'c': (94, 26, 32), 'k': (52, 16, 22),
    'g': (244, 206, 96), 'y': (190, 142, 52),
    'x': (0, 0, 0, 56),
}

STAMPS = {
    # Three staves, each two ruled lines with notes sitting on and between them.
    'sheet_music': (8, 5, (
        '.ooooooooooooo...',
        'ohhhhhhhhhhhhso..',
        'ohpppppppppppsho.',
        'ohpppnppppnpppnso',
        'ohlllnllllnlllnso',
        'ohpnnnppnnnppnnso',
        'ohlllllllllllllso',
        'ohpppppppppppppso',
        'ohppppnpppnppppso',
        'ohllllnlllnllnlso',
        'ohppnnnpnnnppnpso',
        'ohlllllllllnnnlso',
        'ohpppppppppppppso',
        'ohpnppppnppnpppso',
        'ohlnllllnllnlllso',
        'ohnnppnnnpnnpppso',
        'ohlllllllllllllso',
        'ohpppppppppppppso',
        'ohpppppppppppsso.',
        'osssssssssssssox.',
        '.ooooooooooooooxx',
        '..xxxxxxxxxxxxxx.',
    )),
    # Closed book lying cover up: spine on the left, page block showing right and below.
    'songbook': (7, 6, (
        '.kkkkkkkkkkkkkkk..',
        'kaaaaaaaaaaaaaabk.',
        'kabbbbbbbbbbbbbck.',
        'kabgggggggggggbcko',
        'kabgbbbbbbbbbgbckh',
        'kabgbbbbggbbbgbcko',
        'kabgbbbbgygbbgbckh',
        'kabgbbbbgbygbgbcko',
        'kabgbbbbgbbbbgbckh',
        'kabgbbgggbbbbgbcko',
        'kabgbgggybbbbgbckh',
        'kabgbgggybbbbgbcko',
        'kabgbbyybbbbbgbckh',
        'kabgbbbbbbbbbgbcko',
        'kabgggggggggggbckh',
        'kabbbbbbbbbbbbbcko',
        'kbcccccccccccccckh',
        '.kkkkkkkkkkkkkkkko',
        '..ohphphphphphphso',
        '...oooooooooooooox',
        '....xxxxxxxxxxxxx.',
    )),
}
ORDER = ('sheet_music', 'songbook')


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


def draw(name):
    img = Image.new('RGBA', (S, S))
    left, top, rows = STAMPS[name]
    stamp(img, left, top, rows, KEY)
    return img


def main(argv):
    states = {name: draw(name) for name in ORDER}
    write_dmi(OUT, states, cols=2)
    print('wrote', OUT.relative_to(ROOT), 'with', len(states), 'states')
    if '--preview' in argv:
        preview(list(states.items()), argv[argv.index('--preview') + 1], scale=6, per=2)


if __name__ == '__main__':
    main(sys.argv[1:])
