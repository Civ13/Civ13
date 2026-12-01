"""Original scripted 32px art for the mid/late 20th-century hospital machines.

Every pixel comes from the fixed palette and the rectangles and points placed
in this file; there is no external, traced or generated artwork. The cream
enamel case, steel roll stand and outline weight follow
create_patient_monitor.py so the machines sit beside the bedside monitor, the
IV drip and the roller bed. Released under Civ13's AGPL-3.0 licence. Run with
Pillow from the repository root:

    python3 tests/sprites/create_late_medicine.py [--out FILE.dmi] [--check] [--preview sheet.png]

It writes icons/obj/late_medicine.dmi (32x32). Machines have dirs = 4 in
BYOND order SOUTH, NORTH, EAST, WEST; animated states store every direction of
frame 1, then every direction of frame 2, and so on.

- xray_machine / xray_machine_on (4 dirs, 1 frame): a floor column with a
  control box and a cantilever arm carrying the tube head and collimator. The
  arm reaches to the machine's left, so it points right when facing south,
  left when facing north, away when facing east and toward the viewer when
  facing west. "_on" lights the meter and exposure lamp and adds a faint
  translucent glow under the collimator.
- xray_film (1 dir, 1 frame): a developed chest film, ribs and spine pale on
  dark blue-black.
- ventilator / ventilator_on (4 dirs; 1 frame / 4 frames, delay 3): a cream
  cabinet on a wheeled roll stand with a black bellows in a clear cylinder, a
  humidifier jar and two corrugated patient hoses. "_on" lights the lamp and
  the bellows rises and falls.
- dialysis_machine / dialysis_machine_on (4 dirs; 1 frame / 4 frames, delay
  2): a tall cabinet on casters with a signal lamp on top, a screen, a roller
  pump, a dialyser cartridge and two blood lines. "_on" turns the pump rotor,
  fills the lines and dialyser red and lights the screen and signal lamp.
- chemo_pump / chemo_pump_on (4 dirs, 1 frame): an infusion pump clamped to a
  wheeled pole under an amber (light-protected) infusion bag. "_on" lights
  the display and the status lamp on top of the pump.

--check verifies the sheet at --out against this script, --preview writes a
labelled review sheet of every direction and frame. To change the look, edit
this script and rerun it; do not hand-edit the DMI.
"""
import argparse
import sys
from pathlib import Path

from PIL import Image, ImageDraw, PngImagePlugin

S = 32
DMI = 'icons/obj/late_medicine.dmi'
DIRS = ('SOUTH', 'NORTH', 'EAST', 'WEST')

PAL = {
    'outline': '#23262a',
    # cream enamel, steel and casters: the patient monitor's palette
    'c_hi': '#f1eee0', 'c_front': '#d3d0c0', 'c_shade': '#a9a696', 'c_dark': '#7f7d70',
    'bezel': '#34383c', 'bezel_hi': '#565c61',
    'scr': '#0b1410', 'scr_glint': '#1c2a24', 'scr_lit': '#0d1f16',
    'ecg': '#4dff5a', 'resp': '#45d7ee',
    'lamp_off': '#4a4f48', 'lamp_green': '#4dff5a', 'lamp_green_hi': '#c8ffcc',
    'lamp_amber': '#ffb52e', 'lamp_amber_off': '#6a4a1c',
    'knob': '#2c2f33', 'knob_hi': '#6f757b',
    'btn': '#5d7f9a', 'btn2': '#b9853a', 'btn_red': '#b33a30',
    'steel': '#a7abaf', 'steel_hi': '#d6d9db', 'steel_dk': '#6b6f73',
    'wheel': '#1c1d20', 'wheel_hi': '#4c4f55',
    'cable': '#4a4640',
    # x-ray
    'lens': '#1a1d21', 'beam': '#fff3a8', 'meter': '#e9e2c0', 'meter_lit': '#fff6c4', 'needle': '#b33a30',
    'film_edge': '#080c12', 'film': '#17222f', 'film_lit': '#24364a', 'film_hi': '#3d566e',
    'bone': '#d5e3ee', 'bone_dim': '#7f98ab',
    # ventilator
    'glass_edge': '#6d7f8a', 'glass': '#cfe3ec70', 'glass_hi': '#ffffffc8',
    'bellows': '#2b2e33', 'bellows_hi': '#565c61',
    'hose': '#b4c6ce', 'hose_dk': '#70848e', 'water': '#6fa9c9', 'water_hi': '#b9dcec',
    'gauge': '#f4f2e8',
    # dialysis and infusion
    'tube': '#d2d9dc', 'tube_dk': '#9aa5aa',
    'blood': '#cf2a30', 'blood_dk': '#8e1a22', 'cap_red': '#b33a30', 'cap_blue': '#3f6f9d',
    'pump': '#8d9296', 'rotor': '#2c2f33',
    'bag_clear': '#e3edf1', 'chemo': '#e3a233', 'chemo_dk': '#b47a1c', 'chemo_hi': '#f6cf78',
    'lcd': '#a6f0c6', 'lcd_ink': '#1d4a36', 'label': '#ffffff',
}


