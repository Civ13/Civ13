"""Original hand-placed 32px art for posed statues, their drapery and figurines.

Every pixel comes from the grey ramp and the character stamps in this file;
there is no external, traced or generated artwork. The greys match
human_male_base in icons/obj/statue.dmi, because the game tints a statue with
`color = material.icon_colour` (stone, marble, bronze, gold...). Light comes
from the top-left. Released under Civ13's AGPL-3.0 licence. Run with Pillow
from the repository root:

    python3 tests/sprites/create_statue_poses.py [--preview sheet.png]

It writes icons/obj/statue_poses.dmi (all states 32x32, one direction, one
frame):
  pose_seated, pose_raised, pose_kneeling, pose_riding - full-tile statues;
  pose_<name>_drape - a robe/toga overlay that sits exactly on that pose;
  figurine_standing, figurine_seated, figurine_raised, figurine_kneeling,
  figurine_riding - table figurines on a tiny plinth, bottom-centred.

To change the look, edit this script and rerun it; do not hand-edit the DMI.
"""
import sys
from pathlib import Path
from PIL import Image, ImageDraw, PngImagePlugin

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / 'icons/obj/statue_poses.dmi'
S = 32

# Stamp characters, lightest first. '#' is the soft outline grey of statue.dmi.
GREY = {'+': 241, 'o': 229, '-': 213, '#': 196, '=': 178}

