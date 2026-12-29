"""Draws the Frontier's and the safe house's structures: cover, consoles, the drop pod, the evacuation ship, hideout stations, hatches.

Everything is built from solids (solid_figures.py) and drawn from every side: one picture for the flat view (four for the
energy wall, which has a direction), and "<state>-<side>" all the way round for the 2.5D view.

    python3 tests/sprites/create_frontier_structures.py           writes the icon files
    python3 tests/sprites/create_frontier_structures.py --check   says whether they are as this script draws them

Released under Civ13's AGPL-3.0 licence. Needs Pillow and numpy.
"""
from __future__ import annotations

import sys

from solid_figures import DIRS, FLAT, FLOOR, TILTED, Figure, Frame, Sheet, mix, write_or_check

SMALL, SMALL_FOOT = (48, 64), 16
POD, POD_FOOT = (80, 116), 32
SHIP, SHIP_FOOT, SHIP_SCALE, SHIP_AHEAD = (384, 280), 124, 1.4, 58  # its tile is the one at its door, and its ramp ends on the next

STEEL, DARK, BLACK = (124, 132, 144), (66, 72, 82), (34, 37, 44)
PALE, RUST, AMBER = (206, 206, 200), (168, 84, 52), (240, 172, 66)
CHAR, SAND, SLATE = (58, 54, 54), (176, 160, 128), (92, 108, 128)
CYAN, GREEN, RED = (128, 214, 232), (112, 204, 128), (214, 84, 70)
WOOD, WOOD_DARK, CLOTH = (150, 108, 68), (108, 76, 48), (186, 176, 150)
OLIVE, PAPER = (108, 116, 82), (222, 216, 196)


def strip(f, points, base, lo, hi, colour, way="a", **more):
    """A slab with an uneven top: points from one side to the other, over base."""
    points = [(q, u) for q, u in points]
    for i, ((q, u), (t, v)) in enumerate(zip(points, points[1:])):
        f.slab(FLOOR, ((q, base), (t, base), (t, v), (q, u)), lo, hi, colour, way=way, joined=i > 0, **more)


# ---------------------------------------------------------------- cover
def half_cover(worn):
    """A low plate of armour on two feet. worn is 0, 1 or 2: chipped, then torn."""
    f = Figure()
    for r in (-10, 10):
        f.block(FLOOR, (-6, r - 2, 0), (5, r + 2, 3), DARK, top=(0.7, 1))
        f.rod((-5, r, 2), (0, r, 11), 1.2, DARK)
    top = {0: ((-15, 18), (15, 18)), 1: ((-15, 18), (4, 18), (7, 14), (11, 16), (15, 15)),
           2: ((-15, 13), (-11, 15), (-6, 9), (0, 11), (4, 17), (8, 16), (12, 10), (15, 12))}[worn]
    strip(f, top, 2, 0, 4, STEEL if worn < 2 else mix(STEEL, CHAR, 0.35))
    if worn < 2:
        f.slab(FLOOR, ((-13, 11), (-13, 14), (2, 14), (2, 11)), 4, 4.6, AMBER, way="a")
    if worn:
        f.slab(FLOOR, ((5, 4), (3, 8), (8, 11), (11, 7)), 4, 4.5, CHAR, way="a")
    return f


def full_cover(worn):
    """A bulkhead as high as a man, with a slit to see through."""
    f = Figure()
    for r in (-12, 12):
        f.block(FLOOR, (-8, r - 2, 0), (7, r + 2, 3), DARK, top=(0.7, 1))
        f.rod((-7, r, 2), (0, r, 22), 1.4, DARK)
    top = {0: ((-16, 36), (-13, 39), (13, 39), (16, 36)), 1: ((-16, 36), (-13, 39), (2, 39), (5, 34), (9, 35), (12, 30), (16, 31)),
           2: ((-16, 27), (-12, 30), (-7, 22), (-1, 25), (4, 33), (9, 32), (12, 22), (16, 24))}[worn]
    strip(f, top, 2, 0, 5, STEEL if worn < 2 else mix(STEEL, CHAR, 0.35))
    f.block(FLOOR, (5, -14, 5), (6, 14, 18), DARK)
    if worn < 2:
        f.block(FLOOR, (5, -9, 26), (5.6, 3 if worn else 9, 29), BLACK)
        f.block(FLOOR, (5, -14, 20), (5.6, 14, 22), AMBER)
    if worn:
        f.slab(FLOOR, ((3, 7), (1, 13), (7, 17), (11, 12), (9, 7)), 6, 6.5, CHAR, way="a")
    return f


