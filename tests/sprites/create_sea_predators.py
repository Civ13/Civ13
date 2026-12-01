"""Script-drawn deep-sea predators for the Gaia sea layer. Every pixel is
placed by this script from the fixed palettes below (Pillow only); no
external or generated artwork, and nothing copied from another game. The
animals are seen from above in the usual 3/4 top-down view, lit from the
upper left, and use light body colours with a dark rim so they read against
deep sea-layer water.

Run with Pillow to reproduce two sheets:

icons/mob/sea_predators.dmi, 32x32
  `hunter_shark`        4 directions, 4 frames, delay 2: tail sweep
  `hunter_shark_dead`   1 direction, belly up and limp
  `bone_crab`           4 directions, 2 frames, delay 3: leg shuffle
  `bone_crab_dead`      1 direction, on its back with the legs curled in

icons/mob/sea_predators_large.dmi, 64x64 (the mobs use pixel_x = pixel_y = -16,
so the middle of the sheet sits on the mob's tile)
  `deep_ray`            4 directions, 4 frames, delay 3: wing ripple
  `deep_ray_dead`       1 direction, belly up
  `abyssal_hunter`      4 directions, 4 frames, delay 2: body wave, pulsing lures
  `abyssal_hunter_dead` 1 direction, belly up

    python3 tests/sprites/create_sea_predators.py [--out <32px dmi>]
        [--out-large <64px dmi>] [--preview <png>]

`--out` and `--out-large` write the sheets somewhere else, `--preview <png>`
also writes a review sheet of every state, direction and frame on sea-layer
water and on lighter surface water. Released under Civ13 AGPL-3.0.
"""
import math
import sys
from pathlib import Path
from PIL import Image, ImageDraw, PngImagePlugin

ROOT = Path(__file__).resolve().parents[2]
DMI_SMALL = ROOT / 'icons/mob/sea_predators.dmi'
DMI_LARGE = ROOT / 'icons/mob/sea_predators_large.dmi'

# every ramp runs light, mid, shade, deep shade, rim
# hunter shark: cold grey back, pale belly
SHARK = [(206, 214, 224), (160, 172, 188), (116, 128, 148), (80, 90, 110), (26, 32, 44)]
SHARK_FIN = [(176, 186, 200), (132, 144, 162), (96, 108, 128), (70, 80, 100), (26, 32, 44)]
SHARK_BELLY = [(250, 250, 252), (232, 236, 242), (204, 210, 222), (170, 178, 194), (40, 46, 58)]
# bone crab: old ivory, with grey-violet in the sutures
BONE = [(250, 246, 230), (226, 216, 192), (184, 172, 150), (134, 122, 112), (40, 34, 38)]
BONE_LEG = [(236, 228, 206), (204, 192, 168), (160, 148, 130), (116, 104, 98), (40, 34, 38)]
BONE_UNDER = [(214, 208, 198), (182, 176, 170), (144, 138, 138), (104, 98, 104), (36, 32, 38)]
SUTURE = (96, 84, 92)
# deep ray: dusk violet-blue back, grey underside, cold glow spots
RAY = [(134, 138, 190), (98, 102, 156), (70, 74, 126), (50, 52, 98), (8, 8, 22)]
RAY_UNDER = [(226, 226, 236), (196, 198, 214), (158, 162, 184), (120, 124, 150), (26, 28, 44)]
RAY_GLOW = [(214, 255, 250), (128, 236, 232), (70, 170, 190)]
# abyssal hunter: sea-green armour plates, bone jaw, pale lures
ARMOUR = [(182, 206, 180), (128, 160, 142), (84, 118, 110), (54, 80, 84), (10, 20, 26)]
ARMOUR_FIN = [(150, 180, 164), (104, 138, 128), (70, 100, 100), (46, 70, 78), (10, 20, 26)]
JAW = [(244, 236, 212), (214, 202, 174), (170, 156, 136), (122, 110, 102), (30, 22, 26)]
ARMOUR_UNDER = [(232, 232, 214), (202, 204, 186), (160, 166, 156), (118, 126, 124), (24, 30, 34)]
GUM = (70, 34, 44)
TOOTH = (252, 252, 240)
LURE = [(244, 255, 226), (176, 250, 200)]
LURE_OUT = (120, 128, 124)
EYE = (12, 12, 16)
EYE_AMBER = (255, 196, 84)
EYE_PALE = (214, 236, 255)

