#!/usr/bin/env python3
"""Draw the land tornado funnel in icons/effects/tornado.dmi.

Two single-direction 128x192 states, 16 frames of 1 decisecond each, looping:

  forming    a thin rope funnel hanging from the cloud base, its tip well
             clear of the ground, over a first faint swirl of dust. Shown on
             the landfall tile during the warning lead.
  touchdown  the full funnel: a tall tapered column from the cloud base to
             the ground, dusty brown at the foot and storm grey above, with a
             ring of dust puffs and loose debris circling the base.

The ground contact point is the middle of the bottom tile: column 63.5 and
GROUND_UP pixels above the bottom edge. The game shows the image on the centre
tile with pixel_x = -48 (see code/modules/1713/weather_tornado.dm), so the icon
covers four tiles across and six up.
The front of the column moves to the right, which is an anticlockwise funnel
seen from above; the game mirrors the image for a clockwise one.

The column is drawn as a turning cylinder: a streak texture that repeats three
times round is slid two repeats per loop, lumps on the outline climb the
funnel, and the dust puffs and debris move on ellipses in equal-spaced groups
that advance a whole number of places per loop. Every motion therefore closes
exactly after 16 frames. A dark 1px rim keeps the funnel readable on snow and
sand; the pale lit flank keeps it readable on grass and at night. Nothing is
random, so a rerun writes the same bytes.

  python3 tests/sprites/create_tornado.py                  write the sheet
  python3 tests/sprites/create_tornado.py --check          verify the committed sheet
  python3 tests/sprites/create_tornado.py --preview <png>  also write a 2x review sheet
  python3 tests/sprites/create_tornado.py --gif <gif>      also write a 2x review animation
"""
import math
import sys
from pathlib import Path
from PIL import Image, PngImagePlugin

ROOT = Path(__file__).resolve().parents[2]
SHEET = ROOT / 'icons/effects/tornado.dmi'
W, H = 128, 192
FRAMES = 16
DELAY = 1
COLS = 8
GROUND_UP = 14            # the funnel foot is this far above the icon's bottom edge
CX = 63.5
GY = H - 1 - GROUND_UP    # image row of the ground contact
TOP = 10                  # image row where the funnel meets the cloud base
TIP = 0.40                # how far up (0 ground, 1 cloud) the forming rope ends
TAU = 2 * math.pi

# dark rim, shade, body, light, highlight
DUST = [(58, 46, 36), (104, 84, 62), (139, 116, 88), (171, 149, 116), (201, 183, 150)]
MID = [(50, 46, 44), (88, 82, 76), (120, 113, 104), (153, 146, 136), (187, 181, 170)]
CLOUD = [(40, 43, 50), (70, 75, 86), (98, 104, 116), (132, 138, 150), (170, 176, 186)]
# loose debris: timber, dark timber, leaves, straw, soil
BITS = [(86, 60, 38), (52, 38, 28), (62, 88, 46), (196, 168, 96), (44, 38, 34)]

GROUNDS = (('grass', (74, 112, 52)), ('sand', (214, 192, 138)), ('snow', (232, 236, 240)),
           ('night', (74, 112, 52)))
NIGHT = 0.32


def noise(x, y, seed):
    n = (x * 73856093) ^ (y * 19349663) ^ (seed * 83492791)
    n = (n ^ (n >> 13)) * 1274126177 & 0xFFFFFFFF
    return ((n ^ (n >> 16)) & 0xFFFF) / 65535.0


def smooth(a, b, wrap, seed):
    """Value noise that repeats every `wrap` cells along a."""
    a0, b0 = math.floor(a), math.floor(b)
    fa, fb = a - a0, b - b0
    fa, fb = fa * fa * (3 - 2 * fa), fb * fb * (3 - 2 * fb)
    v00 = noise(a0 % wrap, b0, seed)
    v10 = noise((a0 + 1) % wrap, b0, seed)
    v01 = noise(a0 % wrap, b0 + 1, seed)
    v11 = noise((a0 + 1) % wrap, b0 + 1, seed)
    return (v00 * (1 - fa) + v10 * fa) * (1 - fb) + (v01 * (1 - fa) + v11 * fa) * fb


def half_width(t, state):
    if state == 'forming':
        s = (t - TIP) / (1 - TIP)
        if s < 0:
            return -1.0
        return 1.2 + 5.5 * s + 20 * s ** 3 + 13 * s ** 9
    return 6.5 + 4 * t + 22 * t ** 2.4 + 11 * t ** 9


