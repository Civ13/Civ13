#!/usr/bin/env python3
"""Draw the instrument landing system ground stations in icons/obj/structures/ils.dmi.

Four 32x32 states with four directions each (SOUTH, NORTH, EAST, WEST):

  localizer, localizer_off    the localizer array at the far end of the runway:
                              a low, wide row of five loop antennas on a railed
                              metal frame. The powered state has a lit red lamp.
  glideslope, glideslope_off  the glide slope station beside the touchdown point:
                              a tall lattice mast carrying two antennas, with a
                              small olive equipment hut at its foot. The powered
                              state has a lit red mast lamp and a green pilot lamp.

`dir` is the way the beam points, toward the approaching planes. The side the
beam leaves from carries the red and white marker boards and the antenna
elements; the back shows the bracing, the junction box and the plain reflector
plates, and the glide slope hut always stands behind and beside the mast.

Colours are the aluminium greys, red and yellow of icons/obj/vehicles/lightplane.dmi
and the olive greens of the field radios in icons/obj/device.dmi. The drawing is
plain pixel work with Pillow; nothing is random, so a rerun gives the same sheet.

  python3 tests/sprites/create_ils_sprites.py                  write the sheet
  python3 tests/sprites/create_ils_sprites.py --check          verify the committed sheet
  python3 tests/sprites/create_ils_sprites.py --preview <png>  also write a 4x review sheet
"""
import sys
from pathlib import Path
from PIL import Image, ImageDraw

sys.path.insert(0, str(Path(__file__).resolve().parent))
from create_water_animation import SIZE, read_dmi, write_dmi  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
SHEET = ROOT / 'icons/obj/structures/ils.dmi'
DIRS = ('SOUTH', 'NORTH', 'EAST', 'WEST')

# lightplane.dmi aluminium, dark to light
M0, M1, M2, M3, M4, M5 = (34, 34, 36), (58, 62, 66), (84, 86, 88), (132, 138, 144), (188, 193, 198), (224, 228, 231)
RED, RED_DARK = (156, 48, 42), (104, 32, 30)
WHITE, WHITE_DARK = M5, (150, 156, 162)
# device.dmi field radio olive, dark to light
O0, O1, O2, O3, O4 = (44, 50, 40), (84, 94, 72), (97, 108, 83), (114, 128, 98), (145, 158, 129)
LAMP_OFF = (88, 44, 42)
LAMP_ON, LAMP_HOT = (255, 84, 56), (255, 214, 170)
PILOT_OFF, PILOT_ON = (52, 70, 50), (120, 240, 110)


class Canvas:
    def __init__(self):
        self.im = Image.new('RGBA', (SIZE, SIZE))
        self.px = self.im.load()

    def dot(self, x, y, colour, alpha=255):
        if 0 <= x < SIZE and 0 <= y < SIZE:
            self.px[x, y] = tuple(colour) + (alpha,)

    def tint(self, x, y, colour, alpha):
        """Blend onto whatever is there; on empty pixels it becomes a soft glow."""
        if not (0 <= x < SIZE and 0 <= y < SIZE):
            return
        r, g, b, a = self.px[x, y]
        if a == 0:
            self.px[x, y] = tuple(colour) + (alpha,)
        else:
            k = alpha / 255.0
            self.px[x, y] = (int(r + (colour[0] - r) * k), int(g + (colour[1] - g) * k),
                             int(b + (colour[2] - b) * k), a)

    def h(self, x0, x1, y, colour, alpha=255):
        for x in range(x0, x1 + 1):
            self.dot(x, y, colour, alpha)

    def v(self, x, y0, y1, colour, alpha=255):
        for y in range(y0, y1 + 1):
            self.dot(x, y, colour, alpha)

    def box(self, x0, y0, x1, y1, colour):
        for y in range(y0, y1 + 1):
            self.h(x0, x1, y, colour)

    def line(self, x0, y0, x1, y1, colour, alpha=255):
        steps = max(abs(x1 - x0), abs(y1 - y0), 1)
        for i in range(steps + 1):
            self.dot(round(x0 + (x1 - x0) * i / steps), round(y0 + (y1 - y0) * i / steps), colour, alpha)

    def shadow(self, x0, x1, y, alpha=70):
        """Ground shadow: only ever drawn onto empty pixels."""
        for x in range(x0, x1 + 1):
            if 0 <= x < SIZE and 0 <= y < SIZE and self.px[x, y][3] == 0:
                self.px[x, y] = (0, 0, 0, alpha)

    def mirrored(self):
        return self.im.transpose(Image.FLIP_LEFT_RIGHT)


