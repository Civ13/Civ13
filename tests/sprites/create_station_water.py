"""Script-drawn "running water nearby" cue for icons/obj/station_water.dmi.

Every pixel is placed by this script from the fixed palette below (Pillow
only); no external or generated artwork. The blues are the clean water of
create_sewers.py, which create_aqueducts.py also uses, so the cue is the
colour of the water in a channel or a fountain.

One state, 32x32, 1 dir, 1 frame:

  running_water   An overlay for any crafting station that running water
                  beside it keeps supplied (a river, a wet aqueduct, a
                  fountain, a tap, a sink or a filled bath). A small water
                  drop over a short rippling line in the lower right corner of
                  the tile, 9px wide and 10px high on columns 22-30 and rows
                  21-30; the rest of the tile is transparent. It is a mark,
                  not a fitting: no pipe, spout or inlet is drawn, because
                  nothing physical joins the station to the water. The drop
                  has a dark rim and the ripple a dark line under it, so
                  the cue reads on light stone and on dark timber alike.

Run with Pillow to rewrite icons/obj/station_water.dmi (safe to rerun).
`--out <dmi>` writes the sheet somewhere else, `--preview <png>` writes a 4x
review sheet (the cue alone on grass, dirt and dark, and over sample
stations, with the same at game size), and `--check` only verifies that the
committed sheet is what this script draws. Released under Civ13 AGPL-3.0.
"""
import sys
from pathlib import Path
from PIL import Image, ImageDraw

sys.path.insert(0, str(Path(__file__).resolve().parent))
from create_water_animation import SIZE, pixels, read_dmi, write_dmi  # noqa: E402
from create_sewers import CLEAR, CLEAR_GLINT, CLEAR_SHADE, image  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
SHEET = ROOT / 'icons/obj/station_water.dmi'
STATE = 'running_water'

RIM = (30, 54, 68)                          # the dark edge of the drop
UNDER = RIM + (170,)                        # the line under a ripple
KEY = {'K': RIM, 'S': CLEAR_SHADE, 'M': CLEAR[1], 'B': CLEAR[0], 'L': CLEAR[2], 'G': CLEAR_GLINT, 'u': UNDER}
AT = (22, 21)                               # top left of the cue
CUE = ('....K....',
       '...KLK...',
       '..KLBMK..',
       '..KGBMK..',
       '..KBMSK..',
       '...KKK...',
       '.........',
       '..LL..LL.',
       'LLuuGLuuL',
       'uu..uu..u')
BOX = (AT[0], AT[1], AT[0] + len(CUE[0]), AT[1] + len(CUE))

# sample stations for the review sheet: (sheet, state)
SAMPLES = (('icons/obj/workshop_machines.dmi', 'potters_wheel'),
           ('icons/obj/workshop_machines.dmi', 'brick_bench'),
           ('icons/obj/quench_tub.dmi', 'quench_tub'),
           ('icons/obj/workshop_machines.dmi', 'lime_kiln'))
GROUND = ROOT / 'icons/turf/floors.dmi'
GRASS, DIRT, DARK = (86, 128, 62), (134, 102, 70), (30, 32, 36)


def cue():
    px = {}
    for row, text in enumerate(CUE):
        for col, key in enumerate(text):
            if key != '.':
                px[(AT[0] + col, AT[1] + row)] = KEY[key]
    return image(px)


def build():
    return [(STATE, {'dirs': '1', 'frames': '1'}, [cue()])]


def check(states, path):
    problems = []
    im = states[0][2][0]
    if im.getbbox() != BOX:
        problems.append('%s is not the %dx%d mark in the lower right corner' % (STATE, len(CUE[0]), len(CUE)))
    if not Path(path).exists():
        return problems + ['%s is missing' % path]
    have = read_dmi(path)
    if [(name, keys) for name, keys, _ in have] != [(name, keys) for name, keys, _ in states]:
        problems.append('state list differs: %s' % ', '.join(name for name, _, _ in have))
    elif pixels(have[0][2][0]) != pixels(im):
        problems.append('%s is not what this script draws' % STATE)
    return problems


def sheet_state(rel, state):
    try:
        return next(images[0] for name, _, images in read_dmi(ROOT / rel) if name == state and images)
    except Exception:
        return None


def write_preview(path, states, scale=4):
    mark = states[0][2][0]
    grounds = []
    for name, colour in (('grass0', GRASS), ('dirt', DIRT)):
        grounds.append(sheet_state('icons/turf/floors.dmi', name) or Image.new('RGBA', (SIZE, SIZE), colour + (255,)))
    grass, dirt = grounds
    tiles = [('alone, grass', grass, None), ('alone, dirt', dirt, None),
             ('alone, dark', Image.new('RGBA', (SIZE, SIZE), DARK + (255,)), None)]
    for n, (rel, state) in enumerate(SAMPLES):
        tiles.append((state, dirt if n % 2 else grass, sheet_state(rel, state)))
    label_h, pad, cell = 12, 6, SIZE * scale
    sheet = Image.new('RGB', (pad + len(tiles) * (cell + pad), pad + label_h + cell + pad + SIZE + pad), DARK)
    draw = ImageDraw.Draw(sheet)
    for n, (label, ground, station) in enumerate(tiles):
        im = ground.copy()
        if station is not None:
            im.alpha_composite(station)
        im.alpha_composite(mark)
        x = pad + n * (cell + pad)
        draw.text((x, pad), label, fill=(220, 220, 220))
        sheet.paste(im.convert('RGB').resize((cell, cell), Image.NEAREST), (x, pad + label_h))
        sheet.paste(im.convert('RGB'), (x, pad + label_h + cell + pad))      # the same at game size
    sheet.save(path)


def option(name):
    args = sys.argv[1:]
    return args[args.index(name) + 1] if name in args[:-1] else None


def main():
    states = build()
    if '--check' in sys.argv:
        problems = check(states, option('--sheet') or SHEET)
        for text in problems:
            print(text)
        print('station water: %s' % ('FAILED' if problems else 'ok'))
        return 1 if problems else 0
    write_dmi(option('--out') or SHEET, states)
    if option('--preview'):
        write_preview(option('--preview'), states)
    return 0


if __name__ == '__main__':
    sys.exit(main())
