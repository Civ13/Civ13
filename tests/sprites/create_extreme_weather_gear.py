"""Hand-placed 32px extreme-weather gear: polar expedition suit, overmitts and
insulated boots, an aluminized fire-proximity coat and hood, and a cooling
vest. Every pixel is placed by this script from a fixed palette (Pillow only);
no external or generated artwork.

Run with Pillow to reproduce
  icons/obj/clothing/extreme_weather.dmi          item icons
  icons/mob/extreme_weather.dmi                   worn, four directions
  icons/mob/items/lefthand_extreme_weather.dmi    held, four directions
  icons/mob/items/righthand_extreme_weather.dmi
The polar suit and proximity coat are drawn as wide as the oilskin coat so
they cover whatever is worn underneath. `--preview <png>` also writes a review
sheet. Released under Civ13 AGPL-3.0.
"""
import sys
from pathlib import Path
from PIL import Image

sys.path.insert(0, str(Path(__file__).resolve().parent))
from create_diving_gear import Frame, base_body, write_dmi  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]

# expedition nylon
O = [(255, 150, 84), (240, 98, 40), (202, 64, 26), (148, 42, 20), (70, 20, 12)]
# reflective panels
GR = [(170, 176, 186), (112, 118, 128), (74, 80, 90), (48, 52, 60), (22, 24, 30)]
# fur ruff
FUR = [(252, 246, 228), (228, 214, 186), (188, 170, 138), (132, 114, 88)]
# black overmitt shell
BK = [(96, 98, 106), (62, 64, 72), (40, 42, 50), (26, 27, 34), (10, 10, 14)]
# white rubber boots
WH = [(252, 252, 248), (226, 228, 226), (188, 192, 196), (140, 146, 154), (66, 72, 82)]
SOLE = [(70, 72, 78), (36, 38, 44), (14, 14, 18)]
# aluminized cloth
SV = [(232, 238, 246), (188, 198, 212), (144, 154, 172), (98, 108, 126), (44, 50, 64)]
GLINT = (255, 255, 255)
# tan-gold leather trim
GD = [(232, 190, 108), (190, 142, 66), (138, 98, 42), (82, 56, 24)]
# gold-coated visor
VIS = [(255, 240, 160), (244, 200, 76), (200, 142, 38), (132, 86, 20), (54, 34, 10)]
# cooling vest nylon and its ice packs
BL = [(150, 204, 240), (100, 166, 220), (66, 128, 190), (44, 92, 150), (20, 44, 84)]
ICE = [(240, 250, 255), (206, 232, 250)]
ZIP = (60, 64, 74)


def flip(f):
    """Mirror about the front view's centre column (x = 15)."""
    g = Frame()
    g.px = {(30 - x, y): c for (x, y), c in f.px.items() if 0 <= 30 - x < 32}
    return g


def over(*frames):
    g = Frame()
    for f in frames:
        g.px.update(f.px)
    return g


def sides(front, back, side):
    """S, N, E, W."""
    return [front, back, side, side.mirror()]


# The base body's hand pixels (r_human.dmi). Coats stop at the wrist and leave
# these open, the way the coats in icons/mob/suit.dmi do; gloves cover them.
HANDS_FRONT = [(x, y) for y in (18, 19, 20) for x in (7, 8, 9, 10, 20, 21, 22, 23)] + [(8, 21), (9, 21), (21, 21), (22, 21)]
# side view, facing east: the near hand hangs at the back, the far one shows ahead of the hip
HAND_NEAR = [(x, y) for y in (18, 19, 20) for x in (12, 13, 14, 15)] + [(13, 21), (14, 21)]
HAND_FAR = [(20, 18), (20, 19), (20, 20)]


def side_sleeve(f, ramp, edge):
    """The near sleeve in side view, over the base body's arm (x 11-14, y 11-17)
    and one pixel fuller, from the shoulder to the wrist."""
    f.part({12: (11, 14), 13: (10, 15), 14: (10, 15), 15: (10, 15), 16: (10, 15), 17: (10, 15)}, ramp)
    f.v(15, 13, 17, edge)                      # front seam, against the chest
    f.pts(edge, (11, 12), (14, 12))


def hand_gap(f, ramp, rim):
    """Open the near hand's place below the cuff and shade the cloth round it."""
    for p in HAND_NEAR:
        f.px.pop(p, None)
    for p in ((11, 18), (11, 19), (11, 20), (16, 18), (16, 19), (16, 20), (12, 21), (15, 21), (13, 22), (14, 22)):
        if p in f.px and f.px[p] != ramp[4]:
            f.put(p[0], p[1], rim)


# ---------------------------------------------------------------- polar suit

