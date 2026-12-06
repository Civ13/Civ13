"""Original hand-placed 32px art for venom keeping: the snake hook, snake box and frog terrarium.

Every pixel comes from the fixed palette and the coordinates in this file;
there is no external, traced or generated artwork. Released under Civ13's
AGPL-3.0 licence. Run with Pillow from the repository root:

    python3 tests/sprites/create_venom_keeping.py [--check] [--preview sheet.png]

It owns icons/obj/venom_keeping.dmi (8 states, one direction, one frame):

- snake_hook, snake_hook_snake, snake_hook_cobra: the held tool, a wooden pole
  with an iron hook, drawn on the diagonal like the hive tool in
  icons/farming/frame_hives.dmi; the caught animal uses the colours of the
  snake and cobra mobs in icons/mob/animal.dmi.
- snake_box, snake_box_snakes: a low plank box with a wire-mesh lid and a
  latch, in the wood tones of icons/obj/fish_pen.dmi.
- terrarium, terrarium_wet, terrarium_frogs: a glass tank on a wooden base;
  the glass is partly clear, the frogs use the black and yellow of the
  frog_poisonous mob.

--check verifies the committed sheet against this script, --preview writes a
review sheet of the actual sprite pixels (not a gameplay screenshot).
To change the look, edit this script and rerun it; do not hand-edit the DMI.
"""
import sys
from pathlib import Path
from PIL import Image, ImageDraw, PngImagePlugin

ROOT = Path(__file__).resolve().parents[2]
DMI = ROOT / 'icons/obj/venom_keeping.dmi'
S = 32

STATES = ['snake_hook', 'snake_hook_snake', 'snake_hook_cobra', 'snake_box', 'snake_box_snakes',
          'terrarium', 'terrarium_wet', 'terrarium_frogs']

PAL = {
    # wood, from icons/obj/fish_pen.dmi
    'k': '#1e1610', 'w': '#3e2818', 'x': '#5c3c22', 'y': '#7c5430', 'z': '#9c6e42', 'Z': '#ba8c5a',
    # iron, from the hive tool
    'i': '#464c58', 'I': '#68707c', 'm': '#949ca6', 'M': '#c0c6ce', 'N': '#e8ecf0',
    # snake mob
    'o': '#251d0a', 'g': '#004b00', 'G': '#006600', 'h': '#007d00', 'H': '#2a9a1c', 'e': '#ffffcc',
    # cobra mob
    'c': '#5a2800', 'C': '#764a0a', 'd': '#996600', 'D': '#be9100', 'E': '#e0b830', 'r': '#ff4415',
    # poison frog mob: black with yellow
    'b': '#0b0b0b', 'f': '#bb9111', 'F': '#f0c820',
    # box interior and mesh
    'q': '#120d09', 'Q': '#2a2018', 'n': '#5a5e62', 'u': '#8a8e90',
    # terrarium: soil, plants, moss, water
    's': '#33241a', 'S': '#4c3724', 't': '#684c30',
    'l': '#2c4a20', 'L': '#44702c', 'p': '#66943c', 'P': '#94bc5a',
    'a': '#1f5a7a', 'A': '#3f86a8', 'B': '#8cc4dc',
    # glass: clear pane, edge and shine (alpha below)
    '1': '#bed8e6', '2': '#d4e8f0', '3': '#f2fafc', '4': '#7e929c',
}
ALPHA = {'1': 44, '2': 110, '3': 215, '4': 225}


def rgba(c):
    v = PAL[c]
    return (int(v[1:3], 16), int(v[3:5], 16), int(v[5:7], 16), ALPHA.get(c, 255))


class Canvas:
    def __init__(self, ox=0):
        self.im = Image.new('RGBA', (S, S))
        self.p = self.im.load()
        self.ox = ox  # shifts everything drawn through px()

    def px(self, x, y, c):
        x += self.ox
        if 0 <= x < S and 0 <= y < S and c != '.':
            self.p[x, y] = rgba(c)

    def blend(self, x, y, c):
        """Lay a translucent colour over whatever is there (glass over contents)."""
        if not (0 <= x < S and 0 <= y < S):
            return
        r, g, b, a = rgba(c)
        o = self.p[x, y]
        if o[3] == 0:
            self.p[x, y] = (r, g, b, a)
        else:
            t = a / 255.0
            self.p[x, y] = (round(o[0] + (r - o[0]) * t), round(o[1] + (g - o[1]) * t),
                            round(o[2] + (b - o[2]) * t), max(o[3], a))

    def pts(self, c, *pts):
        for x, y in pts:
            self.px(x, y, c)

    def rect(self, c, x0, y0, x1, y1):
        for y in range(y0, y1 + 1):
            for x in range(x0, x1 + 1):
                self.px(x, y, c)

    def line(self, c, x0, y0, x1, y1):
        out = line(x0, y0, x1, y1)
        for x, y in out:
            self.px(x, y, c)
        return out

    def stamp(self, x, y, rows):
        for j, row in enumerate(rows):
            for i, ch in enumerate(row):
                self.px(x + i, y + j, ch)


