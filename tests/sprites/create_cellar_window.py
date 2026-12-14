#!/usr/bin/env python3
"""Cellar windows, in icons/obj/cellar_window.dmi. Every pixel is computed by
this script from the fixed numbers below (Pillow only); no external or
generated artwork.

Two 32px states, four directions and one frame each. Both hug one edge of
the tile and leave the rest clear. They are drawn once in (along, depth)
coordinates - depth 0 is the tile edge on the dir side - and laid onto each
edge, so SOUTH is a strip along the bottom of the tile, NORTH along the top,
EAST along the right and WEST along the left.

- cellar_window: seen from inside the cellar, on the cellar tile at the edge
  of the dug room; dir is the earth side it is set in. A timber-lined patch
  of packed-earth wall, 24px along the edge (4 to 27) and 10px deep (depth
  0 to 9), with a three-pane window in a timber frame (along 8 to 23, depth
  3 to 8), and a faint wedge of daylight on the floor (depth 10 to 14).
- window_well: seen from outside at ground level, on the tile just outside
  the window; dir points at the house the well lies against. A stone kerb
  round a shallow pit, 20px along the edge (6 to 25) and 10px deep (depth 0
  to 9), with the head of the window frame and the dark glass down in it and
  an iron grate over the pit.

    python3 tests/sprites/create_cellar_window.py                  # write the sheet
    python3 tests/sprites/create_cellar_window.py --check          # exit 1 if it is stale
    python3 tests/sprites/create_cellar_window.py --preview <png>  # write a 4x review sheet

Released under Civ13 AGPL-3.0.
"""
import argparse
import os
import sys

from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
sys.path.insert(0, os.path.join(ROOT, "tools"))
from dmi import Dmi  # noqa: E402

OUT = os.path.join(ROOT, "icons", "obj", "cellar_window.dmi")
FLOORS = os.path.join(ROOT, "icons", "turf", "floors.dmi")

N, S, E, W = 1, 2, 4, 8
DIRS = (S, N, E, W)          # the order of a four-direction state in a DMI
DIR_NAMES = {S: "SOUTH", N: "NORTH", E: "EAST", W: "WEST"}
STATES = ("cellar_window", "window_well")
CELLAR_TINT = (0x9A, 0x8F, 0x84)

# Timber of the frame and lining, the palette of windows_joined.dmi.
FRAME_DARK = (56, 28, 1, 255)
FRAME = (96, 55, 0, 255)
FRAME_LIGHT = (141, 110, 69, 255)
PLANK = (112, 77, 31, 255)

# Daylight through the panes, seen from the dark cellar.
GLASS = (170, 208, 228, 255)
GLASS_LIGHT = (224, 241, 250, 255)
GLASS_SHADE = (120, 164, 190, 255)

# Packed earth of the cellar wall.
EARTH_LINE = (30, 22, 13, 255)
EARTH_DARK = (58, 44, 28, 255)
EARTH = (84, 66, 44, 255)
EARTH_LIGHT = (104, 84, 58, 255)

# Stone kerb of the well, iron grate and the glass seen from above.
STONE_LINE = (24, 28, 28, 255)
STONE_SHADE = (98, 100, 92, 255)
STONE = (140, 140, 126, 255)
STONE_LIGHT = (176, 176, 160, 255)
PIT = (20, 20, 22, 255)
PIT_GLASS = (44, 66, 82, 255)
PIT_GLINT = (150, 196, 218, 255)
IRON = (74, 78, 84, 255)
IRON_LIGHT = (118, 124, 130, 255)

# cellar_window layout
CW_ALONG = (4, 27)
CW_DEPTH = 10
CW_FRAME = (8, 23)           # along, the outer frame
CW_FRAME_DEPTH = (3, 8)      # head and sill of the frame
CW_MULLIONS = (13, 18)
CW_LIGHT = (10, 14)          # depth of the daylight on the floor
CW_LIGHT_ALPHA = (74, 56, 40, 26, 14)

# window_well layout
WW_ALONG = (6, 25)
WW_DEPTH = 10
WW_BARS = (11, 14, 17, 20)


def spot(d, a, depth):
    """Tile pixel for a point `a` along the dir-side edge and `depth` in from it."""
    if d == S:
        return a, 31 - depth
    if d == N:
        return a, depth
    if d == E:
        return 31 - depth, a
    return depth, a


