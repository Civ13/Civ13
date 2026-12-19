"""Hand-placed sprites for the navigation instruments: the medieval brass
mariner's astrolabe, the 18th century brass sextant, the marine chronometer
in its brass-bound box and the five sea heading instruments
(code/modules/naval/sea_heading_instruments.dm). Every pixel is placed by this script from a fixed
palette (Pillow only); no external or generated artwork. Lit from the upper
left, in a dark outline.

    python3 tests/sprites/create_navigation_instruments.py [--check] [--preview sheet.png]

It writes icons/obj/navigation_instruments.dmi (32x32, one direction each):

      astrolabe      heavy brass ring with spokes, a weighted foot, the
                     sighting rule (alidade) and a suspension ring at the top
      sextant        triangular frame, graduated arc, index arm with its
                     clamp, the two mirrors, a small telescope and the handle
      chronometer    brass-bound wooden box, lid open, the white dial in its
                     gimbal ring
      lodestone      wooden bowl of water, an iron needle floating on a chip
                     of wood
      binnacle       brass stand on a wooden plinth, the compass card behind
                     the window of its hood, a lit lamp on the side
      log_line       hand reel wound with line, the knotted line running to
                     the wooden log chip with its lead-weighted edge
      gyrocompass    grey steel case with a carrying handle and a large
                     degree dial, a pilot lamp and a switch
      direction_finder  olive receiver with a tuning dial, a grille and
                     knobs, the loop aerial turning on a brass bearing scale

`--check` writes nothing and fails when the committed sheet differs from what
this script draws. `--preview <png>` writes an enlarged review sheet.
Released under Civ13 AGPL-3.0.
"""
import math
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from create_clay_lime_fire import Frame, OUT, TIMBER, IRON, LIME, FIRE, grain  # noqa: E402
from create_mechanical_power import line  # noqa: E402
from create_greek_fire import over, preview_sheet, run  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
SHEET = ROOT / 'icons/obj/navigation_instruments.dmi'

# polished brass: glint, light, mid, shade, deep
BRASS = [(250, 228, 140), (222, 182, 82), (172, 130, 48), (116, 84, 32), (78, 56, 26)]
# silvered scale and mirror glass
SILVER = [(240, 244, 244), (196, 206, 210), (140, 152, 160)]
GLASS = [(170, 204, 220), (110, 150, 176)]
PAPER = [(236, 226, 196), (196, 182, 146)]
INK = (40, 36, 40)
# still water in a bowl: glint, light, mid, deep
WATER = [(196, 224, 232), (132, 176, 200), (92, 134, 168), (64, 100, 136)]
# hemp line: light, mid, shade
ROPE = [(220, 202, 156), (180, 156, 108), (128, 104, 66)]
# grey painted steel: highlight, light, mid, shade
STEEL = [(176, 182, 190), (138, 144, 154), (100, 106, 118), (66, 70, 82)]
# olive drab paint: highlight, light, mid, shade
OLIVE = [(134, 142, 98), (104, 112, 78), (76, 84, 60), (52, 58, 44)]
RED = (190, 50, 40)
GREEN = (96, 208, 116)


def lit(nx, ny):
    """How much an outward direction faces the upper-left light."""
    return -(nx * 0.6 + ny * 0.8)


def tone(light):
    return BRASS[0] if light > 0.55 else BRASS[1] if light > 0.0 else BRASS[2] if light > -0.55 else BRASS[3]


# ---------------------------------------------------------------- astrolabe --

