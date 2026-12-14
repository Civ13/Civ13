#!/usr/bin/env python3
"""Joined full-tile windows for the plan-view wall families.

Writes icons/obj/windows_joined.dmi from the wall states in
icons/turf/walls.dmi, so a window is a wall tile of its family: the same
pixels and join geometry as the wall for every neighbour mask, with an
opening cut down to sill height and seen from above.

States, for each family in FAMILIES (the wall's icon state prefix):

  {fam}_winframe{0..15}       empty timber frame of a middle window, on the
                              wall face at mid-height, see-through
  {fam}_window{0..15}         the same opening glazed
  {fam}_winframe_high{0..15}  empty frame of a high window in the wall top
  {fam}_window_high{0..15}    the high window glazed
  {fam}_winframe_low{0..15}   empty frame of a low window at the floor
  {fam}_window_low{0..15}     the low window glazed
  {fam}_sill{1,2,4,8}         overlay: a sill shelf on the north, south, east
                              or west face of the tile (BYOND dir values),
                              right under the middle opening; middle windows
                              only

The unsuffixed states are the middle height. A window comes at three heights
(HEIGHTS): middle, high and low.

The number on a window state is the junction mask of the joined cardinal
neighbours (NORTH=1, SOUTH=2, EAST=4, WEST=8), the same as the wall's.

Every height uses the same span along the wall (see opening()) and leaves
the rest of the wall tile as it is. Corners, tees and crosses (a north or
south arm plus an east or west arm) take no window: the state is the wall
tile unchanged, and the game refuses to cut a window there.

  - high, east-west run: the wall top between the two jambs becomes the
    glazing band (rows 2-10), an inner ledge lies below it (rows 11-15) and
    the wall face carries on under the ledge. Rows 0-1, the far edge of the
    wall top, stay as they are, so the wall line runs through.
  - high, north-south run: the wall top between the jambs becomes the
    glazing band (columns 12-19) with an inner ledge on both faces.
  - middle, east-west run: the wall top carries through solid; the opening
    sits on the wall face at mid-height (rows 11-19) with a narrow ledge
    right under it (rows 20-22) and wall face below that.
  - middle, north-south run: the wall top carries through solid; each face
    has an opening at mid slope, next to the wall top (columns 6-10 and
    21-25), with a narrow ledge on its outer side (columns 3-5 and 26-28).
  - low, east-west run: the wall top carries through solid and the opening
    sits at the foot of the wall face (rows 23-30), just above the floor,
    with no ledge.
  - low, north-south run: the wall top carries through solid and a slot
    sits at the foot of each face (columns 1-5 and 26-30).

The sill overlays are a deeper shelf that covers the middle window's ledge:
south rows 20-25, east columns 26-30, west columns 5-1. The north face is
hidden behind the wall, so its shelf is drawn on rows 0-4 and the game
shifts it 4 pixels up, past the far edge of the wall top.

Usage:
  python3 tests/sprites/create_joined_windows.py            write the sheet
  python3 tests/sprites/create_joined_windows.py --check    verify the committed sheet
  python3 tests/sprites/create_joined_windows.py --preview out.png [--masks masks.png]
                                                    [--heights heights.png]
"""
import argparse
import os
import sys

from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
sys.path.insert(0, os.path.join(ROOT, "tools"))
from dmi import Dmi  # noqa: E402

WALLS = os.path.join(ROOT, "icons", "turf", "walls.dmi")
FLOORS = os.path.join(ROOT, "icons", "turf", "floors.dmi")
OLD_WINDOWS = os.path.join(ROOT, "icons", "obj", "windows.dmi")
OUT = os.path.join(ROOT, "icons", "obj", "windows_joined.dmi")

N, S, E, W = 1, 2, 4, 8
FAMILIES = ("woodwall", "new_brick", "new_stonebrick")
SILL_DIRS = (1, 2, 4, 8)

# Timber of the window frame, from the plank wall palette.
FRAME_DARK = (56, 28, 1, 255)
FRAME = (96, 55, 0, 255)
FRAME_LIGHT = (141, 110, 69, 255)

GLASS = (170, 208, 228, 200)
GLASS_LIGHT = (224, 241, 250, 225)
GLASS_SHADE = (120, 164, 190, 215)

