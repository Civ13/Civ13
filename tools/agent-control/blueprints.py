"""Blueprints: planned buildings the autopilot places piece by piece.

A blueprint is a small grid drawn north-up. Each symbol is a piece; the planner picks the next missing
piece, the tile to stand on, the direction to face and the recipe to build it from what she carries.
Progress is read from what the game shows at each tile, with the structure ledger in memory covering
tiles out of view.

The game puts a crafted structure on the tile the crafter stands on (stack.dm produce_recipe: new
result_type(user.loc)), so walls, doors, supports and furniture are built standing on their own tile.
A roof is the exception: thatch roofing is "use"d and roofs get_step(user, user.dir), so it is built
from a neighbouring tile. Crafted items, roofing included, drop at the crafter's feet.
The log wall recipe lays only the bottom log: three more are laid on it by hand (log_wall_building.dm),
and until then the wall stops neither eyes nor arrows.

The project state is a plain dict, saved in the character's memory file:
    {"name", "x", "y", "z", "tries": {"x,y": n}, "skipped": ["x,y"], "unavailable": [recipe], "started"}
x, y is the north-west corner of the grid.
"""

import collections
import math
import re
import time

# North-up grids: "#" wall, "D" door, "s" roof support, "b" bed, "t" table, "c" chest, "." open floor.
# Every tile inside the walls ("s", "b", "t", "c", ".") is roofed.
BLUEPRINTS = {
    "hut": {
        "about": "a 2x2 room: walls, a door, a roof support, a thatch roof and a bed",
        "grid": ["####",
                 "#b.#",
                 "#s.#",
                 "##D#"],
    },
    "cabin": {
        "about": "a 3x2 room: walls, a door, a roof support, a thatch roof, a bed and a chest for her stores",
        "grid": ["#####",
                 "#bsc#",
                 "#...#",
                 "##D##"],
    },
    "house": {
        "about": "a 3x3 room: walls, a door, a roof support, a thatch roof, a bed, a chest and a table",
        "grid": ["#####",
                 "#bct#",
                 "#.s.#",
                 "#...#",
                 "##D##"],
    },
}

# Material key -> (what to call it, words that match the stack's in-game name). The game names stacks
# "wood logs", "stone blocks" and "leaf bundles" (material use_name + sheet name), singular when one is left.
LISTING_CAP = 64  # an older game lists at most this many nearby things. A newer one tells how many it left out: `unlisted`, `unlisted_standing`
SIGHT = 2  # tiles round her it lists them from for certain: at night no more is made out, and a fire where she stands tells nothing about the dark beyond it
MATERIALS = {
    "wood": ("wood logs", ("wood log", "wooden plank")),
    "planks": ("finished planks", ("woodplank plank", "finished plank")),
    "stone": ("stone blocks", ("stone block",)),
    "leaves": ("leaf bundles", ("leaf bundle", "leaves")),
}
# Symbol -> (role, the words that show it is built, recipe choices in order as (recipe, material key)).
# Log and straw walls come with the stone-age baseline (primitive_construction); stone walls need stone masonry.
PIECES = {
    "#": ("wall", ("wall",), (("log wall", "wood"), ("straw wall", "wood"), ("stone wall", "stone"))),
    "D": ("door", ("door",), (("rustic door", "wood"), ("primitive wood fence door", "wood"), ("roman door", "stone"))),
    "s": ("roof support", ("roof support",), (("roof support", "wood"),)),
    "b": ("bed", ("bed",), (("bed", "planks"),)),
    "t": ("table", ("table",), (("table", "wood"),)),
    "c": ("chest", ("chest",), (("hewn log chest", "wood"),)),
}
ROOF = ("roof", ("roof",), (("thatch roofing", "leaves"),))
KINDS = tuple({"role": role, "words": words} for role, words, _ in (*PIECES.values(), ROOF))
ROOFING = "roofing"  # the roofbuilder item: "thatch roofing"
INTERIOR = "sbtc."
DENSE_ROLES = ("wall", "door", "table", "chest", "roof support")  # what a character cannot step onto once built
# Build order: walls, the support, the roof, furniture, and the door last so the room stays open.
ORDER = {"wall": 0, "roof support": 1, "roof": 2, "bed": 3, "table": 4, "chest": 4, "door": 5}
COST = {"stone wall": 8, "log wall": 4, "straw wall": 1, "rustic door": 4, "primitive wood fence door": 3,
        "roman door": 5, "roof support": 2, "bed": 4, "table": 4, "hewn log chest": 6, "thatch roofing": 2}
