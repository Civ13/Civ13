#!/usr/bin/env python3
"""Casements and shutters for the joined full-tile windows.

Writes icons/obj/doors/window_fittings_joined.dmi. Each state is an overlay
for one joined window opening of icons/obj/windows_joined.dmi; the geometry
is imported from create_joined_windows.py, so a fitting lines up with its
opening pixel for pixel. Only the fitting is drawn, the rest is transparent.

States, for kind in KINDS (casement, shutters_wood, shutters_iron), height in
"", "_high", "_low" and mask in MASKS (the join masks that take a window):

  {kind}{height}{mask}          shut
  {kind}{height}{mask}open      open
  {kind}{height}{mask}opening   6 frames, 0.6 s, plays once
  {kind}{height}{mask}closing   the same backwards

Every state has four directions. The direction is the fitting's inside face,
the room side; sashes and leaves hang on the outside.

  - East-west run (masks 0, 4, 8, 12): SOUTH and NORTH are drawn; EAST and
    WEST repeat SOUTH. The wall shows its south face. With the inside to the
    north the fitting hangs on that face: shut it covers the frame, open the
    casement sashes stand out from the jambs and the shutter leaves lie
    folded on the wall beside the opening. With the inside to the south it
    hangs on the hidden north face and is seen through the opening: shut it
    fills the opening inside the frame, open only the leaf edges show at the
    jambs. In a high window, which reaches the wall top, the open sashes and
    the folded leaves also show a little over the far edge of the wall.
  - North-south run (masks 1, 2, 3): EAST and WEST are drawn; SOUTH and
    NORTH repeat EAST. Middle and low windows have an opening on each face:
    the outside one is drawn as hanging on the face, the inside one as seen
    through the opening. The high window is one opening in the wall top;
    its open leaves lie on the outside slope beside it.

A shutter leaf is made of 4 pixel panels and folds to one panel when open,
so the leaves of the wider openings still fit beside them.

Usage:
  python3 tests/sprites/create_joined_window_fittings.py            write the sheet
  python3 tests/sprites/create_joined_window_fittings.py --check    verify the committed sheet
  python3 tests/sprites/create_joined_window_fittings.py --preview out.png
"""
import argparse
import math
import os
import sys

from PIL import Image, ImageDraw

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import create_joined_windows as jw  # noqa: E402
from create_joined_windows import Dmi, ROOT, N, S, E, W  # noqa: E402

OUT = os.path.join(ROOT, "icons", "obj", "doors", "window_fittings_joined.dmi")

KINDS = ("casement", "shutters_wood", "shutters_iron")
MASKS = tuple(m for m in range(16) if not jw.is_corner(m))
DIRS = (S, N, E, W)                 # the order of directions in a DMI
FRAMES = 6
DELAY = 1                           # ticks a frame; 6 frames = 0.6 s
PANEL = 4                           # width of one shutter panel

# Palette of icons/obj/doors/window_fittings.dmi.
OUTLINE = (28, 22, 16, 255)
SASH_DARK = (104, 68, 34, 255)
SASH = (150, 104, 56, 255)
SASH_LIGHT = (184, 136, 80, 255)
SASH_SHINE = (214, 170, 112, 255)
PANE = (150, 198, 226, 165)
PANE_SHADE = (112, 164, 202, 180)
PANE_SHINE = (226, 242, 250, 210)
PLANKS = ((108, 66, 32, 255), (138, 88, 44, 255), (164, 108, 56, 255))
PLANK_LIGHT = (190, 132, 72, 255)
PLANK_DARK = (78, 46, 22, 255)
STRAP_DARK = (38, 40, 48, 255)
STRAP = (62, 64, 74, 255)
STRAP_LIGHT = (98, 102, 112, 255)
STRAP_SHINE = (158, 162, 170, 255)
IRON = (80, 84, 96, 255)
IRON_LIGHT = (108, 112, 124, 255)
IRON_SHADE = (60, 64, 74, 255)
IRON_DARK = (42, 44, 54, 255)
RIVET = (152, 156, 166, 255)


