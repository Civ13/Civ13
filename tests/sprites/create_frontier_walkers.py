#!/usr/bin/env python3
"""Draws the two great machines on the Frontier's side: the Reaper and the boss, an apex Titan.

They stand on the skeleton of the Titans (create_titan_sprites.py). The game moves them one tile at a time with a rest
between, so they have no walk that goes on: "<name>-step" is one stride over exactly one tile. It starts and ends as they
stand, and a foot on the ground stays where it is there. frontier_looks.dm slides the tile over the same second.

  <name>           standing
  <name>-step      one tile further, the right foot first
  <name>-fire      both guns
  <name>-wreck     broken down on the ground

Each has the eight ways of the flat view, and "<state>-0", "<state>-1" and on all the way round for the 2.5D view.

  python3 tests/sprites/create_frontier_walkers.py            writes icons/obj/frontier/{reaper,apex}.dmi
  python3 tests/sprites/create_frontier_walkers.py --check    compares them with what it draws
"""
from __future__ import annotations

import argparse
import math
import sys
from concurrent.futures import ProcessPoolExecutor

import numpy as np

from create_titan_sprites import COAL, FOLDER, IRON, LIMITS, PALE, Build, Pose, arm, heavy_leg, limb, muzzle, smooth
from solid_figures import DIRS, FLAT, TILTED, Figure, Frame, Sheet, mix, write_or_check

STEPS = 10  # pictures of a step, a tenth of a second each
TILE = 32
RED, DEAD = (255, 96, 78), (58, 48, 48)

REAPER = Build(
    name="reaper", size=(88, 96), foot=26, sides=(32, 32), lift=4, off=0, sway=1.2, turn=5, bob=1.5, sink=2.0, stand=0,
    hip=(0, 7, 39), thigh=16, shank=17, hock=12, sole=3, ball=0, hull=(184, 186, 184), trim=(156, 80, 54), light=RED)
APEX = Build(
    name="apex", size=(120, 144), foot=34, sides=(64, 32), lift=4, off=23, sway=2.4, turn=6, bob=1.5, sink=3.0, stand=0,
    hip=(0, 14, 44), thigh=20, shank=20, hock=0, sole=7, ball=5, hull=(84, 88, 98), trim=(176, 52, 50), light=RED)
BUILDS = {b.name: b for b in (REAPER, APEX)}


# ---------------------------------------------------------------- the step
def foot_in_step(b, p, first):
    """-> (ahead, up, pitch, pitch of the toes) of a foot, p of the way through a step. The body goes ahead evenly."""
    leaves, lands = (0.06, 0.52) if first else (0.48, 0.94)
    t = min(1, max(0, (p - leaves) / (lands - leaves)))
    gone = t**3 * (10 - 15 * t + 6 * t * t)
    at = b.stand + TILE * (gone - p)
    up = b.lift * math.sin(math.pi * t) ** 2
    if b.hock:
        return at, b.sole + up, 22 - 0.5 * (at - b.stand) + 14 * math.sin(math.pi * t) ** 2, 0
    heel = b.off * smooth((p - leaves + 0.26) / 0.26) * (1 - smooth(t)) if not first else 10 * math.sin(math.pi * t) ** 2 * (1 - t)
    way = math.radians(heel)
    a = -b.ball
    return at + b.ball + a * math.cos(way) + b.sole * math.sin(way), up - a * math.sin(way) + b.sole * math.cos(way), heel, min(heel, heel * smooth(t * 2.5))


def stand(b):
    pose = Pose(b)
    pose.sink = b.sink
    pose.lean = 4 if b.hock else 2
    pose.arms = [(6, 66), (6, 66)]
    return pose


def step(b, p):
    pose = stand(b)
    pose.feet = [foot_in_step(b, p, True), foot_in_step(b, p, False)]
    over = math.sin(2 * math.pi * p) * math.sin(math.pi * p) ** 2 * 1.5  # onto the left foot, then onto the right one
    wide = math.sin(math.pi * p) ** 2
    pose.side, pose.roll = -b.sway * over, 1.2 * over
    pose.sink = b.sink + b.bob * wide
    pose.turn, pose.chest_turn = -b.turn * wide, b.turn * 0.5 * wide
    pose.lean += 3 * wide
    pose.arms = [(6 - 4 * wide, 66), (6 + 4 * wide, 66)]
    return pose


