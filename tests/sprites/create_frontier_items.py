"""Draws what pilots and raiders of the Frontier carry: launchers, thrown charges, the data knife, batteries, the jumpkit, kits and cases.

Each thing is built once from solids (solid_figures.py) and drawn as it lies, as it is carried in either hand from all
four sides, and, for the jumpkit, as it is worn on the belt. What the hand or the body would hide of a carried thing is
left out, along the masks of a bare man (create_chemistry_held.py).

    python3 tests/sprites/create_frontier_items.py            writes the icon files
    python3 tests/sprites/create_frontier_items.py --check    says whether they are as this script draws them

Released under Civ13's AGPL-3.0 licence. Needs Pillow and numpy.
"""
from __future__ import annotations

import math
import sys

import numpy as np
from PIL import Image, ImageOps

from create_chemistry_held import body_masks
from solid_figures import FLAT, FLOOR, Figure, Sheet, mix, write_or_check

STEEL, DARK, BLACK = (128, 136, 148), (72, 78, 90), (38, 41, 48)
PALE, RUST, AMBER = (206, 206, 200), (178, 90, 56), (240, 172, 66)
SLATE, OLIVE, SAND = (96, 112, 134), (112, 122, 86), (178, 162, 130)
CYAN, GREEN, RED, VIOLET = (128, 214, 232), (112, 214, 132), (214, 84, 70), (176, 140, 228)
SIZE = (32, 32)
SOUTH, NORTH, EAST, WEST = range(4)  # the order of an icon's directions
TURNED = (0, 180, 90, 270)


# ---------------------------------------------------------------- the things, their grip at (0, 0, 0) and their front ahead
def charge_rifle(f, at):
    f.block(at, (-9, -1.2, -1), (-2, 1.2, 3), DARK, top=(1, 0.9))  # stock
    f.block(at, (-3, -1.6, 0), (7, 1.6, 4.4), SLATE)
    f.block(at, (-1, -1, -3.4), (1.2, 1, 0), BLACK)
    for u in (0.4, 3.2):  # two rails, with the charge between them
        f.block(at, (7, -1, u), (18, 1, u + 1.4), STEEL)
    f.block(at, (6, -0.7, 1.8), (16, 0.7, 3.2), AMBER, glow=True)
    f.block(at, (0, -0.8, 4.4), (5, 0.8, 6), DARK)
    f.block(at, (3, -1.9, 1.4), (5.6, 1.9, 3), AMBER, glow=True)


def archer(f, at):
    f.cylinder(at.move(0, 0, 3), 2.7, -11, 11, OLIVE, way="a", sides=10)
    f.cylinder(at.move(0, 0, 3), 3.2, -13, -10, DARK, 2.7, way="a", sides=10)
    f.cylinder(at.move(0, 0, 3), 3.1, 9, 12, DARK, way="a", sides=10)
    f.cylinder(at.move(0, 0, 3), 1.9, 12, 16, RUST, 0.3, way="a", sides=8)
    f.block(at, (-1, -1, -3), (1.4, 1, 1), BLACK)
    f.block(at, (5, -1, -2), (7, 1, 1), BLACK)
    f.block(at, (0, 0.6, 5.4), (5, 2.6, 8.4), DARK)
    f.block(at, (4.6, 1, 6), (5.2, 2.2, 8), CYAN, glow=True)


def mgl(f, at):
    f.block(at, (-9, -1.1, -1.4), (-3, 1.1, 2.4), DARK, top=(1, 0.9))
    f.block(at, (-3, -1.4, 0), (1, 1.4, 4), STEEL)
    f.block(at, (-1.4, -1, -3.4), (0.8, 1, 0), BLACK)
    f.cylinder(at.move(0, 0, 2), 4, 1, 7, SLATE, way="a", sides=12)  # the drum
    for turn in range(0, 360, 60):
        spot = at.move(0, 0, 2).turn(roll=turn)
        f.cylinder(spot.move(0, 0, 2.7), 0.9, 7, 7.6, AMBER, way="a", sides=6)
    f.cylinder(at.move(0, 0, 3), 1.7, 7, 15, STEEL, way="a", sides=8)
    f.cylinder(at.move(0, 0, 3), 2.2, 13, 15.6, DARK, way="a", sides=8)
    f.block(at, (8, -1, -2), (10, 1, 1.6), BLACK)


