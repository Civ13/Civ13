"""Visual signalling sprites: signal flags, heliograph, signal lamp, semaphore tower.

Rebuilds two sheets:

  icons/obj/visual_signals.dmi (32x32)
    signal_flags       a rolled bundle of naval signal flags tied round a staff
    heliograph         a mirror on a brass gimbal on a folding wooden tripod
    heliograph_flash   the same with the mirror flashing (2 frames)
    signal_lamp        a hand-held shuttered signal lamp, lying on its side
    signal_lamp_on     the same, lit and blinking (2 frames)

  icons/obj/structures/semaphore_tower.dmi (32 wide, 64 high)
    semaphore_tower              a Chappe optical telegraph, arms at rest
    semaphore_tower_signalling   the regulator and arms swinging (4 frames)

Every pixel is placed by this script from the fixed palettes below (Pillow
only); no external or generated artwork. Each part is drawn on its own layer,
and every layer gets a dark outline tinted by the colour it borders, with the
light coming from the top left, as in the hand-drawn "signal_flags" state of
icons/obj/vehicles/train_platforms.dmi.

Run it to rebuild both sheets. `--check` verifies the committed sheets match,
`--preview <png>` writes every frame enlarged on a grey and a dark background.
Released under Civ13 AGPL-3.0.
"""
import math
import re
import sys
from pathlib import Path
from PIL import Image, PngImagePlugin

ROOT = Path(__file__).resolve().parents[2]
ITEMS = ROOT / 'icons' / 'obj' / 'visual_signals.dmi'
TOWER = ROOT / 'icons' / 'obj' / 'structures' / 'semaphore_tower.dmi'

FLASH_DELAY = 2        # deciseconds per frame of the heliograph and the lamp
SWING_DELAY = 4        # deciseconds per frame of the semaphore arms

# Ramps run light to dark.
WOOD = [(176, 122, 68), (140, 92, 48), (104, 64, 32), (72, 42, 22)]
DARKWOOD = [(112, 84, 62), (84, 60, 44), (60, 42, 32), (42, 28, 22)]
BRASS = [(244, 214, 116), (214, 164, 62), (160, 112, 36), (104, 70, 24)]
IRON = [(132, 136, 142), (92, 96, 104), (62, 64, 72), (40, 42, 48)]
GLASS = [(238, 246, 252), (182, 208, 228), (122, 154, 184), (78, 104, 134)]
ROOF = [(128, 92, 70), (100, 68, 52), (74, 50, 40), (52, 36, 30)]
RED = [(218, 64, 46), (172, 36, 32), (120, 22, 24)]
YELLOW = [(250, 214, 72), (218, 164, 40), (158, 108, 26)]
BLUE = [(72, 118, 206), (44, 78, 160), (28, 48, 108)]
WHITE = [(244, 244, 236), (204, 208, 204), (146, 152, 156)]
CORD = [(222, 200, 150), (168, 140, 96), (112, 90, 60)]
ARM = [(128, 122, 116), (80, 74, 72), (48, 44, 44)]      # tarred semaphore timber
LIGHT = [(255, 255, 232), (255, 244, 170), (250, 214, 96), (214, 160, 60)]
SHADOW = (0, 0, 0, 60)
OUTLINE = 0.30         # an outline is this fraction of the colour it borders


class Layer:
    """One part of a sprite: a sparse set of opaque pixels."""

    def __init__(self, w, h):
        self.w, self.h, self.px = w, h, {}

    def put(self, x, y, colour):
        x, y = int(x), int(y)
        if 0 <= x < self.w and 0 <= y < self.h:
            self.px[(x, y)] = tuple(colour[:3])

    def rect(self, x0, y0, x1, y1, colour):
        for y in range(y0, y1 + 1):
            for x in range(x0, x1 + 1):
                self.put(x, y, colour)

    def beam(self, x0, y0, x1, y1, light, dark):
        """A two pixel thick bar, lit on its top or left edge."""
        x0, y0, x1, y1 = (int(round(v)) for v in (x0, y0, x1, y1))
        flat = abs(x1 - x0) >= abs(y1 - y0)
        steps = max(abs(x1 - x0), abs(y1 - y0), 1)
        for n in range(steps + 1):
            x = int(round(x0 + (x1 - x0) * n / steps))
            y = int(round(y0 + (y1 - y0) * n / steps))
            self.put(x, y, light)
            if flat:
                self.put(x, y + 1, dark)
            else:
                self.put(x + 1, y, dark)

    def clipped(self):
        """True when a pixel sits on the sheet edge, so its outline is cut."""
        return any(x in (0, self.w - 1) or y in (0, self.h - 1) for x, y in self.px)


