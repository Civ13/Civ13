#!/usr/bin/env python3
"""Draws the three Titans of the Frontier mode from every side: standing, walking, firing, dashing, kneeling open and falling.

Each Titan is one figure of solids on a skeleton (solid_figures.py). The walk comes from the speed the game moves it at
(move_delay in titans.dm): a planted foot goes back exactly as fast as the Titan goes forward. checks() finds feet that
slide or sink, joints past their limits, jerks and loops that don't close, and nothing is written while it finds one.

  python3 tests/sprites/create_titan_sprites.py            writes icons/obj/frontier/titan_*.dmi
  python3 tests/sprites/create_titan_sprites.py --check    compares them with what it draws
"""
from __future__ import annotations

import argparse
import math
import sys
from concurrent.futures import ProcessPoolExecutor

import numpy as np

from solid_figures import DIRS, FLAT, FLOOR, TILTED, Figure, Frame, Sheet, mix, write_or_check

FOLDER = "icons/obj/frontier/"
SIZE, FOOT = (112, 144), 34  # of one picture, and how far up it the middle of the tile's floor is
SIDES, MOVING_SIDES = 64, 32  # pictures all the way round when it stands, and when it does something

IRON, COAL, PALE = (74, 78, 86), (46, 49, 56), (176, 180, 184)
AMBER, CYAN, GREEN = (255, 190, 92), (120, 224, 240), (120, 232, 140)
FLAME, CORE = (244, 150, 66), (255, 226, 160)


class Build:
    """What sets one Titan apart: its measures in pixels, its walk and its colours."""

    def __init__(self, **own):
        self.__dict__.update(own)


# speed: px a second. stride: px that one cycle of both legs covers. duty: the part of it a foot is on the ground.
# Strides follow dynamic similarity (stride / hip height = 2.3 x Froude ** 0.3, with a person of 32 px for 1.8 m), then
# shortened to what the legs reach. The light one runs, with both feet off the ground for a moment; the heavy one never does.
LIGHT = Build(
    name="stryder", delay=2, frames=8, duty=0.38, lean=13, bob=2.0, sway=1.2, turn=7, lift=8, land=0, off=0, trail=52, early=1.0,
    hip=(0, 8, 52), thigh=23, shank=25, hock=18, sole=4, ball=0, stand=2, sink=1.5, hull=(104, 146, 182), trim=(214, 220, 224), light=CYAN)
MEDIUM = Build(
    name="atlas", delay=3, frames=10, duty=0.50, lean=7, bob=1.5, sway=1.8, turn=7, lift=8, land=-7, off=34, trail=18, early=0.8,
    hip=(0, 10, 47), thigh=22.5, shank=22, hock=0, sole=7, ball=5, stand=0, sink=4.0, hull=(122, 140, 116), trim=(206, 170, 86), light=AMBER)
HEAVY = Build(
    name="ogre", delay=4, frames=10, duty=0.53, lean=4, bob=1.0, sway=2.6, turn=6, lift=7, land=-5, off=32, trail=14, early=0.8,
    hip=(0, 14, 40), thigh=18, shank=18, hock=0, sole=7, ball=5, stand=0, sink=4.0, hull=(158, 96, 70), trim=(214, 196, 168), light=AMBER)
BUILDS = {b.name: b for b in (LIGHT, MEDIUM, HEAVY)}
LIMITS = {"hip": (-45, 80), "knee": (2, 125), "ankle": (-50, 45)}  # degrees; hip and ankle: ahead is positive


def speed(b):
    return 32 / (b.delay / 10)


def stride(b):
    return speed(b) * b.frames / 10  # each picture lasts a tenth of a second


# ---------------------------------------------------------------- the walk
def smooth(t):
    t = min(1, max(0, t))
    return t * t * (3 - 2 * t)


def planted(b, s):
    """-> (ankle ahead, ankle up, pitch of the foot) of a foot on the ground, s of the cycle after it landed."""
    at = stride(b) * (b.duty / 2 - s) + b.stand
    done = s / b.duty
    if b.hock:  # it stands on its toes, and the shaft above them tips from behind them to ahead of them
        return at, b.sole, 34 - 66 * done
    down = b.land * (1 - smooth(done / 0.22))
    up = b.off * smooth((done - 0.5) / 0.55) ** 1.2
    pitch = math.radians(down + up)
    pivot = b.ball if up > 0 else -b.ball  # it rolls over its heel first and its ball last
    a, u = -pivot, b.sole
    return at + pivot + a * math.cos(pitch) + u * math.sin(pitch), -a * math.sin(pitch) + u * math.cos(pitch), down + up


