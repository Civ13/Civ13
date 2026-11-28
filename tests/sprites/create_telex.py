"""Original scripted 32px art for the 1930s telex (teleprinter) machine.

Every pixel comes from the fixed palette and the rectangles and points placed
in this file; there is no external, traced or generated artwork. Released
under Civ13's AGPL-3.0 licence. Run with Pillow from the repository root:

    python3 tests/sprites/create_telex.py [--preview sheet.png]

It writes icons/obj/telex.dmi (32x32, dirs = 1) with these states:

- telex: dark green enamel cast body seen from the front and above, a stepped
  keyboard deck with cream keys and a space bar, a brass answer-back drum on
  the front, and an empty roll holder (bare spindle) at the back.
- telex_paper: the same machine with a paper roll on the spindle and a short
  blank tongue of paper standing up out of the platen.
- telex_printing: 4 frames, delay 2 each. The print head steps along the
  platen, typed lines scroll up the longer paper tongue and the line lamp on
  the front flickers.

The outline weight, flat shading and front-and-above view follow "telegraph",
"teleprinter0" and "radio_vintage" in icons/obj/device.dmi. create_fax_machine.py
imports the canvas, DMI writer and preview from this file. To change the look,
edit this script and rerun it; do not hand-edit the DMI.
"""
import sys
from pathlib import Path
from PIL import Image, ImageDraw, PngImagePlugin

ROOT = Path(__file__).resolve().parents[2]
S = 32
DMI = 'icons/obj/telex.dmi'

PAL = {
    'outline': '#121a12',
    'g_hi': '#6b8f64', 'g_top': '#4a6c49', 'g_front': '#39563a', 'g_shade': '#2a4130',
    'bed': '#161a17',                                   # key bed and platen slot
    'key': '#ece2c2', 'key_sh': '#a39a78',
    'steel': '#8d9093', 'steel_hi': '#c3c6c8', 'steel_dk': '#4a4d50',
    'brass': '#c59016', 'brass_hi': '#e6c04a', 'brass_dk': '#7d5a0c',
    'paper': '#ffffff', 'paper_sh': '#e7e6e6', 'paper_dk': '#b9b8b2', 'paper_edge': '#8c8b84',
    'ink': '#5b5b60',
    'lamp_off': '#5c2f12', 'lamp_on': '#ffb52e',
}


class Canvas:
    """A 32x32 frame drawn with palette names; coordinates are inclusive."""

    def __init__(self, pal):
        self.pal = pal
        self.im = Image.new('RGBA', (S, S))
        self.p = self.im.load()

    def px(self, x, y, c):
        if 0 <= x < S and 0 <= y < S:
            h = self.pal[c]
            self.p[x, y] = tuple(int(h[i:i + 2], 16) for i in (1, 3, 5)) + (255,)

    def rect(self, x0, y0, x1, y1, c):
        for y in range(y0, y1 + 1):
            for x in range(x0, x1 + 1):
                self.px(x, y, c)

    def pts(self, c, *points):
        for x, y in points:
            self.px(x, y, c)

    def clear(self, *points):
        for x, y in points:
            self.p[x, y] = (0, 0, 0, 0)


def body(c):
    # ---- roll holder: two cast brackets and a bare steel spindle, at the back
    c.rect(6, 5, 9, 11, 'outline')
    c.rect(22, 5, 25, 11, 'outline')
    c.rect(7, 6, 8, 11, 'g_front')
    c.rect(23, 6, 24, 11, 'g_front')
    c.pts('g_hi', (7, 6), (23, 6))
    c.pts('g_shade', (8, 10), (24, 10), (8, 11), (24, 11))
    c.rect(9, 8, 22, 8, 'steel')
    c.rect(9, 9, 22, 9, 'steel_dk')
    c.pts('steel_hi', (11, 8), (12, 8), (19, 8))
    # ---- upper casting: top face, then front face
    c.rect(5, 11, 26, 20, 'outline')
    c.rect(6, 12, 25, 15, 'g_top')
    c.rect(6, 12, 25, 12, 'g_hi')
    c.rect(6, 16, 25, 19, 'g_front')
    c.rect(6, 19, 25, 19, 'g_shade')
    c.rect(25, 13, 25, 19, 'g_shade')
    c.clear((5, 11), (26, 11))
    c.pts('outline', (6, 12), (25, 12))
    # platen roller and the slot the type strikes through
    c.rect(9, 13, 22, 13, 'steel_dk')
    c.pts('steel', (10, 13), (14, 13), (18, 13), (21, 13))
    c.rect(9, 14, 22, 14, 'bed')
    # maker's plate, lamp and the brass answer-back drum on the front
    c.rect(8, 17, 12, 17, 'brass')
    c.pts('brass_hi', (8, 17), (9, 17))
    c.px(15, 17, 'lamp_off')
    c.rect(19, 16, 22, 19, 'brass_dk')
    c.rect(20, 16, 21, 19, 'brass')
    c.rect(19, 17, 22, 18, 'brass')
    c.rect(20, 17, 21, 18, 'bed')
    c.pts('brass_hi', (20, 16), (19, 17))
    # ---- keyboard deck, a step wider than the casting above it
    c.rect(3, 20, 28, 29, 'outline')
    c.rect(4, 21, 27, 26, 'g_top')
    c.rect(4, 21, 27, 21, 'g_hi')
    c.rect(4, 27, 27, 28, 'g_front')
    c.rect(4, 28, 27, 28, 'g_shade')
    c.rect(27, 22, 27, 28, 'g_shade')
    c.clear((3, 20), (28, 20), (3, 29), (28, 29))
    c.pts('outline', (4, 21), (27, 21), (4, 28), (27, 28))
    c.rect(6, 22, 25, 26, 'bed')
    for x in range(7, 25, 2):                 # three staggered rows of keys
        c.px(x, 22, 'key')
        c.px(x + 1, 23, 'key')
    for x in range(7, 25, 2):
        c.px(x, 24, 'key_sh')
    c.pts('key', (7, 24), (9, 24), (23, 24))
    c.rect(11, 25, 20, 25, 'key')             # space bar
    c.rect(11, 26, 20, 26, 'key_sh')


