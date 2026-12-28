"""Hand-placed sprites for sand casting in icons/obj/casting.dmi: the wooden
molding box in each stage of a casting, the patterns that shape the sand, and
the broken pieces of a casting that went wrong. Every pixel is placed by this
script from a fixed palette (Pillow only); no external or generated artwork.
The sand is the palette of ore_glass in icons/obj/mining.dmi and the molten
metal that of clay_pot_full in icons/obj/metallurgy.dmi.

Run with Pillow to write the sheet. `--check` verifies the committed sheet,
`--preview <png>` writes an 8x review sheet on grass.
Released under Civ13 AGPL-3.0.
"""
import sys
from pathlib import Path
from PIL import Image, PngImagePlugin

ROOT = Path(__file__).resolve().parents[2]
SHEET = ROOT / 'icons/obj/casting.dmi'
SIZE = 32
COLUMNS = 6

EDGE = (38, 24, 16)
WOOD = [(176, 116, 66), (146, 92, 50), (116, 70, 38), (84, 50, 28)]
PALE = [(226, 190, 136), (202, 162, 106), (170, 130, 82), (128, 94, 58)]
SAND = [(222, 206, 176), (204, 184, 152), (182, 160, 130), (152, 130, 104)]
DARK = [(58, 40, 28), (44, 30, 22)]
IRON = [(120, 122, 130), (78, 80, 88)]
MOLTEN = [(255, 250, 150), (255, 190, 40), (252, 110, 10), (180, 50, 10)]
DULL = [(122, 84, 40), (92, 62, 32)]
BRONZE = [(236, 190, 90), (204, 150, 56), (160, 108, 40), (108, 70, 30)]
STEAM = (236, 236, 236, 110)


def grain(x, y, seed=0):
    return (x * 73 + y * 151 + x * y * 29 + seed * 17) % 11


class Canvas:
    def __init__(self):
        self.im = Image.new('RGBA', (SIZE, SIZE))

    def put(self, x, y, c):
        if 0 <= x < SIZE and 0 <= y < SIZE:
            self.im.putpixel((x, y), c if len(c) == 4 else c + (255,))

    def rows(self, y, spans, c):
        """Rows of one colour from y down; each span is (left, right)."""
        for i, (a, b) in enumerate(spans):
            for x in range(a, b + 1):
                self.put(x, y + i, c)

    def outline(self, c=EDGE):
        src = self.im.copy()
        for y in range(SIZE):
            for x in range(SIZE):
                if src.getpixel((x, y))[3]:
                    continue
                for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                    if 0 <= x + dx < SIZE and 0 <= y + dy < SIZE and src.getpixel((x + dx, y + dy))[3] == 255:
                        self.put(x, y, c)
                        break


# The box: open top seen from above (rows 9 to 20), planked front (21 to 28).
TOP, RIM, FRONT, FOOT = 8, 2, 21, 28
LEFT, RIGHT = 2, 29


