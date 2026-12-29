"""Scripted task chains for Ada: the multi-step sequences the model used to direct one click at a time.

A script looks at what she carries and sees, and returns the next plan step toward its product, the way
`leather_next` and `build_next` already do. Scripts call each other for what they need first (an axe needs a
spear and sharpened flint), and return DONE once the product is in hand. Every step is a model-style plan
step ({"do": skill, "target": ref or 0}), so it runs through the same expansion and checks as the model's.
"""

import re
import time

import beasts
import blueprints
import leatherwork
import memory
import water as water_steps
import prerequisites

DONE = "done"
LAME, PRESSING = "broken arm", "hand held on a wound"  # what a hand that must not take anything is shown to hold (autopilot.favour)
TAKEN = (LAME, PRESSING)

PREY_RANGE = 8  # tiles: animals farther away are left to exploring or the director
PICKAXE = "/obj/item/weapon/material/pickaxe"
PICKAXE_HEAD = "/obj/item/weapon/material/part/pickaxe"
TOOL_HANDLE = "/obj/item/weapon/material/handle"
TOOL_BINDINGS = ("/obj/item/stack/sinew", "/obj/item/stack/material/rope", "/obj/item/stack/crude_twine")
PICKAXE_PART_RECIPES = {"bone pickaxe head": PICKAXE_HEAD, "stone pickaxe head": PICKAXE_HEAD, "wood handle": TOOL_HANDLE}


def _distance(row):
    try:
        return max(abs(int(row.get("dx"))), abs(int(row.get("dy"))))
    except (TypeError, ValueError):
        return 99


def _lower(name):
    return str(name or "").lower()


def position(me):
    """Where she stands: (x, y, z)."""
    return me.get("x"), me.get("y"), me.get("z")


def place(here, row):
    """Where a listed thing is."""
    return here[0] + row["dx"], here[1] + row["dy"], here[2]


def away(here, there):
    """Tiles between two places. Another level, or a place not known, is out of reach."""
    if None in tuple(here) or None in tuple(there) or here[2] != there[2]:
        return 999
    return max(abs(here[0] - there[0]), abs(here[1] - there[1]))


def base(sit):
    """Where she lives: before the door of her house, else at her research bench, else at the camp she made home. None before she has one."""
    if home := (sit.box.get("prosperity") or {}).get("home") or (sit.box.get("study") or {}).get("bench"):
        return tuple(home)
    camp = sit.box.get("home") or {}
    return (camp["x"], camp["y"], camp.get("z")) if "x" in camp and "y" in camp else None


def towards(here, there, short=2):
    """The walk to a place, stopping a little short of it: a fire is no place to stand."""
    side = lambda axis: there[axis] + _sign(here[axis] - there[axis]) * min(short, abs(here[axis] - there[axis]))  # noqa: E731
    return [{"do": "travel", "x": side(0), "y": side(1)}]


def go_home(sit):
    """The way home."""
    return towards(position(sit.me), base(sit))


REMEMBERED = 60  # tiles she walks back for a thing of hers she remembers
NIGHT_SIGHT = 2  # tiles she sees in any light


def back_to(sit, key, near=3, short=0):
    """The way back to a thing of hers she remembers standing or lying somewhere, or None. nearer than `near` she would see it."""
    place = ((sit.box.get("prosperity") or {}).get("things") or {}).get(key)
    here = position(sit.me)
    return towards(here, place, short) if place and near < away(here, place) <= REMEMBERED else None


def from_chest(sit, test):
    """What the chest in her house keeps: the way to it, then the click that takes it out. None when it has nothing whose name passes the test."""
    kept, here = (sit.box.get("prosperity") or {}).get("stores") or {}, position(sit.me)
    if not any(test(_lower(name)) for name in kept.get("names") or []) or away(here, kept["stand"]) > REMEMBERED:
        return None
    if away(here, kept["stand"]):
        return [{"do": "travel", "x": kept["stand"][0], "y": kept["stand"][1]}]
    chest = sit.nearest(lambda row: isinstance(row.get("contents"), list) and place(here, row) == tuple(kept["at"])) or {}
    thing = next((row for row in chest.get("contents") or [] if isinstance(row, dict) and row.get("ref") and test(_lower(row.get("name")))), None)
    if not thing:
        return None
    active, other = (sit.me.get(f"{side}_hand") for side in (("left", "right") if sit.me.get("active_hand") == "left" else ("right", "left")))
    spare = [] if not isinstance(active, dict) else [{"do": "swap_hand"}] if not isinstance(other, dict) else [{"do": "drop"}]
    return [{"do": "work", "steps": spare + [{"do": "click", "target": thing["ref"]}], "patience": 10, "why": f"take the {thing.get('name')} out of the chest"}]


