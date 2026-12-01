"""Era instrument item sprites: lyre, lute, harp, guitar, banjo, cornet.

Rebuilds one sheet:

  icons/obj/era_instruments.dmi (32x32, one direction, one frame each)
    lyre     a Classical Greek lyre: tortoiseshell sound box, two horn arms,
             a crossbar and five strings
    lute     a medieval lute: pale soundboard over a striped bowl back, short
             neck, pegbox bent sharply back
    harp     a small medieval frame harp: slanted sound box, curved neck,
             carved bowed pillar, seven strings
    guitar   a 19th-century acoustic guitar: figure-eight body, round sound
             hole, fretted neck, headstock
    banjo    a five-string banjo: skin head in a metal rim, long neck with the
             fifth-string peg on its side
    cornet   a brass cornet: wound tubing, three piston valves, bell,
             silver mouthpiece

Every pixel is placed by this script from the fixed palettes below (Pillow
only); no external or generated artwork. The instruments are drawn at the
scale of the "violin", "shamisen" and "trombone" states of
icons/obj/musician.dmi. Each part is drawn on its own layer, every layer gets
a dark outline tinted by the colour it borders, and the light comes from the
top left.

Run it to rebuild the sheet. `--check` verifies the committed sheet matches,
`--preview <png>` writes every state enlarged on a grey and a dark background.
Released under Civ13 AGPL-3.0.
"""
import math
import re
import sys
from pathlib import Path
from PIL import Image, PngImagePlugin

ROOT = Path(__file__).resolve().parents[2]
SHEET = ROOT / 'icons' / 'obj' / 'era_instruments.dmi'
SIZE = 32

# Ramps run light to dark.
SHELL = [(226, 160, 66), (178, 108, 40), (122, 66, 26), (74, 38, 18)]       # tortoiseshell
HORN = [(240, 228, 194), (206, 184, 138), (156, 130, 92), (106, 84, 58)]
WOOD = [(204, 148, 84), (166, 110, 56), (122, 76, 38), (84, 50, 26)]
PALEWOOD = [(240, 206, 140), (220, 176, 104), (184, 138, 74), (140, 100, 52)]   # spruce
DARKWOOD = [(124, 82, 52), (92, 58, 38), (66, 40, 28), (44, 27, 20)]
EBONY = [(92, 78, 74), (62, 50, 50), (42, 33, 35), (28, 22, 24)]
BRASS = [(252, 230, 136), (224, 178, 72), (172, 122, 42), (114, 78, 28)]
STEEL = [(226, 230, 234), (170, 176, 184), (114, 120, 130), (72, 76, 86)]
SKIN = [(246, 240, 222), (232, 222, 196), (206, 192, 162), (170, 154, 126)]     # drum head
GUT = (244, 236, 204)          # strings
WIRE = (142, 140, 136)         # strings seen against a pale head
PEARL = (250, 248, 240)
OUTLINE = 0.30                 # an outline is this fraction of the colour it borders
ROOT2 = math.sqrt(2)


class Layer:
    """One part of a sprite: a sparse set of opaque pixels."""

    def __init__(self, outline=True):
        self.px, self.outline = {}, outline

    def put(self, x, y, colour):
        x, y = int(x), int(y)
        assert 0 <= x < SIZE and 0 <= y < SIZE, (x, y)
        self.px[(x, y)] = tuple(colour[:3])

    def rect(self, x0, y0, x1, y1, colour):
        for y in range(y0, y1 + 1):
            for x in range(x0, x1 + 1):
                self.put(x, y, colour)

    def blob(self, points, ramp, base=1):
        """Fill a shape: its top and left edges lit, its bottom and right edges shaded."""
        points = set(points)
        for x, y in points:
            if (x - 1, y) not in points or (x, y - 1) not in points:
                tone = base - 1
            elif (x + 1, y) not in points or (x, y + 1) not in points:
                tone = base + 1
            else:
                tone = base
            self.put(x, y, ramp[max(0, min(len(ramp) - 1, tone))])

    def clipped(self):
        """True when a pixel sits on the sheet edge, so its outline is cut."""
        return any(x in (0, SIZE - 1) or y in (0, SIZE - 1) for x, y in self.px)


def grid():
    """Every pixel with the coordinates of its centre."""
    for y in range(SIZE):
        for x in range(SIZE):
            yield x, y, x + 0.5, y + 0.5


