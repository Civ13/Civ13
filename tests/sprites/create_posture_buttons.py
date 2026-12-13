"""Stance HUD button states "posture_stand", "posture_crouch" and
"posture_prone" for the three drawn HUD sheets: 1713Style.dmi,
litewebStyle.dmi and FoFStyle.dmi.

Each state reuses that sheet's own movement art: the standing figure of
"walking", the hunched figure of "stealth" and the lying figure of "proning".
The movement arrows are taken off (speed has its own button), the caption is
relettered in the sheet's own caption font and tones, and a three-step level
mark on each side shows which stance is picked (top standing, bottom prone).
Every pixel is copied from the sheet or placed by this script (Pillow only);
no external or generated artwork. The source states are left as they are.

ConsoleStyle.dmi is rebuilt from 1713Style.dmi afterwards with
`python3 tools/hud-skin/build_console_style.py`.

Run with Pillow to add or redraw the states. `--check` verifies the committed
sheets match and `--preview <png>` writes an enlarged review sheet: one row
per HUD sheet (ConsoleStyle.dmi as it is on disk), the three stance states and
then the speed button's walking, running and sprinting states.
Released under Civ13 AGPL-3.0.
"""
import sys
from pathlib import Path
from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / 'tools'))
from dmi import Dmi  # noqa: E402

SCREEN = ROOT / 'icons/mob/screen'
STANCES = ('stand', 'crouch', 'prone')
SOURCE = {'stand': 'walking', 'crouch': 'stealth', 'prone': 'proning'}
SPEEDS = ('walking', 'running', 'sprinting')

# 3x5 capitals of the 1713Style and FoFStyle captions (E is two wide there).
FONT = {
    'A': ('###', '#.#', '###', '#.#', '#.#'),
    'C': ('###', '#..', '#..', '#..', '###'),
    'D': ('##.', '#.#', '#.#', '#.#', '##.'),
    'E': ('##', '#.', '##', '#.', '##'),
    'H': ('#.#', '#.#', '###', '#.#', '#.#'),
    'N': ('##.', '#.#', '#.#', '#.#', '#.#'),
    'O': ('###', '#.#', '#.#', '#.#', '###'),
    'P': ('###', '#.#', '###', '#..', '#..'),
    'R': ('###', '#.#', '###', '##.', '#.#'),
    'S': ('###', '#..', '###', '..#', '###'),
    'T': ('###', '.#.', '.#.', '.#.', '.#.'),
    'U': ('#.#', '#.#', '#.#', '#.#', '###'),
}
# 3x4 letters of the litewebStyle plaque; its second row is the yellow one.
PLAQUE = {
    'A': ('.#.', '#.#', '###', '#.#'),
    'C': ('.##', '#..', '#..', '.##'),
    'D': ('##.', '#.#', '#.#', '##.'),
    'E': ('##.', '#.#', '##.', '.##'),
    'K': ('#.#', '##.', '#.#', '#.#'),
    'N': ('##.', '#.#', '#.#', '#.#'),
    'O': ('.#.', '#.#', '#.#', '.#.'),
    'P': ('##.', '#.#', '##.', '#..'),
    'R': ('##.', '#.#', '##.', '#.#'),
    'S': ('.##', '#..', '..#', '##.'),
    'T': ('###', '.#.', '.#.', '.#.'),
    'U': ('#.#', '#.#', '#.#', '###'),
}
WORDS = {'stand': 'STAND', 'crouch': 'CROUCH', 'prone': 'PRONE'}
# The plaque holds five letters, and this sheet has its own words already
# (HIDE, JOG).
PLAQUE_WORDS = {'stand': 'STAND', 'crouch': 'DUCK', 'prone': 'PRONE'}


def letters(im, word, font, top, tone):
    """Writes word centred on the tile; tone(row) gives each row's colour."""
    width = sum(len(font[c][0]) for c in word) + len(word) - 1
    x = 16 - width // 2
    for c in word:
        for dy, line in enumerate(font[c]):
            for dx, key in enumerate(line):
                if key == '#':
                    im.putpixel((x + dx, top + dy), tone(dy))
        x += len(font[c][0]) + 1


