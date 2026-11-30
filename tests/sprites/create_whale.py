"""Whale sprites: a great whale at the surface, blowing, and its carcass.

Rebuilds icons/mob/whale.dmi (64x32, one direction; the mob is placed with
pixel_x = -16, so the animal is centred on its tile and overhangs 16px on
each side). The head is on the right, the tail fluke on the left:

  whale        a sperm-type great whale lying at the surface: a long dark
               blue-grey back, a boxy head, a low dorsal hump, the pale
               underside barely showing (2 frames, the back rising a little)
  whale_blow   the same whale breathing out, a tall spout of white spray
               from the blowhole at the front of the head (4 frames, for flick)
  whale_dead   the carcass floating belly-up: the pale underside on top, the
               narrow jaw fallen open, a flipper and the fluke hanging limp

No water is drawn, only the animal. Every pixel is placed by this script from
the fixed palettes below (Pillow only); no external or generated artwork. Each
part is drawn on its own layer, every layer gets a dark outline tinted by the
colour it borders, and the light comes from the top left, as on the
leopard_seal states of icons/mob/animal.dmi. The spout is spray, not a solid
part, so it is laid over the whale as soft pixels without an outline.

Run it to rebuild the sheet. `--check` verifies the committed sheet matches
(states, sizes, frame counts, delays, pixels), `--preview <png>` writes every
frame enlarged on a grey and a dark sea ground.
Released under Civ13 AGPL-3.0.
"""
import math
import re
import sys
from pathlib import Path
from PIL import Image, PngImagePlugin

ROOT = Path(__file__).resolve().parents[2]
SHEET = ROOT / 'icons' / 'mob' / 'whale.dmi'
W, H = 64, 32

IDLE_DELAY = 8         # deciseconds per frame of the idle rise
BLOW_DELAY = 2         # deciseconds per frame of the spout
BLOW_FRAMES = 4

# Ramps run light to dark.
BACK = [(136, 152, 170), (98, 114, 136), (70, 84, 106), (48, 58, 78), (34, 40, 56)]
BELLY = [(232, 232, 220), (198, 202, 196), (158, 166, 168), (118, 128, 136)]
SCAR = (120, 136, 154)         # old squid scars on the head
EYE = (16, 16, 22)
MOUTH = (30, 30, 40)
SPRAY = [(255, 255, 255), (226, 238, 246), (190, 212, 228)]
OUTLINE = 0.30         # an outline is this fraction of the colour it borders

BLOWHOLE = (55, 17)    # the spout rises from here, one pixel above the head


class Layer:
    """One part of a sprite: a sparse set of opaque pixels."""

    def __init__(self, w=W, h=H):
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


def compose(layers, soft=(), w=W, h=H):
    """Outline every layer and stack them, lowest first; `soft` goes on top."""
    im = Image.new('RGBA', (w, h), (0, 0, 0, 0))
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
    for (x, y), colour in soft:
        if 0 <= x < w and 0 <= y < h:
            base = im.crop((x, y, x + 1, y + 1))
            base.alpha_composite(Image.new('RGBA', (1, 1), tuple(colour)))
            im.paste(base, (x, y))
    return im


def curve(points, x):
    """Height of a profile given as (x, y) knots, eased between them."""
    if x <= points[0][0]:
        return points[0][1]
    for (x0, y0), (x1, y1) in zip(points, points[1:]):
        if x <= x1:
            t = (x - x0) / float(x1 - x0)
            t = t * t * (3 - 2 * t)
            return y0 + (y1 - y0) * t
    return points[-1][1]


# --- the living whale ---------------------------------------------------------

# Side profile, tail stock (x = 10) to the blunt front of the head (x = 58).
TOP = [(10, 22.0), (16, 20.6), (22, 19.0), (25, 17.6), (28, 18.2), (36, 18.0), (44, 18.4),
       (48, 18.0), (56, 18.0), (58, 19.6)]
BOTTOM = [(10, 24.6), (16, 26.4), (24, 28.6), (32, 29.6), (40, 29.4), (44, 28.4),
          (56, 27.6), (58, 25.4)]


