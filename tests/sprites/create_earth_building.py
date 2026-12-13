"""Hand-placed sprites for earth building in icons/obj/earth_building.dmi:
cob walls (monolithic clay and straw raised in lifts) and adobe walls (sun
dried mud bricks), their building stages and doorways, the cob mix heaps and
the wet and dried adobe brick stacks. Every pixel is placed by this script
from fixed palettes with a seeded random source (Pillow only); no external or
generated artwork.

Run with Pillow to reproduce the sheet. `--check` verifies the committed
sheet matches and `--preview <png>` writes an enlarged, labelled review sheet.
Released under Civ13 AGPL-3.0.
"""
import random
import sys
from pathlib import Path
from PIL import Image, ImageDraw, PngImagePlugin

ROOT = Path(__file__).resolve().parents[2]
SHEET = ROOT / 'icons/obj/earth_building.dmi'

# dried cob: lit, mid, shade, deep shade
COB = [(196, 150, 92), (176, 130, 76), (150, 108, 62), (118, 82, 46)]
# freshly laid, still wet cob
WET = [(138, 98, 58), (116, 80, 46), (94, 62, 36), (72, 46, 28)]
# straw flecks on dry and on wet earth
STRAW = [(232, 208, 132), (212, 184, 108)]
STRAW_WET = [(190, 164, 96), (166, 140, 80)]
# sun-dried adobe brick: lit, face, shade, mud joint, deep shade
ADOBE = [(226, 202, 158), (212, 186, 142), (194, 166, 122), (180, 152, 110), (146, 120, 84)]
# wet moulded brick: lit, face, shade, joint, deep
ADOBE_WET = [(140, 102, 64), (120, 86, 52), (98, 68, 40), (84, 58, 34), (62, 42, 26)]
OUT = (58, 40, 26)


def clamp(v):
    return max(0, min(255, int(v)))


def tint(c, d):
    return (clamp(c[0] + d), clamp(c[1] + d), clamp(c[2] + d * 0.8))


class Frame:
    def __init__(self):
        self.px = {}

    def put(self, x, y, c):
        if 0 <= x < 32 and 0 <= y < 32:
            self.px[(x, y)] = c

    def cut(self, x, y):
        self.px.pop((x, y), None)

    def image(self):
        im = Image.new('RGBA', (32, 32))
        for (x, y), c in self.px.items():
            im.putpixel((x, y), tuple(c) + (255,))
        return im


def wavy(rng, base, amp=1, n=32):
    """A slowly wandering row height for each column, for hand-shaped edges."""
    out, v = [], 0
    for x in range(n):
        if x % 3 == 0:
            v = max(-amp, min(amp, v + rng.choice((-1, 0, 0, 1))))
        out.append(base + v)
    return out


def straw(f, rng, n, dry=True, inside=None):
    """Short straw ends showing in the earth; only drawn over existing pixels."""
    pal = STRAW if dry else STRAW_WET
    keys = sorted(inside if inside is not None else f.px)
    for _ in range(n):
        x, y = rng.choice(keys)
        dx, dy = rng.choice(((1, 0), (1, 0), (1, -1), (1, 1), (0, 1)))
        if (x + dx, y + dy) in f.px and (x, y) in f.px:
            f.put(x, y, pal[0])
            f.put(x + dx, y + dy, pal[1])


# ------------------------------------------------------------------- cob --

