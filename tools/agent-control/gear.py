"""What Ada wears: clothes against cold, wet and dirt, armor, and the bags, belts and harnesses she carries things in.

The game tells what each kind of garment, armor, bag and holder does when worn (gear_sheet, kept in Sheet). This module weighs
whole outfits with that: a second layer on the same part of the body adds little, and heavy armor slows her. From it come

  the best she can wear of what she has   dress()   she changes, hangs on what hangs from clothes, and takes it off again
  what would help her most to make next   fetch()   maker.py makes it
  what is torn or dirty                   mend(), wash()

Plain steps from an observation, as in goods.py: DONE when there is nothing left to do, None when it cannot be done now.
prosperity.py lists these as jobs and counts what she wears, progress.py does them.
"""
import math
import time
from typing import NamedTuple

import goods
import maker
import prerequisites
import scripts
import study
import water as water_steps
import ways
from maker import click

DONE = scripts.DONE
SLOTS = ("uniform", "suit", "head", "shoes", "gloves", "back", "belt")  # in the order she puts things on
LAYERS = ("head", "suit", "uniform", "shoes", "gloves")  # as the game counts warmth
UNDRESS = ("suit", "gloves", "shoes", "head", "uniform")  # a suit comes off before what is under it
POCKETS = ("l_store", "r_store", "id")  # what these hold falls to the ground with the uniform
MOUTH = ("mask", "head", "suit", "uniform")  # where the game looks for what is in the way of a bite or a gulp
ASKED = 12  # kinds the game is asked about in one turn
# The share of the body's warmth each part loses (get_cold_protection() in the game), and of the blows it takes.
WARMTH = {"head": 0.3, "chest": 0.15, "groin": 0.15, "legs": 0.15, "arms": 0.15, "feet": 0.05, "hands": 0.05}
BLOWS = {"chest": 0.35, "head": 0.15, "groin": 0.15, "legs": 0.15, "arms": 0.15, "feet": 0.025, "hands": 0.025}
FIRST, SECOND = 0.8, 0.16  # what the first warm layer on a part keeps in, and every further one
WARM = 0.8  # the whole share kept in that will do for any winter
# How much blows, arrows and shots count, from this era on.
FIGHTS = ((6, (0.3, 0.1, 0.6)), (3, (0.4, 0.2, 0.4)), (0, (0.5, 0.3, 0.2)))
# The game takes all of these for full dress. The first are what she changes out of.
SCANT = ("loincloth", "skirt", "leaf", "leaves", "shendyt")
HALF = ("trousers", "braccae", "beggar", "prison", "slave", "rags", "punk", "nun ", "priest", "gown", "wedding", "pyjamas", "pimp")  # half a dress, or no working clothes
DATED = 0.05  # what a garment loses with each era that passes after the one that follows its own
CLOTHES, ARMOR, CARRY, SLOWNESS, BLINKERED = 1.2, 1.0, 0.6, 0.15, 0.05  # what an outfit is worth, and what it costs her
BAG, TOOLS, POUCHES, HOOKS = 28.0, 5.0, 48.0, 5  # room on her back, tools hung at hand, room in pouches and places to hang more that are plenty
HOLDERS = ("utility", "decor", "loop")  # how pouches, harnesses and loops hang from clothes
FIRST_OUTFIT = ("back", "uniform", "suit", "head", "shoes")  # the places she fills before she thinks of better pieces, and before she builds
DEAR = 40  # logs a first helmet, armor or pair of shoes may cost. A bag and something to wear are worth any work
RACKED = (ways.HATCHET, ways.PICKAXE, ways.SHOVEL, *ways.TOOLS.values())  # the tools a harness or a sheath should take
HABIT = 0.015  # how much better another piece must be before she changes
LEAST = 0.02  # gain below which nothing is made for it
WORTHWHILE = 1000  # logs of work a gain of 1 is worth in the first era, half as much more in each later one
TORN, MENDED = 0.3, 0.6  # a garment in worse shape is all but gone, or is mended while that can be done
FEELS = {"bitter": -20, "freezing": -5, "cold": 5, "cool": 14, "mild": 22, "warm": 30, "hot": 36}  # degrees C a word for the air stands for
TOO_COLD = ("bitter",)  # no weather to undress in for half a minute
MILD = 10  # degrees C in which she can do without a loincloth for a while
DAY = 7200  # seconds of a game day
TRIES, PAUSE = 3, 1800  # times one change is tried in vain, and the seconds that piece is left alone after that
AWAY = 60  # tiles she goes back for clothes she left lying
SCRUB, PATCH = 90, 30  # seconds she gives a wash, and a patch or an old garment torn into rags
HANDS_NEAR, HANDS_FAR = 8, 25  # tiles she goes to wash her hands: to water in sight, and to water she remembers
RINSE, UNWASHED = 5, 600  # water a hand takes from a mug, and the seconds she does without once she could not wash
REPACKED = 16  # things that go from the old bag into the new one in one turn
TEARS, WHOLE = 3, 600  # vain goes at tearing up a garment, and the seconds she then leaves it whole
RAGS = ways.RAGS
NAMES = {}  # what the game calls each kind it has told about


