#!/usr/bin/env python3
"""The sides of cars for the 2.5D view (code/modules/free_view/vehicles_raised.dm).

A frame is seen from above in icons/obj/vehicles/vehicleparts.dmi and has no picture of
its sides, so they are drawn here from measurements. Each picture is one tile of a car's
side as seen from outside, 32 pixels long with the ground in its lowest row: the body is
13 pixels high and the glass over it reaches 25.

Names that end in _paint are grey and take the car's paint; the one without goes over it.

  python3 tests/sprites/create_car_sides.py icons/effects/tilt_cars.dmi
"""
from __future__ import annotations

import argparse
import io
from pathlib import Path

from PIL import Image, ImageDraw, PngImagePlugin

SIZE = 32
SILL, BODY, TOP = 3, 13, 25  # heights over the ground: the body's lower edge, the hood, the roof
TYRE, TREAD, HUB = (24, 24, 26), (38, 38, 41), (150, 152, 156)
UNDER = (14, 14, 16)
GLASS, SHINE = (52, 66, 78), (92, 112, 126)
PILLAR = 150
LINING, ARMREST = (44, 44, 48), (60, 60, 65)


def grey(v):
    return (v, v, v, 255)


class Side:
    """One picture pair: what takes the paint and what goes over it. y counts up from the ground."""

    def __init__(self):
        self.paint = Image.new("RGBA", (SIZE, SIZE))
        self.over = Image.new("RGBA", (SIZE, SIZE))

    def box(self, x1, y1, x2, y2, colour, over=True):
        colour = colour if len(colour) == 4 else colour + (255,)
        ImageDraw.Draw(self.over if over else self.paint).rectangle((x1, SIZE - 1 - y2, x2, SIZE - 1 - y1), fill=colour)
        return self

    def body(self, top=BODY):
        self.box(0, 0, 31, SILL - 1, UNDER)
        self.box(0, SILL, 31, top - 1, grey(196), False)
        self.box(0, SILL, 31, SILL + 1, grey(150), False)      # the sill is in the car's own shade
        self.box(0, top - 2, 31, top - 1, grey(232), False)    # the edge of the hood catches the sky
        self.box(0, SILL + 4, 31, SILL + 4, grey(168), False)  # a crease
        return self

    def wheel(self):
        d = ImageDraw.Draw(self.over)
        d.ellipse((9, SIZE - 14, 22, SIZE - 1), fill=UNDER + (255,))
        d.ellipse((10, SIZE - 12, 21, SIZE - 1), fill=TYRE + (255,), outline=TREAD + (255,))
        d.ellipse((13, SIZE - 9, 18, SIZE - 4), fill=HUB + (255,))
        d.rectangle((15, SIZE - 7, 16, SIZE - 6), fill=(90, 92, 96, 255))
        return self

    def door(self):
        for x in (2, 29):
            self.box(x, SILL + 1, x, BODY - 1, (0, 0, 0, 110))
        return self.box(22, BODY - 4, 25, BODY - 4, (208, 210, 214)).box(22, BODY - 5, 25, BODY - 5, (0, 0, 0, 90))

    def glass(self, pillars=(0, 1, 30, 31), top=TOP):
        self.box(0, BODY, 31, top - 1, GLASS)
        self.box(0, top - 2, 31, top - 1, grey(214), False).box(0, top - 2, 31, top - 1, (0, 0, 0, 0))
        for n in range(3):  # the sky in it
            self.box(6 + n, BODY + 2 + 3 * n, 11 + n, BODY + 4 + 3 * n, SHINE)
        for x in pillars:
            self.box(x, BODY, x, top - 1, (0, 0, 0, 0)).box(x, BODY, x, top - 1, grey(PILLAR), False)
        return self

    def doorway(self, top=TOP):
        """What is left round an open door: the sill, a post at each end and the edge of the roof. The rest is a hole."""
        self.box(0, 0, 31, SILL - 1, UNDER).box(0, SILL, 31, SILL + 1, grey(150), False)
        if top > SILL + 2:
            for x in (0, 1, 30, 31):
                self.box(x, SILL, x, top - 1, grey(PILLAR), False)
            self.box(0, top - 2, 31, top - 1, grey(214), False)
        return self

    def leaf(self, inner=False):
        """A door by itself, its hinges at the left."""
        self.box(0, SILL + 1, 31, BODY - 1, LINING if inner else grey(196), inner).box(0, BODY, 31, TOP - 2, GLASS)
        if inner:
            self.box(4, SILL + 4, 27, SILL + 5, ARMREST)
        else:
            self.box(0, BODY - 2, 31, BODY - 1, grey(232), False).box(0, SILL + 4, 31, SILL + 4, grey(168), False)
            self.box(24, BODY - 4, 28, BODY - 4, (208, 210, 214)).box(24, BODY - 5, 28, BODY - 5, (0, 0, 0, 90))
        for x1, y1, x2, y2 in ((0, BODY, 1, TOP - 2), (30, BODY, 31, TOP - 2), (0, TOP - 3, 31, TOP - 2)):
            self.box(x1, y1, x2, y2, (0, 0, 0, 0)).box(x1, y1, x2, y2, grey(PILLAR), False)
        return self

    def inner(self):
        """The inside of a side: its lining, and the glass over it."""
        return self.box(0, 0, 31, BODY - 1, LINING).box(0, BODY - 2, 31, BODY - 1, ARMREST).box(0, BODY, 31, TOP - 1, GLASS)

    def solid(self):
        return self.box(0, BODY, 31, TOP - 1, grey(186), False).box(0, TOP - 2, 31, TOP - 1, grey(222), False)

    def roof(self):
        return self.box(0, 0, 31, 31, grey(255), False)

    def front(self, outer):
        """outer: 0 when the lamp is at the picture's left, else at its right."""
        lamp = (3, 9) if not outer else (22, 28)
        self.box(0, SILL, 31, SILL + 1, (122, 124, 128)).box(lamp[0], 7, lamp[1], 10, (244, 240, 214))
        self.box(lamp[0], 7, lamp[1], 7, (170, 168, 150))
        grille = (12, 31) if not outer else (0, 19)
        for y in (6, 8, 10):
            self.box(grille[0], y, grille[1], y, (34, 34, 38))
        return self

    def back(self, outer):
        lamp = (2, 8) if not outer else (23, 29)
        plate = (24, 31) if not outer else (0, 7)
        self.box(0, SILL, 31, SILL + 1, (122, 124, 128)).box(lamp[0], 7, lamp[1], 9, (176, 30, 26))
        self.box(lamp[0], 10, lamp[1], 10, (214, 118, 40)).box(plate[0], 6, plate[1], 8, (210, 208, 196))
        return self


