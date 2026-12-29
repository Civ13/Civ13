"""Greens against scurvy: what Ada eats when meat has been all her food for too long.

Meat and fish bring no vitamins, and half of what a body has of them is gone after 38 minutes (code/modules/diet/diet.dm). An hour and a
half on meat alone uses them up, and an hour later comes scurvy: her strength hardly returns while she rests, and wounds open again
(code/modules/naval/life_aboard.dm). Mushrooms and wild plants bring them, raw as well. In winter and in a dry season neither grows, but a
pine is green all year, and its needles and bark make a tea that keeps scurvy off (code/modules/1713/pine_tea.dm).

  look()   each turn: where she last saw a pine
  lacks()  how badly she needs them
  step()   a job of hers (progress.py): she eats what she has of them, or picks, searches the ground for or brews some

Plain steps from an observation, as in goods.py: no sockets, no model.
"""
import time

import care
import gear
import goods
import maker
import prerequisites
import scripts
import study
import water
import ways
from maker import click

DONE = scripts.DONE
LOW, DEPLETED = "low", "depleted"  # the game's words for what a body has left of them
FOODS = ("mushroom", "chanterelle", "nettle", "wild garlic", "fiddlehead", "berr", "fruit", "apple", "carrot")  # they do her good raw too
PATCHES = tuple(f"/obj/structure/wild/forage/{kind}" for kind in ("chanterelle", "nettle", "wild_garlic", "fiddlehead"))  # where some of them grow
BARREN = ("WINTER", "Dry Season")  # nothing of the kind grows then
SOIL = ("/turf/floor/grass", "/turf/floor/dirt")  # ground worth a search, unless something stands on it
SOIL_NEAR = 6  # tiles she goes to the next of it before she looks farther away
BITES = 3  # to eat what was roasted, one for what is raw
EATEN, DRUNK = 20, 60  # seconds until a meal, and a mug of tea, show in what her body has
NEEDLES, PINES = "/obj/item/stack/pine_needles", "/obj/structure/wild/tree/live_tree/pine"  # what a pine gives, and the tree
STRIP, STRIPS, STRIPPED = "Strip Needles and Bark", 15, 600  # the verb, the seconds she gives it, and those until the same pine has some again
HANDFULS, FULL = 4, 8  # handfuls that a mug of tea takes, two from a pine, and what they come to in it
PINE_NEAR = 60  # tiles she goes for one she remembers


def notes(sit):
    return goods.memo(sit).setdefault("greens", {})


def is_green(sit, name):
    """True for food that has vitamins in it and may be eaten as it is."""
    return sit.kit.is_food(name) and any(word in scripts._lower(name) for word in FOODS)


def is_pine(row):
    return str(row.get("type", "")).startswith(PINES)


def look(sit):
    """Keep the place of the pine she saw last."""
    here = scripts.position(sit.me)
    pine = min((row for row in sit.observation.get("nearby") or [] if isinstance(row, dict) and is_pine(row)), key=scripts._distance, default=None)
    if pine and scripts._distance(pine) < 99 and None not in here:
        notes(sit)["pine"] = list(scripts.place(here, pine))


def lacks(sit):
    """How badly she needs vitamins: LOW, DEPLETED or "". Once they were used up she goes on until she has enough, and what she has just had gets time to work."""
    memo, word = notes(sit), prerequisites.fields(sit.me, "diet").get("vitamins")
    if word not in (LOW, DEPLETED):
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
    if food := [row for row in works.mine if green(row.get("name"))]:
        return _eat(sit, works, food, lack)
    if near := scripts._lying(sit, green):
        return near
    if kept := scripts.from_chest(sit, green):
        return kept
    if patch := sit.nearest(lambda row: str(row.get("type", "")).startswith(PATCHES) and row.get("ripe")):
        return [{"do": "forage", "target": patch["ref"]}]
    barren = prerequisites.fields(sit.observation, "here").get("season") in BARREN
    if search := None if barren else scripts.search_ground(sit):
        return search
    if (barren and lack == DEPLETED or water.brewing(water.mug(sit.observation) or {})) and (brew := _brew(sit, works)):
        return brew
    return None if barren else _look_for(sit, works)


def _eat(sit, works, food, lack):
    """A meal of what she has of them, roasted ones first, with clean hands when there is water near."""
    if wash := gear.clean_hands(sit):
        return wash
    if prerequisites.flag(sit.me.get("dirty_hands")) and lack != DEPLETED:
        return study.LATER
    row = next((row for row in food if "roasted" in scripts._lower(row.get("name"))), food[0])
    hands = maker.Hands(works)
    if row.get("ref"):
        hands.take(row)
    else:
        hands.empty().do({"do": "take", "item": row.get("name")})  # a raw one is of the same kind, and only the name tells them apart
    for _ in range(BITES if "roasted" in scripts._lower(row.get("name")) else 1):
        hands.do(click(sit.me.get("ref")))
    notes(sit)["until"] = time.time() + EATEN
    return works.work(hands, f"eat {row.get('name')} against scurvy")


def _look_for(sit, works):
    """The way to ground where mushrooms may grow: the next grass, then farther and farther about her shop. By night she would only see what lies at her feet."""
    here = prerequisites.fields(sit.observation, "here")
    if not str(here.get("type", "")).startswith(SOIL):
        soil = min((row for row in sit.observation.get("terrain") or [] if isinstance(row, dict) and str(row.get("type", "")).startswith(SOIL)
                    and row.get("ref") not in sit.ignored), key=scripts._distance, default=None)
        if soil and 1 <= scripts._distance(soil) <= SOIL_NEAR:
            return works.travel(*works.place(soil)[:2])
    return study.LATER if works.dark else works.roam("greens")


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
    return study.LATER if works.dark else works.walk(tuple(spot), scripts.WATER_SEEN)
