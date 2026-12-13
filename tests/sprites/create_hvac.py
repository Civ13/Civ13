#!/usr/bin/env python3
"""Hand-placed 32px air ducts, vents and air units, icons/obj/hvac.dmi.

Nineteen 32x32 states. Ducts lie flat at floor level and are drawn straight
from above; the machines and loose pieces are in the usual 3/4 view.

  duct_center          (1 dir)  the hub of a narrow galvanised duct: a short
                       square collar in the middle of the tile. Reads as a
                       capped stub alone and as a joint once arms are added.
  duct_arm             (4 dirs, S N E W)  only the run from the hub to that
                       tile edge, ten pixels wide with a cross seam every four
                       pixels. Arms of neighbouring tiles meet at the edge.
  duct_wall            (1 dir)  the hub where the duct passes through a wall:
                       a flanged square plate with four bolts and a dark mouth.
  duct_riser           (1 dir, overlay)  a round elbow collar on the hub that
                       turns straight up, showing its dark opening.
  crawlway_center      (1 dir)  the hub of the person-sized box duct: a wide
                       riveted square with a darker cross-broken top panel.
  crawlway_arm         (4 dirs, S N E W)  the short run from that hub to the
                       tile edge, twenty-two pixels wide, riveted rims.
  crawlway_wall        (1 dir)  the wide bolted wall plate with a dark mouth.
  crawlway_riser       (1 dir, overlay)  a square shaft opening seen from
                       above with three ladder rungs going down into the dark.
  vent_fastened        (1 dir)  a dark iron grille plate with horizontal slats
                       and four bright screw heads.
  vent                 (1 dir)  the same plate with the screws out (empty
                       holes), sitting slightly askew with one corner lifted.
  vent_air             (1 dir, 4 frames, delay 3, overlay)  faint pale wisps
                       of air rising off the slats; mostly transparent.
  furnace              (1 dir)  a sheet-metal jacket around a squat cast-iron
                       firebox with a small fire door and ash slot, and a boxy
                       warm-air plenum on top. Cold.
  furnace_on           (1 dir, 4 frames, delay 2)  fire flickering through the
                       door's draught slots and the ash slot, and a faint heat
                       shimmer over the plenum.
  air_handler          (1 dir)  a 1950s sage-green painted cabinet with a
                       round fan grille, louvres, a cream mode dial and a lamp.
  air_handler_on       (1 dir, 4 frames, delay 2)  the fan blades turning
                       behind the grille and the lamp lit.
  duct_item            (1 dir)  a short diagonal length of narrow duct with
                       flanged ends.
  duct_riser_item      (1 dir)  a narrow gored duct elbow with flanged ends.
  crawlway_item        (1 dir)  a short wide box duct section, open end on.
  crawlway_riser_item  (1 dir)  a wide square shaft section seen from above
                       with rungs inside.

Every pixel is placed by this script from the fixed palettes below (Pillow
only); no external or generated artwork. The galvanised sheet is sampled from
mine_safety.dmi's mine_fan, the iron from closet.dmi's iron_wall and
crate.dmi's largebin, and the cream trim from postwar_home.dmi's
air_conditioner, so the pieces sit beside the existing furniture. Each piece
is outlined in the darkest tone of its own material and lit from the upper
left. Nothing is random, so a rerun writes the same bytes.

  python3 tests/sprites/create_hvac.py                  write the sheet
  python3 tests/sprites/create_hvac.py --check          verify the committed sheet
  python3 tests/sprites/create_hvac.py --preview <png>  also write a labelled review sheet

Released under Civ13 AGPL-3.0.
"""
import sys
from pathlib import Path
from PIL import Image, ImageDraw, PngImagePlugin

ROOT = Path(__file__).resolve().parents[2]
SHEET = ROOT / 'icons/obj/hvac.dmi'

SIZE = 32
COLS = 8

# ramps run lightest first; the last entries are the outline and the void
GALV = [(196, 202, 208), (176, 182, 188), (154, 160, 168), (132, 138, 146), (112, 117, 125),
        (92, 96, 104), (62, 64, 72), (40, 42, 48), (24, 24, 28)]
IRON = [(140, 140, 140), (125, 125, 125), (108, 108, 108), (98, 98, 98), (90, 90, 90),
        (78, 78, 78), (63, 63, 63), (48, 48, 48), (30, 30, 30)]
SAGE = [(198, 208, 186), (178, 190, 166), (158, 172, 148), (138, 152, 130), (116, 130, 110),
        (94, 106, 90), (70, 82, 68), (48, 58, 50), (30, 36, 32)]
CREAM = [(237, 224, 188), (212, 200, 168), (174, 164, 138), (131, 124, 104), (89, 84, 71)]
BRASS = [(251, 239, 151), (247, 187, 67), (150, 104, 40)]
FIRE = [(255, 236, 150), (255, 186, 70), (250, 132, 34), (214, 84, 22), (150, 50, 18), (86, 34, 18)]
LAMP_OFF = [(120, 44, 36), (72, 28, 24)]
LAMP_ON = [(255, 240, 170), (255, 170, 50), (200, 96, 24)]
SCREW = [(226, 228, 224), (168, 170, 168)]
DARK = (18, 18, 20)
AIR = (232, 240, 246)
HEAT = (255, 236, 210)

DIRS = ('S', 'N', 'E', 'W')          # DMI order for a four-direction state


def new():
    return Image.new('RGBA', (SIZE, SIZE))


def put(im, x, y, c, a=255):
    if 0 <= x < SIZE and 0 <= y < SIZE:
        im.putpixel((x, y), tuple(c) + (a,))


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


