"""PROTOTYPE art (Opus draft, Val 2026-12-15; Fable remakes it): the open-sea backdrop.

One large seamless water picture for the free-rotation sea view (plan section 6,
code/modules/naval/sea_free_heading.dm). The deep-sea turf sprite repeats every
32 px, and a turned view shows that repeat as a grid lined up with north. This
texture repeats only every SIZE px (wider than any view), has no straight lines
or preferred direction, and shimmers by each caustic cell wobbling on a small
circle of its own, so nothing drifts any way.

Colours are the six of the `seadeep` state in icons/turf/beach.dmi, so it sits
beside the existing shallows and coasts.

    python3 tests/sprites/create_sea_backdrop.py OUT_DIR [SIZE] [FRAMES]

Writes OUT_DIR/sea_backdrop-0.png .. -(FRAMES-1).png and sea_backdrop-sheet.png.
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


def worley_edges(size, cells, offsets, xs, ys):
    """F2 - F1 distance to a jittered grid of points that wraps at size: small on the cell borders."""
    step = size / cells
    gx = np.floor(xs / step).astype(int)
    gy = np.floor(ys / step).astype(int)
    f1 = np.full((size, size), 1e9, np.float32)
    f2 = np.full((size, size), 1e9, np.float32)
    for oy in (-1, 0, 1):
        for ox in (-1, 0, 1):
            cx = gx + ox
            cy = gy + oy
            wx = cx % cells
            wy = cy % cells
            px = (cx + offsets[wy, wx, 0]) * step
            py = (cy + offsets[wy, wx, 1]) * step
            d = np.hypot(xs - px, ys - py)
            closer = d < f1
            f2 = np.where(closer, f1, np.minimum(f2, d))
            f1 = np.where(closer, d, f1)
    return f2 - f1


def smooth_noise(size, cells, rng):
    """Low-frequency value noise that wraps at size, 0..1, for patches of slightly darker water."""
    grid = rng.random((cells, cells)).astype(np.float32)
    ys, xs = np.mgrid[0:size, 0:size].astype(np.float32) * cells / size
    x0 = np.floor(xs).astype(int)
    y0 = np.floor(ys).astype(int)
    fx = xs - x0
    fy = ys - y0
    fx = fx * fx * (3 - 2 * fx)
    fy = fy * fy * (3 - 2 * fy)
    a = grid[y0 % cells, x0 % cells]
    b = grid[y0 % cells, (x0 + 1) % cells]
    c = grid[(y0 + 1) % cells, x0 % cells]
    d = grid[(y0 + 1) % cells, (x0 + 1) % cells]
    return (a * (1 - fx) + b * fx) * (1 - fy) + (c * (1 - fx) + d * fx) * fy


def frame(size, cells, base_offsets, phases, radius, k, frames, patches, speckle, xs, ys):
    angle = 2 * np.pi * k / frames
    off = base_offsets.copy()
    # Every point wobbles on its own little circle: no net drift, no shared direction.
    off[..., 0] += radius * np.cos(phases + angle)
    off[..., 1] += radius * np.sin(phases + angle)
    edge = worley_edges(size, cells, off, xs, ys)
    img = np.zeros((size, size, 3), np.uint8)
    img[:] = BASE
    img[(patches > 0.62) & speckle] = DEEP_SPECKLE
    # Thicker veins where the water is lighter, thinner where it is darker, so the net is uneven.
    width = 0.75 + 0.5 * (1 - patches)
    img[edge < width * 2.2] = MID
    img[edge < width * 1.3] = LIGHT
    img[edge < width * 0.6] = CREST
    img[(edge < width * 0.3) & speckle] = GLINT
    return Image.fromarray(img, 'RGB')


def main():
    out = Path(sys.argv[1])
    size = int(sys.argv[2]) if len(sys.argv) > 2 else 1024
    frames = int(sys.argv[3]) if len(sys.argv) > 3 else 8
    out.mkdir(parents=True, exist_ok=True)
    rng = np.random.default_rng(1713)
    cells = max(8, round(size / 11))  # cells about 11 px across, as in the turf sprite
    base_offsets = rng.random((cells, cells, 2)).astype(np.float32) * 0.8 + 0.1
    phases = rng.random((cells, cells)).astype(np.float32) * 2 * np.pi
    patches = smooth_noise(size, max(4, size // 128), rng)
    speckle = rng.random((size, size)) < 0.08
    radius = 0.06  # of a cell: about 0.7 px
    # Wavy cell borders: the sample point is pushed about by two smooth noise fields.
    ys, xs = np.mgrid[0:size, 0:size].astype(np.float32)
    warp = 3.0
    xs = xs + warp * (smooth_noise(size, cells // 3, rng) - 0.5) * 2
    ys = ys + warp * (smooth_noise(size, cells // 3, rng) - 0.5) * 2
    for old in out.glob('sea_backdrop-[0-9]*.png'):
        if int(old.stem.split('-')[1]) >= frames:
            old.unlink()
    sheet = Image.new('RGB', (min(size, 256) * frames, min(size, 256)))
    for k in range(frames):
        img = frame(size, cells, base_offsets, phases, radius, k, frames, patches, speckle, xs, ys)
        img.save(out / f'sea_backdrop-{k}.png')
        sheet.paste(img.crop((0, 0, min(size, 256), min(size, 256))), (k * min(size, 256), 0))
    sheet.save(out / 'sea_backdrop-sheet.png')


if __name__ == '__main__':
    main()
