#!/usr/bin/env python3
"""Draw the cockpit ILS indicator states at the end of icons/mob/screen/vehicle.dmi.

The instrument is a cross-pointer indicator set into the vehicle HUD tile (the
frame is cut from the existing "speed_off" tile, so it matches the other
buttons). /obj/screen/vehicle/flight/ils in code/_onclick/hud/hud_aircraft.dm
shows "ils" and lays the other states over it:

  ils                  tile frame, dark dial, dot scale, unlit lamps
  ils_loc0 .. ils_loc10  localizer needle (vertical), index = 5 - deviation, so
                         index 0 is the needle hard left and 10 hard right
  ils_gs0 .. ils_gs8     glide slope needle (horizontal), index = 4 + deviation,
                         so index 0 is the needle at the top and 8 at the bottom
  ils_flag_loc         red and white warning flag: no localizer signal
  ils_flag_gs          red and white warning flag: no glide slope
  ils_cpl              green lamp: the approach autopilot is flying
  ils_hdg              amber lamp: the plane is not pointing down the runway

The pilot flies toward the needles: a plane right of the centreline has the
vertical needle left of centre, a plane above the glide path has the horizontal
needle below centre. Needles move two pixels per tile or level.

Existing states are kept pixel for pixel; the script fails if one changes.

  python3 tests/sprites/create_ils_hud.py                  write the sheet
  python3 tests/sprites/create_ils_hud.py --check          verify the committed sheet
  python3 tests/sprites/create_ils_hud.py --preview <png>  also write a labelled design preview
"""
import sys
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont, PngImagePlugin

sys.path.insert(0, str(Path(__file__).resolve().parent))
from create_water_animation import SIZE, read_dmi  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
SHEET = ROOT / 'icons/mob/screen/vehicle.dmi'
PREFIX = 'ils'
COLS = 5  # the sheet's existing width, kept so old states stay where they were
LOC_MAX, GS_MAX = 5, 4
STEP = 2  # needle pixels per tile or level
CENTRE = 15.5
FACE_R, NEEDLE_R = 11.6, 10.6

BEZEL_DARK, BEZEL, BEZEL_LIT = (34, 34, 36), (58, 62, 66), (132, 138, 144)
FACE = (20, 24, 22)
MARK = (132, 138, 144)
NEEDLE, NEEDLE_EDGE = (240, 232, 196), (150, 142, 104)
RED, WHITE = (196, 52, 44), (224, 228, 231)
CPL_OFF, CPL_ON, CPL_HOT = (30, 58, 34), (96, 232, 92), (214, 255, 200)
HDG_OFF, HDG_ON, HDG_HOT = (64, 50, 22), (240, 176, 48), (255, 236, 170)
CPL_AT, HDG_AT = (19, 23), (11, 23)


def dist(x, y):
    return ((x - CENTRE) ** 2 + (y - CENTRE) ** 2) ** 0.5


def blank():
    return Image.new('RGBA', (SIZE, SIZE))


def base(tile):
    """The instrument face painted over the middle of an existing HUD tile."""
    im = tile.copy()
    px = im.load()
    for y in range(SIZE):
        for x in range(SIZE):
            d = dist(x, y)
            if d <= FACE_R:
                px[x, y] = FACE + (255,)
            elif d <= FACE_R + 1.0:
                # bezel ring, lit from the top left
                px[x, y] = (BEZEL_LIT if x + y < 28 else BEZEL if x + y < 36 else BEZEL_DARK) + (255,)
            elif d <= FACE_R + 1.8:
                px[x, y] = BEZEL_DARK + (255,)
    # dot scale: one dot every two tiles or levels, and a centre ring
    for off in (-8, -4, 4, 8):
        for cx, cy in ((15 + off, 15), (15, 15 + off)):
            for dx in (0, 1):
                for dy in (0, 1):
                    px[cx + dx, cy + dy] = MARK + (255,)
    for x, y in ((14, 13), (17, 13), (13, 14), (18, 14), (13, 17), (18, 17), (14, 18), (17, 18)):
        px[x, y] = MARK + (255,)
    for (x, y), colour in ((CPL_AT, CPL_OFF), (HDG_AT, HDG_OFF)):
        for dx in (0, 1):
            for dy in (0, 1):
                px[x + dx, y + dy] = colour + (255,)
    return im


