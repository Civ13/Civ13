"""Original scripted 32px art for the tool handle.

Every pixel comes from the fixed palette, shapes and coordinates in this file;
there is no external, traced or generated artwork. Released under Civ13's
AGPL-3.0 licence. Run with Pillow from the repository root:

    python3 tests/sprites/create_tool_handle.py [--check] [--preview sheet.png]

The game tints a handle with its material's colour (wood, sawn plank, iron,
moulded plastic and so on), so the art is drawn in neutral greys that take any
tint. It owns four sheets:

- icons/obj/tool_handle.dmi, state "handle": a shaped haft lying on the
  diagonal - a swelled butt knob, a gently bowed grip scored with three rings,
  a shoulder, and a narrower pale tongue at the top that a tool head seats on.
- icons/mob/items/lefthand_tool_handle.dmi and righthand_tool_handle.dmi,
  state "handle" (4 directions): the bare haft carried in a hand.
- icons/mob/tool_handle_worn.dmi (4 directions): "handle" tucked through the
  belt at the hip and "handle_shoulder" slung across the back on a cord.

To change the look, edit this script and rerun it; do not hand-edit the DMIs.
"""
import math
import sys
from pathlib import Path
from PIL import Image, PngImagePlugin

ROOT = Path(__file__).resolve().parents[2]
S = 32
ITEM_DMI = 'icons/obj/tool_handle.dmi'
LEFT_DMI = 'icons/mob/items/lefthand_tool_handle.dmi'
RIGHT_DMI = 'icons/mob/items/righthand_tool_handle.dmi'
WORN_DMI = 'icons/mob/tool_handle_worn.dmi'
STATE = 'handle'
SHOULDER_STATE = 'handle_shoulder'

# Neutral greys: the material colour multiplies over them in game.
PAL = {
    'o': '#3a3836',                  # outline
    'W': '#ffffff', 'H': '#eceae6',  # lit edge
    'L': '#cfccc6', 'M': '#aeaaa3',  # body
    'D': '#85817a', 'K': '#5e5a54',  # shaded edge and the scored rings
    'c': '#2a2622',                  # carrying cord
}


def rgba(key, alpha=255):
    c = PAL[key]
    return tuple(int(c[i:i + 2], 16) for i in (1, 3, 5)) + (alpha,)


def outline(im, key='o'):
    """Put a 1px outline on every clear pixel that touches a drawn one."""
    p = im.load()
    edge = []
    for y in range(S):
        for x in range(S):
            if p[x, y][3]:
                continue
            for a, b in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                if 0 <= x + a < S and 0 <= y + b < S and p[x + a, y + b][3]:
                    edge.append((x, y))
                    break
    for x, y in edge:
        p[x, y] = rgba(key)
    return im


# The loose haft runs from its butt (lower left) to its tongue (upper right).
BUTT = (5.5, 26.5)
TONGUE = (26.5, 5.5)
BOW = 0.9        # how far the grip bows toward the lower right, in pixels
RINGS = (0.17, 0.24, 0.31)   # scored grip rings, as fractions of the length
RING_WIDTH = 0.02
SHOULDER_AT = 0.82           # where the haft steps down to the tongue


def half_width(t):
    if t < 0.06:                       # butt knob
        return 2.05
    if t < 0.11:                       # waist above the knob
        return 1.2
    if t < SHOULDER_AT:                # grip and belly
        return 1.3 + 0.3 * math.sin(math.pi * (t - 0.11) / (SHOULDER_AT - 0.11))
    return 0.85                        # tongue


