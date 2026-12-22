"""Relief backend: a land drawn the way land forms, at any size.

The port and oceanic backends draw one fixed layout (one lake, one confluence,
oval islands) whatever the map's size. This backend builds the land from its
relief instead. Every feature is a share of the land's own area, and the
land's `character` decides which features there are:

- the coast is a warped noise field against the open-sea sides, or islands
  each grown from several overlapping lobes, cut at the level that gives the
  requested share of sea; fjords are walked inland from the coast, a delta
  pushes a fan of land out to sea;
- mountains are warped ridge lines with ragged edges, crossed by passes. A
  volcano is a cone with a breached crater, a plateau stands behind a scarp
  with ramps up it;
- every tile drains to the sea along a priority flood of that relief, hollows
  that fill become lakes, and the streams that gather the most land are rivers,
  with tributaries joining them and lakes spilling into them;
- the sea floor has shallows, reefs and one natural harbour with deep water up
  to the beach and a clear way in for a ship;
- climate bands follow a smooth moisture field, and woods are whole forests
  with glades in them, thick along rivers and absent from high ground.

Only integers and the four float operations are used (no trigonometry, no
powers), standard library only, so a configuration gives the same land on
every machine. Output is typed IR (civ13-geography-ir/4) and a `sketch` of
what the IR has no words for (lava ground, the harbour); nothing here reads a
map or launches the game.
"""
from collections import deque
from copy import deepcopy
import heapq
import json
from math import isqrt

from .configuration import seed_manifest, validate_config
from .land_noise import HEADINGS, Fields, mix as _mix
from .surface_generator import Rejection, ground
from .validator import LAND_VERSION, canonical_hash, stable_u64, validate

ALGORITHM_VERSION = "relief-offline/2.0.0"
CONTENT_VERSION = "abstract-survival-catalog/1"
PROFILE_VERSION = "SURFACE-relief/2"
CHAIN = ["LUSH", "TEMPERATE", "STEPPE", "ARID", "DESERT"]
BAND_MOISTURE = {"LUSH": 75, "TEMPERATE": 55, "STEPPE": 40, "ARID": 25, "DESERT": 15}
MIN_ISLET = 20          # smaller scraps of land sink
MIN_LAKE = 16           # smaller hollows are levelled, not flooded
MIN_STREAM = 14         # shorter spring streams are dropped
MIN_RANGE = 12          # smaller mountain scraps become hills
MAX_RIVERS = 2000
SEA, LAKE, RIVER, SWAMP, PLAIN, HILL, MOUNTAIN, BEACH = range(8)
DEEP_MARGIN = 14        # open water at a sea edge stays this deep in, for ships to arrive on
HARBOUR_ROOM = 4
MIN_VALLEY = 40                      # a smaller hollow among the rocks may stay shut        # clear water a ship needs on every side of her


