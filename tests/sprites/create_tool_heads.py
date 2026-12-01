"""Hand-placed 32px art for the loose work-tool heads a smith forges or casts
before they are hafted: the hoe blade, sickle blade, scythe blade, pick-mattock
head, pitchfork tines and hammer head.

Every pixel is placed by this script from a fixed palette (Pillow only); no
external or generated artwork. The heads are small unhafted pieces lying flat,
with the footprint and 1px dark outline of the crude heads in
icons/obj/metallurgy.dmi (`crude_axehead`, `crude_pickaxe`, `crude_shovel`,
`crude_spearhead`), but drawn in the pale grey ramp of create_machine_parts.py
because the game tints each with its material's colour. Lit from the upper
left; the cutting edges carry the glint.

    python3 tests/sprites/create_tool_heads.py [--preview sheet.png] [--check]

Run with Pillow to reproduce icons/obj/tool_heads.dmi (states `hoe_head`,
`sickle_head`, `scythe_head`, `mattock_head`, `pitchfork_head` and
`hammer_head`). `--preview <png>` also writes a 4x review sheet with every head
untinted and in copper, bronze, iron and steel. `--check` writes nothing and
fails when the committed sheet differs from what this script draws.
Released under Civ13 AGPL-3.0.
"""
import importlib.util
import math
import sys
from pathlib import Path
from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parents[2]
DMI = ROOT / 'icons/obj/tool_heads.dmi'

spec = importlib.util.spec_from_file_location('create_machine_parts', ROOT / 'tests/sprites/create_machine_parts.py')
parts = importlib.util.module_from_spec(spec)
spec.loader.exec_module(parts)
G = parts.G
# one character per pixel: 0 glint, 1 lit, 2 face, 3 shade, 4 deep shade, H the eye
PAL = {'0': G[0], '1': G[1], '2': G[2], '3': G[3], '4': G[4], 'H': parts.HOLE}
# preview rows: label, colour multiplied in as the item's `color`
PREVIEW_TINTS = (('untinted', None), ('copper #B87333', (0xB8, 0x73, 0x33)), ('bronze #CD7F32', (0xCD, 0x7F, 0x32)),
                 ('iron #7f7f7f', (0x7F, 0x7F, 0x7F)), ('steel #a8b0b8', (0xA8, 0xB0, 0xB8)))


