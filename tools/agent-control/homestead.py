"""A home that keeps her safe: a door shut, locked and barred, clean water of her own, and walls mended before they give way.

  passing()  the steps through the door of her house and to shut it behind her; autopilot.py asks for them before each walk that leads through it
  secure()   brackets and a bar on the inside of that door, a lock with a key on its outside
  shelter()  the bar across the shut door while a beast is about or she is weak
  store()    what she has to spare, into the chest
  well()     a waterhole dug near the house and lined with timber
  repair()   a wall or a roof that has not long to stand, and log walls whose corners and gaps are not done

A beast cannot open a door, so a shut one keeps it out; the lock and the bar are for people. A door stays open until somebody clicks it.
Plain steps from an observation, as in goods.py: no sockets, no model. What her door has is kept with her buildings (prosperity.py).
"""
import time

import beasts
import blueprints
import goods
import leatherwork
import maker
import needs
import prerequisites
import scripts
import water
import ways

DONE = scripts.DONE
BRACKETS, BAR, LOCK, KEY = "/obj/item/door_brackets", "/obj/item/door_bar", "/obj/item/fitted_lock", "/obj/item/weapon/key"
PIN_LOCK = LOCK + "/pin"
HAMMER = ways.TOOLS["hammer"]
SWING = 13  # ticks a door takes to open or shut, and a little
NEAR_DOOR = 2  # tiles from which she sees in any light what a door has
AXE_BLOWS = 5  # at her own locked door, when the key is lost
# A place to hide.
REFUGE = 12  # tiles: a door this near is worth running to
HOME_GROUND = 8  # tiles round her door and her shop in which an animal is in her way
SHELTER_RANGE = 60  # the same when she is weak and nothing is after her
HIDE, HIDE_LONGEST = 60, 480  # seconds she stays in after a beast was after her, and at most when it is still there each time
HIDE_AGAIN = 600  # seconds after her coming out within which it counts as the same beast
WEAK, WELL = 60, 85  # health below which she goes in, and from which she comes out again
PALE, FULL = 440, 500  # the same for her blood, of 560: with less than 420 she faints now and then
HEAL, HEAL_AGAIN = 480, 1200  # seconds she gives her wounds at a time, and how long she goes on whatever her health once that did not help
HELPS = 3  # points of health in that time that count as help
NIGHT, GLOW = 1200, 7  # seconds a night lasts, and tiles round a fire or a lamp in which its light may pass for daylight
CALLED = 6  # tiles from her doorstep within which she hears a beast call and stays in
# Stores.
CHEST = "/obj/structure/storage_container/log_chest"
CHEST_ROOM = 10  # things a log chest takes
STORE_RANGE = 60
MEALS = 3  # cooked meals she carries
TREASURE = tuple(f"/obj/item/stack/{kind}/{metal}" for kind in ("ore", "material") for metal in ("gold", "silver", "diamond", "gem"))
# The well.
LINING = "timber well lining"
LINING_LOGS = 4
WELL_SITES = 3  # places she digs at before she lets it be
WELL_CLEAR = 5  # tiles a well keeps from dung, which fouls it
WELL_APART = 3  # tiles between a place that stayed dry and the next one
ENOUGH = ("good", "deep")  # water that lasts through a dry spell
DUNG = "/obj/item/weapon/reagent_containers/food/snacks/poo"
FOULS = 4  # tiles: dung no farther than this fouls a well once somebody draws from it (has_nearby_fecal_waste() in watercloset.dm)
CARRIED_OFF = 7  # tiles from the well to where she lays it down
CARRIES, CARRY_AGAIN = 6, 600  # times she carries some away, and the seconds she then leaves it
WELL_RANGE = 25  # tiles from home within which a fouled well is worth cleaning
CLEANINGS = 3  # goes at that
SINK = "/obj/structure/sink"
PRIVY = 9  # tiles her dung has to be away from her well and her house
VESSELS = ("/obj/item/weapon/reagent_containers/food/drinks", "/obj/item/weapon/reagent_containers/glass")  # and what an open one on her tile takes up
# Repairs.
SEASONS_LEFT = 8  # a wall or roof with no longer than this to stand is mended
CRACKS = 2
MEND_TRIES = 4  # walks to a wall and blows at it that change nothing before she leaves it alone
STANDS = ("wall", "door", "support", "chest", "table", "bench")  # what of her things nobody walks through
ROOFING = "thatch roofing"


# The door -------------------------------------------------------------------------------------------------------


def doorway(site):
    """(the door's tile, the tile inside it, the tile before it) of a building, as (x, y)."""
    for row, line in enumerate(blueprints.BLUEPRINTS[site["name"]]["grid"]):
        if "D" in line:
            x, y = site["x"] + line.index("D"), site["y"] - row
            return (x, y), (x, y + 1), (x, y - 1)
    return None


def houses(box):
    """Her buildings with a door in them, each with its name."""
    sites = ((box or {}).get("prosperity") or {}).get("buildings") or {}
    return [dict(site, name=name) for name, site in sites.items() if site.get("door") and name in blueprints.BLUEPRINTS]


