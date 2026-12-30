"""Ada's mine in the rock that lies under any ground of a lasting land (docs/rock-storeys.md).

Beside her shop two flights of steps go down through the earth, dug with a shovel; from there on a pickaxe cuts them into the rock,
storey by storey. A rock face shows what it holds, so she follows what she sees: a gallery one tile wide, which meets three new faces
with each one she breaks.

  go_down()  on the ground: finds the place for the steps, notes what she is after and sets off
  below()    each turn under the ground: on with that, or up again when she has it, her bag is full or she needs something. All her
             other plans know the ground only, so nothing else is thought of down there

Which storey she looks on, and whether a better pickaxe pays, she works out beforehand (_plan): some stone holds more of an ore than
other stone, most ore is twice as frequent far down, and steps take time too.

What could hurt her she lets be: faces that water or gas comes out of, caverns, where bears sleep, and a gallery wider than a tunnel in
soft stone, whose roof falls in. From bad air she steps back until it has cleared. Where water comes in, the way further down is lost:
what she still wants from there she looks for in another mine, some way off.

What she sees of the rock she remembers by storeys: the floors she made, the faces with what they hold, and what she left lying.
"""
import math
import time

import blueprints
import maker
import needs
import prerequisites
import scripts
import ways
from maker import DONE, LATER, Hands, click, flag, short, whole
from ways import fits

FACE, FLOOR, CAVERN = "/obj/structure/rock_face", "/obj/structure/loft/cellar", "/obj/structure/loft/cellar/rock/cavern"
DUG, CAVE, SHUT = ".", "o", "="  # in her notes on the rock: a floor of hers, the floor of a cavern, and a face she lets be. Other faces are "stone:ore"
# What a face shows, and the ore that is.
VEINS = {"copper ore": "copper", "tin ore": "tin", "iron ore": "iron", "calamine": "zinc", "a coal seam": "coal", "saltpeter": "saltpeter", "sulphur": "sulphur",
         "lead ore": "lead", "pitchblende": "uranium", "heavy black ore": "uranium", "silver ore": "silver", "gold ore": "gold", "raw diamonds": "diamond",
         "bauxite": "bauxite"}
# What she takes along though she did not come for it, until she has so much of it. Whatever else breaks out she takes up to ODD of.
# Uranium harms whoever has it by her, so that she touches it only when she wants it.
SPARE = {"copper": 150, "tin": 60, "iron": 200, "zinc": 60, "coal": 120, "saltpeter": 60, "sulphur": 60, "lead": 80, "silver": 60, "gold": 60, "diamond": 20,
         "uranium": 0, "bauxite": 200}
ODD, STONES, CLAYS = 20, 60, 20
SOFT = ("clay", "shale", "sandstone", "dark sandstone")
STONY = ("limestone", "shale", "granite", "basalt")  # beds that break into plain stone
SPADED, TOP, DEEPEST = -2, -3, -24  # the last storey of earth, the first of rock, and the last she digs
# Of a hundred faces of limestone so many hold an ore: from the top, from -9 and from -17 down (rock_face_vein_chances(), continent_resources.dm).
# A land may hold less of it. A gem no face shows: one falls out of so many of a hundred that she breaks.
GEM = "gem"
LODES = {"copper": (12, 18, 15), "tin": (8, 12, 10), "iron": (32, 48, 40), "zinc": (6, 9, 7.5), "coal": (6, 12, 9), "saltpeter": (3, 3.7, 6), "sulphur": (3, 3.7, 6),
         "lead": (3, 4.5, 4.5), "silver": (1.7, 2.5, 4.2), "gold": (0.65, 1, 1.6), "diamond": (0.33, 0.5, 0.8), "uranium": (0, 2.7, 3.6), "bauxite": (6, 3, 1.5),
         GEM: (0, 2, 3)}
