"""Original scripted 32px art for the 2013 computers: desktop, router, battery, wireless, modem, uplink, dish.

Every pixel comes from the fixed palette and the rectangles and points placed
in this file; there is no external, traced or generated artwork. Released
under Civ13's AGPL-3.0 licence. Run with Pillow from the repository root:

    python3 tests/sprites/create_modern_computers.py [--check] [--preview sheet.png]

It writes icons/obj/modern_computers.dmi (32x32) with these states:

- desktop_off, desktop_on: a flat-panel monitor on a stand, a small black
  tower, a keyboard and a mouse. Four directions (the side the screen faces);
  _on lights the screen with a blue desktop and the tower's power lamp.
- router_off, router: a low dark box with two antennae and a row of lamps on
  its lid. Four directions: the yellow uplink cable leaves on the side the
  router faces (the cable it bridges to) and the antennae stand on the far
  side. router is 4 frames of 3 ds: the power lamp stays green and the link
  lamps flicker.
- laptop_battery: a slim black battery pack with gold contacts, a label and charge marks.
- access_point_off, access_point: a pale wireless access point, a low box
  with a splayed aerial at each end, vents and a round status lamp on its
  face. One direction. The lamp is dark when off and green with a lit ring
  when the point is working.
- card_wireless: a green expansion card with a steel bracket carrying a stub
  aerial, a shielded radio can and a gold edge connector, drawn to sit with
  the cards in icons/obj/computers.dmi.
- modem_off, modem, modem_call: a beige telephone modem, a low box with two
  rubber cups on its lid for a handset, three lamps and a telephone socket
  with its grey lead on the face. One direction. modem_off is dark, modem
  shows a green power lamp, and modem_call is 2 frames of 3 ds: power green,
  carrier amber and the data lamp blinking.
- uplink_off, uplink: a floor-standing data cabinet for a region uplink, a
  tall dark rack of five units behind a steel frame with a coax lead rising
  from a socket on its roof. One direction. uplink_off is dark; uplink
  lights a green power lamp and blue link lamps on every unit.
- data_dish_off, data_dish: a small satellite data dish on a tripod, its
  pale bowl turned up to the sky with a feed horn held over it on three
  struts, and a dark control box under the bowl. One direction. The box's
  lamp is dark when off and green when the dish is powered.

--check verifies the committed sheet against this script. To change the look,
edit this script and rerun it; do not hand-edit the DMI.
"""
import sys
from pathlib import Path

from PIL import Image, ImageDraw, PngImagePlugin

sys.path.insert(0, str(Path(__file__).resolve().parent))
from create_telex import ROOT, S, Canvas  # noqa: E402  shared 32px palette canvas

DMI = 'icons/obj/modern_computers.dmi'

PAL = {
    # monitor and tower plastics
    'bez': '#26282d', 'bez_hi': '#474a52', 'bez_dk': '#17181c',
    'case': '#2f3238', 'case_hi': '#555962', 'case_dk': '#1d1f24', 'case_side': '#3c4047',
    'steel': '#9aa0a8', 'steel_dk': '#6c727a', 'steel_hi': '#c9ced4',
    'scr_off': '#101216', 'scr_glint': '#262a31',
    'sky': '#3f86d8', 'sky_hi': '#6aa8ea', 'sky_dk': '#2a62ad', 'bar': '#1c3a66',
    'win': '#f2f4f7', 'win_bar': '#c4cad3', 'ico': '#ffd65a', 'ico2': '#8fe08a',
    'key': '#3a3d44', 'key_hi': '#6a6e77', 'key_bed': '#1b1c20',
    'lamp_off': '#4a504a', 'green': '#59f06a', 'green_dk': '#238a34', 'blue': '#58b8ff', 'blue_dk': '#27639a',
    'slot': '#0e0f12', 'port': '#b9bec6',
    # router
    'r_top': '#3b3f48', 'r_hi': '#5d626d', 'r_front': '#25272d', 'r_dk': '#16171b',
    'ant': '#1f2126', 'ant_hi': '#4b4f58',
    'cable': '#e0a020', 'cable_dk': '#9a6a10', 'plug': '#d8dce2',
    # battery
    'bat': '#2a2c31', 'bat_hi': '#50545c', 'bat_dk': '#18191d',
    'gold': '#e6c14a', 'gold_dk': '#a3832a',
    'label': '#e9ebee', 'label_dk': '#b4b8bf', 'bolt': '#c0392b',
    # access point (pale plastic, to tell it from the dark router)
    'ap': '#d9dde3', 'ap_hi': '#f4f6f8', 'ap_front': '#b9bfc8', 'ap_dk': '#8b929c', 'ap_vent': '#737a84',
    'ring': '#b8f7c0',
    # wireless card
    'pcb': '#1f9a52', 'pcb_hi': '#34c670', 'pcb_dk': '#146d3a', 'trace': '#5fdc8e',
    'can': '#aeb4bc', 'can_hi': '#dfe3e8', 'can_dk': '#7b828b', 'red': '#e4493f',
    # modem (beige, older than the rest)
    'm_top': '#cfc5a8', 'm_hi': '#e8e0c8', 'm_front': '#b0a688', 'm_dk': '#7f7760',
    'cup': '#2c2e33', 'cup_hi': '#555962', 'cup_in': '#111215',
    'amber': '#ffb02e', 'amber_dk': '#96621a', 'lead': '#9a9fa6', 'lead_dk': '#62666d',
    'shadow': '#1a1a1a',
}


