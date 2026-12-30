"""Need-driven routines and standing work orders, so the language model only directs.

Every turn the autopilot asks `Routines.choose` first. Each routine advertises how much it restores of one
need (the Sims "advertisement"); its score is that share times the need's urgency (needs.py). A standing work
order from the director (repeat a skill, keep building a blueprint, keep working leather, explore) scores a
flat WORK_DRIVE, so a need only interrupts work once it is pressing, and a critical need always does. When
nothing applies, or something new needs judgement (speech, danger, a failing routine, the director's turn),
the autopilot asks the model instead.

Routines only produce the same plan steps the model would write, with list numbers for targets, so they go
through the same parsing, expansion and execution as the model's plans: the same verbs and clicks a player has.
"""

import copy
import json
import re
import time
import traceback
import zlib

import beasts
import blueprints
import care
import deep_mine
import gear
import goods
import homestead
import leatherwork
import lorry
import needs
import prerequisites
import progress
import prosperity
import scripts
import shut_in
import sickbed
import trees
import water as water_steps
from memory import campfire, fire_seconds

IDLE_DOS = ("intent", "swap_hand", "face")  # plan steps that only get her ready: a plan of nothing else brings nothing about
HOLD = 120  # seconds her own work waits when the director stops it for somebody who talks to her
REVIEWS_APART = 5  # how much rarer the model reviews her while her scripts lead
SPOKEN = ("say", "emote", "ooc")  # all that such a review may do itself
WORK_DRIVE = 0.25  # what a standing order is worth against a need's urgency
MIN_NEED = 0.08  # needs pulling less than this are left alone even when idle
STICKY = 0.05  # bonus that keeps the last routine going rather than flip-flopping
MAX_TIMES = 40  # most repeats a director may order at once
SCRIPT_BUDGET = 30  # steps a script order may take before the director reviews it
FAIL_LIMIT = 2  # failed runs in a row before a routine is dropped and the director asked
NEED_REST = 60  # seconds a need's routine is left alone when it fails like that again right after the director's turn
BLOCKED = "move ok (blocked)"  # what a turn says whose one step was a step against something: it came to nothing
# Walks that the game ends for her sake (click_route.dm danger_reason) or that her own body did not begin: the way itself is open.
STOPPED_SHORT = re.compile(r"(?:go|travel) failed \((?:cannot_move|you cannot move|you are hurt|[^)]* is close)\b")
STUCK_LIMIT = 6  # turns in a row that came to nothing at all before the job in hand is given up (progress.py)
CIRCLES, CIRCLED = 4, 40  # times she comes back to the very same state within so many turns before what led her round is left alone
STILL, STILLED = 8, 4  # turns in a row that the same thing may change nothing at all before it is left alone, and how often that rest doubles
LOG_KEEP = 8
WORK_DOS = ("build_next", "leather_next", "explore", "boil_water", "journey")
SELF_SKILLS = ("twist_twine", "eat", "treat", "dig_down")
DIRS = ("north", "south", "east", "west")
MILESTONES = ("flint", "campfire", "basic_toolmaking", "pickaxe")
SURVIVAL_NEEDS = ("safety", "health", "thirst", "hunger", "warmth", "energy")
STARVING = 12  # level below which she no longer waits for her food to cook: raw meat makes her ill
HUNGRY = 50  # level below which a need is seen to without asking: she looks for food and makes the fire to cook it
RESTING, RESTED, WEARY = 60, 3, 600  # seconds of rest that must give her so much stamina back, and how long she does without one after a rest that did not
STALL_LIMIT = 3  # attempts without a new milestone checkpoint or effective emergency response
RETRY_COOLDOWN = 6  # observed turns before trying a stalled routine again


class Choice:
    def __init__(self, name, plan, score, need="", note=""):
        self.name, self.plan, self.score, self.need, self.note = name, plan, score, need, note
        self.emergency = False

    def answer(self, note=""):
        """The routine as a model-style reply, so it runs through the ordinary plan pipeline."""
        return json.dumps({"plan": self.plan, "note": note, "why": f"routine: {self.name}"})

    def __repr__(self):
        return f"Choice({self.name!r}, {self.plan!r}, {self.score:.2f})"


def _distance(row):
    try:
        return max(abs(int(row.get("dx"))), abs(int(row.get("dy"))))
    except (TypeError, ValueError):
        return 99


def numbered(plan, refs):
    """Plan steps as the model writes them, with list numbers for targets (0 is herself), or None when a target is not listed."""
    out = []
    for item in plan:
        item = dict(item)
        if "skill" in item:
            item["do"] = item.pop("skill")  # the model writes skills as {"do": skill, "target": n}
        target = item.get("target")
        if target is not None and not isinstance(target, int):
            if refs and target == refs[0]:
                item["target"] = 0
            elif target in refs:
                item["target"] = refs.index(target)
            else:
                return None
        out.append(item)
    return out


WALKS = ("go", "explore", "travel", "walk_to", "move", "build_next")  # steps that take her somewhere, as each skill does
LYING = ("intent", "swap_hand", "drop", "equip", "wait", "resist")  # all that somebody on the ground can do, besides holding a hand on their own wound
RISES, RISEN = 5, 3  # seconds between her tries to get up, twice as many after each vain one, and how often that doubles
BEAST_GROUND = 5  # tiles round a strong predator she keeps out of: it goes for whoever comes within 3
ALOFT = ("cure", "treat", "drink", "eat", "relieve")  # needs she can see to up in a tree, with what she has on her


def _offset(row):
    return tuple(row[axis] if type(row.get(axis)) is int else 99 for axis in ("dx", "dy"))


class Situation:
    """What one turn's routines may look at."""

    def __init__(self, observation, refs, kit, ignored=(), explore_dir="north", box=None, social_age=None, threatened=False):
        self.observation, self.refs, self.kit = observation, refs, kit
        self.me = observation.get("self", {}) or {}
        self.ignored, self.explore_dir, self.box = ignored, explore_dir, {} if box is None else box
        self.last = ""  # the routine that ran last turn
        self.unreached = frozenset()  # remembered water she failed to walk to
        self.water_place = None  # the remembered water plan_drink heads for
        self.kept_off = ""  # the strong beast that a job of hers lies beside (progress.py)
        self.levels = needs.read(self.me, social_age, threatened)
        if water_steps.in_vain(self.box):
            self.me["boils_in_vain"] = True
        # Floodwater where she stands (the observation's here.flood_band, 1 ankle to 4 over her head) is a danger too.
        band = flood_band(observation.get("here"))
        if isinstance((observation.get("here") or {}).get("swimming"), dict):
            band = 4  # out of her depth in a lake, a river or the sea
        if band >= FLOOD_LEAVE and "safety" in self.levels:
            self.levels["safety"] = min(self.levels["safety"], FLOOD_SAFETY.get(band, 0.0))
        if on_roof(observation) and "safety" in self.levels:
            self.levels["safety"] = min(self.levels["safety"], ROOF_SAFETY)
        if self.box and homestead.staying(self):
            self.levels["safety"] = min(self.levels.get("safety", 100.0), HIDING_SAFETY)
        if getattr(kit, "loose_limb", None) and kit.loose_limb(self.me):
            self.levels["health"] = min(self.levels.get("health", 100.0), BROKEN_HEALTH)

    def rows(self):
        """What she can turn to: nothing that lies beside a predator she keeps away from, in sight or lately seen there."""
        rows = [row for row in self.kit.target_rows(self.observation).values()
                if row.get("ref") not in self.ignored and row.get("ref") in self.refs]
        strong = [_offset(row) for row in self.observation.get("nearby") or [] if isinstance(row, dict) and self.kit.dreads(self.observation, row)]
        rows = [row for row in rows if not any(max(abs(at[0] - x), abs(at[1] - y)) <= BEAST_GROUND for at in [_offset(row)] for x, y in strong)]
        return [row for row in rows if not beasts.lies_by(self.box, self.observation, row, BEAST_GROUND)] if self.box.get("beasts") else rows

    def nearest(self, test):
        rows = [row for row in self.rows() if test(row)]
        return min(rows, key=_distance) if rows else None

    def carrying(self, test):
        return self.kit.has(self.me, test)


