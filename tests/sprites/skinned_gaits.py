"""Walk and run for animals whose legs keep their own drawing, moved on joints.

Fur, spots and shading would be lost if these legs were drawn anew like a
horse's (jointed_gaits.py). Instead each leg is cut out of the standing sprite in
three pieces, above the knee or hock, below it, and the foot, and the pieces are
turned at the joints. The leg on the far side is a darker copy.

A plan gives the places in the standing sprite heading east: what is above row
cut is the trunk, which stays level. Each leg is top, joint and ankle, half its
width at those three, and how far its foot reaches behind and ahead of the ankle.
"""
from math import cos, hypot, pi, radians, sin

from jointed_gaits import RUN_FORE, RUN_HIND, RUN_ORDER, WALK_FORE, WALK_HIND, WALK_ORDER, at, joint

FINE = 3
FAR = 0.7        # brightness of the far side's legs
SOLID = 200      # fainter pixels are the shadow on the ground, or a soft edge
HORSE_LEG = 25   # the steps in jointed_gaits.py are those of a leg this long
TROT_ORDER = {('hind', 'near'): 0, ('fore', 'far'): 0.04, ('hind', 'far'): 0.5, ('fore', 'near'): 0.54}


def animal(cut, fore, hind, ground=32, **more):
    """A plan, see above. fore is None for an animal on two legs. The rest of what it can say:
    ground   the row below the feet
    far      how far ahead the far side's legs stand
    rest     how far ahead of the standing foot the middle of a step is, for the fore and the hind leg
    skin     the lowest row whose colours belong on a leg, for legs coloured unlike the trunk
    keep     boxes (x0, y0, x1, y1) below the cut that stay with the trunk: udder, beard, harness
    trim     how many pixels to round off the rump above the hind legs, where a thick thigh leaves a corner
    fringe   (x0, x1, first, last, height): the hair hanging below the cut in x0..x1, laid along first..last
    tail     (last column, first row, length) of a tail that sways
    neck     (first column, row below) of the head that nods
    shadow   the faint pixels are a shadow on the ground
    fast     'trot', or 'amble' for a quick walk; the others gallop
    give     how much of a step the shoulder and hip go along with
    hock     1 for hind legs that bend forward at the knee, like an elephant's or an ape's
    stride, lift, fold, dark   shares of the usual step, lift, folding of the foot, and light on the far legs
    """
    return dict(cut=cut, ground=ground, fore=fore, hind=hind, **more)


def beside(plan, dx):
    """The plan of the same animal standing dx pixels further ahead."""
    if not dx:
        return plan
    moved = dict(plan)
    for end in ('fore', 'hind'):
        moved[end] = plan[end] and tuple((p[0] + dx, p[1]) for p in plan[end][:3]) + plan[end][3:]
    if 'keep' in plan:
        moved['keep'] = [(a + dx, b, c + dx, d) for a, b, c, d in plan['keep']]
    if 'fringe' in plan:
        moved['fringe'] = tuple(x + dx for x in plan['fringe'][:4]) + plan['fringe'][4:]
    for name in ('tail', 'neck'):
        if name in plan:
            moved[name] = (plan[name][0] + dx, *plan[name][1:])
    return moved


HOOVES = (0.6, 0.6)
CATTLE = animal(
    25, ((19.5, 21), (18.5, 26), (18.5, 29.4), (2.4, 1.7, 1.7), (1.6, 3)),
    ((8, 21), (7.7, 26), (7.7, 29.4), (2.6, 1.7, 1.7), (1.1, 3)),
    far=3, fast='trot', tail=(3, 13, 11), neck=(23, 22), keep=[(9, 24, 12, 26)])