def free_door(sit):
    """The step that drags off what has come to stand before or behind a door of hers, a travois she let go of there, say. DONE while the way is free."""
    works = maker.works(sit)
    for site in () if None in works.here else houses(sit.box):
        _, within, front = doorway(site)
        for tile in (front, within) if works.here[2] == site["z"] else ():
            row = next((row for row in works.rows if maker.flag(row, "dense") and not row.get("mob") and works.place(row)[:2] == tile), None)
            if row and scripts.away(works.here, (*tile, site["z"])) <= NEAR_DOOR and (step := works.drag_off(row)):
                return step
    return DONE


def _door_at(rows, here, tile):
    return next((row for row in rows or [] if isinstance(row, dict) and isinstance(row.get("door"), dict) and scripts.place(here, row)[:2] == tile), None)


def note_door(sit, site):
    """Keep in mind what the door of a building has: {"brackets", "bar", "lock"}, or that there is none."""
    here, (door, within, _) = scripts.position(sit.me), doorway(site)
    if here[2] != site["z"] or here[:2] == door or scripts.away(here, (*door, here[2])) > NEAR_DOOR:
        return site.get("door")
    rows = sit.observation.get("nearby") or []
    row = _door_at(rows, here, door)
    if not row:
        return None
    side = "your side" if here[:2] in blueprints.interior(site) else "far side"
    bars, had = prerequisites.fields(row["door"], "bars"), site.get("door") or {}
    lies = any(str(item.get("type", "")).startswith(BAR) and scripts.away(scripts.place(here, item), (*within, here[2])) <= 1 for item in rows if isinstance(item, dict))
    return {"brackets": side in bars, "bar": bars.get(side) == "barred" or lies or side == "far side" and bool(had.get("bar")),
            "lock": isinstance(row["door"].get("lock"), dict)}


def safe(site):
    """How well a building's door keeps people out, 0 to 1."""
    door = site.get("door")
    return (1 + sum(bool(door.get(part)) for part in ("brackets", "bar", "lock"))) / 4.0 if door else 0.0


def door_rests(box):
    """True for a while after a door of hers would not open or shut."""
    return ((box.get("work") or {}).get("door") or 0) > time.time()


def leave_door(box, seconds):
    box.setdefault("work", {})["door"] = time.time() + seconds


def goal_of(step, observation):
    """The (x, y) a walk of hers leads to, None for anywhere outside, () when nobody can tell."""
    target = step.get("target")
    if step.get("do") == "travel":
        return step.get("x"), step.get("y")
    if step.get("do") not in ("go", "strike"):
        return None
    if str(target).startswith("turf:"):
        return tuple(int(part) for part in target[5:].split(",")[:2])
    here = scripts.position(observation.get("self") or {})
    rows = (observation.get("nearby") or []) + (observation.get("terrain") or [])
    row = next((row for row in rows if isinstance(row, dict) and row.get("ref") == target), None)
    return scripts.place(here, row)[:2] if row else ()


def crossing(box, here, goal):
    """(the building, "out" or "in") when the way from here to a goal leads through its door, else None."""
    for site in houses(box):
        if goal == () or here[2] != site["z"]:
            continue
        rooms, door = blueprints.interior(site), doorway(site)[0]
        wanted = goal is not None and tuple(goal) in rooms
        if wanted and here[:2] not in rooms:
            return site, "in"
        if not wanted and (here[:2] in rooms or here[:2] == door) and (goal is None or tuple(goal) not in blueprints.footprint(site)):
            return site, "out"
    return None


def passing(observation, site, side, wary=False):
    """The next raw steps through the door of a building and to shut it behind her: DONE once that is done, None when it will not open for her
    or something stands in it, for a door shuts on whoever that is. wary: one tile at a time on her way out, so that she can look round."""
    me = observation.get("self") or {}
    here, (door, within, front) = scripts.position(me), doorway(site)
    near, beyond = (within, front) if side == "out" else (front, within)
    row = _door_at(observation.get("nearby"), here, door)
    crossed = here[:2] != door and (here[:2] in blueprints.interior(site)) == (side == "in")
    walk = [{"do": "travel", "x": near[0], "y": near[1]}] if not crossed else [{"do": "travel", "x": beyond[0], "y": beyond[1]}]
    if not row:
        return walk if not crossed and scripts.away(here, (*door, here[2])) > 1 else DONE
    state = row["door"]
    is_open = maker.flag(state, "open")
    if not crossed:
        if here[:2] not in (door, near):
            return walk
        if is_open or here[:2] == door:
            return [{"do": "move", "dir": "south" if side == "out" else "north"}] * (1 if wary and side == "out" else abs(here[1] - beyond[1]))
        return _opened(me, row, bool(prerequisites.fields(site, "door").get("lock")))
    if is_open:
        if any(isinstance(row, dict) and row.get("mob") and row.get("stat") != 2 and scripts.place(here, row)[:2] == door for row in observation.get("nearby") or []):
            return None
        return click(me, row["ref"]) if scripts.away(here, (*door, here[2])) <= 1 else walk
    lock, key = prerequisites.fields(state, "lock"), _key(me)
    if side == "out" and lock and not maker.flag(lock, "locked") and key and scripts.away(here, (*door, here[2])) <= 1:
        return click(me, row["ref"], key)
    return DONE


