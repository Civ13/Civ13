"""The open-sea backdrop: one large seamless water picture, with shimmer frames.

For the free-rotation sea view (plan section 6,
code/modules/naval/sea_free_heading.dm). The deep-sea turf sprite repeats every
32 px, and a turned view shows that repeat as a grid lined up with north. This
picture repeats only every SIZE px (wider than any view) and is laid at any
angle, so it is built to have no grid, no straight lines and no preferred
direction:

- the light net is drawn between points scattered evenly but without a lattice
  (dart throwing on a wrapped square), not a jittered grid;
- every noise field is filtered in the frequency domain with a round filter,
  so it wraps exactly at SIZE and looks the same turned any way;
- the points stand wider apart in some places and closer in others, and the
  net is bent a little by two of those fields, which rounds the cells;
- the lines swell into bright stars where three cells meet and thin out or
  break in calmer water, as in the `seadeep` turf sprite.

The shimmer has no drift. Over one loop each point goes once round a small
circle of its own, each bend goes once round a small ellipse of its own and the
glints brighten and dim where they are; every one of them is back where it
started on the last frame, and none of them shares a direction.

Colours are the six of the `seadeep` state in icons/turf/beach.dmi and no
others, so it sits beside the existing shallows and coasts.

    python3 tests/sprites/create_sea_backdrop.py OUT_DIR [SIZE] [FRAMES]

Writes OUT_DIR/sea_backdrop-0.png .. -(FRAMES-1).png and sea_backdrop-sheet.png
(the top-left 256 px of every frame, side by side).
"""
import sys
from pathlib import Path

import numpy as np
from PIL import Image

BASE = (66, 132, 181)
DEEP_SPECKLE = (74, 140, 189)
MID = (99, 156, 197)
LIGHT = (140, 181, 214)
CREST = (165, 197, 222)
GLINT = (173, 197, 222)

SEED = 1713
GAP = 10.0          # px: closest two points may be on average; cells come out about 12 px wide
GAP_RANGE = 0.22    # the gap is this much wider in some places and narrower in others
REACH = 4           # buckets searched each way for the three nearest points
ORBIT = 0.9         # px: radius of each point's own circle
BEND_FINE = 1.3     # px: rounds the cell walls (std of the offset)
BEND_BROAD = 3.5    # px: leans whole neighbourhoods of cells a little
BEND_SWAY = 0.55    # px: how far the fine bend moves over the loop
CALM_SWAY = 0.16    # how much the glints brighten and dim over the loop


def round_noise(size, wavelength, rng, spread=0.35):
    """A field of bumps about `wavelength` px across: wraps at size, same in every direction, mean 0, std 1."""
    f = np.fft.fftfreq(size) * size
    k = np.hypot(f[:, None], f[None, :])
    k0 = size / wavelength
    ring = np.exp(-0.5 * ((k - k0) / (spread * k0)) ** 2)
    ring[0, 0] = 0
    field = np.fft.ifft2(np.fft.fft2(rng.standard_normal((size, size))) * ring).real
    std = field.std()
    # A square too small to hold any bump leaves nothing: a flat field, not NaN.
    return (field / std if std > 0 else np.zeros_like(field)).astype(np.float32)


def scatter(size, rng):
    """Points on the wrapped square, no two closer than the local gap, with no lattice; and the bucket grid that finds them."""
    room = np.clip(round_noise(size, min(150.0, size / 3), rng), -1.6, 1.6) / 1.6
    gaps = GAP * (1 + GAP_RANGE * room)
    buckets = int(np.ceil(size * np.sqrt(2) / (GAP * (1 - GAP_RANGE))))  # bucket diagonal <= smallest gap: one point each at most
    step = size / buckets
    index = np.full((buckets, buckets), -1, np.int64)
    pts = []
    # Each wrapped bucket once: on a small square the offsets wrap onto the same buckets.
    near = sorted({(oy % buckets, ox % buckets) for oy in range(-3, 4) for ox in range(-3, 4)})
    misses = 0
    half = size / 2
    while misses < 40 * buckets:  # stop when the square is as good as full
        for x, y in rng.random((4096, 2)) * size:
            bx, by = int(x / step), int(y / step)
            gap = gaps[int(y), int(x)]
            ok = True
            for oy, ox in near:
                j = index[(by + oy) % buckets, (bx + ox) % buckets]
                if j >= 0:
                    dx = (pts[j][0] - x + half) % size - half
                    dy = (pts[j][1] - y + half) % size - half
                    if dx * dx + dy * dy < gap * gap:
                        ok = False
                        break
            if ok:
                index[by, bx] = len(pts)
                pts.append((x, y))
                misses = 0
            else:
                misses += 1
    return np.array(pts, np.float32), index, step