class Canvas:
    """A 32x32 frame drawn with palette names; coordinates are inclusive."""

    def __init__(self):
        self.im = Image.new('RGBA', (S, S))
        self.p = self.im.load()

    @staticmethod
    def rgba(c):
        h = PAL[c]
        return tuple(int(h[i:i + 2], 16) for i in (1, 3, 5)) + ((int(h[7:9], 16),) if len(h) == 9 else (255,))

    def px(self, x, y, c):
        if 0 <= x < S and 0 <= y < S:
            self.p[x, y] = self.rgba(c)

    def rect(self, x0, y0, x1, y1, c):
        for y in range(y0, y1 + 1):
            for x in range(x0, x1 + 1):
                self.px(x, y, c)

    def pts(self, c, *points):
        for x, y in points:
            self.px(x, y, c)

    def clear(self, *points):
        for x, y in points:
            self.p[x, y] = (0, 0, 0, 0)

    def glow(self, x, y, c, alpha):
        """Translucent light: blended over what is drawn, bare alpha on empty pixels."""
        if not (0 <= x < S and 0 <= y < S):
            return
        r, g, b, _ = self.rgba(c)
        br, bg, bb, ba = self.p[x, y]
        if ba == 0:
            self.p[x, y] = (r, g, b, alpha)
        else:
            t = alpha / 255.0
            self.p[x, y] = (round(br + (r - br) * t), round(bg + (g - bg) * t), round(bb + (b - bb) * t), ba)

    def box(self, x0, y0, x1, y1, fill='c_front', hi='c_hi', sh='c_shade', round_=True):
        """Outlined enamel panel lit from the top left."""
        self.rect(x0, y0, x1, y1, 'outline')
        self.rect(x0 + 1, y0 + 1, x1 - 1, y1 - 1, fill)
        self.rect(x0 + 1, y0 + 1, x1 - 1, y0 + 1, hi)
        self.rect(x0 + 1, y0 + 1, x0 + 1, y1 - 2, hi)
        self.rect(x1 - 1, y0 + 2, x1 - 1, y1 - 1, sh)
        self.rect(x0 + 1, y1 - 1, x1 - 1, y1 - 1, sh)
        if round_:
            self.clear((x0, y0), (x1, y0), (x0, y1), (x1, y1))
            self.pts('outline', (x0 + 1, y0 + 1), (x1 - 1, y0 + 1), (x0 + 1, y1 - 1), (x1 - 1, y1 - 1))

    def line(self, c, points, alt=None):
        """A one-pixel tube; alt gives every second pixel a ring colour."""
        for i, (x, y) in enumerate(points):
            self.px(x, y, alt if alt and i % 2 else c)


def flip(c):
    return c.im.transpose(Image.FLIP_LEFT_RIGHT)


def rollstand(c, top):
    """The patient monitor's pole, hub, cross bar and three casters."""
    c.rect(14, top, 17, 26, 'outline')
    c.rect(15, top, 15, 26, 'steel')
    c.rect(16, top, 16, 26, 'steel_dk')
    c.rect(6, 26, 25, 28, 'outline')
    c.rect(7, 27, 24, 27, 'steel')
    c.rect(7, 27, 12, 27, 'steel_hi')
    c.rect(20, 27, 24, 27, 'steel_dk')
    c.rect(13, 25, 18, 28, 'outline')
    c.rect(14, 26, 17, 27, 'steel')
    c.pts('steel_hi', (14, 26), (15, 26))
    c.pts('steel_dk', (17, 27), (16, 27))
    c.rect(14, 28, 17, 30, 'outline')
    c.rect(15, 28, 16, 28, 'steel_dk')
    c.rect(15, 29, 16, 30, 'wheel')
    c.px(15, 29, 'wheel_hi')
    for x in (6, 23):
        c.rect(x, 28, x + 2, 30, 'outline')
        c.rect(x, 29, x + 2, 30, 'wheel')
        c.px(x + 1, 29, 'wheel_hi')
    c.clear((6, 26), (25, 26), (6, 30), (8, 30), (23, 30), (25, 30), (14, 30), (17, 30))


# --------------------------------------------------------------- x-ray unit

def xray_column(c, x, top=3):
    c.rect(x, top, x + 5, 28, 'outline')
    c.rect(x + 1, top + 1, x + 4, 27, 'c_front')
    c.rect(x + 1, top + 1, x + 1, 27, 'c_hi')
    c.rect(x + 4, top + 1, x + 4, 27, 'c_shade')
    c.rect(x + 1, top + 1, x + 4, top + 1, 'c_hi')
    c.clear((x, top), (x + 5, top))
    c.pts('c_dark', (x + 2, top + 6), (x + 3, top + 6), (x + 2, 25), (x + 3, 25))   # slide rail stops


def xray_base(c, x0, x1):
    c.rect(x0, 28, x1, 30, 'outline')
    c.rect(x0 + 1, 29, x1 - 1, 29, 'steel')
    c.rect(x0 + 1, 29, x0 + 4, 29, 'steel_hi')
    c.rect(x1 - 4, 29, x1 - 1, 29, 'steel_dk')
    c.clear((x0, 28), (x1, 28), (x0, 30), (x1, 30))


