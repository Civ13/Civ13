"""Hand-placed art for the military bridges in icons/obj/military_bridges.dmi:
the floating pontoon bridge and the Bailey bridge decks (four directions
each) and their carried parts. Every pixel is placed by this script from a
fixed palette (Pillow only); no external or generated artwork.

The decks are seen from straight above and drawn once with the roadway
running north-south, then turned into each BYOND direction by trainkit.py,
so north and south run top to bottom and east and west left to right. They
tile along the roadway. Outside the deck the icon is clear, so the water
tile underneath shows at the sides of the pontoon deck (around the boat's
ends) and through the open webs of the Bailey trusses. The parts are plain
item icons seen from the front and a little above. Lit from the upper left.

    python3 tests/sprites/create_military_bridges.py [--check] [--preview PNG]

`--check` writes nothing and fails when the committed sheet differs from what
this script draws. `--preview <png>` writes an enlarged review sheet.
Released under Civ13 AGPL-3.0.
"""
import sys
from pathlib import Path
from PIL import Image

sys.path.insert(0, str(Path(__file__).resolve().parent))
from trainkit import Canvas, HEADING, directions, mix, noise, read_dmi, sheet_image, write_dmi  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
SHEET = ROOT / 'icons/obj/military_bridges.dmi'
SIZE = (32, 32)
COLS = 8

OUT = (30, 32, 30)
# light -> dark
OLIVE = [(150, 160, 128), (118, 130, 100), (88, 100, 78), (62, 72, 58), (42, 50, 42)]
STEEL = [(164, 170, 166), (132, 140, 136), (104, 112, 110), (78, 86, 86), (56, 62, 64)]
TIMBER = [(190, 148, 98), (164, 122, 76), (136, 98, 58), (104, 72, 42), (72, 48, 28)]
IRON = [(170, 176, 186), (112, 118, 128), (72, 76, 86)]
ROPE = [(204, 178, 126), (150, 122, 80)]
VOID = (26, 32, 30)
WATER = (62, 104, 132)


def world_lit(c, a, b):
    """Whether canonical point a is nearer the light (upper left) than b."""
    ax, ay = c.wpt(*a)
    bx, by = c.wpt(*b)
    return ax + ay < bx + by


def outline(c, col=OUT):
    edge = set()
    for (x, y) in c.px:
        for p in ((x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)):
            if p not in c.px:
                edge.add(p)
    for x, y in edge:
        c.wput(x, y, col)


def drop_shadow(c):
    solid = [p for p, v in c.px.items() if v[3] == 255]
    for (x, y) in solid:
        if (x + 1, y + 1) not in c.px:
            c.wput(x + 1, y + 1, (0, 0, 0), 80)


# --------------------------------------------------------------- decks --

