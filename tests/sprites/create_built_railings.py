#!/usr/bin/env python3
"""Draw the player-built balcony and terrace railings in icons/obj/railings_built.dmi.

Forty-two 32x32 states, each with four directions (DMI order SOUTH, NORTH,
EAST, WEST). They are ON_BORDER edge pieces placed like `railing0` in
icons/obj/railing.dmi: the dir is the tile edge the railing runs along.

  SOUTH  seen from the front along the bottom edge, 9-13 rows tall
  NORTH  the same elevation from behind along the top edge, in its own shade,
         with a soft shadow falling into the tile
  EAST / WEST  a narrow strip down the right / left edge seen from above, its
         south end closed by a post drawn at full height

Seven materials:

  wood          planed timber top rail and square balusters
  stone         dressed grey balustrade: coping, plinth and turned balusters
  sandstone     the same form in sandstone tones
  brick         a low red-brick parapet under a stone coping (solid, lower)
  wrought_iron  dark iron bars with spear finials and small pointed scrolls
  steel_pipe    galvanised pipe handrail with a mid rail and flanged posts
  glass         pale half-transparent glass panel in thin steel posts and rail

A railing is drawn from three joining pieces, so a run of tiles reads as one
railing with a post only where it ends or turns:

  <material>_mid      the railing along its edge with no end posts. It runs to
                      both tile edges and its pattern repeats every tile, so it
                      meets the next tile's _mid without a seam.
  <material>_post_a   the end post at end A
  <material>_post_b   the end post at end B

  dir     end A    end B
  SOUTH   east     west
  NORTH   west     east
  EAST    north    south
  WEST    south    north

A post is as wide as the EAST / WEST strip (STRIP) and solid, so the post of a
SOUTH or NORTH railing covers the end of a strip that runs into its corner.
The post at the north end of a strip is only its top, seen from above.

  <material>            _mid with both posts, for a railing standing alone
  <material>_gate       a shut gate between two posts: the leaf stands clear of
                        the posts and the ground, hangs on two dark hinges and
                        closes on a brass latch
  <material>_gate_open  the same posts with the leaf swung in over its own
                        tile along the hinge end

Gate posts are the same posts at the same tile edges, so a _mid butts into
them. The middle of the tile stays clear for the floor and whoever stands on
it. Everything is lit from the top left. The drawing is plain pixel work with
Pillow from fixed palettes; nothing is random, so a rerun writes the same bytes.

  python3 tests/sprites/create_built_railings.py                  write the sheet
  python3 tests/sprites/create_built_railings.py --check          verify the committed sheet
  python3 tests/sprites/create_built_railings.py --preview <png>  also write a review sheet: every
                                                                  material round an L-shaped balcony,
                                                                  joined the way the game joins it
"""
import sys
from pathlib import Path
from PIL import Image, ImageDraw

sys.path.insert(0, str(Path(__file__).resolve().parent))
from create_water_animation import SIZE, write_dmi  # noqa: E402
from create_bollards import noise, option  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
SHEET = ROOT / 'icons/obj/railings_built.dmi'
FLOORS = ROOT / 'icons/turf/floors.dmi'
MATERIALS = ('wood', 'stone', 'sandstone', 'brick', 'wrought_iron', 'steel_pipe', 'glass')
KINDS = ('', '_gate', '_gate_open')
PARTS = ('_mid', '_post_a', '_post_b')
STATES = tuple(m + k for m in MATERIALS for k in KINDS) + tuple(m + p for m in MATERIALS for p in PARTS)
DIRS = ('SOUTH', 'NORTH', 'EAST', 'WEST')  # DMI order for dirs = 4
EDGE = SIZE - 1

# each ramp: outline first, then shade to highlight
WOOD = [(52, 32, 20), (86, 54, 32), (116, 74, 44), (142, 94, 56), (168, 118, 74), (196, 150, 100)]
STONE = [(50, 50, 52), (82, 82, 84), (108, 108, 108), (134, 134, 132), (160, 160, 156), (190, 190, 184)]
SAND = [(92, 70, 40), (138, 110, 68), (168, 140, 90), (194, 166, 112), (214, 190, 138), (236, 218, 172)]
BRICK = [(64, 28, 22), (112, 44, 34), (144, 58, 42), (170, 76, 54), (190, 98, 70), (204, 118, 88)]
MORTAR = (176, 160, 138)
COPING = [(88, 82, 74), (128, 122, 110), (160, 154, 140), (186, 180, 164), (206, 200, 184), (226, 220, 204)]
IRON = [(12, 12, 14), (28, 29, 33), (44, 46, 51), (62, 65, 71), (88, 92, 99), (128, 133, 141)]
STEEL = [(58, 64, 70), (98, 106, 114), (130, 138, 146), (160, 168, 176), (190, 198, 204), (224, 230, 234)]
BRASS = [(108, 82, 26), (214, 180, 82)]
GLASS = (172, 218, 232, 84)
GLASS_EDGE = (120, 172, 192, 150)
GLASS_SHINE = (240, 250, 255, 150)

HEIGHT = {'wood': 12, 'stone': 13, 'sandstone': 13, 'brick': 9, 'wrought_iron': 13, 'steel_pipe': 12,
          'glass': 12}
STRIP = {'wood': 6, 'stone': 7, 'sandstone': 7, 'brick': 7, 'wrought_iron': 4, 'steel_pipe': 4, 'glass': 4}
POST = STRIP   # an end post is as wide as the strip it closes
LEAF = {'wood': 'timber', 'stone': 'iron', 'sandstone': 'iron', 'brick': 'plank', 'wrought_iron': 'iron',
        'steel_pipe': 'pipe', 'glass': 'glass'}
