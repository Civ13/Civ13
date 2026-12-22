"""Hand-placed sprites for the Backrooms (Liminal Facility) rooms.

Writes icons/turf/backrooms_walls.dmi (four wall skins, each with the sixteen
junction states 0..15 that /turf/wall/backrooms picks from its neighbours),
icons/turf/backrooms_floors.dmi (carpet, damp carpet, office carpet, pool tile, flooded tile
and stair treads) and icons/obj/backrooms_light.dmi (ceiling light panels).

Walls are drawn as seen from above and in front: the dark top of the wall, and
where no wall stands to the south, its papered front with a skirting board.
Every pixel is placed by this script with a seeded random source (Pillow only).

    python3 tests/sprites/create_backrooms.py [--check] [--preview out.png]

Released under Civ13 AGPL-3.0.
"""
import argparse
import random
import sys
from io import BytesIO
from pathlib import Path
from PIL import Image, PngImagePlugin

ROOT = Path(__file__).resolve().parents[2]
WALLS = ROOT / 'icons/turf/backrooms_walls.dmi'
FLOORS = ROOT / 'icons/turf/backrooms_floors.dmi'
LIGHTS = ROOT / 'icons/obj/backrooms_light.dmi'
N, S, E, W = 1, 2, 4, 8
FACE = 12  # first row of the wall's front

# cap, cap rim, front, front shade, front light, skirting, skirting light
SKINS = {
    'paper': ('#4b4224', '#7d6f3c', '#cdb75c', '#b9a24a', '#dac76f', '#8d7a3a', '#a8954c'),
    'rot': ('#38321d', '#5f5530', '#a89650', '#8f7e3f', '#b5a45d', '#5f5330', '#746740'),
    'tile': ('#4d5f60', '#81999a', '#dce6e2', '#b4c5c2', '#eef5f2', '#5fa3a3', '#86c2c0'),
    'block': ('#34332f', '#5a5851', '#8d897d', '#737065', '#9d998c', '#5c5a52', '#6b6960'),
}


def rgb(h, k=0):
    return tuple(max(0, min(255, int(h[i:i + 2], 16) + k)) for i in (1, 3, 5)) + (255,)


def front(kind, x, y, colours, rng):
    """Colour of one pixel of a wall's front, y counted from its top (0..19)."""
    _, _, base, shade, light, skirt, skirt_light = colours
    if y == 0:
        return rgb(base, -46)
    if y == 1:
        return rgb(base, -22)
    if y >= 17:
        return rgb(skirt_light if y == 17 else skirt, -14 if y == 19 else 0)
    if kind in ('paper', 'rot'):
        # a stripe every eight pixels, and between stripes a small arrow repeated down the wall
        column = x % 8
        if column == 0:
            return rgb(shade)
        if column == 1:
            return rgb(light)
        peak = abs(column - 4.5)
        if (y + int(peak + 0.5)) % 5 == 0 and peak < 2:
            return rgb(shade, 5)
        return rgb(base, rng.choice((-3, 0, 0, 2)))
    if kind == 'tile':
        if y == 6 or y == 11 or y == 16 or x % 8 == 7:
            return rgb(shade)
        return rgb(light if y in (2, 7, 12) or x % 8 == 0 else base, rng.choice((-2, 0, 1)))
    course = (y - 2) // 5
    joint = (x + (8 if course % 2 else 0)) % 16
    if (y - 2) % 5 == 4 or joint == 15:
        return rgb(shade)
    return rgb(light if (y - 2) % 5 == 0 else base, rng.choice((-6, -2, 0, 0, 3)))


def wall(kind, junction):
    colours = SKINS[kind]
    rng = random.Random(f'{kind}-front')  # the same front on every state, so runs repeat cleanly
    faces = [[front(kind, x, y, colours, rng) for x in range(32)] for y in range(20)]
    im = Image.new('RGBA', (32, 32), rgb(colours[0]))
    px = im.load()
    bottom = 32 if junction & S else FACE
    for y in range(bottom):
        for x in range(32):
            rim = (not junction & N and y < 2) or (not junction & W and x < 2) or (not junction & E and x > 29) \
                or (not junction & S and y >= FACE - 2)
            px[x, y] = rgb(colours[1]) if rim else rgb(colours[0], 3 if (x * 7 + y * 13) % 11 == 0 else 0)
    if not junction & S:
        for y in range(20):
            for x in range(32):
                c = faces[y][x]
                if (not junction & W and x == 0) or (not junction & E and x == 31):
                    c = tuple(max(0, v - 34) for v in c[:3]) + (255,)
                px[x, FACE + y] = c
        if kind == 'rot':
            stain(px, random.Random(f'rot-{junction}'))
    return im


