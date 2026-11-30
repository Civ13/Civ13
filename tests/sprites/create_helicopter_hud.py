#!/usr/bin/env python3
"""Draw the helicopter pilot's instrument panel: icons/mob/screen/helicopter.dmi.

The panel is the lower three rows of the pilot's HUD block (columns 13-15, rows
13 down to 11), under the generic vehicle steering and gear rows. Every tile is
built on the blank vehicle HUD tile cut from icons/mob/screen/vehicle.dmi and
uses the helpers and palette of the train cab panel
(tests/sprites/create_train_cab_hud.py) and the ILS dial, so it reads as the
same instrument family.

  blank                nothing: a fully transparent fallback
  coll_down, coll_up   lower or raise the collective one step
  coll                 the collective quadrant: a slot with five detents, the
                       middle one (hover) marked green
  coll_0 .. coll_4     the lever handle, laid over coll; 0 is full down (fast
                       sink), 2 the middle (hover), 4 full up (fast climb)
  tach                 rotor tachometer, 0 to 110 percent: red below 80, amber
                       80 to 90, green 90 to 110, "NR" on the face
  tach_0 .. tach_20    its needle; index = round(rpm / 110 * 20), 0 is the
                       bottom left stop, 10 straight up, 20 the bottom right
  vsi                  vertical speed indicator, zero at nine o'clock: climb
                       above it, sink below, red at the fast sink end
  vsi_0 .. vsi_12      its needle; 6 is level (pointing left), 12 the most
                       climb (straight up), 0 the most sink (straight down)
  fuel                 fuel gauge: E at nine o'clock, F at three, red near E
  fuel_0 .. fuel_10    its needle; 0 is empty, 5 straight up, 10 full
  slide_left, slide_right  cyclic side-slip: the helicopter seen from above
                       with an arrow to the side it slides to
  caution              the annunciator: four unlit windows, two by two
  lamp_eng             top left window, red, E: engine out
  lamp_rpm             top right window, red, R: low rotor RPM
  lamp_fuel            bottom left window, amber, F: low fuel
  lamp_terr            bottom right window, amber, T: terrain or obstacle ahead

Needles, handles and lit lamps are drawn on a transparent tile and line up
pixel for pixel with their base tile. The collective and the three gauges keep
image rows 21 and below clear of markings for a short 6pt maptext (maptext_y
3, as the train gauges use).

  python3 tests/sprites/create_helicopter_hud.py                  write the sheet
  python3 tests/sprites/create_helicopter_hud.py --check          verify the committed sheet
  python3 tests/sprites/create_helicopter_hud.py --preview <png>  also write a labelled design preview
  python3 tests/sprites/create_helicopter_hud.py --layout <png>   also write a mock of the assembled panel
"""
import math
import sys
from pathlib import Path
from PIL import Image, ImageDraw

sys.path.insert(0, str(Path(__file__).resolve().parent))
from create_water_animation import SIZE, read_dmi  # noqa: E402
from create_train_cab_hud import (  # noqa: E402
    AMBER, AMBER_DIM, AMBER_HOT, CENTRE, CREAM, CREAM_EDGE, FACE, FACE_R, FONT, GREEN, INK, MARK, RED, RED_DIM,
    RED_HOT, STEEL, STEEL_DARK, STEEL_LIT, TAN_DARK, blank, blank_tile, font, line, outlined, polar, put, rect,
    write_sheet)

ROOT = Path(__file__).resolve().parents[2]
SHEET = ROOT / 'icons/mob/screen/helicopter.dmi'
SOURCE = ROOT / 'icons/mob/screen/vehicle.dmi'

TACH_NEEDLES, VSI_NEEDLES, FUEL_NEEDLES = 21, 13, 11
TACH_MAX = 110  # percent rotor RPM at the top of the scale
COLL_STEPS = 5
COLL_Y = (18, 15, 12, 9, 6)  # centre row of the handle at each detent, bottom to top
TEXT_ROW = 21  # first image row left clear for the maptext