def compose(w, h, layers, shadow=(), glow=()):
    """Outline every layer and stack them, lowest first."""
    im = Image.new('RGBA', (w, h), (0, 0, 0, 0))
    for x, y in shadow:
        im.putpixel((x, y), SHADOW)
    for layer in layers:
        edge = {}
        for (x, y), colour in layer.px.items():
            for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                p = (x + dx, y + dy)
                if p in layer.px or not (0 <= p[0] < w and 0 <= p[1] < h):
                    continue
                dark = tuple(int(c * OUTLINE) for c in colour)
                if p not in edge or sum(dark) < sum(edge[p]):
                    edge[p] = dark
        for p, colour in list(edge.items()) + list(layer.px.items()):
            im.putpixel(p, colour + (255,))
    for (x, y), colour in glow:
        if 0 <= x < w and 0 <= y < h:
            over = Image.new('RGBA', (1, 1), tuple(colour))
            base = im.crop((x, y, x + 1, y + 1))
            base.alpha_composite(over)
            im.paste(base, (x, y))
    return im


# --- signal flags -----------------------------------------------------------

def signal_flags():
    w = h = 32
    cx, cy = 15.5, 15.5
    root2 = math.sqrt(2)
    staff, tail, roll = Layer(w, h), Layer(w, h), Layer(w, h)

    # a loose pennant hanging out of the roll
    a, b, c = (15.0, 18.0), (22.0, 17.0), (24.0, 28.5)

    def side(p, q, r):
        return (q[0] - p[0]) * (r[1] - p[1]) - (q[1] - p[1]) * (r[0] - p[0])

    for y in range(h):
        for x in range(w):
            p = (x + 0.5, y + 0.5)
            u = ((p[0] - cx) - (p[1] - cy)) / root2      # along the staff, up and right
            v = (-(p[0] - cx) - (p[1] - cy)) / root2     # across it, towards the light

            if abs(v) <= 1.05 and abs(u) <= 15.2:
                if abs(u) > 13.4:
                    staff.put(x, y, BRASS[0] if v > 0 else BRASS[2])
                else:
                    staff.put(x, y, WOOD[0] if v > 0 else WOOD[2])

            s = (side(a, b, p), side(b, c, p), side(c, a, p))
            if all(n >= 0 for n in s) or all(n <= 0 for n in s):
                ramp = YELLOW if y < 22 else RED
                tail.put(x, y, ramp[0] if s[2] * s[2] > 14 * abs(s[1]) else ramp[1])

            half = 4.5 - 0.018 * u * u
            if -8.6 <= u <= 8.6 and abs(v) <= half:
                if abs(abs(u) - 6.6) < 0.55:               # the two ties
                    ramp = CORD
                elif u < -4.6:
                    ramp = RED
                elif u < -1.6:
                    ramp = YELLOW
                elif u < 2.0:                               # blue with a white square
                    ramp = WHITE if abs(v) < 1.7 and -0.9 < u < 1.3 else BLUE
                elif u < 5.2:                               # red and white checks
                    ramp = RED if (int((u - 2.0) / 1.6) + int((v + 6.75) / 2.25)) % 2 else WHITE
                else:
                    ramp = YELLOW if v > 0 else BLUE
                shade = 0 if v > 1.5 else (2 if v < -2.0 else 1)
                if ramp is not CORD and min(abs(u + 4.6), abs(u + 1.6), abs(u - 2.0), abs(u - 5.2)) < 0.36:
                    shade = min(2, shade + 1)               # the folds between flags
                roll.put(x, y, ramp[shade])
    return compose(w, h, [staff, tail, roll])


# --- heliograph -------------------------------------------------------------

