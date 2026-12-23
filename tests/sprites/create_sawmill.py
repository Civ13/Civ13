"""Hand-placed saw mill sprites: the primitive spring-pole mill (32x32) in
icons/obj/plankage.dmi and the hand-cranked large mill and the electric
powered mill (64x32) in icons/obj/plankage_64.dmi, each with its idle frame
and its looping cutting animation. A mill on a ship turns with her deck, so
each is drawn from behind (`_n`) and from both ends (`_e`, `_w`, named for the
way its front faces) too; the two-tile mills' end views (32x64) are in
icons/obj/plankage_tall.dmi. Every pixel is placed by this script from
a fixed palette (Pillow only); no external or generated artwork.

Run with Pillow to reproduce both sheets. `--check` verifies the committed
sheets match, `--preview <png>` writes an enlarged review sheet,
`--turned <png>` one of every view and `--gif <gif>` a looping review animation. Released under Civ13 AGPL-3.0.
"""
import math
import sys
from pathlib import Path
from PIL import Image, PngImagePlugin

ROOT = Path(__file__).resolve().parents[2]
SMALL = ROOT / 'icons/obj/plankage.dmi'
WIDE = ROOT / 'icons/obj/plankage_64.dmi'
TALL = ROOT / 'icons/obj/plankage_tall.dmi'

OUT = (30, 22, 16)
UNDER = (44, 30, 22)
# seasoned bench timber: highlight, light, mid, dark, deep
TIMBER = [(186, 140, 90), (156, 110, 66), (124, 84, 48), (92, 60, 34), (62, 40, 24)]
# peeled pole: light, mid, dark
POLE = [(204, 170, 116), (166, 130, 82), (114, 84, 50)]
# log bark: highlight, light, mid, dark
BARK = [(142, 104, 68), (114, 80, 50), (88, 60, 38), (62, 42, 28)]
# fresh sawn wood: highlight, light, mid, shade
SAWN = [(244, 216, 160), (224, 190, 130), (196, 158, 100), (158, 120, 72)]
# knapped flint: highlight, light, mid, dark
FLINT = [(196, 200, 204), (128, 132, 142), (82, 84, 96), (46, 46, 58)]
# saw steel: glint, light, mid, dark, outline
STEEL = [(240, 244, 248), (194, 202, 212), (144, 154, 168), (96, 104, 120), (42, 46, 58)]
# wrought iron: highlight, mid, dark
IRON = [(128, 132, 144), (84, 88, 100), (50, 52, 64)]
# leather drive belt: light, dark
BELT = [(170, 120, 72), (108, 72, 42)]
# rawhide cord: light, dark
CORD = [(228, 212, 168), (156, 138, 98)]
# sawdust: light, dark
DUST = [(240, 218, 164), (206, 178, 122)]
# painted motor housing: highlight, light, mid, dark
PAINT = [(110, 150, 132), (74, 116, 102), (50, 86, 78), (32, 58, 56)]
COPPER = [(232, 150, 84), (176, 100, 52)]
LAMP_ON = [(255, 240, 150), (240, 180, 50)]
LAMP_OFF = [(96, 70, 40), (62, 44, 28)]


class Frame:
    def __init__(self, w=32, h=32):
        self.w, self.h, self.px = w, h, {}

    def put(self, x, y, c):
        if 0 <= x < self.w and 0 <= y < self.h:
            self.px[(x, y)] = c

    def pts(self, c, *points):
        for x, y in points:
            self.put(x, y, c)

    def hline(self, x0, x1, y, c):
        for x in range(x0, x1 + 1):
            self.put(x, y, c)

    def vline(self, x, y0, y1, c):
        for y in range(y0, y1 + 1):
            self.put(x, y, c)

    def rect(self, x0, y0, x1, y1, c):
        for y in range(y0, y1 + 1):
            self.hline(x0, x1, y, c)

    def rows(self, top, left, art, key):
        """Stamp ASCII art: each character is looked up in key, '.' is clear."""
        for dy, row in enumerate(art):
            for dx, ch in enumerate(row):
                if ch != '.':
                    self.put(left + dx, top + dy, key[ch])

    def outline(self, c=OUT):
        """Trace every still-clear pixel that touches a drawn one."""
        edge = set()
        for (x, y) in self.px:
            for nx, ny in ((x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)):
                if (nx, ny) not in self.px:
                    edge.add((nx, ny))
        for x, y in edge:
            self.put(x, y, c)

    def mirror(self):
        """The same picture the other way round."""
        f = Frame(self.w, self.h)
        f.px = {(self.w - 1 - x, y): c for (x, y), c in self.px.items()}
        return f

    def image(self):
        im = Image.new('RGBA', (self.w, self.h))
        for (x, y), c in self.px.items():
            im.putpixel((x, y), c + (255,))
        return im