# Sill material: (outline, shaded top, top, light top)
SILL = {
    "woodwall": ((56, 28, 1, 255), (112, 77, 31, 255), (154, 115, 63, 255), (176, 140, 88, 255)),
    "new_brick": ((106, 85, 57, 255), (175, 145, 105, 255), (217, 198, 149, 255), (233, 219, 178, 255)),
    "new_stonebrick": ((15, 29, 31, 255), (91, 110, 101, 255), (140, 140, 116, 255), (168, 170, 150, 255)),
}

# East-west layout rows and north-south layout columns.
EW_RAIL_TOP, EW_RAIL_BOTTOM = 2, 10
EW_SILL_TOP, EW_SILL_BOTTOM = 11, 15
NS_STILE_W, NS_STILE_E = 12, 19
NS_SILL_W = (8, 11)
NS_SILL_E = (20, 23)

# Window heights. "" is the middle one, whose states carry no suffix. The
# high window uses the EW_RAIL/EW_SILL and NS_STILE/NS_SILL layout above.
HEIGHTS = ("", "high", "low")
EW_MID = (11, 19)           # rows, the wall face at mid-height
EW_MID_LEDGE = 20           # first of the three ledge rows under it
EW_LOW = (23, 30)           # rows, at the foot of the wall face
# columns of the opening on the west and east face, then the ledge columns
# from the opening outwards
NS_MID = (((6, 10), (5, 4, 3)), ((21, 25), (26, 27, 28)))
NS_LOW = ((1, 5), (26, 30))  # columns, the foot of the west and east face


def state_name(fam, kind, height, mask):
    """kind: 'window' or 'winframe'; height: one of HEIGHTS."""
    return f"{fam}_{kind}_{height}{mask}" if height else f"{fam}_{kind}{mask}"


def opening(mask):
    """('ew', first column, last column) or ('ns', first row, last row)."""
    if mask & S and mask & (E | W):
        return ("ns", 14, 27)
    if mask & (E | W):
        return ("ew", 4 if mask & W else 12, 27 if mask & E else 19)
    if mask == 0:
        return ("ew", 12, 19)
    if mask == N:
        return ("ns", 1, 7)
    return ("ns", 5, 26)


def glass_pixel(i, j, length, depth):
    """Glass colour at i along the pane and j across it."""
    if j == 0:
        return GLASS_SHADE
    if (i + j) % 9 in (3, 4) and 0 < j < depth - 1:
        return GLASS_LIGHT
    return GLASS


def hole_pixel(i, j):
    """Shade inside an empty frame: the ground shows through, darkened."""
    return (8, 10, 14, 135 if j == 0 or i == 0 else 80)


def paint_pane(px, cells, glazed):
    """cells: list of (x, y, i, j, length, depth) for the opening interior."""
    for x, y, i, j, length, depth in cells:
        if glazed:
            px[x, y] = glass_pixel(i, j, length, depth)
        else:
            px[x, y] = hole_pixel(i, j)


def sill_colour(fam, j, depth):
    """j counts from the window outwards; the last row is the outer lip."""
    outline, shade, top, light = SILL[fam]
    if j == depth - 1:
        return outline
    if j == 0:
        return shade
    if j == depth - 2:
        return light
    return top


def sill_grain(fam, colour, i):
    """Break the sill top up a little along its length."""
    outline, shade, top, light = SILL[fam]
    if colour != top:
        return colour
    if fam == "woodwall":
        return shade if i % 7 == 5 else top
    return light if (i * 5) % 11 == 3 else top