def thunderbolt(f, at):
    f.block(at, (-9, -1.8, 0), (6, 1.8, 5.4), SLATE)
    f.block(at, (-10, -1.4, -1), (-8, 1.4, 5), DARK)
    f.block(at, (-1, -1, -3.4), (1.2, 1, 0), BLACK)
    f.block(at, (-6, -2, 1.6), (3, 2, 2.8), CYAN, glow=True)
    for r in (-2.4, 2.4):  # two arms that hold the spark
        f.block(at, (5, r - 0.7, 0.6), (14, r + 0.7, 2), STEEL)
        f.block(at, (12, r - 0.8, 0.6), (15, r + 0.8, 4.4), DARK)
    f.block(at, (5, -0.8, 4), (13, 0.8, 5.4), STEEL)
    f.ball(at(10, 0, 2.6), 2, CYAN, glow=True)
    f.block(at, (-3, -0.8, 5.4), (3, 0.8, 7), DARK)


def arc_grenade(f, at):
    f.ball(at(0, 0, 0), 3.6, SLATE)
    f.cylinder(at, 3.8, -0.8, 0.8, CYAN, sides=12, glow=True)
    f.cylinder(at, 1.5, 3, 4.8, DARK, sides=8)
    f.block(at, (-0.6, 0, 4), (0.6, 3.4, 4.8), STEEL)


def star(f, at, points, colour, core, long):
    for i in range(points):
        arm = at.turn(roll=360 * i / points)
        f.slab(arm, ((-1.7, 0.6), (1.7, 0.6), (0, long)), -0.7, 0.7, colour, way="a")
    f.cylinder(at, 2.4, -1, 1, DARK, way="a", sides=8)
    f.cylinder(at, 1.5, -1.3, 1.3, core, way="a", sides=8, glow=True)


def firestar(f, at):
    star(f, at, 4, STEEL, AMBER, 6.6)


def gravity_star(f, at):
    star(f, at, 3, DARK, VIOLET, 7)


def data_knife(f, at):
    f.block(at, (-1, -1.2, -4), (1, 1.2, 2), BLACK)
    f.block(at, (-1.3, -1.6, 2), (1.3, 1.6, 3), STEEL)
    f.block(at, (1, -0.7, -2.6), (1.3, 0.7, 0.8), CYAN, glow=True)
    f.slab(at, ((-1.2, 3), (1.3, 3), (1.3, 9), (0, 11.6), (-1.2, 9.6)), -0.4, 0.4, PALE, way="a")


def titan_battery(f, at):
    f.cylinder(at, 3.6, -5, -3.4, DARK, sides=10)
    f.cylinder(at, 3, -3.4, 4, GREEN, sides=10, glow=True)
    f.cylinder(at, 3.6, 4, 5.6, DARK, sides=10)
    for turn in range(0, 360, 90):
        rib = at.turn(yaw=turn + 45)
        f.block(rib, (2.7, -0.6, -4), (3.7, 0.6, 5), STEEL)
    f.block(at, (-0.7, -2, 7), (0.7, 2, 8), STEEL)
    for r in (-2, 2):
        f.block(at, (-0.6, r - 0.5, 5.6), (0.6, r + 0.5, 7.6), STEEL)


