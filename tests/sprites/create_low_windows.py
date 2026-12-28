#!/usr/bin/env python3
"""Draws icons/effects/tilt_low_windows.dmi: windows in a wall that is cut low for the viewer of the 2.5D view.

    python3 tests/sprites/create_low_windows.py [out.dmi]

States, for "window" (whole), "broken" and "empty" (no glass left):
  <kind>_ew, <kind>_ns   the sill from above, in a wall that runs east to west, or north to south
  <kind>_edge            the foot of the pane that stands on it
Colours are those of the windows in a wall of full height (create_wall_sides.py). Drawn by low_window_pieces() (free_view/tilt.dm).
"""
import io
import sys

from PIL import Image, ImageDraw, PngImagePlugin

SIZE = 32
FRAME = (226, 226, 226, 255)
RIM = (160, 160, 160, 255)
DARK = (40, 40, 40, 255)
GLASS = (96, 124, 140, 255)
SHINE = (150, 180, 194, 255)
SHARDS = ((5, 5), (6, 3), (9, 2), (12, 4), (13, 2), (18, 1), (21, 3), (22, 5), (25, 6), (26, 4))  # column, how tall


def sill(kind):
    img = Image.new("RGBA", (SIZE, SIZE))
    d = ImageDraw.Draw(img)
    d.rectangle((3, 9, 28, 22), fill=RIM)
    d.rectangle((3, 10, 28, 21), fill=FRAME)
    d.rectangle((5, 14, 26, 17), fill=DARK)
    if kind == "broken":
        for x, tall in SHARDS:
            if tall > 2:
                d.rectangle((x, 15, x + 1, 16), fill=GLASS)
        for x, y in ((8, 20), (15, 11), (20, 19), (24, 12)):  # splinters on the sill
            d.point((x, y), fill=GLASS)
            d.point((x + 1, y), fill=SHINE)
    elif kind == "window":
        d.rectangle((5, 15, 26, 16), fill=SHINE)
    return img


def edge(kind):
    """The bottom 8 rows are the pane, between the feet of its frame."""
    img = Image.new("RGBA", (SIZE, SIZE))
    d = ImageDraw.Draw(img)
    foot = SIZE - 1
    if kind == "broken":
        for x, tall in SHARDS:
            d.rectangle((x, foot - tall + 1, x + 1, foot), fill=GLASS)
            d.point((x, foot - tall), fill=SHINE)
    elif kind == "window":
        d.rectangle((5, foot - 7, 26, foot), fill=GLASS[:3] + (200,))
        d.rectangle((5, foot - 7, 26, foot - 7), fill=SHINE)
        for n in range(6):
            d.rectangle((9 + n, foot - 1 - n, 11 + n, foot - 1 - n), fill=SHINE[:3] + (220,))
    for x in (3, 27):
        d.rectangle((x, foot - 7, x + 1, foot), fill=FRAME)
    return img


def dmi_bytes():
    found = {}
    for kind in ("window", "broken", "empty"):
        flat = sill(kind)
        found[f"{kind}_ew"] = flat
        found[f"{kind}_ns"] = flat.transpose(Image.Transpose.ROTATE_90)
        found[f"{kind}_edge"] = edge(kind)
    sheet = Image.new("RGBA", (SIZE * 3, SIZE * 3))
    lines = ["# BEGIN DMI", "version = 4.0", f"\twidth = {SIZE}", f"\theight = {SIZE}"]
    for i, (name, img) in enumerate(found.items()):
        sheet.paste(img, (i % 3 * SIZE, i // 3 * SIZE))
        lines += [f'state = "{name}"', "\tdirs = 1", "\tframes = 1"]
    info = PngImagePlugin.PngInfo()
    info.add_text("Description", "\n".join(lines + ["# END DMI", ""]), zip=True)
    out = io.BytesIO()
    sheet.save(out, "PNG", pnginfo=info, optimize=True)
    return out.getvalue()


if __name__ == "__main__":
    with open(sys.argv[1] if len(sys.argv) > 1 else "icons/effects/tilt_low_windows.dmi", "wb") as f:
        f.write(dmi_bytes())
