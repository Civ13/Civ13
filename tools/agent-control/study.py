"""Learning from books: the chapters open to a lone scholar, and how one gets written.

On worlds where knowledge is written in books a character starts with almost no recipes. A lone scholar still climbs
the tree the way any player does, at a research bench with a blank book on it:

  findings      what she learned at work elsewhere, such as mining, smelting or foraging, is written in
  trials        experiments at the bench write half a chapter
  prototypes    from a third of the chapter on, the subject's own things can be made with the draft book in hand
  inspections   each kind of thing of the subject within 4 tiles of the bench is sketched into the book

A book she finds, such as one left on an old camp's bench, may hold finished chapters: those she reads there, which takes a minute each.

The finished chapter is learned at once, and opens the next subjects. A chapter that opens a new era (a capstone) also
wants a finished piece laid on the bench, or a pile of materials and a machine seen at work (engines.py). The game says what is open and how far the chapter is
("research" and the bench screen's "study" in the observation, code/modules/research_tree/agent_study.dm); this module
only picks the next ordinary player step. Which chapter to write is prosperity.py's choice, and maker.py makes the things.

Plain steps from an observation: no sockets, no model. What the observation cannot show is kept in box["study"], which
is the character's memory file.
"""
import math
import time

import engines
import goods
import maker
import prerequisites
import scripts
import ways

DONE = scripts.DONE
LATER = maker.LATER  # the answer when there is nothing to do for a chapter just now
BENCH = "/obj/structure/research_bench"
BOOK = "/obj/item/weapon/book"
BENCH_RANGE = 150  # tiles she walks back to her bench; farther away she builds another
BENCH_HOME = 20  # tiles from home within which the bench, and the book on it, count as looked after
PROOF_LIMIT = 7  # things made for one subject before it is set aside (five prototypes count)
SHOWN_LIMIT = 12  # times she shows a machine at work for one chapter: a crude one breaks in two of five
MAX_LOST = 3  # turns beside a bench that is not there any more
GUARDED = 600  # seconds a beast may stand by her bench before she builds another
MAX_COST = 20.0  # a thing that takes more work than this, in logs, is not worth making to learn from
ROAD_COST = 400.0  # but for a chapter on the road to the later eras
STANDING_COST = 6.0  # and what stands takes up ground for good
SKETCHED = 105  # points up to which a chapter that opens an era can be written by looking at things
IDLE_PRESSES = 15  # goes at the bench that teach nothing before she turns to other work
PAUSE = 300  # seconds she then leaves the bench alone
WRITING = ("/obj/item/weapon/pen/stylus", "/obj/item/weapon/writing_slate", ways.PENCIL)  # writing tools to rest on the bench, the quickest first
WRITING_COST = 8.0  # logs one may cost her
INSTRUMENT_COST = 15.0  # and the abacus, drafting set or glass that a subject asks for at the bench from 1713 on
LAST_POINTS = 12  # missing points that the writing tool on the bench has written sooner than she has made another thing
STALLED, LINGER = 36, 50  # times in a row she waits beside a chapter that doesn't grow before she sets it aside, and the tenths of a second each takes
READS = 6  # times she sits down to one chapter: being called away or the dark breaks it off, and what is read stays read
SWAPS = 2  # times she turns to the other book on the bench for one chapter
BOOK_DAYS = 7  # a land forgets a chapter nobody opens for two weeks (era_loss.dm): she takes the book up twice as often
# Prototypes she leaves alone: they lay a floor or wall under her feet, or say something about a town she is not running.
UNWANTED = ("floor", "wall", "door", "road", "bridge", "stairs", "grave", "gallows", "skull", "charter", "recruitment", "faction", "nation", "propaganda",
            "pillory", "trap", "bomb", "seat", "flag", "stamp", "boundary", "depot", "outhouse")
# The chapters that lead to the later eras, in the order one person best learns them.
ROAD = ("basic_tools", "stone_arms", "pottery_storage", "primitive_construction", "bronze_working", "resource_processing", "iron_smithing", "iron_tools",
        "watermills", "papermaking", "early_cells", "carts", "gunpowder", "cannon", "blast_furnaces", "wagons_ships", "steelmaking", "field_artillery",
        "machined_tools", "steam_power", "combustion", "galvanic_cells", "electricity", "automobiles", "mechanized_war")
