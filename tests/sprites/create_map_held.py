"""Draw the folding map as it looks in the hand.

Rewrites the "map" state (four directions) in icons/mob/items/lefthand_weapons.dmi
and righthand_weapons.dmi; every other state keeps its pixels. The old picture was
a black square of five pixels with four coloured dots.

An opened sheet of paper with a fold down the middle, a wood, a river and a red
mark. What the hand or the body hides is left out, by the rules of
create_chemistry_held.py. Every pixel comes from this file. Run with Pillow from
the repository root:

    python3 tests/sprites/create_map_held.py                  write the sheets
    python3 tests/sprites/create_map_held.py --check          compare with the sheets
    python3 tests/sprites/create_map_held.py --preview <png>  a review sheet on a body
"""
import sys
from pathlib import Path

from PIL import Image, PngImagePlugin

sys.path.insert(0, str(Path(__file__).resolve().parent))
import create_chemistry_held as held  # noqa: E402
import fix_held_grenade_side as weapons  # noqa: E402

weapons.STATE = 'map'
INK = {
    'P': (226, 212, 176),  # paper in the light
    'p': (204, 188, 150),  # paper turned away
    'f': (164, 146, 110),  # the fold and the lower edge
    'g': (112, 138, 82),   # wood
    'b': (94, 140, 170),   # river
    'r': (184, 52, 40),    # the mark
}
# (x, y, rows) for the left hand: from the front, from its side facing west, and its bare back.
FRONT = (17, 13, (
    'PPPPfppp',
    'PggPfpbp',
    'PggPfbpp',
    'PPPbbprp',
    'PPbPfppp',
    'PbPPfggp',
    'ffffffff',
))
SIDE = (11, 14, (
    '.PPf.',
    'PPgf.',
    'PggPf',
    'PPbPf',
    'PbPPf',
    'PPPf.',
))
BACK = (17, 13, (
    'ppppfPPP',
    'ppppfPPP',
    'ppppfPPP',
    'ppppfPPP',
    'ppppfPPP',
    'ppppfPPP',
    'ffffffff',
))


def picture(art):
    x0, y0, rows = art
    im = held.new()
    for y, row in enumerate(rows):
        for x, ch in enumerate(row):
            if ch != '.':
                held.put(im, x0 + x, y0 + y, INK[ch])
    return im


def hands():
    """{sheet path: [south, north, east, west]}."""
    left, right = held.held_dirs([picture(FRONT), picture(SIDE), picture(BACK)], held.body_masks())
    return {weapons.LEFT: left, weapons.RIGHT: right}


def drawn(rel, pictures):
    """(sheet with the map in place, metadata text)."""
    text, sheet, at = weapons.read_sheet(held.ROOT / rel)
    for d, im in enumerate(pictures):
        sheet.paste(im, weapons.box(sheet, at + d))
    return sheet, text


def preview(out):
    z, s = 8, held.S
    body = held.body_frames()
    sheet = Image.new('RGBA', (4 * s * z, 2 * s * z), (88, 104, 84, 255))
    for r, pictures in enumerate(hands().values()):
        for d, im in enumerate(pictures):
            cell = Image.new('RGBA', (s, s), (88, 104, 84, 255))
            cell.alpha_composite(body[d])
            cell.alpha_composite(im)
            sheet.paste(cell.resize((s * z, s * z), Image.NEAREST), (d * s * z, r * s * z))
    sheet.save(out)
    print('wrote', out)


def main():
    if '--preview' in sys.argv:
        preview(sys.argv[sys.argv.index('--preview') + 1])
        return 0
    wrong = 0
    for rel, pictures in hands().items():
        sheet, text = drawn(rel, pictures)
        if '--check' in sys.argv:
            same = Image.open(held.ROOT / rel).convert('RGBA').tobytes() == sheet.tobytes()
            print('%s %s' % (rel, 'matches' if same else 'DIFFERS from the script'))
            wrong += not same
            continue
        meta = PngImagePlugin.PngInfo()
        meta.add_text('Description', text, zip=True)
        sheet.save(held.ROOT / rel, 'PNG', pnginfo=meta, optimize=True)
        print('wrote', rel)
    return 1 if wrong else 0


if __name__ == '__main__':
    sys.exit(main())
