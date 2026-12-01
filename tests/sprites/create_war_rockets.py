"""Hand-placed 32px early 19th-century war rockets: the launching frame (a
light iron trough laid up a wooden ladder stand) in four facings, empty and
with a rocket in the trough, and the rocket itself - an iron case on a long
wooden guide stick - as an item with in-hand sprites. The trough points the
way the frame faces, raised to fire in every view. Every pixel is placed by
this script from a fixed palette (Pillow only); no external or generated
artwork.

Run with Pillow to reproduce icons/obj/war_rockets.dmi. `--preview <png>`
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

# blackened rocket case: highlight, light, mid, dark, deep
CASE = [(120, 124, 132), (84, 88, 98), (58, 62, 72), (40, 42, 50), (26, 26, 32)]
STICK = [(222, 190, 136), (186, 148, 96), (140, 106, 64)]
FUSE = (214, 198, 150)


def side(loaded):
    """Facing EAST: the trough climbs to the upper right, its foot on the
    ground at the left, carried on a ladder stand."""
    f = Frame()
    # ladder stand: near pair of legs, the far pair a shade darker
    f.line(22, 11, 16, 29, DARKWOOD[3]); f.line(23, 11, 29, 29, DARKWOOD[3])
    f.line(21, 11, 13, 29, WOOD[1]); f.line(22, 12, 14, 29, WOOD[3])
    f.line(21, 11, 26, 29, WOOD[1]); f.line(22, 12, 27, 29, WOOD[3])
    for y in (17, 23):                                  # rungs
        xa = 21 - (y - 11) * 8 // 18
        xb = 21 + (y - 11) * 5 // 18
        f.h(y, xa + 1, xb, WOOD[2]); f.h(y + 1, xa + 1, xb, DARKWOOD[3])
    f.pts(IRON[2], (13, 30), (14, 30), (26, 30), (27, 30), (16, 30), (29, 30))
    # the trough: bright upper lip, dark belly, a stop at the foot
    for i in range(25):
        x, y = 3 + i, 27 - int(round(i * 0.92))
        f.put(x, y, IRON[0] if i > 16 else IRON[1]); f.put(x, y + 1, IRON[3]); f.put(x + 1, y + 1, IRON[4])
    f.pts(IRON[2], (2, 27), (2, 26), (2, 28)); f.pts(IRON[0], (2, 25))
    f.pts(IRON[1], (20, 13), (21, 13)); f.pts(BRASS[1], (21, 12))        # elevating clamp at the apex
    if loaded:
        for i in range(2, 14):                          # guide stick lying in the trough
            x, y = 3 + i, 27 - int(round(i * 0.92))
            f.put(x, y - 1, STICK[0]); f.put(x, y, STICK[2])
        for i in range(13, 24):                         # the case, banded, to its pointed head
            x, y = 3 + i, 27 - int(round(i * 0.92))
            band = i in (13, 18)
            f.put(x, y - 2, CASE[0] if not band else IRON[0]); f.put(x, y - 1, CASE[1] if not band else IRON[1]); f.put(x, y, CASE[3])
            f.put(x - 1, y - 2, CASE[1])
        f.pts(CASE[1], (27, 3), (28, 2)); f.pts(CASE[0], (27, 2)); f.pts(CASE[3], (28, 3), (27, 4))
        f.pts(FUSE, (14, 17), (13, 18))
    return f.outline()


def stand(f):
    """The ladder stand seen along the trough: two splayed legs and rungs."""
    f.line(14, 7, 6, 29, WOOD[1]); f.line(15, 7, 7, 29, WOOD[3])
    f.line(17, 7, 25, 29, WOOD[1]); f.line(18, 7, 26, 29, WOOD[3])
    for y, x0, x1 in ((13, 13, 19), (19, 11, 21), (25, 9, 23)):
        f.h(y, x0, x1, WOOD[2]); f.h(y + 1, x0, x1, DARKWOOD[3])
    f.pts(IRON[2], (6, 30), (7, 30), (25, 30), (26, 30))


def south(loaded):
    """Trough towards the viewer and up: looked into from the mouth."""
    f = Frame()
    # the foot of the trough resting on the ground beyond the stand
    f.v(15, 20, 26, IRON[3]); f.v(16, 20, 26, IRON[4]); f.pts(IRON[2], (14, 27), (15, 27), (16, 27), (17, 27))
    stand(f)
    # the trough leaning out over the stand, foreshortened, mouth uppermost
    for y in range(5, 19):
        w = 2 if y < 12 else 1
        f.h(y, 16 - w, 15 + w, IRON[4]); f.put(15 - w, y, IRON[0]); f.put(16 + w, y, IRON[2])
    f.h(19, 14, 17, IRON[3])
    f.h(4, 13, 18, IRON[1]); f.pts(IRON[0], (13, 4), (13, 5)); f.pts(BRASS[1], (12, 13), (19, 13))
    if loaded:
        # the rocket head pointing out of the mouth, the stick behind it
        f.v(15, 13, 18, STICK[0]); f.v(16, 13, 18, STICK[2])
        f.box(14, 4, 17, 12, CASE[2]); f.v(14, 4, 12, CASE[0]); f.v(15, 4, 12, CASE[1]); f.v(17, 4, 12, CASE[3])
        f.h(9, 14, 17, IRON[1]); f.put(14, 9, IRON[0])
        f.ball(16.0, 4.5, 2.6, 2.6, CASE); f.pts(CASE[0], (15, 3))
    return f.outline()


def north(loaded):
    """From behind: the foot of the trough nearest, climbing away."""
    f = Frame()
    stand(f)
    for y in range(4, 29):
        w = 2 if y > 17 else 1
        f.h(y, 16 - w, 15 + w, IRON[4]); f.put(15 - w, y, IRON[0]); f.put(16 + w, y, IRON[2])
    f.h(29, 13, 18, IRON[1]); f.pts(IRON[0], (13, 29)); f.h(30, 13, 18, IRON[3])
    f.pts(IRON[1], (15, 3), (16, 3)); f.pts(BRASS[1], (12, 13), (19, 13))
    if loaded:
        f.v(15, 16, 28, STICK[0]); f.v(16, 16, 28, STICK[2])
        f.box(14, 5, 17, 15, CASE[2]); f.v(14, 5, 15, CASE[0]); f.v(15, 5, 15, CASE[1]); f.v(17, 5, 15, CASE[3])
        f.h(15, 14, 17, IRON[1]); f.put(14, 15, IRON[0]); f.h(10, 14, 17, IRON[1]); f.put(14, 10, IRON[0])
        f.pts(CASE[1], (15, 3), (15, 4), (15, 2)); f.pts(CASE[3], (16, 3), (16, 4), (16, 2)); f.pts(CASE[2], (14, 4), (17, 4))
        f.pts(FUSE, (13, 16), (12, 17))
    return f.outline()


def rocket():
    """The rocket: iron case with a pointed head, banded to a long stick."""
    f = Frame()
    for i in range(22):                                 # guide stick
        x, y = 3 + i, 28 - i
        f.put(x, y, STICK[0]); f.put(x + 1, y, STICK[2])
    c45 = math.sqrt(0.5)
    for y in range(32):
        for x in range(32):
            dx, dy = x + 0.5 - 21.5, y + 0.5 - 8.5
            u = (dx - dy) * c45
            v = (dx + dy) * c45
            w = 2.7 if u < 4.5 else 2.7 * max(0.0, 1 - (u - 4.5) / 4.6)
            if u < -6.5 or u > 9.1 or abs(v) > w:
                continue
            c = CASE[0] if v < -1.3 else CASE[1] if v < 0.2 else CASE[2] if v < 1.5 else CASE[3]
            if -6.0 < u < -4.8 or -0.6 < u < 0.6:       # iron bands lashing the stick on
                c = IRON[0] if v < -0.6 else IRON[1] if v < 1.2 else IRON[3]
            f.put(x, y, c)
    f.pts(FUSE, (15, 15), (14, 16), (14, 17), (13, 18))
    return f.outline()


HAND_ROCKET = ['.....ooo', '....ohco', '...ohcdo', '..osooo.', '.oso....', 'oso.....', 'oo......']


def group(loaded):
    east = side(loaded)
    return still(south(loaded), north(loaded), east, east.mirrored())


def states():
    out = {'rocket_frame': group(False), 'rocket_frame_loaded': group(True), 'war_rocket': still(rocket())}
    out['war_rocket_l'], out['war_rocket_r'] = hand_states(HAND_ROCKET, {
        'h': CASE[0], 'c': CASE[1], 'd': CASE[3], 's': STICK[0], 'o': OUT})
    return out


if __name__ == '__main__':
    run('icons/obj/war_rockets.dmi', states())