MIRROR = (16, 9)       # centre of the mirror (pixel centres at +0.5 on x)


def heliograph(flash=None):
    """flash: None for the idle mirror, 'bright' or 'dim' for the two flash frames."""
    w = h = 32
    legs, front, head, mirror = Layer(w, h), Layer(w, h), Layer(w, h), Layer(w, h)
    legs.beam(14, 19, 7, 29, WOOD[0], WOOD[1])
    legs.beam(17, 19, 24, 29, WOOD[1], WOOD[3])
    front.beam(15, 19, 15, 30, WOOD[0], WOOD[2])
    for y in (23, 24):                                    # the brass leg hinges
        front.put(15, y, BRASS[0])
        front.put(16, y, BRASS[2])

    # tripod head, sighting arm with its vane, and the yoke
    head.rect(13, 17, 18, 18, BRASS[1])
    head.rect(13, 17, 18, 17, BRASS[0])
    head.rect(17, 18, 18, 18, BRASS[2])
    head.rect(19, 18, 26, 18, BRASS[2])
    head.rect(19, 17, 26, 17, BRASS[1])
    head.rect(26, 13, 26, 16, BRASS[1])
    head.put(26, 13, BRASS[0])
    head.rect(9, 15, 22, 15, BRASS[0])
    head.rect(9, 16, 22, 16, BRASS[2])
    head.rect(9, 8, 9, 14, BRASS[0])
    head.rect(22, 8, 22, 14, BRASS[2])
    head.rect(15, 16, 16, 16, BRASS[1])

    mx, my = MIRROR
    for y in range(h):
        for x in range(w):
            dx, dy = x + 0.5 - mx, y + 0.5 - my
            d = math.hypot(dx, dy)
            if d > 5.4:
                continue
            if d > 4.3:                                   # brass rim
                mirror.put(x, y, BRASS[0] if dx + dy < -1 else (BRASS[1] if dx + dy < 4 else BRASS[2]))
            elif flash == 'bright':
                mirror.put(x, y, LIGHT[0] if d < 3.2 else LIGHT[1])
            else:
                band = dx + dy                             # the sky reflected in bands
                if -3.6 < band < -1.6 or 0.4 < band < 1.4:
                    colour = GLASS[0]
                elif band < 2.6:
                    colour = GLASS[1]
                else:
                    colour = GLASS[2]
                if flash == 'dim' and colour == GLASS[2]:
                    colour = GLASS[1]
                mirror.put(x, y, colour)
    for x, y in ((9, 9), (22, 9)):                        # the pivots
        mirror.put(x, y, BRASS[3])

    glow = []
    cx, cy = mx - 1, my - 1                               # the glint sits on a 2x2 core
    if flash == 'bright':
        for n in range(1, 10):
            alpha = int(255 * (1 - n / 10.0) ** 1.2)
            colour = (LIGHT[0] if n < 5 else LIGHT[1]) + (alpha,)
            for ox in (0, 1):
                glow += [((cx + ox, cy - n), colour), ((cx + ox, cy + 1 + n), colour),
                         ((cx - n, cy + ox), colour), ((cx + 1 + n, cy + ox), colour)]
        for n in range(1, 6):
            colour = LIGHT[1] + (int(220 * (1 - n / 6.0)),)
            glow += [((cx - n, cy - n), colour), ((cx + 1 + n, cy - n), colour),
                     ((cx - n, cy + 1 + n), colour), ((cx + 1 + n, cy + 1 + n), colour)]
    elif flash == 'dim':
        for ox, oy in ((0, 0), (1, 0), (0, 1), (1, 1)):
            glow.append(((cx + ox, cy + oy), LIGHT[0] + (255,)))
        for n in (1, 2):
            colour = LIGHT[0] + (200 if n == 1 else 110,)
            glow += [((cx, cy - n), colour), ((cx + 1, cy + 1 + n), colour),
                     ((cx - n, cy + 1), colour), ((cx + 1 + n, cy), colour)]
    shadow = [(x, 31) for x in range(8, 25)] + [(x, 30) for x in (6, 7, 8, 9, 23, 24, 25, 26)]
    return compose(w, h, [legs, front, head, mirror], shadow=shadow, glow=glow)


