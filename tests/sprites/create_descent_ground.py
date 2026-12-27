#!/usr/bin/env python3
"""The ground a landing party comes down on, as it looks from above (code/modules/landing_party/descent_view.dm).

    icons/landing/landing_party_ground.dmi   the whole map, four pixels a tile, lit from the northwest. Each point is
                                             raised for its height as the 2.5D view raises it, so that the real map
                                             lies under the picture when it fades out
    icons/landing/landing_party_slopes.dmi   one pixel a tile: how good a lander's landing would be with its middle there

Both are read from maps/landing_party/landing_party.dmm and its heights file. Run it again after the map changes.

    python3 tests/sprites/create_descent_ground.py                     write both
    python3 tests/sprites/create_descent_ground.py --check             exit 1 if one is stale
    python3 tests/sprites/create_descent_ground.py --preview out.png   both beside each other
"""
import re
import sys
from pathlib import Path

import numpy as np
from PIL import Image

sys.path.insert(0, str(Path(__file__).resolve().parent))
from create_lander_gear import dmi, same  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT))
from scripts.terrain_heights import LEVEL_OF  # noqa: E402
from tools.procedural_maps.source_audit import parse_classic  # noqa: E402

OUT = ROOT / "icons" / "landing"
MAP = ROOT / "maps" / "landing_party" / "landing_party.dmm"
SIZE = 320
TILE = 4            # DESCENT_TILE in descent_view.dm
PAD = 48            # DESCENT_PAD: tiles of made-up ground round the map
RISE = 12 / .625 * TILE / 32  # picture pixels a level of height raises the ground (TILT_HILL, TILT_SQUASH)
REACH = 2           # tiles from the middle of a landed Kettle to its corners
LEVEL_GOOD, LEVEL_POOR = 1, 2  # DESCENT_SLOPE_GOOD, DESCENT_SLOPE_POOR in descent.dm
GOOD, POOR, BAD = (64, 138, 130), (190, 136, 62), (112, 52, 40)
GRIT = (150, 128, 104)
COLOURS = {  # turf: how it looks from the air, which its tint in barren_world.dm gives it on foot too, or its own colour
    "/turf/floor/dirt/dust/regolith": (201, 138, 98), "/turf/floor/dirt/dust/regolith/dark": (165, 112, 84),
    "/turf/floor/dirt/dust/regolith/dune": (214, 160, 112), "/turf/floor/dirt/dust/regolith/crater": (143, 92, 69),
    "/turf/floor/dirt/dust/regolith/crater/channel": (128, 84, 66),
}
ICE, RIDGE = (206, 214, 218), (150, 84, 53)


def ground():
    """-> (a colour for each tile, its height, whether something dense stands there), rows from the south."""
    text = MAP.read_text(encoding="utf-8")
    _, layout, _ = parse_classic(text, (1,))
    colour = np.zeros((SIZE, SIZE, 3), np.float32)
    dense = np.zeros((SIZE, SIZE), bool)
    rock = np.zeros((SIZE, SIZE), bool)
    for (x, y, _), recipe in layout.items():
        turf = re.search(r"/turf/[\w/]+", recipe).group(0)
        if turf in COLOURS:
            colour[y - 1, x - 1] = np.array(COLOURS[turf]) * GRIT / 170
        else:
            colour[y - 1, x - 1] = ICE if "ice" in turf else RIDGE
        rock[y - 1, x - 1] = "/obj/structure/wild/rock" in recipe
        dense[y - 1, x - 1] = "/obj/structure/wild/rock/basalt" in recipe
    file = ROOT / re.search(r'terrain_height_file = "([^"]+)"', text).group(1)
    rows = [line for line in file.read_text(encoding="ascii").splitlines() if len(line) == SIZE]
    level = np.array([[LEVEL_OF[c] for c in row] for row in rows[::-1]], np.float32)
    return colour, level, dense, rock


