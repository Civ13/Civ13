"""Original hand-placed 32px art for the court branding iron.

Every pixel comes from the fixed palette and coordinates in this file; there is
no external, traced or generated artwork. Released under Civ13's AGPL-3.0
licence. Run with Pillow from the repository root:

    python3 tests/sprites/create_branding_iron.py [--check] [--preview sheet.png]

It owns icons/obj/branding_iron.dmi:

- branding_iron: a long iron rod on a wooden handle with a small ring-and-dot
  glyph head, cold (dark iron).
- branding_iron_hot: the same iron with the head glowing orange and the top of
  the rod heated dull red.

Held in hand it reuses the existing "rods" item_state of
icons/mob/items/lefthand.dmi and righthand.dmi, so there is no inhand sheet.
To change the look, edit this script and rerun it; do not hand-edit the DMI.
"""
import sys
from pathlib import Path
from PIL import Image, PngImagePlugin

ROOT = Path(__file__).resolve().parents[2]
S = 32
DMI = 'icons/obj/branding_iron.dmi'

PAL = {
    'o': '#17181b',                                  # outline / deepest shade
    'I': '#8b9099', 'i': '#5b6068', 'd': '#34373d',  # iron: light, mid, dark
    'W': '#b98445', 'w': '#8f6130', 'x': '#5f3a18',  # wooden handle
    'b': '#3d2410',                                  # binding rings on the handle
    'Y': '#ffe27a', 'O': '#ff9a26', 'R': '#d8431c', 'r': '#7c2a1e',  # heat
}

# The glyph head, 5 x 5, seen face on: a ring with a centre dot.
HEAD = [
    '.###.',
    '#...#',
    '#.#.#',
    '#...#',
    '.###.',
]
HEAD_X, HEAD_Y = 22, 4
# The rod runs from the handle at lower left up to the head's lower left corner.
ROD_FROM, ROD_TO = (10, 21), (21, 10)      # inclusive, one pixel up per pixel right
HANDLE_FROM, HANDLE_TO = (4, 27), (9, 22)


def rgba(key, alpha=255):
    c = PAL[key]
    return tuple(int(c[i:i + 2], 16) for i in (1, 3, 5)) + (alpha,)


def diagonal(a, b):
    return [(a[0] + n, a[1] - n) for n in range(b[0] - a[0] + 1)]


def iron(hot):
    im = Image.new('RGBA', (S, S))
    p = im.load()
    # handle: three pixels thick, lit from the upper left, two dark binding rings
    handle = diagonal(HANDLE_FROM, HANDLE_TO)
    for n, (x, y) in enumerate(handle):
        ring = n in (1, len(handle) - 1)
        p[x, y - 1] = rgba('b' if ring else 'W')
        p[x, y] = rgba('b' if ring else 'w')
        p[x + 1, y] = rgba('b' if ring else 'x')
    p[HANDLE_FROM[0] - 1, HANDLE_FROM[1]] = rgba('x')          # rounded butt
    p[HANDLE_FROM[0], HANDLE_FROM[1] + 1] = rgba('o')
    # rod: two pixels thick; the last third takes the heat when hot
    rod = diagonal(ROD_FROM, ROD_TO)
    for n, (x, y) in enumerate(rod):
        left = len(rod) - 1 - n                                 # pixels below the head
        top, low = 'i', 'd'
        if n % 4 == 1:
            top = 'I'                                           # a few glints
        if hot and left < 2:
            top, low = 'O', 'R'
        elif hot and left < 4:
            top, low = 'R', 'r'
        elif hot and left < 6:
            top, low = 'r', 'd'
        p[x, y] = rgba(top)
        p[x + 1, y] = rgba(low)
    # head
    for j, row in enumerate(HEAD):
        for i, ch in enumerate(row):
            if ch == '.':
                continue
            x, y = HEAD_X + i, HEAD_Y + j
            if hot:
                key = 'Y' if (i, j) in ((2, 2), (1, 0), (2, 0), (0, 1), (0, 2)) else 'O'
                if i == 4 or j == 4:
                    key = 'R'
            else:
                key = 'I' if (i, j) in ((1, 0), (0, 1)) else 'i'
                if i == 4 or j == 4:
                    key = 'd'
            p[x, y] = rgba(key)
    if hot:
        # soft glow around the head, never over a drawn pixel
        for j in range(-1, 6):
            for i in range(-1, 6):
                x, y = HEAD_X + i, HEAD_Y + j
                if p[x, y][3] == 0:
                    near = any(0 <= i + a < 5 and 0 <= j + b < 5 and HEAD[j + b][i + a] == '#'
                               for a in (-1, 0, 1) for b in (-1, 0, 1))
                    if near:
                        p[x, y] = rgba('O', 70)
    else:
        # dark underside so the cold head reads against pale floors
        for i in (1, 2, 3):
            p[HEAD_X + i, HEAD_Y + 5] = rgba('o', 130)
    return im


def build():
    return [('branding_iron', [iron(False)]), ('branding_iron_hot', [iron(True)])]


def write_dmi(path, states, dirs=1, cols=None):
    """Write states [(name, [frame per dir])] as a fresh 32px DMI."""
    frames = [f for _, fs in states for f in fs]
    cols = cols or len(frames)
    sheet = Image.new('RGBA', (cols * S, -(-len(frames) // cols) * S))
    for n, f in enumerate(frames):
        sheet.paste(f, ((n % cols) * S, (n // cols) * S))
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
    have = read_frames(path)
    ok = len(want) == len(have) and all(a.tobytes() == b.tobytes() for a, b in zip(want, have))
    print('%s %s' % (path.relative_to(ROOT), 'matches' if ok else 'DIFFERS from the script'))
    return ok


def main(argv):
    states = build()
    if '--check' in argv:
        return 0 if check(ROOT / DMI, states) else 1
    write_dmi(ROOT / DMI, states)
    print('wrote', DMI)
    if '--preview' in argv:
        out = Path(argv[argv.index('--preview') + 1])
        z = 8
        sheet = Image.new('RGBA', (len(states) * 2 * S * z, S * z), (88, 104, 84, 255))
        for n, (_, fs) in enumerate(states):
            for m, bg in enumerate(((88, 104, 84, 255), (196, 188, 170, 255))):
                cell = Image.new('RGBA', (S, S), bg)
                cell.alpha_composite(fs[0])
                sheet.paste(cell.resize((S * z, S * z), Image.NEAREST), ((n * 2 + m) * S * z, 0))
        out.parent.mkdir(parents=True, exist_ok=True)
        sheet.save(out)
        print('wrote', out)
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
