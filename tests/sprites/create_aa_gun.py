"""Hand-placed 32px 40mm Bofors-style anti-aircraft gun on its low cruciform
mount, loaded (a brass four-round clip in the feed guide) and empty, in the
four facings of the other stationary guns (icons/obj/guns/mgs.dmi): side
elevation east and west, from the muzzle south, from behind the breech north.
The barrel is laid at a high angle in every frame so it reads as aimed at the
sky. Every pixel is placed by this script from a fixed palette (Pillow only);
no external or generated artwork.

Run with Pillow to reproduce icons/obj/guns/aa_gun.dmi. `--preview <png>`
also writes a review sheet (8x, every state and direction, with a 1x and 2x
strip underneath). Released under Civ13 AGPL-3.0.
"""
import math
import sys
from pathlib import Path
from PIL import Image, PngImagePlugin

ROOT = Path(__file__).resolve().parents[2]

OUT = (16, 18, 20)
# olive drab, light to dark
OD = [(132, 142, 108), (104, 114, 84), (80, 89, 66), (58, 65, 49), (40, 45, 35)]
# dark gun steel, light to dark
G = [(122, 126, 128), (92, 96, 99), (66, 69, 72), (44, 46, 49), (28, 29, 32)]
# brass rounds and handwheels
BRT, BRZ, BRZ2 = (236, 196, 104), (190, 144, 62), (124, 88, 36)
# seat leather
LTH = [(134, 94, 62), (100, 68, 44), (68, 46, 32)]
FLOOR = (120, 124, 112)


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

    def mirrored(self):
        m = Frame()
        for (x, y), c in self.px.items():
            m.px[(31 - x, y)] = c
        return m

    def image(self):
        im = Image.new('RGBA', (32, 32), (0, 0, 0, 0))
        for (x, y), c in self.px.items():
            im.putpixel((x, y), c)
        return im


def clip_rows(f, x0, x1, y0, loaded):
    """The feed guide's four slots between its two rails: brass rounds
    stacked one on another, or the dark of the empty guide."""
    for i in range(4):
        for x in range(x0, x1 + 1):
            if not loaded:
                f.put(x, y0 + i, G[4])
            elif i % 2 == 0:
                f.put(x, y0 + i, BRT if x == x0 else BRZ)
            else:
                f.put(x, y0 + i, BRZ if x == x0 else BRZ2)


# -------------------------------------------------------------- side view

