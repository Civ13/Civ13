"""Original hand-placed 32px art for the hand-cranked box coffee mill.

Every pixel comes from the fixed palette and the coordinates in this file;
there is no external, traced or generated artwork. Released under Civ13's
AGPL-3.0 licence. Run with Pillow from the repository root:

    python3 tests/sprites/create_coffee_mill.py [--check] [--preview sheet.png]

It writes icons/obj/coffee_mill.dmi (one direction, one frame per state):

- coffee_mill: a small wooden box mill with a closed drawer, an iron hopper
  bowl on top and an iron crank with a wooden knob.
- coffee_mill_full: the same with the drawer pulled a little open, showing
  the dark coffee grounds in it.

`--check` verifies the committed sheet without writing; `--preview <png>`
writes a 4x review sheet. To change the look, edit this script and rerun it;
do not hand-edit the DMI.
"""
import sys
from pathlib import Path
from PIL import Image, PngImagePlugin

ROOT = Path(__file__).resolve().parents[2]
DMI = ROOT / 'icons/obj/coffee_mill.dmi'
S = 32

PAL = {
    # wood, dark to light
    'k': '#24140a', 'o': '#3a2110', 'd': '#5a3519', 'm': '#7a4b24', 'l': '#9c6633', 'h': '#c08a4e',
    # iron, dark to light (the mortar and pestle greys)
    'K': '#37373b', 'D': '#56565b', 'M': '#7c7d82', 'L': '#a1a2a6', 'H': '#c8c9cc',
    # brass drawer pull
    'b': '#8f6a1c', 'B': '#ecd06a',
    # coffee grounds
    'G': '#3b2110', 'c': '#5a3418', 'C': '#7d4f2a',
}

# Light comes from the upper left. The box is seen from the front and slightly
# above, so its top shows as a thin lighter strip under the hopper.
BODY = [
    # 6
    '................oooo....',   # 3  knob
    '...............ohhlmo...',   # 4
    '...............ohlmdo...',   # 5
    '...............olmddo...',   # 6
    '.........KKKKKKKKoDDo...',   # 7  crank arm
    '.........KHLLLLLMMMDK...',   # 8
    '.........KLDKKKKKKKKK...',   # 9
    '.........KLDK...........',   # 10 axle
    '...KKKKKKKLDKKKKKKK.....',   # 11 hopper rim
    '..KHHLLLLKLDKMMMMMDK....',   # 12
    '..KLKKKKKKKKKKKKKKDK....',   # 13 the dark inside of the bowl
    '..KMLLLLMMMMMMMMDDDK....',   # 14
    '...KMLLMMMMMMMMDDDK.....',   # 15
    '....KMLMMMMMMMDDDK......',   # 16
    '..kkkKKKKKKKKKKKKkkk....',   # 17 box top edge
    '..khhhhhhllllllllllk....',   # 18 box top
    '..kooooooooooooooook....',   # 19
    '..klllllllmmmmmmmmdk....',   # 20 box front
    '..klmmmmmmmmmmmmmddk....',   # 21
    '..klmooooooooooooddk....',   # 22 drawer
    '..klmollllllmmmmoddk....',   # 23
    '..klmolmmmbBmmmdoddk....',   # 24
    '..klmolmmmbbmmddoddk....',   # 25
    '..klmomddddddddooddk....',   # 26
    '..klmooooooooooooddk....',   # 27
    '.kkkkkkkkkkkkkkkkkkkk...',   # 28 base
    '.kllmmmmmmmmmmmmmmddk...',   # 29
    '.kkkkkkkkkkkkkkkkkkkk...',   # 30
]
BODY_Y = 3
BODY_X = 5