# Need routines: (name, need, share of the need it restores, plan function). A plan function returns plan
# steps (targets as refs or 0) or None when the routine cannot run here.

ROOF_SAFETY = 30.0  # stranded on a rooftop: nothing else can be reached from there
BROKEN_HEALTH = 20.0  # a bone that nothing holds still: that arm drops things, that leg limps, and it never heals so
HIDING_SAFETY = 45.0  # indoors with a beast about, or too weak to meet one: only what cannot wait comes first
FLOOD_LEAVE = 3  # waist-deep: slow, and one step from swimming
FLOOD_SAFETY = {3: 25.0, 4: 0.0}  # safety level while standing in that much floodwater


def flood_band(row):
    try:
        return int((row or {}).get("flood_band") or 0)
    except (TypeError, ValueError, AttributeError):
        return 0


def plan_swim_out(sit):
    return [{"do": "swim_out"}] if isinstance((sit.observation.get("here") or {}).get("swimming"), dict) else None


def on_roof(observation):
    return prerequisites.flag((observation.get("here") or {}).get("on_roof")) is True


def plan_climb_down(sit):
    """Off a rooftop, which only Climb Down leaves."""
    return [{"do": "verb", "name": "Climb Down"}] if on_roof(sit.observation) else None


def plan_leave_flood(sit):
    """Wade out of deep floodwater: explore toward the open side with the shallowest water, ties going her way."""
    here = flood_band(sit.observation.get("here"))
    if here < FLOOD_LEAVE:
        return None
    sides = sit.observation.get("surroundings") or {}
    best = None
    for direction in (sit.explore_dir,) + tuple(d for d in DIRS if d != sit.explore_dir):
        side = sides.get(direction)
        if not isinstance(side, dict) or side.get("blocked"):
            continue
        band = flood_band(side)
        if best is None or band < best[0]:
            best = (band, direction)
    if best is None:
        return None
    return [{"do": "explore", "dir": best[1]}]


def plan_relieve(sit):
    bladder, bowels = sit.me.get("bladder") or 0, sit.me.get("bowels") or 0
    if isinstance(bowels, (int, float)) and bowels >= 250:
        return homestead.aside(sit) or [{"do": "verb", "name": "poop"}]
    if isinstance(bladder, (int, float)) and bladder >= 100:
        return homestead.off_the_cups(sit) or [{"do": "verb", "name": "pee"}]
    return None


CLEAN_NEAR = 60  # tiles: water that needs no boiling is worth that walk
TO_DIG = 90  # with less water than this she boils a mug first where she can: digging a well costs her about fifty


def own_well(sit):
    """(True, the next step) while a clean well can still be had at her door. No step while she has to learn for it first, which is work."""
    if scripts.base(sit) is None or prosperity.water_at_home(sit) or prosperity.given_up(sit, prosperity.WELL.key):
        return False, None
    if not prosperity._open(sit, prosperity.WELL):
        return prosperity._open(sit, prosperity.WELL, True), None
    step = homestead.well(sit)
    if step is None:
        prosperity.give_up(sit, prosperity.WELL.key)
    return isinstance(step, list), step


def _has_stone(sit):
    """True when she has the stone that boiling takes. Finding one is what takes longest."""
    stone = lambda name: water_steps.STONE in str(name).lower()  # noqa: E731
    return bool(sit.carrying(stone) or sit.nearest(lambda row: row.get("item") and stone(row.get("name"))))


def plan_drink(sit):
    step = sit.kit.thirst_plan(sit.observation, sit.explore_dir, sit.ignored, threshold=float("inf"))
    clean = scripts.known_water(sit, ("clean water",))
    drink = next((row for row in sit.rows() if row.get("ref") == step.get("target")), {}) if step and step.get("skill") == "drink" else {}
    boiling, dying, immune = water_steps.soon(sit.observation), water_steps.dying(sit.me), water_steps.immune(sit.me)
    # Clean water in view that her hands don't reach, and a mug to draw it with: she empties, fills and drinks here, and walks to no other well.
    here = water_steps.mug(sit.observation) and any(not water_steps.is_unclean(row) and row.get("ref") not in sit.ignored for row in water_steps.sources(sit.observation))
    well = sit.nearest(homestead.is_well)
    if well and _distance(well) <= 2 and not dying and (sweep := homestead.keep_clean(sit, scripts.place(scripts.position(sit.me), well))) != scripts.DONE:
        return sweep  # dung beside it would foul what she draws
    if (not drink or water_steps.is_unclean(drink) and not immune) and not boiling and not here:
        if clean and scripts.away(scripts.position(sit.me), clean) <= CLEAN_NEAR and not (drink and water_steps.parched(sit.me)):
            return scripts.to_water(sit, ("clean water",))  # nothing to boil there
        low = prerequisites.number(sit.me.get("water")) and sit.me["water"] < TO_DIG
        boils = water_steps.can_boil(sit.observation) and _has_stone(sit)
        if (not dying and not (low and boils) or homestead.nearly(sit) and not water_steps.parched(sit.me)) and (well := own_well(sit))[0]:
            return well[1]  # what she has drunk lasts for an hour: long enough to dig one instead of boiling mug by mug
    if step and (step.get("do") == "explore" or step.get("do") == "boil_water" and dying and not boiling and not here):
        if water_steps.better_dry(sit.observation) and scripts.known_water(sit):
            return scripts.to_water(sit, ("clean water",))  # when she knows none she knows at least where to go once she has to
        if dying or not water_steps.can_boil(sit.observation):
            if there := scripts.to_water(sit):
                return there  # back to water she has seen, not on into the unknown
        else:
            step = {"do": "boil_water"}  # the mug comes first: at the water she would only leave again to look for a log
    if step and step.get("skill") == "break_ice":
        return scripts.open_ice(sit)  # with an axe, which she makes first if she has none
    if step and step.get("do") == "boil_water":
        plan = scripts.water(sit)  # boiling, or fetching the mug, fire, stone or stick it still lacks
        return None if plan == scripts.DONE else plan
    return [step] if step else None


def plan_eat(sit):
    kit = sit.kit
    hunger = sit.levels.get("hunger", 100)
    if sit.carrying(lambda n: kit.is_food(n) and scripts.is_ready(n)):
        if wash := gear.clean_hands(sit) if hunger >= STARVING else None:
            return wash
        if prerequisites.flag(sit.me.get("dirty_hands")) and hunger >= needs.EMPTY_STOMACH - 1:
            return None  # no water near to wash them in, and she is well fed: the meal can wait until there is
        return [{"skill": "eat", "target": 0}]
    reserve = sit.me.get("calorie_reserve")  # an empty stomach harms nobody while the body has something stored; raw meat makes her very ill
    if (reserve == "starving" if reserve else hunger < STARVING) and sit.carrying(kit.is_food):
        return [{"skill": "eat", "target": 0}]  # raw food beats none
    return None