def polar_front(back=False):
    f = Frame()
    # body, drawn in at the hips where the hands hang, and legs puffy to the ankle
    f.part({11: (11, 19)} | {y: (9, 21) for y in range(12, 18)} | {y: (11, 19) for y in range(18, 22)}
           | {22: (10, 20), 23: (10, 20)} | {y: [(10, 14), (16, 20)] for y in range(24, 29)}, O)
    # sleeves
    for mirror in (False, True):
        g = Frame()
        # shoulder to wrist; the hand hangs below the cuff
        g.part({12: (7, 9), 13: (6, 9), 14: (5, 9), 15: (5, 9), 16: (5, 9), 17: (6, 9)}, O,
               'rl' if mirror else 'lr')
        g.h(13, 7, 8, GR[1]); g.pts(GR[0], (7, 13)); g.h(14, 6, 8, GR[2]); g.pts(GR[0], (6, 14))   # shoulder panel
        g.h(15, 6, 8, O[3])                                                                      # baffle
        g.h(17, 6, 9, GR[3]); g.pts(GR[1], (7, 17))                                              # knit cuff
        f.px.update((flip(g) if mirror else g).px)
    # shoulder yoke in reflective grey
    f.h(12, 10, 20, GR[2]); f.h(13, 10, 20, GR[1]); f.pts(GR[0], (10, 13), (11, 13), (12, 13), (19, 13))
    f.pts(GR[4], (9, 12), (21, 12)); f.h(14, 10, 20, GR[3])
    # quilted baffles across the body
    f.h(17, 10, 20, O[3]); f.h(20, 12, 18, O[3])
    for y in (18, 21):
        f.h(y, 12, 13, O[0])
    f.v(10, 15, 16, O[0]); f.v(20, 15, 16, O[3])
    f.h(23, 11, 19, O[3])
    # knee panels and leg baffles
    for x0 in (11, 17):
        f.h(25, x0, x0 + 2, GR[1]); f.h(26, x0, x0 + 2, GR[2]); f.pts(GR[0], (x0, 25))
    f.pts(O[3], (11, 28), (12, 28), (13, 28), (17, 28), (18, 28), (19, 28))
    # hood
    f.ball({1: (13, 17), 2: (11, 19), 3: (10, 20), 4: (10, 20), 5: (9, 21), 6: (9, 21), 7: (9, 21), 8: (9, 21),
            9: (10, 20), 10: (10, 20), 11: (11, 19)}, O, 12.5, 3.0, (1.8, 4.0, 6.5))
    if back:
        f.v(15, 2, 10, O[2]); f.h(7, 10, 20, O[3]); f.pts(O[0], (11, 4), (12, 3))
        # ruff seen past the hood's edge
        f.pts(FUR[1], (9, 5), (9, 6), (9, 7), (21, 5), (21, 6)); f.pts(FUR[2], (21, 7), (9, 8), (21, 8))
        f.v(15, 15, 22, O[2])
        f.h(11, 12, 18, O[3])
        return f
    # fur ruff round the face
    ring = [(13, 3), (14, 3), (15, 3), (16, 3), (17, 3), (12, 4), (18, 4), (11, 5), (19, 5), (11, 6), (19, 6), (11, 7),
            (19, 7), (11, 8), (19, 8), (12, 9), (18, 9), (13, 10), (14, 10), (15, 10), (16, 10), (17, 10)]
    for i, (x, y) in enumerate(ring):
        f.put(x, y, FUR[0] if x < 15 and y < 8 else FUR[2] if (x > 17 and y > 6) or y == 10 else FUR[1])
    f.pts(FUR[0], (12, 5), (13, 4), (14, 4)); f.pts(FUR[1], (15, 4), (16, 4), (17, 4), (18, 5), (12, 6), (12, 8))
    f.pts(FUR[2], (18, 6), (18, 8), (17, 9), (13, 9)); f.pts(FUR[3], (18, 10), (12, 10))
    for y, (x0, x1) in {5: (13, 17), 6: (13, 17), 7: (12, 18), 8: (13, 17), 9: (14, 16)}.items():
        for x in range(x0, x1 + 1):
            if f.px.get((x, y)) not in FUR:
                f.px.pop((x, y), None)                         # the face shows
    for p in ((12, 7), (18, 7)):
        f.put(p[0], p[1], FUR[1] if p[0] < 15 else FUR[2])
    # storm flap and zip
    f.v(15, 12, 23, ZIP); f.pts(GR[0], (15, 12)); f.v(16, 14, 22, O[3]); f.v(14, 15, 22, O[0])
    for y in (17, 20):
        f.put(14, y, O[2])
    # chest pocket
    f.h(15, 17, 19, O[3]); f.pts(GR[0], (11, 15), (12, 15))
    return f


