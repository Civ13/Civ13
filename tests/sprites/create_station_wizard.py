"""Hand-placed 32px art for the Station Crew Wizard: the robe and hat, the
spellbook, the scroll of passage, the mending draught, the spell buttons and
what the spells put into the world. Every pixel is placed by this script from a
fixed palette (Pillow only); no external or generated artwork.

Run with Pillow to reproduce
  icons/obj/wizard.dmi                   item icons
  icons/mob/wizard.dmi                   robe and hat worn, four directions
  icons/mob/items/lefthand_wizard.dmi    held, four directions
  icons/mob/items/righthand_wizard.dmi
  icons/mob/wizard_spells.dmi            spell buttons
  icons/effects/wizard_magic.dmi         spell effects and the den's circle
  UI/images/wizard_book.png              the pictures in the spellbook window
The robe is one pixel wider than a tunic so it covers one, and leaves both
hands bare below its sleeves. `--preview <png>` also writes a review sheet.
Released under Civ13 AGPL-3.0.
"""
import math
import sys
from pathlib import Path
from PIL import Image, PngImagePlugin

sys.path.insert(0, str(Path(__file__).resolve().parent))
from create_diving_gear import Frame, base_body  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]

# midnight blue cloth
R = [(98, 120, 200), (66, 84, 160), (46, 58, 122), (32, 40, 90), (14, 18, 46)]
# silver thread
V = [(240, 244, 252), (192, 202, 220), (138, 150, 176), (84, 94, 120), (38, 44, 64)]
# rope belt, brass
B = [(240, 212, 130), (206, 166, 82), (156, 116, 52), (104, 72, 32), (50, 32, 16)]
# vellum
P = [(250, 238, 206), (228, 206, 160), (190, 160, 112), (140, 110, 72), (70, 50, 32)]
# fire
F = [(255, 250, 206), (255, 216, 104), (248, 150, 48), (214, 82, 30), (124, 34, 22)]
# starlight
L = [(255, 255, 255), (208, 228, 255), (142, 182, 250), (84, 120, 210), (40, 54, 120)]
# green draught
G = [(222, 255, 200), (150, 232, 120), (88, 184, 80), (46, 120, 58), (18, 54, 30)]
# violet
M = [(236, 208, 255), (190, 142, 246), (138, 88, 206), (90, 52, 146), (42, 22, 74)]
# grey stone, smoke and steel
S = [(230, 232, 238), (186, 190, 200), (140, 144, 156), (96, 100, 112), (44, 46, 56)]
# skin of a fist
K = [(255, 214, 178), (240, 180, 138), (206, 138, 98), (160, 98, 68), (84, 46, 32)]
# lightning
Y = [(255, 255, 220), (255, 240, 120), (240, 200, 50), (180, 130, 30), (80, 54, 18)]


class Art(Frame):
    """A frame whose colours may carry an alpha, with a few more tools."""

    def image(self):
        im = Image.new('RGBA', (32, 32))
        for (x, y), c in self.px.items():
            im.putpixel((x, y), c if len(c) == 4 else c + (255,))
        return im

    def flip(self):
        """Mirror about the body's centre column (x = 15)."""
        f = Art()
        f.px = {(30 - x, y): c for (x, y), c in self.px.items() if 0 <= 30 - x < 32}
        return f

    def west(self):
        """An east-facing frame turned west: the bodies mirror about the tile's middle."""
        f = Art()
        f.px = {(31 - x, y): c for (x, y), c in self.px.items()}
        return f

    def moved(self, dx, dy):
        f = Art()
        for (x, y), c in self.px.items():
            f.put(x + dx, y + dy, c)
        return f

    def cut(self, *points):
        for p in points:
            self.px.pop(p, None)

    def line(self, x0, y0, x1, y1, c):
        n = max(abs(x1 - x0), abs(y1 - y0), 1)
        for i in range(n + 1):
            self.put(round(x0 + (x1 - x0) * i / n), round(y0 + (y1 - y0) * i / n), c)

    def outline(self, c, around=None):
        solid = set(around or self.px)
        for (x, y) in solid:
            for n in ((x - 1, y), (x + 1, y), (x, y - 1), (x, y + 1)):
                if n not in self.px:
                    self.put(n[0], n[1], c)
        return self

    def disc(self, cx, cy, r, ramp, lx=None, ly=None):
        """A lit ball: brightest at (lx, ly)."""
        lx = cx - r * 0.35 if lx is None else lx
        ly = cy - r * 0.35 if ly is None else ly
        for y in range(32):
            for x in range(32):
                if math.hypot(x - cx, y - cy) <= r:
                    d = math.hypot(x - lx, y - ly) / (r * 1.35)
                    self.put(x, y, ramp[min(int(d * 4), 3)])
        return self

    def star(self, x, y, ramp=V, big=False):
        """A sewn star: a cross of silver, with rays when big."""
        self.pts(ramp[1], (x - 1, y), (x + 1, y), (x, y - 1), (x, y + 1))
        self.put(x, y, ramp[0])
        if big:
            self.pts(ramp[2], (x - 2, y), (x + 2, y), (x, y - 2), (x, y + 2))
        return self


# ---------------------------------------------------------------- robe worn

