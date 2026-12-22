#!/usr/bin/env python3
"""Turn the light picture for the four ways a player's map can be turned.

icons/effects/icon.png holds, in each pixel, how much of each of a tile's four
corner lights reaches it. A turned map (client.dir) turns the tiles but not the
pictures on them, so the corners ended up on the wrong sides and the light broke
into squares. Dream Seeker picks another direction of a picture by itself on a
turned map, so the four directions here are the same picture turned.

Run: python3 tests/sprites/create_lighting_corners.py [--check]
"""
import argparse
import io
import sys
from pathlib import Path

from PIL import Image, PngImagePlugin

ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / "icons/effects/icon.png"
TARGET = ROOT / "icons/effects/lighting_corners.dmi"
# Direction order in a .dmi, with the way the map lies when that one is shown.
TURNS = (
    None,  # south: north is at the top
    Image.Transpose.ROTATE_180,  # north: south is at the top
    Image.Transpose.ROTATE_90,  # east: east is at the top, so the map is turned a quarter anticlockwise
    Image.Transpose.ROTATE_270,  # west: west is at the top
)


def build():
    base = Image.open(SOURCE).convert("RGBA")
    width, height = base.size
    sheet = Image.new("RGBA", (width * 2, height * 2))
    for index, turn in enumerate(TURNS):
        frame = base if turn is None else base.transpose(turn)
        sheet.paste(frame, (index % 2 * width, index // 2 * height))
    info = PngImagePlugin.PngInfo()
    info.add_text(
        "Description",
        "# BEGIN DMI\nversion = 4.0\n\twidth = %d\n\theight = %d\n"
        'state = ""\n\tdirs = 4\n\tframes = 1\n# END DMI\n' % (width, height),
        zip=True,
    )
    out = io.BytesIO()
    sheet.save(out, "PNG", pnginfo=info)
    return sheet, out.getvalue()


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--check", action="store_true", help="only compare the file with what would be written")
    args = parser.parse_args()
    sheet, data = build()
    if args.check:
        same = TARGET.exists() and Image.open(TARGET).convert("RGBA").tobytes() == sheet.tobytes()
        print("up to date" if same else "lighting_corners.dmi is not the turned icon.png")
        return 0 if same else 1
    TARGET.write_bytes(data)
    print("wrote", TARGET.relative_to(ROOT))
    return 0


if __name__ == "__main__":
    sys.exit(main())
