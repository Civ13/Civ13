#!/usr/bin/env python3
"""Draw the floors and ladders of a ship's storeys: her hold and bilge under
the deck, and her upper and second decks over it.

It writes one sheet:

  icons/obj/ship_storeys.dmi (32x32)
      hold_floor          top-down, tiles: dark riveted steel plating. Two
          floor frames cross each tile as raised ribs with a rivet row, the
          plates lap on a seam between them, and rust and oil lie in the
          corners
      upper_deck          top-down, tiles: narrow, sun-bleached planks with
          pitched seams, laid across the main deck's boards (wood_ship). They
          butt and are nailed on the two roof beams under each tile
      second_deck         top-down, tiles: the same planking holystoned pale
          and grey, with its beams half a tile off the upper deck's
      deck_ladder         4 dirs: a steep wooden companion ladder leaning up
          to the deck over the tile it faces. Her foot stands at the far end
          of the tile and her head, wider and brighter, with two iron hooks,
          lies at the facing edge; her shadow falls further off the higher
          she is
      bilge_boards        top-down, tiles: loose, wet, dark boards lying
          askew over two heavy frames, with standing water showing in the
          gaps between them and at their broken ends
      bilge_hatch         4 dirs: a small, rough hatch frame, flush with the
          floor it is cut in, over a short ladder and a glint of bilge water.
          The dir is the companionway's: the rail heads stand at the other
          end. Clear outside the frame, like the companionway
      bilge_hatch_below   4 dirs: the same hatch for those in the bilge,
          drawn over the whole tile. The bilge boards with the foot of the
          short ladder on them, rising to a dim square of the cabin overhead
          (no daylight reaches the bilge). The dir is the hatch's

They follow icons/obj/vessel_openings.dmi (create_vessel_openings.py), whose
palettes and below-deck boards they share. Everything is lit from the top
left. The drawing is plain pixel work with Pillow from fixed palettes; nothing
is random, so a rerun writes the same bytes.

  python3 tests/sprites/create_ship_storeys.py                  write the sheet
  python3 tests/sprites/create_ship_storeys.py --check          verify the committed sheet
  python3 tests/sprites/create_ship_storeys.py --preview <png>  also write a review sheet
"""
import sys
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont

sys.path.insert(0, str(Path(__file__).resolve().parent))
from create_bollards import noise, option  # noqa: E402
from create_built_railings import Cv, WOOD, IRON  # noqa: E402
from create_ship_edges import (write_dmi, check_sheets, backdrop, four,  # noqa: E402
                               HULL, PLATE, RUST, DARK)
from create_vessel_openings import mix, below_deck, HOLD, SOOT, BILGE  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
SHEET = ROOT / 'icons/obj/ship_storeys.dmi'

SIZE = 32
EDGE = SIZE - 1
DIRS = ('SOUTH', 'NORTH', 'EAST', 'WEST')  # DMI order for dirs = 4
STATES = ('hold_floor', 'upper_deck', 'second_deck', 'deck_ladder',
          'bilge_boards', 'bilge_hatch', 'bilge_hatch_below')

# u runs across a piece and v from its head: where they fall for each dir
SPOT = {'NORTH': lambda u, v: (u, v), 'SOUTH': lambda u, v: (u, EDGE - v),
        'WEST': lambda u, v: (v, u), 'EAST': lambda u, v: (EDGE - v, u)}
TURNED = ('SOUTH', 'EAST')  # v runs against the light: the lit and shaded edges swap


def one(name, im):
    return (name, {'dirs': '1', 'frames': '1'}, [im])


# --- hold floor -----------------------------------------------------------------

GRIME = (22, 22, 22)
OIL = (16, 18, 22)
HOLD_RIBS = (7, 23)  # the top row of each floor frame
HOLD_LAP = 16        # the row the plates lap on


