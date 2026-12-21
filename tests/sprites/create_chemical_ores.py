"""Hand-placed sprites for the raw chemical minerals and the air separation
plant:

icons/obj/chemical_ores.dmi - seven ore piles, four sizes each (the ore
stack picks "", "_2", "_3", "_4" by amount, as every /obj/item/stack/ore):
  ore_borax       chalky white borax/colemanite lumps with soft clear faces
  ore_rutile      red-brown to black prismatic rutile needles, adamantine glint
  ore_wolframite  heavy brown-black blocky wolframite, submetallic sheen
  ore_spodumene   long flattened lilac, pinkish-grey and greenish blades
  ore_fluorite    glassy fluorspar cubes, mostly purple, some green and clear
  ore_monazite    heaped honey-brown monazite sand, dark heavy specks, resinous
  ore_beryl       pale green-blue six-sided beryl columns, some clear aquamarine

icons/obj/air_separation.dmi - a Linde air liquefaction and distillation
plant: the riveted, insulated cold box, a small compressor at its foot, the
delivery pipe with its pressure gauge and the product line down the side.
  air_separation_plant      idle
  air_separation_plant_on   frosted cold end, lit lamp, cold vapour

Every pixel is placed by this script from fixed palettes (Pillow only); no
external or generated artwork. The lumps, the outline and the pile footprints
are those of create_steelmaking.py (ore_nickel, ore_cobalt, ore_chromite),
the sand heap follows the iron sand of create_tatara.py;
the plant uses the palette, pipes and gauge of the gas works machines in
tests/gas_works/gas_works_sprites.py (helium_separator, gas_compressor).

Run with Pillow to write both sheets. `--check` verifies the committed
sheets, `--preview <png>` writes a labelled 4x review sheet on a light and a
dark ground. Released under Civ13 AGPL-3.0.
"""
import math
import sys
from pathlib import Path
from PIL import Image, ImageDraw, PngImagePlugin

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
sys.path.insert(0, str(HERE.parent / 'gas_works'))
from create_clay_lime_fire import grain  # noqa: E402
from create_tatara import Sprite  # noqa: E402
from create_steelmaking import EDGE, PILES, lump, tone, pile_name  # noqa: E402
import gas_works_sprites as works  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
ORE_SHEET = ROOT / 'icons/obj/chemical_ores.dmi'
PLANT_SHEET = ROOT / 'icons/obj/air_separation.dmi'

SIZE = 32

# ores: lit, mid, shade, deep, then the accents
BORAX = [(250, 250, 246), (226, 228, 226), (192, 196, 200), (150, 156, 164)]
BORAX_FACE = [(232, 244, 248), (204, 222, 232), (172, 194, 210)]     # the clear crystal faces
BORAX_CHALK = (255, 255, 255)
RUTILE = [(152, 66, 44), (106, 40, 30), (66, 24, 22), (36, 14, 16)]
RUTILE_GLINT = [(255, 232, 214), (206, 118, 86)]
RUTILE_BLACK = (26, 14, 16)
WOLFRAM = [(94, 82, 80), (60, 50, 48), (40, 32, 34), (24, 19, 22)]
WOLFRAM_SHEEN = [(172, 164, 160), (126, 116, 112)]
WOLFRAM_RUST = (88, 54, 38)
LILAC = [(240, 226, 244), (214, 190, 222), (176, 152, 190), (132, 112, 148)]
PINK_GREY = [(240, 228, 230), (216, 196, 202), (178, 158, 168), (134, 116, 128)]
HIDDENITE = [(226, 242, 214), (188, 216, 176), (146, 180, 140), (106, 136, 106)]
PURPLE = [(214, 170, 244), (164, 110, 214), (118, 70, 170), (78, 44, 122)]
GREEN = [(190, 240, 208), (126, 204, 160), (80, 158, 120), (50, 110, 86)]
CLEAR_SPAR = [(248, 250, 255), (216, 226, 240), (176, 190, 212), (132, 146, 172)]
GLASS_GLINT = (255, 255, 255)
MONAZITE = [(226, 160, 96), (176, 100, 58), (130, 68, 42), (88, 44, 32)]
MONAZITE_GLINT = (255, 222, 160)                                     # the resinous lustre
MONAZITE_HEAVY = (46, 32, 34)                                        # ilmenite and zircon specks
BERYL = [(218, 242, 232), (127, 200, 184), (86, 158, 150), (54, 112, 114)]
AQUAMARINE = [(216, 240, 252), (132, 200, 230), (84, 152, 194), (52, 106, 150)]
BERYL_CLOUD = (238, 248, 242)


