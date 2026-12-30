"""Figures built from flat-sided solids and drawn from any side, for machines, droids and gear.

A figure is a list of solids standing on the floor. It is drawn once for every side the game shows: the four or eight
directions of the flat view, and the 16, 32 or 64 pictures all the way round of the 2.5D view. All of them come from the
same solids, and depth at each pixel decides what hides what, so no view is drawn by hand or mirrored.

Places are (ahead, right, up) in pixels from the middle of the tile's floor. A Frame is a joint with its own ahead,
right and up. Style: flat tones, one dark line round the figure and a thin one where a solid stands in front of another.
"""
from __future__ import annotations

import io
import math
from pathlib import Path

import numpy as np
from PIL import Image, PngImagePlugin

ROOT = Path(__file__).resolve().parents[2]
FLAT, TILTED = 0.3, 0.625  # how much of its depth the ground shows in the flat view and in the 2.5D view
FINE = 3  # each pixel is chosen from FINE x FINE finer ones
STEP = 3.0  # px of depth between two solids that make a line where one hides the other
DIRS = {1: (0,), 4: (0, 180, 90, 270), 8: (0, 180, 90, 270, 45, 315, 135, 225)}  # degrees anticlockwise from facing south, in the order of an icon's directions
TONES = (0.62, 0.74, 0.86, 1.0, 1.12)


def mix(a, b, t):
    return tuple(p + (q - p) * t for p, q in zip(a, b))


class Frame:
    """A joint: where it is, and which ways are ahead, right and up there."""

    def __init__(self, at=(0, 0, 0), axes=None):
        self.at = np.asarray(at, float)
        self.axes = np.eye(3) if axes is None else axes

    def __call__(self, a=0, r=0, u=0):
        return self.at + self.axes @ (a, r, u)

    def move(self, a=0, r=0, u=0):
        return Frame(self(a, r, u), self.axes)

    def turn(self, pitch=0, yaw=0, roll=0):
        """Turned in degrees: pitch leans ahead and down, yaw turns to the right, roll leans to the right."""
        p, y, q = (math.radians(v) for v in (pitch, yaw, roll))
        lean = np.array(((math.cos(p), 0, math.sin(p)), (0, 1, 0), (-math.sin(p), 0, math.cos(p))))
        swing = np.array(((math.cos(y), -math.sin(y), 0), (math.sin(y), math.cos(y), 0), (0, 0, 1)))
        tip = np.array(((1, 0, 0), (0, math.cos(q), math.sin(q)), (0, -math.sin(q), math.cos(q))))
        return Frame(self.at, self.axes @ swing @ lean @ tip)


FLOOR = Frame()


