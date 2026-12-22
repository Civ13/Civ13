"""Scripted pictures of a submarine's hull gun firing under water, for
icons/effects/hull_gun_water.dmi (32x32):

- `trail1` to `trail3`: the bubbles a slug leaves on one tile, along its way.
  Four directions, so they turn with a turned view, 12 frames, played once.
- `slug`: the slug itself, four directions.
- `puff`: the cloud of bubbles at the muzzle, 8 frames, played once.
- `strike`: bubbles and grit thrown up where a slug hits, 8 frames, played once.

The bubbles are pale with a dark lower edge, and they grow and thin out evenly:
nothing flashes. Every pixel comes from this script with fixed seeds, so a
rerun draws the same picture (Pillow only); no external or generated artwork.
Run it to write the sheet; `--check` compares the committed sheet instead,
`--preview <png>` writes a 4x sheet over deep sea. Released under Civ13
AGPL-3.0.
"""
import math
import random
import sys
from pathlib import Path
from PIL import Image, PngImagePlugin

ROOT = Path(__file__).resolve().parents[2]
ICON = ROOT / 'icons/effects/hull_gun_water.dmi'
SIZE = 32
FRAMES = 8
DELAY = 1.5
TRAIL_FRAMES = 12
TRAIL_DELAY = 2

LIGHT = (244, 249, 252)
MID = (208, 226, 238)
RIM = (30, 66, 104)  # keeps them off the pale lines of the water
GRIT = (96, 88, 80)
STEEL = [(34, 38, 46), (186, 192, 198), (122, 130, 138)]


def blank():
    return Image.new('RGBA', (SIZE, SIZE), (0, 0, 0, 0))


def dot(image, x, y, colour, alpha):
    x, y = round(x), round(y)
    if 0 <= x < SIZE and 0 <= y < SIZE and alpha > image.getpixel((x, y))[3] * 0.6:
        image.putpixel((x, y), colour + (max(0, min(255, round(alpha))),))


def bubble(image, x, y, size, alpha):
    """A bubble of 1 to 4 pixels across, lit from the upper left, with a dark lower edge."""
    for dx in range(size + 1):
        for dy in range(size + 1):
            corner = size > 2 and (dx in (0, size - 1) and dy in (0, size - 1))
            if dx < size and dy < size and not corner:
                bright = dx + dy < size
                dot(image, x + dx, y + dy, LIGHT if bright else MID, alpha)
            elif (dx == size) != (dy == size) and min(dx, dy) > 0 or size == 1 and dx + dy == 1:
                dot(image, x + dx, y + dy, RIM, alpha * 0.75)


def trail(seed, upright):
    """The bubbles over one tile: they hang, then rise a little and go out one after another."""
    rng = random.Random(seed)
    parts = []
    for _ in range(20):
        along = rng.uniform(0, SIZE - 1)
        across = SIZE / 2 + rng.gauss(0, 3)
        x, y = (across, along) if upright else (along, across)
        parts.append((x, y, rng.choice((1, 2, 2, 3, 4)), rng.uniform(190, 250), rng.uniform(0.55, 1.05)))
    frames = []
    for n in range(TRAIL_FRAMES):
        image = blank()
        age = n / TRAIL_FRAMES
        for x, y, size, alpha, life in parts:
            if age < life:
                bubble(image, x, y - 5 * age * age, size, alpha * min(1, (life - age) * 2.2))
        frames.append(image)
    return frames


def slug(way):
    """The slug from the side, its rounded nose towards way."""
    image = blank()
    for i in range(15):
        for j in range(-3, 4):
            half = 3 if i < 11 else 14 - i  # the tail end is square, the nose is rounded
            if abs(j) > half:
                continue
            edge = abs(j) == half or i in (0, 14)
            colour = STEEL[0] if edge else STEEL[1] if j < 1 else STEEL[2]
            px, py = {'N': (j, 7 - i), 'S': (j, i - 7), 'E': (i - 7, j), 'W': (7 - i, j)}[way]
            dot(image, 16 + px, 16 + py, colour, 255)
    return image