class Sheet:
    """What each kind of garment, armor, bag and holder does when worn. What is asked for here and not known yet the autopilot asks the game."""

    def __init__(self):
        self.rows, self.wanted, self.later = {}, {}, {}  # kinds to ask about: what she has and can make first, what a chapter would teach her later
        self.top, self.promised = None, (None, {})

    def get(self, kind, later=False):
        """The row of a kind, or None while it is not known. {} for what cannot be worn."""
        if kind not in self.rows:
            (self.later if later else self.wanted)[kind] = True
        return self.rows.get(kind)

    def ask(self):
        """The kinds to ask the game about this turn."""
        return list(dict(self.wanted, **self.later))[:ASKED]

    def learn(self, kinds, rows):
        """Take in the game's answer about these kinds."""
        for kind in kinds:
            row = rows.get(kind) or {}
            self.rows[kind] = dict(row, carries=_carries(row)) if row else {}
            self.wanted.pop(kind, None)
            self.later.pop(kind, None)
            if row:
                NAMES[kind] = row["name"]


def _carries(row):
    """(room for things of any kind, places for tools) in a bag, pouch or harness."""
    holds = row.get("holds") or {}
    only = holds.get("only") or []
    if only:
        takes = any((tool + "/").startswith(kind + "/") or kind.startswith(tool + "/") for tool in RACKED for kind in only)
        return 0, (holds.get("places") or 1) if takes else 0
    if holds.get("places") == 1:  # a loop or a cord
        return 0, 1
    return holds.get("space") or 0, 0


class Piece(NamedTuple):
    kind: str
    row: dict  # of the sheet
    shape: float = 1.0
    at: str = ""  # the slot it is worn in, or the slot of what it hangs from; "" for a piece she has but does not wear
    hung: bool = False  # it hangs from what she wears there
    thing: dict = {}  # as listed on her or in view
    first: int = 0  # the era it comes from


class Outfit(NamedTuple):
    worn: dict  # slot -> Piece
    hung: tuple = ()  # (Piece, the slot of what it hangs from)


# What an outfit is worth ----------------------------------------------------------------------------------------


def _sound(piece):
    return piece.shape > TORN


def _scant(piece):
    """True for a loincloth, a leaf skirt and the like, which the game takes for clothes."""
    return any(word in piece.row["name"].lower() for word in SCANT)


def _dressed(piece, era):
    """How well a uniform dresses her, 0 to 1."""
    if not piece:
        return 0.0
    name = piece.row["name"].lower()
    much = 0.1 if _scant(piece) else 0.4 if any(word in name for word in HALF) else 1.0
    return much * (1.0 if _sound(piece) else 0.3) * max(0.8, 1 - DATED * max(0, era - piece.first - 1))


def warmth(outfit, cold):
    """The share of her warmth an outfit keeps in at so many degrees C, 0 to 0.9."""
    covered, kept = set(), 0.0
    for slot in LAYERS:
        if piece := outfit.worn.get(slot):
            warm = set()
            for row in [piece.row] + [hung.row for hung, on in outfit.hung if on == slot]:
                if "warms" in row and row["warm_to"] <= cold:
                    warm.update(row["warms"])
            kept += sum(WARMTH.get(part, 0) * (SECOND if part in covered else FIRST) for part in warm)
            covered |= warm
    return min(0.9, kept)


def _armor(outfit, era):
    """How much of a blow, an arrow or a shot an outfit holds off, 0 to 1."""
    mix = next(shares for since, shares in FIGHTS if era >= since)
    whole = 0.0
    for part, share in BLOWS.items():
        rows = [piece.row for piece in outfit.worn.values() if piece and _sound(piece) and part in piece.row.get("covers", ())]
        rows += [hung.row for hung, on in outfit.hung if part in hung.row.get("covers", ()) and part in outfit.worn[on].row.get("covers", ())]
        off = [min(100, sum(row.get("armor", {}).get(kind, 0) for row in rows)) for kind in ("melee", "arrow", "gun")]
        whole += share * sum(each * much for each, much in zip(mix, off)) / 100
    return whole


def _carrying(outfit):
    """How much she can carry on her, 0 to 1: a bag, tools hung at hand, small things in pouches, and places to hang more."""
    back, belt = outfit.worn.get("back"), outfit.worn.get("belt")
    small, tools = 0, 0 if belt and "loop" not in belt.row.get("takes", ()) else 1  # an axe goes into the belt slot, or into a loop on the belt
    for piece in [piece for slot, piece in outfit.worn.items() if piece and slot != "back"] + [hung for hung, _ in outfit.hung]:
        room, places = piece.row["carries"]
        small, tools = small + room, tools + places
    hooks = sum((1 if way in piece.row.get("takes_one", ()) else 2) for piece in outfit.worn.values() if piece for way in HOLDERS if way in piece.row.get("takes", ()))
    hooks -= sum(_hangs(hung.row) in HOLDERS for hung, _ in outfit.hung)
    share = lambda much, plenty: max(0.0, min(1.0, much / plenty))  # noqa: E731
    return 0.6 * share(back.row["carries"][0] if back else 0, BAG) + 0.2 * share(tools, TOOLS) + 0.15 * share(small, POUCHES) + 0.05 * share(hooks, HOOKS)


