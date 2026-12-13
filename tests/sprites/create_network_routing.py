"""Original scripted 32px art for network routing: mesh point, switchboard, backbone router, microwave link, reflector.

Every pixel comes from the fixed palette and the rectangles and points placed
in this file; there is no external, traced or generated artwork. Released
under Civ13's AGPL-3.0 licence. Run with Pillow from the repository root:

    python3 tests/sprites/create_network_routing.py [--check] [--preview sheet.png]

It writes icons/obj/network_routing.dmi (32x32) with these states. The pieces
share the palette of create_modern_computers.py so they sit with that set.

- mesh_ap_off, mesh_ap: a mesh wireless point, a small pale disc seen a
  little from above with a status light at the near edge. One direction (it
  is not the boxy access_point with aerials). mesh_ap is 4 frames of 4 ds:
  the light breathes from dim to bright and back.
- switchboard, switchboard_lit: an early manual telephone switchboard, a dark
  wooden cabinet with a black panel of signal lamps and brass jacks, three
  cloth patch cords plugged in and hanging to the desk shelf, a row of keys
  on the shelf and a spare cord looped under it. One direction.
  switchboard_lit is 2 frames of 5 ds: one calling lamp stays lit and a
  second blinks.
- backbone_router_off, backbone_router: a tall dark rack cabinet: a fan tray,
  an orange fibre patch panel with an orange trunk running down to four line
  cards, and a power supply. Four directions: the front (SOUTH), the back
  with fans and the fibre trunk leaving through the roof (NORTH), and the
  side with the lit front edge on the side it faces. backbone_router is 4
  frames of 2 ds: the power lamps stay green and the port lamps flicker.
- microwave_dish_off, microwave_dish: a point-to-point microwave link, a
  drum antenna with a pale radome on a short lattice mast with its radio
  unit. Four directions, the drum facing the direction. The radio unit's
  lamp is dark when off and green when the link is working.
- reflector: a passive microwave reflector, a flat sheet-metal panel like a
  small billboard on two braced legs. Four directions (the bright face is
  the side it faces; NORTH shows the ribbed back).

--check verifies the committed sheet against this script. To change the look,
edit this script and rerun it; do not hand-edit the DMI.
"""
import sys
from pathlib import Path

from PIL import Image, ImageDraw

sys.path.insert(0, str(Path(__file__).resolve().parent))
from create_modern_computers import PAL as BASE_PAL, build, check, mirror, write_sheet  # noqa: E402
from create_telex import ROOT, S, Canvas  # noqa: E402  shared 32px palette canvas

DMI = 'icons/obj/network_routing.dmi'

PAL = dict(BASE_PAL)
PAL.update({
    # mesh point status light, dim to bright
    'glow0': '#6f8fb0', 'glow1': '#8fc0ee', 'glow2': '#c4e4ff', 'halo': '#e6f3ff',
    # switchboard
    'wood': '#5a3a22', 'wood_hi': '#7d5431', 'wood_dk': '#3c2515', 'wood_sh': '#2a190d',
    'panel': '#16161b', 'panel_hi': '#2b2b33',
    'brass': '#d8b04a', 'brass_dk': '#8f7028', 'jack': '#050506',
    'cord_r': '#b3362d', 'cord_g': '#3f8250', 'cord_y': '#c9a23a',
    'sig_off': '#5b5648', 'sig_on': '#fff2a8', 'sig_dim': '#b99a45',
    # backbone router
    'bb': '#1a1c23', 'bb_hi': '#3a3e4b', 'bb_dk': '#0f1015', 'bb_side': '#23262f',
    'fibre': '#ff8a1e', 'fibre_dk': '#b9590c', 'fibre_hi': '#ffb561',
})


def canvas():
    return Canvas(PAL)


# ---- mesh wireless point -----------------------------------------------------

def disc_rows(cy, ry, rx):
    """(y, half-width) rows of an ellipse centred between x 15 and 16."""
    rows = []
    for y in range(cy - ry, cy + ry + 1):
        t = 1.0 - ((y - cy) / (ry + 0.5)) ** 2
        rows.append((y, int(round(rx * t ** 0.5))))
    return rows