def xray_beam(c, x0, x1, y):
    for x in range(x0, x1 + 1):
        c.glow(x, y, 'beam', 130)
    for x in range(x0 - 1, x1 + 2):
        c.glow(x, y + 1, 'beam', 80)
        c.glow(x, y + 2, 'beam', 40)


def xray_head(c, on, lamp=True):
    """Tube housing seen from the side, hung under the arm, collimator below."""
    c.rect(18, 6, 21, 8, 'outline')
    c.rect(19, 7, 20, 7, 'steel')
    c.rect(13, 8, 26, 14, 'outline')
    c.rect(14, 9, 25, 13, 'c_front')
    c.rect(14, 9, 25, 9, 'c_hi')
    c.rect(14, 13, 25, 13, 'c_shade')
    c.rect(14, 9, 14, 13, 'steel_dk')
    c.rect(25, 9, 25, 13, 'steel_dk')
    c.pts('steel', (14, 10), (25, 10))
    c.clear((13, 8), (26, 8), (13, 14), (26, 14))
    c.pts('outline', (14, 9), (25, 9), (14, 13), (25, 13))
    c.rect(17, 14, 22, 17, 'outline')
    c.rect(18, 15, 21, 16, 'steel_dk')
    c.pts('steel', (18, 15), (19, 15))
    c.rect(18, 17, 21, 17, 'beam' if on else 'lens')
    if lamp:
        c.px(16, 11, 'lamp_amber' if on else 'lamp_amber_off')
        c.rect(22, 11, 23, 11, 'c_dark')                                  # maker's plate
    else:
        c.pts('c_dark', (16, 11), (18, 11), (20, 11), (22, 11))           # cooling slots
    if on:
        xray_beam(c, 18, 21, 18)


def xray_arm(c):
    c.rect(9, 3, 24, 6, 'outline')
    c.rect(9, 4, 23, 4, 'c_hi')
    c.rect(9, 5, 23, 5, 'c_shade')
    c.clear((24, 3), (24, 6))


def xray_south(on):
    c = Canvas()
    xray_base(c, 2, 19)
    xray_column(c, 4)
    xray_arm(c)
    xray_head(c, on)
    c.box(1, 13, 11, 22)                                                  # control box
    c.rect(3, 15, 6, 17, 'meter_lit' if on else 'meter')
    c.pts('needle', *((((5, 16), (6, 15)) if on else ((4, 16), (3, 15)))))
    c.rect(8, 15, 9, 16, 'knob')
    c.px(8, 15, 'knob_hi')
    c.pts('btn_red', (3, 19))
    c.pts('btn', (5, 19))
    c.pts('btn2', (7, 19))
    c.px(9, 19, 'lamp_amber' if on else 'lamp_amber_off')
    c.line('cable', [(11, 23), (12, 24), (12, 25), (12, 26), (11, 27)])
    return c.im


def xray_north(on):
    c = Canvas()
    xray_base(c, 2, 19)
    c.box(1, 13, 11, 22, fill='c_shade', hi='c_front', sh='c_dark')       # box back, behind the column
    c.pts('c_dark', (2, 16), (3, 16), (2, 18), (3, 18), (10, 16), (10, 18))
    xray_column(c, 4)
    xray_arm(c)
    xray_head(c, on, lamp=False)
    c.line('cable', [(12, 6), (12, 7), (11, 8), (11, 9), (10, 10)])       # high-tension lead
    return flip(c)


DISC8 = [(2, 5), (1, 6), (0, 7), (0, 7), (0, 7), (0, 7), (1, 6), (2, 5)]


def xray_head_end(c, x, y):
    """Tube housing seen end-on."""
    for i, (a, b) in enumerate(DISC8):
        c.rect(x + a, y + i, x + b, y + i, 'outline')
    for i, (a, b) in enumerate(DISC8[1:-1], 1):
        c.rect(x + a + 1, y + i, x + b - 1, y + i, 'c_hi' if i < 2 else 'c_shade' if i > 5 else 'c_front')
    c.pts('c_hi', (x + 1, y + 2), (x + 1, y + 3), (x + 2, y + 2))
    c.pts('c_shade', (x + 6, y + 4), (x + 6, y + 5))
    c.rect(x + 3, y + 3, x + 4, y + 4, 'steel_dk')
    c.px(x + 3, y + 3, 'steel')