def haft():
    im = Image.new('RGBA', (S, S))
    p = im.load()
    ax, ay = BUTT
    bx, by = TONGUE
    length = math.hypot(bx - ax, by - ay)
    ux, uy = (bx - ax) / length, (by - ay) / length
    nx, ny = -uy, ux                   # points to the lower right, away from the light
    for y in range(S):
        for x in range(S):
            best = None
            for k in range(0, 201):    # nearest point of the bowed centre line
                t = k / 200.0
                bow = BOW * math.sin(math.pi * t)
                cx, cy = ax + ux * length * t + nx * bow, ay + uy * length * t + ny * bow
                d = math.hypot(x + 0.5 - cx, y + 0.5 - cy)
                if best is None or d < best[0]:
                    best = (d, t, (x + 0.5 - cx) * nx + (y + 0.5 - cy) * ny)
            d, t, side = best
            w = half_width(t)
            if d > w or (t in (0.0, 1.0) and d > 0.8 * w):
                continue
            f = side / w               # -1 lit edge .. +1 shaded edge
            key = 'W' if f < -0.45 else 'H' if f < 0.0 else 'L' if f < 0.4 else 'M' if f < 0.75 else 'D'
            if any(abs(t - r) < RING_WIDTH for r in RINGS):
                key = 'D' if f < 0.0 else 'K'
            if t >= SHOULDER_AT:       # the tongue: fresh-cut and paler than the worked grip
                key = 'W' if f < 0.2 else 'L'
            p[x, y] = rgba(key)
    return outline(im)


def stick(points, cord=()):
    """A carried haft two pixels thick: `points` are (x, y) from butt to tongue."""
    im = Image.new('RGBA', (S, S))
    p = im.load()
    for x, y in cord:
        p[x, y] = rgba('c')
    (x0, y0), (x1, y1) = points
    n = max(abs(x1 - x0), abs(y1 - y0))
    steep = abs(y1 - y0) > abs(x1 - x0)
    for k in range(n + 1):
        x = round(x0 + (x1 - x0) * k / n)
        y = round(y0 + (y1 - y0) * k / n)
        lit = 'K' if k == 0 else 'W' if k >= n - 1 else 'H'      # dark butt, pale fresh-cut tongue
        shade = 'K' if k == 0 else 'M' if k >= n - 1 else 'D'
        if steep:                      # nearly upright: shade the right-hand pixel
            p[x, y], p[x + 1, y] = rgba(lit), rgba(shade)
        else:                          # diagonal: shade the pixel below
            p[x, y], p[x, y + 1] = rgba(lit), rgba(shade)
    return im


# In the hand, per direction (south, north, east, west): butt, then tongue.
# Placed on the line the game's other hafted things are carried on.
LEFT_AT = (((19, 23), (28, 14)), ((12, 23), (3, 14)), ((17, 24), (26, 15)), ((18, 22), (9, 13)))
RIGHT_AT = (((12, 23), (3, 14)), ((19, 23), (28, 14)), ((12, 23), (21, 14)), ((12, 21), (4, 13)))

# Through the belt at the hip: nearly upright, butt down.
BELT_AT = (((11, 24), (12, 15)), ((20, 24), (19, 15)), ((15, 24), (17, 14)), ((16, 24), (14, 14)))

# Slung across the back. From the front only the two ends and the cord show.
CORD_FRONT = tuple((11 + k, 10 + k) for k in range(10))
CORD_SIDE_E = ((13, 9), (14, 10), (15, 11), (15, 12), (15, 13), (14, 14), (13, 15))
CORD_SIDE_W = tuple((S - 1 - x, y) for x, y in CORD_SIDE_E)


def slung():
    front = stick(((21, 21), (22, 19)), CORD_FRONT)
    p = front.load()
    for x, y, key in ((9, 6, 'W'), (10, 6, 'M'), (10, 7, 'H'), (11, 7, 'D'), (10, 8, 'H'), (11, 8, 'D')):   # the tongue over the shoulder
        p[x, y] = rgba(key)
    back = stick(((10, 21), (21, 6)))
    east = stick(((10, 21), (12, 6)), CORD_SIDE_E)
    west = stick(((20, 21), (18, 6)), CORD_SIDE_W)
    return [front, back, east, west]


def build():
    return {
        ITEM_DMI: (1, [(STATE, [haft()])]),
        LEFT_DMI: (4, [(STATE, [stick(s) for s in LEFT_AT])]),
        RIGHT_DMI: (4, [(STATE, [stick(s) for s in RIGHT_AT])]),
        WORN_DMI: (4, [(STATE, [stick(s) for s in BELT_AT]), (SHOULDER_STATE, slung())]),
    }