PLOUGH_CATTLE = dict(CATTLE, tail=(-1, 0, 1), keep=[(0, 12, 5, 32), (9, 24, 12, 26)])
CALF = animal(
    28, ((18.6, 24), (18, 28.6), (18, 30.4), (1.8, 1.3, 1.3), (1.2, 1.8)),
    ((13, 24), (12.4, 28.6), (12.6, 30.4), (1.9, 1.3, 1.3), (1.1, 1.8)),
    far=2.2, fast='trot', tail=(9, 22, 6), neck=(19, 26), keep=[(13, 28, 14, 28)])
GOAT_RAM = animal(
    26, ((17.8, 23), (18.3, 28), (18.5, 30.4), (1.7, 0.9, 0.6), HOOVES),
    ((9, 23), (8.7, 28), (7.5, 30.4), (2, 0.9, 0.6), HOOVES), far=2, neck=(22, 21))
GOAT_EWE = dict(GOAT_RAM, keep=[(10, 25, 13, 26)])
GOAT_KID = animal(
    28, ((18, 25), (18.4, 29), (18.5, 30.4), (1.5, 0.8, 0.6), HOOVES),
    ((12, 25), (11.5, 28.7), (10.5, 30.4), (1.8, 0.9, 0.6), HOOVES), far=2, neck=(20, 25))
DEER = animal(
    22, ((19, 20), (18.6, 26), (18.5, 29.8), (1.4, 0.9, 0.6), HOOVES),
    ((6.5, 20), (4.7, 26), (4.5, 29.8), (2.4, 0.9, 0.6), HOOVES), far=2.5, skin=23, give=0.15, neck=(21, 15))
REINDEER_COW = dict(DEER, cut=20, skin=21)
FAWN = animal(
    25, ((18, 23), (18.3, 27.5), (18.5, 30), (1.4, 0.9, 0.6), HOOVES),
    ((9.7, 23), (8.7, 27.3), (8.5, 30), (2.2, 0.9, 0.6), HOOVES), far=2.5, skin=26, give=0.15, neck=(19, 20))
DIKDIK = animal(
    25, ((16, 22), (16.3, 27), (16.5, 29.8), (1.4, 0.9, 0.6), HOOVES),
    ((9.7, 22), (8.7, 26.8), (8.5, 29.8), (2.2, 0.9, 0.6), HOOVES), far=2.5, skin=25, give=0.15, neck=(17, 19))
DIKDIK_MALE = dict(DIKDIK, cut=26, skin=26)
DIKDIK_FAWN = animal(
    27, ((16, 24), (16.3, 28), (16.5, 30), (1.4, 0.9, 0.6), HOOVES),
    ((9.7, 24), (8.7, 28), (8.5, 30), (2.2, 0.9, 0.6), HOOVES), far=2.5, skin=27, give=0.15, neck=(17, 21))
ELK = animal(
    22, ((20.2, 19), (20, 26), (20, 28.8), (2.2, 1.2, 1.1), (1.2, 1.2)),
    ((7.5, 19), (5.2, 25.5), (6, 28.8), (2.8, 1.2, 1.1), (1.2, 1.2)), far=2.5, neck=(21, 15))
WOLF = animal(
    20, ((19.5, 17), (19.4, 22), (20.2, 26.4), (2.4, 1.7, 1.6), (1.7, 1.7)),
    ((6.8, 17), (5.6, 22.5), (6.3, 26.4), (2.9, 1.8, 1.6), (1.7, 1.8)),
    ground=29, far=2.5, tail=(2, 16, 9), shadow=True)
SAMOYED = dict(WOLF, cut=21, dark=0.8)
WOLF_CUB = animal(
    23, ((19.5, 20), (18.9, 24.5), (19.6, 27), (1.8, 1.4, 1.1), (1.1, 1.1)),
    ((9.5, 20), (8.9, 25), (9.7, 27), (2, 1.4, 1.1), (1.1, 1.1)), ground=29, far=2, tail=(6, 21, 5))
BULL_TERRIER = animal(
    27, ((20.5, 23), (20.2, 28), (20.4, 29.8), (2.4, 1.7, 1.6), (1.5, 3)),
    ((7.3, 23), (6.8, 28), (7.2, 29.8), (3, 1.6, 1.5), (1.3, 2.7)), far=3)