def fluke(layer, droop=0):
    """The tail fluke: two swept lobes seen from above and behind."""
    for x in range(2, 12):
        reach = (11 - x) * 0.72 + 1.3 if x > 3 else 5.4 - (3 - x) * 1.6
        for y in range(15, 31):
            d = y - (23.0 + droop * (11 - x) * 0.12)
            if abs(d) > reach:
                continue
            if x <= 5 and abs(d) < (6 - x) * 0.9:            # the notch between the lobes
                continue
            if d < -reach + 1.4:
                colour = BACK[1]                             # lit leading edge, upper lobe
            elif d < 0:
                colour = BACK[2]
            elif d < reach - 1.2:
                colour = BACK[3]
            else:
                colour = BACK[4]
            layer.put(x, y, colour)
    for x, y in ((4, 18), (5, 18), (6, 19), (7, 20)):       # wet sheen on the upper lobe
        if (x, y + droop // 2) in layer.px:
            layer.put(x, y + droop // 2, BACK[0])


def living_whale(rise=0):
    """`rise` is 0 for the resting pose, 1 with the back lifted a pixel."""
    tail, body, flipper = Layer(), Layer(), Layer()
    fluke(tail)

    for x in range(10, 59):
        lift = rise * min(1.0, max(0.0, (x - 14) / 10.0))    # the fluke stays put
        top = int(round(curve(TOP, x) - lift))
        bottom = int(round(curve(BOTTOM, x) - lift * 0.4))
        for y in range(top, bottom + 1):
            v = (y - top) / float(max(bottom - top, 1))
            u = (x - 10) / 48.0
            shade = v + (u - 0.5) * 0.16                     # the right end falls into shade
            if shade < 0.10:
                colour = BACK[1]
            elif shade < 0.30:
                colour = BACK[0] if (x * 3 + y) % 11 else BACK[1]        # wet sheen
            elif shade < 0.52:
                colour = BACK[1]
            elif shade < 0.76:
                colour = BACK[2]
            elif shade < 0.93:
                colour = BACK[3]
            else:
                colour = BACK[4]
            if 24 <= x <= 44 and y == bottom and bottom >= 28:
                colour = BELLY[3]                            # the pale underside, barely showing
            if 28 <= x <= 41 and y == bottom - 1 and v > 0.86 and x % 2:
                colour = mix(BELLY[3], BACK[3], 0.45)
            body.put(x, y, colour)
    lift = rise
    # knuckles along the spine between the hump and the fluke
    for x in (17, 20):
        y = int(round(curve(TOP, x) - rise * min(1.0, (x - 14) / 10.0)))
        body.put(x, y - 1, BACK[1])
    # wrinkled skin behind the head
    for x, y0, y1 in ((30, 21, 24), (34, 22, 25), (38, 21, 24)):
        for y in range(y0, y1 + 1):
            if (x, y - lift) in body.px and (y + x) % 2:
                body.put(x, y - lift, BACK[2])
    # old scars on the head
    for x0, y0, x1, y1 in ((49, 21, 52, 22), (53, 20, 55, 20)):
        body.line(x0, y0 - lift, x1, y1 - lift, SCAR)
    # the narrow pale lower jaw under the head, and the mouth line above it
    jaw_y = 27 - (1 if rise else 0)
    for x in range(45, 56):
        body.put(x, jaw_y, MOUTH)
        body.put(x, jaw_y + 1, BELLY[1] if x < 53 else BELLY[2])
    body.put(44, jaw_y, MOUTH)
    body.put(56, jaw_y, BACK[4])
    # the small eye, low on the side behind the corner of the mouth
    body.put(43, 25 - lift, EYE)
    body.put(42, 24 - lift, BACK[0])
    # the blowhole: a dark slit at the front left of the head top
    body.put(BLOWHOLE[0], BLOWHOLE[1] + 1 - lift, BACK[4])
    body.put(BLOWHOLE[0] - 1, BLOWHOLE[1] + 1 - lift, BACK[3])

    # the short paddle flipper, laid back along the flank
    fy = 26 - (1 if rise else 0)
    for x, y, c in ((40, 0, 2), (39, 0, 2), (38, 0, 1), (37, 1, 2), (38, 1, 2), (39, 1, 3),
                    (36, 1, 2), (36, 2, 3), (37, 2, 3), (35, 2, 3), (40, 1, 3)):
        flipper.put(x, fy + y, BACK[c])
    return tail, body, flipper


def whale(rise=0):
    return compose(living_whale(rise))


# --- the spout ----------------------------------------------------------------

def whale_blow(frame):
    """Spray driven up from the blowhole: it climbs, plumes, then drifts off."""
    bx, by = BLOWHOLE
    soft = {}

    def puff(x, y, colour, alpha):
        if 0 <= x < W and 0 <= y < by + 1 and alpha > soft.get((x, y), (0, 0))[1]:
            soft[(x, y)] = (colour, alpha)

    # (height of the jet, half-width of the plume at its top, strength, drift)
    height, plume, strength, drift = ((6, 2.0, 1.0, 0), (12, 3.2, 1.0, 0),
                                      (16, 5.0, 0.95, 1), (16, 5.6, 0.55, 2))[frame]
    for n in range(height + 1):
        y = by - n
        t = n / float(height)
        half = 0.9 + plume * t ** 1.6                        # the jet opens out as it climbs
        cx = bx + drift * t * t + (0.5 if n > 3 else 0.0)
        gone = frame == 3 and t < 0.45                       # the jet has stopped: only mist is left
        for x in range(int(cx - half - 1), int(cx + half + 2)):
            d = abs(x - cx) / (half + 0.5)
            if d > 1.0 or gone:
                continue
            core = d < 0.42
            alpha = strength * (1.0 - 0.55 * d) * (1.0 - 0.25 * t)
            holes = (x * 5 + y * 3 + frame * 2) % 7
            if frame == 3 and holes < 3:
                continue                                     # thinning mist
            if not core and holes == 0 and t > 0.4:
                continue                                     # ragged edge of the plume
            colour = SPRAY[0] if core else SPRAY[1] if d < 0.75 else SPRAY[2]
            puff(x, y, colour, int(255 * min(1.0, alpha + (0.2 if core else 0.0))))
    if frame >= 2:
        # the head of the plume curls over and droplets fall back
        top = by - height
        for x, y, a in ((bx - 4, top + 3, 150), (bx + 6, top + 2, 150), (bx - 5, top + 5, 110),
                        (bx + 7, top + 5, 110), (bx - 3, top + 7, 90), (bx + 6, top + 8, 90)):
            puff(x + (drift if frame == 3 else 0), y + (2 if frame == 3 else 0), SPRAY[1],
                 int(a * (0.7 if frame == 3 else 1.0)))
    if frame == 3:
        for x, y in ((bx - 2, by - 3), (bx + 3, by - 5), (bx, by - 1)):
            puff(x, y, SPRAY[2], 120)                        # the last drops over the blowhole
    cloud = [((x, y), colour + (alpha,)) for (x, y), (colour, alpha) in sorted(soft.items())]
    return compose(living_whale(0), soft=cloud)


# --- the carcass --------------------------------------------------------------

# Belly-up: the swollen pale underside is the upper outline now.
DEAD_TOP = [(10, 22.6), (16, 20.6), (24, 17.6), (32, 16.2), (40, 16.8), (46, 18.6),
            (56, 19.4), (58, 21.0)]
DEAD_BOTTOM = [(10, 25.0), (16, 26.8), (24, 28.4), (34, 29.4), (44, 29.6), (56, 29.0),
               (58, 27.0)]


def whale_dead():
    tail, body, jaw, flipper = Layer(), Layer(), Layer(), Layer()
    fluke(tail, droop=3)

    for x in range(10, 59):
        top = int(round(curve(DEAD_TOP, x)))
        bottom = int(round(curve(DEAD_BOTTOM, x)))
        for y in range(top, bottom + 1):
            v = (y - top) / float(max(bottom - top, 1))
            u = (x - 10) / 48.0
            pale = 0.60 - max(0.0, u - 0.72) * 1.3 - max(0.0, 0.22 - u) * 1.2   # less belly at the ends
            if v < pale:
                s = v / pale + (u - 0.5) * 0.2
                colour = BELLY[0] if s < 0.30 else BELLY[1] if s < 0.62 else BELLY[2] if s < 0.9 else BELLY[3]
                if s < 0.30 and (x * 2 + y) % 9 == 0:
                    colour = BELLY[1]
            elif v < pale + 0.12 and (x + y) % 2:
                colour = BELLY[3]                            # the ragged edge of the pale patch
            elif v < 0.86:
                colour = BACK[3]
            else:
                colour = BACK[4]
            body.put(x, y, colour)
    for x in (27, 31, 35, 39):                               # slack folds across the belly
        top = int(round(curve(DEAD_TOP, x)))
        for y in range(top + 2, top + 6):
            if (y + x) % 3:
                body.put(x, y, BELLY[2])
    body.put(21, int(round(curve(DEAD_TOP, 21))) + 2, BELLY[3])         # the navel scar
    body.put(43, 26, EYE)                                    # the eye, now low and dull
    body.put(44, 26, BACK[2])

    # the narrow lower jaw, fallen open above the upturned head
    for n in range(13):
        x = 45 + n
        y = int(round(18.0 - n * 0.36))
        jaw.put(x, y, BELLY[1] if n < 9 else BELLY[2])
        jaw.put(x, y + 1, BELLY[3] if n % 2 else MOUTH)      # the row of teeth sockets
    jaw.put(57, 13, BELLY[0])
    for x in range(47, 57):                                  # the open mouth under it
        top = int(round(curve(DEAD_TOP, x)))
        y = int(round(18.0 - (x - 45) * 0.36)) + 2
        for yy in range(y, top + 1):
            body.put(x, yy, MOUTH)

    # a flipper standing limp out of the flank, its tip folded over
    for x, y, c in ((38, 15, 2), (38, 14, 2), (37, 13, 1), (38, 13, 2), (37, 12, 1), (36, 12, 1),
                    (35, 12, 2), (34, 13, 2), (35, 13, 3), (36, 13, 3), (37, 14, 3), (37, 15, 3)):
        flipper.put(x, y, BACK[c])
    return compose([tail, body, jaw, flipper])


# --- sheet --------------------------------------------------------------------

def sheet_states():
    return [
        ('whale', [whale(0), whale(1)], IDLE_DELAY),
        ('whale_blow', [whale_blow(f) for f in range(BLOW_FRAMES)], BLOW_DELAY),
        ('whale_dead', [whale_dead()], None),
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
    assert size == (W, H) == states[0][1][0].size, '%s: frame size %r' % (path.name, size)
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


def preview(path, states, scale=4):
    """Every frame, enlarged, on a neutral grey and on a dark sea ground."""
    grounds = [(128, 128, 128, 255), (24, 40, 64, 255)]
    gap = 2
    frames = [f for _, fr, _ in states for f in fr]
    w, h = frames[0].size
    rows = []
    for ground in grounds:
        for start in range(0, len(frames), 4):               # four wide frames to a row
            group = frames[start:start + 4]
            row = Image.new('RGBA', ((w + gap) * 4 + gap, h + gap * 2), (64, 64, 68, 255))
            for i, im in enumerate(group):
                tile = Image.new('RGBA', (w, h), ground)
                tile.alpha_composite(im)
                row.paste(tile, (gap + i * (w + gap), gap))
            rows.append(row)
    out = Image.new('RGBA', (rows[0].width, sum(r.height for r in rows)), (64, 64, 68, 255))
    y = 0
    for row in rows:
        out.paste(row, (0, y))
        y += row.height
    out = out.resize((out.width * scale, out.height * scale), Image.NEAREST)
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
