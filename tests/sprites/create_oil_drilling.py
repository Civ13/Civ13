#!/usr/bin/env python3
"""Draw the land oil drilling structures.

icons/obj/oil_drilling.dmi, 32x64, single direction:

  cable_derrick           1860s wooden cable-tool derrick: tapering timber
                          lattice tower, crown pulley, drilling rope down the
                          centre, walking beam on a samson post and the band
                          wheel that rocks it
  cable_derrick_working   4 frames: band wheel turns, beam rocks, the temper
                          screw and rope clamp rise and fall over the hole
  rotary_rig              1920s-40s steel rotary rig: lattice mast, crown
                          platform, travelling block, kelly through the rotary
                          table, raised floor and a small engine house
  rotary_rig_working      4 frames: kelly and rotary table turn, engine puffs
  pump_jack               steel nodding-donkey pump jack, beam level
  pump_jack_working       4 frames: crank turns, beam and horse head nod

icons/obj/oil_wellhead.dmi, 32x32, single direction:

  wellhead                capped well: casing stub, flanges, valve with a red
                          hand wheel and a plugged side outlet, oil stain
  wellhead_gusher         4 frames: the same wellhead with the side outlet blown
                          open, a jet of crude arcing out of it to the ground

Everything is lit from the top left, has a one pixel dark outline round its
silhouette (the gaps of the lattice stay open, like the existing `oilwell`
states in icons/obj/obj32x64.dmi) and a soft ground shadow. The drawing is
plain pixel work with Pillow; nothing is random, so a rerun writes the same
bytes.

  python3 tests/sprites/create_oil_drilling.py                  write both sheets
  python3 tests/sprites/create_oil_drilling.py --check          verify the committed sheets
  python3 tests/sprites/create_oil_drilling.py --preview <png>  also write a 6x review sheet
"""
import math
import sys
from pathlib import Path
from PIL import Image, ImageDraw, PngImagePlugin

sys.path.insert(0, str(Path(__file__).resolve().parent))
from create_water_animation import SIZE, write_dmi  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
TALL_SHEET = ROOT / 'icons/obj/oil_drilling.dmi'
HEAD_SHEET = ROOT / 'icons/obj/oil_wellhead.dmi'
W, TALL = SIZE, 2 * SIZE
GROUNDS = [(110, 130, 80), (196, 178, 140)]      # grass, dry sand

OUTLINE = (22, 18, 18)
# the wooden and steel ramps of the existing oilwell / oilwell_metal states
WOOD = [(45, 32, 24), (82, 56, 35), (99, 70, 41), (113, 78, 43), (153, 111, 61), (184, 142, 88)]
STEEL = [(24, 33, 39), (48, 62, 68), (78, 96, 101), (126, 145, 145), (174, 185, 182)]
IRON = [(26, 27, 30), (56, 58, 63), (78, 81, 87), (112, 116, 123), (150, 155, 162), (196, 201, 207)]
ROPE = [(120, 112, 88), (166, 160, 132), (204, 198, 170)]
RED = [(70, 22, 18), (104, 34, 26), (140, 50, 36), (176, 74, 52)]
ROOF = [(74, 40, 30), (104, 58, 42), (134, 80, 58)]
CRUDE = [(14, 11, 10), (30, 23, 18), (52, 40, 28), (84, 66, 44)]
SMOKE = (70, 70, 72)

WORK_DELAY = {'cable_derrick_working': 3, 'rotary_rig_working': 2, 'pump_jack_working': 3,
              'wellhead_gusher': 1}


class Pix:
    """Bounds-checked pixel access."""

    def __init__(self, im):
        self.im, self.px = im, im.load()

    def dot(self, colour, *points, alpha=255):
        for x, y in points:
            if 0 <= x < self.im.width and 0 <= y < self.im.height:
                self.px[x, y] = colour + (alpha,)

    def rect(self, x0, y0, x1, y1, colour):
        for y in range(y0, y1 + 1):
            for x in range(x0, x1 + 1):
                self.dot(colour, (x, y))

    def line(self, x0, y0, x1, y1, colour):
        dx, dy = abs(x1 - x0), -abs(y1 - y0)
        sx, sy = (1 if x0 < x1 else -1), (1 if y0 < y1 else -1)
        err = dx + dy
        while True:
            self.dot(colour, (x0, y0))
            if (x0, y0) == (x1, y1):
                return
            e2 = 2 * err
            if e2 >= dy:
                err += dy
                x0 += sx
            if e2 <= dx:
                err += dx
                y0 += sy


