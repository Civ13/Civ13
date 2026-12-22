#!/usr/bin/env python3
"""The planes: icons/obj/vehicles/lightplane.dmi and lightplane_out.dmi.

Every plane is modelled whole as a small height map (a round fuselage, tapered
wings, cowlings, a tail), lit from the top left of the screen for each of the
four facings and cut into the 32x32 sections the frames put back together
(code/modules/1713/machinery/modular_vehicles/aircraft/aircraft_skin.dm).

For a section S (hull_state of its frame) lightplane.dmi holds

    S         the skin from outside, in greys, tinted with the plane's paint
    S_t       what the paint does not colour: glass, seams, lamps, rubber
    S_floor   the section as the crew see it, the roof cut away
    S_rim     the painted part of S_floor, to tint it on a painted plane

and lightplane_out.dmi, whose icons are three sections across with S in the
middle one, holds S and S_t for what reaches past the section: a wing tip, the
trailing edge, the end of the tail. A section that means different things on
different planes has a second look under its plane's name: glider_, twin_,
jet_ or bomber_ before S.

prop, twin_prop_*, big_prop and the jet_intake, _burn and _exhaust states are
drawn over the engine sections, standing still or running.

Everything is drawn by this file (Pillow and numpy, no outside art).

    python3 tests/sprites/create_aircraft_skins.py             write the sheets
    python3 tests/sprites/create_aircraft_skins.py --check     exit 1 if one is stale
    python3 tests/sprites/create_aircraft_skins.py --preview out.png [scale]
"""
import math
import sys
from pathlib import Path

import numpy as np
from PIL import Image
from PIL.PngImagePlugin import PngInfo

ROOT = Path(__file__).resolve().parents[2]
SHEET = ROOT / 'icons' / 'obj' / 'vehicles' / 'lightplane.dmi'
OUT = ROOT / 'icons' / 'obj' / 'vehicles' / 'lightplane_out.dmi'
T = 32
S, N, E, W = 'S', 'N', 'E', 'W'
DIRS = (S, N, E, W)          # the order a DMI stores them in

NONE, PAINT, SEAM, GLASS, FRAME, TYRE, DARK, METAL, RED, GREEN, HOLE, BAND, GLINT = range(13)
FLAT = {
    GLASS: (58, 84, 102), FRAME: (66, 70, 74), TYRE: (40, 40, 42), DARK: (38, 39, 42), METAL: (128, 131, 134),
    RED: (168, 46, 40), GREEN: (52, 136, 74), GLINT: (150, 180, 196),
}
CLEAR = {SEAM: 74, BAND: 96}    # darkens the paint under it
DECK, PLANK = (74, 75, 77), (64, 65, 67)
BLADE, BLADE_TIP = (44, 44, 47), (214, 188, 74)
SPLIT, SPLIT_D = (214, 176, 116), (150, 108, 62)     # raw wood at a break


def smooth(x):
    x = np.clip(x, 0, 1)
    return x * x * (3 - 2 * x)


def along(points, at):
    """A smooth curve through (place, value) points."""
    p = np.array([a for a, _ in points], float)
    q = np.array([b for _, b in points], float)
    d = np.diff(q) / np.diff(p)
    m = np.zeros(len(p))
    for i in range(1, len(p) - 1):       # monotone, so a curve never bulges past its points
        m[i] = 0 if d[i - 1] * d[i] <= 0 else 2 * d[i - 1] * d[i] / (d[i - 1] + d[i])
    m[0], m[-1] = d[0], d[-1]
    i = np.clip(np.searchsorted(p, at) - 1, 0, len(p) - 2)
    w = p[i + 1] - p[i]
    t = np.clip((at - p[i]) / w, 0, 1)
    return (q[i] * (1 + 2 * t) * (1 - t) ** 2 + m[i] * w * t * (1 - t) ** 2
            + q[i + 1] * t * t * (3 - 2 * t) + m[i + 1] * w * t * t * (t - 1))


