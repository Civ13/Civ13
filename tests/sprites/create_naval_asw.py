"""Hand-placed 32px anti-submarine gear: the "ashcan" depth charge, the stern
depth charge rack (empty and loaded, four facings: side elevation east and
west, end-on from above north and south) and the ship's hydrophone
listening set.
Every pixel is placed by this script from a fixed palette (Pillow only); no
external or generated artwork. The steel shades are the submarine hull palette
(scripts/draw_submarine_hull.py), lit from the upper left like the rest of the
naval kit (tests/sprites/create_naval_gear.py, create_naval_mines.py).

Run with Pillow to reproduce icons/obj/naval_asw.dmi. `--preview <png>` also
writes a review sheet (8x, every state and direction, with a 1x and 2x strip
underneath) on deck planking. Released under Civ13 AGPL-3.0.
"""
import math
import sys
from pathlib import Path
from PIL import Image, PngImagePlugin

ROOT = Path(__file__).resolve().parents[2]

OUT = (16, 20, 26)
# submarine hull steel: rivet highlight, H1-H4, plate seam
RIV = (136, 150, 160)
H = [(112, 128, 140), (84, 99, 112), (60, 72, 84), (40, 49, 59)]
SEAM = (48, 58, 68)
# bright wire and lead-grey fittings
L = [(214, 218, 222), (166, 172, 180), (116, 122, 132), (72, 78, 88)]
# red lead paint, light to dark
RED = [(206, 82, 58), (168, 54, 40), (118, 36, 30)]
YEL = (240, 208, 64)
BRZ, BRZ2 = (176, 132, 60), (120, 86, 36)
# rubber: headphone cups and sheathed cable
K = [(104, 110, 120), (70, 76, 86), (44, 48, 56), (26, 29, 35)]
DIAL = (214, 212, 190)
# preview background
PLANK, PLANK2 = (150, 118, 80), (122, 94, 62)

STEEL = [RIV, H[0], H[1], H[2], H[3]]


class Frame:
    def __init__(self):
        self.px = {}

    def put(self, x, y, c, a=255):
        if 0 <= x < 32 and 0 <= y < 32:
            self.px[(x, y)] = (c[0], c[1], c[2], a)

    def pts(self, c, *points, a=255):
        for x, y in points:
            self.put(x, y, c, a)

    def h(self, y, x0, x1, c, a=255):
        for x in range(x0, x1 + 1):
            self.put(x, y, c, a)

    def v(self, x, y0, y1, c, a=255):
        for y in range(y0, y1 + 1):
            self.put(x, y, c, a)

    def box(self, x0, y0, x1, y1, c):
        for y in range(y0, y1 + 1):
            self.h(y, x0, x1, c)

    def outline(self, c=OUT, a=255):
        """Ring every drawn shape with the dark outline colour."""
        edge = set()
        for (x, y) in self.px:
            for n in ((x - 1, y), (x + 1, y), (x, y - 1), (x, y + 1)):
                if n not in self.px:
                    edge.add(n)
        for x, y in edge:
            self.put(x, y, c, a)
        return self

    def image(self):
        im = Image.new('RGBA', (32, 32), (0, 0, 0, 0))
        for (x, y), c in self.px.items():
            im.putpixel((x, y), c)
        return im


def darker(c, n=1):
    return STEEL[min(4, STEEL.index(c) + n)]


# ------------------------------------------------------------ depth charge

