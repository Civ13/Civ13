#!/usr/bin/env python3
"""Hand-placed 32px climbable scaffolding, icons/obj/scaffolding.dmi.

Six single-direction 32x32 states, no animation. A scaffold section is two
pieces: a frame that stands in its tile and a platform that lies one storey up.

  wood_frame       a lashed timber pole bay seen from the front and a little
                   above: two round uprights down the front corners of the
                   tile, two thinner shaded ones set in behind them, a front
                   ledger that runs out to both tile edges so a row of bays
                   joins, a back ledger, one diagonal brace across the back
                   and a ladder at the left: five rungs from the left front
                   upright to a thin stile hung from the ledger. Rope lashings
                   at every joint. The right two thirds of the bay are left
                   clear so the ground and whoever stands in it stay visible.
  wood_platform    the deck from straight above: five rough planks of uneven
                   width laid along the row with dark gaps between them, butt
                   joints and nails, a toe board along the back and the front
                   edge, and the round tops of the four uprights at the
                   corners. The whole tile is covered and the planks run off
                   both sides, so neighbours make one walkway.
  bamboo_frame     the same bay in yellowed bamboo: culms with node rings and
                   dark cord lashings.
  bamboo_platform  seven split-bamboo slats tied down with two rows of cord,
                   a whole culm along each edge and the hollow culm tops at
                   the corners.
  iron_frame       tube and coupler: grey tubes, dark couplers with a bright
                   bolt at each joint and a ladder bolted between the front
                   tubes.
  iron_platform    four grey steel boards with rolled edges and grip dimples,
                   a tube along each edge and the open tube ends at the
                   corners.

A frame drawn over a platform (the next section standing on the deck below)
puts its front uprights on the deck's corner tops. The platforms keep strong
light and dark between boards and gaps so they still read when the game draws
them faded as a ghost for people underneath.

Every pixel is placed by this script from the fixed palettes below (Pillow
only); no external or generated artwork. The timber is sampled from crate.dmi's
woodencrate, the culms from flora/bamboo.dmi's yellowed canes, the split slats
from materials.dmi's sheet-bamboo, and the iron from closet.dmi's iron_wall
and crate.dmi's largebin, so the pieces sit beside the existing art. Each piece
is outlined in the darkest tone of its own material and lit from the upper
left. Nothing is random, so a rerun writes the same bytes.

  python3 tests/sprites/create_scaffolding.py                  write the sheet
  python3 tests/sprites/create_scaffolding.py --check          verify the committed sheet
  python3 tests/sprites/create_scaffolding.py --preview <png>  also write a labelled review sheet

Released under Civ13 AGPL-3.0.
"""
import sys
from pathlib import Path
from PIL import Image, ImageDraw, PngImagePlugin

ROOT = Path(__file__).resolve().parents[2]
SHEET = ROOT / 'icons/obj/scaffolding.dmi'
FLOORS = ROOT / 'icons/turf/floors.dmi'

SIZE = 32
COLS = 3

# ramps run lightest first; the last entry is the outline
WOOD = [(197, 140, 98), (186, 119, 68), (164, 104, 60), (148, 94, 54), (128, 81, 47),
        (108, 69, 40), (94, 60, 32), (69, 44, 24), (49, 33, 17)]
CULM = [(214, 207, 122), (176, 168, 72), (133, 127, 46), (90, 87, 32), (34, 51, 26)]
SPLIT = [(218, 187, 155), (196, 180, 134), (184, 159, 108), (154, 129, 95), (120, 91, 39)]
IRON = [(140, 140, 140), (125, 125, 125), (108, 108, 108), (98, 98, 98), (90, 90, 90),
        (78, 78, 78), (63, 63, 63), (48, 48, 48), (30, 30, 30)]
ROPE = [(226, 208, 160), (186, 164, 112), (134, 114, 74)]
CORD = [(110, 78, 48), (70, 48, 30), (34, 24, 18)]
BOLT = (188, 188, 192)

