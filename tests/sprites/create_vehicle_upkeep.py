"""Hand-placed worn-state overlays for the three small vehicles that take
upkeep: the bicycle, the motorcycle and the simple carriage. Each overlay
is drawn over the vehicle's own sprite when one of its parts has dropped
below half condition, so every state is the vehicle's size and has the
vehicle's four directions in BYOND order (S, N, E, W), and is transparent
everywhere except the wear itself.

vehicle_upkeep.dmi (32x32), over icons/obj/vehicles/bicycle.dmi "bicycle"
and icons/obj/vehicles/vehicleparts.dmi "motorcycle":

    bike_wheels_worn   dull bald patches, a thread of canvas showing and a
                       flat spot under the rear tyre
    bike_chain_worn    the chain run rusted orange-brown and hanging slack
    bike_frame_worn    bare-metal scuffs and rust spots on the frame tubes
    moto_wheels_worn   bald tread, canvas showing, a flat spot under the
                       rear tyre
    moto_tank_leak     a dark wet run from the bottom of the fuel tank and
                       a falling drop; two frames, delay 4,4

vehicle_upkeep96.dmi (96x96), over icons/obj/vehicles/vehicles96x96.dmi
"simple_carriage" (seen from straight above):

    carriage_wheels_worn   every wheel differently: a spoke band gone or
                           split, splintered chips out of the rim, cracks
                           across the felloe, rust on the iron tyre, a lost
                           hub cap
    carriage_harness_worn  the two traces buckled to the front board and
                           led down to the drawbar: one with a rawhide
                           patch stitched over it, the other frayed down
                           to a few strands, loose ends at the collar

Every pixel is placed by this script (Pillow only). Colours come from the
sprites the overlays lie on (the bicycle's tyre, steel and saddle leather,
the motorcycle's rubber greys, the carriage's timber and iron, the
motorcycle's cream) and
from the bald rubber, canvas cord, rust and fuel colours of
create_vehicle_maintenance.py. No external or generated artwork.

The east and west views of the bicycle and the motorcycle are mirror
images of each other in the base art, so the west overlay is the east one
mirrored. The carriage is the same body turned, so its harness is drawn
once for the south view and turned for the others; its wheels are placed
wheel by wheel.

    python3 create_vehicle_upkeep.py --out <dir> [--repo <Civ13 checkout>]
                                     [--renders <dir>]

writes <dir>/vehicle_upkeep.dmi and <dir>/vehicle_upkeep96.dmi. With --repo
it also checks that every overlay pixel that should lie on the vehicle does
so, and with --renders writes 4x review pictures (one per vehicle and a
contact sheet) of each vehicle plain and with all its worn overlays on.
Released under Civ13 AGPL-3.0.
"""
import argparse
import re
from pathlib import Path
from PIL import Image, ImageDraw, PngImagePlugin

COLUMNS = 4
DIRNAMES = ('S', 'N', 'E', 'W')

# bicycle (bicycle.dmi): tyre, steel shade, steel, saddle leather shade
BK_TYRE, BK_STEEL_D, BK_STEEL, BK_LEATHER_D = (34, 34, 38), (120, 124, 132), (150, 152, 158), (74, 46, 26)
BK_DULL, BK_BALD = (66, 68, 74), (92, 94, 100)
# motorcycle (vehicleparts.dmi): rubber greys
MC_TYRE, MC_TREAD = (26, 26, 26), (68, 68, 68)
# worn rubber, canvas, rust and fuel of create_vehicle_maintenance.py
BALD, CORD, CRACK = (88, 92, 92), (150, 132, 100), (12, 14, 15)
RUST, RUST_D, RUST_L = (120, 76, 44), (88, 56, 34), (160, 96, 46)
FUEL, FUEL_E, SHEEN = (104, 78, 30), (60, 43, 16), (186, 156, 76)
WET = (22, 16, 8)
# carriage (vehicles96x96.dmi simple_carriage): timber dark to pale, iron, wheel outline
W_DK, W_SHADE, W_MID, W_PALE, W_SPLINTER = (52, 34, 20), (98, 66, 40), (134, 92, 48), (188, 150, 113), (206, 158, 96)
IRON_D, OUTLINE = (72, 76, 86), (28, 30, 36)
IRON = (112, 118, 128)
LEATHER = (104, 74, 40)
# rawhide (the cream of the motorcycle's headlamp glass)
HIDE, HIDE_D = (199, 192, 158), (188, 180, 139)