def energy_wall():
    """-> the emitter on the ground, and the pane that stands over it."""
    base = Figure()
    base.block(FLOOR, (-2, -15, 0), (4, 15, 4), DARK, top=(0.6, 1))
    base.block(FLOOR, (0, -13, 4), (2, 13, 5), CYAN, glow=True)
    for r in (-15, 15):
        base.block(FLOOR, (-3, r - 2, 0), (5, r + 2, 9), STEEL, top=(0.6, 0.8))
    pane = Figure()
    outline = ((-15, 6), (-15, 27), (-11, 33), (11, 33), (15, 27), (15, 6))
    pane.slab(FLOOR, outline, -0.4, 2.4, CYAN, way="a", glow=True)
    return base, pane


# ---------------------------------------------------------------- the mission's things
def med_dispenser(charges):
    f = Figure()
    f.block(FLOOR, (-6, -8, 0), (6, 8, 4), DARK)
    f.block(FLOOR, (-5, -7, 4), (4, 7, 31), PALE)
    f.block(FLOOR, (-5.4, -7.6, 31), (4.6, 7.6, 34), STEEL, top=(0.8, 0.9))
    f.block(FLOOR, (4, -5.4, 7), (5, 5.4, 11), DARK)
    f.block(FLOOR, (4, -2, 24), (4.6, 2, 30), GREEN)
    f.block(FLOOR, (4, -4, 26), (4.7, 4, 28), GREEN)
    for i in range(3):  # its doses, lit while there are some
        r = -4 + i * 4
        full = i < charges
        f.block(FLOOR, (4, r - 1.3, 14), (5.2, r + 1.3, 21), GREEN if full else BLACK, glow=full)
    return f


def conduit(done):
    """A relay for a lot of power: a box with two stacks of insulators and a cable between them."""
    f = Figure()
    body = mix(SLATE, CHAR, 0.6) if done else SLATE
    f.block(FLOOR, (-11, -14, 0), (11, 14, 4), DARK)
    f.block(FLOOR, (-9, -12, 4), (9, 12, 20), body, top=(0.92, 0.95))
    for r in (-7, 7):
        lean = FLOOR.move(0, r, 20).turn(roll=(14 if done and r > 0 else 0))
        for i in range(4):
            f.cylinder(lean, 4 - i * 0.5, i * 4, i * 4 + 2.6, CHAR if done else RUST, 3.4 - i * 0.5)
            f.cylinder(lean, 2, i * 4 + 2.6, i * 4 + 4, DARK)
        f.ball(lean(0, 0, 18), 2.4, BLACK if done else PALE)
    if done:  # its door hangs open on a burnt inside
        f.block(FLOOR, (9, -8, 6), (9.6, 6, 18), BLACK)
        f.slab(FLOOR, ((9, 6), (17, 11), (17.6, 10), (9.6, 5)), 6, 18, body, way="u")
        f.rod((9.5, -4, 14), (12, -2, 7), 0.8, RUST)
    else:
        f.rod((0, -7, 38), (0, 7, 38), 1, AMBER, glow=True)
        f.block(FLOOR, (8.6, -8, 7), (9.6, 4, 17), DARK)
        f.block(FLOOR, (8.6, 6, 12), (9.8, 10, 16), AMBER, glow=True)
    return f


def console(f, screen, body=DARK, wide=11, lit=True):
    """A desk with a leaning screen, at which somebody stands."""
    f.block(FLOOR, (-8, -wide, 0), (6, wide, 3), BLACK)
    f.block(FLOOR, (-7, -wide + 1, 3), (4, wide - 1, 15), body)
    f.slab(FLOOR, ((-7, 15), (9, 15), (9, 17), (-1, 20), (-7, 20)), -wide, wide, mix(body, PALE, 0.25))
    lean = FLOOR.move(-4, 0, 20).turn(pitch=-14)
    f.block(lean, (-1.5, -wide + 1, 0), (1, wide - 1, 14), body)
    f.block(lean, (1, -wide + 2.5, 2), (1.6, wide - 2.5, 12.4), screen, glow=lit)
    return lean


