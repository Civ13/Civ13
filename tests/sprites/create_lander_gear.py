#!/usr/bin/env python3
"""The Kettle lander, its hull, legs, leaves and tanks, the transfer hose and the packed rover.

Every thing is a small solid (create_solid_models.py). The flat sheets show it from straight ahead for each of its
four ways, at the flat view's own angle: the ground at its full depth and heights at three fifths. The _tilt sheets
show it from every side for the 2.5D view.

    icons/obj/lander_gear.dmi, lander_gear_tilt.dmi      the parts, the tanks, the hose and the rover kit
    icons/obj/lander_dome_tilt.dmi                       the landed craft's roof, for the 2.5D view alone
    icons/obj/lander_craft.dmi, lander_craft_tilt.dmi    the whole craft standing on its pad, and its wide legs

Bone panels, ochre and teal: the same colours as the Lodge rover (create_special_bodies.py). Drawn by this file alone.

    python3 tests/sprites/create_lander_gear.py                     write the sheets
    python3 tests/sprites/create_lander_gear.py --check             exit 1 if one is stale
    python3 tests/sprites/create_lander_gear.py --preview out.png   a Kettle on the ground, flat and tilted
"""
import io
import math
import sys
from pathlib import Path

import numpy as np
from PIL import Image, PngImagePlugin

sys.path.insert(0, str(Path(__file__).resolve().parent))
import create_solid_models as solids  # noqa: E402
from create_solid_models import Solid, mix  # noqa: E402

OUT = solids.ROOT / "icons" / "obj"
FLAT_RISE = 0.6
TILT_SQUASH = solids.SQUASH
GEAR, GEAR_FOOT = (64, 80), 16       # flat pictures of the parts
GEAR_TILT, GEAR_TILT_FOOT = (128, 112), 40
CRAFT, CRAFT_FOOT = (128, 120), 40
DOME, DOME_FOOT, DOME_REACH = (160, 144), 8, 61
S, N, E, W = 0, 180, 90, 270         # how far each way is turned from the south, in the order a DMI keeps them
WAYS = (S, N, E, W)

BONE, BONE_DARK, OCHRE, TEAL = (220, 212, 192), (178, 170, 152), (198, 132, 48), (52, 134, 130)
INK, DARK, STEEL, PALE = (30, 31, 36), (56, 58, 64), (140, 144, 150), (188, 192, 196)
GLASS, GLINT, LAMP = (58, 84, 98), (128, 164, 176), (246, 236, 196)
LEAF = 10                            # how wide each half of the hatch's doors is
CELL, CELL_LINE, FOIL, PATCH = (40, 58, 100), (84, 106, 150), (196, 156, 72), (156, 140, 108)
FLUIDS = {"oxygen": TEAL, "water": (62, 108, 176), "methalox": (190, 84, 52), "other": (126, 98, 148), None: PALE}


def up(height, flat):
    """A height in the solid: the flat view shows heights shorter."""
    return max(1, round(height * FLAT_RISE if flat else height))


# ------------------------------------------------------------ the parts

