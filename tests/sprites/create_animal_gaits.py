"""Draw walk and run cycles for the animals from their own standing sprites.

Every frame is made of the pixels the animal already has. A leg is the part of
the sprite below the belly line; its rows are shifted sideways, more the lower
they are, so the hoof swings while the top of the leg stays on the body, and a
lifted leg is drawn a little shorter. The trunk stays level. Where the standing
sprite shows only one leg of a pair, the other is a darker copy behind it.
Horses, foals and camels are drawn on jointed legs instead, by jointed_gaits.py,
and most other animals keep their own legs, cut at the joints, by
skinned_gaits.py. Shifted rows are left to birds, mice, lizards and the like.
Animals without such legs hop, waddle, scuttle or wind along instead.

The game plays the cycles from code/game/mob/living/simple_animal/gaits.dm:
state "cow" walks, "cow-run" runs. Every sheet has the cell size of the sheet
its animals stand in.

    python3 tests/sprites/create_animal_gaits.py           # writes icons/mob/gaits/*.dmi
    python3 tests/sprites/create_animal_gaits.py --check   # fails if a sheet is out of date
"""
from math import cos, pi, sin
from multiprocessing import Pool
from pathlib import Path
import re
import struct
import sys
import zlib

from PIL import Image

from jointed_gaits import CAMEL, FOAL, HORSE, beside, views as jointed_views
import skinned_gaits as skin

ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / 'icons/mob'
OUT = SOURCE / 'gaits'
FRAMES = 8
SMOOTH = 12      # frames of a jointed cycle
SOUTH, NORTH, EAST, WEST = range(4)
SOLID = 200      # fainter pixels are the shadow on the ground, which stays put
STANCE = 0.6     # share of a round a foot is on the ground
FAR = 0.72       # brightness of a leg copied for the far side