def to_fire(sit, most=REMEMBERED):
    """The way back to the campfire she remembers, as near as she would see it in the dark too, or None. A fire that must have burnt out by now is gone."""
    place, here = ((sit.box.get("prosperity") or {}).get("things") or {}).get("campfire"), position(sit.me)
    if not place or not NIGHT_SIGHT < away(here, place) <= most:
        return None
    burns = ((sit.box.get("sites") or {}).get(memory.fire_site(place)) or {}).get("estimate_until")
    return towards(here, place, 1) if burns is None or burns > time.time() else None


def item_type(row, path):
    kind = str(row.get("type", "")) if isinstance(row, dict) else ""
    return kind == path or kind.startswith(path + "/")


def finished_tool(name, tool):
    """Fallback for the name-only worn and carried slots in older observations."""
    words = re.findall(r"[a-z]+", _lower(name))
    return tool in words and not {"head", "blade"}.intersection(words)


def tool_binding(items):
    return any(item_type(row, kind) and prerequisites.number(row.get("amount", 1)) and row.get("amount", 1) >= 1
               for row in items for kind in TOOL_BINDINGS)


def pickaxe_step(sit):
    """Use verified parts or a currently offered recipe. Leave missing stock to the director."""
    me = sit.me
    hands = [me.get("left_hand"), me.get("right_hand")]
    items = hands + list(me.get("items") or [])
    if any(item_type(row, PICKAXE) for row in items) or sit.carrying(lambda name: finished_tool(name, "pickaxe")):
        return 100, DONE
    if prerequisites.gate(me, "pickaxe") is False:
        return 0, None
    head = any(item_type(row, PICKAXE_HEAD) for row in items)
    handle = any(item_type(row, TOOL_HANDLE) for row in items)
    binding = tool_binding(items)
    checkpoint = 10 * head + 10 * handle + 2 * binding + sum(
        item_type(row, path) for row in hands for path in (PICKAXE_HEAD, TOOL_HANDLE))
    if not binding:
        return checkpoint, None
    if head and handle:
        return checkpoint, [{"do": "fit_pickaxe", "target": 0}]
    # The server lists only buildable recipes for today's active stack.
    offer = {str(label).split("/")[-1].split(" (", 1)[0] for label in me.get("craftable") or []}
    if not head and handle and prerequisites.gate(me, "pickaxe_head") is not False:
        for recipe in ("bone pickaxe head", "stone pickaxe head"):
            if recipe in offer:
                return checkpoint, [{"do": "craft", "recipe": recipe}]
    if head and not handle and prerequisites.gate(me, "tool_handle") is not False and "wood handle" in offer:
        return checkpoint, [{"do": "craft", "recipe": "wood handle"}]
    return checkpoint, None


def amount(me, word):
    """Total stack amount of carried or held items whose name contains word (1 per unstacked item)."""
    total = 0
    for row in me.get("items") or []:
        if isinstance(row, dict) and word in _lower(row.get("name")):
            value = row.get("amount")
            total += value if type(value) in (int, float) else 1  # half a log is common
    if total:
        return total
    names = [_lower((me.get(hand) or {}).get("name") if isinstance(me.get(hand), dict) else "") for hand in ("left_hand", "right_hand")]
    names += [_lower(str(item).split(" (", 1)[0]) for item in me.get("carried") or []]
    return sum(1 for name in names if word in name)


def explore(sit):
    return [{"do": "explore", "dir": sit.explore_dir}]


def _rock(sit):
    check = sit.kit.skill_targets["find_flint"][0]
    return sit.nearest(lambda row: check(row) and not row.get("item"))


def _has_blade(sit):
    return sit.carrying(leatherwork.is_blade)  # the same test the butcher skill uses to pick what she holds


def raw_flint(sit):
    rock = _rock(sit)
    return [{"do": "find_flint", "target": rock["ref"]}] if rock else explore(sit)


def is_raw_flint(name):
    return _lower(name) in ("flint", "flint stone")


def raw_flints(me):
    """How many unworked flints she holds or carries ("items" lists the hands, the pockets and the bags)."""
    rows = me.get("items") or [me.get("left_hand"), me.get("right_hand")]
    return sum(1 for item in rows if isinstance(item, dict) and is_raw_flint(item.get("name")))


def _spare_hand(sit):
    """Raw flint and something else fill both hands: the flint goes into a pocket or the bag, else the other thing is laid down by the rock."""
    worn = prerequisites.fields(sit.me, "worn_slots")
    bag = worn.get("back")
    pocket = isinstance(worn.get("uniform"), dict) and not all(isinstance(worn.get(slot), dict) for slot in ("l_store", "r_store"))
    if pocket or isinstance(bag, dict) and (bag.get("room") or 0) >= 1:
        return [{"do": "equip", "material": "flint"}]
    rock = _rock(sit)
    if rock and _distance(rock) > 1:
        return [{"do": "go", "target": rock["ref"]}]
    active = sit.me.get(f"{sit.me.get('active_hand')}_hand")
    return ([{"do": "swap_hand"}] if is_raw_flint(active.get("name")) else []) + [{"do": "drop"}]