def xray_side(on, head_near):
    """Front to the right. The arm runs away from the viewer, or toward it."""
    c = Canvas()
    xray_base(c, 8, 23)
    if not head_near:
        xray_head_end(c, 12, 0)
    xray_column(c, 13, 3 if head_near else 6)
    c.box(18, 13, 23, 22)                                                 # control box, side on
    c.pts('c_dark', (20, 16), (21, 16), (20, 18), (21, 18))
    c.pts('knob', (24, 15), (24, 16))
    c.px(24, 19, 'lamp_amber' if on else 'lamp_amber_off')
    if head_near:
        c.rect(14, 3, 17, 5, 'outline')                                   # arm end
        c.rect(15, 4, 16, 4, 'c_shade')
        xray_head_end(c, 12, 5)
        c.rect(13, 13, 18, 16, 'outline')
        c.rect(14, 14, 17, 15, 'steel_dk')
        c.pts('steel', (14, 14), (15, 14))
        c.rect(14, 16, 17, 16, 'beam' if on else 'lens')
        if on:
            xray_beam(c, 14, 17, 17)
    elif on:
        for x, y, a in ((12, 7, 120), (11, 8, 70), (12, 8, 100), (12, 9, 50),      # glow spilling past the column
                        (19, 7, 120), (20, 8, 70), (19, 8, 100), (19, 9, 50)):
            c.glow(x, y, 'beam', a)
    return c


def xray_film():
    c = Canvas()
    c.rect(8, 4, 23, 27, 'film_edge')
    c.rect(9, 5, 22, 26, 'film')
    c.clear((8, 4), (23, 4), (8, 27), (23, 27))
    # soft tissue: shoulders and chest
    c.rect(10, 8, 21, 23, 'film_lit')
    c.rect(9, 9, 22, 21, 'film_lit')
    c.rect(13, 6, 18, 7, 'film_lit')
    for y in range(11, 21):                                               # darker lung fields
        c.rect(11, y, 14, y, 'film')
        c.rect(17, y, 20, y, 'film')
    for y in range(6, 25):                                                # spine
        c.rect(15, y, 16, y, 'bone' if y % 2 else 'bone_dim')
    c.pts('bone', (10, 9), (11, 8), (12, 8), (13, 8), (14, 9), (17, 9), (18, 8), (19, 8), (20, 8), (21, 9))
    for y, reach in ((11, 3), (13, 4), (15, 5), (17, 5), (19, 4)):        # ribs
        for i in range(1, reach + 1):
            dy = 1 if i >= reach - 1 else 0
            c.px(15 - i, y + dy, 'bone' if i < reach else 'bone_dim')
            c.px(16 + i, y + dy, 'bone' if i < reach else 'bone_dim')
    c.pts('bone_dim', (12, 22), (13, 23), (14, 24), (19, 22), (18, 23), (17, 24))   # pelvis rim
    c.pts('film_hi', (10, 5), (11, 5), (9, 6), (9, 7))                    # sheen on the corner
    c.rect(19, 25, 21, 25, 'bone_dim')                                    # name strip
    return c.im


# --------------------------------------------------------------- ventilator

VENT_TOPS = (9, 7, 5, 7)        # bellows top row on each "_on" frame
VENT_REST = 9


def vent_cylinder(c, x, top):
    """Clear cylinder x..x+7, rows 1-11, with the bellows standing on its floor."""
    c.rect(x, 1, x + 7, 3, 'outline')
    c.rect(x + 1, 2, x + 6, 2, 'steel')
    c.pts('steel_hi', (x + 1, 2), (x + 2, 2))
    c.clear((x, 1), (x + 7, 1))
    c.rect(x, 4, x, 11, 'glass_edge')
    c.rect(x + 7, 4, x + 7, 11, 'glass_edge')
    c.rect(x + 1, 4, x + 6, 11, 'glass')
    c.rect(x + 2, top, x + 5, top, 'steel')                               # bellows cap plate
    for y in range(top + 1, 12):
        wide = (y - top) % 2 == 0
        c.rect(x + 2, y, x + 5, y, 'bellows')
        if wide:
            c.pts('bellows', (x + 1, y), (x + 6, y))
            c.pts('bellows_hi', (x + 2, y), (x + 3, y))
    c.rect(x + 1, 4, x + 1, min(top - 1, 6), 'glass_hi')                  # glint on the empty glass
    c.px(x + 3, 3, 'steel_dk')                                            # gas port in the lid


def vent_jar(c, x):
    c.rect(x, 7, x + 3, 11, 'glass_edge')
    c.rect(x + 1, 8, x + 2, 11, 'water')
    c.px(x + 1, 8, 'water_hi')
    c.rect(x, 6, x + 3, 6, 'outline')
    c.clear((x, 6), (x + 3, 6))
    c.rect(x + 1, 6, x + 2, 6, 'steel_dk')
    c.rect(x + 1, 5, x + 2, 5, 'outline')


HOSE_A = [(25, 15), (26, 15), (27, 16), (28, 17), (28, 18), (28, 19), (28, 20), (28, 21), (27, 22), (27, 23)]
HOSE_B = [(25, 18), (26, 19), (26, 20), (26, 21), (26, 22), (26, 23)]


def vent_hoses(c):
    c.line('hose', HOSE_A, 'hose_dk')
    c.line('hose', HOSE_B, 'hose_dk')
    c.rect(26, 24, 27, 25, 'steel_dk')                                    # Y-piece
    c.pts('steel_hi', (26, 24))
    c.px(26, 26, 'steel')