def roll(c):
    """Paper roll on the spindle, lit from above."""
    c.rect(9, 5, 22, 11, 'paper_edge')
    c.rect(10, 6, 21, 10, 'paper')
    c.rect(10, 9, 21, 9, 'paper_sh')
    c.rect(10, 10, 21, 10, 'paper_dk')
    c.clear((9, 5), (22, 5))
    c.pts('paper_edge', (10, 6), (21, 6))
    c.pts('paper_sh', (10, 7), (10, 8), (21, 7), (21, 8))   # rounded ends
    c.pts('steel_dk', (9, 8), (22, 8))                      # spindle ends


def tongue(c, top, lines=()):
    """Paper standing up out of the platen, in front of the roll."""
    c.rect(11, top, 20, 13, 'paper_edge')
    c.rect(12, top + 1, 19, 13, 'paper')
    c.rect(12, 13, 19, 13, 'paper_sh')
    for y, x1 in lines:
        if top + 1 < y < 13:
            c.rect(13, y, x1, y, 'ink')


def frame(paper=False, step=None):
    c = Canvas(PAL)
    body(c)
    if paper:
        roll(c)
        if step is None:
            tongue(c, 7)
        else:
            head = 12 + step * 2
            # typed lines 3px apart climb 1px a frame; the newest stops at the head
            lines = [(y, 18) for y in range(12 - step, 2, -4)]
            lines[0] = (lines[0][0], min(18, head)) if step else lines[0]
            tongue(c, 3, lines)
            c.rect(head, 14, head + 1, 14, 'steel_hi')      # print head in the slot
            c.px(head, 13, 'steel_dk')
            if step % 2 == 0:
                c.px(15, 17, 'lamp_on')
    return c.im


def states():
    """[(state, frames, delay)] in sheet order."""
    return [
        ('telex', [frame()], 0),
        ('telex_paper', [frame(paper=True)], 0),
        ('telex_printing', [frame(paper=True, step=i) for i in range(4)], 2),
    ]


def write_sheet(path, sts):
    """Write the whole DMI: one row of frames per state list, zTXt Description."""
    frames = [f for _, frs, _ in sts for f in frs]
    cols = int(len(frames) ** 0.5 + 0.999)
    sheet = Image.new('RGBA', (cols * S, -(-len(frames) // cols) * S))
    for i, f in enumerate(frames):
        sheet.paste(f, ((i % cols) * S, (i // cols) * S))
    text = '# BEGIN DMI\nversion = 4.0\n\twidth = 32\n\theight = 32\n'
    for name, frs, delay in sts:
        text += 'state = "%s"\n\tdirs = 1\n\tframes = %d\n' % (name, len(frs))
        if len(frs) > 1:
            text += '\tdelay = %s\n' % ','.join([str(delay)] * len(frs))
    text += '# END DMI\n'
    meta = PngImagePlugin.PngInfo()
    meta.add_text('Description', text, zip=True)
    sheet.save(path, format='PNG', pnginfo=meta, optimize=True)


def preview(groups, out):
    """Review sheet of the actual sprite pixels at 4x and 1x; not a screenshot.

    groups is [(dmi path, states())]; each frame of an animation gets a cell."""
    z, pad, cell = 4, 12, S * 4 + 12
    cells = [[(name if len(frs) == 1 else '%s %d/%d d%d' % (name, i + 1, len(frs), delay), f)
              for name, frs, delay in sts for i, f in enumerate(frs)] for _, sts in groups]
    row_h = 20 + 14 + S * z + 6 + S + 12
    img = Image.new('RGBA', (pad + max(len(r) for r in cells) * (cell + 36), row_h * len(groups) + pad),
                    (58, 52, 46, 255))
    d = ImageDraw.Draw(img)
    for g, ((rel, _), row) in enumerate(zip(groups, cells)):
        y = pad + g * row_h
        d.text((pad, y), '%s - 4x, then 1x' % rel, fill='white')
        for i, (label, f) in enumerate(row):
            x = pad + i * (cell + 36)
            d.text((x, y + 18), label, fill=(235, 235, 220))
            d.rectangle((x, y + 34, x + S * z - 1, y + 34 + S * z - 1), fill=(124, 96, 62, 255))
            img.alpha_composite(f.resize((S * z, S * z), Image.NEAREST), (x, y + 34))
            d.rectangle((x, y + 40 + S * z, x + S - 1, y + 40 + S * z + S - 1), fill=(124, 96, 62, 255))
            img.alpha_composite(f, (x, y + 40 + S * z))
    img.save(out)


if __name__ == '__main__':
    write_sheet(ROOT / DMI, states())
    if '--preview' in sys.argv:
        preview([(DMI, states())], sys.argv[sys.argv.index('--preview') + 1])