def plan_cook(sit):
    kit = sit.kit
    fire = sit.nearest(lambda row: scripts.is_fire(sit, row))
    if prosperity.meal(sit) or sit.carrying(kit.is_food) and not fire and sit.levels.get("hunger", 100) >= HUNGRY:
        return scripts.cook(sit)  # no hurry: only what lies here ready is taken along
    step = progress.cooking(sit)
    return None if step == scripts.DONE else step


def plan_warm(sit):
    body = sit.me.get("bodytemperature")
    if not isinstance(body, (int, float)) or body >= needs.COMFORT_LOW:
        return None  # too hot is the director's problem: shade and clothes need judgement
    if (step := gear.dress(sit)) != scripts.DONE:  # warmer clothes she has go on first
        return step
    step = sit.kit.cold_plan(sit.observation, sit.ignored, threshold=float("inf"))
    if step:
        return [step]
    # No clothes, fire or logs to hand: make what a campfire needs (flint, spear, axe, logs) rather than freeze.
    plan = scripts.campfire(sit)
    return None if plan == scripts.DONE else plan


def plan_cure(sit):
    # Freeing a hand can take more steps than one plan holds; the autopilot's illness override then runs them all.
    steps, error = sit.kit.illness_plan(sit.me)
    return steps if steps and not error else None


def plan_sickbed(sit):
    return sickbed.plan(sit, plan_drink)


def plan_hunt(sit):
    if sit.levels.get("hunger", 100) >= HUNGRY or sit.levels.get("safety", 100) < 100:
        return None
    step = scripts.hunt(sit)
    return None if step == scripts.DONE else step


def plan_rest(sit):
    """Stamina comes back while she stands still. Illness can keep it from doing so, and then she goes on with her day instead of waiting for it."""
    now, stamina, rest = time.time(), sit.me.get("stamina"), sit.box.setdefault("rest", {})
    if sit.levels.get("energy", 100) >= 25 or sit.levels.get("safety", 100) < 100 or rest.get("vain", 0) > now:
        return None
    if prerequisites.number(stamina):
        gained = stamina - rest.get("from", 0)
        if now - rest.get("last", 0) > RESTING or gained <= -RESTED or gained >= RESTED:
            rest.update(since=now, **{"from": stamina})
        rest["last"] = now
        if now - rest["since"] >= RESTING:
            rest["vain"] = now + WEARY
            return None
    return [{"do": "wait", "ticks": 50}]


def plan_seek_shade(sit):
    body = sit.me.get("bodytemperature")
    if not isinstance(body, (int, float)) or body <= needs.COMFORT_HIGH:
        return None
    roofs = [row for row in sit.rows() if str(row.get("type", "")).startswith("/obj/roof") and row.get("supported")]
    offsets = {(row.get("dx"), row.get("dy")) for row in roofs}
    if (0, 0) in offsets:
        return None
    surroundings = sit.observation.get("surroundings") or {}
    for dx, dy in ((0, 1), (1, 0), (0, -1), (-1, 0)):
        direction = scripts.STEP_DIRS[dx, dy]
        side = surroundings.get(direction)
        if (dx, dy) in offsets and isinstance(side, dict) and not side.get("blocked") and not flood_band(side):
            return [{"do": "move", "dir": direction}]
    return None


def milestone_step(sit, goal):
    """Return the observed checkpoint and the next ordinary player step."""
    if goal == "pickaxe":
        return scripts.pickaxe_step(sit)
    if goal == "basic_toolmaking":
        research = prerequisites.fields(sit.me, "research")
        if prerequisites.flag(research.get("basic_tools_known")):
            return 100, scripts.DONE
        progress = research.get("basic_tools_studied")
        return progress if prerequisites.number(progress) else 0, prerequisites.basic_toolmaking(sit)
    sharpened = sit.carrying(lambda name: "sharpened flint" in name)
    raw = sit.carrying(scripts.is_raw_flint)
    if goal == "flint":
        # Searching for raw flint is available before the Stone Arms research gate.
        return (1, scripts.DONE) if raw or sharpened else (0, scripts.raw_flint(sit))
    if any(str(row.get("type", "")).startswith("/obj/structure/oven/fireplace")
           for row in sit.observation.get("nearby") or []):
        return 17, scripts.DONE
    logs = min(4, scripts.amount(sit.me, "wood log"))
    axe = sit.carrying(leatherwork.is_axe)
    spear = sit.carrying(lambda name: "sharpened stick" in name or "spear" in name)
    binding = sit.carrying(lambda name: any(word in name for word in sit.kit.binding_words))
    toolkit = 2 * int(sharpened) + int(raw)
    if spear:
        toolkit += 4 + (3 if binding else min(2, scripts.amount(sit.me, "grass cutting")))
    if axe:
        toolkit = 12
    checkpoint = toolkit + logs
    if logs >= 4:
        return checkpoint, [{"do": "craft", "recipe": "campfire", "material": "wood log"}]
    loose = sit.nearest(lambda row: row.get("item") and "wood log" in str(row.get("name", "")).lower()
                       and _distance(row) <= 4)
    if loose:
        return checkpoint, [{"do": "pick_up", "target": loose["ref"]}]
    plan = scripts.wood(sit, 4)
    return checkpoint, None if plan == scripts.DONE else plan


def need_evidence(sit, name, need):
    """Evidence of a need improving or of prerequisites advancing while its bar still falls."""
    level = sit.levels.get(need, 100)
    if name == "leave flood":
        return -flood_band(sit.observation.get("here")), ()
    if name == "seek shade":
        return level, (sit.me.get("x"), sit.me.get("y"))
    if name == "stock home firewood":
        return scripts.amount(sit.me, "wood log"), ()
    if name in ("warm up", "eat", "cook", "hunt", "drink", "tend traps"):
        items = sorted(json.dumps(item, sort_keys=True) for item in sit.me.get("items") or [])
        local = {row["ref"]: (row.get("lit"), row.get("trap"), row.get("fish")) for row in sit.rows()
                 if row.get("ref") and (row.get("mine") or scripts.is_fire(sit, row))}
        return level, (items, local)
    return level, ()


def plan_home_firewood(sit):
    """Stock one log for a low, currently observed home fire, using nearby renewable wood."""
    home = sit.box.get("home")
    x, y, z = (sit.me.get(axis) for axis in ("x", "y", "z"))
    if not sit.box.get("region") or not home or home.get("z") != z or type(x) is not int or type(y) is not int:
        return None
    if max(abs(home["x"] - x), abs(home["y"] - y)) > 3 or scripts.amount(sit.me, "wood log"):
        return None
    if not sit.carrying(leatherwork.is_axe):
        return None
    for row in sit.rows():
        if campfire(row) and (row.get("dx"), row.get("dy")) == (home["x"] - x, home["y"] - y):
            remaining = fire_seconds(row)
            if remaining is not None and remaining <= 120:
                tree = sit.nearest(lambda target: _distance(target) <= 1 and
                                   str(target.get("type", "")).startswith("/obj/structure/wild/tree") and
                                   sit.kit.skill_targets["chop"][0](target))
                if tree:
                    return [{"do": "chop", "target": tree["ref"]}]
    return None