def level_marks(im, stance, columns, rows, lit, unlit):
    """Three short bars per side; the picked stance's bar is lit."""
    for i, name in enumerate(STANCES):
        for x0 in columns:
            for dx in range(3):
                for dy in range(2):
                    y = rows[i] + dy
                    tone = lit if name == stance else unlit
                    im.putpixel((x0 + dx, y), tone(y) if callable(tone) else tone)


# ---- 1713Style: scanline wood, rows alternate two shades ----
def wood(x, y):
    if y == 4 and 5 <= x <= 26:
        return (95, 75, 58, 255)
    if x in (4, 27):
        return (95, 75, 58, 255) if y % 2 else (100, 80, 63, 255)
    if x in (5, 26):
        return (89, 69, 53, 255) if y % 2 else (95, 75, 58, 255)
    return (85, 65, 49, 255) if y % 2 else (91, 71, 54, 255)


WOOD_INK = ((153, 135, 118, 255), (150, 132, 115, 255), (151, 133, 116, 255),
            (144, 125, 108, 255), (141, 122, 105, 255))


def draw_1713(dmi, stance):
    im = dmi.get_state(SOURCE[stance]).get_frame(0).convert('RGBA').copy()
    # Old caption (rows 4 to 9) back to the wood.
    for y in range(4, 10):
        for x in range(4, 28):
            im.putpixel((x, y), wood(x, y))
    # Arrows: the ink-coloured pixels in the two side strips.
    rows = range(14, 26) if stance == 'prone' else range(14, 24)
    for y in rows:
        for x in list(range(4, 10)) + list(range(22, 27)):
            if im.getpixel((x, y)) in WOOD_INK and not (stance == 'prone' and (x, y) == (22, 25)):
                im.putpixel((x, y), wood(6, y) if y >= 20 and stance == 'prone' else wood(x, y))
    ink = lambda y: (151, 133, 116, 255) if y % 2 == 0 else (150, 132, 115, 255)  # noqa: E731
    dim = lambda y: (113, 93, 76, 255) if y % 2 == 0 else (109, 89, 72, 255)  # noqa: E731
    letters(im, WORDS[stance], FONT, 4, lambda dy: (153, 135, 118, 255) if dy == 0 else ink(4 + dy))
    level_marks(im, stance, (6, 23), (11, 14, 17), ink, dim)
    return im


# ---- FoFStyle: flat dark plate, gold ink ----
FOF_PLATE = (34, 30, 28, 255)
FOF_GOLD = (174, 153, 65, 255)
FOF_DIM = (83, 67, 62, 255)


def draw_fof(dmi, stance):
    im = dmi.get_state(SOURCE[stance]).get_frame(0).convert('RGBA').copy()
    for y in range(4, 10):
        for x in range(4, 28):
            im.putpixel((x, y), FOF_PLATE)
    for y in range(10, 26):
        for x in list(range(5, 10)) + list(range(22, 27)):
            # Rows 10 to 13 are clear already; the gold in the strips below is arrow.
            if im.getpixel((x, y)) == FOF_GOLD:
                im.putpixel((x, y), FOF_PLATE)
    letters(im, WORDS[stance], FONT, 4, lambda dy: FOF_GOLD)
    level_marks(im, stance, (6, 23), (11, 14, 17), FOF_GOLD, FOF_DIM)
    return im


# ---- litewebStyle: a framed window over a lettered plaque ----
LW_WINDOW = (31, 41, 48, 255)
LW_FRAME = (32, 29, 16, 255)
LW_BACKDROP = (LW_WINDOW, LW_FRAME, (35, 35, 39, 255), (40, 37, 23, 255))
LW_PLAQUE = (20, 27, 26, 255)
LW_LETTER = (107, 107, 99, 255)
LW_YELLOW = (98, 96, 30, 255)
LW_LIT = (141, 120, 93, 255)
LW_DIM = (58, 57, 52, 255)


