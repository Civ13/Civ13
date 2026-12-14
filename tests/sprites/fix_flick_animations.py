#!/usr/bin/env python3
"""Small repairs to existing one-shot animations so they can be played with flick().

Nothing is redrawn: every changed or added frame is a copy of a frame already in the same sheet.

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

icons/obj/bureaucracy.dmi
  - filingcabinet-file, chestdrawer-file and tallcabinet-file are new one-shot
    states for filing a document: the drawer slides open, stays open for 2 ds
    and slides shut again, ending on the closed still. Each is its "-open"
    state played forward and then backward, so a flick() no longer snaps from
    the open drawer to the closed cabinet. The "-open" states are untouched.
    The new cells go after the last existing cell; the sheet grows by one row.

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

    def add_there_and_back(self, source, target, hold=2):
        """Append `target`: `source` forward, its last frame held, then backward to frame 1."""
        count = self.cells[source]
        order = list(range(count)) + list(range(count - 2, -1, -1))
        delays = [1] * len(order)
        delays[count - 1] = hold
        block = 'state = "%s"\n\tdirs = 1\n\tframes = %d\n\tdelay = %s\n\tloop = 1\n' % (
            target, len(order), ",".join(str(delay) for delay in delays))
        if target not in self.first_cell:
            if not self.description.endswith("# END DMI\n"):
                raise SystemExit(f"{self.path}: unexpected end of the DMI Description")
            self.first_cell[target] = sum(self.cells.values())
            self.cells[target] = len(order)
            self.description = self.description[:-len("# END DMI\n")] + block + "# END DMI\n"
        elif block not in self.description:
            raise SystemExit(f"{self.path}: state {target} exists with other metadata")
        rows = -(-sum(self.cells.values()) // self.columns)
        if rows * self.height > self.image.height:
            grown = Image.new("RGBA", (self.image.width, rows * self.height), (0, 0, 0, 0))
            grown.paste(self.image, (0, 0))
            self.image = grown
        for position, frame in enumerate(order):
            self.copy_frame(source, frame, target, position)
        return order, delays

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

    cabinets = Sheet("icons/obj/bureaucracy.dmi")
    for name in ("filingcabinet", "chestdrawer", "tallcabinet"):
        if cabinets.image.crop(cabinets.box(name, 0)).tobytes() != cabinets.image.crop(cabinets.box(name + "-open", 0)).tobytes():
            raise SystemExit(f"{cabinets.path}: {name}-open no longer starts on the closed still")
        cabinets.add_there_and_back(name + "-open", name + "-file")
    return [booth, doors, cabinets]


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
