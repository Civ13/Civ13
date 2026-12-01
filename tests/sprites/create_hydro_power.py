"""Hand-placed sprites for hydroelectric dams:

  icons/obj/hydro_power.dmi (32x32). Every state has four directions (SOUTH,
  NORTH, EAST, WEST) and dir is the way the water flows through the dam.

      hydro_turbine       a turbine unit set in a concrete dam block: walkway
                          on the upstream side, a trash-racked penstock intake,
                          a finned generator drum, a control cabinet with a
                          lamp and the draft tube outflow. Off, still water.
      hydro_turbine_on    3 frames, delay 2: white foam at the outflow and the
                          lamp lit.
      dam_wall            the plain concrete dam block with the same walkway.
      spillway_gate       the block cut by a sluice channel, steel gate down.
      spillway_gate_open  the gate hoisted and water pouring through.

Every pixel is placed by this script from the fixed palettes below (Pillow
only); no external or generated artwork. The concrete greys are those of the
concrete halfwall in icons/obj/structures.dmi and the steel is the canal
lock's wrought iron, so a dam stands beside the existing concrete and
machines.

Each piece is planned once on a grid that runs along the flow (u, 0 at the
upstream edge) and across it (v), as a material and a height for every cell.
The plan is laid onto the tile for each direction and shaded on the tile from
the heights, so the light stays upper left and the faces that drop away point
down the screen whichever way the dam runs. The block spans the whole tile
across the flow so neighbouring pieces join; the strips above and below it are
left clear so the river's own animated water shows there.

Run with Pillow to reproduce the sheet:

    python3 tests/sprites/create_hydro_power.py [--out icons/obj/hydro_power.dmi]
        [--check] [--preview <png>] [--repo <Civ13 checkout for the water backdrop>]

`--check` verifies the sheet at --out matches. Released under Civ13 AGPL-3.0.
"""
import math
import re
import sys
from pathlib import Path
from PIL import Image, ImageDraw, PngImagePlugin

ROOT = Path(__file__).resolve().parents[2]
DEFAULT_OUT = Path('icons/obj/hydro_power.dmi')

SIZE = 32
DIRS = ('S', 'N', 'E', 'W')          # BYOND order inside a DMI
FRAMES = 3
DELAY = 2

# concrete halfwall greys, light to dark
CONC = [(184, 183, 180), (160, 160, 160), (141, 139, 138), (124, 122, 121), (109, 108, 107), (86, 84, 79),
        (64, 62, 59), (44, 43, 41)]
# wet concrete of a sluice floor
WET = [(96, 100, 98), (78, 83, 82), (62, 67, 68), (48, 52, 54)]
# steel (the canal lock's wrought iron)
STEEL = [(186, 190, 200), (150, 154, 166), (116, 120, 134), (86, 90, 104), (62, 64, 78), (42, 44, 54),
         (28, 29, 36)]
# generator housing paint
PAINT = [(132, 168, 140), (96, 136, 108), (70, 106, 84), (50, 80, 64), (36, 58, 48)]
BRASS = [(232, 196, 96), (184, 140, 52), (124, 88, 30)]
HOLE = (16, 22, 28)                  # the dark of an intake or draft tube
STILL = [(92, 136, 160), (52, 92, 120), (34, 66, 92)]    # still tailwater over the river
RUSH = [(226, 240, 244), (168, 206, 222), (104, 160, 190), (62, 118, 156)]
FOAM = [(250, 253, 253), (222, 236, 240), (184, 210, 220)]
LAMP_OFF = [(96, 54, 50), (64, 34, 32)]
LAMP_ON = [(214, 255, 170), (120, 232, 84), (60, 170, 50)]