def vent_south(on, top):
    c = Canvas()
    rollstand(c, 23)
    vent_jar(c, 19)
    vent_cylinder(c, 9, top)
    c.box(7, 12, 24, 23)
    # pressure gauge
    c.rect(9, 14, 13, 18, 'bezel')
    c.rect(10, 15, 12, 17, 'gauge')
    c.pts('c_front', (9, 14), (13, 14), (9, 18), (13, 18))
    c.pts('needle', *(((11, 16), (12, 15)) if on else ((11, 16), (10, 17))))
    for x in (15, 18):
        c.rect(x, 14, x + 1, 15, 'knob')
        c.px(x, 14, 'knob_hi')
    c.px(22, 14, 'lamp_green' if on else 'lamp_off')
    c.pts('btn', (15, 18), (17, 18))
    c.px(19, 18, 'btn2')
    c.rect(9, 20, 18, 20, 'c_shade')
    c.pts('c_dark', (10, 21), (12, 21), (14, 21), (16, 21))               # vent slots
    c.pts('steel_dk', (22, 17), (22, 20))                                 # hose ports
    c.line('hose', [(23, 16), (24, 15)], 'hose_dk')
    c.line('hose', [(23, 19), (24, 18)], 'hose_dk')
    vent_hoses(c)
    return c.im


def vent_north(on, top):
    c = Canvas()
    rollstand(c, 23)
    vent_hoses(c)
    vent_jar(c, 19)
    vent_cylinder(c, 9, top)
    c.box(7, 12, 24, 23, fill='c_shade', hi='c_front', sh='c_dark')
    for y in (15, 17, 19):
        c.rect(10, y, 16, y, 'c_dark')                                    # louvres
    c.rect(19, 14, 22, 17, 'c_dark')                                      # gas inlet plate
    c.pts('steel', (20, 15), (21, 16))
    c.pts('outline', (9, 21), (22, 21))                                   # panel screws
    c.line('cable', [(20, 23), (20, 24), (21, 25), (22, 25), (23, 24)])
    return flip(c)


def vent_side(on, top, hoses_near):
    """Front to the right; the cylinder stands on the near or the far edge."""
    c = Canvas()
    rollstand(c, 23)
    if not hoses_near:
        c.line('hose', [(23, 15), (24, 16), (25, 17), (25, 18), (25, 19), (25, 20), (24, 21)], 'hose_dk')
        c.rect(24, 22, 25, 23, 'steel_dk')
        c.px(24, 22, 'steel_hi')
    vent_cylinder(c, 12, top)
    c.box(9, 12, 22, 23)
    c.rect(12, 15, 18, 15, 'c_dark')                                      # carry grip recess
    c.rect(12, 16, 18, 16, 'c_hi')
    c.pts('c_dark', (11, 20), (13, 20), (15, 20), (11, 21), (13, 21), (15, 21))
    c.pts('knob', (23, 14), (23, 17))                                     # controls proud of the front
    c.px(21, 14, 'lamp_green' if on else 'lamp_off')
    if hoses_near:
        c.line('hose', [(19, 17), (20, 16), (21, 16), (22, 16), (23, 16), (24, 17), (25, 18), (25, 19),
                        (25, 20), (24, 21)], 'hose_dk')
        c.line('hose', [(20, 19), (21, 19), (22, 20), (23, 20), (23, 21)], 'hose_dk')
        c.rect(23, 22, 24, 23, 'steel_dk')
        c.px(23, 22, 'steel_hi')
    return c


# ---------------------------------------------------------- dialysis machine

ROTOR = (
    [(11, 15), (12, 15), (13, 15), (14, 15), (15, 15)],
    [(12, 13), (12, 14), (13, 15), (14, 16), (14, 17)],
    [(13, 13), (13, 14), (13, 15), (13, 16), (13, 17)],
    [(14, 13), (14, 14), (13, 15), (12, 16), (12, 17)],
)
ART_LINE = [(12, 19), (12, 20), (12, 21), (13, 22), (14, 23), (15, 24), (16, 24), (17, 24), (18, 25), (19, 25),
            (20, 25), (21, 25), (22, 25), (23, 25), (24, 25), (25, 26), (26, 27), (26, 28)]
VEN_LINE = [(22, 21), (23, 21), (24, 21), (25, 22), (26, 23), (27, 24), (28, 25), (28, 26), (28, 27)]
PUMP_TO_DZ = [(17, 14), (17, 13), (17, 12), (17, 11), (18, 10), (19, 10)]


def dial_casters(c, x0, x1):
    for x in (x0, x1 - 2):
        c.rect(x, 28, x + 2, 30, 'outline')
        c.rect(x, 29, x + 2, 30, 'wheel')
        c.px(x + 1, 29, 'wheel_hi')
        c.clear((x, 30), (x + 2, 30))


def dial_lamp(c, x, on):
    c.rect(x, 0, x + 3, 2, 'outline')
    c.rect(x + 1, 1, x + 2, 1, 'lamp_green' if on else 'lamp_off')
    if on:
        c.px(x + 1, 1, 'lamp_green_hi')
    c.clear((x, 0), (x + 3, 0))


def dial_lines(c, on, hang_only=False):
    a, v = ('blood', 'blood_dk') if on else ('tube', 'tube_dk')
    c.line(a, [p for p in ART_LINE if not hang_only or p[0] >= 24])
    c.line(v, [p for p in VEN_LINE if not hang_only or p[0] >= 24])
    c.px(26, 29, 'cap_red')
    c.px(28, 28, 'cap_blue')


