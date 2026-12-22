#!/usr/bin/env python3
"""Redraws the light beige trousers of the rancher and checkered outfits.

They were painted in the light skin ramp, so whoever wore them looked
bare-legged. Every skin-coloured pixel from the belt down becomes khaki
cotton, keeping its own light and shade. The shirts stay as they were. Safe to
run again. Run from the repository root.
"""
import re
import struct
import zlib

from PIL import Image

SHEETS = ("icons/mob/uniform.dmi", "icons/obj/clothing/uniforms.dmi")
STATES = ("rancher_outfit", "checkered_outfit")
WAIST = 20  # rows from here down are trousers
DARK, LIGHT = (134, 120, 82), (190, 176, 132)


def is_skin(pixel):
    r, g, b, a = pixel
    return a and r >= 200 and 25 <= r - g <= 75 and 20 <= g - b <= 45


def khaki(pixel):
    share = min(1, max(0, (pixel[1] - 150) / 36))
    return tuple(round(d + (l - d) * share) for d, l in zip(DARK, LIGHT)) + (pixel[3],)


def chunk(kind, data):
    return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))


def save(sheet, text, path):
    """Unfiltered rows: Pillow's own filters nearly double the size of a sprite sheet."""
    (width, height), pixels = sheet.size, sheet.tobytes()
    rows = b"".join(b"\0" + pixels[y * width * 4:(y + 1) * width * 4] for y in range(height))
    with open(path, "wb") as out:
        out.write(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", width, height, 8, 6, 0, 0, 0))
                  + chunk(b"zTXt", b"Description\0\0" + zlib.compress(text.encode("latin-1"), 9))
                  + chunk(b"IDAT", zlib.compress(rows, 9)) + chunk(b"IEND", b""))


for path in SHEETS:
    source = Image.open(path)
    text = source.info["Description"]
    sheet = source.convert("RGBA")
    width, height = (int(re.search(rf"{key} = (\d+)", text)[1]) for key in ("width", "height"))
    columns, index, changed = sheet.width // width, 0, 0
    for name, body in re.findall(r'state = "(.*?)"\n((?:\t.*\n)*)', text):
        cells = int(re.search(r"dirs = (\d+)", body)[1]) * int(re.search(r"frames = (\d+)", body)[1])
        for cell in range(index, index + cells) if name in STATES else ():
            left, top = cell % columns * width, cell // columns * height
            for y in range(top + WAIST, top + height):
                for x in range(left, left + width):
                    pixel = sheet.getpixel((x, y))
                    if is_skin(pixel):
                        sheet.putpixel((x, y), khaki(pixel))
                        changed += 1
        index += cells
    if changed:
        save(sheet, text, path)
    print(path, changed, "pixels")