def centre(t, f, state):
    turn = TAU * f / FRAMES
    if state == 'forming':
        s = max(0.0, (t - TIP) / (1 - TIP))
        bend = 9 * math.sin(TAU * 0.9 * s + 0.4) * (1 - s) ** 1.2
        return CX + bend + 2.2 * math.sin(turn + 7 * s) * (1 - s)
    bend = 6 * math.sin(TAU * 0.75 * t + 0.5) * t * (1 - t) * 2.2
    return CX + bend + 1.6 * math.sin(turn + 5 * t) * (1 - t) * (0.35 + t)


def ramp_for(t, x, y):
    d = noise(x, y, 3) * 0.22 - 0.11
    if t + d < 0.30:
        return DUST
    if t + d < 0.58:
        return MID
    return CLOUD


def put(px, x, y, rgba):
    if 0 <= x < W and 0 <= y < H:
        px[x, y] = rgba


def draw_cloud(px, f, front):
    """The ragged cloud base the funnel hangs from, fading out at the top edge.

    The back row is drawn before the funnel and shows at its shoulders; the
    front row is drawn after it, so the funnel comes down out of the cloud.
    """
    turn = TAU * f / FRAMES
    puffs = []
    for i in range(9 if front else 8):
        if front:
            x = 7 + i * 14.2 + 3 * math.sin(i * 2.3)
            y = 12 + 3.5 * math.sin(i * 1.7 + 1) + 1.2 * math.sin(turn + i * 1.9)
            r = 11.5 + 3 * math.sin(i * 3.1 + 2)
        else:
            x = 14 + i * 14.4 + 3 * math.sin(i * 1.9 + 1)
            y = 20 + 4 * math.sin(i * 2.9) + 1.2 * math.sin(turn + i * 2.7 + 2)
            r = 14 + 3 * math.sin(i * 2.3 + 1)
        puffs.append((x, y, r))
    for y in range(0, 44):
        for x in range(W):
            best, lit = 0.0, 0.0
            for cx, cy, r in puffs:
                d = math.hypot(x - cx, (y - cy) * 1.2)
                depth = 1.0 - d / r
                if depth > best:
                    best, lit = depth, -((x - cx) * 0.5 + (y - cy)) / r
            if best <= 0.0:
                continue
            # three textures cross-faded in turn, so the cloud boils and the loop closes
            tex = sum((1 + math.cos(turn - k * TAU / 3)) / 3 * smooth(x / 9.0, y / 5.0, 16, (21 if front else 24) + k)
                      for k in range(3))
            tone = 2 + (1 if lit > 0.3 else 0) - (1 if lit < -0.3 else 0)
            tone += 1 if tex > 0.6 else -1 if tex < 0.4 else 0
            if not front:
                tone -= 1
            tone = max(1, min(4, tone))
            if best < 0.13 and lit < 0.1:
                tone = 0  # dark underside
            fade = min(1.0, y / 14.0) * min(1.0, (x + 2) / 12.0, (W + 1 - x) / 12.0)
            if noise(x, y, 5) > fade * 1.6:
                continue
            px[x, y] = CLOUD[tone] + (int(70 + 160 * fade),)


def draw_funnel(px, f, state):
    for y in range(TOP, GY + 1):
        t = (GY - y) / float(GY - TOP)
        r = half_width(t, state)
        if r < 0:
            continue
        r += (1.0 * math.sin(TAU * (t * 7 - f * 2.0 / FRAMES)) + 0.8 * math.sin(TAU * (t * 17 - f * 1.0 / FRAMES) + 1)) * min(1.0, r / 8.0)
        cx = centre(t, f, state)
        left, right = int(math.ceil(cx - r)), int(math.floor(cx + r))
        for x in range(left, right + 1):
            u = max(-1.0, min(1.0, (x - cx) / max(r, 0.5)))
            ramp = ramp_for(t, x, y)
            if x == left or x == right:
                px[x, y] = ramp[0] + (235,)
                continue
            theta = math.asin(u)
            # three repeats round, sliding two repeats per loop, wound into a helix
            a = (theta / (TAU / 3) - f * 2.0 / FRAMES + t * 2.6) * 6
            tex = 0.65 * smooth(a % 6, y / 4.0, 6, 31) + 0.35 * smooth((a * 2) % 12, y / 2.0, 12, 37)
            tone = 3 if u < -0.5 else 2 if u < 0.3 else 1
            if tex > 0.64:
                tone += 1
            elif tex < 0.36:
                tone -= 1
            if u < -0.62 and tex > 0.46:
                tone = 4
            tone = max(1, min(4, tone))
            alpha = 228 if r > 3 else 240
            px[x, y] = ramp[tone] + (alpha,)
    if state == 'forming':
        # a loose wisp or two under the tip
        t = TIP - 0.02
        cx = centre(TIP, f, state)
        for k in range(3):
            y = GY - int((t - k * 0.035) * (GY - TOP)) + (f + k) % 2
            x = int(round(cx + math.sin(TAU * f / FRAMES + k * 2) * (1.5 + k)))
            put(px, x, y, MID[2] + (170 - 40 * k,))


