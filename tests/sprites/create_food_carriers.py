"""Original hand-placed 32px art for the food carriers (code/modules/1713/food_carriers.dm).

Every pixel comes from the fixed palettes and the character stamps in this
file (Pillow only); there is no external, traced or generated artwork. Light
falls from the upper left and every item is ringed with a dark outline, as in
the other inventory icons. Released under Civ13's AGPL-3.0 licence. Run from
the repository root:

    python3 tests/sprites/create_food_carriers.py [--preview sheet.png]

It rewrites icons/obj/food_carriers.dmi (32x32, one direction, one frame) with
these states, in this order:

- leaf_wrap: a big green leaf folded into a parcel and tied with a bark strip.
- cloth_bundle: an indigo and ochre cloth knotted on top around a meal.
- lunch_basket: a small woven wicker basket with a lid and a handle.
- bento: a shallow bentwood box with a snug lid and a cord tied around it.
- tiffin: three stacked metal pots held by side clips under a carrying handle.
- paper_bag: a flat-bottomed brown paper bag with the top folded over.
- lunch_pail: a round tin pail with a pressed lid and a wire bail handle.
- plastic_box: a moulded plastic box with a pale see-through lid and snap clips.
- cooler_bag: a zippered blue insulated bag with a strap handle.

To change the look, edit this script and rerun it; do not hand-edit the DMI.
The output is the same on every run.
"""
import sys
from pathlib import Path
from PIL import Image, ImageDraw, PngImagePlugin

ROOT = Path(__file__).resolve().parents[2]
DMI = 'icons/obj/food_carriers.dmi'
S = 32
COLS = 3


def rgb(h):
    return tuple(int(h[i:i + 2], 16) for i in (1, 3, 5)) + (255,)


def art(x, y, rows, pal):
    """Stamp rows at x, y; '.' and ' ' are left transparent."""
    im = Image.new('RGBA', (S, S))
    p = im.load()
    for j, row in enumerate(rows):
        for i, ch in enumerate(row):
            if ch not in '. ':
                p[x + i, y + j] = rgb(pal[ch])
    return im


# ---------------------------------------------------------------- leaf wrap
# 14 x 10 at 9, 17. A folded leaf parcel, the leaf tip tucked out to the right,
# tied crosswise with a strip of bark knotted in the middle.
LEAF_PAL = {
    'o': '#1f3316', 'L': '#9cc65a', 'G': '#74a544', 'g': '#568634', 'D': '#3d6a2a',
    'v': '#b4d878',                       # midrib
    'B': '#c9a878', 'b': '#9a7448', 'k': '#6a4a2a', 'x': '#3a2817',  # bark strip
}
LEAF = [
    '...oooooooo...',
    '.ooLLLbBGGGoo.',
    'oLLLvLLbBGGGgo',
    'oLLvLGGbBGGggoo',
    'oBBBBBBkBBBBBbx',
    'obbbbbbkkbbbbbx',
    'oGGGGGGbBgggDDo',
    'oGGGgggbBggDDo.',
    '.ooggggbBDDoo..',
    '...oooooooo....',
]

# ------------------------------------------------------------- cloth bundle
# 15 x 15 at 9, 13. A rounded bundle in indigo cloth with small ochre motifs,
# gathered into a knot with two ears.
CLOTH_PAL = {
    'o': '#15182e', 'I': '#5a66a8', 'i': '#434d8a', 'd': '#2f3768', 'e': '#232a52',
    'H': '#7d88c4',                       # lit folds
    'Y': '#d2a444', 'y': '#a87e2e',       # ochre motif
}
CLOTH = [
    '...oo.....oo...',
    '..oHIo...oIio..',
    '..oIIio.oIido..',
    '...oIiiooiido..',
    '....oiHIiido...',
    '...oodiiiddoo..',
    '..oHIIdddiiido.',
    '.oHIIYIIIiYiido',
    '.oIIYyYIIiiiido',
    'oHIIIYIIYIiiide',
    'oIIIIIIYyYiYide',
    'oIYIIIIIYiiiide',
    'oiIIIYIiiiidde.',
    '.oiiiiiiidddo..',
    '..ooooooooooo..',
]

