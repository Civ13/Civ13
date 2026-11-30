"""Mine safety sprites: Davy safety lamp, canary cage, mine ventilation fan.

Rebuilds icons/obj/mine_safety.dmi (32x32, one direction):

  safety_lamp        an 1815 Davy lamp, unlit: brass oil vessel, a tall
                     cylinder of wire gauze, a brass cap and a hanging ring
  safety_lamp-on     the same, lit: a small flame behind glowing gauze
                     (2 frames, a gentle flicker)
  canary_cage        a wood and wire miner's cage, the canary on its perch
  canary_cage_down   the same cage, the canary fainted on the cage floor
  mine_fan           a timber and iron fan housing with a radial fan wheel,
                     a drive pulley and a short outlet duct (4 frames, turning)

Every pixel is placed by this script from the fixed palettes below (Pillow
only); no external or generated artwork. Each part is drawn on its own layer,
every layer gets a dark outline tinted by the colour it borders, and the light
comes from the top left, as on the lantern states of icons/obj/lighting.dmi.

Run it to rebuild the sheet. `--check` verifies the committed sheet matches
(states, sizes, frame counts, delays, pixels), `--preview <png>` writes every
frame enlarged on a grey and a dark background.
Released under Civ13 AGPL-3.0.
"""
import math
import re
import sys
from pathlib import Path
from PIL import Image, PngImagePlugin

ROOT = Path(__file__).resolve().parents[2]
SHEET = ROOT / 'icons' / 'obj' / 'mine_safety.dmi'

FLICKER_DELAY = 3      # deciseconds per frame of the lit lamp
FAN_DELAY = 2          # deciseconds per frame of the fan wheel
FAN_FRAMES = 4
BLADES = 6

# Ramps run light to dark.
BRASS = [(244, 214, 116), (214, 164, 62), (160, 112, 36), (104, 70, 24)]
STEEL = [(176, 182, 188), (132, 138, 146), (96, 100, 110), (64, 66, 76)]
IRON = [(132, 136, 142), (92, 96, 104), (62, 64, 72), (40, 42, 48)]
WOOD = [(176, 122, 68), (140, 92, 48), (104, 64, 32), (72, 42, 22)]
DARKWOOD = [(124, 92, 64), (94, 66, 46), (68, 46, 34), (46, 30, 24)]
LEATHER = [(150, 96, 58), (108, 66, 40), (74, 44, 28)]
CANARY = [(255, 240, 120), (250, 214, 48), (214, 164, 30), (158, 112, 22)]
BEAK = (236, 138, 44)
EYE = (24, 20, 18)
HOLLOW = (34, 32, 34)          # the inside of the cage and of the fan casing
FLAME = [(255, 255, 224), (255, 232, 110), (250, 186, 52), (214, 120, 30)]
GLOW = (250, 190, 60)
SHADOW = (0, 0, 0, 60)
OUTLINE = 0.30         # an outline is this fraction of the colour it borders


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


# --- Davy safety lamp ---------------------------------------------------------

