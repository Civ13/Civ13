"""Cuts loose water and lava out of the game's own floodwater and lava.

Writes icons/effects/loose_liquid.dmi (code/modules/1713/liquids/loose_liquid.dm).
Nothing new is drawn: the water is flood1-flood4 of icons/effects/floodwater.dmi
and the lava is lava0-lava2 of icons/turf/floors.dmi, with a ragged bank cut
into every side that has no more of it beside it.

States, all 32x32, 1 dir, with the frames and timing of their source:

  water-B-N   B 1-4: a film, knee-deep, chest-deep, over the head
  lava-S-N    S 0-2: deep and bright, thinner, a hardening skin

N adds up the sides that join (NORTH 1, SOUTH 2, EAST 4, WEST 8), 0-15.
The banks lie still, so nothing flickers along them.

    python3 tests/sprites/create_loose_liquid.py
    python3 tests/sprites/create_loose_liquid.py --check
    python3 tests/sprites/create_loose_liquid.py --preview <png>
"""
import re
import sys
from pathlib import Path

from PIL import Image, PngImagePlugin

ROOT = Path(__file__).resolve().parents[2]
SHEET = ROOT / 'icons/effects/loose_liquid.dmi'
SIZE = 32
NORTH, SOUTH, EAST, WEST = 1, 2, 4, 8
# How far the bank reaches in along a side, pixel by pixel. Both ends are the
# same, so a bank runs on unbroken from tile to tile.
BANK = [3, 3, 4, 4, 3, 2, 2, 3, 3, 4, 4, 4, 3, 3, 2, 2, 3, 4, 4, 3, 3, 2, 2, 2, 3, 3, 4, 3, 3, 2, 3, 3]
ROUND = 6
# A darker line where the bank ends, as a share of the colour kept.
RIM = 0.72


def read_states(path, wanted):
    """Returns {state: (frames, delay line)} for one-direction states."""
    image = Image.open(path)
    text = image.info['Description']
    image = image.convert('RGBA')
    columns = image.width // SIZE
    found, index = {}, 0
    for name, body in re.findall(r'state = "(.*?)"\n((?:\t.*\n)*)', text):
        dirs = int(re.search(r'dirs = (\d+)', body)[1])
        frames = int(re.search(r'frames = (\d+)', body)[1])
        delay = re.search(r'\tdelay = (.*)\n', body)
        if name in wanted and name not in found:
            assert dirs == 1, name
            tiles = []
            for k in range(index, index + frames):
                x, y = k % columns * SIZE, k // columns * SIZE
                tiles.append(image.crop((x, y, x + SIZE, y + SIZE)))
            found[name] = (tiles, delay[1] if delay else None)
        index += dirs * frames
    return found


def shape(joined):
    """Returns {(x, y): 0 outside, 1 rim, 2 inside} for the sides that join."""
    def inside(x, y):
        near = []  # distance past the bank of each open side
        for side, depth, along in ((NORTH, y, x), (SOUTH, SIZE - 1 - y, x), (WEST, x, y), (EAST, SIZE - 1 - x, y)):
            if not joined & side:
                near.append((side, depth - BANK[along]))
        if any(gap < 0 for _, gap in near):
            return False
        gaps = dict(near)
        for a in (NORTH, SOUTH):
            for b in (EAST, WEST):
                if a in gaps and b in gaps and gaps[a] + gaps[b] < ROUND:
                    return False
        return True

    area = {(x, y): inside(x, y) for x in range(SIZE) for y in range(SIZE)}
    out = {}
    for (x, y), wet in area.items():
        edge = wet and any(not area.get(at, True) for at in ((x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)))
        out[x, y] = 0 if not wet else 1 if edge else 2
    return out


def cut(tile, mask):
    result = tile.copy()
    pixels = result.load()
    for (x, y), part in mask.items():
        red, green, blue, alpha = pixels[x, y]
        if part == 0:
            pixels[x, y] = (0, 0, 0, 0)
        elif part == 1:
            pixels[x, y] = (int(red * RIM), int(green * RIM), int(blue * RIM), alpha)
    return result


def build():
    water = read_states(ROOT / 'icons/effects/floodwater.dmi', ['flood1', 'flood2', 'flood3', 'flood4'])
    lava = read_states(ROOT / 'icons/turf/floors.dmi', ['lava0', 'lava1', 'lava2'])
    masks = [shape(n) for n in range(16)]
    states = []
    for kind, source, names in (('water', water, ['flood1', 'flood2', 'flood3', 'flood4']), ('lava', lava, ['lava0', 'lava1', 'lava2'])):
        for i, name in enumerate(names):
            tiles, delay = source[name]
            for n in range(16):
                states.append((f'{kind}-{i + (kind == "water")}-{n}', [cut(tile, masks[n]) for tile in tiles], delay))
    return states


def sheet(states):
    tiles = [tile for _, frames, _ in states for tile in frames]
    columns = 48
    image = Image.new('RGBA', (columns * SIZE, -(-len(tiles) // columns) * SIZE))
    for i, tile in enumerate(tiles):
        image.paste(tile, (i % columns * SIZE, i // columns * SIZE))
    text = f'# BEGIN DMI\nversion = 4.0\n\twidth = {SIZE}\n\theight = {SIZE}\n'
    for name, frames, delay in states:
        text += f'state = "{name}"\n\tdirs = 1\n\tframes = {len(frames)}\n'
        if delay and len(frames) > 1:
            text += f'\tdelay = {delay}\n'
    return image, text + '# END DMI\n'


def main():
    image, text = sheet(build())
    if '--check' in sys.argv:
        have = Image.open(SHEET)
        same = have.info['Description'] == text and have.convert('RGBA').tobytes() == image.tobytes()
        print('loose_liquid.dmi matches' if same else 'loose_liquid.dmi differs: run create_loose_liquid.py')
        return 0 if same else 1
    if '--preview' in sys.argv:
        shown = Image.new('RGBA', (16 * 36, 7 * 36), (92, 110, 64, 255))
        for i, (_, frames, _) in enumerate(build()):
            shown.alpha_composite(frames[0], (i % 16 * 36 + 2, i // 16 * 36 + 2))
        shown.resize((shown.width * 2, shown.height * 2), 0).save(sys.argv[-1])
        return 0
    info = PngImagePlugin.PngInfo()
    info.add_text('Description', text, zip=True)
    image.save(SHEET, format='PNG', pnginfo=info, optimize=True)
    print(f'wrote {SHEET.relative_to(ROOT)}')
    return 0


if __name__ == '__main__':
    raise SystemExit(main())