# --------------------------------------------------------------- shapes --

def prism(cx, cy, length, width, angle, seed, shade, point=0.0, edge=EDGE):
    """A straight crystal lying on the ground. shade(u, v, light, x, y, seed)
    picks each pixel: u runs -1..1 along it and v -1..1 across it. `point`
    tapers both ends to a termination; 0 leaves them cut square."""
    g = Sprite()
    ca, sa = math.cos(math.radians(angle)), math.sin(math.radians(angle))
    hl, hw = length / 2.0, width / 2.0
    reach = int(hl + hw) + 2
    for y in range(int(cy) - reach, int(cy) + reach + 1):
        for x in range(int(cx) - reach, int(cx) + reach + 1):
            dx, dy = x - cx, y - cy
            u, v = (dx * ca + dy * sa) / hl, (-dx * sa + dy * ca) / hw
            if abs(u) > 1.0 or abs(v) > 1.0:
                continue
            if point and abs(v) > (1.0 - abs(u)) * hl / (point * hw) + 0.25:
                continue
            g.put(x, y, shade(u, v, dx / reach * 0.6 + dy / reach * 0.75, x, y, seed))
    g.outline(edge)
    return g


def block(x0, y0, w, h, d, seed, shade, edge=EDGE):
    """A crystal with square faces seen from the front and above: the front
    face is w by h with its top left at (x0, y0), the top and the right side
    run back d pixels. shade(face, i, j, x, y, seed) picks each pixel, face
    'top', 'front' or 'side', (i, j) the position on that face."""
    g = Sprite()
    for j in range(h):
        for i in range(w):
            g.put(x0 + i, y0 + j, shade('front', i, j, x0 + i, y0 + j, seed))
    for k in range(1, d + 1):
        for i in range(w):
            g.put(x0 + i + k, y0 - k, shade('top', i, d - k, x0 + i + k, y0 - k, seed))
        for j in range(h):
            g.put(x0 + w - 1 + k, y0 + j - k, shade('side', k - 1, j, x0 + w - 1 + k, y0 + j - k, seed))
    g.outline(edge)
    return g


# ---------------------------------------------------------------- borax --