class Plane:
    """One plane's height map facing its own north: v back from the nose, x out to its right."""

    def __init__(self, kind, rows, cols):
        self.kind, self.rows, self.cols = kind, rows, cols
        self.L, self.B = rows * T, cols * T
        y, x = np.mgrid[0:self.L + 2 * T, 0:self.B + 2 * T].astype(float)
        self.v, self.x = y + .5 - T, x + .5 - T - self.B / 2
        self.c = np.abs(self.x)
        self.h = np.zeros(y.shape)
        self.mat = np.full(y.shape, NONE)
        self.home = np.full(y.shape, -1)     # the row of sections a pixel past its own section belongs to
        self.inside = np.zeros(y.shape, bool)
        self.panes = np.zeros(y.shape, bool)
        self.fins = []
        getattr(self, kind)()

    # ---- pieces

    def lay(self, where, height, mat, home):
        self.h = np.where(where, height, self.h)
        self.mat = np.where(where, mat, self.mat)
        row = np.clip(np.floor(self.v / T), 0, self.rows - 1) if home is None else home
        self.home = np.where(where, row, self.home)

    def mark(self, where, mat, on=(PAINT, SEAM)):
        self.mat = np.where(where & np.isin(self.mat, on), mat, self.mat)

    def tube(self, points, height, at=0, home=None, base=4, mat=PAINT):
        """A round body: its half width along its length."""
        v0, v1 = points[0][0], points[-1][0]
        half = np.where((self.v > v0) & (self.v < v1), along(points, self.v), 0)
        off = np.abs(self.x - at)
        on = (off < half) & (half > .4)
        high = height if np.isscalar(height) else along(height, self.v)
        r = np.sqrt(np.clip(1 - (off / np.maximum(half, .5)) ** 2, 0, 1))
        self.lay(on, base + high * r, mat, home)
        return on, half

    def wing(self, root, tip, home, height=5, round_=9, rise=0, both=True):
        """A wing from root=(x, lead, trail) to tip=(x, lead, trail), rounded at the tip."""
        x0, a0, b0 = root
        x1, a1, b1 = tip
        c = self.c
        t = np.clip((c - x0) / (x1 - x0), 0, 1)
        lead, trail = a0 + (a1 - a0) * t, b0 + (b1 - b0) * t
        gone = np.clip((c - (x1 - round_)) / round_, 0, 1)
        cut = 1 - np.sqrt(np.clip(1 - gone ** 2, 0, 1))
        middle = lead + (trail - lead) * .45
        lead, trail = lead + (middle - lead) * cut, trail - (trail - middle) * cut
        on = (c >= x0 - 3) & (c < x1) & (self.v > lead) & (self.v < trail)
        s = np.clip((self.v - lead) / np.maximum(trail - lead, 1), 0, 1)
        camber = np.where(s < .3, np.sqrt(s / .3), 1 - .55 * (np.maximum(s - .3, 0) / .7) ** 1.4)
        self.lay(on & (self.h < height), 1 + (height - 1) * camber + rise * t, PAINT, home)
        return on, lead, trail, s, t

    def flaps(self, on, trail, c0, c1, c2, depth=6):
        """The hinge lines of a wing's flap (c0 to c1) and aileron (c1 to c2)."""
        c = self.c
        hinge = on & (np.abs(self.v - (trail - depth)) < .55) & (c > c0) & (c < c2)
        ends = on & (self.v > trail - depth) & ((np.abs(c - c1) < .55) | (np.abs(c - c2) < .55))
        self.mark(hinge | ends, SEAM)

    def tips(self, x1, lead):
        """Red to port, green to starboard."""
        on = (self.c > x1 - 3.2) & (self.v < lead + 7) & (self.mat == PAINT)
        self.mat = np.where(on & (self.x < 0), RED, np.where(on & (self.x > 0), GREEN, self.mat))

    def fin(self, x, v0, v1, height, sweep, home=None):
        self.fins.append((x, v0, v1, height, sweep, self.rows - 1 if home is None else home))

    def glaze(self, where, up=0):
        self.h = np.where(where, self.h + up, self.h)
        self.mat = np.where(where, GLASS, self.mat)
        self.panes |= where

    def pane(self, where):
        """A window with its frame round it."""
        p = np.pad(where, 1)
        near = p[2:, 1:-1] | p[:-2, 1:-1] | p[1:-1, 2:] | p[1:-1, :-2]
        self.mark(near & ~where, FRAME)
        self.glaze(where)

    def glare(self, on, half, v0, v1, wide):
        """The dull panel ahead of the windscreen."""
        self.mark(on & (self.v > v0) & (self.v < v1) & (self.c < half * wide * (.45 + .55 * (self.v - v0) / (v1 - v0))), BAND)

    def stripe(self, on, half, v0, v1, off=6.5):
        """A line along each side, darker than the paint whatever the paint is."""
        self.mark(on & (np.abs(self.c - half + off) < 1.1) & (half > off + 2) & (self.v > v0) & (self.v < v1), BAND, (PAINT,))

    def canopy(self, v0, v1, half, up, bars=(), spine=True):
        """A blown canopy standing on the fuselage."""
        mid, long_ = (v0 + v1) / 2, (v1 - v0) / 2
        far = np.abs((self.v - mid) / long_) ** 2.6 + (self.c / half) ** 2.2
        rim = (far < 1.32) & (far >= 1)
        self.mark(rim, FRAME)
        on = far < 1
        self.glaze(on, up * np.sqrt(np.clip(1 - far, 0, 1)))
        for at in bars:
            self.mat = np.where(on & (np.abs(self.v - at) < .6), FRAME, self.mat)
        if spine:
            self.mat = np.where(on & (self.c < .55) & (self.v > v0 + long_ * .5), FRAME, self.mat)

    def portholes(self, rows, half, at=(9, 23), long_=5):
        """A window each side of a fuselage row, just over the turn of the hull."""
        for r in rows:
            for q in at:
                on = (np.abs(self.v - r * T - q) < long_ / 2) & (self.c > half - 5.2) & (self.c < half - 1.6)
                self.mark(on, GLASS)

    def hollow(self, on, half, wall=2.6, v0=None, v1=None):
        """Marks what is cut away for the crew."""
        core = on & (self.c < half - wall) & (half > 6)
        if v0 is not None:
            core &= self.v > v0
        if v1 is not None:
            core &= self.v < v1
        self.inside |= core

    def cowl(self, x, half, v0, v1, height, home, cone=None, gills=True, prop=True):
        """An engine's cowling from v0 back to v1, closing to a cone at cone."""
        end = cone or v1
        points = [(v0, half * .55), (v0 + 2, half * .84), (v0 + 7, half), (v1, half)]
        if cone:
            points += [(v1 + (cone - v1) * .55, half * .74), (cone - 2, half * .3), (cone, .5)]
        off = np.abs(self.x - x)
        half_at = np.where((self.v > v0) & (self.v < end), along(points, self.v), 0)
        on = (off < half_at) & (half_at > .4)
        r = np.sqrt(np.clip(1 - (off / np.maximum(half_at, .5)) ** 2, 0, 1))
        row = np.where(self.v < home[1] * T, home[0], home[1])
        self.h = np.where(on, 3 + height * r, self.h)
        self.mat = np.where(on, PAINT, self.mat)
        self.home = np.where(on, row, self.home)
        # the intake ring round the spinner
        ring = on & (self.v < v0 + 2.4)
        self.mat = np.where(ring, DARK, self.mat)
        if gills:
            self.mark(on & (np.abs(self.v - v0 - 15) < .6), SEAM)
            self.mark(on & (self.v > v0 + 15) & (self.v < v0 + 18.5) & (off % 3.2 < 1.1) & (off > 2), DARK)
        if prop:
            nose = (np.hypot((self.v - v0 - 2) / 5.5, off / 3.6) < 1) & (self.v < v0 + 3)
            self.h = np.where(nose, 12, self.h)
            self.mat = np.where(nose, METAL, self.mat)
            self.home = np.where(nose, home[0], self.home)
        self.inside |= on & (off < half_at - 2) & (self.v > v0 + 3) & (self.v < home[1] * T - .5)
        return on, half_at, off

    # ---- the planes

    def single(self, glider=False):
        L, v, c = self.L, self.v, self.c
        tail = L - T
        if glider:
            wing = self.wing((20, 35, 59), (79, 41, 53), 1, 6, 8, rise=2)
            ribs = wing[0] & (np.abs((c - 24) % 9) < .8) & (c > 24)
            self.mark(ribs, SEAM)
            self.flaps(wing[0], wing[2], 48, 48.5, 72, 4)
        else:
            # fixed wheels in spats under the wing
            for x in (-34, 34):
                self.lay((np.abs(self.x - x) < 2.1) & (np.abs(v - 31) < 5.6), 2, TYRE, 0)
                self.tube([(28, 2.6), (30, 4), (38, 3.8), (40, 3)], 3, x, 0, 2)
            wing = self.wing((20, 35, 64), (67, 39, 61), 1, 6, 12, rise=1)
            self.flaps(wing[0], wing[2], 25, 44, 62)
            self.mark(wing[0] & (np.abs(v - wing[1] - 5) < .5) & (c > 24) & (c < 60), SEAM)
            # the walkway beside the cabin
            self.mark(wing[0] & (c > 24.5) & (c < 30) & (v > 43) & (v < wing[2] - 7), BAND)
        self.tips(79 if glider else 67, wing[1])
        plane = self.wing((3, L - 21, L - 4), (33, L - 17, L - 5), self.rows - 1, 5.5, 8)
        self.flaps(plane[0], plane[2], 4, 5, 30, 5)
        end = [(tail, 24), (tail + 8, 21.5), (tail + 18, 14.5), (tail + 26, 8.5), (tail + 33, 4.5), (L + 5, .5)]
        if glider:
            body = [(1, 5), (4, 10), (10, 15.5), (22, 20.5), (38, 23.5), (62, 24)]
        else:
            body = [(3, 12), (5, 14.5), (12, 16.5), (26, 18), (42, 22), (62, 24)]
        body += [(q, 24) for q in range(64, tail, T)] + end
        on, half = self.tube(body, [(0, 8), (30, 12), (tail, 12), (L, 5), (L + 6, 3)])
        self.hollow(on, half, v0=6, v1=L - 5)
        if glider:
            self.canopy(20, 57, 13, 4, (29, 44))
        else:
            self.mark(on & (v < 5.4), DARK)
            nose = (np.hypot((v - 5) / 7, c / 4.4) < 1) & (v < 6)
            self.lay(nose, 13, METAL, 0)
            self.mark(on & (np.abs(v - 24) < .6), SEAM)
            self.mark(on & (c > 9) & (c < 13.5) & (np.abs(v % 4 - 2) < .7) & (v > 13) & (v < 22), DARK)
            self.glare(on, half, 7, 33, .42)
            self.screen(on, half, 32, 43, 3)
            # the cabin's side windows and the pane behind it
            side = on & (c > half - 6.5) & (c < half - 2.4)
            self.pane(side & (v > 49) & (v < 60))
        self.portholes(range(2, self.rows - 1), 24)
        self.stripe(on, half, 22 if not glider else 60, L - 2)
        for q in range(64, tail + 1, T):
            self.mark(on & (np.abs(v - q) < .55), SEAM)
        self.fin(0, L - 25, L + 5, 17, 11)

    def glider(self):
        self.single(True)

    def twin(self):
        L, v, c = self.L, self.v, self.c
        tail = L - T
        last = self.rows - 1
        wing = self.wing((20, 34, 67), (97, 41, 60), 1, 6.5, 13, rise=2)
        self.flaps(wing[0], wing[2], 44, 64, 90)
        self.mark(wing[0] & (np.abs(v - wing[1] - 5) < .5) & (c > 44) & (c < 88), SEAM)
        self.mark(wing[0] & (np.abs(c - 45) < .55) & (v < wing[2] - 6), SEAM)
        self.tips(97, wing[1])
        for x in (-34, 34):
            self.cowl(x, 10, 5, 48, 10, (0, 1), 70)
        plane = self.wing((3, L - 23, L - 5), (62, L - 20, L - 6), last, 5.5, 3)
        self.flaps(plane[0], plane[2], 9, 10, 56, 5)
        for x in (-59, 59):
            self.fin(x, L - 27, L + 1, 13, 9)
        body = [(-3, 1.5), (1, 6), (8, 10.5), (20, 15), (34, 20), (50, 24.5), (62, 25)]
        body += [(q, 25) for q in range(64, tail, T)]
        body += [(tail, 25), (tail + 9, 22), (tail + 20, 14), (tail + 28, 8), (L + 2, .5)]
        on, half = self.tube(body, [(-3, 5), (20, 10), (40, 13), (tail, 13), (L, 6), (L + 3, 3)])
        self.hollow(on, half, v0=8, v1=L - 7)
        # the windscreen wraps round the pilot
        self.screen(on, half, 33, 47, 3.2)
        self.portholes(range(2, last), 25)
        self.mark(on & (np.abs(v - 18) < .55), SEAM)
        self.glare(on, half, 6, 34, .5)
        self.stripe(on, half, 52, L - 6)
        for q in range(64, tail + 1, T):
            self.mark(on & (np.abs(v - q) < .55), SEAM)

    def screen(self, on, half, v0, v1, edge):
        """A stepped windscreen across a round nose, its side panes swept back."""
        c, v = self.c, self.v
        back = (c / np.maximum(half, 1)) ** 2 * 7
        glass = on & (v > v0 + back) & (v < v1 + back * .8) & (c < half - edge + 1.4)
        rim = on & (v > v0 + back - 1.3) & (v < v1 + back * .8 + 1.3) & (c < half - edge + 2.6) & ~glass
        self.mark(rim, FRAME)
        self.glaze(glass, 0)
        third = half * .42
        self.mat = np.where(glass & ((c < .6) | (np.abs(c - third) < .6)), FRAME, self.mat)

    def jet(self):
        L, v, c = self.L, self.v, self.c
        tail = L - T
        last = self.rows - 1
        wing = self.wing((14, 32, 70), (91, 61, 78), 1, 6, 9)
        self.flaps(wing[0], wing[2], 44, 62, 86, 6)
        self.mark(wing[0] & (np.abs(v - wing[1] - 5) < .5) & (c > 42) & (c < 84), SEAM)
        self.tips(91, wing[1])
        for x in (-32, 32):
            on, half, off = self.cowl(x, 9, 10, 62, 9, (0, 1), None, gills=False, prop=False)
            pipe = (off < along([(60, 9), (78, 6.4), (84, 5.4)], v)) & (v > 60) & (v < 84)
            self.lay(pipe, 3 + 8 * np.sqrt(np.clip(1 - (off / 9) ** 2, 0, 1)), PAINT, 1)
            self.mat = np.where(pipe & (v > 80), METAL, self.mat)
            self.mark((off < 9) & (np.abs(v - 24) < .55), SEAM)
            self.mark((off < 9) & (np.abs(v - 60) < .55), SEAM)
        plane = self.wing((3, L - 28, L - 11), (51, L - 14, L - 4), last, 5.5, 5)
        self.flaps(plane[0], plane[2], 9, 10, 46, 4)
        body = [(-9, .8), (-2, 4), (8, 8), (22, 12.5), (38, 16.5), (56, 18)]
        body += [(q, 18) for q in range(64, tail, T)]
        body += [(tail, 18), (tail + 12, 14.5), (tail + 24, 8.5), (L + 6, .6)]
        on, half = self.tube(body, [(-9, 3), (20, 9), (40, 13), (tail, 13), (L, 7), (L + 6, 3)])
        self.hollow(on, half, v0=14, v1=L - 8)
        self.canopy(33, 62, 9.5, 5, (42, 53))
        self.glare(on, half, 14, 34, .45)
        for x in (-4, 4):        # the guns in the nose
            self.mark(on & (np.abs(self.x - x) < .8) & (v > 1) & (v < 8), DARK)
        self.mark(on & (np.abs(v - 13) < .55), SEAM)
        for q in range(72, L - 12, 16):
            self.mark(on & (np.abs(v - q) < .55), SEAM)
        self.fin(0, L - 34, L + 4, 20, 17)

    def large(self, bomber=False):
        L, v, c = self.L, self.v, self.c
        last = self.rows - 1
        w = 2 if self.rows < 8 else 3            # aircraft_large_wing_row()
        lead, trail = w * T + 1, w * T + 43
        flat = self.B / 2 - T                    # the wing is parallel over the engines
        a = self.wing((30, lead, trail), (flat, lead, trail), w, 7.5, .01)
        b = self.wing((flat - 1, lead, trail), (flat + 60, lead + 9, trail - 10), w, 7.5, 16, rise=1)
        for on, trails in ((a[0], a[2]), (b[0], b[2])):
            self.mark(on & (np.abs(v - lead - 6) < .5) & (c > 40) & (c < flat + 40), SEAM)
        self.flaps(a[0], a[2], 40, flat - .5, flat - .4, 9)
        self.flaps(b[0], b[2], flat - 1, flat + 14, flat + 50, 8)
        self.tips(flat + 60, b[1])
        engines = (64,) if self.cols == 7 else (64, 96)
        for x in engines:
            for side in (-1, 1):
                self.cowl(side * x, 11.5, w * T - 25, w * T + 26, 12, (w - 1, w), w * T + 47)
        # the tailplane: straight in its inner sections, tapered in the last
        reach = 48 if self.cols == 7 else 80
        p = self.wing((3, L - 27, L - 5), (reach, L - 27, L - 5), last, 6, .01)
        q_ = self.wing((reach - 1, L - 27, L - 5), (reach + 36, L - 21, L - 8), last, 6, 9)
        self.flaps(p[0], p[2], 12, 13, reach - .4, 7)
        self.flaps(q_[0], q_[2], reach - 1, reach - .9, reach + 28, 6)
        if bomber:
            nose = [(-2, 6), (1, 13), (6, 20), (14, 26), (26, 31), (46, 36.5), (62, 38)]
        else:
            nose = [(0, 8), (3, 15), (9, 23), (18, 30), (30, 35), (46, 37.5), (62, 38)]
        aft = L - 2 * T
        body = nose + [(q, 38) for q in range(64, aft, T)]
        body += [(aft, 38), (aft + 14, 35.5), (aft + T, 28), (aft + 46, 17), (aft + 58, 8), (L + 4, .5)]
        on, half = self.tube(body, [(-2, 7), (20, 13), (50, 17), (aft, 17), (L - 14, 9), (L + 4, 3)])
        self.hollow(on, half, 3, v0=5, v1=L - 9)
        if bomber:
            # the bomb aimer's glazed nose
            glass = on & (v < 21 - c * .12) & (c < half - .8)
            self.mark(on & (np.abs(v - 21 + c * .12) < 1), FRAME)
            self.glaze(glass)
            self.mat = np.where(glass & ((np.abs(c - half * .36) < .6) | (np.abs(v - 5) < .6) | (np.abs(v - 13) < .6)), FRAME, self.mat)
        self.screen(on, half, 35, 48, 4)
        self.glare(on, half, 22 if bomber else 14, 37, .5)
        if not bomber:
            self.stripe(on, half, 52, L - 12, 8)
        self.portholes(range(2, self.rows - 2), 38, (9, 23), 5)
        for q in range(64, L - 20, 16):
            if q % T == 0:
                self.mark(on & (np.abs(v - q) < .55), SEAM)
        self.mark(on & (np.abs(c - 14) < .5) & (v > 58) & (v < aft + 20), SEAM)
        self.fin(0, L - 46, L + 3, 29, 25)

    def bomber(self):
        self.large(True)

    # ---- drawing

    def draw(self, facing, cut):
        """(paint, trim, whole, home) in screen pixels: two RGBA layers, both together, and the row each pixel belongs to."""
        turn = {N: lambda a: a, S: lambda a: a[::-1, ::-1], E: lambda a: np.transpose(a)[:, ::-1], W: lambda a: np.transpose(a)[::-1, :]}[facing]
        h, mat = turn(self.h).copy(), turn(self.mat).copy()
        v, x = turn(self.v), turn(self.x)
        home = turn(self.home).copy()
        col = np.clip(np.floor((x + self.B / 2) / T), 0, self.cols - 1)
        deck = turn(self.inside) & cut
        mat[deck] = HOLE
        h[deck] = 1
        fixed = np.zeros(mat.shape)
        for fin in self.fins:
            self.stand(fin, facing, v, x, h, mat, home, col, fixed)
        # light from the top left, on a rounded skin
        pad = np.pad(h, 1, mode='edge')
        gy = np.clip((pad[2:, 1:-1] - pad[:-2, 1:-1]) / 2, -2.2, 2.2)
        gx = np.clip((pad[1:-1, 2:] - pad[1:-1, :-2]) / 2, -2.2, 2.2)
        shade = np.clip(1.0 + .14 * gy + .10 * gx + .006 * (h - 8), .56, 1.24)
        # what stands higher throws a short shadow down and to the right
        dark = np.zeros(h.shape, bool)
        for k in range(1, 9):
            other = np.zeros(h.shape)
            other[k:, k:] = h[:-k, :-k]
            dark |= other > h + 1.3 * k + 1
        solid = mat != NONE
        shade = np.where(dark & solid, shade * .8, shade)
        shade = np.where(fixed > 0, fixed, shade)
        p = np.pad(solid, 1)
        edge = solid & ~(p[2:, 1:-1] & p[:-2, 1:-1] & p[1:-1, 2:] & p[1:-1, :-2])
        # a thin line where one part stands over another
        q = np.pad(np.where(deck, 0, h), 1, mode='edge')
        step = np.maximum(np.maximum(q[2:, 1:-1], q[:-2, 1:-1]), np.maximum(q[1:-1, 2:], q[1:-1, :-2])) - np.where(deck, 0, h)
        shade = np.where(solid & ~edge & ~deck & (step > 4) & (fixed == 0), shade * .8, shade)
        dim = np.where(edge, .42, 1.)
        H, Wd = mat.shape
        paint, trim = np.zeros((H, Wd, 4), np.uint8), np.zeros((H, Wd, 4), np.uint8)
        skin = solid & (mat != HOLE)
        grey = np.clip(192 * shade * dim, 34, 255).astype(np.uint8)
        paint[skin] = np.stack([grey, grey, grey, np.full(grey.shape, 255)], -1)[skin].astype(np.uint8)
        for m, much in CLEAR.items():
            trim[(mat == m) & ~edge] = (0, 0, 0, much)
        shine = (mat == PAINT) & (shade > 1.05) & ~edge
        trim[shine] = (255, 255, 255, 0)
        trim[..., 3][shine] = np.clip((shade[shine] - 1.05) * 460, 0, 84).astype(np.uint8)
        sy, sx = np.mgrid[0:H, 0:Wd]
        streak = (sx + sy) % 17 < 2.2           # daylight across the panes
        glint = np.clip(1 + (shade - 1) * 2.4, .55, 1.75)
        for m, rgb in FLAT.items():
            on = (mat == m) & ~(edge & (m == GLASS))
            lit = np.where(streak, glint * 1.5, glint) if m == GLASS else shade
            for i in range(3):
                trim[..., i][on] = np.clip(rgb[i] * lit[on] * dim[on], 0, 255).astype(np.uint8)
            trim[..., 3][on] = 255
        if cut:
            floor = mat == HOLE
            trim[floor] = (*DECK, 255)
            trim[floor & (np.floor(v) % 8 == 0)] = (*PLANK, 255)
            p = np.pad(floor, 1)
            rim = floor & ~(p[2:, 1:-1] & p[:-2, 1:-1] & p[1:-1, 2:] & p[1:-1, :-2])
            trim[rim] = (46, 47, 49, 255)
        whole = np.array(Image.alpha_composite(Image.fromarray(paint), Image.fromarray(trim)))
        return paint, trim, whole, home, col

    def stand(self, fin, facing, v, x, h, mat, home, col, fixed):
        """An upright fin: a thin line from ahead or behind, its side from the side."""
        at, v0, v1, height, sweep, row = fin
        base = np.clip(math.floor((at + self.B / 2) / T), 0, self.cols - 1)
        run = np.clip((v - v0) / sweep, 0, 1)
        tall = height * smooth(run) * np.where(v > v1 - 3, .86, 1)
        length = (v > v0) & (v < v1)
        if facing in (N, S):
            on = length & (np.abs(x - at) < 1.1)
            h[on] = (6 + tall * .55)[on]
            mat[on] = PAINT
            fixed[on] = np.where((x < at) == (facing == N), 1.12, .8)[on]
            on &= tall > 1
            mat[on & (v > v1 - 1.2)] = RED
        else:
            up = (at - x) if facing == E else (x - at)
            on = length & (up > -1) & (up < tall * .8)
            h[on] = 20
            mat[on] = PAINT
            fixed[on] = np.where(up > tall * .8 - 1.2, 1.12, .9)[on]
            mat[on & (np.abs(v - (v1 - 7 + up * .1)) < .55) & (up > 0)] = SEAM
            band = on & (up > height * .8 - 5) & (up < height * .8 - 1.5) & (v > v0 + sweep * .7)
            mat[band] = RED
            p = np.pad(on, 1)
            rim = on & ~(p[2:, 1:-1] & p[:-2, 1:-1] & p[1:-1, 2:] & p[1:-1, :-2]) & (up > 0)
            fixed[rim] = .5
        home[on] = row
        col[on] = base