def draw_liteweb(dmi, stance):
    prone = dmi.get_state('proning').get_frame(0).convert('RGBA')
    im = prone.copy()
    # The prone tile has the plainest window: take its arrows off (rows 5 to
    # 15 hold nothing else) and, for the upright stances, the lying figure too.
    # A cleared pixel takes whichever of the window's two tones its column
    # mostly shows, so the frame's dark sides stay whole.
    for x in range(8, 26):
        column = [prone.getpixel((x, y)) for y in range(5, 16)]
        fill = LW_FRAME if column.count(LW_FRAME) > column.count(LW_WINDOW) else LW_WINDOW
        for y in range(5, 16 if stance == 'prone' else 24):
            if im.getpixel((x, y)) not in (LW_WINDOW, LW_FRAME):
                im.putpixel((x, y), fill)
    if stance != 'prone':
        source = dmi.get_state(SOURCE[stance]).get_frame(0).convert('RGBA')
        # The floor under the upright figures, then the figure itself (it
        # stands between the arrows, columns 12 to 21).
        for y in range(18, 24):
            for x in range(8, 26):
                im.putpixel((x, y), source.getpixel((x, y)))
        for y in range(5, 18):
            for x in range(12, 22):
                pixel = source.getpixel((x, y))
                if pixel not in LW_BACKDROP:
                    im.putpixel((x, y), pixel)
    # Plaque: old letters off, new word on.
    for y in range(26, 30):
        for x in range(7, 28):
            if prone.getpixel((x, y)) in (LW_LETTER, LW_YELLOW):
                im.putpixel((x, y), LW_PLAQUE)
    letters(im, PLAQUE_WORDS[stance], PLAQUE, 26, lambda dy: LW_YELLOW if dy == 1 else LW_LETTER)
    level_marks(im, stance, (9, 22), (7, 10, 13), LW_LIT, LW_DIM)
    return im


SHEETS = {'1713Style.dmi': draw_1713, 'litewebStyle.dmi': draw_liteweb, 'FoFStyle.dmi': draw_fof}


def build(sheet_name):
    dmi = Dmi.from_file(str(SCREEN / sheet_name))
    tiles = {}
    for stance in STANCES:
        im = SHEETS[sheet_name](dmi, stance)
        tiles[stance] = im
        name = 'posture_' + stance
        for state in dmi.states:
            if state.name == name:
                state.frames[0] = im
                break
        else:
            dmi.state(name).frame(im)
    return dmi, tiles


def preview(path):
    rows = []
    for sheet_name in list(SHEETS) + ['ConsoleStyle.dmi']:
        dmi = Dmi.from_file(str(SCREEN / sheet_name))
        names = [s.name for s in dmi.states]
        wanted = ['posture_' + s for s in STANCES] + list(SPEEDS)
        rows.append([dmi.get_state(n).get_frame(0).convert('RGBA') if n in names else None for n in wanted])
    scale, gap = 6, 16
    cell = 32 * scale + gap
    sheet = Image.new('RGBA', (6 * cell + gap * 3, len(rows) * cell + gap), (60, 90, 60, 255))
    for r, row in enumerate(rows):
        for c, im in enumerate(row):
            if im is None:
                continue
            big = im.resize((32 * scale, 32 * scale), Image.NEAREST)
            sheet.paste(big, (c * cell + gap + (gap * 2 if c >= 3 else 0), r * cell + gap), big)
    sheet.save(path)


def main():
    check = '--check' in sys.argv
    bad = []
    for sheet_name in SHEETS:
        dmi, tiles = build(sheet_name)
        if check:
            current = Dmi.from_file(str(SCREEN / sheet_name))
            names = [s.name for s in current.states]
            for stance, im in tiles.items():
                name = 'posture_' + stance
                if name not in names or current.get_state(name).get_frame(0).convert('RGBA').tobytes() != im.tobytes():
                    bad.append(sheet_name + ' ' + name)
        else:
            dmi.to_file(str(SCREEN / sheet_name))
    if '--preview' in sys.argv:
        preview(sys.argv[sys.argv.index('--preview') + 1])
    if bad:
        print('stance buttons differ in: ' + ', '.join(bad))
        return 1
    print('stance buttons ' + ('match' if check else 'written') + ' in ' + ', '.join(SHEETS))
    return 0


if __name__ == '__main__':
    sys.exit(main())
