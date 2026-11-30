"""Script-drawn flood walls, barriers and culverts for icons/obj/flood_works.dmi.

Every pixel is placed by this script from fixed palettes (Pillow only); no
external or generated artwork. It is the same family as create_sewers.py,
create_flood_defences.py and create_aqueducts.py and takes its stone, brick,
concrete, iron, earth and water colours and its small drawing helpers from
them, so the sheets sit together. The pieces are transparent outside the
drawn work and the light comes from the upper left.

States, all 32x32, 1 dir and 1 frame:

  flood_wall_stone0 .. 15     A mortared dressed-stone flood wall about waist
                              to chest high, in the game's 3/4 view: a line
                              of pale coping stones on top and three courses
                              of stone showing on the south face.
  flood_wall_concrete0 .. 15  A modern cast-concrete flood wall, two pixels
                              taller: a slim cap, smooth grey panels with a
                              joint every 16px and two rows of formwork
                              tie-holes.
  flood_barrier0 .. 15        A modern demountable flood barrier, fitted:
                              four aluminium stop-logs slotted between dark
                              steel posts. Every tile has its post at the
                              centre, standing on a base plate.
  flood_barrier_stowed        The same spot with the barrier taken down: the
                              steel base plate lying flush in the ground with
                              its square post socket and four bolts. Flat.
  culvert_stone               A Classical stone culvert seen from above: a
                              stone headwall with a dark arched mouth at the
                              north end of a short cut in the ground, and a
                              wet trickle running away to the south.
  culvert_stone_clogged       The same with the mouth choked with silt, twigs
                              and rag and the cut gone to drying mud.
  culvert_iron                An Industrial corrugated iron pipe culvert: a
                              round ribbed galvanised pipe mouth coming out
                              of an earth bank into the same cut.
  culvert_iron_clogged        The same, choked.
  retention_pond0             A retention pond, dry: a shallow basin dug over
                              most of the tile, seen from above. A ragged cut
                              edge, a trodden rim of packed spoil, earth and
                              clay banks (the far, north bank shows more of
                              its slope), a damp mud bottom and a few stones.
  retention_pond1 .. 3        The same basin holding storm water: a third
                              full (a film over the bottom, the stones still
                              dry), two thirds (up the foot of the banks) and
                              full (to the top of the banks; the rim stays
                              dry). The water is the floodwater of
                              icons/effects/floodwater.dmi - bands 2, 3 and 4
                              of create_floodwater.py on the first frame of
                              the shared ripple - laid over the bed, so a
                              pond matches flood water standing next to it.

The number on a wall or barrier state is the junction bitmask of sewers.dmi
and aqueducts.dmi: the cardinal neighbours it joins, in BYOND dir values
(NORTH=1, SOUTH=2, EAST=4, WEST=8). So 12 runs east-west, 3 north-south, 15
is the cross and 0 is a lone pier (for the barrier, a lone post). A joined
side is drawn right up to the tile edge, so a line of pieces has no gaps; a
side that is not joined keeps 1px of the tile clear, and so do the left,
right and bottom of the flat pieces. `--check` enforces both, and that the
border of a joined side is the same on every piece of a family.

How the walls are projected. The top of a wall is a band on the tile
(rows for an east-west run, columns for a north-south one) and the south face
hangs below it for the height of the wall. A north-south run shows only its
top, running the full height of the tile, and hides the face of the run it
meets; its own face shows where it ends to the south.

Run with Pillow to rewrite icons/obj/flood_works.dmi (safe to rerun).
`--out <dmi>` writes the sheet somewhere else, `--preview <png>` writes a 4x
review sheet with every state on grass and dirt and sample scenes (a wall
line with a corner and a T in stone and in concrete, a barrier line with a
stowed gap, the culverts at ditches), `--pond-preview <png>` writes a 4x
sheet of the four retention pond states beside flood1 and ditch0, `--check`
only verifies that the committed sheet is what this script draws. Released under Civ13 AGPL-3.0.
"""
import math
import sys
from pathlib import Path
from PIL import Image, ImageDraw

sys.path.insert(0, str(Path(__file__).resolve().parent))
from create_water_animation import SIZE, pattern, write_dmi  # noqa: E402
import create_floodwater as floodwater  # noqa: E402
from create_sewers import (  # noqa: E402
    BANK_LIT, BANK_SHADE, CHIP, CLEAR, CLEAR_GLINT, CLEAR_SHADE, CONCRETE, DARK, EAST, FOOT_LIT, FOOT_SHADE, IRON,
    MORTAR, MUD, NORTH, RAG, RIM, SHADOW, SILT, SLAB, SLAB_SHADE, SLOT, SOUTH, STICK, WEST, WET, borders,
    check_sheet, ditch,
    fill_box, ground_tiles, image, noise, option, pixels, rod)
from create_flood_defences import STONE_FOOT  # noqa: E402
from create_aqueducts import LEAD, SOLDER  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
SHEET = ROOT / 'icons/obj/flood_works.dmi'

MARGIN = 1                               # clear pixels on a side that is not joined
MASKS = range(16)
ONE = {'dirs': '1', 'frames': '1'}

# Each wall: the columns of a north-south run, the rows of the top of an
# east-west run, and the rows of south face under it. All three stand on
# row 25, so a line of mixed pieces keeps one foot line.
STONE_X, STONE_T, STONE_H = (12, 19), (10, 15), 10
CONC_X, CONC_T, CONC_H = (13, 18), (9, 13), 12
BAR_X, BAR_T, BAR_H = (15, 16), (12, 13), 12
POST_X, POST_T = (14, 17), (10, 13)      # the steel post of a barrier tile
FOOT_ROW = 25