def canvas():
    return Canvas(PAL)


def mirror(im):
    return im.transpose(Image.FLIP_LEFT_RIGHT)


# ---- desktop ---------------------------------------------------------------

def screen(c, x0, y0, x1, y1, lit):
    if not lit:
        c.rect(x0, y0, x1, y1, 'scr_off')
        for i in range(4):                       # a dull glint across the glass
            c.px(x0 + 2 + i, y0 + 4 - i, 'scr_glint')
        return
    c.rect(x0, y0, x1, y1, 'sky')
    c.rect(x0, y0, x1, y0 + 1, 'sky_hi')
    c.rect(x0, y1 - 2, x1, y1 - 1, 'sky_dk')
    c.rect(x0, y1, x1, y1, 'bar')                # taskbar
    c.pts('green', (x0, y1))
    c.pts('win', (x1 - 1, y1), (x1 - 2, y1))
    c.pts('ico', (x0 + 1, y0 + 2), (x0 + 1, y0 + 6))   # launcher icons
    c.pts('ico2', (x0 + 1, y0 + 4))
    c.rect(x0 + 5, y0 + 2, x1 - 2, y1 - 3, 'win')      # one open window
    c.rect(x0 + 5, y0 + 2, x1 - 2, y0 + 2, 'win_bar')
    c.rect(x0 + 6, y0 + 4, x1 - 4, y0 + 4, 'win_bar')
    c.rect(x0 + 6, y0 + 6, x1 - 6, y0 + 6, 'win_bar')


def tower_front(c, x0, lit):
    """Small tower seen from the front: x0..x0+6, y 9..25."""
    c.rect(x0, 9, x0 + 6, 25, 'case')
    c.rect(x0, 9, x0 + 6, 9, 'case_hi')
    c.rect(x0 + 6, 10, x0 + 6, 25, 'case_dk')
    c.rect(x0, 25, x0 + 6, 25, 'case_dk')
    c.rect(x0 + 1, 11, x0 + 5, 12, 'slot')            # disc drive
    c.rect(x0 + 1, 11, x0 + 5, 11, 'steel_dk')
    c.rect(x0 + 1, 14, x0 + 5, 14, 'case_dk')         # blanking plate seam
    c.px(x0 + 3, 17, 'steel')                         # power button
    c.px(x0 + 3, 19, 'green' if lit else 'lamp_off')
    for y in (21, 23):                                # intake grille
        c.rect(x0 + 1, y, x0 + 5, y, 'case_dk')
    c.rect(x0, 26, x0 + 6, 26, 'shadow')