# Letters the train font lacks.
LETTERS = dict(FONT)
LETTERS.update({
    'R': ('##.', '#.#', '##.', '#.#', '#.#'),
    'N': ('#..#', '##.#', '#.##', '#..#', '#..#'),
})


def letter(px, char, x, y, colour):
    for dy, row in enumerate(LETTERS[char]):
        for dx, c in enumerate(row):
            if c == '#':
                put(px, x + dx, y + dy, colour)


# ---------------------------------------------------------------- the gauges

def tach_angle(share):
    """Degrees clockwise from straight up; the sweep the train dials use."""
    return -120.0 + 240.0 * share


def vsi_angle(share):
    """Zero (share 0.5) at nine o'clock, climb clockwise to twelve, sink to six."""
    return -90.0 + 180.0 * (share - 0.5)


def fuel_angle(share):
    return -90.0 + 180.0 * share


def dial(tile, angle, zones=(), ticks=(), long_ticks=()):
    """A round steel gauge set into the tile. zones: (from share, to share, colour)."""
    im = tile.copy()
    px = im.load()
    for y in range(SIZE):
        for x in range(SIZE):
            d = math.hypot(x - CENTRE, y - CENTRE)
            if d <= FACE_R:
                px[x, y] = FACE + (255,)
            elif d <= FACE_R + 1.0:
                # the bezel, lit from the top left
                px[x, y] = (STEEL_LIT if x + y < 28 else STEEL if x + y < 36 else STEEL_DARK) + (255,)
            elif d <= FACE_R + 1.8:
                px[x, y] = STEEL_DARK + (255,)
    for lo, hi, colour in zones:
        a, end = sorted((angle(lo), angle(hi)))
        while a <= end + 0.01:
            for r in (10.9, 10.2):
                x, y = polar(a, r)
                put(px, int(round(x)), int(round(y)), colour)
            a += 1.5
    for share in ticks:
        for r in (9.0, 8.1):
            x, y = polar(angle(share), r)
            put(px, int(round(x)), int(round(y)), MARK)
    for share in long_ticks:
        for r in (9.0, 8.1, 7.2):
            x, y = polar(angle(share), r)
            put(px, int(round(x)), int(round(y)), CREAM)
    return im, px


def needle(a):
    """The train needle: cream with a darker edge and a red hub."""
    im = blank()
    px = im.load()
    tip = polar(a, 8.6)
    tail = polar(a + 180, 2.0)
    ox, oy = (1, 0) if abs(math.sin(math.radians(a))) < 0.7 else (0, 1)
    line(px, tail[0] + ox, tail[1] + oy, tip[0] + ox, tip[1] + oy, CREAM_EDGE)
    line(px, tail[0], tail[1], tip[0], tip[1], CREAM)
    for x in (15, 16):
        for y in (15, 16):
            put(px, x, y, RED)
    put(px, 15, 15, RED_HOT)
    return im


def tach(tile):
    pct = lambda p: p / TACH_MAX  # noqa: E731
    im, px = dial(tile, tach_angle,
                  zones=((0, pct(80), RED), (pct(80), pct(90), AMBER), (pct(90), 1, GREEN)),
                  ticks=[pct(p) for p in (0, 20, 40, 60, 80)], long_ticks=(pct(100),))
    letter(px, 'N', 11, 8, MARK)
    letter(px, 'R', 17, 8, MARK)
    return im


def vsi(tile):
    im, px = dial(tile, vsi_angle, zones=((0, 2 / 12, RED),),
                  ticks=[i / 12 for i in (0, 2, 4, 8, 10, 12)], long_ticks=(0.5,))
    # which way is which, on the empty half of the face: climb above, sink below
    for i in range(3):
        rect(px, 22 - i, 9 + i, 22 + i, 9 + i, GREEN)
        rect(px, 22 - i, 20 - i, 22 + i, 20 - i, AMBER)
    return im