def _generate(config):
    problems = validate_config(config)
    if problems:
        raise Rejection("CONFIG_REJECTED", json.dumps(problems, sort_keys=True))
    layout = config["relief_layout"]
    w, h = config["dimensions"]["width"], config["dimensions"]["height"]
    n = w * h
    small = min(w, h)
    cfg_hash = canonical_hash(config)
    seed = config["seed"]

    def draw(stage, x=0, y=0, slot=0):
        return stable_u64(seed, ALGORITHM_VERSION, CONTENT_VERSION, PROFILE_VERSION + ":" + cfg_hash, stage, "SURFACE", x, y, slot)

    def choose(stage, bounds, slot=0):
        span = bounds[1] - bounds[0] + 1
        limit = 2 ** 64 - (2 ** 64 % span)
        for retry in range(32):
            value = draw(stage + "-choice", slot=slot * 32 + retry)
            if value < limit:
                return bounds[0] + value % span
        raise Rejection("RANDOM_REJECTION_BOUND", "integer sampling exhausted 32 draws")

    field = Fields(w, h, draw)
    warped = field.warped

    def disc(i, r2):
        """Cells of the map whose squared distance from cell i is at most r2."""
        x, y = i % w, i // w
        r = isqrt(int(r2))
        for yy in range(max(0, y - r), min(h, y + r + 1)):
            for xx in range(max(0, x - r), min(w, x + r + 1)):
                if (xx - x) * (xx - x) + (yy - y) * (yy - y) <= r2:
                    yield yy * w + xx

    def wander(stage, k, start, heading, steps, turn=3):
        """A winding walk from start (x, y) along HEADINGS[heading]: a list of (x, y) floats, a tile apart."""
        x, y = start
        lean, out = 0, [(x, y)]
        for step in range(steps):
            if step % 5 == 0:
                lean = max(-turn, min(turn, lean + draw(stage, k, step) % 3 - 1))
            dx, dy = HEADINGS[(heading + lean) % 16]
            x, y = x + dx, y + dy
            out.append((x, y))
        return out

    def near(i):
        x = i % w
        if x:
            yield i - 1
        if x < w - 1:
            yield i + 1
        if i >= w:
            yield i - w
        if i < n - w:
            yield i + w

    def spread(sources, passable, limit=None):
        """Steps from the nearest source through passable cells; -1 if unreached."""
        dist = [-1] * n
        queue = deque()
        for i in sources:
            if dist[i] < 0:
                dist[i] = 0
                queue.append(i)
        while queue:
            i = queue.popleft()
            d = dist[i] + 1
            if limit is not None and d > limit:
                continue
            for q in near(i):
                if dist[q] < 0 and passable[q]:
                    dist[q] = d
                    queue.append(q)
        return dist

    def components(mask):
        """Label 4-connected groups of set cells: (labels from 1, sizes)."""
        label = [0] * n
        sizes = [0]
        for start in range(n):
            if not mask[start] or label[start]:
                continue
            k = len(sizes)
            label[start] = k
            todo = [start]
            count = 0
            while todo:
                i = todo.pop()
                count += 1
                for q in near(i):
                    if mask[q] and not label[q]:
                        label[q] = k
                        todo.append(q)
            sizes.append(count)
        return label, sizes

    # --- 1. Land and sea -------------------------------------------------
    form = layout["form"]
    character = layout["character"]
    rough = layout["coast_roughness"]
    sea_share = choose("sea-coverage", layout["sea_pct"])
    forced_sea = set()         # inlets cut into the land whatever the noise says
    inlets = []                # their middle lines, mouth first
    fan = None                 # a delta's head (x, y)
    cone = None                # a volcano's (x, y, radius)
    inward = {"S": 4, "N": 12, "W": 0, "E": 8}
    if form == "MAINLAND":
        sides = set(layout["sea_sides"])
        fall = max(12, small * 34 // 100)
        big = w + h
        reach = {side: (lambda x, y, side=side: {"W": x, "E": w - 1 - x, "S": y, "N": h - 1 - y}[side]) for side in sides}
        broad = warped("coast-broad", max(14, small * 30 // 100))
        fine = warped("coast-fine", max(8, small // 14))
        column = [min(x if "W" in sides else big, w - 1 - x if "E" in sides else big) for x in range(w)]
        margin = max(6, min(DEEP_MARGIN, small // 12))
        weight, detail = (0.30, 0.55, 0.65)[rough - 1], (0.08, 0.15, 0.24)[rough - 1]
        value = []
        for y in range(h):
            row = min(y if "S" in sides else big, h - 1 - y if "N" in sides else big)
            base = y * w
            value.extend([-9.0 if (d := min(c, row)) < 4 else
                          min(d, fall) / fall + broad[base + x] * weight + fine[base + x] * detail
                          - (max(0, margin - d) / margin * 1.6)
                          for x, c in enumerate(column)])
        del broad, fine
        island_count = 1
    else:
        sides = {"N", "S", "E", "W"}
        island_count = choose("island-count", layout["islands"])
        margin = max(5, small // 16)
        # Sizes fall away from the first island: one to live on, others to sail to.
        room = (w * h * (100 - sea_share) / 100) * 0.42
        sizes = [1.0]
        for k in range(1, island_count):
            sizes.append((25 + draw("island-size", k) % 56) / 100 if character != "VOLCANO" else (12 + draw("island-size", k) % 14) / 100)
        total = sum(sizes)
        dome = [-3.0] * n          # how far inside an island a cell is
        rival = [-3.0] * n         # and how far inside the next one: a sound runs between two
        placed = []
        for k, size in enumerate(sizes):
            radius = max(6, min(isqrt(int(room * size / total)), small // 2 - margin - 4))
            best = None
            for trial in range(24):
                edge_x, edge_y = min(w // 2 - 1, margin + radius * 11 // 10), min(h // 2 - 1, margin + radius * 11 // 10)
                x = edge_x + draw("island-x", k, trial) % max(1, w - 2 * edge_x)
                y = edge_y + draw("island-y", k, trial) % max(1, h - 2 * edge_y)
                gap = min((isqrt((x - a) ** 2 + (y - b) ** 2) - radius - r for a, b, r in placed), default=0)
                # Close neighbours read as one group: past a sound's width, nearer is better.
                worth = gap if gap < 14 else 40 - min(gap, 40) // 4
                if best is None or worth > best[0]:
                    best = (worth, x, y)
            _, x, y = best
            placed.append((x, y, radius))
            lobes = [(x, y, radius * 0.86)]
            heading = draw("island-heading", k) % 16
            for j in range(2 + draw("island-lobes", k) % 3 if character != "VOLCANO" or k else 5):
                turn = heading + j * 5 + draw("lobe-turn", k, j) % 4 if character != "VOLCANO" or k else heading + j * 3 + j // 3
                far = radius * (70 + draw("lobe-far", k, j) % 45) / 100
                dx, dy = HEADINGS[turn % 16]
                lobes.append((x + dx * far, y + dy * far, radius * (38 + draw("lobe-size", k, j) % 30) / 100))
            if character == "VOLCANO" and not k:
                cone = (x, y, radius)
            own = {}
            for ox, oy, r in lobes:
                r2 = r * r
                x0, x1 = max(0, int(ox - 2 * r)), min(w, int(ox + 2 * r) + 1)
                across = [(xx - ox) * (xx - ox) / r2 for xx in range(x0, x1)]
                for yy in range(max(0, int(oy - 2 * r)), min(h, int(oy + 2 * r) + 1)):
                    top = 1.0 - (yy - oy) * (yy - oy) / r2
                    base = yy * w + x0
                    for i, t in zip(range(base, base + len(across)), across):
                        if top - t > own.get(i, -3.0):
                            own[i] = top - t
            for i, v in own.items():
                if v > dome[i]:
                    dome[i], rival[i] = v, dome[i]
                elif v > rival[i]:
                    rival[i] = v
        typical = max(6, isqrt(int(room / island_count)))
        broad = warped("coast-broad", max(9, typical))
        fine = warped("coast-fine", max(6, typical // 4))
        weight, detail = (0.35, 0.60, 0.75)[rough - 1], (0.14, 0.26, 0.36)[rough - 1]
        value = []
        for y in range(h):
            edge_y = min(y, h - 1 - y)
            base = y * w
            # Open water at the very edge, and a shelf that sinks towards it so no shore is cut straight.
            value.extend([-9.0 if (d := min(x, w - 1 - x, edge_y)) < 4 else
                          dome[base + x] - max(0.0, rival[base + x] + 0.9) * 0.9 + broad[base + x] * weight + fine[base + x] * detail
                          - (max(0, 2 * margin - d) / margin * 0.8)
                          for x in range(w)])
        del dome, rival, broad, fine
    cut = sorted(value)[min(n - 1, n * sea_share // 100)]
    if character == "FJORDS" and form == "MAINLAND":
        # Drowned valleys: from the coast inland, narrowing, with a side arm now and then.
        lines = []
        for side in sorted(sides):
            length = w if side in "NS" else h
            count = max(2, length // 52)
            for k in range(count):
                at = length * (2 * k + 1) // (2 * count) + draw("fjord-at-" + side, k) % 17 - 8
                at = max(6, min(length - 7, at))
                start = {"S": (at, 0), "N": (at, h - 1), "W": (0, at), "E": (w - 1, at)}[side]
                run = small * (38 + draw("fjord-run-" + side, k) % 26) // 100
                line = wander("fjord-" + side, k, start, inward[side], run)
                lines.append((line, 6.4 if small >= 260 else 5.0 if small >= 160 else 3.4))
                if draw("fjord-arm-" + side, k) % 3:
                    at = run * (45 + draw("fjord-fork-" + side, k) % 25) // 100
                    turn = 4 if draw("fjord-hand-" + side, k) % 2 else -4
                    lines.append((wander("fjord-arm-" + side, k, line[at], (inward[side] + turn) % 16, run // 3), 3.6 if small >= 160 else 2.6))
        for line, wide in lines:
            path = []
            for step, (x, y) in enumerate(line):
                x, y = int(x), int(y)
                if not (3 <= x < w - 3 and 3 <= y < h - 3) and step > 3:
                    break
                if not (0 <= x < w and 0 <= y < h):
                    continue
                r = max(1.4, wide * (1 - 0.5 * step / len(line)))
                path.append(y * w + x)
                forced_sea.update(disc(y * w + x, r * r))
            inlets.append(path)
        for i in forced_sea:
            value[i] = -9.0
    land = bytearray(1 if v > cut else 0 for v in value)
    del value
    # Open sea is the water joined to an open-sea edge; other water is a hollow in the land.
    edge = []
    if "S" in sides:
        edge.extend(range(w))
    if "N" in sides:
        edge.extend(range(n - w, n))
    if "W" in sides:
        edge.extend(range(0, n, w))
    if "E" in sides:
        edge.extend(range(w - 1, n, w))
    water = bytearray(1 - v for v in land)
    open_sea = spread([i for i in edge if water[i]], water)
    pocket = bytearray(1 if water[i] and open_sea[i] < 0 else 0 for i in range(n))
    for i in range(n):
        if pocket[i]:
            land[i] = 1
    label, sizes = components(land)
    for i in range(n):
        if land[i] and sizes[label[i]] < MIN_ISLET:
            land[i] = 0
    land_label, land_sizes = components(land)
    land_cells = sum(land)
    if land_cells < 400:
        raise Rejection("LAND_AREA", "almost no land above the sea")
    sea_mask = bytearray(1 - v for v in land)
    coast_dist = spread([i for i in range(n) if sea_mask[i]], land)

    # --- 2. Relief --------------------------------------------------------
    ramp_reach = max(8, small // 5)
    ridge_scale = max(22, min(80, small // 4))
    rolling = warped("relief", max(16, small // 6))
    broken = warped("relief-detail", 9, 5)
    ridge = warped("ridge", ridge_scale, ridge_scale * 2 // 3)
    crag = warped("crag", max(6, ridge_scale // 4))
    ranges = warped("range-mask", max(40, min(200, small // 2)))
    gaps = warped("passes", max(18, ridge_scale * 2 // 3))
    jitter = draw("relief-jitter")
    walls = None
    if inlets:
        walls = spread([i for path in inlets for i in path], bytearray([1]) * n, 26)
    table = None
    if character == "PLATEAU":
        # The tableland: the ground well back from the coast, its rim bent by noise.
        bend = warped("rim", max(20, small // 4))
        back = sorted(coast_dist[i] + bend[i] * small * 0.15 for i in range(n) if land[i] and not pocket[i])
        rim = back[len(back) * 48 // 100]
        table = bytearray(1 if land[i] and coast_dist[i] + bend[i] * small * 0.15 > rim else 0 for i in range(n))
        inside = spread([i for i in range(n) if not table[i]], table, 5)
    score = [0.0] * n
    height = [0] * n
    for i in range(n):
        if not land[i]:
            continue
        crest = max(0.0, 1.0 - abs(ridge[i]) * 2.6)
        s = crest * crest * max(0.0, 0.62 + ranges[i]) + crag[i] * 0.16
        far = coast_dist[i]
        if walls is not None and walls[i] >= 0:
            # A fjord's walls stand straight out of the water, with a strip of shore under them.
            s = s * 0.55 + (0.62 + crag[i] * 1.1 + crest * 0.25 if 8 <= walls[i] <= 19 else 0.35 if walls[i] > 19 else 0.0)
        elif far < 5:
            s = s * far / 5
        if table is not None:
            s = s * 0.12 + (1.1 + crag[i] * 0.3 if table[i] and 1 <= inside[i] <= 3 else 0.0)
        if cone is not None:
            x, y = i % w - cone[0], i // w - cone[1]
            slope = max(0.0, 1.0 - (x * x + y * y) / (cone[2] * cone[2] * 0.6))
            s = s * 0.25 + slope * slope * 1.1 + slope * crag[i] * 0.5
            height[i] = int(slope * 420)
        if -0.045 < gaps[i] < 0.045 and s > 0:
            s *= 0.12                     # a pass: ranges are crossed, never walls from coast to coast
        score[i] = s
        height[i] += (6 + min(far, ramp_reach) * 120 // ramp_reach + int((rolling[i] + 0.8) * 65 + max(0.0, s) * 330 + (broken[i] + 0.8) * 18)
                      + (240 if table is not None and table[i] else 0) + _mix(jitter, i) % 9)
    del rolling, broken, ridge, ranges, gaps
    ranked = sorted((i for i in range(n) if land[i] and not pocket[i]), key=lambda i: (-score[i], i))
    crater = set()
    if cone is not None:
        # The crater: a ring of rock round a floor, breached on one side so it can be walked into.
        bowl = max(4, cone[2] // 8)
        ring = bowl + max(2, bowl // 2)
        out_x, out_y = HEADINGS[draw("breach") % 16]
        summit = cone[1] * w + cone[0]
        for i in disc(summit, (ring + 3) * (ring + 3)):
            if not land[i]:
                continue
            x, y = i % w - cone[0], i // w - cone[1]
            d2 = x * x + y * y
            along, across = x * out_x + y * out_y, abs(x * out_y - y * out_x)
            if d2 <= bowl * bowl:
                crater.add(i)
                score[i], height[i] = 0.0, 300
            elif along > 0 and across < 2:
                score[i], height[i] = 0.0, 296
                crater.add(i)
            elif d2 <= ring * ring:
                score[i], height[i] = 9.0, 460
        ranked.sort(key=lambda i: (-score[i], i))
    mountain_share = choose("mountain-coverage", layout["mountain_pct"])
    hill_share = choose("hill-coverage", layout["hill_pct"])
    # Passes and the open ground of a flat land stay open, whatever share is asked for.
    mountain_count = min(len(ranked) * mountain_share // 100, sum(score[i] > 0.2 for i in ranked))
    hill_count = min(len(ranked) * hill_share // 100, sum(score[i] > 0.03 for i in ranked) - mountain_count)
    kind = bytearray(PLAIN if v else SEA for v in land)
    for i in ranked[:mountain_count]:
        kind[i] = MOUNTAIN
        height[i] += 250
    for i in ranked[mountain_count:mountain_count + hill_count]:
        kind[i] = HILL
        height[i] += 60
    del ranked
    # A valley shut in by rock gets the shortest pass out to the rest of its island.
    valley, valley_sizes = components(bytearray(1 if land[i] and kind[i] != MOUNTAIN else 0 for i in range(n)))
    widest = {}
    where = [[] for _ in valley_sizes]
    for i in range(n):
        if land[i] and kind[i] != MOUNTAIN:
            where[valley[i]].append(i)
    for v in range(1, len(valley_sizes)):
        k = land_label[where[v][0]]
        if k not in widest or valley_sizes[v] > valley_sizes[widest[k]]:
            widest[k] = v
    joined = set(widest.values())
    for v in sorted(range(1, len(valley_sizes)), key=lambda v: (-valley_sizes[v], v)):
        if v in joined or valley_sizes[v] < MIN_VALLEY:
            continue
        came = {i: -1 for i in where[v]}
        front, end = list(where[v]), -1
        while front and end < 0:
            reached = []
            for i in front:
                for q in near(i):
                    if q in came or not land[q]:
                        continue
                    came[q] = i
                    if kind[q] != MOUNTAIN and valley[q] in joined:
                        end = q
                        break
                    reached.append(q)
                if end >= 0:
                    break
            front = reached
        while end >= 0:
            for q in disc(end, 2):
                if land[q] and kind[q] == MOUNTAIN:
                    kind[q] = HILL
                    height[q] -= 190
            end = came[end]
        joined.add(v)
    del where, valley
    for i in range(n):
        if pocket[i]:
            height[i] = -60
    # Hollows for lakes: one site per stretch of land, more on larger land.
    lake_rate = choose("lake-density", layout["lakes_per_100k_land"])
    bowl_max = max(5, min(16, isqrt(land_cells) // 45))
    bowls = []
    wanted_by_land = {}
    for k in range(1, len(land_sizes)):
        size = land_sizes[k]
        wanted = size * lake_rate // 100000
        if lake_rate and size >= 1500:
            wanted = max(1, wanted)
        if wanted:
            wanted_by_land[k] = wanted
    if wanted_by_land:
        salt = draw("lake-sites")
        sites = sorted((i for i in range(n) if land[i] and kind[i] != MOUNTAIN and coast_dist[i] >= 9
                        and land_label[i] in wanted_by_land and _mix(salt, i) % 23 == 0), key=lambda i: (_mix(salt, i), i))
        for i in sites:
            k = land_label[i]
            if not wanted_by_land.get(k):
                continue
            radius = 3 + _mix(salt + 1, i) % (bowl_max - 2)
            if coast_dist[i] < radius + 4 or i in crater:
                continue
            x, y = i % w, i // w
            if any(abs(x - bx) + abs(y - by) < 2 * (radius + br) + 6 for bx, by, br in bowls):
                continue
            bowls.append((x, y, radius))
            wanted_by_land[k] -= 1
    for x, y, radius in bowls:
        for yy in range(max(0, y - radius), min(h, y + radius + 1)):
            for xx in range(max(0, x - radius), min(w, x + radius + 1)):
                d2 = (xx - x) * (xx - x) + (yy - y) * (yy - y)
                if d2 <= radius * radius * (1.0 + crag[yy * w + xx]) and land[yy * w + xx] and d2 < radius * radius:
                    height[yy * w + xx] -= 70 * (radius * radius - d2) // (radius * radius) + 4

    del crag
    # A volcano's crater holds a lake as often as not.
    if crater and draw("crater-lake") % 2:
        for i in crater:
            if (i % w - cone[0]) ** 2 + (i // w - cone[1]) ** 2 <= (cone[2] // 8 - 1) ** 2:
                height[i] -= 60

    # --- 3. Drainage: every tile reaches the sea ---------------------------
    filled = [0] * n
    parent = [-2] * n          # -1: drains into the sea; -2: not land
    heap = []
    seq = 0
    for i in range(n):
        if land[i] and coast_dist[i] == 1:
            parent[i] = -1
            filled[i] = height[i]
            heap.append((height[i], seq, i))
            seq += 1
    heapq.heapify(heap)
    order = []
    # The lowest reachable tile is always taken next (Prim's tree), so each tile's
    # way down is the one that climbs least, its level is the true spill level, and
    # streams wind along the low ground of a hollow instead of crossing it straight.
    while heap:
        _, _, i = heapq.heappop(heap)
        order.append(i)
        level = filled[i]
        for q in near(i):
            if parent[q] == -2 and land[q]:
                parent[q] = i
                filled[q] = level if level > height[q] else height[q]
                seq += 1
                heapq.heappush(heap, (height[q], seq, q))
    if len(order) != land_cells:
        raise Rejection("DRAINAGE", "land that no stream can leave")
    # Hollows that filled are lakes, largest first, within the lake budget.
    deep = bytearray(1 if land[i] and filled[i] - height[i] >= 2 else 0 for i in range(n))
    hollow, hollow_sizes = components(deep)
    budget = land_cells * layout["lake_max_pct"] // 100
    biggest = max(150, budget // 5)     # a basin larger than this stays a plain with a river through it
    lake_of = [0] * n
    accepted = {}
    used = 0
    for k in sorted(range(1, len(hollow_sizes)), key=lambda k: (-hollow_sizes[k], k)):
        size = hollow_sizes[k]
        if size < MIN_LAKE:
            break
        if used + size > budget or size > biggest:
            continue
        accepted[k] = True
        used += size
    lake_ids = {}
    outlet = {}
    for i in order:
        k = hollow[i]
        if k in accepted:
            if k not in lake_ids:
                lake_ids[k] = len(lake_ids) + 1
                outlet[lake_ids[k]] = i          # the first tile the flood reached: the lake spills here
            lake_of[i] = lake_ids[k]
            kind[i] = LAKE
    flow = [0] * n
    for i in order:
        flow[i] = 1
    for i in reversed(order):
        p = parent[i]
        if p >= 0:
            flow[p] += flow[i]
    dry = [i for i in order if not lake_of[i]]
    river_share = choose("river-coverage", layout["river_permille"])
    target = len(dry) * river_share // 1000
    threshold = max(30, sorted((flow[i] for i in dry), reverse=True)[target]) if target and target < len(dry) else n + 1
    is_river = bytearray(n)
    for i in dry:
        if flow[i] >= threshold:
            is_river[i] = 1
    # A lake spills by a river from the tile below its outlet, however small the stream.
    lake_start = {}
    claimed = set()
    for lake in sorted(outlet):
        first = parent[outlet[lake]]
        below = parent[first] if first >= 0 else -1
        # No room for a river of two tiles before the sea, another lake or another outlet: a closed basin.
        if first < 0 or lake_of[first] or below < 0 or lake_of[below] or below in lake_start or first in claimed or below in claimed:
            continue
        lake_start[first] = lake
        claimed.update((first, below))
        cur = first
        while cur >= 0 and not lake_of[cur] and not is_river[cur]:
            is_river[cur] = 1
            cur = parent[cur]
    best = {}
    has_child = bytearray(n)
    children = {}
    for i in dry:
        if not is_river[i]:
            continue
        p = parent[i]
        if p < 0 or not is_river[p]:
            continue
        has_child[p] = 1
        children[p] = children.get(p, 0) + 1
        if p in lake_start:
            continue
        rank = (1 if i in lake_start else 0, flow[i], -i)
        if p not in best or rank > best[p][0]:
            best[p] = (rank, i)
    segments = []
    for i in dry:
        if not is_river[i] or (has_child[i] and i not in lake_start):
            continue
        path = [i]
        while True:
            p = parent[path[-1]]
            if p < 0:
                sink = ("SEA", -1)
                break
            if lake_of[p]:
                sink = ("LAKE", lake_of[p])
                break
            if p in lake_start or best[p][1] != path[-1]:
                sink = ("RIVER", p)
                break
            path.append(p)
        source = lake_start.get(i, 0)
        if not source and len(path) < MIN_STREAM and all(children.get(q, 0) <= 1 for q in path):
            for q in path:
                is_river[q] = 0
            continue
        segments.append((path, source, sink))
    if len(segments) > MAX_RIVERS:
        raise Rejection("RIVER_COUNT", "more streams than the map format lists")
    river_of = [0] * n
    for k, (path, _, _) in enumerate(segments):
        for q in path:
            river_of[q] = k + 1
            kind[q] = RIVER
    # A delta: the largest river to the sea splits before it gets there, and its branches fan out.
    if character == "DELTA":
        head = max(12, small // 6)
        trunk = max((k for k, (path, _, sink) in enumerate(segments) if sink[0] == "SEA" and len(path) > head),
                    key=lambda k: (flow[segments[k][0][-1]], -k), default=None)
        if trunk is not None:
            path = segments[trunk][0]
            fork = max(j for j in range(len(path)) if coast_dist[path[j]] >= min(head, max(coast_dist[q] for q in path)))
            fan = (path[fork] % w, path[fork] // w)
            # Out to sea: the heading with the most sea off it.
            seaward = max(range(16), key=lambda a: (sum(
                not land[yy * w + xx] for t in range(4, 2 * head, 2)
                for xx, yy in [(int(fan[0] + HEADINGS[a][0] * t), int(fan[1] + HEADINGS[a][1] * t))]
                if 0 <= xx < w and 0 <= yy < h), -a))
            flow_here = max(flow[path[fork]], threshold * 9)
            for b, turn in enumerate((-2, 2, -4, 4, 0)[:4 + draw("delta-branches") % 2]):
                at = path[max(0, fork - b * 2)]
                branch, taken = [], set()
                last = at
                done = False
                for x, y in wander("delta-branch", b, (at % w, at // w), seaward + turn, head * 4, 2)[1:]:
                    x, y = int(x), int(y)
                    if done or not (1 <= x < w - 1 and 1 <= y < h - 1):
                        break
                    # One step at a time along the axes, so the channel has no diagonal joints.
                    for q in ((last // w) * w + x, y * w + x):
                        if q == last or done:
                            continue
                        if not land[q] or lake_of[q] or q in taken or river_of[q] and branch:
                            done = True
                        elif river_of[q]:
                            last = q
                        else:
                            branch.append(q)
                            taken.add(q)
                            last = q
                source = next((q for q in near(branch[0]) if river_of[q] == trunk + 1), None) if len(branch) > 5 else None
                if source is None:
                    continue
                end = next((("SEA", -1) for q in near(branch[-1]) if not land[q]), None) or next(
                    (("RIVER", q) for q in near(branch[-1]) if river_of[q] and q not in taken), None)
                if end is None or end[0] == "RIVER" and river_of[end[1]] == trunk + 1 and len(branch) < head:
                    continue
                segments.append((branch, -1 - source, end))
                level = filled[source]
                for q in branch:
                    level = min(level, max(1, height[q]))
                    filled[q] = level
                    flow[q] = max(threshold * 3, flow_here // 2)
                    river_of[q] = len(segments)
                    kind[q] = RIVER
    # Rivers widen as they gather land: a stream, then a river, then one with a deep channel and fords.
    max_half = layout["river_max_half_width"]
    half_width = 0
    channel = set()
    for k, (path, _, _) in enumerate(segments):
        for step, q in enumerate(path):
            grade = min(0 if flow[q] < threshold * 3 else 1 if flow[q] < threshold * 9 else 2 if flow[q] < threshold * 30 else 3, max_half + 1)
            if not max_half or not grade:
                continue
            reach = 1 if grade < 3 else 2
            for t in sorted(disc(q, (0, 1, 2, 5)[grade]), key=lambda t: (abs(t % w - q % w) + abs(t // w - q // w), t)):
                if kind[t] in (PLAIN, HILL, MOUNTAIN) and coast_dist[t] > 1 and any(river_of[u] == k + 1 for u in near(t)):
                    river_of[t] = k + 1
                    kind[t] = RIVER
                    filled[t] = filled[q]
            half_width = max(half_width, grade)
            if reach == 2 and step % 26 > 6:
                channel.update(t for t in disc(q, 1) if river_of[t])
    # Mountains: whole ranges stay, scraps become hills.
    peaks = bytearray(1 if k == MOUNTAIN else 0 for k in kind)
    label, sizes = components(peaks)
    range_count = 0
    for k in range(1, len(sizes)):
        if sizes[k] >= MIN_RANGE:
            range_count += 1
    for i in range(n):
        if peaks[i] and sizes[label[i]] < MIN_RANGE:
            kind[i] = HILL
    # Beaches along the open sea, wide in the bays and gone where the ground is rough.
    beach = layout["coast_width_tiles"]
    sand = warped("beach", 18)
    for i in range(n):
        if walls is not None and 0 <= walls[i] <= 12 and sand[i] < 0.3:
            continue                    # rock and turf to the water's edge along a fjord
        if kind[i] in (PLAIN, HILL) and 1 <= coast_dist[i] <= int(beach * (0.95 + sand[i] * 1.5) + 0.5):
            kind[i] = BEACH
    # The sea floor: a shelf of shallows a wader can cross, and reefs further out.
    open_water = bytearray(1 if k == SEA else 0 for k in kind)
    shore = spread([i for i in range(n) if not open_water[i]], open_water, 40)
    shelf, reef = warped("shelf", 26), warped("reef", 11)
    shallow = bytearray(n)
    for i in range(n):
        if not open_water[i]:
            continue
        x, y = i % w, i // w
        edge = min(x if "W" in sides else n, w - 1 - x if "E" in sides else n, y if "S" in sides else n, h - 1 - y if "N" in sides else n)
        far = shore[i]
        if edge < 8 or far < 0:
            continue
        if walls is not None and 0 <= walls[i] <= 9:
            shallow[i] = 1 if far <= 1 else 0      # fjords are deep to the foot of their walls
        elif far <= int(2.6 + shelf[i] * 5.5) or (4 <= far <= 13 and reef[i] > 0.42):
            shallow[i] = 1
    del shelf, reef, sand
    # One natural harbour: the most sheltered shore a ship has clear water to.
    clear = bytearray(1 if open_water[i] and (shore[i] < 0 or shore[i] > HARBOUR_ROOM) else 0 for i in range(n))
    came = [-2] * n
    queue = deque()
    for i in range(n):
        x, y = i % w, i // w
        if clear[i] and (x == 0 and "W" in sides or x == w - 1 and "E" in sides or y == 0 and "S" in sides or y == h - 1 and "N" in sides):
            came[i] = -1
            queue.append(i)
    while queue:
        i = queue.popleft()
        for q in near(i):
            if clear[q] and came[q] == -2:
                came[q] = i
                queue.append(q)
    dry_sum = [0] * ((w + 1) * (h + 1))
    for y in range(h):
        run = 0
        for x in range(w):
            run += 1 - open_water[y * w + x]
            dry_sum[(y + 1) * (w + 1) + x + 1] = dry_sum[y * (w + 1) + x + 1] + run
    around = 13
    harbour, harbour_rank = None, None
    for i in range(n):
        if came[i] == -2 or shore[i] != HARBOUR_ROOM + 1:
            continue
        x, y = i % w, i // w
        x0, y0, x1, y1 = max(0, x - around), max(0, y - around), min(w, x + around + 1), min(h, y + around + 1)
        dry = dry_sum[y1 * (w + 1) + x1] - dry_sum[y0 * (w + 1) + x1] - dry_sum[y1 * (w + 1) + x0] + dry_sum[y0 * (w + 1) + x0]
        rank = (dry, -i)
        if harbour is None or rank > harbour_rank:
            harbour, harbour_rank = i, rank
    if harbour is not None:
        for q in disc(harbour, (HARBOUR_ROOM + 4) ** 2):
            shallow[q] = 0
        q = harbour
        while q >= 0:
            for t in disc(q, HARBOUR_ROOM * HARBOUR_ROOM):
                shallow[t] = 0
            q = came[q]
    del came, clear, dry_sum
    # Lava ground: the crater's floor, and old flows that ran down the way the water runs.
    lava = set()
    if cone is not None:
        lava.update(i for i in crater if kind[i] == PLAIN or kind[i] == HILL)
        for f in range(2 + draw("lava-flows") % 3):
            dx, dy = HEADINGS[(draw("lava-heading") + f * 5) % 16]
            r = cone[2] // 8 + max(2, cone[2] // 16) + 3
            x, y = int(cone[0] + dx * r), int(cone[1] + dy * r)
            i = y * w + x if 0 <= x < w and 0 <= y < h else -1
            steps = 0
            while i >= 0 and land[i] and steps < cone[2] * 2:
                lava.update(t for t in disc(i, 2 + _mix(jitter + f, i // 3) % 4) if kind[t] in (PLAIN, HILL, BEACH))
                i = parent[i]
                steps += 1

    # --- 4. Climate ---------------------------------------------------------
    mix = {k: v for k, v in config["biome_mix_pct"].items() if v}
    coast_share = mix.pop("COAST", 0)
    bands = [b for b in CHAIN if b in mix]
    damp = [int((v + 1) * 3000) for v in warped("moisture", max(24, min(140, small // 4)))]
    fresh = [i for i in range(n) if kind[i] in (LAKE, RIVER)]
    passable = bytearray(1 if k not in (SEA,) else 0 for k in kind)
    fresh_dist = spread(fresh, passable, 12)
    dry_land = [i for i in range(n) if kind[i] in (PLAIN, HILL, MOUNTAIN, BEACH)]
    wet_first = sorted(dry_land, key=lambda i: (-(damp[i] + (12 - fresh_dist[i]) * 60 if fresh_dist[i] >= 0 else damp[i]), i))
    band = bytearray([200]) * n      # water takes its band from the land around it
    total = sum(mix.values())
    cursor = 0
    for b, name in enumerate(bands):
        count = len(wet_first) * mix[name] // total if b < len(bands) - 1 else len(wet_first) - cursor
        for i in wet_first[cursor:cursor + count]:
            band[i] = b
        cursor += count
    del wet_first, damp
    # Neighbouring tiles differ by one band at most (two chamfer sweeps).
    for i in range(n):
        v = band[i]
        if i % w and band[i - 1] + 1 < v:
            v = band[i - 1] + 1
        if i >= w and band[i - w] + 1 < v:
            v = band[i - w] + 1
        band[i] = v
    for i in range(n - 1, -1, -1):
        v = band[i]
        if i % w < w - 1 and band[i + 1] + 1 < v:
            v = band[i + 1] + 1
        if i < n - w and band[i + w] + 1 < v:
            v = band[i + w] + 1
        band[i] = min(v, len(bands) - 1)
    moist_lo, moist_hi = config["climate"]["moisture_range"]
    temp_lo, temp_hi = config["climate"]["temperature_c_range"]
    band_moisture = [max(moist_lo, min(moist_hi, BAND_MOISTURE[name])) for name in bands]
    coastal = bytearray(n)
    if coast_share:
        by_shore = sorted(dry_land, key=lambda i: (coast_dist[i], i))
        for i in by_shore[:len(by_shore) * coast_share // 100]:
            coastal[i] = 1
    # Wetland beside fresh water, in patches.
    swamp_share = choose("swamp-coverage", layout["swamp_pct"])
    if swamp_share:
        patch = warped("swamp", 12)
        fen = 12 if character == "MARSH" else 7 if character == "DELTA" else 5
        sites = sorted((i for i in dry_land if kind[i] == PLAIN and 1 <= fresh_dist[i] <= fen and coast_dist[i] > 2
                        and i not in lava and bands[band[i]] != "DESERT"),
                       key=lambda i: (patch[i] + fresh_dist[i] * (0.05 if fen > 5 else 0.12), i))
        for i in sites[:len(dry_land) * swamp_share // 100]:
            kind[i] = SWAMP
        del patch

    # --- 5. Starts, supplies and plants --------------------------------------
    walk = bytearray(1 if k in (PLAIN, HILL, BEACH) else 0 for k in kind)
    banks = [i for i in range(n) if walk[i] and any(kind[q] in (LAKE, RIVER) for q in near(i))]
    max_route = config["starts"]["max_route_tiles"]
    to_water = spread(banks, walk, max_route)
    step = 1 if n < 60000 else 2 if n < 250000 else 4
    rank_salt = draw("start-rank")
    candidates = [i for i in range(n) if walk[i] and i not in lava and to_water[i] >= 0 and (i % w) % step == 0 and (i // w) % step == 0
                  and 2 < i % w < w - 3 and 2 < i // w < h - 3 and all(walk[q] for q in near(i))]
    spacing = config["starts"]["min_spacing_tiles"]
    wanted = config["starts"]["count"]
    resource = bytearray(n)        # 0 none, 1 FOOD, 2 WOOD, 3 STONE
    reserved = bytearray(n)
    starts = []
    routes = []
    nearest = {}
    supply_salt = draw("supply-rank")
    # The largest lands each get a start first, then starts spread out.
    homes = sorted({land_label[i] for i in candidates}, key=lambda k: (-land_sizes[k], k))[:wanted]
    while candidates and len(starts) < wanted:
        pool = candidates
        if homes:
            home = homes.pop(0)
            pool = [i for i in candidates if land_label[i] == home] or candidates
        p = max(pool, key=lambda i: (nearest.get(i, 0), _mix(rank_salt, i), i))
        if resource[p]:
            candidates = [i for i in candidates if i != p]
            continue
        px, py = p % w, p // w
        found = {p: 0}
        queue = deque([p])
        while queue:
            i = queue.popleft()
            if found[i] >= min(4, max_route):
                continue
            for q in near(i):
                if walk[q] and q not in found:
                    found[q] = found[i] + 1
                    queue.append(q)
        taken = set(starts)
        choices = sorted((q for q, d in found.items() if d >= 1 and not resource[q] and q not in taken),
                         key=lambda q: (found[q], _mix(supply_salt, q), q))
        if len(choices) < 3:
            candidates = [i for i in candidates if i != p]
            continue
        starts.append(p)
        route = [p]
        while to_water[route[-1]] > 0:
            route.append(min((q for q in near(route[-1]) if to_water[q] == to_water[route[-1]] - 1), default=route[-1]))
            if len(route) > max_route + 2:
                raise Rejection("START_ROUTE", "a start lost its way to water")
        for q in route:
            reserved[q] = 1
        for code, q in zip((1, 2, 3), choices[:3]):
            resource[q] = code
            reserved[q] = 1
            cur = q
            while cur != p:                      # keep the way back to the start clear
                cur = min((t for t in near(cur) if found.get(t, 99) == found[cur] - 1))
                reserved[cur] = 1
        routes.append(dict(start=[px, py], water_route_tiles=len(route) - 1))
        candidates = [i for i in candidates if abs(i % w - px) + abs(i // w - py) >= spacing]
        first = len(starts) == 1
        for i in candidates:
            d = abs(i % w - px) + abs(i // w - py)
            if first or d < nearest[i]:
                nearest[i] = d
    if len(starts) < max(1, wanted // 2):
        raise Rejection("START_PACKING", "too few safe starts near fresh water")
    start_set = set(starts)
    density = choose("resource-density", config["resources"]["density_per_1000_land_tiles"])
    extra_salt = draw("extra-resources")
    spare = sorted((i for i in range(n) if walk[i] and not reserved[i] and i not in start_set), key=lambda i: (_mix(extra_salt, i), i))
    for i in spare[:len(dry_land) * density // 1000]:
        resource[i] = 1 + _mix(extra_salt + 1, i) % 3
        reserved[i] = 1
    del spare
    temperature = [temp_hi - (temp_hi - temp_lo) * y // max(1, h - 1) for y in range(h)]
    sandy = [name in ("ARID", "DESERT") for name in bands]
    tree = bytearray(n)            # 0 none, 1 BROADLEAF, 2 PINE, 3 CACTUS, 4 PALM
    woods_share = choose("woods", layout["forest_pct"])
    thick, sparse = layout["forest_density_pct"], layout["lone_trees_permille"]
    woods, glades = warped("woods", max(14, min(48, small // 7))), warped("glades", 9)
    tree_line = 470 if cone is not None else 520
    eligible = []
    for i in range(n):
        if kind[i] not in (PLAIN, HILL) or reserved[i] or i in start_set or i in lava:
            continue
        moisture, temp, sand = band_moisture[band[i]], temperature[i // w], sandy[band[i]]
        if coastal[i] and temp >= 18 and 20 <= moisture <= 85 and filled[i] <= 1000:
            species = 4
        elif not sand and 35 <= moisture <= 90 and -5 <= temp <= 35:
            species = 1
        elif 20 <= moisture <= 80 and -20 <= temp <= 25:
            species = 2
        elif sand and moisture <= 30 and temp >= 10:
            species = 3
        else:
            continue
        # Woods follow the rivers, thin out uphill and leave the wettest of the coast wind alone.
        want = woods[i] + (0.45 - fresh_dist[i] * 0.07 if 0 <= fresh_dist[i] <= 6 else 0.0) - max(0, filled[i] - tree_line // 2) / tree_line
        want -= 0.25 if coast_dist[i] <= 4 else 0.0
        eligible.append((want, i, species))
    tree_salt = draw("tree-fine")
    eligible.sort(key=lambda item: (-item[0], item[1]))
    edge_at = eligible[min(len(eligible) - 1, len(eligible) * woods_share // 100)][0] if eligible else 0.0
    for want, i, species in eligible:
        chance = sparse
        if want > edge_at:
            # A wood thickens over its first tiles, and opens into glades.
            chance = max(sparse, int(thick * 10 * min(1.0, 0.25 + (want - edge_at) * 4)))
            if glades[i] > 0.38:
                chance = sparse
        if _mix(tree_salt, i) % 1000 < chance:
            tree[i] = species
    cover = woods_share
    del woods, glades

    # --- 6. Typed IR ----------------------------------------------------------
    resource_name = ("NONE", "FOOD", "WOOD", "STONE")
    tree_name = ("NONE", "BROADLEAF", "PINE", "CACTUS", "PALM")
    sea_cell = ground(terrain="WATER", water="SEA", salinity="SALT", body="sea", depth_cm=200, soil="SILT", biome="COAST")
    shoal = dict(sea_cell, depth_cm=30)
    grid = []
    for y in range(h):
        row = []
        temp = temperature[y]
        sea_row = dict(sea_cell, temperature_c=temp)     # shared records for the row's sea
        shoal_row = dict(shoal, temperature_c=temp)
        for x in range(w):
            i = y * w + x
            k = kind[i]
            if k == SEA:
                row.append(shoal_row if shallow[i] else sea_row)
                continue
            name = bands[band[i]]
            c = dict(terrain="WATER", biome="COAST" if coastal[i] else name, soil="SILT", elevation_m=filled[i],
                     moisture=band_moisture[band[i]], temperature_c=temp, water="NONE", salinity="NONE", depth_cm=0,
                     body="", blocked=False, tree="NONE", resource="NONE", hazard=False)
            if k == LAKE:
                c.update(water="LAKE", salinity="FRESH", depth_cm=200, body="lake-%d" % lake_of[i])
            elif k == RIVER:
                c.update(water="RIVER", salinity="FRESH", depth_cm=200 if i in channel else 30, body="river-%d" % river_of[i])
            elif k == SWAMP:
                c.update(water="SWAMP", salinity="FRESH", depth_cm=30, body="wetlands", moisture=max(80, c["moisture"]))
            else:
                c.update(terrain=("PLAIN", "HILL", "MOUNTAIN", "BEACH")[k - PLAIN],
                         soil="ROCK" if k == MOUNTAIN else "SAND" if k == BEACH or sandy[band[i]] else "LOAM",
                         blocked=k == MOUNTAIN, tree=tree_name[tree[i]], resource=resource_name[resource[i]])
            row.append(c)
        grid.append(row)
    reserve = ground(terrain="ROCK", biome="CAVERN", soil="ROCK", blocked=True)
    underground = [[reserve] * w for _ in range(h)]
    rivers = []
    for k, (path, source, sink) in enumerate(segments):
        rid = "river-%d" % (k + 1)
        if sink[0] == "SEA":
            end = dict(kind="SEA", target="sea")
        elif sink[0] == "LAKE":
            end = dict(kind="LAKE", target="lake-%d" % sink[1])
        else:
            end = dict(kind="RIVER", target="river-%d" % river_of[sink[1]])
        rivers.append(dict(id=rid, path=[[q % w, q // w, "SURFACE"] for q in path],
                           source=dict(kind="SPRING", target="") if not source else dict(kind="LAKE", target="lake-%d" % source) if source > 0
                           else dict(kind="RIVER", target="river-%d" % river_of[-1 - source]),
                           sink=end))
    outflow = {lake: "river-%d" % river_of[start] for start, lake in lake_start.items()}
    lakes = [dict(id="lake-%d" % lake, terminal_basin=lake not in outflow, outflow=outflow.get(lake, "")) for lake in sorted(outlet)]
    doc = dict(schema=LAND_VERSION, seed=seed, algorithm_version=ALGORITHM_VERSION, content_version=CONTENT_VERSION,
               profile_version=PROFILE_VERSION, profile="SURFACE", active_layer="SURFACE", width=w, height=h,
               layers={"SURFACE": {"native_z": 2, "cells": grid}, "UNDERGROUND": {"native_z": 1, "cells": underground}},
               ports=[], rivers=rivers, lakes=lakes, starts=[[i % w, i // w, "SURFACE"] for i in starts], portals=[],
               policy=dict(mountain_min_area=MIN_RANGE, mountain_max_components=max(1, range_count), max_moisture_step=25,
                           max_temperature_step=10, max_resource_distance=max_route, max_water_distance=max_route,
                           ship_radius=0, ocean_ports_min=1, land_components_min=1, start_count=len(starts),
                           river_half_width=half_width, max_path_uphill_m=0))
    reasons = validate(doc)
    if reasons:
        raise Rejection("INVARIANT_REJECTED", json.dumps(reasons[:20], sort_keys=True))
    counts = {}
    for k in kind:
        counts[k] = counts.get(k, 0) + 1
    names = ("SEA", "LAKE", "RIVER", "SWAMP", "PLAIN", "HILL", "MOUNTAIN", "BEACH")
    manifest = seed_manifest(config, ALGORITHM_VERSION, CONTENT_VERSION, PROFILE_VERSION)
    manifest.update(status="GENERATED_VALID_OFFLINE_IR",
                    generation_result={"ir_sha256": canonical_hash(doc), "validation_errors": [], "native_acceptance": "NOT_RUN"},
                    generated_topology=dict(lands=len([s for s in land_sizes[1:] if s >= MIN_ISLET]), islands_asked=island_count,
                                            rivers=len(rivers), lakes=len(lakes), ranges=range_count, starts=len(starts),
                                            lake_sites=len(bowls), river_flow_threshold=threshold, channel_half_width=half_width),
                    realized_cells={names[k]: counts[k] for k in sorted(counts)},
                    abstract_routes=routes, eligible_vegetation_sites=len(eligible), selected_vegetation_density_pct=cover,
                    cave_layer="UNGENERATED_BLOCKED_RESERVE", reference_matching="NOT_EVALUATED")
    sketch = dict(lava=sorted((i % w, i // w) for i in lava), harbour=[harbour % w, harbour // w] if harbour is not None else None,
                  volcano=[cone[0], cone[1], cone[2]] if cone is not None else None, delta=[fan[0], fan[1]] if fan is not None else None,
                  fjords=len(inlets))
    return doc, manifest, sketch


def generate(config, *, traversal="forward"):
    """One bounded candidate, no retries or repair; the caller logs a rejection."""
    if traversal not in {"forward", "reverse"}:
        raise ValueError("traversal")
    try:
        doc, manifest, sketch = _generate(deepcopy(config))
        return {"status": "GENERATED_VALID_OFFLINE_IR", "document": doc, "manifest": manifest, "sketch": sketch, "reasons": []}
    except Rejection as e:
        return {"status": "REJECTED_OFFLINE_CANDIDATE", "document": None, "manifest": None,
                "reasons": [{"code": e.code, "detail": e.detail}], "configuration_sha256": canonical_hash(config)}
