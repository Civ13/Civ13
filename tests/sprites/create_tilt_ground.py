#!/usr/bin/env python3
"""Draws icons/effects/tilt_ground.dmi, the two pictures the tilted view makes heights and light from.

ramp: red grows from the west edge to the east one, green from the south edge to the north one, and blue is full, so a colour
matrix turns it into any flat slope (code/modules/free_view/hills.dm).
light: the same, but blue is red times green, so a colour matrix blends the light of a tile's four corners over it
(piece_shade() in code/modules/free_view/tilt.dm).
"""

from pathlib import Path

from PIL import Image, PngImagePlugin

SIZE = 32


def main() -> None:
    sheet = Image.new("RGBA", (SIZE * 2, SIZE))
    for x in range(SIZE):
        for y in range(SIZE):  # y counts up from the south edge
            red = round(255 * (x + 0.5) / SIZE)
            green = round(255 * (y + 0.5) / SIZE)
            both = round(255 * (x + 0.5) * (y + 0.5) / SIZE / SIZE)
            sheet.putpixel((x, SIZE - 1 - y), (red, green, 255, 255))
            sheet.putpixel((SIZE + x, SIZE - 1 - y), (red, green, both, 255))
    info = PngImagePlugin.PngInfo()
    text = '# BEGIN DMI\nversion = 4.0\n\twidth = 32\n\theight = 32\n'
    for state in ("ramp", "light"):
        text += f'state = "{state}"\n\tdirs = 1\n\tframes = 1\n'
    text += "# END DMI\n"
    info.add_text("Description", text, zip=True)
    sheet.save(Path(__file__).resolve().parents[2] / "icons/effects/tilt_ground.dmi", "PNG", pnginfo=info)


if __name__ == "__main__":
    main()
