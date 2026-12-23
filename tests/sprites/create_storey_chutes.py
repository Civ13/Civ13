#!/usr/bin/env python3
"""Hand-placed 32px chutes, bins and dumbwaiters, icons/obj/storey_chutes.dmi.

Single-direction 32x32 states:

  trash_chute          a small wooden wall hatch in the upper part of the tile:
                       a plank frame around a flap that tilts out at the top
                       (a dark slot shows above its lip), an iron pull bar and
                       two iron hinges along the bottom.
  trash_chute_iron     the same hatch in dark riveted iron with a bright
                       D-shaped pull handle.
  laundry_chute        the wooden hatch with a cream linen-painted flap
                       carrying a blue shirt, and a corner of white cloth
                       caught in the slot.
  chute_bin            a wooden refuse box for the foot of a chute: a plank
                       lid with a grip, battens across the front.
  chute_bin_open       the lid stood up behind, the dark inside with scraps.
  chute_bin_iron       a riveted iron refuse bin with side lugs.
  chute_bin_iron_open  the same with the lid up and scraps inside.
  laundry_hamper       a tapered woven wicker hamper with a domed lid and knob.
  laundry_hamper_open  the lid leaning behind, linen heaped over the rim and a
                       blue garment hanging down the front.
  dumbwaiter           a dark wood wall cabinet with a cornice, an iron pulley
                       wheel in the head, a haul rope in a channel down the
                       right side and a closed door. The little window in the
                       door shows the lit car, and the rope's toggle hangs low.
  dumbwaiter_open      the door swung open to the left, the small car with its
                       shelf hanging on its rope inside.
  dumbwaiter_away      the closed cabinet with the car on another floor: the
                       window is black with only the bare ropes in it and the
                       toggle has run up to the head.
  dumbwaiter_leaves_up, dumbwaiter_leaves_down, dumbwaiter_comes_up,
  dumbwaiter_comes_down
                       played once: the lit car slides out of the window or
                       into it and its light goes or comes, while the rope runs
                       and its toggle goes from one end to the other.
  dumbwaiter_rope_up, dumbwaiter_rope_down
                       the closed cabinet while the car is between storeys and
                       the rope runs. The car goes the way that is named.
  dumbwaiter_car       the car from the front, which a tilted view shows on its
                       way (code/modules/free_view/hauling.dm).
  dumbwaiter_line, dumbwaiter_line_up, dumbwaiter_line_down
                       its two ropes over one storey, still and running.

Every pixel is placed by this script from the fixed palettes below (Pillow
only); no external or generated artwork. The plank ramp is sampled from
crate.dmi's woodencrate, the dark cabinet wood and brass from closet.dmi's
cabinet_closed and the iron from closet.dmi's iron_wall and crate.dmi's
largebin, so the pieces sit beside the existing furniture. Like those, each
piece is outlined in the darkest tone of its own material and lit from the
upper left. Nothing is random, so a rerun writes the same bytes.

  python3 tests/sprites/create_storey_chutes.py                  write the sheet
  python3 tests/sprites/create_storey_chutes.py --check          verify the committed sheet
  python3 tests/sprites/create_storey_chutes.py --preview <png>  also write a labelled review sheet

Released under Civ13 AGPL-3.0.
"""
import sys
from pathlib import Path
from PIL import Image, ImageDraw, PngImagePlugin

ROOT = Path(__file__).resolve().parents[2]
SHEET = ROOT / 'icons/obj/storey_chutes.dmi'

SIZE = 32
COLS = 4

# nine-step ramps, lightest first; the last two are the outline and the void
WOOD = [(197, 140, 98), (186, 119, 68), (164, 104, 60), (148, 94, 54), (128, 81, 47),
        (108, 69, 40), (94, 60, 32), (69, 44, 24), (49, 33, 17)]
IRON = [(140, 140, 140), (125, 125, 125), (108, 108, 108), (98, 98, 98), (90, 90, 90),
        (78, 78, 78), (63, 63, 63), (48, 48, 48), (30, 30, 30)]
CABINET = [(170, 105, 74), (144, 85, 59), (130, 77, 53), (117, 69, 48), (104, 61, 42),
           (90, 53, 37), (68, 48, 33), (55, 36, 25), (41, 29, 20)]
WICKER = [(232, 200, 142), (214, 178, 120), (190, 150, 92), (160, 120, 70), (124, 90, 50),
          (88, 62, 34), (58, 40, 22)]
