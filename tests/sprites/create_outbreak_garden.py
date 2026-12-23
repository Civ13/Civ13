#!/usr/bin/env python3
"""Planter boxes, alarms, mannequins, and the weeds and slugs in a garden.

  python3 tests/sprites/create_outbreak_garden.py [--check]
"""
import argparse
import random
import sys
from pathlib import Path

from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / 'tools'))
from dmi import Dmi  # noqa: E402

LINE = '#2a1c10'


def blank():
    im = Image.new('RGBA', (32, 32))
    return im, ImageDraw.Draw(im)


def box(fill):
    """A plank box seen from above and in front; fill is 0 empty, 1 half, 2 full of earth."""
    im, d = blank()
    d.rectangle((1, 6, 30, 30), fill='#7a5432', outline=LINE)
    d.line((2, 7, 29, 7), fill='#a0754a')
    d.rectangle((4, 9, 27, 21), fill='#3d2817', outline=LINE)
    if fill:
        top = 14 if fill == 1 else 10
        d.rectangle((5, top, 26, 20), fill='#54381f')
        rng = random.Random(5)
        for _ in range(26 if fill == 2 else 14):
            x, y = rng.randint(5, 26), rng.randint(top, 20)
            d.point((x, y), fill=rng.choice(('#6b4a2a', '#412a16', '#7b5833')))
    d.line((2, 25, 29, 25), fill=LINE)
    d.line((2, 26, 29, 26), fill='#8f683f')
    for x in (3, 27):
        d.rectangle((x, 22, x + 1, 30), fill='#5d3e24')
        d.point((x, 24), fill='#c0c0b8')
        d.point((x, 28), fill='#c0c0b8')
    return im


def timer():
    im, d = blank()
    d.ellipse((9, 11, 22, 25), fill='#e8e4d8', outline='#2b2b2b')
    d.ellipse((11, 13, 20, 23), fill='#ffffff', outline='#8a8a86')
    d.line((15, 18, 18, 15), fill='#c02020')
    d.line((16, 18, 19, 15), fill='#c02020')
    for x, y in ((15, 14), (19, 18), (15, 22), (12, 18)):
        d.point((x, y), fill='#303030')
    d.rectangle((14, 8, 17, 10), fill='#b0b0ac', outline='#2b2b2b')
    d.line((10, 26, 12, 25), fill='#2b2b2b')
    d.line((19, 25, 21, 26), fill='#2b2b2b')
    return im


def board(horn=True, sensor=False):
    im, d = blank()
    d.rectangle((6, 13, 26, 26), fill='#7a5432', outline=LINE)
    d.line((7, 14, 25, 14), fill='#a0754a')
    d.rectangle((8, 18, 13, 24), fill='#3a3a3e', outline='#17171a')
    d.rectangle((9, 17, 10, 17), fill='#c8a030')
    d.rectangle((12, 17, 12, 17), fill='#c0c0c0')
    if horn:
        d.polygon(((19, 17), (25, 12), (25, 24), (19, 20)), fill='#d8d8d0', outline='#2b2b2b')
        d.line((24, 14, 24, 22), fill='#9a9a94')
    if sensor:
        d.rectangle((13, 6, 19, 14), fill='#e8e8e2', outline='#2b2b2b')
        d.rectangle((15, 9, 17, 12), fill='#8a2020')
        d.point((15, 9), fill='#e07070')
    else:
        d.ellipse((12, 8, 19, 15), fill='#ffffff', outline='#2b2b2b')
        d.line((15, 12, 17, 10), fill='#202020')
    d.line((13, 20, 19, 19), fill='#c02020')
    d.line((13, 22, 19, 20), fill='#202020')
    return im


def exhaust():
    im, d = blank()
    d.line((3, 23, 11, 19), fill='#2b2b2e', width=4)
    d.line((4, 22, 11, 18), fill='#8b8b90', width=2)
    d.rounded_rectangle((10, 11, 23, 20), 4, fill='#77777c', outline='#2b2b2e')
    d.line((12, 13, 21, 13), fill='#b4b4b8')
    d.line((12, 18, 21, 18), fill='#5c4a3c')
    d.line((23, 14, 29, 11), fill='#2b2b2e', width=4)
    d.line((23, 13, 28, 11), fill='#8b8b90', width=2)
    d.point((29, 11), fill='#101010')
    for x, y in ((13, 16), (17, 15), (20, 17), (7, 21)):
        d.point((x, y), fill='#7c4a28')
    return im


