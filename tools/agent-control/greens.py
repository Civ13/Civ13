"""Greens against scurvy: what Ada eats when meat has been all her food for too long.

Meat and fish bring no vitamins, and half of what a body has of them is gone after 38 minutes (code/modules/diet/diet.dm). An hour and a
half on meat alone uses them up, and an hour later comes scurvy: her strength hardly returns while she rests, and wounds open again
(code/modules/naval/life_aboard.dm). Wild fruit, roots and leaves bring the most (crops.py), mushrooms and wild plants some, all of them raw as well. In winter and in a dry season neither grows, but a
pine is green all year, and its needles and bark make a tea that keeps scurvy off (code/modules/1713/pine_tea.dm).

  look()   each turn: where she last saw a pine, and that a wild crop she remembers has gone
  wild()   where mushrooms or pines grow by the map of the land: dry country has neither, and from a home there it is a long walk
  lacks()  how badly she needs them
  step()   a job of hers (progress.py): she eats what she has of them, or picks, searches the ground for or brews some

Plain steps from an observation, as in goods.py: no sockets, no model.
"""
import re
import time

import care
import crops
import gear
import goods
import homestead
import lands
import maker
import prerequisites
import scripts
import settling
import study
import water
import ways
from maker import click

DONE = scripts.DONE
LOW, DEPLETED, ADEQUATE = "low", "depleted", "adequate"  # the game's words for what a body has left of them
FOODS = ("mushroom", "chanterelle", "nettle", "wild garlic", "fiddlehead", "berr", "fruit", "apple", "carrot")  # they do her good raw too
PATCHES = tuple(f"/obj/structure/wild/forage/{kind}" for kind in ("chanterelle", "nettle", "wild_garlic", "fiddlehead"))  # where some of them grow
BARREN = ("WINTER", "Dry Season")  # nothing of the kind grows then
SOIL = ("/turf/floor/grass", "/turf/floor/dirt")  # ground worth a search, unless something stands on it
SOIL_NEAR = 6  # tiles she goes to the next of it before she looks farther away
# By the map of the land: the ground mushrooms grow on (code/modules/ecology/foraging.dm), the country where none do, and the country of the pines.
SOILS = re.compile(r"/turf/floor/(grass|dirt(?!/(underground|flooded|ploughed|dry_lava|winter|dust/regolith)))")
DRY, PINE_LAND = ("semiarid", "desert", "caves"), ("taiga", "/snow")
AROUND, SIGHT = 2, 6  # tiles round a place that gave nothing, and round one from which she saw no pine
BARE, SPOTS, LOST = 3600, 40, 3  # seconds until the ground there has some again, so many such places she keeps in mind, and so many ways in a row that led nowhere
CLOSE, FAR = 40, 250  # tiles she walks for them when she runs low, and when she has none left
BITES = 3  # to eat what was roasted
BITE = 2  # seconds each of them takes
FRUIT, KEPT = "wild fruit", 3  # the kind of place memory.py keeps of wild crops, and how many pieces of them she picks up before she eats
EATEN, DRUNK = 20, 120  # seconds until a meal, and a mug of tea, show in what her body has
NEEDLES, PINES = "/obj/item/stack/pine_needles", "/obj/structure/wild/tree/live_tree/pine"  # what a pine gives, and the tree
STRIP, STRIPS, STRIPPED = "Strip Needles and Bark", 15, 600  # the verb, the seconds she gives it, and those until the same pine has some again
HANDFULS, FULL = 4, 8  # handfuls that a mug of tea takes, two from a pine, and what they come to in it
PINE_NEAR = 60  # tiles she goes for one she remembers


_wild = {}


def notes(sit):
    return goods.memo(sit).setdefault("greens", {})


