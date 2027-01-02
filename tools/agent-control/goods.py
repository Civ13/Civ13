"""What Ada makes for herself: the materials one person can gather, and the things made from them.

Each thing does one job (cut, dig, carry, ...) for one side of the prosperity score (prosperity.py). This module says
whether she has one and in what shape, and what to do next to get it. prosperity.py says which one to get first, and
progress.py where a thing that stands is put.

Plain steps from an observation, as in scripts.py: DONE when the thing is there, None when she cannot get it now.
"""
import math
import re
from typing import NamedTuple

import blueprints
import prerequisites
import scripts
import ways

DONE = scripts.DONE
LOG, PLANK, STONE, LEAF, CLAY, BONE, ROPE = "wood log", "plank", "stone block", "leaf bundle", "clay", "bone", "rope"
# Material key in the recipe catalog -> (the stack's name in the game, how hard one unit is to come by alone).
MATERIALS = {"/material/wood": (LOG, 1.0), "/material/wood/soft": (PLANK, 0.8), "/material/leaf": (LEAF, 1.5), "/material/stone": (STONE, 6.0),
             "/material/clay": (CLAY, 3.0), "/material/bone": (BONE, 6.0)}
EFFORT = dict(MATERIALS.values(), **{ROPE: 4.0})
# Stacks that go by their type: "clay" is also in the names of clay things, and rope goes by several names.
TYPES = {CLAY: "/obj/item/stack/material/clay", ROPE: "/obj/item/stack/material/rope"}
SINEW = "/obj/item/stack/sinew"
OPEN_WATER = "/turf/floor/beach/water"
DIRT_PILE = "/obj/item/weapon/barrier"  # what a spade brings up
WET = 10  # units of water that turn a pile of dirt into clay
DIGS = 4  # the first cut lifts the grass; three loads of dirt lie under it
CLICKS = 3  # steps of one plan
GIVE_UP = 2  # times one recipe is tried before she lets it be
WORN = 0.5  # a thing in worse shape than this is replaced, and not sooner
# Pieces and molds are not the finished thing ("spade head", "axehead mold").
PIECES = ("head", "blade", "mold", "handle", "unfinished", "unfired")


class Part(NamedTuple):
    """What else must lie within reach: its name, how many, and how one is made (no recipe: a material, by its stack)."""
    name: str
    count: int = 1
    recipe: str = ""
    stack: str = ""
    amount: int = 0
    tool: str = ""  # what must be at hand to make it
    key: str = ""  # what it is in ways.py: maker.py knows the cheapest way to it


class Thing(NamedTuple):
    key: str
    use: str  # the job it does; of two things for one job the better counts
    side: str  # the side of the score it belongs to
    chapter: str  # what she must have learned ("" for nothing)
    recipe: str
    stack: str
    amount: int
    words: tuple  # names that show she has one
    place: str = "bag"  # "bag", or the slot it is worn in; "yard", "shore" and "room" stand where they are made
    level: int = 1
    parts: tuple = ()
    tools: tuple = ()  # must be at hand, and out of the bag, while she makes it
    makes: str = ""  # its key in ways.py: maker.py makes it, whatever that takes


FLINT = "sharpened flint"
DOWELS = Part("wooden dowel", 1, "whittled wooden dowel set", PLANK, 1, FLINT)
CHISEL = Part("chisel", 1, "chisel", STONE, 8, key=ways.TOOLS["chisel"])  # with a pickaxe its stone costs a tenth of what it does with a sieve
MALLET = Part("mallet", 1, "wooden mallet", LOG, 5, key="/obj/item/weapon/hammer/tribalhammer")
WHEELS = Part("wheel", 2, "wooden wheel", LOG, 3, "chisel")
LASHING = Part("rope", 2, stack=ROPE)


def _metal(name, use, tool, level=2):
    """The same tool in better and better metal."""
    return tuple(Thing(f"{of[-1]} {name}", use, "equipment", "", "", "", 0, tuple(f"{metal} {name}" for metal in of), level=level + step, makes=key)
                 for step, (of, key) in enumerate(((("copper", "bronze"), f"soft {name}"), (("iron",), f"{tool}#iron"), (("steel",), f"{tool}#steel"))))


