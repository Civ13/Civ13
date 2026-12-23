#!/usr/bin/env python3
"""Car trailers (icons/obj/trailers.dmi): a low one for goods and a slatted one for animals, shut and open, from four sides.

  python3 tests/sprites/create_trailers.py [--check] [--preview FILE]
"""
import argparse
import io
import sys
from pathlib import Path

from PIL import Image, ImageDraw, PngImagePlugin

ROOT = Path(__file__).resolve().parents[2]
SHEET = ROOT / 'icons/obj/trailers.dmi'
OUT, FRAME, FRAME_LIT, TYRE, RIM = '#17181a', '#4b5157', '#7b838a', '#26272a', '#9aa1a6'
WOOD, WOOD_LIT, WOOD_DARK = '#8a6439', '#a87e4c', '#5f4426'
TARP, TARP_LIT, TARP_DARK = '#46614f', '#5d7b67', '#33483a'
SIDE, SIDE_LIT, SIDE_DARK, INSIDE = '#a9b0b3', '#cdd3d5', '#7d8588', '#2b2722'
STRAW, LAMP = '#b79a55', '#c23a2c'


def wheel(d, x, y):
    d.ellipse((x - 4, y - 4, x + 4, y + 4), fill=TYRE, outline=OUT)
    d.ellipse((x - 1, y - 1, x + 1, y + 1), fill=RIM)


def slats(d, x1, y1, x2, y2, open_):
    """A slatted wall: bars with the dark inside showing between them."""
    d.rectangle((x1, y1, x2, y2), fill=INSIDE, outline=OUT)
    if open_:
        d.rectangle((x1 + 1, y2 - 3, x2 - 1, y2 - 1), fill=STRAW)
    for y in range(y1 + 1, y2, 4):
        d.line((x1 + 1, y, x2 - 1, y), fill=SIDE_LIT)
        d.line((x1 + 1, y + 1, x2 - 1, y + 1), fill=SIDE)
    for x in (x1 + 1, (x1 + x2) // 2, x2 - 1):
        d.line((x, y1 + 1, x, y2 - 1), fill=SIDE_DARK)


def goods_side(d, open_):
    if not open_:
        d.polygon([(3, 13), (6, 9), (22, 9), (25, 13)], fill=TARP, outline=OUT)
        d.line((7, 10, 21, 10), fill=TARP_LIT)
        for x in (9, 14, 19):
            d.line((x, 10, x, 12), fill=TARP_DARK)
    d.rectangle((2, 13, 26, 21), fill=WOOD, outline=OUT)
    for y in (14, 17):
        d.line((3, y, 25, y), fill=WOOD_LIT)
    for y in (16, 19):
        d.line((3, y, 25, y), fill=WOOD_DARK)
    for x in (6, 14, 22):
        d.line((x, 14, x, 20), fill=FRAME)


def side(kind, open_):
    """Going east: the shaft is on the right."""
    im = Image.new('RGBA', (32, 32))
    d = ImageDraw.Draw(im)
    d.line((26, 23, 31, 23), fill=FRAME_LIT)
    d.line((26, 24, 31, 24), fill=OUT)
    if kind == 'goods':
        goods_side(d, open_)
    else:
        slats(d, 2, 5, 26, 21, open_)
        d.rectangle((1, 3, 27, 5), fill=SIDE_LIT, outline=OUT)
        if open_:
            d.polygon([(2, 21), (2, 18), (0, 24), (0, 26)], fill=WOOD, outline=OUT)
    d.rectangle((2, 21, 26, 23), fill=FRAME, outline=OUT)
    d.point((3, 22), fill=LAMP)
    wheel(d, 13, 25)
    return im


def end(kind, open_, front):
    im = Image.new('RGBA', (32, 32))
    d = ImageDraw.Draw(im)
    for x in (4, 25):
        d.rectangle((x, 20, x + 3, 28), fill=TYRE, outline=OUT)
    if kind == 'goods':
        if not open_:
            d.polygon([(6, 13), (9, 8), (23, 8), (26, 13)], fill=TARP, outline=OUT)
            d.line((10, 9, 22, 9), fill=TARP_LIT)
        d.rectangle((6, 13, 26, 23), fill=WOOD, outline=OUT)
        for y in (14, 18):
            d.line((7, y, 25, y), fill=WOOD_LIT)
        for y in (17, 21):
            d.line((7, y, 25, y), fill=WOOD_DARK)
    else:
        slats(d, 6, 5, 26, 23, open_)
        d.rectangle((5, 3, 27, 5), fill=SIDE_LIT, outline=OUT)
        if open_ and not front:
            d.rectangle((8, 7, 24, 22), fill=INSIDE, outline=OUT)
            d.rectangle((9, 19, 23, 21), fill=STRAW)
            d.rectangle((8, 23, 24, 29), fill=WOOD, outline=OUT)
            for y in (25, 27):
                d.line((9, y, 23, y), fill=WOOD_DARK)
    d.rectangle((6, 23, 26, 25), fill=FRAME, outline=OUT) if not (open_ and kind != 'goods' and not front) else None
    if front:
        d.line((15, 25, 15, 31), fill=FRAME_LIT)
        d.line((16, 25, 16, 31), fill=OUT)
    elif kind == 'goods' or not open_:
        d.point([(7, 24), (8, 24), (24, 24), (25, 24)], fill=LAMP)
    return im


def pictures():
    """state -> its south, north, east and west pictures."""
    made = {}
    for kind in ('goods', 'animals'):
        for open_ in (False, True):
            east = side(kind, open_)
            made[kind + ('_open' if open_ else '')] = [end(kind, open_, True), end(kind, open_, False), east, east.transpose(Image.FLIP_LEFT_RIGHT)]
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
        ground.resize((ground.width * 6, ground.height * 6), Image.NEAREST).save(args.preview)
    if args.check:
        if list(Image.open(SHEET).convert('RGBA').getdata()) != list(picture.getdata()):
            sys.exit(f'{SHEET.name} is out of date')
        return
    SHEET.write_bytes(data)


if __name__ == '__main__':
    main()
