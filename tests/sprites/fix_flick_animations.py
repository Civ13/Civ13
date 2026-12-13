#!/usr/bin/env python3
"""Small repairs to two existing one-shot animations so they can be played with flick().

Nothing is redrawn: every changed frame is a copy of a frame already in the same sheet.

icons/obj/modern_structures.dmi
  - boothdoor_closing frame 3 was a copy of frame 2, so the door closed in one
    jump. It becomes boothdoor_opening frame 2, which makes the closing the
    exact reverse of the opening.
  - boothdoor_opening and boothdoor_closing get "loop = 1" so they stop on their
    last frame when used as an overlay state instead of repeating.

icons/obj/doors/material_doors.dmi
  - s_gate_closing frame 6 had its top row of bars one step off from s_gate0,
    the still it hands over to. It becomes a copy of s_gate0 (the iron gate's
    gate_closing already ends on gate0 the same way).

Every other state keeps its pixels and metadata. Running it twice changes nothing.

    python3 tests/sprites/fix_flick_animations.py [--check]
"""
import re
import struct
import sys
import zlib
from pathlib import Path

from PIL import Image
from PIL.PngImagePlugin import PngInfo

ROOT = Path(__file__).resolve().parents[2]


def read_description(path):
    data = path.read_bytes()
    pos = 8
    while pos < len(data):
        length, kind = struct.unpack(">I4s", data[pos:pos + 8])
        body = data[pos + 8:pos + 8 + length]
        pos += 12 + length
        if kind == b"zTXt" and body.startswith(b"Description\0"):
            return zlib.decompress(body[len(b"Description\0") + 1:]).decode("utf-8")
    raise SystemExit(f"{path}: no DMI Description")


class Sheet:
    def __init__(self, relative):
        self.path = ROOT / relative
        self.description = read_description(self.path)
        self.image = Image.open(self.path).convert("RGBA")
        self.width = int(re.search(r"width = (\d+)", self.description).group(1))
        self.height = int(re.search(r"height = (\d+)", self.description).group(1))
        self.columns = self.image.width // self.width
        self.first_cell = {}
        self.cells = {}
        index = 0
        for name, block in re.findall(r'^state = "(.*)"\n((?:\t.*\n)*)', self.description, re.M):
            dirs = int(re.search(r"dirs = (\d+)", block).group(1))
            frames = int(re.search(r"frames = (\d+)", block).group(1))
            self.first_cell.setdefault(name, index)
            self.cells.setdefault(name, dirs * frames)
            index += dirs * frames

    def box(self, state, frame):
        cell = self.first_cell[state] + frame
        left = (cell % self.columns) * self.width
        top = (cell // self.columns) * self.height
        return (left, top, left + self.width, top + self.height)

    def copy_frame(self, source, source_frame, target, target_frame):
        self.image.paste(self.image.crop(self.box(source, source_frame)), self.box(target, target_frame))

    def set_loop_once(self, state):
        pattern = re.compile(r'(state = "%s"\n(?:\t(?!loop).*\n)*)(?=state = |# END)' % re.escape(state))
        if re.search(r'state = "%s"\n(?:\t.*\n)*?\tloop = ' % re.escape(state), self.description):
            return
        self.description, count = pattern.subn(lambda m: m.group(1) + "\tloop = 1\n", self.description, count=1)
        if count != 1:
            raise SystemExit(f"{self.path}: state {state} not found")

    def changed(self):
        before = Image.open(self.path).convert("RGBA")
        return before.tobytes() != self.image.tobytes() or read_description(self.path) != self.description

    def save(self):
        info = PngInfo()
        info.add_text("Description", self.description, zip=True)
        self.image.save(self.path, format="PNG", pnginfo=info, optimize=True)


def build():
    booth = Sheet("icons/obj/modern_structures.dmi")
    booth.copy_frame("boothdoor_opening", 1, "boothdoor_closing", 2)
    booth.set_loop_once("boothdoor_opening")
    booth.set_loop_once("boothdoor_closing")

    doors = Sheet("icons/obj/doors/material_doors.dmi")
    doors.copy_frame("s_gate0", 0, "s_gate_closing", 5)
    return [booth, doors]


def main():
    check = "--check" in sys.argv[1:]
    stale = False
    for sheet in build():
        if not sheet.changed():
            print(f"{sheet.path.relative_to(ROOT)}: up to date")
            continue
        stale = True
        if check:
            print(f"{sheet.path.relative_to(ROOT)}: needs the fix")
        else:
            sheet.save()
            print(f"{sheet.path.relative_to(ROOT)}: fixed")
    return 1 if check and stale else 0


if __name__ == "__main__":
    sys.exit(main())
