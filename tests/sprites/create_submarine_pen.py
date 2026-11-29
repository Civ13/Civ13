"""Hand-placed sprites for the submarine pen in icons/obj/submarine_pen.dmi.
The pen used the shared grey `workbench` state of icons/obj/structures.dmi;
here it is a concrete boat pen seen from the front and a little above, with
the light at the upper left:

  submarine_pen     a board-marked concrete bunker under a thick roof slab
                    with two vent cowls, a hazard-striped lintel over the
                    mouth, and in the mouth a submarine bow on, sitting on
                    keel blocks on the slip: steel hull, bow planes, the two
                    tube doors, and a sail with the factory orange stripe.
                    Beside the bunker stand the press's switch cabinet with
                    a green lamp and a floodlight mast
  submarine_pen_on  the same while a boat is being built: four frames of
                    welding flash and sparks on the hull, the cabinet lamp
                    winking amber and the floodlight lit

Every pixel is placed by this script from a fixed palette (Pillow only); no
external or generated artwork. The timber, iron and fire colours are those of
icons/obj/workshop_machines.dmi. The sprite keeps 1px clear on the left,
right and bottom of the tile.

Run with Pillow to reproduce the sheet. `--check` verifies the committed sheet
matches, `--preview <png>` writes a before and after review sheet and
`--gif <gif>` writes the working loop enlarged.
Released under Civ13 AGPL-3.0.
"""
import sys
from pathlib import Path
from PIL import Image, ImageDraw, PngImagePlugin

sys.path.insert(0, str(Path(__file__).resolve().parent))
from create_clay_lime_fire import Frame, TIMBER, IRON, FIRE, OUT, grain  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
SHEET = ROOT / 'icons/obj/submarine_pen.dmi'
OLD_SHEET = ROOT / 'icons/obj/structures.dmi'

# poured concrete: glint, light, mid, shade, deep
CON = [(206, 206, 198), (176, 176, 168), (146, 146, 140), (112, 112, 110), (80, 80, 82)]
# the dark inside the pen: back wall, mid, near the mouth, wet floor
DARK = [(22, 24, 30), (30, 33, 40), (40, 44, 52), (54, 58, 64)]
# hull steel: glint, light, mid, shade, deep
HULL = [(166, 176, 186), (122, 132, 144), (86, 96, 108), (58, 66, 78), (36, 42, 52)]
STRIPE = [(244, 168, 60), (232, 150, 40), (176, 104, 28)]      # factory orange
HAZ_Y = [(238, 200, 54), (196, 158, 36)]
HAZ_K = (36, 34, 34)
# cabinet enamel: light, mid, shade
CAB = [(96, 122, 108), (70, 94, 84), (46, 64, 60)]
LAMP_G = [(150, 240, 150), (60, 170, 80)]
LAMP_A = [(255, 222, 130), (236, 150, 40)]
LAMP_OFF = (90, 70, 40)
FLOOD_OFF = (150, 150, 140)
FLOOD_ON = [(255, 250, 214), (255, 232, 150)]
ARC = [(255, 255, 255), (190, 226, 255), (120, 170, 240)]
DELAY = 2

# where the welder's arc sits on the hull in each working frame, and the
# sparks thrown from it
ARCS = ((8, 22), (16, 22), (8, 26), (16, 26))
SPARKS = (
    ((6, 20), (6, 24), (9, 19)),
    ((18, 20), (18, 25), (15, 18), (19, 22)),
    ((6, 27), (10, 28), (5, 24)),
    ((18, 27), (19, 24), (14, 28), (17, 19)),
)


