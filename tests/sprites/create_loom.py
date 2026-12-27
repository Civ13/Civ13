#!/usr/bin/env python3
"""The Loom, the pieces it prints and the rooms they make (code/modules/landing_party/).

    icons/obj/loom.dmi            the Loom, its pieces rising layer by layer, the air unit and a puff of mist
    icons/obj/loom_tilt.dmi       the Loom and the air unit from every side, for the 2.5D view
    icons/obj/printed_pieces.dmi  the pieces as they are carried, and the window, broken window and hatch
    icons/turf/printed.dmi        the floor, the wall (one state for each way it joins) and the roof (the same)

The colours and the way of drawing are the Kettle lander's (create_lander_gear.py). Drawn by this file alone. What a
printed wall and roof are built of in the 2.5D view is in create_wall_sides.py.

    python3 tests/sprites/create_loom.py                     write the sheets
    python3 tests/sprites/create_loom.py --check             exit 1 if one is stale
    python3 tests/sprites/create_loom.py --preview out.png   a room and the Loom from straight above, and every picture
"""
import io
import math
import sys
from pathlib import Path

from PIL import Image, PngImagePlugin

sys.path.insert(0, str(Path(__file__).resolve().parent))
import create_solid_models as solids  # noqa: E402
from create_lander_gear import (BONE, BONE_DARK, CELL, CELL_LINE, DARK, GEAR, GEAR_FOOT, GEAR_TILT, GEAR_TILT_FOOT, GLASS, GLINT,  # noqa: E402
                                INK, LAMP, OCHRE, PALE, PATCH, STEEL, TEAL, WAYS, all_round, flat_view, moving_round, same, up)
from create_solid_models import Solid, mix  # noqa: E402

ICONS = solids.ROOT / "icons"
LAYERS = 16                          # LOOM_LAYERS in loom.dm
NORTH, SOUTH, EAST, WEST = 1, 2, 4, 8
FLOOR, FLOOR_SEAM = (160, 155, 142), (145, 140, 127)
CAP = mix(BONE_DARK, BONE, .35)
CLEAR = (0, 0, 0, 0)
LIGHTS = {"open": (224, 100, 52), "filling": (96, 176, 226), "good": (128, 206, 108)}
FULL = {"open": .2, "filling": .6, "good": 1}                                      # how far its gauge is lit


# ------------------------------------------------------------ the machines

def loom(flat):
    """A print bed under an arch, its solar leaf unfolded behind it."""
    k = lambda z: up(z, flat)
    body = Solid(32, 34, k(56) + 4)
    body.box(1, 4, 0, 31, 27, k(3), DARK)                                          # the foot plate
    body.box(1, 4, k(3), 31, 27, k(3) + 1, lambda x, y, z: OCHRE if y < 6 or x in (1, 30) else STEEL)
    body.box(7, 7, k(3) + 1, 25, 17, k(3) + 2, PALE)                               # the bed
    for x0 in (1, 26):                                                             # the pillars of the arch
        def pillar(x, y, z, x0=x0):
            t = z / k(38) * 38
            if t < 8:
                return OCHRE
            if 28 <= t < 31:
                return TEAL
            if y == 18 and x0 == 26 and 14 < t < 22:
                return PATCH if (x + z) % 5 else DARK
            return BONE
        body.box(x0, 18, k(3) + 1, x0 + 5, 25, k(38), pillar)
    body.box(1, 17, k(38), 31, 26, k(45), lambda x, y, z: TEAL if z == k(38) else INK if y == 17 and z == k(42) and x % 3 and 11 < x < 20 else BONE)
    body.box(12, 13, k(36), 20, 18, k(41), OCHRE)                                  # the print head
    body.box(14, 14, k(34), 18, 17, k(36), DARK)
    body.box(8, 24, k(3) + 1, 24, 27, k(20), lambda x, y, z: BONE_DARK if x in (15, 16) else BONE)   # the hoppers
    body.box(8, 23, k(20), 24, 27, k(23), DARK)
    for i in range(65):                                                            # the leaf leans back
        t = i / 64
        z, y = round(k(40) + (k(56) - k(40)) * t), round(26 + 6 * t)
        for x in range(4, 28):
            edge = x in (4, 27) or t < .04 or t > .96
            body.set(x, y, z, OCHRE if edge else CELL_LINE if x in (11, 15, 16, 20) or i % 32 < 3 else CELL)
            body.set(x, y + 1, z, BONE_DARK)
    return body


