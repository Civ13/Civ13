"""The solar generators in icons/obj/solar_panels.dmi.

The photovoltaic panel and both station wings used to share one small tilted
board in icons/obj/renewable_power.dmi, and the solar array controller
borrowed a computer screen. Every pixel here is placed by this script from a
fixed palette (Pillow only); no external or generated artwork.

- `solar_panel`: one framed module of blue cells leaning back on a
  galvanised stand, its junction box and lead underneath.
- `solar_array`: two banked rows of modules with the controller cabinet
  standing in front of them.
- `solar_wing`: a station's fixed wing seen square on: two rigid panels
  either side of a short boom.
- `solar_wing_tracking`: the later, wider wing: dark cells in gold frames
  reaching the edge of the tile, turning on a gimbal ring.

`--check` verifies the committed sheet, `--preview <png>` writes a before and
after review sheet. To change the look, edit this script and rerun it; do not
hand-edit the DMI. Released under Civ13 AGPL-3.0.
"""
import sys
from pathlib import Path
from PIL import Image, PngImagePlugin

ROOT = Path(__file__).resolve().parents[2]
SHEET = ROOT / 'icons/obj/solar_panels.dmi'
OLD_PANEL = ROOT / 'icons/obj/renewable_power.dmi'
OLD_SCREEN = ROOT / 'icons/obj/computers.dmi'

OUT = (22, 24, 32)
# silicon cells from the lit top of a module to its foot, then the glint
CELL = [(62, 104, 178), (50, 86, 160), (40, 70, 140), (32, 56, 118), (26, 44, 98)]
GLINT = [(118, 160, 220), (190, 214, 246)]
# the lines between cells
SEAM = (20, 30, 66)
# later cells: near black, with a violet sheen
DARK_CELL = [(48, 58, 108), (38, 46, 90), (30, 36, 74), (24, 28, 60), (20, 22, 48)]
DARK_GLINT = [(96, 112, 176), (170, 186, 232)]
DARK_SEAM = (12, 14, 30)
# anodised aluminium frame: highlight, light, mid, dark
ALU = [(236, 240, 244), (198, 204, 212), (150, 156, 166), (100, 106, 116)]
# galvanised steel: light, mid, dark, deep
STEEL = [(150, 156, 162), (112, 118, 126), (78, 84, 92), (52, 56, 64)]
# poured footing: light, mid, dark
CONCRETE = [(172, 168, 158), (136, 132, 124), (100, 96, 92)]
# gold foil frame of the tracking wing: highlight, light, mid, dark
GOLD = [(244, 214, 128), (214, 172, 78), (166, 124, 48), (112, 80, 32)]
# painted cabinet: light, mid, dark
CABINET = [(206, 210, 204), (168, 174, 170), (118, 124, 124)]
SCREEN = [(28, 52, 40), (96, 220, 132)]
LAMP = (240, 176, 56)
CABLE = (34, 34, 38)
SHADOW = (0, 0, 0, 70)


class Tile:
    def __init__(self):
        self.px = {}

    def put(self, x, y, c):
        if 0 <= x <= 31 and 0 <= y <= 31:
            self.px[(x, y)] = tuple(c) if len(c) == 4 else tuple(c) + (255,)

    def box(self, x0, y0, x1, y1, c):
        for y in range(y0, y1 + 1):
            for x in range(x0, x1 + 1):
                self.put(x, y, c)

    def outline(self):
        """A dark line round everything, inside the tile."""
        solid = set(self.px)
        for (x, y) in solid:
            for at in ((x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)):
                if at not in solid and 0 <= at[0] <= 31 and 0 <= at[1] <= 31:
                    self.px[at] = OUT + (255,)

    def under(self, other):
        """Lay another tile beneath this one."""
        for at, c in other.px.items():
            self.px.setdefault(at, c)

    def image(self):
        im = Image.new('RGBA', (32, 32))
        for at, c in self.px.items():
            im.putpixel(at, c)
        return im


def lighter(c, by=18):
    return tuple(min(255, v + by) for v in c)


