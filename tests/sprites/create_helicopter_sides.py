#!/usr/bin/env python3
"""The Huey in the air, drawn from every side for the 2.5D view.

icons/obj/vehicles/huey.dmi shows it from straight above. Here it is a solid (create_solid_models.py) with the outline and
paint of those pictures and the height a real one has beside them, about 16.5 pixels to the metre. The mast is over the
middle of its tile, so one turning main rotor goes over all of them.

  python3 tests/sprites/create_helicopter_sides.py icons/effects/tilt_helicopter.dmi
"""
import argparse
import io
import math
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, PngImagePlugin

import create_solid_models as models

SIZE, FOOT = (320, 270), 96  # of one picture, and how far up it the tile's middle on the ground is
WIDE, LONG, HIGH = 92, 214, 78  # of the whole machine without its rotors, in pixels
MID, MAST = WIDE / 2, 68  # its middle line, and how far behind the nose the mast is
SIDES = 128  # pictures all round: its tail is so far out that it would jump along with fewer
ROTOR, FRAMES = 72, 6  # how high the main rotor turns over the skids, and in how many pictures it goes half way round
TAIL, TAIL_HIGH, TAIL_REACH, TAIL_OUT = 205, 62, 20, 6  # where the tail rotor turns, its reach, and how far beside the fin

OLIVE, SHADE, SEAM = (128, 128, 76), (108, 107, 62), (92, 91, 52)
GLASS, SHINE, POST = (62, 104, 138), (112, 156, 186), (72, 72, 46)
ROOF_GLASS, DARK, INSIDE = (44, 104, 84), (34, 34, 32), (38, 37, 32)
SEAT, YELLOW, BLACK = (132, 46, 38), (214, 170, 48), (26, 26, 26)

# How far behind the nose -> half as wide, its floor and its roof.
BODY = [
    (0, 7, 15, 22), (3, 14, 12, 26), (8, 20, 10, 28), (14, 23, 9, 31), (22, 25, 9, 37), (30, 26, 9, 42), (38, 26, 9, 43),
    (96, 26, 9, 43), (104, 24, 11, 43), (114, 17, 16, 43), (124, 11, 22, 43), (134, 9, 26, 43), (180, 5, 33, 43), (200, 3, 36, 43),
]
COWL = [(40, 6, 40, 44), (46, 11, 40, 50), (54, 13, 40, 54), (92, 13, 40, 54), (108, 11, 40, 52), (124, 6, 40, 47)]


def across(profile, y):
    """-> half as wide, the floor and the roof of a body there."""
    ends = [row[0] for row in profile]
    return [float(np.interp(y, ends, [row[part] for row in profile])) for part in (1, 2, 3)]


def rounded(body, profile, power, colour):
    """A long body whose cross-section is a square with round corners."""
    for y in range(profile[0][0], profile[-1][0]):
        half, floor, roof = across(profile, y + 0.5)
        middle, tall = (floor + roof) / 2, (roof - floor) / 2
        for z in range(int(floor), int(roof) + 1):
            up = abs(z + 0.5 - middle) / tall
            if up > 1:
                continue
            reach = half * (1 - up ** power) ** (1 / power)
            for x in range(round(MID - reach), round(MID + reach)):
                body.set(x, y, z, colour)


