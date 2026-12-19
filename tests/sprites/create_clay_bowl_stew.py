"""The "stew_clay" state of icons/obj/food/food.dmi: stew in a fired clay bowl.

A pot of stew or a cooked meal ladled into a clay bowl shows this state, the
way a wooden bowl shows "stew_wood" and a plain bowl shows "stew".

The picture is the game's own "claybowl" sprite from icons/obj/claystuff.dmi
with the dark inside of the bowl replaced by a small heap of stew, placed
pixel by pixel in the four stew colours "stew" and "stew_wood" already use
(Pillow only); no external or generated artwork. The bowl itself is copied
unchanged, so rerun this script if the clay bowl is redrawn. It appends the
one state (or replaces it where it stands) and leaves every other state in
the sheet untouched.

Run with Pillow to write the sheet. `--check` verifies the committed sheet,
`--preview <png>` writes a 12x review sheet beside the empty clay bowl and
the other two bowls of stew. Released under Civ13 AGPL-3.0.
"""
import sys
from pathlib import Path
from PIL import Image

sys.path.insert(0, str(Path(__file__).resolve().parent))
from create_brazier_fire import read_dmi, write_dmi  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
SHEET = ROOT / 'icons/obj/food/food.dmi'
BOWL_SHEET = ROOT / 'icons/obj/claystuff.dmi'
STATE = 'stew_clay'
SIZE = 32

# the stew of "stew" and "stew_wood": deep, mid, lit, bright
DEEP, MID, LIT, BRIGHT = (140, 55, 13), (171, 80, 18), (207, 116, 48), (235, 124, 40)

# The heap, row by row: a low crown standing over the rim, the full width of
# the mouth behind it, and the stew seen inside the front lip.
STEW = {
    17: {15: MID, 16: BRIGHT, 17: LIT, 18: MID},
    18: {14: DEEP, 15: LIT, 16: LIT, 17: BRIGHT, 18: LIT, 19: MID},
    19: {15: MID, 16: LIT, 17: MID, 18: LIT, 19: DEEP},
}


def state_image(path, name):
    for state, _, images in read_dmi(path):
        if state == name:
            return images[0]
    raise SystemExit('%s has no "%s" state' % (path, name))


def drawn():
    im = state_image(BOWL_SHEET, 'claybowl').copy()
    for y, row in STEW.items():
        for x, colour in row.items():
            im.putpixel((x, y), colour + (255,))
    return im


def rebuild(states):
    """The sheet's states with "stew_clay" drawn, every other state as it was."""
    entry = (STATE, {'dirs': '1', 'frames': '1'}, [drawn()])
    out = [entry if name == STATE else (name, keys, images) for name, keys, images in states]
    if all(name != STATE for name, _, _ in states):
        out.append(entry)
    return out


def same(a, b):
    return a.size == b.size and a.tobytes() == b.tobytes()


def check():
    states = read_dmi(SHEET)
    names = [name for name, _, _ in states]
    assert names.count(STATE) == 1, 'food.dmi needs exactly one "%s" state' % STATE
    assert len(names) == len(set(names)) or names.count(STATE) == 1
    got = state_image(SHEET, STATE)
    want = drawn()
    assert same(got, want), '"%s" differs from what this script draws' % STATE
    bowl = state_image(BOWL_SHEET, 'claybowl')
    stew = {(x, y) for y, row in STEW.items() for x in row}
    for y in range(SIZE):
        for x in range(SIZE):
            if (x, y) not in stew:
                assert got.getpixel((x, y)) == bowl.getpixel((x, y)), 'the bowl changed at %d,%d' % (x, y)
    palette = {state_image(SHEET, name).getpixel(at)[:3] for name in ('stew', 'stew_wood') for at in
               ((x, y) for x in range(SIZE) for y in range(SIZE))}
    for colour in (DEEP, MID, LIT, BRIGHT):
        assert colour in palette, 'stew colour %r is not in the older stew sprites' % (colour,)
    print('ok: "%s" matches, the bowl is the clay bowl, %d states in the sheet' % (STATE, len(names)))


def preview(path):
    scale = 12
    tiles = [state_image(BOWL_SHEET, 'claybowl'), drawn(), state_image(SHEET, 'stew_wood'), state_image(SHEET, 'stew')]
    grounds = [(86, 122, 62), (120, 92, 64), (158, 132, 98)]      # grass, dirt, a wooden table
    sheet = Image.new('RGBA', (len(tiles) * SIZE, len(grounds) * SIZE))
    for row, ground in enumerate(grounds):
        for col, tile in enumerate(tiles):
            cell = Image.new('RGBA', (SIZE, SIZE), ground + (255,))
            cell.alpha_composite(tile)
            sheet.paste(cell, (col * SIZE, row * SIZE))
    sheet.resize((sheet.width * scale, sheet.height * scale), Image.NEAREST).save(path)
    print('wrote', path)


def main(argv):
    if '--check' in argv:
        check()
        return
    if '--preview' in argv:
        preview(argv[argv.index('--preview') + 1])
        return
    before = read_dmi(SHEET)
    write_dmi(SHEET, rebuild(before))
    after = read_dmi(SHEET)
    kept = {name: (keys, images) for name, keys, images in after}
    for name, keys, images in before:
        if name == STATE:
            continue
        assert kept[name][0] == keys, name
        assert len(kept[name][1]) == len(images) and all(same(a, b) for a, b in zip(kept[name][1], images)), name
    check()


if __name__ == '__main__':
    main(sys.argv[1:])
