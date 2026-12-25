"""Script-drawn 32px surface sea life for ships on the open sea: a dolphin
porpoising at the surface and a shark cruising just under it, each with a
belly-up floating carcass, and a tangle of floating wreckage. Every pixel is
placed by this script from the fixed palettes below (Pillow only); no
external or generated artwork. The greys are the small-fish ramp and the
dead-jelly ramp of icons/mob/sea_life.dmi (tests/sprites/create_sea_life.py),
the foam and wake are the two crest colours of "seadeep" in
icons/turf/beach.dmi under the white of the marker buoy ripple in
icons/mob/fish.dmi, and the under-water shadow is the shadow the life ring
casts in the water (icons/obj/life_ring.dmi). The flotsam is the wood sheet
and the rope coil's dark rim of icons/obj/materials.dmi with the life ring's
grab-line tan. Seen from above in the usual 3/4 view, so a fin stands up the
screen; lit from the upper left. Nothing but the animal, its shadow and its
splash is painted: the water tile shows through.

Run with Pillow to reproduce icons/mob/sea_surface.dmi
  `dolphin`       4 directions, 4 frames, delay 2: rising, arched, diving, under
  `dolphin_dead`  1 direction, belly up
  `shark`         4 directions, 4 frames, delay 2: fin, tail tip and V wake
  `shark_dead`    1 direction, belly up
  `flotsam`       1 direction, 2 frames, delay 6: broken planks and loose rope, bobbing

    python3 tests/sprites/create_sea_surface.py [--preview sheet.png] [--check]

`--check` verifies the committed sheet, `--preview <png>` writes
a 4x review sheet of every state over the deep salt water tile. Released under
Civ13 AGPL-3.0.
"""
import io
import math
import re
import sys
from pathlib import Path
from PIL import Image, PngImagePlugin

sys.path.insert(0, str(Path(__file__).resolve().parent))
from dmi_compare import same_dmi  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
DMI = ROOT / 'icons/mob/sea_surface.dmi'
WATER = ROOT / 'icons/turf/beach.dmi'
COLUMNS = 8

# dolphin: the small silver fish of sea_life.dmi, glint to rim
GREY = [(238, 242, 248), (188, 196, 210), (134, 144, 162), (90, 98, 116), (36, 40, 52)]
# shark: the dead jelly of sea_life.dmi, light to rim
SLATE = [(138, 154, 174), (104, 120, 144), (76, 90, 114), (52, 62, 82), (34, 42, 58)]
# pale bellies
BELLY = [(250, 250, 252), (238, 242, 248), (214, 220, 230), (188, 196, 210)]
# water: buoy ripple white, then the two crest colours of "seadeep"
FOAM = [(255, 255, 255), (230, 230, 230), (165, 197, 222), (140, 181, 214)]
# flotsam: the wood sheet of icons/obj/materials.dmi, light to dark, the
# rope coil's dark rim, and the life ring's grab line
WOOD = [(148, 120, 71), (136, 108, 65), (129, 102, 62), (113, 89, 56), (111, 85, 57)]
WOOD_RIM = (64, 46, 30)
ROPE = [(216, 190, 138), (160, 128, 82)]
# what is under water: the life ring's shadow in the water
DEEP = (40, 62, 86)

# forward vector on screen for each DMI direction slot (south, north, east, west)
FACING = [(0, 1), (0, -1), (1, 0), (-1, 0)]
LIGHT = (-0.62, -0.78)
DELAY = 2


class Frame:
    def __init__(self):
        self.px = {}

    def put(self, x, y, c, a=255):
        if 0 <= x < 32 and 0 <= y < 32:
            self.px[(x, y)] = (c[0], c[1], c[2], a)

    def image(self):
        im = Image.new('RGBA', (32, 32))
        for (x, y), c in self.px.items():
            im.putpixel((x, y), c)
        return im


class View:
    """Body coordinates: u forward from the middle of the animal, v to its side."""

    def __init__(self, facing, centre):
        self.f = facing
        self.r = (-facing[1], facing[0])
        self.c = centre

    def local(self, x, y):
        dx, dy = x + 0.5 - self.c[0], y + 0.5 - self.c[1]
        return dx * self.f[0] + dy * self.f[1], dx * self.r[0] + dy * self.r[1]

    def screen(self, u, v):
        return (self.c[0] + u * self.f[0] + v * self.r[0], self.c[1] + u * self.f[1] + v * self.r[1])

    def pixel(self, u, v):
        x, y = self.screen(u, v)
        return int(math.floor(x)), int(math.floor(y))

    def lit(self, v, w):
        """How far a point on the rounded back faces the light, -1 to 1."""
        t = max(-1.0, min(1.0, v / max(w, 0.01)))
        return t * (self.r[0] * LIGHT[0] + self.r[1] * LIGHT[1]) + 0.25 * (1.0 - abs(t))