# ------------------------------------------------------------- lunch basket
# 16 x 16 at 8, 12. Arched cane handle, a domed woven lid, a checker-woven body.
BASKET_PAL = {
    'o': '#3a2410', 'H': '#c9a060', 'h': '#96703a',          # handle
    'L': '#e2bf7c', 'l': '#c39a56', 'm': '#9c7438',          # lid
    'W': '#d4ac66', 'w': '#a87e40', 'd': '#7c5a2a', 'D': '#5c401c',  # body weave
    'r': '#6e4e24',                                          # rim
}
BASKET = [
    '.....oooooo.....',
    '....oHHHHHho....',
    '...oHhooooHho...',
    '...oHo....oho...',
    '...oHo....oho...',
    '..ooHooooooho...',
    '.oLLLlLlLlLlmoo.',
    'oLLlLlLlLlLlmmmo',
    'orrrrrrrrrrrrrro',
    'oWwWwWwWwWwWwddo',
    'owWwWwWwWwWwdDdo',
    'oWwWwWwWwWwWwddo',
    '.owWwWwWwWwwdDo.',
    '.oWwWwWwWwWwddo.',
    '..owwwwwwwdddo..',
    '...oooooooooo...',
]

# -------------------------------------------------------------------- bento
# 18 x 10 at 7, 17. A shallow box seen from the front and a little above: the
# lid top, the lid's lip, the box side, and a pale cord tied across the middle.
BENTO_PAL = {
    'o': '#3a1c0c', 'T': '#d99a56', 't': '#c08040', 'g': '#a96c32',   # lid top, grain
    'M': '#b06e34', 'm': '#915526', 'd': '#6e3c18',                   # sides
    'e': '#7e4720',                                                   # lid lip line
    'C': '#f0e2bc', 'c': '#bfa878', 'K': '#8a744c',                   # cord
}
BENTO = [
    '..ooooooooooooooo.',
    '.oTTTTTTTCcTTTTTto',
    'oTTtgTTTTCcTgTTTto',
    'oTTTTTtgCCKcTTTtto',
    'otttttttcCcKtttggo',
    'oMMMMMMMMCcMMMMMmo',
    'oeeeeeeeeCceeeeeeo',
    'oMMMMMMMMCcMMMmmdo',
    'ommmmmmmmCcmmmdddo',
    '.oooooooooooooooo.',
]

# ------------------------------------------------------------------- tiffin
# 12 x 20 at 10, 9. Carrying handle, a lid, three pots and the two side clips
# that run down past them.
TIFFIN_PAL = {
    'o': '#23272c', 'W': '#eef2f4', 'S': '#c3cbd0', 's': '#98a2a9', 'd': '#6b757c',
    'e': '#4a5258',                        # seams between pots
    'C': '#d8b25a', 'c': '#9a7a30',        # brass clips
    'H': '#aab3b9', 'h': '#757f86',        # handle
}
TIFFIN = [
    '...oooooo...',
    '..oHHHHHho..',
    '..oHooooho..',
    '..oHo..oho..',
    '.oCHo..ohco.',
    '.oCoooooocoo',
    'oCSWSSSsssco',
    'oCWSSSsssdco',
    'oCeeeeeeeeco',
    'oCSWSSsssdco',
    'oCSWSSsssdco',
    'oCSSSSsssdco',
    'oCeeeeeeeeco',
    'oCSWSSsssdco',
    'oCSWSSsssdco',
    'oCSSSSsssdco',
    'oCeeeeeeeeco',
    'oCSWSSsssdco',
    'oCSWSSsssdco',
    '.osSSsssddo.',
    '..oooooooo..',
]