def write_dmi(path, states, dirs=1):
    """Write states [(name, [frame per dir])] as a fresh 32px DMI."""
    frames = [f for _, fs in states for f in fs]
    sheet = Image.new('RGBA', (len(frames) * S, S))
    for n, f in enumerate(frames):
        sheet.paste(f, (n * S, 0))
    lines = ['# BEGIN DMI', 'version = 4.0', '\twidth = %d' % S, '\theight = %d' % S]
    for name, fs in states:
        assert len(fs) == dirs, name
        lines += ['state = "%s"' % name, '\tdirs = %d' % dirs, '\tframes = 1']
    meta = PngImagePlugin.PngInfo()
    meta.add_text('Description', '\n'.join(lines + ['# END DMI', '']), zip=True)
    sheet.save(path, format='PNG', pnginfo=meta, optimize=True)


def read_frames(path):
    im = Image.open(path).convert('RGBA')
    return [im.crop((x, y, x + S, y + S)) for y in range(0, im.height, S) for x in range(0, im.width, S)]


def check(path, states):
    want = [f for _, fs in states for f in fs]
    have = read_frames(path) if path.exists() else []
    ok = len(want) == len(have) and all(a.tobytes() == b.tobytes() for a, b in zip(want, have))
    print('%s %s' % (path.relative_to(ROOT), 'matches' if ok else 'DIFFERS from the script'))
    return ok


def tint(im, colour):
    """What the game's `color` does: multiply every channel."""
    r, g, b = (int(colour[i:i + 2], 16) for i in (1, 3, 5))
    out = im.copy()
    p = out.load()
    for y in range(S):
        for x in range(S):
            pr, pg, pb, pa = p[x, y]
            p[x, y] = (pr * r // 255, pg * g // 255, pb * b // 255, pa)
    return out


# Material colours from code/modules/materials/materials.dm, for the preview.
TINTS = (('wood', '#824B28'), ('sawn plank', '#D2BA9C'), ('iron', '#5C5454'), ('plastic', '#dddddd'))


def preview(out, sheets):
    grounds = ((88, 104, 84, 255), (196, 188, 170, 255), (108, 84, 60, 255))
    item = sheets[ITEM_DMI][1][0][1][0]
    z = 8
    body = None
    human = ROOT / 'icons/mob/human.dmi'
    if human.exists():                 # a plain body to show the carried sprites on
        frames = read_frames(human)
        body = frames[2:6]
    rows = [sheets[LEFT_DMI][1][0][1], sheets[RIGHT_DMI][1][0][1], sheets[WORN_DMI][1][0][1], sheets[WORN_DMI][1][1][1]]
    w = len(TINTS) * S * z
    sheet = Image.new('RGBA', (w + 4 * S * 4 + 16, max(S * z + len(grounds) * (S + 4) + 8, len(rows) * S * 4)), (40, 44, 48, 255))
    for n, (_, colour) in enumerate(TINTS):
        cell = Image.new('RGBA', (S, S), grounds[n % len(grounds)])
        cell.alpha_composite(tint(item, colour))
        sheet.paste(cell.resize((S * z, S * z), Image.NEAREST), (n * S * z, 0))
        for g, bg in enumerate(grounds):   # true size, for scale
            small = Image.new('RGBA', (S, S), bg)
            small.alpha_composite(tint(item, colour))
            sheet.paste(small, (n * S * z + g * (S + 4), S * z + 8))
    for r, frames in enumerate(rows):
        for d, f in enumerate(frames):
            cell = Image.new('RGBA', (S, S), grounds[0])
            if body:
                cell.alpha_composite(body[d])
            cell.alpha_composite(tint(f, TINTS[0][1]))
            sheet.paste(cell.resize((S * 4, S * 4), Image.NEAREST), (w + 16 + d * S * 4, r * S * 4))
    sheet.save(out)
    print('wrote', out)


def main():
    sheets = build()
    if '--preview' in sys.argv:
        preview(sys.argv[sys.argv.index('--preview') + 1], sheets)
        return 0
    if '--check' in sys.argv:
        results = [check(ROOT / path, states) for path, (_, states) in sheets.items()]
        return 0 if all(results) else 1
    for path, (dirs, states) in sheets.items():
        write_dmi(ROOT / path, states, dirs)
        print('wrote', path)
    return 0


if __name__ == '__main__':
    sys.exit(main())