def cut_ew(im, fam, xa, xb, glazed):
    px = im.load()
    for x in range(xa, xb + 1):
        px[x, EW_RAIL_TOP] = FRAME_DARK
        px[x, EW_RAIL_BOTTOM] = FRAME
    for y in range(EW_RAIL_TOP, EW_RAIL_BOTTOM + 1):
        px[xa, y] = FRAME_DARK
        px[xb, y] = FRAME
    px[xb, EW_RAIL_TOP] = FRAME_DARK
    cells = []
    depth = EW_RAIL_BOTTOM - EW_RAIL_TOP - 1
    length = xb - xa - 1
    for x in range(xa + 1, xb):
        for y in range(EW_RAIL_TOP + 1, EW_RAIL_BOTTOM):
            cells.append((x, y, x - xa - 1, y - EW_RAIL_TOP - 1, length, depth))
    paint_pane(px, cells, glazed)
    if glazed and length >= 12:
        mid = (xa + xb) // 2
        for y in range(EW_RAIL_TOP + 1, EW_RAIL_BOTTOM):
            px[mid, y] = FRAME_DARK
            px[mid + 1, y] = FRAME
    sdepth = EW_SILL_BOTTOM - EW_SILL_TOP + 1
    for x in range(xa, xb + 1):
        for y in range(EW_SILL_TOP, EW_SILL_BOTTOM + 1):
            c = sill_colour(fam, y - EW_SILL_TOP, sdepth)
            px[x, y] = sill_grain(fam, c, x)
    for y in range(EW_SILL_TOP, EW_SILL_BOTTOM + 1):
        px[xa, y] = SILL[fam][0]
        px[xb, y] = SILL[fam][0]


def cut_ns(im, fam, mask, ra, rb, glazed):
    px = im.load()
    for y in range(ra, rb + 1):
        px[NS_STILE_W, y] = FRAME_DARK
        px[NS_STILE_E, y] = FRAME
    for x in range(NS_STILE_W, NS_STILE_E + 1):
        px[x, ra] = FRAME_DARK
        px[x, rb] = FRAME
    cells = []
    depth = NS_STILE_E - NS_STILE_W - 1
    length = rb - ra - 1
    for y in range(ra + 1, rb):
        for x in range(NS_STILE_W + 1, NS_STILE_E):
            cells.append((x, y, y - ra - 1, x - NS_STILE_W - 1, length, depth))
    paint_pane(px, cells, glazed)
    if glazed and length >= 12:
        mid = (ra + rb) // 2
        for x in range(NS_STILE_W + 1, NS_STILE_E):
            px[x, mid] = FRAME_DARK
            px[x, mid + 1] = FRAME
    # Inner sills on both faces. Where a side arm is joined, the face of the
    # south arm is cut off by the mitre to that arm, so the sill is too.
    for y in range(ra, rb + 1):
        mitre = (y - 11) // 2
        west_limit = 10 - mitre if mask & W else -1
        east_limit = 21 + mitre if mask & E else 32
        w0, w1 = NS_SILL_W
        e0, e1 = NS_SILL_E
        sdepth = w1 - w0 + 1
        end = y in (ra, rb)
        for x in range(w0, w1 + 1):
            if x <= west_limit:
                continue
            c = sill_colour(fam, w1 - x, sdepth)
            if end or x == west_limit + 1:
                c = SILL[fam][0]
            px[x, y] = sill_grain(fam, c, y)
        for x in range(e0, e1 + 1):
            if x >= east_limit:
                continue
            c = sill_colour(fam, x - e0, sdepth)
            if end or x == east_limit - 1:
                c = SILL[fam][0]
            px[x, y] = sill_grain(fam, c, y)


def cut_box(im, x0, y0, x1, y1, along_x, glazed):
    """A framed opening x0..x1 by y0..y1 with no sill. The pane runs along
    x when along_x, else along y. The far and left frame edges are dark, the
    near and right ones lit, as in the middle windows."""
    px = im.load()
    for x in range(x0, x1 + 1):
        px[x, y0] = FRAME_DARK
        px[x, y1] = FRAME
    for y in range(y0, y1 + 1):
        px[x0, y] = FRAME_DARK
        px[x1, y] = FRAME
    px[x1, y0] = FRAME_DARK
    w, h = x1 - x0 - 1, y1 - y0 - 1
    length, depth = (w, h) if along_x else (h, w)
    cells = []
    for x in range(x0 + 1, x1):
        for y in range(y0 + 1, y1):
            i, j = (x - x0 - 1, y - y0 - 1) if along_x else (y - y0 - 1, x - x0 - 1)
            cells.append((x, y, i, j, length, depth))
    paint_pane(px, cells, glazed)
    if glazed and length >= 12:
        if along_x:
            mid = (x0 + x1) // 2
            for y in range(y0 + 1, y1):
                px[mid, y] = FRAME_DARK
                px[mid + 1, y] = FRAME
        else:
            mid = (y0 + y1) // 2
            for x in range(x0 + 1, x1):
                px[x, mid] = FRAME_DARK
                px[x, mid + 1] = FRAME


