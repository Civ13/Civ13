#!/usr/bin/env python3
"""Draw the parts of the side view inset (code/modules/1713/side_view.dm).

icons/mob/screen/side_view.dmi (32x40, one tile wide and one storey tall)
  ladder       a ladder from one floor to the next
  stairs_side  stairs climbing to the right, seen from the side (the game flips it for the left)
  stairs_end   the same stairs seen end on
  window       a framed pane, laid over the wall it stands in

icons/mob/screen/side_view_backdrop.dmi (480x224)
  backdrop     plain sky that everything else is inset into, so nothing spills past its edge

icons/mob/screen/side_view_frame.dmi (240x112)
  frame        the steel edge round the inset at its drawn size

icons/mob/screen/side_view_backdrop_tall.dmi (480x352), side_view_frame_tall.dmi (240x176)
  the same two for the 2.5D view (code/modules/1713/tilted_view.dm)

icons/mob/screen/side_view_buttons.dmi (16x16)
  tilt         look from above at an angle, or from the side again

The colours are kept close together on purpose: no bold stripes or checks.

  python3 tests/sprites/create_side_view.py                  write the sheets
  python3 tests/sprites/create_side_view.py --check          verify the committed sheets
"""
import sys
from pathlib import Path

from PIL import Image, ImageDraw

sys.path.insert(0, str(Path(__file__).resolve().parent))
from create_squad_camera import BRACKET, STEEL, STEEL_DARK, STEEL_LIGHT, button, check, write

ROOT = Path(__file__).resolve().parents[2]
SCREEN = ROOT / 'icons/mob/screen'

TILE, STOREY = 32, 40
SKY = (127, 151, 163, 255)
RAIL = (126, 104, 78, 255)
RAIL_DARK = (106, 87, 65, 255)
RUNG = (116, 95, 71, 255)
TREAD = (134, 110, 82, 255)
RISER = (118, 96, 72, 255)
SOFFIT = (100, 81, 61, 255)
PANE = (140, 163, 172, 255)
PANE_LIGHT = (154, 175, 182, 255)
FRAME = (112, 92, 72, 255)


def blank():
    im = Image.new('RGBA', (TILE, STOREY))
    return im, ImageDraw.Draw(im)


def ladder():
    im, d = blank()
    for y in range(4, STOREY, 7):
        d.rectangle((11, y, 20, y + 1), fill=RUNG)
    d.rectangle((9, 0, 11, STOREY - 1), fill=RAIL)
    d.rectangle((20, 0, 22, STOREY - 1), fill=RAIL_DARK)
    return im


def stairs_side():
    im, d = blank()
    steps = 8
    wide, tall = TILE // steps, STOREY // steps
    for i in range(steps):
        x, top = i * wide, STOREY - (i + 1) * tall
        d.rectangle((x, top, x + wide - 1, min(STOREY - 1, top + tall + 5)), fill=RISER)
        d.rectangle((x, min(STOREY - 1, top + tall + 4), x + wide - 1, min(STOREY - 1, top + tall + 5)), fill=SOFFIT)
        d.line((x, top, x + wide - 1, top), fill=TREAD)
    return im


def stairs_end():
    im, d = blank()
    d.rectangle((4, 0, 27, STOREY - 1), fill=RISER)
    # Each step a little lighter than the one under it, with no hard lines between them.
    for i in range(8):
        shade = tuple(RISER[c] + round((TREAD[c] - RISER[c]) * i / 7) for c in range(3)) + (255,)
        d.rectangle((5, STOREY - (i + 1) * 5, 26, STOREY - i * 5 - 1), fill=shade)
    return im


def window():
    im, d = blank()
    d.rectangle((8, 9, 23, 26), fill=FRAME)
    d.rectangle((10, 11, 21, 24), fill=PANE)
    d.line((11, 15, 15, 11), fill=PANE_LIGHT)
    d.line((11, 16, 16, 11), fill=PANE_LIGHT)
    return im


def frame(tall):
    im = Image.new('RGBA', (240, tall))
    d = ImageDraw.Draw(im)
    d.rectangle((0, 0, 239, tall - 1), outline=STEEL_DARK)
    d.rectangle((1, 1, 238, tall - 2), outline=STEEL)
    d.line((1, 1, 238, 1), fill=STEEL_LIGHT)
    d.line((1, 1, 1, tall - 2), fill=STEEL_LIGHT)
    return im


def tilt():
    """A box seen from above at an angle."""
    im = button('close')
    d = ImageDraw.Draw(im)
    d.rectangle((3, 4, 12, 12), fill=(30, 36, 33, 255))
    d.polygon(((4, 8), (6, 5), (12, 5), (10, 8)), outline=BRACKET)
    d.rectangle((4, 8, 10, 11), outline=BRACKET)
    d.line((12, 5, 12, 9), fill=BRACKET)
    d.line((12, 9, 10, 11), fill=BRACKET)
    return im


def sheets():
    return {
        SCREEN / 'side_view.dmi': (TILE, STOREY, [('ladder', ladder()), ('stairs_side', stairs_side()),
                                                  ('stairs_end', stairs_end()), ('window', window())]),
        SCREEN / 'side_view_backdrop.dmi': (480, 224, [('backdrop', Image.new('RGBA', (480, 224), SKY))]),
        SCREEN / 'side_view_frame.dmi': (240, 112, [('frame', frame(112))]),
        SCREEN / 'side_view_backdrop_tall.dmi': (480, 352, [('backdrop', Image.new('RGBA', (480, 352), SKY))]),
        SCREEN / 'side_view_frame_tall.dmi': (240, 176, [('frame', frame(176))]),
        SCREEN / 'side_view_buttons.dmi': (16, 16, [('tilt', tilt())]),
    }


def main():
    built = sheets()
    if '--check' in sys.argv[1:]:
        problems = [p for p in (check(path, *sheet) for path, sheet in built.items()) if p]
        for problem in problems:
            print('FAIL: ' + problem)
        if problems:
            return 1
        print('side view sheets match their generator')
        return 0
    for path, sheet in built.items():
        write(path, *sheet)
        print('wrote %s' % path.relative_to(ROOT))
    return 0


if __name__ == '__main__':
    sys.exit(main())
