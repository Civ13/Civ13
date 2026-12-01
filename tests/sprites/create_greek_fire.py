"""Hand-placed sprites for Byzantine Greek fire: the hand-thrown clay fire pot
with its cloth wick, and the bronze siphon on its trestle with a hand pump and
a bronze-bound cask. Every pixel is placed by this script from a fixed palette
(Pillow only); no external or generated artwork. Lit from the upper left, in a
dark outline.

    python3 tests/sprites/create_greek_fire.py [--check] [--preview sheet.png]

It writes three sheets:

  icons/obj/greek_fire.dmi
      fire_pot          round-bellied fired-clay grenade, stoppered, cloth wick
      fire_pot_lit      the same with the wick burning (4 frames, 1 ds)
      siphon            4 dirs; the beast-head nozzle points the way it faces,
                        the pump and the cask trail behind
      siphon_firing     4 dirs, the same with a burst of flame at the nozzle
  icons/mob/items/lefthand_greek_fire.dmi, righthand_greek_fire.dmi
      fire_pot held, 4 dirs, placed like the blasting charge in
      lefthand_earthworking.dmi / righthand_earthworking.dmi

`--check` writes nothing and fails when a committed sheet differs from what
this script draws. `--preview <png>` writes an enlarged review sheet of every
state and direction. Released under Civ13 AGPL-3.0.
"""
import sys
from pathlib import Path
from PIL import Image, ImageDraw, PngImagePlugin

sys.path.insert(0, str(Path(__file__).resolve().parent))
from create_clay_lime_fire import Frame, OUT, TIMBER, IRON, FIRE, SMOKE, grain  # noqa: E402
from create_mechanical_power import line  # noqa: E402
from create_earthworking_tools import mirror, moved, shaft, figure_frames  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
SHEET = ROOT / 'icons/obj/greek_fire.dmi'
LEFT = ROOT / 'icons/mob/items/lefthand_greek_fire.dmi'
RIGHT = ROOT / 'icons/mob/items/righthand_greek_fire.dmi'

# fired terracotta: glint, light, mid, shade, deep
POT = [(224, 164, 116), (192, 126, 86), (156, 94, 64), (116, 66, 48), (82, 48, 38)]
# cast bronze: glint, light, mid, shade
BRONZE = [(240, 202, 104), (200, 154, 60), (146, 106, 44), (94, 68, 34)]
# linen rag
CLOTH = [(226, 214, 184), (178, 162, 128)]
SPARK = (255, 250, 214)
THROAT = (52, 28, 20)

DIRS = ('south', 'north', 'east', 'west')


def tone(ramp, light):
    """Pick from a four-step ramp by how much a surface faces the light."""
    return ramp[0] if light > 0.5 else ramp[1] if light > 0.05 else ramp[2] if light > -0.5 else ramp[3]


def ball(ramp):
    return lambda x, y, nx, ny: tone(ramp, -(nx * 0.6 + ny * 0.75))


# ----------------------------------------------------------------- fire pot --

WICK = ((15, 9), (15, 8), (16, 7), (17, 6), (18, 5))