def intel_terminal(done):
    f = Figure()
    lean = console(f, BLACK if done else CYAN, lit=not done)
    if not done:
        for i, wide in enumerate((13, 8, 11, 5)):
            f.block(lean, (1.6, -7, 10 - i * 2.4), (1.9, -7 + wide, 11 - i * 2.4), mix(CYAN, BLACK, 0.6), glow=True)
    else:
        f.block(lean, (1.6, -2, 6), (1.9, 2, 8), RED, glow=True)
    f.rod((-6, -9, 20), (-7, -9, 40), 0.7, STEEL)
    f.cylinder(FLOOR.move(-7, 5, 34), 4, -1.4, 1.4, STEEL, way="a")
    f.block(FLOOR, (5, -7, 17), (8, 7, 18), BLACK)
    return f


# ---------------------------------------------------------------- the safe house
def home_terminal(colour):
    """A post with a screen, on which a small house shows."""
    f = Figure()
    f.block(FLOOR, (-6, -8, 0), (6, 8, 3), DARK)
    f.block(FLOOR, (-3, -5, 3), (2, 5, 19), STEEL, top=(0.9, 0.8))
    lean = FLOOR.move(0, 0, 18).turn(pitch=-16)
    f.block(lean, (-2.5, -10, 0), (1.5, 10, 17), DARK)
    f.block(lean, (1.5, -8.4, 2), (2.1, 8.4, 15), mix(colour, BLACK, 0.62), glow=True)
    f.slab(lean, ((-6.4, 8.4), (0, 14), (6.4, 8.4)), 2.1, 2.5, colour, way="a", glow=True)
    f.block(lean, (2.1, -4.4, 3), (2.5, 4.4, 8.6), colour, glow=True)
    f.block(lean, (2.5, -1.2, 3), (2.8, 1.2, 6.8), mix(colour, BLACK, 0.62), glow=True)
    return f


def drop_box():
    f = Figure()
    for a in (-6, 6):
        for r in (-9, 9):
            f.block(FLOOR, (a - 1, r - 1, 0), (a + 1, r + 1, 4), BLACK)
    f.block(FLOOR, (-8, -11, 4), (8, 11, 24), OLIVE)
    f.slab(FLOOR, ((-8, 24), (8, 24), (8, 26), (4, 30), (-4, 30), (-8, 26)), -11, 11, mix(OLIVE, PALE, 0.12))
    f.block(FLOOR, (8, -8, 18), (9, 8, 21), BLACK)
    f.block(FLOOR, (8, -8.6, 21), (10, 8.6, 22.4), STEEL)
    f.block(FLOOR, (8, -7, 6), (8.7, 7, 15), mix(OLIVE, BLACK, 0.25))
    f.block(FLOOR, (8.7, 3, 9), (9.6, 5, 12), AMBER)
    return f


def board(kind):
    """A board on two legs with what is pinned on it."""
    f = Figure()
    for r in (-12, 12):
        f.block(FLOOR, (-1.5, r - 1.2, 0), (1.5, r + 1.2, 34), WOOD_DARK)
        f.block(FLOOR, (-6, r - 1.2, 0), (6, r + 1.2, 2), WOOD_DARK)
    f.block(FLOOR, (-1, -14, 12), (1.4, 14, 34), WOOD)
    f.block(FLOOR, (1.4, -12.4, 13.6), (1.8, 12.4, 32.4), mix(SAND, WOOD, 0.4) if kind != "map" else mix(OLIVE, PALE, 0.35))
    on = 1.8
    if kind == "notes":
        for r, u, w, h, c in ((-11, 23, 7, 8, PAPER), (-2, 25, 6, 6, PAPER), (6, 22, 5, 9, PAPER), (-9, 15, 8, 6, (188, 200, 210)), (2, 15, 8, 6, PAPER)):
            f.block(FLOOR, (on, r, u), (on + 0.4, r + w, u + h), c)
            f.block(FLOOR, (on + 0.4, r + w / 2 - 0.6, u + h - 1.6), (on + 1, r + w / 2 + 0.6, u + h - 0.4), RED)
    elif kind == "groups":
        for i, c in enumerate((SLATE, RUST, OLIVE)):
            r = -11 + i * 8
            f.block(FLOOR, (on, r, 17), (on + 0.4, r + 6, 30), PAPER)
            f.block(FLOOR, (on + 0.4, r + 1, 19), (on + 0.8, r + 5, 23), c)
            f.block(FLOOR, (on + 0.4, r + 1.8, 23.6), (on + 0.8, r + 4.2, 27), (204, 164, 132))
    else:
        for (r, u), (q, v) in (((-12, 15), (-5, 18)), ((-5, 18), (-1, 25)), ((-1, 25), (5, 24)), ((5, 24), (12, 30))):  # a river
            f.slab(FLOOR, ((r, u - 1.3), (q, v - 1.3), (q, v + 1.3), (r, u + 1.3)), on, on + 0.4, (120, 164, 178), way="a", joined=r > -12)
        for r, u, w, h in ((-10, 24, 6, 5), (3, 16, 7, 5)):
            f.block(FLOOR, (on, r, u), (on + 0.4, r + w, u + h), DARK)
        f.block(FLOOR, (on + 0.4, 4.4, 21), (on + 1.2, 7, 23.6), RED)
        f.block(FLOOR, (on + 0.4, -6, 19), (on + 1.2, -3.4, 21.6), AMBER)
    return f