def panel(kind, low=False, ajar=0):
    """A hull panel, facing the front: bone outside, padded inside, ochre foot, teal band; a port or a hatch in it.

    Its back stands on the edge of the deck, so that two of them meet at the corner. A low one is cut down to its foot, for
    whoever is inside and would see nothing but its back. A hatch is ajar from 0, shut, to 1: both its doors are parted
    down the middle and each half swings back against the frame."""
    def build(flat):
        high = up(8 if low else 46, flat)
        body = Solid(32, 12, high + 2, y=20)
        if ajar:
            body = Solid(32, 12 + 2 * LEAF, high + 2, y=20 - LEAF)
            closed = panel(kind, low)(flat)
            body.c[:, LEAF:LEAF + 12] = closed.c
            k = up(46, flat) / 46
            z0, z1 = round(4 * k), high + 1 if low else round(41 * k)
            body.c[z0:z1, LEAF:LEAF + 12, 6:26] = 0                              # the way through
            if not low:
                body.box(6, LEAF + 3, z1 - 1, 26, LEAF + 9, z1, LAMP)            # lit from above
            for side in (1, -1):
                for outer in (True, False):
                    hinge = 6 if side > 0 else 25
                    a = math.radians(98 * ajar)
                    for step in range(LEAF * 2):
                        out = step / 2
                        x = hinge + side * out * math.cos(a)
                        y = LEAF + 1 - out * math.sin(a) if outer else LEAF + 10 + out * math.sin(a)
                        if flat and y > LEAF + 14:
                            break  # it would hang out of the flat picture of a hatch that faces away
                        for z in range(z0, z1 - 1):
                            t = z / k
                            edge = step < 2 or step > LEAF * 2 - 3 or z in (z0, z1 - 2)
                            glass = not low and 27 < t < 36 and out > LEAF * .45
                            body.set(x, y, z, DARK if edge else GLASS if glass else PALE if 16 <= t < 18 and out > 2 else OCHRE)
            return body
        k = up(46, flat) / 46

        def shade(x, y, z):
            t = z / k
            if t < 5:
                return DARK
            if t < 9:
                return OCHRE
            if 33 <= t < 36:
                return TEAL
            if x in (0, 31) or 21 < t < 22.2:
                return BONE_DARK
            if y > 8:
                return mix(BONE, PATCH, .45)
            return BONE
        body.box(0, 2, 0, 32, 12, high, shade)
        body.box(0, 3, high, 32, 11, high + 1, BONE_DARK)
        z = lambda t: round(t * k)
        if low:
            if kind == "hatch":
                body.box(5, 1, z(3), 27, 12, high + 1, lambda x, y, zz: DARK if x in (5, 26) else OCHRE)
                body.box(6, 0, 0, 26, 2, z(4) + 1, STEEL)
            return body
        for front, at in ((True, 1), (False, 11)):
            if kind == "port":
                for zz in range(z(17), z(33)):
                    for x in range(8, 24):
                        out = math.hypot((x - 15.5) / 7.5, (zz / k - 25) / 7.5)
                        if out <= 1:
                            colour = STEEL if out > .78 else (GLINT if 0 < (x - 9) - (zz / k - 19) < 3 else GLASS)
                            body.set(x, at, zz, colour)
            elif kind == "hatch":
                body.box(5, at, z(3), 27, at + 1, z(42), lambda x, y, zz: DARK if x in (5, 26) or zz in (z(3), z(42) - 1) else OCHRE)
                body.box(11, at, z(27), 21, at + 1, z(36), lambda x, y, zz: STEEL if x in (11, 20) else GLASS)
                body.box(8, at, z(16), 24, at + 1, max(z(16) + 1, z(18)), PALE)
                if front:
                    body.box(14, 0, z(38), 18, 1, max(z(38) + 1, z(40)), LAMP)
                    body.box(6, 0, 0, 26, 2, z(4) + 1, STEEL)
            elif front:
                body.box(5, at, z(12), 6, at + 1, z(31), STEEL)
                body.box(9, at, z(12), 10, at + 1, z(31), STEEL)
                body.box(17, at, z(24), 27, at + 1, z(30), lambda x, y, zz: PATCH if (x + zz) % 9 else DARK)
        return body
    return build


