#!/usr/bin/env python3
"""The hull round a boat's deck: icons/obj/vehicles/boat_hulls.dmi.

A boat is laid as square deck tiles. These pieces are drawn on the water
outside the deck: a pointed bow as wide as the deck, planked sides, a transom
with a rudder. code/modules/1713/machinery/modular_vehicles/ships/hull_shape.dm
picks the pieces for each tile. Every state is 128x128 with the deck tile in
the middle and the piece in its place beside it, one for each direction: drawn
so, it holds to a deck that is drawn leaning and in a view that is turned.

    bow<n>_<i>        a pointed bow n tiles wide, tile i from the left side
    blunt_l1..3, blunt_m, blunt_r1..3   the same for a deck wider than 6 tiles
    in<n>_<i>, out<n>_<i>   the shoulder of a stepped bow, n tiles wide, tile i
                      from the left: in has the deck ahead on its right, out on
                      its left
    ramp              the flat front of a landing craft
    side              a side, or the transom
    corner            the corner between two sides, by the diagonal's place:
                      SOUTH south-east, NORTH north-west, EAST north-east,
                      WEST south-west
    rudder            hung on the middle of the transom
    rudder_left       the same half a tile to the left of the way its face looks,
                      for a boat an even number of tiles wide

Each has a wooden (w_) and a steel (m_) version and a picture for the four
directions its face looks to. Drawn by this file, no outside art.

    python3 tests/sprites/create_boat_hulls.py             write the sheet
    python3 tests/sprites/create_boat_hulls.py --check     exit 1 if it is stale
"""
import math
import sys
from pathlib import Path

import numpy as np
from PIL import Image
from PIL.PngImagePlugin import PngInfo

ROOT = Path(__file__).resolve().parents[2]
SHEET = ROOT / 'icons' / 'obj' / 'vehicles' / 'boat_hulls.dmi'
T, PAD = 32, 16
SIZE = T + 2 * PAD               # a piece as it is drawn, round the tile outside the deck
FULL = SIZE + 2 * T              # a picture in the sheet, round the deck tile
DIRS = ('S', 'N', 'E', 'W')      # the order a DMI stores them in
RIM = 3                          # the wale outside the deck, seen from above
FACE = 8                         # the height of her side, seen from the south
LONG = {1: 20, 2: 29, 3: 36, 4: 41, 5: 44, 6: 46}   # how far a bow of n tiles reaches

LOOKS = {
    'w': dict(deck=(143, 98, 58), seam=(112, 75, 44), rim=(178, 128, 80), rim_dark=(134, 92, 56), line=(46, 29, 18),
              face=[(138, 94, 56), (126, 84, 50), (92, 60, 36), (118, 78, 46), (108, 71, 42), (80, 52, 32), (98, 64, 38), (74, 48, 30)],
              stem=(120, 80, 48)),
    'm': dict(deck=(118, 123, 129), seam=(96, 101, 107), rim=(158, 164, 170), rim_dark=(112, 118, 124), line=(32, 35, 40),
              face=[(122, 128, 135), (110, 116, 123), (103, 109, 116), (97, 103, 110), (90, 96, 103), (112, 50, 42), (98, 43, 37), (82, 36, 32)],
              stem=(104, 110, 117)),
}
FOAM = (206, 224, 230, 130)


