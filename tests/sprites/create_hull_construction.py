#!/usr/bin/env python3
"""Draw the station hull construction stages in icons/obj/structures/hull_construction.dmi.

Seven 32x32 states, one direction, one frame each:

  lattice           open grid of thin steel rods over space, with diagonal
                    braces and clamps at the crossings; rods run to the tile
                    edge so neighbouring tiles join up
  girder            bare wall frame on plating: two I-beam posts, three rails
                    and a thin brace, see-through between the members
  panel_bolts       overlay: panel bolts backed out along the seams
  panel_cut         overlay: the panel seam cut through, hot at the newest end
  reinforced        overlay: bolted cover plate with heavy crossed ribs
  reinforced_loose  the same with its support bolts backed out
  reinforced_cut    the same with the cover plate cut free at its edges

The overlays are drawn over a wall turf (icons/turf/wall_masks.dmi "sub0").
Steel greys are the aluminium ramp of icons/obj/structures/ils.dmi
(tests/sprites/create_ils_sprites.py). Plain pixel work with Pillow; nothing
is random, so a rerun gives the same sheet.

  python3 tests/sprites/create_hull_construction.py                  write the sheet
  python3 tests/sprites/create_hull_construction.py --check          verify the committed sheet
  python3 tests/sprites/create_hull_construction.py --preview <png>  also write a labelled review sheet
"""
import sys
from pathlib import Path
from PIL import Image, ImageDraw

sys.path.insert(0, str(Path(__file__).resolve().parent))
from create_water_animation import SIZE, read_dmi, write_dmi  # noqa: E402
from create_ils_sprites import Canvas, M0, M1, M2, M3, M4, M5  # noqa: E402
from create_radar_station import same  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
SHEET = ROOT / 'icons/obj/structures/hull_construction.dmi'
WALLS = ROOT / 'icons/turf/wall_masks.dmi'
WALL_STATE = 'sub0'

# girder steel sits a little under the M ramp
G_DARK, G_WEB, G_FACE, G_LIT = (44, 47, 51), (70, 73, 77), (104, 109, 114), (150, 155, 160)
HOT_CORE, HOT, WARM, DULL = (255, 226, 150), (255, 150, 44), (214, 84, 30), (128, 40, 30)


def raised_bolt(c, x, y):
    """2x2 bolt head standing proud of the surface, lit from the top left, with a cast shadow."""
    for sx, sy, a in ((x + 2, y + 1, 150), (x + 1, y + 2, 150), (x + 2, y + 2, 170), (x + 3, y + 2, 70),
                      (x + 2, y + 3, 70)):
        c.dot(sx, sy, (0, 0, 0), a)
    c.box(x, y, x + 1, y + 1, M4)
    c.dot(x, y, M5)
    c.dot(x + 1, y + 1, M3)


def flush_bolt(c, x, y):
    """2x2 bolt driven home: dark, with one glint."""
    c.box(x, y, x + 1, y + 1, M1)
    c.dot(x, y, M3)
    c.dot(x + 1, y + 1, M0)


def bolt_hole(c, x, y):
    c.box(x, y, x + 1, y + 1, M0)
    c.dot(x + 1, y + 1, M2)


def ring(inset):
    """Pixels of a square seam, clockwise from the top left corner."""
    a, b = inset, SIZE - 1 - inset
    return ([(x, a) for x in range(a, b)] + [(b, y) for y in range(a, b)]
            + [(x, b) for x in range(b, a, -1)] + [(a, y) for y in range(b, a, -1)])


