"""The jobs behind the ways of ways.py that are no hand recipe: at the rock face, the fire, the kiln, the furnace and the anvil.

Each takes this turn's Works (maker.py), the way and how many goes of it, and answers the next step. What a job
needs is on her, beside her or at the shop when it is called; the job carries it to where it is worked.
"""
import math
import time

import goods
import lands
import prerequisites
import scripts
import ways
from maker import DONE, JOBS, LATER, PILE, SEEN, Hands, click, much
from ways import fits

UNDERGROUND = "/turf/floor/dirt/underground"
SPOILS = ("/obj/item/stack/ore/", "/obj/item/stack/material/stone")  # what a pickaxe brings down
WALL_TIME, FLOOR_TIME = 200, 240  # seconds one stroke of work at the rock may take with a poor pickaxe
LOADS, REST = 6, 1200  # loads a seam gives, and the seconds until it gives one again
STUBBORN = 3  # times a rock is worked in vain before she lets it be


def job(name):
    def register(function):
        JOBS[name] = function
        return function
    return register


def flag(row, key):
    return prerequisites.flag((row or {}).get(key)) is True


# Gathering ------------------------------------------------------------------------------------------------------


def _off(work, way, also=()):
    """Set out for a trip: what she needs not carry stays at the shop."""
    work.memo["trip"] = way.makes
    return work.lay_down((way.makes,) + way.tools + tuple(also))


@job("wood")
def wood(work, way, runs):
    step = _off(work, way)
    return scripts.wood(work.sit, scripts.amount(work.me, "log") + runs) if step == DONE else step


@job("leaves")
def leaves(work, way, runs):
    step = _off(work, way)
    return scripts.leaves(work.sit, scripts.amount(work.me, "leaf") + runs) if step == DONE else step


@job("clay")
def clay(work, way, runs):
    step = _off(work, way, (ways.SHOVEL,))
    return goods.clay(work.sit, goods.count(work.me, goods.CLAY) + runs) if step == DONE else step


@job("planks")
def planks(work, way, runs):
    if not work.on_her(ways.LOG) and not work.lying(ways.LOG, reach=4):
        return work.walk(work.shop) if work.shop and not work.at_shop else None
    return goods.planks(work.sit, runs * 2)


@job("axe")
def axe(work, way, runs):
    return scripts.axe(work.sit, another=True)


@job("twine")
def twine(work, way, runs):
    if scripts.amount(work.me, "grass cutting") >= 2:
        return [{"do": "twist_twine", "target": 0}]
    grass = work.sit.nearest(work.sit.kit.skill_targets["cut_grass"][0])
    return [{"do": "cut_grass", "target": grass["ref"]}] if grass else scripts.explore(work.sit)


@job("twist")
def twist(work, way, runs):
    return goods.rope(work.sit, runs)


@job("hunt")
def hunt(work, way, runs):
    return scripts.big_game(work.sit)


@job("sift")
def sift(work, way, runs):
    """One unit in three minutes from bare earth, in two with a sieve in the hand."""
    if not scripts._siftable(work.sit.observation.get("here")):
        return goods.stone(work.sit, runs)
    if not way.tools:
        return [dict(scripts.SIFT_STONE, choose=way.recipe)]
    if not work.at_hand([(way.tools[0], 1)]):
        return work.walk(work.shop) if work.shop and not work.at_shop else None
    hands = Hands(work)
    if work.grip(hands, way.tools[0], 1):
        hands.do({"do": "use", "choose": way.recipe})
    return work.work(hands, f"sift {way.recipe}", patience=270, way=way)


# Mining ----------------------------------------------------------------------------------------------------------


def _faces(work):
    """Rock and mined-out floor in view, nearest first: (tiles away, row, place). Rock that would cave in is left out."""
    faces = []
    given_up = work.memo.setdefault("rock", {})
    for row in work.sit.observation.get("terrain") or []:
        if not isinstance(row, dict) or scripts._distance(row) >= 99 or row.get("ref") in work.sit.ignored:
            continue
        place = work.place(row)
        kind = str(row.get("type", ""))
        solid = kind.startswith(UNDERGROUND) and not kind.startswith(UNDERGROUND + "/empty")
        if solid and not flag(row, "safe_to_mine") or not solid and not row.get("bedrock") and not row.get("seam"):
            continue
        if given_up.get(f"{place[0]},{place[1]}", 0) < STUBBORN:
            faces.append((scripts._distance(row), row, place))
    return sorted(faces, key=lambda face: face[0])


