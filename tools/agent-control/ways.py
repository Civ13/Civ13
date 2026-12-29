"""Every way one person can come by a thing in the game, and what it costs alone.

The ways are the hand recipes of the recipe catalog, what an anvil and a toolsmith's bench make, and the jobs written
out below: chopping, mining, smelting, casting, burning charcoal, making steel. A thing goes by its key in the catalog:
"/material/iron" for a stack, the full type path for the rest. Nothing here looks at the world; maker.py does the work.

A cost is in logs: chopping one takes about half a minute. A tool or a station is paid for once, however many
things are made with it, so each price holds the cost of a unit and the set of things that must be made for it first.
"""
import json
import math
import pathlib
import re
from typing import NamedTuple

import techtree

NOMINAL = 5  # ways are compared by the price of so many
STACK = "/obj/item/stack/material/"
NEEDS = techtree.ROOT / "config" / "craft_needs.json"

# Materials.
LOG, PLANK, STONE, LEAF, CLAY = "/material/wood", "/material/wood/soft", "/material/stone", "/material/leaf", "/material/clay"
BONE, RAWHIDE, LEATHER, ROPE, GLASS = "/material/bone", "/material/rawhide", "/material/leather", "/material/rope", "/material/glass"
COPPER, TIN, BRONZE, BRASS, ZINC, LEAD = ("/material/" + metal for metal in ("copper", "tin", "bronze", "brass", "zinc", "lead"))
SILVER, GOLD, IRON, STEEL, BLISTER = "/material/silver", "/material/gold", "/material/iron", "/material/steel", "/material/steel/blister"
SINEW, TWINE, RUBBER = "/obj/item/stack/sinew", "/obj/item/stack/crude_twine", "/material/rubber"
COTTON, FLAX, WOOL, CLOTH, WOOLCLOTH, RAGS = ("/material/" + fibre for fibre in ("cotton", "flax", "wool", "cloth", "woolcloth", "rags"))
PETROLEUM = "petroleum"  # by the unit, in a bucket
ORE = "/obj/item/stack/ore/"
SAND, CHARCOAL, SPONGE, PIG, COKE = ORE + "glass", ORE + "charcoal", ORE + "iron_sponge", ORE + "iron_pig", ORE + "coke"
FAT = "/obj/item/weapon/reagent_containers/food/snacks/animalfat"
GROWN = "/obj/item/weapon/reagent_containers/food/snacks/grown/"
WHEAT = GROWN + "wheat"
FLOUR = "/obj/item/weapon/reagent_containers/food/condiment/flour"
POUCH = "/obj/item/weapon/reagent_containers/food/drinks/gunpowder"  # for gunpowder
# Tools. Any kind of one does.
HATCHET, PICKAXE, SHOVEL = ("/obj/item/weapon/material/" + tool for tool in ("hatchet", "pickaxe", "shovel"))
KNIFE = "/obj/item/weapon/material/kitchen/utensil/knife"
TOOLS = {"hatchet": HATCHET, "knife": KNIFE, "hammer": "/obj/item/weapon/hammer", "wrench": "/obj/item/weapon/wrench",
         "chisel": "/obj/item/weapon/chisel", "screwdriver": "/obj/item/weapon/screwdriver", "wirecutters": "/obj/item/weapon/wirecutters",
         "crowbar": "/obj/item/weapon/crowbar", "welder": "/obj/item/weapon/weldingtool"}
