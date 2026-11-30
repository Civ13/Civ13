"""Script-drawn 64px two-seat personal submersible for the Gaia sea layer.
Every pixel is placed by this script from the fixed palettes below (Pillow
only); no external or generated artwork, and nothing copied from another
game. Seen from above, lit from the upper left: a rounded yellow pressure
hull with a dark stripe, a clear acrylic bubble canopy at the bow over two
empty seats and a console, a ducted propeller at the stern, a thruster pod on
each side and ballast skids under the hull. The bright hull and its dark rim
read against deep sea-layer water.

The object is one tile and sets pixel_x = pixel_y = -16, so the middle of the
64x64 sheet sits on its tile.

Run with Pillow to reproduce icons/obj/vehicles/submersible.dmi
  `submersible`         4 directions (bow points in the direction), 1 frame
  `submersible_moving`  4 directions, 2 frames, delay 2: propellers spinning
  `submersible_lights`  4 directions, overlay only: two headlamp glows at the bow
  `submersible_docked`  1 direction (south): slung in a docking cradle

    python3 tests/sprites/create_submersible.py [--out <dmi>] [--preview <png>]

`--out` writes the sheet somewhere else, `--preview <png>` also writes a review
sheet of every state, direction and frame on sea-layer water and on lighter
surface water. Released under Civ13 AGPL-3.0.
"""
import math
import sys
from pathlib import Path
from PIL import Image, ImageDraw, PngImagePlugin

ROOT = Path(__file__).resolve().parents[2]
DMI = ROOT / 'icons/obj/vehicles/submersible.dmi'
SIZE = 64

# every ramp runs light, mid, shade, deep shade, rim
HULL = [(255, 232, 110), (248, 196, 52), (214, 150, 30), (164, 104, 26), (46, 28, 12)]
STRIPE = [(92, 98, 112), (62, 68, 82), (44, 48, 60), (30, 32, 42), (14, 14, 20)]
STEEL = [(206, 214, 222), (158, 168, 180), (112, 122, 136), (76, 84, 98), (22, 26, 34)]
RUBBER = [(86, 90, 98), (62, 66, 74), (44, 46, 54), (30, 32, 38), (12, 12, 16)]
GLASS = [(214, 244, 250), (170, 226, 238), (128, 196, 216), (92, 160, 188), (28, 52, 68)]
GLASS_TINT = (170, 230, 240)
GLINT = (255, 255, 255)
CABIN_FLOOR = (56, 62, 72)
CABIN_CONSOLE = (34, 38, 46)
SEAT_BACK = (52, 46, 44)
SEAT_HEAD = (96, 86, 78)
SEAT_PAD = (168, 112, 66)
SEAT_SEAM = (120, 76, 46)
DIAL_GREEN = (120, 240, 140)
DIAL_AMBER = (255, 190, 80)
SHADOW = (16, 20, 28)
LENS = (255, 250, 214)
BEAM = (255, 244, 180)
STROBE = (240, 70, 60)
WEB = [(236, 150, 60), (196, 110, 40), (150, 80, 30), (110, 58, 24), (40, 22, 12)]   # lifting slings
HAZARD = (250, 206, 60)

# forward vector on screen for each DMI direction slot (south, north, east, west)
FACING = [(0, 1), (0, -1), (1, 0), (-1, 0)]
LIGHT = (-0.62, -0.78)
COLUMNS = 8
WATER_DEEP = (10, 38, 62, 255)       # sea-layer water
WATER_SURFACE = (0, 106, 138, 255)   # lighter surface water
MOON_POOL = (40, 44, 52, 255)        # a dark deck, for the docked state

BOW = 2.0                            # the hull is drawn this far forward, so bow and propeller both fit
CANOPY = (12.0, 0.0, 11.0)           # centre and radius of the bubble
LAMPS = ((19.4, 12.6), (19.4, -12.6))