def bunker(f):
    # --- roof slab, seen from above: x 2..24, y 3..9 ---
    for y in range(3, 10):
        for x in range(2, 25):
            c = CON[1]
            if y == 3:
                c = CON[0]                   # the far edge catches the light
            elif x % 6 == 0:
                c = CON[2]                   # joints between the pours
            elif grain(x, y, 5) == 0:
                c = CON[2]
            elif grain(x, y, 9) == 1 and x < 12:
                c = CON[0]
            if x == 24:
                c = CON[2]
            if x == 2:
                c = CON[0]
            f.put(x, y, c)
    # two vent cowls on the roof, each with its shadow down and to the right
    for x0 in (5, 15):
        f.rect(x0, 4, x0 + 3, 6, IRON[1])
        f.hline(x0, x0 + 3, 4, IRON[0])
        f.rect(x0 + 1, 5, x0 + 2, 5, DARK[0])
        f.hline(x0 + 1, x0 + 4, 7, CON[3])
        f.vline(x0 + 4, 5, 7, CON[3])
    # --- the slab's front edge, 3px thick ---
    for x in range(2, 25):
        f.put(x, 10, CON[1] if x < 23 else CON[2])
        f.put(x, 11, CON[2])
        f.put(x, 12, CON[3])
        if x % 6 == 0:
            f.put(x, 10, CON[2])
            f.put(x, 11, CON[3])
    f.put(2, 10, CON[0])
    # --- front wall: x 2..24, y 13..29 ---
    for y in range(13, 30):
        for x in range(2, 25):
            c = CON[2]
            if (y - 13) % 4 == 3:
                c = CON[3]                   # board marks from the formwork
            elif grain(x, y, 3) == 0:
                c = CON[3]
            if x <= 3 and c == CON[2]:
                c = CON[1]                   # the lit corner
            if x >= 23:
                c = CON[3]
            if y == 13:
                c = CON[4]                   # shade under the slab
            if y == 29:
                c = CON[4]
            f.put(x, y, c)
    # rust weeping from the slab down the right pier
    f.pts((132, 108, 92), (22, 15), (22, 16), (22, 18), (3, 14), (3, 15))
    # --- hazard lintel over the mouth ---
    for x in range(4, 21):
        for y in (14, 15):
            band = (x + (y - 14)) % 4 < 2
            f.put(x, y, (HAZ_Y[0] if y == 14 else HAZ_Y[1]) if band else HAZ_K)
    # --- the mouth: x 4..20, y 16..29 ---
    for y in range(16, 30):
        for x in range(4, 21):
            c = DARK[0] if y < 21 else DARK[1]
            if x in (4, 20):
                c = DARK[2]                  # the jambs, a little lit
            if x == 5 or x == 19:
                c = DARK[1]
            if y >= 28:
                c = DARK[3] if x not in (4, 20) else DARK[2]   # the slip floor
            f.put(x, y, c)
    f.hline(5, 19, 16, DARK[0])
    # the slip rails running out to the sill
    f.hline(5, 19, 29, IRON[2])
    f.pts(IRON[0], (6, 29), (18, 29))


def boat(f):
    """A submarine bow on in the mouth, on keel blocks."""
    cx, cy, rx, ry = 12.0, 24.0, 5.6, 4.2
    for y in range(19, 29):
        for x in range(5, 20):
            nx, ny = (x - cx) / rx, (y - cy) / ry
            if nx * nx + ny * ny > 1.0:
                continue
            v = nx * 0.55 + ny * 0.85
            if v < -0.72:
                c = HULL[0]
            elif v < -0.3:
                c = HULL[1]
            elif v < 0.25:
                c = HULL[2]
            elif v < 0.7:
                c = HULL[3]
            else:
                c = HULL[4]
            f.put(x, y, c)
    # bow planes
    f.pts(HULL[1], (5, 24), (6, 24))
    f.pts(HULL[3], (18, 24), (19, 24))
    # the two tube doors and the stem line between them
    f.pts(HULL[4], (9, 24), (10, 24), (9, 25), (10, 25), (14, 24), (15, 24), (14, 25), (15, 25))
    f.pts(HULL[0], (9, 23), (10, 23))
    f.pts(HULL[1], (14, 23), (15, 23))
    f.vline(12, 22, 27, HULL[3])
    # the sail, with the factory orange stripe, and the periscope
    f.rect(10, 17, 14, 20, HULL[2])
    f.vline(10, 17, 20, HULL[1])
    f.vline(14, 17, 20, HULL[3])
    f.hline(10, 13, 17, HULL[0])
    f.put(14, 17, HULL[1])
    f.hline(10, 14, 19, STRIPE[1])
    f.put(10, 19, STRIPE[0])
    f.put(14, 19, STRIPE[2])
    f.put(12, 16, HULL[1])
    # keel blocks under her on the slip
    for x0 in (8, 15):
        f.put(x0, 28, TIMBER[1])
        f.put(x0 + 1, 28, TIMBER[2])
    f.hline(10, 14, 28, DARK[1])             # her shadow on the slip


