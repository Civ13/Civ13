#!/usr/bin/env python3
"""Draw the smart-home devices in icons/obj/smart_home.dmi.

All states are 32x32. Single direction unless noted:

  smart_hub / smart_hub_off          squat fabric puck with a ring light on its dark top
  smart_speaker / smart_speaker_off  the same puck, smaller
  motion_sensor / motion_sensor_on   white wall PIR sensor with a domed lens; red LED when on
  doorbell_camera                    slim doorbell: glass top with a lens, silver foot with a lit ring
  smart_thermostat                   round wall thermostat, steel bezel, dark face, amber readout
  smart_heater / smart_heater_on     slim white fin heater on feet; warm glow between the fins
  station_steward / _off (4 dirs)    the computers.dmi "computer" console with its keyboard
                                     swapped for a speaker grille and a module-diagram screen

The small devices are drawn from scratch with plain pixel work, lit from the
top left, using the greys of device.dmi ("intercom-p", "camera") and the
console greys of computers.dmi. The steward reuses the existing art: its
casing is the "computer" state and its side-view screens are the
"comm_monitor" overlay shifted from green to cyan, both read from
icons/obj/computers.dmi when the sheet is generated. Nothing is random, so a
rerun writes the same bytes.

  python3 tests/sprites/create_smart_home_icons.py                  write the sheet
  python3 tests/sprites/create_smart_home_icons.py --check          verify the committed sheet
  python3 tests/sprites/create_smart_home_icons.py --preview <png>  also write a 4x review sheet
"""
import math
import re
import sys
from pathlib import Path
from PIL import Image, ImageDraw

sys.path.insert(0, str(Path(__file__).resolve().parent))
from create_water_animation import SIZE, write_dmi  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
SHEET = ROOT / 'icons/obj/smart_home.dmi'
COMPUTERS = ROOT / 'icons/obj/computers.dmi'
FLOORS = ROOT / 'icons/turf/floors.dmi'

# console greys of computers.dmi "computer"
INK = (27, 22, 31)
NAVY = (47, 47, 60)
SLATE = (73, 77, 95)
STEEL = (129, 128, 126)
PALE = (169, 168, 160)
BONE = (206, 205, 193)
# white plastic of device.dmi "intercom-p"
EDGE = (46, 47, 53)
WHITE = [(132, 132, 132), (167, 167, 167), (194, 194, 194), (208, 208, 208), (231, 229, 229), (246, 246, 246)]
FABRIC = [(70, 71, 80), (92, 93, 102), (111, 112, 121), (131, 132, 139), (151, 152, 157), (170, 170, 174)]
RING_ON = [(40, 140, 210), (90, 200, 255), (200, 242, 255)]
RING_OFF = [(58, 61, 76), (73, 77, 95), (88, 92, 110)]
AMBER = [(150, 78, 24), (226, 124, 36), (255, 176, 64), (255, 222, 150)]
LED_RED = (236, 52, 44)
LED_DIM = (104, 74, 76)
CYAN = {'frame': (0, 125, 153), 'corner': (0, 93, 114), 'back': (0, 62, 82), 'mid': (0, 167, 204),
        'lit': (143, 230, 255)}


def blank():
    return Image.new('RGBA', (SIZE, SIZE))


def mix(a, b, t):
    return tuple(int(round(x + (y - x) * t)) for x, y in zip(a, b))


def put(px, x, y, colour, alpha=255):
    if 0 <= x < SIZE and 0 <= y < SIZE:
        px[x, y] = tuple(colour[:3]) + (alpha,)


def outline(im, colour):
    """Ring every opaque pixel with a one pixel outline."""
    px = im.load()
    edge = [(x, y) for y in range(SIZE) for x in range(SIZE) if not px[x, y][3] and any(
        0 <= x + dx < SIZE and 0 <= y + dy < SIZE and px[x + dx, y + dy][3]
        for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)))]
    for x, y in edge:
        px[x, y] = colour + (255,)


def with_shadow(im, cx, cy, rx, ry, strength=84):
    """Put a soft ground shadow under the drawing."""
    under = blank()
    px = under.load()
    for y in range(SIZE):
        for x in range(SIZE):
            d = ((x - cx) / rx) ** 2 + ((y - cy) / ry) ** 2
            if d <= 1.0:
                px[x, y] = (0, 0, 0, int(strength * (1.0 - 0.6 * d)))
    under.alpha_composite(im)
    return under


def stamp(im, art, ox, oy, key):
    px = im.load()
    for dy, row in enumerate(art):
        for dx, ch in enumerate(row):
            if ch != '.':
                put(px, ox + dx, oy + dy, key[ch])