def table(f, colour=WOOD, wide=15, deep=9, high=16, dark=WOOD_DARK):
    for a in (-deep + 1.5, deep - 1.5):
        for r in (-wide + 1.5, wide - 1.5):
            f.block(FLOOR, (a - 1.3, r - 1.3, 0), (a + 1.3, r + 1.3, high - 2), dark)
    f.block(FLOOR, (-deep, -wide, high - 2), (deep, wide, high), colour)


def reference_desk():
    f = Figure()
    table(f)
    slope = FLOOR.move(1, 0, 17).turn(pitch=-10)
    f.block(slope, (-5, -7, 0), (5, 7, 1), RUST)
    f.block(slope, (-4.4, -6.4, 1), (4.4, -0.3, 2.2), PAPER)
    f.block(slope, (-4.4, 0.3, 1), (4.4, 6.4, 2.2), PAPER)
    for i in range(3):
        f.block(slope, (-3 + i * 2.4, -5.4, 2.2), (-2 + i * 2.4, -1.4, 2.4), (140, 132, 116))
        f.block(slope, (-3 + i * 2.4, 1.4, 2.2), (-2 + i * 2.4, 5.4, 2.4), (140, 132, 116))
    for i, c in enumerate((SLATE, OLIVE, RUST)):
        f.block(FLOOR, (-7, 8 + i * 2, 16), (-1, 9.8 + i * 2, 25 - i), c)
    f.cylinder(FLOOR.move(-5, -11, 16), 2.6, 0, 1.4, DARK)
    f.rod((-5, -11, 17), (-3, -11, 27), 0.7, DARK)
    f.cylinder(FLOOR.move(-2, -11, 25), 3.4, 0, 3, GREEN, 1.8)
    return f


def range_console():
    f = Figure()
    lean = console(f, mix(GREEN, BLACK, 0.72), body=OLIVE, wide=9)
    for r, c in ((5, GREEN), (3.4, mix(GREEN, BLACK, 0.72)), (1.7, AMBER)):
        f.cylinder(lean.move(1.6 + (5 - r) * 0.12, 0, 7.2), r, 0, 0.3, c, way="a", sides=16, glow=True)
    f.block(FLOOR, (6, 3, 16.6), (8, 5.4, 18), RED)
    f.block(FLOOR, (6, -5.4, 16.6), (8, -3, 18), GREEN)
    return f


def racks(level):
    f = Figure()
    for a in (-6, 6):
        for r in (-14, 14):
            f.block(FLOOR, (a - 1, r - 1, 0), (a + 1, r + 1, 42), DARK)
    for u in (3, 16, 29, 41):
        f.block(FLOOR, (-7, -15, u), (7, 15, u + 1.4), STEEL)
    goods = [(-12, 4.4, 10, 9, OLIVE), (1, 4.4, 11, 7, WOOD), (-12, 17.4, 8, 8, RUST), (-2, 17.4, 5, 9, SLATE), (5, 17.4, 8, 6, SAND),
             (-12, 30.4, 11, 7, SAND), (1, 30.4, 5, 9, OLIVE), (7, 30.4, 6, 6, DARK)]
    for r, u, w, h, c in goods[:2 + 3 * min(level, 2) if level < 3 else None]:
        f.block(FLOOR, (-5, r, u), (5.4, r + w, u + h), c)
        f.block(FLOOR, (5.4, r + w / 2 - 1.4, u + h / 2 - 1), (5.8, r + w / 2 + 1.4, u + h / 2 + 1), PAPER)
    return f