def foot_at(b, s):
    """-> the same anywhere in the cycle, and the pitch of the toes. In the air it goes from how it left the ground to how it lands, at the same speeds."""
    s %= 1
    if s <= b.duty:
        a, u, pitch = planted(b, s)
        return a, u, pitch, min(0, pitch)
    t, span, tiny = (s - b.duty) / (1 - b.duty), 1 - b.duty, 1e-4

    def ball(s):
        a, u, pitch = planted(b, s)
        way = math.radians(pitch if b.ball else 0)
        return np.array((a + b.ball * math.cos(way) - b.sole * math.sin(way), u - b.ball * math.sin(way) - b.sole * math.cos(way), pitch))

    leaves, lands = ball(b.duty), ball(0)
    going, coming = (leaves - ball(b.duty - tiny)) / tiny * span, (ball(tiny) - lands) / tiny * span
    a, u, pitch = (2 * t**3 - 3 * t**2 + 1) * leaves + (t**3 - 2 * t**2 + t) * going + (3 * t**2 - 2 * t**3) * lands + (t**3 - t**2) * coming
    u += b.lift * math.sin(math.pi * t) ** 2
    pitch += b.trail * math.sin(math.pi * t**b.early) ** 2
    way = math.radians(pitch if b.ball else 0)
    a, u = a - b.ball * math.cos(way) + b.sole * math.sin(way), u + b.ball * math.sin(way) + b.sole * math.cos(way)
    return a, u, pitch, min(pitch, pitch * smooth(t * 2.5))  # the toes stay flat as the heel rises, and straighten in the air


class Pose:
    """Where every joint is. Angles in degrees."""

    def __init__(self, b):
        self.b = b
        self.sink = self.side = self.lean = self.roll = self.turn = self.chest_turn = 0.0
        self.feet = [(b.stand, b.sole, 22 if b.hock else 0, 0)] * 2  # right, left: ankle (or toes) ahead and up, pitch of the foot (or the shaft), pitch of the toes
        self.apart = b.hip[1] + 1.5
        self.arms = [(8, 62), (-6, 34)]  # right, left: how far the upper arm swings ahead, and the elbow bends
        self.recoil = self.hatch = self.flame = self.jets = self.soles = 0.0

    def hips(self):
        _, _, u = self.b.hip
        return Frame((0, self.side, u - self.sink)).turn(yaw=self.turn, roll=self.roll)

    def leg(self, which):
        """-> the hip, knee, ankle and foot joints of a leg, the pitch of its foot and toes, its joint angles and how far it is stretched."""
        b, side = self.b, 1 if which == 0 else -1
        hip = self.hips()(0, side * b.hip[1], 0)
        a, u, pitch, toes = self.feet[which]
        foot = np.array((a, side * self.apart, u))
        ankle = foot
        if b.hock:
            lean = math.radians(pitch)
            ankle = foot + (-b.hock * math.sin(lean), 0, b.hock * math.cos(lean))
        reach = ankle - hip
        far = min(np.linalg.norm(reach), (b.thigh + b.shank) * 0.999)
        bend = math.acos(max(-1, min(1, (b.thigh**2 + b.shank**2 - far**2) / (2 * b.thigh * b.shank))))
        lift = math.acos(max(-1, min(1, (b.thigh**2 + far**2 - b.shank**2) / (2 * b.thigh * far))))
        way = reach / np.linalg.norm(reach)
        ahead = np.array((1.0, 0, 0)) - way * way[0]
        ahead /= np.linalg.norm(ahead)
        knee = hip + (way * math.cos(lift) + ahead * math.sin(lift)) * b.thigh
        down, shin = knee - hip, ankle - knee
        angles = {"hip": math.degrees(math.atan2(down[0], -down[2])), "knee": 180 - math.degrees(bend)}
        if not b.hock:
            angles["ankle"] = math.degrees(math.atan2(-shin[0], -shin[2])) - pitch
        return hip, knee, ankle, foot, (pitch, toes), angles, np.linalg.norm(reach) / (b.thigh + b.shank)


def walk(b, p):
    """The pose p (0 to 1) of the way through the walk. The right foot lands at 0."""
    pose = Pose(b)
    pose.feet = [foot_at(b, p), foot_at(b, p + 0.5)]
    pose.apart = b.hip[1] - 0.5
    middle = b.duty / 2  # when the right foot is under the body
    round_ = 2 * math.pi
    # A runner is lowest over its foot, a walker highest.
    low = 1 if b.duty < 0.5 else -1
    pose.sink = b.sink + b.bob * (1 + low * math.cos(2 * round_ * (p - middle)))
    pose.side = b.sway * math.cos(round_ * (p - middle))
    pose.roll = -1.6 * math.cos(round_ * (p - middle))
    pose.turn = -b.turn * math.cos(round_ * p)
    pose.chest_turn = b.turn * 0.8 * math.cos(round_ * (p - 0.05))
    pose.lean = b.lean + 1.2 * math.cos(2 * round_ * (p - middle))
    swing = math.cos(round_ * (p - 0.06))  # the left arm goes with the right leg, a little late
    pose.arms = [(10 - 5 * swing, 62), (4 + 20 * swing, 34 + 10 * math.cos(round_ * (p - 0.14)))]
    return pose