# what each material uses for: lit side, body, shaded side, outline of a front
# member; body and outline of a back (shaded) member; and its lashing tones
STYLES = {
    'wood': dict(lit=WOOD[0], body=WOOD[2], shade=WOOD[4], line=WOOD[7],
                 back=WOOD[4], back_lit=WOOD[3], back_line=WOOD[7], tie=ROPE),
    'bamboo': dict(lit=CULM[0], body=CULM[1], shade=CULM[2], line=CULM[4],
                   back=CULM[1], back_lit=CULM[1], back_line=CULM[4], tie=CORD),
    'iron': dict(lit=IRON[0], body=IRON[2], shade=IRON[5], line=IRON[8],
                 back=IRON[5], back_lit=IRON[3], back_line=IRON[8], tie=None),
}

# frame layout, shared by the three materials
FRONT_X = (0, 28)          # left column of each 4px front upright
BACK_X = (6, 23)           # left column of each 3px back upright
BACK_FOOT = 17             # row the back uprights stand on
LEDGER_Y = 5               # top row of the 4px front ledger
BACK_LEDGER_Y = 2          # top row of the 2px back ledger
STILE_X = 12               # left column of the ladder's own 2px stile
RUNG_Y = (11, 15, 19, 23, 27)  # top row of each 2px ladder rung

# platform layout: (first row, last row) of each board
WOOD_PLANKS = ((2, 6), (8, 13), (15, 19), (21, 24), (26, 29))
BAMBOO_SLATS = ((2, 4), (6, 8), (10, 12), (14, 16), (18, 20), (22, 24), (26, 28))
IRON_BOARDS = ((3, 8), (10, 15), (17, 22), (24, 29))


def new():
    return Image.new('RGBA', (SIZE, SIZE))


def put(im, x, y, c):
    if 0 <= x < SIZE and 0 <= y < SIZE:
        im.putpixel((x, y), tuple(c) + (255,))


def rect(im, x0, y0, x1, y1, c):
    for y in range(y0, y1 + 1):
        for x in range(x0, x1 + 1):
            put(im, x, y, c)


def stamp(im, x, y, rows, colours):
    for dy, row in enumerate(rows):
        for dx, ch in enumerate(row):
            if ch in colours:
                put(im, x + dx, y + dy, colours[ch])


def speck(x, y, seed=0):
    """A fixed scatter value 0-99 for grain; not random."""
    return (x * 73 + y * 151 + seed * 37 + (x * y) % 7 * 11) % 100


# ---------------------------------------------------------------------- frames

def front_upright(im, kind, x):
    s = STYLES[kind]
    for y in range(SIZE):
        put(im, x, y, s['line'])
        put(im, x + 1, y, s['lit'])
        put(im, x + 2, y, s['shade'] if kind != 'iron' else s['body'])
        put(im, x + 3, y, s['line'])
        if kind == 'wood' and speck(x, y) < 14:          # bark flecks
            put(im, x + 1, y, WOOD[1])
        if kind == 'wood' and speck(x, y, 3) < 10:
            put(im, x + 2, y, WOOD[5])
        if kind == 'bamboo' and y % 7 == 3:              # node ring, pale lip above
            put(im, x + 1, y, CULM[3])
            put(im, x + 2, y, CULM[4])
        if kind == 'bamboo' and y % 7 == 4:
            put(im, x + 2, y, CULM[1])
    rect(im, x + 1, SIZE - 1, x + 2, SIZE - 1, s['line'])    # foot


def back_upright(im, kind, x):
    s = STYLES[kind]
    for y in range(0, BACK_FOOT + 1):
        put(im, x, y, s['back_line'])
        put(im, x + 1, y, s['back'])
        put(im, x + 2, y, s['back_line'])
        if kind == 'bamboo' and y % 7 == 6:
            put(im, x + 1, y, CULM[4])
        if kind == 'iron' and y % 2 == 0:
            put(im, x + 1, y, s['back_lit'])
    put(im, x + 1, BACK_FOOT, s['back_line'])


def back_ledger(im, kind):
    s = STYLES[kind]
    y = BACK_LEDGER_Y
    for x in range(4, 28):
        put(im, x, y, s['back_lit'] if kind != 'iron' else s['back'])
        put(im, x, y + 1, s['back_line'])
        if kind == 'bamboo' and x % 8 == 1:
            put(im, x, y, CULM[4])
    put(im, 4, y, s['back_line'])
    put(im, 27, y, s['back_line'])