class Frame:
    def __init__(self, size=32):
        self.size = size
        self.px = {}

    def put(self, x, y, c, a=255):
        if 0 <= x < self.size and 0 <= y < self.size:
            self.px[(x, y)] = (c[0], c[1], c[2], a)

    def pts(self, c, *points, a=255):
        for x, y in points:
            self.put(x, y, c, a)

    def over(self, other):
        self.px.update(other.px)
        return self

    def moved(self, fn):
        """A copy with every pixel moved by fn(x, y) -> (x, y)."""
        g = Frame(self.size)
        for (x, y), c in self.px.items():
            nx, ny = fn(x, y)
            g.put(nx, ny, c[:3], c[3])
        return g

    def mirrored(self):
        return self.moved(lambda x, y: (self.size - 1 - x, y))

    def image(self):
        im = Image.new('RGBA', (self.size, self.size), (0, 0, 0, 0))
        for (x, y), c in self.px.items():
            im.putpixel((x, y), c)
        return im


def four(south, north, east):
    """S, N, E and the mirrored W."""
    return [south, north, east, east.mirrored()]


# ---------------------------------------------------------------- bicycle

def bike_wheels_worn():
    """Tyres x15..16 end on (S, N); in the side view the rear wheel is the
    ring x2..14 and the front one x17..29, both y19..31."""
    s = Frame()
    s.pts(BK_DULL, (15, 21), (16, 24), (15, 27), (16, 28))
    s.pts(BK_BALD, (16, 22), (15, 25))
    s.pts(CORD, (16, 29), a=230)
    s.pts(BK_TYRE, (14, 31), (17, 31))          # squashed flat on the ground
    s.pts(BK_DULL, (15, 31), (16, 31))
    n = Frame()
    n.pts(BK_DULL, (16, 20), (15, 23), (16, 27), (15, 29))
    n.pts(BK_BALD, (15, 21), (16, 24))
    n.pts(CORD, (15, 28), a=230)
    n.pts(BK_TYRE, (14, 31), (17, 31))
    n.pts(BK_DULL, (15, 31), (16, 31))
    e = Frame()
    # rear tyre: bald on the tread, flat where it meets the ground
    e.pts(BK_DULL, (2, 23), (2, 24), (3, 27), (4, 21), (9, 19), (10, 19), (13, 23), (12, 29), (5, 29))
    e.pts(BK_BALD, (2, 25), (8, 19), (13, 27))
    e.pts(CORD, (4, 28), a=230)
    e.pts(BK_TYRE, (5, 31), (11, 31))
    e.pts(BK_DULL, (6, 31), (7, 31), (8, 31), (9, 31), (10, 31))
    # front tyre
    e.pts(BK_DULL, (29, 23), (29, 24), (28, 28), (24, 19), (25, 19), (19, 22), (20, 29), (27, 21),
          (22, 31), (23, 31))
    e.pts(BK_BALD, (29, 26), (26, 20), (18, 27), (24, 31))
    e.pts(CORD, (27, 29), a=230)
    return four(s, n, e)


def bike_chain_worn():
    """The chain runs from the chainwheel (x15..17, y25) back to the rear
    hub (x8, y25) under the chain stay; worn, it hangs slack."""
    e = Frame()
    for i, p in enumerate(((8, 26), (9, 26), (10, 27), (11, 27), (12, 27), (13, 26), (14, 26))):
        e.put(p[0], p[1], RUST_L if i % 2 == 0 else RUST)
    e.pts(RUST_D, (7, 25), (15, 25))            # sprocket and chainwheel teeth
    e.pts(RUST, (16, 25))
    s = Frame()                                  # chain side is the viewer's left
    s.pts(RUST_L, (13, 25))
    s.pts(RUST, (13, 24), (13, 27))
    n = Frame()                                  # and the viewer's right from behind
    n.pts(RUST_L, (18, 24))
    n.pts(RUST, (18, 25), (18, 27))
    return four(s, n, e)


