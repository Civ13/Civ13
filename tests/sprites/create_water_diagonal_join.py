"""The alpha masks of icons/turf/water_diagonal_join.dmi, which let water
tiles that touch only at a corner read as one river.

Where two water tiles meet diagonally and the other two tiles round that
corner are higher ground (a checkerboard pinch), the ground's edge strips
cover the water on both sides of the corner point and the river looks cut
in two. The game multiplies the water tile's own icon by one of these masks
(`icon.Blend(mask, ICON_MULTIPLY)`: white keeps the water, clear hides it)
and lays the result over the corner:

  join_ne, join_nw, join_se, join_sw - on each WATER tile, in the named
      corner of the tile, above the ground edge overlays.
  nub_ne, nub_nw, nub_se, nub_sw     - on each LAND tile, in the named corner
      (the one that touches the pinch point), above the ground.

Round one pinch point the two joins and two nubs make one diagonal channel.
Measured from the pinch point, with t the distance along the channel into
the water tile and d the distance across it:

  - the channel is 12 px wide at the pinch (|d| <= 6) and flares to about
    22 px at its mouth, so the banks curve away like a river bend;
  - on a water tile it runs to t = 20-22 (the mask reaches about 21 px in
    from the corner along each tile edge, 15 px in on the diagonal). The
    `grass_edges` strip of icons/turf/floors.dmi is 9 px solid with loose
    pixels out to 14 px, so the channel opens into clear water with a few
    pixels to spare;
  - on a land tile it is the corner triangle the 12 px channel cuts off,
    with legs of about 8 px.

The banks are ragged by a pixel either way, with a half-clear pixel here and
there on the rim, like the grass edge they cut through. Every mask pixel is
white; only alpha varies. The masks are the same shape turned to each corner.

Drawn procedurally by this script from the rules above (Pillow only); no
external or generated artwork. Run it to write the sheet; `--check` verifies
the committed sheet instead of writing it, `--preview <png>` writes a 4x
before | after review picture of a pinch built from the real grass and water
states. Released under Civ13 AGPL-3.0.
"""
import math
import sys
from pathlib import Path
from PIL import Image, PngImagePlugin

ROOT = Path(__file__).resolve().parents[2]
SHEET = ROOT / 'icons/turf/water_diagonal_join.dmi'
FLOORS = ROOT / 'icons/turf/floors.dmi'
BEACH = ROOT / 'icons/turf/beach.dmi'

CORNERS = ('ne', 'nw', 'se', 'sw')
STATES = ['join_' + c for c in CORNERS] + ['nub_' + c for c in CORNERS]

HALF_WIDTH = 6.0     # half the channel width at the pinch point
FLARE = 5.0          # extra half width gained by the mouth
MOUTH = 20.0         # distance along the channel where the mouth ends
RIM = 0.55           # pixels this close inside the bank may be half-clear
RIM_ALPHA = 150


def grain(x, y, salt=0):
    """A fixed pseudo-random value in 0..1 for a pixel."""
    n = (x * 374761393 + y * 668265263 + salt * 2147483647) & 0xFFFFFFFF
    n = ((n ^ (n >> 13)) * 1274126177) & 0xFFFFFFFF
    return ((n ^ (n >> 16)) & 0xFFFF) / 65535.0


def channel_alpha(dx, dy, salt):
    """Alpha of the channel at pixel centre (dx, dy) from the pinch point,
    for the channel that runs toward -x, +y (down-left on screen)."""
    t = (dy - dx) / math.sqrt(2)          # along the channel, into the water tile
    d = (dx + dy) / math.sqrt(2)          # across it
    px, py = int(math.floor(dx)), int(math.floor(dy))
    jitter = (grain(px, py, salt) - 0.5) * 1.8
    tt = max(t, 0.0)
    half = HALF_WIDTH + FLARE * (tt / MOUTH) ** 2 + jitter
    # the mouth ends in a shallow ragged arc; it lies in open water
    end = MOUTH + 2.0 - 2.5 * (d / (HALF_WIDTH + FLARE)) ** 2 + jitter
    inside = min(half - abs(d), end - t)
    if inside <= 0:
        return 0
    if inside < RIM and grain(px, py, salt + 7) < 0.45:
        return RIM_ALPHA
    return 255