def astrolabe():
    """A cast ring cut away to four spokes, left heavy at the foot so that it
    hangs true, with the alidade pinned across it."""
    f = Frame()
    cx, cy = 15.5, 18.0
    for y in range(32):
        for x in range(32):
            dx, dy = x - cx, y - cy
            d = math.hypot(dx, dy)
            if d > 10.3:
                continue
            nx, ny = (dx / d, dy / d) if d else (0.0, 0.0)
            if d >= 7.3:
                c = tone(lit(nx, ny))
                if d < 8.2:                         # the inner bevel faces the other way
                    c = tone(-lit(nx, ny) * 0.8 - 0.2)
                f.put(x, y, c)
            elif dy > 4.2:                          # the ballast at the foot
                f.put(x, y, BRASS[2] if dy < 5.2 else BRASS[1] if dx < 2 else BRASS[2])
            elif abs(dx) < 1.0:                     # spokes
                f.put(x, y, BRASS[1] if dx < 0 else BRASS[3])
            elif abs(dy) < 1.0:
                f.put(x, y, BRASS[1] if dy < 0 else BRASS[3])
    # degree marks on the upper limb
    for a in range(-90, 91, 15):
        r = math.radians(a)
        f.put(int(round(cx + 9.2 * math.sin(r))), int(round(cy - 9.2 * math.cos(r))), BRASS[4])
    # shackle and suspension ring
    f.rect(15, 6, 16, 8, BRASS[1])
    f.vline(16, 6, 8, BRASS[3])
    for y in range(1, 7):
        for x in range(12, 20):
            d = math.hypot(x - 15.5, y - 3.5)
            if 1.3 <= d <= 2.7:
                f.put(x, y, tone(lit((x - 15.5) / d, (y - 3.5) / d)))
    # alidade: a rule from upper left to lower right with a sighting vane
    # near each end, turning on the centre pin
    line(f, 8, 11, 23, 25, BRASS[0])
    line(f, 9, 11, 24, 25, BRASS[3])
    line(f, 8, 12, 23, 26, BRASS[1])
    for vx, vy in ((10, 12), (21, 23)):
        f.rect(vx - 1, vy - 2, vx + 1, vy, BRASS[0])
        f.hline(vx - 1, vx + 1, vy, BRASS[2])
        f.put(vx, vy - 1, INK)                      # the sighting hole
    f.rect(15, 17, 16, 18, BRASS[0])
    f.pts(BRASS[4], (16, 18))
    f.pts(IRON[2], (15, 17))
    f.outline()
    return f


# ------------------------------------------------------------------ sextant --

def sextant():
    """The frame hangs from the index-mirror pivot at the top: two arms to the
    ends of the arc, a brace between them, and the index arm swinging over the
    silvered scale. The horizon glass is on the left arm, the telescope on
    the right arm looks across at it, and the wooden handle is behind."""
    f = Frame()
    ax, ay = 15.5, 5.0
    # handle, behind the frame
    f.rect(10, 19, 13, 22, TIMBER[2])
    f.hline(10, 13, 19, TIMBER[1])
    f.vline(13, 19, 22, TIMBER[3])
    f.hline(10, 13, 22, TIMBER[4])
    # arc: brass limb with a silvered scale let into it
    for y in range(32):
        for x in range(32):
            dx, dy = x - ax, y - ay
            d = math.hypot(dx, dy)
            if 19.6 <= d <= 22.6 and abs(math.degrees(math.atan2(dx, dy))) <= 32:
                if d > 21.7:
                    c = BRASS[3]
                elif d > 20.6:
                    c = SILVER[1] if (x + y) % 2 else SILVER[0]
                else:
                    c = BRASS[1]
                f.put(x, y, c)
    # frame arms and brace
    line(f, 15, 6, 5, 23, BRASS[1])
    line(f, 14, 6, 4, 23, BRASS[0])
    line(f, 16, 6, 26, 23, BRASS[2])
    line(f, 17, 6, 27, 23, BRASS[3])
    f.hline(10, 21, 16, BRASS[1])
    f.hline(10, 21, 17, BRASS[3])
    line(f, 10, 17, 13, 24, BRASS[2])               # the lattice of the frame
    line(f, 21, 17, 22, 24, BRASS[3])
    # telescope along the right arm's ring, eyepiece to the right
    f.rect(19, 11, 28, 13, BRASS[1])
    f.hline(19, 28, 11, BRASS[0])
    f.hline(19, 28, 13, BRASS[3])
    f.vline(19, 10, 14, BRASS[2])                   # objective cell
    f.put(19, 10, BRASS[0])
    f.vline(24, 11, 13, BRASS[3])                   # draw-tube joint
    f.rect(27, 11, 28, 13, BRASS[4])
    f.put(27, 11, BRASS[2])
    # horizon glass on the left arm: half silvered, half clear
    f.rect(9, 10, 11, 14, BRASS[3])
    f.vline(10, 10, 12, SILVER[0])
    f.vline(11, 10, 12, GLASS[0])
    f.put(11, 12, GLASS[1])
    # index arm from the pivot down to the clamp and vernier on the arc
    line(f, 15, 6, 18, 26, BRASS[0])
    line(f, 16, 6, 19, 26, BRASS[2])
    f.rect(16, 23, 20, 26, BRASS[1])
    f.hline(16, 20, 23, BRASS[0])
    f.hline(16, 20, 26, BRASS[3])
    f.hline(17, 19, 25, SILVER[0])                  # vernier window
    f.put(21, 25, BRASS[2])                         # tangent screw
    f.put(22, 25, BRASS[0])
    # index mirror over the pivot
    f.rect(14, 2, 17, 6, BRASS[3])
    f.rect(15, 2, 16, 5, SILVER[1])
    f.vline(15, 2, 4, SILVER[0])
    f.put(16, 5, SILVER[2])
    f.outline()
    return f


