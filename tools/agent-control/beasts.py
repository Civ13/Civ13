"""The strong animals Ada has met, kept in mind once they are out of sight.

A bear or a big cat goes for whoever comes within 3 tiles of it. It gives up a person more than 6 tiles away, one that has been hurt or
is starving at 10, and stays about the place. So she keeps away from there for a while and does something else meanwhile. The notes
stand in box["beasts"], one for each animal: {ref: {"name", "at": [x, y, z, storey], "seen", "far", "coming", "angry", "looks", "until",
"weaker"}}.
"""
import time

import arms
import prerequisites
import scripts

STAYS = 300  # seconds an animal is reckoned to be about the place where it was last seen
ANGRY = 600  # and one that came for her
NEAR = 8  # tiles round it that she keeps out of, and
EASY, EASY_NEAR = ("alligator", "crocodile", "troll"), 5  # round one that anybody outwalks, or that she can kill
CLEAR = 6  # tiles from which she sees by day that it has gone from there, and
CLEAR_DARK = 2  # by night
QUIET = 60  # seconds after which she goes to look whether it has: twice as long each time it was still there
DARK = 0.2
COMING, LATELY = 2, 6  # so many tiles nearer than at a look not longer ago than this many seconds: it is after her
BARRED = 90  # seconds a place counts as out of reach once the only way there led past one of them
STEPS = {"north": (0, 1), "east": (1, 0), "south": (0, -1), "west": (-1, 0)}


def _place(observation, row=None):
    """(x, y, z, storey) of her, or of something in sight."""
    at = scripts.position(observation.get("self") or {})
    at = scripts.place(at, row) if row else at
    return (*at[:3], prerequisites.fields(observation, "here").get("storey") or 0)


def _notes(box):
    notes = (box or {}).get("beasts")
    now = time.time()
    return {ref: row for ref, row in notes.items() if row["until"] > now} if isinstance(notes, dict) else {}


def easy(name):
    """Whether an animal is one she can keep away from without running far."""
    return any(word in str(name or "").lower() for word in EASY)


def _ground(row, reach=NEAR):
    """The tiles round the animal of a note that she leaves to it."""
    return min(reach, EASY_NEAR) if easy(row["name"]) or row.get("weaker") else reach


def _apart(one, other):
    return max(abs(one[0] - other[0]), abs(one[1] - other[1])) if list(one[2:4]) == list(other[2:4]) else 999


def note(observation, box, strong, blind=False):
    """Take down the strong animals in sight, and strike out those that have gone from where they were (blind: walls hide that from her)."""
    now, here = time.time(), _place(observation)
    if box is None or not all(type(part) is int for part in here[:3]):
        return
    light = prerequisites.fields(observation, "here").get("light")
    reach = CLEAR_DARK if prerequisites.number(light) and light < DARK else CLEAR
    notes = {ref: row for ref, row in _notes(box).items() if blind or _apart(here, row["at"]) > reach}
    for row in strong:
        old, at = _notes(box).get(row["ref"], {}), _place(observation, row)
        far, angry = _apart(here, at), bool(old.get("angry"))
        notes[row["ref"]] = {"name": row.get("name"), "at": list(at), "seen": now, "far": far, "angry": angry, "looks": old.get("looks", 0), "until": now + (ANGRY if angry else STAYS),
                             "coming": bool(old) and now - old["seen"] <= LATELY and old["far"] - far >= COMING,
                             "weaker": arms.stands(observation.get("self") or {}, observation.get("nearby") or [], row)}
    if notes or box.get("beasts"):
        box["beasts"] = notes


def is_coming(box, row):
    """Whether an animal in sight has come a good deal nearer since she looked last."""
    return bool(_notes(box).get(row.get("ref"), {}).get("coming"))


def came_for_her(box, ref):
    """One of them has bitten her: she stays away from it for longer."""
    if note_of_it := _notes(box).get(ref):
        note_of_it.update(angry=True, until=time.time() + ANGRY)