def safety_lamp(lit=None):
    """`lit` is None for the unlit lamp, else the flicker frame (0 or 1)."""
    ring, body = Layer(), Layer()

    # the hanging ring: an open loop of iron wire above the cap
    for x, y, c in ((15, 4, 0), (16, 4, 1), (14, 5, 0), (17, 5, 2), (14, 6, 1), (17, 6, 2)):
        ring.put(x, y, IRON[c])
    ring.clear = {(15, 5), (16, 5), (15, 6), (16, 6)}

    # brass cap: a small dome over a wider rim
    body.rect(15, 8, 16, 8, BRASS[1])
    body.put(15, 8, BRASS[0])
    body.rect(14, 9, 17, 9, BRASS[1])
    body.put(14, 9, BRASS[0])
    body.put(17, 9, BRASS[2])
    body.rect(13, 10, 18, 10, BRASS[2])
    body.put(13, 10, BRASS[1])
    body.put(14, 10, BRASS[0])
    body.put(18, 10, BRASS[3])

    # the gauze cylinder between two brass standards
    flame_y = 18
    for y in range(11, 21):
        for x in range(13, 19):
            if x == 13:
                colour = BRASS[1] if y % 3 else BRASS[0]      # lit standard
            elif x == 18:
                colour = BRASS[3] if y % 3 else BRASS[2]      # shaded standard
            else:
                mesh = STEEL[1] if (x + y) % 2 else STEEL[2]
                if x == 14:
                    mesh = STEEL[0] if (x + y) % 2 else STEEL[1]
                elif x == 17:
                    mesh = STEEL[2] if (x + y) % 2 else STEEL[3]
                if lit is not None:
                    reach = math.hypot(x - 15.5, (y - flame_y) * 0.6)
                    warm = max(0.0, 0.62 - 0.14 * reach) + (0.05 if lit else 0.0)
                    mesh = mix(mesh, FLAME[2], warm)
                colour = mesh
            body.put(x, y, colour)
    if lit is not None:
        # the flame shows through the weave: a bright core and a taller tip
        body.put(15, flame_y, FLAME[0])
        body.put(16, flame_y, FLAME[1])
        body.put(15, flame_y + 1, FLAME[1])
        body.put(16, flame_y + 1, FLAME[2])
        body.put(15 + lit, flame_y - 1, FLAME[1])
        body.put(16 - lit, flame_y - 1, FLAME[2])
        if not lit:
            body.put(15, flame_y - 2, FLAME[2])

    # collar and the oil vessel
    body.rect(12, 21, 19, 21, BRASS[1])
    body.put(12, 21, BRASS[0])
    body.put(13, 21, BRASS[0])
    body.put(19, 21, BRASS[3])
    body.put(18, 21, BRASS[2])
    for y in range(22, 27):
        x0, x1 = (11, 20) if y < 26 else (12, 19)
        for x in range(x0, x1 + 1):
            t = (x - 11) / 9.0 + (y - 22) * 0.06
            colour = BRASS[1] if t < 0.45 else BRASS[2] if t < 0.8 else BRASS[3]
            body.put(x, y, colour)
    body.rect(12, 22, 13, 23, BRASS[0])                 # highlight on the shoulder
    body.put(12, 24, BRASS[0])
    body.rect(11, 24, 20, 24, STEEL[2])                 # steel band round the vessel
    body.put(11, 24, STEEL[1])
    body.put(12, 24, STEEL[0])
    body.put(13, 24, STEEL[1])
    body.put(20, 24, STEEL[3])
    body.put(19, 24, STEEL[3])

    glow = []
    if lit is not None:
        strength = (58, 34, 18) if not lit else (48, 28, 14)
        for y in range(9, 24):
            for x in range(9, 23):
                if (x, y) in body.px:
                    continue
                d = max(12 - x, x - 19, 0) + max(0, abs(y - 17) - 4) * 0.5
                if 1 <= d < 4:
                    glow.append(((x, y), GLOW + (strength[int(d) - 1],)))
    return compose([ring, body], glow=glow)


# --- canary cage --------------------------------------------------------------