def borax_shade(x, y, light, seed):
    c = tone(BORAX, light)
    if grain(x // 3, (y + x // 2) // 2, seed + 1) < 2:      # a soft clear crystal face
        return BORAX_FACE[0] if light < -0.1 else (BORAX_FACE[1] if light < 0.4 else BORAX_FACE[2])
    p = grain(x, y, seed + 2)
    if p == 0 and light < 0.2:
        return BORAX_CHALK                                  # powdery bloom
    if p == 1 and light > -0.2:
        return BORAX[3]
    if (x + y + seed) % 6 == 0 and light > 0.1:             # cleavage
        return BORAX[2] if c != BORAX[2] else BORAX[3]
    return c


def borax(size, seed=411):
    f = Sprite()
    for i, spot in enumerate(PILES[size]):
        f.stamp(lump(*spot, seed=seed + i * 7, shade=borax_shade, rough=1.1))
    return f


# --------------------------------------------------------------- rutile --

def rutile_shade(u, v, light, x, y, seed):
    if v < -0.5:
        c = RUTILE[0]                                       # the lit prism face
    elif v < 0.1:
        c = RUTILE[1]
    elif v < 0.6:
        c = RUTILE[2]
    else:
        c = RUTILE[3]
    if abs(u) > 0.8 and v > -0.3:
        c = RUTILE_BLACK                                    # black terminations
    p = grain(x, y, seed + 1)
    if v < -0.3 and p == 0:
        return RUTILE_GLINT[0]                              # the adamantine glint
    if v < -0.6 and p == 1:
        return RUTILE_GLINT[1]
    if p == 2 and v > 0.0:
        return RUTILE_BLACK
    return c


# (cx, cy, length, width, angle) - back to front
NEEDLES = {
    1: [(14, 19.5, 11, 3.2, -24), (17.5, 21, 10, 3.2, 14)],
    2: [(10, 19, 10, 3.2, -52), (21, 19.5, 10, 3.2, 40), (13, 21.5, 11, 3.2, -14), (19, 22.5, 10, 3.2, 12)],
    3: [(8.5, 19.5, 10, 3.2, -58), (23, 19.5, 10, 3.2, 52), (15.5, 15, 11, 3.2, -8), (12, 19, 11, 3.2, 28),
        (20, 20, 10, 3.2, -30), (11, 23.5, 11, 3.2, -8), (20.5, 24, 11, 3.2, 10)],
    4: [(15.5, 9.5, 11, 3.2, 16), (9.5, 13.5, 10, 3.2, -48), (21.5, 13.5, 10, 3.2, 44), (15.5, 14.5, 12, 3.2, -12),
        (7.5, 19.5, 10, 3.2, -62), (24, 19.5, 10, 3.2, 58), (13, 18.5, 11, 3.2, 30), (19.5, 19.5, 11, 3.2, -26),
        (10, 23.5, 11, 3.2, -10), (21.5, 24, 11, 3.2, 8), (15.5, 25.5, 12, 3.2, -4)],
}


def rutile(size, seed=421):
    f = Sprite()
    for i, spot in enumerate(NEEDLES[size]):
        f.stamp(prism(*spot, seed=seed + i * 7, shade=rutile_shade, point=1.4))
    return f


# ----------------------------------------------------------- wolframite --

def wolframite_shade(face, i, j, x, y, seed):
    p = grain(x, y, seed + 1)
    if face == 'top':
        if (i + 2 * j + seed) % 5 == 0:
            return WOLFRAM_SHEEN[0]                         # the sheen on the cleavage
        if p < 2:
            return WOLFRAM_SHEEN[1]
        return WOLFRAM[0]
    if face == 'front':
        if j == 0:
            return WOLFRAM[0]
        if i % 3 == (seed % 3):                             # striated prism faces
            return WOLFRAM[2]
        if p == 0:
            return WOLFRAM_RUST
        return WOLFRAM[1]
    if p == 0:
        return WOLFRAM[2]
    return WOLFRAM[3] if (j + seed) % 4 else WOLFRAM[2]


# (x0, y0, w, h, d) - back to front
SLABS = {
    1: [(10, 18, 7, 5, 3), (16, 20, 6, 4, 2)],
    2: [(6, 19, 6, 5, 3), (19, 18, 7, 6, 3), (12, 21, 7, 4, 3)],
    3: [(12, 12, 8, 5, 3), (5, 19, 7, 5, 3), (20, 19, 7, 5, 3), (11, 18, 6, 4, 2), (13, 22, 7, 4, 3)],
    4: [(13, 7, 7, 5, 3), (7, 13, 7, 5, 3), (17, 13, 8, 5, 3), (3, 20, 7, 5, 3), (22, 20, 6, 5, 3),
        (12, 17, 7, 4, 2), (9, 22, 7, 4, 3), (16, 22, 7, 4, 3)],
}


def wolframite(size, seed=431):
    f = Sprite()
    for i, spot in enumerate(SLABS[size]):
        f.stamp(block(*spot, seed=seed + i * 7, shade=wolframite_shade))
    return f


# ------------------------------------------------------------ spodumene --

def blade_shade(pal):
    def shade(u, v, light, x, y, seed):
        if v < -0.55:
            c = pal[0]                                      # the glassy lit edge
        elif v < 0.2:
            c = pal[1]
        elif v < 0.7:
            c = pal[2]
        else:
            c = pal[3]
        if abs(u) > 0.86:
            c = pal[2] if c in (pal[0], pal[1]) else pal[3]   # the broken ends
        elif -0.2 < v < 0.2 and grain(x // 2, y // 2, seed + 1) < 4:
            c = pal[2]                                      # lengthwise striations
        if v < -0.2 and grain(x, y, seed + 2) == 0:
            return GLASS_GLINT
        return c
    return shade


KUNZITE, GREY_BLADE, GREEN_BLADE = blade_shade(LILAC), blade_shade(PINK_GREY), blade_shade(HIDDENITE)

# (cx, cy, length, width, angle, shade) - back to front
BLADES = {
    1: [(15.5, 20, 15, 5, -12, KUNZITE)],
    2: [(15, 18, 15, 5, -26, GREY_BLADE), (16, 22, 16, 5, 6, KUNZITE)],
    3: [(11, 16.5, 14, 5, -44, GREEN_BLADE), (19.5, 17.5, 15, 5, 26, GREY_BLADE), (15.5, 23, 17, 5, -5, KUNZITE)],
    4: [(15.5, 9.5, 15, 5, 10, GREY_BLADE), (9.5, 15, 14, 5, -50, KUNZITE), (21.5, 15, 14, 5, 46, GREEN_BLADE),
        (15.5, 17, 17, 5, -14, GREY_BLADE), (12.5, 21.5, 17, 5, 12, KUNZITE), (18, 25, 17, 5, -6, GREEN_BLADE)],
}


def spodumene(size, seed=441):
    f = Sprite()
    for i, spot in enumerate(BLADES[size]):
        f.stamp(prism(*spot[:5], seed=seed + i * 7, shade=spot[5]))
    return f


# ------------------------------------------------------------- fluorite --

def cube_shade(pal):
    def shade(face, i, j, x, y, seed):
        if face == 'top':
            if i == 1 and j == 0:
                return GLASS_GLINT
            return pal[0]
        if face == 'front':
            if j == 0:
                return pal[0]                               # the lit top edge
            if i == j or i == j + 1 and j > 1:
                return pal[0] if i == j else pal[1]         # light through the glass
            if grain(x, y, seed + 1) == 0:
                return pal[2]
            return pal[1]
        return pal[3] if j > 0 and (i + j) % 3 == 0 else pal[2]
    return shade


VIOLET, SEA, WATER = cube_shade(PURPLE), cube_shade(GREEN), cube_shade(CLEAR_SPAR)

# (x0, y0, edge, shade) - back to front; the back and the side run back edge // 2
CUBES = {
    1: [(10, 17, 6, VIOLET), (17, 20, 5, SEA)],
    2: [(6, 18, 6, VIOLET), (19, 17, 7, VIOLET), (13, 21, 5, WATER), (9, 23, 4, SEA)],
    3: [(12, 11, 7, VIOLET), (5, 18, 6, SEA), (20, 18, 6, VIOLET), (12, 19, 6, VIOLET), (17, 23, 4, WATER),
        (8, 24, 4, VIOLET)],
    4: [(13, 6, 6, VIOLET), (8, 12, 6, WATER), (17, 12, 7, VIOLET), (3, 19, 6, VIOLET), (22, 19, 6, SEA),
        (12, 18, 7, VIOLET), (8, 23, 5, SEA), (17, 23, 5, VIOLET), (13, 25, 4, WATER)],
}


def fluorite(size, seed=451):
    f = Sprite()
    for i, (x0, y0, s, shade) in enumerate(CUBES[size]):
        f.stamp(block(x0, y0, s, s, s // 2, seed + i * 7, shade))
    return f


# ------------------------------------------------------------- monazite --

def monazite_shade(x, y, light, seed):
    c = MONAZITE[0] if light < -0.25 else (MONAZITE[1] if light < 0.35 else MONAZITE[2])
    p = grain(x, y, seed)
    if p == 0:
        return MONAZITE_GLINT if light < 0.3 else MONAZITE[0]
    if p == 1 and grain(x // 2, y, seed + 1) < 6:
        return MONAZITE_HEAVY
    if p in (2, 3):                                         # the shaded side of a grain
        return MONAZITE[min(3, MONAZITE.index(c) + 1)]
    if p == 4 and light > -0.1:
        return MONAZITE[1] if c == MONAZITE[2] else c       # a honey grain in the shade
    return c


def sand_heap(cx, base, rx, h, seed, edge=EDGE):
    """A rounded heap of coarse sand, lit from the upper left."""
    g = Sprite()
    for x in range(int(math.ceil(cx - rx)), int(cx + rx) + 1):
        nx = (x - cx) / rx
        top = int(round(base - h * math.sqrt(max(0.0, 1.0 - nx * nx)) ** 1.3))
        top += grain(x // 2, 0, seed + 3) % 2 if abs(nx) < 0.8 else 0        # a lumpy crest
        foot = base + int(round(1.6 * math.sqrt(max(0.0, 1.0 - nx * nx))))
        for y in range(top, foot + 1):
            light = nx * 0.9 + (y - top) / float(h) * 0.5
            g.put(x, y, monazite_shade(x, y, -0.5 if y == top and nx < 0.3 else light, seed))
    g.outline(edge)
    return g


# (cx, base, rx, h) - back to front; then the loose grains (x, y) at the foot
HEAPS = {
    1: [(15.5, 23, 7, 5)],
    2: [(15.5, 24, 10, 8)],
    3: [(21.5, 24, 7, 8), (12.5, 25, 9, 11)],
    4: [(8, 24, 6, 8), (23.5, 24, 7, 9), (15.5, 26, 11, 16)],
}
SPILL = {
    1: [(6, 25), (25, 26)],
    2: [(3, 26), (28, 27), (26, 29)],
    3: [(1, 27), (30, 27), (27, 29), (6, 29)],
    4: [(1, 27), (30, 28), (3, 30), (27, 30)],
}


def monazite(size, seed=471):
    f = Sprite()
    for i, spot in enumerate(HEAPS[size]):
        f.stamp(sand_heap(*spot, seed=seed + i * 7))
    for i, (x, y) in enumerate(SPILL[size]):
        g = Sprite()
        g.put(x, y, MONAZITE[0] if i % 2 == 0 else MONAZITE[1])
        g.put(x + 1, y, MONAZITE[2] if i % 3 else MONAZITE_HEAVY)
        g.outline(EDGE)
        f.stamp(g)
    return f


# ---------------------------------------------------------------- beryl --

def column(x0, base, w, h, seed, pal, edge=EDGE):
    """A six-sided prism standing on its end, seen from the front and a
    little above: the middle face is h tall with its foot on `base`, the two
    slanted side faces sit one pixel higher, and the flat six-sided top lies
    over them. The column is w wide with its left edge at x0."""
    g = Sprite()
    a = max(1, (w + 1) // 4)                    # the width of each slanted side face
    top = base - h - 2
    for i in range(w):
        side = 0 if i < a else (2 if i >= w - a else 1)
        first, last = (top + 3, base) if side == 1 else (top + 2, base - 1)
        x = x0 + i
        for y in range(first, last + 1):
            c = pal[1] if side == 0 else (pal[2] if side == 1 else pal[3])
            if i == 0:
                c = pal[0]                                  # the glassy lit edge
            elif i == a and (y + seed) % 5:
                c = pal[1]                                  # light along the front edge
            p = grain(x, y, seed + 1)
            if side == 1 and p < 2 and i > a:
                c = BERYL_CLOUD if p == 0 else pal[1]       # cloudy veils
            elif side == 2 and p == 0:
                c = pal[2]
            if y == last and side != 0:
                c = pal[3]                                  # the foot in its own shadow
            g.put(x, y, c)
    for r, inset in enumerate((a, 0, a)):
        for i in range(inset, w - inset):
            g.put(x0 + i, top + r, GLASS_GLINT if r == 0 and i == inset + 1 else pal[0])
    g.put(x0 + w - 1, top + 1, pal[1])
    g.outline(edge)
    return g


# (x0, base, w, h, palette) - back to front
COLUMNS = {
    1: [(9, 24, 7, 9, BERYL), (17, 25, 6, 6, AQUAMARINE)],
    2: [(6, 23, 6, 8, AQUAMARINE), (13, 24, 7, 12, BERYL), (21, 25, 6, 7, BERYL)],
    3: [(4, 23, 6, 9, BERYL), (21, 23, 6, 10, BERYL), (11, 24, 8, 15, BERYL),
        (7, 26, 6, 6, AQUAMARINE), (18, 26, 7, 8, AQUAMARINE)],
    4: [(3, 23, 6, 11, BERYL), (22, 23, 7, 12, AQUAMARINE), (8, 24, 7, 17, BERYL),
        (15, 24, 8, 20, BERYL), (5, 27, 6, 7, AQUAMARINE), (12, 27, 7, 9, BERYL),
        (20, 27, 7, 8, BERYL)],
}


def beryl(size, seed=481):
    f = Sprite()
    for i, (x0, base, w, h, pal) in enumerate(COLUMNS[size]):
        f.stamp(column(x0, base, w, h, seed + i * 7, pal))
    return f


# --------------------------------------------------- air separation plant --

LAMP_OFF = (98, 34, 30, 255)
LAMP_RIM = (40, 22, 22, 255)
VAPOUR = (236, 244, 250, 120)
VAPOUR_THIN = (226, 238, 248, 70)
PLATE = (132, 136, 144, 255)             # the cold box casing, a shade paler than the pipework


def air_separation_plant(on):
    """Cold box on the right of the plinth, the compressor and its flywheel
    at the left foot, the delivery pipe and gauge between them."""
    im = works.blank()
    d = ImageDraw.Draw(im)
    w = works
    # Plinth.
    d.rectangle((1, 28, 30, 30), fill=w.IRON_DARK, outline=w.STEEL_LINE)
    d.line((2, 28, 29, 28), fill=w.IRON)
    for x in (4, 12, 20, 27):
        d.point((x, 29), fill=w.IRON_LIGHT)
    # Product line: from the head of the column, down the right side to the plinth.
    w.pipe_run(d, ((20, 0), (28, 0), (28, 27)))
    # Cold box: three courses of riveted plate over the insulation.
    d.rectangle((13, 3, 26, 28), fill=PLATE, outline=w.STEEL_LINE)
    d.line((14, 4, 14, 27), fill=w.STEEL_LIGHT)
    d.line((15, 4, 15, 27), fill=(150, 154, 162, 255))
    d.line((23, 4, 23, 27), fill=w.STEEL)
    d.line((24, 4, 25, 4), fill=w.STEEL_DARK)
    d.rectangle((24, 4, 25, 27), fill=w.STEEL_DARK)
    for y in (11, 19):
        d.line((14, y, 25, y), fill=w.IRON_DARK)
        d.line((14, y + 1, 22, y + 1), fill=w.STEEL_LIGHT)
        for x in range(15, 26, 3):
            d.point((x, y - 1), fill=w.IRON_MID)
    for y0, y1, x in ((4, 10, 20), (12, 18, 18), (20, 27, 21)):      # staggered upright seams
        d.line((x, y0, x, y1), fill=w.STEEL_DARK)
        for y in range(y0 + 1, y1, 3):
            d.point((x - 1, y), fill=w.IRON_MID)
    for y in range(5, 27, 3):                                         # corner rivets
        if y not in (11, 19):
            d.point((16, y), fill=w.IRON_MID)
    # Cap: the rim of the casing and the head of the column standing through it.
    d.rectangle((12, 2, 27, 3), fill=w.IRON, outline=None)
    d.line((12, 3, 27, 3), fill=w.IRON_DARK)
    d.line((13, 2, 20, 2), fill=w.IRON_LIGHT)
    w.points(d, w.STEEL_LINE, (11, 2), (11, 3), (28, 3))
    d.line((12, 1, 27, 1), fill=w.STEEL_LINE)
    d.rectangle((17, 0, 19, 1), fill=w.STEEL, outline=None)
    d.point((17, 0), fill=w.STEEL_LIGHT)
    d.point((16, 0), fill=w.STEEL_LINE)
    w.pipe_run(d, ((20, 0), (28, 0), (28, 4)))
    # Valve on the product line with its handwheel.
    d.rectangle((27, 13, 30, 15), fill=w.BRASS, outline=w.BRASS_DARK)
    d.point((28, 14), fill=w.BRASS_LIGHT)
    d.line((30, 12, 31, 12), fill=w.IRON_DARK)
    d.line((31, 11, 31, 16), fill=w.NEEDLE)
    # Nameplate and the running lamp on the top course.
    d.rectangle((17, 14, 22, 16), fill=w.BRASS_DARK, outline=None)
    d.line((18, 15, 21, 15), fill=w.BRASS)
    d.rectangle((21, 6, 23, 8), fill=LAMP_RIM, outline=None)
    d.point((22, 7), fill=w.GLOW_HOT if on else LAMP_OFF)
    if on:
        w.points(d, w.GLOW, (22, 6), (21, 7), (23, 7), (22, 8))
    # Compressor: cylinder block on its bed, flywheel in front.
    d.rectangle((6, 19, 12, 27), fill=w.IRON, outline=w.STEEL_LINE)
    d.line((7, 20, 11, 20), fill=w.IRON_LIGHT)
    d.line((7, 25, 11, 25), fill=w.IRON_MID)
    d.line((7, 26, 11, 26), fill=w.IRON_DARK)
    d.rectangle((8, 17, 11, 18), fill=w.IRON_DARK, outline=None)
    d.line((8, 17, 11, 17), fill=w.IRON_MID)
    d.point((7, 17), fill=w.STEEL_LINE)
    d.ellipse((1, 18, 9, 26), fill=w.IRON_DARK, outline=w.STEEL_LINE)
    d.ellipse((2, 19, 8, 25), fill=w.IRON_DARK, outline=w.IRON)
    d.arc((2, 19, 8, 25), 180, 290, fill=w.IRON_LIGHT)
    spokes = ((0, -2), (0, 2), (-2, 0), (2, 0)) if not on else ((-2, -2), (2, 2), (-2, 2), (2, -2))
    for dx, dy in spokes:
        d.line((5, 22, 5 + dx, 22 + dy), fill=w.IRON_MID)
    d.rectangle((4, 21, 6, 23), fill=w.BRASS, outline=None)
    d.point((4, 21), fill=w.BRASS_LIGHT)
    d.point((6, 23), fill=w.BRASS_DARK)
    # Delivery pipe: up from the cylinder head and across into the cold box.
    w.pipe_run(d, ((9, 16), (9, 8), (13, 8)))
    d.rectangle((12, 7, 13, 10), fill=w.IRON, outline=None)          # the flange on the casing
    d.line((13, 7, 13, 10), fill=w.IRON_DARK)
    d.point((12, 7), fill=w.IRON_LIGHT)
    # Pressure gauge on a stub off the delivery pipe.
    d.line((7, 11, 8, 11), fill=w.BRASS_DARK)
    w.gauge(d, 2, 9, (1, -1) if on else (-1, 1))
    if on:
        # Frost over the cold end: thick on the bottom course, thinning upward.
        for y in range(17, 28):
            for x in range(14, 26):
                keep = (y - 16) if y < 20 else 3 + (y - 20) // 2
                if im.getpixel((x, y)) == w.BRASS_DARK or im.getpixel((x, y)) == w.BRASS:
                    continue
                if grain(x, y, 461) < keep:
                    d.point((x, y), fill=w.FROST if x < 22 and grain(x, y, 462) > 2 else w.FROST_SHADE)
        # Rime on the foot of the product line, the flange and the plinth.
        for y in range(18, 28):
            if grain(28, y, 463) < 7:
                d.point((28, y), fill=w.FROST)
            if grain(29, y, 464) < 5:
                d.point((29, y), fill=w.FROST_SHADE)
        w.points(d, w.FROST, (13, 28), (15, 28), (16, 28), (19, 28), (22, 28), (23, 28), (26, 28), (28, 28),
                 (13, 20), (13, 24), (26, 22), (26, 26), (12, 9), (10, 8))
        w.points(d, w.FROST_SHADE, (17, 28), (21, 28), (25, 28), (27, 28), (26, 24))
        # Cold vapour: a wisp off the column head, and sinking round the foot.
        w.points(d, VAPOUR, (22, 1), (23, 0), (30, 26), (31, 27), (27, 26), (12, 27))
        w.points(d, VAPOUR_THIN, (24, 0), (22, 0), (21, 1), (30, 25), (31, 26), (30, 27), (12, 26), (11, 27),
                 (31, 25), (29, 24))
    return im


# --------------------------------------------------------------- states --

ORES = (
    ('ore_borax', borax),
    ('ore_rutile', rutile),
    ('ore_wolframite', wolframite),
    ('ore_spodumene', spodumene),
    ('ore_fluorite', fluorite),
    ('ore_monazite', monazite),
    ('ore_beryl', beryl),
)
ORE_COLUMNS = 4
PLANT = (('air_separation_plant', False), ('air_separation_plant_on', True))


def ore_states():
    """[(state, image)] in sheet order."""
    return [(pile_name(name, size), draw(size).image()) for name, draw in ORES for size in (1, 2, 3, 4)]


def plant_states():
    return [(name, air_separation_plant(on)) for name, on in PLANT]


# --------------------------------------------------------- sheet in/out --

def build(states, cols):
    rows = (len(states) + cols - 1) // cols
    im = Image.new('RGBA', (cols * SIZE, rows * SIZE))
    text = '# BEGIN DMI\nversion = 4.0\n\twidth = 32\n\theight = 32\n'
    for i, (name, fr) in enumerate(states):
        text += 'state = "%s"\n\tdirs = 1\n\tframes = 1\n' % name
        im.paste(fr, ((i % cols) * SIZE, (i // cols) * SIZE))
    return im, text + '# END DMI\n'


def sheets():
    return ((ORE_SHEET,) + build(ore_states(), ORE_COLUMNS),
            (PLANT_SHEET,) + build(plant_states(), len(PLANT)))


def write_dmi():
    for path, im, text in sheets():
        meta = PngImagePlugin.PngInfo()
        meta.add_text('Description', text, zip=True)
        im.save(path, 'PNG', pnginfo=meta, optimize=True)


def check():
    """The sheets that no longer match this script."""
    stale = []
    for path, im, text in sheets():
        same = False
        if path.exists():
            old = Image.open(path)
            same = old.info.get('Description') == text and old.convert('RGBA').tobytes() == im.tobytes()
        if not same:
            stale.append(str(path.relative_to(ROOT)))
    return stale


# -------------------------------------------------------------- review --

LIGHT = [(200, 196, 184), (190, 186, 174), (210, 206, 194)]
DARK = [(52, 54, 58), (46, 48, 52), (60, 62, 66)]


def ground(tones, scale):
    tile = Image.new('RGBA', (SIZE, SIZE), tones[0] + (255,))
    for y in range(SIZE):
        for x in range(SIZE):
            g = grain(x, y, 131)
            if g < 2:
                tile.putpixel((x, y), tones[1 + g] + (255,))
    return tile.resize((SIZE * scale, SIZE * scale), Image.NEAREST)


def preview(path, scale=4):
    """The named states on a light and on a dark ground, then every pile
    size the same way."""
    piles, plant = ore_states(), plant_states()
    rows = [piles[0::4] + plant, piles[1::4], piles[2::4], piles[3::4]]
    pad, label, pitch = 10, 16, SIZE * scale + 34
    cell_h = SIZE * scale + label + pad
    out = Image.new('RGBA', (pad + len(rows[0]) * pitch, pad + 2 * len(rows) * cell_h), (24, 24, 24, 255))
    pen = ImageDraw.Draw(out)
    line = 0
    for row in rows:
        for tones in (LIGHT, DARK):
            back = ground(tones, scale)
            for i, (name, im) in enumerate(row):
                x, y = pad + i * pitch, pad + line * cell_h
                tile = back.copy()
                tile.alpha_composite(im.resize((SIZE * scale, SIZE * scale), Image.NEAREST))
                out.paste(tile, (x, y))
                pen.text((x, y + SIZE * scale + 2), name, fill=(230, 230, 230, 255))
            line += 1
    Path(path).parent.mkdir(parents=True, exist_ok=True)
    out.convert('RGB').save(path)


if __name__ == '__main__':
    if '--check' in sys.argv:
        stale = check()
        if stale:
            sys.exit('stale sheet: ' + ', '.join(stale))
        print('chemical ore and air separation states match')
    else:
        write_dmi()
    if '--preview' in sys.argv:
        preview(sys.argv[sys.argv.index('--preview') + 1])