ALSO = {"straw wall": ("hay", 4)}  # what a recipe takes besides its material; without it the game builds nothing and says "ok" all the same
MAX_TRIES = 3
LOAD = 40  # logs or leaves she fetches in one go for a building that still takes as many
DIRS = {"north": (0, 1), "south": (0, -1), "east": (1, 0), "west": (-1, 0)}
STEEP = 2.5  # a storey stands three units high (STOREY_HEIGHT_LEVELS), less half a unit's slack
PLANT = "/obj/structure/wild"  # what grows wild
BLOCKING_TERRAIN = ("water", "river", "lake", "sea", "ocean", "rock", "mountain", "wall", "cliff", "lava")


def names():
    return sorted(BLUEPRINTS)


def pieces(project):
    """Every piece of a project: dicts with key, x, y, z, role, words, choices and order."""
    plan = BLUEPRINTS[project["name"]]
    grid = plan["grid"]
    out = []
    for row, line in enumerate(grid):
        for col, symbol in enumerate(line):
            x, y = project["x"] + col, project["y"] - row
            if symbol in PIECES:
                role, words, choices = PIECES[symbol]
                out.append({"key": f"{x},{y}", "x": x, "y": y, "z": project["z"], "role": role, "words": words,
                            "choices": choices, "order": ORDER[role]})
            if symbol in INTERIOR:
                role, words, choices = ROOF
                out.append({"key": f"{x},{y}:roof", "x": x, "y": y, "z": project["z"], "role": role, "words": words,
                            "choices": choices, "order": ORDER[role]})
    return sorted(out, key=lambda p: (p["order"], -p["y"], p["x"]))


def interior(project):
    plan = BLUEPRINTS[project["name"]]["grid"]
    return {(project["x"] + col, project["y"] - row) for row, line in enumerate(plan) for col, symbol in enumerate(line) if symbol in INTERIOR}


def footprint(project):
    plan = BLUEPRINTS[project["name"]]["grid"]
    return {(project["x"] + col, project["y"] - row) for row, line in enumerate(plan) for col in range(len(line))}


def _here(observation):
    me = observation.get("self", {})
    x, y, z = me.get("x"), me.get("y"), me.get("z")
    return (x, y, z) if isinstance(x, int) and isinstance(y, int) else None


def _rows_at(observation, here):
    """(x, y) -> rows of things the game lists on that tile."""
    at = {}
    for row in list(observation.get("nearby") or []) + list(observation.get("terrain") or []):
        if isinstance(row, dict) and isinstance(row.get("dx"), int) and isinstance(row.get("dy"), int):
            at.setdefault((here[0] + row["dx"], here[1] + row["dy"]), []).append(row)
    return at


def _named(piece, name):
    """True when a name is this piece's kind of structure (a roof is not a roof support or roofing)."""
    name = str(name or "").lower()
    if piece["role"] == "roof":
        return "roof" in name and "support" not in name and "roofing" not in name
    return any(word in name for word in piece["words"])


def logs_missing(row):
    """How many logs a log wall in view still lacks to its full height."""
    return row.get("logs_missing") or 0


def _matches(piece, row):
    return _named(piece, row.get("name")) and not row.get("item") and not logs_missing(row)


def wear(row):
    """What the game says of a wall or roof that wants work: how long it has to stand, cracks, a log wall's open corners and gaps."""
    return {sign: row[sign] for sign in ("ruin", "seasons_left", "cracks", "unnotched", "gaps") if row.get(sign) is not None}


