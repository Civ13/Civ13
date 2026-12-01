"""Hand-placed 32px military music: the rope-tensioned field drum with its
sling and two sticks, the wooden fife and the brass bugle with its cord, each
with in-hand sprites in four directions. Every pixel is placed by this script
from a fixed palette (Pillow only); no external or generated artwork.

Run with Pillow to reproduce icons/obj/military_music.dmi. `--preview <png>`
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

# painted drum shell, regimental blue
SHELL = [(104, 128, 170), (72, 94, 138), (52, 70, 108), (36, 48, 78), (22, 28, 48)]
HEAD = [(244, 236, 212), (224, 212, 182), (192, 178, 146), (150, 136, 108)]
BUFF = [(232, 220, 190), (198, 184, 150), (150, 136, 106)]
# boxwood fife
BOX = [(226, 190, 122), (196, 154, 88), (158, 116, 60), (114, 80, 40), (70, 46, 24)]
GREEN = [(92, 150, 84), (58, 108, 60), (36, 70, 44)]


def field_drum():
    f = Frame()
    cx = 14.5
    # the sling: a buff strap from the top hoop, looped out to the right
    for x, y in ((23, 13), (24, 13), (25, 14), (26, 15), (27, 16), (28, 17), (28, 18), (28, 19), (28, 20), (27, 21), (26, 22), (25, 23), (24, 23)):
        f.put(x, y, BUFF[0]); f.put(x, y + 1, BUFF[2])
    f.pts(BRASS[1], (23, 14))
    for y in range(4, 29):
        for x in range(32):
            dx = x + 0.5 - cx
            if abs(dx) > 9.5:
                continue
            arc = 3.6 * math.sqrt(max(0.0, 1 - (dx / 9.5) ** 2))
            yy = y + 0.5
            top, bot = 9.0, 22.0
            t = dx / 9.5
            if (yy - top) ** 2 / 3.6 ** 2 + (dx / 9.5) ** 2 <= 1.0 and yy <= top + arc:
                # batter head, with the flesh hoop round it
                inner = (yy - top) ** 2 / 2.6 ** 2 + (dx / 8.3) ** 2
                if inner > 1.0:
                    c = RED[1] if t < 0.2 else RED[2]
                else:
                    c = HEAD[0] if dx + (yy - top) * 2 < -3 else HEAD[1] if dx + (yy - top) * 2 < 5 else HEAD[2]
            elif top <= yy <= bot + arc:
                d_top, d_bot = yy - (top + arc), (bot + arc) - yy
                if d_top < 1.6 or d_bot < 1.8:
                    c = RED[0] if t < -0.5 else RED[1] if t < 0.3 else RED[2] if t < 0.75 else RED[3]
                else:
                    c = SHELL[1] if t < -0.7 else SHELL[0] if t < -0.4 else SHELL[1] if t < 0.1 else SHELL[2] if t < 0.6 else SHELL[3]
                    # rope lacing in a zigzag between the hoops, with leather ears
                    span = (bot - top) - 3.4
                    s = (d_top - 1.6) / span
                    u = (dx + 9.5) / 4.75
                    if (u - 0.5 * s) % 1.0 < 0.22 or (u + 0.5 * s) % 1.0 < 0.22:
                        c = CORD[0] if t < 0.3 else CORD[2]
                    if 0.62 < s < 0.86 and (u + 0.39) % 1.0 > 0.72:
                        c = BUFF[0] if t < 0.3 else BUFF[2]      # leather ears drawing the ropes tight
            else:
                continue
            f.put(x, y, c)
    # two sticks laid across the head
    f.line(5, 5, 21, 10, DARKWOOD[1]); f.line(5, 6, 21, 11, DARKWOOD[4])
    f.line(24, 4, 10, 11, DARKWOOD[1]); f.line(24, 5, 10, 12, DARKWOOD[4])
    f.pts(DARKWOOD[0], (4, 4), (4, 5), (25, 3), (25, 4)); f.pts(DARKWOOD[2], (5, 4), (26, 4))
    return f.outline()


def fife():
    f = Frame()
    for i in range(22):
        x, y = 5 + i, 26 - i
        c0, c1 = BOX[0], BOX[2]
        if i in (0, 1, 20, 21) or i == 6:
            c0, c1 = BRASS[0], BRASS[2]      # ferrules
        f.put(x, y, c0); f.put(x + 1, y, c1); f.put(x + 1, y + 1, BOX[3] if c0 is BOX[0] else BRASS[3])
    for i in (3, 9, 11, 13, 15, 17, 19):     # embouchure, then six finger holes
        f.put(5 + i, 26 - i, OUT)
    return f.outline()


def bugle():
    f = Frame()
    # mouthpiece and leadpipe along the top
    f.h(11, 3, 21, BRASS[0]); f.h(12, 3, 21, BRASS[2])
    f.pts(BRASS[1], (2, 10), (2, 11), (2, 12), (2, 13)); f.pts(BRASS[0], (1, 10), (1, 11)); f.pts(BRASS[3], (1, 12), (1, 13), (3, 13))
    # the coil
    for y in range(32):
        for x in range(32):
            dx, dy = x + 0.5 - 12.5, y + 0.5 - 16.5
            o = (dx / 8.5) ** 2 + (dy / 5.5) ** 2
            i = (dx / 6.3) ** 2 + (dy / 3.3) ** 2
            if o <= 1.0 and i > 1.0:
                lit = dx * 0.5 + dy
                f.put(x, y, BRASS[0] if lit < -3.2 else BRASS[1] if lit < 0.5 else BRASS[2] if lit < 3.4 else BRASS[3])
    # the bell, flaring to the right
    for x in range(19, 30):
        u = (x - 19) / 10.0
        w = 1.0 + 6.2 * u ** 2.2
        for y in range(32):
            dy = y + 0.5 - 12.0
            if abs(dy) <= w:
                t = dy / w
                c = BRASS[1] if t < -0.6 else BRASS[0] if t < -0.15 else BRASS[1] if t < 0.3 else BRASS[2] if t < 0.7 else BRASS[3]
                f.put(x, y, c)
    f.v(30, 5, 18, BRASS[1]); f.v(30, 5, 9, BRASS[0]); f.v(30, 15, 18, BRASS[3])
    f.v(29, 8, 15, BRASS[4]); f.v(28, 10, 13, BRASS[4]); f.pts(BRASS[3], (29, 7), (29, 16))
    # cord wound on the coil, two tassels hanging
    for x, y in ((7, 12), (8, 12), (10, 11), (15, 21), (16, 21), (18, 20), (6, 20), (7, 21)):
        f.put(x, y, GREEN[0]); f.put(x, y + 1, GREEN[2])
    f.v(11, 22, 25, GREEN[1]); f.v(13, 22, 24, GREEN[1])
    f.box(10, 26, 12, 28, GREEN[1]); f.pts(GREEN[0], (10, 26), (11, 26)); f.pts(GREEN[2], (12, 28), (12, 27), (10, 29), (12, 29))
    f.box(13, 25, 14, 27, GREEN[1]); f.pts(GREEN[0], (13, 25)); f.pts(GREEN[2], (14, 27), (14, 28))
    return f.outline()


HAND_DRUM = ['.ooooo.', 'ohhhhho', 'orrrrro', 'obcbcso', 'obcbcso', 'orrrrro', '.ooooo.']
HAND_FIFE = ['.....oo', '....ohy', '...ohmo', '..ohmo.', '.ohmo..', 'oymo...', 'oo.....']
HAND_BUGLE = ['.....ooo', 'ooooohyo', 'ohhhhhyo', 'oyoohmyo', 'oymmmooo', '.oooo...']


def states():
    out = {'field_drum': still(field_drum()), 'fife': still(fife()), 'bugle': still(bugle())}
    out['field_drum_l'], out['field_drum_r'] = hand_states(HAND_DRUM, {
        'h': HEAD[0], 'r': RED[1], 'b': SHELL[1], 's': SHELL[3], 'c': CORD[0], 'o': OUT})
    out['fife_l'], out['fife_r'] = hand_states(HAND_FIFE, {'h': BOX[0], 'm': BOX[2], 'y': BRASS[0], 'o': OUT})
    out['bugle_l'], out['bugle_r'] = hand_states(HAND_BUGLE, {'h': BRASS[0], 'y': BRASS[1], 'm': BRASS[3], 'o': OUT})
    return out


if __name__ == '__main__':
    run('icons/obj/military_music.dmi', states())
