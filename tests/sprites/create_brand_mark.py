"""Original hand-placed art for the healed brand a court sentence leaves.

Every pixel comes from the fixed palette and coordinates in this file; there is
no external, traced or generated artwork. Released under Civ13's AGPL-3.0
licence. Run with Pillow from the repository root:

    python3 tests/sprites/create_brand_mark.py [--check] [--preview sheet.png]

It owns icons/mob/brand_mark.dmi: one state, "brand", four directions, drawn
as an overlay for the default human head (head_m / head_f of
icons/mob/human_races/r_human.dmi, the same pixels as human_m_s / human_f_s of
icons/mob/human.dmi). The brand sits on the convict's right cheek:

- south: the cheek is 2px wide beside the mouth, so the scar is an L of three
  dark pixels at (13,7) (13,8) (14,8) with a paler rim pixel at (14,7).
- east: the cheek faces the viewer; a 3x2 chevron, dark at (16,7) (15,8)
  (17,8), rim at (15,7) (17,7) (16,8).
- west: the east frame mirrored (x -> 31 - x). Strictly this is the far
  cheek; it is drawn so a branded convict reads the same walking either way.
- north: the back of the head hides the cheek; two faint pixels at the right
  jawline, (18,7) and (18,8), hint at it.

Coordinates are image pixels, x from the left and y from the top of the 32px
cell. The scar is partly see-through so it sits on every skin tone. The
preview also draws the branding iron from create_branding_iron.py.
To change the look, edit this script and rerun it; do not hand-edit the DMI.
"""
import sys
from pathlib import Path
from PIL import Image, ImageDraw

sys.path.insert(0, str(Path(__file__).resolve().parent))
import create_branding_iron as iron  # noqa: E402  shared DMI plumbing and the iron for the preview

ROOT, S = iron.ROOT, iron.S
DMI = 'icons/mob/brand_mark.dmi'
BODY = 'icons/mob/human.dmi'

SCAR = (124, 54, 44, 225)     # dark reddish-brown scar tissue
RIM = (232, 148, 136, 170)    # paler healed rim
FAINT = (124, 54, 44, 120)    # the hint seen from behind

EAST = {(16, 7): SCAR, (15, 8): SCAR, (17, 8): SCAR,
        (15, 7): RIM, (17, 7): RIM, (16, 8): RIM}
PIXELS = {
    'south': {(13, 7): SCAR, (13, 8): SCAR, (14, 8): SCAR, (14, 7): RIM},
    'north': {(18, 7): FAINT, (18, 8): FAINT},
    'east': EAST,
    'west': {(S - 1 - x, y): c for (x, y), c in EAST.items()},
}
DIRS = ('south', 'north', 'east', 'west')   # BYOND's order for a 4-dir state


def mark(direction):
    im = Image.new('RGBA', (S, S))
    for xy, c in PIXELS[direction].items():
        im.putpixel(xy, c)
    return im


def build():
    return [('brand', [mark(d) for d in DIRS])]


def body_frames(state):
    """The four directions of a 4-dir state in icons/mob/human.dmi."""
    im = Image.open(ROOT / BODY)
    frames = iron.read_frames(ROOT / BODY)
    n, name = 0, None
    for line in im.info['Description'].splitlines():
        key, _, val = line.strip().partition(' = ')
        if key == 'state':
            name, size = val.strip('"'), 1
        elif key in ('dirs', 'frames'):
            size *= int(val)
            if key == 'frames':
                if name == state:
                    return frames[n:n + 4]
                n += size
    raise KeyError(state)


def tinted(im, mul):
    r, g, b, a = im.split()
    return Image.merge('RGBA', [c.point(lambda v, m=m: int(v * m)) for c, m in zip((r, g, b), mul)] + [a])


def preview(out):
    z, pad, label = 4, 8, 14
    marks = build()[0][1]
    irons = iron.build()
    rows = [('brand overlay alone (south, north, east, west)', [Image.new('RGBA', (S, S))] * 4, None)]
    for title, state, mul in (('on human_m_s', 'human_m_s', None), ('on human_f_s', 'human_f_s', None),
                              ('on human_m_s, darker skin', 'human_m_s', (0.62, 0.52, 0.46)),
                              ('human_m_s without the brand', 'human_m_s', 'plain')):
        bodies = body_frames(state)
        if mul and mul != 'plain':
            bodies = [tinted(b, mul) for b in bodies]
        rows.append((title, bodies, mul))
    cell = S * z
    width = pad + 4 * (cell + pad) + 2 * (S * 8 + pad)
    height = pad + len(rows) * (cell + label + pad)
    sheet = Image.new('RGBA', (width, max(height, pad + 2 * (S * 8 + label + pad))), (70, 84, 70, 255))
    draw = ImageDraw.Draw(sheet)
    for r, (title, bodies, mul) in enumerate(rows):
        y = pad + r * (cell + label + pad)
        draw.text((pad, y), title, fill=(235, 235, 225, 255))
        for d in range(4):
            tile = Image.new('RGBA', (S, S), (96, 112, 92, 255))
            tile.alpha_composite(bodies[d])
            if mul != 'plain':
                tile.alpha_composite(marks[d])
            sheet.paste(tile.resize((cell, cell), Image.NEAREST), (pad + d * (cell + pad), y + label))
    x0 = pad + 4 * (cell + pad)
    for n, (name, fs) in enumerate(irons):
        y = pad + n * (S * 8 + label + pad)
        draw.text((x0, y), '%s (8x, dark and pale floor)' % name, fill=(235, 235, 225, 255))
        for m, bg in enumerate(((96, 112, 92, 255), (196, 188, 170, 255))):
            tile = Image.new('RGBA', (S, S), bg)
            tile.alpha_composite(fs[0])
            sheet.paste(tile.resize((S * 8, S * 8), Image.NEAREST), (x0 + m * (S * 8 + pad), y + label))
    out.parent.mkdir(parents=True, exist_ok=True)
    sheet.save(out)
    print('wrote', out)


def main(argv):
    states = build()
    if '--check' in argv:
        return 0 if iron.check(ROOT / DMI, states) else 1
    iron.write_dmi(ROOT / DMI, states, dirs=4)
    print('wrote', DMI)
    if '--preview' in argv:
        preview(Path(argv[argv.index('--preview') + 1]))
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
