"""Hand-placed 32px hand-cranked Gatling gun on its two-wheeled field
carriage, loaded (a gravity-feed stick magazine standing in the hopper) and
empty, in the four facings of the other stationary guns
(icons/obj/guns/aa_gun.dmi): side elevation east and west, from the muzzles
south, from behind the breech north. Also the stick magazine as an item with
in-hand sprites. Every pixel is placed by this script from a fixed palette
(Pillow only); no external or generated artwork.

Run with Pillow to reproduce icons/obj/guns/gatling.dmi. `--preview <png>`
also writes an 8x review sheet (every state and direction, with a 1x strip
underneath). Released under Civ13 AGPL-3.0.
"""
import math
import struct
import sys
import zlib
from pathlib import Path
from PIL import Image, PngImagePlugin

ROOT = Path(__file__).resolve().parents[2]

OUT = (24, 20, 18)
# every ramp runs highlight, light, mid, dark, deep
WOOD = [(206, 164, 108), (170, 126, 76), (134, 94, 54), (98, 66, 38), (62, 40, 24)]
DARKWOOD = [(150, 106, 66), (120, 80, 48), (92, 60, 36), (66, 42, 26), (42, 26, 18)]
IRON = [(150, 156, 164), (112, 118, 128), (80, 86, 96), (54, 58, 68), (32, 34, 42)]
BRASS = [(244, 212, 116), (204, 160, 70), (152, 110, 42), (100, 70, 26), (56, 38, 14)]
RED = [(206, 88, 66), (170, 54, 42), (130, 38, 34), (92, 26, 28), (50, 16, 20)]
WHITE = [(252, 252, 246), (232, 234, 228), (202, 206, 204), (164, 170, 176), (112, 118, 128)]
CORD = [(226, 210, 166), (188, 168, 122), (146, 126, 88), (104, 88, 60), (66, 54, 38)]
GROUNDS = [(94, 132, 62), (120, 124, 112), (120, 96, 66)]   # grass, floor, dirt
DELAY = 2


