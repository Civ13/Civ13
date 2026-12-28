#!/usr/bin/env python3
"""The rope that Outbreak's helicopter lets down (code/modules/outbreak/rope_rescue.dm).

Each picture is a rope hanging from the top, with a loop for the feet at its end: one that hangs still, one that comes down and
one that is wound in. The flat map's reaches up to the middle of the helicopter's picture there. The tilted view's, named
tilt_..., reaches the cabin floor, and the middle of its tile is FOOT pixels up.

  python3 tests/sprites/create_outbreak_rope.py icons/effects/outbreak_rope.dmi
"""
import argparse
import io
from pathlib import Path

from PIL import Image, PngImagePlugin

SIZE, FOOT = (32, 144), 16
LINE, DARK, MID, LIGHT = (30, 22, 16, 255), (124, 84, 48, 255), (156, 110, 66, 255), (186, 140, 90, 255)
FALLS, RISES, EASE = 7, 16, 4  # deciseconds, as ROPE_FALLS, ROPE_RISES and LIFT_RIDE_EASE in the code
STEP = 0.25  # deciseconds a picture is shown
# How far up the end is at rest, how far up the rope goes, and how far up it takes somebody (ROPE_FLAT, COPTER_LOW).
VIEWS = {"": (2, 88, 56), "tilt_": (FOOT - 3, FOOT + 110, 100)}


def share(gone):
    """-> how much of the way up is done, as lift_ride_share() in the code has it."""
    pace = 1 / (RISES - EASE)
    if gone < EASE:
        return pace * gone * gone / (2 * EASE)
    if gone > RISES - EASE:
        return 1 - pace * (RISES - gone) ** 2 / (2 * EASE)
    return pace * (gone - EASE / 2)


def rope(end, top):
    """-> the rope with its end that far up."""
    image = Image.new("RGBA", SIZE)

    def dot(x, up, colour):
        if 0 <= up <= top and up < SIZE[1]:
            image.putpixel((x, SIZE[1] - 1 - up), colour)

    end = round(end)
    for up in range(end + 6, top + 1):
        twist = (up - end) % 4  # it moves with the rope
        dot(14, up, LINE)
        dot(15, up, (DARK, DARK, MID, LIGHT)[twist])
        dot(16, up, (MID, LIGHT, DARK, DARK)[twist])
        dot(17, up, LINE)
    # The loop: a ring six pixels across.
    ring = [(14, 6), (13, 5), (12, 4), (12, 3), (12, 2), (13, 1), (14, 0), (15, 0), (16, 0), (17, 0), (18, 1), (19, 2), (19, 3), (19, 4), (18, 5), (17, 6)]
    for number, (x, up) in enumerate(ring):
        dot(x, end + up, LIGHT if number % 3 == 0 else DARK)
    return image


def states():
    """-> name = its pictures, and the deciseconds each is shown."""
    found = {}
    for view, (rest, top, high) in VIEWS.items():
        side = "-0" if view else ""  # of the pictures from every side there is one
        found[f"{view}rope{side}"] = ([rope(rest, top)], 1)
        count = round(FALLS / STEP)
        found[f"{view}falls{side}"] = ([rope(top + (rest - top) * (k + 1) / count, top) for k in range(count)], STEP)
        count = round(RISES / STEP)
        found[f"{view}rises{side}"] = ([rope(rest + high * share((k + 0.5) * STEP), top) for k in range(count)], STEP)
    return found


def sheet():
    """-> the bytes of the icon."""
    pictures, words = [], ["# BEGIN DMI", "version = 4.0", f"\twidth = {SIZE[0]}", f"\theight = {SIZE[1]}"]
    for name, (frames, time) in states().items():
        words += [f'state = "{name}"', "\tdirs = 1", f"\tframes = {len(frames)}"]
        if len(frames) > 1:
            words += ["\tdelay = " + ",".join([f"{time:g}"] * len(frames)), "\tloop = 1"]
        pictures += frames
    across = 16
    whole = Image.new("RGBA", (across * SIZE[0], -(-len(pictures) // across) * SIZE[1]))
    for number, picture in enumerate(pictures):
        whole.paste(picture, (number % across * SIZE[0], number // across * SIZE[1]))
    info = PngImagePlugin.PngInfo()
    info.add_text("Description", "\n".join(words + ["# END DMI", ""]), zip=True)
    out = io.BytesIO()
    whole.save(out, "PNG", pnginfo=info)
    return out.getvalue()


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("output", type=Path)
    parser.add_argument("--check", action="store_true", help="only compare the icon there")
    options = parser.parse_args()
    if options.check:
        same = options.output.read_bytes() == sheet()
        print("current" if same else "STALE")
        raise SystemExit(not same)
    options.output.write_bytes(sheet())


if __name__ == "__main__":
    main()