def tank(fluid, small=False):
    """An upright bottle with a domed top, a band in its fluid's colour, a gauge and two straps."""
    def build(flat):
        r, tall, base = (10, 24, 2) if small else (13, 40, 5)
        k = FLAT_RISE if flat else 1
        dome = r * .7
        body = Solid(32, 32, up(tall + 8, flat) + 3)
        for x, y in ((6, 6), (24, 6), (6, 24), (24, 24)):
            if not small:
                body.box(x, y, 0, x + 3, y + 3, up(base + 4, flat), DARK)
        band = FLUIDS[fluid]

        def shade(x, y, z, out):
            t = z / k - base
            if abs(t - tall * .5) < tall * .17:
                return band
            if abs(t - tall * .2) < 1.2 or abs(t - tall * .8) < 1.2:
                return DARK
            return BONE
        for z in range(up(base, flat), up(tall, flat) + 1):
            t = z / k
            shrink = 1.0
            if t > tall - dome:
                shrink = math.sqrt(max(0, 1 - ((t - tall + dome) / dome) ** 2) * .85 + .15)
            body.drum(16, 16, r * shrink, r * shrink, z, z + 1, shade)
        top = up(tall, flat)
        body.drum(16, 16, 3, 3, top, top + up(4, flat), STEEL)
        body.box(13, 15, top + up(4, flat), 19, 17, top + up(4, flat) + 1, band if fluid else OCHRE)
        front = 16 - r
        g = up(tall * .72 + base, flat)
        for x in range(13, 19):
            for z in range(g, g + max(3, round(5 * k))):
                body.set(x, front, z, INK if x in (13, 18) else (232, 232, 224))
        body.box(15, front, g + 1, 17, front + 1, g + 2, (190, 40, 30))
        return body
    return build


def dome(flat):
    """The roof of a landed Kettle, over the middle of its deck: a shell on the hull's top edge, square with round corners at its foot and round at its cap."""
    tall, rim = 34, 46
    c = 80
    body = Solid(160, 160, rim + tall + 6, x=16 - c, y=16 - c)
    y, x = np.mgrid[0:160, 0:160] + .5 - c
    rib = np.abs(np.sin(np.arctan2(y, x) * 4)) < .05
    for z in range(tall):
        t = z / tall
        r = DOME_REACH * math.sqrt(1 - t ** 2.2)
        p = 2 + 3 * (1 - t) ** 1.5
        out = (np.abs(x / r) ** p + np.abs(y / r) ** p) ** (1 / p)
        layer = body.c[rim + z]
        layer[out <= 1] = (*BONE, 255)
        layer[(out <= 1) & rib] = (*BONE_DARK, 255)
        if z < 4:
            layer[out <= 1] = (*(TEAL if z > 0 else DARK), 255)
        elif z == 4:
            layer[out <= 1] = (*BONE_DARK, 255)
        elif t > .8:
            layer[out <= 1] = (*OCHRE, 255)
        away = np.stack((np.sign(x) * np.abs(x) ** (p - 1), np.sign(y) * np.abs(y) ** (p - 1)), -1)
        body.out[rim + z] = away / np.linalg.norm(away, axis=-1, keepdims=True)
        body.up[rim + z] = max(.01, t ** .7)
    top = rim + tall
    body.drum(c, c, 7, 7, top - 1, top + 2, STEEL)
    body.drum(c, c, 4, 4, top + 2, top + 4, OCHRE)
    return body


def leg(flat):
    """A landing leg reaching out to the front right, from under the corner tank to a wide foot."""
    body = Solid(56, 56, up(34, flat) + 2, x=4, y=-28)
    at = lambda x, y, z: (x - 4, y + 28, round(z * (FLAT_RISE if flat else 1)))
    foot = (42, -10)
    for start in ((26, 14, 30), (18, 6, 30)):
        body.line(at(*start), at(*foot, 5), STEEL, 2)
    body.line(at(23, 9, 14), at(*foot, 4), BONE, 3)
    body.line(at(23, 9, 14), at(33, -1, 9), OCHRE, 4)
    x, y, _ = at(*foot, 0)
    body.drum(x + 1, y + 1, 8, 8, 0, up(3, flat), lambda x, y, z, out: DARK if out > .8 else STEEL)
    body.drum(x + 1, y + 1, 4, 4, up(3, flat), up(3, flat) + 2, OCHRE)
    return body