def depth_charge():
    """A squat drum lying on its side, the near end cap turned to the light:
    riveted rim, the hydrostatic pistol in its boss at the centre."""
    f = Frame()
    cy, ry, rx = 16.5, 7.0, 4.0
    capx, farx = 9.0, 22.5

    def arc(y):
        return rx * math.sqrt(max(0.0, 1 - ((y + 0.5 - cy) / ry) ** 2))

    rows = [H[0], RIV, H[0], H[0], H[1], H[1], H[1], H[1], H[2], H[2], H[2], H[3], H[3], H[3]]
    for i, y in enumerate(range(10, 24)):
        w = arc(y)
        # the barrel, its far end rounding away
        for x in range(9, int(farx + w) + 1):
            f.put(x, y, rows[i])
        f.put(int(farx + w), y, darker(rows[i]))
        # two rolled stiffening hoops
        for hoop in (13.0, 18.0):
            hx = int(hoop + w)
            f.put(hx, y, darker(rows[i], 2) if i > 1 else H[1])
            f.put(hx - 1, y, RIV if i < 4 else rows[max(0, i - 3)])
        # the end cap: a flat plate inside a raised rim
        for x in range(int(capx - w), int(capx + w) + 1):
            e = math.hypot((x + 0.5 - capx) / rx, (y + 0.5 - cy) / ry)
            if e > 1.0:
                continue
            if e > 0.74:
                f.put(x, y, H[0] if (x + 0.5 < capx or y < 14) else H[1])   # rim
            else:
                f.put(x, y, H[1] if y < 19 else H[2])
    # rim highlight and the shadow line where the rim meets the barrel
    f.pts(RIV, (6, 12), (7, 11), (5, 14), (5, 15))
    for y in range(11, 23):
        x = int(capx + arc(y))
        if f.px.get((x, y)) and y not in (10, 23):
            f.put(x + 1, y, SEAM if y < 19 else OUT)
    # rivets round the cap
    f.pts(L[1], (8, 12), (6, 16), (8, 21)); f.pts(H[2], (10, 13), (11, 17), (10, 20))
    # pistol boss: a brass pistol in a dark steel collar, the filling plug below it
    f.pts(SEAM, (7, 15), (8, 14), (9, 14), (10, 15), (10, 16), (10, 17), (9, 18), (8, 18), (7, 17), (7, 16))
    f.pts(BRZ, (8, 15), (9, 15), (8, 16)); f.pts(BRZ2, (9, 16), (8, 17), (9, 17)); f.pts(L[0], (8, 15))
    # stencilled depth-setting mark and a red band stripe on the flank
    for i, y in enumerate(range(10, 24)):
        x = int(15.2 + arc(y))
        f.put(x, y, RED[0] if i < 4 else RED[1] if i < 9 else RED[2])
    f.outline()
    # chocks so it reads as resting, not rolling
    f.pts(H[2], (8, 25), (9, 25), (21, 25), (22, 25)); f.pts(H[3], (10, 25), (23, 25))
    f.pts(OUT, (7, 25), (11, 25), (20, 25), (24, 25)); f.h(26, 7, 11, OUT); f.h(26, 20, 24, OUT)
    return f


# ------------------------------------------------------- depth charge rack

ROLL5 = [H[0], RIV, H[1], H[2], H[3]]          # a drum seen from the side, top to bottom
ROLL4 = [RIV, H[0], H[1], H[3]]


def cast(f, lift):
    """Shadow on the deck down and to the right of every drawn pixel, as
    long as that pixel stands high (`lift` maps pixel -> length)."""
    for (x, y) in list(f.px):
        for s in range(1, lift.get((x, y), 1) + 1):
            if (x + s, y + s) not in f.px:
                f.put(x + s, y + s, OUT, 80)