def weigh(outfit, cold, era):
    """(clothes, armor, carrying), each 0 to 1."""
    rows = [piece.row for piece in outfit.worn.values() if piece] + [hung.row for hung, _ in outfit.hung]
    kept_off = lambda kind: 1 - math.prod(1 - min(95, row.get(kind, 0)) / 100 for row in rows)  # noqa: E731
    shoes = outfit.worn.get("shoes")
    clothes = 0.35 * _dressed(outfit.worn.get("uniform"), era) + 0.2 * (0 if not shoes else 1 if _sound(shoes) else 0.3)
    clothes += 0.3 * min(1.0, warmth(outfit, cold) / WARM) + 0.1 * kept_off("rain") + 0.03 * kept_off("wind") + 0.02 * kept_off("sun")
    return clothes, _armor(outfit, era), _carrying(outfit)


def worth(outfit, cold, era):
    clothes, armor, carrying = weigh(outfit, cold, era)
    rows = [piece.row for piece in outfit.worn.values() if piece] + [hung.row for hung, _ in outfit.hung]
    slow = max(0.0, sum(row.get("slow", 0) for row in rows))
    return CLOTHES * clothes + ARMOR * armor + CARRY * carrying - SLOWNESS * slow - BLINKERED * any(row.get("narrow") for row in rows)


# Outfits --------------------------------------------------------------------------------------------------------


def _hangs(row):
    """What a piece hangs from clothes as, or ""."""
    return row.get("hangs") or ("cape" if row.get("cape") else "")


def takes(outfit, slot, piece):
    """True when the garment in a slot still takes a piece that hangs from it."""
    garment, way = outfit.worn.get(slot), _hangs(piece.row)
    if not garment or not way or way not in garment.row.get("takes", ()):
        return False
    same = sum(_hangs(hung.row) == way for hung, on in outfit.hung if on == slot or way == "cape")  # one cape is enough
    return same < (1 if way in garment.row.get("takes_one", ()) or way == "cape" else 2)


def hang(outfit, piece, cold, era):
    """The outfit with a piece hung where it does most, or None."""
    fits = [slot for slot in ("uniform", "suit", "belt") if takes(outfit, slot, piece)]
    found = [Outfit(outfit.worn, outfit.hung + ((piece, slot),)) for slot in fits]
    return max(found, key=lambda one: worth(one, cold, era) + (HABIT / 2 if piece.hung and one.hung[-1][1] == piece.at else 0), default=None)


def put_on(outfit, slot, piece):
    """The outfit with another piece in a slot. What hung from the old one goes onto the new one as far as that takes it."""
    bare = Outfit(dict(outfit.worn, **{slot: piece}), tuple(pair for pair in outfit.hung if pair[1] != slot))
    for hung, on in outfit.hung:
        if on == slot and takes(bare, slot, hung):
            bare = Outfit(bare.worn, bare.hung + ((hung, slot),))
    return bare


def _shuts(row):
    """True for what covers the face when worn: the game refuses every bite and gulp until it is off."""
    return "face" in (row or {}).get("covers", ())


def places(piece):
    """The slots a piece can be worn in. She leaves a coat, which is no wear for indoors, and a closed helmet, which has to come off for every meal."""
    left = piece.row.get("coat") or _shuts(piece.row) or _hangs(piece.row) == "cape"
    return [] if left else [slot for slot in piece.row.get("slots", ()) if slot in SLOTS]


def best(pieces, cold, era):
    """The outfit of these pieces that is worth most. What she wears already stays unless another is clearly better."""
    outfit = Outfit({})
    for _ in range(2):
        for slot in SLOTS:
            used = [id(piece) for other, piece in outfit.worn.items() if other != slot]
            fits = [piece for piece in pieces if slot in places(piece) and id(piece) not in used]
            outfit = max([put_on(outfit, slot, piece) for piece in fits] + [put_on(outfit, slot, None)],
                         key=lambda one: worth(one, cold, era) + (HABIT if one.worn[slot] and one.worn[slot].at == slot and not one.worn[slot].hung else 0))
    used = [id(piece) for piece in outfit.worn.values()]
    hanging = [piece for piece in pieces if _hangs(piece.row) and id(piece) not in used]
    while hanging:
        now = worth(outfit, cold, era)
        found = [(worth(more, cold, era) - now + (HABIT / 2 if piece.hung else 0), index, more)
                 for index, piece in enumerate(hanging) if (more := hang(outfit, piece, cold, era))]
        gain, index, more = max(found, key=lambda one: one[0], default=(0, 0, None))
        if gain <= 0.004:
            break
        outfit = more
        hanging.pop(index)
    return outfit


# What she has ---------------------------------------------------------------------------------------------------


def memo(sit):
    """What she keeps in mind about her clothes."""
    return goods.memo(sit).setdefault("gear", {})


def sheet_of(sit):
    """The game's sheet, or None when this game or this observation has none."""
    sheet = getattr(sit.kit, "sheet", None)
    return sheet if sheet is not None and isinstance(sit.me.get("dress"), dict) else None


def _worn_rows(sit):
    """{slot: the row of what she wears there}."""
    return {slot: row for slot, row in prerequisites.fields(sit.me, "worn_slots").items() if isinstance(row, dict)}