def dim(c, f):
    return (int(c[0] * f), int(c[1] * f), int(c[2] * f), c[3])


def state_base(kind, height, mask):
    return f"{kind}_{height}{mask}" if height else f"{kind}{mask}"


# ------------------------------------------------------------------ faces

class Face:
    """One opening as it shows on one wall face. u runs along the wall; w
    runs across the opening, 0 at the edge nearest the wall top and growing
    outwards, away from the wall. view is 'out' when the fitting hangs on
    this face and 'in' when it is seen through the opening from the room."""

    def __init__(self, px, vertical, u0, u1, base, sign, depth, view,
                 stack_w=None, peek=False):
        self.px = px
        self.vertical = vertical        # the wall runs north-south
        self.u0, self.u1 = u0, u1
        self.base, self.sign = base, sign
        self.depth = depth
        self.view = view
        self.stack_w = stack_w or (0, depth - 1)   # where open leaves lie
        self.peek = peek                # open leaves show over the wall top

    def put(self, u, w, colour):
        v = self.base + self.sign * w
        x, y = (v, u) if self.vertical else (u, v)
        if 0 <= x < 32 and 0 <= y < 32:
            self.px[x, y] = colour


def faces(px, height, mask, inside):
    """The faces to draw for an opening whose room side is inside."""
    run, u0, u1 = jw.opening(mask)
    if run == "ew":
        v0, v1 = {"high": (jw.EW_RAIL_TOP, jw.EW_RAIL_BOTTOM), "": jw.EW_MID, "low": jw.EW_LOW}[height]
        view = "out" if inside == N else "in"
        return [Face(px, False, u0, u1, v0, 1, v1 - v0 + 1, view,
                     peek=(height == "high" and view == "in"))]
    west_out = inside == E              # the outside is the west face
    if height == "high":
        x0, x1 = jw.NS_STILE_W, jw.NS_STILE_E
        depth = x1 - x0 + 1
        if west_out:
            sill = sorted(x1 - x for x in jw.NS_SILL_W)
            return [Face(px, True, u0, u1, x1, -1, depth, "out", stack_w=(sill[0], sill[1]))]
        sill = sorted(x - x0 for x in jw.NS_SILL_E)
        return [Face(px, True, u0, u1, x0, 1, depth, "out", stack_w=(sill[0], sill[1]))]
    if height == "":
        (wx0, wx1), (ex0, ex1) = jw.NS_MID[0][0], jw.NS_MID[1][0]
    else:
        (wx0, wx1), (ex0, ex1) = jw.NS_LOW
    return [Face(px, True, u0, u1, wx1, -1, wx1 - wx0 + 1, "out" if west_out else "in"),
            Face(px, True, u0, u1, ex0, 1, ex1 - ex0 + 1, "in" if west_out else "out")]


# ----------------------------------------------------------------- leaves

def strap_rows(wa, wb):
    return (wa + 2, wb - 2) if wb - wa >= 6 else (wa + 1, wb - 1)


