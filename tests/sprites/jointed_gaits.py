"""Walk and run for the horses, foals and camels, drawn on jointed legs.

The other animals step by shifting the rows of their legs, which leaves a big,
long-legged animal with rubber legs. Here the legs are taken off the standing
sprite and drawn again for every frame: a forearm and cannon that bend at the
knee, a gaskin and cannon that bend at the hock, a pastern and a hoof that
folds back when it leaves the ground. The colours are read from the standing
sprite, so every coat keeps its own. The trunk never moves.

Lengths and places are in pixels of the standing sprite heading east.
"""
from math import cos, hypot, pi, radians, sin

FINE = 3     # samples along each side of a pixel

# What a foot does in one round, which starts when it is set down:
# share of the round, pixels ahead of its standing place, pixels off the ground, how far it is folded back in degrees.
WALK_FORE = [(0, 9, 0, 0), (0.6, -8, 0, 10), (0.68, -8.5, 2.5, 40), (0.78, -3, 5, 60), (0.88, 5, 4, 30), (0.95, 9, 1.5, -4)]
WALK_HIND = [(0, 9.5, 0, 0), (0.6, -7, 0, 10), (0.68, -7, 2, 35), (0.78, -1, 3.5, 40), (0.88, 6, 3, 15), (0.95, 10, 1.2, -4)]
RUN_FORE = [(0, 11, 0, 0), (0.28, -10, 0, 15), (0.38, -12, 4.5, 70), (0.52, -6, 8, 90), (0.68, 3, 7.5, 70), (0.82, 11, 4.5, 25), (0.92, 14, 2, -5)]
RUN_HIND = [(0, 12, 0, 0), (0.28, -8, 0, 20), (0.38, -10, 3.5, 60), (0.52, -6, 7, 65), (0.68, 3, 7, 40), (0.82, 12, 4, 10), (0.92, 15, 1.5, -5)]
# When each foot is set down.
WALK_ORDER = {('hind', 'near'): 0, ('fore', 'near'): 0.25, ('hind', 'far'): 0.5, ('fore', 'far'): 0.75}
RUN_ORDER = {('hind', 'far'): 0, ('hind', 'near'): 0.12, ('fore', 'far'): 0.36, ('fore', 'near'): 0.5}

# A camel moves both legs of a side together.
PACE_ORDER = {('hind', 'near'): 0, ('fore', 'near'): 0.08, ('hind', 'far'): 0.5, ('fore', 'far'): 0.58}

