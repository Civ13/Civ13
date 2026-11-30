"""Hand-placed art for the tethered balloons in icons/obj/balloons.dmi:
the 18th century hot-air balloon, the First World War kite (observation)
balloon and the Second World War barrage balloon, each laid out on the
ground and aloft. Every pixel is placed by this script from a fixed palette
(Pillow only); no external or generated artwork.

Icons are 64 x 96 and one direction. The code draws them with
pixel_x = -16 on a single tile, so the tile is the bottom-centre 32 px of
the icon (x 16..47, y 64..95): the basket, the stake and the winch stand
there and the tether or cable comes down to x = 32. Seen from the side, lit
from the upper left, with a dark outline.

    python3 tests/sprites/create_balloons.py [--check] [--preview PNG]

`--check` writes nothing and fails when the committed sheet differs from what
this script draws. `--preview <png>` writes an enlarged review sheet.
Released under Civ13 AGPL-3.0.
"""
import math
import sys
from pathlib import Path
from PIL import Image

sys.path.insert(0, str(Path(__file__).resolve().parent))
from trainkit import Canvas, mix, noise, read_dmi, sheet_image, write_dmi  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
SHEET = ROOT / 'icons/obj/balloons.dmi'
SIZE = (64, 96)
COLS = 6

OUT = (34, 28, 26)
# light -> dark
BLUE = [(140, 172, 210), (100, 136, 186), (68, 100, 152), (46, 68, 112)]
GOLD = [(244, 216, 134), (216, 176, 90), (170, 128, 56), (116, 84, 36)]
KHAKI = [(196, 190, 156), (164, 158, 126), (130, 126, 100), (98, 94, 76), (70, 66, 56)]
SILVER = [(234, 236, 238), (200, 204, 210), (162, 168, 176), (122, 128, 138), (86, 90, 102)]
WICKER = [(224, 194, 130), (190, 154, 94), (150, 114, 64), (104, 76, 40)]
TIMBER = [(186, 140, 90), (156, 110, 66), (124, 84, 48), (92, 60, 34)]
IRON = [(150, 154, 164), (104, 108, 120), (68, 70, 82), (42, 42, 52)]
OLIVE = [(142, 150, 118), (108, 118, 90), (78, 88, 68), (54, 62, 50)]
FIRE = [(255, 244, 170), (255, 196, 70), (240, 120, 36)]
ROPE = [(196, 168, 118), (146, 118, 78)]
CABLE = [(120, 124, 134), (72, 76, 88)]
RIG = (92, 78, 58)
GRASS = (104, 128, 76)

TILE_X = 32   # the tether comes down here
GROUND = 93


def tone(ramp, t):
    return ramp[max(0, min(len(ramp) - 1, int(t * len(ramp))))]


def darker(ramp, col, steps=1):
    return ramp[min(len(ramp) - 1, ramp.index(col) + steps)]


def outline(c, col=OUT):
    edge = set()
    for (x, y) in c.px:
        for p in ((x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)):
            if p not in c.px:
                edge.add(p)
    for x, y in edge:
        c.wput(x, y, col)


def ground_shadow(c, x0, x1, y=GROUND):
    """A soft shadow on the ground, only where nothing is drawn."""
    for yy, inset, a in ((y, 0, 90), (y + 1, 2, 60)):
        for x in range(x0 + inset, x1 - inset + 1):
            if (x, yy) not in c.px:
                c.wput(x, yy, (0, 0, 0), a)