def transpose(im):
    """Mirror over the main diagonal: a vertical run becomes a horizontal one
    and light from the left becomes light from above."""
    return im.transpose(Image.TRANSPOSE)


# ------------------------------------------------------------------- ducts
#
# A duct lies flat and is seen from above, so its shading is a plain bevel:
# lit along the left of a north-south run and along the top of an east-west
# run. The narrow duct is columns 11..20, the crawlway columns 5..26.

NARROW = (11, 20, 10, 21)             # duct x0, x1 and hub lo, hi
WIDE = (5, 26, 4, 27)

# across the ten pixel width of a narrow duct, outline to outline
NARROW_BODY = (6, 1, 2, 2, 3, 3, 3, 4, 5, 6)
NARROW_SEAM = (6, 3, 4, 4, 5, 5, 5, 5, 6, 6)
NARROW_BELOW = (6, 0, 1, 2, 2, 3, 3, 4, 5, 6)   # the lit lip under each seam


def narrow_run(im, y0, y1):
    """A north-south length of narrow duct over rows y0..y1."""
    for y in range(y0, y1 + 1):
        tones = NARROW_SEAM if y % 4 == 1 else NARROW_BELOW if y % 4 == 2 else NARROW_BODY
        for i, t in enumerate(tones):
            put(im, 11 + i, y, GALV[t])


# across the twenty-two pixel width of a crawlway: outline, a two pixel lit
# rim, the darker sunken panel, a shaded rim, outline
WIDE_BODY = (6, 1, 2, 5) + (4,) * 14 + (3, 4, 5, 6)


def wide_run(im, y0, y1):
    """A north-south length of crawlway over rows y0..y1."""
    for y in range(y0, y1 + 1):
        for i, t in enumerate(WIDE_BODY):
            put(im, 5 + i, y, GALV[t])
        if y % 4 == 1:                # a rivet on each rim every four pixels
            put(im, 7, y, GALV[0])
            put(im, 24, y, GALV[2])
        if y % 4 == 2:
            put(im, 7, y, GALV[4])
            put(im, 24, y, GALV[6])


def arm(run, lo, hi, d):
    """The run from the hub (lo..hi) to the tile edge on side d."""
    im = new()
    if d in ('S', 'E'):
        run(im, hi + 1, SIZE - 1)
    else:
        run(im, 0, lo - 1)
    return transpose(im) if d in ('E', 'W') else im


def duct_center():
    im = new()
    box(im, 10, 10, 21, 21, GALV[6])
    rect(im, 11, 11, 20, 20, GALV[2])
    rect(im, 11, 11, 20, 11, GALV[0])          # lit top and left of the collar
    rect(im, 11, 12, 11, 20, GALV[1])
    rect(im, 20, 12, 20, 20, GALV[4])
    rect(im, 12, 20, 20, 20, GALV[5])
    box(im, 13, 13, 18, 18, GALV[4])           # the pressed cap panel
    rect(im, 14, 14, 17, 17, GALV[3])
    rect(im, 14, 18, 18, 18, GALV[1])
    rect(im, 18, 14, 18, 17, GALV[1])
    put(im, 13, 13, GALV[5])
    for x, y in ((12, 12), (19, 12), (12, 19), (19, 19)):
        put(im, x, y, GALV[5])                 # four pop rivets
    return im


def duct_wall():
    im = new()
    box(im, 8, 8, 23, 23, GALV[7])
    rect(im, 9, 9, 22, 22, GALV[3])
    rect(im, 9, 9, 22, 9, GALV[1])
    rect(im, 9, 10, 9, 22, GALV[2])
    rect(im, 22, 10, 22, 22, GALV[5])
    rect(im, 10, 22, 22, 22, GALV[5])
    for x, y in ((10, 10), (20, 10), (10, 20), (20, 20)):      # bolts
        put(im, x, y, GALV[0])
        put(im, x + 1, y, GALV[2])
        put(im, x, y + 1, GALV[2])
        put(im, x + 1, y + 1, GALV[6])
    box(im, 12, 12, 19, 19, GALV[6])           # the mouth
    rect(im, 13, 13, 18, 18, GALV[8])
    rect(im, 13, 13, 18, 13, GALV[7])          # the inside of the top lip
    rect(im, 13, 14, 13, 18, GALV[7])
    rect(im, 12, 20, 19, 20, GALV[2])          # light caught under the collar
    rect(im, 20, 12, 20, 19, GALV[2])
    return im


RISER = ('...oooooo...',
         '..oaaaaaao..',
         '.oabbccccbo.',
         'oabkkkkkkcdo',
         'oabkKKKKKkdo',
         'oackKKKKKkdo',
         'oackKKKKKkeo',
         'oackKKKKKkeo',
         'oackKKKKKkeo',
         'oadkkkkkkdeo',
         '.oddddddeeo.',
         '..oeeeeeeo..',
         '...oooooo...')


def duct_riser():
    im = new()
    stamp(im, 10, 9, RISER, {'o': GALV[6], 'a': GALV[0], 'b': GALV[1], 'c': GALV[2], 'd': GALV[4],
                             'e': GALV[5], 'k': GALV[7], 'K': GALV[8]})
    return im