def ellipse(cx, cy, rx, ry):
    return {(x, y) for x, y, px, py in grid() if ((px - cx) / rx) ** 2 + ((py - cy) / ry) ** 2 <= 1}


def curve(points, steps=12):
    """A smooth polyline through the points (Catmull-Rom)."""
    pts = [points[0]] + list(points) + [points[-1]]
    out = []
    for i in range(1, len(pts) - 2):
        p0, p1, p2, p3 = pts[i - 1], pts[i], pts[i + 1], pts[i + 2]
        for n in range(steps):
            t = n / steps
            out.append(tuple(
                0.5 * (2 * p1[k] + (p2[k] - p0[k]) * t + (2 * p0[k] - 5 * p1[k] + 4 * p2[k] - p3[k]) * t * t
                       + (3 * p1[k] - p0[k] - 3 * p2[k] + p3[k]) * t ** 3) for k in (0, 1)))
    out.append(tuple(points[-1]))
    return out


def distance(px, py, line):
    """Distance from a point to a polyline, and how far along it (0..1) the nearest point lies."""
    best, where = 1e9, 0.0
    for i in range(len(line) - 1):
        (ax, ay), (bx, by) = line[i], line[i + 1]
        dx, dy = bx - ax, by - ay
        span = dx * dx + dy * dy
        t = 0.0 if not span else max(0.0, min(1.0, ((px - ax) * dx + (py - ay) * dy) / span))
        d = math.hypot(px - ax - dx * t, py - ay - dy * t)
        if d < best:
            best, where = d, (i + t) / (len(line) - 1)
    return best, where


def stroke(line, radius):
    """The pixels within `radius` of a polyline; radius may be a function of the position along it."""
    out = set()
    for x, y, px, py in grid():
        d, t = distance(px, py, line)
        if d <= (radius(t) if callable(radius) else radius):
            out.add((x, y))
    return out


def compose(layers):
    """Outline every layer and stack them, lowest first."""
    im = Image.new('RGBA', (SIZE, SIZE), (0, 0, 0, 0))
    for layer in layers:
        assert not layer.clipped(), 'a part reaches the edge of the tile'
        edge = {}
        if layer.outline:
            for (x, y), colour in layer.px.items():
                for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                    p = (x + dx, y + dy)
                    if p in layer.px:
                        continue
                    dark = tuple(int(c * OUTLINE) for c in colour)
                    if p not in edge or sum(dark) < sum(edge[p]):
                        edge[p] = dark
        for p, colour in list(edge.items()) + list(layer.px.items()):
            im.putpixel(p, colour + (255,))
    return im


# --- lyre -------------------------------------------------------------------

def lyre():
    cx = 16.5                                             # the centre of pixel column 16
    arms, box, bar, strings, bridge = Layer(), Layer(), Layer(), Layer(outline=False), Layer()

    # two horn arms, bowing out from the box and back in under the crossbar
    left = curve([(11.5, 21.0), (8.3, 16.0), (7.6, 10.5), (9.4, 5.5), (11.2, 2.4)])
    for side in (1, -1):
        line = [(cx + side * (x - cx), y) for x, y in left]
        arms.blob(stroke(line, lambda t: 1.35 - 0.45 * t), HORN)

    # the tortoiseshell sound box: scutes separated by dark seams
    shell = ellipse(cx, 23.6, 7.4, 6.3)
    box.blob(shell, SHELL)
    for x, y in shell:
        edge = any((x + dx, y + dy) not in shell for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)))
        if edge:
            continue
        off = abs(x - 16)
        seam = (off == 3 and y >= 23) or (off < 3 and y in (25, 28)) or (off > 3 and y in (24, 27))
        if seam:
            box.put(x, y, SHELL[3])
        elif (x, y) in ((14, 26), (15, 26), (14, 23), (11, 25), (10, 25), (18, 26), (21, 25), (14, 29)):
            box.put(x, y, SHELL[0])                       # a glint on each scute
    for x, y in shell:                                    # the far side falls into shade
        if x - 16 + (y - 23) >= 7 and box.px[(x, y)] == SHELL[1]:
            box.put(x, y, SHELL[2])

    # the crossbar (yoke) with a knob at each end
    bar.rect(7, 5, 25, 5, WOOD[0])
    bar.rect(7, 6, 25, 6, WOOD[2])
    for x in (6, 26):
        bar.rect(x, 4, x, 7, WOOD[1])
        bar.put(x, 4, WOOD[0])
        bar.put(x, 7, WOOD[3])

    # five strings from their leather wraps on the bar to the bridge
    for x in (12, 14, 16, 18, 20):
        bar.put(x, 5, HORN[0])
        bar.put(x, 6, HORN[2])
        for y in range(7, 22):
            strings.put(x, y, GUT if x <= 16 else HORN[1])
    bridge.rect(11, 22, 21, 22, HORN[1])
    bridge.put(11, 22, HORN[0])
    bridge.put(21, 22, HORN[2])
    return compose([arms, box, bar, strings, bridge])