# What a chapter that opens an era asks for besides its points, made by other chapters: a finished piece, or materials and
# what the machine is built of that she must show at work.
CAPSTONES = {
    "bronze_working": (ways.WARE + "/axehead",),
    "watermills": (ways.FLOUR,),
    "gunpowder": (ways.POUCH,),
    "steam_power": (ways.ORE + "coal", ways.IRON, ways.COPPER) + engines.TAKES["steam_power"],
    "electricity": (ways.COPPER, ways.ZINC, ways.LEAD, ways.RUBBER) + engines.TAKES["electricity"],
    "mechanized_war": (ways.STEEL, ways.RUBBER, ways.LEAD, ways.ORE + "sulphur", ways.ORE + "saltpeter") + engines.TAKES["mechanized_war"],
}
ERAS = tuple(CAPSTONES) + ("gunpowder", "printing_currency", "steam_power", "electricity", "powered_flight", "mechanized_war", "aviation_rocketry")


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
    notes(sit).update(beyond={}, set_aside=[], reads={}, swaps={})


# What a chapter can be learned from -----------------------------------------------------------------------------


def proofs(sit, subject):
    """The ways to make the subject's own things that she can afford to learn from, the easiest first, one for each kind."""
    works = maker.works(sit)
    kept = works.__dict__.setdefault("proofs", {})
    if subject not in kept:
        prices, bad, best = works.prices(), works.bad(), {}
        for way in works.ways.by_chapter.get(subject, ()):
            if way.how != "craft" or not way.makes.startswith("/obj/") or way.skill > works.skill or any(word in way.recipe.lower() for word in UNWANTED):
                continue
            if way.both:  # one hand holds the draft
                continue
            cost = works.cost(way, 1, prices) if works.ways.open(way, works.known, works.era, bad, subject) else None
            if cost is not None:
                cost += STANDING_COST if works.is_station(way.makes) else 0
                if cost <= (ROAD_COST if subject in ROAD else MAX_COST) and (way.makes not in best or cost < best[way.makes][0]):
                    best[way.makes] = (cost, way.id)
        kept[subject] = [works.ways.by_id[name] for _, name in sorted(best.values())]
    return kept[subject]


def within_her(sit, subject):
    """True when she can finish a chapter here: things to learn from, and for one that opens an era what else it asks for."""
    works = maker.works(sit)
    return bool(proofs(sit, subject)) and (subject not in ERAS or subject in CAPSTONES and all(works.could(key) for key in CAPSTONES[subject]))


def chapters(sit):
    """(chapters she can write here, chapters among the open ones that would move the land into a new era)."""
    research = scholar(sit) or {}
    if getattr(sit.kit, "tree", None) is None:
        return [], []
    aside, advances = notes(sit)["set_aside"], set(research.get("advances") or [])
    able = [node for node in research.get("open") or [] if isinstance(node, str) and node not in aside and within_her(sit, node)]
    return [node for node in able if node not in advances], [node for node in able if node in advances]


def writing(sit):
    """The chapter begun on her bench, by what the bench last said, or "". One whose groundwork she lacks teaches her nothing."""
    state = notes(sit)
    row = state.get("row") or {}
    subject = row.get("subject") or ""
    return subject if "points" in row and subject not in state["set_aside"] and subject in (prerequisites.fields(sit.me, "research").get("open") or ()) else ""


# The bench ------------------------------------------------------------------------------------------------------


def _screen(sit, bench):
    return next((row for row in sit.observation.get("screens") or [] if isinstance(row, dict) and isinstance(row.get("study"), dict)
                 and row.get("ref") == bench.get("ref") and row.get("status") == "interactive"), None)