# ------------------------------------------------------------------ the sections

def sections(kind, rows, cols):
    """{(row, column): state} for a plane as the game lays its sections out."""
    out = {}
    mid = cols // 2
    side = {-1: 'left', 0: 'center', 1: 'right'}
    last = rows - 1
    if kind in ('single', 'glider'):
        for r in range(rows):
            for c in range(3):
                at = side[c - 1]
                out[r, c] = f'nose_{at}' if r == 0 else f'tail_{at}' if r == last else f'fuselage_{at}'
        out[1, 0], out[1, 1], out[1, 2] = 'wing_left', 'cockpit', 'wing_right'
    elif kind in ('twin', 'jet'):
        own = 'jet' if kind == 'jet' else 'twin'
        for d in (-1, 1):
            out[0, mid + d] = f'{own}_engine_{side[d]}'
            out[1, mid + d] = f'{own}_nacelle_{side[d]}'
            out[1, mid + 2 * d] = f'twin_wing_tip_{side[d]}'
            out[last, mid + d] = f'twin_tail_{side[d]}'
            out[last, mid + 2 * d] = f'twin_tailplane_{side[d]}'
        out[0, mid], out[1, mid], out[last, mid] = 'nose_center', 'cockpit', 'tail_center'
        for r in range(2, last):
            for d in (-1, 0, 1):
                out[r, mid + d] = f'fuselage_{side[d]}'
    else:
        w = 2 if rows < 8 else 3
        names = {0: 'nose', 1: 'cockpit', w: 'root', last - 1: 'aft', last: 'tail'}
        for r in range(rows):
            for d in (-1, 0, 1):
                out[r, mid + d] = f'big_{names.get(r, "cabin")}_{side[d]}'
        for off in ((2,) if cols == 7 else (2, 3)):
            for d in (-1, 1):
                out[w - 1, mid + off * d] = 'big_engine'
                out[w, mid + off * d] = 'big_nacelle'
        for d in (-1, 1):
            out[w, mid + d * mid] = f'big_wing_tip_{side[d]}'
            if cols == 9:
                out[last, mid + 2 * d] = f'big_tailplane_{side[d]}'
            out[last, mid + (2 if cols == 7 else 3) * d] = f'big_tailplane_tip_{side[d]}'
    return out