def profile(points):
    """Half width along the body from (u, half width) points, nose first."""
    def width(u):
        if u > points[0][0] or u < points[-1][0]:
            return -1.0
        for (u0, w0), (u1, w1) in zip(points, points[1:]):
            if u1 <= u <= u0:
                return w1 + (w0 - w1) * (u - u1) / (u0 - u1)
        return -1.0
    return width


def in_triangle(p, a, b, c, grow=0.0):
    def side(p, a, b):
        return ((p[0] - b[0]) * (a[1] - b[1]) - (a[0] - b[0]) * (p[1] - b[1])) / max(
            0.001, math.hypot(a[0] - b[0], a[1] - b[1]))
    d = (side(p, a, b), side(p, b, c), side(p, c, a))
    return min(d) >= -grow or max(d) <= grow


def speck(x, y, salt=0):
    return (x * 73856093 ^ y * 19349663 ^ (salt + 7) * 83492791) % 100


def neighbours(x, y):
    return ((x - 1, y), (x + 1, y), (x, y - 1), (x, y + 1))


def fin(frame, view, base_u, length, height, ramp, sweep=1.5, over=(), lift=0.0, blade=False):
    """A fin standing up the screen from the spine. Seen from the side it is a
    swept triangle, from in front or behind a thin upright blade. No rim is
    drawn on the pixels in `over` (the animal's own back). `lift` moves the
    foot of a side-on fin up the screen, to the far edge of a back that is
    out of the water; `blade` draws the end-on fin as a dark line and its
    shadow on that back."""
    inside = set()
    if view.f[1] == 0:
        a = view.screen(base_u + length / 2.0, 0)
        b = view.screen(base_u - length / 2.0, 0)
        tip = view.screen(base_u - length / 2.0 - sweep, 0)
        a, b, tip = (a[0], a[1] - lift), (b[0], b[1] - lift), (tip[0], tip[1] - lift - height)
        for y in range(32):
            for x in range(32):
                if in_triangle((x + 0.5, y + 0.5), a, b, tip, 0.35):
                    inside.add((x, y))
    elif blade:
        x, y = view.pixel(base_u, 0)
        for i in range(int(round(height)) + 1):
            frame.put(x, y - i, ramp[4])
            if i:
                frame.put(x + 1, y - i + 1, ramp[3])
        return set(), y
    else:
        x, y = view.pixel(base_u, 0)
        rows = int(round(height))
        for i in range(rows):
            wide = i >= (rows + 1) // 2
            for dx in ((-1, 0, 1) if wide else (0,)):
                inside.add((x + dx, y - rows + 1 + i))
    base_y = max(y for _, y in inside)
    for (x, y) in inside:
        left = (x - 1, y) not in inside
        right = (x + 1, y) not in inside
        frame.put(x, y, ramp[1] if left and not right else ramp[3] if right and not left else ramp[2])
    for (x, y) in inside:
        for n in neighbours(x, y):
            if n not in inside and n[1] <= base_y and n not in over:
                frame.put(n[0], n[1], ramp[4])
    return inside, base_y


# ---------------------------------------------------------------- dolphin

DOLPHIN_W = profile([(11.5, 0.5), (10.0, 0.9), (7.4, 1.1), (6.7, 2.7), (4.0, 3.7), (1.0, 3.9),
                     (-2.0, 3.3), (-5.0, 2.2), (-8.0, 1.0), (-9.0, 0.8)])
DOLPHIN_PEC = ((5.2, 3.0), (2.4, 3.4), (-0.8, 6.6))
# per frame: middle and half length of the back that is out of the water,
# height of the dorsal fin, how deep the rest lies (shadow alpha), and how
# much of the body's girth shows
DOLPHIN_STEPS = [(4.6, 6.6, 4.0, 112, 1.0), (1.0, 7.6, 5.0, 124, 1.0), (-3.6, 6.2, 5.0, 112, 1.0),
                 (-0.9, 3.8, 3.0, 96, 0.7)]