def poses(b):
    """-> {movement: (its poses, tenths of a second each lasts)}"""
    toes = bool(b.hock)
    stand = Pose(b)
    stand.sink = 2.0
    fire = []
    for back, flame in ((5.0, 1.0), (2.0, 0.0)):
        pose = Pose(b)
        pose.sink, pose.lean, pose.recoil, pose.flame, pose.chest_turn = 4.5, 3 - back * 0.7, back, flame, -5
        pose.arms = [(26 - back, 60), (6, 40)]
        pose.feet = [(b.stand - 6, b.sole, 14 if toes else 0, 0), (b.stand + 7, b.sole, 30 if toes else 0, 0)]
        fire.append(pose)
    dash, fall = [], []
    for jets in (1.0, 0.8):  # the flames breathe
        pose = Pose(b)
        pose.sink, pose.lean, pose.jets = 5.0, b.lean + 17, jets
        pose.feet = [(b.stand - 16, b.sole + 5, 8 if toes else 26, 26), (b.stand - 3, b.sole + 4, 24 if toes else 14, 14)]
        pose.arms = [(16, 60), (-32, 40)]
        dash.append(pose)
        pose = Pose(b)
        pose.sink, pose.lean, pose.jets, pose.soles = -8.0, -4, jets, jets
        pose.feet = [(4, b.sole + 9, 30 if toes else 16, 16), (-3, b.sole + 6, 36 if toes else 20, 20)]
        pose.arms = [(14, 50), (-14, 44)]
        fall.append(pose)
    kneel = Pose(b)
    kneel.sink, kneel.lean, kneel.hatch = b.hip[2] * (0.34 if toes else 0.38), 6, 1.0
    if toes:
        kneel.feet = [(-8, b.sole, 62, 0), (10, b.sole, 44, 0)]
    else:
        kneel.feet = [(-b.shank * 0.86, b.sole + 3.2, 52, 0), (b.thigh * 0.72, b.sole, 0, 0)]
    kneel.arms = [(-4, 46), (16, 26)]
    return {"": ([stand], None), "walk": ([walk(b, i / b.frames) for i in range(b.frames)], 1),
            "fire": (fire, [1, 2]), "dash": (dash, 2), "kneel": ([kneel], None), "fall": (fall, 2)}


# ---------------------------------------------------------------- the bodies
def limb(p, q):
    """A frame at p whose up points from q to p, with ahead kept ahead."""
    up = np.asarray(p, float) - q
    up /= np.linalg.norm(up)
    ahead = np.array((1.0, 0, 0)) - up * up[0]
    ahead /= np.linalg.norm(ahead)
    return Frame(p, np.stack((ahead, np.cross(up, ahead) * -1, up), axis=1))


def body(pose):
    """-> the whole Titan as a figure."""
    b = pose.b
    f = Figure()
    hips = pose.hips()
    chest = hips.turn(yaw=pose.chest_turn - pose.turn, pitch=pose.lean, roll=-pose.roll)
    for which, side in ((0, 1), (1, -1)):
        LEGS[b.name](f, pose, pose.leg(which), side)
        if pose.soles:  # braking under its feet as it comes down
            jet(f, pose.leg(which)[3] - (0, 0, b.sole), (0, 0, -1), 3.4, 15, pose.soles)
    HULLS[b.name](f, pose, hips, chest)
    return f


def flare(f, at, way, wide, long):
    f.rod(at, at + way * long * 0.35, wide * 0.7, CORE, wide, 8, glow=True)
    f.rod(at + way * long * 0.35, at + way * long, wide, FLAME, 0.4, 8, glow=True)


def jet(f, at, way, wide, long, on):
    """A thruster's flame, pale where it leaves the nozzle."""
    if on:
        flare(f, np.asarray(at, float), np.asarray(way, float), wide, long * on)


def muzzle(f, at, ahead, wide, on):
    if on:
        flare(f, at, ahead, wide, wide * 2.6)


def arm(pose, chest, which, shoulder, upper, fore):
    """-> frames at the shoulder, elbow and wrist. In each one the limb hangs down, and at the wrist ahead is the way the fist points."""
    swing, bend = pose.arms[which]
    top = chest.move(*shoulder).turn(pitch=-swing - pose.lean * 0.6)
    elbow = top.move(u=-upper).turn(pitch=-bend)
    return top, elbow, elbow.move(u=-fore)