# the wings look the same from inside and out, so they have no floor
OPEN = ('wing_left', 'wing_right', 'twin_wing_tip_left', 'twin_wing_tip_right', 'big_wing_tip_left', 'big_wing_tip_right')


def world(r, c, rows, cols, facing):
    """Where section (r, c) lies on the screen: its row and column of tiles."""
    return {N: (r, c), S: (rows - 1 - r, cols - 1 - c), E: (c, rows - 1 - r), W: (cols - 1 - c, r)}[facing]


def cut(plane, facing, layer, owner, r, c):
    """(the 32x32 tile, the 96x96 rest) of one section out of a picture."""
    y, x = world(r, c, plane.rows, plane.cols, facing)
    art = np.where(owner[..., None], layer, 0).astype(np.uint8)
    around = art[y * T:y * T + 3 * T, x * T:x * T + 3 * T].copy()
    tile = around[T:2 * T, T:2 * T].copy()
    around[T:2 * T, T:2 * T] = 0
    return tile, around


def skin(kind, rows, cols, prefix=''):
    """({state: {dir: [frame]}} of tiles, the same of what reaches past them) for one plane."""
    plane = Plane(kind, rows, cols)
    where = sections(kind, rows, cols)
    tiles, rest = {}, {}
    for facing in DIRS:
        for opened in (False, True):
            paint, trim, whole, home, col = plane.draw(facing, opened)
            H, Wd = home.shape
            # a pixel belongs to its own tile's section when that has one and is of its row, else to its row's
            ty, tx = np.mgrid[0:H, 0:Wd] // T - 1
            for (r, c), name in where.items():
                state = name if name.startswith((prefix + '_', 'big_')) and prefix != 'bomber' else (f'{prefix}_{name}' if prefix else name)
                y, x = world(r, c, rows, cols, facing)
                owner = (home == r) & (col == c)
                put = lambda at, key, art: at.setdefault(key, {}).__setitem__(facing, [art])
                if not opened:
                    for layer, end in ((paint, ''), (trim, '_t')):
                        tile, around = cut(plane, facing, layer, owner, r, c)
                        put(tiles, state + end, tile)
                        put(rest, state + end, around)
                elif name not in OPEN:
                    put(tiles, state + '_floor', cut(plane, facing, whole, owner, r, c)[0])
                    put(tiles, state + '_rim', cut(plane, facing, paint, owner, r, c)[0])
    return tiles, rest