def folded(flat):
    """The same thing packed: a bone block in ochre straps, its leaf flat on the lid, a drag bar in front."""
    k = lambda z: up(z, flat)
    body = Solid(32, 32, k(28) + 3)
    for x in (4, 24):
        for y in (6, 22):
            body.box(x, y, 0, x + 4, y + 4, k(4), INK)
    body.box(3, 6, k(3), 29, 27, k(22), lambda x, y, z: OCHRE if x in (7, 8, 23, 24) else TEAL if z == k(18) else BONE)
    body.box(5, 8, k(22), 27, 25, k(24), lambda x, y, z: OCHRE if x in (5, 26) or y in (8, 24) else CELL_LINE if x in (12, 19) or y == 16 else CELL)
    body.box(12, 5, k(9), 20, 6, k(15), lambda x, y, z: INK if z == k(12) and x % 3 else PATCH)
    body.line((9, 3, k(7)), (22, 3, k(7)), STEEL)
    for x in (9, 22):
        body.line((x, 3, k(7)), (x, 6, k(7)), STEEL)
    return body


def unfolding(share):
    """On its way from folded, 0, to unfolded, 1: the block draws back off the bed, the arch rises out of it and the leaf
    on its lid swings up over the back."""
    ease = lambda a, b: (lambda t: t * t * (3 - 2 * t))(max(0, min(1, (share - a) / (b - a))))
    out, rise, swing = ease(0, .45), ease(.15, .75), ease(.4, 1)
    between = lambda a, b, t: round(a + (b - a) * t)

    def build(flat):
        k = lambda z: up(z, flat)
        body = Solid(32, 34, k(60) + 4)
        side, front = between(3, 1, out), between(6, 4, out)
        body.box(side, front, 0, 32 - side, 27, k(3), DARK)
        body.box(side, front, k(3), 32 - side, 27, k(3) + 1, lambda x, y, z: OCHRE if y < front + 2 or x in (side, 31 - side) else STEEL)
        if out > .4:
            body.box(7, 7, k(3) + 1, 25, 17, k(3) + 2, PALE)
        x0, y0 = between(3, 8, out), between(6, 24, out)                            # the block, which ends as the hoppers
        body.box(x0, y0, k(3) + 1, 32 - x0, 27, k(22), lambda x, y, z: OCHRE if x in (7, 8, 23, 24) else TEAL if z == k(18) else BONE)
        lift = k(22 + 23 * rise)                                                    # the top of the arch
        for x1 in (1, 26):
            body.box(between(x1, 5 if x1 == 1 else 22, 1 - out), 18, k(3) + 1, between(x1 + 5, 10 if x1 == 1 else 27, 1 - out), 25, max(k(8), lift - k(7)),
                     lambda x, y, z: OCHRE if z < k(8) else TEAL if lift - k(17) <= z < lift - k(14) else BONE)
        wide = between(4, 1, out)
        body.box(wide, 17, max(k(4), lift - k(7)), 32 - wide, 26, lift, lambda x, y, z: TEAL if z == lift - k(7) else BONE)
        if rise > .3:
            body.box(12, 13, lift - k(9), 20, 18, lift - k(4), OCHRE)
            body.box(14, 14, lift - k(11), 18, 17, lift - k(9), DARK)
        a, tall = math.radians(180 - 111 * swing), 17                               # the leaf turns on the back edge of the arch
        for i in range(65):
            t = i / 64
            y, z = 25 + swing + tall * t * math.cos(a), lift - k(6) * swing + k(100) / 100 * tall * t * math.sin(a)
            for x in range(4, 28):
                edge = x in (4, 27) or t < .04 or t > .96
                body.set(x, y, z + 1, OCHRE if edge else CELL_LINE if x in (11, 15, 16, 20) or i % 32 < 3 else CELL)
                body.set(x, y + math.sin(a), z, BONE_DARK)
        return body
    return build


