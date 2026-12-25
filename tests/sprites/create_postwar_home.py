#!/usr/bin/env python3
"""Draw the post-war household and music sprites in icons/obj/postwar_home.dmi.

1950s-1980s home appliances and music gear, 32x32, plain scripted pixel work
with Pillow. Nothing is random, so a rerun writes the same bytes.

Structures, four directions (SOUTH, NORTH, EAST, WEST; the dir is the way the
front faces, WEST is EAST mirrored):

  air_conditioner / air_conditioner_on  window unit; _on is 3 frames of cool air
  dishwasher / dishwasher_on            kitchen cabinet; _on lights the lamp
  microwave / microwave_on              countertop oven; _on glows inside
  record_player / record_player_on      console with the lid open; _on spins (3 frames)
  jukebox / jukebox_on                  arched 1950s jukebox; _on cycles lights (4 frames)
  guitar_amp / guitar_amp_on            combo amplifier; _on lights the red jewel lamp
  film_projector / film_projector_on    35mm projector on a stand; _on turns the
                                        reels and throws a beam (3 frames)

Single direction:

  vacuum_cleaner   upright 1950s vacuum cleaner (item)
  vinyl_record     a record half out of a colourful sleeve (item)
  electric_guitar  solid-body electric guitar, diagonal (item)
  cinema_screen    white projection screen on a frame, spans the tile width

  python3 tests/sprites/create_postwar_home.py                  write the sheet
  python3 tests/sprites/create_postwar_home.py --out <dmi>      write it elsewhere
  python3 tests/sprites/create_postwar_home.py --check          verify the sheet at --out
  python3 tests/sprites/create_postwar_home.py --preview <png>  also write a labelled review sheet
"""
import argparse
import io
import math
import sys
from pathlib import Path
from PIL import Image, ImageDraw, ImageOps, PngImagePlugin

sys.path.insert(0, str(Path(__file__).resolve().parent))
from dmi_compare import same_dmi  # noqa: E402

SIZE = 32
DEFAULT_OUT = 'icons/obj/postwar_home.dmi'
FLOORS = ((121, 88, 58), (126, 126, 122), (138, 104, 68))  # dirt, stone, planks


def sh(c, f):
    return tuple(max(0, min(255, int(round(v * f)))) for v in c[:3])


def mix(a, b, t):
    return tuple(int(round(a[i] * (1 - t) + b[i] * t)) for i in range(3))


class Canvas:
    def __init__(self):
        self.im = Image.new('RGBA', (SIZE, SIZE))
        self.px = self.im.load()

    def p(self, x, y, c):
        x, y = int(x), int(y)
        if 0 <= x < SIZE and 0 <= y < SIZE:
            self.px[x, y] = tuple(c[:3]) + (255,)

    def rect(self, x0, y0, x1, y1, c):
        for y in range(y0, y1 + 1):
            for x in range(x0, x1 + 1):
                self.p(x, y, c)

    def hl(self, x0, x1, y, c):
        self.rect(x0, y, x1, y, c)

    def vl(self, x, y0, y1, c):
        self.rect(x, y0, x, y1, c)

    def line(self, x0, y0, x1, y1, c):
        n = max(abs(x1 - x0), abs(y1 - y0), 1)
        for i in range(n + 1):
            self.p(round(x0 + (x1 - x0) * i / n), round(y0 + (y1 - y0) * i / n), c)

    def disc(self, cx, cy, r, c, ry=None):
        ry = r if ry is None else ry
        for y in range(SIZE):
            for x in range(SIZE):
                if ((x - cx) / r) ** 2 + ((y - cy) / ry) ** 2 <= 1.0:
                    self.p(x, y, c)

    def box(self, x0, y0, x1, y1, c, rounded=True):
        """Filled box with a dark outline on its own edge and a top-left lit bevel."""
        dark = sh(c, 0.42)
        self.rect(x0, y0, x1, y1, c)
        self.hl(x0 + 1, x1 - 1, y0 + 1, sh(c, 1.12))
        self.vl(x0 + 1, y0 + 2, y1 - 1, sh(c, 1.05))
        self.hl(x0 + 1, x1 - 1, y1 - 1, sh(c, 0.82))
        self.vl(x1 - 1, y0 + 2, y1 - 2, sh(c, 0.9))
        self.hl(x0, x1, y0, dark)
        self.hl(x0, x1, y1, dark)
        self.vl(x0, y0, y1, dark)
        self.vl(x1, y0, y1, dark)
        if rounded:
            for x, y in ((x0, y0), (x1, y0), (x0, y1), (x1, y1)):
                self.px[x, y] = (0, 0, 0, 0)

    def outline(self):
        """Dark outline outside every solid pixel that is not already dark."""
        add = {}
        for y in range(SIZE):
            for x in range(SIZE):
                if self.px[x, y][3]:
                    continue
                for dx, dy in ((0, -1), (-1, 0), (1, 0), (0, 1)):
                    nx, ny = x + dx, y + dy
                    if 0 <= nx < SIZE and 0 <= ny < SIZE and self.px[nx, ny][3] == 255:
                        n = self.px[nx, ny]
                        if n[0] * 3 + n[1] * 6 + n[2] > 800:
                            add[(x, y)] = sh(n, 0.38)
                            break
        for (x, y), c in add.items():
            self.p(x, y, c)

    def blend(self, x, y, c, a):
        x, y = int(x), int(y)
        if not (0 <= x < SIZE and 0 <= y < SIZE) or a <= 0:
            return
        old = self.px[x, y]
        if old[3] == 0:
            self.px[x, y] = tuple(c[:3]) + (int(a),)
        else:
            self.px[x, y] = mix(old, c, a / 255.0) + (max(old[3], int(a)),)

    def glow(self, x, y, c, a=110):
        for dx, dy in ((0, -1), (-1, 0), (1, 0), (0, 1)):
            self.blend(x + dx, y + dy, c, a)


# ---------------------------------------------------------------- air conditioner
BEIGE = (212, 200, 168)
COOL = (206, 236, 250)