CAP_LIT = (212, 212, 204)                # the lit arris of a concrete cap
TIE_HOLE = IRON[3]
PANEL_JOINT = 16                         # a concrete panel, and its joint column
TIE_EVERY = 8
EAST_SHADOW = (105, 70, 38)             # the shadow east of a wall, by distance
CULVERT_WATER = set(CLEAR) | {CLEAR_SHADE, CLEAR_GLINT}


# -------------------------------------------------------------------- shape

def wall_shape(mask, xs, ts, height):
    """(top(x, y), face(x, y)) for a junction piece. Joined arms carry on past
    the tile edge, so the shading does not change at a join. face() is 0 off
    the south face, else the row of the face counted down from the top."""
    x0, x1 = xs
    t0, t1 = ts

    def top(x, y):
        if x0 <= x <= x1 and t0 <= y <= t1:
            return True
        if x0 <= x <= x1:
            return bool(mask & NORTH) if y < t0 else bool(mask & SOUTH)
        if t0 <= y <= t1:
            return bool(mask & WEST) if x < x0 else bool(mask & EAST)
        return False

    def face(x, y):
        if top(x, y):
            return 0
        for k in range(1, height + 1):
            if top(x, y - k):
                return k
        return 0
    return top, face


def arm_joint(x, y, xs, ts, every, lead=0):
    """True on the joint lines across the arms of a top: one where each arm
    leaves the centre block (unless lead is set) and then one every `every`."""
    x0, x1 = xs
    t0, t1 = ts
    if x0 <= x <= x1 and t0 <= y <= t1:
        return False
    if x0 <= x <= x1:
        d = t0 - 1 - y if y < t0 else y - t1 - 1
    else:
        d = x0 - 1 - x if x < x0 else x - x1 - 1
    return (d + lead) % every == 0


def cast_shadows(px):
    """The wall's shadow on the ground: a line under the south face and a
    soft edge down the east side."""
    solid = set(px)
    for y in range(SIZE):
        for x in range(SIZE):
            if (x, y) in solid:
                continue
            if (x, y - 1) in solid:
                px[(x, y)] = SHADOW + (110,)
            else:
                for reach, alpha in enumerate(EAST_SHADOW, 1):
                    if (x - reach, y) in solid:
                        px[(x, y)] = SHADOW + (alpha,)
                        break


# --------------------------------------------------------------- stone wall

