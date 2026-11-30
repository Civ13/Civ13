"""Field kitchen sprites: an early-1900s army "goulash cannon" on its cart.

Rebuilds icons/obj/structures/field_kitchen.dmi (32x32, one direction):

  empty_field_kitchen    a two-wheeled olive cart carrying a riveted iron
                         kettle, the hinged lid tilted open on an empty
                         interior; firebox door below, stovepipe at the rear
  water_field_kitchen    the same, clear water in the kettle
  boiling_field_kitchen  bubbling water with bits of food and a faint wisp
                         of steam (3 frames)
  stew_field_kitchen     thick brown stew, steaming
  field_kitchen_fire     OVERLAY for any state above: fire in the firebox
                         mouth and smoke from the stovepipe (3 frames)

The kettle and its contents use the colours of the cooking pot states of
icons/obj/kitchen.dmi (empty_pot, water_pot, boiling_pot, stew_pot), so both
read the same way in game.

Every pixel is placed by this script from the fixed palettes below (Pillow
only); no external or generated artwork. Each part is drawn on its own layer,
every layer gets a dark outline tinted by the colour it borders, and the light
comes from the top left.

Run it to rebuild the sheet. `--check` verifies the committed sheet matches
(states, sizes, frame counts, delays, pixels), `--preview <png>` writes every
frame, and every kettle state under the fire overlay, enlarged and at 1x on a
grey and a dark background.
Released under Civ13 AGPL-3.0.
"""
import math
import re
import sys
from pathlib import Path
from PIL import Image, PngImagePlugin

ROOT = Path(__file__).resolve().parents[2]
SHEET = ROOT / 'icons' / 'obj' / 'structures' / 'field_kitchen.dmi'

BOIL_DELAY = 3         # deciseconds per frame of the boiling kettle
BOIL_FRAMES = 3
FIRE_DELAY = 2         # deciseconds per frame of the fire overlay
FIRE_FRAMES = 3

# Ramps run light to dark.
POT = [(189, 174, 174), (112, 100, 100), (66, 66, 66), (43, 43, 43), (36, 36, 36), (20, 20, 20)]
OLIVE = [(134, 140, 96), (102, 110, 72), (74, 82, 54), (52, 58, 40)]
PIPE = [(150, 152, 156), (104, 106, 112), (70, 72, 78), (46, 46, 52)]
IRON = [(132, 136, 142), (92, 96, 104), (62, 64, 72), (40, 42, 48)]
WOOD = [(190, 140, 84), (150, 102, 56), (110, 70, 36), (74, 46, 24)]
BRASS = [(244, 214, 116), (214, 164, 62), (160, 112, 36)]
WATER = [(80, 125, 135), (65, 101, 109), (56, 85, 92), (45, 68, 74)]
BUBBLE = (183, 227, 237)
STEW = [(235, 124, 40), (207, 116, 48), (171, 80, 18), (140, 55, 13)]
CARROT = (226, 130, 44)
POTATO = (222, 198, 130)
HERB = (104, 148, 66)
HOLLOW = (22, 20, 20)          # the cold firebox mouth and the stovepipe bore
UNDER = (30, 32, 28)           # the cart side in the shade behind the wheel
FLAME = [(255, 255, 224), (255, 232, 110), (250, 170, 48), (224, 104, 26), (150, 52, 16)]
GLOW = (250, 150, 40)
STEAM = (236, 240, 244)
SMOKE = (206, 206, 210)
SHADOW = (0, 0, 0, 60)
OUTLINE = 0.30         # an outline is this fraction of the colour it borders

# Shared geometry: the fire overlay must sit on these in every state.
KETTLE_X, KETTLE_Y = 13.5, 8.0         # centre of the kettle mouth
KETTLE_RX, KETTLE_RY = 7.5, 3.5
KETTLE_DROP = 5                        # height of kettle wall above the cart
MOUTH = (7, 19, 11, 22)                # firebox opening, x0 y0 x1 y1
PIPE_X0, PIPE_X1, PIPE_TOP = 24, 27, 7 # stovepipe columns and its cap row
WHEEL = (20.0, 23.0)
FAR_WHEEL = (23.0, 20.0)