HORSE = dict(
    # Colours by a pixel of the standing sprite that shows them.
    # scale: the size of hoof and stride beside a horse's; stride when that differs.
    colours=dict(light=(13, 40), body=(20, 38), shade=(20, 40), edge=(24, 41),
                 sock=(10, 52), sock_light=(11, 57), sock_shade=(15, 52), sock_dark=(16, 52), sock_edge=(9, 52),
                 hoof=(12, 62), hoof_light=(12, 61)),
    cell=64, ground=64, scale=1,
    cut=42,                                     # the trunk is above this row
    corner={(11, 40), (11, 41), (12, 41), (13, 41)},     # what a leg swung ahead leaves of the haunch
    # top and foot: where a standing leg starts and stands. far: how much further ahead the leg on the far side is.
    # give: how far the top goes along with the foot. fold: how straight it stands, and how much it folds when lifted.
    # widths: half the width at the top, above and below the joint, above and at the fetlock. sock: where the dark part starts.
    fore=dict(top=(39.5, 38), foot=39.5, far=3, upper=12, lower=9.5, give=0.36, bend=1, fold=(1.004, 0.7),
              widths=(3.9, 2.4, 2.2, 1.65, 2.0), sock=0.82),
    hind=dict(top=(16.5, 38), foot=13, far=3.5, upper=13, lower=10, give=0.36, bend=-1, fold=(1.06, 0.6),
              widths=(5.6, 2.6, 2.4, 1.75, 2.1), sock=0.88),
    neck=((41, 1), (48, 2)), neck_low=34,       # columns that nod, and by how much
    tail=(8, 29, 24),                           # it is left of this column and below this row, and so long
    # From the front and behind: end, side, first and last column, first and last row of each leg, the hindmost first.
    front=[('hind', 'near', 18, 21, 49, 60), ('hind', 'far', 37, 40, 49, 60),
           ('fore', 'near', 22, 27, 50, 63), ('fore', 'far', 31, 36, 50, 63)],
    back=[('hind', 'near', 20, 25, 53, 63), ('hind', 'far', 33, 38, 53, 63)],
    back_tail=(28, 31, 55),
)
FOAL = dict(
    colours=dict(light=(20, 50), body=(21, 50), shade=(22, 50), edge=(18, 50),
                 sock=(19, 58), sock_light=(19, 59), sock_shade=(22, 58), sock_dark=(21, 58), sock_edge=(18, 58),
                 hoof=(20, 62), hoof_light=(21, 62)),
    cell=64, ground=64, scale=0.7, cut=50, corner={(18, 49), (19, 49)},
    fore=dict(top=(35, 47), foot=34.5, far=2, upper=7.6, lower=6.6, give=0.36, bend=1, fold=(1.004, 0.7),
              widths=(2.9, 1.9, 1.8, 1.45, 1.6), sock=0.8),
    hind=dict(top=(21, 47), foot=19, far=2.5, upper=8.6, lower=6.8, give=0.36, bend=-1, fold=(1.06, 0.6),
              widths=(3.9, 2.0, 1.9, 1.45, 1.6), sock=0.85),
    neck=((34, 1), (40, 2)), neck_low=42, tail=(16, 41, 11),
    front=[('hind', 'near', 22, 23, 55, 61), ('hind', 'far', 35, 36, 55, 61),
           ('fore', 'near', 24, 27, 55, 63), ('fore', 'far', 31, 34, 55, 63)],
    back=[('hind', 'near', 24, 26, 56, 63), ('hind', 'far', 32, 34, 56, 63)],
    back_tail=None,
)
CAMEL = dict(
    # A third number makes the colour darker.
    colours=dict(light=(11, 47), body=(11, 47), shade=(10, 47), edge=(9, 47),
                 sock=(11, 47), sock_light=(11, 47), sock_shade=(10, 47, 0.88), sock_dark=(10, 47, 0.8), sock_edge=(9, 47),
                 far=(10, 47, 0.88), hoof=(12, 61), hoof_light=(12, 61)),
    cell=64, ground=64, scale=0.95, stride=0.8, cut=44, corner=set(), pace=True,
    fore=dict(top=(37.5, 41), foot=37.5, far=3, upper=9.5, lower=9, give=0.36, bend=1, fold=(1.004, 0.7),
              widths=(3.4, 2.3, 2.3, 1.75, 2.1), sock=0.9),
    hind=dict(top=(12.5, 40), foot=11, far=3, upper=11.5, lower=9.5, give=0.36, bend=-1, fold=(1.04, 0.6),
              widths=(5, 2.4, 2.3, 1.8, 2.1), sock=0.9),
    neck=((44, 1), (50, 2)), neck_low=30, tail=(7, 39, 15),
    front=[('fore', 'near', 18, 23, 52, 63), ('fore', 'far', 33, 38, 52, 63)],
    back=[('hind', 'near', 18, 23, 52, 63), ('hind', 'far', 33, 38, 52, 63)],
    back_tail=None,
)


def at(keys, phase):
    """The keys' values at a share of the round, eased between them once the foot is up."""
    phase %= 1
    ring = keys + [(1 + keys[0][0], *keys[0][1:])]
    i = max(k for k in range(len(keys)) if ring[k][0] <= phase)
    a, b = ring[i], ring[i + 1]
    t = (phase - a[0]) / (b[0] - a[0])
    if i == 0:
        return [p + (q - p) * t for p, q in zip(a[1:], b[1:])]
    before, after = ring[i - 1], ring[i + 2] if i + 2 < len(ring) else (1 + keys[1][0], *keys[1][1:])
    out = []
    for n in (1, 2, 3):
        into = (b[n] - before[n]) / (b[0] - before[0]) * (b[0] - a[0])
        away = (after[n] - a[n]) / (after[0] - a[0]) * (b[0] - a[0])
        out.append((2 * t**3 - 3 * t**2 + 1) * a[n] + (t**3 - 2 * t**2 + t) * into + (3 * t**2 - 2 * t**3) * b[n] + (t**3 - t**2) * away)
    return out