def air_unit(state):
    """A squat machine with its back to the wall: an oxygen bottle across the top, a gauge of the room's air and one lamp."""
    def build(flat):
        k = lambda z: up(z, flat)
        body = Solid(32, 34, k(30) + 3)
        body.box(6, 20, 0, 26, 31, k(3), DARK)
        body.box(6, 20, k(3), 26, 31, k(18), lambda x, y, z: OCHRE if z < k(6) else BONE)
        low, tall = k(8), k(16) - k(8)
        gauge = lambda x, y, z: DARK if x in (8, 17) or (z + .5 - low) / tall > FULL[state] else LIGHTS[state]
        body.box(8, 19, low, 18, 20, low + tall, gauge)
        body.box(20, 19, k(11), 24, 20, max(k(11) + 2, k(15)), LIGHTS[state])               # the lamp
        body.box(20, 19, k(7), 24, 20, k(7) + 1, INK)                                      # its label
        r = k(6) if flat else 5
        for x in range(5, 27):                                                             # the bottle
            for y in range(19, 32):
                for z in range(k(18), k(18) + 2 * r + 1):
                    if math.hypot((y + .5 - 25.5) / 5, (z + .5 - k(18) - r) / r) <= 1:
                        body.set(x, y, z, PALE if x in (5, 26) else DARK if x in (9, 22) else TEAL)
        body.box(26, 24, k(18) + r - 1, 29, 27, k(18) + r + 1, STEEL)
        return body
    return build


# ------------------------------------------------------------ pieces as they are carried

def stack_of(kind):
    """Three floor or roof panels, one on the other."""
    def build(flat):
        body = Solid(32, 32, 16)
        for n in range(3):
            def shade(x, y, z, n=n):
                if n == 2 and (y == 8 or x in (6, 28)):
                    return TEAL if kind == "floor" else OCHRE
                return FLOOR if kind == "floor" else BONE
            body.box(4 + n, 6 + n, n * 3, 27 + n, 23 + n, n * 3 + 2, shade)
        if kind == "floor":
            for x, y in ((21, 11), (23, 11), (24, 11), (21, 13), (22, 13)):
                body.set(x + 2, y, 7, INK)
        else:
            body.box(6, 14, 7, 29, 15, 8, TEAL)
        return body
    return build


def upright(kind):
    """One wall panel stood on its foot, with a pane or a hatch in it."""
    def build(flat):
        body = Solid(32, 20, 26, y=6)
        for n in ((1, 0) if kind == "wall" else (0,)):
            def shade(x, y, z, n=n):
                t = z - n
                if t < 3:
                    return DARK
                if t < 6:
                    return OCHRE
                if t == 18:
                    return TEAL
                return BONE
            body.box(7 + n * 3, 6 + n * 4, 0, 23 + n * 3, 8 + n * 4, 22, shade)
        if kind == "wall":
            body.box(15, 5, 10, 20, 6, 13, lambda x, y, z: INK if z == 11 and x % 3 else PATCH)
        elif kind == "window":
            body.box(9, 5, 8, 21, 6, 17, lambda x, y, z: STEEL if x in (9, 20) or z in (8, 16) else GLINT if 0 <= x - 9 - (z - 9) < 2 else GLASS)
        else:
            hatch_on(body, 9, 21, 2, 20)
        return body
    return build