class Layer:
    """One part of a sprite: a sparse set of opaque pixels."""

    def __init__(self, w=32, h=32):
        self.w, self.h, self.px = w, h, {}
        self.clear = set()     # pixels that stay open: no outline is drawn there

    def put(self, x, y, colour):
        x, y = int(x), int(y)
        if 0 <= x < self.w and 0 <= y < self.h:
            self.px[(x, y)] = tuple(colour[:3])

    def rect(self, x0, y0, x1, y1, colour):
        for y in range(y0, y1 + 1):
            for x in range(x0, x1 + 1):
                self.put(x, y, colour)

    def line(self, x0, y0, x1, y1, colour):
        steps = max(abs(round(x1) - round(x0)), abs(round(y1) - round(y0)), 1)
        for n in range(steps + 1):
            self.put(round(x0 + (x1 - x0) * n / steps), round(y0 + (y1 - y0) * n / steps), colour)

    def clipped(self):
        """True when a pixel sits on the sheet edge, so its outline is cut."""
        return any(x in (0, self.w - 1) or y in (0, self.h - 1) for x, y in self.px)


def mix(a, b, t):
    return tuple(int(round(a[i] + (b[i] - a[i]) * t)) for i in range(3))


def compose(layers, shadow=(), glow=(), w=32, h=32):
    """Outline every layer and stack them, lowest first."""
    im = Image.new('RGBA', (w, h), (0, 0, 0, 0))
    for x, y in shadow:
        im.putpixel((x, y), SHADOW)
    for layer in layers:
        assert not layer.clipped(), 'a layer reaches the edge of the tile'
        edge = {}
        for (x, y), colour in layer.px.items():
            for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                p = (x + dx, y + dy)
                if p in layer.px or p in layer.clear:
                    continue
                dark = tuple(int(c * OUTLINE) for c in colour)
                if p not in edge or sum(dark) < sum(edge[p]):
                    edge[p] = dark
        for p, colour in list(edge.items()) + list(layer.px.items()):
            im.putpixel(p, colour + (255,))
    for (x, y), colour in glow:
        if 0 <= x < w and 0 <= y < h:
            base = im.crop((x, y, x + 1, y + 1))
            base.alpha_composite(Image.new('RGBA', (1, 1), tuple(colour)))
            im.paste(base, (x, y))
    return im



# --- field kitchen ------------------------------------------------------------

def speck(x, y, n):
    """A fixed pseudo-random 0..99 for a pixel, so textures never change."""
    return (x * 37 + y * 91 + n * 53 + (x * y) % 7 * 13) % 100


def wheel(layer, cx, cy, far=False):
    """A spoked cart wheel: iron tyre, wooden felloe and spokes, brass hub."""
    for y in range(int(cy) - 8, int(cy) + 9):
        for x in range(int(cx) - 8, int(cx) + 9):
            dx, dy = x - cx, y - cy
            d = math.hypot(dx, dy)
            if d > 7.3:
                continue
            lit = dx + dy < -1
            if d > 6.2:
                colour = IRON[0] if lit and dx + dy < -6 else IRON[1] if lit else IRON[3] if dx + dy > 6 else IRON[2]
            elif d > 5.0:
                colour = WOOD[1] if lit else WOOD[3] if dx + dy > 5 else WOOD[2]
            elif d <= 1.6:
                colour = BRASS[1] if lit else BRASS[2]
            else:
                # eight spokes; the gaps stay open
                a = math.atan2(dy, dx) % (math.pi / 4)
                off = min(a, math.pi / 4 - a) * d
                if off >= 0.55:
                    if not far and y <= 24:
                        layer.put(x, y, UNDER)           # cart side seen between spokes
                    else:
                        layer.clear.add((x, y))
                    continue
                colour = WOOD[0] if lit else WOOD[1]
            if far:
                colour = mix(colour, (20, 20, 22), 0.30)
            layer.put(x, y, colour)
    if not far:
        layer.put(int(cx), int(cy), BRASS[0])


