"""The jobs behind the ways of ways.py that are no hand recipe: at the rock face, the fire, the kiln, the furnace and the anvil.

Each takes this turn's Works (maker.py), the way and how many goes of it, and answers the next step. What a job needs is
on her or at the shop by then; the job carries it to where it is worked.
"""
import math
import time

import deep_mine
import engines
import goods
import lands
import leatherwork
import maker
import prerequisites
import scripts
import ways
from maker import DONE, JOBS, LATER, PILE, SEEN, UNDERWAY, Hands, click, flag, short
from ways import fits

UNDERGROUND = "/turf/floor/dirt/underground"
SPOILS = ("/obj/item/stack/ore/", "/obj/item/stack/material/stone")  # what a pickaxe brings down
STROKE = 240  # seconds one stroke of work at the rock may take with a poor pickaxe
LOADS, REST = 6, 1200  # loads a seam gives, and the seconds until it gives one again
STUBBORN = 3  # times a rock or a tree is worked in vain before she lets it be
HAUL = 3.0  # logs that what lies in her mine must be worth before she goes down for it alone


def job(name):
    def register(function):
        JOBS[name] = function
        return function
    return register


# Gathering ------------------------------------------------------------------------------------------------------


def _trip(work, way, also=()):
    """Set out to gather: what she needs not carry stays at the shop, and the tools come along. DONE once she is ready."""
    tools = way.tools + tuple(tool for tool in also if work.have(tool))
    if (work.memo.get("trip") or [""])[0] != way.makes:
        if work.shop and work.needless(tools) and (step := work.walk(work.shop)) not in (DONE, None):
            return step
        work.memo["trip"] = [way.makes, maker.BATCH.get(way.makes, 0)]
    if way.how in ("sift", "haul"):  # sifting is far too slow to bring home more than is wanted, whatever she set out with before
        work.memo["trip"][1] = 0
    if (step := work.lay_down(tools)) != DONE:
        return step
    lacking = [(tool, 1) for tool in tools if not work.on_her(tool)]
    return work.load(lacking) if lacking else DONE


@job("wood")
def wood(work, way, runs):
    if (step := _trip(work, way)) != DONE:
        return step
    tried, is_tree = work.memo.setdefault("trees", {}), work.sit.kit.skill_targets["chop"][0]
    tree = work.sit.nearest(lambda row: is_tree(row) and tried.get(row["ref"], 0) < STUBBORN)
    if not tree:
        return scripts.explore(work.sit)
    work.memo["trees"] = dict(list(tried.items())[-20:], **{tree["ref"]: tried.get(tree["ref"], 0) + 1})  # a current carries her off from some
    return [{"do": "chop", "target": tree["ref"]}]


@job("leaves")
def leaves(work, way, runs):
    """Bundles off a leafy branch, or a branch off a tree."""
    if (step := _trip(work, way)) != DONE:
        return step
    leafy = work.sit.nearest(lambda row: row.get("branch") == "leafy")
    if leafy:
        return [{"do": "pick_leaves", "target": leafy["ref"]}]
    tree = work.sit.nearest(lambda row: row.get("branches") not in (None, 0, False))
    return [{"do": "break_branch", "target": tree["ref"]}] if tree else scripts.explore(work.sit)


@job("clay")
def clay(work, way, runs):
    step = _trip(work, way)
    return goods.clay(work.sit, goods.count(work.me, goods.CLAY) + runs) if step == DONE else step


@job("planks")
def planks(work, way, runs):
    if work.shop and not work.at_shop:
        return work.walk(work.shop)
    return goods.planks(work.sit, runs * 2)


@job("axe")
def axe(work, way, runs):
    return scripts.axe(work.sit, another=True, knapped=way.makes == ways.HAND_AXE)


@job("twine")
def twine(work, way, runs):
    if scripts.amount(work.me, "grass cutting") >= 2:
        return [{"do": "twist_twine", "target": 0}]
    if (step := scripts.flint(work.sit)) != DONE:
        return step
    grass = work.sit.nearest(work.sit.kit.skill_targets["cut_grass"][0])
    return [{"do": "cut_grass", "target": grass["ref"]}] if grass else scripts.explore(work.sit)


@job("twist")
def twist(work, way, runs):
    return goods.rope(work.sit, runs)


@job("tear")
def tear(work, way, runs):
    """A garment of leaves torn into strips: they come into her hand."""
    garment, hands = way.takes[0][0], Hands(work)
    if not work.at_hand(garment):
        return work.walk(work.shop) if work.shop and not work.at_shop else None
    if not work.grip(hands, garment):
        return None
    work.attempt(way)
    return work.work(hands.use_up({"do": "use", "alternate": True}), "tear up leaves for rags", patience=30)


@job("hunt")
def hunt(work, way, runs):
    return scripts.big_game(work.sit)