def cut_seam(c, inset):
    """A torch cut around a square seam: dark kerf, glowing edges, cooling the further it is from the torch.

    The cut started at the top left and went clockwise, so the last stretch
    (up the left side) is still orange and the first has cooled to dull red.
    """
    path = ring(inset)
    n = len(path)
    for i, (x, y) in enumerate(path):
        heat = i / (n - 1)
        if heat > 0.86:
            edge, alpha = HOT, 230
        elif heat > 0.6:
            edge, alpha = WARM, 200
        else:
            edge, alpha = DULL, 150 + int(70 * heat)
        for dx, dy in ((-1, 0), (1, 0), (0, -1), (0, 1)):
            px, py = x + dx, y + dy
            if 0 <= px < SIZE and 0 <= py < SIZE and (px, py) not in path:
                c.dot(px, py, edge, alpha)
    for i, (x, y) in enumerate(path):
        c.dot(x, y, M0)
        if i / (n - 1) > 0.95:
            c.dot(x, y, HOT_CORE)                        # where the torch stopped


# ------------------------------------------------------------------ lattice

def rod_h(c, y):
    c.h(0, 31, y, M4)
    c.h(0, 31, y + 1, M2)


def rod_v(c, x):
    c.v(x, 0, 31, M4)
    c.v(x + 1, 0, 31, M2)


def lattice():
    c = Canvas()
    a, b = 9, 21                                         # rod positions; 12 apart, so tiles repeat evenly
    # diagonal braces first, so the rods lie over them
    for (x0, y0, x1, y1) in ((a + 1, a + 1, b, b), (b, a + 1, a + 1, b)):
        c.line(x0, y0, x1, y1, M3)
        c.line(x0, y0 + 1, x1, y1 + 1, M1)
    # short stubs out from the corners, so the braces carry on into the next tile
    for (x0, y0, x1, y1) in ((a, a, 0, 0), (b + 1, a, 31, 0), (a, b + 1, 0, 31), (b + 1, b + 1, 31, 31)):
        c.line(x0, y0, x1, y1, M2)
    rod_h(c, a)
    rod_h(c, b)
    rod_v(c, a)
    rod_v(c, b)
    # clamps where the rods cross: 4x4 with a lit corner and a bolt
    for x in (a, b):
        for y in (a, b):
            c.box(x - 1, y - 1, x + 2, y + 2, M3)
            c.h(x - 1, x + 2, y - 1, M5)
            c.v(x - 1, y - 1, y + 2, M5)
            c.h(x - 1, x + 2, y + 2, M1)
            c.v(x + 2, y - 1, y + 2, M1)
            c.dot(x, y, M0)
            c.dot(x + 1, y + 1, M4)
    return c.im


# ------------------------------------------------------------------ girder

def post(c, x):
    """I-beam post seen face on, 6 wide: two flanges and a recessed web."""
    c.v(x, 2, 29, G_LIT)
    c.v(x + 1, 2, 29, G_FACE)
    c.box(x + 2, 2, x + 3, 29, G_WEB)
    c.v(x + 2, 2, 29, G_DARK)
    c.v(x + 4, 2, 29, G_FACE)
    c.v(x + 5, 2, 29, G_DARK)


def rail(c, y, x0=3, x1=28):
    """Channel rail, 3 high."""
    c.h(x0, x1, y, G_LIT)
    c.h(x0, x1, y + 1, G_FACE)
    c.h(x0, x1, y + 2, G_DARK)


def girder():
    c = Canvas()
    # thin tension brace behind everything
    c.line(9, 26, 22, 6, G_WEB)
    c.line(9, 27, 22, 7, G_DARK)
    rail(c, 15, 9, 22)                                   # mid rail between the posts
    post(c, 3)
    post(c, 23)
    rail(c, 2)                                           # head rail
    rail(c, 27)                                          # sill on the plating
    c.h(3, 28, 30, M0)
    # gusset plates and bolts where the rails meet the posts
    for x in (3, 23):
        for y in (2, 27):
            c.box(x + 1, y, x + 4, y + 2, G_FACE)
            c.h(x + 1, x + 4, y, G_LIT)
            c.dot(x + 1, y + 1, M0)
            c.dot(x + 4, y + 1, M0)
        c.dot(x + 2, 16, M5)                             # mid rail bolt
        c.dot(x + 3, 16, M0)
    c.shadow(2, 29, 31, 80)
    c.shadow(1, 1, 31, 40)
    c.shadow(30, 30, 31, 40)
    return c.im