BISON = animal(
    54, ((34.5, 49), (32.8, 57), (35.5, 59.8), (4.6, 2.4, 2.4), (3.8, 3.8)),
    ((13, 49), (11.5, 56.5), (13, 59.8), (4.6, 2.4, 2.4), (3, 3.6)),
    ground=63, far=6, lift=0.55, fold=0.45, trim=3, keep=[(46, 53, 57, 58)])
BISON_CALF = animal(
    58, ((37, 53), (36.5, 59), (38, 61), (4, 2.3, 2.2), (2.8, 3.4)),
    ((16, 53), (15.5, 59), (17, 61), (4, 2.3, 2.2), (2.8, 3.4)),
    ground=64, far=5, lift=0.55, fold=0.45, trim=3, keep=[(48, 57, 53, 58)])
BUFFALO = animal(
    53, ((35, 47), (33.3, 56.5), (34.5, 60), (4.6, 2.8, 2.6), (2.5, 3.6)),
    ((12, 47), (10.3, 56.5), (11.6, 60), (5, 2.9, 2.6), (2.7, 3.6)),
    ground=64, far=7, rest=(2, 1), lift=0.6, fold=0.45, trim=3, keep=[(45, 50, 62, 59)])
BEAR = animal(
    56, ((32.8, 49), (32.4, 57), (32.6, 61), (3.4, 2.6, 2.6), (2.7, 2.4)),
    ((7.5, 49), (4, 58), (2.8, 61), (5, 3, 2.6), (2.9, 4)),
    ground=64, far=3.5, rest=(0, 5), stride=0.8, fold=0.7)
POLAR_BEAR = dict(BEAR, cut=55)
BEAR_CUB = animal(
    59, ((23, 52), (22.6, 59), (22.6, 61.4), (3.2, 2.7, 2.6), (2.7, 2.4)),
    ((6.8, 52), (4, 59), (2.8, 61.4), (4.6, 2.9, 2.6), (2.9, 3.6)),
    ground=64, far=3.5, rest=(0, 4.5), stride=0.8, fold=0.7)
BIG_CAT = animal(
    23, ((38.3, 18), (39.8, 26), (42.7, 29.6), (3.4, 2.3, 1.9), (1.7, 2.8)),
    ((22, 18), (21, 26), (22, 29.6), (3.6, 2.3, 1.8), (1.4, 2.6)), far=2.5, rest=(-2.5, 0), fold=0.75)
SHADED_CAT = dict(BIG_CAT, shadow=True, dark=0.65)
SABERTOOTH_CAT = dict(BIG_CAT, cut=25)
SABERTOOTH = animal(
    57, ((38.3, 50), (39.8, 58), (42.7, 61.6), (3.4, 2.3, 1.9), (1.7, 2.8)),
    ((21.5, 50), (21, 58), (22, 61.6), (3.6, 2.3, 1.8), (1.4, 2.6)), ground=64, far=2.5, rest=(-2.5, 0), fold=0.75)
MAMMOTH = animal(
    108, ((87, 80), (87.5, 112), (89, 132), (8, 5.5, 5.2), (5.4, 8)),
    ((37, 80), (42, 112), (42.5, 132), (9, 6, 5.8), (6.2, 8.4)),
    ground=142, far=-15, hock=1, fold=0.35, lift=0.7, stride=0.7, dark=0.75, fast='amble',
    keep=[(100, 100, 192, 142), (0, 100, 13, 109)], fringe=(48, 62, 15, 91, 7))
PIG = animal(
    26, ((19.6, 22), (19.7, 27.5), (20.2, 30), (2, 1.5, 1.4), (1.3, 1.7)),
    ((6.5, 22), (4.9, 27.6), (5.8, 30), (2.8, 1.5, 1.4), (1, 2)), far=2.5, neck=(23, 23), keep=[(10, 26, 17, 26)])
