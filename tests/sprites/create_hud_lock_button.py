"""Hand-placed "hud_locked" and "hud_unlocked" HUD buttons (a shut and an open
padlock, 16 x 16 like the quarter-tile intent buttons, in the lower-left corner
of the tile) for the three drawn HUD sheets: 1713Style.dmi, litewebStyle.dmi
and FoFStyle.dmi. Each button puts the four corners of that sheet's own button
frame together (the frames the craft button uses) and every picture pixel is
placed by this script from that sheet's own picture colours (Pillow only); no
external or generated artwork.

ConsoleStyle.dmi is rebuilt from 1713Style.dmi afterwards with
`python3 tools/hud-skin/build_console_style.py`.

Run with Pillow to add or redraw the states. `--check` verifies the committed
sheets match and `--preview <png>` writes an enlarged review sheet (the three
drawn sheets, then ConsoleStyle.dmi as it is on disk).
Released under Civ13 AGPL-3.0.
"""
import sys
from pathlib import Path
from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / 'tools'))
sys.path.insert(0, str(Path(__file__).resolve().parent))
from dmi import Dmi  # noqa: E402
from create_craft_button import SHEETS  # noqa: E402  (frames, tones and plate rows per sheet)

SCREEN = ROOT / 'icons/mob/screen'
SIZE = 16
# How deep the button frame goes; everything inside it is plate.
RIM = 3

# H highlight, M main, S shade. 8 columns, drawn from (4, 3) of the button.
BODY = (
    'HHHHHHHH',
    'HMMMMMMM',
    'HMMSSMMM',
    'HMMSSMMM',
    'HMMMMMMM',
    'MMMMMMMM',
)
PICTURES = {
    'hud_locked': (
        '..HHHH..',
        '.HM..MM.',
        '.HM..MM.',
        '.HM..MM.',
    ) + BODY,
    # The shackle has swung clear of the body on its left leg.
    'hud_unlocked': (
        'HHHH....',
        'M..MM...',
        '...MM...',
        '...MM...',
    ) + BODY,
}
ORIGIN = (4, 3)
assert all(len(line) == 8 for picture in PICTURES.values() for line in picture)


def draw(sheet_name, dmi, state):
    spec = SHEETS[sheet_name]
    frame = dmi.get_state(spec['frame']).get_frame(0).convert('RGBA')
    button = Image.new('RGBA', (SIZE, SIZE))
    half, far = SIZE // 2, 32 - SIZE // 2
    for x, from_x in ((0, 0), (half, far)):
        for y, from_y in ((0, 0), (half, far)):
            button.paste(frame.crop((from_x, from_y, from_x + half, from_y + half)), (x, y))
    for y in range(RIM, SIZE - RIM):
        for x in range(RIM, SIZE - RIM):
            button.putpixel((x, y), spec['rows'][y % 2] + (255,))
    for dy, line in enumerate(PICTURES[state]):
        for dx, key in enumerate(line):
            if key != '.':
                button.putpixel((ORIGIN[0] + dx, ORIGIN[1] + dy), spec['tones'][key] + (255,))
    im = Image.new('RGBA', (32, 32), (0, 0, 0, 0))
    im.paste(button, (0, 32 - SIZE))
    return im


def main():
    check = '--check' in sys.argv
    preview = sys.argv[sys.argv.index('--preview') + 1] if '--preview' in sys.argv else None
    tiles, bad = [], []
    for sheet_name in SHEETS:
        dmi = Dmi.from_file(str(SCREEN / sheet_name))
        names = [s.name for s in dmi.states]
        for state in PICTURES:
            im = draw(sheet_name, dmi, state)
            tiles.append(im)
            if check:
                if state not in names or dmi.get_state(state).get_frame(0).convert('RGBA').tobytes() != im.tobytes():
                    bad.append(sheet_name + ' ' + state)
            elif state in names:
                dmi.get_state(state).frames[0] = im
            else:
                dmi.state(state).frame(im)
        if not check:
            dmi.to_file(str(SCREEN / sheet_name))
    if preview:
        console = Dmi.from_file(str(SCREEN / 'ConsoleStyle.dmi'))
        if set(PICTURES) <= {s.name for s in console.states}:
            tiles += [console.get_state(s).get_frame(0).convert('RGBA') for s in PICTURES]
        sheet = Image.new('RGBA', (len(tiles) * 168 + 8, 176), (60, 90, 60, 255))
        for i, im in enumerate(tiles):
            big = im.crop((0, 32 - SIZE, SIZE, 32)).resize((160, 160), Image.NEAREST)
            sheet.paste(big, (i * 168 + 8, 8), big)
        sheet.save(preview)
    if bad:
        print('hud lock button differs in: ' + ', '.join(bad))
        return 1
    print('hud lock button ' + ('matches' if check else 'written') + ' in ' + ', '.join(SHEETS))
    return 0


if __name__ == '__main__':
    sys.exit(main())
