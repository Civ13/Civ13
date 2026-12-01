"""Hand-placed sprites for the Victorian cast-iron gas street lamp: a dark
green fluted post on a stepped base, a ladder bar under the head and a
four-sided glass lantern, unlit and lit. Every pixel is placed by this script
from a fixed palette (Pillow only); no external or generated artwork. Lit
from the upper left, in a dark outline.

    python3 tests/sprites/create_gas_lamp.py [--check] [--preview sheet.png]

It writes icons/obj/gas_lamp.dmi, 32x64 icons that stand on their tile and
rise into the tile above (like streetlight in icons/obj/lighting_32x64.dmi):

      gas_lamp        unlit, the burner dark behind the glass
      gas_lamp_lit    a warm yellow fishtail flame, the glass glowing and a
                      faint halo round the lantern

`--check` writes nothing and fails when the committed sheet differs from what
this script draws. `--preview <png>` writes an enlarged review sheet.
Released under Civ13 AGPL-3.0.
"""
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from create_clay_lime_fire import Frame, OUT, IRON, FIRE  # noqa: E402
from create_greek_fire import over, preview_sheet, run  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
SHEET = ROOT / 'icons/obj/gas_lamp.dmi'
SIZE = (32, 64)

# painted cast iron, bottle green: glint, light, mid, shade, deep
GREEN = [(104, 140, 110), (68, 104, 80), (46, 76, 58), (30, 52, 42), (20, 34, 30)]
# lantern glass by day: glint, light, mid, shade
GLASS = [(206, 220, 218), (150, 172, 176), (112, 134, 144), (82, 102, 116)]
# glass with the flame behind it: bright, mid, edge
GLOW = [(255, 240, 160), (252, 212, 104), (232, 170, 66)]
CORE = (255, 252, 222)
HALO = (255, 214, 110)

LANTERN_TOP, LANTERN_FOOT = 8, 17


def lantern_half(y):
    """Half the width of the lantern at row y: it tapers toward its seat."""
    return 6 - (y - LANTERN_TOP) // 3


def turned(f, x0, x1, y0, y1):
    """A turned casting: lit down its left, a bright top edge, a dark foot."""
    for y in range(y0, y1 + 1):
        for x in range(x0, x1 + 1):
            t = (x - x0) / float(max(1, x1 - x0))
            i = 1 if t < 0.25 else 2 if t < 0.65 else 3 if t < 0.9 else 4
            if y == y0:
                i -= 1
            elif y == y1 and y1 > y0 + 1:
                i = min(4, i + 1)
            f.put(x, y, GREEN[i])


def fluted(f, x0, x1, y0, y1):
    """A fluted shaft: ridges catch the light, the flutes between stay dark."""
    n = x1 - x0
    for y in range(y0, y1 + 1):
        for x in range(x0, x1 + 1):
            ridge = (x - x0) % 2 == 0
            late = (x - x0) > n // 2
            f.put(x, y, GREEN[(2 if late else 1) if ridge else (4 if late else 3)])
        f.put(x0, y, GREEN[0] if y % 6 == 0 else GREEN[1])


def gas_lamp(lit):
    f = Frame(*SIZE)
    # base: plinth, step, and the bulb the shaft rises from
    turned(f, 9, 22, 57, 61)
    turned(f, 11, 20, 54, 56)
    turned(f, 12, 19, 50, 53)
    f.hline(10, 21, 59, GREEN[3])                   # moulding line on the plinth
    f.pts(GREEN[1], (10, 59), (11, 59))
    # shaft: stout below the collar, slender above it
    fluted(f, 13, 18, 39, 49)
    turned(f, 12, 19, 37, 38)
    fluted(f, 14, 17, 26, 36)
    # ladder bar, where the lamplighter rested his ladder
    turned(f, 13, 18, 24, 25)
    f.hline(7, 24, 22, GREEN[1])
    f.hline(7, 24, 23, GREEN[3])
    f.pts(GREEN[0], (7, 22), (8, 22), (6, 21), (6, 22))
    f.pts(GREEN[1], (7, 21), (24, 21), (25, 21), (6, 23))
    f.pts(GREEN[3], (25, 22), (24, 24), (25, 23), (7, 24), (25, 24))
    f.pts(GREEN[2], (6, 24), (24, 23))
    turned(f, 14, 17, 20, 21)
    # the lantern's seat, on a short neck
    turned(f, 13, 18, 18, 19)
    # lantern: glass between the corner bars, wider at the eave
    for y in range(LANTERN_TOP, LANTERN_FOOT + 1):
        h = lantern_half(y)
        x0, x1 = 16 - h, 15 + h
        for x in range(x0 + 1, x1):
            if lit:
                d = abs(x - 15.5) + abs(y - 13) * 0.7
                c = GLOW[0] if d < 2.6 else GLOW[1] if d < 4.4 else GLOW[2]
            else:
                streak = (x + y) % 9
                c = GLASS[0] if streak == 2 and x < 15 else GLASS[1] if x < 14 else GLASS[2] if x < 18 else GLASS[3]
                if streak == 3 and x < 16:
                    c = GLASS[1]
            f.put(x, y, c)
        f.put(x0, y, GREEN[1])
        f.put(x1, y, GREEN[3])
    f.hline(11, 20, LANTERN_TOP, GREEN[2])          # top rail
    f.hline(13, 18, LANTERN_FOOT, GREEN[3])         # bottom rail
    # burner
    f.rect(15, 15, 16, 16, IRON[1] if not lit else IRON[0])
    f.pts(IRON[2], (16, 16))
    if lit:
        # fishtail flame: broad above, pinched at the jet
        f.hline(14, 17, 11, FIRE[0])
        f.hline(13, 18, 12, CORE)
        f.hline(14, 17, 13, CORE)
        f.hline(15, 16, 14, FIRE[1])
        f.pts(FIRE[0], (13, 12), (18, 12), (15, 10), (16, 10))
    else:
        f.pts(IRON[2], (15, 14), (16, 14))          # the cold jet
    # roof: eave, hipped cap, vent and finial
    f.hline(9, 22, 7, GREEN[1])
    f.pts(GREEN[0], (9, 7), (10, 7), (11, 7))
    f.pts(GREEN[3], (21, 7), (22, 7))
    turned(f, 11, 20, 6, 6)
    turned(f, 12, 19, 5, 5)
    turned(f, 14, 17, 3, 4)
    f.rect(15, 1, 16, 2, GREEN[2])
    f.pts(GREEN[0], (15, 1))
    f.pts(GREEN[3], (16, 2))
    f.outline()
    if lit:
        # a faint halo in the clear pixels round the glass
        for y in range(2, 24):
            for x in range(3, 29):
                if (x, y) in f.px:
                    continue
                d = (((x - 15.5) / 10.5) ** 2 + ((y - 12.5) / 9.5) ** 2) ** 0.5
                if d <= 1.0:
                    f.put(x, y, HALO + (88 if d < 0.72 else 52 if d < 0.88 else 24,))
    return f


def states():
    return [('gas_lamp', 1, [[gas_lamp(False)]], 0),
            ('gas_lamp_lit', 1, [[gas_lamp(True)]], 0)]


def preview(path):
    tiles = [over(frs[0][0], size=SIZE) for _, _, frs, _ in states()]
    preview_sheet(path, [('gas_lamp, gas_lamp_lit', tiles)], size=SIZE)


if __name__ == '__main__':
    run(((SHEET, states()),), preview, 'gas lamp sheet', SIZE)