LEAF_STRIP = {'timber': 4, 'plank': 4, 'iron': 3, 'pipe': 3, 'glass': 3}
RAMP = {'wood': WOOD, 'stone': STONE, 'sandstone': SAND, 'brick': BRICK, 'wrought_iron': IRON,
        'steel_pipe': STEEL, 'glass': STEEL}
CAP_ROWS = 3        # how much of the far post shows at the north end of an EAST / WEST strip
OPEN_RUN = 14       # rows of an open leaf's top edge on a SOUTH / NORTH piece
OPEN_WIDTH = 19     # width of an open leaf lying along the north end of an EAST / WEST piece


class Cv:
    """A small RGBA canvas; writes outside it are dropped."""

    def __init__(self, w, h):
        self.w, self.h = w, h
        self.im = Image.new('RGBA', (w, h))
        self.px = self.im.load()

    def put(self, x, y, colour, alpha=255):
        if 0 <= x < self.w and 0 <= y < self.h:
            self.px[x, y] = tuple(colour[:3]) + (colour[3] if len(colour) == 4 else alpha,)

    def row(self, x0, x1, y, colour):
        for x in range(x0, x1 + 1):
            self.put(x, y, colour)

    def col(self, x, y0, y1, colour):
        for y in range(y0, y1 + 1):
            self.put(x, y, colour)

    def clear(self, x, y):
        if 0 <= x < self.w and 0 <= y < self.h:
            self.px[x, y] = (0, 0, 0, 0)

    def stamp(self, other, x, y):
        """Opaque pixels replace, half-transparent ones only land on clear ground."""
        for oy in range(other.h):
            for ox in range(other.w):
                p = other.px[ox, oy]
                tx, ty = x + ox, y + oy
                if p[3] and 0 <= tx < self.w and 0 <= ty < self.h and (p[3] == 255 or not self.px[tx, ty][3]):
                    self.px[tx, ty] = p

    def mirrored(self):
        out = Cv(self.w, self.h)
        out.im = self.im.transpose(Image.FLIP_LEFT_RIGHT)
        out.px = out.im.load()
        return out

    def shaded(self, k):
        out = Cv(self.w, self.h)
        for y in range(self.h):
            for x in range(self.w):
                r, g, b, a = self.px[x, y]
                out.px[x, y] = (int(r * k), int(g * k), int(b * k), a)
        return out


# --- front elevations: 32 wide, HEIGHT tall, row 0 is the top -----------------

def glass_fill(c, x0, x1, y0, y1, seed=0):
    for y in range(y0, y1 + 1):
        for x in range(x0, x1 + 1):
            shine = (x + y + seed) % 16 < 3
            c.put(x, y, GLASS_EDGE if x in (x0, x1) else GLASS_SHINE if shine else GLASS)