class Frame:
    def __init__(self):
        self.px = {}

    def put(self, x, y, c, a=255):
        x, y = int(x), int(y)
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

    def sbox(self, x0, y0, x1, y1, r):
        """A box lit from the upper left: light top and left edges, dark
        bottom and right edges."""
        self.box(x0, y0, x1, y1, r[2])
        self.h(y0, x0, x1, r[1]); self.v(x0, y0, y1, r[1])
        self.h(y1, x0 + 1, x1, r[3]); self.v(x1, y0 + 1, y1, r[3])
        self.put(x0, y0, r[0])

    def vcyl(self, x0, y0, x1, y1, r):
        """An upright cylinder: shaded across its width."""
        n = x1 - x0 + 1
        for x in range(x0, x1 + 1):
            t = (x - x0 + 0.5) / n
            c = r[1] if t < 0.18 else r[0] if t < 0.4 else r[1] if t < 0.58 else r[2] if t < 0.8 else r[3]
            self.v(x, y0, y1, c)

    def hcyl(self, x0, y0, x1, y1, r):
        """A lying cylinder: shaded down its height."""
        n = y1 - y0 + 1
        for y in range(y0, y1 + 1):
            t = (y - y0 + 0.5) / n
            c = r[1] if t < 0.18 else r[0] if t < 0.4 else r[1] if t < 0.58 else r[2] if t < 0.8 else r[3]
            self.h(y, x0, x1, c)

    def line(self, x0, y0, x1, y1, c, a=255):
        x0, y0, x1, y1 = int(round(x0)), int(round(y0)), int(round(x1)), int(round(y1))
        dx, dy = abs(x1 - x0), -abs(y1 - y0)
        sx, sy = (1 if x0 < x1 else -1), (1 if y0 < y1 else -1)
        err = dx + dy
        while True:
            self.put(x0, y0, c, a)
            if x0 == x1 and y0 == y1:
                break
            e2 = 2 * err
            if e2 >= dy:
                err += dy; x0 += sx
            if e2 <= dx:
                err += dx; y0 += sy

    def ellipse(self, cx, cy, rx, ry, c, a=255):
        for y in range(32):
            for x in range(32):
                if ((x + 0.5 - cx) / rx) ** 2 + ((y + 0.5 - cy) / ry) ** 2 <= 1.0:
                    self.put(x, y, c, a)

    def ring(self, cx, cy, rx, ry, c, t=1.0):
        for y in range(32):
            for x in range(32):
                dx, dy = x + 0.5 - cx, y + 0.5 - cy
                if (dx / rx) ** 2 + (dy / ry) ** 2 <= 1.0 and (dx / max(rx - t, 0.01)) ** 2 + (dy / max(ry - t, 0.01)) ** 2 > 1.0:
                    self.put(x, y, c)

    def ball(self, cx, cy, rx, ry, r):
        """A rounded lump lit from the upper left."""
        for y in range(32):
            for x in range(32):
                dx, dy = (x + 0.5 - cx) / rx, (y + 0.5 - cy) / ry
                if dx * dx + dy * dy <= 1.0:
                    lit = math.hypot(dx + 0.4, dy + 0.45)
                    self.put(x, y, r[0] if lit < 0.42 else r[1] if lit < 0.85 else r[2] if lit < 1.2 else r[3])

    def rows(self, top, left, art, key):
        """Stamp ASCII art: each character is looked up in key, '.' is clear."""
        for dy, row in enumerate(art):
            for dx, ch in enumerate(row):
                if ch != '.':
                    self.put(left + dx, top + dy, key[ch])

    def stamp(self, other, dx=0, dy=0):
        for (x, y), c in other.px.items():
            self.put(x + dx, y + dy, c[:3], c[3])
        return self

    def copy(self):
        return Frame().stamp(self)

    def outline(self, c=OUT, holes=True):
        """Ring the drawing with the dark outline colour; holes=False
        leaves enclosed gaps (between wheel spokes) clear."""
        outside = None
        if not holes:
            outside = set()
            todo = [(-1, -1)]
            while todo:
                p = todo.pop()
                if p in outside or p in self.px or not (-1 <= p[0] <= 32 and -1 <= p[1] <= 32):
                    continue
                outside.add(p)
                todo.extend(((p[0] - 1, p[1]), (p[0] + 1, p[1]), (p[0], p[1] - 1), (p[0], p[1] + 1)))
        edge = set()
        for (x, y), col in self.px.items():
            if col[3] < 200:
                continue
            for n in ((x - 1, y), (x + 1, y), (x, y - 1), (x, y + 1)):
                if n not in self.px and (outside is None or n in outside):
                    edge.add(n)
        for x, y in edge:
            self.put(x, y, c)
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


def wheel(f, cx, cy, r, ang, tyre, wood, hub, n=8):
    """A spoked wheel seen side-on, turned by ang."""
    step = 2 * math.pi / n
    for y in range(32):
        for x in range(32):
            dx, dy = x + 0.5 - cx, y + 0.5 - cy
            d = math.hypot(dx, dy)
            if d > r:
                continue
            lit = dx + dy < 0
            if d > r - 1.05:
                c = tyre[0] if dx + dy < -r * 0.6 else tyre[1] if dx + dy < r * 0.5 else tyre[2]
            elif d > r - 2.1 and r >= 6:
                c = wood[1] if lit else wood[2]
            elif d <= 1.45:
                c = hub[0] if lit else hub[1]
            else:
                a = (math.atan2(dy, dx) - ang) % step
                a = min(a, step - a)
                if a * d >= 0.56:
                    continue
                c = wood[0] if lit else wood[1]
            f.put(x, y, c)