# ---------------------------------------------------------------- paper bag
# 12 x 17 at 10, 11. Folded-over top band, a pinched neck under it, creases
# down the front and the side in shade.
PAPER_PAL = {
    'o': '#4a2f14', 'P': '#cfa26a', 'p': '#b88a52', 'd': '#96693a', 'D': '#7a5028',
    'L': '#e0b984',                        # lit fold
    'f': '#6a4420',                        # shadow under the fold
}
PAPER = [
    'oooooooooooo',
    'oLLLLLLLLPpo',
    'oLPPPPPPPpdo',
    'oPPPPPPpppdo',
    'oooffffffooo',
    '.oLPPPPPpdo.',
    '.oLPpPPPpdo.',
    '.oPPPpPPpdo.',
    '.oPPPPpPpDo.',
    'oLPPPPPpPpDo',
    'oLPPPPPPppDo',
    'oPPPPpPPpdDo',
    'oPPPpPPPpdDo',
    'oPPPPPPPpdDo',
    'oPPPPPPppdDo',
    'oppppppdddDo',
    '.oooooooooo.',
]

# --------------------------------------------------------------- lunch pail
# 14 x 19 at 9, 10. Wire bail standing up, a pressed lid with a knob, a dull
# round body with rolled rims.
PAIL_PAL = {
    'o': '#25282b', 'W': '#d5d9da', 'S': '#a9afb1', 's': '#858c8f', 'd': '#636a6d',
    'D': '#4a5053',
    'w': '#4c5256', 'v': '#8a9195',        # wire
    'R': '#bcc2c4', 'r': '#70777a',        # rolled rim
}
PAIL = [
    '....wwwwww....',
    '...wv....ww...',
    '..wv......ww..',
    '..w........w..',
    '.wv........vw.',
    '.w...oooo...w.',
    '.w.ooSWSsoo.w.',
    '.woSWWSSSssow.',
    'owSSSSSSsssdwo',
    'oRRRRRRRRrrrro',
    'oSWSSSSsssddDo',
    'oSWSSSSsssddDo',
    'oSWSSSSsssddDo',
    'oSWSSSSsssddDo',
    'oSWSSSSsssddDo',
    'oSWSSSSsssddDo',
    'orRRRRRRrrrrDo',
    '.odsssssdddDo.',
    '..oooooooooo..',
]

# -------------------------------------------------------------- plastic box
# 18 x 11 at 7, 16. A pale lid you can half see the food through, a glossy
# streak across it, a white body and orange snap clips at both ends.
PLASTIC_PAL = {
    'o': '#2c3a48', 'W': '#ffffff', 'L': '#e4f1f4', 'l': '#cbe0e6', 'm': '#afc9d2',
    'F': '#e3cf9a', 'f': '#c9dba8', 'r': '#e6b7a8',        # food seen through the lid
    'B': '#f2f5f6', 'b': '#d3dce0', 'd': '#a9b6bd',        # body
    'e': '#8696a0',                                        # lid seam
    'C': '#f08a3c', 'c': '#c2601c', 'k': '#8a3c10',        # clips
}
PLASTIC = [
    '..oooooooooooooo..',
    '.oLLWWLLLLLLLLLlo.',
    'oLLWWLFFFLLfffLllo',
    'oLWWLLFFFFLffrrllo',
    'oCCLLLLFFLLLrrlCCo',
    'oCCmmmmmmmmmmmmCco',
    'oCceeeeeeeeeeeeCco',
    'okkBBBBBBBbbbbbkko',
    'oBBBBBBBBBbbbbbddo',
    'oBbbbbbbbbbbbddddo',
    '.oooooooooooooooo.',
]