def canary_cage(down=False):
    handle, cage = Layer(), Layer()

    # carry handle: an iron wire bail over the roof
    for x in range(13, 19):
        handle.put(x, 4, IRON[0] if x < 16 else IRON[1])
    for x, c in ((12, 0), (19, 2)):
        handle.put(x, 5, IRON[c])
        handle.put(x, 6, IRON[c])
        handle.put(x, 7, IRON[c])

    # wooden roof and floor
    cage.rect(7, 8, 24, 9, WOOD[1])
    cage.rect(7, 8, 23, 8, WOOD[0])
    cage.put(24, 9, WOOD[2])
    cage.rect(7, 25, 24, 27, WOOD[1])
    cage.rect(7, 25, 23, 25, WOOD[0])
    cage.rect(8, 27, 24, 27, WOOD[2])
    cage.rect(24, 26, 24, 27, WOOD[3])
    for x in (11, 16, 21):                               # plank joints in the base
        cage.put(x, 26, WOOD[2])
    # the hollow inside and the corner posts
    cage.rect(9, 10, 22, 24, HOLLOW)
    cage.rect(7, 10, 8, 24, WOOD[1])
    cage.rect(7, 10, 7, 24, WOOD[0])
    cage.rect(23, 10, 24, 24, WOOD[2])
    cage.rect(24, 10, 24, 24, WOOD[3])
    # wire bars and one cross wire
    for x in range(10, 22, 2):
        cage.rect(x, 10, x, 24, IRON[1] if x < 16 else IRON[2])
        cage.put(x, 10, IRON[0])
    cage.rect(9, 12, 22, 12, IRON[2])
    for x in range(10, 22, 2):
        cage.put(x, 12, IRON[0])
    # the perch
    cage.rect(9, 20, 22, 20, DARKWOOD[1])
    cage.rect(9, 20, 14, 20, DARKWOOD[0])

    if not down:
        # sitting on the perch, facing right
        cage.rect(13, 16, 17, 19, CANARY[1])             # body
        cage.rect(13, 16, 15, 17, CANARY[0])
        cage.rect(14, 19, 17, 19, CANARY[2])
        cage.put(13, 19, CANARY[2])
        cage.put(17, 18, CANARY[2])
        cage.rect(16, 13, 18, 15, CANARY[1])             # head
        cage.rect(16, 13, 17, 13, CANARY[0])
        cage.put(16, 14, CANARY[0])
        cage.put(18, 15, CANARY[2])
        cage.put(18, 14, EYE)
        cage.put(19, 14, BEAK)
        cage.put(14, 18, CANARY[3])                      # folded wing
        cage.put(15, 18, CANARY[2])
        cage.put(12, 18, CANARY[2])                      # tail, down behind the perch
        cage.put(12, 19, CANARY[2])
        cage.put(11, 20, CANARY[3])
        cage.put(11, 19, CANARY[2])
        cage.put(15, 20, BEAK)                           # feet gripping the perch
        cage.put(16, 20, BEAK)
    else:
        # on its back on the cage floor, feathers ruffled, feet in the air
        cage.rect(11, 23, 16, 24, CANARY[1])             # body
        cage.rect(12, 22, 15, 22, CANARY[1])
        cage.put(12, 22, CANARY[0])
        cage.put(13, 23, CANARY[0])
        cage.rect(11, 24, 16, 24, CANARY[2])
        cage.put(13, 24, CANARY[3])
        cage.put(15, 23, CANARY[3])                      # a wing fallen open
        cage.rect(17, 22, 19, 24, CANARY[1])             # head, lolling to the right
        cage.put(17, 22, CANARY[0])
        cage.rect(17, 24, 19, 24, CANARY[2])
        cage.put(18, 23, EYE)
        cage.put(20, 23, BEAK)
        cage.put(10, 24, CANARY[2])                      # tail flat on the floor
        cage.put(9, 24, CANARY[3])
        cage.put(11, 22, CANARY[2])                      # ruffled feathers standing up
        cage.put(16, 21, CANARY[2])
        cage.put(10, 23, CANARY[3])
        for x in (13, 15):                               # legs straight up
            cage.put(x, 21, BEAK)
            cage.put(x, 20, BEAK)
        cage.rect(9, 20, 22, 20, DARKWOOD[1])            # the empty perch behind them
        cage.rect(9, 20, 12, 20, DARKWOOD[0])
        for x in (13, 15):
            cage.put(x, 20, BEAK)
        cage.put(21, 24, CANARY[1])                      # a loose feather
    return compose([handle, cage], shadow=[(x, 29) for x in range(8, 26)])


# --- mine ventilation fan -----------------------------------------------------

