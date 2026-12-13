"""Hand-placed 32x64 steel lattice transmission tower for
icons/obj/power_pylon.dmi, state `pylon` (1 direction, bottom-aligned: the
four concrete footings stand in the lower tile and the tower rises through the
tile above).

Two galvanised legs taper from the footings to a peak that carries the earth
wire; three crossarms each end in a string of porcelain disc insulators with a
conductor clamp. The near bracing is light steel and the far bracing darker,
so the lattice reads as open without an outline filling it in; only the
footings, insulators and sign are outlined. An anti-climbing guard and a
yellow danger plate sit above head height.

Palette, light (from the upper left) and the sheet writer come from
create_power_grid.py. Every pixel is placed by this script (Pillow only); no
external or generated artwork. Run it to reproduce the sheet; `--check`
verifies the committed sheet instead of writing it. The review sheet is
written by `create_power_grid.py --preview <png>`. Released under Civ13
AGPL-3.0.
"""
import sys
from pathlib import Path

from create_power_grid import (BRASS, CONC, DARK, OUT, PORC, SHADOW, STEEL, WIRE, YELLOW, Canvas, check,
                               write_dmi)

ROOT = Path(__file__).resolve().parents[2]
SHEET = ROOT / 'icons/obj/power_pylon.dmi'

NEAR = STEEL[0]                     # lit leg and near bracing
MID = STEEL[1]
FAR = (96, 104, 120, 255)           # bracing on the far faces
EDGE = (52, 56, 70, 255)            # the shaded side of a member

# (y, left leg x, right leg x) at each bracing panel, foot to waist to top
PANELS = ((60, 6, 25), (51, 8, 23), (43, 10, 21), (36, 11, 20), (30, 12, 19), (24, 13, 18),
          (17, 13, 18), (10, 14, 17), (5, 15, 16))
# crossarm (y of its top chord, half reach from the tower centre line)
ARMS = ((10, 10), (17, 14), (24, 11))


def pylon():
    f = Canvas(32, 64)
    # far bracing first: one diagonal per panel and the far horizontals
    for (y0, l0, r0), (y1, l1, r1) in zip(PANELS, PANELS[1:]):
        if y0 > 30:
            f.line(l0 + 1, y0, r1 - 1, y1, FAR)
        f.hline(l1 + 1, r1 - 1, y1, FAR)
    # near bracing: the opposite diagonal
    for (y0, l0, r0), (y1, l1, r1) in zip(PANELS, PANELS[1:]):
        f.line(r0 - 1, y0, l1 + 1, y1, MID)
    # legs: a lit face and a shaded edge
    for (y0, l0, r0), (y1, l1, r1) in zip(PANELS, PANELS[1:]):
        for x, y in f.line(l0, y0, l1, y1, NEAR):
            f.put(x - 1, y, EDGE)
        for x, y in f.line(r0, y0, r1, y1, MID):
            f.put(x + 1, y, EDGE)
    # the peak and the earth wire clamp
    f.vline(15, 1, 5, NEAR)
    f.vline(16, 1, 5, EDGE)
    f.put(15, 0, WIRE)
    f.put(16, 0, WIRE)
    # crossarms: top chord level, bottom chord rising to the tip
    for y, reach in ARMS:
        for side in (-1, 1):
            root = 15 if side < 0 else 16
            tip = root + side * reach
            f.line(root, y, tip, y, NEAR if side < 0 else MID)
            f.line(root + side * 3, y + 2, tip - side, y + 1, EDGE)
            for k in range(3, reach - 1, 3):
                f.put(root + side * k, y + 1, FAR)
            # insulator string: discs on a pin, clamp and conductor end-on
            f.put(tip, y + 1, EDGE)
            for i in range(5):
                yy = y + 2 + i
                if i % 2 == 0:
                    f.put(tip - 1, yy, PORC[0])
                    f.put(tip, yy, PORC[1])
                    f.put(tip + 1, yy, PORC[2])
                else:
                    f.put(tip, yy, PORC[2])
            f.put(tip, y + 7, BRASS[1])
            f.put(tip, y + 8, WIRE)
    # anti-climbing guard and danger plate
    f.hline(7, 24, 47, EDGE)
    for x in range(7, 25, 3):
        f.put(x, 46, MID)
    f.rect(14, 39, 17, 41, YELLOW[0])
    f.hline(14, 17, 41, YELLOW[1])
    f.pts(DARK, (16, 39), (15, 40), (16, 40), (15, 41))
    for x in range(13, 19):
        for y in (38, 42):
            f.put(x, y, OUT)
    for y in range(39, 42):
        f.put(13, y, OUT)
        f.put(18, y, OUT)
    # concrete footings, outlined
    for x0 in (4, 23):
        f.rect(x0, 61, x0 + 4, 62, CONC[2])
        f.hline(x0, x0 + 4, 61, CONC[0])
        f.put(x0 + 4, 62, CONC[4])
        for x in range(x0 - 1, x0 + 6):
            f.put(x, 63, OUT)
        f.put(x0 - 1, 62, OUT)
        f.put(x0 + 5, 62, OUT)
        f.put(x0 - 1, 61, OUT)
        f.put(x0 + 5, 61, OUT)
    for x in range(10, 23):
        if (x, 63) not in f.px:
            f.raw(x, 63, SHADOW)
    return f


def states():
    return [('pylon', 1, None, [pylon()])]


if __name__ == '__main__':
    if '--check' in sys.argv:
        check(SHEET, states(), 32, 64)
    else:
        write_dmi(SHEET, states(), 32, 64)
