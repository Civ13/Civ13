"""Learning from books: the chapters open to a lone scholar, and how one gets written.

On worlds where knowledge is written in books a character starts with almost no recipes. A lone scholar still climbs
the tree the way any player does, at a research bench with a blank book on it:

  trials        experiments at the bench write half a chapter
  prototypes    from a third of the chapter on, the subject's own things can be made with the draft book in hand
  inspections   each kind of thing of the subject within 4 tiles of the bench is sketched into the book

The finished chapter is learned at once, and opens the next subjects. A chapter that opens a new era (a capstone) first
wants one finished prototype laid on the bench. The game says what is open and how far the chapter is ("research" and
the bench screen's "study" in the observation, code/modules/research_tree/agent_study.dm); this module only picks the
next ordinary player step. Which chapter to write is prosperity.py's choice.

Plain steps from an observation: no sockets, no model. What the observation cannot show is kept in box["study"], which
is the character's memory file.
"""
import time

import goods
import prerequisites
import scripts

DONE = scripts.DONE
LATER = "later"  # the answer when there is nothing to do for a chapter just now
BENCH = "/obj/structure/research_bench"
BOOK = "/obj/item/weapon/book"
BENCH_RANGE = 150  # tiles she walks back to her bench; farther away she builds another
BENCH_HOME = 20  # tiles from home within which the bench, and the book on it, count as looked after
PROOF_LIMIT = 7  # things made for one subject before it is set aside (five prototypes count)
MAX_LOST = 3  # walks to a bench that is not there any more
MAX_COST = 20.0  # a prototype that takes more work than this is not worth making to learn from
IDLE_PRESSES = 15  # goes at the bench that teach nothing before she turns to other work
PAUSE = 300  # seconds she then leaves the bench alone
BOOK_DAYS = 7  # a land forgets a chapter nobody opens for two weeks (era_loss.dm): she takes the book up twice as often
# Prototypes she leaves alone: they lay a floor or wall under her feet, or say something about a town she is not running.
UNWANTED = ("floor", "wall", "door", "road", "bridge", "stairs", "grave", "gallows", "skull", "charter", "recruitment", "faction", "nation", "propaganda",
            "pillory", "trap", "bomb", "seat", "flag", "stamp", "boundary", "depot", "outhouse")


def _is(row, path):
    return scripts.item_type(row, path)


def known(sit):
    """The chapters she has learned, by the game's own list."""
    return set(prerequisites.fields(sit.me, "research").get("known") or [])


def scholar(sit):
    """Her research state where she learns from books as a player does, else None."""
    research = prerequisites.fields(sit.me, "research")
    if not prerequisites.flag(research.get("book_mode")) or prerequisites.flag(research.get("exempt")) is not False:
        return None
    return research


def notes(sit):
    state = sit.box.setdefault("study", {})
    state.setdefault("tried", {})  # subject -> what was made to learn from
    state.setdefault("beyond", {})  # subject -> what she lacks the material for
    state.setdefault("set_aside", [])  # chapters she cannot finish with what she knows now
    return state


def start_over(sit):
    """A new chapter opens new ways: look again at what was set aside."""
    notes(sit).update(beyond={}, set_aside=[])


# What a chapter can be learned from -----------------------------------------------------------------------------