def line(x0, y0, x1, y1):
    dx, dy = abs(x1 - x0), -abs(y1 - y0)
    sx, sy = (1 if x0 < x1 else -1), (1 if y0 < y1 else -1)
    err = dx + dy
    out = []
    while True:
        out.append((x0, y0))
        if x0 == x1 and y0 == y1:
            return out
        e2 = 2 * err
        if e2 >= dy:
            err += dy
            x0 += sx
        if e2 <= dx:
            err += dx
            y0 += sy


def polyline(pts):
    out = []
    for (x0, y0), (x1, y1) in zip(pts, pts[1:]):
        seg = line(x0, y0, x1, y1)
        out += seg if not out else seg[1:]
    return out


# --------------------------------------------------------------- snake hook
def hook(c):
    # the pole, lit from the upper left, with a dark butt and a bound grip
    path = line(4, 28, 21, 11)
    for k, (x, y) in enumerate(path):
        c.px(x + 1, y, 'w')
        c.px(x, y, 'y')
        c.px(x - 1, y, 'Z' if k % 5 != 3 else 'z')
    c.pts('k', (3, 29), (4, 29), (5, 29), (2, 28))
    c.pts('w', (3, 28),)
    for k in (4, 6):                      # cord grip near the butt
        x, y = path[k]
        c.pts('x', (x - 1, y), (x, y))
        c.px(x + 1, y, 'k')
    # iron ferrule and the hooked rod
    c.pts('I', (21, 10), (22, 10), (23, 10), (22, 11))
    c.pts('M', (21, 9), (22, 9))
    c.pts('i', (23, 9),)
    rod = polyline([(23, 8), (25, 6), (27, 5), (29, 6), (29, 9), (28, 10), (27, 10)])
    for k, (x, y) in enumerate(rod):
        c.px(x, y, 'M')
    c.pts('N', (24, 7), (26, 5), (27, 5))
    c.pts('I', (24, 8), (25, 7), (28, 6), (28, 9), (27, 11), (28, 11))
    c.pts('m', (29, 8), (29, 9), (27, 10))


def serpent(c, pts, cols, head, eye, hood=False, tongue=None):
    """A snake two pixels thick along pts (tail first), outlined like the mobs.

    cols is (outline, shade, body, light); head is the pixel list of the head.
    """
    out, shade, body, light = cols
    path = polyline(pts)
    fat = {}
    n = len(path)
    for k, (x, y) in enumerate(path):
        fat.setdefault((x, y), light if k % 6 in (2, 3) else body)
        if k > 2:                          # the tail tapers to one pixel
            fat.setdefault((x + 1, y), body if k % 6 != 5 else shade)
        if hood and k > n - 6:
            fat.setdefault((x - 1, y), body)
            fat.setdefault((x + 2, y), shade)
    for x, y in head:
        fat[(x, y)] = body
    for (x, y) in list(fat):
        for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            if (x + dx, y + dy) not in fat:
                c.px(x + dx, y + dy, out)
    for (x, y), col in fat.items():
        c.px(x, y, col)
    # belly shading on the lower right of the body
    for (x, y) in fat:
        if (x + 1, y) not in fat and (x - 1, y) in fat and fat[(x, y)] == body:
            c.px(x, y, shade)
    for x, y in head:
        c.px(x, y, body)
    c.px(head[0][0], head[0][1], light)
    c.px(eye[0], eye[1], 'e' if not hood else 'r')
    if tongue:
        c.pts('r', *tongue)


HOOK_SHIFT = -2  # keeps the draped snake inside the tile
GREEN = ('o', 'g', 'G', 'h')
BROWN = ('o', 'C', 'd', 'D')


def snake_hook():
    c = Canvas(HOOK_SHIFT)
    hook(c)
    return c.im


