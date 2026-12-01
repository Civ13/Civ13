"""The bark items of icons/obj/bark.dmi: `bark`, a slab of peeled tree bark,
`bark_crushed`, a small loose heap of shredded tan bark chips, and
`pine_needles`, a bundle of fresh pine sprigs with strips of inner bark.

`bark` is older hand-made art with no generator. This script does not redraw
it: it reads that frame from the committed sheet and writes it back
unchanged as the first state, and BARK_SHA256 pins its pixels so a change to
it is caught by `--check`. `bark_crushed` is drawn here in the five browns of
the `bark` frame, with no dark outline, like it: a low ragged mound of short
chips about 14x8 pixels in the lower middle of the tile, lit from the upper
left, with a few chips fallen clear of it. `pine_needles` is three green
sprigs fanning out to the left from a tie of pale inner bark (the soft cream
layer under pine bark), their brown twig ends sticking out to the right and
two more loose strips of inner bark lying in front: about 22x17 pixels in
the lower middle of the tile, lit from the upper left, no dark outline.

The new art is drawn procedurally by this script: every pixel is placed from
a fixed palette (Pillow only); no external or generated artwork. Run it to
rewrite the sheet; `--check` verifies the committed sheet instead of writing
it, `--preview <png>` writes a 4x review sheet on grass and dirt. Released
under Civ13 AGPL-3.0.
"""
import hashlib
import sys
from pathlib import Path
from PIL import Image, ImageChops, PngImagePlugin

sys.path.insert(0, str(Path(__file__).resolve().parent))
from create_transmission import grain  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
SHEET = ROOT / 'icons/obj/bark.dmi'

# the RGBA bytes of the hand-made `bark` frame this script carries over
BARK_SHA256 = 'ef301f0b516cdc27e874127c10e748873b5cb4fd60039beaf142a084fefe9dbe'

# the browns of the `bark` frame: highlight, light, mid, dark, deep
BARK = [(205, 204, 198, 255), (188, 184, 169, 255), (177, 156, 140, 255),
        (167, 133, 118, 255), (152, 103, 93, 255)]

# the heap, row by row from y = 18: (first column, last column)
HEAP_TOP = 18
HEAP_ROWS = ((14, 17), (12, 19), (11, 20), (10, 21), (9, 22), (9, 22), (9, 22), (10, 21))
# chips lying clear of the heap: (x, y, palette index)
LOOSE = ((7, 24, 3), (8, 24, 2), (24, 25, 2), (25, 25, 4), (22, 19, 3), (6, 26, 4), (19, 26, 3))


def old_bark():
    """The committed `bark` frame, pixel for pixel."""
    return Image.open(SHEET).convert('RGBA').crop((0, 0, 32, 32))


