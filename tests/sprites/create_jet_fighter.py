"""Hand-placed pieces for a 1943 jet fighter on the twin-engine plane's layout
(five sections across the wings, four long), added to
icons/obj/vehicles/lightplane.dmi.

Every pixel is placed by this script (Pillow only) from the colours already in
the light plane sheet; no external or generated artwork. Only the two engine
tiles and the two wing tiles behind them are new: a slim turbojet nacelle slung
at the wing, with a round air intake at its front and an exhaust nozzle at its
back, in place of the twin plane's cowling and propeller. Everything else of
the fighter reuses the twin_* and light plane states. All art is drawn facing
NORTH; the other three facings are quarter turns, as the existing states are.

Run it to add the jet_* states. They are written between the light plane's
states and the twin_* ones, so create_twin_plane.py --check keeps passing.
Every other state is read back afterwards and must be pixel-identical or the
script fails. It is safe to run again: the jet_* states are dropped and redrawn.

    python3 tests/sprites/create_jet_fighter.py
        [--check]            verify the sheet on disk matches this script
        [--preview out.png]  assembled fighter at 4x: outside, inside, running

Released under Civ13 AGPL-3.0.
"""
import sys
from pathlib import Path
from PIL import Image, ImageDraw

sys.path.insert(0, str(Path(__file__).resolve().parent))
from create_twin_plane import (  # noqa: E402  (sheet io and the shared wing)
    SHEET, SIZE, DIRS, CLEAR, SKIN, LINE, PANEL, SHINE, COWL, VENT, RED, DECK, PLANK, RIM,
    BLADE_TIP, TWIN, read_sheet, write_sheet, same_states, turned, mirror, h, v, wing_column,
    assemble)

PREFIX = 'jet_'
TWIN_PREFIX = 'twin_'

# Colours already in the sheet, besides the ones the twin plane names.
DARK = (34, 34, 36, 255)        # the light plane's tyre: intake and nozzle bore


def faint(colour, alpha):
    """A sheet colour, see-through (as the spinning propeller's blur is)."""
    return colour[:3] + (alpha,)


# The nacelle outline, tile by tile: {row: (left edge, right edge)}. It is 10
# wide, two narrower than the twin plane's, starts 21 rows ahead of the wing
# row and ends 6 rows behind the wing's trailing edge.
INTAKE_TOP = 11
NACELLE_FRONT = {11: (10, 15), 12: (9, 16)}
NACELLE_FRONT.update({y: (8, 17) for y in range(13, 32)})
NACELLE_BACK = {y: (8, 17) for y in range(0, 18)}
NACELLE_BACK.update({18: (8, 17), 19: (8, 17), 20: (9, 16), 21: (9, 16), 22: (10, 15),
                     23: (10, 15), 24: (10, 15), 25: (11, 14)})
NOZZLE = 20     # row of the wing tile where the tail pipe starts
# The intake's bore: {row: (left, right)}, a round hole seen a little from ahead.
BORE = {12: (11, 14), 13: (10, 15), 14: (10, 15), 15: (11, 14)}


def engine_tile(nose, inside):
    """Row 1, beside the nose: the turbojet's front half, ahead of the wing.
    From the light plane's nose corner, without its fixed wheel."""
    im = nose.copy()
    for y in range(18, 25):
        h(im, y, 21, 23, CLEAR)
    h(im, 21, 24, 31, CLEAR)
    edge = RIM if inside else LINE
    for y, (x0, x1) in NACELLE_FRONT.items():
        h(im, y, x0, x1, COWL if inside or y < 18 else SKIN)
        im.putpixel((x0, y), edge)
        im.putpixel((x1, y), edge)
    h(im, INTAKE_TOP, 10, 15, edge)
    # The intake: a bright lip round a dark bore.
    if not inside:
        h(im, 12, 10, 15, SHINE)
        im.putpixel((9, 13), SHINE)
        im.putpixel((16, 13), SHINE)
    for y, (x0, x1) in BORE.items():
        h(im, y, x0, x1, DARK)
    if inside:
        for y in (20, 25, 30):
            h(im, y, 10, 15, VENT)
    else:
        h(im, 17, 9, 16, VENT)          # the intake ring's joint
        v(im, 12, 18, 31, SHINE)
        v(im, 13, 18, 31, SHINE)
        h(im, 25, 9, 16, PANEL)         # an access panel seam
        im.putpixel((10, 21), VENT)     # cowling latches
        im.putpixel((15, 21), VENT)
    return im