def poses(b):
    fire = []
    for back, flame in ((4.0, 1.0), (1.5, 0.0)):
        pose = stand(b)
        pose.sink, pose.lean, pose.recoil, pose.flame = b.sink + 2.5, 3 - back * 0.7, back, flame
        pose.arms = [(14, 68), (14, 68)]
        fire.append(pose)
    wreck = stand(b)
    wreck.wreck = True
    wreck.sink, wreck.lean, wreck.roll, wreck.chest_turn = b.hip[2] * (0.5 if b.hock else 0.46), 30, 9, 16
    wreck.feet = [(-12, b.sole, 66, 0), (12, b.sole, 50, 0)] if b.hock else [(-b.shank * 0.86, b.sole + 3.2, 52, 0), (b.thigh * 0.8, b.sole, 0, 0)]
    wreck.arms = [(34, 12), (22, 20)]
    return {"": ([stand(b)], None), "step": ([step(b, i / STEPS) for i in range(STEPS)], 1), "fire": (fire, [1, 2]), "wreck": ([wreck], None)}


# ---------------------------------------------------------------- the bodies
def body(pose):
    b, f = pose.b, Figure()
    hips = pose.hips()
    chest = hips.turn(yaw=pose.chest_turn - pose.turn, pitch=pose.lean, roll=-pose.roll)
    for which, side in ((0, 1), (1, -1)):
        LEGS[b.name](f, pose, pose.leg(which), side)
    HULLS[b.name](f, pose, hips, chest, DEAD if getattr(pose, "wreck", False) else b.light)
    return f


# --- the Reaper: a gun carriage on a bird's legs, without a head. One long eye under its brow, a gun on each side.
def reaper_leg(f, pose, leg, side):
    b = pose.b
    hip, knee, hock, foot, *_ = leg
    f.ball(hip, 4.2, COAL)
    f.rod(hip, knee, 3.2, IRON, 2.8)
    t = limb(hip, knee)
    f.block(t, (-3.4, side * 0.8 - 3, -13), (4.4, side * 0.8 + 3, 0), b.hull, top=(1.15, 1))
    f.ball(knee, 3.4, COAL)
    s = limb(knee, hock)
    f.block(s, (-2.4, -2.4, -b.shank + 2), (2.8, 2.4, -1.5), b.hull, top=(1.3, 1.1))
    f.block(s, (2.6, -1.8, -6), (4.2, 1.8, 2), b.trim, top=(0.7, 0.8))
    f.ball(hock, 2.6, COAL)
    f.rod(hock, foot + (0, 0, 1), 2.1, IRON, 2.4)
    flat = Frame(foot).turn(pitch=min(36, max(0, foot[2] - b.sole) * 5))
    for out in (-1, 1):
        f.block(flat.turn(yaw=out * 16), (-1, out * 2.2 - 1.8, -b.sole), (10, out * 2.2 + 1.8, 0.4), mix(b.hull, COAL, 0.6), top=(0.6, 0.8), shift=(-2.4, 0))
    f.block(flat, (-6, -1.8, -b.sole), (0, 1.8, 0), COAL, top=(0.6, 0.8), shift=(1.2, 0))


def reaper_hull(f, pose, hips, chest, light):
    b, c = pose.b, chest
    dark = mix(b.hull, COAL, 0.62)
    f.block(hips, (-4, -7, -3.5), (4, 7, 3.5), COAL)
    f.cylinder(c, 4.5, 2, 7, IRON)
    f.slab(c, ((-12, 7), (6, 6), (15, 11), (15, 16), (6, 24), (-9, 24), (-14, 16)), -8.5, 8.5, b.hull)
    f.slab(c, ((-10, 9), (4, 8.4), (10, 12), (5, 21), (-8, 21), (-11.6, 15)), -10.6, 10.6, dark)
    f.block(c, (13.6, -6.6, 11.6), (15.8, 6.6, 15.4), COAL)
    f.block(c, (15, -5.2, 12.6), (16.4, 5.2, 14.4), light, glow=True)
    f.block(c, (-6, -4.6, 23.4), (5, 4.6, 26.2), b.trim, top=(0.75, 0.7), shift=(-0.6, 0))
    f.block(c, (-17, -5.6, 9), (-11, 5.6, 20), COAL, top=(0.8, 0.9), shift=(1, 0))
    f.rod(c(-9, 4, 24), c(-11, 5, 35), 0.6, COAL, 0.45, 6)
    for which, side in ((0, 1), (1, -1)):
        top, elbow, wrist = arm(pose, c, which, (0, side * 13.4, 18), 9, 6)
        f.ball(top(), 4.4, COAL)
        f.block(top, (-5, side * 1.6 - 3.8, -4), (5.4, side * 1.6 + 3.8, 5.4), b.trim, top=(0.66, 0.7), shift=(0, -side * 0.8))
        f.rod(top(0, side * 1.6, -2), elbow(0, side * 1.6, 0), 2.6, IRON)
        g = elbow.move(r=side * 1.6).turn(pitch=(pose.arms[which][0] + pose.arms[which][1] - 86) * (0 if getattr(pose, "wreck", False) else 1)).move(u=-pose.recoil)
        f.block(g, (-3.4, -3.4, -10), (3.6, 3.4, 5), b.hull, top=(0.9, 0.9))
        f.block(g, (-4.2, -2.2, -4), (-3, 2.2, 3), light, glow=True)
        f.rod(g(0, 0, -9), g(0, 0, -19), 2.1, COAL)
        f.rod(g(0, 0, -16.5), g(0, 0, -19.6), 2.9, IRON)
        muzzle(f, g(0, 0, -19.6), -g.axes[:, 2], 3.4, pose.flame)