# name: (left, top, rows). '.' is transparent.
STAMPS = {
    # Front view, seated on a square block, hands on the knees.
    'pose_seated': (6, 6, (
        '........###.........',
        '.......#+++#........',
        '......#ooooo#.......',
        '.....#+o+o+o+#......',
        '.....#+ooooo+#......',
        '......#ooooo#.......',
        '.......#ooo#........',
        '.....##ooooo##......',
        '....#ooooooooo#.....',
        '...#ooooooooooo#....',
        '..#oooooo+oooooo#...',
        '..#o#+oo+++oo+#o#...',
        '..#o##+ooooo+##o#...',
        '..#o###+ooo+###o#...',
        '===o##+ooooo+##o===.',
        '=oo#oo#ooooo#oo#oo=.',
        '=--#+oo+#-#+oo+#--=.',
        '=--#oooo#-#oooo#--=.',
        '=---#oo#---#oo#---=.',
        '=---#oo#---#oo#---=.',
        '=---#oo#---#oo#---=.',
        '=---#oo#---#oo#---=.',
        '=---#oo#---#oo#---=.',
        '=--##o+#---#+o##--=.',
        '=-#+oo+#---#+oo+#-=.',
        '==######===######==.',
    )),
    'pose_seated_drape': (6, 13, (
        '...........ooo#.....',
        '.........#+ooo#.....',
        '........#+oo#o#.....',
        '.......#+oo#oo#.....',
        '......#+oo#oo+#.....',
        '......#oo#oo+o#.....',
        '......#o#oo+oo#.....',
        '.....##oo+oo###.....',
        '....#+ooooooooo#....',
        '....#+oo+o#o+oo#....',
        '....#ooooo#oooo#....',
        '....#o+o#o#o+o#.....',
        '....#o+o#o#o+o#.....',
        '....#o+o#o#o+o#.....',
        '....#o+o#o#o+o#.....',
        '....###########.....',
    )),
    # Front view, standing, one arm raised high.
    'pose_raised': (7, 0, (
        '................##..',
        '...............#+o#.',
        '...............#oo#.',
        '.......###.....#oo#.',
        '......#+++#....#o+#.',
        '.....#ooooo#...#oo#.',
        '....#+o+o+o+#..#oo#.',
        '....#+ooooo+#.#+o#..',
        '.....#ooooo#..#oo#..',
        '......#ooo#..#+o#...',
        '....##ooooo##oo#....',
        '...#oooooooooo#.....',
        '..#oooooooooo#......',
        '.#oooooo+ooo#.......',
        '.#o#+oo+++oo#.......',
        '#o+##+ooooo+#.......',
        '#o#.#+ooooo+#.......',
        '#o#.#+ooooo+#.......',
        '#o+##+ooooo+#.......',
        '#oo+#+ooooo+#.......',
        '#oo##+ooooo+#.......',
        '.##.#o+ooo+o#.......',
        '....#o+#+#+o#.......',
        '....#oo###oo#.......',
        '....#oo#.#oo#.......',
        '....#oo#.#oo#.......',
        '....#oo#.#oo#.......',
        '....#oo#.#oo#.......',
        '....#oo#.#oo#.......',
        '...##o+#.#+o##......',
        '..#+oo+#.#+oo+#.....',
        '..######.######.....',
    )),
    'pose_raised_drape': (7, 10, (
        '.........ooo#.......',
        '.......#+ooo#.......',
        '......#+oo#o#.......',
        '.....#+oo#oo#.......',
        '....#+oo#oo+#.......',
        '....#oo#oo+o#.......',
        '....#o#oo+oo#.......',
        '....##oo+oo##.......',
        '....#o+o#o+o#.......',
        '....#o+o#o+o#.......',
        '....#o+o#o+o#.......',
        '....#+oo#+oo#.......',
        '...#o+o#o+o#o#......',
        '...#o+o#o+o#o#......',
        '...#o+o#o+o#o#......',
        '...#o+o#o+o#o#......',
        '...###########......',
    )),
    # Side view facing right, down on one knee, hand on the forward knee.
    'pose_kneeling': (4, 5, (
        '............###.........',
        '...........#+++#........',
        '..........#+oooo#.......',
        '..........#+ooooo#......',
        '..........#ooooo#.......',
        '...........#ooo#........',
        '...........#ooo#........',
        '..........#ooooo#.......',
        '.........#+o#+o#o#......',
        '.........#+o#+o#o#......',
        '.........#+o#+o#o#......',
        '.........#+o#+oo#o#.....',
        '.........#+oo#+oo##.....',
        '.........#+ooo#+ooo##...',
        '.........#ooooo##+ooo#..',
        '.........#ooo##+++++##..',
        '........#ooo+#oooooooo#.',
        '........#oo+#.#oooooo+#.',
        '........#oo+#..###+oo#..',
        '........#oo+#....#+oo#..',
        '........#oo+#....#+oo#..',
        '........#oo+#....#+oo#..',
        '........#oo+#....#+oo#..',
        '.######.#oo+#....#+oo#..',
        '#+ooooo##oo+#....#+oo#..',
        '#ooooooooo+#....#+oooo+#',
        '###########.....########',
    )),
    'pose_kneeling_drape': (4, 12, (
        '..........###...........',
        '.........#+o#...........',
        '.........#+o#...........',
        '........#+oo#...........',
        '........#+oo#...........',
        '.......#+ooo#...........',
        '.......#+o#o#...........',
        '.......#+o#o#...........',
        '......#+oo#o#...........',
        '......#+o#oo#...........',
        '.....#+oo#oo#...........',
        '.....#+o#oo+#...........',
        '....#+oo#oo+#...........',
        '....#+o#oo+o#...........',
        '...#+oo#oo+o#...........',
        '...#+o#oo+oo#...........',
        '..#+oo#oo+oo#...........',
        '..#+o#oo+ooo#...........',
        '.#+oo#oo+ooo#...........',
        '.############...........',
    )),
    # Side view facing right: a rider on a standing horse.
    'pose_riding': (0, 1, (
        '.............###................',
        '............#++o#...............',
        '............#+ooo#..............',
        '............#oooo#..............',
        '.............#oo#...............',
        '...........##ooo##..............',
        '..........#+ooooo+#.............',
        '..........#+o#oo#o#......#.#....',
        '..........#+o#+o#o#.....#o#o#...',
        '..........#oo#+oo###...#+ooo#...',
        '..........#oo##+ooo+#.#+oooo##..',
        '...........#ooo####..#+oo#ooo+#.',
        '...........#oooo#...#+oooooooo#.',
        '...........#o+ooo#.#+ooo###ooo#.',
        '....####..#oo#+oo##+ooo#...###..',
        '...#++++###oo#+oo#+oooo#........',
        '..#o#+ooooooo#+o#ooooo#.........',
        '.#o##ooooooooo#+o#oooo#.........',
        '.#o##ooooooooo#+o#oooo#.........',
        '.#o#.#oooooooo#+o#ooo#..........',
        '.#o#.#-ooooooo#++o#o-#..........',
        '.#o#.#--oooooo####---#..........',
        '.#o#..#--##-------##-#..........',
        '..#...#o-#.####-##o-#...........',
        '......#o-#..#-#..#o-#...........',
        '......#o#...#-#..#o#............',
        '......#o#...#-#..#o#............',
        '......#o#...#-#..#o#............',
        '......#o#...#-#..#o#............',
        '.....#+o#..#--#.#+o#............',
        '.....####..####.####............',
    )),
    'pose_riding_drape': (0, 6, (
        '...........###......',
        '..........#+o#......',
        '..........#+o#......',
        '.........#+oo#......',
        '.........#+oo#......',
        '........#+ooo#......',
        '.......#+o#oo#......',
        '......#+oo#o#.......',
        '.....#+oo#oo#.......',
        '....#+oo#oo+#.......',
        '...#+oo#oo+o#.......',
        '...##########.......',
    )),
    'figurine_standing': (12, 15, (
        '...+o...',
        '..+oo#..',
        '..ooo#..',
        '...o#...',
        '.+oooo#.',
        '+ooooo##',
        'o#ooo#o#',
        'o#ooo#o#',
        '..ooo#..',
        '..o#o#..',
        '..o#o#..',
        '..o#o#..',
        '++++++++',
        'oooooo-#',
        '-----###',
    )),
    'figurine_seated': (12, 17, (
        '...+o...',
        '..+oo#..',
        '..ooo#..',
        '...o#...',
        '.+oooo#.',
        '+ooooo##',
        'o#ooo#o#',
        '#+oooo+#',
        '=#o=o#==',
        '=#o=o#==',
        '++++++++',
        'oooooo-#',
        '-----###',
    )),
    'figurine_raised': (12, 13, (
        '......o#',
        '......o#',
        '...+o.o#',
        '..+oo#o#',
        '..ooo#o#',
        '...o#o#.',
        '.+oooo#.',
        '+oooo#..',
        'o#ooo#..',
        'o#ooo#..',
        '..ooo#..',
        '..o#o#..',
        '..o#o#..',
        '..o#o#..',
        '++++++++',
        'oooooo-#',
        '-----###',
    )),
    'figurine_kneeling': (11, 17, (
        '....+o....',
        '...+ooo...',
        '...ooo#...',
        '....o#....',
        '...+oo#...',
        '...+o#oo..',
        '...oooooo#',
        '..+o#..o#.',
        '..oo#..o#.',
        'ooo#...oo#',
        '++++++++++',
        'oooooooo-#',
        '-------###',
    )),
    'figurine_riding': (9, 13, (
        '.....+o.......',
        '....+oo#......',
        '.....o#.......',
        '....+oo#...+.+',
        '....+o#o#.+oo#',
        '....oo#..+o#oo',
        '.++++oo#+oo#..',
        '+o#ooo#oooo#..',
        'o#oooooooo#...',
        'o.o#-##-o#....',
        '..o#.-#.o#....',
        '..o#.-#.o#....',
        '.++++++++++++.',
        '.oooooooooo-#.',
        '.---------###.',
    )),
}

