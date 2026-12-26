"""Worlds without rain: the Moon and Mars drawn from what shaped them.

An Earth land is cut by water; these were not, so they have a generator of
their own instead of a recoloured river map. `BODIES` holds what each world
is made of:

- the Moon has bright highlands and dark lava plains (maria), craters of every
  size with broken rims, central peaks, lava-flooded floors and ejecta, one
  young crater with rays, a sinuous rille, and ice only on crater floors near
  the south edge where the sun never reaches;
- Mars has fewer and more worn craters, one canyon with landslide ramps and
  broken blocks at its head, dry river valleys running down to it, a dune
  field, and a ragged polar ice cap along the north edge.

Craters are laid largest first, so a small one always cuts a big one. Every
open tile can be walked to from every other: a pocket that a rim or canyon
wall shuts in gets a gap. All rock keeps clear of the map's edges, because
colonies are joined over them (docs/connected-regions-plan.md).

Integers and the four float operations only, standard library only: a seed
gives the same world on every machine. Nothing here launches the game.
"""
from collections import deque
import hashlib
import json
from pathlib import Path
import re

from . import survey
from .io import json_text, new_output, read_json
from .land_noise import HEADINGS, Fields
from .playable import ROCK, write_text
from .repo_source import read_source
from .source_audit import parse_classic
from .terrain_files import _scripts
from .validator import canonical_hash, stable_u64

ALGORITHM_VERSION = "body-offline/1.0.0"  # seeds every draw: changing it changes every world
CONFIG_SCHEMA = "civ13-body-config/1"
WORLD_SCHEMA = "civ13-body-world/1"
MIN_SIDE, MAX_SIDE = 64, 400
MARGIN = 3                  # no rock this near an edge
START_SPACING = 12
HEIGHTS_DIR = "maps/heights"  # where the game reads a body map's hill levels
# Hill levels, counted in halves (docs/terrain-height.md). `metres` is the
# height the drawing gives the large features; the rest is laid over it.
METRES_PER_HALF_LEVEL = 38
HILL_SWELL = 3.0            # half levels the open ground rolls up or down
LOW, TOP = 0, 30            # aircraft clear level 15, so no ground stands higher
SOFTEN = 3                  # tiles a wall's foot and lip are drawn out over
OPEN_STEP = 4               # half levels between neighbouring tiles, at most
GROUND, DARK, BRIGHT, FLOOR, CHANNEL, ICE, RIDGE = ".", "d", "b", "o", "~", "*", "^"
KINDS = (GROUND, DARK, BRIGHT, FLOOR, CHANNEL, ICE, RIDGE)
RIDGE_ATOMS = "/obj/structure/wild/rock/basalt,/turf/floor/dirt/underground"
ICE_TURF = "/turf/floor/beach/water/ice"
START = '/obj/effect/landmark{icon_state = "x3"; name = "JoinLateCiv"}'
_MARS, _MOON = "code/modules/space/barren_world.dm", "code/modules/space/moon_world.dm"
_REGOLITH = "/turf/floor/dirt/dust/regolith"

# Crater radii in tiles, as (share of the map's shorter side x 1000 low, high,
# craters per 100,000 tiles).
BODIES = {
    "moon": dict(
        source=_MOON, metadata="/obj/map_metadata/nomads/barren/moon", area="/area/caribbean/nomads/barren/moon",
        turfs={GROUND: _REGOLITH + "/lunar", DARK: _REGOLITH + "/lunar/mare", BRIGHT: _REGOLITH + "/lunar/ejecta",
               FLOOR: _REGOLITH + "/lunar/crater", CHANNEL: _REGOLITH + "/lunar/crater/rille"},
        craters=[(95, 125, 2), (45, 70, 6), (18, 32, 22), (8, 14, 60), (4, 7, 130)],
        rim_pct=62, dark_pct=34, plain=12),
    "mars": dict(
        source=_MARS, metadata="/obj/map_metadata/nomads/barren", area="/area/caribbean/nomads/barren",
        turfs={GROUND: _REGOLITH, DARK: _REGOLITH + "/dark", BRIGHT: _REGOLITH + "/dune",
               FLOOR: _REGOLITH + "/crater", CHANNEL: _REGOLITH + "/crater/channel"},
        craters=[(85, 105, 1), (40, 58, 4), (17, 28, 10), (8, 13, 24), (4, 6, 45)],
        rim_pct=42, dark_pct=16, plain=17),
}
# The ground a landing party comes down on (docs/landing-party.md): Mars, with map settings of its own.
BODIES["landing"] = dict(BODIES["mars"], source="code/modules/landing_party/party_map.dm",
                         metadata="/obj/map_metadata/nomads/barren/landing_party")


