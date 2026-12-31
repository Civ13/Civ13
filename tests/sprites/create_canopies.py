#!/usr/bin/env python3
"""Deterministic 32x32 pixel-art sprite generator for Civ13 canopies, stakes, poles and guy ropes.

Generates icons/obj/canopies.dmi using Pillow only (no external or AI-generated assets).
Run:
  python3 tests/sprites/create_canopies.py
  python3 tests/sprites/create_canopies.py --check
"""
import argparse
import sys
from pathlib import Path

from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / 'tools'))
from dmi import Dmi, NORTH, SOUTH, EAST, WEST  # noqa: E402

SHEET = ROOT / 'icons/obj/canopies.dmi'

WOOD = ((168, 120, 72, 255), (126, 86, 48, 255), (84, 54, 28, 255), (44, 28, 14, 255))
IRON = ((190, 198, 208, 255), (138, 146, 158, 255), (88, 96, 108, 255), (44, 48, 56, 255))
BRASS = ((226, 192, 108, 255), (176, 142, 66, 255), (112, 86, 36, 255))
ROPE = ((208, 178, 120, 255), (166, 134, 82, 255), (112, 86, 48, 255), (62, 46, 24, 255))

FABRICS = {
    'ship_canvas': {
        'base': (232, 220, 192, 196),
        'light': (246, 238, 216, 204),
        'shade': (198, 182, 148, 196),
        'trim': (154, 126, 82, 235),
        'eyelet': BRASS[0],
        'pattern': 'seams_ns',
    },
    'ship_tarred': {
        'base': (64, 58, 52, 206),
        'light': (86, 78, 70, 210),
        'shade': (44, 38, 34, 208),
        'trim': (118, 94, 58, 240),
        'eyelet': BRASS[1],
        'pattern': 'seams_ns',
    },
    'ship_nylon': {
        'base': (46, 112, 168, 192),
        'light': (74, 142, 198, 198),
        'shade': (30, 82, 130, 196),
        'trim': (184, 194, 206, 236),
        'eyelet': IRON[0],
        'pattern': 'ripstop',
    },
    'thatch': {
        'base': (198, 166, 90, 202),
        'light': (224, 194, 116, 208),
        'shade': (154, 122, 58, 204),
        'trim': (116, 86, 40, 236),
        'eyelet': ROPE[1],
        'pattern': 'thatch',
    },
    'palm': {
        'base': (96, 142, 56, 200),
        'light': (128, 174, 76, 206),
        'shade': (66, 104, 38, 204),
        'trim': (118, 90, 48, 235),
        'eyelet': ROPE[1],
        'pattern': 'fronds',
    },
    'hide': {
        'base': (154, 104, 62, 202),
        'light': (180, 128, 80, 206),
        'shade': (118, 76, 42, 204),
        'trim': (78, 48, 26, 238),
        'eyelet': ROPE[0],
        'pattern': 'hide',
    },
    'cloth': {
        'base': (210, 186, 148, 194),
        'light': (192, 92, 66, 202),
        'shade': (176, 150, 114, 196),
        'trim': (126, 84, 52, 235),
        'eyelet': ROPE[0],
        'pattern': 'stripes',
    },
    'tarp_cloth': {
        'base': (214, 202, 174, 192),
        'light': (232, 222, 198, 198),
        'shade': (178, 164, 134, 196),
        'trim': (142, 112, 70, 235),
        'eyelet': ROPE[0],
        'pattern': 'ridge',
    },
    'tarp_tarred': {
        'base': (72, 64, 54, 204),
        'light': (94, 84, 72, 208),
        'shade': (48, 42, 36, 206),
        'trim': (136, 106, 66, 238),
        'eyelet': ROPE[0],
        'pattern': 'ridge',
    },
    'tarp_hide': {
        'base': (148, 98, 58, 200),
        'light': (174, 122, 76, 204),
        'shade': (112, 72, 40, 204),
        'trim': (84, 52, 28, 238),
        'eyelet': ROPE[0],
        'pattern': 'hide',
    },
    'tarp_nylon': {
        'base': (54, 126, 104, 190),
        'light': (78, 156, 132, 196),
        'shade': (36, 94, 78, 194),
        'trim': (178, 188, 196, 235),
        'eyelet': IRON[0],
        'pattern': 'ripstop',
    },
}