ORDER = ('pose_seated', 'pose_seated_drape', 'pose_raised', 'pose_raised_drape',
         'pose_kneeling', 'pose_kneeling_drape', 'pose_riding', 'pose_riding_drape',
         'figurine_standing', 'figurine_seated', 'figurine_raised',
         'figurine_kneeling', 'figurine_riding')


def draw(name):
    left, top, rows = STAMPS[name]
    img = Image.new('RGBA', (S, S))
    for y, row in enumerate(rows):
        for x, ch in enumerate(row):
            if ch != '.':
                g = GREY[ch]
                img.putpixel((left + x, top + y), (g, g, g, 255))
    return img


def write_dmi(path, states):
    cols = 5
    rows = (len(states) + cols - 1) // cols
    sheet = Image.new('RGBA', (S * cols, S * rows))
    text = '# BEGIN DMI\nversion = 4.0\n\twidth = %d\n\theight = %d\n' % (S, S)
    for i, (name, img) in enumerate(states.items()):
        sheet.paste(img, ((i % cols) * S, (i // cols) * S))
        text += 'state = "%s"\n\tdirs = 1\n\tframes = 1\n' % name
    text += '# END DMI\n'
    meta = PngImagePlugin.PngInfo()
    meta.add_text('Description', text, zip=True)
    sheet.save(path, format='PNG', pnginfo=meta, optimize=True)


def tint(img, colour):
    """What BYOND's `color` does: multiply every channel."""
    out = img.copy()
    px = out.load()
    for y in range(S):
        for x in range(S):
            r, g, b, a = px[x, y]
            px[x, y] = (r * colour[0] // 255, g * colour[1] // 255, b * colour[2] // 255, a)
    return out


def preview(states, out, scale=4):
    """Every state at 4x and 1x on a dark and a light ground, then tinted demos."""
    tiles = list(states.items())
    for label, colour in (('marble', (240, 240, 232)), ('stone', (150, 150, 150)),
                          ('bronze', (205, 127, 50)), ('gold', (240, 200, 60))):
        for pose in ('seated', 'raised', 'kneeling', 'riding'):
            base = tint(states['pose_' + pose], colour)
            base.alpha_composite(tint(states['pose_%s_drape' % pose], colour))
            tiles.append(('%s %s + drape' % (label, pose), base))
    for label, colour in (('bronze', (205, 127, 50)), ('gold', (240, 200, 60))):
        for name in ORDER[8:]:
            tiles.append(('%s %s' % (label, name[9:]), tint(states[name], colour)))
    grounds = ((34, 34, 40, 255), (196, 188, 170, 255))
    per, cell, label_h = 4, S * scale, 14
    cw, ch = cell * 2 + 8, cell + label_h + S + 8
    img = Image.new('RGBA', (per * cw, ((len(tiles) + per - 1) // per) * ch), (70, 70, 76, 255))
    d = ImageDraw.Draw(img)
    for i, (name, tile) in enumerate(tiles):
        x0, y0 = (i % per) * cw, (i // per) * ch
        for j, ground in enumerate(grounds):
            d.rectangle((x0 + j * cell, y0, x0 + j * cell + cell - 1, y0 + cell + label_h + S + 3), fill=ground)
            img.alpha_composite(tile.resize((cell, cell), Image.NEAREST), (x0 + j * cell, y0))
            img.alpha_composite(tile, (x0 + j * cell + cell // 2 - S // 2, y0 + cell + label_h))
        d.text((x0 + 3, y0 + cell), name, fill=(255, 255, 255, 255))
    img.save(out)


def main(argv):
    states = {name: draw(name) for name in ORDER}
    write_dmi(OUT, states)
    print('wrote', OUT.relative_to(ROOT), 'with', len(states), 'states')
    if '--preview' in argv:
        preview(states, argv[argv.index('--preview') + 1])


if __name__ == '__main__':
    main(sys.argv[1:])