def dial_south(on, step):
    c = Canvas()
    dial_casters(c, 9, 22)
    dial_lamp(c, 17, on)
    c.box(8, 2, 23, 28)
    # screen and controls
    c.rect(10, 4, 17, 9, 'bezel')
    c.rect(10, 4, 17, 4, 'bezel_hi')
    c.rect(11, 5, 16, 8, 'scr_lit' if on else 'scr')
    if on:
        c.pts('ecg', (11, 6), (12, 6), (13, 6), (14, 6))
        c.pts('resp', (11, 8), (12, 8), (13, 8), (14, 8), (15, 8))
        c.px(16, 6, 'lamp_amber')
    else:
        c.pts('scr_glint', (12, 6), (13, 6), (12, 7))
    c.rect(19, 4, 20, 5, 'knob')
    c.px(19, 4, 'knob_hi')
    c.pts('btn', (19, 7), (21, 7))
    c.px(19, 9, 'btn2')
    c.px(21, 9, 'btn_red')
    # roller pump
    for i, (x0, x1) in enumerate([(12, 14), (11, 15), (10, 16), (10, 16), (10, 16), (11, 15), (12, 14)]):
        c.rect(x0, 12 + i, x1, 12 + i, 'outline')
    for i, (x0, x1) in enumerate([(12, 14), (11, 15), (11, 15), (11, 15), (12, 14)]):
        c.rect(x0, 13 + i, x1, 13 + i, 'pump')
    c.pts('steel_hi', (12, 13), (11, 14))
    rot = ROTOR[step]
    c.pts('rotor', *rot)
    c.pts('steel_hi', rot[0], rot[-1])                                    # the two rollers
    c.px(13, 15, 'steel')
    # dialyser cartridge
    c.rect(18, 11, 21, 23, 'outline')
    c.rect(19, 12, 20, 22, 'blood' if on else 'tube')
    c.rect(20, 12, 20, 22, 'blood_dk' if on else 'tube_dk')
    c.rect(19, 12, 20, 12, 'cap_red')
    c.rect(19, 22, 20, 22, 'cap_blue')
    c.line('blood' if on else 'tube', PUMP_TO_DZ)
    c.line('blood' if on else 'tube', [(9, 15), (9, 14), (9, 13)])        # pump inlet loop
    c.line('blood' if on else 'tube', [(10, 18), (11, 19)])
    dial_lines(c, on)
    c.pts('c_dark', (10, 26), (11, 26), (12, 26))                         # drain door grip
    return c.im


def dial_north(on):
    c = Canvas()
    dial_casters(c, 9, 22)
    dial_lines(c, on, hang_only=True)
    dial_lamp(c, 17, on)
    c.box(8, 2, 23, 28, fill='c_shade', hi='c_front', sh='c_dark')
    for y in (5, 7, 9):
        c.rect(11, y, 20, y, 'c_dark')                                    # louvres
    c.rect(10, 12, 21, 12, 'c_dark')                                      # service door
    c.rect(10, 12, 10, 24, 'c_dark')
    c.rect(21, 12, 21, 24, 'c_dark')
    c.rect(10, 24, 21, 24, 'c_dark')
    c.px(19, 18, 'knob')
    c.pts('steel_dk', (12, 26), (15, 26))                                 # water in and drain
    c.line('hose', [(12, 27), (11, 28), (10, 29), (9, 30)], 'hose_dk')
    c.line('hose', [(15, 27), (15, 28), (16, 29), (17, 30)], 'hose_dk')
    return flip(c)


def dial_side(on, step):
    """Front to the right: the pump and the dialyser stand proud of the front."""
    c = Canvas()
    dial_casters(c, 11, 22)
    dial_lamp(c, 16, on)
    c.box(10, 2, 22, 28)
    c.rect(13, 6, 18, 6, 'c_dark')                                        # grip recess
    c.rect(13, 7, 18, 7, 'c_hi')
    c.pts('c_dark', (12, 22), (14, 22), (16, 22), (12, 24), (14, 24), (16, 24))
    a, v = ('blood', 'blood_dk') if on else ('tube', 'tube_dk')
    c.rect(23, 12, 24, 18, 'outline')                                     # pump wheel, edge on
    c.rect(23, 13, 23, 17, 'pump')
    c.px(23, (13, 15, 17, 15)[step], 'steel_hi')
    c.rect(25, 11, 27, 23, 'outline')                                     # dialyser
    c.rect(26, 12, 26, 22, a)
    c.px(26, 12, 'cap_red')
    c.px(26, 22, 'cap_blue')
    c.line(a, [(23, 19), (23, 20), (24, 21), (24, 22), (24, 23), (25, 24), (25, 25), (26, 26), (26, 27)])
    c.line(v, [(27, 24), (28, 25), (28, 26), (28, 27)])
    c.px(26, 28, 'cap_red')
    c.px(28, 28, 'cap_blue')
    c.pts('knob', (23, 5), (23, 8))
    return c