def about(box, place, reach=NEAR):
    """The name of an animal last seen near a place (x, y, z[, storey]), or ""."""
    place = [*place, 0][:4]
    return next((row["name"] for row in _notes(box).values() if _apart(place, row["at"]) <= _ground(row, reach)), "")


def lies_by(box, observation, row, reach):
    """Whether something in sight lies near the place of an animal that is out of sight."""
    return bool(about(box, _place(observation, row), reach))


def _goals(box, plan, observation):
    """The places a plan leads to, as (x, y, z, storey)."""
    here, found = _place(observation), []
    rows = {row.get("ref"): row for row in (observation.get("nearby") or []) + (observation.get("terrain") or []) if isinstance(row, dict)}
    for step in [part for step in plan or [] for part in [step, *(step.get("steps") or [])]]:
        target = str(step.get("target") or "")
        if step.get("do") in ("travel", "walk_to") and type(step.get("x")) is int and type(step.get("y")) is int:
            found.append((step["x"], step["y"], here[2], step.get("storey") or 0))
        elif target.startswith("turf:"):
            found.append((*(int(part) for part in target[5:].split(",")[:3]), here[3]))
        elif target in rows:
            found.append(_place(observation, rows[target]))
        elif step.get("do") == "explore" and step.get("dir") in STEPS:
            found.append((here[0] + NEAR * STEPS[step["dir"]][0], here[1] + NEAR * STEPS[step["dir"]][1], *here[2:]))
        elif step.get("do") == "build_next" and type((box.get("project") or {}).get("x")) is int:
            found.append((box["project"]["x"], box["project"]["y"], here[2], 0))
    return found


def _barred(box):
    return [row for row in (box or {}).get("barred") or [] if row["until"] > time.time()]


def bar(box, name, x, y):
    """The only way to a place leads past an animal: until it has moved on nothing takes her there."""
    box["barred"] = _barred(box)[-7:] + [{"name": name, "x": x, "y": y, "until": time.time() + BARRED}]


def awaits(box, plan, observation):
    """The name of the animal that a plan would bring her nearer to, into the ground she leaves to it, or that bars the only way, or ""."""
    notes, barred = _notes(box), _barred(box)
    if not notes and not barred:
        return ""
    here = _place(observation)
    for place in _goals(box, plan, observation):
        for row in notes.values():
            if _apart(place, row["at"]) <= _ground(row) and _apart(place, row["at"]) < _apart(here, row["at"]):
                return row["name"]
        for row in barred:
            if max(abs(place[0] - row["x"]), abs(place[1] - row["y"])) <= 1 < max(abs(place[0] - here[0]), abs(place[1] - here[1])):
                return row["name"]
    return ""


def scout(box, observation):
    """The walk to where she can see whether the nearest one she waits for has gone, or None: not in the dark, nor to one that has bitten her."""
    here, light = _place(observation), prerequisites.fields(observation, "here").get("light")
    rows = [row for row in _notes(box).values() if _apart(here, row["at"]) < 999]
    row = min(rows, key=lambda row: _apart(here, row["at"]), default=None)
    if not row or row["angry"] or time.time() - row["seen"] < QUIET * 2 ** row.get("looks", 0) or prerequisites.number(light) and light < DARK:
        return None
    row["looks"] = row.get("looks", 0) + 1
    share = 1 - CLEAR / max(CLEAR, _apart(here, row["at"]))
    return [{"do": "travel", "x": here[0] + int((row["at"][0] - here[0]) * share), "y": here[1] + int((row["at"][1] - here[1]) * share)}]


def bearing(box, observation, way):
    """The direction to explore in: the given one, unless it leads to an animal she knows of. Then the one furthest from all of them."""
    if not awaits(box, [{"do": "explore", "dir": way}], observation):
        return way
    here, notes = _place(observation), list(_notes(box).values())
    sides = observation.get("surroundings") or {}
    ways = [way for way in STEPS if isinstance(sides.get(way), dict) and not sides[way].get("blocked")] or list(STEPS)
    return max(ways, key=lambda way: min(sum(abs(here[axis] + 2 * NEAR * STEPS[way][axis] - row["at"][axis]) for axis in (0, 1)) for row in notes))
