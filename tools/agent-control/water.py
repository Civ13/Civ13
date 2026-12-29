"""Clean drinking water for the autopilot: boil river or puddle water before drinking it.

Untreated rivers, lakes, puddles and dirty wells give cholera on about one drink in seven, and cholera kills in
about 20 minutes without a medicine course. A clean well is safe. Otherwise the stone-age way is a hot stone:
fill a wood mug, put a stone block on a lit campfire's tile, hold the mug and a stick, and use the mug's
"Boil water with a hot stone" verb. Then drink from the mug. Where recipes come from books the mug is one she has to
learn first; until then she drinks raw water, and only when she would die of thirst otherwise.

A mug that stands beside her counts as hers: it stays there while she sees to the fire, and only filling, boiling and
drinking take it up. Otherwise the wood for the fire and the mug would push each other out of her hands.

The game answers "ok" to a boil it refuses, so tally counts them: a mug still raw after BOILS goes makes her live for a while
as one who cannot boil, who goes to clean water and drinks raw water only when she would die of thirst otherwise.

next_steps(observation) returns (steps, note) for the next stage; steps use the autopilot's own skills and the
queue's actions, and an empty list comes with a note that says what is missing.
"""

import math
import re
import time

import blueprints
import needs
import prerequisites

WATER_WORDS = ("water", "river", "lake", "pond", "puddle", "stream", "well", "waterhole", "riverbed")  # whole words: a wild watermelon plant is no water
ANY_WATER_WORDS = WATER_WORDS + ("sea", "ocean", "saltwater")  # good to swim in and to wash a hide in, not to drink
NOT_WATER_WORDS = ("oil", "petroleum", "tar", "fuel", "acid", "dry")
FIRE_WORDS = ("campfire",)
FIRES = re.compile(r"\b(campfire|fireplace|oven|stove|furnace)\b")  # whole words: a woven basket is no oven
SINK = "/obj/structure/sink"  # a well, a puddle, a washbasin
BOIL_VERB = "Boil water with a hot stone"
STONE = "stone block"  # the stone stack's name; a stone pickaxe or wall is not one
EMERGENCY = 15  # below this much water, drinking unboiled water beats dying of thirst: harm only begins a little under 0, minutes later
PARCHED = -15  # here thirst begins to harm her: she drinks whatever her mug holds. From the hands raw water is the smaller risk
DRINK = 75  # what one drink from the hands gives
QUENCHED = 0.9  # share of all she can hold at which she has drunk enough
DRINKS = 5  # drinks in a row at most, five seconds each
GULP, SLAKES, GULPS = 5, 37, 8  # units of a mug in one gulp, what they give, and gulps in a row at most: a mug full
TEA, PINE_TEA = "milk_thistle_tea", "pine_tea"  # what she brews in her mug: the one takes poison away (care.py), the other keeps scurvy off (greens.py)
NEEDLES = "pine_needles"  # what the second is made of
ARM = 2  # spits down to the water of a well that her hands still reach
MUG_CHAPTER = "pottery_storage"  # the chapter that teaches her to make a mug
STICKS = ("/obj/item/weapon/branch", "/obj/item/weapon/material/handle")  # what the game moves a hot stone with
BOILS, UNBOILED = 3, 600  # goes at boiling a mug that leave it raw, and the seconds she then does without
BOILABLE = ("water", "sodiumchloride", "cholera", "food_poisoning", "coffee_grounds", "coffee", "pine_needles", "pine_tea")  # all a mug may hold that takes a hot stone


def _name(item):
    if isinstance(item, dict):
        return str(item.get("name", "empty"))
    return str(item) if item else "empty"


def is_fire(row):
    """True for a hearth, a stove or a furnace: whatever a splash would put out."""
    return not row.get("item") and bool(FIRES.search(_name(row).lower()))


def named(name, words=WATER_WORDS):
    """True when one of these words stands in the name by itself and none that says it holds something else, as an oil well does, or nothing, as a dry riverbed."""
    found = set(re.findall(r"[a-z]+", str(name or "").lower()))
    return not found.isdisjoint(words) and found.isdisjoint(NOT_WATER_WORDS)


def is_water(row):
    """True for fresh water, open or frozen: ground under water, a well or a puddle. A pump, a clock or a plant named after water is none."""
    name, kind = str(row.get("name", "")).lower(), str(row.get("type", "")).lower()
    if "salt" in name or "sea" in name or row.get("salty") or "salt" in kind:  # the frozen sea is only called "frozen water"
        return False
    return named(name) and not row.get("item") and not row.get("mob") and (not kind.startswith("/obj/") or kind.startswith(SINK))