def side(loaded):
    """Facing EAST: barrel up and to the right at 45 degrees."""
    f = Frame()
    # cruciform mount: fore-and-aft outriggers as one low beam, levelling
    # pads at the ends, the near outrigger coming towards the viewer
    f.h(27, 3, 28, OD[1]); f.h(28, 3, 28, OD[3])
    f.pts(OD[0], (3, 27), (4, 27), (5, 27)); f.pts(OD[2], (27, 27), (28, 27))
    for x0 in (2, 26):
        f.h(29, x0, x0 + 3, G[1]); f.h(30, x0 - 1, x0 + 4, G[3]); f.pts(G[0], (x0, 29))
    f.pts(OD[1], (13, 29), (12, 30), (14, 29)); f.pts(OD[2], (13, 30), (14, 30))
    f.h(31, 10, 14, G[3]); f.pts(G[1], (10, 31), (11, 31))
    # turntable and the pedestal carrying the trunnions
    f.h(26, 8, 19, G[1]); f.pts(G[0], (8, 26), (9, 26)); f.pts(G[3], (18, 26), (19, 26))
    f.box(10, 22, 17, 25, OD[2]); f.v(10, 22, 25, OD[1]); f.v(17, 22, 25, OD[3]); f.h(25, 11, 17, OD[3])
    # loader's platform step and the layer's seat behind the breech
    f.pts(G[2], (6, 25), (7, 24), (8, 24), (5, 25))
    f.h(23, 1, 6, LTH[0]); f.h(24, 2, 6, LTH[2]); f.pts(LTH[1], (5, 23), (6, 23))
    f.v(1, 18, 22, LTH[0]); f.v(2, 18, 22, LTH[1]); f.v(3, 20, 22, LTH[2])
    # the gun, in barrel coordinates about the trunnion
    px, py = 12.5, 20.5
    c45 = math.sqrt(0.5)
    for y in range(32):
        for x in range(32):
            dx, dy = x + 0.5 - px, y + 0.5 - py
            u = (dx - dy) * c45                    # along the barrel
            v = (-dx - dy) * c45                   # across it, positive to the lit upper side
            c = None
            if -4.6 <= u <= 5.2 and abs(v) <= 3.3:                 # breech casing
                c = OD[0] if v > 2.0 else OD[1] if v > 0.4 else OD[2] if v > -1.6 else OD[3]
                if u > 4.2 or u < -3.8:
                    c = OD[3] if v > -1.6 else OD[4]
            elif 5.2 < u <= 10.5 and abs(v) <= 1.9:                # recuperator spring casing
                c = G[0] if v > 0.8 else G[1] if v > -0.4 else G[3]
                if int(u) % 2 == 0 and v <= 0.8:
                    c = G[2] if v > -0.4 else G[4]
            elif 10.5 < u <= 19.4 and abs(v) <= 1.0:               # barrel
                c = G[1] if v > 0 else G[3]
            elif 19.4 < u <= 24.2 and abs(v) <= 0.9 + (u - 19.4) * 0.62:   # conical flash hider
                c = G[0] if v > 0.6 else G[1] if v > -0.6 else G[3]
            if c:
                f.put(x, y, c)
    # trunnion pin and the elevating arc under the breech
    f.pts(G[0], (12, 20)); f.pts(G[2], (13, 20), (12, 21)); f.pts(G[4], (13, 21))
    f.pts(G[2], (15, 23), (16, 22), (17, 21)); f.pts(G[1], (14, 23))
    # feed guide standing on top of the breech
    f.v(9, 11, 17, G[1]); f.v(12, 11, 16, G[2]); f.pts(G[0], (9, 11), (9, 12)); f.pts(G[1], (12, 11))
    clip_rows(f, 10, 11, 12, loaded)
    f.pts(G[3], (10, 16), (11, 16))
    # layer's handwheel on the near side
    f.pts(BRZ, (18, 23), (19, 22), (20, 23)); f.pts(BRZ2, (19, 24), (20, 24), (18, 24))
    f.outline()
    f.pts(OUT, (19, 23))
    return f


# ------------------------------------------------------- muzzle / breech on

def mount_end(f):
    """The mount seen along the gun: side outriggers as one beam, the
    outrigger towards the viewer, the pedestal."""
    f.h(26, 3, 28, OD[1]); f.h(27, 3, 28, OD[3])
    f.pts(OD[0], (3, 26), (4, 26), (5, 26)); f.pts(OD[2], (26, 26), (27, 26), (28, 26))
    for x0 in (2, 26):
        f.h(28, x0, x0 + 3, G[1]); f.h(29, x0 - 1, x0 + 4, G[3]); f.pts(G[0], (x0, 28))
    f.v(15, 28, 29, OD[1]); f.v(16, 28, 29, OD[3]); f.pts(OD[0], (15, 28))
    f.h(30, 13, 18, G[1]); f.h(31, 12, 19, G[3]); f.pts(G[0], (13, 30))
    f.h(25, 10, 21, G[1]); f.pts(G[0], (10, 25), (11, 25)); f.pts(G[3], (20, 25), (21, 25))
    f.box(12, 22, 19, 24, OD[2]); f.v(12, 22, 24, OD[1]); f.v(19, 22, 24, OD[3])


