#!/usr/bin/env python3
"""Kilns, furnaces and boxes of earth, drawn from every side for the 2.5D view.

They are solid models (create_solid_models.py) coloured by their own 2D pictures. A lit
one has its fire in several frames, and what rises from it is a picture of its own that
is drawn over all of the others.

  python3 tests/sprites/create_furnace_models.py icons/effects/tilt_furnaces.dmi
"""
from __future__ import annotations

import argparse
import io
import math
from functools import partial
from pathlib import Path

import numpy as np
from PIL import Image, PngImagePlugin

from create_solid_models import FOOT, OBJ, ROOT, SIZE, Solid, mix

METAL, SHOP = OBJ + "metallurgy.dmi", OBJ + "workshop_machines.dmi"
BLINK = 2.5  # tenths of a second between two pictures of a fire


def tiles(icon, state):
    """-> every frame of a state facing south, 32 x 32 with four channels."""
    sheet, frame = Image.open(ROOT / icon), 0
    for part in sheet.info["Description"].split('state = "')[1:]:
        name, _, rest = part.partition('"')
        numbers = dict(line.strip().split(" = ") for line in rest.splitlines() if " = " in line)
        dirs, frames = int(numbers["dirs"]), int(numbers["frames"])
        if name == state:
            pixels, wide = sheet.convert("RGBA"), sheet.width // 32
            cells = [frame + dirs * n for n in range(frames)]
            return [np.asarray(pixels.crop((c % wide * 32, c // wide * 32, c % wide * 32 + 32, c // wide * 32 + 32)), np.int16) for c in cells]
        frame += dirs * frames
    raise KeyError(f"{icon} has no {state}")


def gabled(cold, now):
    """A kiln of blocks with a pitched roof. The strips beside its mouth make its other sides."""
    deep = 22
    there = cold[..., 3] > 110
    s = Solid(32, deep, 32, 0, 5)
    strip = [*range(25, 31), *range(1, 7)]
    for z in range(32):
        row = 31 - z
        for x in np.flatnonzero(there[row]):
            under_sky = row == 0 or not there[row - 1, x]
            for y in range(deep):
                if y == 0:
                    colour = now[row, x, :3]
                elif under_sky:  # the roof, in courses that run up to its ridge
                    joint = y % 6 == 5 or (x + (y // 6 % 2) * 3) % 7 == 0
                    colour = mix(cold[20, 28, :3], cold[20, 0, :3], 0.75 if joint else 0.15 * ((x * 5 + y // 6) % 3))
                else:
                    along = y if x in (0, 31) else x
                    colour = cold[row + 12 if row < 12 else row, strip[along % len(strip)], :3]
                s.set(x, y, z, colour)
    return s


def round_stack(cold, now, first, last, mouth, hollow=0):
    """A round stack as wide as its picture between two columns. mouth is the rows with its opening, which the back doesn't have."""
    there = cold[..., 3] > 110
    rows = [row for row in range(32) if there[row, first:last + 1].any()]
    middle = (first + last + 1) / 2

    def edges(row):
        columns = np.flatnonzero(there[row, first:last + 1]) + first
        return columns[0], columns[-1]

    s = Solid(32, 32, 32)
    for row in rows:
        columns = edges(row)
        reach = (columns[-1] - columns[0] + 1) / 2
        z = rows[-1] - row

        def stone(x, y, z, out, row=row, columns=columns):
            back, source = y >= 16, row
            if back and mouth[0] <= row <= mouth[1]:
                source = mouth[0] - 2 - (row - mouth[0]) % 8
            elif hollow and row < rows[0] + 6:
                source = rows[0] + 6 + (row - rows[0]) % 3  # its picture shows the hole on the front there
            if source != row:
                columns = edges(source)
            shown = min(max(x, columns[0] + 2), columns[-1] - 2)
            return (cold if source != row or (back and row > rows[0] + 3) else now)[source, shown, :3]

        s.drum(middle, 16, reach, reach, z, z + 1, stone)
    if hollow:
        top = rows[-1] - rows[0] + 1
        glow = max((now[row, int(middle), :3] for row in range(rows[0] + 1, rows[0] + 5)), key=sum) if now is not cold else cold[rows[0] + 2, int(middle), :3]
        s.drum(middle, 16, hollow, hollow, top - 3, top, None).drum(middle, 16, hollow, hollow, top - 4, top - 3, glow)
    return s


def bloomery(cold, now):
    return round_stack(cold, now, 3, 28, (24, 30), 5)


def lime_kiln(cold, now):
    return round_stack(cold, now, 4, 27, (19, 29), 5)


def blast_furnace(cold, now):
    s = round_stack(cold, now, 1, 18, (18, 23))
    s.line((16, 15, 8), (21, 15, 5), cold[24, 19, :3], 2)
    wood, dark = cold[30, 24, :3], cold[29, 20, :3]
    s.box(20, 11, 0, 31, 21, 4, lambda x, y, z: dark if z == 3 else wood)
    melt = now[29, 25, :3]
    return s.box(21, 12, 3, 30, 20, 4, melt)


def planter(level, cold, now):
    """A box of boards with earth in it up to level."""
    wide, deep, high = 30, 24, 10
    rim, board, seam = cold[8, 3, :3], cold[24, 9, :3], cold[24, 1, :3]
    s = Solid(wide, deep, high, 1, 4)
    front = now[31 - np.arange(high)]  # its rows from the floor up

    def boards(x, y, z):
        if y == 0:
            return front[min(z + 1, 9), x + 1, :3]
        along = y if x in (0, wide - 1) else x
        return seam if z == 4 or along in (0, deep - 1 if x in (0, wide - 1) else wide - 1) else board

    s.box(0, 0, 0, wide, deep, high, boards)
    s.box(0, 0, high - 1, wide, deep, high, lambda x, y, z: mix(cold[7, 9, :3], rim, 0.5) if x in (0, wide - 1) or y in (0, deep - 1) else rim)
    s.c[level:, 2:deep - 2, 2:wide - 2] = 0
    for x in range(2, wide - 2):
        for y in range(2, deep - 2):
            s.set(x, y, level - 1, now[21 - (y - 2) * 11 // (deep - 4), min(max(x + 1, 5), 26), :3])
    return s


#: name: (builder, icon file, state, how many pictures of its fire there are)
THINGS = {
    **{state: (partial(planter, level), OBJ + "planter_box.dmi", state, 1) for state, level in (("box", 2), ("box_half", 5), ("box_full", 8))},
    **{
        f"{state}{lit}": (builder, icon, state, 2 if lit else 1)
        for state, builder, icon in (
            ("stone_kiln", gabled, METAL), ("sandstone_kiln", gabled, METAL), ("clay_kiln", gabled, METAL),
            ("bloomery", bloomery, METAL), ("blast_furnace", blast_furnace, METAL), ("lime_kiln", lime_kiln, SHOP),
        )
        for lit in ("", "_on")
    },
}
#: What has smoke or flames over it when lit.
SMOKES = ("bloomery", "lime_kiln")


def pictures(name):
    """-> for each side its pictures one after the other."""
    builder, icon, state, count = THINGS[name]
    cold = tiles(icon, state)[0]
    shown = tiles(icon, name)
    runs = [builder(cold, shown[n * len(shown) // count]).views(SIZE, FOOT) for n in range(count)]
    return [list(side) for side in zip(*runs)]


def smoke(name):
    """-> the pictures of what rises over it when lit."""
    _, icon, state, _ = THINGS[name]
    cold = tiles(icon, state)[0][..., 3] > 0
    first = np.flatnonzero(cold.any(axis=1))[0]
    out = []
    for lit in tiles(icon, name + "_on"):
        part = lit.copy()
        part[first + 1:] = 0
        part[cold] = 0
        view = Image.new("RGBA", SIZE)
        # Its top is seen a little from above, and the middle of the tile is FOOT up.
        view.paste(Image.fromarray(part.astype(np.uint8), "RGBA"), (SIZE[0] // 2 - 16, SIZE[1] - FOOT - 32))
        out.append(view)
    return out


def dmi_bytes(things, blink=BLINK):
    """-> an icon file. things: state name -> its pictures one after the other."""
    wide, high = SIZE
    shots = [view for views in things.values() for view in views]
    columns = math.ceil(math.sqrt(len(shots) * high / wide))
    sheet = Image.new("RGBA", (wide * columns, high * math.ceil(len(shots) / columns)))
    for at, view in enumerate(shots):
        sheet.paste(view, (at % columns * wide, at // columns * high))
    text = ["# BEGIN DMI", "version = 4.0", f"\twidth = {wide}", f"\theight = {high}"]
    for state, views in things.items():
        text += [f'state = "{state}"', "\tdirs = 1", f"\tframes = {len(views)}"]
        if len(views) > 1:
            text.append("\tdelay = " + ",".join([str(blink)] * len(views)))
    info = PngImagePlugin.PngInfo()
    info.add_text("Description", "\n".join([*text, "# END DMI", ""]), zip=True)
    out = io.BytesIO()
    sheet.save(out, "PNG", pnginfo=info, optimize=True)
    return out.getvalue()


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("icon", type=Path, help="the icon file to write")
    args = parser.parse_args()
    things = {f"{name}-{step}": views for name in THINGS for step, views in enumerate(pictures(name))}
    things.update({f"{name}_smoke": smoke(name) for name in SMOKES})
    args.icon.write_bytes(dmi_bytes(things))


if __name__ == "__main__":
    main()