# --- signal lamp ------------------------------------------------------------

def signal_lamp(state=None):
    """state: None for unlit, 'open' or 'closed' for the two lit frames."""
    w = h = 32
    grip, sight, body, face = Layer(w, h), Layer(w, h), Layer(w, h), Layer(w, h)

    # pistol grip, raked back, with a trigger in front of it
    for y in range(21, 29):
        x0 = 12 - (y - 21) * 3 // 7
        for x in range(x0, x0 + 4):
            grip.put(x, y, DARKWOOD[0] if x == x0 else (DARKWOOD[3] if x == x0 + 3 else DARKWOOD[1]))
        if y % 2 == 0:
            grip.put(x0 + 1, y, DARKWOOD[2])              # chequering
            grip.put(x0 + 2, y, DARKWOOD[2])
    for x, y in ((17, 21), (17, 22), (16, 23)):
        grip.put(x, y, IRON[1])

    # sighting tube on two posts
    sight.rect(8, 6, 19, 6, IRON[0])
    sight.rect(8, 7, 19, 7, IRON[2])
    sight.put(8, 6, IRON[1])
    sight.put(19, 7, GLASS[2])
    sight.put(19, 6, GLASS[1])
    for x in (10, 17):
        sight.rect(x, 8, x, 9, IRON[1])

    # the drum, lit along its upper side
    rows = {10: 2, 11: 0, 12: 0, 13: 1, 14: 1, 15: 1, 16: 2, 17: 2, 18: 2, 19: 3, 20: 3}
    for y, shade in rows.items():
        body.rect(7, y, 20, y, IRON[shade])
    for y in range(12, 19):                               # domed back, with a cable boss
        body.rect(5, y, 6, y, IRON[rows[y]])
    body.rect(6, 11, 6, 19, IRON[2])
    body.put(6, 11, IRON[1])
    body.rect(3, 14, 4, 16, IRON[2])
    body.put(3, 14, IRON[1])
    for x in (10, 15):                                    # two bands round the drum
        for y in rows:
            body.put(x, y, IRON[min(3, rows[y] + 1)])
    for y in range(9, 22):                                # the bezel
        body.put(21, y, IRON[0] if y < 13 else (IRON[1] if y < 18 else IRON[2]))
        body.put(22, y, IRON[1] if y < 13 else (IRON[2] if y < 18 else IRON[3]))

    # the front, seen at an angle: glass behind a venetian shutter
    for y in range(8, 23):
        for x in range(22, 28):
            dx, dy = (x + 0.5 - 23.6) / 3.6, (y + 0.5 - 15.5) / 7.2
            d = dx * dx + dy * dy
            if d > 1.0 or x < 23:
                continue
            if d > 0.62:
                face.put(x, y, IRON[1] if y < 13 else IRON[3])
            elif state == 'closed':
                face.put(x, y, IRON[1] if y % 2 else IRON[3])
            elif state == 'open':
                face.put(x, y, (LIGHT[0] if x < 26 else LIGHT[1]) if y % 2 else LIGHT[3])
            else:
                face.put(x, y, (GLASS[2] if x < 25 else GLASS[3]) if y % 2 else IRON[3])
    glow = []
    if state == 'closed':                                 # a little light leaks past the slats
        glow += [((24, 14), LIGHT[3] + (255,)), ((25, 16), LIGHT[3] + (255,)), ((24, 18), LIGHT[3] + (200,))]
    if state == 'open':                                   # the beam leaving the lens
        for x in range(27, 32):
            reach = (x - 26) * 0.55 + 4.2
            for y in range(6, 26):
                dy = abs(y + 0.5 - 15.5)
                if dy < reach:
                    alpha = int(190 * (1 - (x - 27) / 5.5) * (1 - dy / reach) ** 0.8)
                    glow.append(((x, y), LIGHT[1] + (alpha,)))
        for y in (10, 15, 21):
            glow.append(((22, y), LIGHT[2] + (120,)))
    return compose(w, h, [grip, sight, body, face], glow=glow)


# --- semaphore tower --------------------------------------------------------

