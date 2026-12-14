#!/usr/bin/env python3
"""Hand-placed 32px room heaters and air conditioners, icons/obj/room_climate.dmi.

Sixteen 32x32 states in the usual 3/4 view, lit from the upper left.

  electric_heater         (1 dir)  a 1920s-30s bar fire: a polished copper
                          trough reflector in a dark steel frame with a carry
                          handle and two small feet, two wire elements on
                          ceramic holders behind two guard bars. Cold.
  electric_heater_on      (1 dir, 3 frames, delay 2)  the elements glowing
                          orange-white and the copper round them lit warm.
  oil_radiator            (1 dir)  a cream oil-filled column radiator: seven
                          ribs on four castors, a control box with a knob and
                          a dark lamp at the right end.
  oil_radiator_on         (1 dir, 4 frames, delay 3)  the lamp amber and a
                          faint heat shimmer over the ribs.
  storage_heater          (4 dirs, S N E W)  a 1960s night storage heater: a
                          low wide beige steel cabinet, a slotted grille
                          across the top of the front, two dials and a lamp.
  storage_heater_charging (4 dirs)  the same with the lamp lit red-orange.
  storage_heater_on       (4 dirs, 4 frames, delay 3)  the grille slots warm
                          and a faint shimmer off the top, lamp dark.
  window_ac               (4 dirs)  a 1950s-60s window air conditioner: a
                          boxy grey-beige case, a front grille of horizontal
                          louvres and a dark panel with two cream knobs.
  window_ac_on            (4 dirs, 4 frames, delay 2)  pale cool wisps
                          leaving the louvres into the room, pilot lamp lit.
  split_indoor            (4 dirs)  a slim white wall unit of a split heat
                          pump, long and shallow, flap shut, LED dark.
  split_indoor_on         (4 dirs, 4 frames, delay 3)  the flap open, the LED
                          green and faint air wisps.
  split_outdoor           (1 dir)  the outdoor condenser: a light grey steel
                          box on two feet, a large round fan grille and a
                          louvred panel beside it.
  split_outdoor_on        (1 dir, 4 frames, delay 2)  the fan turning.
  room_thermostat         (4 dirs)  a small round dial thermostat, a cream
                          disc with a brass rim and a red needle.

The four-direction pieces are wall fixtures. dir is the way the piece faces
into the room and its back is on the opposite side: SOUTH shows the front
(back to a north wall), NORTH shows the top and back (back to a south wall),
EAST and WEST are side views. The game moves the piece flush to its wall by
the empty margin on its back side, so that margin is the same in every state
of a piece (checked below) and nothing an `_on` state adds reaches past it.
The split unit hangs near the ceiling, so it sits high in its tile.

Every pixel is placed by this script from the fixed palettes below (Pillow
only); no external or generated artwork. The cream is postwar_home.dmi's
air_conditioner, the white and dark outline are smart_home.dmi's
smart_heater, the brass, fire and lamp tones are hvac.dmi's, and the fan is
create_hvac.py's air handler fan, so the pieces sit beside the existing
furniture. Nothing is random, so a rerun writes the same bytes.

  python3 tests/sprites/create_room_climate.py                  write the sheet
  python3 tests/sprites/create_room_climate.py --check          verify the committed sheet
  python3 tests/sprites/create_room_climate.py --preview <png>  also write a labelled review sheet

Released under Civ13 AGPL-3.0.
"""
import sys
from pathlib import Path
from PIL import Image, ImageDraw, PngImagePlugin

sys.path.insert(0, str(Path(__file__).resolve().parent))
from create_hvac import FAN_RING, FAN_BLADES  # noqa: E402  the shared fan drawing

ROOT = Path(__file__).resolve().parents[2]
SHEET = ROOT / 'icons/obj/room_climate.dmi'

SIZE = 32
COLS = 16

# ramps run lightest first: 0 highlight, 1-2 lit, 3 body, 4-6 shade, 7 outline
CREAM = [(237, 224, 188), (223, 210, 176), (212, 200, 168), (197, 186, 156), (174, 164, 138),
         (131, 124, 104), (106, 100, 84), (82, 77, 65)]
WHITE = [(246, 246, 246), (231, 229, 229), (208, 208, 208), (194, 194, 194), (167, 167, 167),
         (129, 128, 126), (86, 86, 94), (46, 47, 53)]
GREIGE = [(214, 210, 196), (198, 194, 180), (180, 176, 163), (160, 156, 145), (134, 130, 122),
          (104, 101, 96), (76, 74, 72), (50, 49, 50)]
GREY = [(222, 226, 228), (204, 209, 212), (184, 190, 194), (164, 170, 175), (136, 142, 148),
        (104, 109, 116), (74, 78, 86), (46, 47, 53)]
STEEL = [(126, 130, 138), (98, 102, 110), (74, 78, 86), (56, 58, 66), (40, 41, 48), (27, 22, 31)]
COPPER = [(255, 226, 184), (246, 184, 124), (224, 142, 86), (194, 108, 62), (158, 82, 48),
          (116, 56, 38), (78, 38, 30)]