def noise(x, y, f=0):
    n = (x * 73856093) ^ (y * 19349663) ^ (f * 83492791)
    n = (n ^ (n >> 13)) * 1274126177
    return (n ^ (n >> 16)) & 0xFF


def add_outline(im):
    """One dark pixel round the silhouette; enclosed gaps stay open."""
    px = im.load()
    w, h = im.size
    outside, todo = set(), []
    for x in range(w):
        todo += [(x, 0), (x, h - 1)]
    for y in range(h):
        todo += [(0, y), (w - 1, y)]
    while todo:
        p = todo.pop()
        if p in outside or not (0 <= p[0] < w and 0 <= p[1] < h) or px[p][3]:
            continue
        outside.add(p)
        x, y = p
        todo += [(x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)]
    for x, y in outside:
        for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            q = (x + dx, y + dy)
            if 0 <= q[0] < w and 0 <= q[1] < h and q not in outside:
                px[x, y] = OUTLINE + (255,)
                break
    # a one pixel pinhole reads as noise: close it
    for y in range(1, h - 1):
        for x in range(1, w - 1):
            if not px[x, y][3] and all(px[x + dx, y + dy][3] == 255
                                       for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1))):
                px[x, y] = OUTLINE + (255,)


def shadow(im, cx, cy, rx, ry, strength=88):
    px = im.load()
    for y in range(im.height):
        for x in range(im.width):
            d = ((x - cx) / rx) ** 2 + ((y - cy) / ry) ** 2
            if d <= 1.0:
                px[x, y] = (0, 0, 0, int(strength * (1.0 - 0.6 * d)))


def finish(body, shade, effects=None):
    add_outline(body)
    im = Image.new('RGBA', body.size)
    shadow(im, *shade)
    im.alpha_composite(body)
    if effects:
        effects(Pix(im))
    return im


def tower(p, top, base, lt, lb, rt, rb, girts, pal, zigzag):
    """Tapering lattice: two lit legs, girts, a dark far brace and a near brace per panel."""
    def lx(y):
        return int(round(lt + (lb - lt) * (y - top) / (base - top)))

    def rx(y):
        return int(round(rt + (rb - rt) * (y - top) / (base - top)))

    for n, (y0, y1) in enumerate(zip(girts, girts[1:])):
        flip = zigzag and n % 2
        a = (lx(y0) + 2, y0 + 1, rx(y1) - 2, y1 - 1)
        b = (rx(y0) - 2, y0 + 1, lx(y1) + 2, y1 - 1)
        far, near = (a, b) if flip else (b, a)
        p.line(*far, pal[0])
        p.line(*near, pal[2])
    for y in girts:
        p.line(lx(y), y, rx(y), y, pal[3])
    for y in range(top, base + 1):
        p.dot(pal[4], (lx(y), y))
        p.dot(pal[3], (lx(y) + 1, y))
        p.dot(pal[2], (rx(y) - 1, y))
        p.dot(pal[1], (rx(y), y))


# ---------------------------------------------------------------- cable derrick