def contents(x, y, state, frame):
    """Colour of the kettle surface at a pixel, or None for the bare inside."""
    nx, ny = (x - KETTLE_X) / 6.0, (y - (KETTLE_Y + 0.8)) / 2.3
    d = nx * nx + ny * ny
    if state == 'empty' or d > 1.0:
        return None
    edge = d > 0.62
    if state == 'stew':
        if edge and ny < 0:
            return STEW[2]                               # in the shade of the rim
        r = speck(x, y, 0)
        return STEW[3] if r < 14 else STEW[2] if r < 34 else STEW[0] if r < 60 else STEW[1]
    colour = WATER[3] if edge and ny < 0 else WATER[2]
    if y == 9 and 9 <= x <= 16:
        colour = WATER[1]                                # the light across the surface
    if y == 9 and 10 <= x <= 12:
        colour = WATER[0]
    if y == 10 and 13 <= x <= 16:
        colour = WATER[1]
    if state == 'boil':
        r = speck(x + frame * 3, y + frame, frame)
        if r < 26:
            colour = BUBBLE
        elif r < 38:
            colour = WATER[0]
        food = {0: {(10, 8): CARROT, (15, 10): POTATO, (17, 9): HERB, (12, 10): CARROT, (14, 8): POTATO},
                1: {(11, 8): CARROT, (15, 9): POTATO, (17, 9): HERB, (12, 10): CARROT, (13, 8): POTATO},
                2: {(10, 9): CARROT, (16, 10): POTATO, (16, 8): HERB, (13, 10): CARROT, (14, 8): POTATO}}
        colour = food[frame].get((x, y), colour)
    return colour


def steam(state, frame):
    """Faint wisps rising from the kettle mouth, in front of the lid."""
    if state == 'stew':
        wisps = [(11, 7, 150), (11, 6, 140), (12, 5, 125), (12, 4, 105), (11, 3, 85), (11, 2, 60), (12, 1, 36),
                 (16, 6, 140), (16, 5, 120), (15, 4, 100), (15, 3, 80), (16, 2, 55), (16, 1, 32)]
    elif state == 'boil':
        sway = (0, 1, 0)[frame]
        rise = frame
        wisps = [(13 + sway, 6 - rise, 130), (13, 5 - rise, 110), (14 - sway, 4 - rise, 90),
                 (14, 3 - rise, 65), (13 + sway, 2 - rise, 40)]
    else:
        return []
    return [((x, y), STEAM + (a,)) for x, y, a in wisps if y >= 0]


