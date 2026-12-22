#!/usr/bin/env python3
"""Hulls for the modular tanks and carriers: icons/obj/vehicles/armour_bodies/*.dmi.

The armoured sisters of create_car_bodies.py: each hull is modelled as a small
height map (tracks or wheels, glacis, deck, hatches, engine louvres), drawn from
the game's own angle for the four facings and cut into 32x32 tiles that the
frames put back together
(code/modules/1713/machinery/modular_vehicles/vehicle_armour_art.dm).

Each style has two sheets: <style>.dmi is the closed hull as seen from outside,
<style>_open.dmi the same with the deck cut away for the crew. A state is

    <row><width>_<column><side>_<layer>

  row     f the front row, b the back one, m a middle one; what stands on the
          end rows leans over the tile behind it, so the middle row next to
          the front is a, next to the back z, and o when there is only one
  width   2 for a hull two frames wide, 3 for anything wider
  column  l, m or r: the left side, a middle column, the right side
  side    what the outer wall is: w plain, d a door or hatch, o the same open
  layer   p  the paint, in greys, tinted with the vehicle's colour
          t  what the paint does not colour: lamps, rubber, louvres and shine
          k  the tracks or tyres (left and right columns), standing still
          km the same, running
          kx the same, broken
          f  the floor inside; fx the same, holed and burnt
          (the running gear and the floor are in the open sheet only: the
          closed hull leaves the tracks showing)

Everything is drawn by this file (Pillow and numpy, no outside art).

    python3 tests/sprites/create_armour_bodies.py             write the sheets
    python3 tests/sprites/create_armour_bodies.py --check     exit 1 if one is stale
"""
import math
import sys
from pathlib import Path

import numpy as np
from PIL import Image
from PIL.PngImagePlugin import PngInfo

ROOT = Path(__file__).resolve().parents[2]
SHEETS = ROOT / 'icons' / 'obj' / 'vehicles' / 'armour_bodies'
T = 32
S, N, E, W = 'S', 'N', 'E', 'W'
DIRS = (S, N, E, W)          # the order a DMI stores them in
RISE = 0.6                   # screen pixels per pixel of height
NORTH_ROOM = 5               # the tile rows the far side needs for its height
LINK = 4                     # pixels from one track link to the next

NONE, PAINT, SEAM, TRACK, WHEEL, HUB, GRILLE, MESH, LAMP, TAIL, GLASS, STEEL, WOOD, CANVAS, HOLE, DARK = range(16)
FLAT = {
    WHEEL: (44, 45, 47), HUB: (96, 98, 98), GRILLE: (34, 35, 37), MESH: (62, 63, 64), LAMP: (240, 232, 196),
    TAIL: (150, 34, 30), GLASS: (62, 88, 102), STEEL: (112, 113, 114), WOOD: (118, 88, 56), CANVAS: (128, 118, 88), DARK: (26, 26, 28),
}
TRACK_TOP, TRACK_GAP = (80, 78, 75), (53, 52, 50)
TYRE_TOP, TYRE_GAP = (50, 51, 53), (40, 41, 43)

# track    how wide each track is; 0 on wheels
# cover    how a track is covered: 'none', 'fender' (its outer half shows), 'over' (the hull stands over it), 'skirt' (side plates)
# deck     height of the deck; nose, stern how far in from the ends the hull starts
# glacis   length of the sloping front; point how much the nose narrows to the middle; side how the deck sides slope
# engine   what the engine deck carries; hatch where the driver's hatches are
# cupola   how many frames wide a hull is to have the commander's ring of vision blocks; cargo a long roof hatch over the squad, with the crew's tools beside it
STYLES = {
    # tanks the players weld up themselves, and the Panzers
    'panzer': dict(track=10, cover='over', deck=14, nose=1, stern=1, glacis=9, step=10, side=2, engine='louvres', hatch='pair', gun=True, boxes=True, links=True, exhaust='pipe'),
    'sherman': dict(track=10, cover='over', deck=15, nose=1, stern=1, glacis=17, side=3, engine='doors', hatch='pair', gun=True, round=True, star=False, exhaust='low'),
    'riveted': dict(track=9, cover='fender', deck=13, nose=1, stern=1, glacis=8, step=9, side=2, engine='slats', hatch='one', gun=True, rivets=True, exhaust='pipe'),
    'light': dict(track=9, cover='none', deck=12, nose=1, stern=1, glacis=12, point=5, side=4, engine='mesh', hatch='one', exhaust='twin'),
    'sloped': dict(track=11, cover='over', deck=14, nose=1, stern=1, glacis=18, side=6, engine='mesh', hatch='driver', gun=True, drums='side', exhaust='twin'),
    'heavy': dict(track=12, cover='fender', deck=14, nose=1, stern=1, glacis=17, point=6, side=5, engine='mesh', hatch='driver', drums='side', exhaust='twin', boxes=True),
    'soviet': dict(track=11, cover='skirt', deck=13, nose=1, stern=1, glacis=20, side=3, engine='mesh', hatch='middle', drums='rear', boxes=True, chevron=True, bricks=True),
    'modern': dict(track=12, cover='skirt', deck=14, nose=1, stern=1, glacis=21, side=2, engine='fans', hatch='right', boxes=False, smooth=True),
    'abrams': dict(track=12, cover='skirt', deck=14, nose=1, stern=1, glacis=22, side=2, engine='turbine', hatch='middle', smooth=True),
    # carriers
    'carrier': dict(track=9, cover='over', deck=17, nose=1, stern=1, glacis=12, side=1, engine='front', hatch='one', vane=True, cupola=3, cargo=True),
    'amphibian': dict(track=9, cover='fender', deck=14, nose=0, stern=1, glacis=20, point=8, side=3, engine='mesh', hatch='middle', vane=True),
    'ifv': dict(track=10, cover='skirt', deck=16, nose=1, stern=1, glacis=17, side=2, engine='front', hatch='one'),
    # on wheels
    'wheeled': dict(track=0, tyres=4, cover='none', deck=17, nose=0, stern=1, glacis=20, point=8, side=8, engine='mesh', hatch='pair', ports=True),
    'scout': dict(track=0, tyres=2, cover='none', deck=16, nose=1, stern=1, glacis=15, point=7, side=7, engine='front', hatch='pair', ports=True, cupola=2),
    # wheels in front, tracks behind
    'halftrack': dict(track=9, half=True, tyres=2, cover='fender', deck=17, nose=1, stern=1, glacis=5, side=2, engine='none'),
}


