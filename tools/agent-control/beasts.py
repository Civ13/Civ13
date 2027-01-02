"""The strong animals Ada has met, kept in mind once they are out of sight.

A bear goes for whoever comes within 3 tiles of it: it roars first, and charges three seconds later whoever has not gone more than 5
tiles away. It gives up a person more than 6 tiles away, one that has been hurt at 10, and stays about the place. So she keeps away from
there for a while and does something else meanwhile. Wolves, big cats and alligators draw back from people. They hunt one when they
starve with nothing else to eat in sight, and turn on whoever strikes them: they stalk her for five seconds before they come. So she
leaves one alone that leaves her alone. The notes stand in box["beasts"], one for each animal: {ref: {"name", "at": [x, y, z, storey], "seen", "far", "coming", "angry", "looks", "until",
"weaker", "calm", "home", "heard"}}. One she only hears has "heard <name>" for its ref.
"""
import time

import arms
import prerequisites
import scripts

STAYS = 300  # seconds an animal is reckoned to be about the place where it was last seen
ANGRY = 600  # and one that came for her
NEAR = 8  # tiles round it that she keeps out of, and
EASY, EASY_NEAR = ("alligator", "crocodile", "troll"), 5  # round one that anybody outwalks, that she can kill, or that lets her be
CLEAR = 6  # tiles from which she sees by day that it has gone from there, and
CLEAR_DARK = 2  # by night
QUIET = 60  # seconds after which she goes to look whether it has: twice as long each time it was still there
DARK = 0.2
COMING, LATELY = 2, 6  # so many tiles nearer than at a look not longer ago than this many seconds: it is after her
BARRED = 90  # seconds a place counts as out of reach once the only way there led past one of them
# The sounds of an animal that is after somebody, and its name.
CALLS = {"alligator": "alligator", "beargrowl": "bear", "panthergrowl": "panther", "pantherroar": "panther", "wolfgrowl": "wolf", "wolfsnarl": "wolf"}
BOLD = ("bear", "sabertooth", "troll", "mammoth", "wendigo")  # those that don't draw back from people: lions and tigers are sabertooths to the game
AFTER_HER = ("begins stalking ", "roars a warning at ", "stares alertly at ", "lunges at ")  # what the chat says of one that is after somebody
LETS_GO = "backs away warily from "
HUNT = 20  # seconds for which she takes it to be after her since the chat last said so
HEARD = "heard "
SILENT = 30  # seconds without a call after which such a one has given up
SAME = 12  # tiles within which a call comes from the one she saw last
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
    """The tiles round the animal of a note that she leaves to it: none about her own home, where she goes for it when she comes off well."""
    if row.get("weaker") and row.get("home"):
        return -1
    return min(reach, EASY_NEAR) if easy(row["name"]) or row.get("weaker") or row.get("calm") else reach


def _apart(one, other):
    return max(abs(one[0] - other[0]), abs(one[1] - other[1])) if list(one[2:4]) == list(other[2:4]) else 999


def note(observation, box, strong, blind=False, home=lambda place: False):
    """Take down the strong animals in sight, and strike out those that have gone from where they were (blind: walls hide that from her).

    home(place) tells whether a place is about her house or her shop."""
    now, here = time.time(), _place(observation)
    if box is None or not all(type(part) is int for part in here[:3]):
        return
    light = prerequisites.fields(observation, "here").get("light")
    reach = CLEAR_DARK if prerequisites.number(light) and light < DARK else CLEAR
    seen = [str(row.get("name")).lower() for row in strong]
    notes = {ref: row for ref, row in _notes(box).items() if (blind or _apart(here, row["at"]) > reach) and not (ref.startswith(HEARD) and any(row["name"] in name for name in seen))}
    for row in strong:
        old, at = _notes(box).get(row["ref"], {}), _place(observation, row)
        far, angry, barred = _apart(here, at), bool(old.get("angry")), bool(home(at[:3]))
        notes[row["ref"]] = {"name": row.get("name"), "at": list(at), "seen": now, "far": far, "angry": angry, "looks": old.get("looks", 0), "until": now + (ANGRY if angry else STAYS),
                             "coming": bool(old) and now - old["seen"] <= LATELY and old["far"] - far >= COMING,
                             "weaker": arms.stands(observation.get("self") or {}, observation.get("nearby") or [], row, barred), "home": barred}
    if notes or box.get("beasts"):
        box["beasts"] = notes
        for row in strong:
            notes[row["ref"]]["calm"] = lets_her_be(box, row)


