"""The slipway post in icons/obj/slipway.dmi.

The post used to borrow the notice board from icons/obj/structures.dmi, which
looked the same whichever way the berth ran. Every pixel here is placed by
this script from a fixed palette (Pillow only); no external or generated
artwork.

It is the head of the ways: a hauling winch between two stout timber cheeks,
the shipwright's drawing board standing behind it, and the first length of
the greased ways running off the tile towards the berth with the hauling line
laid down the middle. All four directions are drawn, so the ways always point
where the ship will lie.

- `slipway`: the board is bare but for a scrap of paper.
- `slipway_plan`: a ship's lines are pinned to the board while one is being
  built on the berth.

`--check` verifies the committed sheet, `--preview <png>` writes a before and
after review sheet. To change the look, edit this script and rerun it; do not
hand-edit the DMI. Released under Civ13 AGPL-3.0.
"""
import sys
from pathlib import Path
from PIL import Image, ImageDraw, PngImagePlugin

sys.path.insert(0, str(Path(__file__).resolve().parent))
from create_clay_lime_fire import OUT, TIMBER, grain  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
SHEET = ROOT / 'icons/obj/slipway.dmi'
OLD_SHEET = ROOT / 'icons/obj/structures.dmi'

# hemp line: light, shade
ROPE = [(204, 180, 122), (146, 122, 76)]
# wrought iron: light, mid, dark
IRON = [(132, 136, 144), (92, 96, 104), (56, 58, 66)]
# tallowed running face of the ways
GREASE = (214, 196, 150)
# paper, its shade, and the ink of a ship's lines
PAPER = [(236, 228, 204), (204, 194, 166)]
INK = (58, 80, 128)


class Tile:
    def __init__(self):
        self.px = {}

    def put(self, x, y, c):
        if 0 <= x <= 31 and 0 <= y <= 31:
            self.px[(x, y)] = tuple(c) + (255,)

    def box(self, x0, y0, x1, y1, c):
        for y in range(y0, y1 + 1):
            for x in range(x0, x1 + 1):
                self.put(x, y, c)

    def outline(self):
        """A dark line round everything, inside the tile."""
        solid = set(self.px)
        for (x, y) in solid:
            for at in ((x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)):
                if at not in solid and 0 <= at[0] <= 31 and 0 <= at[1] <= 31:
                    self.px[at] = OUT + (255,)

    def under(self, other):
        """Lay another tile beneath this one."""
        for at, c in other.px.items():
            self.px.setdefault(at, c)

    def image(self, flip=False):
        im = Image.new('RGBA', (32, 32))
        for (x, y), c in self.px.items():
            im.putpixel((31 - x if flip else x, y), c)
        return im