def polar_side():
    f = Frame()
    f.part({23: (12, 18), 24: (12, 18), 25: (12, 18), 26: (12, 18), 27: (12, 18), 28: (12, 18)}, O)
    f.part({11: (12, 18)} | {y: (10, 20) for y in range(12, 23)}, O)
    f.h(12, 11, 19, GR[2]); f.h(13, 11, 19, GR[1]); f.pts(GR[0], (11, 13), (12, 13)); f.h(14, 11, 19, GR[3])
    for y in (17, 20):
        f.h(y, 11, 19, O[3])
    f.v(19, 15, 21, O[3]); f.v(20, 13, 22, O[4])
    for p in HAND_FAR:                                   # the far hand shows ahead of the hip
        f.px.pop(p, None)
    f.v(19, 18, 20, O[4])
    f.h(25, 13, 17, GR[1]); f.h(26, 13, 17, GR[2]); f.pts(GR[0], (13, 25)); f.h(28, 13, 17, O[3])
    f.h(23, 13, 17, O[3])
    # near sleeve, shoulder to wrist, with the hand below the knit cuff
    side_sleeve(f, O, O[3])
    f.h(12, 12, 13, GR[2]); f.h(13, 11, 14, GR[1]); f.h(14, 11, 14, GR[2]); f.pts(GR[0], (11, 13), (12, 13), (11, 14))
    f.pts(GR[4], (15, 13), (15, 14)); f.v(15, 15, 16, O[4])                 # the sleeve stands clear of the chest
    f.h(15, 11, 14, O[3]); f.pts(O[0], (11, 16), (12, 16))                  # baffle
    f.h(17, 11, 14, GR[3]); f.pts(GR[1], (12, 17)); f.pts(GR[4], (15, 17))  # knit cuff
    hand_gap(f, O, O[3])
    # hood, the face looking out past the ruff
    f.ball({1: (13, 17), 2: (11, 19), 3: (10, 20), 4: (10, 20), 5: (10, 19), 6: (10, 19), 7: (10, 19), 8: (10, 19),
            9: (10, 20), 10: (11, 20), 11: (12, 19)}, O, 12.5, 3.0, (1.8, 4.0, 6.5))
    f.h(7, 11, 16, O[3]); f.v(14, 2, 6, O[2])
    for x, y, k in ((18, 3, 1), (19, 3, 0), (20, 3, 1), (18, 4, 0), (19, 4, 0), (20, 4, 1), (17, 4, 2), (17, 5, 1),
                    (18, 5, 0), (17, 6, 1), (18, 6, 1), (17, 7, 2), (18, 7, 1), (17, 8, 2), (18, 8, 1), (17, 9, 3),
                    (18, 9, 1), (19, 9, 1), (20, 9, 2), (18, 10, 3), (19, 10, 2), (20, 10, 3)):
        f.put(x, y, FUR[k])
    for p in ((19, 5), (19, 6), (19, 7), (19, 8), (20, 5), (20, 6), (20, 7), (20, 8), (21, 7)):
        f.px.pop(p, None)
    return f


# ---------------------------------------------------------------- overmitts

def mitt(f, x0, y0, lit=True):
    """A chunky mitt, 5 wide and 5 tall, cuff at the top."""
    f.h(y0, x0, x0 + 4, O[1]); f.pts(O[0] if lit else O[2], (x0 + 1, y0)); f.pts(O[4], (x0, y0), (x0 + 4, y0))
    f.part({y0 + 1: (x0, x0 + 4), y0 + 2: (x0, x0 + 4), y0 + 3: (x0, x0 + 4), y0 + 4: (x0 + 1, x0 + 3)}, BK, 'flat')
    f.h(y0 + 1, x0 + 1, x0 + 3, BK[1]); f.h(y0 + 2, x0 + 1, x0 + 3, BK[2]); f.h(y0 + 3, x0 + 1, x0 + 3, BK[3])
    f.pts(BK[0], (x0 + 1, y0 + 1), (x0 + 1, y0 + 2))
    f.pts(O[1], (x0 + 3, y0 + 2))                                  # palm patch


def mittens_front(back=False):
    f = Frame()
    mitt(f, 6, 18); mitt(f, 20, 18, False)
    if back:
        f.pts(BK[2], (9, 20), (23, 20)); f.h(21, 7, 9, O[2]); f.h(21, 21, 23, O[2])
    return f


def mittens_side():
    f = Frame()
    mitt(f, 11, 18)                                  # over the near hand (x 12-15), a pixel fuller behind
    # far hand ahead of the hip
    f.pts(O[2], (20, 18)); f.pts(BK[2], (20, 19), (20, 20)); f.pts(BK[4], (20, 21), (21, 19), (21, 20))
    return f


# ---------------------------------------------------------------- bunny boots

def boots_front(back=False):
    f = Frame()
    for mirror in (False, True):
        g = Frame()
        g.part({25: (10, 14), 26: (10, 14), 27: (10, 14), 28: (10, 14), 29: (9, 14), 30: (9, 14)}, WH,
               'rl' if mirror else 'lr')
        g.h(31, 9, 14, SOLE[1]); g.pts(SOLE[2], (9, 31), (14, 31)); g.pts(SOLE[0], (11, 31))
        g.h(25, 10, 14, WH[3]); g.pts(WH[4], (10, 25), (14, 25))       # rolled top
        if back:
            g.v(12, 26, 30, WH[2]); g.pts(WH[3], (12, 28))             # heel seam and air valve
        else:
            g.pts(WH[3], (12, 26), (12, 27), (12, 28)); g.pts(WH[2], (11, 27), (13, 27))   # lacing
            g.h(29, 10, 13, WH[0]); g.h(30, 10, 13, WH[2])             # bulbous toe cap
        f.px.update((flip(g) if mirror else g).px)
    return f


def boots_side():
    f = Frame()
    f.part({25: (13, 17), 26: (13, 17), 27: (13, 17), 28: (13, 18), 29: (13, 20), 30: (13, 20)}, WH)
    f.h(25, 13, 17, WH[3]); f.pts(WH[4], (13, 25), (17, 25))
    f.h(31, 13, 20, SOLE[1]); f.pts(SOLE[2], (13, 31), (20, 31), (16, 31)); f.pts(SOLE[0], (14, 31), (18, 31))
    f.pts(WH[3], (17, 26), (17, 27)); f.pts(WH[0], (18, 29), (17, 29), (14, 27)); f.pts(WH[2], (16, 30), (17, 30), (18, 30))
    return f


