"""Hand-placed 32px spinning and ginning set: the treadle spinning wheel, the
eight-spindle spinning jenny and the hand-cranked cotton gin, each idle and
working (four frames), plus skeins of cotton, linen and wool yarn and a pile
of ginned cotton lint with their in-hand sprites in four directions. Every
pixel is placed by this script from a fixed palette (Pillow only); no
external or generated artwork.

Run with Pillow to reproduce icons/obj/spinning.dmi. `--preview <png>` also
writes an 8x review sheet (every state, frame and direction, with a 1x strip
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

# yarns: highlight, light, mid, dark, deep
COTTON = [(255, 255, 250), (236, 238, 234), (206, 210, 210), (166, 172, 180), (110, 116, 128)]
LINEN = [(226, 214, 186), (198, 184, 152), (166, 150, 120), (128, 114, 90), (86, 76, 60)]
WOOL = [(248, 240, 218), (228, 216, 188), (198, 184, 154), (160, 144, 116), (108, 96, 76)]
TIE_BLUE = [(96, 128, 176), (62, 86, 130)]
TIE_BROWN = [(150, 100, 60), (100, 64, 38)]
TIE_RED = [(180, 72, 60), (126, 44, 40)]
FLUFF_OUT = (92, 98, 112)


# ---------------------------------------------------------- spinning wheel

def spinning_wheel(k=None):
    f = Frame()
    turn = 0 if k is None else k
    # distaff with its tuft of fibre, and the thread drawn down to the flyer
    f.v(2, 8, 21, WOOD[1]); f.v(3, 9, 21, WOOD[3])
    f.ball(3.0, 5.5, 2.6, 3.2, COTTON)
    f.line(4, 9, 7, 14, COTTON[1], 220)
    # bench (the stock) on three legs
    f.sbox(1, 21, 27, 23, WOOD)
    for x0 in (2, 24):
        f.box(x0, 24, x0 + 1, 29, WOOD[2]); f.v(x0, 24, 29, WOOD[1]); f.pts(WOOD[3], (x0 + 1, 29))
    f.box(13, 24, 14, 27, DARKWOOD[2]); f.v(13, 24, 27, DARKWOOD[1])
    # maidens carrying the flyer and bobbin
    for x0 in (6, 10):
        f.v(x0, 13, 20, WOOD[1]); f.v(x0 + 1, 13, 20, WOOD[3]); f.pts(WOOD[0], (x0, 12), (x0 + 1, 12))
    f.box(8, 15, 9, 18, COTTON[1 + turn % 2]); f.h(15, 8, 9, COTTON[0]); f.h(18, 8, 9, COTTON[3])
    f.pts(IRON[1], (8, 14), (9, 19))
    # wheel posts, drive band, then the wheel itself
    f.v(19, 13, 20, DARKWOOD[1]); f.v(21, 13, 20, DARKWOOD[3]); f.v(20, 13, 20, DARKWOOD[2])
    f.line(9, 13, 18, 5, CORD[0], 230)
    f.line(10, 19, 16, 20, CORD[1], 230)
    wheel(f, 20.5, 12.5, 8.6, math.radians(11.25 * turn), DARKWOOD[1:4], WOOD, IRON, n=8)
    # treadle and the footman up to the crank on the axle
    a = math.radians(40 + 90 * turn)
    cx, cy = 20.5 + 2.4 * math.cos(a), 12.5 + 2.4 * math.sin(a)
    lift = (0, 1, 1, 0)[turn % 4]
    f.line(9, 30 - lift, 24, 28 + lift, WOOD[1]); f.line(9, 31 - lift, 24, 29 + lift, WOOD[3])
    f.line(cx, cy, 23, 27 + lift, IRON[3])
    f.put(cx, cy, IRON[0])
    return f.outline(holes=False)


# ---------------------------------------------------------- spinning jenny

def spinning_jenny(k=None):
    f = Frame()
    turn = 0 if k is None else k
    # frame: two end posts, the clasp bar on top, spindle rail, creel rail
    for x0 in (0, 25):
        f.box(x0, 3, x0 + 1, 29, WOOD[2]); f.v(x0, 3, 29, WOOD[1]); f.pts(WOOD[0], (x0, 3)); f.pts(WOOD[3], (x0 + 1, 29))
    f.h(4, 2, 24, WOOD[0]); f.h(5, 2, 24, WOOD[3])
    f.h(15, 2, 24, DARKWOOD[1]); f.h(16, 2, 24, DARKWOOD[3])
    f.h(23, 2, 24, WOOD[1]); f.h(24, 2, 24, WOOD[3])
    f.h(28, 2, 24, DARKWOOD[2])
    # eight upright spindles: iron blade, a cop of yarn, thread up to the clasp
    for i in range(8):
        x = 2 + 3 * i
        f.v(x, 6, 8, COTTON[2], 210)
        f.v(x, 9, 14, IRON[1]); f.v(x + 1, 13, 14, IRON[3])
        hi = 10 + (i + turn) % 2
        for y in range(10, 14):
            f.put(x, y, COTTON[0] if y == hi else COTTON[1])
            f.put(x + 1, y, COTTON[2] if y < 13 else COTTON[3])
        f.put(x + 1, 10, COTTON[1])
    # roving bobbins on the creel below
    for i in range(4):
        x = 3 + 5 * i
        f.box(x, 19, x + 2, 22, WOOL[1]); f.v(x, 19, 22, WOOL[0]); f.v(x + 2, 19, 22, WOOL[3])
        f.pts(DARKWOOD[1], (x + 1, 18)); f.line(x + 1, 17, x + 1, 17, WOOL[2], 200)
    # the hand wheel on the right, with its crank handle
    wheel(f, 25.5, 21.5, 6.2, math.radians(15 * turn), DARKWOOD[1:4], WOOD, IRON, n=6)
    a = math.radians(-50 + 90 * turn)
    hx, hy = 25.5 + 3.4 * math.cos(a), 21.5 + 3.4 * math.sin(a)
    f.line(25, 21, hx, hy, IRON[3])
    f.put(hx, hy, BRASS[0]); f.put(hx + 1, hy, BRASS[2])
    return f.outline(holes=False)


# -------------------------------------------------------------- cotton gin

def cotton_gin(k=None):
    f = Frame()
    turn = 0 if k is None else k
    # ginned lint spilling out at the back, left of the box
    f.ball(4.5, 24.5, 3.4, 2.8, COTTON)
    if turn % 2:
        f.pts(COTTON[1], (2, 21), (6, 21))
    # legs and the box
    for x0 in (7, 23):
        f.box(x0, 27, x0 + 1, 29, DARKWOOD[2]); f.v(x0, 27, 29, DARKWOOD[1])
    f.sbox(6, 14, 25, 26, WOOD)
    f.h(20, 7, 24, WOOD[3]); f.h(21, 7, 24, WOOD[1])
    f.pts(IRON[3], (7, 15), (24, 15), (7, 25), (24, 25))
    # the slot with the saw teeth of the roller
    f.h(17, 8, 16, IRON[4]); f.h(18, 8, 16, IRON[3])
    for x in range(8, 17):
        if (x + turn) % 2 == 0:
            f.put(x, 17, IRON[0])
    # hopper: flared boards, heaped with seed cotton
    for i, y in enumerate(range(9, 14)):
        x0, x1 = 6 + i, 21 - i
        f.h(y, x0, x1, WOOD[2]); f.put(x0, y, WOOD[0]); f.put(x1, y, WOOD[3])
    f.h(9, 6, 21, WOOD[1]); f.put(6, 9, WOOD[0])
    f.ball(10.0, 6.8, 3.6, 2.8, COTTON); f.ball(16.5, 6.4, 4.0, 3.0, COTTON); f.ball(13.0, 5.0, 3.0, 2.4, COTTON)
    f.pts(COTTON[3], (12, 8), (15, 8), (9, 8), (19, 8))
    if turn % 2:
        f.pts(COTTON[2], (11, 4), (17, 5))
    # crank on the front: boss, iron arm, wooden grip
    a = math.radians(-35 + 90 * turn)
    hx, hy = 20.5 + 4.2 * math.cos(a), 21.0 + 4.2 * math.sin(a)
    f.line(20, 21, hx, hy, IRON[1])
    f.pts(IRON[0], (20, 20)); f.pts(IRON[2], (21, 20), (20, 21)); f.pts(IRON[4], (21, 21))
    f.put(hx, hy, WOOD[0]); f.put(hx + 1, hy, DARKWOOD[1]); f.put(hx, hy + 1, DARKWOOD[1]); f.put(hx + 1, hy + 1, DARKWOOD[3])
    return f.outline()


# ------------------------------------------------------------------- items

def skein(ramp, tie, fat=0.0):
    """A hank of yarn twisted on itself, lying on the diagonal, tied in the
    middle with a contrasting thread."""
    f = Frame()
    c45 = math.sqrt(0.5)
    for y in range(32):
        for x in range(32):
            dx, dy = x + 0.5 - 16.0, y + 0.5 - 16.0
            u = (dx - dy) * c45            # along the hank
            v = (dx + dy) * c45            # across it, negative towards the light
            if abs(u) > 11.0:
                continue
            w = 2.2 + fat + (2.6 + fat) * abs(math.cos(u * math.pi / 7.4))
            if abs(u) > 9.0:
                w *= math.sqrt(max(0.0, 1 - ((abs(u) - 9.0) / 2.0) ** 2))
            if abs(v) > w:
                continue
            t = v / max(w, 0.1)
            strand = math.sin(u * 1.5 + v * 1.1 * (1 if int((u + 22.2) // 7.4) % 2 else -1))
            i = 1 if t < -0.3 else 2 if t < 0.45 else 3
            if strand > 0.55:
                i -= 1
            elif strand < -0.6:
                i += 1
            c = ramp[max(0, min(4, i))]
            if abs(u) < 1.0:
                c = tie[0] if t < 0.1 else tie[1]
            f.put(x, y, c)
    return f.outline(FLUFF_OUT if ramp is COTTON else OUT)


def lint():
    """A fluffy pile of clean ginned cotton."""
    f = Frame()
    for cx, cy, rx, ry in ((9.5, 21.0, 5.2, 4.2), (21.5, 21.5, 5.6, 4.0), (15.5, 22.5, 6.0, 4.0),
                           (12.5, 16.0, 4.6, 3.8), (19.0, 15.5, 4.8, 3.8), (16.0, 12.0, 3.8, 3.0)):
        f.ball(cx, cy, rx, ry, COTTON)
    f.pts(COTTON[3], (13, 20), (14, 21), (18, 20), (19, 19), (16, 16), (10, 18), (22, 18), (15, 25), (20, 25), (9, 24))
    f.pts(COTTON[2], (12, 21), (17, 21), (15, 15), (17, 17), (23, 24), (11, 25))
    f.pts(COTTON[0], (15, 10), (11, 14), (18, 13), (8, 19), (20, 19))
    return f.outline(FLUFF_OUT)


HAND_SKEIN = ['...ooo.', '..ohhlo', '.ohltmo', 'ohttmo.', 'olmmo..', '.ooo...']
HAND_LINT = ['..ooo..', '.ohhlo.', 'ohhllmo', 'ohlllmo', 'ollmmmo', '.ooooo.']


def hand_key(ramp, tie=None, out=OUT):
    return {'h': ramp[0], 'l': ramp[1], 'm': ramp[3], 't': tie[0] if tie else ramp[2], 'o': out}


def states():
    out = {}
    for name, draw in (('spinning_wheel', spinning_wheel), ('spinning_jenny', spinning_jenny), ('cotton_gin', cotton_gin)):
        out[name] = still(draw())
        out[name + '_on'] = [[draw(k)] for k in range(4)]
    out['cotton_yarn'] = still(skein(COTTON, TIE_BLUE))
    out['linen_yarn'] = still(skein(LINEN, TIE_BROWN, -0.3))
    out['wool_yarn2'] = still(skein(WOOL, TIE_RED, 0.5))
    out['ginned_cotton'] = still(lint())
    for name, ramp, tie in (('cotton_yarn', COTTON, TIE_BLUE), ('linen_yarn', LINEN, TIE_BROWN), ('wool_yarn2', WOOL, TIE_RED)):
        out[name + '_l'], out[name + '_r'] = hand_states(HAND_SKEIN, hand_key(ramp, tie, FLUFF_OUT if ramp is COTTON else OUT))
    out['ginned_cotton_l'], out['ginned_cotton_r'] = hand_states(HAND_LINT, hand_key(COTTON, None, FLUFF_OUT))
    return out


if __name__ == '__main__':
    run('icons/obj/spinning.dmi', states())