def fuel(tile):
    im, px = dial(tile, fuel_angle, zones=((0, 0.15, RED),), ticks=(0, 1), long_ticks=(0.5,))
    letter(px, 'E', 9, 9, RED)
    letter(px, 'F', 20, 9, CREAM)
    return im


# ------------------------------------------------------------ the collective

def collective(tile):
    """A lever slot with five detents; the hover detent is marked green."""
    im = tile.copy()
    px = im.load()
    rect(px, 13, 3, 18, 21, STEEL_DARK)
    rect(px, 13, 3, 18, 3, STEEL_LIT)
    rect(px, 13, 3, 13, 21, STEEL_LIT)
    rect(px, 18, 4, 18, 21, STEEL)
    rect(px, 14, 21, 18, 21, STEEL)
    rect(px, 14, 4, 17, 20, FACE)
    for i, y in enumerate(COLL_Y):
        colour = GREEN if i == 2 else MARK
        rect(px, 8 if i == 2 else 9, y, 11, y, colour)
        rect(px, 20, y, 23 if i == 2 else 22, y, colour)
    return im


def handle(step):
    im = blank()
    px = im.load()
    y = COLL_Y[step]
    rect(px, 10, y - 2, 21, y + 2, INK)
    rect(px, 11, y - 1, 20, y + 1, CREAM)
    rect(px, 11, y + 1, 20, y + 1, CREAM_EDGE)
    rect(px, 15, y - 1, 16, y + 1, RED)
    rect(px, 15, y - 1, 16, y - 1, RED_HOT)
    return im


def lift(tile, up):
    """An arrow leaving the rotor disc: up to raise the collective, down to lower it."""
    im = tile.copy()
    px = im.load()
    flip = (lambda y: y) if up else (lambda y: 31 - y)
    for i in range(7):
        rect(px, 15 - i, flip(6 + i), 16 + i, flip(6 + i), CREAM)
    rect(px, 9, flip(12), 22, flip(12), CREAM_EDGE if up else CREAM)
    for y in range(13, 20):
        rect(px, 14, flip(y), 17, flip(y), CREAM)
        put(px, 17, flip(y), CREAM_EDGE)
    # the rotor disc seen edge on, with its mast
    rect(px, 7, flip(23), 24, flip(23), MARK)
    rect(px, 7, flip(24), 24, flip(24), STEEL_LIT)
    rect(px, 15, flip(21), 16, flip(25), MARK)
    return im


# ------------------------------------------------------------------ the cyclic

def slide(tile, left):
    """The helicopter from above, nose up, with an arrow to the side it slides to."""
    glyph = blank()
    px = glyph.load()
    cx, cy = 19.5, 13.5
    for y in range(SIZE):
        for x in range(SIZE):
            d = math.hypot(x - cx, y - cy)
            if 5.4 <= d <= 6.3:
                put(px, x, y, STEEL_LIT)
    line(px, cx - 4, cy - 4, cx + 4, cy + 4, MARK)
    line(px, cx - 4, cy + 4, cx + 4, cy - 4, MARK)
    # cabin, tail boom and tail rotor
    rect(px, 18, 9, 21, 17, CREAM)
    rect(px, 19, 8, 20, 8, CREAM)
    rect(px, 21, 9, 21, 17, CREAM_EDGE)
    rect(px, 19, 10, 20, 11, INK)
    rect(px, 19, 18, 20, 24, CREAM)
    rect(px, 20, 18, 20, 24, CREAM_EDGE)
    rect(px, 17, 24, 22, 24, MARK)
    rect(px, 19, 13, 20, 14, RED)
    # the arrow
    for i in range(5):
        rect(px, 6 + i, 14 - i, 6 + i, 15 + i, CREAM)
    rect(px, 10, 13, 13, 16, CREAM)
    rect(px, 10, 16, 13, 16, CREAM_EDGE)
    if not left:
        glyph = glyph.transpose(Image.FLIP_LEFT_RIGHT)
    im = tile.copy()
    im.alpha_composite(glyph)
    return im


# ------------------------------------------------------------- the annunciator