WIRE = [(176, 176, 178), (120, 120, 126)]
BRASS = [(251, 239, 151), (247, 187, 67), (150, 104, 40), (86, 58, 24)]
FIRE = [(255, 236, 150), (255, 186, 70), (250, 132, 34), (214, 84, 22), (150, 50, 18), (86, 34, 18)]
LAMP_OFF = [(120, 44, 36), (72, 28, 24)]
LAMP_ON = [(255, 240, 170), (255, 170, 50), (200, 96, 24)]
LAMP_RED = [(255, 210, 150), (250, 110, 40), (190, 50, 24)]
LED_OFF = (129, 128, 126)
LED_ON = (86, 190, 96)
NEEDLE = (170, 44, 32)
DARK = (18, 18, 20)
AIR = (226, 240, 250)
HEAT = (255, 232, 200)

DIRS = ('S', 'N', 'E', 'W')          # DMI order for a four-direction state


def new():
    return Image.new('RGBA', (SIZE, SIZE))


def put(im, x, y, c, a=255):
    if 0 <= x < SIZE and 0 <= y < SIZE:
        im.putpixel((x, y), tuple(c) + (a,))


def rect(im, x0, y0, x1, y1, c):
    for y in range(y0, y1 + 1):
        for x in range(x0, x1 + 1):
            put(im, x, y, c)


def box(im, x0, y0, x1, y1, c):
    rect(im, x0, y0, x1, y0, c)
    rect(im, x0, y1, x1, y1, c)
    rect(im, x0, y0, x0, y1, c)
    rect(im, x1, y0, x1, y1, c)


def stamp(im, x, y, rows, colours):
    for dy, row in enumerate(rows):
        for dx, ch in enumerate(row):
            if ch in colours:
                put(im, x + dx, y + dy, colours[ch])


def mix(a, b, t):
    return tuple(int(round(a[i] + (b[i] - a[i]) * t)) for i in range(3))


def warm(im, x, y, c, t):
    """Tint a pixel that is already drawn toward c."""
    p = im.getpixel((x, y))
    if p[3]:
        put(im, x, y, mix(p[:3], c, t))


def mirror(im):
    return im.transpose(Image.FLIP_LEFT_RIGHT)


def cabinet(im, x0, y0, x1, y1, r, top):
    """A box seen from the front and a little above: an outlined case with a
    lit top face `top` rows deep, a dark lip under it and a front face."""
    box(im, x0, y0, x1, y1, r[7])
    rect(im, x0 + 1, y0 + 1, x1 - 1, y0 + top, r[1])
    rect(im, x0 + 1, y0 + 1, x1 - 1, y0 + 1, r[0])
    rect(im, x0 + 1, y0 + top + 1, x1 - 1, y0 + top + 1, r[5])
    rect(im, x0 + 1, y0 + top + 2, x1 - 1, y1 - 1, r[3])
    rect(im, x0 + 1, y0 + top + 2, x0 + 1, y1 - 1, r[1])
    rect(im, x1 - 1, y0 + top + 2, x1 - 1, y1 - 1, r[5])
    rect(im, x0 + 2, y1 - 1, x1 - 1, y1 - 1, r[5])


WISP_ALPHA = (56, 110, 132, 92, 48)
WISP_SWAY = (0, 0, 1, 1, 0)


def air(im, d, edge, lo, hi, frame, length, colour=AIR, strength=1.0):
    """Thin wisps leaving the face at `edge` toward d, spread over lo..hi
    along it. They move two pixels a frame and repeat every eight, so four
    frames close the loop."""
    for i, pos in enumerate(range(lo + 1, hi, 4)):
        phase = (i * 3) % 8
        for dist in range(length):
            k = (dist - 2 * frame + phase) % 8
            if k >= len(WISP_ALPHA):
                continue
            a = int(WISP_ALPHA[k] * strength * (1.0 - dist / float(length + 1)))
            if a < 14:
                continue
            s = pos + WISP_SWAY[k]
            if d == 'S':
                put(im, s, edge + 1 + dist, colour, a)
            elif d == 'N':
                put(im, s, edge - 1 - dist, colour, a)
            elif d == 'E':
                put(im, edge + 1 + dist, s, colour, a)
            else:
                put(im, edge - 1 - dist, s, colour, a)


# ----------------------------------------------------------- electric heater

# the copper trough, top row to bottom row: bright where it faces an element
REFLECTOR = (5, 4, 3, 'bar', 1, 2, 3, 3, 2, 1, 'bar', 2, 3, 5)


