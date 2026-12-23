#!/usr/bin/env python3
"""Draw the concert stage gear: speakers, lights, truss, decks and light beams.

Plain scripted pixel work with Pillow; nothing is random, so a rerun writes the
same bytes. The sheets:

  icons/obj/concert.dmi        32x32  small gear, stage deck, truss, hand items
  icons/obj/concert_tall.dmi   32x64  speaker towers, screen, stands, racks
  icons/obj/concert_wide.dmi   64x32  DJ decks, desks, drum kit, stage keyboard
  icons/effects/falling_paper.dmi  32x32  bits of paper in the air and on the floor, white, tinted in game
  icons/effects/concert_light.dmi  320x320  beam, laser fan and pool, white, tinted in game

The lamps only have an off and a lit picture; all movement is done in game
(concert_gear.dm). Paper tumbles in its picture and falls in game (concert_paper.dm).

  python3 tests/sprites/create_concert.py                  write the sheets
  python3 tests/sprites/create_concert.py --check          compare with the sheets
  python3 tests/sprites/create_concert.py --preview <png>  also write a labelled picture
"""
import argparse
import io
import math
import sys
from pathlib import Path

from PIL import Image, ImageDraw, PngImagePlugin

ROOT = Path(__file__).resolve().parents[2]
INK = (18, 18, 24)
CASE = (46, 47, 56)
CASE_HI = (72, 74, 86)
CASE_LO = (30, 31, 38)
CLOTH = (36, 37, 44)
STEEL = (150, 154, 164)
STEEL_HI = (202, 206, 214)
STEEL_LO = (92, 95, 106)
CONE = (24, 24, 30)
CONE_HI = (66, 68, 80)
LAMP_OFF = (92, 104, 124)
# Truss is painted black, as stage truss often is: bright tubes with lacing between them make a bold zigzag.
TUBE = (62, 64, 74)
TUBE_HI = (84, 87, 99)
LACE = (46, 48, 56)
LACE_LIT = (66, 69, 80)
LAMP_ON = (255, 246, 214)


def sh(c, f):
    return tuple(max(0, min(255, int(round(v * f)))) for v in c[:3])


def mix(a, b, t):
    return tuple(int(round(a[i] * (1 - t) + b[i] * t)) for i in range(3))


class Pic:
    def __init__(self, w=32, h=32):
        self.w, self.h = w, h
        self.im = Image.new("RGBA", (w, h))
        self.px = self.im.load()

    def p(self, x, y, c, a=255):
        if 0 <= x < self.w and 0 <= y < self.h:
            self.px[int(x), int(y)] = tuple(c[:3]) + (a,)

    def rect(self, x0, y0, x1, y1, c):
        for y in range(y0, y1 + 1):
            for x in range(x0, x1 + 1):
                self.p(x, y, c)

    def line(self, x0, y0, x1, y1, c):
        n = max(abs(x1 - x0), abs(y1 - y0), 1)
        for i in range(n + 1):
            self.p(round(x0 + (x1 - x0) * i / n), round(y0 + (y1 - y0) * i / n), c)

    def disc(self, cx, cy, rx, c, ry=None):
        ry = rx if ry is None else ry
        for y in range(self.h):
            for x in range(self.w):
                if ((x - cx) / rx) ** 2 + ((y - cy) / ry) ** 2 <= 1:
                    self.p(x, y, c)

    def box(self, x0, y0, x1, y1, c):
        """A dark-edged box lit from the top left."""
        self.rect(x0, y0, x1, y1, INK)
        self.rect(x0 + 1, y0 + 1, x1 - 1, y1 - 1, c)
        self.rect(x0 + 1, y0 + 1, x1 - 1, y0 + 1, sh(c, 1.35))
        self.rect(x0 + 1, y0 + 2, x0 + 1, y1 - 1, sh(c, 1.18))
        self.rect(x1 - 1, y0 + 2, x1 - 1, y1 - 1, sh(c, 0.8))
        self.rect(x0 + 2, y1 - 1, x1 - 1, y1 - 1, sh(c, 0.7))

    def cone(self, cx, cy, r):
        """A speaker cone: surround, paper, dust cap with one glint."""
        self.disc(cx, cy, r, INK)
        self.disc(cx, cy, r - 0.9, CONE_HI)
        self.disc(cx, cy, r - 1.8, CONE)
        self.disc(cx + 0.3, cy + 0.4, max(1.2, r * 0.62), sh(CONE_HI, 0.72))
        self.disc(cx, cy, max(0.8, r * 0.34), CONE_HI)
        self.p(int(cx - r * 0.2), int(cy - r * 0.25), STEEL)

    def shadow(self, x0, x1, y):
        for x in range(x0, x1 + 1):
            if not self.px[x, y][3]:
                self.p(x, y, (0, 0, 0), 70)


# ---------------------------------------------------------------- 32x32
def sub(on=False):
    c = Pic()
    c.box(1, 6, 30, 30, CASE)
    c.rect(4, 9, 27, 27, CLOTH)
    c.cone(15.5, 18, 8.6)
    for x in (3, 28):
        for y in (8, 28):
            c.p(x, y, STEEL_LO)
    c.rect(13, 28, 18, 28, sh(STEEL_LO, 0.9))
    c.shadow(2, 29, 31)
    return c


def wedge(direction):
    """A floor monitor; its face tips up towards the way it points."""
    c = Pic()
    if direction in ("S", "N"):
        c.box(3, 15, 28, 28, CASE)
        if direction == "S":
            c.rect(5, 17, 26, 25, CLOTH)
            c.cone(11.5, 21, 4.4)
            c.cone(20.5, 21, 4.4)
            c.rect(5, 26, 26, 26, CASE_LO)
        else:
            c.rect(5, 18, 26, 26, CASE_LO)
            c.rect(12, 20, 19, 23, STEEL_LO)
            c.rect(13, 21, 18, 22, INK)
    else:
        for y in range(14, 29):
            x1 = 14 + (y - 14)
            c.rect(6, y, min(27, x1), y, CASE if y > 15 else CASE_HI)
        c.line(14, 14, 27, 27, sh(CLOTH, 1.5))
        c.line(13, 14, 26, 27, CLOTH)
        c.line(15, 14, 28, 27, INK)
        c.rect(6, 28, 28, 28, INK)
        c.rect(5, 14, 5, 28, INK)
        c.rect(6, 13, 14, 13, INK)
        c.rect(8, 19, 11, 21, STEEL_LO)
        if direction == "W":
            c.im = c.im.transpose(Image.FLIP_LEFT_RIGHT)
            c.px = c.im.load()
    c.shadow(5, 27, 29)
    return c


# Lamps have a picture for each way they can point, in the order a .dmi keeps them. AIM is right and towards the viewer.
WAYS = ("S", "N", "E", "W", "SE", "SW", "NE", "NW")
AIM = {"S": (0, 1), "N": (0, -1), "E": (1, 0), "W": (-1, 0), "SE": (0.7, 0.7), "SW": (-0.7, 0.7), "NE": (0.7, -0.7), "NW": (-0.7, -0.7)}


