"""Ada's needs, read from the same bars a player sees, in the style of a Sims motive panel.

Each need is a level from 0 (empty, act now) to 100 (fully satisfied). Urgency grows with the square of
what is missing, so a half-empty bar matters a little and a nearly empty one dominates; a need below its
critical level always beats routine work. The director (the language model) can scale any need's weight.
"""

NEEDS = ("safety", "health", "thirst", "hunger", "warmth", "relief", "energy", "hygiene", "social")

# Base weights: how much a need matters when it is empty. Health and warmth kill fastest, hygiene and social never do.
WEIGHTS = {"safety": 2.0, "health": 1.6, "thirst": 1.3, "hunger": 1.0, "warmth": 1.3, "relief": 0.7,
           "energy": 0.5, "hygiene": 0.4, "social": 0.3}
# Below this level a need is critical: its urgency is at least CRITICAL_URGENCY, above any work order.
CRITICAL = {"safety": 50, "health": 35, "thirst": 25, "hunger": 20, "warmth": 30, "relief": 15, "energy": 10,
            "hygiene": 0, "social": 0}
CRITICAL_URGENCY = 1.0
PRIORITY_RANGE = (0.0, 3.0)  # what the director may multiply a weight by

NORMAL_BODY = 310.0
COMFORT_LOW, COMFORT_HIGH = 300.0, 316.0  # Kelvin: no warmth need inside this band
FREEZE, BOIL = 260.0, 330.0  # Kelvin: warmth is empty at these
CLEAN = 250.0  # HYGIENE_LEVEL_CLEAN
BLADDER_FULL, BOWELS_FULL = 500.0, 550.0  # the game makes her wet or soil herself around these
SOCIAL_HOURS = 0.5  # hours alone before social is empty
# Hunger by the energy stored in the body, in kcal. An empty store starves her (code/modules/diet/calories.dm): a day's
# work fits into a full one, while the stomach is empty again 20 minutes after a meal.
STORE = ((0, 0), (2000, 15), (4000, 30), (8000, 50), (15000, 100))
EMPTY_STOMACH = 50  # the level an empty stomach counts as with enough in store: it only spoils the mood
NARROW = 3  # food groups of the four that run low before it is time for a meal: an hour later she would grow weak and slow, however much is in store
STOMACH_LOW = 15  # percent: more in it than this, and the next meal can wait
CLOSES = 15  # damage up to which a wound closes by itself (autoheal_cutoff in code/modules/organs/wound.dm)
POISONED = 10  # health that poison holds before a person feels it (mfd_sick_word in code/modules/mfd/personal_mfd.dm)
# In so much pain a person has little more than a minute on their feet, then falls again and again, and after two and a half minutes stays
# down (handle_shock in human_life.dm). Some 47 points of damage do it. Bandaged wounds close fast enough to end it, open ones never do.
UNBEARABLE = 80
FELLED = 10.0  # the level of her health while open wounds hurt that much: they are bandaged before anything else is done


def _number(value):
    return value if isinstance(value, (int, float)) and not isinstance(value, bool) else None


def _clamp(value):
    return max(0.0, min(100.0, float(value)))


def _ratio(value, most, default_most):
    value = _number(value)
    if value is None:
        return None
    most = _number(most) or default_most
    return _clamp(100.0 * value / most) if most > 0 else None


# The pool sizes the autopilot's fixed amounts were written for. A character with a larger pool (the
# survival workload raised them to max_water 500, max_nutrition 600) gets those amounts scaled to it.
BASE_POOLS = {"water": ("max_water", 350.0), "nutrition": ("max_nutrition", 400.0)}


def scaled(me, key, amount):
    """amount, written for the base pool of key ("water" or "nutrition"), scaled to this character's pool."""
    most_key, base = BASE_POOLS[key]
    most = _number((me or {}).get(most_key))
    return amount * most / base if most and most > 0 else amount