def ledge_colours(fam, i, end):
    """The three ledge pixels from the opening outwards, i along the wall."""
    outline, shade, top, light = SILL[fam]
    if end:
        return (outline, outline, outline)
    return (sill_grain(fam, top, i), light, outline)


def cut_mid_ew(im, fam, xa, xb, glazed):
    cut_box(im, xa, EW_MID[0], xb, EW_MID[1], True, glazed)
    px = im.load()
    for x in range(xa, xb + 1):
        for j, c in enumerate(ledge_colours(fam, x, x in (xa, xb))):
            px[x, EW_MID_LEDGE + j] = c


def cut_mid_ns(im, fam, ra, rb, glazed):
    px = im.load()
    for (x0, x1), ledge in NS_MID:
        cut_box(im, x0, ra, x1, rb, False, glazed)
        for y in range(ra, rb + 1):
            for x, c in zip(ledge, ledge_colours(fam, y, y in (ra, rb))):
                px[x, y] = c


def is_corner(mask):
    return bool(mask & (N | S)) and bool(mask & (E | W))


def build_window(wall, fam, mask, glazed, height=""):
    im = wall.copy()
    if is_corner(mask):
        return im
    kind, a, b = opening(mask)
    if height == "high":
        if kind == "ew":
            cut_ew(im, fam, a, b, glazed)
        else:
            cut_ns(im, fam, mask, a, b, glazed)
    elif height == "":
        if kind == "ew":
            cut_mid_ew(im, fam, a, b, glazed)
        else:
            cut_mid_ns(im, fam, a, b, glazed)
    elif kind == "ew":
        cut_box(im, a, EW_LOW[0], b, EW_LOW[1], True, glazed)
    else:
        for x0, x1 in NS_LOW:
            cut_box(im, x0, a, x1, b, False, glazed)
    return im


# Sill overlays. Along the wall the shelf spans SHELF; across it, it is
# drawn from the frame outwards: a shaded strip, the flat top, a light lip,
# the outline, then a soft shadow on the wall face below.
SHELF = (3, 28)
SHADOW = (0, 0, 0, 90)


def shelf_profile(fam, depth):
    outline, shade, top, light = SILL[fam]
    return [shade] + [top] * (depth - 3) + [light, outline]


def build_sill(fam, d):
    im = Image.new("RGBA", (32, 32), (0, 0, 0, 0))
    px = im.load()
    outline = SILL[fam][0]
    a, b = SHELF
    if d == S:
        prof = shelf_profile(fam, 6)          # rows 20..25, under the opening
        for i in range(a, b + 1):
            for j, c in enumerate(prof):
                px[i, EW_MID_LEDGE + j] = outline if i in (a, b) else sill_grain(fam, c, i)
            if a < i:
                px[i, EW_MID_LEDGE + 6] = SHADOW
    elif d == N:
        # rows 4..0, lip at the tile edge; the game draws it 4 pixels up
        prof = shelf_profile(fam, 5)
        for i in range(a, b + 1):
            for j, c in enumerate(prof):
                px[i, 4 - j] = outline if i in (a, b) else sill_grain(fam, c, i)
    else:
        prof = shelf_profile(fam, 5)          # columns 26..30, or 5..1
        for i in range(a, b + 1):
            for j, c in enumerate(prof):
                x = 26 + j if d == E else 5 - j
                px[x, i] = outline if i in (a, b) else sill_grain(fam, c, i)
            if a < i:
                px[31 if d == E else 0, i] = SHADOW
    return im


def build_states():
    walls = Dmi.from_file(WALLS)
    states = []
    for fam in FAMILIES:
        base = [walls.get_state(f"{fam}{m}").frames[0].convert("RGBA") for m in range(16)]
        for height in HEIGHTS:
            for kind in ("winframe", "window"):
                for m in range(16):
                    states.append((state_name(fam, kind, height, m),
                                   build_window(base[m], fam, m, kind == "window", height)))
        for d in SILL_DIRS:
            states.append((f"{fam}_sill{d}", build_sill(fam, d)))
    return states


