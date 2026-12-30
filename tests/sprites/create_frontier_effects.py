#!/usr/bin/env python3
"""Draws what the Frontier mode's machines give off: shield dome, smoke, landing dust, landing marks, jets, shots and grapple.

Everything is slow and soft: a loop changes by a shade or two between pictures and nothing flashes.
States with a "-0" at the end are for the 2.5D view, where the ground shows more of its depth.

  python3 tests/sprites/create_frontier_effects.py            writes the icons
  python3 tests/sprites/create_frontier_effects.py --check    compares them with what it draws
"""
from __future__ import annotations

import argparse
import math
import sys
from concurrent.futures import ProcessPoolExecutor

import numpy as np
from PIL import Image

from solid_figures import DIRS, FLAT, FLOOR, TILTED, Figure, Sheet, mix, write_or_check

SHIELD, SPARK = (126, 196, 236), (206, 238, 252)
SMOKE, SOOT, DUST = (150, 158, 170), (62, 62, 68), (170, 156, 132)
AMBER, EMBER, FLAME, CORE = (246, 184, 92), (228, 122, 60), (244, 150, 66), (255, 226, 160)
FINE = 3


class Canvas:
    """A picture mixed from soft shapes, drawn FINE times as large."""

    def __init__(self, wide, high):
        self.wide, self.high = wide, high
        self.y, self.x = np.mgrid[0:high * FINE, 0:wide * FINE] / FINE + 0.5 / FINE
        self.colour = np.zeros((high * FINE, wide * FINE, 3))
        self.alpha = np.zeros((high * FINE, wide * FINE))

    def put(self, shape, colour, alpha):
        """Lays colour over the picture where shape (0 to 1) is, as strong as alpha (0 to 255)."""
        over = np.clip(shape, 0, 1) * alpha / 255
        whole = over + self.alpha * (1 - over)
        self.colour = np.where(whole[..., None] > 0, (np.asarray(colour) * over[..., None] + self.colour * (self.alpha * (1 - over))[..., None]) / np.maximum(whole, 1e-9)[..., None], self.colour)
        self.alpha = whole

    def disc(self, x, y, rx, ry, colour, alpha, soft=0.12):
        far = np.hypot((self.x - x) / rx, (self.y - y) / ry)
        self.put((1 - far) / soft, colour, alpha)

    def ring(self, x, y, rx, ry, wide, colour, alpha, keep=None):
        far = np.hypot((self.x - x) / rx, (self.y - y) / ry)
        shape = 1.5 - np.abs(far - 1) * min(rx, ry) / wide * 1.5
        self.put(shape * (1 if keep is None else keep), colour, alpha)

    def line(self, points, wide, colour, alpha):
        for (x0, y0), (x1, y1) in zip(points, points[1:]):
            dx, dy = x1 - x0, y1 - y0
            t = np.clip(((self.x - x0) * dx + (self.y - y0) * dy) / (dx * dx + dy * dy or 1), 0, 1)
            self.put(1.5 - np.hypot(self.x - x0 - t * dx, self.y - y0 - t * dy) / wide * 1.5, colour, alpha)

    def picture(self, tones=24):
        cut = lambda grid: grid.reshape(self.high, FINE, self.wide, FINE, -1).mean((1, 3))
        alpha = cut(self.alpha)
        colour = cut(self.colour * self.alpha[..., None]) / np.maximum(alpha, 1e-9)
        # Few steps of strength keep the look flat, and the files small.
        alpha = np.round(alpha * tones) / tones * 255
        out = np.concatenate((np.where(alpha > 0, np.clip(np.round(colour / 6) * 6, 0, 255), 0), alpha), -1)
        return Image.fromarray(np.round(out).astype(np.uint8), "RGBA")


def places(count, seed):
    return np.random.default_rng(seed).random((count, 4))


LARGE, LARGE_FOOT = (176, 184), 52  # of what stands round a Titan, and how far up it the middle of its tile's floor is
SMALL, SMALL_FOOT = (64, 64), 16
GROUND = (96, 96)