def cable_derrick(frame):
    """Tower x 4-27, y 3-53; beam pivot on the samson post at (21, 39); band wheel at (26, 48)."""
    swing = (0, 2, 0, -2)[frame]                 # the well end of the beam: + is down
    pin = ((28, 48), (26, 46), (24, 48), (26, 50))[frame]
    body = Image.new('RGBA', (W, TALL))
    p = Pix(body)
    # plank floor
    p.rect(2, 54, 29, 55, WOOD[3])
    p.rect(2, 54, 29, 54, WOOD[4])
    p.rect(2, 56, 29, 57, WOOD[1])
    for x in range(5, 29, 4):
        p.dot(WOOD[2], (x, 54), (x, 55))
        p.dot(WOOD[0], (x, 56), (x, 57))
    p.dot(WOOD[5], (2, 54), (3, 54))
    tower(p, 7, 53, 12, 4, 19, 27, [7, 14, 22, 31, 41, 53], WOOD, False)
    # crown block and pulley
    p.rect(11, 4, 20, 6, WOOD[3])
    p.rect(11, 4, 20, 4, WOOD[5])
    p.rect(11, 6, 20, 6, WOOD[1])
    p.rect(14, 2, 17, 5, IRON[1])
    p.rect(15, 2, 16, 2, IRON[3])
    p.dot(IRON[5], (15, 3))
    p.dot(IRON[0], (16, 4), (17, 5), (16, 5))
    # drilling rope, crown to hole
    p.rect(15, 6, 15, 52, ROPE[1])
    for y in range(8, 52, 3):
        p.dot(ROPE[0], (15, y))
    # conductor pipe in the floor
    p.rect(13, 52, 18, 54, IRON[1])
    p.rect(13, 52, 18, 52, IRON[3])
    p.dot(IRON[5], (13, 52), (14, 52))
    p.dot(IRON[0], (15, 53), (16, 53))
    # temper screw and rope clamp hanging from the beam end
    top = 39 + swing
    p.rect(15, top + 2, 16, top + 6, IRON[2])
    p.rect(15, top + 2, 15, top + 6, IRON[4])
    p.rect(14, top + 7, 17, top + 8, IRON[1])
    p.dot(IRON[4], (14, top + 7), (15, top + 7))
    # samson post with its knee brace
    p.rect(20, 41, 22, 53, WOOD[3])
    p.rect(20, 41, 20, 53, WOOD[5])
    p.rect(22, 41, 22, 53, WOOD[1])
    p.line(19, 53, 17, 53, WOOD[2])
    p.line(19, 49, 17, 53, WOOD[2])
    # band wheel on its jack post, in front of the tower leg
    p.rect(25, 49, 27, 53, WOOD[1])
    cx, cy = 26, 48
    for dx, dy in ((-1, -4), (0, -4), (1, -4), (-3, -3), (-2, -3), (2, -3), (3, -3),
                   (-4, -1), (-4, 0), (-4, 1), (4, -1), (4, 0), (4, 1), (-3, -2), (3, -2),
                   (-3, 2), (3, 2), (-3, 3), (-2, 3), (2, 3), (3, 3), (-1, 4), (0, 4), (1, 4)):
        lit = dx + dy < 0
        p.dot(WOOD[5] if lit and dy < -1 else WOOD[4] if lit else WOOD[2], (cx + dx, cy + dy))
    for dx in range(-3, 4):                      # dark between the spokes
        for dy in range(-3, 4):
            if dx * dx + dy * dy <= 8 and body.getpixel((cx + dx, cy + dy))[:3] not in (WOOD[5], WOOD[4], WOOD[2]):
                p.dot(WOOD[0], (cx + dx, cy + dy))
    if frame % 2 == 0:
        for d in range(-3, 4):
            p.dot(WOOD[3], (cx + d, cy), (cx, cy + d))
    else:
        for d in range(-2, 3):
            p.dot(WOOD[3], (cx + d, cy + d), (cx + d, cy - d))
    p.dot(IRON[4], (cx, cy))
    # pitman from the crank pin up to the beam, then the beam itself
    tail = 39 - swing
    p.line(pin[0], pin[1], 29, tail + 1, WOOD[4])
    p.dot(IRON[5], pin)
    for dy, colour in ((0, WOOD[5]), (1, WOOD[3]), (2, WOOD[1])):
        p.line(15, 38 + swing + dy, 30, 38 - swing + dy, colour)
    p.rect(20, 39, 22, 40, IRON[2])              # saddle iron
    p.dot(IRON[5], (20, 39), (21, 39))
    return finish(body, (16.5, 59.0, 15.0, 3.2))


# ------------------------------------------------------------------- rotary rig