def cellar_window_pixel(a, depth):
    a0, a1 = CW_ALONG
    f0, f1 = CW_FRAME
    h0, h1 = CW_FRAME_DEPTH
    if CW_LIGHT[0] <= depth <= CW_LIGHT[1]:
        # A wedge that spreads a pixel each row as it falls into the room.
        j = depth - CW_LIGHT[0]
        if f0 + 1 - j <= a <= f1 - 1 + j and a0 <= a <= a1:
            return (232, 240, 236, CW_LIGHT_ALPHA[j])
        return None
    if not (a0 <= a <= a1 and 0 <= depth < CW_DEPTH):
        return None
    if depth in (0, CW_DEPTH - 1) or a in (a0, a1):
        return EARTH_LINE
    # Timber posts either end of the lined patch.
    if a in (a0 + 1, a0 + 2, a1 - 2, a1 - 1):
        if depth == 1:
            return FRAME_LIGHT
        return FRAME if a in (a0 + 1, a1 - 2) else PLANK
    if f0 <= a <= f1 and h0 <= depth <= h1:
        if depth == h0 or a == f0:
            return FRAME_DARK
        if depth == h1:
            return FRAME_LIGHT
        if a == f1:
            return FRAME
        if a in CW_MULLIONS:
            return FRAME_DARK
        j = depth - h0 - 1                    # 0..3 across the pane
        i = (a - f0 - 1) % 5                  # 0..3 along the pane
        if j == 0:
            return GLASS_SHADE
        if (i, j) in ((1, 1), (2, 1), (1, 2)):
            return GLASS_LIGHT
        return GLASS
    # Packed earth round the frame: a lighter top, a shaded foot and specks.
    if depth == 1:
        return EARTH_LIGHT if (a * 7) % 5 else EARTH
    if depth == CW_DEPTH - 2:
        return EARTH_DARK
    if (a * 5 + depth * 3) % 11 == 0:
        return EARTH_DARK
    if (a * 3 + depth * 7) % 13 == 0:
        return EARTH_LIGHT
    return EARTH


def window_well_pixel(a, depth):
    a0, a1 = WW_ALONG
    if not (a0 <= a <= a1 and 0 <= depth < WW_DEPTH):
        return None
    side = min(a - a0, a1 - a)                # 0 at the outer side of the kerb
    if side == 0 or depth == WW_DEPTH - 1:
        return STONE_LINE
    kerb = side <= 3 or depth >= WW_DEPTH - 4
    if kerb:
        if side == 3 and depth < WW_DEPTH - 4:
            return STONE_LINE                 # inner lip of the side kerbs
        if depth == WW_DEPTH - 4 and side >= 3:
            return STONE_LINE                 # inner lip of the front kerb
        # Joints between the kerb stones.
        if side <= 2 and depth in (0, 4):
            return STONE_LINE if depth == 0 else STONE_SHADE
        if depth >= WW_DEPTH - 3 and a in (12, 19):
            return STONE_SHADE
        if depth == WW_DEPTH - 2 or side == 1 and depth < WW_DEPTH - 3:
            return STONE_SHADE if depth == WW_DEPTH - 2 else STONE_LIGHT
        if depth == WW_DEPTH - 3 and side >= 2:
            return STONE_LIGHT
        return STONE
    # The pit: the window head against the house, glass below it, then shadow.
    if depth == 0:
        return FRAME_DARK
    if depth == 1:
        return FRAME
    bar = a in WW_BARS
    if depth in (2, 3):
        if bar:
            return IRON_LIGHT if depth == 2 else IRON
        if depth == 2 and a in (12, 13, 18):
            return PIT_GLINT
        return PIT_GLASS
    if bar:
        return IRON
    return PIT


PIXEL = {"cellar_window": cellar_window_pixel, "window_well": window_well_pixel}


def build(state, d):
    im = Image.new("RGBA", (32, 32), (0, 0, 0, 0))
    px = im.load()
    fn = PIXEL[state]
    for a in range(32):
        for depth in range(16):
            c = fn(a, depth)
            if c:
                px[spot(d, a, depth)] = c
    return im


def build_states():
    return [(state, [build(state, d) for d in DIRS]) for state in STATES]


def write_dmi(path):
    dmi = Dmi(32, 32)
    for name, frames in build_states():
        st = dmi.state(name, dirs=4)
        for im in frames:
            st.frame(im)
    dmi.to_file(path)


def check():
    want = dict(build_states())
    have = Dmi.from_file(OUT)
    bad = []
    if [s.name for s in have.states] != list(want):
        bad.append("state list differs")
    for s in have.states:
        if s.name not in want:
            continue
        if s.dirs != 4 or len(s.frames) != 4 or any(
                f.convert("RGBA").tobytes() != w.tobytes() for f, w in zip(s.frames, want[s.name])):
            bad.append(s.name)
    if bad:
        print("cellar_window.dmi is stale:", ", ".join(bad))
        return 1
    print(f"cellar_window.dmi ok ({len(want)} states, 4 dirs each)")
    return 0


# ---------------------------------------------------------------- preview

SCALE = 4
TILE = 32


def font(size):
    try:
        return ImageFont.load_default(size=size)
    except TypeError:
        return ImageFont.load_default()


