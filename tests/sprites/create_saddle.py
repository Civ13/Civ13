"""Original scripted 32px art for the leather saddle.

Every pixel comes from the fixed palette, shapes and coordinates in this file;
there is no external, traced or generated artwork. Released under Civ13's
AGPL-3.0 licence. Run with Pillow from the repository root:

    python3 tests/sprites/create_saddle.py [--check] [--preview sheet.png]

It owns three sheets:

- icons/obj/saddle.dmi, state "saddle": a leather riding saddle seen from its
  near side with the pommel to the left - a dished seat between a raised pommel
  and cantle, a stitched skirt over a pale felt pad, a stirrup on its leather
  and the girth hanging at the back.
- icons/mob/items/lefthand_saddle.dmi and righthand_saddle.dmi, state
  "saddle" (4 directions): the saddle carried in a hand, the stirrup dangling.

To change the look, edit this script and rerun it; do not hand-edit the DMIs.
"""
import sys
from pathlib import Path
from PIL import Image, ImageDraw, PngImagePlugin

ROOT = Path(__file__).resolve().parents[2]
S = 32
ITEM_DMI = 'icons/obj/saddle.dmi'
LEFT_DMI = 'icons/mob/items/lefthand_saddle.dmi'
RIGHT_DMI = 'icons/mob/items/righthand_saddle.dmi'

PAL = {
    'o': '#24130a',                                                  # outline
    'H': '#d09a58', 'L': '#ad7236', 'M': '#885224', 'D': '#613717',  # leather, light to dark
    'x': '#452510',                                                  # deepest leather shade
    's': '#e2c08a',                                                  # stitching
    'F': '#ddd5bf', 'f': '#a9a08a',                                  # felt pad
    'I': '#b4bac2', 'i': '#737982', 'd': '#42464d',                  # stirrup iron and buckle
}


def rgba(key, alpha=255):
    c = PAL[key]
    return tuple(int(c[i:i + 2], 16) for i in (1, 3, 5)) + (alpha,)


def outline(im, key='o'):
    """Put a 1px outline on every clear pixel that touches a drawn one."""
    p = im.load()
    edge = []
    for y in range(S):
        for x in range(S):
            if p[x, y][3]:
                continue
            for a, b in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                if 0 <= x + a < S and 0 <= y + b < S and p[x + a, y + b][3]:
                    edge.append((x, y))
                    break
    for x, y in edge:
        p[x, y] = rgba(key)
    return im


def saddle():
    im = Image.new('RGBA', (S, S))
    dr = ImageDraw.Draw(im)
    p = im.load()

    # girth: a strap hanging behind the stirrup, with an iron buckle at its end
    dr.rectangle((20, 22, 21, 27), fill=rgba('D'))
    dr.line((20, 22, 20, 27), fill=rgba('M'))
    dr.rectangle((19, 28, 22, 29), fill=rgba('i'))
    p[20, 28] = rgba('d')
    p[21, 28] = rgba('d')
    p[19, 28] = rgba('I')

    # felt pad showing under the skirt
    dr.polygon(((5, 15), (26, 15), (26, 21), (23, 24), (9, 24), (5, 20)), fill=rgba('F'))
    for x in range(9, 24):
        p[x, 24] = rgba('f')
    p[26, 21] = rgba('f')
    p[25, 22] = rgba('f')
    p[24, 23] = rgba('f')

    # skirt: the big side panel
    dr.polygon(((6, 13), (25, 13), (25, 20), (22, 23), (10, 23), (6, 19)), fill=rgba('M'))
    dr.polygon(((16, 14), (25, 14), (25, 20), (22, 23), (17, 23)), fill=rgba('D'))   # shaded rear half
    for x in range(11, 22):                                                           # dark lower edge
        p[x, 23] = rgba('x')
    for n in range(3):
        p[24 - n, 21 + n] = rgba('x')
    # stitching a pixel inside the skirt's edge
    for x in range(8, 24, 2):
        p[x, 21 if 10 <= x <= 22 else 19] = rgba('s')
    p[7, 17] = rgba('s')
    p[7, 15] = rgba('s')
    p[24, 17] = rgba('s')
    p[24, 15] = rgba('s')

    # seat: dished between the pommel (left) and the higher cantle (right)
    dr.polygon(((6, 13), (6, 9), (8, 8), (10, 9), (11, 11), (18, 11), (20, 9),
                (22, 6), (25, 6), (26, 8), (25, 13)), fill=rgba('L'))
    # light along the top of the seat, pommel and cantle
    for x, y in ((7, 8), (8, 8), (6, 9), (7, 9), (11, 11), (12, 11), (13, 11), (14, 11), (15, 11),
                 (16, 11), (22, 6), (23, 6), (24, 6), (21, 7), (22, 7), (20, 9), (21, 8)):
        p[x, y] = rgba('H')
    # shade under the cantle's roll and along the seat's seam with the skirt
    for x, y in ((25, 7), (26, 8), (25, 8), (25, 9), (25, 10), (24, 11), (25, 11), (25, 12), (24, 12)):
        p[x, y] = rgba('M')
    for x in range(6, 26):
        p[x, 13] = rgba('D' if x < 16 else 'x')
    p[9, 9] = rgba('M')
    p[10, 10] = rgba('M')

    # stirrup leather from under the seat, and the iron
    dr.rectangle((13, 14, 14, 25), fill=rgba('L'))
    dr.line((14, 14, 14, 25), fill=rgba('x'))
    p[13, 17] = rgba('H')
    p[13, 18] = rgba('s')                    # the leather's buckle
    dr.rectangle((11, 26, 16, 29), outline=rgba('i'))
    p[11, 26] = (0, 0, 0, 0)
    p[16, 26] = (0, 0, 0, 0)
    dr.line((12, 26, 15, 26), fill=rgba('I'))
    dr.line((11, 27, 11, 28), fill=rgba('I'))
    dr.line((11, 29, 16, 29), fill=rgba('d'))   # the tread
    dr.line((12, 29, 15, 29), fill=rgba('i'))

    outline(im)
    # keep the inside of the stirrup open
    for x in range(12, 16):
        for y in (27, 28):
            p[x, y] = (0, 0, 0, 0)
    return im