def _station(key, use, makes, level=1):
    """A place to work that she sets up at her workshop."""
    return Thing(key, use, "craft", "", "", "", 0, (key,), "yard", level, makes=makes)


THINGS = (
    # What she carries and wears: one good item for each job.
    Thing("pack basket", "carry", "equipment", "weaving", "pack basket", LOG, 4, ("pack basket", "pack frame", "backpack", "rucksack", "sling bag", "duffel bag"), "back"),
    Thing("axe", "cut", "equipment", "", "", "", 0, ("axe", "hatchet")),
    Thing("spade", "dig", "equipment", "basic_tools", "wooden spade", LOG, 3, ("spade", "shovel")),
    Thing("sharpened stick", "hunt", "equipment", "", "", "", 0, ("sharpened stick", "spear")),  # it never wears out, while a wood spear breaks after a few blows
    Thing("bucket", "hold water", "equipment", "pottery_storage", "bucket", PLANK, 2, ("bucket",)),
    Thing("sandals", "wear", "equipment", "weaving", "sandals", LOG, 1, ("sandal", "shoe", "boot", "moccasin"), "shoes"),
    Thing("travois", "haul", "equipment", "primitive_construction", "travois", LOG, 8, ("travois",), "yard"),
    Thing("cart", "haul", "equipment", "carts", "wooden cart", PLANK, 40, ("wooden cart",), "yard", 2, (CHISEL, WHEELS)),
    Thing("raft", "travel", "equipment", "carts", "raft", LOG, 10, ("raft",), "shore", 1, (LASHING,)),
    Thing("pickaxe", "mine", "equipment", "", "", "", 0, ("pickaxe",), makes=ways.PICKAXE),
    *_metal("hatchet", "cut", ways.HATCHET), *_metal("pickaxe", "mine", ways.PICKAXE), *_metal("shovel", "dig", ways.SHOVEL),
    Thing("mug", "clean water", "living", "pottery_storage", "wood mug", LOG, 1, ("wood mug",)),
    Thing("well", "well", "living", "primitive_construction", "timber well lining", LOG, 4, ("timber-lined well", "well"), "yard"),
    Thing("campfire", "fire", "home", "", "campfire", LOG, 4, ("campfire",), "yard"),
    # What makes a room a home, by the comforts the game counts (home_comfort.dm).
    Thing("mat", "floor", "home", "primitive_construction", "rush matting", LEAF, 1, ("rush matting",), "room"),
    Thing("torch mount", "light", "home", "primitive_construction", "torch mount", LOG, 1, ("torch mount",), "room"),
    Thing("sign", "name", "home", "primitive_construction", "custom rustic sign", LOG, 3, ("sign",), "room"),
    Thing("woven basket", "tidy", "home", "weaving", "woven basket", LEAF, 6, ("woven basket",), "room"),
    Thing("figurine", "art", "home", "ritual_worship", "wood figurine", LOG, 1, ("figurine",), "room"),
    Thing("stool", "furniture", "home", "basic_furniture", "joinery: pegged wooden stool", LOG, 2, ("stool",), "room", 1,
          (DOWELS, CHISEL, MALLET), ("chisel", "mallet")),
    # A first try at a craft that the rest does not cover.
    Thing("clay jug", "clay work", "craft", "pottery_storage", "unfired clay jug", CLAY, 2, ("unfired clay jug",), "yard"),
    # Her workshop.
    _station("charcoal clamp", "charcoal", ways.CLAMP), _station("kiln", "melting", "kiln"), _station("bloomery", "smelting", ways.BLOOMERY),
    _station("stone anvil", "smithing", ways.STONE_ANVIL), _station("iron anvil", "smithing", ways.IRON_ANVIL, 2),
    _station("steel-faced anvil", "smithing", ways.FACED_ANVIL, 3), _station("toolsmith's bench", "tool making", ways.TOOLSMITH),
    _station("grain mill", "milling", ways.MILL), _station("carburizing pot", "steel", ways.CARBURIZING_POT), _station("cementation furnace", "steel", ways.CEMENTATION, 2),
)
BY_KEY = {thing.key: thing for thing in THINGS}
SPADE, BUCKET = BY_KEY["spade"], BY_KEY["bucket"]