def hold_floor():
    c = Cv(SIZE, SIZE)
    for y in range(SIZE):
        for x in range(SIZE):
            plate = (x // 16 + (1 if y >= HOLD_LAP else 0)) % 2
            n = noise(x // 2, y // 2, 71 + plate)
            t = PLATE[2] if n < 0.55 else PLATE[3] if n < 0.93 else PLATE[1]
            t = mix(t, GRIME, 0.18 + 0.10 * plate)
            # the dirt gathers against the frames and the lap
            near = min(min(abs(y - (r + 2)), abs(r - 1 - y)) for r in HOLD_RIBS)
            if near == 0:
                t = mix(t, GRIME, 0.45)
            elif near == 1 and noise(x, y, 72) < 0.5:
                t = mix(t, GRIME, 0.3)
            c.put(x, y, t)
    # the lap of the plates, and the butts between them
    for x in range(SIZE):
        c.put(x, HOLD_LAP, PLATE[0])
        c.put(x, HOLD_LAP + 1, mix(PLATE[4], GRIME, 0.3))
    for x, y0, y1 in ((15, 0, HOLD_LAP - 1), (31, HOLD_LAP + 1, EDGE)):
        c.col(x, y0, y1, PLATE[0])
        c.col((x + 1) % SIZE, y0, y1, mix(PLATE[3], GRIME, 0.25))
    for x in range(2, SIZE, 4):
        c.put(x, HOLD_LAP + 3, PLATE[4])
        c.put(x, HOLD_LAP + 4, PLATE[0])
    for y in (2, 12):
        for x in (13, 18):
            c.put(x, y, PLATE[4])
            c.put(x, y + 1, PLATE[0])
    # the floor frames: a raised rib with a rivet row
    for r in HOLD_RIBS:
        for x in range(SIZE):
            c.put(x, r - 1, PLATE[0])
            c.put(x, r, PLATE[4] if noise(x // 3, r, 73) > 0.25 else PLATE[3])
            c.put(x, r + 1, PLATE[2])
            c.put(x, r + 2, PLATE[0])
            c.put(x, r + 3, mix(c.px[x, r + 3][:3], GRIME, 0.5))
        for x in range(1, SIZE, 4):
            c.put(x, r, PLATE[5])
            c.put(x + 1, r + 1, PLATE[0])
    # rust weeping from the rivets, and oil
    for x, y in ((5, 11), (6, 11), (5, 12), (21, 27), (22, 27), (22, 28), (29, 11), (9, 28)):
        c.put(x, y, mix(RUST, c.px[x, y][:3], 0.45))
    for x, y in ((25, 3), (26, 3), (26, 4), (27, 4), (10, 20), (11, 20), (11, 21), (3, 29), (4, 29)):
        c.put(x, y, mix(OIL, c.px[x, y][:3], 0.35))
    return c.im


# --- upper and second decks -----------------------------------------------------

PITCH = (44, 32, 24)
SUN_DECK = [mix(WOOD[3], (150, 132, 104), 0.45), mix(WOOD[4], (176, 158, 124), 0.5),
            mix(WOOD[5], (204, 188, 150), 0.5)]
PALE_DECK = [(150, 140, 122), (178, 168, 148), (202, 194, 174)]


def storey_deck(tones, beams, seed, seam):
    """Narrow planks running up the tile, butted and nailed on the two beams under it."""
    c = Cv(SIZE, SIZE)
    for y in range(SIZE):
        for x in range(SIZE):
            plank, r = divmod(x, 4)
            if r == 3:
                c.put(x, y, seam)
                continue
            n = noise(x, (y + 7 * plank) // 5, seed)
            t = tones[2] if r == 0 and n > 0.35 else tones[0] if r == 2 and n < 0.4 else tones[1]
            if noise(x, y, seed + 1) > 0.97:
                t = tones[0]
            butt = beams[(plank * 3 + plank // 2) % 2] if plank % 2 == 0 else None
            for b in beams:
                d = (y - b) % SIZE
                if butt == b and d == 0:
                    t = seam          # two planks butt on the beam
                elif butt == b and d == 1:
                    t = tones[2]
                elif r == 1 and ((butt == b and d in (SIZE - 2, 3)) or (butt != b and d == 1)):
                    t = mix(seam, tones[0], 0.25)  # nailed down to it
                elif d in (0, 1, 2) and t != seam:
                    t = mix(t, tones[0], 0.22)     # the wear along the beam under the planks
            c.put(x, y, t)
    return c.im


def upper_deck():
    return storey_deck(SUN_DECK, (7, 23), 81, PITCH)


def second_deck():
    return storey_deck(PALE_DECK, (15, 31), 85, mix(PITCH, (90, 84, 74), 0.35))


# --- deck ladder ----------------------------------------------------------------

LADDER_HEAD, LADDER_FOOT = 1, 29
LADDER_TREADS = (4, 8, 12, 16, 20, 24)


def deck_ladder(d):
    c = Cv(SIZE, SIZE)
    spot = SPOT[d]
    turned = d in TURNED

    def put(u, v, t, alpha=255):
        x, y = spot(u, v)
        c.put(x, y, t, alpha)

    def span(v):
        """The stringers' outer columns: she is wider at the head, which is nearer the eye."""
        k = (v - LADDER_HEAD) / float(LADDER_FOOT - LADDER_HEAD)
        half = 8 - int(round(3 * k))
        return 15 - half + 1, 16 + half - 1, k

    # her shadow on the deck: further off the higher she stands
    for v in range(LADDER_HEAD, LADDER_FOOT + 1):
        u0, u1, k = span(v)
        off = 1 + int(round(3 * (1 - k)))
        for u in list(range(u0, u0 + 3)) + list(range(u1 - 2, u1 + 1)) + \
                (list(range(u0, u1 + 1)) if v in LADDER_TREADS or v - 1 in LADDER_TREADS else []):
            x, y = spot(u, v)
            if 0 <= x + off < SIZE and 0 <= y + off < SIZE:
                c.put(x + off, y + off, (0, 0, 0), 60)
    # the treads, brighter toward the head
    for v in LADDER_TREADS:
        u0, u1, k = span(v)
        top, front = mix(WOOD[5], WOOD[4], k), mix(WOOD[3], WOOD[2], k)
        for u in range(u0 + 2, u1 - 1):
            worn = abs(u - 15.5) < 3 and noise(u, v, 91) > 0.4
            put(u, v + (1 if turned else 0), mix(top, WOOD[4], 0.5) if worn else top)
            put(u, v + (0 if turned else 1), front)
            put(u, v + (-1 if turned else 2), WOOD[0], 150)  # the shade under the tread
    # the stringers
    for v in range(LADDER_HEAD, LADDER_FOOT + 1):
        u0, u1, k = span(v)
        for a in (u0, u1 - 2):
            put(a, v, mix(WOOD[5], WOOD[3], k))
            put(a + 1, v, mix(WOOD[4], WOOD[2], k))
            put(a + 2, v, WOOD[0] if a == u0 else WOOD[1])
        put(u0 - 1, v, WOOD[0])
        put(u1 + 1, v, WOOD[0])
    for end, t in ((LADDER_HEAD - 1, WOOD[0]), (LADDER_FOOT + 1, WOOD[0])):
        u0, u1, _ = span(min(max(end, LADDER_HEAD), LADDER_FOOT))
        for a in (u0, u1 - 2):
            for u in range(a, a + 3):
                put(u, end, t)
    # the iron hooks that hold her head to the deck above, and her shod feet
    u0, u1, _ = span(LADDER_HEAD)
    for a in (u0, u1 - 2):
        for u in range(a, a + 3):
            put(u, LADDER_HEAD, IRON[4])
            put(u, LADDER_HEAD + 1, IRON[2])
        put(a + 1, LADDER_HEAD, IRON[5])
    u0, u1, _ = span(LADDER_FOOT)
    for a in (u0, u1 - 2):
        for u in range(a, a + 3):
            put(u, LADDER_FOOT, WOOD[1])
    return c.im


# --- bilge ----------------------------------------------------------------------

WATER = [(10, 16, 20), (18, 28, 34), (30, 46, 54), (58, 82, 90)]
WET = (20, 30, 34)
SODDEN = [mix(t, WET, 0.32) for t in BILGE]  # the below-deck boards, soaked
BILGE_FRAMES = (6, 22)  # the top row of each frame; four rows deep
# the loose boards: x0, x1, rows where one is broken off (its gap), and the row from which it lies a pixel askew
BILGE_BOARDS = ((0, 5, (3,), None), (7, 12, (14, 15), 20), (14, 18, (), None),
                (20, 25, (28, 29), 9), (27, 30, (11,), None))


def bilge_under(c):
    """Her bottom under the boards: standing water over the frames."""
    for y in range(SIZE):
        for x in range(SIZE):
            n = noise(x // 2, y, 101)
            t = WATER[0] if n < 0.6 else WATER[1]
            if noise(x // 3, y, 102) > 0.93:
                t = WATER[2]  # a glint along a ripple
            c.put(x, y, t)
    for f in BILGE_FRAMES:
        for x in range(SIZE):
            c.put(x, f, mix(HULL[2], WET, 0.4) if noise(x // 3, f, 103) > 0.3 else mix(HULL[1], WET, 0.4))
            c.put(x, f + 1, mix(HULL[1], WET, 0.4))
            c.put(x, f + 2, mix(HULL[1], WET, 0.5))
            c.put(x, f + 3, mix(HULL[0], WATER[0], 0.5))  # her foot in the water
            c.put(x, f - 1, mix(WATER[1], WATER[3], 0.35))  # the water lapping against her


def bilge_boards():
    c = Cv(SIZE, SIZE)
    bilge_under(c)
    for i, (x0, x1, gaps, askew) in enumerate(BILGE_BOARDS):
        for y in range(SIZE):
            if y in gaps:
                continue
            shift = 1 if askew is not None and y >= askew else 0
            a, b = x0 + shift, x1 + shift
            for x in range(a, b + 1):
                n = noise(x, (y + 5 * i) // 6, 104)
                t = SODDEN[4] if x == a and noise(x, y // 5, 105) > 0.3 else SODDEN[2] if n < 0.35 else SODDEN[3]
                if x == b:
                    t = SODDEN[1]
                n = noise(x, y, 106)
                if n > 0.95:
                    t = SODDEN[1]             # rot and dirt
                elif n < 0.035:
                    t = mix(SODDEN[4], WATER[3], 0.5)  # the wet shines
                if y - 1 in gaps or (y == 0 and EDGE in gaps):
                    t = SODDEN[4]             # a broken end, lit
                elif y + 1 in gaps:
                    t = SODDEN[1]
                c.put(x % SIZE, y, t)
            if b + 1 < SIZE and c.px[b + 1, y][:3] not in SODDEN:
                c.put(b + 1, y, mix(c.px[b + 1, y][:3], DARK, 0.55))  # the board's shade on what lies under
    # a few nails still hold them to the frames
    for x, y in ((2, 7), (9, 23), (16, 7), (16, 23), (23, 7), (28, 23)):
        c.put(x, y, IRON[2])
    # water standing over the lowest boards
    for x, y in ((14, 29), (15, 29), (16, 30), (15, 30), (17, 30), (2, 16), (3, 16), (3, 17), (28, 2), (29, 2)):
        c.put(x, y, mix(c.px[x, y][:3], WATER[2], 0.55))
    for x, y in ((15, 28), (2, 15), (28, 1)):
        c.put(x, y, mix(c.px[x, y][:3], WATER[3], 0.6))
    return c.im


TRAP = (9, 22, 6, 25)  # the bilge hatch's frame for NORTH: u0, u1, v0, v1
TRAP_RUNGS = (2, 6, 9)  # rows of the rungs from the head of the ladder


def bilge_hatch(d):
    c = Cv(SIZE, SIZE)
    spot = SPOT[d]
    u0, u1, v0, v1 = TRAP
    cells = {}
    for v in range(v0, v1 + 1):
        for u in range(u0, u1 + 1):
            cells[spot(u, v)] = (u, v)
    xs = [p[0] for p in cells]
    ys = [p[1] for p in cells]
    x0, x1, y0, y1 = min(xs), max(xs), min(ys), max(ys)
    # the frame: rough, dark timber let into the floor, with no coaming
    for (x, y) in cells:
        ring = min(x - x0, y - y0, x1 - x, y1 - y)
        near = x - x0 == ring or y - y0 == ring
        if ring == 0:
            t = HULL[0]
        elif ring == 1:
            t = (HULL[4] if noise(x // 2, y // 2, 111) > 0.3 else HULL[3]) if near else HULL[2]
        elif ring == 2:
            t = DARK if near else HULL[1]  # the inner faces
        else:
            continue
        c.put(x, y, t)
    for k in (1,):  # the corners are halved, not mitred
        for x, y in ((x0 + k, y0 + k), (x1 - k, y0 + k), (x0 + k, y1 - k), (x1 - k, y1 - k)):
            c.put(x, y, HULL[1])
    for x, y in ((x0 + 1, y0 + 1), (x1 - 1, y1 - 1)):
        c.put(x, y, IRON[3])
    # the well: a short ladder down to the bilge, and her water at the bottom
    iu0, iu1, iv0, iv1 = u0 + 3, u1 - 3, v0 + 3, v1 - 3
    for v in range(iv0, iv1 + 1):
        for u in range(iu0, iu1 + 1):
            w = v - iv0
            t = mix(HOLD[1], SOOT, min(1.0, w / 6.0))
            if w >= 10:
                t = WATER[0] if noise(u, v, 112) < 0.7 else WATER[1]
            x, y = spot(u, v)
            c.put(x, y, t)
    for u, v in ((iu0 + 2, iv1 - 1), (iu0 + 3, iv1 - 1), (iu1 - 1, iv1 - 3), (iu0 + 4, iv1 - 2)):
        x, y = spot(u, v)
        c.put(x, y, WATER[2] if u != iu0 + 3 else WATER[3])
    for w in range(-2, 11):
        k = min(1.0, max(0, w) / 10.0)
        rail = mix(HULL[4], HOLD[0], k) if w >= 0 else HULL[5] if w == -2 else HULL[4]
        for u, t in ((iu0 + 1, rail), (iu1 - 1, mix(rail, HOLD[0], 0.3) if w >= 0 else rail)):
            x, y = spot(u, iv0 + w)
            c.put(x, y, t)
        if w in TRAP_RUNGS:
            for u in range(iu0 + 2, iu1 - 1):
                x, y = spot(u, iv0 + w)
                c.put(x, y, mix(HULL[5], HOLD[1], k))
    # right under the frame's lit runs
    ix0, iy0 = x0 + 3, y0 + 3
    for (x, y) in cells:
        ring = min(x - x0, y - y0, x1 - x, y1 - y)
        if ring >= 3 and (x == ix0 or y == iy0):
            c.put(x, y, mix(c.px[x, y][:3], SOOT, 0.55))
    return c.im


GLOOM = ((4, 6, 12), 0.42)      # how dark the bilge lies away from the hatch
LAMP = (196, 150, 96)           # what light there is in the cabin overhead
TRAP_ABOVE = (10, 21, 3, 13)    # the hatch overhead: u0, u1, v0, v1
BELOW_RUNGS = (8, 13, 17, 20, 23)
BELOW_FOOT = 25


def bilge_hatch_below(d):
    c = Cv(SIZE, SIZE)
    floor = bilge_boards().load()
    spot = SPOT[d]
    turned = d in TURNED

    def put(u, v, t):
        x, y = spot(u, v)
        c.put(x, y, t)

    for v in range(SIZE):
        for u in range(SIZE):
            dist = (((u - 15.5) / 14.0) ** 2 + ((v - 14.0) / 14.0) ** 2) ** 0.5
            k = max(0, min(4, int(round((1.0 - dist) * 6.0)))) / 4.0  # a faint pool under the hatch
            x, y = spot(u, v)
            t = floor[x, y][:3]
            c.put(x, y, mix(mix(t, GLOOM[0], GLOOM[1]), mix(t, LAMP, 0.12), k))
    # the hatch overhead: the floor's thickness round a dim square of the cabin
    u0, u1, v0, v1 = TRAP_ABOVE
    for v in range(v0, v1 + 1):
        for u in range(u0, u1 + 1):
            ring = min(u - u0, v - v0, u1 - u, v1 - v)
            if ring == 0:
                t = DARK
            elif ring == 1:
                t = HULL[3] if u == u1 - 1 or v == v1 - 1 else HULL[1]
            else:
                # the cabin's deckhead: its beams, in what light the cabin has
                t = mix(HULL[3], LAMP, 0.35) if (u - u0) % 4 != 1 else HULL[2]
                if u - u0 == 2 or v - v0 == 2:
                    t = mix(t, DARK, 0.45)
            put(u, v, t)
    # the ladder, from the hatch down to her foot on the boards
    for v in range(v1 - 3, BELOW_FOOT + 1):
        k = (v - (v1 - 3)) / float(BELOW_FOOT - (v1 - 3))
        for u, t in ((12, mix(HULL[4], HULL[5], k)), (13, mix(HULL[2], HULL[3], k)),
                     (18, mix(HULL[4], HULL[5], k)), (19, mix(HULL[2], HULL[3], k))):
            put(u, v, t)
    for v in BELOW_RUNGS:
        for u in range(14, 18):
            put(u, v + (1 if turned else 0), HULL[5])
            put(u, v + (0 if turned else 1), HULL[2])
    for u in (12, 13, 18, 19):
        put(u, BELOW_FOOT + 1, DARK)
    for u in (14, 15, 16, 17, 20):  # her shade on the boards
        x, y = spot(u, BELOW_FOOT + 1)
        c.put(x, y, mix(c.px[x, y][:3], DARK, 0.5))
    return c.im


# --- the sheet ------------------------------------------------------------------

def build():
    states = [one('hold_floor', hold_floor()),
              one('upper_deck', upper_deck()),
              one('second_deck', second_deck()),
              four('deck_ladder', [deck_ladder(d) for d in DIRS]),
              one('bilge_boards', bilge_boards()),
              four('bilge_hatch', [bilge_hatch(d) for d in DIRS]),
              four('bilge_hatch_below', [bilge_hatch_below(d) for d in DIRS])]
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
            alphas = set(p[3] for p in im.get_flattened_data()) if hasattr(im, 'get_flattened_data') \
                else set(p[3] for p in im.getdata())
            whole = name in ('hold_floor', 'upper_deck', 'second_deck', 'bilge_boards', 'bilge_hatch_below')
            if whole and alphas != {255}:
                problems.append('%s %d: a floor must cover her whole tile' % (name, n))
            if not whole and (0 not in alphas or 255 not in alphas):
                problems.append('%s %d: must stand clear on the floor under it' % (name, n))
    return problems


UNDER = {'deck_ladder': 'deck', 'bilge_hatch': 'cabin'}  # what the clear states are shown standing on


def write_preview(path, sheets, scale=4):
    """Every state and direction, labelled, at 4x; and each floor as a 3x3 run of tiles at 2x."""
    states = sheets[0][2]
    gap, label_w, head = 4, 52, 8
    tiles_x = label_w + 4 * (SIZE + gap) + gap
    width = tiles_x + 3 * SIZE // 2 + SIZE + gap * 3
    height = head + len(states) * (SIZE + gap) + gap
    out = Image.new('RGBA', (width, height), (30, 30, 34, 255))
    grounds = {'deck': backdrop(SIZE, SIZE, (128, 96, 62), 40), 'cabin': below_deck()}
    for row, (name, _, ims) in enumerate(states):
        y = head + row * (SIZE + gap)
        for i, im in enumerate(ims):
            x = label_w + i * (SIZE + gap)
            if name in UNDER:
                out.alpha_composite(grounds[UNDER[name]], (x, y))
            out.alpha_composite(im, (x, y))
    out = out.convert('RGB').resize((out.width * scale, out.height * scale), Image.NEAREST)
    for row, (name, keys, ims) in enumerate(states):
        y = (head + row * (SIZE + gap)) * scale
        if keys['dirs'] == '1':  # how the floor tiles
            run = Image.new('RGBA', (3 * SIZE, 3 * SIZE))
            for n in range(9):
                run.alpha_composite(ims[0], ((n % 3) * SIZE, (n // 3) * SIZE))
            run = run.convert('RGB').resize((run.width * 2, run.height * 2), Image.NEAREST)
            out.paste(run.crop((0, 0, run.width, SIZE * scale)), (tiles_x * scale, y))
        else:  # the same frames at their real size
            for i, im in enumerate(ims):
                tile = grounds[UNDER.get(name, 'cabin')].copy()
                tile.alpha_composite(im)
                out.paste(tile.convert('RGB'), (tiles_x * scale + i * (SIZE + 4), y + 2 * SIZE - SIZE // 2))
    draw = ImageDraw.Draw(out)
    font = ImageFont.load_default()
    ink, dim = (236, 232, 220), (168, 168, 160)
    draw.text((label_w * scale, 4), 'icons/obj/ship_storeys.dmi at 4x', fill=ink, font=font)
    draw.text((tiles_x * scale, 4), 'floors tiled at 2x; others at 1x', fill=ink, font=font)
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
        print('ship storeys: %s' % ('FAILED' if problems else 'ok'))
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