def mesh_ap(frame):
    """frame None is switched off; 0..3 breathe the light."""
    c = canvas()
    for y, hw in disc_rows(21, 5, 10):                 # soft shadow under the unit
        if y >= 24:
            c.rect(16 - hw + 1, y + 1, 15 + hw - 1, y + 1, 'shadow')
    for y, hw in disc_rows(20, 5, 10):                 # the side wall: the lid's outline dropped 3px
        c.rect(16 - hw, y, 15 + hw, y, 'ap_front')
        c.pts('ap_dk', (16 - hw, y), (15 + hw, y))
    for y, hw in disc_rows(20, 5, 10)[6:]:             # its underside edge
        c.rect(16 - hw, y, 15 + hw, y, 'ap_dk')
    for y, hw in disc_rows(19, 5, 10):
        c.rect(16 - hw, y, 15 + hw, y, 'ap_front')
    top = disc_rows(17, 5, 10)
    for y, hw in top:                                  # the lid
        c.rect(16 - hw, y, 15 + hw, y, 'ap')
    for y, hw in top[:5]:                              # light catching the far rim
        c.pts('ap_hi', (16 - hw, y), (15 + hw, y))
    c.rect(12, 12, 19, 12, 'ap_hi')
    for y, hw in top[6:]:                              # the near rim turns down
        c.pts('ap_front', (16 - hw, y), (15 + hw, y))
    for y, hw in disc_rows(16, 2, 4):                  # a shallow moulded ring on the lid
        c.pts('ap_front', (16 - hw, y), (15 + hw, y))
    c.rect(14, 14, 17, 14, 'ap_front')
    c.rect(14, 18, 17, 18, 'ap_hi')
    # status light: a short bar on the near edge of the lid
    if frame is None:
        c.rect(14, 21, 17, 21, 'ap_vent')
        return c.im
    level = (0, 1, 2, 1)[frame]
    c.rect(14, 21, 17, 21, ('glow0', 'glow1', 'glow2')[level])
    if level >= 1:
        c.rect(15, 21, 16, 21, ('glow1', 'glow2', 'halo')[level])
        c.pts('glow0' if level == 1 else 'glow1', (13, 21), (18, 21))
    if level == 2:                                     # at its brightest it spills onto the lid
        c.rect(15, 20, 16, 20, 'halo')
        c.pts('glow0', (12, 21), (19, 21))
    return c.im


# ---- manual telephone switchboard ---------------------------------------------

JACK_X = (8, 10, 12, 14, 17, 19, 21, 23)
CORDS = (                                              # colour, then the cord's pixels from jack to shelf
    ('cord_r', ((10, 9), (10, 10), (10, 11), (9, 12), (9, 13), (9, 14), (9, 15), (9, 16))),
    ('cord_g', ((19, 13), (19, 14), (20, 15), (20, 16))),
    ('cord_y', ((14, 9), (14, 10), (15, 11), (15, 12), (15, 13), (16, 14), (16, 15), (16, 16))),
)
SIGNALS = ((12, 6), (19, 10))                          # the two calling lamps that light