def _key(me):
    return next((row for row in goods.belongings(me) if str(row.get("type", "")).startswith(KEY)), None)


def _opened(me, row, hers):
    """The steps that open a shut door, or None when it will not open for her."""
    state, ref = row["door"], row["ref"]
    if prerequisites.fields(state, "bars").get("your side") == "barred":
        return click(me, ref, lift=True)
    lock = prerequisites.fields(state, "lock")
    if maker.flag(lock, "locked") and lock.get("keyhole") == "your side":
        if key := _key(me):
            return click(me, ref, key)
        axe = next((item for item in goods.belongings(me) if scripts.leatherwork.is_axe(scripts._lower(item.get("name")))), None)
        return goods.calm(me) + goods.hold(me, axe["name"]) + [{"do": "click", "target": ref}] * AXE_BLOWS if hers and axe else None
    return click(me, ref) if maker.flag(state, "passable") else None


def click(me, ref, tool=None, lift=False):
    """The steps of one click on a door, with an empty hand (anything heavy, a bundle of logs too, strikes the door) or with a thing of hers.
    Hands and intent are as before when it is done, for the walk goes on with what she meant to do there. lift: the click brings the bar into
    her hand, and she lays it down where she stands."""
    active, other = goods.hands(me)
    full = lambda held: isinstance(held, dict)  # noqa: E731
    held = lambda hand: tool and full(hand) and hand.get("type") == tool.get("type")  # noqa: E731
    steps, after = goods.calm(me), []
    intent = [{"do": "intent", "intent": me["intent"]}] if steps else []
    if held(active) or not tool and not full(active):
        pass
    elif held(other) or not full(other):
        steps, after = steps + [{"do": "swap_hand"}], [{"do": "swap_hand"}]
    else:
        steps, after = steps + [{"do": "drop"}], [{"do": "click", "target": active.get("ref")}]
    if tool and not held(active) and not held(other):
        steps, after = steps + [{"do": "take", "item": tool.get("type")}], [{"do": "equip"}] + after
    steps = steps + [{"do": "click", "target": ref}] + ([{"do": "drop"}] if lift else []) + after + intent + [{"do": "wait", "ticks": SWING}]
    return [dict(step, soft=True) for step in steps]


def secure(sit, site):
    """The next step towards a door that keeps people out: brackets and a bar inside, a lock outside. DONE once it has them."""
    works, fitted = maker.works(sit), site.get("door") or {}
    door, within, front = doorway(site)
    for key, part, spot in ((BRACKETS, "brackets", within), (BAR, "bar", within), (PIN_LOCK, "lock", front)):
        if fitted.get(part):
            continue
        tools = () if part == "bar" else (HAMMER,)
        for need in (key,) + tools:
            if not works.on_her(need) and (step := works.get(need)) != DONE:
                return step
        for need in (key,) + tools:
            if (step := works.take_up(need)) != DONE:
                return step
        if part == "lock" and (step := _own_key(sit, works)) != DONE:
            return step
        if works.here[:2] != spot:
            return works.travel(*spot)
        row = _door_at(works.rows, works.here, door)
        if not row:
            return None
        if part == "bar":
            hands = maker.Hands(works)
            hands.take(next(row for row in works.mine if ways.fits(row.get("type"), key)))
            return works.work(hands.use_up({"do": "drop"}), "lay the bar down by the door")
        if maker.flag(row["door"], "open"):
            return works.work(click(sit.me, row["ref"]), "shut the door")
        names = [next(item for item in works.mine if ways.fits(item.get("type"), need))["name"] for need in (key, HAMMER)]
        return goods.hold_both(sit.me, *names) or works.work([{"do": "click", "target": row["ref"]}], f"fit the {part} to the door", patience=40)
    return DONE


def _own_key(sit, works):
    """The next step until the key of the new lock is in her pocket or her bag: a locked door without it is no use to her."""
    hands = maker.Hands(works)
    if held := next((hand for hand in works.hands if hand and str(hand.get("type", "")).startswith(KEY)), None):
        hands.take(held)
        return works.work(hands.do({"do": "equip"}), "put the key away")
    if _key(sit.me):
        return DONE
    if loose := next((row for row in works.lying(KEY, reach=3)), None):
        return works.pick_up(loose)
    hands.take(next(row for row in works.mine if ways.fits(row.get("type"), LOCK)))
    if isinstance(hands.other, dict):  # the key comes into the other hand
        hands.swap().put_away().swap()
    return works.work(hands.do({"do": "use"}), "take the key out of the lock")