class Frame:
    def __init__(self):
        self.px = {}
        self.rim = {}

    def put(self, x, y, c, rim=None):
        if 0 <= x < SIZE and 0 <= y < SIZE:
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
                if n not in self.px and 0 <= n[0] < SIZE and 0 <= n[1] < SIZE:
                    add[n] = c
        for n, c in add.items():
            self.px[n] = c + (255,)

    def image(self):
        im = Image.new('RGBA', (SIZE, SIZE))
        for (x, y), c in self.px.items():
            im.putpixel((x, y), c)
        return im


def band(light):
    return 0 if light > 0.5 else 1 if light > 0.0 else 2 if light > -0.55 else 3


def paint(parts, facing, shift=BOW):
    """Rasterise parts given in hull coordinates (u toward the bow, v to the
    side, in pixels). Each part is a function returning None, or
    (ramp, du, dv, fixed): a colour ramp, the surface tilt across the part
    (-1..1 each way) used for upper-left lighting, and an optional fixed
    colour. A part with no ramp gets no rim. The first part that claims a
    pixel wins."""
    fx, fy = facing
    rx, ry = -fy, fx
    cx, cy = SIZE / 2.0 + fx * shift, SIZE / 2.0 + fy * shift
    frame = Frame()
    for y in range(SIZE):
        for x in range(SIZE):
            dx, dy = x + 0.5 - cx, y + 0.5 - cy
            u, v = dx * fx + dy * fy, dx * rx + dy * ry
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
    """Half width along the hull from (u, half width) points, bow first."""
    def width(u):
        if u > points[0][0] or u < points[-1][0]:
            return -1.0
        for (u0, w0), (u1, w1) in zip(points, points[1:]):
            if u1 <= u <= u0:
                return w1 + (w0 - w1) * (u - u1) / (u0 - u1)
        return -1.0
    return width


def body(width, ramp, mark=None):
    def part(u, v):
        w = width(u)
        if w < 0 or abs(v) > w:
            return None
        t = v / max(w, 0.01)
        # a rounded top: flat along the middle, falling away at the sides
        return ramp, 0.2 if u > 0 else -0.1, t * abs(t) * 1.1, mark(u, v, t) if mark else None
    return part


def ellipse(cu, cv, ru, rv, ramp, mark=None):
    def part(u, v):
        du, dv = (u - cu) / ru, (v - cv) / rv
        if du * du + dv * dv > 1.0:
            return None
        return ramp, du * 0.9, dv * 0.9, mark(u, v, du, dv) if mark else None
    return part


def box(u0, u1, v0, v1, ramp, mark=None, round_v=True):
    """A bar or a short cylinder lying along u."""
    def part(u, v):
        if not (u0 <= u <= u1 and v0 <= v <= v1):
            return None
        t = (v - (v0 + v1) / 2.0) / max((v1 - v0) / 2.0, 0.01)
        s = (u - (u0 + u1) / 2.0) / max((u1 - u0) / 2.0, 0.01)
        return ramp, 0.0 if round_v else s * 0.9, t * 0.9 if round_v else 0.0, mark(u, v) if mark else None
    return part


def limb(a, b, wa, wb, ramp, fixed=None):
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
    def part(u, v):
        if in_triangle((u, v), a, b, c, grow):
            return ramp, 0.0, lean, None
        return None
    return part


def mirror(part):
    """The same part on both sides of the hull."""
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


def mix(a, b, k):
    return tuple(int(round(a[i] * (1.0 - k) + b[i] * k)) for i in range(3))


# ------------------------------------------------------------ submersible

HULL_W = profile([(23.0, 4.5), (21.5, 9.5), (18.0, 13.2), (11.0, 15.0), (-8.0, 15.0), (-14.0, 13.4),
                  (-18.0, 10.0), (-20.5, 6.0), (-21.5, 3.5)])