def crawlway_center():
    im = new()
    box(im, 4, 4, 27, 27, GALV[6])
    rect(im, 5, 5, 26, 26, GALV[2])
    rect(im, 5, 5, 26, 5, GALV[0])
    rect(im, 5, 6, 5, 26, GALV[1])
    rect(im, 26, 6, 26, 26, GALV[4])
    rect(im, 6, 26, 26, 26, GALV[5])
    box(im, 8, 8, 23, 23, GALV[5])             # the sunken top panel
    rect(im, 9, 9, 22, 22, GALV[4])
    rect(im, 9, 23, 23, 23, GALV[2])
    rect(im, 23, 9, 23, 22, GALV[2])
    for i in range(14):                        # cross-break creases
        put(im, 9 + i, 9 + i, GALV[3])
        put(im, 22 - i, 9 + i, GALV[5])
    rect(im, 15, 15, 16, 16, GALV[3])
    for k in (9, 13, 17, 21):                  # rivets round the rim
        for x, y in ((k, 6), (k + 1, 25), (6, k), (25, k + 1)):
            put(im, x, y, GALV[0] if (y == 6 or x == 6) else GALV[1])
            put(im, x + 1, y + 1, GALV[5])
    return im


def crawlway_wall():
    im = new()
    box(im, 2, 2, 29, 29, GALV[7])
    rect(im, 3, 3, 28, 28, GALV[3])
    rect(im, 3, 3, 28, 3, GALV[1])
    rect(im, 3, 4, 3, 28, GALV[2])
    rect(im, 28, 4, 28, 28, GALV[5])
    rect(im, 4, 28, 28, 28, GALV[5])
    for x, y in ((4, 4), (15, 4), (26, 4), (4, 15), (26, 15), (4, 26), (15, 26), (26, 26)):
        put(im, x, y, GALV[0])                 # bolts
        put(im, x + 1, y, GALV[2])
        put(im, x, y + 1, GALV[2])
        put(im, x + 1, y + 1, GALV[6])
    box(im, 7, 7, 24, 24, GALV[6])             # the mouth
    rect(im, 8, 8, 23, 23, GALV[8])
    rect(im, 8, 8, 23, 9, GALV[6])             # the roof and near wall inside
    rect(im, 8, 10, 23, 10, GALV[7])
    rect(im, 8, 10, 9, 23, GALV[7])
    rect(im, 22, 11, 23, 23, DARK)
    rect(im, 7, 25, 24, 25, GALV[2])
    rect(im, 25, 7, 25, 24, GALV[2])
    return im


def shaft_mouth(im, x0, y0, x1, y1):
    """A square shaft opening seen from above, rungs on the far wall."""
    box(im, x0, y0, x1, y1, GALV[6])
    box(im, x0 + 1, y0 + 1, x1 - 1, y1 - 1, GALV[2])
    rect(im, x0 + 1, y0 + 1, x1 - 1, y0 + 1, GALV[0])
    rect(im, x0 + 1, y0 + 2, x0 + 1, y1 - 1, GALV[1])
    rect(im, x1 - 1, y0 + 2, x1 - 1, y1 - 1, GALV[4])
    rect(im, x0 + 2, y1 - 1, x1 - 1, y1 - 1, GALV[4])
    box(im, x0 + 2, y0 + 2, x1 - 2, y1 - 2, GALV[7])
    rect(im, x0 + 3, y0 + 3, x1 - 3, y1 - 3, DARK)
    rect(im, x0 + 3, y0 + 3, x1 - 3, y0 + 4, GALV[6])      # far wall catching light
    rect(im, x0 + 3, y0 + 5, x1 - 3, y0 + 5, GALV[7])
    rect(im, x0 + 3, y0 + 5, x0 + 3, y1 - 3, GALV[7])
    return im


def crawlway_riser():
    im = shaft_mouth(new(), 7, 7, 24, 24)
    rect(im, 12, 11, 19, 11, GALV[1])          # three rungs, dimmer with depth
    put(im, 11, 11, GALV[3])
    put(im, 20, 11, GALV[3])
    rect(im, 12, 12, 19, 12, GALV[7])
    rect(im, 12, 15, 19, 15, GALV[3])
    put(im, 11, 15, GALV[5])
    put(im, 20, 15, GALV[5])
    rect(im, 13, 19, 18, 19, GALV[5])
    put(im, 12, 19, GALV[6])
    put(im, 19, 19, GALV[6])
    return im


# ------------------------------------------------------------------- vents

def vent_plate(fastened):
    """A 20x20 iron grille at (6,6): frame, thirteen rows of slats and gaps."""
    im = new()
    box(im, 6, 6, 25, 25, IRON[8])
    rect(im, 7, 7, 24, 23, IRON[4])
    rect(im, 7, 7, 24, 7, IRON[1])
    rect(im, 7, 8, 7, 23, IRON[2])
    rect(im, 24, 8, 24, 23, IRON[6])
    rect(im, 8, 23, 24, 23, IRON[6])
    rect(im, 7, 24, 24, 24, IRON[7])           # the thickness of the plate
    box(im, 8, 8, 23, 22, IRON[5])
    for y in range(9, 22):
        k = (y - 9) % 3
        rect(im, 9, y, 22, y, (DARK, IRON[1], IRON[4])[k])
        if k:
            put(im, 9, y, IRON[0] if k == 1 else IRON[3])
            put(im, 22, y, IRON[5])
    for x, y in ((7, 7), (23, 7), (7, 22), (23, 22)):
        if fastened:
            put(im, x, y, SCREW[0])
            put(im, x + 1, y, SCREW[1])
            put(im, x, y + 1, SCREW[1])
            put(im, x + 1, y + 1, IRON[7])
        else:
            put(im, x, y, IRON[7])
            put(im, x + 1, y, IRON[8])
            put(im, x, y + 1, IRON[8])
            put(im, x + 1, y + 1, DARK)
    return im