# ------------------------------------------------------------------ panel overlays

PANEL_BOLTS = [(x, y) for y in (3, 27) for x in (3, 11, 19, 27)] + [(x, y) for x in (3, 27) for y in (11, 19)]


def panel_bolts():
    c = Canvas()
    for x, y in PANEL_BOLTS:
        raised_bolt(c, x, y)
    return c.im


def panel_cut():
    c = Canvas()
    cut_seam(c, 2)
    return c.im


# ------------------------------------------------------------------ reinforced overlays

RIB_BOLTS = [(3, 3), (27, 3), (3, 27), (27, 27), (15, 3), (15, 27), (3, 15), (27, 15)]


def reinforced_base(c):
    """Cover plate with a heavy frame, two crossed ribs and a centre boss."""
    # the plate itself only darkens the wall a little
    for y in range(2, 30):
        c.h(2, 29, y, M1, 70)
    # crossed ribs, 3 wide: lit edge, face, shaded edge
    for i in range(4, 28):                               # top left to bottom right
        c.dot(i - 1, i, M1)
        c.dot(i, i + 1, M1)
        c.dot(i, i - 1, M4)
        c.dot(i + 1, i, M4)
        c.dot(i, i, M3)
    for i in range(4, 28):                               # top right to bottom left
        j = 31 - i
        c.dot(i, j + 1, M1)
        c.dot(i + 1, j, M1)
        c.dot(i, j - 1, M4)
        c.dot(i - 1, j, M4)
        c.dot(i, j, M3)
    # frame, 3 wide, bevelled
    for k, (lit, low) in enumerate(((M4, M2), (M3, M3), (M2, M1))):
        a, b = 1 + k, 30 - k
        c.h(a, b, a, lit)
        c.v(a, a, b, lit)
        c.h(a, b, b, low)
        c.v(b, a, b, low)
    c.h(1, 30, 30, M1)
    c.v(30, 1, 30, M1)
    c.h(4, 27, 4, M0, 120)                               # the frame's shadow on the plate
    c.v(4, 4, 27, M0, 120)
    # centre boss
    c.box(13, 13, 18, 18, M3)
    c.h(13, 18, 13, M5)
    c.v(13, 13, 18, M5)
    c.h(13, 18, 18, M1)
    c.v(18, 13, 18, M1)
    c.box(15, 15, 16, 16, M2)


def reinforced(bolts):
    c = Canvas()
    reinforced_base(c)
    if bolts == 'cut':
        cut_seam(c, 4)
    for x, y in RIB_BOLTS:
        if (x, y) == (15, 15):
            continue
        if bolts == 'tight':
            flush_bolt(c, x - 1 if x < 10 else x, y - 1 if y < 10 else y)
        elif bolts == 'loose':
            raised_bolt(c, x - 1 if x < 10 else x, y - 1 if y < 10 else y)
        else:
            bolt_hole(c, x - 1 if x < 10 else x, y - 1 if y < 10 else y)
    if bolts == 'tight':
        flush_bolt(c, 15, 15)
    elif bolts == 'loose':
        raised_bolt(c, 15, 15)
    else:
        bolt_hole(c, 15, 15)
    return c.im


STATES = (('lattice', lattice), ('girder', girder), ('panel_bolts', panel_bolts), ('panel_cut', panel_cut),
          ('reinforced', lambda: reinforced('tight')), ('reinforced_loose', lambda: reinforced('loose')),
          ('reinforced_cut', lambda: reinforced('cut')))
OVERLAYS = ('panel_bolts', 'panel_cut', 'reinforced', 'reinforced_loose', 'reinforced_cut')


def build():
    return [(name, {'dirs': '1', 'frames': '1'}, [draw()]) for name, draw in STATES]