def note_walls(observation, ledger, project=None):
    """Keep in the ledger how the walls and roofs in view are: "low", the logs a log wall still lacks, and "wear". A wall that has grown
    has its tries back. Pieces of a building that ought to be in view and are not there go out of it: their tiles are returned."""
    here = _here(observation)
    if here is None:
        return set()
    at = _rows_at(observation, here)
    in_view, gone = _in_view(observation, here, at, ledger), set()
    for item in ledger:
        tile, kinds = (item.get("x"), item.get("y")), [piece for piece in KINDS if _named(piece, item.get("name"))]
        if kinds and item.get("z") == here[2] and in_view(tile) and not any(_named(piece, row.get("name")) and not row.get("item") for piece in kinds for row in at.get(tile, [])):
            gone.add(tile)
            item["gone"] = True
    ledger[:] = [item for item in ledger if not item.pop("gone", False)]
    for piece in pieces(project) if project and project.get("name") in BLUEPRINTS and project.get("z") == here[2] else ():
        tile = (piece["x"], piece["y"])  # what stands of the building and is not written down, such as a wall she once missed in the dark
        row = next((row for row in at.get(tile, []) if _named(piece, row.get("name")) and not row.get("item")), None)
        if row and not any((item.get("x"), item.get("y"), item.get("z")) == (*tile, here[2]) and _named(piece, item.get("name")) for item in ledger):
            ledger.append({"name": row["name"], "x": tile[0], "y": tile[1], "z": here[2], "built": int(time.time())})
    for item in ledger:
        name = str(item.get("name", ""))
        kind = "/obj/covers" if "wall" in name else "/obj/roof" if "roof" in name and "support" not in name else None
        row = next((row for row in at.get((item.get("x"), item.get("y")), []) if kind and str(row.get("type", "")).startswith(kind)), None)
        if not row or item.get("z") != here[2]:
            continue
        low, signs = logs_missing(row), wear(row)
        if low != item.get("low", 0) and project:
            (project.get("tries") or {}).pop(f"{item['x']},{item['y']}", None)
        for key, value in (("low", low), ("wear", signs)):
            item.pop(key, None)
            if value:
                item[key] = value
    return gone


def _low(piece, at, ledger):
    """(logs the wall at a piece's tile still lacks, its row when it is in view)."""
    tile = (piece["x"], piece["y"])
    row = next((row for row in at.get(tile, []) if logs_missing(row)), None) if piece["role"] == "wall" else None
    if row:
        return logs_missing(row), row
    return next((item["low"] for item in ledger or [] if item.get("low") and (item.get("x"), item.get("y"), item.get("z")) == (*tile, piece["z"])
                 and _named(piece, item.get("name"))), 0), None


def _between(here, tile):
    """The tiles a straight look from her to a tile passes over."""
    steps = 4 * max(abs(tile[0] - here[0]), abs(tile[1] - here[1]))
    points = [(here[0] + (tile[0] - here[0]) * step / steps, here[1] + (tile[1] - here[1]) * step / steps) for step in range(1, steps)]
    return {(math.floor(x + dx), math.floor(y + dy)) for x, y in points for dx in (0.49, 0.51) for dy in (0.49, 0.51)} - {tuple(here[:2]), tuple(tile)}


def sight_of(observation):
    """How many tiles round her nothing that stands is left out of her look: SIGHT, less where so much is about that the list is cut short."""
    listed, left_out = [row for row in observation.get("nearby") or [] if isinstance(row, dict)], (observation.get("here") or {}).get("unlisted_standing")
    if left_out == 0 or left_out is None and len(listed) < LISTING_CAP:
        return SIGHT
    if left_out:
        listed = [row for row in listed if not row.get("item") and not row.get("mob")]
    return min(SIGHT, max((max(abs(row.get("dx") or 0), abs(row.get("dy") or 0)) for row in listed), default=0) - 1)  # the nearest come first: only the last ring is cut short


def _in_view(observation, here, at, ledger):
    """A test for the tiles whose things the game would list to her now: near enough, and no wall or shut door in between."""
    sight = sight_of(observation)
    blocks = lambda name: any(word in str(name or "").lower() for word in ("wall", "door"))  # noqa: E731
    walls = {tile for tile, rows in at.items() if any(blocks(row.get("name")) and not row.get("item") and not logs_missing(row) for row in rows)}
    walls |= {(item.get("x"), item.get("y")) for item in ledger or [] if item.get("z") == here[2] and blocks(item.get("name")) and not item.get("low")}

    def seen(tile):
        away = max(abs(tile[0] - here[0]), abs(tile[1] - here[1]))
        if away > 1:
            return away <= sight and not _between(here, tile) & walls
        corners = {(here[0], tile[1]), (tile[0], here[1])} - {here[:2], tuple(tile)}  # past one wall she sees the next tile, not past two that meet
        return away <= sight and not (corners and corners <= walls)

    return seen