FLINT_AXE, HAND_AXE = HATCHET + "/tribal/flint", HATCHET + "/tribal/hand_axe"
WOOD_SPADE, SIEVE = "/obj/item/weapon/material/shovel/spade/wood", "/obj/item/weapon/resource_sieve"
HANDLE, SPEAR = "/obj/item/weapon/material/handle", "/obj/item/weapon/material/spear"
BUCKET, PENCIL, CABLE = "/obj/item/weapon/reagent_containers/glass/bucket", "/obj/item/weapon/pen/pencil", "/obj/item/stack/cable_coil"
MUG = "/obj/item/weapon/reagent_containers/food/drinks/drinkingglass/wood"
SHARD = "/obj/item/weapon/material/shard"  # of flint, glass or obsidian: it cuts bare feet
PLOUGH = "/obj/item/weapon/plough"
SOLID = ("/obj/structure", "/obj/item/weapon/reagent_containers/glass/barrel")  # nobody walks over these where they stand; fuel tanks are barrels
SPLINT = "/obj/item/stack/medical/splint/wooden"
LEAVES_WORN = "/obj/item/clothing/under/leaves_skirt/au_naturel"  # two leaves make it, and it is quickly torn into strips that bind a wound
BANDAGE, TRAUMA_KIT, YARROW = ("/obj/item/stack/medical/" + dressing for dressing in ("bruise_pack", "advanced/bruise_pack", "wild_herb/yarrow"))
HEAD = "/obj/item/weapon/material/part/"
# Clay ware: an unfired piece and the same piece fired.
WARE = "/obj/item/weapon/clay/mold"
POT, JUG, INGOT_MOLD = WARE + "/claypot/fired", WARE + "/clayjug/fired", WARE + "/fired"
# Stations.
CAMPFIRE = "/obj/structure/oven/fireplace"
STONE_ANVIL, IRON_ANVIL = "/obj/structure/anvil/stone", "/obj/structure/anvil"
FACED_ANVIL, STEEL_ANVIL = "/obj/structure/anvil/steel_faced", "/obj/structure/anvil/steel"
KILN, BLOOMERY = "/obj/structure/furnace/kiln", "/obj/structure/furnace"
CLAMP, CARBURIZING_POT, CEMENTATION = "/obj/structure/charcoal_clamp", "/obj/structure/carburizing_pot", "/obj/structure/steel_works/cementation"
TOOLSMITH, MILL, LOOM = "/obj/structure/component_workbench/toolsmith", "/obj/structure/mill", "/obj/structure/loom"
FURNACE, STEAM_ENGINE, LAMP = "/obj/structure/heatsource", "/obj/structure/engine/external/steam", "/obj/structure/lamp/lamp_small"
BAKELIZER = "/obj/structure/bakelizer"
STEPS = "/obj/structure/loft_stairs/cellar"  # down into her mine (deep_mine.py)
FRAME = "/obj/item/machine_frame"  # what heavy machines are built on
PART = "/obj/item/machine_part/"  # shafts, gears, bearings
# The lorry (lorry.py).
CAR_FRAME, WHEEL, AXIS = ("/obj/structure/vehicleparts/" + part for part in ("frame/wood", "movement", "axis/car"))
SEAT, TANK = "/obj/structure/bed/chair/drivers", "/obj/item/weapon/reagent_containers/glass/barrel/fueltank/small"
TRAVOIS, HOT_BULB, ENGINE_MAKER = "/obj/structure/closet/crate/travois", "/obj/structure/engine/internal/hotbulb", "/obj/item/weapon/enginemaker"

# Any of these will do.
GROUPS = {
    "anvil": (STONE_ANVIL, IRON_ANVIL, FACED_ANVIL, STEEL_ANVIL),
    "iron anvil": (IRON_ANVIL, FACED_ANVIL, STEEL_ANVIL),
    "steel anvil": (FACED_ANVIL, STEEL_ANVIL),
    "vessel": (POT, JUG),
    "cup": (MUG, BUCKET, JUG),  # holds the water and the tannin for a hide
    "lacing": (SINEW, ROPE, TWINE),
    "grain": (WHEAT, GROWN + "oat", GROWN + "barley"),
    "blade": (KNIFE, HATCHET),
    "dressing": (BANDAGE, TRAUMA_KIT, YARROW),
    # Tools of the first metals, by either of them.
    **{f"soft {name}": (tool + "#copper", tool + "#bronze") for name, tool in (("pickaxe", PICKAXE), ("hatchet", HATCHET), ("shovel", SHOVEL), ("spear", SPEAR))},
    # Machine parts an engine can be built with: wood and bone will not do.
    **{f"metal {name}": tuple(f"{PART}{name}#{metal}" for metal in ("bronze", "iron", "steel")) for name in ("shaft", "gear", "bearing")},
}
LASHED = {"stone", "sandstone", "bone"}  # heads of these are tied to their handle
# Another kind of thing lies under the same path: split wood under logs, palm and fern under leaves, every furnace under the bloomery,
# sails and tracks under the wheel, a pilot's seat under the driver's.
EXACT = {LOG, LEAF, BLOOMERY, IRON_ANVIL, FURNACE, WHEEL, SEAT}
# The seasons a crop grows in, by the game's names for them. The others grow in all of them.
GROWS = {COTTON: ("SPRING", "SUMMER", "Wet Season", "Dry Season")}
# Stacks that do not go by the name of their material.
STACKS = {PLANK: STACK + "woodplank", "/material/barbedwire": STACK + "barbwire"}
# Which anvil works which metal: stone does for the soft ones, lead and steel want a steel face.
ANVILS = {**dict.fromkeys((COPPER, TIN, BRONZE, BRASS, ZINC, SPONGE), "anvil"), **dict.fromkeys((IRON, GOLD, SILVER), "iron anvil"),
          **dict.fromkeys((STEEL, LEAD), "steel anvil")}

