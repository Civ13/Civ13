"""Write icons/effects/sun_wall_shadow.dmi, the pieces wall shadows are built from.

A wall shadow is an 8x8 grid of 4-pixel cells on one tile. The game covers a
shadow with rectangles from this sheet (code/modules/1713/sun_wall_shadows.dm),
so it never has to make an icon, and wait for the disk, while the world runs.

One 32x32 state per rectangle, resting on the bottom edge: "x-width-height",
in cells, x counted from the left starting at 1. The game lifts it with pixel_y.

Run from the repository root: python3 tests/sprites/create_sun_wall_shadow.py
"""
import math
from pathlib import Path

from PIL import Image
from PIL.PngImagePlugin import PngInfo

ROOT = Path(__file__).resolve().parents[2]
OUTPUT = ROOT / "icons/effects/sun_wall_shadow.dmi"
CELLS = 8
TILE = 32
CELL = TILE // CELLS
SHADE = (0, 0, 0, 0x55)


def states():
    return [(x, width, height)
            for x in range(1, CELLS + 1)
            for width in range(1, CELLS - x + 2)
            for height in range(1, CELLS + 1)]


def draw():
    """The sheet and its DMI description."""
    pieces = states()
    columns = math.ceil(math.sqrt(len(pieces)))
    sheet = Image.new("RGBA", (columns * TILE, math.ceil(len(pieces) / columns) * TILE))
    lines = ["# BEGIN DMI", "version = 4.0", f"\twidth = {TILE}", f"\theight = {TILE}"]
    for index, (x, width, height) in enumerate(pieces):
        left = index % columns * TILE + (x - 1) * CELL
        bottom = (index // columns + 1) * TILE
        sheet.paste(SHADE, (left, bottom - height * CELL, left + width * CELL, bottom))
        lines += [f'state = "{x}-{width}-{height}"', "\tdirs = 1", "\tframes = 1"]
    lines += ["# END DMI", ""]
    return sheet, "\n".join(lines)


def main():
    sheet, description = draw()
    info = PngInfo()
    info.add_text("Description", description, zip=True)
    sheet.save(OUTPUT, "PNG", pnginfo=info, optimize=True)
    print(f"{OUTPUT.relative_to(ROOT)}: {len(states())} states, {OUTPUT.stat().st_size} bytes")


if __name__ == "__main__":
    main()