def _spent(work, place):
    """True for a seam she has emptied lately."""
    loads, last = work.memo.setdefault("seams", {}).get(f"{place[0]},{place[1]}", (0, 0))
    return loads >= LOADS and time.time() - last < REST


def _strike(work, way, row, place, patience):
    """Pick up what the last stroke brought down, then the next stroke, in one go."""
    hands = Hands(work)
    spoils = [loose for loose in work.loose if str(loose.get("type", "")).startswith(SPOILS) and work.off(loose, work.here) <= 1]
    pick = next((item for item in (hands.active, hands.other) if isinstance(item, dict) and fits(item.get("type"), ways.PICKAXE)), None)
    for loose in spoils[:8]:
        if (loose.get("size") or 4) > hands.room and not any(mine.get("type") == loose.get("type") for mine in work.mine):
            continue
        if hands.active is pick and pick:
            hands.swap()
        hands.put_away()
        hands.do(click(loose["ref"])).do({"do": "equip"})
        hands.room -= loose.get("size") or 4
    if not work.grip(hands, ways.PICKAXE, 1):
        return None
    hands.do(click(row["ref"]))
    name = f"{place[0]},{place[1]}"
    if row.get("seam"):
        loads, last = work.memo.setdefault("seams", {}).get(name, (0, 0))
        work.memo["seams"][name] = (1 if time.time() - last > REST else loads + 1, time.time())
    else:
        worked = work.memo.setdefault("rock", {})
        worked[name] = worked.get(name, 0) + (0 if row.get("bedrock") else 1)
    return work.work(hands, f"mine at {name}", patience=patience, way=way)


def _full(work):
    """True when the bag takes no more ore."""
    return work.room() < 2 and any(str(row.get("type", "")).startswith(SPOILS) for row in work.mine)


def _to_rock(work):
    """The way to the nearest rock face on the land's map, or a look round where there is no map."""
    gone = {tuple(tile) for tile in work.memo.setdefault("no_rock", [])}
    region = prerequisites.fields(work.sit.observation, "memory_identity").get("region")
    tile = lands.nearest_rock(region, work.here, gone)
    if not tile:
        return scripts.explore(work.sit)
    if scripts.away(work.here, (*tile, work.here[2])) <= 2:
        work.memo["no_rock"] = [list(place) for place in gone][-200:] + [list(tile)]  # mined out, or nothing safe to work
        return _to_rock(work)
    return work.walk((*tile, work.here[2]), 1)


@job("mine")
def mine(work, way, runs):
    """Ore out of the rock. A seam that shows it is worked first; what else comes down is taken along."""
    if (step := _off(work, way)) != DONE:
        return step
    if not work.on_her(ways.PICKAXE):
        return _carry(work, ways.PICKAXE)
    if _full(work):
        return work.walk(work.shop) if work.shop else None
    seams = [face for face in _faces(work) if face[1].get("seam") and way.recipe in str(face[1]["seam"]) and not _spent(work, face[2])]
    walls = [face for face in _faces(work) if str(face[1].get("type", "")).startswith(UNDERGROUND)]
    if not seams and not walls:
        return _to_rock(work)
    distance, row, place = (seams or walls)[0]
    if distance > 1:
        return work.walk(place, 1)
    return _strike(work, way, row, place, FLOOR_TIME if row.get("seam") else WALL_TIME)


@job("quarry")
def quarry(work, way, runs):
    """Stone out of the mined-out floor, which never runs out, or out of the rock."""
    if (step := _off(work, way)) != DONE:
        return step
    if not work.on_her(ways.PICKAXE):
        return _carry(work, ways.PICKAXE)
    if _full(work):
        return work.walk(work.shop) if work.shop else None
    faces = _faces(work)
    floor = [face for face in faces if face[1].get("bedrock")]
    faces = floor or [face for face in faces if not face[1].get("seam")]
    if not faces:
        return _to_rock(work)
    distance, row, place = faces[0]
    if distance > 1:
        return work.walk(place, 1)
    return _strike(work, way, row, place, FLOOR_TIME)


def _carry(work, key):
    """Take one thing from the shop along."""
    return work.bring([(key, 1)], (0, 0, 0)) if work.shop else None


