"""Pieces for the large planes, seven and nine sections across the wings with
a cabin three sections wide, appended to icons/obj/vehicles/lightplane.dmi.

Every pixel is placed by this script (Pillow only) from the colours already in
the light plane sheet; no external or generated artwork. The plane is drawn
whole, facing NORTH, one row of sections at a time, and cut into tiles: the
cabin row repeats, and the wing row meets either one or two engines a side.
The other facings are quarter turns, as in create_twin_plane.py, whose sheet
tools this uses.

Run it to append the big_* states. Every other state is read back afterwards
and must be pixel-identical or the script fails. Safe to run again.

    python3 tests/sprites/create_large_plane.py
        [--check]            verify the sheet on disk matches this script
        [--preview out.png]  both sizes assembled, outside, inside and running

Released under Civ13 AGPL-3.0.
"""
import sys
from pathlib import Path

from PIL import Image, ImageDraw

sys.path.insert(0, str(Path(__file__).resolve().parent))
from create_twin_plane import (  # noqa: E402
    BLADE, BLADE_TIP, BLUR, CLEAR, COWL, DECK, DISC, LINE, PANEL, PLANK, RED, RIM, SHEET, SHINE,
    SIZE, SKIN, SPAR, VENT, allowed_colours, assemble, h, mirror, read_sheet, same_states, turned,
    v, write_sheet)

PREFIX = 'big_'
GLASS = (62, 86, 104, 255)
GLINT = (120, 160, 186, 255)
BODY = 3 * SIZE     # the cabin is three sections across
LEFT, RIGHT = 5, BODY - 6   # its skin, in from the sections' edges