SECOND, THIRD = -9, -17
GIVES = {"coal": 28, "saltpeter": 8, "sulphur": 8, "lead": 8, "silver": 4, "gold": 4, "diamond": 4, "uranium": 1.5, "bauxite": 30, GEM: 1}  # what one face gives, else USUAL
USUAL, BLOCKS = 18, 9
# How many times as much of an ore the other stones hold ("*": of all the rest), and how many times as long a face of them takes (storey_rock_strata.dm).
HOLDS = {"clay": {"*": 0.3}, "sandstone": {"*": 0.7}, "limestone": {"lead": 1.5, "zinc": 1.5}, "shale": {"*": 0.6, "coal": 3}, "marble": {"*": 0.8},
         "hard sandstone": {"lead": 1.5, "zinc": 1.5}, "dark sandstone": {"*": 0.6, "coal": 3},  # limestone and shale under a desert
         "granite": {"copper": 1.5, "tin": 1.5, "silver": 1.5, "gold": 1.5, "uranium": 1.5, "coal": 0, "bauxite": 0.5}, "basalt": {"copper": 1.2, "coal": 0, "bauxite": 0}}
HARD = {"clay": 0.6, "sandstone": 0.8, "shale": 0.8, "dark sandstone": 0.8, "marble": 1.3, "granite": 1.5, "basalt": 1.4}
BASEMENT = ("granite", "basalt")  # below the first storey of these there is nothing else
FACE_TIME, FLIGHT_TIME = 46.6, 73.5  # seconds a face of limestone and a flight of steps take with a pickaxe of speed 1
MET = 2.3  # new faces she sees for each one she breaks
STAY = 60  # seconds another storey must save her before she changes over
# What a pickaxe is made of: how fast it digs, and how many faces it lasts.
GRADES = {"stone": (1.5, 25), "copper": (1.8, 70), "bronze": (1.9, 90), "iron": (2.0, 155), "steel": (3.0, 555)}
LOG_TIME = 30  # seconds that one log of price stands for (ways.py)
SIDES = ("north", "east", "south", "west")  # each next one a right turn, so that the steps wind down in a square of two tiles
SHIFT, FACES = 900, 40  # seconds she stays down at a time, and how many faces she breaks
STROKE = 240  # seconds one stroke of work may take with a poor pickaxe
STUBBORN = 2  # times a face or a flight of steps is worked in vain
# What the game says when a face or a place for steps never gives way, whatever she does (rock_storey_dig_refusal() and its like).
BARRED = ("can't be dug", "can't dig", "Walls stand over", "would let it in", "masonry", "Fill it in first", "already steps")
STALE = "stale, dead air"  # what the game says when a broken face lets out bad air. It fills the tiles round that face
AIR = 900  # seconds until bad air has cleared
HURT = 3  # health lost since her last look that is no accident
GASPING = 60  # health below which she gets out of bad air altogether
SHAFTS = 5  # places for the steps she tries
APART = 12  # tiles from a mine that water came into to the next one
ASIDE = (12, 16, 20)  # how far from the shop she looks for a place then
CLOSED = 6 * 3600  # seconds until she tries again on a land where she could not dig
FLOORS = 12  # floors she tries for a flight of steps before a storey has no room for one
NOTES = 600  # tiles of a storey she remembers before she forgets the bare faces


def _name(tile):
    return f"{tile[0]},{tile[1]}"


def _tile(name):
    return tuple(map(int, name.split(",")))


def _around(tile):
    return [(tile[0] + dx, tile[1] + dy) for dx, dy in ((0, 1), (1, 0), (0, -1), (-1, 0))]


def _ring(tile):
    return [(tile[0] + dx, tile[1] + dy) for dx in (-1, 0, 1) for dy in (-1, 0, 1) if dx or dy]


def _pit(work):
    pit = work.memo.setdefault("pit", {})
    for name, empty in (("stairs", []), ("rock", {}), ("left", {}), ("tried", {}), ("spent", []), ("taken", []), ("shun", []), ("foul", [])):
        pit.setdefault(name, empty)
    return pit


def _bed(word):
    """The stone a face is of, or nothing for a floor or a tile she knows nothing of."""
    return (word or "").partition(":")[0] if ":" in (word or "") else ""


def _vein(word):
    """The ore in a face, "" for a bare one, None for anything else."""
    return word.partition(":")[2] if word and ":" in word else None


def _beds(pit, storey):
    """The stone most faces of a storey are of, or nothing while she knows none."""
    seen = [bed for bed in map(_bed, pit["rock"].get(str(storey), {}).values()) if bed]
    return max(sorted(set(seen)), key=seen.count) if seen else ""


