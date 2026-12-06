"""Original hand-placed 32px art for the clockwork turnspit.

Every pixel comes from the fixed palette and the coordinates and small shading
rules in this file; there is no external, traced or generated artwork.
Released under Civ13's AGPL-3.0 licence. Run with Pillow from the repository
root:

    python3 tests/sprites/create_turnspit.py [--check] [--preview sheet.png]

It writes icons/obj/turnspit.dmi. The turnspit is built over a campfire or
fire pit on the same tile, so every state is an overlay: two forked iron
uprights at the tile edges, an iron spit rod between them and a brass
clockwork jack on the right upright. The lower middle of the tile stays fully
transparent so the fire underneath shows through. One direction per state:

- turnspit: idle, empty spit.
- turnspit_turning: 4 frames, delay 2 each. The two spit forks go round the
  rod, the jack's winding key turns and its fly governor spins.
- turnspit_meat: idle, a roast leg joint on the spit.
- turnspit_meat_turning: 4 frames, delay 2 each. As turnspit_turning, with
  the glossy highlight travelling down the joint as it turns.

`--check` verifies the committed sheet without writing; `--preview <png>`
writes a 4x review sheet, with each state also laid over the lit fireplace
from icons/obj/kitchen.dmi. To change the look, edit this script and rerun it;
do not hand-edit the DMI.
"""
import math
import sys
from pathlib import Path
from PIL import Image, PngImagePlugin

ROOT = Path(__file__).resolve().parents[2]
DMI = ROOT / 'icons/obj/turnspit.dmi'
FIRE_DMI = ROOT / 'icons/obj/kitchen.dmi'
S = 32
TURN_DELAYS = [2, 2, 2, 2]

PAL = {
    # iron, dark to light (the mortar and pestle greys)
    'K': '#27272b', 'D': '#56565b', 'M': '#7c7d82', 'L': '#a1a2a6', 'H': '#c8c9cc',
    # brass, dark to light
    'q': '#3d2a08', 'b': '#7a5814', 'B': '#b08526', 'y': '#d9b445', 'Y': '#f4e08c',
    # roast meat, dark to light
    'o': '#2a1208', 'd': '#5e2c12', 'm': '#8a4a1e', 'l': '#b06a2c', 'h': '#dc9c4c', 'w': '#f8dca0',
    # bone end
    't': '#f1e8cc', 'T': '#b3a47c',
}

ROD_Y = 10          # top row of the two-row rod
MEAT_CX, MEAT_CY = 12.6, ROD_Y + 0.5
MEAT_RX, MEAT_RY = 6.6, 5.6

# The left upright: a forked post on a small foot. The rod lies in the fork.
UPRIGHT = [
    'K...K',   # 7
    'KL.KD',   # 8
    'KL.KD',   # 9
    'KM.KD',   # 10  rod passes here
    'KM.KD',   # 11
    'KMKKD',   # 12
    'KLMDK',   # 13
    '.KLDK',   # 14
    '.KLDK',   # 15
    '.KLDK',   # 16
    '.KLDK',   # 17
    '.KLDK',   # 18
    '.KLDK',   # 19
    '.KLDK',   # 20
    '.KLDK',   # 21
    '.KLDK',   # 22
    '.KLDK',   # 23
    '.KLDK',   # 24
    '.KLDK',   # 25
    '.KLDK',   # 26
    '.KLDK',   # 27
    'KKLDKK',  # 28
    'KLMDDK',  # 29
    'KKKKKK',  # 30
]
UPRIGHT_Y = 7
LEFT_X = 1
# The right upright shows only below the jack that is bolted to it.
RIGHT_POST = ['KLDK'] * 11 + ['KKLDKK', 'KLMDDK', 'KKKKKK']
RIGHT_POST_Y = 17
RIGHT_X = 25

# The jack: a brass box with iron corner straps. The key hole is at its centre.
JACK = [
    '.qqqqqqqq.',   # 6
    'qYYyyyyyBq',   # 7
    'qYyyyyyBBq',   # 8
    'qyyBBBBBbq',   # 9
    'qyBBBBBBbq',   # 10
    'qyBBBBBBbq',   # 11
    'qyBBBBBBbq',   # 12
    'qyBBBBBbbq',   # 13
    'qBBBBbbbbq',   # 14
    'qBbbbbbbbq',   # 15
    '.qqqqqqqq.',   # 16
]
JACK_X, JACK_Y = 21, 6
KEY_CX, KEY_CY = 26, 11
# Winding key seen end on: a flat bow that turns an eighth of a turn a frame,
# which reads as steady turning because the bow is symmetrical.
KEY = [
    [(-2, 0), (-1, 0), (1, 0), (2, 0)],
    [(-2, -2), (-1, -1), (1, 1), (2, 2)],
    [(0, -2), (0, -1), (0, 1), (0, 2)],
    [(2, -2), (1, -1), (-1, 1), (-2, 2)],
]
# Fly governor on top of the jack, seen from the side: the arm swings round
# its stem, so its two weights close in, cross and open out again.
FLY_X, FLY_Y = 26, 2
FLY_REACH = [3, 2, 0, 2]