def bike_frame_worn():
    e = Frame()
    e.pts(BK_STEEL, (19, 18), (15, 19), (12, 25))          # paint rubbed to bare metal
    e.pts(BK_STEEL_D, (14, 21), (18, 22))
    e.pts(RUST, (17, 18), (14, 23), (10, 25), (11, 21), (19, 21))
    e.pts(RUST_D, (16, 19), (14, 22), (9, 25), (10, 23), (17, 23))
    s = Frame()
    s.pts(BK_STEEL, (16, 16))
    s.pts(RUST, (15, 18), (14, 18))
    s.pts(RUST_D, (17, 19), (15, 15))
    n = Frame()
    n.pts(BK_STEEL, (17, 20), (14, 25))
    n.pts(RUST, (14, 21), (17, 24), (15, 14), (14, 28))
    n.pts(RUST_D, (14, 22), (17, 27), (16, 13))
    return four(s, n, e)


# ------------------------------------------------------------- motorcycle

def moto_wheels_worn():
    """Tyre end on x13..18 (S from y24, N from y22) with tread grooves
    every third row; side view rear wheel x0..9, front x22..31, y16..31."""
    def end_on(top):
        f = Frame()
        grooves = [y for y in range(top, 31) if (y - top) % 3 == (2 if top == 24 else 1)]
        for y in grooves:                       # grooves rubbed away in the middle
            f.pts(MC_TREAD, (15, y), (16, y))
        f.pts(BALD, (15, top + 3), (16, top + 4), (15, top + 6), a=225)
        f.pts(BALD, (16, top + 1), a=190)
        f.pts(CORD, (16, top + 5), a=230)
        f.pts(CRACK, (14, top + 2), (17, top + 6))
        f.pts(MC_TYRE, (13, 31), (18, 31))      # flat on the ground
        f.pts(MC_TREAD, (15, 31), (16, 31))
        return f
    e = Frame()
    # rear tyre
    e.pts(BALD, (0, 22), (0, 23), (1, 20), (3, 16), (4, 16), (1, 27), (9, 26), (8, 28), a=225)
    e.pts(BALD, (0, 25), (2, 18), (6, 30), a=180)
    e.pts(CORD, (1, 24), (7, 29), a=230)
    e.pts(CRACK, (2, 21), (2, 26), (8, 25))
    e.pts(MC_TYRE, (2, 31), (7, 31))            # flat spot
    e.pts(BALD, (3, 31), (4, 31), (5, 31), (6, 31), a=225)
    # front tyre
    e.pts(BALD, (31, 21), (31, 22), (30, 18), (27, 16), (28, 16), (31, 26), (30, 28), (23, 28),
          (25, 31), (26, 31), a=225)
    e.pts(BALD, (31, 24), (29, 17), (24, 30), (27, 31), a=180)
    e.pts(CORD, (30, 23), (24, 29), a=230)
    e.pts(CRACK, (29, 20), (29, 27), (22, 26))
    return four(end_on(24), end_on(22), e)