def cabin(u, v):
    """What shows through the bubble: two empty seats side by side, the
    console ahead of them and a stick between them."""
    a = abs(v)
    if 17.4 <= u <= 21.4 and a < 7.2 - 0.5 * (u - 17.4):
        if abs(u - 19.4) < 0.5:                       # a row of small lit dials
            for at, colour in ((1.5, DIAL_GREEN), (4.5, DIAL_AMBER)):
                if abs(a - at) < 0.5:
                    return colour
        return CABIN_CONSOLE
    if a < 0.9 and 8.5 <= u <= 17.4:
        return CABIN_CONSOLE                          # the centre console and stick
    if (u - 15.2) ** 2 + (a - 5.0) ** 2 < 1.3:
        return SHADOW                                 # a control yoke in front of each seat
    side = abs(a - 5.0)
    if side < 3.6:
        if 3.2 <= u < 4.4:
            return SEAT_HEAD if side < 2.2 else SEAT_BACK         # headrest
        if 4.4 <= u < 7.0:
            return SEAT_BACK                          # the upright seat back, seen from above
        if 7.0 <= u < 12.6:
            if side > 2.8 or abs(u - 9.8) < 0.5:
                return SEAT_SEAM
            return SEAT_PAD                           # the empty seat cushion
    return CABIN_FLOOR


def canopy(facing):
    cu, cv, r = CANOPY
    fx, fy = facing
    rx, ry = -fy, fx

    def part(u, v):
        du, dv = u - cu, v - cv
        d = math.hypot(du, dv)
        if d > r:
            return None
        if d > r - 1.2:
            return GLASS, 0.0, 0.0, STRIPE[1]         # the seating ring the bubble is clamped in
        # where on the dome this is, as seen on screen, for the highlights
        sx, sy = (du * fx + dv * rx) / r, (du * fy + dv * ry) / r
        toward = -(sx * 0.7071 + sy * 0.7071)         # 1 on the upper left of the dome
        if 0.55 < d / r < 0.74 and toward > 0.5 * d / r + 0.19:
            return GLASS, 0.0, 0.0, GLINT             # the long glint on the lit shoulder
        if math.hypot(sx - 0.36, sy - 0.40) < 0.11:
            return GLASS, 0.0, 0.0, GLASS[0]          # a small reflection opposite
        tint = 0.24 + 0.14 * max(0.0, toward) * (d / r) + (0.10 if d > r - 2.4 else 0.0)
        return GLASS, 0.0, 0.0, mix(cabin(u, v), GLASS_TINT, tint)
    return part


def hull_marks(u, v, t):
    if -13.0 <= u <= -9.4:
        k = t * abs(t)
        return STRIPE[0 if abs(k) < 0.12 else 1 if abs(k) < 0.5 else 2]       # the dark band
    if 0.4 <= u <= 1.2:
        return HULL[2]                                # the weld seam behind the canopy ring
    return None


def hatch_marks(u, v, du, dv):
    r = du * du + dv * dv
    if r > 0.62:
        return HULL[3] if du + dv > 0 else HULL[2]    # the raised hatch coaming
    if abs(v) < 0.6 and abs(u + 4.5) < 2.2:
        return STRIPE[1]                              # the hatch handle
    return HULL[1] if r > 0.3 else HULL[0]


def propeller(u0, v0, reach, spin):
    """Blades inside a duct, seen from above: across the duct on one frame,
    edge-on on the next."""
    def part(u, v):
        if spin == 0 and abs(u - u0) < 0.55 and abs(v - v0) < reach:
            return None, 0.0, 0.0, STEEL[0] if abs(v - v0) > 1.0 else STEEL[2]
        if spin == 1 and abs(u - u0) < 1.05 and abs(v - v0) < reach * 0.42:
            return None, 0.0, 0.0, STEEL[1] if abs(u - u0) < 0.55 else STEEL[3]
        return None
    return part


def duct(u0, u1, half, wall, v0=0.0):
    """A propeller duct: two bright walls and the dark throat between them."""
    def part(u, v):
        if not (u0 <= u <= u1 and abs(v - v0) <= half):
            return None
        if abs(v - v0) > half - wall or u > u1 - 1.0:
            return STEEL, 0.0, (v - v0) / half, None
        return STEEL, 0.0, 0.0, SHADOW
    return part