def noise(shape, step, seed):
    """Smooth noise from -1 to 1 with a wave of step pixels."""
    rng = np.random.default_rng(seed)
    small = rng.random((shape[0] // step + 3, shape[1] // step + 3)) * 255
    big = Image.fromarray(small.astype(np.uint8)).resize(((shape[1] // step + 3) * step, (shape[0] // step + 3) * step), Image.BICUBIC)
    return np.asarray(big, np.float32)[:shape[0], :shape[1]] / 127.5 - 1


def smooth(a, radius):
    """a, blurred, in floats: a picture of whole numbers would leave a step at each of them for the light to show."""
    reach = int(radius * 3)
    weight = np.exp(-np.arange(-reach, reach + 1) ** 2 / (2 * radius * radius)).astype(np.float32)
    weight /= weight.sum()
    for axis in (0, 1):
        wide = np.pad(a, [(reach, reach) if k == axis else (0, 0) for k in (0, 1)], "edge")
        a = sum(w * wide[(slice(None),) * axis + (slice(k, k + a.shape[axis]),)] for k, w in enumerate(weight))
    return a


def view():
    """The picture of the ground from above."""
    colour, level, dense, rock = ground()
    colour[dense] = RIDGE
    # Past the edge the ground goes on as a mirror image, but north of the ice there is only more ice.
    grown = lambda a: np.pad(np.pad(a, ((0, PAD), (0, 0)), "edge"), ((PAD, 0), (PAD, PAD)), "reflect")
    grow = lambda a: np.repeat(np.repeat(a, TILE, 0), TILE, 1)
    wide = (SIZE + PAD * 2) * TILE
    tall = smooth(grow(grown(level)), 6)
    tint = np.stack([smooth(grow(grown(colour[..., c])), 1.6) for c in range(3)], -1)
    east, north = np.gradient(tall, axis=1), np.gradient(tall, axis=0)
    light = 1 + np.clip((north - east) * 1.1, -.42, .34)          # lit from the northwest: a slope down that way is bright
    grain = noise((wide, wide), 5, 1) * .04 + noise((wide, wide), 14, 2) * .05 + noise((wide, wide), 60, 3) * .06
    crag = smooth(grow(grown(dense.astype(np.float32))), 1.2)  # ridges are broken rock, not even ground
    grain += crag * noise((wide, wide), 7, 4) * .3
    tint *= (light + grain)[..., None]
    rng = np.random.default_rng(5)
    for y, x in np.argwhere(rock & ~dense):                       # a boulder and its shadow, not quite on its tile's middle
        r, c = (y + PAD) * TILE + rng.integers(0, 3), (x + PAD) * TILE + rng.integers(0, 3)
        tint[r - 1:r + 1, c:c + 3] *= .72
        tint[r:r + 2, c:c + 2] = np.array((122, 92, 76)) * rng.uniform(.8, 1)
    out = np.zeros((wide, wide, 3), np.float32)
    columns = np.arange(wide)
    rise = np.rint(tall * RISE).astype(int)
    for row in range(wide - 1, -1, -1):                           # from the far side, so what is nearer covers it
        for fill in range(0, -10, -1):
            out[np.clip(row + rise[row] + fill, 0, wide - 1), columns] = tint[row]
    away = np.minimum(columns, wide - 1 - columns) / (PAD * TILE)
    alpha = np.clip(np.minimum(away[:, None], away[None, :]) * 1.6, 0, 1)
    image = Image.fromarray(np.clip(out[::-1], 0, 255).astype(np.uint8)).quantize(64, method=Image.MEDIANCUT, dither=Image.NONE).convert("RGB")
    image.putalpha(Image.fromarray((np.rint(alpha[::-1] * 32) * 255 / 32).astype(np.uint8)))
    return image


def slopes():
    """A pixel a tile: a landing there is good, poor or bad."""
    _, level, dense, _ = ground()
    high, low, blocked = level.copy(), level.copy(), dense.copy()
    for dy in range(-REACH, REACH + 1):
        for dx in range(-REACH, REACH + 1):
            moved = np.roll(level, (dy, dx), (0, 1))
            high, low = np.maximum(high, moved), np.minimum(low, moved)
            blocked |= np.roll(dense, (dy, dx), (0, 1))
    span = high - low
    out = np.empty((SIZE, SIZE, 3), np.uint8)
    out[:] = GOOD
    out[span > LEVEL_GOOD] = POOR
    out[(span > LEVEL_POOR) | blocked] = BAD
    for edge in (np.s_[:REACH], np.s_[-REACH:], np.s_[:, :REACH], np.s_[:, -REACH:]):
        out[edge] = BAD
    shade = 1 + (level - level.min()) / max(1, level.max() - level.min()) * .3 - .15
    image = Image.fromarray(np.clip(out * shade[..., None], 0, 255).astype(np.uint8)[::-1]).convert("RGBA")
    return image, [round(float((out == c).all(-1).mean()), 3) for c in (GOOD, POOR, BAD)]


def main():
    picture = view()
    chart, shares = slopes()
    if "--preview" in sys.argv:
        sheet = Image.new("RGBA", (picture.width + 960, picture.height), (30, 30, 34, 255))
        sheet.alpha_composite(picture)
        sheet.alpha_composite(chart.resize((960, 960), Image.NEAREST), (picture.width, 0))
        sheet.save(sys.argv[sys.argv.index("--preview") + 1])
        print("good, poor and bad ground:", shares)
        return 0
    good = True
    OUT.mkdir(exist_ok=True)
    for name, image in (("landing_party_ground.dmi", picture), ("landing_party_slopes.dmi", chart)):
        data = dmi(image.size, [("", [image])])
        if "--check" not in sys.argv:
            (OUT / name).write_bytes(data)
            print(name, image.size, len(data))
        elif not same(OUT / name, data):
            print("stale:", name)
            good = False
    return 0 if good else 1


if __name__ == "__main__":
    sys.exit(main())