def works(f, step):
    """The switch cabinet and the floodlight mast right of the bunker."""
    lit = step is not None
    # floodlight mast
    f.vline(27, 9, 19, IRON[1])
    f.rect(25, 6, 28, 8, IRON[1])
    f.hline(25, 28, 6, IRON[0])
    f.put(29, 7, IRON[2])
    if lit:
        f.pts(FLOOD_ON[0], (25, 8), (26, 8))
        f.pts(FLOOD_ON[1], (25, 7), (24, 8), (24, 9), (25, 9))
    else:
        f.pts(FLOOD_OFF, (25, 8), (26, 8))
    # cabinet, against the bunker's right pier
    f.rect(25, 20, 29, 29, CAB[1])
    f.hline(25, 29, 20, CAB[0])
    f.vline(25, 21, 29, CAB[0])
    f.vline(29, 20, 29, CAB[2])
    f.hline(25, 29, 29, CAB[2])
    f.rect(26, 24, 28, 25, (222, 222, 208))  # the dial
    f.put(27, 24, HAZ_K)
    f.pts(IRON[2], (26, 27), (28, 27))       # switches
    f.put(27, 27, IRON[0])
    if not lit:
        f.put(27, 22, LAMP_G[0])
        f.put(28, 22, LAMP_G[1])
    elif step % 2 == 0:
        f.put(27, 22, LAMP_A[0])
        f.put(28, 22, LAMP_A[1])
    else:
        f.pts(LAMP_OFF, (27, 22), (28, 22))


def pen(step=None):
    f = Frame()
    bunker(f)
    boat(f)
    works(f, step)
    f.outline()
    im = f.image()
    if step is not None:
        ax, ay = ARCS[step]
        px = im.load()
        # the glow first, then the arc itself and its sparks
        for dx in range(-2, 3):
            for dy in range(-2, 3):
                x, y = ax + dx, ay + dy
                if abs(dx) + abs(dy) > 2 or not (5 <= x <= 19 and 16 <= y <= 28):
                    continue
                r, g, b, a = px[x, y]
                k = 0.55 if abs(dx) + abs(dy) == 1 else 0.3
                px[x, y] = (int(r + (ARC[2][0] - r) * k), int(g + (ARC[2][1] - g) * k),
                            int(b + (ARC[2][2] - b) * k), 255)
        px[ax, ay] = ARC[0] + (255,)
        px[ax + (1 if step % 2 else -1), ay] = ARC[1] + (255,)
        for i, (x, y) in enumerate(SPARKS[step]):
            px[x, y] = (FIRE[0] if i == 0 else FIRE[1] if i < 3 else FIRE[2]) + (255,)
    return im


def states():
    """[(state, [frame images])] in sheet order."""
    return [
        ('submarine_pen', [pen()]),
        ('submarine_pen_on', [pen(i) for i in range(4)]),
    ]