# --------------------------------------------------------------- cooler bag
# 16 x 18 at 8, 11. Webbing strap handle, a zip running round under the lid, a
# stitched front pocket and a darker base.
COOLER_PAL = {
    'o': '#12233c', 'B': '#4c8fd6', 'b': '#3873b8', 'd': '#2a5894', 'D': '#1f4372',
    'H': '#6fabea',                        # lit fabric
    'T': '#3a4450', 't': '#262d36',        # webbing strap
    'Z': '#dfe5ea', 'z': '#8d99a4',        # zip teeth and pull
    'p': '#2f66a8',                        # pocket stitching
}
COOLER = [
    '....oooooooo....',
    '...oTTTTTTTto...',
    '...oTooooooto...',
    '...oTo....oto...',
    '.oooToooooototo.',
    'oHHHTHBBBBBtbbdo',
    'oHBBBBBBBBBbbbdo',
    'oZzZzZzZzZzZzZZo',
    'oBBBBBBBBBbbbdzo',
    'oHBBBBBBBBbbbddo',
    'oHBpppppppppbddo',
    'oBBpBBBBBBbpbddo',
    'oBBpBBBBBbbpbddo',
    'oBBpBBBBbbbpbdDo',
    'oBBpppppppppddDo',
    'oBbbbbbbbbbdddDo',
    'odddddddddDDDDDo',
    '.oooooooooooooo.',
]

STATES = [
    ('leaf_wrap', 9, 17, LEAF, LEAF_PAL),
    ('cloth_bundle', 9, 13, CLOTH, CLOTH_PAL),
    ('lunch_basket', 8, 12, BASKET, BASKET_PAL),
    ('bento', 7, 17, BENTO, BENTO_PAL),
    ('tiffin', 10, 8, TIFFIN, TIFFIN_PAL),
    ('paper_bag', 10, 11, PAPER, PAPER_PAL),
    ('lunch_pail', 9, 9, PAIL, PAIL_PAL),
    ('plastic_box', 7, 16, PLASTIC, PLASTIC_PAL),
    ('cooler_bag', 8, 10, COOLER, COOLER_PAL),
]


def build():
    return [(name, art(x, y, rows, pal)) for name, x, y, rows, pal in STATES]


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


def preview(states, out):
    """Review sheet of the actual sprite pixels at 4x and 1x; not a gameplay screenshot."""
    z, pad = 4, 14
    grounds = [('grass', (96, 128, 72)), ('wood floor', (150, 112, 72)), ('dark UI slot', (44, 46, 52))]
    cell_w = S * z + pad
    row_h = S * z + 22
    img = Image.new('RGBA', (cell_w * len(states) + pad, 30 + row_h * len(grounds) + S + 34),
                    (58, 62, 66, 255))
    d = ImageDraw.Draw(img)
    d.text((pad, 8), 'States in %s at 4x on three grounds, then at 1x' % DMI, fill='white')
    for g, (label, colour) in enumerate(grounds):
        y = 30 + g * row_h
        for i, (name, frame) in enumerate(states):
            x = pad + i * cell_w
            d.text((x, y), name if g == 0 else label, fill=(235, 235, 220))
            d.rectangle((x, y + 14, x + S * z - 1, y + 14 + S * z - 1), fill=colour + (255,))
            img.alpha_composite(frame.resize((S * z, S * z), Image.NEAREST), (x, y + 14))
    y = 30 + row_h * len(grounds) + 8
    for i, (name, frame) in enumerate(states):
        x = pad + i * cell_w
        d.rectangle((x, y, x + S - 1, y + S - 1), fill=grounds[0][1] + (255,))
        img.alpha_composite(frame, (x, y))
        d.rectangle((x + S + 6, y, x + 2 * S + 5, y + S - 1), fill=grounds[2][1] + (255,))
        img.alpha_composite(frame, (x + S + 6, y))
    Path(out).parent.mkdir(parents=True, exist_ok=True)
    img.save(out)


if __name__ == '__main__':
    frames = build()
    write_dmi(ROOT / DMI, frames)
    if '--preview' in sys.argv:
        preview(frames, sys.argv[sys.argv.index('--preview') + 1])