def hear(observation, box, strong, home=lambda place: False):
    """Take down where the animals are that call without being in sight: behind a door, a wall or in the dark."""
    here, now, me = _place(observation), time.time(), observation.get("self") or {}
    if box is None or not all(type(part) is int for part in here[:3]):
        return
    for sound in prerequisites.fields(observation, "news").get("sounds") or []:
        name = next((name for call, name in CALLS.items() if call in str(sound.get("sound") or "").lower()), "") if sound.get("kind") == "animal" else ""
        if not name or not all(type(sound.get(axis)) in (int, float) for axis in ("dx", "dy")) or any(name in str(row.get("name")).lower() for row in strong):
            continue
        at, notes = [here[0] + int(sound["dx"]), here[1] + int(sound["dy"]), *here[2:]], _notes(box)
        ref = min((ref for ref, row in notes.items() if name in row["name"].lower() and _apart(at, row["at"]) <= SAME), key=lambda ref: _apart(at, notes[ref]["at"]), default=HEARD + name)
        old, caller, barred = notes.get(ref) or {"name": name, "angry": False, "looks": 0}, dict(sound, name=name, mob=True), bool(home(at[:3]))
        notes[ref] = dict(old, at=at, seen=now, far=_apart(here, at), coming=False, heard=now, until=max(now + SILENT, 0 if ref.startswith(HEARD) else old["until"]),
                          weaker=arms.stands(me, [*(observation.get("nearby") or []), caller], caller, barred), home=barred)
        box["beasts"] = notes


def lurks(box, place, reach):
    """The name of an animal that called near a place (x, y, z) a moment ago, one that she had better not meet, or ""."""
    now, place = time.time(), [*place, 0][:4]
    return next((row["name"] for row in _notes(box).values() if now - row.get("heard", 0) < SILENT and not row.get("weaker") and _apart(place, row["at"]) <= reach), "")


def listen(observation, box):
    """Take down which animals the chat says are after her, and which have drawn back. By name: a chat line doesn't tell one from another."""
    if box is None:
        return
    now, me = time.time(), str((observation.get("self") or {}).get("name") or "").lower()
    after = {name: until for name, until in (box.get("after_her") or {}).items() if until > now}
    for message in observation.get("messages") or []:
        text = str(message.get("text") or "").lower()
        names = [str(row.get("name")).lower() for row in observation.get("nearby") or [] if isinstance(row, dict) and row.get("mob") and row.get("name") and str(row["name"]).lower() in text]
        said = next((words for words in (*AFTER_HER, LETS_GO) if words in text), "")
        if not said or not names or me and me not in text.split(said, 1)[1]:
            continue
        name = max(names, key=len)
        if said == LETS_GO:
            after.pop(name, None)
        else:
            after[name] = now + HUNT
    if after or box.get("after_her"):
        box["after_her"] = after


def after_her(box, row):
    """Whether the chat said a moment ago that an animal of this name is after her."""
    return ((box or {}).get("after_her") or {}).get(str(row.get("name") or "").lower(), 0) > time.time()


def lets_her_be(box, row):
    """Whether an animal in sight is one that draws back from people, and nothing tells that it is after her."""
    return not any(word in f"{row.get('name')} {row.get('type')}".lower() for word in BOLD) and (box or {}).get("struck") != row.get("ref") and not (after_her(box, row) or is_coming(box, row) or has_bitten(box, row.get("ref")))


def is_coming(box, row):
    """Whether an animal in sight has come a good deal nearer since she looked last."""
    return bool(_notes(box).get(row.get("ref"), {}).get("coming"))


def came_for_her(box, ref):
    """One of them has bitten her: she stays away from it for longer."""
    if note_of_it := _notes(box).get(ref):
        note_of_it.update(angry=True, until=time.time() + ANGRY)


def has_bitten(box, ref):
    """Whether an animal has bitten her lately: she lets it no nearer than she can see it."""
    return bool(_notes(box).get(ref, {}).get("angry"))


def last_seen(box, ref):
    """The place (x, y, z, storey) where an animal was last seen, or None."""
    return _notes(box).get(ref, {}).get("at")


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