LINEN = [(246, 241, 228), (228, 220, 200), (198, 188, 165), (158, 148, 128)]
BLUE = [(112, 148, 196), (84, 118, 168), (56, 82, 124)]
BRASS = [(251, 239, 151), (247, 187, 67)]
ROPE = [(226, 208, 160), (186, 164, 112), (134, 114, 74)]
DARK = (22, 17, 14)
SCRAPS = {'g': (104, 138, 64), 'G': (70, 98, 44), 'b': (226, 218, 194), 'r': (172, 72, 50),
          'p': (196, 186, 160), 'k': (120, 84, 48)}


def new():
    return Image.new('RGBA', (SIZE, SIZE))


def put(im, x, y, c):
    if 0 <= x < SIZE and 0 <= y < SIZE:
        im.putpixel((x, y), tuple(c) + (255,))


def rect(im, x0, y0, x1, y1, c):
    for y in range(y0, y1 + 1):
        for x in range(x0, x1 + 1):
            put(im, x, y, c)


def box(im, x0, y0, x1, y1, c):
    rect(im, x0, y0, x1, y0, c)
    rect(im, x0, y1, x1, y1, c)
    rect(im, x0, y0, x0, y1, c)
    rect(im, x1, y0, x1, y1, c)


def stamp(im, x, y, rows, colours):
    for dy, row in enumerate(rows):
        for dx, ch in enumerate(row):
            if ch in colours:
                put(im, x + dx, y + dy, colours[ch])


# ---------------------------------------------------------------- wall hatches

SHIRT = ('.XX..XX.',
         'XXXXXXXX',
         'XXxXXxXX',
         '.XXXXXX.',
         '.XXXXXX.',
         '.xxxxxx.')


def hatch(ramp, kind):
    """A wall hatch, 18x18 at (7,4): frame, dark throat and a flap tilted out."""
    im = new()
    box(im, 7, 4, 24, 21, ramp[7])
    rect(im, 8, 5, 23, 20, ramp[3])
    rect(im, 8, 5, 23, 5, ramp[1])            # lit top rail
    rect(im, 8, 6, 8, 20, ramp[2])            # lit left stile
    rect(im, 23, 6, 23, 20, ramp[5])
    rect(im, 9, 20, 23, 20, ramp[5])
    if ramp is IRON:
        for x, y in ((9, 6), (22, 6), (9, 19), (22, 19), (15, 5), (16, 5), (15, 20), (16, 20)):
            put(im, x, y, ramp[0])
    else:
        for x in (13, 18):                    # plank joints in the rails
            put(im, x, 5, ramp[3])
            put(im, x, 20, ramp[6])
        for y in (10, 15):
            put(im, 8, y, ramp[4])
            put(im, 23, y, ramp[6])
    rect(im, 10, 7, 21, 18, ramp[8])          # the throat
    box(im, 9, 6, 22, 19, ramp[6])
    rect(im, 10, 7, 21, 7, DARK)              # slot above the tilted flap

    face = LINEN if kind == 'laundry' else ramp
    body, lit, shade = (face[1], face[0], face[2]) if kind == 'laundry' else (ramp[2], ramp[1], ramp[4])
    rect(im, 10, 9, 21, 17, body)
    rect(im, 10, 9, 10, 17, lit)
    rect(im, 21, 9, 21, 17, shade)
    rect(im, 10, 17, 21, 17, shade)
    rect(im, 9, 8, 22, 8, ramp[0])            # the lip leans out past the frame
    put(im, 9, 9, ramp[5])                    # cheeks under the lip
    put(im, 22, 9, ramp[6])
    if kind == 'wood':
        for y in range(9, 17):
            put(im, 14, y, ramp[3])           # two plank seams
            put(im, 18, y, ramp[3])
    rect(im, 10, 18, 21, 18, ramp[7])         # hinge line
    for x in (12, 13, 18, 19):
        put(im, x, 18, IRON[1] if ramp is not IRON else IRON[0])
        put(im, x, 17, IRON[5] if ramp is not IRON else IRON[2])

    if kind == 'wood':                        # iron pull bar
        rect(im, 13, 11, 18, 11, IRON[1])
        rect(im, 13, 12, 18, 12, IRON[6])
        put(im, 13, 13, ramp[4])
        put(im, 18, 13, ramp[4])
    elif kind == 'iron':                      # bright D handle standing off the flap
        rect(im, 13, 11, 18, 11, (188, 188, 192))
        put(im, 13, 12, (160, 160, 164))
        put(im, 18, 12, (160, 160, 164))
        put(im, 13, 13, (160, 160, 164))
        put(im, 18, 13, (160, 160, 164))
        rect(im, 14, 12, 17, 12, ramp[6])
        rect(im, 13, 14, 18, 14, ramp[5])
        for x, y in ((11, 10), (20, 10), (11, 16), (20, 16)):
            put(im, x, y, ramp[0])
    else:                                     # shirt plaque and a caught cloth
        stamp(im, 12, 10, SHIRT, {'X': BLUE[1], 'x': BLUE[2]})
        put(im, 13, 10, BLUE[0])
        put(im, 12, 11, BLUE[0])
        for x, y, c in ((18, 7, LINEN[1]), (19, 7, LINEN[0]), (20, 7, LINEN[0]), (21, 7, LINEN[2]),
                        (19, 8, LINEN[0]), (20, 8, LINEN[0]), (21, 8, LINEN[2]),
                        (20, 9, LINEN[0]), (21, 9, LINEN[2]), (20, 10, LINEN[2])):
            put(im, x, y, c)
    return im