def is_built(piece, at, ledger, in_view=lambda tile: True):
    """True when the game shows the piece at its tile, or the ledger has it and nobody could see it from where she stands."""
    if any(_matches(piece, row) for row in at.get((piece["x"], piece["y"]), [])):
        return True
    return not in_view((piece["x"], piece["y"])) and any(item.get("x") == piece["x"] and item.get("y") == piece["y"] and item.get("z") == piece["z"]
                                                         and _named(piece, item.get("name")) and not item.get("low") for item in ledger or [])


def progress(project, observation, ledger=()):
    """(done, remaining) pieces, leaving out skipped ones."""
    here = _here(observation)
    if here is None:
        return [], []
    at = _rows_at(observation, here)
    in_view = _in_view(observation, here, at, ledger)
    done, remaining = [], []
    for piece in pieces(project):
        if is_built(piece, at, ledger, in_view):
            done.append(piece)
        elif piece["key"] not in project.get("skipped", []):
            remaining.append(piece)
    return done, remaining


LOW = 1  # levels above the sea: the tide comes up nearly that high every hour, puts out fires and fouls wells (docs/sea-tides.md)


def ground_heights(observation, here):
    """(x, y) -> height of the ground around one who lives in the world, None for water and rock ({} when the game sends none).

    The terrain rows name only the nearest tile of each kind, which is too little to build by."""
    rows = (observation.get("here") or {}).get("ground")
    if not isinstance(rows, list):
        return {}
    middle = len(rows) // 2
    return {(here[0] + column - middle, here[1] + row - middle): level for row, levels in enumerate(rows) for column, level in enumerate(levels)}


def apart(one, other):
    """How far two tiles lie from each other: (the steps it takes, how crooked the way is), to find the nearest with."""
    dx, dy = abs(one[0] - other[0]), abs(one[1] - other[1])
    return max(dx, dy), dx + dy


def barred(observation, here):
    """What keeps people off a tile, by tile. A shut door opens, and people, animals and loose things make way."""
    return {tile: row for tile, rows in _rows_at(observation, here).items() for row in rows
            if row.get("dense") and not row.get("mob") and not row.get("item") and "door" not in row and "door" not in str(row.get("name", "")).lower()}


def way_from(start, ground, closed, gives=lambda row: False):
    """How one gets from a tile to where the ground she sees ends: () when the way is open, None when there is none, else the last free tile and
    the first thing in the way that has the fewest of them. gives tells what can be broken through.

    The four straight steps say it all: a corner is cut only past an open side."""
    left, met = collections.deque([(0, start, ())]), set()
    while left:
        broken, tile, first = left.popleft()
        if tile not in ground:
            return first
        if tile in met:
            continue
        met.add(tile)
        for dx, dy in DIRS.values():
            beyond = (tile[0] + dx, tile[1] + dy)
            if beyond in closed:
                if gives(closed[beyond]):
                    left.append((broken + 1, beyond, first or (tile, closed[beyond])))
            elif ground.get(beyond, 0) is not None:
                left.appendleft((broken, beyond, first))
    return None


def steep(tiles, ground):
    """True when ground beside one of these tiles is so much higher that whoever comes from there walks onto the roof."""
    for x, y in tiles:
        level = ground.get((x, y))
        beside = [ground.get((x + dx, y + dy)) for dx in (-1, 0, 1) for dy in (-1, 0, 1)]
        if level is not None and any(other is not None and other - level >= STEEP for other in beside):
            return True
    return False


def is_tree(row):
    """A tree or a palm: it can be felled off a building site, and its logs go into the walls."""
    return isinstance(row, dict) and "branches" in row and not row.get("item") and str(row.get("type", "")).startswith(PLANT)


