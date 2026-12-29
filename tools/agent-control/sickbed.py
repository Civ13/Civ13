"""A grave illness (severe_disease.dm): a full stomach of water, then a bed until it has run its course.

The body wins by itself in some 33 minutes, and in half of them lying in a bed (immunity.dm). After three minutes the illness makes her weak,
and after fifteen it lays her low: from then on she can neither walk nor drink. Somebody who is ill catches nothing else from raw water,
so she drinks whatever is near (water.dying). Healing herbs, where she has some, come first (routines.plan_cure).
"""
import blueprints
import goods
import needs
import prerequisites
import progress
import prosperity
import scripts
import study

DONE = scripts.DONE
BED, CHAIR = "/obj/structure/bed", "/obj/structure/bed/chair"
RECIPE, CHAPTER, PLANKS = "bed", "basic_furniture", 4
FULL, DRY = 80, 30  # the level of thirst she lies down with, and the one she gets up at: in between lie some twenty minutes
LAID_LOW, AHEAD = 900, 180  # seconds after which she can no longer help herself, and how long before that one without a bed gets ready


def is_bed(row):
    kind = str(row.get("type") or "") if isinstance(row, dict) else ""
    return (kind == BED or kind.startswith(BED + "/")) and not kind.startswith(CHAIR)


def in_bed(me):
    """True while she lies in a bed, which she has to leave before she can walk."""
    return is_bed(me.get("buckled"))


def get_up(why="get out of bed"):
    return [{"do": "work", "steps": [{"do": "resist"}], "patience": 10, "why": why}]


def felled(ill):
    """Seconds the illness has run without a cure; once it has laid her low that is all it tells."""
    return ill["progression"] if prerequisites.number(ill.get("progression")) else LAID_LOW


def calls(sit):
    """True for what a sick person gets up for: water that is to be had, and the cold."""
    return sit.levels.get("thirst", 100) < DRY or sit.levels.get("warmth", 100) < needs.CRITICAL["warmth"]


def abed(sit):
    """What she does while she lies in a bed: she stays there until the illness is over, with what herbs she has. None outside of one."""
    if not in_bed(sit.me):
        return None
    ill = needs.grave_illness(sit.me)
    if not ill or felled(ill) < LAID_LOW and calls(sit):
        return get_up()
    herbs, error = sit.kit.illness_plan(sit.me)
    return herbs if herbs and not error else [{"do": "wait", "ticks": 50}]


def plan(sit, drink):
    """The next step of somebody gravely ill: water, then her bed. None when she is not, when it is cold, or when she has no bed and can still work.
    drink plans a drink (routines.py)."""
    ill = needs.grave_illness(sit.me)
    if not ill or sit.levels.get("warmth", 100) < needs.CRITICAL["warmth"]:
        return None
    lain, step = _bed(sit)
    if not lain and not step and felled(ill) < LAID_LOW - AHEAD:
        return None
    thirst = sit.levels.get("thirst", 100)
    if thirst < FULL and (water := drink(sit)) and (thirst < DRY or water[0].get("do") != "explore"):
        return water
    if step or not lain:
        return step or _home(sit) or [{"do": "wait", "ticks": 50}]
    x, y = scripts.place(scripts.position(sit.me), lain)[:2]
    lie = {"do": "drag", "target": sit.me.get("ref"), "onto": lain["ref"]}
    return [{"do": "work", "steps": ([{"do": "walk_to", "x": x, "y": y}] if scripts._distance(lain) else []) + [lie], "patience": 30, "why": "lie down in the bed"}]


def _home(sit):
    """The way back under her own roof, or to where she lives. None once she is there."""
    owned, home = prosperity.house(sit), scripts.base(sit)
    if owned:
        return _indoors(sit, prosperity.site_of(sit, owned))
    return scripts.go_home(sit) if home and scripts.away(scripts.position(sit.me), home) > 2 else None


def _indoors(sit, site):
    """The way into her house, None once she is in it or too far from it."""
    here = scripts.position(sit.me)
    if prosperity.room(sit) == site["name"] or scripts.away(here, prosperity.front(site["name"], site)) > prosperity.HOME_RANGE:
        return None
    step = progress._go_in(sit, progress._floor(site)[0])
    return None if step == DONE else step


def _bed(sit):
    """(her bed, None) when she sees it, else (None, the step that takes her to it or makes one). (None, None) when there is none to be had."""
    here, owned, home = scripts.position(sit.me), prosperity.house(sit), scripts.base(sit)
    taken = {(row.get("dx"), row.get("dy")) for row in sit.observation.get("nearby") or [] if isinstance(row, dict) and row.get("mob") and scripts._distance(row)}
    hers = lambda row: (row.get("dx"), row.get("dy")) not in taken and home and scripts.away(home, scripts.place(here, row)) <= prosperity.NEAR_HOME  # noqa: E731
    if seen := sit.nearest(lambda row: is_bed(row) and hers(row)):
        return seen, None
    site = prosperity.site_of(sit, owned) if owned else None
    if site and (step := _indoors(sit, site)):  # each of her houses is built with a bed
        return None, step
    if CHAPTER not in study.known(sit):
        return None, None
    step = goods.material(sit, goods.PLANK, PLANKS)
    if step == DONE:
        step = progress._go_in(sit, _corner(site)) if site else goods.yard(sit)
    return None, goods.craft(sit, RECIPE, goods.PLANK) if step == DONE else step


def _corner(site):
    """The tile of a house that its plan keeps for the bed."""
    grid = blueprints.BLUEPRINTS[site["name"]]["grid"]
    return next(((site["x"] + line.index("b"), site["y"] - row) for row, line in enumerate(grid) if "b" in line), progress._floor(site)[0][:2])
