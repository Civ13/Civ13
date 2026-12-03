"""The fish pen in icons/obj/fish_pen.dmi.

The pen used to borrow the crab cage out of water, a marker buoy in water and
bare shoals of fish once stocked, all from icons/mob/fish.dmi. Every pixel
here is placed by this script from a fixed palette (Pillow only); no external
or generated artwork.

The pen is a ring of sharpened stakes seen a little from above, bound with
two woven withy bands, the far side of the ring in shade behind the near one.

- `fish_pen`: on dry ground, the stakes standing their full height.
- `fish_pen_water` (4 frames of 3 ds): driven into the water, so less of each
  stake shows; the sheltered water inside lies darker and ripples lap the
  outside of the ring.
- `fish_pen_few` and `fish_pen_many` (8 frames of 3 ds): the same with two or
  five fish circling inside, seen as dark backs under the surface with the
  odd silver flash.

Every state keeps 1px clear on each side of the tile. `--check` verifies the
committed sheet, `--preview <png>` writes a before and after review sheet.
To change the look, edit this script and rerun it; do not hand-edit the DMI.
Released under Civ13 AGPL-3.0.
"""
import math
import sys
from pathlib import Path
from PIL import Image, ImageDraw, PngImagePlugin

sys.path.insert(0, str(Path(__file__).resolve().parent))
from create_clay_lime_fire import OUT, TIMBER, grain  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
SHEET = ROOT / 'icons/obj/fish_pen.dmi'
OLD_SHEET = ROOT / 'icons/mob/fish.dmi'

# withies woven round the stakes: light, shade
WITHY = [(196, 170, 112), (140, 116, 70)]
# the water inside the ring, the ripples outside it (with alpha)
POOL = (24, 62, 92, 84)
RIPPLE = [(226, 240, 246, 190), (190, 216, 230, 120)]
# a fish under the surface: back, flank, silver flash (with alpha)
FISH = [(28, 38, 48, 240), (126, 146, 156, 225), (236, 240, 242, 245)]

CX, CY, RX, RY = 15.5, 19.0, 12.5, 6.5
STAKES = range(3, 28, 3)            # the left column of each stake, two wide


def rim(x, front):
    """The row where the ring stands at column x, on its near or far side."""
    t = max(0.0, 1.0 - ((x + 0.5 - CX) / RX) ** 2)
    return int(round(CY + (RY if front else -RY) * math.sqrt(t)))


def inside(x, y, shrink=0.0):
    return ((x - CX) / (RX - shrink)) ** 2 + ((y - CY) / (RY - shrink)) ** 2 <= 1.0


def stakes(px, front, tall, bands, wet):
    """One side of the ring: stakes `tall` high from the rim, with a withy
    band woven at each of the heights in `bands`."""
    wood = (TIMBER[1], TIMBER[3]) if front else (TIMBER[2], TIMBER[4])
    for n, x in enumerate(STAKES):
        foot = rim(x, front)
        high = tall + (1 if grain(x, front, 6) < 3 else 0)       # uneven tops
        for y in range(foot - high, foot + 1):
            px[(x, y)] = wood[0] + (255,)
            px[(x + 1, y)] = wood[1] + (255,)
        # the sharpened point
        px[(x, foot - high - 1)] = (TIMBER[0] if front else TIMBER[1]) + (255,)
        if wet:
            px[(x, foot)] = TIMBER[4] + (255,)
            px[(x + 1, foot)] = TIMBER[4] + (255,)
        # the bands: over one stake and behind the next, and across the gaps
        for b, up in enumerate(bands):
            y = foot - up
            if (n + b) % 2 == 0:
                px[(x, y)] = WITHY[0 if front else 1] + (255,)
                px[(x + 1, y)] = WITHY[1] + (255,)
            if x + 2 <= 28:
                gap = (rim(x, front) + rim(min(x + 3, 27), front)) // 2 - up
                px[(x + 2, gap)] = WITHY[1 if front else 1] + (255,)


def fish(px, x, y, heading, flash=False, wag=0):
    """A fish seen from above, its head at (x, y)."""
    cells = [(0, 0, FISH[0]), (1, 0, FISH[1]), (2, 0, FISH[0]), (3, 0, FISH[0]), (4, wag, FISH[1])]
    if flash:
        cells[1] = (1, 0, FISH[2])
    for dx, dy, c in cells:
        at = (x - heading * dx, y + dy)
        if inside(at[0], at[1], 1.5):
            px[at] = c


def pen(water=False, stock=0, step=0):
    px = {}
    tall, bands = (8, (2, 6)) if not water else (5, (3,))
    if water:
        for y in range(32):
            for x in range(32):
                if inside(x, y, 0.5):
                    px[(x, y)] = POOL
        # fish on two rings, the inner one going the other way
        for n in range(stock):
            outer = n % 2 == 0
            turn = (1 if outer else -1) * step * math.pi / 4 + n * 2.4
            fx = CX + (7.5 if outer else 3.5) * math.cos(turn)
            fy = CY - 2.6 + (2.2 if outer else 1.0) * math.sin(turn)
            heading = 1 if (-math.sin(turn) * (1 if outer else -1)) >= 0 else -1
            fish(px, int(round(fx)), int(round(fy)), heading, flash=(step + n * 3) % 8 == 0, wag=(step + n) % 2)
    stakes(px, False, tall, bands, water)
    stakes(px, True, tall, bands, water)
    # outline the ring from outside, not across its open middle
    solid = {k for k, v in px.items() if v[3] == 255}
    for (x, y) in solid:
        for at in ((x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)):
            if at not in solid and not inside(at[0], at[1], 0.5):
                if water and at[1] > rim(min(max(at[0], 3), 28), True):
                    continue        # the waterline, not an outline, foots the near stakes
                px[at] = OUT + (255,)
    if water:
        # ripples lapping the near side, shifting along it
        for x in range(3, 29):
            y = rim(x, True) + 1
            k = (x + step * 2) % 8
            if k < 3:
                px[(x, y)] = RIPPLE[0]
            elif k < 5:
                px[(x, y)] = RIPPLE[1]
            if (x + step * 2) % 8 == 6 and 6 < x < 25:
                px[(x, y + 1)] = RIPPLE[1]
    for (x, y) in px:
        assert 1 <= x <= 30 and 1 <= y <= 30, (x, y)
    return px


