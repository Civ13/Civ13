#!/usr/bin/env python3
"""The 1943 two-seat helicopter (Sikorsky R-4 pattern) as modular airframe tiles.

Every pixel is placed by this script from a fixed palette (Pillow only; the
olive drab, perspex, rotor and deck colours are the ones tests/sprites/
create_huey.py and scripts/draw_huey.py use). No external or generated art.

icons/obj/vehicles/r4_airframe.dmi, 32x32, 4 directions per state, laid out
like huey_airframe.dmi (scripts/draw_huey.py) so the same frame code can use it:
  r4_<column>_<row>        the hull seen from outside, columns 1-3, rows 1-5
  r4_<column>_<row>_floor  the deck seen from inside, rows 1-3 only
Row 1 is the nose and row 5 the end of the tail. Column 1 is the helicopter's
RIGHT (starboard) side: the east column when it faces north, the west column
when it faces south, exactly as "huey_1_1" is the Huey's right nose tile.
Each state holds BYOND's south, north, east, west frames; the helicopter is
painted nose up and quarter-turned, and the shading is worked out again for
each heading so the light stays on the upper left of the screen.
  row 1  the glazed nose
  row 2  the cockpit under its roof lights (inside: bare deck for two seats)
  row 3  the fabric-covered engine bay, the rotor pylon and mast on column 2,
         the main wheels on their outriggers on columns 1 and 3
  row 4  the tail boom (columns 1 and 3 are empty)
  row 5  the end of the boom with the tail rotor on its right side (the rotor
         stays inside column 2; columns 1 and 3 are empty)
Rows 4 and 5 have no floor states: the tail is the same from inside and out.

icons/obj/vehicles/r4_rotor.dmi, 160x160, 1 direction:
  rotor       1 frame, the three blades at rest
  rotor_spin  4 frames of 1 ds, looping: a faint disc with three blurred blades
  rotor_broken  1 frame, the rotor at rest with the blade over the right
              side snapped short: torn fabric, the bare spar sticking out
The hub is the centre of the sheet, so pixel offsets of -64 centre it on the
mast tile (r4_2_3).

Usage:
  python3 tests/sprites/create_r4_helicopter.py             write both sheets
  python3 tests/sprites/create_r4_helicopter.py --check     verify the committed sheets
  python3 tests/sprites/create_r4_helicopter.py --preview out.png
        4x review sheet: the assembled helicopter facing north and east, from
        outside and inside, rotor still and spinning, beside the Huey.
"""
import math
import sys
from pathlib import Path
from PIL import Image, ImageDraw
from PIL.PngImagePlugin import PngInfo

ROOT = Path(__file__).resolve().parents[2]
VEHICLES = ROOT / 'icons' / 'obj' / 'vehicles'
AIRFRAME = VEHICLES / 'r4_airframe.dmi'
ROTOR_SHEET = VEHICLES / 'r4_rotor.dmi'

T = 32
COLS, ROWS = 3, 5
ROOFED_ROWS = 3
W, H = COLS * T, ROWS * T          # 96 x 160, nose up
CX = (W - 1) / 2.0                 # the centre line runs between pixels 47 and 48
MAST_V = 2 * T + T / 2.0 - 0.5     # the mast: centre of row 3
ROTOR = 160
SPIN_FRAMES = 4

DIRS = ('S', 'N', 'E', 'W')        # BYOND's order for dirs = 4
TURN = {'N': None, 'S': Image.ROTATE_180, 'E': Image.ROTATE_270, 'W': Image.ROTATE_90}
# where the light (upper left of the screen) lies in the airframe's own axes
LIGHT = {'N': (-1, -1), 'S': (1, 1), 'E': (-1, 1), 'W': (1, -1)}