def snake_hook_snake():
    c = Canvas(HOOK_SHIFT)
    hook(c)
    serpent(c, [(30, 20), (29, 18), (30, 16), (30, 13), (28, 11), (28, 8), (27, 6), (25, 5), (23, 6),
                (22, 8), (23, 11), (22, 14), (20, 16), (19, 19), (20, 21)],
            GREEN, head=[(20, 22), (21, 22), (20, 23), (21, 23), (22, 23), (19, 22)], eye=(21, 22),
            tongue=[(23, 24), (24, 25)])
    # the hook shows where the body rides over it
    c.pts('M', (29, 7), (29, 8))
    c.pts('m', (29, 9),)
    return c.im


def snake_hook_cobra():
    c = Canvas(HOOK_SHIFT)
    hook(c)
    serpent(c, [(30, 21), (30, 19), (29, 17), (30, 14), (28, 11), (28, 8), (27, 6), (25, 5), (23, 6),
                (22, 8), (23, 11), (22, 14), (19, 16), (17, 15), (16, 12), (16, 9)],
            BROWN, head=[(16, 7), (17, 7), (16, 8), (17, 8), (15, 7), (15, 6), (16, 6)], eye=(15, 7),
            hood=True, tongue=[(13, 8), (12, 9)])
    c.pts('E', (16, 10), (16, 12))        # pale hood marking
    c.pts('M', (29, 7), (29, 8))
    c.pts('m', (29, 9),)
    return c.im


# ---------------------------------------------------------------- snake box
BOX_X0, BOX_X1 = 4, 27
LID_Y0, LID_Y1 = 10, 19      # the lid seen from above
FRONT_Y0, FRONT_Y1 = 20, 28  # the plank front
MESH = (7, 12, 24, 17)       # x0, y0, x1, y1 of the open mesh


def box_shell(c):
    # lid frame
    c.rect('z', BOX_X0, LID_Y0, BOX_X1, LID_Y1)
    c.rect('Z', BOX_X0 + 1, LID_Y0, BOX_X1 - 1, LID_Y0)
    c.rect('y', BOX_X0, LID_Y1, BOX_X1, LID_Y1)
    c.rect('y', BOX_X1 - 1, LID_Y0 + 1, BOX_X1 - 1, LID_Y1)
    c.pts('y', (BOX_X0 + 2, LID_Y0 + 1), (BOX_X1 - 2, LID_Y1 - 1), (BOX_X0 + 2, LID_Y1 - 1), (BOX_X1 - 2, LID_Y0 + 1))
    # outline of the lid
    c.rect('k', BOX_X0 + 1, LID_Y0 - 1, BOX_X1 - 1, LID_Y0 - 1)
    c.rect('k', BOX_X0 - 1, LID_Y0, BOX_X0 - 1, FRONT_Y1)
    c.rect('k', BOX_X1 + 1, LID_Y0, BOX_X1 + 1, FRONT_Y1)
    c.pts('k', (BOX_X0, LID_Y0), (BOX_X1, LID_Y0))
    # front planks
    c.rect('y', BOX_X0, FRONT_Y0, BOX_X1, FRONT_Y1)
    c.rect('w', BOX_X0, FRONT_Y0, BOX_X1, FRONT_Y0)          # shadow under the lid lip
    c.rect('z', BOX_X0, FRONT_Y0 + 1, BOX_X1, FRONT_Y0 + 2)
    c.rect('x', BOX_X0, FRONT_Y0 + 4, BOX_X1, FRONT_Y0 + 4)  # plank seam
    c.rect('z', BOX_X0, FRONT_Y0 + 5, BOX_X1, FRONT_Y0 + 5)
    c.rect('x', BOX_X0, FRONT_Y1 - 1, BOX_X1, FRONT_Y1 - 1)
    c.rect('w', BOX_X0, FRONT_Y1, BOX_X1, FRONT_Y1)
    c.rect('k', BOX_X0, FRONT_Y1 + 1, BOX_X1, FRONT_Y1 + 1)
    # corner battens with nails
    for x in (BOX_X0, BOX_X1 - 2):
        c.rect('x', x, FRONT_Y0 + 1, x + 2, FRONT_Y1 - 1)
        c.rect('y', x, FRONT_Y0 + 1, x, FRONT_Y1 - 1)
        c.pts('m', (x + 1, FRONT_Y0 + 2), (x + 1, FRONT_Y1 - 2))
    # wood grain
    c.pts('y', (10, 21), (11, 21), (18, 22), (19, 22), (22, 21))
    c.pts('x', (9, 26), (10, 26), (14, 23), (20, 26), (21, 26), (17, 26))
    # dark interior
    x0, y0, x1, y1 = MESH
    c.rect('q', x0, y0, x1, y1)
    c.rect('k', x0 - 1, y0 - 1, x1 + 1, y0 - 1)
    c.rect('k', x0 - 1, y0, x0 - 1, y1)
    c.rect('w', x1 + 1, y0, x1 + 1, y1)
    c.rect('w', x0 - 1, y1 + 1, x1 + 1, y1 + 1)
    c.rect('Q', x0, y1, x1, y1)           # floor catching a little light