# ------------------------------------------------------------------ what turns

def turned(north):
    """The four facings of a picture drawn facing north."""
    a = north
    return {N: a, S: a[::-1, ::-1], E: np.transpose(a, (1, 0, 2))[:, ::-1], W: np.transpose(a, (1, 0, 2))[::-1, :]}


def blades(half, at, frame=None):
    """A propeller seen from above, standing still or as a blur, on a 96x96 field."""
    y, x = np.mgrid[0:3 * T, 0:3 * T].astype(float)
    v, c = y + .5 - T, np.abs(x + .5 - 1.5 * T)
    out = np.zeros((3 * T, 3 * T, 4), np.uint8)
    if frame is None:
        wide = 1.9 - .9 * (c / half) ** 2
        on = (np.abs(v - at) < wide) & (c < half) & (c > 2.5)
        out[on] = (*BLADE, 255)
        out[on & (v < at - .4)] = (82, 82, 86, 255)
        out[on & (c > half - 3)] = (*BLADE_TIP, 255)
        return out
    if frame == 'broken':
        # one blade is gone near the hub, the other split at two thirds
        side = x + .5 - 1.5 * T
        for sign, stop in ((-1, .3), (1, .66)):
            end = half * stop + np.where(v < at, 0, 1.6) * sign        # the two edges break at different lengths
            wide = 1.9 - .9 * (c / half) ** 2
            here = (np.abs(v - at) < wide) & (side * sign > 2.5) & (c < end + 2.2)
            out[here] = (*BLADE, 255)
            out[here & (v < at - .4)] = (82, 82, 86, 255)
            out[here & (c > end)] = (*SPLIT, 255)
            out[here & (c > end + 1.2)] = (*SPLIT_D, 255)
        out[(np.abs(v - at) < .8) & (side > half * .3) & (side < half * .5)] = (*SPLIT_D, 255)     # a crack along the grain
        return out
    far = np.hypot(c / half, (v - at) / 3.2)
    on = far < 1
    out[on] = (62, 63, 66, 66)
    out[on & (np.abs(v - at) < 1.2)] = (52, 53, 56, 112)
    out[on & (c > half - 3)] = (*BLADE_TIP, 90)
    streak = on & (np.abs(c - half * (.42 if frame else .68)) < half * .14) & (np.abs(v - at) < 1.8)
    out[streak] = (40, 41, 44, 130)
    return out


