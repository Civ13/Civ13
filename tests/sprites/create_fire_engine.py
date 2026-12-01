"""Hand-placed 32px 19th-century steam fire engine - a red-and-brass upright
boiler with its smokestack, pump cylinders with a brass air dome, a driver's
seat and four wheels - in four facings, cold and working (four frames: smoke
at the stack, the pump rod and flywheel moving, the firebox glowing), plus a
cast-iron street hydrant, capped and open with a hose coupled on. Every pixel
is placed by this script from a fixed palette (Pillow only); no external or
generated artwork.

Run with Pillow to reproduce icons/obj/fire_engine.dmi. `--preview <png>`
also writes an 8x review sheet (every state, frame and direction, with a 1x
strip underneath). Released under Civ13 AGPL-3.0.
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

TYRE = [IRON[1], IRON[2], IRON[4]]
SPOKE = [(222, 176, 96), (188, 138, 66), (140, 98, 44)]            # varnished yellow wheels
LEATHER = [(120, 84, 58), (88, 60, 42), (60, 40, 30)]
SMOKE = [(214, 214, 212), (176, 176, 178), (138, 138, 144)]
GLOW = [(255, 214, 110), (240, 142, 50), (190, 78, 30)]
CANVAS = [(238, 230, 204), (204, 194, 164), (158, 148, 122), (100, 92, 76)]
# smoke per frame, as offsets from the stack mouth: it rises and drifts off
PUFFS = [
    ((0, 0), (1, 0), (0, -1), (1, -1)),
    ((0, 0), (1, 0), (1, -1), (2, -1), (1, -2), (2, -2), (3, -2)),
    ((0, 0), (0, -1), (2, -2), (3, -2), (4, -2), (2, -3), (3, -3), (4, -3), (5, -3)),
    ((0, 0), (1, 0), (1, -1), (4, -3), (5, -3), (6, -3), (5, -2), (6, -2)),
]


def smoke(f, x, y, k):
    """Smoke leaving the stack mouth at x, y in frame k."""
    cells = set(PUFFS[k])
    for dx, dy in PUFFS[k]:
        under = (dx, dy + 1) not in cells or (dx + 1, dy) not in cells
        f.put(x + dx, y + dy, SMOKE[1] if under else SMOKE[0], 250 if dx < 4 else 215)


def boiler(f, x0, x1, y0, y1):
    """The upright boiler: red lagging between brass bands, brass crown."""
    f.vcyl(x0, y0, x1, y1, RED)
    for y in (y0, y0 + (y1 - y0) // 2, y1):
        for x in range(x0, x1 + 1):
            t = (x - x0 + 0.5) / (x1 - x0 + 1)
            f.put(x, y, BRASS[0] if t < 0.4 else BRASS[1] if t < 0.7 else BRASS[3])


def side(k=None):
    """Facing EAST: boiler at the rear on the left, driver's seat in front."""
    f = Frame()
    on = k is not None
    turn = k or 0
    # frame, front footboard and the draw pole
    f.h(21, 3, 29, RED[1]); f.h(22, 3, 29, RED[3]); f.pts(RED[0], (3, 21), (4, 21))
    f.h(21, 29, 31, WOOD[1]); f.h(22, 29, 31, WOOD[3])
    # stack with its flared brass top
    f.vcyl(6, 5, 8, 8, IRON[1:] + [IRON[4]]); f.h(4, 5, 9, BRASS[1]); f.pts(BRASS[0], (5, 4), (6, 4)); f.pts(BRASS[3], (9, 4))
    # boiler, brass crown, firebox door
    boiler(f, 3, 11, 10, 20)
    f.h(9, 4, 10, BRASS[1]); f.pts(BRASS[0], (4, 9), (5, 9)); f.pts(BRASS[3], (10, 9))
    f.box(5, 17, 6, 19, IRON[4]); f.pts(GLOW[turn % 3] if on else IRON[2], (5, 18), (6, 18))
    # pump: two brass cylinders, the air dome above, the rod working between
    f.vcyl(13, 13, 15, 20, BRASS); f.vcyl(17, 13, 19, 20, BRASS)
    f.h(13, 13, 19, BRASS[3]); f.h(20, 13, 19, BRASS[3])
    f.ball(16.0, 8.5, 2.6, 3.2, BRASS); f.pts(BRASS[2], (15, 12), (16, 12))
    up = (0, 1, 2, 1)[turn % 4] if on else 0
    f.v(16, 14, 19, IRON[4]); f.pts(IRON[0], (16, 15 + up), (16, 16 + up))
    # driver's box with the seat on top
    f.sbox(22, 15, 29, 20, RED); f.h(17, 23, 28, BRASS[1]); f.put(23, 17, BRASS[0])
    f.h(13, 23, 28, LEATHER[0]); f.h(14, 23, 28, LEATHER[2]); f.v(22, 10, 14, LEATHER[0]); f.v(23, 11, 12, LEATHER[1])
    # wheels: large behind, small in front
    wheel(f, 8.5, 24.0, 6.6, math.radians(22.5 + 11.25 * 0), TYRE, SPOKE, IRON, n=8)
    wheel(f, 24.5, 25.5, 5.1, math.radians(0), TYRE, SPOKE, IRON, n=6)
    f.outline(holes=False)
    if on:
        smoke(f, 7, 3, turn)
    return f