def wild(region, pines=False):
    """The tiles of a land where mushrooms grow outside winter and the dry season, or where the pines stand: {(x, y)}, empty when it has no map."""
    path = lands.file_of(region)
    if not path:
        return frozenset()
    if (path, pines) not in _wild:
        def pick(body):
            area, turf = ((found.group() if (found := re.search(kind + r"[\w/]+", body)) else "").lower() for kind in ("/area/", "/turf/"))
            if pines:
                return any(word in area for word in PINE_LAND) and "/water" not in turf and not turf.startswith(lands.SOLID) and not lands.is_rock(turf)
            return bool(SOILS.match(turf)) and not any(word in area for word in DRY)
        _wild[path, pines] = frozenset(tile for tile, good in lands.read(path, pick).items() if good)
    return _wild[path, pines]


def is_green(sit, name):
    """True for food that has vitamins in it and may be eaten as it is."""
    if scripts._lower(name).removeprefix("roasted ") in crops.BITES:
        return True
    return sit.kit.is_food(name) and any(word in scripts._lower(name) for word in FOODS)


def is_pine(row):
    return str(row.get("type", "")).startswith(PINES)


def look(sit):
    """Keep the place of the pine she saw last, and let go of a wild crop she remembers once she stands there by day and sees none."""
    here = scripts.position(sit.me)
    fruit, light = (sit.box.get("places") or {}).get(FRUIT), prerequisites.fields(sit.observation, "here").get("light")
    homestead.night(sit)
    if fruit and None not in here and not prerequisites.underground(sit.observation) and not (prerequisites.number(light) and light < maker.DARK):
        grown = [scripts.place(here, row) for row in _crops(sit)]
        fruit[:] = [spot for spot in fruit if (at := (spot["x"], spot["y"], spot["z"])) and (
            scripts.away(here, at) > scripts.WATER_SEEN or any(scripts.away(at, place) <= scripts.WATER_SEEN for place in grown))]
    pine = min((row for row in sit.observation.get("nearby") or [] if isinstance(row, dict) and is_pine(row)), key=scripts._distance, default=None)
    if pine and scripts._distance(pine) < 99 and None not in here:
        notes(sit)["pine"] = list(scripts.place(here, pine))


def _crops(sit):
    """The wild crops in view that have vitamins."""
    return [row for row in sit.observation.get("nearby") or [] if isinstance(row, dict) and crops.kind(row) and scripts._distance(row) < 99 and row.get("ref") not in sit.ignored]


def lacks(sit):
    """How badly she needs vitamins: LOW, DEPLETED or "". Once they were used up she goes on until she has enough, and what she has just had gets time to work."""
    memo, word = notes(sit), prerequisites.fields(sit.me, "diet").get("vitamins")
    if word not in (LOW, DEPLETED):
        if memo.get("short") and word == ADEQUATE and (scripts.search_ground(sit) or sit.carrying(lambda name: is_green(sit, name))):
            return DEPLETED if memo.get("until", 0) <= time.time() else ""  # she stands where they grow, or has some left: she eats her fill
        memo.pop("short", None)
        return ""
    if word == DEPLETED:
        memo["short"] = True
    return "" if memo.get("until", 0) > time.time() else DEPLETED if memo.get("short") else LOW


def step(sit):
    """The next step towards what she lacks of them: DONE once it is at work in her, study.LATER when it has to wait, None when there is none to be had."""
    lack, works = lacks(sit), maker.works(sit)
    if not lack:
        return DONE
    if water.tea(water.mug(sit.observation), (water.PINE_TEA,)):
        notes(sit)["until"] = time.time() + DRUNK
        return [{"do": "boil_water"}]  # tea in her mug is drunk before anything else (water.next_need)
    green = lambda name: is_green(sit, name)  # noqa: E731
    food = [row for row in works.mine if green(row.get("name"))]
    if (not food or len(food) < KEPT and works.room() > 0) and (near := scripts._lying(sit, green)):
        return near
    if food:
        return _eat(sit, works, food, lack)
    if kept := scripts.from_chest(sit, green):
        return kept
    if (cut := _cut(sit, works)) or (cut := _to_fruit(sit, works, lack)):
        return cut
    if patch := sit.nearest(lambda row: str(row.get("type", "")).startswith(PATCHES) and row.get("ripe")):
        return [{"do": "forage", "target": patch["ref"]}]
    barren = prerequisites.fields(sit.observation, "here").get("season") in BARREN
    if search := None if barren else scripts.search_ground(sit):
        return search
    if (barren and lack == DEPLETED or water.brewing(water.mug(sit.observation) or {})) and (brew := _brew(sit, works)):
        return brew
    if barren:
        return _journey(sit, works, lack, pines=True) if lack == DEPLETED and water.can_boil(sit.observation) and not homestead.night(sit) else None
    return _look_for(sit, works, lack)