def base_mask(land):
    """The mask for the NE corner of a water tile (land False), or the NW
    corner of the land tile to its east (land True). Pinch point: the water
    tile's top right corner."""
    im = Image.new('RGBA', (32, 32), (0, 0, 0, 0))
    for y in range(32):
        for x in range(32):
            if land:
                dx, dy = x + 0.5, y + 0.5          # tile is right of and below the point
            else:
                dx, dy = x + 0.5 - 32, y + 0.5     # tile is left of and below the point
            a = channel_alpha(dx, dy, 3 if land else 1)
            if a:
                im.putpixel((x, y), (255, 255, 255, a))
    return im


def states():
    join_ne = base_mask(False)
    nub_nw = base_mask(True)
    flip_h = Image.Transpose.FLIP_LEFT_RIGHT
    flip_v = Image.Transpose.FLIP_TOP_BOTTOM
    join_nw = join_ne.transpose(flip_h)
    nub_ne = nub_nw.transpose(flip_h)
    return {
        'join_ne': join_ne,
        'join_nw': join_nw,
        'join_se': join_ne.transpose(flip_v),
        'join_sw': join_nw.transpose(flip_v),
        'nub_ne': nub_ne,
        'nub_nw': nub_nw,
        'nub_se': nub_ne.transpose(flip_v),
        'nub_sw': nub_nw.transpose(flip_v),
    }