# --- hub and speaker -------------------------------------------------------

def puck(cx, top, rx, ry, height, lit):
    """A fabric cylinder seen from above and in front, with a ring light on top."""
    im = blank()
    px = im.load()
    ring = RING_ON if lit else RING_OFF
    for y in range(SIZE):
        for x in range(SIZE):
            u = (x - cx) / rx
            if abs(u) > 1.0:
                continue
            v = (y - top) / ry
            d = math.sqrt(u * u + v * v)
            if d <= 1.0:  # glossy dark top
                if 0.50 <= d <= 0.86:
                    tone = 2 if (u < -0.1 and v < 0.2) else 1 if u < 0.45 else 0
                    put(px, x, y, ring[tone])
                elif d > 0.86:
                    put(px, x, y, SLATE if (u + v) < -0.3 else NAVY)
                else:
                    put(px, x, y, NAVY if (u + v) < 0.0 else INK)
                continue
            foot = top + height + ry * math.sqrt(1.0 - u * u)
            if top < y <= foot:  # fabric band
                tone = 2 if u < -0.78 else 5 if u < -0.45 else 4 if u < -0.05 else 3 if u < 0.4 else 2 if u < 0.75 else 1
                if (x + y) % 2:
                    tone -= 1  # weave
                if y > foot - 1.0:
                    put(px, x, y, mix(FABRIC[0], NAVY, 0.5))  # rubber foot
                else:
                    put(px, x, y, FABRIC[max(0, tone)])
    outline(im, INK)
    return with_shadow(im, cx + 1.5, top + height + ry * 0.7, rx + 2.5, ry + 0.6)


def hub(lit):
    return puck(15.5, 15.5, 8.2, 3.7, 7, lit)


def speaker(lit):
    return puck(15.5, 19.0, 5.2, 2.6, 4, lit)


# --- motion sensor ---------------------------------------------------------

SENSOR = (
    '...oddo...',
    '...oddo...',
    '..oooooo..',
    '.oWWWWWWo.',
    'oWWVVVVVgo',
    'oWVVRRVVgo',
    'oWVVVVVVgo',
    'oWkkkkkkgo',
    'okLLlllmko',
    'okLlLlmlko',
    'oklLlmlmko',
    'oklllmmmko',
    '.okmmmmko.',
    '..okkkko..',
    '...oooo...',
)


def motion_sensor(lit):
    im = blank()
    key = {'o': EDGE, 'd': WHITE[0], 'W': WHITE[4], 'V': WHITE[3], 'g': WHITE[1], 'R': LED_RED if lit else LED_DIM,
           'k': (112, 120, 134), 'L': (240, 244, 248), 'l': (204, 211, 220), 'm': (160, 169, 182)}
    stamp(im, SENSOR, 11, 8, key)
    px = im.load()
    if lit:  # the LED tints the plastic around it
        for x, y in ((14, 13), (17, 13), (15, 12), (16, 12), (15, 14), (16, 14)):
            put(px, x, y, mix(WHITE[3], LED_RED, 0.3))
    for y in range(12, 22):  # thin shadow on the wall
        put(px, 21, y, (0, 0, 0), 46)
    return im


# --- doorbell --------------------------------------------------------------

DOORBELL = (
    '.oooooo.',
    'okkKKKKo',
    'okKnnKKo',
    'oKnbBnKo',
    'oKnbbnKo',
    'oKKnnKKo',
    'oKKKKKKo',
    'oKKKKrKo',
    'oSSSSSSo',
    'oSssssdo',
    'oSsCHsdo',
    'oSCxxCdo',
    'oSCxxcdo',
    'oSsCcsdo',
    'oSssssdo',
    'oSssssdo',
    'osdddddo',
    '.oooooo.',
)


def doorbell():
    im = blank()
    key = {'o': INK, 'K': (36, 33, 43), 'k': SLATE, 'n': SLATE, 'b': (34, 58, 112), 'B': (150, 192, 255),
           'r': (169, 35, 35), 'S': BONE, 's': PALE, 'd': STEEL, 'C': RING_ON[1], 'c': RING_ON[0],
           'H': RING_ON[2], 'x': NAVY}
    stamp(im, DOORBELL, 12, 7, key)
    px = im.load()
    for y in range(9, 25):
        put(px, 20, y, (0, 0, 0), 46)
    return im


# --- thermostat ------------------------------------------------------------

DIGITS = {'2': ('###', '..#', '###', '#..', '###'), '1': ('.#.', '##.', '.#.', '.#.', '###')}