# --- lute -------------------------------------------------------------------

def lute():
    ox, oy = 4.4, 24.4                                    # the tail end of the body
    length, neck_end = 20.0, 28.6                         # along the axis, up and to the right
    body, neck, pegbox, strings = Layer(), Layer(), Layer(), Layer(outline=False)

    def half(u):                                          # half-width of the pear soundboard
        t = max(0.0, min(1.0, u / length))
        return 6.3 * math.sin(math.pi * t ** 0.60) ** 0.85

    def bowl(u):                                          # how much of the bowl back shows below it
        t = max(0.0, min(1.0, u / length))
        return 4.6 * math.sin(math.pi * t ** 0.75) ** 0.7

    for x, y, px, py in grid():
        u = ((px - ox) - (py - oy)) / ROOT2               # along the instrument
        v = ((px - ox) + (py - oy)) / ROOT2               # across it, away from the light
        if 0 <= u <= length:
            w, b = half(u), bowl(u)
            if -w <= v <= w and w > 0.5:
                rose = math.hypot(u - 9.2, v)
                if rose <= 1.75:                          # the carved rose
                    body.put(x, y, DARKWOOD[2] if rose > 0.8 or v < 0 else DARKWOOD[0])
                elif 2.8 <= u <= 4.0 and abs(v) <= 3.3:   # the bridge
                    body.put(x, y, DARKWOOD[1])
                else:
                    body.put(x, y, PALEWOOD[0] if v < -w + 1.3 else PALEWOOD[1])
            elif w < v <= w + b:                          # the ribs of the bowl, light and dark staves
                stave = int((v - w) / (b + 0.01) * 3)
                body.put(x, y, (WOOD[0], DARKWOOD[2], WOOD[1])[min(stave, 2)])
        if length - 0.5 <= u <= neck_end and abs(v) <= 1.45:
            neck.put(x, y, EBONY[0] if v < -0.4 else EBONY[2])

    # the pegbox, bent back almost square to the neck
    nx, ny = ox + neck_end / ROOT2, oy - neck_end / ROOT2
    line = [(nx + 0.3, ny + 0.3), (nx + 6.2 * 0.62, ny + 6.2 * 0.78)]
    pegbox.blob(stroke(line, lambda t: 1.5 - 0.35 * t), DARKWOOD)
    for t, side in ((0.3, -1), (0.62, -1), (0.95, -1), (0.45, 1), (0.8, 1)):
        px = line[0][0] + (line[1][0] - line[0][0]) * t
        py = line[0][1] + (line[1][1] - line[0][1]) * t
        pegbox.put(px + side * 2.2 * 0.78, py - side * 2.2 * 0.62, HORN[1] if side < 0 else HORN[2])

    for n in range(0, 200):                               # the courses, bridge to nut
        u = 4.0 + (neck_end - 4.6) * n / 199
        x, y = ox + u / ROOT2, oy - u / ROOT2
        if math.hypot(u - 9.2, 0) > 1.75:
            strings.put(x, y, GUT if u > length - 0.5 else PALEWOOD[3])
    return compose([body, neck, strings, pegbox])


# --- harp -------------------------------------------------------------------