def can(c, cx, cy, r, length, way, tilt, on, body=CASE):
    """A round lamp on its pivot at (cx, cy), pointing `way` over the ground and tipped down by tilt degrees (up if negative)."""
    dx, dy = AIM[way]
    flat, down = math.cos(math.radians(tilt)), math.sin(math.radians(tilt))
    vx, vy = dx * flat * length, (down * 0.85 + dy * flat * 0.4) * length
    at = lambda t: (cx + vx * t, cy + vy * t)
    steps = [i / 12 for i in range(-4, 9)]
    for grow, shade in ((0.95, INK), (0, body)):
        for t in steps:
            c.disc(*at(t), r + grow - (0.9 if t < -0.2 else 0), shade)
    for t in steps[2:9]:  # light along the top
        x, y = at(t)
        c.p(round(x - r * 0.35), round(y - r * 0.78), sh(body, 1.45))
        c.p(round(x - r * 0.05), round(y - r * 0.82), sh(body, 1.3))
    x, y = at(0.67)
    size = math.hypot(vx, vy) or 1
    ux, uy = vx / size, vy / size
    seen = max(0, min(1, dy * flat * 0.75 - down * 0.1 + 0.42))
    if dy > -0.5:
        for rim, colour in ((r - 0.7, INK), (r - 1.6, LAMP_ON if on else LAMP_OFF), (r - 3.7, (255, 255, 250) if on else sh(LAMP_OFF, 1.35))):
            if rim > 0:
                for py in range(c.h):
                    for px in range(c.w):
                        a, b = (px - x) * ux + (py - y) * uy, -(px - x) * uy + (py - y) * ux
                        if (a / max(0.62, rim * seen)) ** 2 + (b / rim) ** 2 <= 1:
                            c.p(px, py, colour)
    else:  # its back: cooling slots, and a rim of light past the far edge
        bx, by = at(-0.2)
        for k in (-2, 0, 2):
            w = round(r * 0.45)
            c.rect(round(bx - w), round(by + k), round(bx + w), round(by + k), CASE_LO)
        if on and dx:
            for k in range(-2, 3):
                c.p(round(x + ux * (r - 0.4) - uy * k), round(y + uy * (r - 0.4) + ux * k), LAMP_ON)


def yoke(c, cx, top, bottom, reach, way, front):
    """The arms of a yoke, which stand to the left and right of the way the lamp points. Draws the ones behind the lamp, or in front."""
    dx, dy = AIM[way]
    for side in (-1, 1):
        ax, ay = cx - dy * reach * side, dx * side
        if (ay > 0.3 if front else ay <= 0.3):
            x = round(ax - 1.5)
            if abs(dy) > 0.3 or front:
                c.box(x, top, x + 3, bottom + (1 if ay > 0.3 else 0), CASE_HI)


def turned_box(c, wide, deep, y0, y1, way, body=CASE):
    """A box turned halfway between two directions, so that two of its sides show. -> (first, last) column of the side that is `wide`,
    the front when way is SE or SW and the back when it is NE or NW."""
    a, b = round(wide * 0.7), round(deep * 0.7)
    left = 16 - (a + b) // 2
    wide_left = way in ("SW", "NE")
    split = left + (a if wide_left else b)
    c.box(left, y0, left + a + b - 1, y1, body)
    side = (split, left + a + b - 2) if wide_left else (left + 1, split - 1)
    c.rect(side[0], y0 + 1, side[1], y1 - 1, sh(body, 0.78))
    c.rect(split, y0, split, y0, sh(body, 1.45))
    return (left + 1, split - 1) if wide_left else (split, left + a + b - 2)


def par(on, way="S"):
    """A round floor can on a yoke, tipped up."""
    c = Pic()
    dx, dy = AIM[way]
    w = 7 if abs(dy) > 0.3 else 4
    c.rect(15 - w, 27, 16 + w, 28, INK)
    c.rect(16 - w, 27, 15 + w, 27, STEEL_LO)
    if abs(dy) > 0.3:
        c.line(8, 17, 8, 27, STEEL_LO)
        c.line(23, 17, 23, 27, STEEL_LO)
    can(c, 15.5, 18 if dy >= 0 else 17, 6.3, 9 if dy >= 0 else 5, way, -28 if dy <= 0 else -6, on, CASE_HI)
    if not dy:
        c.rect(15, 18, 16, 27, STEEL_LO)
    c.shadow(8, 24, 29)
    return c


def mover(on, way="S"):
    """A moving head hung from a clamp: base above, yoke, head below, pointing the given way."""
    c = Pic()
    c.rect(14, 0, 17, 2, STEEL)
    c.rect(14, 0, 14, 2, STEEL_HI)
    side = way in ("E", "W")
    c.box(10 if side else 8, 3, 21 if side else 23, 9, CASE)
    if way in ("S", "SE", "SW"):
        c.rect(11, 5, 15, 6, (40, 86, 92))
        c.p(20, 6, (112, 196, 120))
    else:
        for x in range(12, 20, 2):
            c.rect(x, 5, x, 7, CASE_LO)
    yoke(c, 15.5, 10, 19, 6, way, False)
    can(c, 15.5, 17, 5.4, 7, way, 32, on)
    yoke(c, 15.5, 10, 19, 6, way, True)
    return c


def truss(vertical=False):
    """Black box truss with a diagonal lacing, see-through between the tubes."""
    c = Pic()
    for x0, x1 in ((0, 8), (16, 24)):
        for up in (0, 1):
            c.line(x0, 19 - up, x1, 13 - up, LACE)
            c.line(x1, 13 - up, x0 + 15, 19 - up, LACE)
    for y in (10, 21):
        c.rect(0, y - 1, 31, y + 1, TUBE)
        c.rect(0, y - 1, 31, y - 1, TUBE_HI)
        c.rect(0, y + 2, 31, y + 2, INK)
        c.rect(0, y - 2, 31, y - 2, INK)
    if vertical:
        c.im = c.im.transpose(Image.ROTATE_90)
        c.px = c.im.load()
    return c


def truss_side():
    """One side of a truss, seen level, its foot in the lowest row: for the 2.5D view."""
    c = Pic()
    for x0 in (0, 16):
        c.line(x0, 29, x0 + 8, 23, LACE_LIT)
        c.line(x0 + 8, 23, x0 + 15, 29, LACE_LIT)
    for y in (21, 29):
        c.rect(0, y, 31, y, TUBE_HI)
        c.rect(0, y + 1, 31, y + 2, TUBE)
    return c


def truss_lid():
    """The top of a truss, along the south edge of its tile."""
    c = Pic()
    for x0 in (0, 16):
        c.line(x0, 29, x0 + 8, 23, LACE)
        c.line(x0 + 8, 23, x0 + 15, 29, LACE)
    for y in (21, 29):
        c.rect(0, y, 31, y + 2, TUBE_HI)
        c.rect(0, y + 2, 31, y + 2, TUBE)
    return c


def hazer(on):
    c = Pic()
    c.box(4, 14, 27, 27, CASE)
    c.rect(6, 17, 12, 24, CASE_LO)
    c.disc(9, 20.5, 2.6, INK)
    c.disc(9, 20.5, 1.6, STEEL_LO)
    c.rect(16, 17, 24, 20, INK)
    c.rect(17, 18, 21, 19, (64, 128, 132) if on else (34, 52, 56))
    c.p(23, 18, (112, 196, 120) if on else CASE_HI)
    c.rect(11, 11, 20, 12, STEEL_LO)
    c.rect(11, 10, 20, 10, STEEL)
    c.rect(11, 13, 12, 13, INK)
    c.rect(19, 13, 20, 13, INK)
    c.rect(6, 28, 8, 28, INK)
    c.rect(23, 28, 25, 28, INK)
    c.shadow(5, 26, 29)
    return c