def intel_core(f, at):
    """A sealed data core: a dark case with a lit pane and a row of contacts."""
    f.block(at, (-1.2, -3.4, -4.4), (1.2, 3.4, 4.4), DARK, top=(1, 0.8))
    f.block(at, (1.2, -2.2, -1.6), (1.6, 2.2, 3), CYAN, glow=True)
    f.block(at, (1.2, -2.6, -3.4), (1.5, 2.6, -2.4), AMBER)
    for r in (-2, 0, 2):
        f.block(at, (-0.6, r - 0.5, -5.8), (0.6, r + 0.5, -4.4), STEEL)
    for r in (-3.6, 3.6):
        f.block(at, (-1.4, r - 0.5, -3), (1.4, r + 0.5, 3.4), STEEL)


def jumpkit(f, at):
    """A small pack for the back of the belt, with a nozzle on either side."""
    f.block(at, (-2.2, -4, -2.4), (1.4, 4, 3), SLATE, top=(0.8, 0.9))
    f.block(at, (-2.7, -1.2, -0.8), (-2.1, 1.2, 1.4), AMBER, glow=True)
    for r in (-5.4, 5.4):
        f.cylinder(at.move(-0.6, r, 0), 1.7, -1.6, 3.4, STEEL, 1.5, sides=8)
        f.cylinder(at.move(-0.6, r, 0), 2, -3.8, -1.6, DARK, 1.5, sides=8)


def strap(f, at):
    """What holds it round the waist."""
    f.block(at, (3.4, -5, -0.6), (4.4, 5, 1), BLACK)
    f.block(at, (4.3, -1.2, -0.9), (4.8, 1.2, 1.3), STEEL)
    for r in (-5, 5):
        f.block(at, (-3.4, r - 0.5, -0.6), (4.4, r + 0.5, 1), BLACK)
        f.block(at, (0, r - 1, -1.2), (2.4, r + 1, 1.6), DARK)


def cms_kit(f, at):
    f.block(at, (-2, -6, -4), (2, 6, 4), OLIVE)
    f.block(at, (-2.2, -6.2, 0), (2.2, 6.2, 0.9), mix(OLIVE, BLACK, 0.4))
    f.block(at, (2, -2.6, -2.8), (2.5, 2.6, 2.8), PALE)
    for size in ((0.8, 2.2), (2.2, 0.8)):
        f.block(at, (2.5, -size[0], -size[1]), (2.9, size[0], size[1]), RED)


def surv12_kit(f, at):
    f.block(at, (-2.4, -8, -5), (2.4, 8, 4), RUST)
    f.block(at, (-2.6, -8.2, 0.4), (2.6, 8.2, 1.2), mix(RUST, BLACK, 0.4))
    f.block(at, (2.4, -3, -4.2), (2.9, 3, 3), PALE)
    for size in ((0.9, 2.6), (2.6, 0.9)):
        f.block(at, (2.9, -size[0], -0.6 - size[1]), (3.3, size[0], -0.6 + size[1]), RED)
    for r in (-3, 3):
        f.block(at, (-0.6, r - 0.6, 4), (0.6, r + 0.6, 6), BLACK)
    f.block(at, (-0.6, -3, 5.4), (0.6, 3, 6.6), BLACK)
    for r in (-6, 6):
        f.block(at, (2.4, r - 0.9, -0.6), (3.1, r + 0.9, 2.2), STEEL)


def secure_case(wide, high, colour, lights):
    def case(f, at):
        f.block(at, (-2.4, -wide, -high), (2.4, wide, high), colour)
        for r in (-wide, wide):
            for u in (-high, high):
                f.block(at, (-2.8, r - 1.4, u - 1.4), (2.8, r + 1.4, u + 1.4), DARK)
        f.block(at, (2.4, -2.6, -2), (3, 2.6, 2), BLACK)
        f.block(at, (3, -2, -0.6), (3.3, -2 + 0.8 * lights, 0.7), GREEN, glow=True)  # longer the better the case
        f.block(at, (-0.7, -2.6, high + 1), (0.7, 2.6, high + 2), BLACK)
        for r in (-2.6, 2.6):
            f.block(at, (-0.6, r - 0.5, high), (0.6, r + 0.5, high + 1.8), BLACK)
    return case