def robe_front(back=False):
    f = Art()
    # skirt, falling to the ankles
    f.part({y: (10, 20) for y in range(18, 21)} | {21: (9, 21), 22: (9, 21), 23: (9, 21), 24: (8, 22), 25: (8, 22),
           26: (8, 22), 27: (7, 23), 28: (7, 23), 29: (8, 22)}, R)
    # body and shoulders
    f.part({10: (11, 19), 11: (10, 20), 12: (9, 21), 13: (9, 21), 14: (9, 21), 15: (9, 21), 16: (9, 21), 17: (9, 21),
            18: (10, 20), 19: (10, 20), 20: (10, 20)}, R)
    for y in range(18, 21):
        f.put(10, y, R[4]); f.put(20, y, R[4])
    f.h(20, 11, 19, R[2])
    # wide sleeves opening over the hands
    for right in (False, True):
        g = Art()
        g.part({12: (7, 9), 13: (6, 10), 14: (6, 10), 15: (6, 10), 16: (5, 10), 17: (5, 10), 18: (5, 10)}, R, 'lr' if not right else 'rl')
        g.h(17, 6, 9, V[1] if not right else V[2])            # silver edge
        g.h(18, 6, 9, R[4])
        f.px.update((g.flip() if right else g).px)
    # folds of the skirt
    for x, y0, k in ((11, 22, 0), (13, 24, 3), (17, 23, 3), (19, 22, 3)):
        f.v(x, y0, 27, R[k])
    f.h(28, 8, 22, V[2]); f.pts(V[0], (9, 28), (11, 28), (13, 28)); f.pts(V[3], (20, 28), (21, 28), (22, 28))
    f.put(7, 28, R[4]); f.put(23, 28, R[4])
    # rope belt
    f.h(20, 11, 19, B[1]); f.pts(B[0], (12, 20), (14, 20)); f.pts(B[2], (17, 20), (19, 20)); f.h(21, 11, 19, R[4])
    if back:
        f.h(10, 13, 17, R[1]); f.v(15, 12, 18, R[2])
        f.star(15, 15, V, True)
        f.star(12, 25); f.star(18, 24)
        return f
    f.pts(B[2], (13, 21), (13, 22), (13, 23)); f.pts(B[1], (12, 21), (12, 22)); f.put(13, 24, B[1])
    # neck, turned back in silver
    f.cut((14, 10), (15, 10), (16, 10), (15, 11))
    f.pts(V[1], (13, 10), (14, 11), (15, 12)); f.pts(V[2], (17, 10), (16, 11))
    # stars sewn down the front
    f.star(15, 15, V, True)
    f.star(17, 24); f.pts(V[2], (11, 14), (19, 13), (10, 25), (15, 26), (20, 27))
    return f


def robe_side():
    f = Art()
    f.part({10: (12, 18), 11: (11, 19), 12: (11, 19), 13: (11, 19), 14: (11, 19), 15: (11, 19), 16: (11, 19), 17: (11, 19),
            18: (11, 19), 19: (11, 19), 20: (11, 19), 21: (11, 20), 22: (10, 20), 23: (10, 20), 24: (10, 20), 25: (9, 21),
            26: (9, 21), 27: (9, 21), 28: (9, 21), 29: (10, 21)}, R)
    for x, y0, k in ((12, 23, 0), (15, 24, 3), (18, 23, 3)):
        f.v(x, y0, 27, R[k])
    f.h(28, 10, 20, V[2]); f.pts(V[0], (11, 28), (13, 28)); f.pts(V[3], (19, 28), (20, 28))
    f.h(20, 12, 18, B[1]); f.pts(B[0], (17, 20)); f.h(21, 12, 18, R[4])
    f.pts(V[1], (17, 10), (18, 11)); f.pts(V[2], (18, 13), (18, 15), (18, 18), (17, 25)); f.star(12, 25)
    # the near arm: one whole sleeve, its mouth over the hand
    f.part({11: (12, 15), 12: (11, 16), 13: (11, 16), 14: (11, 16), 15: (11, 17), 16: (11, 17), 17: (11, 17), 18: (12, 17)}, R)
    f.h(17, 12, 16, V[1]); f.pts(V[2], (16, 17)); f.h(18, 12, 17, R[4]); f.pts(V[2], (13, 14))
    f.pts(R[3], (16, 14), (16, 15), (16, 16))
    # the near hand, bare
    f.cut((13, 19), (14, 19), (15, 19), (12, 20), (13, 20), (14, 20), (15, 20), (13, 21), (14, 21))
    f.pts(R[4], (12, 19), (16, 19), (16, 20), (15, 21))
    # and the far one before it
    f.cut((20, 18), (20, 19), (20, 20))
    return f


# ---------------------------------------------------------------- hat worn

def hat_front(back=False):
    f = Art()
    # brim, wide and drooping at the ends
    f.part({5: (8, 22), 6: (6, 24), 7: [(6, 9), (21, 24)]} if not back else {5: (8, 22), 6: (6, 24), 7: (7, 23)}, R, 'flat')
    f.h(5, 9, 21, R[1]); f.pts(R[0], (9, 5), (10, 5), (11, 5), (7, 6), (8, 6)); f.pts(R[2], (19, 5), (20, 5), (21, 5))
    f.h(6, 10, 20, R[4]) if not back else f.h(6, 8, 22, R[2])
    # crown, bent over at the tip
    f.part({0: (17, 21), 1: (14, 22), 2: (12, 19), 3: (11, 19), 4: (11, 19), 5: (11, 19)}, R)
    f.pts(R[1], (18, 0), (19, 0)); f.pts(R[0], (14, 2), (13, 3)); f.pts(R[2], (17, 2), (18, 3))
    f.pts(R[4], (17, 0), (20, 0), (21, 0), (22, 1), (21, 1), (20, 1))
    f.pts(R[1], (18, 1), (19, 1)); f.pts(R[2], (20, 1))
    # silver band and star
    f.h(4, 12, 18, V[1]); f.pts(V[0], (13, 4), (14, 4)); f.pts(V[2], (17, 4), (18, 4)); f.h(5, 11, 19, R[4])
    if not back:
        f.pts(V[0], (15, 3), (15, 4)); f.pts(V[1], (15, 2), (14, 3), (16, 3))
    return f


