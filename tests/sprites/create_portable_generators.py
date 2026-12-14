"""The portable generators in icons/obj/portable_generators.dmi.

Three small sources of power a person can carry and set down, each as the
carried item, the unit on the floor and the unit at work. Every pixel here is
placed by this script from a fixed palette (Pillow only); no external or
generated artwork.

- `crank_item`, `crank`, `crank_on`: a hand-crank dynamo in an iron-bound
  wooden box. Carried, its bail handle is up and the crank lies folded across
  the front; set down, the crank hangs free beside the socket plate; at work
  the crank goes round (four frames) and the lamp on the plate is lit.
- `petrol_item`, `petrol`, `petrol_on`: an open-frame petrol generator: red
  tank over the engine, alternator and socket panel inside a tubular frame.
  Running, it shakes by a pixel, puffs exhaust and shows a green lamp (three
  frames).
- `solar_item`, `solar`, `solar_on`: a folding solar kit: shut like a
  briefcase, or three hinged modules on a kickstand with a controller box in
  front. In the sun a band of light crosses the cells (two frames) and the
  controller's lamp is green.

`--check` verifies the committed sheet, `--preview <png>` writes a review
sheet of every frame. To change the look, edit this script and rerun it; do
not hand-edit the DMI. Released under Civ13 AGPL-3.0.
"""
import sys
from pathlib import Path
from PIL import Image, PngImagePlugin

ROOT = Path(__file__).resolve().parents[2]
SHEET = ROOT / 'icons/obj/portable_generators.dmi'

OUT = (22, 24, 32)
# boxwood: highlight, light, mid, dark, deep
WOOD = [(204, 158, 100), (178, 130, 80), (148, 104, 62), (114, 78, 46), (82, 56, 34)]
# wrought iron: light, mid, dark, deep
IRON = [(128, 132, 140), (94, 98, 106), (64, 68, 76), (42, 44, 50)]
# galvanised steel: light, mid, dark, deep
STEEL = [(150, 156, 162), (112, 118, 126), (78, 84, 92), (52, 56, 64)]
# anodised aluminium: highlight, light, mid, dark
ALU = [(236, 240, 244), (198, 204, 212), (150, 156, 166), (100, 106, 116)]
BRASS = [(240, 208, 120), (204, 160, 70), (150, 110, 44)]
# painted fuel tank: highlight, light, mid, dark, deep
RED = [(244, 132, 104), (222, 76, 58), (190, 48, 40), (146, 34, 32), (104, 24, 26)]
# painted panel: light, mid, dark
CABINET = [(206, 210, 204), (168, 174, 170), (118, 124, 124)]
# silicon cells from the lit head of a module to its foot
CELL = [(62, 104, 178), (50, 86, 160), (40, 70, 140), (32, 56, 118), (26, 44, 98)]
GLINT = [(118, 160, 220), (190, 214, 246)]
SEAM = (20, 30, 66)
# the cloth back of the folded kit: light, mid, dark
CLOTH = [(74, 80, 92), (54, 58, 70), (38, 42, 52)]
RUBBER = (30, 30, 34)
PIN = (26, 28, 34)
CABLE = (34, 34, 38)
RUST = (132, 84, 52)
AMBER_OFF, AMBER = (96, 72, 36), [(255, 196, 72), (255, 236, 150)]
GREEN_OFF, GREEN = (34, 70, 46), [(96, 220, 132), (190, 255, 200)]
SMOKE = [(226, 226, 222, 235), (204, 204, 200, 190), (188, 188, 186, 120)]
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

    def moved(self, dx, dy):
        t = Tile()
        for (x, y), c in self.px.items():
            t.put(x + dx, y + dy, c)
        return t

    def image(self):
        im = Image.new('RGBA', (32, 32))
        for at, c in self.px.items():
            im.putpixel(at, c)
        return im


def lighter(c, by=18):
    return tuple(min(255, v + by) for v in c)


def ground_shadow(t, x0, x1, y):
    for x in range(x0, x1 + 1):
        if (x, y) not in t.px:
            t.put(x, y, SHADOW)


def socket(t, x, y, wide=5):
    """A pale two-pin socket, two rows high."""
    t.box(x, y, x + wide - 1, y + 1, CABINET[0])
    t.box(x, y + 1, x + wide - 1, y + 1, CABINET[1])
    t.put(x + 1, y, PIN)
    t.put(x + wide - 2, y, PIN)


# --- the hand-crank dynamo -------------------------------------------------