class Figure:
    def __init__(self):
        self.faces = []  # (points, colour, which solid, glows)
        self.solids = 0

    # ------------------------------------------------------------ solids
    def solid(self, faces, colour, glow=False, joined=False):
        """Adds a solid of flat faces, each a list of places. joined: it belongs to the solid before it, with no line between."""
        if not joined:
            self.solids += 1
        middle = np.mean([p for face in faces for p in face], axis=0)
        for face in faces:
            face = np.asarray(face, float)
            across = np.cross(face[1] - face[0], face[2] - face[0])
            if len(face) > 3 and not across.any():
                across = np.cross(face[2] - face[0], face[3] - face[0])
            size = np.linalg.norm(across)
            if size < 1e-9:
                continue
            across /= size
            if across @ (face.mean(axis=0) - middle) < 0:
                face, across = face[::-1], -across
            self.faces.append((face, across, colour, self.solids, glow))
        return self

    def block(self, f, lo, hi, colour, top=(1, 1), shift=(0, 0), **more):
        """A box from lo to hi in frame f. Its top is as large as top says and moved by shift, both (ahead, right)."""
        (a0, r0, u0), (a1, r1, u1) = lo, hi
        am, rm, ah, rh = (a0 + a1) / 2, (r0 + r1) / 2, (a1 - a0) / 2, (r1 - r0) / 2
        ring = ((1, 1), (1, -1), (-1, -1), (-1, 1))
        low = [f(am + p * ah, rm + q * rh, u0) for p, q in ring]
        high = [f(am + shift[0] + p * ah * top[0], rm + shift[1] + q * rh * top[1], u1) for p, q in ring]
        return self.solid([low, high] + [(low[i], low[(i + 1) % 4], high[(i + 1) % 4], high[i]) for i in range(4)], colour, **more)

    def slab(self, f, outline, lo, hi, colour, way="r", **more):
        """An outline with some thickness. way r: outline is (ahead, up), a: (right, up), u: (ahead, right)."""
        place = {"r": lambda p, q, t: f(p, t, q), "a": lambda p, q, t: f(t, p, q), "u": lambda p, q, t: f(p, q, t)}[way]
        low, high = [place(p, q, lo) for p, q in outline], [place(p, q, hi) for p, q in outline]
        n = len(outline)
        return self.solid([low, high] + [(low[i], low[(i + 1) % n], high[(i + 1) % n], high[i]) for i in range(n)], colour, **more)

    def rod(self, p, q, thick, colour, end=None, sides=8, **more):
        """A round bar from p to q, thick at p and end at q (radius)."""
        p, q = np.asarray(p, float), np.asarray(q, float)
        along = q - p
        along /= np.linalg.norm(along) or 1
        one = np.cross(along, (0, 0, 1) if abs(along[2]) < 0.9 else (1, 0, 0))
        one /= np.linalg.norm(one)
        two = np.cross(along, one)
        end = thick if end is None else end
        ring = [(math.cos(2 * math.pi * (i + 0.5) / sides), math.sin(2 * math.pi * (i + 0.5) / sides)) for i in range(sides)]
        low = [p + (one * c + two * s) * thick for c, s in ring]
        high = [q + (one * c + two * s) * max(end, 0.01) for c, s in ring]
        return self.solid([low, high] + [(low[i], low[(i + 1) % sides], high[(i + 1) % sides], high[i]) for i in range(sides)], colour, **more)

    def ball(self, at, size, colour, rings=5, sides=10, **more):
        """A round thing. size is its radius, or three of them (ahead, right, up)."""
        at = np.asarray(at, float)
        size = np.broadcast_to(size, 3)
        rows = []
        for i in range(rings + 1):
            v = math.pi * i / rings
            rows.append([at + size * (math.sin(v) * math.cos(2 * math.pi * k / sides), math.sin(v) * math.sin(2 * math.pi * k / sides), math.cos(v)) for k in range(sides)])
        faces = []
        for i in range(rings):
            for k in range(sides):
                face = [rows[i][k], rows[i][(k + 1) % sides], rows[i + 1][(k + 1) % sides], rows[i + 1][k]]
                faces.append(face[1:] if i == 0 else face[:3] if i == rings - 1 else face)
        return self.solid(faces, colour, **more)

    def cylinder(self, f, r, lo, hi, colour, end=None, sides=12, way="u", **more):
        """A round thing along one way of frame f, from lo to hi."""
        ends = {"u": ((0, 0, lo), (0, 0, hi)), "a": ((lo, 0, 0), (hi, 0, 0)), "r": ((0, lo, 0), (0, hi, 0))}[way]
        return self.rod(f(*ends[0]), f(*ends[1]), r, colour, end, sides, **more)

    # ------------------------------------------------------------ drawing
    def view(self, turned, size, foot, tilt=TILTED, line=True, soft=False):
        """-> its picture, turned degrees anticlockwise from facing south. size is (width, height), foot how far up it the middle of the tile's floor is."""
        wide, high = size
        W, H = wide * FINE, high * FINE
        angle = math.radians(turned)
        ahead, right = (math.sin(angle), -math.cos(angle)), (-math.cos(angle), -math.sin(angle))
        flat = np.array(((ahead[0], right[0], 0), (ahead[1], right[1], 0), (0, 0, 1)))
        eye = np.array((0, -1, tilt))
        near = np.full((H, W), -np.inf, np.float32)
        which = np.zeros((H, W), np.int32)
        shades, solids, glows = [(0, 0, 0)], [0], [False]
        known = {}
        for points, across, colour, solid, glow in self.faces:
            out = flat @ across
            if out @ eye <= 1e-6:
                continue
            at = points @ flat.T
            x, y = (at[:, 0] + wide / 2) * FINE - 0.5, (high - foot - at[:, 2] - at[:, 1] * tilt) * FINE - 0.5
            left, top = max(0, math.ceil(x.min())), max(0, math.ceil(y.min()))
            stop, low = min(W, math.floor(x.max()) + 1), min(H, math.floor(y.max()) + 1)
            if stop <= left or low <= top:
                continue
            cols, rows = np.arange(left, stop)[None, :], np.arange(top, low)[:, None]
            inside, n = True, len(points)
            area = sum(x[i] * y[(i + 1) % n] - x[(i + 1) % n] * y[i] for i in range(n))
            if abs(area) < 1e-6:
                continue
            side = 1 if area > 0 else -1
            for i in range(n):
                j = (i + 1) % n
                inside = inside & (side * ((x[j] - x[i]) * (rows - y[i]) - (y[j] - y[i]) * (cols - x[i])) >= -1e-6)
            if not inside.any():
                continue
            # How near each spot of the face is: its plane, solved for the depth under that pixel.
            sx, sy = (cols + 0.5) / FINE - wide / 2, high - foot - (rows + 0.5) / FINE
            slope = out[1] - out[2] * tilt
            depth = (out @ at[0] - out[0] * sx - out[2] * sy) / slope if abs(slope) > 1e-9 else np.full(inside.shape, at[:, 1].mean())
            closer = np.broadcast_to(-depth, inside.shape)
            closer = np.clip(closer, -at[:, 1].max() - 1, -at[:, 1].min() + 1)
            room = near[top:low, left:stop]
            win = inside & (closer > room)
            if not win.any():
                continue
            if glow:
                shade = tuple(int(v) for v in colour)
            else:
                lit = 0.60 + 0.42 * max(0, out[2]) + 0.30 * max(0, -out[1]) - 0.10 * out[0]
                tone = min(TONES, key=lambda t: abs(t - lit))
                shade = tuple(int(min(255, max(0, v * tone))) for v in colour)
            key = (shade, solid)
            if key not in known:
                known[key] = len(shades)
                shades.append(shade), solids.append(solid), glows.append(glow)
            room[win] = closer[win]
            which[top:low, left:stop][win] = known[key]
        return self.settle(which, near, np.array(shades), np.array(solids), np.array(glows), size, line)

    @staticmethod
    def settle(which, near, shades, solids, glows, size, line):
        """Chooses each pixel from the finer ones under it, the commonest, and draws the lines."""
        wide, high = size
        cut = lambda grid: grid.reshape(high, FINE, wide, FINE).swapaxes(1, 2).reshape(high, wide, FINE * FINE)
        cells, deep = cut(which), cut(near)
        there = cells > 0
        votes = (cells[..., None] == cells[..., None, :]).sum(-1) * there
        pick = votes.argmax(-1)[..., None]
        mark = np.take_along_axis(cells, pick, -1)[..., 0]
        depth = np.take_along_axis(deep, pick, -1)[..., 0]
        drawn = there.sum(-1) * 2 > FINE * FINE
        mark = np.where(drawn, mark, 0)
        colour = shades[mark].astype(float)
        if line:
            solid, shining = np.where(drawn, solids[mark], 0), glows[mark]
            wall = np.pad(drawn, 1)
            rim = drawn & ~(wall[:-2, 1:-1] & wall[2:, 1:-1] & wall[1:-1, :-2] & wall[1:-1, 2:])
            behind = np.zeros_like(drawn)
            for axis in (0, 1):
                for way in (1, -1):
                    other, its, on = np.roll(solid, way, axis), np.roll(depth, way, axis), np.roll(drawn, way, axis)
                    edge = [slice(None)] * 2
                    edge[axis] = 0 if way == 1 else -1
                    on[tuple(edge)] = False
                    behind |= drawn & on & (other != solid) & (its > depth + STEP)
            colour[behind & ~shining] *= 0.62
            colour[rim & ~shining] = colour[rim & ~shining] * 0.36 + 6
        out = np.zeros((high, wide, 4), np.uint8)
        out[..., :3] = np.where(drawn[..., None], np.clip(colour, 0, 255), 0)
        out[..., 3] = np.where(drawn, 255, 0)
        return Image.fromarray(out, "RGBA")

    def reach(self):
        """-> how far it reaches from the middle of its tile."""
        return max(float(np.hypot(face[0][:, 0], face[0][:, 1]).max()) for face in self.faces)


