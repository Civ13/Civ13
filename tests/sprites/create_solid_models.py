#!/usr/bin/env python3
"""Solid models of furniture and stage gear, drawn from every side for the 2.5D view.

A thing with a single picture always faces the camera when the view turns. Each one
here is a small solid instead, one cube to a pixel, coloured from the thing's own
picture, and is drawn from 16, 32 or 64 sides: the farther it reaches, the more, so
that no part of it moves over 3 pixels from one to the next. Number 0 is the thing
facing south, seen from the south; each step turns it counterclockwise as seen from
above. The ground is squashed to five eighths of its depth and heights keep their size.

x runs east, y away from the front (south) and z up. A model stands in a 32 pixel tile.

  python3 tests/sprites/create_solid_models.py icons/effects/tilt_models.dmi --list models.json
"""
from __future__ import annotations

import argparse
import io
import json
import math
from functools import partial
from pathlib import Path

import numpy as np
from PIL import Image, PngImagePlugin

ROOT = Path(__file__).resolve().parents[2]
SQUASH, TILE = 0.625, 32
SIDES, MOST = (16, 32, 64), 3  # how many pictures all the way round there can be, and the most pixels anything moves between two
SIZE, FOOT = (48, 96), 16  # of one picture, and how far up it the middle of the tile's floor is
FINE, SPOTS = 4, 6  # the picture is drawn FINE times as large first, with SPOTS x SPOTS points to each cube face

INK, STEEL, DARK, CASE = (20, 20, 26), (96, 100, 112), (34, 34, 42), (40, 40, 49)
WHITE, PALE, GREY = (246, 247, 249), (222, 226, 232), (190, 195, 204)


def mix(a, b, t):
    return tuple(p + (q - p) * t for p, q in zip(a, b))