def desktop_south(lit):
    c = canvas()
    # monitor: bezel, glass, neck and foot
    c.rect(2, 5, 20, 19, 'bez')
    c.rect(2, 5, 20, 5, 'bez_hi')
    c.rect(2, 19, 20, 19, 'bez_dk')
    c.rect(20, 6, 20, 19, 'bez_dk')
    screen(c, 4, 7, 18, 17, lit)
    c.px(11, 19, 'blue' if lit else 'lamp_off')
    c.rect(10, 20, 12, 22, 'steel_dk')
    c.px(10, 20, 'steel')
    c.rect(7, 23, 15, 23, 'steel')
    c.rect(7, 24, 15, 24, 'steel_dk')
    c.pts('steel_hi', (8, 23), (9, 23))
    tower_front(c, 23, lit)
    # keyboard and mouse on the desk in front
    c.rect(3, 26, 19, 29, 'key_bed')
    c.rect(3, 26, 19, 26, 'key')
    for x in range(4, 19, 2):
        c.px(x, 27, 'key_hi')
        c.px(x + 1, 28, 'key_hi')
    c.rect(8, 29, 14, 29, 'key')
    c.rect(22, 28, 23, 30, 'case')
    c.pts('case_hi', (22, 28), (23, 28))
    c.px(22, 27, 'case_dk')                           # mouse lead
    return c.im


def desktop_north(lit):
    c = canvas()
    # tower from behind, on the left now
    c.rect(2, 9, 8, 25, 'case_side')
    c.rect(2, 9, 8, 9, 'case_hi')
    c.rect(2, 10, 2, 25, 'case_dk')
    c.rect(2, 25, 8, 25, 'case_dk')
    c.rect(4, 11, 6, 13, 'slot')                      # power supply fan
    c.pts('steel_dk', (5, 12))
    c.pts('port', (4, 16), (6, 16), (4, 18), (5, 18), (6, 18))
    for y in (20, 22):
        c.rect(4, y, 6, y, 'slot')
    c.px(7, 23, 'green' if lit else 'lamp_off')       # network lamp at the back
    c.rect(2, 26, 8, 26, 'shadow')
    # monitor back: a plain shell with a cable, hiding the keyboard
    c.rect(11, 5, 29, 19, 'bez')
    c.rect(11, 5, 29, 5, 'bez_hi')
    c.rect(11, 19, 29, 19, 'bez_dk')
    c.rect(11, 6, 11, 19, 'bez_dk')
    c.rect(15, 9, 25, 15, 'case')                     # raised electronics hump
    c.rect(15, 9, 25, 9, 'case_hi')
    c.rect(15, 15, 25, 15, 'bez_dk')
    for x in (17, 19, 21, 23):                        # vents
        c.rect(x, 11, x, 13, 'bez_dk')
    c.rect(19, 20, 21, 22, 'steel_dk')
    c.px(21, 20, 'steel')
    c.rect(16, 23, 24, 23, 'steel')
    c.rect(16, 24, 24, 24, 'steel_dk')
    c.pts('case_dk', (14, 17), (13, 18), (12, 20), (11, 21), (10, 22), (9, 22))   # lead to the tower
    if lit:                                           # screen light spilling past the edge
        c.pts('sky_dk', (12, 20), (28, 20))
        c.rect(13, 20, 18, 20, 'sky_dk')
        c.rect(22, 20, 27, 20, 'sky_dk')
    return c.im


def desktop_east(lit):
    """Screen faces east: the tower's side panel behind, the thin panel, the keyboard in front."""
    c = canvas()
    c.rect(2, 9, 13, 25, 'case_side')
    c.rect(2, 9, 13, 9, 'case_hi')
    c.rect(2, 10, 2, 25, 'case_dk')
    c.rect(2, 25, 13, 25, 'case_dk')
    c.rect(13, 10, 13, 25, 'case')                    # front edge of the tower
    for y in (13, 15, 17):                            # side vent
        c.rect(5, y, 9, y, 'case_dk')
    c.px(13, 19, 'green' if lit else 'lamp_off')
    c.rect(2, 26, 13, 26, 'shadow')
    # monitor edge-on
    c.rect(17, 5, 19, 19, 'bez')
    c.rect(17, 5, 19, 5, 'bez_hi')
    c.rect(17, 6, 17, 19, 'bez_dk')
    c.rect(20, 7, 20, 17, 'sky' if lit else 'scr_off')
    if lit:
        c.pts('sky_hi', (20, 7), (20, 8))
        c.pts('sky_dk', (21, 9), (21, 12), (21, 15))  # glow
    c.rect(16, 11, 16, 15, 'case')                    # hump at the back
    c.rect(18, 20, 19, 22, 'steel_dk')
    c.rect(15, 23, 22, 23, 'steel')
    c.rect(15, 24, 22, 24, 'steel_dk')
    # keyboard and mouse, seen along their length
    c.rect(24, 22, 28, 28, 'key_bed')
    c.rect(24, 22, 28, 22, 'key')
    for y in range(23, 28, 2):
        c.pts('key_hi', (25, y), (27, y))
    c.pts('key_hi', (26, 24), (26, 26))
    c.rect(25, 30, 26, 30, 'case')
    c.px(25, 30, 'case_hi')
    return c.im


