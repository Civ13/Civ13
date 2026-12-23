#!/usr/bin/env python3
"""Car wrecks drawn from every side for the 2.5D view.

Their own pictures (icons/obj/vehicles/wip_vehicles.dmi) show a wreck from the front and from above at once: its side is the
lower part and its roof and hood the upper. Here each is made into a solid (create_solid_models.py) of those two parts, the
side as high as it is drawn and the top laid over its depth. The one that stands north to south is drawn from above only and
borrows its side from the other saloon, in its own colour.

  python3 tests/sprites/create_car_wrecks.py icons/effects
"""
import argparse
from pathlib import Path

import numpy as np

import create_solid_models as models

SHEET = "icons/obj/vehicles/wip_vehicles.dmi"
DEEP, NEAR = 28, 2  # how deep a wreck is, and how far its near side is from the edge of its tile
INSIDE = (30, 26, 26)

# name -> (the row its wheels stand on, [(column, row where the top meets the side there)], how many of its columns count)
WRECKS = {
    "car_wreck": (49, [(0, 33), (30, 33), (41, 25), (67, 25), (77, 33), (100, 33)], 101),
    "car_wreck2": (41, [(0, 29), (8, 29), (21, 19), (38, 19), (53, 28), (71, 28)], 72),
    "van_wreck": (48, [(0, 21), (58, 21), (71, 31), (95, 31)], 94),
    "van_wreck2": (53, [(0, 35), (27, 35), (39, 25), (97, 25)], 98),
    "truck_wreck": (66, [(0, 25), (86, 25), (87, 29), (105, 29), (110, 41), (138, 41)], 134),
}
FILES = {  # file -> (size of a picture, how far up it the middle of the tile's floor is, what is in it)
    "tilt_wrecks.dmi": ((192, 152), 60, ("car_wreck", "car_wreck2", "van_wreck", "van_wreck2", "car_wreck_vert")),
    "tilt_wrecks_long.dmi": ((248, 184), 76, ("truck_wreck",)),
}


class Wreck(models.Solid):
    def sides(self):
        return 32  # a big thing that nobody watches closely: more would double the size of the icon


def lying(picture, base, line, wide):
    """A wreck that lies east to west, from its picture."""
    edges = [round(float(np.interp(x, *zip(*line)))) for x in range(wide)]
    body = Wreck(wide, DEEP, base - min(edges) + 1, y=NEAR)
    for x, edge in enumerate(edges):
        high = base - edge
        top = next((row for row in range(picture.h) if picture.solid(x, row)), None)
        if top is None or top >= edge:
            continue
        # The side, on both sides of it, with wheels a few pixels thick.
        under = max((row for row in range(edge, picture.h) if picture.solid(x, row)), default=edge)
        for row in range(edge, under + 1):
            if picture.solid(x, row):
                for y in (0, 1, 2, DEEP - 3, DEEP - 2, DEEP - 1):
                    body.set(x, y, base - row, picture.at(x, row))
        body.box(x, 3, 6, x + 1, DEEP - 3, high, INSIDE)
        # The top, which the picture may show less deep than it is.
        for y in range(DEEP):
            row = edge - 1 - int(y * (edge - top) / DEEP)
            if picture.solid(x, row):
                body.set(x, y, high, picture.at(x, row))
    # Its ends: the colour of the top there, darker toward the ground.
    for x, step in ((0, 1), (wide - 1, -1)):
        for y in range(DEEP):
            for z in range(5, body.h):
                at = next((k for k in range(x, x + 9 * step, step) if body.has(k, y, z)), None)
                if at is not None and 2 < y < DEEP - 3:
                    lid = np.flatnonzero(body.c[:, y, at + 3 * step, 3])
                    paint = body.c[lid[-1], y, at + 3 * step, :3].astype(float)
                    body.set(at, y, z, INSIDE if z < 8 else models.mix(INSIDE, paint, 0.62 + 0.3 * z / body.h))
    return body


def standing(picture, side, base, line, wide):
    """The wreck that lies north to south, its front to the south: its top is picture, its sides those of a lying one."""
    front, long = 62, 88  # the row where its top ends, and how long it is
    body = Wreck(picture.w, long, base - min(row for _, row in line) + 1, y=2)
    paint = np.median(picture.px[14:30, 8:32, :3].reshape(-1, 3), axis=0)
    old = np.median(side.px[8:22, 44:64, :3].reshape(-1, 3), axis=0)
    left, right = 3, picture.w - 1
    for y in range(long):
        column = min(wide - 1, int((y + 0.5) * wide / long))
        edge = round(float(np.interp(wide - 1 - column, *zip(*line))))
        column = wide - 1 - column  # the lying one has its hood to the east
        for row in range(edge, side.h):
            if side.solid(column, row):
                shade = np.array(side.at(column, row), float)
                painted = shade[2] > shade[0] + 12
                shade = shade * paint / old if painted else shade
                for x in (left, left + 1, left + 2, right - 2, right - 1, right):
                    body.set(x, y, base - row, shade)
        high = base - edge
        body.box(left + 3, y, 6, right - 2, y + 1, high, INSIDE)
        row = front - int(y * front / long)
        for x in range(left, right + 1):
            if picture.solid(x, row):
                body.set(x, y, high, picture.at(x, row))
    for x in range(left, right + 1):
        for z in range(5, body.h):
            there = np.flatnonzero(body.c[z, :, x, 3])
            if len(there) and left + 2 < x < right - 2:
                shown = min(picture.h - 1, front + 1 + int((base - 33 - z) * (picture.h - front - 3) / (base - 33 - 5)))
                if there[0] < 8 and shown > front and picture.solid(x, shown):
                    body.set(x, there[0], z, picture.at(x, shown))
                if there[-1] > long - 9:
                    body.set(x, there[-1], z, INSIDE if z < 8 else models.mix(INSIDE, tuple(paint), 0.8))
    return body


def wreck(name):
    if name in WRECKS:
        return lying(models.Picture.of(SHEET, name), *WRECKS[name])
    return standing(models.Picture.of(SHEET, name), models.Picture.of(SHEET, "car_wreck"), *WRECKS["car_wreck"])


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("folder", type=Path, help="where to write the icon files")
    folder = parser.parse_args().folder
    for file, (size, foot, names) in FILES.items():
        (folder / file).write_bytes(models.dmi_bytes(size, {name: wreck(name).views(size, foot) for name in names}))


if __name__ == "__main__":
    main()