DOLPHIN_FIN = [GREY[2], GREY[2], GREY[3], GREY[3], GREY[4]]


def dolphin_part(u, v):
    w = DOLPHIN_W(u)
    if w >= 0 and abs(v) <= w:
        return 'body'
    t = -8.6 - u
    if 0 <= t <= 3.0 and abs(v) <= 0.8 + 1.7 * t and abs(v) >= (t - 1.9) * 2.4:
        return 'fluke'
    if in_triangle((u, abs(v)), *DOLPHIN_PEC, 0.3):
        return 'pec'
    return None


def dolphin(facing, step):
    view = View(facing, (16.0, 16.5 if facing[1] == 0 else 16.0))
    mid, half, fin_h, depth, girth = DOLPHIN_STEPS[step]
    frame = Frame()
    shape, out = {}, {}
    for y in range(32):
        for x in range(32):
            u, v = view.local(x, y)
            part = dolphin_part(u, v)
            if not part:
                continue
            shape[(x, y)] = part
            k = 1.0 - ((u - mid) / half) ** 2
            w = DOLPHIN_W(u)
            if part == 'body' and k > 0 and abs(v) <= w * girth * min(1.0, 1.5 * math.sqrt(k)) + 0.1:
                out[(x, y)] = (u, v, w)
    # under water: a soft dark shape, deeper along the spine
    for (x, y), part in shape.items():
        u, v = view.local(x, y)
        core = part == 'body' and abs(v) < DOLPHIN_W(u) * 0.55
        frame.put(x, y, DEEP, depth + (38 if core else 0))
    # the wet back: dark along the spine, a lit flank and a shaded one
    for (x, y), (u, v, w) in out.items():
        k = view.lit(v, w)
        tone = 1 if k > 0.24 else 2 if k > -0.34 else 3
        if tone == 1 and k > 0.44 and speck(x, y, step) < 30:
            tone = 0
        frame.put(x, y, GREY[tone])
    for u, v, c in ((6.1, 2.0, GREY[4]), (6.1, -2.0, GREY[4]), (4.4, 0.0, GREY[3])):
        p = view.pixel(u, v)                          # eyes and blowhole
        if p in out:
            frame.put(p[0], p[1], c)
    # waterline: foam where the back goes under, a dark rim on open water
    for (x, y), (u, v, w) in out.items():
        for n in neighbours(x, y):
            if n in out:
                continue
            nu, _ = view.local(*n)
            if shape.get(n) == 'body':
                ahead = nu > mid
                frame.put(n[0], n[1], FOAM[0 if ahead else 2], 245 if ahead else 215)
            else:
                frame.put(n[0], n[1], GREY[4])
    fin_u = max(mid * 0.25 - 1.4, mid - half + 2.8)
    fin(frame, view, fin_u, 3.0, fin_h - 1.0, DOLPHIN_FIN, lift=DOLPHIN_W(fin_u) * girth - 1.0, blade=True)
    # splash thrown up where the back breaks the water, and the wake behind
    lead, trail = mid + half, mid - half
    spray = {
        0: [(lead + 0.8, 2.2, 0), (lead + 0.6, -2.2, 0), (lead - 1.6, 3.8, 1), (lead - 1.8, -3.8, 1),
            (lead + 2.0, 0.9, 1), (trail - 1.0, 4.4, 2), (trail - 1.2, -4.4, 2)],
        1: [(lead - 0.6, 3.8, 0), (lead - 0.8, -3.8, 0), (lead - 3.2, 5.2, 1), (lead - 3.0, -5.2, 1),
            (trail - 0.6, 3.6, 2), (trail - 0.4, -3.6, 2)],
        2: [(lead + 1.6, 1.6, 0), (lead + 1.4, -1.8, 0), (lead + 3.0, 0.2, 0), (lead + 4.0, 2.8, 0),
            (lead + 3.8, -3.0, 0), (lead + 5.4, 0.6, 1), (lead + 0.2, 5.0, 1), (lead + 0.0, -5.2, 1)],
        3: [(lead + 1.8, 3.0, 1), (lead + 1.6, -3.2, 1), (lead + 3.4, 0.4, 0), (lead + 5.4, 3.8, 2),
            (lead + 5.2, -4.0, 2), (trail - 1.4, 3.6, 2), (trail - 1.6, -3.4, 2), (lead + 7.2, 0.0, 1)],
    }[step]
    for u, v, tone in spray:
        x, y = view.pixel(u, v)
        if (x, y) not in out:
            frame.put(x, y, FOAM[tone], 255 if tone < 2 else 225)
    return frame