def air_conditioner(view, on, f):
    c = Canvas()
    if view == 'S':
        c.box(3, 9, 28, 26, BEIGE)
        c.rect(5, 11, 20, 24, sh(BEIGE, 0.5))
        for y in range(12, 24, 2):
            c.hl(6, 19, y, sh(BEIGE, 0.93))
            c.hl(6, 19, y + 1, sh(BEIGE, 0.62))
        c.rect(22, 11, 26, 24, (124, 86, 54))  # wood-grain control panel
        c.hl(22, 26, 12, (146, 104, 66))
        c.hl(22, 26, 17, (108, 74, 46))
        c.hl(22, 26, 21, (146, 104, 66))
        for y in (14, 19):  # two dials
            c.rect(23, y, 25, y + 2, (44, 44, 48))
            c.p(24, y + 1, (150, 150, 156))
            c.p(24, y, (236, 234, 224))
        c.p(24, 23, (110, 255, 130) if on else (50, 84, 56))
        if on:
            for k in range(4):
                x = 7 + 4 * k
                for j in range(5):
                    if (j - f + k) % 4:
                        c.blend(x + ((j - f + k) // 2) % 2, 27 + j, COOL, 180 - j * 30)
    elif view == 'N':
        c.box(3, 9, 28, 26, sh(BEIGE, 0.92))
        c.rect(5, 11, 26, 24, (64, 68, 74))
        for x in range(6, 26, 2):  # condenser fins
            c.vl(x, 11, 24, (116, 122, 128))
        for y in (13, 18, 23):  # copper tubes
            c.hl(5, 26, y, (170, 110, 66))
        c.vl(25, 27, 29, (36, 36, 38))  # power cord
        c.p(26, 30, (36, 36, 38))
        if on:  # condensate drip
            c.blend(7, 27 + f, (150, 200, 235), 210)
    else:
        c.box(7, 9, 25, 26, sh(BEIGE, 0.96))
        for y in range(12, 23, 2):  # side louvres
            c.hl(10, 19, y, sh(BEIGE, 0.6))
            c.hl(10, 19, y + 1, sh(BEIGE, 1.08))
        c.vl(22, 10, 25, sh(BEIGE, 0.72))  # front fascia seam
        for y in range(12, 24, 2):
            c.p(23, y, sh(BEIGE, 0.62))
            c.p(24, y, sh(BEIGE, 0.62))
        if on:
            for k in range(4):
                y = 12 + 3 * k
                for j in range(6):
                    if (j - f + k) % 4:
                        c.blend(26 + j, y + ((j - f + k) // 2) % 2, COOL, 180 - j * 26)
    return c.im


# ---------------------------------------------------------------- dishwasher
ENAMEL = (232, 232, 226)
CHROME = (188, 192, 200)
LAMP_OFF, LAMP_ON = (112, 30, 28), (255, 62, 44)


def dishwasher(view, on, f):
    c = Canvas()
    lamp = LAMP_ON if on else LAMP_OFF
    if view == 'S':
        c.box(5, 5, 26, 30, ENAMEL)
        c.rect(6, 6, 25, 7, (176, 178, 182))  # steel worktop
        c.hl(6, 25, 6, (206, 208, 212))
        c.rect(6, 8, 25, 11, (58, 60, 68))  # control strip
        c.hl(6, 25, 8, (84, 86, 96))
        c.rect(8, 9, 9, 10, CHROME)
        c.p(8, 9, (240, 240, 244))
        for x in (12, 14, 16, 18):
            c.p(x, 10, (214, 214, 206))
        c.rect(22, 9, 23, 10, lamp)
        c.hl(6, 25, 12, sh(ENAMEL, 0.7))
        c.hl(8, 23, 14, CHROME)  # door handle
        c.hl(8, 23, 15, sh(ENAMEL, 0.66))
        c.p(8, 14, (240, 240, 244))
        c.hl(8, 23, 24, sh(ENAMEL, 0.9))
        c.vl(7, 17, 24, sh(ENAMEL, 0.9))
        c.vl(24, 17, 24, sh(ENAMEL, 0.9))
        c.hl(8, 23, 17, sh(ENAMEL, 0.9))
        c.rect(6, 27, 25, 29, (88, 90, 96))  # kick plate
        for x in range(9, 23, 2):
            c.p(x, 28, (52, 54, 58))
        if on:
            c.p(22, 9, (255, 190, 170))
            c.blend(21, 9, LAMP_ON, 120)
            c.blend(21, 10, LAMP_ON, 120)
            c.blend(24, 9, LAMP_ON, 120)
            c.blend(24, 10, LAMP_ON, 120)
    elif view == 'N':
        c.box(5, 5, 26, 30, (170, 174, 178))
        c.rect(6, 6, 25, 7, (176, 178, 182))
        c.hl(6, 25, 6, (206, 208, 212))
        c.hl(6, 25, 8, (120, 124, 128))
        for x, y in ((7, 10), (24, 10), (7, 28), (24, 28)):
            c.p(x, y, (96, 98, 102))
        for y in (12, 14, 16):
            c.hl(10, 16, y, (92, 96, 100))
        c.line(20, 22, 22, 24, (112, 114, 110))  # drain hose
        c.vl(22, 24, 30, (112, 114, 110))
        c.vl(23, 24, 30, (78, 80, 78))
        c.vl(9, 24, 30, (34, 34, 36))  # power cord
        if on:
            c.blend(11, 12, (255, 150, 60), 130)
    else:
        c.box(8, 5, 24, 30, sh(ENAMEL, 0.95))
        c.rect(9, 6, 23, 7, (176, 178, 182))
        c.hl(9, 23, 6, (206, 208, 212))
        c.vl(21, 8, 29, sh(ENAMEL, 0.72))  # door seam
        c.rect(22, 8, 23, 11, (58, 60, 68))
        c.rect(21, 27, 23, 29, (70, 72, 78))
        c.hl(9, 20, 29, sh(ENAMEL, 0.78))
        c.p(25, 14, CHROME)  # handle end
        c.p(25, 15, sh(CHROME, 0.6))
        c.p(23, 9, lamp)
        if on:
            c.blend(25, 9, LAMP_ON, 130)
    return c.im


# ---------------------------------------------------------------- microwave
WALNUT = (136, 94, 58)


def microwave(view, on, f):
    c = Canvas()
    if view == 'S':
        c.box(3, 12, 28, 27, WALNUT)
        c.rect(4, 14, 27, 26, (52, 52, 58))
        c.rect(5, 15, 20, 25, CHROME)  # door frame
        c.hl(5, 20, 15, (226, 228, 234))
        for y in range(16, 25):
            for x in range(6, 20):
                if on:
                    d = math.hypot((x - 12.5) / 7.0, (y - 20) / 5.0)
                    col = mix((255, 214, 120), (206, 112, 40), min(1.0, d))
                    if (x + y) % 2:
                        col = sh(col, 0.8)
                else:
                    col = (60, 66, 72) if (x + y) % 2 else (34, 38, 44)
                c.p(x, y, col)
        if on:  # plate and dish on the turntable
            c.hl(9, 16, 23, (120, 70, 34))
            c.rect(11, 21, 14, 22, (150, 84, 40))
            c.hl(11, 14, 21, (176, 104, 50))
        else:
            c.line(7, 19, 9, 17, (92, 100, 108))  # glass sheen
        c.vl(21, 16, 24, (214, 216, 222))  # handle
        c.rect(23, 15, 26, 25, (36, 36, 42))
        c.rect(23, 16, 26, 17, (140, 255, 140) if on else (40, 72, 46))
        c.rect(24, 19, 25, 20, (224, 220, 204))  # timer dial
        c.p(24, 19, (255, 255, 250))
        c.p(25, 20, (160, 156, 144))
        c.p(24, 23, (206, 62, 50))
        c.p(25, 23, (220, 220, 214))
        c.p(5, 28, (40, 30, 24))
        c.p(6, 28, (40, 30, 24))
        c.p(25, 28, (40, 30, 24))
        c.p(26, 28, (40, 30, 24))
    elif view == 'N':
        c.box(3, 12, 28, 27, sh(WALNUT, 0.92))
        c.rect(5, 14, 26, 25, (150, 152, 158))
        c.hl(5, 26, 14, (182, 184, 190))
        for y in (17, 19, 21):
            for x in range(8, 18, 2):
                c.p(x, y, (74, 76, 82))
        c.rect(21, 17, 24, 20, (112, 114, 120))
        c.p(22, 18, (60, 60, 66))
        c.vl(23, 21, 26, (30, 30, 32))
        c.line(23, 27, 25, 29, (30, 30, 32))
        for x in (5, 6, 25, 26):
            c.p(x, 28, (40, 30, 24))
        if on:
            for x in range(8, 18, 4):
                c.blend(x, 19, (255, 170, 70), 150)
    else:
        c.box(8, 12, 23, 27, sh(WALNUT, 0.97))
        c.hl(10, 20, 15, sh(WALNUT, 1.14))  # wood grain
        c.hl(11, 19, 23, sh(WALNUT, 0.86))
        for y in (17, 19, 21):
            c.hl(11, 16, y, sh(WALNUT, 0.52))
        c.vl(21, 13, 26, (52, 52, 58))
        c.vl(22, 13, 26, CHROME)
        c.p(24, 19, (214, 216, 222))
        c.p(24, 20, (150, 152, 158))
        for x in (10, 11, 20, 21):
            c.p(x, 28, (40, 30, 24))
        if on:
            for y in range(15, 26):
                c.blend(24, y, (255, 190, 90), 90 if y not in (19, 20) else 0)
    return c.im


# ---------------------------------------------------------------- record player
TEAK = (156, 102, 56)
VINYL = (26, 26, 30)


def record_player(view, on, f):
    c = Canvas()
    leg = sh(TEAK, 0.6)
    ang = f * math.pi / 3
    if view == 'S':
        c.box(4, 1, 27, 12, sh(TEAK, 0.9))  # open lid, inside face
        c.rect(6, 3, 25, 10, sh(TEAK, 0.66))
        c.hl(6, 25, 3, sh(TEAK, 0.54))
        c.vl(6, 3, 10, sh(TEAK, 0.58))
        c.line(26, 9, 26, 12, (176, 150, 70))  # brass lid stay
        c.box(3, 11, 28, 17, (206, 194, 164), rounded=False)  # deck
        c.disc(12.5, 14, 6.6, VINYL, ry=2.6)
        c.hl(8, 17, 13, (46, 46, 52))
        c.hl(11, 14, 14, (204, 60, 48))  # label
        c.p(12, 14, (240, 226, 200))
        tip = (16, 14) if on else (20, 15)
        c.line(24, 12, tip[0], tip[1], (196, 198, 204))  # tone arm
        c.rect(24, 12, 25, 13, (70, 70, 76))
        c.p(tip[0], tip[1], (60, 60, 66))
        c.p(25, 15, (90, 84, 74))
        if on:
            for s in (0, math.pi):
                x = 12.5 + 4.6 * math.cos(ang + s)
                y = 14 + 1.5 * math.sin(ang + s)
                c.p(round(x), round(y), (120, 122, 134))
            c.p(11 + (f + 1) % 3 + (1 if f == 0 else 0), 14, (250, 240, 220))
        c.box(3, 17, 28, 26, TEAK)
        for y in range(19, 25):  # speaker cloth
            for x in range(5, 20):
                c.p(x, y, (196, 174, 122) if (x + y) % 2 else (172, 150, 102))
        c.hl(21, 26, 19, (232, 222, 184))  # tuning dial
        c.p(23, 19, (200, 60, 50))
        for x in (21, 24):
            c.rect(x, 21, x + 1, 22, (226, 216, 190))
            c.p(x + 1, 22, (160, 150, 126))
        c.p(26, 24, (255, 176, 60) if on else (110, 80, 40))
        c.line(5, 27, 4, 30, leg)
        c.line(26, 27, 27, 30, leg)
    elif view == 'N':
        c.box(4, 1, 27, 13, TEAK)  # back of the lid
        c.hl(7, 24, 4, sh(TEAK, 1.12))
        c.hl(9, 22, 8, sh(TEAK, 0.86))
        c.hl(6, 20, 10, sh(TEAK, 1.08))
        c.rect(8, 12, 9, 13, (190, 160, 76))  # hinges
        c.rect(22, 12, 23, 13, (190, 160, 76))
        c.box(3, 13, 28, 26, sh(TEAK, 0.86))
        c.rect(5, 15, 26, 24, (124, 100, 74))  # hardboard back
        c.hl(5, 26, 15, (142, 116, 88))
        for y in (18, 20, 22):
            for x in range(8, 18, 2):
                c.p(x, y, (255, 170, 70) if on and (x + y + f) % 3 == 0 else (70, 54, 40))
        c.vl(23, 21, 26, (30, 30, 32))
        c.line(23, 27, 24, 30, (30, 30, 32))
        c.line(5, 27, 4, 30, leg)
        c.line(26, 27, 27, 30, leg)
    else:
        for i in range(12):  # lid leaning back, seen edge on
            x = 8 - i // 6
            y = 14 - i
            c.p(x - 2, y, sh(TEAK, 0.42))
            c.p(x - 1, y, sh(TEAK, 1.08))
            c.p(x, y, TEAK)
            c.p(x + 1, y, sh(TEAK, 0.7))
            c.p(x + 2, y, sh(TEAK, 0.42))
        c.hl(6, 8, 2, sh(TEAK, 0.42))
        c.line(11, 11, 14, 14, (176, 150, 70))  # lid stay
        c.hl(11, 20, 14, VINYL)  # record edge
        c.hl(12, 19, 13, (40, 40, 46))
        c.p(15, 13, (204, 60, 48))
        c.p(16, 13, (204, 60, 48))
        c.line(21, 12, 19, 13, (196, 198, 204))
        c.p(22, 13, (70, 70, 76))
        if on:
            c.p(12 + 3 * f, 13, (120, 122, 134))
        c.box(8, 15, 23, 17, (206, 194, 164), rounded=False)
        c.box(8, 17, 23, 26, sh(TEAK, 0.96))
        c.hl(10, 20, 20, sh(TEAK, 1.12))
        c.hl(11, 19, 23, sh(TEAK, 0.86))
        c.vl(21, 18, 25, sh(TEAK, 0.7))
        c.p(22, 21, (226, 216, 190))
        c.p(24, 21, (226, 216, 190))
        c.p(24, 22, (120, 110, 90))
        if on:
            c.p(22, 24, (255, 176, 60))
        c.line(10, 27, 9, 30, leg)
        c.line(21, 27, 22, 30, leg)
    return c.im


# ---------------------------------------------------------------- vinyl record
def vinyl_record():
    c = Canvas()
    c.disc(22.5, 15.5, 7.6, VINYL)
    for y in range(SIZE):
        for x in range(SIZE):
            r = math.hypot(x - 22.5, y - 15.5)
            if r <= 7.6:
                if r > 6.6:
                    c.p(x, y, (10, 10, 12))
                elif 4.4 < r <= 5.3 and (x - y) % 5 < 2:
                    c.p(x, y, (64, 64, 74))
                elif r <= 2.6:
                    c.p(x, y, (206, 58, 46))
    c.p(22, 15, (240, 226, 200))
    c.p(27, 11, (90, 90, 102))
    c.p(28, 12, (90, 90, 102))
    sleeve = (234, 124, 46)
    c.box(4, 6, 22, 25, sleeve, rounded=False)
    for y in range(8, 24):  # sunburst rays behind the title
        for x in range(6, 21):
            a = math.atan2(y - 17.5, x - 12.5)
            if int((a + math.pi) / (math.pi / 6)) % 2 == 0:
                c.p(x, y, (246, 188, 62))
    c.disc(12.5, 17.5, 4.6, (40, 150, 156))
    c.disc(12.5, 17.5, 2.6, (246, 236, 206))
    c.disc(12.5, 17.5, 1.0, (206, 58, 46))
    c.rect(6, 8, 15, 10, (250, 244, 226))  # title block
    c.hl(7, 13, 9, (60, 44, 60))
    c.vl(21, 7, 24, sh(sleeve, 0.62))  # sleeve mouth
    return c.im


# ---------------------------------------------------------------- jukebox
TUBES = ((236, 60, 48), (250, 150, 40), (250, 222, 70), (70, 200, 110), (70, 170, 240), (220, 90, 200))
JWOOD = (150, 96, 52)


def juke_depth(x, y):
    """Distance in from the arched outline (negative outside), and position along the arch."""
    dx = abs(x - 15.5)
    if y >= 12:
        return 10.5 - dx, float(y - 12)
    r = math.hypot(dx, y - 12)
    return 10.5 - r, -math.atan2(12 - y, dx) * 8.0


def tube_colour(t, on, f):
    seg = int((t + 16) // 4)
    if on:
        return TUBES[(seg + f) % len(TUBES)]
    return mix(sh(TUBES[seg % len(TUBES)], 0.5), (110, 96, 84), 0.45)


def jukebox(view, on, f):
    c = Canvas()
    base = (92, 56, 32)
    if view in ('S', 'N'):
        for y in range(1, 28):
            for x in range(4, 28):
                d, t = juke_depth(x, y)
                if d < 0:
                    continue
                if d < 1:
                    col = (58, 34, 22)
                elif view == 'N':
                    col = sh(JWOOD, 1.1) if d < 2 else sh(JWOOD, 0.9)
                elif d < 3:
                    col = tube_colour(t, on, f)
                    if on and d >= 2:
                        col = mix(col, (255, 255, 255), 0.4)
                elif d < 4:
                    col = (206, 210, 220) if (x < 15.5 or y < 8) else (150, 154, 166)
                elif y <= 12:
                    col = (64, 84, 128) if on else (30, 34, 48)
                elif y <= 15:
                    col = (196, 200, 210)
                else:
                    col = (206, 164, 72) if (x + y) % 2 else (176, 134, 54)
                c.p(x, y, col)
        if view == 'S':
            c.disc(15.5, 10, 4.2, (14, 14, 18), ry=1.7)  # record in the window
            c.hl(14, 17, 10, (206, 58, 46))
            c.line(19, 7, 17, 9, (214, 216, 224))
            c.hl(10, 21, 13, (232, 234, 240))
            for i, x in enumerate(range(10, 22, 2)):  # selector buttons
                c.p(x, 14, (214, 60, 50) if i % 2 == 0 else (246, 240, 220))
                c.p(x + 1, 14, (120, 124, 134))
            c.hl(10, 21, 15, (130, 134, 146))
            for x in (10, 13, 18, 21):  # chrome grille bars
                c.vl(x, 16, 26, (214, 216, 224))
            mid = TUBES[(f + 2) % len(TUBES)] if on else (118, 70, 60)
            c.vl(15, 16, 26, mid)
            c.vl(16, 16, 26, sh(mid, 0.8))
            if on:
                c.p(12, 8, (150, 180, 230))
                c.p(13, 7, (150, 180, 230))
        else:
            c.rect(10, 9, 21, 25, sh(JWOOD, 0.74))  # service panel
            c.hl(10, 21, 9, sh(JWOOD, 0.6))
            c.vl(10, 9, 25, sh(JWOOD, 0.6))
            for y in (12, 14, 16):
                c.hl(12, 19, y, (60, 38, 24))
            for x, y in ((11, 10), (20, 10), (11, 24), (20, 24)):
                c.p(x, y, (190, 170, 110))
            c.vl(22, 24, 27, (30, 30, 32))
            if on:  # light spilling round the edge
                for y in range(0, 28):
                    for x in range(3, 29):
                        d, t = juke_depth(x, y)
                        if -1.2 <= d < 0:
                            c.blend(x, y, tube_colour(t, True, f), 96)
        c.box(4, 27, 27, 30, base)
        c.hl(6, 25, 28, (176, 180, 190) if view == 'S' else sh(base, 1.2))
    else:
        cells = set()
        for y in range(3, 28):
            for x in range(9, 23):
                if y < 6 and x < 12 and math.hypot(x - 11.5, y - 5.5) > 3:
                    continue
                if y < 9 and x > 16 and math.hypot(x - 16.5, y - 8.5) > 6:
                    continue
                cells.add((x, y))
        for x, y in cells:
            edge = any((x + dx, y + dy) not in cells for dx, dy in ((1, 0), (-1, 0), (0, -1)))
            if edge:
                col = (58, 34, 22)
            elif x >= 20 or (y < 9 and x > 16 and math.hypot(x - 16.5, y - 8.5) > 4):
                col = tube_colour(y - 12.0, on, f)
                if on and x == 20:
                    col = mix(col, (255, 255, 255), 0.4)
            elif x == 19 or (y < 9 and x > 16 and math.hypot(x - 16.5, y - 8.5) > 3):
                col = (206, 210, 220)
            else:
                col = JWOOD if (y * 7 + x * 3) % 11 else sh(JWOOD, 0.86)
            c.p(x, y, col)
        c.vl(10, 7, 26, sh(JWOOD, 1.14))
        for y in (19, 21, 23):
            c.hl(12, 16, y, (70, 44, 26))
        c.box(8, 27, 23, 30, base)
        c.hl(10, 21, 28, sh(base, 1.2))
        c.hl(19, 22, 28, (176, 180, 190))
        if on:
            for y in range(5, 27):
                c.blend(23, y, tube_colour(y - 12.0, True, f), 90)
    return c.im


# ---------------------------------------------------------------- guitar amplifier
TOLEX = (54, 54, 62)
CLOTH = (172, 174, 164)


def guitar_amp(view, on, f):
    c = Canvas()
    lamp = LAMP_ON if on else LAMP_OFF
    if view == 'S':
        c.hl(12, 19, 6, (36, 34, 34))  # strap handle
        c.hl(12, 19, 5, (70, 66, 62))
        c.p(11, 6, CHROME)
        c.p(20, 6, CHROME)
        c.p(11, 7, CHROME)
        c.p(20, 7, CHROME)
        c.box(5, 8, 26, 30, TOLEX)
        c.rect(7, 10, 24, 13, (22, 22, 26))  # control panel
        c.hl(7, 24, 13, (150, 154, 162))
        for x in (8, 11, 14, 17):
            c.rect(x, 11, x + 1, 12, (232, 226, 206))
            c.p(x + 1, 12, (160, 154, 136))
            c.p(x, 11, (255, 252, 240))
        c.rect(21, 11, 22, 12, lamp)
        for y in range(15, 28):  # grille cloth
            for x in range(7, 25):
                col = CLOTH if (x + y) % 2 else sh(CLOTH, 0.88)
                d = math.hypot(x - 15.5, y - 21.5)
                if d < 5.2:
                    col = sh(col, 0.86 if d > 2 else 0.74)  # speaker behind the cloth
                c.p(x, y, col)
        c.hl(7, 24, 15, sh(CLOTH, 0.6))
        c.vl(7, 15, 27, sh(CLOTH, 0.7))
        c.hl(9, 12, 17, (238, 238, 244))  # badge
        c.p(13, 16, (238, 238, 244))
        for x, y in ((6, 9), (25, 9), (6, 29), (25, 29)):
            c.p(x, y, CHROME)
        if on:
            c.p(21, 11, (255, 196, 176))
            c.glow(21, 11, LAMP_ON, 0)
            for x, y in ((20, 11), (20, 12), (23, 11), (23, 12), (21, 10), (22, 10)):
                c.blend(x, y, LAMP_ON, 120)
    elif view == 'N':
        c.hl(12, 19, 6, (36, 34, 34))
        c.hl(12, 19, 5, (70, 66, 62))
        for x in (11, 20):
            c.p(x, 6, CHROME)
            c.p(x, 7, CHROME)
        c.box(5, 8, 26, 30, sh(TOLEX, 0.94))
        c.rect(7, 10, 24, 14, sh(TOLEX, 1.3))  # upper back panel
        c.hl(7, 24, 10, sh(TOLEX, 1.55))
        c.hl(7, 24, 15, (160, 164, 172))  # chassis edge
        c.rect(7, 16, 24, 23, (16, 16, 20))  # open back
        c.disc(15.5, 21.5, 4.6, (62, 64, 72))
        c.rect(7, 24, 24, 28, sh(TOLEX, 1.3))
        c.disc(15.5, 21.5, 2.3, (112, 114, 124))
        c.p(15, 21, (150, 152, 162))
        c.rect(7, 24, 10, 28, sh(TOLEX, 1.3))
        c.rect(21, 24, 24, 28, sh(TOLEX, 1.3))
        c.hl(7, 24, 24, sh(TOLEX, 1.55))
        for x in (9, 12, 19, 22):  # valves hanging from the chassis
            c.vl(x, 16, 17, (255, 160, 60) if on else (96, 100, 110))
            if on:
                c.blend(x, 18, (255, 140, 50), 110)
        c.vl(23, 26, 30, (24, 24, 26))
        for x, y in ((6, 9), (25, 9), (6, 29), (25, 29)):
            c.p(x, y, CHROME)
    else:
        c.rect(13, 6, 18, 7, (36, 34, 34))
        c.hl(13, 18, 5, (70, 66, 62))
        c.box(9, 8, 22, 30, sh(TOLEX, 0.97))
        for y in range(11, 29, 3):  # tolex grain
            for x in range(11, 19, 4):
                c.p(x + (y % 2) * 2, y, sh(TOLEX, 1.25))
        c.vl(19, 9, 29, sh(TOLEX, 0.7))
        c.vl(20, 15, 27, CLOTH)
        c.vl(21, 15, 27, sh(CLOTH, 0.8))
        c.rect(20, 10, 21, 13, (22, 22, 26))
        c.p(22, 11, (232, 226, 206))  # knob in profile
        c.p(21, 12, lamp)
        for x, y in ((10, 9), (21, 9), (10, 29), (21, 29)):
            c.p(x, y, CHROME)
        if on:
            c.blend(22, 12, LAMP_ON, 200)
            c.blend(23, 12, LAMP_ON, 110)
    return c.im


# ---------------------------------------------------------------- film projector
PBODY = (96, 106, 100)
PDARK = (58, 60, 68)
BEAM = (255, 246, 196)


def reel(c, cx, cy, film, f, turn):
    """A film reel seen flat on: rim, wound film, three lightening holes that turn."""
    for y in range(SIZE):
        for x in range(SIZE):
            r = math.hypot(x - cx, y - cy)
            if r <= 5.3:
                if r > 4.3:
                    col = (176, 178, 186) if (y < cy or x < cx) else (132, 134, 144)
                elif r <= film:
                    col = (44, 38, 36) if int(r * 2) % 2 else (58, 50, 46)
                else:
                    col = (150, 152, 162)
                c.p(x, y, col)
    for k in range(3):
        a = turn * f * math.pi * 2 / 9 + k * math.pi * 2 / 3
        c.p(round(cx + 2.9 * math.cos(a)), round(cy + 2.9 * math.sin(a)), (30, 30, 36))
    c.p(round(cx), round(cy), (226, 228, 234))


def tripod(c):
    col, lit = PDARK, sh(PDARK, 1.5)
    c.line(15, 24, 10, 30, col)
    c.line(16, 24, 21, 30, col)
    c.vl(15, 24, 30, lit)
    c.vl(16, 24, 30, col)
    c.hl(9, 11, 30, col)
    c.hl(20, 22, 30, col)


def film_projector(view, on, f):
    c = Canvas()
    if view == 'E':
        tripod(c)
        c.line(18, 14, 20, 9, PDARK)  # reel arms
        c.line(11, 14, 9, 8, PDARK)
        c.box(5, 13, 10, 22, (74, 78, 84))  # lamp house
        for y in (15, 17, 19):
            c.hl(6, 8, y, (255, 170, 70) if on and (y + f) % 2 else (40, 42, 48))
        c.box(9, 14, 21, 23, PBODY)
        c.rect(12, 16, 17, 21, sh(PBODY, 0.8))  # film gate door
        c.hl(12, 17, 16, sh(PBODY, 0.62))
        c.vl(12, 16, 21, sh(PBODY, 0.62))
        c.p(16, 19, (210, 212, 220))
        c.p(19, 21, (206, 60, 50) if on else (110, 40, 36))
        c.rect(22, 17, 25, 20, (44, 44, 50))  # lens barrel
        c.hl(22, 25, 17, (90, 92, 102))
        c.vl(26, 17, 20, BEAM if on else (140, 180, 214))
        reel(c, 9, 6, 2.2, f, 1)   # take-up reel, nearly empty
        reel(c, 20, 8, 3.6, f, 1)  # feed reel
        c.outline()
        if on:
            for x in range(27, 32):
                h = 1 + (x - 26) * 0.55
                for y in range(SIZE):
                    if abs(y - 18.5) <= h:
                        c.blend(x, y, BEAM, 190 - (x - 27) * 26 - (18 if f == 1 else 0))
    else:
        north = view == 'N'
        if north and on:  # beam leaving away from the viewer
            for y in range(7, 14):
                w = 1.5 + (13 - y) * 0.5
                for x in range(SIZE):
                    if abs(x - 15.5) <= w:
                        c.blend(x, y, BEAM, 60 + (y - 7) * 14 - (18 if f == 1 else 0))
        tripod(c)
        # the two reels seen nearly edge on, the far one peeking past the near one
        near, far = ((19.5, 8.0), (16.5, 5.5)) if north else ((11.5, 8.0), (14.5, 5.5))
        for (cx, cy), tone in ((far, 0.8), (near, 1.0)):
            c.disc(cx, cy, 2.6, sh((176, 178, 186), tone), ry=5.4)
            c.disc(cx, cy, 1.5, sh((52, 46, 44), tone), ry=4.2)
            c.p(cx, cy, sh((226, 228, 234), tone))
            if on:
                c.p(cx, cy - 3 + 3 * f, sh((120, 110, 104), tone))
        c.box(10, 13, 21, 24, PBODY if not north else (74, 78, 84))
        if north:
            for y in (15, 17, 19):
                c.hl(12, 19, y, (255, 170, 70) if on and (y + f) % 2 else (40, 42, 48))
            c.rect(13, 21, 14, 22, (120, 124, 132))
            c.vl(18, 22, 24, (26, 26, 28))
            c.line(18, 25, 20, 27, (26, 26, 28))
        else:
            c.disc(15.5, 18.5, 3.9, (40, 40, 46))
            c.disc(15.5, 18.5, 2.9, (84, 86, 96))
            c.disc(15.5, 18.5, 2.0, BEAM if on else (96, 140, 180))
            if on:
                c.p(15, 18, (255, 255, 255))
                c.p(16, 18, (255, 255, 255))
            else:
                c.p(15, 17, (190, 220, 240))
            c.p(19, 22, (206, 60, 50) if on else (110, 40, 36))
            c.p(12, 15, (210, 212, 220))
        c.outline()
        if on and not north:  # lens flare
            n = (5, 6, 5)[f]
            for i in range(4, n + 1):
                a = 150 - (i - 4) * 50
                for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                    c.blend(15 + (dx > 0) + dx * i, 18 + (dy > 0) + dy * i, BEAM, a)
            for dx, dy in ((1, 1), (-1, 1), (1, -1), (-1, -1)):
                c.blend(15 + (dx > 0) + dx * 3, 18 + (dy > 0) + dy * 3, BEAM, 90 if f != 1 else 140)
    return c.im


# ---------------------------------------------------------------- items
def vacuum_cleaner():
    c = Canvas()
    body, bag = (64, 168, 170), (156, 44, 52)
    c.line(16, 21, 24, 3, (176, 180, 188))  # handle tube
    c.line(24, 3, 26, 2, (34, 34, 38))  # grip
    c.p(27, 3, (34, 34, 38))
    for i in range(24):  # cloth bag hanging along the handle
        t = i / 23.0
        cx, cy = 14.6 + 5.2 * t, 20.5 - 11.5 * t
        r = 3.3 - 1.3 * t
        for y in range(SIZE):
            for x in range(SIZE):
                d = math.hypot(x - cx, y - cy)
                if d <= r:
                    c.p(x, y, bag)
    for y in range(SIZE):
        for x in range(SIZE):
            if c.px[x, y][:3] == bag:
                if c.px[x - 1, y][3] == 0 or c.px[x, y - 1][3] == 0:
                    c.p(x, y, sh(bag, 1.3))
                elif c.px[x + 1, y][3] == 0 or c.px[x, y + 1][3] == 0:
                    c.p(x, y, sh(bag, 0.72))
    c.rect(15, 15, 16, 16, (236, 226, 196))  # maker's patch
    c.p(19, 9, CHROME)
    c.p(20, 9, CHROME)
    c.p(21, 9, CHROME)
    c.disc(13.5, 23.5, 3.2, body)  # motor housing
    for y in range(22, 29):  # low hood, rounded toward the front (left)
        for x in range(3, 20):
            if ((x - 11.5) / 8.2) ** 2 + ((y - 27.5) / 5.0) ** 2 <= 1 or (x >= 12 and y >= 24):
                c.p(x, y, body)
    for x in range(4, 19):
        for y in range(21, 29):
            if c.px[x, y][:3] == body and c.px[x, y - 1][3] == 0:
                c.p(x, y, sh(body, 1.25))
    c.hl(7, 18, 26, CHROME)  # chrome band
    c.hl(4, 19, 28, (40, 40, 46))  # rubber bumper
    c.hl(5, 19, 27, sh(body, 0.74))
    c.rect(4, 25, 5, 26, (250, 240, 170))  # headlight
    c.disc(17.5, 28.0, 1.9, (44, 44, 50))
    c.p(17, 28, (170, 172, 180))
    c.outline()
    return c.im


def electric_guitar():
    c = Canvas()
    red, lit, dark = (200, 44, 40), (240, 96, 84), (140, 26, 30)
    body = set()
    for y in range(SIZE):
        for x in range(SIZE):
            if (math.hypot(x - 10.5, y - 22.5) <= 5.4 or math.hypot(x - 14.0, y - 18.0) <= 4.3
                    or math.hypot(x - 11.8, y - 13.2) <= 2.2 or math.hypot(x - 19.4, y - 20.2) <= 2.2):
                body.add((x, y))
    for x, y in body:
        col = red
        if (x - 1, y) not in body or (x, y - 1) not in body:
            col = lit
        elif (x + 1, y) not in body or (x, y + 1) not in body:
            col = dark
        c.p(x, y, col)
    for x, y in body:  # white pickguard along the strings
        if math.hypot(x - 14.0, y - 20.0) <= 2.9 and (x + 1, y) in body and (x, y + 1) in body:
            c.p(x, y, (244, 240, 228))
    for px_, py_ in ((14, 18), (12, 20)):  # pickups
        c.line(px_ - 1, py_ - 1, px_ + 1, py_ + 1, (40, 36, 36))
    c.line(9, 21, 11, 23, (200, 204, 212))  # bridge
    c.p(15, 22, (40, 36, 36))  # controls
    c.p(13, 24, (40, 36, 36))
    for i in range(11):  # neck
        x, y = 16 + i, 16 - i
        fret = i % 3 == 1
        c.p(x, y, (176, 146, 104) if fret else (124, 80, 50))
        c.p(x, y - 1, (220, 182, 122))
    for x, y in ((26, 4), (27, 4), (27, 3), (28, 3), (28, 2), (29, 2), (27, 5), (28, 4), (29, 3)):
        c.p(x, y, (226, 192, 132))  # headstock
    c.p(27, 3, (246, 220, 166))
    c.p(28, 4, (110, 100, 90))
    c.p(29, 3, (110, 100, 90))
    c.outline()
    return c.im


def cinema_screen():
    c = Canvas()
    metal, lit = (62, 64, 72), (104, 108, 118)
    for x in (5, 26):  # stand legs and feet
        c.vl(x, 23, 30, lit)
        c.vl(x + 1, 23, 30, metal)
        c.hl(x - 2, x + 3, 30, metal)
        c.hl(x - 1, x + 2, 29, lit)
    c.hl(7, 25, 27, metal)  # brace
    c.rect(1, 2, 30, 3, metal)  # roller case
    c.hl(2, 29, 2, lit)
    c.rect(1, 4, 30, 23, (28, 28, 34))  # black masking
    for y in range(5, 22):
        for x in range(2, 30):
            col = (244, 244, 240)
            if y >= 19:
                col = (226, 228, 228)
            elif (x + y * 2) in (28, 29, 30, 40, 41):
                col = (255, 255, 255)
            elif y == 5 or x == 29:
                col = (232, 234, 234)
            c.p(x, y, col)
    c.rect(1, 22, 30, 23, metal)  # bottom dowel
    c.hl(2, 29, 22, lit)
    return c.im


# ---------------------------------------------------------------- sheet
# name, drawing, frames in the _on state, delay of each frame in ds
STRUCTURES = (
    ('air_conditioner', air_conditioner, 3, 3),
    ('dishwasher', dishwasher, 1, 0),
    ('microwave', microwave, 1, 0),
    ('record_player', record_player, 3, 2),
    ('jukebox', jukebox, 4, 4),
    ('guitar_amp', guitar_amp, 1, 0),
    ('film_projector', film_projector, 3, 1),
)
ITEMS = (
    ('vacuum_cleaner', vacuum_cleaner),
    ('vinyl_record', vinyl_record),
    ('electric_guitar', electric_guitar),
    ('cinema_screen', cinema_screen),
)


def four_dirs(draw, on, f):
    east = draw('E', on, f)
    return [draw('S', on, f), draw('N', on, f), east, ImageOps.mirror(east)]


def build():
    """List of (state, metadata keys, images); images run frame by frame, SOUTH NORTH EAST WEST in each."""
    states = []
    for name, draw, frames, delay in STRUCTURES:
        states.append((name, {'dirs': '4', 'frames': '1'}, four_dirs(draw, False, 0)))
        keys = {'dirs': '4', 'frames': str(frames)}
        if frames > 1:
            keys['delay'] = ','.join([str(delay)] * frames)
        images = [im for f in range(frames) for im in four_dirs(draw, True, f)]
        states.append((name + '_on', keys, images))
    for name, draw in ITEMS:
        states.append((name, {'dirs': '1', 'frames': '1'}, [draw()]))
    return states


def dmi_bytes(states):
    images = [im for _, _, ims in states for im in ims]
    cols = 16
    sheet = Image.new('RGBA', (cols * SIZE, ((len(images) + cols - 1) // cols) * SIZE))
    for i, im in enumerate(images):
        sheet.paste(im, ((i % cols) * SIZE, (i // cols) * SIZE))
    text = '# BEGIN DMI\nversion = 4.0\n\twidth = %d\n\theight = %d\n' % (SIZE, SIZE)
    for name, keys, _ in states:
        text += 'state = "%s"\n' % name
        for key, value in keys.items():
            text += '\t%s = %s\n' % (key, value)
    text += '# END DMI\n'
    meta = PngImagePlugin.PngInfo()
    meta.add_text('Description', text, zip=True)
    out = io.BytesIO()
    sheet.save(out, format='PNG', pnginfo=meta, optimize=True)
    return out.getvalue()


def check_drawing(states):
    problems = []
    for name, keys, images in states:
        if len(images) != int(keys['dirs']) * int(keys['frames']):
            problems.append('%s: image count does not match dirs x frames' % name)
        for i, im in enumerate(images):
            if im.size != (SIZE, SIZE):
                problems.append('%s[%d]: wrong size' % (name, i))
            elif im.getchannel('A').getbbox() is None:
                problems.append('%s[%d]: empty' % (name, i))
        frames = int(keys['frames'])
        if frames > 1:
            dirs = int(keys['dirs'])
            for d in range(dirs):
                seen = {images[f * dirs + d].tobytes() for f in range(frames)}
                if d != 1 and len(seen) < 2:
                    problems.append('%s dir %d: animation does not move' % (name, d))
    return problems


def preview(states, path, scale=5):
    cell = SIZE * scale + 6
    label_h = 14
    rows = len(STRUCTURES) + 1
    width = 8 + 4 * cell + 24 + 16 * cell
    height = 22 + rows * (label_h * 2 + cell + 8)
    sheet = Image.new('RGBA', (width, height), (38, 38, 42, 255))
    draw = ImageDraw.Draw(sheet)
    draw.text((8, 5), 'icons/obj/postwar_home.dmi - dirs run SOUTH NORTH EAST WEST, frames left to right', fill=(236, 236, 236))
    by_name = {name: (keys, images) for name, keys, images in states}
    floor_n = [0]

    def tile(im, x, y):
        floor = FLOORS[floor_n[0] % len(FLOORS)]
        back = Image.new('RGBA', (SIZE, SIZE), floor + (255,))
        back.alpha_composite(im)
        sheet.paste(back.resize((SIZE * scale, SIZE * scale), Image.NEAREST), (x, y))

    def block(name, x, y):
        keys, images = by_name[name]
        dirs, frames = int(keys['dirs']), int(keys['frames'])
        note = '%s  (%d dir%s, %d frame%s%s)' % (name, dirs, 's' if dirs > 1 else '', frames, 's' if frames > 1 else '',
                                                 ', delay ' + keys['delay'] if 'delay' in keys else '')
        draw.text((x, y), note, fill=(236, 236, 236))
        for i, im in enumerate(images):
            if dirs > 1:
                draw.text((x + i * cell, y + label_h), 'SNEW'[i % dirs] + (' f%d' % (i // dirs + 1) if frames > 1 else ''), fill=(170, 170, 176))
            tile(im, x + i * cell, y + label_h * 2)
        return len(images) * cell

    y = 22
    for name, _, _, _ in STRUCTURES:
        block(name, 8, y)
        block(name + '_on', 8 + 4 * cell + 24, y)
        floor_n[0] += 1
        y += label_h * 2 + cell + 8
    x = 8
    for name, _ in ITEMS:
        x += max(block(name, x, y), 150) + 24
        floor_n[0] += 1
    Path(path).parent.mkdir(parents=True, exist_ok=True)
    sheet.convert('RGB').save(path)


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument('--out', default=DEFAULT_OUT, help='sheet to write (default %(default)s, relative to the current directory)')
    parser.add_argument('--check', action='store_true', help='verify the sheet at --out instead of writing it')
    parser.add_argument('--preview', help='also write a labelled review PNG')
    args = parser.parse_args()
    states = build()
    problems = check_drawing(states)
    if problems:
        print('\n'.join(problems))
        return 1
    data = dmi_bytes(states)
    out = Path(args.out)
    if args.check:
        if not same_dmi(out, data):
            print('%s is not what this script draws; rerun it without --check' % out)
            return 1
        print('%s matches (%d states)' % (out, len(states)))
    else:
        out.parent.mkdir(parents=True, exist_ok=True)
        out.write_bytes(data)
        print('wrote %s (%d states, %d bytes)' % (out, len(states), len(data)))
    if args.preview:
        preview(states, args.preview)
        print('wrote %s' % args.preview)
    return 0


if __name__ == '__main__':
    sys.exit(main())