def joint(top, end, upper, lower, bend):
    """Where the leg bends between two points. bend: 1 pushes the joint ahead, -1 back."""
    dx, dy = end[0] - top[0], end[1] - top[1]
    far = max(0.01, hypot(dx, dy))
    if far > (upper + lower) * 0.995:
        # A little further than it reaches: straight, and stretched.
        t = upper / (upper + lower)
        return top[0] + dx * t, top[1] + dy * t
    along = (upper**2 - lower**2 + far**2) / (2 * far)
    out = max(0, upper**2 - along**2) ** 0.5 * bend
    return top[0] + dx * along / far + dy / far * out, top[1] + dy * along / far - dx / far * out


def bone(a, b, wa, wb):
    """A tapering piece of leg: tells how far across it a point lies (-1 the back edge to 1 the front) and how far down, or None."""
    dx, dy = b[0] - a[0], b[1] - a[1]
    size = max(0.01, hypot(dx, dy))

    def inside(x, y):
        t = ((x - a[0]) * dx + (y - a[1]) * dy) / size**2
        held = min(1, max(0, t))
        wide = wa + (wb - wa) * held
        if hypot(x - a[0] - dx * held, y - a[1] - dy * held) > wide:
            return None
        return ((x - a[0]) * dy - (y - a[1]) * dx) / size / wide, held
    return inside


def polygon(points):
    def inside(x, y):
        odd = False
        for (ax, ay), (bx, by) in zip(points, points[1:] + points[:1]):
            if (ay > y) != (by > y) and x < (bx - ax) * (y - ay) / (by - ay) + ax:
                odd = not odd
        return (0, 0) if odd else None
    return inside


def paint(parts, around, cell):
    """The pixels at least half covered by the parts, each with the part on top and where in it the pixel lies. around: the joints."""
    out = {}
    xs, ys = [int(x) for x, _ in around], [int(y) for _, y in around]
    for y in range(max(0, min(ys) - 8), min(cell, max(ys) + 9)):
        for x in range(max(0, min(xs) - 8), min(cell, max(xs) + 9)):
            hits, middle = {}, None
            for sy in range(FINE):
                for sx in range(FINE):
                    for n in range(len(parts) - 1, -1, -1):
                        if parts[n][1](x + (sx + 0.5) / FINE, y + (sy + 0.5) / FINE):
                            hits[n] = hits.get(n, 0) + 1
                            break
            if sum(hits.values()) * 2 >= FINE**2:
                n = max(hits, key=hits.get)
                middle = parts[n][1](x + 0.5, y + 0.5) or (0, 0.5)
                out[x, y] = (parts[n][0], *middle)
    return out


DRAWN = {}     # legs by plan and place in the round: coats of one animal share them


def leg(plan, end, side, phase, keys):
    """One leg at a share of its round, as {pixel: name of colour}."""
    name = id(plan), id(keys), end, side, round(phase % 1, 6)
    if name not in DRAWN:
        DRAWN[name] = draw_leg(plan, end, side, phase, keys)
    return DRAWN[name]