def switchboard(frame):
    """frame None has every lamp dark; 0 and 1 are the lit frames."""
    c = canvas()
    c.rect(5, 2, 26, 3, 'wood_hi')                     # cornice
    c.rect(5, 3, 26, 3, 'wood')
    c.clear((5, 2), (26, 2))
    c.rect(6, 4, 25, 17, 'wood')                       # upper cabinet
    c.rect(6, 4, 6, 17, 'wood_hi')
    c.rect(25, 4, 25, 17, 'wood_dk')
    c.rect(7, 5, 24, 15, 'panel')                      # the jack field
    c.rect(7, 5, 24, 5, 'jack')
    c.rect(7, 15, 24, 15, 'panel_hi')
    c.rect(15, 6, 16, 14, 'panel_hi')                  # the two halves of the field
    for x in JACK_X:
        for y in (6, 10):                              # signal lamps over each pair of jacks
            c.px(x, y, 'sig_off')
        for y in (8, 12):                              # brass jack sleeves
            c.px(x, y, 'brass')
            c.px(x, y + 1, 'brass_dk')
        c.px(x, 14, 'brass_dk')                        # a bottom row of idle jacks
    if frame is not None:
        c.px(*SIGNALS[0], 'sig_on')
        c.px(*SIGNALS[1], 'sig_on' if frame == 0 else 'sig_dim')
    for name, pts in CORDS:                            # patch cords hang from their jacks to the shelf
        c.pts(name, *pts)
        c.px(pts[0][0], pts[0][1] - 1, 'plug')         # the plug seated in the jack
    c.rect(3, 18, 28, 18, 'wood_hi')                   # desk shelf
    c.rect(3, 19, 28, 19, 'wood')
    c.rect(3, 20, 28, 20, 'wood_dk')
    c.clear((3, 20), (28, 20))
    for x in (6, 12, 18, 24):                          # talk and ring keys
        c.px(x, 18, 'steel_hi')
        c.px(x, 19, 'steel_dk')
    for name, pts in CORDS:                            # where each cord drops through the shelf
        c.px(pts[-1][0], 17, name)
        c.px(pts[-1][0], 18, 'jack')
    for x in (22, 23):                                 # two idle plugs standing in their holes
        c.px(x + (x - 22), 17, 'brass')
        c.px(x + (x - 22), 16, 'plug')
    c.rect(6, 21, 25, 28, 'wood')                      # lower cabinet
    c.rect(6, 21, 25, 21, 'wood_sh')                   # shade under the shelf
    c.rect(6, 22, 6, 28, 'wood_hi')
    c.rect(25, 22, 25, 28, 'wood_dk')
    c.rect(8, 23, 23, 27, 'wood_dk')                   # inset panel
    c.rect(9, 24, 22, 26, 'wood')
    c.rect(9, 24, 22, 24, 'wood_sh')
    c.pts('cord_r', (12, 21), (12, 22), (12, 23), (12, 24), (13, 25),      # a spare cord looped under the shelf
          (14, 26), (15, 26), (16, 25), (17, 24), (17, 23), (17, 22), (17, 21))
    c.rect(6, 28, 25, 28, 'wood_sh')
    c.rect(6, 29, 8, 29, 'wood_dk')                    # feet
    c.rect(23, 29, 25, 29, 'wood_dk')
    c.rect(9, 29, 22, 29, 'shadow')
    return c.im


# ---- backbone router cabinet ----------------------------------------------------

CARD_Y = (12, 15, 18, 21)
BLINK = (('green', 'amber', 'green', 'green_dk'), ('green', 'green', 'green_dk', 'amber'),
         ('green_dk', 'green', 'amber', 'green'), ('amber', 'green_dk', 'green', 'green'))


def port_lamps(card, frame):
    """Three lamp colours for a line card; frame None is switched off."""
    if frame is None:
        return ['lamp_off'] * 3
    return [BLINK[(card + n) % 4][frame] for n in range(3)]


def cabinet(c, x0, x1, face):
    c.rect(x0, 1, x1, 2, 'r_top')                      # roof
    c.rect(x0, 1, x1, 1, 'r_hi')
    c.clear((x0, 1), (x1, 1))
    c.rect(x0, 3, x1, 28, face)
    c.rect(x0, 28, x1, 28, 'bb_dk')
    c.rect(x0, 29, x0 + 2, 29, 'shadow')               # feet
    c.rect(x1 - 2, 29, x1, 29, 'shadow')
    c.rect(x0 + 3, 30, x1 - 3, 30, 'shadow')


def backbone_south(frame):
    c = canvas()
    lit = frame is not None
    cabinet(c, 7, 24, 'bb')
    c.rect(7, 3, 7, 28, 'steel_dk')                    # steel rack rails
    c.rect(24, 3, 24, 28, 'steel_dk')
    c.pts('steel', (7, 3), (7, 4), (24, 3))
    c.rect(9, 4, 22, 5, 'case')                        # fan tray
    c.rect(9, 4, 22, 4, 'case_hi')
    for x in (10, 12, 14, 16):
        c.px(x, 5, 'slot')
    c.px(20, 5, 'green' if lit else 'lamp_off')
    c.rect(9, 7, 22, 10, 'case')                       # fibre patch panel
    c.rect(9, 7, 22, 7, 'case_hi')
    c.rect(9, 10, 22, 10, 'case_dk')
    for x in (10, 12, 14, 16, 18):                     # orange fibre couplers, two rows
        c.px(x, 8, 'fibre')
        c.px(x, 9, 'fibre_dk')
    c.pts('fibre_hi', (10, 8), (14, 8))
    c.rect(20, 8, 21, 8, 'fibre')                      # the trunk gathers at the panel's end
    c.rect(21, 9, 21, 22, 'fibre')                     # and runs down past the line cards
    c.rect(22, 10, 22, 22, 'fibre_dk')
    for i, y in enumerate(CARD_Y):                     # four line cards
        c.rect(9, y, 20, y + 1, 'case')
        c.rect(9, y, 20, y, 'case_hi')
        c.pts('steel', (8, y + 1), (23, y + 1))        # mounting screws
        for x in (10, 12):                             # empty sockets
            c.px(x, y + 1, 'slot')
        for n, name in enumerate(port_lamps(i, frame)):
            c.px(14 + n * 2, y + 1, name)
        c.px(20, y + 1, 'fibre')                       # a fibre tail into the card
    c.rect(9, 24, 22, 27, 'case')                      # power supply
    c.rect(9, 24, 22, 24, 'case_hi')
    c.rect(9, 27, 22, 27, 'case_dk')
    for x in (10, 12, 14, 16):
        c.rect(x, 25, x, 26, 'slot')
    c.px(19, 25, 'green' if lit else 'lamp_off')
    c.px(21, 25, 'green' if lit else 'lamp_off')
    c.px(20, 26, 'steel')
    return c.im