def _stone(pit, storey):
    """The stone of a storey as far as she knows: what she saw there, else what lies just above. Granite and basalt go on for ever."""
    for up in range(storey, TOP + 1):
        if bed := _beds(pit, up):
            return bed if bed in BASEMENT or up <= storey + 1 else ""
    return ""


def _ore(key):
    """The word her notes have for what she wants, or nothing for stone."""
    return "" if not key.startswith(ways.ORE) else GEM if key.startswith(ways.ORE + GEM) else short(key)


def _holds(bed, ore):
    """How many times as much of an ore a stone holds as limestone does of most."""
    beds = HOLDS.get(bed, {})
    return 1.0 if ore == GEM else beds.get(ore, beds.get("*", 1.0))


def _digging(bed, ore, storey, many, speed):
    """(seconds, faces) that so much of an ore, or of stone, takes in this stone with a pickaxe so fast. None where there is none of it."""
    if not ore:
        faces = many / BLOCKS if bed in STONY or not bed else 0
    else:
        odds = LODES.get(ore, (1, 1, 1))[(storey <= SECOND) + (storey <= THIRD)] / 100 * _holds(bed, ore)
        if ore == "uranium" and speed < GRADES["steel"][0]:
            odds = 0
        veins = many / GIVES.get(ore, USUAL)
        faces = 0 if not odds else veins / odds if ore == GEM else veins * max(1.0, 0.5 + 1 / (MET * odds))
    return (faces * FACE_TIME / speed * HARD.get(bed, 1.0), faces) if faces else None


def _plan(pit, ore, many, speed, at=None):
    """(seconds, faces, storey) of the quickest way to so much with a pickaxe so fast, or None when this mine has no place left for it."""
    best, lowest, now = None, min(_bottom(pit), SPADED), time.time()
    for storey in range(TOP, DEEPEST - 1, -1):
        if storey <= pit.get("wet", DEEPEST - 1):
            break  # the way down leads through the water
        if storey in pit["spent"] or pit.get("aired", {}).get(str(storey), 0) > now:
            continue
        if work := _digging(_stone(pit, storey), ore, storey, many, speed):
            seconds = work[0] + max(0, lowest - storey) * FLIGHT_TIME / speed + STAY * (at is not None and storey != at)
            if best is None or seconds < best[0]:
                best = seconds, work[1], storey
    return best


def _speed(work):
    """How fast the best pickaxe she has on her digs."""
    names = [str(row.get("name") or "").lower() for row in _picks(work)]
    return max((5.0 if "jackhammer" in name else GRADES.get(name.split(" ")[0], (2.0,))[0] for name in names), default=GRADES["stone"][0])


def _foul(pit, storey):
    """The tiles of a storey where the air is bad now."""
    pit["foul"] = [spot for spot in pit["foul"] if spot[3] > time.time()]
    return {(x + dx, y + dy) for x, y, level, _ in pit["foul"] if level == storey for dx in (-1, 0, 1) for dy in (-1, 0, 1)}


def _foot(stair):
    """The tile a flight of steps [x, y, storey it starts on, the way it leads] comes down to."""
    dx, dy = blueprints.DIRS[stair[3]]
    return stair[0] + dx, stair[1] + dy


def _landing(pit, storey):
    """The tile of a storey her steps come down to, or None."""
    return next((_foot(stair) for stair in pit["stairs"] if stair[2] == storey + 1), None)


def _bottom(pit):
    """The deepest storey she has steps to: 0 before there are any."""
    return min((stair[2] - 1 for stair in pit["stairs"]), default=0)


def _to(tile, storey):
    return {"do": "walk_to", "x": tile[0], "y": tile[1], "storey": storey}


# On the ground --------------------------------------------------------------------------------------------------


def opens(work):
    """True on a land with rock below it, unless she could not dig there."""
    return bool(work.shop) and "ground" in prerequisites.fields(work.sit.observation, "here") and _pit(work).get("closed", 0) < time.time()


def _lying(pit, key):
    """{storey: how much of a thing she left lying there} as far as she can still get at it."""
    now, found = time.time(), {}
    for level, left in pit["left"].items():
        if int(level) > pit.get("wet", DEEPEST - 1) and pit.get("aired", {}).get(level, 0) < now:
            if amount := sum(amount for heap in left.values() for kind, amount in heap.items() if fits(kind, key)):
                found[int(level)] = amount
    return found