def mine_fan(frame=0):
    belt, pulley, duct, casing = Layer(), Layer(), Layer(), Layer()
    cx, cy = 13.0, 16.0                                  # the fan shaft
    turn = frame / FAN_FRAMES

    # leather drive belt running from the pulley away behind the casing
    px, py = 27.0, 23.0
    belt.rect(22, 20, 27, 20, LEATHER[0])
    belt.rect(22, 26, 27, 26, LEATHER[2])
    for x in range(22, 28):                              # stitching travels with the belt
        if (x + frame) % 4 == 0:
            belt.put(x, 20, LEATHER[1])
            belt.put(x, 26, LEATHER[1])

    # drive pulley: an iron rim, four spokes, a brass boss
    for y in range(19, 28):
        for x in range(23, 31):
            d = math.hypot(x - px, y - py)
            if d <= 3.6:
                if d > 2.5:
                    lit = (x - px) + (y - py) < 0
                    pulley.put(x, y, IRON[0] if lit else IRON[2])
                else:
                    pulley.put(x, y, IRON[3])
    for k in range(4):
        a = (k + turn) * math.pi / 2
        pulley.line(px, py, px + 2.0 * math.cos(a), py + 2.0 * math.sin(a), IRON[0])
    pulley.put(27, 23, BRASS[1])

    # outlet duct: a short boarded trunk leading off to the right
    duct.rect(22, 7, 29, 15, DARKWOOD[1])
    duct.rect(22, 7, 29, 8, DARKWOOD[0])
    duct.rect(22, 14, 29, 15, DARKWOOD[2])
    for y in (10, 13):                                   # board joints
        duct.rect(22, y, 29, y, DARKWOOD[3])
    for x in (25, 29):                                   # iron hoops
        duct.rect(x, 7, x, 15, IRON[1])
        duct.put(x, 7, IRON[0])
        duct.put(x, 8, IRON[0])
        duct.rect(x, 14, x, 15, IRON[2])

    # timber casing: a boarded drum on a sill, banded with iron
    for y in range(4, 28):
        for x in range(1, 26):
            inside = (math.hypot(x - cx, y - cy) <= 11.6 and y <= cy) or (cy < y and 2 <= x <= 24)
            if not inside:
                continue
            board = (x + 1) % 4 == 0
            if board:
                colour = WOOD[2]
            elif x + (y - 4) < 14:
                colour = WOOD[0]
            elif x > 20 or y > 24:
                colour = WOOD[2]
            else:
                colour = WOOD[1]
            casing.put(x, y, colour)
    casing.rect(1, 28, 26, 29, DARKWOOD[1])              # the sill beam
    casing.rect(1, 28, 25, 28, DARKWOOD[0])
    casing.rect(2, 29, 26, 29, DARKWOOD[2])
    for x in (4, 22):                                    # holding-down bolts
        casing.put(x, 28, IRON[0])

    # the open eye of the casing with the wheel in it
    for y in range(4, 28):
        for x in range(1, 26):
            d = math.hypot(x - cx, y - cy)
            if d <= 8.5:
                casing.put(x, y, HOLLOW)
            elif d <= 9.9:
                lit = (x - cx) + (y - cy) < -1
                casing.put(x, y, IRON[0] if lit else IRON[2] if (x - cx) + (y - cy) > 6 else IRON[1])
    sector = 2 * math.pi / BLADES
    for y in range(7, 26):
        for x in range(4, 23):
            d = math.hypot(x - cx, y - cy)
            if not 2.0 < d <= 7.9:
                continue
            # each blade is a plate: a bright leading edge, a shaded trailing one
            part = ((math.atan2(y - cy, x - cx) - turn * sector) % sector) / sector
            width = 0.34 + 0.9 / d                       # plates keep their width at the hub
            if part < width:
                t = part / width
                casing.put(x, y, STEEL[0] if t > 0.66 else STEEL[1] if t > 0.3 else STEEL[3])
    for y in range(14, 19):                              # hub
        for x in range(11, 16):
            if math.hypot(x - cx, y - cy) <= 2.3:
                casing.put(x, y, IRON[1] if (x - cx) + (y - cy) <= 0 else IRON[3])
    casing.put(13, 16, BRASS[1])
    casing.put(12, 15, IRON[0])
    # iron straps across the boards
    for x in range(2, 25):
        if (x, 26) in casing.px and casing.px[(x, 26)] != HOLLOW:
            casing.put(x, 26, IRON[1] if x < 20 else IRON[2])
    for x in (3, 9, 15, 21):
        casing.put(x, 26, IRON[0])                       # rivets

    shadow = [(x, 31) for x in range(2, 30)]
    return compose([belt, pulley, duct, casing], shadow=shadow)


# --- sheet --------------------------------------------------------------------

def sheet_states():
    return [
        ('safety_lamp', [safety_lamp()], None),
        ('safety_lamp-on', [safety_lamp(0), safety_lamp(1)], FLICKER_DELAY),
        ('canary_cage', [canary_cage()], None),
        ('canary_cage_down', [canary_cage(down=True)], None),
        ('mine_fan', [mine_fan(f) for f in range(FAN_FRAMES)], FAN_DELAY),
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


def preview(path, states, scale=4):
    """Every frame, enlarged, on a neutral grey and on a dark ground."""
    grounds = [(128, 128, 128, 255), (30, 30, 34, 255)]
    gap = 2
    frames = [f for _, fr, _ in states for f in fr]
    w, h = frames[0].size
    rows = []
    for ground in grounds:
        row = Image.new('RGBA', ((w + gap) * len(frames) + gap, h + gap * 2), (64, 64, 68, 255))
        for i, im in enumerate(frames):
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
