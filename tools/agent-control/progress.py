"""Getting on in the world by herself: the chapters she can learn next, and the things each chapter lets her make.

On worlds where knowledge is written in books a character starts with almost no recipes. A lone scholar still climbs
the tree the way any player does, at a research bench with a blank book on it:

  trials        experiments at the bench write half a chapter
  prototypes    from a third of the chapter on, the subject's own things can be made with the draft book in hand
  inspections   each kind of thing of the subject within 4 tiles of the bench is sketched into the book

The finished chapter is learned at once, and opens the next subjects. The game says what is open and how far the
chapter is ("research" and the bench screen's "study" in the observation, code/modules/agent_control); this module only
picks the next ordinary player step. What the new chapter allows is then made for use: tools, storage, shelter, a
way to haul things.

Plain steps from an observation: no sockets, no model. Progress that the observation cannot show is kept in
box["study"], which is the character's memory file.
"""
import blueprints
import prerequisites
import scripts

DONE = scripts.DONE
BENCH = "/obj/structure/research_bench"
BOOK = "/obj/item/weapon/book"
BENCH_RANGE = 150  # tiles she walks back to her bench; farther away she builds another
PROOF_LIMIT = 7  # things made for one subject before it is set aside (five prototypes count)
MAX_TRIES = 3  # times one of the goods below is attempted
LOG, PLANK, STONE, LEAF, CLAY = "wood log", "plank", "stone block", "leaf bundle", "clay"
# Material key in the recipe catalog -> (the stack's name in the game, how hard one unit is to come by alone).
MATERIALS = {"/material/wood": (LOG, 1.0), "/material/wood/soft": (PLANK, 0.8), "/material/leaf": (LEAF, 1.5), "/material/stone": (STONE, 6.0),
             "/material/clay": (CLAY, 3.0)}
MAX_COST = 20.0  # a prototype that takes more work than this is not worth making to learn from
# Prototypes she leaves alone: they lay a floor or wall under her feet, or say something about a town she is not running.
UNWANTED = ("floor", "wall", "door", "road", "bridge", "stairs", "grave", "gallows", "skull", "charter", "recruitment", "faction", "nation", "propaganda",
            "pillory", "trap", "bomb", "seat", "flag", "stamp", "boundary", "depot", "outhouse")
# Subjects in the order that helps a lone settler most; the rest follow as the game lists them, earliest era first.
ORDER = ("basic_tools", "primitive_construction", "basic_furniture", "pottery_storage", "weaving", "stone_arms", "carts", "cooperage",
         "basic_agriculture", "resource_processing", "bronze_working", "stone_masonry", "iron_smithing", "iron_tools", "hygiene", "herbalism",
         "archery", "field_defenses")
# What each chapter is for: (name, chapter, recipe, material, amount, words that show she has one).
GOODS = (
    ("spade", "basic_tools", "wooden spade", LOG, 3, ("spade", "shovel")),
    ("pack basket", "weaving", "pack basket", LOG, 4, ("pack basket", "backpack")),
    ("bucket", "pottery_storage", "bucket", PLANK, 2, ("bucket",)),
    ("bed", "basic_furniture", "bed", PLANK, 4, ("bed",)),
    ("travois", "primitive_construction", "travois", LOG, 8, ("travois", "cart")),
    ("hoe", "basic_agriculture", "hoe", LOG, 2, ("hoe",)),
    ("chest", "cooperage", "wood chest", PLANK, 7, ("chest",)),
    ("raft", "carts", "raft", LOG, 10, ("raft",)),
    ("wooden cart", "carts", "wooden cart", PLANK, 40, ("cart",)),
)
# Parts a recipe takes beside its material: (name in the game, how many, recipe, material, amount for one).
# What else must lie within her reach: (name, how many, recipe, material, amount for one). No recipe: only what she finds.
PARTS = {"raft": (("rope", 2, None, None, 0),), "wooden cart": (("chisel", 1, "chisel", STONE, 8), ("wheel", 2, "wooden wheel", LOG, 3))}
WORK_LIMIT = 150  # steps spent on one thing before she lets it be
STATE = ("study", "goods", "buildings")  # what this module keeps in her memory
SITE_LOOKS = 8  # walks in search of open ground for a building before she goes back to her book
# Buildings by the chapters they need, best last.
BUILDINGS = (("hut", ("primitive_construction", "basic_furniture")), ("house", ("primitive_construction", "basic_furniture", "stone_masonry")))


def _distance(row):
    return scripts._distance(row)


def _is(row, path):
    kind = str(row.get("type", "")) if isinstance(row, dict) else ""
    return kind == path or kind.startswith(path + "/")


def _items(me):
    """What she holds and carries ("items" repeats the hands, with amounts)."""
    held = [me.get("left_hand"), me.get("right_hand")]
    return [item for item in held + list(me.get("items") or []) if isinstance(item, dict)]