# --- the boss: a black hulk with a crest of two horns, a red core in its chest and a three-barrelled gun on each arm
def apex_hull(f, pose, hips, chest, light):
    b, c = pose.b, chest
    dark, pale = mix(b.hull, COAL, 0.55), mix(b.hull, PALE, 0.32)
    f.block(hips, (-9, -13, -5), (9, 13, 4), dark, top=(1, 0.85))
    f.block(hips, (8, -4.4, -11), (11.4, 4.4, 3), b.trim, top=(1, 1.3))
    f.cylinder(c, 10, 2, 9, IRON)
    f.slab(c, ((-14, 8), (9, 7), (18, 16), (19, 27), (11, 40), (-13, 42), (-18, 24)), -16, 16, b.hull)
    for side in (-1, 1):  # plates that close over the core like ribs
        f.block(c, (15, side * 9.6 - 5, 12), (21.4, side * 9.6 + 5, 30), pale, top=(0.86, 0.9), shift=(-0.4, side * 0.6))
        f.block(c, (20.6, side * 9.6 - 3.4, 15), (22.2, side * 9.6 + 3.4, 17), COAL)
    f.block(c, (15, -4.4, 13), (19.4, 4.4, 29), COAL)
    f.cylinder(c.move(18.6, 0, 21), 3.6, -1, 2.2, light, way="a", sides=10, glow=True)
    # The head: a wedge with one slit, and two horns swept back over it.
    f.slab(c, ((-4, 40), (13, 38.6), (17, 41), (10, 49), (-4, 50)), -6, 6, dark)
    f.block(c, (12.6, -4.6, 41.6), (16.6, 4.6, 43.8), light, glow=True)
    for side in (-1, 1):
        horn = c.move(4, side * 6.6, 45).turn(roll=side * 24)
        f.slab(horn, ((7, -3), (4, 3), (-12, 17), (-17, 19), (-9, 7), (-5, -3)), -1.5, 1.5, b.trim)
    # The engine on its back, with a fin over each side.
    f.block(c, (-27, -12, 14), (-13, 12, 38), dark, top=(0.75, 0.85), shift=(2, 0))
    for u in (18, 23, 28):
        f.block(c, (-28, -7, u), (-25, 7, u + 2), COAL)
    for side in (-1, 1):
        fin = c.move(-20, side * 11, 32).turn(roll=side * 34)
        f.slab(fin, ((6, 0), (-6, 0), (-18, 22), (-11, 23)), -1.3, 1.3, b.hull)
        f.slab(fin, ((-12.4, 17), (-16, 17), (-18.4, 22.4), (-10.8, 23.4)), -1.7, 1.7, b.trim)
        f.cylinder(c.move(-24, side * 7, 9).turn(pitch=26), 4, -4, 3, COAL, end=3.4)
    for which, side in ((0, 1), (1, -1)):
        top, elbow, wrist = arm(pose, c, which, (0, side * 25, 30), 17, 12)
        f.ball(top(), 7, IRON)
        f.block(c, (-11, side * 27 - 8.4, 26), (13, side * 27 + 8.4, 41), b.hull, top=(0.66, 0.66), shift=(-1, -side * 2.2))
        f.block(c, (-11.6, side * 35.4 - 1.1, 27), (13.6, side * 35.4 + 1.1, 30.4), b.trim)
        f.rod(top(0, side * 3, -3), elbow(0, side * 3, 0), 5, IRON)
        f.ball(elbow(0, side * 3, 0), 5.6, COAL)
        g = elbow.move(r=side * 3).turn(pitch=(pose.arms[which][0] + pose.arms[which][1] - 88) * (0 if getattr(pose, "wreck", False) else 1)).move(u=-pose.recoil)
        f.block(g, (-6.4, -6, -14), (6.4, 6, 5), b.hull, top=(0.84, 0.84))
        f.block(g, (-7.4, -4, -9), (-6, 4, 2), pale)
        f.cylinder(g, 5.2, -17, -13.4, IRON, sides=10)
        for turned in (90, 210, 330):
            a, r = 2.9 * math.sin(math.radians(turned)), 2.9 * math.cos(math.radians(turned))
            f.rod(g(a, r, -16), g(a, r, -30), 1.7, COAL)
        f.cylinder(g, 5, -27.6, -25.4, IRON, sides=10)
        muzzle(f, g(0, 0, -30), -g.axes[:, 2], 5, pose.flame)


