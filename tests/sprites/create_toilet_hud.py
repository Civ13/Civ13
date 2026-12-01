"""Hand-placed "need the toilet" HUD tile for the three drawn HUD sheets:
1713Style.dmi, litewebStyle.dmi and FoFStyle.dmi. It adds three states to each
sheet, one per urge stage of the bladder or bowels (shit_piss.dm):

    toilet1 (need to go), toilet2 (really need to go), toilet3 (urgent)

The picture is a toilet seen from the side: the cistern at the back, the seat,
the bowl and its foot. Each tile reuses that sheet's own blank button frame
(the same tile and plate rules as `create_craft_button.py`), and the three
stages take the yellow, orange and red that the sheet's own hunger icon
(`nutrition2` to `nutrition4`) already uses, so the two warnings read alike.
The urgent stage also carries an exclamation mark, so it does not rest on
colour alone. Every pixel is placed by this script (Pillow only); no external
or generated artwork.

ConsoleStyle.dmi is rebuilt from 1713Style.dmi afterwards with
`python3 tools/hud-skin/build_console_style.py`.

Run with Pillow to add or redraw the states; a rerun replaces them in place.
Every other state keeps its pixels and its metadata, which the script asserts
before it writes. `--check` verifies the committed sheets match and
`--preview <dir>` writes `toilet_hud_4x.png` and `toilet_hud_1x.png` review
sheets with the three stages of every style (ConsoleStyle included, as
committed) beside the hunger and mood icons they sit near.
Released under Civ13 AGPL-3.0.
"""
import sys
from pathlib import Path
from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / 'tools'))
sys.path.insert(0, str(Path(__file__).resolve().parent))
from dmi import Dmi  # noqa: E402
from create_craft_button import SHEETS  # noqa: E402  (frames and plates)

SCREEN = ROOT / 'icons/mob/screen'
STATES = ('toilet1', 'toilet2', 'toilet3')

# H highlight, M main, S shade. 18 columns, drawn from (7, 7), which centres
# it on the 24px plate. Light comes from the left.
PICTURE = (
    '..HHHHH...........',
    '..HMMMS...........',
    '..HMMMS...........',
    '..HMMMS...........',
    '..HMMMS...........',
    '..HMMMS...........',
    '..HMMMS...........',
    '..HMMMSHHHHHHHHHH.',
    '..HMMMSSSSSSSSSSS.',
    '..HMMMS.HMMMMMMMS.',
    '..HMMMS.HMMMMMMMS.',
    '..SSSSS..HMMMMMS..',
    '..........HMMMS...',
    '.........HMMMS....',
    '.........HMMMS....',
    '........HMMMMMS...',
    '.......HMMMMMMMS..',
    '.......SSSSSSSSS..',
)
# The urgent mark, drawn over the empty corner above the bowl.
URGENT = (
    (12, 0, 'HMS'), (12, 1, 'HMS'), (12, 2, 'HMS'), (12, 3, 'HMS'), (12, 5, 'HMS'),
)
ORIGIN = (7, 7)
assert len(PICTURE) == 18 and all(len(row) == 18 for row in PICTURE)

# Stage colours: the pictogram colours of nutrition2, nutrition3 and
# nutrition4, which are the same in all three drawn sheets.
TONES = {
    'toilet1': {'H': (193, 192, 11), 'M': (178, 178, 14), 'S': (146, 146, 15)},
    'toilet2': {'H': (191, 91, 14), 'M': (174, 86, 18), 'S': (156, 76, 15)},
    'toilet3': {'H': (207, 7, 11), 'M': (190, 7, 10), 'S': (156, 10, 15)},
}
SOURCE = {'toilet1': 'nutrition2', 'toilet2': 'nutrition3', 'toilet3': 'nutrition4'}

CONTEXT = {  # style sheet -> neighbouring icons shown in the preview
    '1713Style.dmi': ('nutrition3', 'mood1'),
    'ConsoleStyle.dmi': ('nutrition3', 'mood1'),
    'litewebStyle.dmi': ('nutrition3', 'mood1'),
    'FoFStyle.dmi': ('nutrition3', 'mood1'),
}