def hat_side():
    f = Art()
    f.part({5: (8, 23), 6: (6, 25), 7: (6, 9)}, R, 'flat')
    f.h(5, 9, 22, R[1]); f.pts(R[0], (9, 5), (10, 5), (8, 6)); f.pts(R[2], (20, 5), (21, 5), (22, 5)); f.h(6, 10, 23, R[4])
    f.part({0: (9, 13), 1: (8, 16), 2: (11, 18), 3: (11, 19), 4: (11, 19), 5: (11, 19)}, R)
    f.pts(R[1], (10, 0), (11, 0)); f.pts(R[0], (13, 2), (12, 3)); f.pts(R[2], (9, 1), (16, 2), (17, 3)); f.pts(R[1], (10, 1), (11, 1), (12, 1))
    f.h(4, 12, 18, V[1]); f.pts(V[0], (13, 4), (14, 4)); f.pts(V[2], (17, 4), (18, 4)); f.h(5, 11, 19, R[4])
    f.pts(V[1], (18, 3))
    return f


# ---------------------------------------------------------------- items

def item_robe():
    return robe_front().moved(1, -4)


def item_hat():
    f = Art()
    f.part({22: (5, 26), 23: (2, 29), 24: (2, 29), 25: (4, 27), 26: (9, 22)}, R, 'flat')
    f.h(23, 5, 26, R[1]); f.h(23, 5, 12, R[0]); f.h(24, 4, 27, R[2]); f.h(25, 8, 23, R[3])
    f.part({5: (19, 24), 6: (17, 27), 7: (16, 28), 8: (15, 23), 9: (15, 22), 10: (14, 22), 11: (14, 22), 12: (13, 22),
            13: (13, 22), 14: (12, 22), 15: (12, 22), 16: (11, 22), 17: (11, 22), 18: (10, 22), 19: (10, 22), 20: (9, 22),
            21: (9, 22), 22: (8, 23), 23: (8, 23)}, R)
    f.pts(R[4], (24, 8), (25, 8), (26, 8), (27, 8)); f.pts(R[1], (24, 7), (25, 7)); f.pts(R[2], (26, 7))
    # creases where it bends
    f.line(17, 9, 21, 10, R[3]); f.line(15, 13, 18, 14, R[3]); f.line(14, 14, 16, 15, R[2])
    # band
    f.h(20, 10, 21, V[1]); f.h(21, 10, 21, V[2]); f.h(20, 11, 14, V[0]); f.h(21, 18, 21, V[3]); f.h(22, 9, 22, R[4])
    f.star(15, 17, V, True); f.pts(V[2], (19, 13), (12, 18), (20, 17), (18, 11))
    return f