def submersible_parts(facing, spin=0):
    parts = [canopy(facing)]
    for lu, lv in LAMPS:
        parts += [dot(lu + 1.1, lv, LENS, 0.9, STEEL), ellipse(lu, lv, 2.1, 1.7, STEEL)]
    parts += [
        dot(-16.2, 0.0, STROBE, 0.95, STRIPE),                    # stern strobe
        ellipse(-4.5, 0.0, 4.4, 4.4, HULL, hatch_marks),
        mirror(limb((-7.5, 10.4), (-1.0, 10.4), 0.55, 0.55, STRIPE)),         # grab rails
        body(HULL_W, HULL, hull_marks),
        # stern: the main thruster in its duct, on a short mount
        propeller(-26.0, 0.0, 5.0, spin),
        duct(-28.0, -23.0, 6.6, 1.5),
        box(-23.2, -20.0, -2.6, 2.6, STEEL),
        mirror(tri((-14.0, 12.2), (-19.4, 7.4), (-22.0, 13.6), STRIPE)),      # stern planes
        # a small thruster pod on each side, on a strut
        mirror(propeller(-8.9, 19.6, 1.9, spin)),
        mirror(duct(-10.2, -1.6, 2.7, 0.9, 19.6)),
        mirror(box(-7.2, -4.4, 14.0, 17.4, STEEL, round_v=False)),
        # ballast skids showing under the turn of the hull
        mirror(limb((-12.5, 15.2), (13.0, 15.2), 1.7, 1.7, RUBBER)),
    ]
    return parts


def submersible(facing, spin=0):
    return paint(submersible_parts(facing, spin), facing)


def submersible_lights(facing):
    """Overlay: a hot spot on each lamp lens and a short soft beam ahead of it."""
    def glow(u, v):
        best = 0.0
        for lu, lv in LAMPS:
            du, dv = u - (lu + 1.1), v - lv
            d = math.hypot(du, dv)
            a = 255.0 * max(0.0, 1.0 - d / 2.6) ** 0.7            # the hot spot
            a = max(a, 120.0 * max(0.0, 1.0 - d / 5.5))           # the halo around it
            if du > 0:
                spread = 1.6 + du * 0.55
                a = max(a, 170.0 * max(0.0, 1.0 - du / 11.0) * max(0.0, 1.0 - abs(dv) / spread))   # the beam
            best = max(best, a)
        if best < 14.0:
            return None
        colour = GLINT if best > 225 else LENS if best > 150 else BEAM
        return None, 0.0, 0.0, colour + (int(best),)
    return paint([glow], facing)


def submersible_docked():
    """Facing south, slung in a moon-pool cradle: two cross beams with rubber
    saddles under the hull, a rail down each side, a post at each corner and
    two lifting slings over the hull."""
    facing = (0, 1)

    def sling(u0):
        def part(u, v):
            if abs(u - u0) > 1.3 or abs(v) > 24.0:
                return None
            w = HULL_W(u)
            if abs(v) <= w:                           # over the hull: webbing with a stitched middle
                t = v / w
                return WEB, 0.0, t * abs(t) * 1.1, WEB[2] if abs(u - u0) < 0.45 and int(v + 40) % 2 else None
            return WEB, 0.0, 0.0, WEB[2]              # hanging down to the rail
        return part

    def post_marks(u, v):
        return HAZARD if int((u + v) / 1.5 + 40) % 2 else SHADOW  # hazard stripes on the post caps

    parts = [sling(4.0 - BOW - 4.0), sling(-15.0)]
    parts += submersible_parts(facing)
    for pu in (16.0, -19.0):
        for pv in (24.6, -24.6):
            parts.append(box(pu - 2.6, pu + 2.6, pv - 2.6, pv + 2.6, STEEL, post_marks))
    parts += [
        mirror(box(-19.0, 16.0, 23.2, 26.0, STEEL)),              # side rails
        mirror(box(-3.6, -0.4, 15.0, 19.0, RUBBER)),              # saddles
        mirror(box(-16.6, -13.4, 12.6, 16.6, RUBBER)),
        box(-3.4, -0.6, -24.0, 24.0, STEEL, round_v=False),       # cross beams
        box(-16.4, -13.6, -24.0, 24.0, STEEL, round_v=False),
    ]
    return paint(parts, facing)


# ------------------------------------------------------------------ sheet