class Water:
    """A patch of water beside a deck, in world pixels: x east, y south."""

    def __init__(self, w, h, look):
        self.look = LOOKS[look]
        self.metal = look == 'm'
        self.top = np.zeros((h, w), bool)       # hull seen from above
        self.deck = np.zeros((h, w), bool)      # tiles of the boat: never drawn on
        self.rim = np.zeros((h, w), bool)
        self.across = None                      # which way the foredeck's planks run
        self.no_face = np.zeros((h, w), bool)

    def paint(self):
        k, h, w = self.look, *self.top.shape
        art = np.zeros((h, w, 4), np.uint8)
        body = self.top & ~self.deck
        solid = self.top | self.deck
        yy, xx = np.mgrid[0:h, 0:w]
        for y, x in zip(*np.nonzero(body)):
            along = x if self.across == 'x' else y
            c = k['seam'] if along % (8 if self.metal else 5) == 0 else k['deck']
            art[y, x] = (*c, 255)
        # the wale: the outermost RIM pixels
        near = np.zeros_like(solid)
        for dy in range(-RIM, RIM + 1):
            for dx in range(-RIM, RIM + 1):
                if dx * dx + dy * dy <= RIM * RIM + 1:
                    near |= ~shifted(solid, dy, dx, True)
        rim = body & near
        for y, x in zip(*np.nonzero(rim)):
            inner = all(shape_at(solid, y + dy, x + dx) for dy, dx in ((2, 0), (-2, 0), (0, 2), (0, -2)))
            art[y, x] = (*(k['rim_dark'] if inner else k['rim']), 255)
        # her side, under every south edge
        for x in range(w):
            for y in range(h):
                if not body[y, x] or shape_at(solid, y + 1, x) or self.no_face[y, x]:
                    continue
                for d in range(1, FACE + 1):
                    if y + d >= h or solid[y + d, x]:
                        break
                    c = k['face'][d - 1]
                    # butts between planks, seams between plates
                    if (x + (d // 3) * 11) % (16 if self.metal else 21) == 0:
                        c = tuple(int(v * .82) for v in c)
                    art[y + d, x] = (*c, 255)
        drawn = art[..., 3] > 0
        full = drawn | self.deck
        for y, x in zip(*np.nonzero(drawn)):
            if not all(shape_at(full, y + dy, x + dx, True) for dy, dx in ((1, 0), (-1, 0), (0, 1), (0, -1))):
                art[y, x] = (*k['line'], 255)
        # a little broken water where she sits in it
        for y, x in zip(*np.nonzero(drawn)):
            if y + 1 < h and not full[y + 1, x] and (x * 7 + y) % 11 > 3:
                art[y + 1, x] = FOAM
        return art


def shifted(a, dy, dx, fill):
    out = np.full_like(a, fill)
    h, w = a.shape
    out[max(0, -dy):h - max(0, dy), max(0, -dx):w - max(0, dx)] = a[max(0, dy):h + min(0, dy), max(0, dx):w + min(0, dx)]
    return out


def shape_at(a, y, x, edge=False):
    return a[y, x] if 0 <= y < a.shape[0] and 0 <= x < a.shape[1] else edge


def profile(kind, n):
    """How far the hull stands out from the deck's front, by the place across it (0 at the left side of the deck, n tiles wide)."""
    wide = n * T
    if kind == 'bow':
        return lambda t: LONG[n] * max(0, 1 - abs((t - wide / 2) / (wide / 2 + RIM)) ** 1.4)
    if kind == 'blunt':
        ease = 3 * T + RIM
        return lambda t: 40 * min(1, max(0, 1 - max(0, 1 - (min(t, wide - t) + RIM) / ease) ** 1.9))
    reach = min(18 + 5 * n, 40)
    if kind == 'in':     # deck ahead on the right
        return lambda t: reach * max(0, 1 - max(0, 1 - (t + RIM) / (wide + RIM)) ** 1.8) if t < wide else 0
    return lambda t: reach * max(0, 1 - max(0, 1 - (wide - t + RIM) / (wide + RIM)) ** 1.8) if t >= 0 else 0


def front(kind, n, d, look):
    """The bow pieces of a deck n tiles wide heading d: a list of 64x64 pictures, from the left side."""
    wide, room = n * T + 2 * PAD, T + PAD
    behind = 16
    size = (behind + room, wide) if d in 'NS' else (wide, behind + room + PAD)
    # Drawn with the deck behind; a is out from the deck, t across from the left side.
    if d in 'NS':
        w, h = wide, behind + room
    else:
        w, h = behind + room, wide
    p = Water(w, h, look)
    prof = profile(kind, n)
    for y in range(h):
        for x in range(w):
            if d == 'N':
                a, t = h - behind - y - .5, x + .5 - PAD
            elif d == 'S':
                a, t = y + .5 - behind, w - PAD - x - .5
            elif d == 'E':
                a, t = x + .5 - behind, y + .5 - PAD
            else:
                a, t = w - behind - x - .5, h - PAD - y - .5
            if a < 0:
                p.deck[y, x] = 0 <= t < n * T
                if not p.deck[y, x] and -RIM <= t < n * T + RIM and not (kind == 'in' and t >= n * T) and not (kind == 'out' and t < 0):
                    p.top[y, x] = True      # the side strip runs on behind
            else:
                p.top[y, x] = a < prof(t)
                if kind == 'in' and t >= n * T or kind == 'out' and t < 0:
                    p.deck[y, x] = True     # the deck ahead
                    p.top[y, x] = False
    p.across = 'x' if d in 'EW' else 'y'
    art = p.paint()
    # the stem: a post at the very tip
    if kind == 'bow':
        k = LOOKS[look]
        c = n * T / 2
        for y in range(h):
            for x in range(w):
                if d == 'N':
                    a, t = h - behind - y - .5, x + .5 - PAD
                elif d == 'S':
                    a, t = y + .5 - behind, w - PAD - x - .5
                elif d == 'E':
                    a, t = x + .5 - behind, y + .5 - PAD
                else:
                    a, t = w - behind - x - .5, h - PAD - y - .5
                if abs(t - c) < 1.6 and LONG[n] * .55 < a < LONG[n] - 1.5 and p.top[y, x]:
                    art[y, x] = (*(k['rim'] if abs(t - c) < .6 else k['line']), 255)
    out = []
    for i in range(n):
        tile = np.zeros((SIZE, SIZE, 4), np.uint8)
        lo, hi = i * T, (i + 1) * T
        for y in range(h):
            for x in range(w):
                if not art[y, x, 3]:
                    continue
                if d == 'N':
                    a, t = h - behind - y - .5, x + .5 - PAD
                    ty, tx = y - (h - behind - T) + PAD, x - lo
                elif d == 'S':
                    a, t = y + .5 - behind, w - PAD - x - .5
                    ty, tx = y - behind + PAD, x - (n - 1 - i) * T
                elif d == 'E':
                    a, t = x + .5 - behind, y + .5 - PAD
                    ty, tx = y - lo, x - behind + PAD
                else:
                    a, t = w - behind - x - .5, h - PAD - y - .5
                    ty, tx = y - (n - 1 - i) * T, x - (w - behind - T) + PAD
                # what spills past the ends belongs to the end tiles
                if a < 0 or not ((t >= lo or i == 0) and (t < hi or i == n - 1)):
                    continue
                if 0 <= ty < SIZE and 0 <= tx < SIZE:
                    tile[ty, tx] = art[y, x]
        out.append(tile)
    return out


def side(d, look, ramp=False):
    """One side of the deck, looking to d; the ramp of a landing craft is a flat plate."""
    p = Water(SIZE + 64, SIZE + 64, look)
    o = PAD + T     # the outside tile's corner in this wider patch
    dy, dx = {'S': (-1, 0), 'N': (1, 0), 'E': (0, -1), 'W': (0, 1)}[d]
    if d in 'NS':
        p.deck[o + dy * T:o + dy * T + T, :] = True
    else:
        p.deck[:, o + dx * T:o + dx * T + T] = True
    deep = RIM + 3 if ramp else RIM
    if d == 'S':
        p.top[o:o + deep, :] = True
    elif d == 'N':
        p.top[o + T - deep:o + T, :] = True
    elif d == 'E':
        p.top[:, o:o + deep] = True
    else:
        p.top[:, o + T - deep:o + T] = True
    p.across = 'x' if d in 'NS' else 'y'
    art = p.paint()
    tile = art[T:T + SIZE, T:T + SIZE].copy()
    keep = np.zeros((SIZE, SIZE), bool)
    if d in 'NS':
        keep[:, PAD:PAD + T] = True
    else:
        keep[PAD:PAD + T, :] = True
    tile[~keep] = 0
    if ramp:
        # hinges and the strips men find their footing on
        k = LOOKS[look]
        for i in (4, 5, 26, 27):
            for q in range(3):
                y, x = {'S': (PAD + q, PAD + i), 'N': (PAD + T - 1 - q, PAD + i), 'E': (PAD + i, PAD + q), 'W': (PAD + i, PAD + T - 1 - q)}[d]
                tile[y, x] = (*k['line'], 255)
    return tile


def corner(at, look):
    """The corner between two sides, on the diagonal tile at (sy, sx) from the deck tile. Drawn in the tile north or south of the deck."""
    sy, sx = at
    p = Water(SIZE + 64, SIZE + 64, look)
    o = PAD + T
    p.deck[o - sy * T:o - sy * T + T, o:o + T] = True   # the deck tile, north or south of this one
    ys = range(o - RIM - T, o + RIM) if sy > 0 else range(o + T - RIM, o + T + RIM + T)
    for y in ys:
        for x in range(o - RIM, o + T + RIM):
            p.top[y, x] = True
    if sx > 0:
        p.top[:, :o] = False
        p.deck[:o if sy > 0 else o + T + 0, :o] |= False
    p.across = 'x'
    # everything but this corner is a side piece's business
    p2 = Water(SIZE + 64, SIZE + 64, look)
    p2.deck, p2.top = p.deck, p.top
    p2.top[:, :] = False
    if sy > 0:
        p2.top[o - T - 8:o + RIM, o - RIM:o + T + RIM] = True
    else:
        p2.top[o + T - RIM:o + 2 * T + 8, o - RIM:o + T + RIM] = True
    p2.across = 'x'
    art = p2.paint()
    tile = art[T:T + SIZE, T:T + SIZE].copy()
    keep = np.zeros((SIZE, SIZE), bool)
    cols = slice(PAD + T, SIZE) if sx > 0 else slice(0, PAD)
    keep[PAD:PAD + T, cols] = True
    tile[~keep] = 0
    return tile


def rudder(d, look):
    k = LOOKS[look]
    tile = np.zeros((SIZE, SIZE, 4), np.uint8)
    c = PAD + T // 2
    if d == 'S':
        ys, xs = range(PAD + 4, PAD + 15), range(c - 2, c + 2)
    elif d == 'N':
        ys, xs = range(PAD + T - 8, PAD + T - 1), range(c - 2, c + 2)
    elif d == 'E':
        ys, xs = range(c - 1, c + 4), range(PAD + 1, PAD + 10)
    else:
        ys, xs = range(c - 1, c + 4), range(PAD + T - 10, PAD + T - 1)
    for y in ys:
        for x in xs:
            edge = y in (ys[0], ys[-1]) or x in (xs[0], xs[-1])
            tile[y, x] = (*(k['line'] if edge else k['stem']), 255)
    return tile


def placed(art, d, aside=0):
    """A piece in its place outside the deck's side d, moved aside pixels to the left as one looks that way."""
    dy, dx = {'S': (1, 0), 'N': (-1, 0), 'E': (0, 1), 'W': (0, -1)}[d]
    y, x = T + dy * T - dx * aside, T + dx * T + dy * aside
    out = np.zeros((FULL, FULL, 4), np.uint8)
    ys, xs = np.nonzero(art[..., 3])
    out[ys + y, xs + x] = art[ys, xs]
    return out


def states():
    out = {}
    for look in LOOKS:
        def add(name, d, art, side_of=None, aside=0):
            out.setdefault(f'{look}_{name}', {})[d] = placed(art, side_of or d, aside)
        for d in DIRS:
            for n in range(1, 7):
                for i, art in enumerate(front('bow', n, d, look), 1):
                    add(f'bow{n}_{i}', d, art)
            for kind in ('in', 'out'):
                for n in range(1, 5):
                    for i, art in enumerate(front(kind, n, d, look), 1):
                        add(f'{kind}{n}_{i}', d, art)
            wide = front('blunt', 7, d, look)
            for i in range(3):
                add(f'blunt_l{i + 1}', d, wide[i])
                add(f'blunt_r{i + 1}', d, wide[6 - i])
            add('blunt_m', d, wide[3])
            add('ramp', d, side(d, look, True))
            add('side', d, side(d, look))
            add('rudder', d, rudder(d, look))
            add('rudder_left', d, rudder(d, look), aside=T // 2)
            add('corner', d, corner({'S': (1, 1), 'N': (-1, -1), 'E': (-1, 1), 'W': (1, -1)}[d], look), {'S': 'S', 'N': 'N', 'E': 'N', 'W': 'S'}[d])
    return out


def save(art, check, path=SHEET, size=FULL):
    names = sorted(art)
    wide = 24
    sheet = np.zeros((math.ceil(len(names) * 4 / wide) * size, wide * size, 4), np.uint8)
    text = ['# BEGIN DMI', 'version = 4.0', f'\twidth = {size}', f'\theight = {size}']
    n = 0
    for name in names:
        text += [f'state = "{name}"', '\tdirs = 4', '\tframes = 1']
        for d in DIRS:
            y, x = n // wide * size, n % wide * size
            sheet[y:y + size, x:x + size] = art[name][d]
            n += 1
    text = '\n'.join(text + ['# END DMI']) + '\n'
    if check:
        if not path.is_file():
            return False
        old = Image.open(path)
        return old.text.get('Description') == text and np.array_equal(np.array(old.convert('RGBA')), sheet)
    info = PngInfo()
    info.add_text('Description', text, zip=True)
    Image.fromarray(sheet).save(path, 'PNG', pnginfo=info, optimize=True)
    print(path.name, len(names), 'states')
    return True


if __name__ == '__main__':
    good = save(states(), '--check' in sys.argv)
    if '--check' in sys.argv:
        print('boat hulls are up to date' if good else 'boat_hulls.dmi is stale')
    sys.exit(0 if good else 1)