def is_ice(row):
    """True for frozen water, which gives nothing to drink until it is broken open."""
    return "/water/ice" in str(row.get("type", ""))


def is_unclean(row):
    """True for water that can carry cholera: marked unclean, a puddle, or water the game has not vouched for."""
    if "puddle" in str(row.get("name", "")).lower():
        return True
    return row.get("sickness", 1) != 0


def _distance(row):
    try:
        return max(abs(int(row.get("dx"))), abs(int(row.get("dy"))))
    except (TypeError, ValueError):
        return 99


def _listed(observation):
    return [row for row in observation.get("terrain", []) + observation.get("nearby", []) if isinstance(row, dict) and is_water(row) and not row.get("dry")]


def too_deep(row):
    """True for a well whose water is out of her hands' reach: a mug on a line brings it up."""
    down = row.get("water_down")
    return prerequisites.number(down) and down > ARM


def drinks(me, each=DRINK, limit=DRINKS):
    """How many drinks from the hands quench her thirst, or drinks that give her so much each."""
    level, most = me.get("water"), me.get("max_water")
    if not prerequisites.number(level) or not prerequisites.number(most):
        return 1
    return max(1, min(limit, math.ceil((QUENCHED * most - level) / each)))


def gulps(me):
    """How many gulps she takes from her mug in one go: until it is empty or she has drunk enough, tea to the last drop, and a single one of raw water."""
    vessel = _mug(me) or {}
    held = min(GULPS, math.ceil(_liquid(vessel, "") / GULP))
    if _liquid(vessel, "cholera") > 0 and not immune(me):
        return 1
    return max(1, held if tea(vessel) else min(held, drinks(me, SLAKES, GULPS)))


def sources(observation):
    """Listed open water, clean first, then nearest."""
    return sorted((row for row in _listed(observation) if not is_ice(row)), key=lambda row: (is_unclean(row), _distance(row)))


def ice(observation):
    """The nearest frozen fresh water she can break open, or None: not the ice she stands on."""
    return min((row for row in _listed(observation) if is_ice(row) and _distance(row) >= 1), key=_distance, default=None)


def _mug(me):
    """The carried wood mug's detail row (name, liquids), or None."""
    for row in me.get("items") or []:
        if isinstance(row, dict) and "mug" in str(row.get("name", "")).lower():
            return row
    for name in [_name(me.get("left_hand")), _name(me.get("right_hand"))] + [str(n) for n in me.get("carried") or []]:
        if "mug" in name.lower():
            return {"name": name.split(" (", 1)[0]}
    return None


def _loose_mug(observation):
    """A mug that lies within a few steps, or None."""
    return next((row for row in observation.get("nearby", []) if row.get("item") and "mug" in str(row.get("name", "")).lower() and _distance(row) <= 3), None)


def mug(observation):
    """Her mug, on her or beside her, or None."""
    return _mug(observation.get("self", {})) or _loose_mug(observation)


def beside(observation):
    """Her mug while it stands beside her and not one she carries, or None."""
    return None if _mug(observation.get("self", {})) else _loose_mug(observation)


def filled(vessel):
    """True when a vessel holds water, boiled or not."""
    return vessel is not None and _liquid(vessel, "water") > 0


def tally(box, plan):
    """Count the goes at boiling, until she drinks what came of them."""
    work, doing = box.setdefault("work", {}), {step.get("do") for step in plan}
    if "drink_mug" in doing and not in_vain(box):
        work.pop("boils", None)
    elif "boil_mug" in doing:
        work["boils"] = [(work["boils"][0] if in_vain(box, 1) else 0) + 1, time.time()]


def in_vain(box, goes=BOILS):
    """True while so many goes at boiling have come to nothing of late."""
    count, last = (box.get("work") or {}).get("boils") or (0, 0)
    return count >= goes and time.time() - last < UNBOILED


def can_boil(observation):
    """True when she has a mug to boil water in, sees one close by, or knows how to make one, and boiling works here."""
    me = observation.get("self", {})
    return not me.get("boils_in_vain") and (_mug(me) is not None or _loose_mug(observation) is not None or prerequisites.knows(me, MUG_CHAPTER))


def immune(me):
    """True while a grave illness runs: nobody catches a second one from raw water."""
    return bool(needs.grave_illness(me))


def desperate(me):
    """True once thirst is about to harm her: from here on nothing but a drink matters."""
    level = me.get("water")
    return isinstance(level, (int, float)) and level < needs.scaled(me, "water", EMERGENCY)