def bark_crushed():
    im = Image.new('RGBA', (32, 32), (0, 0, 0, 0))
    for j, (x0, x1) in enumerate(HEAP_ROWS):
        y = HEAP_TOP + j
        for x in range(x0, x1 + 1):
            # short chips, two pixels long, lying every way: lighter up the
            # left of the mound, darker down its right and along the foot
            v = grain((x + (y % 2)) // 2, y, 3)
            idx = (1, 1, 2, 2, 2, 3, 3, 2, 3, 4, 4)[v]
            if x - x0 > (x1 - x0) * 2 // 3 or j >= 6:
                idx = min(4, idx + 1)
            if x == x0 or (j < 3 and x <= x0 + 1):
                idx = max(0, idx - 1)
            im.putpixel((x, y), BARK[idx])
    # the ragged foot: gaps between the lowest chips
    for x in (11, 15, 16, 20):
        im.putpixel((x, HEAP_TOP + 7), (0, 0, 0, 0))
    # bright chip edges catching the light, and dark gaps between chips
    for x, y in ((15, 18), (13, 19), (12, 21), (16, 20), (10, 22), (14, 23)):
        im.putpixel((x, y), BARK[0])
    for x, y in ((17, 19), (14, 21), (19, 22), (12, 23), (17, 24), (21, 23)):
        im.putpixel((x, y), BARK[4])
    for x, y, idx in LOOSE:
        im.putpixel((x, y), BARK[idx])
    return im


# pine greens: highlight, light, mid, dark, deep
PINE = [(150, 190, 104, 255), (104, 158, 80, 255), (66, 124, 66, 255),
        (44, 94, 56, 255), (30, 68, 46, 255)]
# inner bark (the soft layer under pine bark): highlight, cream, greenish, shade
INNER = [(240, 234, 200, 255), (224, 214, 168, 255), (198, 196, 140, 255),
         (164, 160, 112, 255)]
TWIG = [(158, 116, 80, 255), (98, 66, 46, 255)]
# the tie the sprigs are gathered at
TIE = (19, 21)
# the sprigs: (tip of the twig, palette shift) - upper sprig lightest
SPRIGS = (((9, 15), 0), ((7, 21), 1), ((9, 26), 1))
# needles leave a twig in pairs, swept toward its tip: (dx, dy) per side
NEEDLES = {0: ((-2, -3), (-3, 1)), 1: ((-3, -2), (-3, 2)), 2: ((-3, -1), (-2, 3))}


def line(x0, y0, x1, y1):
    """The pixels of a straight line, end points included (Bresenham)."""
    dx, dy = abs(x1 - x0), -abs(y1 - y0)
    sx, sy = (1 if x0 < x1 else -1), (1 if y0 < y1 else -1)
    err = dx + dy
    out = []
    while True:
        out.append((x0, y0))
        if (x0, y0) == (x1, y1):
            return out
        e2 = 2 * err
        if e2 >= dy:
            err += dy
            x0 += sx
        if e2 <= dx:
            err += dx
            y0 += sy


def pine_needles():
    im = Image.new('RGBA', (32, 32), (0, 0, 0, 0))

    def put(x, y, c):
        if 0 <= x < 32 and 0 <= y < 32:
            im.putpixel((x, y), c)

    # two loose strips of inner bark lying in front of the bundle
    for k, (x, y) in enumerate(line(12, 27, 23, 25)):
        put(x, y, INNER[(1, 0, 1, 1, 2)[k % 5]])
        put(x, y + 1, INNER[3 if k % 4 else 2])
    for k, (x, y) in enumerate(line(15, 25, 25, 23)):
        put(x, y, INNER[(0, 1, 1, 2)[k % 4]])
    put(26, 22, INNER[1])
    put(11, 28, INNER[2])
    # the sprigs, lowest first so the lit upper one lies on top
    for n in (2, 1, 0):
        (tx, ty), shift = SPRIGS[n]
        twig = line(TIE[0], TIE[1], tx, ty)
        for k, (x, y) in enumerate(twig):
            if k < 3 or k % 2 == 0:
                continue
            for side, (dx, dy) in enumerate(NEEDLES[n]):
                # upper side of each sprig catches the light
                idx = min(4, shift + side * 2 + (k // 2) % 2 * (1 - side))
                for m, (nx, ny) in enumerate(line(x, y, x + dx, y + dy)[1:]):
                    put(nx, ny, PINE[min(4, idx + (0 if m else 1))])
        for k, (x, y) in enumerate(twig):
            put(x, y, PINE[min(4, shift + 2)] if k > 1 else TWIG[1])
        # the tuft at the tip
        for dx, dy in ((-1, 0), (-2, 0), (-1, -1), (-1, 1)):
            put(tx + dx, ty + dy, PINE[min(4, shift + (1 if dy <= 0 else 2))])
    # twig ends sticking out past the tie
    for (x1, y1) in ((24, 19), (25, 21), (24, 23)):
        for k, (x, y) in enumerate(line(TIE[0] + 1, TIE[1], x1, y1)):
            put(x, y, TWIG[0 if y1 < 21 else 1])
    put(24, 19, TWIG[0])
    put(25, 21, TWIG[0])    # freshly cut end
    # the tie: a strip of inner bark wound twice round the stems
    for y, c in ((19, 0), (20, 0), (21, 1), (22, 1), (23, 3)):
        put(19, y, INNER[c])
        put(20, y, INNER[min(3, c + 1)])
    put(21, 24, INNER[1])
    put(22, 25, INNER[0])   # its loose end, over the strips
    put(18, 18, INNER[1])
    return im


def states():
    """[(state, frame)] in sheet order; each is one frame, one direction."""
    return [('bark', old_bark()), ('bark_crushed', bark_crushed()),
            ('pine_needles', pine_needles())]


def build_sheet(st):
    sheet = Image.new('RGBA', (32 * len(st), 32), (0, 0, 0, 0))
    for i, (_, im) in enumerate(st):
        sheet.paste(im, (i * 32, 0))
    text = '# BEGIN DMI\nversion = 4.0\n\twidth = 32\n\theight = 32\n'
    for name, _ in st:
        text += 'state = "%s"\n\tdirs = 1\n\tframes = 1\n' % name
    text += '# END DMI\n'
    return sheet, text


def write_dmi(path, st):
    sheet, text = build_sheet(st)
    meta = PngImagePlugin.PngInfo()
    meta.add_text('Description', text, zip=True)
    sheet.save(path, format='PNG', pnginfo=meta)


def check(path, st):
    sheet, text = build_sheet(st)
    old = Image.open(path)
    if old.info.get('Description') != text:
        sys.exit('%s: state list differs from the generator' % path)
    if old.size != sheet.size or ImageChops.difference(old.convert('RGBA'), sheet).getbbox():
        sys.exit('%s: pixels differ from the generator' % path)
    print('%s matches the generator' % path)


def preview(path, st, scale=4):
    """Each state at 4x on grass and on dirt, with true-size copies below."""
    grounds = ((94, 132, 62, 255), (122, 94, 62, 255))
    pad = 6
    cell = 32 * scale
    sheet = Image.new('RGBA', (pad + len(st) * (cell + pad),
                               pad + len(grounds) * (cell + pad) + 32 + pad), (40, 40, 40, 255))
    for j, ground in enumerate(grounds):
        for i, (_, im) in enumerate(st):
            tile = Image.new('RGBA', (32, 32), ground)
            tile.alpha_composite(im)
            x = pad + i * (cell + pad)
            sheet.paste(tile.resize((cell, cell), Image.NEAREST), (x, pad + j * (cell + pad)))
            sheet.paste(tile, (x + j * (32 + pad), pad + len(grounds) * (cell + pad)))
    Path(path).parent.mkdir(parents=True, exist_ok=True)
    sheet.save(path)


if __name__ == '__main__':
    st = states()
    if hashlib.sha256(st[0][1].tobytes()).hexdigest() != BARK_SHA256:
        sys.exit('%s: the hand-made `bark` frame has changed' % SHEET)
    if '--check' in sys.argv:
        check(SHEET, st)
    else:
        write_dmi(SHEET, st)
    if '--preview' in sys.argv:
        preview(sys.argv[sys.argv.index('--preview') + 1], st)
