"""Hand-placed 32px diving set: the bronze diving bell (open at the bottom,
iron hoops, a lifting ring and a glass port), the wooden-cased two-handled air
pump idle and working (four frames) and the coiled canvas air hose with its
in-hand sprites in four directions. Every pixel is placed by this script from
a fixed palette (Pillow only); no external or generated artwork.

Run with Pillow to reproduce icons/obj/diving_bell.dmi. `--preview <png>`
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

# weathered bell bronze: highlight, light, mid, dark, deep
BRONZE = [(198, 156, 92), (158, 116, 66), (120, 86, 52), (86, 60, 40), (54, 38, 28)]
GLASS = [(214, 240, 248), (128, 190, 214), (62, 112, 140), (34, 62, 84)]
# rubbered canvas hose
HOSE = [(196, 180, 140), (158, 140, 104), (118, 102, 76), (82, 70, 54), (52, 44, 36)]


def diving_bell():
    f = Frame()
    cx = 16.0

    def half(y):
        if y < 10.5:                       # domed crown
            return 8.6 * math.sqrt(max(0.0, 1 - ((10.5 - y) / 5.0) ** 2))
        return 8.6 + (y - 10.5) * 0.23     # flaring skirt

    for y in range(5, 30):
        for x in range(32):
            dx = x + 0.5 - cx
            w = half(min(y + 0.5, 25.0))
            if abs(dx) > w:
                continue
            sag = 3.4 * math.sqrt(max(0.0, 1 - (dx / 12.0) ** 2))   # the round mouth seen from above
            if y + 0.5 > 22.6 + sag + 2.4:
                continue
            t = dx / w
            c = BRONZE[1] if t < -0.72 else BRONZE[0] if t < -0.36 else BRONZE[1] if t < 0.08 else BRONZE[2] if t < 0.55 else BRONZE[3]
            # iron hoops following the curve of the bell
            for band in (11.5, 18.0, 23.2):
                b = band + sag * 0.55
                if b <= y + 0.5 < b + 1.0:
                    c = IRON[1] if t < -0.2 else IRON[2] if t < 0.5 else IRON[3]
                    if x % 4 == 1:
                        c = IRON[0]
            f.put(x, y, c)
    # crown plate and the lifting ring with its shackle
    f.h(6, 14, 17, IRON[2]); f.pts(IRON[1], (14, 6))
    f.ring(16.0, 3.4, 2.9, 2.9, IRON[1], 1.1); f.pts(IRON[0], (14, 2), (15, 1)); f.pts(IRON[3], (17, 4), (18, 3))
    # glass port in a brass ring
    f.ring(12.5, 15.2, 3.0, 3.0, BRASS[1], 1.1); f.pts(BRASS[0], (10, 14), (11, 13)); f.pts(BRASS[3], (14, 16), (13, 17))
    f.box(11, 14, 13, 16, GLASS[2]); f.pts(GLASS[0], (11, 14)); f.pts(GLASS[1], (12, 14), (11, 15)); f.pts(GLASS[3], (13, 16))
    # air inlet cock on the shoulder
    f.pts(BRASS[1], (21, 9), (22, 8)); f.pts(BRASS[3], (22, 9), (23, 8))
    f.outline()
    # shadow under the rim: the open mouth
    for x in range(8, 24):
        dx = x + 0.5 - cx
        y = int(22.6 + 3.4 * math.sqrt(max(0.0, 1 - (dx / 12.0) ** 2)) + 2.4 + 0.5) + 1
        f.put(x, y, OUT, 110)
    return f


def air_pump(k=None):
    f = Frame()
    turn = 0 if k is None else k
    a = math.radians(-40 + 90 * turn)
    ax, ay = 15.5, 19.5
    # far-side crank handle, half a turn out of step, behind the case
    bx, by = ax + 2 - 5.2 * math.cos(a), ay - 4 - 5.2 * math.sin(a)
    f.line(ax + 2, ay - 4, bx, by, IRON[2])
    f.box(int(bx) - 1, int(by) - 1, int(bx), int(by), WOOD[1]); f.put(int(bx) - 1, int(by) - 1, WOOD[0])
    # two brass pump barrels standing in the case, their rods rising in turn
    for i, x0 in enumerate((8, 20)):
        up = (0, 1, 2, 1)[(turn + 2 * i) % 4]
        f.v(x0 + 1, 5 - up, 8, IRON[1]); f.h(4 - up, x0, x0 + 2, IRON[0]); f.put(x0 + 2, 4 - up, IRON[2])
        f.vcyl(x0 - 1, 8, x0 + 3, 12, BRASS); f.h(8, x0 - 1, x0 + 3, BRASS[0]); f.put(x0 + 3, 8, BRASS[2])
    # pressure gauge between them
    f.ring(15.5, 9.5, 2.6, 2.6, BRASS[1], 1.0); f.box(14, 8, 16, 10, WHITE[1]); f.pts(WHITE[0], (14, 8)); f.pts(RED[1], (15, 9), (16, 8))
    f.pts(BRASS[2], (15, 12), (16, 12))
    # the case: lid seen from above, panelled front, feet
    f.box(3, 13, 28, 15, WOOD[1]); f.h(13, 3, 28, WOOD[0]); f.h(15, 3, 28, WOOD[2])
    f.sbox(3, 16, 28, 27, DARKWOOD); f.h(16, 3, 28, DARKWOOD[3])
    f.box(5, 18, 9, 25, DARKWOOD[1]); f.h(25, 5, 9, DARKWOOD[3]); f.v(9, 18, 25, DARKWOOD[3])
    f.box(22, 18, 26, 25, DARKWOOD[1]); f.h(25, 22, 26, DARKWOOD[3]); f.v(26, 18, 25, DARKWOOD[3])
    f.pts(BRASS[1], (4, 17), (27, 17), (4, 26), (27, 26))
    for x0 in (4, 25):
        f.box(x0, 28, x0 + 2, 29, DARKWOOD[3]); f.put(x0, 28, DARKWOOD[1])
    # hose coupling on the right end
    f.box(29, 21, 30, 23, BRASS[1]); f.pts(BRASS[0], (29, 21)); f.pts(BRASS[3], (29, 23), (30, 23)); f.pts(BRASS[2], (31, 22))
    # near flywheel on the front, and its crank handle
    wheel(f, ax, ay, 6.4, math.radians(15 * turn), IRON[1:4], IRON, BRASS, n=6)
    hx, hy = ax + 5.2 * math.cos(a), ay + 5.2 * math.sin(a)
    f.line(ax, ay, hx, hy, IRON[0])
    f.box(int(hx) - 1, int(hy) - 1, int(hx) + 1, int(hy) + 1, WOOD[1])
    f.pts(WOOD[0], (int(hx) - 1, int(hy) - 1), (int(hx), int(hy) - 1)); f.pts(WOOD[3], (int(hx) + 1, int(hy) + 1), (int(hx), int(hy) + 1))
    return f.outline()


def air_hose():
    f = Frame()
    cx, cy = 15.0, 15.5
    # the free end leading away to its brass coupling
    for i in range(9):
        x, y = 22 + i * 0.75, 21 + i * 0.75
        f.put(x, y, HOSE[1]); f.put(x + 1, y, HOSE[2]); f.put(x, y + 1, HOSE[3])
    for y in range(32):
        for x in range(32):
            dx, dy = (x + 0.5 - cx) / 12.0, (y + 0.5 - cy) / 9.0
            rho = math.hypot(dx, dy) * 12.0
            if not 3.6 <= rho <= 12.0:
                continue
            t = ((rho - 3.6) % 2.8) / 2.8          # across one turn of the coil
            lit = dx + dy * 1.2
            i = 3 if t < 0.16 else 1 if t < 0.42 else 2 if t < 0.72 else 3
            if i == 1 and lit < -0.35:
                i = 0
            if lit > 0.6 and i < 4:
                i += 1
            c = HOSE[i]
            ang = math.atan2(dy, dx)
            if i in (1, 2) and int((ang + math.pi) * rho * 0.9) % 3 == 0:
                c = HOSE[i + 1]                    # canvas wrapping
            f.put(x, y, c)
    f.box(27, 27, 29, 29, BRASS[1]); f.pts(BRASS[0], (27, 27), (28, 27)); f.pts(BRASS[3], (29, 29), (28, 29), (29, 28))
    # inner end coupling in the eye of the coil
    f.box(14, 15, 16, 16, BRASS[1]); f.pts(BRASS[0], (14, 15)); f.pts(BRASS[3], (16, 16))
    f.pts(HOSE[2], (13, 16), (12, 17)); f.pts(HOSE[3], (13, 17))
    return f.outline()


HAND_HOSE = ['.oooo..', 'ohllmo.', 'olooldo', 'omoomdo', 'ommddob', '.ooooo.']


def states():
    out = {
        'diving_bell': still(diving_bell()),
        'air_pump': still(air_pump()),
        'air_pump_on': [[air_pump(k)] for k in range(4)],
        'air_hose': still(air_hose()),
    }
    key = {'h': HOSE[0], 'l': HOSE[1], 'm': HOSE[2], 'd': HOSE[3], 'o': OUT, 'b': BRASS[1]}
    out['air_hose_l'], out['air_hose_r'] = hand_states(HAND_HOSE, key)
    return out


if __name__ == '__main__':
    run('icons/obj/diving_bell.dmi', states())