def needle(vertical, offset):
    """Two pixel needle with a darker trailing edge, clipped to the dial."""
    im = blank()
    px = im.load()
    for along in range(SIZE):
        for k, colour in ((15, NEEDLE), (16, NEEDLE_EDGE)):
            x, y = (k + offset, along) if vertical else (along, k + offset)
            if 0 <= x < SIZE and 0 <= y < SIZE and dist(x, y) <= NEEDLE_R:
                px[x, y] = colour + (255,)
    return im


def flag(x0, y0, w, h):
    """Barber pole warning flag with a dark surround."""
    im = blank()
    px = im.load()
    for y in range(y0 - 1, y0 + h + 1):
        for x in range(x0 - 1, x0 + w + 1):
            inside = x0 <= x < x0 + w and y0 <= y < y0 + h
            px[x, y] = ((RED if ((x + y) // 2) % 2 == 0 else WHITE) if inside else BEZEL_DARK) + (255,)
    return im


def lit(at, on, hot):
    im = blank()
    px = im.load()
    x, y = at
    for gx, gy in ((x - 1, y), (x - 1, y + 1), (x + 2, y), (x + 2, y + 1),
                   (x, y - 1), (x + 1, y - 1), (x, y + 2), (x + 1, y + 2)):
        px[gx, gy] = on + (120,)
    for dx in (0, 1):
        for dy in (0, 1):
            px[x + dx, y + dy] = on + (255,)
    px[x, y] = hot + (255,)
    return im


def build(original):
    tile = next(images[0] for name, _, images in original if name == 'speed_off')
    keys = {'dirs': '1', 'frames': '1'}
    states = [('ils', dict(keys), [base(tile)])]
    for i in range(2 * LOC_MAX + 1):
        states.append(('ils_loc%d' % i, dict(keys), [needle(True, (i - LOC_MAX) * STEP)]))
    for i in range(2 * GS_MAX + 1):
        states.append(('ils_gs%d' % i, dict(keys), [needle(False, (i - GS_MAX) * STEP)]))
    states.append(('ils_flag_loc', dict(keys), [flag(12, 6, 8, 4)]))
    states.append(('ils_flag_gs', dict(keys), [flag(6, 12, 4, 8)]))
    states.append(('ils_cpl', dict(keys), [lit(CPL_AT, CPL_ON, CPL_HOT)]))
    states.append(('ils_hdg', dict(keys), [lit(HDG_AT, HDG_ON, HDG_HOT)]))
    return states


def write_sheet(path, states):
    images = [im for _, _, ims in states for im in ims]
    sheet = Image.new('RGBA', (COLS * SIZE, ((len(images) + COLS - 1) // COLS) * SIZE))
    for i, im in enumerate(images):
        sheet.paste(im, ((i % COLS) * SIZE, (i // COLS) * SIZE))
    text = '# BEGIN DMI\nversion = 4.0\n\twidth = %d\n\theight = %d\n' % (SIZE, SIZE)
    for name, keys, _ in states:
        text += 'state = "%s"\n' % name
        for key, value in keys.items():
            text += '\t%s = %s\n' % (key, value)
    text += '# END DMI\n'
    meta = PngImagePlugin.PngInfo()
    meta.add_text('Description', text, zip=True)
    sheet.save(path, format='PNG', pnginfo=meta, optimize=True)


def same(a, b):
    return len(a) == len(b) and all(
        x[0] == y[0] and x[1] == y[1] and [i.tobytes() for i in x[2]] == [i.tobytes() for i in y[2]]
        for x, y in zip(a, b))


# ------------------------------------------------------------- design preview

LINE_CHARS = 18


def edge_line(edge):
    """Mirror of /obj/screen/vehicle/flight/ils/proc/edge_line."""
    word, colour = 'READY', '#80ff80'
    if edge['state'] == 'WAKING':
        word, colour = ('WAKE %dS' % min(edge['eta'], 999) if edge['eta'] > 0 else 'WAKING'), '#ffc040'
    elif edge['state'] == 'CLOSED':
        word, colour = 'CLOSED', '#ff6060'
    rest = ' %d %s' % (edge['tiles'], word)
    room = max(4, min(8, LINE_CHARS - len(rest)))
    return (edge['place'][:room].upper() + rest, colour)


def reading_states(reading, edge=None):
    """Mirror of /obj/screen/vehicle/flight/ils/refresh_label: overlays and text lines."""
    over, lines = ils_states(reading)
    if edge:
        if reading is None:
            lines = lines[:1]
        lines.append(edge_line(edge))
    return over, lines


def ils_states(reading):
    white, grey, red, green, amber = '#ffffff', '#b0b0b0', '#ff6060', '#80ff80', '#ffc040'
    if reading is None:
        return ['ils_flag_loc', 'ils_flag_gs'], [('ILS OFF', grey), ('CLICK TO TUNE', grey)]
    name = reading['name']
    if not reading['signal']:
        return ['ils_flag_loc', 'ils_flag_gs'], [('%s - NO SIG' % name, red)]
    over, lines = [], [('%s - DIST %d' % (name, reading['dist']), white)]
    loc = max(-LOC_MAX, min(LOC_MAX, round(reading['loc_dev'])))
    over.append('ils_loc%d' % (LOC_MAX - loc))
    steer = 'LEFT %d' % loc if loc > 0 else 'RIGHT %d' % -loc if loc < 0 else 'CENTRE'
    if reading['gs']:
        gs = max(-GS_MAX, min(GS_MAX, round(reading['gs_dev'])))
        over.append('ils_gs%d' % (GS_MAX + gs))
        path = 'DOWN %d' % gs if gs > 0 else 'UP %d' % -gs if gs < 0 else 'ON PATH'
    else:
        over.append('ils_flag_gs')
        path = 'NO GS'
    lines.append(('%s - %s' % (steer, path), white))
    if reading['coupled']:
        over.append('ils_cpl')
        lines.append(('AUTO APPROACH', green))
    elif not reading['heading_ok']:
        over.append('ils_hdg')
        lines.append(('TURN TO RUNWAY', amber))
    return over, lines


SAMPLES = (
    ('centred on both', dict(name='ILS 18', signal=True, loc_dev=0, gs=True, gs_dev=0, dist=14, heading_ok=True, coupled=False)),
    ('right of course 3: steer left', dict(name='ILS 18', signal=True, loc_dev=3, gs=True, gs_dev=0, dist=22, heading_ok=True, coupled=False)),
    ('above glide path 2: fly down', dict(name='ILS 18', signal=True, loc_dev=0, gs=True, gs_dev=2, dist=18, heading_ok=True, coupled=False)),
    ('left 6 and low 5: pegged', dict(name='ILS 36', signal=True, loc_dev=-6, gs=True, gs_dev=-5, dist=30, heading_ok=True, coupled=False)),
    ('no signal', dict(name='ILS 18', signal=False, loc_dev=0, gs=False, gs_dev=0, dist=0, heading_ok=False, coupled=False)),
    ('coupled, autopilot flying', dict(name='ILS 18', signal=True, loc_dev=1, gs=True, gs_dev=-1, dist=9, heading_ok=True, coupled=True)),
    ('localizer only, wrong heading', dict(name='ILS 09', signal=True, loc_dev=-2, gs=False, gs_dev=0, dist=25, heading_ok=False, coupled=False)),
    ('nothing tuned', None),
)
_ON = dict(name='ILS 18', signal=True, loc_dev=1, gs=True, gs_dev=0, dist=26, heading_ok=True, coupled=True)
EDGE_SAMPLES = (
    ('edge ahead, ready, no ILS', None, dict(place='Europe', state='READY', eta=0, tiles=12)),
    ('edge ahead, map waking', None, dict(place='Europe', state='WAKING', eta=40, tiles=24)),
    ('edge closed, ILS coupled', _ON, dict(place='Mediterranean', state='CLOSED', eta=0, tiles=9)),
    ('nothing beyond, waking, ILS tuned', dict(_ON, coupled=False), dict(place='The edge', state='WAKING', eta=0, tiles=30)),
)


def font(size):
    for path in ('/usr/share/fonts/truetype/liberation/LiberationSans-Regular.ttf',
                 '/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf'):
        if Path(path).exists():
            return ImageFont.truetype(path, size)
    return ImageFont.load_default()


def outlined(draw, cx, y, text, colour, fnt):
    """Centred text with the 1px black outline the HUD maptext uses."""
    x = cx - draw.textlength(text, font=fnt) / 2
    for dx in (-1, 0, 1):
        for dy in (-1, 0, 1):
            if dx or dy:
                draw.text((x + dx, y + dy), text, fill=(0, 0, 0), font=fnt)
    draw.text((x, y), text, fill=colour, font=fnt)


def preview(path, states, scale=4):
    """Mock of HUD columns 13-15, rows 11-15, for several sample readings.

    A design preview drawn by this script, not a game screenshot: the text is
    set in a stand-in font and the ground is a flat colour.
    """
    by_name = {name: images[0] for name, _, images in states}
    small = font(8)  # stand-in for the 7pt maptext
    buttons = {(0, 0): 'turn_left', (1, 0): 'forward', (2, 0): 'turn_right',
               (0, 1): 'gear_down', (1, 1): 'speed_3', (2, 1): 'gear_up',
               (0, 2): 'speed_off', (1, 2): 'speed_off', (2, 2): 'speed_off'}
    labels = {(0, 2): 'DESCEND', (1, 2): 'LOW 2', (2, 2): 'CLIMB'}
    panel_w, panel_h = 3 * SIZE + 8, 5 * SIZE + 14
    panels = []
    for title, reading, edge in [s + (None,) for s in SAMPLES] + list(EDGE_SAMPLES):
        im = Image.new('RGBA', (panel_w, panel_h), (88, 108, 68, 255))
        draw = ImageDraw.Draw(im)
        ox, oy = 4, 2
        for (col, row), state in buttons.items():
            im.alpha_composite(by_name[state], (ox + col * SIZE, oy + row * SIZE))
        for (col, row), text in labels.items():
            # the flight row draws its label over the tile, as the game does now
            outlined(draw, ox + col * SIZE + 16, oy + row * SIZE + 11, text, (255, 255, 255), small)
        over, lines = reading_states(reading, edge)
        dial = by_name['ils'].copy()
        for state in over:
            dial.alpha_composite(by_name[state])
        im.alpha_composite(dial, (ox + SIZE, oy + 3 * SIZE))
        for i, (text, colour) in enumerate(lines):
            outlined(draw, ox + SIZE + 16, oy + 4 * SIZE + 1 + i * 10, text, colour, small)
        panels.append((title, im.resize((panel_w * scale, panel_h * scale), Image.NEAREST)))
    per_row, pad, head, cap = 4, 14, 44, 20
    rows = (len(panels) + per_row - 1) // per_row
    big = font(15)
    out = Image.new('RGB', (pad + per_row * (panel_w * scale + pad), head + rows * (panel_h * scale + cap + pad)),
                    (32, 32, 36))
    draw = ImageDraw.Draw(out)
    draw.text((pad, 6), 'ILS cockpit indicator - DESIGN PREVIEW drawn by tests/sprites/create_ils_hud.py, '
              'not a game screenshot', fill=(255, 220, 120), font=big)
    draw.text((pad, 24), 'HUD columns 13-15, rows 15 (top) to 11; the indicator is at screen_loc 14,12 with its '
              'text under it. Fly toward the needles. Stand-in font and ground.', fill=(200, 200, 200), font=font(12))
    for i, (title, im) in enumerate(panels):
        x = pad + (i % per_row) * (panel_w * scale + pad)
        y = head + (i // per_row) * (panel_h * scale + cap + pad)
        draw.text((x, y), title, fill=(235, 235, 235), font=big)
        out.paste(im.convert('RGB'), (x, y + cap))
    Path(path).parent.mkdir(parents=True, exist_ok=True)
    out.save(path)


def main(argv):
    on_disk = read_dmi(SHEET)
    original = [s for s in on_disk if not s[0].startswith(PREFIX)]
    states = original + build(original)
    if '--check' in argv:
        if not same(on_disk, states):
            sys.exit('FAIL: %s does not match this script; run it without --check' % SHEET)
        print('PASS: %s matches (%d original states, %d ILS states)'
              % (SHEET.name, len(original), len(states) - len(original)))
    else:
        write_sheet(SHEET, states)
        back = read_dmi(SHEET)
        if not same(back[:len(original)], original):
            sys.exit('FAIL: an existing state changed')
        if not same(back, states):
            sys.exit('FAIL: the written sheet does not read back the same')
        print('wrote %s (%d original states kept, %d ILS states)'
              % (SHEET, len(original), len(states) - len(original)))
    if '--preview' in argv:
        preview(argv[argv.index('--preview') + 1], states)


if __name__ == '__main__':
    main(sys.argv[1:])
