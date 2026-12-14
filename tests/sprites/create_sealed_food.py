"""Original hand-placed 32px art for sealed food (code/modules/1713/sealed_food.dm).

Every pixel comes from the fixed palettes and the character stamps in this
file (Pillow only); there is no external, traced or generated artwork. Light
falls from the upper left. Palette entries may carry an alpha byte
(#rrggbbaa) because two of the states are see-through overlays. Released
under Civ13's AGPL-3.0 licence. Run from the repository root:

    python3 tests/sprites/create_sealed_food.py [--preview sheet.png]

It rewrites icons/obj/sealed_food.dmi (32x32, one direction, one frame) with
these states, in this order:

- blank: fully transparent; the pack shows the sealed food as an underlay.
- vacuum_film: overlay for any food sprite - a clear bag filling the whole
  tile, with crimped heat-seal strips top and bottom, sheen streaks and corner
  wrinkles.
- wax_coat: overlay for a food sprite already tinted golden - glossy
  highlights, a faint amber rim and wax beads along the bottom.
- vacuum_roll: a roll of ribbed clear bags on a cardboard core, one end loose.
- vacuum_sealer: a countertop bar sealer, lid ajar over the dark seal bar,
  indicator light off.
- vacuum_sealer_on: the same with the lid pressed shut, the seal bar glowing
  and the indicator lit.

To change the look, edit this script and rerun it; do not hand-edit the DMI.
The output is the same on every run. The preview composites the overlays over
existing food icons from icons/obj/food/food.dmi.
"""
import re
import sys
from pathlib import Path
from PIL import Image, ImageChops, ImageDraw, PngImagePlugin

ROOT = Path(__file__).resolve().parents[2]
DMI = 'icons/obj/sealed_food.dmi'
FOOD_DMI = 'icons/obj/food/food.dmi'
S = 32
COLS = 3
WAX_TINT = (0xf2, 0xc9, 0x6a)


def rgb(h):
    """'#rrggbb' or '#rrggbbaa' to an RGBA tuple."""
    v = tuple(int(h[i:i + 2], 16) for i in range(1, len(h), 2))
    return v if len(v) == 4 else v + (255,)


def art(x, y, rows, pal):
    """Stamp rows at x, y; '.' and ' ' are left transparent."""
    im = Image.new('RGBA', (S, S))
    p = im.load()
    for j, row in enumerate(rows):
        for i, ch in enumerate(row):
            if ch not in '. ':
                p[x + i, y + j] = rgb(pal[ch])
    return im


# -------------------------------------------------------------- vacuum film
# 32 x 30 at 0, 1: the bag fills the tile edge to edge, so any 32px food sprite
# under it sits wholly inside. The seal strips take the top and bottom rows;
# sheen and wrinkles stay in the corners and the middle is left clear so the
# food shows through.
FILM_PAL = {
    'o': '#9fb6c8a0',                      # bag edge
    's': '#eef6fbb4', 'r': '#a9bfd0c8',    # heat-seal ribs
    'e': '#8ea6b9aa',                      # inner line of the seal
    'f': '#e6f2fa2c',                      # film near the edge
    'H': '#ffffff8c', 'g': '#f2f9ff50',    # sheen
    'w': '#7f97aa50',                      # wrinkle
}
FILM = [
    '.oooooooooooooooooooooooooooooo.',
    'osrsrsrsrsrsrsrsrsrsrsrsrsrsrsro',
    'osrsrsrsrsrsrsrsrsrsrsrsrsrsrsro',
    'oeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeo',
    'off....H.g................w.w.fo',
    'off...H.g..................w.wfo',
    'of...H.g....................w.fo',
    'of..H.g......................wfo',
    'of.H.g........................fo',
    'ofH.g.........................fo',
    'of.g..........................fo',
    'ofg...........................fo',
    'of............................fo',
    'of............................fo',
    'of............................fo',
    'of............................fo',
    'of............................fo',
    'of............................fo',
    'of...........................gfo',
    'of..........................g.fo',
    'of.........................g.Hfo',
    'ofw.......................g.H.fo',
    'of.w.....................g.H..fo',
    'ofw.w...................g.H...fo',
    'of.w.w.................g.H...ffo',
    'ofw.w.w.......w.......g.H...fffo',
    'oeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeo',
    'osrsrsrsrsrsrsrsrsrsrsrsrsrsrsro',
    'osrsrsrsrsrsrsrsrsrsrsrsrsrsrsro',
    '.oooooooooooooooooooooooooooooo.',
]