# What a half written chapter lets its reader build roughly, though another chapter teaches it (demonstrations.dm).
KITS = {LAMP: "electricity"}
# Recipes that ask for a name or a color, want a key or a faction, or are fitted in a way of their own. A garment asks for its
# colors only when it is used in the hand, so it can be worn as it comes.
CLOTHING, STORAGE = "/obj/item/clothing/", "/obj/item/weapon/storage/"  # each kind of these is a thing of its own
AWKWARD = re.compile(r"custom|signpost|gravestone|market stall|tin can|passport|locked|faction|^joinery|motorcycle|boat frame|seal", re.I)
ROUNDS_ONLY = "Outside Persistence only"  # how the catalog marks what a lasting land refuses to build from bars (sand_casting.dm)
# Recipes that want a second material held in the other hand, by a part of their title and in the game's order (produce_recipe()
# in stack.dm). The catalog does not tell about these.
HELD = (("bell stand", COPPER, 3), ("chimalli", LEATHER, 2), ("aztec harness", LEATHER, 0.2), ("primitive wood armor", ROPE, 3),
        ("primitive bone hair-pipe armor", ROPE, 3), ("doge hat", GOLD, 1), ("doge outfit", GOLD, 1), ("gold laurel crown", GOLD, 1), ("leaf crown", LEATHER, 2),
        ("fiendish headdress", BONE, 2), ("black african mask", "/material/cowpelt", 2), ("fortress wall", "/material/stonebrick", 8),
        ("arabic turban helmet", IRON, 3), ("emirate turban", IRON, 3), ("grandfather clock", GLASS, 2), ("standing clock", GLASS, 2),
        ("wooden house door", GLASS, 2), ("plague doctor mask", "/obj/item/stack/medical/advanced/herbs", 2), ("khepresh war crown", GOLD, 1),
        ("steppe leather helmet", IRON, 2), ("leather skullcap helmet", IRON, 2), ("television", IRON, 4), ("napoleonic bearskin hat", BRONZE, 2),
        ("fire lance", SPEAR, 1), ("electronic circuits", IRON, 1), *((drill, STEEL, 20) for drill in ("industrial drill", "hydraulic fracturing rig",
        "powered soil sifter", "powered river concentrator", "powered stamp mill")))
CAST = ("copper", "bronze")  # metals whose tool heads come out of a mold
# What an anvil makes only out of a filled mold, never from bars.
MOLD_ONLY = {"axes", "knives", "swords", "machetes", "keys"}
# The Crafting an anvil asks for, and recipes by a word of their title (recipe_skill_needs.dm).
SMITH = 1.2
SKILLS = (("locomotive", 1.9), ("cannon", 1.8), ("catapult", 1.8), ("carriage", 1.7), ("matchlock", 1.55), ("musket", 1.55), ("fuel pump", 1.35),
          ("statue", 1.35), ("clock", 1.35), ("fire lance", 1.25), ("wall", 1.1), ("well", 1.1), ("iron door", 1.1), ("electronics", 2.2), ("powered", 2.2))