def write_dmi(path):
    dmi = Dmi(32, 32)
    for name, im in build_states():
        dmi.state(name).frame(im)
    dmi.to_file(path)


def check():
    want = dict(build_states())
    have = Dmi.from_file(OUT)
    names = [s.name for s in have.states]
    bad = []
    if names != list(want):
        bad.append("state list differs")
    for s in have.states:
        if s.name in want and (s.dirs != 1 or len(s.frames) != 1
                               or s.frames[0].tobytes() != want[s.name].tobytes()):
            bad.append(s.name)
    if bad:
        print("windows_joined.dmi is stale:", ", ".join(bad))
        return 1
    print(f"windows_joined.dmi ok ({len(names)} states)")
    return 0


# ---------------------------------------------------------------- preview

SCALE = 4
TILE = 32


def font(size):
    try:
        return ImageFont.load_default(size=size)
    except TypeError:
        return ImageFont.load_default()


class Art:
    def __init__(self):
        self.walls = Dmi.from_file(WALLS)
        self.floors = Dmi.from_file(FLOORS)
        self.old = Dmi.from_file(OLD_WINDOWS)
        self.new = dict(build_states())

    def wall(self, fam, mask):
        return self.walls.get_state(f"{fam}{mask}").frames[0].convert("RGBA")

    def floor(self, ch, x, y):
        if ch == ",":
            return self.floors.get_state("wood").frames[0].convert("RGBA")
        return self.floors.get_state(f"grass{(x * 3 + y * 5) % 4}").frames[0].convert("RGBA")


def render_scene(art, fam, rows, sills=None, old=None, heights=None):
    """rows: strings of '.' grass, ',' wood floor, 'W' wall, 'G' window,
    'F' empty frame, 'O' old-style window (on wood floor). A lower-case
    'g'/'f' is a window or frame standing on grass. sills: {(x, y): dir}.
    heights: {(x, y): 'high' or 'low'} for windows not at middle height."""
    sills = sills or {}
    heights = heights or {}
    h, w = len(rows), len(rows[0])
    out = Image.new("RGBA", (w * TILE, h * TILE), (0, 0, 0, 255))
    solid = "WGFgf"

    def at(x, y):
        return rows[y][x] if 0 <= y < h and 0 <= x < w else "."

    for y in range(h):
        for x in range(w):
            ch = at(x, y)
            under = ch if ch in ".," else ("." if ch in "gf" else ",")
            out.alpha_composite(art.floor(under, x, y), (x * TILE, y * TILE))
            if ch == "O":
                out.alpha_composite(art.old.get_state(old).frames[0].convert("RGBA"), (x * TILE, y * TILE))
                continue
            if ch not in solid:
                continue
            mask = ((N if at(x, y - 1) in solid else 0) | (S if at(x, y + 1) in solid else 0)
                    | (E if at(x + 1, y) in solid else 0) | (W if at(x - 1, y) in solid else 0))
            if ch == "W":
                im = art.wall(fam, mask)
            else:
                kind = "window" if ch in "Gg" else "winframe"
                im = art.new[state_name(fam, kind, heights.get((x, y), ""), mask)]
            out.alpha_composite(im, (x * TILE, y * TILE))
            if (x, y) in sills:
                # the game draws the north sill 4 pixels up (pixel_y = 4)
                lift = 4 if sills[(x, y)] == N and y else 0
                out.alpha_composite(art.new[f"{fam}_sill{sills[(x, y)]}"], (x * TILE, y * TILE - lift))
    return out


def scenes_for(art, fam):
    hrun = render_scene(art, fam, ["........", ".WGGWFW.", ",,,,,,,,"])
    vrun = render_scene(art, fam, [".W,", ".G,", ".G,", ".W,", ".F,", ".W,"])
    corner = render_scene(art, fam, [
        "......",
        ".WGWW.",
        ".G,,G.",
        ".W,,W.",
        ".WFWW.",
        "......"])
    sills = render_scene(art, fam, [
        "...,,,.W,,W.",
        "WGW,,,.G,,G.",
        ",,,WGW.W,,W."],
        sills={(1, 1): S, (4, 2): N, (7, 1): E, (10, 1): W})
    return [("east-west run", hrun), ("sills: south, north, east, west face", sills),
            ("north-south run", vrun), ("windows beside corners", corner)]


