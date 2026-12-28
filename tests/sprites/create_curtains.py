#!/usr/bin/env python3
"""Curtains over windows and over doors with panes.

Everything is made from the "closed" and "open" pictures of icons/obj/curtain.dmi, which stay as they are.

- icons/obj/curtain.dmi gets the small curtains that hang on the panes of a door: house_, wood2_ and store_, closed and
  open. They leave the handle and the lower part of the door free. away_ is empty: the curtain of a door that stands open.
- icons/effects/tilt_curtains.dmi is for the 2.5D view (code/modules/free_view/curtains.dm): 32 x 64, with the floor in the
  lowest row. A curtain hangs on the room side of its wall. From the other side only what the panes show of it is drawn:
  the states that end in _glass.

  python3 tests/sprites/create_curtains.py icons/obj/curtain.dmi icons/effects/tilt_curtains.dmi
"""
import argparse
import io
from pathlib import Path

from PIL import Image, PngImagePlugin

ROOT = Path(__file__).resolve().parents[2]
TILE, STOREY = 32, 64
DOOR = 42  # pixels a door is tall in the 2.5D view (TILT_DOOR)
SILL, PANE = 11, 38  # how high a window sits in its wall there, and how tall it is (TILT_SILL, TILT_PANE)
SHUT, DRAWN = "open", "closed"  # what the two states of a curtain are called

# Doors with panes: the icon and state, then the boxes a curtain covers on each (x0, y0, x1, y1), and rows that stay free.
DOORS = {
    "house": ("icons/obj/doors/house_doors.dmi", "housedoor", [(7, 6, 25, 18)], ()),
    "wood2": ("icons/obj/doors/material_doors_leonister.dmi", "wood2", [(4, 3, 28, 16)], ()),
    "store": ("icons/obj/doors/material_doors.dmi", "storedoor", [(2, 5, 14, 29), (18, 5, 30, 29)], range(16, 21)),
    "casement": ("icons/obj/doors/window_fittings.dmi", "casement", [(2, 2, 30, 30)], ()),
}