class Picture:
    """One picture of an icon file, cut to what is drawn. x and y are its corner in the tile, y from the floor."""

    def __init__(self, image):
        left, top, right, bottom = image.getchannel("A").point(lambda a: 255 * (a > 0)).getbbox()
        self.px = np.asarray(image.crop((left, top, right, bottom)).convert("RGBA"))
        self.h, self.w = self.px.shape[:2]
        self.x, self.y = left, image.height - bottom

    @classmethod
    def of(cls, icon, state, way=0):
        sheet = Image.open(ROOT / icon)
        width = height = 32
        states, frame = [], 0
        for line in sheet.info["Description"].splitlines():
            key, _, value = (part.strip() for part in line.partition("="))
            if key == "width":
                width = int(value)
            elif key == "height":
                height = int(value)
            elif key == "state":
                states.append([value.strip('"'), 1, 1])
            elif key == "dirs":
                states[-1][1] = int(value)
            elif key == "frames":
                states[-1][2] = int(value)
        for name, dirs, frames in states:
            if name == state:
                frame += way if way < dirs else 0
                column, row = frame % (sheet.width // width), frame // (sheet.width // width)
                return cls(sheet.convert("RGBA").crop((column * width, row * height, (column + 1) * width, (row + 1) * height)))
            frame += dirs * frames
        raise KeyError(f"{icon} has no {state}")

    def spot(self, column, row):
        """The colour at a place in the whole tile, counted from its top left."""
        return self.at(column - self.x, row - (32 - self.y - self.h))

    def at(self, x, row):
        return tuple(int(v) for v in self.px[row, x][:3])

    def solid(self, x, row):
        return self.px[row, x][3] >= 110


class Solid:
    def __init__(self, w, d, h, x=0, y=0, z=0):
        """w, d and h are its size, x, y and z its corner in the tile."""
        self.w, self.d, self.h, self.x, self.y, self.z = w, d, h, x, y, z
        self.c = np.zeros((h, d, w, 4), np.uint8)
        self.out = np.zeros((h, d, w, 2), np.float32)  # which way an upright round body faces there, for one smooth light round it
        self.up = np.zeros((h, d, w, 1), np.float32)  # how far up a round roof faces there, from 0 to 1, for one smooth light over it

    def set(self, x, y, z, colour):
        x, y, z = math.floor(x), math.floor(y), math.floor(z)
        if 0 <= x < self.w and 0 <= y < self.d and 0 <= z < self.h:
            self.c[z, y, x] = (0, 0, 0, 0) if colour is None else (*(max(0, min(255, int(v))) for v in colour), 255)

    def has(self, x, y, z):
        return 0 <= x < self.w and 0 <= y < self.d and 0 <= z < self.h and self.c[z, y, x, 3] > 0

    def box(self, x0, y0, z0, x1, y1, z1, colour):
        if not callable(colour):
            self.c[max(0, z0):max(0, z1), max(0, y0):max(0, y1), max(0, x0):max(0, x1)] = (*(int(v) for v in colour), 255)
            return self
        for z in range(z0, z1):
            for y in range(y0, y1):
                for x in range(x0, x1):
                    self.set(x, y, z, colour(x, y, z))
        return self

    def drum(self, cx, cy, rx, ry, z0, z1, colour):
        """An upright round body. A colour rule also gets how far out the point is, from 0 to 1."""
        for z in range(z0, z1):
            for y in range(math.floor(cy - ry), math.floor(cy + ry) + 1):
                for x in range(math.floor(cx - rx), math.floor(cx + rx) + 1):
                    out = math.hypot((x + 0.5 - cx) / rx, (y + 0.5 - cy) / ry)
                    if out <= 1:
                        self.set(x, y, z, colour(x, y, z, out) if callable(colour) else colour)
                        if rx > 2 and self.has(x, y, z) and out > 0:
                            across, along = (x + 0.5 - cx) / rx / rx, (y + 0.5 - cy) / ry / ry
                            self.out[z, y, x] = across / math.hypot(across, along), along / math.hypot(across, along)
        return self

    def roll(self, cx, cz, r, y0, y1, colour):
        """A round body lying down, its ends to the front and the back."""
        for y in range(y0, y1):
            for z in range(math.floor(cz - r), math.floor(cz + r) + 1):
                for x in range(math.floor(cx - r), math.floor(cx + r) + 1):
                    out = math.hypot((x + 0.5 - cx) / r, (z + 0.5 - cz) / r)
                    if out <= 1:
                        self.set(x, y, z, colour(x, y, z, out) if callable(colour) else colour)
        return self

    def line(self, a, b, colour, thick=1):
        steps = math.ceil(math.dist(a, b) * 1.5) or 1
        for i in range(steps + 1):
            x, y, z = (math.floor(p + (q - p) * i / steps + 0.5) for p, q in zip(a, b))
            self.box(x, y, z, x + thick, y + thick, z + thick, colour)
        return self

    def slab(self, pic, x0, y0, y1, z0=0, rows=None, dark=1):
        """Stands a picture up, y1 - y0 thick."""
        first, last = rows or (0, pic.h)
        for row in range(first, last):
            for x in range(pic.w):
                if pic.solid(x, row):
                    for y in range(y0, y1):
                        self.set(x0 + x, y, z0 + last - 1 - row, mix((0, 0, 0), pic.at(x, row), dark if y > y0 else 1))
        return self

    def paint(self, pic, x0=0, z0=0, rows=None):
        """Puts a picture on whatever faces the front, without adding to the body."""
        first, last = rows or (0, pic.h)
        for row in range(first, last):
            for x in range(pic.w):
                z = z0 + last - 1 - row
                if pic.solid(x, row) and 0 <= x0 + x < self.w and 0 <= z < self.h:
                    front = np.flatnonzero(self.c[z, :, x0 + x, 3])
                    if len(front):
                        self.set(x0 + x, front[0], z, pic.at(x, row))
        return self

    # ------------------------------------------------------------ drawing
    def faces(self):
        """-> [(points, colours, way it faces, way its round body faces there, how far up its round roof does)] of every cube face that shows, the tile's middle at 0, 0."""
        full = np.pad(self.c[..., 3] > 0, 1)
        body, spot = full[1:-1, 1:-1, 1:-1], (np.arange(SPOTS) + 0.5) / SPOTS
        one, two = (grid.ravel() for grid in np.meshgrid(spot, spot))
        edge = np.zeros_like(one)
        out = []
        for way, hidden, spots in (
            ((0, -1), full[1:-1, :-2, 1:-1], (one, edge, two)), ((0, 1), full[1:-1, 2:, 1:-1], (one, edge + 1, two)),
            ((-1, 0), full[1:-1, 1:-1, :-2], (edge, one, two)), ((1, 0), full[1:-1, 1:-1, 2:], (edge + 1, one, two)),
            (None, full[2:, 1:-1, 1:-1], (one, two, edge + 1)),
        ):
            z, y, x = np.nonzero(body & ~hidden)
            points = [(at[:, None] + corner + move).ravel() for at, corner, move in zip((x, y, z), (self.x - TILE / 2, self.y - TILE / 2, self.z), spots)]
            repeat = lambda a: np.repeat(a[z, y, x], SPOTS * SPOTS, axis=0).astype(np.float32)
            out.append((points, repeat(self.c[..., :3]), way, repeat(self.out), repeat(self.up)))
        return out

    def sides(self):
        """-> how many pictures it needs, by how far it reaches from the middle of its tile."""
        _, y, x = np.nonzero(self.c[..., 3])
        reach = np.hypot(np.abs(x + self.x + 0.5 - TILE / 2) + 0.5, np.abs(y + self.y + 0.5 - TILE / 2) + 0.5).max()
        return next((n for n in SIDES if 2 * math.pi * reach / n <= MOST), SIDES[-1])

    def views(self, size, foot, sides=None):
        """-> its pictures from every side, size = (width, height), the middle of the tile's floor at width / 2 across and foot up."""
        faces, sides = self.faces(), sides or self.sides()
        return [self.view(faces, step * 2 * math.pi / sides, size, foot) for step in range(sides)]

    def view(self, faces, angle, size, foot):
        (wide, high), across_fine, up_fine = size, size[0] * FINE, size[1] * FINE
        cos, sin = math.cos(angle), math.sin(angle)
        across, up, away, colour = [], [], [], []
        for (x, y, z), shade, way, bend, rise in faces:
            square = 1 if way is None else -(way[0] * sin + way[1] * cos)  # how squarely the face looks at the camera
            if square <= 0.01:
                continue
            far = x * sin + y * cos
            across.append(x * cos - y * sin)
            up.append(far * SQUASH + z)
            away.append(far)
            around = np.clip(-(bend[:, 0] * sin + bend[:, 1] * cos), 0, 1)[:, None]
            if way is not None:
                square = np.where(bend.any(axis=1)[:, None], around, square)
            light = 1.05 if way is None else 0.74 + 0.26 * square
            colour.append(shade * np.where(rise > 0, 1.05 * rise + (0.74 + 0.26 * around) * (1 - rise), light))
        across, up, away, colour = (np.concatenate(part) for part in (across, up, away, colour))
        column, row = np.floor((across + wide / 2) * FINE).astype(int), np.floor((high - foot - up) * FINE).astype(int)
        inside = (column >= 0) & (row >= 0) & (column < across_fine) & (row < up_fine)
        if not inside.all():
            raise ValueError(f"the model does not fit {wide} x {high}: across {across.min():.0f} to {across.max():.0f}, up {up.min():.0f} to {up.max():.0f}")
        order = np.argsort(-away, kind="stable")  # the nearest is drawn last
        fine = np.zeros((up_fine, across_fine, 4), np.float32)
        fine[row[order], column[order]] = np.concatenate((np.minimum(colour[order], 255), np.full((len(order), 1), 255, np.float32)), axis=1)
        # Each pixel takes one of the colours under it, the one nearest to their average, so that edges stay sharp.
        cells = fine.reshape(high, FINE, wide, FINE, 4).swapaxes(1, 2).reshape(high, wide, FINE * FINE, 4)
        there = cells[..., 3] > 0
        count = there.sum(-1)
        mean = (cells[..., :3] * there[..., None]).sum(2) / np.maximum(count, 1)[..., None]
        off = ((cells[..., :3] - mean[:, :, None]) ** 2).sum(-1) + np.where(there, 0, 1e9)
        pick = np.take_along_axis(cells, off.argmin(-1)[..., None, None], 2)[:, :, 0, :3]
        drawn = count >= FINE * FINE * 0.4
        shown = np.pad(drawn, 1)
        rim = drawn & ~(shown[:-2, 1:-1] & shown[2:, 1:-1] & shown[1:-1, :-2] & shown[1:-1, 2:])
        pick[rim] *= 0.62  # the dark outline the game's pictures have
        out = np.zeros((high, wide, 4), np.uint8)
        out[..., :3], out[..., 3] = np.where(drawn[..., None], pick, 0), np.where(drawn, 255, 0)
        return Image.fromarray(out, "RGBA")


# ---------------------------------------------------------------- the things
OBJ = "icons/obj/"


def toilet():
    s = Solid(16, 24, 25, 8, 4)
    s.drum(8, 9, 5, 6, 0, 3, GREY).drum(8, 10, 4, 5, 3, 8, PALE)
    s.drum(8, 9, 7, 8, 8, 12, lambda x, y, z, out: GREY if z == 8 else PALE)
    s.drum(8, 9, 7, 8, 12, 13, lambda x, y, z, out: WHITE if out > 0.68 else PALE)
    return s.box(4, 16, 0, 12, 22, 12, GREY).box(2, 18, 12, 14, 24, 22, PALE).box(1, 17, 22, 15, 24, 24, WHITE).box(6, 20, 24, 10, 22, 25, GREY)


def sink():
    s = Solid(15, 12, 22, 9, 18)
    s.box(6, 6, 0, 9, 9, 12, (72, 74, 82))
    s.drum(7.5, 6, 7, 6, 12, 18, lambda x, y, z, out: GREY if z < 14 or (z == 17 and out < 0.72) else PALE)
    s.box(1, 9, 14, 14, 12, 19, PALE)
    for x in range(2, 13):
        for y in range(1, 9):
            if ((x - 7) / 5) ** 2 + ((y - 5) / 4) ** 2 < 1:
                s.set(x, y, 17, None)
                s.set(x, y, 16, GREY)
    return s.box(7, 7, 18, 8, 11, 20, STEEL).box(4, 9, 19, 5, 10, 21, STEEL).box(10, 9, 19, 11, 10, 21, STEEL)


def desktop():
    s = Solid(29, 20, 24, 2, 6)
    s.box(1, 11, 8, 20, 13, 23, CASE).paint(Picture.of(OBJ + "modern_computers.dmi", "desktop_off"), 0, 8, (0, 15))
    s.box(8, 13, 11, 13, 16, 20, DARK).box(10, 12, 2, 12, 14, 9, STEEL).box(6, 9, 0, 15, 16, 1, (150, 154, 162))
    s.box(1, 2, 0, 19, 7, 1, lambda x, y, z: (104, 108, 118) if x % 2 == 0 and y in (3, 5) else (58, 60, 68))
    s.box(20, 3, 0, 22, 6, 1, (58, 60, 68)).box(22, 6, 0, 28, 19, 17, (62, 65, 74))
    for z in (14, 11, 8):
        s.box(23, 6, z, 27, 7, z + 1, (24, 24, 30))
    s.set(24, 6, 4, (120, 200, 130))
    return s


def stool(state):
    """A bar stool with the seat of its own picture."""
    pic, wood = Picture.of(OBJ + "bed_chair.dmi", state), (74, 34, 30)
    cover = sorted((pic.at(x, row) for row in range(1, 6) for x in range(pic.w) if pic.solid(x, row)), key=sum)
    seat, edge = cover[len(cover) * 2 // 3], cover[len(cover) // 3]
    s = Solid(16, 16, 20, 8, 8).drum(8, 8, 1.6, 1.6, 2, 14, wood)
    for foot in ((2, 8, 0), (13, 8, 0), (8, 2, 0), (8, 13, 0)):
        s.line((8, 8, 4), foot, wood, 2)
    return s.drum(8, 8, 7, 7, 13, 15, mix(edge, INK, 0.4)).drum(8, 8, 8, 8, 15, 18, lambda x, y, z, out: edge if out > 0.8 else seat)


def generator():
    pic = Picture.of(OBJ + "portable_generators.dmi", "petrol")

    def body(x, y, z):
        if (x < 2 or x > 26) + (y < 2 or y > 15) + (z < 2 or z > 22) > 1:
            return (176, 180, 188)  # the frame
        if 4 < z < 11 and z % 2 and (4 < y < 13 or 5 < x < 23):
            return (58, 60, 68)  # the vents
        return (168, 48, 36) if z > 12 else (96, 99, 108)

    return Solid(29, 18, 25, 2, 6).box(0, 0, 0, 29, 18, 25, body).paint(pic, 0, 0, (0, pic.h - 1))


def beer_barrel():
    wood, low = (104, 58, 24), (70, 38, 16)

    def stave(x, y, z, out):
        if y in (0, 25):
            return (64, 60, 58) if out > 0.86 else mix((146, 82, 34), (120, 66, 28), (x >> 2) & 1)
        return (74, 72, 72) if y in (3, 4, 12, 13, 21, 22) else mix(wood, low, ((x * 3 + z) >> 2 & 1) * 0.5)

    s = Solid(24, 26, 27, 4, 3).roll(12, 15, 11, 0, 26, stave).box(11, 0, 8, 13, 1, 10, (70, 90, 150))
    for y in (4, 19):
        s.box(3, y, 0, 21, y + 3, 5, (52, 30, 16))
    return s


def linen_bin():
    pic = Picture.of(OBJ + "structures.dmi", "linenbin-full")
    s = Solid(20, 16, 17, 6, 8).box(0, 0, 0, 20, 16, 12, (196, 198, 204)).box(1, 1, 12, 19, 15, 15, WHITE).box(4, 4, 15, 15, 12, 17, WHITE)
    return s.box(0, 0, 11, 20, 16, 12, (58, 60, 66)).paint(pic, 0, 0, (5, pic.h))


def dustbin():
    s = Solid(18, 18, 21, 7, 7).drum(9, 9, 8, 8, 0, 18, lambda x, y, z, out: (78, 80, 82) if z in (4, 16) else (104, 107, 109))
    return s.drum(9, 9, 9, 9, 18, 20, (122, 125, 128)).box(7, 7, 20, 11, 11, 21, (78, 80, 82))


def water_cooler():
    def bottle(x, y, z, out):
        return (92, 160, 196) if z > 28 else (70, 132, 170) if (z - 18) % 4 == 3 else (104, 176, 210)

    s = Solid(16, 14, 30, 9, 12).box(0, 1, 0, 14, 13, 18, (150, 152, 158))
    s.paint(Picture.of(OBJ + "barrel.dmi", "dispenser_water1"), 0, 0, (12, 30)).box(14, 4, 6, 16, 8, 13, PALE)
    return s.drum(7, 7, 6, 6, 18, 30, bottle)


def desk_lamp():
    arm, shade = (74, 76, 84), (58, 60, 68)
    s = Solid(18, 12, 20, 7, 10).drum(6, 6, 5, 5, 0, 2, (52, 54, 62)).drum(6, 6, 2.2, 2.2, 2, 3, arm)
    s.line((5, 5, 3), (2, 5, 9), arm, 2).line((2, 5, 9), (8, 5, 16), arm, 2)
    for i in range(6):  # the shade opens downward and away from the arm
        s.drum(10 + i * 0.6, 6, 2 + i * 0.55, 2 + i * 0.55, 16 - i, 17 - i, shade)
    return s.drum(13, 6, 4.4, 4.4, 10, 11, (255, 226, 130))


def light_tube():
    s = Solid(24, 4, 4, 4, 28, 27).box(0, 0, 0, 24, 4, 4, lambda x, y, z: (150, 152, 160) if x < 2 or x > 21 else (255, 250, 200))
    return s.box(0, 3, 0, 24, 4, 4, (92, 92, 96))


def grand_piano():
    pic = Picture.of(OBJ + "musician.dmi", "piano")
    s = Solid(32, 27, 28, 0, 3)
    for y in range(27):
        for x in range(26):
            if pic.solid(x, 26 - y):
                s.box(x, y, 11, x + 1, y + 1, 19, (14, 14, 18)).set(x, y, 19, (44, 44, 53) if (x + y) % 9 == 0 else (26, 26, 32))
    s.box(21, 3, 19, 23, 27, 21, (190, 132, 52)).box(23, 3, 11, 31, 27, 14, (18, 18, 22))
    s.box(26, 4, 14, 31, 26, 15, lambda x, y, z: (24, 24, 28) if y % 3 == 0 and x < 29 else (236, 236, 230)).box(24, 3, 14, 26, 27, 17, (18, 18, 22))
    for x, y in ((4, 12), (24, 4), (24, 23)):
        s.box(x, y, 0, x + 2, y + 2, 11, (14, 14, 18))
    return s


def pallet():
    s = Solid(32, 24, 5, 0, 4)
    for y in (0, 10, 21):
        s.box(0, y, 0, 32, y + 3, 3, (78, 50, 38))
    for x in range(0, 32, 5):
        s.box(x, 0, 3, min(32, x + 4), 24, 5, (196, 160, 120))
    return s


def water_tank():
    plate, seam = (134,) * 3, (100,) * 3  # grey, as its picture is: the game colours a tank by its metal
    s = Solid(24, 24, 33, 4, 4)
    for x in (4, 18):
        for y in (4, 18):
            s.box(x, y, 0, x + 2, y + 2, 6, (84,) * 3)
    s.drum(12, 12, 11, 11, 5, 28, lambda x, y, z, out: seam if z in (12, 20) else plate)
    return s.drum(12, 12, 9, 9, 28, 30, (150,) * 3).drum(12, 12, 4, 4, 30, 33, seam)


def transformer():
    pic, paint = Picture.of(OBJ + "powertransformer.dmi", "powertransformer"), (126, 134, 136)
    s = Solid(32, 22, 64, 0, 4).box(0, 0, 0, 32, 22, 35, paint).box(3, 3, 35, 29, 19, 52, mix(paint, PALE, 0.15))
    for x in (5, 12, 18, 25):
        for y in (6, 14):
            s.box(x, y, 52, x + 2, y + 2, 62, STEEL).box(x - 1, y - 1, 55, x + 3, y + 3, 57, (150, 158, 160))
    return s.paint(pic, 0, 0, (pic.h - 52, pic.h))


def bar_shelf():
    top = Picture.of(OBJ + "structures.dmi", "storeshelf").h
    s = Solid(32, 18, 40, 2, 2).box(2, 15, 0, 28, 17, top, (58, 48, 44))
    for x in (0, 27):
        s.box(x, 5, 0, x + 1, 17, top, (92, 84, 80))
    for row in (3, 14, 25):
        s.box(1, 5, top - 2 - row, 27, 17, top - row, (196, 192, 190))
    return s.box(0, 5, top - 2, 28, 17, top, (214, 210, 208)).box(1, 15, 1, 27, 16, top - 2, (104, 98, 98))


def market_stall():
    pic = Picture.of(OBJ + "vending.dmi", "market_stall")
    s = Solid(32, 24, 32, 0, 4)
    for x in (1, 29):
        for y in (1, 21):
            s.box(x, y, 0, x + 2, y + 2, 26, (58, 32, 24))
    s.box(2, 2, 7, 30, 22, 16, (74, 42, 30)).slab(pic, 0, 0, 2, 0, (14, 32))
    for x in range(3, 29):
        for y in range(3, 20):
            s.set(x, y, 16 + ((x * 7 + y * 5) % 3 == 0), pic.at(x, 17 + y % 6))
    return s.box(0, 0, 26, 32, 24, 29, (206, 206, 202)).box(1, 2, 29, 31, 22, 31, PALE).paint(pic, 0, 24, (0, 8))


def slot_machine():
    """A cabinet with a narrower one on it, a row of lamps under a red cover on top and the lever at its right."""
    def cover(x, y, z):
        lamp = x % 4 < 2 and y % 4 < 2
        return (236, 40, 32) if lamp and x // 4 % 3 == 2 else (176, 48, 28) if lamp else (84, 14, 6)

    def shell(shade):
        return lambda x, y, z: mix(shade, (0, 0, 0), 0.25) if y > 12 and z % 4 == 0 and 3 < x < 14 else shade

    s = Solid(20, 14, 28, 6, 5).box(0, 0, 0, 18, 14, 9, shell((92, 91, 94))).box(0, 0, 9, 18, 14, 10, (70, 70, 74))
    s.box(1, 1, 10, 17, 13, 22, shell((116, 118, 122))).box(1, 1, 22, 17, 13, 23, (148, 156, 161)).box(1, 1, 23, 17, 13, 24, (126, 132, 137))
    s.box(2, 2, 24, 16, 12, 26, cover).box(3, 3, 26, 15, 11, 27, cover).box(4, 4, 27, 14, 10, 28, cover)
    s.box(17, 6, 10, 19, 8, 12, (64, 69, 69)).box(18, 6, 12, 19, 7, 19, (148, 156, 161)).box(17, 5, 19, 20, 8, 22, (211, 60, 56))
    return s.paint(Picture.of(OBJ + "structures.dmi", "slotmachine0"))


def first_aid():
    return Solid(21, 7, 21, 6, 25, 14).box(0, 0, 0, 21, 7, 21, (214, 216, 220)).paint(Picture.of(OBJ + "closet.dmi", "medical_wall"))


def street_light():
    iron = (40, 40, 44)
    s = Solid(40, 9, 60, -2, 4).drum(18, 4.5, 4.4, 4.4, 0, 9, (54, 54, 58)).drum(18, 4.5, 3, 3, 9, 18, iron).drum(18, 4.5, 1.6, 1.6, 18, 58, iron)
    return s.box(18, 4, 56, 22, 6, 58, iron).box(20, 2, 55, 33, 7, 58, iron).box(23, 3, 54, 32, 6, 55, (255, 214, 110))


# ---------------------------------------------------------------- chairs
# They face south, so y runs from the front of the seat to the back. A chair's name is the state of its 2D picture.
# Satellites folded for launch and the survey probes, in the colours the satellites have in orbit (create_orbit_drift_icons.py).
# create_space_payloads.py draws their flat pictures from the same models.
BONE, FOIL, FOIL_DARK, FOIL_LIGHT = (206, 205, 193), (206, 154, 50), (146, 100, 30), (240, 204, 104)
CELL, CELL_LIGHT, CELL_SEAM, LENS, LENS_LIGHT = (32, 60, 126), (62, 104, 180), (52, 90, 162), (28, 70, 108), (150, 214, 240)


def foil(x, y, z):
    return FOIL_LIGHT if (x * 3 + z * 5 + y * 2) % 11 == 0 else FOIL_DARK if (x + z * 2 + y) % 7 == 0 else FOIL


def folded(body, tall=13):
    """A satellite's body on its launch ring, its wings folded flat against its sides."""
    s = Solid(24, 14, 30, 4, 9).drum(12, 7, 6.5, 6, 0, 2, lambda x, y, z, out: DARK if z else STEEL)
    s.box(6, 2, 2, 18, 12, 2 + tall, body)
    for inner, outer in ((5, 3), (18, 20)):
        s.box(min(inner, outer), 1, 2, max(inner, outer) + 1, 13, 3 + tall, lambda x, y, z: BONE if z in (2, 2 + tall) or (y in (1, 12) and x == outer) else CELL if x != outer else CELL_SEAM if y == 6 or z == 2 + tall // 2 else CELL_LIGHT)
    return s


def dish(s, z, r, x=12, y=7):
    """A dish that looks up, its feed on three struts."""
    for i in range(4):
        s.drum(x, y, r * (0.4 + i * 0.2), r * (0.4 + i * 0.2), z + i, z + i + 1, lambda a, b, c, out: WHITE if out > 0.75 or i == 0 else GREY)
    s.drum(x, y, r * 0.72, r * 0.72, z + 3, z + 4, None)
    return s.line((x, y, z), (x, y, z + 6), STEEL).box(x - 1, y - 1, z + 6, x + 1, y + 1, z + 8, DARK)


def weather_satellite():
    s = folded(lambda x, y, z: foil(x, y, z) if 5 < z < 9 else PALE if z % 6 else GREY, 12)
    s.box(8, 3, 14, 16, 11, 15, STEEL)
    s.roll(12, 19.5, 5.4, 2, 11, lambda x, y, z, out: GREY if out > 0.78 or y > 3 else INK if out > 0.62 else LENS_LIGHT if x < 12 and z > 20 and out > 0.2 else LENS)
    return s.box(11, 6, 25, 13, 8, 26, STEEL)


def comms_satellite():
    s = folded(lambda x, y, z: PALE if y == 2 and 8 < x < 15 and 5 < z < 12 else foil(x, y, z), 14)
    return dish(s, 16, 8).box(11, 6, 24, 13, 8, 25, FOIL)


def navigation_satellite():
    s = folded(lambda x, y, z: (150, 154, 164) if y == 2 and 8 < x < 15 and z % 2 and 4 < z < 13 else GREY if z < 13 else BONE, 13)
    for x, y, top in ((7, 3, 20), (11, 3, 22), (15, 3, 20), (9, 9, 22), (13, 9, 22)):  # a bed of long aerials
        s.box(x, y, 15, x + 2, y + 2, top, lambda a, b, z: GREY if z % 3 == 0 else WHITE).box(x, y, top, x + 2, y + 2, top + 1, FOIL)
    return s


def data_satellite():
    teal = lambda x, y, z: (66, 154, 146) if x in (8, 15) or z == 8 else (76, 172, 162)
    s = folded(lambda x, y, z: teal(x, y, z) if y == 2 and 7 < x < 17 and 3 < z < 15 else STEEL if z % 13 else DARK, 15)
    return dish(s.box(10, 5, 17, 14, 9, 19, STEEL), 19, 5)


def survey_satellite():
    s = folded(lambda x, y, z: foil(x, y, z) if z > 10 else INK if y == 2 and (x in (9, 14) or z in (4, 8)) and 8 < x < 15 and 3 < z < 9 else WHITE, 12)
    for z in range(14, 20):  # its mast, and the two eyes on it
        s.box(11, 6, z, 13, 8, z + 1, STEEL if z % 2 else GREY)
    s.box(7, 4, 20, 17, 10, 25, GREY).box(7, 4, 24, 17, 10, 25, BONE)
    for x in (9.5, 14.5):
        s.roll(x, 22, 2.2, 3, 5, lambda a, b, c, out: INK if out > 0.7 else LENS_LIGHT if a < x and c > 21 else LENS)
    return s.line((17, 10, 14), (17, 10, 19), PALE).box(16, 9, 19, 18, 11, 21, FOIL)


def spy_satellite():
    s = folded(lambda x, y, z: (214, 60, 48) if y == 2 and 10 < x < 13 and 5 < z < 8 else DARK if y == 2 and 8 < x < 15 and 3 < z < 10 else foil(x, y, z), 10)
    s.drum(12, 7, 5.6, 5, 12, 25, lambda x, y, z, out: DARK if z in (12, 18, 24) else BONE)
    s.drum(12, 7, 4.2, 3.7, 23, 25, None).drum(12, 7, 4.2, 3.7, 22, 23, LENS)
    return s.box(8, 11, 24, 16, 12, 27, lambda x, y, z: DARK if x in (8, 15) else GREY)  # its lid, open


def survey_probe(advanced=False):
    """A small lander: three legs, a camera on a mast, a drill at its side and the little stage that flies home on top."""
    c = 14
    s = Solid(28, 28, 32, 2, 2)
    for way in (-90, 30, 150):
        x, y = math.cos(math.radians(way)), math.sin(math.radians(way))
        s.line((c + x * 5, c + y * 5, 9), (c + x * 11, c + y * 11, 1), STEEL, 2).line((c + x * 5, c + y * 5, 5), (c + x * 9, c + y * 9, 4), GREY)
        s.drum(c + x * 11 + 1, c + y * 11 + 1, 2.6, 2.6, 0, 1, DARK)
    s.drum(c, c, 3.4, 3.4, 2, 5, lambda x, y, z, out: (150, 74, 34))
    s.drum(c, c, 7.5, 7.5, 5, 11, lambda x, y, z, out: STEEL if z in (5, 10) else foil(x, y, z))
    if advanced:  # its larger battery, in panels round it
        for way in range(0, 360, 60):
            x, y = c + 7.4 * math.cos(math.radians(way)), c + 7.4 * math.sin(math.radians(way))
            s.drum(x, y, 2.4, 2.4, 6, 10, lambda a, b, z, out: CELL if (a + b) % 3 else CELL_LIGHT)
    s.drum(c, c, 4.6, 4.6, 11, 15, lambda x, y, z, out: GREY if z == 11 else WHITE)
    for z in range(15, 19):
        s.drum(c, c, 4.6 - (z - 14) * 0.9, 4.6 - (z - 14) * 0.9, z, z + 1, WHITE if z < 18 else (214, 104, 40))
    high = 22 if advanced else 19
    s.box(7, 12, 10, 9, 14, high, lambda x, y, z: STEEL if z % 3 else GREY)  # the mast
    wide = 3 if advanced else 2
    s.box(8 - wide - 1, 11, high, 8 + wide + 1, 15, high + 4, BONE)
    for x in ((8 - wide, 8 + wide - 1) if advanced else (7,)):
        s.box(x, 10, high + 1, x + 2 - advanced, 11, high + 3, LENS)
    s.box(20, 10, 3, 23, 13, 14, lambda x, y, z: DARK if z in (3, 13) else STEEL).box(21, 11, 0, 22, 12, 3, GREY)  # the drill
    return dish(s, 13, 3.6, 19, 18) if advanced else s.line((19, 18, 10), (19, 18, 19), INK)


def orbital_shell():
    """The orbital battery's shell on its four fins: a dark heat shield for a nose, and one band round the body."""
    c, s = 10, Solid(20, 20, 32, 6, 6)
    s.drum(c, c, 3.4, 3.4, 1, 4, lambda x, y, z, out: DARK)
    s.drum(c, c, 4.6, 4.6, 3, 18, lambda x, y, z, out: (206, 160, 58) if z in (14, 15) else STEEL if z in (3, 17) else (122, 128, 116))
    for z in range(18, 27):
        r = (4.6, 4.6, 4.6, 4.1, 4.1, 3.4, 3.4, 2.3, 1.2)[z - 18]
        s.drum(c, c, r, r, z, z + 1, lambda x, y, z, out: (126, 98, 78) if z == 18 else (84, 72, 68))
    for way in range(0, 360, 90):
        x, y = round(math.cos(math.radians(way))), round(math.sin(math.radians(way)))
        for far in range(4, 9):  # a fin, swept back
            a, b = c + x * far - (x < 0) - (x == 0), c + y * far - (y < 0) - (y == 0)
            s.box(a, b, 0, a + 1 + (x == 0), b + 1 + (y == 0), 13 - far, BONE)
    return s


CHAIRS = OBJ + "bed_chair.dmi"


def chair(state, back, seat, legs, deep=14, arms=None):
    """A chair on four legs. back, seat and legs are the rows of its picture, counted from the top of the tile, that show each."""
    pic, rear = Picture.of(CHAIRS, state), Picture.of(CHAIRS, state, 1)
    first, low = 32 - pic.y - pic.h, 32 - legs  # the row its picture begins in, and how high its legs are
    top, s = low + 3, Solid(pic.w, deep + 2, 34, pic.x, 8)
    for y in (0, deep - 2):
        s.slab(pic, 0, y, y + 2, 0, (legs - first, pic.h))
    wide = [x for x in range(pic.w) if pic.solid(x, seat[1] - 1 - first)]
    edge = pic.at((wide[0] + wide[-1]) // 2, legs - 1 - first)
    s.box(wide[0], 0, low, wide[-1] + 1, deep, top - 1, lambda x, y, z: pic.at(x, legs - 1 - first) if y == 0 else edge)
    for x in range(wide[0], wide[-1] + 1):
        for y in range(deep):
            row = seat[1] - 1 - y * (seat[1] - seat[0]) // deep - first
            s.set(x, y, top - 1, pic.at(x, row) if pic.solid(x, row) else edge)
    s.slab(pic, 0, deep - 2, deep, top, (back[0] - first, back[1] - first))
    for row in range(back[1] - back[0]):  # and the back's own picture from behind
        for x in range(pic.w):
            z = top + back[1] - back[0] - 1 - row
            if s.has(x, deep - 1, z):
                across = min(max(round((pic.w - 1 - x) * (rear.w - 1) / (pic.w - 1)), 0), rear.w - 1)
                s.set(x, deep - 1, z, rear.at(across, row) if rear.solid(across, row) else pic.at(x, back[0] - first + row))
    return arms(s, top, deep) if arms else s


def folding_chair(state):
    """Two crossed frames of tube, with a pad for the seat and one for the back."""
    pic = Picture.of(CHAIRS, state)
    pad, tube, low = pic.spot(15, 19), (168, 171, 178), (98, 101, 109)
    rim = mix(pad, INK, 0.55)
    s = Solid(18, 17, 28, 7, 7)
    for x in (0, 16):
        s.line((x, 13, 0), (x, 3, 8), low, 2)
        s.line((x, 1, 0), (x, 11, 11), tube, 2).line((x, 12, 11), (x, 14, 25), tube, 2)
    s.box(2, 12, 1, 16, 14, 3, low).box(2, 14, 24, 16, 16, 26, tube)
    s.box(1, 1, 9, 17, 13, 11, lambda x, y, z: rim if z == 9 or y in (1, 12) or x in (1, 16) else pad)
    for z in range(16, 24):
        y = 12 + (z - 11) // 7
        s.box(2, y, z, 16, y + 2, z + 1, rim if z in (16, 23) else pad)
    return s


def office_chair(state):
    pic, iron, joint = Picture.of(CHAIRS, state), (44, 44, 48), (30, 30, 34)
    pad, edge = pic.spot(15, 20), mix(pic.spot(15, 20), INK, 0.45)
    s = Solid(18, 20, 28, 7, 6)
    for k in range(5):
        way = math.pi * (0.5 + 0.4 * k)
        s.line((8, 8, 3), (8 + 7 * math.cos(way), 8 + 7 * math.sin(way), 1), iron, 2)
    s.drum(9, 9, 1.8, 1.8, 2, 9, iron).drum(9, 9, 8, 8, 9, 10, joint)
    s.drum(9, 9, 8.5, 8, 10, 13, lambda x, y, z, out: edge if out > 0.85 else pad)
    s.box(7, 14, 9, 11, 18, 11, joint).box(7, 17, 9, 11, 19, 22, joint)
    for z in range(16, 26):
        for x in range(18):
            out = math.hypot((x + 0.5 - 9) / 8, (z + 0.5 - 21) / 5)
            if out <= 1:
                s.box(x, 15, z, x + 1, 17, z + 1, edge if out > 0.8 else pad)
    return s


def armchair():
    """An upholstered chair. It is grey, as its picture is: the game colours it by what it is covered with."""
    def cloth(shade):
        return lambda x, y, z: (shade - (x * 37 ^ y * 17 ^ z * 29) % 5 * 2,) * 3

    s = Solid(20, 18, 28, 6, 7).box(1, 1, 0, 19, 17, 8, cloth(150)).box(3, 0, 6, 17, 13, 7, cloth(104)).box(3, 0, 7, 17, 13, 11, cloth(196))
    for x in (0, 16):
        s.box(x, 0, 0, x + 4, 15, 14, cloth(166)).box(x, 0, 14, x + 4, 15, 15, cloth(196))
    return s.box(3, 12, 8, 17, 17, 26, cloth(170)).box(3, 12, 26, 17, 17, 27, cloth(204)).box(3, 11, 22, 17, 12, 27, cloth(196))


def car_seat(wheel=False):
    """A car's seat, low enough for its roof. Grey, as its picture is: the game gives it the colour of its leather."""
    hide = lambda x, y, z: (184 if x in (6, 13) or z == 13 else 204,) * 3
    s = Solid(20, 24, 24, 6, 1).box(3, 9, 0, 17, 21, 2, (30, 30, 33)).box(1, 7, 2, 19, 20, 6, hide).box(1, 7, 6, 19, 18, 7, (216,) * 3)
    s.box(2, 18, 5, 18, 22, 17, hide).box(2, 18, 17, 18, 22, 18, (216,) * 3).box(6, 19, 18, 14, 22, 22, hide)
    if wheel:
        for step in range(24):
            turn = step * math.pi / 12
            s.set(10 + 4.5 * math.cos(turn), 2 + 1.2 * math.sin(turn), 11 + 3.5 * math.sin(turn), INK)
        s.line((10, 0, 8), (10, 2, 11), INK)
    return s


def throne():
    gold, deep_gold, red = (232, 158, 24), (150, 78, 10), (176, 18, 44)

    def rests(s, top, deep):
        for x in (0, s.w - 3):
            s.box(x, 1, top, x + 3, 3, top + 6, deep_gold).box(x, 0, top + 6, x + 3, deep, top + 8, gold)
        return s.box(3, 1, top, s.w - 3, deep - 2, top + 2, red)

    return chair("throne", (1, 18), (18, 24), 26, 15, rests)


def executive_chair():
    hide, fold, chrome = (42, 38, 56), (74, 74, 94), (168, 182, 190)
    s = Solid(18, 24, 32, 7, 5).drum(9, 9, 6, 6, 0, 2, (104, 116, 126)).drum(9, 9, 4, 4, 2, 3, chrome).drum(9, 9, 1.8, 1.8, 3, 7, chrome)
    s.box(2, 1, 7, 16, 16, 12, lambda x, y, z: fold if z == 11 and (y < 3 or y == 9) else hide)
    for x in (0, 15):
        s.box(x, 3, 14, x + 3, 15, 16, fold).box(x + 1, 11, 9, x + 2, 14, 14, INK)
    for z in range(10, 31):
        y = 13 + (z - 10) // 4
        s.box(1, y, z, 17, y + 4, z + 1, lambda x, y, z: fold if z > 25 or (z in (16, 20, 24) and x in (6, 11)) else hide)
    return s


def barber_chair():
    red, dark, cream, chrome = (196, 28, 4), (122, 18, 4), (196, 190, 146), (206, 208, 212)
    s = Solid(18, 28, 34, 7, 0).drum(9, 15, 7, 7, 0, 2, (120, 122, 126)).drum(9, 15, 2.2, 2.2, 2, 7, chrome)
    s.box(2, 8, 7, 16, 22, 9, cream).box(2, 8, 9, 16, 21, 12, lambda x, y, z: dark if y < 10 else red)
    s.box(6, 4, 4, 12, 9, 5, cream).box(3, 1, 3, 15, 5, 5, red)
    for x in (0, 15):
        s.box(x, 9, 16, x + 3, 19, 18, red).box(x + 1, 10, 9, x + 2, 11, 16, chrome).box(x + 1, 17, 9, x + 2, 18, 16, chrome)
    for z in range(11, 32):
        y = 19 + (z - 11) // 5
        if z < 25:
            s.box(3, y, z, 15, y + 3, z + 1, dark if z in (11, 24) else red)
        elif z > 26:
            s.box(6, y, z, 12, y + 3, z + 1, red)
        else:
            s.box(8, y + 1, z, 10, y + 2, z + 1, chrome)
    return s


SEATS = {
    **{f"metalchair{colour}": partial(folding_chair, f"metalchair{colour}") for colour in ("", "_green", "_blue", "_yellow", "_red")},
    "steelchair": partial(chair, "steelchair", (3, 17), (18, 24), 25),
    "chair": partial(chair, "chair", (3, 16), (16, 23), 24),
    "wooden_chair": partial(chair, "wooden_chair", (3, 16), (16, 23), 24),
    "wooden_chair_alt": partial(chair, "wooden_chair_alt", (4, 17), (17, 23), 25),
    "wooden_chair_wings": partial(chair, "wooden_chair_wings", (2, 16), (17, 23), 25),
    "wooden_chair_red": partial(chair, "wooden_chair_red", (4, 17), (17, 22), 25),
    "regalchair": partial(chair, "regalchair", (3, 17), (17, 24), 26),
    "officechair_white": partial(office_chair, "officechair_white"),
    "officechair_dark": partial(office_chair, "officechair_dark"),
    "chair_padding": armchair,
    "throne": throne,
    "bosschair": executive_chair,
    "barberchair": barber_chair,
}

#: name: (builder, type path, the icon_state it shows). A light tube's direction is the wall it hangs on, so it is
#: built on the north wall and its pictures start from the other side.
THINGS = {
    "toilet": (toilet, "/obj/structure/toilet", "toilet00"),
    "sink": (sink, "/obj/structure/sink", "sink"),
    "computer": (desktop, "/obj/structure/modular_computer/desktop", "desktop_off"),
    **{
        f"bar_stool_{colour}": (partial(stool, f"barstool_{colour}"), "/obj/item/weapon/barstool" + ("" if colour == "red" else f"/{colour}"), f"barstool_{colour}")
        for colour in ("red", "green", "blue", "yellow", "black", "white", "brown", "grey")
    },
    "generator": (generator, "/obj/structure/civ_generator/portable_petrol", "petrol"),
    "barrel": (beer_barrel, "/obj/structure/reagent_dispensers/largebarrel", "beer_barrel"),
    "linen_bin": (linen_bin, "/obj/structure/bedsheetbin", "linenbin-full"),
    "bin": (dustbin, "/obj/structure/closet/crate/bin", "largebin"),
    "water_cooler": (water_cooler, "/obj/structure/reagent_dispensers/fountain", "dispenser_water1"),
    "water_tank": (water_tank, "/obj/structure/fluid_tank", "tank"),
    "transformer": (transformer, "/obj/structure/props/power_transformer", "powertransformer"),
    "desk_lamp": (desk_lamp, "/obj/item/flashlight/lamp/littlelamp/desklamp", "lampdesk"),
    "first_aid": (first_aid, "/obj/structure/closet/cabinet/first_aid", "medical_wall"),
    "light_tube": (light_tube, "/obj/structure/lamp/lamp_big", "tube_on"),
    "pallet": (pallet, "/obj/structure/shelf/palette", "palette"),
    "bar_shelf": (bar_shelf, "/obj/structure/table/rack/shelf/store", "storeshelf"),
    "food_stall": (market_stall, "/obj/structure/vending/sales/market_stall", "market_stall"),
    "slot_machine": (slot_machine, "/obj/structure/props/slot_machine", "slotmachine0"),
    "grand_piano": (grand_piano, "/obj/structure/piano", "piano"),
    "street_light": (street_light, "/obj/structure/lamp/streetlight", "streetlight"),
    "sat_weather": (weather_satellite, "/obj/item/satellite", "sat_weather"),
    "sat_comms": (comms_satellite, "/obj/item/satellite/comms", "sat_comms"),
    "sat_nav": (navigation_satellite, "/obj/item/satellite/navigation", "sat_nav"),
    "sat_data": (data_satellite, "/obj/item/satellite/data_relay", "sat_data"),
    "sat_survey": (survey_satellite, "/obj/item/satellite/survey", "sat_survey"),
    "sat_spy": (spy_satellite, "/obj/item/satellite/spy", "sat_spy"),
    "probe": (survey_probe, "/obj/item/space_probe", "probe"),
    "probe_advanced": (partial(survey_probe, True), "/obj/item/space_probe/advanced", "probe_advanced"),
    "orbital_shell": (orbital_shell, "/obj/item/orbital_shell", "orbital_shell"),
    "car_seat": (car_seat, "/obj/structure/bed/chair/carseat", "carseat_middle"),
    "driver_seat": (partial(car_seat, True), "/obj/structure/bed/chair/drivers/car", "carseat_driver_left"),
    **{name: (builder, "/obj/structure/bed/chair", name) for name, builder in SEATS.items()},
}
ON_ITS_WALL = {"light_tube"}


def pictures(name):
    views = THINGS[name][0]().views(SIZE, FOOT)
    half = len(views) // 2
    return views[half:] + views[:half] if name in ON_ITS_WALL else views


def dmi_bytes(size, things):
    """-> an icon file of one-direction states, "<name>-0" and up for the pictures of each of things."""
    wide, high = size
    shots = [(f"{name}-{step}", view) for name, views in things.items() for step, view in enumerate(views)]
    columns = math.ceil(math.sqrt(len(shots) * high / wide))
    sheet = Image.new("RGBA", (wide * columns, high * math.ceil(len(shots) / columns)))
    text = ["# BEGIN DMI", "version = 4.0", f"\twidth = {wide}", f"\theight = {high}"]
    for at, (state, view) in enumerate(shots):
        sheet.paste(view, (at % columns * wide, at // columns * high))
        text += [f'state = "{state}"', "\tdirs = 1", "\tframes = 1"]
    info = PngImagePlugin.PngInfo()
    info.add_text("Description", "\n".join([*text, "# END DMI", ""]), zip=True)
    out = io.BytesIO()
    sheet.save(out, "PNG", pnginfo=info, optimize=True)
    return out.getvalue()


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("icon", type=Path, help="the icon file to write")
    parser.add_argument("--list", type=Path, help="also write which type and icon_state each model stands for")
    args = parser.parse_args()
    args.icon.write_bytes(dmi_bytes(SIZE, {name: pictures(name) for name in THINGS}))
    if args.list:
        args.list.write_text(json.dumps({name: {"type": path, "icon_state": state} for name, (_, path, state) in THINGS.items()}, indent=2) + "\n")


if __name__ == "__main__":
    main()
