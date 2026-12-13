"""Speed HUD button state "sprinting" with three arrows a side, so the button
counts its speed in arrows: "walking" one, "running" two, "sprinting" three.
Covers the three drawn HUD sheets: 1713Style.dmi, litewebStyle.dmi and
FoFStyle.dmi.

Only the two arrow strips of "sprinting" are redrawn. The caption, the figure
and the frame stay as they are, and so does every other state. The arrows are
the sheet's own: the same shape and ink as the arrows of its "walking" and
"running" states, three of them stacked in each strip. litewebStyle's five
frames each take their arrow tones from the same frame of "running", so the
colour pulse carries on through the arrows.
Every pixel is placed by this script (Pillow only); no external or generated
artwork.

ConsoleStyle.dmi is rebuilt from 1713Style.dmi afterwards with
`python3 tools/hud-skin/build_console_style.py`.

Run with Pillow to redraw the state. `--check` verifies the committed sheets
match and `--preview <png>` writes an enlarged review sheet: one row per HUD
sheet (ConsoleStyle.dmi as it is on disk) with walking, running and sprinting.
Released under Civ13 AGPL-3.0.
"""
import sys
from pathlib import Path
from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / 'tools'))
from dmi import Dmi  # noqa: E402

SCREEN = ROOT / 'icons/mob/screen'
SPEEDS = ('walking', 'running', 'sprinting')


def arrow(im, tip, row, side, shaft, ink):
    """One arrow pointing outwards. side is -1 (left strip) or 1 (right
    strip), tip its outermost column, shaft the pixels behind the tip.
    ink(role, y) gives the colour of each part."""
    im.putpixel((tip, row), ink('tip', row))
    for i in range(1, shaft + 1):
        im.putpixel((tip - side * i, row), ink('shaft', row))
    for reach, role in ((1, 'wing'), (2, 'barb')):
        for y in (row - reach, row + reach):
            im.putpixel((tip - side * reach, y), ink(role, y))


def frames(dmi, name):
    return [frame.convert('RGBA') for frame in dmi.get_state(name).frames]


# ---- 1713Style: scanline wood, the ink alternates with the rows too ----
def wood(x, y):
    if x in (4, 27):
        return (95, 75, 58, 255) if y % 2 else (100, 80, 63, 255)
    if x in (5, 26):
        return (89, 69, 53, 255) if y % 2 else (95, 75, 58, 255)
    return (85, 65, 49, 255) if y % 2 else (91, 71, 54, 255)


WOOD_INK = {
    'tip': ((153, 135, 118, 255), (151, 133, 116, 255)),
    'shaft': ((151, 133, 116, 255), (150, 132, 115, 255)),
    'wing': ((151, 133, 116, 255), (150, 132, 115, 255)),
    'barb': ((144, 125, 108, 255), (141, 122, 105, 255)),
}
WOOD_ROWS = (12, 18, 24)


def wood_arrows(im, rows, shaft=4):
    for x in list(range(4, 10)) + list(range(22, 28)):
        for y in range(10, 27):
            im.putpixel((x, y), wood(x, y))
    for row in rows:
        arrow(im, 5, row, -1, shaft, lambda role, y: WOOD_INK[role][y % 2])
        arrow(im, 26, row, 1, shaft, lambda role, y: WOOD_INK[role][y % 2])


def draw_1713(dmi):
    # The arrow maker has to give back the sheet's own two-arrow tile.
    running = frames(dmi, 'running')[0]
    redrawn = running.copy()
    wood_arrows(redrawn, (16, 23))
    assert redrawn.tobytes() == running.tobytes(), '1713Style arrows have changed'
    im = frames(dmi, 'sprinting')[0]
    # One pixel off each shaft: three full arrows a side would run the lowest
    # into the figure's leading foot.
    wood_arrows(im, WOOD_ROWS, shaft=3)
    return [im]


# ---- FoFStyle: flat dark plate, gold ink ----
FOF_PLATE = (34, 30, 28, 255)
FOF_GOLD = (174, 153, 65, 255)
FOF_ROWS = (12, 18, 24)