PIVOT = (15, 17)       # where the regulator turns on the mast
REGULATOR = 11         # half length of the regulator, in pixels
INDICATOR = 6          # length of an indicator arm

REST = (0, -90, -90)   # regulator angle, then each indicator's own angle, in degrees
SWING = [(0, 90, -90), (45, 0, 180), (90, 0, 180), (-45, -90, 90)]


def semaphore_tower(pose):
    w, h = 32, 64
    hut, mast, arms = Layer(w, h), Layer(w, h), Layer(w, h)

    # plank hut with a door and a small window, under a shingled roof
    for x in range(8, 24):
        for y in range(49, 62):
            seam = (x - 8) % 3 == 2
            colour = WOOD[2] if seam else (WOOD[0] if x < 11 else WOOD[1])
            if y == 49:
                colour = WOOD[3]                           # the shade under the eaves
            hut.put(x, y, colour)
    hut.rect(14, 53, 17, 61, DARKWOOD[2])
    hut.rect(14, 53, 14, 61, DARKWOOD[1])
    hut.rect(13, 52, 18, 52, WOOD[3])
    hut.rect(13, 53, 13, 61, WOOD[3])
    hut.rect(18, 53, 18, 61, WOOD[3])
    hut.put(17, 57, BRASS[1])
    hut.rect(20, 53, 21, 55, GLASS[3])
    hut.put(20, 53, GLASS[1])
    for y in range(44, 49):
        inset = (48 - y)
        for x in range(6 + inset, 26 - inset):
            colour = ROOF[0] if y == 44 else (ROOF[1] if (x + y * 2) % 4 else ROOF[2])
            if x >= 24 - inset:
                colour = ROOF[3]
            hut.put(x, y, colour)

    # mast with climbing pegs and two stays down to the roof
    mast.beam(11, 44, 15, 36, WOOD[1], WOOD[3])
    mast.beam(20, 44, 16, 36, WOOD[1], WOOD[3])
    for y in range(13, 45):
        mast.put(15, y, WOOD[0])
        mast.put(16, y, WOOD[2])
    for y in range(22, 36, 4):
        mast.put(14, y, WOOD[1])
        mast.put(17, y + 2, WOOD[3])
    mast.rect(15, 12, 16, 12, WOOD[1])

    # regulator and its two indicators
    turn, first, second = (math.radians(a) for a in pose)
    px, py = PIVOT
    ends = []
    for sign, angle in ((-1, first), (1, second)):
        ex = px + sign * REGULATOR * math.cos(turn)
        ey = py - sign * REGULATOR * math.sin(turn)
        ends.append((ex, ey, angle))
    for ex, ey, angle in ends:
        arms.beam(ex, ey, ex + INDICATOR * math.cos(angle), ey - INDICATOR * math.sin(angle), ARM[0], ARM[2])
    arms.beam(ends[0][0], ends[0][1], ends[1][0], ends[1][1], ARM[0], ARM[1])
    for ex, ey, angle in ends:                            # the indicator pivots
        arms.put(round(ex), round(ey), IRON[0])
    arms.rect(15, 17, 16, 18, IRON[1])                    # the axle on the mast
    arms.put(15, 17, IRON[0])
    arms.put(16, 18, IRON[3])
    assert not arms.clipped(), 'semaphore arms reach the edge of the sheet: %r' % (pose,)

    shadow = [(x, 63) for x in range(6, 27)] + [(x, 62) for x in (5, 6, 25, 26, 27)]
    return compose(w, h, [hut, mast, arms], shadow=shadow)


# --- sheets -----------------------------------------------------------------

def item_states():
    return [
        ('signal_flags', [signal_flags()], None),
        ('heliograph', [heliograph()], None),
        ('heliograph_flash', [heliograph('bright'), heliograph('dim')], FLASH_DELAY),
        ('signal_lamp', [signal_lamp()], None),
        ('signal_lamp_on', [signal_lamp('open'), signal_lamp('closed')], FLASH_DELAY),
    ]


def tower_states():
    return [
        ('semaphore_tower', [semaphore_tower(REST)], None),
        ('semaphore_tower_signalling', [semaphore_tower(p) for p in SWING], SWING_DELAY),
    ]