def casing_end(f):
    """Breech casing between its trunnion cheeks."""
    f.box(12, 15, 19, 21, OD[2])
    f.v(12, 15, 21, OD[0]); f.v(13, 15, 21, OD[1]); f.v(18, 15, 21, OD[3]); f.v(19, 15, 21, OD[4])
    f.h(15, 13, 18, OD[0]); f.h(21, 13, 18, OD[3])
    for x0, hi in ((10, True), (20, False)):
        f.box(x0, 17, x0 + 1, 21, G[2])
        f.v(x0, 17, 21, G[1] if hi else G[2]); f.v(x0 + 1, 18, 21, G[3]); f.pts(G[0] if hi else G[1], (x0, 17))


def seats(f, backs_first):
    """The layer's and trainer's seats either side of the gun."""
    for x0 in (5, 23):
        f.box(x0, 14, x0 + 3, 18, LTH[1])
        f.v(x0, 14, 18, LTH[0]); f.v(x0 + 3, 14, 18, LTH[2]); f.h(14, x0, x0 + 2, LTH[0])
        if backs_first:
            # from in front the seat pan hides the foot of the back rest
            f.h(18, x0, x0 + 3, LTH[0]); f.h(19, x0, x0 + 3, LTH[2]); f.pts(LTH[1], (x0 + 3, 18))
        else:
            f.pts(LTH[2], (x0 + 1, 16), (x0 + 2, 16)); f.h(19, x0, x0 + 3, LTH[2])
        # seat bracket back to the mount
        f.h(20, x0, x0 + 3, G[2]); f.pts(G[1], (x0, 20))
    f.pts(G[2], (9, 21), (8, 21), (22, 21), (23, 21)); f.pts(G[3], (9, 22), (10, 22), (11, 23), (22, 22), (21, 22), (20, 23))


def south(loaded):
    """Muzzle towards the viewer and up: the bore is looked into."""
    f = Frame()
    mount_end(f)
    seats(f, True)
    casing_end(f)
    # feed guide behind the barrel: only the shoulders of the clip show
    f.v(12, 10, 14, G[1]); f.v(19, 10, 14, G[2]); f.pts(G[0], (12, 10))
    clip_rows(f, 13, 14, 11, loaded); clip_rows(f, 17, 18, 11, loaded)
    f.pts(G[3], (15, 11), (16, 11), (15, 10), (16, 10)); f.v(13, 10, 10, G[3]); f.pts(G[3], (14, 10), (17, 10), (18, 10))
    # handwheels on the cheeks
    f.pts(BRZ, (9, 18)); f.pts(BRZ2, (9, 19)); f.pts(BRZ, (22, 18)); f.pts(BRZ2, (22, 19))
    # recuperator casing, then the barrel foreshortened towards us
    f.box(14, 12, 17, 18, G[2]); f.v(14, 12, 18, G[0]); f.v(17, 12, 18, G[3]); f.h(18, 14, 17, G[4])
    f.pts(G[1], (15, 13), (15, 15), (15, 17)); f.pts(G[3], (16, 13), (16, 15), (16, 17))
    f.v(15, 7, 11, G[1]); f.v(16, 7, 11, G[3])
    # flash hider cone, mouth on: bright lip, the dark of the bore
    for x in range(12, 20):
        for y in range(1, 9):
            d = math.hypot(x + 0.5 - 16.0, y + 0.5 - 4.6)
            if d <= 3.3:
                lit = math.hypot(x + 0.5 - 14.4, y + 0.5 - 3.0)
                f.put(x, y, G[0] if lit < 2.2 else G[1] if lit < 4.0 else G[2])
    f.outline()
    for x, y in ((15, 3), (16, 3), (15, 4), (16, 4), (15, 5), (16, 5), (14, 4), (17, 4)):
        f.put(x, y, OUT)
    f.pts(G[4], (14, 5), (17, 5), (15, 6), (16, 6)); f.pts(G[3], (14, 3), (17, 3))
    return f