@job("sift")
def sift(work, way, runs):
    """One unit in three minutes from bare earth, in two with a sieve in the hand."""
    if (step := _trip(work, way)) != DONE:
        return step
    if not scripts._siftable(work.sit.observation.get("here")):
        earth = work.memo.get("earth")
        if earth and scripts.away(work.here, earth) and (step := work.walk(tuple(earth))) not in (None, DONE):
            return step
        work.memo.pop("earth", None)
        return goods.stone(work.sit, runs)  # the way to bare earth
    work.memo["earth"] = list(work.here)
    if not way.tools:
        return [dict(scripts.SIFT_STONE, choose=way.recipe)]
    hands = Hands(work)
    if work.grip(hands, way.tools[0]):
        hands.do({"do": "use", "choose": way.recipe})
    return work.work(hands, f"sift {way.recipe}", patience=270)


# Mining ----------------------------------------------------------------------------------------------------------


def _faces(work):
    """Rock and mined-out floor in view, nearest first: (tiles away, row, place). Rock that would cave in is left out."""
    faces, given_up = [], work.memo.setdefault("rock", {})
    for row in work.sit.observation.get("terrain") or []:
        if not isinstance(row, dict) or scripts._distance(row) >= 99 or row.get("ref") in work.sit.ignored:
            continue
        place, kind = work.place(row), str(row.get("type", ""))
        opened = row.get("bedrock") or row.get("seam")
        solid = not opened and kind.startswith(UNDERGROUND) and not kind.startswith(UNDERGROUND + "/empty")
        if opened or solid and flag(row, "safe_to_mine"):
            if given_up.get(_name(place), 0) < STUBBORN:
                faces.append((scripts._distance(row), dict(row, solid=solid), place))
    return sorted(faces, key=lambda face: (face[0], not work.reaches(work.here, face[2])))


def _name(place):
    return f"{place[0]},{place[1]}"


def _spent(work, place):
    """True for a seam she has emptied lately."""
    loads, last = work.memo.setdefault("seams", {}).get(_name(place), (0, 0))
    return loads >= LOADS and time.time() - last < REST


def _strike(work, row, place):
    """Pick up what the last stroke brought down, then the next stroke, in one go."""
    hands = Hands(work)
    pick = next((item for item in (hands.active, hands.other) if isinstance(item, dict) and fits(item.get("type"), ways.PICKAXE)), None)
    carried = set()
    for loose in [loose for loose in work.loose if str(loose.get("type", "")).startswith(SPOILS) and work.off(loose, work.here) <= 1][:8]:
        size = 0 if loose["type"] in carried else work.takes_up(loose)
        if size > hands.room:
            continue
        if pick and hands.active is pick:
            hands.swap()
        hands.put_away().do(click(loose["ref"], soft=True)).use_up({"do": "equip", "soft": True})
        hands.room -= size
        carried.add(loose["type"])
    if not work.grip(hands, ways.PICKAXE):
        return None
    hands.do(click(row["ref"]))
    name = _name(place)
    if row.get("seam"):
        loads, last = work.memo.setdefault("seams", {}).get(name, (0, 0))
        work.memo["seams"][name] = (1 if time.time() - last > REST else loads + 1, time.time())
    elif not row.get("bedrock"):
        worked = work.memo.setdefault("rock", {})
        worked[name] = worked.get(name, 0) + 1
    return work.work(hands, f"mine at {name}", patience=STROKE)


def _full(work):
    """True when the bag takes no more of what the rock gives."""
    return work.room() < 2 and any(str(row.get("type", "")).startswith(SPOILS) for row in work.bag)


def _region(work):
    return prerequisites.fields(work.sit.observation, "memory_identity").get("region")


def _to_nearest(work, tiles, gone):
    """The way to the nearest of these tiles of the land's map, or None when there is none left. gone names her list of those that were no use."""
    left_out = {tuple(tile) for tile in work.memo.get(gone) or []}
    while tile := lands.nearest(tiles, work.here, left_out):
        place = (*tile, work.here[2])
        step = work.walk(place, 1) if scripts.away(work.here, place) > 2 else None
        if step is not None:
            return step
        left_out.add(tile)  # it is not there any more, or there is no way to it
        work.memo[gone] = ([list(place) for place in work.memo.get(gone) or []] + [list(tile)])[-300:]
    return None


def _to_rock(work):
    """The way to the nearest rock face on the land's map, or a look round where there is no map."""
    return _to_nearest(work, lands.rock(_region(work)), "no_rock") or scripts.explore(work.sit)


def _at_rock(work, way, faces):
    """Work the first of these faces, or go where there is one."""
    if _full(work):
        return work.go_home() if work.shop else None
    # A look lists one rock of each kind, so the one she walked up to may not be on the list now.
    goal = work.memo.pop("face", None)
    if goal and work.reaches(work.here, tuple(goal["at"])) and scripts.away(work.here, goal["at"]) == 1:
        return _strike(work, goal["row"], tuple(goal["at"]))
    if not faces:
        return _to_rock(work)
    _, row, place = faces[0]
    if (step := work.beside(place)) not in (DONE, None):
        work.memo["face"] = {"at": list(place), "row": {key: row[key] for key in ("ref", "seam", "bedrock") if row.get(key)}}
        return step
    if step is None or not work.reaches(work.here, place):  # walled in on every side
        work.memo["rock"][_name(place)] = STUBBORN
        return _at_rock(work, way, faces[1:])
    return _strike(work, row, place)