def before_door(site):
    """The tile in front of a building's door, which stays free, or None when it has no door."""
    grid = BLUEPRINTS[site["name"]]["grid"]
    height, width = len(grid), len(grid[0])
    for row, line in enumerate(grid):
        for col, symbol in enumerate(line):
            if symbol == "D":
                dx, dy = next((side for side, edge in (((0, -1), row == height - 1), ((0, 1), row == 0), ((-1, 0), col == 0), ((1, 0), col == width - 1)) if edge), (0, -1))
                return site["x"] + col + dx, site["y"] - row + dy
    return None


def choose_site(name, observation, radius=4):
    """The north-west corner of a clear spot for the blueprint near the character, or None.

    Clear means nothing that stays is listed on any of its tiles or before its door, no water or rock terrain is listed
    there, no tide comes there, and no one else's wall, door or fence is within a tile of it. Bushes and grass are no bar, and trees are felled:
    of two spots the one with fewer trees is taken.
    """
    here = _here(observation)
    if here is None or name not in BLUEPRINTS:
        return None
    grid = BLUEPRINTS[name]["grid"]
    height, width = len(grid), len(grid[0])
    at = _rows_at(observation, here)
    ground = ground_heights(observation, here)
    trees = {tile for tile, rows in at.items() if any(map(is_tree, rows))}
    taken, buildings = {tile for tile, level in ground.items() if level is None} - trees, set()
    low = {tile for tile, level in ground.items() if level is not None and level < LOW}
    if len(low) == len([level for level in ground.values() if level is not None]):
        low = set()  # there is nothing else here
    for tile, rows in at.items():
        for row in rows:
            text = (str(row.get("name", "")) + " " + str(row.get("type", ""))).lower()
            if row.get("ref", "").startswith("turf:"):
                if any(word in text for word in BLOCKING_TERRAIN):
                    taken.add(tile)
            elif not row.get("item") and not row.get("mob") and not is_tree(row) and (row.get("dense") or PLANT not in text):
                taken.add(tile)
                if any(word in text for word in ("wall", "door", "fence", "palisade")):
                    buildings.add(tile)
    best = None
    for dx in range(-radius, radius + 1):
        for dy in range(-radius, radius + 1):
            corner = (here[0] + dx, here[1] + dy)
            tiles = {(corner[0] + col, corner[1] - row) for row in range(height) for col in range(width)}
            if any(max(abs(t[0] - here[0]), abs(t[1] - here[1])) > radius for t in tiles):
                continue  # keep the whole site in view
            front = before_door({"name": name, "x": corner[0], "y": corner[1]})
            if tiles & taken or front in taken or steep(tiles, ground) or tiles & low:
                continue
            if any(abs(t[0] - b[0]) <= 1 and abs(t[1] - b[1]) <= 1 for t in tiles for b in buildings):
                continue
            centre = (corner[0] + (width - 1) / 2, corner[1] - (height - 1) / 2)
            cost = (len((tiles | {front}) & trees), abs(centre[0] - here[0]) + abs(centre[1] - here[1]))
            if best is None or cost < best[0]:
                best = (cost, corner)
    return best[1] if best else None


def to_fell(project, observation):
    """The nearest tree in view that stands where the building or its doorstep goes, or None."""
    here = _here(observation)
    if here is None:
        return None
    tiles = footprint(project) | {before_door(project)}
    trees = [row for tile, rows in _rows_at(observation, here).items() if tile in tiles for row in rows if is_tree(row)]
    return min(trees, key=lambda row: max(abs(row.get("dx") or 0), abs(row.get("dy") or 0)), default=None)


def start(name, observation):
    """A new project for a blueprint at a clear spot near the character, or None when there is no room."""
    here = _here(observation)
    corner = choose_site(name, observation)
    if here is None or corner is None:
        return None
    return {"name": name, "x": corner[0], "y": corner[1], "z": here[2], "tries": {}, "skipped": [], "unavailable": [],
            "started": int(time.time())}