NEED_ROUTINES = (
    ("swim out", "safety", 100, plan_swim_out),
    ("leave flood", "safety", 95, plan_leave_flood),
    ("climb down", "safety", 90, plan_climb_down),
    ("cure", "health", 90, plan_cure),
    ("treat", "health", 100, care.tend),
    ("sickbed", "health", 80, plan_sickbed),
    ("splint", "health", 55, care.splint),
    ("drink", "thirst", 70, plan_drink),
    ("warm up", "warmth", 70, plan_warm),
    ("eat", "hunger", 130, plan_eat),  # a moment's work, so an empty stomach is enough for it
    ("cook", "hunger", 45, plan_cook),
    ("hunt", "hunger", 30, plan_hunt),
    ("relieve", "relief", 85, plan_relieve),
    ("rest", "energy", 40, plan_rest),
    ("wash", "hygiene", 160, gear.wash),  # half a minute's work beside water, so it goes before a job once she or her clothes are filthy
    ("stay in", "safety", 10, care.rest),
)

# Needs no routine can meet safely by itself: the director gets a hint instead.
HINTS = {
    "hygiene": "hygiene is low: undress beside a clean well or a river, click the water with each garment in your hand and then "
               "with an empty hand, then dress; filth stops sleep and breeds fleas",
    "social": "you have been alone a long time: talk with someone nearby",
    "warmth": "you are too hot: get into shade or under a roof, drink, and take off heavy clothes",
}


def parse_order(raw):
    """A director's standing order from its reply: {"skill"|"do": ..., "times": n, "word": ...}, "none", or None."""
    if isinstance(raw, str):
        text = raw.strip().lower()
        if text in ("none", "stop"):
            return "none"
        raw = {"do": text} if text in WORK_DOS else {"script": text} if scripts.name_of(text) else {"skill": text}
    if not isinstance(raw, dict):
        return None
    script = scripts.name_of(raw.get("script"))
    if raw.get("script") is not None:
        if not script:
            return None
        order = {"script": script, "times": SCRIPT_BUDGET}
        if script == "wood":
            try:
                order["logs"] = max(1, min(40, int(raw.get("logs", raw.get("amount", 4)))))
            except (TypeError, ValueError):
                order["logs"] = 4
        return order
    try:
        times = int(raw.get("times", 5))
    except (TypeError, ValueError):
        times = 5
    times = max(1, min(MAX_TIMES, times))
    skill = str(raw.get("skill", "")).strip().lower()
    action = str(raw.get("do", "")).strip().lower()
    if action in ("none", "stop"):
        return "none"
    order = {"times": times}
    if skill:
        order["skill"] = skill
        word = str(raw.get("word") or raw.get("on") or "").strip().lower()
        if word:
            order["word"] = word[:32]
    elif action in WORK_DOS:
        order["do"] = action
        if action == "explore":
            order["dir"] = str(raw.get("dir", "")).strip().lower() if str(raw.get("dir", "")).strip().lower() in DIRS else ""
        if action == "leather_next":
            order["make"] = str(raw.get("make", "")).strip().lower()[:24]
        if action == "journey":
            order["to"] = str(raw.get("to") or "").strip().lower()[:40]
            order["times"] = MAX_TIMES  # a land is wide; the walk ends by itself at its edge
            if not order["to"]:
                return None
    else:
        return None
    return order


FAR_PROJECT = 40  # tiles: a building plan farther than this is from another life or land


def _far_project(project, me):
    try:
        if project.get("z") is not None and me.get("z") is not None and int(project["z"]) != int(me["z"]):
            return True
        return max(abs(int(project["x"]) - int(me["x"])), abs(int(project["y"]) - int(me["y"]))) > FAR_PROJECT
    except (KeyError, TypeError, ValueError):
        return False


def describe_order(order):
    if not order:
        return "none"
    what = ("make " + order["script"]) if order.get("script") else order.get("skill") or order.get("do")
    extra = f" on {order['word']}" if order.get("word") else f" {order['dir']}" if order.get("dir") else f" to {order['to']}" if order.get("to") else ""
    left = order.get("times")
    return f"{what}{extra}" + (f" ({left} more)" if left else "")


def _deeds(plan):
    """What a plan does, whatever it does it to, or "" when it passes the time."""
    steps = [step for part in plan or [] for step in [part, *(part.get("steps") or [])] if isinstance(step, dict)]
    return "" if any(step.get("do") == "wait" for step in steps) else json.dumps([[step.get(word) for word in ("do", "skill", "why", "item", "recipe")] for step in steps])


def _key(choice):
    """The name a routine's failures are counted under: all work counts as one."""
    return "work" if choice.need == "work" else choice.name


TALKING, IDLE = "someone is talking", "nothing to do by routine"  # two of the reasons to ask the model


def is_person(row):
    return bool(row.get("mob")) and str(row.get("type", "")).startswith("/mob/living/human")


def attacked(sit, alarm):
    """Whether it is a person who attacks her: what to do about people is the model's to say, animals are met by reflex."""
    name = alarm.removeprefix("DANGER: ").split(" is attacking", 1)[0].lower() if alarm.startswith("DANGER: ") else ""
    return bool(name) and any(is_person(row) and name in str(row.get("name", "")).lower() for row in sit.observation.get("nearby") or [])