def close_up(sit, site):
    """The door shut, and the bar across it, while she stays in: the step for it, or DONE when there is nothing more to do."""
    here, (door, within, _) = scripts.position(sit.me), doorway(site)
    rows = sit.observation.get("nearby") or []
    row = _door_at(rows, here, door)
    if not row:
        return DONE
    is_open = maker.flag(row["door"], "open")
    lying = next((item for item in rows if isinstance(item, dict) and item.get("item") and str(item.get("type", "")).startswith(BAR)), None)
    ready = lying and prerequisites.fields(row["door"], "bars").get("your side") == "brackets"
    if not is_open and not ready:
        return DONE
    if here[:2] != within:
        return [{"do": "travel", "x": within[0], "y": within[1]}]
    if is_open:
        return maker.works(sit).work(click(sit.me, row["ref"]), "shut the door")
    active, other = goods.hands(sit.me)
    steps, after = [], []
    if isinstance(active, dict):
        steps, after = ([{"do": "swap_hand"}], [{"do": "swap_hand"}]) if not isinstance(other, dict) else ([{"do": "drop"}], [{"do": "click", "target": active.get("ref")}])
    steps += [{"do": "click", "target": lying["ref"]}, {"do": "click", "target": row["ref"]}] + after
    return maker.works(sit).work([dict(step, soft=True) for step in steps], "bar the door") or DONE


# A place to hide ------------------------------------------------------------------------------------------------


def inside(box, here):
    """Her building in which a place (x, y, z) is, or None."""
    return next((site for site in houses(box) if here[2] == site["z"] and tuple(here[:2]) in blueprints.interior(site)), None)


def night(sit):
    """True from when it was dark out of doors until she sees daylight there, or a night has passed: a fire lights her shop, so the light where she stands tells nothing."""
    memo, now, here = goods.memo(sit), time.time(), scripts.position(sit.me)
    light = prerequisites.fields(sit.observation, "here").get("light")
    if prerequisites.number(light) and None not in here and not prerequisites.underground(sit.observation) and not inside(sit.box, here):
        if light < maker.DARK:
            memo["night"] = now + NIGHT
        elif not any(prerequisites.flag(row.get("lit")) and scripts._distance(row) <= GLOW for row in sit.observation.get("nearby") or [] if isinstance(row, dict)):
            memo.pop("night", None)
    return memo.get("night", 0) > now


def at_home(box, place):
    """Whether a place (x, y, z) is about her door or her shop, where an animal keeps her from all she lives by."""
    shop = (((box or {}).get("work") or {}).get("maker") or {}).get("shop") or {}
    homes = [(*doorway(site)[2], site["z"]) for site in houses(box)] + ([shop["at"]] if shop.get("at") else [])
    return any(scripts.away(place, home) <= HOME_GROUND for home in homes)


def refuge(observation, box, beast):
    """Her house when its door is near, and nearer to her than to a beast that is after her, else None."""
    here = scripts.position(observation.get("self") or {})
    found = []
    for site in houses(box):
        front = (*doorway(site)[2], site["z"])
        way = scripts.away(here, front)
        if here[2] == site["z"] and here[:2] not in blueprints.interior(site) and way <= REFUGE and way < scripts.away(scripts.place(here, beast), front):
            found.append((way, site))
    return min(found, key=lambda item: item[0])[1] if found else None


def hide(box):
    """She has just run in from a beast, which is still about: she stays in, and longer each time she meets it on coming out."""
    memo, now = box.setdefault("work", {}), time.time()
    last = memo.get("shelter") or {}
    span = min(2 * last["span"], HIDE_LONGEST) if last.get("span") and now - last["until"] < HIDE_AGAIN else HIDE
    memo["shelter"] = {"until": now + span, "span": span}


def _shelter_site(sit):
    here = scripts.position(sit.me)
    near = [site for site in houses(sit.box) if site["z"] == here[2] and scripts.away(here, (*doorway(site)[1], here[2])) <= SHELTER_RANGE]
    return min(near, key=lambda site: scripts.away(here, (*doorway(site)[1], here[2])), default=None)


def _below(me, health, blood):
    """Whether she has less health or less blood than that."""
    return any(prerequisites.number(me.get(key)) and me[key] < least for key, least in (("health", health), ("blood", blood)) if key != "blood" or me.get(key))


def recovered(me):
    """True once rest gives her no more: her wounds have closed and her blood is back. What poison holds of her health no rest gives back."""
    return not _below(me, WELL - needs.poison(me), FULL)


def weak(sit):
    """True while she is too weak to meet the next beast, and rest helps."""
    return _below(sit.me, WEAK, PALE) and not recovered(sit.me)


def staying(sit):
    """Whether she keeps out of harm's way now: indoors while a beast is about, and wherever she is while she is weak.

    Wounds that are bandaged, or small, give back her health within some five minutes, so she waits for that as long as it helps. Others
    never close: after HEAL seconds she goes on, for a bandage among other things."""
    memo, now, me = goods.memo(sit), time.time(), sit.me
    stay = memo.get("shelter") or {}
    if stay.get("weak") and recovered(me):
        stay = memo["shelter"] = {}
    if stay.get("until", 0) > now:
        return bool(stay.get("weak")) or _shelter_site(sit) is not None
    if weak(sit) and (now >= stay.get("again", 0) or prerequisites.number(me.get("health")) and me["health"] >= stay.get("health", 0) + HELPS and stay.get("until", 0) + HEAL > now):
        memo["shelter"] = {"until": now + HEAL, "again": now + HEAL + HEAL_AGAIN, "weak": True, "health": me.get("health") or 0}
        return True
    site = inside(sit.box, scripts.position(me))
    return bool(site) and bool(beasts.lurks(sit.box, (*doorway(site)[2], site["z"]), CALLED))