def hunger_level(me):
    """By the stored energy where the game reports it, else by the stomach."""
    stomach, store = _ratio(me.get("nutrition"), me.get("max_nutrition"), 400.0), _number(me.get("calories"))
    if store is None:
        if stomach is not None and stomach < 100 and me.get("calorie_reserve") in ("starving", "nearly spent"):
            return min(stomach, CRITICAL["hunger"] - 1)
        return stomach
    level = 100.0
    for (low, at_low), (high, at_high) in zip(STORE, STORE[1:]):
        if store < high:
            level = at_low + (at_high - at_low) * max(0.0, store - low) / (high - low)
            break
    diet = me.get("diet") if isinstance(me.get("diet"), dict) else {}
    if sum(word in ("low", "depleted") for word in diet.values()) >= NARROW and (stomach or 0) < STOMACH_LOW:
        level = min(level, EMPTY_STOMACH - 1)
    return level if stomach is None else min(level, EMPTY_STOMACH + stomach * (100 - EMPTY_STOMACH) / 100)


def hungry(me):
    """Whether finding food is worth her time: the stored energy runs down, or without a report of it, the stomach is far from full."""
    if _number(me.get("calories")) is not None:
        return hunger_level(me) < EMPTY_STOMACH
    stomach = _number(me.get("nutrition"))
    return stomach is not None and stomach < scaled(me, "nutrition", 250)


def warmth_level(body):
    body = _number(body)
    if body is None:
        return None
    if body < COMFORT_LOW:
        return _clamp(100.0 * (body - FREEZE) / (COMFORT_LOW - FREEZE))
    if body > COMFORT_HIGH:
        return _clamp(100.0 * (BOIL - body) / (BOIL - COMFORT_HIGH))
    return 100.0


def unclosed(row):
    """True for a wound (a row of the state's "wounds") that wants a bandage: too deep to close by itself, or with a cut artery.

    A small cut stops bleeding within seconds, closes without one and never festers. "open" is the game's own word for it, on a server that says it."""
    if row.get("artery_cut") and not row.get("bandaged"):
        return True
    if row.get("open") is not None:
        return bool(row["open"])
    return not row.get("bandaged") and (_number(row.get("damage")) or 0) > CLOSES


def pain(me):
    """The pain she is in, reckoned as the game does (updateshock in human_damage.dm) from what her state tells: wounds, loose bones and poison."""
    wounds = [row for row in me.get("wounds") or [] if isinstance(row, dict)]
    loose = sum(bool(row.get("broken")) and not row.get("splinted") for row in wounds)
    return 1.7 * sum(_number(row.get("damage")) or 0 for row in wounds) + 30 * loose + 0.7 * poison(me)


def is_down(me):
    """True while she lies there awake and nothing holds her but her own body: knocked over, stunned or overcome by pain."""
    return me.get("can_move") is False and not me.get("buckled") and me.get("stat") in (None, 0)


def poison(me):
    """How much of her health poison holds, which no rest gives back: what her wounds do not explain. 0 while she does not feel it."""
    health, most = _number(me.get("health")), _number(me.get("max_health")) or 100.0
    if health is None or me.get("feels") == "fine":
        return 0.0
    held = most - health - sum(_number(row.get("damage")) or 0 for row in me.get("wounds") or [] if isinstance(row, dict))
    return held if held >= POISONED else 0.0


def grave_illness(me):
    """The row of a grave illness she has (cholera, typhus, plague, malaria), or None."""
    row = me.get("illness")
    return row if isinstance(row, dict) and row.get("severe") else None


def health_level(me, rested=False):
    """How well she is, or with rested as if she had no poison in her: that part of her health no rest gives back."""
    health, most = _number(me.get("health")), _number(me.get("max_health")) or 100.0
    level = 100.0 if health is None else _clamp(100.0 * (health + (poison(me) if rested else 0)) / most)
    blood = _number(me.get("blood"))
    if blood is not None and blood > 0:
        level = min(level, _clamp(100.0 * (blood - 300.0) / 260.0))  # 560 is a full body; below about 300 is fatal
    wounds = [row for row in me.get("wounds") or [] if isinstance(row, dict)]
    gaping = [row for row in wounds if unclosed(row)]
    if gaping:
        level = min(level, FELLED if pain(me) >= UNBEARABLE else 30.0 if any(row.get("bleeding") for row in gaping) else 45.0)
    elif wounds:
        level = min(level, 80.0)
    if sick := grave_illness(me):
        remedy = _number(sick.get("remedy")) or 0
        level = min(level, 50.0 if remedy >= 3 else 20.0)
    return level


