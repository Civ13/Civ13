"""Sprites for the composite (recurve) bow made at the bowyer's bench.

Adds, without touching any existing state:

  icons/obj/guns/bows.dmi                  compositebow0, compositebow1
  icons/mob/items/lefthand_guns.dmi        compositebow0, compositebow1 (4 dirs)
  icons/mob/items/righthand_guns.dmi       compositebow0, compositebow1 (4 dirs)

The item states are placed by this script from a fixed palette (Pillow only):
a short, strongly recurved bow lying on the same diagonal as `shortbow0`, with
a dark sinew back, a pale horn belly, bone tips and a wrapped grip. State 1 has
the string drawn back to where `shortbow1` draws it, so the nocked arrow the
game overlays (`arrow` of icons/obj/weapons.dmi) sits the same way.

The held states are the `shortbow0` / `shortbow1` held states of the same
sheets, recoloured to the horn and sinew palette, with a recurved tip added at
each end of the limb and the grip darkened. No external or generated artwork.

Bows have no worn (shoulder, belt or back) states of their own in this
repository, the shortbow included, so none are added here.

Run with Pillow to append the states (it is safe to run twice). `--check`
verifies the committed sheets match and `--preview <png>` writes a 4x review
sheet beside the shortbow and longbow. Released under Civ13 AGPL-3.0.
"""
import math
import sys
from pathlib import Path
from PIL import Image, ImageDraw, PngImagePlugin

ROOT = Path(__file__).resolve().parents[2]
ITEM_SHEET = ROOT / 'icons/obj/guns/bows.dmi'
HAND_SHEETS = [ROOT / 'icons/mob/items/lefthand_guns.dmi',
               ROOT / 'icons/mob/items/righthand_guns.dmi']
ARROW_SHEET = ROOT / 'icons/obj/weapons.dmi'
NAMES = ('compositebow0', 'compositebow1')
SOURCE = ('shortbow0', 'shortbow1')

# sinew back: light, shade
SINEW = [(112, 66, 42), (78, 44, 30)]
# horn belly: light, mid, shade
HORN = [(232, 218, 176), (198, 178, 128), (150, 128, 86)]
# bone tips: light, shade
BONE = [(244, 238, 216), (196, 186, 152)]
# grip wrap: thread, gap
WRAP = [(96, 78, 52), (48, 36, 24)]
# the bowstring colour of the other bows in the sheet
STRING = (154, 125, 81)

# the shortbow's colours, as the held sheets use them
OLD_STRING = (154, 125, 81)
HELD_RECOLOUR = {
    (82, 49, 31): SINEW[1],      # outer edge -> sinew back
    (59, 46, 26): SINEW[0],      # deep shade -> sinew
    (105, 75, 51): HORN[1],      # wood -> horn
    (128, 99, 57): HORN[0],      # lit wood -> pale horn
}


# ---------------------------------------------------------------- DMI sheets
def read_sheet(path):
    """(RGBA image, [[state, dirs, frames, extra metadata lines]])."""
    im = Image.open(path)
    states = []
    for line in im.info['Description'].split('\n'):
        if line.startswith('state = '):
            states.append([line[9:-1], 1, 1, []])
        elif line.startswith('\tdirs') and states:
            states[-1][1] = int(line.split('=')[1])
        elif line.startswith('\tframes') and states:
            states[-1][2] = int(line.split('=')[1])
        elif line.startswith('\t') and states:
            states[-1][3].append(line)
    return im.convert('RGBA'), states