def _wearable(kind):
    return str(kind or "").startswith((ways.CLOTHING, ways.STORAGE))


def _pieces(sit, works, sheet):
    """([what she wears and has], True when the game has told about all of it)."""
    found, whole = [], True
    left_out = {kind for kind, until in memo(sit).get("no", {}).items() if until > time.time()} | study.shown(sit)

    def add(thing, at="", hung=False):
        nonlocal whole
        kind = str(thing.get("type") or "")
        if not _wearable(kind):
            return
        row = sheet.get(kind)
        if row is None:
            whole = False
        elif row and (at or kind not in left_out):  # what she failed to put on is no choice for now, nor what the bench has yet to look at
            found.append(Piece(kind, row, goods.shape(thing), at, hung, thing, _since(works, kind)))

    for slot, thing in _worn_rows(sit).items():
        if slot in SLOTS:
            add(thing, slot)
            for hung in thing.get("accessories") or []:
                add(hung, slot, True)
    for thing in [hand for hand in works.hands if hand] + works.bag:
        add(thing)
    for thing in works.loose:
        if scripts._distance(thing) <= maker.SEEN:
            add(thing)
    if works.shop and scripts.away(works.here, works.shop) > maker.SEEN:
        for row in works.memo.get("stock") or []:
            add({"type": row[0], "name": row[1], "condition": row[3] if len(row) > 3 else None, "stock": True})
    return found, whole


def _since(works, kind):
    """The era a kind comes from."""
    return min((way.since for way in works.ways.by_key.get(kind, ())), default=0)


def air(sit):
    """What the air feels like to her, in degrees C: as a thermometer of hers says, or as the word for it stands for."""
    felt = sit.me["dress"].get("degrees")
    return felt if prerequisites.number(felt) else FEELS.get(sit.me["dress"].get("feel"), 14)


def coldest(sit):
    """The coldest the air has felt to her within a game day, and never warmer than frost: winter comes round soon enough."""
    felt, state = air(sit), memo(sit)
    kept, at = state.get("cold") or [felt, 0]
    if felt <= kept or time.time() - at > DAY:
        kept, at = felt, time.time()
        state["cold"] = [kept, round(at)]
    return min(0, kept)


class Plan(NamedTuple):
    worn: Outfit  # what she wears
    best: Outfit  # the best of what she has
    pieces: list
    whole: bool  # False while the game has yet to tell about something she has
    gear: dict  # the sheet's rows
    next: str = ""  # the kind to make next
    price: float = 0.0
    pressing: bool = False  # True when it fills a place of her first outfit
    shares: dict = {}  # clothes, armor and carrying, each against the best she could come by here


def look(sit):
    """This turn's plan for what she wears, or None when the game tells nothing about gear."""
    sheet = sheet_of(sit)
    if sheet is None:
        return None
    if getattr(sit, "gear", None) is None:
        works, cold = maker.works(sit), coldest(sit)
        pieces, whole = _pieces(sit, works, sheet)
        now = Outfit({piece.at: piece for piece in pieces if piece.at and not piece.hung})
        now = Outfit(now.worn, tuple((piece, piece.at) for piece in pieces if piece.hung and piece.at in now.worn))
        top = best(pieces, cold, works.era)
        sit.gear = Plan(now, top, pieces, whole, sheet.rows, *_next(sit, works, sheet, top, cold), _shares(sit, works, sheet, now, top, cold))
    return sit.gear


def _taught(works):
    """{chapter: the kinds to wear or carry things in that it teaches to make by hand}, "" for what everyone knows."""
    if not hasattr(works.ways, "wearables"):
        works.ways.wearables = {}
        for kind, made in works.ways.by_key.items():
            for way in made if _wearable(kind) else ():
                if way.how == "craft":
                    works.ways.wearables.setdefault(way.chapter, {})[kind] = True
    return works.ways.wearables


def wearables(works):
    """The kinds she could wear that her chapters and this land's era let her make."""
    return [kind for kind in dict.fromkeys(kind for chapter in ("", *sorted(works.known)) for kind in _taught(works).get(chapter, ())) if works.could(kind)]


def gain(outfit, piece, cold, era):
    """(what an outfit is worth with one more piece where that does most, the outfit), or (0, None) when there is no place for it."""
    if _hangs(piece.row):
        found = [hang(outfit, piece, cold, era)]
    else:
        found = [put_on(outfit, slot, piece) for slot in places(piece)]
    return max(((worth(one, cold, era), one) for one in found if one), key=lambda pair: pair[0], default=(0, None))


def _offers(sit, works, sheet, outfit, cold):
    """([(gain, price, kind, the outfit with it)] of what she could make and would be better off with, True when the game has told about all of it)."""
    now, out, whole, pays = worth(outfit, cold, works.era), [], True, WORTHWHILE * (1 + works.era / 2)
    for kind in wearables(works):
        row = sheet.get(kind)
        whole = whole and row is not None
        if not row or goods.given_up(sit, "wear:" + kind):
            continue
        value, more = gain(outfit, Piece(kind, row, first=_since(works, kind)), cold, works.era)
        if more and value - now >= LEAST and (price := works.price(kind)) is not None and price <= pays * (value - now):
            out.append((value - now, price, kind, more))
    return out, whole