def lies(work, key):
    """How much of a thing lies in her mine for her to fetch."""
    pit = _pit(work)
    return math.floor(sum(_lying(pit, key).values())) if pit.get("head") and pit["stairs"] and pit.get("rest", 0) < time.time() and opens(work) else 0


def in_earth(work):
    """True while her steps do not reach the rock yet: that takes a shovel."""
    return _bottom(_pit(work)) > SPADED


def _anew(work):
    """Notes for another mine: of the old one she only remembers where it was, and whether water came in there."""
    pit = _pit(work)
    if "wet" in pit and pit.get("head"):
        pit["shun"].append(pit["head"][:2])
    work.memo["pit"] = {"taken": pit["taken"], "shun": pit["shun"]}
    return _pit(work)


def _many(way, runs):
    return max(runs, maker.BATCH.get(way.makes, 0))


def _grade(metal):
    return f"{ways.PICKAXE}/stone" if metal == "stone" else f"{ways.PICKAXE}#{metal}"


def finest(work):
    """The key of the best pickaxe she has, or of any."""
    return next((_grade(metal) for metal in reversed(GRADES) if work.have(_grade(metal))), ways.PICKAXE)


def pickaxe(work, way, runs):
    """The key of the pickaxe worth having for so much of this: a better one costs more, digs faster and lasts longer. None when no pickaxe gets at it.

    A mine that has nothing more of it for her is given up."""
    pit, ore, many, best = _pit(work), _ore(way.makes), _many(way, runs), None
    if pit.get("head") and not _plan(pit, ore, many, max(speed for speed, _ in GRADES.values())):
        pit = _anew(work)
    for metal, (speed, lasts) in GRADES.items():
        key = _grade(metal)
        price, another = 0.0 if work.have(key) else work.price(key), work.ways.cheapest(key, work.prices())
        if price is None or not (plan := _plan(pit, ore, many, speed)):
            continue
        cost = price + plan[0] / LOG_TIME + plan[1] / lasts * (another.unit if another else 0)
        if best is None or cost < best[0]:
            best = cost, key
    return best and best[1]


def _site(work, pit):
    """(the tile for the head of a new mine, None), or (None, the step towards one). It is by the lanes of her shop, unless water came into one there."""
    if not pit["shun"]:
        return work.plot(ways.STEPS)
    clear = lambda tile: all(max(abs(tile[0] - x), abs(tile[1] - y)) >= APART for x, y in pit["shun"])  # noqa: E731
    ground, built = work.ground(), work.built()
    free = [tile for tile, height in ground.items() if height is not None and tile not in built and clear(tile)
            and all(ground.get(side) is not None for side in _ring(tile))]
    if free:
        return min(free, key=lambda tile: (work._steps_to(tile), tile)), None
    (x, y), looked = work.shop[:2], pit.setdefault("looked", [])
    places = [(x + dx * far, y + dy * far) for far in ASIDE for dx, dy in blueprints.DIRS.values() if dx == 0 or dy == 0]
    for place in sorted(filter(clear, places), key=work._steps_to):
        if _name(place) in looked:
            continue
        if work._steps_to(place) > 2 and (step := work.walk((*place, work.here[2]), 1)) not in (None, DONE):
            return None, step
        looked.append(_name(place))  # no room there, or no way
    return None, None