def vent_loose():
    """The unscrewed plate: turned a little, its lower right corner lifted."""
    flat = vent_plate(False)
    im = new()
    for y in range(6, 26):
        for x in range(6, 26):
            dx = 1 if y < 16 else 0
            dy = 0 if x < 16 else -1
            p = flat.getpixel((x, y))
            if p[3]:
                put(im, x + dx, y + dy, p[:3])
    for x in range(16, 27):                    # the shadow the raised edge throws
        put(im, x, 25, DARK)
    for y in range(15, 25):
        put(im, 26, y, DARK)
    return im


WISP_ALPHA = (56, 104, 120, 88, 48)
WISP_SWAY = (0, 0, 1, 1, 0)


def vent_air(frame):
    """Three thin wisps climbing two pixels a frame; the pattern repeats every eight."""
    im = new()
    for base, phase in ((11, 0), (16, 5), (21, 2)):
        for y in range(4, 22):
            k = (y + 2 * frame + phase) % 8
            if k < len(WISP_ALPHA):
                fade = min(1.0, (y - 3) / 5.0)
                put(im, base + WISP_SWAY[k], y, AIR, int(WISP_ALPHA[k] * fade))
    return im


# ---------------------------------------------------------------- air units

def furnace(frame=None):
    """frame None is cold; 0..3 are the lit flicker."""
    im = new()
    # the warm-air plenum: a galvanised box on top, its duct collar on the lid
    box(im, 8, 1, 23, 10, GALV[7])
    rect(im, 9, 2, 22, 5, GALV[1])
    rect(im, 9, 2, 22, 2, GALV[0])
    rect(im, 9, 6, 22, 9, GALV[3])
    rect(im, 9, 6, 22, 6, GALV[5])
    rect(im, 22, 7, 22, 9, GALV[5])
    rect(im, 9, 7, 9, 9, GALV[2])
    rect(im, 15, 7, 15, 9, GALV[5])            # the standing seam
    rect(im, 16, 7, 16, 9, GALV[1])
    box(im, 12, 3, 19, 4, GALV[5])             # the collar where the duct leaves
    rect(im, 13, 3, 18, 4, GALV[7])
    rect(im, 13, 3, 18, 3, GALV[8])
    # the sheet-metal jacket
    box(im, 3, 9, 28, 30, GALV[7])
    rect(im, 4, 10, 27, 12, GALV[2])           # top of the jacket
    rect(im, 4, 10, 27, 10, GALV[1])
    rect(im, 9, 10, 22, 10, GALV[7])           # the plenum stands on it
    rect(im, 9, 11, 23, 11, GALV[4])
    rect(im, 4, 13, 27, 29, GALV[3])
    rect(im, 4, 13, 27, 13, GALV[5])           # the folded top edge
    rect(im, 4, 14, 4, 29, GALV[1])
    rect(im, 5, 14, 5, 29, GALV[2])
    rect(im, 26, 14, 26, 29, GALV[4])
    rect(im, 27, 14, 27, 29, GALV[5])
    rect(im, 4, 29, 27, 29, GALV[5])
    for y in (15, 19, 23, 27):                 # rivets down both jacket seams
        put(im, 6, y, GALV[0])
        put(im, 6, y + 1, GALV[5])
        put(im, 25, y, GALV[1])
        put(im, 25, y + 1, GALV[6])
    # the cast-iron firebox front
    box(im, 8, 14, 23, 29, IRON[8])
    rect(im, 9, 15, 22, 28, IRON[4])
    rect(im, 9, 15, 22, 15, IRON[1])
    rect(im, 9, 16, 9, 28, IRON[2])
    rect(im, 22, 16, 22, 28, IRON[6])
    rect(im, 10, 28, 22, 28, IRON[6])
    # the fire door
    box(im, 11, 16, 20, 23, IRON[8])
    rect(im, 12, 17, 19, 22, IRON[3])
    rect(im, 12, 17, 19, 17, IRON[0])
    rect(im, 12, 18, 12, 22, IRON[1])
    rect(im, 19, 18, 19, 22, IRON[5])
    rect(im, 13, 22, 19, 22, IRON[5])
    put(im, 10, 17, IRON[1])                   # hinges on the left
    put(im, 10, 21, IRON[1])
    put(im, 21, 19, IRON[0])                   # the latch on the right
    put(im, 21, 20, IRON[7])
    for y in (19, 21):                         # draught slots
        rect(im, 14, y, 17, y, DARK)
    # the ash door: a low slot with a pull
    box(im, 12, 25, 19, 27, IRON[8])
    rect(im, 13, 26, 18, 26, IRON[6])
    put(im, 15, 26, IRON[1])
    put(im, 16, 26, IRON[1])
    # feet
    rect(im, 4, 31, 7, 31, IRON[8])
    rect(im, 24, 31, 27, 31, IRON[8])
    rect(im, 5, 30, 6, 30, IRON[6])
    rect(im, 25, 30, 26, 30, IRON[6])
    if frame is None:
        return im
    # fire behind the slots: each frame a different lick of flame
    upper = ((1, 0, 1, 2), (0, 1, 2, 1), (2, 1, 0, 1), (1, 2, 1, 0))[frame]
    lower = ((0, 1, 1, 0), (1, 0, 0, 1), (1, 1, 0, 2), (0, 0, 1, 1))[frame]
    for i in range(4):
        put(im, 14 + i, 19, FIRE[1 + upper[i]])
        put(im, 14 + i, 21, FIRE[lower[i]])
    glow = (4, 3, 4, 3)[frame]                 # the door iron warmed round them
    for x in range(14, 18):
        put(im, x, 20, FIRE[glow + 1])
        put(im, x, 18, FIRE[5])
    put(im, 13, 19, FIRE[5])
    put(im, 18, 19, FIRE[5])
    put(im, 13, 21, FIRE[4])
    put(im, 18, 21, FIRE[4])
    rect(im, 13, 26, 18, 26, FIRE[(4, 3, 3, 4)[frame]])       # embers in the ash pit
    put(im, (14, 16, 17, 15)[frame], 26, FIRE[2])
    rect(im, 13, 24, 18, 24, (IRON[5], IRON[4], IRON[5], IRON[4])[frame])
    # heat shimmer rising off the plenum
    for x, y, a in (((10, 0, 70), (14, 0, 96), (19, 0, 70), (22, 1, 60)),
                    ((11, 0, 96), (15, 0, 70), (18, 0, 96), (23, 0, 60)),
                    ((9, 0, 60), (12, 0, 70), (16, 0, 96), (20, 0, 70)),
                    ((8, 1, 60), (13, 0, 96), (17, 0, 70), (21, 0, 96)))[frame]:
        put(im, x, y, HEAT, a)
    return im