def flood_wall_stone(mask):
    top, face = wall_shape(mask, STONE_X, STONE_T, STONE_H)
    px = {}
    for y in range(SIZE):
        for x in range(SIZE):
            if top(x, y):
                # the coping: pale dressed stones, lit along the north and west
                if arm_joint(x, y, STONE_X, STONE_T, 8):
                    c = SLAB_SHADE
                elif not top(x, y - 1) or not top(x - 1, y):
                    c = SLAB[0]
                elif not top(x + 1, y) or not top(x, y + 1):
                    c = SLAB[2]
                else:
                    grain = noise(x, y, 811)
                    c = SLAB[0] if grain < 0.12 else SLAB[2] if grain > 0.93 else SLAB[1]
                px[(x, y)] = c
                continue
            k = face(x, y)
            if not k:
                continue
            if k == 1:
                c = MORTAR                               # the shadow under the coping
            elif k == STONE_H:
                c = STONE_FOOT
            else:
                course, row = divmod(k - 2, 3)
                along = x + 4 * (course % 2)
                if row == 2 or along % 8 == 3:
                    c = MORTAR
                else:
                    dull = noise((along + 4) // 8, course, 823) < 0.3
                    c = (SLAB[2], SLAB[3], SLAB_SHADE)[row + dull]
                    if noise(x, y, 827) < 0.05:
                        c = CHIP
            if k > 1:
                if not face(x - 1, y) and not top(x - 1, y):
                    c = SLAB[1]                          # the lit west end
                elif not face(x + 1, y) and not top(x + 1, y):
                    c = SLAB_SHADE
            px[(x, y)] = c
    cast_shadows(px)
    return image(px)


# ------------------------------------------------------------ concrete wall

def flood_wall_concrete(mask):
    top, face = wall_shape(mask, CONC_X, CONC_T, CONC_H)
    x0, x1 = CONC_X
    px = {}
    for y in range(SIZE):
        for x in range(SIZE):
            if top(x, y):
                in_x = x0 <= x <= x1
                if (not in_x and x % PANEL_JOINT == 7) or (in_x and not CONC_T[0] <= y <= CONC_T[1]
                                                          and y % PANEL_JOINT == 7):
                    c = CONCRETE[2]
                elif not top(x, y - 1) or not top(x - 1, y):
                    c = CAP_LIT
                elif not top(x + 1, y) or not top(x, y + 1):
                    c = CONCRETE[1]
                else:
                    c = CONCRETE[0]
                px[(x, y)] = c
                continue
            k = face(x, y)
            if not k:
                continue
            if k == 1:
                c = CONCRETE[1]                          # the front of the cap
            elif k == 2:
                c = CONCRETE[3]                          # and its shadow
            elif k == CONC_H:
                c = CONCRETE[3]
            elif x % PANEL_JOINT == 7:
                c = CONCRETE[3]
            elif k in (5, 9) and x % TIE_EVERY == 3:
                c = TIE_HOLE
            elif k in (6, 10) and x % TIE_EVERY == 3:
                c = CONCRETE[1]                          # the lit lip of the hole
            else:
                c = CONCRETE[2]
                stain = noise(x, k, 853)
                if stain < 0.05:
                    c = CONCRETE[1]
                elif k >= CONC_H - 2 and noise(x // 2, k, 857) < 0.35:
                    c = CONCRETE[3]                      # damp along the foot
            if k > 2:
                if not face(x - 1, y) and not top(x - 1, y):
                    c = CONCRETE[1]
                elif not face(x + 1, y) and not top(x + 1, y):
                    c = CONCRETE[3]
            px[(x, y)] = c
    cast_shadows(px)
    return image(px)


# ------------------------------------------------------------------ barrier

def flood_barrier(mask):
    top, face = wall_shape(mask, BAR_X, BAR_T, BAR_H)
    px = {}
    for y in range(SIZE):
        for x in range(SIZE):
            if top(x, y):
                # the top edge of the upper stop-log
                px[(x, y)] = SOLDER[0] if not top(x, y - 1) or not top(x - 1, y) else SOLDER[2]
                continue
            k = face(x, y)
            if k:
                # four stop-logs, each a bright lip, its face and the seam
                px[(x, y)] = (SOLDER[0], SOLDER[1], LEAD[2])[(k - 1) % 3]
    # the post: a square steel head and its south side down to the base plate
    (p0, p1), (pt0, pt1) = POST_X, POST_T
    for y in range(pt0, FOOT_ROW + 1):
        for x in range(p0, p1 + 1):
            if y > pt1 and top(x, y):
                continue                                 # a run coming south hides it
            if y <= pt1:
                c = SOLDER[2] if y == pt0 or x == p0 else IRON[1] if y == pt1 or x == p1 else IRON[0]
            elif y == pt1 + 1:
                c = IRON[3]
            else:
                c = IRON[0] if x == p0 else IRON[2] if x == p1 else IRON[1]
                if y in (pt1 + 4, FOOT_ROW - 3) and p0 < x < p1:
                    c = IRON[3]                          # the clamp bolts
            px[(x, y)] = c
    # the stop-log guides either side of the post, and the base plate
    for y in range(BAR_T[1] + 1, FOOT_ROW + 1):
        for x in (p0 - 1, p1 + 1):
            if (x, y) in px and not top(x, y):
                px[(x, y)] = IRON[2]
    for x in range(p0 - 2, p1 + 3):
        if not top(x, FOOT_ROW):
            px[(x, FOOT_ROW)] = IRON[0] if x <= p0 else IRON[2]
        if not top(x, FOOT_ROW + 1):
            px[(x, FOOT_ROW + 1)] = IRON[3]
    cast_shadows(px)
    return image(px)


PLATE = (10, 14, 21, 25)                 # the base plate, x0 y0 x1 y1
SOCKET = (14, 18, 17, 21)


def flood_barrier_stowed():
    px = {}
    x0, y0, x1, y1 = PLATE
    for y in range(y0, y1 + 1):
        for x in range(x0, x1 + 1):
            c = IRON[1]
            if (x + 2 * y) % 4 == 0:
                c = IRON[0]                              # the tread pattern
            if x == x0 or y == y0:
                c = LEAD[1]
            elif x == x1 or y == y1:
                c = IRON[3]
            px[(x, y)] = c
    # the sill groove the bottom stop-log sits in, across the plate
    for x in range(x0 + 1, x1):
        px[(x, 19)] = IRON[3]
        px[(x, 20)] = IRON[2]
    # the post socket: a dark square hole, its far lip in shadow
    sx0, sy0, sx1, sy1 = SOCKET
    fill_box(px, sx0 - 1, sy0 - 1, sx1 + 1, sy1 + 1, IRON[2])
    fill_box(px, sx0, sy0, sx1, sy1, SLOT)
    for x in range(sx0, sx1 + 1):
        px[(x, sy0)] = SHADOW
        px[(x, sy1 + 1)] = LEAD[1]
    for y in range(sy0, sy1 + 1):
        px[(sx0, y)] = SHADOW
        px[(sx1 + 1, y)] = LEAD[1]
    for bx, by in ((x0 + 2, y0 + 2), (x1 - 2, y0 + 2), (x0 + 2, y1 - 2), (x1 - 2, y1 - 2)):
        px[(bx, by)] = SOLDER[0]
        px[(bx + 1, by)] = IRON[3]
        px[(bx, by + 1)] = IRON[3]
    # a thin shadow line: the plate is let into the ground, not standing on it
    for x in range(x0, x1 + 1):
        px[(x, y1 + 1)] = SHADOW + (70,)
    return image(px)


# ----------------------------------------------------------------- culverts

CUT_MID = 15.5
CUT_HALF = 7.0                           # half the width of the scoured basin
CUT_ROWS = (7, 25)                       # the basin under the mouth
CUT_ROUND = 20                           # from here its south end closes in a curve
TRICKLE_END = 30                         # the last row of the trickle on the ground
MOUTH = (15.5, 13.0)                     # where the arch springs / the pipe centre
ARCH_R = 4.0
PIPE_R = (5.6, 4.1)                      # outside and inside of the iron pipe
MOUTH_FOOT = 17                          # last row of the mouth


def cut_depth(x, y):
    """How far (x, y) is inside the basin, in pixels; negative outside."""
    half = CUT_HALF
    if y > CUT_ROUND:
        t = (y - CUT_ROUND) / (CUT_ROWS[1] + 0.5 - CUT_ROUND)
        if t >= 1:
            return -1.0
        half = CUT_HALF * math.sqrt(1 - t * t)
    return min(half - abs(x - CUT_MID), (CUT_ROWS[1] + 1 - y) * 0.9)


def trickle_mid(y):
    return CUT_MID + 1.3 * math.sin(y * 0.55 + 0.6)


def cut(px, clogged):
    """The scoured basin the culvert empties into, with earth banks and a
    mud floor, and the trickle that leaves it over the ground to the south."""
    for y in range(CUT_ROWS[0], CUT_ROWS[1] + 1):
        for x in range(SIZE):
            d = cut_depth(x, y)
            if d < 0:
                continue
            off = x - CUT_MID
            # the west bank faces away from the light, the south end toward it
            shaded = off < 0 and CUT_HALF - abs(off) <= d + 0.01
            grain = noise(x, y, 911)
            if d < 1:
                c = RIM[1] if (grain < 0.45) != shaded else RIM[0]
            elif d < 2:
                c = (BANK_SHADE if shaded else BANK_LIT)[grain < 0.4]
            elif d < 3:
                c = FOOT_SHADE if shaded else FOOT_LIT
            else:
                c = MUD[grain < 0.4]
                run = abs(x - trickle_mid(y))
                if clogged:
                    # only damp patches where the water ran
                    if run < 1.7 and noise(x, y // 2, 917) < 0.3:
                        c = WET
                    elif grain > 0.86:
                        c = SILT[1]
                elif run < 1.9:
                    c = CLEAR[0 if grain < 0.55 else 1 if grain < 0.85 else 2]
                    if run >= 1.0 and x > trickle_mid(y):
                        c = CLEAR_SHADE
                    elif noise(x, y, 919) < 0.14:
                        c = CLEAR_GLINT
            px[(x, y)] = c
    # the trickle: over the lip of the basin and away, soaking into the ground
    for y in range(CUT_ROWS[1] - 2, TRICKLE_END + 1):
        mid = int(round(trickle_mid(y)))
        fade = max(0.0, (TRICKLE_END + 1 - y) / 4.0)
        for x in (mid - 1, mid, mid + 1, mid + 2):
            if cut_depth(x, y) >= 3:
                continue
            core = x in (mid, mid + 1)
            if clogged:
                if noise(x, y, 921) < 0.55:
                    px[(x, y)] = WET + (int(120 * min(1.0, fade)),)
            elif core:
                c = CLEAR[1] if x == mid else CLEAR_SHADE
                if noise(x, y, 923) < 0.2:
                    c = CLEAR_GLINT
                px[(x, y)] = c + (int(255 * min(1.0, 0.25 + fade)),)
            else:
                px[(x, y)] = WET + (int(130 * min(1.0, 0.3 + fade)),)


def choke(px, inside, seed):
    """Silt, twigs and rag packed into a mouth and spilling onto the floor."""
    cx, cy = MOUTH
    for y in range(SIZE):
        for x in range(SIZE):
            in_mouth = inside(x, y) and y >= cy - 1.6 + 0.9 * math.sin(x * 1.3)
            fan = y > MOUTH_FOOT and ((x - cx) / 5.2) ** 2 + ((y - MOUTH_FOOT) / 4.6) ** 2 <= 1.0
            if not in_mouth and not fan:
                continue
            grain = noise(x, y, seed)
            tone = 0 if grain < 0.3 else 1 if grain < 0.72 else 2
            if in_mouth and y <= cy:
                tone = min(3, tone + 1)                  # in the shade of the crown
            px[(x, y)] = SILT[tone]
    for (ax, ay, bx, by), c in (((11, 17, 19, 12), STICK[0]), ((13, 19, 20, 15), STICK[1]), ((12, 13, 16, 16), STICK[1]),
                                ((17, 20, 21, 19), STICK[0])):
        rod(px, ax, ay, bx, by, c)
    for (x, y), c in (((14, 15), RAG[0]), ((15, 15), RAG[0]), ((15, 16), RAG[1]), ((14, 16), RAG[1]),
                      ((18, 18), RAG[0]), ((19, 18), RAG[1])):
        px[(x, y)] = c


HEAD_X = (7, 24)                         # the headwall face, in the cut
COPING = (5, 4, 26, 6)                   # and its coping, bedded on the ground either side


def culvert_stone(clogged=False):
    px = {}
    cut(px, clogged)
    cx, cy = MOUTH
    hx0, hx1 = HEAD_X

    def inside(x, y):
        if y > MOUTH_FOOT or abs(x - cx) > ARCH_R:
            return False
        return y >= cy or (x - cx) ** 2 + (y - cy) ** 2 <= ARCH_R * ARCH_R

    def ring(x, y):
        if y > MOUTH_FOOT or inside(x, y):
            return False
        if y >= cy:
            return abs(x - cx) <= ARCH_R + 2
        return (x - cx) ** 2 + (y - cy) ** 2 <= (ARCH_R + 2.2) ** 2

    for y in range(COPING[3] + 1, MOUTH_FOOT + 1):
        k = y - COPING[3]
        for x in range(hx0, hx1 + 1):
            if inside(x, y):
                # dark under the crown, the wet floor of the pipe at the foot
                c = SHADOW if y < cy - 1 else SLOT
                if y >= MOUTH_FOOT - 1 and not clogged:
                    c = CLEAR[1] if noise(x, y, 931) < 0.7 else CLEAR_SHADE
                    if (x, y) == (14, MOUTH_FOOT):
                        c = CLEAR_GLINT
            elif ring(x, y):
                # voussoirs round the arch and the jamb stones under them
                if y >= cy:
                    joint = (y - int(cy)) % 3 == 2
                else:
                    turn = math.degrees(math.atan2(cy - y, x - cx))
                    joint = int(turn + 6) % 36 < 9
                c = MORTAR if joint else SLAB[0] if x < cx and y < cy else SLAB[1]
            elif k == 1:
                c = MORTAR
            else:
                course, row = divmod(k - 2, 3)
                along = x + 4 * (course % 2)
                if row == 2 or along % 8 == 3:
                    c = MORTAR
                else:
                    c = (SLAB[2], SLAB[3])[row]
                    if noise((along + 4) // 8, course, 937) < 0.3:
                        c = (SLAB[3], SLAB_SHADE)[row]
                if x == hx0:
                    c = SLAB[1]
                elif x == hx1:
                    c = SLAB_SHADE
            px[(x, y)] = c
    # the coping, flush with the ground
    x0, y0, x1, y1 = COPING
    for y in range(y0, y1 + 1):
        for x in range(x0, x1 + 1):
            if x % 8 == 3 and y0 < y:
                c = SLAB_SHADE
            elif y == y0 or x == x0:
                c = SLAB[0]
            elif y == y1 or x == x1:
                c = SLAB[2]
            else:
                c = SLAB[0] if noise(x, y, 941) < 0.12 else SLAB[1]
            px[(x, y)] = c
    if clogged:
        choke(px, inside, 943)
    else:
        # the stone sill the water falls from
        for x in range(int(cx - ARCH_R), int(cx + ARCH_R) + 1):
            px[(x, MOUTH_FOOT + 1)] = SLAB[3] if (x % 4) else MORTAR
    return image(px)


BANK_HALF = 9.0                          # half the width of the earth face round the pipe


def culvert_iron(clogged=False):
    px = {}
    cut(px, clogged)
    cx, cy = MOUTH
    outer, inner = PIPE_R

    def inside(x, y):
        return (x - cx) ** 2 + (y - cy) ** 2 <= inner * inner

    # the earth bank at the head of the cut
    for y in range(5, MOUTH_FOOT + 3):
        for x in range(SIZE):
            off = abs(x - CUT_MID)
            if off > BANK_HALF or (y < 7 and off > BANK_HALF - (7 - y)):
                continue
            grain = noise(x, y, 951)
            if y == 5 or off > BANK_HALF - 1:
                c = RIM[grain < 0.5]
            elif y < 8:
                c = BANK_SHADE[grain < 0.4]
            elif y <= MOUTH_FOOT:
                c = FOOT_SHADE if grain < 0.7 else BANK_SHADE[1]
            else:
                continue
            px[(x, y)] = c
    # the pipe: a few ribs of the barrel showing behind the mouth
    for y in range(int(cy - outer) - 3, int(cy)):
        half = outer - (0.6 if y % 2 else 0.0)           # the furrows between the ribs
        for x in range(SIZE):
            if abs(x - cx) <= half:
                edge = abs(x - cx) > half - 1.2
                rib = y % 2 == 0
                c = (SOLDER[1] if rib else LEAD[2])
                if x < cx - 2 and rib:
                    c = SOLDER[0]
                if edge:
                    c = LEAD[1] if x < cx else LEAD[3]
                px[(x, y)] = c
    # the mouth: a rolled galvanised rim, ribbed, round the dark bore
    for y in range(SIZE):
        for x in range(SIZE):
            d = math.hypot(x - cx, y - cy)
            if d > outer:
                continue
            if d > inner:
                turn = math.degrees(math.atan2(y - cy, x - cx)) % 360
                rib = int(turn / 30) % 3 == 0 and d > inner + 0.6     # the corrugations show on the rim
                if 160 <= turn <= 300:                   # the upper left of the ring
                    c = SOLDER[1] if rib else SOLDER[0]
                elif 20 <= turn < 110:
                    c = LEAD[3] if rib else LEAD[2]
                else:
                    c = LEAD[1] if rib else LEAD[0]
            else:
                # the bore: shadow under the crown, ribs catching light lower down
                c = SHADOW if y < cy - 1 else SLOT
                if d > inner - 1.3 and y >= cy - 1 and int(y) % 2 == 0:
                    c = LEAD[3]
                if y >= cy + inner - 2 and not clogged:
                    c = CLEAR[1] if noise(x, y, 953) < 0.7 else CLEAR_SHADE
                    if (x, y) == (15, int(cy + inner) - 1):
                        c = CLEAR_GLINT
            px[(x, y)] = c
    if clogged:
        choke(px, inside, 957)
    else:
        for x in range(13, 19):
            px[(x, MOUTH_FOOT + 2)] = CLEAR[2] if x % 2 else CLEAR[0]
    return image(px)


# ----------------------------------------------------------- retention pond

POND_MID = (15.5, 15.6)
POND_HALF = (14.4, 13.9)                 # half the width and height of the cut
POND_POWER = 3.2                         # of the superellipse: a rounded square
POND_NORTH, POND_SOUTH = 0.72, 1.3       # the far bank shows more slope than the near one
POND_RIM, POND_TROD, POND_BANK, POND_FOOT = 1.0, 2.9, 5.2, 6.8    # where each ring ends, px in from the edge
POND_FILLS = {1: (2, 6.8), 2: (3, 4.9), 3: (4, 3.9)}              # floodwater band, and how far up it stands
TROD = [(166, 134, 94), (152, 121, 83), (126, 97, 64)]            # packed spoil: lit, plain, a footmark
CLAY = [(152, 104, 74), (128, 86, 60)]                            # a seam of clay in the bank, lit and shaded
# stones on the bottom: x, y of the top left, then rows of l(it) p(lain) s(haded)
POND_STONES = ((11, 13, ('lp', 'ps')), (19, 18, ('lpp', 'pss')), (14, 21, ('lp',)), (21, 12, ('l', 's')))
STONE = {'l': SLAB[1], 'p': CHIP, 's': MORTAR}


def pond_inside(x, y):
    dx, dy = (x - POND_MID[0]) / POND_HALF[0], (y - POND_MID[1]) / POND_HALF[1]
    # a dug edge is never true: let it wander half a pixel
    wobble = 0.018 * math.sin(math.atan2(dy, dx) * 5 + 0.8) + 0.012 * math.sin(math.atan2(dy, dx) * 11)
    return abs(dx) ** POND_POWER + abs(dy) ** POND_POWER <= (1 + wobble) ** POND_POWER


def pond_depths():
    """{(x, y): (depth, shaded)} for the basin: how far the pixel is in from
    the edge, with rows counted short toward the north edge and long toward
    the south one, and whether its nearest edge is north or west of it."""
    outside = [(x, y) for y in range(-1, SIZE + 1) for x in range(-1, SIZE + 1) if not pond_inside(x, y)]
    out = {}
    for y in range(SIZE):
        for x in range(SIZE):
            if not pond_inside(x, y):
                continue
            best = None
            for qx, qy in outside:
                dy = (qy - y) * (POND_NORTH if qy < y else POND_SOUTH)
                d = math.hypot(qx - x, dy)
                if best is None or d < best[0]:
                    best = (d, (qx - x) + (qy - y) < 0)
            out[(x, y)] = (best[0] - 0.5, best[1])
    return out


def over(under, colour):
    """An RGBA colour laid over an opaque RGB one."""
    a = colour[3] / 255.0
    return tuple(int(round(colour[i] * a + under[i] * (1 - a))) for i in range(3))


def retention_pond(fill=0):
    depths = pond_depths()
    px = {}
    for (x, y), (d, shaded) in depths.items():
        grain = noise(x, y, 931)
        if d < POND_RIM:
            c = RIM[1] if (grain < 0.45) != shaded else RIM[0]
        elif d < POND_TROD:
            c = TROD[0 if grain < 0.5 else 1]
            if noise(x // 2, y, 933) < 0.1:
                c = TROD[2]
        elif d < POND_BANK:
            c = (BANK_SHADE if shaded else BANK_LIT)[grain < 0.4]
            # the clay shows as a broken seam half way down
            if abs(d - (POND_TROD + POND_BANK) / 2) < 0.6 and noise(x // 3, y // 2, 935) < 0.4:
                c = CLAY[shaded]
        elif d < POND_FOOT:
            c = FOOT_SHADE if shaded else FOOT_LIT
            if grain < 0.18:
                c = (BANK_SHADE if shaded else BANK_LIT)[1]
        else:
            c = MUD[grain < 0.4]
            if noise(x // 3, y // 2, 937) < 0.22:
                c = WET                                  # where the last water lay longest
            elif grain > 0.9:
                c = SILT[1]
        px[(x, y)] = c
    stones = {}
    for sx, sy, rows in POND_STONES:
        for j, row in enumerate(rows):
            for i, ch in enumerate(row):
                stones[(sx + i, sy + j)] = STONE[ch]
        for i in range(1, len(rows[-1]) + 1):            # and its shadow on the mud
            stones.setdefault((sx + i, sy + len(rows)), WET)
    px.update(stones)
    if fill:
        band, edge = POND_FILLS[fill]
        ripple = pattern()[0]
        for (x, y), (d, shaded) in depths.items():
            if d < edge - 1.0:
                continue
            if d < edge:
                # the bank is dark and wet just above the water
                wet = floodwater.WET[band]
                px[(x, y)] = over(px[(x, y)], wet[:3] + (min(255, wet[3] * 2),))
                continue
            if fill == 1 and (x, y) in stones and stones[(x, y)] != WET:
                continue                                 # the stones stand out of the first water
            c = over(px[(x, y)], floodwater.PALETTES[band][ripple[y][x]])
            if d < edge + 0.9 and noise(x, y, 939) < 0.3:
                c = over(c, floodwater.FOAM_SOFT[band])  # a broken scum line along the bank
            px[(x, y)] = c
    return image(px)


# -------------------------------------------------------------------- sheet

FAMILIES = (('flood_wall_stone', flood_wall_stone), ('flood_wall_concrete', flood_wall_concrete),
            ('flood_barrier', flood_barrier))
FLATS = (('flood_barrier_stowed', flood_barrier_stowed),
         ('culvert_stone', lambda: culvert_stone(False)), ('culvert_stone_clogged', lambda: culvert_stone(True)),
         ('culvert_iron', lambda: culvert_iron(False)), ('culvert_iron_clogged', lambda: culvert_iron(True)),
         ('retention_pond0', lambda: retention_pond(0)), ('retention_pond1', lambda: retention_pond(1)),
         ('retention_pond2', lambda: retention_pond(2)), ('retention_pond3', lambda: retention_pond(3)))
SIDES = {NORTH: 'north', SOUTH: 'south', EAST: 'east', WEST: 'west'}


def build():
    """The whole sheet as [(state, keys, images)]."""
    states = [('%s%d' % (family, mask), dict(ONE), [draw(mask)]) for family, draw in FAMILIES for mask in MASKS]
    states += [(name, dict(ONE), [draw()]) for name, draw in FLATS]
    return states


def check_drawing(states):
    """Rules the drawing itself must keep, whatever the palettes become."""
    by = {name: images for name, _, images in states}
    problems = []
    want = ['%s%d' % (family, mask) for family, _ in FAMILIES for mask in MASKS] + [name for name, _ in FLATS]
    if [name for name, _, _ in states] != want:
        problems.append('state list is %s' % ', '.join(name for name, _, _ in states))
    for name, keys, images in states:
        if keys != ONE or len(images) != 1:
            problems.append('%s is not 1 dir, 1 frame' % name)
        for im in images:
            if im.size != (SIZE, SIZE):
                problems.append('%s is not %dpx' % (name, SIZE))
            elif any(p[3] == 0 and p != (0, 0, 0, 0) for p in pixels(im)):
                problems.append('%s has coloured invisible pixels' % name)
            elif sum(1 for p in pixels(im) if p[3]) < 60:
                problems.append('%s is nearly empty' % name)
    for family, _ in FAMILIES:
        joined = {}
        for mask in MASKS:
            name = '%s%d' % (family, mask)
            if name not in by:
                continue
            for side, line in borders(by[name][0]).items():
                if not mask & side:
                    if any(p[3] for p in line):
                        problems.append('%s reaches its %s edge without a join there' % (name, SIDES[side]))
                    continue
                # a joined side shows the same section whatever else the piece
                # joins; a run across it may add to the section, never change it
                if not any(p[3] == 255 for p in line):
                    problems.append('%s does not reach its %s edge' % (name, SIDES[side]))
                plain = joined.setdefault(side, line)
                if any(a[3] == 255 and a != b for a, b in zip(plain, line)):
                    problems.append('%s does not join on its %s edge like %s%d' % (name, SIDES[side], family, side))
    for name, _ in FLATS:
        if name not in by:
            continue
        box = by[name][0].getbbox()
        if box is None or box[0] < MARGIN or box[2] > SIZE - MARGIN or box[3] > SIZE - MARGIN:
            problems.append('%s does not keep its margin: %r' % (name, box))
    for clean, choked in (('culvert_stone', 'culvert_stone_clogged'), ('culvert_iron', 'culvert_iron_clogged')):
        if clean in by and choked in by:
            water = CULVERT_WATER
            if not any(p[:3] in water for p in pixels(by[clean][0])):
                problems.append('%s has no water' % clean)
            if any(p[:3] in water for p in pixels(by[choked][0])):
                problems.append('%s still runs' % choked)
    ponds = [by['retention_pond%d' % n][0] for n in range(4) if 'retention_pond%d' % n in by]
    if len(ponds) == 4:
        dry = pixels(ponds[0])
        wet = [sum(1 for a, b in zip(dry, pixels(im)) if a != b) for im in ponds]
        if not 0 < wet[1] < wet[2] < wet[3]:
            problems.append('the retention pond does not fill in steps: %r' % wet)
        if any((a[3] == 0) != (b[3] == 0) for im in ponds for a, b in zip(dry, pixels(im))):
            problems.append('the retention pond changes its outline as it fills')
        trod = sum(1 for p in pixels(ponds[3]) if p[:3] in TROD)
        if trod < sum(1 for p in dry if p[:3] in TROD) or trod < 100:
            problems.append('a full retention pond covers its rim')
    return problems


# ------------------------------------------------------------------- review

WALL_SCENE = ('..#.....',
              '.####...',
              '.#..#.#.',
              '.#..###.',
              '....#...')
BARRIER_SCENE = ('........',
                 '.###_##.',
                 '.#....#.',
                 '.#......')
CULVERT_SCENE = ('........',
                 '.a.b.c.d',
                 '.|.|.|.|',
                 '.|.|.|.|')
CULVERT_OF = {'a': 'culvert_stone', 'b': 'culvert_stone_clogged', 'c': 'culvert_iron', 'd': 'culvert_iron_clogged'}


def layout_mask(layout, tx, ty, solid):
    mask = 0
    for bit, (dx, dy) in ((NORTH, (0, -1)), (SOUTH, (0, 1)), (EAST, (1, 0)), (WEST, (-1, 0))):
        x, y = tx + dx, ty + dy
        if 0 <= y < len(layout) and 0 <= x < len(layout[y]) and layout[y][x] in solid:
            mask |= bit
    return mask


def scene(by, layout, ground, family=None):
    im = Image.new('RGBA', (len(layout[0]) * SIZE, len(layout) * SIZE))
    for ty, row in enumerate(layout):
        for tx, ch in enumerate(row):
            at = (tx * SIZE, ty * SIZE)
            im.paste(ground, at)
            if ch == '#':
                im.alpha_composite(by['%s%d' % (family, layout_mask(layout, tx, ty, '#_'))][0], at)
            elif ch == '_':
                im.alpha_composite(by['flood_barrier_stowed'][0], at)
            elif ch == '|':
                im.alpha_composite(ditch(layout_mask(layout, tx, ty, '|abcd')), at)
            elif ch in CULVERT_OF:
                im.alpha_composite(by[CULVERT_OF[ch]][0], at)
    return im


def write_preview(path, states, scale=4):
    by = {name: images for name, _, images in states}
    grass, dirt = ground_tiles()
    label_h, pad = 12, 6
    cell = SIZE * scale
    rows = [[('%s%d' % (family, mask), str(mask)) for mask in MASKS] for family, _ in FAMILIES]
    rows.append([(name, name.replace('flood_barrier_', 'barrier ').replace('culvert_', '').replace('retention_', '')
                  .replace('_', ' '))
                 for name, _ in FLATS])
    titles = [family for family, _ in FAMILIES] + ['flat pieces: stowed barrier, culverts and the retention pond']
    scenes = [('stone wall: a line with corners and T joints', scene(by, WALL_SCENE, grass, 'flood_wall_stone')),
              ('concrete wall on dirt', scene(by, WALL_SCENE, dirt, 'flood_wall_concrete')),
              ('barrier line with one bay stowed', scene(by, BARRIER_SCENE, grass, 'flood_barrier')),
              ('culverts at ditches: stone, clogged, iron, clogged', scene(by, CULVERT_SCENE, grass)),
              ('the same on dirt', scene(by, CULVERT_SCENE, dirt))]
    wide = pad + 16 * (cell + pad)
    band = label_h + 2 * (cell + label_h) + pad
    game_h = label_h + 2 * (SIZE + 2) * 2 + pad
    scene_high = sum(label_h + im.height * scale + pad for i, (_, im) in enumerate(scenes) if i % 2 == 0)
    sheet = Image.new('RGB', (wide, pad + len(rows) * band + game_h + scene_high), DARK)
    draw = ImageDraw.Draw(sheet)

    def tile(ground, im):
        out = ground.convert('RGBA').copy()
        out.alpha_composite(im)
        return out.convert('RGB')

    y = pad
    for title, row in zip(titles, rows):
        draw.text((pad, y), title, fill=(240, 240, 200))
        for n, (name, label) in enumerate(row):
            x = pad + n * (cell + pad)
            for g, ground in enumerate((grass, dirt)):
                top = y + label_h + g * (cell + label_h)
                draw.text((x, top), label if g == 0 else 'dirt', fill=(220, 220, 220))
                sheet.paste(tile(ground, by[name][0]).resize((cell, cell), Image.NEAREST), (x, top + label_h))
        y += band
    draw.text((pad, y), 'at game size', fill=(220, 220, 220))
    names = [name for name, _, _ in states]
    per_row = (wide - 2 * pad) // (SIZE + 2)
    n = 0
    for ground in (grass, dirt):
        for name in names:
            sheet.paste(tile(ground, by[name][0]), (pad + n % per_row * (SIZE + 2), y + label_h + n // per_row * (SIZE + 2)))
            n += 1
    y += game_h
    for i, (label, im) in enumerate(scenes):
        x = pad + (i % 2) * (wide // 2)
        draw.text((x, y), label, fill=(240, 240, 200))
        sheet.paste(im.convert('RGB').resize((im.width * scale, im.height * scale), Image.NEAREST), (x, y + label_h))
        if i % 2 == 1 or i == len(scenes) - 1:
            y += label_h + max(im.height, scenes[i - (i % 2)][1].height) * scale + pad
    sheet.save(path)


def write_pond_preview(path, states, scale=4):
    """The four retention pond states beside flood1 and ditch0, on grass and dirt."""
    by = {name: images for name, _, images in states}
    flood = floodwater.bodies()[1][0]
    row = [('retention_pond%d' % n, by['retention_pond%d' % n][0]) for n in range(4)]
    row += [('flood1', flood), ('ditch0', ditch(0))]
    label_h, pad = 12, 6
    cell = SIZE * scale
    sheet = Image.new('RGB', (pad + len(row) * (cell + pad), pad + 2 * (label_h + cell + pad)), DARK)
    draw = ImageDraw.Draw(sheet)
    for g, ground in enumerate(ground_tiles()):
        for n, (label, im) in enumerate(row):
            x, y = pad + n * (cell + pad), pad + g * (label_h + cell + pad)
            draw.text((x, y), label, fill=(220, 220, 220))
            out = ground.convert('RGBA').copy()
            out.alpha_composite(im)
            sheet.paste(out.convert('RGB').resize((cell, cell), Image.NEAREST), (x, y + label_h))
    sheet.save(path)


def main():
    states = build()
    problems = check_drawing(states)
    if '--check' in sys.argv:
        problems += check_sheet(option('--sheet') or SHEET, states)
        for line in problems:
            print(line)
        print('flood works: %s' % ('FAILED' if problems else 'ok'))
        return 1 if problems else 0
    if problems:
        print('\n'.join(problems))
        return 1
    write_dmi(option('--out') or SHEET, states)
    if option('--preview'):
        write_preview(option('--preview'), states)
    if option('--pond-preview'):
        write_pond_preview(option('--pond-preview'), states)
    return 0


if __name__ == '__main__':
    sys.exit(main())