PIGLET = animal(
    27, ((18.6, 24), (18.5, 28), (19.2, 30.2), (1.8, 1.3, 1.2), (1.1, 1)),
    ((8, 24), (7, 28.3), (8.2, 30.3), (2.2, 1.3, 1.2), (1, 1.5)), far=2, keep=[(12, 27, 16, 27)])
BOAR = animal(
    26, ((18.3, 22), (17.3, 27.5), (18.3, 30.2), (2.2, 1.4, 1.2), (1.2, 1.3)),
    ((4, 22), (2.9, 27.2), (4, 30.2), (2.5, 1.7, 1.3), (1, 1.6)), far=2.5)
WILD_BOAR = animal(
    25, ((19, 21), (18.8, 26), (19.5, 28.3), (2.4, 1.7, 1.5), (1.6, 1.6)),
    ((7.5, 21), (7.2, 26), (7.7, 28.3), (2.6, 1.6, 1.5), (1.7, 1.7)), ground=30, far=2.5)
BOAR_PIGLET = animal(
    27, ((18, 24), (17, 28), (17.8, 30.3), (1.9, 1.2, 1.1), (1, 1.2)),
    ((7, 24), (6.3, 28), (7, 30.3), (2, 1.4, 1.1), (1, 1)), far=2)
SHEEP = dict(GOAT_RAM, cut=28)
SHORN_SHEEP = dict(GOAT_RAM, cut=27)
FOX = animal(
    27, ((21.5, 23), (21.2, 28.3), (22.6, 30.3), (2.2, 1.3, 1.3), (1, 1.8)),
    ((9.5, 23), (8.3, 28.8), (8.7, 30.3), (2.7, 1.6, 1.4), (1, 1.9)), far=2.5, tail=(4, 25, 8), neck=(24, 20))
BEAGLE = animal(
    29, ((16.7, 25), (16.7, 28.8), (16.9, 30.3), (2, 1.1, 1.1), (1, 2.1)),
    ((6.8, 26), (5.6, 28.8), (5, 30.3), (1.8, 1.2, 1.1), (1, 2)), far=3, stride=0.75, lift=0.8, fold=0.6)
CORGI = animal(
    30, ((17.7, 27), (17.6, 29.4), (17.6, 30.4), (1.5, 1, 1), (0.7, 2.4)),
    ((5, 27), (4.9, 29.4), (4.9, 30.4), (1.5, 1, 1), (0.9, 2.1)), far=3, lift=0.8, fold=0.5)
PUG = animal(
    28, ((16, 25), (16, 29), (16, 30.4), (1.6, 1.3, 1.1), (1.1, 1.9)),
    ((8, 25), (7.4, 29), (7.2, 30.4), (2.2, 1.4, 1.1), (1.2, 1.8)), far=3)
CAT = animal(
    27, ((18.8, 24), (18.9, 28.5), (19.8, 30.3), (2, 1.3, 1.2), (1.2, 1.7)),
    ((8.6, 24), (8.8, 28.5), (9.7, 30.3), (2.4, 1.3, 1.2), (1.2, 1.7)), far=2)
KITTEN = animal(
    28, ((19, 25), (19.2, 28.8), (19.9, 30.4), (1.7, 1.1, 1.1), (1, 1.6)),
    ((10.5, 25), (10.2, 28.8), (10.9, 30.4), (1.9, 1.1, 1.1), (1, 1.6)), far=2)
RACCOON = animal(
    27, ((19.6, 24), (20, 28.5), (21.2, 30.3), (2, 1.4, 1.2), (1, 1.3)),
    ((11.6, 24), (12, 28.5), (13, 30.3), (2.3, 1.5, 1.2), (1.2, 1.5)), far=2)