def carcass(width, part_of, paint, bend=0.010, centre=(16.0, 16.5)):
    """A belly-up body lying head to the west, a little limp, with a dark rim
    and the ripple of the water it lies in."""
    view = View((-1, 0), centre)
    frame = Frame()
    body = {}
    for y in range(32):
        for x in range(32):
            u, v = view.local(x, y)
            v -= bend * u * u - 0.6
            part = part_of(u, v)
            if part:
                body[(x, y)] = paint(part, u, v, view)
    for (x, y), c in body.items():
        frame.put(x, y, c)
    for (x, y) in body:
        for n in neighbours(x, y):
            if n not in body:
                frame.put(n[0], n[1], GREY[4])
    return frame, view, body


def ripple(frame, body, rows):
    """Short pale strokes on the water beside the body: (x0, x1, y, tone)."""
    for x0, x1, y, tone in rows:
        for x in range(x0, x1 + 1):
            if (x, y) not in frame.px:
                frame.put(x, y, FOAM[tone], 220)


def dolphin_dead():
    def paint(part, u, v, view):
        if part != 'body':
            return GREY[2] if v > 0 else GREY[3]
        t = -v / max(DOLPHIN_W(u), 0.01)              # -1 at the upper edge on screen
        if u > 7.4:                                   # the beak: pale lower jaw
            return BELLY[2] if t < 0.2 else GREY[2]
        if abs(t) > 0.80:
            return GREY[2] if t < 0 else GREY[3]      # the grey back shows at the sides
        if abs(t) > 0.56:
            return GREY[1] if t < 0 else GREY[2]
        if abs(v) < 0.5 and -6.0 < u < -2.5:
            return BELLY[3]                           # the fold along the belly
        return BELLY[0] if t < -0.1 else BELLY[1] if t < 0.3 else BELLY[2]

    frame, view, body = carcass(DOLPHIN_W, dolphin_part, paint)
    for v in (2.0, -2.0):
        x, y = view.pixel(6.0, v)
        frame.put(x, y, GREY[4])                      # the eyes, low on the head
    ripple(frame, body, [(4, 7, 23, 2), (12, 16, 25, 1), (21, 25, 24, 2), (8, 11, 8, 2), (18, 21, 9, 1),
                         (27, 29, 10, 2), (0, 1, 19, 2)])
    return frame


# ------------------------------------------------------------------ shark

SHARK_W = profile([(12.5, 0.4), (11.0, 1.5), (8.0, 2.9), (4.5, 3.7), (0.5, 3.4), (-4.0, 2.3),
                   (-8.0, 1.2), (-11.0, 0.8), (-13.5, 0.5)])
SHARK_PEC = ((5.4, 3.0), (1.8, 3.3), (-0.8, 8.2))
SHARK_PELVIC = ((-3.6, 2.0), (-6.0, 1.6), (-6.8, 4.4))
SHARK_FIN = [SLATE[0], SLATE[0], SLATE[2], SLATE[3], SLATE[4]]


def shark_sway(u, step):
    """The tail sweeps from side to side; the head barely moves."""
    reach = max(0.0, (4.0 - u) / 17.0)
    return 2.6 * reach * reach * math.sin(step * math.pi / 2.0 + u * 0.16 + 0.4)


def shark_part(u, v):
    w = SHARK_W(u)
    if w >= 0 and abs(v) <= w:
        return 'body'
    if in_triangle((u, abs(v)), *SHARK_PEC, 0.25):
        return 'pec'
    if in_triangle((u, abs(v)), *SHARK_PELVIC):
        return 'pelvic'
    return None