def shelter(sit):
    """What she does while she stays indoors: she goes in, shuts and bars the door, and waits."""
    site = _shelter_site(sit) if staying(sit) else None
    if not site:
        return None
    if scripts.position(sit.me)[:2] not in blueprints.interior(site):
        within = doorway(site)[1]
        return [{"do": "travel", "x": within[0], "y": within[1]}]
    step = close_up(sit, site)
    return [{"do": "wait", "ticks": 50}] if step == DONE else step


# Stores ---------------------------------------------------------------------------------------------------------


def note_chest(sit, site):
    """Keep in mind what the chest in a building holds, whenever she has looked into it: {"at", "stand", "names"}."""
    here, state = scripts.position(sit.me), sit.box.get("prosperity") or {}
    at = next(((site["x"] + line.index("c"), site["y"] - row) for row, line in enumerate(blueprints.BLUEPRINTS[site["name"]]["grid"]) if "c" in line), None)
    if not at or here[2] != site["z"] or here[:2] not in blueprints.interior(site):
        return
    chest = next((row for row in sit.observation.get("nearby") or [] if isinstance(row, dict) and str(row.get("type", "")).startswith(CHEST)
                  and scripts.place(here, row)[:2] == at), None)
    if not chest:
        if (state.get("stores") or {}).get("at") == [*at, here[2]]:
            state.pop("stores")
        return
    stand = next((tile for tile in ((at[0], at[1] - 1), (at[0], at[1] + 1), (at[0] - 1, at[1] - 1)) if _open_floor(site, tile)), None)
    if stand:
        state["stores"] = {"at": [*at, here[2]], "stand": [*stand, here[2]], "names": [item.get("name") for item in chest.get("contents") or [] if isinstance(item, dict)]}


def _open_floor(site, tile):
    grid = blueprints.BLUEPRINTS[site["name"]]["grid"]
    col, row = tile[0] - site["x"], site["y"] - tile[1]
    return 0 <= row < len(grid) and 0 <= col < len(grid[row]) and grid[row][col] in ".b"


def spare(sit):
    """What she carries that is better kept in the chest: a tool she has a better one of, treasure, and cooked food beyond a few meals."""
    stores = (sit.box.get("prosperity") or {}).get("stores")
    if not stores or len(stores["names"]) >= CHEST_ROOM or scripts.away(scripts.position(sit.me), stores["stand"]) > STORE_RANGE:
        return []
    mine, out = goods.belongings(sit.me), []
    is_a = lambda row, thing: ways.fits(row.get("type"), thing.makes, row.get("name") or "") if thing.makes else goods.named(row.get("name"), thing.words)  # noqa: E731
    for use in dict.fromkeys(thing.use for thing in goods.THINGS if thing.side == "equipment" and thing.place == "bag"):
        kinds = [thing for thing in goods.THINGS if thing.use == use and thing.side == "equipment" and thing.place == "bag"]
        levels = [(max((thing.level for thing in kinds if is_a(row, thing)), default=0), row) for row in mine]
        best = max((level for level, _ in levels), default=0)
        out += [row for level, row in levels if 0 < level < best]
    out += [row for row in mine if str(row.get("type", "")).startswith(TREASURE)]
    return out + [row for row in mine if sit.kit.is_food(str(row.get("name", "")).lower()) and scripts.is_ready(str(row.get("name", "")).lower())][MEALS:]


def store(sit):
    """The next step to put what she has to spare into the chest: DONE when she carries nothing of the kind."""
    rows, stores = spare(sit), (sit.box.get("prosperity") or {}).get("stores")
    if not rows:
        return DONE
    here = scripts.position(sit.me)
    if scripts.away(here, stores["stand"]):
        return [{"do": "travel", "x": stores["stand"][0], "y": stores["stand"][1]}]
    chest = next((row for row in sit.observation.get("nearby") or [] if isinstance(row, dict) and list(scripts.place(here, row)) == stores["at"] and str(row.get("type", "")).startswith(CHEST)), None)
    if not chest:
        return None
    works = maker.works(sit)
    hands = maker.Hands(works)
    hands.take(next(row for row in works.mine if row.get("type") == rows[0].get("type") and row.get("name") == rows[0].get("name")))
    return works.work(hands.use_up({"do": "click", "target": chest["ref"]}), f"put the {rows[0].get('name')} into the chest")


# Clean water ----------------------------------------------------------------------------------------------------


def is_well(row):
    """True for a well with a lining. A bare hole is only a puddle."""
    return str(row.get("type", "")).startswith(SINK + "/well")


def _fouls(row):
    kind = str(row.get("type", ""))
    return kind.startswith(DUNG) and not kind.startswith(DUNG + "/fertilizer")


