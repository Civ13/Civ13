"""Where Ada settles: before she builds anything she walks to a good place, which she finds on the map of the land.

Somebody new wakes up anywhere, and a jungle by a river of piranhas is a poor place to learn to work stone: alligators, jaguars and
snakes come by every few minutes. A player opens the Map Explorer on the website and walks to milder country first. So does she.

  due(sit)   whether she still has to
  step(sit)  the next stretch of the way: DONE once she is there, or no way there has helped

What a place is worth is counted in tiles she would walk to have it so. The map tells about the country and the lie of the water, not about
what people have built since. Plain steps from an observation, as in goods.py: no sockets, no model.
"""
import heapq
import re

import lands
import prerequisites
import scripts

DONE = scripts.DONE
# What the country costs somebody without a house or a weapon, by a word of its area (code/game/area/caribbean.dm). What lives in each
# stands in code/modules/ecology/ecology_spawning.dm; the cold ones ask for clothes at once.
CLIMATES = (("jungle", 400), ("nomads/river", 400), ("swamp", 400), ("savanna", 120), ("semiarid", 40), ("desert", 200), ("taiga", 60),
            ("snow", 200), ("tundra", 200), ("nomads/ice", 200), ("caves", 400), ("/sea", 80))
BEASTLY = {"jungle": 300, "nomads/river": 300, "swamp": 300, "savanna": 100}  # more for having such country all round
ROUND = 24  # tiles round a place that count as its neighbourhood
YARD, CROWDED = 9, 150  # tiles round it that should be open ground, and what it costs to have none
WATER_NEAR, WATER_FAR, NO_WATER = 4, 25, 40  # fresh water lies best so many tiles off: near enough to fetch, too far to flood her
ROCK_NEAR, NO_ROCK = 30, 20
FLOODS = 200  # what it costs to have nothing but ground in the yard that the tide or a river in flood covers: fires go out there, and wells are fouled
# What a tile of the way costs, on foot.
SHALLOW, ICE, PIRANHAS = 3, 1.5, 12
LIMIT = 400  # the furthest she goes
WORTH_IT = 20  # so much better has the best place to be than the one she stands at, or she stays
STRETCH = 20  # tiles between the marks of her way
NEAR = 3  # tiles from a mark that count as there
TRIES = 3  # walks towards one mark, and
LOST = 3  # marks in a row that she could not get to, after which she stays where she is
GRID = 4  # every so manyth tile is looked at as a place to live
_lands = {}


def _climate(area):
    return next(((word, cost) for word, cost in CLIMATES if word in area.lower()), ("", 0))


def _pace(turf):
    """What a tile costs to walk over, None when nobody can."""
    if not turf or turf.startswith(lands.SOLID) or lands.is_rock(turf) or "/lava" in turf or "/water/deep" in turf:
        return None
    if "/water/jungle" in turf:
        return PIRANHAS
    return ICE if "/water/ice" in turf else SHALLOW if "/water" in turf else 1


def _fresh(turf):
    return "/water" in turf and not any(word in turf for word in ("salt", "jungle", "/ice", "swamp", "flooded"))


def land(region):
    """{(x, y): (the word of its climate, what the climate costs, what a step there costs, "water", "rock", "low" for ground that is flooded at times, or "")}
    of a land, or {}."""
    path = lands.file_of(region)
    if not path:
        return {}
    if path not in _lands:
        def pick(body):
            area, turf = (found.group() if (found := re.search(kind + r"[\w/]+", body)) else "" for kind in ("/area/", "/turf/"))
            return (*_climate(area), _pace(turf), "water" if _fresh(turf) else "rock" if lands.is_rock(turf) else "")
        low = lands.wet(path)
        _lands[path] = {tile: (*kind[:3], kind[3] or ("low" if tile in low else "")) for tile, kind in lands.read(path, pick).items() if kind}
    return _lands[path]


def _square(place, reach, apart=1):
    return ((place[0] + dx, place[1] + dy) for dx in range(-reach, reach + 1, apart) for dy in range(-reach, reach + 1, apart))


def _off(ground, place, kind, reach):
    """Tiles to the nearest water or rock, as far as reach."""
    return min((max(abs(tile[0] - place[0]), abs(tile[1] - place[1])) for tile in _square(place, reach, 2) if tile in ground and ground[tile][3] == kind), default=reach + 1)