# forward vector on screen for each DMI direction slot (south, north, east, west)
FACING = [(0, 1), (0, -1), (1, 0), (-1, 0)]
LIGHT = (-0.62, -0.78)
COLUMNS = 8
WATER_DEEP = (10, 38, 62, 255)       # sea-layer water
WATER_SURFACE = (0, 106, 138, 255)   # lighter surface water


class Frame:
    def __init__(self, size):
        self.size = size
        self.px = {}
        self.rim = {}

    def put(self, x, y, c, rim=None):
        if 0 <= x < self.size and 0 <= y < self.size:
            self.px[(x, y)] = c if len(c) == 4 else c + (255,)
            if rim:
                self.rim[(x, y)] = rim
            else:
                self.rim.pop((x, y), None)

    def outline(self):
        """Dark one-pixel rim around everything painted with a rim colour."""
        add = {}
        for (x, y), c in self.rim.items():
            for n in ((x - 1, y), (x + 1, y), (x, y - 1), (x, y + 1)):
                if (n not in self.px or self.px[n][3] < 255) and 0 <= n[0] < self.size and 0 <= n[1] < self.size:
                    add[n] = c
        for n, c in add.items():
            self.px[n] = c + (255,)

    def image(self):
        im = Image.new('RGBA', (self.size, self.size))
        for (x, y), c in self.px.items():
            im.putpixel((x, y), c)
        return im


def band(light):
    return 0 if light > 0.5 else 1 if light > 0.0 else 2 if light > -0.55 else 3


def paint(size, parts, facing=(1, 0), centre=None, warp=None):
    """Rasterise parts given in body coordinates (u forward, v to the side, in
    pixels from the centre). Each part is a function returning None, or
    (ramp, du, dv, fixed): a colour ramp, the surface tilt across the part
    (-1..1 each way) used for upper-left lighting, and an optional fixed
    colour for markings. A part with no ramp gets no rim. The first part that
    claims a pixel wins. `warp` bends the body (tail sweep, body wave)."""
    fx, fy = facing
    rx, ry = -fy, fx
    cx, cy = centre or (size / 2.0, size / 2.0)
    frame = Frame(size)
    for y in range(size):
        for x in range(size):
            dx, dy = x + 0.5 - cx, y + 0.5 - cy
            u, v = dx * fx + dy * fy, dx * rx + dy * ry
            if warp:
                u, v = warp(u, v)
            for part in parts:
                hit = part(u, v)
                if not hit:
                    continue
                ramp, du, dv, fixed = hit
                if fixed is None:
                    light = (du * fx + dv * rx) * LIGHT[0] + (du * fy + dv * ry) * LIGHT[1]
                    fixed = ramp[band(light)]
                frame.put(x, y, fixed, ramp[4] if ramp else None)
                break
    frame.outline()
    return frame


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


def body(width, ramp, mark=None, scale=1.0, tilt=None):
    def part(u, v):
        w = width(u) * scale
        if w < 0 or abs(v) > w:
            return None
        t = v / max(w, 0.01)
        return ramp, 0.15, tilt(u, t) if tilt else t, mark(u, v, t) if mark else None
    return part


def ellipse(cu, cv, ru, rv, ramp, mark=None):
    def part(u, v):
        du, dv = (u - cu) / ru, (v - cv) / rv
        if du * du + dv * dv > 1.0:
            return None
        return ramp, du * 0.9, dv * 0.9, mark(u, v, du, dv) if mark else None
    return part


