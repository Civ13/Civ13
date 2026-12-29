"""Ada's lorry, and the drive with a loaded crate that Mechanized Warfare is finished with (code/modules/research_tree/demonstrations.dm).

Two by two wooden frames with a wheel on each, its front to the north: axis and fuel tank front left, engine front right, the driver's
seat rear left, a travois for the load rear right. A player lays such parts out on the ground and joins them with a click on the axis
(code/modules/craft/vehicle_assembly.dm); so does she.

  ready()  gets the material, looks for a lane near her shop, clears it, and builds, fuels and loads the lorry at its south end
  show()   with the book in her hands: she sits down behind the wheel and sets off
  drive()  the drive itself, which talks to the game, since a lorry in motion does not wait for her next turn: she keeps the log
           while she goes up and down the lane, and climbs out at the end

Wheels stop at a step of three levels, and a lorry on a slope across its way can roll over, so the lane is level enough and free of
trees. All but drive() are plain steps for maker.py's Works.
"""
import math
import time

import blueprints
import maker
import prerequisites
import scripts
import ways
from maker import DONE, LATER, Hands, click, flag, much, oil
from ways import fits

VERB = "Record a Demonstration"
SUBJECT, TITLE, NAME = "mechanized_war", "Mechanized Warfare", "Lorry"
CC = 2000  # size of its engine: a hot bulb engine burns petroleum as it comes from the ground
ENGINE = {"do": "use", "choose": ["Hot Bulb Engine", str(CC)]}
ENGINE_TAKES = ((ways.STEEL, 66), (ways.ENGINE_MAKER, 1), ("metal shaft", 1), ("metal gear", 1), ("metal bearing", 2))
JOIN = ["Assemble it", "North", NAME, "dark gray"]
# What stands on which of its four tiles, counted from the rear left one, in the order she makes it: what bars the way comes last on each.
PARTS = (
    ((0, 1), ways.CAR_FRAME), ((0, 1), ways.WHEEL), ((0, 1), ways.AXIS), ((0, 1), ways.TANK),
    ((0, 0), ways.CAR_FRAME), ((0, 0), ways.WHEEL), ((0, 0), ways.SEAT),
    ((1, 0), ways.CAR_FRAME), ((1, 0), ways.WHEEL), ((1, 0), ways.TRAVOIS),
    ((1, 1), ways.CAR_FRAME), ((1, 1), ways.WHEEL), ((1, 1), ways.HOT_BULB),
)
FUEL, LOW = 20, 10  # units of petroleum she fills in, and with fewer than which she does not set off
LANE = 13  # tiles from south to north, the lorry's own two among them
STEP, ACROSS = 2, 1  # levels the ground may rise from tile to tile, along the lane and across it
TREES = 4  # as many she fells for a lane
GROWN, TREE = 1, 2  # what stands on a tile, in her notes on the ground
LOOK, LOOKS = 6, 225  # tiles between the places she looks for a lane from, and how many of them, in a square round the shop
NIGHT = 600  # seconds for which she takes it to be dark still where it was
STOPS = (2, 7, 11)  # tiles up the lane from where she sees all of it
DRIVE = 400  # seconds the drive may take
GLANCE = 0.45  # seconds between two looks on the way
STILL = 8  # looks without a tile gained before she takes it that something bars the way
AFTER = 6  # looks after which a log she no longer writes is over
SHORT = 4  # tiles of the lane without which it is no use to go on
HURT = 10  # health lost on the way before she stops and climbs out


def _name(x, y):
    return f"{x},{y}"


def _memo(work):
    return work.memo.setdefault("lorry", {})


def _night(work):
    """Is it dark out there? By the fire of her shop she cannot tell, so she goes by how it was when she last came away from it."""
    memo = _memo(work)
    if work.dark:
        memo["night"] = time.time()
    return time.time() - memo.get("night", 0) < NIGHT


# The parts ----------------------------------------------------------------------------------------------------