def box_mesh(c):
    x0, y0, x1, y1 = MESH
    for y in range(y0, y1 + 1):
        for x in range(x0, x1 + 1):
            if (x + y) % 3 == 0 or (x - y) % 3 == 0:
                bright = (x + y) % 3 == 0 and (x - y) % 3 == 0
                r, g, b, _ = rgba('u' if bright else 'n')
                o = c.p[x, y]
                t = 0.85 if bright else 0.6
                c.p[x, y] = (round(o[0] + (r - o[0]) * t), round(o[1] + (g - o[1]) * t),
                             round(o[2] + (b - o[2]) * t), 255)


def box_latch(c):
    # hasp over the lid edge and a staple on the front
    c.rect('M', 15, 18, 16, 21)
    c.pts('N', (15, 18), (15, 19))
    c.pts('I', (16, 20), (16, 21))
    c.pts('i', (14, 22), (17, 22), (15, 23), (16, 23))
    c.pts('m', (15, 22), (16, 22))
    c.pts('k', (14, 21), (17, 21))


def snake_box():
    c = Canvas()
    box_shell(c)
    box_mesh(c)
    box_latch(c)
    return c.im


def snake_box_snakes():
    c = Canvas()
    box_shell(c)
    # a green coil on the left, a brown one on the right
    c.stamp(8, 12, [
        '.hhhhG..',
        'hHGGGhG.',
        'hG.hhGhG',
        'hGhHehGg',
        'GhGGGGg.',
        '.GGggg..',
    ])
    c.stamp(17, 12, [
        '..DDDd.',
        '.DEdddd',
        'Dd.rDdC',
        'Dd.DDdC',
        'dDddddC',
        '.dCCCC.',
    ])
    box_mesh(c)
    # eyes and highlights stay readable through the wire
    c.pts('e', (12, 15),)
    c.pts('r', (20, 14),)
    box_latch(c)
    return c.im


# ---------------------------------------------------------------- terrarium
TX0, TX1 = 6, 25        # glass walls
TY0, TY1 = 8, 24        # rim to tank floor
GROUND = 20             # top row of the soil


def tank_contents(c, wet):
    # soil bed, heaped a little to the left
    c.rect('S', TX0 + 1, GROUND + 1, TX1 - 1, TY1)
    c.rect('s', TX0 + 1, TY1 - 1, TX1 - 1, TY1)
    c.rect('S', TX0 + 1, GROUND, 14, GROUND)
    c.pts('t', (8, 21), (11, 20), (13, 22), (17, 21), (21, 22), (23, 21), (19, 23), (9, 23))
    c.pts('s', (10, 22), (15, 23), (22, 23), (18, 22))
    # a leaning stick
    stick = c.line('x', 12, 21, 23, 15)
    for k, (x, y) in enumerate(stick):
        c.px(x, y + 1, 'w')
        if k % 3 == 1:
            c.px(x, y, 'z')
    c.pts('x', (20, 16), (20, 15), (19, 14))   # a side twig
    # a broad-leaved plant on the left
    c.line('l', 10, 20, 10, 14)
    c.stamp(7, 11, [
        '..pP.',
        '.LpPp',
        '.LLp.',
        'pL.l.',
        'PpL..',
        'LpL..',
        '.L...',
    ])
    c.stamp(11, 15, ['.pP', 'LpP', 'lL.'])
    if wet:
        # damp moss over the soil and a water dish
        for x in range(TX0 + 1, TX1):
            top = GROUND + (0 if x < 15 else 1)
            c.px(x, top, 'L' if x % 3 else 'p')
            c.px(x, top + 1, 'l' if x % 4 else 'L')
        c.pts('P', (8, 20), (12, 20), (14, 20), (23, 21))
        c.pts('p', (9, 22), (13, 22), (23, 22))
        c.stamp(15, 20, [
            '.tttttt.',
            'tAAABAAt',
            'saAAAAas',
            '.ssssss.',
        ])
        c.pts('3', (19, 21),)