def backbone_north(frame):
    c = canvas()
    lit = frame is not None
    c.rect(18, 0, 19, 3, 'fibre')                      # the fibre trunk leaves through the roof
    c.rect(19, 0, 19, 3, 'fibre_dk')
    cabinet(c, 7, 24, 'bb_side')
    c.rect(17, 2, 20, 2, 'plug')                       # its gland
    c.rect(7, 3, 7, 28, 'bb_hi')
    c.rect(24, 3, 24, 28, 'bb_dk')
    c.rect(9, 4, 22, 27, 'bb')                         # rear door
    c.rect(9, 4, 22, 4, 'bb_hi')
    for x0 in (10, 16):                                # two exhaust fans
        c.rect(x0, 6, x0 + 5, 11, 'case')
        c.rect(x0 + 1, 7, x0 + 4, 10, 'slot')
        c.pts('case', (x0 + 1, 7), (x0 + 4, 7), (x0 + 1, 10), (x0 + 4, 10))
        c.rect(x0 + 2, 8, x0 + 3, 9, 'steel_dk')
        c.px(x0 + 2, 8, 'steel')
    for y in (14, 16, 18, 20):                         # louvres
        c.rect(10, y, 21, y, 'bb_dk')
        c.rect(10, y + 1, 21, y + 1, 'bb_hi')
    c.rect(18, 4, 19, 5, 'fibre')                      # the trunk comes down inside the door's cut-out
    c.px(19, 5, 'fibre_dk')
    c.rect(10, 23, 14, 26, 'case')                     # power inlet and its lamp
    c.rect(11, 24, 13, 25, 'slot')
    c.px(16, 24, 'green' if lit else 'lamp_off')
    c.rect(12, 26, 13, 30, 'lead')                     # mains lead
    c.rect(13, 27, 13, 30, 'lead_dk')
    c.px(23, 15, 'steel')                              # door handle
    c.px(23, 16, 'steel_dk')
    return c.im


def backbone_east(frame):
    c = canvas()
    lit = frame is not None
    cabinet(c, 8, 22, 'bb_side')
    c.rect(8, 3, 8, 28, 'bb_dk')                       # back edge
    c.rect(10, 5, 18, 26, 'bb')                        # side panel
    c.rect(10, 5, 18, 5, 'bb_hi')
    c.rect(10, 26, 18, 26, 'bb_dk')
    for y in (8, 10, 12):                              # vent slots
        c.rect(12, y, 16, y, 'bb_dk')
    c.pts('steel_dk', (10, 6), (18, 6), (10, 25), (18, 25))    # panel screws
    c.rect(21, 3, 22, 28, 'bb')                        # the front edge, seen at a slant
    c.rect(21, 3, 21, 28, 'steel_dk')
    c.rect(22, 28, 22, 28, 'bb_dk')
    c.px(22, 5, 'green' if lit else 'lamp_off')
    c.rect(22, 8, 22, 9, 'fibre')                      # the fibre panel shows on the edge
    c.rect(23, 9, 23, 22, 'fibre_dk')                  # and the trunk hangs just proud of it
    c.px(23, 9, 'fibre')
    for i, y in enumerate(CARD_Y):
        c.px(22, y + 1, port_lamps(i, frame)[0])
    c.px(22, 25, 'green' if lit else 'lamp_off')
    return c.im


def backbone(frame):
    east = backbone_east(frame)
    return [backbone_south(frame), backbone_north(frame), east, mirror(east)]


