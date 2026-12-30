"""Fullscreen volumetric fog, drifting mist wisps, and light-beam sprites for
icons/effects/weather_fog.dmi. Every pixel is computed by this script from the
fixed numbers and seeded noise below (Pillow only); no external or generated
artwork.

All states are 128x128 RGBA:

- fog_view (1 dir): radial depth-veil bank, clear out to 14px from centre,
  rising smoothly to dense mottled fog (alpha 240) by 30px.
- mist_view (1 dir): lighter radial haze from 24px to 50px (alpha 155).
- fog_wisp_a (1 dir): seamless 4x4 periodic fBm cloud sheet (32px period) for
  wind-drifting volumetric mist layer A.
- fog_wisp_b (1 dir): second seamless 4x4 periodic fBm cloud sheet (32px
  period, finer cross-wisps) for parallax rolling mist layer B.
- beam_cone (1 dir, pointing NORTH): soft volumetric flashlight scatter cone
  rendered with BLEND_ADD and rotated smoothly to the viewer's facing dir.
- ambient_glow (1 dir): soft radial volumetric scatter glow for lanterns,
  torches, and flares rendered with BLEND_ADD.
- beam_cutout (8 dirs: S, N, E, W, SE, SW, NE, NW): inverse alpha-mask cutout
  that parts the fog layers inside a directional flashlight cone.
- radial_cutout (1 dir): inverse alpha-mask cutout for omnidirectional lights.

    python3 tests/sprites/create_weather_fog.py                  # write the sheet
    python3 tests/sprites/create_weather_fog.py --check          # exit 1 if it is stale
    python3 tests/sprites/create_weather_fog.py --preview <png>  # also write a review sheet

Released under Civ13 AGPL-3.0.
"""
import math
import random
import struct
import sys
import zlib
from io import BytesIO
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
SHEET = ROOT / "icons/effects/weather_fog.dmi"
SIZE = 128
CENTRE = (SIZE - 1) / 2.0    # 63.5: the middle of the cell, between pixels

FOG = (212, 216, 230)
WOBBLE = 2.4                 # most the vignette edge radius moves, in pixels
MOTTLE = 14                  # tonal variation across the fog bank
WISP_PERIOD = 64             # seamless tile period in icon pixels (2x2 in 128x128)

# Standard BYOND DMI 8-direction order and unit forward vectors in image coords (+x east, +y south).
DMI_8_DIRS = (
    (0.0, 1.0),                           # SOUTH
    (0.0, -1.0),                          # NORTH
    (1.0, 0.0),                           # EAST
    (-1.0, 0.0),                          # WEST
    (math.sqrt(0.5), math.sqrt(0.5)),     # SOUTHEAST
    (-math.sqrt(0.5), math.sqrt(0.5)),    # SOUTHWEST
    (math.sqrt(0.5), -math.sqrt(0.5)),    # NORTHEAST
    (-math.sqrt(0.5), -math.sqrt(0.5)),   # NORTHWEST
)