def pontoon_deck(c):
    """Timber chesses and steel-shod kerbs across one pontoon; the boat lies
    across the roadway and its ends show at either side."""
    top_lit = world_lit(c, (16, 0), (16, 31))
    # the boat: an open steel hull, blunt at both ends
    for x in range(32):
        e = min(x, 31 - x)
        half = (3, 5, 6, 7, 7)[min(e, 4)]
        for y in range(16 - half, 16 + half):
            rim = y in (16 - half, 16 + half - 1) or e == 0
            if rim:
                col = OUT
            else:
                d = min(y - (16 - half), 16 + half - 1 - y, e)
                near_light = ((y < 16) == top_lit)
                if d == 1:
                    col = OLIVE[0] if near_light and y != 15 and y != 16 else OLIVE[2]
                    if e == 1:
                        col = OLIVE[0] if x < 16 else OLIVE[2]
                else:
                    col = OLIVE[3] if (x + y) % 4 else OLIVE[4]
            c.put(x, y, col)
    # thwart ribs in the open ends
    for x in (3, 29):
        c.rect(x, 11, x, 20, OLIVE[1])
    # the roadway: chesses laid across, four pixels each
    c.rect(5, 0, 26, 31, OUT)
    for y in range(32):
        k = y // 4
        first, last = k * 4, k * 4 + 3
        lit_row = first if top_lit else last
        seam_row = last if top_lit else first
        base = TIMBER[1 + int(noise(k, 5, 61) * 3) % 2]
        for x in range(8, 24):
            col = base
            if y == lit_row:
                col = mix(base, TIMBER[0], 0.55)
            elif y == seam_row:
                col = TIMBER[4]
            else:
                n = noise(x // 3 + k * 7, y, 62)
                if n < 0.14:
                    col = mix(base, TIMBER[3], 0.5)
                elif n > 0.93:
                    col = mix(base, TIMBER[0], 0.4)
            c.put(x, y, col)
    # worn wheel tracks
    for x in (11, 12, 19, 20):
        for y in range(32):
            if noise(x, y, 63) < 0.55 and (x, y) in c.px:
                X, Y = c.wpt(x, y)
                c.wput(X, Y, (40, 30, 20), 46)
    # kerbs (ribands) bolted down each side
    for xa in (6, 24):
        c.rect(xa, 0, xa, 31, OLIVE[0] if xa == 6 else OLIVE[1])
        c.rect(xa + 1, 0, xa + 1, 31, OLIVE[2] if xa == 6 else OLIVE[3])
        for y in range(1, 32, 8):
            c.put(xa, y, IRON[0])
            c.put(xa + 1, y + 1, OLIVE[4])
    # the kerb's shadow on the planks and the deck's on the boat
    c.shade(8, 0, 8, 31, 70)
    for y in range(10, 22):
        c.shade(27, y, 27, y, 90)


TRUSS = ('XXX', 'X.X', 'X.X', '.X.', '.X.', '.X.', 'X.X', 'X.X')


def bailey_deck(c):
    """Steel deck plates between two panel trusses that run with the road."""
    top_lit = world_lit(c, (16, 0), (16, 31))
    # trusses: outer chord, braced web (open between the braces), inner chord
    for x0, outer_first in ((0, True), (26, False)):
        cols = list(range(x0, x0 + 6))
        outer = cols[0] if outer_first else cols[-1]
        c.rect(outer, 0, outer, 31, OUT)
        body = cols[1:] if outer_first else cols[:-1]
        c.rect(body[0], 0, body[0], 31, OLIVE[0])
        c.rect(body[4], 0, body[4], 31, OLIVE[3])
        for y in range(32):
            row = TRUSS[y % 8]
            for i in range(3):
                x = body[1 + i]
                if row[i] == 'X':
                    post = y % 8 == 0
                    c.put(x, y, OLIVE[1] if post else (OLIVE[1] if i == 0 else OLIVE[2]))
                else:
                    c.put(x, y, VOID, 150)
            if y % 8 == 0:
                c.put(body[0], y, IRON[0])
                c.put(body[4], y, OLIVE[4])
    # deck plates: chequered steel, a seam every eight pixels
    for y in range(32):
        k = y // 8
        first, last = k * 8, k * 8 + 7
        lit_row = first if top_lit else last
        seam_row = last if top_lit else first
        for x in range(6, 26):
            col = STEEL[2]
            if y == lit_row:
                col = STEEL[0]
            elif y == seam_row:
                col = STEEL[4]
            elif (x + y * 2) % 4 == 0:
                col = STEEL[1]
            elif (x - y * 2) % 4 == 2:
                col = STEEL[3]
            if x in (15, 16) and y not in (lit_row, seam_row):
                col = STEEL[3] if x == 15 else STEEL[1]
            c.put(x, y, col)
        for x in (7, 14, 17, 24):
            if y == first + 3 or y == first + 4:
                c.put(x, y, STEEL[0] if (y == first + 3) == top_lit else STEEL[4])
    # worn tracks, and the left truss's shadow on the deck
    for x in (10, 11, 20, 21):
        for y in range(32):
            if noise(x, y, 71) < 0.5:
                X, Y = c.wpt(x, y)
                c.wput(X, Y, (30, 26, 22), 44)
    c.shade(6, 0, 7, 31, 70)
    c.shade(25, 0, 25, 31, 40)


# --------------------------------------------------------------- parts --

def panel(c, x0, y0, w, h):
    """One Bailey panel seen face on: chords, three posts, diamond bracing."""
    x1, y1 = x0 + w - 1, y0 + h - 1
    c.rect(x0, y0, x1, y1, VOID)
    mid = (x0 + x1) // 2
    cy = (y0 + y1) / 2
    for a, b in ((x0 + 1, mid), (mid + 1, x1 - 1)):
        m = (a + b) / 2
        for x in range(a, b + 1):
            t = abs(x - m) / ((b - a) / 2)
            dy = (1 - t) * (h / 2 - 2)
            c.put(x, int(round(cy - dy)), OLIVE[1])
            c.put(x, int(round(cy + dy)), OLIVE[2])
    c.rect(x0, y0, x1, y0, OLIVE[0])
    c.rect(x0, y0 + 1, x1, y0 + 1, OLIVE[1])
    c.rect(x0, y1 - 1, x1, y1 - 1, OLIVE[2])
    c.rect(x0, y1, x1, y1, OLIVE[3])
    for x in (x0, mid, x1 - 1):
        c.rect(x, y0 + 1, x, y1 - 1, OLIVE[1])
        c.rect(x + 1, y0 + 2, x + 1, y1 - 1, OLIVE[3])
    for x, y in ((x0, y0), (x1, y0), (x0, y1), (x1, y1)):
        c.put(x, y, IRON[0] if y == y0 else IRON[2])


def plate(c, x0, y0, w, h, skew=3):
    """A steel deck plate lying flat, seen from the front and above."""
    for i in range(h):
        y = y0 + i
        off = skew * (h - 1 - i) // max(1, h - 1)
        for x in range(x0 + off, x0 + off + w):
            col = STEEL[2]
            if i == 0:
                col = STEEL[0]
            elif (x + y * 2) % 4 == 0:
                col = STEEL[1]
            elif (x - y) % 5 == 0:
                col = STEEL[3]
            c.put(x, y, col)
    c.rect(x0, y0 + h, x0 + w - 1, y0 + h, STEEL[4])
    c.put(x0, y0 + h, STEEL[3])


def pontoon_section():
    c = Canvas(*SIZE)
    # the hull: square stern on the left, raked bow on the right
    for y in range(16, 28):
        i = y - 16
        right = 29 - (0, 0, 0, 1, 1, 2, 2, 3, 4, 5, 6, 8)[i]
        left = 2 + (1 if i > 9 else 0)
        for x in range(left, right + 1):
            if i == 0:
                col = OLIVE[0]
            elif i == 1:
                col = OLIVE[1]
            elif i >= 10:
                col = OLIVE[4]
            else:
                col = OLIVE[2] if i < 6 else OLIVE[3]
                if x > right - 2:
                    col = OLIVE[4]
                elif x < left + 2:
                    col = OLIVE[1]
            c.put(x, y, col)
    # the fold: a seam with two hinges, and a rubbing strake
    c.rect(15, 16, 15, 27, OLIVE[4])
    c.rect(16, 17, 16, 26, OLIVE[1])
    for y in (18, 23):
        c.rect(14, y, 17, y + 1, IRON[1])
        c.put(14, y, IRON[0])
    c.rect(3, 21, 25, 21, OLIVE[4])
    for x in (6, 10, 20, 24):
        c.put(x, 19, IRON[0])
    # deck boards stacked on top
    for k, (xa, xb, y) in enumerate(((5, 24, 13), (4, 22, 10), (7, 25, 7))):
        base = TIMBER[1 + k % 2]
        c.rect(xa, y, xb, y, mix(base, TIMBER[0], 0.6))
        c.rect(xa, y + 1, xb, y + 1, base)
        c.rect(xa, y + 2, xb, y + 2, TIMBER[3])
        c.rect(xb - 1, y, xb, y + 2, TIMBER[3])
        c.put(xb - 1, y + 1, TIMBER[0])
        for x in range(xa + 2, xb - 2, 5):
            c.put(x + k, y + 1, TIMBER[3])
    # lashing
    for x in (9, 20):
        c.rect(x, 7, x, 16, ROPE[0])
        for y in range(8, 17, 2):
            c.put(x, y, ROPE[1])
    outline(c)
    drop_shadow(c)
    return c.image()


def bailey_section():
    c = Canvas(*SIZE)
    panel(c, 3, 4, 26, 14)
    plate(c, 3, 21, 22, 6)
    outline(c)
    drop_shadow(c)
    return c.image()


def bailey_set():
    c = Canvas(*SIZE)
    # three panels standing one behind another, then the plates in front
    for k in (2, 1, 0):
        panel(c, 2 + k * 3, 8 - k * 3, 22, 13)
        if k:
            # keep the nearer panel readable: a dark gap before it
            c.rect(2 + (k - 1) * 3, 8 - (k - 1) * 3 - 1, 23 + (k - 1) * 3 + 1, 8 - (k - 1) * 3 - 1, OUT)
            c.rect(23 + (k - 1) * 3 + 1, 8 - (k - 1) * 3 - 1, 23 + (k - 1) * 3 + 1, 20 + (k - 1) * 3, OUT)
    plate(c, 6, 26, 21, 3, skew=2)
    plate(c, 4, 22, 21, 3, skew=2)
    outline(c)
    drop_shadow(c)
    return c.image()


def bridge_states():
    return {
        'pontoon_deck': directions(pontoon_deck, order=HEADING),
        'bailey_deck': directions(bailey_deck, order=HEADING),
        'pontoon_section': [pontoon_section()],
        'bailey_set': [bailey_set()],
        'bailey_section': [bailey_section()],
    }


def water(w, h):
    im = Image.new('RGBA', (w, h), WATER + (255,))
    for y in range(h):
        for x in range(w):
            n = noise(x // 3, y, 90)
            if n > 0.9:
                im.putpixel((x, y), mix(WATER, (150, 190, 210), 0.5) + (255,))
            elif n < 0.1:
                im.putpixel((x, y), mix(WATER, (30, 60, 90), 0.5) + (255,))
    return im


def write_preview(path, states):
    """Each deck as a three-tile span over water in both runs, then the parts."""
    scale = 5
    im = Image.new('RGBA', (8 + 4 * 104, 8 + 104 + 40), (96, 120, 84, 255))
    x = 8
    for name in ('pontoon_deck', 'bailey_deck'):
        for d, vertical in ((1, True), (2, False)):
            pane = water(96, 96)
            fr = states[name][d]
            for i in range(3):
                pane.alpha_composite(fr, (32, i * 32) if vertical else (i * 32, 32))
            im.paste(pane, (x, 8))
            x += 104
    x = 8
    for name in ('pontoon_section', 'bailey_set', 'bailey_section'):
        im.alpha_composite(states[name][0], (x, 112))
        x += 40
    for name in ('pontoon_deck', 'bailey_deck'):
        for fr in states[name]:
            im.alpha_composite(fr, (x, 112))
            x += 34
    im.resize((im.width * scale, im.height * scale), Image.NEAREST).save(path)


def main(argv):
    states = bridge_states()
    if '--check' in argv:
        ok = SHEET.exists()
        if ok:
            ok = Image.open(SHEET).convert('RGBA').tobytes() == sheet_image(states, size=SIZE, cols=COLS).tobytes()
            ok = ok and list(read_dmi(SHEET)) == list(states)
        print('military bridge sheet matches' if ok else 'military bridge sheet is out of date')
        return 0 if ok else 1
    write_dmi(SHEET, states, size=SIZE, cols=COLS)
    print('wrote %s (%d states)' % (SHEET.relative_to(ROOT), len(states)))
    if '--preview' in argv:
        write_preview(Path(argv[argv.index('--preview') + 1]), states)
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