def states():
    """(name, dirs, delays or None, frames in DMI order: every direction of
    frame 0, then every direction of frame 1)."""
    return [
        ('submersible', 4, None, [submersible(f) for f in FACING]),
        ('submersible_moving', 4, [2, 2], [submersible(f, spin) for spin in (0, 1) for f in FACING]),
        ('submersible_lights', 4, None, [submersible_lights(f) for f in FACING]),
        ('submersible_docked', 1, None, [submersible_docked()]),
    ]


def write_dmi(path, table):
    frames = [fr for _, _, _, group in table for fr in group]
    rows = (len(frames) + COLUMNS - 1) // COLUMNS
    sheet = Image.new('RGBA', (COLUMNS * SIZE, rows * SIZE))
    for i, fr in enumerate(frames):
        sheet.paste(fr.image(), (i % COLUMNS * SIZE, i // COLUMNS * SIZE))
    text = '# BEGIN DMI\nversion = 4.0\n\twidth = %d\n\theight = %d\n' % (SIZE, SIZE)
    for name, dirs, delays, group in table:
        text += 'state = "%s"\n\tdirs = %d\n\tframes = %d\n' % (name, dirs, len(group) // dirs)
        if delays:
            text += '\tdelay = %s\n' % ','.join(str(d) for d in delays)
    text += '# END DMI\n'
    meta = PngImagePlugin.PngInfo()
    meta.add_text('Description', text, zip=True)
    Path(path).parent.mkdir(parents=True, exist_ok=True)
    sheet.save(path, format='PNG', pnginfo=meta)


def write_preview(path, table, scale=4):
    """Review sheet: for each water colour, every state as a block with a row
    per direction (south, north, east, west) and a column per frame, enlarged,
    with the same frames at true size underneath. An extra block shows the
    lights overlay laid over the hull, as the game draws it; the docked state
    is also shown on a dark deck."""
    by_name = {name: group for name, _, _, group in table}
    blocks = [(name, dirs, len(group) // dirs, [fr.image() for fr in group], None)
              for name, dirs, _, group in table]
    lit = []
    for d in range(4):
        im = by_name['submersible'][d].image()
        im.alpha_composite(by_name['submersible_lights'][d].image())
        lit.append(im)
    blocks.insert(3, ('submersible + lights', 4, 1, lit, None))
    blocks.append(('docked, on deck', 1, 1, [by_name['submersible_docked'][0].image()], MOON_POOL))
    pad, label, cell = 6, 12, SIZE * scale
    width = sum(steps * cell + pad for _, _, steps, _, _ in blocks) + pad
    band_h = pad + label + 4 * cell + pad + 4 * (SIZE + 2) + pad
    sheet = Image.new('RGBA', (width, band_h * 2), (0, 0, 0, 255))
    draw = ImageDraw.Draw(sheet)
    for b, water in enumerate((WATER_DEEP, WATER_SURFACE)):
        sheet.paste(water, (0, b * band_h, width, (b + 1) * band_h))
        x, y = pad, b * band_h + pad
        for name, dirs, steps, images, back in blocks:
            draw.text((x, y), '%s  %dd x %df' % (name, dirs, steps), fill=(255, 255, 255, 255))
            if back:
                sheet.paste(back, (x, y + label, x + cell, y + label + cell))
                sheet.paste(back, (x, y + label + 4 * cell + pad, x + SIZE, y + label + 4 * cell + pad + SIZE))
            for d in range(dirs):
                for step in range(steps):
                    im = images[step * dirs + d]
                    sheet.alpha_composite(im.resize((cell, cell), Image.NEAREST), (x + step * cell, y + label + d * cell))
                    sheet.alpha_composite(im, (x + step * (SIZE + 2), y + label + 4 * cell + pad + d * (SIZE + 2)))
            x += steps * cell + pad
    Path(path).parent.mkdir(parents=True, exist_ok=True)
    sheet.convert('RGB').save(path)


def option(name):
    args = sys.argv[1:]
    return args[args.index(name) + 1] if name in args[:-1] else None


def main():
    table = states()
    write_dmi(option('--out') or DMI, table)
    if option('--preview'):
        write_preview(option('--preview'), table)


if __name__ == '__main__':
    main()