def _beneath(work, way, runs):
    """The next step into the mine under her shop, None on a land where she can dig none.

    She takes the pickaxe that pays for so much of it. What a better pickaxe is made of she digs with the one she has."""
    pick = deep_mine.opens(work) and (deep_mine.finest(work) if work.equipping else deep_mine.pickaxe(work, way, runs))
    if not pick:
        return None
    way, spade = way._replace(tools=(pick,)), (ways.SHOVEL,) * deep_mine.in_earth(work)
    before, work.equipping = work.equipping, True
    step = work.get_all([(tool, 1) for tool in way.tools + spade], 1)
    work.equipping = before
    if step != DONE or (step := _trip(work, way, spade)) != DONE:
        return step
    return work.go_home() if _full(work) else deep_mine.go_down(work, way, runs)


def _haul(work, key, count):
    """The next step down into her mine for what she left lying there, which takes no pickaxe. None when it isn't worth the way."""
    lies = 0 if work.storey else deep_mine.lies(work, key)
    if not lies or min(count, lies) * (work.price(key) or 0) < HAUL:
        return None
    way = ways.Way(key, (), how="haul")
    if (step := _trip(work, way)) != DONE:
        return step
    return work.go_home() if _full(work) else deep_mine.go_down(work, way, min(lies, max(count, maker.BATCH.get(key, 0))))


maker.STORES.append((deep_mine.lies, _haul))


@job("mine")
def mine(work, way, runs):
    """Ore out of the rock. A seam that shows it is worked first; what else comes down is taken along."""
    if (step := _beneath(work, way, runs)) is not None:
        return step
    if (step := _trip(work, way)) != DONE:
        return step
    faces = _faces(work)
    seams = [face for face in faces if way.recipe in str(face[1].get("seam") or "").lower() and not _spent(work, face[2])]
    return _at_rock(work, way, seams or [face for face in faces if face[1]["solid"]])


@job("quarry")
def quarry(work, way, runs):
    """Stone out of the mine under her shop, out of the mined-out floor, which never runs out, or out of the rock."""
    if (step := _beneath(work, way, runs)) is not None:
        return step
    if (step := _trip(work, way)) != DONE:
        return step
    faces = _faces(work)
    return _at_rock(work, way, [face for face in faces if face[1].get("bedrock") and not face[1].get("seam")] or [face for face in faces if face[1]["solid"]])


# Fires -----------------------------------------------------------------------------------------------------------


@job("fire")
def fire(work, way, runs):
    """Clay ware and sand go into a campfire and come out fired within a minute or two."""
    ware = way.takes[0][0]
    count = 1 if ware.startswith(ways.WARE) else min(runs, PILE)
    row, step = work.at_station(ways.CAMPFIRE, [(ware, count), (ways.LOG, 1)])
    if not row:
        return step
    low = (row.get("fuel") or 0) < 1
    needs = [(ware, count)] + [(ways.LOG, 1)] * low
    if (step := work.set_out(needs)) != DONE:
        return step
    hands = Hands(work)
    for key, amount in reversed(needs):
        if not work.grip(hands, key, amount, exactly=True):
            return work.work(hands, f"take {short(key)}")
        hands.use_up(click(row["ref"]))
    if not flag(row, "lit"):
        hands.empty().do(click(row["ref"]))
    work.lit(row, way, way.makes, count, 100)
    return work.work(hands, f"fire {short(ware)}")


# What each burning job loads: the station, the least and the most of the load, the fuel, what one unit of it is worth,
# the fuel a load wants, and the seconds it burns.
BURNS = {
    "clamp": (ways.CLAMP, 2, 20, None, 0, lambda load: 0, 300),
    "bloomery": (ways.BLOOMERY, 1, 40, ways.LOG, 1, lambda load: 2 + load, 60),
    "carburizing pot": (ways.CARBURIZING_POT, 1, 10, ways.CHARCOAL, 1, lambda load: load + 4, 600),
    "cementation": (ways.CEMENTATION, 5, 30, ways.CHARCOAL, 2, lambda load: 6 + 2 * load, 900),
}


@job("burn")
def burn(work, way, runs):
    """Load a clamp, a furnace or a pot, give it fuel and light it. It works alone from then on."""
    station, least, most, fuel, worth, wants, seconds = BURNS[way.recipe]
    stuff, each = way.takes[0]
    found = work.standing(station)
    row = work.row_at(found[1], station) if found else None  # what is in it already shows only from near
    charge = math.floor((row or {}).get("charge") or 0)
    load = max(least, charge, min(most, math.ceil(runs * each)))
    if flag(row, "lit"):
        work.lit(row, way, way.makes, max(1, math.floor(charge / each)), 60 * (row.get("minutes_left") or 1))
        return LATER
    logs = max(0, math.ceil((wants(load) - ((row or {}).get("fuel") or 0)) / worth)) if fuel else 0
    needs = [(stuff, load - charge)] * (load > charge) + [(fuel, logs)] * bool(logs)
    if (step := work.get_all(needs)) != DONE:
        return step
    row, step = work.at_station(station, needs)
    if not row:
        return step
    if (step := work.set_out(needs)) != DONE:
        return step
    hands = Hands(work)
    for key, count in needs:
        if not work.grip(hands, key, count, exactly=True):
            return work.work(hands, f"take {short(key)}")
        hands.use_up(click(row["ref"]))
    hands.empty().do(click(row["ref"]))
    work.lit(row, way, way.makes, max(1, math.floor(load / each)), seconds)
    return work.work(hands, f"light the {way.recipe}", patience=60)