def tether(c, x0, y0, x1, y1, cols, sag=0):
    """A rope or cable, one pixel wide, with a slight belly."""
    n = max(abs(y1 - y0), abs(x1 - x0))
    for i in range(n + 1):
        t = i / n
        x = x0 + (x1 - x0) * t + sag * 4 * t * (1 - t)
        y = y0 + (y1 - y0) * t
        c.wput(int(round(x)), int(round(y)), cols[(i // 2) % 2])


def ellipse(c, cx, cy, rx, ry, colour):
    for y in range(int(cy - ry) - 1, int(cy + ry) + 2):
        for x in range(int(cx - rx) - 1, int(cx + rx) + 2):
            nx, ny = (x - cx) / rx, (y - cy) / ry
            if nx * nx + ny * ny <= 1.0:
                c.put(x, y, colour(x, y, nx, ny))


# ------------------------------------------------------------- baskets --

def basket(c, x0, y0, x1, y1, taper=1):
    """A wicker basket seen from the side: rolled rim, woven wall, foot."""
    h = y1 - y0
    for y in range(y0, y1 + 1):
        inset = taper * (y - y0) // max(1, h) if y > y0 + 1 else 0
        for x in range(x0 + inset, x1 - inset + 1):
            t = (x - x0) / max(1, x1 - x0)
            ramp_i = 0 if t < 0.2 else (1 if t < 0.62 else 2)
            if y <= y0 + 1:
                col = WICKER[0] if (y == y0 and t < 0.7) else WICKER[1]
                if t > 0.85:
                    col = WICKER[2]
            elif y == y1:
                col = WICKER[3]
            else:
                col = WICKER[ramp_i]
                if (x + ((y - y0) // 2) * 2) % 4 == 0:
                    col = WICKER[min(3, ramp_i + 1)]
                elif (y - y0) % 2 == 0 and (x + y) % 2 == 0:
                    col = WICKER[min(3, ramp_i + 1)]
            c.put(x, y, col)


def brazier(c, cx, y0, lit=False):
    """A small iron fire basket on three legs; its top row is y0."""
    c.rect(cx - 4, y0, cx + 4, y0, IRON[0])
    c.rect(cx - 3, y0 + 1, cx + 3, y0 + 2, IRON[1])
    c.rect(cx - 2, y0 + 3, cx + 2, y0 + 3, IRON[2])
    for x in (cx - 3, cx - 1, cx + 1, cx + 3):
        c.put(x, y0 + 1, IRON[3])
    c.rect(cx + 2, y0 + 1, cx + 3, y0 + 2, IRON[2])
    for x in (cx - 3, cx + 3):
        c.rect(x, y0 + 4, x, y0 + 5, IRON[2])
    c.put(cx, y0 + 4, IRON[3])
    if lit:
        c.rect(cx - 2, y0 - 1, cx + 2, y0 - 1, FIRE[2])
        c.rect(cx - 1, y0 - 2, cx + 1, y0 - 1, FIRE[1])
        c.put(cx, y0 - 3, FIRE[1])
        c.put(cx, y0 - 2, FIRE[0])
    else:
        c.rect(cx - 3, y0 - 1, cx + 3, y0 - 1, (58, 50, 48))
        c.rect(cx - 1, y0 - 2, cx + 2, y0 - 2, (74, 64, 60))
        c.put(cx - 2, y0 - 1, (96, 84, 78))
        c.put(cx + 1, y0 - 1, (150, 70, 40))


def stake(c, x=TILE_X):
    c.rect(x - 1, GROUND - 6, x + 1, GROUND - 1, TIMBER[2])
    c.rect(x - 1, GROUND - 6, x - 1, GROUND - 1, TIMBER[0])
    c.rect(x + 1, GROUND - 5, x + 1, GROUND - 1, TIMBER[3])
    c.rect(x - 1, GROUND - 7, x + 1, GROUND - 7, TIMBER[1])
    c.rect(x - 2, GROUND - 4, x + 2, GROUND - 4, ROPE[0])
    c.put(x + 2, GROUND - 4, ROPE[1])


def winch(c, x0, y0, steel):
    """A ground winch, 15 wide and 12 tall: skids, two cheeks, the drum and
    its cable. Timber with a hand crank, or (steel) a welded frame with a
    small engine."""
    frame = OLIVE if steel else TIMBER
    # skids
    c.rect(x0, y0 + 10, x0 + 14, y0 + 10, frame[1])
    c.rect(x0, y0 + 11, x0 + 14, y0 + 11, frame[3])
    c.put(x0, y0 + 10, frame[0])
    # cheeks
    for xa in (x0 + 1, x0 + 11):
        for i, y in enumerate(range(y0 + 2, y0 + 10)):
            w = 1 + i // 3
            c.rect(xa + 1 - w // 2, y, xa + 1 + (w + 1) // 2, y, frame[2])
            c.put(xa + 1 - w // 2, y, frame[0 if xa == x0 + 1 else 1])
        c.put(xa + 1, y0 + 5, IRON[3])
    # drum wound with cable
    for y in range(y0 + 3, y0 + 9):
        row = (0, 0, 1, 1, 2, 3)[y - y0 - 3]
        for x in range(x0 + 4, x0 + 11):
            col = IRON[row]
            if (x - x0) % 2 == 0:
                col = IRON[min(3, row + 1)]
            c.put(x, y, col)
    c.rect(x0 + 4, y0 + 3, x0 + 4, y0 + 8, IRON[2])
    c.rect(x0 + 10, y0 + 3, x0 + 10, y0 + 8, IRON[3])
    if steel:
        # engine box with its exhaust stub
        c.rect(x0 - 6, y0 + 4, x0 - 1, y0 + 9, OLIVE[2])
        c.rect(x0 - 6, y0 + 4, x0 - 1, y0 + 4, OLIVE[0])
        c.rect(x0 - 6, y0 + 5, x0 - 6, y0 + 9, OLIVE[1])
        c.rect(x0 - 1, y0 + 5, x0 - 1, y0 + 9, OLIVE[3])
        for y in (y0 + 6, y0 + 8):
            c.rect(x0 - 5, y, x0 - 3, y, OLIVE[3])
        c.rect(x0 - 4, y0 + 1, x0 - 4, y0 + 3, IRON[1])
        c.put(x0 - 4, y0 + 1, IRON[0])
        c.rect(x0 - 6, y0 + 10, x0 - 1, y0 + 10, OLIVE[1])
        c.rect(x0 - 6, y0 + 11, x0 - 1, y0 + 11, OLIVE[3])
    else:
        # crank
        c.rect(x0 + 14, y0 + 5, x0 + 15, y0 + 5, IRON[1])
        c.rect(x0 + 16, y0 + 2, x0 + 16, y0 + 5, IRON[1])
        c.rect(x0 + 16, y0 + 1, x0 + 18, y0 + 1, TIMBER[0])


# ------------------------------------------------------------ hot air --

GORE_U = (-1.01, -0.924, -0.707, -0.383, 0.0, 0.383, 0.707, 0.924, 1.01)


def gore(u):
    for i in range(8):
        if u < GORE_U[i + 1]:
            return i, (u - GORE_U[i]) / (GORE_U[i + 1] - GORE_U[i])
    return 7, 1.0


def montgolfier(c, cx=31.5, cy=21, rx=23.0, ry=19.0, neck_y=47, neck=4.0):
    """The inflated paper and linen envelope: blue, with gold crown, band,
    festoons, medallions and a striped throat."""
    def hw(y):
        if y <= cy:
            t = (cy - y) / ry
            return rx * math.sqrt(max(0.0, 1 - t * t))
        t = (y - cy) / (neck_y - cy)
        return neck + (rx - neck) * (1 - t ** 1.9)

    for y in range(int(cy - ry), neck_y + 1):
        w = hw(y)
        for x in range(0, 64):
            dx = x - cx
            if abs(dx) > w:
                continue
            u = dx / w
            g, f = gore(u)
            g2, _ = gore((dx + 1) / w) if abs(dx + 1) <= w else (g, 0)
            ny = (y - cy) / ry if y <= cy else (y - cy) / (neck_y - cy)
            t = 0.5 + 0.5 * (0.62 * dx / rx + 0.62 * ny)
            yb = y - int(round(2.4 * (1 - u * u)))   # bands sag toward the middle
            ramp = BLUE
            if yb < 3:
                ramp = GOLD
            elif yb in (19, 24):
                ramp, t = GOLD, t + 0.3
            elif 20 <= yb <= 23:
                ramp = GOLD
                if (g + yb) % 2 == 0 and 0.3 < f < 0.7 and yb in (21, 22):
                    ramp = BLUE
            elif 8 <= yb <= 14 and g in (1, 3, 4, 6) and abs(f - 0.5) * 9 <= 3.4 - abs(yb - 11):
                ramp = GOLD   # medallions
            elif 25 <= yb <= 31:
                swag = 25 + int(round(5 * (1 - (2 * f - 1) ** 2)))
                if yb in (swag, swag + 1):
                    ramp = GOLD
            elif yb >= 36:
                if (g + (0 if f < 0.5 else 1)) % 2 == 0:
                    ramp = GOLD
                if y >= neck_y - 1:
                    ramp, t = GOLD, t + 0.2
            col = tone(ramp, t)
            if g2 != g and ramp is BLUE:
                col = darker(BLUE, col)
            if (dx / rx + 0.42) ** 2 + (ny + 0.5) ** 2 < 0.02:
                col = mix(col, (255, 255, 255), 0.35)
            c.put(x, y, col)


def cloth_colour(x, y):
    """Blue and gold gores as they fall in a heap."""
    k = (x * 2 + y * 3 + (y * y) // 9) // 7
    return GOLD if k % 3 == 0 else BLUE


def heap(c, lobes, ramp_of, seed=0):
    """Loose cloth: overlapping lobes, far ones first, creased and shaded."""
    for i, (cx, cy, rx, ry) in enumerate(lobes):
        def colour(x, y, nx, ny, i=i):
            ramp = ramp_of(x, y)
            t = 0.5 + 0.5 * (0.45 * nx + 0.8 * ny)
            col = tone(ramp, t)
            crease = (x * 3 - y * 4 + i * 5 + (x * y) // 13) % 11
            if crease == 0 and ny > -0.7:
                col = darker(ramp, col)
            elif crease == 5 and ny < 0.2:
                col = ramp[max(0, ramp.index(col) - 1)]
            if nx * nx + ny * ny > 0.72 and nx + ny > 0.5:
                col = darker(ramp, col)
            return col
        ellipse(c, cx, cy, rx, ry, colour)


def hot_air_grounded():
    c = Canvas(*SIZE)
    heap(c, ((31, 79, 11, 6), (13, 87, 11, 5.5), (49, 82, 12, 9.5), (55, 88, 7.5, 4.5), (43, 89, 6, 3.5)),
         cloth_colour)
    basket(c, 24, 77, 40, 92, taper=1)
    brazier(c, 32, 72)
    # a guy rope from the basket rim onto the cloth
    c.line(40, 78, 46, 74, ROPE[1])
    c.line(24, 78, 18, 83, ROPE[1])
    outline(c)
    ground_shadow(c, 3, 62)
    return c.image()


def hot_air_aloft():
    c = Canvas(*SIZE)
    montgolfier(c)
    brazier(c, 32, 50, lit=True)
    basket(c, 25, 55, 38, 62, taper=1)
    stake(c)
    outline(c)
    for xa, xb in ((28, 25), (35, 38), (30, 29), (33, 34)):
        c.line(xa, 48, xb, 54, RIG)
    tether(c, 32, 64, TILE_X, GROUND - 8, ROPE, sag=0.6)
    ground_shadow(c, TILE_X - 4, TILE_X + 5)
    return c.image()


# ------------------------------------------------------- kite balloons --

def gasbag(c, ramp, x0, x1, cy0, ry, fat, slim, slope, seams):
    """A streamlined gas bag seen from the side, nose to the left and held a
    little nose-up. Returns belly(x), the row under the bag at a column."""
    def shape(x):
        t = (x - x0) / (x1 - x0)
        if t < fat:
            k = (fat - t) / fat
            h = ry * math.sqrt(max(0.0, 1 - k * k))
        else:
            k = (t - fat) / (1 - fat)
            h = ry * (1 - slim * k * k)
        return cy0 + (x - (x0 + x1) / 2) * slope, h

    for x in range(x0, x1 + 1):
        cy, h = shape(x)
        for y in range(int(cy - h), int(cy + h) + 1):
            if abs(y - cy) > h:
                continue
            v = (y - cy) / max(h, 0.5)
            nx = (x - (x0 + x1) / 2) / ((x1 - x0) / 2)
            t = 0.5 + 0.5 * (0.3 * nx + 0.9 * v)
            col = tone(ramp, t)
            if -0.8 < v < -0.5 and nx < 0.5:
                col = ramp[0]
            vy = (y + 1 - cy) / max(h, 0.5)
            if any(v < s <= vy for s in seams) or ((x - x0) % 9 == 6 and abs(v) < 0.95):
                col = darker(ramp, col)
            c.put(x, y, col)

    def belly(x):
        cy, h = shape(x)
        return int(cy + h) + 1
    return belly


def fin(c, ramp, cx, cy, rx, ry, shade=0):
    """One air-filled tail lobe."""
    def colour(x, y, nx, ny):
        t = 0.5 + 0.5 * (0.35 * nx + 0.85 * ny) + shade
        col = tone(ramp, t)
        if abs(ny) < 0.12 and nx > -0.6:
            col = darker(ramp, col)
        return col
    ellipse(c, cx, cy, rx, ry, colour)


def folded(c, ramp, x0, x1, ybot, layers, seed=0):
    """A deflated envelope folded into a strapped stack."""
    top = ybot
    for i in range(layers):
        y1 = ybot - i * 4
        y0 = y1 - 3
        a = x0 + i + int(noise(i, seed, 3) * 2)
        b = x1 - i - int(noise(i, seed, 4) * 3)
        for y in range(y0, y1 + 1):
            for x in range(a, b + 1):
                if (x in (a, b)) and (y in (y0, y1)):
                    continue
                col = ramp[2]
                if y == y0:
                    col = ramp[0] if x < b - 4 else ramp[1]
                elif y == y1:
                    col = ramp[4]
                elif y == y0 + 1:
                    col = ramp[1]
                if x >= b - 2 and y > y0:
                    col = darker(ramp, col)
                if noise(x // 2, y, seed + 9) < 0.1 and y0 < y < y1:
                    col = darker(ramp, col)
                c.put(x, y, col)
        top = y0
    for x in (x0 + 5, x1 - 7):
        c.rect(x, top, x, ybot, TIMBER[3])
        c.put(x, top, TIMBER[1])
    return top


def observation_grounded():
    c = Canvas(*SIZE)
    top = folded(c, KHAKI, 2, 23, 92, 3, seed=1)
    # a slack tail lobe and the rigging bundle on top of the stack
    fin(c, KHAKI, 12, top - 2, 8, 3.2)
    c.line(17, top - 1, 23, 86, RIG)
    winch(c, 25, 81, steel=False)
    outline(c)
    tether(c, 22, 87, 31, 83, CABLE)
    ground_shadow(c, 1, 44)
    return c.image()


def observation_aloft():
    c = Canvas(*SIZE)
    fin(c, KHAKI, 50, 14, 7.5, 4.2, shade=0.12)          # far upper lobe
    belly = gasbag(c, KHAKI, 4, 57, 20, 11.0, 0.36, 0.72, 0.09, (-0.45, 0.15, 0.62))
    fin(c, KHAKI, 49, 31, 7.5, 5.6)                      # rudder lobe under the tail
    fin(c, KHAKI, 52, 20, 8, 4.4, shade=-0.08)           # near upper lobe
    basket(c, 36, 47, 43, 53, taper=0)
    winch(c, 25, 81, steel=False)
    outline(c)
    junction = (21, 43)
    for x in (10, 17, 24, 31):
        c.line(x, belly(x) + 1, junction[0], junction[1], RIG)
    c.line(33, belly(33) + 1, 36, 45, RIG)
    c.line(46, 38, 43, 45, RIG)
    tether(c, junction[0], junction[1], TILE_X, 82, CABLE, sag=-0.5)
    ground_shadow(c, 24, 44)
    return c.image()


def barrage_grounded():
    c = Canvas(*SIZE)
    top = folded(c, SILVER, 1, 21, 92, 4, seed=2)
    fin(c, SILVER, 9, top - 2, 7.5, 3.4)
    fin(c, SILVER, 17, top, 5, 2.6, shade=0.1)
    winch(c, 28, 81, steel=True)
    outline(c)
    tether(c, 20, 84, 34, 83, CABLE)
    ground_shadow(c, 0, 43)
    return c.image()


def barrage_aloft():
    c = Canvas(*SIZE)
    fin(c, SILVER, 50, 11, 8.5, 5.2, shade=0.12)
    belly = gasbag(c, SILVER, 3, 58, 23, 14.5, 0.4, 0.62, 0.07, (-0.4, 0.2, 0.66))
    fin(c, SILVER, 50, 39, 8.5, 6.4)
    fin(c, SILVER, 53, 25, 9, 5.4, shade=-0.08)
    winch(c, 28, 81, steel=True)
    outline(c)
    junction = (29, 53)
    for x in (12, 20, 28, 36, 43):
        c.line(x, belly(x) + 1, junction[0], junction[1], RIG)
    tether(c, junction[0], junction[1], 35, 82, CABLE, sag=-0.3)
    ground_shadow(c, 21, 44)
    return c.image()


def balloon_states():
    return {
        'hot_air_grounded': [hot_air_grounded()],
        'hot_air_aloft': [hot_air_aloft()],
        'observation_grounded': [observation_grounded()],
        'observation_aloft': [observation_aloft()],
        'barrage_grounded': [barrage_grounded()],
        'barrage_aloft': [barrage_aloft()],
    }


def write_preview(path, states):
    scale = 4
    im = Image.new('RGBA', (len(states) * 72 + 8, 112), GRASS + (255,))
    for i, group in enumerate(states.values()):
        x0 = 8 + i * 72
        # the tile the balloon stands on
        for y in range(8 + 64, 8 + 96):
            for x in range(x0 + 16, x0 + 48):
                im.putpixel((x, y), mix(GRASS, (60, 84, 44), 0.35) + (255,))
        im.alpha_composite(group[0], (x0, 8))
    im.resize((im.width * scale, im.height * scale), Image.NEAREST).save(path)


def main(argv):
    states = balloon_states()
    if '--check' in argv:
        ok = SHEET.exists()
        if ok:
            ok = Image.open(SHEET).convert('RGBA').tobytes() == sheet_image(states, size=SIZE, cols=COLS).tobytes()
            ok = ok and list(read_dmi(SHEET)) == list(states)
        print('balloon sheet matches' if ok else 'balloon sheet is out of date')
        return 0 if ok else 1
    write_dmi(SHEET, states, size=SIZE, cols=COLS)
    print('wrote %s (%d states)' % (SHEET.relative_to(ROOT), len(states)))
    if '--preview' in argv:
        write_preview(Path(argv[argv.index('--preview') + 1]), states)
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