def wall_tile(colour=None):
    """The station wall the overlays sit on; with a colour, tinted the way the game tints the mask."""
    for name, _, images in read_dmi(WALLS):
        if name == WALL_STATE:
            im = images[0].copy()
            if colour:
                px = im.load()
                for y in range(SIZE):
                    for x in range(SIZE):
                        r, g, b, a = px[x, y]
                        px[x, y] = tuple(min(255, v * k * 3 // 255) for v, k in zip((r, g, b), colour)) + (a,)
            return im
    sys.exit('FAIL: no "%s" in %s' % (WALL_STATE, WALLS))


def space_tile():
    im = Image.new('RGBA', (SIZE, SIZE), (4, 4, 10, 255))
    px = im.load()
    for x, y, v in ((5, 4, 220), (26, 7, 150), (14, 15, 110), (3, 24, 170), (24, 27, 230), (17, 2, 90)):
        px[x, y] = (v, v, v, 255)
    return im


def preview(path, states, scale=6):
    """Each state on the grounds it is seen on in play; the overlays over the sub0 wall, bare and tinted."""
    plating = Image.new('RGBA', (SIZE, SIZE), (74, 78, 82, 255))
    grounds = {
        'lattice': (('space', space_tile()), ('checker', None)),
        'girder': (('plating', plating), ('space', space_tile()), ('checker', None)),
    }
    wall_grounds = (('sub0', wall_tile()), ('sub0 steel', wall_tile((150, 156, 162))),
                    ('sub0 white', wall_tile((205, 210, 214))), ('checker', None))
    pad, label_w, head = 6, 108, 14
    cell = SIZE * scale + pad
    cols = 1 + len(wall_grounds)
    out = Image.new('RGB', (label_w + cols * cell + pad, head + len(states) * cell + pad), (40, 40, 44))
    draw = ImageDraw.Draw(out)
    checker = Image.new('RGBA', (SIZE, SIZE))
    cp = checker.load()
    for y in range(SIZE):
        for x in range(SIZE):
            cp[x, y] = ((96, 96, 104) if (x // 4 + y // 4) % 2 else (72, 72, 80)) + (255,)
    for row, (name, _, images) in enumerate(states):
        y = head + row * cell
        draw.text((4, y + 84), name, fill=(230, 230, 230))
        todo = grounds.get(name, wall_grounds)
        if name in OVERLAYS:
            draw.text((4, y + 98), 'overlay', fill=(170, 170, 170))
        for i, (ground_name, ground) in enumerate(todo):
            tile = (ground or checker).copy()
            tile.alpha_composite(images[0])
            x = label_w + i * cell
            out.paste(tile.resize((SIZE * scale, SIZE * scale), Image.NEAREST).convert('RGB'), (x, y))
            draw.text((x + 3, y + 2), ground_name, fill=(255, 255, 160))
        if name == 'lattice':                            # 2x2 lattice tiles at half scale, to show the join
            block = Image.new('RGBA', (SIZE * 2, SIZE * 2))
            for bx in (0, SIZE):
                for by in (0, SIZE):
                    block.paste(space_tile(), (bx, by))
                    block.alpha_composite(images[0], (bx, by))
            x = label_w + len(todo) * cell
            out.paste(block.resize((SIZE * scale, SIZE * scale), Image.NEAREST).convert('RGB'), (x, y))
            draw.text((x + 3, y + 2), '2x2 tiles', fill=(255, 255, 160))
    Path(path).parent.mkdir(parents=True, exist_ok=True)
    out.save(path)


def main(argv):
    states = build()
    if '--check' in argv:
        if not SHEET.exists() or not same(read_dmi(SHEET), states):
            sys.exit('FAIL: %s does not match this script; run it without --check' % SHEET)
        print('PASS: %s matches (%d states)' % (SHEET.name, len(states)))
    else:
        SHEET.parent.mkdir(parents=True, exist_ok=True)
        write_dmi(SHEET, states)
        if not same(read_dmi(SHEET), states):
            sys.exit('FAIL: the written sheet does not read back the same')
        print('wrote %s (%d states)' % (SHEET, len(states)))
    if '--preview' in argv:
        preview(argv[argv.index('--preview') + 1], states)


if __name__ == '__main__':
    main(sys.argv[1:])
