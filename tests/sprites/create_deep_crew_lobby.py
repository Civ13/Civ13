"""Script-drawn lobby picture for Deep Crew rounds: icons/lobby/deep_crew.png.

A cross-section of the sea. A sea outpost pier stands on the lit surface, the
crew's small steel submarine runs mid-water with its portholes lit, a sonar
ping and a searchlight reaching down, and a trench brute and a plate leech
wait in the dark over a wreck. The words DEEP CREW are drawn with the 5x7
block letters below.

Everything is drawn on a 240x240 pixel grid from the fixed colours in this
file and doubled to 480x480 with nearest-neighbour, so one drawn pixel is two
screen pixels, the same grain as a game sprite shown at 2x. The only reused
art is the game's own sea animals, read from their sheets at true size:

  icons/mob/sea_hunters.dmi   `trench_brute` (west), `plate_leech` (east)
  icons/mob/sea_life.dmi      `drift_jelly`

No external or generated artwork and no fonts; nothing is copied from another
game. The picture is deterministic (no random numbers, no clock).

    python3 tests/sprites/create_deep_crew_lobby.py [--out <png>] [--preview <png>]

`--preview <png>` also writes a 2x copy (960x960). Released under Civ13
AGPL-3.0.
"""
import math
import re
import sys
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / 'icons/lobby/deep_crew.png'
DMI_HUNTERS = ROOT / 'icons/mob/sea_hunters.dmi'
DMI_LIFE = ROOT / 'icons/mob/sea_life.dmi'

W = H = 240          # drawing grid; the picture is this doubled
SCALE = 2
SURFACE = 40         # first water row
SEABED = 204         # top of the seabed ridge
PALETTE_SIZE = 96

# sky, top to horizon
SKY = [(22, 26, 52), (38, 36, 70), (66, 48, 88), (104, 62, 96), (150, 82, 94),
       (196, 112, 88), (230, 150, 92), (246, 190, 116)]
CLOUD = (88, 58, 96)
CLOUD_LIT = (214, 132, 100)
# water, surface to the bottom
WATER = [(70, 164, 170), (52, 142, 160), (40, 120, 150), (30, 100, 138), (24, 82, 124),
         (18, 66, 108), (14, 52, 92), (11, 41, 77), (9, 32, 63), (7, 25, 51),
         (6, 19, 41), (5, 14, 32), (4, 10, 25), (3, 7, 19), (2, 5, 14), (2, 4, 11)]
FOAM = (226, 244, 236)
GLINT = (250, 214, 150)
SILT = [(10, 16, 28), (6, 10, 19), (3, 6, 12)]
WRECK = (16, 34, 54)
WRECK_RIM = (30, 58, 80)
# outpost pier, seen against the evening sky
PIER = (14, 14, 26)
PIER_LIT = (58, 44, 60)
PIER_WET = (8, 22, 40)
LAMP = (255, 226, 140)
BEACON = (240, 70, 60)
# submarine steel, light to rim, then its trim
STEEL = [(176, 188, 190), (132, 146, 152), (94, 108, 120), (62, 74, 90), (38, 46, 62)]
RIM = (8, 11, 20)
KEEL = (118, 50, 44)
KEEL_DARK = (74, 32, 36)
SEAM = (50, 60, 76)
BRASS = (206, 160, 84)
PORT = (255, 232, 150)
PORT_CORE = (255, 250, 220)
BEAM = (190, 220, 200)
SONAR = (110, 240, 180)
BUBBLE = (170, 214, 220)
# lettering
INK = [(255, 244, 204), (250, 222, 150), (236, 188, 104), (206, 142, 72)]
INK_RIM = (6, 12, 26)

BAYER = [[0, 8, 2, 10], [12, 4, 14, 6], [3, 11, 1, 9], [15, 7, 13, 5]]

