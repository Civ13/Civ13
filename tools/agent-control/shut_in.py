"""A way out for somebody with walls on every side.

The last log of a wall against a rock face, a tree grown across the only gap or somebody else's wall can close her in. A player in there takes
a hammer to a finished wall that holds nothing up, or hits it with whatever is at hand until it gives way, and so does she.
blueprints.py keeps her from building herself in to begin with.
"""
import blueprints
import goods
import prerequisites
import scripts

BLOWS = 25  # in one turn, about as many seconds: a request takes 32 steps
TURNS = 30  # at one wall before she leaves it be: a stick takes three hundred blows for a wall of logs
HAMMER = "/obj/item/weapon/hammer"
# What she hits a wall with, hardest first: a blow takes a fifth of its force off the wall (covers.dm attackby).
STRIKERS = tuple("/obj/item/weapon/" + kind for kind in (
    "material/spear", "material/hatchet", "material/sword", "material/pickaxe", "branch/sharpened", "hammer", "material/shovel", "flint/sharpened",
    "melee", "branch", "plough", "material/kitchen/utensil/knife"))
STICK = "digging stick"  # two logs, made without any tool


def way_out(sit):
    """The steps through whatever closes her in, or None while there is a way on foot or nothing here gives way."""
    observation, here = sit.observation, blueprints._here(sit.observation)
    if here is None or prerequisites.fields(observation, "here").get("storey"):
        return None
    ground, spent = blueprints.ground_heights(observation, here), sit.box.get("shut_in") or {}
    gives = lambda row: blueprints.is_tree(row) or str(row.get("type", "")).startswith("/obj/covers/") and spent.get(row.get("ref"), 0) < TURNS  # noqa: E731
    found = blueprints.way_from(here[:2], ground, blueprints.barred(observation, here), gives)
    if not found:
        sit.box.pop("shut_in", None)
        return None
    (x, y), row = found
    if (x, y) != here[:2]:
        return [{"do": "work", "steps": [{"do": "walk_to", "x": x, "y": y}], "patience": 30, "why": f"walk to the {row.get('name')} that closes her in"}]
    if blueprints.is_tree(row):
        return _listed(scripts.fell(sit, row))
    return _strike(sit, row)


def _listed(steps):
    return steps if isinstance(steps, list) else None


def _strike(sit, wall):
    """A turn's blows at a wall beside her, with the hardest thing within her reach."""
    turns = sit.box.setdefault("shut_in", {})
    hammer, tool = _within_reach(sit, (HAMMER,)), _within_reach(sit, STRIKERS)
    if hammer and not turns.get(wall["ref"]):
        tool = hammer  # on help intent it takes the wall apart whole, unless a roof rests on it
    if not tool:
        return [{"do": "craft", "recipe": STICK, "material": goods.LOG}] if scripts.material(sit.me, goods.LOG) >= 2 else None
    if tool.get("dx") is not None:
        return [{"skill": "pick_up", "target": tool["ref"]}]
    turns[wall["ref"]] = turns.get(wall["ref"], 0) + 1
    blow = {"do": "click", "target": wall["ref"]}
    steps = [{"do": "intent", "intent": "help"}, blow] if tool is hammer else [{"do": "intent", "intent": "harm"}, *[blow] * BLOWS, {"do": "intent", "intent": "help"}]
    return [{"do": "work", "steps": [dict(step, soft=True) for step in goods.hold(sit.me, tool["name"]) + steps], "patience": 4 * BLOWS,  # a slow server stretches it
             "why": f"break a way out through the {wall.get('name')}"}]


def _within_reach(sit, kinds):
    """The first of these kinds that is in her hands, on her or on the ground under her or beside her, or None."""
    mine = [item for item in (*goods.hands(sit.me), *(sit.me.get("items") or [])) if isinstance(item, dict)]
    lying = [row for row in sit.observation.get("nearby") or [] if isinstance(row, dict) and row.get("item") and abs(row.get("dx") or 0) + abs(row.get("dy") or 0) <= 1]
    for kind in kinds:
        for item in mine:
            if str(item.get("type", "")).startswith(kind):
                return {"name": item.get("name")}
        for row in lying:
            if str(row.get("type", "")).startswith(kind):
                return row
    return None