def thermostat():
    im = blank()
    px = im.load()
    c = 15.5
    for y in range(SIZE):
        for x in range(SIZE):
            dx, dy = x - c, y - c
            d = math.sqrt(dx * dx + dy * dy)
            if d > 7.2:
                continue
            if d > 5.4:  # brushed steel bezel, lit from the top left
                lightness = -(dx + dy) / (d * 1.414)
                put(px, x, y, BONE if lightness > 0.45 else PALE if lightness > -0.25 else STEEL)
            elif d > 4.4:
                put(px, x, y, NAVY if (dx + dy) < -2.5 else INK)
            else:
                put(px, x, y, INK)
    # dial ticks along the top of the face, the set point picked out in amber
    for x, y, colour in ((11, 14, SLATE), (12, 12, SLATE), (14, 11, SLATE), (17, 11, AMBER[1]), (19, 12, AMBER[2]),
                         (20, 14, SLATE)):
        put(px, x, y, colour)
    for n, digit in enumerate('21'):
        for dy, row in enumerate(DIGITS[digit]):
            for dx, ch in enumerate(row):
                if ch == '#':
                    put(px, 12 + n * 4 + dx, 14 + dy, AMBER[3] if dy < 2 else AMBER[2])
    put(px, 15, 20, (86, 190, 96))  # eco leaf
    put(px, 16, 20, (58, 140, 70))
    outline(im, EDGE)
    for x, y in ((22, 20), (21, 21), (20, 22), (19, 23), (18, 23), (23, 18), (23, 19), (22, 21), (21, 22)):
        if not px[x, y][3]:
            put(px, x, y, (0, 0, 0), 46)
    return im


# --- heater ----------------------------------------------------------------

def heater(lit):
    im = blank()
    px = im.load()
    left, top, bottom = 4, 10, 25
    fins = 7
    for n in range(fins):
        x = left + n * 3
        for y in range(top, bottom + 1):
            if y == top:  # rounded fin tops, seen from above
                put(px, x, y, WHITE[5])
                put(px, x + 1, y, WHITE[4])
                continue
            if y == top + 1:
                put(px, x, y, WHITE[4])
                put(px, x + 1, y, WHITE[3])
                put(px, x + 2, y, WHITE[1])
                continue
            fin_a, fin_b = WHITE[4], WHITE[2]
            gap = (86, 86, 94) if y < bottom - 1 else WHITE[1]
            if lit and top + 2 <= y < bottom - 1:
                heat = 1.0 - abs((y - (top + bottom) / 2.0) / ((bottom - top) / 2.0))
                gap = mix(AMBER[0], AMBER[1], min(1.0, 0.2 + heat))
                fin_b = mix(fin_b, AMBER[2], 0.14 * heat + 0.04)
            if y >= bottom - 1:  # bottom rail
                fin_a, fin_b = WHITE[2], WHITE[1]
            put(px, x, y, fin_a)
            put(px, x + 1, y, fin_b)
            put(px, x + 2, y, gap)
    # control box on the right end
    x0, x1 = left + fins * 3, left + fins * 3 + 3
    for y in range(top, bottom + 1):
        for x in range(x0, x1 + 1):
            colour = WHITE[5] if y == top else WHITE[4] if x == x0 else WHITE[1] if x == x1 else WHITE[3]
            if y >= bottom - 1:
                colour = WHITE[1]
            put(px, x, y, colour)
    for y in (13, 14, 15):  # display
        for x in (x0 + 1, x0 + 2):
            put(px, x, y, INK)
    if lit:
        put(px, x0 + 1, 14, AMBER[2])
        put(px, x0 + 2, 14, AMBER[3])
        put(px, x0 + 1, 13, AMBER[1])
    put(px, x0 + 1, 18, AMBER[2] if lit else STEEL)  # power lamp
    put(px, x0 + 2, 18, WHITE[0])
    for y in (21, 22):  # dial
        put(px, x0 + 1, y, WHITE[1])
        put(px, x0 + 2, y, WHITE[0])
    outline(im, EDGE)
    for x in (left + 1, left + 2, x1 - 3, x1 - 2):  # feet
        put(px, x, bottom + 2, NAVY)
        put(px, x, bottom + 3, INK)
    for x in (left, left + 3, x1 - 4, x1 - 1):
        put(px, x, bottom + 3, INK)
    if lit:  # faint warm spill on the floor in front of the fins
        for x in range(left + 1, x0 - 1):
            if not px[x, bottom + 2][3]:
                put(px, x, bottom + 2, AMBER[2], 44)
    return with_shadow(im, 16.5, bottom + 3.2, 14.0, 2.4, 78)


# --- station steward -------------------------------------------------------