class Way(NamedTuple):
    makes: str
    takes: tuple = ()  # ((key, how many), ...); the first is the stack worked in the hand
    count: int = 1  # how many one go makes
    tools: tuple = ()  # must be within reach
    stations: tuple = ()  # must stand
    chapter: str = ""  # what one must have learned
    era: int = 0  # the land's first and last era for it
    last: int = 99
    since: int = 0  # the era it came up in
    how: str = "craft"  # the job in maker.JOBS that does it
    recipe: str = ""  # its title, or what the job needs to know
    work: float = 0.3  # the time it takes itself, in logs
    skill: float = 0.0  # the Crafting it asks for
    both: bool = False  # the second of what it takes is held in the other hand, so no draft can be

    @property
    def id(self):
        return f"{self.how} {self.recipe or self.takes[0][0] if self.takes else self.recipe} > {self.makes}"

    @property
    def search(self):
        """What she walks the land for on this way: animals serve for hides and sinew, each crop has a seed of its own."""
        return "game" if self.how in ("hunt", "tan") else f"farm {self.recipe}" if self.how == "farm" else self.how


def path(key):
    """The type path of a key."""
    if not key.startswith("/material/"):
        return key
    name = key[len("/material/"):]
    return STACKS.get(key) or STACK + ("pelt/" if "pelt" in name else "") + name


def fits(kind, key, name=""):
    """True when a thing of this type (and name) will do for a key or a group.

    What a tool or its head is made of shows only in its name, and a key asks for it at its end: "#iron". A head of stone
    or bone does not do for one that is not asked for: it has to be lashed."""
    if key in GROUPS:
        return any(fits(kind, option, name) for option in GROUPS[key])
    wanted, _, of = path(key).partition("#")
    kind, made_of = str(kind or ""), name.lower().removeprefix("precise ").split(" ")[0]  # as one that was cut on a lathe is called
    if of and of != made_of or not of and made_of in LASHED and wanted.startswith(HEAD):
        return False
    return kind == wanted or (key not in EXACT and not key.startswith((WARE, CLOTHING, STORAGE)) and kind.startswith(wanted + "/"))


def key_of(kind):
    """The key of a type path."""
    kind = str(kind)
    known = next((key for key, stack in STACKS.items() if stack == kind), None)
    return known or ("/material/" + kind[len(STACK):] if kind.startswith(STACK) else kind)


# The jobs that no recipe describes ------------------------------------------------------------------------------


def _ware():
    """Clay ware fired over a campfire."""
    shapes = ("", "/axehead", "/pickaxe", "/shovel", "/spearhead", "/arrowhead", "/parts", "/knife", "/claypot", "/clayjug")
    return [Way(WARE + shape + "/fired", ((WARE + shape, 1), (LOG, 1)), stations=(CAMPFIRE,), how="fire", work=1.0) for shape in shapes]


def _cast():
    """Metal melted in a fired vessel in the kiln, poured into a mold and worked out of it on the anvil."""
    ores = {COPPER: ((ORE + "copper", 1),), TIN: ((ORE + "tin", 1),), ZINC: ((ORE + "zinc", 1),), LEAD: ((ORE + "lead", 1),),
            SILVER: ((ORE + "silver", 1),), GOLD: ((ORE + "gold", 1),),
            BRONZE: ((ORE + "copper", 1), (ORE + "tin", 1)), BRASS: ((ORE + "copper", 1), (ORE + "zinc", 1))}
    ways = [Way(metal, tuple(ore) + ((LOG, 0.3),), tools=("vessel", INGOT_MOLD), stations=("kiln", ANVILS[metal]), chapter="bronze_working",
                how="cast", recipe=metal.rsplit("/", 1)[-1], work=0.3, skill=SMITH) for metal, ore in ores.items()]
    for metal in (COPPER, BRONZE):
        for head, shape, units in (("pickaxe", "/pickaxe", 3), ("shovel", "/shovel", 2), ("axehead/hatchet", "/axehead", 3)):
            takes, of = tuple((ore, units * each) for ore, each in ores[metal]) + ((LOG, 1),), metal.rsplit("/", 1)[-1]
            ways.append(Way(f"{HEAD}{head}#{of}", takes, tools=("vessel", WARE + shape + "/fired"), stations=("kiln", "anvil"), chapter="bronze_working",
                            how="cast", recipe=of, work=1.0, skill=SMITH))
    return ways