# How an animal moves: kind, then settings.
#   legs    walks on the legs found below the belly; "run" is a trot, or a gallop with gallop=True
#   jointed legs drawn anew with knees and hocks, see jointed_gaits.py; it needs a plan of the animal
#   skinned the animal's own legs cut and turned at the joints, see skinned_gaits.py; it needs a plan too
#   biped   the same as legs with two legs
#   hop     the whole animal leaves the ground
#   waddle  leans from foot to foot
#   scuttle legs beside the body flicker
#   wind    a wave runs along the body
#   frames  the frames it already has
# tail: it has one that touches the ground. tail_from: the first column of a tail beside the legs, seen from the front and from behind. soft: its faint pixels are its edge, not a shadow on the ground. length: rows of leg, when the belly line cannot be found by itself. round: tenths of a second for walk and run.
BIG = (7, 4.4)
MIDDLE = (5.6, 3.6)
SMALL = (4, 2.8)
TINY = (2.8, 2)
SHEETS = {
    'animal': [
        (r'cow|bull', 'skinned', dict(round=BIG, length=9, plan=skin.CATTLE)),
        (r'(cow|bull)_plough', 'skinned', dict(round=BIG, length=9, tail=True, plan=skin.PLOUGH_CATTLE)),
        (r'calf', 'skinned', dict(round=MIDDLE, plan=skin.CALF)),
        (r'sheep_(ewe|ram)', 'skinned', dict(round=MIDDLE, plan=skin.SHEEP)),
        (r'sheep_(ewe|ram)_sheared', 'skinned', dict(round=MIDDLE, plan=skin.SHORN_SHEEP)),
        (r'(goat|sheep)_lamb', 'skinned', dict(round=SMALL, plan=skin.GOAT_KID)),
        (r'goat_ewe', 'skinned', dict(round=MIDDLE, plan=skin.GOAT_EWE)),
        (r'goat_ram', 'skinned', dict(round=MIDDLE, plan=skin.GOAT_RAM)),
        (r'pig_(gilt|boar)', 'skinned', dict(round=MIDDLE, plan=skin.PIG)),
        (r'pig_piglet', 'skinned', dict(round=SMALL, plan=skin.PIGLET)),
        (r'boar_(gilt|boar)', 'skinned', dict(round=MIDDLE, plan=skin.BOAR)),
        (r'boar_(fe)?male', 'skinned', dict(round=MIDDLE, plan=skin.WILD_BOAR)),
        (r'boar_piglet', 'skinned', dict(round=SMALL, plan=skin.BOAR_PIGLET)),
        (r'deer_[fm]|reindeer_m', 'skinned', dict(round=BIG, plan=skin.DEER)),
        (r'reindeer_f', 'skinned', dict(round=BIG, plan=skin.REINDEER_COW)),
        (r'elk_[fm]', 'skinned', dict(round=BIG, plan=skin.ELK)),
        (r'babydeer|reindeer_baby', 'skinned', dict(round=MIDDLE, plan=skin.FAWN)),
        (r'dikdik_female', 'skinned', dict(round=MIDDLE, plan=skin.DIKDIK)),
        (r'dikdik_male', 'skinned', dict(round=MIDDLE, plan=skin.DIKDIK_MALE)),
        (r'babydikdik', 'skinned', dict(round=SMALL, plan=skin.DIKDIK_FAWN)),
        (r'rabbit(white|black|grey)', 'hop', dict(round=(4.4, 3), high=(3, 5))),
        (r'mouse_(brown|gray|white|black)', 'legs', dict(round=TINY, length=2)),
        (r'possum', 'legs', dict(round=SMALL, gallop=True, tail=True)),
        (r'raccoon', 'skinned', dict(round=SMALL, plan=skin.RACCOON)),
        (r'cat[234]?', 'skinned', dict(round=SMALL, plan=skin.CAT)),
        (r'kitten', 'skinned', dict(round=SMALL, plan=skin.KITTEN)),
        (r'(arctic)?fox', 'skinned', dict(round=SMALL, plan=skin.FOX)),
        (r'corgi', 'skinned', dict(round=SMALL, plan=skin.CORGI)),
        (r'beagle', 'skinned', dict(round=SMALL, plan=skin.BEAGLE)),
        (r'pug', 'skinned', dict(round=SMALL, plan=skin.PUG)),
        (r'german_shepherd|(grey|white)wolf', 'skinned', dict(round=MIDDLE, plan=skin.WOLF)),
        (r'samoyed', 'skinned', dict(round=MIDDLE, plan=skin.SAMOYED)),
        (r'(grey|white)wolf_cub', 'skinned', dict(round=MIDDLE, plan=skin.WOLF_CUB)),
        (r'bullterrier', 'skinned', dict(round=MIDDLE, plan=skin.BULL_TERRIER)),
        (r'(brown|black|polar)bear(_cub)?', 'biped', dict(round=BIG, length=7)),
        (r'(black|grey|brown|white)(rooster|hen)|chicken_(brown|black|white)', 'biped', dict(round=SMALL)),
        (r'chick|turkey-chick', 'biped', dict(round=TINY, length=2)),
        (r'turkey-(hen|tom)|gull|goose|pelican(-filled)?|pigeon_(grey|blue)|crow', 'biped', dict(round=SMALL)),
        (r'penguin', 'waddle', dict(round=SMALL)),
        (r'frog(_poisonous)?|beelzebufo', 'hop', dict(round=(4.4, 3), high=(3, 5))),
        (r'tiktaalik|ichthyostega|lizard|ianthasaurus', 'legs', dict(round=SMALL, length=2)),
        (r'compsognathus', 'skinned', dict(round=TINY, tail_from=(19, 19), plan=skin.COMPSOGNATHUS)),
        (r'Tortoise', 'legs', dict(round=BIG)),
        (r'crab(_small)?|trilobite_living', 'scuttle', dict(round=SMALL)),
        (r'leopard_seal', 'wind', dict(round=MIDDLE)),
        (r'snake|python|cobra', 'frames', dict(round=(6, 4))),
        (r'monkey(_infant)?', 'biped', dict(round=SMALL, length=5)),
    ],
    'animal_64': [
        (r'horse[234]?', 'jointed', dict(round=(6, 5.5), plan=HORSE)),
        (r'foal[234]?', 'jointed', dict(round=(4.6, 4.2), plan=FOAL)),
        (r'camel', 'jointed', dict(round=(6.6, 5.5), plan=CAMEL)),
        (r'pack_camel', 'jointed', dict(round=(6.6, 5.5), plan=beside(CAMEL, -3))),
        (r'giantgroundsloth_living', 'skinned', dict(round=BIG, tail=True, plan=skin.SLOTH)),
        (r'buffalo', 'skinned', dict(round=BIG, plan=skin.BUFFALO)),
        (r'bisonbull|bison_cow', 'skinned', dict(round=BIG, soft=True, plan=skin.BISON)),
        (r'bison_calf', 'skinned', dict(round=BIG, soft=True, plan=skin.BISON_CALF)),
        (r'sabertooth_(white|brown)', 'skinned', dict(round=MIDDLE, plan=skin.SABERTOOTH)),
        (r'(brown|grey|black|blonde|darkbrown)bear', 'skinned', dict(round=BIG, plan=skin.BEAR)),
        (r'polarbear', 'skinned', dict(round=BIG, plan=skin.POLAR_BEAR)),
        (r'(polar|black|brown)bear_cub', 'skinned', dict(round=BIG, plan=skin.BEAR_CUB)),
    ],
    'animal_big': [
        (r'alligator', 'skinned', dict(round=BIG, tail_from=(39, 28), plan=skin.ALLIGATOR)),
        (r'dimetrodon', 'skinned', dict(round=BIG, plan=skin.DIMETRODON)),
        (r'velociraptor|pachycephalosaurus', 'biped', dict(round=MIDDLE)),
        (r'panther', 'skinned', dict(round=MIDDLE, plan=skin.BIG_CAT)),
        (r'jaguar|lion', 'skinned', dict(round=MIDDLE, plan=skin.SHADED_CAT)),
        (r'sabertoothcat_(brown|white)', 'skinned', dict(round=MIDDLE, plan=skin.SABERTOOTH_CAT)),
        (r'boa', 'wind', dict(round=MIDDLE)),
    ],
    'animal_128': [
        (r'rex', 'skinned', dict(round=BIG, plan=skin.TYRANNOSAUR)),
    ],
    'animal_192': [
        (r'mammoth', 'skinned', dict(round=(9, 6), length=26, plan=skin.MAMMOTH)),
    ],
    'animals_32x64': [
        (r'gorilla_crawling', 'skinned', dict(round=MIDDLE, length=8, plan=skin.GORILLA)),
        (r'gigantopithecus|yeti', 'skinned', dict(round=BIG, length=11, plan=skin.APE)),
    ],
    'critter': [
        (r'lizard', 'legs', dict(round=TINY, length=2)),
    ],
}