def keep_clean(sit, at):
    """The step that carries dung away from a well or the place of one: DONE when none in sight lies near it, or it has not helped."""
    here, (count, since) = scripts.position(sit.me), goods.memo(sit).get("dung") or (0, 0)
    if time.time() - since >= CARRY_AGAIN:
        count = 0
    row = sit.nearest(lambda row: _fouls(row) and scripts.away(scripts.place(here, row), at) <= FOULS)
    if not row or count >= CARRIES or here[2] != at[2]:
        return DONE
    goods.memo(sit)["dung"] = [count + 1, time.time()]
    lies, home = scripts.place(here, row), scripts.base(sit) or at
    ring = [(at[0] + dx, at[1] + dy, at[2]) for dx in range(-CARRIED_OFF, CARRIED_OFF + 1) for dy in range(-CARRIED_OFF, CARRIED_OFF + 1)
            if max(abs(dx), abs(dy)) == CARRIED_OFF]
    spot = min(ring, key=lambda tile: (scripts.away(tile, home) < WELL_CLEAR, scripts.away(tile, lies), tile))
    walk = lambda tile: {"do": "walk_to", "x": tile[0], "y": tile[1]}  # noqa: E731
    steps = goods.calm(sit.me) + goods.free_hand(sit.me) + ([walk(lies)] if scripts.away(here, lies) > 1 else [])
    return [{"do": "work", "steps": steps + [{"do": "click", "target": row["ref"]}, walk(spot), {"do": "drop"}], "patience": 40,
             "why": f"carry the {row.get('name')} away from the well"}]


def fouled(sit):
    """The place of a lined well near her home whose water dung has fouled, or None."""
    home = scripts.base(sit)
    spots = [(spot.get("x"), spot.get("y"), spot.get("z")) for spot in (sit.box.get("places") or {}).get("unclean water") or [] if "well" in str(spot.get("name", "")).lower()]
    return min((spot for spot in spots if home and scripts.away(home, spot) <= WELL_RANGE), key=lambda spot: scripts.away(home, spot), default=None)


def clean(sit, at):
    """The next step towards clean water in a fouled well: the dung round it carried away, the foul water bailed out and the mud scraped off.
    DONE when it is clean, None when she can't do it."""
    memo, here = goods.memo(sit), scripts.position(sit.me)
    tried, empty = memo.setdefault("cleaned", {}), goods.BUCKET
    name = "{},{}".format(*at[:2])
    if tried.get(name, 0) >= CLEANINGS or not (goods.usable(sit, empty) or prerequisites.knows(sit.me, empty.chapter)):
        return None
    if scripts.away(here, at) > 1:
        return scripts.towards(here, at, 1)
    row = next((row for row in sit.observation.get("nearby") or [] if isinstance(row, dict) and str(row.get("type", "")).startswith(SINK) and scripts.place(here, row) == tuple(at)), None)
    if not row or row.get("sickness") == 0:
        return DONE
    if (step := keep_clean(sit, at)) != DONE:
        return step
    for tool in (goods.SPADE, empty):
        if not goods.carried(sit.me, tool.words):
            return goods.get(sit, tool)
    bucket, spade = (goods.carried(sit.me, tool.words) for tool in (empty, goods.SPADE))
    if bucket.get("liquids"):
        return [{"do": "work", "steps": goods.hold(sit.me, bucket["name"]) + water.pour_out(sit.observation.get("nearby") or []), "why": "empty the bucket"}]
    if holding := goods.hold_both(sit.me, bucket["name"], spade["name"]):
        return [{"do": "work", "steps": holding, "why": "take the bucket and the spade in hand"}]
    tried[name] = tried.get(name, 0) + 1
    return [{"do": "work", "steps": [{"do": "verb", "name": "Clean Out Well", "target": row["ref"]}], "patience": 90, "why": "clean out the well"}]


def well(sit):
    """The next step towards a lined well near her home: DONE once water enough stands in it, None when none is found."""
    if not (goods.memo(sit).get("well") or {}).get("at") and (foul := fouled(sit)) and (step := clean(sit, foul)):
        return step
    memo = goods.memo(sit).setdefault("well", {})
    here, at = scripts.position(sit.me), memo.get("at")
    spade = goods.carried(sit.me, goods.SPADE.words)
    if not spade:
        return goods.get(sit, goods.SPADE)
    if not at:
        # The wood for the lining first: a bare hole is only a puddle, and stands no deeper than two spits.
        if (step := goods.material(sit, goods.LOG, LINING_LOGS)) != DONE:
            return step
        spot, step = _well_site(sit, memo.get("dry") or [])
        if not spot:
            return step
        at = memo["at"] = [*spot, here[2]]
    if scripts.away(here, at):
        return [{"do": "travel", "x": at[0], "y": at[1]}] if _tried(memo, "walks", 6) else _next_site(memo)
    if (step := keep_clean(sit, at)) != DONE:
        return step
    hole = next((row for row in sit.observation.get("nearby") or [] if isinstance(row, dict) and scripts._distance(row) == 0 and str(row.get("type", "")).startswith(SINK)), None)
    if not hole:
        return _dig(sit, spade, {"do": "use", "choose": "Well"}) if _tried(memo, "digs", 3) else _next_site(memo)
    depth, limit = hole.get("dug"), hole.get("dug_limit")
    if not (prerequisites.number(depth) and prerequisites.number(limit)):  # a spring: it is clean once it is lined
        depth = limit = 0
    if memo.get("depth") != depth:
        memo.update(depth=depth, digs=0)
    lined = is_well(hole)
    if lined and (hole.get("water_depth") in ENOUGH or depth >= limit and hole.get("water_depth") != "none"):
        goods.memo(sit).pop("well")
        return DONE
    if depth < limit:
        return _dig(sit, spade, {"do": "click", "target": hole["ref"], "choose": "Dig deeper"}) if _tried(memo, "digs", 4) else _next_site(memo)
    if lined or hole.get("earth") == "dry" or maker.flag(hole, "salt"):
        return _next_site(memo)
    if (step := goods.material(sit, goods.LOG, LINING_LOGS)) != DONE:
        return step
    return goods.craft(sit, LINING, goods.LOG) or _next_site(memo)