def brick_face(c, x0, x1, y0, y1, shift=0):
    """Two-row bricks under one row of mortar, 8px running bond."""
    for y in range(y0, y1 + 1):
        course, r = divmod(y - y0, 3)
        for x in range(x0, x1 + 1):
            if r == 2:
                c.put(x, y, MORTAR if y < y1 else BRICK[0])
            elif (x + shift + 4 * (course % 2)) % 8 == 7:
                c.put(x, y, MORTAR)
            else:
                t = 4 if r == 0 else 3
                if noise((x + shift + 4 * (course % 2)) // 8, course, 3) < 0.3:
                    t -= 1
                c.put(x, y, BRICK[t])


def coping(c, x0, x1, y, open_left=False, open_right=False):
    """A three-row stone coping: lit top, face, and the shadow it throws."""
    for x in range(x0, x1 + 1):
        joint = x % 16 == 15
        c.put(x, y, COPING[3] if joint else COPING[5])
        c.put(x, y + 1, COPING[2] if joint else COPING[3])
        c.put(x, y + 2, COPING[0])
    if not open_left:
        c.put(x0, y + 1, COPING[0])
    if not open_right:
        c.put(x1, y + 1, COPING[0])



def end_post(mat, h):
    """An end post seen from the front: STRIP[mat] wide, h tall and solid."""
    r, w = RAMP[mat], STRIP[mat]
    c = Cv(w, h)
    if mat == 'wood':
        for y in range(h):
            for x, t in enumerate((0, 5, 4, 3, 2, 0)):
                c.put(x, y, r[t if y > 2 else (0, 5, 5, 5, 4, 0)[x]])
        c.row(1, 4, 3, r[1])
        c.row(0, 5, h - 1, r[0])
    elif mat in ('stone', 'sandstone'):
        for y in range(h):
            for x in range(w):
                if y < 3 or y >= h - 3:   # cap and base
                    t = 5 if y == 0 else 0 if y in (2, h - 1) else 4 if x < 4 else 3
                    c.put(x, y, r[0] if x in (0, w - 1) and y else r[t])
                else:
                    c.put(x, y, r[(0, 5, 4, 4, 3, 2, 0)[x]])
        c.row(2, w - 3, h // 2, r[2])
    elif mat == 'brick':
        coping(c, 0, w - 1, 0)
        brick_face(c, 0, w - 1, 3, h - 1, shift=2)
        c.col(0, 3, h - 1, BRICK[0])
        c.col(w - 1, 3, h - 1, BRICK[0])
    elif mat == 'wrought_iron':
        for y in range(h):
            for x, t in enumerate((3, 4, 1, 0)):
                c.put(x, y, r[t])
        for x, t in enumerate((2, 5, 3, 0)):
            c.put(x, 0, r[t])
        c.row(0, 3, 2, r[0])       # a collar under the ball
        c.row(0, 3, h - 1, r[0])
    else:
        for y in range(h):
            c.put(0, y, r[1])
            c.put(1, y, r[5] if y < 2 else r[4])
            c.put(2, y, r[3])
            c.put(3, y, r[0])
        if mat == 'steel_pipe':
            c.row(0, 3, h - 1, r[0])
    return c


def posts(mat):
    """The two end posts of a piece, without anything between them."""
    h, c = HEIGHT[mat], Cv(SIZE, HEIGHT[mat])
    post = end_post(mat, h)
    c.stamp(post, 0, 0)
    c.stamp(post, SIZE - post.w, 0)
    return c


def body(mat):
    """The railing with no end posts, running off both ends of the tile. Every
    pattern repeats in 32 columns, so one tile's body carries on into the next."""
    r, h, c = RAMP[mat], HEIGHT[mat], Cv(SIZE, HEIGHT[mat])
    if mat == 'wood':
        for x in range(SIZE):
            c.put(x, 1, r[5])
            c.put(x, 2, r[3] if noise((x % 32) // 3, 0, 11) < 0.3 else r[4])
            c.put(x, 3, r[0])
            c.put(x, h - 3, r[4])
            c.put(x, h - 2, r[0])
        for x in range(1, SIZE, 4):  # square balusters
            c.col(x, 4, h - 4, r[4])
            c.col(x + 1, 4, h - 4, r[2])
            c.put(x, h - 1, r[1])     # and their feet on the floor
            c.put(x + 1, h - 1, r[0])
    elif mat in ('stone', 'sandstone'):
        for x in range(SIZE):
            joint = x == 15
            c.put(x, 0, r[4] if joint else r[5])
            c.put(x, 1, r[3] if joint else r[4])
            c.put(x, 2, r[0])
            c.put(x, h - 3, r[3] if joint else r[4])
            c.put(x, h - 2, r[2] if joint else r[3])
            c.put(x, h - 1, r[0])
        # turned balusters: abacus, neck, low belly, foot
        shape = ((0, 3), (1, 2), (1, 2), (0, 3), (0, 3), (1, 2), (0, 3))
        for x0 in (2, 10, 18, 26):
            for n, (a, b) in enumerate(shape):
                for x in range(a, b + 1):
                    t = 5 if x == a else 2 if x == b else 4
                    if n in (0, 6):
                        t = (4, 4, 3, 1)[x]
                    c.put(x0 + x, 3 + n, r[t])
    elif mat == 'brick':
        brick_face(c, 0, EDGE, 3, h - 1)
        coping(c, 0, EDGE, 0, True, True)
    elif mat == 'wrought_iron':
        c.row(0, EDGE, 3, r[5])
        c.row(0, EDGE, 4, r[1])
        c.row(0, EDGE, h - 3, r[4])
        c.row(0, EDGE, h - 2, r[1])
        for x in range(1, SIZE, 4):
            c.col(x, 5, h - 4, r[4])
            c.col(x, 1, 2, r[4])  # spear finial
            c.put(x - 1, 1, r[2])
            c.put(x + 1, 1, r[2])
            c.put(x, 0, r[5])
            c.put(x, h - 1, r[2])   # the bar's foot on the floor
            for dx, dy in ((1, 6), (2, 5), (3, 6)):  # pointed scrolls between the bars
                c.put((x + dx) % SIZE, dy, r[4])
                c.put((x + dx) % SIZE, h - 3 - (dy - 3), r[3])
    elif mat == 'steel_pipe':
        for x in range(SIZE):
            c.put(x, 0, r[5])
            c.put(x, 1, r[3])
            c.put(x, 2, r[0])
        c.row(0, EDGE, 6, r[4])
        c.row(0, EDGE, 7, r[0])
        c.col(15, 3, h - 1, r[4])   # a stanchion at the middle of the tile
        c.col(16, 3, h - 1, r[0])
        c.put(15, 6, r[5])
        c.row(14, 17, h - 1, r[0])
    else:  # glass
        glass_fill(c, -1, SIZE, 2, h - 3)
        for x in range(SIZE):
            c.put(x, 0, r[5])
            c.put(x, 1, r[0])
            c.put(x, h - 2, r[3])
            c.put(x, h - 1, r[0])
        c.col(15, 2, h - 3, r[4])   # a mullion between two panes
        c.col(16, 2, h - 3, r[1])
    return c


def face_parts(mat):
    """The front elevation as (mid, east end post, west end post), each a tile wide."""
    h = HEIGHT[mat]
    post = end_post(mat, h)
    east, west = Cv(SIZE, h), Cv(SIZE, h)
    east.stamp(post, SIZE - post.w, 0)
    west.stamp(post, 0, 0)
    return body(mat), east, west


# --- gate leaves ----------------------------------------------------------------

def leaf_front(kind, w, h):
    """A gate leaf seen face on, hinge side at the left."""
    c = Cv(w, h)
    if kind in ('timber', 'plank'):
        r = WOOD
        if kind == 'plank':  # close boarded
            for x in range(w):
                c.col(x, 0, h - 1, r[1] if x % 4 == 3 else r[4] if x % 4 == 0 else r[3])
        else:  # pickets and a brace rising from the hinge foot
            for x in range(5, w - 3, 5):
                c.col(x, 0, h - 1, r[3])
            for x in range(2, w - 2):
                y = h - 3 - (x - 2) * (h - 5) // (w - 5)
                c.put(x, y, r[3])
                c.put(x, y + 1, r[1])
        c.row(0, w - 1, 0, r[5])
        c.row(0, w - 1, 1, r[0] if kind == 'timber' else r[2])
        c.row(0, w - 1, h - 2, r[4])
        c.row(0, w - 1, h - 1, r[0])
        c.col(0, 0, h - 1, r[5])
        c.col(1, 1, h - 2, r[3])
        c.col(w - 2, 1, h - 2, r[4])
        c.col(w - 1, 0, h - 1, r[0])
    elif kind == 'iron':
        r = IRON
        for x in range(3, w - 2, 3):
            c.col(x, 0, h - 1, r[3])
        mid = h // 2
        c.row(0, w - 1, mid, r[4])  # lock rail
        for dx, dy in ((0, -2), (1, -3), (2, -2), (0, 2), (1, 3), (2, 2)):  # a ring over it
            c.put(w // 2 - 1 + dx, mid + dy, r[5])
        c.row(0, w - 1, 0, r[5])
        c.row(0, w - 1, 1, r[1])
        c.row(0, w - 1, h - 1, r[2])
        c.col(0, 0, h - 1, r[4])
        c.col(1, 1, h - 1, r[1])
        c.col(w - 2, 0, h - 1, r[4])
        c.col(w - 1, 0, h - 1, r[1])
    elif kind == 'pipe':
        r = STEEL
        for x in range(2, w - 2):  # brace
            y = h - 3 - (x - 2) * (h - 5) // (w - 5)
            c.put(x, y, r[3])
            c.put(x, y + 1, r[0])
        c.row(0, w - 1, h // 2, r[4])
        c.row(0, w - 1, 0, r[5])
        c.row(0, w - 1, 1, r[0])
        c.row(0, w - 1, h - 2, r[4])
        c.row(0, w - 1, h - 1, r[0])
        c.col(0, 0, h - 1, r[5])
        c.col(1, 1, h - 2, r[0])
        c.col(w - 2, 0, h - 1, r[4])
        c.col(w - 1, 0, h - 1, r[0])
    else:  # glass in a thin steel frame, with a pull handle near the latch
        r = STEEL
        glass_fill(c, 1, w - 2, 1, h - 2, seed=5)
        c.row(0, w - 1, 0, r[5])
        c.row(0, w - 1, h - 1, r[0])
        c.col(0, 0, h - 1, r[4])
        c.col(w - 1, 0, h - 1, r[1])
        c.col(w - 4, 3, h - 4, r[0])
        c.col(w - 5, 3, h - 4, r[5])
    return c


def leaf_side(kind, length, stile=0):
    """A leaf seen from above as a strip; `stile` rows of its near end stand below it."""
    w = LEAF_STRIP[kind]
    c = Cv(w, length + stile)
    for y in range(length):
        if kind in ('timber', 'plank'):
            c.put(0, y, WOOD[5])
            c.put(1, y, WOOD[4])
            c.put(2, y, WOOD[0])
            if kind == 'plank':
                c.put(3, y, WOOD[1] if y % 4 == 3 else WOOD[2])
            elif y % 4 < 2:
                c.put(3, y, WOOD[2])
        elif kind == 'iron':
            c.put(0, y, IRON[5])
            c.put(1, y, IRON[1])
            if y % 3 == 1:
                c.put(2, y, IRON[3])
        elif kind == 'pipe':
            c.put(0, y, STEEL[5])
            c.put(1, y, STEEL[3])
            c.put(2, y, STEEL[0])
        else:
            c.put(0, y, STEEL[5])
            c.put(1, y, GLASS_EDGE)
            c.put(2, y, GLASS_SHINE if y % 7 == 2 else GLASS)
    r = {'timber': WOOD, 'plank': WOOD, 'iron': IRON, 'pipe': STEEL, 'glass': STEEL}[kind]
    for y in range(length, length + stile):  # the end stile, seen at its full height
        c.put(0, y, r[4])
        c.put(1, y, r[3] if kind != 'glass' else r[1])
        if w == 4:
            c.put(2, y, r[0])
    if stile:
        c.row(0, 1 if w == 3 else 2, length + stile - 1, r[0])
    return c


def gate_front(mat, opened):
    h, pw, kind = HEIGHT[mat], POST[mat], LEAF[mat]
    c = posts(mat)
    if opened:  # the leaf swung in over its own tile, along the hinge post
        return c
    x0, x1 = pw + 1, EDGE - pw - 1
    c.stamp(leaf_front(kind, x1 - x0 + 1, h - 3), x0, 1)
    for y in (3, h - 5):  # hinge straps reaching from the post onto the leaf
        c.row(x0 - 2, x0 + 1, y, IRON[1])
        c.put(x0 - 1, y, IRON[4])
    y = h // 2 - 1  # latch
    c.row(x1 - 1, x1 + 2, y, BRASS[1])
    c.row(x1 - 1, x1 + 2, y + 1, BRASS[0])
    return c


# --- EAST / WEST strips: STRIP wide, 32 tall, seen from above --------------------

def run(mat, length, shift=0):
    """The top of the railing along a strip. Every pattern repeats in 32 rows."""
    r, w = RAMP[mat], STRIP[mat]
    c = Cv(w, length)
    for n in range(length):
        y = n + shift
        if mat == 'wood':
            for x, t in enumerate((0, 5, 4, 0)):
                c.put(x, n, r[t])
            if y % 4 < 2:
                c.put(4, n, r[3])
            c.put(5, n, r[1])
        elif mat in ('stone', 'sandstone'):
            joint = y % 16 == 15
            for x, t in enumerate((1, 5, 5, 4, 0)):
                c.put(x, n, r[3] if joint and 0 < x < 4 else r[t])
            if y % 8 < 5:
                c.put(5, n, r[4] if y % 8 == 0 else r[3] if y % 8 < 4 else r[1])
            c.put(6, n, r[2])
        elif mat == 'brick':
            joint = y % 16 == 15
            for x, t in enumerate((0, 5, 4, 0)):
                c.put(x, n, COPING[3] if joint and 0 < x < 3 else COPING[t])
            for x in (4, 5, 6):
                c.put(x, n, MORTAR if y % 4 == 3 else BRICK[(4, 3, 2)[x - 4]])
        elif mat == 'wrought_iron':
            c.put(1, n, r[5])
            c.put(2, n, r[1])
            if y % 4 == 1:
                c.put(3, n, r[3])
                c.put(0, n, r[4])  # spear points standing proud of the rail
        elif mat == 'steel_pipe':
            for x, t in enumerate((5, 3, 0)):
                c.put(x, n, r[t])
            c.put(3, n, r[2])
        else:
            c.put(0, n, r[5])
            c.put(1, n, r[0])
            c.put(2, n, GLASS_EDGE)
            c.put(3, n, GLASS_SHINE if y % 8 == 2 else GLASS)
    return c


def cap_rows(mat):
    return CAP_ROWS + (1 if mat in ('stone', 'sandstone', 'brick') else 0)


def strip_parts(mat):
    """A strip as (mid, north end post, south end post), each STRIP wide and a tile tall.
    The north post is the top of a post seen from above; the south one stands at full height."""
    w = STRIP[mat]
    post = end_post(mat, HEIGHT[mat] - 2)
    north, south = Cv(w, SIZE), Cv(w, SIZE)
    top = cap_rows(mat)
    north.stamp(post, 0, 0)
    for y in range(top, SIZE):
        for x in range(w):
            north.clear(x, y)
    north.row(0, w - 1, top - 1, RAMP[mat][0])   # close the far post
    south.stamp(post, 0, SIZE - post.h)
    return run(mat, SIZE), north, south


def side(mat, kind):
    """One EAST / WEST gate strip, STRIP[mat] wide and a whole tile tall."""
    w, c = STRIP[mat], Cv(STRIP[mat], SIZE)
    _, north, south = strip_parts(mat)
    top = cap_rows(mat)
    length = SIZE - (HEIGHT[mat] - 2) - top
    c.stamp(north, 0, 0)
    if kind == '_gate':
        leaf = leaf_side(LEAF[mat], length - 2)
        x = min(1, w - leaf.w)
        c.stamp(leaf, x, top + 1)
        c.row(x, x + 1, top, IRON[1])  # hinge
        c.put(x, top + 1, IRON[1])
        c.row(x, x + 1, top + length - 1, BRASS[1])  # latch
        c.put(x + 1, top + length - 2, BRASS[0])
    c.stamp(south, 0, 0)
    return c


# --- the four directions --------------------------------------------------------

def shadow(c, y):
    """Two soft rows under whatever stands in row y - 1."""
    for x in range(SIZE):
        if c.px[x, y - 1][3] == 255:
            for dy, alpha in ((0, 70), (1, 34)):
                if not c.px[x, y + dy][3]:
                    c.put(x, y + dy, (0, 0, 0), alpha)


def parts(mat, d):
    """(mid, post at end A, post at end B) of a railing along edge d, as whole tiles."""
    h = HEIGHT[mat]
    out = []
    if d in ('SOUTH', 'NORTH'):
        mid, east, west = face_parts(mat)
        placed = []
        for face in (mid, east, west):   # SOUTH: A is the east end
            c = Cv(SIZE, SIZE)
            if d == 'SOUTH':
                c.stamp(face, 0, SIZE - h)
            else:   # seen from behind: mirrored, so its A is the west end
                c.stamp(face.mirrored().shaded(0.86), 0, 0)
                shadow(c, h)
            placed.append(c)
        if d == 'NORTH':   # one shadow where a post stands on the mid, not two
            for post in placed[1:]:
                for y in (h, h + 1):
                    for x in range(SIZE):
                        if placed[0].px[x, y][3]:
                            post.clear(x, y)
        out = placed
    else:
        mid, north, south = strip_parts(mat)
        x = SIZE - mid.w if d == 'EAST' else 0
        order = (mid, north, south) if d == 'EAST' else (mid, south, north)
        for strip in order:
            c = Cv(SIZE, SIZE)
            c.stamp(strip, x, 0)
            out.append(c)
    return out


def whole(mat, d):
    """A railing standing alone: the mid with both its posts."""
    mid, a, b = parts(mat, d)
    for post in (a, b):
        for y in range(SIZE):
            for x in range(SIZE):
                if post.px[x, y][3] == 255 or (post.px[x, y][3] and not mid.px[x, y][3]):
                    mid.px[x, y] = post.px[x, y]
    return mid


def tile(mat, kind, d):
    if not kind:
        return whole(mat, d).im
    c = Cv(SIZE, SIZE)
    h, pw, lk = HEIGHT[mat], POST[mat], LEAF[mat]
    opened = kind == '_gate_open'
    if d in ('SOUTH', 'NORTH'):
        face = gate_front(mat, opened)
        stile = h - 4
        leaf = leaf_side(lk, OPEN_RUN, stile)
        if d == 'SOUTH':
            c.stamp(face, 0, SIZE - h)
            if opened:
                c.stamp(leaf, pw + 1, EDGE - leaf.h)
                c.row(pw - 1, pw + 1, EDGE - 2, IRON[1])
        else:
            face = face.mirrored().shaded(0.86)
            c.stamp(face, 0, 0)
            if opened:
                c.stamp(leaf.shaded(0.92), EDGE - pw - leaf.w, 2)
                c.row(EDGE - pw - 1, EDGE - pw + 1, 4, IRON[1])
            shadow(c, h)
    else:
        strip = side(mat, kind)
        x = SIZE - strip.w if d == 'EAST' else 0
        if opened:  # the leaf lies along the north end, hinged on the far post
            leaf = leaf_front(lk, OPEN_WIDTH, h - 3)
            if d == 'EAST':
                c.stamp(leaf.mirrored(), x - OPEN_WIDTH, 1)
                c.row(x - 2, x, 3, IRON[1])
            else:
                c.stamp(leaf, strip.w, 1)
                c.row(strip.w - 1, strip.w + 1, 3, IRON[1])
            shadow_rows = h - 2
            for sx in range(SIZE):
                if c.px[sx, shadow_rows - 1][3] == 255:
                    c.put(sx, shadow_rows, (0, 0, 0), 60)
        c.stamp(strip, x, 0)
    return c.im


def build():
    keys = {'dirs': '4', 'frames': '1'}
    states = [(m + k, dict(keys), [tile(m, k, d) for d in DIRS]) for m in MATERIALS for k in KINDS]
    for m in MATERIALS:
        by_dir = [parts(m, d) for d in DIRS]
        for n, part in enumerate(PARTS):
            states.append((m + part, dict(keys), [by_dir[i][n].im for i in range(4)]))
    return states

# --- checks ---------------------------------------------------------------------

def check_drawing(states):
    problems = []
    seen = {}
    by_name = {name: dict(zip(DIRS, ims)) for name, _, ims in states}
    for name, _, ims in states:
        post = '_post_' in name
        if len(ims) != 4 or len({im.tobytes() for im in ims}) != 4:
            problems.append('%s: needs four different directions' % name)
        for d, im in zip(DIRS, ims):
            alpha = im.getchannel('A')
            x0, y0, x1, y1 = alpha.getbbox()
            slack = 1 if name.endswith('_mid') else 0   # a rail may sit a row under the top of its posts
            touch = {'SOUTH': y1 == SIZE, 'NORTH': y0 <= slack, 'EAST': x1 == SIZE, 'WEST': x0 == 0}[d]
            if not touch:
                problems.append('%s %s: does not reach its edge' % (name, d))
            opened = name.endswith('_open')
            reach = {'SOUTH': SIZE - y0, 'NORTH': y1, 'EAST': SIZE - x0, 'WEST': x1}[d]
            limit = 28 if opened else 15 if d in ('SOUTH', 'NORTH') else 8
            if reach > limit:
                problems.append('%s %s: reaches %d px into the tile' % (name, d, reach))
            used = sum(1 for a in alpha.tobytes() if a)
            if used > SIZE * SIZE * 45 // 100:
                problems.append('%s %s: covers %d pixels' % (name, d, used))
            if any(alpha.getpixel((x, y)) for x in range(12, 20) for y in range(15, 18)):
                problems.append('%s %s: the middle of the tile is not clear' % (name, d))
            soft = sum(1 for a in alpha.tobytes() if 0 < a < 255)
            if name.startswith('glass') and not opened and not post and soft < 20:
                problems.append('%s %s: the glass is not translucent' % (name, d))
            key = im.tobytes()
            if key in seen and not post:   # the thin steel posts of pipe and glass may match
                problems.append('%s %s: same pixels as %s' % (name, d, seen[key]))
            seen[key] = '%s %s' % (name, d)
    for m in MATERIALS:
        h, w = HEIGHT[m], STRIP[m]
        mid, a, b = (by_name[m + p] for p in PARTS)
        for d in DIRS:
            x0, y0, x1, y1 = mid[d].getchannel('A').getbbox()
            if (d in ('SOUTH', 'NORTH') and (x0, x1) != (0, SIZE)) or (d in ('EAST', 'WEST') and (y0, y1) != (0, SIZE)):
                problems.append('%s_mid %s: does not run to both ends of the tile' % (m, d))
            joined = mid[d].copy()
            for post in (a[d], b[d]):
                solid = post.getchannel('A').point(lambda v: 255 if v == 255 else 0)
                under = joined.copy()
                joined.alpha_composite(post)
                joined.paste(post, (0, 0), solid)
                if d == 'NORTH':   # the soft shadow of a post lies on clear floor only
                    clear = mid[d].getchannel('A').point(lambda v: 0 if v else 255)
                    keep = Image.composite(joined, under, clear)
                    keep.paste(post, (0, 0), solid)
                    joined = keep
            if joined.tobytes() != by_name[m][d].tobytes():
                problems.append('%s %s: is not its _mid with both posts' % (m, d))
        # where each post stands: (dir, post) -> the corner of the tile
        corners = {('SOUTH', 0): 'se', ('SOUTH', 1): 'sw', ('NORTH', 0): 'nw', ('NORTH', 1): 'ne',
                   ('EAST', 0): 'ne', ('EAST', 1): 'se', ('WEST', 0): 'sw', ('WEST', 1): 'nw'}
        for d in DIRS:
            for n, post in enumerate((a, b)):
                corner = corners[(d, n)]
                x0, y0, x1, y1 = post[d].getchannel('A').getbbox()
                at_x = x1 == SIZE and x0 >= SIZE - w if corner[1] == 'e' else x0 == 0 and x1 <= w
                at_y = y1 == SIZE if corner[0] == 's' else y0 == 0
                if not (at_x and at_y):
                    problems.append('%s %s: a post is not in the %s corner' % (m, d, corner))
        # the post of a SOUTH / NORTH railing covers the end of a strip running into its corner
        for d, post, strip_dir in (('SOUTH', a, 'EAST'), ('SOUTH', b, 'WEST'), ('NORTH', a, 'WEST'),
                                   ('NORTH', b, 'EAST')):
            rows = range(SIZE - h, SIZE) if d == 'SOUTH' else range(h)
            for y in rows:
                for x in range(SIZE):
                    if mid[strip_dir].getpixel((x, y))[3] and post[d].getpixel((x, y))[3] != 255:
                        problems.append('%s %s: its post does not cover the %s strip' % (m, d, strip_dir))
                        break
                else:
                    continue
                break
        for d, post in (('EAST', b), ('WEST', a)):   # the south end post hides the strip under it
            for y in range(SIZE - (h - 2), SIZE):
                if any(mid[d].getpixel((x, y))[3] and post[d].getpixel((x, y))[3] != 255 for x in range(SIZE)):
                    problems.append('%s %s: the strip shows round its south post' % (m, d))
                    break
        for k in ('_gate', '_gate_open'):   # a gate keeps posts at both tile edges for a _mid to butt into
            for d in DIRS:
                x0, y0, x1, y1 = by_name[m + k][d].getchannel('A').getbbox()
                if (d in ('SOUTH', 'NORTH') and (x0, x1) != (0, SIZE)) or (d in ('EAST', 'WEST') and (y0, y1) != (0, SIZE)):
                    problems.append('%s%s %s: its posts are not at the tile edges' % (m, k, d))
    return problems


def check_sheet(path, states):
    path = Path(path)
    if not path.exists():
        return ['%s is missing' % path]
    sheet = Image.open(path)
    text = sheet.info.get('Description', '')
    lines = [line.strip() for line in text.splitlines()]
    names = [line.split('"')[1] for line in lines if line.startswith('state = ')]
    problems = []
    if 'version = 4.0' not in lines:
        problems.append('%s: not a version 4.0 DMI' % path.name)
    if names != list(STATES):
        problems.append('%s lists %s' % (path.name, names))
    if [line for line in lines if line.startswith('dirs')] != ['dirs = 4'] * len(STATES):
        problems.append('%s: every state needs dirs = 4' % path.name)
    if 'width = %d' % SIZE not in lines or 'height = %d' % SIZE not in lines:
        problems.append('%s: not a %dx%d sheet' % (path.name, SIZE, SIZE))
    sheet = sheet.convert('RGBA')
    cols = sheet.width // SIZE
    n = 0
    for name, _, ims in states:
        for d, im in zip(DIRS, ims):
            box = ((n % cols) * SIZE, (n // cols) * SIZE, (n % cols + 1) * SIZE, (n // cols + 1) * SIZE)
            if sheet.crop(box).tobytes() != im.tobytes():
                problems.append('%s %s: committed pixels differ from the drawing' % (name, d))
            n += 1
    return problems


# --- preview --------------------------------------------------------------------

def floor_tile(name):
    """The first frame of a state of the floor sheet."""
    im = Image.open(FLOORS)
    index, found, dirs = 0, None, 1
    for line in im.info['Description'].splitlines():
        line = line.strip()
        if line.startswith('state = '):
            if line.split('"')[1] == name:
                found = index
                break
        elif line.startswith('dirs = '):
            dirs = int(line.split('=')[1])
        elif line.startswith('frames = '):
            index += dirs * int(line.split('=')[1])
    if found is None:
        raise KeyError(name)
    per_row = im.width // SIZE
    x, y = (found % per_row) * SIZE, (found // per_row) * SIZE
    return im.convert('RGBA').crop((x, y, x + SIZE, y + SIZE))


# An L-shaped balcony, one tile of ground round it. '#' is floor.
BALCONY = ('.......',
           '.#####.',
           '.#####.',
           '....##.',
           '....##.',
           '.......')
# end A and end B of a railing: the tile corner it ends at, and the step to the next tile of the run
ENDS = {'SOUTH': (((1, 1), (1, 0)), ((0, 1), (-1, 0))), 'NORTH': (((0, 0), (-1, 0)), ((1, 0), (1, 0))),
        'EAST': (((1, 0), (0, -1)), ((1, 1), (0, 1))), 'WEST': (((0, 1), (0, 1)), ((0, 0), (0, -1)))}
OUT = {'SOUTH': (0, 1), 'NORTH': (0, -1), 'EAST': (1, 0), 'WEST': (-1, 0)}


def balcony_rails(gates=()):
    """{(x, y, dir): kind} - a railing on every floor edge that faces the ground."""
    rails = {}
    for y, line in enumerate(BALCONY):
        for x, ch in enumerate(line):
            if ch != '#':
                continue
            for d, (dx, dy) in OUT.items():
                if BALCONY[y + dy][x + dx] != '#':
                    rails[(x, y, d)] = ''
    for key, kind in gates:
        rails[key] = kind
    return rails


def joined_posts(rails, key, shift_outer):
    """The posts the game gives a railing: [(part, pixel_x)].

    An end has no post when the same edge carries on in the next tile. Where a
    SOUTH / NORTH railing and an EAST / WEST one meet at a corner, only the
    SOUTH / NORTH one posts. With `shift_outer`, a post at an outer corner (the
    strip is on the diagonal tile) is drawn a strip's width outward, over the
    head of that strip."""
    x, y, d = key
    out = []
    crossing = {}   # corner point -> the EAST / WEST and SOUTH / NORTH railings ending there
    for (ox, oy, od) in rails:
        for (cx, cy), _ in ENDS[od]:
            crossing.setdefault((ox + cx, oy + cy), []).append((ox, oy, od))
    for part, ((cx, cy), (sx, sy)) in zip(PARTS[1:], ENDS[d]):
        if (x + sx, y + sy, d) in rails:
            continue
        others = [o for o in crossing[(x + cx, y + cy)] if o != key]
        if d in ('EAST', 'WEST'):
            if any(o[2] in ('SOUTH', 'NORTH') for o in others):
                continue
            out.append((part, 0))
        else:
            strips = [o for o in others if o[2] in ('EAST', 'WEST')]
            outer = strips and all(o[0] != x for o in strips)
            out.append((part, (sx * 1) if (outer and shift_outer) else 0))
    return out


def balcony(by_name, mat, floor, ground, rails, mode='joined', shift_outer=False):
    """One balcony picture. mode 'whole' draws every railing as its lone state."""
    im = Image.new('RGBA', (len(BALCONY[0]) * SIZE, len(BALCONY) * SIZE))
    for y, line in enumerate(BALCONY):
        for x, ch in enumerate(line):
            im.alpha_composite(floor if ch == '#' else ground[(x * 3 + y * 5) % len(ground)], (x * SIZE, y * SIZE))
    order = {'NORTH': 0, 'WEST': 1, 'EAST': 2, 'SOUTH': 3}
    keys = sorted(rails, key=lambda k: (order[k[2]], k[1], k[0]))
    for x, y, d in keys:   # the railings, then every post above them
        kind = rails[(x, y, d)]
        state = mat + (kind or ('' if mode == 'whole' else '_mid'))
        im.alpha_composite(by_name[state][d], (x * SIZE, y * SIZE))
    if mode == 'whole':
        return im
    for key in keys:
        if rails[key]:
            continue   # a gate has its own posts
        x, y, d = key
        for part, push in joined_posts(rails, key, shift_outer):
            post = by_name[mat + part][d]
            im.alpha_composite(post, (x * SIZE + push * STRIP[mat], y * SIZE))
    return im


def write_preview(path, states, scale=3):
    """One row per material round an L-shaped balcony: every tile as a whole
    lone piece (the old way), joined from _mid and posts, joined with the outer
    corner post pushed out over its strip, and joined with a gate in two runs,
    shut and open."""
    path = Path(str(path))
    path.parent.mkdir(parents=True, exist_ok=True)
    by_name = {name: dict(zip(DIRS, ims)) for name, _, ims in states}
    floors = {'wood': floor_tile('stone_old')}
    ground = [floor_tile('grass%d' % n) for n in range(4)]
    gates = lambda kind: (((2, 2, 'SOUTH'), kind), ((5, 3, 'EAST'), kind), ((3, 1, 'NORTH'), kind))
    panels = (('whole pieces on every tile', balcony_rails(), 'whole', False),
              ('_mid + posts', balcony_rails(), 'joined', False),
              ('outer corner post at pixel_x', balcony_rails(), 'joined', True),
              ('gates shut', balcony_rails(gates('_gate')), 'joined', True),
              ('gates open', balcony_rails(gates('_gate_open')), 'joined', True))
    gap, label = 6, 10
    pw, ph = len(BALCONY[0]) * SIZE, len(BALCONY) * SIZE
    sheet = Image.new('RGBA', (gap + len(panels) * (pw + gap), gap + len(MATERIALS) * (ph + label + gap)),
                      (34, 30, 28, 255))
    marks = []
    for row, mat in enumerate(MATERIALS):
        floor = floors.get(mat, floor_tile('wood'))
        for n, (text, rails, mode, shift) in enumerate(panels):
            ox, oy = gap + n * (pw + gap), gap + row * (ph + label + gap) + label
            sheet.alpha_composite(balcony(by_name, mat, floor, ground, rails, mode, shift), (ox, oy))
            marks.append((ox, oy - label, '%s: %s' % (mat, text)))
    big = sheet.convert('RGB').resize((sheet.width * scale, sheet.height * scale), Image.NEAREST)
    draw = ImageDraw.Draw(big)
    for x, y, text in marks:
        draw.text((x * scale + 2, y * scale + 8), text, fill=(240, 232, 214))
    big.save(path)


def main():
    states = build()
    problems = check_drawing(states)
    if '--check' in sys.argv:
        problems += check_sheet(option('--sheet') or SHEET, states)
        for line in problems:
            print(line)
        print('built railings: %s' % ('FAILED' if problems else 'ok'))
        return 1 if problems else 0
    if problems:
        print('\n'.join(problems))
        return 1
    write_dmi(option('--out') or SHEET, states)
    if option('--preview'):
        write_preview(option('--preview'), states)
    return 0


if __name__ == '__main__':
    sys.exit(main())