FONT = {
    'D': ['1111.', '1...1', '1...1', '1...1', '1...1', '1...1', '1111.'],
    'E': ['11111', '1....', '1....', '1111.', '1....', '1....', '11111'],
    'P': ['1111.', '1...1', '1...1', '1111.', '1....', '1....', '1....'],
    'C': ['.1111', '1....', '1....', '1....', '1....', '1....', '.1111'],
    'R': ['1111.', '1...1', '1...1', '1111.', '1.1..', '1..1.', '1...1'],
    'W': ['1...1', '1...1', '1...1', '1.1.1', '1.1.1', '11.11', '1...1'],
}


def dither(value, x, y):
    """Round a fractional band number down or up on the 4x4 ordered pattern."""
    low = math.floor(value)
    return low + (1 if (value - low) * 16 > BAYER[y % 4][x % 4] + 0.5 else 0)


def mix(a, b, t):
    return tuple(int(round(a[i] + (b[i] - a[i]) * t)) for i in range(3))


class Canvas:
    def __init__(self):
        self.px = [[(0, 0, 0)] * W for _ in range(H)]

    def put(self, x, y, colour, alpha=1.0):
        x, y = int(x), int(y)
        if 0 <= x < W and 0 <= y < H:
            self.px[y][x] = colour if alpha >= 1 else mix(self.px[y][x], colour, alpha)

    def rect(self, x0, y0, x1, y1, colour, alpha=1.0):
        for y in range(y0, y1 + 1):
            for x in range(x0, x1 + 1):
                self.put(x, y, colour, alpha)

    def line(self, x0, y0, x1, y1, colour, alpha=1.0):
        steps = max(abs(x1 - x0), abs(y1 - y0), 1)
        for i in range(steps + 1):
            self.put(round(x0 + (x1 - x0) * i / steps), round(y0 + (y1 - y0) * i / steps),
                     colour, alpha)

    def glow(self, cx, cy, radius, colour, strength):
        for y in range(int(cy - radius), int(cy + radius) + 1):
            for x in range(int(cx - radius), int(cx + radius) + 1):
                d = math.hypot(x - cx, y - cy) / radius
                if d < 1:
                    self.put(x, y, colour, strength * (1 - d) ** 2)

    def image(self):
        img = Image.new('RGB', (W, H))
        img.putdata([c for row in self.px for c in row])
        return img


# ------------------------------------------------------------ game sprites