def image(px):
    im = Image.new('RGBA', (32, 32))
    for (x, y), c in px.items():
        im.putpixel((x, y), c)
    return im


def states():
    """[(state, frames, delay)] in sheet order."""
    return [
        ('fish_pen', [pen()], 0),
        ('fish_pen_water', [pen(True, 0, i * 2) for i in range(4)], 3),
        ('fish_pen_few', [pen(True, 2, i) for i in range(8)], 3),
        ('fish_pen_many', [pen(True, 5, i) for i in range(8)], 3),
    ]


def build():
    frames = [fr for _, frs, _ in states() for fr in frs]
    cols = int(len(frames) ** 0.5 + 0.999)
    rows = (len(frames) + cols - 1) // cols
    im = Image.new('RGBA', (cols * 32, rows * 32))
    for i, fr in enumerate(frames):
        im.paste(image(fr), ((i % cols) * 32, (i // cols) * 32))
    text = '# BEGIN DMI\nversion = 4.0\n\twidth = 32\n\theight = 32\n'
    for name, frs, delay in states():
        text += 'state = "%s"\n\tdirs = 1\n\tframes = %d\n' % (name, len(frs))
        if len(frs) > 1:
            text += '\tdelay = %s\n' % ','.join([str(delay)] * len(frs))
    text += '# END DMI\n'
    return im, text


def write_dmi():
    im, text = build()
    meta = PngImagePlugin.PngInfo()
    meta.add_text('Description', text, zip=True)
    im.save(SHEET, 'PNG', pnginfo=meta, optimize=True)


def check():
    im, text = build()
    old = Image.open(SHEET)
    return old.info.get('Description') == text and old.convert('RGBA').tobytes() == im.tobytes()


def old_frame(state):
    """The first frame of a state the pen used to borrow."""
    sheet = Image.open(OLD_SHEET)
    rgba = sheet.convert('RGBA')
    cols = rgba.size[0] // 32
    at, name, dirs, frames = 0, None, 1, 1
    for row in sheet.info['Description'].split('\n') + ['state = ""']:
        row = row.strip()
        if row.startswith('state = '):
            if name == state:
                return rgba.crop(((at % cols) * 32, (at // cols) * 32, (at % cols) * 32 + 32, (at // cols) * 32 + 32))
            if name is not None:
                at += dirs * frames
            name, dirs, frames = row[9:-1], 1, 1
        elif row.startswith('dirs = '):
            dirs = int(row[7:])
        elif row.startswith('frames = '):
            frames = int(row[9:])
    raise KeyError(state)


def preview(path, scale=6):
    """Before and after: dry on grass, then each water state on water."""
    grass, water, ink, pad, label = (98, 122, 78, 255), (62, 112, 160, 255), (236, 236, 228), 6, 14
    cell = 32 * scale + pad
    new = dict((n, frs) for n, frs, _ in states())
    rows = [
        ('before: crab cage on land, a buoy in water, bare shoals when stocked',
         [(old_frame('crabcage0'), grass), (old_frame('crabcage1'), water), (old_frame('fish1'), water), (old_frame('fish2'), water)]),
        ('after: fish_pen, fish_pen_water, fish_pen_few, fish_pen_many',
         [(image(new['fish_pen'][0]), grass), (image(new['fish_pen_water'][0]), water),
          (image(new['fish_pen_few'][0]), water), (image(new['fish_pen_many'][0]), water)]),
        ('fish_pen_many, four of its eight frames', [(image(new['fish_pen_many'][i]), water) for i in (1, 3, 5, 7)]),
        ('fish_pen_few, four of its eight frames', [(image(new['fish_pen_few'][i]), water) for i in (1, 3, 5, 7)]),
    ]
    out = Image.new('RGBA', (pad + 4 * cell + 4 * 70, label + len(rows) * (cell + label) + pad), (24, 24, 24, 255))
    dr = ImageDraw.Draw(out)
    y = 2
    for title, tiles in rows:
        dr.text((pad, y), title, fill=ink)
        for i, (im, bg) in enumerate(tiles):
            t = Image.new('RGBA', (32, 32), bg)
            t.alpha_composite(im)
            out.paste(t.resize((32 * scale, 32 * scale), Image.NEAREST), (pad + i * cell, y + label))
            out.paste(t.resize((64, 64), Image.NEAREST), (pad + 4 * cell + i * 70, y + label))     # actual size, doubled
        y += cell + label
    out.save(path)


if __name__ == '__main__':
    if '--check' in sys.argv:
        if not check():
            sys.exit('stale sheet: ' + str(SHEET))
        print('fish pen sheet matches')
    else:
        write_dmi()
    if '--preview' in sys.argv:
        preview(sys.argv[sys.argv.index('--preview') + 1])
