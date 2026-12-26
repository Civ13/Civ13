#!/usr/bin/env python3
"""Bodies for the vehicles that are not plain cars, in the same sheets and
with the same states as create_car_bodies.py: icons/obj/vehicles/car_bodies/

    bus, bus_open        the double-decker: outside, the top deck with its
                         seats and rails; for the people below, the lower deck
    bus_cover            the closed upper storey of a covered double-decker,
                         drawn a deck higher over whoever rides up there
    isuzu, _open         the Isuzu type 94 truck: wings, a square radiator,
                         a cab and a slatted timber bed
    kurogane, _open      the Kurogane type 95: a small round open tub with its
                         windscreen, folded hood and spare wheel
    rover, _open         the surface rovers: wide glass, foil skirts, a solar
                         panel on the nose and a dish on the roof
    lodge, _open         the long-range Lodge rover: a rounded cabin with a
                         ladder and a rolled mat on the roof, an ochre band and
                         a railed bed for its tanks
    traction, _open      the steam traction engine: smokebox, funnel, banded
                         boiler, flywheel, spoked wheels and a coal bunker

vehicle_body_art.dm says which vehicle gets which. The car's own colour tints
the paint; cream, brass, timber and the rest keep theirs.

    python3 tests/sprites/create_special_bodies.py                     write the sheets
    python3 tests/sprites/create_special_bodies.py --check             exit 1 if one is stale
    python3 tests/sprites/create_special_bodies.py --preview out.png   every one from four sides
"""
import math
import sys
from pathlib import Path

import numpy as np
from PIL import Image

sys.path.insert(0, str(Path(__file__).resolve().parent))
import create_car_bodies as cars  # noqa: E402
from create_car_bodies import (AMBER, CHROME, CLEAR, DIRS, E, FLAT, GLASS, GRILLE, HOLE, LAMP, N, NONE, PAINT, PLATE, RISE,  # noqa: E402
                               S, SEAM, SHEETS, T, TAIL, TRIM, W, Car, cell, save, smooth)

# materials of their own, after the cars'
CREAM, DECK, SEAT, SEATBACK, BLIND, WORD, BOARD, BOARD_GAP, CANVAS, TYRE, HUB, SOLAR, SOLAR_LINE, FOIL, WHITE, BRASS, SMOKE, STEEL, COAL, COAL_LIT, STEP_1, STEP_2, STEP_3, STEP_4, OCHRE, TEAL = range(20, 46)
FLAT.update({
    CREAM: (222, 208, 172), DECK: (88, 84, 78), SEAT: (112, 52, 44), SEATBACK: (84, 38, 34), BLIND: (28, 28, 30), WORD: (232, 224, 190),
    BOARD: (134, 100, 62), BOARD_GAP: (96, 68, 40), CANVAS: (150, 138, 104), TYRE: (36, 37, 40), HUB: (126, 128, 124),
    SOLAR: (38, 54, 92), SOLAR_LINE: (74, 94, 136), FOIL: (196, 156, 72), WHITE: (214, 214, 208), BRASS: (204, 164, 74),
    SMOKE: (46, 47, 50), STEEL: (142, 145, 148), COAL: (34, 34, 36), COAL_LIT: (70, 70, 74),
    STEP_1: (134, 116, 88), STEP_2: (106, 92, 70), STEP_3: (76, 66, 52), STEP_4: (44, 39, 33),
    OCHRE: (198, 132, 48), TEAL: (52, 134, 130),
})
cars.STYLES.update({
    # below decks; the outside is the two after it
    'bus': dict(hood=12, belt=12, roof=24, nose=5, tail=4, rake=5, back=4, lamps='round', tails='small', grille='chrome', bumper=TRIM, dome=1),
    'bus_top': dict(hood=23, belt=23, roof=30, nose=5, tail=4, rake=4, back=4, lamps='none', tails='none', grille='none', bumper=TRIM, dome=0, room=18),
    'bus_cover': dict(hood=15, belt=15, roof=17, nose=5, tail=4, rake=4, back=4, lamps='none', tails='none', grille='none', bumper=TRIM, dome=0, room=10),
    'isuzu': dict(hood=14, belt=14, roof=23, nose=3, tail=2, rake=5, back=3, lamps='none', tails='small', grille='none', bumper=TRIM, dome=1),
    'kurogane': dict(hood=11, belt=10, roof=18, nose=10, tail=10, rake=4, back=4, lamps='none', tails='round', grille='none', bumper=TRIM, dome=3),
    'rover': dict(hood=11, belt=13, roof=23, nose=6, tail=5, rake=15, back=4, lamps='none', tails='tall', grille='none', bumper=TRIM, dome=1, room=8),
    'lodge': dict(hood=14, belt=14, roof=25, nose=9, tail=4, rake=8, back=5, lamps='none', tails='small', grille='none', bumper=TRIM, dome=2, room=9, nose_room=6),
    'traction': dict(hood=12, belt=12, roof=12, nose=2, tail=0, rake=4, back=4, lamps='none', tails='none', grille='none', bumper=TRIM, dome=0, room=14),
})
# the rows each kind is laid out in, and the outer walls its seats may have; s is a window beside a bus's stairs
KINDS = {
    'bus': (['c' * n for n in range(2, 6)], 'wgdxs'),
    'bus_cover': (['c' * n for n in range(2, 6)], 'wgdxs'),
    'isuzu': (['bc', 'bcd', 'bcdd', 'bcddd', 'bcc', 'bccd', 'bccdd', 'bcct', 'bct'], 'wdx'),
    'kurogane': (['bc', 'bcc', 'bccc', 'bcd', 'bcdd', 'bccd', 'bct'], 'wdx'),
    'rover': (['bc', 'bcd', 'bcdd', 'bcddd', 'bcc', 'bccd', 'bccdd', 'bccc', 'bcccd', 'bcct', 'bct'], 'wgdx'),
    'lodge': (['bccdd', 'bccd', 'bcdd', 'bcd', 'bcc', 'bccc', 'bcccdd'], 'wgdx'),
    'traction': (['cdd', 'cddd', 'cd'], 'wgdx'),
}