# name: (left, top, letter, lit, hot, unlit); every window is 9 by 8
LAMPS = {
    'lamp_eng': (6, 7, 'E', RED, RED_HOT, RED_DIM),
    'lamp_rpm': (17, 7, 'R', RED, RED_HOT, RED_DIM),
    'lamp_fuel': (6, 17, 'F', AMBER, AMBER_HOT, AMBER_DIM),
    'lamp_terr': (17, 17, 'T', AMBER, AMBER_HOT, AMBER_DIM),
}
LAMP_W, LAMP_H = 9, 8


def dim(colour, share):
    return tuple(int(round(c * share + f * (1 - share))) for c, f in zip(colour, FACE))


def caution(tile):
    im = tile.copy()
    px = im.load()
    rect(px, 4, 5, 27, 26, STEEL_DARK)
    rect(px, 4, 5, 27, 5, STEEL_LIT)
    rect(px, 4, 5, 4, 26, STEEL_LIT)
    rect(px, 27, 6, 27, 26, STEEL)
    rect(px, 5, 26, 27, 26, STEEL)
    rect(px, 5, 6, 26, 25, FACE)
    for x, y, char, lit, _, unlit in LAMPS.values():
        rect(px, x, y, x + LAMP_W - 1, y + LAMP_H - 1, unlit)
        letter(px, char, x + 3, y + 2, dim(lit, 0.45))
    return im


def lit_lamp(name):
    x, y, char, lit, hot, _ = LAMPS[name]
    im = blank()
    px = im.load()
    # a soft glow on the panel round the window
    for gx in range(x, x + LAMP_W):
        put(px, gx, y - 1, lit, 110)
        put(px, gx, y + LAMP_H, lit, 110)
    for gy in range(y, y + LAMP_H):
        put(px, x - 1, gy, lit, 110)
        put(px, x + LAMP_W, gy, lit, 110)
    rect(px, x, y, x + LAMP_W - 1, y + LAMP_H - 1, lit)
    rect(px, x, y, x + LAMP_W - 1, y, hot)
    rect(px, x, y, x, y + LAMP_H - 1, hot)
    letter(px, char, x + 3, y + 2, INK)
    return im


# ------------------------------------------------------------------- the sheet

def build():
    sheet = {name: images[0] for name, _, images in read_dmi(SOURCE)}
    tile = blank_tile(sheet)
    out = [('blank', blank())]
    out.append(('coll_down', lift(tile, False)))
    out.append(('coll', collective(tile)))
    out.append(('coll_up', lift(tile, True)))
    for i in range(COLL_STEPS):
        out.append(('coll_%d' % i, handle(i)))
    out.append(('tach', tach(tile)))
    for i in range(TACH_NEEDLES):
        out.append(('tach_%d' % i, needle(tach_angle(i / (TACH_NEEDLES - 1)))))
    out.append(('vsi', vsi(tile)))
    for i in range(VSI_NEEDLES):
        out.append(('vsi_%d' % i, needle(vsi_angle(i / (VSI_NEEDLES - 1)))))
    out.append(('fuel', fuel(tile)))
    for i in range(FUEL_NEEDLES):
        out.append(('fuel_%d' % i, needle(fuel_angle(i / (FUEL_NEEDLES - 1)))))
    out.append(('slide_left', slide(tile, True)))
    out.append(('caution', caution(tile)))
    out.append(('slide_right', slide(tile, False)))
    for name in LAMPS:
        out.append((name, lit_lamp(name)))
    verify(out)
    return out


def verify(states):
    """Every state is one 32x32 tile, names are unique and no two positions of
    one needle or handle draw the same picture."""
    names = [name for name, _ in states]
    assert len(set(names)) == len(names), 'duplicate state name'
    by_name = dict(states)
    assert by_name['blank'].getbbox() is None, 'blank is not empty'
    for prefix, count in (('tach', TACH_NEEDLES), ('vsi', VSI_NEEDLES), ('fuel', FUEL_NEEDLES), ('coll', COLL_STEPS)):
        seen = {by_name['%s_%d' % (prefix, i)].tobytes() for i in range(count)}
        assert len(seen) == count, '%s positions are not all different' % prefix
    for name, im in states:
        assert im.size == (SIZE, SIZE) and im.mode == 'RGBA', name