def south(k=None):
    """From the front: seat and footboard, the boiler and stack behind."""
    f = Frame()
    on = k is not None
    turn = k or 0
    for x0 in (3, 26):
        wheel_end(f, x0, 14, 28, TYRE, SPOKE)
    # stack and boiler rising behind
    f.vcyl(14, 5, 17, 7, IRON[1:] + [IRON[4]]); f.h(4, 13, 18, BRASS[1]); f.pts(BRASS[0], (13, 4), (14, 4)); f.pts(BRASS[3], (18, 4))
    boiler(f, 10, 21, 8, 14)
    # brass air dome and pump heads in front of the boiler
    f.ball(16.0, 12.0, 2.6, 3.0, BRASS)
    up = (0, 1, 2, 1)[turn % 4] if on else 0
    for x0 in (11, 19):
        f.box(x0, 13, x0 + 1, 15, BRASS[1]); f.put(x0, 13 - 0, BRASS[0]); f.put(x0 + 1, 15, BRASS[3])
    f.pts(IRON[1], (11, 12 - up % 2), (20, 12 - (up + 1) % 2))
    # seat back, seat, footboard
    f.box(9, 15, 22, 17, LEATHER[1]); f.h(15, 9, 22, LEATHER[0]); f.h(17, 9, 22, LEATHER[2])
    f.sbox(8, 18, 23, 22, RED); f.h(20, 9, 22, BRASS[1]); f.pts(BRASS[0], (9, 20), (10, 20))
    f.h(23, 6, 25, IRON[2]); f.h(24, 6, 25, IRON[4])                       # axle
    for x0 in (7, 22):
        wheel_end(f, x0, 20, 30, TYRE, SPOKE)
    # lamps and the pole
    for x in (7, 24):
        f.pts(BRASS[0], (x, 16)); f.pts(GLOW[0] if on else WHITE[1], (x, 17)); f.pts(BRASS[2], (x, 18))
    f.v(15, 23, 31, WOOD[0]); f.v(16, 23, 31, WOOD[2])
    f.outline()
    if on:
        smoke(f, 15, 3, turn)
    return f


def north(k=None):
    """From behind: the boiler with its firebox door, gauge and stoker's step."""
    f = Frame()
    on = k is not None
    turn = k or 0
    for x0 in (4, 25):
        wheel_end(f, x0, 14, 30, TYRE, SPOKE)
    f.vcyl(14, 5, 17, 8, IRON[1:] + [IRON[4]]); f.h(4, 13, 18, BRASS[1]); f.pts(BRASS[0], (13, 4), (14, 4)); f.pts(BRASS[3], (18, 4))
    f.h(9, 10, 21, BRASS[1]); f.pts(BRASS[0], (10, 9), (11, 9), (12, 9)); f.pts(BRASS[3], (20, 9), (21, 9))
    boiler(f, 9, 22, 10, 24)
    # firebox door, pressure gauge, water glass
    f.box(13, 19, 18, 22, IRON[3]); f.h(19, 13, 18, IRON[1]); f.v(13, 19, 22, IRON[1]); f.h(23, 13, 18, IRON[4])
    glow = GLOW[turn % 3] if on else IRON[4]
    f.h(21, 14, 17, glow); f.pts(BRASS[1], (18, 20))
    f.box(12, 12, 14, 14, WHITE[1]); f.pts(WHITE[0], (12, 12)); f.pts(RED[1] if not on else RED[0], (13, 13) if not on else (13 + turn % 2, 12))
    f.pts(BRASS[1], (11, 13), (15, 13), (13, 11), (13, 15))
    f.v(19, 12, 15, WHITE[2]); f.pts(BRASS[1], (19, 11), (19, 16))
    # frame, stoker's step, axle
    f.h(25, 7, 24, RED[1]); f.h(26, 7, 24, RED[3])
    f.h(27, 11, 20, IRON[1]); f.h(28, 11, 20, IRON[3]); f.pts(IRON[0], (11, 27))
    f.pts(IRON[2], (7, 22), (8, 22), (23, 22), (24, 22))
    f.outline()
    if on:
        smoke(f, 15, 3, turn)
    return f