# --- light: a runner on its toes, with a beak for a cockpit, two fins and a blade on its back
def light_leg(f, pose, leg, side):
    b = pose.b
    hip, knee, hock, foot, *_ = leg
    dark = mix(b.hull, COAL, 0.55)
    f.ball(hip, 5, IRON)
    f.rod(hip, knee, 4.2, IRON, 3.4)
    t = limb(hip, knee)
    f.block(t, (-4.5, side * 1.0 - 3.5, -18), (5.5, side * 1.0 + 3.5, -1), b.hull, top=(1.1, 1), shift=(-0.5, 0))
    f.ball(knee, 4.2, COAL)
    s = limb(knee, hock)
    f.block(s, (-3.2, -3, -b.shank + 3), (3.6, 3, -2), b.hull, top=(1.35, 1.15), shift=(0.5, 0))
    f.block(s, (3.6, -2, -9), (5.4, 2, 2.5), b.trim, top=(0.7, 0.8))
    f.ball(hock, 3.4, COAL)
    f.rod(hock, foot + (0, 0, 1), 2.8, IRON, 3.0)
    m = limb(hock, foot)
    f.block(m, (-3.6, -2.6, -b.hock + 5), (-1.0, 2.6, -1), dark)
    flat = Frame(foot).turn(pitch=0.0 if foot[2] <= b.sole + 0.01 else min(40, (foot[2] - b.sole) * 4))
    for out in (-1, 1):  # two toes ahead
        toe = flat.turn(yaw=out * 13)
        f.block(toe, (-2, out * 2.6 - 2.1, -b.sole), (12, out * 2.6 + 2.1, 0.5), dark, top=(0.62, 0.8), shift=(-2.6, 0))
    f.block(flat, (-8, -2, -b.sole), (0, 2, 0), COAL, top=(0.6, 0.8), shift=(1.4, 0))


def light_hull(f, pose, hips, chest):
    b = pose.b
    dark, pale = mix(b.hull, COAL, 0.5), mix(b.hull, PALE, 0.35)
    f.block(hips, (-5, -8, -4), (5, 8, 4), COAL)
    c = chest
    f.cylinder(c, 5, 3, 8, IRON)
    f.slab(c, ((-11, 8), (5, 6), (12, 12), (11, 21), (2, 27), (-11, 25)), -9, 9, b.hull)
    # The cockpit is a beak that narrows ahead, with a long pane on top of each side.
    f.solid([[c(11, r, u) for r, u in ((-7, 9), (7, 9), (7, 21), (-7, 21))], [c(25, r, u) for r, u in ((-2, 10), (2, 10), (2, 14), (-2, 14))],
             [c(11, -7, 9), c(25, -2, 10), c(25, -2, 14), c(11, -7, 21)], [c(11, 7, 9), c(25, 2, 10), c(25, 2, 14), c(11, 7, 21)],
             [c(11, -7, 21), c(11, 7, 21), c(25, 2, 14), c(25, -2, 14)], [c(11, -7, 9), c(11, 7, 9), c(25, 2, 10), c(25, -2, 10)]], pale if not pose.hatch else dark)
    if pose.hatch:  # the beak's upper half stands open
        up = c.move(8, 0, 24).turn(pitch=-62)
        f.solid([[up(0, -6, 0), up(0, 6, 0), up(15, 2, 0), up(15, -2, 0)], [up(0, -6, 3), up(0, 6, 3), up(15, 2, 1.5), up(15, -2, 1.5)],
                 [up(0, -6, 0), up(0, 6, 0), up(0, 6, 3), up(0, -6, 3)], [up(15, -2, 0), up(15, 2, 0), up(15, 2, 1.5), up(15, -2, 1.5)],
                 [up(0, -6, 0), up(15, -2, 0), up(15, -2, 1.5), up(0, -6, 3)], [up(0, 6, 0), up(15, 2, 0), up(15, 2, 1.5), up(0, 6, 3)]], pale)
        f.block(c, (6, -4, 20), (13, 4, 23), b.light, glow=True)
    else:
        for side in (-1, 1):
            f.solid([[c(12.5, side * 1.2, 20.8), c(12.5, side * 5.6, 20.6), c(21, side * 2.6, 16.6), c(21, side * 0.8, 16.7)],
                     [c(12.5, side * 1.2, 19.8), c(12.5, side * 5.6, 19.6), c(21, side * 2.6, 15.6), c(21, side * 0.8, 15.7)],
                     [c(12.5, side * 5.6, 20.6), c(12.5, side * 5.6, 17.8), c(21, side * 2.9, 14.4), c(21, side * 2.6, 16.6)]], b.light, glow=True)
    # Thrusters under two raised fins.
    for side in (-1, 1):
        f.block(c, (-17, side * 6.5 - 3.5, 11), (-10, side * 6.5 + 3.5, 25), dark, top=(0.9, 0.9))
        f.cylinder(c.move(-15, side * 6.5, 11).turn(pitch=35), 3, -4, 1, COAL)
        jet(f, c(-17, side * 6.5, 7), c.axes @ np.array((-0.62, 0, -0.78)), 2.8, 13, pose.jets)
        fin = c.move(-8, side * 8, 22).turn(roll=side * 48)
        f.slab(fin, ((6, 0), (-8, 0), (-22, 13), (-14, 14)), -1.1, 1.1, b.hull)
        f.slab(fin, ((-13, 10.4), (-18.6, 10), (-22.4, 13.4), (-14, 14.4)), -1.4, 1.4, b.trim)
    blade = c.move(-12, 0, 24).turn(pitch=-24)  # the sword between them
    f.slab(blade, ((-1.8, -20), (1.8, -20), (1.8, 13), (0, 17), (-1.8, 13)), -0.9, 0.9, PALE)
    f.block(blade, (-2.4, -3, -21), (2.4, 3, -19), COAL)
    f.rod(blade(0, 0, -27), blade(0, 0, -20), 1.3, IRON)
    f.rod(c(-2, -5, 26), c(-4, -6, 40), 0.7, COAL, 0.5, 6)
    # Arms: the right one carries a double-barrelled gun, the left one a shield plate on the forearm.
    for which, side in ((0, 1), (1, -1)):
        top, elbow, wrist = arm(pose, c, which, (0, side * 13, 21), 15, 14)
        f.ball(top(), 4.6, IRON)
        f.block(top, (-5, side * 1.5 - 4, -5), (5.5, side * 1.5 + 4, 5), b.hull, top=(0.6, 0.7), shift=(0, -side * 0.8))
        f.rod(top(0, side * 1.5, -3), elbow(0, side * 1.5, 0), 2.7, IRON)
        e, w = elbow.move(r=side * 1.5), wrist.move(r=side * 1.5)
        f.ball(e(), 3.2, COAL)
        f.block(e, (-3, -3, -13), (3.4, 3, -1), b.hull, top=(0.8, 0.8))
        f.block(w, (-2, -2, -3.5), (2.4, 2, 1), COAL)
        if which:
            f.slab(e, ((-4, -15), (5, -15), (6, -4), (0, 3), (-5, -4)), side * 3.2, side * 4.6, b.trim, way="r")
        else:
            g = w.turn(pitch=pose.arms[0][0] + pose.arms[0][1] - 88).move(a=-1, u=-pose.recoil)
            f.block(g, (-3, -2.6, -12), (3.6, 2.6, 5), COAL, top=(0.8, 1))
            f.block(g, (-2, -2.9, 3), (2.4, 2.9, 9), IRON)
            for out in (-1.7, 1.7):
                f.rod(g(1, out, -11), g(1, out, -22), 1.5, IRON)
            muzzle(f, g(1, 0, -22), -g.axes[:, 2], 3.2, pose.flame)