# ---------------------------------------------------------------- proximity coat

def glint(f, points, mask=None):
    for x, y in points:
        if (x, y) in f.px and f.px[(x, y)] != SV[4]:
            f.put(x, y, SV[0])


def proximity_front(back=False):
    f = Frame()
    # skirt to the shins
    f.part({11: (11, 19)} | {y: (9, 21) for y in range(12, 18)} | {y: (11, 19) for y in range(18, 22)}   # in at the hands
           | {22: (9, 21), 23: (9, 21), 24: (8, 22), 25: (8, 22), 26: (8, 22), 27: (8, 22), 28: (8, 22)}, SV)
    f.h(20, 12, 18, SV[2]); f.h(21, 12, 18, SV[1])
    for mirror in (False, True):
        g = Frame()
        # shoulder to wrist; the hand hangs below the cuff
        g.part({12: (7, 9), 13: (6, 9), 14: (5, 9), 15: (5, 9), 16: (5, 9), 17: (5, 9)}, SV, 'rl' if mirror else 'lr')
        g.h(15, 6, 8, SV[3]); g.pts(SV[0], (6, 13), (6, 14), (7, 16))             # crumpled foil
        g.h(17, 6, 8, GD[1]); g.pts(GD[0], (6, 17)); g.pts(GD[2], (8, 17)); g.pts(GD[3], (5, 17), (9, 17))   # leather cuff
        f.px.update((flip(g) if mirror else g).px)
    # hard-edged foil folds: bright streaks beside dark creases
    for x, y0, y1 in ((10, 13, 16), (12, 18, 19), (12, 22, 27), (18, 15, 18)):
        f.v(x, y0, y1, SV[0])
    f.pts(GLINT, (10, 14), (10, 15), (10, 16), (12, 23), (12, 24), (18, 16), (18, 17), (11, 13), (6, 14), (7, 16), (23, 16))
    for x, y0, y1 in ((11, 15, 16), (13, 18, 19), (13, 23, 27), (20, 13, 16), (19, 23, 27), (9, 25, 27)):
        f.v(x, y0, y1, SV[3])
    f.pts(SV[3], (12, 14), (13, 15), (18, 20), (17, 21), (11, 24), (10, 25))
    f.pts(GLINT, (17, 14), (18, 13), (20, 24), (21, 25), (10, 23))
    # leather hem band
    f.h(28, 9, 21, GD[2]); f.h(27, 9, 21, GD[1]); f.pts(GD[0], (9, 27), (10, 27), (11, 27), (12, 27))
    f.pts(GD[3], (8, 27), (22, 27), (8, 28), (22, 28))
    if back:
        f.h(14, 10, 20, SV[3]); f.h(13, 10, 20, SV[1]); f.pts(SV[0], (10, 13), (11, 13), (12, 13), (13, 13))
        f.v(15, 15, 26, SV[2]); f.v(16, 15, 26, SV[3])
        f.h(11, 12, 18, GD[1]); f.pts(GD[0], (12, 11), (13, 11)); f.pts(GD[3], (11, 11), (19, 11))
        f.h(12, 11, 19, SV[1])
        return f
    # leather closure strip with snap hooks
    f.v(15, 13, 26, GD[1]); f.v(16, 13, 26, GD[2]); f.v(14, 13, 26, SV[1]); f.v(17, 13, 26, SV[3])
    for y in (15, 18, 21, 24):
        f.pts(SV[0], (15, y)); f.pts(GD[3], (16, y), (15, y + 1))
    # collar
    for x in range(14, 17):
        f.px.pop((x, 11), None)
    f.px.pop((15, 12), None)
    f.pts(GD[3], (13, 11), (17, 11), (14, 12), (16, 12)); f.pts(GD[0], (12, 11), (11, 12), (12, 12), (13, 12))
    f.pts(GD[1], (18, 11), (17, 12), (18, 12)); f.pts(GD[2], (19, 12))
    return f


def proximity_side():
    f = Frame()
    f.part({11: (12, 18)} | {y: (11, 19) for y in range(12, 24)} | {y: (10, 20) for y in range(24, 29)}, SV)
    f.v(12, 21, 26, SV[0]); f.pts(GLINT, (12, 22), (12, 23), (12, 13), (12, 14)); f.v(13, 22, 26, SV[3]); f.pts(SV[0], (17, 22), (11, 25)); f.pts(SV[3], (16, 22), (16, 23), (17, 24), (17, 25))
    f.v(19, 13, 26, GD[2]); f.v(18, 13, 26, GD[1]); f.pts(SV[0], (18, 15), (18, 18), (18, 21), (18, 24))
    f.h(27, 11, 19, GD[1]); f.h(28, 11, 19, GD[2]); f.pts(GD[0], (11, 27), (12, 27)); f.pts(GD[3], (10, 27), (20, 27), (10, 28), (20, 28))
    f.h(11, 13, 17, GD[1]); f.pts(GD[0], (13, 11)); f.pts(GD[3], (12, 11), (18, 11)); f.h(12, 12, 18, SV[1])
    f.pts(SV[0], (12, 12), (13, 12))
    # near sleeve, shoulder to wrist, with the hand below the leather cuff
    side_sleeve(f, SV, SV[3])
    f.pts(GLINT, (11, 13), (11, 14), (12, 16)); f.h(15, 11, 14, SV[3]); f.pts(SV[1], (12, 12), (13, 12))
    f.h(17, 11, 14, GD[1]); f.pts(GD[0], (11, 17)); f.pts(GD[2], (14, 17)); f.pts(GD[3], (10, 17), (15, 17))
    hand_gap(f, SV, SV[3])
    return f