def fire_pot(step=None):
    """A round-bellied pot on a small foot, a short neck with a rag tied round
    it, a wooden stopper and a twisted cloth wick. Lit, the wick end burns."""
    f = Frame()
    f.rect(13, 27, 18, 28, POT[3])                  # foot
    f.pts(POT[2], (13, 27), (14, 27))
    f.pts(POT[4], (17, 28), (18, 28))
    f.ellipse(15.5, 21.0, 7.6, 6.4, ball(POT))
    # incised band and a row of stamped dots round the shoulder
    for x in range(9, 23):
        if (x, 18) in f.px:
            f.put(x, 18, POT[3] if x < 19 else POT[4])
        if x % 2 == 0 and (x, 20) in f.px and 9 < x < 22:
            f.put(x, 20, POT[3] if x < 18 else POT[4])
    f.pts(POT[0], (11, 17), (12, 16))               # glaze glint
    # neck and rim
    for x in range(13, 19):
        f.vline(x, 12, 15, POT[1] if x < 15 else POT[2] if x < 18 else POT[3])
    f.hline(12, 19, 12, POT[1])
    f.pts(POT[0], (12, 12), (13, 12), (14, 12))
    f.pts(POT[3], (18, 12), (19, 12))
    # rag tied round the neck
    f.hline(13, 18, 14, CLOTH[0])
    f.pts(CLOTH[1], (17, 14), (18, 14), (19, 15))
    # stopper
    f.rect(14, 10, 17, 11, TIMBER[1])
    f.vline(17, 10, 11, TIMBER[3])
    f.hline(14, 16, 10, TIMBER[0])
    for i, (x, y) in enumerate(WICK):
        f.put(x, y, CLOTH[0] if i % 2 == 0 else CLOTH[1])
    f.outline()
    if step is not None:
        k = step % 4
        tx, ty = WICK[-1]
        f.put(tx, ty, FIRE[1])
        f.put(tx - 1, ty + 1, FIRE[3])              # the rag chars behind the flame
        tongue = (
            ((0, -1, 0), (0, -2, 1), (1, -1, 2), (0, -3, 2)),
            ((0, -1, 0), (1, -2, 1), (-1, -1, 2), (1, -3, 2), (0, -2, 0)),
            ((0, -1, 0), (0, -2, 0), (0, -3, 1), (1, -2, 2), (-1, -2, 2), (0, -4, 3)),
            ((0, -1, 0), (-1, -2, 1), (1, -1, 2), (-1, -3, 2), (0, -2, 0)),
        )[k]
        for dx, dy, c in tongue:
            f.put(tx + dx, ty + dy, FIRE[c])
        puff = ((2, -3), (2, -4), (-2, -3), (-1, -4))[k]
        f.put(tx + puff[0], ty + puff[1], SMOKE[0] if k < 2 else SMOKE[1])
    return f


# ------------------------------------------------------------------- siphon --

def flame(f, ox, oy, dx, dy, seed):
    """A short tongue of fire from (ox, oy) along (dx, dy)."""
    half = (1, 2, 2, 2, 1, 1, 0)
    for t, w in enumerate(half):
        for s in range(-w, w + 1):
            if abs(s) == w and w > 1 and grain(t, s, seed) < 3:
                continue
            c = FIRE[0] if abs(s) == 0 and t < 4 else FIRE[1] if abs(s) <= 1 and t < 5 else FIRE[2]
            if t >= 5:
                c = FIRE[3] if t == 6 else FIRE[2]
            f.put(ox + dx * t - dy * s, oy + dy * t + dx * s, c)


def cask(f, x0, x1, y0, y1):
    """A small upright cask, bound in bronze, with its head showing on top."""
    for y in range(y0, y1 + 1):
        for x in range(x0, x1 + 1):
            t = (x - x0) / float(x1 - x0)
            c = TIMBER[1] if t < 0.3 else TIMBER[2] if t < 0.7 else TIMBER[3]
            if (x - x0) % 3 == 2:
                c = TIMBER[3] if t < 0.7 else TIMBER[4]
            f.put(x, y, c)
    f.hline(x0, x1, y1, TIMBER[4])
    f.hline(x0 + 1, x1 - 1, y0 - 1, TIMBER[1])
    f.hline(x0, x1, y0, TIMBER[0])
    for y in (y0 + 2, y1 - 2):
        f.hline(x0, x1, y, BRONZE[1])
        f.pts(BRONZE[0], (x0, y), (x0 + 1, y))
        f.pts(BRONZE[3], (x1, y))


