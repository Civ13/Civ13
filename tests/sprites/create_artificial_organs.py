"""Original scripted 32px art for the artificial organs and implants.

Every pixel comes from the fixed palette and the character grids placed in
this file; there is no external, traced or generated artwork. The items are
drawn small and centred, at the scale of the natural organs in
icons/obj/surgery.dmi ("heart-on", "kidneys", "eyes"), so they read as the
same family. Released under Civ13's AGPL-3.0 licence. Run with Pillow from
the repository root:

    python3 tests/sprites/create_artificial_organs.py [--check] [--preview sheet.png]

It writes icons/obj/artificial_organs.dmi (32x32, loose items, dirs = 1):

- glass_eyes: a pair of hand-blown glass eyes of the 1500s-1800s - white
  glass globes with a painted blue iris, a dark pupil and a glossy highlight.
- pacemaker: a 1960s-80s pulse generator - a rounded polished titanium case,
  a clear header block with two connector ports and one thin insulated lead
  curling round the case to its electrode tip.
- cochlear_implant: a flat round silicone receiver coil with its magnet, a
  small titanium electronics body and a thin electrode lead that curls into
  a spiral tip.
- retinal_implant: a tiny electrode array chip with gold contacts on a thin
  gold ribbon cable that runs to a small round titanium receiver.
- artificial_heart: a total artificial heart - two rounded pale polymer
  ventricle chambers showing a blush of blood through the plastic, four
  short metal valve connectors on top and a driveline tube leaving the
  bottom.
- artificial_heart_off: the same heart stopped - dull grey plastic, no
  blush, tarnished connectors.
- artificial_kidneys: a pair of compact bean-shaped implantable kidney units
  in pale polymer with a titanium cap, each with a blue and a red tube port
  on its inner side.

--check verifies the committed sheet against this script, --preview writes
an 8x review sheet of every state beside the natural heart, kidneys and
eyes. To change the look, edit this script and rerun it; do not hand-edit
the DMI.
"""
import re
import sys
from pathlib import Path

from PIL import Image, ImageDraw, PngImagePlugin

ROOT = Path(__file__).resolve().parents[2]
S = 32
COLS = 4
DMI = 'icons/obj/artificial_organs.dmi'
NATURAL = 'icons/obj/surgery.dmi'

PAL = {
    # shared dark outline
    'o': '#3b4046',
    # glass eyes: white glass, its shade, the painted iris and pupil
    'W': '#f4f3ea', 'w': '#d6d7d0', 'x': '#a3a8a8', 'X': '#74797c',
    'i': '#3f7fb5', 'I': '#28527f', 'u': '#15181c', 'h': '#ffffff',
    # polished titanium and steel
    'T': '#c9ced3', 't': '#eef1f3', 'M': '#9aa1a8', 'm': '#6c737b', 'n': '#4d535a',
    # clear header block and its connector ports
    'C': '#cfe6ee', 'c': '#9dc3d1', 'g': '#39424a',
    # insulated lead, its shade and the platinum electrode tip
    'l': '#e9edf0', 'L': '#aab4bd', 'e': '#f3d98a',
    # silicone coil housing and the magnet
    'S': '#e3dccb', 's': '#b9b19d', 'k': '#8c8573', 'K': '#55595f',
    # retinal array: dark substrate, gold contacts, gold ribbon
    'd': '#2f3b46', 'G': '#f0c64a', 'r': '#d9a233', 'R': '#a87620',
    # pale polymer of the heart and kidneys, its blush and shade
    'P': '#efe6d6', 'p': '#fbf7ee', 'q': '#d3c6b0', 'Q': '#a99c86', 'O': '#6f6657',
    'b': '#e9a9a0', 'B': '#d67f78',
    # driveline tube, port tubes
    'D': '#7d8a95', 'E': '#56616b', 'a': '#5d86c2', 'A': '#c2564e',
}