def _single(route):
    """(material, amount) of a recipe that takes one gatherable material and nothing else, or None."""
    if route["kind"] != "Material / global" or route["tools"] or len(route["inputs"]) != 1:
        return None
    source, _, quantity = route["inputs"][0]
    try:
        return (source, max(1, -int(-float(quantity) // 1))) if source in goods.MATERIALS else None
    except ValueError:
        return None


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
                if (route["research"] or "") != subject or any(word in route["name"].lower() for word in UNWANTED):
                    continue
                if not (single := _single(route)) or single[0] == "/material/bone":
                    continue
                stack, effort = goods.MATERIALS[single[0]]
                cost = single[1] * effort + (2 if key.startswith("/obj/structure/") else 0)  # a structure stays where it is made
                if cost <= MAX_COST and (key not in found or cost < found[key][0]):
                    found[key] = (cost, route["name"], stack, single[1], key)
        cache[subject] = [row[1:] for row in sorted(found.values())]
    return cache[subject]


def prototype(tree, kind, learned):
    """How to make the finished prototype a capstone asks for: (recipe, material, amount), or None when she cannot."""
    ways = []
    for route in (tree.routes.get(kind) or []) if tree else []:
        if (not route["research"] or route["research"] in learned) and (single := _single(route)):
            stack, effort = goods.MATERIALS[single[0]]
            ways.append((single[1] * effort, route["name"], stack, single[1]))
    return min(ways)[1:] if ways else None


def chapters(sit):
    """(chapters she can write here, chapters among the open ones that would move the land into a new era)."""
    research = scholar(sit) or {}
    tree = getattr(sit.kit, "tree", None)
    aside = notes(sit)["set_aside"]
    advances = set(research.get("advances") or [])
    able = [node for node in research.get("open") or [] if isinstance(node, str) and node not in aside and proofs(tree, node)]
    return [node for node in able if node not in advances], [node for node in able if node in advances]


def writing(sit):
    """The chapter begun on her bench, by what the bench last said, or ""."""
    state = notes(sit)
    row = state.get("row") or {}
    subject = row.get("subject") or ""
    return subject if "points" in row and subject not in state["set_aside"] and subject not in known(sit) else ""


# The bench ------------------------------------------------------------------------------------------------------


def _screen(sit, bench):
    return next((row for row in sit.observation.get("screens") or [] if isinstance(row, dict) and isinstance(row.get("study"), dict)
                 and row.get("ref") == bench.get("ref") and row.get("status") == "interactive"), None)


def _press(screen, act, value="1"):
    return [{"do": "screen", "screen": screen["screen"], "act": act, "value": value}]


def _make(sit, recipe, stack, amount):
    step = goods.material(sit, stack, amount)
    return goods.craft(sit, recipe, stack) if step == DONE else step


def bench_near_home(sit):
    """True while the bench she remembers stands close enough to home to look after."""
    place, home = notes(sit).get("bench"), scripts.base(sit)
    return bool(place) and (home is None or scripts.away(home, place) <= BENCH_HOME)


def bench(sit):
    """(bench row, None) when hers is in view, else (None, the step that gets her to it or builds one near home)."""
    state = notes(sit)
    here, home = scripts.position(sit.me), scripts.base(sit)
    row = sit.nearest(lambda row: _is(row, BENCH) and (home is None or scripts.away(home, scripts.place(here, row)) <= BENCH_HOME))
    if row:
        state["bench"], state["lost"] = list(scripts.place(here, row)), 0
        goods.made(sit, "research bench")
        return row, None
    place = state.get("bench")
    if place and bench_near_home(sit) and scripts.away(here, place) <= BENCH_RANGE and state.get("lost", 0) < MAX_LOST:
        if scripts.away(here, place) > 3:
            return None, [{"do": "travel", "x": place[0], "y": place[1]}]
        state["lost"] = state.get("lost", 0) + 1
    for key in ("bench", "row"):
        state.pop(key, None)
    state["lost"] = 0
    step = goods.material(sit, goods.PLANK, 8)
    if step == DONE:
        step = goods.yard(sit)
    return None, goods.craft(sit, "research bench", goods.PLANK) if step == DONE else step


def _at(sit, row, steps):
    return steps if scripts._distance(row) <= 1 else [{"do": "go", "target": row["ref"]}]


def _pause(state):
    state["pause"] = int(time.time()) + PAUSE
    return LATER


def _light(sit, state, table):
    """A bench too dark to work at wants a fire beside it. table is the bench while its page is open.

    None: go and look how dark it is there now."""
    if state.get("logs"):
        step = scripts.wood(sit, state["logs"])
        if step != DONE:
            return step
        state.pop("logs")
    if not table:
        return None
    here = scripts.position(sit.me)
    place = scripts.place(here, table)
    fire = sit.nearest(lambda row: scripts.is_fire(sit, row) and scripts.away(scripts.place(here, row), place) <= 1)
    if fire and prerequisites.flag(fire.get("lit")):
        return _pause(state)  # the fire is not enough: wait for the day
    if fire and not (prerequisites.number(fire.get("fuel")) and fire["fuel"] < 1):
        return [{"do": "light_fire", "target": fire["ref"]}]
    logs = 1 if fire else 4
    if goods.count(sit.me, goods.LOG) < logs:
        state["logs"] = logs
        return scripts.wood(sit, logs)
    if fire:
        return [{"do": "fuel_fire", "target": fire["ref"]}]
    step = goods.yard(sit, beside=place)
    return (goods.craft(sit, "campfire", goods.LOG) if step == DONE else step) or _pause(state)


def _book(sit):
    return next((item for item in goods.belongings(sit.me) if _is(item, BOOK)), None)


# The chapter ----------------------------------------------------------------------------------------------------


def _bench_work(row):
    """What the bench alone can still teach of a chapter: its button, or ""."""
    if row.get("trials_left") and row.get("points", 0) < row.get("target", 0):
        return "run_experiment"
    return "inspect_structure" if row.get("inspect") else ""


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


def study(sit, subject=""):
    """The next step towards a chapter: the one begun on her bench, else this one.

    LATER when the bench is no use just now, None when she can do nothing for the chapter."""
    if scholar(sit) is None or getattr(sit.kit, "tree", None) is None:
        return None
    state = notes(sit)
    book = _book(sit)
    near = sit.nearest(lambda row: _is(row, BENCH))
    if near and (screen := _screen(sit, near)):
        state["row"], state["bench"] = dict(screen["study"]), list(scripts.place(scripts.position(sit.me), near))
    row = state.get("row") or {}  # what the bench last said, also while she is away gathering
    begun = writing(sit)
    proof = None
    if begun and not book:
        if row.get("needs_prototype"):
            step = _hand_in(sit, state, row)
            if step:
                return step
            state["set_aside"].append(begun)
            begun = ""
        elif not _bench_work(row):
            # Everything the bench alone can teach is written: gather for the next prototype before taking the book.
            while (proof := _proof(sit, state, row)) is not None:
                need = goods.material(sit, proof[1], proof[2])
                if need == DONE:
                    break
                if need:
                    return need
                state["beyond"].setdefault(begun, []).append(proof[0])  # a material she cannot get alone
            else:
                state["set_aside"].append(begun)
                begun = ""
    if not begun and (not subject or subject in state["set_aside"]):
        return None
    if book:
        goods.made(sit, "book")
        return _with_book(sit, state, book)
    if row and not row.get("book"):
        loose = sit.nearest(lambda item: item.get("item") and _is(item, BOOK))
        return [{"do": "pick_up", "target": loose["ref"]}] if loose else _make(sit, "book", goods.PLANK, 4)
    work = _bench_work(row) if begun else ""
    if work and time.time() < state.get("pause", 0):
        return LATER
    if work and prerequisites.flag(row.get("lit")) is False and (step := _light(sit, state, near if near and _screen(sit, near) else None)):
        return step
    table, step = bench(sit)
    if not table:
        return step
    screen = _screen(sit, table)
    if not screen or scripts._distance(table) > 1:
        return _at(sit, table, goods.free_hand(sit.me) + [{"do": "click", "target": table["ref"]}])
    if not begun:
        return _press(screen, "assign", subject)
    state["opened"] = int(time.time())
    if work:
        learned = [row.get("points"), len(row.get("inspected") or [])]
        idle = state.get("idle") or [None, 0]
        state["idle"] = [learned, idle[1] + 1 if idle[0] == learned else 1]
        if state["idle"][1] > IDLE_PRESSES:
            state.pop("idle")
            return _pause(state)
        return _press(screen, work)
    state["proof"] = dict(zip(("name", "stack", "count", "kind"), proof), subject=begun)
    return goods.free_hand(sit.me, keep=proof[1]) + _press(screen, "take_book")


def _hand_in(sit, state, row):
    """A capstone wants its finished prototype first: make it by a chapter she knows and lay it on the bench. None: beyond her."""
    kind = row["needs_prototype"]
    way = prototype(sit.kit.tree, kind, known(sit))
    if made := next((item for item in goods.belongings(sit.me) if _is(item, kind)), None):
        table, step = bench(sit)
        return _at(sit, table, goods.hold(sit.me, made["name"]) + [{"do": "click", "target": table["ref"]}]) if table else step
    if loose := sit.nearest(lambda item: item.get("item") and _is(item, kind) and scripts._distance(item) <= 4):
        return [{"do": "pick_up", "target": loose["ref"]}]
    if not way:
        return None
    if state.get("told") != row["subject"] and (say := _announce(sit, row["subject"])):
        state["told"] = row["subject"]
        return say
    return _make(sit, *way)


def _announce(sit, subject):
    """A new era changes things for everybody here, so she says what she is about to do to whoever is near."""
    near = sit.nearest(lambda row: row.get("mob") and str(row.get("type", "")).startswith("/mob/living/human") and row.get("stat") in (None, 0))
    text = f"I have learned all I can here, so I am going to work out {subject.replace('_', ' ')}. If I manage, this whole land enters a new age."
    return [{"do": "say", "text": text}] if near else None


def _with_book(sit, state, book):
    """The draft is in her hands: make the prototype beside the bench, lay it down, and put the book back."""
    table, step = bench(sit)
    if not table:
        return step
    proof = state.get("proof")
    if proof and not finished(sit):
        name, stack, count, kind = proof["name"], proof["stack"], proof["count"], proof["kind"]
        if made := next((item for item in goods.belongings(sit.me) if _is(item, kind)), None):
            return _at(sit, table, [{"do": "drop", "material": made["name"]}])  # an inspection needs it on the ground
        if not proof.get("tried") and goods.count(sit.me, stack) >= count:
            if scripts._distance(table) > 2:
                return [{"do": "go", "target": table["ref"]}]
            proof["tried"] = True
            state["tried"].setdefault(proof["subject"], []).append(name)
            return [{"do": "craft", "recipe": name, "material": stack}]
    if scripts._distance(table) > 1:
        return [{"do": "go", "target": table["ref"]}]
    for key in ("proof", "row"):  # read the bench again once the book lies on it
        state.pop(key, None)
    state["opened"] = int(time.time())
    return goods.hold(sit.me, book["name"]) + [{"do": "click", "target": table["ref"]}]


def finished(sit):
    """The book of a chapter she finished with a prototype, while she still carries it, or None."""
    return _book(sit) if (notes(sit).get("proof") or {}).get("subject") in known(sit) else None


def shelve(sit):
    """Lay a finished book back on the bench, where it is kept and others can read it: DONE once it is out of her hands."""
    book = finished(sit)
    return _with_book(sit, notes(sit), book) if book else DONE


def book_due(sit, now=None):
    """True when the book that holds this land's era has not been opened for a week."""
    research = scholar(sit) or {}
    opened = notes(sit).get("opened")
    return bool(research.get("era")) and bool(opened) and (time.time() if now is None else now) - opened > BOOK_DAYS * 86400


def open_book(sit):
    """Take the book off the bench and lay it back, as a reader does: DONE once it was opened again."""
    if not book_due(sit):
        return DONE
    state = notes(sit)
    if book := _book(sit):
        return _with_book(sit, state, book)
    table, step = bench(sit)
    if not table:
        return step
    screen = _screen(sit, table)
    if not screen or scripts._distance(table) > 1:
        return _at(sit, table, goods.free_hand(sit.me) + [{"do": "click", "target": table["ref"]}])
    if not screen["study"].get("book"):
        return None
    return goods.free_hand(sit.me) + _press(screen, "take_book")
