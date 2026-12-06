"""Fetching things from storage: walk to the chest, rack or parts cabinet that holds an item, take it out with an
empty hand, and carry it to a bench (or keep it in hand for crafting).

The game lists what a container holds, as far as the character knows, under its "contents" in the observation
(code/modules/agent_control/agent_storage_fetch.dm); a plain click on one of those refs, next to the container and
with an empty active hand, takes it out. Pure functions only: no sockets, no model.
"""


def _words(name):
    """Lower-case words of a name without counts or plurals ("Gear sets (3)" -> ["gear", "set"])."""
    text = "".join(ch if ch.isalpha() or ch == " " else " " for ch in str(name or "").lower())
    return [word[:-1] if word.endswith("s") and len(word) > 3 else word for word in text.split()]


def matches(wanted, name):
    """True when every word of wanted appears in name ("gear set" matches "brass gear set")."""
    want, have = _words(wanted), _words(name)
    return bool(want) and all(word in have for word in want)


def _distance(row):
    try:
        return max(abs(int(row.get("dx"))), abs(int(row.get("dy"))))
    except (TypeError, ValueError):
        return 99


def find(rows, wanted):
    """(container row, inside row) for the nearest known container holding wanted, or (None, None)."""
    best = (None, None)
    for row in (rows or {}).values() if isinstance(rows, dict) else rows or ():
        if not isinstance(row, dict):
            continue
        for inside in row.get("contents") or ():
            if isinstance(inside, dict) and inside.get("ref") and matches(wanted, inside.get("name")):
                if best[0] is None or _distance(row) < _distance(best[0]):
                    best = (row, inside)
                break
    return best


def carried(self_state, wanted):
    """True when wanted is already in a hand, a pocket, a belt, a bag or worn."""
    names = [self_state.get("left_hand"), self_state.get("right_hand")]
    names = [item.get("name") if isinstance(item, dict) else item for item in names]
    names += [str(item).split(" (", 1)[0] for item in self_state.get("carried") or []]
    names += [str(item) for item in self_state.get("worn") or []]
    return any(matches(wanted, name) for name in names if name and name != "empty")


def plan(step, self_state, rows, free_active):
    """Steps for {"do": "fetch", "item": ..., "to": bench ref?}. Returns (steps, error).

    free_active(active, other) gives the steps that empty the active hand when both hands are full.
    """
    wanted = str(step.get("item", "")).strip()
    if not wanted:
        return [], "fetch needs the item's name"
    container, inside = find(rows, wanted)
    if container is None:
        return [], (f"no container you know of holds {wanted}: open nearby chests, baskets or parts cabinets to see "
                    "what they hold, or make it")
    left, right = self_state.get("left_hand"), self_state.get("right_hand")
    left = left.get("name") if isinstance(left, dict) else (left or "empty")
    right = right.get("name") if isinstance(right, dict) else (right or "empty")
    active, other = (left, right) if self_state.get("active_hand") == "left" else (right, left)
    steps = []
    if _distance(container) > 1:
        steps.append({"do": "go", "target": container["ref"]})
    if active != "empty":
        steps += free_active(active, other) if other != "empty" else [{"do": "swap_hand"}]
    if self_state.get("intent") not in (None, "help"):
        steps.append({"do": "intent", "intent": "help"})
    steps.append({"do": "click", "target": inside["ref"]})
    bench = step.get("to")
    if bench:
        # Carry it over and hold it out to the bench, as a player loads one.
        steps.append({"do": "go", "target": bench})
        steps.append({"do": "click", "target": bench})
    return steps, ""


def before_craft(step, self_state, rows, free_active):
    """Fetch steps for a craft whose material is in storage and not carried, or [] when none are needed."""
    wanted = str(step.get("material", "")).strip()
    if not wanted or carried(self_state, wanted):
        return []
    container, _inside = find(rows, wanted)
    if container is None:
        return []
    steps, error = plan({"item": wanted}, self_state, rows, free_active)
    return [] if error else steps