# --- medium: a dock worker's build, a square chest with a hatch, a lamp beside a low head, rockets on one shoulder
def medium_leg(f, pose, leg, side):
    b = pose.b
    hip, knee, ankle, foot, (pitch, bent), *_ = leg
    dark = mix(b.hull, COAL, 0.5)
    f.ball(hip, 6, IRON)
    f.rod(hip, knee, 5.2, IRON, 4.6)
    t = limb(hip, knee)
    f.block(t, (-6, side - 5, -17), (7, side + 5, -3), b.hull, top=(1.05, 1.05))
    f.ball(knee, 5.2, COAL)
    s = limb(knee, ankle)
    f.block(s, (4.2, -4.4, -5), (7.4, 4.4, 5), b.trim, top=(0.7, 0.75), shift=(-0.6, 0))
    f.block(s, (-6, -5.4, -b.shank + 1), (6, 5.4, -4), b.hull, top=(0.86, 0.86), shift=(-0.4, 0))
    f.rod(s(-7, 2.6, -b.shank + 3), s(-5.6, 2.6, -3), 1.4, IRON)
    f.rod(s(-7, -2.6, -b.shank + 3), s(-5.6, -2.6, -3), 1.4, IRON)
    f.ball(ankle, 4.6, COAL)
    sole = Frame(ankle).turn(pitch=pitch)
    f.block(sole, (-9, -6.4, -b.sole), (b.ball + 1, 6.4, -1.5), dark, top=(0.8, 0.85))
    toe = Frame(sole(b.ball, 0, -b.sole)).turn(pitch=bent)
    f.block(toe, (-1.5, -6.8, 0), (9, 6.8, 5), b.hull, top=(0.55, 0.85), shift=(-2.2, 0))