def _eat(sit, works, food, lack):
    """A meal of what she has of them, roasted ones first, with clean hands when there is water near."""
    if wash := gear.clean_hands(sit):
        return wash
    if prerequisites.flag(sit.me.get("dirty_hands")) and lack != DEPLETED:
        return study.LATER
    row = next((row for row in food if "roasted" in scripts._lower(row.get("name"))), food[0])
    name = scripts._lower(row.get("name"))
    bites = BITES if "roasted" in name else crops.BITES.get(name, 1)
    hands = maker.Hands(works)
    if row.get("ref"):
        hands.take(row)
    else:
        hands.empty().do({"do": "take", "item": row.get("name")})  # a raw one is of the same kind, and only the name tells them apart
    for _ in range(bites):
        hands.do(click(sit.me.get("ref")))
    notes(sit)["until"] = time.time() + EATEN + BITE * (bites - 1)
    return works.work(hands, f"eat {row.get('name')} against scurvy", patience=10 + BITE * bites if bites > BITES else 0)


def _cut(sit, works):
    """The way to the best wild crop in view and the cut that fells it, or None without one, or without a blade."""
    rows = sorted(_crops(sit), key=lambda row: -crops.vitamins(row) / (scripts._distance(row) + 10))
    if not rows or not works.at_hand("blade") and not works.have("blade"):
        return None
    if not works.at_hand("blade"):
        return works.load([("blade", 1)])
    for row in rows:
        place = works.place(row)
        if not works.reaches(works.here, place):
            if step := works.beside(place):
                return step
            continue  # no way leads there
        hands = maker.Hands(works)
        return works.work(hands.do(click(row["ref"])), f"cut the {row.get('name')}", patience=STRIPS) if works.grip(hands, "blade") else None
    return None


def _to_fruit(sit, works, lack):
    """The walk to a wild crop she remembers, or None. By night she waits at home for the day."""
    spot = scripts.known_water(sit, (FRUIT,)) if works.at_hand("blade") or works.have("blade") else None
    if not spot or lack != DEPLETED and works._steps_to(spot) > CLOSE:
        return None
    return study.LATER if homestead.night(sit) else works.walk(spot, scripts.WATER_SEEN)


def _look_for(sit, works, lack):
    """The way to ground where mushrooms grow: by the map of the land, or without one the next grass, then farther and farther about her shop.

    By night she would only see what lies at her feet."""
    if wild(settling.region_of(sit)):
        return study.LATER if homestead.night(sit) else _journey(sit, works, lack)
    here = prerequisites.fields(sit.observation, "here")
    if not str(here.get("type", "")).startswith(SOIL):
        soil = min((row for row in sit.observation.get("terrain") or [] if isinstance(row, dict) and str(row.get("type", "")).startswith(SOIL)
                    and row.get("ref") not in sit.ignored), key=scripts._distance, default=None)
        if soil and 1 <= scripts._distance(soil) <= SOIL_NEAR:
            return works.travel(*works.place(soil)[:2])
    return study.LATER if homestead.night(sit) else works.roam("greens")