def siphon_east(firing):
    """Side on: cask and pump to the left, the tube on its trestle, the
    beast-head nozzle to the right."""
    f = Frame()
    # trestle: a saddle block on two splayed legs with a brace
    shaft(f, 14, 19, 11, 28, TIMBER[2], TIMBER[4])
    shaft(f, 17, 19, 20, 28, TIMBER[2], TIMBER[4])
    f.hline(13, 19, 24, TIMBER[3])
    f.hline(13, 18, 23, TIMBER[2])
    f.rect(13, 18, 19, 19, TIMBER[3])
    f.hline(13, 19, 18, TIMBER[2])
    cask(f, 2, 9, 17, 27)
    # feed pipe from the cask up into the pump
    f.pts(BRONZE[2], (6, 15), (7, 15), (8, 15), (6, 14))
    f.pts(BRONZE[1], (7, 14), (8, 14))
    # tube
    for x in range(9, 21):
        band = x in (12, 17)
        f.put(x, 14, BRONZE[1] if band else BRONZE[0])
        f.put(x, 15, BRONZE[2] if band else BRONZE[1])
        f.put(x, 16, BRONZE[3] if band else BRONZE[2])
        f.put(x, 17, BRONZE[3])
    # pump barrel standing on the breech, piston rod and lever
    f.rect(9, 8, 11, 13, BRONZE[1])
    f.vline(9, 8, 13, BRONZE[0])
    f.vline(11, 8, 13, BRONZE[2])
    f.hline(9, 11, 8, BRONZE[0])
    f.hline(9, 11, 13, BRONZE[3])
    f.vline(10, 5, 7, IRON[0])
    line(f, 3, 7, 14, 4, TIMBER[1])
    line(f, 3, 8, 13, 5, TIMBER[3])
    f.pts(TIMBER[0], (3, 7), (4, 7))
    f.put(10, 5, IRON[2])                            # lever pin
    # beast head: a flaring neck, brow, ear and open jaws
    f.vline(20, 13, 18, BRONZE[1])
    f.rect(21, 12, 23, 19, BRONZE[1])
    f.hline(21, 23, 12, BRONZE[0])
    f.hline(21, 23, 19, BRONZE[3])
    f.hline(21, 23, 18, BRONZE[2])
    f.pts(BRONZE[0], (20, 13), (21, 11), (20, 10), (24, 12), (25, 13))    # ear and snout
    f.pts(BRONZE[1], (21, 10), (24, 13), (25, 14))
    f.pts(BRONZE[2], (24, 19), (25, 18), (24, 18))                        # lower jaw
    f.rect(23, 14, 25, 17, THROAT)
    f.pts(BRONZE[0], (25, 15), (24, 17))                                  # fangs
    f.put(22, 14, OUT)                                                    # eye
    f.put(21, 16, BRONZE[2])
    f.outline()
    if firing:
        flame(f, 25, 16, 1, 0, 1)
        f.pts(FIRE[1], (24, 15), (24, 16))
    return f


def trestle_front(f, y):
    """The trestle seen end on: a cross beam on two splayed legs."""
    shaft(f, 7, y + 1, 5, y + 8, TIMBER[2], TIMBER[4])
    shaft(f, 23, y + 1, 25, y + 8, TIMBER[2], TIMBER[4])
    f.hline(6, 25, y, TIMBER[2])
    f.hline(6, 25, y + 1, TIMBER[4])
    f.pts(TIMBER[1], (6, y), (7, y), (8, y))
    f.pts(TIMBER[4], (25, y + 1), (24, y + 1))


def tube_end(f, y0, y1, bands):
    """The tube running away from or toward the viewer, lit down its left."""
    for y in range(y0, y1 + 1):
        for x in range(13, 19):
            c = BRONZE[0] if x == 14 else BRONZE[1] if x < 16 else BRONZE[2] if x < 18 else BRONZE[3]
            if y in bands and c != BRONZE[3]:
                c = BRONZE[BRONZE.index(c) + 1]
            f.put(x, y, c)


def pump_lever(f, y):
    """The pump barrel end on with the lever lying across it."""
    f.rect(14, y, 17, y + 4, BRONZE[1])
    f.vline(14, y, y + 4, BRONZE[0])
    f.vline(17, y, y + 4, BRONZE[3])
    f.hline(14, 17, y, BRONZE[0])
    f.rect(15, y - 3, 16, y - 1, IRON[0])
    f.vline(16, y - 3, y - 1, IRON[2])
    line(f, 8, y - 2, 23, y - 4, TIMBER[1])
    line(f, 8, y - 1, 23, y - 3, TIMBER[3])
    f.pts(TIMBER[0], (8, y - 2), (9, y - 2))
    f.put(15, y - 3, IRON[2])


def siphon_south(firing):
    """Nozzle toward the viewer: the beast's face, the trestle either side,
    the pump and the cask standing behind."""
    f = Frame()
    cask(f, 10, 21, 3, 12)
    pump_lever(f, 10)
    tube_end(f, 12, 15, (13,))
    trestle_front(f, 20)
    f.ellipse(15.5, 19.0, 5.2, 4.8, ball(BRONZE))
    # ears, brow, eyes, snout and the open mouth
    f.pts(BRONZE[0], (10, 14), (11, 13), (11, 14))
    f.pts(BRONZE[1], (20, 13), (20, 14), (21, 14))
    f.hline(12, 14, 16, BRONZE[0])
    f.hline(17, 19, 16, BRONZE[1])
    f.pts(OUT, (13, 17), (18, 17))
    f.rect(13, 19, 18, 22, THROAT)
    f.pts(BRONZE[1], (13, 19), (13, 22))
    f.pts(BRONZE[2], (18, 19), (18, 22))
    f.pts(BRONZE[0], (14, 19), (17, 19))            # fangs
    f.pts(BRONZE[1], (15, 18), (16, 18))            # nose
    f.outline()
    if firing:
        flame(f, 15, 21, 0, 1, 2)
        flame(f, 16, 21, 0, 1, 3)
    return f