def jet_parts():
    """{state: [96x96 frames facing north]}: the fan, the same turning, and the flame in the pipe."""
    y, x = np.mgrid[0:3 * T, 0:3 * T].astype(float)
    v, c = y + .5 - T, np.abs(x + .5 - 1.5 * T)
    out = {}
    fan = np.zeros((3 * T, 3 * T, 4), np.uint8)
    mouth = np.hypot(c / 6.4, (v - 11.6) / 2.2) < 1
    fan[mouth] = (24, 25, 28, 255)
    fan[mouth & (np.hypot(c, (v - 11.6) * 1.6) < 1.8)] = (120, 122, 126, 255)
    burn = []
    for f in range(2):
        a = fan.copy()
        a[mouth & (np.abs(c - (3 + 1.5 * f)) < .8)] = (66, 69, 74, 255)
        burn.append(a)
    flame = []
    for f in range(2):
        a = np.zeros((3 * T, 3 * T, 4), np.uint8)
        w = v - 51.5             # the pipe ends 20 pixels into the next section
        length = 13 + f
        far = c / np.maximum(4.6 * (1 - w / length) ** .7 if False else 4.6 * np.clip(1 - w / length, 0, 1) ** .7, .01)
        on = (w > -1.5) & (w < length) & (far < 1)
        heat = np.clip(1 - w / length, 0, 1)
        a[on] = np.stack([np.full(w.shape, 250), 130 + 100 * heat * (1 - far * .5), 50 + 130 * heat * (1 - far), 60 + 170 * heat], -1)[on].clip(0, 255).astype(np.uint8)
        flame.append(a)
    for side in ('left', 'right'):
        out[f'jet_intake_{side}'] = ([fan], None)
        out[f'jet_burn_{side}'] = (burn, 1.5)
        out[f'jet_exhaust_{side}'] = (flame, 2)
    return out


