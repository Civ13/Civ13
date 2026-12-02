"""Original scripted 32px art for the wooden splint.

Every pixel comes from the fixed palette, shapes and coordinates in this file;
there is no external, traced or generated artwork. Released under Civ13's
AGPL-3.0 licence. Run with Pillow from the repository root:

    python3 tests/sprites/create_wooden_splint.py [--check] [--preview sheet.png]

It owns three sheets:

- icons/obj/wooden_splint.dmi, state "wooden_splint": three straight peeled
  sticks of uneven length lying side by side, lashed together with two turns of
  plant cord, a knot and a loose tail on the lower lashing.
- icons/mob/items/lefthand_wooden_splint.dmi and righthand_wooden_splint.dmi,
  state "wooden_splint" (4 directions): the bundle carried in a hand.

To change the look, edit this script and rerun it; do not hand-edit the DMIs.
"""
import sys
from pathlib import Path
from PIL import Image, PngImagePlugin

ROOT = Path(__file__).resolve().parents[2]
S = 32
ITEM_DMI = 'icons/obj/wooden_splint.dmi'
LEFT_DMI = 'icons/mob/items/lefthand_wooden_splint.dmi'
RIGHT_DMI = 'icons/mob/items/righthand_wooden_splint.dmi'
STATE = 'wooden_splint'

PAL = {
    'o': '#2a1a0c',                                                  # outline
    'H': '#d9b47a', 'L': '#b98a4e', 'M': '#8f6534', 'D': '#664421',  # peeled wood, light to dark
    'E': '#ecd9a8', 'e': '#c9a86c',                                  # cut stick ends
    'k': '#553619',                                                  # a knot in the wood
    'C': '#f1ead0', 'c': '#cfc497', 'x': '#5a4526',                  # cord lashing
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


# Each stick runs up and to the right from its lower-left end (x, y) for n
# steps. A step is three pixels across the stick: lit, body, shaded.
STICKS = ((4, 22, 19), (6, 26, 20), (11, 27, 17))
# Lashings: where the cord crosses the middle stick, counted in steps along it.
LASHINGS = (5, 14)


def splint():
    im = Image.new('RGBA', (S, S))
    p = im.load()

    for x0, y0, n in STICKS:
        for t in range(n + 1):
            x, y = x0 + t, y0 - t
            p[x, y] = rgba('H')
            p[x + 1, y] = rgba('L')
            p[x + 1, y + 1] = rgba('M')
            p[x + 2, y + 1] = rgba('D')
        # the cut ends, paler than the peeled sides
        p[x0, y0] = rgba('e')
        p[x0 + 1, y0 + 1] = rgba('D')
        xe, ye = x0 + n, y0 - n
        p[xe + 1, ye] = rgba('E')
        p[xe + 2, ye + 1] = rgba('e')
        p[xe + 1, ye + 1] = rgba('E')

    # grain and knots
    for x, y, key in ((10, 17, 'k'), (17, 16, 'k'), (21, 18, 'k'), (14, 13, 'M'), (13, 20, 'D'), (19, 10, 'M')):
        p[x, y] = rgba(key)

    # the lashings cross all three sticks, down and to the right
    mx, my, _ = STICKS[1]
    for step in LASHINGS:
        cx, cy = mx + step, my - step
        for ax, ay, key in ((0, 1, 'x'), (0, 0, 'c'), (1, 0, 'C'), (1, -1, 'C')):   # shadow, then two turns of cord
            on = [k for k in range(-4, 8) if p[cx + ax + k, cy + ay + k][3]]
            for k in range(min(on), max(on) + 1):                  # over the gaps between sticks too
                p[cx + ax + k, cy + ay + k] = rgba(key)

    # the knot and loose tail of the lower lashing
    kx, ky = mx + LASHINGS[0] + 4, my - LASHINGS[0] + 4
    for x, y, key in ((kx, ky, 'C'), (kx + 1, ky, 'c'), (kx, ky + 1, 'c'), (kx + 1, ky + 1, 'x'),
                      (kx + 2, ky + 2, 'c'), (kx + 2, ky + 3, 'c'), (kx + 3, ky + 4, 'x'), (kx - 1, ky + 2, 'c'), (kx - 2, ky + 3, 'x')):
        p[x, y] = rgba(key)

    return outline(im)


# The carried bundle. Wide: seen from its side; narrow: seen end on.
HELD_WIDE = [
    '.......ooo',
    '......oHEo',
    '.....oHLMo',
    '....oCcMo.',
    '...oHCcDo.',
    '..oHLMDo..',
    '.oCcMDo...',
    'oHCcDo....',
    'oeMDo.....',
    '.ooo......',
]
HELD_NARROW = [
    '.ooo.',
    'oEHEo',
    'oHLMo',
    'oCCco',
    'oLMDo',
    'oLMDo',
    'oCCco',
    'oLMDo',
    'oeMDo',
    '.ooo.',
]
# Where the art's top-left corner goes, per direction (south, north, east, west),
# set from where the hands hold the other small carried items.
LEFT_AT = (('wide', 18, 15, False), ('wide', 4, 15, True), ('narrow', 18, 15, False), ('narrow', 12, 15, False))
RIGHT_AT = (('wide', 4, 15, True), ('wide', 18, 15, False), ('narrow', 15, 15, False), ('narrow', 9, 15, False))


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
        ITEM_DMI: (1, [(STATE, [splint()])]),
        LEFT_DMI: (4, [(STATE, [held(s) for s in LEFT_AT])]),
        RIGHT_DMI: (4, [(STATE, [held(s) for s in RIGHT_AT])]),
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