def hatch_on(body, x0, x1, z0, z1):
    """Paints a small hatch on the front of an upright panel."""
    body.box(x0, 5, z0, x1, 6, z1, lambda x, y, z: DARK if x in (x0, x1 - 1) or z in (z0, z1 - 1) else OCHRE)
    middle = (x0 + x1) // 2
    body.box(middle - 3, 5, z1 - 8, middle + 3, 6, z1 - 3, lambda x, y, z: STEEL if x in (middle - 3, middle + 2) or z in (z1 - 8, z1 - 4) else GLASS)
    body.box(middle - 3, 5, z0 + 6, middle + 3, 6, z0 + 8, PALE)


CARRIED = {"piece_floor": stack_of("floor"), "piece_roof": stack_of("roof"), "piece_wall": upright("wall"), "piece_window": upright("window"), "piece_hatch": upright("hatch")}


# ------------------------------------------------------------ flat pictures

def paint(image, x0, y0, x1, y1, colour):
    """Fills columns x0 to x1 and rows y0 to y1, both counted in."""
    for y in range(max(0, y0), min(image.height, y1 + 1)):
        for x in range(max(0, x0), min(image.width, x1 + 1)):
            image.putpixel((x, y), CLEAR if colour is None else (*(int(v) for v in colour[:3]), 255))


def floor():
    image = Image.new("RGBA", (32, 32))
    paint(image, 0, 0, 31, 31, FLOOR)
    paint(image, 0, 31, 31, 31, FLOOR_SEAM)
    paint(image, 31, 0, 31, 31, FLOOR_SEAM)
    soft = mix(FLOOR, TEAL, .55)
    for x, y in ((1, 1), (28, 1), (1, 28), (28, 28)):                              # its four fixings
        paint(image, x, y, x + 1, y + 1, soft)
    ink = mix(FLOOR, INK, .45)
    for x, y in ((21, 25), (21, 26), (21, 27), (23, 25), (24, 25), (24, 26), (23, 27), (24, 27)):    # a number, written on
        paint(image, x, y, x, y, ink)
    return image


FACE = 18                            # the first row of a wall's front, under its top


def wall(joined):
    """A wall tile from above: its top, and its front where no wall goes on to the south."""
    image = Image.new("RGBA", (32, 32))
    low = 31 if joined & SOUTH else FACE - 1
    paint(image, 0, 0, 31, low, CAP)
    left, right, top = not joined & WEST, not joined & EAST, not joined & NORTH
    rim, line = mix(BONE, (255, 255, 255), .2), mix(CAP, INK, .5)
    if top:
        paint(image, 0, 0, 31, 2, rim)
    if left:
        paint(image, 0, 0, 2, low, rim)
    if right:
        paint(image, 29, 0, 31, low, rim)
    if joined & SOUTH:                                                             # inner corners of the rim
        for ok, x0, x1 in ((joined & WEST, 0, 2), (joined & EAST, 29, 31)):
            if ok:
                paint(image, x0, FACE - 3, x1, 31, rim)
    else:
        paint(image, 0, FACE - 3, 31, FACE - 1, rim)
        front(image, 0, 31)
        if joined & WEST:
            paint(image, 0, FACE, 0, 31, mix(BONE, BONE_DARK, .7))
        for x, y in ((21, 24), (22, 24), (24, 24), (25, 24), (21, 26), (23, 26), (24, 26)):
            paint(image, x, y, x, y, mix(BONE, INK, .5))
    if joined & SOUTH and joined & WEST:
        side_front(image, 0, 2)
    if joined & SOUTH and joined & EAST:
        side_front(image, 29, 31)
    if top:
        paint(image, 0, 0, 31, 0, line)
    if left:
        paint(image, 0, 0, 0, 31, line)
    if right:
        paint(image, 31, 0, 31, 31, line)
    return image


def front(image, x0, x1):
    """A wall's front: bone, a teal band, an ochre foot."""
    paint(image, x0, FACE, x1, 31, BONE)
    paint(image, x0, FACE + 3, x1, FACE + 3, TEAL)
    paint(image, x0, 28, x1, 29, OCHRE)
    paint(image, x0, 30, x1, 31, DARK)


def side_front(image, x0, x1):
    """The bit of front that shows beside a wall running south from a corner."""
    front(image, x0, x1)