# ------------------------------------------------------------------------ bins

SCRAP_ROWS = ('..gg....b.....kk....',
              '.gGgg.rrbb..p.kkk.g.',
              'gGGgkkrrrbpppkkkgGg.')


def bin_body(im, ramp, top):
    """The front of a refuse box from row `top` down to row 27."""
    iron = ramp is IRON
    rect(im, 5, top, 26, 27, ramp[7])
    rect(im, 6, top, 25, 26, ramp[2] if not iron else ramp[3])
    rect(im, 6, top, 6, 26, ramp[1] if not iron else ramp[2])
    rect(im, 25, top, 25, 26, ramp[5])
    rect(im, 24, top, 24, 26, ramp[4])
    rect(im, 6, 26, 25, 26, ramp[5])
    if iron:
        rect(im, 6, top + 1, 25, top + 1, ramp[1])      # rolled rim
        rect(im, 6, top + 2, 25, top + 2, ramp[5])
        for y in (top + 4, 24):
            for x in range(7, 25, 3):
                put(im, x, y, ramp[0])
                put(im, x, y + 1, ramp[6])
        rect(im, 15, top + 3, 15, 25, ramp[5])          # plate seam
        rect(im, 16, top + 3, 16, 25, ramp[2])
        for x0 in (3, 27):                              # carrying lugs
            rect(im, x0, 19, x0 + 1, 21, ramp[7])
            put(im, x0 if x0 == 3 else x0 + 1, 20, ramp[2])
        im.putpixel((5, 27), (0, 0, 0, 0))              # rounded foot
        im.putpixel((26, 27), (0, 0, 0, 0))
        put(im, 6, 26, ramp[7])
        put(im, 25, 26, ramp[7])
    else:
        for x in (10, 15, 20):                          # plank seams
            rect(im, x, top, x, 26, ramp[4])
            rect(im, x + 1, top, x + 1, 26, ramp[1])
        for y in (top + 2, 22):                         # battens
            rect(im, 6, y, 25, y, ramp[0])
            rect(im, 6, y + 1, 25, y + 1, ramp[1])
            rect(im, 6, y + 2, 25, y + 2, ramp[5])
            for x in (8, 23):
                put(im, x, y + 1, IRON[5])              # nail heads


def chute_bin(ramp, is_open):
    im = new()
    iron = ramp is IRON
    if not is_open:
        bin_body(im, ramp, 16)
        rect(im, 6, 16, 25, 16, ramp[6])                # shadow under the lid
        rect(im, 5, 9, 26, 9, ramp[7])
        rect(im, 4, 10, 27, 15, ramp[7])
        rect(im, 5, 10, 26, 13, ramp[1] if not iron else ramp[2])
        rect(im, 5, 10, 26, 10, ramp[0])
        rect(im, 5, 14, 26, 14, ramp[4] if not iron else ramp[5])   # lid's front edge
        if iron:
            for x in range(6, 26, 4):
                put(im, x, 14, ramp[0])
            rect(im, 13, 11, 18, 11, (188, 188, 192))   # handle
            rect(im, 13, 12, 18, 12, ramp[6])
        else:
            for x in (10, 15, 20):
                rect(im, x, 10, x, 13, ramp[3])
            rect(im, 13, 11, 18, 12, ramp[5])           # wooden grip
            rect(im, 13, 11, 18, 11, ramp[3])
            rect(im, 13, 13, 18, 13, ramp[4])
        return im
    # lid stood up behind
    rect(im, 5, 2, 26, 11, ramp[7])
    rect(im, 6, 3, 25, 10, ramp[4] if not iron else ramp[5])
    rect(im, 6, 3, 25, 3, ramp[2] if not iron else ramp[3])
    rect(im, 25, 4, 25, 10, ramp[6])
    if iron:
        for x in range(8, 25, 4):
            put(im, x, 5, ramp[2])
        rect(im, 6, 9, 25, 9, ramp[6])
    else:
        for x in (10, 15, 20):
            rect(im, x, 4, x, 10, ramp[6])
        for y in (5, 8):
            rect(im, 6, y, 25, y, ramp[3])
            rect(im, 6, y + 1, 25, y + 1, ramp[6])
    # the inside
    rect(im, 5, 12, 26, 15, ramp[7])
    rect(im, 6, 12, 25, 15, DARK)
    rect(im, 6, 12, 25, 12, ramp[8])
    stamp(im, 6, 13, SCRAP_ROWS, SCRAPS)
    bin_body(im, ramp, 16)
    rect(im, 6, 16, 25, 16, ramp[0])                    # lit front rim
    return im