def dmi_states(path, wanted):
    """Read the first frame of each direction of the wanted states of a sheet."""
    sheet = Image.open(path)
    text = sheet.info['Description']
    sheet = sheet.convert('RGBA')
    cols = sheet.width // SIZE
    out, index = {}, 0
    for name, dirs, frames in re.findall(r'state = "(.*?)"\n\tdirs = (\d+)\n\tframes = (\d+)', text):
        dirs, frames = int(dirs), int(frames)
        if name in wanted and name not in out:
            tiles = []
            for n in range(index, index + dirs):
                x, y = (n % cols) * SIZE, (n // cols) * SIZE
                tiles.append(sheet.crop((x, y, x + SIZE, y + SIZE)))
            out[name] = tiles
        index += dirs * frames
    return out


def to_cyan(pixel):
    r, g, b, a = pixel
    return (r, min(255, int(g * 0.82 + r * 0.15)), g, a)


def grille(px, cells, lamp, lit):
    """Turn keyboard pixels into a speaker mesh with a small status lamp."""
    xs = sorted({x for x, _ in cells})
    ys = sorted({y for _, y in cells})
    for x, y in cells:
        hole = (x - xs[0] + y - ys[0]) % 2 == 0
        put(px, x, y, SLATE if hole else INK)
    for n, (x, y) in enumerate(lamp):
        put(px, x, y, (RING_ON[2] if n == 0 else RING_ON[1]) if lit else NAVY)


def front_screen(px, ox, oy, width, height, amber):
    """Module diagram: a core module docked to one module on each side."""
    for v in range(height):
        for u in range(width):
            rim = u in (0, width - 1) or v in (0, height - 1)
            corner = u in (0, width - 1) and v in (0, height - 1)
            put(px, ox + u, oy + v, CYAN['corner'] if corner else CYAN['frame'] if rim else CYAN['back'])
    mid = height // 2

    def box(u0, u1, v0, v1):
        for v in range(v0, v1 + 1):
            for u in range(u0, u1 + 1):
                edge = u in (u0, u1) or v in (v0, v1)
                put(px, ox + u, oy + v, CYAN['lit'] if edge else CYAN['mid'])

    box(8, 13, 1 if height < 9 else 2, height - 2 if height < 9 else height - 3)
    box(2, 5, mid - 1, mid + 1)
    box(16, 19, mid - 1, mid + 1)
    for u in (6, 7, 14, 15):
        put(px, ox + u, oy + mid, CYAN['lit'])
    put(px, ox + 3, oy + mid, CYAN['back'])
    put(px, ox + 4, oy + mid, CYAN['back'])
    put(px, ox + 17, oy + mid, amber)
    put(px, ox + 18, oy + mid, CYAN['back'])
    put(px, ox + 10, oy + mid, (201, 239, 255))
    put(px, ox + 11, oy + mid, (201, 239, 255))


def steward(lit):
    art = dmi_states(COMPUTERS, ('computer', 'comm_monitor'))
    base, screen = art['computer'], art['comm_monitor']
    out = []
    for n in range(4):  # SOUTH, NORTH, EAST, WEST
        im = base[n].copy()
        px = im.load()
        if n == 0:
            cells = [(x, y) for y in range(18, 23) for x in range(4, 21)]
            for y in range(18, 23):
                for x in range(21, 28):
                    put(px, x, y, INK)
                put(px, 21, y, NAVY)
            grille(px, cells, ((23, 20), (24, 20), (25, 20)), lit)
            if lit:
                front_screen(px, 5, 9, 22, 9, AMBER[2])
        elif n == 1:
            cells = [(x, y) for y in range(5, 9) for x in range(4, 21)]
            for y in range(5, 9):
                for x in range(21, 28):
                    put(px, x, y, INK)
                put(px, 21, y, NAVY)
            grille(px, cells, ((23, 7), (24, 7), (25, 7)), lit)
            if lit:
                front_screen(px, 5, 12, 22, 7, AMBER[2])
        else:
            flip = (lambda x: x) if n == 2 else (lambda x: SIZE - 1 - x)
            cells = [(flip(x), y) for y in range(8, 19) for x in range(21, 27)]
            for y in range(19, 23):
                for x in range(21, 27):
                    put(px, flip(x), y, INK)
            grille(px, cells, ((flip(23), 20), (flip(24), 20), (flip(23), 21), (flip(24), 21)), lit)
            if lit:
                glow = screen[n].copy()
                glow = Image.frombytes('RGBA', glow.size, bytes(v for i in range(0, SIZE * SIZE * 4, 4)
                                                               for v in to_cyan(tuple(glow.tobytes()[i:i + 4]))))
                im.alpha_composite(glow)
        out.append(im)
    return out


# --- sheet -----------------------------------------------------------------

def build():
    one = {'dirs': '1', 'frames': '1'}
    four = {'dirs': '4', 'frames': '1'}
    return [
        ('smart_hub', one, [hub(True)]),
        ('smart_hub_off', one, [hub(False)]),
        ('smart_speaker', one, [speaker(True)]),
        ('smart_speaker_off', one, [speaker(False)]),
        ('motion_sensor', one, [motion_sensor(False)]),
        ('motion_sensor_on', one, [motion_sensor(True)]),
        ('doorbell_camera', one, [doorbell()]),
        ('smart_thermostat', one, [thermostat()]),
        ('smart_heater', one, [heater(False)]),
        ('smart_heater_on', one, [heater(True)]),
        ('station_steward', four, steward(True)),
        ('station_steward_off', four, steward(False)),
    ]


def check_drawing(states):
    problems = []
    for name, keys, images in states:
        if len(images) != int(keys['dirs']) * int(keys['frames']):
            problems.append('%s: %d images for dirs %s' % (name, len(images), keys['dirs']))
        for im in images:
            if im.size != (SIZE, SIZE) or not im.getchannel('A').getbbox():
                problems.append('%s: empty or wrongly sized frame' % name)
    return problems


def check_sheet(path, states):
    path = Path(path)
    if not path.exists():
        return ['%s is missing' % path]
    sheet = Image.open(path)
    text = sheet.info.get('Description', '')
    found = re.findall(r'state = "(.*?)"\n\tdirs = (\d+)\n\tframes = (\d+)', text)
    problems = []
    if found != [(name, keys['dirs'], keys['frames']) for name, keys, _ in states]:
        problems.append('%s lists %s' % (path.name, found))
    sheet = sheet.convert('RGBA')
    cols = 16
    n = 0
    for name, _, images in states:
        for im in images:
            x, y = (n % cols) * SIZE, (n // cols) * SIZE
            if sheet.crop((x, y, x + SIZE, y + SIZE)).tobytes() != im.tobytes():
                problems.append('%s: committed pixels differ from the drawing' % name)
            n += 1
    return problems


def write_preview(path, states, scale=4):
    """Every state at 4x and at 1x on the white and the dark station floor tile."""
    path = Path(path)
    path.parent.mkdir(parents=True, exist_ok=True)
    floors = dmi_states(FLOORS, ('white', 'dark'))
    tiles = []
    for name, keys, images in states:
        for n, im in enumerate(images):
            tiles.append((name + ('' if len(images) == 1 else ' ' + 'SNEW'[n]), im))
    cell_w, cell_h, per_row = SIZE * scale + 8, SIZE * scale + 16, 9
    rows = (len(tiles) + per_row - 1) // per_row
    block_h = rows * cell_h + SIZE + 22
    sheet = Image.new('RGB', (per_row * cell_w + 8, 2 * block_h + 8), (34, 34, 38))
    draw = ImageDraw.Draw(sheet)
    for b, floor in enumerate(('white', 'dark')):
        top = 8 + b * block_h
        for n, (label, im) in enumerate(tiles):
            tile = floors[floor][0].copy()
            tile.alpha_composite(im)
            x, y = 8 + (n % per_row) * cell_w, top + (n // per_row) * cell_h
            sheet.paste(tile.convert('RGB').resize((SIZE * scale, SIZE * scale), Image.NEAREST), (x, y))
            draw.text((x, y + SIZE * scale + 2), label.replace('station_', '').replace('smart_', 's_'),
                      fill=(225, 225, 225))
            sheet.paste(tile.convert('RGB'), (8 + n * (SIZE + 2), top + rows * cell_h + 2))
        draw.text((8 + len(tiles) * (SIZE + 2) + 4, top + rows * cell_h + 12), '1x on "%s" floor' % floor,
                  fill=(225, 225, 225))
    sheet.save(path)


def option(name):
    return sys.argv[sys.argv.index(name) + 1] if name in sys.argv else None


def main():
    states = build()
    problems = check_drawing(states)
    if '--check' in sys.argv:
        problems += check_sheet(option('--sheet') or SHEET, states)
        for line in problems:
            print(line)
        print('smart home icons: %s' % ('FAILED' if problems else 'ok'))
        return 1 if problems else 0
    if problems:
        print('\n'.join(problems))
        return 1
    write_dmi(option('--out') or SHEET, states)
    if option('--preview'):
        write_preview(option('--preview'), states)
    return 0


if __name__ == '__main__':
    sys.exit(main())