def nacelle_tile(wing, inside):
    """Row 2, beside the cockpit: the wing carried straight through, exactly
    as the twin plane has it, with the turbojet's rear and its nozzle over it.
    Columns 26-31 keep the light plane's fuselage side."""
    im = wing.copy()
    for x in range(0, 26):
        wing_column(im, x, seam=x in (6, 19))
    im.putpixel((25, 5), SKIN)
    edge = RIM if inside else LINE
    for y, (x0, x1) in NACELLE_BACK.items():
        if y >= NOZZLE:
            fill = COWL
        else:
            fill = DECK if inside else SKIN
        h(im, y, x0, x1, fill)
        im.putpixel((x0, y), edge)
        im.putpixel((x1, y), edge)
    h(im, 25, 11, 14, edge)
    # The tail pipe: a dark bore at the very back.
    h(im, 22, 11, 14, VENT)
    h(im, 23, 11, 14, DARK)
    h(im, 24, 11, 14, DARK)
    if inside:
        # An open bay in the wing for the fuel tank, planked like the deck.
        for y in (3, 9, 15):
            h(im, y, 9, 16, PLANK)
        h(im, NOZZLE - 1, 9, 16, RIM)
    else:
        v(im, 12, 0, 19, SHINE)
        v(im, 13, 0, 19, SHINE)
        h(im, 2, 9, 16, PANEL)          # where the wing's leading edge crosses
        h(im, NOZZLE, 10, 15, VENT)     # the nozzle ring's joint
    return im


def intake_tile():
    """The engine stopped: the starter's bullet fairing in the intake's bore."""
    im = Image.new('RGBA', (SIZE, SIZE), CLEAR)
    h(im, 13, 12, 13, PANEL)
    h(im, 14, 12, 13, VENT)
    return im


def burn_tile(frame):
    """The engine running: the compressor turning in the bore, and the air
    ahead of the lip drawn in."""
    im = Image.new('RGBA', (SIZE, SIZE), CLEAR)
    h(im, 13, 12, 13, SHINE)
    h(im, 14, 12, 13, PANEL)
    blur = faint(PANEL, 150)
    if frame == 0:
        for x, y in ((10, 13), (11, 14), (14, 13), (15, 14), (11, 12), (14, 15)):
            im.putpixel((x, y), blur)
    else:
        for x, y in ((10, 14), (11, 13), (14, 14), (15, 13), (14, 12), (11, 15)):
            im.putpixel((x, y), blur)
    # Indrawn air: two faint streaks that step toward the intake.
    streak = faint(SHINE, 90)
    for x in ((11, 14) if frame == 0 else (12, 13)):
        y0 = 6 if frame == 0 else 8
        v(im, x, y0, y0 + 1, streak)
    return im


def exhaust_tile(frame):
    """Optional, for the wing tile behind the engine: the jet of hot gas from
    the nozzle, down to the tile's back edge."""
    im = Image.new('RGBA', (SIZE, SIZE), CLEAR)
    h(im, 24, 11, 14, faint(BLADE_TIP, 230))        # the glow inside the pipe
    h(im, 26, 11, 14, faint(BLADE_TIP, 200))
    h(im, 27, 11, 14, faint(BLADE_TIP, 150))
    h(im, 28, 12, 13, faint(BLADE_TIP, 150))
    red = faint(RED, 150)
    if frame == 0:
        im.putpixel((11, 28), red)
        im.putpixel((14, 28), red)
        h(im, 29, 12, 13, red)
        h(im, 30, 12, 13, faint(RED, 90))
    else:
        im.putpixel((11, 28), faint(RED, 90))
        im.putpixel((14, 28), faint(RED, 90))
        h(im, 29, 12, 13, faint(BLADE_TIP, 110))
        h(im, 30, 12, 13, red)
        h(im, 31, 12, 13, faint(RED, 90))
    return im


# -------------------------------------------------------------------- states

def build(original):
    """The jet_* states, from the light plane's own north-facing tiles."""
    north = {name: frames[0][1] for name, frames, _ in original}
    tiles = {}
    overlays = []
    for side, src, back in (('left', lambda n: north[n], lambda im: im),
                            ('right', lambda n: mirror(north[n]), mirror)):
        tiles['jet_engine_' + side] = back(engine_tile(src('nose_' + side), False))
        tiles['jet_engine_%s_floor' % side] = back(engine_tile(src('nose_%s_floor' % side), True))
        tiles['jet_nacelle_' + side] = back(nacelle_tile(src('wing_' + side), False))
        tiles['jet_nacelle_%s_floor' % side] = back(nacelle_tile(src('wing_%s_floor' % side), True))
        overlays.append(('jet_intake_' + side, [turned(back(intake_tile()))], None))
        overlays.append(('jet_burn_' + side, [turned(back(burn_tile(f))) for f in (0, 1)], '1,1'))
        overlays.append(('jet_exhaust_' + side, [turned(back(exhaust_tile(f))) for f in (0, 1)], '1,1'))
    return [(name, [turned(im)], None) for name, im in tiles.items()] + overlays