def electric_heater(frame=None):
    """frame None is cold; 0..2 are the glow."""
    im = new()
    # carry handle
    rect(im, 13, 3, 18, 3, STEEL[5])
    rect(im, 13, 4, 18, 4, STEEL[1])
    for x in (12, 19):
        rect(im, x, 4, x, 5, STEEL[5])
    # the steel frame
    box(im, 6, 6, 25, 27, STEEL[5])
    rect(im, 7, 7, 24, 26, STEEL[2])
    rect(im, 7, 7, 24, 7, STEEL[0])
    rect(im, 7, 8, 7, 26, STEEL[1])
    rect(im, 24, 8, 24, 26, STEEL[3])
    rect(im, 8, 26, 24, 26, STEEL[4])
    # the reflector
    box(im, 8, 9, 23, 24, STEEL[5])
    for i, tone in enumerate(REFLECTOR):
        y = 10 + i
        base = 2 if tone == 'bar' else tone
        for x in range(9, 23):
            t = base
            if x == 9:
                t = min(base + 2, 6)
            elif x >= 21:
                t = min(base + 1, 6)
            elif x in (11, 12) and base <= 3:
                t = max(base - 1, 0)           # the polished streak
            put(im, x, y, COPPER[t])
    for x, y in ((9, 10), (22, 10), (9, 23), (22, 23)):
        put(im, x, y, COPPER[6])
    # the two elements on their ceramic holders
    for y in (13, 20):
        for x in range(11, 21):
            put(im, x, y, WIRE[x % 2])
        for x in (10, 21):
            put(im, x, y - 1, CREAM[0])
            put(im, x, y, CREAM[2])
            put(im, x, y + 1, CREAM[5])
    if frame is not None:
        for y in (13, 20):
            for x in range(11, 21):
                put(im, x, y, FIRE[0] if (x + frame) % 3 else FIRE[1])
            near = (0.62, 0.5, 0.56)[frame]
            for x in range(11, 21):
                warm(im, x, y - 1, FIRE[2], near)
                warm(im, x, y + 1, FIRE[2], near)
                warm(im, x, y - 2, FIRE[2], near * 0.45)
                warm(im, x, y + 2, FIRE[2], near * 0.45)
            for x in (10, 21):
                warm(im, x, y, FIRE[1], 0.5)
    # guard bars in front of the elements
    for x in (14, 18):
        rect(im, x, 10, x, 23, STEEL[4])
        put(im, x, 10, STEEL[2])
    # feet
    for x in (6, 22):
        rect(im, x + 1, 28, x + 2, 29, STEEL[3])
        rect(im, x - 1, 30, x + 4, 30, STEEL[5])
        put(im, x, 30, STEEL[2])
    return im


# -------------------------------------------------------------- oil radiator

def oil_radiator(frame=None):
    """frame None is off; 0..3 are the shimmer with the lamp lit."""
    im = new()
    rect(im, 2, 7, 2, 26, CREAM[7])
    rect(im, 2, 27, 24, 27, CREAM[7])
    for n in range(7):
        x = 3 + n * 3
        rect(im, x, 6, x + 1, 6, CREAM[7])     # the rounded top of the rib
        rect(im, x, 7, x, 26, CREAM[0])
        rect(im, x + 1, 7, x + 1, 26, CREAM[2])
        rect(im, x + 2, 7, x + 2, 26, CREAM[6])
        put(im, x + 1, 7, CREAM[1])
        put(im, x, 26, CREAM[4])
        put(im, x + 1, 26, CREAM[5])
        for y in (9, 24):                      # the header tubes joining the ribs
            put(im, x + 2, y, CREAM[4])
            put(im, x + 2, y + 1, CREAM[5])
    # the control box
    box(im, 24, 9, 29, 25, CREAM[7])
    rect(im, 25, 10, 28, 24, CREAM[3])
    rect(im, 25, 10, 28, 10, CREAM[0])
    rect(im, 25, 11, 25, 24, CREAM[1])
    rect(im, 28, 11, 28, 24, CREAM[5])
    rect(im, 26, 24, 28, 24, CREAM[5])
    rect(im, 26, 13, 27, 14, STEEL[4])         # the knob
    put(im, 26, 13, STEEL[0])
    put(im, 27, 12, CREAM[6])                  # its mark
    lamp = LAMP_OFF if frame is None else LAMP_ON
    rect(im, 26, 18, 27, 19, lamp[1])
    put(im, 26, 18, lamp[0])
    rect(im, 26, 22, 27, 22, CREAM[6])         # a vent slot
    # castors: the far pair first, then the near pair
    for x in (9, 26):
        rect(im, x, 28, x + 1, 28, STEEL[4])
    for x in (4, 21):
        rect(im, x, 28, x + 1, 28, STEEL[2])
        rect(im, x, 29, x + 1, 30, STEEL[5])
        put(im, x, 29, STEEL[1])
    if frame is not None:
        air(im, 'N', 6, 2, 23, frame, 5, HEAT, 0.8)
    return im


# ------------------------------------------------------------ storage heater

def storage_lamp(mode):
    return LAMP_RED if mode == 'charging' else LAMP_OFF


