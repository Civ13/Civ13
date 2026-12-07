#!/usr/bin/env python3
"""Draw the magboots (/obj/item/clothing/shoes/magboots): mag-pulse off and on.

The item's icon_state is "magboots0" (pulse off) or "magboots1" (pulse on) and
the game reads that one name from four sheets, so the states are appended to
each of them:

  icons/obj/clothing/shoes.dmi      1 dir   the loose item and the inventory slot
  icons/mob/feet.dmi                4 dirs  worn (update_inv_shoes: every body
                                            build's shoes_icon is this sheet)
  icons/mob/items/lefthand.dmi      4 dirs  held in the left hand
  icons/mob/items/righthand.dmi     4 dirs  held in the right hand

They are dull grey-blue magnetic overshoes: an open cuff, a steel clamp strap,
a steel sole plate and a chunky lugged sole, in the console greys of
create_orbit_drift_icons.py. Along the sole plate runs a lens strip that is
dark when the pulse is off and a faint cyan when it is on. They are overshoes,
so the worn sprite stands one pixel taller than the jackboots it goes over and
its sole juts one pixel further at the toe.

Every other state of the four sheets is copied through untouched: the pixels
of the old cells and the old description text (names, order, dirs, frames,
delays, hotspots) stay as they are, the new states are added at the end and
the sheet only grows by whole rows. `--check` verifies that as well.

Plain scripted pixel work from character grids, no image generation, nothing
random, so a rerun writes the same pixels.

  python3 tests/sprites/create_magboots_icons.py                  write the sheets
  python3 tests/sprites/create_magboots_icons.py --check          verify the committed sheets
  python3 tests/sprites/create_magboots_icons.py --preview <png>  also write a review sheet
"""
import re
import sys
from pathlib import Path
from PIL import Image, ImageDraw, PngImagePlugin

ROOT = Path(__file__).resolve().parents[2]
ITEM_SHEET = ROOT / 'icons/obj/clothing/shoes.dmi'
WORN_SHEET = ROOT / 'icons/mob/feet.dmi'
LEFT_SHEET = ROOT / 'icons/mob/items/lefthand.dmi'
RIGHT_SHEET = ROOT / 'icons/mob/items/righthand.dmi'
BODY_SHEET = ROOT / 'icons/mob/human_races/r_human.dmi'
CELL = 32
STATES = ('magboots0', 'magboots1')

# console greys of create_orbit_drift_icons.py, plus two grey-blues between them
PALETTE = {
    'k': (27, 22, 31),      # INK outline, sole
    'n': (47, 47, 60),      # NAVY shade
    's': (73, 77, 95),      # SLATE body in shadow
    'b': (100, 110, 132),   # grey-blue body
    'h': (146, 156, 176),   # grey-blue highlight, cuff rim
    't': (129, 128, 126),   # STEEL strap and sole plate
    'p': (169, 168, 160),   # PALE buckle
}
# the lens strip: (pulse off, pulse on); 'o' and 'O' are the spill of light
LENS = {
    'g': ((30, 44, 66, 255), (84, 176, 216, 255)),
    'G': ((40, 58, 84, 255), (176, 232, 250, 255)),
    'o': ((0, 0, 0, 0), (96, 200, 236, 110)),
    'O': ((0, 0, 0, 0), (96, 200, 236, 50)),
}

# The loose pair, toes to the left like the other boots of shoes.dmi (rows 10-23).
ITEM = (10, [
    '.........kkkkkkkkkkk............',
    '........khhhhhkhhhhhk...........',
    '........kbbbsnkbbbsnk...........',
    '........kbbbsnkbbbsnk...........',
    '........kttpttkttpttk...........',
    '........kbbbsnkbbbsnk...........',
    '........kbbbsnkbbbsnk...........',
    '.....khhhhkhhhhhsssnk...........',
    '....kbbbskbbbbbsssnnk...........',
    '...kbbsssktbssssssnnk...........',
    '...ktgGgtktgGGGGGgtnk...........',
    '...knnnnnknnnnnnnnnnk...........',
    '...kkkokkokkkokkkokkk...........',
    '....OOOO..OOOOOOOOO.............',
])

