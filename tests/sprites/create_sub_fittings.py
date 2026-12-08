#!/usr/bin/env python3
"""Draw a submarine's fittings: her periscope, and the watertight hatches and
scuttles between her storeys.

It writes one sheet:

  icons/obj/sub_fittings.dmi (32x32)
      periscope             a steel periscope tube standing on a round,
          riveted collar on the deck, lowered: a short stub with the eyepiece
          box on it and the two training handles folded up against its sides
      periscope_up          the same, raised: the tube runs on up out of the
          top of the tile, the eyepiece box is at eye height and the handles
          are folded down, out to each side
      wt_hatch              4 dirs: a watertight hatch in the deck, open. A
          round steel coaming flush with the floor over the top rungs of a
          steel ladder going straight down into the dark, and the heavy round
          lid lying open beside it on its hinge, its gasket and inner
          handwheel up. The dir is the companionway's: the way she is climbed
          down, with the hinge and the lid at the other end. Clear outside
      wt_hatch_shut         4 dirs: the same with the lid shut over the
          coaming, its handwheel in the middle and its dogs clamped round the
          rim
      wt_hatch_below        4 dirs: the same hatch for those on the storey
          below, drawn over the whole tile. The steel floor with the foot of
          the ladder on it, rising to a round, lamp-lit opening in the dark
          deckhead, with the open lid on edge at its hinge side. The dir is
          the hatch's: the cabin lies the way it faces
      wt_hatch_below_shut   4 dirs: the same with the lid shut: the ladder
          rises to the underside of the lid and its inner handwheel, and
          there is no light
      wt_scuttle            4 dirs: a steel ladder leaning up to the deck
          over the tile it faces, like the deck_ladder of ship_storeys.dmi.
          Her head ends at a round steel scuttle in the deckhead at the
          facing edge, open, with the lamp-light of the storey above in it.
          Clear outside
      wt_scuttle_shut       4 dirs: the same with the scuttle's lid shut, its
          handwheel at the ladder's head

They follow icons/obj/ship_storeys.dmi (create_ship_storeys.py) and
icons/obj/vessel_openings.dmi (create_vessel_openings.py), whose palettes they
share; the steel is their plate turned a little toward a naval grey-green.
Everything is lit from the top left. The drawing is plain pixel work with
Pillow from fixed palettes; nothing is random, so a rerun writes the same
bytes.

  python3 tests/sprites/create_sub_fittings.py                  write the sheet
  python3 tests/sprites/create_sub_fittings.py --check          verify the committed sheet
  python3 tests/sprites/create_sub_fittings.py --preview <png>  also write a review sheet
"""
import math
import sys
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont

sys.path.insert(0, str(Path(__file__).resolve().parent))
from create_bollards import noise, option  # noqa: E402
from create_built_railings import Cv, IRON, BRASS  # noqa: E402
from create_ship_edges import (write_dmi, check_sheets, four,  # noqa: E402
                               PLATE, RUST, DARK)
from create_vessel_openings import mix, HOLD, SOOT  # noqa: E402
from create_ship_storeys import hold_floor, one  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
SHEET = ROOT / 'icons/obj/sub_fittings.dmi'

SIZE = 32
EDGE = SIZE - 1
DIRS = ('SOUTH', 'NORTH', 'EAST', 'WEST')  # DMI order for dirs = 4
STATES = ('periscope', 'periscope_up', 'wt_hatch', 'wt_hatch_shut', 'wt_hatch_below',
          'wt_hatch_below_shut', 'wt_scuttle', 'wt_scuttle_shut')
WHOLE = ('wt_hatch_below', 'wt_hatch_below_shut')  # these cover their tile

NAVAL = [mix(t, (66, 92, 74), 0.30) for t in PLATE]  # grey-green naval steel, dark to bright
NAVAL[0] = (18, 24, 24)                              # her outlines, which must show on a steel floor
WHEEL = [(84, 26, 22), (142, 46, 36), (192, 76, 56)]  # a handwheel's red paint, shade to light
RUBBER = IRON[1]
LAMP = (226, 184, 116)        # the lamps of the cabin overhead
GLOW = (255, 238, 186)        # a lamp itself
GLOOM = ((4, 6, 12), 0.45)    # how dark a storey lies away from a hatch