def go_down(work, way, runs):
    """Into the mine for so much of an ore or of stone. Her tools are on her. To haul up what lies there takes none."""
    pit, now, haul = _pit(work), time.time(), way.how == "haul"
    if pit.get("rest", 0) > now:
        return LATER
    _see_steps(work, pit)
    if pit.get("head") and pit["stairs"] and scripts.away(work.here, pit["head"]) < (2 if work.dark else maker.SEEN) and not work.row_at(pit["head"], ways.STEPS):
        pit = _anew(work)  # somebody has filled it in
    if haul and not pit.get("head"):
        return None
    if not pit.get("head"):
        if len(pit["taken"]) >= SHAFTS:
            work.memo["pit"] = {"closed": now + CLOSED}
            return None
        tile, step = _site(work, pit)
        if not tile:
            return step
        pit = _anew(work)
        pit["head"] = [*tile, work.here[2]]
        pit["taken"].append(list(tile))
    if in_earth(work) and not work.on_her(ways.SHOVEL):
        return [{"do": "wait", "ticks": 5}]  # her last mine was no use, and for a new one she needs the shovel first
    many = runs if haul else _many(way, runs)
    head, bottom, level = tuple(pit["head"]), _bottom(pit), max(_lying(pit, way.makes), default=0) if haul else _level(work, pit, way.makes, many)
    pit.update(health=work.me.get("health"), climbs=0, order={
        "key": way.makes, "goal": work.on_her(way.makes) + many, "since": now, "faces": 0, "low": _low(work.sit), "haul": haul})
    step = None  # worked out, unless there is a storey to look on
    if level and bottom:
        step = work.walk(head, 1) if scripts.away(work.here, head) > 2 else DONE
        if step == DONE:
            storey = max(level, bottom)
            step = work.work([_to(_landing(pit, storey), storey)], "go down into her mine", patience=120)
    elif level:
        step = work.walk(head)
        if step == DONE:
            step = _cut(work, pit)
    if step:
        return step
    if haul:
        pit["rest"] = now + AIR  # there is no way down just now
        return None
    pit.pop("head")  # nobody can dig here, or something bars the way down
    return go_down(work, way, runs)


# Under the ground -----------------------------------------------------------------------------------------------


def below(sit, weary=False):
    """Her next step while she is under the ground, None on the ground. weary: what she tried there came to nothing over and over."""
    if not prerequisites.underground(sit.observation):
        return None
    work = maker.works(sit)
    pit = _pit(work)
    order = pit.get("order")
    _see(work, pit)
    why = _trouble(work, pit) or (_done(work, order) if order and not weary else "climb out of the ground")
    if not why:
        if step := _on(work, pit, order):
            return step
        why = "there is nothing more for her to do down there"
    pit.pop("order", None)
    return _up(work, pit, why)


def way_out(box):
    """The step that takes her from her mine to the ground, by what she remembers, or None."""
    head = (((box or {}).get("work") or {}).get("maker") or {}).get("pit", {}).get("head")
    return _to(head, 0) if head else None


def _see_steps(work, pit):
    """Note the flights of steps in sight that are hers: on the ground the one at the head of her mine, below it those that her floors lead to.
    Others may have a cellar near by."""
    floors = _walks(work, pit) if work.storey else ()
    for row in work.rows:
        if str(row.get("type", "")).startswith(ways.STEPS) and row.get("faces") in blueprints.DIRS and type(row.get("from_storey")) is int:
            stair = [*work.place(row)[:2], row["from_storey"], row["faces"]]
            hers = stair[:2] == (pit.get("head") or [])[:2] if not work.storey else (
                tuple(stair[:2]) in floors if stair[2] == work.storey else stair[2] == work.storey + 1 and _foot(stair) in floors)
            if hers and stair not in pit["stairs"]:
                pit["stairs"].append(stair)


def _see(work, pit):
    """Note the rock, the steps and the goods in sight on this storey."""
    level = str(work.storey)
    rock, left, lying = pit["rock"].setdefault(level, {}), pit["left"].setdefault(level, {}), {}
    said = [str(row.get("text")) for row in work.sit.observation.get("messages") or [] if isinstance(row, dict)]
    last = pit.pop("last", None)
    if last and any(word in text for word in BARRED for text in said):
        pit["tried"][last] = STUBBORN
    if last and any(STALE in text for text in said):
        x, y, storey = map(int, last.split(",")[:3])
        pit["foul"].append([x, y, storey, time.time() + AIR])
    for row in work.rows:
        name, kind = _name(work.place(row)), str(row.get("type", ""))
        if kind.startswith(FACE):
            bed, _, vein = str(row.get("name", "")).partition(" with ")
            rock[name] = SHUT if any(flag(row, sign) for sign in ("bedrock", "weeps", "hot", "hisses")) else f"{bed}:{VEINS.get(vein, '')}"
        elif kind.startswith(FLOOR):
            rock[name] = CAVE if kind.startswith(CAVERN) else DUG
        elif row.get("item") and _worth(work, kind) is not None:
            heap = lying.setdefault(name, {})
            heap[kind] = heap.get(kind, 0) + whole(row)
    if len(rock) > NOTES:
        pit["rock"][level] = {name: word for name, word in rock.items() if _vein(word) != ""}
    _see_steps(work, pit)
    for name in [name for name in left if work._steps_to(_tile(name)) <= 1]:
        left.pop(name)
    left.update(lying)


