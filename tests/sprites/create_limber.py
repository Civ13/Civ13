"""Hand-placed 32px artillery limber: a two-wheeled ammunition chest cart with
its draught pole, in four facings (the pole points the way it faces), plain
and with a gun trail's lunette dropped over the pintle hook at the rear.
Every pixel is placed by this script from a fixed palette (Pillow only); no
external or generated artwork.

Run with Pillow to reproduce icons/obj/limber.dmi. `--preview <png>` also
writes an 8x review sheet (every state and direction, with a 1x strip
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
TYRE = [IRON[1], IRON[2], IRON[4]]


def side(hooked):
    """Facing EAST: pole to the right, pintle hook at the rear on the left."""
    f = Frame()
    # the gun's trail coming in from behind, its lunette over the hook
    if hooked:
        f.h(21, 0, 3, DARKWOOD[1]); f.h(22, 0, 3, DARKWOOD[3]); f.h(20, 0, 2, DARKWOOD[0])
    # pole and splinter bar
    f.h(20, 18, 31, WOOD[1]); f.h(21, 18, 31, WOOD[3]); f.pts(IRON[1], (30, 20), (31, 20)); f.pts(IRON[3], (30, 21), (31, 21))
    f.pts(WOOD[0], (22, 19), (23, 19)); f.pts(IRON[2], (22, 22), (23, 22))
    # axle bed and the chest with its lid, straps and handle
    f.h(19, 6, 21, OD[3]); f.h(18, 6, 21, OD[2])
    f.sbox(6, 9, 21, 17, OD)
    f.h(8, 5, 22, OD[0]); f.h(9, 5, 22, OD[1]); f.h(10, 6, 21, OD[3])
    for x in (9, 18):
        f.v(x, 8, 17, IRON[2]); f.put(x, 8, IRON[0])
    f.pts(BRASS[1], (13, 12), (14, 12)); f.pts(BRASS[3], (13, 13), (14, 13))
    # pintle hook
    f.pts(IRON[1], (5, 19), (4, 19), (3, 20), (3, 21)); f.pts(IRON[3], (4, 22), (5, 22), (5, 20))
    if hooked:
        f.pts(IRON[0], (2, 19), (3, 19), (4, 20)); f.pts(BRASS[0], (4, 18)); f.pts(BRASS[2], (5, 18))
        f.pts(IRON[1], (2, 22), (3, 23), (4, 23)); f.pts(IRON[0], (2, 20))
    wheel(f, 13.5, 21.5, 8.6, math.radians(22.5), TYRE, WOOD, IRON, n=8)
    return f.outline(holes=False)


def chest_end(f, front):
    f.h(20, 6, 25, OD[2]); f.h(21, 6, 25, OD[4])                     # axle
    f.sbox(8, 10, 23, 19, OD)
    f.box(7, 7, 24, 9, OD[1]); f.h(7, 7, 24, OD[0]); f.h(10, 8, 23, OD[3])
    for x in (11, 20):
        f.v(x, 7, 19, IRON[2]); f.put(x, 7, IRON[0])
    if front:
        f.pts(BRASS[1], (15, 13), (16, 13)); f.pts(BRASS[3], (15, 14), (16, 14))
    else:
        f.box(14, 12, 17, 13, IRON[2]); f.pts(IRON[0], (14, 12)); f.pts(BRASS[1], (15, 14), (16, 14))
    for x0 in (3, 26):
        wheel_end(f, x0, 11, 30, TYRE, WOOD)


def south(hooked):
    """Pole towards the viewer; the hook is behind the chest."""
    f = Frame()
    if hooked:
        # the trail and its lunette seen over the lid, behind the chest
        f.box(14, 1, 17, 5, DARKWOOD[2]); f.v(14, 1, 5, DARKWOOD[0]); f.v(17, 1, 5, DARKWOOD[3])
        f.pts(IRON[0], (14, 6), (15, 5)); f.pts(IRON[1], (16, 5), (17, 6)); f.pts(BRASS[0], (15, 6)); f.pts(BRASS[2], (16, 6))
    chest_end(f, True)
    # splinter bar and the pole coming forward
    f.h(22, 9, 22, WOOD[1]); f.h(23, 9, 22, WOOD[3]); f.pts(IRON[1], (9, 22), (22, 22))
    f.v(15, 22, 31, WOOD[0]); f.v(16, 22, 31, WOOD[2]); f.pts(IRON[1], (15, 30), (15, 31)); f.pts(IRON[3], (16, 30), (16, 31))
    return f.outline()


def north(hooked):
    """Pole away from the viewer; the hook is on the near side."""
    f = Frame()
    f.v(15, 0, 6, WOOD[1]); f.v(16, 0, 6, WOOD[3]); f.pts(IRON[1], (15, 0)); f.pts(IRON[3], (16, 0))
    f.h(5, 11, 20, WOOD[2]); f.pts(WOOD[1], (11, 5), (12, 5))
    chest_end(f, False)
    # pintle hook under the chest
    f.pts(IRON[1], (15, 22), (15, 23), (14, 24)); f.pts(IRON[3], (16, 22), (16, 23), (17, 24), (15, 25), (16, 25))
    if hooked:
        f.box(14, 27, 17, 31, DARKWOOD[2]); f.v(14, 27, 31, DARKWOOD[0]); f.v(17, 27, 31, DARKWOOD[3])
        f.pts(IRON[0], (13, 23), (13, 24), (14, 22), (14, 26), (13, 25)); f.pts(IRON[1], (18, 23), (18, 24), (18, 25), (17, 22), (17, 26), (15, 26), (16, 26))
        f.pts(BRASS[0], (15, 22)); f.pts(BRASS[2], (16, 22))
    return f.outline()


def group(hooked):
    east = side(hooked)
    return still(south(hooked), north(hooked), east, east.mirrored())


def states():
    return {'limber': group(False), 'limber_hooked': group(True)}


if __name__ == '__main__':
    run('icons/obj/limber.dmi', states())