def harp():
    box, pillar, neck, strings, pins = Layer(), Layer(), Layer(), Layer(outline=False), Layer(outline=False)

    # the sound box slants from the player's shoulder down to the foot
    top, foot = (25.3, 5.0), (13.6, 26.6)
    spine = [top, foot]
    shape = stroke(spine, lambda t: 1.6 + 0.8 * t)
    box.blob(shape, WOOD)
    for x, y in shape:                                    # the string band down its face
        d, t = distance(x + 0.5, y + 0.5, [(top[0] - 1.2, top[1]), (foot[0] - 1.6, foot[1])])
        if d <= 0.5 and 0.06 < t < 0.9:
            box.put(x, y, DARKWOOD[1])

    # the bowed fore-pillar, carved with a scroll at its head and bands down its length
    bow = curve([(6.6, 6.4), (4.4, 12.5), (5.0, 20.0), (9.6, 27.6)])
    shape = stroke(bow, 1.25)
    pillar.blob(shape, WOOD)
    for x, y in shape:
        d, t = distance(x + 0.5, y + 0.5, bow)
        if any(abs(t - mark) < 0.022 for mark in (0.24, 0.44, 0.64)):
            pillar.put(x, y, DARKWOOD[2] if d > 0.5 else DARKWOOD[1])
    pillar.blob(ellipse(6.4, 5.4, 2.3, 2.3), WOOD)
    pillar.put(6, 5, DARKWOOD[1])
    pillar.put(5, 5, WOOD[0])
    # a foot under the box and pillar
    pillar.blob({(x, y) for x in range(8, 15) for y in (28, 29)} | {(7, 29), (15, 29)}, DARKWOOD)

    # the harmonic curve along the top
    sweep = curve([(7.5, 5.6), (12.5, 7.6), (18.5, 6.4), (23.0, 3.2), (26.0, 3.4)])
    shape = stroke(sweep, lambda t: 1.3 - 0.2 * t)
    neck.blob(shape, WOOD)

    # seven strings from the tuning pins down to the sound box
    for x in range(9, 23, 2):
        ys = [y for y in range(SIZE) if (x, y) in neck.px]
        y = max(ys) + 1
        pins.put(x, max(ys), BRASS[0])
        while (x, y) not in box.px and (x, y) not in pillar.px and y < 28:
            strings.put(x, y, GUT if x < 17 else HORN[1])
            y += 1
    return compose([box, pillar, strings, neck, pins])


# --- guitar -----------------------------------------------------------------

def guitar():
    cx = 16.5
    body, board, head, strings = Layer(), Layer(), Layer(), Layer(outline=False)

    # the figure-eight body: a small upper bout, a waist and a wide lower bout
    shape = ellipse(cx, 16.9, 5.1, 4.5) | ellipse(cx, 24.2, 6.6, 5.6)
    for x, y in shape:
        rim = any((x + dx, y + dy) not in shape for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)))
        if rim:                                           # the dark binding
            body.put(x, y, WOOD[2] if (x + 0.5 - cx) + (y - 21) < 0 else WOOD[3])
        elif (x + 0.5 - cx) + (y - 21) > 6.5:
            body.put(x, y, PALEWOOD[2])
        elif (x - 1, y - 1) not in shape or (x - 2, y) not in shape or (x, y - 2) not in shape:
            body.put(x, y, PALEWOOD[0])
        else:
            body.put(x, y, PALEWOOD[1])
    for x, y in ellipse(cx, 19.0, 2.4, 2.4):              # the sound hole and its rosette
        body.put(x, y, DARKWOOD[1])
    for x, y in ellipse(cx, 19.0, 1.6, 1.6):
        body.put(x, y, EBONY[3])
    body.rect(13, 25, 19, 25, DARKWOOD[1])                # the bridge
    body.rect(13, 26, 19, 26, DARKWOOD[3])
    body.rect(14, 25, 18, 25, HORN[0])                    # the saddle

    # the fretted fingerboard, running onto the body as far as the sound hole
    for y in range(5, 17):
        fret = y % 2 == 1 and y < 16
        for x in (15, 16, 17):
            if fret:
                board.put(x, y, STEEL[1] if x == 15 else STEEL[2])
            else:
                board.put(x, y, EBONY[0] if x == 15 else EBONY[2])

    # the headstock and its six pegs
    head.blob({(x, y) for x in range(14, 19) for y in range(1, 5)} - {(14, 4), (18, 4)}, WOOD)
    head.put(16, 2, DARKWOOD[1])
    head.put(16, 3, DARKWOOD[1])
    for y in (1, 3):
        head.put(13, y, HORN[0])
        head.put(19, y, HORN[2])

    for y in range(21, 25):                               # the strings below the sound hole
        strings.put(15, y, PEARL)
        strings.put(17, y, PALEWOOD[3])
    return compose([body, board, head, strings])