# Spit forks either side of where the joint sits: up, towards the viewer,
# down, then hidden behind the rod.
FORK_X = (8, 20)


def rgba(ch):
    c = PAL[ch]
    return (int(c[1:3], 16), int(c[3:5], 16), int(c[5:7], 16), 255)


def stamp(im, x, y, rows):
    px = im.load()
    for j, row in enumerate(rows):
        for i, ch in enumerate(row):
            if ch != '.':
                px[x + i, y + j] = rgba(ch)


def rod(im, step):
    px = im.load()
    for x in range(0, JACK_X):
        px[x, ROD_Y] = rgba('H' if x < 12 else 'L')
        px[x, ROD_Y + 1] = rgba('D')
        px[x, ROD_Y + 2] = rgba('K')
    px[0, ROD_Y] = px[0, ROD_Y + 1] = rgba('K')   # blunt end
    for n, x in enumerate(FORK_X):
        pos = (step + 2 * n) % 4   # the two forks sit on opposite sides of the rod
        if pos == 0:
            px[x, ROD_Y - 3] = rgba('K')
            px[x, ROD_Y - 2] = rgba('L')
            px[x, ROD_Y - 1] = rgba('M')
            px[x - 1, ROD_Y - 1] = px[x + 1, ROD_Y - 1] = rgba('K')
        elif pos == 1:
            px[x, ROD_Y] = rgba('K')
            px[x, ROD_Y + 1] = rgba('H')
            px[x - 1, ROD_Y + 1] = px[x + 1, ROD_Y + 1] = rgba('K')
        elif pos == 2:
            px[x, ROD_Y + 2] = rgba('M')
            px[x, ROD_Y + 3] = rgba('D')
            px[x, ROD_Y + 4] = rgba('K')
            px[x - 1, ROD_Y + 2] = px[x + 1, ROD_Y + 2] = rgba('K')
        else:
            px[x, ROD_Y] = rgba('M')
            px[x, ROD_Y + 1] = rgba('K')


def meat(im, step):
    """A roast leg joint, thick end left. `step` moves the gloss down a quarter turn."""
    px = im.load()

    def inside(x, y):
        dx = (x - MEAT_CX) / MEAT_RX
        ry = MEAT_RY * (1.0 - 0.45 * max(0.0, dx))   # tapers towards the bone
        return dx ** 2 + ((y - MEAT_CY) / ry) ** 2 <= 1.0

    gloss_y = MEAT_CY + MEAT_RY * math.sin(math.radians((-40, -13, 13, 40)[step]))
    for y in range(S):
        for x in range(S):
            if not inside(x, y):
                continue
            edge = not all(inside(x + i, y + j) for i, j in ((1, 0), (-1, 0), (0, 1), (0, -1)))
            if edge:
                px[x, y] = rgba('o')
                continue
            # steady light from the upper left ...
            v = 2.6 - (y - MEAT_CY) * 0.22 - (x - MEAT_CX) * 0.10
            # ... plus the wet band that goes round with the joint
            dist = abs(y - gloss_y)
            if dist < 0.8 and abs(x - MEAT_CX + 1.5) < 3.2:
                v += 2.0
            elif dist < 1.8 and abs(x - MEAT_CX + 1.5) < 4.2:
                v += 0.8
            # the seared side follows half a turn behind the gloss
            if abs(y - (2 * MEAT_CY - gloss_y)) < 1.2 and (x + y) % 3:
                v -= 0.9
            px[x, y] = rgba('dmlhw'[max(0, min(4, int(round(v)) - 1))])
    # the sawn bone end sticks out of the thin end, around the rod
    bx = int(MEAT_CX + MEAT_RX) + 1
    stamp(im, bx, ROD_Y - 2, ['oo', 'tt', 'tT', 'tT', 'TT', 'oo'])
    px[bx + 2, ROD_Y - 1] = px[bx + 2, ROD_Y + 2] = rgba('o')


def jack(im, step):
    px = im.load()
    stamp(im, JACK_X, JACK_Y, JACK)
    for dx, dy in KEY[step]:
        px[KEY_CX + dx, KEY_CY + dy] = rgba('K')
    px[KEY_CX, KEY_CY] = rgba('H')
    # governor stem and weights
    for y in range(FLY_Y, JACK_Y):
        px[FLY_X, y] = rgba('D')
    px[FLY_X, FLY_Y - 1] = rgba('K')
    reach = FLY_REACH[step]
    for x in range(FLY_X - reach, FLY_X + reach + 1):
        px[x, FLY_Y] = rgba('M')
    if reach:
        for side in (-1, 1):
            x = FLY_X + side * reach
            px[x, FLY_Y] = rgba('K')
            px[x, FLY_Y + 1] = rgba('Y' if side < 0 else 'B')
            px[x, FLY_Y + 2] = rgba('q')
    else:
        px[FLY_X, FLY_Y + 1] = rgba('Y')
        px[FLY_X, FLY_Y + 2] = rgba('q')