def knap(sit, skill="knap"):
    """One raw flint struck with another: a sharp flake without the Stone Arms chapter, or ("knap_axe") a hand axe.

    With one hand she works the flint where it lies beside her."""
    raw = raw_flints(sit.me)
    loose = sit.nearest(lambda row: row.get("item") and is_raw_flint(row.get("name")) and _distance(row) <= 4)
    held = [sit.me.get(hand) for hand in ("left_hand", "right_hand")]
    if raw and loose and _distance(loose) <= 1 and any(isinstance(item, dict) and item.get("name") in TAKEN for item in held):
        return [{"do": skill, "target": loose["ref"]}]
    if raw >= 2:
        return [{"do": skill, "target": 0}]
    if raw and all(isinstance(item, dict) for item in held) and any(is_raw_flint(item.get("name")) for item in held):
        return _spare_hand(sit)  # the search needs a hand, and would drop the flint for it
    return [{"do": "pick_up", "target": loose["ref"]}] if loose else raw_flint(sit)


def flint(sit):
    """Sharpened flint: search a rock for flint, then sharpen it on the rock."""
    if sit.carrying(lambda n: "sharpened flint" in n):
        return DONE
    if prerequisites.gate(sit.me, "sharpen_flint") is False:
        return knap(sit)
    rock = _rock(sit)
    if not rock:
        return explore(sit)
    if sit.carrying(is_raw_flint):
        return [{"do": "sharpen_flint", "target": rock["ref"]}]
    return [{"do": "find_flint", "target": rock["ref"]}]


def has_spear(sit):
    return sit.carrying(lambda n: "sharpened stick" in n or "spear" in n)


def _in_hand(sit, test):
    for hand in ("left_hand", "right_hand"):
        item = sit.me.get(hand)
        name = item.get("name") if isinstance(item, dict) else item
        if name and name != "empty" and test(_lower(name)):
            return True
    return False


def _at_feet(sit, words):
    """Something of that name lying on her own tile, or None."""
    return sit.nearest(lambda row: row.get("item") and _distance(row) == 0 and any(word in _lower(row.get("name")) for word in words))


def stick(sit):
    """A plain stick in hand (sharpening takes one from a hand, not a pocket): break a branch off a tree, take its
    leaves, strip it, pick the stick up."""
    kit = sit.kit
    if _in_hand(sit, kit.is_plain_stick):
        return DONE
    loose = sit.nearest(lambda row: row.get("item") and kit.is_plain_stick(row.get("name")))
    if loose:
        return [{"do": "pick_up", "target": loose["ref"]}]
    cleared = sit.nearest(lambda row: row.get("branch") == "cleared")
    if cleared:
        return [{"do": "make_stick", "target": cleared["ref"]}]
    leafy = sit.nearest(lambda row: row.get("branch") == "leafy")
    if leafy:
        return [{"do": "pick_leaves", "target": leafy["ref"]}]
    tree = sit.nearest(lambda row: row.get("branches") not in (None, 0, False))
    if tree:
        return [{"do": "break_branch", "target": tree["ref"]}]
    return explore(sit)


def spear(sit, another=False):
    """A sharpened stick: sharpened flint, a stick, then sharpen the stick. Any spear or axe does, unless she wants another stick."""
    if sit.carrying(lambda n: "sharpened stick" in n) or not another and (has_spear(sit) or has_axe(sit)):
        return DONE
    need = flint(sit)
    if need != DONE:
        return need
    need = stick(sit)
    if need != DONE:
        return need
    return [{"do": "sharpen_stick", "target": 0}]


def knaps_axes(sit):
    """Whether she may knap a hand axe. It takes two flints and lasts five times as long as a flint tied to a stick with grass."""
    return prerequisites.knows(sit.me, "basic_tools")