# the stopped heart: the same characters in dull, darker colours
OFF = dict(PAL, **{
    'P': '#a9a79d', 'p': '#c2c0b6', 'q': '#8a887f', 'Q': '#6a6962', 'O': '#45443f',
    'b': '#9a978d', 'B': '#84827a',
    'T': '#8b8f92', 't': '#a6aaad', 'M': '#6e7377', 'm': '#50555a', 'n': '#3b3f44',
    'D': '#5c6369', 'E': '#40464c',
})


def grid(x0, y0, rows, pal=PAL):
    """Place a character grid with its top-left cell at (x0, y0); '.' is clear."""
    im = Image.new('RGBA', (S, S))
    for dy, row in enumerate(rows):
        for dx, ch in enumerate(row):
            if ch != '.':
                im.putpixel((x0 + dx, y0 + dy), tuple(bytes.fromhex(pal[ch][1:])) + (255,))
    return im


def glass_eyes():
    return grid(8, 10, [
        '..ooo...........',
        '.oWWWo..........',
        'oWhWWWo.........',
        'oWWIiIx.........',
        'oWWiuix..ooo....',
        '.owIiIx.oWWWo...',
        '..oxxx.oWhWWWo..',
        '.......oWIiIWx..',
        '.......oWiuiwx..',
        '........oIiIx...',
        '.........xxx....',
    ])


def pacemaker():
    return grid(7, 11, [
        '...cCCCCc.........',
        '...CgCCgCllll.....',
        '..mMMMMMMm...ll...',
        '.mtTTTTTTMm....l..',
        '.mTtTTTTMMMm...l..',
        '.mTTTTTTMMMm..L...',
        '.mTTTTTMMMmn.l....',
        '.mMTTTMMMmmn.l....',
        '..mMMMMMmmn..L..e.',
        '...nnnnnnn....lle.',
    ])


def cochlear_implant():
    return grid(8, 8, [
        '..kkkkk.........',
        '.kSSSSSk........',
        'kSSsssSSk.......',
        'kSsKKKsSkmmmmm..',
        'kSsKMKsSmtTTTMm.',
        'kSsKKKsSmTTTMMm.',
        'kSSsssSSkmmmmml.',
        '.ksSSSsk......l.',
        '..kkkkk.......l.',
        '..............l.',
        '..........lL..l.',
        '.........l..l.L.',
        '.........l.e..l.',
        '.........L...l..',
        '..........lll...',
    ])


def retinal_implant():
    return grid(8, 8, [
        '.........ddddd..',
        '........dGdGdGd.',
        '........ddGdGdd.',
        '........dGdGdGd.',
        '........ddGdGdd.',
        '.........ddddd..',
        '........rR......',
        '.......rR.......',
        '......rR........',
        '.mmmmrR.........',
        'mtTTTMm.........',
        'mTsssTMm........',
        'mTsKsMMm........',
        'mTsssMMn........',
        '.mMMMMn.........',
        '..nnnn..........',
    ])


HEART = (9, 8, [
    '.mT.mT...mT.mT.',
    '.mM.mM...mM.mM.',
    '.OOOOOO.OOOOOO.',
    'OpPPPPqOpPPPPqO',
    'OpPbbPqOpPbbPqO',
    'OPbBBbqOPbBBbqO',
    'OPbBBbqOPbBBbqO',
    '.OPbbqQOqPbbQO.',
    '.OqPqqQOqqqqQO.',
    '..OqqQODOqqQO..',
    '...OOO.D.OOO...',
    '.......D.......',
    '.......DE......',
    '........DD.....',
    '..........D....',
])


def artificial_heart():
    return grid(*HEART)


def artificial_heart_off():
    return grid(*HEART, pal=OFF)


def artificial_kidneys():
    return grid(8, 11, [
        '..mmmm....mmmm..',
        '.mtTTMm..mtTTMm.',
        'OpPPPqO..OpPPPqO',
        'OPPPqO....OPPPqO',
        'OPPqOaa..aaOPPqO',
        'OPPqOAA..AAOPPqO',
        'OPPPqO....OPPPqO',
        'OPPPqqO..OPPPqqO',
        '.OqqqQO..OqqqQO.',
        '..OOOO....OOOO..',
    ])