def moto_tank_leak():
    """Fuel weeps from the seam under the tank, runs down over the engine
    and drips. Two frames: the drop forms, then falls."""
    def run(f, cells):
        for i, (x, y) in enumerate(cells):
            f.put(x, y, WET, 120 if i == 0 else 205)

    def drop(f, x, y, frame, fall):
        if frame == 0:
            f.put(x, y, FUEL_E, 235)
            f.put(x, y + 1, FUEL, 235)
        else:
            f.put(x, y, FUEL, 150)              # the next bead gathering
            f.put(x, y + fall, FUEL_E, 235)
            f.put(x, y + fall + 1, SHEEN, 235)

    out = []
    for frame in (0, 1):
        s = Frame()
        run(s, ((18, 17), (18, 18), (18, 19), (18, 20), (18, 21), (19, 22), (20, 23), (21, 23)))
        s.put(17, 21, WET, 110)
        s.put(19, 21, SHEEN, 200)
        drop(s, 22, 24, frame, 4)
        n = Frame()
        run(n, ((11, 10), (11, 11), (11, 12), (11, 13), (11, 14), (10, 15), (10, 16), (10, 17)))
        n.put(12, 14, SHEEN, 200)
        drop(n, 10, 21, frame, 5)
        e = Frame()
        run(e, ((17, 15), (17, 16), (17, 17), (17, 18), (17, 19), (17, 20), (17, 21), (16, 22), (16, 23), (16, 24), (16, 25),
                (15, 26), (15, 27), (16, 28)))
        e.pts(SHEEN, (18, 20), (17, 23), (16, 26), a=200)
        e.put(16, 19, WET, 150)
        e.put(18, 19, WET, 150)
        if frame == 0:
            e.put(16, 29, FUEL_E, 235)
            e.put(16, 30, FUEL, 235)
        else:
            e.put(16, 29, FUEL, 170)
            e.put(16, 31, SHEEN, 235)
            e.put(16, 30, FUEL_E, 120)
        out += four(s, n, e)
    return out


# --------------------------------------------------------------- carriage

# Top-left corner of each wheel (5 x 18 seen from above) and whether it lies
# along x; the number picks which of the four worn wheels is drawn there.
WHEELS = (
    ((13, 12, False, 0), (78, 12, False, 1), (13, 68, False, 2), (78, 68, False, 3)),   # S
    ((13, 10, False, 3), (78, 10, False, 2), (13, 66, False, 1), (78, 66, False, 0)),   # N
    ((12, 13, True, 1), (68, 13, True, 3), (12, 78, True, 0), (68, 78, True, 2)),       # E
    ((10, 13, True, 2), (66, 13, True, 0), (10, 78, True, 3), (66, 78, True, 1)),       # W
)


def worn_wheel(f, x0, y0, along_x, kind):
    """One wheel in its own (u along the rim 0..17, v across 0..4) cells:
    v0/v4 the outline, v1 the iron tyre, v2 the felloe, v3 the shaded side;
    spoke bands at u3 and u14, hub at u7..10 with the cap at v2."""
    def put(u, v, c, a=255):
        if along_x:
            f.put(x0 + u, y0 + v, c, a)
        else:
            f.put(x0 + v, y0 + u, c, a)

    def crack(u, lean=1):
        put(u, 1, OUTLINE)
        put(u, 2, W_DK)
        put(u + lean, 2, W_DK)
        put(u + lean, 3, OUTLINE)

    def band_gone(u, splinter):
        for v in (1, 2, 3):
            put(u, v, W_DK)
        put(u + splinter, 2, W_SPLINTER)

    def chip(u, v):
        put(u, v, W_SPLINTER)
        put(u + 1, v, W_PALE)

    def rust(*us):
        for u in us:
            put(u, 1, RUST)

    if kind == 0:
        band_gone(14, -1)
        chip(4, 0)
        crack(6)
        rust(11, 12)
    elif kind == 1:
        chip(12, 4)
        crack(1)
        put(3, 2, W_DK)                          # split spoke band
        rust(5, 15)
        put(8, 2, IRON_D)                        # hub cap gone
        put(9, 2, IRON_D)
    elif kind == 2:
        band_gone(3, 1)
        chip(15, 0)
        crack(12, -1)
        rust(5, 6)
        put(16, 4, W_PALE)
    else:
        chip(1, 4)
        crack(11)
        put(14, 2, W_DK)
        put(14, 3, W_DK)
        rust(2, 13)
        put(5, 2, W_MID)                         # felloe worn hollow
        put(6, 2, W_MID)
        put(5, 0, W_PALE)