def read_sheet(path):
    """Returns cell width, cell height and state = (dirs, frames, list of cells as {(x, y): colour})."""
    sheet = Image.open(path)
    text = sheet.info['Description']
    sheet = sheet.convert('RGBA')
    w = int(re.search(r'width = (\d+)', text)[1])
    h = int(re.search(r'height = (\d+)', text)[1])
    cols, index, states = sheet.width // w, 0, {}
    for name, body in re.findall(r'state = "(.*?)"\n((?:\t.*\n)*)', text):
        dirs = int(re.search(r'dirs = (\d+)', body)[1])
        frames = int(re.search(r'frames = (\d+)', body)[1])
        cells = []
        for k in range(index, index + dirs * frames):
            left, top = k % cols * w, k // cols * h
            data = sheet.crop((left, top, left + w, top + h)).load()
            cells.append({(x, y): data[x, y] for y in range(h) for x in range(w) if data[x, y][3]})
        index += dirs * frames
        states[name] = (dirs, frames, cells)     # of two states with one name the last is the still one
    return w, h, states


def bounds(cell):
    xs = [x for x, _ in cell]
    ys = [y for _, y in cell]
    return min(xs), min(ys), max(xs), max(ys)


def solid(cell):
    return {p: c for p, c in cell.items() if c[3] >= SOLID}


def runs(cell, y, x0, x1, join=0):
    """The stretches of pixels in a row, as (first, last)."""
    out = []
    for x in range(x0, x1 + 1):
        if (x, y) in cell:
            if out and x - out[-1][1] <= 1 + join:
                out[-1][1] = x
            else:
                out.append([x, x])
    return out


def widest_gap(cell, y, x0, x1):
    line = runs(cell, y, x0, x1)
    return max([b[0] - a[1] - 1 for a, b in zip(line, line[1:])] or [0])