def pane(image, x0, y0, x1, y1, broken):
    """A framed pane, or what is left of one."""
    paint(image, x0, y0, x1, y1, STEEL)
    paint(image, x0 + 1, y0 + 1, x1 - 1, y1 - 1, INK if broken else GLASS)
    for y in range(y0 + 1, y1):
        for x in range(x0 + 1, x1):
            if broken:
                if (x - x0) + (y1 - y) < 5 or (x1 - x) + (y - y0) < 4 or (x1 - x) + (y1 - y) < 4:
                    image.putpixel((x, y), (*GLINT, 255))
            elif 0 <= (x - x0) - (y1 - y) - 2 < 2:
                image.putpixel((x, y), (*GLINT, 255))


def window(run, broken=False):
    """A window in a wall that runs east and west ("h") or north and south ("v")."""
    if run == "h":
        image = wall(EAST | WEST)
        paint(image, 20, 23, 26, 27, BONE)
        pane(image, 3, FACE + 1, 28, 27, broken)
        pane(image, 3, 5, 28, 11, broken)
    else:
        image = wall(NORTH | SOUTH)
        pane(image, 12, 2, 19, 29, broken)
    return image


def hatch(share):
    """The hatch from the front. share: how much of its opening the door still fills, from 1 (shut) to 0 (open)."""
    image = Image.new("RGBA", (32, 32))
    paint(image, 0, 0, 31, 31, BONE)
    paint(image, 0, 0, 31, 5, CAP)
    paint(image, 0, 0, 31, 0, mix(CAP, INK, .5))
    paint(image, 0, 28, 31, 29, OCHRE)
    paint(image, 0, 30, 31, 31, DARK)
    paint(image, 3, 6, 28, 31, DARK)
    paint(image, 4, 7, 27, 31, None)
    wide = max(3, round(24 * share))
    leaf = Image.new("RGBA", (24, 25))
    paint(leaf, 0, 0, 23, 24, OCHRE)
    paint(leaf, 0, 0, 23, 0, mix(OCHRE, (255, 255, 255), .3))
    paint(leaf, 0, 23, 23, 24, STEEL)
    for y in range(25):
        for x in range(24):
            out = math.hypot((x - 11.5) / 5, (y - 7) / 5)
            if out <= 1:
                leaf.putpixel((x, y), (*(STEEL if out > .72 else GLINT if 0 <= x - 9 - (9 - y) < 2 else GLASS), 255))
            ring = math.hypot(x - 11.5, y - 17.5)
            if 2.4 <= ring <= 3.7 or ring < 1:
                leaf.putpixel((x, y), (*PALE, 255))
    for x, y in ((2, 14), (3, 14), (5, 14), (2, 16), (4, 16), (5, 16)):
        paint(leaf, x, y, x, y, mix(OCHRE, INK, .6))
    if share < 1:
        leaf = leaf.resize((wide, 25), Image.NEAREST)
        paint(leaf, wide - 1, 0, wide - 1, 24, mix(OCHRE, INK, .5))
    image.alpha_composite(leaf, (4, 7))
    return image


def roof(joined):
    """A roof tile from above: plain, a seam to the next one, and a trim where the roof ends."""
    image = Image.new("RGBA", (32, 32))
    top = mix(BONE, BONE_DARK, .25)
    paint(image, 0, 0, 31, 31, top)
    seam = mix(top, BONE_DARK, .8)
    paint(image, 0, 31, 31, 31, seam)
    paint(image, 31, 0, 31, 31, seam)
    paint(image, 14, 14, 17, 17, mix(top, TEAL, .4))
    trim, line = mix(OCHRE, BONE, .25), mix(OCHRE, INK, .5)
    for side, inner, outer in ((NORTH, (0, 1, 31, 3), (0, 0, 31, 0)), (SOUTH, (0, 28, 31, 30), (0, 31, 31, 31)), (WEST, (1, 0, 3, 31), (0, 0, 0, 31)), (EAST, (28, 0, 30, 31), (31, 0, 31, 31))):
        if not joined & side:
            paint(image, *inner, trim)
    for side, outer in ((NORTH, (0, 0, 31, 0)), (SOUTH, (0, 31, 31, 31)), (WEST, (0, 0, 0, 31)), (EAST, (31, 0, 31, 31))):
        if not joined & side:
            paint(image, *outer, line)
    return image