# the layout along the flow
B0, B1 = 4, 25                       # the concrete block is u 4..25
RAIL_A, RAIL_B = 4, 10               # walkway rails; the deck lies between
CH0, CH1 = 10, 21                    # an intake, outflow or sluice channel is v 10..21
GATE0, GATE1 = 12, 15                # the sluice gate plate
DRUM_U, DRUM_V, DRUM_R = 17.0, 16.0, 6.0
LIFT = 3                             # how far a hoisted gate stands up the screen

H_FLOOR, H_RACK, H_WING, H_GATE, H_BLOCK, H_RAIL, H_BOX, H_POST = 1, 2, 3, 4, 5, 6, 7, 8


def noise(x, y, seed=0):
    """A fixed pseudo-random number 0..255, the same on every run."""
    v = ((x * 73856093) ^ (y * 19349663) ^ (seed * 2654435761)) & 0xffffffff
    v = ((v ^ (v >> 13)) * 1274126177) & 0xffffffff
    return ((v ^ (v >> 16)) >> 4) & 255


def step(ramp, i):
    return ramp[max(0, min(len(ramp) - 1, int(i)))]


def mix(a, b, t):
    return tuple(int(round(a[i] + (b[i] - a[i]) * t)) for i in range(3))


# -------------------------------------------------------------------- plan --
# A plan is {(u, v): (material, height, detail)}. Absent cells are clear.

