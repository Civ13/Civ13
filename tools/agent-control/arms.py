"""What a wild animal costs Ada in a fight, by the weapon she has at hand, and which weapon that should be.

The numbers are the game's own: an animal's health, bite and pause (code/game/mob/living/simple_animal), a weapon's force and pause.
They held in test fights on a private land: with a stone axe a bear or an alligator got one bite in before it died, two wolves together
cost a quarter of her health and three of them more than half, while bare hands lost half of it to one wolf and all of it to two, or
to an alligator.
"""
import prerequisites

# Words in a weapon's name and the damage it does in a second, the first that fits.
WEAPONS = (("pickaxe", 21), ("battle axe", 30), ("hand axe", 40), ("hatchet", 50), ("adze", 50), ("axe", 50), ("machete", 76), ("gladius", 60),
           ("sword", 45), ("sarissa", 38), ("halberd", 37), ("pike", 35), ("dory", 34), ("spear", 31), ("mace", 30),
           ("sharpened flint", 24), ("sharpened stick", 23), ("spade", 12), ("shovel", 12), ("club", 10), ("knife", 7), ("dagger", 7))
FISTS = 4
# Named after a weapon without being one: parts, molds, and the sheaths and helms worn with them.
NOT_WEAPONS = ("head", "mold", "unfinished", "sheath", "scabbard", "holster", "helm", "training")
BETTER = 1.28  # times as hard a weapon must hit before she takes the time to change to it: an iron hatchet is not worth laying a hand axe down for
DRAW = 1.5  # seconds that takes
LATE = 0.3  # seconds by which an animal's next bite comes later than its pause
NEXT = 0.5  # seconds she needs to turn to the next one of several
WORN, SPENT = 20, 0.3  # percent of a weapon that is left when it may fall apart at the next blow or two, and what it counts for then

# Words in an animal's name: its health, what a bite costs, the seconds between two of them, and whether it is as fast as she is.
FOES = (("wolf", 80, 9, 3, True), ("jaguar", 45, 18, 3, True), ("panther", 45, 18, 3, True), ("lion", 75, 30, 3, True),
        ("sabertooth", 75, 33, 3, True), ("tiger", 75, 33, 3, True), ("bear", 160, 25, 4, False), ("alligator", 120, 25, 4, False),
        ("crocodile", 120, 25, 4, False))
LEFT, SPARED = 40, 60  # health she keeps in any fight she chooses, and in one with an animal she could run from
SHARE = 1 / 3  # of the health she has that a fight may cost her however little that is: no lone wolf is worth running from
ARMED = 20  # damage a second from which something counts as a weapon


def _name(row):
    return str(row.get("name") or "") if isinstance(row, dict) else str(row or "")


def power(name):
    """The damage something does in a second in her hand: 0 when it is no weapon."""
    name = str(name or "").lower()
    return 0 if any(word in name for word in NOT_WEAPONS) else next((hits for word, hits in WEAPONS if word in name), 0)


def strength(me, label):
    """The power of something she has, by the name it is carried under ("hand axe (in pack frame)"). One that is nearly worn out counts for little:
    chopping loosens the lashing of an axe, and in the next fight it would fall apart at the first blow."""
    name, _, place = str(label or "").partition(" (")
    bag = place[3:-1] if place.startswith("in ") else None
    left = [row["condition"] for row in me.get("items") or [] if isinstance(row, dict) and row.get("name") == name and row.get("in") == bag and prerequisites.number(row.get("condition"))]
    return power(name) * (SPENT if left and min(left) < WORN else 1)


def foe(row):
    """(health, bite, pause, fast) of an animal that goes for people and can be fought by hand, or None."""
    name = _name(row).lower()
    return next((numbers for word, *numbers in FOES if word in name), None)


def best(me, nearby=()):
    """(the damage in a second of the best weapon she has or that lies within her reach, whether it is in her working hand)."""
    active, other = ("left_hand", "right_hand") if me.get("active_hand") == "left" else ("right_hand", "left_hand")
    lying = [row for row in nearby if isinstance(row, dict) and row.get("item") and all(type(row.get(axis)) is int and abs(row[axis]) <= 1 for axis in ("dx", "dy"))]
    held = strength(me, _name(me.get(active)))
    rest = max([strength(me, _name(me.get(other))), *(strength(me, item) for item in me.get("carried") or []), *(power(_name(row)) for row in lying)])
    return (held, True) if rest <= held * BETTER else (rest, False)


def cost(me, nearby):
    """The health a fight with all the animals near her that go for people will cost, one after another."""
    hits, drawn = best(me, nearby)
    lost, clock = 0, 0 if drawn else DRAW
    for row in sorted(nearby, key=lambda row: max(abs(row.get("dx") or 0), abs(row.get("dy") or 0))):
        if not (numbers := foe(row)) or not row.get("mob") or row.get("stat") not in (None, 0):
            continue
        health, bite, pause, _ = numbers
        clock += health / max(hits, FISTS) + (NEXT if lost else 0)
        lost += bite * (1 + int(max(0, clock - LATE) / pause))
    return lost


def stands(me, nearby, row, barred=False):
    """Whether she had better fight an animal than run from it: when it is as fast as she is, or stands in her way (barred), and she comes off well."""
    numbers, health = foe(row), me.get("health")
    if not numbers or not (numbers[3] or barred) or not prerequisites.number(health) or best(me, nearby)[0] < ARMED:
        return False
    lost = cost(me, nearby)
    return health - lost >= (LEFT if numbers[3] else SPARED) or bool(numbers[3]) and lost <= health * SHARE
