"""Draw the modular furniture upholstery overlays (icons/obj/furniture_upholstery.dmi).

Scripted pixel art, no image generation. Every state is a neutral grey ramp
that the game multiplies by the dye or leather colour, so all shading is in
value only. The pixels are placed against the stock frames in
icons/obj/bed_chair.dmi:

- chair_seat / chair_back sit on the wooden "chair" frame, one drawing per
  direction (SOUTH, NORTH, EAST, WEST in DMI order).
- bed_mattress / bed_cover sit inside the "bed" frame, head to the east.

The portable stool keeps the stock "stool_padding" on "stool_base".

Usage: python3 tests/sprites/create_furniture_upholstery.py [--check]
    [--preview <png>] [--docs]

With no option it writes the sheet. --check verifies the committed sheet,
--preview writes a 4x review sheet and --docs rewrites the two pictures in
docs/images/. Both pictures are composited here from the real frames and
overlays with the same multiply tints the game applies.
"""
import re
from pathlib import Path
import sys
from PIL import Image, ImageChops, ImageDraw, ImageFont, ImageOps, PngImagePlugin

ROOT = Path(__file__).resolve().parents[2]
TARGET = ROOT / 'icons/obj/furniture_upholstery.dmi'
FRAMES = ROOT / 'icons/obj/bed_chair.dmi'
DOCS = ROOT / 'docs/images'

# Value ramp, light to dark. Kept high so a multiplied dye stays readable.
H, L, M, S, D, X = 255, 236, 214, 186, 152, 120


def blank():
    return Image.new('RGBA', (32, 32), (0, 0, 0, 0))


def px(img, x, y, v):
    img.putpixel((x, y), (v, v, v, 255))


def row(img, y, x0, x1, v):
    for x in range(x0, x1 + 1):
        px(img, x, y, v)


def col(img, x, y0, y1, v):
    for y in range(y0, y1 + 1):
        px(img, x, y, v)


def chair_seat_south():
    # Seat board is x9..21, y16..23 between the frame's side rails.
    img = blank()
    for y, v in zip(range(16, 24), (S, H, L, L, M, M, S, D)):
        row(img, y, 9, 21, v)
    col(img, 9, 17, 22, D)
    col(img, 21, 17, 22, D)
    col(img, 10, 18, 21, M)
    col(img, 20, 18, 22, S)
    px(img, 9, 16, D)
    px(img, 21, 16, D)
    return img


def chair_back_south():
    # Pad hangs between the back posts (x8..10 and x20..22), y4..13.
    img = blank()
    for y, v in zip(range(4, 14), (D, H, L, L, L, L, M, M, S, D)):
        row(img, y, 11, 19, v)
    col(img, 11, 5, 12, S)
    col(img, 19, 5, 12, S)
    for x in (13, 17):  # tufting buttons
        px(img, x, 8, D)
        px(img, x, 9, H)
    return img


def chair_seat_north():
    # Seen from behind: the seat shows below the lowest back slat, y19..21.
    img = blank()
    for y, v in zip(range(19, 22), (S, L, M)):
        row(img, y, 10, 20, v)
    col(img, 10, 19, 21, D)
    col(img, 20, 19, 21, D)
    return img


def chair_back_north():
    # Seen from behind: the pad only shows through the gaps between slats.
    img = blank()
    for y, v in ((12, M), (13, S), (14, D), (17, D)):
        row(img, y, 11, 19, v)
    return img


def chair_seat_east():
    # Side view facing east: back post x10..12, seat x13..24, y16..23.
    img = blank()
    for y, v in zip(range(16, 22), (H, L, L, M, S, D)):
        row(img, y, 13, 24, v)
    col(img, 24, 17, 20, S)
    img.putpixel((24, 16), (0, 0, 0, 0))  # rounded front corner
    px(img, 23, 16, L)
    return img


def chair_back_east():
    # A two pixel thick pad on the seat side of the back post, y6..15.
    img = blank()
    col(img, 13, 6, 15, L)
    col(img, 14, 7, 15, S)
    px(img, 13, 6, S)
    px(img, 13, 7, H)
    row(img, 15, 13, 14, D)
    return img