def limb(a, b, wa, wb, ramp, fixed=None):
    """A tapering capsule from a to b."""
    ax, ay = a
    bx, by = b
    length2 = max((bx - ax) ** 2 + (by - ay) ** 2, 0.0001)

    def part(u, v):
        k = max(0.0, min(1.0, ((u - ax) * (bx - ax) + (v - ay) * (by - ay)) / length2))
        w = wa + (wb - wa) * k
        ou, ov = u - (ax + (bx - ax) * k), v - (ay + (by - ay) * k)
        if ou * ou + ov * ov > w * w:
            return None
        return ramp, ou / max(w, 0.5), ov / max(w, 0.5), fixed
    return part


def in_triangle(p, a, b, c, grow=0.0):
    def side(p, a, b):
        return ((p[0] - b[0]) * (a[1] - b[1]) - (a[0] - b[0]) * (p[1] - b[1])) / max(
            0.001, math.hypot(a[0] - b[0], a[1] - b[1]))
    d = (side(p, a, b), side(p, b, c), side(p, c, a))
    return min(d) >= -grow or max(d) <= grow


def tri(a, b, c, ramp, grow=0.2, lean=0.5):
    """A flat fin, leaning away from the body on the +v side."""
    def part(u, v):
        if in_triangle((u, v), a, b, c, grow):
            return ramp, 0.0, lean, None
        return None
    return part


def mirror(part):
    """The same part on both sides of the body."""
    def both(u, v):
        hit = part(u, abs(v))
        if hit and v < 0:
            return hit[0], hit[1], -hit[2], hit[3]
        return hit
    return both


def dot(cu, cv, colour, r=0.71, ramp=None):
    def part(u, v):
        if (u - cu) ** 2 + (v - cv) ** 2 <= r * r:
            return ramp, 0.0, 0.0, colour
        return None
    return part


# ---------------------------------------------------------- hunter shark

SHARK_W = profile([(13.5, 0.5), (12.0, 1.7), (9.0, 3.0), (5.0, 3.8), (1.0, 3.5), (-3.5, 2.5),
                   (-7.5, 1.4), (-10.5, 0.9), (-11.5, 0.7)])
SHARK_PEC = ((6.0, 3.2), (2.6, 3.5), (-0.6, 8.6))
SHARK_PELVIC = ((-3.4, 2.2), (-5.8, 1.7), (-6.6, 4.6))


def shark_marks(u, v, t):
    if 0.4 <= u <= 3.6 and abs(v) < 0.55:
        return SHARK[3]                               # the dorsal fin, seen from above
    if 3.6 < u <= 4.6 and abs(v) < 0.55:
        return SHARK[0]
    if -6.8 <= u <= -5.6 and abs(v) < 0.55:
        return SHARK[3]                               # second dorsal
    if any(abs(u - g) < 0.45 for g in (7.2, 5.8)) and 1.7 < abs(v) < 3.3:
        return SHARK[3]                               # gill slits
    if abs(t) > 0.72 and u < 9.5:
        return SHARK_BELLY[2] if t < 0 else None      # the pale flank shows on one side
    return None


def shark_sway(step):
    def warp(u, v):
        reach = max(0.0, (5.0 - u) / 19.0)
        return u, v - 3.4 * reach * reach * math.sin(step * math.pi / 2.0 + u * 0.16 + 0.4)
    return warp


def hunter_shark(facing, step):
    parts = [
        dot(9.8, 2.4, EYE, 0.75, SHARK), dot(9.8, -2.4, EYE, 0.75, SHARK),
        body(SHARK_W, SHARK, shark_marks),
        # the tail fin stands upright: a thin blade with a longer upper lobe
        limb((-11.0, 0.0), (-14.6, 0.0), 0.8, 0.55, SHARK_FIN),
        mirror(tri(*SHARK_PEC, SHARK_FIN)),
        mirror(tri(*SHARK_PELVIC, SHARK_FIN, grow=0.1)),
    ]
    return paint(32, parts, facing, (16.0 + facing[0] * 0.5, 16.0 + facing[1] * 0.5), shark_sway(step))