# palette (create_huey.py / draw_huey.py)
OUT = (20, 22, 16)
OD = [(150, 150, 94), (122, 124, 74), (98, 101, 60), (72, 76, 46), (48, 52, 33)]
GL = [(40, 60, 74), (78, 116, 138), (176, 212, 222)]
GREEN_PANE, GREEN_GLINT = (46, 104, 82), (110, 170, 140)
INSIDE, SILL = (26, 26, 22), (58, 60, 46)
SKID, SKID_LIT = (44, 46, 42), (92, 96, 90)
MESH, MESH2 = (128, 130, 118), (70, 72, 64)
SOOT, PIPE = (22, 20, 18), (98, 94, 86)
HUB, HUB_RING, HUB_LIT = (30, 32, 30), (58, 60, 54), (130, 132, 124)
YELLOW = (220, 186, 52)
BLADE, BLADE_LIT, BLADE_DARK = (44, 48, 40), (84, 88, 74), (28, 30, 26)
BLUR = (24, 26, 22)
DECK1, DECK2, DECK3 = (78, 76, 60), (66, 64, 50), (54, 53, 42)
GRASS, GRASS2 = (96, 120, 72), (88, 112, 66)


def smooth(t):
    return t * t * (3 - 2 * t)


def hull_half_width(v):
    """Half the width of the fuselage seen from above, nose (5) to tail (153)."""
    if v < 5 or v > 153:
        return None
    if v < 30:
        t = (30 - v) / 25.0
        return 28 * (1 - t ** 2.4) ** (1 / 2.4)
    if v <= 72:
        return 28.0
    if v <= 102:
        return 28 + (6.5 - 28) * smooth((v - 72) / 30.0)
    if v <= 146:
        return 6.5 + (3.5 - 6.5) * (v - 102) / 44.0
    return 3.5 + (2.0 - 3.5) * (v - 146) / 7.0


def in_hull(x, y):
    if not (0 <= x < W and 0 <= y < H):
        return False
    hw = hull_half_width(y)
    return hw is not None and abs(x - CX) <= hw


def od(n, light, base=2, gain=2.2):
    """Olive drab for a surface leaning toward n: lighter when it faces the light."""
    d = (n[0] * light[0] + n[1] * light[1]) / math.sqrt(2)
    return OD[max(0, min(4, base - int(round(d * gain))))]


def hull_normal(u, v):
    hw = hull_half_width(v)
    nx = math.copysign((abs(u) / hw) ** 3, u) if hw else 0.0
    ny = -(((30 - v) / 25.0) ** 2.5) if v < 30 else 0.0
    if v > 146:
        ny = ((v - 146) / 7.0) ** 2
    return nx, ny


def rim(x, y, n):
    """True within n pixels of the hull's outline."""
    for dy in range(-n, n + 1):
        for dx in range(-n, n + 1):
            if not in_hull(x + dx, y + dy):
                return True
    return False


def glass(x, y):
    s = (x + y) % 11
    if s == 3 and y < 20 and x < 44:
        return GL[2]
    if s in (2, 3, 4):
        return GL[1]
    return GL[0]