def _low(sit):
    """The needs of hers that cannot wait."""
    return [need for need, level in sit.levels.items() if level < needs.CRITICAL.get(need, 0)]


def _trouble(work, pit):
    """Why she has to get out of here, or nothing."""
    before, now = pit.get("health"), work.me.get("health")
    pit["health"] = now
    strong = getattr(work.sit.kit, "is_strong_predator", None)
    if strong and any(map(strong, work.rows)):
        pit["spent"].append(work.storey)
        pit["rest"] = time.time() + AIR
        return "get away from the beast in the cavern"
    if prerequisites.fields(work.sit.observation, "here").get("water"):
        pit["wet"] = max(work.storey, pit.get("wet", DEEPEST - 1))  # nothing below it can be got at any more
        return "get away from the water that comes in"
    if prerequisites.number(before) and prerequisites.number(now) and before - now >= HURT and not (_foul(pit, work.storey) and now > GASPING):
        pit["rest"] = time.time() + AIR
        return "get out, for something down there hurts her"
    low = [need for need in _low(work.sit) if need not in (pit.get("order") or {}).get("low", ())]
    return f"climb out: {low[0]} comes first" if low else ""


def _picks(work):
    return [row for row in work.mine if fits(row.get("type"), ways.PICKAXE)]


def _done(work, order):
    """Why it is time to go up, or nothing."""
    if work.on_her(order["key"]) >= order["goal"]:
        return "carry up what she came for"
    if work.room() < maker.SMALL and any(row and _worth(work, str(row.get("type"))) is not None for row in work.mine):
        return "carry up what she has"
    if time.time() - order["since"] > SHIFT or order["faces"] >= FACES:
        return "that is enough for one shift"
    return "" if order.get("haul") or _picks(work) else "she has no pickaxe any more"


def _worth(work, kind, key=""):
    """How many more of a thing that lies there she would take along: None for what is no use to her."""
    if key and fits(kind, key):
        return maker.PILE
    if kind.startswith(ways.ORE):
        most = SPARE.get(short(kind), ODD)
    elif fits(kind, ways.STONE):
        most = STONES
    elif fits(kind, ways.CLAY):
        most = CLAYS
    else:
        return None
    return max(0, most - work.have(kind))


def _reach(work, pit, place):
    """True when she can lay hands on a tile of this storey: over a corner only when a side of it is dug."""
    x, y = work.here[:2]
    dx, dy = place[0] - x, place[1] - y
    rock = pit["rock"][str(work.storey)]
    return abs(dx) + abs(dy) <= 1 or abs(dx) == abs(dy) == 1 and DUG in (rock.get(_name((x + dx, y))), rock.get(_name((x, y + dy))))


def _gather(work, pit, hands, key):
    """Pick up what lies within reach and is worth carrying up, and her shovel if it fell. Returns the things it takes."""
    pick = next((row for row in (hands.active, hands.other) if isinstance(row, dict) and fits(row.get("type"), ways.PICKAXE)), None)
    carried, taken = set(), []
    for row in work.loose:
        kind = str(row.get("type"))
        if len(taken) >= 6 or not _reach(work, pit, work.place(row)) or not (fits(kind, ways.SHOVEL) or _worth(work, kind, key)):
            continue
        size = 0 if kind in carried else work.takes_up(row)
        if size <= hands.room:
            if pick and hands.active is pick:
                hands.swap()
            hands.put_away().do(click(row["ref"], soft=True)).use_up({"do": "equip", "soft": True})
            hands.room -= size
            carried.add(kind)
        elif fits(kind, key) and None in (hands.active, hands.other):  # one pile goes in the free hand when the bag is full
            hands.take(row)
            taken.append(row)
            break
        else:
            continue
        taken.append(row)
    left = pit["left"][str(work.storey)]
    for row in taken:
        left.get(_name(work.place(row)), {}).pop(str(row.get("type")), None)
    return taken