SLOTH = animal(
    47, ((46, 38), (47.5, 50), (49.5, 58.5), (4.8, 5, 4.2), (11.5, 4.2)),
    ((23, 36), (27, 48), (25.5, 59), (9, 6, 4), (4.5, 11)),
    ground=64, far=6, hock=1, stride=0.75, lift=0.6, fold=0.12, dark=0.75, fast='amble',
    keep=[(0, 47, 14, 64), (0, 47, 17, 54), (34, 47, 39, 52)])
ALLIGATOR = animal(
    28, ((41, 24), (40.8, 28.3), (41.9, 30.2), (2.4, 1.9, 1.5), (1.3, 3)),
    ((30, 24), (30, 28.3), (31, 30.2), (2.8, 2, 1.6), (1.4, 3.6)), far=2.5, stride=1.3, fast='trot',
    keep=[(0, 28, 24, 32), (33, 28, 35, 28)])
DIMETRODON = animal(
    30, ((39.5, 26), (39.2, 28.8), (39.3, 30), (2.8, 2.4, 2), (2.1, 3.4)),
    ((26.5, 26), (26, 28.8), (26.3, 30), (2.8, 2.4, 2), (1.8, 3.4)), far=3, stride=1.4, fast='trot')
GORILLA = animal(
    54, ((17, 44), (17, 53), (19, 60.3), (3.6, 3.2, 2.6), (2, 2.6)),
    ((7.5, 48), (9, 54), (6.8, 60.5), (4.4, 4.4, 2.9), (2.4, 3.2)),
    ground=64, far=4, hock=1, fold=0.4, stride=0.6, lift=0.8, trim=3, fast='trot')
APE = animal(
    52, None, ((15.5, 49), (16, 57), (15.2, 61.5), (3.2, 2.7, 2.3), (2.4, 3.8)), ground=64, far=0, hock=1, fold=0.6)

COMPSOGNATHUS = animal(
    29, None, ((16.4, 27), (16.4, 29.4), (16.4, 30.6), (1, 0.6, 0.5), (0.5, 1.6)), far=1,
    keep=[(8, 29, 14, 31), (20, 29, 21, 29)])


def two_legged(under, part, legs, ground, **more):
    """A plan for a two-legged animal whose tail hides its knees, so that only the feet and what is above them show.

    under    the row where the legs come out from under the tail, as (first column, row) from left to right
    part     what lies between the near and the far leg: (x, y, how much x grows with a row)
    legs     for 'near' and 'far': the place in the foot it stands on, and the column the middle of a step is at
    stride, lift, fold   as in animal()
    neck     as in animal()
    """
    return dict(under=under, part=part, legs=legs, ground=ground, **more)


TYRANNOSAUR = two_legged(
    ((0, 82), (30, 83), (33, 84), (38, 85), (41, 86)), (33.9, 84, 0.87), dict(near=((37, 93), 35), far=((56, 93), 42)),
    96, stride=1.05, lift=0.95, fold=0.5, neck=(60, 62))


def same_place(cell, other):
    """How far ahead of another view of it an animal stands."""
    near = min(x for x, _ in cell) - min(x for x, _ in other)
    return min(range(near - 3, near + 4), key=lambda dx: (sum((x + dx, y) not in cell for x, y in other), abs(dx - near)))


def piece(a, b, wa, wb, now_a, now_b):
    """Tells for a point of the leg as it is now which point of the standing leg it shows, or None."""
    dx, dy = now_b[0] - now_a[0], now_b[1] - now_a[1]
    size = max(0.01, hypot(dx, dy))
    ex, ey = b[0] - a[0], b[1] - a[1]
    long = max(0.01, hypot(ex, ey))

    def source(x, y):
        along = ((x - now_a[0]) * dx + (y - now_a[1]) * dy) / size
        across = ((x - now_a[0]) * dy - (y - now_a[1]) * dx) / size
        t = along / size
        held = min(1, max(0, t))
        if hypot(across, along - held * size) > wa + (wb - wa) * held:
            return None
        # Past the ends nothing is stretched.
        down = held * long + (along - held * size)
        return a[0] + (ex * down + ey * across) / long, a[1] + (ey * down - ex * across) / long
    return source