def workbench(level):
    f = Figure()
    table(f, deep=9)
    f.block(FLOOR, (-9, -15, 16), (-7.6, 15, 34 if level > 1 else 24), WOOD_DARK)
    f.block(FLOOR, (1, 6, 16), (7, 12, 19), DARK)  # a vice
    f.block(FLOOR, (3, 5, 19), (5, 8, 23), STEEL)
    f.block(FLOOR, (3, 10, 19), (5, 13, 23), STEEL)
    f.rod((4, 13, 21), (4, 16, 21), 0.8, PALE)
    f.rod((3, -11, 17), (0, -3, 17), 0.9, WOOD)  # a hammer
    f.block(FLOOR, (-2, -4, 16), (2, -1.6, 18.6), STEEL)
    if level > 1:  # tools on the wall of it
        for r, h in ((-11, 11), (-7, 9), (-3, 12)):
            f.rod((-7, r, 31), (-7, r, 31 - h), 0.9, STEEL)
            f.rod((-7, r, 31 - h), (-7, r, 27 - h), 1.2, RUST)
        f.block(FLOOR, (-7.6, 3, 24), (-6.8, 12, 31), PAPER)
    if level > 2:  # a drill press
        f.block(FLOOR, (-6, -14, 16), (0, -9, 17.4), DARK)
        f.rod((-5, -11.5, 17), (-5, -11.5, 40), 1.1, STEEL)
        f.block(FLOOR, (-6, -14, 32), (3, -9, 39), RUST)
        f.rod((1, -11.5, 32), (1, -11.5, 24), 1, PALE, 0.4)
    return f


def medstation(level):
    f = Figure()
    f.block(FLOOR, (-9, -15, 0), (9, 15, 15), PALE)
    f.block(FLOOR, (-9.4, -15.4, 15), (9.6, 15.4, 17), mix(PALE, STEEL, 0.5))
    for r in (-7.5, 7.5):
        f.block(FLOOR, (9, r - 6, 3), (9.6, r + 6, 13), mix(PALE, STEEL, 0.25))
        f.block(FLOOR, (9.6, r - 2, 10), (10.2, r + 2, 11.2), DARK)
    f.block(FLOOR, (-9, -13, 17), (-5, 5, 33), PALE)
    f.block(FLOOR, (-5, -6, 21), (-4.4, -2, 30), GREEN)
    f.block(FLOOR, (-5, -8.5, 23.5), (-4.3, 0.5, 27.5), GREEN)
    f.block(FLOOR, (0, -11, 17), (6, -3, 21), RUST)
    f.block(FLOOR, (6, -8, 18), (6.4, -6, 20.4), PALE)
    if level > 1:
        for r, c in ((1, AMBER), (4.4, CYAN), (7.8, RED)):
            f.cylinder(FLOOR.move(3, r, 17), 1.4, 0, 5, c, 1.2, sides=8)
            f.cylinder(FLOOR.move(3, r, 22), 0.8, 0, 1.2, DARK, sides=8)
    if level > 2:  # a drip
        f.rod((-6, 12, 17), (-6, 12, 42), 0.8, STEEL)
        f.rod((-6, 8, 42), (-6, 12.8, 42), 0.7, STEEL)
        f.block(FLOOR, (-7, 6, 32), (-5, 10, 40), (196, 222, 226))
    return f


def radio_desk(level):
    f = Figure()
    table(f, dark=DARK, colour=mix(WOOD, DARK, 0.3))
    f.block(FLOOR, (-7, -13, 16), (3, 4, 28), OLIVE)
    f.block(FLOOR, (3, -11, 22), (3.6, -3, 26), AMBER, glow=True)
    for r in (-9.6, -5, 0.4):
        f.cylinder(FLOOR.move(3, r, 19), 1.4, 0, 1.4, BLACK, way="a", sides=8)
    f.cylinder(FLOOR.move(3, 0.4, 24), 2.2, 0, 0.8, BLACK, way="a", sides=8)
    f.rod((-5, -11, 28), (-6, -11, 46), 0.7, STEEL)
    f.block(FLOOR, (3, 6, 16), (8, 13, 16.8), PAPER)
    f.rod((0, 10, 16), (1, 10, 22), 0.7, DARK)
    f.ball((1, 10, 23), 1.7, STEEL)
    if level > 1:
        f.block(FLOOR, (-7, 5, 16), (-1, 14, 25), DARK)
        f.block(FLOOR, (-1, 6.4, 18), (-0.4, 12.6, 24), CYAN, glow=True)
    if level > 2:
        f.rod((-6, 13, 25), (-6, 13, 40), 0.7, STEEL)
        f.cylinder(FLOOR.move(-5, 9, 38), 5, -0.6, 0.8, STEEL, 3.6, way="a")
    return f