def lamp(c, x, y, on):
    """2x2 lamp with its top left corner at (x, y); lit lamps get a soft halo."""
    if not on:
        c.box(x, y, x + 1, y + 1, LAMP_OFF)
        c.dot(x, y, (120, 62, 58))
        return
    for gx, gy in ((x - 1, y), (x - 1, y + 1), (x + 2, y), (x + 2, y + 1),
                   (x, y - 1), (x + 1, y - 1), (x, y + 2), (x + 1, y + 2)):
        c.tint(gx, gy, LAMP_ON, 110)
    c.box(x, y, x + 1, y + 1, LAMP_ON)
    c.dot(x, y, LAMP_HOT)


def marker_rail(c, x0, x1, y, vertical=False):
    """Two pixel thick rail painted in red and white bands, four pixels each."""
    for i, p in enumerate(range(x0, x1 + 1)):
        red = (i // 4) % 2 == 0
        top, low = (RED, RED_DARK) if red else (WHITE, WHITE_DARK)
        if vertical:
            c.dot(y, p, top)
            c.dot(y + 1, p, low)
        else:
            c.dot(p, y, top)
            c.dot(p, y + 1, low)


# ------------------------------------------------------------------ localizer

LOOPS = (4, 10, 16, 22, 28)  # loop centres along the array
LEGS = (3, 15, 27)


def localizer_face(on, front):
    """The array seen square on: from the beam side (front) or from behind."""
    c = Canvas()
    # loops: square wire frames on short stubs above the top rail
    for cx in LOOPS:
        hi, mid, low = (M4, M3, M2) if front else (M4, M2, M1)
        c.h(cx - 2, cx + 2, 8, hi)
        c.v(cx - 2, 9, 12, hi)
        c.v(cx + 2, 9, 12, mid)
        c.h(cx - 2, cx + 2, 12, mid)
        c.dot(cx + 2, 12, low)
        c.dot(cx, 10, M1 if front else M0)  # feed insulator
        c.v(cx, 13, 15, mid)
        c.dot(cx, 11, low)
        c.dot(cx, 12, low)
    # legs and feet
    for lx in LEGS:
        c.v(lx, 18, 28, M3)
        c.v(lx + 1, 18, 28, M2)
        c.h(lx - 1, lx + 2, 28, M1)
    # lower rail
    c.h(3, 28, 23, M3 if front else M2)
    c.h(3, 28, 24, M1)
    if front:
        marker_rail(c, 1, 30, 16)
    else:
        c.h(1, 30, 16, M4)
        c.h(1, 30, 17, M1)
        # cross bracing between the legs
        for a, b in ((5, 14), (17, 26)):
            c.line(a, 18, b, 22, M2)
            c.line(b, 18, a, 22, M2)
        # junction box on the middle leg with its feeder cable
        c.box(13, 19, 18, 23, O2)
        c.h(13, 18, 19, O4)
        c.v(18, 20, 23, O1)
        c.h(13, 18, 24, O0)
        c.dot(15, 21, M0)
        c.dot(16, 21, M0)
        c.line(18, 25, 21, 28, M0)
        c.h(21, 24, 29, M0)
    # obstruction lamp on a stalk over the middle loop
    c.v(16, 5, 7, M2)
    lamp(c, 15, 3, on)
    c.shadow(2, 30, 29)
    c.shadow(4, 31, 30, 45)
    return c.im


def localizer_side(on):
    """The array seen end on with the beam leaving to the east (right)."""
    c = Canvas()
    # the frame runs north-south; three legs with struts braced to the west
    for ly in (7, 17, 27):
        c.line(13, ly - 3, 9, ly + 2, M2)
        c.dot(9, ly + 3, M1)
        c.dot(8, ly + 3, M1)
    # main rail, plain metal on the back and banded on the beam side
    c.v(13, 2, 27, M3)
    c.v(14, 2, 27, M2)
    marker_rail(c, 2, 27, 15, vertical=True)
    c.dot(15, 28, M1)
    c.dot(16, 28, M1)
    # end post down to the ground at the near end
    c.v(14, 28, 30, M3)
    c.v(15, 28, 30, M1)
    c.h(13, 16, 30, M1)
    # loops: flat square frames held out toward the beam on short arms
    for cy in (4, 9, 14, 19, 24):
        c.dot(17, cy + 1, M2)
        c.h(18, 22, cy - 1, M4)
        c.v(18, cy, cy + 2, M4)
        c.v(22, cy, cy + 2, M3)
        c.h(18, 22, cy + 2, M3)
        c.dot(22, cy + 2, M2)
        c.dot(20, cy, M1)
        c.shadow(19, 23, cy + 3, 40)
    # junction box on the back of the rail
    c.box(9, 12, 12, 16, O2)
    c.h(9, 12, 12, O4)
    c.v(12, 13, 16, O1)
    c.h(9, 12, 17, O0)
    c.dot(10, 14, M0)
    # lamp on the middle of the rail
    lamp(c, 14, 13, on)
    c.shadow(17, 19, 30, 60)
    return c


def localizer(on):
    side = localizer_side(on)
    return [localizer_face(on, True), localizer_face(on, False), side.im, side.mirrored()]


# ---------------------------------------------------------------- glide slope

def mast(c, x, y0, y1):
    """Three pixel lattice mast with its left edge at x."""
    for y in range(y0, y1 + 1):
        c.dot(x, y, M4)
        c.dot(x + 1, y, M3 if (y - y0) % 3 == 0 else M1)
        c.dot(x + 2, y, M2)
    c.h(x - 2, x + 4, y1 + 1, M1)
    c.h(x - 1, x + 3, y1, M2)


def hut(c, x, y, on, door):
    """13x14 equipment hut with its top left roof corner at (x, y)."""
    # corrugated roof, lit along its upper edge
    c.h(x + 1, x + 11, y, M4)
    for ry in (y + 1, y + 2):
        for rx in range(x, x + 13):
            c.dot(rx, ry, M3 if (rx - x) % 2 == 0 else M2)
    c.h(x, x + 12, y + 3, M1)
    # walls
    c.box(x + 1, y + 4, x + 11, y + 12, O2)
    c.v(x + 1, y + 4, y + 12, O3)
    c.v(x + 11, y + 4, y + 12, O1)
    c.h(x + 1, x + 11, y + 4, O1)  # shade under the eave
    c.h(x, x + 12, y + 13, O0)
    c.v(x, y + 4, y + 12, O0)
    c.v(x + 12, y + 4, y + 12, O0)
    if door:
        c.box(x + 3, y + 6, x + 6, y + 12, O1)
        c.v(x + 3, y + 6, y + 12, O0)
        c.h(x + 3, x + 6, y + 6, O0)
        c.v(x + 6, y + 6, y + 12, O0)
        c.dot(x + 5, y + 9, (222, 200, 70))  # brass handle
        # vent louvres
        for vy in (y + 6, y + 8):
            c.h(x + 8, x + 10, vy, O0)
            c.h(x + 8, x + 10, vy + 1, O4)
        c.dot(x + 9, y + 11, PILOT_ON if on else PILOT_OFF)
        if on:
            c.tint(x + 8, y + 11, PILOT_ON, 90)
            c.tint(x + 10, y + 11, PILOT_ON, 90)
    else:
        # back wall: a wide grille and the feeder conduit
        for vy in (y + 6, y + 8, y + 10):
            c.h(x + 3, x + 7, vy, O0)
            c.h(x + 3, x + 7, vy + 1, O4)
        c.v(x + 9, y + 5, y + 12, M1)
        c.dot(x + 9, y + 5, M3)


def antenna_face(c, cx, y, front):
    """Antenna on the mast seen square on, 11 wide and 4 tall, centred on cx."""
    if front:
        for ay in range(y, y + 4):  # mesh reflector behind the dipole
            for ax in range(cx - 5, cx + 6):
                c.dot(ax, ay, M2 if (ax + ay) % 2 == 0 else M1)
        c.h(cx - 4, cx + 4, y + 1, WHITE)
        c.h(cx - 4, cx + 4, y + 2, WHITE_DARK)
        for ax in (cx - 4, cx - 3, cx + 3, cx + 4):
            c.dot(ax, y + 1, RED)
            c.dot(ax, y + 2, RED_DARK)
        c.dot(cx, y + 1, M0)
        c.dot(cx, y + 2, M0)
    else:
        c.box(cx - 5, y, cx + 5, y + 3, M2)  # plain back of the reflector plate
        c.h(cx - 5, cx + 5, y, M3)
        c.h(cx - 5, cx + 5, y + 3, M1)
        c.v(cx + 5, y, y + 3, M1)
        c.v(cx - 2, y + 1, y + 2, M1)
        c.v(cx + 2, y + 1, y + 2, M1)


def antenna_side(c, x, y):
    """Antenna seen from the side, pointing east from the mast edge at x."""
    c.v(x, y, y + 4, M2)  # reflector plate, edge on
    c.v(x + 1, y, y + 4, M1)
    c.h(x + 2, x + 5, y + 2, M3)  # boom
    c.v(x + 5, y + 1, y + 3, WHITE)  # dipole
    c.dot(x + 5, y, RED)
    c.dot(x + 5, y + 4, RED)
    c.dot(x + 6, y + 2, RED)


def glideslope_face(on, front):
    c = Canvas()
    # seen from behind, left and right swap: the hut stays on the same side of the mast
    mx, hx = (8, 16) if front else (21, 3)
    c.line(mx + 1, 8, mx + (-7 if front else 9), 29, M3, 150)  # guy wire
    mast(c, mx, 3, 28)
    antenna_face(c, mx + 1, 6, front)
    antenna_face(c, mx + 1, 14, front)
    hut(c, hx, 15, on, front)
    c.h(min(mx + 5, hx + 13), max(mx - 3, hx - 1), 29, M0)  # feeder cable on the ground
    lamp(c, mx, 1, on)
    c.shadow(mx - 1, mx + 6, 30)
    c.shadow(hx + 1, hx + 14, 30, 60)
    c.shadow(hx + 13, hx + 14, 29, 60)
    return c.im


def glideslope_side(on):
    """Beam leaving to the east: the antennas point right, the hut stands behind."""
    c = Canvas()
    c.line(16, 8, 24, 29, M3, 150)
    mast(c, 15, 3, 28)
    antenna_side(c, 18, 5)
    antenna_side(c, 18, 13)
    hut(c, 1, 15, on, False)
    c.h(14, 14, 29, M0)
    lamp(c, 15, 1, on)
    c.shadow(14, 21, 30)
    c.shadow(2, 13, 30, 60)
    return c


def glideslope(on):
    side = glideslope_side(on)
    return [glideslope_face(on, True), glideslope_face(on, False), side.im, side.mirrored()]


def build():
    keys = {'dirs': '4', 'frames': '1'}
    return [('localizer', dict(keys), localizer(True)), ('localizer_off', dict(keys), localizer(False)),
            ('glideslope', dict(keys), glideslope(True)), ('glideslope_off', dict(keys), glideslope(False))]


def same(a, b):
    return len(a) == len(b) and all(
        x[0] == y[0] and x[1] == y[1] and [i.tobytes() for i in x[2]] == [i.tobytes() for i in y[2]]
        for x, y in zip(a, b))


def preview(path, states, scale=4):
    """Every state and direction at 4x on grass and on tarmac, with labels."""
    pad, label_w, head = 6, 98, 14
    cell = SIZE * scale + pad
    grounds = ((92, 112, 70), (86, 86, 84))
    out = Image.new('RGB', (label_w + 4 * cell * len(grounds) + pad, head + len(states) * cell + pad), (40, 40, 44))
    draw = ImageDraw.Draw(out)
    for g, ground in enumerate(grounds):
        for d, name in enumerate(DIRS):
            draw.text((label_w + (g * 4 + d) * cell + 4, 2), 'dir %s' % name, fill=(230, 230, 230))
    for row, (name, _, images) in enumerate(states):
        draw.text((4, head + row * cell + SIZE * scale // 2), name, fill=(230, 230, 230))
        for g, ground in enumerate(grounds):
            for d, im in enumerate(images):
                tile = Image.new('RGBA', (SIZE, SIZE), ground + (255,))
                tile.alpha_composite(im)
                out.paste(tile.resize((SIZE * scale, SIZE * scale), Image.NEAREST).convert('RGB'),
                          (label_w + (g * 4 + d) * cell, head + row * cell))
    Path(path).parent.mkdir(parents=True, exist_ok=True)
    out.save(path)


def main(argv):
    states = build()
    if '--check' in argv:
        if not SHEET.exists() or not same(read_dmi(SHEET), states):
            sys.exit('FAIL: %s does not match this script; run it without --check' % SHEET)
        print('PASS: %s matches (%d states)' % (SHEET.name, len(states)))
    else:
        SHEET.parent.mkdir(parents=True, exist_ok=True)
        write_dmi(SHEET, states)
        if not same(read_dmi(SHEET), states):
            sys.exit('FAIL: the written sheet does not read back the same')
        print('wrote %s (%d states, 4 directions each)' % (SHEET, len(states)))
    if '--preview' in argv:
        preview(argv[argv.index('--preview') + 1], states)


if __name__ == '__main__':
    main(sys.argv[1:])