def states():
    """[(state, frame)] in sheet order."""
    return [
        ('glass_eyes', glass_eyes()),
        ('pacemaker', pacemaker()),
        ('cochlear_implant', cochlear_implant()),
        ('retinal_implant', retinal_implant()),
        ('artificial_heart', artificial_heart()),
        ('artificial_heart_off', artificial_heart_off()),
        ('artificial_kidneys', artificial_kidneys()),
    ]


def write_sheet(path, sts):
    sheet = Image.new('RGBA', (COLS * S, -(-len(sts) // COLS) * S))
    for i, (_, f) in enumerate(sts):
        sheet.paste(f, ((i % COLS) * S, (i // COLS) * S))
    text = '# BEGIN DMI\nversion = 4.0\n\twidth = 32\n\theight = 32\n'
    for name, _ in sts:
        text += 'state = "%s"\n\tdirs = 1\n\tframes = 1\n' % name
    text += '# END DMI\n'
    meta = PngImagePlugin.PngInfo()
    meta.add_text('Description', text, zip=True)
    sheet.save(path, format='PNG', pnginfo=meta, optimize=True)


def read_states(rel):
    """{state: first frame} of a 32px DMI."""
    im = Image.open(ROOT / rel)
    text = im.info['Description']
    im = im.convert('RGBA')
    cols, out, i = im.width // S, {}, 0
    for name, dirs, frames in re.findall(r'state = "(.*?)"\n\tdirs = (\d+)\n\tframes = (\d+)', text):
        x, y = (i % cols) * S, (i // cols) * S
        out.setdefault(name, im.crop((x, y, x + S, y + S)))
        i += int(dirs) * int(frames)
    return out


def preview(out, z=8, pad=10):
    """Every state at 8x and 1x, with the natural organs beside them; not a screenshot."""
    natural = read_states(NATURAL)
    cells = states() + [('%s (natural)' % n, natural[n]) for n in ('heart-on', 'kidneys', 'eyes')]
    per_row = 4
    cell_w, cell_h = S * z + pad, 16 + S * z + 4 + S + pad
    img = Image.new('RGBA', (pad + per_row * cell_w, pad + -(-len(cells) // per_row) * cell_h), (58, 52, 46, 255))
    d = ImageDraw.Draw(img)
    for n, (label, f) in enumerate(cells):
        x, y = pad + (n % per_row) * cell_w, pad + (n // per_row) * cell_h
        d.text((x, y), label, fill=(235, 235, 220))
        d.rectangle((x, y + 16, x + S * z - 1, y + 15 + S * z), fill=(126, 124, 118, 255))
        img.alpha_composite(f.resize((S * z, S * z), Image.NEAREST), (x, y + 16))
        d.rectangle((x, y + 20 + S * z, x + S - 1, y + 19 + S * z + S), fill=(126, 124, 118, 255))
        img.alpha_composite(f, (x, y + 20 + S * z))
    img.save(out)


def check():
    """The committed sheet must be exactly what this script draws."""
    import tempfile
    with tempfile.TemporaryDirectory() as tmp:
        fresh = Path(tmp) / 'fresh.dmi'
        write_sheet(fresh, states())
        a, b = Image.open(fresh), Image.open(ROOT / DMI)
        same = (a.info.get('Description') == b.info.get('Description')
                and a.size == b.size
                and a.convert('RGBA').tobytes() == b.convert('RGBA').tobytes())
    print('%s: %s' % (DMI, 'ok' if same else 'differs from create_artificial_organs.py'))
    return 0 if same else 1


if __name__ == '__main__':
    if '--check' in sys.argv:
        sys.exit(check())
    write_sheet(ROOT / DMI, states())
    if '--preview' in sys.argv:
        preview(sys.argv[sys.argv.index('--preview') + 1])