def shark(facing, step):
    view = View(facing, (16.0, 18.0 if facing[1] == 0 else 16.5))
    frame = Frame()
    # the body is a shadow under the surface
    for y in range(32):
        for x in range(32):
            u, v = view.local(x, y)
            v -= shark_sway(u, step)
            part = shark_part(u, v)
            if part:
                core = part == 'body' and abs(v) < SHARK_W(u) * 0.6
                frame.put(x, y, DEEP, 168 if core else 120)
    # the thin V wake the dorsal fin drags, breaking up as it spreads
    fin_u = 1.0
    for arm in (-1, 1):
        for s in range(0, 13):
            if s > 3 and (s + step * 2 + (arm > 0)) % 5 == 4:
                continue
            x, y = view.pixel(fin_u + 3.4 - s, arm * (0.6 + 0.52 * s))
            frame.put(x, y, FOAM[0 if s < 3 else 1 if s < 9 else 2], 255 - 5 * s)
    # the tip of the tail fin, following the sweep
    tail_u = -11.6
    tail = View(facing, view.screen(0, shark_sway(tail_u, step)))
    fin(frame, tail, tail_u, 2.2, 2.6, SHARK_FIN, sweep=1.2)
    for du, dv in ((2.0, 0.0), (-1.4, 1.6), (-1.6, -1.6)):
        x, y = tail.pixel(tail_u + du, dv)
        if (x, y) not in frame.px or frame.px[(x, y)][3] < 255:
            frame.put(x, y, FOAM[1], 235)
    inside, base_y = fin(frame, view, fin_u, 4.6, 6.0 - (step == 2) * 1.0 + (step == 0) * 0.4, SHARK_FIN,
                         sweep=1.8)
    # water piling against the foot of the fin
    x, y = view.pixel(fin_u + 4.4 + step % 2, 0.0)
    frame.put(x, y, FOAM[0])
    return frame


def shark_dead():
    def part_of(u, v):
        part = shark_part(u, v)
        if part:
            return part
        # the tail lies on its side: a long upper lobe and a short lower one
        if in_triangle((u, v), (-10.0, 1.0), (-12.6, -0.8), (-15.0, 5.6)):
            return 'tail'
        if in_triangle((u, v), (-10.8, -0.4), (-12.8, 0.4), (-14.2, -3.8)):
            return 'tail'
        return None

    def paint(part, u, v, view):
        if part == 'tail':
            return SLATE[1] if v > 0 else SLATE[2]
        if part != 'body':
            return SLATE[1] if v > 0 else SLATE[2]
        t = -v / max(SHARK_W(u), 0.01)                # -1 at the upper edge on screen
        if abs(math.hypot(u - 11.8, v) - 3.4) < 0.5 and u < 10.0 and abs(v) < 2.2:
            return SLATE[4]                           # the crescent mouth under the snout
        if any(abs(u - g) < 0.3 for g in (6.0, 4.5, 3.0)) and 1.6 < abs(v) < 3.0:
            return SLATE[1]                           # gill slits
        if abs(t) > 0.78:
            return SLATE[1] if t < 0 else SLATE[2]    # the dark back shows at the sides
        if abs(t) > 0.58:
            return SLATE[0] if t < 0 else SLATE[1]
        return BELLY[0] if t < -0.1 else BELLY[1] if t < 0.3 else BELLY[2]

    frame, view, body = carcass(SHARK_W, part_of, paint, bend=0.008, centre=(15.5, 16.5))
    ripple(frame, body, [(3, 6, 25, 2), (13, 17, 27, 1), (22, 25, 23, 2), (9, 12, 6, 2), (17, 20, 7, 1),
                         (0, 1, 20, 2)])
    return frame


# ---------------------------------------------------------------- flotsam

# planks, bottom one first: centre, length, width, slope (dy, dx) of its long
# axis, and which ends are broken
PLANKS = [((14.5, 21.0), 23.0, 3.6, (-1, 4), (True, False)),
          ((19.5, 13.5), 17.0, 3.4, (1, 2), (False, True)),
          ((5.5, 6.5), 8.0, 3.2, (1, 3), (True, True))]
# the loose rope, laid across the planks and trailing into the water
ROPE_RUN = [(3, 26), (5, 24), (8, 22), (11, 20), (13, 17), (16, 15), (19, 15), (22, 17), (24, 19), (27, 20),
            (29, 22)]
FLOTSAM_DELAY = 6