maker.ROUNDS.update({name: max(1, math.floor(most / each)) for name, most, each in (("clamp", 20, 2), ("bloomery", 40, 1), ("carburizing pot", 10, 1.25), ("cementation", 30, 1.25))})


# The anvil -------------------------------------------------------------------------------------------------------

BLOWS = 6  # pieces she forges at one go


@job("hammer")
def hammer(work, way, runs):
    """Sponge iron beaten into bars, the whole pile at one go."""
    sponge = way.takes[0][0]
    row, step = work.at_station(way.stations[0], [(sponge, 1)])
    if not row:
        return step
    hands = Hands(work)
    if not work.grip(hands, sponge):
        return None
    hands.do(click(row["ref"]))
    work.attempt(way)
    return work.work(hands, "hammer sponge iron", patience=180)


@job("face")
def face(work, way, runs):
    """A steel face welded onto the iron anvil."""
    steel, count = way.takes[0]
    row, step = work.at_station(way.stations[0], [(steel, count)])
    if not row:
        return step
    hands = Hands(work)
    if not work.grip(hands, steel, count):
        return work.work(hands, "gather the steel in one pile")
    work.attempt(way)
    return work.work(hands.do(click(row["ref"])), "weld a steel face onto the anvil", patience=60)


@job("forge")
def forge(work, way, runs):
    """Pieces from bars: the anvil asks for the kind of thing, then for the thing."""
    metal, units = way.takes[0]
    units, runs = math.ceil(units), min(runs, BLOWS)
    row, step = work.at_station(way.stations[0], [(metal, units * runs)])
    if not row:
        return step
    hands = Hands(work)
    if not work.grip(hands, metal, units * runs):
        return work.work(hands, "gather the bars in one pile")
    for _ in range(runs):
        hands.do(click(row["ref"], choose=way.recipe.split("|")))
    work.attempt(way)
    return work.work(hands, f"forge {way.recipe.split('|')[1]}", patience=180)


@job("toolsmith")
def toolsmith(work, way, runs):
    """A tool from bars and a log at the toolsmith's bench, which wants an anvil at its side."""
    needs = [(key, math.ceil(each)) for key, each in way.takes]
    row, step = work.at_station(ways.TOOLSMITH, needs)
    if not row:
        return step
    if (step := work.set_out(needs)) != DONE:
        return step
    if not all(work.at_hand(key, count) for key, count in needs):
        return None  # it lay here by her memory alone: choosing the tool without the stuff for it would only empty the bench
    hands = Hands(work)
    hands.empty().do(click(row["ref"], choose=["Select recipe", way.recipe]))  # it hands back what was loaded for another one
    for key, count in needs:
        if not work.grip(hands, key, count, exactly=True):
            return work.work(hands, f"take {short(key)}")
        hands.use_up(click(row["ref"]))
    hands.empty().do(click(row["ref"], choose="Make tools"))
    work.attempt(way)
    return work.work(hands, f"make a {way.recipe.lower()} at the toolsmith's bench", patience=120)


@job("fit")
def fit(work, way, runs):
    """A handle fitted to a tool's head: the head in one hand, the handle in the other. A stone or bone head is lashed as well."""
    needs = [(key, 1) for key, _ in way.takes]
    if not all(work.at_hand(key) for key, _ in needs):
        return work.walk(work.shop) if work.shop and not work.at_shop else None
    if (step := work.set_out(needs)) != DONE:
        return step
    hands = Hands(work)
    for key, _ in needs[2:]:  # the game looks for the lacing on her and under her feet, not on the next tile
        lying = work.lying(key)
        if not work.on_her(key) and lying and not any(work.off(row, work.here) == 0 for row in lying):
            hands.take(lying[0], 1)
            hands.use_up({"do": "drop"})
    if not work.grip(hands, needs[0][0]):
        return None
    head = hands.active
    if not head.get("ref"):  # worn or still in the bag: it can be pointed at once it is in a hand
        return work.work(hands, f"take the {short(needs[0][0])}")
    hands.swap()
    if not work.grip(hands, needs[1][0]):
        return None
    hands.use_up(click(head["ref"]))
    work.attempt(way)
    return work.work(hands, f"fit a handle to the {short(needs[0][0])}", patience=60)


# Casting ---------------------------------------------------------------------------------------------------------