# Fires -----------------------------------------------------------------------------------------------------------


def _at(work, station):
    """(what stands there, None) once she is beside a station of hers, or (None, the way to it)."""
    found = work.standing(station)
    if not found:
        return None, None
    kind, place = found
    if (step := work.beside(place)) != DONE:
        return None, step
    row = work.row_at(place, station)
    if not row:
        work.memo.get("stands", {}).pop(kind, None)  # it is gone
    return row, None


def _wait(work, row, makes, count, seconds):
    """Remember a fire of hers, so nothing it is making is gathered for again."""
    fires = [fire for fire in work.memo.setdefault("fires", []) if tuple(fire["at"]) != work.place(row)]
    work.memo["fires"] = fires + [{"at": list(work.place(row)), "makes": makes, "count": count, "until": time.time() + seconds}]


@job("fire")
def fire(work, way, runs):
    """Clay ware and sand go into a campfire and come out fired within a minute or two."""
    ware = way.takes[0][0]
    row, step = _at(work, ways.CAMPFIRE)
    if not row:
        return step
    count = min(runs, 1 if ware.startswith(ways.WARE) else PILE)
    needs = [(ware, count)] + ([(ways.LOG, 1)] if (row.get("fuel") or 0) < 1 else [])
    if (step := work.bring(needs, work.here)) != DONE:
        return step
    hands = Hands(work)
    if (row.get("fuel") or 0) < 1:
        if not work.grip(hands, ways.LOG, 1, exactly=True):
            return work.work(hands, "take a log", way=way)
        hands.do(click(row["ref"]))
        hands.active = None
    if not work.grip(hands, ware, count, exactly=True):
        return work.work(hands, "take what is to be fired", way=way)
    hands.do(click(row["ref"]))
    hands.active = None
    if not flag(row, "lit"):
        hands.do(click(row["ref"]))
    _wait(work, row, way.makes, count, 100)
    return work.work(hands, f"fire {ware.rsplit('/', 1)[-1]}", way=way)


# What each burning job loads: the station, the least and the most of the load, the fuel, what one unit of it is worth,
# the fuel a load wants, and the seconds it burns.
BURNS = {
    "clamp": (ways.CLAMP, 2, 20, None, 0, lambda load: 0, 300),
    "bloomery": (ways.BLOOMERY, 1, PILE, ways.LOG, 1, lambda load: 2 + load, 60),
    "carburizing pot": (ways.CARBURIZING_POT, 1, 10, ways.CHARCOAL, 1, lambda load: load + 4, 600),
    "cementation": (ways.CEMENTATION, 5, 30, ways.CHARCOAL, 2, lambda load: 6 + 2 * load, 900),
}


@job("burn")
def burn(work, way, runs):
    """Load a clamp, a furnace or a pot, give it fuel and light it. It works alone from then on."""
    station, least, most, fuel, worth, wants, seconds = BURNS[way.recipe]
    row, step = _at(work, station)
    if not row:
        return step
    stuff, each = way.takes[0]
    if flag(row, "lit"):
        _wait(work, row, way.makes, max(1, row.get("charge") or 1), 60 * (row.get("minutes_left") or 1))
        work.waits = True
        return LATER
    load = max(least, min(most, math.ceil(runs * each)))
    charge = math.floor(row.get("charge") or 0)
    missing = max(0, load - charge)
    logs = max(0, math.ceil((wants(max(load, charge)) - (row.get("fuel") or 0)) / worth)) if fuel else 0
    needs = [(stuff, missing)] * bool(missing) + [(fuel, logs)] * bool(logs)
    if (step := work.get_all(needs)) != DONE:
        return step
    if (step := work.bring(needs, work.here)) != DONE:
        return step
    hands = Hands(work)
    for key, count in needs:
        if not work.grip(hands, key, count, exactly=True):
            return work.work(hands, f"take {key.rsplit('/', 1)[-1]}", way=way)
        hands.do(click(row["ref"]))
        hands.active = None
    hands.empty().do(click(row["ref"]))
    _wait(work, row, way.makes, max(1, math.floor(max(load, charge) / each)), seconds)
    return work.work(hands, f"light the {way.recipe}", patience=60, way=way)


# The anvil -------------------------------------------------------------------------------------------------------