def stand_tile(piece, project, done):
    """Where to stand to build a piece, and which way to face: (x, y, dir) or None.

    A structure is built on the tile she stands on, so that is the piece's own tile, facing any open
    neighbour. A roof goes on the faced tile, so she stands on an open neighbour (inside the room when
    one is free, otherwise just outside the grid) facing the roof tile.
    """
    inside = interior(project)
    whole = footprint(project)
    dense = {(p["x"], p["y"]) for p in done if p["role"] in DENSE_ROLES}
    tile = (piece["x"], piece["y"])
    if piece["role"] != "roof":
        if tile in dense:
            return None
        for direction, (dx, dy) in DIRS.items():
            if (tile[0] + dx, tile[1] + dy) not in dense:
                return tile[0], tile[1], direction
        return None
    choices = []
    for direction, (dx, dy) in DIRS.items():
        stand = (tile[0] - dx, tile[1] - dy)  # stand here, facing direction
        if stand in dense:
            continue
        if stand in inside:
            choices.append((0, stand, direction))
        elif stand not in whole:
            choices.append((1, stand, direction))
    if not choices:
        return None
    _, stand, direction = min(choices, key=lambda c: (c[0], list(DIRS).index(c[2])))
    return stand[0], stand[1], direction


def beside(tile, observation, dense=(), turn=0, rooms=(), free=lambda side: True):
    """The open tile on one of a thing's four sides that is nearest to her, or None: outside a house when she is outside its rooms, and
    inside when she is in. turn: how many of them have not worked out. free: whether a way leads on from there."""
    here = _here(observation)
    if here is None:
        return None
    ground = ground_heights(observation, here)
    sides = [(tile[0] + dx, tile[1] + dy) for dx, dy in DIRS.values()]
    sides = [side for side in sides if side not in dense and ground.get(side, 0) is not None and free(side)]
    sides.sort(key=lambda side: ((side in rooms) != (here[:2] in rooms), max(abs(side[0] - here[0]), abs(side[1] - here[1]))))
    return sides[turn % len(sides)] if sides else None


def _held_names(self_state):
    names = [str((self_state.get(hand) or {}).get("name", "")) if isinstance(self_state.get(hand), dict) else str(self_state.get(hand) or "")
             for hand in ("left_hand", "right_hand")]
    return names + [str(item).split(" (", 1)[0] for item in self_state.get("carried") or []]


def _stack_name(name):
    """A name without counts, notes or plurals: "wood logs (5)" -> "wood log"."""
    text = re.sub(r"\(.*?\)|\d+", " ", str(name or "").lower())
    return " ".join(word[:-1] if word.endswith("s") and len(word) > 3 else word for word in text.split())


def _holding(self_state, words):
    """The name of a held or carried item that is one of words (the whole name, or its last words:
    "thatch roofing" is roofing), or "". A stone axe is not stone and leather armor is not leaves."""
    if isinstance(words, str):
        words = (words,)
    wanted = [_stack_name(word) for word in words]
    for name in _held_names(self_state):
        have = _stack_name(name)
        if have and any(have == word or have.endswith(" " + word) for word in wanted):
            return name
    return ""


def _enough(self_state, words, count):
    """False when the stacks she has of a material are all known to be smaller than a recipe takes (it is made from one stack)."""
    amounts = [item.get("amount") for item in self_state.get("items") or []
               if isinstance(item, dict) and any(_stack_name(item.get("name")).endswith(_stack_name(word)) for word in words)]
    return not amounts or any(not isinstance(amount, int) or amount >= count for amount in amounts)


def recipe_for(piece, project, self_state):
    """(recipe, material name she carries) for a piece, (None, what to gather) when she lacks it,
    or (None, None) when the game offers none of its recipes."""
    choices = [c for c in piece["choices"] if c[0] not in project.get("unavailable", [])]
    for recipe, material in choices:
        held, (also, count) = _holding(self_state, MATERIALS[material][1]), ALSO.get(recipe, ("", 0))
        if also and not (_holding(self_state, also) and _enough(self_state, (also,), count)):
            continue
        if held and _enough(self_state, MATERIALS[material][1], COST.get(recipe, 1)):
            return recipe, held
    if not choices:
        return None, None
    recipe, material = choices[0]
    return None, f"{MATERIALS[material][0]} for a {recipe}"