def wheel_end(f, x0, y0, y1, tyre, wood, w=3):
    """A wheel seen edge-on: the tyre as an upright strip, the hub as a nub."""
    for y in range(y0, y1 + 1):
        t = (y - y0) / max(1, y1 - y0)
        for i in range(w):
            if (y in (y0, y1)) and i in (0, w - 1) and w > 2:
                continue
            c = tyre[0] if (i == 0 and t < 0.5) else tyre[1] if i < w - 1 else tyre[2]
            if t > 0.8 and i > 0:
                c = tyre[2]
            f.put(x0 + i, y, c)
    mid = (y0 + y1) // 2
    f.pts(wood[1], (x0 + w // 2, mid), (x0 + w // 2, mid + 1))


HAND = {'S': (22, 18), 'N': (9, 18), 'E': (19, 19), 'W': (12, 19)}


def hand_states(art, key):
    """In-hand sprites, south north east west, for the left and right hand."""
    left = {}
    for d in 'SNEW':
        f = Frame()
        cx, cy = HAND[d]
        rows = art if d in 'SE' else [row[::-1] for row in art]
        f.rows(cy - len(art) // 2, cx - len(art[0]) // 2, rows, key)
        left[d] = f
    right = {'S': left['S'].mirrored(), 'N': left['N'].mirrored(), 'E': left['W'].mirrored(), 'W': left['E'].mirrored()}
    return [[left[d] for d in 'SNEW']], [[right[d] for d in 'SNEW']]


def still(*dirs):
    """A state with one frame: its directions."""
    return [list(dirs)]


def cells_of(states):
    return [fr for frames in states.values() for dirs in frames for fr in dirs]


def write_dmi(path, states, cols=8):
    """states: name -> frames, each frame a list of directions (DMI order
    south, north, east, west). Icons are stored frame by frame."""
    cells = cells_of(states)
    rows = -(-len(cells) // cols)
    sheet = Image.new('RGBA', (32 * cols, 32 * rows), (0, 0, 0, 0))
    for i, fr in enumerate(cells):
        sheet.paste(fr.image(), (i % cols * 32, i // cols * 32))
    text = '# BEGIN DMI\nversion = 4.0\n\twidth = 32\n\theight = 32\n'
    for name, frames in states.items():
        text += 'state = "%s"\n\tdirs = %d\n\tframes = %d\n' % (name, len(frames[0]), len(frames))
        if len(frames) > 1:
            text += '\tdelay = %s\n' % ','.join([str(DELAY)] * len(frames))
    text += '# END DMI\n'
    meta = PngImagePlugin.PngInfo()
    meta.add_text('Description', text, zip=True)
    Path(path).parent.mkdir(parents=True, exist_ok=True)
    sheet.save(path, format='PNG', pnginfo=meta)


def read_dmi(path):
    """The DMI description text read back from the written file."""
    data = Path(path).read_bytes()
    pos = 8
    while pos < len(data):
        length, kind = struct.unpack('>I4s', data[pos:pos + 8])
        body = data[pos + 8:pos + 8 + length]
        if kind == b'zTXt' and body.startswith(b'Description\x00'):
            return zlib.decompress(body[body.index(0) + 2:]).decode()
        pos += 12 + length
    return ''


def write_preview(path, states, scale=8, cols=8):
    """Every state, frame and direction at 8x on alternating grounds, with
    a 1x strip underneath."""
    tiles = []
    for i, frames in enumerate(states.values()):
        for dirs in frames:
            for fr in dirs:
                tile = Image.new('RGBA', (32, 32), GROUNDS[i % len(GROUNDS)] + (255,))
                tile.alpha_composite(fr.image())
                tiles.append(tile)
    rows = -(-len(tiles) // cols)
    cell = 32 * scale
    per = cell * cols // 32
    strip = 32 * (-(-len(tiles) // per)) + 16
    sheet = Image.new('RGBA', (cell * cols, cell * rows + strip), (30, 32, 36, 255))
    for i, tile in enumerate(tiles):
        sheet.alpha_composite(tile.resize((cell, cell), Image.NEAREST), (i % cols * cell, i // cols * cell))
        sheet.alpha_composite(tile, (i % per * 32, cell * rows + 8 + i // per * 32))
    Path(path).parent.mkdir(parents=True, exist_ok=True)
    sheet.convert('RGB').save(path)


def run(target, states):
    write_dmi(ROOT / target, states)
    print(read_dmi(ROOT / target), end='')
    if '--preview' in sys.argv[1:-1]:
        write_preview(sys.argv[sys.argv.index('--preview') + 1], states)

# painted carriage olive: highlight, light, mid, dark, deep
OD = [(136, 144, 108), (108, 116, 84), (84, 92, 66), (60, 66, 50), (40, 44, 36)]
# dark gun steel
G = [(128, 132, 136), (96, 100, 104), (68, 72, 76), (46, 48, 52), (28, 30, 34)]
TYRE = [IRON[1], IRON[2], IRON[4]]
TIN = [(176, 180, 178), (140, 146, 146), (104, 110, 114), (72, 78, 84), (44, 48, 54)]


def side(loaded):
    """Facing EAST: muzzles to the right, trail down to the left."""
    f = Frame()
    # trail from the axle back to the ground, with its spade and lunette
    f.line(13, 22, 2, 29, OD[1]); f.line(13, 23, 2, 30, OD[3]); f.line(12, 21, 3, 27, OD[0])
    f.pts(IRON[1], (1, 29), (0, 30)); f.pts(IRON[3], (1, 30), (1, 31))
    # trunnion yoke and elevating screw
    f.box(14, 15, 16, 20, OD[2]); f.v(14, 15, 20, OD[1]); f.v(16, 15, 20, OD[3])
    f.v(9, 15, 19, G[1]); f.pts(BRASS[1], (9, 20), (8, 20), (10, 20))
    # six barrels in their frame: bright and dark lines, front and rear plates
    for y, c in ((9, G[1]), (10, G[0]), (11, G[3]), (12, G[1]), (13, G[2]), (14, G[4])):
        f.h(y, 15, 29, c)
    f.v(29, 8, 15, G[1]); f.v(30, 9, 14, G[3]); f.pts(G[0], (29, 8), (29, 9))
    f.v(22, 8, 15, G[2]); f.put(22, 8, G[0])
    # brass breech casing with the crank on the near side
    f.hcyl(6, 8, 15, 15, BRASS); f.v(15, 8, 15, BRASS[3]); f.v(6, 9, 14, BRASS[2]); f.pts(BRASS[3], (6, 8), (6, 15))
    f.pts(BRASS[4], (5, 11), (5, 12)); f.pts(BRASS[2], (4, 11), (4, 12))            # cascabel
    f.pts(G[1], (10, 12), (10, 13), (10, 14), (10, 15), (10, 16)); f.pts(G[0], (10, 11))
    f.pts(WOOD[0], (11, 17), (12, 17)); f.pts(WOOD[3], (11, 18), (12, 18), (10, 17))
    # hopper, and the magazine standing in it
    f.h(7, 11, 14, G[1]); f.pts(G[3], (14, 7))
    if loaded:
        f.box(11, 0, 14, 6, TIN[2]); f.v(11, 0, 6, TIN[0]); f.v(12, 0, 6, TIN[1]); f.v(14, 0, 6, TIN[3])
        f.pts(BRASS[1], (12, 2), (12, 4)); f.pts(BRASS[3], (13, 2), (13, 4)); f.h(0, 11, 14, TIN[1]); f.put(11, 0, TIN[0])
    else:
        f.h(6, 11, 14, G[2]); f.pts(G[4], (12, 6), (13, 6)); f.put(11, 6, G[0])
    wheel(f, 14.5, 23.0, 7.6, math.radians(12), TYRE, WOOD, IRON, n=8)
    return f.outline(holes=False)


def carriage_end(f):
    for x0 in (3, 26):
        wheel_end(f, x0, 14, 30, TYRE, WOOD)
    f.h(22, 6, 25, OD[1]); f.h(23, 6, 25, OD[3])                       # axle
    for x0, lit in ((9, True), (21, False)):                          # yoke cheeks
        f.box(x0, 13, x0 + 1, 21, OD[2]); f.v(x0, 13, 21, OD[1] if lit else OD[2]); f.v(x0 + 1, 13, 21, OD[3]); f.put(x0, 13, OD[0])
    f.h(20, 11, 20, OD[2]); f.h(21, 11, 20, OD[3])


def magazine_end(f, loaded):
    if loaded:
        f.box(14, 0, 17, 7, TIN[2]); f.v(14, 0, 7, TIN[0]); f.v(15, 0, 7, TIN[1]); f.v(17, 0, 7, TIN[3]); f.h(0, 14, 17, TIN[1])
        f.pts(BRASS[1], (15, 2), (15, 4), (15, 6)); f.pts(BRASS[3], (16, 2), (16, 4), (16, 6))
    else:
        f.h(7, 14, 17, G[1]); f.pts(G[4], (15, 7), (16, 7))


def south(loaded):
    """Muzzles towards the viewer: the six bores round the axis."""
    f = Frame()
    carriage_end(f)
    magazine_end(f, loaded)
    # crank on the gun's right, the viewer's left
    f.pts(G[1], (8, 14), (7, 14), (7, 15), (7, 16)); f.pts(WOOD[0], (6, 17), (7, 17)); f.pts(WOOD[3], (6, 18), (7, 18))
    # brass casing behind, the front plate before it
    f.ball(16.0, 14.0, 6.2, 6.2, BRASS)
    f.ball(16.0, 14.5, 5.0, 5.0, [G[0], G[0], G[1], G[2]])
    f.outline()
    for a in range(6):
        x, y = 16.0 + 3.1 * math.cos(math.radians(60 * a + 30)), 14.5 + 3.1 * math.sin(math.radians(60 * a + 30))
        f.put(x, y, OUT)
    f.pts(BRASS[1], (15, 14)); f.pts(BRASS[3], (16, 14), (15, 15), (16, 15))
    return f


def north(loaded):
    """From behind the breech: casing, cascabel, the trail coming back."""
    f = Frame()
    carriage_end(f)
    magazine_end(f, loaded)
    # crank on the gun's right, the viewer's right
    f.pts(G[1], (23, 14), (24, 14), (24, 15), (24, 16)); f.pts(WOOD[0], (24, 17), (25, 17)); f.pts(WOOD[3], (24, 18), (25, 18))
    f.ball(16.0, 14.0, 6.2, 6.2, BRASS)
    f.ring(16.0, 14.0, 4.2, 4.2, BRASS[3], 1.0)
    f.pts(BRASS[4], (15, 13), (16, 13), (15, 14), (16, 14)); f.pts(BRASS[0], (15, 13))
    f.pts(G[1], (13, 9)); f.pts(G[3], (18, 9))                                        # sights
    # trail towards the viewer, widening to the spade, with the lunette
    for y in range(21, 31):
        w = 1 + (y - 21) // 4
        f.h(y, 16 - w, 15 + w, OD[2]); f.put(16 - w, y, OD[0]); f.put(15 + w, y, OD[3])
    f.h(31, 14, 17, IRON[2]); f.pts(IRON[0], (14, 31)); f.pts(IRON[4], (15, 30), (16, 30))
    return f.outline()


def magazine():
    """The stick magazine: a tin box of cartridges, open at the foot."""
    f = Frame()
    ca, sa = math.cos(math.radians(62)), math.sin(math.radians(62))
    for y in range(32):
        for x in range(32):
            dx, dy = x + 0.5 - 16.0, y + 0.5 - 16.0
            u = dx * ca - dy * sa          # up the stick
            v = dx * sa + dy * ca          # across
            if abs(u) > 11.5 or abs(v) > 3.2:
                continue
            c = TIN[0] if v < -2.0 else TIN[1] if v < -0.4 else TIN[2] if v < 1.8 else TIN[3]
            if u < -9.2:                   # brass of the lowest cartridges at the open foot
                c = BRASS[0] if v < -1.2 else BRASS[1] if v < 1.0 else BRASS[3]
            elif u < -8.2 or u > 10.4:
                c = TIN[3] if v < 1.8 else TIN[4]
            elif abs(v) < 0.6 and -7.0 < u < 9.0:
                c = TIN[4] if int(u + 20) % 3 else BRASS[1]     # the follower slot, rounds showing
            f.put(x, y, c)
    return f.outline()


HAND_MAG = ['..ooo', '.ohlo', '.ohmo', 'ohlmo', 'ohmo.', 'obbo.', 'ooo..']


def group(loaded):
    east = side(loaded)
    return still(south(loaded), north(loaded), east, east.mirrored())


def states():
    out = {'gatling': group(True), 'gatling_empty': group(False), 'gatling_mag': still(magazine())}
    out['gatling_mag_l'], out['gatling_mag_r'] = hand_states(HAND_MAG, {
        'h': TIN[0], 'l': TIN[1], 'm': TIN[3], 'b': BRASS[1], 'o': OUT})
    return out


if __name__ == '__main__':
    run('icons/obj/guns/gatling.dmi', states())
