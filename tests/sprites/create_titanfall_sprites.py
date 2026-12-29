"""Deterministic scripted DMI sprite generator for Titanfall Frontier assets.

Produces icons/obj/titanfall.dmi (32x32 pixel-art states) using pure Python PNG/DMI
encoding without external AI image generation.
"""
from pathlib import Path
import struct
import zlib


STATES = [
    "stryder",
    "atlas",
    "ogre",
    "titan_battery",
    "drop_pod",
    "dropship",
    "charge_rifle",
    "archer",
    "mgl",
    "thunderbolt",
    "data_knife",
    "a_wall",
    "titanfall_beacon",
]


def _chunk(tag: bytes, data: bytes) -> bytes:
    crc = zlib.crc32(tag + data) & 0xFFFFFFFF
    return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", crc)


def _new_canvas(w: int, h: int) -> list[list[tuple[int, int, int, int]]]:
    return [[(0, 0, 0, 0) for _ in range(w)] for _ in range(h)]


def _rect(buf, x0, y0, x1, y1, color):
    for y in range(max(0, y0), min(len(buf), y1)):
        for x in range(max(0, x0), min(len(buf[0]), x1)):
            buf[y][x] = color


def _draw_state(name: str):
    c = _new_canvas(32, 32)
    outline = (22, 26, 32, 255)
    visor = (80, 220, 255, 255)
    glow_green = (70, 240, 110, 255)
    glow_amber = (250, 165, 45, 255)
    if name == "stryder":
        body = (110, 160, 195, 255)
        _rect(c, 9, 4, 23, 18, body)
        _rect(c, 12, 8, 20, 11, visor)
        _rect(c, 10, 18, 14, 30, outline)
        _rect(c, 18, 18, 22, 30, outline)
        _rect(c, 5, 7, 9, 19, body)
        _rect(c, 23, 7, 27, 19, body)
    elif name == "atlas":
        body = (130, 145, 130, 255)
        _rect(c, 7, 3, 25, 19, body)
        _rect(c, 11, 7, 21, 11, glow_amber)
        _rect(c, 8, 19, 14, 30, outline)
        _rect(c, 18, 19, 24, 30, outline)
        _rect(c, 4, 6, 7, 20, body)
        _rect(c, 25, 6, 28, 20, body)
    elif name == "ogre":
        body = (150, 95, 75, 255)
        _rect(c, 5, 2, 27, 20, body)
        _rect(c, 10, 6, 22, 11, glow_amber)
        _rect(c, 7, 20, 14, 31, outline)
        _rect(c, 18, 20, 25, 31, outline)
        _rect(c, 2, 5, 5, 21, outline)
        _rect(c, 27, 5, 30, 21, outline)
    elif name == "titan_battery":
        _rect(c, 10, 7, 22, 26, outline)
        _rect(c, 12, 9, 20, 24, glow_green)
        _rect(c, 13, 5, 19, 7, (180, 190, 200, 255))
    elif name == "drop_pod":
        _rect(c, 8, 6, 24, 27, (120, 125, 135, 255))
        _rect(c, 11, 3, 21, 6, (90, 95, 105, 255))
        _rect(c, 12, 12, 20, 22, glow_amber)
    elif name == "dropship":
        _rect(c, 4, 10, 28, 23, (105, 120, 145, 255))
        _rect(c, 2, 14, 30, 19, (75, 90, 115, 255))
        _rect(c, 10, 12, 22, 16, visor)
        _rect(c, 6, 23, 11, 27, glow_amber)
        _rect(c, 21, 23, 26, 27, glow_amber)
    elif name == "charge_rifle":
        _rect(c, 4, 13, 28, 19, (90, 100, 115, 255))
        _rect(c, 10, 14, 24, 17, glow_amber)
        _rect(c, 8, 19, 12, 24, outline)
    elif name == "archer":
        _rect(c, 3, 11, 29, 21, (105, 115, 95, 255))
        _rect(c, 25, 13, 29, 19, glow_amber)
        _rect(c, 10, 21, 14, 26, outline)
    elif name == "mgl":
        _rect(c, 5, 12, 26, 20, (85, 95, 110, 255))
        _rect(c, 12, 13, 19, 19, visor)
        _rect(c, 9, 20, 13, 25, outline)
    elif name == "thunderbolt":
        _rect(c, 4, 11, 28, 21, (75, 95, 130, 255))
        _rect(c, 14, 13, 26, 18, visor)
        _rect(c, 8, 21, 12, 26, outline)
    elif name == "data_knife":
        _rect(c, 14, 6, 18, 19, (195, 210, 225, 255))
        _rect(c, 13, 19, 19, 27, outline)
        _rect(c, 15, 21, 17, 25, visor)
    elif name == "a_wall":
        _rect(c, 4, 14, 28, 20, (250, 140, 40, 190))
        _rect(c, 11, 20, 21, 27, outline)
    elif name == "titanfall_beacon":
        _rect(c, 11, 20, 21, 27, outline)
        _rect(c, 14, 4, 18, 22, (80, 220, 255, 210))
    return c


def build_dmi(out_path: Path) -> None:
    cols = len(STATES)
    w, h = cols * 32, 32
    sheet = _new_canvas(w, h)
    for idx, state in enumerate(STATES):
        tile = _draw_state(state)
        for y in range(32):
            for x in range(32):
                sheet[y][idx * 32 + x] = tile[y][x]

    desc_lines = ["# BEGIN DMI", "version = 4.0", "\twidth = 32", "\theight = 32"]
    for state in STATES:
        desc_lines += [f'state = "{state}"', "\tdirs = 1", "\tframes = 1"]
    desc_lines.append("# END DMI")
    desc_text = "\n".join(desc_lines) + "\n"

    raw = bytearray()
    for y in range(h):
        raw.append(0)
        for x in range(w):
            r, g, b, a = sheet[y][x]
            raw.extend((r, g, b, a))

    ihdr = struct.pack(">IIBBBBB", w, h, 8, 6, 0, 0, 0)
    ztxt = b"Description\x00\x00" + zlib.compress(desc_text.encode("utf-8"))
    idat = zlib.compress(bytes(raw), 9)
    png = b"\x89PNG\r\n\x1a\n" + _chunk(b"IHDR", ihdr) + _chunk(b"zTXt", ztxt) + _chunk(b"IDAT", idat) + _chunk(b"IEND", b"")
    out_path.parent.mkdir(parents=True, exist_ok=True)
    out_path.write_bytes(png)


def main() -> None:
    out = Path(__file__).resolve().parents[2] / "icons" / "obj" / "titanfall.dmi"
    build_dmi(out)
    print(f"Generated {out} ({len(STATES)} states)")


if __name__ == "__main__":
    main()