def carriage_wheels_worn():
    frames = []
    for wheels in WHEELS:
        f = Frame(96)
        for x0, y0, along_x, kind in wheels:
            worn_wheel(f, x0, y0, along_x, kind)
        frames.append(f)
    return frames


def harness_south():
    """South view: front board y89..93 with the drawbar stub x45..50 below
    it. Two leather traces are buckled to the board, lie along it and turn
    down to a collar on the drawbar."""
    f = Frame(96)

    def trace(flip, torn=()):
        fx = (lambda x: 95 - x) if flip else (lambda x: x)
        for x in range(31, 44):
            if x in torn:
                continue
            f.put(fx(x), 90, LEATHER)
            f.put(fx(x), 91, W_DK)
        f.pts(IRON, (fx(31), 90), (fx(31), 91))          # buckle
        f.pts(IRON_D, (fx(32), 90), (fx(30), 91))
        for x, y in ((44, 91), (44, 92), (45, 92), (45, 93)):   # down to the drawbar
            f.put(fx(x), y, W_DK)
        f.put(fx(44), 90, LEATHER)
        f.put(fx(46), 93, LEATHER)

    trace(False)
    # a rawhide patch stitched over the left trace
    for x in (36, 37, 38, 39):
        f.put(x, 90, HIDE)
        f.put(x, 91, HIDE_D)
    f.pts(W_DK, (35, 90), (40, 91), (37, 91))            # stitches
    f.put(38, 89, HIDE_D)
    # the right trace frayed through: a few strands left, pale torn ends
    trace(True, torn=(37, 38, 39))
    f.pts(LEATHER, (57, 91), (56, 90))
    f.pts(W_PALE, (58, 90), (57, 90), (56, 91))
    f.pts(W_SPLINTER, (59, 89), (55, 92), (58, 92), a=235)
    # collar round the drawbar and its loose, frayed ends
    f.pts(LEATHER, (46, 94), (47, 94), (48, 94), (49, 94))
    f.pts(W_DK, (45, 94), (50, 94), (47, 95))
    f.pts(HIDE_D, (48, 94))
    f.pts(W_DK, (44, 94), (51, 94))
    f.pts(W_PALE, (44, 95), (52, 95), a=235)
    return f


def carriage_harness_worn():
    s = harness_south()
    return [s,
            s.moved(lambda x, y: (x, 95 - y)),   # N: hitch at the top
            s.moved(lambda x, y: (y, x)),        # E: hitch at the right
            s.moved(lambda x, y: (95 - y, x))]   # W: hitch at the left


# ----------------------------------------------------------------- states

def states32():
    """name -> (frames in frame-major order, dirs, delays or None)"""
    return {
        'bike_wheels_worn': (bike_wheels_worn(), 4, None),
        'bike_chain_worn': (bike_chain_worn(), 4, None),
        'bike_frame_worn': (bike_frame_worn(), 4, None),
        'moto_wheels_worn': (moto_wheels_worn(), 4, None),
        'moto_tank_leak': (moto_tank_leak(), 4, (4, 4)),
    }


def states96():
    return {
        'carriage_wheels_worn': (carriage_wheels_worn(), 4, None),
        'carriage_harness_worn': (carriage_harness_worn(), 4, None),
    }


# -------------------------------------------------------------------- dmi