def desktop(lit):
    east = desktop_east(lit)
    return [desktop_south(lit), desktop_north(lit), east, mirror(east)]


# ---- router ----------------------------------------------------------------

def lamps(n, frame):
    """Colour names for n lid lamps; frame None is switched off."""
    if frame is None:
        return ['lamp_off'] * n
    blink = [('blue', 'blue', 'blue_dk', 'blue'), ('blue', 'blue_dk', 'blue', 'blue'),
             ('blue_dk', 'blue', 'blue', 'blue_dk'), ('blue', 'blue', 'blue_dk', 'blue_dk')]
    return ['green'] + [blink[i % 4][frame] for i in range(n - 1)]


def antenna(c, x, y_top, y_bottom):
    c.rect(x, y_top, x + 1, y_bottom, 'ant')
    c.rect(x, y_top, x, y_bottom - 2, 'ant_hi')
    c.px(x, y_top, 'ant')
    c.rect(x - 1, y_bottom - 1, x + 2, y_bottom, 'ant')    # hinge


def router_south(frame):
    c = canvas()
    antenna(c, 7, 4, 17)
    antenna(c, 23, 4, 17)
    c.rect(4, 16, 27, 21, 'r_top')                     # lid
    c.rect(4, 16, 27, 16, 'r_hi')
    c.rect(4, 22, 27, 26, 'r_front')                   # front face
    c.rect(4, 22, 27, 22, 'r_dk')
    c.rect(4, 26, 27, 26, 'r_dk')
    c.pts('r_dk', (4, 16), (27, 16))
    antenna_feet = ((6, 17), (9, 17), (22, 17), (25, 17))
    c.pts('ant', *antenna_feet)
    for i, name in enumerate(lamps(5, frame)):
        c.rect(8 + i * 4, 19, 9 + i * 4, 19, name)
    c.rect(14, 23, 17, 25, 'plug')                     # uplink port and its cable
    c.rect(15, 24, 16, 30, 'cable')
    c.rect(16, 25, 16, 30, 'cable_dk')
    c.rect(5, 27, 6, 27, 'shadow')
    c.rect(25, 27, 26, 27, 'shadow')
    return c.im


def router_north(frame):
    c = canvas()
    c.rect(15, 9, 16, 15, 'cable')                     # cable leaves the far side
    c.rect(16, 9, 16, 15, 'cable_dk')
    c.rect(14, 14, 17, 15, 'plug')
    c.rect(4, 15, 27, 21, 'r_top')
    c.rect(4, 15, 27, 15, 'r_hi')
    c.pts('r_dk', (4, 15), (27, 15))
    c.rect(4, 22, 27, 26, 'r_front')                   # plain near face with the antenna sockets
    c.rect(4, 22, 27, 22, 'r_dk')
    c.rect(4, 26, 27, 26, 'r_dk')
    for i, name in enumerate(lamps(5, frame)):
        c.rect(8 + i * 4, 17, 9 + i * 4, 17, name)
    antenna(c, 7, 9, 23)
    antenna(c, 23, 9, 23)
    for x in (12, 15, 18):                             # network sockets
        c.rect(x, 24, x + 1, 24, 'slot')
    c.rect(5, 27, 6, 27, 'shadow')
    c.rect(25, 27, 26, 27, 'shadow')
    return c.im