# The pulled-out drawer covers rows 22 to 30 of the body: the grounds show in
# the open top, and the drawer front hangs lower, over the base.
DRAWER_OPEN = [
    'kkkkkkkkkkkkkk',   # 22 the opening in the box
    'kkGcGGcCGcGGkk',   # 23 grounds
    'kocGCcGGcGcGok',   # 24
    'kollllllmmmmok',   # 25 drawer front, one row wider than when shut
    'kolmmmbBmmmdok',   # 26
    'kolmmmbbmmddok',   # 27
    'komdddddddddok',   # 28
    'kooooooooooook',   # 29
    '.kkkkkkkkkkkk.',   # 30
]
DRAWER_X = BODY_X + 4
DRAWER_Y = 22


def rgba(ch):
    c = PAL[ch]
    return (int(c[1:3], 16), int(c[3:5], 16), int(c[5:7], 16), 255)


def stamp(im, x, y, rows):
    px = im.load()
    for j, row in enumerate(rows):
        for i, ch in enumerate(row):
            if ch != '.':
                px[x + i, y + j] = rgba(ch)


def mill(full):
    im = Image.new('RGBA', (S, S))
    stamp(im, BODY_X, BODY_Y, BODY)
    if full:
        stamp(im, DRAWER_X, DRAWER_Y, DRAWER_OPEN)
    return im


def build():
    return [('coffee_mill', [mill(False)], None), ('coffee_mill_full', [mill(True)], None)]


def description(states):
    lines = ['# BEGIN DMI', 'version = 4.0', '\twidth = %d' % S, '\theight = %d' % S]
    for name, frames, delays in states:
        lines += ['state = "%s"' % name, '\tdirs = 1', '\tframes = %d' % len(frames)]
        if delays:
            lines.append('\tdelay = %s' % ','.join(str(d) for d in delays))
    return '\n'.join(lines + ['# END DMI', ''])


def write_dmi(path, states, cols=4):
    frames = [f for _, fs, _ in states for f in fs]
    sheet = Image.new('RGBA', (cols * S, -(-len(frames) // cols) * S))
    for i, f in enumerate(frames):
        sheet.paste(f, ((i % cols) * S, (i // cols) * S))
    meta = PngImagePlugin.PngInfo()
    meta.add_text('Description', description(states), zip=True)
    path.parent.mkdir(parents=True, exist_ok=True)
    sheet.save(path, format='PNG', pnginfo=meta, optimize=True)


def check(states, cols=4):
    im = Image.open(DMI)
    if im.info.get('Description') != description(states):
        sys.exit('%s metadata is stale; rerun %s' % (DMI.relative_to(ROOT), Path(__file__).name))
    im = im.convert('RGBA')
    frames = [f for _, fs, _ in states for f in fs]
    for i, f in enumerate(frames):
        x, y = (i % cols) * S, (i // cols) * S
        if im.crop((x, y, x + S, y + S)).tobytes() != f.tobytes():
            sys.exit('%s pixels are stale; rerun %s' % (DMI.relative_to(ROOT), Path(__file__).name))
    print('%s matches %s (%s)' % (DMI.relative_to(ROOT), Path(__file__).name, ', '.join(n for n, _, _ in states)))


def preview(states, out):
    """Review sheet of the actual sprite pixels at 4x; not a gameplay screenshot."""
    z, pad = 4, 8
    backs = [(214, 208, 190, 255), (96, 128, 72, 255), (34, 34, 38, 255)]
    frames = [f for _, fs, _ in states for f in fs]
    img = Image.new('RGBA', (pad + len(frames) * (S * z + pad), pad + len(backs) * (S * z + pad)), (60, 60, 64, 255))
    for row, back in enumerate(backs):
        for col, f in enumerate(frames):
            x, y = pad + col * (S * z + pad), pad + row * (S * z + pad)
            img.paste(back, (x, y, x + S * z, y + S * z))
            img.alpha_composite(f.resize((S * z, S * z), Image.NEAREST), (x, y))
    Path(out).parent.mkdir(parents=True, exist_ok=True)
    img.save(out)


if __name__ == '__main__':
    new = build()
    if '--check' in sys.argv:
        check(new)
    else:
        write_dmi(DMI, new)
    if '--preview' in sys.argv:
        preview(new, sys.argv[sys.argv.index('--preview') + 1])
