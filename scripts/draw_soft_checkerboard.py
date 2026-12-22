#!/usr/bin/env python3
"""Draw the marble checkerboard in two close greys, and the pink marble floor in one shade.

    python3 scripts/draw_soft_checkerboard.py --repo-root . [--check] [--preview out.png]

High-contrast checks can set off migraines, so this floor is drawn to be easy
to look at: the two greys are close in brightness, each square is half a tile
wide, and there are no bright or dark joints between them.

CONTRAST is how far apart the greys are, as Michelson contrast of their relative
luminance: (light - dark) / (light + dark). Both checkerboard states
in icons/turf/floors.dmi and their wiki pictures are rewritten; the reverse
state is the same floor moved along by one square.

The pink floor has no squares at all: both of its states are one plain pink, so
it stays comfortable in a room of any size.
"""
import argparse
from pathlib import Path

from PIL import Image

from draw_floor_refresh import FLOORS, TILE, Sheet

CONTRAST = 0.08
MEAN_LUMINANCE = 0.40
SQUARE = TILE // 2
WARMTH = (2, 0, -4)  # a little warmer than neutral grey, like the stock marble
STATES = {"marble_checkerboard": 0, "marble_checkerboard_reverse": 1}
PINK = (206, 182, 189)
PINK_STATES = ("pink_marble_checkerboard", "pink_marble_checkerboard_reverse")
WIKI = Path("wiki/src/images")
# The reverse pink state is only for older maps, so the wiki does not show it.
WIKI_NAMES = {
    "marble_checkerboard": "floor_marble_checkerboard.png",
    "marble_checkerboard_reverse": "floor_marble_checkerboard_reverse.png",
    "pink_marble_checkerboard": "floor_plain_pink_marble.png",
}
# Faint veins, one short run in each square, drawn one step off its grey.
VEINS = ((3, 11), (4, 10), (5, 10), (6, 9), (7, 8), (8, 8), (9, 7), (10, 6))


def grey(luminance):
    value = 12.92 * luminance if luminance <= 0.0031308 else 1.055 * luminance ** (1 / 2.4) - 0.055
    return tuple(round(value * 255) + shift for shift in WARMTH)


def checkerboard(parity):
    tones = (grey(MEAN_LUMINANCE * (1 - CONTRAST)), grey(MEAN_LUMINANCE * (1 + CONTRAST)))
    tile = Image.new("RGBA", (TILE, TILE))
    for index in range(4):
        column, row = index % 2, index // 2
        light = (column + row + parity) % 2
        left, top = column * SQUARE, row * SQUARE
        tile.paste(tones[light] + (255,), (left, top, left + SQUARE, top + SQUARE))
        # The vein leans towards the other grey, so it never adds contrast.
        vein = tuple(c + (-2 if light else 2) for c in tones[light]) + (255,)
        for x, y in VEINS:
            tile.putpixel((left + (y if row else x), top + (x if row else y)), vein)
    return tile


def drawn():
    art = {state: checkerboard(parity) for state, parity in STATES.items()}
    art.update({state: Image.new("RGBA", (TILE, TILE), PINK + (255,)) for state in PINK_STATES})
    return art


def preview(path, across=5, down=3, scale=2):
    tile = checkerboard(0)
    board = Image.new("RGB", (across * TILE, down * TILE))
    for y in range(down):
        for x in range(across):
            board.paste(tile.convert("RGB"), (x * TILE, y * TILE))
    board.resize((board.width * scale, board.height * scale), Image.Resampling.NEAREST).save(path)


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--repo-root", type=Path, required=True)
    parser.add_argument("--preview", type=Path, help="Only write a picture of the floor")
    parser.add_argument("--check", action="store_true", help="Check the sheet and wiki pictures match")
    args = parser.parse_args()
    if args.preview:
        preview(args.preview)
        return
    sheet = Sheet(args.repo_root / FLOORS)
    for state, tile in drawn().items():
        picture = args.repo_root / WIKI / WIKI_NAMES[state] if state in WIKI_NAMES else None
        if args.check:
            assert sheet.get(state).tobytes() == tile.tobytes(), f"{state} is stale"
            if picture:
                with Image.open(picture) as image:
                    assert image.convert("RGBA").tobytes() == tile.tobytes(), f"{picture} is stale"
        else:
            sheet.put(state, tile)
            if picture:
                tile.convert("RGB").save(picture)
    if not args.check:
        (args.repo_root / FLOORS).write_bytes(sheet.encode())
    print("soft checkerboard " + ("matches" if args.check else "drawn"))


if __name__ == "__main__":
    main()