# Ore -> (how much work a unit is with a pickaxe, by sifting, the first era it is found in, its name in the sifting menu).
# Mined under her shop (deep_mine.py), where one face in three shows iron, one in eight copper, and three in a hundred lead. A gem is any rough one.
ORES = {"copper": (0.5, 6.0, 0, "Copper ore"), "tin": (1.2, 6.0, 0, "Tin ore"), "iron": (0.4, 6.0, 1, "Iron ore"), "zinc": (2.0, 6.0, 1, "Calamine (zinc ore)"),
        "coal": (1.0, 6.0, 2, "Coal"), "saltpeter": (2.0, 6.0, 2, "Saltpeter"), "sulphur": (2.0, 6.0, 2, "Sulphur"), "lead": (2.0, 6.0, 2, "Lead ore"),
        "bauxite": (0.6, None, 4, ""), "uranium": (6.0, None, 5, ""), "silver": (6.0, None, 0, ""), "gold": (12.0, None, 0, ""), "gem": (25.0, None, 0, "")}
HARDEST = {"uranium": PICKAXE + "#steel"}  # the pickaxe an ore wants when not every one will do


def _gathered():
    ways = [
        Way(LOG, how="wood", tools=(HATCHET,), work=1.0),
        Way(PLANK, ((LOG, 1),), 2, tools=(HATCHET,), how="planks", work=0.4),
        Way(LEAF, how="leaves", work=1.5),
        Way(CLAY, how="clay", tools=(SHOVEL, BUCKET), work=3.0),
        Way(STONE, how="quarry", tools=(PICKAXE,), work=0.3),
        Way(STONE, how="sift", recipe="Stone", work=6.0),
        Way(SAND, how="sift", recipe="Sand", work=6.0),
        Way(FLINT_AXE, how="axe", work=6.0),
        Way(HAND_AXE, how="axe", chapter="basic_tools", work=3.0),
        Way(TWINE, how="twine", work=1.0),
        Way(SINEW, how="hunt", work=16.0),  # nobody knows how far off the next large animal is
        Way(BONE, how="hunt", work=10.0),
        Way(RAWHIDE, how="hunt", work=16.0),
        Way(FAT, how="hunt", work=16.0),
        Way(ROPE, ((SINEW, 1),), how="twist", work=0.3),
        Way(RAGS, ((LEAVES_WORN, 1),), 3, how="tear", work=0.4),
        Way(LEATHER, how="tan", tools=("cup",), work=12.0),
        Way(WHEAT, how="farm", recipe="grain", tools=(PLOUGH, "blade"), work=20.0),
        *(Way(fibre, count=2, how="farm", recipe=fibre.rsplit("/", 1)[-1], tools=(PLOUGH, "blade"), work=12.0) for fibre in (COTTON, FLAX)),
        Way(PETROLEUM, how="draw", tools=(BUCKET,), work=0.2),
    ]
    for ore, (mined, sifted, era, name) in ORES.items():
        ways.append(Way(ORE + ore, how="mine", tools=(HARDEST.get(ore, PICKAXE),), era=era, recipe=ore, work=mined))
        if sifted:
            ways.append(Way(ORE + ore, how="sift", recipe=name, era=era, work=sifted))
            ways.append(Way(ORE + ore, how="sift", recipe=name, era=era, tools=(SIEVE,), work=sifted * 2 / 3))
    return ways


def _smelted():
    return [
        Way(CHARCOAL, ((LOG, 2),), stations=(CLAMP,), how="burn", recipe="clamp", work=0.1),
        Way(SPONGE, ((ORE + "iron", 1), (LOG, 1.3)), stations=(BLOOMERY,), how="burn", recipe="bloomery", work=0.1),
        Way(IRON, ((SPONGE, 1),), stations=("anvil",), how="hammer", work=0.1, skill=SMITH),
        Way(BLISTER, ((IRON, 1.25), (CHARCOAL, 1.7)), stations=(CARBURIZING_POT,), how="burn", recipe="carburizing pot", work=0.2),
        Way(BLISTER, ((IRON, 1.25), (CHARCOAL, 1.4)), stations=(CEMENTATION,), how="burn", recipe="cementation", work=0.1),
        Way(GLASS, ((SAND, 1), (LOG, 0.2)), stations=(CAMPFIRE,), how="fire", work=0.2),
        Way(FACED_ANVIL, ((STEEL, 5),), stations=(IRON_ANVIL,), chapter="steelmaking", how="face", work=1.0, skill=SMITH),
        Way(FLOUR, (("grain", 1),), stations=(MILL,), chapter="resource_processing", how="mill", work=0.5),
        *(Way(cloth, ((fibre, 1),), stations=(LOOM,), chapter="weaving", how="weave", work=0.1) for cloth, fibre in ((CLOTH, COTTON), (WOOLCLOTH, WOOL))),
        Way(RUBBER, ((PETROLEUM, 10), (LOG, 1)), tools=(TOOLS["wrench"], CABLE), stations=(FURNACE, STEAM_ENGINE, BAKELIZER), chapter="combustion",
            how="bake", recipe="rubber", work=0.5),
    ]