def promise(sit, chapter):
    """How much better off she would be with the best piece for each place that a chapter teaches, as far as the game has told about them."""
    plan, sheet, works = look(sit), sheet_of(sit), maker.works(sit)
    if not plan:
        return 0.0
    asked = _signs(works, plan.best)
    if sheet.promised[0] != asked:
        sheet.promised = asked, {}
    if chapter not in sheet.promised[1]:
        cold, found, whole = coldest(sit), {}, True
        now = worth(plan.best, cold, works.era)
        for kind in _taught(works).get(chapter, ()):
            if works.could(kind) or not works.ways.could(kind, works.known, works.era, chapter):
                continue
            row = sheet.get(kind, later=True)
            whole = whole and row is not None
            if row:
                piece = Piece(kind, row, first=_since(works, kind))
                place = _hangs(row) or next(iter(places(piece)), "")
                found[place] = max(found.get(place, 0), gain(plan.best, piece, cold, works.era)[0] - now)
        total = sum(more for more in found.values() if more >= LEAST)
        if not whole:
            return total
        sheet.promised[1][chapter] = total
    return sheet.promised[1][chapter]


def _signs(works, outfit):
    """What a weighing of what she could come by rests on, to tell when it has to be done again."""
    worn = [piece for piece in outfit.worn.values() if piece] + [hung for hung, _ in outfit.hung]
    return works.known, works.era, tuple(f"{piece.kind}{piece.shape:.1f}" for piece in worn)


def _lacks(outfit, slot):
    """True while a place of her first outfit is empty, or holds a loincloth where a dress belongs."""
    piece = outfit.worn.get(slot)
    return not piece or slot == "uniform" and _scant(piece)


def _next(sit, works, sheet, outfit, cold):
    """(the kind to make next, its price, whether it is pressing): the most gain for the least work, first a bag, then what else her
    first outfit lacks. ("", 0, False) for none."""
    state, (offers, whole) = memo(sit), _offers(sit, works, sheet, outfit, cold)
    if not whole or not offers:  # better ones may still turn up
        return "", 0.0, False
    empty = [slot for slot in FIRST_OUTFIT if _lacks(outfit, slot)]
    first = [offer for offer in offers if any(not _lacks(offer[3], slot) and (slot in ("back", "uniform") or offer[1] <= DEAR) for slot in empty)]
    bags = [offer for offer in first if "back" in empty and not _lacks(offer[3], "back")]
    offers = bags or first or offers
    chosen = next((offer for offer in offers if offer[2] == state.get("next")), None)
    top = max(offers, key=lambda offer: (offer[0] / (offer[1] + 2), offer[2]))
    if not chosen or top[0] / (top[1] + 2) > maker.FAITH * chosen[0] / (chosen[1] + 2):
        chosen = top
    state["next"] = chosen[2]
    return chosen[2], chosen[1], bool(first)


def _shares(sit, works, sheet, now, top, cold):
    """What she wears against the best she could come by here: {"clothes", "armor", "carry": 0 to 1}."""
    asked, has = (*_signs(works, top), cold), weigh(now, cold, works.era)
    if sheet.top and sheet.top[0] == asked:  # what she could come by changes seldom, and takes long to weigh
        could = sheet.top[1]
    else:
        ideal = top
        for _ in range(2 * len(SLOTS)):
            offers, whole = _offers(sit, works, sheet, ideal, cold)
            if not whole or not offers:
                break
            ideal = max(offers, key=lambda offer: (offer[0], offer[2]))[3]
        could = weigh(ideal, cold, works.era)
        sheet.top = (asked, could) if whole else None
    return {name: min(1.0, mine / most) if most > 0 else 1.0 for name, mine, most in zip(("clothes", "armor", "carry"), has, could)}


# Changing -------------------------------------------------------------------------------------------------------


def changes(sit, plan):
    """What there is to do to get from what she wears to the best she has, in her order: [(what, slot, piece)].

    What hangs from a garment that is changed goes along with it, so only the rest is taken off or hung by itself."""
    now, then, left_out = plan.worn, plan.best, memo(sit).get("no", {})
    goes = {id(hung): on for hung, on in then.hung}
    new = [slot for slot in SLOTS if then.worn.get(slot) is not now.worn.get(slot)]
    wanted = [(_hangs(hung.row), on) for hung, on in then.hung if not hung.hung or hung.at != on]
    todo = [("take off", on, hung) for hung, on in now.hung
            if goes.get(id(hung), on) != on or id(hung) not in goes and on not in new and (_hangs(hung.row), on) in wanted]
    todo += [("put on", slot, then.worn[slot]) if then.worn.get(slot) else ("bare", slot, now.worn[slot]) for slot in new]
    todo += [("hang", on, hung) for hung, on in then.hung if not (hung.hung and hung.at == on)]
    return [change for change in todo if left_out.get(change[2].kind, 0) <= time.time()]


def due(sit, plan):
    """True when she has something better to wear, or clothes of hers lie where she was called away from them."""
    return bool(memo(sit).get("left")) or plan.whole and bool(changes(sit, plan))


