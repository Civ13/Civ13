"""Up a tree, out of reach of the animals that hunt people but don't climb (code/game/objects/structures/tree_climbing.dm).

A climb takes five seconds and a free hand, and no bite breaks it off. Once she is up, a wolf, a bear, a lion or an alligator loses
interest in her and wanders off; a panther or a jaguar comes after her. Up there she sees to her wounds, drinks and eats what she has
on her, and waits. A game that lists no tree as "climbable" has none for her: there she runs and fights as before.
"""
import time

import arms
import prerequisites

CLIMBERS = ("panther", "jaguar")  # of the animals that hunt people (arms.FOES), those that no tree keeps off
NEAR = 4  # tiles to a tree that is worth the way with an animal about
STEP, SLOW = 0.35, 0.5  # seconds a tile for her and for what is as fast as she is, and for a bear or an alligator
UP = 5.5  # seconds from her look round until she is out of reach
KEEP = 8  # tiles within which an animal still keeps her up there: a hungry one sees her at 7
GONE, GONE_DARK = 40, 120  # seconds without a sight of it before she comes down, and by night, when she sees two tiles far
DARK = 0.2
LONGEST = 600  # seconds after which she comes down although it is still about, once it stands
AWAY = 4  # tiles off
SHUT = 60  # seconds a tree is left alone that she failed to get up
HEALTHY, WATERED = 60, 192  # with less health, or less water, a person is as slow as a bear (human_movement.dm)
WALKS = ("go", "explore", "travel", "walk_to", "move", "build_next", "flee", "strike", "climb_tree", "boil_water")


def _distance(row):
    return max(abs(row["dx"]), abs(row["dy"])) if type(row.get("dx")) is int and type(row.get("dy")) is int else 99


def _apart(one, other):
    return max(abs(one["dx"] - other["dx"]), abs(one["dy"] - other["dy"])) if 99 not in (_distance(one), _distance(other)) else 99


def up(observation):
    """Whether she sits in a tree."""
    return bool((observation.get("self") or {}).get("up_tree"))


def climbs(row):
    """Whether an animal comes up a tree after her."""
    return any(word in str(row.get("name") or "").lower() for word in CLIMBERS)


def slow(me):
    """Whether she is too hurt or too thirsty to outrun a bear."""
    return any(prerequisites.number(me.get(key)) and me[key] <= least for key, least in (("health", HEALTHY), ("water", WATERED)))


def hunters(observation, within=KEEP):
    """The living animals near her that hunt people, nearest first."""
    rows = [row for row in observation.get("nearby") or [] if isinstance(row, dict) and row.get("mob") and row.get("stat") in (None, 0) and arms.foe(row)]
    return sorted((row for row in rows if _distance(row) <= within), key=_distance)


def cost(observation, tree):
    """The health the animals about her take before she is up that tree, or None when one of them comes up after her."""
    clock, lost = max(0, _distance(tree) - 1) * STEP + UP, 0
    for row in hunters(observation):
        if climbs(row):
            return None
        _, bite, pause, fast = arms.foe(row)
        there = max(0, min(_distance(row), _apart(row, tree)) - 1) * (STEP if fast else SLOW)
        lost += bite * (1 + int((clock - there) / pause)) if clock > there else 0
    return lost


def refuge(observation, box=None, spared=float("inf")):
    """The tree she had better climb now, or None. It has to cost her less health than what she would do otherwise (spared), and less than she has."""
    health, shut, best = (observation.get("self") or {}).get("health"), (box or {}).get("treeless") or {}, None
    spared = min(spared, health) if prerequisites.number(health) else spared
    for row in observation.get("nearby") or []:
        if not (isinstance(row, dict) and row.get("climbable") and row.get("ref")) or _distance(row) > NEAR or shut.get(row["ref"], 0) > time.time():
            continue
        lost = cost(observation, row)
        if lost is not None and lost < spared and (best is None or (lost, _distance(row)) < best[0]):
            best = (lost, _distance(row)), row
    return best[1] if best else None


def leave(box, ref):
    """Leave a tree alone for a while that she did not get up."""
    if box is not None:
        now = time.time()
        box["treeless"] = {**{one: until for one, until in (box.get("treeless") or {}).items() if until > now}, ref: now + SHUT}


def clear(sit):
    """Whether she can come down: what drove her up there has gone, or she comes off well against it by now, or she has waited long enough."""
    now, me, nearby = time.time(), sit.me, sit.observation.get("nearby") or []
    note, about = sit.box.setdefault("tree", {"since": now, "seen": now}), hunters(sit.observation)
    light = prerequisites.fields(sit.observation, "here").get("light")
    dark = prerequisites.number(light) and light < DARK
    if not about:
        return now - note["seen"] >= (GONE_DARK if dark else GONE)
    note["seen"] = now
    if arms.stands(me, nearby, about[0], barred=True):
        return True
    far = _distance(about[0]) >= AWAY
    return far and (not slow(me) and not arms.foe(about[0])[3] or now - note["since"] >= LONGEST or sit.levels.get("thirst", 100) <= 0)


def stays(sit, plan):
    """Whether a plan leaves her where she sits and works with nothing but herself and what she has on her."""
    own = (None, 0, sit.me.get("ref"))
    parts = [part for step in plan or [] for part in (step, *(step.get("steps") or []))]
    return bool(parts) and all(part.get("do") not in WALKS and part.get("target") in own for part in parts)