def axe(sit, another=False, knapped=None):
    """An axe: a hand axe where she knows how and there is flint, else (or with `knapped` False) a flint axe: a sharpened
    stick, sharpened flint, then twine (two grass cuttings twisted) or sinew to bind them."""
    kit = sit.kit
    if has_axe(sit) and not another:
        return DONE
    if not has_axe(sit):  # the one she laid down is nearer than a new one
        lost = sit.nearest(lambda row: row.get("item") and leatherwork.is_axe(_lower(row.get("name"))) and _distance(row) <= 4)
        if lost or (there := back_to(sit, "axe") or from_chest(sit, leatherwork.is_axe)):
            return [{"do": "pick_up", "target": lost["ref"]}] if lost else there
    if knapped or knapped is None and knaps_axes(sit) and (raw_flints(sit.me) or _rock(sit)):
        return knap(sit, "knap_axe")
    handle = _at_feet(sit, ("sharpened stick",))
    need = DONE if handle else spear(sit, another=True)
    if need != DONE:
        return need
    need = flint(sit)  # the spear's sharpening may have used the flint up
    if need != DONE:
        return need
    cord = next((word for word in kit.binding_words if sit.carrying(lambda n: word in n)), "")
    under = _at_feet(sit, kit.binding_words)
    if cord and not under and prerequisites.fields(sit.me, "worn_slots").get("back") and not _in_hand(sit, lambda n: cord in n):
        return [{"do": "drop", "material": cord}]  # the binding does not look in the bag on her back, but it does under her feet
    if cord or under:
        if handle or _in_hand(sit, lambda n: "sharpened stick" in n):
            return [{"do": "bind_axe", "target": handle["ref"] if handle else 0}]
        return [{"do": "drop", "material": "sharpened stick"}]  # off her back: it is bound in the hand or on the ground
    if amount(sit.me, "grass cutting") >= 2:
        return [{"do": "twist_twine", "target": 0}]
    grass = sit.nearest(kit.skill_targets["cut_grass"][0])
    if grass:
        return [{"do": "cut_grass", "target": grass["ref"]}]
    return explore(sit)


def has_axe(sit):
    return sit.carrying(leatherwork.is_axe)


def wood(sit, logs=4):
    """At least `logs` wood logs: those that lie near, then an axe and the nearest tree (logs are picked up after chopping).

    When there are too few she makes the axe first: it takes both hands, and she would only lay the logs down again."""
    have = amount(sit.me, "log")
    if have >= logs:
        return DONE
    loose = [row for row in sit.rows() if row.get("item") and "log" in _lower(row.get("name")) and _distance(row) <= 4]
    if have + sum(row.get("amount") or 1 for row in loose) < logs and (need := axe(sit)) != DONE:
        return need
    if loose:
        return [{"do": "pick_up", "target": min(loose, key=_distance)["ref"]}]
    tree = sit.nearest(sit.kit.skill_targets["chop"][0])
    return [{"do": "chop", "target": tree["ref"]}] if tree else explore(sit)


def fell(sit, tree):
    """Fell this one tree, which stands in the way."""
    need = axe(sit)
    return [{"do": "chop", "target": tree["ref"]}] if need == DONE else need


def leaves(sit, bundles=2):
    """Leaf bundles (thatch roofing takes 2): pick up loose ones, pick the leaves off a leafy branch, or break a branch off a tree."""
    if amount(sit.me, "leaf") >= bundles:
        return DONE
    loose = sit.nearest(lambda row: row.get("item") and "leaf" in _lower(row.get("name")) and not row.get("branch") and _distance(row) <= 4)
    if loose:
        return [{"do": "pick_up", "target": loose["ref"]}]
    leafy = sit.nearest(lambda row: row.get("branch") == "leafy")
    if leafy:
        return [{"do": "pick_leaves", "target": leafy["ref"]}]
    tree = sit.nearest(lambda row: row.get("branches") not in (None, 0, False))
    if tree:
        return [{"do": "break_branch", "target": tree["ref"]}]
    return explore(sit)


def gather(sit, problem):
    """The step towards a blueprint piece's missing material ("gather leaf bundles ..."), or None when it is not one a script gathers."""
    text = _lower(problem)
    if "leaf" in text or "leaves" in text:
        return leaves(sit, 99)
    if "log" in text or "plank" in text or "wood" in text:
        return wood(sit, 99)
    if "stone" in text:
        return stone(sit)
    return None


def is_fire(sit, row):
    """A hearth, which warms, gives light and cooks. The furnaces that work metal or drive an engine are none, nor is a fire that stands in water."""
    return water_steps.is_fire(row) and not prerequisites.drowned(row) \
        and not str(row.get("type", "")).startswith(("/obj/structure/steel_works", "/obj/structure/furnace", "/obj/structure/heatsource"))


def _fire(sit):
    return sit.nearest(lambda row: is_fire(sit, row))


def out_of_the_water(sit):
    """The way to ground that no tide and no flood covers, None where she stands on such: a fire down here goes out and won't light again."""
    here, now = position(sit.me), sit.observation.get("here") or {}
    ground = blueprints.ground_heights(sit.observation, here)
    mine, flooded = ground.get(here[:2]), prerequisites.number(now.get("flood_band")) and now["flood_band"] > 0
    if not flooded and (mine is None or mine >= blueprints.LOW):
        return None
    least = max(blueprints.LOW, (mine or 0) + 1 if flooded else 0)
    high = [tile for tile, level in ground.items() if level is not None and level >= least]
    if high:
        spot = min(high, key=lambda tile: (*blueprints.apart(tile, here), tile))
        return [{"do": "travel", "x": spot[0], "y": spot[1]}]
    return explore(sit) if flooded else None


