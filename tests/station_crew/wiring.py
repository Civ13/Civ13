"""The station's power grid and steam line, laid after every level is built.

Generation is on Deck 1. Steam generators beside the reactor feed the turbines
in the Turbine Hall down a steam line. The turbines, the battery banks and the
solar arrays (through an inverter) share a low-voltage bus, which the reactor's
own pumps and heaters draw from first. Transformers in the Electrical
Substation step the bus up to a medium-voltage trunk. The trunk runs a ring
round each maintenance level, and risers drop from it to a distribution panel
on the wall of every room with powered machines on the decks over and under it.

Everything is routed: the shortest way along tunnels and halls, hidden under
the floor on the decks. check() walks the laid cables the way the game links
them (cable_shapes.dm) and fails the build if a net is broken or two touch.
"""
from __future__ import annotations

import heapq

from station_kit import P, S

DIRS = {1: (0, 1), 2: (0, -1), 4: (1, 0), 8: (-1, 0)}
BACK = {1: 2, 2: 1, 4: 8, 8: 4}
REACH = 5  # /obj/structure/power_point/outlet/panel
CABLE = {"mv": S + "cable/medium_voltage", "lv": S + "cable/yellow", "dc": S + "cable/orange"}
TIER = {"mv": "mv", "lv": "lv", "dc": "lv"}  # cables of one tier join wherever they meet
# Rooms where the wiring and the steam line are meant to be seen.
SHOWN = ("Turbine Hall", "Power Storage", "Electrical Substation", "Auxiliary Power", "Reactor Core", "Reactor Hall", "Backup Batteries")
# What draws power on the station (powerneeded > 0). native_probe.dm fails on any left without a panel.
POWERED = tuple(S + t for t in (
    "centrifuge", "closet/fridge", "conversion_plant", "data_", "drill", "factory_arm", "factory_fabricator", "fax_machine",
    "fluid_pump", "gas_blending_panel", "gene_lab", "heavy_water_plant", "hvac_unit/air_handler", "hydroponics_tray",
    "lamp/grow_light", "life_support", "modular_computer", "orbit_gyroscope", "oven/fryer", "oven/griddle", "oven/microwave", "oven/stove",
    "postwar_appliance", "recompression_chamber", "station_console", "telex", "uranium_mill", "zero_g_lab"))
UNPOWERED = (S + "postwar_appliance/music_player/record_player",)


def path_of(key):
    return P[key].split("{")[0]


def is_powered(key):
    if key not in P:
        return False
    p = path_of(key)
    return p.startswith(POWERED) and not p.startswith(UNPOWERED)


def getline(a, b):
    """/proc/getline (code/_helpers/unsorted.dm), without its first tile."""
    (px, py), dx, dy = a, b[0] - a[0], b[1] - a[1]
    ax, ay = abs(dx), abs(dy)
    sx, sy = (dx > 0) - (dx < 0), (dy > 0) - (dy < 0)
    x, y, out = ax >> 1, ay >> 1, []
    for _ in range(max(ax, ay)):
        if ax >= ay:
            y += ay
            if y >= ax:
                y -= ax
                py += sy
            px += sx
        else:
            x += ax
            if x >= ay:
                x -= ay
                px += sx
            py += sy
        out.append((px, py))
    return out