def salvage(f, at):
    """A gear, a bearing and a bolt."""
    disc = at.move(0, -3, 0)
    for i in range(8):
        tooth = disc.turn(roll=i * 45)
        f.block(tooth, (-1.2, -1.1, 3.6), (1.2, 1.1, 6), STEEL)
    f.cylinder(disc, 4.8, -1.2, 1.2, STEEL, way="a", sides=16)
    f.cylinder(disc, 1.8, -1.4, 1.4, BLACK, way="a", sides=8)
    f.cylinder(at.move(1, 5.4, -3), 3, -1, 1.2, RUST, way="a", sides=12)
    f.cylinder(at.move(1, 5.4, -3), 1.4, -1.2, 1.4, BLACK, way="a", sides=8)
    f.rod(at(1, 3, 3), at(1, 8, 5), 1, PALE)
    f.rod(at(1, 7.4, 4.8), at(1, 9, 5.4), 1.9, PALE, sides=6)


def balloon(f, at):
    """A lift balloon, still folded: a red bundle, its line and its gas."""
    f.ball(at(0, -3, 0), (3, 5, 4), RED)
    for r in (-5, -1):
        f.block(at, (-3.3, r - 0.5, -4.2), (3.3, r + 0.5, 4.2), mix(RED, BLACK, 0.45))
    f.cylinder(at.move(0, 5, 0), 2, -4.4, 3.4, OLIVE, sides=8)
    f.cylinder(at.move(0, 5, 0), 0.9, 3.4, 5.2, STEEL, sides=8)
    f.rod(at(1, 1, 2), at(1, 4, 4.4), 0.6, SAND)


LONG = {"charge_rifle": charge_rifle, "archer": archer, "mgl": mgl, "thunderbolt": thunderbolt}
SMALL = {"arc_grenade": arc_grenade, "firestar": firestar, "gravity_star": gravity_star, "data_knife": data_knife, "titan_battery": titan_battery, "intel_core": intel_core, "jumpkit": jumpkit, "cms": cms_kit, "surv12": surv12_kit}
CASES = {"alpha": secure_case(5, 4, STEEL, 1), "beta": secure_case(6, 4, SLATE, 2), "epsilon": secure_case(7, 4.4, OLIVE, 3), "gamma": secure_case(7.4, 5.4, SAND, 4), "kappa": secure_case(8.4, 6, DARK, 5)}
LYING = {"salvage": salvage, "balloon": balloon}  # with no picture of its own in the hand


# ---------------------------------------------------------------- how they are seen
def drawn(build, place, turned, tilt=FLAT, foot=16, scale=1.0, shift=(0, 0)):
    f = Figure()
    build(f, place)
    if scale != 1:
        f.faces = [(points * scale, across, colour, solid, glow) for points, across, colour, solid, glow in f.faces]
    picture = f.view(turned, SIZE, foot, tilt)
    if shift != (0, 0):
        moved = Image.new("RGBA", SIZE)
        moved.paste(picture, shift)
        picture = moved
    return picture