FIRE_LOGS = 4  # what a campfire takes


def campfire(sit, boils=False):
    """A fire in view, else a campfire: four wood logs, crafted on her own tile. To boil water (boils) only a campfire will do, no oven or stove."""
    if water_steps.fire(sit.observation) if boils else _fire(sit):
        return DONE
    need = wood(sit, FIRE_LOGS)
    if need != DONE:
        return need
    return out_of_the_water(sit) or [{"do": "craft", "recipe": "campfire", "material": "wood log"}]


QUENCHED = 90  # thirst level at which a water order is done
SIFT_STONE = {"do": "verb", "name": "Sift soil for resources", "choose": "Stone"}


SIFT_TURFS = ("/turf/floor/dirt", "/turf/floor/beach/sand")  # the game sifts only uncovered dirt or sand
LYING_NEAR = 6  # tiles she walks for a stone or a stick that lies about: sifting for one stone takes three minutes
STEP_DIRS = {(0, 1): "north", (0, -1): "south", (1, 0): "east", (-1, 0): "west",
             (1, 1): "northeast", (-1, 1): "northwest", (1, -1): "southeast", (-1, -1): "southwest"}


def _siftable(row):
    kind = str((row or {}).get("type", ""))
    return kind.startswith(SIFT_TURFS) and not kind.startswith("/turf/floor/dirt/underground") and not row.get("snow") and not row.get("taken")


def _sign(value):
    return (value > 0) - (value < 0)


def sift_stone(sit):
    """Sift a stone where she stands on dirt or sand; otherwise walk onto the nearest such tile first.

    Sifting anywhere else only says "Stand on uncovered, non-mineable dirt or sand", so asking again changes nothing."""
    if _siftable(sit.observation.get("here")):
        return [dict(SIFT_STONE)]
    rows = [row for row in sit.observation.get("terrain") or [] if isinstance(row, dict) and _siftable(row)
            and row.get("ref") not in sit.ignored]
    if not rows:
        return explore(sit)
    row = min(rows, key=_distance)
    if _distance(row) <= 1:
        return [{"do": "move", "dir": STEP_DIRS[(_sign(int(row["dx"])), _sign(int(row["dy"])))]}]
    return [{"do": "go", "target": row["ref"], "reach": 0}]


def _lying(sit, wanted):
    """The step that picks up what lies near, or None. wanted takes its name in small letters."""
    loose = sit.nearest(lambda row: row.get("item") and wanted(_lower(row.get("name"))) and _distance(row) <= LYING_NEAR)
    return [{"do": "pick_up", "target": loose["ref"]}] if loose else None


def stone(sit):
    """A stone block: one that lies near, as what she sifts falls at her feet, else she sifts for one."""
    return _lying(sit, lambda name: water_steps.STONE in name) or sift_stone(sit)


def water(sit, thirsty=True):
    """A drink of boiled water: the boil_water steps while they can run, else the chain that supplies what they lack
    (wood for a mug or fuel, a campfire, a stone block, a stick, or water in view), so thirst never waits on the model.

    With water in her mug she goes back to the fire she has, and only without one builds another. When her hands are too
    full for the mug it waits on the ground: she fetches what the boiling still lacks, and then goes back to it.
    She stops once she has drunk enough, but not with thirsty=False: then she wants it for something else (care.py)."""
    if thirsty and sit.levels.get("thirst", 0) >= QUENCHED:
        return DONE
    memo = sit.box.setdefault("work", {})
    steps, _, missing = water_steps.next_need(sit.observation)
    if steps:
        memo.pop("fetching", None)
        return [{"do": "boil_water"}]
    there = back_to(sit, "mug") if missing == "mug" else to_fire(sit) if missing == "fire" else None
    if there:  # it waits there until she has what she left it for: out of its sight she would only walk to and fro
        need = _lacking(sit, memo.get("fetching")) if (missing, memo.get("fetching")) != ("fire", "fire") else DONE
        if need != DONE:
            return need
        memo.pop("fetching", None)
        mug = water_steps.beside(sit.observation) if missing == "fire" else None
        return [{"do": "pick_up", "target": mug["ref"]}] if mug else there
    if missing in ("fire", "fuel", "stone", "stick"):
        memo["fetching"] = missing
        need = campfire(sit, boils=True) if missing == "fire" else _lacking(sit, missing)
    elif missing == "mug":
        need = wood(sit, 1)
    elif missing == "ice":
        return open_ice(sit)
    elif missing == "chapter":
        return None  # her prosperity sees to it that she learns it (prosperity.jobs)
    else:
        return to_water(sit) or explore(sit)
    return [{"do": "boil_water"}] if need == DONE else need