@job("hammer")
def hammer(work, way, runs):
    """Sponge iron beaten into bars, the whole pile at one go."""
    row, step = _at(work, way.stations[0])
    if not row:
        return step
    if (step := work.bring([(way.takes[0][0], 1)], work.here)) != DONE:
        return step
    hands = Hands(work)
    if not work.grip(hands, way.takes[0][0], 1):
        return work.work(hands, "take the sponge iron", way=way)
    hands.do(click(row["ref"]))
    work.attempt(way)
    return work.work(hands, "hammer sponge iron", patience=180, way=way)


def _option(work, wanted):
    """The full line of a menu that begins with a piece's name and cost: some end in a hint."""
    for prompt in work.sit.observation.get("prompts") or []:
        for option in (prompt.get("choices") or prompt.get("options") or []) if isinstance(prompt, dict) else []:
            if str(option).lower().startswith(wanted.lower()):
                work.memo.setdefault("lines", {})[wanted] = str(option)[:64]
    return work.memo.get("lines", {}).get(wanted, wanted)


@job("forge")
def forge(work, way, runs):
    """A piece from bars: the anvil asks for the kind of thing, then for the thing."""
    metal, units = way.takes[0]
    kind, piece = way.recipe.split("|")
    row, step = _at(work, way.stations[0])
    if not row:
        return step
    if (step := work.bring([(metal, math.ceil(units))], work.here)) != DONE:
        return step
    hands = Hands(work)
    if not work.grip(hands, metal, math.ceil(units)):
        return work.work(hands, "gather the bars in one pile", way=way)
    hands.do(click(row["ref"], choose=[kind, _option(work, piece)]))
    work.attempt(way)
    return work.work(hands, f"forge {piece}", patience=120, way=way)


@job("toolsmith")
def toolsmith(work, way, runs):
    """A tool from bars and a log at the toolsmith's bench, which wants an anvil at its side."""
    row, step = _at(work, ways.TOOLSMITH)
    if not row:
        return step
    needs = [(key, math.ceil(each)) for key, each in way.takes]
    if (step := work.bring(needs, work.here)) != DONE:
        return step
    hands = Hands(work)
    for key, count in needs:
        if not work.grip(hands, key, count, exactly=True):
            return work.work(hands, f"take {key.rsplit('/', 1)[-1]}", way=way)
        hands.do(click(row["ref"]))
        hands.active = None
    hands.empty().do(click(row["ref"], choose=["Select recipe", way.recipe])).do(click(row["ref"], choose="Make tools"))
    work.attempt(way)
    return work.work(hands, f"make a {way.recipe.lower()} at the toolsmith's bench", patience=120, way=way)


@job("fit")
def fit(work, way, runs):
    """A handle fitted to a tool's head: the head in one hand, the handle in the other. A stone or bone head is lashed as well."""
    needs = [(key, 1) for key, _ in way.takes]
    if not work.at_hand(needs):
        return work.walk(work.shop) if work.shop and not work.at_shop else None
    head, handle = way.takes[0][0], way.takes[1][0]
    hands = Hands(work)
    held = lambda row, key: isinstance(row, dict) and fits(row.get("type"), key, row.get("name") or "")  # noqa: E731
    if held(hands.other, handle) and held(hands.active, head):
        hands.swap()
    if not held(hands.other, head):
        if not held(hands.active, head) and not work.grip(hands, head, 1):
            return None
        hands.swap()
    if not held(hands.active, handle) and not work.grip(hands, handle, 1):
        return None
    if not hands.other.get("ref"):
        return work.work(hands, "take the head and the handle", way=way)
    hands.do(click(hands.other["ref"]))
    work.attempt(way)
    return work.work(hands, f"fit a handle to the {head.rsplit('/', 1)[-1]}", patience=60, way=way)


# Casting ---------------------------------------------------------------------------------------------------------

METALS = {"copper": (("copper", 1),), "tin": (("tin", 1),), "zinc": (("zinc", 1),), "lead": (("lead", 1),), "silver": (("silver", 1),), "gold": (("gold", 1),),
          "bronze": (("copper", 1), ("tin", 1)), "brass": (("copper", 1), ("zinc", 1))}
PIECES = {ways.HEAD + "pickaxe": (3, None), ways.HEAD + "shovel": (2, None), ways.HEAD + "axehead/hatchet": (3, ["axes", "Hatchet Head"])}


