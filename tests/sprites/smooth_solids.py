"""Round and thin things drawn from every side for the 2.5D view: spars, ropes, wheels and cloth.

create_solid_models.py builds from cubes of one pixel, which is right for furniture but leaves steps on a thin rim, a
slanted rope or a sail in the wind. A Shape here is made of smooth surfaces instead. It is seen the same way, with the
same light and outline: number 0 is the thing facing south, seen from the south, each next picture is turned
counterclockwise as seen from above, the ground is squashed to SQUASH and heights keep their size.

x runs east, y north and z up, in pixels from the middle of the tile's floor.
"""
from __future__ import annotations

import math

import numpy as np

from PIL import Image

from create_solid_models import FINE, MOST, SIDES, SQUASH

CLOSE = 0.16  # pixels between two points of a surface, so that no gap shows in a picture drawn FINE times as large


def steps(length):
    return max(2, math.ceil(length / CLOSE))


class Shape:
    def __init__(self):
        self.points, self.normals, self.colours = [], [], []

    def add(self, points, normals, colours):
        points = np.asarray(points, np.float32)
        for kept, new in ((self.normals, normals), (self.colours, colours)):
            new = np.asarray(new, np.float32)
            kept.append((new if new.size == points.size else np.broadcast_to(new, points.shape)).reshape(-1, 3))
        self.points.append(points.reshape(-1, 3))
        return self

    def merge(self, other):
        self.points += other.points
        self.normals += other.normals
        self.colours += other.colours
        return self

    # ------------------------------------------------------------ surfaces
    def rod(self, a, b, thick, colour, thin=None, capped=True):
        """A round rod from a to b, thick (its radius) at a and thin at b. A colour rule gets how far along it is, from 0 to 1, and how many pixels."""
        a, b = np.asarray(a, float), np.asarray(b, float)
        thin = thick if thin is None else thin
        long = float(np.linalg.norm(b - a))
        way = (b - a) / long
        side = np.cross(way, (0, 0, 1) if abs(way[2]) < 0.9 else (0, 1, 0))
        side /= np.linalg.norm(side)
        other = np.cross(way, side)
        along, round_it = np.meshgrid(np.linspace(0, 1, steps(long)), np.linspace(0, 2 * math.pi, max(8, steps(2 * math.pi * thick)), endpoint=False), indexing="ij")
        out = np.cos(round_it)[..., None] * side + np.sin(round_it)[..., None] * other
        radius = (thick + (thin - thick) * along)[..., None]
        self.add(a + along[..., None] * (b - a) + out * radius, out, self.shade(colour, along, along * long))
        if capped:
            for end, r, faces, t in ((a, thick, -way, 0.0), (b, thin, way, 1.0)):
                out, turn = np.meshgrid(np.linspace(0, 1, max(2, steps(r))), np.linspace(0, 2 * math.pi, max(8, steps(2 * math.pi * r))), indexing="ij")
                spots = end + (np.cos(turn) * out)[..., None] * side * r + (np.sin(turn) * out)[..., None] * other * r
                self.add(spots, faces, self.shade(colour, np.full(out.shape, t), np.full(out.shape, t * long)))
        return self

    @staticmethod
    def shade(colour, along, pixels):
        if not callable(colour):
            return colour
        return np.array([colour(t, p) for t, p in zip(np.asarray(along).ravel(), np.asarray(pixels).ravel())], np.float32)

    def ring(self, middle, radius, deep, wide, colour, faces=(0, 1, 0)):
        """An upright ring round the way it faces, with a square section: deep along that way and wide outward. A colour rule gets the angle, how far out (-1 to 1) and whether it is on the face."""
        middle, faces = np.asarray(middle, float), np.asarray(faces, float)
        side = np.cross(faces, (0, 0, 1))
        up = np.array((0, 0, 1.0))
        around = np.linspace(0, 2 * math.pi, steps(2 * math.pi * (radius + wide)), endpoint=False)
        spoke = np.cos(around)[:, None] * side + np.sin(around)[:, None] * up
        across = np.linspace(-1, 1, steps(wide))
        for front in (-1, 1):  # its two faces
            spots = middle + faces * front * deep / 2 + spoke[:, None] * (radius + across * wide / 2)[None, :, None]
            shades = np.array([[colour(t, w, True) if callable(colour) else colour for w in across] for t in around])
            self.add(spots, faces * front, shades)
        through = np.linspace(-0.5, 0.5, steps(deep))
        for edge in (-1, 1):  # its inside and its outside
            spots = middle + spoke[:, None] * (radius + edge * wide / 2) + faces * (through * deep)[None, :, None]
            shades = np.array([colour(t, edge, False) if callable(colour) else colour for t in around])[:, None]
            self.add(spots, np.broadcast_to((spoke * edge)[:, None], spots.shape), np.broadcast_to(shades, spots.shape))
        return self

    def box(self, low, high, colour, top=None):
        """A box from its low corner to its high one, its sides drawn in to top (the share of its width and depth left up there). A colour rule gets x, y and z."""
        low, high = np.asarray(low, float), np.asarray(high, float)
        mid, top = (low + high) / 2, 1 if top is None else top
        size = high - low

        def put(x, y, z, normal):
            inward = 1 + (top - 1) * (z - low[2]) / size[2]
            spots = np.stack([mid[0] + (x - mid[0]) * inward, mid[1] + (y - mid[1]) * inward, z], -1)
            shades = np.array([colour(*spot) for spot in spots.reshape(-1, 3)]) if callable(colour) else colour
            self.add(spots, normal, shades)

        xs, ys, zs = (np.linspace(low[i], high[i], steps(size[i])) for i in range(3))
        for y, normal in ((low[1], (0, -1, 0)), (high[1], (0, 1, 0))):
            x, z = np.meshgrid(xs, zs)
            put(x, np.full(x.shape, y), z, normal)
        for x, normal in ((low[0], (-1, 0, 0)), (high[0], (1, 0, 0))):
            y, z = np.meshgrid(ys, zs)
            put(np.full(y.shape, x), y, z, normal)
        x, y = np.meshgrid(xs, ys)
        put(x, y, np.full(x.shape, high[2]), (0, 0, 1))
        return self

    def cloth(self, place, colour, wide, tall):
        """A sheet of cloth. place(u, v) says where each spot of it hangs, u across it and v down it from 0 to 1. Both sides show, so its normals face whoever looks."""
        u, v = np.meshgrid(np.linspace(0, 1, steps(wide * 1.3)), np.linspace(0, 1, steps(tall * 1.3)))
        spots = np.stack(place(u, v), -1)
        across, down = np.gradient(spots, axis=1), np.gradient(spots, axis=0)
        normal = np.cross(across, down)
        normal /= np.maximum(np.linalg.norm(normal, axis=-1, keepdims=True), 1e-9)
        shades = colour(u, v)
        self.points.append(spots.reshape(-1, 3).astype(np.float32))
        self.normals.append(np.stack([normal[..., 0], normal[..., 1], normal[..., 2] + 10], -1).reshape(-1, 3).astype(np.float32))  # + 10 marks it as cloth
        self.colours.append(shades.reshape(-1, 3).astype(np.float32))
        return self

    # ------------------------------------------------------------ drawing
    def sides(self):
        """-> how many pictures it needs, by how far it reaches from the middle of its tile."""
        reach = max(float(np.hypot(p[:, 0], p[:, 1]).max()) for p in self.points)
        return next((n for n in SIDES if 2 * math.pi * reach / n <= MOST), SIDES[-1])

    def views(self, size, foot, sides=None):
        """-> its pictures from every side, size = (width, height), the middle of the tile's floor at width / 2 across and foot up."""
        sides = sides or self.sides()
        return [self.view(step * 2 * math.pi / sides, size, foot) for step in range(sides)]

    def view(self, angle, size, foot, squash=SQUASH):
        (wide, high), cos, sin = size, math.cos(angle), math.sin(angle)
        spots, normals, colours = (np.concatenate(part) for part in (self.points, self.normals, self.colours))
        cloth = normals[:, 2] > 5
        up = np.where(cloth, normals[:, 2] - 10, normals[:, 2])
        far = spots[:, 0] * sin + spots[:, 1] * cos
        toward = -(normals[:, 0] * sin + normals[:, 1] * cos)  # how squarely it looks at the camera
        flip = cloth & (toward + up * squash < 0)
        toward, up = np.where(flip, -toward, toward), np.where(flip, -up, up)
        flat = np.maximum(np.hypot(normals[:, 0], normals[:, 1]), 1e-6)
        light = 1.05 * np.clip(up, 0, 1) + (0.74 + 0.26 * np.clip(toward / flat, 0, 1)) * (1 - np.clip(up, 0, 1)) - 0.18 * np.clip(-up, 0, 1)
        light = np.where(cloth, 0.80 + 0.17 * np.clip(toward, 0, 1) + 0.20 * up - 0.06 * flip, light)
        column = np.floor((spots[:, 0] * cos - spots[:, 1] * sin + wide / 2) * FINE).astype(int)
        row = np.floor((high - foot - far * squash - spots[:, 2]) * FINE).astype(int)
        if column.min() < 0 or row.min() < 0 or column.max() >= wide * FINE or row.max() >= high * FINE:
            raise ValueError(f"the shape does not fit {wide} x {high}: across {column.min() / FINE:.0f} to {column.max() / FINE:.0f}, down {row.min() / FINE:.0f} to {row.max() / FINE:.0f}")
        order = np.argsort(-far, kind="stable")  # the nearest is drawn last
        fine = np.zeros((high * FINE, wide * FINE, 4), np.float32)
        fine[row[order], column[order]] = np.concatenate((np.clip(colours * light[:, None], 0, 255)[order], np.full((len(order), 1), 255, np.float32)), axis=1)
        return shrink(fine, wide, high)