# The catalog -----------------------------------------------------------------------------------------------------


def _number(text):
    found = re.search(r"\d+(?:\.\d+)?", str(text))
    return float(found.group()) if found else 0.0


def _time(recipe):
    found = re.search(r"time (\d+) deciseconds", recipe.get("conditions", ""))
    return 0.1 + (int(found.group(1)) / 300 if found else 0.1)


def _since(recipe):
    """The era a recipe comes from, 0 when the catalog does not know it."""
    era = recipe.get("era_sort")
    return era if isinstance(era, int) and era < 99 else 0


def _inputs(recipe):
    return [(techtree._key(item.get("id", "")), _number(item.get("quantity", "1")) or 1) for item in recipe.get("inputs", [])]


def _crafted(recipe, needs):
    """A hand recipe, with the tools and further materials the game wants within reach."""
    key = techtree._key(recipe["outputs"][0]["id"])
    need = needs.get(path(key), {})
    if AWKWARD.search(recipe["name"].replace("custom", "") if key.startswith(CLOTHING) else recipe["name"]) or ROUNDS_ONLY in recipe.get("conditions", ""):
        return None
    if need.get("water") or need.get("metal_parts") or need.get("hold_inputs"):
        return None
    takes, lacing = _inputs(recipe), need.get("lacing") or 0
    held = next(((stuff, each) for title, stuff, each in HELD if title in recipe["name"].lower()), None)
    if held and lacing and held[0] in GROUPS["lacing"]:  # laced from the same pile
        held, lacing = (held[0], held[1] + lacing), 0
    takes += ([held] if held else []) + ([("lacing", lacing)] if lacing else [])
    stuff = takes[0][0].rsplit("/", 1)[-1]
    key += "#" + stuff if key.startswith(HEAD) and stuff in LASHED else ""
    return Way(key, tuple(takes), tools=tuple(TOOLS[tool] for tool in need.get("tools", ()) if tool in TOOLS), chapter=(recipe.get("research_nodes") or [""])[0],
               last=recipe.get("maximum_era") or 99, since=_since(recipe), recipe=recipe["name"], work=_time(recipe),
               skill=next((level for word, level in SKILLS if word in recipe["name"].lower()), 0.0), both=bool(held))


def _forged(recipe):
    """A piece hammered from bars on the anvil: a menu for the kind of thing, then one for the thing."""
    category = re.search(r'category "([^"]+)"', recipe.get("conditions", ""))
    eras = re.search(r"Era ordinals (\d+) through (\d+)", recipe.get("conditions", ""))
    takes = _inputs(recipe)
    if not category or category.group(1) in MOLD_ONLY or len(takes) != 1 or takes[0][0] not in (IRON, STEEL, BRONZE):
        return None
    metal, units = takes[0]
    name, makes = re.sub(r" \[[a-z]+\]$", "", recipe["name"]), techtree._key(recipe["outputs"][0]["id"])
    makes += "#" + metal.rsplit("/", 1)[-1] if makes.startswith(PART) else ""  # an engine takes no wooden ones
    return Way(makes, ((metal, units),), stations=(ANVILS[metal],), chapter=(recipe.get("research_nodes") or [""])[0],
               era=int(eras.group(1)) if eras else 0, last=int(eras.group(2)) if eras else 99, since=_since(recipe), how="forge",
               recipe=f"{category.group(1)}|{name} - {int(units)} {metal.rsplit('/', 1)[-1]}", work=0.2 + units / 30, skill=SMITH)


