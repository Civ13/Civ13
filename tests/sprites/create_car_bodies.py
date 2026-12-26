#!/usr/bin/env python3
"""Bodies for the modular cars: icons/obj/vehicles/car_bodies/*.dmi.

A car made of frames used to be a square of wall strips. This script models
each car as a small height map (bonnet, windscreen, cabin, boot or bed, with
rounded corners and wheel arches), draws it from the game's own angle for the
four facings, and cuts the picture into 32x32 tiles that the frames put back
together (code/modules/1713/machinery/modular_vehicles/vehicle_body_art.dm).

What a tile shows depends on its own row, the rows before and after it and its
column, so any car the players lay out comes out whole. Each style has two
sheets: <style>.dmi is the closed car as seen from outside, <style>_open.dmi
the same with the roof, bonnet and boot lid cut away for the people aboard. A
state is

    <rows>_<column><side>_<layer>

  rows    three letters, front to back: the row before, this row, the row
          after. b bonnet, c cabin, t boot, d open bed, n nothing.
  column  l, m or r: the left side, a middle column, the right side.
  side    what the outer wall is: w plain, g window, d door, x glazed door,
          p planks (beds only). Middle columns use w.
  layer   p  the paint, in greys, tinted with the car's colour
          t  what the paint does not colour: glass, lamps, bumpers and shine

damage.dmi holds hole, a wall shot through, and gap, a door standing open, by
the side of the tile they are on.

Everything is drawn by this file (Pillow and numpy, no outside art).

    python3 tests/sprites/create_car_bodies.py             write the sheets
    python3 tests/sprites/create_car_bodies.py --check     exit 1 if one is stale
"""
import math
import sys
from pathlib import Path

import numpy as np
from PIL import Image
from PIL.PngImagePlugin import PngInfo

ROOT = Path(__file__).resolve().parents[2]
SHEETS = ROOT / 'icons' / 'obj' / 'vehicles' / 'car_bodies'
T = 32
S, N, E, W = 'S', 'N', 'E', 'W'
DIRS = (S, N, E, W)          # the order a DMI stores them in
RISE = 0.6                   # screen pixels per pixel of height
NORTH_ROOM = 5               # the tile rows the far side needs for its height
CLEAR = 1                    # ground clearance

# materials
NONE, PAINT, GLASS, TRIM, CHROME, LAMP, TAIL, AMBER, SEAM, GRILLE, HOLE, GAPLINE, PLATE, RACK, WOOD = range(15)
FLAT = {
    TRIM: (38, 39, 43), CHROME: (176, 180, 186), LAMP: (246, 240, 206), TAIL: (186, 34, 30),
    AMBER: (232, 142, 36), GRILLE: (30, 31, 34), PLATE: (120, 122, 126), RACK: (60, 62, 66), WOOD: (128, 92, 56), GAPLINE: (84, 58, 34),
}
GLASS_TOP = (62, 84, 96)