def router_east(frame):
    c = canvas()
    antenna(c, 6, 5, 18)
    c.rect(4, 17, 23, 22, 'r_top')
    c.rect(4, 17, 23, 17, 'r_hi')
    c.pts('r_dk', (4, 17), (23, 17))
    c.rect(4, 23, 23, 26, 'r_front')
    c.rect(4, 23, 23, 23, 'r_dk')
    c.rect(4, 26, 23, 26, 'r_dk')
    antenna(c, 11, 8, 21)                              # the second antenna, nearer
    for i, name in enumerate(lamps(5, frame)):
        c.rect(19, 18 + i, 20, 18 + i, name)
    c.rect(24, 23, 25, 25, 'plug')
    c.rect(24, 24, 30, 24, 'cable')
    c.rect(26, 25, 30, 25, 'cable_dk')
    c.rect(5, 27, 6, 27, 'shadow')
    c.rect(21, 27, 22, 27, 'shadow')
    return c.im


def router(frame):
    east = router_east(frame)
    return [router_south(frame), router_north(frame), east, mirror(east)]


# ---- battery ---------------------------------------------------------------

def battery():
    c = canvas()
    c.rect(4, 12, 27, 20, 'bat')
    c.rect(4, 12, 27, 12, 'bat_hi')
    c.rect(4, 20, 27, 21, 'bat_dk')
    c.rect(27, 13, 27, 20, 'bat_dk')
    c.clear((4, 21), (27, 21))
    c.rect(5, 22, 26, 22, 'shadow')
    c.rect(13, 10, 19, 11, 'bat')                      # connector block with gold contacts
    c.rect(13, 10, 19, 10, 'bat_hi')
    for x in (14, 16, 18):
        c.px(x, 11, 'gold')
        c.px(x, 10, 'gold_dk')
    c.rect(7, 14, 17, 18, 'label')
    c.rect(7, 18, 17, 18, 'label_dk')
    c.pts('bolt', (9, 15), (8, 16), (9, 16), (10, 16), (9, 17))   # plus mark
    c.rect(12, 15, 15, 15, 'label_dk')
    c.rect(12, 17, 14, 17, 'label_dk')
    for i in range(4):                                 # charge marks
        c.rect(20 + i * 2, 15, 20 + i * 2, 17, 'green' if i < 3 else 'green_dk')
    c.pts('bat_hi', (5, 20), (26, 20))                 # latch notches
    return c.im


# ---- wireless access point and card -------------------------------------------

def access_point(lit):
    c = canvas()
    for x, lean in ((8, -1), (22, 1)):                 # an aerial at each end, splayed outward
        antenna(c, x, 6, 17)
        c.clear((x, 6), (x + 1, 6), (x, 7), (x + 1, 7), (x, 8), (x + 1, 8))
        c.rect(x + lean, 4, x + lean + 1, 8, 'ant')    # the tip leans away from the box
        c.rect(x + lean, 5, x + lean, 8, 'ant_hi')
    c.rect(5, 16, 26, 18, 'ap')                        # lid
    c.rect(5, 16, 26, 16, 'ap_hi')
    c.clear((5, 16), (26, 16))
    c.rect(5, 19, 26, 25, 'ap_front')                  # face
    c.rect(5, 19, 26, 19, 'ap')
    c.rect(5, 25, 26, 25, 'ap_dk')
    c.rect(26, 19, 26, 25, 'ap_dk')
    c.clear((5, 25), (26, 25))
    c.pts('ant', (7, 17), (10, 17), (21, 17), (24, 17))
    for x in (7, 9, 11, 20, 22, 24):                   # vents either side of the lamp
        c.rect(x, 21, x, 23, 'ap_vent')
    c.rect(14, 20, 17, 23, 'ap_dk')                    # round status lamp
    c.pts('ap_front', (14, 20), (17, 20), (14, 23), (17, 23))
    c.rect(15, 21, 16, 22, 'green' if lit else 'lamp_off')
    if lit:
        c.pts('ring', (15, 20), (16, 20), (14, 21), (14, 22), (17, 21), (17, 22), (15, 23), (16, 23))
        c.px(15, 21, 'ring')
    c.rect(7, 26, 8, 26, 'shadow')                     # feet
    c.rect(23, 26, 24, 26, 'shadow')
    return c.im