# ----------------------------------------------------------------- wax coat
# 12 x 12 at 10, 10. Small enough to stay on a typical food sprite: highlights
# upper left, a short shaded rim lower right, three beads of wax below.
WAX_PAL = {
    'W': '#fffdf0f0', 'c': '#fff3c4b4',    # specular streaks
    'y': '#f8dc86e6', 'a': '#b07c2ac8',    # wax bead, its shaded underside
    'r': '#8a5a1a46',                      # amber rim
}
WAX = [
    '...cWW......',
    '.cW.........',
    '.c.....c....',
    '......Wc....',
    '............',
    '..W.......r.',
    '.........rr.',
    '.cy.....r...',
    '.yy..c......',
    '.ya..yy.yc..',
    '.....yy.ya..',
    '.....ya.....',
]

# -------------------------------------------------------------- vacuum roll
# 17 x 13 at 8, 11. The roll lies on its side: the wound end with the brown
# core faces left, rib lines run round the body, and the loose bag hangs out
# at the lower right.
ROLL_PAL = {
    'o': '#3c4c5a',
    'W': '#fbfeffe6', 'L': '#dcebf2e6', 'l': '#bfd3dde6', 'd': '#9fb5c2e6', 'D': '#8098a8e6',
    'm': '#a8c0cce6', 'n': '#8ba3b0e6',    # rib lines, lit and shaded
    'E': '#cfe0e8', 'e': '#a9bfca',        # wound end
    'q': '#5d6f7c',                        # ring round the core
    'K': '#c99a62', 'k': '#7a5430',        # cardboard core
    'T': '#e4f1f6b4', 't': '#b5cbd6b4',    # loose end
    'u': '#5a6c7ac8',                      # loose end outline
}
ROLL = [
    '...ooooooooooo...',
    '.ooEEoWWLmLLmLLo.',
    'oEEEEEoWLmLLmLLlo',
    'oEEqqEEoLmLLmLllo',
    'oEqKkqEoLmLlmlldo',
    'oEqkkqeolmllmlldo',
    'oeeqqeeolnllnlddo',
    'oeeeeeolnllnlddDo',
    '.ooeeoollnllnddo.',
    '...oooooootTtTtu.',
    '.........utTtTtTu',
    '.........uTtTtTtu',
    '..........uuuuuuu',
]

