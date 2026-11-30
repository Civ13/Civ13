"""Hand-placed sprites for three navigation instruments: the medieval brass
mariner's astrolabe, the 18th century brass sextant and the marine chronometer
in its brass-bound box. Every pixel is placed by this script from a fixed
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

`--check` writes nothing and fails when the committed sheet differs from what
this script draws. `--preview <png>` writes an enlarged review sheet.
Released under Civ13 AGPL-3.0.
"""
import math
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from create_clay_lime_fire import Frame, OUT, TIMBER, IRON, LIME, grain  # noqa: E402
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


def states():
    return [('astrolabe', 1, [[astrolabe()]], 0),
            ('sextant', 1, [[sextant()]], 0),
            ('chronometer', 1, [[chronometer()]], 0)]


def preview(path):
    preview_sheet(path, [('astrolabe, sextant, chronometer', [over(frs[0][0]) for _, _, frs, _ in states()])])


if __name__ == '__main__':
    run(((SHEET, states()),), preview, 'navigation instrument sheet')