def labelled_rows(rows, title):
    """rows: list of (row label, [(caption, image), ...]) -> one sheet."""
    pad, gap = 16, 24
    big, small = font(22), font(15)
    widths, heights = [], []
    for _, cells in rows:
        widths.append(sum(im.width * SCALE for _, im in cells) + gap * (len(cells) - 1))
        heights.append(max(im.height * SCALE for _, im in cells))
    width = max(widths) + pad * 2
    height = pad + 34 + sum(hh + 34 + 22 + gap for hh in heights)
    sheet = Image.new("RGBA", (width, height), (38, 40, 44, 255))
    draw = ImageDraw.Draw(sheet)
    draw.text((pad, pad), title, fill=(240, 240, 240, 255), font=big)
    y = pad + 34
    for (label, cells), hh in zip(rows, heights):
        draw.text((pad, y), label, fill=(255, 214, 130, 255), font=big)
        y += 34
        x = pad
        for caption, im in cells:
            draw.text((x, y), caption, fill=(200, 200, 200, 255), font=small)
            sheet.alpha_composite(im.resize((im.width * SCALE, im.height * SCALE), Image.NEAREST), (x, y + 22))
            x += im.width * SCALE + gap
        y += hh + 22 + gap
    return sheet


def preview(path):
    art = Art()
    rows = []
    names = {"woodwall": "woodwall (plank wall)", "new_brick": "new_brick (red brick wall)",
             "new_stonebrick": "new_stonebrick (stone brick wall)"}
    for fam in FAMILIES:
        rows.append((names[fam], scenes_for(art, fam)))
    before = []
    for fam, old in (("woodwall", "windownew"), ("new_brick", "brick_windownew"),
                     ("new_stonebrick", "stone_windownew")):
        before.append((f"{fam} + {old}",
                       render_scene(art, fam, ["........", ".WOOWOW.", ",,,,,,,,"], old=old)))
    rows.append(("before: the old window sprites in the same run", before))
    actual = []
    for fam in FAMILIES:
        im = render_scene(art, fam, ["........", ".WGGWFW.", ",,,,,,,,"])
        actual.append((fam, im))
    sheet = labelled_rows(rows, "Joined full-tile windows - icons/obj/windows_joined.dmi (4x)")
    # The same runs at 1x, bottom right corner, to judge the in-game read.
    x = sheet.width - 16
    for _, im in reversed(actual):
        x -= im.width
        sheet.alpha_composite(im, (x, 8))
        x -= 12
    ImageDraw.Draw(sheet).text((x - 26, 44), "1x", fill=(200, 200, 200, 255), font=font(15))
    sheet.convert("RGB").save(path)
    print("wrote", path)


def masks_preview(path):
    art = Art()
    rows = []
    for fam in FAMILIES:
        for height in HEIGHTS:
            for kind in ("window", "winframe"):
                strip = Image.new("RGBA", (16 * (TILE + 2), TILE), (0, 0, 0, 0))
                for m in range(16):
                    strip.alpha_composite(art.floor(",", m, 0), (m * (TILE + 2), 0))
                    strip.alpha_composite(art.new[state_name(fam, kind, height, m)], (m * (TILE + 2), 0))
                rows.append((state_name(fam, kind, height, "0..15"), [("", strip)]))
        strip = Image.new("RGBA", (4 * (TILE + 2), TILE), (0, 0, 0, 0))
        for i, d in enumerate(SILL_DIRS):
            strip.alpha_composite(art.floor(",", i, 0), (i * (TILE + 2), 0))
            strip.alpha_composite(art.new[f"{fam}_sill{d}"], (i * (TILE + 2), 0))
        rows.append((f"{fam}_sill1, 2, 4, 8 (alone)", [("", strip)]))
    labelled_rows(rows, "Every state, on a wood floor (4x)").convert("RGB").save(path)
    print("wrote", path)