def rotary_rig(frame, running):
    """Mast x 7-24, y 8-49; floor y 50-57; engine house x 21-30, y 41-57."""
    body = Image.new('RGBA', (W, TALL))
    p = Pix(body)
    # substructure under the drill floor
    p.rect(4, 52, 22, 57, STEEL[0])
    for x in (4, 10, 16, 22):
        p.rect(x, 52, x, 57, STEEL[2])
    for x in (4, 10, 16):
        p.line(x + 1, 52, x + 5, 57, STEEL[1])
        p.line(x + 5, 52, x + 1, 57, STEEL[1])
    p.dot(STEEL[3], (4, 52), (4, 53), (4, 54), (4, 55), (4, 56), (4, 57))
    tower(p, 8, 49, 12, 7, 19, 24, [8, 14, 20, 26, 32, 38, 44, 49], STEEL, True)
    # drill floor plate
    p.rect(3, 50, 24, 51, STEEL[3])
    p.rect(3, 50, 24, 50, STEEL[4])
    p.dot(STEEL[2], (8, 51), (13, 51), (19, 51), (24, 51), (24, 50))
    # crown platform, rails and crown block
    p.rect(10, 6, 21, 7, STEEL[2])
    p.rect(10, 6, 21, 6, STEEL[4])
    p.dot(STEEL[1], (21, 7), (20, 7))
    for x in (10, 21):
        p.rect(x, 3, x, 5, STEEL[3] if x == 10 else STEEL[1])
    p.rect(10, 3, 21, 3, STEEL[2])
    p.dot(STEEL[4], (10, 3), (11, 3))
    p.rect(14, 1, 17, 5, IRON[1])
    p.rect(14, 1, 17, 1, IRON[3])
    p.dot(IRON[5], (15, 2))
    p.dot(IRON[0], (16, 4), (17, 4), (17, 3))
    # drilling lines down to the travelling block
    for y in range(6, 23):
        p.dot(ROPE[1] if y % 3 else ROPE[0], (15, y))
        p.dot(ROPE[0], (16, y))
    # travelling block, hook and swivel
    p.rect(13, 23, 18, 27, RED[1])
    p.rect(13, 23, 18, 23, RED[3])
    p.rect(13, 24, 13, 27, RED[2])
    p.rect(18, 24, 18, 27, RED[0])
    p.dot(RED[3], (14, 24))
    p.dot(IRON[5], (15, 25))
    p.dot(IRON[1], (16, 25), (16, 26), (15, 26))
    p.rect(15, 28, 16, 29, IRON[2])
    p.dot(IRON[5], (15, 28))
    p.rect(14, 30, 17, 32, IRON[3])
    p.rect(14, 30, 14, 32, IRON[5])
    p.rect(17, 30, 17, 32, IRON[1])
    # kelly: a square bar whose lit faces climb as it turns
    for y in range(33, 49):
        k = (y + frame) % 4
        p.dot((IRON[5], IRON[4], IRON[2], IRON[3])[k], (15, y))
        p.dot((IRON[3], IRON[5], IRON[1], IRON[1])[k], (16, y))
    # rotary table
    p.rect(12, 48, 19, 51, IRON[1])
    p.rect(13, 48, 18, 48, IRON[3])
    p.rect(12, 49, 19, 49, IRON[2])
    p.rect(12, 51, 19, 51, IRON[0])
    p.dot(IRON[3], (15, 48), (16, 48))
    p.dot(IRON[5], (12 + (2 * frame + 1) % 8, 49))
    p.dot(IRON[4], (12 + (2 * frame + 5) % 8, 50))
    p.dot(IRON[4], (15, 49), (16, 49))
    # engine house with a tin roof and an exhaust stack
    p.rect(22, 45, 30, 57, STEEL[2])
    p.rect(22, 45, 22, 57, STEEL[3])
    p.rect(29, 45, 30, 57, STEEL[1])
    for x in (25, 28):
        p.rect(x, 46, x, 57, STEEL[1])
    p.rect(22, 57, 30, 57, STEEL[0])
    p.rect(23, 49, 26, 52, STEEL[0])             # open hatch
    p.dot(IRON[4], (24, 50), (24, 51))
    p.dot(IRON[2], (25, 50), (25, 51))
    if running:
        p.dot((226, 150, 60), (24 + frame % 2, 50 + frame // 2))
    for n, y in enumerate(range(41, 45)):
        p.rect(21 - (n > 1), y, 30 + (n > 1) - (n == 0), y, ROOF[1])
    p.rect(21, 41, 29, 41, ROOF[2])
    p.rect(20, 44, 31, 44, ROOF[0])
    for x in range(22, 31, 2):
        p.dot(ROOF[0], (x, 42), (x, 43))
    p.rect(27, 35, 28, 40, IRON[2])
    p.rect(27, 35, 27, 40, IRON[4])
    p.rect(26, 34, 29, 34, IRON[1])
    p.dot(IRON[4], (26, 34))

    def puff(q):
        if not running:
            return
        rise = frame
        for dx, dy, a in ((0, 0, 190), (1, 0, 170), (0, -1, 150), (1, -1, 130), (2, -1, 100),
                          (1, -2, 90), (2, -2, 70)):
            y = 32 - rise * 2 + dy
            if y >= 26:
                q.dot(SMOKE, (27 + dx + rise // 2, y), alpha=max(30, a - rise * 30))

    return finish(body, (16.5, 59.0, 15.0, 3.2), puff)


# -------------------------------------------------------------------- pump jack

def pump_jack(frame):
    """Skid y 57-59; saddle at (15, 33); crank shaft at (24, 49); well at x 3-6."""
    turn = (frame - 1) * math.pi / 2             # frame 1: crank pin right, beam level
    ux, uy = int(round(math.cos(turn))), -int(round(math.sin(turn)))
    nod = 3 * uy                                 # the head end follows the pin: + is down
    body = Image.new('RGBA', (W, TALL))
    p = Pix(body)
    # skid
    p.rect(2, 57, 30, 59, STEEL[1])
    p.rect(2, 57, 30, 57, STEEL[3])
    p.rect(2, 59, 30, 59, STEEL[0])
    for x in range(6, 30, 6):
        p.dot(STEEL[0], (x, 58))
    # wellhead and stuffing box
    p.rect(3, 52, 6, 56, IRON[2])
    p.rect(3, 52, 3, 56, IRON[4])
    p.rect(6, 52, 6, 56, IRON[1])
    p.rect(2, 54, 7, 54, IRON[3])
    p.dot(IRON[5], (2, 54), (3, 54))
    p.dot(IRON[1], (7, 54))
    p.rect(4, 50, 5, 51, IRON[3])
    p.rect(7, 55, 9, 55, IRON[2])                # flow line
    # samson post: far leg, then the lit A-frame
    p.line(16, 36, 19, 56, STEEL[0])
    p.line(15, 35, 9, 56, STEEL[3])
    p.line(16, 35, 10, 56, STEEL[2])
    p.line(16, 35, 21, 56, STEEL[2])
    p.line(17, 35, 22, 56, STEEL[1])
    p.line(13, 47, 19, 47, STEEL[2])
    p.dot(STEEL[4], (15, 36), (14, 39), (13, 43))
    # gearbox, motor and belt
    p.rect(21, 46, 27, 56, STEEL[2])
    p.rect(21, 46, 27, 46, STEEL[4])
    p.rect(21, 47, 21, 56, STEEL[3])
    p.rect(27, 47, 27, 56, STEEL[1])
    p.rect(22, 56, 27, 56, STEEL[0])
    p.rect(28, 52, 30, 56, IRON[2])
    p.rect(28, 52, 30, 52, IRON[4])
    p.rect(30, 53, 30, 56, IRON[1])
    p.dot(IRON[0], (28, 54), (29, 54))
    # crank with its counterweight, pitman up to the tail of the beam
    cx, cy = 24, 48
    pin = (cx + 3 * ux, cy + 3 * uy)
    for k in range(-1, 7):
        wide = 2 if k >= 4 else 1 if k >= 1 else 0
        for s in range(-wide, wide + 1):
            x, y = cx + k * ux - s * uy, cy + k * uy + s * ux
            lit = (x - cx) + (y - cy) < k * (ux + uy) or (s == 0 and wide < 2)
            p.dot(RED[3] if lit else RED[1] if k == 6 or abs(s) == wide else RED[2], (x, y))
    p.dot(IRON[5], (cx, cy))
    tail = 33 - nod
    p.line(pin[0], pin[1], 26, tail + 2, STEEL[3])
    p.dot(IRON[5], pin)
    # walking beam
    for dy, colour in ((-1, STEEL[4]), (0, STEEL[2]), (1, STEEL[1])):
        p.line(6, 33 + nod + dy, 27, 33 - nod + dy, colour)
    p.rect(25, tail - 1, 27, tail + 2, STEEL[2])  # equaliser
    p.dot(STEEL[4], (25, tail - 1), (26, tail - 1))
    p.dot(STEEL[0], (27, tail + 2), (27, tail + 1))
    p.rect(14, 33, 17, 35, IRON[1])              # saddle bearing
    p.dot(IRON[5], (15, 33))
    p.dot(IRON[3], (16, 33), (14, 34))
    # horse head: a curved face that keeps the bridle over the well
    hy = 33 + nod
    for dy in range(-5, 8):
        face = 2 if -3 <= dy <= 5 else 3
        for x in range(face, 7):
            if dy < -3 and x > 5:
                continue
            if dy > 3 and x > 4 + (dy < 6):
                continue
            p.dot(RED[3] if x == face or dy == -5 else RED[1] if x >= 5 else RED[2], (x, hy + dy))
    p.dot(RED[0], (6, hy + 2), (6, hy + 3), (5, hy + 5), (4, hy + 7), (5, hy + 6))
    # bridle, carrier bar and polished rod
    bar = hy + 12
    for x in (3, 6):
        for y in range(hy + 8, bar):
            p.dot(ROPE[1] if x == 3 else ROPE[0], (x, y))
    p.rect(2, bar, 7, bar, IRON[3])
    p.dot(IRON[5], (2, bar), (3, bar))
    for y in range(bar + 1, 50):
        p.dot(IRON[5] if y % 2 else IRON[4], (4, y))
        p.dot(IRON[2], (5, y))
    return finish(body, (16.5, 60.0, 15.0, 2.6))


# --------------------------------------------------------------------- wellhead

def stain(im, frame=None):
    """Spilt crude soaking into the ground; while the well blows it pools under the jet."""
    px = im.load()
    cx, cy, rx, ry = (15.5, 25.0, 11.5, 5.0) if frame is None else (20.5, 25.5, 11.0, 5.8)
    for y in range(SIZE):
        for x in range(SIZE):
            d = ((x - cx) / rx) ** 2 + ((y - cy) / ry) ** 2
            d += (noise(x, y) % 64 - 32) / 110.0
            if d <= 0.45:
                px[x, y] = CRUDE[0] + (215,)
            elif d <= 0.8:
                px[x, y] = CRUDE[1] + (170,)
            elif d <= 1.0:
                px[x, y] = CRUDE[2] + (110,)
    sheen = ((9, 23), (10, 23), (20, 27), (21, 27), (12, 27)) if frame is None else \
        ((12, 24), (13, 24), (22, 28), (23, 28), (17, 28))
    for x, y in sheen:                           # wet sheen
        px[x, y] = CRUDE[3] + (200,)


def wellhead_body(blown=False):
    """Casing x 13-18, flanges y 15-16 and 24-26, valve y 10-14, wheel y 3-8.

    The side outlet is a pipe stub on the right of the valve: capped with a plug
    when idle, an open flanged mouth at x 22-24 when the well has blown.
    """
    body = Image.new('RGBA', (SIZE, SIZE))
    p = Pix(body)
    # base flange with bolt heads
    p.rect(12, 24, 19, 24, IRON[4])
    p.rect(11, 25, 20, 25, IRON[3])
    p.rect(12, 26, 19, 26, IRON[1])
    p.dot(IRON[5], (12, 24), (13, 24), (11, 25))
    p.dot(IRON[0], (13, 25), (16, 25), (19, 25))
    # casing stub
    for n, x in enumerate(range(13, 19)):
        p.rect(x, 17, x, 23, (IRON[4], IRON[5], IRON[4], IRON[3], IRON[2], IRON[1])[n])
    p.rect(13, 17, 18, 17, IRON[1])              # shade under the upper flange
    p.dot(IRON[2], (14, 21), (15, 22))
    # upper flange
    p.rect(12, 15, 19, 15, IRON[5])
    p.rect(12, 16, 19, 16, IRON[2])
    p.dot(IRON[4], (17, 15), (18, 15), (19, 15))
    p.dot(IRON[0], (14, 16), (17, 16))
    # valve body with its side outlet
    p.rect(13, 10, 18, 14, IRON[3])
    p.rect(13, 10, 13, 14, IRON[5])
    p.rect(14, 10, 18, 10, IRON[4])
    p.rect(18, 11, 18, 14, IRON[1])
    p.rect(14, 14, 18, 14, IRON[2])
    p.rect(19, 12, 22, 13, IRON[3])
    p.rect(19, 12, 22, 12, IRON[4])
    if blown:                                    # plug gone: flange lip round a black bore
        p.rect(22, 10, 23, 15, IRON[3])
        p.rect(22, 10, 22, 15, IRON[5])
        p.dot(IRON[4], (23, 10))
        p.dot(IRON[1], (23, 15), (22, 15))
        p.rect(24, 12, 24, 13, CRUDE[0])
    else:                                        # blind flange and plug
        p.rect(23, 11, 24, 14, IRON[2])
        p.rect(23, 11, 23, 11, IRON[5])
        p.rect(24, 12, 24, 14, IRON[1])
        p.rect(25, 12, 25, 13, IRON[1])
    # stem and red hand wheel, seen from above and in front
    p.rect(15, 7, 16, 9, IRON[2])
    p.dot(IRON[4], (15, 8), (15, 9))
    p.rect(13, 3, 18, 3, RED[3])
    p.rect(11, 4, 12, 4, RED[3])
    p.rect(19, 4, 20, 4, RED[2])
    p.rect(10, 5, 10, 6, RED[3])
    p.rect(21, 5, 21, 6, RED[1])
    p.rect(11, 7, 12, 7, RED[2])
    p.rect(19, 7, 20, 7, RED[1])
    p.rect(13, 8, 18, 8, RED[1])
    p.dot(RED[2], (13, 8), (14, 8))
    p.rect(11, 5, 20, 6, OUTLINE)                # the dark through the wheel
    p.rect(13, 4, 18, 4, OUTLINE)
    p.rect(13, 7, 18, 7, OUTLINE)
    p.rect(11, 5, 20, 5, RED[2])                 # spokes
    p.rect(15, 4, 16, 7, RED[2])
    p.dot(RED[3], (11, 5), (12, 5), (13, 5), (15, 4))
    p.dot(RED[1], (19, 5), (20, 5), (16, 7))
    p.rect(15, 5, 16, 6, IRON[4])                # hub nut
    p.dot(IRON[5], (15, 5))
    p.dot(IRON[1], (16, 6))
    return body


def gusher(q, frame):
    """Crude jetting out of the open side outlet: a dark stream arcing out and down.

    Nothing leaves the top of the valve; the stream starts in the bore at (24, 12-13)
    and lands near (30, 26), where it splashes into the pool.
    """
    sag = (0.36, 0.385, 0.35, 0.375)[frame]      # the pressure pulses, the arc breathes
    spine, wet = [], set()
    for n in range(0, 125):
        t = n / 20.0
        x, y = int(round(24.5 + t)), int(round(12.0 + sag * t * t))
        if y > 26:
            break
        if (x, y) not in spine:
            spine.append((x, y))
        wet.update(((x, y), (x, y + 1), (x - 1, y + 1)))     # the bore is two pixels
        if t > 1.5:                                          # the falling stream fattens
            wet.update(((x - 1, y), (x - 1, y + 2), (x - 2, y + 2)))
    wet = {(x, y) for x, y in wet if x >= 24}
    for x, y in wet:
        inner = (x - 1, y) in wet and (x + 1, y) in wet
        q.dot(CRUDE[1] if inner else CRUDE[0], (x, y))
    for n, (x, y) in enumerate(spine):           # glints running down the lit outer edge
        k = (n - frame * 2) % 8
        if k == 0 and n > 1:
            q.dot(CRUDE[3], (x, y))
        elif k == 1 and n > 1:
            q.dot(CRUDE[2], (x, y))
    # droplets torn off the stream, flying wide and falling
    for n, (x0, y0) in enumerate(((28, 10), (30, 12), (31, 15), (27, 9), (31, 18))):
        t = (frame + n) % 4
        y = y0 + t * 2
        if (n + frame) % 3 and y <= 22:
            q.dot(CRUDE[0], (x0, y))
            if n % 2 == 0:
                q.dot(CRUDE[1], (x0, y - 1))
    # one dribble off the lip of the outlet
    y = 16 + frame * 2
    q.dot(CRUDE[1], (24, y))
    q.dot(CRUDE[0], (24, y + 1))
    # the splash crown where the stream hits the pool
    for n, (x, y) in enumerate(((27, 25), (31, 24), (26, 28), (30, 28), (25, 26), (31, 27), (23, 29), (28, 29))):
        if (n + frame) % 4 < 2:
            q.dot(CRUDE[0], (x, y), (x + 1, y))
            q.dot(CRUDE[3], (x, y - 1))
            if (n + frame) % 4 == 0:
                q.dot(CRUDE[1], (x - 1, y - 1), (x + 1, y - 2))


def wellhead(frame=None):
    body = wellhead_body(blown=frame is not None)
    add_outline(body)
    im = Image.new('RGBA', (SIZE, SIZE))
    stain(im, frame)
    shade = Image.new('RGBA', (SIZE, SIZE))
    shadow(shade, 17.5, 26.5, 7.0, 2.2, 110)
    im.alpha_composite(shade)
    im.alpha_composite(body)
    if frame is not None:
        gusher(Pix(im), frame)
    return im


# ------------------------------------------------------------------ sheet work

def keys(name, frames):
    made = {'dirs': '1', 'frames': str(frames)}
    if frames > 1:
        made['delay'] = ','.join([str(WORK_DELAY[name])] * frames)
    return made


def build_tall():
    states = [
        ('cable_derrick', [cable_derrick(0)]),
        ('cable_derrick_working', [cable_derrick(f) for f in range(4)]),
        ('rotary_rig', [rotary_rig(0, False)]),
        ('rotary_rig_working', [rotary_rig(f, True) for f in range(4)]),
        ('pump_jack', [pump_jack(1)]),
        ('pump_jack_working', [pump_jack(f) for f in (1, 2, 3, 0)]),
    ]
    return [(name, keys(name, len(ims)), ims) for name, ims in states]


def build_head():
    states = [
        ('wellhead', [wellhead()]),
        ('wellhead_gusher', [wellhead(f) for f in range(4)]),
    ]
    return [(name, keys(name, len(ims)), ims) for name, ims in states]


def write_tall_dmi(path, states):
    """write_dmi of create_water_animation.py, for 32x64 cells."""
    images = [im for _, _, ims in states for im in ims]
    cols = 16
    sheet = Image.new('RGBA', (cols * W, ((len(images) + cols - 1) // cols) * TALL))
    for i, im in enumerate(images):
        sheet.paste(im, ((i % cols) * W, (i // cols) * TALL))
    text = '# BEGIN DMI\nversion = 4.0\n\twidth = %d\n\theight = %d\n' % (W, TALL)
    for name, state_keys, _ in states:
        text += 'state = "%s"\n' % name
        for key, value in state_keys.items():
            text += '\t%s = %s\n' % (key, value)
    text += '# END DMI\n'
    meta = PngImagePlugin.PngInfo()
    meta.add_text('Description', text, zip=True)
    sheet.save(path, format='PNG', pnginfo=meta, optimize=True)


def check_drawing(states, height, low, high):
    problems = []
    for name, _, ims in states:
        for n, im in enumerate(ims):
            used = sum(1 for a in im.getchannel('A').tobytes() if a == 255)
            if im.size != (W, height) or not low <= used <= high:
                problems.append('%s frame %d: covers %d pixels' % (name, n, used))
        if len(ims) > 1 and len({im.tobytes() for im in ims}) != len(ims):
            problems.append('%s: repeated frame' % name)
    return problems


def check_sheet(path, states, height):
    path = Path(path)
    if not path.exists():
        return ['%s is missing' % path]
    sheet = Image.open(path)
    text = sheet.info.get('Description', '')
    problems = []
    if '\twidth = %d\n\theight = %d\n' % (W, height) not in text:
        problems.append('%s: wrong cell size' % path.name)
    names = [line.split('"')[1] for line in text.splitlines() if line.startswith('state = ')]
    if names != [name for name, _, _ in states]:
        problems.append('%s lists %s' % (path.name, names))
    counts = [int(line.split('=')[1]) for line in text.splitlines() if line.startswith('\tframes = ')]
    if counts != [len(ims) for _, _, ims in states]:
        problems.append('%s frame counts are %s' % (path.name, counts))
    sheet = sheet.convert('RGBA')
    n = 0
    for name, _, ims in states:
        for f, im in enumerate(ims):
            box = ((n % 16) * W, (n // 16) * height, (n % 16 + 1) * W, (n // 16 + 1) * height)
            if sheet.crop(box).tobytes() != im.tobytes():
                problems.append('%s frame %d: committed pixels differ from the drawing' % (name, f))
            n += 1
    return problems


def write_preview(path, tall, head, scale=6):
    """Each idle state beside its working strip, on grass and on dry sand."""
    path = Path(path)
    path.parent.mkdir(parents=True, exist_ok=True)
    pad, label = 3, 3
    rows = [(tall[0], tall[1]), (tall[2], tall[3]), (tall[4], tall[5]), (head[0], head[1])]
    cell_w = W + 2 * pad
    block_w = cell_w * 5 + pad
    heights = [idle[2][0].height + 2 * pad + label for idle, _ in rows]
    sheet = Image.new('RGBA', (block_w * len(GROUNDS), sum(heights)))
    notes = []
    for g, ground in enumerate(GROUNDS):
        sheet.paste(ground + (255,), (g * block_w, 0, (g + 1) * block_w, sheet.height))
        y = 0
        for (idle, work), h in zip(rows, heights):
            x = g * block_w + pad
            sheet.alpha_composite(idle[2][0], (x, y + label + pad))
            notes.append((x, y, idle[0]))
            for n, im in enumerate(work[2]):
                sheet.alpha_composite(im, (x + cell_w + pad + n * cell_w, y + label + pad))
            notes.append((x + cell_w + pad, y, '%s  x%d  delay %s' % (work[0], len(work[2]), work[1]['delay'])))
            y += h
    big = sheet.convert('RGB').resize((sheet.width * scale, sheet.height * scale), Image.NEAREST)
    pen = ImageDraw.Draw(big)
    for x, y, text in notes:
        pen.text((x * scale + 2, y * scale + 3), text, fill=(20, 20, 20))
    big.save(path)


def option(name):
    return sys.argv[sys.argv.index(name) + 1] if name in sys.argv else None


def main():
    tall, head = build_tall(), build_head()
    problems = check_drawing(tall, TALL, 250, 1400) + check_drawing(head, SIZE, 150, 700)
    if '--check' in sys.argv:
        problems += check_sheet(option('--sheet') or TALL_SHEET, tall, TALL)
        problems += check_sheet(option('--head-sheet') or HEAD_SHEET, head, SIZE)
        for line in problems:
            print(line)
        print('oil drilling: %s' % ('FAILED' if problems else 'ok'))
        return 1 if problems else 0
    if problems:
        print('\n'.join(problems))
        return 1
    write_tall_dmi(option('--out') or TALL_SHEET, tall)
    write_dmi(option('--head-out') or HEAD_SHEET, head)
    if option('--preview'):
        write_preview(option('--preview'), tall, head)
    return 0


if __name__ == '__main__':
    sys.exit(main())