def _way(work, key):
    """How a part is made of steel or planks. There are recipes for them with kevlar and bamboo as well."""
    return next(way for way in work.ways.by_key[key] if way.takes[0][0] in (ways.STEEL, ways.PLANK))


def _takes(work, key):
    """What one part takes: {key: count}, its main material first."""
    return {stuff: math.ceil(count) for stuff, count in (ENGINE_TAKES if key == ways.HOT_BULB else _way(work, key).takes)}


def _row(work, key):
    """One of its parts, as she sees it now, or None."""
    x, y, z = _memo(work)["at"]
    tiles = {(x + dx, y + dy, z) for (dx, dy), part in PARTS if part == key}
    return next((row for row in work.rows if fits(row.get("type"), key) and work.place(row) in tiles), None)


def _watch(work):
    """Look what of the lorry stands where, and once its parts are joined where it stands and how much fuel it has. What is out of sight is as she saw it last."""
    memo = _memo(work)
    if not memo.get("lane"):
        return
    x, y, z = memo["lane"]
    axis = next((row for row in work.rows if fits(row.get("type"), ways.AXIS) and work.place(row)[0] == x and y <= work.place(row)[1] <= y + LANE), None)
    if axis:
        memo["joined"] = flag(axis, "joined")
        if memo["joined"]:
            memo["at"] = [x, work.place(axis)[1] - 1, z]
    elif memo.get("joined") and not work.dark and scripts.away(work.here, memo["at"]) < maker.SEEN:  # it is gone
        for key in ("joined", "stands", "fuel", "loaded"):
            memo.pop(key, None)
        memo["at"] = [x, y, z]
    if memo.get("joined"):
        if engine := _row(work, ways.HOT_BULB):
            memo["fuel"] = engine.get("fuel") or 0
        crate, stones = _row(work, ways.TRAVOIS), memo.pop("stones", 0)
        if crate and not flag(crate, "open") and work.on_her(ways.STONE) < stones:  # nobody sees into a shut crate: she remembers what she laid in
            memo["loaded"] = True
        return
    stands, (x, y, z) = memo.setdefault("stands", {}), memo["at"]
    for dx, dy in {tile for tile, _ in PARTS}:
        place = (x + dx, y + dy, z)
        if scripts.away(work.here, place) <= (1 if work.dark else maker.SEEN):
            there = [row for row in work.rows if work.place(row) == place]
            stands[_name(dx, dy)] = [key for tile, key in PARTS if tile == (dx, dy) and any(fits(row.get("type"), key) for row in there)]


def missing(work):
    """The parts that still have to be put in their places: [(tile, key)]."""
    memo = _memo(work)
    return [] if memo.get("joined") else [(tile, key) for tile, key in PARTS if key not in memo.get("stands", {}).get(_name(*tile), ())]


def needs(work):
    """All it still takes: {key: count}."""
    memo, total = _memo(work), {ways.PENCIL: 1}
    for _, part in missing(work):
        for key, count in _takes(work, part).items():
            total[key] = total.get(key, 0) + count
    if memo.get("fuel", 0) < LOW:
        total[ways.PETROLEUM] = FUEL + math.ceil(work.memo.get("oil") or 0)  # what is in the bakelizer stays there
    if not memo.get("loaded"):
        total[ways.STONE] = 1
    return total


# The lane -----------------------------------------------------------------------------------------------------


def _survey(work):
    """Remember the ground round her by its place: three times its height, and what stands there. None is where no lorry can go."""
    seen, (hx, hy, _) = _memo(work).setdefault("seen", {}), work.here
    is_tree, grown = work.sit.kit.skill_targets["chop"][0], {}
    for row in work.rows:
        if str(row.get("type", "")).startswith(blueprints.PLANT) and not row.get("item"):
            tile = work.place(row)[:2]
            grown[tile] = max(grown.get(tile, 0), TREE if is_tree(row) else GROWN)
    bare = blueprints.ground_heights(work.sit.observation, work.here) or {}
    for tile, height in work.ground().items():
        kind = grown.get(tile, 0)
        height = bare.get(tile) if kind == TREE else height
        seen[_name(*tile)] = None if height is None else 3 * round(height) + kind
    for name in [name for name in seen if max(abs(int(name.split(",")[0]) - hx), abs(int(name.split(",")[1]) - hy)) > LANE + 1]:
        seen.pop(name)
    return seen