def wooden_box(t, x0, x1, top, front, foot):
    """An iron-bound box seen from the front and a little from above."""
    t.box(x0, top, x1, front - 1, WOOD[1])                   # the lid
    t.box(x0, top, x1, top, WOOD[0])
    t.box(x0, front, x1, foot, WOOD[2])                      # the front
    t.box(x0, front, x1, front, WOOD[3])                     # the lip under the lid
    for y in range(front + 4, foot, 4):
        t.box(x0, y, x1, y, WOOD[3])                         # plank seams
    t.box(x0, foot, x1, foot, WOOD[4])
    for x in (x0, x1 - 1):                                   # iron straps at the corners
        t.box(x, top, x + 1, front - 1, IRON[0])
        t.box(x, front, x + 1, foot, IRON[1])
        t.put(x, foot, IRON[2])
        t.put(x + 1, foot, IRON[2])
        t.put(x, front + 2, ALU[1])                          # rivets
        t.put(x, foot - 2, ALU[1])
    t.box(x1, front, x1, foot, IRON[2])


def crank_arm(t, hx, hy, reach, turn):
    """The crank on its hub: 0 hangs down, then round by quarters (left, up, right)."""
    dx, dy = ((0, 1), (-1, 0), (0, -1), (1, 0))[turn]
    for i in range(1, reach + 1):
        t.put(hx + dx * i + abs(dy), hy + dy * i + abs(dx), WOOD[4])   # its shadow on the box
    for i in range(1, reach + 1):
        t.put(hx + dx * i, hy + dy * i, ALU[0])
    # the hub
    t.box(hx - 1, hy - 1, hx + 1, hy + 1, IRON[1])
    t.box(hx - 1, hy - 1, hx + 1, hy - 1, IRON[0])
    t.box(hx - 1, hy + 1, hx + 1, hy + 1, IRON[3])
    t.put(hx, hy, ALU[0])
    # the turned grip, standing out towards the viewer
    gx, gy = hx + dx * reach, hy + dy * reach
    t.box(gx - 1, gy - 1, gx + 1, gy + 1, BRASS[1])
    t.box(gx - 1, gy - 1, gx + 1, gy - 1, BRASS[0])
    t.box(gx - 1, gy + 1, gx + 1, gy + 1, BRASS[2])
    t.put(gx + 1, gy, BRASS[2])


def crank_item():
    t = Tile()
    wooden_box(t, 8, 23, 13, 16, 25)
    # the bail handle, up for carrying
    t.box(12, 8, 19, 8, IRON[0])
    for x in (12, 19):
        t.box(x, 9, x, 12, IRON[1])
    # a small socket plate
    t.box(11, 18, 15, 23, IRON[1])
    t.box(11, 18, 15, 18, IRON[0])
    socket(t, 11, 20, 5)
    t.put(13, 23, AMBER_OFF)
    # the crank folded flat across the front
    crank_arm(t, 20, 21, 2, 3)
    t.box(17, 19, 19, 19, ALU[1])
    t.outline()
    return t


def crank(turn=0, lamp=None):
    t = Tile()
    wooden_box(t, 5, 26, 10, 14, 26)
    # the bail handle lying on the lid
    t.box(11, 11, 20, 11, IRON[2])
    t.put(11, 12, IRON[2])
    t.put(20, 12, IRON[2])
    t.box(12, 12, 19, 12, WOOD[2])
    # the socket plate
    t.box(7, 16, 13, 24, IRON[1])
    t.box(7, 16, 13, 16, IRON[0])
    t.box(7, 24, 13, 24, IRON[2])
    t.box(8, 17, 9, 17, BRASS[1])                            # the maker's plate
    t.box(11, 17, 12, 17, PIN)                               # the lamp in its bezel
    t.put(12, 17, lamp or AMBER_OFF)
    socket(t, 8, 19)
    socket(t, 8, 22)
    crank_arm(t, 20, 20, 5, turn)
    t.outline()
    ground_shadow(t, 4, 28, 28)
    ground_shadow(t, 6, 26, 29)
    return t


# --- the open-frame petrol generator --------------------------------------

