"""The prosperity score: how well Ada lives, which job would help most, and whether it is time for a new era.

Five sides of a life score 0 to 100 each and are multiplied together, so a strong side cannot make up for a weak one:

  living        food, water, health and mood, over the last season
  home          a house, its comforts and a fire
  craft         places to work, kinds of work really done, and skill
  equipment     one good thing for each job: cut, dig, carry, haul, hold water, hunt, wear, travel
  achievements  this era's chapters, and firsts

Every kind of thing counts once and fades as it wears. Only what she could get counts: what she tried for in vain leaves the
sum until a new chapter opens another way to it. The weakest side picks the next job. A chapter that would take the whole land
into a new era waits until life is sound and nothing worthwhile is left to do in this one.

look() takes in what each turn shows. The rest reads it: score(), jobs(), ready() and line().
"""
import math
import time
from typing import NamedTuple

import blueprints
import care
import gear
import goods
import greens
import homestead
import maker
import needs
import prerequisites
import scripts
import settling
import study

SIDES = ("living", "home", "craft", "equipment", "achievements")
READY = 75  # the whole score a new era asks for
SOUND = 60  # and what Living and Home must have at least
WEAK = 50  # no other side may be below this
FLOOR = 0.05  # what a thing she lacks counts as: nothing at all would hide every other gain
BEHIND = 0.7  # a thing one step behind the best she knows of
SEASON = 5400  # seconds of play; Living is judged over one of the game's seasons
YEAR = 4 * SEASON
UPKEEP = ("larder", "bench", "visit", "read", "shelve", "book", "repair", "store", "dress", "mend", "bandages", "herbs", "antidote", "greens")  # jobs that come back, so one that failed is tried again
REST = 1800  # after this long
BUCKET = 600  # seconds of play each stored piece of that season covers
MAX_GAP = 300  # the most one turn may add to her time played: the rest of a longer gap she was not there
HOME_RANGE = 200  # tiles: a home farther away than this belongs to another life
NEAR_HOME = 25  # tiles from home within which what stands counts as hers to use
FIRE_RANGE = 15
SITE = 20  # tiles round home in which she looks for a place to build
WHOLE = 0.85  # share of a building's pieces from which it can be lived in
DIM = 0.2  # light below which a thing that is not listed may only be out of sight
NIGHT_SIGHT = scripts.NIGHT_SIGHT
HUNGRY = 50  # level of hunger below which finding and cooking a meal goes before all other work
WORK_LIMIT = 150  # turns spent on one job before she lets it be
LONG_LIMIT = 1200  # the same for a chapter, and for what maker.py makes from the ground up
AS_EASY = 1.5  # how much more work a better thing may be to be made at once
# Buildings by the chapters they need, best last.
BUILDINGS = (("hut", ("primitive_construction", "basic_furniture")), ("cabin", ("primitive_construction", "basic_furniture")), ("house", ("primitive_construction", "basic_furniture", "stone_masonry")))
HOUSE_EFFORT = 30  # half the sixty logs it takes (goods.effort() counts in logs): nothing else keeps her safe
DOOR_EFFORT, TIGHT_EFFORT = 13, 10  # the same for brackets, bar, lock and the mallet that fits them
FAR = 100.0  # the same for a thing nobody can tell the work of yet
GEAR_EFFORT, GEAR_GAIN = 20, 3  # the same for the best clothes a chapter teaches to make, and how much being better dressed counts for in choosing it
WEIGHED = ("carry", "wear")  # what gear.py weighs by itself, where the game tells what clothes and bags do
LEVELS = {name: level for level, (name, _) in enumerate(BUILDINGS, 1)}
# What keeps a lone settler alive goes before a house: something to carry and to wear, tools and bandages, and once she is dressed
# armor. Each is a short chapter with nothing before it.
SURVIVAL, ARMOR = ("weaving", "basic_tools", "herbalism"), ("padded_armor",)
QUICK = 12  # logs, those for an axe included, up to which clothes and bandages she lacks are made before the next of these chapters
AID_EFFORT = 5  # what a first dressing takes in work, as far as nobody can tell yet
# Chapters in the order that helps a lone settler most, for when the score does not tell two apart.
ORDER = ("basic_tools", "primitive_construction", "basic_furniture", "pottery_storage", "herbalism", "weaving", "padded_armor", "stone_arms", "carts", "cooperage",
         "basic_agriculture", "resource_processing", "bronze_working", "stone_masonry", "iron_smithing", "iron_tools", "hygiene",
         "archery", "field_defenses")