# ------------------------------------------------------------ vacuum sealer
# 27 x 12 at 3, 12. Seen from the front and a little above: the lid on the
# left, the control panel on the right, the front face below and the cord
# leaving at the right. Off, the lid stands ajar over the dark seal bar; on,
# it is pressed down and the bar glows through the gap.
SEALER_PAL = {
    'o': '#3a3f46',
    'H': '#b9c0c4',                        # hinge edge
    'W': '#fafbf8', 'L': '#e9ece8', 'l': '#cfd5d3', 'd': '#aab2b3',   # lid
    'x': '#1c1f24', 'n': '#5a3a34',        # groove, cold seal bar
    'B': '#dde1de', 'b': '#bcc4c4', 'D': '#939c9f', 'F': '#757e82',   # front face
    'P': '#6d767c', 'p': '#4e565c',        # control panel
    'u': '#d9dee0', 'v': '#9aa4a9',        # buttons
    'G': '#3e4a44',                        # indicator, off
    'R': '#ff5a1e', 'r': '#ffb347', 'Q': '#ff7a2a50',   # indicator lit, its glow
    'g': '#ff8a2c', 'h': '#ffd27a', 'j': '#ff7a2a5a',   # hot seal bar, heat glow
    'k': '#2a2d32', 's': '#4a4f56',        # cord
}
SEALER = [
    '.oooooooooooooooooooooo....',
    'oHHHHHHHHHHHHHHHHoPPPPPo...',
    'oWWWWWWWWWWWWWWLLoPGPuPo...',
    'oWLLLLLLLLLLLLLLloPPPvPo...',
    'oLLLLLLLLLLLLLlldoPuPuPo...',
    'olllllllllllllddDoPvPvPo.k.',
    'oxxxxxxxxxxxxxxxxoppppposkk',
    'oxnnnnnnnnnnnnnnxoBBBBbok..',
    'oBBBBBBBBBBBBBBBBBBBBbbo...',
    'oBbbbbbbbbbbbbbbbbbbbDDo...',
    'oDDDDDDDDDDDDDDDDDDDDFFo...',
    '.oooooooooooooooooooooo....',
]
SEALER_ON = [
    '.oooooooooooooooooooooo....',
    'oHHHHHHHHHHHHHHHHoPQrQPo...',
    'oWWWWWWWWWWWWWWLLoQRRuPo...',
    'oWLLLLLLLLLLLLLLloPQQvPo...',
    'oLLLLLLLLLLLLLlldoPuPuPo...',
    'oLLLLLLLLLLLLllddoPvPvPo.k.',
    'olllllllllllllddDoppppposkk',
    'oxghghghghghghghxoBBBBbok..',
    'oBjjjjjjjjjjjjjjBBBBBbbo...',
    'oBbbbbbbbbbbbbbbbbbbbDDo...',
    'oDDDDDDDDDDDDDDDDDDDDFFo...',
    '.oooooooooooooooooooooo....',
]


def sealer_on():
    """The lit state: glow pixels sit over the opaque body, not over the ground."""
    body = dict(SEALER_PAL, Q=SEALER_PAL['P'], j=SEALER_PAL['B'])
    im = art(3, 12, SEALER_ON, body)
    glow = art(3, 12, [''.join(c if c in 'Qj' else '.' for c in row) for row in SEALER_ON],
               SEALER_PAL)
    im.alpha_composite(glow)
    return im


def build():
    return [
        ('blank', Image.new('RGBA', (S, S))),
        ('vacuum_film', art(0, 1, FILM, FILM_PAL)),
        ('wax_coat', art(10, 10, WAX, WAX_PAL)),
        ('vacuum_roll', art(8, 11, ROLL, ROLL_PAL)),
        ('vacuum_sealer', art(3, 12, SEALER, SEALER_PAL)),
        ('vacuum_sealer_on', sealer_on()),
    ]