def _lacking(sit, what):
    """The next step towards what boiling lacks, DONE once she carries it."""
    if what == "stone":
        return DONE if sit.carrying(lambda name: water_steps.STONE in name) else stone(sit)
    if what == "stick":
        return DONE if water_steps.stick(sit.me) else _lying(sit, water_steps.is_stick) or stick(sit)
    return wood(sit, 4 if what == "fire" else 1) if what in ("fire", "fuel") else DONE


# What she hunts for food. Traders, pilgrims and pets are simple animals to the game too, so whatever is not named here is left alone.
GAME = tuple("/mob/living/simple_animal/" + kind for kind in (
    "deer", "rabbit", "goat", "sheep", "pig_", "boar_", "cattle", "bison", "horse", "camel", "chicken", "rooster", "turkey_", "pigeon", "parrot",
    "monkey", "frog", "lizard", "crab", "sea_turtle", "seagull", "pelican", "penguin"))
# The kinds among them that people keep.
STOCK = tuple("/mob/living/simple_animal/" + kind for kind in ("goat", "sheep", "pig_", "cattle", "horse", "camel", "chicken", "rooster", "turkey_"))


def somebodys(row):
    """True for an animal that is or may be somebody's. As long as the game does not say (`kept`), all of the kinds that people keep are spared."""
    kept = prerequisites.flag(row.get("kept"))
    return str(row.get("type", "")).startswith(STOCK) if kept is None else kept


def is_game(row):
    """True for an animal that she hunts for its meat: a wild one."""
    return str(row.get("type", "")).startswith(GAME) and "poison" not in _lower(row.get("name")) and not somebodys(row)


def _prey(sit, wanted=lambda row: True):
    kit = sit.kit
    return sit.nearest(lambda row: row.get("mob") and row.get("stat") in (None, 0) and _distance(row) <= PREY_RANGE and is_game(row)
                       and not kit.is_predator(row) and wanted(row))


READY_WORDS = ("roasted", "cooked", "berr", "fruit", "bread", "apple", "wild garlic")


def is_ready(name):
    """Food that needs no cooking, or has had it."""
    return any(word in _lower(name) for word in READY_WORDS)


def cook(sit, laid=False):
    """Raw food onto the fire in view, the fire lit once food lies on it (laid), and the cooked food off it. None without either."""
    kit = sit.kit
    cooked = sit.nearest(lambda row: row.get("item") and kit.is_food(row.get("name")) and is_ready(row.get("name")) and _distance(row) <= 3)
    if cooked:
        return [{"do": "pick_up", "target": cooked["ref"]}]
    fire = sit.nearest(lambda row: is_fire(sit, row) and prerequisites.flag(row.get("lit")) is not False) or _fire(sit)  # one that burns first
    if not fire:
        return None
    lit, fuel = fire.get("lit"), fire.get("fuel")
    if sit.carrying(lambda n: kit.is_food(n) and not is_ready(n)):
        if not lit and isinstance(fuel, (int, float)) and fuel < 1 and sit.carrying(kit.is_fuel):
            return [{"do": "fuel_fire", "target": fire["ref"]}]
        return [{"do": "cook", "target": fire["ref"]}]
    return [{"do": "light_fire", "target": fire["ref"]}] if laid and prerequisites.flag(lit) is False else None


KNOWN_WATER = 150  # tiles: farther than this she looks for new water instead
WATER_SEEN = 4  # tiles from which she would see it
SEA_WORDS = ("sea", "ocean", "salt")


def out_of_reach(sit, spot):
    """True for a well she remembers whose water stands too far down for her hands, while she has nothing to draw it with and can make nothing."""
    down = (sit.box.get("depths") or {}).get(memory.spot_key(spot.get("x"), spot.get("y"), spot.get("z")))
    return water_steps.too_deep({"water_down": down}) and not water_steps.can_boil(sit.observation)


def known_water(sit, kinds=("clean water", "unclean water")):
    """The place of the nearest water she remembers and cannot see from here, clean before unclean, or None."""
    x, y, z = position(sit.me)
    if type(x) is not int or type(y) is not int:
        return None
    places = sit.box.get("places") or {}
    for kind in kinds:
        known = []
        for spot in places.get(kind) or []:
            dx, dy = spot["x"] - x, spot["y"] - y
            far = max(abs(dx), abs(dy))
            if spot.get("z") == z and WATER_SEEN < far <= KNOWN_WATER and (spot["x"], spot["y"], z) not in sit.unreached and not out_of_reach(sit, spot) \
                    and not any(word in str(spot.get("name", "")).lower() for word in SEA_WORDS) and not beasts.about(sit.box, (spot["x"], spot["y"], z)):
                known.append((far, (spot["x"], spot["y"], z)))
        if known:
            return min(known)[1]
    return None