ORDER += tuple(chapter for chapter in study.ROAD if chapter not in ORDER)
RESERVE = {"well stocked": 1.0, "healthy": 1.0, "lean": 0.6, "nearly spent": 0.25, "starving": 0.0}
DIET = {"plenty": 1.0, "adequate": 1.0, "low": 0.5, "depleted": 0.1}
WORKS = (("joinery", ("stool",)), ("weaving", ("woven basket", "pack basket", "sandals")), ("clay work", ("clay jug",)))
MUG, WELL = goods.BY_KEY["mug"], goods.BY_KEY["well"]
TOOLS = {"chisel": ("chisel",), "mallet": ("mallet",), "wheel": ("wheel",)}  # what she sets down between jobs
KEPT = ("spade", "bucket")  # tools that may lie at her shop until a job takes them along: a full bag has no room for them
TRACKED = dict({thing.key: thing.words for thing in goods.THINGS if not thing.makes}, **TOOLS)  # maker.py knows where the rest is


class Part(NamedTuple):
    """One thing a side counts, from 0 to 1."""
    side: str
    name: str
    weight: float
    value: float


class Job(NamedTuple):
    name: str  # a thing's key, "house", "visit", "larder", "bench", "read", "book", "dress", "wear:<kind>", "chapter:<id>" or "advance:<id>"
    side: str
    effort: float = 0.0
    upkeep: bool = False  # keeps what she has; it does not hold a new era back as something left to gain


def notes(sit):
    return sit.box.setdefault("prosperity", {})


def _clip(value):
    return max(0.0, min(1.0, float(value)))


# What this turn shows -------------------------------------------------------------------------------------------