def dome(step, frames, tilt):
    c = Canvas(*LARGE)
    mid, floor = LARGE[0] / 2, LARGE[1] - LARGE_FOOT
    wide, high, deep = 74, 116, 74 * tilt
    above = c.y < floor
    far = np.where(above, np.hypot((c.x - mid) / wide, (c.y - floor) / high), np.hypot((c.x - mid) / wide, (c.y - floor) / deep))
    breath = 0.5 + 0.5 * math.sin(2 * math.pi * step / frames)
    c.put((1 - far) * 30, SHIELD, 26 + 5 * breath)
    c.put(np.clip((far - 0.6) / 0.4, 0, 1) ** 2 * (far < 1), SHIELD, 74 + 8 * breath)  # thicker toward its rim, where the shell is seen on edge
    c.put(1.4 - np.abs(far - 0.985) * wide / 1.1, SPARK, 150)
    c.ring(mid, floor, wide - 1, deep - 1, 0.9, SPARK, 90)  # where it meets the ground
    # Two rings round it at rest, and a soft shine on the upper left.
    for up in (0.42, 0.74):
        r = math.sqrt(1 - up * up)
        c.ring(mid, floor - high * up, wide * r, wide * r * tilt, 0.8, SPARK, 38, keep=c.y > floor - high * up)
    c.disc(mid - 34, floor - 74, 11, 20, SPARK, 40 + 10 * breath, soft=1.0)
    return c.picture()


def arc(rng, x, y, long, way):
    points = [(x, y)]
    for _ in range(4):
        way += rng.uniform(-0.9, 0.9)
        x, y = x + math.cos(way) * long / 4, y + math.sin(way) * long / 4
        points.append((x, y))
    return points


def smoke(step, frames, tilt):
    """Electric smoke: a low bank of puffs that turn over, with thin sparks that come and go."""
    c = Canvas(*LARGE)
    mid, floor = LARGE[0] / 2, LARGE[1] - LARGE_FOOT
    puffs = []
    for i, (a, b, d, e) in enumerate(places(34, 5)):
        t = (step / frames + a) % 1
        round_ = 2 * math.pi * (i / 34) + 0.5 * t
        r = 12 + 46 * b
        x, back = mid + math.cos(round_) * r, math.sin(round_) * r
        up = 6 + 46 * d * (0.35 + 0.65 * t)
        size = (12 + 12 * e) * (0.55 + 0.45 * math.sin(math.pi * t))
        puffs.append((back, x, floor + back * tilt - up, size, math.sin(math.pi * t), d))
    for back, x, y, size, there, d in sorted(puffs):
        c.disc(x, y, size, size * 0.86, mix(SMOKE, (92, 104, 122), d), 190 * there, soft=0.35)
        c.disc(x - size * 0.2, y - size * 0.24, size * 0.62, size * 0.5, mix(SMOKE, (226, 232, 240), 0.5), 70 * there, soft=0.6)
    for i in range(5):
        rng = np.random.default_rng(100 + i)
        t = (step / frames * 2 + i / 5) % 1
        there = max(0, math.sin(math.pi * t)) ** 2
        c.line(arc(rng, mid + rng.uniform(-48, 48), floor - rng.uniform(4, 52), 30, rng.uniform(0, 6.28)), 0.9, SPARK, 170 * there)
    return c.picture(16)


def burning(step, frames, tilt):
    """Dark smoke and a few embers off a broken hull."""
    c = Canvas(*LARGE)
    mid, floor = LARGE[0] / 2, LARGE[1] - LARGE_FOOT
    for i, (a, b, d, e) in enumerate(places(16, 11)):
        t = (step / frames + a) % 1
        x = mid + (b - 0.5) * 34 + math.sin(2 * math.pi * (t + e)) * 5 + 14 * t
        y = floor - 58 - 62 * t
        size = 5 + 13 * t + 4 * d
        c.disc(x, y, size, size * 0.9, mix(SOOT, SMOKE, 0.55 * t), 165 * math.sin(math.pi * min(1, t * 1.05)) * (1 - 0.45 * t), soft=0.45)
    for i, (a, b, d, e) in enumerate(places(9, 23)):
        t = (step / frames + a) % 1
        x, y = mid + (b - 0.5) * 48 + 7 * math.sin(2 * math.pi * (t + d)), floor - 34 - 60 * t
        c.disc(x, y, 1.3, 1.3, mix(FLAME, EMBER, t), 235 * math.sin(math.pi * t), soft=0.6)
    return c.picture(16)


