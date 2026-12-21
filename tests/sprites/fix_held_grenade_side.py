"""Give the held grenade a proper west view.

The "grenade" state in icons/mob/items/lefthand_weapons.dmi and
righthand_weapons.dmi had west frames that were two-pixel slivers hanging off
the front and back of the body. Facing west now shows what facing east shows,
mirrored about the body (x becomes 31 - x): each hand's west frame is the
other hand's east frame, flipped. No new art is drawn; every pixel comes from
the sheets' own east frames. Run with Pillow from the repository root:

    python3 tests/sprites/fix_held_grenade_side.py [--check]

Running it again changes nothing.
"""
import re
import sys
from pathlib import Path
from PIL import Image, PngImagePlugin

ROOT = Path(__file__).resolve().parents[2]
S = 32
LEFT = 'icons/mob/items/lefthand_weapons.dmi'
RIGHT = 'icons/mob/items/righthand_weapons.dmi'
STATE = 'grenade'
EAST, WEST = 2, 3
BODY_MIRROR = 31


def read_sheet(path):
    """(metadata text, RGBA sheet, index of the state's first tile)."""
    src = Image.open(path)
    text = src.info['Description']
    at = 0
    for block in re.split(r'(?m)^state = ', text)[1:]:
        name = re.match(r'"(.*)"', block).group(1)
        dirs = int(re.search(r'\tdirs = (\d+)', block).group(1))
        frames = int(re.search(r'\tframes = (\d+)', block).group(1))
        if name == STATE:
            if (dirs, frames) != (4, 1):
                raise SystemExit('%s: "%s" is not a four-direction still' % (path, STATE))
            return text, src.convert('RGBA'), at
        at += dirs * frames
    raise SystemExit('%s: no "%s" state' % (path, STATE))


def box(sheet, i):
    cols = sheet.width // S
    return ((i % cols) * S, (i // cols) * S, (i % cols) * S + S, (i // cols) * S + S)


def mirrored(tile):
    out = Image.new('RGBA', (S, S))
    for x in range(S):
        for y in range(S):
            px = tile.getpixel((x, y))
            if px[3] and 0 <= BODY_MIRROR - x < S:
                out.putpixel((BODY_MIRROR - x, y), px)
    return out


def fixed():
    """{path: (sheet with the west frame in place, metadata text)}."""
    left_text, left, left_at = read_sheet(ROOT / LEFT)
    right_text, right, right_at = read_sheet(ROOT / RIGHT)
    left_west = mirrored(right.crop(box(right, right_at + EAST)))
    right_west = mirrored(left.crop(box(left, left_at + EAST)))
    left.paste(left_west, box(left, left_at + WEST))
    right.paste(right_west, box(right, right_at + WEST))
    return {LEFT: (left, left_text), RIGHT: (right, right_text)}


def main():
    check = '--check' in sys.argv
    wrong = 0
    for rel, (sheet, text) in fixed().items():
        if check:
            same = Image.open(ROOT / rel).convert('RGBA').tobytes() == sheet.tobytes()
            print('%s %s' % (rel, 'matches' if same else 'DIFFERS from the script'))
            wrong += not same
        else:
            meta = PngImagePlugin.PngInfo()
            meta.add_text('Description', text, zip=True)
            sheet.save(ROOT / rel, format='PNG', pnginfo=meta, optimize=True)
            print('wrote', rel)
    return 1 if wrong else 0


if __name__ == '__main__':
    sys.exit(main())