def card_wireless():
    c = canvas()
    c.rect(7, 13, 27, 22, 'pcb')                       # board
    c.rect(7, 13, 27, 13, 'pcb_hi')
    c.rect(7, 22, 27, 22, 'pcb_dk')
    c.rect(27, 14, 27, 22, 'pcb_dk')
    c.rect(16, 23, 25, 24, 'gold')                     # edge connector
    for x in range(17, 26, 2):
        c.rect(x, 23, x, 24, 'gold_dk')
    c.rect(17, 25, 24, 25, 'gold_dk')
    c.rect(4, 11, 6, 24, 'can')                        # steel bracket
    c.rect(4, 11, 4, 24, 'can_hi')
    c.rect(6, 12, 6, 24, 'can_dk')
    c.px(5, 22, 'slot')                                # screw hole
    c.rect(3, 9, 7, 10, 'ant')                         # aerial socket on the bracket
    c.px(5, 9, 'gold')
    c.rect(4, 2, 5, 8, 'ant')                          # the stub aerial
    c.rect(4, 3, 4, 8, 'ant_hi')
    c.rect(9, 15, 16, 20, 'can')                       # shielded radio can
    c.rect(9, 15, 16, 15, 'can_hi')
    c.rect(9, 20, 16, 20, 'can_dk')
    c.rect(16, 16, 16, 20, 'can_dk')
    c.pts('can_dk', (11, 17), (13, 17), (11, 18), (13, 18))
    c.rect(19, 15, 23, 18, 'key_bed')                  # controller chip
    c.rect(19, 15, 23, 15, 'key')
    c.pts('steel', (19, 19), (21, 19), (23, 19))
    c.pts('trace', (17, 17), (18, 17), (8, 21), (9, 21), (10, 21), (18, 21), (19, 21), (20, 21), (25, 20), (25, 21))
    c.pts('ico', (25, 15), (25, 17))                   # small parts and a link lamp
    c.px(26, 15, 'red')
    c.px(13, 21, 'green')
    return c.im


# ---- telephone modem ---------------------------------------------------------

def modem(frame):
    """frame None is switched off, 'idle' is powered, 0 and 1 are the two frames of a call."""
    c = canvas()
    c.rect(4, 15, 27, 20, 'm_top')                     # lid
    c.rect(4, 15, 27, 15, 'm_hi')
    c.clear((4, 15), (27, 15))
    c.rect(4, 21, 27, 26, 'm_front')                   # face
    c.rect(4, 21, 27, 21, 'm_dk')
    c.rect(4, 26, 27, 26, 'm_dk')
    c.rect(27, 22, 27, 26, 'm_dk')
    for x in (6, 19):                                  # the two cups a handset rests in
        c.rect(x + 1, 11, x + 5, 18, 'cup')
        c.rect(x, 12, x + 6, 17, 'cup')
        c.rect(x + 1, 11, x + 5, 11, 'cup_hi')
        c.pts('cup_hi', (x, 12), (x, 13))
        c.rect(x + 2, 13, x + 4, 16, 'cup_in')
        c.rect(x + 1, 14, x + 5, 15, 'cup_in')
    c.rect(14, 17, 17, 18, 'm_dk')                     # maker's plate between them
    power = 'lamp_off' if frame is None else 'green'
    carrier = 'amber' if frame in (0, 1) else 'lamp_off'
    data = {0: 'amber', 1: 'amber_dk'}.get(frame, 'lamp_off')
    for x, name in ((7, power), (11, carrier), (15, data)):
        c.rect(x, 23, x + 1, 24, name)
    c.rect(20, 23, 24, 25, 'slot')                     # telephone socket and its lead
    c.rect(21, 24, 23, 24, 'plug')
    c.rect(22, 25, 23, 30, 'lead')
    c.rect(23, 26, 23, 30, 'lead_dk')
    c.rect(5, 27, 6, 27, 'shadow')
    c.rect(25, 27, 26, 27, 'shadow')
    return c.im