def dying(me):
    """True once drinking unboiled water beats dying of thirst, and while she is immune to what it carries."""
    return immune(me) or desperate(me)


def parched(me):
    """True once thirst harms her."""
    level = me.get("water")
    return isinstance(level, (int, float)) and level < PARCHED  # the same for a big body as for a small one


def better_dry(observation):
    """True while she had better stay thirsty: raw water can kill, and she has nothing to boil it in yet."""
    return not dying(observation.get("self", {})) and not can_boil(observation)


def _liquid(mug, reagent):
    liquids = mug.get("liquids") or mug.get("reagents") or {}
    if isinstance(liquids, dict):
        return sum(float(v or 0) for k, v in liquids.items() if reagent in str(k).lower())
    if isinstance(liquids, list):
        return sum(float(r.get("amount", r.get("volume", 0)) or 0) for r in liquids if isinstance(r, dict) and reagent in str(r.get("id", r.get("name", ""))).lower())
    return 0.0


def _has(me, word):
    names = [_name(me.get("left_hand")), _name(me.get("right_hand"))] + [str(n) for n in me.get("carried") or []]
    return any(word in name.lower() for name in names)


def _log(me):
    """True while she carries a whole wood log: a stack can hold a half, and the mug takes one."""
    rows = [row for row in me.get("items") or [] if isinstance(row, dict) and "log" in str(row.get("name", "")).lower()]
    return any(not prerequisites.number(row.get("amount")) or row["amount"] >= 1 for row in rows) if rows else _has(me, "log")


def is_stick(thing):
    """True for what moves a hot stone: a stick, sharp or not, or a tool's bare handle. A digging stick is neither, and the game refuses it."""
    kind = str(thing.get("type") or "") if isinstance(thing, dict) else ""
    if kind:
        return any(kind == path or kind.startswith(path + "/") for path in STICKS)
    return bool(re.fullmatch(r"(sharpened )?stick|(.+ )?handle", _name(thing).lower()))


def stick(me):
    """The name of the stick or handle she carries to move a hot stone with, or None."""
    things = [me.get("left_hand"), me.get("right_hand")] + list(me.get("items") or []) + [str(n).split(" (", 1)[0] for n in me.get("carried") or []]
    return next((_name(thing) for thing in things if is_stick(thing)), None)


def fire(observation):
    """The nearest campfire, lit ones with fuel first, and none that stands in water."""
    fires = [row for row in observation.get("nearby", []) if any(word in str(row.get("name", "")).lower() for word in FIRE_WORDS) and not row.get("item")
             and not prerequisites.drowned(row)]
    return min(fires, key=lambda row: (not _burning(row), _distance(row))) if fires else None


def _burning(fire):
    """True when the row says the fire is lit with fuel left (rows without the fields count as burning)."""
    return fire.get("lit", True) and float(fire.get("fuel", 1) or 0) >= 1


def _stone_on(observation, fire):
    return any(STONE in str(row.get("name", "")).lower() and row.get("item") and row.get("dx") == fire.get("dx") and row.get("dy") == fire.get("dy")
               for row in observation.get("nearby", []))


def spoilt(mug):
    """True for raw water with something else in it, such as the tannin of her last hide: the game lets nobody boil that."""
    liquids = mug.get("liquids")
    return isinstance(liquids, dict) and _liquid(mug, "cholera") > 0 and any(kind not in BOILABLE for kind in liquids)


def brewing(mug):
    """True while a pine's needles wait in the mug for hot water."""
    return _liquid(mug, NEEDLES) > 0


def boiled(mug):
    """True when the mug holds water and no cholera, and nothing that is still to be brewed in it."""
    return mug is not None and _liquid(mug, "water") > 0 and _liquid(mug, "cholera") <= 0 and not brewing(mug)


def tea(mug, kinds=(TEA, PINE_TEA)):
    """True when the mug holds a tea that does her good, made of water without cholera."""
    return mug is not None and any(_liquid(mug, kind) > 0 for kind in kinds) and _liquid(mug, "cholera") <= 0


def next_steps(observation):
    """The next stage towards a mug of boiled water, or drinking it: (steps, note)."""
    steps, note, _ = next_need(observation)
    return steps, note