def hull_pixel(x, y, light, inside):
    """One pixel of the fuselage, or None outside it."""
    if not in_hull(x, y):
        return None
    u, v = x - CX, y
    au = abs(u)
    hw = hull_half_width(v)
    if not (in_hull(x - 1, y) and in_hull(x + 1, y) and in_hull(x, y - 1) and in_hull(x, y + 1)):
        return OUT
    n = hull_normal(u, v)
    skin = od(n, light)

    if inside and v < ROOFED_ROWS * T - 3 and not rim(x, y, 3):
        # ---- the deck, roof off ----
        if v < 16:
            # the chin glazing below the pilots' feet stays
            if au < 1 or (v in (11, 12) and au < 18):
                return od(n, light, 3)
            return glass(x, y)
        if v < 21:
            # the instrument panel on its pedestal
            if au <= 11:
                if v in (17, 18) and int(au) in (2, 6, 9):
                    return YELLOW if int(au) == 6 else MESH
                return INSIDE
            return DECK3 if v == 16 else DECK1
        if v in (63, 64):
            return SILL                              # the firewall sill
        if v > 64:
            # the engine bay: darker plate with the tube frame showing
            m = (math.hypot(u, v - MAST_V))
            if 4.5 <= m < 6.5:
                return HUB_RING                      # the mast foot
            if m < 4.5:
                return HUB
            if abs(au - (v - 64) * 0.75) < 0.8 or abs(au - (94 - v) * 0.75) < 0.8:
                return MESH2
            if x % 12 == 0 or y % 16 == 0:
                return INSIDE
            return DECK3 if (x % 12 == 1 or y % 16 == 1) else DECK2
        if x % 12 == 0 or y % 16 == 0:
            return DECK3
        if x % 12 == 1 or y % 16 == 1:
            return DECK2
        return DECK1

    # ---- the hull from outside ----
    if v < 35:
        # the glazed nose: perspex in an olive frame
        if rim(x, y, 2):
            return skin
        if au < 1:
            return od(n, light, 3)                   # the centre post
        if v in (15, 16, 25):
            return od(n, light, 3)                   # the cross bars
        if 13 <= au < 14:
            return od(n, light, 3)                   # the side posts
        return glass(x, y)
    if v < 64:
        # the cockpit roof with a roof light over each seat
        if 41 <= v <= 54 and 5 <= au <= 21:
            if v in (41, 54) or int(au) in (5, 21):
                return OD[4]
            return GREEN_GLINT if (x + y) % 9 == 2 else GREEN_PANE
        if v in (35, 36):
            return od(n, light, 1)                   # the windscreen header
        if v == 63:
            return OD[3]                             # the seam with the engine bay
        if v in (42, 43, 44, 56, 57, 58) and hw - au < 3.5:
            return OD[4]                             # the door hinges
        return skin
    # the rotor pylon: a faired hump around the mast
    pu, pv = u / 9.0, (v - (MAST_V - 1)) / 15.0
    pd = pu * pu + pv * pv
    if v < 100 and pd <= 1.0:
        if pd > 0.80:
            return OD[4] if (pu * light[0] + pv * light[1]) < 0 else OD[0]
        if math.hypot(u, v - MAST_V) < 3.6:
            return HUB
        if 66 <= v <= 67 and au < 5:
            return SOOT                              # the cooling air intake
        if v in (86, 88, 90) and au < 4:
            return OD[4]                             # louvres
        return od((pu, pv), light, 1, 1.6)
    if v < 96:
        # fabric over the engine bay: the stringers show through
        if abs(au - hw * 0.55) < 0.5:
            return od(n, light, 3)
        if v in (72, 73) and hw * 0.55 < au:
            return od(n, light, 3)                   # the engine access panel
        return skin
    # the tail boom: a ridge down the middle and a rib every 8px
    if int(v) % 8 == 4 and v < 150:
        return od(n, light, 3)
    if au < 1:
        return od(n, light, 1)
    return skin


def gear_pixels(light):
    """The main wheels on their outriggers and the tail rotor: {(x, y): colour}."""
    px = {}
    for side in (-1, 1):
        wx = CX + side * 36.5                        # the wheel's centre line
        for (u0, v0) in ((side * 26.0, 68.0), (side * 22.0, 80.0)):
            steps = 40
            for i in range(steps + 1):
                t = i / float(steps)
                x = CX + u0 + (wx - CX - u0) * t
                y = v0 + (73.0 - v0) * t
                for dy in (0, 1):
                    px[(int(round(x)), int(round(y)) + dy)] = SKID if dy else SKID_LIT
        x0 = int(round(wx - 2))
        for y in range(68, 79):
            for x in range(x0, x0 + 5):
                edge = y in (68, 78) or x in (x0, x0 + 4)
                corner = y in (68, 78) and x in (x0, x0 + 4)
                if corner:
                    continue
                lit = (x == x0 + 1) if light[0] < 0 else (x == x0 + 3)
                px[(x, y)] = OUT if edge else (SKID_LIT if lit else SKID)
    # the tail rotor stands on edge on the right of the boom, so it is a line from above
    for y in range(129, 156):
        px[(54, y)] = BLADE_DARK
        if 131 <= y <= 153:
            px[(55, y)] = BLADE_LIT if light[0] > 0 else BLADE
    for y in (141, 142, 143):
        for x in (52, 53, 54, 55):
            px[(x, y)] = HUB_LIT if (y == 142 and x in (53, 54)) else HUB
    return px