def bed_mattress():
    # Fills the bed frame, x2..29 y14..24, with a pillow at the east end.
    img = blank()
    for y, v in zip(range(14, 25), (D, H, L, L, L, L, L, L, M, S, D)):
        row(img, y, 2, 29, v)
    col(img, 2, 14, 24, D)
    col(img, 29, 14, 24, D)
    col(img, 3, 16, 23, M)
    for y, xs in ((17, (6, 12, 18)), (21, (9, 15, 21))):  # tufting
        for x in xs:
            px(img, x, y, S)
            px(img, x, y + 1, H)
    # Pillow, x23..28 y13..22, rising one pixel over the mattress edge.
    for y in range(13, 23):
        row(img, y, 23, 28, H)
    row(img, 13, 23, 28, S)
    row(img, 22, 23, 28, S)
    col(img, 23, 13, 22, S)
    col(img, 28, 13, 22, S)
    for x, y in ((23, 13), (28, 13)):
        img.putpixel((x, y), (0, 0, 0, 0))
    px(img, 23, 22, D)
    px(img, 28, 22, D)
    row(img, 21, 24, 27, L)
    col(img, 27, 15, 20, L)
    col(img, 22, 15, 23, M)  # pillow shadow on the mattress
    row(img, 23, 23, 28, M)
    return img


def bed_cover():
    # Blanket over the foot and middle, x2..20, turned back toward the pillow
    # and hanging one pixel over the front rail.
    img = blank()
    for y, v in zip(range(14, 26), (D, H, L, L, L, M, L, L, M, S, D, X)):
        row(img, y, 2, 20, v)
    col(img, 2, 14, 24, D)
    img.putpixel((2, 25), (0, 0, 0, 0))
    img.putpixel((20, 25), (0, 0, 0, 0))
    for x in (6, 11):  # woven stripes
        col(img, x, 15, 23, S)
    col(img, 16, 14, 24, D)   # fold line
    col(img, 17, 15, 23, H)   # turned-back band
    col(img, 18, 15, 23, H)
    col(img, 19, 15, 23, L)
    col(img, 20, 14, 24, D)
    row(img, 23, 17, 19, M)
    return img


def states():
    seat_e, back_e = chair_seat_east(), chair_back_east()
    return {
        'chair_seat': [chair_seat_south(), chair_seat_north(), seat_e, ImageOps.mirror(seat_e)],
        'chair_back': [chair_back_south(), chair_back_north(), back_e, ImageOps.mirror(back_e)],
        'bed_mattress': [bed_mattress()],
        'bed_cover': [bed_cover()],
    }


def build(output):
    cutouts = states()
    sheet = Image.new('RGBA', (32 * sum(map(len, cutouts.values())), 32))
    metadata = ['# BEGIN DMI', 'version = 4.0', '\twidth = 32', '\theight = 32']
    pos = 0
    for name, images in cutouts.items():
        metadata.extend((f'state = "{name}"', f'\tdirs = {len(images)}', '\tframes = 1'))
        for img in images:
            assert img.getbbox(), name
            sheet.paste(img, (pos, 0))
            pos += 32
    metadata.append('# END DMI')
    pnginfo = PngImagePlugin.PngInfo()
    pnginfo.add_text('Description', '\n'.join(metadata) + '\n', zip=True)
    sheet.save(output, format='PNG', pnginfo=pnginfo)


def check():
    built = states()
    with Image.open(TARGET) as sheet:
        sheet = sheet.convert('RGBA')
        pos = 0
        for name, images in built.items():
            for img in images:
                if sheet.crop((pos, 0, pos + 32, 32)).tobytes() != img.tobytes():
                    raise SystemExit(f'{TARGET.name}: {name} differs from the generator')
                pos += 32
        if sheet.width != pos:
            raise SystemExit(f'{TARGET.name}: unexpected sheet width')
    frames = load_frames()
    for name, base in (('chair_seat', 'chair'), ('chair_back', 'chair'), ('bed_mattress', 'bed'), ('bed_cover', 'bed')):
        for facing, img in enumerate(built[name]):
            frame = frames[base][facing]
            box = frame.getbbox()
            for x in range(32):
                for y in range(32):
                    r, g, b, a = img.getpixel((x, y))
                    assert a in (0, 255) and r == g == b, (name, x, y)
                    if a:
                        assert box[0] <= x < box[2] and box[1] - 1 <= y < box[3], (name, facing, x, y)
    print('furniture upholstery sheet matches the generator')


