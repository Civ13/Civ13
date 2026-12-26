#!/usr/bin/env python3
"""The sides of cars for the 2.5D view (code/modules/free_view/vehicles_raised.dm).

A frame is seen from above in icons/obj/vehicles/vehicleparts.dmi and has no picture of
its sides, so they are drawn here from measurements. Each picture is one tile of a car's
side as seen from outside, 32 pixels long with the ground in its lowest row: the body is
13 pixels high and the glass over it reaches 25.

Names that end in _paint are grey and take the car's paint; the one without goes over it.

A car with a body of its own (body_make, vehicle_body_art.dm) can have sides of its own too: a name with that make in front
takes the place of the plain one. The Lodge has them, and the parts of its roof from above: lodge_roof_, the row (f ahead,
b behind, m between), the side (l or r) and the way it heads as a direction number.

  python3 tests/sprites/create_car_sides.py icons/effects/tilt_cars.dmi          write it
  python3 tests/sprites/create_car_sides.py icons/effects/tilt_cars.dmi --check  exit 1 if it is stale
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
OCHRE, TEAL, STEEL, CANVAS, PATCH = (198, 132, 48), (52, 134, 130), (142, 145, 148), (150, 138, 104), (156, 140, 108)  # the Lodge's, as in create_special_bodies.py
SEAM, TRIM = (0, 0, 0, 80), (40, 41, 45)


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

    def dash(self):
        """The inside of the wall under a windshield, for whoever sees into the car."""
        return self.box(0, 0, 31, BODY - 1, (44, 45, 50)).box(0, BODY - 2, 31, BODY - 1, (84, 86, 92)).box(0, 0, 31, 1, (28, 28, 32))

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


class LodgeSide(Side):
    """The Lodge: steel under an ochre band, plates with a patch or two, a teal line under the roof."""

    def body(self, top=BODY):
        super().body(top)
        return self.box(0, SILL, 31, SILL + 1, STEEL).box(0, SILL + 2, 31, SILL + 3, OCHRE).box(0, SILL + 4, 31, SILL + 4, (0, 0, 0, 0))

    def patch(self):
        self.box(6, 8, 15, 11, PATCH)
        for x, y in ((6, 8), (15, 8), (6, 11), (15, 11)):
            self.box(x, y, x, y, TRIM)
        return self.box(21, SILL + 4, 21, BODY - 2, SEAM)

    def glass(self, pillars=(0, 1, 30, 31), top=TOP):
        return super().glass(pillars, top).box(0, top - 3, 31, top - 2, TEAL)

    def front(self, outer):
        """Lamps in dark rings at the corners and the winch between them."""
        lamp, winch = (3 if not outer else 22), ((15, 31) if not outer else (0, 16))
        self.box(0, SILL, 31, SILL + 1, TRIM).box(lamp, 6, lamp + 6, 11, TRIM).box(lamp + 1, 7, lamp + 5, 10, (246, 236, 196))
        self.box(winch[0], 6, winch[1], 10, STEEL)
        for x in range(winch[0], winch[1] + 1):
            if x % 3 == 0:
                self.box(x, 6, x, 10, TRIM)
        return self

    def back(self, outer):
        lamp, strap = (2 if not outer else 26), (18 if not outer else 11)
        return self.box(0, SILL, 31, SILL + 1, TRIM).box(lamp, 7, lamp + 3, 10, (176, 30, 26)).box(strap, SILL + 4, strap + 2, BODY - 1, OCHRE)


def lodge_roof():
    """The roof of the cabin from above, nose up, three rows of two tiles, as a picture pair: a hatch, a rolled mat behind it,
    teal along both sides and plates between."""
    paint, over = Image.new("RGBA", (64, 96), grey(240)), Image.new("RGBA", (64, 96))
    p, o = ImageDraw.Draw(paint), ImageDraw.Draw(over)
    p.rectangle((0, 0, 63, 1), fill=grey(255))
    p.rectangle((0, 94, 63, 95), fill=grey(206))
    p.rectangle((0, 0, 0, 95), fill=grey(255))
    p.rectangle((63, 0, 63, 95), fill=grey(214))
    for x in (4, 58):
        o.rectangle((x, 0, x + 1, 95), fill=TEAL + (255,))
    for y in (31, 63):
        o.rectangle((7, y, 56, y), fill=SEAM)
    o.ellipse((23, 14, 40, 31), fill=STEEL + (255,), outline=TRIM + (255,))
    o.ellipse((25, 16, 38, 29), fill=(0, 0, 0, 0))
    p.ellipse((25, 16, 38, 29), fill=grey(252))
    o.ellipse((30, 21, 33, 24), fill=OCHRE + (255,))
    o.rectangle((12, 76, 51, 85), fill=CANVAS + (255,))
    o.rectangle((12, 76, 51, 77), fill=(178, 166, 130, 255))
    o.rectangle((12, 84, 51, 85), fill=(108, 98, 72, 255))
    for x in (17, 45):
        o.rectangle((x, 75, x + 1, 86), fill=TRIM + (255,))
    for x, y, wide, high in ((10, 6, 9, 7), (43, 40, 12, 9)):
        o.rectangle((x, y, x + wide, y + high), fill=PATCH + (255,), outline=(122, 108, 82, 255))
    o.rectangle((11, 24, 12, 25), fill=TRIM + (255,))
    return paint, over


def lodge():
    """The pictures only the Lodge has."""
    out = {
        "lodge_body": LodgeSide().body().patch(),
        "lodge_wheel": LodgeSide().body().wheel(),
        "lodge_door": LodgeSide().body().door(),
        "lodge_front_l": LodgeSide().body().front(0),
        "lodge_front_r": LodgeSide().body().front(1),
        "lodge_back_l": LodgeSide().body().back(0),
        "lodge_back_r": LodgeSide().body().back(1),
        "lodge_glass": LodgeSide().glass(),
        "lodge_windshield": LodgeSide().glass(pillars=()),
    }
    whole = lodge_roof()
    for i, row in enumerate("fmb"):
        for j, column in enumerate("lr"):
            for way, turns in ((1, 0), (2, 180), (4, 270), (8, 90)):  # a picture turns anticlockwise
                tile = Side()
                tile.paint, tile.over = (part.crop((32 * j, 32 * i, 32 * j + 32, 32 * i + 32)).rotate(turns) for part in whole)
                out[f"lodge_roof_{row}{column}_{way}"] = tile
    return out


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
        "dash": Side().dash(),
        "solid": Side().solid(),
        "roof": Side().roof(),
        "doorway": Side().doorway(),
        "sill": Side().doorway(SILL + 2),
        "leaf": Side().leaf(),
        "leaf_in": Side().leaf(True),
        "inner": Side().inner(),
    }
    return out | lodge()


def dmi_bytes(pictures):
    names = [name + end for name in pictures for end in ("", "_paint")]
    across = 12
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


def same(path, data):
    old, new = Image.open(path), Image.open(io.BytesIO(data))
    return old.size == new.size and old.text.get("Description") == new.text.get("Description") and old.convert("RGBA").tobytes() == new.convert("RGBA").tobytes()


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    parser.add_argument("icon", type=Path)
    parser.add_argument("--check", action="store_true")
    options = parser.parse_args()
    data = dmi_bytes(sides())
    if not options.check:
        options.icon.write_bytes(data)
    elif not same(options.icon, data):
        raise SystemExit(f"stale: {options.icon}")