def lacks(ground, place):
    """What is wrong with a place to live at, in tiles she would walk to have it better."""
    found = [ground[tile][0] for tile in _square(place, ROUND, 4) if tile in ground]
    share = sum(BEASTLY.get(word, 0) for word in found) / len(found)
    yard = [tile in ground and ground[tile][2] == 1 for tile in _square(place, YARD)]
    low = sum(tile in ground and ground[tile][2:] == (1, "low") for tile in _square(place, YARD))
    water = _off(ground, place, "water", ROCK_NEAR)
    return (ground[place][1] + share + CROWDED * (1 - sum(yard) / len(yard)) + FLOODS * low / len(yard) + (0 if WATER_NEAR <= water <= WATER_FAR else NO_WATER)
            + (0 if _off(ground, place, "rock", ROCK_NEAR) <= ROCK_NEAR else NO_ROCK))


def _ways(ground, start):
    """How far it is on foot from here to every tile within LIMIT, and the tile each is reached from."""
    far, before, edge = {start: 0}, {}, [(0, start)]
    while edge:
        done, (x, y) = heapq.heappop(edge)
        if done > far[x, y]:
            continue
        for tile in ((x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)):
            pace = ground[tile][2] if tile in ground else None
            if pace is not None and done + pace <= LIMIT and done + pace < far.get(tile, LIMIT + 1):
                far[tile], before[tile] = done + pace, (x, y)
                heapq.heappush(edge, (done + pace, tile))
    return far, before


def _start(ground, here):
    """The tile of the map she sets out from, or None."""
    return min((tile for tile in _square(here[:2], 3) if tile in ground and ground[tile][2]), default=None,
               key=lambda tile: max(abs(tile[0] - here[0]), abs(tile[1] - here[1])))


def _marks(before, start, place):
    """The way to a tile in stretches, the last mark the tile itself."""
    way = []
    while place and place != start:
        way.append(place)
        place = before[place]
    return [list(tile) for tile in reversed(way[::STRETCH])]


def way_to(region, here, tiles, most=LIMIT):
    """(the marks of the way on foot to the nearest of these tiles, how far that is), or ([], None) when none can be reached."""
    ground = land(region)
    start = _start(ground, here)
    if not start:
        return [], None
    far, before = _ways(ground, start)
    place = min((tile for tile in tiles if far.get(tile, most + 1) <= most), key=far.get, default=None)
    return (_marks(before, start, place), far[place]) if place else ([], None)


def choose(region, here):
    """The marks of the way to the best place to live, the last of them the place itself. [] when she stands as well as anywhere, or the land has no map."""
    ground = land(region)
    start = _start(ground, here)
    if not start:
        return []
    far, before = _ways(ground, start)
    best, place = lacks(ground, start) - WORTH_IT, None
    for least, tile in sorted((way + ground[tile][1], tile) for tile, way in far.items() if not tile[0] % GRID and not tile[1] % GRID and ground[tile][2] == 1):
        if least >= best:
            break  # the way and the climate alone cost more than the best so far
        if (cost := far[tile] + lacks(ground, tile)) < best:
            best, place = cost, tile
    return _marks(before, start, place)


def due(sit):
    """Whether she has yet to find a place to live. A fire lit on the way is no home."""
    memo = (sit.box.get("prosperity") or {}).get("settle") or {}
    if memo.get("done") or None in scripts.position(sit.me) or not lands.file_of(region_of(sit)):
        return False
    return "way" in memo and not (sit.box.get("study") or {}).get("bench") or not scripts.base(sit)


def region_of(sit):
    return prerequisites.fields(sit.observation, "memory_identity").get("region")


def follow(memo, here):
    """The next stretch of the way she has in mind (memo["way"]), or None once she is there or no walk has brought her on."""
    way = memo["way"]
    # Marks she has passed already, or stands near, are behind her.
    passed = max((index for index, mark in enumerate(way) if scripts.away(here, (*mark, here[2])) <= NEAR), default=-1)
    if passed >= 0:
        del way[:passed + 1]
        memo.update(tries=0, lost=0)
    if way and memo.get("tries", 0) >= TRIES:
        way.pop(0)
        memo.update(tries=0, lost=memo.get("lost", 0) + 1)
    if not way or memo.get("lost", 0) >= LOST:
        return None
    memo["tries"] = memo.get("tries", 0) + 1
    return [{"do": "travel", "x": way[0][0], "y": way[0][1]}]


def step(sit):
    """The next stretch of the way to the place where she will live."""
    memo, here = sit.box["prosperity"].setdefault("settle", {}), scripts.position(sit.me)
    if "way" not in memo:
        memo["way"] = choose(region_of(sit), here)
    if onward := follow(memo, here):
        return onward
    memo.clear()
    memo["done"] = True
    _lands.clear()
    return DONE