FAN_RING = ('....oooooo....',
            '..oorrrrrroo..',
            '.orr......rro.',
            '.or........ro.',
            'or..........ro',
            'or..........ro',
            'or..........ro',
            'or..........ro',
            'or..........ro',
            'or..........ro',
            '.or........ro.',
            '.orr......rro.',
            '..oorrrrrroo..',
            '....oooooo....')

# four fan positions an eighth of a quarter turn apart; B is a blade, b its
# shaded trailing edge. The fan has four blades, so four frames close the loop.
FAN_BLADES = (
    ('....BB....',
     '....BBb...',
     '....BBb...',
     'bb..BB....',
     'BBBBhhBBBB',
     'BBBBhhBBBB',
     '....BB..bb',
     '...bBB....',
     '...bBB....',
     '....BB....'),
    ('......BB..',
     '.b....BBb.',
     'BBb..BBb..',
     '.BBB.BB...',
     '..BBhhB...',
     '...BhhBB..',
     '...BB.BBB.',
     '..bBB..bBB',
     '.bBB....b.',
     '..BB......'),
    ('BB......bB',
     'BBB....BBB',
     '.bBB..BBb.',
     '..bBBBB...',
     '...BhhB...',
     '...BhhB...',
     '...BBBBb..',
     '.bBB..BBb.',
     'BBB....BBB',
     'Bb......BB'),
    ('..BB......',
     '.bBB....b.',
     '..bBB..bBB',
     '...BB.BBB.',
     '...BhhBB..',
     '..BBhhB...',
     '.BBB.BB...',
     'BBb..BBb..',
     '.b....BBb.',
     '......BB..'))


def air_handler(frame=None):
    """frame None is switched off; 0..3 turn the fan with the lamp lit."""
    im = new()
    box(im, 3, 2, 28, 30, SAGE[7])
    rect(im, 4, 3, 27, 7, SAGE[1])             # the cabinet top
    rect(im, 4, 3, 27, 3, SAGE[0])
    rect(im, 4, 7, 27, 7, SAGE[2])
    rect(im, 4, 8, 27, 8, SAGE[6])             # the lip of the lid
    rect(im, 4, 9, 27, 29, SAGE[3])
    rect(im, 4, 9, 4, 29, SAGE[1])
    rect(im, 5, 9, 5, 29, SAGE[2])
    rect(im, 27, 9, 27, 29, SAGE[5])
    rect(im, 26, 9, 26, 29, SAGE[4])
    rect(im, 4, 29, 27, 29, SAGE[5])
    rect(im, 7, 4, 24, 5, SAGE[2])             # a pressed panel in the lid
    rect(im, 7, 6, 24, 6, SAGE[0])
    rect(im, 7, 4, 24, 4, SAGE[4])
    # the round fan grille
    stamp(im, 5, 10, FAN_RING, {'o': SAGE[7], 'r': SAGE[0]})
    for y in range(12, 22):
        for x in range(7, 17):
            if FAN_RING[y - 10][x - 5] == '.':
                put(im, x, y, DARK)
    for row in (11, 22):
        for x in range(5, 19):
            if FAN_RING[row - 10][x - 5] == '.':
                put(im, x, row, DARK)
    blades = FAN_BLADES[frame or 0]
    tone = {'B': IRON[2], 'b': IRON[5], 'h': IRON[0]} if frame is not None else \
        {'B': IRON[4], 'b': IRON[6], 'h': IRON[1]}
    stamp(im, 7, 12, blades, tone)
    for i in range(12):                        # the wire guard over the fan
        if i % 2 == 0:
            put(im, 6 + i, 16, SAGE[1])
            put(im, 12, 11 + i, SAGE[1])
    rect(im, 11, 16, 12, 17, SAGE[0])
    put(im, 12, 17, SAGE[4])
    # louvres on the right
    box(im, 20, 10, 25, 22, SAGE[6])
    for y in range(11, 22):
        k = (y - 11) % 3
        rect(im, 21, y, 24, y, (SAGE[0], SAGE[4], SAGE[8])[k])
    # the control strip: mode dial, lamp, maker's plate
    rect(im, 6, 25, 25, 25, SAGE[5])
    rect(im, 6, 28, 25, 28, SAGE[1])
    rect(im, 6, 26, 25, 27, SAGE[4])
    box(im, 7, 25, 10, 28, CREAM[4])
    rect(im, 8, 26, 9, 27, CREAM[0])
    put(im, 9, 27, CREAM[2])
    put(im, 9, 26, SAGE[8])                    # the pointer
    for x in (12, 14):                         # mode ticks beside the dial
        put(im, x, 26, CREAM[0])
    lamp = LAMP_OFF if frame is None else (LAMP_ON[0], LAMP_ON[1])
    box(im, 16, 25, 19, 28, SAGE[7])
    rect(im, 17, 26, 18, 27, lamp[1])
    put(im, 17, 26, lamp[0])
    if frame is not None:
        put(im, 18, 27, LAMP_ON[2])
    rect(im, 21, 26, 24, 27, BRASS[1])
    rect(im, 21, 26, 24, 26, BRASS[0])
    put(im, 24, 27, BRASS[2])
    # feet
    rect(im, 4, 31, 7, 31, SAGE[8])
    rect(im, 24, 31, 27, 31, SAGE[8])
    return im