# What she has ---------------------------------------------------------------------------------------------------


def named(name, words):
    """True when a name holds one of these names as whole words: a hoe is not in "shoes", nor a spade in "spade head"."""
    name = scripts._lower(name)
    if any(piece in name and not any(piece in word for word in words) for piece in PIECES):
        return False
    return any(re.search(rf"\b{re.escape(word)}s?\b", name) for word in words)


def belongings(me):
    """Rows of everything she holds, carries and wears."""
    worn = prerequisites.fields(me, "worn_slots")
    rows = list(me.get("items") or []) + [row for slot, row in worn.items() if not slot.endswith("_store")]
    if not rows:
        rows = [me.get("left_hand"), me.get("right_hand")]
    return [row for row in rows if isinstance(row, dict)]


def shape(row):
    """What is left of a thing, 0 to 1: the game gives its condition in percent."""
    value = row.get("condition")
    return min(1.0, value / 100.0) if prerequisites.number(value) else 1.0


def carried(me, words):
    """The best thing of these names she has on her, or None."""
    return max((row for row in belongings(me) if named(row.get("name"), words)), key=shape, default=None)


def count(me, stack):
    """How much of a material she has on her."""
    if stack not in TYPES:
        return scripts.amount(me, stack)
    return sum(row.get("amount") or 1 for row in belongings(me) if scripts.item_type(row, TYPES[stack]))


def lying(sit, words, reach=4):
    """The nearest thing of these names on the ground, leaving out what she threw away."""
    old = memo(sit).get("old") or ()
    return sit.nearest(lambda row: row.get("item") and named(row.get("name"), words) and scripts._distance(row) <= reach and row.get("ref") not in old)


def standing(sit, words):
    """The nearest thing of these names that stands in view, loose or built."""
    return sit.nearest(lambda row: not row.get("mob") and named(row.get("name"), words))


def memo(sit):
    """What she keeps in mind about her work: tries of each recipe, dug tiles, thrown away things."""
    return sit.box.setdefault("work", {})


def given_up(sit, job):
    """True while a job has failed for good: until she learns a chapter, or its rest is over."""
    return (memo(sit).get("out") or {}).get(job, 0) > (sit.box.get("prosperity") or {}).get("played", 0)


def effort(thing, price=lambda key: None):
    """How much work a thing is, in logs. price tells what one of its parts costs her now, None where nobody knows."""
    each = lambda stack, amount: EFFORT.get(stack, 0) * amount  # noqa: E731
    cost = lambda part: price(part.key) if part.key else None  # noqa: E731
    return each(thing.stack, thing.amount) + sum(part.count * (each(part.stack, part.amount or 1) if cost(part) is None else cost(part)) for part in thing.parts)


# Hands ----------------------------------------------------------------------------------------------------------


def hands(me):
    """(what the working hand holds, what the other holds)."""
    left, right = me.get("left_hand"), me.get("right_hand")
    return (left, right) if me.get("active_hand") == "left" else (right, left)


def holds(item, name):
    """True when a hand holds that ("plank" is "woodplank planks" to the game)."""
    return isinstance(item, dict) and scripts._lower(name) in scripts._lower(item.get("name"))


def calm(me):
    """The step before a plain click: on harm intent a spade digs a trench and a tool strikes what it should work."""
    return [] if me.get("intent") in (None, "help") else [{"do": "intent", "intent": "help"}]