def three_nearest(size, pts, index, step, xs, ys):
    """Distances from every pixel to its three nearest points, measured round the wrap."""
    buckets = index.shape[0]
    bx = np.floor(xs / step).astype(np.int64)
    by = np.floor(ys / step).astype(np.int64)
    # A dummy far point stands in for empty buckets.
    px = np.append(pts[:, 0], np.float32(1e6))
    py = np.append(pts[:, 1], np.float32(1e6))
    half = np.float32(size / 2)
    f1 = np.full(xs.shape, 1e6, np.float32)
    f2 = f1.copy()
    f3 = f1.copy()
    # Each wrapped bucket once, so one point never fills f1, f2 and f3 on a small square;
    # with fewer than three points the missing distances stay at the far dummy.
    for oy, ox in sorted({(oy % buckets, ox % buckets) for oy in range(-REACH, REACH + 1) for ox in range(-REACH, REACH + 1)}):
        j = index[(by + oy) % buckets, (bx + ox) % buckets]
        dx = (px[j] - xs + half) % size - half
        dy = (py[j] - ys + half) % size - half
        d = np.sqrt(dx * dx + dy * dy)
        d = np.where(j < 0, np.float32(1e6), d)
        lo = np.minimum(f1, d)
        d = np.maximum(f1, d)
        f1 = lo
        lo = np.minimum(f2, d)
        d = np.maximum(f2, d)
        f2 = lo
        f3 = np.minimum(f3, d)
    return f1, f2, f3


class Sea:
    def __init__(self, size):
        rng = np.random.default_rng(SEED)
        self.size = size
        self.pts, self.index, self.step = scatter(size, rng)
        self.phase = rng.random(len(self.pts)).astype(np.float32) * 2 * np.pi
        # Half the points go round one way and half the other, so there is no shared spin either.
        self.spin = np.where(rng.random(len(self.pts)) < 0.5, -1, 1).astype(np.float32)
        ys, xs = np.mgrid[0:size, 0:size].astype(np.float32)
        broad = min(170.0, size / 3)
        self.xs = xs + BEND_BROAD * round_noise(size, broad, rng) + BEND_FINE * round_noise(size, 18, rng)
        self.ys = ys + BEND_BROAD * round_noise(size, broad, rng) + BEND_FINE * round_noise(size, 18, rng)
        self.sway = [round_noise(size, 48, rng) for _ in range(4)]
        # Calm and lively water: patches of many sizes, so no one scale gives the repeat away.
        calm = round_noise(size, min(210.0, size / 2.5), rng) + 0.7 * round_noise(size, 74, rng)
        spread = calm.std()
        self.calm = calm / spread if spread > 0 else calm
        self.twinkle = [round_noise(size, 34, rng) for _ in range(2)]
        self.fleck = round_noise(size, 7.5, rng, spread=0.45)

    def frame(self, k, frames):
        size = self.size
        t = np.float32(2 * np.pi * k / frames)
        c, s = np.cos(t), np.sin(t)
        pts = self.pts.copy()
        pts[:, 0] += ORBIT * np.cos(self.phase + self.spin * t)
        pts[:, 1] += ORBIT * np.sin(self.phase + self.spin * t)
        xs = (self.xs + BEND_SWAY * (self.sway[0] * c + self.sway[1] * s)) % size
        ys = (self.ys + BEND_SWAY * (self.sway[2] * c + self.sway[3] * s)) % size
        f1, f2, f3 = three_nearest(size, pts, self.index, self.step, xs, ys)
        wall = f2 - f1    # 0 on the line between two cells
        corner = f3 - f1  # 0 where three cells meet
        lively = 1 + 0.34 * self.calm + CALM_SWAY * (self.twinkle[0] * c + self.twinkle[1] * s)
        lively = np.clip(lively, 0.45, 1.8)
        # 1 on a wall, falling off to the side; up to twice that in a corner, which draws the star.
        glow = np.exp(-wall / (1.5 * lively)) * (1 + np.exp(-corner / (3.2 * lively))) * (0.62 + 0.38 * lively)
        img = np.empty((size, size, 3), np.uint8)
        img[:] = BASE
        img[(self.fleck > 1.0) & (wall > 3.5)] = DEEP_SPECKLE
        img[(glow > 0.40) | (wall < 1.15)] = MID  # every wall keeps a thin line, even in the calmest water
        img[(glow > 0.62) | ((wall < 1.15) & (lively > 0.72))] = LIGHT
        img[glow > 1.02] = CREST
        img[(glow > 1.45) & (self.fleck > 0)] = GLINT
        return Image.fromarray(img, 'RGB')


def main():
    out = Path(sys.argv[1])
    size = int(sys.argv[2]) if len(sys.argv) > 2 else 1024
    frames = int(sys.argv[3]) if len(sys.argv) > 3 else 8
    out.mkdir(parents=True, exist_ok=True)
    sea = Sea(size)
    for old in out.glob('sea_backdrop-[0-9]*.png'):
        if int(old.stem.split('-')[1]) >= frames:
            old.unlink()
    tile = min(size, 256)
    sheet = Image.new('RGB', (tile * frames, tile))
    for k in range(frames):
        img = sea.frame(k, frames)
        img.save(out / f'sea_backdrop-{k}.png')
        sheet.paste(img.crop((0, 0, tile, tile)), (k * tile, 0))
    sheet.save(out / 'sea_backdrop-sheet.png')


if __name__ == '__main__':
    main()