def field_kitchen(state='empty', frame=0):
    far, towbar, lid, cart, pipe, kettle, near = (Layer() for _ in range(7))

    # the far wheel, in the shade behind the cart
    wheel(far, *FAR_WHEEL, far=True)

    # short tow bar with an iron eye, and the prop leg that keeps the cart level
    towbar.line(2, 23, 6, 21, WOOD[1])
    towbar.line(2, 22, 6, 20, WOOD[0])
    towbar.put(1, 22, IRON[0])
    towbar.put(1, 23, IRON[1])
    towbar.put(2, 24, IRON[2])
    towbar.rect(7, 25, 7, 29, IRON[1])
    towbar.rect(8, 25, 8, 29, IRON[3])
    towbar.put(6, 29, IRON[1])
    towbar.put(9, 29, IRON[3])

    # the hinged lid, tilted open behind the mouth: we look at its underside
    for y in range(1, 7):
        for x in range(6, 22):
            nx, ny = (x - KETTLE_X) / 6.6, (y - 3.4) / 2.6
            d = nx * nx + ny * ny
            if d <= 1.0:
                if d > 0.6 and ny < 0:
                    colour = POT[1] if nx < 0.2 else POT[2]   # lit top edge
                elif d > 0.66:
                    colour = POT[3]
                else:
                    colour = POT[4] if nx < 0.3 else POT[5]
                lid.put(x, y, colour)
    lid.put(10, 2, POT[0])
    lid.put(13, 4, POT[2])                               # the knob's rivet, seen from below
    lid.put(14, 4, POT[3])

    # the cart: a sheet-iron box in army olive, top deck and near side
    cart.rect(5, 11, 28, 16, OLIVE[1])
    cart.rect(5, 11, 27, 11, OLIVE[0])
    cart.rect(5, 12, 5, 16, OLIVE[0])
    cart.rect(22, 15, 28, 16, OLIVE[2])                  # deck in the shade of the pipe
    cart.rect(5, 17, 28, 24, OLIVE[2])
    cart.rect(5, 17, 28, 17, OLIVE[1])                   # rolled top edge
    cart.rect(5, 17, 11, 17, OLIVE[0])
    cart.rect(5, 24, 28, 24, OLIVE[3])
    cart.rect(28, 18, 28, 24, OLIVE[3])
    cart.rect(5, 18, 5, 23, OLIVE[1])
    for x in range(6, 28, 3):                            # rivets along the sill
        cart.put(x, 24, OLIVE[1])
    # firebox door frame and its dark mouth
    x0, y0, x1, y1 = MOUTH
    cart.rect(x0 - 1, y0 - 1, x1 + 1, y1 + 1, IRON[2])
    cart.rect(x0 - 1, y0 - 1, x1, y0 - 1, IRON[0])
    cart.rect(x0 - 1, y0, x0 - 1, y1 + 1, IRON[1])
    cart.rect(x1 + 1, y0, x1 + 1, y1 + 1, IRON[3])
    cart.rect(x0, y1 + 1, x1, y1 + 1, IRON[3])
    cart.rect(x0, y0, x1, y1, HOLLOW)
    cart.put(x0, y0, IRON[3])                            # arched corners
    cart.put(x1, y0, IRON[3])
    cart.put(x1 + 1, y0 + 1, BRASS[1])                   # latch

    # short stovepipe with a flared cap, behind the kettle
    for y in range(PIPE_TOP, 15):
        for x in range(PIPE_X0, PIPE_X1 + 1):
            pipe.put(x, y, PIPE[(1, 0, 2, 3)[x - PIPE_X0]])
    pipe.rect(PIPE_X0 - 1, PIPE_TOP, PIPE_X1 + 1, PIPE_TOP + 1, PIPE[2])
    pipe.rect(PIPE_X0 - 1, PIPE_TOP, PIPE_X0 + 1, PIPE_TOP, PIPE[0])
    pipe.rect(PIPE_X0 + 2, PIPE_TOP, PIPE_X1, PIPE_TOP, PIPE[1])
    pipe.put(PIPE_X1 + 1, PIPE_TOP + 1, PIPE[3])
    pipe.rect(PIPE_X0, PIPE_TOP - 1, PIPE_X1, PIPE_TOP - 1, PIPE[1])
    pipe.rect(PIPE_X0 + 1, PIPE_TOP - 1, PIPE_X1 - 1, PIPE_TOP - 1, HOLLOW)   # the bore
    pipe.rect(PIPE_X0, 11, PIPE_X1, 11, PIPE[3])         # a joint band
    pipe.put(PIPE_X0 + 1, 11, PIPE[1])
    pipe.rect(PIPE_X0 - 1, 14, PIPE_X1 + 1, 14, PIPE[2]) # collar on the deck
    pipe.put(PIPE_X0 - 1, 14, PIPE[1])
    pipe.put(PIPE_X1 + 1, 14, PIPE[3])

    # the kettle: a riveted iron cylinder standing out of the deck
    for y in range(4, 18):
        for x in range(5, 23):
            nx = (x - KETTLE_X) / KETTLE_RX
            top = nx * nx + ((y - KETTLE_Y) / KETTLE_RY) ** 2
            base = nx * nx + ((y - KETTLE_Y - KETTLE_DROP) / KETTLE_RY) ** 2
            if not (top <= 1.0 or base <= 1.0 or (abs(nx) <= 1.0 and KETTLE_Y <= y <= KETTLE_Y + KETTLE_DROP)):
                continue
            if top <= 1.0:
                inner = ((x - KETTLE_X) / 6.5) ** 2 + ((y - KETTLE_Y) / 2.6) ** 2
                if inner > 1.0:                          # the rolled rim
                    if y < KETTLE_Y:
                        colour = POT[1] if x < 15 else POT[2]
                    else:
                        colour = POT[0] if 8 <= x <= 10 else POT[1] if x < 17 else POT[2]
                else:
                    colour = contents(x, y, state, frame)
                    if colour is None:                   # bare inside wall
                        colour = POT[4] if y <= 6 and x > 9 else POT[5]
                        if state == 'empty' and y >= 9 and 10 <= x <= 15:
                            colour = (28, 28, 28)        # a dull gleam off the bottom
                kettle.put(x, y, colour)
                continue
            t = (x - 6) / 15.0
            colour = POT[2] if t < 0.1 else POT[1] if t < 0.3 else POT[2] if t < 0.48 else POT[3] if t < 0.7 else POT[4] if t < 0.88 else POT[5]
            if y >= KETTLE_Y + KETTLE_DROP + 2 and colour != POT[5]:
                colour = POT[min(POT.index(colour) + 1, 5)]   # turning under
            kettle.put(x, y, colour)
    for x in range(7, 21, 2):                            # rivet band round the wall
        y = 14 if 9 <= x <= 18 else 13
        kettle.put(x, y, POT[0] if x < 12 else POT[1] if x < 17 else POT[2])
    kettle.put(8, 11, POT[0])                            # highlight on the shoulder
    kettle.put(9, 11, POT[0])
    kettle.put(8, 12, POT[0])
    kettle.put(13, 5, IRON[1])                           # lid hinge
    kettle.put(14, 5, IRON[2])

    # the near wheel, over the cart side
    wheel(near, *WHEEL)

    shadow = [(x, 31) for x in range(5, 30)] + [(x, 30) for x in range(9, 13)] + [(x, 30) for x in range(28, 31)]
    return compose([far, towbar, lid, cart, pipe, kettle, near], shadow=shadow, glow=steam(state, frame))


