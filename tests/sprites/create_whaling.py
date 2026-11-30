"""Whaling gear sprites: the harpoon gun, empty and loaded.

Rebuilds icons/obj/whaling.dmi (32x32, one direction):

  harpoon_gun          an 1870s Svend Foyn style harpoon gun as a carried
                       item: a short, thick iron barrel with a swelled muzzle
                       on a wooden stock and grip, the muzzle empty
  harpoon_gun_loaded   the same with a harpoon in the barrel: the shaft and
                       the barbed iron head stick out of the muzzle

Every pixel is placed by this script from the fixed palettes below (Pillow
only); no external or generated artwork. Each part is drawn on its own layer,
every layer gets a dark outline tinted by the colour it borders, and the light
comes from the top left, as on the gun states of icons/obj/weapons.dmi.

Run it to rebuild the sheet. `--check` verifies the committed sheet matches
(states, sizes, frame counts, delays, pixels), `--preview <png>` writes every
frame enlarged on a grey and a dark background.
Released under Civ13 AGPL-3.0.
"""
import re
import sys
from pathlib import Path
from PIL import Image, PngImagePlugin

ROOT = Path(__file__).resolve().parents[2]
SHEET = ROOT / 'icons' / 'obj' / 'whaling.dmi'

# Ramps run light to dark.
IRON = [(150, 154, 160), (108, 112, 120), (74, 76, 86), (46, 48, 56)]
STEEL = [(206, 210, 214), (160, 166, 174), (112, 118, 128), (74, 78, 88)]
WOOD = [(176, 122, 68), (140, 92, 48), (104, 64, 32), (72, 42, 22)]
BRASS = [(244, 214, 116), (214, 164, 62), (160, 112, 36), (104, 70, 24)]
BORE = (22, 20, 24)            # the empty muzzle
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

    def clipped(self):
        """True when a pixel sits on the sheet edge, so its outline is cut."""
        return any(x in (0, self.w - 1) or y in (0, self.h - 1) for x, y in self.px)


def compose(layers, w=32, h=32):
    """Outline every layer and stack them, lowest first."""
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
    return im


# --- harpoon gun --------------------------------------------------------------

def harpoon_gun(loaded=False):
    stock, guard, barrel, harpoon = Layer(), Layer(), Layer(), Layer()

    # wooden shoulder stock: a deep butt on the left, narrowing to the wrist
    for x in range(2, 12):
        top = 14 if x > 4 else 15
        bottom = 21 - (x - 2) * 4 // 9 if x < 9 else 18
        for y in range(top, bottom + 1):
            colour = WOOD[0] if y == top else WOOD[1] if y < bottom - 1 else WOOD[2]
            if y == bottom:
                colour = WOOD[3]
            stock.put(x, y, colour)
    stock.rect(2, 16, 2, 20, WOOD[2])                    # end grain of the butt
    for x in (5, 8):
        stock.put(x, 17, WOOD[2])                        # grain
    # the pistol grip under the breech
    for n in range(6):
        x = 11 - n // 2
        y = 19 + n
        stock.put(x, y, WOOD[1])
        stock.put(x + 1, y, WOOD[2])
        stock.put(x + 2, y, WOOD[3])
    stock.put(11, 19, WOOD[0])
    # the wooden bed the barrel lies in
    stock.rect(11, 17, 17, 18, WOOD[1])
    stock.rect(11, 18, 17, 18, WOOD[3])
    stock.rect(16, 17, 17, 17, WOOD[2])

    # brass trigger guard and the trigger
    for x, y, c in ((13, 19, 1), (13, 20, 1), (14, 21, 1), (15, 21, 2), (16, 21, 2), (17, 20, 3), (17, 19, 3)):
        guard.put(x, y, BRASS[c])
    guard.put(13, 19, BRASS[0])
    guard.put(15, 19, IRON[1])
    guard.clear = {(14, 19), (14, 20), (15, 20), (16, 19), (16, 20)}

    # the short, thick iron barrel
    tube = [IRON[1], IRON[0], IRON[1], IRON[2], IRON[2], IRON[3]]
    for x in range(10, 21):
        for n, colour in enumerate(tube):
            barrel.put(x, 11 + n, colour)
    for n, colour in enumerate([IRON[0]] + tube + [IRON[3]]):
        barrel.put(10, 10 + n, colour)                   # breech ring
        barrel.put(11, 10 + n, tube[min(n, 5)] if n < 7 else IRON[3])
    barrel.put(9, 13, IRON[1])                           # cascabel knob behind the breech
    barrel.put(9, 14, IRON[3])
    barrel.put(12, 10, IRON[1])                          # the touch hole and its lock
    barrel.put(13, 10, IRON[2])
    for y in range(11, 17):
        barrel.put(15, y, IRON[3] if y > 12 else IRON[2])    # reinforcing band
        barrel.put(14, y, IRON[0] if y < 13 else IRON[1])
    for n, colour in enumerate([IRON[0], IRON[0]] + tube[2:] + [IRON[3], IRON[3]]):
        barrel.put(19, 10 + n, colour)                   # the swelled muzzle
        barrel.put(20, 10 + n, colour)
    barrel.rect(21, 11, 21, 16, IRON[2])                 # the muzzle face, turned to us
    barrel.put(21, 11, IRON[1])
    barrel.put(21, 16, IRON[3])
    barrel.rect(21, 12, 21, 15, BORE)                    # the bore

    layers = [stock, guard, barrel]
    if loaded:
        # the harpoon shaft in the bore and its barbed head beyond the muzzle
        harpoon.rect(21, 13, 28, 14, STEEL[1])
        harpoon.rect(21, 14, 28, 14, STEEL[3])
        harpoon.rect(27, 13, 29, 13, STEEL[0])
        harpoon.rect(27, 14, 29, 14, STEEL[2])
        harpoon.put(30, 13, STEEL[0])                    # the point
        harpoon.put(30, 14, STEEL[1])
        for n, (x, c) in enumerate(((28, 0), (27, 1), (26, 1))):        # barbs swept back
            harpoon.put(x, 12 - n, STEEL[c])
            harpoon.put(x, 15 + n, STEEL[2 if n < 2 else 3])
        layers.append(harpoon)
    return compose(layers)


# --- sheet --------------------------------------------------------------------

def sheet_states():
    return [
        ('harpoon_gun', [harpoon_gun()], None),
        ('harpoon_gun_loaded', [harpoon_gun(loaded=True)], None),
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