class Wiring:
    def __init__(self, levels):
        self.levels = {L.z: L for L in levels}
        self.nets = {}  # name -> (kind, {(z, x, y): set of dirs}, {(z, x, y) risers})
        self.powered = {}
        self.machines = {z: {c for c, objs in L.objs.items() if any(is_powered(k) or self.source(k) for k, _d in objs)}
                         for z, L in self.levels.items()}

    @staticmethod
    def source(key):
        return key in P and path_of(key).startswith((S + "civ_generator", S + "battery", S + "reactor_core"))

    def find(self, z, key, area=None):
        L = self.levels[z]
        cells = [c for where in (L.objs, L.out) for c, objs in where.items() if any(k == key for k, _d in objs)]
        return sorted(c for c in cells if area is None or L.area.get(c, "").endswith(area))

    # -- routing
    def cost(self, L, c, kind):
        k = L.kind.get(c)
        if k is None:
            return 1 if c in L.out and any(key == "truss" for key, _d in L.out[c]) else None
        if L.area[c].endswith(" shaft"):
            return None
        if k in ("wall", "window"):
            return 12
        if c in L.cable_run:
            return 1
        return 1.5 if k == "door" or not L.blocked(*c) else 2.5

    def route(self, net, z, goal, avoid=(), start=None):
        """Extends net on level z to goal by the cheapest way from any tile it already holds there (or start)."""
        kind, ends, _r = self.nets[net]
        L = self.levels[z]
        sources = [start] if start else [c[1:] for c in ends if c[0] == z]
        if not sources:
            ends[(z, *goal)] = set()
            return
        taken = {c[1:] for n, (k, e, _r) in self.nets.items() if n != net and TIER[k] == TIER[kind] for c in e if c[0] == z}
        best, came, heap = {s: 0 for s in sources}, {}, [(0, s) for s in sources]
        heapq.heapify(heap)
        while heap:
            d, c = heapq.heappop(heap)
            if c == goal:
                break
            if d > best[c]:
                continue
            for way, (dx, dy) in DIRS.items():
                n = (c[0] + dx, c[1] + dy)
                if n in taken or (n != goal and (n in self.machines[z] or n in avoid)):
                    continue
                step = self.cost(L, n, kind)
                if step is None:
                    continue
                nd = d + step
                if nd < best.get(n, 1e9):
                    best[n], came[n] = nd, (c, way)
                    heapq.heappush(heap, (nd, n))
        if goal not in best:
            raise SystemExit(f"wiring: no way for {net} to {goal} on z{z}")
        ends.setdefault((z, *goal), set())
        c = goal
        while c in came:
            prev, way = came[c]
            ends.setdefault((z, *prev), set()).add(way)
            ends.setdefault((z, *c), set()).add(BACK[way])
            c = prev

    def net(self, name, kind):
        self.nets[name] = (kind, {}, set())

    # -- panels
    def panels(self, L, trunks):
        """Picks panel tiles for every powered machine on L. -> [(tile, wall dir)]"""
        need = {c for c, objs in L.objs.items() if L.kind[c] == "floor" and any(is_powered(k) for k, _d in objs)}
        # Big pump skids are solid and opaque over every tile they cover.
        opaque = lambda c: L.kind.get(c) != "floor" or any(k in ("_", "waterpump") for k, _d in L.objs[c])
        spots = {}
        for c, k in L.kind.items():
            if k != "floor" or c in self.machines[L.z] or L.area[c].endswith(" shaft") or L.in_easement(*c):
                continue
            wall = next((d for d in (1, 4, 8, 2) if L.plain_wall(c[0] + DIRS[d][0], c[1] + DIRS[d][1])), None)
            if wall is None:
                continue
            seen = {m for m in need if max(abs(m[0] - c[0]), abs(m[1] - c[1])) <= REACH and not any(opaque(t) for t in getline(c, m))}
            if seen:
                spots[c] = (wall, seen)
        left, chosen = set(need), []
        while left:
            pick = max(spots, key=lambda c: (len(spots[c][1] & left), bool(self.over(c, trunks)), not L.blocked(*c), spots[c][0] == 1,
                                             any(self.levels[t].kind.get(c) == "floor" for t in trunks), -c[1], c[0]))
            wall, seen = spots[pick]
            if not seen & left:
                raise SystemExit(f"wiring: no panel spot reaches {sorted(left)} on z{L.z}")
            left -= seen
            chosen.append((pick, wall))
        return chosen

    def over(self, c, trunks):
        """The maintenance levels where a riser can stand over or under tile c."""
        return [t for t in trunks if self.levels[t].kind.get(c) is not None and c not in self.machines[t] and
                not self.levels[t].area[c].endswith(" shaft")]

    # -- output
    def lay(self):
        for name, (kind, ends, risers) in self.nets.items():
            for (z, x, y), way in sorted(ends.items()):
                L = self.levels[z]
                c = (x, y)
                where = L.objs if L.kind.get(c) is not None else L.out
                shown = c in L.cable_run or not L.deck and L.kind.get(c) == "floor" or any(L.area.get(c, "").rstrip(" 0123456789").endswith(s) for s in SHOWN)
                pieces = []
                w = sorted(way)
                if not w:
                    pieces = [(1, 2)]
                elif len(w) == 1:
                    pieces = [(w[0], BACK[w[0]])]
                else:
                    pieces = [(w[0], b) for b in w[1:]]
                for a, b in pieces:
                    where.setdefault(c, []).append((self.piece(kind, a, b, shown, L.z), None))
                if (z, x, y) in risers:
                    where[c].append(("riser" if shown and not L.deck else "riser_h", None))

    @staticmethod
    def piece(kind, a, b, shown, z):
        a, b = min(a, b), max(a, b)
        state = {(1, 2): "vertical", (4, 8): "horizontal"}.get((a, b), f"{a}-{b}")
        key = f"wire_{kind}_{state}_{'v' if shown else 'h'}{'g' if z == 1 else ''}"
        if key not in P:
            look = ("layer = 2.05" if z == 1 else "") if shown else 'hidden_run = "floor"; alpha = 0; mouse_opacity = 0'
            P[key] = f'{CABLE[kind]}{{icon_state = "{state}"' + (f"; {look}" if look else "") + "}"
        return key

    def check(self):
        """Links the laid cables as the game does and compares the result with the nets."""
        pieces = []
        for name, (kind, ends, risers) in self.nets.items():
            for c, way in ends.items():
                w = sorted(way) or [1, 2]
                w = [w[0], BACK[w[0]]] if len(w) == 1 else w
                pieces.append((name, TIER[kind], c, set(w), c in risers))
        at = {}
        for i, p in enumerate(pieces):
            at.setdefault((p[1], p[2]), []).append(i)
        link = {i: set() for i in range(len(pieces))}
        for i, (name, tier, (z, x, y), way, riser) in enumerate(pieces):
            for d in way:
                for j in at.get((tier, (z, x + DIRS[d][0], y + DIRS[d][1])), []):
                    if BACK[d] in pieces[j][3]:
                        link[i].add(j)
            if riser:
                for t in ("mv", "lv"):
                    for j in at.get((t, (z + 1, x, y)), []) + at.get((t, (z - 1, x, y)), []):
                        if pieces[j][4]:
                            link[i].add(j)
        for i, js in link.items():
            for j in js:
                if pieces[i][0] != pieces[j][0]:
                    raise SystemExit(f"wiring: {pieces[i][0]} touches {pieces[j][0]} at {pieces[j][2]}")
        for name in self.nets:
            mine = {i for i, p in enumerate(pieces) if p[0] == name}
            seen, queue = set(), [next(iter(mine))]
            while queue:
                i = queue.pop()
                if i not in seen:
                    seen.add(i)
                    queue += link[i]
            if seen != mine:
                raise SystemExit(f"wiring: {name} is in pieces, broken at {sorted(pieces[i][2] for i in mine - seen)[:4]}")