def _roofing_nearby(observation):
    """The ref of thatch roofing lying on the ground in view, nearest first, or None."""
    rows = [row for row in observation.get("nearby") or []
            if isinstance(row, dict) and row.get("item") and row.get("ref") and ROOFING in str(row.get("name", "")).lower()
            and isinstance(row.get("dx"), int) and isinstance(row.get("dy"), int)]
    rows.sort(key=lambda row: max(abs(row["dx"]), abs(row["dy"])))
    return rows[0]["ref"] if rows else None


def next_steps(project, observation, ledger=()):
    """(steps, piece, problem) for the next missing piece. Steps are plan steps the autopilot expands:
    walk onto the stand tile, then build; for a roof, craft roofing, pick it up, or walk and roof.
    problem says what is missing. Pieces the game offers no recipe for are skipped."""
    me, here = observation.get("self", {}), _here(observation)
    done, remaining = progress(project, observation, ledger)
    at_tile = _rows_at(observation, here) if here else {}
    low = {piece["key"]: _low(piece, at_tile, ledger) for piece in remaining}
    done += [piece for piece in remaining if low[piece["key"]][0]]  # she cannot step onto these either
    ground, bars = (ground_heights(observation, here), barred(observation, here)) if here else ({}, {})
    bars.update(((piece["x"], piece["y"]), piece) for piece in done if piece["role"] in DENSE_ROLES and piece["role"] != "door")
    free = lambda stand, piece: way_from(tuple(stand[:2]), ground, {**bars, (piece["x"], piece["y"]): piece}) == ()  # noqa: E731
    remaining.sort(key=lambda piece: not _cornered(piece, project, ground, bars))
    shut_off = []
    for piece in remaining:
        if low[piece["key"]][0]:
            return _raise(piece, *low[piece["key"]], project, observation, done, free)
        stand = stand_tile(piece, project, done)
        if stand is None:
            continue
        if piece["role"] not in ("door", "roof") and not free(stand, piece):  # she would close herself in with it
            shut_off.append(piece["key"])
            continue
        recipe, material = recipe_for(piece, project, me)
        if recipe is None and material is None:
            project.setdefault("skipped", []).append(piece["key"])
            continue
        target = f"turf:{stand[0]},{stand[1]},{project['z']}"
        at = [piece["x"], piece["y"], piece["z"]]
        if piece["role"] == "roof":
            roofing = _holding(me, ROOFING)
            if roofing:
                return [{"do": "go", "target": target, "reach": 0, "blueprint": piece["key"]},
                        {"do": "roof", "dir": stand[2], "material": roofing, "blueprint": piece["key"], "at": at}], piece, ""
            loose = _roofing_nearby(observation)
            if loose:
                return [{"skill": "pick_up", "target": loose, "blueprint": piece["key"]}], piece, ""
            if recipe is None:
                return [], piece, f"gather {material}"
            # Crafting drops the roofing at her feet; the autopilot picks it up, and the next turn roofs with it.
            return [{"do": "craft", "recipe": recipe, "material": material, "blueprint": piece["key"]}], piece, ""
        if recipe is None:
            return [], piece, f"gather {material}"
        return [{"do": "go", "target": target, "reach": 0, "blueprint": piece["key"]},
                {"do": "build", "recipe": recipe, "material": material, "dir": stand[2], "blueprint": piece["key"], "at": at}], piece, ""
    if shut_off:  # nothing else is left to build: a corner between two rock faces keeps nobody out, and nobody in
        project.setdefault("skipped", []).extend(shut_off)
        return next_steps(project, observation, ledger)
    if remaining and not all(p["key"] in project.get("skipped", []) for p in remaining):
        return [], remaining[0], "no free tile to stand on for the remaining pieces"
    return [], None, ""


def _cornered(piece, project, ground, bars):
    """True for a wall that nobody gets at any more once the walls beside it stand, a corner against rock or trees: it comes first."""
    if piece["role"] != "wall":
        return False
    walls = {(p["x"], p["y"]) for p in pieces(project) if p["role"] == "wall"}
    sides = [(piece["x"] + dx, piece["y"] + dy) for dx, dy in DIRS.values()]
    return all(side in walls or side in bars or ground.get(side, 0) is None for side in sides)