# How each style is shaped. hood, belt and roof are heights; nose and tail the
# corner radii; rake the length of the windscreen; back the length of the rear
# glass; lamps and tails the light shapes; grille and bumper the trim.
STYLES = {
    # cars the players weld up themselves
    'plain': dict(hood=11, belt=12, roof=21, nose=6, tail=5, rake=11, back=4, lamps='round', tails='small', grille='slats', bumper=TRIM, dome=2),
    'armour': dict(hood=13, belt=14, roof=22, nose=3, tail=2, rake=6, back=3, lamps='slit', tails='small', grille='louvre', bumper=TRIM, dome=0, rivets=True, slit=True),
    # ASNO: a small round car and a small square one
    'piccolino': dict(hood=10, belt=11, roof=20, nose=10, tail=9, rake=12, back=11, lamps='round', tails='round', grille='smile', bumper=CHROME, dome=4),
    'quattroporte': dict(hood=10, belt=11, roof=20, nose=4, tail=4, rake=10, back=7, lamps='square', tails='wide', grille='slats', bumper=TRIM, dome=1),
    'erstenklasse': dict(hood=11, belt=12, roof=20, nose=7, tail=6, rake=14, back=12, lamps='twin', tails='wide', grille='tall', bumper=CHROME, dome=3, crease=True),
    'falcon': dict(hood=11, belt=12, roof=20, nose=5, tail=5, rake=13, back=11, lamps='square', tails='bar', grille='chrome', bumper=CHROME, dome=2, crease=True),
    'wyoming': dict(hood=14, belt=15, roof=24, nose=4, tail=3, rake=9, back=3, lamps='square', tails='tall', grille='chrome', bumper=CHROME, dome=2, crease=True),
    'toyota': dict(hood=12, belt=13, roof=22, nose=5, tail=3, rake=11, back=3, lamps='square', tails='tall', grille='slats', bumper=TRIM, dome=1),
    'shinobu': dict(hood=8, belt=10, roof=17, nose=9, tail=8, rake=17, back=14, lamps='wedge', tails='round', grille='low', bumper=PAINT, dome=2, crease=True, spoiler=True),
    'kazoku': dict(hood=10, belt=11, roof=21, nose=6, tail=4, rake=12, back=5, lamps='square', tails='tall', grille='slats', bumper=TRIM, dome=2),
    'volle': dict(hood=11, belt=13, roof=26, nose=7, tail=3, rake=12, back=2, lamps='round', tails='tall', grille='low', bumper=TRIM, dome=2, room=8),
}
HAND = ('plain', 'armour')

def hand_rows():
    """Every order of rows a car can have: bonnet, cabin, then a boot or a bed."""
    out = set()
    for b in range(0, 3):
        for c in range(1, 4):
            for tail in ('', 't', 'd', 'dd', 'ddd'):
                rows = 'b' * b + 'c' * c + tail
                if 2 <= len(rows):
                    out.add(rows)
    return sorted(out)


def smooth(x):
    x = np.clip(x, 0, 1)
    return x * x * (3 - 2 * x)