def build_sheet(st):
    sheet = Image.new('RGBA', (32 * 4, 32 * 2), (0, 0, 0, 0))
    text = '# BEGIN DMI\nversion = 4.0\n\twidth = 32\n\theight = 32\n'
    for i, name in enumerate(STATES):
        sheet.paste(st[name], ((i % 4) * 32, (i // 4) * 32))
        text += 'state = "%s"\n\tdirs = 1\n\tframes = 1\n' % name
    text += '# END DMI\n'
    return sheet, text


def write_dmi(path, st):
    sheet, text = build_sheet(st)
    meta = PngImagePlugin.PngInfo()
    meta.add_text('Description', text, zip=True)
    sheet.save(path, format='PNG', pnginfo=meta)


def check(path, st):
    sheet, text = build_sheet(st)
    old = Image.open(path)
    if old.info.get('Description') != text:
        return 'metadata differs'
    if old.convert('RGBA').tobytes() != sheet.tobytes():
        return 'pixels differ'
    return None


# ---- review picture -------------------------------------------------------

def dmi_frames(path):
    """{state: (index of first frame, dirs, frames)} and the sheet."""
    im = Image.open(path)
    out, idx, cur = {}, 0, None
    for line in im.info['Description'].split('\n'):
        line = line.strip()
        if line.startswith('state = '):
            if cur:
                idx += cur[1] * cur[2]
            cur = [line.split('"')[1], 1, 1]
            out.setdefault(cur[0], None)
            out[cur[0]] = (idx, cur)
        elif line.startswith('dirs'):
            cur[1] = int(line.split('=')[1])
        elif line.startswith('frames'):
            cur[2] = int(line.split('=')[1])
    return im.convert('RGBA'), {k: (v[0], v[1][1], v[1][2]) for k, v in out.items()}


def frame(sheet, table, state, n=0):
    i = table[state][0] + n
    per_row = sheet.width // 32
    x, y = (i % per_row) * 32, (i // per_row) * 32
    return sheet.crop((x, y, x + 32, y + 32))


# DMI direction order in an 8-dir state
DIR_INDEX = {'s': 0, 'n': 1, 'e': 2, 'w': 3, 'se': 4, 'sw': 5, 'ne': 6, 'nw': 7}
# code/game/turfs/floor_icon.dm draws grass edges with north and south
# swapped (ns_flip): grass to the north uses the SOUTH frame, and so on.
NS_FLIP = {'n': 's', 's': 'n', 'e': 'e', 'w': 'w',
           'ne': 'se', 'se': 'ne', 'nw': 'sw', 'sw': 'nw'}
STEP = {'n': (0, -1), 's': (0, 1), 'e': (1, 0), 'w': (-1, 0)}


def scene(st, water_state, joined):
    """A 3x3 cut from a 5x5 field with a river running up the diagonal."""
    floors, ft = dmi_frames(FLOORS)
    beach, bt = dmi_frames(BEACH)
    water = frame(beach, bt, water_state)
    size = 5
    is_water = lambda x, y: 0 <= x < size and 0 <= y < size and x + y == size - 1
    out = Image.new('RGBA', (size * 32, size * 32))
    for y in range(size):
        for x in range(size):
            if is_water(x, y):
                tile = water.copy()
                border = [d for d in 'nsew' if not is_water(x + STEP[d][0], y + STEP[d][1])]
                for d in border:
                    tile.alpha_composite(frame(floors, ft, 'grass_edges', DIR_INDEX[NS_FLIP[d]]))
                for c in CORNERS:
                    if c[0] in border and c[1] in border:
                        tile.alpha_composite(frame(floors, ft, 'grass_edges', DIR_INDEX[NS_FLIP[c]]))
            else:
                tile = frame(floors, ft, 'grass%d' % int(grain(x, y, 11) * 4)).copy()
            if joined:
                for c in CORNERS:
                    vx = 1 if c[1] == 'e' else -1
                    vy = -1 if c[0] == 'n' else 1
                    diag = is_water(x + vx, y + vy)
                    side_a, side_b = is_water(x + vx, y), is_water(x, y + vy)
                    mask = None
                    if is_water(x, y) and diag and not side_a and not side_b:
                        mask = st['join_' + c]
                    elif not is_water(x, y) and not diag and side_a and side_b:
                        mask = st['nub_' + c]
                    if mask:
                        patch = water.copy()
                        patch.putalpha(mask.getchannel('A'))
                        tile.alpha_composite(patch)
            out.paste(tile, (x * 32, y * 32))
    return out.crop((32, 32, 4 * 32, 4 * 32))


def preview(path, st):
    rows = ('seashallow', 'seadeep', 'seashallow_swamp')
    scale, gap = 4, 16
    cell = 96 * scale
    strip = 32 * scale
    w = gap + (cell + gap) * 2 + strip + gap
    out = Image.new('RGBA', (w, gap + (cell + gap) * len(rows)), (40, 40, 44, 255))
    for r, water_state in enumerate(rows):
        y = gap + r * (cell + gap)
        for c, joined in enumerate((False, True)):
            pic = scene(st, water_state, joined).resize((cell, cell), Image.NEAREST)
            out.paste(pic, (gap + c * (cell + gap), y))
    # the masks themselves, white on magenta, down the right-hand side
    x = gap + (cell + gap) * 2
    for i, name in enumerate(('join_ne', 'nub_nw', 'join_sw', 'nub_se')):
        bg = Image.new('RGBA', (32, 32), (150, 40, 130, 255))
        bg.alpha_composite(st[name])
        out.paste(bg.resize((strip, strip), Image.NEAREST), (x, gap + i * (strip + gap)))
    out.save(path)


def main():
    st = states()
    if '--check' in sys.argv:
        problem = check(SHEET, st)
        if problem:
            sys.exit('%s: %s' % (SHEET, problem))
        print('ok', SHEET)
        return
    if '--preview' in sys.argv:
        preview(sys.argv[sys.argv.index('--preview') + 1], st)
        return
    write_dmi(SHEET, st)
    print('wrote', SHEET)


if __name__ == '__main__':
    main()