# ---------------------------------------------------------------- proximity hood

def visor(f, rows):
    """Gold-coated window in a dark frame."""
    mask = f.part(rows, VIS, 'flat')
    for (x, y) in mask:
        if f.px[(x, y)] == VIS[4]:
            continue
        xs = [p[0] for p in mask if p[1] == y]
        t = (x - min(xs)) / max(max(xs) - min(xs), 1)
        ys = [p[1] for p in mask]
        k = 1 if t < 0.45 else 2 if t < 0.8 else 3
        if y == max(ys) - 1:
            k = min(k + 1, 3)
        f.put(x, y, VIS[k])


def hood_front(back=False):
    f = Frame()
    # cape over the shoulders
    f.part({10: (10, 20), 11: (9, 21), 12: (8, 22), 13: (7, 23), 14: (7, 23)}, SV)
    f.ball({1: (12, 18), 2: (11, 19), 3: (10, 20), 4: (10, 20), 5: (10, 20), 6: (10, 20), 7: (10, 20), 8: (10, 20),
            9: (10, 20), 10: (11, 19)}, SV, 12.5, 3.0, (1.6, 3.6, 6.2))
    f.h(14, 8, 22, GD[1]); f.pts(GD[0], (8, 14), (9, 14), (10, 14)); f.pts(GD[2], (20, 14), (21, 14), (22, 14))
    f.pts(GD[3], (7, 14), (23, 14))
    f.pts(SV[0], (9, 12), (10, 12), (9, 13), (12, 11)); f.pts(SV[3], (19, 12), (20, 12), (21, 13), (18, 11), (13, 12), (14, 13))
    f.h(10, 11, 19, SV[3])
    if back:
        f.v(15, 2, 13, SV[2]); f.v(16, 3, 13, SV[3]); f.pts(GLINT, (12, 3), (13, 2)); f.pts(SV[0], (11, 5), (11, 6))
        f.h(6, 11, 14, SV[1])
        return f
    visor(f, {4: (12, 18), 5: (11, 19), 6: (11, 19), 7: (11, 19), 8: (11, 19), 9: (12, 18)})
    f.pts(VIS[0], (12, 5), (13, 5), (12, 6)); f.pts(VIS[1], (14, 5), (13, 6))                # reflection
    f.pts(GLINT, (13, 2), (14, 2), (12, 3), (9, 12))
    return f


def hood_side():
    f = Frame()
    f.part({10: (11, 19), 11: (10, 20), 12: (10, 20), 13: (9, 21), 14: (9, 21)}, SV)
    f.ball({1: (13, 18), 2: (12, 19), 3: (11, 20), 4: (11, 21), 5: (11, 21), 6: (11, 21), 7: (11, 21), 8: (11, 21),
            9: (11, 21), 10: (12, 20)}, SV, 13.5, 3.0, (1.6, 3.6, 6.2))
    f.h(14, 10, 20, GD[1]); f.pts(GD[0], (10, 14), (11, 14)); f.pts(GD[2], (19, 14), (20, 14)); f.pts(GD[3], (9, 14), (21, 14))
    f.pts(SV[0], (11, 12), (12, 12), (11, 13)); f.pts(SV[3], (18, 12), (19, 13), (14, 12), (15, 13))
    f.h(10, 12, 19, SV[3]); f.v(14, 2, 9, SV[2])
    visor(f, {4: (18, 21), 5: (17, 21), 6: (17, 21), 7: (17, 21), 8: (17, 21), 9: (18, 21)})
    f.pts(VIS[0], (18, 5), (18, 6)); f.pts(VIS[1], (19, 5)); f.pts(GLINT, (13, 2), (14, 2), (12, 3))
    return f


# ---------------------------------------------------------------- cooling vest

def pocket(f, x0, y0, w=3, h=3):
    """An ice-pack pocket: pale outline, the pack showing through the mesh."""
    for x in range(x0, x0 + w):
        for y in range(y0, y0 + h):
            rim = x in (x0, x0 + w - 1) or y in (y0, y0 + h - 1)
            f.put(x, y, ICE[0] if rim else BL[1])
    f.put(x0 + w - 1, y0 + h - 1, ICE[1]); f.put(x0 + w - 1, y0, ICE[1])