def paint(x, y, z):
    """-> the colour of the cabin and the tail there, seen from outside."""
    side = abs(x + 0.5 - MID)
    half, floor, roof = across(BODY, y + 0.5)
    flank = side > half - 5  # the side, not the roof or the belly
    if y < 30:
        if z > floor + 10 and z >= 21 + max(0, 14 - y) * 0.2:  # the windscreen, in two panes with a post between them
            if side < 1.2 or abs(z - (21 + y * 0.72)) < 0.8 and y < 6:
                return POST
            return SHINE if (x + z) % 23 < 4 else GLASS
        if 3 < y < 15 and z < 18 and 6 < side < 18 and z > floor + 1:  # the panes at the pilots' feet
            return GLASS
    if 30 <= y < 41 and z > 39 and 6 < side < 18:
        return SEAM if y in (30, 40) or side < 7 or side > 17 else ROOF_GLASS
    if flank and 12 < z < 40:
        if 31 <= y < 45:  # the pilots' doors
            if y in (31, 44) or z == 13:
                return SEAM
            return (SHINE if (y - z) % 17 < 3 else GLASS) if 25 < z < 38 and 32 < y < 43 else OLIVE
        if 46 <= y < 82:  # the cabin, open on both sides
            if y in (46, 81) or z in (13, 39):
                return SEAM
            if 15 < z < 27 and (y - 48) % 11 < 8 and side < half - 1:
                return SEAT
            return INSIDE
        if 82 <= y < 100:  # its doors, slid back
            if y in (82, 99):
                return SEAM
            return (SHINE if (y - z) % 17 < 3 else GLASS) if 25 < z < 37 and 84 < y < 97 else OLIVE
    if 181 <= y < 185:
        return YELLOW
    if y in (116, 150) or z < floor + 2:
        return SHADE
    return OLIVE