# -------------------------------------------------------------- chemo pump

def chemo_pole(c):
    rollstand(c, 22)
    c.rect(15, 2, 15, 21, 'steel')
    c.rect(16, 2, 16, 21, 'steel_dk')
    c.pts('steel_dk', (11, 2), (12, 1), (13, 1), (14, 1), (15, 1), (16, 1), (17, 1), (18, 1), (19, 1), (20, 2))
    c.pts('steel_hi', (15, 4), (15, 5), (15, 6))


def chemo_bag(c, x):
    """Amber light-protected infusion bag hung from the left hook."""
    c.rect(x, 3, x + 5, 12, 'glass_edge')
    c.rect(x + 1, 4, x + 4, 11, 'chemo')
    c.rect(x + 1, 4, x + 4, 5, 'bag_clear')
    c.rect(x + 4, 6, x + 4, 11, 'chemo_dk')
    c.rect(x + 1, 11, x + 4, 11, 'chemo_dk')
    c.pts('chemo_hi', (x + 1, 6), (x + 1, 7))
    c.rect(x + 2, 8, x + 3, 9, 'label')
    c.clear((x, 3), (x + 5, 3), (x, 12), (x + 5, 12))
    c.px(x + 2, 13, 'tube')


def chemo_status(c, x, on):
    c.pts('outline', (x, 13), (x + 2, 13))
    c.rect(x + 1, 12, x + 1, 13, 'lamp_green' if on else 'lamp_off')
    if on:
        c.px(x + 1, 13, 'lamp_green_hi')


def chemo_south(on):
    c = Canvas()
    chemo_pole(c)
    chemo_bag(c, 8)
    chemo_status(c, 19, on)
    c.box(8, 14, 23, 23)
    c.rect(10, 16, 17, 19, 'bezel')
    c.rect(11, 17, 16, 18, 'lcd' if on else 'scr')
    if on:
        c.pts('lcd_ink', (11, 17), (11, 18), (13, 17), (13, 18), (14, 17), (16, 18))
    else:
        c.px(12, 17, 'scr_glint')
    c.pts('btn', (19, 16), (21, 16), (19, 18), (21, 18))
    c.px(19, 20, 'btn2')
    c.px(21, 20, 'btn_red')
    c.rect(10, 21, 17, 21, 'c_shade')                                     # cassette door
    c.px(10, 13, 'tube')
    line = [(13, 24), (13, 25), (12, 26)] + [(26, 24), (27, 23), (27, 22), (27, 21), (26, 20)]
    c.line('chemo_hi' if on else 'tube', [(20, 24), (21, 25), (22, 25), (23, 25), (24, 25), (25, 25)] + line[3:])
    c.px(26, 19, 'cap_blue')
    return c.im


def chemo_north(on):
    c = Canvas()
    chemo_pole(c)
    chemo_bag(c, 8)
    chemo_status(c, 19, on)
    c.box(8, 14, 23, 23, fill='c_shade', hi='c_front', sh='c_dark')
    c.px(10, 13, 'tube')
    c.rect(13, 16, 18, 21, 'outline')                                     # pole clamp
    c.rect(14, 17, 17, 20, 'steel')
    c.rect(15, 14, 15, 23, 'steel')
    c.rect(16, 14, 16, 23, 'steel_dk')
    c.rect(14, 18, 17, 19, 'knob')
    c.px(14, 18, 'knob_hi')
    c.pts('c_dark', (10, 17), (10, 19), (21, 17), (21, 19))
    c.line('chemo_hi' if on else 'tube', [(25, 25), (26, 24), (27, 23), (27, 22), (27, 21), (26, 20)])
    c.px(26, 19, 'cap_blue')
    return flip(c)


def chemo_side(on):
    """Front to the right: the bag hangs edge on, the pump is clamped ahead of the pole."""
    c = Canvas()
    chemo_pole(c)
    c.clear((11, 2), (12, 1), (13, 1), (18, 1), (19, 1), (20, 2))         # hook bar seen end on
    c.rect(14, 3, 17, 12, 'glass_edge')
    c.rect(15, 4, 16, 11, 'chemo')
    c.rect(15, 4, 16, 5, 'bag_clear')
    c.rect(16, 6, 16, 11, 'chemo_dk')
    c.clear((14, 3), (17, 3), (14, 12), (17, 12))
    c.px(17, 13, 'tube')
    chemo_status(c, 18, on)
    c.box(14, 14, 22, 23)
    c.pts('c_dark', (16, 17), (18, 17), (16, 19), (18, 19))
    c.rect(12, 17, 13, 20, 'outline')                                     # clamp screw at the back
    c.rect(11, 18, 12, 19, 'knob')
    c.px(11, 18, 'knob_hi')
    if on:
        c.rect(21, 16, 21, 18, 'lcd')                                     # display light on the front edge
    c.px(23, 20, 'knob')
    c.line('chemo_hi' if on else 'tube', [(22, 24), (23, 25), (24, 25), (25, 24), (25, 23), (25, 22), (24, 21)])
    c.px(24, 20, 'cap_blue')
    return c