def turn_key(L, c, key, d):
    where = L.objs if c in L.objs else L.out
    where[c] = [(k, d if k == key else dd) for k, dd in where[c]]


def backup(W, z, area, trunk):
    """A battery room of its own: batteries (DC) into an inverter, its AC with the petrol set into a transformer, and that onto the trunk."""
    L = W.levels[z]
    inv, xf = W.find(z, "inverter", area)[0], W.find(z, "xfmr", area)[0]
    way = next(d for d, (dx, dy) in DIRS.items() if (inv[0] + dx, inv[1] + dy) == xf)
    turn_key(L, inv, "inverter", way)
    turn_key(L, xf, "xfmr", way)
    behind = (inv[0] - DIRS[way][0], inv[1] - DIRS[way][1])
    dc, ac = f"z{z} {area} DC", f"z{z} {area} AC"
    W.net(dc, "dc")
    W.route(dc, z, behind)
    W.net(ac, "lv")
    W.route(ac, z, inv)
    for g in W.find(z, "genset", area):
        W.route(ac, z, g)
    for s in W.find(z, "smes_full", area) + W.find(z, "fuelcell", area):
        W.route(dc, z, s)
    trunk.append((z, xf))


def steam_line(W):
    """Pipes from the steam generators beside the reactor to every turbine and its condenser."""
    L = W.levels[1]
    beside = lambda c: next(n for n in ((c[0] - 1, c[1]), (c[0] + 1, c[1])) if L.kind.get(n) == "floor" and not any(
        path_of(k).startswith((S + "civ_generator", S + "steam_", S + "reactor_core")) for k, _d in L.objs[n] if k in P))
    goals = [beside(c) for c in W.find(1, "steamgen")] + [beside(c) for c in W.find(1, "sealcond")] + [beside(c) for c in W.find(1, "turbine_on")]
    W.nets["steam"] = ("pipe", {}, set())
    TIER["pipe"] = "pipe"
    for g in goals:
        W.route("steam", 1, g)
    _kind, ends, _r = W.nets.pop("steam")
    ends = {c[1:] for c in ends}
    ports = {c for key in ("steamgen", "sealcond", "turbine_on") for c in W.find(1, key)}
    for x, y in sorted(ends):
        shown = any(L.area[x, y].endswith(s) for s in SHOWN) and L.kind[x, y] == "floor"
        joins = sum(d for d, (dx, dy) in DIRS.items() if (x + dx, y + dy) in ends | ports)
        L.objs[x, y].append((pipe_key(joins, shown), None))