def _catalog(recipes, needs):
    for recipe in recipes:
        kind = recipe.get("kind", "")
        if not recipe.get("outputs") or not recipe.get("inputs"):
            continue
        way = None
        if kind == "Material / global":
            way = _crafted(recipe, needs)
        elif kind == "Anvil":
            way = _forged(recipe)
        elif kind == "Toolsmith":
            takes = _inputs(recipe)
            metal = takes[0][0]
            if metal in ANVILS:
                way = Way(f"{techtree._key(recipe['outputs'][0]['id'])}#{metal.rsplit('/', 1)[-1]}", tuple(takes), stations=(TOOLSMITH, ANVILS[metal]),
                          chapter=recipe["research_nodes"][0], how="toolsmith", recipe=recipe["name"].split(" ", 2)[2].capitalize(), work=0.5, skill=SMITH)
        elif kind == "Tool assembly":
            (head, _), handle, *binding = _inputs(recipe)
            makes, lacing = techtree._key(recipe["outputs"][0]["id"]), (("lacing", 1),) if binding else ()
            for of in ([recipe["name"].split()[1]] if binding else CAST):
                yield Way(makes if binding else f"{makes}#{of}", ((f"{head}#{of}", 1), handle) + lacing, chapter=recipe["research_nodes"][0],
                          how="fit", recipe=recipe["name"], work=0.2)
        if way:
            yield way


class Price(NamedTuple):
    value: float  # what NOMINAL of them cost, first tools and stations included
    unit: float
    first: frozenset  # what must be made before the first one
    way: Way


ALTERNATIVES = 3  # prices kept for one thing


def _add(prices, price):
    """prices, cheapest first, with a new one that is cheaper or needs fewer things made first. None when it is neither.

    Stone is cheapest with a pickaxe, but the first pickaxe is made of stone picked out of the soil."""
    if any(old.value <= price.value + 0.001 and old.first <= price.first for old in prices):
        return None
    kept = sorted([old for old in prices if not (price.value <= old.value and price.first <= old.first)] + [price], key=lambda one: one.value)
    if len(kept) > ALTERNATIVES:  # the one that needs least made first always stays
        plain = min(kept, key=lambda one: (len(one.first), one.value))
        kept = kept[:ALTERNATIVES] if plain in kept[:ALTERNATIVES] else kept[:ALTERNATIVES - 1] + [plain]
    return kept if price in kept else None