# -------------------------------------------------------------------- items

def duct_item():
    """A diagonal length of narrow duct. a runs along it, c across it."""
    im = new()
    for y in range(SIZE):
        for x in range(SIZE):
            a, c = x - y, x + y - 31
            flange = 13 <= abs(a) <= 16
            half = 8 if flange else 6
            if abs(a) > 16 or abs(c) > half:
                continue
            if abs(c) == half or abs(a) == 16 or (abs(a) == 13 and abs(c) > 6):
                tone = 6
            elif flange:
                tone = 0 if c < -4 else 1 if c < 0 else 3 if c < 5 else 5
            elif abs(a) in (4, 5):
                tone = 4 if c < 3 else 5      # two cross seams
            else:
                tone = 0 if c == -5 else 1 if c < -2 else 2 if c < 1 else 3 if c < 4 else 5
            put(im, x, y, GALV[tone])
    return im


ELBOW = ('....ooooooooooo.................',
         '....oabbbbccdeo.................',
         '....oabbbbccdeo.................',
         '....ooooooooooo.................',
         '.....oabbccdeo..................',
         '.....oabbccdeo..................',
         '.....oabbccdeo..................',
         '.....osssssseo..................',
         '.....oabbccdeo..................',
         '.....oabbccddo..................',
         '.....oabbcccdso.................',
         '.....oabbbccccsooooooo..ooo.....',
         '.....oabbbbccccsaaaaao.oaao.....',
         '.....oaabbbbbccsbbbbbsoabbo.....',
         '......oabbbbbbbsbbbbbsobbko.....',
         '......oaabbbbbbsccccccsockKo....',
         '.......oacccccccscccccsockKo....',
         '........oaccccccdsddddsodkKo....',
         '.........oodddddddseeesoddko....',
         '...........ooeeeeeeseeeoeeeo....',
         '.............oooooooooo.ooo.....')


def duct_riser_item():
    im = new()
    stamp(im, 0, 5, ELBOW, {'o': GALV[6], 'a': GALV[0], 'b': GALV[1], 'c': GALV[2], 'd': GALV[4],
                            'e': GALV[5], 's': GALV[5], 'k': GALV[7], 'K': GALV[8]})
    return im


def crawlway_item():
    """A short box duct, its open end toward the viewer."""
    im = new()
    box(im, 4, 7, 27, 26, GALV[6])
    rect(im, 5, 8, 26, 13, GALV[1])            # the top sheet
    rect(im, 5, 8, 26, 8, GALV[0])
    rect(im, 5, 13, 26, 13, GALV[2])
    rect(im, 5, 10, 26, 10, GALV[3])           # a cross seam
    rect(im, 5, 11, 26, 11, GALV[0])
    for x in (7, 12, 17, 22):                  # rivets along it
        put(im, x, 9, GALV[4])
        put(im, x + 2, 12, GALV[4])
    rect(im, 4, 14, 27, 14, GALV[6])           # the flanged open end
    rect(im, 5, 15, 26, 25, GALV[3])
    rect(im, 5, 15, 26, 15, GALV[0])
    rect(im, 5, 16, 5, 25, GALV[1])
    rect(im, 26, 16, 26, 25, GALV[5])
    rect(im, 6, 25, 26, 25, GALV[5])
    for x, y in ((5, 15), (26, 15), (5, 25), (26, 25)):
        put(im, x, y, GALV[2])
    box(im, 7, 17, 24, 23, GALV[7])
    rect(im, 8, 18, 23, 22, DARK)              # the inside, lit on its floor
    rect(im, 8, 18, 23, 18, GALV[8])
    rect(im, 9, 22, 22, 22, GALV[6])
    rect(im, 11, 21, 20, 21, GALV[7])
    rect(im, 8, 18, 8, 22, GALV[7])
    for x in (6, 15, 16, 25):                  # bolt holes in the flange
        put(im, x, 16, GALV[6])
        put(im, x, 24, GALV[6])
    return im


def crawlway_riser_item():
    """A square shaft section stood on end, seen from above."""
    im = new()
    shaft_mouth(im, 6, 3, 25, 16)
    rect(im, 11, 7, 20, 7, GALV[1])            # two rungs inside
    put(im, 10, 7, GALV[3])
    put(im, 21, 7, GALV[3])
    rect(im, 11, 8, 20, 8, GALV[7])
    rect(im, 12, 11, 19, 11, GALV[4])
    put(im, 11, 11, GALV[6])
    put(im, 20, 11, GALV[6])
    box(im, 6, 16, 25, 28, GALV[6])            # the near side of the shaft
    rect(im, 7, 17, 24, 27, GALV[3])
    rect(im, 7, 17, 24, 17, GALV[5])
    rect(im, 7, 18, 7, 27, GALV[1])
    rect(im, 8, 18, 8, 27, GALV[2])
    rect(im, 24, 18, 24, 27, GALV[5])
    rect(im, 23, 18, 23, 27, GALV[4])
    rect(im, 7, 27, 24, 27, GALV[5])
    rect(im, 9, 22, 22, 22, GALV[5])           # a riveted lap seam
    rect(im, 9, 23, 22, 23, GALV[1])
    for x in (10, 14, 18, 21):
        put(im, x, 20, GALV[1])
        put(im, x, 21, GALV[5])
        put(im, x, 25, GALV[1])
        put(im, x, 26, GALV[5])
    return im