def states(path):
    """-> each state of an icon file and its first picture."""
    sheet = Image.open(path)
    lines = [line.strip().split(" = ") for line in sheet.text["Description"].splitlines()]
    sheet, wide, high, at, out, name = sheet.convert("RGBA"), 0, 0, 0, {}, None
    for line in lines:
        if line[0] == "width":
            wide = int(line[1])
        elif line[0] == "height":
            high = int(line[1])
        elif line[0] == "state":
            name = line[1].strip('"')
            x, y = at % (sheet.width // wide) * wide, at // (sheet.width // wide) * high
            out[name] = sheet.crop((x, y, x + wide, y + high))
        elif line[0] == "dirs":
            dirs = int(line[1])
        elif line[0] == "frames":
            at += dirs * int(line[1])
    return out


def sheet_bytes(pictures, wide, high):
    """-> an icon file with these states of one picture each."""
    columns = 8 if len(pictures) > 8 else len(pictures)
    sheet = Image.new("RGBA", (wide * columns, high * -(-len(pictures) // columns)))
    text = ["# BEGIN DMI", "version = 4.0", f"\twidth = {wide}", f"\theight = {high}"]
    for at, (name, picture) in enumerate(pictures.items()):
        sheet.paste(picture, (at % columns * wide, at // columns * high))
        text += [f'state = "{name}"', "\tdirs = 1", "\tframes = 1"]
    info = PngImagePlugin.PngInfo()
    info.add_text("Description", "\n".join([*text, "# END DMI", ""]), zip=True)
    out = io.BytesIO()
    sheet.save(out, "PNG", pnginfo=info, optimize=True)
    return out.getvalue()


def fabric(cloth, state, wide, high):
    """-> a curtain of that size with its rod, at the scale of the folds in the picture of a whole one."""
    whole = cloth[state].crop((0, 0, TILE, 31))
    if wide < 20 or high < 20:  # too small for the drapes of a whole one, so an open one is two strips of folds
        whole = cloth[DRAWN].crop((0, 0, TILE, 31))
    out = Image.new("RGBA", (wide, high))
    left = (TILE - wide) // 2
    # The rod and the hem keep their rows, and what is between them gets the height that is left.
    out.paste(whole.crop((left, 0, left + wide, 4)), (0, 0))
    out.paste(whole.crop((left, 4, left + wide, 28)).resize((wide, high - 6), Image.Resampling.NEAREST), (0, 4))
    out.paste(whole.crop((left, 29, left + wide, 31)), (0, high - 2))
    if whole is not cloth[state] and state == SHUT and (wide < 20 or high < 20):
        strip = max(2, wide // 6)
        out.paste((0, 0, 0, 0), (strip, 3, wide - strip, high))
    return out


def on_door(cloth, kind, state):
    """-> the curtain on a door's panes, on the tile the door's own picture has."""
    boxes, free = DOORS[kind][2:]
    out = Image.new("RGBA", (TILE, TILE))
    for x0, y0, x1, y1 in boxes:
        out.paste(fabric(cloth, state, x1 - x0, y1 - y0), (x0, y0))
    for y in free:
        out.paste((0, 0, 0, 0), (0, y, TILE, y + 1))
    return out


def behind(cloth, glass, share):
    """-> what glass shows of the cloth behind it. share is the glass's own part of the colour, but where its alpha is 1 there is none."""
    out = Image.new("RGBA", cloth.size)
    for x in range(cloth.width):
        for y in range(cloth.height):
            there, over = cloth.getpixel((x, y)), glass.getpixel((x, y))
            if there[3] and over[3]:
                part = 0 if over[3] == 1 else share
                dark = 0.88  # it hangs in the shade of the wall
                out.putpixel((x, y), (*(round(c * dark * (1 - part) + g * part) for c, g in zip(there[:3], over)), 255))
    return out


def door_glass(kind):
    """-> the panes of a door: their own pixels are half clear, but for the store's, which are painted."""
    icon, state = DOORS[kind][:2]
    door, out = states(ROOT / icon)[state], Image.new("RGBA", (TILE, TILE))
    for x in range(TILE):
        for y in range(TILE):
            r, g, b, a = door.getpixel((x, y))
            store = kind == "store" and (3 <= x <= 13 or 19 <= x <= 29) and (6 <= y <= 15 or 21 <= y <= 27) and max(r, g, b) < 90
            if 0 < a < 255 or store:
                out.putpixel((x, y), (r, g, b, 255))
    return out


def window_glass(state):
    """-> the panes of a window high up in its wall. Where a broken one has no glass left, its alpha is 1."""
    window = states(ROOT / "icons/effects/tilt_walls.dmi")[state].crop((0, STOREY - PANE, TILE, STOREY))
    out = Image.new("RGBA", (TILE, STOREY))
    for x in range(TILE):
        for y in range(PANE):
            colour = window.getpixel((x, y))
            if colour[3] and colour[2] > colour[0]:
                out.putpixel((x, STOREY - SILL - PANE + y), colour)
            elif colour[:3] == (40, 40, 40):
                out.putpixel((x, STOREY - SILL - PANE + y), (*colour[:3], 1))
    return out


def tall(picture):
    """-> a door's picture as tall as doors are in the 2.5D view, with its foot in the lowest row."""
    out = Image.new("RGBA", (TILE, STOREY))
    out.paste(picture.resize((TILE, DOOR), Image.Resampling.NEAREST), (0, STOREY - DOOR))
    return out


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("flat", type=Path, help="icons/obj/curtain.dmi, which is read and written")
    parser.add_argument("tilted", type=Path, help="the icon file for the 2.5D view to write")
    options = parser.parse_args()
    cloth = states(options.flat)
    flat, tilted = {name: cloth[name] for name in (DRAWN, SHUT)}, {}
    for state in (DRAWN, SHUT):
        for kind in ("house", "wood2", "store"):
            flat[f"{kind}_{state}"] = on_door(cloth, kind, state)
        flat[f"away_{state}"] = Image.new("RGBA", (TILE, TILE))
        room = Image.new("RGBA", (TILE, STOREY))
        room.paste(fabric(cloth, state, 30, 46), (1, STOREY - 52))
        tilted[f"window_{state}"] = room
        for kind in ("window", "broken"):
            tilted[f"{kind}_{state}_glass"] = behind(room, window_glass(kind), 0.38)
        for kind in DOORS:
            hung = on_door(cloth, kind, state)
            tilted[f"{kind}_{state}"] = tall(hung)
            tilted[f"{kind}_{state}_glass"] = tall(behind(hung, door_glass(kind), 0.38 if kind == "store" else 0.15))
    options.flat.write_bytes(sheet_bytes(flat, TILE, TILE))
    options.tilted.write_bytes(sheet_bytes(tilted, TILE, STOREY))


if __name__ == "__main__":
    main()