def paint(heading, inside):
    """The whole helicopter, nose up, lit for the heading it will be turned to."""
    light = LIGHT[heading]
    im = Image.new('RGBA', (W, H), (0, 0, 0, 0))
    px = im.load()
    for (x, y), c in gear_pixels(light).items():
        px[x, y] = c + (255,)
    for y in range(H):
        for x in range(W):
            c = hull_pixel(x, y, light, inside)
            if c is not None:
                px[x, y] = c + (255,)
    # the exhaust stub on the left of the engine bay
    for y in range(84, 90):
        hw = hull_half_width(y)
        x = int(math.floor(CX - hw)) - 1
        px[x, y] = (PIPE if y < 88 else SOOT) + (255,)
        px[x - 1, y] = (SOOT if y in (84, 89) else PIPE) + (255,)
    return im


def turned(im, heading):
    t = TURN[heading]
    return im if t is None else im.transpose(t)


def tile_box(c, r):
    """Where tile (column, row) lies in the nose-up painting: column 1 is the right side."""
    return ((COLS - c) * T, (r - 1) * T, (COLS - c + 1) * T, r * T)


def build_airframe():
    outside = {d: paint(d, False) for d in DIRS}
    deck = {d: paint(d, True) for d in DIRS}
    states = []
    for r in range(1, ROWS + 1):
        for c in range(1, COLS + 1):
            box = tile_box(c, r)
            states.append(('r4_%d_%d' % (c, r), [turned(outside[d].crop(box), d) for d in DIRS], None))
            if r <= ROOFED_ROWS:
                states.append(('r4_%d_%d_floor' % (c, r), [turned(deck[d].crop(box), d) for d in DIRS], None))
    return states, outside, deck


# ---- the main rotor ----

def hub(d):
    c = ROTOR / 2.0
    d.ellipse([c - 5.5, c - 5.5, c + 4.5, c + 4.5], fill=HUB + (255,))
    d.ellipse([c - 3.5, c - 3.5, c + 2.5, c + 2.5], fill=HUB_RING + (255,))
    d.ellipse([c - 1.5, c - 1.5, c + 0.5, c + 0.5], fill=HUB_LIT + (255,))


