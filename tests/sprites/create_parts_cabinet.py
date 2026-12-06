"""Hand-placed 32px parts cabinet: a workshop cabinet of small labelled
drawers for crafting components, drawn closed (`parts_cabinet`) and stocked
(`parts_cabinet_full`, three drawers pulled a little way out with a brass
gear, a steel spring, dowel ends and a handle end showing). Every pixel is
placed by this script from a fixed palette (Pillow only); no external or
generated artwork. The outline, wood, peeled-wood and hollow tones are the
ones create_storage_racks.py uses for icons/obj/storage_racks.dmi, lit from
the upper left; the brass, steel and paper ramps are added here for the
knobs, the parts and the drawer labels.

Both states share one silhouette: an opened drawer slides down inside the
carcass, so swapping states does not move the cabinet.

Run with Pillow to reproduce icons/obj/parts_cabinet.dmi. `--preview <png>`
also writes a labelled review sheet (8x and 1x on a neutral ground, 4x on a
wood floor, and a row beside the tool rack from icons/obj/storage_racks.dmi).
Released under Civ13 AGPL-3.0.
"""
import sys
from pathlib import Path
from PIL import Image, ImageDraw, PngImagePlugin

ROOT = Path(__file__).resolve().parents[2]

OUT = (62, 49, 34)
# split and planed wood
WD = [(198, 151, 106), (168, 122, 76), (122, 84, 50), (92, 61, 34)]
# pale peeled sticks, pegs and dowels
PW = [(214, 180, 132), (184, 146, 98), (140, 104, 64)]
# the dark of a hollow
PD = [(60, 43, 30), (42, 30, 22), (26, 19, 15)]
# raw hide tones, used for an oiled tool handle
HD = [(216, 172, 122), (182, 136, 92), (144, 102, 66), (102, 70, 44), (56, 38, 24)]
# brass knobs, pulls and a gear
BR = [(244, 214, 124), (214, 172, 78), (160, 118, 46), (98, 68, 26)]
# spring steel
SL = [(214, 220, 226), (158, 166, 176), (104, 110, 122), (60, 64, 76)]
# paper drawer labels
PP = [(236, 226, 196), (204, 190, 154)]
# preview backgrounds
WOOD = (150, 112, 72)
NEUTRAL = (128, 128, 128)
DARK = (30, 32, 36)

# the carcass and its drawer grid
LEFT, RIGHT = 4, 28                       # outer stiles
SMALL_X = (5, 11, 17, 23)                 # left edge of each 5px drawer
SMALL_Y = (6, 11, 16)                     # top edge of each 4px drawer row
WIDE_X = (5, 17)                          # the two 11px drawers along the bottom
WIDE_Y = 21


def noise(x, y, seed=0):
    """A fixed 0..1 value per pixel, so the sheet is reproducible."""
    n = (x * 374761393 + y * 668265263 + seed * 2147483647) & 0xFFFFFFFF
    n = ((n ^ (n >> 13)) * 1274126177) & 0xFFFFFFFF
    return ((n ^ (n >> 16)) & 0xFFFF) / 65535.0


def clamp(i, pal):
    return pal[max(0, min(len(pal) - 1, i))]


class Frame:
    def __init__(self):
        self.px = {}

    def put(self, x, y, c, a=255):
        if 0 <= x < 32 and 0 <= y < 32:
            self.px[(x, y)] = (c[0], c[1], c[2], a)

    def pts(self, c, *points):
        for x, y in points:
            self.put(x, y, c)

    def outline(self, c=OUT, a=255):
        """Ring every drawn shape with the dark outline colour."""
        edge = set()
        for (x, y) in self.px:
            for n in ((x - 1, y), (x + 1, y), (x, y - 1), (x, y + 1)):
                if n not in self.px:
                    edge.add(n)
        for x, y in edge:
            self.put(x, y, c, a)

    def over(self, other):
        """Lay `other` on top of this frame."""
        self.px.update(other.px)

    def under(self, other):
        """Slip `other` beneath this frame."""
        for k, v in other.px.items():
            self.px.setdefault(k, v)

    def image(self):
        im = Image.new('RGBA', (32, 32), (0, 0, 0, 0))
        for (x, y), c in self.px.items():
            im.putpixel((x, y), c)
        return im