def fof_arrows(im, rows):
    for x in list(range(4, 10)) + list(range(22, 28)):
        for y in range(9, 28):
            im.putpixel((x, y), FOF_PLATE)
    for row in rows:
        arrow(im, 5, row, -1, 4, lambda role, y: FOF_GOLD)
        arrow(im, 26, row, 1, 4, lambda role, y: FOF_GOLD)


def draw_fof(dmi):
    walking = frames(dmi, 'walking')[0]
    redrawn = walking.copy()
    fof_arrows(redrawn, (21,))
    assert redrawn.tobytes() == walking.tobytes(), 'FoFStyle arrows have changed'
    im = frames(dmi, 'sprinting')[0]
    fof_arrows(im, FOF_ROWS)
    return [im]


# ---- litewebStyle: a framed window, the arrows sit on its dark sides ----
# The window is twelve rows deep where two arrows already touch, so the three
# share their barbs: each strip is one zigzag with three lit shafts.
LW_ROWS = (7, 11, 15)


def liteweb_arrows(im, rows, tones):
    side, tip, shaft = tones
    for x in list(range(8, 12)) + list(range(22, 26)):
        for y in range(5, 18):
            im.putpixel((x, y), side)
    ink = lambda role, y: shaft if role == 'shaft' else tip  # noqa: E731
    for row in rows:
        arrow(im, 8, row, -1, 3, ink)
        arrow(im, 25, row, 1, 3, ink)


def draw_liteweb(dmi):
    out = []
    for running, im in zip(frames(dmi, 'running'), frames(dmi, 'sprinting')):
        # This frame's tones: the window's dark side, an arrow tip and a shaft.
        tones = (running.getpixel((8, 5)), running.getpixel((8, 10)), running.getpixel((9, 10)))
        liteweb_arrows(im, LW_ROWS, tones)
        out.append(im)
    return out


SHEETS = {'1713Style.dmi': draw_1713, 'litewebStyle.dmi': draw_liteweb, 'FoFStyle.dmi': draw_fof}


def build(sheet_name):
    dmi = Dmi.from_file(str(SCREEN / sheet_name))
    tiles = SHEETS[sheet_name](dmi)
    state = dmi.get_state('sprinting')
    assert len(state.frames) == len(tiles)
    current = [frame.convert('RGBA').tobytes() for frame in state.frames]
    same = current == [tile.tobytes() for tile in tiles]
    for i, tile in enumerate(tiles):
        state.frames[i] = tile
    return dmi, same


def preview(path):
    rows = []
    for sheet_name in list(SHEETS) + ['ConsoleStyle.dmi']:
        dmi = Dmi.from_file(str(SCREEN / sheet_name))
        rows.append([frames(dmi, name)[0] for name in SPEEDS])
    scale, gap = 8, 16
    cell = 32 * scale + gap
    sheet = Image.new('RGBA', (len(SPEEDS) * cell + gap, len(rows) * cell + gap), (60, 90, 60, 255))
    for r, row in enumerate(rows):
        for c, im in enumerate(row):
            big = im.resize((32 * scale, 32 * scale), Image.NEAREST)
            sheet.paste(big, (c * cell + gap, r * cell + gap), big)
    sheet.save(path)


def main():
    check = '--check' in sys.argv
    bad = []
    for sheet_name in SHEETS:
        dmi, same = build(sheet_name)
        if check:
            if not same:
                bad.append(sheet_name)
        elif not same:
            dmi.to_file(str(SCREEN / sheet_name))
    if '--preview' in sys.argv:
        preview(sys.argv[sys.argv.index('--preview') + 1])
    if bad:
        print('sprinting arrows differ in: ' + ', '.join(bad))
        return 1
    print('sprinting arrows ' + ('match' if check else 'written') + ' in ' + ', '.join(SHEETS))
    return 0


if __name__ == '__main__':
    sys.exit(main())