def look(sit, now=None):
    """Note what can be seen of her life. Called once each turn, before anything is chosen."""
    if study.scholar(sit) is None:
        return
    now = time.time() if now is None else now
    state = notes(sit)
    here = scripts.position(sit.me)
    spent = max(0.0, min(MAX_GAP, now - state.get("seen", now)))
    state["seen"], state["played"] = now, state.get("played", 0.0) + spent
    home = scripts.base(sit)
    if home and home[2] == here[2] and scripts.away(here, home) > HOME_RANGE:
        for key in ("home", "buildings", "room", "things", "had"):
            state.pop(key, None)
        study.notes(sit).pop("bench", None)
        sit.box["home"] = None
    chapters = [len(study.known(sit)), prerequisites.fields(sit.me, "research").get("era") or 0]
    # Each chapter, and each era, may open a way to what was out of reach. What failed is also tried again after a season.
    if chapters != state.get("chapters") or state["played"] - state.get("afresh", 0.0) > SEASON:
        state["chapters"], state["afresh"] = chapters, state["played"]
        goods.memo(sit).update(tries={}, steps={}, out={}, looks=0)
        study.start_over(sit)
    if None in here or prerequisites.underground(sit.observation):
        return
    greens.look(sit)
    _see_buildings(sit, state, here)
    _see_things(sit, state, here)
    living = _side([part for part in parts(sit) if part.side == "living"])
    piece, pieces = int(state["played"] // BUCKET), state.setdefault("living", [])
    if not pieces or pieces[-1][0] != piece:
        pieces.append([piece, 0.0, 0.0])
        del pieces[:-(SEASON // BUCKET)]
    pieces[-1][1] += spent
    pieces[-1][2] += spent * living


def _lit(sit):
    light = (sit.observation.get("here") or {}).get("light")
    return not prerequisites.number(light) or light >= DIM


def _share(sit, name, site):
    """How much of a building stands, as far as she can tell from here."""
    done, left = blueprints.progress(dict(site, name=name, skipped=[]), sit.observation, sit.box.get("structures") or [])
    return len(done) / max(1, len(done) + len(left))


def _see_buildings(sit, state, here):
    sites = state.setdefault("buildings", {})
    plan = sit.box.get("project")
    gone = blueprints.note_walls(sit.observation, sit.box.setdefault("structures", []), plan if isinstance(plan, dict) else None)
    for name, site in sites.items():
        if site["z"] == here[2] and gone & blueprints.footprint(dict(site, name=name)):
            site["share"] = _share(sit, name, site)  # a piece she took for built is not there
    name = plan.get("name") if isinstance(plan, dict) else ""
    if name in blueprints.BLUEPRINTS and all(type(plan.get(axis)) is int for axis in ("x", "y", "z")):
        place = {axis: plan[axis] for axis in ("x", "y", "z")}
        site = sites.get(name)
        if not site or any(site[axis] != place[axis] for axis in place):
            site = sites[name] = dict(place, share=0.0)
        # Walls hide the pieces behind them, so a piece once seen counts until she stands inside.
        site["share"] = max(site["share"], _share(sit, name, site))
    inside = room(sit)
    if inside and inside != name and _lit(sit):
        sites[inside]["share"] = _share(sit, inside, sites[inside])
    for kind, site in sites.items():
        if kind != name and site["share"] >= WHOLE:
            site["whole"] = True
    for kind, site in sites.items():
        site["door"] = homestead.note_door(sit, dict(site, name=kind))
        homestead.note_chest(sit, dict(site, name=kind))
    judged = (sit.observation.get("here") or {}).get("home")
    if inside and isinstance(judged, dict):
        state["room"] = {"in": inside, "have": list(judged.get("have") or []), "at": state["played"]}
    if owned := house(sit):
        rows = homestead.worn(sit, site_of(sit, owned))
        state["open"] = sum(bool(row.get("gaps") or row.get("unnotched")) for row in rows)  # log walls the wind blows through
        state["worn"] = len(rows) - state["open"]
    if best := house(sit) or name:
        state["home"] = front(best, sites[best]) if best in sites else state.get("home")


def _see_things(sit, state, here):
    """Keep track of what is hers and where it stands: what she made just now, and what she set down."""
    memo = goods.memo(sit)
    things, did = state.setdefault("things", {}), state.setdefault("did", [])
    before, had = state.get("near") or {}, state.get("had") or []
    making, dropping = memo.pop("making", ""), memo.pop("dropping", "")
    rows = [row for row in sit.observation.get("nearby") or [] if isinstance(row, dict) and not row.get("mob") and scripts._distance(row) <= 4
            and not prerequisites.drowned(row)]
    home, inside = scripts.base(sit), room(sit)
    near, carried = {}, []
    for key, words in TRACKED.items():
        close = [row for row in rows if goods.named(row.get("name"), words)]
        beside = [row for row in close if scripts._distance(row) <= 1]
        if goods.carried(sit.me, words):
            carried.append(key)
        near[key] = len(beside) + sum(goods.named(row.get("name"), words) for row in goods.belongings(sit.me))
        thing = goods.BY_KEY.get(key)
        if thing and thing.recipe == making and making and near[key] > before.get(key, 0):
            goods.made(sit, making)
            if beside:
                things[key] = list(scripts.place(here, min(beside, key=scripts._distance)))
            if key not in did:
                did.append(key)
        if key in carried:
            things.pop(key, None)
            if key not in did:
                did.append(key)
        elif key in had and beside:
            row = min(beside, key=scripts._distance)
            if key == dropping:
                memo["old"] = (memo.get("old") or [])[-19:] + [row.get("ref")]
            else:
                things[key] = list(scripts.place(here, row))
        place = things.get(key)
        if place and scripts.away(here, place) <= NIGHT_SIGHT and indoors(sit, place) == inside \
                and not any(scripts.away(scripts.place(here, row), place) <= 1 for row in close):
            things.pop(key)  # she looks at where it was
    fire = sit.nearest(lambda row: scripts.is_fire(sit, row))
    if fire and home and scripts.away(home, scripts.place(here, fire)) <= FIRE_RANGE:
        things["campfire"] = list(scripts.place(here, fire))
    state["near"], state["had"] = near, carried
    did += [thing.key for thing in goods.THINGS if thing.makes and thing.key not in did and maker.works(sit).shape(thing)]


# Places ---------------------------------------------------------------------------------------------------------


def site_of(sit, name):
    return dict((notes(sit).get("buildings") or {})[name], name=name)


def house(sit):
    """The best building of hers that can be lived in, or ""."""
    sites = notes(sit).get("buildings") or {}
    return max((name for name in sites if name in LEVELS and sites[name].get("whole")), key=LEVELS.get, default="")


def front(name, site):
    """The tile before a building's door."""
    for row, line in enumerate(blueprints.BLUEPRINTS[name]["grid"]):
        if "D" in line:
            return [site["x"] + line.index("D"), site["y"] - row - 1, site["z"]]
    return [site["x"], site["y"], site["z"]]


def indoors(sit, place):
    """Which of her buildings a place lies in, or ""."""
    for name, site in (notes(sit).get("buildings") or {}).items():
        if place[2] == site["z"] and tuple(place[:2]) in blueprints.interior(dict(site, name=name)):
            return name
    return ""


def room(sit):
    """The building of hers she stands in, or ""."""
    here = scripts.position(sit.me)
    return "" if None in here else indoors(sit, here)


# What she has and could have ------------------------------------------------------------------------------------


given_up = goods.given_up


def give_up(sit, job, soon=False):
    """What cannot be done now is left until she learns a chapter, or a year has passed. Upkeep, clothes and the way to a new era are tried again soon."""
    goods.memo(sit).setdefault("out", {})[job] = notes(sit).get("played", 0) + (REST if soon or job in UPKEEP or job.startswith(("wear:", "advance:")) else YEAR)


def _weighed(sit, thing):
    """True for a bag or a garment where gear.py weighs all she could wear, and not only the few of goods.py."""
    return thing.use in WEIGHED and gear.sheet_of(sit) is not None


def _within_reach(sit):
    """The chapters she knows and those she could begin now."""
    research = prerequisites.fields(sit.me, "research")
    return study.known(sit) | set(research.get("open") or [])


def _counts(sit, thing):
    """Whether a thing can earn her room its comfort: a furnished room takes a table, which only the larger house has room for."""
    return thing.use != "furniture" or "t" in "".join(blueprints.BLUEPRINTS[house(sit) or "hut"]["grid"])


def _open(sit, thing, wider=False):
    """True when she could make a thing with what she knows, or (wider) could begin to learn now."""
    if thing.makes:
        return maker.works(sit).could(thing.makes, wider)
    chapters = {thing.chapter, goods.SPADE.chapter if goods.digs(sit, thing) else ""} - {""}
    return chapters <= (_within_reach(sit) if wider else study.known(sit))


def _effort(sit, thing):
    """How much work a thing is now, in logs."""
    works = maker.works(sit)
    price = works.price(thing.makes) if thing.makes else goods.effort(thing, lambda key: 0.0 if works.have(key) else works.price(key))
    return FAR if price is None else price


def has(sit, thing):
    """How good a thing of hers is, 0 to 1; 0 when she has none."""
    if thing.makes:
        return maker.works(sit).shape(thing)
    if thing.place not in ("yard", "shore", "room"):
        row = goods.usable(sit, thing)
        if not row and thing.key in KEPT:
            return maker.works(sit).shape(thing)
        return goods.shape(row) if row and goods.in_place(sit, thing) else 0.0
    state = notes(sit)
    if thing.side == "craft":
        return float(thing.key in (state.get("did") or []))  # work she has done once
    if thing is WELL:
        return float(water_at_home(sit) and not goods.memo(sit).get("well"))  # not before it is deep enough
    place = (state.get("things") or {}).get(thing.key)
    if thing.place != "room":
        home = scripts.base(sit)
        return float(bool(place) and (home is None or scripts.away(home, place) <= (NEAR_HOME if thing.place == "yard" else scripts.KNOWN_WATER)))
    owned, seen = house(sit), state.get("room") or {}
    if not owned:
        return 0.0
    if seen.get("in") == owned and thing.use in seen["have"]:
        return 1.0
    return float(thing.key != "mat" and bool(place) and indoors(sit, place) == owned)  # one mat does not cover a floor


def _things(sit, side="", use=""):
    """The things of a side, or for one use, that she could have here."""
    return [thing for thing in goods.THINGS if (not side or thing.side == side) and (not use or thing.use == use)
            and (has(sit, thing) or _open(sit, thing, True) and not given_up(sit, thing.key))]


def _best(sit, things):
    """How well one use is served, against the best thing for it she could have."""
    top = max(thing.level for thing in things)
    return max(has(sit, thing) * BEHIND ** (top - thing.level) for thing in things)


# The score ------------------------------------------------------------------------------------------------------


def parts(sit):
    """Everything the five sides count, for what she knows now."""
    state, me = notes(sit), sit.me
    reach, did = _within_reach(sit), state.get("did") or []
    out = []
    add = lambda side, name, weight, value: out.append(Part(side, name, weight, _clip(value)))  # noqa: E731
    # Living
    diet = [DIET.get(word, 1.0) for word in prerequisites.fields(me, "diet").values()]
    level = lambda need: sit.levels.get(need, 100) / 100.0  # noqa: E731
    add("living", "food", 3, RESERVE.get(me.get("calorie_reserve"), 1.0) * min(1.0, level("hunger") / 0.4))
    add("living", "varied diet", 1, sum(diet) / len(diet) if diet else 1.0)
    add("living", "stored food", 1, 1.0 if meal(sit) else 0.7 if sit.carrying(sit.kit.is_food) else 0.0)
    add("living", "drink", 2, level("thirst") / 0.55)
    add("living", "clean water", 1, clean_water(sit) * (BEHIND if _open(sit, WELL, True) and not given_up(sit, WELL.key) and not water_at_home(sit) else 1))
    add("living", "health", 2, level("health"))
    if care.TEACHES in study.known(sit) and not given_up(sit, "bandages"):
        add("living", "bandages", 1, 1 - care.short(sit) / care.KEPT)
    if gear.sheet_of(sit) is not None:
        add("living", "clean", 1, level("hygiene") / 0.5)
        add("living", "dressed for the weather", 1, 1.0 if prerequisites.flag(me["dress"].get("suits")) else 0.5)
    rest = me.get("mood_rest")
    add("living", "mood", 1, (rest - 30) / 35.0 if prerequisites.number(rest) else 1.0)
    # Home
    owned = house(sit)
    share = (state["buildings"][owned]["share"] if owned else 0.0)
    top = max((LEVELS[name] for name, needs in BUILDINGS if reach.issuperset(needs)), default=1)
    add("home", "house", 3, share * BEHIND ** max(0, top - LEVELS.get(owned, top)))
    have = set((state.get("room") or {}).get("have") or []) if (state.get("room") or {}).get("in") == owned and owned else set()
    comforts = {"clean", "sound"} | {thing.use for thing in _things(sit, "home") if thing.place == "room" and _counts(sit, thing)}
    add("home", "comfort", 3, len(comforts & have) / len(comforts))
    if owned and not given_up(sit, "door"):
        add("home", "safe door", 1, homestead.safe(state["buildings"][owned]))
    if owned and not given_up(sit, "repair"):
        add("home", "tight walls", 1, 1 - state.get("open", 0) / sum(line.count("#") for line in blueprints.BLUEPRINTS[owned]["grid"]))
    add("home", "fire", 1, has(sit, goods.BY_KEY["campfire"]))
    # Craft
    add("craft", "research bench", 1, study.bench_near_home(sit))
    add("craft", "cooking", 1, any("roasted" in name or "cooked" in name for name in sit.box.get("made") or ()))
    for work, keys in WORKS:
        if any(key in did for key in keys) or any(thing.key in keys for thing in _things(sit)):
            add("craft", work, 1, any(key in did for key in keys))
    for use in dict.fromkeys(thing.use for thing in goods.THINGS if thing.side == "craft" and thing.makes):
        if things := _things(sit, "craft", use):
            add("craft", use, 1, _best(sit, things))
    skill = prerequisites.fields(me, "log_wall_skill")
    if skill.get("need"):
        add("craft", "crafting skill", 1, skill.get("have", 0) / skill["need"])
    # Equipment
    for use in dict.fromkeys(thing.use for thing in goods.THINGS if thing.side == "equipment" and not _weighed(sit, thing)):
        if things := _things(sit, "equipment", use):
            add("equipment", use, 1, _best(sit, things))
    if plan := gear.look(sit):
        for name, weight in (("clothes", 2), ("armor", 1), ("carry", 1)):
            add("equipment", name, weight, plan.shares[name])
    # Achievements
    known, able = len(study.known(sit)), sum(map(bool, _promises(sit).values()))  # a chapter that opens her nothing is no lack
    add("achievements", "chapters", 3, known / max(1, known + able))
    add("achievements", "firsts", 1, (bool(owned) + min(1.0, state.get("played", 0) / YEAR)) / 2)
    return out


def _side(rows):
    """A side's score: the weighted geometric mean of what it counts."""
    weight = sum(row.weight for row in rows)
    return 100.0 * math.exp(sum(row.weight * math.log(max(FLOOR, row.value)) for row in rows) / weight) if weight else 100.0


def score(sit):
    """({side: 0 to 100}, the whole score)."""
    rows = parts(sit)
    sides = {side: _side([row for row in rows if row.side == side]) for side in SIDES}
    lived = notes(sit).get("living") or []
    if (seconds := sum(row[1] for row in lived)) > 0:
        sides["living"] = sum(row[2] for row in lived) / seconds
    return sides, math.prod(max(value, 100 * FLOOR) for value in sides.values()) ** (1.0 / len(sides))


def hungry(sit):
    """True once it is time to see to a meal, while there is still time to cook it."""
    return sit.levels.get("hunger", 100) < HUNGRY and not meal(sit)


def meal(sit):
    """True while she carries food that is ready to eat."""
    return sit.carrying(lambda name: sit.kit.is_food(name) and scripts.is_ready(name))


def clean_water(sit):
    """True when she knows clean water near home that she can drink, or has a mug to boil other water in."""
    return bool(goods.usable(sit, MUG)) or water_at_home(sit, scripts.KNOWN_WATER, drinks=True)


def water_at_home(sit, near=NEAR_HOME, drinks=False):
    """True when she knows clean water so near her home. With drinks a well whose water she can't reach doesn't count."""
    home = scripts.base(sit) or scripts.position(sit.me)
    return any(scripts.away(home, (spot.get("x"), spot.get("y"), spot.get("z"))) <= near and not (drinks and scripts.out_of_reach(sit, spot))
               for spot in (sit.box.get("places") or {}).get("clean water") or [])


# The next job ---------------------------------------------------------------------------------------------------


def next_building(sit):
    """The building to work on: the best her chapters allow while she lacks it, or her own with pieces missing. "" for neither."""
    learned, owned = study.known(sit), house(sit)
    sites = notes(sit).get("buildings") or {}
    best = max((name for name, needs in BUILDINGS if learned.issuperset(needs)), key=LEVELS.get, default="")
    if best and LEVELS[best] > LEVELS.get(owned, 0):
        return best
    return owned if owned and sites[owned]["share"] < 0.999 else ""


def _opens(sit, chapter):
    """What a chapter would open to her: {side: gain}. What takes much work counts for less."""
    out = {}
    gain = lambda side, weight, effort: out.update({side: out.get(side, 0) + weight / (1 + effort / 10.0)})  # noqa: E731
    learned = study.known(sit)
    for name, needs in BUILDINGS:
        if chapter in needs and not learned.issuperset(needs):
            gain("home", 3, HOUSE_EFFORT)
    did, works = notes(sit).get("did") or [], maker.works(sit)
    for thing in goods.THINGS:
        if thing.makes:
            if not works.could(thing.makes) and works.ways.could(thing.makes, works.known, works.era, chapter) and not has(sit, thing):
                gain(thing.side, 1, FAR)
            continue
        if thing.chapter != chapter or has(sit, thing):
            continue
        if thing.side != "craft" and _counts(sit, thing) and not _weighed(sit, thing):
            gain(thing.side, 1, goods.effort(thing))
        if any(thing.key in keys and not any(key in did for key in keys) for _, keys in WORKS):
            gain("craft", 1, goods.effort(thing))
    if better := gear.promise(sit, chapter):
        gain("equipment", GEAR_GAIN * better, GEAR_EFFORT)
    if chapter == care.TEACHES:
        gain("living", 1, AID_EFFORT)
    return out


def _promises(sit):
    """{chapter she could begin: what it would open to her}. The road to the last era is learned on the way, whatever else it opens."""
    if getattr(sit, "promises", None) is None:
        sit.promises = {chapter: _opens(sit, chapter) for chapter in study.chapters(sit)[0]}
    return sit.promises


def wells(sit, learn=lambda chapters: []):
    """The jobs that lead to a clean well at her home: the chapters it takes, then the digging. [] when she has one, or can get none."""
    if water_at_home(sit) or given_up(sit, WELL.key):
        return []
    known = study.known(sit)
    lacks = [chapter for chapter in (goods.SPADE.chapter, WELL.chapter) if chapter not in known]
    return learn(lacks) if lacks else [Job(WELL.key, "living", _effort(sit, WELL))] if scripts.base(sit) else []


def jobs(sit):
    """What would make her life better, most useful first: the weakest side leads, and in it the least work."""
    if study.scholar(sit) is None:
        return []
    state, learned = notes(sit), study.known(sit)
    did, owned = state.get("did") or [], house(sit)
    found = {side: [] for side in SIDES}
    add = lambda name, side, effort=0.0, upkeep=False: found[side].append(Job(name, side, effort, upkeep))  # noqa: E731
    for thing in goods.THINGS:
        if _weighed(sit, thing) or not _open(sit, thing) or has(sit, thing) or thing.place == "room" and not owned:
            continue
        rivals = [other for other in goods.THINGS if other.use == thing.use and other.side == thing.side and other.level > thing.level]
        easy = max(5, AS_EASY * _effort(sit, thing))
        if thing is WELL and not scripts.base(sit):
            continue  # it is dug where she lives
        if any(has(sit, other) or _open(sit, other) and not given_up(sit, other.key) and _effort(sit, other) <= easy for other in rivals):
            continue  # she has a better one, or can make it as easily
        if thing is MUG and clean_water(sit) or thing.key in did and not _counts(sit, thing):
            continue
        add(thing.key, thing.side if _counts(sit, thing) else "craft", _effort(sit, thing), thing.key in did)
    wear = gear.look(sit)
    if wear and wear.next:
        add("wear:" + wear.next, "equipment", wear.price)
    if wear and gear.torn(wear):
        add("mend", "equipment", 2, True)
    if building := next_building(sit):
        add("house", "home", HOUSE_EFFORT, building == owned)
    if owned and 0 < homestead.safe(state["buildings"][owned]) < 1:
        add("door", "home", DOOR_EFFORT)
    if owned and (state.get("worn") or state.get("open")):
        add("repair", "home", 2 if state.get("worn") else TIGHT_EFFORT, True)
    if owned and homestead.spare(sit):
        add("store", "home", 1, True)
    seen = state.get("room") or {}
    if owned and (seen.get("in") != owned or state["played"] - seen["at"] > SEASON):
        add("visit", "home", 0, True)
    if not meal(sit):
        add("larder", "living", 5, True)
    lack = greens.lacks(sit)
    if lack == greens.LOW:
        add("greens", "living", 4, True)
    if care.due(sit) and (price := care.cost(sit)) is not None and price <= care.worth(sit):
        add("bandages", "living", price, True)
    if not study.bench_near_home(sit):
        add("bench", "craft", 6.4, True)
    able, _ = study.chapters(sit)
    begun = study.writing(sit) if study.writing(sit) in able else ""
    rank = lambda chapter: ORDER.index(chapter) if chapter in ORDER else len(ORDER) + able.index(chapter)  # noqa: E731
    opens = _promises(sit)
    sides, _ = score(sit)
    out = [Job("settle", "home", 0, True)] if settling.due(sit) else []  # whatever she builds stands where she settles
    out += [Job("dress", "equipment", 0, True)] if wear and gear.due(sit, wear) else []
    out += [Job(name, "achievements", 0, True) for name, due in (("read", study.readable(sit)), ("shelve", study.finished(sit)), ("book", study.book_due(sit))) if due]
    learn = lambda chapters: [Job("chapter:" + (begun or chapter), "living", 40) for chapter in chapters if chapter in able]  # noqa: E731
    out += [Job(name, "living", 0, True) for name, due in (("herbs", care.wanted(sit)), ("antidote", care.remedy(sit)), ("greens", lack == greens.DEPLETED)) if due]
    # Raw water can kill, and what she has drunk lasts her an hour: a well at her door comes before all else, and a mug to boil water in
    # where there is none to be had.
    out += wells(sit, learn) or ([] if clean_water(sit) else learn((MUG.chapter,)))
    out += learn((care.MEDICINE,)) if care.sick(sit) and not care.remedy(sit) else []
    lacks = ("wear:" + wear.next if wear and wear.pressing else "pack basket", "bandages")  # all else is carried in the bag, and a loincloth is no dress
    first = [job for side in ("equipment", "living") for job in found[side] if job.name in lacks]
    out += [job for job in first if job.effort <= QUICK] + learn(SURVIVAL) + first + learn(ARMOR)
    for side in sorted(SIDES, key=lambda side: sides[side]):
        out += sorted(found[side], key=lambda job: job.effort)
        wanted = [chapter for chapter in able if opens[chapter] and side == "achievements" or opens[chapter].get(side)]
        out += [Job("chapter:" + (begun or chapter), side, 40) for chapter in sorted(wanted, key=lambda chapter: (-opens[chapter].get(side, 0), rank(chapter)))]
    # What opens her nothing comes last, and of that the road to the later eras first.
    idle = sorted((chapter for chapter in able if not opens[chapter]), key=lambda chapter: (chapter not in study.ROAD, rank(chapter)))
    out += [Job("chapter:" + (begun or chapter), "achievements", 40) for chapter in idle]
    listed = {}
    for job in out:
        if not given_up(sit, job.name):
            listed.setdefault(job.name, job)
    return list(listed.values())


# A new era ------------------------------------------------------------------------------------------------------


def ready(sit, left=None):
    """(True, why now) when she may begin the chapter that opens the next era, else (False, what it waits for).

    She goes on once nothing here would still make her life much better: she has learned all that opens her something, and has made all of it
    or is so well off that what is left are small things."""
    left = jobs(sit) if left is None else left
    sides, whole = score(sit)
    idle = {"chapter:" + chapter for chapter, opened in _promises(sit).items() if not opened}
    left, well_off = [job for job in left if job.name not in idle], whole >= READY and min(sides.values()) >= WEAK
    chapters = sum(job.name.startswith("chapter:") for job in left)
    others = sum(not job.upkeep for job in left) - chapters
    if chapters or others and not well_off:
        what = [f"{chapters} chapter{'s' if chapters > 1 else ''} to learn"] if chapters else []
        what += [f"{others} thing{'s' if others > 1 else ''} to make"] if others else []
        return False, f"there is still {' and '.join(what)} here"
    low = [side for side in ("living", "home") if sides[side] < SOUND]
    if low:
        return False, f"{low[0].capitalize()} is only {sides[low[0]]:.0f}, and has to be {SOUND}"
    if left and not well_off:  # with nothing left to do about it a weak side holds nothing back
        return False, f"{describe(left[0].name)} comes first"
    if RESERVE.get(sit.me.get("calorie_reserve"), 1.0) < 1 or needs.health_level(sit.me, rested=True) < 70:  # some poisons she can only cure in a later era
        return False, "I have to be fed and well first"
    if not study.bench_near_home(sit):
        return False, "the book needs a bench near home"
    return True, "I am well off, and only small things are left to do here" if others else "I have learned and made all I can here"


def advancing(sit):
    """The chapter of a new era she is working on, or ""."""
    subject = notes(sit).get("advancing") or ""
    if not subject or subject not in study.chapters(sit)[1]:
        return ""
    sides, _ = score(sit)
    return subject if min(sides["living"], sides["home"]) >= WEAK else ""


def next_era(sit, left):
    """The chapter to begin or go on with that opens a new era, or "" while it should wait."""
    if subject := advancing(sit):
        return subject
    subjects = [subject for subject in study.chapters(sit)[1] if not given_up(sit, "advance:" + subject)]
    if not subjects or not ready(sit, left)[0]:
        return ""
    return min(subjects, key=lambda subject: ORDER.index(subject) if subject in ORDER else len(ORDER))


def hold_back(sit, plan):
    """(plan, "") for the director's plan, or ([], why not) when it would begin a chapter of a new era before its time."""
    for item in plan:
        if item.get("do") == "screen" and item.get("act") == "assign" and item.get("value") in study.chapters(sit)[1] and not advancing(sit):
            may, why = ready(sit)
            if not may:
                return [], f"{item['value'].replace('_', ' ').capitalize()} would take the whole land into a new era, and it is too soon: {why}."
    return plan, ""


# In words -------------------------------------------------------------------------------------------------------

WORDS = {"settle": "walk to a good place to live", "sandals": "make sandals", "well": "dig a well by the house", "door": "fit a bar and a lock to the door", "repair": "mend the house", "store": "put what she has to spare into the chest", "house": "build and mend the house", "visit": "see how the house is", "larder": "put cooked food by", "bench": "build a research bench",
         "read": "read what the book on the bench can teach her", "shelve": "put the finished book back on the bench", "book": "open the old book again, so it is not forgotten", "dress": "change clothes", "linger": "stay by the bench while she writes", "mend": "mend torn clothes",
         "bandages": "make bandages to carry", "herbs": "take a healing herb along", "antidote": "cure herself of poison", "greens": "eat something green against scurvy"}


def describe(job):
    """A job in a few words."""
    if not job:  # a step of care between two jobs
        return "look after herself"
    kind, _, subject = job.partition(":")
    if kind == "chapter":
        return f"learn {subject.replace('_', ' ')}"
    if kind == "advance":
        return f"open a new era with {subject.replace('_', ' ')}"
    if kind == "wear":
        return f"make {gear.called(subject)} to wear"
    return WORDS.get(job) or f"make a{'n' if job[0] in 'aeiou' else ''} {job}"


def _outlook(sit):
    """(the sides, the whole score, the weakest side, the job in hand, what a new era waits for)."""
    sides, whole = score(sit)
    left = jobs(sit)
    job = goods.memo(sit).get("now") or (left[0].name if left else "")
    era = ""
    if study.chapters(sit)[1]:
        may, why = ready(sit, left)
        era = f"{'yes' if may else 'not yet'}, {why}"
    return sides, whole, min(SIDES, key=lambda side: sides[side]), describe(job) if job else "", era


def line(sit):
    """What the director reads: the score, the weakest side, the job, and what the next era waits for."""
    if study.scholar(sit) is None:
        return ""
    sides, whole, weakest, job, era = _outlook(sit)
    text = f"PROSPERITY {whole:.0f} of 100 ({', '.join(f'{side} {sides[side]:.0f}' for side in SIDES)}). Weakest: {weakest}."
    return text + (f" Job: {job}." if job else "") + (f" A new era: {era}." if era else "")


def saying(sit):
    """The same for her quick replies, without the numbers."""
    if study.scholar(sit) is None:
        return ""
    _, _, weakest, job, era = _outlook(sit)
    return " ".join(([f"Your work now: {job}. What you lack most: {weakest}."] if job else []) + ([f"Is it time for a new era here: {era}."] if era else []))