def sides():
    """Name -> its Side. Body and what is over it are put together by the game, so each is drawn alone."""
    out = {
        "body": Side().body(),
        "wheel": Side().body().wheel(),
        "door": Side().body().door(),
        "front_l": Side().body().front(0),
        "front_r": Side().body().front(1),
        "back_l": Side().body().back(0),
        "back_r": Side().body().back(1),
        "glass": Side().glass(),
        "windshield": Side().glass(pillars=()),
        "solid": Side().solid(),
        "roof": Side().roof(),
        "doorway": Side().doorway(),
        "sill": Side().doorway(SILL + 2),
        "leaf": Side().leaf(),
        "leaf_in": Side().leaf(True),
        "inner": Side().inner(),
    }
    return out


def dmi_bytes(pictures):
    names = [name + end for name in pictures for end in ("", "_paint")]
    across = 5
    sheet = Image.new("RGBA", (SIZE * across, SIZE * -(-len(names) // across)))
    lines = ["# BEGIN DMI", "version = 4.0", f"\twidth = {SIZE}", f"\theight = {SIZE}"]
    for i, name in enumerate(names):
        side = pictures[name.removesuffix("_paint")]
        sheet.paste(side.paint if name.endswith("_paint") else side.over, (i % across * SIZE, i // across * SIZE))
        lines += [f'state = "{name}"', "\tdirs = 1", "\tframes = 1"]
    info = PngImagePlugin.PngInfo()
    info.add_text("Description", "\n".join(lines + ["# END DMI", ""]), zip=True)
    out = io.BytesIO()
    sheet.save(out, "PNG", pnginfo=info, optimize=True)
    return out.getvalue()


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    parser.add_argument("icon", type=Path)
    parser.parse_args().icon.write_bytes(dmi_bytes(sides()))