def _journey(sit, works, lack, pines=False):
    """The next stretch of the way to the nearest ground where mushrooms grow, or to the country of the pines. study.LATER while it is too far for what she lacks, None when no way leads there."""
    memo, now, here = notes(sit), time.time(), works.here
    bare = memo["bare"] = [spot for spot in memo.get("bare") or [] if spot[2] > now][-SPOTS:]
    trip, region = memo.get("trip"), settling.region_of(sit)
    if trip and trip["pines"] == pines:
        if step := _onward(works, trip):
            return step
        memo.pop("trip")
        memo["lost"] = 0 if works._steps_to(trip["to"]) <= AROUND else memo.get("lost", 0) + 1
        bare.append([*trip["to"], now + BARE])  # were she there and something grew on this very spot, she would be picking it
        if memo["lost"] >= LOST:
            memo["lost"] = 0
            return None
    if here[:2] in wild(region, pines) and list(here[:2]) not in [spot[:2] for spot in bare]:
        bare.append([*here[:2], now + BARE])
    apart = SIGHT if pines else AROUND
    tiles = [tile for tile in wild(region, pines) if all(max(abs(tile[0] - x), abs(tile[1] - y)) > apart for x, y, _ in bare)]
    if lack != DEPLETED and min(map(works._steps_to, tiles), default=0) > CLOSE:
        return study.LATER
    way, _ = settling.way_to(region, here, tiles, FAR if lack == DEPLETED else CLOSE)
    if not way:
        return None if lack == DEPLETED else study.LATER
    memo["trip"] = {"way": way, "to": way[-1], "pines": pines}
    return _onward(works, memo["trip"])


def _onward(works, trip):
    """The next stretch of a trip, up to the very tile it leads to. None once she is there, or gets no farther."""
    if step := settling.follow(trip, works.here):
        return step
    if not works.is_open(*trip["to"][:2]):  # a wall stands there by now, maybe her own
        return None
    return works.travel(*trip["to"]) if 0 < works._steps_to(trip["to"]) <= settling.NEAR else None


# Tea ------------------------------------------------------------------------------------------------------------


def _brew(sit, works):
    """The next step towards a mug of pine bark tea: needles and bark into the empty mug, then water, then it is boiled. None without a mug, or a pine she knows of."""
    if not water.can_boil(sit.observation):
        return None
    if works.lame:
        return study.LATER  # it takes both hands
    cup = water.mug(sit.observation) or {}
    steeped, handfuls = water._liquid(cup, water.NEEDLES), works.on_her(NEEDLES)
    if steeped and (water.filled(cup) or steeped >= FULL or not handfuls):
        return scripts.water(sit, thirsty=False)
    if dropped := next(iter(works.lying(NEEDLES)), None):
        return works.pick_up(dropped)
    if handfuls + steeped / 2 < HANDFULS and (strip := _strip(sit, works, bool(handfuls))):
        return strip
    if not handfuls:
        return None
    if (step := works.get(ways.MUG)) != DONE or (step := works.take_up(ways.MUG)) != DONE:
        return step
    cup = next(row for row in works.mine if maker.fits(row.get("type"), ways.MUG))
    if water._liquid(cup, "") > water._liquid(cup, water.NEEDLES):
        hands = maker.Hands(works)
        hands.take(cup)
        hands.steps += water.pour_out(works.rows)
        return works.work(hands, "empty her mug for a tea against scurvy")
    return care._onto(works, NEEDLES, cup, "put pine needles and bark into her mug")


def _strip(sit, works, some):
    """The way to a pine and what she strips off it, or None when she knows of none. With some of it on her she only takes what stands in sight."""
    memo, now = notes(sit), time.time()
    stripped = memo["stripped"] = {place: until for place, until in (memo.get("stripped") or {}).items() if until > now}
    key = lambda row: "{},{}".format(*works.place(row))  # noqa: E731
    if pine := next((row for row in works.rows if is_pine(row) and key(row) not in stripped), None):
        if (step := works.beside(works.place(pine))) != DONE:
            return step
        stripped[key(pine)] = now + STRIPPED
        return works.work([{"do": "verb", "name": STRIP, "target": pine["ref"]}], "strip needles and bark off a pine", patience=STRIPS)
    spot = memo.get("pine")
    if some or not spot or not scripts.WATER_SEEN < scripts.away(works.here, spot) <= PINE_NEAR:
        return None
    return study.LATER if homestead.night(sit) else works.walk(tuple(spot), scripts.WATER_SEEN)