def storage_heater(d, mode=None, frame=0):
    """mode None is idle, 'charging' lights the lamp, 'on' gives out heat."""
    if d == 'W':
        return mirror(storage_heater('E', mode, frame))
    im = new()
    lamp = storage_lamp(mode)
    hot = (FIRE[4], FIRE[3], FIRE[4], FIRE[3])[frame] if mode == 'on' else None
    if d == 'S':
        cabinet(im, 2, 11, 29, 29, CREAM, 4)
        for x in range(4, 28):                 # the grille across the top of the front
            slot = x % 2 == 0
            rect(im, x, 18, x, 20, (hot or CREAM[6]) if slot else CREAM[1])
        rect(im, 4, 21, 27, 21, CREAM[4])
        rect(im, 15, 23, 15, 26, CREAM[4])     # the seam between the two panels
        rect(im, 16, 23, 16, 26, CREAM[2])
        for x in (20, 24):                     # two dials
            rect(im, x, 23, x + 1, 24, STEEL[4])
            put(im, x, 23, STEEL[0])
        rect(im, 5, 23, 6, 24, lamp[1])
        put(im, 5, 23, lamp[0])
        rect(im, 3, 27, 28, 27, CREAM[5])      # the recessed plinth
        rect(im, 3, 28, 28, 28, CREAM[6])
        if mode == 'on':                       # warm air lying on the top face
            for x in range(4, 28):
                if (x + 2 * frame) % 8 in (0, 1, 2):
                    warm(im, x, 15, HEAT, 0.7)
                    warm(im, x + 1, 14, HEAT, 0.45)
                if (x + 2 * frame) % 8 == 5:
                    warm(im, x, 13, HEAT, 0.5)
    elif d == 'N':
        cabinet(im, 2, 12, 29, 30, CREAM, 5)
        for x in range(4, 28):                 # the grille at the far, front edge
            if x % 2 == 0:
                put(im, x, 14, hot or CREAM[5])
        rect(im, 3, 19, 28, 29, CREAM[4])      # the plain back sheet, in shade
        rect(im, 3, 19, 3, 29, CREAM[3])
        rect(im, 28, 19, 28, 29, CREAM[5])
        rect(im, 3, 29, 28, 29, CREAM[6])
        for x, y in ((5, 21), (26, 21), (5, 27), (26, 27)):
            put(im, x, y, CREAM[6])            # fixing screws
        rect(im, 12, 23, 19, 25, CREAM[5])     # the terminal cover
        rect(im, 12, 23, 19, 23, CREAM[3])
        if mode == 'charging':                 # the lamp's light over the front edge
            put(im, 25, 12, lamp[2])
            put(im, 26, 12, lamp[1])
            put(im, 25, 13, lamp[0])
            put(im, 26, 13, lamp[1])
        if mode == 'on':
            air(im, 'N', 12, 3, 28, frame, 5, HEAT, 0.8)
    else:                                      # E: a side view, front to the right
        box(im, 9, 2, 20, 30, CREAM[7])
        rect(im, 10, 3, 19, 22, CREAM[1])      # the long top face
        rect(im, 10, 3, 19, 3, CREAM[0])
        rect(im, 10, 4, 10, 22, CREAM[0])
        rect(im, 17, 4, 17, 21, CREAM[4])      # the grille along the front edge
        for y in range(4, 22):
            put(im, 18, y, (hot or CREAM[6]) if y % 2 == 0 else CREAM[2])
        rect(im, 19, 4, 19, 22, CREAM[3])
        rect(im, 10, 23, 19, 23, CREAM[5])     # the lip, then the end panel
        rect(im, 10, 24, 19, 29, CREAM[3])
        rect(im, 10, 24, 10, 29, CREAM[1])
        rect(im, 19, 24, 19, 29, CREAM[5])
        rect(im, 10, 28, 19, 28, CREAM[5])
        rect(im, 10, 29, 19, 29, CREAM[6])
        for y in (9, 13):                      # the dials, side on
            rect(im, 21, y, 21, y + 1, STEEL[4])
            put(im, 21, y, STEEL[1])
        put(im, 21, 19, lamp[1])
        if mode == 'charging':
            put(im, 22, 19, lamp[0])
        if mode == 'on':
            for y in range(4, 22):
                if (y - 2 * frame) % 8 in (0, 1):
                    warm(im, 16, y, HEAT, 0.6)
                    warm(im, 15, y - 1 if y > 4 else y, HEAT, 0.4)
            air(im, 'E', 21, 3, 21, frame, 4, HEAT, 0.7)
    return im


# ----------------------------------------------------- window air conditioner