def frame(step, with_meat):
    im = Image.new('RGBA', (S, S))
    stamp(im, RIGHT_X, RIGHT_POST_Y, RIGHT_POST)
    rod(im, step)
    stamp(im, LEFT_X, UPRIGHT_Y, UPRIGHT)   # the near fork prong crosses the rod
    px = im.load()
    for y in (ROD_Y, ROD_Y + 1):            # ... and the rod shows in the gap
        px[LEFT_X + 2, y] = rgba('H' if y == ROD_Y else 'D')
    if with_meat:
        meat(im, step)
    jack(im, step)
    return im


def build():
    return [
        ('turnspit', [frame(0, False)], None),
        ('turnspit_turning', [frame(i, False) for i in range(4)], TURN_DELAYS),
        ('turnspit_meat', [frame(1, True)], None),
        ('turnspit_meat_turning', [frame(i, True) for i in range(4)], TURN_DELAYS),
    ]


def description(states):
    lines = ['# BEGIN DMI', 'version = 4.0', '\twidth = %d' % S, '\theight = %d' % S]
    for name, frames, delays in states:
        lines += ['state = "%s"' % name, '\tdirs = 1', '\tframes = %d' % len(frames)]
        if delays:
            lines.append('\tdelay = %s' % ','.join(str(d) for d in delays))
    return '\n'.join(lines + ['# END DMI', ''])


def write_dmi(path, states, cols=5):
    frames = [f for _, fs, _ in states for f in fs]
    sheet = Image.new('RGBA', (cols * S, -(-len(frames) // cols) * S))
    for i, f in enumerate(frames):
        sheet.paste(f, ((i % cols) * S, (i // cols) * S))
    meta = PngImagePlugin.PngInfo()
    meta.add_text('Description', description(states), zip=True)
    path.parent.mkdir(parents=True, exist_ok=True)
    sheet.save(path, format='PNG', pnginfo=meta, optimize=True)


def check(states, cols=5):
    im = Image.open(DMI)
    if im.info.get('Description') != description(states):
        sys.exit('%s metadata is stale; rerun %s' % (DMI.relative_to(ROOT), Path(__file__).name))
    im = im.convert('RGBA')
    frames = [f for _, fs, _ in states for f in fs]
    for i, f in enumerate(frames):
        x, y = (i % cols) * S, (i // cols) * S
        if im.crop((x, y, x + S, y + S)).tobytes() != f.tobytes():
            sys.exit('%s pixels are stale; rerun %s' % (DMI.relative_to(ROOT), Path(__file__).name))
    print('%s matches %s (%s)' % (DMI.relative_to(ROOT), Path(__file__).name, ', '.join(n for n, _, _ in states)))


def fire_frames():
    """The four frames of the lit fireplace the turnspit is built over."""
    im = Image.open(FIRE_DMI)
    idx = 0
    for block in im.info['Description'].split('state = ')[1:]:
        name = block.split('"')[1]
        n = 1
        for line in block.splitlines()[1:]:
            key, _, val = line.strip().partition(' = ')
            if key in ('dirs', 'frames'):
                n *= int(val)
        if name == 'fireplace_on':
            rgba_im, cols = im.convert('RGBA'), im.width // S
            return [rgba_im.crop(((i % cols) * S, (i // cols) * S, (i % cols) * S + S, (i // cols) * S + S))
                    for i in range(idx, idx + n)]
        idx += n
    sys.exit('fireplace_on not found in %s' % FIRE_DMI)


def preview(states, out):
    """Review sheet of the actual sprite pixels at 4x; not a gameplay screenshot.

    One row per state, alone and then over the lit fireplace."""
    z, pad = 4, 8
    back = (96, 128, 72, 255)
    fire = fire_frames()
    cell = S * z + pad
    img = Image.new('RGBA', (pad + 8 * cell + pad, pad + len(states) * cell), (60, 60, 64, 255))
    for row, (_, frames, _) in enumerate(states):
        for col, f in enumerate(frames):
            for over_fire in (False, True):
                tile = Image.new('RGBA', (S, S), back)
                if over_fire:
                    tile.alpha_composite(fire[col % len(fire)])
                tile.alpha_composite(f)
                x = pad + (col + (4 if over_fire else 0)) * cell + (pad if over_fire else 0)
                img.paste(tile.resize((S * z, S * z), Image.NEAREST), (x, pad + row * cell))
    Path(out).parent.mkdir(parents=True, exist_ok=True)
    img.save(out)


if __name__ == '__main__':
    new = build()
    if '--check' in sys.argv:
        check(new)
    else:
        write_dmi(DMI, new)
    if '--preview' in sys.argv:
        preview(new, sys.argv[sys.argv.index('--preview') + 1])