def stain(px, rng):
    """Water runs down the paper from the top of the wall."""
    for _ in range(3):
        x, length = rng.randrange(2, 29), rng.randrange(6, 16)
        for y in range(length):
            for i in range(-1, 2):
                r, g, b, a = px[x + i, FACE + 2 + y] if FACE + 2 + y < 32 else (0, 0, 0, 0)
                if a:
                    k = 24 if i == 0 else 13
                    px[x + i, FACE + 2 + y] = (max(0, r - k), max(0, g - k), max(0, b - k // 2), 255)


def carpet(seed, base='#ab9a58', damp=0):
    rng = random.Random(f'carpet-{seed}')
    im = Image.new('RGBA', (32, 32))
    px = im.load()
    blobs = [(rng.uniform(9, 22), rng.uniform(9, 22), rng.uniform(5, 9)) for _ in range(damp)]
    for y in range(32):
        for x in range(32):
            k = rng.choice((-7, -4, -2, 0, 0, 0, 2, 4)) + (-3 if (x + y * 2) % 4 == 0 else 0)
            wet = max((1 - ((x - cx) ** 2 + (y - cy) ** 2) ** 0.5 / (r + rng.uniform(-1, 1)) for cx, cy, r in blobs), default=0)
            if wet > 0:
                k -= 16 + int(18 * min(1, wet * 1.5))
            px[x, y] = rgb(base, k)
    return im


def pool(water=False):
    rng = random.Random('pool')
    im = Image.new('RGBA', (32, 32))
    px = im.load()
    for y in range(32):
        for x in range(32):
            grout = x % 8 == 7 or y % 8 == 7
            c = rgb('#b3c4c1' if grout else '#dfe8e4', rng.choice((-2, 0, 0, 2)))
            if not grout and (x % 8 == 0 or y % 8 == 0):
                c = rgb('#edf4f1')
            if water:
                wave = ((x + 2 * ((y // 3) % 4)) % 16 < 5) and y % 6 == 2
                c = tuple(int(v * 0.42 + t * 0.58) for v, t in zip(c[:3], (66, 160, 172))) + (255,)
                if wave:
                    c = tuple(min(255, v + 34) for v in c[:3]) + (255,)
            px[x, y] = c
    return im


def treads(level):
    """Four treads going down to the south, darker with every tile of the flight."""
    im = Image.new('RGBA', (32, 32))
    px = im.load()
    rng = random.Random(f'treads-{level}')
    for y in range(32):
        step = y % 8
        drop = -(level * 16 + (y // 8) * 4)
        for x in range(32):
            k = {0: 26, 1: 14, 6: -26, 7: -44}.get(step, 0) + rng.choice((-3, 0, 0, 2))
            px[x, y] = rgb('#948a68', drop + k)
    return im


def panel(state):
    """A recessed ceiling panel with two tubes behind its diffuser."""
    im = Image.new('RGBA', (32, 32))
    px = im.load()
    for y in range(9, 23):
        for x in range(1, 31):
            edge = x in (1, 30) or y in (9, 22)
            tube = y in (13, 14, 17, 18) and 3 < x < 28
            if state == 'on':
                c = '#e9e3bd' if edge else '#ffffff' if tube else '#fff8d2'
            else:
                c = '#77736a' if edge else '#8f8b7e' if tube else '#a19c8c'
                if state == 'broken' and (x + 2 * y) % 13 < 2:
                    c = '#4d4a43'
            px[x, y] = rgb(c)
    return im


def write_dmi(path, states):
    cols = 8
    sheet = Image.new('RGBA', (32 * cols, 32 * ((len(states) + cols - 1) // cols)))
    text = '# BEGIN DMI\nversion = 4.0\n\twidth = 32\n\theight = 32\n'
    for i, (name, im) in enumerate(states):
        sheet.paste(im, (i % cols * 32, i // cols * 32))
        text += f'state = "{name}"\n\tdirs = 1\n\tframes = 1\n'
    info = PngImagePlugin.PngInfo()
    info.add_text('Description', text + '# END DMI\n', zip=True)
    out = BytesIO()
    sheet.save(out, 'PNG', pnginfo=info)
    path.write_bytes(out.getvalue())


def sheets():
    walls = [(f'{kind}{j}', wall(kind, j)) for kind in SKINS for j in range(16)]
    floors = [(f'carpet{i}', carpet(i)) for i in range(4)] + [(f'damp{i}', carpet(f'd{i}', damp=2 + i % 2)) for i in range(3)] \
        + [(f'office{i}', carpet(f'o{i}', base='#87867c')) for i in range(4)] \
        + [('pool', pool()), ('flooded', pool(True))] + [(f'treads{i}', treads(i)) for i in range(4)]
    return {WALLS: walls, FLOORS: floors, LIGHTS: [('panel', panel('off')), ('panel_on', panel('on')),
                                                  ('panel_broken', panel('broken')), ('panel_empty', panel('off'))]}


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('--check', action='store_true')
    p.add_argument('--preview', type=Path)
    a = p.parse_args()
    made = sheets()
    if a.preview:
        every = [im for states in made.values() for _, im in states]
        out = Image.new('RGBA', (16 * 34, ((len(every) + 15) // 16) * 34), (30, 30, 30, 255))
        for i, im in enumerate(every):
            out.alpha_composite(im, (i % 16 * 34 + 1, i // 16 * 34 + 1))
        out.resize((out.width * 3, out.height * 3), Image.NEAREST).save(a.preview)
    for path, states in made.items():
        if a.check:
            old = Image.open(path).convert('RGBA')
            for i, (name, im) in enumerate(states):
                x, y = i % 8 * 32, i // 8 * 32
                if old.crop((x, y, x + 32, y + 32)).tobytes() != im.tobytes():
                    sys.exit(f'{path.name}: {name} differs from the script')
        else:
            write_dmi(path, states)


if __name__ == '__main__':
    main()