# ---------------------------------------------------------------------- hamper

def hamper_inset(y):
    return 0 if y < 19 else 1 if y < 25 else 2


def weave(x, y):
    """Over-and-under canes: two pixel blocks in alternating tones."""
    over = ((x // 2) + (y // 2)) % 2 == 0
    if over:
        return WICKER[1] if y % 2 == 0 else WICKER[2]
    return WICKER[3] if y % 2 == 0 else WICKER[4]


def hamper_basket(im):
    for y in range(14, 29):
        x0, x1 = 6 + hamper_inset(y), 25 - hamper_inset(y)
        for x in range(x0, x1 + 1):
            c = weave(x, y)
            if x >= x1 - 2:
                c = WICKER[min(5, WICKER.index(c) + 1)]   # shaded right flank
            elif x <= x0 + 2 and WICKER.index(c) > 0:
                c = WICKER[WICKER.index(c) - 1]
            put(im, x, y, c)
        put(im, x0, y, WICKER[5])
        put(im, x1, y, WICKER[6])
    rect(im, 8, 28, 23, 28, WICKER[6])
    rect(im, 9, 27, 22, 27, WICKER[4])                    # foot ring
    rect(im, 5, 13, 26, 15, WICKER[5])                    # plaited rim
    rect(im, 6, 13, 25, 13, WICKER[0])
    for x in range(6, 26):
        put(im, x, 14, WICKER[1] if x % 3 else WICKER[3])
    rect(im, 6, 15, 25, 15, WICKER[4])


def laundry_hamper(is_open):
    im = new()
    if not is_open:
        hamper_basket(im)
        spans = {6: (14, 17), 7: (13, 18), 8: (10, 21), 9: (8, 23), 10: (6, 25), 11: (5, 26), 12: (5, 26)}
        for y, (x0, x1) in spans.items():
            for x in range(x0, x1 + 1):
                put(im, x, y, WICKER[1] if (x + y) % 3 else WICKER[3])
            put(im, x0, y, WICKER[5])
            put(im, x1, y, WICKER[6])
        rect(im, 10, 8, 21, 8, WICKER[0])
        rect(im, 11, 7, 12, 7, WICKER[5])
        rect(im, 19, 7, 20, 7, WICKER[5])
        rect(im, 14, 5, 17, 5, WICKER[5])                 # knob
        rect(im, 14, 6, 17, 7, WICKER[2])
        rect(im, 14, 6, 16, 6, WICKER[0])
        put(im, 13, 6, WICKER[5])
        put(im, 18, 6, WICKER[6])
        put(im, 13, 7, WICKER[5])
        put(im, 18, 7, WICKER[6])
        rect(im, 6, 12, 25, 12, WICKER[4])
        return im
    # lid leaning against the wall behind
    spans = {1: (11, 20), 2: (9, 22), 3: (8, 23), 4: (7, 24), 5: (7, 24), 6: (7, 24), 7: (7, 24),
             8: (7, 24), 9: (7, 24), 10: (7, 24)}
    for y, (x0, x1) in spans.items():
        for x in range(x0, x1 + 1):
            put(im, x, y, WICKER[4] if (x + y) % 3 else WICKER[5])
        put(im, x0, y, WICKER[6])
        put(im, x1, y, WICKER[6])
    rect(im, 11, 1, 20, 1, WICKER[6])
    put(im, 9, 2, WICKER[6])
    put(im, 10, 2, WICKER[6])
    put(im, 21, 2, WICKER[6])
    put(im, 22, 2, WICKER[6])
    rect(im, 10, 3, 21, 3, WICKER[3])                     # rim of the lid catching light
    hamper_basket(im)
    # heaped linen
    heap = ('.....sWWWs..........',
            '...sWWWWWWWs..sWs...',
            '..WWWWwWWWWWWWWWWs..',
            '.WWWwwWWWWsWWWWwWWs.',
            'sWWWWWWWssWWWWWWWWWs',
            'WWwWWWWWWWWWWwwWWWWs')
    stamp(im, 6, 8, heap, {'W': LINEN[0], 'w': LINEN[1], 's': LINEN[2]})
    rect(im, 6, 13, 9, 13, WICKER[0])
    rect(im, 22, 13, 25, 13, WICKER[0])
    # a blue garment over the rim
    cloth = ('.BBBBB.',
             'BbBBBBd',
             'BbBBBBd',
             'BbBBBBd',
             'BbBBBdd',
             '.BbBBd.',
             '.BbBdd.',
             '..Bdd..')
    stamp(im, 13, 11, cloth, {'B': BLUE[1], 'b': BLUE[0], 'd': BLUE[2]})
    return im


# ------------------------------------------------------------------ dumbwaiter

def rope_run(im, x, y0, y1, dim=False):
    for y in range(y0, y1 + 1):
        tone = ROPE[(y % 2) + (1 if dim else 0)]
        put(im, x, y, tone)


# While the rope runs its strands move a pixel a frame, so it repeats after this many.
ROPE_STEPS = 4
# How far the car has gone behind the window in each frame of leaving, in rows, and how much of its lamp is left.
CAR_LEAVES = ((0, 1.0), (1, 0.8), (1, 0.6), (2, 0.45), (2, 0.25), (3, 0.0))
PANE = ((12, 13), (17, 15))                    # the window's glass, corner to corner
NIGHT = (10, 8, 8)


def car_behind_glass(im, rows, lamp):
    """The car seen in the window, moved down by rows (up when below 0), as bright as its lamp still shines in."""
    look = [[WOOD[3]] + [WOOD[1]] * 4 + [WOOD[3]],
            [BRASS[0]] * 2 + [(255, 250, 200)] * 2 + [BRASS[0]] * 2,
            [WOOD[3]] + [WOOD[0]] * 4 + [WOOD[3]]]
    (x0, y0), (x1, y1) = PANE
    for y in range(y0, y1 + 1):
        row = y - y0 - rows
        if not 0 <= row < 3:
            continue
        for x in range(x0, x1 + 1):
            tone = look[row][x - x0]
            put(im, x, y, tuple(round(n + (t - n) * lamp) for t, n in zip(tone, NIGHT)))


def rope_runs(im, x, y0, y1, step):
    """A rope with strands long enough to see which way it runs."""
    for y in range(y0, y1 + 1):
        put(im, x, y, ROPE[0 if (y - step) % ROPE_STEPS < 2 else 1])


def dumbwaiter(mode, rope=0, down=True, gone=None, toggle=None):
    """mode: 'here' (closed, car behind the door), 'open' or 'away'.

    While the rope runs: rope is its step, down whether the strand in the channel runs down,
    gone the car's place behind the glass as (rows, lamp), and toggle where the handle is.
    """
    im = new()
    c = CABINET
    rect(im, 7, 5, 25, 23, c[7])
    rect(im, 8, 5, 24, 23, c[3])
    rect(im, 8, 5, 8, 23, c[1])
    rect(im, 24, 5, 24, 23, c[5])
    # cornice
    rect(im, 6, 1, 26, 4, c[7])
    rect(im, 7, 2, 25, 2, c[0])
    rect(im, 7, 3, 25, 3, c[2])
    # head with the pulley wheel
    rect(im, 12, 5, 20, 8, c[8])
    rect(im, 15, 5, 17, 5, IRON[0])
    rect(im, 14, 6, 18, 7, IRON[2])
    rect(im, 14, 6, 17, 6, IRON[1])
    rect(im, 15, 8, 17, 8, IRON[5])
    put(im, 16, 6, IRON[7])
    put(im, 16, 7, IRON[6])
    put(im, 13, 7, ROPE[1])                    # rope falling off both sides of the wheel
    put(im, 13, 8, ROPE[0])
    put(im, 19, 7, ROPE[1])
    put(im, 19, 8, ROPE[0])
    rect(im, 8, 9, 24, 9, c[5])
    # haul rope in its channel
    rect(im, 22, 10, 23, 22, c[8])
    put(im, 21, 10, c[5])
    if toggle is None:
        rope_run(im, 22, 10, 22)
        toggle = 11 if mode == 'away' else 19
    else:
        rope_runs(im, 22, 10, 22, rope if down else -rope)
    rect(im, 21, toggle, 23, toggle + 1, WOOD[0])
    rect(im, 21, toggle + 1, 23, toggle + 1, WOOD[3])
    rect(im, 21, toggle + 2, 23, toggle + 2, c[8])
    # sill
    rect(im, 6, 24, 26, 25, c[7])
    rect(im, 7, 24, 25, 24, c[1])

    if mode == 'open':
        rect(im, 9, 10, 20, 23, c[7])
        rect(im, 10, 11, 19, 22, DARK)
        rope_run(im, 14, 11, 11)
        rope_run(im, 15, 11, 11)
        # the car: a light plank box with one shelf
        rect(im, 10, 12, 19, 22, WOOD[6])
        rect(im, 10, 12, 19, 12, WOOD[2])
        rect(im, 10, 13, 10, 22, WOOD[3])
        rect(im, 19, 13, 19, 22, WOOD[5])
        rect(im, 11, 13, 18, 20, WOOD[7])
        rect(im, 11, 13, 18, 13, WOOD[8])
        rect(im, 11, 16, 18, 16, WOOD[1])       # shelf
        rect(im, 11, 17, 18, 17, WOOD[8])
        rect(im, 11, 21, 18, 21, WOOD[0])       # car floor
        rect(im, 10, 22, 19, 22, WOOD[4])
        for y in (14, 15, 18, 19, 20):
            put(im, 14, y, WOOD[6])             # back boards
        # door leaf swung out to the left
        rect(im, 1, 9, 6, 24, c[7])
        rect(im, 2, 10, 5, 23, c[4])
        rect(im, 2, 10, 2, 23, c[2])
        rect(im, 3, 12, 4, 16, c[6])            # the window seen from behind
        rect(im, 3, 19, 4, 21, c[5])
        put(im, 6, 12, IRON[2])                 # hinges
        put(im, 6, 21, IRON[2])
        return im

    # closed door
    rect(im, 9, 10, 20, 23, c[7])
    rect(im, 10, 11, 19, 22, c[2])
    rect(im, 10, 11, 19, 11, c[0])
    rect(im, 10, 12, 10, 22, c[1])
    rect(im, 19, 12, 19, 22, c[4])
    rect(im, 10, 22, 19, 22, c[4])
    box(im, 11, 12, 18, 16, c[6])               # window
    if mode == 'here':
        rect(im, 12, 13, 17, 13, WOOD[1])
        rect(im, 12, 14, 17, 14, BRASS[0])      # lamp-lit car
        rect(im, 12, 15, 17, 15, WOOD[0])
        put(im, 12, 13, WOOD[3])
        put(im, 17, 13, WOOD[3])
        put(im, 12, 15, WOOD[3])
        put(im, 17, 15, WOOD[3])
        rect(im, 14, 14, 15, 14, (255, 250, 200))
    else:
        rect(im, 12, 13, 17, 15, NIGHT)
        rope_run(im, 14, 13, 15, dim=True)
        rope_run(im, 16, 13, 15, dim=True)
        if gone:
            car_behind_glass(im, *gone)
    box(im, 11, 18, 18, 21, c[5])               # lower panel
    rect(im, 12, 19, 17, 20, c[3])
    rect(im, 12, 19, 17, 19, c[1])
    put(im, 18, 17, BRASS[0])                   # knob
    put(im, 19, 17, BRASS[1])
    put(im, 9, 12, IRON[2])
    put(im, 9, 21, IRON[2])
    return im


def dumbwaiter_leaves(up):
    """The car goes off, up or down, and its light with it. The handle goes the way of the rope."""
    frames = []
    for i, (rows, lamp) in enumerate(CAR_LEAVES):
        handle = 19 - round((i + 1) * 8 / len(CAR_LEAVES))
        frames.append(dumbwaiter('away', i, up, (-rows if up else rows, lamp), handle))
    return frames


def dumbwaiter_comes(up):
    """The car arrives going up or down."""
    frames = []
    for i, (rows, lamp) in enumerate(reversed(CAR_LEAVES)):
        handle = 11 + round(i * 8 / len(CAR_LEAVES))
        frames.append(dumbwaiter('away', i, up, (rows if up else -rows, lamp), handle))
    return frames


def dumbwaiter_rope(up):
    """The rope runs while the car is between two storeys."""
    return [dumbwaiter('away', i, up, None, 11) for i in range(ROPE_STEPS)]


def dumbwaiter_car():
    """The car itself between two storeys, from the front: the tilted view makes a box of it (free_view/hauling.dm)."""
    im = new()
    rect(im, 10, 20, 21, 31, WOOD[6])
    rect(im, 10, 20, 21, 20, WOOD[1])
    rect(im, 10, 21, 10, 31, WOOD[2])
    rect(im, 21, 21, 21, 31, WOOD[5])
    rect(im, 11, 21, 20, 29, WOOD[7])
    rect(im, 11, 21, 20, 21, WOOD[8])
    rect(im, 11, 25, 20, 25, WOOD[1])           # shelf
    rect(im, 11, 26, 20, 26, WOOD[8])
    rect(im, 11, 30, 20, 30, WOOD[0])           # its floor
    rect(im, 10, 31, 21, 31, WOOD[4])
    for y in (22, 23, 24, 27, 28, 29):
        put(im, 13, y, WOOD[6])                 # back boards
        put(im, 18, y, WOOD[6])
    return im


def dumbwaiter_line(step):
    """The ropes of a shaft from one storey to the next: the one the car hangs on, and the one that is hauled."""
    im = new()
    for x, way in ((13, -1), (18, 1)):
        for y in range(SIZE):
            put(im, x, y, ROPE[0 if (y - way * step) % ROPE_STEPS < 2 else 1])
    return im


# ----------------------------------------------------------------------- sheet

ONCE = 1                                        # how often a state is played; 0 goes on


def all_states():
    """Every state as (name, its picture) or (name, its frames, deciseconds for each, how often it is played)."""
    return [
        ('trash_chute', hatch(WOOD, 'wood')),
        ('trash_chute_iron', hatch(IRON, 'iron')),
        ('laundry_chute', hatch(WOOD, 'laundry')),
        ('chute_bin', chute_bin(WOOD, False)),
        ('chute_bin_open', chute_bin(WOOD, True)),
        ('chute_bin_iron', chute_bin(IRON, False)),
        ('chute_bin_iron_open', chute_bin(IRON, True)),
        ('laundry_hamper', laundry_hamper(False)),
        ('laundry_hamper_open', laundry_hamper(True)),
        ('dumbwaiter', dumbwaiter('here')),
        ('dumbwaiter_open', dumbwaiter('open')),
        ('dumbwaiter_away', dumbwaiter('away')),
        ('dumbwaiter_leaves_up', dumbwaiter_leaves(True), 1, ONCE),
        ('dumbwaiter_leaves_down', dumbwaiter_leaves(False), 1, ONCE),
        ('dumbwaiter_comes_up', dumbwaiter_comes(True), 1, ONCE),
        ('dumbwaiter_comes_down', dumbwaiter_comes(False), 1, ONCE),
        ('dumbwaiter_rope_up', dumbwaiter_rope(True), 1, 0),
        ('dumbwaiter_rope_down', dumbwaiter_rope(False), 1, 0),
        ('dumbwaiter_car', dumbwaiter_car()),
        ('dumbwaiter_line', dumbwaiter_line(0)),
        ('dumbwaiter_line_up', [dumbwaiter_line(i) for i in range(ROPE_STEPS)], 1, 0),
        ('dumbwaiter_line_down', [dumbwaiter_line(-i) for i in range(ROPE_STEPS)], 1, 0),
    ]


WALL_MOUNTED = ('trash_chute', 'trash_chute_iron', 'laundry_chute',
                'dumbwaiter', 'dumbwaiter_open', 'dumbwaiter_away',
                'dumbwaiter_leaves_up', 'dumbwaiter_leaves_down',
                'dumbwaiter_comes_up', 'dumbwaiter_comes_down',
                'dumbwaiter_rope_up', 'dumbwaiter_rope_down')


def frames_of(state):
    return state[1] if isinstance(state[1], list) else [state[1]]


def build(states):
    cells = [im for state in states for im in frames_of(state)]
    rows = (len(cells) + COLS - 1) // COLS
    sheet = Image.new('RGBA', (COLS * SIZE, rows * SIZE))
    for i, im in enumerate(cells):
        sheet.paste(im, ((i % COLS) * SIZE, (i // COLS) * SIZE))
    text = '# BEGIN DMI\nversion = 4.0\n\twidth = %d\n\theight = %d\n' % (SIZE, SIZE)
    for state in states:
        frames = frames_of(state)
        text += 'state = "%s"\n\tdirs = 1\n\tframes = %d\n' % (state[0], len(frames))
        if len(frames) > 1:
            text += '\tdelay = %s\n' % ','.join([str(state[2])] * len(frames))
            if state[3]:
                text += '\tloop = %d\n' % state[3]
    text += '# END DMI\n'
    return sheet, text


def write_dmi(path, sheet, text):
    meta = PngImagePlugin.PngInfo()
    meta.add_text('Description', text, zip=True)
    sheet.save(path, format='PNG', pnginfo=meta, optimize=True)


def same(path, sheet, text):
    path = Path(path)
    if not path.exists():
        return False
    old = Image.open(path)
    return old.info.get('Description') == text and old.convert('RGBA').tobytes() == sheet.tobytes()


def check_drawing(states):
    problems = []
    seen = {}
    cells = []
    for state in states:
        frames = frames_of(state)
        cells += [(state[0] if len(frames) == 1 else '%s frame %d' % (state[0], i + 1), im) for i, im in enumerate(frames)]
    moving = {name for name, im in cells if ' frame ' in name}
    for name, im in cells:
        kind = name.split(' ')[0]
        alpha = im.getchannel('A')
        if set(alpha.tobytes()) - {0, 255}:
            problems.append('%s: has half transparent pixels' % name)
        bbox = alpha.getbbox()
        if not bbox:
            problems.append('%s: is empty' % name)
            continue
        if kind in WALL_MOUNTED and bbox[3] > 26:
            problems.append('%s: wall fitting reaches row %d' % (name, bbox[3] - 1))
        if kind not in WALL_MOUNTED and bbox[3] < 28:
            problems.append('%s: does not stand on the floor' % name)
        raw = im.tobytes()
        if raw in seen and name not in moving:  # a rope repeats itself
            problems.append('%s: identical to %s' % (name, seen[raw]))
        seen[raw] = name
    by_name = dict(cells)
    here, away = by_name['dumbwaiter'], by_name['dumbwaiter_away']
    differing = sum(1 for a, b in zip(here.getdata(), away.getdata()) if a != b)
    if differing < 20:
        problems.append('dumbwaiter_away differs from dumbwaiter by only %d pixels' % differing)
    return problems


def backdrop(name):
    """A plaster wall over a plank floor for wall fittings, planks for the rest."""
    tile = Image.new('RGBA', (SIZE, SIZE), (150, 112, 74, 255))
    px = tile.load()
    for y in range(SIZE):
        for x in range(SIZE):
            if name in WALL_MOUNTED and y < 25:
                px[x, y] = (204, 194, 172, 255) if (x * 7 + y * 13) % 11 else (194, 184, 162, 255)
            elif name in WALL_MOUNTED and y == 25:
                px[x, y] = (120, 104, 84, 255)
            elif x % 8 == 0:
                px[x, y] = (124, 90, 58, 255)
    return tile


def preview(path, states):
    """Every frame at 4x with its state's name, then rows at 2x and at 1x on the same backdrops."""
    states = [(state[0], im) for state in states for im in frames_of(state)]
    path = Path(path)
    path.parent.mkdir(parents=True, exist_ok=True)
    per_row, big, label = 6, 4, 14
    cell = SIZE * big + 8
    rows = (len(states) + per_row - 1) // per_row
    width = per_row * cell + 8
    top = rows * (cell + label) + 8
    strips = []  # (scale, frames in a row, top)
    for scale in (2, 1):
        fit = (width - 8) // (SIZE * scale + 2)
        strips.append((scale, fit, top))
        top += (len(states) + fit - 1) // fit * (SIZE * scale + 2) + 8
    sheet = Image.new('RGB', (width, top), (40, 40, 44))
    draw = ImageDraw.Draw(sheet)
    for i, (name, im) in enumerate(states):
        tile = backdrop(name)
        tile.alpha_composite(im)
        tile = tile.convert('RGB')
        x, y = 8 + (i % per_row) * cell, 8 + (i // per_row) * (cell + label)
        sheet.paste(tile.resize((SIZE * big, SIZE * big), Image.NEAREST), (x, y))
        draw.text((x, y + SIZE * big + 1), name, fill=(230, 230, 230))
        for scale, fit, strip_top in strips:
            size = SIZE * scale
            sheet.paste(tile.resize((size, size), Image.NEAREST), (8 + i % fit * (size + 2), strip_top + i // fit * (size + 2)))
    sheet.save(path)


def main(argv):
    states = all_states()
    problems = check_drawing(states)
    sheet, text = build(states)
    if '--check' in argv:
        if not same(SHEET, sheet, text):
            problems.append('%s does not match this script' % SHEET.relative_to(ROOT))
        for line in problems:
            print('FAIL', line)
        print('storey chutes: %d states, %d problems' % (len(states), len(problems)))
        return 1 if problems else 0
    for line in problems:
        print('FAIL', line)
    if problems:
        return 1
    write_dmi(SHEET, sheet, text)
    print('wrote %s (%d states)' % (SHEET.relative_to(ROOT), len(states)))
    if '--preview' in argv:
        out = argv[argv.index('--preview') + 1]
        preview(out, states)
        print('wrote %s' % out)
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