def hygiene_level(me):
    """How clean she is, or the dirtiest garment she wears. Fleas empty it: they come to filthy clothes, and some carry typhus."""
    level = _ratio(me.get("hygiene"), CLEAN, CLEAN)
    worn = me.get("worn_slots") if isinstance(me.get("worn_slots"), dict) else {}
    worn = [row for row in worn.values() if isinstance(row, dict)]
    dress = me.get("dress") if isinstance(me.get("dress"), dict) else {}
    if dress.get("fleas") or any(row.get("fleas") for row in worn):
        return 0.0
    dirt = max((_number(row.get("dirt")) or 0 for row in worn), default=0)
    return None if level is None else min(level, _clamp(100.0 - dirt))


def read(me, social_age=None, threatened=False):
    """Need levels (0-100) from a character_state row; needs the game did not report are left out."""
    me = me if isinstance(me, dict) else {}
    levels = {"safety": 0.0 if threatened else 100.0, "health": health_level(me)}
    levels["thirst"] = _ratio(me.get("water"), me.get("max_water"), 350.0)
    levels["hunger"] = hunger_level(me)
    levels["warmth"] = warmth_level(me.get("bodytemperature"))
    bladder, bowels = _number(me.get("bladder")), _number(me.get("bowels"))
    if bladder is not None or bowels is not None:
        levels["relief"] = min(_clamp(100.0 - 100.0 * (bladder or 0) / BLADDER_FULL),
                               _clamp(100.0 - 100.0 * (bowels or 0) / BOWELS_FULL))
    capacity = _number(me.get("stamina_capacity"))
    levels["energy"] = _ratio(me.get("stamina"), capacity if capacity and capacity > 0 else me.get("max_stamina"), 100.0)
    levels["hygiene"] = hygiene_level(me)
    if _number(social_age) is not None:
        levels["social"] = _clamp(100.0 - 100.0 * social_age / (SOCIAL_HOURS * 3600.0))
    return {name: round(level, 1) for name, level in levels.items() if level is not None}


def clamp_priority(value):
    value = _number(value)
    if value is None:
        return None
    low, high = PRIORITY_RANGE
    return max(low, min(high, float(value)))


def urgency(name, level, priorities=None):
    """How strongly a need pulls at her now: 0 when full, about its weight when empty, never under 1 when critical."""
    if level is None:
        return 0.0
    missing = (100.0 - level) / 100.0
    scale = (priorities or {}).get(name, 1.0)
    value = WEIGHTS.get(name, 0.5) * missing * missing * scale
    if level < CRITICAL.get(name, 0):  # even at priority 0: a critical need always beats work
        value = max(value, CRITICAL_URGENCY + missing)
    return round(value, 3)


def urgencies(levels, priorities=None):
    return {name: urgency(name, level, priorities) for name, level in levels.items()}


def most_urgent(levels, priorities=None):
    """(need, urgency) of the strongest pull, or ("", 0.0)."""
    ranked = sorted(urgencies(levels, priorities).items(), key=lambda pair: (-pair[1], NEEDS.index(pair[0]) if pair[0] in NEEDS else 99))
    return ranked[0] if ranked and ranked[0][1] > 0 else ("", 0.0)


def describe(levels, priorities=None):
    """One NEEDS line for the director: each need as a 0-100 level, the low ones flagged."""
    parts = []
    for name in NEEDS:
        if name not in levels:
            continue
        level = levels[name]
        flag = " CRITICAL" if level < CRITICAL.get(name, 0) else " low" if level < 50 else ""
        parts.append(f"{name} {round(level)}{flag}")
    scaled = {name: value for name, value in (priorities or {}).items() if value != 1.0}
    line = "NEEDS (0 empty, 100 full): " + ", ".join(parts)
    if scaled:
        line += " | your priorities: " + ", ".join(f"{name} x{value:g}" for name, value in sorted(scaled.items()))
    return line