# Worn, rows 26-31 of the cell. Columns are the cell's own.
WORN_SOUTH = (26, [
    '...........nhhn.nhhn............',
    '...........kbsk.ksbk............',
    '...........ktpk.kptk............',
    '..........khbsk.ksbhk...........',
    '.........kgGgtk.ktgGgk..........',
    '.........kkkkkk.kkkkkk..........',
])
WORN_NORTH = (26, [
    '...........nhhn.nhhn............',
    '...........ksbk.kbsk............',
    '...........kttk.kttk............',
    '..........ksssk.ksssk...........',
    '.........kstgGk.kGgtsk..........',
    '.........kkkkkk.kkkkkk..........',
])
WORN_EAST = (26, [
    '.............nhhhn..............',
    '.............kbbsk..............',
    '.............ktptk..............',
    '.............kbbbbhk............',
    '.............ktgGGgtk...........',
    '.............kkkkkkkk...........',
])

# Held by the cuff, one boot in front of the other. The toe points to the
# picture's left; `held()` mirrors it where the hand is on the other side.
HELD = [
    '..khhk',
    '..kbsk',
    '..kttk',
    '.kbbsk',
    'kbbbsk',
    'kgGGgk',
    'kkkkkk',
]
# (left edge, top row, mirrored) per dir SOUTH, NORTH, EAST, WEST; None where
# the body hides the hand, as on the other held items of these sheets.
HELD_LEFT = [(18, 20, True), (7, 20, False), None, (13, 20, False)]
HELD_RIGHT = [(8, 20, False), (19, 20, True), (13, 20, True), None]


def draw(grid, top, lit, left=0, mirror=False):
    im = Image.new('RGBA', (CELL, CELL))
    for dy, row in enumerate(grid):
        if mirror:
            row = row[::-1]
        for dx, ch in enumerate(row):
            if ch == '.':
                continue
            colour = LENS[ch][lit] if ch in LENS else PALETTE[ch] + (255,)
            if colour[3]:
                im.putpixel((left + dx, top + dy), colour)
    return im


def item_frames(lit):
    return [draw(ITEM[1], ITEM[0], lit)]


def worn_frames(lit):
    south = draw(WORN_SOUTH[1], WORN_SOUTH[0], lit)
    north = draw(WORN_NORTH[1], WORN_NORTH[0], lit)
    east = draw(WORN_EAST[1], WORN_EAST[0], lit)
    return [south, north, east, east.transpose(Image.FLIP_LEFT_RIGHT)]


def held_frames(places, lit):
    out = []
    for place in places:
        if place is None:
            out.append(Image.new('RGBA', (CELL, CELL)))
        else:
            out.append(draw(HELD, place[1], lit, left=place[0], mirror=place[2]))
    return out


def targets():
    """[(sheet path, {state: [frames]})]"""
    return [
        (ITEM_SHEET, {s: item_frames(i) for i, s in enumerate(STATES)}),
        (WORN_SHEET, {s: worn_frames(i) for i, s in enumerate(STATES)}),
        (LEFT_SHEET, {s: held_frames(HELD_LEFT, i) for i, s in enumerate(STATES)}),
        (RIGHT_SHEET, {s: held_frames(HELD_RIGHT, i) for i, s in enumerate(STATES)}),
    ]


# ---------------------------------------------------------------------------
# Sheets

def read_sheet(path):
    """(image, description text, [(name, first cell, cell count)])"""
    im = Image.open(path)
    text = im.info.get('Description', '')
    im = im.convert('RGBA')
    if 'width = %d\n\theight = %d' % (CELL, CELL) not in text:
        raise SystemExit('%s: not a %dx%d sheet' % (path.name, CELL, CELL))
    index, cell = [], 0
    for block in re.split(r'(?m)^(?=state = )', text)[1:]:
        name = re.match(r'state = "([^"]*)"', block).group(1)
        n = int(re.search(r'dirs = (\d+)', block).group(1)) * int(re.search(r'frames = (\d+)', block).group(1))
        index.append((name, cell, n))
        cell += n
    return im, text, index


def cell_box(i, cols):
    x, y = i % cols * CELL, i // cols * CELL
    return (x, y, x + CELL, y + CELL)


def block_of(name, dirs):
    return 'state = "%s"\n\tdirs = %d\n\tframes = 1\n' % (name, dirs)