def case_locker(level):
    f = Figure()
    f.block(FLOOR, (-8, -11, 0), (8, 11, 3), BLACK)
    f.block(FLOOR, (-7.6, -10.6, 3), (7, 10.6, 40), SLATE)
    f.block(FLOOR, (-8, -11, 40), (7.6, 11, 42), DARK)
    f.block(FLOOR, (7, -9, 6), (8, 9, 38), mix(SLATE, PALE, 0.12))
    f.cylinder(FLOOR.move(8, 0, 23), 4, 0, 1.4, STEEL, way="a")
    for turn in range(3):
        g = FLOOR.move(9.4, 0, 23).turn(roll=turn * 60)
        f.block(g, (0, -5, -0.6), (1, 5, 0.6), PALE)
    for i in range(3):
        on = i < level
        f.block(FLOOR, (8, -6 + i * 5, 32), (8.6, -4 + i * 5, 34), GREEN if on else BLACK, glow=on)
    for u in (10, 34):
        f.block(FLOOR, (7, 9, u), (8.6, 10.6, u + 4), DARK)
    return f


# ---------------------------------------------------------------- the drop pod and the evacuation ship
def drop_pod(state):
    """state: "fall" burns below, "shut" stands on the ground, "open" has its three doors down."""
    f = Figure()
    f.cylinder(FLOOR, 13, 0, 5, CHAR, 18, sides=16)
    f.cylinder(FLOOR, 18, 5, 8, BLACK, sides=16)
    f.cylinder(FLOOR, 16, 8, 16, mix(PALE, CHAR, 0.35), sides=16)
    doors = (0, 120, 240)
    if state == "open":
        f.cylinder(FLOOR, 5, 16, 42, DARK, sides=8)
        for yaw in (60, 180, 300):  # what holds the roof up
            g = FLOOR.turn(yaw=yaw)
            f.block(g, (11, -6, 14), (15.4, 6, 44), PALE)
            f.block(g, (15.4, -2, 18), (16.2, 2, 40), RUST)
        for yaw in doors:
            g = FLOOR.turn(yaw=yaw)
            f.block(g, (5, -2.4, 20), (6, 2.4, 34), AMBER, glow=True)
            f.slab(g, ((16, 9), (31, 0), (32, 1.4), (17, 11)), -7.5, 7.5, STEEL)
            f.slab(g, ((20, 8.4), (28, 3.4), (28.4, 4), (20.4, 9)), -5, 5, DARK)
    else:
        f.cylinder(FLOOR, 16, 16, 44, PALE, sides=16)
        for yaw in doors:
            g = FLOOR.turn(yaw=yaw)
            f.block(g, (14, -6, 14), (16.4, 6, 40), mix(PALE, STEEL, 0.4))
            f.block(g, (16.4, -2.5, 30), (17, 2.5, 35), BLACK)
            f.block(g, (16.4, -5, 18), (17, 5, 20), RUST)
    f.cylinder(FLOOR, 16.6, 42, 47, RUST, sides=16)
    f.cylinder(FLOOR, 15.4, 47, 56, PALE, 8, sides=16)
    f.cylinder(FLOOR, 7, 56, 60, DARK, 5, sides=12)
    for yaw in (60, 180, 300):
        f.slab(FLOOR.turn(yaw=yaw), ((14, 45), (20, 52), (20, 62), (16, 62), (9, 54)), -1, 1, DARK)
    if state == "fall":
        f.cylinder(FLOOR, 10, -11, 1, AMBER, 14, sides=12, glow=True)
        f.cylinder(FLOOR, 3, -26, -11, (255, 224, 164), 8, sides=12, glow=True)
    return f