def brace(im, kind):
    """One diagonal across the back plane, head of the left back upright to
    the foot of the right one, clear of the ladder."""
    s = STYLES[kind]
    x0, y0, x1, y1 = BACK_X[0] + 3, BACK_LEDGER_Y + 4, BACK_X[1] - 1, BACK_FOOT - 1
    for x in range(x0, x1 + 1):
        y = y0 + round((y1 - y0) * (x - x0) / (x1 - x0))
        put(im, x, y - 1, s['back_lit'])
        put(im, x, y, s['back_line'])
        if kind == 'bamboo' and x % 6 == 2:
            put(im, x, y - 1, CULM[4])


def front_ledger(im, kind):
    s = STYLES[kind]
    y = LEDGER_Y
    for x in range(SIZE):
        put(im, x, y, s['line'])
        put(im, x, y + 1, s['lit'])
        put(im, x, y + 2, s['shade'])
        put(im, x, y + 3, s['line'])
        if kind == 'wood' and speck(x, y, 5) < 12:
            put(im, x, y + 1, WOOD[1])
        if kind == 'bamboo' and x % 9 == 4:
            put(im, x, y + 1, CULM[3])
            put(im, x, y + 2, CULM[4])


def ladder(im, kind):
    """Rungs from the left front upright to the ladder's own stile, which
    hangs from the front ledger and stands on the ground."""
    s = STYLES[kind]
    for y in RUNG_Y:
        for x in range(FRONT_X[0] + 4, STILE_X):
            put(im, x, y, s['lit'] if kind != 'iron' else IRON[1])
            put(im, x, y + 1, s['line'])
            if kind == 'wood' and speck(x, y, 9) < 18:
                put(im, x, y, WOOD[1])
    for y in range(LEDGER_Y + 4, SIZE):
        put(im, STILE_X, y, s['body'] if kind != 'iron' else IRON[1])
        put(im, STILE_X + 1, y, s['line'])
        if kind == 'bamboo' and y % 7 == 3:
            put(im, STILE_X, y, CULM[4])
    put(im, STILE_X, SIZE - 1, s['line'])


LASH = ('.bc.',
        'abcb',
        'bcab',
        'cabc',
        '.bc.')


def joints(im, kind):
    """Lashings (or couplers) where the ledgers, brace and rungs meet uprights."""
    s = STYLES[kind]
    if kind == 'iron':
        for x in FRONT_X:                                   # ledger couplers
            rect(im, x, LEDGER_Y - 1, x + 3, LEDGER_Y + 4, IRON[8])
            rect(im, x + 1, LEDGER_Y, x + 2, LEDGER_Y + 3, IRON[6])
            put(im, x + 1, LEDGER_Y, IRON[4])
            put(im, x + 1, LEDGER_Y + 1, BOLT)
            put(im, x + 2, LEDGER_Y + 3, IRON[7])
        for y in RUNG_Y:                                    # ladder bolts
            put(im, FRONT_X[0] + 2, y, BOLT)
            put(im, FRONT_X[0] + 2, y + 1, IRON[7])
            put(im, STILE_X, y, BOLT)
            put(im, STILE_X, y + 1, IRON[7])
        for x in BACK_X:                                    # back couplers
            rect(im, x, BACK_LEDGER_Y - 1, x + 2, BACK_LEDGER_Y + 1, IRON[8])
            put(im, x + 1, BACK_LEDGER_Y, IRON[2])
        rect(im, BACK_X[1], BACK_FOOT - 3, BACK_X[1] + 2, BACK_FOOT - 1, IRON[8])
        put(im, BACK_X[1] + 1, BACK_FOOT - 2, IRON[2])
        rect(im, BACK_X[0], BACK_LEDGER_Y + 3, BACK_X[0] + 2, BACK_LEDGER_Y + 5, IRON[8])
        put(im, BACK_X[0] + 1, BACK_LEDGER_Y + 4, IRON[2])
        rect(im, STILE_X - 1, LEDGER_Y + 4, STILE_X + 1, LEDGER_Y + 4, IRON[8])   # stile clamp
        for x in FRONT_X:                                   # base plates
            rect(im, x, SIZE - 2, x + 3, SIZE - 1, IRON[8])
            rect(im, x + 1, SIZE - 2, x + 2, SIZE - 2, IRON[3])
        return
    tie = s['tie']
    tones = {'a': tie[0], 'b': tie[1], 'c': tie[2]}
    for x in FRONT_X:
        stamp(im, x, LEDGER_Y - 1, LASH + ('.ab.',), tones)
    for y in RUNG_Y:                                        # a turn at each rung end
        put(im, FRONT_X[0] + 2, y, tie[0])
        put(im, FRONT_X[0] + 2, y + 1, tie[1])
        put(im, FRONT_X[0] + 3, y, tie[2])
        put(im, STILE_X, y, tie[0])
        put(im, STILE_X, y + 1, tie[1])
    put(im, STILE_X, LEDGER_Y + 4, tie[1])                  # stile hung from the ledger
    put(im, STILE_X + 1, LEDGER_Y + 4, tie[2])
    for x in BACK_X:                                        # back ledger ties
        put(im, x + 1, BACK_LEDGER_Y, tie[0])
        put(im, x + 1, BACK_LEDGER_Y - 1, tie[1])
        put(im, x + 1, BACK_LEDGER_Y + 1, tie[1])
    put(im, BACK_X[1] + 1, BACK_FOOT - 2, tie[0])           # brace ties
    put(im, BACK_X[1] + 1, BACK_FOOT - 3, tie[1])
    put(im, BACK_X[0] + 1, BACK_LEDGER_Y + 4, tie[0])
    put(im, BACK_X[0] + 1, BACK_LEDGER_Y + 5, tie[1])


