#!/usr/bin/env python3
"""Tracks and droppings of wild animals (icons/obj/animal_signs.dmi).

Each print is a few dark pixels, pressed into the ground: a darker near edge and a lighter far one. A state shows two or three
steps of a walk going north and is turned a quarter at a time for the other ways.

  python3 tests/sprites/create_animal_signs.py [--check] [--preview FILE]
"""
import argparse
import io
import sys
from pathlib import Path

from PIL import Image, PngImagePlugin

ROOT = Path(__file__).resolve().parents[2]
SHEET = ROOT / 'icons/obj/animal_signs.dmi'
DARK, MID, RIM = (38, 27, 18, 230), (58, 42, 28, 200), (150, 130, 96, 110)

# One print, seen from above and going up: # deep, + shallow.
PRINTS = {
    'hoof': ['#.#', '#.#', '+.+'],
    'paw': ['#.#', '.+.', '###', '+#+'],
    'bear': ['#.#.#', '#####', '+###+', '.###.', '.+#+.'],
    'hind': ['#.#', '#.#', '#.#', '+.+'],
    'fore': ['#', '+'],
    'bird': ['#.#.#', '.###.', '..#..', '..+..'],
}
# state -> [(print, column, row)]
WALKS = {
    'hoof': [('hoof', 11, 3), ('hoof', 17, 9), ('hoof', 11, 16), ('hoof', 17, 23)],
    'paw': [('paw', 12, 3), ('paw', 17, 10), ('paw', 12, 17), ('paw', 17, 24)],
    'bear': [('bear', 9, 3), ('bear', 18, 12), ('bear', 9, 21)],
    'rabbit': [('hind', 14, 4), ('fore', 14, 10), ('fore', 16, 12), ('hind', 14, 19), ('fore', 14, 25), ('fore', 16, 27)],
    'bird': [('bird', 11, 4), ('bird', 16, 12), ('bird', 11, 20)],
}


def press(im, kind, x, y):
    for up, row in enumerate(PRINTS[kind]):
        for over, mark in enumerate(row):
            if mark == '.':
                continue
            im.putpixel((x + over, y + up), DARK if mark == '#' else MID)
            below = PRINTS[kind][up + 1][over] if up + 1 < len(PRINTS[kind]) else '.'
            if below == '.' and im.getpixel((x + over, y + up + 1))[3] == 0:
                im.putpixel((x + over, y + up + 1), RIM)


def walk(state):
    im = Image.new('RGBA', (32, 32))
    for kind, x, y in WALKS[state]:
        press(im, kind, x, y)
    return im


def droppings():
    im = Image.new('RGBA', (32, 32))
    for x, y in ((13, 14), (16, 13), (18, 16), (15, 17), (12, 18), (17, 19)):
        for over, up, colour in ((0, 0, (92, 68, 44, 255)), (1, 0, (74, 53, 34, 255)), (0, 1, (54, 38, 25, 255)), (1, 1, (42, 29, 19, 255))):
            im.putpixel((x + over, y + up), colour)
    return im


def pictures():
    """state -> its south, north, east and west pictures."""
    made = {}
    for state in WALKS:
        north = walk(state)
        made[state] = [north.rotate(180), north, north.rotate(-90), north.rotate(90)]
    made['droppings'] = [droppings()] * 4
    return made


def sheet(made):
    out = Image.new('RGBA', (32 * 4, 32 * len(made)))
    text = '# BEGIN DMI\nversion = 4.0\n\twidth = 32\n\theight = 32\n'
    for row, (state, ways) in enumerate(made.items()):
        for column, im in enumerate(ways):
            out.paste(im, (column * 32, row * 32))
        text += f'state = "{state}"\n\tdirs = 4\n\tframes = 1\n'
    info = PngImagePlugin.PngInfo()
    info.add_text('Description', text + '# END DMI\n', zip=True)
    data = io.BytesIO()
    out.save(data, 'PNG', pnginfo=info)
    return out, data.getvalue()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--check', action='store_true')
    parser.add_argument('--preview', type=Path)
    args = parser.parse_args()
    picture, data = sheet(pictures())
    if args.preview:
        ground = Image.new('RGBA', picture.size, (92, 122, 60, 255))
        ground.alpha_composite(picture)
        ground.resize((ground.width * 5, ground.height * 5), Image.NEAREST).save(args.preview)
    if args.check:
        if list(Image.open(SHEET).convert('RGBA').getdata()) != list(picture.getdata()):
            sys.exit(f'{SHEET.name} is out of date')
        return
    SHEET.write_bytes(data)


if __name__ == '__main__':
    main()