def item_scroll():
    f = Art()
    # a rolled sheet lying at a slant
    for i in range(19):
        x, y = 5 + i, 24 - i
        f.pts(P[0], (x, y - 3), (x + 1, y - 3)); f.pts(P[1], (x, y - 2), (x + 1, y - 2), (x + 1, y - 1)); f.pts(P[2], (x + 1, y), (x + 2, y), (x + 2, y - 1))
        f.pts(P[3], (x + 2, y + 1), (x + 3, y))
        f.pts(P[1], (x, y - 1), (x, y)) if i else None
    f.outline(P[4])
    # rolled ends
    f.pts(P[3], (6, 21), (7, 22), (7, 23)); f.pts(P[0], (5, 22), (6, 23), (6, 22)); f.pts(P[2], (24, 4), (25, 5), (25, 4)); f.pts(P[4], (24, 5))
    # ribbon and bow
    for i in range(-3, 3):
        f.pts(R[1], (14 + (i + 3) // 2, 13 + (i + 3) // 2 + 0)) if False else None
    f.line(13, 13, 18, 17, R[1]); f.line(14, 13, 19, 17, R[0]); f.line(13, 14, 17, 18, R[2])
    f.pts(R[0], (11, 12), (12, 11), (15, 10), (16, 10)); f.pts(R[1], (12, 12), (13, 12), (15, 11), (14, 12), (11, 11), (17, 11), (16, 11))
    f.pts(R[4], (10, 11), (10, 12), (11, 10), (12, 10), (11, 13), (15, 9), (16, 9), (17, 10), (18, 11), (14, 10), (13, 11), (14, 11))
    return f


def item_draught():
    f = Art()
    f.disc(15.5, 20, 7.4, G, 12, 16)
    f.part({9: (13, 18), 10: (13, 18), 11: (13, 18), 12: (13, 18), 13: (12, 19)}, S)
    f.outline(S[4])
    # glass above the liquid
    for y in range(13, 18):
        for x in range(9, 23):
            if (x, y) in f.px and f.px[(x, y)] in G:
                f.put(x, y, S[0] if x < 14 else S[1] if x < 19 else S[2])
    f.h(18, 10, 21, G[0]); f.pts(G[1], (18, 18), (19, 18), (20, 18), (21, 18))
    f.pts((255, 255, 255), (11, 16), (11, 17), (12, 15), (11, 20)); f.pts(G[0], (17, 21), (14, 23), (18, 24), (16, 20))
    # cork and wax
    f.part({5: (13, 18), 6: (13, 18), 7: (13, 18), 8: (12, 19)}, B); f.h(8, 13, 18, R[1]); f.pts(R[0], (13, 8), (14, 8)); f.pts(R[4], (12, 8), (19, 8))
    f.pts(B[1], (14, 9), (15, 9))
    return f


def item_book():
    f = Art()
    # page block under the cover
    f.part({y: (6, 25) for y in range(6, 28)}, P, 'flat')
    f.part({y: (5, 24) for y in range(4, 26)}, R)
    f.h(26, 7, 24, P[0]); f.h(27, 7, 24, P[2]); f.v(25, 6, 26, P[1]); f.v(26, 6, 27, P[4]); f.h(28, 6, 26, P[4]); f.pts(R[4], (6, 26), (6, 27))
    f.v(5, 4, 27, R[4]); f.v(6, 5, 25, R[3]); f.v(7, 5, 25, R[1]); f.v(8, 5, 25, R[3])
    f.h(24, 9, 23, R[3])
    # corners and frame
    for (x, y, dx, dy) in ((23, 5, -1, 1), (23, 24, -1, -1), (10, 5, 1, 1), (10, 24, 1, -1)):
        f.pts(V[1], (x, y), (x + dx, y), (x, y + dy)); f.pts(V[2], (x + 2 * dx, y), (x, y + 2 * dy)); f.put(x, y, V[0])
    # the star
    f.star(16, 14, V, True); f.pts(V[0], (15, 14), (17, 14), (16, 13), (16, 15)); f.pts(V[1], (14, 14), (18, 14), (16, 12), (16, 16))
    f.pts(V[2], (13, 14), (19, 14), (16, 11), (16, 17), (15, 13), (17, 13), (15, 15), (17, 15))
    f.pts(V[3], (16, 10), (16, 18), (12, 14), (20, 14))
    # clasp
    f.pts(V[1], (24, 14), (25, 14), (24, 15)); f.pts(V[3], (25, 15), (26, 14), (26, 15))
    return f


def flame(cx, cy, r, tick=0):
    """A ball of fire with licking tongues."""
    f = Art()
    for y in range(32):
        for x in range(32):
            a = math.atan2(y - cy, x - cx)
            up = max(0.0, -math.sin(a))
            reach = r * (1 + 0.12 * math.sin(5 * a + tick * 2.1) + up * (0.35 + 0.22 * math.sin(9 * a + tick * 1.7)))
            d = math.hypot(x - cx, y - cy) / reach
            if d <= 1:
                f.put(x, y, F[0] if d < 0.32 else F[1] if d < 0.55 else F[2] if d < 0.8 else F[3])
    return f.outline(F[4])


# ---------------------------------------------------------------- held

def held(draw, s=21, n=9, e=17, w=13):
    """Left-hand frames S, N, E, W for a maker taking the hand's column."""
    return [draw(s), draw(n), draw(e), draw(w)]


def right_of(left):
    return [left[0].flip(), left[1].flip(), left[3].flip(), left[2].flip()]


def held_cloth(x):
    f = Art()
    f.part({17: (x - 1, x + 1), 18: (x - 2, x + 2), 19: (x - 2, x + 2), 20: (x - 2, x + 2), 21: (x - 2, x + 2),
            22: (x - 1, x + 2), 23: (x - 1, x + 1)}, R)
    f.h(20, x - 1, x + 1, V[1]); f.put(x, 22, V[2])
    return f


def held_hat(x):
    f = Art()
    f.part({15: (x, x + 2), 16: (x - 1, x + 1), 17: (x - 1, x + 1), 18: (x - 2, x + 2), 19: (x - 2, x + 2), 20: (x - 4, x + 4), 21: (x - 3, x + 3)}, R)
    f.h(19, x - 1, x + 1, V[1])
    return f


def held_scroll(x):
    f = Art()
    f.part({y: (x - 1, x + 1) for y in range(13, 23)}, P, 'flat')
    f.v(x, 14, 21, P[0]); f.pts(R[1], (x, 17), (x - 1, 17)); f.put(x + 1, 17, R[2])
    return f


def held_draught(x):
    f = Art()
    f.part({15: (x, x + 1), 16: (x, x + 1), 17: (x - 1, x + 2), 18: (x - 2, x + 3), 19: (x - 2, x + 3), 20: (x - 2, x + 3), 21: (x - 1, x + 2)}, G)
    f.pts(B[1], (x, 15)); f.pts(B[2], (x + 1, 15)); f.pts(S[1], (x, 16)); f.put(x - 1, 18, G[0])
    return f


def held_book(x):
    f = Art()
    f.part({y: (x - 3, x + 2) for y in range(15, 23)}, R)
    f.v(x + 3, 16, 22, P[1]); f.put(x - 1, 18, V[0]); f.pts(V[2], (x - 2, 18), (x, 18), (x - 1, 17), (x - 1, 19))
    f.pts(V[1], (x + 1, 16), (x + 1, 21))
    return f


def held_fire(x):
    return flame(x, 17, 3.4, 1)


# ---------------------------------------------------------------- spell buttons

def button_back():
    f = Art()
    for y in range(32):
        for x in range(32):
            corner = min(x, 31 - x) + min(y, 31 - y)
            if corner < 2:
                continue
            e = min(x, 31 - x, y, 31 - y)
            if e == 0 or corner == 2:
                f.put(x, y, V[4])
            elif e == 1:
                f.put(x, y, V[1] if (x == 1 or y == 1) else V[3])
            elif e == 2:
                f.put(x, y, (10, 13, 34))
            else:
                d = math.hypot(x - 15.5, y - 15.5) / 18
                f.put(x, y, tuple(int(a + (b - a) * min(d, 1)) for a, b in zip((44, 54, 108), (18, 22, 54))))
    f.pts((96, 112, 176), (5, 6), (26, 8), (7, 25), (25, 26), (24, 5))
    return f


def icon_fireball():
    f = flame(15, 18, 7.2, 3)
    return f


def icon_stars():
    f = Art()
    for (x, y, tx, ty) in ((22, 9, 12, 14), (24, 18, 13, 20), (17, 24, 8, 26)):
        f.line(tx, ty, x - 1, y, L[4]); f.line(tx + 3, ty - 1, x - 1, y, L[3]); f.line(tx + 6, ty - 2, x, y, L[2])
        for dx in range(-3, 4):
            f.put(x + dx, y, L[1] if abs(dx) < 3 else L[2]); f.put(x, y + dx, L[1] if abs(dx) < 3 else L[2])
        f.pts(L[0], (x, y), (x - 1, y), (x + 1, y), (x, y - 1), (x, y + 1)); f.pts(L[2], (x - 1, y - 1), (x + 1, y - 1), (x - 1, y + 1), (x + 1, y + 1))
    return f


def icon_repulse():
    f = Art()
    for y in range(32):                                       # the blast, broken where the arrows pass
        for x in range(32):
            dx, dy = x - 15.5, y - 15.5
            if abs(math.hypot(dx, dy) - 7) < 0.8 and min(abs(dx), abs(dy)) > 2.6:
                f.put(x, y, L[2])
    f.disc(15.5, 15.5, 3.4, L)
    head = Art()
    for i, half in enumerate((0, 1, 2, 3)):                   # an arrow pointing up, drawn four ways
        head.h(4 + i, 15 - half, 16 + half, L[0] if i < 2 else L[1])
    head.pts(L[1], (15, 8), (16, 8), (15, 9), (16, 9)); head.pts(L[2], (15, 10), (16, 10))
    for (x, y), c in head.px.items():
        f.put(x, y, c); f.put(31 - x, 31 - y, c); f.put(y, 31 - x, c); f.put(31 - y, x, c)
    return f


def figure(f, x, y, ramp):
    """A person in a pointed hat and robe, 9 wide and 18 tall, x their left edge."""
    for i, (a, b) in enumerate(((4, 5), (4, 5), (3, 6), (3, 6), (1, 8), (0, 9), (3, 6), (3, 6), (2, 7), (1, 8), (1, 8), (0, 9), (0, 9), (1, 8), (1, 8),
                                (1, 8), (0, 9), (0, 9))):
        for n in range(a, b + 1):
            f.put(x + n, y + i, ramp[0] if i in (6, 7) else ramp[1] if n < (a + b) / 2 else ramp[2])
    return f


def icon_blink():
    f = Art()
    ghost = figure(Art(), 5, 7, L)
    for (x, y), c in ghost.px.items():                        # where they were
        if (x + y) % 2:
            f.put(x, y, L[3])
    figure(f, 17, 7, L)
    for (x, y) in ((14, 5), (4, 27), (28, 27)):
        f.star(x, y, L)
    return f


def icon_teleport():
    f = Art()
    for y in range(32):
        for x in range(32):
            d = math.hypot((x - 15.5) / 0.72, y - 15.5)
            if d < 12.6:
                a = math.atan2(y - 15.5, x - 15.5)
                k = int((d / 2.6 + a * 1.3) % 4)
                f.put(x, y, M[4] if d > 11.4 else M[1] if d > 10 else M[(2, 3, 3, 2)[k]])
    f.star(15, 15, L, True); f.pts(L[1], (15, 12), (15, 18), (12, 15), (18, 15))
    return f


def icon_jaunt():
    f = Art()
    # a hood and a cloak trailing off to nothing
    f.part({4: (15, 21), 5: (13, 23), 6: (12, 24), 7: (12, 24), 8: (12, 25), 9: (12, 25), 10: (12, 25), 11: (11, 25), 12: (10, 25), 13: (9, 25),
            14: (9, 25), 15: (8, 24), 16: (8, 24), 17: (7, 23), 18: (7, 22), 19: (6, 21), 20: (6, 19), 21: (5, 17), 22: (5, 15), 23: (4, 13),
            24: (4, 11), 25: (3, 9), 26: (3, 7)}, L)
    f.part({7: (16, 22), 8: (15, 23), 9: (15, 23), 10: (15, 23), 11: (16, 22)}, [L[4]] * 5)
    f.pts(L[0], (17, 9), (21, 9)); f.pts(L[1], (17, 10), (21, 10))
    for (x, y) in list(f.px):                                 # it thins out towards the tail
        if y > 14 and (x + y) % 2 and (y > 18 or x % 3 == 0):
            f.cut((x, y))
    f.pts(L[2], (12, 27), (18, 24), (23, 21), (7, 17))
    return f


def icon_knock():
    f = Art()
    # an open padlock
    f.part({y: (8, 23) for y in range(15, 27)}, B)
    f.h(16, 9, 22, B[0]); f.h(25, 9, 22, B[3])
    f.disc(15.5, 19.5, 1.9, [B[4]] * 5); f.v(15, 20, 23, B[4]); f.v(16, 20, 23, B[4])
    for (x, y) in ((19, 13), (19, 12), (19, 11), (19, 10), (19, 9), (20, 8), (20, 7), (21, 6), (22, 5), (23, 5), (24, 5), (25, 6), (26, 7), (26, 8), (26, 9), (26, 10)):
        f.pts(V[1], (x, y)); f.pts(V[2], (x + 1, y))
    f.pts(V[1], (19, 14)); f.pts(V[2], (20, 14))
    f.outline(B[4])
    f.pts(L[0], (6, 9), (11, 6), (9, 11)); f.pts(L[2], (5, 9), (7, 9), (6, 8), (6, 10), (10, 6), (12, 6), (11, 5), (11, 7))
    return f


def icon_disable():
    f = Art()
    # a cold bulb struck through by a bolt
    f.disc(12.5, 12.5, 6.6, S)
    f.part({19: (9, 16), 20: (9, 16), 21: (9, 16), 22: (10, 15), 23: (11, 14)}, [V[1], V[2], V[3], V[3], V[4]])
    f.outline(S[4])
    f.pts(S[4], (11, 13), (12, 14), (13, 14), (14, 13), (11, 15), (14, 15), (11, 17), (14, 17), (11, 16), (14, 16))
    bolt = Art()
    for y, (a, b) in {5: (24, 27), 6: (23, 26), 7: (22, 25), 8: (21, 25), 9: (20, 24), 10: (19, 23), 11: (18, 22), 12: (18, 27), 13: (18, 26),
                      14: (21, 25), 15: (20, 24), 16: (20, 23), 17: (19, 22), 18: (19, 21), 19: (18, 20), 20: (18, 19), 21: (17, 18)}.items():
        for x in range(a, b + 1):
            bolt.put(x, y, Y[0] if x == a else Y[1] if x < b else Y[2])
    bolt.outline(Y[4])
    f.px.update(bolt.px)
    return f


def icon_smoke():
    f = Art()
    for cx, cy, r in ((21, 12, 5.4), (12, 11, 5), (8, 18, 4.8), (16, 17, 6.6), (24, 19, 4.6), (15, 23, 4.6), (21, 24, 3.6)):
        f.disc(cx, cy, r, S, cx - 2, cy - 3)
    return f.outline(S[4])


def icon_forcewall():
    f = Art()
    for i, x in enumerate((4, 12, 20)):
        f.part({y: (x, x + 7) for y in range(6 + (i % 2), 27)}, L)
        f.line(x + 2, 14, x + 5, 9, L[0]); f.line(x + 2, 22, x + 5, 17, L[1])
    return f


def icon_giant():
    f = Art()
    # a raised fist
    f.part({7: (10, 21), 8: (9, 22), 9: (8, 23), 10: (8, 23), 11: (8, 23), 12: (8, 23), 13: (8, 23), 14: (8, 23), 15: (9, 23), 16: (9, 22),
            17: (10, 22), 18: (10, 21), 19: (11, 20), 20: (11, 20), 21: (11, 20)}, K)
    for x in (12, 16, 20):
        f.v(x, 8, 12, K[3])
    f.h(13, 9, 22, K[3]); f.part({13: (7, 16), 14: (7, 17), 15: (8, 17), 16: (9, 16)}, K); f.pts(K[0], (10, 9), (14, 9), (18, 9))
    f.part({21: (9, 22), 22: (9, 22), 23: (9, 22), 24: (9, 22), 25: (9, 22), 26: (9, 22)}, R); f.h(22, 10, 21, V[1])
    f.pts(F[1], (4, 8), (5, 12), (27, 8), (26, 12), (15, 3), (9, 4), (22, 4)); f.pts(F[2], (3, 7), (4, 12), (28, 7), (27, 12), (15, 2), (8, 3), (23, 3))
    return f


def icon_recall():
    f = Art()
    # an arrow turning back on itself round a key
    for t in range(81):
        a = math.radians(-60 + t * 3.6)
        for r, k in ((11, 3), (10, 1), (9, 2)):
            f.put(round(15.5 + math.cos(a) * r), round(15.5 + math.sin(a) * r), L[k])
    for i in range(5):                                        # its head, pointing right along the top
        f.v(17 + i, 5 - 4 + i, 5 + 4 - i, L[0] if i < 3 else L[1])
    f.outline(L[4], [p for p in f.px if p[0] >= 17 and p[1] <= 9])
    f.disc(11.5, 15.5, 3.4, B); f.cut((11, 15), (12, 15), (11, 16), (12, 16))
    f.h(15, 15, 22, B[0]); f.h(16, 15, 22, B[2]); f.pts(B[1], (19, 17), (19, 18), (22, 17), (22, 18), (22, 19), (21, 17))
    return f.moved(0, 1)


# ---------------------------------------------------------------- effects

def puff(t):
    """A puff of blue smoke, growing and thinning."""
    f = Art()
    r = (3.6, 5.6, 7, 7.6)[t]
    for i, a in enumerate((0.4, 1.5, 2.6, 3.7, 4.8, 5.9)):
        d = (2, 5, 7, 8.4)[t]
        f.disc(15.5 + math.cos(a + t * 0.2) * d, 16 + math.sin(a + t * 0.2) * d, r * 0.66, [L[1], S[1], L[2], S[2]])
    for (x, y) in list(f.px):
        if t >= 2 and (x * 7 + y * 5) % (5 - t) == 0 or t == 3 and (x + y) % 2:
            f.cut((x, y))
    for i, a in enumerate((0.9, 2.3, 4.1, 5.3)):
        f.star(round(15 + math.cos(a) * (4 + t * 3)), round(15 + math.sin(a) * (4 + t * 3)), L)
    return f


def burst(t):
    f = Art()
    if t < 3:
        f = flame(15.5, 16.5, (6, 10, 11.5)[t], t * 2)
    if t >= 1:
        hole = (0, 0, 5.5, 9)[t]
        ring = flame(15.5, 16.5, 11.5 if t < 3 else 12.5, 5 + t)
        for (x, y), c in ring.px.items():
            if math.hypot(x - 15.5, y - 16.5) >= hole and (t < 3 or (x * 3 + y * 5) % 4):
                f.put(x, y, c if t < 3 else F[3] if c != F[4] else S[3])
        if hole:
            for (x, y) in list(f.px):
                if math.hypot(x - 15.5, y - 16.5) < hole:
                    f.cut((x, y))
    return f


def sparkle(t):
    f = Art()
    for i, (x, y) in enumerate(((9, 10), (21, 8), (15, 17), (7, 22), (23, 21), (15, 26))):
        k = (t + i) % 3
        if k == 0:
            f.star(x, y, L)
        elif k == 1:
            f.star(x, y, L, True)
        else:
            f.put(x, y, L[2])
    return f


def ring(t):
    f = Art()
    r = (4, 8, 12, 14.6)[t]
    for y in range(32):
        for x in range(32):
            d = math.hypot(x - 15.5, y - 15.5) - r
            if -2.2 < d < 0.8:
                f.put(x, y, (L[0] if d > -0.4 else L[1] if d > -1.4 else L[2]) + ((255, 235, 200, 130)[t],))
    return f


def fireball(t):
    """Flying east, its tail behind it."""
    f = Art()
    for i in range(14):                                       # tail
        w = 4.4 * (1 - i / 15)
        for y in range(32):
            off = 1.1 * math.sin(i * 0.9 + t * 2.4)
            d = abs(y - 15.5 - off)
            if d <= w:
                f.put(17 - i, y, F[1] if d < w * 0.35 and i < 7 else F[2] if d < w * 0.7 and i < 11 else F[3])
    f.disc(20.5, 15.5, 5.4, [F[0], F[0], F[1], F[2]], 21.5, 15)
    return f.outline(F[4])


def star(t):
    f = Art()
    n = 6 if t else 5
    for d in range(-n, n + 1):
        k = 0 if abs(d) < 3 else 1 if abs(d) < 5 else 2
        f.put(15 + d, 15, L[k]); f.put(15, 15 + d, L[k])
    for dx in (-1, 1):
        for dy in (-1, 1):
            f.pts(L[0], (15 + dx, 15 + dy)); f.pts(L[2], (15 + dx * 2, 15 + dy * 2))
            if t:
                f.put(15 + dx * 3, 15 + dy * 3, L[3])
    return f


def force(t):
    """A pane of hardened air: seen through, brighter at its edges."""
    f = Art()
    for y in range(32):
        for x in range(32):
            e = min(x, 31 - x, y, 31 - y)
            glint = (x + y + t * 11) % 32
            if e == 0:
                f.put(x, y, L[1] + (210,))
            elif e == 1:
                f.put(x, y, L[2] + (170,))
            else:
                f.put(x, y, (L[0] + (150,)) if glint in (3, 4) else (L[1] + (110,)) if glint in (2, 5, 9) else L[2] + (72,))
    return f


def ripple(t):
    f = Art()
    for y in range(6, 28):
        w = 5.5 - abs(y - 15) * 0.2
        x = 15.5 + 1.6 * math.sin(y * 0.8 + t * 1.6)
        for s in (-1, 1):
            f.put(int(x + s * w), y, L[1] + (120,)); f.put(int(x + s * w) - s, y, L[2] + (70,))
    return f


def circle(t):
    f = Art()
    for y in range(32):
        for x in range(32):
            d = math.hypot(x - 15.5, y - 15.5)
            for r in (14.2, 11):
                if abs(d - r) < 0.75:
                    f.put(x, y, V[0] if (x + y) < 26 else V[1] if (x + y) < 38 else V[2])
    # marks between the rings
    for i in range(12):
        a = i * math.pi / 6 + 0.26
        f.put(round(15.5 + math.cos(a) * 12.6), round(15.5 + math.sin(a) * 12.6), L[0] if (i + t * 3) % 4 == 0 else L[3])
    # an eight-pointed star, one half of each ray in shadow
    glow = (L[1], L[0], L[1], L[2])[t]
    for y in range(32):
        for x in range(32):
            dx, dy = x - 15.5, y - 15.5
            d, a = math.hypot(dx, dy), (math.atan2(dy, dx) + 2 * math.pi) % (math.pi / 2)
            off = min(a, math.pi / 2 - a)                     # from the nearest long ray
            slant = abs(a - math.pi / 4)                      # from the nearest short one
            if d * math.sin(off) < 2.6 * (1 - d / 10) and d < 10:
                f.put(x, y, glow if a < math.pi / 4 else L[3])
            elif d < 6.8 and d * math.sin(slant) < 1.7 * (1 - d / 6.8):
                f.put(x, y, V[2])
    return f


# ---------------------------------------------------------------- sheets

WORN = {
    'robe': [robe_front(), robe_front(True), robe_side(), robe_side().west()],
    'hat': [hat_front(), hat_front(True), hat_side(), hat_side().west()],
}
ITEMS = {
    'robe': item_robe(), 'hat': item_hat(), 'scroll': item_scroll(), 'draught': item_draught(), 'book': item_book(),
    'hand_fire': [flame(15.5, 19, 7, t) for t in range(3)],
}
HELD_L = {
    'robe': held(held_cloth), 'hat': held(held_hat), 'scroll': held(held_scroll), 'draught': held(held_draught),
    'book': held(held_book), 'hand_fire': held(held_fire),
}
HELD_R = {name: right_of(frames) for name, frames in HELD_L.items()}
SPELLS = {
    'bg': button_back(), 'fireball': icon_fireball(), 'stars': icon_stars(), 'repulse': icon_repulse(), 'blink': icon_blink(),
    'teleport': icon_teleport(), 'jaunt': icon_jaunt(), 'knock': icon_knock(), 'disable': icon_disable(), 'smoke': icon_smoke(),
    'forcewall': icon_forcewall(), 'giant': icon_giant(), 'recall': icon_recall(),
}
EFFECTS = {
    'puff': ([puff(t) for t in range(4)], 2), 'burst': ([burst(t) for t in range(4)], 2), 'sparkle': ([sparkle(t) for t in range(3)], 2),
    'ring': ([ring(t) for t in range(4)], 2), 'fireball': ([fireball(t) for t in range(3)], 1), 'star': ([star(t) for t in range(2)], 1.5),
    'force': ([force(t) for t in range(3)], 3), 'ripple': ([ripple(t) for t in range(4)], 2), 'circle': ([circle(t) for t in range(4)], 5),
}
# the order the spellbook window reads them in (wizard_spellbook.dm picture())
BOOK = ['fireball', 'stars', 'repulse', 'blink', 'teleport', 'jaunt', 'knock', 'disable', 'smoke', 'forcewall', 'giant', 'recall',
        'scroll', 'draught', 'hat', 'robe']


def write_dmi(path, states, dirs=1):
    """states: name = a frame, a list of four directions (dirs 4), or a list of frames, or (frames, delay)."""
    frames, text = [], '# BEGIN DMI\nversion = 4.0\n\twidth = 32\n\theight = 32\n'
    for name, art in states.items():
        art, delay = art if isinstance(art, tuple) else (art, 2)
        art = art if isinstance(art, list) else [art]
        count = 1 if dirs > 1 else len(art)
        frames += art
        text += 'state = "%s"\n\tdirs = %d\n\tframes = %d\n' % (name, dirs, count)
        if count > 1:
            text += '\tdelay = %s\n' % ','.join([str(delay)] * count)
    text += '# END DMI\n'
    cols = 4 if dirs > 1 else min(len(frames), 8)
    sheet = Image.new('RGBA', (cols * 32, ((len(frames) + cols - 1) // cols) * 32))
    for i, fr in enumerate(frames):
        sheet.paste(fr.image(), ((i % cols) * 32, (i // cols) * 32))
    meta = PngImagePlugin.PngInfo()
    meta.add_text('Description', text, zip=True)
    sheet.save(path, format='PNG', pnginfo=meta)


def button(name):
    im = SPELLS['bg'].image()
    im.alpha_composite((SPELLS.get(name) or ITEMS[name]).image())
    return im


def write_book(path):
    sheet = Image.new('RGBA', (32 * len(BOOK), 32))
    for i, name in enumerate(BOOK):
        sheet.paste(button(name), (i * 32, 0))
    sheet.save(path, format='PNG', optimize=True)


def write_preview(path, scale=6):
    cell = 32 * scale
    sheet = Image.new('RGBA', (cell * 8, cell * 9), (74, 96, 74, 255))

    def show(im, col, row, back=None):
        tile = Image.new('RGBA', (32, 32), back or (0, 0, 0, 0))
        tile.alpha_composite(im)
        sheet.alpha_composite(tile.resize((cell, cell), Image.NEAREST), (int(col * cell), int(row * cell)))

    from create_rain_gear import clothing
    for d in range(4):
        body = base_body(d)
        body.alpha_composite(clothing(d, ('icons/mob/uniform.dmi', 'blue_tunic')))
        body.alpha_composite(WORN['robe'][d].image())
        show(body, d, 0)
        body = body.copy()
        body.alpha_composite(WORN['hat'][d].image())
        show(body, d, 1)
        for i, (left, right) in enumerate((('book', 'scroll'), ('hand_fire', 'draught'))):
            armed = body.copy()
            armed.alpha_composite(HELD_L[left][d].image())
            armed.alpha_composite(HELD_R[right][d].image())
            show(armed, 4 + d, i)
    for i, name in enumerate(ITEMS):
        art = ITEMS[name]
        show((art[0] if isinstance(art, list) else art).image(), i, 2, (90, 96, 108, 255))
    for i, name in enumerate(BOOK[:12]):
        show(button(name), i % 8, 3 + i // 8)
    row, col = 5, 0
    for name, (frames, _) in EFFECTS.items():
        for fr in frames:
            show(fr.image(), col, row, (90, 96, 108, 255))
            col += 1
            if col == 8:
                row, col = row + 1, 0
    sheet.convert('RGB').save(path)


def main():
    write_dmi(ROOT / 'icons/obj/wizard.dmi', ITEMS)
    write_dmi(ROOT / 'icons/mob/wizard.dmi', WORN, 4)
    write_dmi(ROOT / 'icons/mob/items/lefthand_wizard.dmi', HELD_L, 4)
    write_dmi(ROOT / 'icons/mob/items/righthand_wizard.dmi', HELD_R, 4)
    write_dmi(ROOT / 'icons/mob/wizard_spells.dmi', SPELLS)
    write_dmi(ROOT / 'icons/effects/wizard_magic.dmi', EFFECTS)
    write_book(ROOT / 'UI/images/wizard_book.png')
    if '--preview' in sys.argv[1:-1]:
        write_preview(sys.argv[sys.argv.index('--preview') + 1])


if __name__ == '__main__':
    main()