def _walks(work, pit):
    """{tile: steps from where she stands} over the floors of hers on this storey. Bad air she walks out of, not into."""
    rock, down = pit["rock"].get(str(work.storey), {}), {(tuple(stair[:2]), _foot(stair)) for stair in pit["stairs"] if stair[2] == work.storey}
    found, edge, foul = {work.here[:2]: 0}, [work.here[:2]], _foul(pit, work.storey)
    for tile in edge:
        for side in _around(tile):
            if side in foul and tile not in foul:
                continue
            if side not in found and rock.get(_name(side)) == DUG and (tile, side) not in down:  # that way she would go down the steps
                found[side] = found[tile] + 1
                edge.append(side)
    return found


def _next(work, pit, key, sure=False):
    """(the face to break next, the floor to break it from), or None. sure: only what brings her to something she can see already."""
    foul, want = _foul(pit, work.storey), _ore(key)
    rock, floors = pit["rock"].get(str(work.storey), {}), {tile: steps for tile, steps in _walks(work, pit).items() if tile not in foul}
    under = {tuple(stair[:2]) for stair in pit["stairs"] if stair[2] == work.storey + 1}  # the steps she came down by stand over these
    spare, best = {}, None
    for name, word in rock.items():
        tile, vein = _tile(name), _vein(word)
        sides = [side for side in _around(tile) if side in floors]
        if vein is None or not sides or tile in under or pit["tried"].get(f"{name},{work.storey}", 0) >= STUBBORN:
            continue
        ring = [rock.get(_name(cell)) for cell in _ring(tile)]
        dug, new = ring.count(DUG) + ring.count(CAVE), ring.count(None)
        if _bed(word) in SOFT and dug > 3 or vein == "uranium" != want:  # its roof would come down, or it would harm her
            continue
        if want and vein == want:
            worth = 4.0
        elif want == GEM:  # it may fall out of any of them
            worth = 0.7 + 0.3 * bool(vein and _worth(work, ways.ORE + vein))
        else:
            if vein not in spare:
                spare[vein] = 0.5 * bool(vein and _worth(work, ways.ORE + vein))
            worth = spare[vein] + (0.0 if want else 0.3 if vein else 0.6)
        # Veins of what she wants that nothing dug touches yet, and this face would.
        hid = sum(_vein(rock.get(_name(side))) == want and not any(rock.get(_name(more)) == DUG for more in _around(side)) for side in _around(tile)) if want else 0
        if sure and not hid and worth < 4 or not (worth or hid or new):
            continue
        side = min(sides, key=floors.get)
        good = _holds(_bed(word), want) if want else 1.0  # what the faces behind it may hold
        score = worth + 2 * hid + 0.25 * new * good - 0.04 * floors[side] - 0.1 * dug
        if best is None or score > best[0]:
            best = score, tile, side
    return best and best[1:]


def _level(work, pit, key, many):
    """The storey to look on for so much of this: one where she saw it, else the one where it takes her least time. None when there is none."""
    want, now = _ore(key), time.time()
    seen = [int(level) for level, rock in pit["rock"].items() if want and int(level) not in pit["spent"] and any(
        _vein(word) == want and pit["tried"].get(f"{name},{level}", 0) < STUBBORN for name, word in rock.items())]
    seen += [int(level) for level, left in pit["left"].items() if any(fits(kind, key) for heap in left.values() for kind in heap)]
    seen = [level for level in seen if level > pit.get("wet", DEEPEST - 1) and pit.get("aired", {}).get(str(level), 0) < now]
    if seen:
        return max(seen)
    plan = _plan(pit, want, max(1, many), _speed(work), work.storey or None)
    return plan and plan[2]