def placed(original, new):
    """The whole sheet: the jet states go ahead of the twin_* ones."""
    at = next((i for i, s in enumerate(original) if s[0].startswith(TWIN_PREFIX)), len(original))
    return original[:at] + new + original[at:]


def allowed_colours(original):
    """Opaque colours of the sheet, and any of them see-through."""
    return {px[:3] for _, frames, _ in original for row in frames for im in row
            for px in set(im.getdata()) if px[3] == 255}


# -------------------------------------------------------------------- layout

# The fighter facing north: columns from its own left, rows from the nose.
# (state, roofed, overlay while stopped). The running overlay swaps jet_intake_
# for jet_burn_; the optional jet_exhaust_* goes on the nacelle tile behind.
JET = [[tuple(t[:3]) for t in row] for row in TWIN]
for _c, _side in ((1, 'left'), (3, 'right')):
    JET[0][_c] = ('jet_engine_' + _side, True, 'jet_intake_' + _side)
    JET[1][_c] = ('jet_nacelle_' + _side, True, None)
EXHAUST = {(1, 1): 'jet_exhaust_left', (1, 3): 'jet_exhaust_right'}


def assemble_jet(cells, d, inside, running):
    plan = [[(s, r, o.replace('intake', 'burn') if o and running else o) for s, r, o in row]
            for row in JET]
    out = assemble(cells, plan, d, inside, False)
    if running:
        rows, cols = len(JET), len(JET[0])
        for (r, c), state in EXHAUST.items():
            x, y = ((cols - 1 - c, rows - 1 - r), (c, r), (rows - 1 - r, c), (r, cols - 1 - c))[d]
            out.alpha_composite(cells[state][0][d], (x * SIZE, y * SIZE))
    return out


def preview(path, states):
    cells = {name: frames for name, frames, _ in states}
    views = (('jet, outside, engines off', 'jet', False, False),
             ('jet, inside (deck states), engines off', 'jet', True, False),
             ('jet, outside, running (jet_burn + jet_exhaust)', 'jet', False, True),
             ('twin-engine plane, for comparison', 'twin', False, False))
    scale, pad, label = 4, 10, 5
    block = 5 * SIZE + 2 * pad
    sheet = Image.new('RGBA', (4 * block, len(views) * block), (86, 124, 78, 255))
    for j, (_, kind, inside, running) in enumerate(views):
        for d in range(4):
            if kind == 'jet':
                plane = assemble_jet(cells, d, inside, running)
            else:
                plane = assemble(cells, TWIN, d, inside, running)
            sheet.alpha_composite(plane, (d * block + pad, j * block + pad))
    sheet = sheet.resize((sheet.width * scale, sheet.height * scale), Image.NEAREST)
    draw = ImageDraw.Draw(sheet)
    names = {'S': 'SOUTH', 'N': 'NORTH', 'E': 'EAST', 'W': 'WEST'}
    for j, (title, _, _, _) in enumerate(views):
        for d in range(4):
            draw.text((d * block * scale + 8, (j + 1) * block * scale - 12 - label),
                      'facing %s - %s' % (names[DIRS[d]], title), fill=(255, 255, 255, 255))
    Path(path).parent.mkdir(parents=True, exist_ok=True)
    sheet.save(path)


# ---------------------------------------------------------------------- main

def main(argv):
    on_disk = read_sheet(SHEET)
    original = [s for s in on_disk if not s[0].startswith(PREFIX)]
    new = build(original)
    palette = allowed_colours(original)
    for name, frames, _ in new:
        if len(frames[0]) != 4:
            sys.exit('FAIL: %s does not have four directions' % name)
        for row in frames:
            for im in row:
                stray = {px for px in set(im.getdata()) if px[3] and px[:3] not in palette}
                if stray:
                    sys.exit('FAIL: %s uses colours outside the sheet: %s' % (name, sorted(stray)))
    states = placed(original, new)
    if '--check' in argv:
        if not same_states(on_disk, states):
            sys.exit('FAIL: %s does not match this script; run it without --check' % SHEET)
        print('PASS: %s matches (%d other states, %d jet states)' % (SHEET.name, len(original), len(new)))
    else:
        write_sheet(SHEET, states)
        back = read_sheet(SHEET)
        if not same_states([s for s in back if not s[0].startswith(PREFIX)], original):
            sys.exit('FAIL: an existing state changed')
        if not same_states(back, states):
            sys.exit('FAIL: the sheet did not read back as written')
        print('PASS: %d existing states pixel-identical, %d jet states written: %s'
              % (len(original), len(new), ', '.join(n for n, _, _ in new)))
    if '--preview' in argv:
        preview(argv[argv.index('--preview') + 1], states)


if __name__ == '__main__':
    main(sys.argv[1:])