def evac_ship(state):
    """state: "air" flies with its ramp up, "land" stands with it down. Its nose is ahead."""
    f = Figure()
    hull, trim, down = SLATE, SAND, state == "land"
    up = FLOOR.move(0, 0, 14)
    ring = lambda w, lo, hi: ((-w * 0.7, lo), (-w, lo + (hi - lo) * 0.35), (-w, hi - (hi - lo) * 0.35), (-w * 0.6, hi), (w * 0.6, hi), (w, hi - (hi - lo) * 0.35), (w, lo + (hi - lo) * 0.35), (w * 0.7, lo))
    stations = ((-58, 14, 5, 30), (-50, 17, 0, 32), (18, 17, 0, 32), (44, 14, 1, 28), (66, 8, 4, 18), (74, 4, 7, 13))
    for (a, w, lo, hi), (b, v, low, high) in zip(stations, stations[1:]):  # the hull, one length after the other
        one, two = [up(a, r, u) for r, u in ring(w, lo, hi)], [up(b, r, u) for r, u in ring(v, low, high)]
        f.solid([one, two] + [(one[i], one[(i + 1) % 8], two[(i + 1) % 8], two[i]) for i in range(8)], hull, joined=a > -58)
    f.slab(up, ((36, 29.6), (52, 24.4), (60, 20), (46, 20), (34, 24)), -11, 11, BLACK)  # its glass
    f.slab(up, ((37, 30.2), (51, 25.6), (55, 23), (36, 27)), -7.5, 7.5, (92, 128, 146))
    f.block(up, (-46, -17.6, 12), (16, 17.6, 17), trim)
    f.block(up, (-40, -9, 31), (8, 9, 35), mix(hull, DARK, 0.4), top=(0.85, 0.7))
    for side in (-1, 1):
        f.block(up, (-4, 17 if side > 0 else -21, 6), (14, 21 if side > 0 else -17, 25), mix(hull, DARK, 0.25))  # a side door
        f.slab(up, ((-26, 18), (-26, 23), (2, 23), (8, 18)), 14 if side > 0 else -44, 44 if side > 0 else -14, hull)  # a wing
        pod = up.move(-10, side * 47, 20).turn(pitch=0 if not down else 0)
        f.cylinder(pod, 9, -20, 18, mix(hull, DARK, 0.3), way="a")
        f.cylinder(pod, 9.6, 18, 22, trim, 8, way="a")
        f.cylinder(pod, 7, 21.4, 22.4, BLACK, way="a")
        f.cylinder(pod, 8.4, -26, -20, DARK, 9, way="a")
        if not down:
            f.cylinder(pod, 0.8, -46, -26, CYAN, 6.4, way="a", glow=True)
            f.cylinder(pod, 6.4, -12, -8, DARK, 5, way="u")
            f.cylinder(pod, 0.8, -30, -12, CYAN, 5, way="u", glow=True)
        else:
            f.cylinder(pod, 6, -26.6, -25.6, BLACK, way="a")
        f.slab(up, ((-60, 26), (-46, 28), (-54, 50), (-64, 50)), side * 14 - 1.2, side * 14 + 1.2, trim)  # a fin
        f.slab(up, ((-62, 30), (-50, 30), (-56, 32), (-62, 32)), 13 if side > 0 else -30, 30 if side > 0 else -13, hull)
        if down:
            for a in (-36, 28):
                f.rod(up(a, side * 11, 2), (a, side * 15, 3), 1.8, DARK)
                f.block(FLOOR, (a - 6, side * 15 - 3, 0), (a + 6, side * 15 + 3, 3), BLACK, top=(0.7, 0.7))
    if down:
        f.block(up, (-59, -11, 4), (-57.8, 11, 25), BLACK)
        f.block(up, (-59.6, -8, 21), (-58.8, 8, 23), AMBER, glow=True)
        f.slab(FLOOR, ((-58, 17), (-84, 0), (-85, 1.6), (-58, 19)), -11, 11, STEEL)
        for a, u in ((-64, 14.2), (-71, 9.6), (-78, 5)):
            f.block(FLOOR, (a - 1, -9, u), (a + 1, 9, u + 1.4), DARK)
    else:
        f.slab(up, ((-58, 3), (-62, 16), (-61, 27), (-57, 27)), -11, 11, STEEL)
    f.faces = [((points + (SHIP_AHEAD, 0, 0)) * SHIP_SCALE, across, colour, solid, glow) for points, across, colour, solid, glow in f.faces]  # so that people fit through its door
    return f


# ---------------------------------------------------------------- the files
def all_round(sheet, name, figure, size, foot, sides=16, flat=0):
    sheet.add(name, [figure.view(flat, size, foot, FLAT)])
    for side in range(sides):
        sheet.add(f"{name}-{side}", [figure.view((flat + side * 360 / sides) % 360, size, foot, TILTED)])


def small_things():
    for i, end in enumerate(("", "-worn", "-torn")):
        yield "half" + end, half_cover(i)
        yield "full" + end, full_cover(i)
    for charges in range(4):
        yield f"dispenser{charges}", med_dispenser(charges)
    yield "conduit", conduit(False)
    yield "conduit-done", conduit(True)
    yield "intel", intel_terminal(False)
    yield "intel-done", intel_terminal(True)
    yield "home", home_terminal(GREEN)
    yield "return", home_terminal(CYAN)
    yield "dropbox", drop_box()
    for kind in ("notes", "groups", "map"):
        yield "board " + kind, board(kind)
    yield "atlas desk", reference_desk()
    yield "range console", range_console()
    for level in (1, 2, 3):
        yield f"racks{level}", racks(level)
        yield f"workbench{level}", workbench(level)
        yield f"medstation{level}", medstation(level)
        yield f"contacts{level}", radio_desk(level)
        yield f"pouch{level}", case_locker(level)