# --- banjo ------------------------------------------------------------------

def banjo():
    cx = cy = 21.5                                        # the centre of the drum
    neck, drum, head, strings = Layer(), Layer(), Layer(), Layer(outline=False)
    rim, skin = 7.6, 6.0

    for x, y, px, py in grid():
        u = (-(px - cx) - (py - cy)) / ROOT2              # along the neck, up and to the left
        v = ((px - cx) - (py - cy)) / ROOT2               # across it, towards the top right
        r = math.hypot(px - cx, py - cy)
        if rim - 2.5 <= u <= 22.0 and (abs(v) <= 1.45 or (0 < v <= 2.2 and u <= 14.0)):
            if v > 1.45:                                  # the widened side that carries the fifth string
                neck.put(x, y, WOOD[1])
            elif int(u * 0.62) % 2 == 0 and abs(v) < 1.0 and u > rim:
                neck.put(x, y, STEEL[1])                  # frets
            else:
                neck.put(x, y, EBONY[0] if v > 0.4 else EBONY[2])
        if 22.0 < u <= 27.2 and abs(v) <= 2.25 - 0.12 * (u - 22.0):
            head.put(x, y, WOOD[0] if (v > 0.9 or u > 26.3) else WOOD[1] if v > -1.0 else WOOD[2])
        if r <= rim:
            lit = -((px - cx) + (py - cy)) / ROOT2 / rim  # 1 at the top left, -1 at the bottom right
            if r > skin:                                  # the metal rim and its bracket hooks
                turn = math.degrees(math.atan2(py - cy, px - cx)) % 30
                if r > skin + 0.5 and min(turn, 30 - turn) < 4.5:
                    drum.put(x, y, STEEL[3] if lit < 0.2 else STEEL[2])
                else:
                    drum.put(x, y, STEEL[0] if lit > 0.45 else STEEL[1] if lit > -0.35 else STEEL[2])
            elif r > skin - 1.0 and lit < -0.2:
                drum.put(x, y, SKIN[2])
            else:
                drum.put(x, y, SKIN[0] if lit > 0.35 and r > skin - 1.6 else SKIN[1])

    for n in range(200):                                  # the strings across the head to the tailpiece
        u = -rim + 1.0 + (2 * rim - 1.5) * n / 199
        x, y = cx - u / ROOT2, cy - u / ROOT2
        if u < skin - 0.2:
            strings.put(x, y, WIRE)
    for d in (-1, 0, 1):                                  # the bridge
        strings.put(cx + 2.0 + d, cy + 2.0 - d, DARKWOOD[2])
    strings.put(cx + 4.3, cy + 4.3, STEEL[3])             # the tailpiece

    # four pegs on the headstock, the fifth on the side of the neck
    for u, v in ((23.6, 2.9), (25.9, 2.6), (23.6, -2.9), (25.9, -2.6), (13.4, 2.9)):
        (neck if u < 20 else head).put(cx + (-u + v) / ROOT2, cy + (-u - v) / ROOT2, HORN[0] if v > 0 else HORN[2])
    return compose([neck, head, drum, strings])


# --- cornet -----------------------------------------------------------------