def _hands(me):
    left, right = me.get("left_hand"), me.get("right_hand")
    return (left, right) if me.get("active_hand") == "left" else (right, left)


def known(sit):
    """True for a chapter she has learned, by the game's own list."""
    research = prerequisites.fields(sit.me, "research")
    ids = set(research.get("known") or [])
    return lambda node: node in ids


def scholar(sit):
    """Her research state where she learns from books as a player does, else None."""
    research = prerequisites.fields(sit.me, "research")
    if not prerequisites.flag(research.get("book_mode")) or prerequisites.flag(research.get("exempt")) is not False:
        return None
    return research


# Materials ------------------------------------------------------------------------------------------------------


def planks(sit, count):
    """Finished planks: logs laid on the ground and cut with the axe, two from each."""
    if scripts.amount(sit.me, PLANK) >= count:
        return DONE
    loose = sit.nearest(lambda row: row.get("item") and PLANK in scripts._lower(row.get("name")) and _distance(row) <= 4)
    if loose:
        return [{"do": "pick_up", "target": loose["ref"]}]
    need = scripts.axe(sit)
    if need != DONE:
        return need
    if scripts.amount(sit.me, LOG):
        return [{"do": "drop", "material": LOG}]
    logs = sit.nearest(lambda row: row.get("item") and LOG in scripts._lower(row.get("name")) and _distance(row) <= 4)
    if logs:
        return [{"do": "cut_logs", "target": logs["ref"]}]
    return scripts.wood(sit, 1)


def stone(sit, count):
    if scripts.amount(sit.me, STONE) >= count:
        return DONE
    loose = sit.nearest(lambda row: row.get("item") and STONE in scripts._lower(row.get("name")) and _distance(row) <= 4)
    return [{"do": "pick_up", "target": loose["ref"]}] if loose else scripts.sift_stone(sit)


def material(sit, name, count):
    """The next step towards `count` of a material in her hands or bags; DONE once she has it, None when she cannot get it."""
    if name == LOG:
        return scripts.wood(sit, count)
    if name == PLANK:
        return planks(sit, count)
    if name == LEAF:
        return scripts.leaves(sit, count)
    if name == STONE:
        return stone(sit, count)
    if scripts.amount(sit.me, name) >= count:
        return DONE
    loose = sit.nearest(lambda row: row.get("item") and name in scripts._lower(row.get("name")))
    return [{"do": "pick_up", "target": loose["ref"]}] if loose else None


def make(sit, recipe, name, count):
    """Gather, then craft."""
    need = material(sit, name, count)
    return [{"do": "craft", "recipe": recipe, "material": name}] if need == DONE else need


# The chapter ----------------------------------------------------------------------------------------------------