def window_ac(d, frame=None):
    """frame None is off; 0..3 blow cool air into the room."""
    if d == 'W':
        return mirror(window_ac('E', frame))
    im = new()
    pilot = LAMP_OFF[0] if frame is None else LAMP_ON[1]
    if d == 'S':
        cabinet(im, 4, 9, 27, 27, GREIGE, 3)
        rect(im, 5, 14, 26, 14, GREIGE[0])     # a bright trim under the lid
        box(im, 6, 15, 19, 25, GREIGE[6])
        for y in range(16, 25):                # the louvres
            rect(im, 7, y, 18, y, GREIGE[0] if y % 2 == 0 else GREIGE[7])
            if y % 2 == 0:
                put(im, 18, y, GREIGE[3])
        box(im, 21, 15, 25, 25, GREIGE[6])     # the control panel
        rect(im, 22, 16, 24, 24, STEEL[3])
        for y in (17, 21):
            rect(im, 22, y, 23, y + 1, CREAM[1])
            put(im, 23, y + 1, CREAM[5])
            put(im, 22, y, CREAM[0])
        put(im, 24, 24, pilot)
        put(im, 24, 16, BRASS[1])              # the maker's badge
        if frame is not None:
            air(im, 'S', 27, 5, 20, frame, 4, AIR, 1.3)
    elif d == 'N':
        cabinet(im, 4, 12, 27, 30, GREIGE, 3)
        rect(im, 5, 17, 26, 29, GREIGE[4])     # the back, in shade
        rect(im, 5, 17, 5, 29, GREIGE[3])
        rect(im, 26, 17, 26, 29, GREIGE[5])
        box(im, 7, 18, 24, 28, GREIGE[6])      # the condenser fins
        for x in range(8, 24):
            rect(im, x, 19, x, 27, STEEL[1] if x % 2 == 0 else STEEL[4])
        rect(im, 8, 19, 23, 19, STEEL[4])
        put(im, 25, 31, STEEL[4])              # the drip spout
        if frame is not None:
            air(im, 'N', 12, 5, 26, frame, 5, AIR, 1.3)
    else:                                      # E: a side view, louvres to the right
        cabinet(im, 8, 9, 23, 27, GREIGE, 3)
        rect(im, 9, 14, 22, 14, GREIGE[0])
        for y in (17, 19, 21, 23):             # side vent slots
            rect(im, 11, y, 17, y, GREIGE[6])
            rect(im, 11, y + 1, 17, y + 1, GREIGE[1])
        rect(im, 20, 15, 20, 25, GREIGE[5])    # the front frame, edge on
        for y in range(15, 26):
            rect(im, 21, y, 22, y, GREIGE[0] if y % 2 == 0 else GREIGE[7])
        if frame is not None:
            air(im, 'E', 23, 13, 26, frame, 6, AIR, 1.3)
    return im


# ---------------------------------------------------------- split heat pump

SPLIT_FRONT = ('.oooooooooooooooooooooooooo.',
               'oaaaaaaaaaaaaaaaaaaaaaaaaaao',
               'oaaaaaaaaaaaaaaaaaaaaaaaaabo',
               'obbbbbbbbbbbbbbbbbbbbbbbbbco',
               'obbbbbbbbbbbbbbbbbbbbbbbbbco',
               'obbbbbbbbbbbbbbbbbbbbbbbbbco',
               'obbbbbbbbbbbbbbbbbbbbbbLbbco',
               'occccccccccccccccccccccccceo',
               'osffffffffffffffffffffffffso',
               '.oddddddddddddddddddddddddo.',
               '..oooooooooooooooooooooooo..')


def split_indoor(d, frame=None):
    """frame None is off; 0..3 are running with the flap open."""
    if d == 'W':
        return mirror(split_indoor('E', frame))
    im = new()
    led = LED_OFF if frame is None else LED_ON
    w = WHITE
    if d == 'S':
        tones = {'o': w[7], 'a': w[0], 'b': w[1], 'c': w[2], 'd': w[4], 'e': w[4],
                 's': w[5], 'f': w[3], 'L': led}
        if frame is not None:                  # the flap swung open over a dark slot
            tones['f'] = DARK
            tones['s'] = w[6]
            tones['d'] = w[2]
        stamp(im, 2, 3, SPLIT_FRONT, tones)
        if frame is not None:
            for x in range(6, 27, 5):          # the guide vanes in the slot
                put(im, x, 11, w[6])
            air(im, 'S', 13, 3, 28, frame, 7, AIR, 1.2)
    elif d == 'N':
        box(im, 2, 20, 29, 29, w[7])
        for x, y in ((2, 20), (29, 20), (2, 29), (29, 29)):
            put(im, x, y, (0, 0, 0), 0)
        put(im, 3, 21, w[7])
        put(im, 28, 21, w[7])
        rect(im, 4, 21, 27, 21, w[0])          # the top of the case
        rect(im, 3, 22, 28, 24, w[1])
        rect(im, 3, 22, 28, 22, w[0])
        for x in range(6, 26, 2):              # the intake slots in the top
            put(im, x, 23, w[5])
        rect(im, 3, 25, 28, 25, w[5])
        rect(im, 3, 26, 28, 28, w[4])          # the back plate, in shade
        rect(im, 3, 28, 28, 28, w[5])
        for x in (8, 22):                      # the hanging bracket
            rect(im, x, 26, x + 1, 27, STEEL[2])
        if frame is not None:
            for x in range(4, 28):
                put(im, x, 21, w[2] if x % 5 else w[6])   # the open flap beyond the top
            air(im, 'N', 20, 3, 28, frame, 7, AIR, 1.2)
    else:                                      # E: along a west wall, front to the right
        box(im, 2, 2, 9, 26, w[7])
        for x, y in ((2, 2), (9, 2), (2, 26), (9, 26)):
            put(im, x, y, (0, 0, 0), 0)
        rect(im, 3, 3, 8, 19, w[1])            # the long top
        rect(im, 3, 3, 8, 3, w[0])
        rect(im, 3, 4, 3, 19, w[0])
        for y in range(5, 19, 2):
            put(im, 5, y, w[5])                # intake slots
        rect(im, 7, 4, 7, 19, w[2])            # the curve down to the front
        rect(im, 8, 4, 8, 19, w[3] if frame is None else DARK)
        rect(im, 3, 20, 8, 20, w[5])
        rect(im, 3, 21, 8, 25, w[2])           # the end cap
        rect(im, 3, 21, 3, 25, w[1])
        rect(im, 8, 21, 8, 25, w[4])
        rect(im, 4, 25, 8, 25, w[4])
        put(im, 3, 25, w[7])
        put(im, 8, 25, w[7])
        put(im, 7, 22, led)
        if frame is not None:
            for y in range(6, 19, 5):
                put(im, 8, y, w[6])
            air(im, 'E', 9, 3, 20, frame, 7, AIR, 1.2)
    return im


