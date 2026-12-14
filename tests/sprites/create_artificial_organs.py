"""Scripted 32px art for the artificial organs and implants.

It writes icons/obj/artificial_organs.dmi (32x32, loose items, dirs = 1).
Run with Pillow from the repository root:

    python3 tests/sprites/create_artificial_organs.py [--check] [--preview sheet.png]

Three states are adapted from /tg/station 13's cybernetic organs, which
belong to the same family as the natural heart and kidneys in
icons/obj/surgery.dmi. Their pixels are read from
tests/sprites/sources/tgstation_organs.dmi, an unchanged copy of tgstation
`icons/obj/medical/organs/organs.dmi` (master, fetched 2026-12-14, SHA-256
966c5caf0fb46d573628915f5f0322f7d7c2ac6ee466e202f9056ce8e4b56c8c, checked on
every run). That art is by the /tg/station 13 contributors under CC BY-SA
3.0, and these three states stay under CC BY-SA 3.0 (ShareAlike); see
icons/obj/ATTRIBUTION.md.

- artificial_heart: tgstation `heart-c-on`, all 4 frames with its delays
  (4,2,4,2) - a small sealed metal pump with a turning status window and a
  blue and a red blood port. Changed: a 5px dark grey driveline cable is
  added, leaving the bottom between the ports.
- artificial_heart_off: tgstation `heart-c-off`. Changed: the same driveline
  is added and the status window is blacked out, so a stopped heart can be
  told from a running one in a still picture.
- artificial_kidneys: tgstation `kidneys-c`, unchanged pixel for pixel - a
  pair of grey filter units with pale tubes between them and a blue and a
  red port on each outer side.

The other four states are original: every pixel comes from the fixed palette
and the character grids placed in this file, with no external, traced or
generated artwork, under the same terms as the rest of Civ13's art.
tgstation has no pacemaker or glass eye, and its `ears-c` (a whole
mechanical ear) and `eyes_cyber` (robot eyeballs trailing wires) are not the
real devices these two implants are.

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

--check verifies the committed sheet against this script, --preview writes
an 8x review sheet of every frame beside the natural heart, kidneys and
eyes. To change the look, edit this script and rerun it; do not hand-edit
the DMI.
"""
import hashlib
import re
import sys
from pathlib import Path

from PIL import Image, ImageDraw, PngImagePlugin

ROOT = Path(__file__).resolve().parents[2]
S = 32
COLS = 4
DMI = 'icons/obj/artificial_organs.dmi'
NATURAL = 'icons/obj/surgery.dmi'
# unchanged copy of tgstation icons/obj/medical/organs/organs.dmi (CC BY-SA 3.0)
TG = 'tests/sprites/sources/tgstation_organs.dmi'
TG_SHA256 = '966c5caf0fb46d573628915f5f0322f7d7c2ac6ee466e202f9056ce8e4b56c8c'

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
}

def grid(x0, y0, rows, pal=PAL):
    """Place a character grid with its top-left cell at (x0, y0); '.' is clear."""
    im = Image.new('RGBA', (S, S))
    for dy, row in enumerate(rows):
        for dx, ch in enumerate(row):
            if ch != '.':
                im.putpixel((x0 + dx, y0 + dy), rgba(pal[ch]))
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


def tg_states():
    """{state: ([frames], [delays])} of the tgstation source sheet."""
    data = (ROOT / TG).read_bytes()
    if hashlib.sha256(data).hexdigest() != TG_SHA256:
        sys.exit('%s is not the recorded tgstation organs.dmi' % TG)
    im = Image.open(ROOT / TG)
    text = im.info['Description']
    im = im.convert('RGBA')
    cols, out, i = im.width // S, {}, 0
    for part in re.split(r'^state = ', text, flags=re.M)[1:]:
        name = re.match(r'"(.*)"', part).group(1)
        dirs = int(re.search(r'\bdirs = (\d+)', part).group(1))
        count = int(re.search(r'\bframes = (\d+)', part).group(1))
        delay = re.search(r'\bdelay = ([\d.,]+)', part)
        if dirs == 1 and name not in out:
            frames = [im.crop(((n % cols) * S, (n // cols) * S, (n % cols + 1) * S, (n // cols + 1) * S))
                      for n in range(i, i + count)]
            out[name] = (frames, delay.group(1).split(',') if delay else [])
        i += dirs * count
    return out


# the driveline added to the tgstation heart, in two greys of its own palette
DRIVELINE = (((16, 20), '#4e4c55'), ((16, 21), '#4e4c55'), ((17, 22), '#4e4c55'),
             ((18, 22), '#353535'), ((19, 23), '#353535'))
# heart-c-off status window colours -> blacked out
WINDOW_OFF = {'#6d6d7a': '#353535', '#939393': '#4e4c55'}


def rgba(colour):
    return tuple(bytes.fromhex(colour[1:])) + (255,)


def tg_heart(frame, off=False):
    frame = frame.copy()
    if off:
        swap = {rgba(a): rgba(b) for a, b in WINDOW_OFF.items()}
        for y in range(15, 18):
            for x in range(15, 18):
                frame.putpixel((x, y), swap[frame.getpixel((x, y))])
    for xy, colour in DRIVELINE:
        assert frame.getpixel(xy)[3] == 0
        frame.putpixel(xy, rgba(colour))
    return frame


def states():
    """[(state, [frames], [delays])] in sheet order."""
    tg = tg_states()
    beat, delays = tg['heart-c-on']
    return [
        ('glass_eyes', [glass_eyes()], []),
        ('pacemaker', [pacemaker()], []),
        ('cochlear_implant', [cochlear_implant()], []),
        ('retinal_implant', [retinal_implant()], []),
        ('artificial_heart', [tg_heart(f) for f in beat], delays),
        ('artificial_heart_off', [tg_heart(tg['heart-c-off'][0][0], off=True)], []),
        ('artificial_kidneys', [tg['kidneys-c'][0][0]], []),
    ]


def write_sheet(path, sts):
    cells = [f for _, frames, _ in sts for f in frames]
    sheet = Image.new('RGBA', (COLS * S, -(-len(cells) // COLS) * S))
    for i, f in enumerate(cells):
        sheet.paste(f, ((i % COLS) * S, (i // COLS) * S))
    text = '# BEGIN DMI\nversion = 4.0\n\twidth = 32\n\theight = 32\n'
    for name, frames, delays in sts:
        text += 'state = "%s"\n\tdirs = 1\n\tframes = %d\n' % (name, len(frames))
        if delays:
            text += '\tdelay = %s\n' % ','.join(delays)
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
    """Every frame at 8x and 1x, with the natural organs beside them; not a screenshot."""
    natural = read_states(NATURAL)
    cells = [(n if len(fs) == 1 else '%s %d/%d' % (n, k + 1, len(fs)), f)
             for n, fs, _ in states() for k, f in enumerate(fs)]
    cells += [('%s (natural)' % n, natural[n]) for n in ('heart-on', 'kidneys', 'eyes')]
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