def machine():
    """-> it without its rotors, its nose to the south."""
    body = models.Solid(WIDE, LONG, HIGH, models.TILE // 2 - WIDE // 2, models.TILE // 2 - MAST)
    rounded(body, BODY, 4.5, OLIVE)
    for z, y, x in np.argwhere(body.c[..., 3] > 0):
        body.set(x, y, z, paint(x, y, z))
    rounded(body, COWL, 4, OLIVE)
    for y in range(76, 90):  # the grilles beside the engine
        if y % 3:
            for z in range(45, 52):
                for x in (*range(int(MID) - 14, int(MID) - 11), *range(int(MID) + 11, int(MID) + 14)):
                    if body.has(x, y, z):
                        body.set(x, y, z, SEAM)
    soften(body)
    middle = int(MID)
    body.roll(MID, 47, 4.5, 118, 131, lambda x, y, z, out: BLACK if y > 128 else DARK)
    # The mast and the hub.
    body.drum(MID, MAST, 5, 5, 54, 57, SHADE).drum(MID, MAST, 2, 2, 57, ROTOR + 2, (70, 70, 66)).drum(MID, MAST, 4, 4, ROTOR - 2, ROTOR + 1, DARK)
    # The fin leans back as it goes up, and the two halves of the tailplane stand out from the tail.
    for z in range(34, 72):
        front = 186 + (z - 34) * 0.42
        body.box(middle - 1, round(front), z, middle + 1, round(min(LONG - 1, front + 17 - (z - 34) * 0.18)), z + 1, SHADE if z > 69 else OLIVE)
    body.box(middle - 25, 168, 38, middle + 25, 178, 40, lambda x, y, z: SEAM if y == 177 or x in (middle - 25, middle + 24) else OLIVE)
    body.line((middle, 196, 34), (middle, 206, 27), DARK)
    for side in (-1, 1):
        # Skids, their legs, and the gun in each doorway.
        out = middle + side * 29 - 1
        body.box(out, 20, 0, out + 2, 100, 2, DARK).line((out, 20, 0), (out, 13, 5), DARK, 2)
        for y in (40, 82):
            body.line((out, y, 1), (middle + side * 16, y, 11), DARK, 2)
        body.line((middle + side * 27, 74, 12), (middle + side * 31, 74, 22), DARK, 2)
        body.line((middle + side * 29, 76, 22), (middle + side * 43, 70, 21), BLACK, 2)
    return body


def soften(body):
    """Notes which way its surface faces, so that the light goes round it smoothly."""
    solid = np.pad((body.c[..., 3] > 0).astype(np.float32), 3)
    for axis in range(3):
        solid = sum(np.roll(solid, step, axis) for step in range(-2, 3)) / 5
    up, along, over = (-part[3:-3, 3:-3, 3:-3] for part in np.gradient(solid))
    flat = np.hypot(along, over)
    whole = np.maximum(np.hypot(flat, up), 1e-6)
    body.out[..., 0], body.out[..., 1] = over / np.maximum(flat, 1e-6), along / np.maximum(flat, 1e-6)
    body.up[..., 0] = np.clip(up / whole, 0, 1)


def tail_rotor(picture, angle):
    """Lays the blur of the tail rotor over the picture, or under it from the other side."""
    cos, sin, big = math.cos(angle), math.sin(angle), 4
    disc = Image.new("RGBA", (SIZE[0] * big, SIZE[1] * big), (30, 30, 28, 0))
    draw = ImageDraw.Draw(disc)

    def ring(reach):
        points = []
        for step in range(48):
            turn = step * math.pi / 24
            y, z = TAIL + reach * math.cos(turn) - MAST, TAIL_HIGH + reach * math.sin(turn)
            points.append(((SIZE[0] / 2 + TAIL_OUT * cos - y * sin) * big, (SIZE[1] - FOOT - (TAIL_OUT * sin + y * cos) * models.SQUASH - z) * big))
        return points

    draw.polygon(ring(TAIL_REACH), (150, 124, 50, 84))
    draw.polygon(ring(TAIL_REACH - 2), (34, 34, 32, 74))
    draw.polygon(ring(3), (30, 30, 28, 220))
    disc = disc.resize(SIZE, Image.BOX)
    return Image.alpha_composite(picture, disc) if sin < 0 else Image.alpha_composite(disc, picture)


def rotor():
    """-> the frames of the main rotor: an even blur, with the two blades faintly in it, so that it turns without flashing."""
    big, reach, out = 4, 120, []
    rows, columns = np.mgrid[0:SIZE[1] * big, 0:SIZE[0] * big] + 0.5
    along, over = (SIZE[1] - FOOT - ROTOR - rows / big) / models.SQUASH, columns / big - SIZE[0] / 2
    far, turn = np.hypot(along, over), np.degrees(np.arctan2(along, over))
    tip = far > reach - 9
    for frame in range(FRAMES):
        behind = (turn - frame * 180 / FRAMES) % 180  # how many degrees the nearer blade is past this place
        blade = np.clip(1 - behind / 40, 0, 1) ** 2
        alpha = np.where(far > reach, 0, np.where(far < 9, 90, 34 + blade * 74))
        fine = np.dstack((np.where(tip[..., None], (196, 160, 52), (30, 30, 28)) * (alpha[..., None] / 255), alpha))
        small = fine.reshape(SIZE[1], big, SIZE[0], big, 4).mean((1, 3))
        colour = small[..., :3] * 255 / np.maximum(small[..., 3:], 1e-6)
        out.append(Image.fromarray(np.dstack((np.clip(colour, 0, 255), small[..., 3])).round().astype(np.uint8), "RGBA"))
    return out


def icon():
    views = machine().views(SIZE, FOOT, SIDES)
    views = [tail_rotor(view, step * 2 * math.pi / len(views)) for step, view in enumerate(views)]
    blades = rotor()
    wide, high = SIZE
    shots, columns = views + blades, 10
    sheet = Image.new("RGBA", (wide * columns, high * math.ceil(len(shots) / columns)))
    for at, shot in enumerate(shots):
        sheet.paste(shot, (at % columns * wide, at // columns * high))
    text = ["# BEGIN DMI", "version = 4.0", f"\twidth = {wide}", f"\theight = {high}"]
    for at in range(len(views)):
        text += [f'state = "huey-{at}"', "\tdirs = 1", "\tframes = 1"]
    text += ['state = "huey_rotor"', "\tdirs = 1", f"\tframes = {len(blades)}", "\tdelay = " + ",".join(["0.6"] * len(blades)), "# END DMI", ""]
    info = PngImagePlugin.PngInfo()
    info.add_text("Description", "\n".join(text), zip=True)
    out = io.BytesIO()
    sheet.save(out, "PNG", pnginfo=info, optimize=True)
    return out.getvalue()


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("icon", type=Path, help="the icon file to write")
    parser.parse_args().icon.write_bytes(icon())


if __name__ == "__main__":
    main()