def _note(sit):
    """Keep what the bench beside her says while its page is open. That bench, or None."""
    near = sit.nearest(lambda row: _is(row, BENCH) and _screen(sit, row))
    if near:
        screen = _screen(sit, near)
        notes(sit).update(row=dict(screen["study"]), bench=list(scripts.place(scripts.position(sit.me), near)))
        return near
    return None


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
    place, by = state.get("bench"), prerequisites.fields(sit.observation, "here")
    hers = bool(place) and bench_near_home(sit) and scripts.away(here, place) <= BENCH_RANGE and state.get("lost", 0) < MAX_LOST
    close = 1 if prerequisites.number(by.get("light")) and by["light"] < maker.DARK else 3
    stands = [list(scripts.place(here, row)) for row in sit.observation.get("nearby") or [] if isinstance(row, dict) and _is(row, BENCH)]
    row = sit.nearest(lambda row: _is(row, BENCH) and list(scripts.place(here, row)) == place)
    if not row and not (hers and (place in stands or scripts.away(here, place) > close)):  # the book lies on hers: a nearer one is of no use while that is there
        row = sit.nearest(lambda row: _is(row, BENCH) and (home is None or scripts.away(home, scripts.place(here, row)) <= BENCH_HOME))
    if row:
        state["bench"], state["lost"] = list(scripts.place(here, row)), 0
        state.pop("guarded", None)
        goods.made(sit, "research bench")
        return row, None
    if hers:
        if scripts.away(here, place) > close:
            return None, [{"do": "travel", "x": place[0], "y": place[1]}]
        # It may only be hidden, by the dark or by a beast beside it: then she turns to other work until that has gone.
        guarded = place in stands
        since = state.setdefault("guarded", int(time.time())) if guarded else 0
        if (not guarded and not by.get("unlisted_standing") or guarded and time.time() - since > GUARDED) and not sit.__dict__.get("missed"):  # once a turn, however many chapters ask for it
            sit.missed, state["lost"] = True, state.get("lost", 0) + 1
        return None, LATER
    for key in ("bench", "row", "guarded"):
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
    step = goods.yard(sit, beside=place, keep=maker.works(sit).lanes())
    return (goods.craft(sit, "campfire", goods.LOG) if step == DONE else step) or _pause(state)


def _tool_to_rest(sit, state, row):
    """With a writing tool resting on it the bench goes on with the chapter while she works within 3 tiles. (the tool for that, the next step towards it):
    (None, DONE) when one lies there, or she can get none for little work."""
    works = maker.works(sit)
    if row.get("writing_tool") != "" or state.get("rested", 0) >= maker.TRIES:
        return None, DONE
    own = {way.makes for way in works.ways.by_chapter.get(row.get("subject"), ())}  # one of the chapter's own things would be taken apart and studied
    prices = {key: 0 if works.have(key) else works.price(key) for key in WRITING if key not in own}
    key = next((key for key, price in prices.items() if price is not None and price <= WRITING_COST), None)
    step = works.get(key) if key else None
    return (None, DONE) if step in (LATER, None) else (key, step)


def _instrument(sit, state, row):
    """The next step towards the instrument of the subject lying by the bench, which writes nothing by itself without one: DONE when it needs none, or she can get none for little work."""
    works, subject, laid = maker.works(sit), row.get("subject"), state.setdefault("laid", {})
    prices = {key: 0 if works.have(key) else works.price(key) for key in map(ways.key_of, row.get("instrument") or ())}
    key = min((key for key, price in prices.items() if price is not None and price <= INSTRUMENT_COST), key=prices.get, default=None)
    if not key or laid.get(subject, 0) >= maker.TRIES or (step := works.get(key)) in (LATER, None):
        return DONE
    if step != DONE or (step := works.take_up(key)) != DONE:
        return step or DONE
    works.memo["waste"] = [kind for kind in works.memo.get("waste") or [] if kind != ways.path(key)]
    if works.at_shop:
        laid[subject] = laid.get(subject, 0) + 1
        state.pop("row", None)  # read the bench again
    return works.put_down(key) or DONE


def _writes(row):
    """True while a tool on the bench goes on with the chapter, as long as she stays near."""
    return bool(row.get("writing_tool")) and not row.get("instrument")


def linger(sit):
    """What she does when all else waits or is done: stay beside the bench while it writes. None when it doesn't."""
    state = notes(sit)
    near, row, subject = _note(sit), state.get("row") or {}, writing(sit)
    if not subject or _book(sit) or _written(row) or _bench_work(row) or not _writes(row):
        return None
    points, waited = state.get("grown") or [None, 0]
    if points != row.get("points"):
        waited = 0
    elif waited >= STALLED:
        state.pop("grown")
        state["set_aside"].append(subject)
        return None
    if prerequisites.flag(row.get("lit")) is False and (step := _light(sit, state, near)):
        return None if step == LATER else step
    table, step = bench(sit)
    if not table:
        return None if step == LATER else step
    if not _screen(sit, table) or scripts._distance(table) > 1:
        return _at(sit, table, _open(sit, table))
    state["grown"] = [row.get("points"), waited + 1]
    return [{"do": "wait", "ticks": LINGER}]