def box(fill):
    """The molding box; fill(x, y) is the colour of what lies inside it."""
    c = Canvas()
    for y in range(TOP, FRONT):
        for x in range(LEFT, RIGHT + 1):
            inside = LEFT + RIM <= x <= RIGHT - RIM and TOP + RIM <= y < FRONT - RIM
            if inside:
                c.put(x, y, fill(x, y))
            else:
                lit = y < TOP + 1 or x < LEFT + 1 or y == FRONT - RIM
                c.put(x, y, WOOD[0] if lit else WOOD[1])
    for y in range(FRONT, FOOT + 1):
        for x in range(LEFT, RIGHT + 1):
            seam = y == FRONT + 4
            tone = 3 if seam else 2 if y > FRONT + 4 else 1
            if grain(x // 3, y) == 0 and not seam:
                tone += 1 if tone < 3 else 0
            c.put(x, y, WOOD[tone])
    # Corner irons and the two lugs that carry it.
    for x in (LEFT, LEFT + 1, RIGHT - 1, RIGHT):
        for y in range(FRONT, FOOT + 1):
            c.put(x, y, IRON[0] if x in (LEFT, RIGHT - 1) else IRON[1])
    for x in (9, 10, 21, 22):
        c.put(x, FRONT + 2, IRON[0])
        c.put(x, FRONT + 3, IRON[1])
    c.outline()
    return c


def hollow(x, y):
    return DARK[0] if y > TOP + 4 else DARK[1]


def loose(x, y):
    g = grain(x, y)
    return SAND[0] if g < 3 else SAND[2] if g in (5, 8) else SAND[1]


def rammed(x, y):
    if y == TOP + RIM or x == LEFT + RIM:
        return SAND[3]
    return SAND[2] if grain(x, y, 3) == 0 else SAND[1]


def gate(c, tones):
    """The pouring hole on the left and the vent on the right of the sand."""
    for cx, r in ((10, 2), (22, 1)):
        cy = 14
        for y in range(cy - r, cy + r + 1):
            for x in range(cx - r - 1, cx + r + 2):
                d = ((x - cx) / (r + 1)) ** 2 + ((y - cy) / max(1, r)) ** 2
                if d <= 1.01:
                    c.put(x, y, tones[0] if d < 0.3 else tones[1] if d < 0.75 else tones[2])


def box_empty():
    return [box(hollow)]


def box_sand():
    return [box(loose)]


def box_packed():
    c = box(rammed)
    gate(c, (DARK[1], DARK[0], SAND[3]))
    return [c]


def box_pouring():
    c = box(rammed)
    gate(c, MOLTEN)
    return [c]


def box_cooling():
    frames = []
    for i in range(4):
        c = box(rammed)
        gate(c, MOLTEN[2:] + [DULL[1]])
        for cx, phase in ((10, 0), (22, 2)):
            rise = (i + phase) % 4
            for k in range(3):
                c.put(cx + ((k + rise) % 2), 10 - rise - k * 2, STEAM)
        frames.append(c)
    return frames


def box_set(tones=(BRONZE[1], DULL[0], DULL[1])):
    c = box(rammed)
    gate(c, tones)
    return [c]


# Patterns: pale carved wood, lit from the upper left.
BELL = [(15, 16), (13, 18), (12, 19), (12, 19), (11, 20), (11, 20), (11, 20), (10, 21), (10, 21), (9, 22), (8, 23), (7, 24), (7, 24)]
CANNON = [(3, 4), (3, 6), (2, 27), (2, 28), (2, 28), (2, 28), (2, 27), (3, 6), (3, 4)]


def turned(spans, top, bands=(), upright=True, extra=()):
    """A turned wooden shape from its row spans, shaded across the turning."""
    c = Canvas()
    for i, (a, b) in enumerate(spans):
        for x in range(a, b + 1):
            at = (x - a) / max(1, b - a) if upright else i / (len(spans) - 1)
            tone = 1 if at < 0.15 else 0 if at < 0.4 else 1 if at < 0.65 else 2 if at < 0.88 else 3
            if (i if upright else x) in bands:
                tone = min(3, tone + 1)
            c.put(x, top + i, PALE[tone])
    for x, y in extra:
        c.put(x, y, PALE[1 if y < 16 else 3])
    c.outline((74, 50, 30))
    return c


def pattern_bell():
    return [turned(BELL, 9, (3, 10))]


def pattern_cannon():
    return [turned(CANNON, 12, (8, 9, 18, 25), upright=False, extra=[(x, y) for x in (13, 14, 15) for y in (12, 13, 19, 20)])]


def carved(faces, tones, edge):
    """A shape from (left, top, right, bottom, tone) boxes, later ones in front."""
    c = Canvas()
    for a, t, b, u, tone in faces:
        for y in range(t, u + 1):
            for x in range(a, b + 1):
                c.put(x, y, tones[min(3, tone + (1 if x == b and b > a else 0))])
    c.outline(edge)
    return c


# An anvil from the side: face, horn on the left, waist and foot.
ANVIL = [(9, 10, 27, 11, 0), (6, 11, 9, 12, 0), (8, 12, 27, 14, 1), (9, 15, 24, 15, 2), (12, 16, 21, 17, 2),
         (13, 18, 20, 20, 2), (11, 21, 22, 22, 1), (8, 23, 25, 25, 2)]
# A machine bed on two feet, with two uprights and a cross bar.
FRAME = [(7, 7, 10, 20, 1), (21, 7, 24, 20, 1), (7, 7, 24, 9, 0), (11, 10, 20, 10, 2), (3, 20, 28, 21, 0), (3, 22, 28, 24, 1),
         (4, 25, 8, 27, 2), (23, 25, 27, 27, 2)]
WOOD_EDGE = (74, 50, 30)
CAST = [(142, 144, 152), (112, 114, 122), (84, 86, 94), (58, 60, 68)]


def pattern_anvil():
    return [carved(ANVIL, PALE, WOOD_EDGE)]


def pattern_frame():
    return [carved(FRAME, PALE, WOOD_EDGE)]


def machine_frame():
    c = carved(FRAME, CAST, (28, 28, 34))
    for x, y in ((8, 8), (22, 8), (5, 23), (14, 23), (17, 23), (26, 23)):
        c.put(x, y, CAST[3])  # bolt holes
    return [c]


def laid(make):
    """A pattern lying in the sand of the box, small enough to fit in it."""
    im = make()[0].im
    im = im.crop(im.getbbox())
    scale = min(20 / im.width, 9 / im.height)
    im = im.resize((max(1, round(im.width * scale)), max(1, round(im.height * scale))), Image.NEAREST)
    c = Canvas()
    c.im.alpha_composite(im, ((SIZE - im.width) // 2, 14 - im.height // 2))
    return [c]


def scrap(tones):
    c = Canvas()
    chunks = [(6, 18, [(2, 6), (0, 8), (0, 9), (1, 9), (2, 7)]), (16, 15, [(1, 5), (0, 8), (1, 9), (2, 9), (3, 8), (4, 6)]),
              (12, 21, [(3, 6), (1, 8), (0, 9), (1, 7)])]
    for ox, oy, spans in chunks:
        for i, (a, b) in enumerate(spans):
            for x in range(a, b + 1):
                tone = 0 if i == 0 else 1 if i < len(spans) - 2 else 2
                if x == b or grain(x + ox, i + oy) == 1:
                    tone = min(3, tone + 1)
                c.put(ox + x, oy + i, tones[tone])
        for i, (a, b) in enumerate(spans[1:], 1):
            c.put(ox + a - 1, oy + i, EDGE)
            c.put(ox + b + 1, oy + i, EDGE)
    c.outline()
    return [c]


STATES = [
    ('molding_box', box_empty, None),
    ('molding_box_sand', box_sand, None),
    ('molding_box_packed', box_packed, None),
    ('molding_box_pouring', box_pouring, None),
    ('molding_box_cooling', box_cooling, 5),
    ('molding_box_set', box_set, None),
    ('laid_bell', lambda: laid(pattern_bell), None),
    ('laid_cannon', lambda: laid(pattern_cannon), None),
    ('pattern_bell', pattern_bell, None),
    ('pattern_cannon', pattern_cannon, None),
    ('scrap_bronze', lambda: scrap(BRONZE), None),
    ('molding_box_set_iron', lambda: box_set((CAST[1], CAST[2], CAST[3])), None),
    ('laid_anvil', lambda: laid(pattern_anvil), None),
    ('laid_machine_frame', lambda: laid(pattern_frame), None),
    ('pattern_anvil', pattern_anvil, None),
    ('pattern_machine_frame', pattern_frame, None),
    ('scrap_iron', lambda: scrap(CAST), None),
    ('machine_frame', machine_frame, None),
]


def build():
    frames, text = [], '# BEGIN DMI\nversion = 4.0\n\twidth = 32\n\theight = 32\n'
    for name, make, delay in STATES:
        made = [c.im for c in make()]
        frames += made
        text += f'state = "{name}"\n\tdirs = 1\n\tframes = {len(made)}\n'
        if delay:
            text += '\tdelay = ' + ','.join([str(delay)] * len(made)) + '\n'
    text += '# END DMI\n'
    rows = (len(frames) + COLUMNS - 1) // COLUMNS
    sheet = Image.new('RGBA', (COLUMNS * SIZE, rows * SIZE))
    for i, frame in enumerate(frames):
        sheet.paste(frame, (i % COLUMNS * SIZE, i // COLUMNS * SIZE))
    return sheet, text, frames


def main():
    sheet, text, frames = build()
    if '--check' in sys.argv:
        old = Image.open(SHEET)
        same = old.info.get('Description') == text and old.convert('RGBA').tobytes() == sheet.tobytes()
        print('casting.dmi is current' if same else 'casting.dmi is STALE')
        return 0 if same else 1
    if '--preview' in sys.argv:
        out = Image.new('RGBA', sheet.size, (95, 120, 70, 255))
        out.alpha_composite(sheet)
        out.resize((sheet.width * 8, sheet.height * 8), Image.NEAREST).convert('RGB').save(sys.argv[sys.argv.index('--preview') + 1])
        return 0
    meta = PngImagePlugin.PngInfo()
    meta.add_text('Description', text, zip=True)
    sheet.save(SHEET, 'PNG', pnginfo=meta)
    return 0


if __name__ == '__main__':
    sys.exit(main())