def dress(sit):
    """The next step towards the best of what she has, one piece at a time: DONE once she wears it."""
    works, state = maker.works(sit), memo(sit)
    if left := state.get("left"):  # she was called away while she changed
        step = works.walk(tuple(left), 1) if left[2] == works.here[2] and scripts.away(works.here, tuple(left)) <= AWAY else DONE
        if step not in (DONE, None):
            return step
        state.pop("left")
    plan = look(sit)
    todo = changes(sit, plan) if plan and plan.whole else []
    if not todo:
        return DONE
    what, slot, piece = todo[0]
    if what in ("put on", "hang") and (step := _to_hand(works, piece)) != DONE:
        return step or _give_up(sit, piece)
    tries = state["tried"] = {name: count for name, count in state.get("tried", {}).items() if name == f"{what} {piece.kind}"}
    tries[f"{what} {piece.kind}"] = tries.get(f"{what} {piece.kind}", 0) + 1
    if tries[f"{what} {piece.kind}"] > TRIES:
        return _give_up(sit, piece)
    name = piece.row["name"]
    if what == "hang":
        hands = maker.Hands(works)
        hands.take(piece.thing)
        return works.work(hands.use_up(click(plan.worn.worn[slot].thing["ref"])), f"hang the {name} on") or _give_up(sit, piece)
    if what == "take off":
        hands = maker.Hands(works).empty().do(_unhang(plan, slot, piece)).do({"do": "drop"})
        return works.work(hands, f"take the {name} off") or _give_up(sit, piece)
    old = plan.worn.worn.get(slot)
    if what == "put on" and old and slot in ("back", "belt") and (rows := [row for row in works.bag if row.get("in") == old.thing.get("name")]):
        return works.work(_repack(works, rows, piece), f"move her things into the {name}", patience=PATCH) or _give_up(sit, piece)
    state["left"] = list(works.here)
    return works.work(_change(sit, plan, slot, piece if what == "put on" else None), f"put on the {name}" if what == "put on" else f"take off the {name}") or _give_up(sit, piece)


def bare_mouth(sit):
    """The step that takes off what covers her mouth, or None while nothing does. In a closed helmet she would starve and die of thirst beside her well."""
    sheet = sheet_of(sit)
    for slot, thing in _worn_rows(sit).items() if sheet else ():
        if slot in MOUTH and _wearable(thing.get("type")) and _shuts(sheet.get(thing["type"])):
            works = maker.works(sit)
            return works.work(maker.Hands(works).empty().steps + _off(thing), f"take off the {thing.get('name')} to eat and drink")
    return None


def _give_up(sit, piece):
    """This piece will not go on or come off: leave it alone for a while and look at the rest."""
    memo(sit).setdefault("no", {})[piece.kind] = time.time() + PAUSE
    memo(sit).pop("tried", None)
    sit.gear = None
    return dress(sit)


def _to_hand(works, piece):
    """DONE once a piece is on her, in a hand or within reach, else the step towards that.

    What is in her bag is laid out first: only there it can be told from another like it."""
    thing = piece.thing
    if piece.at or thing.get("ref") and any(hand and hand.get("ref") == thing["ref"] for hand in works.hands):
        return DONE
    if thing.get("stock"):
        return works.walk(works.shop)
    if not thing.get("ref"):
        return works.work(maker.Hands(works).empty().do({"do": "take", "item": piece.kind}).use_up({"do": "drop"}), f"get out the {piece.row['name']}")
    place = works.place(thing)
    return DONE if works.reaches(works.here, place) else works.walk(place, 1 if works.off(thing, works.here) > 1 else 0)


def _off(thing):
    """The steps that take what she wears, or what is in it, off and lay it down."""
    return [{"do": "take", "item": thing["ref"]}, {"do": "drop"}]


def _on(thing, slot):
    """The steps that pick a garment up and put it on."""
    return [click(thing["ref"]), {"do": "equip", "slot": slot}]


def _back(sit, slots):
    """The steps for what falls to the ground with these garments: the pockets' things go back to where there is room."""
    rows = _worn_rows(sit)
    kept = [rows[pocket] for pocket in POCKETS if pocket in rows] if "uniform" in slots else []
    return [dict(step, soft=True) for thing in kept for step in (click(thing["ref"]), {"do": "equip"})]


def _unhang(plan, slot, piece, more=True):
    """The step that takes what hangs from a garment into her hand. The game asks which one when several do."""
    several = more and sum(on == slot for _, on in plan.worn.hung) > 1
    return dict({"do": "verb", "name": "Remove Accessory", "target": plan.worn.worn[slot].thing["ref"]}, **({"choose": piece.thing.get("name")} if several else {}))