def foot_piece(ankle, reach, bottom, now, turn):
    def source(x, y):
        px, py = x - now[0], y - now[1]
        sx = px * cos(turn) + py * sin(turn)
        sy = -px * sin(turn) + py * cos(turn)
        if -reach[0] <= sx <= reach[1] and 0 <= sy <= bottom - ankle[1]:
            return ankle[0] + sx, ankle[1] + sy
        return None
    return source


def shown(cell, x, y, skin):
    """The colour of a leg at a pixel of the standing sprite."""
    c = cell.get((x, y))
    if c and y < skin:
        return next((cell[near, skin] for near in (x, x + 1, x - 1, x + 2, x - 2) if (near, skin) in cell), c)
    return c


def leg(cell, plan, end, side, phase, keys):
    """One leg at a share of its round, as {pixel: colour}."""
    top, bend, ankle, widths, reach = plan[end]
    ground = plan['ground']
    size = (ground - top[1]) / HORSE_LEG
    stride = plan.get('stride', 1) * size
    ahead, up, fold = at(keys, phase)
    ahead, up = ahead * stride, max(0, up) * plan.get('lift', 1) * size
    fold *= plan.get('fold', 1)
    beside = plan.get('far', 2) if side == 'far' else 0
    turn = radians(fold)
    low = ground - ankle[1]
    toe = max(x * sin(turn) + low * cos(turn) for x in (-reach[0], reach[1])) if fold > 0 else low
    now_ankle = ankle[0] + plan.get('rest', (0, 0))[end == 'hind'] + beside + ahead, ground - up - toe
    now_top = top[0] + beside + ahead * plan.get('give', 0.3), top[1]
    upper, lower = hypot(bend[0] - top[0], bend[1] - top[1]), hypot(ankle[0] - bend[0], ankle[1] - bend[1])
    standing = hypot(ankle[0] - top[0], ankle[1] - top[1])
    far = hypot(now_ankle[0] - now_top[0], now_ankle[1] - now_top[1])
    short = min(1, far / standing + up * 0.6 / (upper + lower))
    way = 1 if end == 'fore' else plan.get('hock', -1)
    now_bend = joint(now_top, now_ankle, upper * short, lower * short, way)
    pieces = [foot_piece(ankle, reach, ground, now_ankle, turn),
              piece(bend, ankle, widths[1], widths[2], now_bend, now_ankle),
              piece(top, bend, widths[0], widths[1], now_top, now_bend)]
    # Round each piece a circle that holds it, so that most pixels need no closer look.
    foot = hypot(max(reach), low)
    holds = [(*now_ankle, foot + 1)]
    for a, b, wide in ((now_bend, now_ankle, max(widths[1:])), (now_top, now_bend, max(widths[:2]))):
        holds.append(((a[0] + b[0]) / 2, (a[1] + b[1]) / 2, hypot(a[0] - b[0], a[1] - b[1]) / 2 + wide + 1))
    left, right = min(x - size for x, _, size in holds), max(x + size for x, _, size in holds)
    skin, dark, out = plan.get('skin', 0), plan.get('dark', FAR), {}
    for y in range(int(now_top[1] - widths[0]), ground):
        for x in range(int(left), int(right) + 1):
            close = [source for source, (hx, hy, size) in zip(pieces, holds) if hypot(x + 0.5 - hx, y + 0.5 - hy) < size]
            if not close:
                continue
            seen = {}
            for i in range(FINE * FINE):
                px, py = x + (i % FINE + 0.5) / FINE, y + (i // FINE + 0.5) / FINE
                for source in close:
                    p = source(px, py)
                    c = p and shown(cell, int(p[0] // 1), int(p[1] // 1), skin)
                    if c and c[3] >= SOLID:
                        seen[c] = seen.get(c, 0) + 1
                        break
            if sum(seen.values()) * 2 > FINE * FINE:
                c = max(seen, key=seen.get)
                out[x, y] = (*(int(v * dark) for v in c[:3]), c[3]) if side == 'far' else c
    return smooth(out) if widths[2] > 1.4 else out


def beside_it(x, y):
    return (x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)


def smooth(leg):
    """A turned leg without the lone pixels that stick out of its edge, and with the notches in it closed."""
    leg = {p: c for p, c in leg.items() if sum(q in leg for q in beside_it(*p)) > 1}
    notches = {}
    for p in leg:
        for q in beside_it(*p):
            near = [leg[n] for n in beside_it(*q) if n in leg]
            if q not in leg and len(near) > 2:
                notches[q] = max(near, key=near.count)
    return {**leg, **notches}


def rounded(trunk, cut, size):
    """The trunk with the corner behind and above the hind legs taken off; its outline moves along."""
    for i in range(size):
        y = cut - 1 - i
        first = min(x for x, row in trunk if row == y)
        edge = trunk[first, y]
        for x in range(first, first + size - i):
            trunk.pop((x, y), None)
        trunk[first + size - i, y] = edge
    return trunk


def side_view(cell, plan, run, frames):
    """The frames heading east."""
    cut = plan['cut']
    run = run and plan.get('fast', 'gallop')
    ends = [end for end in ('fore', 'hind') if plan[end]]
    order = {'gallop': RUN_ORDER, 'trot': TROT_ORDER}.get(run, WALK_ORDER)
    keys = dict(fore=WALK_FORE, hind=WALK_HIND) if order is WALK_ORDER else dict(fore=RUN_FORE, hind=RUN_HIND)
    shade = {p: c for p, c in cell.items() if c[3] < SOLID and plan.get('shadow')}
    kept = lambda x, y: any(a <= x <= c and b <= y <= d for a, b, c, d in plan.get('keep', ()))
    tx, ty, long = plan.get('tail', (-1, 0, 1))
    tail = {p: c for p, c in cell.items() if p[0] <= tx and p[1] >= ty and p not in shade}
    trunk = {p: c for p, c in cell.items() if p not in tail and p not in shade and (p[1] < cut or kept(*p))}
    trunk = rounded(trunk, cut, plan.get('trim', 0))
    if 'fringe' in plan:
        x0, x1, first, last, high = plan['fringe']
        for x in range(first, last + 1):
            from_x = x0 + (x - x0) % (x1 - x0 + 1)
            trunk.update({(x, y): cell[from_x, y] for y in range(cut, cut + high) if (from_x, y) in cell})
    # The colour of the belly's edge closes the trunk where the standing legs were.
    belly = {x: c for (x, y), c in trunk.items() if y >= cut - 3 and (x, y + 1) not in cell and not kept(x, y) and c[3] >= SOLID}
    for y in {y for _, y in shade}:
        xs = [x for x, row in shade if row == y]
        colour = shade[xs[0], y]
        for x in range(min(xs), max(xs) + 1):
            if len(xs) > 2:
                shade[x, y] = colour
            else:
                shade.pop((x, y), None)
    out = []
    for i in range(frames):
        t = i / frames
        frame = dict(shade)
        for end in ends:
            frame.update(leg(cell, plan, end, 'far', t - order[end, 'far'], keys[end]))
        for (x, y), c in tail.items():
            sway = sin(2 * pi * (t - (y - ty) / long * 0.45)) * (y - ty) / long * 1.2
            frame[x + round(sway), y] = c
        nod = sin(2 * pi * (t * (1 if run == 'gallop' else 2) + 0.1)) > 0.2
        near = {}
        for end in reversed(ends):
            near.update(leg(cell, plan, end, 'near', t - order[end, 'near'], keys[end]))
        nx, ny = plan.get('neck', (999, 0))
        frame.update({(x, y + (1 if nod and x >= nx and y < ny else 0)): c for (x, y), c in trunk.items()})
        frame.update({p: c for p, c in near.items() if p[1] >= cut - 1 or p not in trunk})
        if belly:
            for (x, y) in trunk:
                if y == cut - 1 and (x, y + 1) in cell and not {(x, y), (x, y + 1)} & near.keys() and (x, y + 1) not in trunk:
                    frame[x, y] = belly[min(belly, key=lambda b: abs(b - x))]
        out.append(frame)
    return out


def two_legged_view(cell, plan, run, frames):
    """The frames heading east of a two-legged animal whose tail hides its knees."""
    under = lambda x: [row for first, row in plan['under'] if first <= max(0, x)][-1]
    px, py, slope = plan['part']
    legs, trunk = dict(near={}, far={}), {}
    for (x, y), c in cell.items():
        if y < under(x):
            trunk[x, y] = c
        else:
            legs['far' if x > px + (y - py) * slope else 'near'][x, y] = c
    for leg in legs.values():
        # The leg goes on up behind the tail, where a step or a lift of the foot can bring it out.
        for x in range(min(x for x, _ in leg), max(x for x, _ in leg) + 1):
            first = min((y for column, y in leg if column == x), default=0)
            if first and first <= under(x) + 1:
                leg.update({(x, y): leg[x, first + 1 if (x, first + 1) in leg else first] for y in range(first - 9, first)})
    keys = RUN_HIND if run else WALK_HIND
    nx, ny = plan['neck']
    out = []
    for i in range(frames):
        t = i / frames
        frame = {}
        for side in ('far', 'near'):
            (fx, fy), middle = plan['legs'][side]
            ahead, up, fold = at(keys, t - (0.5 if side == 'far' else 0))
            turn = radians(fold * plan['fold'])
            now = middle + ahead * plan['stride'], fy - max(0, up) * plan['lift']
            now = now[0], min(now[1], plan['ground'] - max((x - fx) * sin(turn) + (plan['ground'] - fy) * cos(turn) for x in (fx, fx + 4)))
            for x in range(int(now[0]) - 30, int(now[0]) + 30):
                # Higher up the leg would come out above the tail.
                for y in range(under(x) - 2, plan['ground']):
                    seen = {}
                    for k in range(FINE * FINE):
                        dx, dy = x + (k % FINE + 0.5) / FINE - now[0], y + (k // FINE + 0.5) / FINE - now[1]
                        c = legs[side].get((int((fx + dx * cos(turn) + dy * sin(turn)) // 1), int((fy - dx * sin(turn) + dy * cos(turn)) // 1)))
                        if c:
                            seen[c] = seen.get(c, 0) + 1
                    if sum(seen.values()) * 2 > FINE * FINE:
                        frame[x, y] = max(seen, key=seen.get)
        nod = sin(2 * pi * (t * 2 + 0.1)) > 0.2
        frame.update({(x, y + (1 if nod and x >= nx and y < ny else 0)): c for (x, y), c in trunk.items()})
        out.append(frame)
    return out


def views(cells, plan, run, frames, facing, front):
    """[view][frame]. facing: 1 for each view that shows the animal's side heading right, -1 left, 0 for the others, which front(view) draws."""
    done, out = [], []
    for d, cell in enumerate(cells):
        if not facing[d] or not cell:
            out.append(front(d))
            continue
        # Turned round it stands where the east view does, so the same picture is drawn once.
        w = max(x for x, _ in cell) + min(x for x, _ in cells[2])
        right = cell if facing[d] > 0 else {(w - x, y): c for (x, y), c in cell.items()}
        made = next((f for c, f in done if c == right), None)
        if made is None:
            if 'under' in plan:
                made = two_legged_view(right, plan, run, frames)
            else:
                made = side_view(right, beside(plan, same_place(right, cells[2])), run, frames)
            done.append((right, made))
        out.append(made if facing[d] > 0 else [{(w - x, y): c for (x, y), c in f.items()} for f in made])
    return out