def rack_side(mirror, loaded):
    """EAST/WEST: the rack in side elevation. The rails run downhill from
    the inboard stop to the open end; the drums show their end caps."""
    f = Frame()

    def X(x):
        return 31 - x if mirror else x

    def put(x, y, c):
        f.put(X(x), y, c)

    def rail(x):                                   # top of the lower rail
        return 18 + (2 * x) // 9

    # legs: tall under the inboard end, short at the stern, a brace between
    for x0, top in ((1, 8), (2, 8), (14, 22), (15, 22), (27, 25), (28, 25)):
        for y in range(top, 29):
            put(x0, y, H[1] if x0 in (1, 14, 27) else H[3])
    for i in range(10):                            # diagonal brace under the high end
        put(4 + i, 27 - i // 2 - (i + 1) // 3, H[2])
    for x0 in (0, 13, 26):                         # feet bolted to the deck
        for x in range(x0, x0 + 4):
            put(x, 29, H[2] if x < x0 + 2 else H[3])
        put(x0 + 1, 29, RIV)
    # inboard stop plate
    for y in range(7, 19):
        put(1, y, H[0]); put(2, y, H[1]); put(3, y, H[3])
    put(1, 7, RIV); put(2, 7, RIV)
    # keeper stanchion near the mouth, behind the drums
    for y in range(rail(21) - 10, rail(21)):
        put(21, y, H[2])
    # upper keeper rail and the lower rolling rail (an I-beam: flange, web)
    for x in range(1, 30):
        r = rail(x)
        if x < 26:
            put(x, r - 10, H[0] if x % 4 else RIV)
        put(x, r, H[0] if x % 4 != 3 else RIV); put(x, r + 1, H[2]); put(x, r + 2, H[3])
    # rail tip turned down over the stern, yellow-tipped
    put(30, 25, YEL); put(30, 26, BRZ); put(30, 27, BRZ2)
    # release detent standing up out of the rail at the mouth, and its lever
    put(30, 22, RED[0]); put(30, 23, RED[0]); put(30, 24, RED[1])
    put(26, 12, L[1]); put(27, 11, L[1]); put(28, 10, L[0]); put(29, 9, RED[0]); put(29, 8, RED[0]); put(30, 8, RED[1])
    if loaded:
        for cx in (8, 17, 26):
            cy = float(rail(cx) - 4)
            lx = (32 - cx if mirror else cx) - 1.8  # light spot, in tile space
            for x in range(cx - 4, cx + 4):
                for y in range(int(cy) - 4, int(cy) + 4):
                    d = math.hypot(x + 0.5 - cx, y + 0.5 - cy)
                    if d > 4.0:
                        continue
                    lit = math.hypot(X(x) + 0.5 - lx, y + 0.5 - (cy - 1.8))
                    if d > 2.9:                    # raised rim of the end cap
                        c = RIV if lit < 2.3 else H[0] if lit < 4.3 else H[1] if lit < 6.0 else H[2]
                    else:
                        c = H[1] if lit < 3.6 else H[2]
                    put(x, y, c)
            # pistol boss in the middle of the cap, rivets on the rim
            iy = int(cy)
            bx = min(X(cx - 1), X(cx))
            f.pts(BRZ, (bx, iy - 1), (bx + 1, iy - 1)); f.pts(BRZ2, (bx, iy), (bx + 1, iy))
            f.pts(L[0], (bx, iy - 1)); f.pts(SEAM, (bx + 2, iy), (bx + 1, iy + 1), (bx, iy + 1))
            f.pts(H[3], (bx + 3, iy + 2), (bx - 2, iy + 2)); f.pts(L[1], (bx - 2, iy - 3))
    f.outline()
    cast(f, {})
    return f


def rack_end(north, loaded):
    """SOUTH: looking up the rack from the open stern end. NORTH: looking
    down it from behind the tall inboard stop."""
    f = Frame()
    lift = {}

    def put(x, y, c, k=1):
        f.put(x, y, c); lift[(x, y)] = k

    def drum(y0, roll, k):
        for i, c in enumerate(roll):
            y = y0 + i
            for x in range(8, 24):
                put(x, y, c, k)
            put(8, y, c if i else H[1], k); put(9, y, darker(c), k)          # lit end cap rim
            put(22, y, darker(c), k); put(23, y, darker(c, 2), k)            # far end cap
            put(12, y, darker(c, 2), k); put(19, y, darker(c, 2), k)         # hoops
            put(15, y, RED[0] if i < 2 else RED[1] if i < len(roll) - 1 else RED[2], k)
        put(8, y0 + 1, BRZ, k); put(8, y0 + 2, BRZ2, k)                      # pistol boss

    if not north:
        top, bot = 5, 24
        # inboard stop, far away and high: its top edge and upper face
        for x in range(5, 27):
            put(x, 2, RIV if x in (7, 12, 19, 24) else H[0], 3); put(x, 3, H[1], 3); put(x, 4, H[2], 3)
        for y in range(top, bot + 1):
            k = 3 - (y - top) // 7
            put(5, y, H[0], k); put(6, y, H[1], k); put(7, y, H[2], k)
            put(24, y, H[1], k); put(25, y, H[2], k); put(26, y, H[3], k)
            if y % 4 == 2:
                put(5, y, RIV, k)
        if loaded:
            for n, y0 in enumerate((5, 10, 15, 20)):
                drum(y0, ROLL5, 3 - n if n < 3 else 1)
        else:
            for y0 in (7, 12, 17, 22):                                       # cross ties
                for x in range(8, 24):
                    put(x, y0, H[2] if x < 16 else H[3]); put(x, y0 + 1, H[3])
            for y in range(top, bot + 1):                                    # roller track
                put(8, y, L[2] if y % 3 == 0 else SEAM); put(23, y, L[3] if y % 3 == 0 else SEAM)
        # the rail ends facing us, turned down over the stern, yellow-tipped
        for x0, sh in ((5, 0), (24, 1)):
            for i in range(3):
                put(x0 + i, 25, YEL if i < 2 else BRZ); put(x0 + i, 26, STEEL[2 + sh]); put(x0 + i, 27, STEEL[3 + sh])
            put(x0 + 1, 28, H[3]); put(x0 + 1, 29, H[3])                     # short stern leg
            put(x0, 29, H[2]); put(x0 + 2, 29, H[3])
        # release detents across the mouth and the hand lever
        for x in (9, 10, 21, 22):
            put(x, 25, RED[0] if x < 16 else RED[1]); put(x, 26, RED[2])
        for x, y, c in ((4, 23, L[1]), (3, 22, L[1]), (2, 21, L[0]), (2, 20, RED[0]), (1, 19, RED[0]), (2, 19, RED[1])):
            put(x, y, c)
    else:
        top, bot = 1, 15
        for y in range(top, bot + 1):
            put(5, y, H[0]); put(6, y, H[1]); put(7, y, H[2])
            put(24, y, H[1]); put(25, y, H[2]); put(26, y, H[3])
            if y % 4 == 2:
                put(5, y, RIV)
        for x in (5, 6, 24, 25):                                             # yellow tips, far end
            put(x, 0, YEL if x in (5, 24) else BRZ)
        if loaded:
            for y0 in (1, 5, 9, 13):
                drum(y0, ROLL4 if y0 < 13 else ROLL4[:3], 1)
        else:
            for y0 in (3, 7, 11):
                for x in range(8, 24):
                    put(x, y0, H[2] if x < 16 else H[3]); put(x, y0 + 1, H[3])
            for y in range(top, bot + 1):
                put(8, y, L[2] if y % 3 == 0 else SEAM); put(23, y, L[3] if y % 3 == 0 else SEAM)
        for x in (9, 10, 21, 22):                                            # detents, far end
            put(x, 0, RED[1])
        # the inboard stop towards us: top edge, riveted plate, tall braced legs
        for x in range(4, 28):
            put(x, 16, RIV if x < 16 else H[0], 2)
            for y in range(17, 23):
                put(x, y, H[1] if x < 25 else H[2], 2)
            put(x, 22, H[3], 2)
        for y in range(17, 23):
            put(4, y, H[0], 2); put(27, y, H[3], 2)
        for x in (6, 11, 16, 21, 25):
            put(x, 18, RIV, 2); put(x, 21, H[0], 2); put(x + 1, 21, H[2], 2); put(x + 1, 18, H[2], 2)
        for x in range(13, 19):                                              # stencil plate
            put(x, 19, YEL if x % 2 else BRZ, 2)
        for x0 in (5, 24):
            for y in range(23, 29):
                put(x0, y, H[0] if x0 == 5 else H[1], 2); put(x0 + 1, y, H[2], 2); put(x0 + 2, y, H[3], 2)
            for x in range(x0 - 1, x0 + 4):
                put(x, 29, H[2] if x < x0 + 1 else H[3], 1)
        for i in range(8):                                                   # cross brace between the legs
            put(8 + 2 * i, 23 + (i * 5) // 7, H[2], 1); put(9 + 2 * i, 23 + (i * 5) // 7, H[2], 1)
            put(23 - 2 * i, 23 + (i * 5) // 7, H[2], 1); put(22 - 2 * i, 23 + (i * 5) // 7, H[2], 1)
    f.outline()
    cast(f, lift)
    return f


def rack(direction, loaded):
    if direction in ('EAST', 'WEST'):
        return rack_side(direction == 'WEST', loaded)
    return rack_end(direction == 'NORTH', loaded)


# -------------------------------------------------------------- hydrophone

def hydrophone():
    """The listening set: a steel cabinet with its bearing dial and gain
    knobs, the operator's headphones on a hook, the lead to the hull plates."""
    f = Frame()
    # cabinet: top face seen from above, then the front panel
    f.h(6, 4, 16, RIV); f.h(7, 3, 17, H[0])
    f.box(3, 8, 17, 27, H[1])
    f.v(3, 8, 27, H[0]); f.v(17, 8, 27, H[2]); f.h(27, 3, 17, H[3]); f.h(8, 4, 16, H[0])
    f.pts(RIV, (4, 9), (16, 9), (4, 26)); f.pts(H[2], (16, 26))
    # bearing dial: bezel, pale face, red pointer
    for x in range(5, 16):
        for y in range(10, 20):
            d = math.hypot(x + 0.5 - 10.0, y + 0.5 - 15.0)
            if d <= 4.6:
                f.put(x, y, OUT if d > 3.7 else DIAL)
    f.pts(L[2], (7, 11), (8, 10)); f.pts(SEAM, (12, 19), (13, 18))
    f.pts(K[3], (9, 11), (10, 11), (6, 14), (6, 15), (13, 14), (13, 15), (9, 18), (10, 18))   # scale ticks
    f.pts(RED[1], (10, 14), (11, 13), (12, 12)); f.pts(K[3], (9, 15), (10, 15))
    # gain and filter knobs, a jack socket, the maker's plate
    for kx in (5, 9):
        f.pts(K[0], (kx, 21)); f.pts(K[2], (kx + 1, 21), (kx, 22)); f.pts(K[3], (kx + 1, 22))
        f.pts(OUT, (kx + 2, 22), (kx, 23), (kx + 1, 23))
    f.pts(BRZ, (14, 21)); f.pts(BRZ2, (15, 21), (14, 22)); f.pts(OUT, (15, 22))
    f.h(25, 6, 12, BRZ); f.pts(BRZ2, (7, 25), (10, 25), (12, 25))
    # louvres on the side of the panel
    f.pts(SEAM, (13, 23), (14, 23), (15, 23), (13, 25), (14, 25), (15, 25))
    # feet
    f.pts(H[3], (4, 28), (5, 28), (15, 28), (16, 28))
    # hook on the cabinet side and the headband hung over it
    f.pts(L[1], (18, 10), (19, 10)); f.pts(L[0], (20, 9), (20, 10))
    band = ((21, 11), (21, 12), (21, 13), (22, 10), (23, 9), (24, 9), (25, 9), (26, 10), (27, 11), (27, 12), (27, 13))
    f.pts(L[1], *band); f.pts(L[0], (22, 10), (23, 9), (24, 9)); f.pts(L[2], (27, 12), (27, 13))
    # ear cups
    for cx, hi in ((20, True), (26, False)):
        f.box(cx, 14, cx + 2, 18, K[2])
        f.v(cx, 14, 18, K[1] if hi else K[2]); f.v(cx + 2, 15, 18, K[3]); f.h(18, cx, cx + 2, K[3])
        f.pts(K[0], (cx, 14), (cx, 15)); f.pts(BRZ, (cx + 1, 16))
    # headphone lead looping down to the jack
    lead = ((21, 19), (21, 20), (20, 21), (19, 22), (18, 22), (27, 19), (27, 20), (26, 21), (25, 22), (24, 22), (23, 21), (22, 20))
    f.pts(K[1], *lead)
    f.outline()
    f.pts(K[1], (16, 21), (17, 22)); f.pts(BRZ2, (15, 21))
    # hydrophone cable: out of the cabinet foot, across the deck, off the tile edge
    cable = [(18, 26), (19, 27), (20, 28), (21, 28), (22, 29), (23, 29), (24, 29), (25, 28), (26, 28),
             (27, 27), (28, 27), (29, 27), (30, 26), (31, 26)]
    for x, y in cable:
        f.put(x, y, K[1]); f.put(x, y + 1, K[3])
    f.pts(K[0], (20, 28), (25, 28), (29, 27))
    for x, y in cable:
        if (x, y - 1) not in f.px:
            f.put(x, y - 1, OUT)
        if (x, y + 2) not in f.px:
            f.put(x, y + 2, OUT)
    return f


DIRS = ('SOUTH', 'NORTH', 'EAST', 'WEST')      # DMI frame order for dirs = 4

STATES = {
    'depth_charge': [depth_charge()],
    'depth_charge_rack': [rack(d, False) for d in DIRS],
    'depth_charge_rack_loaded': [rack(d, True) for d in DIRS],
    'hydrophone': [hydrophone()],
}


def write_dmi(path, states, cols=5):
    frames = [fr for group in states.values() for fr in group]
    rows = -(-len(frames) // cols)
    sheet = Image.new('RGBA', (32 * cols, 32 * rows), (0, 0, 0, 0))
    for i, fr in enumerate(frames):
        sheet.paste(fr.image(), (i % cols * 32, i // cols * 32))
    text = '# BEGIN DMI\nversion = 4.0\n\twidth = 32\n\theight = 32\n'
    for name, group in states.items():
        text += 'state = "%s"\n\tdirs = %d\n\tframes = 1\n' % (name, len(group))
    text += '# END DMI\n'
    meta = PngImagePlugin.PngInfo()
    meta.add_text('Description', text, zip=True)
    sheet.save(path, format='PNG', pnginfo=meta)


def preview_tile(fr):
    tile = Image.new('RGBA', (32, 32), PLANK + (255,))
    for y in range(32):          # deck planking
        for x in range(32):
            if y % 8 == 7 or (x == (5 if (y // 8) % 2 else 21) and y % 8 < 7):
                tile.putpixel((x, y), PLANK2 + (255,))
    tile.alpha_composite(fr.image())
    return tile


def write_preview(path, scale=8, cols=5):
    tiles = [preview_tile(fr) for group in STATES.values() for fr in group]
    rows = -(-len(tiles) // cols)
    cell = 32 * scale
    strip = 80
    sheet = Image.new('RGBA', (cell * cols, cell * rows + strip), (30, 32, 36, 255))
    for i, tile in enumerate(tiles):
        sheet.alpha_composite(tile.resize((cell, cell), Image.NEAREST), (i % cols * cell, i // cols * cell))
        sheet.alpha_composite(tile, (8 + i * 120, cell * rows + 24))
        sheet.alpha_composite(tile.resize((64, 64), Image.NEAREST), (44 + i * 120, cell * rows + 8))
    Path(path).parent.mkdir(parents=True, exist_ok=True)
    sheet.convert('RGB').save(path)


def main():
    write_dmi(ROOT / 'icons/obj/naval_asw.dmi', STATES)
    if '--preview' in sys.argv[1:-1]:
        write_preview(sys.argv[sys.argv.index('--preview') + 1])


if __name__ == '__main__':
    main()