def cob_mass(f, rng, top, opening=None):
    """Cob from row `top` down to the ground, in lifts about 11 pixels deep.
    Each lift bulges: lit along its upper edge, shaded where it tucks under."""
    rows = (10, 21) if top == 0 else tuple(range(top + 8, 30, 8))
    seams = [wavy(rng, y) for y in rows]
    crest = wavy(rng, top, 1) if top > 0 else [0] * 32
    for x in range(32):
        y0 = crest[x]
        if top > 0 and x in (0, 31):
            y0 += 1                     # soft shoulders on an unfinished lift
        for y in range(y0, 32):
            if opening and opening(x, y):
                continue
            # which lift, and how far down it
            lift_top = y0
            lift_bot = 31
            for s in seams:
                if s[x] <= y:
                    lift_top = max(lift_top, s[x])
                elif s[x] > y:
                    lift_bot = min(lift_bot, s[x] - 1)
            wet = top > 0 and (not seams or y < seams[0][x])
            pal = WET if wet else COB
            d = y - lift_top
            if d == 0:
                c = pal[0]
            elif y == lift_bot and lift_bot != 31:
                c = pal[3] if rng.random() < 0.7 else pal[2]
            elif y >= lift_bot - 1 and lift_bot != 31:
                c = pal[2]
            elif d <= 2:
                c = pal[0] if rng.random() < 0.45 else pal[1]
            else:
                c = pal[1]
            if y == 31:
                c = pal[2]
            # lumps and hand marks
            r = rng.random()
            if r < 0.10:
                c = tint(c, -12)
            elif r < 0.20:
                c = tint(c, 9)
            if wet and d == 1 and rng.random() < 0.3:
                c = tint(pal[0], 26)    # wet sheen just under the crest
            f.put(x, y, c)
    return f