def same_view(a, b):
    """Whether two views have nearly the same outline."""
    pa, pb = set(a), set(b)
    if not pa or not pb:
        return False
    ax, ay, _, _ = bounds(a)
    bx, by, _, _ = bounds(b)
    pa = {(x - ax, y - ay) for x, y in pa}
    pb = {(x - bx, y - by) for x, y in pb}
    return len(pa & pb) > 0.85 * len(pa | pb)


def side_facing(cells, d):
    """1 for a view that shows the animal from its side heading right, -1 left, 0 from the front or behind."""
    if d == EAST:
        return 1
    if d == WEST:
        return -1
    if same_view(cells[d], cells[EAST]):
        return 1
    if same_view(cells[d], cells[WEST]):
        return -1
    return 0


def leg_rows(cell, biped, side):
    """How many rows of leg show below the belly."""
    x0, y0, x1, y1 = bounds(cell)
    tall = y1 - y0 + 1
    most = max(2, round(tall * 0.5))
    rows = 0
    if biped and side:
        widest = max(sum((x, y) in cell for x in range(x0, x1 + 1)) for y in range(y0, y1 + 1))
        while rows < most and sum((x, y1 - rows) in cell for x in range(x0, x1 + 1)) <= widest * 0.45:
            rows += 1
    else:
        need = max(2, (x1 - x0) // 8) if side else 1
        while rows < most and widest_gap(cell, y1 - rows, x0, x1) >= need:
            rows += 1
        if not rows and widest_gap(cell, y1 - 1, x0, x1) >= need:
            rows = 2
    return max(2, rows)


def find_legs(cell, top, side, biped, tail=False):
    """Splits what is below row top into legs, each a dict of pixels, and the rest (udder, tail). side: the way a side view heads, or 0."""
    x0, _, x1, y1 = bounds(cell)
    below = {p for p in cell if p[1] >= top}
    # Feet: the stretches in the lowest rows.
    feet = []
    for y in range(y1, max(top, y1 - 2) - 1, -1):
        for a, b in runs(cell, y, x0, x1):
            if not any(a <= f[1] + 1 and b >= f[0] - 1 for f in feet):
                feet.append([a, b])
    feet.sort()
    if tail and side:
        # A tail that drags on the ground is no leg.
        feet = [f for f in feet if (sum(f) / 2 - (x0 + x1) / 2) * side > (x0 - x1) * 0.3]
    elif tail:
        centre = sorted(x for x, _ in cell)[len(cell) // 2]
        away = sorted((abs(sum(f) / 2 - centre), sum(f) / 2 > centre, f) for f in feet if abs(sum(f) / 2 - centre) > 2)
        feet = [next(f for _, right, f in away if right == half) for half in {right for _, right, _ in away}]
        feet.sort()
    legs = [{(x, y1) for x in range(a, b + 1) if (x, y1) in cell} for a, b in feet]
    spans = [list(f) for f in feet]
    for y in range(y1, top - 1, -1):
        found = [[] for _ in feet]
        for a, b in runs(cell, y, x0, x1):
            # A leg goes on up through what it touches, so a tail hanging beside it stays out.
            over = [i for i, s in enumerate(spans) if a <= s[1] + 1 and b >= s[0] - 1]
            if len(over) > 1 and b - a + 1 >= 2 * len(over) and b - a <= 3 * len(over) + sum(spans[i][1] - spans[i][0] for i in over):
                # Legs that touch higher up share the width between them.
                for x in range(a, b + 1):
                    found[over[(x - a) * len(over) // (b - a + 1)]].append(x)
                continue
            for x in range(a, b + 1) if over else ():
                found[min(over, key=lambda i: max(spans[i][0] - x, x - spans[i][1], 0) + abs(sum(spans[i]) / 2 - x) * 0.01)].append(x)
        for i, xs in enumerate(found):
            if xs:
                legs[i] |= {(x, y) for x in xs}
                spans[i] = [min(xs), max(xs)]
    legs = [leg for leg in legs if leg and max(p[1] for p in leg) - min(p[1] for p in leg) + 1 >= (y1 - top + 1) * 0.5]
    if side and not biped:
        legs = [half for leg in legs for half in parted(leg)]
    taken = set().union(*legs) if legs else set()
    return [{p: cell[p] for p in leg} for leg in legs], {p: cell[p] for p in below - taken}


def parted(leg):
    """Two legs drawn side by side with their hooves touching, taken apart along the gap between them."""
    gaps = {}
    for y in {y for _, y in leg}:
        xs = [x for x, row in leg if row == y]
        line = runs(leg, y, min(xs), max(xs))
        if len(line) == 2 and all(b - a >= 1 for a, b in line):
            gaps[y] = (line[0][1] + line[1][0]) / 2
    if len(gaps) < 3:
        return [leg]
    halves = [set(), set()]
    for x, y in leg:
        nearest = min(gaps, key=lambda row: abs(row - y))
        halves[x > gaps[nearest]].add((x, y))
    return halves


def middle(leg):
    xs = [x for x, _ in leg]
    return sum(xs) / len(xs)


def light(leg):
    return sum(sum(c[:3]) for c in leg.values()) / len(leg)


def darker(leg):
    return {p: (int(c[0] * FAR), int(c[1] * FAR), int(c[2] * FAR), c[3]) for p, c in leg.items()}


def merge(legs):
    out = {}
    for leg in legs:
        out.update(leg)
    return out


def side_legs(cell, top, biped, heading, tail):
    """Returns [(pixels, near?, 'fore' or 'hind')] and the pixels below the belly that are no leg."""
    legs, rest = find_legs(cell, top, heading, biped, tail)
    if not legs:
        return [], rest
    x0, _, x1, _ = bounds(cell)
    centre = (x0 + x1) / 2
    ends = {'hind': [], 'fore': []}
    for leg in legs:
        ahead = (middle(leg) - centre) * heading > 0
        ends['hind' if biped or not ahead else 'fore'].append(leg)
    out = []
    for end, found in ends.items():
        if not found:
            continue
        if len(found) > 2:
            # Toes or claws apart: the outer two stand for the pair.
            half = len(found) // 2
            found = [merge(found[:half]), merge(found[half:])]
        if len(found) == 1:
            out += [(darker(found[0]), False, end), (found[0], True, end)]
        else:
            found.sort(key=light)
            out += [(found[0], False, end), (found[1], True, end)]
    return out, rest


def front_legs(cell, top, tail, beside_tail=False):
    """Returns [(pixels, 'left' or 'right')] and the rest, for a view from the front or behind."""
    legs, rest = find_legs(cell, top, 0, True, tail)
    x0, _, x1, _ = bounds(cell)
    centre = (x0 + x1) / 2
    left = merge([leg for leg in legs if middle(leg) < centre])
    right = merge([leg for leg in legs if middle(leg) >= centre])
    if not (left or right) or not (left and right or beside_tail):
        whole = merge(legs)
        left = {p: c for p, c in whole.items() if p[0] <= centre}
        right = {p: c for p, c in whole.items() if p[0] > centre}
    return [(leg, name) for leg, name in ((left, 'left'), (right, 'right')) if leg], rest


def foot_at(phase, reach, lift):
    """Where a foot is, ahead and up, at a share of its round. It is set down at 0."""
    phase %= 1
    if phase < STANCE:
        return reach * (1 - 2 * phase / STANCE), 0
    t = (phase - STANCE) / (1 - STANCE)
    return -reach * cos(pi * t), lift * sin(pi * t)


def bent(leg, ahead, up, knee):
    """The leg with its foot moved ahead pixels and up pixels, and its middle pushed knee pixels."""
    top = min(y for _, y in leg)
    length = max(y for _, y in leg) - top + 1
    short = max(1, length - round(up))
    rows = {}
    for (x, y), c in leg.items():
        rows.setdefault(y - top, []).append((x, c))
    out, above = {}, None
    for y in range(short):
        # The foot keeps its shape; the rows that go missing are taken from higher up.
        from_row = length - 1 - (short - 1 - y) if short - y <= 2 else round(y * (length - 1) / max(1, short - 1))
        row = rows.get(from_row)
        if not row:
            continue
        t = (y + 1) / short
        shift = round(ahead * t + knee * sin(pi * t))
        first, last = min(row)[0] + shift, max(row)[0] + shift
        if above:
            # A thin leg would come apart where one row lies more than a pixel beside the next.
            shift -= max(0, first - above[1] - 1) - max(0, above[0] - 1 - last)
        above = min(row)[0] + shift, max(row)[0] + shift
        for x, c in row:
            out[x + shift, top + y] = c
    return out


# The share of a round each foot is behind the near hind one: a walk sets them down one at a time.
WALK = {('hind', True): 0, ('fore', True): 0.25, ('hind', False): 0.5, ('fore', False): 0.75}
TROT = {('hind', True): 0, ('fore', True): 0.5, ('hind', False): 0.5, ('fore', False): 0}
GALLOP = {('hind', True): 0, ('hind', False): 0.12, ('fore', True): 0.5, ('fore', False): 0.62}


def shadow(cell):
    """The shadow on the ground, closed where the standing feet cover it."""
    out = {p: c for p, c in cell.items() if c[3] < SOLID}
    for y in {y for _, y in out}:
        xs = [x for x, row in out if row == y]
        if len(xs) > 2:
            for x in range(min(xs), max(xs) + 1):
                out.setdefault((x, y), out[xs[0], y])
    return out


def walk_cycle(cells, d, look, run, biped, legs_from=None, count=FRAMES):
    """The frames of an animal on legs. legs_from: the whole animal, for a picture of only a part of it."""
    soft = look.get('soft')
    whole = (legs_from or cells)[d] if soft else solid((legs_from or cells)[d])
    cell = cells[d]
    if not cell:
        return [{} for _ in range(count)]
    heading = side_facing(legs_from or cells, d)
    rows = look.get('length') or leg_rows(whole, biped, heading != 0)
    top = bounds(whole)[3] - rows + 1
    order = (GALLOP if look.get('gallop') else TROT) if run else WALK
    share = 0.6 if run else 0.38
    out = []
    if heading:
        legs, rest = side_legs(whole, top, biped, heading, look.get('tail'))
        reach = max(1, min(rows * share, (bounds(whole)[2] - bounds(whole)[0]) * (0.25 if biped else 0.14)))
        lift = max(1, rows * (0.34 if run else 0.2))
    else:
        end = look.get('tail_from', (999, 999))[d == NORTH]
        legs, rest = front_legs({p: c for p, c in whole.items() if p[0] < end}, top, look.get('tail'), end < 999)
        lift = max(1, min(rows - 1, rows * (0.4 if run else 0.25)))
    moving = set().union(*[set(leg[0]) for leg in legs]) if legs else set()
    # The top of each leg also stays on the body, so no gap opens where two legs part.
    still = {p: c for p, c in cell.items() if p not in moving or p[1] < top + rows * 0.18}
    for i in range(count):
        frame = {} if soft else shadow(cell)
        behind, before = {}, {}
        for leg in legs:
            pixels = {p: c for p, c in leg[0].items() if p in cell}
            if not pixels:
                continue
            if heading:
                ahead, up = foot_at(i / count + 1 - order[leg[2], leg[1]], reach, lift)
                knee = up * (0.5 if leg[2] == 'fore' else 0.3)
                (before if leg[1] else behind).update(bent(pixels, ahead * heading, up, knee * heading))
            else:
                up = max(0, sin(2 * pi * (i / count + (0 if leg[1] == 'left' else 0.5)))) * lift
                before.update(bent(pixels, 0, up, 0))
        frame.update(behind)
        frame.update({p: c for p, c in still.items() if soft or c[3] >= SOLID})
        frame.update(before)
        out.append(frame)
    return out


def hop_cycle(cells, d, look, run):
    """Crouch, spring, float and land; the feet trail on the way up and reach on the way down."""
    cell = solid(cells[d])
    y0, y1 = bounds(cell)[1], bounds(cell)[3]
    heading = side_facing(cells, d)
    high = min(look['high'][run], y0)
    out = []
    for i in range(FRAMES):
        t = (i - 1) / (FRAMES - 2)
        up = high * sin(pi * t) if 0 < t < 1 else 0
        frame = {}
        for (x, y), c in cell.items():
            shift = 0
            if heading and up:
                foot = max(0, y - (y1 - 3)) / 3
                shift = round(-2 * cos(pi * t) * foot) * heading
            frame[x + shift, y - round(up)] = c
        if i == 0 and y1 - y0 > 5:
            # Down on its haunches: one row less in the middle.
            mid = (y0 + y1) // 2
            frame = {(x, y + (1 if y < mid else 0)): c for (x, y), c in cell.items() if y != mid}
        out.append(frame)
    return out


def waddle_cycle(cells, d, look, run):
    """Leans from foot to foot, the other foot off the ground."""
    cell = solid(cells[d])
    x0, y0, x1, y1 = bounds(cell)
    centre = (x0 + x1) / 2
    heading = side_facing(cells, d)
    out = []
    for i in range(FRAMES):
        lean = sin(2 * pi * i / FRAMES) * (2 if run else 1.5)
        frame = {}
        for (x, y), c in sorted(cell.items(), key=lambda e: e[0][1]):
            if y >= y1 - 1:
                step = lean if x <= centre else -lean
                if heading:
                    frame[x + round(step * 0.7), y] = c
                else:
                    frame[x, y - (1 if step > 0.8 and y == y1 else 0)] = c
            else:
                frame[x + round(lean * (y1 - 1 - y) / (y1 - y0)), y] = c
        out.append(frame)
    return out


def scuttle_cycle(cells, d, look, run):
    """The legs beside a crab's shell go up and down in turn; shell and claws stay."""
    cell = solid(cells[d])
    x0, y0, x1, y1 = bounds(cell)
    cx, cy = (x0 + x1) / 2, (y0 + y1) / 2
    w, h = (x1 - x0) / 2, (y1 - y0) / 2
    across = d in (SOUTH, NORTH)
    out = []
    for i in range(FRAMES):
        frame, moved = {}, {}
        for (x, y), c in cell.items():
            if across:
                leg = abs(x - cx) > w * 0.66 and (y - cy) * (-1 if d == SOUTH else 1) > -h * 0.15
                along, side = y, x > cx
            else:
                leg = abs(y - cy) > h * 0.66 and (x - cx) * (1 if d == WEST else -1) > -w * 0.15
                along, side = x, y > cy
            if not leg:
                frame[x, y] = c
                continue
            step = round(sin(2 * pi * (i / FRAMES + (along // 2 % 2) * 0.5 + side * 0.25)) * (1.3 if run else 1))
            moved[(x, y + step) if across else (x + step, y)] = c
        moved.update(frame)
        out.append(moved)
    return out


def wind_cycle(cells, d, look, run):
    """A wave one pixel high runs from nose to tail."""
    cell = solid(cells[d])
    x0, y0, x1, y1 = bounds(cell)
    heading = side_facing(cells, d)
    out = []
    for i in range(FRAMES):
        frame = {}
        for (x, y), c in cell.items():
            if heading:
                wave = sin(2 * pi * (i / FRAMES + (x - x0) * heading / (x1 - x0 + 1) * 1.5))
                up = 1 if wave > 0.3 else 0
                frame[x, y - up] = c
                if up and y == y1:
                    frame[x, y] = c
            else:
                wave = sin(2 * pi * (i / FRAMES + (y - y0) / (y1 - y0 + 1)))
                frame[x + round(wave * 0.9), y] = c
        out.append(frame)
    return out


def cycle(states, name, kind, look, run):
    """All four views of a cycle, as [frame][view]."""
    dirs, frames, cells = states[name]
    if kind == 'frames':
        return [cells[f * 4:f * 4 + 4] for f in range(frames)]
    if kind == 'jointed':
        views = jointed_views(cells, look['plan'], run, SMOOTH)
        return [[views[d][f] for d in range(4)] for f in range(SMOOTH)]
    if kind == 'skinned':
        views = skin.views(cells, look['plan'], run, SMOOTH, [side_facing(cells, d) for d in range(4)],
                           lambda d: walk_cycle(cells, d, look, run, False, count=SMOOTH))
        return [[views[d][f] for d in range(4)] for f in range(SMOOTH)]
    if kind in ('legs', 'biped'):
        views = [walk_cycle(cells, d, look, run, kind == 'biped') for d in range(4)]
    else:
        draw = {'hop': hop_cycle, 'waddle': waddle_cycle, 'scuttle': scuttle_cycle, 'wind': wind_cycle}[kind]
        views = [draw(cells, d, look, run) for d in range(4)]
    return [[views[d][f] for d in range(4)] for f in range(FRAMES)]


def moving_states(states, rules):
    """Every state of a sheet that has a cycle, with its rule."""
    for name, (dirs, _, _) in states.items():
        for pattern, kind, look in rules:
            if dirs == 4 and re.fullmatch(pattern, name):
                yield name, kind, look
                break


def build(sheet_name):
    w, h, states = read_sheet(SOURCE / f'{sheet_name}.dmi')
    if sheet_name == 'animal':
        states.update(moving_snakes(SOURCE / 'animal.dmi'))
    cells, text = [], f'# BEGIN DMI\nversion = 4.0\n\twidth = {w}\n\theight = {h}\n'
    for name, kind, look in moving_states(states, SHEETS[sheet_name]):
        for run in (False, True):
            made = [(name, cycle(states, name, kind, look, run))]
            rider = f'{name}_riding'
            if rider in states:
                # What of a mount is drawn over its rider's legs steps with the mount.
                part = states[rider][2]
                if kind == 'jointed':
                    made.append((rider, cycle(states, rider, kind, look, run)))
                else:
                    views = [walk_cycle(part, d, look, run, False, states[name][2]) for d in range(4)]
                    made.append((rider, [[views[d][f] for d in range(4)] for f in range(FRAMES)]))
            for state, frames in made:
                delay = round(look['round'][run] / len(frames), 3)
                text += f'state = "{state}{"-run" if run else ""}"\n\tdirs = 4\n\tframes = {len(frames)}\n\tdelay = {",".join([str(delay)] * len(frames))}\n'
                cells += [cell for frame in frames for cell in frame]
    text += '# END DMI\n'
    cols = max(1, int(len(cells) ** 0.5 * h / w) or 1)
    sheet = Image.new('RGBA', (cols * w, -(-len(cells) // cols) * h))
    data = sheet.load()
    for i, cell in enumerate(cells):
        left, top = i % cols * w, i // cols * h
        for (x, y), c in cell.items():
            if 0 <= x < w and 0 <= y < h:
                data[left + x, top + y] = c
    return sheet, text


def moving_snakes(path):
    """The snakes' winding frames, which the sheet keeps as movement states of the same name as the still one."""
    sheet = Image.open(path)
    text = sheet.info['Description']
    sheet = sheet.convert('RGBA')
    cols, index, found = sheet.width // 32, 0, {}
    for name, body in re.findall(r'state = "(.*?)"\n((?:\t.*\n)*)', text):
        dirs = int(re.search(r'dirs = (\d+)', body)[1])
        frames = int(re.search(r'frames = (\d+)', body)[1])
        if 'movement' in body:
            cells = []
            for k in range(index, index + dirs * frames):
                left, top = k % cols * 32, k // cols * 32
                data = sheet.crop((left, top, left + 32, top + 32)).load()
                cells.append({(x, y): data[x, y] for y in range(32) for x in range(32) if data[x, y][3]})
            found[name] = (dirs, frames, cells)
        index += dirs * frames
    return found


def save(sheet, text, path):
    """Writes a DMI. Its rows are left unfiltered, which packs flat pixel art a third smaller than Pillow does."""
    def chunk(name, data):
        return struct.pack('>I', len(data)) + name + data + struct.pack('>I', zlib.crc32(name + data))
    raw, row = sheet.tobytes(), sheet.width * 4
    pixels = b''.join(b'\0' + raw[y * row:(y + 1) * row] for y in range(sheet.height))
    path.write_bytes(b'\x89PNG\r\n\x1a\n' + chunk(b'IHDR', struct.pack('>IIBBBBB', *sheet.size, 8, 6, 0, 0, 0))
                     + chunk(b'zTXt', b'Description\0\0' + zlib.compress(text.encode(), 9))
                     + chunk(b'IDAT', zlib.compress(pixels, 9)) + chunk(b'IEND', b''))


def main():
    stale = []
    OUT.mkdir(exist_ok=True)
    with Pool() as pool:
        built = pool.map(build, SHEETS, chunksize=1)
    for name, (sheet, text) in zip(SHEETS, built):
        path = OUT / f'{name}.dmi'
        if '--check' in sys.argv:
            old = Image.open(path) if path.exists() else None
            if not old or old.info.get('Description') != text or old.convert('RGBA').tobytes() != sheet.tobytes():
                stale.append(path.name)
            continue
        save(sheet, text, path)
        print(path.relative_to(ROOT), sheet.size, text.count('state ='), 'states')
    if stale:
        sys.exit(f'Out of date, run {Path(__file__).name}: {", ".join(stale)}')


if __name__ == '__main__':
    main()