# The carried saddle. Wide: seen from its side; narrow: seen end on.
HELD_WIDE = [
    '.oo....oo.',
    'oHLo..oHLo',
    'oLLLooLLMo',
    'oMLLLLLMDo',
    'oDMMMMMDDo',
    '.oDDoiDDo.',
    '..oooioo..',
    '....oIio..',
    '....oooo..',
]
HELD_NARROW = [
    '.oo.oo.',
    'oHLoHLo',
    'oLLLLMo',
    'oMMMMDo',
    '.oDiDo.',
    '..oio..',
    '..oIo..',
    '..ooo..',
]
# Where the art's top-left corner goes, per direction (south, north, east, west),
# set from where the hands hold the other small carried items.
LEFT_AT = (('wide', 18, 18, False), ('wide', 4, 19, True), ('narrow', 19, 18, False), ('narrow', 10, 19, False))
RIGHT_AT = (('wide', 4, 18, True), ('wide', 18, 19, False), ('narrow', 14, 19, False), ('narrow', 6, 18, True))


def held(spec):
    kind, x0, y0, flip = spec
    art = HELD_WIDE if kind == 'wide' else HELD_NARROW
    im = Image.new('RGBA', (S, S))
    p = im.load()
    for j, row in enumerate(art):
        row = row[::-1] if flip else row
        for i, ch in enumerate(row):
            if ch != '.':
                p[x0 + i, y0 + j] = rgba(ch)
    return im


def build():
    return {
        ITEM_DMI: (1, [('saddle', [saddle()])]),
        LEFT_DMI: (4, [('saddle', [held(s) for s in LEFT_AT])]),
        RIGHT_DMI: (4, [('saddle', [held(s) for s in RIGHT_AT])]),
    }


def write_dmi(path, states, dirs=1):
    """Write states [(name, [frame per dir])] as a fresh 32px DMI."""
    frames = [f for _, fs in states for f in fs]
    sheet = Image.new('RGBA', (len(frames) * S, S))
    for n, f in enumerate(frames):
        sheet.paste(f, (n * S, 0))
    lines = ['# BEGIN DMI', 'version = 4.0', '\twidth = %d' % S, '\theight = %d' % S]
    for name, fs in states:
        assert len(fs) == dirs, name
        lines += ['state = "%s"' % name, '\tdirs = %d' % dirs, '\tframes = 1']
    meta = PngImagePlugin.PngInfo()
    meta.add_text('Description', '\n'.join(lines + ['# END DMI', '']), zip=True)
    sheet.save(path, format='PNG', pnginfo=meta, optimize=True)


def read_frames(path):
    im = Image.open(path).convert('RGBA')
    return [im.crop((x, y, x + S, y + S)) for y in range(0, im.height, S) for x in range(0, im.width, S)]


def check(path, states):
    want = [f for _, fs in states for f in fs]
    have = read_frames(path) if path.exists() else []
    ok = len(want) == len(have) and all(a.tobytes() == b.tobytes() for a, b in zip(want, have))
    print('%s %s' % (path.relative_to(ROOT), 'matches' if ok else 'DIFFERS from the script'))
    return ok


def preview(out, sheets):
    grounds = ((88, 104, 84, 255), (196, 188, 170, 255), (108, 84, 60, 255))
    item = sheets[ITEM_DMI][1][0][1][0]
    hands = sheets[LEFT_DMI][1][0][1] + sheets[RIGHT_DMI][1][0][1]
    z = 8
    sheet = Image.new('RGBA', (max(len(grounds), len(hands) // 2) * S * z + (S * 3 + 8), S * z * 2), (40, 44, 48, 255))
    for n, bg in enumerate(grounds):
        cell = Image.new('RGBA', (S, S), bg)
        cell.alpha_composite(item)
        sheet.paste(cell.resize((S * z, S * z), Image.NEAREST), (n * S * z, 0))
        small = Image.new('RGBA', (S, S), bg)                       # true size, for scale
        small.alpha_composite(item)
        sheet.paste(small, (max(len(grounds), len(hands) // 2) * S * z + 4 + n * S, 4))
    for n, f in enumerate(hands):
        cell = Image.new('RGBA', (S, S), grounds[0])
        cell.alpha_composite(f)
        sheet.paste(cell.resize((S * z // 2, S * z // 2), Image.NEAREST),
                    ((n % 4) * S * z // 2 + (n // 4) * (S * z * 2), S * z + (S * z // 4)))
    out.parent.mkdir(parents=True, exist_ok=True)
    sheet.save(out)
    print('wrote', out)


def main(argv):
    sheets = build()
    if '--check' in argv:
        return 0 if all([check(ROOT / path, states) for path, (_, states) in sheets.items()]) else 1
    for path, (dirs, states) in sheets.items():
        write_dmi(ROOT / path, states, dirs)
        print('wrote', path)
    if '--preview' in argv:
        preview(Path(argv[argv.index('--preview') + 1]), sheets)
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