def streak(x, y, seed=0):
    """Grain that runs along the board in short streaks rather than specks."""
    return grain((x + y * 5) // 3, y, seed)


def grain(x, y, seed=0):
    """A fixed pseudo-random speckle, so wood grain is the same every run."""
    v = (x * 73856093) ^ (y * 19349663) ^ (seed * 83492791)
    return (v >> 3) % 11


# ---------------------------------------------------------------- logs --

def log_piece(f, left, right, top, rows, clip_lo, clip_hi, seed=1):
    """An uncut log lying on the bench between x=left..right, drawn only
    where clip_lo <= x <= clip_hi. Bark on the side, pale end grain caps."""
    for x in range(max(left, clip_lo), min(right, clip_hi) + 1):
        cap = x in (left, right)
        for i in range(rows):
            y = top + i
            if cap:
                if i in (0, rows - 1):
                    continue
                c = SAWN[2] if i in (1, rows - 2) else SAWN[1]
                if i == rows // 2 and rows > 4:
                    c = SAWN[3]
            else:
                # round shading: lit shoulder near the top, dark belly
                t = i / (rows - 1)
                c = BARK[1] if t < 0.2 else BARK[0] if t < 0.4 else BARK[1] if t < 0.65 else BARK[2] if t < 0.9 else BARK[3]
                g = grain(x - left, i, seed)
                if g == 0 and 0 < i < rows - 1:
                    c = BARK[3]
                elif g == 1 and i < rows - 2:
                    c = BARK[0]
            f.put(x, y, c)


def plank_piece(f, left, right, top, rows, clip_lo, clip_hi, bark_top=False, lift=0, origin=0):
    """A sawn board: pale face with a lit top edge and a shaded underside.
    bark_top keeps the bark on its upper edge (the outer slab of the log).
    lift raises the board a pixel once it is clear of the blade."""
    for x in range(max(left, clip_lo), min(right, clip_hi) + 1):
        up = lift if x - origin > 3 else 0
        for i in range(rows):
            y = top + i - up
            if i == 0:
                c = BARK[1] if bark_top else SAWN[0]
            elif i == rows - 1:
                c = SAWN[3]
            else:
                c = SAWN[1] if grain(x - left, i, 5) else SAWN[2]
            if x == right and 0 < i < rows - 1:
                c = SAWN[0]
            f.put(x, y, c)


def dust_spray(f, x, y, step, reach=4):
    """A few chips thrown back from the cut; the pattern cycles every 4 frames."""
    spots = (((-1, -1), (-3, 0), (-2, 2)), ((-2, -2), (-4, 1), (-1, 1)),
             ((-1, 0), (-3, -1), (-4, 2)), ((-2, 0), (-1, 2), (-3, 3)))[step % 4]
    for i, (dx, dy) in enumerate(spots):
        if -dx <= reach:
            f.put(x + dx, y + dy, DUST[i % 2])


# ------------------------------------------------------ primitive mill --

def primitive(step=None, back=False):
    """The primitive mill: a split-log bench on peg legs and a flint-toothed
    blade in a slot, held by a guide post. A foot treadle pulls the blade
    down and a springy sapling lifts it again after each stroke. step is the animation frame, or None when idle.
    back leaves out what is only on its front: from behind, the bench hides the cord and the spring pole stands before it."""
    f = Frame(32, 32)
    stroke = 0 if step is None else (0, 1, 2, 1)[step % 4]
    bend = 1 if stroke == 2 else 0

    # spring pole: an upright stake behind the bench and a bent sapling
    f.vline(5, 7, 18, POLE[1])
    f.vline(6, 7, 18, POLE[2])
    f.pts(POLE[0], (5, 8), (5, 11), (5, 14))
    arc = ((6, 6), (7, 5), (8, 4), (9, 4), (10, 3), (11, 3), (12, 3), (13, 3), (14, 4), (15, 4), (16, 5))
    for i, (x, y) in enumerate(arc):
        y += bend if i >= 6 else 0
        f.put(x, y, POLE[0] if i % 3 else POLE[1])
        f.put(x, y + 1, POLE[2])
    # lashing that ties sapling to stake
    f.pts(CORD[0], (5, 7), (6, 6), (5, 9))
    f.pts(CORD[1], (6, 7), (6, 9))

    # peg legs, splayed, and the stretcher between them
    for i, y in enumerate(range(25, 31)):
        lx = 6 - (i + 1) // 3
        rx = 24 + (i + 1) // 3
        f.pts(TIMBER[2], (lx, y), (rx, y))
        f.pts(TIMBER[3], (lx + 1, y), (rx + 1, y))
        f.pts(TIMBER[4], (lx + 2, y), (rx + 2, y))

    # foot treadle: a board hinged by a lashing at the right leg; treading
    # its free end pulls the blade down against the sapling
    rise = 2 - stroke
    for x in range(8, 23):
        y = 30 - ((22 - x) * rise + 7) // 14
        f.put(x, y - 1, SAWN[1] if x > 10 else SAWN[0])
        f.put(x, y, SAWN[3])
        if x == 16:
            pull = y - 1
    f.pts(CORD[0], (22, 28), (23, 29))
    f.pts(CORD[1], (22, 29), (23, 30))
    # cord from the foot of the blade down to the treadle
    for y in range(25, pull if not back else 25):
        f.put(16, y, CORD[0] if y % 2 else CORD[1])

    # guide post behind the blade, with two pegs the slat slides between
    f.vline(20, 8, 18, POLE[1])
    f.vline(21, 8, 18, POLE[2])
    f.pts(POLE[0], (20, 8), (21, 8), (20, 12))
    f.pts(TIMBER[3], (19, 11), (19, 17))
    f.pts(CORD[0], (20, 10), (20, 16))
    f.pts(CORD[1], (21, 10), (21, 16))

    # bench: a log split in half, flat face up
    f.hline(4, 27, 18, TIMBER[0])
    for y in (19, 20):
        for x in range(3, 29):
            f.put(x, y, TIMBER[2] if streak(x, y, 2) < 2 else TIMBER[1])
    f.hline(3, 28, 21, TIMBER[2])
    for y, ramp in ((22, 2), (23, 3), (24, 3)):
        for x in range(3 + (y == 24), 29 - (y == 24)):
            c = TIMBER[ramp]
            if streak(x, y, 4) == 0:
                c = TIMBER[4]
            f.put(x, y, c)
    # growth rings on the split ends
    f.pts(SAWN[2], (3, 22), (28, 22))
    f.pts(SAWN[3], (3, 23), (28, 23))
    # blade slot
    f.hline(14, 18, 20, TIMBER[4])
    f.hline(15, 17, 19, TIMBER[3])

    if back:
        # the stake of the spring pole and the guide post stand on this side of the bench
        f.vline(5, 7, 27, POLE[1])
        f.vline(6, 7, 27, POLE[2])
        f.pts(POLE[0], (5, 8), (5, 11), (5, 14), (5, 20))
        f.pts(CORD[0], (5, 7), (5, 9), (5, 22))
        f.pts(CORD[1], (6, 7), (6, 9), (6, 22))

    # the log, the board and the bark slab
    if step is not None:
        left = -16 + (step * 47) // 32
        right = left + 15
        log_piece(f, left, right, 13, 5, 0, 15, seed=3)
        plank_piece(f, left, right, 15, 3, 18, 31, origin=18)
        plank_piece(f, left, right, 12, 2, 18, 31, bark_top=True, lift=1, origin=18)
        cutting = left <= 16 <= right
    else:
        cutting = False

    # sawdust under the bench, a little more while cutting
    f.rows(29, 1, ['.ab.', 'abab'], {'a': DUST[0], 'b': DUST[1]})
    if cutting:
        f.pts(DUST[0], (2, 28))
        dust_spray(f, 15, 14, step)

    # blade: flint flakes set in a wooden slat, teeth toward the log
    top = 8 + stroke
    f.rect(15, top, 18, top + 1, POLE[1])
    f.hline(15, 18, top, POLE[0])
    f.put(18, top + 1, POLE[2])
    for y in range(top + 2, 20):
        f.put(17, y, FLINT[2])
        f.put(18, y, FLINT[3])
        tooth = (y - top) % 2 == 0
        f.put(16, y, FLINT[0] if tooth else FLINT[1])
        if tooth:
            f.put(15, y, FLINT[1])
    # cord from the sapling tip to the blade
    for y in range(6 + bend, top):
        f.put(16, y, CORD[0] if y % 2 else CORD[1])
    if back:
        # the guide post, before the blade from here
        f.vline(20, 8, 20, POLE[1])
        f.vline(21, 8, 20, POLE[2])
        f.pts(POLE[0], (20, 8), (21, 8), (20, 12))
        f.pts(CORD[0], (20, 10), (20, 16))
        f.pts(CORD[1], (21, 10), (21, 16))

    f.outline()
    return f.mirror() if back else f


def primitive_end(step=None, west=False):
    """The primitive mill from one end: the split log runs away from the
    viewer and the blade stands edge on. Its front is to the east and its
    infeed end near, or the other way round for west."""
    f = Frame(32, 32)
    stroke = 0 if step is None else (0, 1, 2, 1)[step % 4]
    # a place along the bench, as a row
    along = (lambda x: 4 + (x * 7) // 10) if west else (lambda x: 25 - (x * 7) // 10)

    # far legs, then the near pair, splayed out from under the log
    for i, y in enumerate(range(26, 31)):
        lx, rx = 11 - (i + 1) // 2, 20 + (i + 1) // 2
        f.pts(TIMBER[2], (lx, y), (rx, y))
        f.pts(TIMBER[4], (lx + 1, y), (rx - 1, y))
    # the free end of the treadle under the bench
    f.hline(14, 17, 29, SAWN[1])
    f.hline(14, 17, 30, SAWN[3])
    # bench: the flat face going away, bark over both edges, rings on the near end
    top, foot = sorted((along(3), along(28)))
    for y in range(top, foot + 1):
        for x in range(11, 21):
            f.put(x, y, TIMBER[2] if streak(y, x, 2) < 2 else TIMBER[1])
        f.put(11, y, TIMBER[0])
        f.put(20, y, TIMBER[3])
    for i, y in enumerate(range(foot + 1, foot + 5)):
        f.hline(11 + (i + 1) // 2, 20 - (i + 1) // 2, y, SAWN[2] if i < 2 else SAWN[3])
    f.pts(TIMBER[2], (14, foot + 2), (17, foot + 2), (15, foot + 3), (16, foot + 3))
    slot = sorted((along(11), along(20)))
    f.vline(15, slot[0], slot[1], TIMBER[4])

    if step is not None:
        left = -16 + (step * 47) // 32
        end_log(f, along, left, left + 15, 12, 5, 15, 18, seed=3)

    # the stake and the sapling bent over to the blade
    base = along(5)
    head = max(1, base - 13)
    f.vline(7, head, base, POLE[1])
    f.vline(8, head, base, POLE[2])
    f.pts(POLE[0], *((7, y) for y in range(head + 1, base, 4)))
    tip = along(16) - 12 + stroke
    for x in range(8, 16):
        y = head + ((tip - 1 - head) * (x - 7)) // 8
        f.put(x, y, POLE[0] if x % 3 else POLE[1])
        f.put(x, y + 1, POLE[2])
    f.pts(CORD[0], (7, head), (8, head + 1))
    f.pts(CORD[1], (8, head), (8, head + 2))
    # the guide post beyond the blade, then the blade edge on
    post = along(20)
    f.vline(17, post - 11, post, POLE[1])
    f.pts(CORD[0], (17, post - 8), (17, post - 4))
    f.vline(15, tip, tip + 1, POLE[0])
    f.vline(16, tip, tip + 1, POLE[2])
    for y in range(tip + 2, along(15) + 1):
        f.put(15, y, FLINT[0] if (y - tip) % 2 == 0 else FLINT[1])
        f.put(16, y, FLINT[3])
    f.rows(29, 3, ['.ab.', 'abab'], {'a': DUST[0], 'b': DUST[1]})
    f.outline()
    return f.mirror() if west else f


def end_log(f, along, left, right, x0, wide, cut_from, cut_to, seed=1, boards=2):
    """A log seen from the end of the bench, lying from left to right along the
    bench: bark round its top, its pale end toward the viewer. Past cut_to it
    is sawn into boards with a kerf between them."""
    height = wide // 2
    x1 = x0 + wide - 1
    kerf = lambda x: (x - x0) % (wide // boards + 1) == wide // boards
    # from the far end to the near one
    order = sorted(range(left, right + 1), key=along)
    for along_x in order:
        y = along(along_x)
        if cut_from < along_x < cut_to:
            continue
        sawn = along_x >= cut_to
        for x in range(x0, x1 + 1):
            t = (x - x0) / (wide - 1)
            if sawn:
                edge = x in (x0, x1)
                c = BARK[1] if edge else TIMBER[4] if kerf(x) else SAWN[1] if grain(along_x - left, x, 5) else SAWN[2]
            else:
                c = BARK[2] if t < 0.15 else BARK[1] if t < 0.3 else BARK[0] if t < 0.6 else BARK[1] if t < 0.8 else BARK[3]
                g = grain(along_x - left, x, seed)
                c = BARK[3] if g == 0 else c
            f.put(x, y - height, c)
    near = order[-1]
    if cut_from < near < cut_to:
        return
    y = along(near) - height
    for i in range(1, height + 1):
        inset = 1 if i == height else 0
        for x in range(x0 + inset, x1 + 1 - inset):
            f.put(x, y + i, TIMBER[4] if near >= cut_to and kerf(x) else SAWN[3] if i == height else SAWN[2] if x in (x0, x1) else SAWN[1])


# ---------------------------------------------------------- wide mills --

def table(f, iron_frame=False, back=False):
    """The shared 64x32 saw bench: plank top, back fence, apron and legs."""
    # rip fence along the back edge
    if not back:
        f.hline(12, 51, 12, TIMBER[0])
        f.hline(12, 51, 13, TIMBER[2])
        f.pts(IRON[1], (12, 12), (12, 13), (51, 12), (51, 13))
    # top: three boards laid lengthwise, lit along the front lip
    f.hline(10, 53, 14, TIMBER[1])
    for y in range(15, 19):
        for x in range(10, 54):
            f.put(x, y, TIMBER[2] if streak(x, y, 7) < 2 else TIMBER[1])
    for x in range(10, 54):
        if grain(x // 5, 16, 9) > 1:
            f.put(x, 16, TIMBER[2])
    f.hline(10, 53, 19, TIMBER[0])
    # apron, a shade darker than the top, with butt joints near the ends
    for y in range(20, 24):
        for x in range(10, 54):
            f.put(x, y, TIMBER[4] if streak(x, y, 11) == 0 else TIMBER[3])
    f.hline(10, 53, 23, TIMBER[4])
    f.vline(16, 20, 23, TIMBER[4])
    f.vline(47, 20, 23, TIMBER[4])
    # shadow under the bench
    f.rect(15, 24, 48, 26, UNDER)
    # legs and stretcher
    leg = IRON if iron_frame else None
    for x0 in (11, 49):
        for y in range(24, 31):
            if leg:
                f.pts(leg[0], (x0, y))
                f.pts(leg[1], (x0 + 1, y), (x0 + 2, y))
                f.pts(leg[2], (x0 + 3, y))
            else:
                f.pts(TIMBER[1], (x0, y))
                f.pts(TIMBER[2], (x0 + 1, y), (x0 + 2, y))
                f.pts(TIMBER[4], (x0 + 3, y))
    f.hline(15, 48, 27, IRON[1] if iron_frame else TIMBER[3])
    f.hline(15, 48, 28, IRON[2] if iron_frame else TIMBER[4])
    # iron corner straps with a rivet each
    for x0 in (10, 52):
        f.rect(x0, 20, x0 + 1, 23, IRON[1])
        f.vline(x0 + (0 if x0 == 10 else 1), 20, 23, IRON[2])
    f.pts(IRON[0], (11, 21), (52, 21))


def near_fence(f):
    """The rip fence from behind the bench: it stands before the top."""
    f.hline(12, 51, 17, TIMBER[0])
    f.hline(12, 51, 18, TIMBER[1])
    f.hline(12, 51, 19, TIMBER[3])
    for x in (12, 51):
        f.vline(x, 17, 19, IRON[1])


def end_table(f, iron_frame=False):
    """The same bench from one end, its front to the right."""
    # the top, its boards going away from the viewer
    for y in range(5, 49):
        for x in range(8, 24):
            f.put(x, y, TIMBER[2] if streak(y, x, 7) < 2 else TIMBER[1])
        f.pts(TIMBER[2], (13, y), (18, y))
        f.put(23, y, TIMBER[0])
        # rip fence along the back edge
        f.pts(TIMBER[0], (8, y))
        f.pts(TIMBER[2], (9, y))
    f.pts(IRON[1], (8, 6), (9, 6), (8, 47), (9, 47))
    f.hline(8, 23, 48, TIMBER[0])
    # the near end: apron, shadow, legs and the stretcher
    for y in range(49, 53):
        for x in range(8, 24):
            f.put(x, y, TIMBER[4] if streak(x, y, 11) == 0 or y == 52 else TIMBER[3])
    for x0 in (8, 22):
        f.rect(x0, 49, x0 + 1, 52, IRON[1])
    f.pts(IRON[0], (9, 50), (22, 50))
    f.rect(12, 53, 19, 56, UNDER)
    leg = [IRON[0], IRON[1], IRON[1], IRON[2]] if iron_frame else [TIMBER[1], TIMBER[2], TIMBER[2], TIMBER[4]]
    for x0 in (8, 20):
        for i in range(4):
            f.vline(x0 + i, 53, 59, leg[i])
    f.hline(12, 19, 56, IRON[1] if iron_frame else TIMBER[3])
    f.hline(12, 19, 57, IRON[2] if iron_frame else TIMBER[4])


def bench_row(west):
    """Where a place along the two-tile bench is seen from its end, as a row."""
    return (lambda x: x - 5) if west else (lambda x: 58 - x)


def end_blade(f, mid, r, spin=None):
    """A circular blade edge on, standing out of the bench at row mid."""
    f.vline(16, mid - r - 1, mid + r + 1, TIMBER[4])
    for y in range(mid - round(r * 1.4), mid + r + 1):
        f.put(15, y, STEEL[1])
        f.put(16, y, STEEL[3])
        if (y + (spin or 0)) % 3 == 0:
            f.put(15, y, STEEL[0] if spin is not None else STEEL[2])
            f.put(16, y, STEEL[2])


def blade(f, cx, cy, r, spin=None):
    """The upper half of a circular saw blade standing out of the table.
    spin steps the teeth and the glints round; None is a blade at rest."""
    phase = 0 if spin is None else spin
    teeth = r * 3 // 2
    for dy in range(-r, 1):
        for dx in range(-r, r + 1):
            d = (dx * dx + dy * dy) ** 0.5
            if d > r + 0.4:
                continue
            x, y = cx + dx, cy + dy
            turn = math.atan2(-dy, dx) / math.pi          # 0 at the right, 1 at the left
            if d > r - 1.2:
                # saw teeth: every other notch of the rim is cut away
                notch = int(turn * teeth * 2 + phase) % 2
                if notch and d > r - 0.6:
                    continue
                c = STEEL[1] if not notch else STEEL[3]
            elif d <= 2.3:
                c = IRON[2] if d > 1.2 else IRON[0]       # arbor washer
            elif spin is None:
                # at rest: plain plate with one soft highlight toward the light
                c = STEEL[1] if 0.55 < turn < 0.8 and d < r - 2 else STEEL[2]
                if abs(d - (r - 2.2)) < 0.5 and turn < 0.35:
                    c = STEEL[3]
            else:
                # running: the plate blurs into rings with glints going round
                ring = int(d + 0.5)
                c = STEEL[2] if ring % 3 == 0 else STEEL[1]
                if ring % 3 == 1 and int(turn * 8 + phase * 0.5) % 4 == 0:
                    c = STEEL[0]
            f.put(x, y, c)
    # the slot the blade runs in
    f.hline(cx - r - 1, cx + r + 1, cy + 1, TIMBER[4])


WHEEL = ['...ooooo...',
         '..o.....o..',
         '.o.......o.',
         'o.........o',
         'o.........o',
         'o.........o',
         'o.........o',
         'o.........o',
         '.o.......o.',
         '..o.....o..',
         '...ooooo...']
RIM = [(1, 0), (4, -3), (5, 0), (4, 3), (1, 4), (-3, 4), (-5, 0), (-3, -3)]


def crank_wheel(f, cx, cy, turn):
    """The hand-cranked flywheel on the large mill, in 8 handle positions."""
    f.rows(cy - 5, cx - 5, WHEEL, {'o': IRON[0]})
    # lit upper left of the rim, shaded lower right
    f.pts(STEEL[1], (cx - 2, cy - 5), (cx - 1, cy - 5), (cx - 3, cy - 4), (cx - 4, cy - 3), (cx - 5, cy - 2), (cx - 5, cy - 1))
    f.pts(IRON[1], (cx + 2, cy + 5), (cx + 1, cy + 5), (cx + 3, cy + 4), (cx + 4, cy + 3), (cx + 5, cy + 2), (cx + 5, cy + 1))
    if turn % 2 == 0:
        spokes = [(0, d) for d in range(-4, 5)] + [(d, 0) for d in range(-4, 5)]
    else:
        spokes = [(d, d) for d in range(-3, 4)] + [(d, -d) for d in range(-3, 4)]
    for dx, dy in spokes:
        f.put(cx + dx, cy + dy, TIMBER[0] if dx <= 0 and dy <= 0 else TIMBER[2])
    f.pts(IRON[0], (cx, cy))
    f.pts(IRON[2], (cx + 1, cy), (cx, cy + 1))
    # turned wooden handle standing off the rim
    hx, hy = RIM[turn % 8]
    f.pts(POLE[0], (cx + hx, cy + hy - 1), (cx + hx - 1, cy + hy - 1))
    f.pts(POLE[2], (cx + hx, cy + hy), (cx + hx - 1, cy + hy))


def drive_belt(f, x0, x1, y_top, y_bot, shift):
    """A leather belt run; the stitch marks travel when shift changes."""
    for x in range(x0, x1 + 1):
        f.put(x, y_top, BELT[1] if (x + shift) % 4 == 0 else BELT[0])
        f.put(x, y_bot, BELT[0] if (x - shift) % 4 == 0 else BELT[1])


def large(step=None, back=False):
    """The large mill: a heavy bench with one circular blade turned by a
    hand-cranked flywheel and belt."""
    f = Frame(64, 32)
    table(f, back=back)
    turn = 0 if step is None else step // 2
    # belt to the arbor pulley under the top, then the flywheel over it
    drive_belt(f, 20, 32, 24, 26, 0 if step is None else step)
    f.rect(32, 24, 34, 26, IRON[1])
    f.pts(IRON[0], (32, 24), (33, 25))
    f.pts(IRON[2], (34, 26), (34, 25))
    if back:
        # only the foot of the flywheel shows, under the bench on its far side
        for x, y in ((15, 27), (16, 28), (17, 29), (18, 29), (19, 29), (20, 29), (21, 28), (22, 27)):
            f.put(x, y, IRON[2])
    else:
        crank_wheel(f, 19, 25, turn)

    if step is not None:
        left = -28 + (step * 92) // 64
        right = left + 27
        log_piece(f, left, right, 9, 8, 0, 31, seed=6)
        plank_piece(f, left, right, 9, 4, 33, 63, bark_top=True, lift=1, origin=33)
        plank_piece(f, left, right, 13, 4, 33, 63, origin=33)
        if left <= 24 <= right:
            dust_spray(f, 24, 11, step)
    blade(f, 32, 16, 8, step)
    if back:
        near_fence(f)
    f.rows(29, 30, ['.ab.a.', 'abab..'] if step is None else ['.abab.', 'ababab'], {'a': DUST[0], 'b': DUST[1]})
    f.outline()
    return f.mirror() if back else f


def large_end(step=None, west=False):
    """The large mill from one end: its front and flywheel to the east and its
    infeed end near, or the other way round for west."""
    f = Frame(32, 64)
    along = bench_row(west)
    wheel = along(19) + 6
    end_table(f)
    if step is not None:
        left = -28 + (step * 92) // 64
        end_log(f, along, left, left + 27, 12, 8, 24, 41, seed=6)
    end_blade(f, along(32), 8, step)
    # the flywheel edge on, its handle going round on the outside
    f.pts(IRON[2], (24, wheel), (24, wheel + 1))
    f.vline(25, wheel - 7, wheel + 7, IRON[0])
    f.vline(26, wheel - 6, wheel + 6, IRON[2])
    hx, hy = RIM[(0 if step is None else step // 2) % 8]
    grip = wheel + hy + (hx if west else -hx)
    f.pts(POLE[0], (27, grip), (28, grip))
    f.pts(POLE[2], (27, grip + 1), (28, grip + 1))
    f.rows(58, 12, ['.ab.a.', 'abab..'] if step is None else ['.abab.', 'ababab'], {'a': DUST[0], 'b': DUST[1]})
    f.outline()
    return f.mirror() if west else f


def powered(step=None, back=False):
    """The powered mill: an iron-framed bench with two blades in line and
    an electric motor in a painted housing, wired at the foot."""
    f = Frame(64, 32)
    table(f, iron_frame=True, back=back)
    run = step is not None
    if not back:
        motor(f, step)
    # belt from the motor shaft to both arbor pulleys
    drive_belt(f, 22, 44, 24, 26, 0 if not run else step * 2)
    for px in (27, 43):
        f.rect(px - 1, 24, px + 1, 26, IRON[1])
        f.pts(IRON[0], (px - 1, 24), (px, 25))
        f.pts(IRON[2], (px + 1, 26), (px + 1, 25))
    if back:
        # the motor hangs on the far side: its foot shows under the bench
        f.rect(15, 24, 21, 28, PAINT[3])

    if run:
        left = -28 + (step * 92) // 64
        right = left + 27
        log_piece(f, left, right, 9, 8, 0, 26, seed=6)
        # first blade halves the log, the second halves each half again
        plank_piece(f, left, right, 9, 4, 28, 42, bark_top=True, origin=28)
        plank_piece(f, left, right, 13, 4, 28, 42, origin=28)
        plank_piece(f, left, right, 8, 2, 44, 63, bark_top=True, lift=1, origin=44)
        plank_piece(f, left, right, 11, 2, 44, 63, origin=44)
        plank_piece(f, left, right, 13, 2, 44, 63, origin=60)
        plank_piece(f, left, right, 15, 2, 44, 63, origin=60)
        if left <= 20 <= right:
            dust_spray(f, 20, 11, step)
        if left <= 36 <= right:
            dust_spray(f, 36, 10, step + 2, reach=2)
    blade(f, 27, 16, 7, None if not run else step)
    blade(f, 43, 16, 7, None if not run else step + 1)
    if back:
        near_fence(f)
    f.rows(29, 30, ['.ab.a...', 'abab.ab.'] if not run else ['.ababa..', 'abababab'], {'a': DUST[0], 'b': DUST[1]})
    f.outline()
    return f.mirror() if back else f


def powered_end(step=None, west=False):
    """The powered mill from one end: its front and motor to the east and its
    infeed end near, or the other way round for west."""
    f = Frame(32, 64)
    along = bench_row(west)
    end_table(f, iron_frame=True)
    run = step is not None
    if run:
        left = -28 + (step * 92) // 64
        end_log(f, along, left, left + 27, 12, 8, 20, 35, seed=6)
    for mid, spin in sorted(((along(27), step), (along(43), None if not run else step + 1)), key=lambda b: b[0]):
        end_blade(f, mid, 7, spin)
    # the motor housing on the front of the apron, its near end and lamp
    top = min(along(12), along(21)) + 1
    f.rect(24, top, 28, top + 8, PAINT[1])
    f.hline(24, 28, top, PAINT[0])
    f.rect(24, top + 9, 28, top + 17, PAINT[2])
    f.hline(24, 28, top + 9, PAINT[0])
    f.vline(28, top + 1, top + 17, PAINT[3])
    f.hline(24, 28, top + 17, PAINT[3])
    for y in (top + 12, top + 14):
        f.hline(25, 27, y, PAINT[3])
    lamp = LAMP_ON if run and step % 8 < 6 else LAMP_ON[::-1] if run else LAMP_OFF
    f.put(29, top + 6, lamp[0])
    f.put(29, top + 7, lamp[1])
    f.pts(COPPER[0], (26, top + 16))
    f.pts(COPPER[1], (27, top + 16))
    f.pts(OUT, (26, top + 18), (26, top + 19), (27, top + 20), (28, top + 21), (29, top + 21), (30, top + 21))
    f.rows(58, 12, ['.ab.a.', 'abab.b'] if not run else ['.ababa', 'ababab'], {'a': DUST[0], 'b': DUST[1]})
    f.outline()
    return f.mirror() if west else f


def motor(f, step):
    """The powered mill's motor on the front of the apron, and its cable."""
    run = step is not None
    # motor housing hung on the left of the apron
    f.rect(12, 20, 21, 29, PAINT[2])
    f.hline(12, 21, 20, PAINT[0])
    f.vline(12, 21, 29, PAINT[1])
    f.vline(21, 21, 29, PAINT[3])
    f.hline(13, 21, 29, PAINT[3])
    # cooling slots
    for y in (23, 25, 27):
        f.hline(14, 17, y, PAINT[3])
        f.hline(14, 17, y - 1, PAINT[1])
    # status lamp and copper terminal
    lamp = LAMP_ON if run and step % 8 < 6 else LAMP_ON[::-1] if run else LAMP_OFF
    f.pts(lamp[0], (19, 22))
    f.pts(lamp[1], (19, 23))
    f.pts(COPPER[0], (19, 26))
    f.pts(COPPER[1], (20, 26), (19, 27), (20, 27))
    # cable trailing off along the ground
    f.pts(OUT, (20, 28), (20, 29), (21, 30), (22, 30), (23, 30), (24, 30), (25, 30))


# -------------------------------------------------------------- sheets --

def views(name, frames, draws):
    """The idle and the running state of each view: draws is {suffix: draw(step)}."""
    out = []
    for suffix, draw in draws.items():
        out.append((name + suffix, [draw(None)]))
        out.append((name + '1' + suffix, [draw(i) for i in range(frames)]))
    return out


def ends(draw):
    return {'_e': lambda i: draw(i), '_w': lambda i: draw(i, west=True)}


def sheets():
    """(path, width, height, [(state, frames)]) for the three icon files."""
    return [
        (SMALL, 32, 32, [('primitive_sawmill', [primitive()]),
                         ('primitive_sawmill1', [primitive(i) for i in range(32)])]
         + views('primitive_sawmill', 32, {'_n': lambda i: primitive(i, back=True), **ends(primitive_end)})),
        (WIDE, 64, 32, [('sawmill1', [large(i) for i in range(64)]),
                        ('sawmill', [large()]),
                        ('sawmill_power1', [powered(i) for i in range(64)]),
                        ('sawmill_power', [powered()])]
         + views('sawmill', 64, {'_n': lambda i: large(i, back=True)})
         + views('sawmill_power', 64, {'_n': lambda i: powered(i, back=True)})),
        (TALL, 32, 64, views('sawmill', 64, ends(large_end)) + views('sawmill_power', 64, ends(powered_end))),
    ]


def build(width, height, states):
    frames = [fr for _, frs in states for fr in frs]
    cols = int(len(frames) ** 0.5 + 0.999)
    rows = (len(frames) + cols - 1) // cols
    im = Image.new('RGBA', (cols * width, rows * height))
    for i, fr in enumerate(frames):
        im.paste(fr.image(), ((i % cols) * width, (i // cols) * height))
    text = '# BEGIN DMI\nversion = 4.0\n\twidth = %d\n\theight = %d\n' % (width, height)
    for name, frs in states:
        text += 'state = "%s"\n\tdirs = 1\n\tframes = %d\n' % (name, len(frs))
        if len(frs) > 1:
            text += '\tdelay = %s\n' % ','.join(['0.5'] * len(frs))
    text += '# END DMI\n'
    return im, text


def write_dmi(path, width, height, states):
    im, text = build(width, height, states)
    meta = PngImagePlugin.PngInfo()
    meta.add_text('Description', text, zip=True)
    im.save(path, 'PNG', pnginfo=meta, optimize=True)


def check(path, width, height, states):
    im, text = build(width, height, states)
    old = Image.open(path)
    return old.info.get('Description') == text and old.convert('RGBA').tobytes() == im.tobytes()


def preview(path, scale=6):
    """Idle frame and six evenly spaced cutting frames of each mill."""
    bg = (98, 122, 78, 255)
    rows = []
    for fn, n, w in ((primitive, 32, 32), (large, 64, 64), (powered, 64, 64)):
        rows.append((w, [fn()] + [fn(i) for i in range(n // 12, n, n // 6)][:6]))
    pad = 6
    wmax = max(len(r) * (w * scale + pad) for w, r in rows) + pad
    out = Image.new('RGBA', (wmax, len(rows) * (32 * scale + pad) + pad), bg)
    for j, (w, r) in enumerate(rows):
        for i, fr in enumerate(r):
            im = fr.image().resize((w * scale, 32 * scale), Image.NEAREST)
            out.alpha_composite(im, (pad + i * (w * scale + pad), pad + j * (32 * scale + pad)))
    out.save(path)


def turned_preview(path, scale=6):
    """Every mill from its front, its end facing east, its back and its end facing west, idle and cutting."""
    bg = (98, 122, 78, 255)
    out = Image.new('RGBA', (8 * 66 * scale, 3 * 66 * scale), bg)
    for j, (front, end, frames) in enumerate(((primitive, primitive_end, 32), (large, large_end, 64), (powered, powered_end, 64))):
        for k, step in enumerate((None, frames // 2)):
            for i, fr in enumerate((front(step), end(step), front(step, back=True), end(step, west=True))):
                im = fr.image().resize((fr.w * scale, fr.h * scale), Image.NEAREST)
                out.alpha_composite(im, (((k * 4 + i) * 66 + 1) * scale, (j * 66 + 65 - fr.h) * scale))
    out.save(path)


def gif(path, scale=5):
    bg = (98, 122, 78, 255)
    frames = []
    for i in range(64):
        im = Image.new('RGBA', (64 * scale, 3 * 34 * scale), bg)
        for j, fr in enumerate((primitive(i % 32), large(i), powered(i))):
            tile = fr.image().resize((fr.w * scale, 32 * scale), Image.NEAREST)
            im.alpha_composite(tile, ((64 - fr.w) * scale // 2, (j * 34 + 1) * scale))
        frames.append(im.convert('P', palette=Image.ADAPTIVE))
    frames[0].save(path, save_all=True, append_images=frames[1:], duration=50, loop=0)


if __name__ == '__main__':
    if '--check' in sys.argv:
        bad = [str(p) for p, w, h, st in sheets() if not check(p, w, h, st)]
        if bad:
            sys.exit('stale saw mill sheets: ' + ', '.join(bad))
        print('saw mill sheets match')
    else:
        for p, w, h, st in sheets():
            write_dmi(p, w, h, st)
    if '--preview' in sys.argv:
        preview(sys.argv[sys.argv.index('--preview') + 1])
    if '--turned' in sys.argv:
        turned_preview(sys.argv[sys.argv.index('--turned') + 1])
    if '--gif' in sys.argv:
        gif(sys.argv[sys.argv.index('--gif') + 1])