LEGS = {"reaper": reaper_leg, "apex": heavy_leg}
HULLS = {"reaper": reaper_hull, "apex": apex_hull}


# ---------------------------------------------------------------- checks
def checks(b):
    """-> what is wrong with the step, in words."""
    faults, fine = [], 200
    track = [[step(b, i / fine).leg(which) for which in (0, 1)] for i in range(fine + 1)]
    for i, legs in enumerate(track):
        for name, (hip, knee, ankle, foot, (pitch, toes), angles, reach) in zip(("right", "left"), legs):
            for joint, angle in angles.items():
                low, high = LIMITS[joint]
                if not low - 0.5 <= angle <= high + 0.5:
                    faults.append(f"{name} {joint} at {angle:.0f} degrees, {i / fine:.2f} into the step")
            if reach > 0.999:
                faults.append(f"the {name} leg is stretched to {100 * reach:.1f}%, {i / fine:.2f} into the step")
    for which in (0, 1):
        for joint in ("hip", "knee"):
            angle = np.array([legs[which][5][joint] for legs in track])
            pace = np.diff(angle) * fine / STEPS
            if np.abs(np.diff(pace)).max() > 6:
                faults.append(f"a {joint} jerks by {np.abs(np.diff(pace)).max():.1f} degrees a picture")
    first, last = [[leg[2] for leg in legs] for legs in (track[0], track[-1])]
    if max(np.abs(a - b).max() for a, b in zip(first, last)) > 0.3:
        faults.append("the step doesn't end as it began")
    return sorted(set(faults))[:6]


# ---------------------------------------------------------------- the icons
def draw(job):
    name, move, i, turned, tilt = job
    b = BUILDS[name]
    return body(poses(b)[move][0][i]).view(turned, b.size, b.foot, tilt)


def jobs(b):
    out = []
    for move, (steps, delay) in poses(b).items():
        state = f"{b.name}-{move}" if move else b.name
        out.append((state, 8, delay, [(b.name, move, i, turned, FLAT) for i in range(len(steps)) for turned in DIRS[8]]))
        sides = b.sides[1 if move else 0]
        for side in range(sides):
            out.append((f"{state}-{side}", 1, delay, [(b.name, move, i, side * 360 / sides, TILTED) for i in range(len(steps))]))
    return out


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--check", action="store_true", help="only compare the icons with what this draws")
    parser.add_argument("--walk", action="store_true", help="only look for faults in the steps")
    args = parser.parse_args()
    bad = 0
    for b in BUILDS.values():
        faults = checks(b)
        bad += len(faults)
        print(f"{b.name}: {'; '.join(faults) or 'no faults'}")
    if bad or args.walk:
        return bad
    files = {}
    with ProcessPoolExecutor() as pool:
        for b in BUILDS.values():
            icon = Sheet(*b.size)
            for state, dirs, delay, wanted in jobs(b):
                icon.add(state, list(pool.map(draw, wanted, chunksize=8)), dirs, delay, loop=1 if state.split("-")[1:2] == ["step"] else 0)
            files[f"{FOLDER}{b.name}.dmi"] = icon.bytes()
    return write_or_check(files, args.check)


if __name__ == "__main__":
    sys.exit(1 if main() else 0)