METALS = {"copper": ("copper",), "tin": ("tin",), "zinc": ("zinc",), "lead": ("lead",), "silver": ("silver",), "gold": ("gold",),
          "bronze": ("copper", "tin"), "brass": ("copper", "zinc")}
# What a head takes, and the menu the anvil opens for a mold that gives several things.
HEADS = {ways.HEAD + "pickaxe": (3, None), ways.HEAD + "shovel": (2, None), ways.HEAD + "axehead/hatchet": (3, ["axes", "Hatchet Head"])}
FIRING = 30  # seconds a kiln takes to melt what is in a pot
KILN_FUEL = 5  # logs that are enough for any firing
maker.ROUNDS.update({metal: 20 // len(ores) for metal, ores in METALS.items()})


def _molten(row):
    return prerequisites.fields(row, "molten")


def _begun(work, way):
    """Metal that is melted already goes into its mold, and a full mold to the anvil."""
    needed, menu = HEADS.get(way.makes.partition("#")[0], (1, None))
    mold = way.tools[1]
    for row in work.vessels(mold):
        if (_molten(row).get("units") or 0) >= needed and (_molten(row)["metal"] == way.recipe or mold == ways.INGOT_MOLD):
            return _work_out(work, way, row, menu)
    pot = next((row for row in work.vessels() if _molten(row)), None)
    if not pot:
        return None
    metal = _molten(pot)["metal"]
    into = next((row for row in work.vessels(mold if metal == way.recipe else ways.INGOT_MOLD)
                 if not _molten(row) or _molten(row)["metal"] == metal and (row.get("room") or 0) > 0), None)
    return _pour(work, pot, into) if into else None


UNDERWAY["cast"] = _begun


def _pour(work, pot, into):
    """The melt goes from the pot into the mold: the pot in the working hand, the mold in the other."""
    if "dx" in into and work.off(into, work.here) > 1:  # the melt comes along: from the mold she may not see the pot by the kiln
        return work.pick_up(pot if "dx" in pot else into)
    if "dx" in pot and work.off(pot, work.here) > 1:
        return work.pick_up(pot)
    if (step := work.set_out([(pot["type"], 1), (into["type"], 1)])) != DONE:
        return step
    hands = Hands(work)
    hands.take(into)
    hands.swap().take(pot)
    hands.do(click(into["ref"]))
    return work.work(hands, "pour the metal", patience=40)


def _work_out(work, way, filled, menu):
    """The piece comes out of its mold on the anvil."""
    metal = _molten(filled)["metal"]
    if "dx" in filled and not work.at_shop:  # it lies by the kiln: at the anvil she would not see it, and walk back for it
        return work.pick_up(filled)
    row, step = work.at_station(ways.ANVILS["/material/" + metal], [(filled["type"], 1)])
    if not row:
        return step
    hands = Hands(work)
    hands.take(filled)
    hands.do(click(row["ref"], **({"choose": menu} if menu and metal == way.recipe else {})))
    if metal == way.recipe:
        work.attempt(way)
    return work.work(hands, f"work the {metal} out of the mold", patience=120)


@job("cast")
def cast(work, way, runs):
    """Ore melted in a pot in the kiln, poured into a mold, and the piece worked out of the mold on the anvil."""
    ores = METALS[way.recipe]
    pots = [row for row in work.vessels() if not _molten(row) and set(row.get("raw") or ()) <= set(ores)]
    if not pots:
        return work.walk(work.shop) if work.shop and not work.at_shop else None
    pot = max(pots, key=lambda row: (len(row.get("raw") or ()), row.get("room") or 0))
    found = work.standing(way.stations[0])
    kiln = work.row_at(found[1], way.stations[0]) if found else None
    if flag(kiln, "lit"):
        return LATER
    raw = pot.get("raw") or {}
    share = min(HEADS.get(way.makes.partition("#")[0], (runs,))[0], math.floor(((pot.get("room") or 0) + sum(raw.values())) / len(ores)))
    needs = [(ways.ORE + ore, share - math.floor(raw.get(ore) or 0)) for ore in ores if share > math.floor(raw.get(ore) or 0)]
    if (logs := math.ceil(KILN_FUEL - ((kiln or {}).get("fuel") or 0))) > 0:
        needs.append((ways.LOG, logs))
    if (step := work.get_all(needs)) != DONE:
        return step
    row, step = work.at_station(way.stations[0], needs + [(pot["type"], 1)])
    if not row:
        return step
    if "dx" in pot and work.off(pot, work.here) > 1:
        return work.pick_up(pot)
    if (step := work.set_out(needs + [(pot["type"], 1)])) != DONE:
        return step
    hands = Hands(work)
    hands.take(pot)
    hands.swap()
    for key, count in needs:
        if not work.grip(hands, key, count, exactly=True):
            return work.work(hands, f"take {short(key)}")
        hands.use_up(click(row["ref"] if key == ways.LOG else pot["ref"]))
    hands.swap().use_up(click(row["ref"]))
    hands.empty().do(click(row["ref"]))
    work.lit(row, way, pot["type"], 1, FIRING, had=0)
    return work.work(hands, f"melt {way.recipe}", patience=60)


# Crops -----------------------------------------------------------------------------------------------------------

CROPS = {"grain": ("wheat", "oat", "barley"), "cotton": ("cotton",), "flax": ("flax",)}  # what a way calls for -> the plants that give it
PLANT, SEEDS = "/obj/structure/farming/plant/", "/obj/item/stack/farming/seeds/"
PLOUGHED, GRASS, WELL = "/turf/floor/dirt/ploughed", "/turf/floor/grass", "/obj/structure/sink/well"
SOIL, POOR = ("/turf/floor/dirt", GRASS), ("/turf/floor/grass/jungle", "/turf/floor/dirt/jungledirt", "/turf/floor/dirt/burned", "/turf/floor/dirt/dust", UNDERGROUND)
WATERS = ((goods.OPEN_WATER, 2), (WELL, 3))  # what waters a plot, from so many tiles away
RIPENS = 420  # seconds from the seed to the first look at a crop
LOOKS = 20  # looks at a crop, a minute apart, before she takes it for lost
PLOTS = 6  # plots of one crop she keeps at a time
PATCHES = 12  # places she searches in vain for seed
SEARCHES = 3  # times she searches one place in vain
DEAD = ("dead", "frozen", "destroyed")


def _is_crop(row, root, crops):
    return str(row.get("type", "")) in [root + crop for crop in crops]


def _named(row, *words):
    return str(row.get("name", "")).startswith(words)


@job("farm")
def farm(work, way, runs):
    """A crop: reaped where one grows wild or stands ripe, or sown beside fresh water from seed found in the grass."""
    crops, memo = CROPS[way.recipe], work.memo.setdefault("farm", {}).setdefault(way.recipe, {})
    plants = [row for row in work.rows if _is_crop(row, PLANT, crops)]
    alive, clear = {work.place(row) for row in plants if not _named(row, *DEAD)}, 1 if work.dark else 2  # tiles in which she misses no plant
    fields = memo["fields"] = [field for field in memo.get("fields") or [] if tuple(field["at"]) in alive or scripts.away(work.here, tuple(field["at"])) > clear]
    if ripe := [row for row in plants if _named(row, "ready", "wild")]:
        return _reap(work, memo, ripe)
    if due := next((field for field in fields if time.time() >= field["until"]), None):
        if scripts.away(work.here, tuple(due["at"])) > 1:
            return work.walk(tuple(due["at"]), 1)
        due.update(until=time.time() + 60, looks=due["looks"] + 1)
        if due["looks"] >= LOOKS:
            fields.remove(due)
    seeds = [row for row in work.mine + work.loose if _is_crop(row, SEEDS, crops) and scripts._distance(dict({"dx": 0, "dy": 0}, **row)) <= SEEN]
    had, wanted = sum(map(maker.much, seeds)), min(runs, PLOTS) - len(fields)
    if wanted <= 0:
        return LATER
    if (step := _trip(work, way, also=tuple(SEEDS + crop for crop in crops))) != DONE:
        return step
    if not seeds and (left := memo.pop("seeds", None)) and scripts.away(work.here, tuple(left)) > 2 and (step := work.walk(tuple(left), 1)):
        memo["seeds"] = left  # the last harvest dropped some there
        return step
    if had < wanted and (step := _seek_seed(work, crops, memo, had)) is not None:
        return step
    if not seeds:  # there is no more to be found: what is sown has to do
        return LATER if fields else None
    if "dx" in seeds[0]:
        return work.pick_up(seeds[0])
    return _sow(work, memo, seeds[0], {work.place(row) for row in work.rows if str(row.get("type", "")).startswith(PLANT)})


def _reap(work, memo, ripe):
    """Cut what stands ripe within reach, a few plants at a time. Their seed falls there too."""
    if not work.at_hand("blade"):
        return work.load([("blade", 1)])
    near = [row for row in ripe if work.reaches(work.here, work.place(row))]
    if not near:
        return work.walk(work.place(ripe[0]), 1 if work.off(ripe[0], work.here) > 1 else 0)
    hands = Hands(work)
    if not work.grip(hands, "blade"):
        return None
    memo["seeds"] = list(work.place(near[0]))
    for plant in near[:4]:
        hands.do(click(plant["ref"]))
    return work.work(hands, f"reap the {str(near[0].get('name', '')).split(' ', 1)[-1]}", patience=40)


def _seek_seed(work, crops, memo, had):
    """Search the grass for the seed of a crop that grows here. None when there is none about."""
    spot = memo.setdefault("spot", {"at": None, "had": 0, "misses": 0, "patches": 0})
    offered = (work.sit.observation.get("here") or {}).get("seeds") or []  # what can be found where she stands
    grows = [crop for crop in crops if f"{crop} seeds" in offered]
    if had > spot["had"]:
        spot.update(misses=0, patches=0)
    elif spot["at"] == list(work.here):
        spot["misses"] += 1
    if spot["at"] != list(work.here):
        spot.update(at=list(work.here), misses=0, patches=spot["patches"] + (1 if grows or not offered else PATCHES // 3))
    spot["had"] = had
    if spot["patches"] > PATCHES:  # nothing left in the ground, or not the climate or the season for it
        memo.pop("spot")
        return None
    if not grows or spot["misses"] >= SEARCHES or work.shop and scripts.away(work.here, work.shop) < SEEN:
        return scripts.explore(work.sit)
    crop = grows[spot["misses"] % len(grows)]
    return work.work([{"do": "verb", "name": "Forage For", "text": f"{crop} seeds"}], f"look for {crop} seed", patience=60)


def _sow(work, memo, seeds, taken):
    """Break ground beside fresh water and put a seed in it."""
    if step := work.out_of_the_water():
        return step
    terrain = [row for row in work.sit.observation.get("terrain") or [] if isinstance(row, dict) and scripts._distance(row) < 99]
    wet = [(row, reach) for row in terrain + work.rows for kind, reach in WATERS if str(row.get("type", "")).startswith(kind) and not row.get("salty")]
    if not wet:
        bank = memo.get("bank")  # where she stood when she sowed last
        step = work.walk(tuple(bank)) if bank and scripts.away(work.here, bank) > 1 else None
        if step is None:
            memo.pop("bank", None)
        return step or scripts.to_water(work.sit) or scripts.explore(work.sit)
    source = work.place(min(wet, key=lambda pair: scripts._distance(pair[0]))[0])
    lanes = {(x, y) for aisle in maker.AISLES for x, y in work.lanes(aisle)}

    def good(row):  # watered, bare, and nobody's way
        place = work.place(row)
        return place not in taken and place != work.here and place[:2] not in lanes and any(work.off(water, place) <= reach for water, reach in wet)

    plot = next((row for row in terrain if str(row.get("type", "")).startswith(PLOUGHED) and good(row)), None)
    soil = [row for row in terrain if str(row.get("type", "")).startswith(SOIL) and not str(row["type"]).startswith(POOR)]
    spot = plot or min(filter(good, soil), key=scripts._distance, default=None)
    if not spot:  # another side of the water may have some
        return work.walk(source, 1) if scripts.away(work.here, source) > 1 else scripts.explore(work.sit)
    place = work.place(spot)
    if scripts._distance(spot) > 1:
        return work.walk(place, 1)
    hands = Hands(work)
    if not plot:
        if not work.grip(hands, ways.PLOUGH):
            return None
        for _ in range(2 if str(spot.get("type", "")).startswith(GRASS) else 1):  # the turf first, then the earth under it
            hands.do(click(spot["ref"]))
    hands.take(seeds)
    memo["bank"] = list(work.here)
    memo["fields"] = [field for field in memo["fields"] if tuple(field["at"]) != place] + [{"at": list(place), "until": time.time() + RIPENS, "looks": 0}]
    return work.work(hands.do(click(spot["ref"])), f"sow {str(seeds.get('name') or 'the seed').split(' (')[0]}", patience=60)


@job("mill")
def mill(work, way, runs):
    """Grain ground to flour, which falls beside the mill."""
    grain = way.takes[0][0]
    row, step = work.at_station(ways.MILL, [(grain, 1)])
    if not row:
        return step
    hands = Hands(work)
    if not work.grip(hands, grain):
        return None
    work.attempt(way)
    return work.work(hands.do(click(row["ref"])), "grind the grain", patience=60)


@job("weave")
def weave(work, way, runs):
    """Fibre to cloth on the loom, the whole pile at once: the cloth comes into her hand."""
    fibre = way.takes[0][0]
    row, step = work.at_station(ways.LOOM, [(fibre, runs)])
    if not row:
        return step
    hands = Hands(work)
    if not work.grip(hands, fibre, runs):
        return work.work(hands, f"gather the {short(fibre)} in one pile")
    work.attempt(way)
    return work.work(hands.do(click(row["ref"])), f"weave {short(way.makes)}", patience=60)


# Petroleum and rubber ------------------------------------------------------------------------------------------

BATCH_OIL = 10  # units of petroleum in a sheet of rubber, and what a spring gives at a time
SHEET = 60  # seconds a sheet takes
SPENT = 300  # seconds a spring stays dry before she takes it for spent: it should give again within a minute
PAIL = 120  # units a bucket holds
RUBBER_SETTING = ("synthetic_rubber", "synthetic rubber")  # as the game keeps it, and as its menu shows it
maker.ROUNDS["rubber"] = PAIL // BATCH_OIL  # one bucket a go


@job("draw")
def draw(work, way, runs):
    """Petroleum into a bucket from the nearest spring, which fills again within a minute."""
    if (step := _trip(work, way)) != DONE:
        return step
    tried = work.memo.setdefault("springs", {})
    spring = work.sit.nearest(lambda row: fits(row.get("type"), lands.SPRING) and tried.get(_name(work.place(row)), [0])[0] < STUBBORN)
    if not spring:
        return _to_nearest(work, lands.springs(_region(work)), "no_spring")
    if (step := work.walk(work.place(spring), 1)) != DONE:
        return step
    pail = max((row for row in work.mine if fits(row.get("type"), ways.BUCKET)), key=maker.oil)
    name = _name(work.place(spring))
    tries, had, since = tried.get(name) or [0, 0, 0]
    if flag(spring, "dry"):
        since = since or time.time()
        tried[name] = [tries if time.time() - since < SPENT else STUBBORN, had, since]
        return [{"do": "wait", "ticks": 50}]
    tried[name] = [0 if maker.oil(pail) > had else tries + 1, maker.oil(pail), 0]
    hands = Hands(work)
    hands.take(pail)
    return work.work(hands.do(click(spring["ref"])), "draw petroleum", patience=20)


def _rubber_out(work, way):
    """The sheets that lie ready in the bakelizer come out of it once it stands still."""
    found = work.standing(ways.BAKELIZER)
    row = work.row_at(found[1], ways.BAKELIZER) if found else None
    if not row or not row.get("ready") or flag(row, "lit"):
        return None
    if (step := work.beside(found[1])) != DONE:
        return step
    return work.work([{"do": "verb", "name": "Remove Plastic", "target": row["ref"]}], "take the rubber out")


UNDERWAY["bake"] = _rubber_out


@job("bake")
def bake(work, way, runs):
    """Rubber out of petroleum in the bakelizer, a sheet a minute, on the current of the steam engine. It works alone from then on."""
    if (step := engines.wire(work, ways.BAKELIZER)) != DONE:
        return step
    if pail := next((row for row in work.mine + work.lying(ways.BUCKET, reach=SEEN) if maker.oil(row) >= 1), None):
        if "dx" in pail and work.off(pail, work.here) > 1:
            return work.pick_up(pail)
        row, step = work.at_station(ways.BAKELIZER)
        if not row:
            return step
        hands = Hands(work)
        hands.take(pail)
        if hands.steps and pail.get("ref") is None:  # out of the bag into the hand first
            return work.work(hands, "take the bucket")
        return work.work(hands.do(click(row["ref"])), "pour the petroleum into the bakelizer")
    if not (row := engines.seen(work, ways.BAKELIZER)):
        row, step = work.at_station(ways.BAKELIZER)
        if not row:
            return step
    sheets = math.floor(maker.oil(row) / BATCH_OIL)
    if flag(row, "lit"):
        work.lit(row, way, way.makes, sheets + (row.get("ready") or 0), SHEET * max(1, sheets))
        return LATER
    if not sheets:
        return work.walk(work.shop) if work.shop and not work.at_shop else None
    if row.get("setting") != RUBBER_SETTING[0]:
        if (step := work.beside(work.place(row))) != DONE:
            return step
        return work.work([{"do": "verb", "name": "Change Setting", "target": row["ref"], "choose": RUBBER_SETTING[1]}], "set the bakelizer to rubber")
    if (step := engines.steam(work, SHEET * (sheets + 1))) != DONE:  # which may lead her to the shop for wood first
        return step
    if (step := work.beside(work.place(row))) != DONE:
        return step
    hands = Hands(work)
    work.lit(row, way, way.makes, sheets, SHEET * sheets)
    work.memo["oil"] = 0
    return work.work(hands.empty().do(click(row["ref"])), "start the bakelizer")


# Hides -----------------------------------------------------------------------------------------------------------


@job("tan")
def tan(work, way, runs):
    """Hide to leather, a stage a turn (leatherwork.py), or a large animal for its hide.

    Where the hide lies and where her tanning rack stands she remembers: the wood for a rack may take her out of sight of both."""
    seen, memo = work.sit.observation, work.memo
    if hide := leatherwork.lying_hide(seen):
        memo["hide"] = list(work.place(hide))
    if rack := next((row for row in work.rows if "tanning rack" in str(row.get("name", "")).lower()), None):
        memo["rack"] = list(work.place(rack))
    elif memo.get("rack") and (scripts.away(work.here, memo["rack"]) < (2 if work.dark else SEEN) or scripts.away(work.here, memo["rack"]) > scripts.REMEMBERED):
        memo.pop("rack")  # it is gone, or far from where she lives now
    steps, note = leatherwork.next_steps(seen, "leather", rack_away=bool(memo.get("rack")))
    if steps:
        return steps[:3]
    if note == leatherwork.TO_RACK and (step := work.walk(tuple(memo["rack"]), 1)) not in (DONE, None):
        return step
    if note == leatherwork.TO_RACK:  # no way leads there
        memo.pop("rack")
        return tan(work, way, runs)
    if "hunt" in note and (lost := memo.pop("hide", None)) and 2 < scripts.away(work.here, lost) <= scripts.REMEMBERED and (step := work.walk(tuple(lost), 1)) not in (DONE, None):
        memo["hide"] = lost
        return step
    for word, help_out in (("hunt", scripts.big_game), ("river", lambda sit: scripts.to_water(sit) or scripts.explore(sit)), ("flint", scripts.flint),
                           ("mug", lambda sit: goods.get(sit, goods.BY_KEY["mug"])), ("logs", lambda sit: scripts.wood(sit, leatherwork.RACK_LOGS))):
        if word in note:
            return help_out(work.sit)
    return None