# ------------------------------------------------------------ rising

def finished(kind):
    """The front of a piece as it stands finished on the Loom's bed."""
    if kind in ("floor", "roof"):
        image = Image.new("RGBA", (18, 11))
        colour = FLOOR if kind == "floor" else BONE
        paint(image, 0, 0, 17, 10, colour)
        for n in range(1, 5):                                                      # five panels, one on the other
            paint(image, 0, 11 - n * 2, 17, 11 - n * 2, mix(colour, INK, .1))
        paint(image, 0, 0, 17, 0, mix(colour, (255, 255, 255), .3))
        paint(image, 0, 1, 17, 1, TEAL if kind == "floor" else OCHRE)
        return image
    if kind == "air_unit":
        picture = flat_view(air_unit("open"), 0, GEAR, GEAR_FOOT)
        picture = picture.crop(picture.getbbox())
        return picture.resize((18, round(picture.height * 18 / picture.width)), Image.NEAREST)
    image = Image.new("RGBA", (16, 21))
    paint(image, 0, 0, 15, 20, BONE)
    paint(image, 0, 3, 15, 3, TEAL)
    paint(image, 0, 17, 15, 18, OCHRE)
    paint(image, 0, 19, 15, 20, DARK)
    if kind == "window":
        pane(image, 2, 5, 13, 15, False)
    elif kind == "hatch":
        paint(image, 2, 4, 13, 20, DARK)
        paint(image, 3, 5, 12, 19, OCHRE)
        pane(image, 5, 6, 10, 10, False)
        paint(image, 5, 14, 10, 14, PALE)
    else:
        for x, y in ((9, 9), (10, 9), (12, 9), (9, 11), (11, 11), (12, 11)):
            paint(image, x, y, x, y, mix(BONE, INK, .5))
    return image