def patched_sheet(path, states):
    """The sheet with our states replaced in place, or appended when absent.
    Returns (image, text, old image, old text without our blocks, old cell count)."""
    old, text, index = read_sheet(path)
    cols = old.width // CELL
    mine = [entry for entry in index if entry[0] in states]
    others = [entry for entry in index if entry[0] not in states]
    kept = sum(n for _, _, n in others)
    if mine:
        # ours must be the tail of the sheet, in order, with the right shape
        if [m[0] for m in mine] != list(states) or index[-len(mine):] != mine:
            raise SystemExit('%s: the magboots states are not the last states of the sheet' % path.name)
        for name, _, n in mine:
            if n != len(states[name]):
                raise SystemExit('%s: state %s has changed shape' % (path.name, name))
            text = text.replace(block_of(name, n), '')
    base_text = text
    total = kept
    where = {}
    for name, frames in states.items():
        where[name] = total
        total += len(frames)
        text = text.replace('# END DMI', block_of(name, len(frames)) + '# END DMI')
    rows = -(-total // cols)
    if mine:
        rows = max(rows, -(-kept // cols))
    else:
        rows = max(rows, old.height // CELL)
    sheet = Image.new('RGBA', (old.width, rows * CELL), (0, 0, 0, 0))
    for i in range(kept):
        sheet.paste(old.crop(cell_box(i, cols)), cell_box(i, cols))
    for name, frames in states.items():
        for k, frame in enumerate(frames):
            sheet.paste(frame, cell_box(where[name] + k, cols))
    return sheet, text, old, base_text, kept


def save_dmi(path, sheet, text):
    meta = PngImagePlugin.PngInfo()
    meta.add_text('Description', text, zip=True)
    sheet.save(path, format='PNG', pnginfo=meta, optimize=True)


def same(path, sheet, text):
    im = Image.open(path)
    return im.info.get('Description', '') == text and im.size == sheet.size and im.convert('RGBA').tobytes() == sheet.tobytes()


def untouched(path, old, base_text, kept, sheet, text):
    """Every state that is not ours keeps its text block and its pixels."""
    cols = old.width // CELL
    stripped = text
    for name in STATES:
        stripped = re.sub(r'state = "%s"\n\tdirs = \d+\n\tframes = 1\n' % name, '', stripped)
    if stripped != base_text:
        return False
    return all(old.crop(cell_box(i, cols)).tobytes() == sheet.crop(cell_box(i, cols)).tobytes() for i in range(kept))


def assert_art():
    for lit in (0, 1):
        item = item_frames(lit)[0]
        box = item.getbbox()
        assert box[0] >= 1 and box[2] <= CELL - 1 and box[3] <= CELL - 1, box
        for frame in worn_frames(lit):
            box = frame.getbbox()
            # feet only: nothing above the ankle, nothing outside the body's stance
            assert box[1] == 26 and box[3] == CELL and box[0] >= 9 and box[2] <= 23, box
    # the two states differ only in the lens strip and its spill of light
    for off, on in zip(worn_frames(0) + item_frames(0), worn_frames(1) + item_frames(1)):
        a, b = off.tobytes(), on.tobytes()
        changed = sum(1 for i in range(0, len(a), 4) if a[i:i + 4] != b[i:i + 4])
        assert 2 <= changed <= 40, changed


# ---------------------------------------------------------------------------
# Review sheet

def frames_of(path, names):
    im, _, index = read_sheet(path)
    cols = im.width // CELL
    return {name: [im.crop(cell_box(first + k, cols)) for k in range(n)] for name, first, n in index if name in names}


def plain_human():
    """The default male body of r_human.dmi in the four dirs, in grey shorts."""
    parts = ['torso_m', 'groin_m', 'head_m', 'r_leg_m', 'l_leg_m', 'r_foot_m', 'l_foot_m', 'r_arm_m', 'l_arm_m', 'r_hand_m', 'l_hand_m']
    got = frames_of(BODY_SHEET, parts)
    out = []
    for d in range(4):
        im = Image.new('RGBA', (CELL, CELL))
        for part in parts:
            im.alpha_composite(got[part][d])
        px = im.load()
        for y in range(CELL):
            for x in range(CELL):
                if px[x, y][:3] == (255, 0, 0):   # the sheet's underwear marker
                    px[x, y] = (96, 96, 104, 255)
        out.append(im)
    return out


def write_preview(path, built):
    Z = 6
    BG, FLOOR, TEXT = (58, 62, 70, 255), (92, 96, 102, 255), (226, 226, 220, 255)
    item, worn, left, right = (states for _, states in built)
    reference = frames_of(WORN_SHEET, ('jackboots',))['jackboots']
    body = plain_human()
    dirs = ['south', 'north', 'east', 'west']
    tile = CELL * Z
    pad = 14
    width = pad + 9 * (tile + pad)
    height = 30 + 3 * (tile + 34) + 150
    sheet = Image.new('RGBA', (width, height), BG)
    pen = ImageDraw.Draw(sheet)

    def show(im, col, row, label, crop=None):
        x, y = pad + col * (tile + pad), 30 + row * (tile + 34)
        pen.rectangle((x, y, x + tile - 1, y + tile - 1), fill=FLOOR)
        if crop:
            im = im.crop(crop)
        big = im.resize((tile, tile), Image.NEAREST)
        sheet.alpha_composite(big, (x, y))
        pen.text((x, y + tile + 3), label, fill=TEXT)

    def over(*layers):
        im = Image.new('RGBA', (CELL, CELL))
        for layer in layers:
            im.alpha_composite(layer)
        return im

    pen.text((pad, 8), 'magboots - icons/obj/clothing/shoes.dmi, icons/mob/feet.dmi, icons/mob/items/lefthand.dmi + righthand.dmi (6x; feet close-ups 12x)', fill=TEXT)
    # row 0: the item, and the pair held in both hands
    show(item['magboots0'][0], 0, 0, 'item magboots0 (off)')
    show(item['magboots1'][0], 1, 0, 'item magboots1 (on)')
    show(frames_of(ITEM_SHEET, ('jackboots',))['jackboots'][0], 2, 0, 'for scale: jackboots')
    for d in range(4):
        show(over(body[d], left['magboots0'][d], right['magboots1'][d]), 4 + d, 0, 'held L off / R on, %s' % dirs[d])
    # rows 1-2: worn off and on, whole body and the feet at twice the scale
    feet = (8, 16, 24, 32)
    for row, state in ((1, 'magboots0'), (2, 'magboots1')):
        for d in range(4):
            show(over(body[d], worn[state][d]), d, row, 'worn %s %s' % (state, dirs[d]))
            show(over(body[d], worn[state][d]), 5 + d, row, 'feet %s' % dirs[d], crop=feet)
    # 1x strip, as seen in game, and the jackboots they go over for comparison
    y = 30 + 3 * (tile + 34)
    pen.text((pad, y), '1x and 2x as in game: off, on, then jackboots for comparison', fill=TEXT)
    x = pad
    for scale in (1, 2):
        for frames in (worn['magboots0'], worn['magboots1'], reference):
            for d in range(4):
                im = over(body[d], frames[d]).resize((CELL * scale, CELL * scale), Image.NEAREST)
                pen.rectangle((x, y + 18, x + CELL * scale - 1, y + 18 + CELL * scale - 1), fill=FLOOR)
                sheet.alpha_composite(im, (x, y + 18))
                x += CELL * scale + 4
            x += 10
        for state in STATES:
            im = item[state][0].resize((CELL * scale, CELL * scale), Image.NEAREST)
            pen.rectangle((x, y + 18, x + CELL * scale - 1, y + 18 + CELL * scale - 1), fill=FLOOR)
            sheet.alpha_composite(im, (x, y + 18))
            x += CELL * scale + 4
        x, y = pad, y + 18 + CELL + 12
    sheet.convert('RGB').save(path)
    print('wrote preview %s' % path)


def main(argv):
    assert_art()
    built = targets()
    patched = [(path, states) + patched_sheet(path, states) for path, states in built]
    if '--check' in argv:
        ok = True
        for path, states, sheet, text, old, base_text, kept in patched:
            good = same(path, sheet, text) and untouched(path, old, base_text, kept, sheet, text)
            print('%s: %s' % (path.relative_to(ROOT), 'matches, %d other cells untouched' % kept if good else 'OUT OF DATE'))
            ok = ok and good
        return 0 if ok else 1
    for path, states, sheet, text, old, base_text, kept in patched:
        if not untouched(path, old, base_text, kept, sheet, text):
            raise SystemExit('%s: refusing to write, another state would change' % path.name)
        if not same(path, sheet, text):
            save_dmi(path, sheet, text)
        print('%s: %s (%d other cells untouched)' % (path.relative_to(ROOT), ', '.join(states), kept))
    if '--preview' in argv:
        write_preview(Path(argv[argv.index('--preview') + 1]), built)
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