def pane_view(turned, tilt):
    from PIL import Image
    base, pane = energy_wall()
    glass = pane.view(turned, SMALL, SMALL_FOOT, tilt, line=False)
    light = glass.getchannel("A")
    edge = light.copy()
    inner = Image.new("L", light.size)
    # the rim of the pane is brighter than its middle
    for x in range(1, light.width - 1):
        for y in range(1, light.height - 1):
            if light.getpixel((x, y)) and all(light.getpixel(p) for p in ((x - 1, y), (x + 1, y), (x, y - 1), (x, y + 1))):
                inner.putpixel((x, y), 255)
    glass.putalpha(Image.composite(Image.new("L", light.size, 96), edge.point(lambda v: 205 if v else 0), inner))
    out = Image.new("RGBA", glass.size)
    out.alpha_composite(glass)
    out.alpha_composite(base.view(turned, SMALL, SMALL_FOOT, tilt))
    return out


def hatch():
    """An open round hatch in the floor seen from above: a steel collar, a shaft with rungs, and its lid pushed aside."""
    from PIL import Image
    out = Image.new("RGBA", (32, 32))
    shades = lambda colour: [mix(colour, BLACK, part) for part in (0.0, 0.28, 0.5)]
    lit, plain, low = shades(STEEL)
    lid_lit, lid, lid_low = shades(mix(SLATE, PALE, 0.25))
    for x in range(32):
        for y in range(32):
            # the hatch: its middle, and how far from it this pixel is
            a, b = x - 13.5, y - 18.5
            away = (a * a + b * b) ** 0.5
            colour = None
            if away <= 12.6:
                colour = BLACK
            if away <= 11.6:
                colour = lit if a + b < -9 else (low if a + b > 9 else plain)
                if away > 9.4 and abs(abs(a) - abs(b)) < 1 and away < 11:
                    colour = RUST  # its bolts
            if away <= 8.6:
                colour = (18, 19, 23)
                if a + b > 3 and away > 6.4:
                    colour = (44, 47, 54)  # the far wall of the shaft, where light falls in
                if abs(a) < 4.6 and y in (14, 18, 22):
                    colour = plain if y == 14 else (low if y == 18 else (52, 57, 66))
                if abs(abs(a) - 4) < 0.8 and away < 7.8:
                    colour = low if y < 19 else (52, 57, 66)
            # its lid, which lies over its edge
            a, b = x - 23.5, y - 7.5
            away = (a * a + b * b) ** 0.5
            if away <= 8.2:
                colour = BLACK
            if away <= 7.2:
                colour = lid_lit if a + b < -5 else (lid_low if a + b > 5 else lid)
                if 4.6 < away < 5.6:
                    colour = lid_low
                if abs(b) < 1 and 1 < abs(a) < 3:
                    colour = BLACK  # the two holes it is lifted by
            if colour:
                out.putpixel((x, y), tuple(int(v) for v in colour) + (255,))
    return out


def files():
    ground = Sheet(32, 32)
    ground.add("hatch", [hatch()])
    small = Sheet(*SMALL)
    for name, figure in small_things():
        all_round(small, name, figure, SMALL, SMALL_FOOT)
    small.add("wall", [pane_view(turned, FLAT) for turned in DIRS[4]], 4)
    for side in range(16):
        small.add(f"wall-{side}", [pane_view(side * 22.5, TILTED)])
    pod = Sheet(*POD)
    for state in ("fall", "shut", "open"):
        all_round(pod, "pod-" + state if state != "shut" else "pod", drop_pod(state), POD, POD_FOOT)
    ship = Sheet(*SHIP)
    for state in ("air", "land"):
        # Seen from behind in the flat view, where its ramp comes down.
        all_round(ship, "ship" if state == "land" else "ship-air", evac_ship(state), SHIP, SHIP_FOOT, 32, 180)
    return {"icons/obj/frontier/ground.dmi": ground.bytes(), "icons/obj/frontier/structures.dmi": small.bytes(), "icons/obj/frontier/drop_pod.dmi": pod.bytes(), "icons/obj/frontier/dropship.dmi": ship.bytes()}


if __name__ == "__main__":
    sys.exit(bool(write_or_check(files(), "--check" in sys.argv)))