def hydrant(opened):
    f = Frame()
    # base flange, barrel, bonnet with the operating nut
    f.vcyl(12, 9, 19, 25, RED)
    f.h(26, 10, 21, RED[1]); f.h(27, 10, 21, RED[3]); f.pts(RED[0], (10, 26), (11, 26)); f.h(28, 11, 20, IRON[3])
    f.h(9, 11, 20, RED[1]); f.h(10, 11, 20, RED[3]); f.pts(RED[0], (11, 9), (12, 9), (13, 9))
    for y, x0, x1 in ((8, 12, 19), (7, 12, 19), (6, 13, 18), (5, 14, 17)):
        f.h(y, x0, x1, RED[2]); f.put(x0, y, RED[1]); f.put(x0 + 1, y, RED[0]); f.put(x1, y, RED[3])
    f.box(15, 2, 16, 4, IRON[2]); f.pts(IRON[0], (15, 2)); f.pts(IRON[3], (16, 4))
    f.h(21, 12, 19, RED[3]); f.h(22, 12, 15, RED[1])
    # left outlet, capped
    f.box(9, 13, 11, 16, RED[2]); f.h(13, 9, 11, RED[1]); f.v(8, 13, 16, IRON[2]); f.put(8, 13, IRON[0]); f.v(7, 14, 15, IRON[3])
    # front outlet cap with its nut
    f.ball(15.5, 16.5, 2.6, 2.6, [IRON[0], IRON[1], IRON[2], IRON[3]]); f.pts(IRON[4], (15, 16), (16, 16), (15, 17), (16, 17)); f.pts(IRON[0], (15, 16))
    if not opened:
        f.box(20, 13, 22, 16, RED[2]); f.h(13, 20, 22, RED[1]); f.v(23, 13, 16, IRON[2]); f.put(23, 13, IRON[0]); f.v(24, 14, 15, IRON[3])
    else:
        # right outlet open: brass coupling, flat canvas hose leading away
        f.box(20, 13, 21, 16, RED[2]); f.h(13, 20, 21, RED[1])
        f.box(22, 13, 24, 16, BRASS[1]); f.h(13, 22, 24, BRASS[0]); f.h(16, 22, 24, BRASS[3]); f.v(23, 13, 16, BRASS[2])
        for i, (x, y) in enumerate(((25, 14), (26, 14), (27, 15), (28, 16), (29, 18), (29, 20), (30, 22), (30, 24), (31, 26))):
            f.put(x, y, CANVAS[0]); f.put(x, y + 1, CANVAS[1]); f.put(x, y + 2, CANVAS[2])
            f.put(x, y + 3, CANVAS[3]) if i > 3 else None
        f.v(30, 26, 29, CANVAS[1]); f.v(31, 28, 30, CANVAS[2])
        # the cap hanging on its chain
        f.pts(IRON[1], (20, 18), (20, 20), (21, 22)); f.pts(IRON[3], (20, 19), (21, 21))
        f.box(21, 23, 23, 25, IRON[2]); f.pts(IRON[0], (21, 23)); f.pts(IRON[4], (23, 25)); f.pts(RED[1], (22, 24))
    return f.outline()


def engine(k=None):
    east = side(k)
    return [south(k), north(k), east, east.mirrored()]


def states():
    return {
        'steam_fire_engine': [engine()],
        'steam_fire_engine_on': [engine(k) for k in range(4)],
        'fire_hydrant': still(hydrant(False)),
        'fire_hydrant_open': still(hydrant(True)),
    }


if __name__ == '__main__':
    run('icons/obj/fire_engine.dmi', states())