# ---- region uplink cabinet ------------------------------------------------------

def uplink(lit):
    c = canvas()
    c.rect(15, 0, 16, 4, 'cable')                      # coax lead going up
    c.rect(16, 0, 16, 4, 'cable_dk')
    c.rect(14, 3, 17, 4, 'plug')                       # its socket on the roof
    c.rect(7, 5, 24, 6, 'r_top')                       # roof
    c.rect(7, 5, 24, 5, 'r_hi')
    c.clear((7, 5), (24, 5))
    c.rect(7, 7, 24, 28, 'r_front')                    # cabinet face
    c.rect(7, 7, 7, 28, 'steel_dk')                    # steel rack rails
    c.rect(24, 7, 24, 28, 'steel_dk')
    c.rect(7, 7, 7, 8, 'steel')
    c.rect(7, 28, 24, 28, 'r_dk')
    for i in range(5):                                 # five rack units
        y = 8 + i * 4
        c.rect(9, y, 22, y + 2, 'case')
        c.rect(9, y, 22, y, 'case_hi')
        c.rect(9, y + 2, 22, y + 2, 'case_dk')
        c.pts('steel', (8, y + 1), (23, y + 1))        # mounting screws
        if i == 4:                                     # the bottom unit is the power supply
            for x in (10, 12, 14, 16):
                c.px(x, y + 1, 'slot')
            c.px(20, y + 1, 'green' if lit else 'lamp_off')
            continue
        for x in (10, 12, 14):                         # sockets
            c.px(x, y + 1, 'slot')
        link = ('blue', 'blue', 'blue_dk') if i % 2 == 0 else ('blue', 'blue_dk', 'blue')
        for n, x in enumerate((17, 19, 21)):
            c.px(x, y + 1, link[n] if lit else 'lamp_off')
    c.rect(8, 29, 10, 29, 'shadow')                    # feet
    c.rect(21, 29, 23, 29, 'shadow')
    return c.im


# ---- satellite data dish ---------------------------------------------------------

def data_dish(lit):
    c = canvas()
    for i in range(6):                                 # tripod: two splayed legs and one straight
        c.rect(13 - i, 23 + i, 14 - i, 23 + i, 'steel_dk')
        c.rect(17 + i, 23 + i, 18 + i, 23 + i, 'steel_dk')
        c.px(13 - i, 23 + i, 'steel')
    c.rect(15, 23, 16, 29, 'steel')
    c.rect(16, 23, 16, 29, 'steel_dk')
    c.rect(7, 29, 9, 29, 'shadow')                     # feet
    c.rect(22, 29, 24, 29, 'shadow')
    c.rect(14, 30, 17, 30, 'shadow')
    c.rect(12, 19, 19, 23, 'r_front')                  # control box under the bowl
    c.rect(12, 19, 19, 19, 'r_hi')
    c.rect(12, 23, 19, 23, 'r_dk')
    c.px(14, 21, 'slot')
    c.rect(17, 21, 17, 22, 'green' if lit else 'lamp_off')
    for y, x0, x1 in ((11, 5, 26), (12, 5, 26), (13, 6, 25), (14, 7, 24), (15, 9, 22), (16, 11, 20), (17, 13, 18), (18, 14, 17)):
        c.rect(x0, y, x1, y, 'ap_front')               # the bowl's underside, narrowing to its mount
        c.px(x0, y, 'ap_dk')
        c.px(x1, y, 'ap_dk')
    c.rect(14, 18, 17, 18, 'ap_dk')
    c.rect(6, 9, 25, 11, 'ap')                         # the open rim, seen a little from above
    c.rect(8, 8, 23, 8, 'ap_hi')
    c.rect(5, 10, 26, 10, 'ap_hi')
    c.pts('ap_hi', (6, 9), (7, 9), (24, 9), (25, 9))
    c.rect(9, 9, 22, 10, 'ap_front')                   # the hollow of the bowl
    c.rect(11, 10, 20, 10, 'ap_dk')
    c.pts('steel_dk', (9, 8), (10, 7), (11, 6), (12, 5), (13, 4),      # struts up to the feed horn
          (22, 8), (21, 7), (20, 6), (19, 5), (18, 4), (15, 8), (15, 7), (15, 6), (15, 5))
    c.rect(14, 2, 17, 4, 'case')                       # feed horn
    c.rect(14, 2, 17, 2, 'case_hi')
    c.rect(15, 4, 16, 4, 'slot')
    return c.im