def core(flat):
    """The flight ring: six seat pads round the engine housing, with the systems panel on the column."""
    body = Solid(32, 32, up(30, flat) + 2)
    body.drum(16, 16, 15.5, 15.5, 0, 1, lambda x, y, z, out: OCHRE if out > .93 else DARK)
    for i in range(6):
        a = math.radians(30 + 60 * i)
        body.drum(16 + 10.5 * math.cos(a), 16 + 10.5 * math.sin(a), 3.6, 3.6, 1, up(4, flat), TEAL)
    body.drum(16, 16, 5.5, 5.5, 1, up(20, flat), lambda x, y, z, out: BONE if z > up(5, flat) else STEEL)
    body.drum(16, 16, 6, 6, up(20, flat), up(22, flat), OCHRE)
    body.drum(16, 16, 3, 3, up(22, flat), up(28, flat), STEEL)
    for x in range(12, 20):
        for z in range(up(10, flat), up(18, flat)):
            body.set(x, 10, z, INK if x in (12, 19) else (LAMP if z == up(16, flat) else TEAL))
    return body


def leaf(flat):
    """A fan of solar cells leaning back on a mast, facing away from the hull."""
    body = Solid(32, 34, up(48, flat) + 3)
    k = FLAT_RISE if flat else 1
    body.line((15, 13, 0), (15, 13, round(20 * k)), STEEL, 2)
    body.box(9, 9, 0, 23, 18, 2, DARK)
    for i in range(97):
        t = i / 96
        z, y = round((8 + 38 * t) * k), round(6 + 20 * t)
        half = 10 + 5 * math.sin(math.pi * min(1, t * 1.15) * .62)
        for x in range(math.ceil(15.5 - half), math.floor(15.5 + half) + 1):
            edge = abs(x - 15.5) > half - 1.4 or t < .02 or t > .97
            line = x in (10, 15, 16, 21) or i % 24 < 2
            body.set(x, y, z, OCHRE if edge else CELL_LINE if line else CELL)
            body.set(x, y + 1, z, BONE_DARK)
    return body


def hose(flat):
    """A coil of hose round its pump, a coupling at each end."""
    body = Solid(32, 32, up(14, flat) + 4)
    for ring, z in ((11, 0), (10, 2), (11, 4)):
        for i in range(140):
            a = math.tau * i / 140
            x, y = 16 + ring * math.cos(a), 14 + ring * .8 * math.sin(a)
            z0 = up(z, flat) if z else 0
            body.box(round(x) - 1, round(y) - 1, z0, round(x) + 2, round(y) + 1, z0 + 2, TEAL if i % 35 > 3 else BONE)
    body.box(11, 10, 0, 21, 18, up(10, flat), lambda x, y, z: OCHRE if z > up(7, flat) else DARK)
    body.box(14, 12, up(10, flat), 18, 15, up(12, flat), STEEL)
    body.box(25, 2, 0, 30, 6, up(5, flat), STEEL)
    return body


def rover_kit(flat):
    """A Lodge folded into a frame: a bone block in ochre straps, four wheels against its sides."""
    body = Solid(32, 32, up(26, flat) + 2)
    body.box(3, 5, up(4, flat), 29, 27, up(22, flat), lambda x, y, z: OCHRE if x in (8, 9, 22, 23) else BONE)
    body.box(12, 4, up(9, flat), 20, 5, up(18, flat), lambda x, y, z: GLINT if x in (13, 14) else GLASS)
    for x, y in ((2, 4), (27, 4), (2, 25), (27, 25)):
        body.box(x, y, 0, x + 3, y + 3, up(25, flat), DARK)
    for x in (6, 26):
        body.roll(x, up(9, flat), up(6, flat) if flat else 6, 2, 4, lambda x, y, z, out: STEEL if out < .4 else INK)
    return body