def dmi_frame(path, state, direction=0, frame=0):
    """One frame of a state as RGBA; directions run south, north, east, west."""
    sheet = Image.open(path)
    text = sheet.info['Description']
    size = int(re.search(r'width = (\d+)', text).group(1))
    index = 0
    for name, dirs, frames in re.findall(r'state = "(.*?)"\n\tdirs = (\d+)\n\tframes = (\d+)', text):
        if name == state:
            index += frame * int(dirs) + direction
            break
        index += int(dirs) * int(frames)
    else:
        raise KeyError(state)
    per_row = sheet.width // size
    left, top = (index % per_row) * size, (index // per_row) * size
    return sheet.convert('RGBA').crop((left, top, left + size, top + size))


def blit(cv, sprite, left, top, shade=None, opacity=1.0):
    """Draw a sprite; `shade(x, y, rgb)` recolours each pixel for the depth."""
    data = sprite.load()
    for sy in range(sprite.height):
        for sx in range(sprite.width):
            r, g, b, a = data[sx, sy]
            if a:
                x, y = left + sx, top + sy
                colour = shade(x, y, (r, g, b)) if shade else (r, g, b)
                cv.put(x, y, colour, a / 255 * opacity)


# ------------------------------------------------------------ the scene

BEAM_FROM = (176, 127)      # the searchlight under the bow
BEAM_ANGLE = math.radians(52)
BEAM_SPREAD = math.radians(15)
BEAM_REACH = 92.0


def beam(x, y):
    """How strongly the searchlight lights this spot, 0 to 1."""
    dx, dy = x - BEAM_FROM[0], y - BEAM_FROM[1]
    dist = math.hypot(dx, dy)
    if dist < 1 or dist > BEAM_REACH:
        return 0.0
    off = abs(math.atan2(dy, dx) - BEAM_ANGLE)
    if off > BEAM_SPREAD:
        return 0.0
    return (1 - off / BEAM_SPREAD) ** 0.7 * (1 - dist / BEAM_REACH) ** 0.8


def water_band(x, y):
    """Fractional water colour number: depth, surface light shafts, the beam."""
    depth = (y - SURFACE) / (H - SURFACE)
    band = depth ** 0.82 * (len(WATER) - 1) * 1.08
    shaft = math.sin((x + (y - SURFACE) * 0.45) * 0.105) + 0.6 * math.sin((x + (y - SURFACE) * 0.45) * 0.041 + 2)
    if shaft > 0.75:
        band -= 1.5 * max(0.0, 1 - depth / 0.5)
    band -= 3.4 * beam(x, y)
    return min(max(band, 0), len(WATER) - 1)


def water_colour(x, y):
    return WATER[min(max(dither(water_band(x, y), x, y), 0), len(WATER) - 1)]


def draw_sky(cv):
    for y in range(SURFACE):
        for x in range(W):
            band = (y / (SURFACE - 1)) ** 1.25 * (len(SKY) - 1)
            cv.put(x, y, SKY[min(dither(band, x, y), len(SKY) - 1)])
    for left, right, y in ((96, 150, 9), (112, 170, 12), (178, 236, 19), (150, 204, 22),
                           (88, 118, 25), (200, 240, 28)):
        for x in range(left, right):
            edge = min(x - left, right - x)
            cv.put(x, y, CLOUD)
            if edge > 4:
                cv.put(x, y + 1, CLOUD_LIT)
            if edge > 9:
                cv.put(x, y - 1, CLOUD)
    # low sun on the horizon, right of the pier
    for y in range(SURFACE - 9, SURFACE):
        for x in range(190, 216):
            if math.hypot(x - 203, y - (SURFACE - 1)) < 8.5:
                cv.put(x, y, (255, 236, 176))
    cv.glow(203, SURFACE - 2, 26, (255, 214, 140), 0.55)


def draw_water(cv):
    for y in range(SURFACE, H):
        for x in range(W):
            cv.put(x, y, water_colour(x, y))
    # the surface line and the sun's path on it
    for x in range(W):
        ripple = (x * 7 + (x // 5) * 3) % 11
        cv.put(x, SURFACE, FOAM if ripple < 6 else WATER[0])
        if ripple in (1, 2, 8):
            cv.put(x, SURFACE + 1, FOAM, 0.55)
        if abs(x - 203) < 22 and ripple % 3 == 0:
            cv.put(x, SURFACE + 1 + (x % 2), GLINT, 0.8)
        if abs(x - 203) < 12 and ripple % 2 == 0:
            cv.put(x, SURFACE + 3, GLINT, 0.45)


def draw_pier(cv):
    deck = 28
    # pilings, dark in air and sinking into the water colour below
    for x in (6, 24, 42, 60):
        for y in range(deck, SURFACE + 9):
            for dx in (0, 1):
                if y < SURFACE:
                    cv.put(x + dx, y, PIER)
                else:
                    cv.put(x + dx, y, PIER_WET, 0.9 - (y - SURFACE) * 0.085)
    for x0, x1 in ((7, 24), (25, 42), (43, 60)):           # cross braces
        cv.line(x0, deck + 3, x1, SURFACE - 2, PIER)
    cv.rect(0, deck, 70, deck + 2, PIER)                    # deck
    cv.rect(0, deck, 70, deck, PIER_LIT)
    cv.rect(4, 15, 28, deck - 1, PIER)                      # station hut
    cv.rect(2, 13, 30, 14, PIER)
    cv.rect(2, 13, 30, 13, PIER_LIT)
    for x in (8, 15, 22):
        cv.rect(x, 19, x + 2, 21, LAMP)
        cv.glow(x + 1, 20, 5, LAMP, 0.35)
    cv.line(12, 12, 12, 3, PIER)                            # radio mast
    cv.line(9, 6, 15, 6, PIER)
    cv.put(12, 2, BEACON)
    cv.glow(12, 2, 5, BEACON, 0.5)
    cv.rect(33, 22, 37, deck - 1, PIER)                     # fuel drums
    cv.rect(39, 23, 42, deck - 1, PIER)
    cv.rect(50, 10, 52, deck - 1, PIER)                     # crane post and jib
    cv.line(51, 10, 84, 15, PIER)
    cv.line(51, 11, 84, 16, PIER)
    cv.line(51, 20, 70, 13, PIER)
    cv.line(44, 16, 51, 10, PIER)
    cv.line(84, 16, 84, SURFACE - 8, PIER)                  # cable and hook
    cv.rect(83, SURFACE - 8, 85, SURFACE - 6, PIER)
    cv.line(64, deck - 1, 64, 20, PIER)                     # dock lamp
    cv.line(64, 20, 67, 20, PIER)
    cv.put(67, 21, LAMP)
    cv.glow(67, 22, 6, LAMP, 0.45)
    for x in range(54, 70, 3):                              # rail
        cv.put(x, deck - 1, PIER)
        cv.put(x, deck - 2, PIER)
    cv.line(54, deck - 3, 70, deck - 3, PIER)
    # mooring buoy out on the water
    cv.rect(140, SURFACE - 3, 143, SURFACE, BEACON)
    cv.rect(140, SURFACE - 3, 143, SURFACE - 3, (255, 150, 120))
    cv.line(141, SURFACE - 4, 141, SURFACE - 7, PIER)
    cv.put(141, SURFACE - 8, LAMP)
    cv.line(142, SURFACE + 1, 150, SURFACE + 14, PIER_WET, 0.5)


def draw_title(cv):
    text, cell, top = 'DEEP CREW', 4, 52
    width = len(text) * 6 * cell - cell
    left = (W - width) // 2
    cells = []
    for n, char in enumerate(text):
        for row, line in enumerate(FONT.get(char, [])):
            for col, bit in enumerate(line):
                if bit == '1':
                    cells.append((left + (n * 6 + col) * cell, top + row * cell, row))
    for x, y, _ in cells:                                   # dark rim and drop shadow
        cv.rect(x - 1, y - 1, x + cell, y + cell + 1, INK_RIM)
    for x, y, row in cells:
        for dy in range(cell):
            for dx in range(cell):
                shade = (row * cell + dy) / (7 * cell - 1) * (len(INK) - 1)
                cv.put(x + dx, y + dy, INK[min(dither(shade, x + dx, y + dy), len(INK) - 1)])
    for x, y, row in cells:                                 # top-left glint per stroke
        if (x, y - cell, row - 1) not in cells:
            cv.rect(x, y, x + cell - 1, y, INK[0])
    # depth rule under the words, like a sounding line
    for x in range(left, left + width, 2):
        cv.put(x, top + 7 * cell + 4, INK[2], 0.7)


SUB_STERN, SUB_BOW, SUB_Y, SUB_R = 50, 184, 118, 11.0


def hull_half(x):
    u = (x - SUB_STERN) / (SUB_BOW - SUB_STERN)
    if u < 0 or u > 1:
        return -1
    if u < 0.3:
        return 1.5 + (SUB_R - 1.5) * (u / 0.3) ** 0.62
    if u > 0.9:
        return SUB_R * math.sqrt(max(0.0, 1 - ((u - 0.9) / 0.1) ** 2))
    return SUB_R


def draw_submarine(cv):
    # screw, rudder and stern planes
    cv.rect(SUB_STERN - 4, SUB_Y - 1, SUB_STERN, SUB_Y + 1, STEEL[3])
    for dy in range(-7, 8):
        cv.put(SUB_STERN - 5, SUB_Y + dy, BRASS if abs(dy) > 1 else STEEL[4])
        if abs(dy) in (3, 4, 5):
            cv.put(SUB_STERN - 6, SUB_Y + dy, BRASS)
            cv.put(SUB_STERN - 4, SUB_Y + dy, (150, 110, 60))
    for x in range(SUB_STERN + 2, SUB_STERN + 13):
        reach = 12 - (x - SUB_STERN - 2) // 2
        for y in range(SUB_Y - reach, SUB_Y + reach + 1):
            cv.put(x, y, STEEL[3] if y < SUB_Y else STEEL[4])
        cv.put(x, SUB_Y - reach, RIM)
        cv.put(x, SUB_Y + reach, RIM)
    cv.line(SUB_STERN + 1, SUB_Y - 12, SUB_STERN + 1, SUB_Y + 12, RIM)
    # sail with its masts
    sail_l, sail_r, sail_t = 112, 136, SUB_Y - 25
    cv.line(121, sail_t - 1, 121, sail_t - 12, STEEL[2])   # periscope
    cv.line(121, sail_t - 12, 123, sail_t - 12, STEEL[1])
    cv.line(126, sail_t - 1, 126, sail_t - 8, STEEL[3])    # radio mast
    cv.line(130, sail_t - 1, 130, sail_t - 5, STEEL[3])    # snorkel
    cv.rect(129, sail_t - 6, 131, sail_t - 5, STEEL[2])
    for y in range(sail_t, SUB_Y - 9):
        lean = (y - sail_t) // 5
        right = sail_r + min(3, (y - sail_t) // 3)
        for x in range(sail_l - lean, right + 1):
            t = (y - sail_t) / 14
            colour = STEEL[1] if t < 0.25 else STEEL[2] if t < 0.7 else STEEL[3]
            if x >= right - 2:
                colour = STEEL[3]
            cv.put(x, y, colour)
        cv.put(sail_l - lean - 1, y, RIM)
        cv.put(right + 1, y, RIM)
    cv.line(sail_l, sail_t - 1, sail_r, sail_t - 1, RIM)
    cv.line(sail_l, sail_t, sail_r, sail_t, STEEL[0])
    cv.rect(sail_l + 12, sail_t + 6, sail_r + 8, sail_t + 7, STEEL[3])   # sail planes
    cv.line(sail_l + 12, sail_t + 8, sail_r + 8, sail_t + 8, RIM)
    for x in (129, 133):                                    # bridge windows
        cv.rect(x, sail_t + 3, x + 1, sail_t + 4, PORT)
    cv.glow(132, sail_t + 4, 6, PORT, 0.3)
    # pressure hull
    for x in range(SUB_STERN, SUB_BOW + 1):
        half = hull_half(x)
        top, bottom = SUB_Y - half, SUB_Y + half
        for y in range(math.ceil(top), math.floor(bottom) + 1):
            t = (y - top) / max(bottom - top, 1)
            band = 0.2 + t * 4.3
            colour = STEEL[min(max(dither(band, x, y), 0), 4)]
            if t > 0.68 and x > SUB_STERN + 16:             # red lead below the waterline
                colour = KEEL if t < 0.86 else KEEL_DARK
            cv.put(x, y, colour)
        cv.put(x, math.ceil(top) - 1, RIM)
        cv.put(x, math.floor(bottom) + 1, RIM)
        if half >= SUB_R - 0.5 and x % 2 == 0:
            cv.put(x, math.ceil(top), STEEL[0])
    cv.line(SUB_BOW + 1, SUB_Y - 3, SUB_BOW + 1, SUB_Y + 3, RIM)
    for x in range(SUB_STERN + 30, SUB_BOW - 8, 19):        # plate seams and rivets
        half = hull_half(x)
        for y in range(int(SUB_Y - half) + 2, int(SUB_Y + half) - 1):
            cv.put(x, y, SEAM, 0.55)
    for x in range(SUB_STERN + 24, SUB_BOW - 6, 4):
        cv.put(x, SUB_Y - 7, STEEL[0], 0.5)
    cv.rect(72, SUB_Y - 12, 172, SUB_Y - 12, STEEL[2])      # deck casing
    cv.rect(72, SUB_Y - 13, 172, SUB_Y - 13, RIM)
    for x in range(76, 172, 6):                             # limber holes
        if not sail_l - 6 < x < sail_r + 6:
            cv.put(x, SUB_Y - 11, RIM)
    cv.rect(88, SUB_Y - 15, 94, SUB_Y - 14, STEEL[3])       # aft hatch
    cv.rect(154, SUB_Y - 15, 160, SUB_Y - 14, STEEL[3])     # fore hatch
    # lit portholes along the crew spaces
    for x in (86, 100, 114, 146, 160):
        cv.glow(x + 1, SUB_Y - 2, 7, PORT, 0.42)
        cv.rect(x - 1, SUB_Y - 4, x + 3, SUB_Y, RIM)
        cv.rect(x, SUB_Y - 3, x + 2, SUB_Y - 1, PORT)
        cv.put(x + 1, SUB_Y - 2, PORT_CORE)
        cv.put(x, SUB_Y - 3, PORT_CORE)
    # sonar dome on the bow, bow planes, searchlight
    for y in range(SUB_Y - 4, SUB_Y + 5):
        for x in range(SUB_BOW - 6, SUB_BOW + 1):
            if math.hypot(x - (SUB_BOW - 6), (y - SUB_Y) * 1.3) < 6 and hull_half(x) >= abs(y - SUB_Y):
                cv.put(x, y, (34, 72, 70) if (x + y) % 2 else (46, 104, 92))
    cv.rect(164, SUB_Y + 2, 174, SUB_Y + 3, STEEL[2])
    cv.line(164, SUB_Y + 4, 174, SUB_Y + 4, RIM)
    cv.rect(174, SUB_Y + 9, 177, SUB_Y + 10, STEEL[4])
    cv.put(BEAM_FROM[0], BEAM_FROM[1] + 1, PORT_CORE)
    cv.put(BEAM_FROM[0] + 1, BEAM_FROM[1] + 2, PORT_CORE)
    cv.glow(BEAM_FROM[0] + 1, BEAM_FROM[1] + 2, 6, BEAM, 0.6)
    # hull number
    for x, y in ((66, -3), (66, -2), (66, -1), (66, 0), (66, 1), (65, -2),
                 (69, -3), (70, -3), (71, -3), (71, -2), (70, -1), (71, 0), (71, 1), (70, 1), (69, 1)):
        cv.put(x, SUB_Y + y - 1, STEEL[0])
    # bubbles off the screw and the snorkel
    for i, (x, y) in enumerate(((40, 116), (35, 112), (37, 106), (30, 108), (32, 100), (26, 102),
                                (28, 94), (22, 95), (25, 87), (20, 82), (131, 84), (134, 79), (132, 73))):
        cv.put(x, y, BUBBLE, 0.8 - (i % 10) * 0.05)
        if i % 3 == 0:
            cv.put(x + 1, y, BUBBLE, 0.5)
            cv.put(x, y - 1, BUBBLE, 0.5)


def draw_sonar(cv):
    cx, cy = SUB_BOW - 3, SUB_Y
    for ring, radius in enumerate((14, 25, 36, 47)):
        strength = 0.9 - ring * 0.18
        for step in range(-radius * 2, radius * 2 + 1):
            angle = step / (radius * 2) * math.radians(62)
            x = round(cx + math.cos(angle) * radius)
            y = round(cy + math.sin(angle) * radius)
            if (step // 2) % 3 != 2:
                cv.put(x, y, SONAR, strength * (1 - abs(step) / (radius * 2.4)))


def draw_seabed(cv):
    def ridge(x):
        return SEABED + 3 * math.sin(x * 0.045 + 1) + 2 * math.sin(x * 0.13) + 1.5 * math.sin(x * 0.31 + 2)
    # the wreck: a small freighter down by the stern, half sunk in the silt
    wreck = WRECK
    for x in range(28, 110):
        deck = 196 - (x - 28) * 0.13
        for y in range(int(deck), int(ridge(x)) + 2):
            cv.put(x, y, wreck)
        cv.put(x, int(deck), WRECK_RIM)
        if x % 9 == 3:
            cv.put(x, int(deck) + 3, WATER[9])              # empty scuttles
    for x in range(110, 122):                               # raked bow
        deck = 185 + (x - 110) * 1.3
        for y in range(int(deck), int(ridge(x)) + 2):
            cv.put(x, y, wreck)
    cv.rect(46, 181, 62, 196, wreck)                        # deckhouse
    cv.rect(49, 177, 58, 181, wreck)
    cv.line(46, 181, 62, 181, WRECK_RIM)
    cv.line(49, 177, 58, 177, WRECK_RIM)
    for x in (49, 54, 59):
        cv.put(x, 185, WATER[9])
    cv.line(54, 176, 52, 166, wreck)                        # broken funnel and masts
    cv.line(55, 176, 53, 166, wreck)
    cv.line(56, 176, 54, 166, wreck)
    cv.line(84, 193, 80, 168, wreck)
    cv.line(80, 172, 96, 186, wreck)
    cv.line(100, 190, 99, 178, wreck)
    for x in range(W):
        top = ridge(x)
        for y in range(int(top), H):
            depth = y - top
            band = 0 if depth < 2 else 1 if depth < 7 + (x * 5 % 3) else 2
            cv.put(x, y, SILT[band])
    for x, tall in ((8, 7), (11, 10), (14, 6), (132, 8), (135, 12), (138, 7), (226, 9), (229, 13), (232, 8)):
        base = int(ridge(x))                                # weed, only in the upper silt
        for i in range(tall):
            cv.put(x + (1 if (i // 3) % 2 else 0), base - i, SILT[0])
    # the beam catches the bow of the wreck and the silt beside it
    for y in range(160, int(SEABED) + 12):
        for x in range(100, W):
            lit = beam(x, y)
            if lit > 0.05 and cv.px[y][x] in SILT:
                cv.put(x, y, WATER[8], min(0.75, lit * 2.2))


def deep_shade(keep_bright):
    """Sink a sprite into the water colour around it; the beam brings it back."""
    def shade(x, y, rgb):
        if keep_bright(rgb):
            return rgb
        lit = beam(x, y)
        own = 0.30 + 0.6 * min(1.0, lit * 2.2)
        water = WATER[min(int(water_band(x, y)) + 1, len(WATER) - 1)]
        dim = tuple(int(c * (0.55 + 0.45 * min(1.0, lit * 2.2))) for c in rgb)
        return mix(water, dim, own)
    return shade


def draw_life(cv):
    brute = dmi_frame(DMI_HUNTERS, 'trench_brute', direction=3, frame=1)
    leech = dmi_frame(DMI_HUNTERS, 'plate_leech', direction=2, frame=0)
    eyes = deep_shade(lambda c: c[0] > 230 and c[1] < 200 and c[2] < 110)
    teeth = deep_shade(lambda c: False)
    blit(cv, brute, 170, 140, eyes)
    blit(cv, leech, 104, 132, teeth)
    blit(cv, leech.transpose(Image.FLIP_LEFT_RIGHT), 2, 150, teeth, opacity=0.8)
    for n, (x, y, opacity) in enumerate(((14, 98, 0.95), (206, 86, 0.9), (150, 168, 0.7))):
        jelly = dmi_frame(DMI_LIFE, 'drift_jelly', frame=n * 3)
        blit(cv, jelly, x, y, opacity=opacity)


def build():
    cv = Canvas()
    draw_sky(cv)
    draw_water(cv)
    draw_pier(cv)
    draw_seabed(cv)
    draw_life(cv)
    draw_sonar(cv)
    draw_submarine(cv)
    draw_title(cv)
    small = cv.image().quantize(colors=PALETTE_SIZE, method=Image.MEDIANCUT, dither=Image.NONE)
    return small.resize((W * SCALE, H * SCALE), Image.NEAREST)


def main(argv):
    out, preview = OUT, None
    args = list(argv)
    while args:
        flag = args.pop(0)
        if flag == '--out':
            out = Path(args.pop(0))
        elif flag == '--preview':
            preview = Path(args.pop(0))
        else:
            raise SystemExit(__doc__)
    picture = build()
    out.parent.mkdir(parents=True, exist_ok=True)
    picture.save(out, optimize=True)
    print('wrote', out, picture.size, picture.mode)
    if preview:
        preview.parent.mkdir(parents=True, exist_ok=True)
        picture.resize((picture.width * 2, picture.height * 2), Image.NEAREST).save(preview, optimize=True)
        print('wrote', preview)


if __name__ == '__main__':
    main(sys.argv[1:])