def moving():
    """Every propeller and jet state: ({state: ([96x96 frames], delay)})."""
    out = {}
    for name, half, at in (('prop', 21, 2), ('twin_prop_left', 16.5, 4), ('twin_prop_right', 16.5, 4), ('big_prop', 17, 6)):
        spin = name.replace('prop', 'prop_spin')
        out[name] = ([blades(half, at)], None)
        out[spin] = ([blades(half, at, f) for f in (0, 1)], 1)
        out[name + '_broken'] = ([blades(half, at, 'broken')], None)
    out.update(jet_parts())
    return out


# ------------------------------------------------------------------ the sheets

# what each look is cut from; a longer plane repeats its middle rows
LOOKS = (('single', 4, 3, ''), ('glider', 4, 3, 'glider'), ('twin', 4, 5, 'twin'), ('jet', 4, 5, 'jet'),
         ('large', 9, 9, ''), ('bomber', 9, 9, 'bomber'))


def build():
    """({state: ({dir: [frames]}, delay)} for the 32x32 sheet, the same for the 96x96 one)."""
    tiles, rest = {}, {}
    for kind, rows, cols, prefix in LOOKS:
        a, b = skin(kind, rows, cols, prefix)
        tiles.update({k: (f, None) for k, f in a.items()})
        rest.update({k: (f, None) for k, f in b.items()})
    # the same as the transport's: only what differs keeps a bomber look
    for name in set(sections('bomber', 9, 9).values()):
        pairs = [(sheet, f'bomber_{name}{end}') for sheet in (tiles, rest) for end in ('', '_t', '_floor', '_rim') if f'bomber_{name}{end}' in sheet]
        if all(np.array_equal(sheet[key][0][d][0], sheet[key[7:]][0][d][0]) for sheet, key in pairs for d in DIRS):
            for sheet, key in pairs:
                del sheet[key]
    for name, (frames, delay) in moving().items():
        inner, outer = {d: [] for d in DIRS}, {d: [] for d in DIRS}
        for f in frames:
            for d, art in turned(f).items():
                inner[d].append(art[T:2 * T, T:2 * T].copy())
                around = art.copy()
                around[T:2 * T, T:2 * T] = 0
                outer[d].append(around)
        tiles[name] = (inner, delay)
        rest[name] = (outer, delay)
    tiles['twin_open'] = ({d: [np.zeros((T, T, 4), np.uint8)] for d in DIRS}, None)
    rest = {k: s for k, s in rest.items() if any(a[..., 3].any() for d in DIRS for a in s[0][d])}
    return tiles, rest