def states():
    """[(state, dirs, frames, delay)]; frames is a list of per-direction lists (S, N, E, W)."""
    return [
        ('desktop_off', 4, [desktop(False)], 0),
        ('desktop_on', 4, [desktop(True)], 0),
        ('router_off', 4, [router(None)], 0),
        ('router', 4, [router(i) for i in range(4)], 3),
        ('laptop_battery', 1, [[battery()]], 0),
        ('access_point_off', 1, [[access_point(False)]], 0),
        ('access_point', 1, [[access_point(True)]], 0),
        ('card_wireless', 1, [[card_wireless()]], 0),
        ('modem_off', 1, [[modem(None)]], 0),
        ('modem', 1, [[modem('idle')]], 0),
        ('modem_call', 1, [[modem(0)], [modem(1)]], 3),
        ('uplink_off', 1, [[uplink(False)]], 0),
        ('uplink', 1, [[uplink(True)]], 0),
        ('data_dish_off', 1, [[data_dish(False)]], 0),
        ('data_dish', 1, [[data_dish(True)]], 0),
    ]


def build(sts):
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
    return sheet, text + '# END DMI\n'


def write_sheet(path, sts):
    sheet, text = build(sts)
    meta = PngImagePlugin.PngInfo()
    meta.add_text('Description', text, zip=True)
    sheet.save(path, format='PNG', pnginfo=meta, optimize=True)


def check(path, sts):
    sheet, text = build(sts)
    have = Image.open(path)
    if have.info.get('Description') != text or have.convert('RGBA').tobytes() != sheet.tobytes():
        sys.exit('%s does not match this script; rerun it without --check' % path)
    print('%s matches' % path)


def preview(sts, out):
    """Review sheet of the actual pixels at 4x on floor, grass and dark ground, then 1x."""
    z, pad = 4, 12
    grounds = [(124, 96, 62, 255), (96, 132, 78, 255), (70, 70, 74, 255)]
    rows = []
    for name, dirs, frs, delay in sts:
        for d in range(dirs):
            label = name + ('' if dirs == 1 else ' ' + 'SNEW'[d])
            rows.append((label + ('' if len(frs) == 1 else ' (%d frames, %d ds)' % (len(frs), delay)), [fr[d] for fr in frs]))
    cell = S * z + 8
    per_row = 6
    lines = -(-len(rows) // per_row)
    block = 16 + len(grounds) * (S * z + 4) + S + 16
    img = Image.new('RGBA', (pad * 2 + per_row * (4 * cell + 16), pad + lines * block), (40, 38, 36, 255))
    d = ImageDraw.Draw(img)
    for i, (label, frames) in enumerate(rows):
        x0 = pad + (i % per_row) * (4 * cell + 16)
        y0 = pad + (i // per_row) * block
        d.text((x0, y0), label, fill='white')
        for f, im in enumerate(frames):
            x = x0 + f * cell
            for g, ground in enumerate(grounds if f == 0 else grounds[:1]):
                y = y0 + 16 + g * (S * z + 4)
                d.rectangle((x, y, x + S * z - 1, y + S * z - 1), fill=ground)
                img.alpha_composite(im.resize((S * z, S * z), Image.NEAREST), (x, y))
        y = y0 + 16 + len(grounds) * (S * z + 4)
        for g, ground in enumerate(grounds):
            d.rectangle((x0 + g * (S + 4), y, x0 + g * (S + 4) + S - 1, y + S - 1), fill=ground)
            img.alpha_composite(frames[0], (x0 + g * (S + 4), y))
    img.save(out)


if __name__ == '__main__':
    if '--check' in sys.argv:
        check(ROOT / DMI, states())
    else:
        write_sheet(ROOT / DMI, states())
    if '--preview' in sys.argv:
        preview(states(), sys.argv[sys.argv.index('--preview') + 1])