class Ways:
    def __init__(self, recipes, needs):
        self.ways = _gathered() + _smelted() + _ware() + _cast() + list(_catalog(recipes, needs))
        self.by_key, self.by_chapter, self.by_id = {}, {}, {way.id: way for way in self.ways}
        for way in self.ways:
            self.by_key.setdefault(way.makes, []).append(way)
            if way.chapter:
                self.by_chapter.setdefault(way.chapter, []).append(way)
        self.standing = {used for way in self.ways for used in way.stations + way.tools}  # paid for once
        self.used = self.standing | {used for way in self.ways for used, _ in way.takes}
        self.lessons = [way for way in self.ways if way.how == "craft" and way.takes[0][1] >= 2 and not way.makes.startswith(SOLID)]
        self._options, self._prices, self._reach = {}, {}, {}

    def options(self, used):
        """The things she could make that would do for a key or a group."""
        if used not in self._options:
            keys = [key for key in self.by_key if fits(path(key).partition("#")[0], used, key.partition("#")[2])]
            keys += [key for key in GROUPS.get(used, ()) if key in self.by_key and key not in keys]
            if used == "kiln":
                keys = [key for key in self.by_key if key.startswith(KILN)]
            self._options[used] = tuple(keys)
        return self._options[used]

    def prices(self, known, era, owned=frozenset(), bad=frozenset(), weary=frozenset()):
        """What everything costs somebody who has learned these chapters and has these tools and stations: {key: [Price, ...]}.

        Starts from what is gathered and lowers the rest until nothing changes. weary holds (Way.search, logs): what looking in vain adds to the work."""
        asked = (frozenset(known), era, frozenset(owned), frozenset(bad), frozenset(weary))
        if asked not in self._prices:
            if len(self._prices) > 12:
                self._prices.clear()
            self._prices[asked] = self._weigh_all(*asked)
        return self._prices[asked]

    def reach(self, known, era, learned=""):
        """Every key somebody with these chapters could make, whatever it costs; learned is one more chapter."""
        asked = (frozenset(known), era, learned)
        if asked not in self._reach:
            if len(self._reach) > 200:
                self._reach.clear()
            have = set(self.reach(known, era)) if learned else set()
            left = [way for way in self.ways if way.makes not in have and self.open(way, known, era, learning=learned)]
            met, count = {}, -1
            while count != len(have):
                count = len(have)
                for way in left:
                    if way.makes not in have and all(self._met(used, have, met) for used in [key for key, _ in way.takes] + list(way.tools + way.stations)):
                        have.add(way.makes)
                left = [way for way in left if way.makes not in have]
            self._reach[asked] = frozenset(have)
        return self._reach[asked]

    def _met(self, used, have, met):
        if not met.get(used):
            met[used] = any(key in have for key in self.options(used))
        return met[used]

    def could(self, used, known, era, learned=""):
        """True when they could make something that does for a key or a group."""
        return self._met(used, self.reach(known, era, learned), {})

    def open(self, way, known, era, bad=frozenset(), learning=""):
        """True when she may use a way now. learning is a chapter she is studying: its recipes work with the draft in hand."""
        taught = not way.chapter or way.chapter in known or learning and learning in (way.chapter, KITS.get(way.makes))
        return bool(taught) and way.era <= era <= way.last and way.id not in bad

    def _weigh_all(self, known, era, owned, bad, weary):
        more = dict(weary)
        ways = [way._replace(work=way.work + more[way.search]) if way.search in more else way for way in self.ways if self.open(way, known, era, bad)]
        best = {}
        changed = True
        while changed:
            changed, cheap = False, {}
            for way in ways:
                price = self._weigh(way, best, owned, cheap)
                if price and (prices := _add(best.get(way.makes, []), price)):
                    best[way.makes], changed = prices, True
        return best

    def cheapest(self, used, best, cheap=None, without=""):
        """The best price for a key or a group that needs no `without` made first, or None when she cannot make any."""
        if cheap is None or used not in cheap:
            found = sorted((price for key in self.options(used) for price in best.get(key, ())), key=lambda price: price.value)
            if cheap is not None:
                cheap[used] = found
        else:
            found = cheap[used]
        return next((price for price in found if without not in price.first), None)

    def _weigh(self, way, best, owned, cheap=None):
        unit, first = way.work, set()
        for used, each in way.takes:
            price = self.cheapest(used, best, cheap, way.makes)  # a pickaxe is not mined for with the pickaxe being made
            if not price:
                return None
            unit += each * price.unit
            first |= price.first
        for used in way.tools + way.stations:
            if used in owned:
                continue
            price = self.cheapest(used, best, cheap, way.makes)
            if not price or price.way.makes == way.makes:
                return None
            first |= price.first | {price.way.makes}
        unit /= way.count
        return Price(unit * NOMINAL + sum(best[key][0].unit for key in first), unit, frozenset(first), way)

    def cost(self, way, count, best, have):
        """What so many cost by this way with what she has already (have tells how many of a key), or None."""
        runs = math.ceil(count / way.count)
        total, first = way.work * runs, set()
        for used, each in way.takes:
            short = each * runs - have(used)
            if short > 0:
                price = self.cheapest(used, best, without=way.makes)
                if not price:
                    return None
                total += short * price.unit
                first |= price.first
        for used in way.tools + way.stations:
            if have(used) < 1:
                price = self.cheapest(used, best, without=way.makes)
                if not price or price.way.makes == way.makes:
                    return None
                first |= price.first | {price.way.makes}
        return total + sum(best[key][0].unit for key in first)


_loaded = {}


def load(catalog=None):
    """The ways of the game's own catalog, read once."""
    source = str(catalog or techtree.CATALOG)
    if source not in _loaded:
        recipes = json.loads(pathlib.Path(source).read_text(encoding="utf-8"))["recipes"]
        _loaded[source] = Ways([recipe for recipe in recipes if techtree._is_global(recipe)], json.loads(NEEDS.read_text(encoding="utf-8")))
    return _loaded[source]


GROUPS["kiln"] = (KILN, KILN + "/stone", KILN + "/sandstone", KILN + "/stone/campfire")