def rotor_still():
    """Three fabric blades at rest: one trailing aft beside the boom, two clear of the nose."""
    im = Image.new('RGBA', (ROTOR, ROTOR), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    c = ROTOR / 2.0 - 0.5
    r = ROTOR / 2.0 - 3
    for k in range(3):
        a = math.radians(115 + 120 * k)
        ca, sa = math.cos(a), math.sin(a)

        def at(along, across):
            return (c + ca * along - sa * across, c + sa * along + ca * across)

        d.polygon([at(5, -1.2), at(14, -2.6), at(r, -2.2), at(r, 2.2), at(14, 2.6), at(5, 1.2)], fill=BLADE + (255,))
        d.line([at(14, -2.6), at(r, -2.2)], fill=BLADE_LIT + (255,), width=1)
        d.line([at(14, 2.6), at(r, 2.2)], fill=BLADE_DARK + (255,), width=1)
        d.line([at(4, 0), at(14, 0)], fill=HUB_RING + (255,), width=2)       # the blade root spar
    hub(d)
    return im


def rotor_broken():
    """rotor_still() with the third blade broken off at two fifths of its
    span: a jagged fabric edge, the steel spar bare beyond it and a strip of
    fabric trailing from the break."""
    im = Image.new('RGBA', (ROTOR, ROTOR), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    c = ROTOR / 2.0 - 0.5
    r = ROTOR / 2.0 - 3
    for k in range(3):
        a = math.radians(115 + 120 * k)
        ca, sa = math.cos(a), math.sin(a)

        def at(along, across):
            return (c + ca * along - sa * across, c + sa * along + ca * across)

        if k == 2:
            e = r * 0.40
            d.polygon([at(5, -1.2), at(14, -2.6), at(e + 3, -2.5), at(e, -1.0), at(e + 2, 0.2),
                       at(e - 2, 1.2), at(e + 1, 2.5), at(14, 2.6), at(5, 1.2)], fill=BLADE + (255,))
            d.line([at(14, -2.6), at(e + 3, -2.5)], fill=BLADE_LIT + (255,), width=1)
            d.line([at(14, 2.6), at(e + 1, 2.5)], fill=BLADE_DARK + (255,), width=1)
            d.line([at(e, 0), at(e + 9, 0.4)], fill=HUB_LIT + (255,), width=1)   # the bare spar
            d.point([at(e + 10, 0.6), at(e + 11, 1.2)], fill=HUB_RING + (255,))
            # a strip of torn fabric hanging from the trailing edge
            d.line([at(e + 1, 2.5), at(e + 5, 6.0), at(e + 6, 10.0)], fill=BLADE + (255,), width=2)
            d.point([at(e + 6, 11.0), at(e + 7, 12.0)], fill=BLADE_LIT + (255,))
        else:
            d.polygon([at(5, -1.2), at(14, -2.6), at(r, -2.2), at(r, 2.2), at(14, 2.6), at(5, 1.2)],
                      fill=BLADE + (255,))
            d.line([at(14, -2.6), at(r, -2.2)], fill=BLADE_LIT + (255,), width=1)
            d.line([at(14, 2.6), at(r, 2.2)], fill=BLADE_DARK + (255,), width=1)
        d.line([at(4, 0), at(14, 0)], fill=HUB_RING + (255,), width=2)       # the blade root spar
    hub(d)
    return im


def rotor_spin(frame):
    im = Image.new('RGBA', (ROTOR, ROTOR), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    c = ROTOR / 2.0 - 0.5
    r = ROTOR / 2.0 - 3
    d.ellipse([c - r, c - r, c + r, c + r], fill=BLUR + (26,))
    d.ellipse([c - r, c - r, c + r, c + r], outline=BLUR + (64,), width=2)
    base = math.radians(frame * 120.0 / SPIN_FRAMES)
    for k in range(3):
        a = base + k * 2 * math.pi / 3
        for spread, alpha in ((0.13, 52), (0.06, 84)):
            pts = [(c, c)]
            for t in (a - spread, a, a + spread):
                pts.append((c + math.cos(t) * r, c + math.sin(t) * r))
            d.polygon(pts, fill=BLUR + (alpha,))
    hub(d)
    return im


def build_rotor():
    return [('rotor', [rotor_still()], None),
            ('rotor_spin', [rotor_spin(i) for i in range(SPIN_FRAMES)], 'anim'),
            ('rotor_broken', [rotor_broken()], None)]


# ---- DMI in and out ----

def describe(states, size):
    desc = ['# BEGIN DMI', 'version = 4.0', '\twidth = %d' % size, '\theight = %d' % size]
    for name, frames, kind in states:
        if kind == 'anim':
            desc += ['state = "%s"' % name, '\tdirs = 1', '\tframes = %d' % len(frames),
                     '\tdelay = ' + ','.join('1' for _ in frames)]
        else:
            desc += ['state = "%s"' % name, '\tdirs = %d' % len(frames), '\tframes = 1']
    desc.append('# END DMI')
    return '\n'.join(desc) + '\n'


def write_dmi(states, path, size, cols):
    n = sum(len(f) for _, f, _ in states)
    rows = (n + cols - 1) // cols
    sheet = Image.new('RGBA', (cols * size, rows * size), (0, 0, 0, 0))
    i = 0
    for _, frames, _ in states:
        for f in frames:
            sheet.paste(f, ((i % cols) * size, (i // cols) * size))
            i += 1
    info = PngInfo()
    info.add_text('Description', describe(states, size), zip=True)
    sheet.save(path, format='PNG', pnginfo=info, optimize=True)


def read_cells(path, size):
    """{state: [frames]} of a DMI whose states all have dirs x frames cells."""
    im = Image.open(path)
    desc = im.info['Description']
    im = im.convert('RGBA')
    per_row = im.width // size
    out, i, name, dirs = {}, 0, None, 1
    for line in desc.splitlines():
        line = line.strip()
        if line.startswith('state'):
            name = line.split('=', 1)[1].strip().strip('"')
        elif line.startswith('dirs'):
            dirs = int(line.split('=')[1])
        elif line.startswith('frames'):
            cells = []
            for _ in range(dirs * int(line.split('=')[1])):
                x, y = (i % per_row) * size, (i // per_row) * size
                cells.append(im.crop((x, y, x + size, y + size)))
                i += 1
            out[name] = cells
    return out, desc


AIRFRAME_COLS, ROTOR_COLS = 16, 5


def check_sheet(path, states, size):
    problems = []
    if not path.exists():
        return ['%s is missing' % path.relative_to(ROOT)]
    cells, desc = read_cells(path, size)
    if desc != describe(states, size):
        problems.append('%s: metadata differs from this script' % path.name)
    for name, frames, _ in states:
        got = cells.get(name)
        if got is None or len(got) != len(frames):
            problems.append('%s: %s missing or has the wrong frame count' % (path.name, name))
        elif any(a.tobytes() != b.tobytes() for a, b in zip(got, frames)):
            problems.append('%s: %s pixels differ from this script' % (path.name, name))
    return problems


def design_problems(states, rotor):
    """What the frame code relies on, checked on the drawn art itself."""
    problems = []
    by = {n: f for n, f, _ in states}
    want = []
    for r in range(1, ROWS + 1):
        for c in range(1, COLS + 1):
            want.append('r4_%d_%d' % (c, r))
            if r <= ROOFED_ROWS:
                want.append('r4_%d_%d_floor' % (c, r))
    if [n for n, _, _ in states] != want:
        problems.append('airframe state list is not the 3x5 layout')
    for name, frames in by.items():
        if len(frames) != 4 or any(f.size != (T, T) for f in frames):
            problems.append('%s is not four 32x32 frames' % name)
        for f in frames:
            if set(f.getchannel('A').tobytes()) - {0, 255}:
                problems.append('%s has soft alpha' % name)
                break
        # the four frames are quarter turns of one outline
        north = f_alpha = frames[1].getchannel('A')
        for d, f in zip(DIRS, frames):
            if turned(north, d).tobytes() != f.getchannel('A').tobytes():
                problems.append('%s: the %s frame is not a turn of the north frame' % (name, d))
        del f_alpha
    # the tail stays inside column 2
    for r in (4, 5):
        for c in (1, 3):
            if any(f.getbbox() for f in by['r4_%d_%d' % (c, r)]):
                problems.append('r4_%d_%d should be empty' % (c, r))
        if not by['r4_2_%d' % r][1].getbbox():
            problems.append('r4_2_%d is empty' % r)
    for r in range(1, ROOFED_ROWS + 1):
        for c in range(1, COLS + 1):
            if not by['r4_%d_%d' % (c, r)][1].getbbox():
                problems.append('r4_%d_%d is empty' % (c, r))
    # the tail rotor is on the helicopter's right: east of the centre line when facing north
    fin = by['r4_2_5'][1]
    lit = [x for y in range(T) for x in range(T) if fin.getpixel((x, y))[3]]
    if not (max(lit) - 15.5 > 15.5 - min(lit)):
        problems.append('the tail rotor is not on the right side')
    for name, frames, _ in rotor:
        for f in frames:
            if f.size != (ROTOR, ROTOR):
                problems.append('%s is not %dpx' % (name, ROTOR))
            # the hub sits on the centre of the sheet (three blades at rest have no centred outline)
            h = ROTOR // 2
            if any(f.getpixel((x, y))[3] != 255 for x in (h - 2, h - 1, h) for y in (h - 2, h - 1, h)):
                problems.append('%s: the hub is not on the centre of the sheet' % name)
            box = f.getbbox()
            if name == 'rotor_spin' and (abs((box[0] + box[2]) - ROTOR) > 2 or abs((box[1] + box[3]) - ROTOR) > 2):
                problems.append('%s: the disc is not centred on its sheet' % name)
    return problems


# ---- preview ----

def assemble(cells, prefix, rows, roofed, heading, inside):
    """The helicopter put together from its tile states, as the game lays them out."""
    d = DIRS.index(heading)
    w, h = COLS * T, rows * T
    north = Image.new('RGBA', (w, h), (0, 0, 0, 0))
    size = (w, h) if heading in ('N', 'S') else (h, w)
    out = Image.new('RGBA', size, (0, 0, 0, 0))
    for r in range(1, rows + 1):
        for c in range(1, COLS + 1):
            name = '%s_%d_%d' % (prefix, c, r)
            if inside and r <= roofed:
                name += '_floor'
            x, y = (COLS - c) * T, (r - 1) * T
            if heading == 'S':
                x, y = w - T - x, h - T - y
            elif heading == 'E':
                x, y = h - T - y, x
            elif heading == 'W':
                x, y = y, w - T - x
            out.alpha_composite(cells[name][d], (x, y))
    del north
    return out


def mast_xy(rows, mast_row, heading):
    """Top-left pixel of the mast tile (column 2) in an assembled picture."""
    w, h = COLS * T, rows * T
    x, y = T, (mast_row - 1) * T
    if heading == 'S':
        return w - T - x, h - T - y
    if heading == 'E':
        return h - T - y, x
    if heading == 'W':
        return y, w - T - x
    return x, y


def preview(out):
    r4, _ = read_cells(AIRFRAME, T)
    r4_rotor, _ = read_cells(ROTOR_SHEET, ROTOR)
    huey, _ = read_cells(VEHICLES / 'huey_airframe.dmi', T)
    huey_rotor, _ = read_cells(VEHICLES / 'huey_rotor.dmi', 224)
    cell = 232
    shots = [
        # (cells, prefix, rows, roofed, mast row, rotor cells, rotor size, heading, inside, rotor state, frame)
        (r4, 'r4', 5, 3, 3, r4_rotor, ROTOR, 'N', False, 'rotor', 0),
        (r4, 'r4', 5, 3, 3, r4_rotor, ROTOR, 'N', False, 'rotor_spin', 0),
        (r4, 'r4', 5, 3, 3, r4_rotor, ROTOR, 'N', True, 'rotor', 0),
        (huey, 'huey', 7, 4, 4, huey_rotor, 224, 'N', False, 'rotor', 0),
        (r4, 'r4', 5, 3, 3, r4_rotor, ROTOR, 'E', False, 'rotor', 0),
        (r4, 'r4', 5, 3, 3, r4_rotor, ROTOR, 'E', False, 'rotor_spin', 1),
        (r4, 'r4', 5, 3, 3, r4_rotor, ROTOR, 'E', True, 'rotor_spin', 2),
        (huey, 'huey', 7, 4, 4, huey_rotor, 224, 'E', True, 'rotor_spin', 0),
    ]
    bg = Image.new('RGBA', (cell * 4, cell * 2), GRASS + (255,))
    px = bg.load()
    for y in range(bg.height):
        for x in range(bg.width):
            if (x // T + y // T) % 2:
                px[x, y] = GRASS2 + (255,)
    for i, (cells, prefix, rows, roofed, mast_row, rotor_cells, rsize, heading, inside, rstate, frame) in enumerate(shots):
        body = assemble(cells, prefix, rows, roofed, heading, inside)
        mx, my = mast_xy(rows, mast_row, heading)
        # put the mast tile on the checker grid in the middle of the cell
        ox = (i % 4) * cell + (cell // 2 // T) * T - mx
        oy = (i // 4) * cell + (cell // 2 // T) * T - my
        bg.alpha_composite(body, (ox, oy))
        off = -(rsize - T) // 2                      # -64 for the R-4, -96 for the Huey
        layer = Image.new('RGBA', bg.size, (0, 0, 0, 0))
        layer.paste(rotor_cells[rstate][frame], (ox + mx + off, oy + my + off))
        bg.alpha_composite(layer)
    bg.resize((bg.width * 4, bg.height * 4), Image.NEAREST).convert('RGB').save(out)


def main():
    states, _, _ = build_airframe()
    rotor = build_rotor()
    problems = design_problems(states, rotor)
    if '--check' in sys.argv:
        problems += check_sheet(AIRFRAME, states, T)
        problems += check_sheet(ROTOR_SHEET, rotor, ROTOR)
        for p in problems:
            print('FAIL: %s' % p)
        if problems:
            return 1
        print('ok: %s (%d states) and %s (%d states) match this script'
              % (AIRFRAME.relative_to(ROOT), len(states), ROTOR_SHEET.relative_to(ROOT), len(rotor)))
        return 0
    if '--preview' in sys.argv:
        out = sys.argv[sys.argv.index('--preview') + 1]
        preview(out)
        print('wrote %s' % out)
        return 0
    for p in problems:
        print('FAIL: %s' % p)
    if problems:
        return 1
    write_dmi(states, AIRFRAME, T, AIRFRAME_COLS)
    write_dmi(rotor, ROTOR_SHEET, ROTOR, ROTOR_COLS)
    print('wrote %d airframe states and %d rotor states' % (len(states), len(rotor)))
    return 0


if __name__ == '__main__':
    sys.exit(main())
