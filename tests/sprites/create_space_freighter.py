"""Hand-placed art for the uncrewed space freighter
(code/modules/space_traffic/space_freighter.dm): icons/obj/space_freighter.dmi,
160 x 160, four directions. She is five tiles long and three wide, drawn
heading north with her docking ring at the top: a pressurised hold, an open
truss with six cargo containers, a service module and two engine bells. The
palette is the module pod's (icons/obj/orbit_pod.dmi), so that the two look
built by the same yard. Pillow only; every pixel is placed by this script.

States:
    freighter        the craft
    freighter_lights overlay: her navigation lights, port red, starboard green
    freighter_puff   overlay: her attitude thrusters firing at her corners

    python3 tests/sprites/create_space_freighter.py [--check] [--preview PNG]

`--check` writes nothing and fails when the committed sheet differs from what
this script draws. `--preview <png>` writes a review picture at 4x.
Released under Civ13 AGPL-3.0.
"""
import sys
from pathlib import Path

from PIL import Image

sys.path.insert(0, str(Path(__file__).resolve().parent))
from trainkit import directions, noise, read_dmi, write_dmi  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
SHEET = ROOT / 'icons/obj/space_freighter.dmi'
SIZE = 160

LINE = (27, 22, 31)
NAVY = (73, 77, 95)
DEEP = (47, 47, 60)
WHITE = (236, 236, 228)
PALE = (206, 205, 193)
GREY = (169, 168, 160)
STEEL = (129, 128, 126)
CELL = ((60, 104, 176), (44, 82, 156), (30, 58, 122), (16, 26, 56))
GOLD = ((232, 186, 74), (186, 134, 40), (120, 82, 24))
GLASS = ((150, 214, 240), (36, 84, 124), (18, 34, 54))
HULL = (WHITE, WHITE, PALE, GREY, STEEL)
METAL = (PALE, GREY, STEEL, NAVY, DEEP)

# lit, face, shade
BOXES = (
    ((206, 120, 66), (172, 88, 44), (124, 58, 32)),
    ((98, 146, 140), (62, 108, 106), (40, 76, 78)),
    ((190, 190, 180), (150, 150, 142), (108, 108, 104)),
    ((84, 134, 204), (44, 82, 156), (30, 58, 122)),
    ((160, 152, 92), (122, 116, 66), (84, 80, 46)),
    ((206, 120, 66), (172, 88, 44), (124, 58, 32)),
)


def outlined(c, x0, y0, x1, y1):
    c.rect(x0, y0, x1, y1, LINE)


def quad(c, cx, cy):
    """One block of four attitude thrusters."""
    for dx, dy in ((0, -7), (0, 7), (-7, 0), (7, 0)):
        c.rect(cx + dx - 3, cy + dy - 3, cx + dx + 3, cy + dy + 3, LINE)
        c.rect(cx + dx - 2, cy + dy - 2, cx + dx + 2, cy + dy + 2, DEEP)
        c.rect(cx + dx - (2 if dx == 0 else 0), cy + dy - (2 if dy == 0 else 0),
               cx + dx + (2 if dx == 0 else 0), cy + dy + (2 if dy == 0 else 0), NAVY)
    c.rect(cx - 5, cy - 5, cx + 5, cy + 5, LINE)
    c.bevel(cx - 4, cy - 4, cx + 4, cy + 4, GREY, STEEL, NAVY)
    c.rect(cx - 1, cy - 1, cx + 1, cy + 1, PALE)