def centred(rows):
    """Stamp a bitmap in the middle of the tile and ring it with the outline."""
    f = parts.Frame()
    parts.stamp(f, rows, PAL, (32 - len(rows[0])) // 2, (32 - len(rows)) // 2)
    return f.outline()


def hoe_head():
    # the eye for the haft at the top, a thin neck, the wide blade flaring to its edge
    return centred([
        '......122.....',
        '.....1HH3.....',
        '.....1HH3.....',
        '......23......',
        '......23......',
        '......23......',
        '...1112222333.',
        '..112222222223',
        '.1122222222223',
        '.1222222222223',
        '11222222222233',
        '00000000000000',
    ])


def sickle_head():
    f = parts.Frame()
    # the blade is a crescent: an outer disc with an inner disc cut away
    for y in range(32):
        for x in range(32):
            outer = math.hypot(x - 16.5, y - 14.5)
            inner = math.hypot(x - 18.2, y - 16.0)
            if outer <= 8.6 and inner > 7.4 and not (x > 15 and y > 17) and not (x > 22 and y > 11):
                edge = inner - 7.4
                f.put(x, y, G[0] if edge < 0.8 else G[1] if outer < 7.8 else G[2])
    # the tang that is driven into the handle: a short narrow spike off the heel
    f.pts(G[2], (11, 22), (10, 23), (9, 24))
    f.pts(G[3], (12, 22), (11, 23), (10, 24), (9, 25), (8, 25))
    return f.outline()


def scythe_head():
    f = parts.Frame()
    # a long shallow arc from the heel (lower left) to the point (upper right),
    # widest at the heel; the cutting edge is the inside (lower) of the curve
    cx, cy, radius = 23.0, 35.0, 22.0
    for y in range(32):
        for x in range(32):
            dx, dy = x - cx, y - cy
            angle = math.degrees(math.atan2(-dy, dx))
            if not 75.0 <= angle <= 138.0:
                continue
            along = (138.0 - angle) / 63.0                 # 0 at the heel, 1 at the point
            width = 3.4 * (1.0 - along) ** 0.8 + 0.3
            depth = radius - math.hypot(dx, dy)            # 0 on the back, growing to the edge
            if 0.0 < depth <= width:
                f.put(x, y, G[3] if depth < 0.9 else G[0] if depth > width - 0.9 and along < 0.9 else G[1])
    # the tang turns back from the heel, with the knob that seats in the snath ring
    f.pts(G[2], (8, 23), (7, 24), (6, 25), (5, 26))
    f.pts(G[3], (9, 23), (8, 24), (7, 25), (6, 26))
    f.pts(G[1], (4, 26), (4, 27))
    f.pts(G[3], (5, 27))
    return f.outline()


def mattock_head():
    # pick to the left, the eye in the middle, the adze blade flaring to the right
    return centred([
        '...........1111.......0.',
        '.......11112HH2111...120',
        '....11122222HH2222111220',
        '..1122233332222333222220',
        '.1223......3333...333220',
        '123..................330',
        '13....................3.',
    ])


def pitchfork_head():
    # three tines on a curved shoulder, and the socket the haft is driven into
    return centred([
        '0...0...0',
        '1...1...1',
        '1...1...2',
        '1...1...2',
        '1...2...2',
        '1...2...3',
        '1...2...3',
        '2...2...3',
        '2...2...3',
        '21..2..23',
        '.2112223.',
        '..22233..',
        '...123...',
        '...123...',
        '...1H3...',
        '...1H3...',
        '...123...',
    ])


def hammer_head():
    # a double-faced head: a flared striking face at each end, the eye in the middle
    return centred([
        '.111........111.',
        '1222111111112223',
        '0222222222222223',
        '0222222HH2222223',
        '0222222HH2222223',
        '0222222HH2222223',
        '1233333333333334',
        '.333........344.',
    ])


def build():
    return {'hoe_head': ([hoe_head()], None), 'sickle_head': ([sickle_head()], None),
            'scythe_head': ([scythe_head()], None), 'mattock_head': ([mattock_head()], None),
            'pitchfork_head': ([pitchfork_head()], None), 'hammer_head': ([hammer_head()], None)}


def write_preview(path, states, scale=4):
    """Every head at 4x on a floor tile: one column per state, one row per tint."""
    cell, pad, label, side = 32 * scale, 8, 14, 104
    sheet = Image.new('RGBA', (side + (cell + pad) * len(states) + pad, label + (cell + pad) * len(PREVIEW_TINTS) + pad),
                      parts.DARK + (255,))
    draw = ImageDraw.Draw(sheet)
    for i, name in enumerate(states):
        draw.text((side + pad + i * (cell + pad), 2), name, fill=(232, 228, 214))
    for j, (title, colour) in enumerate(PREVIEW_TINTS):
        oy = label + pad + j * (cell + pad)
        draw.text((pad, oy + cell // 2 - 5), title, fill=(232, 228, 214))
        for i, (group, _) in enumerate(states.values()):
            im = group[0].image()
            tile = Image.new('RGBA', (32, 32), parts.FLOORS[(i + j) % 2] + (255,))
            tile.alpha_composite(parts.tinted(im, colour) if colour else im)
            sheet.alpha_composite(tile.resize((cell, cell), Image.NEAREST), (side + pad + i * (cell + pad), oy))
    Path(path).parent.mkdir(parents=True, exist_ok=True)
    sheet.convert('RGB').save(path)


def main():
    states = build()
    if '--check' in sys.argv:
        problems = parts.check(DMI, states)
        for p in problems:
            print('tool_heads.dmi: ' + p)
        if problems:
            sys.exit(1)
        print('tool_heads.dmi matches (%d states)' % len(states))
    else:
        parts.write_dmi(DMI, states)
    if '--preview' in sys.argv[1:-1]:
        write_preview(sys.argv[sys.argv.index('--preview') + 1], states)


if __name__ == '__main__':
    main()