def split_outdoor(frame=None):
    """frame None is stopped; 0..3 turn the fan."""
    im = new()
    g = GREY
    cabinet(im, 3, 5, 28, 28, g, 3)
    rect(im, 4, 10, 27, 10, g[1])
    # the round fan grille
    stamp(im, 5, 12, FAN_RING, {'o': g[7], 'r': g[0]})
    for y in range(13, 25):
        for x in range(6, 18):
            if FAN_RING[y - 12][x - 5] == '.':
                put(im, x, y, DARK)
    tone = {'B': STEEL[0], 'b': STEEL[2], 'h': g[1]} if frame is not None else \
        {'B': STEEL[1], 'b': STEEL[3], 'h': g[4]}
    stamp(im, 7, 14, FAN_BLADES[frame or 0], tone)
    for i in range(12):                        # the wire guard over the fan
        if i % 2 == 0:
            put(im, 6 + i, 18, g[2])
            put(im, 12, 13 + i, g[2])
    rect(im, 11, 18, 12, 19, g[0])
    put(im, 12, 19, g[5])
    # the louvred panel beside it
    box(im, 20, 12, 26, 25, g[6])
    for y in range(13, 25):
        rect(im, 21, y, 25, y, (g[0], g[4], g[7])[(y - 13) % 3])
    put(im, 21, 27, BRASS[1])                  # the rating plate
    put(im, 22, 27, BRASS[2])
    # two feet
    for x in (5, 23):
        rect(im, x, 29, x + 3, 29, STEEL[3])
        rect(im, x - 1, 30, x + 4, 30, STEEL[5])
    return im


# ---------------------------------------------------------------- thermostat

DIAL = ('...oooo...',
        '.ooRRRRoo.',
        '.oRccccro.',
        'oRccccnnro',
        'oRcccnccro',
        'oRccpcccro',
        'oRcccccdro',
        '.orcccddo.',
        '.oorrrroo.',
        '...oooo...')

DIAL_BACK = ('..oooooo..',
             '.oRRRRRRo.',
             'oRrrrrrrro',
             'okkkkkkkko',
             '.oooooooo.')

DIAL_SIDE = ('.oo.',
             'oRco',
             'oRco',
             'oRcco',
             'oRnco',
             'oRpco',
             'oRcco',
             'orco',
             'ordo',
             '.oo.')


def room_thermostat(d):
    im = new()
    tones = {'o': BRASS[3], 'R': BRASS[0], 'r': BRASS[1], 'k': BRASS[2], 'c': CREAM[0],
             'd': CREAM[4], 'n': NEEDLE, 'p': STEEL[5]}
    if d == 'S':
        stamp(im, 11, 8, DIAL, tones)
    elif d == 'N':
        stamp(im, 11, 24, DIAL_BACK, tones)
    else:
        stamp(im, 2, 9, DIAL_SIDE, tones)
        if d == 'W':
            im = mirror(im)
    return im


# --------------------------------------------------------------------- sheet

def four(draw, *args):
    return [draw(d, *args) for d in DIRS]


def four_frames(draw, frames, *args):
    return [draw(d, *(args + (f,))) for f in range(frames) for d in DIRS]


