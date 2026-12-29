#!/usr/bin/env python3
"""Draw icons/obj/space_payloads.dmi: the satellites as they are built and loaded, folded for launch, the survey probes and the orbital battery's shell.

sat_weather sat_comms sat_nav sat_data sat_survey sat_spy     /obj/item/satellite (satellites.dm, satellite_data.dm)
probe probe_advanced                                          /obj/item/space_probe (survey.dm)
orbital_shell                                                 /obj/item/orbital_shell (orbit_artillery.dm)

They are the solid models of create_solid_models.py, which also draws them from every side for the tilted view. Here each is
seen from the front, a little from above, in the 32 pixels of its tile.

  python3 tests/sprites/create_space_payloads.py                  write the sheet
  python3 tests/sprites/create_space_payloads.py --check          verify the committed sheet
  python3 tests/sprites/create_space_payloads.py --preview <png>  a review picture: flat, and from four sides in the tilted view
"""
import argparse
import io
import math
import sys
from pathlib import Path

from PIL import Image, PngImagePlugin

import create_solid_models as solid

SHEET = solid.ROOT / "icons/obj/space_payloads.dmi"
NAMES = [name for name, (_, path, _) in solid.THINGS.items() if path.startswith(("/obj/item/satellite", "/obj/item/space_probe", "/obj/item/orbital_shell"))]
FLATTER = 0.4  # how much of its depth the ground keeps here: less than in the tilted view, so that the tallest fits


def flat(name):
    """The thing from the front in the middle of a tile."""
    body, squash = solid.THINGS[name][0](), solid.SQUASH
    solid.SQUASH = FLATTER
    try:
        drawn = body.view(body.faces(), 0, (32, 64), 16)
    finally:
        solid.SQUASH = squash
    left, top, right, bottom = drawn.getbbox()
    if bottom - top > 32:
        raise ValueError(f"{name} is {bottom - top} pixels high")
    out = Image.new("RGBA", (32, 32))
    out.paste(drawn.crop((left, top, right, bottom)), ((32 - right + left) // 2, 32 - (32 - bottom + top) // 2 - (bottom - top)))
    return out


def sheet():
    """The bytes of the sheet: dmi_bytes() calls the one picture of each thing "<name>-0", which here is just its name."""
    image = Image.open(io.BytesIO(solid.dmi_bytes((32, 32), {name: [flat(name)] for name in NAMES})))
    info, out = PngImagePlugin.PngInfo(), io.BytesIO()
    info.add_text("Description", image.info["Description"].replace('-0"', '"'), zip=True)
    image.save(out, "PNG", pnginfo=info, optimize=True)
    return out.getvalue()


def preview(path):
    ways = (0, 35, 90, 200)
    out = Image.new("RGBA", (48 * len(NAMES), 40 + 64 * len(ways)), (112, 116, 112, 255))
    for i, name in enumerate(NAMES):
        out.alpha_composite(flat(name), (48 * i + 8, 4))
        body = solid.THINGS[name][0]()
        faces = body.faces()
        for row, way in enumerate(ways):
            out.alpha_composite(body.view(faces, math.radians(way), solid.SIZE, solid.FOOT).crop((0, 32, 48, 96)), (48 * i, 40 + 64 * row))
    out.resize((out.width * 4, out.height * 4), Image.NEAREST).save(path)


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--check", action="store_true", help="fail if the committed sheet is stale")
    parser.add_argument("--preview", type=Path, help="write a review picture and leave the sheet alone")
    args = parser.parse_args()
    if args.preview:
        preview(args.preview)
    elif args.check:
        if not SHEET.exists() or SHEET.read_bytes() != sheet():
            sys.exit(f"stale: {SHEET.name}")
        print("up to date")
    else:
        SHEET.write_bytes(sheet())
        print(f"{SHEET.name}: {len(NAMES)} states")


if __name__ == "__main__":
    main()