def build():
    frames = [im for _, ims in states() for im in ims]
    cols = int(len(frames) ** 0.5 + 0.999)
    rows = (len(frames) + cols - 1) // cols
    sheet = Image.new('RGBA', (cols * 32, rows * 32))
    for i, im in enumerate(frames):
        sheet.paste(im, ((i % cols) * 32, (i // cols) * 32))
    text = '# BEGIN DMI\nversion = 4.0\n\twidth = 32\n\theight = 32\n'
    for name, ims in states():
        text += 'state = "%s"\n\tdirs = 1\n\tframes = %d\n' % (name, len(ims))
        if len(ims) > 1:
            text += '\tdelay = %s\n' % ','.join([str(DELAY)] * len(ims))
    text += '# END DMI\n'
    return sheet, text


def write_dmi():
    sheet, text = build()
    for im in (im for _, ims in states() for im in ims):
        box = im.getbbox()
        assert box[0] >= 1 and box[2] <= 31 and box[3] <= 31, box
    meta = PngImagePlugin.PngInfo()
    meta.add_text('Description', text, zip=True)
    sheet.save(SHEET, 'PNG', pnginfo=meta, optimize=True)


def check():
    sheet, text = build()
    old = Image.open(SHEET)
    return old.info.get('Description') == text and old.convert('RGBA').tobytes() == sheet.tobytes()


def old_frame(state):
    """The first frame of a state in the shared structures sheet."""
    sheet = Image.open(OLD_SHEET)
    index = 0
    name = None
    dirs = 1
    for line in sheet.info['Description'].split('\n'):
        if line.startswith('state = '):
            name = line[9:-1]
            dirs = 1
            if name == state:
                break
        elif line.startswith('\tdirs'):
            dirs = int(line.split('=')[1])
        elif line.startswith('\tframes'):
            index += dirs * int(line.split('=')[1])
    cols = sheet.size[0] // 32
    x, y = (index % cols) * 32, (index // cols) * 32
    return sheet.convert('RGBA').crop((x, y, x + 32, y + 32))


# sand, a plank dock, stone paving and open sea
GROUNDS = ((204, 186, 140, 255), (132, 100, 66, 255), (120, 118, 112, 255), (44, 84, 112, 255))


def preview(path, scale=8):
    """The old sprite, then the new idle and the four working frames on sand;
    the idle on a dock, on paving and against the sea; and all at 1x."""
    pad, label = 8, 16
    big = 32 * scale
    cell = big + pad
    new = [im for _, ims in states() for im in ims]
    rows = (
        ('BEFORE (the shared workbench), then AFTER: idle and the four working frames',
         [(old_frame('workbench'), GROUNDS[0])] + [(im, GROUNDS[0]) for im in new]),
        ('AFTER: idle on a dock, on paving and against the sea; working on a dock; 1x',
         [(new[0], GROUNDS[1]), (new[0], GROUNDS[2]), (new[0], GROUNDS[3]), (new[1], GROUNDS[1])]),
    )
    out = Image.new('RGBA', (pad + 6 * cell, pad + 2 * (label + cell)), (24, 24, 24, 255))
    draw = ImageDraw.Draw(out)
    for r, (title, shown) in enumerate(rows):
        y = pad + r * (label + cell)
        draw.text((pad, y), title, fill=(230, 230, 230, 255))
        y += label
        for i, (fr, bg) in enumerate(shown):
            tile = Image.new('RGBA', (big, big), bg)
            tile.alpha_composite(fr.resize((big, big), Image.NEAREST))
            out.paste(tile, (pad + i * cell, y))
    y = pad + label + cell + label
    for i, (fr, bg) in enumerate(((old_frame('workbench'), GROUNDS[0]), (new[0], GROUNDS[0]),
                                  (new[0], GROUNDS[1]), (new[0], GROUNDS[3]), (new[2], GROUNDS[1]))):
        small = Image.new('RGBA', (32, 32), bg)
        small.alpha_composite(fr)
        out.paste(small, (pad + 4 * cell + i * 40, y))
    out.save(path)


def gif(path, scale=8):
    big = 32 * scale
    frames = []
    for im in states()[1][1]:
        tile = Image.new('RGBA', (big, big), GROUNDS[1])
        tile.alpha_composite(im.resize((big, big), Image.NEAREST))
        frames.append(tile.convert('P', palette=Image.ADAPTIVE))
    frames[0].save(path, save_all=True, append_images=frames[1:], duration=DELAY * 100, loop=0)


if __name__ == '__main__':
    if '--check' in sys.argv:
        if not check():
            sys.exit('stale sheet: ' + str(SHEET))
        print('submarine pen sheet matches')
    else:
        write_dmi()
    if '--preview' in sys.argv:
        preview(sys.argv[sys.argv.index('--preview') + 1])
    if '--gif' in sys.argv:
        gif(sys.argv[sys.argv.index('--gif') + 1])