def _change(sit, plan, slot, piece):
    """The steps that put a piece on in place of what she wears there, or only take that off when piece is None.

    A suit comes off first when it covers what is under it, and what hung from the old garment goes over to the new one."""
    works, now, rows = maker.works(sit), plan.worn, _worn_rows(sit)
    old, suit = now.worn.get(slot), now.worn.get("suit")
    over = suit if slot in ("uniform", "gloves") and suit and set(suit.row.get("covers", ())) & set((piece or old).row.get("covers", ())) else None
    hands = maker.Hands(works)
    if piece and piece.thing["ref"] in [hand.get("ref") for hand in works.hands if hand]:
        hands.take(piece.thing)
        hands.use_up({"do": "drop"})
    held = hands.active if hands.active and hands.other else None  # it gives way, and is taken up again
    gone = [hand for hand in works.hands if isinstance(hand, dict)]
    hands.empty()
    steps, after = _off(over.thing) if over else [], []
    if piece and slot in ("belt", "back") and hands.steps and hands.steps[-1] == {"do": "equip"}:  # the tool she puts away could hang where this piece goes
        tool = next((row for row in gone if row is not hands.active and row is not hands.other and row.get("ref") != piece.thing["ref"]), None)
        if tool and tool.get("ref"):
            hands.steps[-1] = {"do": "drop"}
            after += [click(tool["ref"]), {"do": "equip"}]
    if piece and slot in ("belt", "back") and not old and slot in rows:  # a tool hangs there: it goes into the new belt or bag
        steps += _off(rows[slot])
        after += [click(rows[slot]["ref"]), {"do": "equip"}]
    goes = {id(hung): on for hung, on in plan.best.hung}
    hanging = [hung for hung, on in now.hung if on == slot]
    for hung in list(hanging):
        if piece and goes.get(id(hung)) == slot:
            steps += [_unhang(plan, slot, hung, len(hanging) > 1), {"do": "drop"}]
            after += [click(hung.thing["ref"]), click(piece.thing["ref"])]
            hanging.remove(hung)
    for hung in hanging:  # it stays on the old one, but what is in it is hers
        for thing in hung.thing.get("contents") or []:
            steps += _off(thing)
    steps += _off(old.thing) if old else []
    steps += _on(piece.thing, slot) if piece else []
    steps += _on(over.thing, "suit") if over else []
    after = _back(sit, [slot] if old else []) + [dict(step, soft=True) for step in after]
    if held and not works.at_shop and held.get("ref"):
        after.append(dict(click(held["ref"]), soft=True))
    return hands.steps + steps + after


def _repack(works, rows, bag):
    """What is in the old bag goes into the new one, which stands on the ground meanwhile."""
    hands = maker.Hands(works)
    if bag.thing["ref"] in [hand.get("ref") for hand in works.hands if hand]:
        hands.take(bag.thing)
        hands.use_up({"do": "drop"})
    hands.empty()
    for row in rows[:REPACKED]:
        for step in ({"do": "take", "item": row.get("type")}, click(bag.thing["ref"]), {"do": "drop"}):  # what does not fit stays beside it
            hands.do(dict(step, soft=True))
    return hands


# Making, mending and washing --------------------------------------------------------------------------------------


def fetch(sit, kind):
    """The next step towards one more piece of a kind: DONE when she has a sound one that she does not wear yet."""
    works, plan = maker.works(sit), look(sit)
    if plan and any(piece.kind == kind and not piece.at and _sound(piece) for piece in plan.pieces):
        return DONE
    return None if memo(sit).get("no", {}).get(kind, 0) > time.time() else works.get(kind, works.have(kind) + 1)


def called(kind):
    """What to call one of a kind: "a tribal robe", "sandals"."""
    name = NAMES.get(kind) or kind.rsplit("/", 1)[-1].replace("_", " ")
    return name if name.endswith("s") and not name.endswith("ss") else f"a{'n' if name[0].lower() in 'aeiou' else ''} {name}"


def torn(plan):
    """What she wears that is in the worst shape and can be patched, or None."""
    return min((piece for piece in plan.worn.worn.values() if piece and piece.row.get("patched") and piece.shape < MENDED), key=lambda piece: piece.shape, default=None)


def mend(sit):
    """The next step towards sound clothes: a rag or a piece of cloth sewn on where they are torn."""
    works, plan = maker.works(sit), look(sit)
    piece = torn(plan) if plan else None
    if not piece:
        return DONE
    for stuff in (RAGS, ways.CLOTH, ways.WOOLCLOTH):
        if works.at_hand(stuff):
            hands = maker.Hands(works)
            if not works.grip(hands, stuff):
                return works.work(hands, "get the cloth out")
            return works.work(hands.do(click(piece.thing["ref"])), f"patch the {piece.row['name']}", patience=PATCH)
    for stuff in (RAGS, ways.CLOTH, ways.WOOLCLOTH):
        if works.have(stuff):
            return works.load([(stuff, 1)])
    old = spare(sit)
    return (tear(sit, old) if old else None) or works.get(ways.CLOTH)


def spare(sit, strip=False, wound=False):
    """An old garment of hers that is good for rags, or None. For a wound, unless it is cold, also the loincloth or the like she wears.

    With strip also one of the best she has, and last of all what she wears."""
    plan, vain, now = look(sit), memo(sit).get("whole", {}), time.time()
    wears = {id(piece) for piece in plan.best.worn.values()} if plan else ()
    scant = bool(plan) and wound and air(sit) >= MILD
    old = [one for one in (plan.pieces if plan else ()) if one.row.get("patched") and "uniform" in one.row.get("slots", ())
           and (strip or scant and _scant(one) or not one.at and id(one) not in wears) and not (vain.get(one.kind) or [0, 0])[1] > now]
    return min(old, key=lambda one: (id(one) in wears, bool(one.at)), default=None)