def middled(picture):
    """The same with what is on it in the middle."""
    left, top, right, low = picture.getbbox()
    out = Image.new("RGBA", SIZE)
    out.paste(picture.crop((left, top, right, low)), ((33 - right + left) // 2, (33 - low + top) // 2))
    return out


def lying(name, build):
    if name in LONG:
        return middled(drawn(build, FLOOR.turn(pitch=8), 90, scale=1.0))
    if name == "data_knife":
        return middled(drawn(build, FLOOR.turn(roll=40), 0, scale=1.45))
    if name == "jumpkit":  # its back, where the nozzles are
        return middled(drawn(build, FLOOR, 180, scale=1.6))
    if name in ("arc_grenade", "firestar", "gravity_star"):
        return middled(drawn(build, FLOOR.turn(roll=12), 0, scale=1.5))
    return middled(drawn(build, FLOOR, 0, scale=1.45 if name not in CASES else 1.3))


def left_out(picture, pixels):
    out = picture.copy()
    for spot in pixels:
        out.putpixel(spot, (0, 0, 0, 0))
    return out


def held(name, build, masks):
    """-> its pictures in the left hand and in the right."""
    parts, body = masks
    long = name in LONG
    right = []
    for way in (SOUTH, NORTH, EAST, WEST):
        if long:  # across the belly, and seen from the side pointing ahead
            place = FLOOR.move(6, 4, 13).turn(yaw=-90).turn(pitch=8) if way in (SOUTH, NORTH) else FLOOR.move(1, 5, 12).turn(pitch=5)
        elif name == "data_knife":
            place = FLOOR.move(3, 7.6, 12).turn(pitch=62)
        elif name in ("firestar", "gravity_star", "arc_grenade", "intel_core"):
            place = FLOOR.move(2.6, 7.4, 10.6)
        elif name == "titan_battery":
            place = FLOOR.move(4, 6.8, 11)
        elif name == "jumpkit":
            place = FLOOR.move(2, 8, 8).turn(yaw=90)
        else:  # by its handle, beside the leg
            high = 8 if name in ("surv12", "cms") else 7
            place = FLOOR.move(1, 8.4, high).turn(yaw=90)
        picture = drawn(build, place, TURNED[way], foot=0, tilt=0.12, scale=1.0 if long or name in ("jumpkit", "titan_battery") else 0.86, shift=(0, 0))
        if way == NORTH:
            hidden = body[NORTH]
        elif way == WEST:  # the hand on the far side
            hidden = body[WEST]
        else:
            hidden = parts["r_hand"][way]
            if way == EAST and not long:
                hidden = hidden | parts["r_arm"][EAST]
        right.append(left_out(picture, hidden))
    flip = ImageOps.mirror
    return [flip(right[SOUTH]), flip(right[NORTH]), flip(right[WEST]), flip(right[EAST])], right


def worn(masks):
    """The jumpkit on the belt. The arms hang over it at the sides."""
    parts, _ = masks
    out = []
    for way in (SOUTH, NORTH, EAST, WEST):
        def both(f, at):
            strap(f, at)
            jumpkit(f, at.move(-5, 0, 0.6))
        picture = drawn(both, FLOOR.move(0, 0, 11.6), TURNED[way], foot=0, tilt=0.12)
        if way == SOUTH:  # the body stands before the pack
            f = Figure()
            strap(f, FLOOR.move(0, 0, 11.6))
            front = f.view(0, SIZE, 0, 0.12)
            sides = left_out(picture, masks[1][SOUTH])
            sides.alpha_composite(front)
            picture = sides
        near = {EAST: "r", WEST: "l"}.get(way)
        for hand in (near,) if near else ("r", "l"):
            picture = left_out(picture, parts[hand + "_arm"][way] | parts[hand + "_hand"][way])
        out.append(picture)
    return out


def files():
    masks = body_masks()
    things, left, right, belt = Sheet(*SIZE), Sheet(*SIZE), Sheet(*SIZE), Sheet(*SIZE)
    for name, build in {**LONG, **SMALL, **CASES, **LYING}.items():
        things.add(name, [lying(name, build)])
        if name in LYING:
            continue
        in_left, in_right = held(name, build, masks)
        left.add(name, in_left, 4)
        right.add(name, in_right, 4)
    belt.add("jumpkit", worn(masks), 4)
    return {"icons/obj/frontier/items.dmi": things.bytes(), "icons/mob/items/lefthand_frontier.dmi": left.bytes(),
            "icons/mob/items/righthand_frontier.dmi": right.bytes(), "icons/mob/frontier/belt.dmi": belt.bytes()}


if __name__ == "__main__":
    sys.exit(bool(write_or_check(files(), "--check" in sys.argv)))