@job("cast")
def cast(work, way, runs):
    """Ore melted in a pot in the kiln, poured into a mold, and the piece worked out of the mold on the anvil."""
    metal, mold = way.recipe, way.tools[1]
    units, menu = PIECES.get(way.makes, (0, None))
    units = units or min(runs, PILE)
    kiln, step = _at(work, way.stations[0])
    vessels = [row for row in work.mine + work.loose if fits(row.get("type"), "vessel") and (row in work.mine or work.off(row, work.here) <= SEEN)]
    molds = [row for row in work.mine + work.loose if fits(row.get("type"), mold) and (row in work.mine or work.off(row, work.here) <= SEEN)]
    filled = next((row for row in molds if prerequisites.fields(row, "molten").get("metal") == metal), None)
    melted = next((row for row in vessels if prerequisites.fields(row, "molten").get("metal") == metal), None)
    if filled and (filled["molten"].get("units") or 0) >= (units if menu or way.makes in PIECES else 1):
        return _work_mold(work, way, filled, menu)
    if melted:
        return _pour(work, way, melted, molds)
    if not kiln:
        return step
    if flag(kiln, "lit"):
        return LATER
    return _melt(work, way, kiln, vessels, metal, units)


def _work_mold(work, way, filled, menu):
    row, step = _at(work, way.stations[1])
    if not row:
        return step
    hands = Hands(work)
    if work.off(filled, work.here) > 1 if filled.get("ref") and "dx" in filled else False:
        return work.pick_up(filled)
    hands.take(filled)
    hands.do(click(row["ref"], **({"choose": menu} if menu else {})))
    work.attempt(way)
    return work.work(hands, "work the metal out of the mold", patience=120, way=way)


def _pour(work, way, melted, molds):
    """The melt goes from the pot into the mold: pot in one hand, mold in the other."""
    mold = next((row for row in molds if not row.get("molten")), None) or next(iter(molds), None)
    if not mold:
        return work.walk(work.shop) if work.shop and not work.at_shop else None
    for row in (melted, mold):
        if "dx" in row and work.off(row, work.here) > 1:
            return work.pick_up(row)
    hands = Hands(work)
    hands.take(mold)
    hands.swap()
    hands.take(melted)
    if not mold.get("ref"):
        return work.work(hands, "take pot and mold", way=way)
    hands.do(click(mold["ref"]))
    return work.work(hands, "pour the metal", patience=40, way=way)


def _melt(work, way, kiln, vessels, metal, units):
    """Load the pot with ore, put it into the kiln with fuel, and light it."""
    pot = max(vessels, key=lambda row: (bool(row.get("raw")), row.get("room") or 0), default=None)
    if not pot:
        return work.walk(work.shop) if work.shop and not work.at_shop else None
    if "dx" in pot and work.off(pot, work.here) > 1:
        return work.pick_up(pot)
    raw = pot.get("raw") or {}
    space = (pot.get("room") or 0) + sum(raw.values())
    share = min(units, math.floor(space / len(METALS[metal])))
    hands = Hands(work)
    for ore, _ in METALS[metal]:
        if (missing := share - math.floor(raw.get(ore) or 0)) > 0:
            key = ways.ORE + ore
            if (step := work.bring([(key, missing)], work.here)) != DONE:
                return step
            # The ore is poured into the pot out of the other hand.
            hands.take(pot)
            hands.swap()
            if not work.grip(hands, key, missing, exactly=True):
                return work.work(hands, f"take {ore} ore", way=way)
            if not pot.get("ref"):
                return work.work(hands, "take the pot", way=way)
            hands.do(click(pot["ref"]))
            hands.active = None
            return work.work(hands, f"fill the pot with {ore} ore", way=way)
    logs = max(0, math.ceil((kiln.get("fuel_needed") or 2) + 3 - (kiln.get("fuel") or 0)))
    if logs:
        if (step := work.get_all([(ways.LOG, logs)])) != DONE or (step := work.bring([(ways.LOG, logs)], work.here)) != DONE:
            return step
        if not work.grip(hands, ways.LOG, logs, exactly=True):
            return work.work(hands, "take logs", way=way)
        hands.do(click(kiln["ref"]))
        hands.active = None
    hands.take(pot)
    hands.do(click(kiln["ref"]))
    hands.active = None
    hands.empty().do(click(kiln["ref"]))
    return work.work(hands, f"melt {metal}", patience=60, way=way)