def tiles_of(im, states, name):
    cols = im.size[0] // 32
    index = 0
    for state, dirs, frames, _ in states:
        count = dirs * frames
        if state == name:
            return [im.crop(((i % cols) * 32, (i // cols) * 32, (i % cols) * 32 + 32, (i // cols) * 32 + 32))
                    for i in range(index, index + count)]
        index += count
    raise KeyError(name)


def appended(path, new):
    """The sheet at `path` with the `new` states [(name, dirs, [tiles])] after
    every existing one. States of those names already at the end are redrawn in
    place, so a second run changes nothing."""
    im, states = read_sheet(path)
    names = [n for n, _, _ in new]
    kept = [s for s in states if s[0] not in names]
    if [s[0] for s in states[:len(kept)]] != [s[0] for s in kept]:
        sys.exit('%s: %s are not the last states' % (path, ', '.join(names)))
    cols = im.size[0] // 32
    used = sum(s[1] * s[2] for s in kept)
    total = used + sum(len(t) for _, _, t in new)
    rows = max(im.size[1] // 32, (total + cols - 1) // cols)
    out = Image.new('RGBA', (cols * 32, rows * 32))
    out.paste(im.crop((0, 0, cols * 32, (used // cols) * 32)), (0, 0))
    for i in range((used // cols) * cols, used):
        box = ((i % cols) * 32, (i // cols) * 32, (i % cols) * 32 + 32, (i // cols) * 32 + 32)
        out.paste(im.crop(box), box[:2])
    index = used
    for _, _, tiles in new:
        for tile in tiles:
            out.paste(tile, ((index % cols) * 32, (index // cols) * 32))
            index += 1
    text = '# BEGIN DMI\nversion = 4.0\n\twidth = 32\n\theight = 32\n'
    for state, dirs, frames, extra in kept:
        text += 'state = "%s"\n\tdirs = %d\n\tframes = %d\n' % (state, dirs, frames)
        text += ''.join(line + '\n' for line in extra)
    for name, dirs, tiles in new:
        text += 'state = "%s"\n\tdirs = %d\n\tframes = %d\n' % (name, dirs, len(tiles) // dirs)
    text += '# END DMI\n'
    return out, text


# ------------------------------------------------------------- the item icon
CENTRE = (16.5, 15.5)        # middle of the string line
HALF = 14.0                  # half the tip-to-tip length along the diagonal
# (position along the bow -1..1, height above the string line in pixels)
PROFILE = [(-1.0, 4.4), (-0.8, 1.0), (-0.42, 6.8), (0.0, 5.4), (0.42, 6.8), (0.8, 1.0), (1.0, 4.4)]
KNEE = 0.8                   # where the string leaves the limb
DRAW = -9.0                  # how far the nocked string is pulled back


def to_pixel(along, height):
    """Bow space (pixels along the string line, pixels toward the back) to the tile."""
    r = math.sqrt(0.5)
    return (CENTRE[0] + along * r + height * r, CENTRE[1] + along * r - height * r)


def curve(bend=1.0):
    """Dense samples (t, x, y, nx, ny) of the limb's centre line; n points to the back."""
    pts = [(t * HALF, h * bend) for t, h in PROFILE]
    pts = [pts[0]] + pts + [pts[-1]]
    out = []
    for i in range(1, len(pts) - 2):
        p0, p1, p2, p3 = pts[i - 1], pts[i], pts[i + 1], pts[i + 2]
        for k in range(80):
            s = k / 80.0
            pos, der = [], []
            for a in (0, 1):
                c1 = 0.5 * (p2[a] - p0[a])
                c2 = p0[a] - 2.5 * p1[a] + 2 * p2[a] - 0.5 * p3[a]
                c3 = -0.5 * p0[a] + 1.5 * p1[a] - 1.5 * p2[a] + 0.5 * p3[a]
                pos.append(p1[a] + c1 * s + c2 * s * s + c3 * s * s * s)
                der.append(c1 + 2 * c2 * s + 3 * c3 * s * s)
            x, y = to_pixel(pos[0], pos[1])
            length = math.hypot(der[0], der[1]) or 1.0
            n = (-der[1] / length, der[0] / length)        # bow-space normal, toward the back
            r = math.sqrt(0.5)
            out.append((pos[0] / HALF, x, y, n[0] * r + n[1] * r, n[0] * r - n[1] * r))
    return out


def line(px, a, b, c):
    """A one pixel line between two tile points."""
    x0, y0, x1, y1 = int(round(a[0])), int(round(a[1])), int(round(b[0])), int(round(b[1]))
    steps = max(abs(x1 - x0), abs(y1 - y0), 1)
    for i in range(steps + 1):
        px[(int(round(x0 + (x1 - x0) * i / steps)), int(round(y0 + (y1 - y0) * i / steps)))] = c


def item(loaded):
    px = {}
    bend = 1.08 if loaded else 1.0
    knee_h = PROFILE[1][1] * bend - 1.0
    a, b = to_pixel(-KNEE * HALF, knee_h), to_pixel(KNEE * HALF, knee_h)
    if loaded:
        nock = to_pixel(0, DRAW)
        line(px, a, nock, STRING)
        line(px, nock, b, STRING)
    else:
        line(px, a, b, STRING)
    samples = curve(bend)
    for y in range(32):
        for x in range(32):
            best = None
            for t, sx, sy, nx, ny in samples:
                d2 = (x - sx) ** 2 + (y - sy) ** 2
                if best is None or d2 < best[0]:
                    best = (d2, t, (x - sx) * nx + (y - sy) * ny)
            _, t, side = best
            end = abs(t)
            half = 1.5 if end < 0.8 else 1.0
            if best[0] > half * half or end > 0.995:
                continue
            if end < 0.11:                                   # wrapped grip
                c = WRAP[(x + 2 * y) % 3 == 0]
                if side < -0.5:
                    c = WRAP[0]
            elif end > 0.84:                                 # bone tips
                c = BONE[0] if side <= 0 else BONE[1]
            elif side > 0.45:                                # sinew back
                c = SINEW[1] if side > 1.0 else SINEW[0]
            elif side < -0.45:                               # horn belly
                c = HORN[0]
            else:
                c = HORN[2]
            px[(x, y)] = c
    im = Image.new('RGBA', (32, 32))
    for (x, y), c in px.items():
        if 0 <= x < 32 and 0 <= y < 32:
            im.putpixel((x, y), c + (255,))
    return im


# ----------------------------------------------------------- the held states
def held(tile):
    """A shortbow held tile as a composite bow: recoloured, the grip darkened
    and a recurved tip added past each end of the limb."""
    src = tile.load()
    wood = [(x, y) for y in range(32) for x in range(32)
            if src[x, y][3] and src[x, y][:3] != OLD_STRING]
    out = tile.copy()
    if not wood:
        return out
    px = out.load()
    for x, y in wood:
        px[x, y] = HELD_RECOLOUR.get(src[x, y][:3], SINEW[0]) + (src[x, y][3],)
    top, bottom = min(y for _, y in wood), max(y for _, y in wood)
    middle = (top + bottom) // 2
    for x, y in wood:
        if y in (middle, middle + 1):
            px[x, y] = WRAP[1] + (255,)
    # the limb bulges toward its back; the tips turn that way again
    mid = [x for x, y in wood if abs(y - middle) <= 2] or [x for x, _ in wood]
    ends = [x for x, y in wood if y in (top, bottom)]
    away = 1 if sum(mid) / len(mid) >= sum(ends) / len(ends) else -1
    for row, step in ((top, -1), (bottom, 1)):
        xs = [x for x, y in wood if y == row]
        x = (max(xs) if away > 0 else min(xs)) + away
        if 0 <= x < 32 and 0 <= row + step < 32 and not src[x, row + step][3]:
            px[x, row + step] = BONE[0] + (255,)
        for x in xs:
            px[x, row] = BONE[1] + (255,)
    return out


# ------------------------------------------------------------------- output
def build():
    """{sheet path: (image, metadata text)} for the three sheets."""
    out = {ITEM_SHEET: appended(ITEM_SHEET, [(NAMES[0], 1, [item(False)]), (NAMES[1], 1, [item(True)])])}
    for path in HAND_SHEETS:
        im, states = read_sheet(path)
        new = [(name, 4, [held(t) for t in tiles_of(im, states, source)])
               for name, source in zip(NAMES, SOURCE)]
        out[path] = appended(path, new)
    return out


def write_dmi():
    for path, (im, text) in build().items():
        meta = PngImagePlugin.PngInfo()
        meta.add_text('Description', text, zip=True)
        im.save(path, 'PNG', pnginfo=meta, optimize=True)


def check():
    stale = []
    for path, (im, text) in build().items():
        old = Image.open(path)
        if old.info.get('Description') != text or old.convert('RGBA').tobytes() != im.tobytes():
            stale.append(str(path))
    return stale


def preview(path, scale=4):
    """The item states beside the shortbow and longbow (bare, then with the
    arrow the game overlays on a loaded bow), and the held states by facing."""
    sheets = build()
    bows = sheets[ITEM_SHEET][0]
    _, bow_states = read_sheet(ITEM_SHEET)
    bow_states = bow_states + [[n, 1, 1, []] for n in NAMES if n not in [s[0] for s in bow_states]]
    arrow_im, arrow_states = read_sheet(ARROW_SHEET)
    arrow = tiles_of(arrow_im, arrow_states, 'arrow')[0]
    grounds = ((98, 122, 78, 255), (132, 100, 66, 255), (120, 118, 112, 255))
    kinds = ('compositebow', 'shortbow', 'longbow')
    big, pad, label = 32 * scale, 8, 14
    cell = big + pad
    width = pad + 6 * cell + 12 + 8 * cell
    height = pad + label + len(grounds) * cell + label + 2 * (label + cell) + pad
    out = Image.new('RGBA', (width, height), (24, 24, 24, 255))
    draw = ImageDraw.Draw(out)

    def place(art, x, y, bg):
        tile = Image.new('RGBA', (big, big), bg)
        tile.alpha_composite(art.resize((big, big), Image.NEAREST))
        out.paste(tile, (x, y))

    col = 0
    for kind in kinds:
        for n in (0, 1):
            art = tiles_of(bows, bow_states, '%s%d' % (kind, n))[0]
            x = pad + col * cell
            draw.text((x, pad), '%s%d' % (kind, n), fill=(230, 230, 230, 255))
            for g, bg in enumerate(grounds):
                shown = art.copy()
                if n and g:
                    shown.alpha_composite(arrow)             # as update_arrow_overlay() does
                place(shown, x, pad + label + g * cell, bg)
            col += 1
    draw.text((pad + 6 * cell + 12, pad), 'row 1 bare, rows 2-3 with the nocked arrow overlay', fill=(230, 230, 230, 255))
    for g in range(len(grounds)):                            # the loaded pair at 1x and 2x
        x = pad + 6 * cell + 12
        y = pad + label + g * cell
        for k, kind in enumerate(kinds):
            for n in (0, 1):
                art = tiles_of(bows, bow_states, '%s%d' % (kind, n))[0].copy()
                if n and g:
                    art.alpha_composite(arrow)
                small = Image.new('RGBA', (32, 32), grounds[g])
                small.alpha_composite(art)
                out.paste(small, (x + (k * 2 + n) * 36, y + 8))
                mid = Image.new('RGBA', (64, 64), grounds[g])
                mid.alpha_composite(art.resize((64, 64), Image.NEAREST))
                out.paste(mid, (x + (k * 2 + n) * 68, y + 52))
    y0 = pad + label + len(grounds) * cell
    draw.text((pad, y0), 'held: left hand S N E W, right hand S N E W - unloaded then loaded '
              '(compositebow above, shortbow below)', fill=(230, 230, 230, 255))
    for r, names in enumerate((NAMES, SOURCE)):
        y = y0 + label + r * (label + cell)
        col = 0
        for n in (0, 1):
            for hand in HAND_SHEETS:
                im, _ = sheets[hand]
                _, st = read_sheet(hand)
                st = [s for s in st if s[0] not in NAMES] + [[m, 4, 1, []] for m in NAMES]
                for tile in tiles_of(im, st, names[n]):
                    half = big // 2
                    tile2 = Image.new('RGBA', (half, half), grounds[0])
                    tile2.alpha_composite(tile.resize((half, half), Image.NEAREST))
                    out.paste(tile2, (pad + col * (half + 4), y))
                    col += 1
    out.save(path)


if __name__ == '__main__':
    if '--check' in sys.argv:
        stale = check()
        if stale:
            sys.exit('stale sheet: ' + ', '.join(stale))
        print('composite bow states match in 3 sheets')
    elif '--preview' not in sys.argv or '--write' in sys.argv:
        write_dmi()
    if '--preview' in sys.argv:
        preview(sys.argv[sys.argv.index('--preview') + 1])