def open_ice(sit):
    """Frozen fresh water in view broken open with an axe, or None when there is none."""
    frozen = water_steps.ice(sit.observation)
    if not frozen:
        return None
    need = axe(sit)
    return [{"do": "break_ice", "target": frozen["ref"]}] if need == DONE else need


def to_water(sit, kinds=("clean water", "unclean water")):
    """The way back to water she remembers, up to where she sees it, or None."""
    sit.water_place = known_water(sit, kinds)  # a walk there that fails takes it off the list (routines.py)
    return towards(position(sit.me), sit.water_place) if sit.water_place else None


TRAP_TARGET = 2  # traps of hers in view before the traps script counts its work as done


def material(me, word):
    """Amount of a plain material stack she carries or holds ("stone", "rope"), not tools named after it."""
    total = 0
    for row in me.get("items") or []:
        if not isinstance(row, dict):
            continue
        name = _lower(row.get("name")).split(" (", 1)[0].strip()
        if name in (word, word + "s"):
            value = row.get("amount")
            total += value if type(value) in (int, float) else 1  # half a log is common
    return total


def _my_traps(sit):
    return [row for row in sit.rows() if row.get("mine") and ("trap" in row or "fish" in row)]


def tend_traps(sit):
    """The next step at one of her traps that needs a hand (a catch, a sprung trap, fish in a weir), or None."""
    kit = sit.kit
    ready = sit.nearest(kit.trap_ready)
    return [{"do": "check_trap", "target": ready["ref"]}] if ready else None


def traps(sit):
    """Snares and deadfalls set nearby and tended: take catches and butcher them, reset sprung traps, craft and set
    new ones from 2 rope (snare) or 2 stone (deadfall). DONE once TRAP_TARGET traps stand and none needs her."""
    kit = sit.kit
    need = tend_traps(sit)
    if need:
        return need
    carcass = sit.nearest(lambda row: kit.skill_targets["butcher"][0](row) and _distance(row) <= 2)
    if carcass:
        need = flint(sit) if not _has_blade(sit) else DONE
        return need if need != DONE else [{"do": "butcher", "target": carcass["ref"]}]
    if len(_my_traps(sit)) >= TRAP_TARGET:
        return DONE
    if sit.carrying(kit.is_trap_kit):
        taken = {(row.get("dx"), row.get("dy")) for row in sit.rows() if "trap" in row or "fish" in row}
        ground = sit.nearest(lambda row: kit.is_trap_ground(row) and (row.get("dx"), row.get("dy")) not in taken)
        return [{"do": "set_trap", "target": ground["ref"]}] if ground else explore(sit)
    if material(sit.me, "stone") >= 2:
        return [{"do": "craft", "recipe": "deadfall trap", "material": "stone"}]
    if material(sit.me, "rope") >= 2:
        return [{"do": "craft", "recipe": "snare", "material": "rope"}]
    return DONE  # nothing to make traps from: the director decides whether to gather stone or rope


def hunt(sit):
    """Food: butcher a dead animal in view, gather what grows wild, or arm herself and kill the nearest animal that is not a predator."""
    kit = sit.kit
    if sit.carrying(lambda n: kit.is_food(n)):
        return DONE
    need = tend_traps(sit)  # a catch in one of her traps is a hunt already won
    if need:
        return need
    carcass = sit.nearest(kit.skill_targets["butcher"][0])
    if carcass:
        need = flint(sit) if not _has_blade(sit) else DONE
        return need if need != DONE else [{"do": "butcher", "target": carcass["ref"]}]
    if step := fetch_meat(sit):
        return step
    plant = sit.nearest(kit.skill_targets["forage"][0])
    if plant:
        return [{"do": "forage", "target": plant["ref"]}]
    prey, searched = _prey(sit), search_ground(sit)
    greens = prerequisites.fields(sit.me, "diet").get("vitamins") in ("low", "depleted")  # meat brings none, and without any she gets scurvy
    if prey and (has_spear(sit) or has_axe(sit)) and not (greens and searched):
        return [{"do": "attack", "target": prey["ref"]}]
    if searched:
        return searched
    need = spear(sit)
    if need != DONE:
        return need
    return explore(sit)


MEAT_RANGE, MEAT_KEEPS = 40, 1200  # tiles she goes back for meat, and seconds it is worth going back for


def fetch_meat(sit):
    """The step towards food that lies here, or None. Raw meat waits until there is a fire: the flint and the logs for one
    take both hands, so she would only lay it down again. She remembers where it lies."""
    here, memo = position(sit.me), sit.box.setdefault("work", {})
    food = sit.nearest(lambda row: row.get("item") and sit.kit.is_food(row.get("name")) and _distance(row) <= 4)
    if food and not is_ready(food.get("name")) and None not in here:
        memo["meat"] = [*place(here, food), int(time.time())]
    if food and (is_ready(food.get("name")) or _fire_known(sit)):
        memo.pop("meat", None)
        return [{"do": "pick_up", "target": food["ref"]}]
    spot = memo.get("meat")
    if not spot:
        return [{"do": "pick_up", "target": food["ref"]}] if food else None
    far = away(here, spot[:3])
    if not food and far <= 1 or far > MEAT_RANGE or time.time() - spot[3] > MEAT_KEEPS:
        memo.pop("meat")  # eaten, rotten or too far away
        return None
    if _fire_known(sit):
        return towards(here, spot, 1)
    step = campfire(sit)
    return None if step == DONE else step