def container(c, x0, y0, x1, y1, tones, seed):
    """A ribbed cargo container strapped down across the truss."""
    lit, face, shade = tones
    c.bevel(x0, y0, x1, y1, lit, face, shade, LINE)
    for x in range(x0 + 4, x1 - 2, 4):
        c.rect(x, y0 + 2, x, y1 - 2, shade)
        c.rect(x + 1, y0 + 2, x + 1, y1 - 2, lit)
    for x in range(x0 + 1, x1):
        for y in range(y0 + 1, y1):
            if noise(x, y, seed) < 0.05:
                c.put(x, y, shade)
    # The strap and its buckle.
    mid = (y0 + y1) // 2
    c.rect(x0, mid, x1, mid + 1, DEEP)
    c.rect((x0 + x1) // 2 - 1, mid - 1, (x0 + x1) // 2 + 2, mid + 2, GOLD[0])
    # A plain white stencil plate.
    c.rect(x1 - 8, y0 + 3, x1 - 3, y0 + 5, WHITE)


def panel(c, x0, y0, x1, y1):
    """A folded solar panel in its gold frame."""
    c.rect(x0, y0, x1, y1, LINE)
    c.frame(x0 + 1, y0 + 1, x1 - 1, y1 - 1, GOLD[1])
    c.rect(x0 + 2, y0 + 2, x1 - 2, y1 - 2, CELL[3])
    for y in range(y0 + 3, y1 - 4, 6):
        for x in range(x0 + 3, x1 - 3, 5):
            c.bevel(x, y, min(x + 3, x1 - 3), min(y + 4, y1 - 3), CELL[0], CELL[1], CELL[2])


def bell(c, cx, y0):
    """A main engine bell, its mouth to the tail."""
    for i, w in enumerate((4, 5, 5, 6, 7, 8, 9, 9, 10, 10)):
        c.rect(cx - w - 1, y0 + i, cx + w + 1, y0 + i, LINE)
        c.bands(cx - w, y0 + i, cx + w, y0 + i, (PALE, GREY, STEEL, STEEL, NAVY, DEEP))
    c.rect(cx - 11, y0 + 10, cx + 11, y0 + 10, LINE)
    c.rect(cx - 9, y0 + 9, cx + 9, y0 + 9, DEEP)


def freighter(c):
    cx = 80 - 0.5
    # The truss: two long beams from the hold to the service module.
    outlined(c, 40, 60, 119, 122)
    c.rect(41, 61, 118, 121, DEEP)
    for x in (41, 77, 113):
        c.cyl(x, 60, x + 5, 122, METAL)
    for y in (61, 80, 99, 118):
        c.cyl(41, y, 118, y + 3, METAL, along=False)
    # Six containers, three a side.
    i = 0
    for y in (63, 82, 101):
        for x in (44, 82):
            container(c, x, y, x + 33, y + 17, BOXES[i], i + 5)
            i += 1
    # The service module and the engines behind it.
    bell(c, 62, 147)
    bell(c, 97, 147)
    outlined(c, 45, 121, 114, 148)
    c.cyl(46, 122, 113, 147, (PALE, GREY, GREY, STEEL, NAVY))
    c.rect(46, 122, 113, 123, NAVY)
    c.rect(46, 145, 113, 147, NAVY)
    for x in (52, 66, 90, 104):
        c.rect(x, 126, x, 143, STEEL)
    for x0 in (55, 93):
        c.rect(x0, 128, x0 + 10, 141, LINE)
        for y in range(129, 141, 3):
            c.rect(x0 + 1, y, x0 + 9, y + 1, STEEL)
            c.rect(x0 + 1, y, x0 + 9, y, PALE)
    c.disc(cx + 0.5, 135, 9, (GOLD[0], GOLD[0], GOLD[1], GOLD[2]), LINE)
    c.disc(cx + 0.5, 135, 3, (WHITE, GREY, NAVY), LINE)
    # The solar panels, folded against the hold.
    panel(c, 34, 24, 47, 58)
    panel(c, 112, 24, 125, 58)
    # The pressurised hold.
    outlined(c, 48, 18, 111, 62)
    c.cyl(49, 19, 110, 61, HULL)
    c.rect(49, 19, 110, 20, GREY)
    c.rect(49, 59, 110, 61, NAVY)
    c.rect(49, 50, 110, 54, CELL[1])
    c.rect(49, 50, 110, 50, CELL[0])
    c.rect(49, 54, 110, 54, CELL[2])
    for x in range(56, 98, 12):
        c.rect(x, 23, x + 5, 25, GOLD[0])
        c.rect(x + 6, 23, x + 11, 25, LINE)
    for x in (56, 103):
        for y in (28, 34, 40, 46):
            c.rivet(x, y, WHITE, NAVY)
    # The hatch on top, and the two cameras that look for the port.
    c.disc(cx + 0.5, 38, 9, (WHITE, PALE, GREY, STEEL), LINE)
    c.ring(cx + 0.5, 38, 6, STEEL)
    c.rect(79, 33, 80, 43, NAVY)
    c.rect(75, 38, 85, 38, NAVY)
    for x in (62, 97):
        c.disc(x, 32, 3, GLASS, LINE)
    # Her stencilled name, too small to read.
    for x in range(61, 72, 3):
        c.rect(x, 45, x + 1, 46, DEEP)
    for x in range(88, 99, 3):
        c.rect(x, 45, x + 1, 46, DEEP)
    # The docking ring, as on the module pod.
    for i in range(6):
        c.rect(58 - i * 2 + 3, 13 + i, 101 + i * 2 - 3, 13 + i, LINE)
        c.bands(59 - i * 2 + 3, 13 + i, 100 + i * 2 - 3, 13 + i, (WHITE, PALE, GREY, GREY, STEEL))
    outlined(c, 58, 8, 101, 13)
    c.cyl(59, 9, 100, 12, METAL)
    outlined(c, 55, 4, 104, 8)
    c.rect(56, 5, 103, 7, STEEL)
    c.rect(56, 5, 103, 5, PALE)
    for x in range(58, 103, 7):
        c.rect(x, 6, x + 1, 6, WHITE)
    for x in (62, 77, 92):
        c.rect(x - 1, 0, x + 6, 4, LINE)
        c.rect(x, 1, x + 5, 4, GOLD[0])
        c.rect(x + 5, 1, x + 5, 4, GOLD[1])
    # Her attitude thrusters.
    for x in (43, 116):
        quad(c, x, 13)
        quad(c, x - 3 if x < 80 else x + 3, 136)


def lights(c):
    # Port is her left hand. South and west are mirrored drawings, so her
    # sides change places there.
    red, green = (232, 60, 50), (70, 226, 96)
    if c.tf in ('vf', 'tp'):
        red, green = green, red
    for x, tone in ((36, red), (122, green)):
        for y in (62, 118):
            c.rect(x, y, x + 1, y + 1, tone)
            for dx, dy in ((-1, 0), (2, 1), (0, -1), (1, 2)):
                c.put(x + dx, y + dy, tone, 110)
    c.rect(79, 146, 80, 147, WHITE)


def puff(c):
    for x, way in ((43, -1), (116, 1)):
        for y in (13, 136):
            for i in range(9):
                spread = 1 + i // 3
                at = (x if y == 13 else x + 3 * way) + way * (11 + i)
                c.rect(at, y - spread, at, y + spread, (224, 236, 244), 170 - i * 17)


def states():
    return {
        'freighter': directions(freighter, SIZE, SIZE),
        'freighter_lights': directions(lights, SIZE, SIZE),
        'freighter_puff': directions(puff, SIZE, SIZE),
    }


def main(argv):
    drawn = states()
    if '--preview' in argv:
        out = Image.new('RGBA', (SIZE * 4, SIZE), (12, 13, 22, 255))
        for i, fr in enumerate(drawn['freighter']):
            for name in ('freighter', 'freighter_puff', 'freighter_lights'):
                out.alpha_composite(drawn[name][i], (i * SIZE, 0))
        out.resize((out.width * 4, out.height * 4), Image.NEAREST).save(argv[argv.index('--preview') + 1])
        return 0
    if '--check' in argv:
        have = read_dmi(SHEET)
        for name, frames in drawn.items():
            if [f.tobytes() for f in have.get(name, [])] != [f.tobytes() for f in frames]:
                print('%s: state %s differs from the script' % (SHEET.name, name))
                return 1
        print('%s matches the script' % SHEET.name)
        return 0
    write_dmi(SHEET, drawn, (SIZE, SIZE), 4)
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv))
