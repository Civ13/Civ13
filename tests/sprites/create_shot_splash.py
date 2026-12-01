"""Scripted 32x64 splash of a cannonball landing in open sea, for
icons/effects/shot_splash.dmi: one state, `shot_splash`, one direction,
8 frames of 1 ds, played once (loop = 1).

The bottom 32px of the frame is the tile the shot lands on and the upper
32px is the air above it, so the effect object sits on the struck tile with
no pixel offset. The waterline is an ellipse centred on (15.5, 50). Frame 1
is a white foam crown throwing spray sideways; frames 2-4 drive a column of
spray up to the top of the frame; in frames 5-7 the column tears into
droplets that fall back under gravity while foam rings spread over the
tile; frame 8 is one faint foam ring.

Spray and foam are whites and pale blue-greys lit from the left, with a
darker blue-grey on the shaded side of the column and under droplets and
foam so the effect reads on the bright `seadeep` of icons/turf/beach.dmi
and on a dark night sea. Nothing is outlined, like `pour_splash` in
icons/obj/castle_defences.dmi.

Every pixel is placed by this script from a fixed palette, with all
raggedness taken from a fixed integer hash, so a rerun writes the same
bytes (Pillow only); no external or generated artwork. Run it to write the
sheet; `--check` verifies the committed sheet instead of writing it,
`--preview <png>` writes a 4x review sheet of every frame over deep sea,
over the same sea at night and over a wooden deck. Released under Civ13
AGPL-3.0.
"""
import math
import re
import sys
from pathlib import Path
from PIL import Image, PngImagePlugin

ROOT = Path(__file__).resolve().parents[2]
ICON = ROOT / 'icons/effects/shot_splash.dmi'
BEACH = ROOT / 'icons/turf/beach.dmi'
FLOORS = ROOT / 'icons/turf/floors.dmi'

W, H = 32, 64
STATE = 'shot_splash'
FRAMES = 8
DELAYS = (1,) * FRAMES

WHITE = (255, 255, 255)
PALE = (224, 236, 246)
MID = (178, 202, 224)
SHADE = (104, 134, 168)
DEEP = (58, 84, 120)

CX = 15.5       # the middle of the tile
BASE = 50       # the waterline row under the column
RY = 0.45       # how flat the foam rings lie

# Per frame: the column's top row, its half width at the base, how torn it is
# (0 solid .. 1 gone) and its opacity. None: no column.
COLUMN = [
    (44, 4.2, 0.00, 245),
    (30, 5.0, 0.00, 245),
    (14, 5.4, 0.04, 245),
    (2, 6.0, 0.08, 240),
    (6, 5.4, 0.34, 225),
    (22, 4.6, 0.58, 205),
    (41, 3.6, 0.70, 170),
    None,
]
# Per frame: (ring radius, opacity, percent of the ring left open), outer ring first.
RINGS = [
    [(4.0, 245, 0)],
    [(6.0, 245, 5)],
    [(8.0, 235, 12)],
    [(10.0, 225, 20)],
    [(11.5, 215, 24), (6.0, 200, 28)],
    [(13.0, 195, 30), (8.0, 170, 36)],
    [(14.0, 165, 36), (10.0, 130, 46)],
    [(14.0, 118, 40)],
]
# Per frame: half width and opacity of the churned foam where the column stands.
FROTH = [(4, 245), (5, 245), (6, 240), (6, 235), (6, 215), (5, 180), (4, 120), None]


def hsh(*values):
    """A fixed integer hash, 0..2**32-1."""
    h = 2166136261
    for v in values:
        h ^= (int(v) + 0x9E3779B9) & 0xFFFFFFFF
        h = (h * 16777619) & 0xFFFFFFFF
        h ^= h >> 13
    h = (h * 0x5BD1E995) & 0xFFFFFFFF
    return h ^ (h >> 15)


def unit(*values):
    """The hash as a number in 0..1."""
    return (hsh(*values) % 10007) / 10006.0


def put(image, x, y, colour, alpha=255, under=False):
    """One pixel; `under` only fills pixels that are still clear."""
    x, y = int(x), int(y)
    if not (0 <= x < W and 0 <= y < H):
        return
    if under and image.getpixel((x, y))[3]:
        return
    image.putpixel((x, y), tuple(colour) + (max(0, min(255, int(alpha))),))