# --------------------------------------------------------------------- sheet

def all_states():
    """(name, dirs, frames, delay, images); images run frame by frame, each
    frame holding its directions in DMI order."""
    return [
        ('duct_center', 1, 1, None, [duct_center()]),
        ('duct_arm', 4, 1, None, [arm(narrow_run, 10, 21, d) for d in DIRS]),
        ('duct_wall', 1, 1, None, [duct_wall()]),
        ('duct_riser', 1, 1, None, [duct_riser()]),
        ('crawlway_center', 1, 1, None, [crawlway_center()]),
        ('crawlway_arm', 4, 1, None, [arm(wide_run, 4, 27, d) for d in DIRS]),
        ('crawlway_wall', 1, 1, None, [crawlway_wall()]),
        ('crawlway_riser', 1, 1, None, [crawlway_riser()]),
        ('vent_fastened', 1, 1, None, [vent_plate(True)]),
        ('vent', 1, 1, None, [vent_loose()]),
        ('vent_air', 1, 4, 3, [vent_air(f) for f in range(4)]),
        ('furnace', 1, 1, None, [furnace()]),
        ('furnace_on', 1, 4, 2, [furnace(f) for f in range(4)]),
        ('air_handler', 1, 1, None, [air_handler()]),
        ('air_handler_on', 1, 4, 2, [air_handler(f) for f in range(4)]),
        ('duct_item', 1, 1, None, [duct_item()]),
        ('duct_riser_item', 1, 1, None, [duct_riser_item()]),
        ('crawlway_item', 1, 1, None, [crawlway_item()]),
        ('crawlway_riser_item', 1, 1, None, [crawlway_riser_item()]),
    ]


TRANSLUCENT = ('vent_air', 'furnace_on')      # the only states with soft pixels
MACHINES = ('furnace', 'furnace_on', 'air_handler', 'air_handler_on')