# --- previews -------------------------------------------------------------

FINISHES = {'Natural': '#cda775', 'Honey': '#e2b36b', 'Dark': '#906952'}  # furniture_finish_color()
LEATHER = '#5c4831'      # /material/leather icon_colour
WOOL_TONE = '#e6dccb'    # furniture_upholstery_color()
DYES = {'undyed': '#ffffff', 'oatmeal': '#d8ccb0', 'red ochre': '#9a4a2e', 'pale woad blue': '#7890a8',
        'moss green': '#74805a', 'madder red': '#a8342c', 'woad blue': '#3e5a86', 'charcoal grey': '#4c4a48'}


def rgb(code):
    return tuple(int(code[i:i + 2], 16) for i in (1, 3, 5))


def part(kind, dye=None):
    """(colour, label) for one upholstery record, as furniture_upholstery_color() gives it."""
    if kind is None:
        return None, 'bare'
    if kind == 'leather':
        return rgb(LEATHER), 'leather'
    colour = rgb(DYES[dye])
    if kind == 'wool':
        tone = rgb(WOOL_TONE)
        colour = tuple(round(c * t / 255) for c, t in zip(colour, tone))
    return colour, f'{dye} {kind}'


def load_frames():
    with Image.open(FRAMES) as sheet:
        description = sheet.info['Description']
        sheet = sheet.convert('RGBA')
    per_row, index, found = sheet.width // 32, 0, {}
    for name, dirs, frames in re.findall(r'state = "([^"]*)"\s+dirs = (\d+)\s+frames = (\d+)', description):
        cells = []
        for k in range(int(dirs)):
            x, y = (index + k) % per_row * 32, (index + k) // per_row * 32
            cells.append(sheet.crop((x, y, x + 32, y + 32)))
        found.setdefault(name, cells)
        index += int(dirs) * int(frames)
    return found


def tint(img, colour):
    solid = Image.new('RGBA', img.size, colour + (255,))
    return ImageChops.multiply(img, solid)


def render(shape, finish, a, b, facing=0, frames=None, overlays=None):
    """furniture_design_layers() in Pillow: tinted frame, then part A, then part B."""
    frames = frames or load_frames()
    overlays = overlays or states()
    base, first, second = {'Chair': ('chair', 'chair_seat', 'chair_back'), 'Bed': ('bed', 'bed_mattress', 'bed_cover'),
                           'Stool': ('stool_base', None, None)}[shape]
    out = tint(frames[base][facing if shape == 'Chair' else 0], rgb(FINISHES[finish]))
    if a[0]:
        layer = frames['stool_padding'][0] if shape == 'Stool' else overlays[first][facing if shape == 'Chair' else 0]
        out.alpha_composite(tint(layer, a[0]))
    if b and b[0] and shape != 'Stool':
        out.alpha_composite(tint(overlays[second][facing if shape == 'Chair' else 0], b[0]))
    return out


def font(size, bold=False):
    for name in ('DejaVuSans-Bold.ttf' if bold else 'DejaVuSans.ttf',):
        try:
            return ImageFont.truetype(name, size)
        except OSError:
            pass
    return ImageFont.load_default()


BG, PANEL, INK, DIM, FLOOR = (38, 40, 44), (52, 55, 60), (232, 228, 218), (160, 160, 156), (104, 100, 92)
FACINGS = ('south', 'north', 'east', 'west')


def stamp(sheet, sprite, x, y, scale):
    cell = Image.new('RGBA', (32 * scale, 32 * scale), FLOOR + (255,))
    cell.alpha_composite(sprite.resize((32 * scale, 32 * scale), Image.NEAREST))
    sheet.paste(cell, (x, y))