def frame(kind):
    im = new()
    brace(im, kind)
    for x in BACK_X:
        back_upright(im, kind, x)
    back_ledger(im, kind)
    for x in FRONT_X:
        front_upright(im, kind, x)
    ladder(im, kind)
    front_ledger(im, kind)
    joints(im, kind)
    return im


# ------------------------------------------------------------------- platforms

POST_TOP = ('.oo.',
            'olmo',
            'omdo',
            '.oo.')


def corner_tops(im, colours):
    for x in (0, SIZE - 4):
        for y in (0, SIZE - 4):
            stamp(im, x, y, POST_TOP, colours)


def wood_platform():
    im = new()
    rect(im, 0, 0, 31, 31, WOOD[8])                         # the gaps
    for y in (0, 30):                                       # toe boards on edge
        rect(im, 0, y, 31, y, WOOD[0])
        rect(im, 0, y + 1, 31, y + 1, WOOD[7])
        for x in range(SIZE):
            if speck(x, y, 2) < 20:
                put(im, x, y, WOOD[1])
    bases = (2, 1, 3, 1, 2)                                 # each plank its own tone
    butts = (11, 22, 7, 18, 26)                             # where two boards meet
    for i, (y0, y1) in enumerate(WOOD_PLANKS):
        b = bases[i]
        for y in range(y0, y1 + 1):
            for x in range(SIZE):
                c = WOOD[b]
                run = speck(x // 4, y, i)                   # long grain streaks
                if run < 22:
                    c = WOOD[b + 1]
                elif run > 88:
                    c = WOOD[b - 1]
                if y == y0:
                    c = WOOD[max(0, b - 1)] if run >= 22 else WOOD[b]
                if y == y1:
                    c = WOOD[b + 2]
                put(im, x, y, c)
        x = butts[i]
        rect(im, x, y0, x, y1, WOOD[7])
        rect(im, x + 1, y0, x + 1, y1 - 1, WOOD[max(0, b - 1)])
        mid = (y0 + y1) // 2
        put(im, x - 2, mid, IRON[6])                        # nails either side
        put(im, x + 3, mid, IRON[6])
    put(im, 14, 10, WOOD[6])                                # a knot and a split
    put(im, 15, 10, WOOD[5])
    put(im, 14, 11, WOOD[5])
    rect(im, 24, 17, 28, 17, WOOD[6])
    rect(im, 3, 23, 6, 23, WOOD[5])
    corner_tops(im, {'o': WOOD[7], 'l': WOOD[0], 'm': WOOD[2], 'd': WOOD[4]})
    for x, y in ((4, 1), (27, 1), (4, 31), (27, 31)):       # rope tail by each top
        put(im, x, y, ROPE[1])
    for x, y in ((4, 0), (27, 0), (4, 30), (27, 30)):
        put(im, x, y, ROPE[0])
    return im


def bamboo_platform():
    im = new()
    rect(im, 0, 0, 31, 31, CULM[4])                         # the gaps
    for y in (0, 30):                                       # a whole culm on each edge
        rect(im, 0, y, 31, y, CULM[0])
        rect(im, 0, y + 1, 31, y + 1, CULM[2] if y == 0 else CULM[3])
        for x in range(SIZE):
            if x % 9 == 5:
                put(im, x, y, CULM[2])
                put(im, x, y + 1, CULM[4])
    rect(im, 0, 29, 31, 29, CULM[4])
    for i, (y0, y1) in enumerate(BAMBOO_SLATS):
        ramp = SPLIT if i % 2 else CULM                     # split face up, then skin up
        for x in range(SIZE):
            put(im, x, y0, ramp[0])
            put(im, x, y0 + 1, ramp[1])
            put(im, x, y1, ramp[2] if ramp is CULM else ramp[3])
            if speck(x // 3, y0, i) < 16:
                put(im, x, y0 + 1, ramp[2])
            if (x + i * 5) % 11 == 3:                       # nodes, staggered slat to slat
                put(im, x, y0, ramp[1])
                put(im, x, y0 + 1, ramp[3])
                put(im, x, y1, CULM[4] if ramp is CULM else SPLIT[4])
    for x in (9, 22):                                       # cord stitched over the slats
        for i, (y0, y1) in enumerate(BAMBOO_SLATS):
            put(im, x, y0, CORD[1])
            put(im, x, y0 + 1, CORD[2])
            put(im, x, y1, CORD[1])
            put(im, x + 1, y0 + 1, CORD[0])
    corner_tops(im, {'o': CULM[4], 'l': CULM[0], 'm': CULM[1], 'd': CORD[2]})
    for x, y in ((1, 1), (29, 1), (1, 29), (29, 29)):       # hollow culms
        put(im, x + 1, y, CORD[2])
        put(im, x, y + 1, CORD[2])
        put(im, x, y, CULM[0])
    for x, y in ((4, 1), (27, 1), (4, 31), (27, 31)):       # cord by each top
        put(im, x, y, CORD[2])
    for x, y in ((4, 0), (27, 0), (4, 30), (27, 30)):
        put(im, x, y, CORD[0])
    return im


def iron_platform():
    im = new()
    rect(im, 0, 0, 31, 31, IRON[8])                         # the gaps
    for y in (0, 30):                                       # a tube on each edge
        rect(im, 0, y, 31, y, IRON[0])
        rect(im, 0, y + 1, 31, y + 1, IRON[5])
    rect(im, 0, 2, 31, 2, IRON[8])
    for i, (y0, y1) in enumerate(IRON_BOARDS):
        for x in range(SIZE):
            put(im, x, y0, IRON[0])                         # rolled lit edge
            for y in range(y0 + 1, y1):
                put(im, x, y, IRON[2] if i % 2 == 0 else IRON[1])
            put(im, x, y1, IRON[5])
        for x in range(SIZE):                               # two rows of grip dimples
            if (x + i * 2) % 4 == 1:
                put(im, x, y0 + 2, IRON[6])
                put(im, x + 1, y0 + 2, IRON[0])
            if (x + i * 2) % 4 == 3:
                put(im, x, y0 + 4, IRON[6])
                put(im, x + 1, y0 + 4, IRON[0])
        if i % 2:                                           # two boards end in the tile
            x = (0, 22, 0, 9)[i]
            rect(im, x, y0 + 1, x, y1, IRON[6])
            rect(im, x + 1, y0 + 1, x + 1, y1 - 1, IRON[0])
            put(im, x - 2, y1 - 1, BOLT)
            put(im, x + 3, y1 - 1, BOLT)
    corner_tops(im, {'o': IRON[8], 'l': IRON[0], 'm': IRON[3], 'd': IRON[7]})
    for x, y in ((1, 1), (29, 1), (1, 29), (29, 29)):       # open tube ends
        put(im, x + 1, y, IRON[7])
        put(im, x, y + 1, IRON[7])
        put(im, x, y, BOLT)
    for x, y in ((4, 0), (27, 0), (4, 30), (27, 30)):       # coupler beside each end
        put(im, x, y, IRON[6])
        put(im, x, y + 1, IRON[8])
    return im


# ----------------------------------------------------------------------- sheet

MATERIALS = ('wood', 'bamboo', 'iron')


def all_states():
    return [
        ('wood_frame', frame('wood')),
        ('wood_platform', wood_platform()),
        ('bamboo_frame', frame('bamboo')),
        ('bamboo_platform', bamboo_platform()),
        ('iron_frame', frame('iron')),
        ('iron_platform', iron_platform()),
    ]


def build(states):
    rows = (len(states) + COLS - 1) // COLS
    sheet = Image.new('RGBA', (COLS * SIZE, rows * SIZE))
    text = '# BEGIN DMI\nversion = 4.0\n\twidth = %d\n\theight = %d\n' % (SIZE, SIZE)
    for i, (name, im) in enumerate(states):
        sheet.paste(im, ((i % COLS) * SIZE, (i // COLS) * SIZE))
        text += 'state = "%s"\n\tdirs = 1\n\tframes = 1\n' % name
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


def luma(c):
    return (c[0] * 299 + c[1] * 587 + c[2] * 114) // 1000


def check_drawing(states):
    problems = []
    seen = {}
    for name, im in states:
        px = im.load()
        alpha = im.getchannel('A')
        if set(alpha.tobytes()) - {0, 255}:
            problems.append('%s: has half transparent pixels' % name)
        solid = sum(1 for v in alpha.tobytes() if v)
        if name.endswith('_platform'):
            if solid != SIZE * SIZE:
                problems.append('%s: does not cover the whole tile' % name)
                continue
            # boards must stand well clear of the gaps to survive the ghost fade
            rows = [sum(luma(px[x, y]) for x in range(6, 26)) // 20 for y in range(SIZE)]
            if max(rows) - min(rows) < 70:
                problems.append('%s: boards and gaps are too close in tone' % name)
            # the rows of a gap must run to both tile edges so neighbours join
            for y in range(SIZE):
                if rows[y] < 60 and y not in (1, 31) and luma(px[0, y]) != luma(px[31, y]):
                    problems.append('%s: gap row %d does not run edge to edge' % (name, y))
        else:
            if solid * 5 > SIZE * SIZE * 3:
                problems.append('%s: covers %d pixels, more than three fifths of the tile' % (name, solid))
            box = alpha.getbbox()
            if box != (0, 0, SIZE, SIZE):
                problems.append('%s: uprights do not span the tile, bbox %r' % (name, box))
            clear = sum(1 for y in range(9, 31) for x in range(14, 28) if not px[x, y][3])
            if clear < 14 * 22 * 3 // 4:
                problems.append('%s: the middle of the bay is too crowded' % name)
        raw = im.tobytes()
        if raw in seen:
            problems.append('%s: identical to %s' % (name, seen[raw]))
        seen[raw] = name
    return problems


# --------------------------------------------------------------------- preview

def floor_tile(state, fallback):
    """A real turf from floors.dmi for the review sheet, or a flat stand-in."""
    try:
        sheet = Image.open(FLOORS)
        names = [line.split('"')[1] for line in sheet.info.get('Description', '').splitlines()
                 if line.startswith('state')]
        counts = [int(line.split('=')[1]) for line in sheet.info.get('Description', '').splitlines()
                  if line.strip().startswith(('dirs', 'frames'))]
        cell, per_row = 0, sheet.width // SIZE
        for i, name in enumerate(names):
            if name == state:
                x, y = (cell % per_row) * SIZE, (cell // per_row) * SIZE
                return sheet.convert('RGBA').crop((x, y, x + SIZE, y + SIZE))
            cell += counts[i * 2] * counts[i * 2 + 1]
    except (OSError, IndexError, ValueError):
        pass
    return Image.new('RGBA', (SIZE, SIZE), fallback + (255,))


def faded(im, alpha):
    out = im.copy()
    out.putalpha(out.getchannel('A').point(lambda v: v * alpha // 255))
    return out


def wall_tile():
    """A plain plaster wall face with a shadowed foot, for the stacked mock-up."""
    tile = Image.new('RGBA', (SIZE, SIZE), (176, 166, 146, 255))
    px = tile.load()
    for y in range(SIZE):
        for x in range(SIZE):
            if (x * 7 + y * 13) % 11 == 0:
                px[x, y] = (164, 154, 134, 255)
            if y >= 30:
                px[x, y] = (104, 96, 82, 255)
    return tile


def preview(path, states, big=4):
    """Each state at 4x on grass and on dirt, then for each material a row of
    three bays: bare frames, the ground view with the deck as a faded ghost,
    the deck seen from the storey above with a second frame standing on it,
    and two storeys stacked up a wall with each deck lifted a wall height."""
    path = Path(path)
    path.parent.mkdir(parents=True, exist_ok=True)
    by_name = dict(states)
    grass = floor_tile('grass0', (62, 72, 41))
    dirt = floor_tile('dirt', (74, 59, 38))
    pad, label = 8, 14
    cell = SIZE * big + pad
    top_h = 2 * (SIZE * big + label) + pad
    mock = 3                                            # mock-ups are drawn at 3x
    scene_w, scene_h = 3 * SIZE, 4 * SIZE
    block_w = scene_w * mock + pad
    mock_h = scene_h * mock + label + pad
    width = max(len(states) * cell, 4 * block_w) + pad
    sheet = Image.new('RGB', (width, top_h + len(MATERIALS) * mock_h + pad), (40, 40, 44))
    draw = ImageDraw.Draw(sheet)
    for i, (name, im) in enumerate(states):
        for row, ground in enumerate((grass, dirt)):
            tile = ground.copy()
            tile.alpha_composite(im)
            x, y = pad + i * cell, pad + row * (SIZE * big + label)
            sheet.paste(tile.convert('RGB').resize((SIZE * big, SIZE * big), Image.NEAREST), (x, y))
            draw.text((x, y + SIZE * big + 1), '%s on %s' % (name, ('grass', 'dirt')[row]),
                      fill=(230, 230, 230))

    def ground_scene(ground):
        scene = Image.new('RGBA', (scene_w, scene_h))
        for ty in range(4):
            for tx in range(3):
                scene.paste(ground, (tx * SIZE, ty * SIZE))
        return scene

    for m, kind in enumerate(MATERIALS):
        fr, deck = by_name[kind + '_frame'], by_name[kind + '_platform']
        scenes = []
        bare = ground_scene(grass)                      # frames alone
        for tx in range(3):
            bare.alpha_composite(fr, (tx * SIZE, 2 * SIZE))
        scenes.append(('%s frames, row of 3' % kind, bare))
        ghost = ground_scene(dirt)                      # from the ground: ghost deck
        for tx in range(3):
            ghost.alpha_composite(fr, (tx * SIZE, 2 * SIZE))
        for tx in range(3):
            ghost.alpha_composite(faded(deck, 60), (tx * SIZE, 2 * SIZE))
        scenes.append(('ground view, deck ghost a60', ghost))
        above = ground_scene(grass)                     # from the storey above
        above = Image.alpha_composite(above, Image.new('RGBA', above.size, (0, 0, 0, 110)))
        for tx in range(3):
            above.alpha_composite(deck, (tx * SIZE, 2 * SIZE))
        above.alpha_composite(fr, (SIZE, 2 * SIZE))
        scenes.append(('upper view, next frame on deck', above))
        stack = ground_scene(grass)                     # lifted a wall height per storey
        for tx in range(3):
            for ty in range(0, 3):
                stack.paste(wall_tile(), (tx * SIZE, ty * SIZE))
        for tx in range(3):
            stack.alpha_composite(fr, (tx * SIZE, 2 * SIZE))
        for tx in range(3):
            stack.alpha_composite(deck, (tx * SIZE, SIZE))
        stack.alpha_composite(fr, (SIZE, SIZE))
        stack.alpha_composite(fr, (2 * SIZE, SIZE))
        stack.alpha_composite(deck, (SIZE, 0))
        stack.alpha_composite(deck, (2 * SIZE, 0))
        scenes.append(('stacked, deck lifted 32px', stack))
        for i, (title, scene) in enumerate(scenes):
            x, y = pad + i * block_w, top_h + m * mock_h
            sheet.paste(scene.convert('RGB').resize((scene_w * mock, scene_h * mock), Image.NEAREST), (x, y))
            draw.text((x, y + scene_h * mock + 1), title, fill=(230, 230, 230))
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
        print('scaffolding: %d states, %d problems' % (len(states), len(problems)))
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