def draw(sheet_name, dmi, state):
    spec = SHEETS[sheet_name]
    # The stage colours must be ones the sheet's own hunger icon already has.
    have = set(colour for _, colour in dmi.get_state(SOURCE[state]).get_frame(0).convert('RGBA').getcolors(1 << 16) or ())
    for tone in TONES[state].values():
        assert tone + (255,) in have, (sheet_name, state, tone)
    im = dmi.get_state(spec['frame']).get_frame(0).convert('RGBA').copy()
    # Clear the old picture inside the frame back to the plate.
    for y in range(4, 28):
        for x in range(4, 28):
            if not spec['is_plate'](im.getpixel((x, y))):
                im.putpixel((x, y), spec['rows'][y % 2] + (255,))
    for dy, line in enumerate(PICTURE):
        for dx, key in enumerate(line):
            if key != '.':
                im.putpixel((ORIGIN[0] + dx, ORIGIN[1] + dy), TONES[state][key] + (255,))
    if state == 'toilet3':
        for x, y, keys in URGENT:
            for dx, key in enumerate(keys):
                im.putpixel((ORIGIN[0] + x + dx, ORIGIN[1] + y), TONES[state][key] + (255,))
    return im


def metadata(dmi, skip=()):
    """The metadata block of every state but the skipped ones."""
    text = dmi._assemble_comment()
    blocks = text.split('\nstate = ')
    return [blocks[0]] + [b.replace('\n# END DMI', '') for b in blocks[1:]
                          if b.split('\n')[0].strip('"') not in skip]


def build(sheet_name):
    path = str(SCREEN / sheet_name)
    dmi = Dmi.from_file(path)
    before = metadata(dmi, STATES)
    pixels = [(s.name, [f.tobytes() for f in s.frames]) for s in dmi.states if s.name not in STATES]
    tiles = {}
    for name in STATES:
        tiles[name] = draw(sheet_name, dmi, name)
        for state in dmi.states:
            if state.name == name:
                state.frames[:] = [tiles[name]]
                state.delays[:] = [1]
                break
        else:
            dmi.state(name).frame(tiles[name])
    assert metadata(dmi, STATES) == before, sheet_name
    assert pixels == [(s.name, [f.tobytes() for f in s.frames]) for s in dmi.states if s.name not in STATES]
    assert all([s.name for s in dmi.states].count(n) == 1 for n in STATES)
    return dmi, tiles


def matches(sheet_name, tiles):
    current = Dmi.from_file(str(SCREEN / sheet_name))
    names = [s.name for s in current.states]
    if any(names.count(n) != 1 for n in STATES):
        return False
    return all(current.get_state(n).get_frame(0).convert('RGBA').tobytes() == tiles[n].tobytes() for n in STATES)


def preview(folder):
    folder = Path(folder)
    folder.mkdir(parents=True, exist_ok=True)
    ground = (60, 90, 60, 255)
    cell, label_w, label_h = 36, 84, 12
    names = list(STATES) + ['', '']
    strip = Image.new('RGBA', (len(names) * cell + 4, len(CONTEXT) * cell + 4), ground)
    big = Image.new('RGBA', (label_w + len(names) * cell * 4 + 8, len(CONTEXT) * (cell * 4 + label_h) + 8), ground)
    pen = ImageDraw.Draw(big)
    for row, (sheet_name, context) in enumerate(CONTEXT.items()):
        dmi = Dmi.from_file(str(SCREEN / sheet_name))
        top = 4 + row * (cell * 4 + label_h)
        pen.text((4, top + label_h + 60), sheet_name.replace('.dmi', ''), fill=(255, 255, 255, 255))
        for col, name in enumerate(list(STATES) + list(context)):
            tile = dmi.get_state(name).get_frame(0).convert('RGBA')
            strip.alpha_composite(tile, (4 + col * cell, 4 + row * cell))
            x = label_w + col * cell * 4 + (16 if col >= len(STATES) else 0)
            pen.text((x, top), name, fill=(255, 255, 255, 255))
            big.alpha_composite(tile.resize((128, 128), Image.NEAREST), (x, top + label_h))
    big.save(folder / 'toilet_hud_4x.png')
    strip.save(folder / 'toilet_hud_1x.png')


def main():
    check = '--check' in sys.argv
    bad = []
    for sheet_name in SHEETS:
        dmi, tiles = build(sheet_name)
        if check:
            if not matches(sheet_name, tiles):
                bad.append(sheet_name)
        else:
            dmi.to_file(str(SCREEN / sheet_name))
    if '--preview' in sys.argv:
        preview(sys.argv[sys.argv.index('--preview') + 1])
    if bad:
        print('toilet HUD tiles differ in: ' + ', '.join(bad))
        return 1
    print('toilet HUD tiles ' + ('match' if check else 'written') + ' in ' + ', '.join(SHEETS))
    return 0


if __name__ == '__main__':
    sys.exit(main())