def save(states, path, size, wide, check):
    """Writes (or, checking, compares) one sheet. Returns TRUE when it was already up to date."""
    names = sorted(states)
    count = sum(4 * len(states[n][0][S]) for n in names)
    sheet = np.zeros((math.ceil(count / wide) * size, wide * size, 4), np.uint8)
    text = ['# BEGIN DMI', 'version = 4.0', f'\twidth = {size}', f'\theight = {size}']
    n = 0
    for name in names:
        frames, delay = states[name]
        many = len(frames[S])
        text += [f'state = "{name}"', '\tdirs = 4', f'\tframes = {many}']
        if many > 1:
            text.append('\tdelay = ' + ','.join([f'{delay:g}'] * many))
        for k in range(many):
            for d in DIRS:
                y, x = n // wide * size, n % wide * size
                art = frames[d][k].copy()
                art[art[..., 3] == 0] = 0
                sheet[y:y + size, x:x + size] = art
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
    return True


# ------------------------------------------------------------------ previews

SHOWN = (('single', 3, 3, '', None), ('single', 4, 3, '', None), ('glider', 3, 3, 'glider', None), ('glider', 6, 3, 'glider', None),
         ('twin', 4, 5, 'twin', None), ('twin', 6, 5, 'twin', None), ('jet', 4, 5, 'jet', None),
         ('large', 8, 7, '', None), ('bomber', 7, 7, 'bomber', None), ('large', 9, 9, '', None), ('bomber', 9, 9, 'bomber', None))


def assembled(states, rest, kind, rows, cols, prefix, facing, opened=False, running=False, tint=None):
    """A plane put back together from the sheets, as the game does it."""
    tall, wide = (rows, cols) if facing in (N, S) else (cols, rows)
    im = Image.new('RGBA', ((wide + 2) * T, (tall + 2) * T))

    def put(sheet, state, y, x, shift, color=None):
        look = sheet.get(state)
        if not look:
            return
        a = look[0][facing][0].astype(float)
        if color:
            a[..., :3] *= np.array(color) / 255
        im.alpha_composite(Image.fromarray(a.astype(np.uint8)), ((x + 1) * T - shift, (y + 1) * T - shift))
    where = sections(kind, rows, cols)
    for step in range(3):
        for (r, c), name in where.items():
            y, x = world(r, c, rows, cols, facing)
            state = f'{prefix}_{name}' if f'{prefix}_{name}' in states else name
            if step == 0:
                if opened and name not in OPEN:
                    put(states, state + '_floor', y, x, 0)
                    if tint:
                        put(states, state + '_rim', y, x, 0, tint)
                else:
                    put(states, state, y, x, 0, tint)
                    put(states, state + '_t', y, x, 0)
            elif step == 1:
                put(rest, state, y, x, T, tint)
                put(rest, state + '_t', y, x, T)
            else:
                prop = {'big_engine': 'big_prop'}.get(name)
                if name == 'nose_center' and kind == 'single':
                    prop = 'prop'
                if '_engine_' in name:
                    prop = name.replace('_engine_', '_intake_' if kind == 'jet' else '_prop_')
                if prop and running:
                    prop = prop.replace('_intake', '_burn').replace('prop', 'prop_spin')
                if prop:
                    put(states, prop, y, x, 0)
                    put(rest, prop, y, x, T)
                if running and 'jet_nacelle' in name:
                    flame = name.replace('nacelle', 'exhaust')
                    put(states, flame, y, x, 0)
                    put(rest, flame, y, x, T)
    return im


def preview(path, scale, states, rest, only=None):
    shots = []
    for kind, rows, cols, prefix, tint in SHOWN:
        if only and kind not in only:
            continue
        shots.append([assembled(states, rest, kind, rows, cols, prefix, S, tint=tint), assembled(states, rest, kind, rows, cols, prefix, E, tint=tint, running=True),
                      assembled(states, rest, kind, rows, cols, prefix, N, opened=True), assembled(states, rest, kind, rows, cols, prefix, W, tint=(150, 160, 104))])
    wide = max(sum(i.width for i in s) for s in shots)
    sheet = Image.new('RGBA', (wide, sum(max(i.height for i in s) for s in shots)), (104, 126, 82, 255))
    y = 0
    for s in shots:
        x = 0
        for i in s:
            sheet.alpha_composite(i, (x, y))
            x += i.width
        y += max(i.height for i in s)
    sheet.resize((sheet.width * scale, sheet.height * scale), Image.NEAREST).save(path)


def main(argv):
    check = '--check' in argv
    tiles, rest = build()
    good = True
    if '--preview' in argv:
        i = argv.index('--preview')
        only = [a for a in argv[i + 2:] if not a.isdigit()]
        preview(argv[i + 1], next((int(a) for a in argv[i + 2:] if a.isdigit()), 2), tiles, rest, only)
        return 0
    for states, path, size, wide in ((tiles, SHEET, T, 32), (rest, OUT, 3 * T, 16)):
        if not save(states, path, size, wide, check):
            print('stale:', path.name)
            good = False
        elif not check:
            print(path.name, len(states), 'states')
    if check and good:
        print('the plane sheets are up to date')
    return 0 if good else 1


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