def medium_hull(f, pose, hips, chest):
    b = pose.b
    dark, pale = mix(b.hull, COAL, 0.5), mix(b.hull, PALE, 0.35)
    f.block(hips, (-7, -11, -5), (7, 11, 4), dark, top=(1, 0.8))
    f.block(hips, (6, -4, -9), (9, 4, 3), b.hull, top=(1, 1.2))
    c = chest
    f.cylinder(c, 8, 3, 10, IRON)
    f.slab(c, ((-12, 9), (8, 9), (15, 15), (16, 28), (10, 36), (-12, 36)), -15, 15, b.hull)
    if pose.hatch:  # the hatch hangs open like a ramp, with the seat's light behind it
        f.block(c, (13, -8.5, 13), (16.6, 8.5, 30), COAL)
        f.block(c, (16, -5.5, 16), (17.2, 5.5, 27), mix(b.light, COAL, 0.25), glow=True)
        door = c.move(16, 0, 13).turn(pitch=112)
        f.block(door, (-1.5, -9.5, 0), (1.5, 9.5, 19), pale, top=(1, 0.85))
    else:
        f.block(c, (14, -9.5, 13), (18.4, 9.5, 30), pale, top=(0.8, 0.85), shift=(-0.6, 0))
        f.block(c, (18, -5.5, 20), (19, 5.5, 23), COAL)
        for side in (-1, 1):
            f.block(c, (17.4, side * 7.6 - 1, 15), (18.8, side * 7.6 + 1, 18), b.trim)
    f.block(c, (-3, -7, 36), (11, 7, 43), dark, top=(0.75, 0.8), shift=(-1, 0))
    f.block(c, (8.6, -5.4, 37.4), (11.2, 5.4, 40.4), b.light, glow=True)
    f.cylinder(c.move(4, 10.5, 39), 3.2, -2, 5, IRON, way="a")
    f.cylinder(c.move(4, 10.5, 39), 2.2, 4.6, 5.8, PALE if not pose.hatch else b.light, way="a", glow=True)
    # The engine on its back, with its two thrusters.
    f.block(c, (-21, -11, 12), (-11, 11, 35), dark, top=(0.8, 0.9), shift=(1, 0))
    for u in (17, 21, 25):
        f.block(c, (-22, -6, u), (-19.6, 6, u + 1.8), COAL)
    for side in (-1, 1):
        f.cylinder(c.move(-19, side * 7.5, 11).turn(pitch=30), 4, -5, 2, COAL, end=3.4)
        jet(f, c(-21.5, side * 7.5, 6.5), c.axes @ np.array((-0.5, 0, -0.86)), 3.6, 15, pose.jets)
        f.cylinder(c.move(-14, side * 8, 34), 2.2, 0, 7, IRON)
    # Rockets on the left shoulder.
    f.block(c, (-8, -27, 36), (9, -14.5, 47), dark, top=(1, 0.92))
    f.block(c, (-9, -27.5, 46), (10, -14, 49), b.hull, top=(0.8, 0.75))
    f.block(c, (-4, -27.7, 36), (-1, -14, 46.4), b.trim, top=(1, 0.93))
    for r in (-23.8, -17.8):
        for u in (38.6, 42.8):
            f.cylinder(c.move(8.6, r, u), 1.9, 0, 1.2, COAL, way="a", sides=8)
    for which, side in ((0, 1), (1, -1)):
        top, elbow, wrist = arm(pose, c, which, (0, side * 20, 29), 17, 16)
        f.ball(top(), 6, IRON)
        f.block(c, (-9, side * 23 - 6.5, 25), (9, side * 23 + 6.5, 37), b.hull, top=(0.7, 0.72), shift=(0, -side * 1.2))
        f.block(c, (-9.4, side * 29 - 0.9, 26), (9.4, side * 29 + 0.9, 28.6), b.trim)
        f.rod(top(0, side * 3, -3), elbow(0, side * 3, 0), 4, IRON)
        e, w = elbow.move(r=side * 3), wrist.move(r=side * 3)
        f.ball(e(), 4.4, COAL)
        f.block(e, (-5, -4.6, -15), (5, 4.6, -1), b.hull, top=(0.85, 0.85))
        f.block(w, (-3.4, -3.2, -5), (3.6, 3.2, 1), COAL)
        if not which:  # the cannon, along the forearm's side and past the fist
            g = w.turn(pitch=pose.arms[0][0] + pose.arms[0][1] - 90).move(u=-pose.recoil)
            f.block(g, (-4.6, -4, -14), (4, 4, 10), IRON, top=(0.85, 1))
            f.block(g, (-5.4, -3, -8), (-4, 3, 6), b.trim)
            f.block(g, (3.8, -2.4, -6), (9, 2.4, 0), COAL)
            f.rod(g(-0.6, 0, -13), g(-0.6, 0, -25), 2.6, COAL)
            f.rod(g(-0.6, 0, -22.5), g(-0.6, 0, -26), 3.6, IRON)
            muzzle(f, g(-0.6, 0, -26), -g.axes[:, 2], 4.4, pose.flame)


# --- heavy: a boiler on legs, hunched, its head low between great shoulders, with stacks and fuel drums
def heavy_leg(f, pose, leg, side):
    b = pose.b
    hip, knee, ankle, foot, (pitch, bent), *_ = leg
    dark = mix(b.hull, COAL, 0.5)
    f.ball(hip, 7.5, IRON)
    f.rod(hip, knee, 6.8, IRON, 6.2)
    t = limb(hip, knee)
    f.block(t, (-7.5, side * 1.5 - 6.5, -13), (8.5, side * 1.5 + 6.5, -1), b.hull, top=(1, 1))
    f.ball(knee, 6.4, COAL)
    s = limb(knee, ankle)
    f.block(s, (-8, -7.4, -b.shank - 1), (8.6, 7.4, 1), b.hull, top=(0.78, 0.8))
    f.block(s, (7.6, -3.4, -b.shank + 1), (9.8, 3.4, -1), b.trim, top=(0.8, 0.8), shift=(-1.2, 0))
    f.ball(ankle, 6, COAL)
    sole = Frame(ankle).turn(pitch=pitch)
    f.block(sole, (-11, -8, -b.sole), (b.ball + 1, 8, -1), dark, top=(0.8, 0.86))
    toe = Frame(sole(b.ball, 0, -b.sole)).turn(pitch=bent)
    for out in (-5.4, 0, 5.4):  # three broad toes
        f.block(toe, (-1.5, out - 2.4, 0), (10, out + 2.4, 5), b.hull, top=(0.55, 0.9), shift=(-2.4, 0))