def north(loaded):
    """From behind the breech: the clip in its guide, the barrel climbing
    away to the flash hider."""
    f = Frame()
    mount_end(f)
    # barrel going up and away, thinner with distance, the cone opening beyond
    f.v(15, 5, 12, G[1]); f.v(16, 5, 12, G[3])
    f.pts(G[1], (15, 4), (14, 4), (14, 3), (15, 3), (13, 3)); f.pts(G[3], (16, 4), (17, 4), (16, 3), (17, 3), (18, 3))
    f.h(2, 13, 15, G[0]); f.h(2, 16, 18, G[2]); f.h(1, 13, 15, G[0]); f.h(1, 16, 18, G[2]); f.pts(G[1], (12, 1), (12, 2)); f.pts(G[3], (19, 1), (19, 2))
    f.box(14, 11, 17, 14, G[2]); f.v(14, 11, 14, G[0]); f.v(17, 11, 14, G[3])
    seats(f, False)
    casing_end(f)
    # breech face: the rear door and its catch
    f.box(14, 17, 17, 20, OD[3]); f.h(17, 14, 17, OD[4]); f.v(14, 17, 20, OD[4])
    f.pts(G[1], (15, 19)); f.pts(G[3], (16, 19))
    # feed guide on top of the breech, the cartridge bases towards us
    f.v(13, 9, 14, G[1]); f.v(18, 9, 14, G[2]); f.pts(G[0], (13, 9), (13, 10)); f.pts(G[1], (18, 9))
    f.h(14, 14, 17, G[3])
    for i in range(4):
        for x in range(14, 18):
            if not loaded:
                f.put(x, 10 + i, G[4])
            else:
                f.put(x, 10 + i, (BRT if x == 14 else BRZ) if x % 2 == 0 else BRZ2 if i % 2 else BRZ)
    if loaded:
        f.pts(BRZ2, (14, 11), (16, 13), (14, 13)); f.pts(BRT, (14, 10), (16, 10), (14, 12), (16, 12))
        f.pts(G[4], (15, 11), (17, 11), (15, 13), (17, 13))
    # handwheels
    f.pts(BRZ, (9, 18)); f.pts(BRZ2, (9, 19)); f.pts(BRZ, (22, 18)); f.pts(BRZ2, (22, 19))
    f.outline()
    return f


def group(loaded):
    east = side(loaded)
    return [south(loaded), north(loaded), east, east.mirrored()]   # S, N, E, W


STATES = {
    'bofors': group(True),
    'bofors_empty': group(False),
}


def write_dmi(path, states, cols=4):
    frames = [fr for g in states.values() for fr in g]
    rows = -(-len(frames) // cols)
    sheet = Image.new('RGBA', (32 * cols, 32 * rows), (0, 0, 0, 0))
    for i, fr in enumerate(frames):
        sheet.paste(fr.image(), (i % cols * 32, i // cols * 32))
    text = '# BEGIN DMI\nversion = 4.0\n\twidth = 32\n\theight = 32\n'
    for name, g in states.items():
        text += 'state = "%s"\n\tdirs = %d\n\tframes = 1\n' % (name, len(g))
    text += '# END DMI\n'
    meta = PngImagePlugin.PngInfo()
    meta.add_text('Description', text, zip=True)
    sheet.save(path, format='PNG', pnginfo=meta)


def write_preview(path, scale=8, cols=4):
    tiles = []
    for g in STATES.values():
        for fr in g:
            tile = Image.new('RGBA', (32, 32), FLOOR + (255,))
            tile.alpha_composite(fr.image())
            tiles.append(tile)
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
    write_dmi(ROOT / 'icons/obj/guns/aa_gun.dmi', STATES)
    if '--preview' in sys.argv[1:-1]:
        write_preview(sys.argv[sys.argv.index('--preview') + 1])


if __name__ == '__main__':
    main()