def draw_leg(plan, end, side, phase, keys):
    part, s = plan[end], plan['scale']
    ahead, up, fold = at(keys, phase)
    ahead, up = ahead * plan.get('stride', s), up * s
    beside = part['far'] if side == 'far' else 0
    turn = radians(fold)

    def turned(x, y):
        return x * s * cos(turn) - y * s * sin(turn), x * s * sin(turn) + y * s * cos(turn)

    # The hoof, seen from the fetlock.
    hoof = [turned(*p) for p in ((-0.6, 3), (2.9, 2.6), (4.6, 5.6), (-0.4, 5.6))]
    toe = max(y for _, y in hoof)
    fetlock = (part['foot'] + beside + ahead, plan['ground'] - up - toe)
    top = (part['top'][0] + beside + ahead * part['give'], part['top'][1])
    upper, lower = part['upper'], part['lower']
    # A leg that carries the horse is nearly straight, and folds the more the higher the foot is.
    straight, more = part['fold']
    far = hypot(fetlock[0] - top[0], fetlock[1] - top[1])
    short = min(1, (far * straight + up * more) / (upper + lower))
    upper, lower = upper * short, lower * short
    bend = joint(top, fetlock, upper, lower, part['bend'])
    a, b, c, d, e = part['widths']
    px, py = turned(1.2, 3.2)
    shapes = [
        ('upper', bone(top, bend, a, b)),
        ('lower', bone(bend, fetlock, c, d)),
        ('lower', bone(bend, bend, c, c)),
        ('lower', bone(fetlock, (fetlock[0] + px, fetlock[1] + py), e, d)),
        ('hoof', polygon([(fetlock[0] + x, fetlock[1] + y) for x, y in hoof])),
    ]
    drawn = paint(shapes, (top, bend, fetlock), plan['cell'])
    out = {}
    for (x, y), (name, across, down) in drawn.items():
        near = side == 'near'
        rim = any(p not in drawn for p in ((x - 1, y), (x + 1, y), (x, y + 1)))
        if name == 'hoof':
            colour = 'hoof_light' if near and (x, y - 1) in drawn and drawn[x, y - 1][0] != 'hoof' and not rim else 'hoof'
        elif name == 'upper' and down < part['sock']:
            colour = 'edge' if rim else ('light' if across < -0.45 else 'body' if across < 0.35 else 'shade') if near else 'far' if 'far' in plan['colours'] else 'shade'
        elif rim:
            colour = 'sock_edge'
        elif near:
            colour = 'sock_light' if across < 0 and name == 'upper' else 'sock'
        else:
            colour = 'sock_shade' if across < 0 else 'sock_dark'
        out[x, y] = colour
    return out


def order_of(plan, run):
    return (PACE_ORDER if plan.get('pace') else RUN_ORDER) if run else WALK_ORDER


def beside(plan, dx):
    """The plan of the same animal standing dx pixels further ahead."""
    moved = dict(plan)
    moved['colours'] = {name: (p[0] + dx, *p[1:]) for name, p in plan['colours'].items()}
    moved['corner'] = {(x + dx, y) for x, y in plan['corner']}
    for end in ('fore', 'hind'):
        part = plan[end]
        moved[end] = dict(part, top=(part['top'][0] + dx, part['top'][1]), foot=part['foot'] + dx)
    moved['neck'] = tuple((x + dx, amount) for x, amount in plan['neck'])
    moved['tail'] = (plan['tail'][0] + dx, *plan['tail'][1:])
    return moved


def shown(cell, p):
    c = cell[p[0], p[1]]
    return (*(int(v * p[2]) for v in c[:3]), c[3]) if len(p) > 2 else c