# ---------------------------------------------------------------- icon files
class Sheet:
    """An icon file with its states. add() takes the pictures of a state in the order frames of all directions, frame by frame."""

    def __init__(self, width, height):
        self.size = width, height
        self.states, self.cells = [], []

    def add(self, name, pictures, dirs=1, delay=None, movement=False, loop=0, rewind=False):
        frames, odd = divmod(len(pictures), dirs)
        assert not odd and pictures, name
        assert name not in (state[0] for state in self.states), f"{name} is there twice"
        for picture in pictures:
            assert picture.size == self.size, (name, picture.size, self.size)
        self.states.append((name, dirs, frames, delay, movement, loop, rewind))
        self.cells += pictures

    def bytes(self):
        wide, high = self.size
        across = max(1, math.ceil(math.sqrt(len(self.cells) * high / wide)))
        sheet = Image.new("RGBA", (across * wide, math.ceil(len(self.cells) / across) * high))
        for i, cell in enumerate(self.cells):
            sheet.paste(cell, (i % across * wide, i // across * high))
        lines = ["# BEGIN DMI", "version = 4.0", f"\twidth = {wide}", f"\theight = {high}"]
        for name, dirs, frames, delay, movement, loop, rewind in self.states:
            lines += [f'state = "{name}"', f"\tdirs = {dirs}", f"\tframes = {frames}"]
            if frames > 1:
                delays = delay if isinstance(delay, (list, tuple)) else [delay or 1] * frames
                lines.append("\tdelay = " + ",".join(f"{d:g}" for d in delays))
            if loop:
                lines.append(f"\tloop = {loop}")
            if rewind:
                lines.append("\trewind = 1")
            if movement:
                lines.append("\tmovement = 1")
        info = PngImagePlugin.PngInfo()
        info.add_text("Description", "\n".join(lines + ["# END DMI", ""]), zip=True)
        out = io.BytesIO()
        shown = np.asarray(sheet)
        colours = np.unique(shown.reshape(-1, 4), axis=0)
        if len(colours) <= 256:  # a palette keeps the big sheets small
            keys = {tuple(c): i for i, c in enumerate(colours)}
            packed = (shown.astype(np.uint32) * (1 << 24, 1 << 16, 1 << 8, 1)).sum(-1).astype(np.uint32)
            order = (colours.astype(np.uint32) * (1 << 24, 1 << 16, 1 << 8, 1)).sum(-1).astype(np.uint32)
            small = Image.fromarray(np.searchsorted(order, packed).astype(np.uint8), "P")
            small.putpalette([int(v) for c in colours for v in c[:3]])
            small.save(out, "PNG", pnginfo=info, optimize=True, transparency=bytes(int(c[3]) for c in colours))
        else:
            sheet.save(out, "PNG", pnginfo=info, optimize=True)
        return out.getvalue()


def read_icon(path):
    """-> {state: its pictures, all directions of the first frame, then of the next}, of an icon file of the game. Of two states with one name it gives the first, as the game does."""
    sheet = Image.open(ROOT / path)
    lines = [line.strip().split(" = ", 1) for line in sheet.info["Description"].splitlines() if " = " in line]
    sheet, wide, high, out, at = sheet.convert("RGBA"), 32, 32, {}, 0
    states = []
    for key, value in lines:
        if key == "width":
            wide = int(value)
        elif key == "height":
            high = int(value)
        elif key == "state":
            states.append([value.strip('"'), 1, 1])
        elif key in ("dirs", "frames"):
            states[-1][1 if key == "dirs" else 2] = int(value)
    across = sheet.width // wide
    for name, dirs, frames in states:
        cells = [(i % across * wide, i // across * high) for i in range(at, at + dirs * frames)]
        out.setdefault(name, [sheet.crop((x, y, x + wide, y + high)) for x, y in cells])
        at += dirs * frames
    return out


def write_or_check(files, check):
    """Writes {path in the repository: bytes}, or with check only compares them. -> how many files differ."""
    off = 0
    for path, data in files.items():
        target = ROOT / path
        if check:
            same = target.is_file() and same_picture(target.read_bytes(), data)
            off += not same
            print(f"{path}: {'as drawn' if same else 'DIFFERS from what the script draws'}")
        else:
            target.parent.mkdir(parents=True, exist_ok=True)
            target.write_bytes(data)
            print(f"{path}: {len(data) // 1024} KB")
    return off


def same_picture(a, b):
    """Compares what two icon files show, as another version of the PNG library packs the same picture differently."""
    one, two = Image.open(io.BytesIO(a)), Image.open(io.BytesIO(b))
    return one.info.get("Description") == two.info.get("Description") and one.size == two.size and one.convert("RGBA").tobytes() == two.convert("RGBA").tobytes()