def render(st, size):
    frames = [fr for group, _, _ in st.values() for fr in group]
    rows = -(-len(frames) // COLUMNS)
    sheet = Image.new('RGBA', (size * COLUMNS, size * rows), (0, 0, 0, 0))
    for i, fr in enumerate(frames):
        sheet.paste(fr.image(), (i % COLUMNS * size, i // COLUMNS * size))
    text = '# BEGIN DMI\nversion = 4.0\n\twidth = %d\n\theight = %d\n' % (size, size)
    for name, (group, dirs, delay) in st.items():
        text += 'state = "%s"\n\tdirs = %d\n\tframes = %d\n' % (name, dirs, len(group) // dirs)
        if delay:
            text += '\tdelay = %s\n' % ','.join(str(d) for d in delay)
    text += '# END DMI\n'
    return sheet, text


def write_dmi(path, st, size):
    sheet, text = render(st, size)
    meta = PngImagePlugin.PngInfo()
    meta.add_text('Description', text, zip=True)
    sheet.save(path, format='PNG', pnginfo=meta)


# ----------------------------------------------------- checks and renders

BASES = (  # vehicle, base sheet, base state, size, overlay states
    ('bicycle', 'icons/obj/vehicles/bicycle.dmi', 'bicycle', 32,
     ('bike_wheels_worn', 'bike_chain_worn', 'bike_frame_worn')),
    ('motorcycle', 'icons/obj/vehicles/vehicleparts.dmi', 'motorcycle', 32,
     ('moto_wheels_worn', 'moto_tank_leak')),
    ('carriage', 'icons/obj/vehicles/vehicles96x96.dmi', 'simple_carriage', 96,
     ('carriage_wheels_worn', 'carriage_harness_worn')),
)
# Overlay pixels meant to fall beside the vehicle rather than on it.
OFF_SPRITE = {'bike_wheels_worn': 'the flat spot spreading at ground level',
              'bike_chain_worn': 'the slack chain hanging clear of the frame',
              'moto_wheels_worn': 'the flat spot spreading at ground level',
              'moto_tank_leak': 'the falling drop',
              'carriage_harness_worn': 'the loose strap ends beside the drawbar'}
OFF_LIMIT = {'bike_wheels_worn': 2, 'bike_chain_worn': 3, 'moto_wheels_worn': 2, 'moto_tank_leak': 3,
             'carriage_harness_worn': 4}


def sheet_state(path, name, size):
    """The cells of one state of any DMI (dirs x frames), or None."""
    path = Path(path)
    if not path.is_file():
        return None
    with Image.open(path) as im:
        text = im.info.get('Description', '')
        im = im.convert('RGBA')
    cols, index = im.width // size, 0
    for n, d, fr in re.findall(r'state = "([^"]*)"\n\tdirs = (\d+)\n\tframes = (\d+)', text):
        count = int(d) * int(fr)
        if n == name:
            return [im.crop(((index + k) % cols * size, (index + k) // cols * size,
                             (index + k) % cols * size + size, (index + k) // cols * size + size))
                    for k in range(count)]
        index += count
    return None


def check_on_sprite(repo, st):
    """Count overlay pixels that miss the opaque part of the vehicle; fail
    when a state has more of them than its deliberate ones."""
    problems = []
    for vehicle, sheet, state, size, overlays in BASES:
        base = sheet_state(Path(repo) / sheet, state, size)
        if base is None:
            problems.append('%s: %s "%s" not found' % (vehicle, sheet, state))
            continue
        for name in overlays:
            group, dirs, _ = st[name]
            for k, fr in enumerate(group):
                off = sorted(p for p in fr.px if base[k % dirs].getpixel(p)[3] < 255)
                if len(off) > OFF_LIMIT.get(name, 0):
                    problems.append('%s %s frame %d: %d pixels off the sprite %s'
                                    % (name, DIRNAMES[k % dirs], k // dirs + 1, len(off), off))
    return problems


BG, BG2, INK, DIM = (112, 116, 108), (96, 100, 94), (240, 240, 232), (196, 198, 188)


def checker(w, h, cell):
    im = Image.new('RGBA', (w, h), BG + (255,))
    d = ImageDraw.Draw(im)
    for y in range(0, h, cell):
        for x in range(0, w, cell):
            if (x // cell + y // cell) % 2:
                d.rectangle((x, y, x + cell - 1, y + cell - 1), fill=BG2 + (255,))
    return im


def vehicle_rows(repo, st, vehicle):
    """[(label, [4 composited RGBA cells])] for one vehicle."""
    for name, sheet, state, size, overlays in BASES:
        if name != vehicle:
            continue
        base = sheet_state(Path(repo) / sheet, state, size)
        rows = [('plain', [b.copy() for b in base[:4]])]
        frames = max(len(st[o][0]) // st[o][1] for o in overlays)
        for fr in range(frames):
            cells = []
            for d in range(4):
                cell = base[d].copy()
                for o in overlays:
                    group, dirs, _ = st[o]
                    n = len(group) // dirs
                    cell.alpha_composite(group[(fr % n) * dirs + d].image())
                cells.append(cell)
            rows.append(('worn' if frames == 1 else 'worn, frame %d' % (fr + 1), cells))
        return size, rows, overlays
    raise KeyError(vehicle)


def vehicle_panel(repo, st, vehicle, scale=4):
    size, rows, overlays = vehicle_rows(repo, st, vehicle)
    cell, pad, left, top = size * scale, 8, 96, 30
    w = left + 4 * (cell + pad) + pad + size + pad
    h = top + len(rows) * (cell + pad) + 16
    im = Image.new('RGBA', (w, h), (58, 60, 56, 255))
    d = ImageDraw.Draw(im)
    d.text((pad, 4), '%s - %s' % (vehicle, ' + '.join(overlays)), fill=INK)
    for k, name in enumerate(DIRNAMES):
        d.text((left + k * (cell + pad) + cell // 2 - 3, 18), name, fill=DIM)
    d.text((left + 4 * (cell + pad) + pad, 18), '1x', fill=DIM)
    for r, (label, cells) in enumerate(rows):
        y = top + r * (cell + pad)
        d.text((pad, y + cell // 2 - 5), label, fill=INK)
        for k, c in enumerate(cells):
            x = left + k * (cell + pad)
            im.paste(checker(cell, cell, 4 * scale), (x, y))
            im.alpha_composite(c.resize((cell, cell), Image.NEAREST), (x, y))
        # the east view at 1x, as it is seen in game
        x = left + 4 * (cell + pad) + pad
        im.paste(checker(size, size, 8), (x, y))
        im.alpha_composite(cells[2], (x, y))
    return im


def write_renders(out, repo, st):
    out = Path(out)
    out.mkdir(parents=True, exist_ok=True)
    panels = []
    for vehicle in ('bicycle', 'motorcycle', 'carriage'):
        panel = vehicle_panel(repo, st, vehicle)
        panel.save(out / ('upkeep_%s.png' % vehicle))
        panels.append(panel)
    sheet = Image.new('RGBA', (max(p.width for p in panels), sum(p.height for p in panels)),
                      (58, 60, 56, 255))
    y = 0
    for p in panels:
        sheet.paste(p, (0, y))
        y += p.height
    sheet.save(out / 'upkeep_contact_sheet.png')


def main():
    ap = argparse.ArgumentParser(description=__doc__.split('\n\n')[0])
    ap.add_argument('--out', required=True, help='directory for vehicle_upkeep.dmi and vehicle_upkeep96.dmi')
    ap.add_argument('--repo', default=None, help='Civ13 checkout, to check the overlays against the vehicles')
    ap.add_argument('--renders', default=None, metavar='DIR',
                    help='with --repo: 4x review pictures, plain beside worn')
    args = ap.parse_args()
    out = Path(args.out)
    out.mkdir(parents=True, exist_ok=True)
    s32, s96 = states32(), states96()
    write_dmi(out / 'vehicle_upkeep.dmi', s32, 32)
    write_dmi(out / 'vehicle_upkeep96.dmi', s96, 96)
    print('wrote %s (%d states) and %s (%d states)'
          % (out / 'vehicle_upkeep.dmi', len(s32), out / 'vehicle_upkeep96.dmi', len(s96)))
    if args.repo:
        both = dict(s32)
        both.update(s96)
        problems = check_on_sprite(args.repo, both)
        for p in problems:
            print('CHECK FAILED: ' + p)
        if problems:
            raise SystemExit(1)
        print('every overlay pixel lies on its vehicle (bar the deliberate ones: %s)'
              % '; '.join(sorted(set(OFF_SPRITE.values()))))
        if args.renders:
            write_renders(args.renders, args.repo, both)
            print('wrote renders to %s' % args.renders)


if __name__ == '__main__':
    main()