# -------------------------------------------------------------------- sheet

def states():
    """[(state, dirs, frames, delay)]; each frame is a list with one image per direction."""
    def xray(on):
        return [[xray_south(on), xray_north(on), xray_side(on, False).im, flip(xray_side(on, True))]]

    def vent(on, top):
        return [vent_south(on, top), vent_north(on, top), vent_side(on, top, False).im,
                flip(vent_side(on, top, True))]

    def dial(on, step):
        return [dial_south(on, step), dial_north(on), dial_side(on, step).im, flip(dial_side(on, step))]

    def chemo(on):
        return [[chemo_south(on), chemo_north(on), chemo_side(on).im, flip(chemo_side(on))]]

    return [
        ('xray_machine', 4, xray(False), 0),
        ('xray_machine_on', 4, xray(True), 0),
        ('xray_film', 1, [[xray_film()]], 0),
        ('ventilator', 4, [vent(False, VENT_REST)], 0),
        ('ventilator_on', 4, [vent(True, t) for t in VENT_TOPS], 3),
        ('dialysis_machine', 4, [dial(False, 0)], 0),
        ('dialysis_machine_on', 4, [dial(True, i) for i in range(4)], 2),
        ('chemo_pump', 4, chemo(False), 0),
        ('chemo_pump_on', 4, chemo(True), 0),
    ]


def render(sts):
    cells = [im for _, _, frs, _ in sts for fr in frs for im in fr]
    cols = int(len(cells) ** 0.5 + 0.999)
    sheet = Image.new('RGBA', (cols * S, -(-len(cells) // cols) * S))
    for i, im in enumerate(cells):
        sheet.paste(im, ((i % cols) * S, (i // cols) * S))
    text = '# BEGIN DMI\nversion = 4.0\n\twidth = 32\n\theight = 32\n'
    for name, dirs, frs, delay in sts:
        text += 'state = "%s"\n\tdirs = %d\n\tframes = %d\n' % (name, dirs, len(frs))
        if len(frs) > 1:
            text += '\tdelay = %s\n' % ','.join([str(delay)] * len(frs))
    text += '# END DMI\n'
    return sheet, text


def write_sheet(path, sts):
    sheet, text = render(sts)
    meta = PngImagePlugin.PngInfo()
    meta.add_text('Description', text, zip=True)
    Path(path).parent.mkdir(parents=True, exist_ok=True)
    sheet.save(path, format='PNG', pnginfo=meta, optimize=True)


def check(path):
    """The sheet on disk must be exactly what this script draws."""
    sheet, text = render(states())
    disk = Image.open(path)
    same = (disk.info.get('Description') == text and disk.size == sheet.size
            and disk.convert('RGBA').tobytes() == sheet.tobytes())
    print('%s: %s' % (path, 'ok' if same else 'differs from create_late_medicine.py'))
    return 0 if same else 1


def preview(out, z=4, pad=10):
    """Every direction and frame at 4x with its 1x twin on floor grey; not a screenshot."""
    rows = []
    for name, dirs, frs, delay in states():
        for i, fr in enumerate(frs):
            label = name if len(frs) == 1 else '%s  frame %d/%d  delay %d' % (name, i + 1, len(frs), delay)
            rows.append((label, [(DIRS[d] if dirs == 4 else 'dir 1', im) for d, im in enumerate(fr)]))
    cell_w, row_h = S * z + S + 14, S * z + 34
    img = Image.new('RGBA', (pad * 2 + 4 * cell_w, pad * 2 + 18 + len(rows) * row_h), (58, 52, 46, 255))
    d = ImageDraw.Draw(img)
    d.text((pad, pad), '%s - scripted sprites, 4x and 1x' % DMI, fill='white')
    for r, (label, cells) in enumerate(rows):
        y = pad + 18 + r * row_h
        d.text((pad, y), label, fill=(240, 232, 200))
        for i, (dname, im) in enumerate(cells):
            x = pad + i * cell_w
            d.text((x, y + 13), dname, fill=(190, 190, 180))
            d.rectangle((x, y + 27, x + S * z - 1, y + 27 + S * z - 1), fill=(126, 124, 118, 255))
            img.alpha_composite(im.resize((S * z, S * z), Image.NEAREST), (x, y + 27))
            d.rectangle((x + S * z + 4, y + 27, x + S * z + 4 + S - 1, y + 27 + S - 1), fill=(126, 124, 118, 255))
            img.alpha_composite(im, (x + S * z + 4, y + 27))
    Path(out).parent.mkdir(parents=True, exist_ok=True)
    img.save(out)


if __name__ == '__main__':
    ap = argparse.ArgumentParser(description=__doc__.split('\n')[0])
    ap.add_argument('--out', default=DMI, help='DMI to write or check (default %s, relative to the cwd)' % DMI)
    ap.add_argument('--check', action='store_true', help='compare --out with this script instead of writing it')
    ap.add_argument('--preview', metavar='PNG', help='also write a labelled review sheet')
    args = ap.parse_args()
    if args.check:
        sys.exit(check(args.out))
    write_sheet(args.out, states())
    if args.preview:
        preview(args.preview)