class Routines:
    """The scheduler: needs, the director's priorities and standing order, and a log of what ran without the model."""

    def __init__(self, enabled=True, director_every=8, balanced=False, leads=False):
        self.enabled = enabled
        self.leads = leads  # her scripts decide: the model talks, answers questions, and is asked what to do only when they know nothing
        self.wish = None  # the order it gave meanwhile, for when they have nothing left
        self.silent = 0.0  # until when it is not asked, because it did not answer
        self.director_every = max(1, int(director_every or 1))
        self.priorities = {}
        self.order = None
        self.last = ""
        self.unreached = set()  # (x, y, z) of remembered water she failed to walk to
        self.water_place = None
        self.failures = {}
        self.rounds = {}  # how often a need's routine was dropped since it last worked
        self.resting = {}  # and until when it is then left alone
        self.broken = {}  # the same for one whose script had a fault
        self.box = {}  # her memory, as the last situation showed it
        self.log = []
        self.since_director = 0
        self.dropped = ()  # the routine that just failed out, which the director's next accepted reply may not order again
        self.working = None  # the order the last work step came from, also when she chose it herself
        self.problem = ""  # why the director must decide next turn ("" when routines may run)
        self.helpless = False  # she lies there and can't walk: badly hurt, stunned or bound
        self.falls, self.rises = 0, 0.0  # her vain tries to get up, and when she tries again
        self.fruitless = 0  # turns of work in a row in which not one step could be done
        self.trail, self.state_now = [], 0  # (state she stood in, routine that ran then) of her last turns
        self.circling = False  # her work led her round and round, or came to nothing time after time
        self.levels, self.mark, self.same = {}, None, 0  # (state, routine, what it did, its need, the level that need had) of the last turns, and how many were alike
        self.stills = {}  # how often a routine came to nothing like that
        self.before = None  # (choice, its failures, its rounds, fruitless) as they stood before the last routine ran
        self.routine_steps = 0
        self.director_calls = 0
        self.implicit = True  # with no order, follow the active project or the early survival ladder
        self.held = 0.0  # until when that waits, because somebody asked her to stop
        self.balanced = enabled and balanced
        self.turn = 0
        self.last_review = 0
        self.cooldown = {}
        self.progress_streak = 0
        self.can_study_basic_tools = False
        self.can_prepare_pickaxe = False
        self.state = {}
        self.need_attempt = None
        self.interrupts = self.stalls = self.completed = 0

    # The director -------------------------------------------------------------------------------------

    def directed(self, answer, sit=None, why=""):
        """Read priorities and a standing order from the model's reply; returns a short note of what changed. why: what it was asked for.

        Her own work goes on without an order. An order for something she has already is not taken, and "none" only ends the
        order: a small model answers it at every review. Her own work waits, for a moment, when somebody talked to her. While
        her scripts lead, an order nobody asked for is a wish."""
        asked = why == TALKING
        self.director_calls += 1
        self.since_director = 0
        self.problem = ""
        self.log.clear()
        self.failures.clear()  # the director has seen what failed; dropped routines get another chance
        try:
            data = json.loads(answer)
        except (TypeError, ValueError):
            return ""
        if not isinstance(data, dict):
            return ""
        notes = []
        if self.set_priorities(data.get("priorities")):
            notes.append("priorities " + ", ".join(f"{k} x{v:g}" for k, v in sorted(self.priorities.items())))
        if "routine" in data:
            order = parse_order(data.get("routine"))
            if order == "none":
                stopped, self.order = self.order, None
                if asked:
                    self.held = time.monotonic() + HOLD
                if asked or stopped:
                    notes.append("routine stopped")
            elif order and self.leads and not asked and not why.startswith((IDLE, "your routine")):
                self.wish = order
                notes.append("wish, for when there is nothing else to do: " + describe_order(order))
            elif order:
                notes.append(self._take(order, sit))
        return "; ".join(notes)

    def _take(self, order, sit=None):
        """Make an order the standing one, unless its product is in her hands already. Returns what became of it."""
        self.implicit, self.held = True, 0.0
        if sit is not None and order.get("script") and self._script(sit, order) == scripts.DONE:
            self.order = None
            return f"routine {describe_order({'script': order['script']})} is done already, own work goes on"
        self.order = order
        self.failures.pop("work", None)
        return "routine " + describe_order(order)

    @staticmethod
    def _script(sit, order):
        """The next step of an ordered script; scripts.DONE once the product is in hand."""
        script = scripts.SCRIPTS[order["script"]]
        return script(sit, order.get("logs", 4)) if order["script"] == "wood" else script(sit)

    def set_priorities(self, raw):
        if not isinstance(raw, dict):
            return False
        for name, value in raw.items():
            name = str(name).strip().lower()
            value = needs.clamp_priority(value)
            if name in needs.NEEDS and value is not None:
                self.priorities[name] = value
        return True

    def adopt_text_plan(self, answer, sit=None):
        """A plan written as plain sentences ("Chop tree for wood logs") becomes the standing order for the first
        sentence that names a script, so a small model's direction still runs. Returns the order's description or "".
        So does the note beside a plan that only gets her ready, such as a change of intent."""
        try:
            data = json.loads(answer)
        except (TypeError, ValueError):
            return ""
        if not isinstance(data, dict) or not isinstance(data.get("plan"), list):
            return ""
        # Small models send a "routine" next to sentences that say what they actually mean; the sentence wins when it
        # names a script, since the reply as a whole had no step that could run. An explicit "none" still pauses work.
        if "routine" in data and parse_order(data.get("routine")) == "none":
            return ""
        for item in data["plan"]:
            if isinstance(item, dict) and item.get("do") in IDLE_DOS:
                item = data.get("note")
            if not isinstance(item, str):
                continue
            words = item.lower().split()
            if words and words[0] == "explore":
                order = {"do": "explore", "times": 5, "dir": words[1] if len(words) > 1 and words[1] in DIRS else ""}
            else:
                script = scripts.from_text(item)
                order = parse_order({"script": script}) if script else None
            if order:
                self._take(order, sit)
                return describe_order(self.order) if self.order else ""
        return ""

    def director_reason(self, sit, talk="", alarm="", prompted=False):
        """Why the model must decide this turn, or "" when routines may carry on."""
        if not self.enabled:
            return "routines off"
        if self.leads and self.silent > time.monotonic():
            self.look_past()
            return ""
        if alarm and (not self.leads or attacked(sit, alarm)):
            return "danger"
        if talk:
            return TALKING
        if prompted and not (self.leads and self.since_director):  # what a step of her scripts was asked is answered: each piece of a roof raises a menu
            return "a question is open"
        if self.leads:
            self.look_past()
            due = self.since_director >= self.director_every * REVIEWS_APART
            return "time to review" if due else "lonely, and someone is near" if self.since_director >= self.director_every and self._lonely(sit) else ""
        if self.problem:
            return self.problem
        if self.director_calls == 0:
            return "first look"
        if self.since_director >= self.director_every:
            return "time to review"
        return "lonely, and someone is near" if self._lonely(sit) else ""

    @staticmethod
    def _lonely(sit):
        social = sit.levels.get("social")
        return social is not None and social < 30 and any(is_person(row) and row.get("stat") in (None, 0) for row in sit.rows())

    def look_past(self):
        """What came to nothing is tried again, without asking the model about it."""
        if self.problem:
            self.problem = ""
            self.failures.clear()

    # Choosing ---------------------------------------------------------------------------------------------

    def _home_fire(self, sit):
        """True while she has a home within a walk, though not in sight: one camp is enough."""
        home = scripts.base(sit)
        return home is not None and scripts.away(scripts.position(sit.me), home) <= prosperity.HOME_RANGE

    def _work(self, sit):
        """The standing order's next step (or the active project's), as (name, plan) or (name, None)."""
        order = self.order
        if not order:
            if not self.implicit:
                return "", None
            if self.held > time.monotonic():
                return "wait: somebody asked", [{"do": "wait", "ticks": 50}]
            rung = scripts.ladder(sit) if self.resting.get("rung", 0) <= time.monotonic() and not progress.settles(sit) else ""
            circling, self.circling = self.circling, False
            if rung and (circling or self.fruitless >= STUCK_LIMIT):  # it cannot be had here and now: get on with the rest of her life
                self.resting["rung"], self.fruitless, rung = time.monotonic() + NEED_REST, 0, ""
            if circling and sit.box.get("project"):
                sit.box["project"], circling = None, False
                prosperity.give_up(sit, "house", soon=True)
            if sit.box.get("leather"):
                order = {"do": "leather_next", "make": sit.box["leather"]}
            elif sit.box.get("project") and not progress.walls_beyond(sit):
                order = {"do": "build_next"}
            elif rung and not (rung == "campfire" and self._home_fire(sit)):
                order = {"script": rung}
            else:
                # Tools and a fire: from here on her prosperity picks the work (prosperity.py).
                stuck, self.fruitless = self.fruitless >= STUCK_LIMIT, 0 if self.fruitless >= STUCK_LIMIT else self.fruitless
                plan = progress.step(sit, stuck or circling)
                if not plan:
                    if not self.wish:
                        return "", None
                    self.order, self.wish = self.wish, None
                    return self._work(sit)
                self.working = {"script": "progress"}
                return "work: " + prosperity.describe(goods.memo(sit)["now"]), plan
        self.working = order
        name = "work: " + describe_order({k: v for k, v in order.items() if k not in ("times", "logs")})
        if order.get("script"):
            return name, self._script(sit, order)
        action = order.get("do")
        if action == "build_next":
            project = sit.box.get("project")
            if not project:
                return name, None
            if _far_project(project, sit.me):
                # A plan from another level, land or life cannot be walked to: drop it rather than walk at it forever.
                sit.box["project"] = None
                return name, None
            # A piece short of material gathers it (leaves for the roof, logs, stone) instead of failing every turn,
            # and logs and leaves by the load: a house takes sixty logs, and a tree gives seven.
            ledger, load = sit.box.get("structures", []), project.get("load")
            if load and scripts.amount(sit.me, load[0]) < load[1] and (fetch := scripts.gather(sit, load[0])):
                return name, fetch
            project.pop("load", None)
            try:
                tree = blueprints.to_fell(project, sit.observation)
                steps, piece, problem = blueprints.next_steps(json.loads(json.dumps(project)), sit.observation, ledger)
            except (KeyError, TypeError, ValueError):
                tree, steps, piece, problem = None, [], None, ""  # a project the planner cannot read: build_next reports it
            if tree:
                return name, scripts.fell(sit, tree)
            if not steps and piece is not None and problem.startswith("gather"):
                planks = "finished plank" in problem
                fetch = goods.material(sit, goods.PLANK, blueprints.COST["bed"]) if planks else scripts.gather(sit, problem)
                if fetch and fetch != scripts.DONE:
                    if not planks:
                        project["load"] = blueprints.load(project, sit.observation, ledger, problem)
                    return name, fetch
            return name, [{"do": "build_next"}]
        if action == "leather_next":
            return name, [{"do": "leather_next", "make": order.get("make") or sit.box.get("leather") or "leather"}]
        if action == "explore":
            return name, [{"do": "explore", "dir": order.get("dir") or sit.explore_dir}]
        if action == "boil_water":
            return name, [{"do": "boil_water"}]
        if action == "journey":
            return name, [{"do": "journey", "to": order["to"]}]
        skill = order.get("skill", "")
        if skill not in sit.kit.skills:
            return name, None
        if skill in SELF_SKILLS:
            return name, [{"skill": skill, "target": 0}]
        check = sit.kit.skill_targets.get(skill, (lambda row: True, ""))[0]
        word = order.get("word", "")
        row = sit.nearest(lambda row: check(row) and (not word or word in str(row.get("name", "")).lower()))
        return name, [{"skill": skill, "target": row["ref"]}] if row else None

    def _get_out(self, sit):
        """The next step out of a place with walls on every side, where none of her other plans holds."""
        try:
            return numbered(shut_in.way_out(sit) or [], sit.refs)
        except Exception:  # a fault must not keep her in there
            print(f"fault in the way out:\n{traceback.format_exc()}")
            return None

    def _mine(self, sit):
        """The next step while she is under the ground, where none of her other plans holds."""
        try:
            return deep_mine.below(sit, weary=self.rounds.get("mine", 0) > 0)
        except Exception:  # a fault must not keep her down there
            print(f"fault in the mine:\n{traceback.format_exc()}")
            step = deep_mine.way_out(sit.box)
            return [{"do": "work", "steps": [step], "patience": 120, "why": "climb out of the ground"}] if step else None

    def _look_round(self, sit):
        """Leave alone what leads her round in a circle: two steps that undo each other bring her back to the same place with the same things."""
        near = [[row.get("type"), row.get("dx"), row.get("dy"), row.get("amount")] for row in sit.observation.get("nearby") or []
                if isinstance(row, dict) and row.get("item")]
        things = [[row.get("type"), row.get("amount"), row.get("in")] for row in sit.me.get("items") or [] if isinstance(row, dict)]
        hands = [(sit.me.get(side) or {}).get("name") if isinstance(sit.me.get(side), dict) else None for side in ("left_hand", "right_hand")]
        points = prerequisites.fields(sit.box.get("study") or {}, "row").get("points")
        self.state_now = zlib.crc32(json.dumps([[sit.me.get(axis) for axis in "xyz"], hands, points, sorted(map(str, things)), sorted(map(str, near))]).encode())
        self.levels = dict(sit.levels)
        if sit.me.get("can_move") is False:  # her body fails her, not what she does
            self.mark = None
        self._stand_still()
        states = [state for state, _ in self.trail] + [self.state_now]
        left = [index for index, state in enumerate(states[:-1]) if state == self.state_now != states[index + 1]]  # she was in it, and went out of it
        if len(left) < CIRCLES:
            return
        for name in {name for _, name in self.trail[left[0]:]}:
            if name == "work":
                self.circling = True
            else:
                self.resting[name] = time.monotonic() + NEED_REST
        self.trail.clear()

    def _stand_still(self):
        """Leave alone what she did time after time without changing anything by it, longer each time. The game often answers that all went well."""
        if not self.mark:
            return
        state, name, deeds, need, level = self.mark
        if state != self.state_now:
            self.stills.pop(name, None)
            self.mark = None
        elif self.same >= STILL and deeds and (need in ("work", "health") or self.levels.get(need, 0) <= level):  # wounds heal by themselves
            print(f"  {name} changed nothing {self.same} times in a row: left alone for a while")
            self.stills[name] = min(STILLED, self.stills.get(name, -1) + 1)
            if name == "work":
                self.circling = True
            else:
                pressing = self.levels.get(need, 100) < needs.CRITICAL.get(need, 0)
                self.resting[name] = time.monotonic() + NEED_REST * 2 ** self.stills[name] / (4 if pressing else 1)
            self.mark = None

    def _ranked(self, sit):
        """What pulls at her, strongest first: (critical, score, name, need, plan function), and her work without a function.

        An empty bar comes before a low one and before work, whatever the director's priorities say. With thirst about to
        harm her she goes on looking for a drink, however often that has failed."""
        pulls, now, rows = needs.urgencies(sit.levels, self.priorities), time.monotonic(), []
        for name, need, share, plan_for in NEED_ROUTINES:
            pull, tired = pulls.get(need, 0.0), self.failures.get(name, 0) >= FAIL_LIMIT or self.resting.get(name, 0) > now
            if pull < MIN_NEED or self.broken.get(name, 0) > now or tired and not (name == "drink" and water_steps.desperate(sit.me)):
                continue
            critical = sit.levels.get(need, 100) < needs.CRITICAL.get(need, 0)
            rows.append((critical, pull * share / 100.0 + (STICKY if name == self.last else 0.0), name, need, plan_for))
        rows.append((False, WORK_DRIVE + (STICKY if self.last.startswith("work: ") else 0.0), "work", "work", None))
        return sorted(rows, key=lambda row: (not row[0], -row[1]))

    def _aloft(self, sit):
        """Up a tree, where a beast drove her: she sees to herself with what she has on her, and comes down once it has gone (trees.py)."""
        for _, score, name, need, plan_for in self._ranked(sit):
            if name in ALOFT and trees.stays(sit, plan := self._need(sit, name, plan_for)[0]):
                return Choice(name, plan, score, need)
        if trees.clear(sit):
            return Choice("climb down the tree", [{"do": "verb", "name": "Climb Down"}], 1.0, "safety")
        return Choice("stay up the tree", [{"do": "wait", "ticks": 50}], 0.0, "idle")

    def _need(self, sit, name, plan_for):
        """(the plan of a need's routine, "") or (None, the beast that it would take her to)."""
        try:
            plan = plan_for(sit)
        except Exception:  # a fault in one routine must not end her life: it is noted, and the routine rests
            print(f"fault in the routine {name}:\n{traceback.format_exc()}")
            self.broken[name], plan = time.monotonic() + NEED_REST, None
        if plan and self.helpless and not all(step.get("do") in LYING or step.get("do") == "click" and step.get("target") == sit.me.get("ref")
                                              for part in plan for step in part.get("steps") or [part]):
            return None, ""
        beast = beasts.awaits(sit.box, plan, sit.observation) if plan else ""
        return (None, beast) if beast else (numbered(plan, sit.refs) if plan else None, "")

    def _job(self, sit):
        """(name, plan, the beast that it lies beside, what to tell the director when nothing else is left to do) for her work."""
        if self.helpless:
            return "", None, "", ""
        place, done, beast = {key: copy.deepcopy(sit.box[key]) for key in progress.STATE if key in sit.box}, "", ""
        name, plan = self._work(sit)
        if plan == scripts.DONE and self.order:  # an order carried out: her own work goes on until the next review
            done = f"your routine ({describe_order({'script': self.order['script']})}) is done"
            self.order = None
            name, plan = self._work(sit)
        if plan == scripts.DONE:
            name, plan = "", None
        if plan and (beast := beasts.awaits(sit.box, plan, sit.observation)):
            plan = progress.step(sit)  # it lies beside a strong beast: another job, if there is one
            name = "work: " + prosperity.describe(goods.memo(sit)["now"]) if plan else ""
        if self.failures.get("work", 0) >= FAIL_LIMIT:
            name, plan = "", None
        plan = numbered(plan, sit.refs) if plan else None
        if not plan:  # nothing came of it, so nothing was tried
            for key in progress.STATE:
                sit.box.pop(key, None)
            sit.box.update(place)
            sit.works = None  # it holds on to the notes of before
        return name, plan, beast or "", done

    def choose(self, sit):
        """The best routine for this turn as a Choice, or None (with self.problem set when the director must step in)."""
        if not self.enabled:
            return None
        sit.last, sit.unreached, self.box = self.last, self.unreached, sit.box
        self.water_place = None
        self.helpless = needs.is_down(sit.me) or self.helpless and sit.me.get("can_move") is False
        self.falls = self.falls if self.helpless else 0
        self._look_round(sit)
        if trees.up(sit.observation):
            return self._aloft(sit)
        sit.box.pop("tree", None)
        if plan := sickbed.abed(sit):
            return Choice("lie in bed", plan, 1.0, "health")
        if (climb := lorry.leave(sit)) and self.failures.get("climb out", 0) < FAIL_LIMIT:
            return Choice("climb out", climb, 1.0, "safety")
        if self.helpless and (self.rises <= time.monotonic() or not self.falls):  # knocked down, bound or held: a player presses Resist
            self.rises = time.monotonic() + RISES * 2 ** min(self.falls, RISEN)
            self.falls += 1
            return Choice("get up", sickbed.get_up("push herself back up"), 1.0, "safety")
        if (plan := self._get_out(sit)) and self.failures.get("get out", 0) < FAIL_LIMIT:
            return Choice("get out", plan, 1.0, "safety")
        if self.failures.get("bare her mouth", 0) < FAIL_LIMIT and (plan := gear.bare_mouth(sit)):
            return Choice("bare her mouth", plan, 1.0, "thirst")
        if plan := self._mine(sit):
            return Choice("mine", plan, 1.0, "safety")
        # The most urgent thing that something can be done about. What comes after it is not even planned: planning notes what was tried.
        best, search, kept_off, done = None, None, "", ""  # kept_off: the beast that something she would do lies beside
        for critical, score, name, need, plan_for in self._ranked(sit):
            if search and not critical:
                break
            if plan_for:
                plan, beast = self._need(sit, name, plan_for)
            else:
                name, plan, beast, done = self._job(sit)
                if not plan and name and self.order:
                    self.problem = f"your routine ({describe_order(self.order)}) has nothing to work on here"
                    self.order = None
                    return self.choose(sit) if self.leads else None
            kept_off = beast or kept_off
            if not plan:
                continue
            choice = Choice(name, plan, score, need)
            # Between two empty bars, something to act on here comes before looking for it: the search passes the time for both.
            if critical and need != "safety" and all(step.get("do") == "explore" for step in plan):
                search = search or choice
                continue
            best = choice
            break
        best = best or search
        if best is not None and best.name == "drink":
            self.water_place = sit.water_place
        if best is None and done:
            self.problem = done
            return None
        if best is None and self.helpless:
            return Choice("lie still", [{"do": "wait", "ticks": 20}], 0.0, "idle")
        if best is None and (kept_off := kept_off or sit.kept_off):
            if look := beasts.scout(sit.box, sit.observation):
                return Choice(f"see whether the {kept_off} has gone", look, 0.0, "idle")
            return Choice(f"wait: the {kept_off} is about", [{"do": "wait", "ticks": 50}], 0.0, "idle")
        if best is None:
            if self.leads and self.silent > time.monotonic():
                return Choice("rest", [{"do": "wait", "ticks": 50}], 0.0, "idle")
            hint = self.hint(sit)
            self.problem = IDLE + (f" ({hint})" if hint else "")
            return None
        return best

    def observe_turn(self, sit):
        """Advance the balanced schedule from a new observation, including after a refused action."""
        self.turn += 1
        self.state = sit.box.setdefault("progression", {})
        self.state["turn"] = self.state.get("turn", 0) + 1
        self.can_study_basic_tools = bool(prerequisites.basic_toolmaking(sit))
        self.can_prepare_pickaxe = isinstance(scripts.pickaxe_step(sit)[1], list)
        if self.need_attempt:
            name, need, (before_level, before_prep), failed = self.need_attempt
            level, prep = need_evidence(sit, name, need)
            progressed = not failed and (level > before_level or prep != before_prep)
            count = 0 if progressed else self.failures.get(name, 0) + 1
            self.failures[name] = count
            if count >= STALL_LIMIT:
                self.cooldown[name] = self.turn + RETRY_COOLDOWN
                self.failures[name] = 0
                print(f"  schedule: {name} made no progress in {count} attempts; cooling down")
            self.need_attempt = None
        goal = self.state.get("goal")
        if goal not in MILESTONES:
            return
        checkpoint, plan = milestone_step(sit, goal)
        if plan == scripts.DONE:
            self.state["done"] = [name for name in MILESTONES if name == goal or name in self.state.get("done", [])]
            self.state.pop("goal", None)
            self.completed += 1
            print(f"  schedule: milestone {goal} reached (observed checkpoint {checkpoint})")
        elif checkpoint > self.state.get("checkpoint", -1):
            self.state.update(checkpoint=checkpoint, attempts=0)
            print(f"  schedule: milestone {goal} checkpoint {checkpoint}")
        elif self.state.get("attempts", 0) >= STALL_LIMIT:
            self.state.pop("goal", None)
            self.state.setdefault("retry", {})[goal] = self.state["turn"] + RETRY_COOLDOWN
            self.stalls += 1
            print(f"  schedule: milestone {goal} stalled after {STALL_LIMIT} attempts; cooling down for {RETRY_COOLDOWN} turns")

    def milestone_options(self):
        retry = self.state.get("retry", {})
        return [goal for goal in MILESTONES if goal not in self.state.get("done", []) and retry.get(goal, 0) <= self.state["turn"]
                and (goal != "basic_toolmaking" or self.can_study_basic_tools)
                and (goal != "pickaxe" or self.can_prepare_pickaxe)]

    def set_milestone(self, answer):
        try:
            data = json.loads(answer)
        except (TypeError, ValueError):
            return
        if not isinstance(data, dict) or data.get("plan") != []:
            print("  director: milestone review needs an empty plan")
            return
        self.set_priorities(data.get("priorities"))
        if "milestone" not in data:
            return
        goal = data["milestone"]
        if not isinstance(goal, str) or goal not in self.milestone_options() or self.state.get("goal") not in (None, goal):
            print("  director: rejected milestone outside the available choices")
        elif not self.state.get("goal"):
            self.state.update(goal=goal, attempts=0, checkpoint=-1)
            print(f"  director: milestone {goal} selected")

    def balanced_needs(self, sit):
        """Score available survival and maintenance work. Critical needs ignore optional model weights."""
        sit.last, sit.unreached, self.box = self.last, self.unreached, sit.box
        critical = {name for name in SURVIVAL_NEEDS if sit.levels.get(name, 100) < needs.CRITICAL[name]}
        candidates = []
        for name, need, share, plan_for in NEED_ROUTINES + (("seek shade", "warmth", 95, plan_seek_shade),):
            pull = needs.urgency(need, sit.levels.get(need), None if need in critical else self.priorities)
            if pull < MIN_NEED or self.cooldown.get(name, 0) > self.turn:
                continue
            plan = plan_for(sit)
            if plan and (plan := numbered(plan, sit.refs)):
                candidates.append(Choice(name, plan, pull * share / 100, need))
        emergencies = [choice for choice in candidates if choice.need in critical]
        maintenance = [choice for choice in candidates if choice.need not in critical]
        for name, routine in (("stock home firewood", plan_home_firewood), ("tend traps", scripts.tend_traps)):
            if self.cooldown.get(name, 0) <= self.turn and (steps := routine(sit)) and (plan := numbered(steps, sit.refs)):
                maintenance.append(Choice(name, plan, MIN_NEED, "maintenance"))
        return critical, max(emergencies, key=lambda c: c.score, default=None), max(maintenance, key=lambda c: c.score, default=None)

    def schedule(self, sit, talk="", alarm="", prompted=False, reviewed=False):
        """One balanced turn. Reviews are bounded; a feasible emergency is checked before every review."""
        critical, emergency, maintenance = self.balanced_needs(sit)
        wait = Choice("wait for a safe task", [{"do": "wait", "ticks": 10}], 0, "idle")
        if emergency:
            emergency.evidence = need_evidence(sit, emergency.name, emergency.need)
            emergency.emergency = True
            return emergency, ""
        if maintenance:
            maintenance.evidence = need_evidence(sit, maintenance.name, maintenance.need)
        due = not self.last_review or self.turn - self.last_review >= self.director_every
        if not reviewed:
            if prompted:
                return None, "a question is open"
            if due:
                if critical:
                    return None, "critical needs without a scripted response"
                if alarm or talk:
                    return None, "danger" if alarm else "someone is talking"
                return None, "review milestones"
        if critical:
            return wait, ""
        if maintenance and self.progress_streak >= 2:
            return maintenance, ""
        goal = self.state.get("goal")
        if not goal and (options := self.milestone_options()):
            goal = options[0]
            self.state.update(goal=goal, attempts=0, checkpoint=-1)
            print(f"  schedule: milestone {goal} selected")
        if goal:
            checkpoint, plan = milestone_step(sit, goal)
            if self.state.get("checkpoint", -1) < 0:
                self.state.update(checkpoint=checkpoint)
            if plan != scripts.DONE:
                if plan and (plan := numbered(plan, sit.refs)):
                    return Choice(f"milestone {goal} ({checkpoint})", plan, WORK_DRIVE, "progression"), ""
                self.state["attempts"] = self.state.get("attempts", 0) + 1
                print(f"  schedule: milestone {goal} has no applicable step this turn")
        return maintenance or wait, ""

    def record_balanced(self, choice, summary):
        if choice.need == "progression":
            self.state["attempts"] = self.state.get("attempts", 0) + 1
            self.progress_streak += 1
        elif choice.need != "idle":
            if choice.emergency:
                self.interrupts += 1
            else:
                self.progress_streak = 0
            failed = "failed" in summary or "not possible" in summary or "refused" in summary
            self.need_attempt = (choice.name, choice.need, choice.evidence, failed)

    def hint(self, sit):
        pulls = needs.urgencies(sit.levels, self.priorities)
        for need, text in HINTS.items():
            if pulls.get(need, 0.0) >= MIN_NEED * 2:
                if need == "warmth" and (sit.me.get("bodytemperature") or 0) <= needs.COMFORT_HIGH:
                    continue
                return text
        return ""

    def record(self, choice, summary):
        """Bookkeeping after a routine ran: repeats left, failures and the log the director reads next."""
        self.routine_steps += 1
        self.last = choice.name
        self.trail = self.trail[1 - CIRCLED:] + [(self.state_now, _key(choice))]
        mark = self.state_now, _key(choice), _deeds(choice.plan), choice.need
        self.same = self.same + 1 if self.mark and self.mark[:4] == mark else 1
        self.mark = (*mark, self.mark[4] if self.same > 1 else self.levels.get(choice.need, 0))
        self.log.append(f"{choice.name}: {summary[:160]}")
        del self.log[:-LOG_KEEP]
        if choice.name == "cook":
            progress.note_fire(self.box, choice.plan)
        if self.balanced:
            self.record_balanced(choice, summary)
            return
        self.since_director += 1
        if "cannot_move" in summary or "cannot move right now" in summary:  # her body fails her, not the routine
            self.helpless = True
            return
        failed = "failed" in summary or "not possible" in summary or "refused" in summary or summary == BLOCKED
        if failed and choice.name == "drink" and self.water_place and not STOPPED_SHORT.search(summary):
            self.unreached.add(self.water_place)
        self.before = choice, self.failures.get(_key(choice), 0), self.rounds.get(_key(choice), 0), self.fruitless
        self._count(choice, failed, failed and (" ok" not in summary or summary == BLOCKED), summary)
        if choice.need == "work" and self.order and not failed:
            self.order["times"] = self.order.get("times", 1) - 1
            if self.order["times"] <= 0:
                self.problem = f"your routine ({describe_order({k: v for k, v in self.order.items() if k != 'times'})}) is done"
                self.order = None

    def _count(self, choice, failed, nothing, why):
        """Failures in a row by routine, and turns of work that came to nothing at all."""
        key = _key(choice)
        if key == "work":
            self.fruitless = self.fruitless + 1 if nothing else 0
        self.failures[key] = self.failures.get(key, 0) + 1 if failed else 0
        if not failed:
            self.rounds[key] = 0
        if self.failures[key] >= FAIL_LIMIT:
            self.problem = f"the {choice.name} routine failed {FAIL_LIMIT} times in a row ({why[:120]})"
            if key == "work":
                order = self.order or self.working or {}
                self.dropped = tuple(order[key] for key in ("script", "do", "skill") if order.get(key))
                self.order = None
            else:  # nothing changed since it was last dropped: the rest of her life goes on meanwhile
                self.rounds[key] = self.rounds.get(key, 0) + 1
                if self.rounds[key] >= FAIL_LIMIT:
                    self.resting[key] = time.monotonic() + NEED_REST

    def refused(self):
        """The last routine's craft used nothing up: the game refused it, though the queue's receipt says ok. It counts as a failure."""
        if self.before:
            choice, failures, rounds, self.fruitless = self.before
            self.failures[_key(choice)], self.rounds[_key(choice)], self.before = failures, rounds, None
            self._count(choice, True, True, "the game refused the craft")

    def report(self, sit):
        """Lines for the director's prompt: needs, standing order, and what routines did since it last decided."""
        lines = [needs.describe(sit.levels, self.priorities)]
        if self.balanced:
            active = self.state.get("goal")
            options = [active] if active else self.milestone_options()
            lines.append(f"MILESTONE: {active or 'none'} | options: {', '.join(options) or 'none'}")
        else:
            lines.append("ROUTINE: " + describe_order(self.order))
            if living := prosperity.line(sit):
                lines.append(living)
        if self.log:
            label = "RECENT ROUTINES: " if self.balanced else "ON ROUTINES SINCE YOU LAST DECIDED: "
            lines.append(label + " | ".join(self.log))
        hint = self.hint(sit)
        if hint:
            lines.append("NEED HINT: " + hint)
        return "\n".join(lines)