def design_card(sheet, draw, x, y, scale, title, finish, seat, back, mattress, cover, stool, frames, overlays):
    """One column: a chair in four facings, a bed and a stool for one design."""
    cell, gap = 32 * scale, 8
    width = 4 * cell + 3 * gap + 24
    draw.rectangle((x, y, x + width, y + 3 * cell + 196), fill=PANEL)
    draw.text((x + 12, y + 10), title, fill=INK, font=font(17, True))
    cy = y + 40
    for facing in range(4):
        cx = x + 12 + facing * (cell + gap)
        stamp(sheet, render('Chair', finish, seat, back, facing, frames, overlays), cx, cy, scale)
        draw.text((cx, cy + cell + 2), FACINGS[facing], fill=DIM, font=font(11))
    draw.text((x + 12, cy + cell + 18), f'Chair - seat: {seat[1]}; back: {back[1]}', fill=INK, font=font(12))
    cy += cell + 46
    stamp(sheet, render('Bed', finish, mattress, cover, 0, frames, overlays), x + 12, cy, scale)
    stamp(sheet, render('Bed', finish, mattress, (None, 'bare'), 0, frames, overlays), x + 12 + cell + gap, cy, scale)
    stamp(sheet, render('Bed', finish, (None, 'bare'), cover, 0, frames, overlays), x + 12 + 2 * (cell + gap), cy, scale)
    stamp(sheet, render('Bed', finish, (None, 'bare'), (None, 'bare'), 0, frames, overlays), x + 12 + 3 * (cell + gap), cy, scale)
    for k, label in enumerate(('both', 'mattress', 'cover', 'bare')):
        draw.text((x + 12 + k * (cell + gap), cy + cell + 2), label, fill=DIM, font=font(11))
    draw.text((x + 12, cy + cell + 18), f'Bed - mattress: {mattress[1]}; cover: {cover[1]}', fill=INK, font=font(12))
    cy += cell + 46
    stamp(sheet, render('Stool', finish, stool, None, 0, frames, overlays), x + 12, cy, scale)
    stamp(sheet, render('Stool', finish, (None, 'bare'), None, 0, frames, overlays), x + 12 + cell + gap, cy, scale)
    for k, label in enumerate(('fitted', 'bare')):
        draw.text((x + 12 + k * (cell + gap), cy + cell + 2), label, fill=DIM, font=font(11))
    draw.text((x + 12, cy + cell + 18), f'Stool - seat: {stool[1]}', fill=INK, font=font(12))
    return width


DESIGNS = (
    ('Natural finish', 'Natural', part('cloth', 'pale woad blue'), part('wool', 'red ochre'),
     part('wool', 'oatmeal'), part('cloth', 'woad blue'), part('cloth', 'pale woad blue')),
    ('Honey finish', 'Honey', part('cloth', 'moss green'), part('cloth', 'undyed'),
     part('cloth', 'undyed'), part('wool', 'madder red'), part('wool', 'red ochre')),
    ('Dark finish', 'Dark', part('leather'), part('leather'),
     part('leather'), part('wool', 'moss green'), part('leather')),
)


def designs_sheet(output, scale, heading, note, designs=DESIGNS):
    frames, overlays = load_frames(), states()
    card = 4 * 32 * scale + 3 * 8 + 24
    width = 24 + len(designs) * (card + 16)
    height = 96 + 3 * 32 * scale + 196 + 40
    sheet = Image.new('RGB', (width, height), BG)
    draw = ImageDraw.Draw(sheet)
    draw.text((24, 18), heading, fill=INK, font=font(24, True))
    draw.text((24, 52), note, fill=DIM, font=font(13))
    for k, design in enumerate(designs):
        design_card(sheet, draw, 24 + k * (card + 16), 84, scale, *design, frames, overlays)
    draw.text((24, height - 28), 'Composited from the game sprites with the in-game tints - not a client screenshot',
              fill=DIM, font=font(12))
    sheet.save(output)