def proofs(tree, subject):
    """The subject's own things she can make from what one person gathers, easiest first: (recipe, material, amount, type)."""
    if tree is None:
        return []
    cache = tree.__dict__.setdefault("_proofs", {})
    if subject not in cache:
        found = {}
        for key, routes in tree.routes.items():
            if not key.startswith("/obj/"):
                continue
            for route in routes:
                if route["research"] != subject or route["kind"] != "Material / global" or route["tools"] or len(route["inputs"]) != 1:
                    continue
                source, _, quantity = route["inputs"][0]
                name = route["name"].lower()
                if source not in MATERIALS or any(word in name for word in UNWANTED):
                    continue
                try:
                    count = max(1, -int(-float(quantity) // 1))
                except ValueError:
                    continue
                stack, effort = MATERIALS[source]
                cost = count * effort + (2 if key.startswith("/obj/structure/") else 0)  # a structure stays where it is made
                if cost <= MAX_COST and (key not in found or cost < found[key][0]):
                    found[key] = (cost, route["name"], stack, count, key)
        cache[subject] = [row[1:] for row in sorted(found.values())]
    return cache[subject]


def next_subject(sit, state):
    """The open subject to write next: one with things she can make to learn from."""
    listed = [node for node in prerequisites.fields(sit.me, "research").get("open") or [] if isinstance(node, str)]
    usable = [node for node in listed if node not in state["set_aside"] and proofs(sit.kit.tree, node)]
    return min(usable, key=lambda node: (ORDER.index(node) if node in ORDER else len(ORDER), listed.index(node))) if usable else ""


def _screen(sit, bench):
    return next((row for row in sit.observation.get("screens") or [] if isinstance(row, dict) and isinstance(row.get("study"), dict)
                 and row.get("ref") == bench.get("ref") and row.get("status") == "interactive"), None)


def _press(screen, act, value="1"):
    return [{"do": "screen", "screen": screen["screen"], "act": act, "value": value}]


def _empty_hand(sit, keep=""):
    """Steps that leave the active hand empty; keep names the material to hold on to in the other one."""
    active, other = _hands(sit.me)
    if not isinstance(active, dict):
        return []
    if keep and isinstance(other, dict) and _holds(active, keep) and not _holds(other, keep):
        return [{"do": "swap_hand"}, {"do": "drop"}]
    return [{"do": "swap_hand"}] if not isinstance(other, dict) else [{"do": "drop"}]


def _holds(item, stack):
    """True when a held thing is that material ("plank" is "woodplank planks" to the game)."""
    return stack in scripts._lower(item.get("name"))


def _hold(sit, item):
    """Steps that put a carried item in the active hand (one plan step may be all there is room for)."""
    active, other = _hands(sit.me)
    if _is(active, item["type"]):
        return []
    if _is(other, item["type"]):
        return [{"do": "swap_hand"}]
    return _empty_hand(sit) + [{"do": "take", "item": item["name"]}]


def _bench(sit, state):
    """(bench row, None) when it is in view, else (None, the step that gets her to one or builds it)."""
    here = [sit.me.get(axis) for axis in ("x", "y", "z")]
    bench = sit.nearest(lambda row: _is(row, BENCH))
    if bench:
        state["bench"] = [here[0] + bench["dx"], here[1] + bench["dy"], here[2]]
        return bench, None
    place = state.get("bench")
    if place and place[2] == here[2]:
        away = max(abs(place[0] - here[0]), abs(place[1] - here[1]))
        if 3 < away <= BENCH_RANGE and state.get("lost", 0) < MAX_TRIES:
            return None, [{"do": "travel", "x": place[0], "y": place[1]}]
    state.pop("bench", None)
    state.pop("row", None)
    state["lost"] = 0
    return None, make(sit, "research bench", PLANK, 8)


def _at(sit, bench, steps):
    return steps if _distance(bench) <= 1 else [{"do": "go", "target": bench["ref"]}]


def _proof(sit, state, row):
    """The next thing to make for the chapter: a kind not inspected yet, then another prototype of one she can make."""
    seen = row.get("inspected") or []
    tried = state["tried"].get(row["subject"], [])
    if len(tried) >= PROOF_LIMIT:
        return None
    beyond = state["beyond"].get(row["subject"], [])
    able = [proof for proof in proofs(sit.kit.tree, row["subject"]) if proof[0] not in beyond]
    fresh = next((proof for proof in able if proof[3] not in seen and proof[0] not in tried), None)
    if fresh or not able or not row.get("prototypes_left"):
        return fresh
    return min(able, key=lambda proof: tried.count(proof[0]))  # another of the same still counts as a prototype


def study(sit):
    """The next step at the research bench, or None when nothing is open to her."""
    research = scholar(sit)
    if research is None or getattr(sit.kit, "tree", None) is None:
        return None
    state = sit.box.setdefault("study", {})
    state.setdefault("tried", {})  # subject -> what was made to learn from
    state.setdefault("beyond", {})  # subject -> what she lacks the material for
    state.setdefault("set_aside", [])
    book = next((item for item in _items(sit.me) if _is(item, BOOK)), None)
    bench = sit.nearest(lambda row: _is(row, BENCH))
    if bench and (screen := _screen(sit, bench)):
        state["row"] = dict(screen["study"])
    row = state.get("row") or {}  # what the bench last said, also while she is away gathering
    subject = row.get("subject") or ""
    writing = bool(subject) and "points" in row and subject not in state["set_aside"]
    if writing and not book and not row.get("trials_left") and not row.get("inspect"):
        # Everything the bench alone can teach is written: gather for the next prototype before taking the book.
        while (proof := _proof(sit, state, row)) is not None:
            need = material(sit, proof[1], proof[2])
            if need == DONE:
                break
            if need:
                return need
            state["beyond"].setdefault(subject, []).append(proof[0])  # a material she cannot get alone
        else:
            state["set_aside"].append(subject)
            writing = False
    if not writing and not next_subject(sit, state):
        return None
    if book:
        return _with_book(sit, state, book, row)
    if row and not row.get("book"):
        loose = sit.nearest(lambda item: item.get("item") and _is(item, BOOK))
        return [{"do": "pick_up", "target": loose["ref"]}] if loose else make(sit, "book", PLANK, 4)
    bench, step = _bench(sit, state)
    if not bench:
        return step
    screen = _screen(sit, bench)
    if not screen or _distance(bench) > 1:
        return _at(sit, bench, _empty_hand(sit) + [{"do": "click", "target": bench["ref"]}])
    if not writing:
        return _press(screen, "assign", next_subject(sit, state))
    if row.get("trials_left") and row.get("points", 0) < row.get("target", 0):
        return _press(screen, "run_experiment")
    if row.get("inspect"):
        return _press(screen, "inspect_structure")
    state["proof"] = dict(zip(("name", "stack", "count", "kind"), proof), subject=subject)
    return _empty_hand(sit, keep=proof[1]) + _press(screen, "take_book")


def _with_book(sit, state, book, row):
    """The draft is in her hands: make the prototype beside the bench, lay it down, and put the book back."""
    bench, step = _bench(sit, state)
    if not bench:
        return step
    proof = state.get("proof")
    if proof:
        name, stack, count, kind = proof["name"], proof["stack"], proof["count"], proof["kind"]
        if made := next((item for item in _items(sit.me) if _is(item, kind)), None):
            return _at(sit, bench, [{"do": "drop", "material": made["name"]}])  # an inspection needs it on the ground
        if not proof.get("tried") and scripts.amount(sit.me, stack) >= count:
            if _distance(bench) > 2:
                return [{"do": "go", "target": bench["ref"]}]
            proof["tried"] = True
            state["tried"].setdefault(proof["subject"], []).append(name)
            return [{"do": "craft", "recipe": name, "material": stack}]
        state.pop("proof")
    state.pop("row", None)  # read the bench again once the book lies on it
    return _at(sit, bench, _hold(sit, book) + [{"do": "click", "target": bench["ref"]}])


# What the chapters are for --------------------------------------------------------------------------------------


def _has(sit, words):
    if sit.carrying(lambda name: any(word in name for word in words)):
        return True
    return sit.nearest(lambda row: not row.get("mob") and any(word in scripts._lower(row.get("name")).split() or (" " in word and word in scripts._lower(row.get("name")))
                                                             for word in words)) is not None


def _parts(sit, name):
    """The next step towards the parts a thing is made with, DONE once they are in reach, None when she cannot get one.

    The game takes a part from her hands or from beside her, so parts may lie on the ground while she works."""
    for part, wanted, recipe, part_stack, part_count in PARTS.get(name, ()):
        loose = [row for row in sit.observation.get("nearby") or [] if isinstance(row, dict) and row.get("item") and part in scripts._lower(row.get("name"))]
        have = scripts.amount(sit.me, part) + sum(max(1, row.get("amount") or 1) for row in loose if _distance(row) <= 1)
        if have >= wanted:
            continue
        away = [row for row in loose if _distance(row) > 1]
        if away:
            return [{"do": "go", "target": min(away, key=_distance)["ref"]}]
        if not recipe:
            return None
        return make(sit, recipe, part_stack, part_count)
    return DONE


def goods(sit):
    """The next thing to make for use from what she has learned, or None."""
    if scholar(sit) is None:
        return None
    learned = known(sit)
    state = sit.box.setdefault("goods", {})
    for name, chapter, recipe, stack, count, words in GOODS:
        row = state.setdefault(name, {"tries": 0})
        if row.get("done") or row["tries"] >= MAX_TRIES or not learned(chapter):
            continue
        if _has(sit, words):
            row["done"] = True
            continue
        need = _parts(sit, name)
        if need == DONE:
            need = material(sit, stack, count)
        if need is None:
            continue  # a part she cannot get alone yet
        row["work"] = row.get("work", 0) + 1
        if row["work"] > WORK_LIMIT:
            continue
        if need != DONE:
            return need
        row["tries"] += 1
        return [{"do": "craft", "recipe": recipe, "material": stack}]
    return None


def walls_beyond(sit):
    """True while she lacks the Crafting for a log wall. What she makes and studies meanwhile teaches it."""
    return prerequisites.flag(prerequisites.fields(sit.me, "log_wall_skill").get("ok")) is False


def building(sit):
    """Start the best building her chapters allow, once; the blueprint routine then builds it piece by piece."""
    if scholar(sit) is None or sit.box.get("project") or walls_beyond(sit):
        return None
    learned = known(sit)
    allowed = [name for name, chapters in BUILDINGS if name in blueprints.BLUEPRINTS and all(learned(chapter) for chapter in chapters)]
    state = sit.box.setdefault("buildings", {})
    if not allowed or allowed[-1] in state.setdefault("begun", []):
        return None
    chapters = len(prerequisites.fields(sit.me, "research").get("known") or [])
    if state.get("chapters") != chapters:
        state.update(chapters=chapters, looks=0)  # look again after each chapter
    if blueprints.choose_site(allowed[-1], sit.observation) is None:
        if state["looks"] >= SITE_LOOKS:
            return None
        state["looks"] += 1
        return scripts.explore(sit)
    state["begun"].append(allowed[-1])
    return [{"do": "blueprint", "name": allowed[-1]}]


def step(sit):
    """What to do next to get on: use what she has learned, then learn more."""
    for plan_for in (goods, building, study):
        plan = plan_for(sit)
        if plan:
            return plan
    return None


# The director may order it by name too ({"script": "progress"}).
scripts.SCRIPTS["progress"] = lambda sit: step(sit) or DONE
