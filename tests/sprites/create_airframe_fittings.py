#!/usr/bin/env python3
"""What stands inside a plane, slim enough for its fuselage and cowlings:
icons/obj/vehicles/airframe_fittings.dmi.

A car seat, a car engine and a cargo boot fill a whole tile, wider than the
planes of create_aircraft_skins.py are there. aircraft_skin.dm draws these
instead while the part stands on an airframe section:

    seat                          a cabin seat, tinted with its leather
    bay                           a cargo bay
    aero_static, _on, _broken     a piston engine in its cowling
    turbo_static, _on, _broken    a jet engine
    tank                          the fuel tank behind the engine
    full_fueltank, empty_fueltank, lid_fueltank    its gauge and cap

Four facings each. Drawn by this file (Pillow and numpy, no outside art).

    python3 tests/sprites/create_airframe_fittings.py             write the sheet
    python3 tests/sprites/create_airframe_fittings.py --check     exit 1 if it is stale
"""
import sys
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
from create_aircraft_skins import DIRS, E, N, S, T, W, save, turned  # noqa: E402

SHEET = Path(__file__).resolve().parents[2] / 'icons' / 'obj' / 'vehicles' / 'airframe_fittings.dmi'

HIDE = {'l': (226, 188, 128), 'm': (216, 168, 94), 'd': (190, 138, 62), 'k': (128, 88, 36)}
STEEL = {'l': (150, 153, 158), 'm': (104, 107, 112), 'd': (66, 68, 73), 'k': (36, 37, 41)}


def blank():
    return np.zeros((T, T, 4), np.uint8)


def block(a, x0, y0, x1, y1, tone, edge=True):
    """A shaded block with its corners cut: lit above and to the left, dark below."""
    a[y0:y1, x0:x1] = (*tone['m'], 255)
    a[y0:y0 + 2, x0 + 1:x1 - 1] = (*tone['l'], 255)
    a[y0 + 1:y1 - 1, x0:x0 + 2] = (*tone['l'], 255)
    a[y1 - 2:y1, x0:x1] = (*tone['d'], 255)
    a[y0 + 1:y1, x1 - 2:x1] = (*tone['d'], 255)
    if edge:
        a[y0, x0:x1] = a[y1 - 1, x0:x1] = (*tone['k'], 255)
        a[y0:y1, x0] = a[y0:y1, x1 - 1] = (*tone['k'], 255)
        for y in (y0, y1 - 1):
            for x in (x0, x1 - 1):
                a[y, x] = 0


def seat():
    front, back, side = blank(), blank(), blank()
    block(front, 12, 5, 20, 10, HIDE)           # headrest
    block(front, 9, 8, 23, 22, HIDE)            # back
    front[10:20, 15:17] = (*HIDE['d'], 255)
    block(front, 9, 19, 23, 27, HIDE)           # cushion
    # facing away the back stands in front of its sitter, so it is low
    block(back, 9, 16, 23, 29, HIDE)
    back[19:26, 12:20] = (*HIDE['d'], 255)
    back[20:25, 13:19] = (*HIDE['m'], 255)
    block(side, 10, 19, 24, 26, HIDE)           # facing east: the back is to the west
    block(side, 8, 8, 14, 25, HIDE)
    block(side, 9, 5, 13, 10, HIDE)
    return {S: [front], N: [back], E: [side], W: [side[:, ::-1]]}


def bay():
    """A slatted floor in a low metal tray."""
    a = blank()
    block(a, 9, 2, 23, 30, STEEL)
    a[4:28, 11:21] = (96, 72, 48, 255)
    a[4:28:6, 11:21] = (70, 52, 36, 255)
    a[4:28, 11] = (116, 90, 62, 255)
    return {d: [f] for d, f in turned(a).items()}


def piston(state, step=0):
    """Four pairs of cylinders on a crankcase, the propeller shaft ahead."""
    a = blank()
    a[3:8, 15:17] = (*STEEL['l'], 255)
    a[3:8, 17] = (*STEEL['k'], 255)
    block(a, 12, 7, 20, 25, STEEL)
    for i, y in enumerate((8, 12, 16, 20)):
        lift = state == 'on' and (i + step) % 2
        tone = STEEL if not lift else dict(STEEL, m=(120, 123, 128))
        block(a, 8, y, 13, y + 4, tone)
        block(a, 19, y, 24, y + 4, tone)
    a[9:24:4, 15:17] = (186, 150, 74, 255)
    if state == 'broken':
        a[11:18, 8:16][a[11:18, 8:16][..., 3] > 0] = (26, 24, 24, 255)
        a[13:16, 11:14] = (176, 88, 34, 255)
        a[8:12, 19:24] = 0
    return a


def turbo(state, step=0):
    """A compressor, a ring of cans and a turbine in one tube."""
    a = blank()
    block(a, 10, 3, 22, 10, STEEL)
    block(a, 9, 9, 23, 21, dict(STEEL, m=(126, 116, 102), l=(164, 152, 134), d=(84, 76, 66)))
    block(a, 11, 20, 21, 29, STEEL)
    for x in (12, 15, 18):
        a[10:20, x + 1] = (70, 62, 54, 255)
    a[4:9:2, 11 + step:21] = (*STEEL['d'], 255)
    a[27:29, 13:19] = (226, 140, 58, 255) if state == 'on' else (30, 30, 33, 255)
    if state == 'broken':
        a[12:19, 9:15] = (26, 24, 24, 255)
        a[14:17, 11:14] = (176, 88, 34, 255)
    return a


def tank():
    a = blank()
    block(a, 9, 25, 23, 32, dict(STEEL, m=(110, 112, 104), l=(142, 144, 136), d=(76, 78, 72)))
    a[27:30, 12] = a[27:30, 19] = (76, 78, 72, 255)
    return a


def dot(colour):
    a = blank()
    if colour:
        a[27:30, 15:17] = colour
    return a


def build():
    facing = lambda frames: {d: [turned(f)[d] for f in frames] for d in DIRS}
    out = {'seat': (seat(), None), 'bay': (bay(), None), 'tank': (facing([tank()]), None),
           'full_fueltank': (facing([dot((255, 255, 255, 255))]), None), 'empty_fueltank': (facing([dot(None)]), None),
           'lid_fueltank': (facing([dot((40, 41, 44, 255))]), None)}
    for name, draw in (('aero', piston), ('turbo', turbo)):
        out[f'{name}_static'] = (facing([draw('static')]), None)
        out[f'{name}_on'] = (facing([draw('on', 0), draw('on', 1)]), 1)
        out[f'{name}_broken'] = (facing([draw('broken')]), None)
    return out


def main():
    check = '--check' in sys.argv
    if not save(build(), SHEET, T, 8, check):
        print('stale:', SHEET.name)
        return 1
    print('the airframe fittings are up to date' if check else f'{SHEET.name} written')
    return 0


if __name__ == '__main__':
    sys.exit(main())