def body_config(body, seed, width=320, height=320, starts=6):
    return dict(schema=CONFIG_SCHEMA, body=body, seed=seed, width=width, height=height, starts=starts)


def config_errors(config):
    if type(config) is not dict or set(config) != {"schema", "body", "seed", "width", "height", "starts"}:
        return ["config keys: schema, body, seed, width, height, starts"]
    errors = []
    if config["schema"] != CONFIG_SCHEMA:
        errors.append("schema is " + CONFIG_SCHEMA)
    if config["body"] not in BODIES:
        errors.append("body is one of " + ", ".join(sorted(BODIES)))
    seed = config["seed"]
    if type(seed) is not str or not 0 < len(seed) <= 128 or not seed.isascii():
        errors.append("seed is 1 to 128 ASCII characters")
    for key in ("width", "height"):
        if type(config[key]) is not int or not MIN_SIDE <= config[key] <= MAX_SIDE:
            errors.append("%s is %d to %d tiles" % (key, MIN_SIDE, MAX_SIDE))
    if type(config["starts"]) is not int or not 1 <= config["starts"] <= 24:
        errors.append("starts is 1 to 24")
    return errors


class _World:
    """The tiles being drawn: `kind`, `metres` and `rocks`, flat rows from the south up."""

    def __init__(self, config):
        self.w, self.h = config["width"], config["height"]
        self.n = self.w * self.h
        self.body = BODIES[config["body"]]
        self.seed, self.name = config["seed"], config["body"]
        self.kind = [GROUND] * self.n
        self.metres = [0] * self.n
        self.rocks = set()
        self.craters = []
        self.field = Fields(self.w, self.h, self.draw)
        # Shared grain: `edge` bends outlines, `patch` breaks rims and ejecta up.
        self.edge = self.field.layered("outline", 14)
        self.patch = self.field.layered("patch", 6)

    def draw(self, stage, x=0, y=0, slot=0):
        return stable_u64(self.seed, ALGORITHM_VERSION, self.name, "%dx%d" % (self.w, self.h), stage, "SURFACE", x, y, slot)

    def between(self, stage, lo, hi, slot=0):
        return lo + self.draw(stage, slot=slot) % (hi - lo + 1)

    def around(self, cx, cy, reach):
        """Tiles within reach of a point, as (index, distance in tiles)."""
        for y in range(max(0, cy - reach), min(self.h, cy + reach + 1)):
            for x in range(max(0, cx - reach), min(self.w, cx + reach + 1)):
                square = (x - cx) * (x - cx) + (y - cy) * (y - cy)
                if square <= reach * reach:
                    yield y * self.w + x, _root(square)

    def near(self, i):
        x = i % self.w
        if x:
            yield i - 1
        if x < self.w - 1:
            yield i + 1
        if i >= self.w:
            yield i - self.w
        if i < self.n - self.w:
            yield i + self.w

    def cut(self, values, pct):
        """The value that pct percent of the tiles lie above."""
        ranked = sorted(values, reverse=True)
        return ranked[min(self.n - 1, self.n * pct // 100)]


def _root(square):
    """Square root by Newton's steps, so no maths library decides a tile."""
    if square <= 0:
        return 0.0
    guess = square if square < 2 else square / 2
    for _ in range(24):
        after = (guess + square / guess) / 2
        if after >= guess:
            break
        guess = after
    return guess


def _plains(world):
    """Dark lava plains, in a few broad pieces."""
    broad = world.field.warped("plains", min(world.w, world.h) // 3)
    level = world.cut(broad, world.body["dark_pct"])
    for i, value in enumerate(broad):
        if value > level:
            world.kind[i] = DARK
    return broad, level


def _crater_sites(world):
    """Where craters fall, largest first. Big ones keep apart; small ones may land anywhere."""
    side = min(world.w, world.h)
    sites = []
    for size, (lo, hi, per) in enumerate(world.body["craters"]):
        count = max(1, (world.n * per + 50000) // 100000)
        for k in range(count):
            slot = size * 4096 + k * 8
            r = max(1, world.between("crater-size", side * lo, side * hi, slot) // 1000)
            for attempt in range(8):
                x = world.between("crater-x", 0, world.w - 1, slot + attempt)
                y = world.between("crater-y", 0, world.h - 1, slot + attempt)
                room = r + MARGIN if size < 2 else 0
                if size < 2 and not (room <= x < world.w - room and room <= y < world.h - room):
                    continue
                if all((x - a) * (x - a) + (y - b) * (y - b) > (r + c) * (r + c) * 5 // 4
                       for a, b, c in sites if size < 2 or c > 2 * r and size < 3):
                    sites.append((x, y, r))
                    break
    return sites


def _crater(world, x, y, r):
    """One crater: floor, broken rim, a peak if it is large, ejecta if it is the Moon's."""
    moon = world.name == "moon"
    kind, metres, edge, patch = world.kind, world.metres, world.edge, world.patch
    big = r >= 12
    flooded = big and world.draw("flooded", x, y) % 100 < (60 if moon else 40)
    rim_level = 0.5 - world.body["rim_pct"] / 100
    for i, distance in world.around(x, y, r * 9 // 5 + 2):
        # The outline wanders by up to a sixth of the radius.
        d = distance / r * (1 + edge[i] * (0.16 if r >= 5 else 0.08))
        if d < 0.86:
            kind[i] = DARK if flooded and d < 0.62 + patch[i] * 0.08 else FLOOR
            world.rocks.discard(i)
            if big:
                metres[i] = -300
                if d < 0.17 + patch[i] * 0.08 and not flooded:
                    kind[i] = RIDGE
                    metres[i] = 0
        elif d < (1.12 if big else 1.18) and r >= 5:
            if patch[i] * 0.5 + edge[i] * 0.3 > rim_level * 0.8:
                kind[i] = RIDGE
            elif kind[i] in (RIDGE, CHANNEL):
                kind[i] = GROUND
            if big:
                metres[i] = 200
        elif d < 1.7 and moon and r >= 3 and patch[i] > d - 1.15:
            if kind[i] != RIDGE:
                kind[i] = BRIGHT
        if 0.9 < d < 1.6 and r >= 3 and world.draw("boulder", i) % 100 < (7 if d < 1.3 else 3):
            world.rocks.add(i)
    world.craters.append([x, y, r])


def _rays(world, x, y, r):
    """The youngest crater's bright streaks, thinning outward and broken up by the ground."""
    for k, (hx, hy) in enumerate(HEADINGS):
        if world.draw("ray", k) % 100 < 35:
            continue
        lean = (world.draw("ray-lean", k) % 41 - 20) / 100
        dx, dy = hx - hy * lean, hy + hx * lean
        length = r * world.between("ray-length", 25, 55, k) // 10
        for step in range(r, length):
            px, py = int(x + dx * step), int(y + dy * step)
            half = max(0, (length - step) * 3 // length)
            for qy in range(py - half // 2, py + (half + 1) // 2 + 1):
                for qx in range(px - half // 2, px + (half + 1) // 2 + 1):
                    if 0 <= qx < world.w and 0 <= qy < world.h:
                        i = qy * world.w + qx
                        if world.kind[i] in (GROUND, DARK) and world.patch[i] > (step - r) / length - 0.55:
                            world.kind[i] = BRIGHT


def _path(world, stage, start, goal, wander):
    """A winding way from start to goal, one tile a step, bent by a noise field."""
    x, y = float(start[0]), float(start[1])
    bend = world.field.layered(stage, wander)
    out = []
    for _ in range(4 * (world.w + world.h)):
        i = min(world.h - 1, max(0, int(y))) * world.w + min(world.w - 1, max(0, int(x)))
        if not out or out[-1] != i:
            out.append(i)
        gx, gy = goal[0] - x, goal[1] - y
        far = _root(gx * gx + gy * gy)
        if far < 1.5:
            break
        ux, uy = gx / far, gy / far
        lean = bend[i] * min(1.0, far / 20) * 2.2
        vx, vy = ux - uy * lean, uy + ux * lean
        size = _root(vx * vx + vy * vy)
        x, y = x + vx / size, y + vy / size
        if not (0 <= x < world.w and 0 <= y < world.h):
            x, y = min(world.w - 1.0, max(0.0, x)), min(world.h - 1.0, max(0.0, y))
    return out


def _brush(world, path, half_of, paint):
    """Calls paint(index, distance from the path, half width) along a path, nearest distance first."""
    best = {}
    for step, i in enumerate(path):
        half = half_of(step, len(path))
        for j, distance in world.around(i % world.w, i // world.w, half + 3):
            if j not in best or distance - half < best[j][0] - best[j][1]:
                best[j] = (distance, half)
    for j in sorted(best):
        paint(j, *best[j])


def _rille(world, broad, level):
    """A sinuous lava channel across the widest dark plain."""
    w, h = world.w, world.h
    dark = [i for i in range(world.n) if broad[i] > level and w // 10 < i % w < w - w // 10 and h // 10 < i // w < h - h // 10]
    if not dark:
        return
    a = min(dark, key=lambda i: (i % w + i // w, i))
    b = max(dark, key=lambda i: (i % w + i // w, i))
    path = _path(world, "rille", (a % w, a // w), (b % w, b // w), 26)

    def paint(i, distance, half):
        if distance <= half + 0.3 and world.kind[i] != RIDGE:
            world.kind[i] = CHANNEL
            world.rocks.discard(i)

    _brush(world, path, lambda step, length: 1, paint)


def _shadowed_ice(world):
    """Ice on the shaded side of crater floors in the south of the map."""
    w = world.w
    deep = sorted((c for c in world.craters if c[2] >= 5 and c[1] < world.h * 2 // 5), key=lambda c: (c[1], c[0]))
    for x, y, r in deep[:max(3, world.n // 14000)]:
        for i, distance in world.around(x, y - r * 3 // 10, r * 6 // 10):
            if world.kind[i] in (FLOOR, DARK) and distance / r < 0.55 + world.patch[i] * 0.22 and i // w >= MARGIN:
                world.kind[i] = ICE
                world.rocks.discard(i)


def _highlands(world, pct, clear):
    """Worn massifs of bare rock away from the dark plains."""
    rough = world.field.warped("massif", max(12, min(world.w, world.h) // 12))
    grain = [a + b * 0.35 for a, b in zip(rough, world.patch)]
    level = world.cut(grain, pct)
    for i, value in enumerate(grain):
        if value > level and world.kind[i] in clear:
            world.kind[i] = RIDGE


def _canyon(world):
    """The canyon from its broken head in the west to the east edge, and the valleys that feed it."""
    w, h = world.w, world.h
    head = (w * 17 // 100, h * world.between("canyon-head", 34, 46) // 100)
    mouth = (w - 1, h * world.between("canyon-mouth", 26, 48) // 100)
    path = _path(world, "canyon", head, mouth, max(24, w // 5))
    wide = max(4, min(w, h) // 38)

    def half(step, length):
        return max(3, wide - max(0, 14 - step) // 3) + (step * 7 // length) % 3

    def paint(i, distance, reach):
        d = distance - reach + world.patch[i] * 1.8
        if d < 0:
            world.kind[i] = CHANNEL if d < -1.5 or world.patch[i] > 0 else FLOOR
            world.metres[i] = -600
            world.rocks.discard(i)
        elif d < 2.3:
            # Landslides leave ramps where the ground is weak.
            world.kind[i] = RIDGE if world.edge[i] > -0.28 else GROUND

    # Broken blocks where the ground fell in at the canyon's head.
    for i, distance in world.around(head[0], head[1], w // 9):
        if world.patch[i] > 0.24 + distance / (w / 9) * 0.35:
            world.kind[i] = RIDGE
        elif distance < w / 9 * (0.75 + world.edge[i] * 0.3):
            world.kind[i] = FLOOR
    valleys = []
    for k in range(3 + world.n // 40000):
        joins = path[len(path) * (2 * k + 2) // (2 * (3 + world.n // 40000) + 3)]
        up = 1 if k % 3 else -1
        rise = world.between("valley-rise", h * 18 // 100, h * 34 // 100, k)
        source = (min(w - 8, max(7, joins % w + world.between("valley-side", 0, w // 3, k) - w // 6)),
                  min(h - 8, max(7, joins // w + up * rise)))
        trunk = _path(world, "valley-%d" % k, source, (joins % w, joins // w), 22)
        valleys.append((trunk, 1))
        for t in range(2):
            at = trunk[len(trunk) * (t + 1) // 4]
            side = 1 if t else -1
            spring = (min(w - 8, max(7, at % w + side * world.between("branch-x", 14, 30, k * 4 + t))),
                      min(h - 8, max(7, at // w + up * world.between("branch-y", 6, 22, k * 4 + t))))
            valleys.append((_path(world, "branch-%d-%d" % (k, t), spring, (at % w, at // w), 14), 0))

    def bed(i, distance, reach):
        if distance <= reach + 0.8 and world.kind[i] not in (ICE,):
            world.kind[i] = CHANNEL
            world.rocks.discard(i)

    _brush(world, path, half, paint)
    for line, grown in valleys:
        _brush(world, line, lambda step, length, grown=grown: grown if step * 3 > length else 0, bed)
    # A valley breaks the canyon wall where it comes in.
    return path


def _dunes(world):
    """One sand sea on open ground in the south."""
    x = world.w * world.between("dune-x", 30, 70) // 100
    y = world.h * world.between("dune-y", 14, 20) // 100
    reach = min(world.w, world.h) * 24 // 100
    for i, distance in world.around(x, y, reach):
        # Wider than tall, with bays in it.
        rise = abs(i // world.w - y) / reach
        if distance / reach + rise * 0.6 < 0.8 + world.edge[i] * 0.32 and world.kind[i] in (GROUND, DARK):
            world.kind[i] = BRIGHT
            world.rocks.discard(i)


def _polar_cap(world):
    """Ice along the north edge, its margin ragged and with patches lying off it."""
    shape = world.field.warped("cap", max(16, min(world.w, world.h) // 7))
    for i in range(world.n):
        down = (world.h - 1 - i // world.w) / world.h
        margin = 0.075 + shape[i] * 0.06 + world.patch[i] * 0.012
        if down < margin or (down < 0.2 and world.kind[i] == FLOOR and world.patch[i] > down * 3 - 0.2):
            world.kind[i] = ICE
            world.metres[i] = 300
            world.rocks.discard(i)


def _tidy(world):
    """Drop rock specks and edge rock, then open every shut pocket."""
    w, h, kind = world.w, world.h, world.kind
    for i in range(world.n):
        if kind[i] != RIDGE:
            continue
        x, y = i % w, i // w
        if x < MARGIN or y < MARGIN or x >= w - MARGIN or y >= h - MARGIN or not any(kind[j] == RIDGE for j in world.near(i)):
            kind[i] = GROUND
    world.rocks = {i for i in world.rocks if kind[i] not in (RIDGE, ICE, CHANNEL)}
    seen = [False] * world.n
    groups = []
    for first in range(world.n):
        if seen[first] or kind[first] == RIDGE:
            continue
        seen[first] = True
        group, todo = [first], [first]
        while todo:
            for j in world.near(todo.pop()):
                if not seen[j] and kind[j] != RIDGE:
                    seen[j] = True
                    group.append(j)
                    todo.append(j)
        groups.append(group)
    groups.sort(key=lambda g: (-len(g), g[0]))
    joined = bytearray(world.n)
    for i in groups[0]:
        joined[i] = 1
    opened = 0
    for group in groups[1:]:
        if joined[group[0]]:
            continue
        # The shortest way out through the rock, two tiles wide so a rover fits.
        came = {i: None for i in group}
        queue = deque(group)
        while queue:
            i = queue.popleft()
            if joined[i]:
                break
            for j in world.near(i):
                if j not in came:
                    came[j] = i
                    queue.append(j)
        while i is not None:
            for j in (i, i + 1 if i % w < w - 1 else i):
                if kind[j] == RIDGE:
                    kind[j] = GROUND
                    opened += 1
                joined[j] = 1
            i = came[i]
        for i in group:
            joined[i] = 1
    return opened


def _starts(world, count):
    """Clear 5x5 ground, spread out, in the middle half of the map while there is room."""
    w, h = world.w, world.h
    found = []
    inner = [i for i in range(world.n) if MARGIN <= i % w < w - MARGIN and MARGIN <= i // w < h - MARGIN]
    ranked = sorted(inner, key=lambda i: (not (w // 4 <= i % w < w - w // 4 and h // 4 <= i // w < h - h // 4),
                                          world.draw("start", i), i))
    for i in ranked:
        x, y = i % w, i // w
        if any(abs(x - a) + abs(y - b) < START_SPACING for a, b in found):
            continue
        if all(world.kind[(y + dy) * w + x + dx] in (GROUND, DARK, BRIGHT) and (y + dy) * w + x + dx not in world.rocks
               for dy in range(-2, 3) for dx in range(-2, 3)):
            found.append((x, y))
            if len(found) == count:
                return sorted(found, key=lambda p: (p[1], p[0]))
    raise ValueError("BODY_STARTS: not enough open ground for %d starts" % count)


def generate(config):
    """The world of a configuration, as plain data."""
    errors = config_errors(config)
    if errors:
        raise ValueError("BODY_CONFIG: " + "; ".join(errors))
    world = _World(config)
    broad, level = _plains(world)
    sites = _crater_sites(world)
    if world.name == "moon":
        _highlands(world, 3, (GROUND,))
        _rille(world, broad, level)
        for site in sites:
            _crater(world, *site)
        young = next((s for s in sites if 6 <= s[2] < 24 and world.w // 5 < s[0] < world.w * 4 // 5), sites[0])
        _rays(world, *young)
        _shadowed_ice(world)
    else:
        _highlands(world, 2, (GROUND,))
        for site in sites:
            _crater(world, *site)
        _dunes(world)
        _canyon(world)
        _polar_cap(world)
    # Loose stone lies everywhere, thinly.
    for i in range(world.n):
        if world.kind[i] in (GROUND, DARK, FLOOR) and world.draw("stone", i) % 1000 < 6:
            world.rocks.add(i)
    opened = _tidy(world)
    w = world.w
    starts = _starts(world, config["starts"])
    return dict(schema=WORLD_SCHEMA, algorithm_version=ALGORITHM_VERSION, config=dict(config),
                rows=["".join(world.kind[y * w:(y + 1) * w]) for y in range(world.h)],
                metres=[world.metres[y * w:(y + 1) * w] for y in range(world.h)],
                levels=_levels(world),
                rocks=sorted([i % w, i // w] for i in world.rocks), starts=[list(p) for p in starts],
                craters=world.craters, gaps_opened=opened)


def verify_types(body, catalog_root=None):
    """Every type a map of this body places is declared in the source."""
    spec = BODIES[body]
    ground = BODIES["mars"]["source"] if body == "landing" else spec["source"]
    wanted = [(t, ground) for t in list(spec["turfs"].values()) + [spec["area"]]] + [(spec["metadata"], spec["source"])]
    wanted += [(ICE_TURF, "code/game/turfs/floor_types.dm"), (ROCK, "code/game/objects/structures/rocks.dm"),
               ("/obj/structure/wild/rock/basalt", "code/game/objects/structures/rocks.dm"),
               ("/turf/floor/dirt/underground", "code/game/turfs/flooring/flooring_premade.dm")]
    for typename, path in wanted:
        if not re.search(r"^" + re.escape(typename) + r"\s*$", read_source(path, catalog_root).decode("utf-8"), re.M):
            raise ValueError("BODY_TYPE_MISSING: " + typename)
    return True


def _soften(values, w, h, reach):
    """Each tile's mean over a square of 2 x reach + 1 tiles, cut off at the map's edge."""
    for _ in range(2):              # along the rows, then turned over and along the columns
        out = []
        for y in range(h):
            row = values[y * w:(y + 1) * w]
            sums = [0.0]
            for v in row:
                sums.append(sums[-1] + v)
            out.append([(sums[min(w, x + reach + 1)] - sums[max(0, x - reach)]) / (min(w, x + reach + 1) - max(0, x - reach))
                        for x in range(w)])
        values = [out[y][x] for x in range(w) for y in range(h)]
        w, h = h, w
    return values


def _levels(world):
    """Hill levels in halves, flat rows from the south up: basins, rims and the
    canyon from `metres`, a bowl for every small crater, and rolling ground."""
    w, h, n = world.w, world.h, world.n
    swell = world.field.layered("swell", 44)
    high = [m / METRES_PER_HALF_LEVEL for m in world.metres]
    for i, kind in enumerate(world.kind):
        if kind == CHANNEL and not world.metres[i]:
            high[i] -= 3            # a rille or a dry valley is cut into the plain
        elif kind == RIDGE:
            high[i] += 3
    for x, y, r in world.craters:
        if 4 <= r < 12:
            for i, distance in world.around(x, y, r):
                high[i] -= r * 0.7 * (1 - distance * distance / (r * r))
    high = _soften(high, w, h, SOFTEN)
    out = [max(LOW, min(TOP, int(world.body["plain"] + a + b * HILL_SWELL + 0.5))) for a, b in zip(high, swell)]
    # Lower whatever stands too far over a neighbour, until nothing does.
    todo = deque(range(n))
    while todo:
        i = todo.popleft()
        for j in world.near(i):
            if out[j] > out[i] + OPEN_STEP:
                out[j] = out[i] + OPEN_STEP
                todo.append(j)
    return [out[y * w:(y + 1) * w] for y in range(h)]


def heights_name(config):
    """The hill level file a world's map names. Every colony is a map of the
    same type, so the file goes by the seed."""
    return "space_%s.txt" % re.sub(r"[^a-z0-9_-]+", "-", config["seed"].lower())


def heights_text(world):
    """The world's hill levels as the game reads them (scripts/terrain_heights.py)."""
    terrain_heights = _scripts()[0]
    config = world["config"]
    rows = ["".join(terrain_heights.DIGITS[v] for v in row) for row in reversed(world["levels"])]
    return "\n".join([terrain_heights.HEADER, "size %d %d" % (config["width"], config["height"]), "z 1"] + rows) + "\n"


def map_text(world):
    """The DMM text of a world: one level, the surface."""
    config = world["config"]
    spec = BODIES[config["body"]]
    w, h = config["width"], config["height"]
    rocks = {tuple(p) for p in world["rocks"]}
    starts = {tuple(p) for p in world["starts"]}
    metadata = '%s{terrain_height_file = "%s/%s"}' % (spec["metadata"], HEIGHTS_DIR, heights_name(config))
    layout = {}
    for y, row in enumerate(world["rows"]):
        for x, kind in enumerate(row):
            atoms = [ROCK] if (x, y) in rocks and (x, y) not in starts else []
            if (x, y) in starts:
                atoms.append(START)
            ground = RIDGE_ATOMS if kind == RIDGE else ICE_TURF if kind == ICE else spec["turfs"][kind]
            if x == 0 and y == 0:
                atoms.append(metadata)
            layout[(x + 1, y + 1, 1)] = ",".join(atoms + [ground, spec["area"]])
    text = write_text(dict(width=w, height=h), layout, (1,))
    _, parsed, dims = parse_classic(text, (1,))
    if parsed != layout or sorted(dims) != [[w, h, 1]]:
        raise ValueError("BODY_LAYOUT_MISMATCH")
    return text


def build(config, catalog_root=None):
    """(DMM text, hill levels, survey map, manifest, report) of a configuration."""
    if type(config) is dict and config.get("body") in BODIES:
        verify_types(config["body"], catalog_root)
    world = generate(config)
    text, heights = map_text(world), heights_text(world)
    sha256 = canonical_hash(world)
    manifest = dict(schema="civ13-seed-manifest/1", algorithm_version=ALGORITHM_VERSION, configuration=dict(config),
                    configuration_sha256=canonical_hash(config), generation_result=dict(ir_sha256=sha256))
    counts = {k: sum(row.count(k) for row in world["rows"]) for k in KINDS}
    report = dict(schema="civ13-body-map/1", body=config["body"], seed=config["seed"], width=config["width"],
                  height=config["height"], ir_sha256=sha256, dmm_sha256=hashlib.sha256(text.encode()).hexdigest(),
                  starts=len(world["starts"]), craters=len(world["craters"]), rocks=len(world["rocks"]),
                  gaps_opened=world["gaps_opened"],
                  tiles={name: counts[k] for name, k in (("ground", GROUND), ("dark", DARK), ("bright", BRIGHT),
                                                         ("crater", FLOOR), ("channel", CHANNEL), ("ice", ICE), ("ridge", RIDGE))},
                  heights=dict(file=HEIGHTS_DIR + "/" + heights_name(config), lowest=min(map(min, world["levels"])) / 2,
                               highest=max(map(max, world["levels"])) / 2))
    return text, heights, survey.build(world, sha256), manifest, report


def write(config, out, catalog_root=None):
    """Write map.dmm, heights.txt, survey.json, seed.manifest.json and report.json into a new folder."""
    text, heights, coarse, manifest, report = build(config, catalog_root)
    folder = new_output(Path(out), True)
    (folder / "map.dmm").write_text(text, encoding="utf-8", newline="\n")
    (folder / "heights.txt").write_text(heights, encoding="ascii", newline="\n")
    (folder / "survey.json").write_text(survey.text(coarse), encoding="utf-8", newline="\n")
    (folder / "seed.manifest.json").write_text(json_text(manifest), encoding="utf-8", newline="\n")
    (folder / "report.json").write_text(json.dumps(report, indent=1, sort_keys=True) + "\n", encoding="utf-8", newline="\n")
    return dict(report, path=str(folder))


def verify(folder, catalog_root=None):
    """Generate a folder's world again from its manifest and compare every byte."""
    folder = Path(folder)
    manifest = read_json(folder / "seed.manifest.json")
    text, heights, coarse, again, _ = build(manifest.get("configuration"), catalog_root)
    if manifest != again:
        raise ValueError("BODY_MANIFEST_MISMATCH")
    if (folder / "map.dmm").read_text(encoding="utf-8") != text:
        raise ValueError("BODY_MAP_MISMATCH")
    if (folder / "heights.txt").read_text(encoding="ascii") != heights:
        raise ValueError("BODY_HEIGHTS_MISMATCH")
    if (folder / "survey.json").read_text(encoding="utf-8") != survey.text(coarse):
        raise ValueError("BODY_SURVEY_MISMATCH")
    return manifest