def smooth(x):
    x = np.clip(x, 0, 1)
    return x * x * (3 - 2 * x)


class Hull:
    """One hull's height map in its own frame: row v from the nose back, column u from its left side."""

    def __init__(self, style, rows, cols, code, facing, cut):
        k = self.k = STYLES[style]
        self.style, self.rows, self.cols, self.code, self.facing, self.cut = style, rows, cols, code, facing, cut
        L, B = rows * T, cols * T
        self.L, self.B = L, B
        room = {S: 'back', N: 'front', E: 'left', W: 'right'}[facing]
        m = dict(front=0, back=0, left=0, right=0)
        m[room] = NORTH_ROOM
        v, u = np.mgrid[0:L, 0:B].astype(float)
        v += .5
        u += .5
        f, b = v - m['front'], L - m['back'] - v
        l, r = u - m['left'], B - m['right'] - u
        s = np.minimum(l, r)
        c = np.abs(u - B / 2)                    # out from the centre line
        self.v, self.u, self.f, self.b, self.s, self.c = v, u, f, b, s, c
        self.h = np.full(v.shape, -1.)
        self.mat = np.full(v.shape, NONE)
        self.link = v                            # how far along the track a pixel is
        tw = k['track']
        self.axles = []
        if tw:
            self.tracks(tw)
        if k.get('tyres'):
            self.tyres()
        self.hull(tw)
        if not cut:
            # the plate under a pointed nose, dark: nothing inside shows past it
            under = (f > 0) & (b > 0) & (np.minimum(f, b) < 12) & (c < c[self.body].max())
            if not tw:
                under |= (f > 5) & (b > 1) & (s > 1.5)        # and the chassis between the wheels
            under &= self.mat == NONE
            self.lay(under, 3, DARK)
            self.fittings(tw)
        else:
            self.open_up(tw)

    def lay(self, where, height, mat=None):
        """Raises where to height; a material, when given, covers it."""
        self.h = np.where(where, height, self.h)
        if mat is not None:
            self.mat = np.where(where, mat, self.mat)

    def tracks(self, tw):
        f, b, s = self.f, self.b, self.s
        first = self.L - T + 1 if self.k.get('half') else -1
        on = (s > 0) & (s < tw) & (f > 1) & (b > 1) & (self.v > first)
        ends = np.minimum(np.minimum(f - 1, b - 1), self.v - first)
        self.lay(on, 8 - 5 * (1 - smooth(ends / 6)) - 1.2 * (1 - smooth(s / 1.6)), TRACK)

    def tyres(self):
        """Pairs of wheels under the hull's sides."""
        k, v, s = self.k, self.v, self.s
        # one to a frame on the eight-wheeler, else one at each end
        self.axles = [T * i + 16 for i in range(self.rows) if k['tyres'] > 2 or i in (0, self.rows - 1)]
        if k.get('half'):
            self.axles = [16]
        for at in self.axles:
            on = (np.abs(v - at) < 7.5) & (s > 0) & (s < 9)
            self.lay(on, 9 - 3 * (np.abs(v - at) / 7.5) ** 2, TRACK)

    def hull(self, tw):
        k, f, b, s, c, v = self.k, self.f, self.b, self.s, self.c, self.v
        half = self.B / 2
        deck, nose, stern, gl = k['deck'], k['nose'], k['stern'], k['glacis']
        point = k.get('point', 0)
        # the lower hull between the tracks
        wall = tw if tw else 4
        push = point * np.clip(c / half, 0, 1) ** 1.6
        ff = f - nose - push
        inside = (ff > 0) & (b > stern)
        body = inside & (s > wall)
        cover = k['cover']
        if cover == 'over':
            body |= inside & (s > 3.5) & (ff > gl * .55) & (b > stern + 2)
        if cover == 'none' and tw:
            pass
        rise = np.clip(ff / gl, 0, 1)
        height = 5 + (deck - 5) * rise
        if k.get('step'):
            # a short sloping plate, a flat step, then an upright front
            step = k['step']
            height = np.where(ff < gl, 5 + 4.5 * np.clip(ff / gl, 0, 1), np.where(ff < gl + step, 9.5, deck))
        if k.get('round'):
            height = 5 + (deck - 5) * smooth(rise * .95 + .05)
        lip = (3.5 if cover == 'over' else wall)
        side = k['side']
        fall = np.clip((s - lip) / max(side, .5), 0, 1)
        height = np.minimum(height, 8.5 + (deck - 8.5) * fall) if side > 2 else height - 1.5 * (1 - smooth((s - lip) / 2))
        back = np.clip((b - stern) / 5, 0, 1)
        height = np.minimum(height, deck - 5 * (1 - back))
        if k.get('half'):
            # a narrow bonnet between the front wheels, then the wide armoured box
            bonnet = inside & (s > 11) & (v <= 27)
            box = (s > 1) & (v > 27) & (b > stern)
            body = bonnet | box
            height = np.where(bonnet, np.minimum(9 + 4 * rise, 10 + (s - 11) * 1.2), deck - 2 * (1 - smooth((s - 1) / 2.5)))
            height = np.where(box, np.minimum(height, 12 + 1.2 * (v - 27)), height)
            lip = 1
        self.lay(body, height, PAINT)
        self.ff, self.body, self.lip = ff, body, lip
        # covers over the tracks
        if cover == 'fender':
            if not k.get('half'):
                self.lay((s > 4.5) & (s <= wall) & (f > 5) & (b > 4), 10, PAINT)
        elif cover == 'skirt':
            sk = (s > .5) & (s <= wall) & (f > 7) & (b > 5)
            self.lay(sk, 11 - 1.5 * (1 - smooth(s / 2)), PAINT)
            line = sk & ((np.abs(v % 16 - 8) < .55))
            self.mat = np.where(line, SEAM, self.mat)
            self.mat = np.where(sk & (np.abs(s - (wall - 1)) < .6), SEAM, self.mat)
        elif cover == 'over':
            self.lay((s > 1.5) & (s <= 3.5) & (f > 6) & (b > 5) & (k['track'] > 0), 9, PAINT)

    # ---- pieces laid on the hull

    def box(self, v0, v1, u0, u1, up, mat=PAINT):
        on = (self.v > v0) & (self.v < v1) & (self.u > u0) & (self.u < u1)
        self.lay(on, np.where(on, self.h + up, 0), mat)
        return on

    def disc(self, cv, cu, r, up, mat=PAINT, ring=True):
        d = np.hypot(self.v - cv, self.u - cu)
        on = d < r
        self.lay(on, np.where(on, self.h + up, 0), mat)
        if ring:
            self.mat[(d >= r - .1) & (d < r + .9) & (self.mat == PAINT)] = SEAM
        return on

    def both(self, u):
        """The same place on both sides, by its distance from the left edge."""
        return (u, self.B - u)

    def fittings(self, tw):
        k, f, b, s, c, v, u = self.k, self.f, self.b, self.s, self.c, self.v, self.u
        L, B = self.L, self.B
        mid = B / 2
        paint = lambda: self.mat == PAINT
        gl, nose = k['glacis'], k['nose']
        deck0 = nose + gl + (k.get('step') or 0) + k.get('point', 0) * .3
        inner = max(tw, 9)
        # the edge where the glacis meets the deck
        if not k.get('round') and not k.get('smooth'):
            self.mat[self.body & (np.abs(self.ff - (gl + (k.get('step') or 0))) < .55) & (s > self.lip + 1.5)] = SEAM
        if k.get('step'):
            self.mat[self.body & (np.abs(self.ff - gl) < .55) & (s > self.lip + 1)] = SEAM
        # lamps on the front of the fenders or the glacis
        for x in self.both(inner + 3):
            self.disc(nose + 8 + k.get('point', 0) * .55, x, 2.6, 2, STEEL, ring=False)
            self.disc(nose + 8 + k.get('point', 0) * .55, x, 1.7, 0, LAMP, ring=False)
        # driver's hatch and the hull gun
        hv = min(max(deck0 + 5, 20), 27)
        hatch = k.get('hatch')
        hx = {'pair': (mid - 11, mid + 11), 'one': (mid - 9,), 'middle': (mid,), 'right': (mid + 11,)}.get(hatch, ())
        for x in hx:
            self.disc(hv, x, 4.6, 1.2)
            self.box(hv - 6.6, hv - 5.2, x - 2.5, x + 2.5, .8, GLASS)
        if hatch == 'driver':
            # a big plate hatch in the glacis itself
            on = (np.abs(v - (nose + 11)) < 5) & (np.abs(u - (mid - 8)) < 5.5)
            self.lay(on, np.where(on, self.h + 1.2, 0), PAINT)
            rim = (np.abs(v - (nose + 11)) < 6) & (np.abs(u - (mid - 8)) < 6.5) & ~on & paint()
            self.mat[rim] = SEAM
            self.box(nose + 7.5, nose + 9.5, mid - 11, mid - 9, .5, GLASS)
            self.box(nose + 7.5, nose + 9.5, mid - 7, mid - 5, .5, GLASS)
        if k.get('gun'):
            gv, gx = (nose + gl + 1 if k.get('step') else nose + 11), mid + 9
            self.disc(gv, gx, 3.6, 2.2)
            self.box(gv - 8, gv - 1, gx - .9, gx + .9, 1, DARK)
        if k.get('chevron'):
            on = self.body & (np.abs((f - nose - 6) - (12 - c * .75)) < 1.1) & (c < 15) & (f > nose + 2)
            self.lay(on, np.where(on, self.h + 1.5, 0))
            self.mat[self.body & (np.abs((f - nose - 6) - (13.8 - c * .75)) < .7) & (c < 15) & (f > nose + 2) & paint()] = SEAM
        if k.get('links'):
            # spare track links carried across the nose
            on = self.body & (np.abs(self.ff - (gl * .55)) < 2.4) & (c < 13)
            self.lay(on, np.where(on, self.h + 1, 0), STEEL)
            self.mat[on & (c % 5 < 1)] = DARK
        if k.get('bricks'):
            # reactive armour on both sides of the glacis
            on = self.body & (self.ff > 7) & (self.ff < gl - 2) & (c > 12) & (s > tw + 1)
            self.lay(on, np.where(on, self.h + 1.2, 0))
            self.mat[on & ((c % 6 < 1) | (self.ff % 6 < 1))] = SEAM
        if k.get('vane'):
            on = self.body & (np.abs(self.ff - 7) < 3.4) & (c < mid * .55)
            self.lay(on, np.where(on, self.h + 1, 0))
            self.mat[self.body & (np.abs(np.abs(self.ff - 7) - 3.6) < .5) & (c < mid * .55)] = SEAM
        # ---- the engine deck
        if k.get('half'):
            self.mat[self.body & (f < 4) & (c < mid - 13)] = GRILLE
            self.mat[self.body & (v > 9) & (v < 25) & (c < .55)] = SEAM
            for q in (12, 15, 18):
                self.mat[self.body & (np.abs(v - q) < .55) & (c > mid - 18) & (c < mid - 13)] = SEAM
            for x in (mid - 9, mid + 9):
                self.box(28.5, 30.5, x - 6, x + 6, 0, GLASS)
            self.mat[self.body & (v > 34) & (v % 16 < 1)] = SEAM
        elif k['engine'] == 'front':
            # the grille beside the driver, the deck clear for the squad hatch
            on = (np.abs(v - hv) < 5.5) & (u > mid + 2) & (u < min(mid + 17, B - self.lip - 3))
            self.mat[on & paint()] = GRILLE
            self.mat[on & (v % 3 < 1)] = MESH
            if k.get('cargo') and self.rows > 3:
                self.cargo_hatch()
            else:
                sq = (b > 8) & (b < 27) & (c < 10)
                self.lay(sq, np.where(sq, self.h + 1, 0))
                self.mat[(((np.abs(b - 8) < .6) | (np.abs(b - 27) < .6)) & (c < 10.5)) | ((b > 8) & (b < 27) & ((np.abs(c - 10) < .6) | (c < .6)))] = SEAM
        else:
            self.engine(k['engine'], tw, mid)
        if self.cols >= k.get('cupola', 9):
            self.cupola(42, mid)
        # ---- along the sides
        if k.get('rivets'):
            dots = self.body & paint() & ((np.abs(s - self.lip - 2.2) < .6) & (v % 8 < 1) | (np.abs(self.ff - 2.4) < .6) & (u % 8 < 1) | (np.abs(b - k['stern'] - 2.4) < .6) & (u % 8 < 1))
            self.mat[dots] = SEAM
        if k.get('boxes') and tw:
            for x0, x1 in ((4.5, tw + .5), (B - tw - .5, B - 4.5)):
                on = (v > L - 27) & (v < L - 13) & (u > x0) & (u < x1)
                self.lay(on, np.where(on, 14.5, 0), PAINT)
                self.mat[on & (np.abs(v - (L - 20)) < .6)] = SEAM
        if k.get('drums') == 'side':
            for x in self.both(6):
                on = (np.abs(v - (L - 20)) < 8) & (np.abs(u - x) < 3.2)
                self.lay(on, np.where(on, 10 + 4 * np.sqrt(np.clip(1 - ((u - x) / 3.2) ** 2, 0, 1)), 0), PAINT)
                self.mat[on & (np.abs(np.abs(v - (L - 20)) - 5) < .6)] = SEAM
        elif k.get('drums') == 'rear':
            for x in (mid - 14, mid + 14):
                on = (np.abs(b - 5) < 3.4) & (np.abs(u - x) < 11)
                self.lay(on, np.where(on, 11 + 5 * np.sqrt(np.clip(1 - ((b - 5) / 3.4) ** 2, 0, 1)), 0), PAINT)
                self.mat[on & (np.abs(np.abs(u - x) - 7) < .6)] = SEAM
            on = (np.abs(b - 10.5) < 1.3) & (c < 24)
            self.lay(on, np.where(on, 15.5, 0), WOOD)
        if k.get('ports'):
            for at in np.arange(24, L, 16):
                for x in self.both(self.lip + 5):
                    self.disc(at, x, 1.5, .6, STEEL, ring=False)
        # hatches and doors in the sides show as a plate on the deck's edge
        if self.code in 'do':
            for x0, x1 in ((self.lip + 1.5, self.lip + 9), (B - self.lip - 9, B - self.lip - 1.5)):
                at = v % T
                on = (at > 8) & (at < 24) & (u > x0) & (u < x1) & self.body & (np.isin(self.mat, (PAINT, SEAM)))
                rim = on & ((at < 9) | (at > 23) | (u < x0 + 1) | (u > x1 - 1))
                self.mat[rim] = SEAM
                if self.code == 'o':
                    # the lid stands up behind the hole
                    self.mat[on & ~rim & (at < 19)] = DARK
                    self.lay(on & (at >= 19) & (at < 21.5), k['deck'] + 5, PAINT)
                else:
                    self.mat[on & (np.abs(at - 16) < 1.5) & (np.abs(u - (x0 + x1) / 2) < .8)] = STEEL

    def cupola(self, at, mid):
        """The commander's hatch in its ring of vision blocks. Its height leans it a third of a tile over: it stays within the first two rows, which always meet."""
        self.disc(at, mid, 8, 1.6)
        for turn in range(8):
            y, x = at + 6.3 * math.sin(math.pi * (turn + .5) / 4), mid + 6.3 * math.cos(math.pi * (turn + .5) / 4)
            self.disc(y, x, 1.5, .6, GLASS, ring=False)
        self.disc(at, mid, 4.4, 1.4)
        self.box(at + 4, at + 5.8, mid - 2, mid + 2, .4, STEEL)          # the hinge
        self.box(at - 2.6, at - 1.4, mid - 1.6, mid + 1.6, .6, STEEL)      # and the handle

    def cargo_hatch(self):
        """The long hatch over the squad, with the crew's shovel and bar beside it, all within the last two rows."""
        b, c, u, B = self.b, self.c, self.u, self.B
        lid = (b > 9) & (b < 51) & (c < 14)
        self.lay(lid, np.where(lid, self.h + 1.4, 0))
        self.mat[(b > 8) & (b < 52) & (c < 15) & ~lid] = SEAM
        well = (b > 13) & (b < 47) & (c < 10)
        self.lay(well, np.where(well, self.h - .9, 0))
        for q in (18, 42):
            for x in (B / 2 - 15.5, B / 2 + 15.5):
                on = (np.abs(b - q) < 2) & (np.abs(u - x) < 1.6)
                self.lay(on, np.where(on, self.h + 1.2, 0), STEEL)
        on = (np.abs(b - 46.8) < .8) & (c < 3)
        self.lay(on, np.where(on, self.h + 1, 0), STEEL)
        if self.code != 'w':
            return
        out = self.lip + 5
        for x, wood in ((out, True), (B - out, False)):
            on = (np.abs(u - x) < .8) & (b > 27) & (b < 50)
            self.lay(on, np.where(on, self.h + 1, 0), WOOD if wood else STEEL)
            on = (np.abs(u - x) < (2 if wood else 1.3)) & (b > 21 if wood else b > 48) & (b < 28 if wood else b < 51)
            self.lay(on, np.where(on, self.h + 1, 0), STEEL)

    def engine(self, kind, tw, mid):
        b, c, u, v, B = self.b, self.c, self.u, self.v, self.B
        lip = max(self.lip + 3, tw + 1.5) if self.k['cover'] != 'over' else self.lip + 5
        room = mid - lip                            # half the width the louvres have
        ok = np.isin(self.mat, (PAINT, SEAM)) & self.body
        if kind == 'louvres':
            for x in (mid - room * .52, mid + room * .52):
                on = ok & (b > 9) & (b < 24) & (np.abs(u - x) < room * .38)
                self.mat[on] = GRILLE
                self.mat[on & (v % 3 < 1)] = MESH
            self.mat[ok & (np.abs(b - 27) < .55) & (c < room)] = SEAM
        elif kind == 'slats':
            on = ok & (b > 9) & (b < 23) & (c < room * .72)
            self.mat[on] = GRILLE
            self.mat[on & (v % 3 < 1)] = MESH
            self.mat[on & (c < .6)] = PAINT
        elif kind == 'doors':
            self.mat[ok & (((np.abs(b - 9) < .55) | (np.abs(b - 26) < .55)) & (c < room * .8) | (b > 9) & (b < 26) & ((np.abs(c - room * .8) < .55) | (c < .55)))] = SEAM
            on = ok & (b > 21) & (b < 24) & (c > 3) & (c < room * .7)
            self.mat[on] = GRILLE
        elif kind == 'mesh':
            on = ok & (b > 11) & (b < 18) & (c < room * .8)
            self.mat[on] = MESH
            self.mat[on & (v % 3 < 1)] = GRILLE
            for x in (mid - room * .45, mid + room * .45):
                self.mat[ok & (((np.abs(b - 20.5) < .55) | (np.abs(b - 28) < .55)) & (np.abs(u - x) < 7) | (b > 20.5) & (b < 28) & (np.abs(np.abs(u - x) - 7) < .55))] = SEAM
        elif kind == 'fans':
            for x in (mid - room * .5, mid + room * .5):
                d = np.hypot(b - 16, u - x)
                self.mat[ok & (d < 8)] = GRILLE
                self.mat[ok & (d < 8) & (np.abs(d % 3 - 1) < .5)] = MESH
                self.mat[ok & (d < 1.5)] = STEEL
                self.mat[ok & (d >= 8) & (d < 9)] = SEAM
        elif kind == 'turbine':
            on = ok & (b > 4) & (b < 13) & (c < room * .85)
            self.mat[on] = GRILLE
            self.mat[on & (u % 4 < 1)] = MESH
            self.mat[ok & (np.abs(b - 24) < .55) & (c < room * .9)] = SEAM
            self.mat[ok & (b > 13) & (b < 24) & (np.abs(c - room * .45) < .55)] = SEAM
        ex = self.k.get('exhaust')
        if ex == 'pipe':
            on = (np.abs(b - 4.5) < 2) & (c < 13)
            self.lay(on, np.where(on, 11 + 2 * np.sqrt(np.clip(1 - ((b - 4.5) / 2) ** 2, 0, 1)), 0), STEEL)
        elif ex == 'twin':
            for x in (mid - 8, mid + 8):
                on = (b > 1.5) & (b < 8) & (np.abs(u - x) < 2)
                self.lay(on, np.where(on, 12, 0), STEEL)
                self.mat[on & (b < 3)] = DARK

    def open_up(self, tw):
        """The deck cut away over the crew: the tracks, the sides and the front plate stay."""
        f, b, s, k = self.f, self.b, self.s, self.k
        rim = 8.5 if tw else 7.5
        half = k.get('half')
        # the sides are cut low so the crew's places show
        self.h = np.where(self.body, np.minimum(self.h, 11), self.h)
        gone = (s > rim) & (self.ff > 5) & (b > k['stern'] + 3)
        lip = ~gone & (s > rim - 1.6) & (self.ff > 3.6) & (b > k['stern'] + 1.6)
        if half:
            gone = gone & ((s > 13.5) | (self.v > 31)) & ~((self.v > 24) & (self.v < 31))
            lip = lip & (self.v > 30)
        self.lay(lip, 10, PAINT)
        self.lay(gone, 0, HOLE)

    # ------------------------------------------------------------------ drawing

    def face(self, z, vi, ui, side):
        """The material of an upright face at height z, on the near side of the hull."""
        k, v, s, u = self.k, self.v[vi, ui], self.s[vi, ui], self.u[vi, ui]
        tw = k['track']
        if side in ('left', 'right'):
            if tw and not (k.get('half') and v < self.L - T):
                if k['cover'] == 'skirt' and 7 < self.f[vi, ui] and self.b[vi, ui] > 5:
                    if z > 3:
                        return SEAM if abs(v % 16 - 8) < .55 else PAINT
                if z > 7.6:
                    return TRACK if self.h[vi, ui] < 9 else PAINT
                # road wheels between the runs of the track
                x = (v % 16) - 8
                far = math.hypot(x, (z - 3.6) * 1.3)
                if z < 1.2:
                    return TRACK
                return HUB if far < 2.2 else WHEEL if far < 6 else DARK
            for at in self.axles:
                far = math.hypot(v - at, (z - 5) * 1.15)
                if far < 7.2:
                    return HUB if far < 3 else WHEEL
            return PAINT if z > (0 if k.get('half') else 4) else NONE
        if k.get('half') and side == 'front':
            return TRACK if s < 9 else (GRILLE if s > 14 and 3 < z < 9 else PAINT if z > 2 else DARK)
        if tw and s < tw:
            return TRACK if (z < 8.6 or self.mat[vi, ui] == TRACK) else PAINT
        if not tw and s < 8 and z < 8:
            return TRACK
        if z < 2:
            return DARK if s > tw else NONE
        if side == 'back' and tw < s < tw + 4 and 5 < z < 8:
            return TAIL
        return PAINT

    def draw(self):
        """The picture in world pixels: materials, shades and how far along the track each pixel is."""
        d = self.facing
        turn = {N: lambda a: a, S: lambda a: a[::-1, ::-1], E: lambda a: np.transpose(a)[:, ::-1], W: lambda a: np.transpose(a)[::-1, :]}[d]
        h, mat = turn(self.h), turn(self.mat)
        grid = np.mgrid[0:self.L, 0:self.B]
        vi, ui = turn(grid[0]), turn(grid[1])
        H, Wd = h.shape
        near = {S: 'front', N: 'back', E: 'right', W: 'left'}[d]
        pad = np.pad(np.where(h < 0, 0, h), 1, mode='edge')
        gy = np.clip((pad[2:, 1:-1] - pad[:-2, 1:-1]) / 2, -2.5, 2.5)
        gx = np.clip((pad[1:-1, 2:] - pad[1:-1, :-2]) / 2, -2.5, 2.5)
        light = np.clip(1 + .13 * gy + .08 * gx + .012 * (h - 12), .62, 1.16)
        self.out = np.full((H, Wd), NONE)
        self.shade = np.zeros((H, Wd))
        self.run = np.zeros((H, Wd))
        self.isface = np.zeros((H, Wd), bool)
        along = self.link

        def put(y, x, m, sh, run, face):
            if 0 <= y < H and m != NONE:
                self.out[y, x], self.shade[y, x], self.run[y, x], self.isface[y, x] = m, sh, run, face
        for y in range(H):
            for x in range(Wd):
                hh, m = h[y, x], mat[y, x]
                if m in (NONE, HOLE):
                    continue
                top = int(round(y - RISE * hh))
                lower = y + 1 >= H or mat[y + 1, x] in (NONE, HOLE)
                foot = 0 if lower else h[y + 1, x]
                a, b = vi[y, x], ui[y, x]
                if hh - foot > 1.5:
                    inner = y + 1 < H and mat[y + 1, x] == HOLE
                    for yy in range(top + 1, int(round(y - RISE * foot)) + 1):
                        z = min(max((y - yy) / RISE, foot), hh)
                        if inner:
                            fm, sh = (DARK if z > hh - 4.5 else NONE), .9
                        elif foot > 3:
                            fm, sh = (m if m != SEAM else PAINT), .72
                        else:
                            fm = self.face(z, a, b, near)
                            sh = .68 + .10 * (z / 14)
                        put(yy, x, fm, sh, yy if near in ('front', 'back') else along[a, b], True)
                put(top, x, m, light[y, x], along[a, b], False)
        # pinholes the projection leaves on rising slopes
        for x in range(Wd):
            for y in range(1, H - 1):
                if self.out[y, x] == NONE and self.out[y - 1, x] != NONE and self.out[y + 1, x] != NONE and mat[min(y + 6, H - 1), x] != HOLE:
                    self.out[y, x], self.shade[y, x], self.run[y, x] = self.out[y - 1, x], self.shade[y - 1, x], self.run[y - 1, x]
        solid = self.out != NONE
        p = np.pad(solid, 1)
        self.edge = solid & ~(p[2:, 1:-1] & p[:-2, 1:-1] & p[1:-1, 2:] & p[1:-1, :-2])
        return self

    def layers(self):
        """paint, trim, and the tracks at each step of a link, as RGBA arrays."""
        H, Wd = self.out.shape
        paint, trim = np.zeros((H, Wd, 4), np.uint8), np.zeros((H, Wd, 4), np.uint8)
        dim = np.where(self.edge, .45, 1.)
        painted = np.isin(self.out, (PAINT, SEAM))
        grey = np.clip(216 * self.shade * dim, 40, 255).astype(np.uint8)
        for i in range(3):
            paint[..., i][painted] = grey[painted]
        paint[..., 3][painted] = 255
        trim[self.out == SEAM] = (0, 0, 0, 118)
        shine = (self.out == PAINT) & (self.shade > 1.03) & ~self.edge
        trim[shine] = (255, 255, 255, 0)
        trim[..., 3][shine] = np.clip((self.shade[shine] - 1.03) * 430, 0, 62).astype(np.uint8)
        for m, rgb in FLAT.items():
            on = self.out == m
            for i in range(3):
                trim[..., i][on] = np.clip(rgb[i] * np.clip(self.shade[on], .6, 1.2) * dim[on], 0, 255).astype(np.uint8)
            trim[..., 3][on] = 255
        tracks = []
        on = self.out == TRACK
        light, dark = (TRACK_TOP, TRACK_GAP) if self.k['track'] else (TYRE_TOP, TYRE_GAP)
        for step in range(LINK):
            t = np.zeros((H, Wd, 4), np.uint8)
            gap = ((self.run + step) % LINK) < 1.2
            for i in range(3):
                rgb = np.where(gap, dark[i], light[i])
                t[..., i][on] = np.clip(rgb * np.clip(self.shade, .6, 1.15) * dim, 0, 255).astype(np.uint8)[on]
            t[..., 3][on] = 255
            tracks.append(t)
        return paint, trim, tracks

    def floor(self):
        """The plates the crew stand on, sound and holed: under the hull only."""
        turn = {N: lambda a: a, S: lambda a: a[::-1, ::-1], E: lambda a: np.transpose(a)[:, ::-1], W: lambda a: np.transpose(a)[::-1, :]}[self.facing]
        under = turn(np.isin(self.mat, (HOLE,)) | (self.mat == PAINT) & self.body)
        under = under & (turn(self.mat == HOLE) | (self.out != NONE))
        v, u = turn(self.v), turn(self.u)
        out = np.zeros((*under.shape, 4), np.uint8)
        out[under] = (70, 71, 73, 255)
        out[under & ((v % T < 1) | (u % T < 1))] = (58, 59, 61, 255)
        out[under & (np.hypot(v % 16 - 3.5, u % 16 - 3.5) < .8)] = (86, 87, 89, 255)
        # the inside of the far wall, down to the plates
        for x in range(under.shape[1]):
            for y in np.flatnonzero(under[1:, x] & ~under[:-1, x]):
                while y > 0 and self.out[y, x] == NONE:
                    out[y, x] = (46, 47, 49, 255)
                    y -= 1
        burnt = out.copy()
        a, b = v % T - 16, u % T - 16
        far = np.hypot(a, b) + 2.2 * np.sin(np.arctan2(a, b) * 5)
        burnt[under & (far < 12)] = (48, 46, 45, 255)
        burnt[under & (far < 6)] = (16, 15, 15, 255)
        return out, burnt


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