def _fire_known(sit):
    """A fire in view, or one of hers near by that must still burn."""
    return bool(_fire(sit)) or to_fire(sit, MEAT_RANGE) is not None


# Animals large enough to give sinew.
BIG_GAME = tuple("/mob/living/simple_animal/" + kind for kind in ("deer", "goat", "sheep", "pig_", "boar_", "cattle", "bison", "horse", "camel"))


def big_game(sit):
    """A large animal for its sinew: butcher a dead one in view, or arm herself and go after a living one."""
    large = lambda row: str(row.get("type", "")).startswith(BIG_GAME)  # noqa: E731
    carcass = sit.nearest(lambda row: sit.kit.skill_targets["butcher"][0](row) and large(row))
    need = (flint(sit) if not _has_blade(sit) else DONE) if carcass else spear(sit)
    if need != DONE:
        return need
    if carcass:
        return [{"do": "butcher", "target": carcass["ref"]}]
    prey = _prey(sit, large)
    return [{"do": "attack", "target": prey["ref"]}] if prey else explore(sit)


def search_ground(sit):
    """Search the ground underfoot for mushrooms where the game says some are left, or None."""
    return [{"do": "verb", "name": "Forage For", "text": "food"}] if (sit.observation.get("here") or {}).get("forage") else None


SCRIPTS = {
    "flint": flint,
    "stick": stick,
    "spear": spear,
    "axe": axe,
    "pickaxe": lambda sit: pickaxe_step(sit)[1],
    "wood": wood,
    "leaves": leaves,
    "campfire": campfire,
    "water": water,
    "hunt": hunt,
    "traps": traps,
}
ALIASES = {"sharpened flint": "flint", "make_flint": "flint", "make_spear": "spear", "sharpened stick": "spear",
           "make_axe": "axe", "flint axe": "axe", "gather_wood": "wood", "logs": "wood", "wood logs": "wood",
           "leaf": "leaves", "leaf bundles": "leaves", "thatch": "leaves", "fire": "campfire", "drink": "water", "boil_water": "water", "food": "hunt", "meat": "hunt",
           "trap": "traps", "snare": "traps", "snares": "traps", "deadfall": "traps", "trapping": "traps",
           "study": "progress", "research": "progress", "learn": "progress"}


def name_of(text):
    text = str(text or "").strip().lower().replace("-", "_")
    text = ALIASES.get(text, text)
    return text if text in SCRIPTS else ""


# Words in a plain-sentence plan step ("Chop tree for wood logs") and the script that does it, most specific first.
TEXT_SCRIPTS = (
    (("research", "study", "chapter", "bench"), "progress"),
    (("trap", "snare", "deadfall"), "traps"),
    (("water", "drink", "boil", "mug", "thirst"), "water"),
    (("hunt", "meat", "prey", "butcher", "food"), "hunt"),
    (("campfire", "fire"), "campfire"),
    (("axe", "hatchet"), "axe"),
    (("spear",), "spear"),
    (("flint",), "flint"),
    (("leaf", "leaves", "thatch", "roof"), "leaves"),
    (("wood", "log", "chop", "tree", "lumber"), "wood"),
    (("stick", "branch"), "stick"),
)


def from_text(text):
    """The script a plain-sentence plan step asks for, or "" ("Find water" -> water, "Chop tree for wood logs" -> wood)."""
    words = re.findall(r"[a-z]+", str(text or "").lower())
    if "pickaxe" in words and words[0] in ("make", "craft", "fit", "assemble", "lash"):
        return "pickaxe"
    for keys, script in TEXT_SCRIPTS:
        if any(word.startswith(key) for word in words for key in keys):
            return script
    return ""


def ladder(sit):
    """The early survival ladder as a script name, or "" once a camp has its tools and fire (then the director leads)."""
    if not has_axe(sit) and knaps_axes(sit) and raw_flints(sit.me):
        return "axe"  # knapped from flint alone: a blade made of this one would only fill the hand that wants the second
    if not _has_blade(sit) and not has_axe(sit):
        return "flint"
    if not has_axe(sit) and not has_spear(sit) and not knaps_axes(sit):
        return "spear"  # the flint axe's handle
    if not has_axe(sit):
        return "axe"
    if not _fire(sit):
        return "campfire"
    return ""