# u runs across a piece and v along it.
# TOWARD: v runs from the edge the piece faces (the scuttle, like the deck_ladder)
TOWARD = {'NORTH': lambda u, v: (u, v), 'SOUTH': lambda u, v: (u, EDGE - v),
          'WEST': lambda u, v: (v, u), 'EAST': lambda u, v: (EDGE - v, u)}
# AWAY: v runs toward the edge the piece faces (the hatch, like the companionway)
AWAY = {'SOUTH': TOWARD['NORTH'], 'NORTH': TOWARD['SOUTH'], 'EAST': TOWARD['WEST'], 'WEST': TOWARD['EAST']}


def light(dx, dy):
    """How far (dx, dy) points toward the light at the top left: 1 to -1."""
    n = math.hypot(dx, dy)
    return (-dx - dy) / (n * 1.41421356) if n else 0.0


def steel(k):
    """The steel under k of the light, 0 to 5."""
    return NAVAL[max(0, min(5, int(round(k))))]


def cast(c, cx, cy, r, off=1, alpha=64):
    """The shadow a round thing lying on the deck throws to the bottom right."""
    for y in range(SIZE):
        for x in range(SIZE):
            if math.hypot(x - cx - off, y - cy - off) <= r and not c.px[x, y][3]:
                c.put(x, y, (0, 0, 0), alpha)


def rows_lit_first(spot):
    """Whether the row at v lies above or left of the row at v + 1."""
    (x0, y0), (x1, y1) = spot(0, 0), spot(0, 1)
    return x1 + y1 > x0 + y0


def handwheel(c, cx, cy, r, dim=0.0):
    """A dogging wheel lying flat, painted red: a rim, four spokes and a hub."""
    for y in range(SIZE):
        for x in range(SIZE):
            dx, dy = x - cx, y - cy
            dist = math.hypot(dx, dy)
            if dist > r + 0.45:
                continue
            k = light(dx, dy)
            if dist > r - 0.75:
                t = WHEEL[2] if k > 0.2 else WHEEL[1] if k > -0.6 else WHEEL[0]
            elif dist < 1.0:
                t = NAVAL[5]
            elif min(abs(dx), abs(dy)) < 0.6:
                t = WHEEL[1]
            else:
                continue
            c.put(x, y, mix(t, GLOOM[0], dim))


# --- periscope ------------------------------------------------------------------

COLLAR = (15.5, 25.0, 8.6, 4.6)  # her collar on the deck: cx, cy, rx, ry
TUBE = (13, 18)                  # the columns of the tube's body
TUBE_TONES = (4, 5, 4, 3, 2, 1)
BOX = (10, 21)                   # the columns of the eyepiece box