def field_kitchen_fire(frame=0):
    """Overlay: flames in the firebox mouth and smoke off the stovepipe."""
    x0, y0, x1, y1 = MOUTH
    glow = []
    tongues = ((1, 3, 2, 3, 1), (2, 2, 3, 1, 2), (1, 2, 1, 3, 2))[frame]
    for i, x in enumerate(range(x0, x1 + 1)):
        for y in range(y0, y1 + 1):
            if y == y0 and x in (x0, x1):
                continue                                 # the arched corners stay iron
            up = y1 - y                                  # 0 on the grate
            height = tongues[i]
            if up > height:
                colour = FLAME[4]                        # the glowing back of the firebox
            elif up == height:
                colour = FLAME[3]
            elif up == 0:
                colour = FLAME[1] if i in (1, 2, 3) else FLAME[2]
            elif up == 1 and height >= 3:
                colour = FLAME[0]
            else:
                colour = FLAME[2] if up == height - 1 else FLAME[1]
            glow.append(((x, y), colour + (255,)))
    # firelight on the door frame and spilling onto the ground in front
    strength = (70, 54, 62)[frame]
    for y in range(y0 - 2, y1 + 3):
        for x in range(x0 - 2, x1 + 3):
            if x0 <= x <= x1 and y0 <= y <= y1 and not (y == y0 and x in (x0, x1)):
                continue
            ring = max(x0 - x, x - x1, y0 - y, y - y1)
            glow.append(((x, y), GLOW + (strength if ring <= 1 else strength // 3,)))
    for x in range(x0 - 1, x1 + 2):
        glow.append(((x, 25), GLOW + (strength // 2,)))
    # a glint of fire up the bore, and smoke curling off to the right
    glow.append(((PIPE_X0 + 1, PIPE_TOP - 1), FLAME[4] + (150,)))
    top = PIPE_TOP - 2
    puffs = (
        [(25, 0, 210), (26, 0, 190), (26, -1, 190), (27, -1, 170), (25, -1, 120), (27, -2, 150),
         (28, -2, 130), (28, -3, 110), (29, -3, 80), (29, -4, 60), (30, -5, 36)],
        [(25, 0, 190), (26, 0, 210), (25, -1, 190), (26, -1, 170), (27, -2, 170), (26, -2, 120),
         (28, -2, 110), (28, -3, 130), (29, -4, 90), (28, -4, 60), (30, -4, 40)],
        [(26, 0, 210), (25, 0, 150), (26, -1, 190), (27, -1, 150), (26, -2, 150), (27, -2, 170),
         (27, -3, 130), (28, -3, 100), (29, -3, 70), (28, -4, 80), (29, -5, 40)],
    )[frame]
    for x, y, a in puffs:
        glow.append(((x, top + y), SMOKE + (a,)))
    return compose([], glow=glow)


# --- sheet --------------------------------------------------------------------

def sheet_states():
    return [
        ('empty_field_kitchen', [field_kitchen('empty')], None),
        ('water_field_kitchen', [field_kitchen('water')], None),
        ('boiling_field_kitchen', [field_kitchen('boil', f) for f in range(BOIL_FRAMES)], BOIL_DELAY),
        ('stew_field_kitchen', [field_kitchen('stew')], None),
        ('field_kitchen_fire', [field_kitchen_fire(f) for f in range(FIRE_FRAMES)], FIRE_DELAY),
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
    want, _ = build_sheet(states)
    found, size, sheet = read_dmi(path)
    expected = [(n, len(fr), [float(d)] * len(fr) if d is not None else []) for n, fr, d in states]
    assert found == expected, '%s: states %r, expected %r' % (path.name, found, expected)
    assert size == (32, 32) == states[0][1][0].size, '%s: frame size %r' % (path.name, size)
    assert sheet.size == want.size and sheet.tobytes() == want.tobytes(), '%s: pixels differ' % path.name
    frames = []
    for i in range(sheet.width // size[0]):
        frame = sheet.crop((i * size[0], 0, (i + 1) * size[0], size[1]))
        assert frame.getbbox(), '%s: frame %d is empty' % (path.name, i)
        frames.append(frame.tobytes())
    start = 0
    for name, count, _ in found:                         # animations must really move
        group = frames[start:start + count]
        assert len(set(group)) == count, '%s: "%s" repeats a frame' % (path.name, name)
        start += count
    print('%s: ok - %s' % (path.relative_to(ROOT), ', '.join('%s x%d' % (n, c) for n, c, _ in found)))


def preview(path, states, scale=6):
    """Every frame and every kettle state under the fire overlay, enlarged and
    at 1x, on a neutral grey and on a dark ground."""
    grounds = [(128, 128, 128, 255), (30, 30, 34, 255)]
    gap = 2
    frames = [f for _, fr, _ in states for f in fr]
    fire = dict((n, fr) for n, fr, _ in states)['field_kitchen_fire']
    for name, fr, _ in states:
        if name != 'field_kitchen_fire':
            lit = fr[0].copy()
            lit.alpha_composite(fire[0])
            frames.append(lit)
    w, h = frames[0].size
    rows = []
    for ground in grounds:
        row = Image.new('RGBA', ((w + gap) * len(frames) + gap, h + gap * 2), (64, 64, 68, 255))
        for i, im in enumerate(frames):
            tile = Image.new('RGBA', (w, h), ground)
            tile.alpha_composite(im)
            row.paste(tile, (gap + i * (w + gap), gap))
        rows.append(row)
    small = Image.new('RGBA', (rows[0].width, sum(r.height for r in rows)), (64, 64, 68, 255))
    y = 0
    for row in rows:
        small.paste(row, (0, y))
        y += row.height
    big = small.resize((small.width * scale, small.height * scale), Image.NEAREST)
    out = Image.new('RGBA', (big.width, big.height + small.height), (64, 64, 68, 255))
    out.paste(big, (0, 0))
    out.paste(small, (0, big.height))                    # the same rows at 1x
    Path(path).parent.mkdir(parents=True, exist_ok=True)
    out.convert('RGB').save(path)


def main(argv):
    states = sheet_states()
    if '--check' in argv:
        check(SHEET, states)
        return 0
    write_dmi(SHEET, states)
    check(SHEET, states)
    if '--preview' in argv:
        target = argv[argv.index('--preview') + 1]
        preview(target, states)
        print('preview: %s' % target)
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