def dust(step, frames, tilt):
    """The ring of dust something heavy throws up as it lands. Shown once."""
    c = Canvas(*LARGE)
    mid, floor = LARGE[0] / 2, LARGE[1] - LARGE_FOOT
    t = (step + 0.6) / frames
    out = 1 - (1 - t) ** 2.2
    puffs = []
    for i, (a, b, d, e) in enumerate(places(40, 31)):
        round_ = 2 * math.pi * (i + 0.6 * a) / 40
        r = 16 + (44 + 20 * b) * out
        back = math.sin(round_) * r
        puffs.append((back, mid + math.cos(round_) * r, floor + back * tilt - (3 + 22 * d) * out * (1.25 - 0.45 * t), (5 + 7 * e) * (0.6 + 0.9 * out), d))
    for back, x, y, size, d in sorted(puffs):
        c.disc(x, y, size, size * 0.8, mix(DUST, (112, 102, 88), d * 0.7), 205 * (1 - t) ** 0.8, soft=0.4)
    return c.picture(16)


def beacon(step, frames):
    """Where something will land: a ring that closes slowly, and four marks that point at the middle. It lies on the ground."""
    c = Canvas(*GROUND)
    mid = GROUND[0] / 2
    t = step / frames
    glow = 0.5 + 0.5 * math.cos(2 * math.pi * t)
    c.disc(mid, mid, 41, 41, AMBER, 26 + 8 * glow, soft=0.05)
    c.ring(mid, mid, 41, 41, 1.6, AMBER, 215)
    c.ring(mid, mid, 38 - 26 * t, 38 - 26 * t, 1.1, AMBER, 120 * math.sin(math.pi * t))
    c.ring(mid, mid, 9, 9, 1.2, AMBER, 190)
    for quarter in range(4):
        a = math.pi / 2 * quarter
        turn = lambda p, q: (mid + p * math.cos(a) - q * math.sin(a), mid + p * math.sin(a) + q * math.cos(a))
        for r in (17, 25):
            c.line([turn(r + 6, -7), turn(r, 0), turn(r + 6, 7)], 1.5, mix(AMBER, CORE, 0.4), 170 + 40 * glow)
    return c.picture()


def scorch():
    """The mark a landing leaves on the ground."""
    c = Canvas(*GROUND)
    mid = GROUND[0] / 2
    for i, (a, b, d, e) in enumerate(places(26, 47)):
        round_, r = 2 * math.pi * i / 26, 8 + 20 * b
        c.disc(mid + math.cos(round_) * r, mid + math.sin(round_) * r, 7 + 6 * d, 7 + 6 * e, (40, 36, 34), 60, soft=0.7)
    c.disc(mid, mid, 26, 26, (34, 31, 30), 110, soft=0.8)
    return c.picture(12)


def wave(step, frames):
    """The ring a Titan's core sends out over the ground. White, so that each Titan gives it its own colour. Shown once."""
    c = Canvas(*GROUND)
    mid = GROUND[0] / 2
    t = (step + 1) / frames
    r = 45 * (1 - (1 - t) ** 1.8)
    left = 1 - t ** 2
    c.disc(mid, mid, r, r, (235, 240, 245), 46 * left, soft=0.9)
    c.ring(mid, mid, r, r, 2.6, (250, 252, 255), 190 * left)
    c.ring(mid, mid, r * 0.72, r * 0.72, 1.4, (240, 244, 250), 100 * left)
    return c.picture(20)


