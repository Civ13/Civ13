#!/usr/bin/env python3
"""Draws icons/effects/tilt_ground.dmi, the ramp that the tilted view reads the ground's height from.

Red grows from the west edge to the east one, green from the south edge to the north one, and blue is full, so a colour
matrix turns it into any flat slope (code/modules/free_view/hills.dm).
"""

from pathlib import Path

from PIL import Image, PngImagePlugin

SIZE = 32


def main() -> None:
    ramp = Image.new("RGBA", (SIZE, SIZE))
    for x in range(SIZE):
        for y in range(SIZE):  # y counts up from the south edge
            red = round(255 * (x + 0.5) / SIZE)
            green = round(255 * (y + 0.5) / SIZE)
            ramp.putpixel((x, SIZE - 1 - y), (red, green, 255, 255))
    info = PngImagePlugin.PngInfo()
    text = '# BEGIN DMI\nversion = 4.0\n\twidth = 32\n\theight = 32\nstate = "ramp"\n\tdirs = 1\n\tframes = 1\n# END DMI\n'
    info.add_text("Description", text, zip=True)
    ramp.save(Path(__file__).resolve().parents[2] / "icons/effects/tilt_ground.dmi", "PNG", pnginfo=info)


if __name__ == "__main__":
    main()