def tear(sit, old):
    """The next step towards rags from a garment of hers."""
    works, name = maker.works(sit), old.row["name"]
    if old.at:
        return works.work(_change(sit, look(sit), old.at, None), f"take off the {name} to tear it up")
    if (step := _to_hand(works, old)) != DONE:
        return step
    # It is gone once it is torn. One that is still there after a few goes is left whole: the game says nothing when it won't do.
    vain, now, ref = memo(sit).setdefault("whole", {}), time.time(), old.thing.get("ref")
    goes, last, which = vain.get(old.kind) or [0, 0, None]
    goes = goes + 1 if which == ref and now - last < WHOLE else 1
    vain[old.kind] = [0, now + WHOLE, ref] if goes > TEARS else [goes, now, ref]
    if goes > TEARS:
        return None
    hands = maker.Hands(works)
    hands.take(old.thing)
    return works.work(hands.use_up({"do": "use", "alternate": True}), f"tear the {name} into rags", patience=PATCH)


def wash(sit):
    """A routine of hers (routines.py): undress beside fresh water, wash every garment and herself, and dress again. None when that cannot be done now."""
    dress_row = sit.me.get("dress")
    if not isinstance(dress_row, dict) or dress_row.get("feel") in TOO_COLD or sit.levels.get("safety", 100) < 100:
        return None
    works, rows = maker.works(sit), _worn_rows(sit)
    water = sit.nearest(sit.kit.skill_targets["drink"][0])
    if not water:
        return scripts.to_water(sit)
    place = works.place(water)
    if scripts.away(works.here, place) != 1 or not works.reaches(works.here, place):
        bank = [(place[0] + dx, place[1] + dy) for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)) if works.is_open(place[0] + dx, place[1] + dy) and not _wet(sit, works, (place[0] + dx, place[1] + dy))]
        return works.travel(*min(bank, key=lambda tile: works._steps_to(tile))) if bank else None
    worn = [slot for slot in UNDRESS if slot in rows]
    hands = maker.Hands(works)
    held = hands.active if hands.active and hands.other else None
    hands.empty()
    steps = [step for slot in worn for step in (_off(rows[slot])[0], click(water["ref"]), {"do": "drop"})]
    steps.append(click(water["ref"], zone="chest"))  # from there it goes on by itself over all that is bare
    steps += [step for slot in reversed(worn) for step in _on(rows[slot], slot)] + _back(sit, worn)
    if held and held.get("ref"):
        steps.append(dict(click(held["ref"]), soft=True))
    memo(sit)["left"] = list(works.here)
    return works.work(hands.steps + steps, "wash herself and her clothes", patience=SCRUB)


def clean_hands(sit):
    """The next step towards clean hands, which she wants before a meal: dung, waste and blood on them poison it. None once they are clean, or when no water is near."""
    if not prerequisites.flag(sit.me.get("dirty_hands")):
        return None
    notes, works, free = memo(sit), maker.works(sit), sit.levels.get("safety", 100) >= 100  # with a beast about she stays where she is
    dry = notes.get("unwashed")
    if isinstance(dry, list) and dry[0] > time.time() and scripts.away(works.here, tuple(dry[1:])) <= HANDS_NEAR:
        return None  # a moment ago there was no water hereabouts
    source = sit.nearest(sit.kit.skill_targets["drink"][0]) if free else None
    if source and scripts._distance(source) > HANDS_NEAR:
        source = None
    if source and not water_steps.too_deep(source):
        step = works.beside(works.place(source))
        if step == DONE:
            step = works.work(maker.Hands(works).empty().do(click(source["ref"], zone="r_hand")), "wash her hands", patience=SCRUB)
    else:
        step = _rinse(works) or _draw(sit, source)
        far = scripts.known_water(sit) if step is None and free else None
        if far and scripts.away(works.here, far) <= HANDS_FAR:
            step = scripts.to_water(sit)
    if step is None and free:
        notes["unwashed"] = [time.time() + UNWASHED, *works.here]
    return step


def _rinse(works):
    """Her hands washed with the water in a mug, a jug or a bucket of hers, or None."""
    vessel = next((row for row in works.mine if ways.fits(row.get("type"), "cup") and water_steps._liquid(row, "water") >= RINSE and not water_steps._liquid(row, "food_poisoning")), None)
    if not vessel:
        return None
    hands = maker.Hands(works)
    hands.take(vessel)
    return works.work(hands.do(click(works.me.get("ref"), zone="r_hand")), "wash her hands", patience=SCRUB)


def _draw(sit, well):
    """Her mug filled at a well whose water her hands do not reach, or None."""
    mug = water_steps._mug(sit.me)
    return [{"skill": "fill_vessel", "target": well["ref"], "item": mug["name"]}] if well and mug else None


def _wet(sit, works, tile):
    """True when there is water on a tile she sees: clothes laid down there would lie in it."""
    is_water = sit.kit.skill_targets["drink"][0]
    return any(is_water(row) and str(row.get("ref", "")).startswith("turf:") and works.place(row)[:2] == tile for row in works.rows)