def tank_glass(c, wet):
    # panes: clear glass with diagonal shine
    for y in range(TY0 + 1, TY1 + 1):
        for x in range(TX0 + 1, TX1):
            c.blend(x, y, '1')
    for x0, y0, n, col in ((20, 12, 4, '3'), (22, 13, 3, '2'), (8, 23, 3, '2'), (9, 23, 2, '2')):
        for k in range(n):
            if y0 - k > TY0:
                c.blend(x0 + k, y0 - k, col)
    if wet:
        # condensation beads and a damp line
        for x, y in ((8, 11), (14, 10), (22, 11), (24, 17), (18, 16), (7, 18), (23, 13)):
            c.blend(x, y, '3')
        for x, y in ((8, 12), (14, 11), (22, 12), (24, 18)):
            c.blend(x, y, '2')
    # frame: thin edges, brighter along the rim and left edge
    for y in range(TY0, TY1 + 1):
        c.px(TX0, y, '4')
        c.px(TX1, y, '4')
    for x in range(TX0, TX1 + 1):
        c.px(x, TY0, '4')
    for x in range(TX0 + 1, TX1 - 2):
        c.blend(x, TY0, '3') if x % 7 < 4 else None
    c.pts('3', (TX0, TY0 + 1), (TX0, TY0 + 2), (TX0, TY0 + 3), (TX0, TY0 + 6))


def tank_base(c):
    c.rect('z', TX0 - 1, TY1 + 1, TX1 + 1, TY1 + 4)
    c.rect('Z', TX0 - 1, TY1 + 1, TX1 + 1, TY1 + 1)
    c.rect('y', TX0 - 1, TY1 + 3, TX1 + 1, TY1 + 3)
    c.rect('x', TX0 - 1, TY1 + 4, TX1 + 1, TY1 + 4)
    c.rect('k', TX0 - 1, TY1 + 5, TX1 + 1, TY1 + 5)
    c.rect('k', TX0 - 2, TY1 + 1, TX0 - 2, TY1 + 4)
    c.rect('k', TX1 + 2, TY1 + 1, TX1 + 2, TY1 + 4)
    c.pts('y', (10, 27), (11, 27), (18, 26), (19, 26), (22, 27))
    # little feet
    c.rect('w', TX0, TY1 + 5, TX0 + 2, TY1 + 6)
    c.rect('w', TX1 - 2, TY1 + 5, TX1, TY1 + 6)
    c.pts('k', (TX0 - 1, TY1 + 6), (TX1 + 1, TY1 + 6))


FROG = ['bFFb', 'FbFF', 'b..b']
FROG_SIDE = ['.FF.', 'bFbF', 'b.b.']


def terrarium(wet=False, frogs=False):
    c = Canvas()
    tank_contents(c, wet)
    if frogs:
        c.stamp(8, 18, FROG)
        c.stamp(20, 18, FROG_SIDE)
        c.stamp(17, 16, ['FF.', 'bFb'])     # one climbing the stick
        c.pts('f', (9, 19), (22, 19))
    tank_glass(c, wet)
    if frogs:
        # keep the bright backs crisp under the glass
        c.pts('F', (9, 18), (10, 18), (21, 18), (22, 18), (17, 16), (18, 16))
    tank_base(c)
    return c.im


def build():
    fns = {
        'snake_hook': snake_hook, 'snake_hook_snake': snake_hook_snake, 'snake_hook_cobra': snake_hook_cobra,
        'snake_box': snake_box, 'snake_box_snakes': snake_box_snakes,
        'terrarium': terrarium, 'terrarium_wet': lambda: terrarium(wet=True),
        'terrarium_frogs': lambda: terrarium(wet=True, frogs=True),
    }
    return [(name, fns[name]()) for name in STATES]