def kettle(flat, legs=True):
    """The whole craft folded for flight: a round-shouldered hull on four short legs, a tank at each corner. legs: down, or drawn up under it."""
    k = FLAT_RISE if flat else 1
    body = Solid(80, 80, round(70 * k) + 4, x=-24, y=-24)
    c = 40
    for sx, sy in ((1, 1), (1, -1), (-1, 1), (-1, -1)):
        x, y = c + sx * 30, c + sy * 30
        if not legs:
            x, y = c + sx * 17, c + sy * 17
            body.line((c + sx * 21, c + sy * 21, round(24 * k)), (x, y, round(12 * k)), STEEL, 2)
            body.drum(x, y, 5, 5, round(9 * k), round(12 * k), DARK)
            continue
        body.line((c + sx * 17, c + sy * 17, round(18 * k)), (x - 1, y - 1, 2), STEEL, 3)
        body.line((c + sx * 20, c + sy * 20, round(26 * k)), (x - 1, y - 1, 3), BONE, 2)
        body.drum(x, y, 6, 6, 0, max(1, round(3 * k)), DARK)
    body.drum(c, c, 9, 9, round(4 * k), round(14 * k), INK)                       # the engine bell
    for z in range(round(13 * k), round(62 * k)):
        t = z / k
        r = 25
        if t < 18:
            r = 20 + (t - 13)
        elif t > 44:
            r = 25 * math.sqrt(max(0, 1 - ((t - 44) / 23) ** 2))
        if r < 2:
            continue

        def shade(x, y, zz, out, t=t):
            a = math.degrees(math.atan2(y + .5 - c, x + .5 - c)) % 45
            if t < 17:
                return FOIL
            if t < 21:
                return OCHRE
            if 40 < t < 43:
                return TEAL
            if t > 57:
                return OCHRE if t > 59 else BONE
            if 26 < t < 36 and 17 < a < 28:
                return GLASS if 27.5 < t < 34.5 else STEEL
            return BONE_DARK if a < 1.8 and 21 < t < 40 else BONE
        body.drum(c, c, r, r, z, z + 1, shade)
    front = c - 26                                                                # the hatch and its ladder
    for z in range(round(18 * k), round(40 * k)):
        body.box(c - 6, front, z, c + 6, front + 4, z + 1, lambda x, y, zz: DARK if x in (c - 6, c + 5) else GLASS if 30 < zz / k < 36 and abs(x + .5 - c) < 3 else OCHRE)
    for z in range(0, round(18 * k)) if legs else ():
        body.set(c - 4, front + 1, z, STEEL)
        body.set(c + 3, front + 1, z, STEEL)
        if z % 4 == 1:
            body.box(c - 4, front + 1, z, c + 4, front + 2, z + 1, STEEL)
    for (sx, sy), fluid in zip(((-1, 1), (1, 1), (-1, -1), (1, -1)), ("oxygen", "water", "methalox", "methalox")):
        for z in range(round(16 * k), round(38 * k)):
            t = z / k
            r = 8 * math.sqrt(max(0, 1 - ((t - 27) / 11.5) ** 2 * .75))
            body.drum(c + sx * 20, c + sy * 20, r, r, z, z + 1, FLUIDS[fluid] if abs(t - 27) < 4 else BONE)
    body.line((c + 6, c + 4, round(60 * k)), (c + 6, c + 4, round(65 * k)), INK)
    return body


TANKS = {"tank": None, "tank_oxygen": "oxygen", "tank_water": "water", "tank_methalox": "methalox", "tank_other": "other"}
# name = (its solid, whether it looks another way when it is turned, how far up its flat picture its tile's middle is)
PARTS = {
    "panel": (panel("panel"), True, GEAR_FOOT), "port": (panel("port"), True, GEAR_FOOT), "hatch": (panel("hatch"), True, GEAR_FOOT),
    "panel_low": (panel("panel", True), True, GEAR_FOOT), "hatch_low": (panel("hatch", True), True, GEAR_FOOT),
    "hatch_open": (panel("hatch", ajar=1), True, GEAR_FOOT), "hatch_open_low": (panel("hatch", True, 1), True, GEAR_FOOT),
    "core": (core, False, GEAR_FOOT), "leaf": (leaf, True, GEAR_FOOT), "leg": (leg, True, 40),
    "hose": (hose, False, GEAR_FOOT), "rover_kit": (rover_kit, False, GEAR_FOOT),
}
PARTS.update({name: (tank(fluid), False, GEAR_FOOT) for name, fluid in TANKS.items()})
PARTS.update({name.replace("tank", "tank_small"): (tank(fluid, True), False, GEAR_FOOT) for name, fluid in TANKS.items()})
SWING = (.2, .45, .72, 1)            # how far the hatch is ajar in each picture of its swing, a tenth of a second apart
MOVES = {"hatch_opening": [panel("hatch", ajar=share) for share in SWING], "hatch_closing": [panel("hatch", ajar=share) for share in (.8, .55, .28, 0)]}
ITEMS = ("hose", "rover_kit")        # things in the hand and on the floor face the camera, as every item does


