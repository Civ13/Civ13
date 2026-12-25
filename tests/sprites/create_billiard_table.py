#!/usr/bin/env python3
"""Put together the pieces of a billiard table for every way it can go on beside a tile.

The six pieces drawn as "billard" in modern_structures.dmi are a table of three tiles by two. icons/obj/billiard_table.dmi
has "billiard0" to "billiard15": the number adds up the sides on which the table goes on (north 1, south 2, east 4, west 8).

  python3 tests/sprites/create_billiard_table.py            write it
  python3 tests/sprites/create_billiard_table.py --check    compare with it
"""
import argparse
import sys

from PIL import Image

from create_concert import dmi_bytes
from create_solid_models import ROOT
from dmi_compare import same_dmi

SHEET = ROOT / "icons/obj/billiard_table.dmi"
NORTH, SOUTH, EAST, WEST = 1, 2, 4, 8
#: the direction each piece is drawn as, by row and column of the table
PIECES = {("top", "left"): 4, ("top", "middle"): 1, ("top", "right"): 10, ("foot", "left"): 2, ("foot", "middle"): 6, ("foot", "right"): 8}
RAIL = 9  # rows from the top that hold the far rail and its pockets
PLAIN = 13  # rows of a foot piece over its near rail


def load():
    """The six pieces, each a whole tile."""
    sheet = Image.open(ROOT / "icons/obj/modern_structures.dmi")
    first = 0
    for state in sheet.info["Description"].split('state = "')[1:]:
        dirs, frames = (int(state.split(f"{key} = ")[1].split()[0]) for key in ("dirs", "frames"))
        if state.startswith('billard"'):
            break
        first += dirs * frames
    order = (SOUTH, NORTH, EAST, WEST, SOUTH | EAST, SOUTH | WEST)
    across, pictures = sheet.width // 32, {}
    for where, way in PIECES.items():
        y, x = divmod(first + order.index(way), across)
        pictures[where] = sheet.convert("RGBA").crop((x * 32, y * 32, x * 32 + 32, y * 32 + 32))
    return pictures


def piece(pictures, row, sides):
    """One row of the table's pieces for a tile, whole or half of each end."""
    if not sides & (EAST | WEST):
        whole = pictures[row, "left"].copy()
        whole.paste(pictures[row, "right"].crop((16, 0, 32, 32)), (16, 0))
        return whole
    return pictures[row, "left" if not sides & WEST else "right" if not sides & EAST else "middle"].copy()


def tile(pictures, sides):
    top, foot = piece(pictures, "top", sides), piece(pictures, "foot", sides)
    if not sides & SOUTH:
        if not sides & NORTH:
            foot.paste(top.crop((0, 0, 32, RAIL)), (0, 0))
        return foot
    if sides & NORTH:
        top.paste(foot.crop((0, 0, 32, PLAIN)), (0, 0))
    return top


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--check", action="store_true", help="only compare with the sheet")
    args = parser.parse_args()
    pictures = load()
    drawn = dmi_bytes(32, 32, [(f"billiard{sides}", 1, [tile(pictures, sides)]) for sides in range(16)])
    if not args.check:
        SHEET.write_bytes(drawn)
    elif not same_dmi(SHEET, drawn):
        sys.exit(f"{SHEET.name} is out of date: run tests/sprites/create_billiard_table.py")


if __name__ == "__main__":
    main()