def boost(step, frames):
    """The two short flames of a jumpkit, under whoever wears it."""
    c = Canvas(*SMALL)
    mid, floor = SMALL[0] / 2, SMALL[1] - SMALL_FOOT
    long = 11 + 1.6 * math.sin(2 * math.pi * step / frames)
    for side in (-1, 1):
        x, top = mid + side * 4, floor - 9
        for reach, wide, colour in ((1, 2.8, FLAME), (0.62, 1.7, CORE)):
            t = np.clip((c.y - top) / (long * reach), 0, 1)
            shape = (1 - np.abs(c.x - x) / np.maximum(wide * (1 - t) ** 0.7, 0.01)) * 2.5
            c.put(np.where((c.y >= top) & (c.y <= top + long * reach), shape, 0), colour, 225)
    c.disc(mid, floor + 3, 11, 4, DUST, 70, soft=0.9)
    return c.picture(20)


def puff(step, frames):
    """A little dust kicked up by a boot, a slide or a jumpkit. Shown once."""
    c = Canvas(*SMALL)
    mid, floor = SMALL[0] / 2, SMALL[1] - SMALL_FOOT
    t = (step + 0.6) / frames
    for i, (a, b, d, e) in enumerate(places(9, 61)):
        out = (4 + 12 * b) * (1 - (1 - t) ** 2)
        round_ = 2 * math.pi * i / 9 + a
        size = 2.4 + 4.6 * t + 1.6 * d
        c.disc(mid + math.cos(round_) * out, floor + math.sin(round_) * out * 0.4 - (2 + 6 * e) * t, size, size * 0.8, mix(DUST, SMOKE, 0.35 * e), 150 * (1 - t) ** 1.2, soft=0.6)
    return c.picture(16)


def burst(step, frames):
    """A grenade or a rocket going off: a ball of fire that turns to smoke. Shown once."""
    c = Canvas(*SMALL)
    mid, up = SMALL[0] / 2, SMALL[1] - SMALL_FOOT - 12
    t = (step + 0.8) / frames
    grown = 1 - (1 - t) ** 2.4
    for i, (a, b, d, e) in enumerate(places(12, 71)):
        round_ = 2 * math.pi * i / 12 + a
        out = (5 + 11 * b) * grown
        size = 3 + 6 * grown + 2 * d
        c.disc(mid + math.cos(round_) * out, up + math.sin(round_) * out * 0.8 - 7 * t, size, size * 0.9, mix(SOOT, (150, 146, 140), 0.3 + 0.5 * t), 170 * math.sin(math.pi * min(1, 0.25 + t * 0.75)), soft=0.5)
    hot = max(0, 1 - t * 1.5)
    c.disc(mid, up - 3 * t, 5 + 11 * grown, 5 + 10 * grown, FLAME, 230 * hot, soft=0.5)
    c.disc(mid, up - 3 * t, 3 + 6 * grown, 3 + 5 * grown, CORE, 240 * hot, soft=0.5)
    return c.picture(20)


def ping(step, frames):
    """A sweep of a pulse blade over the ground: one ring that goes out. Shown once."""
    c = Canvas(*GROUND)
    mid = GROUND[0] / 2
    t = (step + 1) / frames
    c.ring(mid, mid, 45 * t, 45 * t, 1.8, SHIELD, 200 * (1 - t ** 3))
    return c.picture(20)


def hook():
    c = Canvas(32, 32)
    c.disc(16, 16, 2.6, 2.6, (64, 68, 76), 255, soft=0.3)
    for a in (-0.7, 0.7, math.pi - 0.7, math.pi + 0.7):
        c.line([(16, 16), (16 + 5.5 * math.sin(a), 16 - 5.5 * math.cos(a))], 1.0, (150, 156, 164), 255)
    return c.picture(8)