def rising(kind, layer):
    """The piece on the bed with layer of its LAYERS down, the newest still warm."""
    whole = finished(kind)
    rows = round(whole.height * (layer + 1) / LAYERS)
    image = Image.new("RGBA", GEAR)
    if rows:
        part = whole.crop((0, whole.height - rows, whole.width, whole.height))
        for x in range(part.width):
            if part.getpixel((x, 0))[3]:
                part.putpixel((x, 0), (*(int(v) for v in mix(OCHRE, LAMP, .5)), 255))
        image.alpha_composite(part, ((GEAR[0] - whole.width) // 2, GEAR[1] - GEAR_FOOT + 1 - rows))
    return image


def puff():
    """Thin mist: a few soft rounds over each other."""
    image = Image.new("RGBA", GEAR)
    rounds = ((32, 22, 10, 1), (25, 18, 7, .8), (39, 19, 7, .8), (34, 30, 7, .7), (28, 28, 6, .6))
    for y in range(GEAR[1]):
        for x in range(GEAR[0]):
            thick = 0
            for cx, cy, r, share in rounds:
                out = math.hypot(x + .5 - cx, (GEAR[1] - y - .5) - cy) / r
                if out < 1:
                    thick = max(thick, share * (1 - out * out))
            if thick > .04:
                image.putpixel((x, y), (228, 222, 210, int(190 * thick)))
    return image


# ------------------------------------------------------------ the sheets

PIECES = ("floor", "wall", "window", "hatch", "roof", "air_unit")
UNFOLDING = [unfolding((i + 1) / 9) for i in range(8)]  # with LOOM_FOLD_TIME in loom.dm for all of them
MACHINES = {"folded": folded, "loom": loom, **{f"air_{state}": air_unit(state) for state in LIGHTS}}


def carried(name):
    if name == "piece_air":
        return flat_view(air_unit("open"), 0, (32, 32), 1)
    return flat_view(CARRIED[name], 0, (32, 32), 12 if name in ("piece_floor", "piece_roof") else 7)


def dmi(size, states):
    """The bytes of an icon file. states: [(name, [pictures], delays or None)]: one picture, four ways, or those for each delay in turn."""
    pictures = [picture for _, group, _ in states for picture in group]
    wide = max(1, math.ceil(math.sqrt(len(pictures) * size[1] / size[0])))
    sheet = Image.new("RGBA", (wide * size[0], math.ceil(len(pictures) / wide) * size[1]))
    for i, picture in enumerate(pictures):
        sheet.paste(picture, (i % wide * size[0], i // wide * size[1]))
    text = ["# BEGIN DMI", "version = 4.0", f"\twidth = {size[0]}", f"\theight = {size[1]}"]
    for name, group, delays in states:
        frames = len(delays) if delays else 1
        text += [f'state = "{name}"', f"\tdirs = {len(group) // frames}", f"\tframes = {frames}"]
        if delays:
            text += ["\tdelay = " + ",".join(f"{d:g}" for d in delays), "\tloop = 1"]
    info = PngImagePlugin.PngInfo()
    info.add_text("Description", "\n".join(text + ["# END DMI"]) + "\n", zip=True)
    out = io.BytesIO()
    sheet.save(out, "PNG", pnginfo=info, optimize=True)
    return out.getvalue()


def sheets():
    machines = [(name, [flat_view(build, way, GEAR, GEAR_FOOT) for way in WAYS], None) for name, build in MACHINES.items()]
    layers = [(f"rise_{kind}_{layer}", [rising(kind, layer)], None) for kind in PIECES for layer in range(LAYERS)]
    pace = [3] * len(UNFOLDING)
    machines.append(("unfolding", [flat_view(build, way, GEAR, GEAR_FOOT) for build in UNFOLDING for way in WAYS], pace))
    machines.append(("folding", [flat_view(build, way, GEAR, GEAR_FOOT) for build in reversed(UNFOLDING) for way in WAYS], pace))
    yield ICONS / "obj" / "loom.dmi", GEAR, machines + layers + [("puff", [puff()], None)]
    yield ICONS / "obj" / "loom_tilt.dmi", GEAR_TILT, [(*state, None) for name, build in MACHINES.items() for state in all_round(name, build, GEAR_TILT, GEAR_TILT_FOOT)] + moving_round("unfolding", UNFOLDING, pace, GEAR_TILT, GEAR_TILT_FOOT) + moving_round("folding", UNFOLDING[::-1], pace, GEAR_TILT, GEAR_TILT_FOOT)
    swing = [hatch(share) for share in (.95, .8, .6, .4, .22, .12)]
    pieces = [(name, [carried(name)], None) for name in (*CARRIED, "piece_air")]
    pieces += [(f"window_{run}", [window(run)], None) for run in "hv"] + [(f"frame_{run}", [window(run, True)], None) for run in "hv"]
    pieces += [("hatch", [hatch(1)], None), ("hatchopen", [hatch(0)], None), ("hatchopening", swing, [1.7] * 6), ("hatchclosing", swing[::-1], [1.7] * 6)]
    yield ICONS / "obj" / "printed_pieces.dmi", (32, 32), pieces
    ground = [("floor", [floor()], None)] + [(f"wall{n}", [wall(n)], None) for n in range(16)] + [(f"printed_{n}", [roof(n)], None) for n in range(16)]
    yield ICONS / "turf" / "printed.dmi", (32, 32), ground


# ------------------------------------------------------------ a look at it all

def room_plan():
    """{(x, y): what} of a room of three by three tiles inside, x and y from its middle."""
    plan = {(x, y): "wall" for x in range(-2, 3) for y in range(-2, 3) if 2 in (abs(x), abs(y))}
    plan.update({(x, y): "floor" for x in range(-1, 2) for y in range(-1, 2)})
    plan.update({(0, -2): "hatch", (-2, 0): "window_v", (1, 2): "window_h", (2, 1): "frame_v"})
    return plan


def room_picture(roofed=False):
    plan = room_plan()
    image = Image.new("RGBA", (32 * 11, 32 * 8), (142, 98, 70, 255))
    at = lambda x, y: ((x + 3) * 32, (3 - y) * 32)
    for (x, y), what in plan.items():
        if roofed:
            n = sum(bit for bit, dx, dy in ((NORTH, 0, 1), (SOUTH, 0, -1), (EAST, 1, 0), (WEST, -1, 0)) if (x + dx, y + dy) in plan)
            image.alpha_composite(roof(n), at(x, y))
            continue
        if what == "wall":
            n = sum(bit for bit, dx, dy in ((NORTH, 0, 1), (SOUTH, 0, -1), (EAST, 1, 0), (WEST, -1, 0)) if plan.get((x + dx, y + dy), "floor") != "floor")
            image.alpha_composite(wall(n), at(x, y))
            continue
        image.alpha_composite(floor(), at(x, y))
        if what == "hatch":
            image.alpha_composite(hatch(1), at(x, y))
        elif what != "floor":
            image.alpha_composite(window(what[-1], what.startswith("frame")), at(x, y))
    stand = lambda picture, x, y: image.alpha_composite(picture, (at(x, y)[0] - 16, at(x, y)[1] + 32 - GEAR[1]))
    if not roofed:
        stand(flat_view(air_unit("good"), 0, GEAR, GEAR_FOOT), 0, 1)
    stand(flat_view(loom, 0, GEAR, GEAR_FOOT), 5, 1)
    stand(rising("wall", 9), 5, 1)
    stand(flat_view(folded, 0, GEAR, GEAR_FOOT), 5, -2)
    image.alpha_composite(carried("piece_wall"), at(6, -1))
    image.alpha_composite(carried("piece_floor"), at(4, -1))
    stand(puff(), -3, -3)
    return image


def preview(path):
    rows = [[room_picture(), room_picture(True)]]
    rows.append([picture for name in ("loom", "folded", "air_good") for picture in (flat_view(MACHINES[name], way, GEAR, GEAR_FOOT) for way in WAYS)])
    for name in ("loom", "folded", "air_filling"):
        body = MACHINES[name](False)
        faces = body.faces()
        rows.append([body.view(faces, math.radians(a), GEAR_TILT, GEAR_TILT_FOOT) for a in (0, 45, 90, 180, 225, 300)])
    rows.append([rising(kind, layer) for kind in PIECES for layer in (4, 15)])
    rows.append([carried(name) for name in (*CARRIED, "piece_air")] + [window("h"), window("v"), window("h", True), window("v", True)] + [hatch(s) for s in (1, .8, .4, 0)] + [floor(), roof(0), roof(15), roof(6)])
    wide = max(sum(p.width + 2 for p in row) for row in rows)
    sheet = Image.new("RGBA", (wide, sum(max(p.height for p in row) + 4 for row in rows)), (142, 98, 70, 255))
    y = 0
    for row in rows:
        x = 0
        for picture in row:
            sheet.alpha_composite(picture, (x, y))
            x += picture.width + 2
        y += max(p.height for p in row) + 4
    sheet.resize((sheet.width * 2, sheet.height * 2), Image.NEAREST).save(path)


def main():
    if "--preview" in sys.argv:
        preview(sys.argv[sys.argv.index("--preview") + 1])
        return 0
    check, good = "--check" in sys.argv, True
    for path, size, states in sheets():
        data = dmi(size, states)
        if not check:
            path.write_bytes(data)
            print(path.name, len(states), "states")
        elif not same(path, data):
            print("stale:", path.name)
            good = False
    if check and good:
        print("the Loom's pictures are up to date")
    return 0 if good else 1


if __name__ == "__main__":
    sys.exit(main())