def side_view(cell, plan, run, frames):
    """The frames heading east."""
    colours = {name: shown(cell, p) for name, p in plan['colours'].items()}
    order = order_of(plan, run)
    fore, hind = (RUN_FORE, RUN_HIND) if run else (WALK_FORE, WALK_HIND)
    rx, ry, long = plan['tail']
    tail = {p: c for p, c in cell.items() if p[0] < rx and p[1] >= ry}
    trunk = {p: c for p, c in cell.items() if p[1] < plan['cut'] and p not in tail and p not in plan['corner']}
    out = []
    for i in range(frames):
        t = i / frames
        frame = {}
        for end, keys in (('fore', fore), ('hind', hind)):
            for p, name in leg(plan, end, 'far', t - order[end, 'far'], keys).items():
                frame[p] = colours[name]
        for (x, y), c in tail.items():
            low = (y - ry) / long
            sway = sin(2 * pi * (t - low * 0.45)) * low * (1.6 if run else 1.3)
            frame[x + round(sway), y] = c
        nod = sin(2 * pi * (t * (1 if run else 2) + 0.1))
        for (x, y), c in trunk.items():
            down = 0
            if y < plan['neck_low']:
                for start, amount in plan['neck']:
                    if x >= start and nod * 1.4 > amount - 1 + 0.3:
                        down = amount
            frame[x, y + down] = c
        near = {}
        for end, keys in (('hind', hind), ('fore', fore)):
            near.update(leg(plan, end, 'near', t - order[end, 'near'], keys))
        for (x, y), name in near.items():
            if (x, y) in trunk and (y < plan['cut'] - 2 or name == 'edge'):
                continue     # the top of the leg is the trunk's own drawing
            frame[x, y] = colours[name]
        for (x, y), c in trunk.items():
            if y < plan['cut'] - 8 or frame[x, y] != c:
                continue
            if (x, y + 1) not in frame or (x - 1, y) not in frame and y > plan['cut'] - 5:
                frame[x, y] = colours['edge']
            elif c == colours['edge']:
                # No outline is left where the leg now goes on past it.
                beside = [near[q] for q in ((x - 1, y), (x + 1, y)) if q in near and q not in trunk]
                if beside and all(q in near or q in trunk for q in ((x - 1, y), (x + 1, y), (x, y + 1))):
                    frame[x, y] = colours['body']
        out.append(frame)
    return out


def end_view(cell, plan, back, run, frames):
    """The frames seen from the front or from behind: a foot set ahead is nearer to us, a lifted one comes up under the body."""
    order = order_of(plan, run)
    keys = dict(fore=RUN_FORE, hind=RUN_HIND) if run else dict(fore=WALK_FORE, hind=WALK_HIND)
    legs = plan['back' if back else 'front']
    parts = [{(x, y): c for (x, y), c in cell.items() if x0 <= x <= x1 and y0 <= y <= y1} for _, _, x0, x1, y0, y1 in legs]
    moving = set().union(*parts)
    out = []
    for i in range(frames):
        t = i / frames
        frame = {}
        for (end, side, x0, x1, y0, y1), part in zip(legs, parts):
            ahead, up, _ = at(keys[end], t - order[end, side])
            reach = ahead / 11 * (-1 if back else 1)
            short = min(y1 - y0 - 3, round(max(0, up) * plan['scale'] + (1 - max(-1, min(1, reach))) * 1.3 * plan['scale']))
            rows = y1 - y0 + 1 - short
            for y in range(rows):
                # Hoof and fetlock keep their shape, the rows that go missing come from above them.
                source = y1 - (rows - 1 - y) if rows - y <= 4 else y0 + round(y * (y1 - y0 - 4) / max(1, rows - 5))
                for x in range(x0, x1 + 1):
                    if (x, source) in part:
                        frame[x, y0 + y] = part[x, source]
        frame.update({p: c for p, c in cell.items() if p not in moving})
        if back and plan['back_tail']:
            x0, x1, y0 = plan['back_tail']
            sway = round(sin(2 * pi * t) * 1.2)
            hair = {p: c for p, c in cell.items() if x0 <= p[0] <= x1 and p[1] >= y0}
            for p in hair:
                frame.pop(p, None)
            frame.update({(x + sway, y): c for (x, y), c in hair.items()})
        out.append(frame)
    return out


def views(cells, plan, run, frames):
    """[view][frame] for south, north, east and west; a view that is empty stays so."""
    w = plan['cell']
    south = end_view(cells[0], plan, False, run, frames)
    north = end_view(cells[1], plan, True, run, frames)
    if not cells[2]:
        return [south, north, [{}] * frames, [{}] * frames]
    east = side_view(cells[2], plan, run, frames)
    return [south, north, east, [{(w - 1 - x, y): c for (x, y), c in f.items()} for f in east]]