def heavy_hull(f, pose, hips, chest):
    b = pose.b
    dark, pale = mix(b.hull, COAL, 0.5), mix(b.hull, PALE, 0.3)
    f.block(hips, (-10, -14, -5), (10, 14, 4), dark, top=(1, 0.9))
    c = chest
    f.cylinder(c, 12, 2, 8, IRON)
    f.slab(c, ((-17, 6), (10, 6), (19, 14), (21, 27), (13, 41), (-4, 49), (-18, 42), (-22, 20)), -17, 17, b.hull)
    f.slab(c, ((-14, 9), (9, 9), (15, 16), (17, 27), (10, 38), (-4, 45), (-15, 39), (-18, 20)), -20.5, 20.5, dark, joined=False)
    # The head, low and ahead of the shoulders, under a brow.
    f.block(c, (15, -7.5, 27), (25, 7.5, 36), dark, top=(0.8, 0.85), shift=(-1, 0))
    f.block(c, (14, -8.5, 34.6), (26.4, 8.5, 38), pale, top=(0.7, 0.8), shift=(-2, 0))
    f.block(c, (24, -5.6, 30.4), (25.8, 5.6, 32.8), b.light, glow=True)
    if pose.hatch:  # the belly plate lies open
        f.block(c, (15.5, -8.5, 10), (20.4, 8.5, 26), COAL)
        f.block(c, (19.6, -5.5, 13), (21.2, 5.5, 23), mix(b.light, COAL, 0.25), glow=True)
        door = c.move(18, 0, 10).turn(pitch=104)
        f.block(door, (-1.6, -9.5, 0), (1.6, 9.5, 15), pale, top=(1, 0.85))
    else:
        f.block(c, (15, -9.5, 10), (22.4, 9.5, 26), pale, top=(0.9, 0.85), shift=(1, 0))
        for r in (-5.6, 0, 5.6):
            f.block(c, (21.8, r - 1.2, 13), (23.6, r + 1.2, 23), dark)
    # Two stacks and two drums of fuel on its back.
    for side in (-1, 1):
        f.cylinder(c.move(-9, side * 11, 40), 3.4, 0, 15, COAL)
        f.cylinder(c.move(-9, side * 11, 40), 4.2, 13, 15.6, IRON)
        f.cylinder(c.move(-25, side * 9, 0), 6, 13, 35, b.trim, sides=10)
        f.cylinder(c.move(-25, side * 9, 0), 6.5, 18, 20, COAL, sides=10)
        f.cylinder(c.move(-25, side * 9, 0), 6.5, 28, 30, COAL, sides=10)
        f.cylinder(c.move(-21, side * 8, 7).turn(pitch=28), 4.4, -5, 2, COAL, end=3.8)
        jet(f, c(-23.4, side * 8, 2.4), c.axes @ np.array((-0.47, 0, -0.88)), 4, 15, pose.jets)
    for which, side in ((0, 1), (1, -1)):
        top, elbow, wrist = arm(pose, c, which, (2, side * 27, 28), 15, 15)
        f.ball(top(), 7.5, IRON)
        f.block(c, (-12, side * 29 - 9, 24), (15, side * 29 + 9, 41), b.hull, top=(0.68, 0.7), shift=(0, -side * 2))
        f.block(c, (-12.6, side * 38 - 1.1, 25), (15.6, side * 38 + 1.1, 28.6), b.trim)
        f.rod(top(0, side * 3, -3), elbow(0, side * 3, 0), 5.4, IRON)
        e, w = elbow.move(r=side * 3), wrist.move(r=side * 3)
        f.ball(e(), 6, COAL)
        if which:
            f.block(e, (-7, -6.6, -15), (7, 6.6, 0), b.hull, top=(0.85, 0.85))
            f.block(w, (-5.4, -5, -8), (5.6, 5, 1), COAL)
            for r in (-3.2, 0, 3.2):
                f.block(w, (3.2, r - 1.3, -9.4), (6.6, r + 1.3, -2), IRON)
        else:  # the launcher takes the place of the forearm
            g = e.turn(pitch=pose.arms[0][0] + pose.arms[0][1] - 88).move(u=-pose.recoil)
            f.block(g, (-7, -6, -12), (7, 6, 6), b.hull, top=(0.85, 0.85))
            f.cylinder(g.move(9, 0, -4), 6, -5, 5, COAL, way="r", sides=10)
            f.rod(g(0, 0, -11), g(0, 0, -24), 5, IRON, 5.6, 10)
            f.rod(g(0, 0, -23.4), g(0, 0, -24.4), 4, COAL, 4, 10)
            muzzle(f, g(0, 0, -24), -g.axes[:, 2], 5.4, pose.flame)


