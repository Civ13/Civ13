"""Original scripted 32px art for the Antarctic frontier (docs/antarctic-frontier-plan.md).

Every pixel comes from the fixed palettes, coordinates and seeded noise in this
file; there is no external, traced or generated artwork. Released under Civ13's
AGPL-3.0 licence. Run with Pillow from the repository root:

    python3 tests/sprites/create_antarctic_frontier.py [--check] [--preview sheet.png]

It writes four sheets, each owned entirely by this script:

- icons/turf/blue_ice.dmi: blue_ice1 .. blue_ice4, old wind-scoured glacial
  ice. The four tiles share one periodic colour field, and every crack and snow
  streak stays inside its tile, so any tile joins any other without a seam.
- icons/obj/meteorites.dmi: meteorite_stony, meteorite_iron,
  meteorite_pallasite, meteorite_lunar, meteorite_martian and meteorite_buried
  (a stone under a snow drift).
- icons/obj/meteoric_metals.dmi: meteoric_iron (a hammered bar with a
  Widmanstatten sheen), iridium (a bright nugget and bead), olivine (a cut gem
  in the manner of icons/obj/gemstones.dmi).
- icons/obj/polar_station.dmi: polar_station, ice_core_drill,
  ice_core_drill_on (4 frames of 2 ds), ice_core and polar_log.

To change the look, edit this script and rerun it; do not hand-edit the DMIs.
"""
import math
import os
import re
import sys
from pathlib import Path
from PIL import Image, ImageDraw, PngImagePlugin

ROOT = Path(__file__).resolve().parents[2]
S = 32
COLUMNS = 6
OUT = (22, 20, 22, 255)          # the near-black outline of icons/obj/mining.dmi


def col(c, a=255):
    if isinstance(c, tuple):
        return c if len(c) == 4 else c + (a,)
    return tuple(int(c[i:i + 2], 16) for i in (1, 3, 5)) + (a,)


def noise(x, y, seed=0):
    """Deterministic 0..1 hash of a pixel; no random module, so runs are stable."""
    n = (x * 374761393 + y * 668265263 + seed * 2147483647) & 0xFFFFFFFF
    n = ((n ^ (n >> 13)) * 1274126177) & 0xFFFFFFFF
    return ((n ^ (n >> 16)) & 0xFFFF) / 65535.0


class Canvas:
    def __init__(self):
        self.im = Image.new('RGBA', (S, S), (0, 0, 0, 0))
        self.p = self.im.load()

    def set(self, x, y, c, a=255):
        if 0 <= x < S and 0 <= y < S:
            self.p[x, y] = col(c, a)

    def get(self, x, y):
        return self.p[x, y] if 0 <= x < S and 0 <= y < S else (0, 0, 0, 0)

    def rect(self, x0, y0, x1, y1, c, a=255):
        for y in range(y0, y1 + 1):
            for x in range(x0, x1 + 1):
                self.set(x, y, c, a)

    def hline(self, x0, x1, y, c):
        self.rect(x0, y, x1, y, c)

    def vline(self, x, y0, y1, c):
        self.rect(x, y0, x, y1, c)

    def pts(self, c, *points):
        for x, y in points:
            self.set(x, y, c)

    def line(self, x0, y0, x1, y1, c, width=1):
        n = max(abs(x1 - x0), abs(y1 - y0), 1)
        for i in range(n + 1):
            x = x0 + (x1 - x0) * i / n
            y = y0 + (y1 - y0) * i / n
            for w in range(width):
                self.set(int(round(x)) + w, int(round(y)), c)

    def outline(self, c=OUT, outer_only=False):
        """Ring every opaque shape with a 1px outline on the transparent side.

        outer_only leaves enclosed holes (the open bays of a frame) unlined."""
        near = ((1, 0), (-1, 0), (0, 1), (0, -1))
        clear = {(x, y) for y in range(S) for x in range(S) if self.p[x, y][3] == 0}
        if outer_only:
            todo = [q for q in clear if q[0] in (0, S - 1) or q[1] in (0, S - 1)]
            outside = set(todo)
            while todo:
                x, y = todo.pop()
                for dx, dy in near:
                    q = (x + dx, y + dy)
                    if q in clear and q not in outside:
                        outside.add(q)
                        todo.append(q)
            clear = outside
        edge = [(x, y) for x, y in clear if any(self.get(x + dx, y + dy)[3] for dx, dy in near)]
        for x, y in edge:
            self.set(x, y, c)

    def image(self):
        return self.im.copy()


# ---------------------------------------------------------------- blue ice
# Palette: clearly bluer and darker than the frozen sea of icons/turf/beach.dmi
# (192,209,216) and the warm white snow of icons/turf/snow.dmi (245,243,239).
ICE = ['#7fb0d3', '#8ebcdb', '#9ac6e2', '#a9d1e9', '#c0dff0']
ICE_CRACK, ICE_CRACK_LIT = '#5a8fbd', '#d2eaf5'
SNOW_HI, SNOW_MID, SNOW_LO = '#f4f6f6', '#e3ecf1', '#c9dcea'
TAU = 2 * math.pi