def flight_case():
    c = Pic()
    body = (52, 60, 78)
    c.box(2, 9, 29, 28, body)
    for y in (9, 17, 28):
        c.rect(2, y, 29, y, STEEL_LO)
    c.rect(3, 10, 28, 10, STEEL)
    for x in (2, 29):
        c.rect(x, 9, x, 28, STEEL_LO)
    for x, y in ((2, 9), (28, 9), (2, 27), (28, 27)):
        c.rect(x, y, x + 1, y + 1, STEEL_HI)
    for x in (8, 22):
        c.rect(x, 15, x + 2, 19, STEEL)
        c.p(x + 1, 17, INK)
    c.rect(13, 21, 18, 23, INK)
    c.rect(14, 21, 17, 21, STEEL)
    c.rect(5, 29, 7, 30, INK)
    c.rect(24, 29, 26, 30, INK)
    c.shadow(8, 23, 29)
    return c


# What lies in the foam of an open case, as (x across it, colour) from left to right.
CABLES = ((6, (206, 92, 74)), (15, (92, 176, 168)), (24, (222, 178, 88)))
MICS = (7, 13, 19, 25)
GELS = ((5, (196, 92, 132)), (13, (222, 164, 84)), (21, (76, 152, 186)))
FOAM, FOAM_LO = (58, 59, 70), (38, 39, 48)


def open_case(gear):
    """A flight case with its lid up: cables under microphones, or lamps under their colour filters."""
    c = Pic()
    body = (52, 60, 78)
    c.box(2, 1, 29, 14, body)  # the lid, standing up behind
    c.rect(4, 3, 27, 13, FOAM_LO)
    c.box(2, 17, 29, 28, body)
    c.rect(3, 13, 28, 18, FOAM)
    c.rect(3, 13, 28, 13, INK)
    for x in (2, 29):
        c.rect(x, 1, x, 28, STEEL_LO)
    c.rect(2, 1, 29, 1, STEEL)
    c.rect(2, 19, 29, 19, STEEL)
    c.rect(2, 28, 29, 28, STEEL_LO)
    for x, y in ((2, 1), (28, 1), (2, 27), (28, 27)):
        c.rect(x, y, x + 1, y + 1, STEEL_HI)
    if gear == "cables":
        for x in MICS:
            c.rect(x - 1, 5, x, 6, STEEL_HI)
            c.p(x, 6, STEEL)
            c.rect(x - 1, 7, x, 10, CASE_HI)
        for x, tie in CABLES:
            c.disc(x + 0.5, 15.5, 4, INK, 2.6)
            c.disc(x + 0.5, 15, 3.6, CASE_HI, 2)
            c.disc(x + 0.5, 15, 1.6, INK, 0.8)
            c.rect(x, 16, x + 1, 18, tie)
    else:
        for x, gel in GELS:
            c.rect(x, 4, x + 5, 10, INK)
            c.rect(x + 1, 5, x + 4, 9, gel)
        for x in (7, 16, 25):
            c.disc(x, 15.5, 3.8, INK, 2.8)
            c.disc(x, 15.3, 3, STEEL_LO, 2)
            c.disc(x, 15.3, 2, LAMP_OFF, 1.2)
            c.p(x - 1, 15, STEEL_HI)
    for x in (8, 22):
        c.rect(x, 21, x + 2, 24, STEEL)
        c.p(x + 1, 23, INK)
    c.rect(13, 23, 18, 25, INK)
    c.rect(14, 23, 17, 23, STEEL)
    c.rect(5, 29, 7, 30, INK)
    c.rect(24, 29, 26, 30, INK)
    c.shadow(8, 23, 29)
    return c


def cable_ramp():
    c = Pic()
    c.rect(0, 10, 31, 21, INK)
    c.rect(0, 11, 31, 20, (62, 62, 68))
    c.rect(0, 11, 31, 11, (92, 92, 98))
    c.rect(0, 14, 31, 17, (92, 82, 56))
    c.rect(0, 14, 31, 14, (108, 97, 68))
    c.rect(0, 17, 31, 17, (78, 70, 50))
    c.rect(0, 20, 31, 20, (44, 44, 50))
    return c


def stage_deck():
    """Matt black boards: one even tone with a faint seam, so a large stage stays calm."""
    c = Pic()
    c.rect(0, 0, 31, 31, (47, 47, 53))
    for x, y in ((5, 7), (21, 4), (13, 19), (27, 25), (8, 28), (18, 12)):
        c.p(x, y, (51, 51, 57))
        c.p(x + 1, y, (51, 51, 57))
    for x, y in ((11, 5), (25, 14), (3, 17), (16, 27), (22, 21)):
        c.p(x, y, (44, 44, 50))
    return c


def dance_floor():
    """Sealed dark resin for the crowd: a single tone with a soft mottle."""
    c = Pic()
    c.rect(0, 0, 31, 31, (58, 57, 66))
    for i in range(26):
        x, y = (i * 13 + 5) % 31, (i * 19 + 3) % 31
        c.p(x, y, (61, 60, 69) if i % 2 else (55, 54, 63))
    return c