def slots_sheet(output, scale):
    """Each slot on its own: bare frame, one part, the other part, both."""
    frames, overlays = load_frames(), states()
    bare = (None, 'bare')
    blue, red = part('cloth', 'pale woad blue'), part('wool', 'red ochre')
    rows = (
        ('Chair, front', 'Chair', 0, ('bare', 'seat', 'back', 'seat and back')),
        ('Chair, back', 'Chair', 1, ('bare', 'seat', 'back', 'seat and back')),
        ('Chair, side', 'Chair', 2, ('bare', 'seat', 'back', 'seat and back')),
        ('Bed', 'Bed', 0, ('bare', 'mattress', 'cover', 'mattress and cover')),
        ('Portable stool', 'Stool', 0, ('bare', 'seat')),
    )
    cell, pitch = 32 * scale, 32 * scale + 44
    width, height = 170 + 4 * pitch + 12, 96 + len(rows) * (cell + 34) + 36
    sheet = Image.new('RGB', (width, height), BG)
    draw = ImageDraw.Draw(sheet)
    draw.text((24, 18), 'Independent upholstery slots', fill=INK, font=font(24, True))
    draw.text((24, 52), f'First part: {blue[1]}. Second part: {red[1]}. Natural finish.', fill=DIM, font=font(13))
    for r, (label, shape, facing, names) in enumerate(rows):
        y = 88 + r * (cell + 34)
        draw.text((24, y + cell // 2 - 8), label, fill=INK, font=font(14, True))
        for c, name in enumerate(names):
            a = blue if c in (1, 3) else bare
            b = red if c in (2, 3) else bare
            stamp(sheet, render(shape, 'Natural', a, b, facing, frames, overlays), 170 + c * pitch, y, scale)
            draw.text((170 + c * pitch, y + cell + 3), name, fill=DIM, font=font(11))
    draw.text((24, height - 28), 'Composited from the game sprites with the in-game tints - not a client screenshot',
              fill=DIM, font=font(12))
    sheet.save(output)


def review_sheet(output):
    """4x review sheet: the raw grey overlays, then every design in every facing."""
    frames, overlays = load_frames(), states()
    scale, cell = 4, 128
    raw = [(name, img) for name, images in overlays.items() for img in images]
    designs_png = Path(output).with_suffix('.designs.tmp.png')
    designs_sheet(designs_png, scale, 'Modular furniture upholstery - redrawn overlays',
                  'Seat and back, mattress and cover, stool seat; cloth dyed, wool dyed at a softer tone, leather undyed.')
    with Image.open(designs_png) as lower:
        lower = lower.convert('RGB')
    designs_png.unlink()
    width = max(lower.width, 24 + len(raw) * (cell + 8) + 16)
    sheet = Image.new('RGB', (width, lower.height + 2 * cell + 96), BG)
    draw = ImageDraw.Draw(sheet)
    draw.text((24, 12), 'furniture_upholstery.dmi - grey overlays alone, then over the untinted stock frame', fill=INK, font=font(15, True))
    for k, (name, img) in enumerate(raw):
        x = 24 + k * (cell + 8)
        stamp(sheet, img, x, 40, scale)
        base = frames['chair' if name.startswith('chair') else 'bed']
        facing = [i for i, (n, _) in enumerate(raw) if n == name].index(k)
        under = base[facing if name.startswith('chair') else 0].copy()
        under.alpha_composite(img)
        stamp(sheet, under, x, 40 + cell + 8, scale)
        draw.text((x, 40 + 2 * cell + 12), f'{name} {FACINGS[facing] if name.startswith("chair") else ""}', fill=DIM, font=font(10))
    sheet.paste(lower, (0, 2 * cell + 96))
    sheet.save(output)


if __name__ == '__main__':
    args = sys.argv[1:]
    if '--check' in args:
        check()
    elif '--preview' in args:
        review_sheet(args[args.index('--preview') + 1])
    elif '--docs' in args:
        designs_sheet(DOCS / 'modular-furniture-preview.png', 3, 'Modular furniture',
                      'One furniture project: a chair, bed or stool, a wood finish and separately fitted upholstery.')
        slots_sheet(DOCS / 'modular-upholstery-slots.png', 3)
    else:
        build(Path(args[0]) if args else TARGET)