def heights_preview(path):
    """Per family: wall, high, middle, low, wall in an east-west and a
    north-south run, glazed and as empty frames, each window labelled, then
    a middle window with its south sill and one with its east sill."""
    art = Art()
    order = ("high", "", "low")
    small = font(15)
    rows = []
    actual = []
    for fam in FAMILIES:
        cells = []
        for ch, what in (("G", "glazed"), ("F", "empty frames")):
            ew = render_scene(art, fam, [".......", ".W" + ch * 3 + "W.", ",,,,,,,"],
                              heights={(2 + i, 1): h for i, h in enumerate(order)})
            ns = render_scene(art, fam, ["..W,", "..%s," % ch, "..%s," % ch, "..%s," % ch, "..W,"],
                              heights={(2, 1 + i): h for i, h in enumerate(order)})
            actual += [ew, ns]
            for im, spots in ((ew, [((2 + i) * TILE * SCALE + 8, 8) for i in range(3)]),
                              (ns, [(8, (1 + i) * TILE * SCALE + 8) for i in range(3)])):
                big = im.resize((im.width * SCALE, im.height * SCALE), Image.NEAREST)
                draw = ImageDraw.Draw(big)
                for (x, y), h in zip(spots, order):
                    draw.text((x, y), h or "middle", fill=(255, 255, 255, 255), font=small,
                              stroke_width=2, stroke_fill=(0, 0, 0, 255))
                cells.append((big, im.width))
        sew = render_scene(art, fam, [".....", ".WGW.", ",,,,,"], sills={(2, 1): S})
        sns = render_scene(art, fam, ["..W,", "..G,", "..W,"], sills={(2, 1): E})
        actual += [sew, sns]
        for im, text in ((sew, "middle + south sill"), (sns, "middle + east sill")):
            big = im.resize((im.width * SCALE, im.height * SCALE), Image.NEAREST)
            ImageDraw.Draw(big).text((8, 8), text, fill=(255, 255, 255, 255), font=small,
                                     stroke_width=2, stroke_fill=(0, 0, 0, 255))
            cells.append((big, im.width))
        # labelled_rows scales by SCALE, so place the already scaled images by hand.
        rows.append((fam, cells))
    pad, gap = 16, 24
    width = pad * 2 + max(sum(big.width for big, _ in cells) + gap * (len(cells) - 1) for _, cells in rows)
    height = pad + 34 + sum(34 + max(big.height for big, _ in cells) + gap for _, cells in rows) + 5 * TILE + 40
    sheet = Image.new("RGBA", (width, height), (38, 40, 44, 255))
    draw = ImageDraw.Draw(sheet)
    draw.text((pad, pad), "Window heights: high, middle, low (4x) - east-west and north-south runs, glazed then empty frames, then middle windows with a sill",
              fill=(240, 240, 240, 255), font=font(22))
    y = pad + 34
    for fam, cells in rows:
        draw.text((pad, y), fam, fill=(255, 214, 130, 255), font=font(22))
        y += 34
        x = pad
        for big, _ in cells:
            sheet.alpha_composite(big, (x, y))
            x += big.width + gap
        y += max(big.height for big, _ in cells) + gap
    draw.text((pad, y), "1x", fill=(200, 200, 200, 255), font=small)
    x = pad + 30
    for im in actual:
        sheet.alpha_composite(im, (x, y))
        x += im.width + 12
    sheet.convert("RGB").save(path)
    print("wrote", path)


def main():
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("--check", action="store_true", help="verify the committed sheet")
    ap.add_argument("--preview", metavar="PNG", help="write a labelled 4x review sheet")
    ap.add_argument("--masks", metavar="PNG", help="write a 4x sheet of every state")
    ap.add_argument("--heights", metavar="PNG", help="write a 4x sheet comparing the three window heights")
    args = ap.parse_args()
    if args.check:
        return check()
    if args.preview or args.masks or args.heights:
        if args.heights:
            heights_preview(args.heights)
        if args.preview:
            preview(args.preview)
        if args.masks:
            masks_preview(args.masks)
        return 0
    write_dmi(OUT)
    print("wrote", OUT)
    return 0


if __name__ == "__main__":
    sys.exit(main())