def draw_cover(style, mask):
    spec = FABRICS[style]
    im = Image.new('RGBA', (32, 32), (0, 0, 0, 0))
    px = im.load()

    x0 = 0 if (mask & WEST) else 1
    x1 = 31 if (mask & EAST) else 30
    y0 = 0 if (mask & NORTH) else 1
    y1 = 31 if (mask & SOUTH) else 30

    base = spec['base']
    light = spec['light']
    shade = spec['shade']
    trim = spec['trim']
    eyelet = spec['eyelet']
    pat = spec['pattern']

    for y in range(y0, y1 + 1):
        for x in range(x0, x1 + 1):
            c = base
            if pat == 'seams_ns':
                if x % 8 == 0:
                    c = shade
                elif x % 8 == 1:
                    c = light
            elif pat == 'ripstop':
                if (x % 6 == 0) or (y % 6 == 0):
                    c = light if ((x + y) % 12 == 0) else shade
            elif pat == 'thatch':
                if (y % 4 == 0):
                    c = shade
                elif ((x + (y // 4) * 3) % 5 == 0):
                    c = light
            elif pat == 'fronds':
                if ((x + y) % 6 == 0) or ((x - y) % 6 == 0 and y % 2 == 0):
                    c = light
                elif (y % 5 == 4):
                    c = shade
            elif pat == 'hide':
                if (x in (10, 21) and y % 3 != 1) or (y == 15 and x % 3 != 1):
                    c = shade
                elif ((x * 7 + y * 3) % 19 == 0):
                    c = light
            elif pat == 'stripes':
                band = (x // 4) % 2
                c = light if band == 1 else base
                if x % 4 == 3:
                    c = shade
            elif pat == 'ridge':
                if y in (15, 16):
                    c = light
                elif y in (14, 17) or x % 10 == 0:
                    c = shade
            px[x, y] = c

    if not (mask & NORTH):
        for x in range(x0, x1 + 1):
            px[x, y0] = trim
            if y0 + 1 <= y1:
                px[x, y0 + 1] = light if pat != 'stripes' else px[x, y0 + 1]
            if x in (x0 + 2, 15, x1 - 2) and x0 <= x <= x1:
                px[x, y0] = eyelet
    if not (mask & SOUTH):
        for x in range(x0, x1 + 1):
            px[x, y1] = trim
            if y1 - 1 >= y0:
                px[x, y1 - 1] = shade
            if x in (x0 + 2, 15, x1 - 2) and x0 <= x <= x1:
                px[x, y1] = eyelet
    if not (mask & WEST):
        for y in range(y0, y1 + 1):
            px[x0, y] = trim
            if y in (y0 + 2, 15, y1 - 2) and y0 <= y <= y1:
                px[x0, y] = eyelet
    if not (mask & EAST):
        for y in range(y0, y1 + 1):
            px[x1, y] = trim
            if y in (y0 + 2, 15, y1 - 2) and y0 <= y <= y1:
                px[x1, y] = eyelet

    return im


def draw_frame(palette, mask, brass_cap=False):
    im = Image.new('RGBA', (32, 32), (0, 0, 0, 0))
    px = im.load()
    lit, mid, dark, out = palette
    corners = []
    if not (mask & NORTH) and not (mask & WEST):
        corners.append((1, 1))
    if not (mask & NORTH) and not (mask & EAST):
        corners.append((28, 1))
    if not (mask & SOUTH) and not (mask & WEST):
        corners.append((1, 28))
    if not (mask & SOUTH) and not (mask & EAST):
        corners.append((28, 28))

    for cx, cy in corners:
        for dy in range(3):
            for dx in range(3):
                if dx == 0 and dy == 0:
                    c = BRASS[0] if brass_cap else lit
                elif dx == 2 or dy == 2:
                    c = out if (dx == 2 and dy == 2) else dark
                else:
                    c = mid
                px[cx + dx, cy + dy] = c
    return im


def draw_tilt_poles():
    im = Image.new('RGBA', (32, 32), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    for x in (2, 27):
        d.rectangle((x, 12, x + 2, 31), fill=WOOD[1])
        d.line((x, 12, x, 31), fill=WOOD[0])
        d.line((x + 2, 12, x + 2, 31), fill=WOOD[2])
    return im


def draw_stake_item():
    im = Image.new('RGBA', (32, 32), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    for i in range(14):
        x = 10 + i
        y = 23 - i
        im.putpixel((x, y), WOOD[0])
        im.putpixel((x + 1, y), WOOD[1])
        im.putpixel((x + 2, y), WOOD[2])
        im.putpixel((x + 2, y + 1), WOOD[3])
    im.putpixel((9, 24), WOOD[2])
    im.putpixel((10, 24), WOOD[3])
    d.rectangle((22, 8, 25, 11), fill=WOOD[1], outline=WOOD[3])
    im.putpixel((21, 11), WOOD[3])
    return im


def draw_stake_driven(tied=False):
    im = Image.new('RGBA', (32, 32), (0, 0, 0, 0))
    px = im.load()
    for x in range(13, 19):
        px[x, 22] = WOOD[3]
    for y in range(15, 22):
        px[14, y] = WOOD[3]
        px[15, y] = WOOD[0]
        px[16, y] = WOOD[1]
        px[17, y] = WOOD[2]
    px[15, 14] = WOOD[0]
    px[16, 14] = WOOD[2]
    px[17, 16] = WOOD[3]
    if tied:
        for x in range(14, 18):
            px[x, 17] = ROPE[0]
            px[x, 18] = ROPE[2]
        px[13, 18] = ROPE[1]
        px[18, 17] = ROPE[1]
    return im


def draw_pole_item():
    im = Image.new('RGBA', (32, 32), (0, 0, 0, 0))
    for i in range(22):
        x = 6 + i
        y = 26 - i
        im.putpixel((x, y), WOOD[0])
        im.putpixel((x + 1, y), WOOD[1])
        if x + 2 < 32 and y + 1 < 32:
            im.putpixel((x + 2, y), WOOD[2])
            im.putpixel((x + 1, y + 1), WOOD[3])
    im.putpixel((28, 4), IRON[0])
    im.putpixel((29, 3), IRON[1])
    return im


def draw_pole_driven(tied=False):
    im = Image.new('RGBA', (32, 32), (0, 0, 0, 0))
    px = im.load()
    for x in range(13, 19):
        px[x, 26] = WOOD[3]
    for y in range(6, 26):
        px[14, y] = WOOD[3]
        px[15, y] = WOOD[0]
        px[16, y] = WOOD[1]
        px[17, y] = WOOD[3]
    px[15, 5] = IRON[0]
    px[16, 5] = IRON[2]
    if tied:
        for y in (8, 9):
            px[14, y] = ROPE[2]
            px[15, y] = ROPE[0]
            px[16, y] = ROPE[1]
            px[17, y] = ROPE[2]
    return im


def _rope_line(im, x0, y0, x1, y1):
    d = ImageDraw.Draw(im)
    d.line((x0, min(31, y0 + 1), x1, min(31, y1 + 1)), fill=ROPE[3])
    d.line((x0, y0, x1, y1), fill=ROPE[0])
    steps = max(abs(x1 - x0), abs(y1 - y0), 1)
    for i in range(0, steps + 1, 3):
        x = round(x0 + (x1 - x0) * i / steps)
        y = round(y0 + (y1 - y0) * i / steps)
        if 0 <= x < 32 and 0 <= y < 32:
            im.putpixel((x, y), ROPE[1])


def draw_guy_rope(kind):
    im = Image.new('RGBA', (32, 32), (0, 0, 0, 0))
    if kind == 'ns':
        _rope_line(im, 15, 0, 15, 31)
    elif kind == 'ew':
        _rope_line(im, 0, 16, 31, 16)
    elif kind == 'nesw':
        _rope_line(im, 0, 31, 31, 0)
    elif kind == 'nwse':
        _rope_line(im, 0, 0, 31, 31)
    elif kind == 'end_n':
        _rope_line(im, 15, 17, 15, 0)
    elif kind == 'end_s':
        _rope_line(im, 15, 17, 15, 31)
    elif kind == 'end_e':
        _rope_line(im, 15, 17, 31, 17)
    elif kind == 'end_w':
        _rope_line(im, 15, 17, 0, 17)
    elif kind == 'end_ne':
        _rope_line(im, 15, 17, 31, 0)
    elif kind == 'end_nw':
        _rope_line(im, 15, 17, 0, 0)
    elif kind == 'end_se':
        _rope_line(im, 15, 17, 31, 31)
    elif kind == 'end_sw':
        _rope_line(im, 15, 17, 0, 31)
    return im


def draw_kit(style, with_poles=True):
    spec = FABRICS[style]
    im = Image.new('RGBA', (32, 32), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    c_main = spec['base'][:3] + (255,)
    c_lit = spec['light'][:3] + (255,)
    c_shd = spec['shade'][:3] + (255,)
    c_trm = spec['trim'][:3] + (255,)

    if with_poles:
        d.rectangle((4, 15, 27, 18), fill=WOOD[1], outline=WOOD[3])
        d.line((5, 16, 26, 16), fill=WOOD[0])

    d.rectangle((7, 11, 24, 22), fill=c_main, outline=c_trm)
    d.line((8, 12, 23, 12), fill=c_lit)
    d.line((8, 13, 23, 13), fill=c_lit)
    d.line((8, 20, 23, 20), fill=c_shd)
    d.line((8, 21, 23, 21), fill=c_shd)

    for bx in (11, 20):
        d.line((bx, 11, bx, 22), fill=ROPE[0])
        d.line((bx + 1, 11, bx + 1, 22), fill=ROPE[2])
    return im


def build_dmi():
    dmi = Dmi(32, 32)
    for style in FABRICS:
        for mask in range(16):
            dmi.state(f'{style}_{mask}').frame(draw_cover(style, mask))
    for mask in range(16):
        dmi.state(f'frame_wood_{mask}').frame(draw_frame(WOOD, mask, brass_cap=False))
        dmi.state(f'frame_ship_{mask}').frame(draw_frame(WOOD, mask, brass_cap=True))
        dmi.state(f'frame_metal_{mask}').frame(draw_frame(IRON, mask, brass_cap=False))

    dmi.state('canopy_poles_tilt').frame(draw_tilt_poles())

    dmi.state('canopy_stake').frame(draw_stake_item())
    dmi.state('stake_driven').frame(draw_stake_driven(False))
    dmi.state('stake_tied').frame(draw_stake_driven(True))

    dmi.state('canopy_pole').frame(draw_pole_item())
    dmi.state('pole_driven').frame(draw_pole_driven(False))
    dmi.state('pole_tied').frame(draw_pole_driven(True))

    for kind in ('ns', 'ew', 'nesw', 'nwse', 'end_n', 'end_s', 'end_e', 'end_w', 'end_ne', 'end_nw', 'end_se', 'end_sw'):
        dmi.state(f'guy_rope_{kind}').frame(draw_guy_rope(kind))

    dmi.state('kit_ship_canvas').frame(draw_kit('ship_canvas', True))
    dmi.state('kit_ship_tarred').frame(draw_kit('ship_tarred', True))
    dmi.state('kit_ship_nylon').frame(draw_kit('ship_nylon', True))
    dmi.state('kit_thatch').frame(draw_kit('thatch', True))
    dmi.state('kit_palm').frame(draw_kit('palm', True))
    dmi.state('kit_hide').frame(draw_kit('hide', True))
    dmi.state('kit_cloth').frame(draw_kit('cloth', True))

    dmi.state('sheet_cloth').frame(draw_kit('tarp_cloth', False))
    dmi.state('sheet_tarred').frame(draw_kit('tarp_tarred', False))
    dmi.state('sheet_hide').frame(draw_kit('tarp_hide', False))
    dmi.state('sheet_nylon').frame(draw_kit('tarp_nylon', False))
    return dmi


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--check', action='store_true')
    args = parser.parse_args()

    built = build_dmi()
    if args.check:
        if not SHEET.exists():
            print('missing')
            return 1
        existing = Dmi.from_file(SHEET)
        if [s.name for s in existing.states] != [s.name for s in built.states]:
            print('state-mismatch')
            return 1
        for s_old, s_new in zip(existing.states, built.states):
            if s_old.get_frame().convert('RGBA').tobytes() != s_new.get_frame().convert('RGBA').tobytes():
                print(f'stale:{s_new.name}')
                return 1
        print('current')
        return 0

    built.to_file(SHEET)
    print(f'wrote {SHEET} ({len(built.states)} states)')
    return 0


if __name__ == '__main__':
    sys.exit(main())