def next_need(observation):
    """next_steps plus what is missing when there is no step: "mug", "chapter", "source", "ice" (it is frozen), "fire", "fuel",
    "stone", "stick" or ""."""
    me = observation.get("self", {})
    mug, take = _mug(me), []
    if mug is None and (mug := _loose_mug(observation)):
        take = [{"skill": "pick_up", "target": mug.get("ref")}]
        if mug.get("liquids") is None:
            return take, "", ""  # what is in it shows only from close by
    if mug is None:
        if not prerequisites.knows(me, MUG_CHAPTER):
            return [], "you have not learned to make a mug to boil water in yet: write the chapter Pottery & Cookware at your research bench", "chapter"
        if _log(me):
            return [{"do": "craft", "recipe": "wood mug", "material": "wood log"}], "", ""
        return [], "boiling water needs a wood mug: chop a tree for wood logs and craft one (1 wood log)", "mug"
    name = str(mug.get("name", "wood mug"))
    water = _liquid(mug, "water")
    if water > 0 and mug.get("liquids") is not None and (boiled(mug) or immune(me) and not spoilt(mug) and not brewing(mug)) or tea(mug):
        return take or [{"do": "drink_mug", "item": name}], "", ""
    if water > 0 and parched(me) and not boils_here(observation):
        return take or [{"do": "drink_mug", "item": name}], "", ""
    listed = sources(observation)
    if water > 0 and not brewing(mug) and listed and not is_unclean(listed[0]) and "/sink" in str(listed[0].get("type", "")):
        # Raw water in the mug, and a clean well here: she tips it out and fills the mug there, which saves the fire.
        return take or [{"skill": "empty_vessel", "target": listed[0].get("ref"), "item": name}], "", ""
    if spoilt(mug):
        return take or [{"do": "tip_out", "item": name}], "", ""
    if water <= 0:
        if not listed and ice(observation):
            return [], "your mug is empty and the water here is frozen: break_ice it with an axe", "ice"
        if not listed:
            return [], "your mug is empty and no water is listed: explore to find a river, lake or well", "source"
        return take or [{"skill": "fill_vessel", "target": listed[0].get("ref"), "item": name}], "", ""
    return _boil(observation, me, name, take)


def pour_out(rows):
    """The steps that empty the open vessel in her working hand onto the tile before her. On a fire it would put it out, and a well would take it back."""
    taken = {(row.get("dx"), row.get("dy")) for row in rows if is_fire(row) or str(row.get("type", "")).startswith(SINK)}
    side = next(way for way, place in blueprints.DIRS.items() if place not in taken or way == "west")
    return [{"do": "face", "dir": side}, {"do": "intent", "intent": "harm"}, {"do": "use", "alternate": True}, {"do": "intent", "intent": "help"}]


def boils_here(observation):
    """True when she can go on boiling the water in her mug at once, with nothing to fetch first."""
    vessel = mug(observation)
    return filled(vessel) and not spoilt(vessel) and bool(_boil(observation, observation.get("self", {}), _name(vessel), [])[0])


def soon(observation):
    """True when a drink from her mug has nothing to wait for: it is boiled or boils here, thirst harms her already, or she is immune and has water to fill it with."""
    vessel, me = mug(observation), observation.get("self", {})
    return boiled(vessel) or boils_here(observation) or filled(vessel) and parched(me) or vessel is not None and immune(me) and (filled(vessel) or bool(sources(observation)))


def _boil(observation, me, name, take):
    """next_need for raw water in her mug."""
    if me.get("boils_in_vain"):
        return [], "boiling came to nothing here again and again: look for a clean well, or another river", ""
    blaze = fire(observation)
    if blaze is None:
        return [], "boiling needs a lit campfire next to you: build one from 4 wood logs, fuel_fire it and light_fire it", "fire"
    if float(blaze.get("fuel", 1) or 0) < 1:
        if _has(me, "log") or _has(me, "plank") or _has(me, "branch"):
            return [{"skill": "fuel_fire", "target": blaze.get("ref")}], "", ""
        return [], "the campfire is out of fuel: bring wood logs and fuel_fire it", "fuel"
    if not blaze.get("lit", True):
        return [{"skill": "light_fire", "target": blaze.get("ref")}], "", ""
    if not _stone_on(observation, blaze):
        if _has(me, STONE):
            return [{"do": "place_stone", "target": blaze.get("ref")}], "", ""
        return [], ("boiling needs a stone block on the campfire's tile: sift soil for one "
                    '({"do": "verb", "name": "Sift soil for resources", "choose": "Stone"} while standing on dirt or sand, 3 minutes), '
                    "or mine underground rock"), "stone"
    handle = stick(me)
    if handle is None:
        return [], "boiling needs a plain stick in your other hand to move the hot stone: break_branch a tree and make_stick", "stick"
    return take or [{"do": "boil_mug", "item": name, "stick": handle, "fire": blaze.get("ref")}], "", ""