def hunter_shark_dead():
    def marks(u, v, t):
        if abs(math.hypot(u - 12.6, v) - 3.4) < 0.55 and u < 10.6 and abs(v) < 2.3:
            return (60, 30, 40)                       # the crescent mouth under the snout
        if any(abs(u - g) < 0.45 for g in (7.2, 5.8, 4.4)) and 1.5 < abs(v) < 3.0:
            return SHARK_BELLY[3]                     # gill slits
        if abs(t) > 0.8:
            return SHARK[1] if t > 0 else SHARK[2]    # the grey back shows at the sides
        return None

    def limp(u, v):
        return u, v - (0.011 * u * u - 0.9) - (0.9 * math.sin(u * 0.45) if u < -4 else 0.0)

    parts = [
        dot(9.6, 2.9, EYE, 0.7, SHARK), dot(9.6, -2.9, EYE, 0.7, SHARK),
        body(SHARK_W, SHARK_BELLY, marks),
        # the tail lies on its side: a long upper lobe and a short lower one
        tri((-10.2, 1.0), (-12.4, -0.6), (-15.0, 5.4), SHARK_FIN, grow=0.25),
        tri((-10.6, -0.4), (-12.4, 0.4), (-13.8, -3.4), SHARK_FIN, grow=0.25, lean=-0.5),
        tri((6.0, 3.2), (2.6, 3.5), (1.4, 8.4), SHARK_FIN),
        tri((6.0, -3.2), (2.6, -3.5), (-2.4, -7.2), SHARK_FIN, lean=-0.5),
        mirror(tri(*SHARK_PELVIC, SHARK_FIN, grow=0.1)),
    ]
    return paint(32, parts, (-1, 0), (15.5, 16.5), limp)


# -------------------------------------------------------------- bone crab

CRAB_LEGS = (3.4, 1.0, -1.6, -4.0)                    # where each pair leaves the shell


def crab_shell_marks(u, v, du, dv):
    r = du * du + dv * dv
    if r > 0.74 and int(math.atan2(dv, du) * 4.2 + 20) % 2 == 0 and du < 0.75:
        return BONE[3]                                # the notched, toothed edge of the shell
    if abs(abs(v) - 2.3) < 0.55 and -3.2 < u < 2.2:
        return SUTURE                                 # the two grooves down the back
    if abs(u + 0.6) < 0.5 and abs(v) < 2.3:
        return SUTURE
    if abs(u - 2.9) < 0.5 and 3.0 < abs(v) < 5.0:
        return BONE[3]                                # eye-socket hollows
    if abs(u + 2.7) < 0.5 and 3.2 < abs(v) < 5.2:
        return BONE[2]
    return None


def bone_crab(facing, step):
    parts = [
        dot(5.3, 1.8, EYE, 0.75, BONE), dot(5.3, -1.8, EYE, 0.75, BONE),
        ellipse(0.0, 0.0, 5.2, 7.2, BONE, crab_shell_marks),
    ]
    # claws: an arm out to the elbow, then a heavy pincer turned inward
    for side in (1, -1):
        reach = 0.8 if (step == 0) == (side > 0) else 0.0
        parts += [
            dot(11.2 + reach, side * 4.4, BONE[3], 0.6, BONE),              # the gap of the pincer
            ellipse(10.0 + reach, side * 4.6, 2.9, 2.0, BONE),
            limb((3.6, side * 5.2), (7.6 + reach, side * 7.6), 1.3, 1.2, BONE_LEG),
            limb((7.6 + reach, side * 7.6), (9.2 + reach, side * 5.6), 1.2, 1.3, BONE_LEG),
        ]
    # walking legs: thigh out to the knee, shin down to a pale point
    for i, u0 in enumerate(CRAB_LEGS):
        for side in (1, -1):
            swing = 1.3 if (i + step + (side > 0)) % 2 else -0.9
            fan = (1.5 - i) * 1.5
            knee = (u0 + fan * 0.6 + swing * 0.4, side * 10.6)
            foot = (u0 + fan + swing, side * (14.3 - 0.5 * abs(1.5 - i)))
            parts += [
                limb((u0, side * 6.0), knee, 0.95, 0.85, BONE_LEG),
                limb(knee, foot, 0.8, 0.45, BONE_LEG),
            ]
    return paint(32, parts, facing)