def shrink(fine, wide, high, share=0.4, rim_dark=0.62):
    """-> the picture of what was drawn FINE times as large: each pixel takes the colour under it nearest to their average, and the edge gets the dark outline the game's pictures have."""
    cells = fine.reshape(high, FINE, wide, FINE, 4).swapaxes(1, 2).reshape(high, wide, FINE * FINE, 4)
    there = cells[..., 3] > 0
    count = there.sum(-1)
    mean = (cells[..., :3] * there[..., None]).sum(2) / np.maximum(count, 1)[..., None]
    off = ((cells[..., :3] - mean[:, :, None]) ** 2).sum(-1) + np.where(there, 0, 1e9)
    pick = np.take_along_axis(cells, off.argmin(-1)[..., None, None], 2)[:, :, 0, :3].copy()
    drawn = count >= FINE * FINE * share
    shown = np.pad(drawn, 1)
    open_sides = 4 - (shown[:-2, 1:-1].astype(int) + shown[2:, 1:-1] + shown[1:-1, :-2] + shown[1:-1, 2:])
    # A rope or spoke one or two pixels thick is all edge: it is darkened on its lower right side only, or it would be a black line.
    up, down, left, right = shown[:-2, 1:-1], shown[2:, 1:-1], shown[1:-1, :-2], shown[1:-1, 2:]
    far = np.pad(drawn, 2)
    up2, down2, left2, right2 = far[:-4, 2:-2], far[4:, 2:-2], far[2:-2, :-4], far[2:-2, 4:]
    slim = lambda one, one2, other, other2: ~(one & one2) & ~(other & other2) & ~(one & other)
    thin = drawn & (slim(up, up2, down, down2) | slim(left, left2, right, right2))
    rim = drawn & (open_sides > 0) & ~thin
    pick[rim] *= rim_dark
    pick[thin & ~(down & right)] *= 0.82
    out = np.zeros((high, wide, 4), np.uint8)
    out[..., :3], out[..., 3] = np.where(drawn[..., None], pick, 0), np.where(drawn, 255, 0)
    return Image.fromarray(out, "RGBA")