def upright(t, x0, y0, x1, y1, seed):
    """A squared timber standing up: lit on the left, shaded on the right."""
    for y in range(y0, y1 + 1):
        for x in range(x0, x1 + 1):
            c = TIMBER[2]
            if x == x0:
                c = TIMBER[1]
            elif x == x1:
                c = TIMBER[3]
            elif grain(x, y // 3, seed) == 0:
                c = TIMBER[3]
            t.put(x, y, c)
    for x in range(x0, x1 + 1):
        t.put(x, y0, TIMBER[0] if x < x1 else TIMBER[1])
    for x in range(x0, x1 + 1):
        t.put(x, y1, TIMBER[4])


def rail_down(t, x, y0, y1):
    """One of the ways running up and down the screen, three wide."""
    for y in range(y0, y1 + 1):
        t.put(x, y, TIMBER[1])
        t.put(x + 1, y, GREASE if grain(x, y, 2) > 1 else TIMBER[0])
        t.put(x + 2, y, TIMBER[3])


def rail_across(t, y, x0, x1):
    """One of the ways running across the screen, three deep."""
    for x in range(x0, x1 + 1):
        t.put(x, y, GREASE if grain(x, y, 2) > 1 else TIMBER[0])
        t.put(x, y + 1, TIMBER[2])
        t.put(x, y + 2, TIMBER[4])


def sheet_of_lines(t, x0, y0, x1, y1):
    """A ship's lines on paper: the hull seen from above, keel and frames."""
    t.box(x0, y0, x1, y1, PAPER[0])
    for x in range(x0, x1 + 1):
        t.put(x, y1, PAPER[1])
    mid = (y0 + y1) // 2
    for x in range(x0 + 1, x1):
        t.put(x, mid, INK)                                   # the keel
    span = x1 - x0 - 2
    for i in range(span + 1):
        x = x0 + 1 + i
        k = min(i, span - i + 1)                             # sharp bow, full stern
        up = min(2, (k + 1) // 2) if i < span - 1 else 1
        t.put(x, mid - up, INK)
        t.put(x, mid + up, INK)
    for x in (x0 + 4, x0 + 7):                               # two frames across her
        t.put(x, mid - 1, INK)
        t.put(x, mid + 1, INK)


def facing_south(plan):
    """The berth runs down the screen; the board faces us over the winch."""
    t, w = Tile(), Tile()
    # the ways and their sleepers, running off the tile to the berth
    for y in (25, 29):
        w.box(12, y, 19, y + 1, TIMBER[4])
    rail_down(w, 9, 21, 31)
    rail_down(w, 20, 21, 31)
    w.box(8, 21, 8, 31, OUT)
    w.box(23, 21, 23, 31, OUT)
    for y in range(21, 32):
        w.put(15, y, ROPE[0] if y % 2 else ROPE[1])
        w.put(16, y, ROPE[1])
    # the drawing board on its two legs
    upright(t, 9, 10, 10, 15, 3)
    upright(t, 21, 10, 22, 15, 4)
    t.box(7, 1, 24, 11, TIMBER[2])
    t.box(7, 1, 24, 1, TIMBER[0])
    t.box(7, 11, 24, 11, TIMBER[4])
    for y in range(2, 11):
        t.put(7, y, TIMBER[1])
        t.put(24, y, TIMBER[3])
    t.box(8, 2, 23, 10, TIMBER[3])
    for x in range(8, 24):
        for y in range(2, 11):
            if grain(x // 4, y, 5) == 0:
                t.put(x, y, TIMBER[4])
    if plan:
        sheet_of_lines(t, 9, 3, 22, 9)
        for x in (9, 22):
            t.put(x, 3, IRON[2])                             # the pins
    else:
        t.box(18, 4, 21, 7, PAPER[0])                        # a scrap left pinned
        t.box(18, 7, 21, 7, PAPER[1])
        t.put(19, 5, INK)
        t.put(20, 5, INK)
        t.put(19, 4, IRON[2])
    # the winch: a drum between two cheeks, the line wound on its middle
    for y, c in ((14, TIMBER[0]), (15, TIMBER[1]), (16, TIMBER[2]), (17, TIMBER[2]), (18, TIMBER[3]), (19, TIMBER[4])):
        t.box(8, y, 23, y, c)
    for x in range(11, 21):
        for y in range(13, 21):
            lit = y < 16
            t.put(x, y, ROPE[0] if (x % 2 == 1 and lit) else ROPE[1] if x % 2 == 1 else ROPE[1] if lit else TIMBER[4])
    upright(t, 4, 11, 7, 23, 1)
    upright(t, 24, 11, 27, 23, 2)
    # crank handles on the drum's ends
    for x0 in (1, 28):
        t.box(x0, 16, x0 + 2, 17, IRON[1])
    t.box(1, 13, 1, 17, IRON[0])
    t.box(30, 16, 30, 20, IRON[2])
    t.outline()
    t.under(w)
    return t


def facing_north(plan):
    """The berth runs up the screen; we stand behind the board."""
    t, w = Tile(), Tile()
    for y in (2, 6):
        w.box(12, y, 19, y + 1, TIMBER[4])
    rail_down(w, 9, 0, 12)
    rail_down(w, 20, 0, 12)
    w.box(8, 0, 8, 12, OUT)
    w.box(23, 0, 23, 12, OUT)
    for y in range(0, 13):
        w.put(15, y, ROPE[0] if y % 2 else ROPE[1])
        w.put(16, y, ROPE[1])
    for y, c in ((12, TIMBER[0]), (13, TIMBER[1]), (14, TIMBER[2]), (15, TIMBER[2]), (16, TIMBER[3]), (17, TIMBER[4])):
        t.box(8, y, 23, y, c)
    for x in range(11, 21):
        for y in range(11, 19):
            lit = y < 14
            t.put(x, y, ROPE[0] if (x % 2 == 1 and lit) else ROPE[1] if x % 2 == 1 else ROPE[1] if lit else TIMBER[4])
    upright(t, 4, 9, 7, 22, 1)
    upright(t, 24, 9, 27, 22, 2)
    for x0 in (1, 28):
        t.box(x0, 14, x0 + 2, 15, IRON[1])
    t.box(1, 11, 1, 15, IRON[0])
    t.box(30, 14, 30, 18, IRON[2])
    # the back of the board: bare planks and two battens, a corner of the
    # sheet showing over the top when one is pinned up
    upright(t, 9, 27, 10, 30, 3)
    upright(t, 21, 27, 22, 30, 4)
    t.box(7, 18, 24, 28, TIMBER[2])
    for x in range(7, 25):
        for y in range(18, 29):
            if x in (11, 12, 16, 20):
                t.put(x, y, TIMBER[3] if x != 12 else TIMBER[1])
            elif grain(x // 2, y // 2, 7) == 0:
                t.put(x, y, TIMBER[3])
    t.box(7, 18, 24, 18, TIMBER[0])
    t.box(7, 28, 24, 28, TIMBER[4])
    for y in (21, 25):
        t.box(7, y, 24, y, TIMBER[1])
        t.box(7, y + 1, 24, y + 1, TIMBER[4])
    if plan:
        t.box(17, 19, 21, 20, PAPER[0])                      # a corner folded over the top
        t.box(17, 20, 21, 20, PAPER[1])
    t.outline()
    t.under(w)
    return t


def facing_east(plan):
    """The berth runs to the right; the board is seen edge on at the left.
    Facing west is this mirrored."""
    t, w = Tile(), Tile()
    # ways and sleepers
    for x in (20, 26):
        w.box(x, 15, x + 1, 23, TIMBER[4])
    rail_across(w, 12, 14, 31)
    rail_across(w, 24, 14, 31)
    w.box(14, 11, 31, 11, OUT)
    w.box(14, 27, 31, 27, OUT)
    # the hauling line
    for x in range(14, 32):
        w.put(x, 18, ROPE[0] if x % 2 else ROPE[1])
        w.put(x, 19, ROPE[1])
    # the far cheek, then the drum lying towards us, then the near cheek
    upright(t, 9, 3, 13, 12, 1)
    for x, c in ((7, TIMBER[1]), (8, TIMBER[0]), (9, TIMBER[1]), (10, TIMBER[2]), (11, TIMBER[2]),
                 (12, TIMBER[3]), (13, TIMBER[3]), (14, TIMBER[4]), (15, TIMBER[4])):
        t.box(x, 11, x, 21, c)
    for y in range(14, 19):
        for x in range(6, 17):
            lit = x < 11
            t.put(x, y, ROPE[0] if (y % 2 == 1 and lit) else ROPE[1] if y % 2 == 1 else ROPE[1] if lit else TIMBER[4])
    upright(t, 9, 19, 13, 29, 2)
    # the crank on the near end
    t.box(11, 22, 12, 23, IRON[1])
    t.box(13, 22, 16, 22, IRON[0])
    t.box(16, 22, 16, 26, IRON[1])
    t.box(15, 26, 17, 27, IRON[2])
    # the board, edge on: its timber back, then the face turned to the berth
    upright(t, 2, 9, 3, 28, 3)
    t.box(1, 4, 3, 22, TIMBER[2])
    t.box(1, 4, 3, 4, TIMBER[0])
    t.box(1, 5, 1, 22, TIMBER[1])
    t.box(1, 22, 3, 22, TIMBER[4])
    face = PAPER if plan else [TIMBER[3], TIMBER[4]]
    t.box(4, 5, 4, 21, TIMBER[3])
    t.box(4, 6, 4, 20, face[0])
    t.box(5, 6, 5, 21, face[1])
    if plan:
        for y in (9, 12, 15, 18):
            t.put(4, y, INK)
    else:
        t.box(4, 8, 4, 11, PAPER[0])
        t.put(5, 9, PAPER[1])
        t.put(5, 10, PAPER[1])
    t.outline()
    t.under(w)
    return t


def frames(plan):
    """The four directions in DMI order: south, north, east, west."""
    east = facing_east(plan)
    return [facing_south(plan).image(), facing_north(plan).image(), east.image(), east.image(flip=True)]


def states():
    """[(state, frames)] in sheet order; each state has four directions."""
    return [('slipway', frames(False)), ('slipway_plan', frames(True))]


def build():
    tiles = [fr for _, frs in states() for fr in frs]
    cols = 4
    rows = (len(tiles) + cols - 1) // cols
    im = Image.new('RGBA', (cols * 32, rows * 32))
    for i, fr in enumerate(tiles):
        im.paste(fr, ((i % cols) * 32, (i // cols) * 32))
    text = '# BEGIN DMI\nversion = 4.0\n\twidth = 32\n\theight = 32\n'
    for name, _ in states():
        text += 'state = "%s"\n\tdirs = 4\n\tframes = 1\n' % name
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
    """The first frame of the state the post used to borrow."""
    sheet = Image.open(OLD_SHEET)
    rgba = sheet.convert('RGBA')
    cols = rgba.size[0] // 32
    at, name, dirs, count = 0, None, 1, 1
    for row in sheet.info['Description'].split('\n') + ['state = ""']:
        row = row.strip()
        if row.startswith('state = '):
            if name == state:
                return rgba.crop(((at % cols) * 32, (at // cols) * 32, (at % cols) * 32 + 32, (at // cols) * 32 + 32))
            if name is not None:
                at += dirs * count
            name, dirs, count = row[9:-1], 1, 1
        elif row.startswith('dirs = '):
            dirs = int(row[7:])
        elif row.startswith('frames = '):
            count = int(row[9:])
    raise KeyError(state)


def preview(path, scale=6):
    """Before and after on sand, each direction of both states."""
    sand, ink, pad, label = (196, 178, 128, 255), (236, 236, 228), 6, 14
    cell = 32 * scale + pad
    new = dict(states())
    rows = [
        ('before: the notice board, the same in every direction', [old_frame('nboard00')]),
        ('after, slipway: facing south, north, east, west', new['slipway']),
        ('after, slipway_plan (a ship on the berth): south, north, east, west', new['slipway_plan']),
    ]
    out = Image.new('RGBA', (pad + 4 * cell + 4 * 70, label + len(rows) * (cell + label) + pad), (24, 24, 24, 255))
    dr = ImageDraw.Draw(out)
    y = 2
    for title, tiles in rows:
        dr.text((pad, y), title, fill=ink)
        for i, im in enumerate(tiles):
            tile = Image.new('RGBA', (32, 32), sand)
            tile.alpha_composite(im)
            out.paste(tile.resize((32 * scale, 32 * scale), Image.NEAREST), (pad + i * cell, y + label))
            out.paste(tile.resize((64, 64), Image.NEAREST), (pad + 4 * cell + i * 70, y + label))   # actual size, doubled
        y += cell + label
    out.save(path)


if __name__ == '__main__':
    if '--check' in sys.argv:
        if not check():
            sys.exit('stale sheet: ' + str(SHEET))
        print('slipway sheet matches')
    else:
        write_dmi()
    if '--preview' in sys.argv:
        preview(sys.argv[sys.argv.index('--preview') + 1])