def ring(count, rx, ry, places, f, phase=0.0):
    """Equal-spaced positions on an ellipse that move `places` slots per loop."""
    out = []
    for i in range(count):
        ang = TAU * (i + places * f / float(FRAMES)) / count + phase
        out.append((math.cos(ang) * rx, math.sin(ang) * ry, ang))
    return out


def draw_puff(px, cx, cy, r, alpha, seed):
    wide = 1.45
    for y in range(int(cy - r) - 1, int(cy + r) + 2):
        for x in range(int(cx - r * wide) - 1, int(cx + r * wide) + 2):
            d = math.hypot((x - cx) / wide, y - cy)
            depth = 1.0 - d / r
            if depth <= 0:
                continue
            lit = -((x - cx) / wide + (y - cy)) / (r * 1.4142)
            tone = 4 if lit > 0.55 else 3 if lit > 0.05 else 2
            g = noise(x // 2, y // 2, seed)
            if g < 0.22:
                tone -= 1
            a = alpha
            if depth < 0.16:
                # a shaded rim underneath, a soft broken edge on top
                if lit < -0.1:
                    tone = 1
                elif noise(x, y, seed + 1) < 0.45:
                    continue
                else:
                    a = alpha * 3 // 4
            put(px, x, y, DUST[tone] + (a,))


def draw_bit(px, x, y, kind, turn):
    c = BITS[kind % len(BITS)] + (255,)
    dark = BITS[1] + (255,)
    x, y = int(round(x)), int(round(y))
    shape = (kind + turn) % 4
    if kind % 3 == 0:  # a plank four pixels long, tumbling
        step = ((1, 0), (1, 1), (0, 1), (1, -1))[shape]
        for k in range(-1, 3):
            put(px, x + k * step[0], y + k * step[1], c if k < 2 else dark)
    elif kind % 3 == 1:  # a clod: 2x2, or three pixels as it turns
        put(px, x, y, c)
        put(px, x + 1, y, c)
        put(px, x, y + 1, dark)
        if shape % 2:
            put(px, x + 1, y + 1, dark)
    else:  # a leaf or a wisp of straw
        put(px, x, y, c)
        put(px, x + (1 if shape % 2 else 0), y + (0 if shape % 2 else 1), c)


def base_layers(f, state):
    """(back, front) lists of draw calls for the dust and debris round the foot."""
    back, front = [], []
    big = state == 'touchdown'
    rings = ((6, 25, 6.5, 2, 8.5, 215, 0.0), (6, 39, 7.0, 1, 6.5, 185, 0.6), (4, 13, 4.0, 2, 7.0, 220, 1.4)) if big \
        else ((4, 13, 4.0, 2, 4.0, 150, 0.0), (3, 22, 5.5, 1, 3.0, 120, 0.8))
    for n, (count, rx, ry, places, r, alpha, phase) in enumerate(rings):
        for dx, dy, ang in ring(count, rx, ry, places, f, phase):
            near = math.sin(ang)
            call = ('puff', CX + dx, GY + 1 + dy - r * 0.35, r + 0.8 * near, alpha, 50 + n)
            (front if near > 0 else back).append(call)
    # debris: (count, height above ground, rx, ry, places per loop, kind, phase)
    debris = ((3, 6, 30, 8, 2, 0, 0.3), (4, 15, 24, 6, 3, 1, 1.1), (3, 26, 21, 5, 2, 2, 2.0),
              (2, 40, 19, 4.5, 1, 3, 0.7), (3, 55, 20, 4.5, 2, 4, 2.6), (2, 74, 23, 5, 1, 0, 1.9),
              (3, 3, 42, 10, 1, 4, 0.0), (2, 96, 27, 5, 1, 2, 0.2), (4, 10, 34, 8, 1, 3, 0.9),
              (3, 33, 27, 6, 1, 1, 0.1), (2, 62, 26, 5.5, 1, 1, 2.9)) if big \
        else ((3, 3, 15, 4, 2, 4, 0.3), (2, 9, 11, 3, 1, 2, 1.4), (2, 16, 9, 2.5, 1, 3, 2.2))
    for count, up, rx, ry, places, kind, phase in debris:
        t = up / float(GY - TOP)
        lean = centre(t, f, state) - CX if big else 0.0
        for dx, dy, ang in ring(count, rx, ry, places, f, phase):
            slot = TAU / count
            turn = int((ang % slot) / (slot / 4))
            call = ('bit', CX + lean + dx, GY - up + dy, kind, turn)
            (front if math.sin(ang) > 0 else back).append(call)
    return back, front


def run(px, calls):
    for call in calls:
        if call[0] == 'puff':
            draw_puff(px, *call[1:])
        else:
            draw_bit(px, *call[1:])


def draw_skirt(px, f, state):
    """A thin film of dust hugging the ground under the foot."""
    rx, ry = (44, 10) if state == 'touchdown' else (24, 6)
    alpha = 150 if state == 'touchdown' else 105
    for y in range(GY - ry, min(H, GY + ry + 3)):
        for x in range(int(CX - rx), int(CX + rx) + 1):
            d = math.hypot((x - CX) / rx, (y - GY - 1) / float(ry))
            if d >= 1:
                continue
            # the film slides round with the wind and thins toward its rim
            slide = int(round((x - CX) + (y - GY) * 3 + f * 6 * (rx * 2 // 6) / FRAMES))
            if smooth((slide / 6.0) % (rx * 2 // 6), y / 2.0, rx * 2 // 6, 61) < 0.12 + d * 0.5:
                continue
            px[x, y] = DUST[2 if noise(x // 2, y, 9) > 0.4 else 3] + (int(alpha * (1.15 - d * 0.6)) if d > 0.25 else alpha,)


def frame(state, f):
    im = Image.new('RGBA', (W, H))
    px = im.load()
    draw_skirt(px, f, state)
    back, front = base_layers(f, state)
    run(px, back)
    draw_cloud(px, f, False)
    draw_funnel(px, f, state)
    draw_cloud(px, f, True)
    run(px, front)
    return im


def build():
    keys = {'dirs': '1', 'frames': str(FRAMES), 'delay': ','.join([str(DELAY)] * FRAMES)}
    return [(state, dict(keys), [frame(state, f) for f in range(FRAMES)]) for state in ('forming', 'touchdown')]


def write_dmi(path, states):
    images = [im for _, _, ims in states for im in ims]
    sheet = Image.new('RGBA', (COLS * W, ((len(images) + COLS - 1) // COLS) * H))
    for i, im in enumerate(images):
        sheet.paste(im, ((i % COLS) * W, (i // COLS) * H))
    text = '# BEGIN DMI\nversion = 4.0\n\twidth = %d\n\theight = %d\n' % (W, H)
    for name, keys, _ in states:
        text += 'state = "%s"\n' % name
        for key, value in keys.items():
            text += '\t%s = %s\n' % (key, value)
    text += '# END DMI\n'
    meta = PngImagePlugin.PngInfo()
    meta.add_text('Description', text, zip=True)
    sheet.save(path, format='PNG', pnginfo=meta, optimize=True)
    return text


def solid_run(im, y):
    """Longest run of solid funnel pixels on a row."""
    px = im.load()
    best = run_len = 0
    for x in range(W):
        run_len = run_len + 1 if px[x, y][3] >= 200 else 0
        best = max(best, run_len)
    return best


def check_drawing(states):
    problems = []
    by_name = {name: images for name, _, images in states}
    for name, images in by_name.items():
        if len(set(im.tobytes() for im in images)) != FRAMES:
            problems.append('%s: some frames are identical' % name)
        for n, im in enumerate(images):
            box = im.getchannel('A').getbbox()
            if box[3] > H - 1:
                problems.append('%s frame %d touches the bottom edge: %s' % (name, n + 1, box))
            if im.load()[int(CX), 0][3] > 90:
                problems.append('%s frame %d: the cloud base does not fade out at the top' % (name, n + 1))
    mid = GY - int(0.2 * (GY - TOP))  # a row between the forming tip and the ground
    for n, im in enumerate(by_name['touchdown']):
        widths = [solid_run(im, y) for y in range(TOP + 30, GY - 20)]
        if min(widths) < 10:
            problems.append('touchdown frame %d: the column is broken or too thin (%d)' % (n + 1, min(widths)))
        if solid_run(im, TOP + 30) < 2.5 * solid_run(im, GY - 40):
            problems.append('touchdown frame %d: the column does not taper' % (n + 1))
    for n, im in enumerate(by_name['forming']):
        if solid_run(im, mid) > 3:
            problems.append('forming frame %d: the rope reaches the ground' % (n + 1))
        if solid_run(im, TOP + 30) < 20:
            problems.append('forming frame %d: no funnel under the cloud' % (n + 1))
    return problems


def check_sheet(path, states):
    path = Path(path)
    if not path.exists():
        return ['%s is missing' % path]
    sheet = Image.open(path)
    text = sheet.info.get('Description', '')
    problems = []
    want = '# BEGIN DMI\nversion = 4.0\n\twidth = %d\n\theight = %d\n' % (W, H)
    for name, keys, _ in states:
        want += 'state = "%s"\n' % name + ''.join('\t%s = %s\n' % item for item in keys.items())
    if text != want + '# END DMI\n':
        problems.append('%s metadata differs from the drawing' % path.name)
    sheet = sheet.convert('RGBA')
    images = [(name, n, im) for name, _, ims in states for n, im in enumerate(ims)]
    for i, (name, n, im) in enumerate(images):
        x, y = (i % COLS) * W, (i // COLS) * H
        if sheet.crop((x, y, x + W, y + H)).tobytes() != im.tobytes():
            problems.append('%s frame %d: committed pixels differ from the drawing' % (name, n + 1))
    return problems


def ground(name, colour):
    """A plain 128x192 patch of ground with a faint tile grid, for previews."""
    im = Image.new('RGBA', (W, H))
    px = im.load()
    for y in range(H):
        for x in range(W):
            v = noise(x, y, 70 + len(name))
            shift = -10 if v < 0.16 else 8 if v > 0.9 else 0
            if x % 32 == 0 or y % 32 == 0:
                shift -= 7
            px[x, y] = tuple(max(0, min(255, c + shift)) for c in colour) + (255,)
    return im


def on_ground(im, name, colour):
    """The frame as a player would see it: lighting dims the funnel with the ground."""
    out = ground(name, colour)
    out.alpha_composite(im)
    out = out.convert('RGB')
    if name == 'night':
        out = out.point(lambda v: int(v * NIGHT))
    return out


def scene(states, f, scale):
    """Both states over every ground at frame f: forming on top, touchdown below."""
    pad = 4
    sheet = Image.new('RGB', (len(GROUNDS) * (W * scale + pad) + pad, len(states) * (H * scale + pad) + pad), (32, 32, 32))
    for row, (_, _, images) in enumerate(states):
        for col, (name, colour) in enumerate(GROUNDS):
            cell = on_ground(images[f], name, colour)
            cell = cell.resize((W * scale, H * scale), Image.NEAREST)
            sheet.paste(cell, (pad + col * (W * scale + pad), pad + row * (H * scale + pad)))
    return sheet


def write_preview(path, states, scale=2):
    """Frames 1, 5, 9 and 13 of each state on grass, sand, snow and at night at 2x, then every frame at 1x."""
    path = Path(path)
    path.parent.mkdir(parents=True, exist_ok=True)
    stills = [scene(states, f, scale) for f in (0, 8)]
    strip_h = len(states) * H
    width = max(sum(s.width for s in stills), FRAMES * W)
    sheet = Image.new('RGB', (width, stills[0].height + strip_h), (32, 32, 32))
    x = 0
    for s in stills:
        sheet.paste(s, (x, 0))
        x += s.width
    for row, (_, _, images) in enumerate(states):
        for n, im in enumerate(images):
            name, colour = GROUNDS[(n // 4) % len(GROUNDS)]
            sheet.paste(on_ground(im, name, colour), (n * W, stills[0].height + row * H))
    sheet.save(path)


def write_gif(path, states, scale=2):
    path = Path(path)
    path.parent.mkdir(parents=True, exist_ok=True)
    frames = [scene(states, f, scale).quantize(colors=128, dither=Image.NONE) for f in range(FRAMES)]
    frames[0].save(path, save_all=True, append_images=frames[1:], duration=DELAY * 100, loop=0)


def option(name):
    return sys.argv[sys.argv.index(name) + 1] if name in sys.argv else None


def main():
    states = build()
    problems = check_drawing(states)
    if '--check' in sys.argv:
        problems += check_sheet(option('--sheet') or SHEET, states)
        for line in problems:
            print(line)
        print('tornado: %s' % ('FAILED' if problems else 'ok'))
        return 1 if problems else 0
    if problems:
        print('\n'.join(problems))
        return 1
    write_dmi(option('--out') or SHEET, states)
    if option('--preview'):
        write_preview(option('--preview'), states)
    if option('--gif'):
        write_gif(option('--gif'), states)
    return 0


if __name__ == '__main__':
    sys.exit(main())