def thrown(tile, facing):
    """A track tile with its links broken: a gap in the middle and a loose end."""
    out = tile.copy()
    y, x = np.mgrid[0:T, 0:T]
    a, q = (y, x) if facing in (N, S) else (x, y)
    out[(a > 11 + (q * 5) % 4) & (a < 21 - (q * 3) % 4)] = 0
    return out


def hulls(style):
    """({state: {dir: [frames]}} seen from outside, the same for the crew) for one style."""
    whole, open_ = {}, {}
    for order, cols in (('fob', 2), ('fob', 3), ('famzb', 2), ('famzb', 3)):
        rows = len(order)
        for code in 'wdo':
            for facing in DIRS:
                for cut, out in ((False, whole), (True, open_)):
                    if cut and code != 'w':
                        continue
                    made = Hull(style, rows, cols, code, facing, cut).draw()
                    paint, trim, tracks = made.layers()
                    floor = made.floor() if cut else None
                    for i, row in enumerate(order):
                        for j, col in enumerate('lr' if cols == 2 else 'lmr'):
                            if col == 'm' and code != 'w':
                                continue
                            name = f'{row}{cols}_{col}{code}'
                            put = lambda layer, frames: out.setdefault(f'{name}_{layer}', {}).__setitem__(facing, frames)
                            cutout = lambda arr: cell(arr, facing, i, j, rows, cols)
                            put('p', [cutout(paint)])
                            put('t', [cutout(trim)])
                            if cut:
                                put('f', [cutout(floor[0])])
                                put('fx', [cutout(floor[1])])
                            if col != 'm' and cut:
                                run = [cutout(t) for t in tracks]
                                put('k', run[:1])
                                # a track's top runs forward
                                put('km', run if facing in (N, W) else run[::-1])
                                put('kx', [thrown(run[0], facing)])
    return whole, open_


def save(states, path, check):
    """Writes (or, checking, compares) one sheet. Returns TRUE when it was already up to date."""
    names = sorted(states)
    wide = 32
    count = sum(4 * len(states[n][S]) for n in names)
    sheet = np.zeros((math.ceil(count / wide) * T, wide * T, 4), np.uint8)
    text = ['# BEGIN DMI', 'version = 4.0', f'\twidth = {T}', f'\theight = {T}']
    n = 0
    for name in names:
        frames = len(states[name][S])
        text += [f'state = "{name}"', '\tdirs = 4', f'\tframes = {frames}']
        if frames > 1:
            text.append('\tdelay = ' + ','.join(['0.8'] * frames))
        for k in range(frames):
            for d in DIRS:
                y, x = n // wide * T, n % wide * T
                art = states[name][d][k].copy()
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
    good = True
    for style in STYLES:
        whole, open_ = hulls(style)
        for states, name in ((whole, f'{style}.dmi'), (open_, f'{style}_open.dmi')):
            if not save(states, SHEETS / name, check):
                print('stale:', name)
                good = False
            elif not check:
                print(name, len(states), 'states')
    if check and good:
        print('armour bodies are up to date')
    return 0 if good else 1


if __name__ == '__main__':
    sys.exit(main())