def rings(image, frame):
    for n, (radius, alpha, gap) in enumerate(RINGS[frame]):
        steps = int(radius * 10)
        for s in range(steps):
            a = 2 * math.pi * s / steps
            x = int(round(CX + radius * math.cos(a)))
            y = int(round(BASE + radius * RY * math.sin(a)))
            # Foam breaks into runs: the gaps are chosen along the ring, not per pixel.
            if hsh(n, frame, s * 3 // max(3, int(radius))) % 100 < gap:
                continue
            bright = hsh(x, y, 7) % 5
            put(image, x, y, WHITE if bright else PALE, alpha)
            if hsh(x, y, frame, 3) % 3:
                put(image, x, y + 1, DEEP, alpha * 0.55, under=True)
            # A second row of foam on the near side while the ring is young and thick.
            if frame < 4 and math.sin(a) > 0.3 and hsh(x, y, 11) % 2:
                put(image, x, y - 1, PALE, alpha * 0.8, under=True)


def froth(image, frame):
    if not FROTH[frame]:
        return
    half, alpha = FROTH[frame]
    for y in range(BASE - 2, BASE + 3):
        for x in range(int(CX - half), int(CX + half) + 2):
            d = ((x - CX) / (half + 0.5)) ** 2 + ((y - BASE) / 2.6) ** 2
            if d > 1.0 or unit(x, y, frame, 5) < d * 0.55:
                continue
            tone = unit(x, y, frame, 9)
            colour = WHITE if tone < 0.6 else (PALE if tone < 0.85 else MID)
            put(image, x, y, colour, alpha * (1.0 - 0.3 * d))


# The column is three jets: (offset from the middle, share of the height, share of the width).
JETS = [(0.0, 1.0, 0.66), (-2.3, 0.74, 0.5), (2.5, 0.6, 0.5)]


def column(image, frame):
    if not COLUMN[frame]:
        return
    top, half, torn, alpha = COLUMN[frame]
    height = float(BASE - top)
    for y in range(top, BASE):
        u = (y - top) / height                       # 0 at the head, 1 at the water
        sway = (unit(y // 5, frame, 2) - 0.5) * 1.2   # the column is not ruled straight
        # Fingers of spray in the head close up into one body lower down.
        spread = 0.45 + 0.9 * max(0.0, 1.0 - u * 1.6)
        last = None
        for x in range(2, W - 2):
            density = 0.0
            for offset, tall, wide in JETS:
                v = 1.0 - (1.0 - u) / tall             # 0 at this jet's own tip
                if v <= 0:
                    continue
                w = half * wide * (0.55 + 0.45 * u) * min(1.0, 0.25 + v / 0.16) + 0.6
                density = max(density, 1.0 - abs(x - (CX + sway + offset * spread)) / w)
            # Feathered at the edges, and torn open from the head down as it breaks up.
            if density <= unit(x, y // 2, frame, 4) * (0.42 + torn * 1.5 * (1.25 - 0.75 * u)):
                continue
            t = (x - CX - sway) / (half + 1.0) * 0.5 + 0.5   # 0 lit side .. 1 shaded side
            if t < 0.36:
                colour = WHITE
            elif t < 0.62:
                colour = PALE
            elif t < 0.8:
                colour = MID
            else:
                colour = SHADE
            # Streaks of falling water down the face.
            if colour in (WHITE, PALE) and hsh(x, (y + frame * 5) // 4, 6) % 6 == 0:
                colour = MID if colour == PALE else PALE
            put(image, x, y, colour, alpha * (0.78 if density < 0.25 else 1.0))
            last = x
        # A dark seam down the shaded side keeps the column off a pale sea.
        if last is not None and unit(y, frame, 8) > torn + 0.15:
            put(image, last + 1, y, DEEP, alpha * 0.6, under=True)


def particles():
    """(born, x, y, vx, vy, gravity, size): spray thrown off the crown at the
    start, and the drops the column sheds when it breaks."""
    out = []
    for i in range(12):                 # the crown's side spray
        side = -1 if i % 2 else 1
        out.append((-1, CX + side * (1.5 + unit(i, 20) * 2), BASE - 2 - unit(i, 21) * 3,
                    side * (1.1 + unit(i, 22) * 1.5), -4.6 - unit(i, 23) * 2.6, 2.3, i % 3 == 0))
    for i in range(44):                 # the head and body of the column coming apart
        born = 2 if i % 3 else 3
        out.append((born, CX + (unit(i, 30) - 0.5) * 11, 4 + unit(i, 31) * 30,
                    (unit(i, 32) - 0.5) * 3.4, -1.2 + unit(i, 33) * 2.4, 4.5, i % 4 == 0))
    return out


def droplets(image, frame):
    if frame == FRAMES - 1:
        return                          # the last frame is foam only
    for n, (born, x0, y0, vx, vy, gravity, big) in enumerate(particles()):
        t = frame - born
        if t < 1:
            continue
        x = x0 + vx * t
        y = y0 + vy * t + gravity * t * t / 2.0
        if y > BASE + (unit(n, 40) - 0.5) * 6 or y < 0 or not 1 <= x <= W - 2:
            continue                    # back in the sea, or off the frame
        x, y = int(round(x)), int(round(y))
        alpha = 245 - 14 * t
        put(image, x, y, WHITE, alpha)
        if big:
            put(image, x, y + 1, PALE, alpha)
            put(image, x + 1, y + 1, SHADE, alpha * 0.85, under=True)
        else:
            put(image, x + 1, y, SHADE if n % 2 else MID, alpha * 0.8, under=True)
        # A short tail behind a drop that is falling fast.
        if vy + gravity * t > 5:
            put(image, x, y - 1, MID, alpha * 0.55, under=True)


def draw(frame):
    image = Image.new('RGBA', (W, H), (0, 0, 0, 0))
    rings(image, frame)
    column(image, frame)
    froth(image, frame)
    droplets(image, frame)
    return image


def dmi_png(frames):
    sheet = Image.new('RGBA', (W * len(frames), H), (0, 0, 0, 0))
    for i, fr in enumerate(frames):
        sheet.paste(fr, (i * W, 0))
    text = ('# BEGIN DMI\nversion = 4.0\n\twidth = %d\n\theight = %d\n'
            'state = "%s"\n\tdirs = 1\n\tframes = %d\n\tdelay = %s\n\tloop = 1\n# END DMI\n'
            % (W, H, STATE, len(frames), ','.join(str(d) for d in DELAYS)))
    meta = PngImagePlugin.PngInfo()
    meta.add_text('Description', text, zip=True)
    return sheet, meta, text


def turf(path, state):
    """The first frame of a 32px state in another sheet."""
    with Image.open(path) as im:
        text = im.info['Description']
        sheet = im.convert('RGBA')
    index = 0
    for name, dirs, frames in re.findall(r'state = "(.*?)"\n\tdirs = (\d+)\n\tframes = (\d+)', text):
        if name == state:
            cols = sheet.width // 32
            x, y = index % cols * 32, index // cols * 32
            return sheet.crop((x, y, x + 32, y + 32))
        index += int(dirs) * int(frames)
    raise KeyError(state)


def preview(path, frames, scale=4):
    sea = turf(BEACH, 'seadeep')
    night = Image.eval(sea, lambda v: v * 3 // 10)
    night.putalpha(255)
    grounds = [sea, night, turf(FLOORS, 'wood_ship')]
    gap = 4
    sheet = Image.new('RGBA', ((W * scale + gap) * len(frames) + gap,
                               (H * scale + gap) * len(grounds) + gap), (30, 30, 34, 255))
    for r, ground in enumerate(grounds):
        for c, fr in enumerate(frames):
            cell = Image.new('RGBA', (W, H))
            cell.paste(ground, (0, 0))
            cell.paste(ground, (0, 32))
            cell.alpha_composite(fr)
            sheet.paste(cell.resize((W * scale, H * scale), Image.NEAREST),
                        (gap + c * (W * scale + gap), gap + r * (H * scale + gap)))
    Path(path).parent.mkdir(parents=True, exist_ok=True)
    sheet.save(path)


def check(sheet, text):
    with Image.open(ICON) as committed:
        committed.load()
        if committed.info.get('Description') != text:
            return 'metadata differs'
        if committed.size != sheet.size or committed.convert('RGBA').tobytes() != sheet.tobytes():
            return 'pixels differ'
    return None


if __name__ == '__main__':
    drawn = [draw(i) for i in range(FRAMES)]
    sheet, meta, text = dmi_png(drawn)
    if '--check' in sys.argv:
        problem = check(sheet, text)
        if problem:
            sys.exit('%s: %s; rerun %s' % (ICON.relative_to(ROOT), problem, Path(__file__).name))
        print('ok', ICON.relative_to(ROOT))
    else:
        sheet.save(ICON, format='PNG', pnginfo=meta)
        print('wrote', ICON.relative_to(ROOT))
    if '--preview' in sys.argv:
        preview(sys.argv[sys.argv.index('--preview') + 1], drawn)