def siphon_north(firing):
    """Nozzle away from the viewer: the back of the beast's head at the top,
    the tube over the trestle, and the pump and cask nearest."""
    f = Frame()
    trestle_front(f, 14)
    f.ellipse(15.5, 9.0, 4.4, 3.6, ball(BRONZE))
    f.pts(BRONZE[0], (11, 5), (12, 5), (11, 6))
    f.pts(BRONZE[1], (19, 5), (20, 5), (20, 6))
    f.vline(15, 7, 11, BRONZE[0])                   # ridge of the mane
    tube_end(f, 12, 18, (13, 17))
    cask(f, 10, 21, 20, 28)
    pump_lever(f, 17)
    f.outline()
    if firing:
        flame(f, 15, 5, 0, -1, 3)
        flame(f, 16, 5, 0, -1, 2)
    return f


def siphon_dirs(firing):
    east = siphon_east(firing)
    return [siphon_south(firing), siphon_north(firing), east, mirror(east)]


# -------------------------------------------------------------------- held --
# Drawn for the left hand of a figure facing south, then placed for the other
# hand and directions as the blasting charge is in the earthworking sheets.

HELD_KEY = {'H': POT[0], 'C': POT[1], 'c': POT[2], 'd': POT[3], 'W': TIMBER[1],
            'f': CLOTH[0], 'F': CLOTH[1]}

HELD_POT = (21, 17, (
    '....f.',
    '...F..',
    '..WW..',
    '.fffF.',
    'CHCCcd',
    'CCCccd',
    'CCccdd',
    '.ccdd.',
))


def held(art):
    x0, y0, rows = art
    f = Frame()
    for j, row in enumerate(rows):
        for i, ch in enumerate(row):
            if ch != '.':
                f.put(x0 + i, y0 + j, HELD_KEY[ch])
    return f


def held_dirs(art):
    """(left hand, right hand) frames in DIRS order."""
    base = held(art)
    flip = mirror(base)
    left = [base, flip, moved(base, -1, 1), moved(flip, 7, 0)]
    right = [flip, base, moved(base, -7, 0), moved(flip, 1, 1)]
    return left, right


# ------------------------------------------------------------------- sheets --

def item_states():
    """[(state, dirs, [frame][dir] frames, delay)] in sheet order."""
    return [('fire_pot', 1, [[fire_pot()]], 0),
            ('fire_pot_lit', 1, [[fire_pot(i)] for i in range(4)], 1),
            ('siphon', 4, [siphon_dirs(False)], 0),
            ('siphon_firing', 4, [siphon_dirs(True)], 0)]


def held_states():
    left, right = held_dirs(HELD_POT)
    return [('fire_pot', 4, [left], 0)], [('fire_pot', 4, [right], 0)]


def sheets():
    left, right = held_states()
    return ((SHEET, item_states()), (LEFT, left), (RIGHT, right))


def frame_image(f):
    im = Image.new('RGBA', (f.w, f.h))
    for p, c in f.px.items():
        im.putpixel(p, c if len(c) == 4 else c + (255,))
    return im