def all_states():
    """(name, dirs, frames, delay, images); images run frame by frame, each
    frame holding its directions in DMI order."""
    return [
        ('electric_heater', 1, 1, None, [electric_heater()]),
        ('electric_heater_on', 1, 3, 2, [electric_heater(f) for f in range(3)]),
        ('oil_radiator', 1, 1, None, [oil_radiator()]),
        ('oil_radiator_on', 1, 4, 3, [oil_radiator(f) for f in range(4)]),
        ('storage_heater', 4, 1, None, four(storage_heater)),
        ('storage_heater_charging', 4, 1, None, four(storage_heater, 'charging')),
        ('storage_heater_on', 4, 4, 3, four_frames(storage_heater, 4, 'on')),
        ('window_ac', 4, 1, None, four(window_ac)),
        ('window_ac_on', 4, 4, 2, four_frames(window_ac, 4)),
        ('split_indoor', 4, 1, None, four(split_indoor)),
        ('split_indoor_on', 4, 4, 3, four_frames(split_indoor, 4)),
        ('split_outdoor', 1, 1, None, [split_outdoor()]),
        ('split_outdoor_on', 1, 4, 2, [split_outdoor(f) for f in range(4)]),
        ('room_thermostat', 4, 1, None, four(room_thermostat)),
    ]


# base state of each wall fixture and the states that share its wall margin
WALL_FIXTURES = {
    'storage_heater': ('storage_heater', 'storage_heater_charging', 'storage_heater_on'),
    'window_ac': ('window_ac', 'window_ac_on'),
    'split_indoor': ('split_indoor', 'split_indoor_on'),
    'room_thermostat': ('room_thermostat',),
}
FLOOR_STANDING = ('electric_heater', 'electric_heater_on', 'oil_radiator', 'oil_radiator_on',
                  'split_outdoor', 'split_outdoor_on')


def wall_margin(im, d):
    """Empty pixels between the drawing and the wall behind a fixture facing d."""
    x0, y0, x1, y1 = im.getchannel('A').getbbox()
    return {'S': y0, 'N': SIZE - y1, 'E': x0, 'W': SIZE - x1}[d]