def _kept_off(work):
    """Tiles no lane may touch: the shop and its lanes, what stands about them, and her houses."""
    places = [tuple(place[:2]) for place in work.memo.get("stands", {}).values()] + [work.shop[:2]]
    if bench := (work.sit.box.get("study") or {}).get("bench"):
        places.append(tuple(bench[:2]))
    for name, site in (work.sit.box.get("prosperity") or {}).get("buildings", {}).items():
        places += blueprints.footprint(dict(site, name=name))
    return {(x + dx, y + dy) for x, y in places for dx in (-1, 0, 1) for dy in (-1, 0, 1)} | {tile for aisle in maker.AISLES for tile in work.lanes(aisle)}


def _toil(seen, taken, x, y):
    """The work a lane takes whose south-west corner this is, in tiles walked, or None when it is no good or not all of it was seen."""
    toil, trees, before = 0, 0, None
    for row in range(LANE):
        pair = [None if (x + side, y + row) in taken else seen.get(_name(x + side, y + row)) for side in (0, 1)]
        if None in pair:
            return None
        levels, kinds = [note // 3 for note in pair], [note % 3 for note in pair]
        if abs(levels[0] - levels[1]) > ACROSS or before and max(abs(now - was) for now, was in zip(levels, before)) > STEP:
            return None
        trees += kinds.count(TREE)
        toil += 8 * kinds.count(TREE) + (3 * kinds.count(GROWN) if row < 2 else 0)
        before = levels
    # She gets in from the west, and reaches the crate from the east or the south.
    sides = [(note := seen.get(_name(x + dx, y + dy))) is not None and note % 3 != TREE for dx, dy in ((-1, 0), (2, 0), (1, -1))]
    return toil if sides[0] and any(sides[1:]) and trees <= TREES else None


def lane(work):
    """DONE once she has a lane for it, else the walk that shows her more ground. None when there is none far and wide."""
    memo = _memo(work)
    if memo.get("lane"):
        return DONE
    if _night(work):
        return LATER
    seen, taken, (hx, hy, z), sight = _survey(work), _kept_off(work), work.here, maker.SEEN
    found = [(toil + max(abs(x - work.shop[0]), abs(y - work.shop[1])), x, y)
             for x in range(hx - sight - 1, hx + sight + 1) for y in range(hy - sight - LANE + 1, hy + sight + 1)
             if (toil := _toil(seen, taken, x, y)) is not None]
    if found:
        _, x, y = min(found)
        memo.update(lane=[x, y, z], at=[x, y, z], cleared=0)
        memo.pop("seen")
        return DONE
    while (look := memo.get("looks", 0)) < LOOKS:
        memo["looks"] = look + 1  # she sets out for each place once, whether she gets there or not
        goal = tuple(at + LOOK * off for at, off in zip(work.shop, maker.spiral(look)))
        if seen.get(_name(*goal), 0) is not None and not work.in_lair(goal) and (step := work.travel(*goal)):
            return step
    for key in ("looks", "seen"):
        memo.pop(key)
    return None


def _clear(work):
    """No tree stands on the lane, and nothing grows or lies where the lorry is to stand: DONE then."""
    memo, is_tree = _memo(work), work.sit.kit.skill_targets["chop"][0]
    begun, (x, y, z) = memo.get("joined") or any(memo.get("stands", {}).values()), memo["lane"]
    while memo["cleared"] < len(STOPS):
        if _night(work):
            return LATER
        middle = (x, y + STOPS[memo["cleared"]], z)
        if (step := work.walk(middle, 1)) not in (DONE, None):
            return step
        here = [row for row in work.rows if x <= work.place(row)[0] <= x + 1 and y <= work.place(row)[1] < y + LANE and work.off(row, middle) < maker.SEEN]
        if tree := next(filter(is_tree, here), None):
            return scripts.fell(work.sit, tree)
        under = [row for row in here if work.place(row)[1] <= y + 1 and not begun]
        if weed := next((row for row in under if str(row.get("type", "")).startswith(blueprints.PLANT) and not row.get("item")), None):
            return _weed(work, weed)
        if thing := next((row for row in under if row in work.loose), None):
            return work.pick_up(thing)
        memo["cleared"] += 1
    return DONE


def _weed(work, plant):
    """A bush where the lorry is to stand is cut down."""
    if (step := scripts.axe(work.sit)) != DONE:
        return step
    if not work.reaches(work.here, work.place(plant)):
        return work.walk(work.place(plant), 1)
    hands = Hands(work)
    hands.take(next(row for row in work.mine if scripts.leatherwork.is_axe(row.get("name"))))
    return work.work(hands.do(click(plant["ref"])), f"cut down the {plant.get('name')} where the lorry is to stand", patience=90)


# Building it --------------------------------------------------------------------------------------------------


def _bring(work, part):
    """What a part takes is on her, or lies beside her at the lane: DONE then, else the step that fetches it.

    From the shop she takes along what else the lorry wants, as much as she can carry."""
    takes, wants = _takes(work, part), needs(work)
    if not work.at_shop:
        return DONE if all(work.at_hand(key, count) for key, count in takes.items()) else work.walk(work.shop)
    lacking = [row for key, count in takes.items() for row in work.lying(key)[:1 if "/stack/" in ways.path(key) else count] if work.on_her(key) < count]
    if not work.carries(lacking, takes) and (step := work.lay_down(takes, kit=False)) != DONE:  # no room for all of it: the rest waits at the shop
        return step
    load, hands = [], Hands(work)
    for key in sorted(wants, key=lambda key: key not in takes):
        there, had = work.lying(key), work.on_her(key)
        if had >= wants[key] or not there:
            continue
        piles = [much(row) for row in there + work.mine if fits(row.get("type"), key, row.get("name") or "") and prerequisites.number(row.get("amount"))]
        if len(piles) > 1 and max(piles) < wants[key]:  # one stack takes no more room than another
            heap = Hands(work)
            if not work.grip(heap, key, wants[key]):
                return work.work(heap, f"gather the {maker.short(key)} for the lorry in one pile")
        if hands.stow(there[0]) or key in takes:
            load.append((key, wants[key] - had))
    if load:
        return work.load(load, keep=wants)
    pail = max(work.lying(ways.BUCKET), key=oil, default=None)
    if ways.PETROLEUM in wants and pail and oil(pail) >= 1 and sum(map(oil, work.mine)) < FUEL and hands.fits(pail):
        return work.pick_up(pail)
    return DONE


def _lay(work, tile, part):
    """The next step towards one part in its place."""
    if (step := _bring(work, part)) != DONE:
        return step
    x, y, z = _memo(work)["at"]
    if (step := work.walk((x + tile[0], y + tile[1], z))) != DONE:
        return step
    work.memo["out"] = list(work.here)  # what she lays down here is hers
    hands, (main, count) = Hands(work), next(iter(_takes(work, part).items()))
    if part == ways.HOT_BULB:  # it takes both hands
        if work.lame:
            return None
        strange = lambda row: isinstance(row, dict) and not any(fits(row.get("type"), key) for key in (main, ways.ENGINE_MAKER))  # noqa: E731
        for _ in range(2):
            if strange(hands.other):
                hands.swap()
            if strange(hands.active):
                hands.use_up({"do": "drop"})
    if not work.grip(hands, main, count):
        return work.work(hands, f"gather the {maker.short(main)} in one pile")
    if part == ways.HOT_BULB:
        hands.swap()
        if not work.grip(hands, ways.ENGINE_MAKER):
            return None
        return work.work(hands.do(ENGINE), "build the engine of the lorry", patience=90)
    recipe = _way(work, part).recipe
    return work.work(hands.do({"do": "craft", "recipe": recipe}), f"make the {recipe} of the lorry", patience=60)


def _beside(work, tile):
    """The way to a place outside the lorry from which what stands on one of its tiles can be clicked."""
    x, y, z = _memo(work)["at"]
    own, place = {(x + dx, y + dy) for dx in (0, 1) for dy in (0, 1)}, (x + tile[0], y + tile[1], z)
    if work.here[:2] not in own and work.reaches(work.here, place):
        return DONE
    sides = [(place[0] + dx, place[1] + dy) for dx, dy in ((-1, 0), (1, 0), (0, 1), (0, -1), (-1, 1), (1, 1), (-1, -1), (1, -1))]
    free = [side for side in sides if side not in own and work.is_open(*side) and work.reaches((*side, z), place)]
    return work.travel(*min(free, key=work._steps_to)) if free else None


def build(work):
    """The next step towards a lorry that stands on its lane joined, fuelled and loaded: DONE once it does."""
    if left := missing(work):
        return _lay(work, *left[0])
    if not _memo(work).get("joined"):
        if (step := _beside(work, (0, 1))) != DONE:
            return step
        if not (axis := _row(work, ways.AXIS)):
            return None
        return work.work(Hands(work).empty().do(click(axis["ref"], choose=JOIN)), "join the parts of the lorry", patience=30)
    step = _fuel(work)
    return _load(work) if step == DONE else step


def _fuel(work):
    """There is petroleum enough in its tank: DONE then."""
    if _memo(work).get("fuel", 0) >= LOW:
        return DONE
    pail = max((row for row in work.mine if fits(row.get("type"), ways.BUCKET)), key=oil, default=None)
    if not pail or oil(pail) < 1:
        if not work.at_shop:
            return work.walk(work.shop)
        pail = max(work.lying(ways.BUCKET), key=oil, default=None)
        return work.pick_up(pail) if pail and oil(pail) >= 1 else None
    if (step := _beside(work, (0, 1))) != DONE:
        return step
    hands, tank = Hands(work), _row(work, ways.TANK)
    hands.take(pail)
    return work.work(hands.do(click(tank["ref"])), "fill the tank of the lorry", patience=20) if tank else None


def _load(work):
    """There is a load in the crate, and its lid is down: DONE then."""
    memo, crate, stones = _memo(work), _row(work, ways.TRAVOIS), work.on_her(ways.STONE)
    if memo.get("loaded"):
        return DONE
    if not stones:
        return work.load([(ways.STONE, 1)])
    if (step := _beside(work, (1, 0))) != DONE:
        return step
    if not crate:
        return None
    # Whatever lies on its tile goes into it when the lid is shut, and so would she: she stands beside it.
    hands = Hands(work)
    if not flag(crate, "open"):
        hands.empty().do(click(crate["ref"]))
    if not work.grip(hands, ways.STONE):
        return None
    memo["stones"] = stones
    return work.work(hands.use_up(click(crate["ref"])).do(click(crate["ref"])), "load the lorry")


def ready(work):
    """The next step towards the lorry on its lane, while the book lies on the bench: DONE when it only has to be driven."""
    if not work.shop:
        return work.settle()
    _watch(work)
    place = lane(work)
    if place not in (DONE, LATER):
        return place
    if (step := work.get_all(list(needs(work).items()))) != DONE:
        return step
    if place == LATER:
        return LATER
    for stage in (_clear, build):
        if (step := stage(work)) != DONE:
            return step
    return LATER if _night(work) else DONE  # nobody writes in the dark


# The drive ----------------------------------------------------------------------------------------------------


def show(work, memo):
    """The next step of the drive with the book in her hands: DONE once it was tried, None when it cannot be."""
    if memo.get("written") or _night(work):  # whether it worked is what the bench says
        return DONE
    _watch(work)
    work.learning = SUBJECT
    if not work.on_her(ways.PENCIL):
        return work.load([(ways.PENCIL, 1)])
    if (step := work.walk(tuple(_memo(work)["at"]))) != DONE:  # one sits down in such a seat from its own tile
        return step
    if not (seat := _row(work, ways.SEAT)):
        return None
    memo["written"] = True
    _memo(work).update(loaded=False, cleared=0)  # should it not count, she loads the crate and looks over the lane once more
    south = _memo(work)["lane"][1]
    hands = work.open_draft(Hands(work)).empty().do({"do": "drag", "target": work.me.get("ref"), "onto": seat["ref"]})
    return work.work(hands.do({"do": "convoy", "title": TITLE, "south": south + 1, "north": south + LANE - 3}), "drive the load up and down the lane and keep the log",
                     patience=DRIVE)


def leave(sit):
    """The step out of the lorry's seat, where a drive that was broken off has left her, or None when she does not sit there."""
    if prerequisites.fields(sit.me, "driving").get("name") != NAME:
        return None
    seat = next((row for row in sit.observation.get("nearby") or [] if isinstance(row, dict) and fits(row.get("type"), ways.SEAT) and not row.get("dx") and not row.get("dy")), None)
    return [{"do": "work", "steps": [click(seat["ref"])], "patience": 0, "why": "climb out of the lorry"}] if seat else None


def drive(client, character, step):
    """She drives up and down between two rows of the lane, keeps the log and climbs out at the end: (whether the log was begun, what happened)."""
    south, north, until = step["south"], step["north"], time.time() + (step.get("patience") or DRIVE)
    health = last = None
    back = begun = broken = False
    still = idle = 0

    def look(**more):
        reply = client.request("character_observe", {"character": character, "radius": 1, **more})
        return reply.get("result") or {}

    def turn(control):
        client.request("character_act", {"character": character, "do": "drive", "control": control})

    why = "the lorry did not move"
    while time.time() < until:
        me = look(brief=True).get("self") or {}
        wheel, y = me.get("driving"), me.get("y") or 0
        health = me.get("health") if health is None else health
        if not wheel:
            why = "she does not sit behind the wheel"
            break
        if prerequisites.number(health) and prerequisites.number(me.get("health")) and health - me["health"] >= HURT:
            why, broken = "she was hurt on the way", True
            break
        still, last = still + 1 if y == last else 0, y
        if still >= STILL:  # something bars the way: she uses the lane up to there
            south, north, still = (y + 1, north, 0) if back else (south, y - 1, 0)
            if north - south < SHORT:
                why, broken = "something bars the lane", True
                break
        back = y >= north or back and y > south
        if bool(wheel.get("reverse")) != back:
            turn("reverse" if back else "forward")
        if not wheel.get("moving"):  # the first pull starts the engine
            turn("gear_up")
        elif not begun:  # it only counts with the lorry in gear
            reply = client.request("character_queue", {"character": character, "actions": [{"do": "verb", "name": VERB, "choose": step["title"]}]})
            if not reply.get("ok"):
                why = f"she could not begin the log ({reply.get('error')} {reply.get('detail', '')})"
                break
            begun, why = True, "drove up and down the lane with the load"
        idle = idle + 1 if begun and not me.get("busy") else 0
        if idle > AFTER:
            break
        time.sleep(GLANCE)
    else:
        broken = True
    if broken and begun:  # the log is still being written: it ends when the lorry stands
        client.request("character_queue", {"character": character, "clear": True})
    for _ in range(4):
        if not ((look(brief=True).get("self") or {}).get("driving") or {}).get("moving"):
            break
        turn("gear_down")
        time.sleep(GLANCE)
    seat = next((row for row in look().get("nearby") or [] if fits(row.get("type"), ways.SEAT) and not row.get("dx") and not row.get("dy")), None)
    if seat:
        client.request("character_queue", {"character": character, "actions": [click(seat["ref"])]})
    return begun and not broken, why