def same(a, b):
    return [n for n, _ in a] == [n for n, _ in b] and all(x[1].tobytes() == y[1].tobytes() for x, y in zip(a, b))


# ------------------------------------------------------------- design previews

GROUND = (88, 108, 68, 255)
WHITE, WARN_RED, OK_GREEN, WARN_AMBER = '#ffffff', '#ff6060', '#80ff80', '#ffc040'
OVERLAY_BASE = (('coll_', 'coll'), ('tach_', 'tach'), ('vsi_', 'vsi'), ('fuel_', 'fuel'), ('lamp_', 'caution'))

SAMPLES = (
    ('Hover, all normal', dict(coll=2, label=('HOVER', WHITE), rpm=100, vsi=6, alt='ALT 3', fuel=8, lamps=())),
    ('Climbing out', dict(coll=4, label=('+2', OK_GREEN), rpm=104, vsi=11, alt='ALT 6', fuel=6, lamps=())),
    ('Low fuel, terrain ahead', dict(coll=1, label=('-1', WARN_AMBER), rpm=97, vsi=4, alt='ALT 2', fuel=1,
                                     lamps=('lamp_fuel', 'lamp_terr'))),
    ('Engine out, autorotating', dict(coll=0, label=('-2', WARN_RED), rpm=72, vsi=1, alt='ALT 5', fuel=0,
                                      lamps=('lamp_eng', 'lamp_rpm', 'lamp_fuel'))),
)


def panel(by_name, vehicle, s):
    """The pilot's block as the HUD lays it out: columns 13-15, rows 15 (top) to 11."""
    small = font(8)  # stand-in for the 6pt maptext
    im = Image.new('RGBA', (3 * SIZE + 8, 5 * SIZE + 4), GROUND)
    draw = ImageDraw.Draw(im)
    ox, oy = 4, 2

    def tile(col, row, *states):
        for state in states:
            im.alpha_composite(by_name.get(state) or vehicle[state], (ox + col * SIZE, oy + row * SIZE))

    def text(col, row, value, colour=WHITE):
        outlined(draw, ox + col * SIZE + 16, oy + row * SIZE + TEXT_ROW, value, colour, small)

    # rows 15 and 14: the generic vehicle tiles
    tile(0, 0, 'turn_left')
    tile(1, 0, 'forward')
    tile(2, 0, 'turn_right')
    tile(0, 1, 'gear_down')
    tile(1, 1, 'speed_3')
    tile(2, 1, 'gear_up')
    tile(0, 2, 'coll_down')
    tile(1, 2, 'coll', 'coll_%d' % s['coll'])
    text(1, 2, *s['label'])
    tile(2, 2, 'coll_up')
    tile(0, 3, 'tach', 'tach_%d' % round(s['rpm'] / TACH_MAX * (TACH_NEEDLES - 1)))
    text(0, 3, str(s['rpm']))
    tile(1, 3, 'vsi', 'vsi_%d' % s['vsi'])
    text(1, 3, s['alt'])
    tile(2, 3, 'fuel', 'fuel_%d' % s['fuel'])
    text(2, 3, '%d%%' % (s['fuel'] * 10))
    tile(0, 4, 'slide_left')
    tile(1, 4, 'caution', *s['lamps'])
    tile(2, 4, 'slide_right')
    return im


def heading(draw, width, title, note):
    draw.text((14, 6), title, fill=(255, 220, 120), font=font(15))
    draw.text((14, 24), note, fill=(200, 200, 200), font=font(12))