def shadow(points, a=70):
    f = Frame()
    for x, y in points:
        f.put(x, y, (20, 16, 12), a)
    return f


def carcass(f):
    """The case: an overhanging top board, two stiles, the dark rails between
    the drawers, a bottom rail and two short feet."""
    # the top board: its lit upper face, then its front edge
    for x in range(3, 30):
        f.put(x, 2, WD[0] if noise(x // 4, 2, 11) < 0.8 else PW[0])
        f.put(x, 3, WD[0] if noise(x // 5, 3, 12) < 0.7 else WD[1])
        f.put(x, 4, WD[1] if x < 29 else WD[2])
    f.pts(WD[1], (29, 2), (29, 3))
    # the case front, in the shade of the drawers standing proud of it
    for y in range(5, 28):
        for x in range(LEFT, RIGHT + 1):
            f.put(x, y, WD[3])
    for y in range(5, 28):
        f.put(LEFT, y, WD[1] if noise(LEFT, y // 3, 13) < 0.7 else WD[0])   # the lit stile
        f.put(RIGHT, y, WD[2])
    for x in range(LEFT, RIGHT + 1):
        f.put(x, 5, PD[0] if LEFT < x < RIGHT else WD[3])                   # under the overhang
        f.put(x, 26, WD[1] if x < RIGHT else WD[2])                         # the bottom rail
        f.put(x, 27, WD[2] if x < RIGHT else WD[3])
    # the feet
    for x0 in (LEFT, RIGHT - 2):
        for x in range(x0, x0 + 3):
            f.put(x, 28, WD[1] if x == x0 else WD[2])
            f.put(x, 29, WD[2] if x == x0 else WD[3])


def small_front(f, x0, y0, seed=0):
    """A 5x4 drawer front: lit top edge, a paper label and a brass knob."""
    for dy in range(4):
        for dx in range(5):
            i = 0 if dy == 0 else 2 if dy == 3 else 1
            if dx == 4:
                i += 1
            if dy in (1, 2) and dx < 4 and noise(x0 + dx, y0 + dy, 20 + seed) > 0.86:
                i = 2
            f.put(x0 + dx, y0 + dy, clamp(i, WD))
    f.pts(PP[0], (x0 + 1, y0 + 1), (x0 + 2, y0 + 1)); f.pts(PP[1], (x0 + 3, y0 + 1))
    f.pts(BR[1], (x0 + 2, y0 + 2)); f.pts(WD[3], (x0 + 2, y0 + 3))          # the knob and its shadow


def wide_front(f, x0, y0, seed=0):
    """An 11x5 drawer front with a longer label and a brass cup pull."""
    for dy in range(5):
        for dx in range(11):
            i = 0 if dy == 0 else 2 if dy == 4 else 1
            if dx == 10:
                i += 1
            if dy in (1, 2, 3) and dx < 10 and noise((x0 + dx) // 3, y0 + dy, 30 + seed) > 0.84:
                i = 2
            f.put(x0 + dx, y0 + dy, clamp(i, WD))
    for dx in range(3, 8):
        f.put(x0 + dx, y0 + 1, PP[0] if dx < 7 else PP[1])
    f.pts(BR[0], (x0 + 4, y0 + 3)); f.pts(BR[1], (x0 + 5, y0 + 3)); f.pts(BR[2], (x0 + 6, y0 + 3))
    f.pts(WD[3], (x0 + 4, y0 + 4), (x0 + 5, y0 + 4), (x0 + 6, y0 + 4))


def well(f, x0, y0, w, h):
    """The open top of a pulled drawer: a dark hollow, darkest at the back."""
    for dy in range(h):
        for dx in range(w):
            f.put(x0 + dx, y0 + dy, PD[0] if dy else PD[1])


def gear(f, x0, y0):
    """A brass gear lying flat, 5x3 with a dark bore."""
    f.pts(BR[0], (x0 + 1, y0), (x0 + 2, y0), (x0, y0 + 1))
    f.pts(BR[1], (x0 + 3, y0), (x0 + 1, y0 + 1), (x0 + 1, y0 + 2))
    f.pts(BR[2], (x0 + 3, y0 + 1), (x0 + 4, y0 + 1), (x0 + 2, y0 + 2), (x0 + 3, y0 + 2))
    f.pts(PD[2], (x0 + 2, y0 + 1))


def spring(f, x0, y0):
    """A steel coil spring lying on its side: three bright turns, shaded
    toward the bottom, with the dark of the coil between them."""
    for dx in range(5):
        for dy in range(3):
            f.put(x0 + dx, y0 + dy, SL[3] if dx % 2 else SL[dy])


def dowel_end(f, x, y):
    """The sawn end of a dowel standing in the drawer."""
    f.pts(PW[0], (x, y), (x + 1, y), (x, y + 1)); f.pts(PW[2], (x + 1, y + 1))


def closed():
    f = Frame()
    carcass(f)
    for r, y in enumerate(SMALL_Y):
        for c, x in enumerate(SMALL_X):
            small_front(f, x, y, r * 4 + c)
    for c, x in enumerate(WIDE_X):
        wide_front(f, x, WIDE_Y, c)
    f.outline()
    f.under(shadow([(x, 30) for x in range(7, 31)] + [(30, 29), (31, 29), (31, 30)]))
    return f


def full():
    """The same case with three drawers drawn out toward the viewer. A pulled
    drawer shows its open well where the front was and its front a few pixels
    lower, casting a shadow on the drawer beneath."""
    f = Frame()
    carcass(f)
    for r, y in enumerate(SMALL_Y):
        for c, x in enumerate(SMALL_X):
            small_front(f, x, y, r * 4 + c)
    for c, x in enumerate(WIDE_X):
        wide_front(f, x, WIDE_Y, c)
    # top row, second drawer: gears
    x, y = SMALL_X[1], SMALL_Y[0]
    well(f, x, y, 5, 3)
    gear(f, x, y)
    small_front(f, x, y + 3, 1)
    for dx in range(5):
        f.put(x + dx, y + 7, WD[3])
    # middle row, last drawer: springs
    x, y = SMALL_X[3], SMALL_Y[1]
    well(f, x, y, 5, 3)
    spring(f, x, y)
    small_front(f, x, y + 3, 7)
    for dx in range(5):
        f.put(x + dx, y + 7, WD[3])
    # bottom left wide drawer: dowels standing on end and a tool handle
    x, y = WIDE_X[0], WIDE_Y
    well(f, x, y, 11, 2)
    dowel_end(f, x + 1, y); dowel_end(f, x + 4, y)
    f.pts(HD[1], (x + 7, y), (x + 8, y)); f.pts(HD[0], (x + 9, y))           # the handle, butt end to the right
    f.pts(HD[3], (x + 7, y + 1), (x + 8, y + 1)); f.pts(HD[2], (x + 9, y + 1))
    wide_front(f, x, y + 2, 0)
    f.outline()
    f.under(shadow([(x, 30) for x in range(7, 31)] + [(30, 29), (31, 29), (31, 30)]))
    return f


STATES = {
    'parts_cabinet': closed(),
    'parts_cabinet_full': full(),
}
COLUMNS = 2


def write_dmi(path, states):
    rows = -(-len(states) // COLUMNS)
    sheet = Image.new('RGBA', (32 * COLUMNS, 32 * rows), (0, 0, 0, 0))
    for i, fr in enumerate(states.values()):
        sheet.paste(fr.image(), (i % COLUMNS * 32, i // COLUMNS * 32))
    text = '# BEGIN DMI\nversion = 4.0\n\twidth = 32\n\theight = 32\n'
    for name in states:
        text += 'state = "%s"\n\tdirs = 1\n\tframes = 1\n' % name
    text += '# END DMI\n'
    meta = PngImagePlugin.PngInfo()
    meta.add_text('Description', text, zip=True)
    sheet.save(path, format='PNG', pnginfo=meta)


def ground(colour, seed, planks=False):
    """A flat preview floor with a little fixed speckle."""
    tile = Image.new('RGBA', (32, 32), colour + (255,))
    for y in range(32):
        for x in range(32):
            n = noise(x, y, seed)
            d = 0
            if n > 0.86 or n < 0.1:
                d = 9 if n > 0.5 else -9
            if planks and (y % 8 == 7 or (x == (5, 21, 12, 27)[y // 8] and y % 8 != 7)):
                d = -34
            if d:
                tile.putpixel((x, y), tuple(max(0, min(255, v + d)) for v in colour) + (255,))
    return tile


def dmi_state(path, name):
    """One 32px state cut from an existing sheet, for the scale comparison."""
    sheet = Image.open(path)
    names = [ln.split('"')[1] for ln in sheet.info['Description'].splitlines() if ln.startswith('state = ')]
    i = names.index(name)
    per_row = sheet.width // 32
    x, y = i % per_row * 32, i // per_row * 32
    return sheet.convert('RGBA').crop((x, y, x + 32, y + 32))


def write_preview(path):
    """Both states side by side at 8x and 1x on a neutral ground and at 4x on
    a wood floor, then a floor row with the tool rack beside them, 4x and 1x."""
    pad, label = 12, 16
    big, mid = 32 * 8, 32 * 4
    states = list(STATES.items())
    width = pad + len(states) * (big + mid + 32 + pad * 3)
    height = pad + label + big + pad + label + mid + pad + 32 + pad
    sheet = Image.new('RGBA', (width, height), DARK + (255,))
    draw = ImageDraw.Draw(sheet)
    plain = Image.new('RGBA', (32, 32), NEUTRAL + (255,))
    floor = ground(WOOD, 33, planks=True)
    for i, (name, fr) in enumerate(states):
        ox, oy = pad + i * (big + mid + 32 + pad * 3), pad
        draw.text((ox, oy), name, fill=(232, 228, 214))
        a = plain.copy(); a.alpha_composite(fr.image())
        b = floor.copy(); b.alpha_composite(fr.image())
        sheet.alpha_composite(a.resize((big, big), Image.NEAREST), (ox, oy + label))
        sheet.alpha_composite(b.resize((mid, mid), Image.NEAREST), (ox + big + pad, oy + label))
        sheet.alpha_composite(a, (ox + big + pad, oy + label + mid + pad))
        sheet.alpha_composite(b, (ox + big + pad + 32 + pad, oy + label + mid + pad))
        draw.text((ox + big + pad, oy + label + mid + pad + 38), '1x', fill=(150, 150, 140))
    # the workshop row: tool rack, closed cabinet, full cabinet, on one floor
    oy = pad + label + big + pad
    draw.text((pad, oy), 'beside tool_rack (icons/obj/storage_racks.dmi)', fill=(232, 228, 214))
    row = Image.new('RGBA', (32 * 5, 32), DARK + (255,))
    for k in range(5):
        row.alpha_composite(floor, (k * 32, 0))
    rack = dmi_state(ROOT / 'icons/obj/storage_racks.dmi', 'tool_rack')
    row.alpha_composite(rack, (16, 0))
    row.alpha_composite(STATES['parts_cabinet'].image(), (64, 0))
    row.alpha_composite(STATES['parts_cabinet_full'].image(), (112, 0))
    sheet.alpha_composite(row.resize((row.width * 4, mid), Image.NEAREST), (pad, oy + label))
    sheet.alpha_composite(row, (pad, oy + label + mid + pad))
    draw.text((pad + row.width + 8, oy + label + mid + pad + 10), '1x', fill=(150, 150, 140))
    Path(path).parent.mkdir(parents=True, exist_ok=True)
    sheet.convert('RGB').save(path)


def main():
    write_dmi(ROOT / 'icons/obj/parts_cabinet.dmi', STATES)
    if '--preview' in sys.argv[1:-1]:
        write_preview(sys.argv[sys.argv.index('--preview') + 1])


if __name__ == '__main__':
    main()