def flotsam(step):
    frame = Frame()
    drop = step                                       # the bob: a pixel lower on the second frame
    covered = set()
    for n, ((cx, cy), length, width, (sy, sx), broken) in enumerate(PLANKS):
        norm = math.hypot(sx, sy)
        ca, sa = sx / norm, sy / norm
        wood = {}
        for y in range(32):
            for x in range(32):
                dx, dy = x + 0.5 - cx, y + 0.5 - (cy + drop)
                a, b = dx * ca + dy * sa, -dx * sa + dy * ca
                if abs(b) > width / 2.0:
                    continue
                # a broken end is splintered, a whole one is sawn square
                row = int(math.floor(b + 8))
                ends = [length / 2.0 - ((0.4 + (row + n) % 2 * 1.8 + (row + n) % 3 * 0.5) if broken[i] else 0.0)
                        for i in (0, 1)]
                if not -ends[0] <= a <= ends[1]:
                    continue
                t = b / (width / 2.0)
                tone = 0 if t < -0.42 else 3 if t > 0.48 else 1
                if tone == 1 and int(a + 40) % 7 in (2, 3):
                    tone = 2                          # grain
                wood[(x, y)] = WOOD[tone]
        # the shadow it casts in the water, its rim, then the plank
        for (x, y) in wood:
            for m in ((x + 1, y + 1), (x, y + 2), (x + 1, y + 2)):
                if m not in covered and m not in wood:
                    frame.put(m[0], m[1], DEEP, 120)
        for (x, y) in wood:
            for m in neighbours(x, y):
                if m not in wood:
                    frame.put(m[0], m[1], WOOD_RIM)
                    covered.add(m)
        for (x, y), c in wood.items():
            frame.put(x, y, c)
            covered.add((x, y))
    # rope: bright where it lies on wood, awash and duller in the water
    for (x0, y0), (x1, y1) in zip(ROPE_RUN, ROPE_RUN[1:]):
        steps = max(abs(x1 - x0), abs(y1 - y0))
        for i in range(steps + 1):
            x = x0 + round((x1 - x0) * i / steps)
            y = y0 + round((y1 - y0) * i / steps) + drop
            on = (x, y) in covered
            if on and (x, y + 1) in covered:
                frame.put(x, y + 1, WOOD_RIM)
            frame.put(x, y, ROPE[0] if on and (x + y) % 4 else ROPE[1], 255 if on else 235)
    ripples = [[(1, 4, 28, 1), (14, 19, 27, 0), (25, 29, 25, 1), (22, 26, 5, 1), (1, 3, 5, 2), (29, 30, 12, 2),
                (9, 11, 29, 2)],
               [(0, 3, 29, 2), (13, 20, 29, 1), (26, 30, 26, 0), (21, 24, 5, 2), (0, 3, 6, 1), (28, 30, 13, 1),
                (22, 24, 30, 2)]][step]
    for x0, x1, y, tone in ripples:
        for x in range(x0, x1 + 1):
            if (x, y) not in frame.px:
                frame.put(x, y, FOAM[tone], 240 if tone < 2 else 220)
    return frame


# ------------------------------------------------------------------ sheet

def animated(maker):
    """Frames in DMI order: every direction of step 0, then of step 1, ..."""
    return [maker(facing, step) for step in range(4) for facing in FACING]


def states():
    """(name, dirs, delays or None, frames in DMI order)."""
    return [
        ('dolphin', 4, [DELAY] * 4, animated(dolphin)),
        ('dolphin_dead', 1, None, [dolphin_dead()]),
        ('shark', 4, [DELAY] * 4, animated(shark)),
        ('shark_dead', 1, None, [shark_dead()]),
        ('flotsam', 1, [FLOTSAM_DELAY] * 2, [flotsam(0), flotsam(1)]),
    ]


