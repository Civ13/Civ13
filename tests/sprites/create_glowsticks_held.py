#!/usr/bin/env python3
"""Draw the glowsticks as they look in the hand.

  icons/mob/items/lefthand_glowstick.dmi    32x32, four directions
  icons/mob/items/righthand_glowstick.dmi

Each colour has a dark and a lit picture, named as its inventory picture is
(icons/obj/cmss13_ports.dmi). What the hand or the body hides is left out, by the
rules of create_chemistry_held.py.

  python3 tests/sprites/create_glowsticks_held.py                  write the sheets
  python3 tests/sprites/create_glowsticks_held.py --check          compare with the sheets
  python3 tests/sprites/create_glowsticks_held.py --preview <png>  a review sheet on a body
"""
import sys
from pathlib import Path

from PIL import Image

sys.path.insert(0, str(Path(__file__).resolve().parent))
import create_chemistry_held as held  # noqa: E402

LEFT_DMI = 'icons/mob/items/lefthand_glowstick.dmi'
RIGHT_DMI = 'icons/mob/items/righthand_glowstick.dmi'
CAP = (42, 42, 46)
# colour = dark tube, lit edge, lit middle
TUBES = {
    'green': ((82, 158, 92), (38, 222, 66), (196, 255, 204)),
    'blue': ((74, 104, 160), (44, 118, 255), (190, 220, 255)),
    'red': ((160, 78, 78), (246, 48, 48), (255, 204, 196)),
    'yellow': ((166, 156, 84), (244, 222, 38), (255, 250, 200)),
}
HALO = 70  # how strongly a lit tube colours the air beside it, of 255
# Both pictures are of the left hand: lowest pixel of the tube, and how far it has leaned over at each pixel up.
FRONT = (21, 21, [0, 0, 0, 0, 0, 1, 1, 1, 1, 2, 2, 2, 2])
SIDE = (17, 20, [0, -1, -1, -2, -3, -3, -4, -5, -5, -6, -7, -7])


def stick(art, colour, lit):
    """One glowstick, two pixels wide, with its cap at the bottom."""
    x0, y0, leans = art
    dark, edge, middle = TUBES[colour]
    im = held.new()
    tube = {}
    for up, lean in enumerate(leans):
        for wide in (0, 1):
            tube[(x0 + lean + wide, y0 - up)] = (middle if wide == 0 and 0 < up < len(leans) - 1 else edge) if lit else (dark if wide == 0 else held_shade(dark))
    if lit:
        for x, y in tube:
            for near in ((x - 1, y), (x + 1, y), (x, y - 1), (x, y + 1)):
                if near not in tube:
                    held.put(im, near[0], near[1], edge, HALO)
    for (x, y), c in tube.items():
        held.put(im, x, y, c)
    for wide in (0, 1):
        held.put(im, x0 + leans[0] + wide, y0 + 1, CAP)
    return im


def held_shade(c):
    return tuple(int(v * 0.78) for v in c)


def states():
    masks = held.body_masks()
    left, right = [], []
    for colour in TUBES:
        for lit in (False, True):
            art = [stick(FRONT, colour, lit), stick(SIDE, colour, lit), stick(FRONT, colour, lit)]
            pair = held.held_dirs(art, masks)
            name = 'glowstick_%s%s' % (colour, '_on' if lit else '')
            left.append((name, 4, 0, [pair[0]]))
            right.append((name, 4, 0, [pair[1]]))
    return {LEFT_DMI: left, RIGHT_DMI: right}


def preview(out, built):
    z, s = 5, held.S
    body = held.body_frames()
    rows = [(a, b) for a, b in zip(built[LEFT_DMI], built[RIGHT_DMI])]
    sheet = Image.new('RGBA', (8 * s * z, len(rows) * s * z), (40, 44, 48, 255))
    for r, (a, b) in enumerate(rows):
        for c, im in enumerate(a[3][0] + b[3][0]):
            cell = Image.new('RGBA', (s, s), (52, 50, 60, 255) if r % 2 else (88, 104, 84, 255))
            cell.alpha_composite(body[c % 4])
            cell.alpha_composite(im)
            sheet.paste(cell.resize((s * z, s * z), Image.NEAREST), (c * s * z, r * s * z))
    sheet.save(out)
    print('wrote', out)


def main():
    built = states()
    if '--preview' in sys.argv:
        preview(sys.argv[sys.argv.index('--preview') + 1], built)
        return 0
    if '--check' in sys.argv:
        return 0 if all([held.check(held.ROOT / path, s) for path, s in built.items()]) else 1
    for path, s in built.items():
        held.write_dmi(held.ROOT / path, s)
        print('wrote', path)
    return 0


if __name__ == '__main__':
    sys.exit(main())