def free_hand(me, keep=""):
    """Steps that leave the working hand empty; keep names what the other hand should go on holding."""
    active, other = hands(me)
    if not isinstance(active, dict):
        return []
    if keep and isinstance(other, dict) and holds(active, keep) and not holds(other, keep):
        return [{"do": "swap_hand"}, {"do": "drop"}]
    return [{"do": "swap_hand"}] if not isinstance(other, dict) else [{"do": "drop"}]


def hold(me, name):
    """Steps that bring a thing she has on her into the working hand."""
    active, other = hands(me)
    if holds(active, name):
        return []
    return [{"do": "swap_hand"}] if holds(other, name) else free_hand(me) + [{"do": "take", "item": name}]


def hold_both(me, first, second):
    """Steps towards `first` in the working hand and `second` in the other; [] once she holds them so."""
    active, other = hands(me)
    if holds(other, second):
        return [] if holds(active, first) else ([{"do": "drop"}] if isinstance(active, dict) else []) + [{"do": "take", "item": first}]
    if holds(active, second) or holds(other, first):
        return [{"do": "swap_hand"}]
    if holds(active, first):
        return [{"do": "swap_hand"}] + ([{"do": "drop"}] if isinstance(other, dict) else []) + [{"do": "take", "item": second}]
    return ([{"do": "drop"}] if isinstance(active, dict) else []) + [{"do": "take", "item": second}]


def at_hand(sit, name):
    """Keep a tool where a craft finds it: in a hand, a pocket or the belt, or on the ground under her, never in a bag."""
    worn = prerequisites.fields(sit.me, "worn_slots")
    if any(holds(row, name) for row in list(hands(sit.me)) + list(worn.values())):
        return DONE
    if sit.nearest(lambda row: row.get("item") and scripts._distance(row) == 0 and named(row.get("name"), (name,))):
        return DONE
    if inside := carried(sit.me, (name,)):
        return [{"do": "drop", "material": inside["name"]}]
    loose = lying(sit, (name,))
    return [{"do": "pick_up", "target": loose["ref"]}] if loose else None


# Materials ------------------------------------------------------------------------------------------------------


def pile(sit, stack):
    """A loose pile of a material close by. A "woodplank handle" is no planks."""
    kind = TYPES.get(stack, "/obj/item/stack")
    fits = lambda row: scripts.item_type(row, kind) and (stack in TYPES or stack in scripts._lower(row.get("name")))  # noqa: E731
    return sit.nearest(lambda row: row.get("item") and fits(row) and scripts._distance(row) <= 4)


def planks(sit, wanted):
    """Finished planks: logs laid on the ground and cut with the axe, two from each."""
    need = scripts.axe(sit)
    if need != DONE:
        return need
    if count(sit.me, LOG):
        return [{"do": "drop", "material": LOG}]
    logs = pile(sit, LOG)
    return [{"do": "cut_logs", "target": logs["ref"]}] if logs else scripts.wood(sit, 1)


def _turf(row, kinds):
    kind = str(row.get("type", ""))
    return kind.startswith(kinds) and not kind.startswith("/turf/floor/dirt/underground")


def _diggable(sit):
    """The ground in view that a spade has not emptied yet, nearest first."""
    dug, here = memo(sit).setdefault("dug", {}), scripts.position(sit.me)
    rows = [row for row in sit.observation.get("terrain") or [] if isinstance(row, dict) and _turf(row, ("/turf/floor/dirt", "/turf/floor/grass"))
            and row.get("ref") in sit.refs and row.get("ref") not in sit.ignored]
    spot = lambda row: "{},{}".format(*scripts.place(here, row))  # noqa: E731
    return sorted(((row, spot(row)) for row in rows if dug.get(spot(row), 0) < DIGS), key=lambda pair: scripts._distance(pair[0]))


def digs(sit, thing):
    """True when a thing takes digging and she has no spade yet."""
    return (thing.stack == CLAY or thing.key == "well") and not carried(sit.me, SPADE.words)