def petrol_unit(t, x0, y0, x1, y1, tube, tank_high, parts, lamp):
    """Tank over engine, alternator and panel in a tubular frame.
    `parts` is the width of the engine fins, starter, alternator and panel."""
    # the frame
    t.box(x0 + 1, y0, x1 - 1, y0 + tube - 1, STEEL[1])
    t.box(x0 + 1, y0, x1 - 1, y0, ALU[1])
    t.box(x0, y0 + 1, x0 + tube - 1, y1 - 1, STEEL[1])
    t.box(x0, y0 + 1, x0, y1 - 1, ALU[1])
    t.box(x1 - tube + 1, y0 + 1, x1, y1 - 1, STEEL[1])
    t.box(x1, y0 + 1, x1, y1 - 1, STEEL[2])
    t.box(x0 + 1, y1 - tube + 1, x1 - 1, y1, STEEL[1])
    t.box(x0 + 1, y1, x1 - 1, y1, STEEL[3])
    # rubber feet
    t.box(x0 + 1, y1 + 1, x0 + 1 + tube, y1 + 1, RUBBER)
    t.box(x1 - 1 - tube, y1 + 1, x1 - 1, y1 + 1, RUBBER)
    ix0, ix1 = x0 + tube + 1, x1 - tube - 1
    # the tank
    ty0 = y0 + tube + 1
    ty1 = ty0 + tank_high - 1
    t.box(ix0 + 1, ty0, ix1 - 1, ty1, RED[2])
    t.box(ix0 + 2, ty0, ix1 - 2, ty0, RED[1])
    t.box(ix0 + 1, ty1 - 1, ix1 - 1, ty1 - 1, RED[3])
    t.box(ix0 + 2, ty1, ix1 - 2, ty1, RED[4])
    t.box(ix0 + 3, ty0 + 1, ix0 + 3 + tank_high, ty0 + 1, RED[0])    # the shine along its shoulder
    cx = ix1 - 5
    t.box(cx, ty0, cx + 2, ty0 + 1, STEEL[3])                # the filler cap
    t.box(cx, ty0, cx + 1, ty0, STEEL[0])
    # the engine: cooling fins, then the recoil starter
    ey0, ey1 = ty1 + 2, y1 - tube
    fins, starter, alt, panel = parts
    x = ix0
    t.box(x, ey0, x + fins - 1, ey1, IRON[1])
    for y in range(ey0, ey1 + 1, 2):
        t.box(x, y, x + fins - 1, y, IRON[0] if y == ey0 else IRON[3])
    t.put(x - 1, ey0 + 2, RUST)                              # the exhaust stub
    x += fins
    t.box(x, ey0, x + starter - 1, ey1, IRON[2])
    t.box(x, ey0, x + starter - 1, ey0, IRON[0])
    t.box(x + 1, ey0 + 2, x + starter - 2, ey0 + starter - 1, STEEL[0])
    t.box(x + 1, ey0 + starter - 1, x + starter - 2, ey0 + starter - 1, STEEL[2])
    t.put(x + starter // 2, ey0 + 1 + starter // 2, PIN)
    t.put(x + starter - 2, ey1 - 1, RED[1])                  # the pull-cord grip
    x += starter
    # the alternator, a ribbed drum lying on its side
    drum = [ALU[1], STEEL[0], STEEL[1], STEEL[1], STEEL[2], STEEL[2], STEEL[3], STEEL[3], STEEL[3]]
    for i, y in enumerate(range(ey0 + 1, ey1 + 1)):
        t.box(x, y, x + alt - 1, y, drum[min(i, len(drum) - 1)])
    for vx in range(x + 1, x + alt - 1, 2):
        t.box(vx, ey0 + 3, vx, ey1 - 2, PIN)
    x += alt
    # the control panel
    t.box(x, ey0, x + panel - 1, ey1, CABINET[1])
    t.box(x, ey0, x + panel - 1, ey0, CABINET[0])
    t.box(x + panel - 1, ey0 + 1, x + panel - 1, ey1, CABINET[2])
    t.box(x, ey1, x + panel - 1, ey1, CABINET[2])
    t.put(x + 1, ey0 + 1, RED[2])                            # the stop switch
    t.put(x + panel - 2, ey0 + 1, lamp or GREEN_OFF)
    for sy in range(ey0 + 3, ey1 - 1, 3):
        t.box(x + 1, sy, x + panel - 2, sy + 1, CABINET[2])
        t.put(x + 1, sy, PIN)
        t.put(x + panel - 2, sy, PIN)


def petrol_item():
    t = Tile()
    petrol_unit(t, 6, 9, 25, 25, 1, 4, (3, 4, 4, 5), None)
    # a grip on the top bar
    t.box(13, 8, 18, 8, RUBBER)
    t.box(13, 8, 18, 8, CLOTH[1])
    t.outline()
    return t


def petrol(frame=None):
    """Standing on the floor; `frame` 0-2 is one step of it running."""
    t = Tile()
    running = frame is not None
    petrol_unit(t, 3, 6, 28, 26, 2, 6, (5, 5, 5, 5), GREEN[frame % 2] if running else None)
    t.outline()
    if running:
        t = t.moved(*((0, 0), (1, 0), (0, -1))[frame])
        # a puff leaves the exhaust stub, swells and thins as it rises
        puffs = (
            ['.o', 'oO', '.o'],
            ['.oo.', 'oOOo', 'oOOo', '.oo.'],
            ['..:.', '.:o:', ':oo:', '.::.', '..:.'],
        )[frame]
        px, py = ((0, 15), (0, 10), (0, 4))[frame]
        for dy, row in enumerate(puffs):
            for dx, ch in enumerate(row):
                if ch != '.' and (px + dx, py + dy) not in t.px:
                    t.put(px + dx, py + dy, SMOKE['Oo:'.index(ch)])
    ground_shadow(t, 2, 30, 28)
    ground_shadow(t, 3, 29, 29)
    ground_shadow(t, 5, 27, 30)
    return t


# --- the folding solar kit ---------------------------------------------------

def module(t, x0, y0, x1, y1, cols, rows, streak=None):
    """A framed module. The cells darken towards its foot; with `streak`, a
    soft band of sky runs across them from the lower left to the upper right."""
    ix0, iy0, ix1, iy1 = x0 + 1, y0 + 1, x1 - 1, y1 - 1
    wide, tall = ix1 - ix0 + 1, iy1 - iy0 + 1
    seams_x = [ix0 + (wide * i) // cols - (1 if (wide % cols == 0) else 0) for i in range(1, cols)]
    seams_y = [iy0 + (tall * i) // rows - (1 if (tall % rows == 0) else 0) for i in range(1, rows)]
    for y in range(y0, y1 + 1):
        shade = min(len(CELL) - 1, max(0, (y - iy0) * len(CELL) // tall))
        for x in range(x0, x1 + 1):
            if y == y0:
                c = ALU[0]
            elif y == y1:
                c = ALU[3]
            elif x == x0:
                c = ALU[1]
            elif x == x1:
                c = ALU[2]
            elif x in seams_x or y in seams_y:
                c = SEAM
            else:
                c = CELL[shade]
                if streak is not None:
                    band = x + y - streak
                    if band in (1, 2):
                        c = GLINT[0] if y - iy0 < tall * 2 // 3 else lighter(c, 30)
                    elif band in (-1, 0, 3, 4):
                        c = lighter(c)
            t.put(x, y, c)
    if streak is not None:
        gx = streak + 1 - iy0                                # one bright catch at the head
        if ix0 < gx < ix1 and gx not in seams_x:
            t.put(gx, iy0, GLINT[1])


def solar_item():
    t = Tile()
    # the folded modules, cloth-backed, in their frame
    t.box(7, 12, 24, 25, CLOTH[1])
    t.box(8, 13, 23, 13, CLOTH[0])
    t.box(7, 12, 24, 12, ALU[0])
    t.box(7, 13, 7, 25, ALU[1])
    t.box(24, 13, 24, 25, ALU[2])
    t.box(7, 24, 24, 24, ALU[2])                             # the edges of the leaves, stacked
    t.box(7, 25, 24, 25, ALU[3])
    for x in (9, 15, 16, 22):
        t.put(x, 24, PIN)                                    # hinge knuckles
    t.box(8, 23, 23, 23, CLOTH[2])
    # stitched corners and a window showing the cells inside
    for x, y in ((9, 15), (22, 15), (9, 21), (22, 21)):
        t.put(x, y, CLOTH[0])
    t.box(12, 16, 19, 21, ALU[2])
    t.box(13, 17, 18, 20, CELL[1])
    t.box(13, 17, 18, 17, CELL[0])
    t.box(13, 20, 18, 20, CELL[3])
    t.box(15, 17, 15, 20, SEAM)
    t.box(13, 19, 18, 19, SEAM)
    t.put(17, 17, GLINT[0])
    # latches and the handle
    for x in (10, 20):
        t.box(x, 12, x + 1, 13, BRASS[1])
        t.put(x, 12, BRASS[0])
    t.box(12, 7, 19, 7, CLOTH[0])
    for x in (12, 19):
        t.box(x, 8, x, 11, CLOTH[1])
    t.outline()
    return t


def solar(streak=None, lamp=None):
    """Three hinged modules on a kickstand; `streak` moves the light across the cells."""
    t, under = Tile(), Tile()
    for i, x in enumerate((2, 11, 20)):
        module(t, x, 3, x + 9, 15, 2, 3, None if streak is None else streak + i * 9)
    t.box(2, 16, 29, 16, STEEL[2])                           # the thickness of the frames
    for x in (11, 20):
        t.put(x, 16, PIN)                                    # the hinges
    # the kickstand: a leg at each end, braces running back
    for x in (4, 26):
        t.box(x, 17, x + 1, 25, STEEL[1])
        t.box(x, 17, x, 25, STEEL[0])
        t.box(x - 1, 26, x + 2, 26, RUBBER)
    for i in range(4):
        under.put(7 + i, 17 + i, STEEL[2])
        under.put(24 - i, 17 + i, STEEL[2])
    # the controller box in front, and the lead up to the modules
    t.box(11, 19, 20, 27, CABINET[1])
    t.box(11, 19, 20, 19, CABINET[0])
    t.box(11, 20, 11, 27, CABINET[0])
    t.box(20, 20, 20, 27, CABINET[2])
    t.box(12, 27, 20, 27, CABINET[2])
    t.box(13, 21, 15, 21, PIN)                               # a small meter
    t.put(14, 21, lamp or GREEN_OFF)
    t.put(18, 21, lamp or GREEN_OFF)
    for sy in (23, 25):
        t.box(13, sy, 18, sy, CABINET[2])
        for x in (13, 14, 17, 18):
            t.put(x, sy, PIN)
        t.put(13, sy, CABINET[2])
        t.put(18, sy, CABINET[2])
    for at in ((22, 17), (22, 18), (22, 19), (22, 20), (22, 21)):
        under.put(at[0], at[1], CABLE)
    t.outline()
    t.under(under)
    ground_shadow(t, 2, 29, 28)
    ground_shadow(t, 4, 27, 29)
    return t


def states():
    """[(state, [frame images], delay)] in sheet order; every state is one direction."""
    return [
        ('crank_item', [crank_item().image()], None),
        ('crank', [crank().image()], None),
        ('crank_on', [crank(turn, AMBER[turn % 2]).image() for turn in (0, 1, 2, 3)], 2),
        ('petrol_item', [petrol_item().image()], None),
        ('petrol', [petrol().image()], None),
        ('petrol_on', [petrol(frame).image() for frame in range(3)], 2),
        ('solar_item', [solar_item().image()], None),
        ('solar', [solar().image()], None),
        ('solar_on', [solar(streak, GREEN[i]).image() for i, streak in enumerate((9, 11))], 8),
    ]


def build():
    tiles = states()
    frames = [fr for _, frs, _ in tiles for fr in frs]
    im = Image.new('RGBA', (len(frames) * 32, 32))
    for i, fr in enumerate(frames):
        im.paste(fr, (i * 32, 0))
    text = '# BEGIN DMI\nversion = 4.0\n\twidth = 32\n\theight = 32\n'
    for name, frs, delay in tiles:
        text += 'state = "%s"\n\tdirs = 1\n\tframes = %d\n' % (name, len(frs))
        if len(frs) > 1:
            text += '\tdelay = %s\n' % ','.join([str(delay)] * len(frs))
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


def preview(path, scale=4):
    """Every frame on a floor: enlarged on top, at game size underneath."""
    pad = 8
    frames = [fr for _, frs, _ in states() for fr in frs]
    grounds = [(92, 128, 70), (120, 112, 100)]
    cell = 32 * scale + pad
    out = Image.new('RGBA', (pad + cell * len(frames), pad * 3 + 32 * scale + 32), (40, 42, 48, 255))
    for i, fr in enumerate(frames):
        bg = Image.new('RGBA', (32, 32), grounds[i % 2] + (255,))
        bg.alpha_composite(fr)
        out.paste(bg.resize((32 * scale, 32 * scale), Image.NEAREST), (pad + i * cell, pad))
        out.paste(bg, (pad + i * cell + (32 * scale - 32) // 2, pad * 2 + 32 * scale))
    out.save(path)


def main():
    if '--check' in sys.argv:
        if not check():
            print('icons/obj/portable_generators.dmi is stale; rerun tests/sprites/create_portable_generators.py')
            return 1
        return 0
    if '--preview' in sys.argv:
        preview(sys.argv[sys.argv.index('--preview') + 1])
        return 0
    write_dmi()
    return 0


if __name__ == '__main__':
    sys.exit(main())
