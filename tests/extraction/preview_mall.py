"""Labelled pictures of the mall map, drawn from its sprites by byond-devtools.

    python3 tests/extraction/preview_mall.py --devtools ../byond-devtools --byond <BYOND bin> --out data/mall-preview

A still of the authored map, not a game screenshot: openings in the upper
gallery look black here, and in the game show the shops below.
"""
import argparse
from pathlib import Path
import subprocess
import tempfile
from PIL import Image, ImageDraw, ImageFont
from mall_layout import (DRAIN_EXIT, FOOT_ENTRIES, FOOT_EXITS, H, HIGHWAY_EXITS, KEYED, OUTSIDE, ROAD_ENTRIES, ROADS, ROOMS,
                         STAIRS, TITLES, W)

ROOT = Path(__file__).resolve().parents[2]
STEP = 96  # tiles rendered at a time
HOMES = {2: ('Private safe houses', (1, 1, 88, 88)), 3: ('Shared hub', (20, 26, 77, 74))}
HUB = {'Lounge': (21, 27, 38, 73), 'Meeting square': (38, 27, 58, 60), 'Operations': (38, 60, 58, 73), 'Workshop': (58, 27, 75, 73)}


def level(devtools, extra, z, box, tile):
    x0, y0, x1, y1 = box
    picture = Image.new('RGB', ((x1 - x0 + 1) * tile, (y1 - y0 + 1) * tile))
    with tempfile.TemporaryDirectory() as folder:
        for left in range(x0, x1 + 1, STEP):
            for bottom in range(y0, y1 + 1, STEP):
                right, top = min(left + STEP - 1, x1), min(bottom + STEP - 1, y1)
                part = Path(folder) / f'{left}-{bottom}.png'
                subprocess.run(['node', devtools / 'src/cli.js', 'render', '--root', ROOT, '--dme', 'civ13.dme', *extra,
                                '--map', 'maps/extraction/interchange_mall.dmm', '--z', str(z), '--x1', str(left), '--y1', str(bottom),
                                '--x2', str(right), '--y2', str(top), '--grid', '0', '--out', part], check=True, stdout=subprocess.DEVNULL)
                with Image.open(part) as image:
                    image = image.convert('RGB').resize(((right - left + 1) * tile, (top - bottom + 1) * tile), Image.LANCZOS)
                    picture.paste(image, ((left - x0) * tile, (y1 - top) * tile))
    return picture


def label(picture, z, box, tile):
    x0, _, _, y1 = box
    draw = ImageDraw.Draw(picture)
    font, small = ImageFont.load_default(size=tile * 1.5), ImageFont.load_default(size=tile * 1.1)

    def write(x, y, text, face, fill='white', anchor='mm'):
        at = ((x - x0 + 0.5) * tile, (y1 - y + 0.5) * tile)
        left, top, right, bottom = draw.textbbox(at, text, font=face, anchor=anchor)
        draw.rounded_rectangle((left - 5, top - 4, right + 5, bottom + 4), 5, fill='#10151c')
        draw.text(at, text, font=face, fill=fill, anchor=anchor)

    rooms = {name: room for name, (room, _) in ROOMS[z].items()} if z in ROOMS else HUB if z == 3 else {}
    if z == 1:
        rooms = {**rooms, **OUTSIDE, **ROADS}
    for name, (left, bottom, right, top) in rooms.items():
        write((left + right) / 2, top - 1.5, name, font)
    if z not in ROOMS:
        return
    for name, (x, y) in STAIRS.items():
        write(x + 1, y - 2, f'{name} stairs', small, '#9be7ff')
    for number, (floor, x, y, _) in KEYED.items():
        if floor == z:
            write(x, y - 1.5, 'locked cache', small, '#ffb0a0')
    if z == 1:
        for x, y in ROAD_ENTRIES:
            write(x, y, 'cars arrive', small, '#ffe08a')
        for x, y in FOOT_ENTRIES:
            write(x, y, 'arrive on foot', small, '#ffe08a')
        for x, y, name in (*HIGHWAY_EXITS, *FOOT_EXITS, (*DRAIN_EXIT, 'Drain')):
            write(max(x, 12), y, f'exit: {name}', small, '#a8f0a0')


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--devtools', type=Path, required=True)
    parser.add_argument('--out', type=Path, required=True)
    parser.add_argument('--byond', help='BYOND bin folder, to read the types with')
    parser.add_argument('--tree', help='a saved type tree, in place of --byond')
    parser.add_argument('--tile', type=int, default=16, help='pixels a tile (32 is full size)')
    args = parser.parse_args()
    extra = ['--tree', args.tree] if args.tree else ['--byond', args.byond] if args.byond else []
    args.out.mkdir(parents=True, exist_ok=True)
    for z in (1, 2, 3, 4, 5):
        title, box = HOMES.get(z) or (TITLES[z], (1, 1, W, H) if z == 1 else (23, 25, 167, 125))
        picture = level(args.devtools.resolve(), extra, z, box, args.tile)
        picture.save(args.out / f'level-{z}.png')
        label(picture, z, box, args.tile)
        picture.save(args.out / f'level-{z}-labelled.png')
        print(f'{title}: {picture.width} x {picture.height}')


if __name__ == '__main__':
    main()