def ice_field(x, y):
    """Periodic over 32px in both axes, so every variant shares its tile edges."""
    u, v = TAU * x / S, TAU * y / S
    f = (0.50 * math.sin(u + 2 * v + 1.3) + 0.36 * math.sin(2 * u - v + 0.4)
         + 0.26 * math.sin(3 * u + v + 2.1) + 0.2 * math.sin(u - 3 * v + 4.0))
    return f


def ice_ripple(x, y):
    """Sublimation ripples: thin wavy pale bands lying across the wind."""
    u, v = TAU * x / S, TAU * y / S
    return math.sin(4 * v + 1.5 * math.sin(u + 0.7) + 0.8 * math.sin(2 * u + 2.0) + u)


CRACKS = {
    1: [],
    2: [[(6, 9), (10, 12), (13, 12), (17, 16), (20, 17), (25, 22)], [(17, 16), (16, 20), (18, 24)]],
    3: [[(21, 5), (19, 8), (20, 11)]],
    4: [[(5, 23), (9, 20), (12, 20), (16, 16), (21, 14), (26, 9)], [(12, 20), (13, 25)], [(21, 14), (23, 18)]],
}
# snow streaks: (x, y, length, thickness); they trail off downwind (east)
STREAKS = {
    1: [(4, 6, 9, 1), (17, 21, 8, 1)],
    2: [(15, 5, 10, 1), (4, 26, 7, 1)],
    3: [(3, 8, 13, 2), (14, 15, 12, 2), (5, 23, 11, 2), (20, 27, 7, 1), (19, 4, 8, 1)],
    4: [(4, 5, 8, 1), (17, 25, 9, 1)],
}
BUBBLES = {1: [(22, 11), (9, 17)], 2: [(24, 9)], 3: [], 4: [(8, 11), (22, 20), (14, 7)]}


def blue_ice(n):
    c = Canvas()
    for y in range(S):
        for x in range(S):
            f = ice_field(x, y) + (noise(x, y, 7) - 0.5) * 0.3
            k = 0 if f < -0.9 else 1 if f < -0.15 else 2 if f < 0.7 else 3
            r = ice_ripple(x, y)
            if r > 0.84 and noise(x, y, 11) > 0.2:
                k = min(4, k + 1)
            elif r < -0.93 and noise(x, y, 12) > 0.5:
                k = max(0, k - 1)
            c.set(x, y, ICE[k])
    for path in CRACKS[n]:
        for (x0, y0), (x1, y1) in zip(path, path[1:]):
            m = max(abs(x1 - x0), abs(y1 - y0))
            for i in range(m + 1):
                x, y = round(x0 + (x1 - x0) * i / m), round(y0 + (y1 - y0) * i / m)
                c.set(x, y, ICE_CRACK)
                if c.get(x, y + 1) != col(ICE_CRACK) and noise(x, y, 3) > 0.3:
                    c.set(x, y + 1, ICE_CRACK_LIT)
        # redraw the dark line so a later segment's glint never covers it
        for (x0, y0), (x1, y1) in zip(path, path[1:]):
            m = max(abs(x1 - x0), abs(y1 - y0))
            for i in range(m + 1):
                c.set(round(x0 + (x1 - x0) * i / m), round(y0 + (y1 - y0) * i / m), ICE_CRACK)
    for x, y in BUBBLES[n]:
        c.set(x, y, ICE_CRACK_LIT)
        c.set(x + 1, y + 1, ICE[0])
    for sx, sy, length, thick in STREAKS[n]:
        for i in range(length):
            t = i / (length - 1)
            rise = -round(i * 0.18)                      # wind runs slightly uphill to the east
            for j in range(thick):
                x, y = sx + i, sy + rise + j
                if t > 0.72 and noise(x, y, 5) > 0.5:
                    continue                             # ragged tail
                tone = SNOW_HI if (j == 0 and 0.1 < t < 0.7) else SNOW_MID
                if t < 0.1 or t > 0.85:
                    tone = SNOW_LO
                c.set(x, y, tone)
            if thick > 1 and 0.15 < t < 0.6 and noise(sx + i, sy, 9) > 0.4:
                c.set(sx + i, sy + rise + thick, SNOW_LO)
    return c.image()


# -------------------------------------------------------------- meteorites

def blob(c, cx, cy, rx, ry, seed, ramp, wob=(0.10, 0.07, 0.05), squash=1.2, grain=0.3):
    """A shaded lump lit from the upper left. Returns its interior pixels."""
    ph = [noise(seed, k, 1) * TAU for k in range(len(wob))]
    inside = {}
    for y in range(S):
        for x in range(S):
            dx, dy = (x + 0.5 - cx) / rx, (y + 0.5 - cy) / ry
            if dy > 0:
                dy *= squash                              # it sits flat on the ice
            th, r = math.atan2(dy, dx), math.hypot(dx, dy)
            edge = 1 + sum(a * math.cos((k + 2) * th + ph[k]) for k, a in enumerate(wob))
            if r < edge:
                light = (-dx * 0.6 - dy * 0.75) / edge + (noise(x, y, seed) - 0.5) * grain
                inside[x, y] = light
    for (x, y), light in inside.items():
        k = 0 if light > 0.5 else 1 if light > 0.12 else 2 if light > -0.3 else 3
        c.set(x, y, ramp[k])
    return inside