def build_sheet(states):
    """The sheet image and its BYOND metadata text."""
    frames = [f for _, fr, _ in states for f in fr]
    w, h = frames[0].size
    sheet = Image.new('RGBA', (w * len(frames), h), (0, 0, 0, 0))
    for i, im in enumerate(frames):
        sheet.paste(im, (i * w, 0))
    text = '# BEGIN DMI\nversion = 4.0\n\twidth = %d\n\theight = %d\n' % (w, h)
    for name, fr, delay in states:
        text += 'state = "%s"\n\tdirs = 1\n\tframes = %d\n' % (name, len(fr))
        if delay is not None:
            text += '\tdelay = %s\n' % ','.join('%g' % delay for _ in fr)
    text += '# END DMI\n'
    return sheet, text


def write_dmi(path, states):
    sheet, text = build_sheet(states)
    meta = PngImagePlugin.PngInfo()
    meta.add_text('Description', text, zip=True)
    path.parent.mkdir(parents=True, exist_ok=True)
    sheet.save(path, format='PNG', pnginfo=meta)


def read_dmi(path):
    """[(state, frames, delays)], the frame size and the sheet of a written DMI."""
    im = Image.open(path)
    text = im.info['Description']
    w = int(re.search(r'\twidth = (\d+)', text).group(1))
    h = int(re.search(r'\theight = (\d+)', text).group(1))
    states = []
    for name, dirs, count, delay in re.findall(
            r'state = "(.*)"\n\tdirs = (\d+)\n\tframes = (\d+)\n(?:\tdelay = (.*)\n)?', text):
        assert dirs == '1', name
        states.append((name, int(count), [float(d) for d in delay.split(',')] if delay else []))
    return states, (w, h), im.convert('RGBA')


def check(path, states):
    """Fail unless the sheet on disk is exactly what this script draws."""
    want, text = build_sheet(states)
    found, size, sheet = read_dmi(path)
    expected = [(n, len(fr), [float(d)] * len(fr) if d is not None else []) for n, fr, d in states]
    assert found == expected, '%s: states %r, expected %r' % (path.name, found, expected)
    assert size == states[0][1][0].size, '%s: frame size %r' % (path.name, size)
    assert sheet.size == want.size and sheet.tobytes() == want.tobytes(), '%s: pixels differ' % path.name
    for i in range(sheet.width // size[0]):
        frame = sheet.crop((i * size[0], 0, (i + 1) * size[0], size[1]))
        assert frame.getbbox(), '%s: frame %d is empty' % (path.name, i)
    print('%s: ok - %s' % (path.relative_to(ROOT), ', '.join('%s x%d' % (n, c) for n, c, _ in found)))


def preview(path, sheets, scale=4):
    """Every frame of every sheet, enlarged, on a neutral grey and on a dark ground."""
    grounds = [(128, 128, 128, 255), (30, 30, 34, 255)]
    gap = 2
    rows = []
    for states in sheets:
        frames = [f for _, fr, _ in states for f in fr]
        w, h = frames[0].size
        for ground in grounds:
            row = Image.new('RGBA', ((w + gap) * len(frames) + gap, h + gap * 2), (64, 64, 68, 255))
            for i, im in enumerate(frames):
                tile = Image.new('RGBA', (w, h), ground)
                tile.alpha_composite(im)
                row.paste(tile, (gap + i * (w + gap), gap))
            rows.append(row)
    out = Image.new('RGBA', (max(r.width for r in rows), sum(r.height for r in rows)), (64, 64, 68, 255))
    y = 0
    for row in rows:
        out.paste(row, (0, y))
        y += row.height
    out = out.resize((out.width * scale, out.height * scale), Image.NEAREST)
    Path(path).parent.mkdir(parents=True, exist_ok=True)
    out.convert('RGB').save(path)


def main(argv):
    sheets = [(ITEMS, item_states()), (TOWER, tower_states())]
    if '--check' in argv:
        for path, states in sheets:
            check(path, states)
        return 0
    for path, states in sheets:
        write_dmi(path, states)
        check(path, states)
    if '--preview' in argv:
        target = argv[argv.index('--preview') + 1]
        preview(target, [states for _, states in sheets])
        print('preview: %s' % target)
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
