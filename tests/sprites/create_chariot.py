"""Hand-placed art for the two-horse war chariot in
icons/obj/vehicles/chariot.dmi (state "chariot", 96 x 96, four directions).
Every pixel is placed by this script from a fixed palette (Pillow only); no
external or generated artwork.

The chariot is drawn like the carriages of create_carriages.py: seen from
above, heading north in canonical coordinates and turned into each BYOND
direction by trainkit.py, lit from the upper left. It stands on the same
footprint (2 tiles wide, 3 long, centred in the 96 px icon) but fills little
of it: a small open-backed wicker car over the axle at the rear, two large
six-spoked wheels canted outward so their spokes show, and a long draught
pole running to the front edge of the footprint with the yoke bar across it.
The team and its harness are drawn ahead of it by carriage.dm.

    python3 tests/sprites/create_chariot.py [--check] [--preview PNG]

`--check` writes nothing and fails when the committed sheet differs from what
this script draws. `--preview <png>` writes a review sheet with a crew and a
team in harness.
Released under Civ13 AGPL-3.0.
"""
import math
import sys
from pathlib import Path
from PIL import Image

sys.path.insert(0, str(Path(__file__).resolve().parent))
from trainkit import Canvas, HEADING, directions, mix, noise, read_dmi, sheet_image, write_dmi  # noqa: E402
from create_carriages import BRASS, HIDE, IRON, OAK, figure, fitting_states, local_point, scene  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
SHEET = ROOT / 'icons/obj/vehicles/chariot.dmi'
SIZE = (96, 96)
COLS = 4

# lit, face, shade, outline
WICKER = ((226, 198, 136), (192, 158, 98), (150, 116, 66), (84, 60, 30))
OUT = (58, 38, 20)

# The car in canonical coordinates (heading north, front at y = 0).
CAR_CX = 47.5
CAR_FRONT, CAR_SHOULDER, CAR_WALL_END, CAR_REAR = 48, 60, 80, 83
AXLE_Y = 72
WHEELS = (23, 72)
# Where the two men stand: (along, across) as carriage.dm counts them.
CREW = ((28, 25), (28, 39))


def half_width(y, wide, nose):
    if y < CAR_SHOULDER:
        t = (CAR_SHOULDER - y) / nose
        return wide * math.sqrt(1 - t * t) if t < 1 else -1
    return wide


def lit(c, x, y, cx, cy):
    """-1 (facing the light) .. 1 for a point around a centre, in the world."""
    X, Y = c.wpt(x, y)
    CX, CY = c.wpt(cx, cy)
    dx, dy = X - CX, Y - CY
    d = math.hypot(dx, dy) or 1
    return (dx + dy) / (d * 1.4143)


def car(c):
    outer, inner = set(), set()
    for y in range(CAR_FRONT, CAR_REAR + 1):
        for x in range(30, 66):
            if abs(x - CAR_CX) <= half_width(y, 13, 12):
                outer.add((x, y))
            if abs(x - CAR_CX) <= half_width(y, 9.5, 8.5) or y > CAR_WALL_END:
                inner.add((x, y))
    inner &= outer
    wall = outer - inner
    cy = (CAR_SHOULDER + CAR_WALL_END) / 2
    # the floor: plaited rawhide straps on the frame
    for (x, y) in inner:
        k = ((x // 2) + (y // 2)) % 2
        col = HIDE[1] if k else HIDE[2]
        n = noise(x, y, 41)
        if n > 0.9:
            col = HIDE[0]
        elif n < 0.08:
            col = mix(HIDE[2], HIDE[3], 0.5)
        c.put(x, y, col)
    # the rear sill of the floor frame
    for x in range(35, 61):
        c.put(x, CAR_REAR, OAK[2])
        c.put(x, CAR_REAR - 1, OAK[0] if x % 7 else OAK[1])
    # the wicker breastwork with its bent-wood rail on the outside
    for (x, y) in wall:
        t = lit(c, x, y, CAR_CX, cy)
        rail = any((x + dx, y + dy) not in outer for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)))
        if rail:
            col = OAK[0] if t < -0.25 else (OAK[1] if t < 0.45 else OAK[2])
        else:
            weave = (x + y) % 2
            base = WICKER[0] if t < -0.3 else (WICKER[1] if t < 0.5 else WICKER[2])
            col = base if weave else mix(base, WICKER[3], 0.38)
        c.put(x, y, col)
    # bronze caps on the rear ends of the side walls, and the front boss
    for x0 in (35, 58):
        c.rect(x0, CAR_WALL_END - 1, x0 + 2, CAR_WALL_END, BRASS[1])
        c.put(x0, CAR_WALL_END - 1, BRASS[0])
        c.put(x0 + 2, CAR_WALL_END, BRASS[2])
    c.rect(46, CAR_FRONT, 49, CAR_FRONT + 1, BRASS[1])
    c.put(46, CAR_FRONT, BRASS[0])
    c.put(49, CAR_FRONT + 1, BRASS[2])
    # the wall's shadow on the floor, away from the light
    for (x, y) in inner:
        X, Y = c.wpt(x, y)
        for k, a in ((1, 80), (2, 45)):
            src = None
            for (wx, wy) in ((x - k, y - k), (x + k, y - k), (x - k, y + k), (x + k, y + k)):
                WX, WY = c.wpt(wx, wy)
                if (WX, WY) == (X - k, Y - k):
                    src = (wx, wy)
            if src in wall:
                c.put(x, y, (0, 0, 0), a)
                break