def cloud(seed, count, reach, grit=0):
    """Bubbles swelling out from the middle of the tile and thinning."""
    rng = random.Random(seed)
    parts = [(rng.uniform(0, math.tau), rng.uniform(0.25, 1) ** 0.7, rng.choice((2, 2, 3, 4)), rng.random(), n < grit)
             for n in range(count)]
    frames = []
    for n in range(FRAMES):
        image = blank()
        age = (n + 1) / FRAMES
        out = reach * (1 - (1 - age) ** 2)
        for angle, share, size, life, dirt in parts:
            if age > 0.5 + life * 0.6:
                continue
            x = 16 + math.cos(angle) * out * share
            y = 16 + math.sin(angle) * out * share * 0.85 - (0 if dirt else 3 * age)
            alpha = (170 + 75 * min(1, age * 3)) * (1 - max(0, age - 0.35) / 0.8)
            if dirt:
                dot(image, x, y, GRIT, alpha)
                dot(image, x + 1, y, GRIT, alpha * 0.7)
            else:
                bubble(image, x, y, size, alpha)
        frames.append(image)
    return frames


def states():
    out = []
    for n in range(1, 4):
        upright, level = trail(10 + n, True), trail(20 + n, False)
        out.append((f'trail{n}', 4, [f for four in zip(upright, upright, level, level) for f in four], TRAIL_DELAY))
    out.append(('slug', 4, [slug(way) for way in 'SNEW'], 0))
    out.append(('puff', 1, cloud(5, 34, 12), DELAY))
    out.append(('strike', 1, cloud(6, 42, 14, grit=12), DELAY))
    return out


def sheet(drawn):
    pictures = [frame for _, _, frames, _ in drawn for frame in frames]
    columns = 8
    image = Image.new('RGBA', (SIZE * columns, SIZE * math.ceil(len(pictures) / columns)), (0, 0, 0, 0))
    for i, picture in enumerate(pictures):
        image.paste(picture, (i % columns * SIZE, i // columns * SIZE))
    text = f'# BEGIN DMI\nversion = 4.0\n\twidth = {SIZE}\n\theight = {SIZE}\n'
    for name, dirs, frames, delay in drawn:
        count = len(frames) // dirs
        text += f'state = "{name}"\n\tdirs = {dirs}\n\tframes = {count}\n'
        if count > 1:
            text += f'\tdelay = {",".join([str(delay)] * count)}\n\tloop = 1\n'
    return image, text + '# END DMI\n'


def preview(path, drawn):
    rows = [frames[n::dirs] for _, dirs, frames, _ in drawn for n in range(0, dirs, 2)]
    out = Image.new('RGBA', ((SIZE + 2) * TRAIL_FRAMES, (SIZE + 2) * len(rows)), (28, 52, 74, 255))
    for y, frames in enumerate(rows):
        for x, frame in enumerate(frames):
            out.alpha_composite(frame, (x * (SIZE + 2), y * (SIZE + 2)))
    out.resize((out.width * 4, out.height * 4), Image.NEAREST).save(path)


if __name__ == '__main__':
    drawn = states()
    image, text = sheet(drawn)
    if '--check' in sys.argv:
        with Image.open(ICON) as old:
            if old.info.get('Description') != text or old.convert('RGBA').tobytes() != image.tobytes():
                sys.exit(f'{ICON.relative_to(ROOT)} differs; rerun {Path(__file__).name}')
        print('ok', ICON.relative_to(ROOT))
    else:
        meta = PngImagePlugin.PngInfo()
        meta.add_text('Description', text, zip=True)
        image.save(ICON, format='PNG', pnginfo=meta)
        print('wrote', ICON.relative_to(ROOT))
    if '--preview' in sys.argv:
        preview(sys.argv[sys.argv.index('--preview') + 1], drawn)