def line():
    """One tile of grapple line, lying east to west. The game stretches and turns it."""
    c = Canvas(32, 32)
    c.line([(-2, 16), (34, 16)], 1.3, (52, 56, 62), 255)
    c.line([(-2, 15.6), (34, 15.6)], 0.5, (176, 182, 190), 230)
    return c.picture(8)


def shot(kind, step=0, frames=1):
    """A shot on its way, around the middle of its picture."""
    c = Canvas(32, 32)
    if kind == "round":
        c.disc(16, 16, 3.4, 3.4, FLAME, 120, soft=0.7)
        c.disc(16, 16, 1.9, 1.9, CORE, 255, soft=0.3)
    elif kind == "plasma":
        c.disc(16, 16, 8, 8, (240, 96, 74), 110, soft=0.8)
        c.disc(16, 16, 5, 5, (248, 132, 96), 235, soft=0.25)
        c.disc(16, 16, 2.8, 2.8, CORE, 255, soft=0.4)
    elif kind == "sphere":
        round_ = 2 * math.pi * step / frames
        c.disc(16, 16, 11, 11, SHIELD, 90, soft=0.9)
        c.disc(16, 16, 6, 6, SHIELD, 235, soft=0.2)
        c.disc(16, 16, 3.6, 3.6, SPARK, 255, soft=0.4)
        for i in range(3):  # sparks that creep round it
            a = round_ / 3 + i * 2 * math.pi / 3
            c.line([(16 + r * math.cos(a + bend), 16 + r * math.sin(a + bend)) for r, bend in ((5, 0), (8, 0.35), (10.5, 0.1), (13, 0.45))], 0.9, SPARK, 215)
    else:
        c.disc(16, 16, 3.2, 3.2, (58, 62, 70), 255, soft=0.3)
        c.disc(16, 16, 1.4, 1.4, AMBER, 255, soft=0.3)
    return c.picture(12)


def rocket(turned, tilt):
    """A rocket with its flame, nose first."""
    f = Figure()
    at = FLOOR.move(0, 0, 0)
    f.cylinder(at, 1.8, -5, 5, (112, 120, 104), way="a")
    f.cylinder(at, 1.8, 5, 9, (196, 84, 58), 0.3, way="a")
    for turn in (0, 90):
        f.slab(at.turn(roll=turn), ((-6, -3.6), (-6, 3.6), (-3, 1.6), (-3, -1.6)), -0.4, 0.4, (74, 78, 86), way="u")
    f.cylinder(at, 1.5, -9, -5, CORE, 1.7, way="a", glow=True)
    f.cylinder(at, 1.7, -14, -9, FLAME, 0.3, way="a", glow=True)
    return f.view(turned, (32, 32), 16, tilt)


def beam():
    """One tile of a charge rifle's beam, lying east to west. The game stretches and turns it."""
    c = Canvas(32, 32)
    c.line([(-3, 16), (35, 16)], 4.2, SHIELD, 110)
    c.line([(-3, 16), (35, 16)], 1.7, SPARK, 245)
    return c.picture(8)