def sheet_and_text(states, cols=4):
    sheet = Image.new('RGBA', (cols * S, -(-len(states) // cols) * S))
    lines = ['# BEGIN DMI', 'version = 4.0', '\twidth = 32', '\theight = 32']
    for i, (name, frame) in enumerate(states):
        sheet.paste(frame, ((i % cols) * S, (i // cols) * S))
        lines += ['state = "%s"' % name, '\tdirs = 1', '\tframes = 1']
    return sheet, '\n'.join(lines + ['# END DMI', ''])


def write_dmi(path, states):
    sheet, text = sheet_and_text(states)
    meta = PngImagePlugin.PngInfo()
    meta.add_text('Description', text, zip=True)
    sheet.save(path, format='PNG', pnginfo=meta, optimize=True)


def check(path=DMI, states=None):
    """None when the committed sheet matches this script, else what differs."""
    sheet, text = sheet_and_text(states or build())
    if not Path(path).exists():
        return 'file is missing'
    im = Image.open(path)
    if im.info.get('Description') != text:
        return 'metadata differs'
    if im.size != sheet.size or im.convert('RGBA').tobytes() != sheet.tobytes():
        return 'pixels differ'
    return None


def _dmi_frames(path, wanted):
    """First frame of each wanted state from an existing sheet, for the comparison row."""
    im = Image.open(path)
    text = im.info.get('Description', '')
    im = im.convert('RGBA')
    w = h = 32
    index, found, name = 0, {}, None
    entries = []
    for raw in text.splitlines():
        ln = raw.strip()
        if ln.startswith('width'):
            w = int(ln.split('=')[1])
        elif ln.startswith('height'):
            h = int(ln.split('=')[1])
        elif ln.startswith('state'):
            entries.append([ln.split('=', 1)[1].strip().strip('"'), 1, 1])
        elif ln.startswith('dirs'):
            entries[-1][1] = int(ln.split('=')[1])
        elif ln.startswith('frames'):
            entries[-1][2] = int(ln.split('=')[1])
    cols = im.width // w
    for name, dirs, frames in entries:
        if name in wanted and name not in found:
            found[name] = im.crop((index % cols * w, index // cols * h, index % cols * w + w, index // cols * h + h))
        index += dirs * frames
    return found


def preview(states, out):
    """Review sheet of the actual sprite pixels at 4x and 1x; not a gameplay screenshot."""
    z = 4
    cell_w, cell_h = S * z + 12, S * z + 18
    grass, light, dirt = (96, 128, 72, 255), (222, 220, 208, 255), (112, 88, 62, 255)
    backs = [('on grass', grass), ('on a light floor', light)]
    width = 8 + cell_w * len(states) + 4
    img = Image.new('RGBA', (width, 6 + (22 + cell_h + 6) * len(backs) + 22 + 3 * (S + 6) + 8), (58, 62, 60, 255))
    d = ImageDraw.Draw(img)
    y = 6
    for title, fill in backs:
        d.text((8, y), 'icons/obj/venom_keeping.dmi %s, 4x' % title, fill='white')
        y += 22
        for i, (name, frame) in enumerate(states):
            x = 8 + i * cell_w
            d.text((x, y), name, fill=(235, 235, 220))
            d.rectangle((x, y + 13, x + S * z - 1, y + 13 + S * z - 1), fill=fill)
            img.alpha_composite(frame.resize((S * z, S * z), Image.NEAREST), (x, y + 13))
        y += cell_h + 6
    d.text((8, y), '1x on grass, dirt and a light floor, beside the fish pen, frame hive, hive tool and the mobs',
           fill='white')
    y += 22
    refs = []
    for path, names in (('icons/obj/fish_pen.dmi', ['fish_pen_few']),
                        ('icons/farming/frame_hives.dmi', ['frame_hive', 'hive_tool']),
                        ('icons/mob/animal.dmi', ['snake', 'cobra', 'frog_poisonous'])):
        try:
            got = _dmi_frames(ROOT / path, names)
            refs += [got[n] for n in names if n in got]
        except OSError:
            pass
    row = [f for _, f in states[:3]] + refs[2:3] + refs[3:5] + [f for _, f in states[3:5]] + refs[0:2] \
        + [f for _, f in states[5:]] + refs[5:6]
    for r, fill in enumerate((grass, dirt, light)):
        for i, frame in enumerate(row):
            x, yy = 8 + i * (S + 2), y + r * (S + 6)
            d.rectangle((x, yy, x + S - 1, yy + S - 1), fill=fill)
            img.alpha_composite(frame, (x, yy))
    img.save(out)


if __name__ == '__main__':
    built = build()
    assert [n for n, _ in built] == STATES
    if '--check' in sys.argv:
        problem = check(DMI, built)
        if problem:
            sys.exit('%s is stale: %s; rerun without --check' % (DMI.relative_to(ROOT), problem))
        print('%s matches (%d states)' % (DMI.relative_to(ROOT), len(built)))
    else:
        write_dmi(DMI, built)
    if '--preview' in sys.argv:
        preview(built, sys.argv[sys.argv.index('--preview') + 1])