def layout(path, states, scale=4):
    """A design mock drawn by this script, not a game screenshot: the text is
    set in a stand-in font and the ground is a flat colour."""
    by_name = dict(states)
    vehicle = {name: images[0] for name, _, images in read_dmi(SOURCE)}
    panels = [(title, panel(by_name, vehicle, s)) for title, s in SAMPLES]
    pw, ph = panels[0][1].size
    pad, head, cap = 14, 44, 20
    # the first panel again at 1x beside the enlarged ones, to judge real size
    width = max(pad + len(panels) * (pw * scale + pad) + pw + pad, 1180)
    out = Image.new('RGB', (width, head + ph * scale + cap + pad), (32, 32, 36))
    draw = ImageDraw.Draw(out)
    heading(draw, width, "Helicopter pilot's panel - DESIGN MOCK drawn by tests/sprites/create_helicopter_hud.py, "
            'not a game screenshot',
            'HUD columns 13-15, rows 15 (top) to 11. Rows 15 and 14 are the existing vehicle tiles. '
            'Stand-in font and ground.')
    for i, (title, im) in enumerate(panels):
        x = pad + i * (pw * scale + pad)
        out.paste(im.resize((pw * scale, ph * scale), Image.NEAREST).convert('RGB'), (x, head))
        draw.text((x, head + ph * scale + 3), title, fill=(230, 230, 230), font=font(12))
    x = pad + len(panels) * (pw * scale + pad)
    out.paste(panels[0][1].convert('RGB'), (x, head))
    draw.text((x, head + ph + 3), '1x', fill=(230, 230, 230), font=font(12))
    Path(path).parent.mkdir(parents=True, exist_ok=True)
    out.save(path)


def preview(path, states, scale=4):
    """Every state, labelled and enlarged; overlays are shown on their base tile
    and again alone at 1x beside it."""
    by_name = dict(states)
    per_row, pad, head = 11, 12, 44
    cell_w, cell_h = SIZE * scale + pad, SIZE * scale + 30
    rows = (len(states) + per_row - 1) // per_row
    out = Image.new('RGB', (pad + per_row * cell_w, head + rows * cell_h + pad), (32, 32, 36))
    draw = ImageDraw.Draw(out)
    heading(draw, out.width, 'icons/mob/screen/helicopter.dmi - DESIGN PREVIEW drawn by '
            'tests/sprites/create_helicopter_hud.py, not a game screenshot',
            'Every state at %dx on a flat ground. Needles, handles and lit lamps are transparent overlays, '
            'shown here on their base tile.' % scale)
    tiny = font(11)
    for i, (name, im) in enumerate(states):
        x = pad + (i % per_row) * cell_w
        y = head + (i // per_row) * cell_h
        back = Image.new('RGBA', (SIZE, SIZE), GROUND)
        for prefix, base in OVERLAY_BASE:
            if name.startswith(prefix):
                back.alpha_composite(by_name[base])
        back.alpha_composite(im)
        out.paste(back.resize((SIZE * scale, SIZE * scale), Image.NEAREST).convert('RGB'), (x, y))
        draw.text((x, y + SIZE * scale + 2), name, fill=(220, 220, 220), font=tiny)
    Path(path).parent.mkdir(parents=True, exist_ok=True)
    out.save(path)


def main():
    states = build()
    if '--check' in sys.argv:
        committed = [(name, images[0]) for name, _, images in read_dmi(SHEET)] if SHEET.exists() else []
        if not same(states, committed):
            print('FAIL: icons/mob/screen/helicopter.dmi does not match this script; run it without --check')
            return 1
        print('PASS: %d states match' % len(states))
    else:
        write_sheet(SHEET, states)
        back = [(name, images[0]) for name, _, images in read_dmi(SHEET)]
        if not same(states, back):
            print('FAIL: the written sheet does not read back the same')
            return 1
        print('wrote %s: %d states' % (SHEET.relative_to(ROOT), len(states)))
    for flag, draw in (('--preview', preview), ('--layout', layout)):
        if flag in sys.argv:
            target = sys.argv[sys.argv.index(flag) + 1]
            draw(target, states)
            print('wrote', target)
    return 0


if __name__ == '__main__':
    sys.exit(main())