def mark(kind):
    """What the squad is wanted for, painted in light on the ground."""
    c = Canvas(32, 32)
    colour = {"breach": AMBER, "perch": (142, 212, 140), "slice": SHIELD, "blast": (236, 118, 92), "done": (150, 156, 164)}[kind]
    c.disc(16, 16, 14.5, 14.5, (26, 30, 36), 90, soft=0.1)
    for quarter in range(4):  # a ring with four gaps
        a = quarter * math.pi / 2 + math.pi / 4
        turn = np.arctan2(c.y - 16, c.x - 16)
        near = np.abs((turn - a + math.pi) % (2 * math.pi) - math.pi)
        c.ring(16, 16, 13, 13, 1.6, colour, 230, keep=near < 0.62)
    if kind == "breach":  # a charge with its wire
        for y in (14, 16, 18, 20):
            c.line([(11, y), (20, y)], 1.7, colour, 235)
        c.line([(15.5, 13.5), (16.5, 10.5), (20, 10), (21.5, 8)], 1, colour, 235)
    elif kind == "perch":  # crosshairs
        c.ring(16, 16, 5, 5, 1.3, colour, 235)
        for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            c.line([(16 + dx * 3, 16 + dy * 3), (16 + dx * 8, 16 + dy * 8)], 1.1, colour, 235)
    elif kind == "slice":  # a chip
        for y in range(13, 20):
            c.line([(13, y), (19, y)], 1.1, colour, 225)
        for i in (13.5, 16, 18.5):
            for one, two in (((i, 9.5), (i, 22.5)), ((9.5, i), (22.5, i))):
                c.line([one, two], 0.8, colour, 200)
    elif kind == "blast":
        for i in range(8):
            a = i * math.pi / 4
            c.line([(16 + math.cos(a) * 2, 16 + math.sin(a) * 2), (16 + math.cos(a) * (8.5 if i % 2 else 6), 16 + math.sin(a) * (8.5 if i % 2 else 6))], 1.5, colour, 235)
        c.disc(16, 16, 3, 3, colour, 235, soft=0.3)
    else:
        c.line([(10.5, 16.5), (14.5, 20.5), (21.5, 11.5)], 1.7, colour, 235)
    return c.picture(12)


def files():
    large, ground, small, thin = Sheet(*LARGE), Sheet(*GROUND), Sheet(*SMALL), Sheet(32, 32)
    big = (("dome", dome, 8, 3, 0), ("smoke", smoke, 16, 2, 0), ("burning", burning, 16, 2, 0), ("dust", dust, 8, 1, 1))
    flat = (("beacon", beacon, 12, 2, 0), ("wave", wave, 10, 1, 1), ("ping", ping, 10, 1, 1))
    with ProcessPoolExecutor() as pool:  # they are large and drawn finely: a minute and a half one after the other
        large_work = [(name + end, [pool.submit(draw, i, frames, tilt) for i in range(frames)], delay, loop) for name, draw, frames, delay, loop in big for end, tilt in (("", FLAT), ("-0", TILTED))]
        ground_work = [(name, [pool.submit(draw, i, frames) for i in range(frames)], delay, loop) for name, draw, frames, delay, loop in flat]
        for sheet, work in ((large, large_work), (ground, ground_work)):
            for name, pictures, delay, loop in work:
                sheet.add(name, [picture.result() for picture in pictures], 1, delay, loop=loop)
    ground.add("scorch", [scorch()])
    for name in ("boost", "boost-0"):
        small.add(name, [boost(i, 4) for i in range(4)], 1, 1)
    for name, draw in (("puff", puff), ("burst", burst)):
        for state in (name, name + "-0"):
            small.add(state, [draw(i, 8) for i in range(8)], 1, 1, loop=1)
    thin.add("hook", [hook()])
    thin.add("line", [line()])
    thin.add("beam", [beam()])
    marks = Sheet(32, 32)
    for kind in ("breach", "perch", "slice", "blast", "done"):
        marks.add(kind, [mark(kind)])
    shots = Sheet(32, 32)
    for kind, frames in (("round", 1), ("plasma", 1), ("shell", 1), ("sphere", 8)):
        for name in (kind, kind + "-0"):
            shots.add(name, [shot(kind, i, frames) for i in range(frames)], 1, 1)
    shots.add("rocket", [rocket(turned, FLAT) for turned in DIRS[8]], 8)
    for side in range(16):
        shots.add(f"rocket-{side}", [rocket(side * 22.5, TILTED)])
    return {"icons/effects/frontier_marks.dmi": marks.bytes(), "icons/effects/frontier_shots.dmi": shots.bytes(), "icons/effects/frontier_large.dmi": large.bytes(), "icons/effects/frontier_ground.dmi": ground.bytes(),
            "icons/effects/frontier_small.dmi": small.bytes(), "icons/effects/frontier_line.dmi": thin.bytes()}


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--check", action="store_true", help="only compare the icons with what this draws")
    return 1 if write_or_check(files(), parser.parse_args().check) else 0


if __name__ == "__main__":
    sys.exit(main())