def _rest_tool(sit, state, key, table):
    works, hands = maker.works(sit), maker.Hands(maker.works(sit))
    if works.grip(hands, key):
        hands.do(maker.click(table["ref"]))
        state["rested"] = state.get("rested", 0) + 1
        state.pop("row", None)  # read the bench again
    return works.work(hands, f"rest a {maker.short(key)} on the bench")


def _book(sit):
    return next((item for item in goods.belongings(sit.me) if _is(item, BOOK)), None)


# Reading --------------------------------------------------------------------------------------------------------


def readable(sit):
    """The finished chapters in the books on her bench that she could learn by reading them there, by what the bench last said."""
    state, learned = notes(sit), known(sit)
    if _book(sit):
        return []  # the bench is without it
    return [name for name in (state.get("row") or {}).get("readable") or [] if name not in learned and state.get("reads", {}).get(name, 0) < READS]


def read(sit):
    """Read the next finished chapter on her bench: DONE once there is none left for her."""
    table, state = _note(sit), notes(sit)
    todo = readable(sit)
    if not todo:
        return DONE
    if prerequisites.flag(state["row"].get("lit")) is False and (step := _light(sit, state, table)):
        return step
    table, step = bench(sit)
    if not table:
        return step
    screen = _screen(sit, table)
    if not screen or scripts._distance(table) > 1:
        return _at(sit, table, _open(sit, table))
    reads = state.setdefault("reads", {})
    reads[todo[0]] = reads.get(todo[0], 0) + 1
    return _press(screen, "study", todo[0])


def _open(sit, table):
    """The steps of somebody beside the bench that open its page."""
    return goods.calm(sit.me) + goods.free_hand(sit.me) + [{"do": "click", "target": table["ref"]}]


# The chapter ----------------------------------------------------------------------------------------------------


def _bench_work(row):
    """What the bench alone can still teach of a chapter: its button, or ""."""
    if _written(row):
        return ""
    if row.get("findings"):
        return "log_findings"
    if row.get("trials_left"):
        return "run_experiment"
    return "inspect_structure" if row.get("inspect") else ""


def _written(row):
    """True once a chapter has all its points and only waits for what else it asks."""
    return (row.get("points") or 0) >= (row.get("target") or 0) > 0


def drafting(sit):
    """True while she makes something with the draft on her."""
    return bool(notes(sit).get("proof")) and _book(sit) is not None


def shown(sit):
    """The kinds of thing she has made for the bench to look at and that it has not seen yet: they stay beside it."""
    state, works = notes(sit), maker.works(sit)
    row, kinds = state.get("row") or {}, set()
    for subject, made in state["tried"].items():
        if subject in works.begun and subject not in state["set_aside"]:
            seen = row.get("inspected") or [] if row.get("subject") == subject else []
            kinds |= {_kind(works.ways.by_id[way]) for way in made if way in works.ways.by_id} - set(seen)
    if way := works.ways.by_id.get((state.get("proof") or {}).get("way")):
        kinds.add(_kind(way))
    return kinds


def _proof(sit, state, row):
    """The next thing to make for the chapter: a kind the bench has not seen, else another prototype of the easiest."""
    if any(isinstance(hand, dict) and hand.get("name") == scripts.LAME for hand in goods.hands(sit.me)):
        return None  # the draft takes one hand and the work the other
    subject, seen = row["subject"], row.get("inspected") or []
    tried, beyond = state["tried"].get(subject, []), state["beyond"].get(subject, [])
    if len(tried) >= PROOF_LIMIT:
        return None
    able = [way for way in proofs(sit, subject) if way.id not in beyond]
    drawn = subject in ERAS and row.get("points", 0) >= SKETCHED  # looking at more kinds of thing brings nothing now
    fresh = next((way for way in able if _kind(way) not in seen and way.id not in tried), None) if not drawn else None
    again = able[0] if able and row.get("prototypes_left") else None
    if fresh and again and row.get("prototype_points"):  # the last few points may come cheaper from the easiest thing made once more
        works = maker.works(sit)
        goes = math.ceil(max(0, (row.get("target") or 0) - (row.get("points") or 0)) / row["prototype_points"])
        if goes <= row["prototypes_left"] and goes * (works.cost(again, 1, works.prices()) or 0) < (works.cost(fresh, 1, works.prices()) or 0):
            return again
    return fresh or again