def nearly(sit):
    """True while the earth in the hole she digs is wet: the next spit brings water, which her hands or a mug of hers can reach."""
    here, at = scripts.position(sit.me), (goods.memo(sit).get("well") or {}).get("at")
    draws = scripts.water_steps.can_boil(sit.observation)
    return bool(at) and any(row.get("earth") == "wet" and scripts.place(here, row) == tuple(at) and (draws or (row.get("dug") or 0) < scripts.water_steps.ARM)
                            for row in sit.observation.get("nearby") or [] if isinstance(row, dict))


def _dig(sit, spade, step):
    """One spit of a well: 15 seconds of digging, and more the deeper she stands."""
    return [{"do": "work", "steps": goods.calm(sit.me) + goods.hold(sit.me, spade["name"]) + [step], "patience": 90, "why": "dig a well"}]


def _tried(memo, what, limit):
    """Count one more try, False once there have been too many."""
    memo[what] = memo.get(what, 0) + 1
    return memo[what] <= limit


def _next_site(memo):
    """This place gives no water: the next try is elsewhere. None once she has dug in vain often enough."""
    memo["dry"] = (memo.get("dry") or []) + [memo.pop("at")]
    for key in ("walks", "digs", "depth"):
        memo.pop(key, None)
    return [{"do": "wait", "ticks": 1}] if len(memo["dry"]) < WELL_SITES else None


def _well_site(sit, dry):
    """(the tile for a well, None), or (None, the step that shows her more ground). Water is nearest under the lowest ground, but where the tide comes the well is fouled."""
    here, home = scripts.position(sit.me), scripts.base(sit)
    if home and scripts.away(here, home) > goods.YARD:
        return None, scripts.go_home(sit)
    works = maker.works(sit)
    lanes = {tile for aisle in maker.AISLES for tile in works.lanes(aisle)}
    keep = {(x + dx, y + dy) for x, y in lanes for dx in (-1, 0, 1) for dy in (-1, 0, 1)}
    foul = [scripts.place(here, row) for row in sit.observation.get("nearby") or [] if isinstance(row, dict) and str(row.get("type", "")).startswith(DUNG)]
    free = {tile: height for tile, height in goods.open_ground(sit, 2, keep).items()
            if all(scripts.away((*tile, here[2]), place) > WELL_CLEAR for place in foul) and all(scripts.away((*tile, here[2]), place) >= WELL_APART for place in dry)}
    if not free:
        return None, scripts.explore(sit)
    return min(free, key=lambda tile: (free[tile] < blueprints.LOW, free[tile], scripts.away((*tile, here[2]), here), tile)), None


def aside(sit, apart=PRIVY):
    """The walk to where her dung fouls neither a well nor her home, None when she is there or no way out of it has helped."""
    memo, here = goods.memo(sit), scripts.position(sit.me)
    if None in here:
        return None
    kept = [(spot.get("x"), spot.get("y"), spot.get("z")) for spot in (sit.box.get("places") or {}).get("clean water") or []] + [scripts.base(sit)]
    kept = [place for place in kept if place and scripts.away(here, place) <= 2 * apart]
    if all(scripts.away(here, place) >= apart for place in kept) or memo.get("aside", 0) >= 2:
        memo.pop("aside", None)
        return None
    memo["aside"] = memo.get("aside", 0) + 1
    ring = [(here[0] + dx * far, here[1] + dy * far, here[2]) for far in range(1, 2 * apart + 1) for dx in (-1, 0, 1) for dy in (-1, 0, 1) if dx or dy]
    spot = next((tile for tile in ring if all(scripts.away(tile, place) >= apart for place in kept)), None)
    return [{"do": "travel", "x": spot[0], "y": spot[1]}] if spot else None


def off_the_cups(sit):
    """The step off a tile where an open cup, bucket or kit lies, or None: whoever relieves themselves there fills it."""
    works = maker.works(sit)
    lying = {works.place(row)[:2] for row in works.loose if str(row.get("type", "")).startswith(VESSELS)}
    if works.here[:2] not in lying:
        return None
    x, y = works.here[:2]
    side = next((side for side, (dx, dy) in blueprints.DIRS.items() if works.ground().get((x + dx, y + dy)) is not None and (x + dx, y + dy) not in lying), None)
    return [{"do": "move", "dir": side}] if side else None


# Repairs --------------------------------------------------------------------------------------------------------


def _bad(row):
    return bool(row.get("ruin")) or row.get("seasons_left", 99) <= SEASONS_LEFT or (row.get("cracks") or 0) >= CRACKS