def build(states):
    cells = [im for state in states for im in state[4]]
    rows = (len(cells) + COLS - 1) // COLS
    sheet = Image.new('RGBA', (COLS * SIZE, rows * SIZE))
    for i, im in enumerate(cells):
        sheet.paste(im, ((i % COLS) * SIZE, (i // COLS) * SIZE))
    text = '# BEGIN DMI\nversion = 4.0\n\twidth = %d\n\theight = %d\n' % (SIZE, SIZE)
    for name, dirs, frames, delay, _ in states:
        text += 'state = "%s"\n\tdirs = %d\n\tframes = %d\n' % (name, dirs, frames)
        if delay:
            text += '\tdelay = %s\n' % ','.join([str(delay)] * frames)
    text += '# END DMI\n'
    return sheet, text


def write_dmi(path, sheet, text):
    meta = PngImagePlugin.PngInfo()
    meta.add_text('Description', text, zip=True)
    sheet.save(path, format='PNG', pnginfo=meta, optimize=True)


def same(path, sheet, text):
    path = Path(path)
    if not path.exists():
        return False
    old = Image.open(path)
    return old.info.get('Description') == text and old.convert('RGBA').tobytes() == sheet.tobytes()


def check_drawing(states):
    problems = []
    seen = {}
    by_name = {}
    for name, dirs, frames, delay, images in states:
        by_name[name] = (dirs, images)
        if len(images) != dirs * frames:
            problems.append('%s: %d images for %d dirs x %d frames' % (name, len(images), dirs, frames))
        if (frames > 1) != bool(delay):
            problems.append('%s: delay does not match its frame count' % name)
        for n, im in enumerate(images):
            label = '%s[%d]' % (name, n)
            if not im.getchannel('A').getbbox():
                problems.append('%s: is empty' % label)
                continue
            if not name.endswith('_on') and set(im.getchannel('A').tobytes()) - {0, 255}:
                problems.append('%s: has half transparent pixels' % label)
            if name in FLOOR_STANDING and im.getchannel('A').getbbox()[3] < 31:
                problems.append('%s: does not stand on the floor' % label)
            raw = im.tobytes()
            if raw in seen:
                problems.append('%s: identical to %s' % (label, seen[raw]))
            seen[raw] = label
    for base, members in WALL_FIXTURES.items():
        for i, d in enumerate(DIRS):
            want = wall_margin(by_name[base][1][i], d)
            for name in members:
                dirs, images = by_name[name]
                for n in range(i, len(images), dirs):
                    if wall_margin(images[n], d) != want:
                        problems.append('%s[%d]: wall margin differs from %s %s' % (name, n, base, d))
    return problems


# ------------------------------------------------------------------- preview

FLOOR = ((150, 112, 74), (124, 90, 58))
WALL = ((124, 120, 112), (112, 108, 100), (88, 84, 78))


def ground(w, h, is_wall=lambda tx, ty: False):
    """w x h tiles of plank floor; is_wall picks the stone wall tiles."""
    im = Image.new('RGBA', (w * SIZE, h * SIZE))
    px = im.load()
    for y in range(h * SIZE):
        for x in range(w * SIZE):
            if is_wall(x // SIZE, y // SIZE):
                c = WALL[(x // 8 + y // 6) % 2]
                if y % 6 == 0 or (x + (y // 6) * 4) % 8 == 0:
                    c = WALL[2]
            else:
                c = FLOOR[1] if x % 8 == 0 else FLOOR[0]
            px[x, y] = c + (255,)
    return im


def room(dirs, images, frame=0):
    """A 3x3 room inside a ring of wall with the fixture hung on each wall,
    moved flush by its wall margin the way the game places it."""
    im = ground(5, 5, lambda tx, ty: tx in (0, 4) or ty in (0, 4))
    spots = {'S': (2, 1, 0, -1), 'N': (2, 3, 0, 1), 'E': (1, 2, -1, 0), 'W': (3, 2, 1, 0)}
    for i, d in enumerate(DIRS):
        tx, ty, sx, sy = spots[d]
        cell = images[frame * dirs + i]
        m = wall_margin(images[i], d)
        im.alpha_composite(cell, (tx * SIZE + sx * m, ty * SIZE + sy * m))
    return im.convert('RGB')


def preview(path, states):
    """Every state, direction and frame at 4x on plank floor with its name,
    then each wall fixture hung on the four walls of a small room at 3x."""
    path = Path(path)
    path.parent.mkdir(parents=True, exist_ok=True)
    big, gap, label, pad = 4, 6, 14, 10
    cell = SIZE * big
    lines = []
    for name, dirs, frames, delay, images in states:
        note = '%d dir%s' % (dirs, 's S N E W' if dirs > 1 else '')
        if frames > 1:
            note += ', %d frames, delay %s' % (frames, ','.join([str(delay)] * frames))
        panels = []
        for n, im in enumerate(images):
            tile = ground(1, 1)
            tile.alpha_composite(im)
            tag = DIRS[n % dirs] if dirs > 1 else ''
            if frames > 1:
                tag = (tag + ' f%d' % (n // dirs + 1)).strip()
            panels.append((tile.convert('RGB'), tag))
        lines.append(('%s  (%s)' % (name, note), panels))
    by_name = {name: (dirs, images) for name, dirs, _, _, images in states}
    rooms = [(name, room(*by_name[name], frame=1 if name.endswith('_on') else 0))
             for name in ('storage_heater', 'storage_heater_charging', 'storage_heater_on',
                          'window_ac_on', 'split_indoor_on', 'room_thermostat')]
    room_big = 3
    room_px = 5 * SIZE * room_big
    per_row = 16
    height = pad
    for _, panels in lines:
        height += label + ((len(panels) + per_row - 1) // per_row) * (cell + label + 2) + pad
    width = max(pad * 2 + per_row * (cell + gap), pad + 3 * (room_px + pad))
    rooms_y = height
    height += label + 2 * (room_px + label + pad)
    sheet = Image.new('RGB', (width, height), (40, 40, 44))
    draw = ImageDraw.Draw(sheet)
    y = pad
    for text, panels in lines:
        draw.text((pad, y), text, fill=(236, 236, 236))
        y += label
        for n, (tile, tag) in enumerate(panels):
            x = pad + (n % per_row) * (cell + gap)
            yy = y + (n // per_row) * (cell + label + 2)
            sheet.paste(tile.resize((cell, cell), Image.NEAREST), (x, yy))
            draw.text((x + 2, yy + cell + 1), tag, fill=(170, 170, 176))
        y += ((len(panels) + per_row - 1) // per_row) * (cell + label + 2) + pad
    draw.text((pad, rooms_y), 'hung flush on the four walls of a room (3x): the piece on the north wall '
              'faces S, south wall N, west wall E, east wall W', fill=(236, 236, 236))
    for n, (name, im) in enumerate(rooms):
        x = pad + (n % 3) * (room_px + pad)
        yy = rooms_y + label + (n // 3) * (room_px + label + pad)
        sheet.paste(im.resize((room_px, room_px), Image.NEAREST), (x, yy))
        draw.text((x + 2, yy + room_px + 1), name, fill=(170, 170, 176))
    sheet.save(path)


def main(argv):
    states = all_states()
    problems = check_drawing(states)
    sheet, text = build(states)
    if '--check' in argv:
        if not same(SHEET, sheet, text):
            problems.append('%s does not match this script' % SHEET.relative_to(ROOT))
        for line in problems:
            print('FAIL', line)
        print('room_climate: %d states, %d problems' % (len(states), len(problems)))
        return 1 if problems else 0
    for line in problems:
        print('FAIL', line)
    if problems:
        return 1
    write_dmi(SHEET, sheet, text)
    print('wrote %s (%d states)' % (SHEET.relative_to(ROOT), len(states)))
    if '--preview' in argv:
        out = argv[argv.index('--preview') + 1]
        preview(out, states)
        print('wrote %s' % out)
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