def leaf_out(face, kind, ua, ub, wa, wb, hinge, back=False):
    """A sash or leaf hanging on the face, ua..ub along the wall. hinge is
    -1 when it hangs from ua and 1 from ub. back: its inner side shows."""
    n = ub - ua + 1
    mid = (wa + wb) // 2
    tall = wb - wa >= 6
    rows = strap_rows(wa, wb)
    for u in range(ua, ub + 1):
        i = u - ua if hinge < 0 else ub - u         # 0 at the hinge
        for w in range(wa, wb + 1):
            edge = w in (wa, wb)
            if kind == "casement":
                if w == wa:
                    c = SASH_SHINE
                elif w == wb:
                    c = SASH_DARK
                elif i == 0:
                    c = SASH_LIGHT
                elif n >= 3 and (i == n - 1 or (n >= 8 and i == n // 2)):
                    c = SASH
                elif tall and w == mid and wb - wa <= 9:
                    c = SASH
                elif w == wa + 1:
                    c = PANE_SHADE
                elif (u + w) % 9 in (3, 4):
                    c = PANE_SHINE
                else:
                    c = PANE
            elif kind == "shutters_wood":
                if edge or i == 0:
                    c = OUTLINE
                elif n >= 3 and i == n - 1:
                    c = OUTLINE if hinge > 0 and not back else PLANK_DARK
                elif w in rows and back and tall:
                    c = PLANK_LIGHT                 # the batten on the back
                elif w in rows and not back and i <= max(2, n // 2):
                    c = STRAP if i == 1 else STRAP_DARK
                elif n >= 3 and i % PANEL == 0:
                    c = PLANK_DARK
                else:
                    c = PLANKS[(u * 7 + 3) % 3]
                    if w == wa + 1 and c == PLANKS[2]:
                        c = PLANK_LIGHT
                if i == 0 and w in rows and not back:
                    c = STRAP_SHINE                 # the hinge knuckle
            else:
                if edge or i == 0:
                    c = OUTLINE
                elif n >= 3 and i == n - 1:
                    c = OUTLINE if hinge > 0 and not back else IRON_DARK
                elif n >= 3 and i % PANEL == 0:
                    c = IRON_DARK
                elif w in rows and (i % PANEL == 1 or n == 2):
                    c = RIVET
                elif w == wa + 1:
                    c = IRON_LIGHT
                elif w == wb - 1 or (tall and w == mid):
                    c = IRON_SHADE
                else:
                    c = IRON
                if i == 0 and w in rows and not back:
                    c = STRAP_LIGHT
            face.put(u, w, c)


def leaf_in(face, kind, ua, ub, hinge, latch=False):
    """A sash or leaf on the far side, seen through the opening: it shows
    only inside the frame, in the shade of the reveal."""
    wa, wb = 1, face.depth - 2
    n = ub - ua + 1
    mid = (wa + wb) // 2
    for u in range(ua, ub + 1):
        i = u - ua if hinge < 0 else ub - u
        free = i == n - 1
        for w in range(wa, wb + 1):
            if kind == "casement":
                if free:
                    c = dim(SASH, 0.85)
                    if latch and w == mid:
                        c = OUTLINE
                elif wb - wa >= 4 and w == mid:
                    c = dim(SASH, 0.85)
                elif n >= 7 and i == n // 2 - 1:
                    c = dim(SASH, 0.85)
                elif w == wa:
                    c = PANE_SHADE
                elif (u + w) % 9 in (3, 4):
                    c = PANE_SHINE
                else:
                    c = PANE
            elif kind == "shutters_wood":
                if free:
                    c = dim(PLANK_DARK, 0.7)
                elif w == wa:
                    c = dim(PLANKS[0], 0.55)
                elif wb - wa >= 4 and w in (wa + 1, wb - 1):
                    c = dim(PLANKS[2], 0.85)        # the battens
                else:
                    c = dim(PLANKS[(u * 7 + 3) % 3], 0.72)
            else:
                if free:
                    c = dim(IRON_DARK, 0.8)
                elif w == wa:
                    c = IRON_DARK
                elif w == mid and i % PANEL == 1:
                    c = dim(RIVET, 0.8)
                elif wb - wa >= 4 and w == wb:
                    c = dim(IRON_SHADE, 0.85)
                else:
                    c = dim(IRON, 0.8)
            face.put(u, w, c)


def edge_in(face, kind, u, step, thick):
    """The edge of an open leaf at a jamb, seen through the opening."""
    cols = {"casement": (SASH, PANE_SHADE),
            "shutters_wood": (PLANK_DARK, dim(PLANKS[1], 0.72)),
            "shutters_iron": (IRON_DARK, IRON_SHADE)}[kind]
    for k in range(thick):
        for w in range(1, face.depth - 1):
            face.put(u + step * k, w, cols[k])


def draw_face(face, kind, t):
    """t: 0 shut .. 1 open."""
    u0, u1, depth = face.u0, face.u1, face.depth
    length = u1 - u0 + 1
    la = length // 2                    # the leaf hung at u0; the other gets the rest
    lb = length - la
    casement = kind == "casement"
    angle = t * (math.pi / 2 if casement else math.pi)
    cos, sin = math.cos(angle), math.sin(angle)

    if face.view == "out":
        if casement:
            reach = round(min(la, 4) * sin)         # how far it stands out
            for hinge, at, full in ((-1, u0, la), (1, u1, lb)):
                cw = max(3 if full >= 8 else 2, round(full * cos)) if t else full
                a, b = (at, at + cw - 1) if hinge < 0 else (at - cw + 1, at)
                leaf_out(face, kind, a, b, 0, depth - 1 + reach, hinge)
            return
        for hinge, at, full in ((-1, u0, la), (1, u1, lb)):
            if cos >= 0:                # still over the opening
                cw = max(1, round(full * cos)) if t else full
                lift = 1 if sin > 0.5 else 0
                a, b = (at, at + cw - 1) if hinge < 0 else (at - cw + 1, at)
                leaf_out(face, kind, a, b, lift, depth - 1 + lift, hinge)
            else:                       # folding back onto the wall
                cw = max(1, round(min(full, PANEL) * -cos))
                wa, wb = face.stack_w
                lift = 1 if sin > 0.5 and face.stack_w[0] == 0 else 0
                a, b = (at - cw, at - 1) if hinge < 0 else (at + 1, at + cw)
                leaf_out(face, kind, a, b, wa + lift, wb + lift, -hinge, back=True)
        return

    # Seen through the opening: only what is inside the frame shows.
    i0, i1 = u0 + 1, u1 - 1
    ilen = i1 - i0 + 1
    ia = ilen // 2
    ib = ilen - ia
    thick = 1 if ilen <= 8 else 2
    c = max(cos, 0.0)
    for hinge, at, full in ((-1, i0, ia), (1, i1, ib)):
        cw = round(full * c) if t else full
        if cw <= thick:
            edge_in(face, kind, at, -hinge, thick)
        elif hinge < 0:
            leaf_in(face, kind, at, at + cw - 1, hinge)
        else:
            leaf_in(face, kind, at - cw + 1, at, hinge, latch=casement and not t)
    if face.peek:
        # A high window reaches the wall top, so what swings out behind it
        # shows over the far edge of the wall.
        if casement and sin > 0.8:
            for u in (u0, u1):
                face.put(u, -1, SASH)
                face.put(u, -2, SASH_LIGHT)
        elif not casement and cos < -0.8:
            lightc = PLANK_LIGHT if kind == "shutters_wood" else IRON_LIGHT
            for at, step, full in ((u0, -1, la), (u1, 1, lb)):
                for k in range(1, min(full, PANEL) + 1):
                    face.put(at + step * k, -2, OUTLINE if k == min(full, PANEL) else lightc)


def draw(kind, height, mask, inside, t):
    im = Image.new("RGBA", (32, 32), (0, 0, 0, 0))
    for face in faces(im.load(), height, mask, inside):
        draw_face(face, kind, t)
    return im


def drawn_dir(mask, d):
    """The direction whose picture direction d shows."""
    if jw.opening(mask)[0] == "ew":
        return d if d in (S, N) else S
    return d if d in (E, W) else E


def build_states():
    """[(name, frames in DMI order (frame by frame, each S N E W), animated)]"""
    steps = [(i + 1) / (FRAMES + 1) for i in range(FRAMES)]
    states = []
    for kind in KINDS:
        for height in jw.HEIGHTS:
            for mask in MASKS:
                base = state_base(kind, height, mask)

                def pictures(t):
                    made = {d: draw(kind, height, mask, d, t) for d in set(drawn_dir(mask, d) for d in DIRS)}
                    return [made[drawn_dir(mask, d)] for d in DIRS]

                states.append((base, pictures(0.0), False))
                states.append((base + "open", pictures(1.0), False))
                opening = [pictures(t) for t in steps]
                states.append((base + "opening", [im for fr in opening for im in fr], True))
                states.append((base + "closing", [im for fr in reversed(opening) for im in fr], True))
    return states


def write_dmi(path):
    dmi = Dmi(32, 32)
    for name, frames, animated in build_states():
        st = dmi.state(name, dirs=4, loop=1 if animated else 0)
        st.frames = list(frames)
        st.delays = [DELAY] * FRAMES if animated else []
    dmi.to_file(path)


def check():
    want = build_states()
    if not os.path.exists(OUT):
        print("window_fittings_joined.dmi is missing")
        return 1
    have = Dmi.from_file(OUT)
    bad = []
    if [s.name for s in have.states] != [n for n, _, _ in want]:
        bad.append("state list differs")
    else:
        for s, (name, frames, animated) in zip(have.states, want):
            ok = (s.dirs == 4 and len(s.frames) == len(frames)
                  and s.loop == (1 if animated else 0)
                  and (not animated or list(s.delays) == [DELAY] * FRAMES)
                  and all(a.tobytes() == b.tobytes() for a, b in zip(s.frames, frames)))
            if not ok:
                bad.append(name)
    if bad:
        print("window_fittings_joined.dmi is stale:", ", ".join(bad[:20]))
        return 1
    print(f"window_fittings_joined.dmi ok ({len(want)} states)")
    return 0


# ---------------------------------------------------------------- preview

TILE = jw.TILE
SCALE = jw.SCALE
ORDER = ("high", "", "low")
DIR_NAME = {S: "south", N: "north", E: "east", W: "west"}


def scene(art, fam, kind, vertical, inside, t, masks=None, frames="F"):
    """A wall run with one window of each height (or of each given mask at
    middle height) and its fitting. The room, a wood floor, is on the inside."""
    if vertical:
        left, right = (".", ",") if inside == E else (",", ".")
        if masks:
            rows, spots = [], []
            for chunk in masks:
                rows.append(left + "." + right)
                for ch in chunk:
                    if ch != "W":
                        spots.append((1, len(rows)))
                    rows.append(left + (ch if ch == "W" else frames) + right)
            rows.append(left + "." + right)
        else:
            rows = [left + ch + right for ch in "W" + frames * 3 + "W"]
            spots = [(1, 1 + i) for i in range(3)]
    else:
        if masks:
            line, spots = ".", []
            for chunk in masks:
                for ch in chunk:
                    if ch != "W":
                        spots.append((len(line), 1))
                    line += ch if ch == "W" else frames
                line += "."
        else:
            line = "W" + frames * 3 + "W"
            spots = [(1 + i, 1) for i in range(3)]
        far, near = (".", ",") if inside == S else (",", ".")
        rows = [far * len(line), line, near * len(line)]
    heights = {} if masks else {p: h for p, h in zip(spots, ORDER)}
    im = jw.render_scene(art, fam, rows, heights=heights)
    solid = "WGFgf"

    def at(x, y):
        return rows[y][x] if 0 <= y < len(rows) and 0 <= x < len(rows[0]) else "."

    for x, y in spots:
        mask = ((N if at(x, y - 1) in solid else 0) | (S if at(x, y + 1) in solid else 0)
                | (E if at(x + 1, y) in solid else 0) | (W if at(x - 1, y) in solid else 0))
        im.alpha_composite(draw(kind, heights.get((x, y), ""), mask, inside, t), (x * TILE, y * TILE))
    return im


def preview(path):
    art = jw.Art()
    big, small = jw.font(22), jw.font(15)
    pad, gap = 16, 20
    blocks = []                         # (label, [(caption, image)])
    fams = {"casement": "woodwall", "shutters_wood": "new_brick", "shutters_iron": "new_stonebrick"}
    for kind in KINDS:
        fam = fams[kind]
        for vertical, sides in ((False, (S, N)), (True, (E, W))):
            cells = []
            for inside in sides:
                for t, word in ((0.0, "shut"), (1.0, "open")):
                    cells.append((f"{word}, inside {DIR_NAME[inside]}",
                                  scene(art, fam, kind, vertical, inside, t)))
            # the same on glazed windows for the shutters, which may cover one
            if kind != "casement":
                for inside in sides:
                    cells.append((f"shut on glazed, inside {DIR_NAME[inside]}",
                                  scene(art, fam, kind, vertical, inside, 0.0, frames="G")))
            run = "north-south run" if vertical else "east-west run"
            order = "top to bottom" if vertical else "left to right"
            blocks.append((f"{kind} on {fam}, {run}: high, middle, low {order}; wood floor = inside", cells))
    for kind in KINDS:
        cells = []
        for inside in (S, N):
            for t, word in ((0.0, "shut"), (1.0, "open")):
                cells.append((f"{word}, inside {DIR_NAME[inside]}: masks 0, 4+8, 12",
                              scene(art, "woodwall", kind, False, inside, t, masks=["F", "FF", "WFW"])))
        blocks.append((f"{kind}, other join masks, east-west, middle height", cells))
        cells = []
        for inside in (E, W):
            for t, word in ((0.0, "shut"), (1.0, "open")):
                cells.append((f"{word}, in. {DIR_NAME[inside]}: 0, 2+1, 3",
                              scene(art, "woodwall", kind, True, inside, t, masks=["F", "FF", "WFW"])))
        blocks.append((f"{kind}, other join masks, north-south, middle height", cells))
    # opening animations, frame by frame
    for vertical, inside, mask in ((False, N, 12), (False, S, 12), (True, E, 3)):
        cells = []
        for kind in KINDS:
            for height in ORDER:
                strip = Image.new("RGBA", ((FRAMES + 2) * (TILE + 1), TILE), (0, 0, 0, 0))
                ts = [0.0] + [(i + 1) / (FRAMES + 1) for i in range(FRAMES)] + [1.0]
                for i, t in enumerate(ts):
                    tile = art.floor(",", i, 0)
                    tile.alpha_composite(art.new[jw.state_name("woodwall", "winframe", height, mask)])
                    tile.alpha_composite(draw(kind, height, mask, inside, t))
                    strip.alpha_composite(tile, (i * (TILE + 1), 0))
                cells.append((f"{kind} {height or 'middle'}", strip))
        blocks.append((f"shut, the 6 opening frames, open - mask {mask}, inside {DIR_NAME[inside]}", cells[:5]))
        blocks.append(("", cells[5:]))

    width = pad * 2 + max(sum(im.width * SCALE for _, im in cells) + gap * (len(cells) - 1) for _, cells in blocks)
    height = pad + 40 + sum(34 + 22 + max(im.height for _, im in cells) * SCALE + gap for _, cells in blocks)
    sheet = Image.new("RGBA", (width, height), (38, 40, 44, 255))
    d = ImageDraw.Draw(sheet)
    d.text((pad, pad), "Joined window fittings - icons/obj/doors/window_fittings_joined.dmi (4x)",
           fill=(240, 240, 240, 255), font=big)
    y = pad + 40
    for label, cells in blocks:
        d.text((pad, y), label, fill=(255, 214, 130, 255), font=big)
        y += 34
        x = pad
        for caption, im in cells:
            d.text((x, y), caption, fill=(200, 200, 200, 255), font=small)
            sheet.alpha_composite(im.resize((im.width * SCALE, im.height * SCALE), Image.NEAREST), (x, y + 22))
            x += im.width * SCALE + gap
        y += 22 + max(im.height for _, im in cells) * SCALE + gap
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