def club_carpet():
    """Short plain carpet in light greys: each colour of it is a tint, and none has a pattern."""
    c = Pic()
    c.rect(0, 0, 31, 31, (222, 222, 226))
    for i in range(60):
        x, y = (i * 13 + 5) % 32, (i * 23 + i // 7 + 3) % 32
        c.p(x, y, (230, 230, 234) if i % 2 else (212, 212, 217))
    return c


def gallery_front(piece):
    """-> four pictures of the solid front of a gallery, in the pieces railing_built.dm joins:
    the front itself ("mid"), its posts at end "a" and "b", or all of it."""
    face, rail, post = (54, 56, 68), (96, 100, 114), (72, 75, 88)
    out = []
    for d in "SNEW":
        c = Pic()
        if d in "SN":
            top = 19 if d == "S" else 0
            tone = face if d == "S" else sh(face, 0.82)
            if piece in ("mid", "all"):
                c.rect(0, top, 31, top + 11, tone)
                c.rect(0, top, 31, top + 1, rail)
                c.rect(0, top + 2, 31, top + 2, sh(tone, 0.72))
                c.rect(0, top + 11, 31, top + 11, INK)
            # End a is the east end of a south front and the west end of a north one.
            for end, x in (("a", 28 if d == "S" else 0), ("b", 0 if d == "S" else 28)):
                if piece in (end, "all"):
                    c.rect(x, top, x + 3, top + 12 - (d == "S"), post)
                    c.rect(x, top, x + 3, top + 1, rail)
                    c.rect(x, top + 11, x + 3, top + 11, INK)
        else:
            x = 28 if d == "E" else 0
            if piece in ("mid", "all"):
                c.rect(x, 0, x + 3, 31, face)
                c.rect(x if d == "W" else x + 2, 0, x + 1 if d == "W" else x + 3, 31, rail)
            # The north end of a side is only its top; the south end stands at full height.
            north, south = ("a", "b") if d == "E" else ("b", "a")
            if piece in (north, "all"):
                c.rect(x, 0, x + 3, 1, rail)
            if piece in (south, "all"):
                c.rect(x, 20, x + 3, 31, post)
                c.rect(x, 20, x + 3, 21, rail)
                c.rect(x, 31, x + 3, 31, INK)
        out.append(c.im)
    return out


def crowd_barrier():
    """The barrier in front of a stage: one solid panel with a padded top, no bars."""
    c = Pic()
    c.rect(0, 14, 31, 27, (58, 60, 70))
    c.rect(0, 14, 31, 14, (50, 52, 61))
    c.rect(0, 11, 31, 13, (92, 95, 108))
    c.rect(0, 11, 31, 11, (112, 115, 128))
    c.rect(0, 28, 31, 29, (40, 41, 49))
    return c


def stage_lip():
    """The front of the stage: deck edge, black skirt and an even strip light."""
    c = Pic()
    c.rect(0, 0, 31, 31, (47, 47, 53))
    c.rect(0, 9, 31, 10, STEEL_LO)
    c.rect(0, 9, 31, 9, STEEL)
    c.rect(0, 11, 31, 31, (30, 30, 36))
    c.rect(0, 11, 31, 12, INK)
    for x in (6, 17, 27):
        c.rect(x, 13, x, 29, (35, 35, 41))
    c.rect(0, 30, 31, 31, INK)
    return c


def ball():
    """A mirror ball, shaded round. A net of facets would be a checker, so it only has a few glints."""
    c = Pic()
    c.disc(15.5, 16, 10.6, INK)
    for y in range(6, 27):
        for x in range(5, 27):
            dx, dy = (x - 15.5) / 9.7, (y - 16) / 9.7
            r = dx * dx + dy * dy
            if r > 1:
                continue
            lit = 0.62 + 0.5 * max(0, -dx * 0.55 - dy * 0.65 + math.sqrt(1 - r) * 0.5)
            tone = mix((112, 122, 142), (196, 204, 218), min(1, max(0, lit - 0.4)))
            c.p(x, y, tone)
    for x, y in ((14, 9), (19, 13), (9, 16), (15, 18), (21, 19), (12, 22), (18, 23)):
        c.rect(x, y, x + 1, y, sh(c.px[x, y][:3], 1.12))
        c.rect(x, y + 1, x + 1, y + 1, sh(c.px[x, y][:3], 0.95))
    c.p(11, 11, (244, 246, 250))
    c.p(12, 11, (244, 246, 250))
    c.p(11, 12, (244, 246, 250))
    return c


def confetti():
    c = Pic()
    c.rect(8, 26, 23, 28, INK)
    c.rect(9, 26, 22, 27, CASE_HI)
    for i in range(16):
        c.rect(12, 9 + i, 19, 9 + i, INK)
        c.rect(13, 9 + i, 18, 9 + i, mix((190, 66, 90), (138, 44, 66), i / 15))
    c.rect(13, 9, 14, 24, (212, 104, 122))
    c.disc(15.5, 9, 4.2, INK, 1.8)
    c.disc(15.5, 9, 3, (54, 26, 36), 1)
    c.rect(12, 17, 19, 18, STEEL_LO)
    c.shadow(7, 24, 29)
    return c


def headphones():
    c = Pic()
    c.disc(15.5, 15, 8.6, INK)
    c.disc(15.5, 15, 7.6, CASE_HI)
    c.disc(15.5, 15.6, 6, (0, 0, 0))
    for y in range(32):
        for x in range(32):
            if c.px[x, y][:3] == (0, 0, 0) or (y > 16 and 9 < x < 22):
                c.px[x, y] = (0, 0, 0, 0)
    c.box(5, 14, 11, 22, (188, 62, 86))
    c.box(20, 14, 26, 22, (188, 62, 86))
    return c


def electric_bass():
    """The four-string bass: a long neck up to the right, laid like the game's electric guitar so it is held the same way."""
    c = Pic()
    body, dark, light = (44, 74, 128), (28, 46, 84), (84, 122, 184)
    c.disc(10, 22, 6.4, INK, 5.6)
    c.disc(14.5, 18.5, 4.6, INK, 4.2)
    c.disc(10, 22, 5.4, body, 4.6)
    c.disc(14.5, 18.5, 3.6, body, 3.2)
    c.disc(8.6, 20.4, 2.4, light, 1.6)
    c.disc(11.5, 24.4, 3, dark, 1.4)
    c.p(15, 23, INK)
    for i in range(13):
        x, y = 15 + i, 17 - i
        c.p(x - 1, y, INK)
        c.p(x + 1, y + 1, INK)
        c.p(x, y, (176, 128, 78))
        c.p(x, y + 1, (132, 92, 54))
    for x, y in ((27, 3), (29, 5), (26, 5), (30, 3)):
        c.p(x, y, STEEL)
    c.rect(27, 4, 29, 5, INK)
    c.rect(28, 3, 29, 4, (92, 62, 40))
    for i in range(6):
        c.p(9 + i, 22 - i, STEEL_HI)
    c.line(11, 18, 14, 21, INK)
    return c


def mic_stand():
    """A microphone on a straight stand with a round foot."""
    c = Pic()
    c.disc(15.5, 28.5, 5.6, INK, 2)
    c.disc(15.5, 28, 4.6, STEEL_LO, 1.2)
    c.rect(15, 9, 16, 27, STEEL_LO)
    c.rect(15, 9, 15, 27, STEEL)
    c.rect(14, 18, 17, 19, INK)
    c.rect(14, 5, 17, 9, INK)
    c.disc(15.5, 4, 2.6, INK)
    c.disc(15.5, 4, 1.7, STEEL)
    c.p(15, 3, STEEL_HI)
    return c


def strobe(on, way="S"):
    """A wide flash lamp on a short bracket."""
    c = Pic()
    glass = LAMP_ON if on else (118, 124, 138)
    if len(way) == 2:
        c.rect(9, 26, 22, 28, INK)
        c.rect(10, 26, 21, 26, STEEL_LO)
        a, b = turned_box(c, 24, 11, 14, 25, way)
        if way in ("SE", "SW"):
            c.rect(a, 16, b, 23, INK)
            c.rect(a + 1, 17, b - 1, 22, glass)
            c.rect(a + 2, 19, b - 2, 20, (255, 255, 252) if on else (168, 174, 186))
        else:
            for y in (17, 19, 21):
                c.rect(a + 2, y, b - 2, y, CASE_LO)
        c.shadow(6, 25, 29)
        return c
    side = way in ("E", "W")
    a, b = (11, 20) if side else (4, 27)
    c.rect(max(a, 8), 26, min(b, 23), 28, INK)
    c.rect(max(a, 8) + 1, 26, min(b, 23) - 1, 26, STEEL_LO)
    c.box(a, 14, b, 25, CASE)
    if way == "S":
        c.rect(6, 16, 25, 23, INK)
        c.rect(7, 17, 24, 22, glass)
        c.rect(8, 19, 23, 20, (255, 255, 252) if on else (168, 174, 186))
    elif way == "N":
        for y in (17, 19, 21):
            c.rect(8, y, 23, y, CASE_LO)
        c.rect(14, 23, 17, 23, STEEL_LO)
    else:
        x = b - 1 if way == "E" else a + 1
        c.rect(x, 16, x, 23, glass)
        c.rect(13, 18, 18, 18, CASE_LO)
        c.rect(13, 20, 18, 20, CASE_LO)
    c.shadow(max(a, 7), min(b, 24), 29)
    return c


def laser(on, way="S"):
    """A small laser projector hung from a clamp, with a slit it throws a fan of thin beams from."""
    c = Pic()
    c.rect(14, 5, 17, 8, STEEL_LO)
    glow = (214, 255, 226) if on else (62, 84, 74)
    if len(way) == 2:
        a, b = turned_box(c, 18, 14, 9, 21, way)
        if way in ("SE", "SW"):
            c.rect(a + 1, 12, a + 4, 12, CASE_LO)
            c.rect(b - 4, 12, b - 1, 13, INK)
            c.rect(a + 1, 17, b - 1, 19, INK)
            c.rect(a + 2, 18, b - 2, 18, glow)
        else:
            c.disc((a + b) / 2, 15, 3, INK, 3.4)
            c.disc((a + b) / 2, 15, 2, CASE_LO, 2.4)
        return c
    side = way in ("E", "W")
    a, b = (9, 22) if side else (7, 24)
    c.box(a, 9, b, 21, CASE)
    if way == "S":
        for y in (12, 14):
            c.rect(9, y, 14, y, CASE_LO)
        c.rect(16, 12, 22, 13, INK)
        c.rect(10, 17, 21, 19, INK)
        c.rect(11, 18, 20, 18, glow)
        c.p(18, 12, (112, 196, 120) if on else CASE_HI)
    elif way == "N":
        c.disc(12, 15, 3.4, INK)
        c.disc(12, 15, 2.4, CASE_LO)
        c.rect(18, 13, 21, 14, INK)
        c.rect(18, 17, 21, 17, STEEL_LO)
    else:
        for y in (12, 14, 16):
            c.rect(12, y, 19, y, CASE_LO)
        x = b if way == "E" else a
        c.rect(x - (way == "E"), 17, x + (way == "W"), 19, INK)
        c.p(x, 18, glow)
    return c


def led_strip():
    """-> four pictures of a line of small lamps along an edge of the tile, lit white: the game's colour tints it, or takes it to near black."""
    tone, rim = (244, 244, 250), (196, 196, 208)
    out = []
    for d in "SNEW":
        c = Pic()
        if d in "SN":
            y = 28 if d == "S" else 6
            c.rect(0, y, 31, y + 1, tone)
            c.rect(0, y + 2, 31, y + 2, rim)
        else:
            x = 29 if d == "E" else 1
            c.rect(x, 0, x + 1, 31, tone)
        out.append(c.im)
    return out


def led_strip_side():
    """The same lamps seen level, for the 2.5D view."""
    c = Pic()
    c.rect(0, 29, 31, 30, (244, 244, 250))
    c.rect(0, 31, 31, 31, (196, 196, 208))
    return c


# ---------------------------------------------------------------- 32x64
def tower():
    """Two mid-high cabinets on a sub."""
    c = Pic(32, 64)
    c.box(1, 38, 30, 62, CASE)
    c.rect(4, 41, 27, 59, CLOTH)
    c.cone(15.5, 50, 8.6)
    for top in (3, 21):
        c.box(3, top, 28, top + 17, CASE)
        c.rect(5, top + 2, 26, top + 15, CLOTH)
        c.cone(11, top + 9, 5.6)
        c.box(18, top + 4, 26, top + 13, CASE_LO)
        c.rect(20, top + 7, 24, top + 10, INK)
        c.rect(21, top + 8, 23, top + 9, CONE_HI)
    c.shadow(2, 29, 63)
    return c


def line_array():
    """Five slim speakers in a line, on two chains from the arm of the truss tower that stands behind them."""
    c = Pic(32, 64)
    for x in (10, 20):  # the tower
        c.rect(x - 1, 2, x + 2, 58, INK)
        c.rect(x, 2, x + 1, 58, TUBE)
        c.rect(x, 2, x, 58, TUBE_HI)
    for y in (4, 47):
        c.line(12, y, 19, y + 6, LACE_LIT)
        c.line(19, y, 12, y + 6, LACE_LIT)
    c.box(3, 57, 28, 60, TUBE)
    for x in (3, 25):
        c.rect(x, 60, x + 3, 62, INK)
    c.box(7, 0, 24, 3, TUBE)  # the end of the arm
    c.rect(8, 1, 23, 1, TUBE_HI)
    for x in (8, 23):  # the chains
        for y in range(4, 11):
            c.rect(x, y, x, y, STEEL_HI if y % 3 else STEEL_LO)
    c.box(5, 11, 26, 13, STEEL_LO)
    c.rect(1, 14, 30, 50, INK)
    for i in range(5):
        y = 15 + i * 7
        c.rect(2, y, 29, y + 5, (112, 116, 130))
        c.rect(2, y, 29, y, (134, 138, 152))
        for x in (4, 22):
            c.rect(x + 1, y, x + 4, y + 5, CONE)
            c.rect(x, y + 1, x + 5, y + 4, CONE)
            c.rect(x + 2, y + 2, x + 3, y + 3, (172, 176, 188))
        c.rect(13, y + 2, 18, y + 4, (60, 62, 73))
    return c


def mirror_ball():
    """A mirror ball on a short chain, its clamp on the truss that hangs in the tile behind."""
    c = Pic(32, 64)
    c.box(12, 7, 19, 12, STEEL_LO)
    for y in range(12, 19):
        c.rect(15, y, 16, y, STEEL_HI if y % 3 else STEEL_LO)
    c.im.paste(ball().im, (0, 13), ball().im)
    return c


def screen(piece):
    """One panel of a video wall, lit an even white: the game's colour tints it, or takes it to near black."""
    c = Pic(32, 64)
    x0 = 1 if piece == "l" else 0
    x1 = 30 if piece == "r" else 31
    c.rect(x0, 3, x1, 58, INK)
    c.rect(x0, 4, x1, 5, CASE)
    c.rect(x0, 56, x1, 57, CASE)
    left = x0 + 2 if piece == "l" else 0
    right = x1 - 2 if piece == "r" else 31
    for y in range(6, 56):
        t = (y - 6) / 49
        tone = mix((236, 236, 242), (176, 176, 186), t)
        c.rect(left, y, right, y, tone)
    if piece == "l":
        c.rect(1, 3, 2, 58, CASE)
    if piece == "r":
        c.rect(29, 3, 30, 58, CASE)
    c.rect(8, 59, 10, 62, STEEL_LO)
    c.rect(21, 59, 23, 62, STEEL_LO)
    return c


def screen_back():
    """The dark case behind a panel of the video wall, with a post at each side."""
    c = Pic(32, 64)
    c.rect(0, 3, 31, 58, CASE_LO)
    c.rect(0, 3, 31, 4, CASE)
    c.rect(0, 57, 31, 58, INK)
    for x in (2, 27):
        c.rect(x, 5, x + 2, 62, STEEL_LO)
    return c


def light_stand(on, way="S"):
    """Two lamps side by side on the bar of a tall stand."""
    c = Pic(32, 64)
    c.rect(15, 18, 16, 57, STEEL_LO)
    c.rect(15, 18, 15, 57, STEEL)
    c.line(15, 48, 6, 61, STEEL_LO)
    c.line(16, 48, 25, 61, STEEL_LO)
    dx, dy = AIM[way]
    if dx and dy:  # the bar runs away from the viewer, so the far lamp stands a little higher and is drawn first
        c.line(8, 17 - (dx * dy > 0) - 1, 23, 17 - (dx * dy < 0) - 1, STEEL_LO)
        c.line(8, 17 - (dx * dy > 0), 23, 17 - (dx * dy < 0), STEEL_LO)
        near = -1 if dx * dy > 0 else 1
        for at in (-near, near):
            can(c, 15.5 + 5.5 * at, 20 + (1.5 if at == near else -1.5), 4.4, 6, way, 18, on, CASE_HI)
    elif dy:
        c.rect(3, 16, 28, 17, STEEL_LO)
        can(c, 8, 20, 4.4, 6, way, 18, on, CASE_HI)
        can(c, 23, 20, 4.4, 6, way, 18, on, CASE_HI)
    else:
        c.rect(13, 16, 18, 17, STEEL_LO)
        can(c, 15.5, 20, 4.4, 9, way, 18, on, CASE_HI)
    c.shadow(7, 24, 62)
    return c


def follow_spot(on, way="S"):
    c = Pic(32, 64)
    c.rect(15, 32, 16, 57, STEEL_LO)
    c.rect(15, 32, 15, 57, STEEL)
    c.line(15, 48, 6, 61, STEEL_LO)
    c.line(16, 48, 25, 61, STEEL_LO)
    dy = AIM[way][1]
    w = round(3 + 4 * abs(dy))
    c.rect(15 - w, 33, 16 + w, 34, STEEL_LO)
    c.line(15 - w, 23, 15 - w, 33, STEEL_LO)
    can(c, 15.5, 22, 6.2, 15, way, 14, on, CASE_HI)
    if way not in ("SE", "SW"):
        c.line(16 + w, 23, 16 + w, 33, STEEL_LO)
    c.shadow(7, 24, 62)
    return c


def amp_rack(on):
    c = Pic(32, 64)
    c.box(3, 14, 28, 60, CASE)
    for i, y in enumerate(range(17, 57, 8)):
        c.box(5, y, 26, y + 6, (58, 60, 70))
        c.disc(9, y + 3, 1.6, STEEL_LO)
        c.rect(13, y + 3, 20, y + 3, CASE_LO)
        c.p(23, y + 3, (112, 196, 120) if on else CASE_LO)
        if on and i % 2:
            c.p(24, y + 3, (206, 172, 70))
    c.rect(5, 61, 8, 62, INK)
    c.rect(23, 61, 26, 62, INK)
    c.shadow(9, 22, 62)
    return c


def truss_leg():
    c = Pic(32, 64)
    for x in (10, 20):
        c.rect(x - 1, 0, x + 1, 58, TUBE)
        c.rect(x - 1, 0, x - 1, 58, TUBE_HI)
        c.rect(x + 2, 0, x + 2, 58, INK)
        c.rect(x - 2, 0, x - 2, 58, INK)
    for y in range(0, 56, 14):
        c.line(12, y, 18, y + 7, LACE)
        c.line(18, y + 7, 12, y + 13, LACE)
    c.box(4, 57, 26, 61, TUBE)
    c.shadow(5, 25, 62)
    return c


# ---------------------------------------------------------------- 64x32
def dj_decks(on):
    """Two turntables and a mixer on a draped table, seen from the crowd."""
    c = Pic(64, 32)
    c.rect(2, 12, 61, 30, INK)
    c.rect(3, 13, 60, 29, (44, 38, 62))
    c.rect(3, 13, 60, 13, (74, 64, 100))
    for x in (12, 25, 39, 51):
        c.rect(x, 15, x, 29, (38, 33, 54))
    c.rect(1, 9, 62, 12, INK)
    c.rect(2, 9, 61, 10, CASE_HI)
    for x0 in (3, 42):
        c.box(x0, 2, x0 + 18, 11, CASE)
        c.disc(x0 + 7.5, 6.5, 6, INK, 3.8)
        c.disc(x0 + 7.5, 6.5, 5, (40, 40, 48), 3)
        c.disc(x0 + 7.5, 6.5, 1.9, (206, 84, 104) if x0 == 3 else (84, 148, 196), 1.2)
        c.line(x0 + 16, 4, x0 + 12, 8, STEEL_HI)
        c.p(x0 + 16, 10, (112, 196, 120) if on else CASE_HI)
    c.box(24, 1, 39, 11, CASE_LO)
    for x in (27, 30, 33, 36):
        c.rect(x, 3, x, 6, CASE_HI)
        c.p(x, 4 + (x % 2), STEEL_HI)
        c.p(x, 8, (206, 172, 70) if on else CASE_HI)
    c.shadow(3, 60, 31)
    return c


def desk(kind, on):
    """The front-of-house sound desk or the lighting desk, from the operator's side."""
    c = Pic(64, 32)
    c.rect(5, 24, 8, 30, INK)
    c.rect(55, 24, 58, 30, INK)
    c.box(1, 9, 62, 25, CASE)
    c.rect(3, 11, 60, 23, CASE_LO)
    if kind == "sound":
        for i in range(12):
            x = 5 + i * 3 + (i // 4) * 2
            c.rect(x, 17, x, 22, CASE_HI)
            c.rect(x - 1 + 1, 18 + (i * 7) % 4, x, 18 + (i * 7) % 4, STEEL_HI)
            c.p(x, 13, (188, 96, 108) if i % 3 == 0 else (92, 146, 188))
            c.p(x, 15, STEEL_LO)
        c.box(46, 11, 60, 22, INK)
        c.rect(48, 13, 58, 20, (58, 108, 112) if on else (32, 44, 50))
    else:
        c.box(4, 3, 27, 16, INK)
        c.rect(6, 5, 25, 14, (92, 74, 138) if on else (34, 34, 46))
        c.box(30, 3, 53, 16, INK)
        c.rect(32, 5, 51, 14, (64, 108, 138) if on else (34, 38, 46))
        for i in range(9):
            c.rect(6 + i * 5, 19, 7 + i * 5, 20, (188, 150, 72) if i % 4 == 1 else CASE_HI)
            c.p(6 + i * 5, 22, STEEL_LO)
        c.disc(56, 20, 2, STEEL_LO)
    c.shadow(4, 59, 31)
    return c


def drum_kit():
    """A five-piece kit seen from the crowd, the drummer behind it. It has no striking parts of its own: the arms do that."""
    c = Pic(64, 32)
    shell, light, dark = (128, 40, 58), (176, 70, 88), (86, 26, 42)
    skin, edge = (206, 202, 194), (164, 160, 154)
    # Stands first, behind everything.
    for x, top in ((10, 12), (17, 4), (47, 4)):
        c.rect(x, top, x, 29, STEEL_LO)
        c.line(x, 25, x - 4, 30, STEEL_LO)
        c.line(x, 25, x + 4, 30, STEEL_LO)

    def drum(x0, x1, top, low, cy):
        """A drum standing upright: skin above, shell below."""
        mid, rx = (x0 + x1) / 2, (x1 - x0) / 2
        c.rect(x0 - 1, top + cy, x1 + 1, low, INK)
        c.disc(mid, low, rx + 1, INK, cy + 1)
        c.disc(mid, low - 1, rx, dark, cy)
        c.rect(x0, top + cy, x1, low - 1, shell)
        c.rect(x0 + 1, top + cy, x0 + 2, low - 1, light)
        c.rect(x1 - 1, top + cy, x1, low - 1, dark)
        c.disc(mid, top + cy, rx + 1, INK, cy + 1)
        c.disc(mid, top + cy, rx, edge, cy)
        c.disc(mid, top + cy, rx - 1, skin, cy - 0.7)

    drum(13, 23, 14, 23, 2)      # snare, to the crowd's left
    drum(43, 54, 14, 27, 2)      # floor tom
    # The bass drum lies on its side with its plain front head to the crowd.
    c.disc(32.5, 20.5, 11, INK)
    c.disc(32.5, 20.5, 10, light)
    c.disc(32.5, 20.5, 9, shell)
    c.disc(32.5, 20.5, 7.8, INK)
    c.disc(32.5, 20.5, 7.1, (58, 56, 66))
    c.disc(31, 19, 4, (68, 66, 78))
    for x in (22, 43):
        c.line(x, 27, x + (-2 if x < 30 else 2), 31, STEEL)
    drum(23, 31, 5, 11, 2)       # two toms on top of it
    drum(34, 42, 5, 11, 2)
    for mid, y, rx in ((10, 11, 5.5), (17, 4, 7), (47, 4, 7.5)):  # hi-hat, crash and ride
        c.disc(mid, y, rx + 0.8, INK, 1.9)
        c.disc(mid, y, rx, (176, 142, 62), 1.1)
        c.rect(int(mid - rx * 0.6), y - 1, int(mid), y - 1, (214, 184, 104))
        c.p(mid, y - 1, STEEL_HI)
    c.rect(5, 13, 15, 13, (138, 108, 46))
    c.shadow(6, 58, 31)
    return c


def stage_keyboard():
    """A long keyboard on a crossed stand, seen from the crowd: its back, with the keys along the player's side."""
    c = Pic(64, 32)
    for x0, x1 in ((14, 46), (46, 14)):
        c.line(x0, 14, x1, 30, INK)
        c.line(x0 + 1, 14, x1 + 1, 30, STEEL_LO)
        c.line(x0 + 2, 14, x1 + 2, 30, INK)
    c.rect(10, 30, 20, 31, INK)
    c.rect(42, 30, 52, 31, INK)
    c.box(4, 3, 59, 14, CASE)
    c.rect(6, 4, 57, 6, (218, 218, 212))   # keys, foreshortened
    for x in range(8, 57, 5):
        c.rect(x, 4, x + 1, 5, (52, 52, 60))
    c.rect(6, 7, 57, 7, INK)
    c.rect(24, 9, 39, 12, INK)
    c.rect(25, 10, 38, 11, (72, 128, 150))
    for x in (9, 13, 17, 44, 48, 52):
        c.rect(x, 10, x + 1, 11, STEEL_LO)
    c.shadow(10, 52, 31)
    return c


# ---------------------------------------------------------------- light, 320x320
BIG = 320
POOL = 68


def beam():
    """A soft cone hanging down from the middle of the picture, so a transform swings it round the lamp."""
    im = Image.new("RGBA", (BIG, BIG), (255, 255, 255, 0))
    px = im.load()
    mid = BIG / 2 - 0.5
    for y in range(BIG // 2, BIG):
        d = (y - mid) / (BIG / 2)
        half = 3 + 30 * d
        for x in range(BIG):
            off = abs(x - mid) / half
            if off < 1:
                a = 150 * (1 - off * off) ** 1.6 * (1 - d) ** 0.75 * min(1, d * 12 + 0.35)
                px[x, y] = (255, 255, 255, int(a))
    return im


def laser_fan():
    """Seven thin beams in a fan, hanging down from the middle like the soft beam."""
    big = Image.new("L", (BIG * 2, BIG * 2), 0)
    draw = ImageDraw.Draw(big)
    for i in range(-3, 4):
        a = math.radians(i * 9)
        draw.line((BIG, BIG, BIG + math.sin(a) * BIG * 0.98, BIG + math.cos(a) * BIG * 0.98), fill=235, width=3)
    small = big.resize((BIG, BIG), Image.BOX)
    im = Image.new("RGBA", (BIG, BIG), (255, 255, 255, 0))
    src, px = small.load(), im.load()
    mid = BIG / 2 - 0.5
    for y in range(BIG // 2, BIG):
        for x in range(BIG):
            if src[x, y]:
                r = math.hypot(x - mid, y - mid) / (BIG / 2)
                px[x, y] = (255, 255, 255, int(src[x, y] * max(0, 1 - r) ** 0.4))
    return im


def pool():
    """A round glow with no edge, two tiles across each way. The room's own light colours the floor and the people; a wide pool would hide them."""
    im = Image.new("RGBA", (BIG, BIG), (255, 255, 255, 0))
    px = im.load()
    mid = BIG / 2 - 0.5
    for y in range(BIG):
        for x in range(BIG):
            r = math.hypot(x - mid, y - mid) / POOL
            if r < 1:
                px[x, y] = (255, 255, 255, int(96 * (0.5 + 0.5 * math.cos(math.pi * r)) ** 1.3))
    return im


# Where the light leaves each lamp, in pixels right of and above the middle of its tile, for a lamp that points south, south-east, east,
# north-east and north; the west side mirrors the east. A lens that points away is hidden: its light starts at the far edge of the lamp.
# lens_spots() in concert_gear.dm has the same numbers; tests/rave_venue checks both against the pictures.
LENS = {
    "mover": ((0, -5), (3, -5), (4, -4), (8, -4), (0, 4)),
    "laser": ((0, -2), (4, -2), (6, -2), (4, 7), (0, 7)),
    "strobe": ((0, -4), (4, -4), (4, -4), (4, 2), (0, 2)),
    "par": ((0, -4), (4, -4), (5, 0), (6, 5), (0, 8)),
    "light_stand": ((0, 25), (2, 25), (6, 26), (9, 28), (0, 31)),
    "follow_spot": ((0, 20), (7, 21), (10, 23), (12, 26), (0, 33)),
}


# Bits of paper in one handful: where each hangs in the tile, how far on in its tumble it starts and whether it is a shade darker.
PAPER = (
    ((5, 6, 0, 0), (13, 11, 3, 1), (22, 4, 5, 0), (27, 15, 1, 0), (9, 21, 6, 0), (19, 25, 2, 1)),
    ((3, 14, 4, 0), (11, 3, 1, 0), (17, 17, 6, 1), (25, 9, 2, 0), (28, 24, 7, 0), (7, 27, 3, 1)),
    ((8, 9, 2, 1), (15, 27, 5, 0), (20, 12, 0, 0), (29, 5, 4, 0), (4, 23, 7, 0), (24, 20, 1, 1)),
    ((2, 4, 6, 0), (10, 16, 0, 1), (18, 7, 3, 0), (23, 28, 5, 0), (28, 13, 7, 1), (14, 21, 2, 0)),
)
# A bit as it tumbles: its pixels right of and below its middle, and its shade. Flat, tipped, edge on, tipped the other way.
TUMBLE = (
    (((-1, 0), (0, 0), (1, 0), (-1, 1), (0, 1), (1, 1)), 1.0),
    (((-1, 1), (0, 1), (0, 0), (1, 0)), 0.94),
    (((-1, 0), (0, 0), (1, 0)), 0.8),
    (((0, -1), (0, 0), (0, 1)), 0.74),
    (((-1, 0), (0, 0), (1, 0), (-1, 1), (0, 1), (1, 1)), 0.96),
    (((-1, 0), (0, 0), (0, 1), (1, 1)), 0.9),
    (((-1, 0), (0, 0), (1, 0)), 0.78),
    (((0, 0), (1, 0), (0, 1), (1, 1)), 0.86),
)


def paper(handful, step=None):
    """One handful of white paper, tinted in the game: in the air at a step of its tumble, or lying on the floor."""
    c = Pic()
    for x, y, start, darker in PAPER[handful]:
        spots, shade = TUMBLE[(start + step) % len(TUMBLE)] if step is not None else TUMBLE[start % 3]
        tone = int(255 * shade * (0.86 if darker else 1) * (1 if step is not None else 0.88))
        for dx, dy in spots:
            c.p(x + dx, y + dy, (tone, tone, tone))
    return c.im


def sheets():
    """-> {path: (width, height, [(state, dirs, [images])])}. A state that moves has a fourth part, how long each picture lasts."""
    one = lambda name, pic: (name, 1, [pic.im])
    aimed = lambda name, draw, ways: [(name + ("_on" if on else ""), ways, [draw(on, way).im for way in WAYS[:ways]]) for on in (False, True)]
    return {
        "icons/obj/concert.dmi": (32, 32, [
            one("sub", sub()),
            ("wedge", 4, [wedge(d).im for d in "SNEW"]),
            *aimed("par", par, 8),
            *aimed("mover", mover, 8),
            ("truss", 4, [truss(d in "EW").im for d in "SNEW"]), one("truss_side", truss_side()), one("truss_lid", truss_lid()),
            one("hazer", hazer(False)), one("hazer_on", hazer(True)),
            one("flight_case", flight_case()), *[one("flight_case_" + gear, open_case(gear)) for gear in ("cables", "lamps")], one("cable_ramp", cable_ramp()),
            one("stage_deck", stage_deck()), one("stage_lip", stage_lip()), one("dance_floor", dance_floor()),
            one("club_carpet", club_carpet()), one("crowd_barrier", crowd_barrier()),
            ("gallery_front", 4, gallery_front("all")), ("gallery_front_mid", 4, gallery_front("mid")),
            ("gallery_front_post_a", 4, gallery_front("a")), ("gallery_front_post_b", 4, gallery_front("b")),
            one("confetti", confetti()),
            one("headphones", headphones()),
            one("electric_bass", electric_bass()), one("mic_stand", mic_stand()),
            *aimed("strobe", strobe, 8), *aimed("laser", laser, 8),
            ("led_strip", 4, led_strip()), one("led_strip_side", led_strip_side()),
        ]),
        "icons/obj/concert_tall.dmi": (32, 64, [
            one("tower", tower()), one("line_array", line_array()), one("mirror_ball", mirror_ball()),
            *[one(f"screen_{p}", screen(p)) for p in "lmr"], one("screen_back", screen_back()),
            *aimed("light_stand", light_stand, 8),
            *aimed("follow_spot", follow_spot, 8),
            one("amp_rack", amp_rack(False)), one("amp_rack_on", amp_rack(True)), one("truss_leg", truss_leg()),
        ]),
        "icons/obj/concert_wide.dmi": (64, 32, [
            one("dj_decks", dj_decks(False)), one("dj_decks_on", dj_decks(True)),
            one("sound_desk", desk("sound", False)), one("sound_desk_on", desk("sound", True)),
            one("light_desk", desk("light", False)), one("light_desk_on", desk("light", True)),
            one("drum_kit", drum_kit()), one("stage_keyboard", stage_keyboard()),
        ]),
        "icons/effects/falling_paper.dmi": (32, 32, [
            ("none", 1, [Pic().im]),
            *[(f"fall_{i + 1}", 1, [paper(i, step) for step in range(len(TUMBLE))], 1.1) for i in range(len(PAPER))],
            *[(f"down_{i + 1}", 1, [paper(i)]) for i in range(len(PAPER))],
        ]),
        "icons/effects/concert_light.dmi": (BIG, BIG, [("beam", 1, [beam()]), ("laser", 1, [laser_fan()]), ("pool", 1, [pool()])]),
    }


def dmi_bytes(width, height, states):
    frames = [im for state in states for im in state[2]]
    cols = max(1, math.ceil(math.sqrt(len(frames))))
    rows = math.ceil(len(frames) / cols)
    sheet = Image.new("RGBA", (cols * width, rows * height))
    for i, im in enumerate(frames):
        sheet.paste(im, ((i % cols) * width, (i // cols) * height))
    text = ["# BEGIN DMI", "version = 4.0", f"\twidth = {width}", f"\theight = {height}"]
    for name, dirs, ims, *lasts in states:
        many = len(ims) // dirs
        text += [f'state = "{name}"', f"\tdirs = {dirs}", f"\tframes = {many}"]
        if lasts:
            text.append("\tdelay = " + ",".join([f"{lasts[0]:g}"] * many))
    info = PngImagePlugin.PngInfo()
    info.add_text("Description", "\n".join(text + ["# END DMI", ""]), zip=True)
    out = io.BytesIO()
    sheet.save(out, "PNG", pnginfo=info)
    return out.getvalue()


def preview(path):
    items = []
    for name, (w, h, states) in sheets().items():
        if h < BIG:
            items += [(state[0], im) for state in states for im in state[2][:1]]
    zoom, cell_w, cell_h, per = 3, 68, 78, 9
    im = Image.new("RGB", (per * cell_w * zoom, math.ceil(len(items) / per) * cell_h * zoom), (74, 76, 84))
    draw = ImageDraw.Draw(im)
    for i, (state, pic) in enumerate(items):
        x, y = (i % per) * cell_w * zoom, (i // per) * cell_h * zoom
        big = pic.resize((pic.width * zoom, pic.height * zoom), 0)
        im.paste(big, (x + 6, y + (66 * zoom - big.height)), big)
        draw.text((x + 6, y + 68 * zoom), state.replace("_", " "), fill="white")
    im.save(path)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--check", action="store_true")
    parser.add_argument("--preview")
    args = parser.parse_args()
    stale = []
    for name, (w, h, states) in sheets().items():
        path, data = ROOT / name, dmi_bytes(w, h, states)
        if args.check:
            if not path.exists():
                stale.append(name)
                continue
            old, new = Image.open(path), Image.open(io.BytesIO(data))
            if old.info.get("Description") != new.info.get("Description") or old.convert("RGBA").tobytes() != new.convert("RGBA").tobytes():
                stale.append(name)
        else:
            path.write_bytes(data)
            print("wrote", name)
    if args.preview:
        preview(args.preview)
    if stale:
        print("stale:", ", ".join(stale), file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