def mannequin():
    """The bare figure of a person as pale plaster on a round foot, for each way it can face."""
    source = next(s for s in Dmi.from_file(ROOT / 'icons/mob/human.dmi').states if s.name == 'human_m_s')
    faces = []
    for way in range(4):
        man = source.frames[way].convert('RGBA')
        im, d = blank()
        d.ellipse((8, 28, 23, 31), fill='#6d6d70', outline='#2c2c30')
        grey = man.convert('L')
        for x in range(32):
            for y in range(32):
                if man.getpixel((x, y))[3] < 128:
                    continue
                shade = grey.getpixel((x, y))
                face = y < 12 and shade < 120 and all(
                    0 <= x + a < 32 and man.getpixel((x + a, y + b))[3] for a, b in ((1, 0), (-1, 0), (0, 1), (0, -1)))
                shade = 200 if face else shade
                pale = 60 + shade * 0.86
                im.putpixel((x, y), (min(255, int(pale)), min(255, int(pale * 0.97)), min(255, int(pale * 0.9)), 255))
        faces.append(im)
    return faces


def light(colour, glow):
    im, d = blank()
    d.rectangle((15, 15, 17, 17), fill=glow)
    d.point((16, 16), fill=colour)
    return im


def weeds(count):
    im, d = blank()
    rng = random.Random(11)
    spots = [(rng.randint(3, 27), rng.randint(23, 30)) for _ in range(12)]
    for i, (x, y) in enumerate(spots[:count * 4]):
        high = 3 + i % 4
        dark, lit = ('#4c6b1f', '#7f9c35') if i % 2 else ('#5d7a2a', '#98ad48')
        d.line((x, y, x, y - high), fill=dark)
        d.line((x, y, x - 2, y - high + 1), fill=lit)
        d.line((x, y, x + 2, y - high + 2), fill=dark)
        if i % 4 == 0:
            d.point((x, y - high - 1), fill='#e4cc3c')
    return im


def slugs(count):
    im, d = blank()
    for x, y, way in ((8, 25, 1), (20, 21, -1), (15, 28, 1))[:count]:
        d.line((x, y + 1, x + 6, y + 1), fill='#4a2f1c')
        d.line((x + 1, y, x + 5, y), fill='#8b5e3a')
        d.line((x + 2, y - 1, x + 4, y - 1), fill='#a87a50')
        head = x + 6 if way > 0 else x
        d.point((head, y), fill='#8b5e3a')
        d.point((head, y - 1), fill='#2c1a0e')
    return im


def sheets():
    return {
        'icons/obj/planter_box.dmi': {'box': box(0), 'box_half': box(1), 'box_full': box(2)},
        'icons/obj/alarm_devices.dmi': {
            'timer': timer(), 'loud': board(), 'motion': board(sensor=True),
            'exhaust': exhaust(), 'light_red': light('#ff4030', '#a01810'), 'light_green': light('#70ff70', '#1f8a2c')},
        'icons/obj/mannequin.dmi': {'mannequin': mannequin()},
        'icons/farming/garden_pests.dmi': {
            **{f'weeds{n}': weeds(n) for n in (1, 2, 3)}, **{f'slugs{n}': slugs(n) for n in (1, 2, 3)}},
    }


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--check', action='store_true')
    args = parser.parse_args()
    stale = []
    for name, states in sheets().items():
        path = ROOT / name
        if args.check:
            held = {s.name: [im.convert('RGBA').tobytes() for im in s.frames] for s in Dmi.from_file(path).states} if path.exists() else {}
            if held != {state: [im.tobytes() for im in (ims if isinstance(ims, list) else [ims])] for state, ims in states.items()}:
                stale.append(name)
            continue
        sheet = Dmi(32, 32)
        for state, im in states.items():
            faces = im if isinstance(im, list) else [im]
            drawn = sheet.state(state, dirs=len(faces))
            for face in faces:
                drawn.frame(face)
        sheet.to_file(path)
    if args.check:
        print('stale: ' + ', '.join(stale) if stale else 'current')
    return 1 if stale else 0


if __name__ == '__main__':
    sys.exit(main())