def pole(c):
    """The draught pole from the car to the front edge, and the yoke bar."""
    c.bands(47, 0, 48, CAR_FRONT - 1, [OAK[0], OAK[2]], along=True)
    for y in (14, 31):
        c.rect(47, y, 48, y, IRON[1])
    c.rect(47, CAR_FRONT - 3, 48, CAR_FRONT - 1, BRASS[2])
    c.put(47, CAR_FRONT - 3, BRASS[0])
    # the yoke: a bar across the pole, its ends swept back over the withers
    c.bands(31, 3, 64, 4, [OAK[0], OAK[2]], along=False)
    for x0, x1 in ((30, 31), (64, 65)):
        c.rect(x0, 4, x1, 6, OAK[1])
    c.put(30, 7, OAK[2])
    c.put(65, 7, OAK[2])
    for x in (34, 61):
        c.rect(x, 3, x + 1, 4, BRASS[1])
        c.put(x, 3, BRASS[0])
    c.rect(46, 2, 49, 5, BRASS[2])
    c.rect(47, 3, 48, 4, BRASS[0])
    # the bow case slung on the right of the car
    c.rect(63, 55, 64, 68, HIDE[1])
    c.rect(63, 55, 63, 68, HIDE[0])
    c.rect(63, 55, 64, 56, BRASS[1])
    c.rect(63, 62, 64, 62, HIDE[3])
    for x, y in ((63, 69), (64, 70), (63, 71)):
        c.put(x, y, (214, 208, 196))


def axle(c):
    c.bands(29, AXLE_Y, 66, AXLE_Y + 2, [OAK[0], OAK[1], OAK[2]], along=False)


def outline(c, col=OUT):
    edge = set()
    for (X, Y) in c.px:
        for p in ((X + 1, Y), (X - 1, Y), (X, Y + 1), (X, Y - 1)):
            if p not in c.px:
                edge.add(p)
    for X, Y in edge:
        c.wput(X, Y, col)


def wheel(c, cx):
    """A six-spoked wheel canted outward: felloe, spokes, nave and linchpin."""
    cy = AXLE_Y + 1
    body = set()
    for y in range(cy - 15, cy + 16):
        for x in range(cx - 7, cx + 8):
            if ((x - cx) / 6.45) ** 2 + ((y - cy) / 14.45) ** 2 <= 1:
                body.add((x, y))
    near = ((1, 0), (-1, 0), (0, 1), (0, -1))
    rim = {p for p in body if any((p[0] + dx, p[1] + dy) not in body for dx, dy in near)}
    felloe = {p for p in body - rim if any((p[0] + dx, p[1] + dy) in rim
                                           for dx in (-1, 0, 1) for dy in (-1, 0, 1))}
    for p in body:
        c.clear(p[0], p[1], p[0], p[1])
    for p in body - rim - felloe:
        c.put(p[0], p[1], (20, 16, 12), 110)
    for dx, dy in ((0, -13), (0, 13), (-4, -7), (4, -7), (-4, 7), (4, 7)):
        c.line(cx, cy, cx + dx, cy + dy, OAK[1])
    for dy in (-12, -9, 9, 12):
        c.put(cx, cy + dy, OAK[0])
    for p in felloe:
        t = lit(c, p[0], p[1], cx, cy)
        c.put(p[0], p[1], OAK[0] if t < -0.2 else (OAK[1] if t < 0.5 else OAK[2]))
    for p in rim:
        c.put(p[0], p[1], OUT)
    # the nave and its bronze linchpin
    c.rect(cx - 1, cy - 2, cx + 1, cy + 2, OUT)
    c.rect(cx - 1, cy - 1, cx + 1, cy + 1, BRASS[2])
    c.put(cx, cy, BRASS[0])
    c.put(cx, cy - 1, BRASS[1])


def ground_shadow(c):
    solid = [p for p, v in c.px.items() if v[3] == 255]
    for (X, Y) in solid:
        for k, a in ((1, 70), (2, 50)):
            if (X + k, Y + k) not in c.px:
                c.wput(X + k, Y + k, (0, 0, 0), a)


def chariot(c):
    axle(c)
    pole(c)
    car(c)
    outline(c)
    for cx in WHEELS:
        wheel(c, cx)
    ground_shadow(c)


def chariot_states():
    return {'chariot': directions(chariot, w=96, h=96, order=HEADING)}


def write_preview(path, states):
    fittings = fitting_states()
    tiles = []
    for crewed in (False, True):
        for i, facing in enumerate('SNEW'):
            im = scene(states, fittings, 'chariot', facing, riders=False)
            pad = 96
            h = 96 if facing in 'NS' else 64
            if crewed:
                for along, across in CREW:
                    p = local_point(facing, along, across)
                    fig = figure(facing)
                    im.alpha_composite(fig, (int(pad + p[0] - 16), int(pad + h - (p[1] - 16) - 32)))
            tiles.append(im)
    w = max(t.width for t in tiles)
    h = max(t.height for t in tiles)
    im = Image.new('RGBA', (w * 4, h * 2), (96, 120, 84, 255))
    for i, t in enumerate(tiles):
        im.paste(t, (i % 4 * w + (w - t.width) // 2, i // 4 * h + (h - t.height) // 2))
    im.resize((im.width * 2, im.height * 2), Image.NEAREST).save(path)


def main(argv):
    states = chariot_states()
    if '--check' in argv:
        ok = SHEET.exists()
        if ok:
            ok = Image.open(SHEET).convert('RGBA').tobytes() == sheet_image(states, size=SIZE, cols=COLS).tobytes()
            ok = ok and list(read_dmi(SHEET)) == list(states)
        print('chariot sheet matches' if ok else 'chariot sheet is out of date')
        return 0 if ok else 1
    write_dmi(SHEET, states, size=SIZE, cols=COLS)
    print('wrote %s (%d state, 4 directions)' % (SHEET.relative_to(ROOT), len(states)))
    if '--preview' in argv:
        write_preview(Path(argv[argv.index('--preview') + 1]), states)
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