def pipe_key(joins, shown):
    """The palette key of a steam pipe joined on these sides, drawn as /obj/structure/fluid_pipe/update_icon() draws it."""
    sides = [d for d in DIRS if joins & d]
    if len(sides) >= 3:
        look = ("manifold", 15 & ~joins or 2)
    elif joins in (5, 6, 9, 10):
        look = ("intact", joins)
    else:
        look = ("intact", 1 if joins & 3 else 4)
    key = f"steampipe_{look[0]}_{look[1]}_{'v' if shown else 'h'}"
    P[key] = f'{P["steampipe"]}{{icon_state = "{look[0]}"; dir = {look[1]}' + ("" if shown else '; hidden_run = "floor"; alpha = 0; mouse_opacity = 0') + "}"
    return key


def wire(levels):
    W = Wiring(levels)
    L1 = W.levels[1]
    # Transformers of the substation: the bus runs behind them, the trunk under them.
    xfmrs = W.find(1, "xfmr_on")
    for c in xfmrs:
        turn_key(L1, c, "xfmr_on", 1)
    inv = W.find(1, "inverter_on")[0]
    turn_key(L1, inv, "inverter_on", 8)
    behind = (inv[0] + 1, inv[1])
    W.net("solar", "dc")
    for c in [behind] + W.find(1, "solarctl")[::-1]:
        W.route("solar", 1, c)
    W.net("bus", "lv")
    for c in [inv] + W.find(1, "smes_live", "Power Storage") + [(x, y - 1) for x, y in xfmrs] + W.find(1, "vessel") + W.find(1, "turbine_on"):
        W.route("bus", 1, c)
    trunk = []
    backup(W, 1, "Auxiliary Power", trunk)
    for z in (2, 4):
        for area in sorted({a.split(" - ", 1)[1] for a in W.levels[z].area.values() if "Backup Batteries" in a}):
            backup(W, z, area, trunk)
    steam_line(W)
    # The trunk: a ring round each maintenance level, then every feeder and panel.
    W.net("trunk", "mv")
    ends, risers = W.nets["trunk"][1], W.nets["trunk"][2]
    for z in (2, 4):
        run = W.levels[z].cable_run
        corner = [min(run, key=lambda c: abs(c[0] - x) + abs(c[1] - y)) for x, y in ((21, 60), (107, 60), (107, 38), (21, 38))]
        for i, c in enumerate(corner):
            W.route("trunk", z, corner[(i + 1) % 4], start=c)
    laid = []
    for z, trunks in ((1, (2,)), (2, (2,)), (3, (2, 4)), (4, (4,)), (5, (4,))):
        L = W.levels[z]
        for c, wall in W.panels(L, trunks):
            L.objs[c].append(("dpanel", wall))
            laid.append((z, c, W.over(c, trunks)))
    laid.sort(key=lambda row: not row[2])
    ties = 0
    for z, c, up in laid:
        if not up:
            W.route("trunk", z, c)  # out past the maintenance level: from the nearest riser, under this deck's floor
        elif z not in up:
            # Two of Deck 2's risers go on through to the other maintenance level and join the two rings.
            for t in up if len(up) > 1 and ties < 2 and (ties == 0 or c[0] > 64) else up[:1]:
                W.route("trunk", t, c)
                risers.add((t, *c))
            ties += z == 3 and len(up) > 1 and (ties == 0 or c[0] > 64)
            ends.setdefault((z, *c), set())
            risers.add((z, *c))
        else:
            W.route("trunk", z, c)
    # The feeders: the substation's three transformers, the auxiliary room's and each backup battery room's.
    first = xfmrs[0]
    for z, c in [(1, first)] + trunk:
        if z != 1:
            W.route("trunk", z, c)
            continue
        ends.setdefault((1, *c), set())
        if not W.over(c, (2,)):
            raise SystemExit(f"wiring: no riser room over the transformer at {c}")
        W.route("trunk", 2, c)
        risers |= {(1, *c), (2, *c)}
    for c in xfmrs[1:]:
        W.route("trunk", 1, c, start=first, avoid={(x, y - 1) for x, y in xfmrs})
    W.check()
    W.lay()
    return {n: len(e) for n, (_k, e, _r) in W.nets.items()} | {"panels": len(laid)}