def core_of(inside):
    """Pixels with all four neighbours inside: safe for surface details."""
    return {q for q in inside if all((q[0] + dx, q[1] + dy) in inside
                                     for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)))}


def dab(c, core, pts, colour):
    for q in pts:
        if q in core:
            c.set(q[0], q[1], colour)


def meteorite_stony():
    c = Canvas()
    crust = ['#6a5646', '#493a2f', '#32271f', '#1f1815']
    inside = blob(c, 16, 19.5, 7.2, 5.6, 11, crust, wob=(0.07, 0.05, 0.03))
    core = core_of(inside)
    # contraction cracks in the fusion crust
    dab(c, core, [(11, 18), (12, 19), (13, 19), (14, 20), (14, 21), (17, 22), (18, 21)], '#150f0d')
    dab(c, core, [(12, 16), (13, 15), (11, 17)], '#8a735c')
    # a chipped corner showing the pale chondrite inside
    chip = [(18, 15), (19, 15), (20, 15), (18, 16), (19, 16), (20, 16), (21, 16), (19, 17), (20, 17), (21, 17), (20, 18)]
    dab(c, core, chip, '#a49a8a')
    dab(c, core, [(19, 15), (20, 16), (21, 17)], '#c4bbaa')
    dab(c, core, [(18, 16), (20, 17)], '#7c7366')
    dab(c, core, [(19, 16)], '#b46a3a')                   # a rusty metal grain
    c.outline()
    return c.image()