def body(edges, inside, closed=False):
    """A row of the cabin: edges(y) gives the skin's left and right column.
    A closed row starts with an outline across its front."""
    im = Image.new('RGBA', (BODY, SIZE), CLEAR)
    edge, fill = (RIM, DECK) if inside else (LINE, SKIN)
    was = None
    for y in range(SIZE):
        span = edges(y)
        if not span:
            was = None
            continue
        x0, x1 = span
        h(im, y, x0, x1, fill)
        if not inside:
            # The round of the hull: darker down each side, a lit spine.
            shade = min(4, (x1 - x0) // 8)
            h(im, y, x0, x0 + shade, PANEL)
            h(im, y, x1 - shade, x1, PANEL)
            h(im, y, x1 - 1, x1, SPAR)
        out = max(1, abs(x0 - was[0])) if was else (x1 - x0 if closed else 1)
        h(im, y, x0, min(x1, x0 + out - 1), edge)
        h(im, y, max(x0, x1 - out + 1), x1, edge)
        was = span
    if inside:
        for y in range(5, SIZE, 6):
            if edges(y):
                x0, x1 = edges(y)
                h(im, y, x0 + 1, x1 - 1, PLANK)
    return im


def spine(im, y0=0, y1=SIZE - 1):
    v(im, 47, y0, y1, SHINE)
    v(im, 48, y0, y1, SHINE)


def windows(im, rows, inside):
    for y in rows:
        for x in (LEFT + 1, RIGHT - 3):
            for dy in range(4):
                h(im, y + dy, x, x + 2, GLASS)
            h(im, y, x, x + 2, RIM if inside else LINE)
            im.putpixel((x + 1, y + 2), GLINT)


def straight(y):
    return LEFT, RIGHT


def nose_edges(y):
    """A round nose, widening back to the cockpit."""
    t = (y + 1) / SIZE
    half = 13 + 29 * (1 - (1 - t) ** 2.1) ** 0.72
    return round(47.5 - half), round(47.5 + half)


def nose_row(inside):
    im = body(lambda y: nose_edges(y) if y >= 2 else None, inside, closed=True)
    # The glazed tip where the bomb aimer lies.
    for y in range(3, 14):
        x0, x1 = nose_edges(y)
        inset = 5
        h(im, y, x0 + inset, x1 - inset, GLASS)
        if y in (3, 8, 13):
            h(im, y, x0 + inset, x1 - inset, RIM if inside else LINE)
    for x in (38, 47, 57):
        v(im, x, 3, 13, RIM if inside else LINE)
    h(im, 5, 40, 44, GLINT)
    h(im, 5, 50, 54, GLINT)
    if not inside:
        spine(im, 16)
        h(im, 24, nose_edges(24)[0] + 1, nose_edges(24)[1] - 1, PANEL)
    return im


def cockpit_row(inside):
    im = body(lambda y: (min(LEFT + 1, LEFT + max(0, 1 - y)), max(RIGHT - 1, RIGHT)), inside)
    # The windscreen across the flight deck, and a pane down each side.
    for y in range(3, 11):
        slant = (10 - y) // 2
        h(im, y, 15 + slant, 80 - slant, GLASS)
    edge = RIM if inside else LINE
    h(im, 2, 19, 76, edge)
    h(im, 11, 14, 81, edge)
    for x in (30, 47, 48, 65):
        v(im, x, 3, 10, edge)
    for x0, x1 in ((21, 28), (33, 44), (51, 62), (68, 74)):
        h(im, 5, x0, x1, GLINT)
    for x in (LEFT + 2, RIGHT - 5):
        for y in range(6, 14):
            h(im, y, x, x + 3, GLASS)
    if not inside:
        spine(im, 14)
        h(im, 27, LEFT + 1, RIGHT - 1, PANEL)
    return im


def cabin_row(inside):
    im = body(straight, inside)
    windows(im, (4, 20), inside)
    if not inside:
        spine(im)
        h(im, 13, LEFT + 1, RIGHT - 1, PANEL)
        # The crew door on the right (the cabin's door is that section's side).
        for y in (15, 29):
            h(im, y, RIGHT - 9, RIGHT - 1, SPAR)
        v(im, RIGHT - 9, 15, 29, SPAR)
        im.putpixel((RIGHT - 7, 22), LINE)
    return im


CHORD = (1, 29)     # the wing's leading and trailing edge at the root


def wing_column(im, x, lead, trail, seam=False):
    v(im, x, 0, SIZE - 1, CLEAR)
    v(im, x, lead + 1, trail - 1, SKIN)
    im.putpixel((x, lead), LINE)
    im.putpixel((x, lead + 4), SPAR)
    im.putpixel((x, trail - 2), SHINE)
    im.putpixel((x, trail), LINE)
    if seam:
        v(im, x, lead + 1, trail - 1, PANEL)


def root_row(inside):
    """The wing's middle, carried over the cabin."""
    im = body(straight, inside)
    lead, trail = CHORD
    for x in list(range(0, LEFT)) + list(range(RIGHT + 1, BODY)):
        wing_column(im, x, lead, trail)
    if inside:
        windows(im, (12,), inside)
        return im
    for x in range(LEFT, RIGHT + 1):
        wing_column(im, x, lead, trail, seam=x in (LEFT, 26, 69, RIGHT))
    for x in range(LEFT, RIGHT + 1):    # the hull ahead of and behind it
        im.putpixel((x, 0), SKIN)
        for y in (30, 31):
            im.putpixel((x, y), SKIN)
    for y in (0, 30, 31):
        im.putpixel((LEFT, y), LINE)
        im.putpixel((RIGHT, y), LINE)
    h(im, 20, 27, 68, PANEL)
    return im


def aft_edges(y):
    """The cabin narrowing to the tail."""
    pull = round(16 * ((y + 1) / SIZE) ** 1.5)
    return LEFT + pull, RIGHT - pull


def aft_row(inside):
    im = body(aft_edges, inside)
    if not inside:
        spine(im)
        h(im, 8, aft_edges(8)[0] + 1, aft_edges(8)[1] - 1, PANEL)
        h(im, 24, aft_edges(24)[0] + 1, aft_edges(24)[1] - 1, PANEL)
    return im


def tail_edges(y):
    pull = 16 + round(22 * ((y + 1) / 30))
    return (LEFT + pull, RIGHT - pull) if y < 30 else None


TAILPLANE = (6, 22)


def tail_row(inside):
    im = body(tail_edges, inside)
    edge, fill = (RIM, PLANK) if inside else (LINE, SKIN)
    y0, y1 = TAILPLANE
    for y in range(y0, y1 + 1):
        x0, x1 = tail_edges(y)
        for a, b in ((0, x0), (x1, BODY - 1)):
            h(im, y, a, b, edge if y in (y0, y1) else fill)
    if not inside:
        for x in (16, 79):
            v(im, x, y0 + 1, y1 - 1, PANEL)
        h(im, y1 - 5, 0, tail_edges(y1 - 5)[0] - 2, PANEL)
        h(im, y1 - 5, tail_edges(y1 - 5)[1] + 2, BODY - 1, PANEL)
        # The fin.
        for x in (46, 47, 48, 49):
            v(im, x, 0 if x in (47, 48) else 6, 26, LINE)
            v(im, x, 24, 29, RED)
    return im


def tailplane_tile(tip, inside):
    """The tailplane outside the tail's own sections, left side."""
    im = Image.new('RGBA', (SIZE, SIZE), CLEAR)
    edge, fill = (RIM, PLANK) if inside else (LINE, SKIN)
    y0, y1 = TAILPLANE
    for x in range(5 if tip else 0, SIZE):
        pull = max(0, (22 - x) // 4) if tip else 0
        a, b = y0 + pull, y1 - pull // 2
        v(im, x, a, b, fill)
        im.putpixel((x, a), edge)
        im.putpixel((x, b), edge)
        if not inside:
            im.putpixel((x, y1 - 5), PANEL)
    if tip:
        for x in (5, 6, 7):
            for y in range(SIZE):
                if im.getpixel((x, y))[3]:
                    im.putpixel((x, y), edge if inside else RED)
        v(im, 5, y0 + 4, y1 - 2, edge)
    elif not inside:
        v(im, 14, y0 + 1, y1 - 1, PANEL)
    return im


# An engine in the middle of its section, so either wing takes the same one.
def cowl(y):
    half = 7 if y >= 14 else (6 if y >= 10 else 4)
    return 16 - half, 15 + half


def engine_tile(inside):
    im = Image.new('RGBA', (SIZE, SIZE), CLEAR)
    edge = RIM if inside else LINE
    for y in range(8, SIZE):
        x0, x1 = cowl(y)
        h(im, y, x0, x1, COWL)
        im.putpixel((x0, y), edge)
        im.putpixel((x1, y), edge)
    h(im, 8, 12, 19, edge)
    h(im, 10, 13, 18, VENT)
    for y in (18, 21, 24):
        h(im, y, 12, 19, VENT)
    if not inside:
        v(im, 15, 12, 31, PANEL)
    return im


def nacelle_edges(y):
    if y < 22:
        return 9, 22
    return 9 + (y - 21) // 2, 22 - (y - 21) // 2


def nacelle_tile(inside):
    im = Image.new('RGBA', (SIZE, SIZE), CLEAR)
    lead, trail = CHORD
    for x in range(SIZE):
        wing_column(im, x, lead, trail, seam=x in (3, 28))
    edge = RIM if inside else LINE
    for y in range(SIZE):
        x0, x1 = nacelle_edges(y)
        h(im, y, x0, x1, COWL if y < 6 else (DECK if inside else SKIN))
        im.putpixel((x0, y), edge)
        im.putpixel((x1, y), edge)
    h(im, 6, 9, 22, edge)
    if inside:
        for y in (12, 18, 24):
            x0, x1 = nacelle_edges(y)
            h(im, y, x0 + 1, x1 - 1, PLANK)
    else:
        h(im, 2, 12, 19, VENT)
        v(im, 15, 8, 28, SHINE)
        v(im, 16, 8, 28, SHINE)
    return im


def wing_tip_tile():
    im = Image.new('RGBA', (SIZE, SIZE), CLEAR)
    for x in range(2, SIZE):
        out = SIZE - 1 - x
        lead = CHORD[0] + out // 6 + (max(0, 5 - x) * 2)
        trail = CHORD[1] - out // 4 - (max(0, 5 - x))
        wing_column(im, x, lead, trail, seam=x in (12, 24))
        if x < 6:
            v(im, x, lead + 1, trail - 1, RED)
    v(im, 2, 14, 18, LINE)
    # The aileron.
    h(im, 17, 8, SIZE - 1, PANEL)
    return im


PROP_ROW = 11
PROP = (1, 30)
HUB = (15, 16)


def prop_tile():
    im = Image.new('RGBA', (SIZE, SIZE), CLEAR)
    for y in (PROP_ROW, PROP_ROW + 1):
        h(im, y, PROP[0], PROP[1], BLADE)
        h(im, y, PROP[0], PROP[0] + 2, BLADE_TIP)
        h(im, y, PROP[1] - 2, PROP[1], BLADE_TIP)
    h(im, PROP_ROW - 1, HUB[0], HUB[1], BLADE)
    h(im, PROP_ROW + 2, HUB[0], HUB[1], BLADE)
    return im


def prop_spin_tile(frame):
    im = Image.new('RGBA', (SIZE, SIZE), CLEAR)
    y = PROP_ROW + 1
    for dy, inset in ((-3, 7), (-2, 3), (-1, 1), (0, 0), (1, 1), (2, 3), (3, 7)):
        h(im, y + dy, PROP[0] + inset, PROP[1] - inset, DISC)
    h(im, y, PROP[0], PROP[0] + 1, BLADE_TIP)
    h(im, y, PROP[1] - 1, PROP[1], BLADE_TIP)
    lead, trail = (y - 1, y + 1) if frame == 0 else (y + 1, y - 1)
    h(im, lead, PROP[0] + 1, PROP[0] + 8, BLUR)
    h(im, trail, PROP[1] - 8, PROP[1] - 1, BLUR)
    for dy in (0, 1):
        h(im, y + dy, HUB[0], HUB[1], BLADE)
    return im


def build():
    """The big_* states."""
    tiles = {}
    rows = {'nose': nose_row, 'cockpit': cockpit_row, 'cabin': cabin_row, 'root': root_row,
            'aft': aft_row, 'tail': tail_row}
    for name, draw in rows.items():
        for inside, end in ((False, ''), (True, '_floor')):
            im = draw(inside)
            for col, side in enumerate(('left', 'center', 'right')):
                tiles['big_%s_%s%s' % (name, side, end)] = im.crop((col * SIZE, 0, (col + 1) * SIZE, SIZE))
    for side, back in (('left', lambda im: im), ('right', mirror)):
        for inside, end in ((False, ''), (True, '_floor')):
            tiles['big_tailplane_%s%s' % (side, end)] = back(tailplane_tile(False, inside))
            tiles['big_tailplane_tip_%s%s' % (side, end)] = back(tailplane_tile(True, inside))
        tiles['big_wing_tip_' + side] = back(wing_tip_tile())
    for inside, end in ((False, ''), (True, '_floor')):
        tiles['big_engine' + end] = engine_tile(inside)
        tiles['big_nacelle' + end] = nacelle_tile(inside)
    states = [(name, [turned(im)], None) for name, im in tiles.items()]
    states.append(('big_prop', [turned(prop_tile())], None))
    states.append(('big_prop_spin', [turned(prop_spin_tile(f)) for f in (0, 1)], '1,1'))
    return states


def plan(span, length):
    """The sections of a plane facing north, as aircraft_large_section_type()."""
    centre = span // 2
    wing = 2 if length < 8 else 3
    engines = (1, 5) if span == 7 else (1, 2, 6, 7)
    rows = []
    for r in range(length):
        kind = {0: 'nose', 1: 'cockpit', wing: 'root', length - 2: 'aft', length - 1: 'tail'}.get(r, 'cabin')
        row = [('twin_open', False, None)] * span
        for off, side in ((-1, 'left'), (0, 'center'), (1, 'right')):
            row[centre + off] = ('big_%s_%s' % (kind, side), True, None)
        if r == wing - 1:
            for c in engines:
                row[c] = ('big_engine', True, 'big_prop')
        if r == wing:
            for c in engines:
                row[c] = ('big_nacelle', True, None)
            row[0] = ('big_wing_tip_left', False, None)
            row[-1] = ('big_wing_tip_right', False, None)
        if r == length - 1:
            reach = 2 if span == 7 else 3
            for off in range(2, reach + 1):
                tip = '_tip' if off == reach else ''
                row[centre - off] = ('big_tailplane%s_left' % tip, True, None)
                row[centre + off] = ('big_tailplane%s_right' % tip, True, None)
        rows.append(row)
    return rows


def preview(path, states):
    cells = {name: frames for name, frames, _ in states}
    # big_prop spins as big_prop_spin; assemble() looks for the light plane's name.
    views = ((1, False, False), (1, True, False), (2, False, True))
    sheet = Image.new('RGBA', (3 * 300, 2 * 300), (86, 124, 78, 255))
    for j, (span, length) in enumerate(((7, 8), (9, 9))):
        for i, (d, inside, running) in enumerate(views):
            im = assemble(cells, plan(span, length), d, inside, running)
            sheet.alpha_composite(im, (i * 300 + 6, j * 300 + 6))
    sheet = sheet.resize((sheet.width * 2, sheet.height * 2), Image.NEAREST)
    ImageDraw.Draw(sheet).text((8, 8), '7x8 above, 9x9 below: outside, inside, engines running facing east', fill=(255, 255, 255, 255))
    Path(path).parent.mkdir(parents=True, exist_ok=True)
    sheet.save(path)


def main(argv):
    on_disk = read_sheet(SHEET)
    original = [s for s in on_disk if not s[0].startswith(PREFIX)]
    new = build()
    palette = allowed_colours(original)
    for name, frames, _ in new:
        for row in frames:
            for im in row:
                stray = set(im.getdata()) - palette
                if stray:
                    sys.exit('FAIL: %s uses colours outside the sheet: %s' % (name, sorted(stray)))
    # Ahead of the jet_* and twin_* states, so those scripts' --check keeps passing.
    cut = next(i for i, s in enumerate(original) if s[0].startswith(('jet_', 'twin_')))
    states = original[:cut] + new + original[cut:]
    if '--check' in argv:
        if not same_states(on_disk, states):
            sys.exit('FAIL: %s does not match this script; run it without --check' % SHEET)
        print('PASS: %s matches (%d other states, %d large plane states)' % (SHEET.name, len(original), len(new)))
    else:
        write_sheet(SHEET, states)
        back = read_sheet(SHEET)
        if not same_states(back, states):
            sys.exit('FAIL: the sheet did not read back as written')
        print('PASS: %d other states pixel-identical, %d large plane states written' % (len(original), len(new)))
    if '--preview' in argv:
        preview(argv[argv.index('--preview') + 1], states)


if __name__ == '__main__':
    main(sys.argv[1:])