def dig(sit, loads=1):
    """So many loads of dirt from beside her: the spade lifts the grass first, then brings the dirt up."""
    spade = carried(sit.me, SPADE.words)
    if not spade:
        return get(sit, SPADE)
    row, spot = next(iter(_diggable(sit)), (None, None))
    if not row:
        return scripts.explore(sit)
    dug = memo(sit)["dug"]
    if scripts._distance(row) > 1:
        dug[spot] = dug.get(spot, 0) + 1  # a tree or a rock may bar every way to it
        return [{"do": "go", "target": row["ref"]}]
    if steps := hold(sit.me, spade["name"]):
        return steps
    steps, cut = calm(sit.me), dug.get(spot, 0)
    cuts = max(1, min(loads + (not cut and _turf(row, ("/turf/floor/grass",))), DIGS - cut, CLICKS - len(steps)))
    dug[spot] = cut + cuts
    return steps + [{"do": "click", "target": row["ref"]}] * cuts


def stone(sit, wanted):
    """Stone sifted from bare earth, a unit in three minutes. Where only grass grows a spade bares some."""
    plan = scripts.sift_stone(sit)
    if plan[0]["do"] == "explore" and carried(sit.me, SPADE.words):
        return dig(sit)
    return plan


def clay(sit, wanted):
    """Clay: dirt dug with the spade, clicked with a bucket that holds water. Each pile makes two."""
    bucket = carried(sit.me, BUCKET.words)
    if not carried(sit.me, SPADE.words):
        return get(sit, SPADE)
    if not bucket:
        return get(sit, BUCKET)
    liquids = bucket.get("liquids")
    if (liquids.get("water", 0) if isinstance(liquids, dict) else 0) < WET:
        source = sit.nearest(sit.kit.skill_targets["drink"][0])
        if not source:
            return scripts.open_ice(sit) or scripts.to_water(sit) or scripts.explore(sit)
        return hold(sit.me, bucket["name"]) or [{"do": "fill_vessel", "target": source["ref"]}]
    piles = sorted((row for row in sit.rows() if row.get("item") and scripts.item_type(row, DIRT_PILE) and "dirt" in scripts._lower(row.get("name"))
                    and scripts._distance(row) <= 4), key=scripts._distance)
    # All the dirt she needs first, as far as it lies at her feet, then the water on all of it.
    lacking, state = math.ceil((wanted - count(sit.me, CLAY)) / 2) - len(piles), memo(sit)
    if not piles or lacking > 0 and not state.get("wetting") and any(scripts._distance(row) <= 2 for row, _ in _diggable(sit)):
        state["wetting"] = False
        return dig(sit, lacking)
    state["wetting"] = True
    if scripts._distance(piles[0]) > 1:
        return [{"do": "go", "target": piles[0]["ref"]}]
    if steps := hold(sit.me, bucket["name"]):
        return steps
    steps = calm(sit.me)
    return steps + [{"do": "click", "target": row["ref"]} for row in piles if scripts._distance(row) <= 1][:min(CLICKS - len(steps), int(liquids["water"] // WET))]


def rope(sit, wanted):
    """Rope: the sinew of a large animal, twisted in the hand a portion at a time."""
    if sinew := next((row for row in belongings(sit.me) if scripts.item_type(row, SINEW)), None):
        return hold(sit.me, sinew["name"]) or [{"do": "use"}]
    loose = sit.nearest(lambda row: row.get("item") and scripts.item_type(row, SINEW) and scripts._distance(row) <= 4)
    return [{"do": "pick_up", "target": loose["ref"]}] if loose else scripts.big_game(sit)


SOURCES = {LOG: scripts.wood, PLANK: planks, LEAF: scripts.leaves, STONE: stone, CLAY: clay, ROPE: rope}


def material(sit, stack, wanted):
    """The next step towards so much of a material in her hands or bags. None: she cannot get it by herself."""
    if count(sit.me, stack) >= wanted:
        return DONE
    loose = pile(sit, stack)
    if loose:
        return [{"do": "pick_up", "target": loose["ref"]}]
    return SOURCES[stack](sit, wanted) if stack in SOURCES else None


# Making ---------------------------------------------------------------------------------------------------------


def craft(sit, recipe, stack, **extra):
    """Craft from the stack in hand, unless the game has refused this recipe twice already."""
    tries = memo(sit).setdefault("tries", {})
    if tries.get(recipe, 0) >= GIVE_UP:
        return None
    tries[recipe] = tries.get(recipe, 0) + 1
    memo(sit)["making"] = recipe  # the next look tells whether it is there (prosperity.look)
    return [dict({"do": "craft", "recipe": recipe, "material": stack}, **extra)]


def made(sit, recipe):
    """What she tried to make is there: its tries start over."""
    memo(sit).get("tries", {}).pop(recipe, None)


def part(sit, need, carry=False, gather=True):
    """The next step towards the parts a thing takes. They may lie beside her while she works, unless she is to carry them.

    Without gather a part that already lies near or at home counts as there."""
    if not need.recipe:
        return material(sit, need.stack, need.count)
    near = [row for row in sit.rows() if row.get("item") and named(row.get("name"), (need.name,)) and scripts._distance(row) <= 4]
    beside = [] if carry else [row for row in near if scripts._distance(row) <= 1]
    have = sum(row.get("amount") or 1 for row in beside + [row for row in belongings(sit.me) if named(row.get("name"), (need.name,))])
    seen = memo(sit).setdefault("parts", {})
    if have + len(near) > seen.get(need.name, 0):
        made(sit, need.recipe)
    seen[need.name] = have + len(near)
    if have >= need.count:
        return DONE
    if away := [row for row in near if row not in beside]:
        return [{"do": "pick_up", "target": min(away, key=scripts._distance)["ref"]}] if gather else DONE
    if back := scripts.back_to(sit, need.name):
        return back if gather else DONE
    if need.key and (works := getattr(sit, "works", None)):  # set by prosperity.look(): maker.py stands above this module
        step = works.get(need.key)
        return works.take_up(need.key) if step == DONE and gather else step
    if need.name == "chisel" and count(sit.me, BONE) >= 4:
        return craft(sit, "bone chisel", BONE)
    step = material(sit, need.stack, need.amount)
    if step == DONE and need.tool:
        step = scripts.flint(sit) if need.tool == FLINT else DONE
        step = at_hand(sit, need.tool) if step == DONE else step
    return craft(sit, need.recipe, need.stack) if step == DONE else step


def make(sit, thing, spot=None, **extra):
    """Gather what a thing takes, go where it should stand (spot), and make it."""
    there = spot(sit) if spot else DONE
    for gather in (False, True):  # what is still to be made comes first: on the way to it she would only lay the other parts down again
        if gather and (works := getattr(sit, "works", None)):
            works.asked = tuple(need.name for need in thing.parts)
        for need in thing.parts:
            step = part(sit, need, bool(thing.tools) and there != DONE, gather)
            if step != DONE:
                return step
    step = material(sit, thing.stack, thing.amount)
    if step != DONE or there != DONE:
        return there if step == DONE else step
    for tool in thing.tools:
        step = at_hand(sit, tool)
        if step != DONE:
            return step
    if DOWELS in thing.parts and (steps := hold_both(sit.me, thing.stack, DOWELS.name)):
        return steps  # a joint is worked with the wood in one hand and the pegs in the other
    return craft(sit, thing.recipe, thing.stack, **extra)


def usable(sit, thing):
    """The one she has on her when it is good enough to go on with."""
    row = carried(sit.me, thing.words)
    return row if row and (thing.place == "back" or shape(row) > WORN) else None  # a bag with things in it is not thrown away


def in_place(sit, thing):
    """True unless a thing is meant to be worn and she does not wear one."""
    worn = prerequisites.fields(sit.me, "worn_slots").get(thing.place)
    return thing.place == "bag" or isinstance(worn, dict) and named(worn.get("name"), thing.words)


def get(sit, thing):
    """The next step towards having a thing on her, and worn where it is worn."""
    row = usable(sit, thing)
    if row:
        made(sit, thing.recipe)
        return DONE if in_place(sit, thing) else _wear(sit, row["name"], thing.place, prerequisites.fields(sit.me, "worn_slots").get(thing.place))
    if loose := lying(sit, thing.words):
        return [{"do": "pick_up", "target": loose["ref"]}]
    if back := scripts.back_to(sit, thing.key) or scripts.from_chest(sit, lambda name: named(name, thing.words)):
        return back
    if not thing.recipe:
        return scripts.axe(sit, another=True) if thing.key == "axe" else scripts.spear(sit, another=True)
    step = material(sit, thing.stack, thing.amount)
    if step == DONE and (worn_out := carried(sit.me, thing.words)):
        memo(sit)["dropping"] = thing.key  # its place on the ground is noted when she sees it lie there (prosperity.look)
        return [{"do": "drop", "material": worn_out["name"]}]
    return craft(sit, thing.recipe, thing.stack) if step == DONE else step


def _wear(sit, name, slot, sits):
    """Put a thing on. What sits in its place goes to the other hand first."""
    if steps := hold(sit.me, name):
        return steps
    if isinstance(sits, dict):
        other = hands(sit.me)[1]
        return [{"do": "swap_hand"}, {"do": "drop"} if isinstance(other, dict) else {"do": "take", "item": sits["name"]}, {"do": "swap_hand"}]
    return [{"do": "equip", "slot": slot}]


# Places --------------------------------------------------------------------------------------------------------

YARD = 12  # tiles from home within which she sets things up


def open_ground(sit, margin=1, keep=()):
    """{(x, y): height} of the ground in view that nothing stands on, margin tiles away from her buildings and without the tiles in keep."""
    here = scripts.position(sit.me)
    ground = blueprints.ground_heights(sit.observation, here) or {(here[0] + dx, here[1] + dy): 0 for dx in range(-3, 4) for dy in range(-3, 4)}
    taken = {scripts.place(here, row)[:2] for row in sit.observation.get("nearby") or []
             if isinstance(row, dict) and scripts._distance(row) < 99 and not row.get("item") and not row.get("mob")}
    for name, site in ((sit.box.get("prosperity") or {}).get("buildings") or {}).items():
        taken |= {(x + dx, y + dy) for x, y in blueprints.footprint(dict(site, name=name))
                  for dx in range(-margin, margin + 1) for dy in range(-margin, margin + 1)}
    return {tile: level for tile, level in ground.items() if level is not None and tile not in taken and tile not in keep}


def yard(sit, margin=1, beside=None, keep=()):
    """Open ground near home to make something large on: the step that gets her onto it, DONE once she stands there.

    margin is how many tiles stay free round her buildings, so nothing blocks a door. beside is a place it has to be next to,
    keep names tiles that have to stay free."""
    here, home = scripts.position(sit.me), scripts.base(sit)
    if home and not beside and scripts.away(here, home) > YARD:
        return scripts.go_home(sit)
    free = [tile for tile in open_ground(sit, margin, keep) if not beside or scripts.away((*tile, beside[2]), beside) == 1]
    if not free:
        return None if beside else scripts.explore(sit)
    heights = blueprints.ground_heights(sit.observation, here)
    spot = min(free, key=lambda tile: ((heights.get(tile) or 0) < blueprints.LOW, *blueprints.apart(tile, here), tile))
    return DONE if spot == here[:2] else [{"do": "travel", "x": spot[0], "y": spot[1]}]


def shore(sit):
    """Firm ground beside open water, to set a boat up on."""
    wet = [row for row in sit.observation.get("terrain") or [] if isinstance(row, dict) and str(row.get("type", "")).startswith(OPEN_WATER)
           and row.get("ref") in sit.refs]
    if not wet or str((sit.observation.get("here") or {}).get("type", "")).startswith(OPEN_WATER):
        return scripts.to_water(sit) or scripts.explore(sit)
    water = min(wet, key=scripts._distance)
    return DONE if scripts._distance(water) <= 1 else [{"do": "go", "target": water["ref"]}]