def _on(work, pit, order):
    """The next step towards what she came for, None when there is none."""
    key, storey, hands, foul = order["key"], work.storey, Hands(work), _foul(pit, work.storey)
    many = order["goal"] - work.on_her(key)
    if work.here[:2] in foul and (clear := [tile for tile in _walks(work, pit) if tile not in foul]):
        return work.work([_to(clear[0], storey)], "step back from the bad air", patience=30)
    taken, haul = _gather(work, pit, hands, key), order.get("haul")
    cell = None if haul else _next(work, pit, key, sure=True)
    level = storey if cell else max(_lying(pit, key), default=None) if haul else _level(work, pit, key, many)
    if level != storey:
        return _pick_up(work, hands, taken) if hands.steps else level and _go(work, pit, level)
    floors = _walks(work, pit)
    left = pit["left"][str(storey)] = {name: heap for name, heap in pit["left"][str(storey)].items() if _tile(name) in floors or work._steps_to(_tile(name)) <= 1}
    heaps = [tile for name, heap in left.items() if any(fits(kind, key) for kind in heap) and floors.get(tile := _tile(name), 0) > 1]
    if heaps and not hands.steps:
        return work.work([_to(min(heaps, key=floors.get), storey)], "fetch what she left lying", patience=60)
    if haul:
        if not hands.steps:  # what lies here is out of her reach: she forgets it
            pit["left"][str(storey)] = {name: heap for name, heap in left.items() if not any(fits(kind, key) for kind in heap)}
        return _pick_up(work, hands, taken) if hands.steps else None
    cell = cell or _next(work, pit, key)
    if not cell:
        if hands.steps:
            return _pick_up(work, hands, taken)
        if foul:  # what is left lies beyond the bad air
            pit.setdefault("aired", {})[str(storey)] = max(spot[3] for spot in pit["foul"] if spot[2] == storey)
        else:
            pit["spent"].append(storey)
        level = _level(work, pit, key, many)
        return level and _go(work, pit, level)
    tile, side = cell
    if side != work.here[:2]:
        hands.do(_to(side, storey))
    face = work.row_at((*tile, work.here[2]), FACE)
    if not face:
        return work.work(hands, "walk along her gallery", patience=60) if hands.steps else None
    if not work.grip(hands, ways.PICKAXE):
        return None
    pit["last"] = name = f"{_name(tile)},{storey}"
    pit["tried"][name] = pit["tried"].get(name, 0) + 1
    order["faces"] += 1
    return work.work(hands.do(click(face["ref"])), f"break the {face.get('name')} {-storey} storeys down", patience=STROKE)


def _pick_up(work, hands, taken):
    step = work.work(hands, "pick up what broke out")
    if step is None:
        work.memo["left"] = (work.memo.get("left") or [])[-20:] + [row.get("ref") for row in taken]
    return step


def _go(work, pit, storey):
    """To another storey: by the steps there are, else down new ones."""
    bottom = _bottom(pit)
    if storey <= work.storey <= bottom:
        return _cut(work, pit)
    landing = _landing(pit, max(storey, bottom))
    return work.work([_to(landing, max(storey, bottom))], f"go to her gallery {-max(storey, bottom)} storeys down", patience=120) if landing else None


def _cut(work, pit):
    """Steps down from where she stands or from a floor near by, None when they cannot be dug."""
    storey, here = work.storey, work.here[:2]
    came = next((stair[3] for stair in pit["stairs"] if stair[2] == storey + 1), SIDES[-1])
    turn = SIDES.index(came) + 1
    floors = _walks(work, pit) if storey else {here: 0}
    for tile in sorted(floors, key=lambda tile: (tile != _landing(pit, storey), floors[tile]))[:FLOORS]:
        for way in (SIDES * 2)[turn:turn + 4]:
            name = f"{_name(tile)},{storey},{way}"
            if pit["tried"].get(name, 0) >= STUBBORN:
                continue
            if tile != here:
                return work.work([_to(tile, storey)], "walk to where she can dig down", patience=60)
            hands, earth = Hands(work), storey > SPADED
            if not work.grip(hands, ways.SHOVEL if earth else ways.PICKAXE):
                return None
            pit["last"], pit["tried"][name] = name, pit["tried"].get(name, 0) + 1
            hands.do({"do": "face", "dir": way}).do({"do": "use", "choose": "Cellar Steps" if earth else "Cut"}).do(_to(_foot([*tile, storey, way]), storey - 1))
            return work.work(hands, f"dig steps to {1 - storey} storeys down", patience=STROKE)
    return None


def _up(work, pit, why):
    """The way out: to the shop, to the head of the steps, or only to the storey above, by turns until one goes."""
    goals = [(place[:2], 0) for place in (work.shop, pit.get("head")) if place] + [(stair[:2], stair[2]) for stair in pit["stairs"] if stair[2] == work.storey + 1]
    goals.append((work.here[:2], 0))
    tries = pit.get("climbs", 0)
    pit["climbs"] = tries + 1
    return [{"do": "work", "steps": [_to(*goals[tries // 2 % len(goals)])], "patience": 120, "why": why}]