# ---- point-to-point microwave link ------------------------------------------------

def lattice(c, top, bottom=28):
    """A short lattice mast: two legs at x 13 and 18 with zigzag bracing."""
    zig = (0, 1, 2, 3, 2, 1)
    for y in range(top, bottom + 1):
        c.px(14 + zig[(y - top) % 6], y, 'steel_dk')
        if (y - top) % 6 == 0:
            c.rect(14, y, 17, y, 'steel_dk')           # rung
    c.rect(13, top, 13, bottom, 'steel')
    c.rect(18, top, 18, bottom, 'steel_dk')
    c.rect(11, bottom + 1, 20, bottom + 1, 'steel_dk')  # base plate
    c.pts('steel', (11, bottom + 1), (12, bottom + 1))
    c.rect(12, bottom + 2, 19, bottom + 2, 'shadow')


def drum_pixels(cy, r):
    cells = set()
    for y in range(S):
        for x in range(S):
            if (x - 15.5) ** 2 + (y - cy) ** 2 <= r * r:
                cells.add((x, y))
    return cells


def is_rim(cells, x, y):
    return any(n not in cells for n in ((x - 1, y), (x + 1, y), (x, y - 1), (x, y + 1)))


def radio_lamp(c, x, y, lit):
    c.px(x, y, 'green' if lit else 'lamp_off')


def dish_south(lit):
    c = canvas()
    lattice(c, 14)
    c.rect(12, 17, 19, 20, 'r_front')                  # radio unit on the mast under the drum
    c.rect(12, 17, 19, 17, 'r_hi')
    c.rect(12, 20, 19, 20, 'r_dk')
    c.px(14, 19, 'slot')
    radio_lamp(c, 17, 19, lit)
    cells = drum_pixels(8.5, 7.3)
    for x, y in sorted(cells):                         # the radome, facing us
        if is_rim(cells, x, y):
            c.px(x, y, 'ap_dk')
        elif y >= 13:
            c.px(x, y, 'ap_front')
        elif (x - 12.5) ** 2 + (y - 5.5) ** 2 <= 6:
            c.px(x, y, 'ap_hi')
        else:
            c.px(x, y, 'ap')
    for x, y in sorted(cells):                         # light on the upper rim of the shroud
        if is_rim(cells, x, y) and y <= 4:
            c.px(x, y, 'ap_front')
    c.rect(15, 8, 16, 9, 'ap_front')                   # maker's badge at the centre
    c.px(16, 9, 'ap_dk')
    return c.im