def dmi_bytes(table):
    frames = [fr for _, _, _, group in table for fr in group]
    rows = (len(frames) + COLUMNS - 1) // COLUMNS
    sheet = Image.new('RGBA', (COLUMNS * 32, rows * 32))
    for i, fr in enumerate(frames):
        sheet.paste(fr.image(), (i % COLUMNS * 32, i // COLUMNS * 32))
    text = '# BEGIN DMI\nversion = 4.0\n\twidth = 32\n\theight = 32\n'
    for name, dirs, delays, group in table:
        text += 'state = "%s"\n\tdirs = %d\n\tframes = %d\n' % (name, dirs, len(group) // dirs)
        if delays:
            text += '\tdelay = %s\n' % ','.join(str(d) for d in delays)
    text += '# END DMI\n'
    meta = PngImagePlugin.PngInfo()
    meta.add_text('Description', text, zip=True)
    out = io.BytesIO()
    sheet.save(out, format='PNG', pnginfo=meta)
    return out.getvalue()


def check_drawing(table):
    """Rules the drawing must keep, whatever the palette becomes."""
    problems = []
    for name, dirs, delays, group in table:
        if len(group) != dirs * (len(delays) if delays else 1):
            problems.append('%s: wrong number of frames' % name)
        for fr in group:
            solid = sum(1 for c in fr.px.values() if c[3] == 255)
            if solid < 12:
                problems.append('%s: a frame has almost nothing above the water' % name)
            if len(fr.px) > 600:
                problems.append('%s: a frame paints most of the tile' % name)
        if name in ('dolphin_dead', 'shark_dead') and any(c[3] < 200 for c in group[0].px.values()):
            problems.append('%s: the carcass is translucent' % name)
    return problems


def water_tiles():
    """The frames of the deep salt water turf ("seadeep"), for the preview."""
    im = Image.open(WATER)
    text = im.info['Description']
    im = im.convert('RGBA')
    index = 0
    for m in re.finditer(r'state = "(.*?)"\n((?:\t.*\n)*)', text):
        count = int(re.search(r'dirs = (\d+)', m[2])[1]) * int(re.search(r'frames = (\d+)', m[2])[1])
        if m[1] == 'seadeep':
            across = im.size[0] // 32
            return [im.crop((i % across * 32, i // across * 32, i % across * 32 + 32, i // across * 32 + 32))
                    for i in range(index, index + count)]
        index += count
    raise SystemExit('no "seadeep" state in %s' % WATER)


def write_preview(path, table, scale=4):
    """At 4x over deep water: a row per direction (south, north, east, west)
    with the four dolphin frames then the four shark frames, the two carcasses
    and the two flotsam frames (2x) at the right, and the same sprites at 1x along the bottom."""
    water = water_tiles()
    by_name = {name: group for name, _, _, group in table}
    cell, pad = 32 * scale, 4
    sheet = Image.new('RGBA', ((cell + pad) * 9 + pad, (cell + pad) * 4 + 32 * 4 + 6 * pad), (30, 32, 36, 255))

    def tile(frame, n):
        t = water[n % len(water)].copy()
        t.alpha_composite(frame.image())
        return t

    for d in range(4):
        for col, name in enumerate(('dolphin', 'shark')):
            for step in range(4):
                fr = by_name[name][step * 4 + d]
                at = (pad + (col * 4 + step) * (cell + pad), pad + d * (cell + pad))
                sheet.alpha_composite(tile(fr, step).resize((cell, cell), Image.NEAREST), at)
                sheet.alpha_composite(tile(fr, step), (pad + (col * 4 + step) * 36 + d * 300,
                                                       4 * (cell + pad) + 2 * pad + col * 36))
    for i, name in enumerate(('dolphin_dead', 'shark_dead')):
        fr = by_name[name][0]
        sheet.alpha_composite(tile(fr, i).resize((cell, cell), Image.NEAREST),
                              (pad + 8 * (cell + pad), pad + i * (cell + pad)))
        sheet.alpha_composite(tile(fr, i), (pad + 8 * (cell + pad) + i * 36, pad + 2 * (cell + pad)))
    for i, fr in enumerate(by_name['flotsam']):
        sheet.alpha_composite(tile(fr, i * 3).resize((cell // 2, cell // 2), Image.NEAREST),
                              (pad + 8 * (cell + pad) + i * (cell // 2), pad + 3 * (cell + pad)))
        sheet.alpha_composite(tile(fr, i * 3), (pad + 8 * (cell + pad) + i * 36, 2 * pad + 3 * (cell + pad) + cell // 2))
    Path(path).parent.mkdir(parents=True, exist_ok=True)
    sheet.convert('RGB').save(path)


def main():
    args = sys.argv[1:]
    table = states()
    problems = check_drawing(table)
    if '--check' in args:
        if not DMI.exists():
            problems.append('missing sheet: %s' % DMI)
        elif not same_dmi(DMI, dmi_bytes(table)):
            problems.append('stale sheet: %s' % DMI)
        for line in problems:
            print(line)
        print('sea surface: %s' % ('FAILED' if problems else 'ok'))
        return 1 if problems else 0
    if problems:
        print('\n'.join(problems))
        return 1
    DMI.write_bytes(dmi_bytes(table))
    if '--preview' in args[:-1]:
        write_preview(args[args.index('--preview') + 1], table)
    return 0


if __name__ == '__main__':
    sys.exit(main())