def _kind(way):
    """The type path of what a way makes, as the bench names it."""
    return ways.path(way.makes).partition("#")[0]


def _made(sit, way):
    """How many of a thing she has, or how many stand where the bench can look at them."""
    works = maker.works(sit)
    if not way.makes.startswith(ways.SOLID):
        return works.have(way.makes)
    return sum(row.get("type") == _kind(way) and works.off(row, notes(sit)["bench"]) <= maker.SKETCHED for row in works.rows)


def _asked(sit, state, row):
    """The next step towards what a chapter asks for besides its points, or None when she cannot do it.

    DONE when only a machine at work is wanted and everything for it is there: then she needs the book."""
    if kind := row.get("needs_prototype"):
        if maker.works(sit).have(ways.key_of(kind)) < 1 and state.get("told") != row["subject"] and (say := _announce(sit, row["subject"])):
            state["told"] = row["subject"]
            return say
        return _hand_in(sit, state, ways.key_of(kind))
    waiting = None
    for kind, owed in (row.get("bill") or {}).items():
        step = _hand_in(sit, state, ways.key_of(kind), min(math.ceil(owed), maker.PILE))
        if step not in (None, LATER):
            return step
        waiting = waiting or step
    if waiting or not row.get("demonstration"):
        return waiting
    if state.setdefault("shown", {}).get(row["subject"], 0) >= SHOWN_LIMIT:
        return None
    return engines.ready(maker.works(sit), row["subject"])


def _hand_in(sit, state, key, count=1):
    """The next step towards so many of a thing on the bench."""
    works = maker.works(sit)
    if (step := works.get(key, count)) != DONE:
        return step
    table, step = bench(sit)
    if not table:
        return step
    if works.shop and (step := works.walk(works.shop)) != DONE:
        return step
    hands = maker.Hands(works)
    if works.grip(hands, key, count):
        hands.do(maker.click(table["ref"]))
        state.pop("row", None)  # read the bench again
    return works.work(hands, f"lay {maker.short(key)} on the bench")