def write_dmi(path, states):
    """Write a fresh DMI: one direction and one frame per state."""
    lines = ['# BEGIN DMI', 'version = 4.0', '\twidth = %d' % S, '\theight = %d' % S]
    sheet = Image.new('RGBA', (COLS * S, -(-len(states) // COLS) * S))
    for i, (name, frame) in enumerate(states):
        lines += ['state = "%s"' % name, '\tdirs = 1', '\tframes = 1']
        sheet.paste(frame, ((i % COLS) * S, (i // COLS) * S))
    meta = PngImagePlugin.PngInfo()
    meta.add_text('Description', '\n'.join(lines + ['# END DMI', '']), zip=True)
    sheet.save(path, format='PNG', pnginfo=meta, optimize=True)


def food_icon(name):
    """First frame of an existing food state, for the preview only."""
    im = Image.open(ROOT / FOOD_DMI)
    index = 0
    for state, dirs, frames in re.findall(r'state = "(.*?)"\n\tdirs = (\d+)\n\tframes = (\d+)',
                                          im.info['Description']):
        if state == name:
            break
        index += int(dirs) * int(frames)
    cols = im.width // S
    x, y = (index % cols) * S, (index // cols) * S
    return im.convert('RGBA').crop((x, y, x + S, y + S))


def tinted(im, colour):
    """Multiply by a colour, as the game does when it tints the waxed food."""
    r, g, b, a = im.split()
    flat = Image.new('RGB', im.size, colour)
    out = ImageChops.multiply(Image.merge('RGB', (r, g, b)), flat)
    out.putalpha(a)
    return out


def checker(size, cell=8):
    im = Image.new('RGBA', (size, size), (232, 232, 226, 255))
    d = ImageDraw.Draw(im)
    for j in range(0, size, cell):
        for i in range(0, size, cell):
            if (i // cell + j // cell) % 2:
                d.rectangle((i, j, i + cell - 1, j + cell - 1), fill=(206, 208, 204, 255))
    return im


def head_film():
    """The committed vacuum_film state, for the preview's before/after only."""
    import io
    import subprocess
    try:
        data = subprocess.run(['git', 'show', 'HEAD:' + DMI], cwd=ROOT, capture_output=True,
                              check=True).stdout
        im = Image.open(io.BytesIO(data))
        names = re.findall(r'state = "(.*?)"', im.info['Description'])
        i = names.index('vacuum_film')
        cols = im.width // S
        x, y = (i % cols) * S, (i // cols) * S
        return im.convert('RGBA').crop((x, y, x + S, y + S))
    except (OSError, ValueError, KeyError, subprocess.CalledProcessError):
        return None


FILM_FOODS = ('sausage', 'baguette', 'bread', 'meatstake', 'pizzamargherita', 'plaincake',
              'kabob', 'cheesewheel')


def preview(states, out):
    """Review sheet of the actual sprite pixels at 4x and 1x; not a gameplay screenshot."""
    z, pad = 4, 14
    by_name = dict(states)
    film = by_name['vacuum_film']
    cells = [(name, frame) for name, frame in states]
    old = head_film()
    if old is not None and old.tobytes() != film.tobytes():
        for label, bag in (('before: sausage', old), ('after: sausage', film)):
            im = food_icon('sausage')
            im.alpha_composite(bag)
            cells.append((label, im))
    row2 = []
    for food in FILM_FOODS:
        im = food_icon(food)
        im.alpha_composite(film)
        row2.append(('film + ' + food[:11], im))
    row3 = []
    for food in ('cheesewheel', 'cheesewedge', 'sausage'):
        im = tinted(food_icon(food), WAX_TINT)
        im.alpha_composite(by_name['wax_coat'])
        row3.append(('wax + ' + food, im))
    rows = (cells, row2, row3)
    cell_w = S * z + pad
    row_h = S * z + 22
    strip = max(len(cells) - 1, len(row2) + len(row3)) * (3 * (S + 2) + 8)
    width = max(cell_w * max(len(row) for row in rows), strip) + pad * 2
    img = Image.new('RGBA', (width, 30 + row_h * len(rows) + (S + 6) * 2 + 24),
                    (58, 62, 66, 255))
    d = ImageDraw.Draw(img)
    d.text((pad, 8), 'States in %s at 4x; overlays over existing food icons; then 1x' % DMI,
           fill='white')
    for r, row in enumerate(rows):
        y = 30 + r * row_h
        for i, (name, frame) in enumerate(row):
            x = pad + i * cell_w
            d.text((x, y), name, fill=(235, 235, 220))
            img.paste(checker(S * z), (x, y + 14))
            img.alpha_composite(frame.resize((S * z, S * z), Image.NEAREST), (x, y + 14))
    grounds = [(232, 232, 226), (150, 112, 72), (44, 46, 52)]
    for r, row in enumerate((cells[1:], row2 + row3)):
        x, y = pad, 30 + row_h * len(rows) + 8 + r * (S + 6)
        for name, frame in row:
            for colour in grounds:
                d.rectangle((x, y, x + S - 1, y + S - 1), fill=colour + (255,))
                img.alpha_composite(frame, (x, y))
                x += S + 2
            x += 8
    Path(out).parent.mkdir(parents=True, exist_ok=True)
    img.save(out)


if __name__ == '__main__':
    frames = build()
    write_dmi(ROOT / DMI, frames)
    if '--preview' in sys.argv:
        preview(frames, sys.argv[sys.argv.index('--preview') + 1])
