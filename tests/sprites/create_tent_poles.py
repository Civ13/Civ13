#!/usr/bin/env python3
"""The two poles at one end of a canopy (tent_poles in icons/obj/structures.dmi), for the tilted view.

  python3 tests/sprites/create_tent_poles.py [--check]
"""
import argparse
import sys
from pathlib import Path

from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / 'tools'))
from dmi import Dmi  # noqa: E402

SHEET = ROOT / 'icons/obj/structures.dmi'
STATE = 'tent_poles'
HEIGHT = 20
WOOD, WOOD_LIT, WOOD_DARK = '#6b4a2c', '#8f683f', '#3c2817'


def poles():
    im = Image.new('RGBA', (32, 32))
    d = ImageDraw.Draw(im)
    for x in (2, 27):
        d.rectangle((x, 32 - HEIGHT, x + 2, 31), fill=WOOD)
        d.line((x, 32 - HEIGHT, x, 31), fill=WOOD_LIT)
        d.line((x + 2, 32 - HEIGHT, x + 2, 31), fill=WOOD_DARK)
    return im


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--check', action='store_true')
    args = parser.parse_args()
    sheet = Dmi.from_file(SHEET)
    held = [s for s in sheet.states if s.name == STATE]
    drawn = poles()
    if args.check:
        same = len(held) == 1 and held[0].get_frame().convert('RGBA').tobytes() == drawn.tobytes()
        print('current' if same else 'stale')
        return 0 if same else 1
    sheet.states = [s for s in sheet.states if s.name != STATE]
    sheet.state(STATE).frame(drawn)
    sheet.to_file(SHEET)
    return 0


if __name__ == '__main__':
    sys.exit(main())