def grounds():
    floors = Dmi.from_file(FLOORS)
    dirt = floors.get_state("dirt").frames[0].convert("RGBA")
    px = dirt.load()
    for y in range(32):
        for x in range(32):
            r, g, b, a = px[x, y]
            px[x, y] = (r * CELLAR_TINT[0] // 255, g * CELLAR_TINT[1] // 255, b * CELLAR_TINT[2] // 255, a)
    grass = [floors.get_state(f"grass{i}").frames[0].convert("RGBA") for i in range(4)]
    wood = floors.get_state("wood").frames[0].convert("RGBA")
    return dirt, grass, wood


def scene(rows, art, dirt, grass, wood):
    """'#' unseen earth, 'c' cellar floor, '.' grass, ',' house floor; a
    digit is the dir of a cellar window on a cellar tile, a letter n/s/e/w
    the dir of a window well on grass."""
    h, w = len(rows), len(rows[0])
    out = Image.new("RGBA", (w * TILE, h * TILE), (0, 0, 0, 255))
    wells = {"n": N, "s": S, "e": E, "w": W}
    for y, row in enumerate(rows):
        for x, ch in enumerate(row):
            pos = (x * TILE, y * TILE)
            if ch == "#":
                continue
            if ch == ",":
                out.alpha_composite(wood, pos)
            elif ch == "c" or ch.isdigit():
                out.alpha_composite(dirt, pos)
                if ch.isdigit():
                    out.alpha_composite(art["cellar_window"][DIRS.index(int(ch))], pos)
            else:
                out.alpha_composite(grass[(x * 3 + y * 5) % 4], pos)
                if ch in wells:
                    out.alpha_composite(art["window_well"][DIRS.index(wells[ch])], pos)
    return out


def preview(path):
    art = dict(build_states())
    dirt, grass, wood = grounds()
    cellar = scene(["#####", "#c1c#", "#8c4#", "#c2c#", "#####"], art, dirt, grass, wood)
    yard = scene([".....", "..s..", ".e,w.", "..n..", "....."], art, dirt, grass, wood)
    singles = []
    for state in STATES:
        strip = Image.new("RGBA", (4 * TILE + 3 * 4, TILE), (38, 40, 44, 255))
        for i, d in enumerate(DIRS):
            pos = (i * (TILE + 4), 0)
            strip.alpha_composite(dirt if state == "cellar_window" else grass[i], pos)
            strip.alpha_composite(art[state][i], pos)
        singles.append(strip)

    pad, gap = 16, 24
    big, small = font(22), font(15)
    col = max(s.width for s in singles) * SCALE
    width = pad * 2 + col + gap + cellar.width * SCALE
    row_h = 34 + 22 + cellar.height * SCALE + gap
    sheet = Image.new("RGBA", (width, pad + 34 + row_h * 2), (38, 40, 44, 255))
    draw = ImageDraw.Draw(sheet)
    draw.text((pad, pad), "Cellar windows - icons/obj/cellar_window.dmi (4x)", fill=(240, 240, 240, 255), font=big)
    y = pad + 34
    notes = (("cellar_window - inside, on the cellar floor", "a 3x3 cellar, a window in each side", cellar),
             ("window_well - outside, on grass", "wells round a house tile over the cellar", yard))
    for strip, (label, note, sc) in zip(singles, notes):
        draw.text((pad, y), label, fill=(255, 214, 130, 255), font=big)
        draw.text((pad, y + 34), "dir SOUTH, NORTH, EAST, WEST", fill=(200, 200, 200, 255), font=small)
        draw.text((pad + col + gap, y + 34), note, fill=(200, 200, 200, 255), font=small)
        sheet.alpha_composite(strip.resize((strip.width * SCALE, strip.height * SCALE), Image.NEAREST), (pad, y + 56))
        sheet.alpha_composite(sc.resize((sc.width * SCALE, sc.height * SCALE), Image.NEAREST), (pad + col + gap, y + 56))
        draw.text((pad, y + 56 + TILE * SCALE + 12), "1x", fill=(200, 200, 200, 255), font=small)
        sheet.alpha_composite(strip, (pad + 30, y + 56 + TILE * SCALE + 12))
        sheet.alpha_composite(sc, (pad + 30 + strip.width + 16, y + 56 + TILE * SCALE + 12))
        y += row_h
    sheet.convert("RGB").save(path)
    print("wrote", path)


def main():
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("--check", action="store_true", help="verify the committed sheet")
    ap.add_argument("--preview", metavar="PNG", help="write a labelled 4x review sheet")
    args = ap.parse_args()
    if args.check:
        return check()
    if args.preview:
        preview(args.preview)
        return 0
    write_dmi(OUT)
    print("wrote", OUT)
    return 0


if __name__ == "__main__":
    sys.exit(main())