def block(plan):
    """The dam block with its walkway on the upstream side."""
    for u in range(B0, B1 + 1):
        for v in range(SIZE):
            if u in (RAIL_A, RAIL_B):
                plan[(u, v)] = ('rail', H_RAIL, v % 5 == 2)
            elif RAIL_A < u < RAIL_B:
                plan[(u, v)] = ('walk', H_BLOCK, (u + v) % 2)
            else:
                joint = v % 8 == 0 or u == 18 and (v // 8) % 2 == 0
                worn = noise(u, v, 3) < 40
                stain = u >= B1 - 2 and noise(v, 0, 4) < 90
                plan[(u, v)] = ('conc', H_BLOCK, 2 if joint else 1 if stain else -1 if worn else 0)


def wings(plan, u0, u1):
    """Short concrete walls either side of an opening outside the block."""
    for u in range(u0, u1 + 1):
        for v in (CH0 - 1, CH1 + 1):
            plan[(u, v)] = ('conc', H_WING, 0)


def foam_cell(u, v, frame, start, reach):
    """Churning white water that thins downstream of `start`."""
    t = (u - start) / float(reach)
    n = noise(u - frame, v + frame * 5, 5) / 255.0
    if n > 0.20 + t * 0.55:
        return ('foam', 0, 0)
    if n > t * 0.45:
        return ('foam', 0, 1)
    return ('foam', 0, 2)


def turbine_plan(on, frame):
    plan = {}
    block(plan)
    # penstock intake behind a trash rack
    wings(plan, 0, B0 - 1)
    for u in range(0, B0):
        for v in range(CH0, CH1 + 1):
            plan[(u, v)] = ('rack', H_RACK, (v - CH0) % 2 if u else 2)
    # draft tube mouth and the tailwater
    wings(plan, B1 + 1, B1 + 3)
    for v in range(CH0 + 1, CH1):
        plan[(B1, v)] = ('hole', H_FLOOR, 0)
    for u in range(B1 + 1, SIZE):
        for v in range(CH0, CH1 + 1):
            if on:
                plan[(u, v)] = foam_cell(u, v, frame, B1 + 1, SIZE - B1 - 1)
            else:
                ripple = noise(u, v, 8) < 26
                plan[(u, v)] = ('still', 0, 0 if ripple else 1 + (u == B1 + 1))
    if on:                               # the boil spreads past the wing walls
        for u in range(B1 + 4, SIZE):
            for v in (CH0 - 2, CH0 - 1, CH1 + 1, CH1 + 2):
                if noise(u + frame, v, 6) < 150:
                    plan[(u, v)] = ('foam', 0, 1 + (noise(u, v + frame, 7) < 110))
    # control cabinet with the indicator lamp, and an inspection hatch
    for u in range(13, 18):
        for v in range(25, 30):
            edge = u in (13, 17) or v in (25, 29)
            plan[(u, v)] = ('steel', H_BOX, 4 if edge else 2)
    for u in (14, 15):
        for v in (26, 27):
            plan[(u, v)] = ('lamp', H_BOX, (1 + (frame == 2)) if on else 0)
    plan[(16, 28)] = ('brass', H_BOX, 1)
    for u in range(14, 19):
        for v in range(2, 7):
            edge = u in (14, 18) or v in (2, 6)
            rivet = (u, v) in ((15, 3), (15, 5), (17, 3), (17, 5))
            plan[(u, v)] = ('steel', H_BLOCK, 4 if edge else 1 if rivet else 3)
    return plan


def wall_plan():
    plan = {}
    block(plan)
    return plan


def gate_plan(opened):
    plan = {}
    block(plan)
    for u in range(RAIL_B + 1, B1 + 1):
        for v in range(CH0, CH1 + 1):
            if opened:
                plan[(u, v)] = rush_cell(u, v)
            elif u < GATE0:
                plan[(u, v)] = ('still', 0, 2)
            elif u <= GATE1:
                rib = (v - CH0) % 4 == 1
                plan[(u, v)] = ('steel', H_GATE, 4 if rib else 1 if u == GATE0 else 3 if u == GATE1 else 2)
            else:
                trickle = v in (15, 16) and noise(u, v, 2) < 200
                plan[(u, v)] = ('trickle', H_FLOOR, 0) if trickle else ('wet', H_FLOOR, noise(u, v, 1) < 70)
    if opened:
        for u in range(B1 + 1, SIZE):
            for v in range(CH0 - 2, CH1 + 3):
                ragged = v < CH0 or v > CH1
                if ragged and noise(u, v, 6) > 70 + (u - B1) * 26:
                    continue
                plan[(u, v)] = foam_cell(u, v, 0, B1 - 2, SIZE - B1 + 4)
    # the lifting screws stand on the piers either side
    for u in range(GATE0, GATE1 + 1):
        for v in (CH0 - 3, CH0 - 2, CH1 + 2, CH1 + 3):
            plan[(u, v)] = ('steel', H_POST, 3 if u in (GATE0, GATE1) else 1)
    for v in (CH0 - 3, CH1 + 3):
        plan[(GATE0 + 1, v)] = ('brass', H_POST, 0)
    return plan


def rush_cell(u, v):
    """Water sliding down an open sluice: streaks along the flow, whiter as it falls."""
    lane = noise(v, 0, 9) / 255.0
    broken = noise(u // 2, v, 10) / 255.0
    fall = (u - RAIL_B) / float(B1 - RAIL_B)
    w = lane * 0.6 + broken * 0.4 + fall * 0.45
    if GATE0 <= u <= GATE1:
        return ('rush', 0, 3)            # under the hoisted plate, in its shadow
    if u >= B1 - 3 and noise(u, v, 5) > 110:
        return ('foam', 0, noise(u, v, 11) % 2)
    return ('rush', 0, 0 if w > 0.95 else 1 if w > 0.65 else 2)


# ------------------------------------------------------------------ render --

def to_plan(d, x, y):
    if d == 'S':
        return y, x
    if d == 'N':
        return SIZE - 1 - y, SIZE - 1 - x
    if d == 'E':
        return x, y
    return SIZE - 1 - x, SIZE - 1 - y


def to_tile(d, u, v):
    """Continuous plan point to continuous tile point."""
    if d == 'S':
        return v, u
    if d == 'N':
        return SIZE - v, SIZE - u
    if d == 'E':
        return u, v
    return SIZE - u, SIZE - v


def render(plan, d):
    im = Image.new('RGBA', (SIZE, SIZE))
    px = im.load()

    def cell(x, y):
        u, v = to_plan(d, x, y)
        if not 0 <= u < SIZE:
            return None
        return plan.get((u, max(0, min(SIZE - 1, v))))   # the dam carries on across the flow

    def height(x, y):
        c = cell(x, y)
        return c[1] if c else 0

    for y in range(SIZE):
        for x in range(SIZE):
            c = plan.get(to_plan(d, x, y))
            if not c:
                continue
            mat, h, detail = c
            lit = h > height(x, y - 1) or h > height(x - 1, y)
            dim = h > height(x, y + 1) or h > height(x + 1, y)
            shadow = height(x - 1, y - 1) >= h + 2 or height(x - 2, y - 2) >= h + 4
            face = 0                     # the side that drops away down the screen
            if h >= H_WING:
                for k in (1, 2, 3):
                    if height(x, y + k) <= h - 3:
                        face = 3 if k == 1 else 2
                        break
            s = face if face else (1 if dim else -1 if lit else 0)
            s += shadow
            if mat == 'conc':
                col = step(CONC, 2 + detail + s)
            elif mat == 'walk':
                col = step(CONC, 1 + (detail and noise(x, y, 12) < 150) + s)
            elif mat == 'rail':
                col = step(STEEL, (1 if detail else 4) + max(0, s))
            elif mat == 'steel':
                col = step(STEEL, detail + s)
            elif mat == 'brass':
                col = step(BRASS, detail + max(0, s))
            elif mat == 'rack':
                col = HOLE if detail == 1 else step(STEEL, (4 if detail == 2 else 2) + shadow)
            elif mat == 'hole':
                col = HOLE
            elif mat == 'wet':
                col = step(WET, 1 + detail + shadow + (1 if height(x, y - 1) > h else 0))
            elif mat == 'trickle':
                col = mix(RUSH[2], WET[1], 0.35)
            elif mat == 'lamp':
                col = step(LAMP_ON, detail - 1 + ((x + y) % 2)) if detail else step(LAMP_OFF, (x + y) % 2)
            elif mat == 'still':
                col = step(STILL, detail + shadow)
                px[x, y] = col + (150 if detail else 190,)
                continue
            elif mat == 'rush':
                col = step(RUSH, detail)
                if shadow or height(x, y - 1) > h:
                    col = mix(col, STILL[2], 0.45)
                px[x, y] = col + (236,)
                continue
            else:                        # foam
                col = step(FOAM, detail)
                if shadow:
                    col = mix(col, STILL[1], 0.3)
                px[x, y] = col + (255 if detail < 2 else 215,)
                continue
            px[x, y] = col + (255,)
    return im


def drum(im, d):
    """The generator: a painted cap on a ring of cooling fins, standing proud of the block."""
    px = im.load()
    cx, cy = to_tile(d, DRUM_U, DRUM_V)
    for y in range(SIZE):
        for x in range(SIZE):
            fx, fy = x + 0.5 - cx, y + 0.5 - cy
            top = math.hypot(fx, fy + 1)
            side = math.hypot(fx, fy - 2)
            if top <= DRUM_R:
                light = (-fx - (fy + 1)) / DRUM_R          # +1 upper left .. -1 lower right
                if top > DRUM_R - 0.9:
                    col = step(STEEL, 5 if light < 0.3 else 4)
                elif top > 3.3:
                    fin = int((math.atan2(fy + 1, fx) + math.pi) / (2 * math.pi) * 16 + 0.5) % 2
                    col = step(STEEL, (1 if fin else 3) - (light > 0.45) + (light < -0.45))
                elif top > 2.5:
                    col = step(PAINT, 4)
                elif top > 1.1:
                    col = step(PAINT, 1.5 - light * 2.2)
                else:
                    col = step(BRASS, 0 if light > 0 else 1)
                px[x, y] = col + (255,)
            elif side <= DRUM_R:
                rib = x % 2 == 0
                col = step(STEEL, (4 if rib else 5) - (fx < -2.5) + (fx > 3))
                if side > DRUM_R - 0.9 and fy > 2:
                    col = STEEL[6]
                px[x, y] = col + (255,)
            elif math.hypot(fx - 2.5, fy - 3.5) <= DRUM_R and px[x, y][3] == 255:
                px[x, y] = mix(px[x, y][:3], CONC[7], 0.4) + (255,)   # its shadow on the deck


def lamp_glow(im, d, frame):
    px = im.load()
    cx, cy = to_tile(d, 15.0, 27.0)
    for y in range(SIZE):
        for x in range(SIZE):
            r = math.hypot(x + 0.5 - cx, y + 0.5 - cy)
            if 1.2 < r < (2.4 if frame < 2 else 1.9) and px[x, y][3]:
                px[x, y] = mix(px[x, y][:3], LAMP_ON[1], 0.38 if frame == 0 else 0.26) + (px[x, y][3],)


def hoisted_gate(im, d):
    """The gate plate drawn up the screen on its screws, clear of the water."""
    px = im.load()
    done = {}
    for u in range(GATE0, GATE1 + 1):
        for v in range(CH0, CH1 + 1):
            x, y = [int(c) for c in to_tile(d, u + 0.5, v + 0.5)]
            rib = (v - CH0) % 4 == 1
            done[(x, y - LIFT)] = step(STEEL, 4 if rib else 0 if u == GATE0 else 2 if u == GATE1 else 1)
    ys = [y for _, y in done]
    xs = [x for x, _ in done]
    for (x, y), col in done.items():
        if y == max(ys) or x == max(xs):
            col = STEEL[4]
        elif y == min(ys) or x == min(xs):
            col = STEEL[0]
        px[x, y] = col + (255,)


def turbine(d, on=False, frame=0):
    im = render(turbine_plan(on, frame), d)
    drum(im, d)
    if on:
        lamp_glow(im, d, frame)
    return im


def wall(d):
    return render(wall_plan(), d)


def gate(d, opened=False):
    im = render(gate_plan(opened), d)
    if opened:
        hoisted_gate(im, d)
    return im


def all_states():
    """[(name, frames[frame][dir], delay)]"""
    return [
        ('hydro_turbine', [[turbine(d) for d in DIRS]], 0),
        ('hydro_turbine_on', [[turbine(d, True, f) for d in DIRS] for f in range(FRAMES)], DELAY),
        ('dam_wall', [[wall(d) for d in DIRS]], 0),
        ('spillway_gate', [[gate(d) for d in DIRS]], 0),
        ('spillway_gate_open', [[gate(d, True) for d in DIRS]], 0),
    ]


def build(states):
    icons = [im for _, frames, _ in states for row in frames for im in row]
    cols = int(len(icons) ** 0.5 + 0.999)
    rows = (len(icons) + cols - 1) // cols
    sheet = Image.new('RGBA', (cols * SIZE, rows * SIZE))
    for i, im in enumerate(icons):
        sheet.paste(im, ((i % cols) * SIZE, (i // cols) * SIZE))
    text = '# BEGIN DMI\nversion = 4.0\n\twidth = %d\n\theight = %d\n' % (SIZE, SIZE)
    for name, frames, delay in states:
        text += 'state = "%s"\n\tdirs = %d\n\tframes = %d\n' % (name, len(frames[0]), len(frames))
        if len(frames) > 1:
            text += '\tdelay = %s\n' % ','.join(['%g' % delay] * len(frames))
    text += '# END DMI\n'
    return sheet, text


def write_dmi(path, sheet, text):
    meta = PngImagePlugin.PngInfo()
    meta.add_text('Description', text, zip=True)
    path.parent.mkdir(parents=True, exist_ok=True)
    sheet.save(path, format='PNG', pnginfo=meta, optimize=True)


def same(path, sheet, text):
    if not path.exists():
        return False
    old = Image.open(path)
    return old.info.get('Description') == text and old.size == sheet.size \
        and old.convert('RGBA').tobytes() == sheet.tobytes()


# ----------------------------------------------------------------- preview --

def water_tile(repo):
    """A frame of the shallow river water for the backdrop, or a flat blue."""
    try:
        im = Image.open(Path(repo) / 'icons/turf/beach.dmi')
        text = im.info['Description']
        i = 0
        for m in re.finditer(r'state = "(.*?)"\n\tdirs = (\d+)\n\tframes = (\d+)', text):
            if m.group(1) == 'seashallow':
                cols = im.width // SIZE
                x, y = (i % cols) * SIZE, (i // cols) * SIZE
                return im.convert('RGBA').crop((x, y, x + SIZE, y + SIZE))
            i += int(m.group(2)) * int(m.group(3))
    except (OSError, KeyError):
        pass
    return Image.new('RGBA', (SIZE, SIZE), (70, 120, 150, 255))


def preview(path, states, repo, scale=4):
    water = water_tile(repo)
    pad, label_w, head = 8, 190, 16
    cell = SIZE * scale + pad
    rows = sum(len(frames) for _, frames, _ in states)
    scene_h = SIZE * 3 * scale + head + pad * 2
    width = label_w + 4 * cell + pad
    width = max(width, 5 * SIZE * scale + pad * 2)
    out = Image.new('RGBA', (width, head + rows * cell + pad + scene_h), (38, 40, 46, 255))
    draw = ImageDraw.Draw(out)
    for i, name in enumerate(('SOUTH', 'NORTH', 'EAST', 'WEST')):
        draw.text((label_w + i * cell + 4, 3), 'flow ' + name, fill=(220, 220, 220))
    y = head
    for name, frames, delay in states:
        for f, row in enumerate(frames):
            label = name if len(frames) == 1 else '%s  f%d (delay %g)' % (name, f + 1, delay)
            draw.text((6, y + cell // 2 - 6), label, fill=(235, 235, 235))
            for i, im in enumerate(row):
                tile = water.copy()
                tile.alpha_composite(im)
                out.paste(tile.resize((SIZE * scale,) * 2, Image.NEAREST), (label_w + i * cell, y))
            y += cell
    # a dam across a river flowing south: wall, turbine (running), wall, gate shut, gate open
    draw.text((6, y + 2), 'in place, river flowing south: dam_wall | hydro_turbine_on | dam_wall | '
              'spillway_gate | spillway_gate_open', fill=(235, 235, 235))
    by_name = dict((n, fr) for n, fr, _ in states)
    scene = Image.new('RGBA', (SIZE * 5, SIZE * 3))
    for tx in range(5):
        for ty in range(3):
            scene.paste(water, (tx * SIZE, ty * SIZE))
    for tx, name in enumerate(('dam_wall', 'hydro_turbine_on', 'dam_wall', 'spillway_gate', 'spillway_gate_open')):
        scene.alpha_composite(by_name[name][0][0], (tx * SIZE, SIZE))
    out.paste(scene.resize((scene.width * scale, scene.height * scale), Image.NEAREST), (pad, y + head + 2))
    Path(path).parent.mkdir(parents=True, exist_ok=True)
    out.convert('RGB').save(path)


def arg(argv, flag, default):
    return argv[argv.index(flag) + 1] if flag in argv else default


def main(argv):
    out = Path(arg(argv, '--out', DEFAULT_OUT))
    states = all_states()
    sheet, text = build(states)
    if '--check' in argv:
        if not same(out, sheet, text):
            print('%s does not match this script' % out)
            sys.exit(1)
        print('%s matches' % out)
    else:
        write_dmi(out, sheet, text)
        print('wrote %s (%dx%d)' % (out, sheet.width, sheet.height))
    if '--preview' in argv:
        preview(arg(argv, '--preview', None), states, arg(argv, '--repo', ROOT))
        print('wrote preview %s' % arg(argv, '--preview', None))


if __name__ == '__main__':
    main(sys.argv[1:])