# ------------------------------------------------------------ the sheets

def flat_view(build, way, size, foot):
    solids.SQUASH = 1
    try:
        body = build(True)
        return body.view(body.faces(), math.radians(way), size, foot)
    finally:
        solids.SQUASH = TILT_SQUASH


def hose_line():
    """64 pixels of hose lying flat, stretched to the length it runs. It goes through the middle, about which it is turned."""
    image = Image.new("RGBA", GEAR)
    for x in range(64):
        for row, colour in enumerate((mix(INK, TEAL, .3), mix(TEAL, (255, 255, 255), .25), TEAL, mix(INK, TEAL, .3))):
            image.putpixel((x, GEAR[1] // 2 - 2 + row), (*(int(v) for v in colour), 255))
    return image


def dmi(size, states):
    """The bytes of an icon file. states: [(name, [pictures])], one picture or four ways, or
    [(name, [pictures], delays)]: those for each delay in turn, played once."""
    states = [(*state, None)[:3] for state in states]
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


def gear_flat():
    out = []
    for name, (build, turns, foot) in PARTS.items():
        if name != "leg" and not name.endswith("_low"):  # the leg is too wide for this sheet; low panels are for the 2.5D view alone
            out.append((name, [flat_view(build, way, GEAR, foot) for way in (WAYS if turns else (S,))]))
    for name, builds in MOVES.items():
        out.append((name, [flat_view(build, way, GEAR, GEAR_FOOT) for build in builds for way in WAYS], [1] * len(builds)))
    return out + [("hose_line", [hose_line()])]


def all_round(name, build, size, foot):
    return [(f"{name}-{i}", [view]) for i, view in enumerate(build(False).views(size, foot))]


def moving_round(name, builds, delays, size, foot):
    """A movement from every side: the pictures of each step in turn, played once."""
    steps = [[view for _, (view,) in all_round(name, build, size, foot)] for build in builds]
    assert len({len(views) for views in steps}) == 1, name
    return [(f"{name}-{i}", list(views), delays) for i, views in enumerate(zip(*steps))]


def sheets():
    yield "lander_gear.dmi", GEAR, gear_flat()
    yield "lander_gear_tilt.dmi", GEAR_TILT, [state for name, (build, *_) in PARTS.items() if name not in ITEMS for state in all_round(name, build, GEAR_TILT, GEAR_TILT_FOOT)] + [
        state for name, builds in MOVES.items() for state in moving_round(name, builds, [1] * len(builds), GEAR_TILT, GEAR_TILT_FOOT)]
    yield "lander_craft.dmi", CRAFT, [("kettle", [flat_view(kettle, S, CRAFT, CRAFT_FOOT)]), ("leg", [flat_view(leg, way, CRAFT, CRAFT_FOOT) for way in WAYS])]
    yield "lander_craft_tilt.dmi", CRAFT, all_round("kettle", kettle, CRAFT, CRAFT_FOOT)
    yield "lander_dome_tilt.dmi", DOME, all_round("dome", dome, DOME, DOME_FOOT) + [("dome_off-0", [Image.new("RGBA", DOME)])]  # off: for whoever is under it


def same(path, data):
    if not path.is_file():
        return False
    old, new = Image.open(path), Image.open(io.BytesIO(data))
    return old.text.get("Description") == new.text.get("Description") and np.array_equal(np.array(old.convert("RGBA")), np.array(new.convert("RGBA")))


# ------------------------------------------------------------ a look at it all

def layout():
    """[(part, dx, dy, how far it is turned)] of a landed Kettle, as lander_kettle.dm lays it out."""
    out = [("core", 0, 0, 0), ("leaf", -3, 0, W), ("leaf", 3, 0, E)]
    for i in (-1, 0, 1):
        out += [("panel" if i else "port", i, 2, N), ("panel" if i else "hatch", i, -2, S), ("panel" if i else "port", 2, i, E), ("panel" if i else "port", -2, i, W)]
    for dx, dy, way, name in ((-2, 2, N, "tank_oxygen"), (2, 2, E, "tank_water"), (-2, -2, W, "tank_methalox"), (2, -2, S, "tank_methalox")):
        out += [("leg", dx, dy, way), (name, dx, dy, 0)]
    return out


def preview(path):
    wide, high = 420, 330
    flat = Image.new("RGBA", (wide, high), (142, 98, 70, 255))
    flat.paste((92, 94, 100, 255), (wide // 2 - 48, high // 2 - 48, wide // 2 + 48, high // 2 + 48))
    for name, dx, dy, way in sorted(layout(), key=lambda p: (-p[2], p[0] != "leg")):
        build, turns, foot = PARTS[name]
        view = flat_view(build, way if turns else 0, (128, 128), 48)
        flat.alpha_composite(view, (wide // 2 + dx * 32 - 64, high // 2 - dy * 32 - 80))
    shown = [flat]
    for bearing in (0, 30, 90, 225):
        a = math.radians(bearing)
        tilted = Image.new("RGBA", (wide, high), (142, 98, 70, 255))
        rows = []
        for name, dx, dy, way in layout():
            across, far = dx * math.cos(a) - dy * math.sin(a), dx * math.sin(a) + dy * math.cos(a)
            rows.append((-far - (.3 if name == "tank" else 0), name, across, far, way))
        for _, name, across, far, way in sorted(rows):
            build = PARTS[name][0](False)
            view = build.view(build.faces(), math.radians(way) + a, GEAR_TILT, GEAR_TILT_FOOT)
            tilted.alpha_composite(view, (round(wide / 2 + across * 32 - 64), round(high / 2 + 20 - far * 32 * TILT_SQUASH - 72)))
        shown.append(tilted)
    craft = Image.new("RGBA", (wide, high), (92, 94, 100, 255))
    craft.alpha_composite(flat_view(kettle, S, CRAFT, CRAFT_FOOT), (10, 20))
    body = kettle(False)
    faces = body.faces()
    for i, way in enumerate((0, 40, 180)):
        craft.alpha_composite(body.view(faces, math.radians(way), CRAFT, CRAFT_FOOT), (10 + 135 * i, 140) if i else (145, 20))
    for i, name in enumerate(("hose", "rover_kit", "tank_small", "tank_small_oxygen", "tank_small_water", "tank_other")):
        craft.alpha_composite(flat_view(PARTS[name][0], S, GEAR, GEAR_FOOT), (10 + 64 * i, 245))
    shown.append(craft)
    sheet = Image.new("RGBA", (wide * 3, high * 2))
    for i, image in enumerate(shown):
        sheet.paste(image, (i % 3 * wide, i // 3 * high))
    sheet.save(path)


def main():
    if "--preview" in sys.argv:
        preview(sys.argv[sys.argv.index("--preview") + 1])
        return 0
    check, good = "--check" in sys.argv, True
    for name, size, states in sheets():
        data = dmi(size, states)
        if not check:
            (OUT / name).write_bytes(data)
            print(name, len(states), "states")
        elif not same(OUT / name, data):
            print("stale:", name)
            good = False
    if check and good:
        print("lander gear is up to date")
    return 0 if good else 1


if __name__ == "__main__":
    sys.exit(main())