def bone_crab_dead():
    def plates(u, v, du, dv):
        if abs(v) < 0.5 and u < 2.0:
            return SUTURE                             # the seam of the tail flap
        if abs(v) < 2.6 + 0.35 * (u + 5) and u < 1.5 and int(u + 20) % 2 == 0 and abs(v) > 0.5:
            return BONE_UNDER[2]                      # segments of the folded tail
        if abs(abs(v) - (2.9 + 0.35 * (u + 5))) < 0.5 and u < 1.5:
            return SUTURE
        if u > 3.2 and abs(v) < 2.2:
            return SUTURE                             # the mouth parts
        return None

    parts = []
    # the legs fold in over the pale underside
    for i, u0 in enumerate(CRAB_LEGS):
        for side in (1, -1):
            knee = (u0 + (1.5 - i) * 0.9, side * (9.4 - 0.4 * i))
            foot = (u0 * 0.5 + (0.6 if side > 0 else -0.4), side * (3.6 + 0.5 * (i % 2)))
            parts += [limb(knee, foot, 0.8, 0.5, BONE_LEG), limb((u0, side * 5.6), knee, 0.95, 0.85, BONE_LEG)]
    for side in (1, -1):
        parts += [
            ellipse(7.4, side * 2.6, 2.6, 1.8, BONE),
            limb((3.8, side * 5.0), (7.2, side * 6.0), 1.3, 1.2, BONE_LEG),
            limb((7.2, side * 6.0), (7.6, side * 3.6), 1.2, 1.2, BONE_LEG),
        ]
    parts.append(ellipse(0.0, 0.0, 5.2, 7.2, BONE_UNDER, plates))
    return paint(32, parts, (0, -1), (16.0, 16.5))


# --------------------------------------------------------------- deep ray

RAY_W = profile([(13.0, 1.6), (11.0, 5.2), (8.0, 10.5), (4.5, 17.0), (1.5, 21.5), (-0.5, 23.0),
                 (-2.5, 20.5), (-5.5, 13.5), (-8.5, 7.0), (-11.5, 2.6)])
RAY_SPAN = [1.0, 0.95, 0.89, 0.95]                    # the wing tips lift, so the span shortens
RAY_SPOTS = (9.0, 6.0, 3.0, -2.6, -4.6, -6.6, -8.6)   # glow spots, by distance along the body