LEGS = {"stryder": light_leg, "atlas": medium_leg, "ogre": heavy_leg}
HULLS = {"stryder": light_hull, "atlas": medium_hull, "ogre": heavy_hull}


# ---------------------------------------------------------------- checks
def checks(b):
    """-> what is wrong with the walk, in words: the worst of each kind."""
    worst, fine = {}, 240

    def fault(kind, size, words):
        if size > worst.get(kind, (0, ""))[0]:
            worst[kind] = size, words

    moments = [walk(b, i / fine) for i in range(fine)]
    for which in (0, 1):
        track = [pose.leg(which) for pose in moments]
        for i, (hip, knee, ankle, foot, (pitch, toes), angles, reach) in enumerate(track):
            when = f"{i / fine:.2f} into the walk"
            for joint, angle in angles.items():
                low, high = LIMITS[joint]
                fault(joint, max(low - angle, angle - high), f"{joint} at {angle:.0f} degrees, {when}")
            fault("reach", reach - 0.997, f"the leg is stretched to {100 * reach:.1f}%, {when}")
            if b.hock:
                lowest = foot[2] - b.sole
            else:
                sole = Frame(ankle).turn(pitch=pitch)
                ball = sole(b.ball, 0, -b.sole)
                lowest = min(sole(-9, 0, -b.sole)[2], ball[2], Frame(ball).turn(pitch=toes)(9, 0, 0)[2])
            fault("sinks", -lowest - 0.75, f"a foot sinks {-lowest:.1f} px, {when}")
        for joint in ("hip", "knee"):  # nothing jerks: no change of speed over 6 degrees a picture from one moment to the next
            angle = np.array([t[5][joint] for t in track])
            pace = (np.roll(angle, -1) - angle) * fine / b.frames
            jerk = np.abs(np.roll(pace, -1) - pace)
            fault(joint + " jerk", jerk.max() - 6, f"the {joint} jerks by {jerk.max():.1f} degrees a picture, {jerk.argmax() / fine:.2f} into the walk")
    # What touches the ground stays where it is there: the heel or the ball goes back as fast as the Titan goes forward.
    for i in range(int(fine * b.duty) - 1):
        spots = []
        for s in (i / fine, (i + 1) / fine):
            a, u, pitch, _ = foot_at(b, s)
            sole = Frame((a, 0, u)).turn(pitch=0 if b.hock else pitch)
            spots.append([sole(x, 0, -b.sole) for x in (-b.ball, b.ball)])
        gone = stride(b) / fine
        slide = min(abs(one[0] - two[0] - gone) for one, two in zip(*spots) if min(one[2], two[2]) < 0.6) * fine / b.frames
        fault("slides", slide - 0.75, f"a foot on the ground slides {slide:.2f} px a picture")
    return [words for _, words in worst.values()]


# ---------------------------------------------------------------- the icons
def draw(job):
    name, move, step, turned, tilt = job
    pose = poses(BUILDS[name])[move][0][step]
    return body(pose).view(turned, SIZE, FOOT, tilt)


def jobs(b):
    """-> [(state, directions, delay, [what draw() needs for each picture])]"""
    out = []
    for move, (steps, delay) in poses(b).items():
        state = f"{b.name}-{move}" if move else b.name
        out.append((state, 8, delay, [(b.name, move, i, turned, FLAT) for i in range(len(steps)) for turned in DIRS[8]]))
        sides = MOVING_SIDES if move else SIDES
        for side in range(sides):
            out.append((f"{state}-{side}", 1, delay, [(b.name, move, i, side * 360 / sides, TILTED) for i in range(len(steps))]))
    return out


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--check", action="store_true", help="only compare the icons with what this draws")
    parser.add_argument("--walk", action="store_true", help="only look for faults in the walks")
    args = parser.parse_args()
    bad = 0
    for b in BUILDS.values():
        faults = checks(b)
        bad += len(faults)
        print(f"{b.name}: {speed(b):.0f} px a second, stride {stride(b):.0f} px, {b.frames / 10:g} s a cycle; " + ("; ".join(faults) or "no faults"))
    if bad or args.walk:
        return 1 if bad else 0
    files = {}
    with ProcessPoolExecutor() as pool:
        for b in BUILDS.values():
            work = jobs(b)
            drawn = iter(list(pool.map(draw, [job for *_, pictures in work for job in pictures], chunksize=8)))
            sheet = Sheet(*SIZE)
            for state, dirs, delay, pictures in work:
                sheet.add(state, [next(drawn) for _ in pictures], dirs, delay)
            files[f"{FOLDER}titan_{b.name}.dmi"] = sheet.bytes()
    return 1 if write_or_check(files, args.check) else 0


if __name__ == "__main__":
    sys.exit(main())