def collar(c):
    cx, cy, rx, ry = COLLAR
    for y in range(SIZE):  # her shadow on the deck
        for x in range(SIZE):
            if ((x - cx - 2) / rx) ** 2 + ((y - cy - 1.5) / ry) ** 2 <= 1.0:
                c.put(x, y, (0, 0, 0), 64)
    for drop, top in ((1, False), (0, True)):
        for y in range(SIZE):
            for x in range(SIZE):
                dx, dy = (x - cx) / rx, (y - cy - drop) / ry
                dist = math.hypot(dx, dy)
                if dist > 1.0:
                    continue
                if not top:
                    c.put(x, y, NAVAL[0] if dist > 0.86 else NAVAL[1])  # the flange's thickness
                    continue
                k = light(dx, dy)
                if dist > 0.88:
                    t = NAVAL[5] if k > 0.45 else NAVAL[2] if k < -0.45 else NAVAL[4]
                else:
                    t = NAVAL[3] if noise(x // 2, y, 131) > 0.2 else NAVAL[2]
                    if dist < 0.5:
                        t = NAVAL[1]  # the gland round the tube
                c.put(x, y, t)
    for a in range(0, 360, 45):  # her bolts
        x = int(round(cx + 0.70 * rx * math.cos(math.radians(a + 22))))
        y = int(round(cy + 0.70 * ry * math.sin(math.radians(a + 22))))
        c.put(x, y, NAVAL[5])
        if c.px[x + 1, y][:3] not in (NAVAL[5],):
            c.put(x + 1, y, NAVAL[0])
    for x, y in ((20, 28), (21, 28), (9, 27)):  # rust weeping from the flange
        c.put(x, y, mix(RUST, c.px[x, y][:3], 0.4))


def tube(c, x0, x1, y0, y1, tones=TUBE_TONES):
    width = x1 - x0 + 1
    for y in range(y0, y1 + 1):
        c.put(x0 - 1, y, NAVAL[0])
        c.put(x1 + 1, y, NAVAL[0])
        for i in range(width):
            c.put(x0 + i, y, NAVAL[tones[i * len(tones) // width]])


def eyepiece_box(c, y0, y1):
    """The box the eyepiece and the handles are on, seen from the front and a little above."""
    x0, x1 = BOX
    for y in range(y0 - 1, y1 + 2):
        for x in range(x0 - 1, x1 + 2):
            edge = x in (x0 - 1, x1 + 1) or y in (y0 - 1, y1 + 1)
            if edge:
                if (x in (x0 - 1, x1 + 1)) and (y in (y0 - 1, y1 + 1)):
                    continue  # rounded corners
                t = NAVAL[0]
            elif y == y0:
                t = NAVAL[5]  # her top, in the light
            elif y == y0 + 1:
                t = NAVAL[4]
            elif x == x0:
                t = NAVAL[4]
            elif x >= x1 - 1:
                t = NAVAL[1] if x == x1 else NAVAL[2]
            else:
                t = NAVAL[3] if y < y1 else NAVAL[2]
            c.put(x, y, t)
    # the eyepiece: a brass ring round the dark of the lens, in a rubber cup
    ex, ey = 14, y0 + 2
    for y in range(ey - 1, ey + 5):
        for x in range(ex - 1, ex + 5):
            corner = (x in (ex - 1, ex + 4)) and (y in (ey - 1, ey + 4))
            ring = x in (ex - 1, ex + 4) or y in (ey - 1, ey + 4)
            if corner:
                continue
            if ring:
                t = RUBBER
            elif x in (ex, ex + 3) or y in (ey, ey + 3):
                t = BRASS[1] if x == ex or y == ey else BRASS[0]
            else:
                t = (14, 22, 30)
            c.put(x, y, t)
    c.put(ex + 1, ey + 1, (120, 168, 190))  # a glint in the glass
    for x in (x0 + 1, x1 - 1):  # the box's rivets
        c.put(x, y1 - 1, NAVAL[5])


def handle_up(c, x, y0, y1):
    """A training handle folded up against the box: two columns, the grip above the pivot."""
    for y in range(y0, y1 + 1):
        grip = y < y1 - 2
        c.put(x - 1, y, NAVAL[0])
        c.put(x + 2, y, NAVAL[0])
        c.put(x, y, IRON[4] if grip else NAVAL[5])
        c.put(x + 1, y, RUBBER if grip else NAVAL[2])
    c.put(x, y0 - 1, NAVAL[0])
    c.put(x + 1, y0 - 1, NAVAL[0])
    c.put(x, y0, IRON[5])
    c.put(x, y1 + 1, NAVAL[0])
    c.put(x + 1, y1 + 1, NAVAL[0])


def handle_out(c, x0, x1, y, grip_left):
    """A training handle folded down: two rows, the grip at the outer end."""
    for x in range(x0, x1 + 1):
        grip = (x - x0 < 4) if grip_left else (x1 - x < 4)
        c.put(x, y - 1, NAVAL[0])
        c.put(x, y + 2, NAVAL[0])
        c.put(x, y, IRON[4] if grip else NAVAL[5])
        c.put(x, y + 1, RUBBER if grip else NAVAL[2])
    end = x0 - 1 if grip_left else x1 + 1
    c.put(end, y, NAVAL[0])
    c.put(end, y + 1, NAVAL[0])
    c.put(x0 if grip_left else x1, y, IRON[5])


def periscope(raised):
    c = Cv(SIZE, SIZE)
    collar(c)
    x0, x1 = TUBE
    if raised:
        tube(c, x0 + 1, x1 - 1, 0, 10)           # the upper tube, out of the top of the tile
        for y in (3, 4):                          # a joint in it
            for x in range(x0 + 1, x1):
                c.put(x, y, NAVAL[5] if y == 3 else NAVAL[1])
        tube(c, x0, x1, 17, 24)
        handle_out(c, 2, BOX[0] - 2, 13, True)
        handle_out(c, BOX[1] + 2, 29, 13, False)
        eyepiece_box(c, 9, 16)
        for x in (BOX[0] - 1, BOX[1] + 1):        # the pivots
            c.put(x, 13, BRASS[1])
            c.put(x, 14, BRASS[0])
    else:
        tube(c, x0, x1, 19, 24)
        handle_up(c, BOX[0] - 4, 9, 17)
        handle_up(c, BOX[1] + 3, 9, 17)
        eyepiece_box(c, 11, 18)
        for x in (BOX[0] - 2, BOX[0] - 1, BOX[1] + 1, BOX[1] + 2):  # the pivots
            c.put(x, 16, BRASS[1])
            c.put(x, 17, BRASS[0])
        # the tube's head, drawn down into the box: a capped stub on top of it
        for y, (a, b), t in ((7, (x0 + 1, x1 - 1), NAVAL[0]), (8, (x0, x1), None), (9, (x0, x1), None)):
            for x in range(a, b + 1):
                i = (x - x0) * len(TUBE_TONES) // (x1 - x0 + 1)
                c.put(x, y, t if t else NAVAL[min(5, TUBE_TONES[i] + (1 if y == 8 else 0))])
        for y in (8, 9):
            c.put(x0 - 1, y, NAVAL[0])
            c.put(x1 + 1, y, NAVAL[0])
    # where the tube goes into the gland
    for x in range(x0 - 1, x1 + 2):
        c.put(x, 25, NAVAL[0])
    return c.im


# --- watertight hatch, from above -----------------------------------------------

HATCH_AT = (15.5, 22.5)   # the coaming's middle: u, v
HATCH_R = (8.1, 5.6)      # her outer edge and the well's
LID_AT = (15.5, 7.5)      # the open lid's middle
LID_R = 6.7
HATCH_RUNGS = (19, 22, 25)
HATCH_RAILS = (12, 18)    # the first column of each rail


def hinge(c, spot):
    """The hinge between the coaming and the lid: two lugs and the pin."""
    for u in range(12, 20):
        for v in (13, 14, 15):
            x, y = spot(u, v)
            lug = u in (12, 13, 18, 19)
            if v == 14:
                t = NAVAL[5] if not lug else IRON[4]
            else:
                t = NAVAL[2] if lug else NAVAL[0]
            if lug or v == 14:
                c.put(x, y, t)
    for u in (11, 20):
        x, y = spot(u, 14)
        c.put(x, y, NAVAL[0])


def hatch_coaming(c, spot):
    cx, cy = spot(*HATCH_AT)
    r_out, r_in = HATCH_R
    cast(c, cx, cy, r_out)
    for y in range(SIZE):
        for x in range(SIZE):
            dx, dy = x - cx, y - cy
            dist = math.hypot(dx, dy)
            if dist > r_out or dist <= r_in:
                continue
            k = light(dx, dy)
            if dist > r_out - 1.0:
                t = NAVAL[0]
            elif dist > r_out - 2.0:
                t = NAVAL[5] if k > 0.3 else NAVAL[3] if k > -0.4 else NAVAL[2]
            else:
                t = NAVAL[1] if k > 0.2 else NAVAL[4] if k < -0.5 else NAVAL[2]  # the inner face
            c.put(x, y, t)
    return cx, cy


def wt_hatch(d, opened):
    c = Cv(SIZE, SIZE)
    spot = AWAY[d]
    first = rows_lit_first(spot)
    cx, cy = hatch_coaming(c, spot)
    r_out, r_in = HATCH_R
    if opened:
        # the well: the top rungs of her ladder, going down into the dark
        for v in range(SIZE):
            for u in range(SIZE):
                x, y = spot(u, v)
                dx, dy = x - cx, y - cy
                dist = math.hypot(dx, dy)
                if dist > r_in:
                    continue
                w = (v - (HATCH_AT[1] - r_in)) / (2 * r_in)  # 0 at the head of the well, 1 at the far side
                t = mix(HOLD[1], SOOT, min(1.0, 0.25 + w))
                if light(dx, dy) > 0.2 and dist > r_in - 1.3:
                    t = SOOT  # right under the coaming's lit side
                k = min(1.0, max(0.0, w * 1.15))
                for a in HATCH_RAILS:
                    if u == a:
                        t = mix(NAVAL[5], HOLD[1], k * 0.6)
                    elif u == a + 1:
                        t = mix(NAVAL[3], HOLD[0], k * 0.6)
                if HATCH_RAILS[0] + 1 < u < HATCH_RAILS[1]:
                    for r in HATCH_RUNGS:
                        if v == r + (0 if first else 1):
                            t = mix(NAVAL[5], HOLD[1], k * 0.85)
                        elif v == r + (1 if first else 0):
                            t = SOOT
                c.put(x, y, t)
        # the lid, thrown right back on its hinge: her underside is up
        lx, ly = spot(*LID_AT)
        cast(c, lx, ly, LID_R)
        for y in range(SIZE):
            for x in range(SIZE):
                dx, dy = x - lx, y - ly
                dist = math.hypot(dx, dy)
                if dist > LID_R:
                    continue
                k = light(dx, dy)
                if dist > LID_R - 1.0:
                    t = NAVAL[0]
                elif dist > LID_R - 2.0:
                    t = NAVAL[5] if k > 0.3 else NAVAL[3] if k > -0.4 else NAVAL[2]  # her rim
                elif dist > LID_R - 3.0:
                    t = RUBBER if k > -0.5 else IRON[2]                              # the gasket
                else:
                    t = NAVAL[2] if k > 0.1 else NAVAL[3]                            # the dished plate
                c.put(x, y, t)
        handwheel(c, lx, ly, 2.6)
        hinge(c, spot)
        for a in HATCH_RAILS:  # the rail heads stand on the coaming
            for v, t in ((16, NAVAL[5]), (17, NAVAL[4])):
                x, y = spot(a, v)
                c.put(x, y, t)
                x, y = spot(a + 1, v)
                c.put(x, y, NAVAL[2])
    else:
        # the lid shut over the coaming: a low dome, her dogs round the rim and the handwheel
        for y in range(SIZE):
            for x in range(SIZE):
                dx, dy = x - cx, y - cy
                dist = math.hypot(dx, dy)
                if dist > r_out - 1.0:
                    continue
                k = light(dx, dy)
                if dist > r_out - 2.0:
                    t = NAVAL[5] if k > 0.3 else NAVAL[3] if k > -0.4 else NAVAL[1]
                else:
                    t = steel(3 + 1.3 * k * min(1.0, dist / 4.0))
                    if noise(x // 2, y // 2, 141) > 0.9:
                        t = mix(t, NAVAL[1], 0.35)
                c.put(x, y, t)
        for a in range(0, 360, 60):  # the dogs
            for r, t in ((r_out - 0.5, NAVAL[0]), (r_out - 1.5, NAVAL[5]), (r_out - 2.6, IRON[0])):
                x = int(round(cx + r * math.cos(math.radians(a + 30))))
                y = int(round(cy + r * math.sin(math.radians(a + 30))))
                c.put(x, y, t)
        for y in range(SIZE):  # the wheel's shade on the lid
            for x in range(SIZE):
                dist = math.hypot(x - cx - 1, y - cy - 1)
                if 2.6 < dist <= 3.9:
                    c.put(x, y, NAVAL[1])
                elif dist <= 2.6:
                    c.put(x, y, NAVAL[2])  # the boss under the wheel
        handwheel(c, cx, cy, 3.4)
        hinge(c, spot)
        for u, v in ((20, 27), (21, 26), (10, 25)):  # a little rust
            x, y = spot(u, v)
            if c.px[x, y][3] == 255:
                c.put(x, y, mix(RUST, c.px[x, y][:3], 0.45))
    return c.im


# --- hatch and scuttle, from below ----------------------------------------------

OVER_R = (7.6, 5.5)   # the deckhead ring round an opening overhead, and the opening


def overhead(c, spot, at, opened, dim=0.0):
    """A round opening in the deckhead seen from below; the hinge lies toward v = 0."""
    cx, cy = spot(*at)
    hx, hy = spot(at[0], at[1] - 1)
    hx, hy = hx - cx, hy - cy
    r_out, r_in = OVER_R
    for y in range(SIZE):
        for x in range(SIZE):
            dx, dy = x - cx, y - cy
            dist = math.hypot(dx, dy)
            if dist > r_out:
                continue
            k = light(dx, dy)
            if dist > r_out - 1.0:
                t = DARK
            elif dist > r_in:
                t = NAVAL[1] if k > -0.3 else NAVAL[2]  # the stiffening ring under the deck
            elif dist > r_in - 1.0:
                # the thickness of the deck: its far side shows, in what light there is
                if opened:
                    t = mix(NAVAL[5], LAMP, 0.45) if k < -0.15 else NAVAL[0]
                else:
                    t = NAVAL[3] if k < -0.15 else NAVAL[0]
            elif opened:
                t = mix(NAVAL[4], LAMP, 0.62)  # the deckhead of the cabin above, in its lamps
                lamp = math.hypot(dx + 0.5 * hx - 1.0 * abs(hy), dy + 0.5 * hy - 1.0 * abs(hx))
                if lamp < 1.0:
                    t = GLOW
                elif lamp < 2.0:
                    t = mix(t, GLOW, 0.5)
                along = dx * hx + dy * hy
                if along > 2.6:
                    t = mix(NAVAL[3], LAMP, 0.25)  # the lid, swung up, on edge
                elif along > 1.8:
                    t = NAVAL[0]
            else:
                t = NAVAL[2] if k > 0.2 else NAVAL[1]  # the lid's underside
            c.put(x, y, t)
    for a in range(0, 360, 45):  # the ring's rivets
        x = int(round(cx + (r_in + 0.9) * math.cos(math.radians(a + 22))))
        y = int(round(cy + (r_in + 0.9) * math.sin(math.radians(a + 22))))
        c.put(x, y, NAVAL[4] if opened else NAVAL[3])
    if not opened:
        handwheel(c, cx, cy, 2.9, dim)


BELOW_AT = (15.5, 8.5)
BELOW_HEAD, BELOW_FOOT = 13, 26
BELOW_RUNGS = (15, 18, 21, 24)
BELOW_RAILS = (12, 18)


def wt_hatch_below(d, opened):
    c = Cv(SIZE, SIZE)
    floor = hold_floor().load()
    spot = AWAY[d]
    first = rows_lit_first(spot)

    def put(u, v, t):
        x, y = spot(u, v)
        c.put(x, y, t)

    for v in range(SIZE):
        for u in range(SIZE):
            x, y = spot(u, v)
            t = floor[x, y][:3]
            dark = mix(t, GLOOM[0], GLOOM[1])
            if opened:  # the pool of lamp-light that falls through the hatch
                dist = math.hypot((u - 15.5) / 13.0, (v - 17.0) / 13.0)
                k = max(0, min(4, int(round((1.0 - dist) * 6.0)))) / 4.0
                dark = mix(dark, mix(t, LAMP, 0.22), k)
            c.put(x, y, dark)
    overhead(c, spot, BELOW_AT, opened, 0.25)
    # the ladder, from the hatch down to her foot on the plates
    bright = 0.0 if opened else 0.45
    for v in range(BELOW_HEAD - 2, BELOW_FOOT + 1):
        k = (v - BELOW_HEAD) / float(BELOW_FOOT - BELOW_HEAD)
        up = v < BELOW_HEAD + 1  # against the deckhead: in its shade
        for a in BELOW_RAILS:
            put(a, v, mix(NAVAL[2] if up else mix(NAVAL[4], NAVAL[5], k), GLOOM[0], bright))
            put(a + 1, v, mix(NAVAL[0] if up else mix(NAVAL[1], NAVAL[2], k), GLOOM[0], bright))
    for r in BELOW_RUNGS:
        for u in range(BELOW_RAILS[0] + 2, BELOW_RAILS[1]):
            put(u, r + (0 if first else 1), mix(NAVAL[5], GLOOM[0], bright))
            put(u, r + (1 if first else 0), mix(NAVAL[1], GLOOM[0], bright))
    for a in BELOW_RAILS:  # her feet, and the shade they throw
        put(a, BELOW_FOOT + 1, DARK)
        put(a + 1, BELOW_FOOT + 1, DARK)
    for a in BELOW_RAILS:
        for v in range(BELOW_HEAD + 4, BELOW_FOOT + 1):
            x, y = spot(a + 1, v)
            sx, sy = x + 1, y + 1
            if 0 <= sx < SIZE and 0 <= sy < SIZE and c.px[sx, sy][:3] not in NAVAL:
                c.put(sx, sy, mix(c.px[sx, sy][:3], DARK, 0.4))
    return c.im


SCUTTLE_AT = (15.5, 7.5)
SCUTTLE_HEAD, SCUTTLE_FOOT = 12, 29
SCUTTLE_RUNGS = (15, 19, 23, 26)


def wt_scuttle(d, opened):
    c = Cv(SIZE, SIZE)
    spot = TOWARD[d]
    first = rows_lit_first(spot)

    def put(u, v, t, alpha=255):
        x, y = spot(u, v)
        c.put(x, y, t, alpha)

    def span(v):
        """The first column of each rail: she is a little wider at the head, which is nearer the eye."""
        k = (v - SCUTTLE_HEAD) / float(SCUTTLE_FOOT - SCUTTLE_HEAD)
        half = 5 if k < 0.55 else 4
        return 15 - half + 1, 16 + half - 2, k

    # her shadow on the deck: further off the higher she stands
    for v in range(SCUTTLE_HEAD + 3, SCUTTLE_FOOT + 1):
        a, b, k = span(v)
        off = 1 + int(round(2 * (1 - k)))
        for u in [a, a + 1, b, b + 1] + (list(range(a, b + 2)) if v in SCUTTLE_RUNGS else []):
            x, y = spot(u, v)
            if 0 <= x + off < SIZE and 0 <= y + off < SIZE:
                c.put(x + off, y + off, (0, 0, 0), 60)
    overhead(c, spot, SCUTTLE_AT, opened)
    for r in SCUTTLE_RUNGS:
        a, b, k = span(r)
        for u in range(a + 2, b):
            put(u, r + (0 if first else 1), NAVAL[5])
            put(u, r + (1 if first else 0), NAVAL[1])
    for v in range(SCUTTLE_HEAD - 1, SCUTTLE_FOOT + 1):
        a, b, k = span(v)
        up = v <= SCUTTLE_HEAD  # her head, hooked over the scuttle's ring
        for n in (a, b):
            put(n, v, IRON[4] if up else mix(NAVAL[5], NAVAL[4], k))
            put(n + 1, v, IRON[2] if up else mix(NAVAL[3], NAVAL[2], k))
        if not up:
            put(a - 1, v, NAVAL[0])
            put(b + 2, v, NAVAL[0])
    a, b, _ = span(SCUTTLE_FOOT)
    for n in (a, b):  # her shod feet
        for u in (n - 1, n, n + 1, n + 2):
            put(u, SCUTTLE_FOOT + 1, RUBBER)
        put(n, SCUTTLE_FOOT, IRON[3])
        put(n + 1, SCUTTLE_FOOT, IRON[2])
    return c.im


# --- the sheet ------------------------------------------------------------------

def build():
    states = [one('periscope', periscope(False)),
              one('periscope_up', periscope(True)),
              four('wt_hatch', [wt_hatch(d, True) for d in DIRS]),
              four('wt_hatch_shut', [wt_hatch(d, False) for d in DIRS]),
              four('wt_hatch_below', [wt_hatch_below(d, True) for d in DIRS]),
              four('wt_hatch_below_shut', [wt_hatch_below(d, False) for d in DIRS]),
              four('wt_scuttle', [wt_scuttle(d, True) for d in DIRS]),
              four('wt_scuttle_shut', [wt_scuttle(d, False) for d in DIRS])]
    return [(SHEET, SIZE, states)]


def check_drawing(sheets):
    problems = []
    states = sheets[0][2]
    if tuple(name for name, _, _ in states) != STATES:
        problems.append('needs the states %s' % ', '.join(STATES))
    for name, keys, ims in states:
        if len(ims) != int(keys['dirs']):
            problems.append('%s: %d pictures for %s dirs' % (name, len(ims), keys['dirs']))
        for n, im in enumerate(ims):
            alphas = set(im.getchannel('A').tobytes())
            if name in WHOLE and alphas != {255}:
                problems.append('%s %d: must cover her whole tile' % (name, n))
            if name not in WHOLE and (0 not in alphas or 255 not in alphas):
                problems.append('%s %d: must stand clear on the floor under it' % (name, n))
    return problems


def write_preview(path, sheets, scale=4):
    """Every state and direction, labelled, at 4x on the steel floor, and again at its real size."""
    states = sheets[0][2]
    gap, label_w, head = 4, 52, 8
    real_x = label_w + 4 * (SIZE + gap) + gap
    width = real_x + (4 * (SIZE + 4)) // scale + gap * 2
    height = head + len(states) * (SIZE + gap) + gap
    out = Image.new('RGBA', (width, height), (30, 30, 34, 255))
    ground = hold_floor()
    for row, (name, _, ims) in enumerate(states):
        y = head + row * (SIZE + gap)
        for i, im in enumerate(ims):
            x = label_w + i * (SIZE + gap)
            out.alpha_composite(ground, (x, y))
            out.alpha_composite(im, (x, y))
    out = out.convert('RGB').resize((out.width * scale, out.height * scale), Image.NEAREST)
    for row, (name, _, ims) in enumerate(states):
        y = (head + row * (SIZE + gap)) * scale
        for i, im in enumerate(ims):
            tile = ground.copy()
            tile.alpha_composite(im)
            out.paste(tile.convert('RGB'), (real_x * scale + i * (SIZE + 4), y + 2 * SIZE - SIZE // 2))
    draw = ImageDraw.Draw(out)
    font = ImageFont.load_default()
    ink, dim = (236, 232, 220), (168, 168, 160)
    draw.text((label_w * scale, 4), 'icons/obj/sub_fittings.dmi at %dx, on a steel floor' % scale, fill=ink, font=font)
    draw.text((real_x * scale, 4), 'at 1x', fill=ink, font=font)
    for row, (name, keys, _) in enumerate(states):
        y = (head + row * (SIZE + gap)) * scale
        words = name.split('_')
        lines = ['_'.join(words[:2]), '_' + '_'.join(words[2:])] if len(words) > 2 else [name]
        for n, line in enumerate(lines):
            draw.text((8, y + 40 + n * 14), line, fill=ink, font=font)
        draw.text((8, y + 40 + len(lines) * 14 + 4), '%s dir%s' % (keys['dirs'], 's' if keys['dirs'] != '1' else ''),
                  fill=dim, font=font)
        if keys['dirs'] == '4':
            for i, d in enumerate(DIRS):
                draw.text(((label_w + i * (SIZE + gap)) * scale + 2, y + SIZE * scale - 12), d, fill=ink, font=font)
    path = Path(path)
    path.parent.mkdir(parents=True, exist_ok=True)
    out.save(path)


def main():
    sheets = build()
    problems = check_drawing(sheets)
    if '--check' in sys.argv:
        problems += check_sheets(sheets)
        for line in problems:
            print(line)
        print('sub fittings: %s' % ('FAILED' if problems else 'ok'))
        return 1 if problems else 0
    if problems:
        print('\n'.join(problems))
        return 1
    for path, size, states in sheets:
        write_dmi(path, states, size)
    if option('--preview'):
        write_preview(option('--preview'), sheets)
    return 0


if __name__ == '__main__':
    sys.exit(main())