def deep_ray(facing, step):
    span = RAY_SPAN[step]
    phase = step * math.pi / 2.0

    def tilt(u, t):
        # a wave runs out along each wing from the spine to the tip
        return 0.55 * t + 0.62 * math.copysign(math.sin(abs(t) * 5.2 - phase), t) * min(1.0, abs(t) * 2.2)

    def marks(u, v, t):
        if abs(v) < 0.6 and -10.5 < u < 8.5:
            return RAY[0] if int(u + 30) % 3 else RAY[1]          # the knobbed spine
        if abs(abs(v) - 2.6) < 0.5 and 2.0 < u < 7.0:
            return RAY[3]                                         # the hollows beside the head
        return None

    parts = [dot(10.4, 5.0, EYE_PALE, 0.72, RAY), dot(10.4, -5.0, EYE_PALE, 0.72, RAY)]
    # faint spots along the wing edges; each glows a little brighter as the wave passes it
    for i, u0 in enumerate(RAY_SPOTS):
        at = RAY_W(u0) * span - (1.9 if u0 > 0 else 1.5)
        glow = RAY_GLOW[0 if (i + step) % 4 == 0 else 1 if (i + step) % 2 == 0 else 2]
        parts.append(mirror(dot(u0, at, glow, 0.75, RAY)))
    parts += [
        mirror(limb((11.6, 3.4), (15.8, 4.3), 1.5, 0.8, RAY)),    # the head lobes
        body(RAY_W, RAY, marks, span, tilt),
        limb((-10.5, 0.0), (-20.0, 0.0), 1.5, 0.9, RAY),          # the whip of a tail
        limb((-20.0, 0.0), (-30.0, 0.0), 0.9, 0.55, RAY),
    ]

    def warp(u, v):
        if u < -11.0:                                 # the tail trails with a slow swing
            v -= 2.2 * ((-11.0 - u) / 19.0) ** 2 * math.sin(phase + 0.6)
        return u, v

    return paint(64, parts, facing, None, warp)


def deep_ray_dead():
    def marks(u, v, t):
        if abs(math.hypot(u - 12.5, v) - 4.2) < 0.6 and u < 9.6 and abs(v) < 3.0:
            return (70, 40, 56)                       # the mouth
        if any(abs(u - g) < 0.5 for g in (6.4, 4.6, 2.8, 1.0, -0.8)) and 2.2 < abs(v) < 4.6:
            return RAY_UNDER[3]                       # five pairs of gill slits
        if abs(t) > 0.86:
            return RAY[1] if t > 0 else RAY[2]        # the dark back shows at the wing edges
        if abs(v) < 0.6 and u < -3.0:
            return RAY_UNDER[2]
        return None

    def limp(u, v):
        if u < -11.0:
            v -= 7.0 * ((-11.0 - u) / 19.0) ** 1.5    # the tail has fallen to one side
        elif v > 0:
            v *= 1.24                                 # one wing is folded under
        return u, v

    parts = [
        mirror(limb((11.6, 3.4), (15.4, 3.2), 1.5, 0.8, RAY_UNDER)),
        body(RAY_W, RAY_UNDER, marks),
        limb((-10.5, 0.0), (-20.0, 0.0), 1.5, 0.9, RAY),
        limb((-20.0, 0.0), (-29.0, 0.0), 0.9, 0.55, RAY),
    ]
    return paint(64, parts, (-0.9659, -0.2588), (31.0, 32.0), limp)


# --------------------------------------------------------- abyssal hunter

HUNTER_W = profile([(16.0, 4.0), (9.0, 5.6), (-3.0, 5.0), (-14.0, 3.5), (-22.0, 2.0), (-28.0, 0.7)])
HUNTER_SHIELD = profile([(26.5, 2.2), (25.0, 5.2), (21.0, 6.6), (17.5, 5.6), (14.5, 4.2)])
HUNTER_JAW = profile([(28.6, 3.6), (27.0, 6.8), (22.5, 8.6), (19.5, 7.6), (17.0, 4.4)])
HUNTER_LURES = (((13.0, 3.6), (15.0, 9.0), (19.0, 12.6)),         # root, bend, glowing tip
                ((13.0, -3.6), (15.0, -9.0), (19.0, -12.6)),
                ((-6.0, 0.0), (-9.0, -6.0), (-13.5, -10.5)))


def hunter_wave(step, amount=1.0):
    def warp(u, v):
        reach = max(0.0, min(1.0, (22.0 - u) / 50.0))
        return u, v - amount * (0.6 + 5.0 * reach) * math.sin(u * 0.17 + step * math.pi / 2.0)
    return warp