def vest_front(back=False):
    f = Frame()
    # the chest panel stops short of the arms; below the wrists it is as narrow as the hips, clear of the hands
    f.part({11: [(11, 13), (17, 19)], 12: [(11, 13), (17, 19)], 13: (10, 20), 14: (10, 20), 15: (10, 20), 16: (10, 20),
            17: (10, 20), 18: (11, 19), 19: (11, 19), 20: (11, 19), 21: (11, 19)}, BL)
    if back:
        f.h(12, 11, 19, BL[2]); f.h(11, 12, 18, BL[2]); f.pts(BL[4], (11, 11), (19, 11), (12, 11), (18, 11))
        f.h(11, 13, 17, BL[4]); f.h(12, 12, 18, BL[1]); f.pts(BL[4], (11, 12), (19, 12))
        pocket(f, 11, 14, 4, 3); pocket(f, 16, 14, 4, 3); pocket(f, 12, 18, 3, 3); pocket(f, 16, 18, 3, 3)
        f.h(17, 11, 19, BL[3])
        return f
    f.pts(BL[4], (14, 13), (16, 13), (15, 14)); f.px.pop((15, 13), None)           # open neck
    pocket(f, 11, 15); pocket(f, 17, 15); pocket(f, 12, 18, 2, 3); pocket(f, 17, 18, 2, 3)
    f.v(15, 15, 20, ZIP); f.pts(GR[0], (15, 15)); f.v(14, 15, 20, BL[0]); f.v(16, 15, 20, BL[3])
    f.h(21, 11, 19, BL[3])
    return f


def vest_side():
    f = Frame()
    # Sleeveless: the near arm (x 11-14) and its hand (x 12-15, y 18-21) hang
    # in front of the vest's side, so the vest shows only ahead of them, with
    # its strap over the shoulder.
    f.part({11: (12, 16), 12: (15, 19), 13: (15, 20), 14: (15, 20), 15: (15, 20), 16: (15, 20), 17: (15, 20),
            18: (16, 19), 19: (16, 19), 20: (16, 19), 21: (15, 19)}, BL)
    f.h(11, 13, 15, BL[1]); f.pts(BL[0], (13, 11))          # shoulder strap
    f.v(15, 12, 17, BL[4])                                  # armhole edge behind the arm
    pocket(f, 16, 14, 3, 3)
    f.h(18, 17, 18, BL[2]); f.h(19, 17, 18, ICE[0]); f.h(20, 17, 18, ICE[1])    # lower pocket, cut by the hand
    f.v(19, 13, 20, ZIP)
    return f


# ---------------------------------------------------------------- item icons

def outline(f, colour):
    add = {}
    for (x, y) in f.px:
        for n in ((x - 1, y), (x + 1, y), (x, y - 1), (x, y + 1)):
            if n not in f.px:
                add[n] = colour
    for p, c in add.items():
        f.put(p[0], p[1], c)
    return f


def polar_item():
    f = polar_front().shift(0, 1)
    # empty hood: dark lining where the face would be
    for y, (x0, x1) in {6: (13, 17), 7: (13, 17), 8: (12, 18), 9: (13, 17), 10: (14, 16)}.items():
        for x in range(x0, x1 + 1):
            if (x, y) not in f.px:
                f.put(x, y, O[4] if (x + y) % 3 else O[3])
    return f


def mittens_item():
    f = Frame()
    for x0, y0 in ((4, 6), (17, 9)):
        f.part({0: (2, 8), 1: (2, 8), 2: (2, 8), 3: (2, 8)} and
               {y0 + y: (x0 + a, x0 + b) for y, (a, b) in {0: (1, 8), 1: (1, 8), 2: (1, 8), 3: (1, 8)}.items()}, O)
        f.h(y0 + 1, x0 + 2, x0 + 7, GR[1]); f.pts(GR[0], (x0 + 2, y0 + 1), (x0 + 3, y0 + 1))      # cinch strap
        body = {4: (1, 8), 5: (0, 9), 6: (0, 10), 7: (0, 11), 8: (0, 11), 9: (0, 11), 10: (0, 10), 11: (0, 9), 12: (0, 9),
                13: (0, 9), 14: (1, 8), 15: (2, 7)}
        f.part({y0 + y: (x0 + a, x0 + b) for y, (a, b) in body.items()}, BK)
        # orange palm patch and thumb seam
        f.part({y0 + y: (x0 + 3, x0 + 6) for y in range(8, 13)}, O, 'flat')
        f.pts(O[0], (x0 + 4, y0 + 9), (x0 + 4, y0 + 10)); f.pts(BK[4], (x0 + 9, y0 + 10), (x0 + 8, y0 + 10))
        f.pts(BK[0], (x0 + 1, y0 + 6), (x0 + 1, y0 + 7), (x0 + 2, y0 + 5))
    return f