def build(states, w=32, h=32):
    frames = [fr for _, _, frs, _ in states for per_dir in frs for fr in per_dir]
    cols = int(len(frames) ** 0.5 + 0.999)
    rows = (len(frames) + cols - 1) // cols
    im = Image.new('RGBA', (cols * w, rows * h))
    for i, fr in enumerate(frames):
        assert (fr.w, fr.h) == (w, h), 'frame is not %dx%d' % (w, h)
        im.paste(frame_image(fr), ((i % cols) * w, (i // cols) * h))
    text = '# BEGIN DMI\nversion = 4.0\n\twidth = %d\n\theight = %d\n' % (w, h)
    for name, dirs, frs, delay in states:
        assert all(len(per_dir) == dirs for per_dir in frs), name + ' has a short direction set'
        text += 'state = "%s"\n\tdirs = %d\n\tframes = %d\n' % (name, dirs, len(frs))
        if len(frs) > 1:
            text += '\tdelay = %s\n' % ','.join([str(delay)] * len(frs))
    text += '# END DMI\n'
    return im, text


def write_dmi(path, states, w=32, h=32):
    im, text = build(states, w, h)
    meta = PngImagePlugin.PngInfo()
    meta.add_text('Description', text, zip=True)
    im.save(path, 'PNG', pnginfo=meta, optimize=True)


def matches(path, states, w=32, h=32):
    if not path.exists():
        return False
    im, text = build(states, w, h)
    old = Image.open(path)
    return old.info.get('Description') == text and old.size == im.size and old.convert('RGBA').tobytes() == im.tobytes()


def check_clear(states, w=32, h=32):
    """Every frame is drawn, and its outline is not cut off by the tile edge."""
    for name, _, frs, _ in states:
        for per_dir in frs:
            for fr in per_dir:
                assert fr.px, name + ' is empty'
                for (x, y), c in fr.px.items():
                    if c != OUT and len(c) == 3 and c not in FIRE:
                        assert 0 < x < w - 1 and 0 < y < h - 1, '%s touches the tile edge at %d,%d' % (name, x, y)


# ------------------------------------------------------------------ preview --

def over(*layers, size=(32, 32)):
    tile = Image.new('RGBA', size)
    for layer in layers:
        tile.alpha_composite(layer if isinstance(layer, Image.Image) else frame_image(layer))
    return tile


def preview_sheet(path, rows, size=(32, 32), scale=6):
    """Labelled rows of tiles on grass and dirt at `scale`, 2x and 1x."""
    grass, dirt = (98, 122, 78, 255), (124, 100, 74, 255)
    w, h = size
    pad, label_h = 6, 14
    wide = max(len(tiles) for _, tiles in rows)
    cw, ch = w * scale + pad, h * scale + pad
    x2 = pad + wide * cw + pad
    x1 = x2 + wide * (w * 2 + pad)
    out = Image.new('RGBA', (x1 + wide * (w + pad), pad + len(rows) * (ch + label_h) + pad), (24, 24, 24, 255))
    draw = ImageDraw.Draw(out)
    y = pad
    for j, (label, tiles) in enumerate(rows):
        draw.text((pad, y), label, fill=(230, 230, 230, 255))
        y += label_h
        for i, tile in enumerate(tiles):
            bg = Image.new('RGBA', size, grass if (i // 4 + j) % 2 == 0 else dirt)
            bg.alpha_composite(tile)
            out.paste(bg.resize((w * scale, h * scale), Image.NEAREST), (pad + i * cw, y))
            out.paste(bg.resize((w * 2, h * 2), Image.NEAREST), (x2 + i * (w * 2 + pad), y))
            out.paste(bg, (x1 + i * (w + pad), y))
        y += ch
    out.save(path)


def preview(path):
    items = {name: frs for name, _, frs, _ in item_states()}
    left, right = held_states()
    body = figure_frames()
    rows = [('fire_pot, fire_pot_lit 1-4',
             [over(items['fire_pot'][0][0])] + [over(fr[0]) for fr in items['fire_pot_lit']]),
            ('siphon S N E W | siphon_firing S N E W',
             [over(fr) for fr in items['siphon'][0]] + [over(fr) for fr in items['siphon_firing'][0]]),
            ('held fire_pot: left hand S N E W | right hand S N E W',
             [over(body[d], left[0][2][0][d]) for d in range(4)]
             + [over(body[d], right[0][2][0][d]) for d in range(4)]),
            ('held art alone: left S N E W | right S N E W',
             [over(fr) for fr in left[0][2][0]] + [over(fr) for fr in right[0][2][0]])]
    preview_sheet(path, rows)


def run(all_sheets, draw_preview, label, size=(32, 32)):
    """Shared command line: write, or --check, and an optional --preview."""
    for _, states in all_sheets:
        check_clear(states, *size)
    if '--check' in sys.argv:
        stale = [str(path.relative_to(ROOT)) for path, states in all_sheets if not matches(path, states, *size)]
        if stale:
            sys.exit('stale sheet: ' + ', '.join(stale))
        print('%s match (%d files)' % (label, len(all_sheets)))
    else:
        for path, states in all_sheets:
            write_dmi(path, states, *size)
    if '--preview' in sys.argv[1:-1]:
        target = Path(sys.argv[sys.argv.index('--preview') + 1])
        target.parent.mkdir(parents=True, exist_ok=True)
        draw_preview(target)


if __name__ == '__main__':
    run(sheets(), preview, 'greek fire sheets')