def hunter_parts(step, dead=False):
    plate = ARMOUR_UNDER if dead else ARMOUR
    fin = ARMOUR_FIN

    def plates(u, v, t):
        seg = (u + 40.0) % 4.0
        if seg < 1.0:
            return plate[3]                           # the joint between two plates
        if dead:
            return plate[2] if abs(t) < 0.2 else None
        if abs(t) < 0.3 and seg < 2.4:
            return plate[0]                           # a raised boss on each plate
        return None

    def spines(u, v):
        w = HUNTER_W(u)
        if w < 0 or not -22.0 < u < 12.0 or not 2.0 <= (u + 40.0) % 4.0 < 3.2:
            return None
        if w < abs(v) <= w + 1.7:
            return plate, 0.0, 0.6 if v > 0 else -0.6, None       # a short spine on each plate
        return None

    def shield(u, v, t):
        if abs(v) < 0.6:
            return ARMOUR_UNDER[2] if dead else ARMOUR[0]         # the crest down the skull
        if abs(u - 18.6) < 0.5:
            return plate[3]
        return None

    def teeth(u, v, t):
        w = HUNTER_JAW(u)
        if abs(v) > w - 1.6 or u > 27.0:              # a row of teeth round the edge of the jaw
            return TOOTH if int(u * 1.3 + abs(v) * 1.3 + 40) % 2 else GUM
        return None

    parts = []
    for i, (root, bend, tip) in enumerate(HUNTER_LURES):
        if dead:
            parts.append(dot(tip[0], tip[1], LURE_OUT, 1.0, ARMOUR))
        else:
            bright = (i + step) % 4 != 3              # each lure dims for one frame in turn
            parts += [
                dot(tip[0], tip[1], LURE[0] if bright else LURE[1], 1.05),
                dot(tip[0], tip[1], LURE[1] + (150 if bright else 80,), 2.3),
            ]
        parts += [limb(bend, tip, 0.55, 0.5, fin), limb(root, bend, 0.75, 0.55, fin)]
    eye = (90, 96, 96) if dead else EYE_AMBER
    parts += [
        dot(22.6, 4.6, eye, 0.9, ARMOUR), dot(22.6, -4.6, eye, 0.9, ARMOUR),
        body(HUNTER_SHIELD, plate if dead else ARMOUR, shield),
        body(HUNTER_JAW, JAW, teeth),
        body(HUNTER_W, plate, plates),
        spines,
        mirror(tri((12.0, 4.6), (8.0, 5.2), (5.0, 11.5), fin)),   # paddle fins behind the head
        mirror(tri((-12.0, 3.4), (-15.0, 3.0), (-17.0, 7.0), fin, grow=0.1)),
        mirror(tri((-23.0, 1.4), (-27.6, 0.6), (-29.4, 4.6), fin, grow=0.15)),    # the forked tail
    ]
    return parts


def abyssal_hunter(facing, step):
    return paint(64, hunter_parts(step), facing, (32.0 - facing[0] * 0.5, 32.0 - facing[1] * 0.5), hunter_wave(step))


def abyssal_hunter_dead():
    def limp(u, v):
        return u, v - (0.013 * u * u - 5.0) - (1.6 * math.sin(u * 0.3) if u < 0 else 0.0)

    return paint(64, hunter_parts(0, dead=True), (-1, 0), (32.0, 34.0), limp)


# ------------------------------------------------------------------ sheet

def animated(maker, steps):
    """Frames in DMI order: every direction of step 0, then of step 1, ..."""
    return [maker(facing, step) for step in range(steps) for facing in FACING]


def small_states():
    """(name, dirs, delays or None, frames in DMI order)."""
    return [
        ('hunter_shark', 4, [2] * 4, animated(hunter_shark, 4)),
        ('hunter_shark_dead', 1, None, [hunter_shark_dead()]),
        ('bone_crab', 4, [3] * 2, animated(bone_crab, 2)),
        ('bone_crab_dead', 1, None, [bone_crab_dead()]),
    ]