# -------------------------------------------------------------- chronometer --

def chronometer():
    """A wooden box seen from the front and above, lid standing open behind
    it with the maker's paper inside, the movement slung in a brass gimbal."""
    f = Frame()
    x0, x1 = 5, 26
    # open lid: its inner face
    f.rect(x0, 2, x1, 7, TIMBER[2])
    f.rect(x0 + 1, 3, x1 - 1, 7, TIMBER[3])
    f.hline(x0, x1, 2, TIMBER[0])
    f.vline(x0, 2, 7, TIMBER[1])
    f.vline(x1, 2, 7, TIMBER[4])
    f.rect(10, 4, 21, 6, PAPER[0])
    f.hline(10, 21, 6, PAPER[1])
    f.hline(12, 19, 5, INK)
    for x, y in ((x0, 2), (x1, 2)):
        f.put(x, y, BRASS[0])
        f.put(x, y + 1, BRASS[2])
    f.pts(BRASS[1], (x0 + 1, 2), (x1 - 1, 2))
    # the well of the box
    f.rect(x0, 8, x1, 20, TIMBER[1])
    f.hline(x0, x1, 8, TIMBER[2])
    f.vline(x1, 8, 20, TIMBER[2])
    f.hline(x0, x1, 20, TIMBER[0])
    f.rect(x0 + 1, 9, x1 - 1, 19, TIMBER[4])
    f.hline(x0 + 1, x1 - 1, 9, OUT)
    # gimbal ring, then the bowl's bezel and the dial
    def ring(x, y, nx, ny):
        return tone(lit(nx, ny))
    f.ellipse(15.5, 14.5, 9.4, 5.4, ring)
    f.ellipse(15.5, 14.5, 8.3, 4.5, lambda x, y, nx, ny: OUT)
    f.ellipse(15.5, 14.5, 7.4, 4.0, ring)
    f.ellipse(15.5, 14.5, 6.2, 3.1,
              lambda x, y, nx, ny: LIME[0] if lit(nx, ny) > -0.45 else LIME[2])
    f.pts(BRASS[1], (x0 + 1, 14), (x0 + 1, 15), (x1 - 1, 14), (x1 - 1, 15))    # gimbal pivots
    f.pts(LIME[3], (10, 14), (21, 15), (15, 12), (16, 17), (12, 13), (19, 13), (12, 16), (19, 16))  # hour marks
    f.pts(INK, (15, 14), (15, 13), (16, 14), (17, 15), (18, 15))       # hands
    f.pts(INK, (15, 16))                                               # seconds dial
    # front of the box
    for y in range(21, 29):
        for x in range(x0, x1 + 1):
            c = TIMBER[2]
            if y == 21:
                c = TIMBER[1]
            elif y == 28:
                c = TIMBER[4]
            elif grain(x // 4, y, 7) == 0:
                c = TIMBER[3]
            f.put(x, y, c)
    # brass corners, straps, the lock plate and the lid catch
    for xa, xb, hi, lo in ((x0, x0 + 1, BRASS[0], BRASS[1]), (x1 - 1, x1, BRASS[2], BRASS[3])):
        f.rect(xa, 21, xb, 28, lo)
        f.vline(xa, 21, 28, hi)
        f.hline(xa, xb, 28, BRASS[3])
    f.pts(BRASS[1], (x0 + 2, 21), (x0 + 3, 21), (x0 + 2, 28), (x0 + 3, 28))
    f.pts(BRASS[3], (x1 - 2, 21), (x1 - 3, 21), (x1 - 2, 28), (x1 - 3, 28))
    f.rect(14, 22, 17, 24, BRASS[1])
    f.hline(14, 17, 22, BRASS[0])
    f.hline(14, 17, 24, BRASS[3])
    f.pts(INK, (15, 23), (16, 23))
    f.outline()
    return f


# ---------------------------------------------------------------- lodestone --

def lodestone():
    """A shallow wooden bowl seen from the front and above, the needle lying
    across a chip of wood afloat in the middle of the water."""
    f = Frame()
    cx = 15.5
    f.ellipse(cx, 19.5, 9.4, 6.4,                   # the outside of the bowl
              lambda x, y, nx, ny: TIMBER[4] if ny > 0.82 else TIMBER[1] if nx < -0.55 else
              TIMBER[3] if nx > 0.45 else TIMBER[2])
    f.ellipse(cx, 17.5, 9.4, 5.9,                   # the rim
              lambda x, y, nx, ny: TIMBER[0] if ny < 0.2 and nx < 0.6 else TIMBER[1])
    f.ellipse(cx, 17.5, 8.0, 4.6,                   # the water
              lambda x, y, nx, ny: WATER[3] if ny < -0.6 else WATER[2] if ny < 0.3 or nx > 0.45 else WATER[1])
    f.pts(WATER[0], (9, 18), (10, 19), (11, 20), (12, 20), (21, 19))
    # the float, and the needle across it pointing up and to the right
    f.rect(12, 16, 19, 18, ROPE[1])
    f.hline(12, 19, 16, ROPE[0])
    f.hline(12, 19, 18, TIMBER[1])
    f.hline(13, 20, 19, WATER[3])                   # its shadow on the water
    line(f, 10, 19, 21, 15, INK)
    f.pts(IRON[0], (20, 15), (21, 15))
    f.outline()
    return f


# ----------------------------------------------------------------- binnacle --

def binnacle():
    """A waisted brass column on a wooden plinth, the compass bowl in a drum
    at its head under a domed hood with a window, and the lamp on its side."""
    f = Frame()
    # plinth
    f.rect(8, 27, 23, 29, TIMBER[2])
    f.hline(8, 23, 27, TIMBER[0])
    f.hline(8, 23, 29, TIMBER[4])
    f.vline(23, 28, 29, TIMBER[3])
    # column
    shades = (BRASS[1], BRASS[0], BRASS[0], BRASS[1], BRASS[1], BRASS[2], BRASS[2], BRASS[3], BRASS[3], BRASS[4])
    for i, c in enumerate(shades):
        f.vline(11 + i, 17, 26, c)
    for y in (17, 22, 26):                          # turned bands
        f.hline(10, 21, y, BRASS[1])
        f.pts(BRASS[0], (10, y), (11, y), (12, y), (13, y))
        f.pts(BRASS[3], (19, y), (20, y), (21, y))
    f.hline(11, 20, 23, BRASS[4])
    f.hline(11, 20, 18, BRASS[3])
    # the drum that holds the bowl
    f.rect(8, 12, 23, 16, BRASS[2])
    f.hline(8, 23, 12, BRASS[1])
    f.rect(8, 12, 9, 16, BRASS[1])
    f.vline(9, 12, 15, BRASS[0])
    f.rect(21, 13, 23, 16, BRASS[3])
    f.hline(8, 23, 16, BRASS[4])
    f.pts(BRASS[0], (12, 14), (16, 14), (20, 14))   # rivets
    # hood
    for y in range(3, 12):
        for x in range(8, 24):
            dx, dy = x - 15.5, y - 11.5
            d = math.hypot(dx, dy)
            if d <= 7.9:
                light = lit(dx / d, dy / d) * (d / 7.9)
                f.put(x, y, BRASS[0] if light > 0.72 else BRASS[1] if light > 0.25 else BRASS[2] if dx < 5 else BRASS[3])
    f.rect(15, 1, 16, 2, BRASS[1])                  # vent knob
    f.put(15, 1, BRASS[0])
    f.put(16, 2, BRASS[3])
    # window, with the card behind the glass
    f.rect(10, 6, 21, 11, BRASS[4])
    f.rect(11, 7, 20, 10, GLASS[1])
    f.ellipse(15.5, 8.5, 4.2, 1.9, lambda x, y, nx, ny: LIME[0] if ny < 0.4 else LIME[2])
    f.pts(INK, (15, 9), (16, 9), (13, 8), (18, 9))
    f.pts(RED, (15, 7), (15, 8))
    f.pts(GLASS[0], (11, 7), (12, 7), (11, 8))
    # lamp
    f.rect(24, 7, 26, 11, BRASS[2])
    f.vline(26, 7, 11, BRASS[3])
    f.hline(24, 26, 7, BRASS[1])
    f.put(25, 6, BRASS[3])                          # its chimney
    f.rect(24, 9, 25, 10, FIRE[1])
    f.put(25, 9, FIRE[0])
    f.outline()
    return f


# ----------------------------------------------------------------- log line --

def log_line():
    """The reel is held by its two handles; the line comes off the bottom,
    knotted at even lengths, and runs to the log chip: a quarter of a wooden
    disc with a strip of lead along its curved edge."""
    f = Frame()
    # handles and spindle
    f.rect(2, 9, 23, 10, TIMBER[2])
    f.hline(2, 23, 9, TIMBER[0])
    f.pts(TIMBER[4], (2, 10), (23, 10))
    # the wound line
    for x in range(8, 18):
        for y in range(5, 15):
            c = ROPE[0] if y < 7 else ROPE[1] if y < 12 else ROPE[2]
            if x % 2 == 0:
                c = ROPE[1] if y < 7 else ROPE[2] if y < 13 else TIMBER[4]
            f.put(x, y, c)
    # flanges
    for fx in (6.5, 18.5):
        f.ellipse(fx, 9.5, 1.6, 6.6,
                  lambda x, y, nx, ny: TIMBER[0] if ny < -0.6 else TIMBER[1] if nx < 0 else TIMBER[3])
    # the line running out
    path = ((12, 15), (10, 18), (9, 21), (11, 24), (15, 26), (18, 24), (20, 21), (21, 19))
    for (ax, ay), (bx, by) in zip(path, path[1:]):
        line(f, ax, ay, bx, by, ROPE[1])
    for kx, ky in ((9, 20), (14, 25), (19, 22)):    # knots
        f.rect(kx - 1, ky, kx + 1, ky + 1, ROPE[0])
        f.hline(kx, kx + 1, ky + 1, ROPE[2])
    # the chip, hanging point up
    for y in range(19, 28):
        for x in range(21, 30):
            dx, dy = x - 21, y - 19
            d = math.hypot(dx, dy)
            if d > 7.6:
                continue
            if d > 6.2:
                c = IRON[0] if dx < dy else IRON[1]     # the lead
            elif dy == 0 or dx == 0:
                c = TIMBER[0]
            else:
                c = TIMBER[3] if grain(x, y // 2, 3) == 0 else TIMBER[1] if dx + dy < 6 else TIMBER[2]
            f.put(x, y, c)
    f.outline()
    return f


# -------------------------------------------------------------- gyrocompass --

def gyrocompass():
    """A grey steel case seen from the front and a little above, most of its
    face taken up by the heading dial."""
    f = Frame()
    x0, x1 = 5, 26
    # handle
    f.hline(12, 19, 4, STEEL[1])
    f.vline(12, 4, 6, STEEL[1])
    f.vline(19, 4, 6, STEEL[3])
    f.put(12, 4, STEEL[0])
    # top and front of the case
    f.rect(x0, 7, x1, 9, STEEL[0])
    f.hline(x0, x1, 9, STEEL[1])
    f.rect(x0, 10, x1, 28, STEEL[2])
    f.vline(x0, 10, 28, STEEL[1])
    f.vline(x1, 10, 28, STEEL[3])
    f.hline(x0, x1, 28, STEEL[3])
    f.hline(x0 + 1, x1 - 1, 10, STEEL[3])
    f.pts(STEEL[0], (x0 + 1, 12), (x1 - 1, 12), (x0 + 1, 26), (x1 - 1, 26))    # case bolts
    # dial: bezel, card, degree marks
    cx, cy = 15.5, 18.5
    f.ellipse(cx, cy, 7.6, 7.6, lambda x, y, nx, ny: INK)
    f.ellipse(cx, cy, 6.6, 6.6,
              lambda x, y, nx, ny: LIME[2] if lit(nx, ny) < -0.75 else LIME[0])
    for a in range(0, 360, 30):
        r = math.radians(a)
        f.put(int(round(cx + 5.4 * math.sin(r))), int(round(cy - 5.4 * math.cos(r))), INK)
    f.ellipse(cx, cy, 2.6, 2.6, lambda x, y, nx, ny: LIME[3])
    f.ellipse(cx, cy, 1.6, 1.6, lambda x, y, nx, ny: LIME[1])
    f.pts(RED, (15, 12), (16, 12), (15, 13), (16, 13))      # the lubber mark
    line(f, 15, 18, 19, 15, INK)                            # the pointer
    f.pts(INK, (16, 18), (15, 19))
    # pilot lamp and switch in the upper corners, maker's plate below
    f.pts(GREEN, (7, 12), (8, 12))
    f.put(7, 13, (52, 120, 70))
    f.put(8, 13, (52, 120, 70))
    f.pts(INK, (23, 12), (24, 12), (23, 13))
    f.put(24, 13, STEEL[0])
    f.hline(13, 18, 27, BRASS[1])
    f.pts(BRASS[3], (18, 27))
    f.outline()
    return f


# --------------------------------------------------------- direction finder --

def direction_finder():
    """An olive receiver with the loop aerial standing on top, turning on a
    brass bearing scale."""
    f = Frame()
    # loop
    cx, cy = 15.5, 8.5
    for y in range(1, 16):
        for x in range(7, 25):
            dx, dy = x - cx, y - cy
            d = math.hypot(dx, dy)
            if 5.0 <= d <= 7.0:
                light = lit(dx / d, dy / d) * (1 if d > 6.0 else -0.6)
                f.put(x, y, STEEL[0] if light > 0.4 else STEEL[1] if light > -0.2 else STEEL[2] if light > -0.7 else STEEL[3])
    f.rect(15, 15, 16, 16, STEEL[2])                # mast
    f.put(15, 15, STEEL[0])
    f.hline(12, 19, 17, BRASS[1])                   # bearing scale
    f.pts(BRASS[0], (12, 17), (13, 17), (14, 17))
    f.pts(BRASS[4], (15, 17), (17, 17), (19, 17))
    # case
    x0, x1 = 4, 27
    f.rect(x0, 18, x1, 28, OLIVE[2])
    f.hline(x0, x1, 18, OLIVE[0])
    f.vline(x0, 18, 28, OLIVE[1])
    f.vline(x1, 19, 28, OLIVE[3])
    f.hline(x0, x1, 28, OLIVE[3])
    # tuning dial
    f.ellipse(10.5, 23.0, 3.6, 3.6, lambda x, y, nx, ny: INK)
    f.ellipse(10.5, 23.0, 2.6, 2.6, lambda x, y, nx, ny: LIME[0] if ny < 0.3 else LIME[2])
    f.pts(RED, (10, 21), (10, 22))
    f.pts(INK, (10, 23), (11, 23))
    # grille
    f.rect(16, 20, 24, 23, OLIVE[3])
    for y in (20, 22):
        f.hline(17, 23, y, INK)
    # knobs
    for kx in (17, 22):
        f.rect(kx, 25, kx + 1, 26, INK)
        f.put(kx, 25, STEEL[1])
    f.outline()
    return f


def states():
    return [('astrolabe', 1, [[astrolabe()]], 0),
            ('sextant', 1, [[sextant()]], 0),
            ('chronometer', 1, [[chronometer()]], 0),
            ('lodestone', 1, [[lodestone()]], 0),
            ('binnacle', 1, [[binnacle()]], 0),
            ('log_line', 1, [[log_line()]], 0),
            ('gyrocompass', 1, [[gyrocompass()]], 0),
            ('direction_finder', 1, [[direction_finder()]], 0)]


def preview(path):
    tiles = [over(frs[0][0]) for _, _, frs, _ in states()]
    preview_sheet(path, [('astrolabe, sextant, chronometer', tiles[:3]),
                         ('lodestone, binnacle, log_line, gyrocompass, direction_finder', tiles[3:])])


if __name__ == '__main__':
    run(((SHEET, states()),), preview, 'navigation instrument sheet')