def _job(row):
    """What a wall or roof needs first."""
    return "mend" if _bad(row) else "notch" if row.get("unnotched") else "fill"


def worn(sit, site):
    """The walls and roofs of a building that need work, as [{at, name, ref when it is in view, signs of wear}], the worst first: those with
    not long to stand, the cracked, and log walls whose corners are not notched or whose gaps are open. Those out of view as she last saw them."""
    here, tiles, found = scripts.position(sit.me), blueprints.footprint(site), {}
    for item in sit.box.get("structures") or []:
        if item.get("wear") and item.get("z") == site["z"] and (item["x"], item["y"]) in tiles:
            found[item["x"], item["y"], "roof" in item["name"]] = dict(item["wear"], name=item["name"], at=(item["x"], item["y"]))
    for row in sit.observation.get("nearby") or []:
        kind = str(row.get("type", "")) if isinstance(row, dict) else ""
        if kind.startswith(("/obj/covers", "/obj/roof")) and (tile := scripts.place(here, row)[:2]) in tiles:
            found[(*tile, kind.startswith("/obj/roof"))] = dict(blueprints.wear(row), name=scripts._lower(row.get("name")), ref=row.get("ref"), at=tile)
    near = lambda row: max(abs(row["at"][0] - here[0]), abs(row["at"][1] - here[1]))  # noqa: E731
    return sorted((row for row in found.values() if _bad(row) or row.get("unnotched") or row.get("gaps")),
                  key=lambda row: (not _bad(row), row.get("seasons_left", 99) * (not row.get("ruin")), not row.get("unnotched"), near(row)))


def _to_mend(sit, site):
    """What is worn of a building and can be got at: the rows of worn() with "near", True when she reaches it from here, and else "side", the
    tile to go to. What some walks and blows have not changed is left alone until it looks different."""
    here, works, tried = scripts.position(sit.me), maker.works(sit), goods.memo(sit).setdefault("mending", {})
    taken = {scripts.place(here, thing)[:2] for thing in sit.observation.get("nearby") or [] if isinstance(thing, dict) and thing.get("dense")}
    taken |= {(item["x"], item["y"]) for item in sit.box.get("structures") or [] if item.get("z") == site["z"] and any(word in item["name"] for word in STANDS)}
    rows, all_keys = [], set()
    for row in worn(sit, site):
        key, signs = f"{row['at'][0]},{row['at'][1]} {_job(row)}", blueprints.wear(row)
        all_keys.add(key)
        if key in tried and tried[key][1] != signs:
            del tried[key]
        near = bool(row.get("ref")) and here[2] == site["z"] and works.reaches(here, (*row["at"], site["z"]))
        side = None if near else blueprints.beside(row["at"], sit.observation, taken, rooms=blueprints.interior(site))
        if (near or side and side != here[:2]) and tried.get(key, [0])[0] < MEND_TRIES:
            rows.append(dict(row, key=key, signs=signs, near=near, side=side))
    for key in set(tried) - all_keys:
        del tried[key]
    return rows


def repair(sit, site):
    """The next step to mend a wall or roof of a building with what it is made of, or to finish a log wall: its corners are notched
    with an axe and its gaps stopped with clay, which keeps the wind out. DONE when nothing she knows of needs it and can be got at."""
    rows = _to_mend(sit, site)
    if not rows:
        return DONE
    works, row, name, job = maker.works(sit), rows[0], rows[0]["name"], _job(rows[0])
    # What it takes first, for the wood, the clay and the workshop are not at the house.
    if job == "mend" and "roof" in name:
        why, stack = f"mend the {name}", ROOFING
        if not sit.carrying(lambda held: ROOFING in held):
            step = goods.material(sit, goods.LEAF, 2)
            return goods.craft(sit, ROOFING, goods.LEAF) if step == DONE else step
    elif job == "mend":
        why, stack = f"mend the {name}", goods.STONE if "stone" in name else goods.LOG
        if (step := goods.material(sit, stack, 1)) != DONE:
            return step
    elif job == "notch":
        why, stack = "notch the corners of a wall", next((thing["name"] for thing in goods.belongings(sit.me) if leatherwork.is_axe(thing.get("name"))), None)
        if not stack:
            return scripts.axe(sit)
    else:
        why, stack = "stop the gaps of a wall", goods.CLAY
        if not works.on_her(ways.CLAY) and (step := works.get(ways.CLAY, sum(bool(row.get("gaps")) for row in rows))) != DONE:
            return step
        if not works.on_her(ways.CLAY):
            return works.take_up(ways.CLAY)
    # From one side of a building she reaches three of its walls: a click past two walls that meet does nothing.
    near = [other for other in rows if other["near"] and _job(other) == job][:1 if job == "mend" else 3]
    ready = near and goods.hold(sit.me, stack)
    if ready:
        return ready
    tried = goods.memo(sit)["mending"]
    for other in near or [row]:
        tried[other["key"]] = [tried.get(other["key"], [0])[0] + 1, other["signs"]]
    if not near:
        return [{"do": "travel", "x": row["side"][0], "y": row["side"][1]}]
    return works.work([{"do": "click", "target": other["ref"]} for other in near], why, patience=40)