def large_states():
    return [
        ('deep_ray', 4, [3] * 4, animated(deep_ray, 4)),
        ('deep_ray_dead', 1, None, [deep_ray_dead()]),
        ('abyssal_hunter', 4, [2] * 4, animated(abyssal_hunter, 4)),
        ('abyssal_hunter_dead', 1, None, [abyssal_hunter_dead()]),
    ]


def write_dmi(path, size, table):
    frames = [fr for _, _, _, group in table for fr in group]
    rows = (len(frames) + COLUMNS - 1) // COLUMNS
    sheet = Image.new('RGBA', (COLUMNS * size, rows * size))
    for i, fr in enumerate(frames):
        sheet.paste(fr.image(), (i % COLUMNS * size, i // COLUMNS * size))
    text = '# BEGIN DMI\nversion = 4.0\n\twidth = %d\n\theight = %d\n' % (size, size)
    for name, dirs, delays, group in table:
        text += 'state = "%s"\n\tdirs = %d\n\tframes = %d\n' % (name, dirs, len(group) // dirs)
        if delays:
            text += '\tdelay = %s\n' % ','.join(str(d) for d in delays)
    text += '# END DMI\n'
    meta = PngImagePlugin.PngInfo()
    meta.add_text('Description', text, zip=True)
    Path(path).parent.mkdir(parents=True, exist_ok=True)
    sheet.save(path, format='PNG', pnginfo=meta)


def write_preview(path, sheets):
    """Review sheet: for each water colour, every state as a block with a row
    per direction (south, north, east, west) and a column per frame, enlarged,
    with the same frames at true size underneath."""
    pad, label = 6, 12
    blocks = []
    for size, scale, table in sheets:
        for name, dirs, delays, group in table:
            steps = len(group) // dirs
            blocks.append((name, size, scale, dirs, steps, group))
    width = max(sum(steps * size * scale + pad for _, size, scale, _, steps, _ in blocks if size == s)
                for s in {b[1] for b in blocks}) + pad
    rows = []
    for s in sorted({b[1] for b in blocks}):
        row = [b for b in blocks if b[1] == s]
        rows.append((row, label + 4 * s * row[0][2] + pad + 4 * (s + 2) + pad))
    band_h = sum(h for _, h in rows) + pad
    sheet = Image.new('RGBA', (width, band_h * 2), (0, 0, 0, 255))
    draw = ImageDraw.Draw(sheet)
    for b, water in enumerate((WATER_DEEP, WATER_SURFACE)):
        sheet.paste(water, (0, b * band_h, width, (b + 1) * band_h))
        y = b * band_h + pad
        for row, height in rows:
            x = pad
            for name, size, scale, dirs, steps, group in row:
                cell = size * scale
                draw.text((x, y), '%s  %dd x %df' % (name, dirs, steps), fill=(255, 255, 255, 255))
                for d in range(dirs):
                    for step in range(steps):
                        im = group[step * dirs + d].image()
                        sheet.alpha_composite(im.resize((cell, cell), Image.NEAREST),
                                              (x + step * cell, y + label + d * cell))
                        sheet.alpha_composite(im, (x + step * (size + 2), y + label + 4 * cell + pad + d * (size + 2)))
                x += steps * cell + pad
            y += height
    Path(path).parent.mkdir(parents=True, exist_ok=True)
    sheet.convert('RGB').save(path)


def option(name):
    args = sys.argv[1:]
    return args[args.index(name) + 1] if name in args[:-1] else None


def main():
    small, large = small_states(), large_states()
    write_dmi(option('--out') or DMI_SMALL, 32, small)
    write_dmi(option('--out-large') or DMI_LARGE, 64, large)
    if option('--preview'):
        write_preview(option('--preview'), [(32, 5, small), (64, 3, large)])


if __name__ == '__main__':
    main()