def cornet():
    loop, tube, valves, mouth, caps = Layer(), Layer(), Layer(), Layer(), Layer()

    # the wound tubing: a loop under the main tube, with the tuning slide inside it
    def ring(x0, y0, x1, y1, r):
        out = set()
        for x, y, px, py in grid():
            qx = min(max(px, x0 + r), x1 - r)
            qy = min(max(py, y0 + r), y1 - r)
            if (px < x0 + r or px > x1 - r) and (py < y0 + r or py > y1 - r):
                d = r - math.hypot(px - qx, py - qy)
            else:
                d = min(px - x0, x1 - px, py - y0, y1 - py)
            if 0 <= d < 2.0:
                out.add((x, y))
        return out
    loop.blob(ring(6.0, 12.0, 26.0, 22.0, 4.5), BRASS)
    for x in range(8, 11):                                # a water key and a stay on the loop
        loop.put(x, 17, BRASS[2])
        loop.put(x, 18, BRASS[3])

    # the main tube, flaring into the bell at the right
    for x in range(5, 29):
        flare = 0 if x < 21 else ((x - 21) / 7.0) ** 1.9 * 4.2
        top, bottom = int(round(12 - flare)), int(round(13 + flare))
        for y in range(top, bottom + 1):
            if x == 28:                                   # the rolled rim of the bell
                tube.put(x, y, BRASS[0] if y < 13 else BRASS[1])
            elif y == top:
                tube.put(x, y, BRASS[0])
            elif y == bottom:
                tube.put(x, y, BRASS[3] if x >= 21 else BRASS[2])
            else:
                tube.put(x, y, BRASS[1] if y <= 13 else BRASS[2])
    tube.put(27, 10, PEARL)                               # a glint on the bell
    tube.put(26, 11, BRASS[0])

    # three piston valves through the tubing
    for x in (12, 15, 18):
        valves.rect(x, 10, x, 23, BRASS[0])
        valves.rect(x + 1, 10, x + 1, 23, BRASS[2])
        valves.put(x, 10, PEARL)
        valves.put(x, 23, BRASS[1])
        valves.put(x + 1, 23, BRASS[3])
        caps.rect(x, 7, x, 8, STEEL[1])                   # the stem
        caps.put(x, 6, PEARL)                             # the finger button
        caps.put(x + 1, 6, STEEL[1])

    # the silver mouthpiece
    mouth.rect(3, 12, 4, 12, STEEL[0])
    mouth.rect(3, 13, 4, 13, STEEL[2])
    mouth.rect(2, 11, 2, 14, STEEL[1])
    mouth.put(2, 11, STEEL[0])
    return compose([loop, mouth, tube, caps, valves])


# --- sheet ------------------------------------------------------------------

def states():
    return [
        ('lyre', [lyre()], None),
        ('lute', [lute()], None),
        ('harp', [harp()], None),
        ('guitar', [guitar()], None),
        ('banjo', [banjo()], None),
        ('cornet', [cornet()], None),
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
    found = []
    for name, dirs, count, delay in re.findall(
            r'state = "(.*)"\n\tdirs = (\d+)\n\tframes = (\d+)\n(?:\tdelay = (.*)\n)?', text):
        assert dirs == '1', name
        found.append((name, int(count), [float(d) for d in delay.split(',')] if delay else []))
    return found, (w, h), im.convert('RGBA')


def check(path, states):
    """Fail unless the sheet on disk is exactly what this script draws."""
    want, text = build_sheet(states)
    found, size, sheet = read_dmi(path)
    expected = [(n, len(fr), [float(d)] * len(fr) if d is not None else []) for n, fr, d in states]
    assert found == expected, '%s: states %r, expected %r' % (path.name, found, expected)
    assert size == (SIZE, SIZE), '%s: frame size %r' % (path.name, size)
    assert sheet.size == want.size and sheet.tobytes() == want.tobytes(), '%s: pixels differ' % path.name
    for i, (name, _, _) in enumerate(found):
        frame = sheet.crop((i * SIZE, 0, (i + 1) * SIZE, SIZE))
        box = frame.getbbox()
        assert box, '%s: "%s" is empty' % (path.name, name)
        assert max(box[2] - box[0], box[3] - box[1]) >= 16, '%s: "%s" is too small: %r' % (path.name, name, box)
        alphas = {value for _, value in frame.getchannel('A').getcolors()}
        assert alphas <= {0, 255}, '%s: "%s" has soft pixels' % (path.name, name)
    print('%s: ok - %s' % (path.relative_to(ROOT), ', '.join('%s x%d' % (n, c) for n, c, _ in found)))


def preview(path, states, scale=4):
    """Every state, enlarged, on a neutral grey and on a dark ground."""
    grounds = [(128, 128, 128, 255), (30, 30, 34, 255)]
    gap = 2
    frames = [f for _, fr, _ in states for f in fr]
    rows = []
    for ground in grounds:
        row = Image.new('RGBA', ((SIZE + gap) * len(frames) + gap, SIZE + gap * 2), (64, 64, 68, 255))
        for i, im in enumerate(frames):
            tile = Image.new('RGBA', (SIZE, SIZE), ground)
            tile.alpha_composite(im)
            row.paste(tile, (gap + i * (SIZE + gap), gap))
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
    drawn = states()
    if '--check' in argv:
        check(SHEET, drawn)
        return 0
    write_dmi(SHEET, drawn)
    check(SHEET, drawn)
    if '--preview' in argv:
        target = argv[argv.index('--preview') + 1]
        preview(target, drawn)
        print('preview: %s' % target)
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