class Car:
    """One car's height map, in the car's own frame: row v from the nose back, column u from its left side."""

    def __init__(self, style, rows, cols, sides, facing, cut):
        self.k = STYLES[style]
        self.name, self.rows, self.cols, self.facing, self.cut = style, rows, cols, facing, cut
        self.sides = sides
        k = self.k
        L, B = len(rows) * T, cols * T
        # The far side of the picture leaves room for its own height.
        room = ({S: 'back', N: 'front', E: 'left', W: 'right'}[facing], k.get('nose_room' if facing == N else 'room', k.get('room', NORTH_ROOM)))
        m = dict(front=0, back=0, left=0, right=0)
        m[room[0]] = room[1]
        self.m = m
        v, u = np.mgrid[0:L, 0:B].astype(float)
        v += .5
        u += .5
        self.v, self.u = v, u
        f, b = v - m['front'], L - m['back'] - v          # in from the nose, in from the tail
        l, r = u - m['left'], B - m['right'] - u          # in from each side
        s = np.minimum(l, r)
        self.f, self.b, self.s, self.l = f, b, s, l
        # the outline, with its corners rounded
        inside = (f > 0) & (b > 0) & (s > 0)
        for end, rad in ((f, k['nose']), (b, k['tail'])):
            corner = (end < rad) & (s < rad)
            inside &= ~(corner & ((rad - end) ** 2 + (rad - s) ** 2 > rad * rad))
        # how far in from the rounded edge
        edge = np.minimum(np.minimum(f, b), s)
        for end, rad in ((f, k['nose']), (b, k['tail'])):
            corner = (end < rad) & (s < rad)
            edge = np.where(corner, rad - np.hypot(rad - end, rad - s), edge)
        self.edge = edge
        row = np.clip((v // T).astype(int), 0, len(rows) - 1)
        role = np.array(list(rows))[row]
        self.row, self.role = row, role
        # ---- heights
        h = np.zeros_like(v)
        mat = np.full(v.shape, NONE)
        lower = np.where(role == 'b', k['hood'], k['belt']).astype(float)
        if 't' in rows:
            lower = np.where(role == 't', k['belt'], lower)
        lower = np.where(role == 'd', k['belt'], lower)
        # shoulders fall away to the edge, the bonnet rises to the screen
        h = lower - 3.2 * (1 - smooth(edge / 4.5))
        bon = role == 'b'
        nb = rows.count('b') * T
        if nb:
            slope = np.clip(f / 26, 0, 1)
            h = np.where(bon, h - 2.5 * (1 - smooth(slope * 1.6)) + k['dome'] * smooth((s - 8) / 10) * smooth(f / 10) * .6, h)
        boot = role == 't'
        h = np.where(boot, h + k['dome'] * .4 * smooth((s - 6) / 8), h)
        mat = np.where(inside, PAINT, NONE)
        # ---- the cabin
        c0, c1 = rows.index('c') * T if 'c' in rows else None, (rows.rindex('c') + 1) * T if 'c' in rows else None
        self.glass_side = np.zeros(v.shape, bool)
        self.cabin = np.zeros(v.shape, bool)
        self.top = np.zeros(v.shape, bool)
        if c0 is not None:
            rake, back = k['rake'], k['back']
            start = c0 - 4 if c0 else m['front'] + 2.5
            end = c1 + 4 if rows[-1] == 't' else (c1 - 1 if c1 < L else L - m['back'] - 1.5)
            up_f = np.clip((v - start) / rake, 0, 1)
            up_b = np.clip((end - v) / back, 0, 1)
            up_s = np.clip((s - 2.5) / 4.5, 0, 1)
            up = np.minimum(np.minimum(up_f, up_b), up_s)
            cab = inside & (v > start) & (v < end) & (s > 2.5)
            self.up = np.where(cab, up, 0)
            top = cab & (up >= 1)
            slopes = cab & ~top
            roof = k['roof'] + 1.4 * smooth((s - 7) / 8)
            h = np.where(cab, k['belt'] + (roof - k['belt']) * up, h)
            f_first = slopes & (up_f <= up_b) & (up_f <= up_s + .02)
            b_first = slopes & ~f_first & (up_b <= up_s)
            s_first = slopes & ~f_first & ~b_first
            self.cabin, self.top = cab, top
            glass = np.zeros(v.shape, bool)
            screen = f_first & (up_f > .08) & (up_f < .95) & (s > 5.5)
            if k.get('slit'):
                screen &= (up_f > .3) & (up_f < .75) & ((s % 16 > 3) | (s > 30))
            glass |= screen
            rear_plain = rows[-1] in 'c' and self.name in HAND
            if not rear_plain and c1 is not None:
                glass |= b_first & (up_b > .12) & (up_b < .92) & (s > 6.5)
            pil = (v % T)
            for i, code in enumerate(sides):
                if code not in 'gx':
                    continue
                mine = (row == i)
                a, z = (4 if i == rows.index('c') else 2), T - (4 if i == rows.rindex('c') else 2)
                win = mine & s_first & (up_s > .14) & (up_s < .94) & (pil > a) & (pil < z)
                if k.get('slit'):
                    win &= (up_s > .35) & (up_s < .8) & (pil > 9) & (pil < 23)
                self.glass_side |= win
            glass |= self.glass_side
            mat = np.where(glass, GLASS, mat)
        # ---- the bed
        bed = (role == 'd') & (s > 3.5) & (b > (3 if rows[-1] == 'd' else -1))
        if c1 is not None:
            bed &= v > c1 + 2
        mat = np.where(bed, HOLE, mat)
        h = np.where((role == 'd') & ~bed & inside, k['belt'], h)
        for i, code in enumerate(sides):
            if code == 'p':
                board = (row == i) & (role == 'd') & (s <= 3.5) & (mat == PAINT)
                mat = np.where(board, WOOD, mat)
        # ---- cut away: the cabin and the engine bay stand open
        if cut:
            gone = np.zeros(v.shape, bool)
            if c0 is not None:
                gone |= self.cabin & (s > 4.5) & ~(self.up_front(v, c0, m) < .75)
                keep_screen = self.cabin & (self.up_front(v, c0, m) < .75) & (s > 4.5)
                h = np.where(keep_screen, 5 + 6 * self.up_front(v, c0, m), h)
                rail = self.cabin & (s <= 4.5)
                h = np.where(rail, k['belt'] + 1, h)
                mat = np.where(rail & (mat == GLASS), PAINT, mat)
                if rows[-1] == 'c':
                    gone &= ~(b < 4)
                    h = np.where(self.cabin & (b < 4), k['belt'] + 1, h)
                elif rows[-1] == 't':
                    gone &= ~(v > c1 - 1)
                    h = np.where(self.cabin & (v > c1 - 1), k['belt'], h)
                    mat = np.where(self.cabin & (v > c1 - 1), PAINT, mat)
            gone |= bon & (s > 6) & (f > 9) & (v < nb - 5)
            gone |= boot & (s > 5) & (b > 6) & (v > (c1 or 0) + 4)
            mat = np.where(gone & inside, HOLE, mat)
        h = np.where(mat == NONE, -1, h)
        h = np.where(mat == HOLE, 0, h)
        self.h, self.mat = h, mat
        self.trim()

    def up_front(self, v, c0, m):
        start = c0 - 4 if c0 else m['front'] + 2.5
        return np.clip((v - start) / self.k['rake'], 0, 1)

    def trim(self):
        """Lamps, grille, bumpers and seams on the top faces."""
        k, f, b, s, mat = self.k, self.f, self.b, self.s, self.mat
        v, rows = self.v, self.rows
        solid = mat == PAINT
        B = self.cols * T
        edge = self.edge
        bump = (k['bumper'] if k['bumper'] != PAINT else PAINT)
        mat[solid & (f < 9) & (edge < 2.2) & (f < 6)] = bump
        mat[solid & (b < 9) & (edge < 2.2) & (b < 6)] = bump
        nose = solid & (f >= 2) & (edge >= 2.2)
        lamps = k['lamps']
        if lamps == 'round':
            mat[nose & (np.hypot(f - 6.0, s - 9.5) < 3.3)] = CHROME
            mat[nose & (np.hypot(f - 6.0, s - 9.5) < 2.4)] = LAMP
        elif lamps == 'twin':
            for c in (8.5, 14):
                mat[nose & (np.hypot(f - 5.0, s - c) < 2.7)] = CHROME
                mat[nose & (np.hypot(f - 5.0, s - c) < 1.9)] = LAMP
        elif lamps == 'square':
            mat[nose & (f < 6.2) & (s > 4) & (s < 14)] = LAMP
            mat[nose & (f < 6.2) & (s > 3) & (s < 6)] = AMBER
        elif lamps == 'wedge':
            mat[nose & (f > 4 + (14 - s) * .35 - 3) & (f < 4 + (16 - s) * .55) & (s > 6) & (s < 15)] = LAMP
        elif lamps == 'slit':
            mat[nose & (f > 4) & (f < 6) & (s > 6) & (s < 12)] = LAMP
        g = k['grille']
        inner = nose & (s > (17 if g != 'smile' else 21))
        if g in ('slats', 'louvre'):
            mat[inner & (f < 6)] = GRILLE
            mat[inner & (f < 6) & (self.u % 4 < 1)] = PLATE
        elif g == 'chrome':
            mat[inner & (f < 6.4)] = CHROME
            mat[inner & (f >= 2.8) & (f < 5.8) & (self.u % 4 >= 1.1)] = GRILLE
        elif g == 'tall':
            mat[nose & (s > 24) & (f < 8)] = CHROME
            mat[nose & (s > 25) & (f < 7.2) & (self.u % 2 >= 1)] = GRILLE
        elif g in ('low', 'smile'):
            mat[inner & (f < 3.4)] = GRILLE
        tail = (mat == PAINT) & (b >= 2) & (edge >= 2.2)
        t = k['tails']
        if t == 'round':
            mat[tail & (np.hypot(b - 5.0, s - 9) < 2.7)] = TAIL
        elif t == 'small':
            mat[tail & (b < 4.8) & (s > 4) & (s < 8)] = TAIL
        elif t == 'wide':
            mat[tail & (b < 5) & (s > 4) & (s < 17)] = TAIL
            mat[tail & (b < 5) & (s > 3) & (s < 7)] = AMBER
        elif t == 'bar':
            mat[tail & (b < 5) & (s > 5) & (s < 20)] = TAIL
            mat[tail & (b < 5) & (s > 14) & (s < 16)] = CHROME
        elif t == 'tall':
            mat[tail & (b < 8) & (s > 1.8) & (s < 5)] = TAIL
        # seams: bonnet lid, boot lid, door gaps, screen foot
        paint = mat == PAINT
        nb = rows.count('b') * T
        if nb and not self.cut:
            lid = paint & (v < nb - 5)
            mat[lid & (np.abs(s - 8) < .55) & (f > 8)] = SEAM
            mat[lid & (np.abs(f - 9) < .55) & (s > 8)] = SEAM
            if self.name == 'armour' or (self.name == 'plain' and self.cols):
                for x in range(3):
                    mat[lid & (np.abs(f - 14 - x * 3) < .55) & (s > 13) & (s < 21)] = SEAM
        if 't' in rows and not self.cut:
            c1 = rows.index('t') * T
            lid = paint & (v > c1 + 5)
            mat[lid & (np.abs(s - 7) < .55) & (b > 7)] = SEAM
            mat[lid & (np.abs(b - 7) < .55) & (s > 7)] = SEAM
            if self.k.get('spoiler'):
                mat[paint & (b > 7.6) & (b < 10.6) & (s > 5)] = TRIM
        if self.top.any() and not self.cut:
            # roof ribs on the works cars' roofs, a gutter all round
            pass

    # ------------------------------------------------------------------ drawing

    def face(self, z, vi, ui, side):
        """The material of an upright face at height z, on the near side of the body."""
        k = self.k
        v, f, b, s = self.v[vi, ui], self.f[vi, ui], self.b[vi, ui], self.s[vi, ui]
        if z < CLEAR:
            return TRIM
        along = side in ('left', 'right')
        if along:
            i = int(v // T)
            role = self.rows[i]
            # wheel arches, round the wheels drawn below the end frames
            if i in (0, len(self.rows) - 1):
                x = (v % T) - T / 2
                far = math.hypot(x, z * RISE - 1.5)
                if far < 9.6:
                    return NONE if far < 8.6 else TRIM
            if z < CLEAR + 1.6:
                return TRIM
            if role == 'd' and self.sides[i] == 'p':
                return GAPLINE if abs(z - k['belt'] * .62) < .9 or (v % T) < 1 else WOOD
            if role == 'c' and self.sides[i] in 'dx':
                x = v % T
                if abs(x - 3) < .6 or abs(x - 29) < .6:
                    return SEAM
                if 23 < x < 27 and k['belt'] - 4.4 < z < k['belt'] - 2.4:
                    return CHROME
            if k.get('crease') and abs(z - (k['belt'] - 5)) < .9:
                return SEAM
            return PAINT
        end = f if side == 'front' else b
        if z < CLEAR + 4:
            return k['bumper'] if k['bumper'] != PAINT else TRIM
        if side == 'front':
            lamps, g = k['lamps'], k['grille']
            if lamps == 'round' and abs(s - 9.5) < 3.2:
                return LAMP if abs(s - 9.5) < 2.2 else CHROME
            if lamps == 'twin' and (abs(s - 8.5) < 2 or abs(s - 14) < 2):
                return LAMP
            if lamps in ('square', 'wedge') and 4 < s < 14:
                return LAMP if s > 6 else AMBER
            if s > (17 if g != 'smile' else 21):
                if g == 'chrome':
                    return GRILLE if self.u[vi, ui] % 4 >= 1.1 else CHROME
                if g == 'tall':
                    return (GRILLE if self.u[vi, ui] % 2 >= 1 else CHROME) if s > 24 else PAINT
                if g in ('low', 'smile'):
                    return PAINT
                return GRILLE if self.u[vi, ui] % 4 >= 1 else PLATE
        else:
            t = k['tails']
            if (t == 'round' and abs(s - 9) < 2.6) or (t == 'small' and 4 < s < 8) or (t in ('wide', 'bar') and 5 < s < 17) or (t == 'tall' and s < 5):
                return TAIL
            if self.rows[-1] == 'c' and self.name in ('volle',) + HAND and (s > 31.2 if self.cols == 2 else s > 47):
                return SEAM
        return PAINT

    def step(self, z, m, vi, ui, side):
        """The material at height z of the upright face where material m stands over a lower part."""
        return PAINT if m == SEAM else m

    def inner(self, z, top, vi, ui):
        """The material at height z of an upright face over an opening, seen across it."""
        return NONE if self.cut and z < top - 5 else TRIM

    def draw(self):
        """The picture in world pixels: (paint RGBA, trim RGBA), as numpy arrays."""
        d = self.facing
        # car (v, u) -> world (row from the north, column from the west)
        if d == N:
            turn = lambda a: a                              # nose north, left west
        elif d == S:
            turn = lambda a: a[::-1, ::-1]
        elif d == E:
            turn = lambda a: np.transpose(a)[:, ::-1]       # nose east, left north
        else:
            turn = lambda a: np.transpose(a)[::-1, :]       # nose west, left south
        h, mat = turn(self.h), turn(self.mat)
        vi, ui = turn(np.mgrid[0:self.h.shape[0], 0:self.h.shape[1]][0]), turn(np.mgrid[0:self.h.shape[0], 0:self.h.shape[1]][1])
        H, Wd = h.shape
        near = {S: 'front', N: 'back', E: 'right', W: 'left'}[d]
        paint = np.zeros((H, Wd, 4), np.uint8)
        over = np.zeros((H, Wd, 4), np.uint8)
        depth = np.zeros((H, Wd), int)                      # 0 empty, 1 top, 2 face
        pad = np.pad(np.where(h < 0, 0, h), 1, mode='edge')
        gy = (pad[2:, 1:-1] - pad[:-2, 1:-1]) / 2           # rises to the south
        gx = (pad[1:-1, 2:] - pad[1:-1, :-2]) / 2           # rises to the east
        light = np.clip(1 + .13 * gy + .07 * gx, .70, 1.2)
        # the roof catches the most sky, and every panel is a little lighter toward the north-west
        # (measured from the edges, so a tile looks the same however long the car is)
        yy, xx = np.mgrid[0:H, 0:Wd].astype(float)
        sweep = np.clip(1 - yy / 28, 0, 1) + np.clip(1 - xx / 28, 0, 1) - np.clip(1 - (H - yy) / 28, 0, 1) - np.clip(1 - (Wd - xx) / 28, 0, 1)
        light = light * (1 + .05 * turn(self.top)) * (1 + .035 * sweep)
        glassy = turn(self.up) if hasattr(self, 'up') else np.zeros_like(h)
        # what stands across the bed from the viewer: its rim there and the inside of that wall (create_special_bodies.py)
        hole = mat == HOLE
        bed = turn(self.role) == 'd'                        # not the holes of an opened cabin
        beyond = bed & ~hole & (np.cumsum((hole & bed)[::-1], axis=0)[::-1] > 0)
        self.beyond = np.zeros((H, Wd), bool)

        def put(y, x, m, shade, face, a, bb, far=False):
            if not (0 <= y < H) or m == NONE:
                return
            self.beyond[y, x] = far
            paint[y, x] = over[y, x] = 0
            depth[y, x] = 2 if face else 1
            if m in (PAINT, SEAM):
                g = int(np.clip(232 * shade, 60, 255))
                paint[y, x] = (g, g, g, 255)
                if m == SEAM:
                    over[y, x] = (0, 0, 0, 120)
                elif shade > 1.03:
                    over[y, x] = (255, 255, 255, int(min(80, (shade - 1.03) * 420)))
                return
            if m == GLASS:
                c = np.array(GLASS_TOP, float) * (.9 if face else np.clip(shade, .85, 1.12))
                # one slanting glint
                if (a + bb) % 32 in (3, 4, 5, 8):
                    c = c + 38
                alpha = 150 if self.cut else 255
                over[y, x] = (*np.clip(c, 0, 255).astype(int), alpha)
                return
            c = np.array(FLAT[m], float) * np.clip(shade, .6, 1.2)
            over[y, x] = (*np.clip(c, 0, 255).astype(int), 255)

        for y in range(H):
            for x in range(Wd):
                hh = h[y, x]
                m = mat[y, x]
                if m == NONE or m == HOLE:
                    continue
                top = int(round(y - RISE * hh))
                # the upright face down to what stands south of it
                south = h[y + 1, x] if y + 1 < H else -1
                foot = 0 if (y + 1 >= H or mat[y + 1, x] in (NONE, HOLE)) else south
                if hh - foot > 1.5:
                    inner = y + 1 < H and mat[y + 1, x] == HOLE
                    for yy in range(top + 1, int(round(y - RISE * foot)) + 1):
                        z = (y - yy) / RISE
                        z = min(max(z, foot), hh)
                        if inner:
                            fm, sh = self.inner(z, hh, vi[y, x], ui[y, x]), .9
                        elif foot > 3:
                            fm, sh = self.step(z, m, vi[y, x], ui[y, x], near), .74
                        else:
                            fm = self.face(z, vi[y, x], ui[y, x], near)
                            sh = .70 + .10 * (z / 14)
                        put(yy, x, fm, sh, True, x, yy, beyond[y, x])
                put(top, x, m, light[y, x], False, x, top, beyond[y, x])
        # close pinholes the projection leaves on rising slopes
        for x in range(Wd):
            for y in range(1, H - 1):
                if depth[y, x] == 0 and depth[y - 1, x] == 1 and depth[y + 1, x] == 1 and not self.hole_at(mat, y, x):
                    paint[y, x], over[y, x] = paint[y - 1, x], over[y - 1, x]
                    depth[y, x] = 1
        self.outline(paint, over)
        return paint, over

    def hole_at(self, mat, y, x):
        return mat[min(y + 6, mat.shape[0] - 1), x] == HOLE and mat[min(y + 5, mat.shape[0] - 1), x] == HOLE

    @staticmethod
    def outline(paint, over):
        """A dark line round the body, inside its own edge."""
        solid = (paint[..., 3] > 0) | (over[..., 3] > 0)
        p = np.pad(solid, 1)
        edge = solid & ~(p[2:, 1:-1] & p[:-2, 1:-1] & p[1:-1, 2:] & p[1:-1, :-2])
        for y, x in zip(*np.nonzero(edge)):
            if paint[y, x, 3]:
                paint[y, x, :3] = (paint[y, x, :3] * .42).astype(np.uint8)
                over[y, x] = (0, 0, 0, 0) if over[y, x, 0] > 128 else over[y, x]
            else:
                over[y, x, :3] = (over[y, x, :3] * .5).astype(np.uint8)


def cell(arr, facing, i, j, rows, cols):
    """The tile of row i (from the nose) and column j (from the left) out of a world picture."""
    if facing == N:
        r, c = i, j
    elif facing == S:
        r, c = rows - 1 - i, cols - 1 - j
    elif facing == E:
        r, c = j, rows - 1 - i
    else:
        r, c = cols - 1 - j, i
    return arr[r * T:(r + 1) * T, c * T:(c + 1) * T]


def damage():
    """The marks a frame wears over its body: hole, a wall shot through, and gap, a door standing open."""
    out = {'hole': {}, 'gap': {}}
    ragged = [2, 4, 3, 5, 6, 4, 6, 7, 5, 6, 7, 6, 4, 5, 6, 3, 5, 3, 2]
    for facing in DIRS:
        hole, gap = np.zeros((T, T, 4), np.uint8), np.zeros((T, T, 4), np.uint8)
        for i, deep in enumerate(ragged):
            for d in range(deep + 1):
                c = (120, 116, 110, 255) if d == deep else (20, 20, 22, 255)
                hole[at_edge(facing, d, 6 + i)] = c
        for i in range(6, 26):
            for d in range(3):
                gap[at_edge(facing, d, i)] = (150, 152, 156, 255) if i in (6, 25) else (16, 16, 18, 215)
        out['hole'][facing], out['gap'][facing] = hole, gap
    return out


def at_edge(facing, deep, along):
    return {S: (T - 1 - deep, along), N: (deep, along), E: (along, T - 1 - deep), W: (along, deep)}[facing]


def bodies(style):
    """({state: {dir: 32x32x4}} seen from outside, the same for the people aboard) for one style."""
    whole, open_ = {}, {}
    hand = style in HAND
    for rows in sorted(hand_rows(), key=len):
        for code in ('wgdx' if hand else 'wx'):
            for plank in ('wp' if hand and 'd' in rows else 'w'):
                sides = [code if r == 'c' else plank if r == 'd' else 'w' for r in rows]
                names = {}
                for i in range(len(rows)):
                    ctx = (rows[i - 1] if i else 'n') + rows[i] + (rows[i + 1] if i + 1 < len(rows) else 'n')
                    for j, col in enumerate('lmr'):
                        names[(i, j)] = f"{ctx}_{col}{sides[i] if col != 'm' else 'w'}"
                if all(f'{n}_p' in whole for n in names.values()):
                    continue
                for facing in DIRS:
                    for cut, out in ((False, whole), (True, open_)):
                        paint, over = Car(style, rows, 3, sides, facing, cut).draw()
                        for (i, j), n in names.items():
                            for arr, layer in ((paint, 'p'), (over, 't')):
                                out.setdefault(f'{n}_{layer}', {}).setdefault(facing, cell(arr, facing, i, j, len(rows), 3))
    return whole, open_


def save(states, path, check):
    """Writes (or, checking, compares) one sheet. Returns TRUE when it was already up to date."""
    names = sorted(states)
    wide = 32
    count = len(names) * 4
    sheet = np.zeros((math.ceil(count / wide) * T, wide * T, 4), np.uint8)
    text = ['# BEGIN DMI', 'version = 4.0', f'\twidth = {T}', f'\theight = {T}']
    n = 0
    for name in names:
        text += [f'state = "{name}"', '\tdirs = 4', '\tframes = 1']
        for d in DIRS:
            y, x = n // wide * T, n % wide * T
            art = states[name][d].copy()
            art[art[..., 3] == 0] = 0
            sheet[y:y + T, x:x + T] = art
            n += 1
    text = '\n'.join(text + ['# END DMI']) + '\n'
    if check:
        if not path.is_file():
            return False
        old = Image.open(path)
        return old.text.get('Description') == text and np.array_equal(np.array(old.convert('RGBA')), sheet)
    path.parent.mkdir(parents=True, exist_ok=True)
    info = PngInfo()
    info.add_text('Description', text, zip=True)
    Image.fromarray(sheet).save(path, 'PNG', pnginfo=info, optimize=True)
    return True


def main():
    check = '--check' in sys.argv
    good = save(damage(), SHEETS / 'damage.dmi', check)
    for style in STYLES:
        whole, open_ = bodies(style)
        for states, name in ((whole, f'{style}.dmi'), (open_, f'{style}_open.dmi')):
            if not save(states, SHEETS / name, check):
                print('stale:', name)
                good = False
            elif not check:
                print(name, len(states), 'states')
    if check and good:
        print('car bodies are up to date')
    return 0 if good else 1


if __name__ == '__main__':
    sys.exit(main())