# ---------------------------------------------------------------- noise
class ValueNoise:
    """Seeded value noise on a square lattice, quintic-eased, in -1 .. 1."""

    def __init__(self, seed, cell):
        rng = random.Random(seed)
        self.cell = float(cell)
        self.side = int(SIZE // cell) + 3
        self.lattice = [[rng.uniform(-1.0, 1.0) for _ in range(self.side)] for _ in range(self.side)]

    def at(self, x, y):
        fx, fy = x / self.cell, y / self.cell
        ix, iy = int(fx), int(fy)
        tx, ty = fx - ix, fy - iy
        tx = tx * tx * tx * (tx * (tx * 6 - 15) + 10)
        ty = ty * ty * ty * (ty * (ty * 6 - 15) + 10)
        a, b = self.lattice[iy][ix], self.lattice[iy][ix + 1]
        c, d = self.lattice[iy + 1][ix], self.lattice[iy + 1][ix + 1]
        return (a + (b - a) * tx) * (1 - ty) + (c + (d - c) * tx) * ty


class PeriodicNoise:
    """Seamless torus-wrapped value noise repeating every `period` pixels."""

    def __init__(self, seed, period, cells):
        rng = random.Random(seed)
        self.period = float(period)
        self.cells = int(cells)
        self.lattice = [[rng.uniform(0.0, 1.0) for _ in range(self.cells)] for _ in range(self.cells)]

    def at(self, x, y):
        fx = (x % self.period) / self.period * self.cells
        fy = (y % self.period) / self.period * self.cells
        ix = int(fx) % self.cells
        iy = int(fy) % self.cells
        ix1 = (ix + 1) % self.cells
        iy1 = (iy + 1) % self.cells
        tx = fx - math.floor(fx)
        ty = fy - math.floor(fy)
        tx = tx * tx * tx * (tx * (tx * 6 - 15) + 10)
        ty = ty * ty * ty * (ty * (ty * 6 - 15) + 10)
        a, b = self.lattice[iy][ix], self.lattice[iy][ix1]
        c, d = self.lattice[iy1][ix], self.lattice[iy1][ix1]
        return (a + (b - a) * tx) * (1 - ty) + (c + (d - c) * tx) * ty


def soft_noise(seed, coarse, fine):
    """Two octaves, the coarse one twice as strong; stays inside -1 .. 1."""
    low, high = ValueNoise(seed, coarse), ValueNoise(seed + 7919, fine)
    return lambda x, y: (2 * low.at(x, y) + high.at(x, y)) / 3.0


def smoothstep(t):
    t = min(1.0, max(0.0, t))
    return t * t * (3 - 2 * t)


def clamp_byte(v):
    return max(0, min(255, int(round(v))))


# ---------------------------------------------------------------- states
def vignette(clear, full, top, seed):
    edge = soft_noise(seed, 28, 14)
    grey = soft_noise(seed + 104729, 26, 12)
    cell = Image.new("RGBA", (SIZE, SIZE), FOG + (0,))
    px = cell.load()
    for y in range(SIZE):
        for x in range(SIZE):
            radius = math.hypot(x - CENTRE, y - CENTRE) + (WOBBLE * 2.2) * edge(x, y)
            # Ultra-soft atmospheric wash (no harsh circular ring around the border).
            alpha = clamp_byte(top * (0.22 + 0.78 * smoothstep((radius - clear) / (full - clear))))
            shift = grey(x, y)
            r = clamp_byte(FOG[0] + MOTTLE * shift)
            g = clamp_byte(FOG[1] + MOTTLE * shift)
            b = clamp_byte(FOG[2] + (MOTTLE + 5) * shift)
            px[x, y] = (r, g, b, alpha)
    return cell


def wisp_sheet(seed, min_alpha, max_alpha, contrast, tint_base):
    """Seamless 2x2 periodic domain-warped 3-octave fBm cloud/mist sheet."""
    wx = PeriodicNoise(seed + 1013, WISP_PERIOD, 3)
    wy = PeriodicNoise(seed + 2027, WISP_PERIOD, 3)
    n1 = PeriodicNoise(seed, WISP_PERIOD, 4)
    n2 = PeriodicNoise(seed + 3571, WISP_PERIOD, 8)
    n3 = PeriodicNoise(seed + 9973, WISP_PERIOD, 16)
    cell = Image.new("RGBA", (SIZE, SIZE), tint_base + (0,))
    px = cell.load()
    for y in range(SIZE):
        for x in range(SIZE):
            ux = x + (wx.at(x, y) - 0.5) * 14.0
            uy = y + (wy.at(x, y) - 0.5) * 14.0
            fbm = 0.56 * n1.at(ux, uy) + 0.30 * n2.at(ux, uy) + 0.14 * n3.at(ux, uy)
            shaped = smoothstep((fbm - 0.22) / 0.62) ** contrast
            alpha = clamp_byte(min_alpha + (max_alpha - min_alpha) * shaped)
            bright = (fbm - 0.5) * 28.0
            r = clamp_byte(tint_base[0] + bright)
            g = clamp_byte(tint_base[1] + bright)
            b = clamp_byte(tint_base[2] + bright * 1.15)
            px[x, y] = (r, g, b, alpha)
    return cell


def beam_cone_cell(seed=1721):
    """Volumetric flashlight scatter cone pointing NORTH (-y), for BLEND_ADD."""
    haze = soft_noise(seed, 16, 7)
    cell = Image.new("RGBA", (SIZE, SIZE), (240, 252, 248, 0))
    px = cell.load()
    for y in range(SIZE):
        for x in range(SIZE):
            dx = x - CENTRE
            dy = y - CENTRE
            dist = math.hypot(dx, dy)
            if dist > 58.0:
                continue
            # Forward coordinate along NORTH (0, -1).
            fwd = -dy
            side = abs(dx)
            # Soft ambient halo right at the player's lens/hand.
            core = math.exp(-(dist * dist) / (2.0 * 4.5 * 4.5)) * 0.55
            cone = 0.0
            if fwd > -3.0:
                t_dist = max(0.0, (fwd + 2.0) / 54.0)
                if t_dist < 1.0:
                    # Cone half-width expands smoothly from lens outward.
                    half_w = 3.2 + max(0.0, fwd) * 0.62
                    ang = math.exp(-((side / half_w) ** 2) * 1.65)
                    radial = (1.0 - smoothstep(t_dist)) ** 1.25
                    near_fade = smoothstep((fwd + 3.0) / 5.5)
                    cone = ang * radial * near_fade
            wisp = 0.88 + 0.12 * haze(x, y)
            intensity = min(1.0, max(core, cone) * wisp)
            alpha = clamp_byte(235 * intensity)
            # Brighter pale white-cyan core near lens, softer misty teal-white outward.
            r = clamp_byte(226 + 29 * intensity)
            g = clamp_byte(242 + 13 * intensity)
            b = clamp_byte(238 + 14 * intensity)
            px[x, y] = (r, g, b, alpha)
    return cell


def ambient_glow_cell(seed=1722):
    """Soft radial volumetric scatter glow for omnidirectional lights (BLEND_ADD)."""
    haze = soft_noise(seed, 18, 8)
    cell = Image.new("RGBA", (SIZE, SIZE), (255, 242, 220, 0))
    px = cell.load()
    for y in range(SIZE):
        for x in range(SIZE):
            dist = math.hypot(x - CENTRE, y - CENTRE)
            if dist > 42.0:
                continue
            falloff = (1.0 - smoothstep(dist / 40.0)) ** 1.4
            wisp = 0.90 + 0.10 * haze(x, y)
            alpha = clamp_byte(195 * falloff * wisp)
            px[x, y] = (252, 246, 236, alpha)
    return cell


def beam_cutout_dir(fx, fy):
    """Inverse alpha mask cutout for a single facing unit vector (fx, fy)."""
    cell = Image.new("RGBA", (SIZE, SIZE), (255, 255, 255, 0))
    px = cell.load()
    # Orthogonal right vector.
    rx, ry = -fy, fx
    for y in range(SIZE):
        for x in range(SIZE):
            dx = x - CENTRE
            dy = y - CENTRE
            dist = math.hypot(dx, dy)
            if dist > 40.0:
                continue
            fwd = dx * fx + dy * fy
            side = abs(dx * rx + dy * ry)
            # Gentle personal clearing right around the player, blending seamlessly into the cone.
            near = (1.0 - smoothstep((dist - 5.5) / 11.0)) * 0.62
            cone = 0.0
            if fwd > -4.0:
                t_dist = max(0.0, fwd / 35.0)
                if t_dist < 1.0:
                    half_w = 5.5 + max(0.0, fwd) * 0.58
                    ang = math.exp(-((side / half_w) ** 2) * 1.55)
                    radial = (1.0 - smoothstep((t_dist - 0.15) / 0.85)) ** 1.1
                    cone = ang * radial * smoothstep((fwd + 4.0) / 5.5)
            strength = min(1.0, 1.0 - (1.0 - near) * (1.0 - cone))
            # Max 210 (~82% fog clearing) so light still feels embedded in mist.
            alpha = clamp_byte(210 * strength)
            px[x, y] = (255, 255, 255, alpha)
    return cell


def radial_cutout_cell():
    """Inverse alpha mask cutout for omnidirectional lights (torches, lanterns, flares)."""
    cell = Image.new("RGBA", (SIZE, SIZE), (255, 255, 255, 0))
    px = cell.load()
    for y in range(SIZE):
        for x in range(SIZE):
            dist = math.hypot(x - CENTRE, y - CENTRE)
            if dist > 30.0:
                continue
            strength = 1.0 - smoothstep((dist - 8.0) / 20.0)
            alpha = clamp_byte(190 * strength)
            px[x, y] = (255, 255, 255, alpha)
    return cell


def new_states():
    """[(name, dirs, [cells])] in sheet order."""
    return [
        ("fog_view", 1, [vignette(8.0, 56.0, 120, 1713)]),
        ("mist_view", 1, [vignette(12.0, 62.0, 85, 1714)]),
        ("fog_wisp_a", 1, [wisp_sheet(1715, 58, 222, 1.05, (214, 218, 236))]),
        ("fog_wisp_b", 1, [wisp_sheet(1716, 38, 195, 1.18, (206, 214, 238))]),
        ("beam_cone", 1, [beam_cone_cell(1721)]),
        ("ambient_glow", 1, [ambient_glow_cell(1722)]),
        ("beam_cutout", 8, [beam_cutout_dir(fx, fy) for fx, fy in DMI_8_DIRS]),
        ("radial_cutout", 1, [radial_cutout_cell()]),
    ]


# ---------------------------------------------------------------- the sheet
def description(data):
    at = 8
    while at < len(data):
        length, kind = struct.unpack(">I4s", data[at:at + 8])
        body = data[at + 8:at + 8 + length]
        if kind == b"zTXt" and body.startswith(b"Description\0"):
            return zlib.decompress(body[len(b"Description\0") + 1:]).decode()
        at += 12 + length
    raise SystemExit("no DMI description")


def build():
    """The sheet's bytes: all frames laid out in a grid (max 8 columns)."""
    states = new_states()
    frames = []
    lines = ["# BEGIN DMI", "version = 4.0", f"\twidth = {SIZE}", f"\theight = {SIZE}"]
    for name, dirs, cells in states:
        frames.extend(cells)
        lines += [f'state = "{name}"', f"\tdirs = {dirs}", "\tframes = 1"]
    lines.append("# END DMI\n")
    cols = min(8, len(frames))
    rows = (len(frames) + cols - 1) // cols
    sheet = Image.new("RGBA", (cols * SIZE, rows * SIZE), (0, 0, 0, 0))
    for idx, cell in enumerate(frames):
        sheet.paste(cell, ((idx % cols) * SIZE, (idx // cols) * SIZE))
    plain = BytesIO()
    sheet.save(plain, "PNG", optimize=True)
    png = plain.getvalue()
    body = b"Description\0\0" + zlib.compress("\n".join(lines).encode(), 9)
    chunk = struct.pack(">I", len(body)) + b"zTXt" + body + struct.pack(">I", zlib.crc32(b"zTXt" + body) & 0xFFFFFFFF)
    return png[:33] + chunk + png[33:]  # after IHDR


def same_sheet(a, b):
    """Same description and pixels; the packed bytes differ between zlib and
    Pillow versions, so they are not compared."""
    if description(a) != description(b):
        return False
    x = Image.open(BytesIO(a)).convert("RGBA")
    y = Image.open(BytesIO(b)).convert("RGBA")
    return x.size == y.size and x.tobytes() == y.tobytes()


# ---------------------------------------------------------------- review sheet
def preview(data, path, zoom=2):
    """Key states side by side over a twilight street backdrop, enlarged bilinearly."""
    states = new_states()
    shown = [
        ("fog_view", states[0][2][0]),
        ("mist_view", states[1][2][0]),
        ("fog_wisp_a", states[2][2][0]),
        ("fog_wisp_b", states[3][2][0]),
        ("beam_cone", states[4][2][0]),
        ("beam_cutout_E", states[6][2][2]),
    ]
    side, gap = SIZE * zoom, 8
    out = Image.new("RGBA", (len(shown) * side + (len(shown) + 1) * gap, side + 2 * gap), (20, 20, 26, 255))
    tile = 3.2 * zoom
    ground = Image.new("RGBA", (side, side))
    px = ground.load()
    for y in range(side):
        for x in range(side):
            px[x, y] = (64, 68, 78, 255) if (int(x / tile) + int(y / tile)) % 2 else (52, 56, 66, 255)
    for at, (_, cell) in enumerate(shown):
        scaled = cell.resize((side, side), Image.BILINEAR)
        view = ground.copy()
        view.alpha_composite(scaled)
        out.paste(view, (gap + at * (side + gap), gap))
    Path(path).parent.mkdir(parents=True, exist_ok=True)
    out.save(path)


def main():
    have = SHEET.read_bytes() if SHEET.exists() else None
    data = build()
    current = have is not None and same_sheet(have, data)
    if "--check" in sys.argv:
        if not current:
            print("stale: icons/effects/weather_fog.dmi")
            return 1
        print("weather fog states are current")
        return 0
    if not current:
        SHEET.write_bytes(data)
        print(f"wrote {SHEET.relative_to(ROOT)} ({len(data)} bytes)")
    else:
        print("weather fog states are current")
    if "--preview" in sys.argv:
        path = sys.argv[sys.argv.index("--preview") + 1]
        preview(SHEET.read_bytes(), path)
        print(f"wrote {path}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