def meteorite_iron():
    c = Canvas()
    metal = ['#8a7668', '#5d4c42', '#3d302b', '#261d1c']
    inside = blob(c, 16, 19, 8.0, 5.8, 23, metal, wob=(0.13, 0.10, 0.07), grain=0.22)
    core = core_of(inside)
    # rust blooms
    for q in core:
        if noise(q[0] // 2, q[1] // 2, 31) > 0.74:
            c.set(q[0], q[1], '#8e4a22' if inside[q] > 0 else '#63321c')
    # regmaglypts: thumbprint hollows, dark with a lit lower-right lip
    for x, y in ((11, 17), (15, 16), (19, 18), (13, 21), (18, 22), (22, 20)):
        dab(c, core, [(x, y), (x + 1, y), (x, y + 1)], '#1b1413')
        dab(c, core, [(x + 1, y + 1)], '#2c2220')
        dab(c, core, [(x + 2, y + 1), (x + 1, y + 2)], '#a08c7c')
    dab(c, core, [(12, 15), (17, 15), (21, 17)], '#dfe3e6')   # bare metal glints
    dab(c, core, [(13, 15), (16, 20)], '#b0b6bc')
    c.outline()
    return c.image()


def meteorite_pallasite():
    c = Canvas()
    metal = ['#c2c6ca', '#989ca2', '#6c7077', '#474a51']
    inside = blob(c, 16, 19, 7.0, 5.8, 37, metal, wob=(0.08, 0.06, 0.04), grain=0.2)
    core = core_of(inside)
    # olivine crystals set in the metal: rounded grains with a lit corner
    grains = [(11, 17), (14, 15), (17, 16), (20, 17), (12, 20), (15, 19), (18, 20), (21, 20),
              (14, 22), (17, 23), (20, 22)]
    for i, (x, y) in enumerate(grains):
        big = i % 3 != 2
        body = [(x, y), (x + 1, y), (x, y + 1), (x + 1, y + 1)] if big else [(x, y), (x + 1, y)]
        dab(c, core, body, '#8f9d1f')
        dab(c, core, [(x, y)], '#cbd84a')
        if big:
            dab(c, core, [(x + 1, y + 1)], '#59661a')
    # a rim of dark fusion crust left on the underside
    for q in inside:
        if q not in core and inside[q] < -0.1:
            c.set(q[0], q[1], '#2b2422')
    dab(c, core, [(13, 14), (19, 15)], '#f1f3f4')
    c.outline()
    return c.image()


def meteorite_lunar():
    c = Canvas()
    grey = ['#bdbdb6', '#9a9a95', '#787874', '#58585c']
    inside = blob(c, 16, 19.5, 6.4, 5.2, 41, grey, wob=(0.14, 0.09, 0.08), grain=0.26)
    core = core_of(inside)
    # pale angular clasts in the breccia
    for x, y, shape in ((12, 17, 'L'), (16, 16, 'T'), (19, 19, 'L'), (14, 21, 'D'), (18, 22, 'D'), (11, 20, 'D')):
        pts = {'L': [(x, y), (x + 1, y), (x, y + 1)], 'T': [(x, y), (x + 1, y), (x + 2, y), (x + 1, y + 1)],
               'D': [(x, y), (x + 1, y)]}[shape]
        dab(c, core, pts, '#e9e7de')
        dab(c, core, [(pts[-1][0] + 1, pts[-1][1])], '#63635f')
    dab(c, core, [(15, 19), (20, 17), (13, 15)], '#4a4a4e')    # dark glass specks
    # thin dark crust still clinging to the underside
    for q in inside:
        if q not in core and inside[q] < 0.0:
            c.set(q[0], q[1], '#37322e')
    c.outline()
    return c.image()


def meteorite_martian():
    c = Canvas()
    crust = ['#565c5a', '#2e3231', '#1c1f1f', '#111213']
    inside = blob(c, 16, 19.5, 6.8, 5.2, 53, crust, wob=(0.09, 0.07, 0.04), grain=0.16)
    core = core_of(inside)
    # the broken face on the right: dark greenish-grey basalt
    for q in core:
        x, y = q
        if x - 16 > 1.5 + (y - 19) * 0.45 + (noise(x, y, 4) - 0.5):
            light = inside[q]
            c.set(x, y, '#93a184' if light > 0.1 else '#74826a' if light > -0.3 else '#566250')
    dab(c, core, [(19, 18), (21, 20), (20, 22)], '#3f4a3c')
    dab(c, core, [(20, 17), (22, 19)], '#b4c0a2')
    # wet-looking gloss streaks on the black crust
    dab(c, core, [(11, 17), (12, 16), (13, 16), (14, 15)], '#aab4b0')
    dab(c, core, [(12, 17), (13, 17)], '#7c8683')
    dab(c, core, [(11, 20), (12, 21)], '#4a504e')
    dab(c, core, [(13, 15)], '#f0f4f2')
    c.outline()
    return c.image()


def meteorite_buried():
    c = Canvas()
    # the drift: a long windward ramp on the left, a short lee slope on the right
    snow = ['#fbfbf9', '#eef0ee', '#dbe5ec', '#c0d2e0']
    for x in range(5, 28):
        t = (x - 5) / 22.0
        y0 = 25 - int(round(6.4 * math.sin(math.pi * t ** 0.75) ** 0.9))
        for y in range(y0, 26):
            d = y - y0
            k = 0 if d == 0 else 1 if d < 3 else 2
            if x > 19 and d > 0:
                k = min(3, k + 1)                         # lee side in shade
            if y == 25:
                k = 3
            if k == 1 and noise(x, y, 2) > 0.8:
                k = 0
            c.set(x, y, snow[k])
    c.outline('#7f97ab')                                  # a cold blue-grey edge, softer than a stone's
    # the crown of the stone standing clear of the crest, snow lapping over its foot
    for j, row in enumerate(('..ooo..', '.oabbo.', 'oabccdo', 'oSbcSdo', '.SsSsS.')):
        for i, ch in enumerate(row):
            if ch != '.':
                c.set(11 + i, 15 + j, {'o': OUT, 'a': '#6a5646', 'b': '#493a2f', 'c': '#32271f', 'd': '#1f1815',
                                       'S': snow[0], 's': snow[1]}[ch])
    return c.image()


# ---------------------------------------------------------- meteoric metals

def meteoric_iron():
    c = Canvas()
    top, top_hi, top_lo = '#677180', '#9facbb', '#4c5460'
    front, front_hi, front_lo, side = '#414852', '#566070', '#2e333b', '#262a31'
    # top face: a parallelogram leaning right, 12 wide and 4 deep
    for j in range(4):
        y, x0 = 14 + j, 10 + (3 - j)
        for x in range(x0, x0 + 12):
            u = x - x0
            k = top
            if (u + j) % 4 == 0:                           # Widmanstatten lamellae, one set...
                k = top_hi
            elif (u - 2 * j) % 6 == 2:                     # ...crossed by a fainter second set
                k = top_lo
            c.set(x, y, k)
    c.pts('#eef3f8', (14, 14), (19, 16))
    # front face, with the hammered lower edge a little uneven
    c.rect(10, 18, 21, 20, front)
    c.hline(10, 21, 18, front_hi)
    c.hline(10, 21, 20, front_lo)
    c.pts(front_lo, (12, 19), (17, 19))
    # right end face
    for i in range(1, 4):
        for y in range(3):
            c.set(21 + i, 18 - i + y, side if y else '#383e48')
    c.outline('#14161a')
    return c.image()


def iridium():
    c = Canvas()
    ramp = ['#ffffff', '#e9edf2', '#bcc5d1', '#8891a3']
    inside = blob(c, 15.5, 18.5, 5.2, 4.2, 71, ramp, wob=(0.06, 0.05, 0.03), grain=0.1, squash=1.15)
    core = core_of(inside)
    dab(c, core, [(13, 16), (14, 16), (13, 17), (12, 17)], '#ffffff')
    dab(c, core, [(17, 20), (18, 19)], '#d5dbe3')
    dab(c, core, [(15, 21), (16, 21)], '#7a8496')
    blob(c, 22.5, 21.0, 1.6, 1.6, 73, ramp, wob=(0.0,), grain=0.0, squash=1.0)
    c.set(22, 20, '#ffffff')
    c.outline('#2b303b')
    return c.image()


OLIVINE = [
    '...ooooo...',
    '..oLLLLLo..',
    '.oLlllllmo.',
    'oLlTTTTtmdo',
    'oLlTTwTtmdo',
    'oLlTwTTtmdo',
    'oLlwTTTtmdo',
    'oLlTTTttmdo',
    'oLlttttmmdo',
    '.omlmmmmdo.',
    '..odddddo..',
    '...ooooo...',
]
OLIVINE_PAL = {'o': '#4d5c14', 'L': '#d3e268', 'l': '#b4cc3c', 'T': '#9cb82c', 't': '#86a024',
               'm': '#748c1e', 'd': '#5e7418', 'w': '#f6fbd8'}


def olivine():
    c = Canvas()
    for j, row in enumerate(OLIVINE):
        for i, ch in enumerate(row):
            if ch != '.':
                c.set(11 + i, 10 + j, OLIVINE_PAL[ch])
    return c.image()


# ------------------------------------------------------------ polar station
RED_HI, RED, RED_LO, RED_DK = '#cf6044', '#ab4330', '#832f22', '#5c2019'
STEEL_HI, STEEL, STEEL_LO, STEEL_DK = '#dfe3e6', '#a9afb6', '#72777e', '#43474d'
BRASS_HI, BRASS, BRASS_LO = '#f0c860', '#c8962e', '#8a621c'
WOOD_HI, WOOD, WOOD_LO, WOOD_DK = '#b98445', '#8f6230', '#66421c', '#40280f'
BLUE_HI, BLUE, BLUE_LO, BLUE_DK = '#5d8fd6', '#3566b0', '#264b88', '#172c52'
PAGE, PAGE_LO = '#f1e9cd', '#c9bd98'


def polar_station():
    c = Canvas()
    # cabinet body
    c.rect(5, 12, 24, 28, RED)
    c.vline(5, 12, 28, RED_HI)
    c.rect(23, 12, 24, 28, RED_LO)
    c.hline(5, 24, 28, RED_DK)
    # quilted insulation seams
    c.hline(6, 22, 19, RED_LO)
    # lid: frosted sheet metal with drifted snow
    c.rect(4, 9, 25, 11, STEEL)
    c.hline(4, 25, 9, STEEL_HI)
    c.hline(4, 25, 11, STEEL_LO)
    c.pts('#ffffff', (12, 8), (13, 8), (14, 8), (15, 8), (16, 8), (17, 8), (18, 8), (19, 8), (20, 8), (21, 8),
          (14, 7), (15, 7), (16, 7), (17, 7), (18, 7), (19, 7))
    c.pts('#dbe5ec', (22, 8), (20, 7), (11, 8))
    # instrument panel
    c.rect(7, 13, 22, 18, '#2c3036')
    c.hline(7, 22, 13, '#1c1f23')
    c.vline(7, 13, 18, '#1c1f23')
    for cx in (10, 15):                                   # two brass-rimmed dials
        c.rect(cx - 1, 14, cx + 1, 17, BRASS)
        c.pts(BRASS_HI, (cx - 1, 14), (cx, 14))
        c.pts(BRASS_LO, (cx + 1, 17), (cx + 1, 16))
        c.rect(cx - 1 + 0, 15, cx + 0, 16, '#f4f1e4')
        c.set(cx, 15, '#f4f1e4')
    c.pts('#1c1f23', (10, 16), (14, 15))                   # needles
    c.pts('#6fe07a', (18, 14))                             # running lamp
    c.pts('#2f8a3c', (19, 14))
    c.pts('#e8553e', (21, 14))                             # alarm lamp
    c.rect(18, 16, 21, 17, '#565c64')                      # chart window
    c.pts('#dfe3e6', (18, 16), (20, 17), (21, 16))
    c.pts('#9aa1a9', (19, 17))
    # door
    c.rect(7, 21, 14, 26, RED)
    c.hline(7, 14, 21, RED_HI)
    c.vline(7, 21, 26, RED_HI)
    c.hline(7, 14, 26, RED_DK)
    c.vline(14, 21, 26, RED_DK)
    c.pts(BRASS_HI, (12, 23))
    c.pts(BRASS_LO, (12, 24))
    c.pts(RED_LO, (9, 23), (10, 23), (9, 24), (10, 24))    # stencilled plate
    # logbook rack
    c.rect(16, 21, 22, 26, '#241b18')
    c.hline(16, 22, 26, WOOD)
    c.vline(17, 22, 25, BLUE)
    c.vline(18, 22, 25, BLUE_LO)
    c.vline(19, 23, 25, '#c9a468')
    c.vline(20, 22, 25, BLUE_HI)
    c.vline(21, 22, 25, BLUE)
    c.pts(PAGE, (17, 22), (20, 22), (21, 22))
    c.pts(BRASS_HI, (17, 24), (21, 24))
    # skids
    c.rect(5, 29, 9, 29, STEEL_DK)
    c.rect(20, 29, 24, 29, STEEL_DK)
    # aerial mast with two crossbars, and its lead down to the lid
    c.vline(8, 1, 8, STEEL)
    c.vline(9, 1, 8, STEEL_DK)
    c.pts(BRASS_HI, (8, 0))
    c.pts(BRASS_LO, (9, 0))
    c.hline(4, 13, 3, STEEL_DK)
    c.hline(5, 12, 2, STEEL_HI)
    c.hline(6, 11, 6, STEEL_DK)
    c.hline(7, 10, 5, STEEL_HI)
    c.vline(8, 1, 8, STEEL)
    c.vline(9, 1, 8, STEEL_DK)
    c.outline()
    return c.image()


def ice_core_drill(frame=None):
    """frame None is the idle rig; 0..3 are the working loop."""
    on = frame is not None
    f = frame or 0
    c = Canvas()
    # hole in the ice and its collar of chips (drawn first, under the rig)
    c.rect(12, 28, 19, 29, '#e9f3f9')
    c.hline(13, 18, 28, '#c5ddec')
    c.hline(14, 17, 29, '#2e5c8c')
    c.hline(14, 17, 28, '#3f74a6')
    # skid beams
    c.rect(2, 28, 10, 29, WOOD_LO)
    c.hline(2, 10, 28, WOOD)
    c.rect(21, 28, 29, 29, WOOD_LO)
    c.hline(21, 29, 28, WOOD)
    # derrick legs, apex at the crown
    for x_foot, sign in ((4, 1), (27, -1)):
        for y in range(5, 28):
            xi = int(round(x_foot + sign * (27 - y) / 22.0 * 9.5))
            c.set(xi, y, WOOD_HI if sign == 1 else WOOD)
            c.set(xi + sign, y, WOOD if sign == 1 else WOOD_LO)
    # two girts; the bays stay open so the drill string and winch read clearly
    c.hline(10, 21, 13, WOOD)
    c.hline(10, 21, 14, WOOD_DK)
    c.hline(7, 24, 20, WOOD)
    c.hline(7, 24, 21, WOOD_DK)
    # rack of pulled cores on the right skid
    c.hline(21, 27, 26, '#cfe6f4')
    c.hline(21, 27, 27, '#9fc6e0')
    c.pts('#eef8fd', (21, 26), (24, 26))
    c.pts('#7fa6c4', (23, 26), (23, 27), (26, 26), (26, 27))

    # the machinery is outlined on its own so it stands clear of the open frame
    m = Canvas()
    # winch drum on the left skid
    m.rect(8, 22, 10, 26, STEEL)
    m.rect(7, 23, 11, 25, STEEL)
    m.rect(8, 23, 10, 25, '#6e5a3e')                       # coiled cable
    m.pts('#9a8058', (8, 23), (9, 23))
    m.pts(STEEL_HI, (8, 22), (7, 23))
    m.pts(STEEL_LO, (10, 26), (11, 25))
    # crank: four positions round the drum axle
    ax, ay = 9, 24
    hx, hy = ((0, -3), (3, 0), (0, 3), (-3, 0))[f % 4] if on else (-2, 2)
    m.line(ax, ay, ax + hx, ay + hy, STEEL_LO)
    m.set(ax, ay, BRASS_HI)
    m.set(ax + hx, ay + hy, WOOD_HI)
    # crown block and sheave
    m.rect(13, 2, 18, 5, STEEL_LO)
    m.hline(13, 18, 2, STEEL_HI)
    m.rect(15, 3, 16, 4, BRASS)
    m.set(15 + (f % 2 if on else 0), 3 + (f // 2 % 2 if on else 0), BRASS_HI)
    m.hline(13, 18, 5, STEEL_DK)
    # drill string: two pixels wide, with couplings and a turning flight mark
    for y in range(6, 29):
        m.set(15, y, STEEL_HI)
        m.set(16, y, STEEL)
    for y in range(6, 28):                                 # the spiral, walking down while it turns
        ph = (y - (f if on else 0)) % 4
        if ph == 0:
            m.set(15, y, STEEL)
            m.set(16, y, STEEL_LO)
        elif ph == 1:
            m.set(16, y, STEEL_DK)
    for y in (10, 18, 25):                                 # couplings
        m.pts(BRASS, (15, y))
        m.pts(BRASS_LO, (16, y))
    m.outline()
    for y in (28, 29):                                     # the string runs on down the hole
        m.set(14, y, (0, 0, 0, 0))
        m.set(17, y, (0, 0, 0, 0))
    m.set(15, 29, (0, 0, 0, 0))
    m.set(16, 29, (0, 0, 0, 0))
    c.line(10, 21, 14, 6, '#2a2d31')                       # winch cable up to the crown
    c.im.alpha_composite(m.im)
    c.p = c.im.load()
    c.pts('#2e5c8c', (15, 29), (16, 29))
    if on:
        # ice chips thrown from the hole
        chips = [[(12, 26), (19, 27)], [(11, 25), (20, 25), (13, 27)], [(10, 26), (19, 24), (18, 27)], [(12, 27), (20, 26)]][f % 4]
        c.pts('#ffffff', *chips)
    c.outline(outer_only=True)
    return c.image()


def ice_core():
    c = Canvas()
    body, hi, lo, edge = '#cfe7f5', '#f1f9fd', '#9cc5e1', '#4f83b0'
    a = 225
    for x in range(5, 27):
        for y in range(13, 20):
            if x == 5 and y in (13, 19):
                continue
            k = hi if y == 14 else lo if y >= 18 else body
            if y == 13:
                k = body
            c.set(x, y, k, a)
    # annual layers: faint bands, one grey ash layer and one cloudy bubbly stretch
    for x in (8, 11, 13, 17, 20, 23):
        for y in range(13, 20):
            c.set(x, y, '#b3d4ea' if y < 18 else '#86b3d3', a)
    for y in range(13, 20):
        c.set(15, y, '#8d9aa6', a)
    c.pts('#ffffff', (9, 16), (18, 15), (21, 17), (12, 16))
    # the cut end on the right, seen at a slant
    for y in range(13, 20):
        c.set(26, y, '#e6f3fa', 255)
        c.set(25, y, '#e6f3fa' if y in (14, 15, 16, 17, 18) else body, 240)
    c.pts('#a9cfe8', (26, 15), (26, 17), (25, 16))
    c.outline(edge)
    # round off the four corners of the outline
    return c.image()


BOOK = [
    '..kkkkkkkkkkkkk.',
    '.kDbBBBBBBBBBBck',
    '.kDbBBBBBBBBBcck',
    '.kDgppppppppBcPk',
    '.kDbpiiiiiipBcPk',
    '.kDbppppppppBcPk',
    '.kDbpiiiiippBcPk',
    '.kDbppppppppBcPk',
    '.kDbBBBBBBBBBcPk',
    '.kDbBBBBwBBBBcPk',
    '.kDbBBBwwwBBBcPk',
    '.kDbBBwwBwwBBcPk',
    '.kDbBBBwwwBBBcPk',
    '.kDgBBBBwBBBBcPk',
    '.kDbBBBBBBBBBcPk',
    '.kDbBBBBBBBBccPk',
    '.kDcccccccccccPk',
    '.kkPPPPPPPPPPPqk',
    '..kkkkkkkkkkkkk.',
]
BOOK_PAL = {'k': BLUE_DK, 'D': BLUE_LO, 'b': BLUE_HI, 'B': BLUE, 'c': BLUE_LO, 'g': BRASS_HI,
            'p': PAGE, 'i': '#6b6250', 'w': '#e9f3f9', 'P': PAGE, 'q': PAGE_LO}


def polar_log():
    c = Canvas()
    for j, row in enumerate(BOOK):
        for i, ch in enumerate(row):
            if ch != '.':
                c.set(8 + i, 7 + j, BOOK_PAL[ch])
    return c.image()


# -------------------------------------------------------------------- sheets

def build():
    """path -> {state: (frames, delays)}; delays is None for a still state."""
    still = lambda im: ([im], None)  # noqa: E731
    return {
        'icons/turf/blue_ice.dmi': {'blue_ice%d' % n: still(blue_ice(n)) for n in (1, 2, 3, 4)},
        'icons/obj/meteorites.dmi': {
            'meteorite_stony': still(meteorite_stony()),
            'meteorite_iron': still(meteorite_iron()),
            'meteorite_pallasite': still(meteorite_pallasite()),
            'meteorite_lunar': still(meteorite_lunar()),
            'meteorite_martian': still(meteorite_martian()),
            'meteorite_buried': still(meteorite_buried()),
        },
        'icons/obj/meteoric_metals.dmi': {
            'meteoric_iron': still(meteoric_iron()),
            'iridium': still(iridium()),
            'olivine': still(olivine()),
        },
        'icons/obj/polar_station.dmi': {
            'polar_station': still(polar_station()),
            'ice_core_drill': still(ice_core_drill()),
            'ice_core_drill_on': ([ice_core_drill(i) for i in range(4)], (2, 2, 2, 2)),
            'ice_core': still(ice_core()),
            'polar_log': still(polar_log()),
        },
    }


def render(states):
    frames = [fr for group, _ in states.values() for fr in group]
    cols = min(COLUMNS, len(frames))
    sheet = Image.new('RGBA', (S * cols, S * -(-len(frames) // cols)), (0, 0, 0, 0))
    for i, fr in enumerate(frames):
        sheet.paste(fr, (i % cols * S, i // cols * S))
    text = '# BEGIN DMI\nversion = 4.0\n\twidth = %d\n\theight = %d\n' % (S, S)
    for name, (group, delays) in states.items():
        text += 'state = "%s"\n\tdirs = 1\n\tframes = %d\n' % (name, len(group))
        if delays:
            text += '\tdelay = %s\n' % ','.join(str(d) for d in delays)
    return sheet, text + '# END DMI\n'


def write_dmi(path, states):
    sheet, text = render(states)
    meta = PngImagePlugin.PngInfo()
    meta.add_text('Description', text, zip=True)
    sheet.save(path, format='PNG', pnginfo=meta, optimize=True)


def check(path, states):
    sheet, text = render(states)
    if not Path(path).is_file():
        return ['missing']
    with Image.open(path) as im:
        have_text = im.info.get('Description', '')
        have = im.convert('RGBA')
    problems = []
    if have_text != text:
        problems.append('state metadata differs')
    if have.size != sheet.size or have.tobytes() != sheet.tobytes():
        problems.append('pixels differ')
    return problems


# ------------------------------------------------------------------- preview

def existing(path, name):
    """One state of an existing sheet, for comparison strips only."""
    with Image.open(ROOT / path) as im:
        text = im.info['Description']
        im = im.convert('RGBA')
    index = 0
    for m in re.finditer(r'state = "(.*?)"\n\tdirs = (\d+)\n\tframes = (\d+)', text):
        if m.group(1) == name:
            cols = im.width // S
            x, y = index % cols * S, index // cols * S
            return im.crop((x, y, x + S, y + S))
        index += int(m.group(2)) * int(m.group(3))
    return None


def tiled(pick, n=4):
    out = Image.new('RGBA', (S * n, S * n))
    for j in range(n):
        for i in range(n):
            out.paste(pick(i, j), (i * S, j * S))
    return out


def write_preview(path, sheets):
    """Review sheet of the actual sprite pixels; not a gameplay screenshot."""
    z, pad, lab = 4, 10, 14
    dark, light, page = (38, 42, 50, 255), (226, 233, 238, 255), (24, 26, 31, 255)
    cell = S * z
    rows = []                                              # (title, [(label, image)])
    for rel, states in sheets.items():
        items = []
        for name, (group, delays) in states.items():
            if len(group) == 1:
                items.append((name, group[0]))
            else:
                for k, fr in enumerate(group):
                    items.append(('%s f%d (%dds)' % (name, k + 1, delays[k]), fr))
        rows.append((rel, items))
    ice = [sheets['icons/turf/blue_ice.dmi']['blue_ice%d' % n][0][0] for n in (1, 2, 3, 4)]
    wide = max(len(items) for _, items in rows)
    width = max(pad + wide * (cell + pad), pad + 3 * (cell * 4 + pad))
    height = pad + sum(lab * 2 + 2 * cell + pad * 2 for _ in rows) + lab * 2 + cell * 4 + pad * 2 \
        + lab * 2 + S * 2 * 2 + pad * 2
    img = Image.new('RGBA', (width, height), page)
    d = ImageDraw.Draw(img)
    y = pad
    for rel, items in rows:
        d.text((pad, y), '%s  -  4x on dark, then on light' % rel, fill=(255, 255, 255))
        y += lab + 2
        for i, (name, fr) in enumerate(items):
            x = pad + i * (cell + pad)
            d.text((x, y), name, fill=(200, 210, 220))
            big = fr.resize((cell, cell), Image.NEAREST)
            for k, bg in enumerate((dark, light)):
                yy = y + lab + k * (cell + 2)
                d.rectangle((x, yy, x + cell - 1, yy + cell - 1), fill=bg)
                img.alpha_composite(big, (x, yy))
        y += lab + 2 * cell + pad * 2
    # tiling comparison
    d.text((pad, y), 'blue ice tiled 4x4 (mixed variants)   |   snow (icons/turf/snow.dmi grass0)   |   '
           'frozen sea (icons/turf/beach.dmi seashallow_frozen)', fill=(255, 255, 255))
    y += lab + 2
    mix = tiled(lambda i, j: ice[int(noise(i, j, 17) * 4) % 4])
    snow = existing('icons/turf/snow.dmi', 'grass0')
    sea = existing('icons/turf/beach.dmi', 'seashallow_frozen')
    panels = [mix] + [tiled(lambda i, j, t=t: t) for t in (snow, sea) if t is not None]
    for i, pnl in enumerate(panels):
        img.paste(pnl.resize((cell * 4, cell * 4), Image.NEAREST), (pad + i * (cell * 4 + pad), y))
    y += cell * 4 + pad
    # everything at game scale on the ice, 2x so it can be judged for readability
    d.text((pad, y), 'in place on blue ice, snow and frozen sea at 2x (1x pixels doubled)', fill=(255, 255, 255))
    y += lab + 2
    objs = [group[0] for rel, states in sheets.items() if 'turf' not in rel for group, _ in states.values()]
    strip = Image.new('RGBA', (S * len(objs), S * 2))
    for i, o in enumerate(objs):
        strip.paste(ice[i % 4], (i * S, 0))
        ground = snow if (i % 2 == 0 or sea is None) else sea
        if ground is not None:
            strip.paste(ground, (i * S, S))
        strip.alpha_composite(o, (i * S, 0))
        strip.alpha_composite(o, (i * S, S))
    img.paste(strip.resize((strip.width * 2, strip.height * 2), Image.NEAREST), (pad, y))
    img.paste(strip, (pad + strip.width * 2 + pad, y))
    out = str(path)
    folder = os.path.dirname(out)
    if folder:
        os.makedirs(folder + '/', exist_ok=True)
    img.convert('RGB').save(out, format='PNG')


def main():
    sheets = build()
    failed = False
    for rel, states in sheets.items():
        if '--check' in sys.argv:
            problems = check(ROOT / rel, states)
            for p in problems:
                print('%s: %s' % (rel, p))
            failed = failed or bool(problems)
            if not problems:
                print('%s matches (%d states, %d frames)'
                      % (rel, len(states), sum(len(g) for g, _ in states.values())))
        else:
            write_dmi(ROOT / rel, states)
            print('wrote %s (%d states)' % (rel, len(states)))
    if '--preview' in sys.argv[1:-1]:
        write_preview(sys.argv[sys.argv.index('--preview') + 1], sheets)
    if failed:
        sys.exit(1)


if __name__ == '__main__':
    main()