def module(t, x0, y0, x1, y1, cols, rows, frame=ALU, cells=CELL, seam=SEAM, glint=GLINT, streak=None, lean=0):
    """A framed module. The cells darken towards its foot, and a soft band of
    sky runs across them from the lower left to the upper right. A module
    that leans back is drawn narrower at its head by `lean` pixels a side."""
    high = y1 - y0 + 1
    ix0, iy0, ix1, iy1 = x0 + 1, y0 + 1, x1 - 1, y1 - 1
    wide, tall = ix1 - ix0 + 1, iy1 - iy0 + 1
    if streak is None:
        streak = ix0 + iy1 + wide // 3
    seams_x = [ix0 + (wide * i) // cols - (1 if (wide % cols == 0) else 0) for i in range(1, cols)]
    seams_y = [iy0 + (tall * i) // rows - (1 if (tall % rows == 0) else 0) for i in range(1, rows)]
    for y in range(y0, y1 + 1):
        inset = (lean * (y1 - y) + (high - 1) // 2) // (high - 1) if lean else 0
        left, right = x0 + inset, x1 - inset
        shade = min(len(cells) - 1, max(0, (y - iy0) * len(cells) // tall))
        for x in range(left, right + 1):
            if y == y0:
                c = frame[0]
            elif y == y1:
                c = frame[3]
            elif x == left:
                c = frame[1]
            elif x == right:
                c = frame[2]
            elif x in seams_x or y in seams_y:
                c = seam
            else:
                c = cells[shade]
                band = x + y - streak
                if band in (1, 2):
                    c = glint[0] if y - iy0 < tall * 2 // 3 else lighter(c, 30)
                elif band in (-1, 0, 3, 4):
                    c = lighter(c)
            t.put(x, y, c)
    # one bright catch of light where the band meets the head
    gx = streak + 1 - iy0
    if ix0 + lean < gx < ix1 - lean and gx not in seams_x:
        t.put(gx, iy0, glint[1])


def footing(t, x, y):
    """A small poured block under a leg."""
    t.box(x, y, x + 3, y, CONCRETE[0])
    t.box(x, y + 1, x + 3, y + 1, CONCRETE[1])
    t.put(x + 3, y + 1, CONCRETE[2])


def ground_shadow(t, x0, x1, y):
    for x in range(x0, x1 + 1):
        t.put(x, y, SHADOW)


def solar_panel():
    t, under = Tile(), Tile()
    # the module leans back, so its face is seen a little from above
    module(t, 1, 4, 30, 20, 6, 3, lean=3)
    t.box(1, 21, 30, 21, STEEL[2])                           # the thickness of the frame
    # junction box and its lead
    t.box(14, 22, 17, 23, STEEL[3])
    t.put(14, 22, STEEL[2])
    for x, y in ((18, 24), (19, 25), (19, 26), (20, 27), (21, 28)):
        under.put(x, y, CABLE)
    # the stand: two front legs, a rail between them, the back struts
    for x in (6, 24):
        t.box(x, 22, x + 1, 27, STEEL[1])
        t.box(x, 22, x, 27, STEEL[0])
        footing(t, x - 1, 28)
    t.box(8, 25, 23, 25, STEEL[2])
    for i in range(4):
        under.put(9 + i, 22 + i, STEEL[2])                   # braces running back
        under.put(22 - i, 22 + i, STEEL[2])
    t.outline()
    t.under(under)
    ground_shadow(t, 4, 28, 30)
    ground_shadow(t, 6, 26, 31)
    return t


def solar_array():
    t, under = Tile(), Tile()
    # the back row stands higher and shows over the front one
    module(t, 1, 1, 14, 9, 3, 2, streak=15, lean=1)
    module(t, 16, 1, 29, 9, 3, 2, streak=30, lean=1)
    t.box(1, 10, 29, 10, STEEL[3])
    module(t, 1, 12, 14, 21, 3, 2, streak=26, lean=1)
    module(t, 16, 12, 29, 21, 3, 2, streak=41, lean=1)
    t.box(1, 22, 29, 22, ALU[3])
    for x in (3, 12):
        t.box(x, 23, x + 1, 27, STEEL[1])
        t.box(x, 23, x, 27, STEEL[0])
        footing(t, x - 1, 28)
    t.box(5, 25, 11, 25, STEEL[2])
    # the controller cabinet in front, on its own plinth
    t.box(18, 17, 29, 28, CABINET[1])
    t.box(18, 17, 29, 17, CABINET[0])
    t.box(18, 17, 18, 28, CABINET[0])
    t.box(29, 18, 29, 28, CABINET[2])
    t.box(19, 28, 29, 28, CABINET[2])
    t.box(20, 19, 26, 22, SCREEN[0])                         # the display
    for x, y in ((21, 21), (22, 20), (23, 21), (24, 20), (25, 20)):
        t.put(x, y, SCREEN[1])
    t.put(28, 19, LAMP)
    t.put(28, 21, SCREEN[1])
    t.box(20, 24, 27, 24, CABINET[2])                        # the door seam and vents
    for x in (21, 23, 25):
        t.put(x, 26, CABINET[2])
    t.put(27, 26, STEEL[3])                                  # the handle
    t.box(17, 29, 30, 29, CONCRETE[1])
    t.put(17, 29, CONCRETE[0])
    t.put(30, 29, CONCRETE[2])
    for x, y in ((14, 26), (15, 27), (16, 27), (17, 27)):
        under.put(x, y, CABLE)                               # the array's lead into the cabinet
    t.outline()
    t.under(under)
    ground_shadow(t, 2, 30, 30)
    ground_shadow(t, 4, 28, 31)
    return t


def boom(t, y0, y1, joint):
    """The short boom the wing stands on, running across the tile."""
    for y in range(y0, y1 + 1):
        c = STEEL[0] if y == y0 else STEEL[2] if y == y1 else STEEL[1]
        t.box(0, y, 31, y, c)
    for x in range(2, 31, 4):
        t.put(x, y0 + 1, STEEL[3])                           # lightening holes
    joint(t)


def solar_wing():
    t = Tile()
    module(t, 3, 1, 28, 12, 6, 2, streak=22)
    module(t, 3, 19, 28, 30, 6, 2, streak=40)
    # hinge arms from the boom to each panel
    for x in (9, 22):
        t.box(x, 13, x + 1, 18, STEEL[1])
        t.box(x, 13, x, 18, STEEL[0])

    def joint(t):
        t.box(13, 13, 18, 18, STEEL[1])
        t.box(13, 13, 18, 13, STEEL[0])
        t.box(13, 18, 18, 18, STEEL[3])
        t.box(15, 15, 16, 16, STEEL[3])
    boom(t, 14, 17, joint)
    t.outline()
    return t


def solar_wing_tracking():
    t = Tile()
    kind = dict(frame=GOLD, cells=DARK_CELL, seam=DARK_SEAM, glint=DARK_GLINT)
    module(t, 0, 0, 31, 12, 8, 3, streak=24, **kind)
    module(t, 0, 19, 31, 31, 8, 3, streak=43, **kind)

    def joint(t):
        # the gimbal ring the wings turn on
        ring = ['  ####  ', ' #++++# ', '#+....+#', '#+.oo.+#', '#+.oo.+#', '#+....+#', ' #++++# ', '  ####  ']
        tone = {'#': STEEL[3], '+': ALU[1], '.': STEEL[1], 'o': GOLD[1]}
        for dy, row in enumerate(ring):
            for dx, ch in enumerate(row):
                if ch != ' ':
                    t.put(12 + dx, 12 + dy, tone[ch])
        t.put(13, 13, ALU[0])
    for x in (5, 25):
        t.box(x, 13, x + 1, 18, GOLD[2])
        t.box(x, 13, x, 18, GOLD[1])
    boom(t, 14, 17, joint)
    t.outline()
    return t


def states():
    """[(state, image)] in sheet order; every state is one frame, one direction."""
    return [('solar_panel', solar_panel().image()), ('solar_array', solar_array().image()),
            ('solar_wing', solar_wing().image()), ('solar_wing_tracking', solar_wing_tracking().image())]


def build():
    tiles = states()
    im = Image.new('RGBA', (len(tiles) * 32, 32))
    for i, (_, fr) in enumerate(tiles):
        im.paste(fr, (i * 32, 0))
    text = '# BEGIN DMI\nversion = 4.0\n\twidth = 32\n\theight = 32\n'
    for name, _ in tiles:
        text += 'state = "%s"\n\tdirs = 1\n\tframes = 1\n' % name
    text += '# END DMI\n'
    return im, text


def write_dmi():
    im, text = build()
    meta = PngImagePlugin.PngInfo()
    meta.add_text('Description', text, zip=True)
    im.save(SHEET, 'PNG', pnginfo=meta, optimize=True)


def check():
    im, text = build()
    old = Image.open(SHEET)
    return old.info.get('Description') == text and old.convert('RGBA').tobytes() == im.tobytes()


def old_frame(path, state):
    """The first frame of a state in another sheet."""
    sheet = Image.open(path)
    rgba = sheet.convert('RGBA')
    cols = rgba.size[0] // 32
    at, name, dirs, count = 0, None, 1, 1
    found = None

    def close():
        nonlocal at, found
        if name is None:
            return
        if name == state and found is None:
            found = at
        at += dirs * count

    for line in sheet.info['Description'].splitlines():
        line = line.strip()
        if line.startswith('state = '):
            close()
            name, dirs, count = line[9:-1], 1, 1
        elif line.startswith('dirs = '):
            dirs = int(line[7:])
        elif line.startswith('frames = '):
            count = int(line[9:])
    close()
    if found is None:
        return Image.new('RGBA', (32, 32))
    return rgba.crop(((found % cols) * 32, (found // cols) * 32, (found % cols) * 32 + 32, (found // cols) * 32 + 32))


def preview(path, before=None):
    """Before (top) and after (bottom) at six times size, on grass and on space."""
    scale, pad = 6, 12
    tiles = states()
    before = before or [old_frame(OLD_PANEL, 'solar_panel'), old_frame(OLD_SCREEN, 'solar_screen'),
                        old_frame(OLD_PANEL, 'solar_panel'), old_frame(OLD_PANEL, 'solar_panel')]
    grounds = [(92, 128, 70), (92, 128, 70), (8, 10, 20), (8, 10, 20)]
    cell = 32 * scale + pad
    out = Image.new('RGBA', (pad + cell * len(tiles), pad + cell * 2), (40, 42, 48, 255))
    for i, (_, fr) in enumerate(tiles):
        for row, src in enumerate((before[i], fr)):
            bg = Image.new('RGBA', (32, 32), grounds[i] + (255,))
            bg.alpha_composite(src)
            out.paste(bg.resize((32 * scale, 32 * scale), Image.NEAREST), (pad + i * cell, pad + row * cell))
    out.save(path)


def main():
    if '--check' in sys.argv:
        if not check():
            print('icons/obj/solar_panels.dmi is stale; rerun tests/sprites/create_solar_panels.py')
            return 1
        return 0
    if '--preview' in sys.argv:
        preview(sys.argv[sys.argv.index('--preview') + 1])
        return 0
    write_dmi()
    return 0


if __name__ == '__main__':
    sys.exit(main())