def study(sit, subject="", first=False):
    """The next step towards a chapter: the one begun on her bench, else this one. With first this one goes before the one begun.

    LATER when the bench is no use just now, None when she can do nothing for the chapter."""
    if scholar(sit) is None or getattr(sit.kit, "tree", None) is None:
        return None
    state, works = notes(sit), maker.works(sit)
    book, near = _book(sit), _note(sit)
    row = state.get("row") or {}  # what the bench last said, also while she is away gathering
    if near and not book and state.pop("swap", None) and row.get("books") == 2:  # what is laid down last lies under the other
        return _press(_screen(sit, near), "swap_books")
    begun = writing(sit)
    if first and begun != subject:
        begun = ""  # what is written of the other one stays in the book
    proof = None
    if begun and not book:
        if not _written(row) and (step := _instrument(sit, state, row)) != DONE:
            return step
        if row.get("needs_prototype") or _written(row):
            step = _asked(sit, state, row)
        elif _bench_work(row):
            step = DONE
        elif _writes(row) and (row.get("target") or 0) - (row.get("points") or 0) <= LAST_POINTS:
            step = LATER  # linger()
        else:
            # Everything the bench alone can teach is written: get ready for the next prototype before taking the book.
            step = works.settle()
            while step == DONE and (proof := _proof(sit, state, row)) and (step := works.prepare(proof)) is None:
                state["beyond"].setdefault(begun, []).append(proof.id)  # she cannot get what it takes
                step = DONE
            step = step if step != DONE or proof else LATER if _writes(row) else None
        if step not in (DONE, None):
            return step
        if step is None:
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
    barred = not begun and subject in (row.get("barred") or ())  # the book holds it, but not so that she could read it: it takes another one
    if barred and (row.get("books") or 0) < 2:
        return _make(sit, "book", goods.PLANK, 4)
    work = _bench_work(row) if begun else ""
    if work and time.time() < state.get("pause", 0):
        return LATER
    if work and prerequisites.flag(row.get("lit")) is False and (step := _light(sit, state, near)):
        return step
    if not begun and not first and (step := works.clear_out()) != DONE:
        return step
    pen, step = _tool_to_rest(sit, state, row) if begun else (None, DONE)
    if step != DONE:
        return step  # it may lead her far from the bench, and she only goes back with the tool
    table, step = bench(sit)
    if not table:
        return step
    screen = _screen(sit, table)
    if not screen or scripts._distance(table) > 1:
        return _at(sit, table, _open(sit, table))
    if barred:
        swaps = state.setdefault("swaps", {})
        swaps[subject] = swaps.get(subject, 0) + 1
        return _press(screen, "swap_books") if swaps[subject] <= SWAPS else None
    if not begun:
        state.pop("rested", None)
        if "readable" not in row and state.get("asked") == subject:  # an older game doesn't say that the book holds it already: that is why it stays as it was
            state.pop("asked")
            return _press(screen, "study", subject)
        state["asked"] = subject
        return _press(screen, "assign", subject)
    if pen and (step := _rest_tool(sit, state, pen, table)):
        return step
    state["opened"] = int(time.time())
    if work:
        learned = [row.get("points"), len(row.get("inspected") or [])]
        idle = state.get("idle") or [None, 0]
        state["idle"] = [learned, idle[1] + 1 if idle[0] == learned else 1]
        if state["idle"][1] > IDLE_PRESSES:
            state.pop("idle")
            return _pause(state)
        return _press(screen, work)
    if _written(row):
        state["proof"] = {"show": {}, "subject": begun}
        state["shown"][begun] = state["shown"].get(begun, 0) + 1
    else:
        state["proof"] = {"way": proof.id, "subject": begun, "had": _made(sit, proof)}
    if row.get("books") == 2:
        state["swap"] = True
    return goods.free_hand(sit.me) + _press(screen, "take_book")


def _announce(sit, subject):
    """A new era changes things for everybody here, so she says what she is about to do to whoever is near."""
    near = sit.nearest(lambda row: row.get("mob") and str(row.get("type", "")).startswith("/mob/living/human") and row.get("stat") in (None, 0))
    text = f"I have learned all I can here, so I am going to work out {subject.replace('_', ' ')}. If I manage, this whole land enters a new age."
    return [{"do": "say", "text": text}] if near else None


def _with_book(sit, state, book):
    """The draft is in her hands: make the thing at the shop beside the bench, lay it down there, and put the book back."""
    proof, works = state.get("proof"), maker.works(sit)
    if proof and "show" in proof and not proof.get("over") and not finished(sit):
        if (step := engines.show(works, proof["subject"], proof["show"])) not in (DONE, None):
            return [{"do": "wait", "ticks": 10}] if step == LATER else step
        if step is None:  # she could not even begin
            state["shown"][proof["subject"]] = state["shown"].get(proof["subject"], 0) + SHOWN_LIMIT // 4
        proof["over"] = True
    way = works.ways.by_id.get(proof["way"]) if proof and proof.get("way") and not finished(sit) else None
    if way and not proof.get("over"):
        works.learning = proof["subject"]
        if _made(sit, way) <= proof["had"]:
            step = works.follow(way, 1)
            if step not in (None, LATER):
                return step
            state["beyond"].setdefault(works.learning, []).append(way.id)  # it did not work out
        else:
            if not works.is_station(way.makes) and (step := works.put_down(way.makes)) not in (DONE, None):
                return step  # the bench looks at what lies near it
            state["tried"].setdefault(works.learning, []).append(way.id)
            works.waste(way.makes)
        proof["over"] = True
    table, step = bench(sit)
    if not table:
        return step
    if scripts._distance(table) > 1:
        return [{"do": "go", "target": table["ref"]}]
    for key in ("proof", "row"):  # read the bench again once the book lies on it
        state.pop(key, None)
    state["opened"] = int(time.time())
    return goods.calm(sit.me) + goods.hold(sit.me, book["name"]) + [{"do": "click", "target": table["ref"]}]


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
        return _at(sit, table, _open(sit, table))
    if not screen["study"].get("book"):
        return None
    return goods.free_hand(sit.me) + _press(screen, "take_book")