def boots_item():
    f = Frame()
    for x0, y0, in ((2, 3), (13, 8)):
        shaft = {0: (1, 8), 1: (0, 9), 2: (1, 8), 3: (1, 8), 4: (1, 8), 5: (1, 8), 6: (1, 8), 7: (1, 8), 8: (1, 9),
                 9: (1, 11), 10: (0, 14), 11: (0, 15), 12: (0, 16), 13: (0, 16), 14: (0, 16), 15: (0, 16)}
        f.part({y0 + y: (x0 + a, x0 + b) for y, (a, b) in shaft.items()}, WH)
        f.h(y0 + 1, x0 + 1, x0 + 8, WH[3]); f.h(y0, x0 + 2, x0 + 7, WH[2])              # rolled top
        f.h(y0 + 16, x0, x0 + 16, SOLE[1]); f.h(y0 + 17, x0, x0 + 16, SOLE[2]); f.pts(SOLE[0], (x0 + 2, y0 + 16), (x0 + 3, y0 + 16), (x0 + 10, y0 + 16))
        f.h(y0 + 15, x0 + 1, x0 + 15, WH[3])
        for i in range(4):                                                              # lacing up the instep
            f.pts(WH[3], (x0 + 7 + i, y0 + 8 + i // 2), (x0 + 6, y0 + 3 + i * 1))
        f.pts(WH[0], (x0 + 12, y0 + 11), (x0 + 13, y0 + 11), (x0 + 13, y0 + 12), (x0 + 3, y0 + 4), (x0 + 3, y0 + 5))
        f.pts(GR[2], (x0 + 2, y0 + 7)); f.pts(GR[4], (x0 + 2, y0 + 8))                  # air valve
    return f


def hood_item():
    return hood_front().shift(0, 8)


def vest_item():
    f = Frame()
    rows = {4: [(8, 11), (19, 22)], 5: [(7, 12), (18, 23)], 6: [(7, 12), (18, 23)], 7: [(7, 13), (17, 23)],
            8: [(7, 13), (17, 23)], 9: (6, 24), 10: (6, 24)}
    rows.update({y: (6, 24) for y in range(11, 26)})
    f.part(rows, BL)
    f.pts(BL[4], (14, 9), (16, 9), (15, 10)); f.px.pop((15, 9), None)
    for x0, y0 in ((8, 12), (17, 12), (8, 19), (17, 19)):
        pocket(f, x0, y0, 6, 5)
        f.h(y0 + 2, x0 + 1, x0 + 4, ICE[1]); f.pts(ICE[0], (x0 + 1, y0 + 1), (x0 + 2, y0 + 1))
    f.v(15, 11, 24, ZIP); f.pts(GR[0], (15, 11)); f.v(14, 11, 24, BL[0]); f.v(16, 11, 24, BL[3])
    f.h(25, 7, 23, BL[4]); f.h(24, 7, 23, BL[3])
    return f


# ---------------------------------------------------------------- held

def bundle(ramp, x, band=None):
    """A folded garment in the hand."""
    f = Frame()
    f.part({17: (x - 1, x + 1), 18: (x - 2, x + 2), 19: (x - 2, x + 2), 20: (x - 2, x + 2), 21: (x - 2, x + 2),
            22: (x - 1, x + 2), 23: (x - 1, x + 1)}, ramp)
    f.h(20, x - 1, x + 1, ramp[3]); f.pts(ramp[0], (x - 1, 18), (x, 18)); f.pts(ramp[2], (x, 22))
    if band:
        f.h(21, x - 1, x + 1, band[0]); f.pts(band[1], (x + 1, 21))
    return f


def held_polar(x):
    f = bundle(O, x, (GR[1], GR[2]))
    f.pts(FUR[0], (x - 1, 17), (x, 17)); f.pts(FUR[2], (x + 1, 17))
    return f


def held_mittens(x):
    f = Frame()
    f.h(18, x - 1, x + 1, O[1]); f.pts(O[4], (x - 2, 18), (x + 2, 18))
    f.part({19: (x - 2, x + 2), 20: (x - 2, x + 2), 21: (x - 2, x + 2), 22: (x - 1, x + 1)}, BK, 'flat')
    f.pts(BK[0], (x - 1, 19), (x - 1, 20)); f.pts(O[1], (x + 1, 20)); f.pts(BK[3], (x, 21), (x + 1, 21))
    return f


def held_boots(x):
    f = Frame()
    f.part({18: (x - 1, x + 1), 19: (x - 1, x + 1), 20: (x - 1, x + 1), 21: (x - 1, x + 2), 22: (x - 1, x + 3)}, WH)
    f.h(18, x - 1, x + 1, WH[3]); f.pts(WH[4], (x - 1, 18), (x + 1, 18))
    f.h(23, x - 1, x + 3, SOLE[1]); f.pts(SOLE[2], (x - 1, 23), (x + 3, 23))
    return f


def held_hood(x):
    f = Frame()
    f.ball({17: (x - 1, x + 1), 18: (x - 2, x + 2), 19: (x - 2, x + 2), 20: (x - 2, x + 2), 21: (x - 2, x + 2),
            22: (x - 3, x + 3)}, SV, x - 1, 18, (1.2, 2.4, 4.0))
    f.h(22, x - 2, x + 2, GD[1]); f.h(19, x - 1, x + 1, VIS[1]); f.h(20, x - 1, x + 1, VIS[2]); f.pts(VIS[0], (x - 1, 19))
    return f


def held_proximity(x):
    f = bundle(SV, x, (GD[1], GD[2]))
    f.pts(SV[0], (x - 1, 19), (x, 19))
    return f


def held_vest(x):
    f = bundle(BL, x)
    f.pts(ICE[0], (x - 1, 19), (x, 19), (x - 1, 21), (x, 21))
    return f


def four(make, s=21, n=9, e=16, w=13):
    """Left-hand frames S, N, E, W for a maker taking the hand's column."""
    return [make(s), make(n), make(e), make(w)]


def right_of(left):
    return [flip(left[0]), flip(left[1]), flip(left[3]), flip(left[2])]


# ---------------------------------------------------------------- sheets

WORN = {
    'polar_suit': sides(polar_front(), polar_front(True), polar_side()),
    'polar_mittens': sides(mittens_front(), mittens_front(True), mittens_side()),
    'polar_boots': sides(boots_front(), boots_front(True), boots_side()),
    'proximity_suit': sides(proximity_front(), proximity_front(True), proximity_side()),
    'proximity_hood': sides(hood_front(), hood_front(True), hood_side()),
    'cooling_vest_mob': sides(vest_front(), vest_front(True), vest_side()),
}
WORN['cooling_vest'] = WORN['cooling_vest_mob']
ITEMS = {
    'polar_suit': polar_item(),
    'polar_mittens': mittens_item(),
    'polar_boots': boots_item(),
    'proximity_suit': proximity_front().shift(0, -4),
    'proximity_hood': hood_item(),
    'cooling_vest': vest_item(),
}
HELD_L = {
    'polar_suit': four(held_polar),
    'polar_mittens': four(held_mittens),
    'polar_boots': four(held_boots),
    'proximity_suit': four(held_proximity),
    'proximity_hood': four(held_hood),
    'cooling_vest': four(held_vest),
}
HELD_R = {name: right_of(frames) for name, frames in HELD_L.items()}


def clothing(direction, path, name):
    """One direction of an existing worn state, to show gear over."""
    sheet = Image.open(ROOT / path)
    order = []
    for line in sheet.info.get('Description', '').split('\n'):
        line = line.strip()
        if line.startswith('state = '):
            order.append([line[9:-1], 1, 1])
        elif line.startswith('dirs = '):
            order[-1][1] = int(line[7:])
        elif line.startswith('frames = '):
            order[-1][2] = int(line[9:])
    index = 0
    for state, dirs, frames in order:
        if state == name:
            break
        index += dirs * frames
    else:
        return Image.new('RGBA', (32, 32))
    sheet = sheet.convert('RGBA')
    cols = sheet.width // 32
    i = index + (direction if dirs > 1 else 0)
    return sheet.crop(((i % cols) * 32, (i // cols) * 32, (i % cols) * 32 + 32, (i // cols) * 32 + 32))


UNDER = ('icons/mob/uniform.dmi', 'us_uni')


def write_preview(path, scale=6):
    """Review sheet: each worn state and the full outfits in four directions,
    held bundles, item icons, then everything again at 1x."""
    cell = 32 * scale
    bg, bg2 = (74, 96, 74, 255), (66, 88, 68, 255)
    # (uniform underneath, worn states in layer order)
    figures = [
        (False, ('polar_suit',)),
        (False, ('polar_boots', 'polar_mittens')),
        (False, ('polar_boots', 'polar_mittens', 'polar_suit')),
        (False, ('proximity_suit',)),
        (False, ('proximity_hood',)),
        (False, ('proximity_suit', 'proximity_hood')),
        (True, ('cooling_vest_mob',)),
        (True, ('polar_suit',)),
    ]
    held = list(HELD_L)
    rows = len(figures) + 1
    small = Image.new('RGBA', (32 * 8, 32 * (rows + 1)), bg)
    for row, (uniform, worn) in enumerate(figures):
        for direction in range(4):
            figure = Image.new('RGBA', (32, 32))
            figure.alpha_composite(base_body(direction))
            if uniform:
                figure.alpha_composite(clothing(direction, *UNDER))
            for state in worn:
                figure.alpha_composite(WORN[state][direction].image())
            small.alpha_composite(figure, (direction * 32, row * 32))
    # held bundles: left hand facing each way, then both hands
    for i, state in enumerate(held):
        for j, (direction, sheet) in enumerate(((0, HELD_L), (1, HELD_L), (2, HELD_L), (3, HELD_R))):
            figure = Image.new('RGBA', (32, 32))
            figure.alpha_composite(base_body(direction))
            figure.alpha_composite(sheet[state][direction].image())
            small.alpha_composite(figure, ((4 + j) * 32, i * 32))
    for i, name in enumerate(ITEMS):
        tile = Image.new('RGBA', (32, 32), bg2)
        tile.alpha_composite(ITEMS[name].image())
        small.alpha_composite(tile, (i * 32, len(figures) * 32))
    big = small.resize((small.width * scale, small.height * scale), Image.NEAREST)
    sheet = Image.new('RGBA', (big.width + small.width + 16, big.height), (40, 52, 42, 255))
    sheet.alpha_composite(big)
    sheet.alpha_composite(small, (big.width + 8, 8))
    sheet.convert('RGB').save(path)


def main():
    write_dmi(ROOT / 'icons/obj/clothing/extreme_weather.dmi', ITEMS, 1)
    write_dmi(ROOT / 'icons/mob/extreme_weather.dmi', WORN, 4)
    write_dmi(ROOT / 'icons/mob/items/lefthand_extreme_weather.dmi', HELD_L, 4)
    write_dmi(ROOT / 'icons/mob/items/righthand_extreme_weather.dmi', HELD_R, 4)
    if '--preview' in sys.argv[1:-1]:
        write_preview(sys.argv[sys.argv.index('--preview') + 1])


if __name__ == '__main__':
    main()