def dish_north(lit):
    c = canvas()
    cells = drum_pixels(8.5, 7.3)
    for x, y in sorted(cells):                         # the drum's dark back
        if is_rim(cells, x, y):
            c.px(x, y, 'ap_dk')
        elif y >= 12:
            c.px(x, y, 'ap_vent')
        else:
            c.px(x, y, 'ap_dk' if (x + y) % 9 == 0 else 'ap_front')
    for x, y in sorted(cells):
        if is_rim(cells, x, y) and y <= 4:
            c.px(x, y, 'ap')
    for i in range(4):                                 # stiffening ribs out from the hub
        c.pts('ap_dk', (11 - i, 5 - i // 2), (20 + i, 5 - i // 2), (11 - i, 11 + i // 2), (20 + i, 11 + i // 2))
    lattice(c, 12)
    c.rect(12, 5, 19, 11, 'r_front')                   # radio unit bolted to the hub
    c.rect(12, 5, 19, 5, 'r_hi')
    c.rect(12, 11, 19, 11, 'r_dk')
    c.rect(19, 6, 19, 11, 'r_dk')
    for x in (13, 15):                                 # cooling fins
        c.rect(x, 7, x, 9, 'r_dk')
    radio_lamp(c, 17, 7, lit)
    c.px(17, 9, 'slot')
    c.pts('lead', (16, 12), (16, 13), (15, 14), (15, 15), (15, 16))    # feeder cable down the mast
    return c.im


def dish_east(lit):
    c = canvas()
    lattice(c, 4)
    c.rect(8, 5, 12, 11, 'r_front')                    # radio unit on the back of the mast
    c.rect(8, 5, 12, 5, 'r_hi')
    c.rect(8, 11, 12, 11, 'r_dk')
    c.rect(8, 6, 8, 11, 'r_dk')
    radio_lamp(c, 10, 7, lit)
    c.px(10, 9, 'slot')
    c.pts('lead', (10, 12), (11, 13), (12, 14), (12, 15))
    c.rect(13, 6, 18, 10, 'steel_dk')                  # mounting bracket through the mast
    c.rect(13, 6, 18, 6, 'steel')
    c.rect(19, 3, 20, 13, 'ap_dk')                     # the drum's back pan
    c.rect(19, 5, 19, 11, 'ap_vent')
    c.clear((19, 3), (19, 13))
    c.rect(21, 1, 25, 15, 'ap_front')                  # shroud, seen edge on
    c.rect(21, 1, 25, 1, 'ap')
    c.rect(21, 2, 25, 2, 'ap_hi')
    c.rect(21, 14, 25, 15, 'ap_dk')
    c.rect(21, 1, 21, 15, 'ap_dk')
    c.clear((21, 1), (21, 15))
    c.rect(26, 2, 26, 14, 'ap')                        # the radome bulges toward the far station
    c.rect(27, 4, 27, 12, 'ap_hi')
    c.pts('ap_hi', (26, 3), (26, 4))
    c.pts('ap_front', (26, 13), (26, 14), (27, 11), (27, 12))
    return c.im


def microwave_dish(lit):
    east = dish_east(lit)
    return [dish_south(lit), dish_north(lit), east, mirror(east)]


# ---- passive reflector -------------------------------------------------------

def reflector_legs(c):
    for x in (7, 23):
        c.rect(x, 21, x + 1, 28, 'steel')
        c.rect(x + 1, 21, x + 1, 28, 'steel_dk')
        c.rect(x - 1, 29, x + 2, 29, 'steel_dk')       # foot plate
        c.rect(x - 1, 30, x + 2, 30, 'shadow')
    for i in range(7):                                 # cross bracing between the legs
        c.rect(9 + i * 2, 22 + i, 10 + i * 2, 22 + i, 'steel_dk')
        c.rect(21 - i * 2, 22 + i, 22 - i * 2, 22 + i, 'lead_dk')


def reflector_south():
    c = canvas()
    reflector_legs(c)
    c.rect(4, 3, 27, 20, 'steel')                      # the bright face
    c.rect(4, 3, 27, 3, 'steel_hi')
    c.rect(4, 3, 4, 20, 'steel_hi')
    c.rect(4, 20, 27, 20, 'steel_dk')
    c.rect(27, 4, 27, 20, 'steel_dk')
    c.rect(15, 4, 15, 19, 'steel_dk')                  # sheet seams
    c.rect(16, 4, 16, 19, 'steel_hi')
    c.rect(5, 11, 26, 11, 'steel_dk')
    c.rect(5, 12, 26, 12, 'steel_hi')
    for x0, y0, n in ((7, 9, 4), (19, 9, 5), (8, 18, 4), (20, 18, 4)):     # sky glinting off the sheets
        for i in range(n):
            c.px(x0 + i, y0 - i, 'steel_hi')
            c.px(x0 + i + 1, y0 - i, 'ap_hi')
    for x in (6, 13, 18, 25):                          # rivets
        for y in (5, 9, 14, 18):
            c.px(x, y, 'steel_dk')
    return c.im


def reflector_north():
    c = canvas()
    c.rect(4, 3, 27, 20, 'steel_dk')                   # the back of the sheets
    c.rect(4, 3, 27, 3, 'steel')
    c.rect(4, 20, 27, 20, 'lead_dk')
    c.rect(4, 3, 4, 20, 'steel')
    c.rect(27, 3, 27, 20, 'lead_dk')
    for i in range(8):                                 # diagonal stays in each bay
        c.pts('lead_dk', (6 + i, 5 + i), (25 - i, 5 + i), (9 + i, 13 + i * 6 // 8), (22 - i, 13 + i * 6 // 8))
    for y in (8, 15):                                  # horizontal stiffeners
        c.rect(5, y, 26, y, 'steel')
        c.rect(5, y + 1, 26, y + 1, 'lead_dk')
    for x in (7, 23):                                  # the legs run up the back as posts
        c.rect(x, 4, x + 1, 20, 'steel')
        c.rect(x + 1, 4, x + 1, 20, 'lead')
    reflector_legs(c)
    return c.im


def reflector_east():
    c = canvas()
    for i in range(12):                                # back stay from the panel down to the rear foot
        c.rect(15 - i * 6 // 11, 7 + i * 2, 15 - i * 6 // 11, 8 + i * 2, 'steel_dk')
    c.rect(10, 24, 17, 24, 'lead_dk')                  # tie between stay and leg
    c.rect(16, 12, 16, 12, 'steel_dk')
    c.rect(18, 21, 19, 28, 'steel')                    # the leg under the panel
    c.rect(19, 21, 19, 28, 'steel_dk')
    c.rect(17, 29, 20, 29, 'steel_dk')
    c.rect(8, 29, 11, 29, 'steel_dk')
    c.rect(17, 30, 20, 30, 'shadow')
    c.rect(8, 30, 11, 30, 'shadow')
    c.rect(17, 3, 17, 20, 'lead_dk')                   # the panel edge on: frame, sheet, bright face
    c.rect(18, 3, 18, 20, 'steel_dk')
    c.rect(19, 3, 19, 20, 'steel')
    c.rect(20, 3, 20, 20, 'steel_hi')
    c.rect(17, 3, 20, 3, 'steel')
    c.pts('ap_hi', (20, 5), (20, 6), (20, 7), (20, 13), (20, 14))
    c.rect(17, 20, 20, 20, 'lead_dk')
    c.pts('steel_dk', (18, 8), (18, 15))               # stiffener ends
    return c.im


def reflector():
    east = reflector_east()
    return [reflector_south(), reflector_north(), east, mirror(east)]


def states():
    """[(state, dirs, frames, delay)]; frames is a list of per-direction lists (S, N, E, W)."""
    return [
        ('mesh_ap_off', 1, [[mesh_ap(None)]], 0),
        ('mesh_ap', 1, [[mesh_ap(i)] for i in range(4)], 4),
        ('switchboard', 1, [[switchboard(None)]], 0),
        ('switchboard_lit', 1, [[switchboard(0)], [switchboard(1)]], 5),
        ('backbone_router_off', 4, [backbone(None)], 0),
        ('backbone_router', 4, [backbone(i) for i in range(4)], 2),
        ('microwave_dish_off', 4, [microwave_dish(False)], 0),
        ('microwave_dish', 4, [microwave_dish(True)], 0),
        ('reflector', 4, [reflector()], 0),
    ]


def preview(sts, out):
    """Review sheet: every state and direction at 4x on a neutral ground, every frame side by side, then 1x."""
    z, pad, gap = 4, 12, 10
    ground = (112, 112, 108, 255)
    tiles = []
    for name, dirs, frs, delay in sts:
        for d in range(dirs):
            label = name + ('' if dirs == 1 else ' ' + 'SNEW'[d])
            note = '' if len(frs) == 1 else '%d frames, %d ds' % (len(frs), delay)
            tiles.append((label, note, [fr[d] for fr in frs]))
    cell = S * z
    tile_w = 4 * (cell + 4) + S + gap
    block = 30 + cell + gap
    per_row = 4
    lines = -(-len(tiles) // per_row)
    img = Image.new('RGBA', (pad * 2 + per_row * tile_w, pad * 2 + lines * block), (46, 46, 50, 255))
    d = ImageDraw.Draw(img)
    for i, (label, note, frames) in enumerate(tiles):
        x0 = pad + (i % per_row) * tile_w
        y0 = pad + (i // per_row) * block
        d.text((x0, y0), label, fill='white')
        d.text((x0, y0 + 13), note, fill=(170, 170, 170, 255))
        for f, im in enumerate(frames):
            x = x0 + f * (cell + 4)
            d.rectangle((x, y0 + 28, x + cell - 1, y0 + 28 + cell - 1), fill=ground)
            img.alpha_composite(im.resize((cell, cell), Image.NEAREST), (x, y0 + 28))
        x = x0 + len(frames) * (cell + 4)              # the true size, as it is seen in game
        d.rectangle((x, y0 + 28, x + S - 1, y0 + 28 + S - 1), fill=ground)
        img.alpha_composite(frames[0], (x, y0 + 28))
    Path(out).parent.mkdir(parents=True, exist_ok=True)
    img.save(out)


if __name__ == '__main__':
    if '--check' in sys.argv:
        check(ROOT / DMI, states())
    else:
        write_sheet(ROOT / DMI, states())
    if '--preview' in sys.argv:
        preview(states(), sys.argv[sys.argv.index('--preview') + 1])