def cob_wall(stage=None):
    rng = random.Random(1300 + (stage or 0))
    f = Frame()
    top = {None: 0, 1: 24, 2: 16, 3: 8}[stage]
    cob_mass(f, rng, top)
    dry = {p for p in f.px if p[1] >= (top + 10 if stage else 0)}
    wet = set(f.px) - dry
    if dry:
        straw(f, rng, max(2, len(dry) // 60), True, dry)
    if wet:
        straw(f, rng, max(2, len(wet) // 60), False, wet)
    return f


def cob_doorway():
    rng = random.Random(1310)
    f = Frame()

    def opening(x, y):
        if not (5 <= x <= 26 and y >= 6):
            return False
        # hand-rounded upper corners
        return not ((x in (5, 26) and y <= 8) or (x in (6, 25) and y <= 7) or (x in (7, 8, 23, 24) and y == 6))

    cob_mass(f, rng, 0, opening)
    # the reveal: shaded inner edge of the jambs and the underside of the head
    for (x, y) in sorted(f.px):
        if opening(x + 1, y) or opening(x - 1, y):
            f.put(x, y, COB[3] if x < 16 else COB[2])
        elif opening(x, y + 1):
            f.put(x, y, COB[3])
    straw(f, rng, 6)
    return f


# ----------------------------------------------------------------- adobe --

COURSE = 8      # 7 rows of brick and one of mud
BRICK = 16      # 15 columns of brick and one of mud


def adobe_mass(f, rng, courses, pal, missing=(), opening=None, fresh_top=False):
    """`courses` rows of big mud bricks in running bond, counted from the
    ground. `missing` lists (course, brick) slots not laid yet."""
    for k in range(courses):
        y1 = 31 - k * COURSE
        y0 = y1 - COURSE + 1            # first row is the bed joint above
        off = 0 if k % 2 == 0 else BRICK // 2
        for b in range(-1, 3):
            if (k, b) in missing:
                continue
            x0 = b * BRICK + off
            x1 = x0 + BRICK - 1         # last column is the head joint
            shade = rng.choice((-7, -3, 0, 0, 4, 7))
            for y in range(y0, y1 + 1):
                for x in range(x0, x1 + 1):
                    if not 0 <= x < 32 or (opening and opening(x, y)):
                        continue
                    bx, by = x - x0, y - y0 - 1
                    if y == y0 or x == x1:
                        c = pal[3]
                    else:
                        if by == 0:
                            c = pal[0]
                        elif by == COURSE - 2:
                            c = pal[2]
                        elif bx == 0:
                            c = pal[0] if rng.random() < 0.5 else pal[1]
                        else:
                            c = pal[1]
                        # eroded corners melt into the joint
                        if (bx in (0, BRICK - 2)) and (by in (0, COURSE - 2)) and rng.random() < 0.8:
                            c = pal[3]
                        c = tint(c, shade)
                        r = rng.random()
                        if r < 0.07:
                            c = tint(c, -10)
                        elif r < 0.13:
                            c = tint(c, 8)
                    f.put(x, y, c)
    # ground shadow and, on a rising wall, the wet mud bed on the top course
    for x in range(32):
        if (x, 31) in f.px:
            f.put(x, 31, tint(f.px[(x, 31)], -16))
    if fresh_top:
        for x in range(32):
            ys = [y for y in range(32) if (x, y) in f.px]
            if ys:
                f.put(x, min(ys), ADOBE_WET[1] if rng.random() < 0.7 else ADOBE_WET[0])
    return f


def adobe_straw(f, rng, n, dry=True):
    straw(f, rng, n, dry)


def adobe_wall(stage=None):
    rng = random.Random(1400 + (stage or 0))
    f = Frame()
    if stage is None:
        adobe_mass(f, rng, 4, ADOBE)
        adobe_straw(f, rng, 10)
    else:
        # the top course is part laid, stepping down to the right
        missing = {1: (), 2: ((1, 1), (1, 2)), 3: ((2, 1), (2, 2))}[stage]
        adobe_mass(f, rng, stage, ADOBE, missing, fresh_top=True)
        adobe_straw(f, rng, 3 * stage)
    return f


def adobe_doorway():
    rng = random.Random(1410)
    f = Frame()

    def opening(x, y):
        return 5 <= x <= 26 and y >= 8

    adobe_mass(f, rng, 4, ADOBE, opening=opening)
    # a timber-free mud brick head: one long course over the opening
    for x in range(5, 27):
        f.put(x, 7, ADOBE[4])
    for y in range(8, 32):
        f.put(4, y, ADOBE[4])
        f.put(27, y, ADOBE[2])
    adobe_straw(f, rng, 5)
    return f


# ----------------------------------------------------------------- items --

def outline(f, c=OUT):
    edge = set()
    for (x, y) in f.px:
        for n in ((x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)):
            if n not in f.px:
                edge.add(n)
    for x, y in edge:
        f.put(x, y, c)


def mound(f, rng, cx, base, rx, ry):
    """A slumped heap of wet cob sitting on row `base`, lit from above."""
    body = set()
    for y in range(base - ry, base + 1):
        for x in range(cx - rx, cx + rx + 1):
            nx = (x - cx) / (rx + 0.5)
            ny = (base - y) / (ry + 0.5)
            edge = nx * nx + ny * ny + rng.uniform(-0.06, 0.06)
            if edge <= 1.0:
                lit = ny - abs(nx) * 0.25 - nx * 0.2
                if lit > 0.62:
                    c = WET[0]
                elif lit > 0.25:
                    c = WET[1]
                elif lit > 0.02:
                    c = WET[2]
                else:
                    c = WET[3]
                r = rng.random()
                if r < 0.10:
                    c = tint(c, -10)
                elif r < 0.18:
                    c = tint(c, 12)
                f.put(x, y, c)
                body.add((x, y))
    # wet glint near the crown
    f.put(cx - rx // 3, base - ry + 1, tint(WET[0], 34))
    f.put(cx - rx // 3 + 1, base - ry + 1, tint(WET[0], 20))
    return body


def cob_heap(size):
    rng = random.Random(1500 + size)
    f = Frame()
    if size == 1:
        body = mound(f, rng, 16, 23, 8, 7)
        n = 7
    elif size == 2:
        body = mound(f, rng, 19, 24, 7, 6)
        body |= mound(f, rng, 13, 24, 8, 9)
        n = 11
    else:
        body = mound(f, rng, 21, 25, 8, 7)
        body |= mound(f, rng, 10, 25, 7, 6)
        body |= mound(f, rng, 15, 25, 9, 12)
        n = 16
    straw(f, rng, n, True, body)
    outline(f)
    # loose straw ends poking out of the heap
    for x, y in sorted(body):
        if (x, y - 1) not in body and rng.random() < 0.12:
            f.put(x, y - 1, STRAW[1])
    return f


def brick_block(f, rng, x0, y0, w, pal, cracks):
    """One moulded brick seen from the front and a little from above:
    two rows of lit top face over a four-row front face."""
    for x in range(x0, x0 + w):
        for y in range(y0, y0 + 6):
            if y < y0 + 2:
                c = pal[0] if y == y0 else tint(pal[0], -8)
            elif y == y0 + 5:
                c = pal[2]
            else:
                c = pal[1]
            if x == x0 + w - 1 and y >= y0 + 2:
                c = pal[2]
            r = rng.random()
            if r < 0.08:
                c = tint(c, -9)
            elif r < 0.14:
                c = tint(c, 8)
            f.put(x, y, c)
    for _ in range(cracks):
        x = rng.randrange(x0 + 2, x0 + w - 3)
        y = y0 + 2
        for _ in range(rng.choice((2, 3))):
            f.put(x, y, pal[4])
            y += 1
            x += rng.choice((-1, 0, 1))


def brick_stack(wet):
    rng = random.Random(1600)           # same stack wet and dry
    f = Frame()
    pal = ADOBE_WET if wet else ADOBE
    slots = ((6, 20, 10), (17, 20, 10), (11, 14, 10))
    for x0, y0, w in slots:
        brick_block(f, rng, x0, y0, w, pal, 0 if wet else 1)
    body = set(f.px)
    rng2 = random.Random(1601)
    straw(f, rng2, 5, not wet, body)
    if wet:
        # damp shine on the top faces
        for x0, y0, w in slots:
            f.put(x0 + 2, y0, tint(pal[0], 34))
            f.put(x0 + 3, y0, tint(pal[0], 20))
    outline(f, OUT if wet else (112, 90, 60))
    return f


# ----------------------------------------------------------------- sheet --

def states():
    return [
        ('cob_wall', cob_wall()),
        ('cob_wall_inc1', cob_wall(1)),
        ('cob_wall_inc2', cob_wall(2)),
        ('cob_wall_inc3', cob_wall(3)),
        ('cob_doorway', cob_doorway()),
        ('adobe_wall', adobe_wall()),
        ('adobe_wall_inc1', adobe_wall(1)),
        ('adobe_wall_inc2', adobe_wall(2)),
        ('adobe_wall_inc3', adobe_wall(3)),
        ('adobe_doorway', adobe_doorway()),
        ('cob', cob_heap(1)),
        ('cob2', cob_heap(2)),
        ('cob3', cob_heap(3)),
        ('adobe_bricks_wet', brick_stack(True)),
        ('adobe_bricks', brick_stack(False)),
    ]


def build():
    sts = states()
    cols = int(len(sts) ** 0.5 + 0.999)
    rows = (len(sts) + cols - 1) // cols
    im = Image.new('RGBA', (cols * 32, rows * 32))
    text = '# BEGIN DMI\nversion = 4.0\n\twidth = 32\n\theight = 32\n'
    for i, (name, fr) in enumerate(sts):
        im.paste(fr.image(), ((i % cols) * 32, (i // cols) * 32))
        text += 'state = "%s"\n\tdirs = 1\n\tframes = 1\n' % name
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


def preview(path, scale=4):
    """Every state enlarged on a neutral ground with its name underneath."""
    sts = states()
    cols, pad, label = 5, 10, 14
    cw, ch = 32 * scale + pad, 32 * scale + pad + label
    rows = (len(sts) + cols - 1) // cols
    out = Image.new('RGBA', (pad + cols * cw, pad + rows * ch), (46, 46, 48, 255))
    draw = ImageDraw.Draw(out)
    for i, (name, fr) in enumerate(sts):
        x, y = pad + (i % cols) * cw, pad + (i // cols) * ch
        tile = Image.new('RGBA', (32 * scale, 32 * scale), (128, 128, 128, 255))
        tile.alpha_composite(fr.image().resize((32 * scale, 32 * scale), Image.NEAREST))
        out.paste(tile, (x, y))
        draw.text((x, y + 32 * scale + 2), name, fill=(235, 235, 235, 255))
    Path(path).parent.mkdir(parents=True, exist_ok=True)
    out.save(path)


if __name__ == '__main__':
    if '--check' in sys.argv:
        if not check():
            sys.exit('stale sheet: ' + str(SHEET))
        print('earth building sheet matches')
    else:
        write_dmi()
    if '--preview' in sys.argv:
        preview(sys.argv[sys.argv.index('--preview') + 1])