def build(states):
    cells = [im for state in states for im in state[4]]
    rows = (len(cells) + COLS - 1) // COLS
    sheet = Image.new('RGBA', (COLS * SIZE, rows * SIZE))
    for i, im in enumerate(cells):
        sheet.paste(im, ((i % COLS) * SIZE, (i // COLS) * SIZE))
    text = '# BEGIN DMI\nversion = 4.0\n\twidth = %d\n\theight = %d\n' % (SIZE, SIZE)
    for name, dirs, frames, delay, _ in states:
        text += 'state = "%s"\n\tdirs = %d\n\tframes = %d\n' % (name, dirs, frames)
        if delay:
            text += '\tdelay = %s\n' % ','.join([str(delay)] * frames)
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
    by_name = {}
    for name, dirs, frames, delay, images in states:
        by_name[name] = images
        if len(images) != dirs * frames:
            problems.append('%s: %d images for %d dirs x %d frames' % (name, len(images), dirs, frames))
        if (frames > 1) != bool(delay):
            problems.append('%s: delay does not match its frame count' % name)
        for n, im in enumerate(images):
            label = '%s[%d]' % (name, n)
            alpha = im.getchannel('A')
            if name not in TRANSLUCENT and set(alpha.tobytes()) - {0, 255}:
                problems.append('%s: has half transparent pixels' % label)
            bbox = alpha.getbbox()
            if not bbox:
                problems.append('%s: is empty' % label)
                continue
            if name in MACHINES and bbox[3] < 31:
                problems.append('%s: does not stand on the floor' % label)
            raw = im.tobytes()
            if raw in seen:
                problems.append('%s: identical to %s' % (label, seen[raw]))
            seen[raw] = label
    for base, lo, hi in (('duct', 10, 21), ('crawlway', 4, 27)):
        south, north, east, west = by_name[base + '_arm']
        for i in range(SIZE):
            if south.getpixel((i, 31)) != north.getpixel((i, 0)):
                problems.append('%s_arm: south and north do not meet at column %d' % (base, i))
            if east.getpixel((31, i)) != west.getpixel((0, i)):
                problems.append('%s_arm: east and west do not meet at row %d' % (base, i))
        for d, im in zip(DIRS, (south, north, east, west)):
            if im.crop((lo, lo, hi + 1, hi + 1)).getchannel('A').getbbox():
                problems.append('%s_arm %s: runs over the hub' % (base, d))
            x0, y0, x1, y1 = im.getchannel('A').getbbox()
            edge = {'S': y1 == SIZE and y0 == hi + 1, 'N': y0 == 0 and y1 == lo,
                    'E': x1 == SIZE and x0 == hi + 1, 'W': x0 == 0 and x1 == lo}[d]
            if not edge:
                problems.append('%s_arm %s: does not span hub to tile edge' % (base, d))
    for name in ('vent_air',):
        for n, im in enumerate(by_name[name]):
            solid = sum(1 for a in im.getchannel('A').tobytes() if a)
            if solid > SIZE * SIZE // 8:
                problems.append('%s[%d]: covers too much of the tile' % (name, n))
    for cold, lit in (('furnace', 'furnace_on'), ('air_handler', 'air_handler_on')):
        a = by_name[cold][0]
        for n, b in enumerate(by_name[lit]):
            if a.getchannel('A').getbbox()[2:] != b.getchannel('A').getbbox()[2:]:
                problems.append('%s[%d]: footprint differs from %s' % (lit, n, cold))
    return problems


# ------------------------------------------------------------------- preview

def floor(tiles_wide=1, wall_at=None):
    """Plank flooring; wall_at names a tile column drawn as a stone wall."""
    tile = Image.new('RGBA', (SIZE * tiles_wide, SIZE), (150, 112, 74, 255))
    px = tile.load()
    for y in range(SIZE):
        for x in range(SIZE * tiles_wide):
            if wall_at is not None and x // SIZE == wall_at:
                px[x, y] = (112, 108, 100, 255) if (x // 8 + y // 6) % 2 else (124, 120, 112, 255)
                if y % 6 == 0 or (x + (y // 6) * 4) % 8 == 0:
                    px[x, y] = (88, 84, 78, 255)
            elif x % 8 == 0:
                px[x, y] = (124, 90, 58, 255)
    return tile


def assembled(by_name, base, hub, arms, extra=()):
    im = new()
    im.alpha_composite(by_name['%s_%s' % (base, hub)][0])
    for d in arms:
        im.alpha_composite(by_name[base + '_arm'][DIRS.index(d)])
    for name, frame in extra:
        im.alpha_composite(by_name[name][frame])
    return im


def scenes(states):
    """(label, [panels]) rows; a panel is an RGB image some tiles wide."""
    by_name = {name: images for name, _, _, _, images in states}

    def on_floor(*layers, wide=1, wall_at=None):
        tile = floor(wide, wall_at)
        for x, im in layers:
            tile.alpha_composite(im, (x * SIZE, 0))
        return tile.convert('RGB')

    rows = []
    for name, dirs, frames, delay, images in states:
        note = ''
        if dirs > 1:
            note = ' (dirs S N E W)'
        if frames > 1:
            note = ' (%d frames, delay %s)' % (frames, ','.join([str(delay)] * frames))
        under = None
        if name in ('vent_air',):
            under = assembled(by_name, 'duct', 'center', '', (('vent', 0),))
        panels = []
        for im in images:
            panels.append(on_floor(*([(0, under)] if under else []), (0, im)))
        rows.append((name + note, panels))
    for base in ('duct', 'crawlway'):
        run = on_floor((0, assembled(by_name, base, 'center', 'E')),
                       (1, assembled(by_name, base, 'center', 'WES')),
                       (2, assembled(by_name, base, 'wall', 'WE')),
                       (3, assembled(by_name, base, 'center', 'WN', ((base + '_riser', 0),))),
                       wide=4, wall_at=2)
        cross = on_floor((0, assembled(by_name, base, 'center', 'SNEW')))
        stub = on_floor((0, assembled(by_name, base, 'center', '')))
        up = on_floor((0, assembled(by_name, base, 'center', 'S', ((base + '_riser', 0),))))
        fast = on_floor((0, assembled(by_name, base, 'center', 'NS', (('vent_fastened', 0),))))
        loose = on_floor((0, assembled(by_name, base, 'center', 'NS', (('vent', 0), ('vent_air', 1)))))
        rows.append(('%s assembled: run through a wall to a riser, cross, stub, riser, vents' % base,
                     [run, cross, stub, up, fast, loose]))
    rows.append(('units on a duct tile',
                 [on_floor((0, assembled(by_name, 'duct', 'center', 'E')),
                           (0, by_name['furnace_on'][0]),
                           (1, assembled(by_name, 'duct', 'center', 'WE', (('vent_fastened', 0),))),
                           (2, assembled(by_name, 'duct', 'center', 'W')),
                           (2, by_name['air_handler_on'][1]), wide=3)]))
    return rows


def preview(path, states):
    """Every state and frame at 4x with its name, then assembled ducts, and
    each row again at 1x on the right."""
    path = Path(path)
    path.parent.mkdir(parents=True, exist_ok=True)
    rows = scenes(states)
    big, label, gap = 4, 14, 6
    per_line = 3                               # short rows share a line
    lines, line, used = [], [], 0
    for row in rows:
        width = sum(p.width for p in row[1])
        if line and (used + width > 4 * SIZE or len(line) == per_line or width > 2 * SIZE):
            lines.append(line)
            line, used = [], 0
        line.append(row)
        used += width
        if width > 2 * SIZE:
            lines.append(line)
            line, used = [], 0
    if line:
        lines.append(line)

    def row_width(row):
        return sum(p.width * big + gap for p in row[1]) + sum(p.width + 2 for p in row[1]) + 12

    slot = max(max(row_width(r) for ln in lines if len(ln) > 1 for r in ln), 300)
    total_w = max(slot * per_line, max(row_width(r) for ln in lines for r in ln)) + 16
    line_h = SIZE * big + label + 10
    sheet = Image.new('RGB', (total_w, len(lines) * line_h + 8), (40, 40, 44))
    draw = ImageDraw.Draw(sheet)
    for j, ln in enumerate(lines):
        y = 8 + j * line_h
        for i, (text, panels) in enumerate(ln):
            x = 8 + i * slot
            draw.text((x, y), text, fill=(230, 230, 230))
            for p in panels:
                sheet.paste(p.resize((p.width * big, SIZE * big), Image.NEAREST), (x, y + label))
                x += p.width * big + gap
            for p in panels:
                sheet.paste(p, (x, y + label))
                x += p.width + 2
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
        print('hvac: %d states, %d problems' % (len(states), len(problems)))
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