class Bus(Car):
    """The outside of a double-decker with an open top: two rows of windows, and the seats on the deck."""

    def trim(self):
        f, b, s, v = self.f, self.b, self.s, self.v
        rail = self.edge < 2.6
        body = self.mat != NONE
        h = np.where(body, 23., -1)
        mat = np.where(body, DECK, NONE)
        plank = body & (np.abs(s % 5 - 2.5) > 2.2)
        mat[plank] = TRIM
        # two benches a side to a row, facing the front
        along = v % 16
        bench = body & (s > 4) & (s < 17) & (f > 9) & (b > 5)
        pad, rest = bench & (along > 4) & (along < 11), bench & (along >= 11) & (along < 13.5)
        h = np.where(pad, 26, np.where(rest, 30.5, h))
        mat = np.where(pad, SEAT, np.where(rest, SEATBACK, mat))
        # where the stairs come up: no benches, the steps going down and a rail round them
        for i, code in enumerate(self.sides):
            row = body & (v >= i * T) & (v < (i + 1) * T) & (s > 3)
            well = row & (s < 17) & (v % T > 4) & (v % T < 29)
            if code == 's':
                h[row & (s < 19)], mat[row & (s < 19)] = 23, DECK
                for n, step in enumerate((STEP_4, STEP_3, STEP_2, STEP_1)):
                    mat[well & (v % T > 6 + n * 5.5)] = step
                bars = well & ((s > 15.4) | (v % T < 6))
                h[bars], mat[bars] = 28, CREAM
        h = np.where(rail & body, 30, h)
        mat = np.where(rail & body, PAINT, mat)
        mat[rail & body & (self.edge > 1.2)] = CREAM
        # the top deck's own low screen at the front
        screen = body & (f >= 2.6) & (f < 5) & (s > 4)
        h[screen], mat[screen] = 33, GLASS
        self.h, self.mat = h, mat

    def face(self, z, vi, ui, side):
        v, s = self.v[vi, ui], self.s[vi, ui]
        if z < CLEAR:
            return TRIM
        if side in ('left', 'right'):
            i, x = int(v // T), v % T
            if i in (0, len(self.rows) - 1):
                far = math.hypot(x - T / 2, z * RISE - 1.5)
                if far < 9.6:
                    return NONE if far < 8.6 else TRIM
            if z < CLEAR + 2:
                return TRIM
            code = self.sides[i]
            if 10.5 < z < 18:
                if code in 'dx' and 8 < x < 24:
                    return SEAM if abs(x - 16) < .6 else GLASS if code == 'x' else PAINT
                return GLASS if code in 'gxs' and 2 < x % 16 < 15 else PAINT
            if code in 'dx' and z < 10.5 and (abs(x - 8) < .6 or abs(x - 24) < .6 or abs(x - 16) < .6):
                return SEAM
            return CREAM if 19 < z < 21.5 else PAINT
        if side == 'front':
            if 4 < z < 9 and abs(s - 8) < 2.4:
                return LAMP
            if 3 < z < 10 and s > 23:
                return CHROME if s < 25 or z > 9 else GRILLE
            if 11 < z < 18.5 and 3 < s:
                return SEAM if self.cols == 2 and s > 31.2 else GLASS
            if 21.5 < z < 26.5 and s > 15:
                return WORD if 23 < z < 25.4 and int(self.u[vi, ui]) % 5 in (0, 1, 2) and s > 18 else BLIND
        else:
            if 4 < z < 7 and s < 6:
                return TAIL
            if 11.5 < z < 18 and s > 12:
                return GLASS
        if z < CLEAR + 3:
            return TRIM
        return CREAM if 19 < z < 21.5 else PAINT


class BusCover(Car):
    """The closed upper storey: a cream roof and a row of windows, standing on the deck."""

    def trim(self):
        v, s = self.v, self.s
        body = self.mat != NONE
        h = 14 + 3.2 * smooth(self.edge / 9)
        mat = np.where(body, CREAM, NONE)
        mat[body & (self.edge < 2.2)] = PAINT
        # hatches on the centre line, and the seams of the roof panels
        mid = np.minimum(s, T)
        mat[body & (np.abs(v % T - 16) < 4) & (mid > 25)] = PLATE
        h = np.where(body & (np.abs(v % T - 16) < 4) & (mid > 25), h + 1.4, h)
        self.mat, self.h = mat, np.where(body, h, -1)

    def face(self, z, vi, ui, side):
        v, s = self.v[vi, ui], self.s[vi, ui]
        if side in ('left', 'right'):
            return GLASS if 3 < z < 10.5 and 2 < v % 16 < 15 else PAINT
        if side == 'front':
            return GLASS if 2.5 < z < 11 and s > 3 else PAINT
        return GLASS if 3 < z < 10 and s > 7 else PAINT


class Isuzu(Car):
    """A pre-war truck: a narrow bonnet between its wings, a square cab and a timber bed."""

    def trim(self):
        super().trim()
        f, b, s, v, u = self.f, self.b, self.s, self.v, self.u
        nose = self.role == 'b'
        body = self.mat != NONE
        wing = nose & body & (s < 11)
        lid = nose & body & (s >= 11)
        solid = ~(self.mat == HOLE)
        # the wings roll down to the front, the bonnet stands between them
        arch = 6 + 5 * np.sin(np.clip((f - 1) / 26, 0, 1) * math.pi) - 2 * (1 - smooth(s / 4))
        self.h = np.where(wing, arch, self.h)
        self.mat = np.where(wing, PAINT, self.mat)
        rise = 15 + 1.6 * smooth((np.minimum(s, T) - 11) / 10)
        self.h = np.where(lid & solid, rise, self.h)
        self.mat = np.where(lid & solid & (self.mat != GLASS), PAINT, self.mat)
        self.mat[lid & (f < 3.4)] = CHROME                   # the radiator cap and shell
        front = lid & (f < 3.4) & (s > 13)
        self.mat[front & (u % 3 >= 1)] = GRILLE
        self.h = np.where(lid & (f < 1.6), 0, self.h)
        if not self.cut:
            for x in (13, 17, 21):                            # louvres on the bonnet
                self.mat[lid & (np.abs(f - x) < .55) & (s > 14) & (s < 22)] = SEAM
            self.mat[lid & (np.abs(np.minimum(s, T) - 31.6) < .5) & (f > 5)] = SEAM      # its centre hinge
        # small panes: one in each door, one behind the driver
        cab = (self.role == 'c') & (self.mat == GLASS)
        c0 = self.rows.index('c') * T
        self.mat[cab & (v > c0 + 5) & (v < c0 + 25) & ((v < c0 + 10) | (v > c0 + 21))] = PAINT
        self.mat[cab & (v >= c0 + 25) & (np.minimum(s, T) < 22)] = PAINT
        lamp = np.hypot(f - 6, s - 7)
        self.mat[wing & (lamp < 3.5)] = CHROME
        self.mat[wing & (lamp < 2.5)] = LAMP
        self.h = np.where(wing & (lamp < 3.5), 12, self.h)
        bed = (self.role == 'd') & body & (self.mat != HOLE) & (self.mat != TAIL)
        self.mat[bed] = BOARD
        self.mat[bed & (np.abs(v % 16 - 8) < 1) & (s < 3.5)] = TRIM                      # iron stakes

    def face(self, z, vi, ui, side):
        v, f, s = self.v[vi, ui], self.f[vi, ui], self.s[vi, ui]
        if side in ('left', 'right') and z >= CLEAR + 1.6:
            i = int(v // T)
            if self.rows[i] == 'd':
                if i == len(self.rows) - 1 and math.hypot(v % T - T / 2, z * RISE - 1.5) < 9.6:
                    return super().face(z, vi, ui, side)
                if abs(v % 16 - 8) < 1:
                    return TRIM
                return BOARD_GAP if abs(z % 5 - 2.5) < .5 else BOARD
        if side == 'front':
            if s > 11:
                return NONE if z < 2 else (CHROME if s < 13 or z > 13 else GRILLE if self.u[vi, ui] % 3 >= 1 else PLATE)
            return TRIM if z < 4 else PAINT
        if side == 'back' and self.rows[-1] == 'd' and z >= CLEAR + 4 and s >= 5:
            return BOARD_GAP if abs(z % 5 - 2.5) < .5 else BOARD
        return super().face(z, vi, ui, side)


class Kurogane(Car):
    """A little open car with a round nose; the seats and whoever is in them show from above."""

    def trim(self):
        super().trim()
        f, b, s, v = self.f, self.b, self.s, self.v
        body = self.mat != NONE
        front = self.role == 'b'
        c0 = self.rows.index('c') * T
        # an open tub behind the screen, for everyone
        tub = body & (v > c0 + 2) & (s > 4.5) & (b > 7)
        self.mat = np.where(body & ~front, PAINT, self.mat)
        self.h = np.where(body & ~front, 10 - 2.2 * (1 - smooth(self.edge / 4)), self.h)
        self.mat[tub] = HOLE
        self.h = np.where(tub, 0, self.h)
        screen = body & (v > c0 - 2) & (v < c0 + 2) & (s > 5)
        self.h = np.where(screen, 17, self.h)
        self.mat[screen] = GLASS
        self.mat[screen & ((s < 6.6) | (np.abs(np.minimum(s, T) - 31.5) < .8))] = CHROME
        # the hood, folded down behind the seats, and the spare wheel
        roll = body & (b > 5) & (b < 11) & (s > 5)
        self.h = np.where(roll, 12 + 2 * np.sin(np.clip((b - 5) / 6, 0, 1) * math.pi), self.h)
        self.mat[roll] = CANVAS
        self.mat[roll & (np.abs(b - 8) < .5)] = TRIM
        if self.rows[-1] == 'c':
            spare = np.hypot((b - 5) / 4.6, (np.minimum(s, T) - T) / 7.5)
            on = body & (spare < 1)
            self.h = np.where(on, 16 - 3 * spare, self.h)
            self.mat[on] = TYRE
            self.mat[on & (spare < .62)] = TRIM
            self.mat[on & (spare < .42)] = HUB
        # wings bulge over the wheels beside a narrow bonnet
        wing = front & body & (s < 10)
        self.h = np.where(wing, 5 + 5 * np.sin(np.clip((f - 2) / 26, 0, 1) * math.pi) - 1.6 * (1 - smooth(s / 4)), self.h)
        self.mat[wing] = PAINT
        lamp = np.hypot(f - 8, s - 9)
        self.mat[front & body & (lamp < 3.4)] = CHROME
        self.mat[front & body & (lamp < 2.4)] = LAMP
        self.h = np.where(front & body & (lamp < 3.4), 11, self.h)
        nose = front & body & (s > 19) & (f > 1.4) & (f < 6)
        self.mat[nose] = GRILLE
        self.mat[nose & (self.u % 3 < 1)] = CHROME
        if not self.cut:
            self.mat[front & (np.abs(np.minimum(s, T) - 31.6) < .5) & (f > 7) & (v < c0 - 3)] = SEAM

    def face(self, z, vi, ui, side):
        s = self.s[vi, ui]
        if side == 'back':
            r = math.hypot(s - 32 if self.cols == 2 else s - 48, z * RISE - 5)
            if r < 6:
                return HUB if r < 1.8 else TRIM if 3 < r < 3.7 else TYRE
        return super().face(z, vi, ui, side)


class Rover(Car):
    """A surface rover: a glass nose, a solar panel ahead of it, a dish and a lamp bar on the roof."""

    def trim(self):
        super().trim()
        f, b, s, v, u = self.f, self.b, self.s, self.v, self.u
        body = self.mat != NONE
        nb = self.rows.count('b') * T
        hood = (self.role == 'b') & body & (self.mat != HOLE) & (self.mat != GLASS)
        panel = hood & (s > 10) & (f > 8) & (v < nb - 6)
        self.mat[panel] = SOLAR
        self.mat[panel & ((np.minimum(s, T) - 10 < 1) | (f < 9) | (v > nb - 7) | (np.abs(f - 17) < .5))] = SOLAR_LINE
        lamps = body & (f > 2) & (f < 5.4) & (s > 5) & (s < 15)
        self.mat[lamps] = LAMP
        self.mat[lamps & (np.abs(s - 10) < .8)] = TRIM
        self.mat[body & (self.edge < 2.2) & (self.mat == PAINT)] = TRIM
        if self.cut:
            return
        roof = self.top & (self.mat == PAINT)
        c0 = self.rows.index('c') * T
        bar = roof & (v > c0 + 13) & (v < c0 + 16.5) & (s > 9)
        self.h = np.where(bar, self.h + 3, self.h)
        self.mat[bar] = TRIM
        self.mat[bar & (np.minimum(s, T) % 8 > 2) & (v < c0 + 15)] = LAMP
        self.mat[roof & (np.abs(s - 10) < .55) & (v > c0 + 18)] = SEAM
        dish = np.hypot(v - c0 - 24, np.minimum(self.l, T) - 21)
        on = roof & (dish < 6)
        self.h = np.where(on, 27 - 2.4 * (1 - dish / 6), self.h)
        self.mat[on] = WHITE
        self.mat[on & (dish < 1.6)] = TRIM

    def face(self, z, vi, ui, side):
        s = self.s[vi, ui]
        if side in ('left', 'right') and CLEAR + 1.6 <= z < 6:
            m = super().face(z, vi, ui, side)
            return FOIL if m in (PAINT, SEAM) else m
        if side == 'front' and 5 < z < 9 and 5 < s < 15:
            return LAMP
        return super().face(z, vi, ui, side)


class Lodge(Car):
    """The long-range rover: a blunt drive bay with a winch, a round-shouldered cabin and a railed bed."""

    def trim(self):
        super().trim()
        f, s, v = self.f, self.s, self.v
        body = self.mat != NONE
        mid = np.minimum(s, T)
        nb, c0 = self.rows.count('b') * T, self.rows.index('c') * T
        c1 = (self.rows.rindex('c') + 1) * T
        # the nose: a lamp at each corner, a winch between them and two hatches over the drive
        self.mat[body & (self.edge < 2.2) & (self.mat == PAINT)] = TRIM
        winch = body & (f > 2) & (f < 7) & (s > 20)
        self.mat[winch] = STEEL
        self.mat[winch & (self.u % 3 < 1)] = TRIM
        self.mat[body & (np.hypot(f - 7, s - 10) < 3.4)] = TRIM
        self.mat[body & (np.hypot(f - 7, s - 10) < 2.5)] = LAMP
        hood = (self.role == 'b') & (self.mat == PAINT)
        self.mat[hood & (f > 12) & (v < nb - 6) & ((np.abs(mid - 8) < .55) | (np.abs(mid - 27) < .55))] = SEAM
        self.mat[hood & (np.abs(f - 12) < .55) & (mid > 8) & (mid < 27)] = SEAM
        self.mat[hood & (v > nb - 9) & (v < nb - 6) & (mid > 10) & (mid < 24)] = OCHRE
        # rails round the bed
        rail = (self.role == 'd') & (self.mat == PAINT)
        self.mat[rail] = OCHRE
        if self.cut:
            return
        roof = self.top & (self.mat == PAINT)
        # a teal strip along each side of the roof, a round hatch, a rolled mat behind it and an aerial
        self.mat[roof & (mid > 8) & (mid < 10.5)] = TEAL
        # (drawn as high as they are they reach the next tile, which a cabin of one row shares with longer ones: there it goes without)
        ahead = c1 - c0 > T or self.facing != S
        behind = c1 - c0 > T or self.facing != N
        hatch = np.hypot(v - c0 - 23, s - T)
        on = roof & (hatch < 8) & ahead
        self.h = np.where(on, self.h + 1.6, self.h)
        self.mat[on & (hatch > 6.6)] = STEEL
        self.mat[on & (hatch < 2)] = OCHRE
        roll = roof & (v > c1 - 19) & (v < c1 - 11) & (mid > 14) & behind
        self.h = np.where(roll, self.h + 3.5 * np.sqrt(np.clip(1 - ((v - c1 + 15) / 4.2) ** 2, 0, 1)), self.h)
        self.mat[roll] = CANVAS
        self.mat[roll & (np.abs(mid - 20) < 1)] = TRIM
        aerial = roof & (np.hypot(v - c0 - 13, self.l - 14) < 1.3) & ahead
        self.h = np.where(aerial, self.h + 9, self.h)
        self.mat[aerial] = TRIM

    def face(self, z, vi, ui, side):
        m = super().face(z, vi, ui, side)
        s = self.s[vi, ui]
        if side in ('left', 'right') and m in (PAINT, SEAM):
            if 4 < z < 6.6:
                return OCHRE
            if CLEAR + 1.6 <= z <= 4:
                return STEEL
        if side == 'front':
            if 4 < z < 9 and 6.5 < s < 13.5:
                return LAMP
            if 4 < z < 8 and s > 20:
                return STEEL
        return m


class Traction(Car):
    """A road locomotive: boiler and funnel ahead, the engine in the middle, the footplate and coal behind."""

    def trim(self):
        f, b, s, v = self.f, self.b, self.s, self.v
        inside = self.mat != NONE
        h, mat = np.full(v.shape, -1.), np.full(v.shape, NONE)
        mid = np.minimum(s, T)                                # to the centre line of a two-wide engine

        def lay(where, height, what):
            here = where & inside
            h[here] = np.broadcast_to(np.asarray(height, float), v.shape)[here]
            mat[here] = what

        # open platform with low sides from the engine back
        deck = v > T
        lay(deck, 0, HOLE)
        lay(deck & (s < 5), 11, PAINT)
        lay(deck & (b < 4) & (s > 2), 13, PAINT)
        bunker = (b >= 4) & (b < 12) & (s > 12)
        lay(bunker, 11 + 1.5 * np.sin(v * 1.9) * np.cos(self.u * 1.3), COAL)
        lay(bunker & (np.sin(v * 2.3 + self.u * 1.7) > .75), 13, COAL_LIT)
        # axle, chassis and the boiler lying along the middle
        lay(~deck & (np.abs(f - 15) < 2) & (s > 5), 6, SMOKE)
        r = (T - mid) / 12.5
        barrel = 14 + 11 * np.sqrt(np.clip(1 - r * r, 0, 1))
        boiler = (f > 3) & (v < T + 8) & (r < 1)
        lay(boiler, barrel, PAINT)
        lay(boiler & (f < 13), barrel + .8, SMOKE)
        for at in (13.5, 24, 35):
            lay(boiler & (np.abs(f - at) < 1), barrel + .8, BRASS)
        funnel = np.hypot(f - 8.5, T - mid)
        lay(funnel < 5.2, 37, SMOKE)
        lay((funnel < 5.2) & (funnel > 3.6), 38, BRASS)
        # wheels stand outside the body
        self.wheels = ((T / 2 - 1, 9.4), (len(self.rows) * T - T / 2 - 2, 13.5))
        for at, rad in self.wheels:
            far = np.abs(v - at) / rad
            on = (far < 1) & (s < (5 if rad < 10 else 7))
            top = 2 * rad / RISE * (.5 + .5 * np.sqrt(np.clip(1 - far ** 2, 0, 1)))
            lay(on, top, STEEL)
            lay(on & (np.abs(v % 5 - 2.5) < .7), top, TRIM)   # the strakes across the rim
        # the flywheel beside the engine, on the right: its middle, how high that is and its radius
        self.fly = (T + 15, 10, 9)
        right = self.cols * T - self.u < self.cols * T - self.m['left'] - T
        fly = np.abs(v - self.fly[0]) / self.fly[2]
        rim = (self.fly[1] + self.fly[2] * np.sqrt(np.clip(1 - fly ** 2, 0, 1))) / RISE
        lay((fly < 1) & right & (s > 6) & (s < 9), rim, STEEL)
        lay((fly < 1) & right & (s > 6) & (s < 9) & (np.abs(s - 7.5) < .7), rim + .5, BRASS)
        self.h, self.mat = h, mat

    def wheel(self, z, v, flywheel=False):
        """The material of a spoked wheel seen from its side, or None beside the wheels."""
        for at, up, rad in [(at, rad, rad) for at, rad in self.wheels] + ([self.fly] if flywheel else []):
            x, y = v - at, z * RISE - up
            far = math.hypot(x, y)
            if abs(x) < rad:
                if far > rad + .4:
                    return NONE
                if far > rad - 2:
                    return STEEL
                if far < 2.4:
                    return BRASS
                spoke = math.degrees(math.atan2(y, x)) % 36
                return PAINT if spoke < 11 or spoke > 25 else NONE
        return None

    def step(self, z, m, vi, ui, side):
        if side in ('left', 'right') and 6 < self.s[vi, ui] < 9:
            spoke = self.wheel(z, self.v[vi, ui], True)
            if spoke is not None:
                return SMOKE if spoke == NONE else spoke      # what shows between the spokes is the engine
        return super().step(z, m, vi, ui, side)

    def inner(self, z, top, vi, ui):
        v, s = self.v[vi, ui], self.s[vi, ui]
        if self.facing in (E, W) and s < 9:
            m = self.wheel(z, v, s > 6)
            if m is not None:
                return m
        return PAINT if z > max(3, top - 8) else NONE

    def face(self, z, vi, ui, side):
        v, s = self.v[vi, ui], self.s[vi, ui]
        if side in ('left', 'right'):
            m = self.wheel(z, v, s > 6) if s < 9 else None
            if m is not None:
                return m
            return PAINT if z > (8 if s > 15 else 3) else NONE if s > 15 else TRIM
        if side == 'front' and s > 17:
            x = T - min(s, T)
            if z < 14 - 11 * math.sqrt(max(0, 1 - (x / 12.5) ** 2)):
                return NONE                                   # under the boiler
            r = math.hypot(x, (z - 14) * RISE * 1.7)
            return BRASS if r < 1.6 else TRIM if abs(r - 7.5) < .7 else SMOKE
        if side == 'back' and s > 8:
            return PAINT
        return STEEL if int(z) % 4 else TRIM


KIND_CLASS = {'bus': (Bus, 'bus_top'), 'bus_cover': (BusCover, 'bus_cover'), 'isuzu': (Isuzu, 'isuzu'), 'kurogane': (Kurogane, 'kurogane'),
              'rover': (Rover, 'rover'), 'lodge': (Lodge, 'lodge'), 'traction': (Traction, 'traction')}


def picture(kind, rows, cols, sides, facing, cut):
    """The paint and trim pictures of one whole vehicle."""
    make, style = KIND_CLASS[kind]
    if kind == 'bus' and cut:
        make, style, sides = Car, 'bus', ['g' if code == 's' else code for code in sides]
    return make(style, rows, cols, sides, facing, cut).draw()


def under(rows, cols, facing, pair):
    """Splits a traction engine's pictures in two: [paint, trim, floor paint, floor trim]. The floor goes under the people and the engine.

    It holds the plates they stand on and whatever stands behind them: the far wheels from the side, the bunker from the front."""
    paint, over = pair
    H, Wd = paint.shape[:2]
    yy, xx = np.mgrid[0:H, 0:Wd]
    v, u = {N: (yy, xx), S: (H - 1 - yy, Wd - 1 - xx), E: (Wd - 1 - xx, yy), W: (xx, H - 1 - yy)}[facing]
    s = np.minimum(u, cols * T - 1 - u)
    back = len(rows) * T - v
    plate = (v > 6) & (back > 3) & (s > 6)
    stand = plate & (back <= T)
    floor_paint, floor = np.zeros_like(paint), np.zeros_like(over)
    floor[plate] = (*FLAT[SMOKE], 255)
    floor[plate & ((v % 16 < 1) | (s % 11 < 1))] = (34, 35, 38, 255)
    floor[stand] = (*FLAT[BOARD], 255)
    floor[stand & (u % 6 < 1)] = (*FLAT[BOARD_GAP], 255)
    floor[plate & ((s < 7.5) | (back < 4.5))] = (30, 30, 32, 255)
    behind = yy < {E: H // 2 - 2, W: H // 2 - 2, S: 26, N: 0}[facing]
    behind &= (v > T) | (s < 9)                              # never the boiler
    behind &= (paint[..., 3] > 0) | (over[..., 3] > 0)
    paint, over = paint.copy(), over.copy()
    floor_paint[behind], floor[behind] = paint[behind], over[behind]
    paint[behind] = over[behind] = 0
    return paint, over, floor_paint, floor


def bedded(rows, cols, sides, facing, cut):
    """A Lodge's pictures in two: [paint, trim, floor paint, floor trim]. The rim and the wall across the bed go with the floor, under the tanks on it."""
    body = Lodge('lodge', rows, cols, sides, facing, cut)
    paint, over = body.draw()
    paint[body.beyond] = over[body.beyond] = 0
    whole = Lodge('lodge', rows, cols, sides, facing, False)  # the people aboard see the whole of that wall too
    floor_paint, floor = whole.draw()
    floor_paint[~whole.beyond] = floor[~whole.beyond] = 0
    return paint, over, floor_paint, floor


def bodies(kind):
    """({state: ({dir: [32x32x4]})} from outside, the same for the people aboard) for one kind."""
    whole, open_ = {}, {}
    layouts, codes = KINDS[kind]
    for rows in sorted(layouts, key=len):
        for code in codes:
            sides = [code if r == 'c' else 'w' for r in rows]
            names = {}
            for i, r in enumerate(rows):
                around = (rows[i - 1] if i else 'n') + r + (rows[i + 1] if i + 1 < len(rows) else 'n')
                for j, col in enumerate('lmr'):
                    names[(i, j)] = f"{around}_{col}{sides[i] if col != 'm' else 'w'}"
            if all(f'{n}_p' in whole for n in names.values()):
                continue
            for facing in DIRS:
                for cut, out in ((False, whole), (True, open_)):
                    if cut and kind == 'bus_cover':
                        continue
                    # they are two frames wide; a middle column only turns up on one somebody widened
                    pairs = {2: picture(kind, rows, 2, sides, facing, cut), 3: picture(kind, rows, 3, sides, facing, cut)}
                    if kind == 'traction':
                        pairs = {cols: under(rows, cols, facing, pair) for cols, pair in pairs.items()}
                    elif kind == 'lodge':
                        pairs = {cols: bedded(rows, cols, sides, facing, cut)[:4 if cut else 2] for cols in pairs}
                    for (i, j), n in names.items():
                        cols, at = (3, 1) if j == 1 else (2, j // 2)
                        for arr, layer in zip(pairs[cols], ('p', 't', 'fp', 'ft')):
                            out.setdefault(f'{n}_{layer}', {}).setdefault(facing, cell(arr, facing, i, at, len(rows), cols))
    # the boards of a wooden bed are the bed itself here
    for states in (whole, open_):
        for name in [n for n in states if n[1] == 'd' and n[4] != 'm']:
            states[name[:5] + 'p' + name[6:]] = states[name]
    return whole, open_


def preview(path, scale=3):
    rows = {'bus': 'ccccc', 'bus_cover': 'ccccc', 'isuzu': 'bcddd', 'kurogane': 'bcc', 'rover': 'bccd', 'lodge': 'bccdd', 'traction': 'cdd'}
    sheet = Image.new('RGBA', (1560, 2 * 176 * len(rows) // 2 + 20), (106, 125, 84, 255))
    tint = {'bus': (163, 36, 36), 'bus_cover': (163, 36, 36), 'isuzu': (115, 105, 83), 'kurogane': (115, 105, 83), 'rover': (201, 195, 181), 'lodge': (216, 208, 188), 'traction': (58, 74, 58)}
    y = 0
    for kind, order in rows.items():
        x = 8
        sides = ['g' if kind.startswith('bus') and r == 'c' else 'x' if r == 'c' else 'w' for r in order]
        for cut in (False, True):
            if cut and kind == 'bus_cover':
                continue
            for facing in DIRS:
                paint, over = picture(kind, order, 2, sides, facing, cut)
                paint = paint.copy()
                paint[..., :3] = (paint[..., :3].astype(float) * np.array(tint[kind]) / 255).astype(np.uint8)
                one = Image.fromarray(paint)
                one.alpha_composite(Image.fromarray(over))
                sheet.alpha_composite(one, (x, y + 8))
                x += one.width + 20
        y += 176
    sheet = sheet.crop((0, 0, 1100, y))
    sheet.resize((sheet.width * scale // 2, sheet.height * scale // 2), Image.NEAREST).save(path)


def main():
    if '--preview' in sys.argv:
        preview(sys.argv[sys.argv.index('--preview') + 1])
        return 0
    check, good = '--check' in sys.argv, True
    for kind in KINDS:
        whole, open_ = bodies(kind)
        for states, name in ((whole, f'{kind}.dmi'), (open_, f'{kind}_open.dmi')):
            if not states:
                continue
            if not save(states, SHEETS / name, check):
                print('stale:', name)
                good = False
            elif not check:
                print(name, len(states), 'states')
    if check and good:
        print('special bodies are up to date')
    return 0 if good else 1


if __name__ == '__main__':
    sys.exit(main())