def _raise(piece, missing, row, project, observation, done, free):
    """(steps, piece, problem) for a log wall that is not at full height: logs laid on it, one a click, from its own tile or beside it.
    free(tile, piece) tells whether a way leads on from a tile when the wall stands."""
    me, here, tile = observation.get("self", {}), _here(observation), (piece["x"], piece["y"])
    logs = _holding(me, MATERIALS["wood"][1][0])
    if not logs:
        return [], piece, f"gather {MATERIALS['wood'][0]} for a log wall"
    steps = []
    if row is None or abs(tile[0] - here[0]) + abs(tile[1] - here[1]) > 1:
        dense = {(p["x"], p["y"]) for p in done if p["role"] in DENSE_ROLES}
        stand = beside(tile, observation, dense, (project.get("tries") or {}).get(piece["key"], 0), interior(project), lambda side: free(side, piece))
        if stand is None:
            return [], piece, "no free tile to stand on beside it"
        steps = [{"do": "go", "target": f"turf:{stand[0]},{stand[1]},{piece['z']}", "reach": 0, "blueprint": piece["key"]}]
    if row is not None:
        held = [item.get("amount") for item in me.get("items") or [] if isinstance(item, dict) and item.get("name") == logs and isinstance(item.get("amount"), int)]
        steps.append({"do": "raise", "target": row["ref"], "material": logs, "logs": min([missing] + [max(held)] * bool(held)),
                      "blueprint": piece["key"], "at": [*tile, piece["z"]]})
    return steps, piece, ""


def load(project, observation, ledger, problem):
    """[what a missing material is called, how much of it to fetch in one go] for the pieces still to be built."""
    kind = next((words for key, words in MATERIALS.items() if words[0] in problem), None)
    if kind is None:
        return None
    return [kind[1][0], min(LOAD, bill(progress(project, observation, ledger)[1], project, ledger).get(kind[0], 0))]


def bill(remaining, project, ledger=()):
    """Materials still needed, by material name: {"wood logs": 30, ...}."""
    need = {}
    for piece in remaining:
        choices = [c for c in piece["choices"] if c[0] not in project.get("unavailable", [])] or piece["choices"]
        recipe, material = choices[0]
        word = MATERIALS[material][0]
        need[word] = need.get(word, 0) + (_low(piece, {}, ledger)[0] or COST.get(recipe, 2))
    return need


def describe(project, observation, ledger=()):
    """One line for the prompt: what is being built, how far along, and what comes next."""
    done, remaining = progress(project, observation, ledger)
    total = len(done) + len(remaining)
    if not remaining:
        return f"Your {project['name']} at ({project['x']},{project['y']}) is finished ({len(done)} pieces)."
    _, piece, problem = next_steps(project, observation, ledger)
    need = ", ".join(f"{n} {w}" for w, n in sorted(bill(remaining, project, ledger).items()))
    nxt = f"next: {piece['role']} at ({piece['x']},{piece['y']})" if piece else "next: none placeable"
    if problem:
        nxt += f" - {problem}"
    else:
        nxt += ' - use {"do": "build_next"} to place it'
    return f"Building a {project['name']} at ({project['x']},{project['y']}): {len(done)} of {total} pieces done; {nxt}. Still needed: about {need}."


def record_result(project, steps, summary):
    """Count an attempt to place a piece; skip it after MAX_TRIES and drop recipes the game does not offer.

    The game answers "craft ok" even when it refuses to build (another wall here, no support for the
    roof), so every placing attempt counts: a piece that was placed leaves the remaining list anyway.
    """
    key = next((s.get("blueprint") for s in steps if s.get("blueprint")), None)
    if not key:
        return
    if "no recipe" in summary or "not_found" in summary:
        recipe = next((s.get("recipe") for s in steps if s.get("do") in ("build", "craft") and s.get("recipe")), None)
        if recipe and recipe not in project.setdefault("unavailable", []):
            project["unavailable"].append(recipe)
        return  # not the tile's fault; the next recipe choice is tried
    placing = any(s.get("do") in ("build", "roof", "raise") for s in steps)
    if placing or "failed" in summary or "stopped" in summary:
        tries = project.setdefault("tries", {})
        tries[key] = tries.get(key, 0) + 1
        if tries[key] >= MAX_TRIES and key not in project.setdefault("skipped", []):
            project["skipped"].append(key)
