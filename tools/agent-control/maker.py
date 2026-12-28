"""How Ada makes any thing the game has a recipe for: the next step towards so many of it.

ways.py knows the ways and their prices. Works.get() picks one and follows it: the tools and the station first, then
the parts, then the main stack, which is worked in the hand. The answer is a plan step as in goods.py, DONE when the
things are there, None when they cannot be got now, and LATER while a fire burns and nothing else is left to do.

Whatever a job makes is a thing in stock at the next look, so a job goes on from where it stands after a meal, a
night's sleep or a restart. Work with exact things goes out as raw game steps, in a plan step "work" (autopilot.py).

The workshop is a lane of open ground that starts at the research bench: the tile beside the bench is the shop, where
she stands to craft and keeps her stock, and kiln, anvil and the rest stand along both sides of the lane.
"""
import json
import math
import time

import blueprints
import goods
import prerequisites
import scripts
import ways
from ways import fits

DONE, LATER = scripts.DONE, "later"
JOBS = {}  # Way.how -> the job that does it (workshop.py)
TRIES = 2  # times a way fails before it is left alone
SAME = 4  # times the same steps bring no change before a way is left alone
PAUSE = 600  # seconds a way is left alone
SEEN = 4  # tiles round her in which nothing is missed
LANE = 7  # length of the lane, in tiles
AISLES = (0, 4, -4)  # lanes beside the first one, when that is full
PILE = 50  # a stack holds no more of most things
# How many she brings home from one trip. Fewer would mean walking for each.
BATCH = {ways.LOG: 12, ways.STONE: 30, ways.CLAY: 6, ways.ORE + "iron": 40, ways.ORE + "copper": 24, ways.ORE + "tin": 12, ways.ORE + "coal": 30}
# What stays on her when she lays the rest down at the shop.
KIT = goods.BY_KEY["axe"].words + goods.BY_KEY["mug"].words + goods.BY_KEY["bucket"].words + ("book", "bandage", "sharpened flint")


def much(row):
    """How many there are of a listed thing. Half a log is no log to a recipe."""
    value = row.get("amount")
    return math.floor(value) if prerequisites.number(value) else 1


def click(ref, **extra):
    return dict({"do": "click", "target": ref}, **extra)


class Hands:
    """Raw steps that move things between hands, bag and ground, with what each hand holds after them."""

    def __init__(self, works):
        self.works, self.steps = works, []
        self.active, self.other = goods.hands(works.me)
        self.room = works.room()

    def do(self, step):
        self.steps.append(step)
        return self

    def swap(self):
        self.active, self.other = self.other, self.active
        return self.do({"do": "swap_hand"})

    def put_away(self):
        """Lay down what the working hand holds: at the shop on the ground, on the way into the bag when it fits."""
        if isinstance(self.active, dict):
            size = self.active.get("size") or 4
            stow = size <= self.room and (self.works.is_kit(self.active) or not self.works.at_shop)
            self.room -= size if stow else 0
            self.active = None
            self.do({"do": "equip"} if stow else {"do": "drop"})
        return self

    def empty(self):
        """The working hand is free after this."""
        if isinstance(self.active, dict):
            self.put_away() if isinstance(self.other, dict) else self.swap()
        return self

    def both_empty(self):
        self.put_away()
        return self.swap().put_away() if isinstance(self.other, dict) else self

    def take(self, row, exactly=0):
        """Get a thing into the working hand, out of the other hand, the bag or from the ground beside her; exactly so many of a pile."""
        ref, split = row.get("ref"), exactly and much(row) > exactly
        part = {"modifier": "alt", "choose": str(exactly)} if split else {}
        held = [isinstance(hand, dict) and hand.get("ref") == ref and ref is not None for hand in (self.active, self.other)]
        if held[0] and split:
            self.swap().empty()
            self.do(click(ref, **part))
        elif held[1] and split:
            self.put_away().do(click(ref, **part))
        elif held[1]:
            self.swap()
        elif not held[0]:
            if ref:
                self.empty().do(click(ref, **part))
            else:
                self.empty().do({"do": "take", "item": row.get("type")})
                if split:  # the ref of a thing in a bag is not known yet: the next look brings it
                    self.active = dict(row)
                    return False
        self.active = dict(row, amount=exactly) if split else dict(row)
        return True


class Works:
    """What she has, knows and remembers this turn, and the next step towards what she wants."""

    def __init__(self, sit):
        self.sit, self.me = sit, sit.me
        self.here = scripts.position(sit.me)
        self.memo = goods.memo(sit).setdefault("maker", {})
        self.ways = ways.load()
        research = prerequisites.fields(sit.me, "research")
        self.known = frozenset(research.get("known") or ())
        self.era = research.get("era") or 0
        self.learning = ""  # a chapter whose recipes the draft in her hand opens
        self.mine = goods.belongings(sit.me)
        self.rows = sorted((row for row in sit.observation.get("nearby") or [] if isinstance(row, dict) and scripts._distance(row) < 99), key=scripts._distance)
        self.loose = [row for row in self.rows if row.get("item") and row.get("ref") not in sit.ignored]
        self.waits = False  # a fire of hers burns that a job of this turn wants
        self._look()

    # What she sees and remembers ------------------------------------------------------------------------------

    def _look(self):
        at = self.memo.get("shop")
        self.shop = tuple(at["at"]) if at else None
        self.at_shop = bool(self.shop) and scripts.away(self.here, self.shop) == 0
        seen = len(self.sit.observation.get("nearby") or []) < 64
        light = (self.sit.observation.get("here") or {}).get("light")
        dark = prerequisites.number(light) and light < 0.2
        if self.shop and (self.at_shop or scripts.away(self.here, self.shop) <= SEEN and not dark):
            lying = [[row.get("type"), row.get("name"), much(row)] for row in self.loose if self.off(row, self.shop) <= 1]
            if seen or lying:
                self.memo["stock"] = lying
        standing = self.memo.setdefault("stands", {})
        for row in self.rows:
            kind = str(row.get("type", ""))
            if not row.get("item") and not row.get("mob") and self.shop and any(fits(kind, used) for used in STATIONS) \
                    and scripts.away(self.place(row), self.shop) <= 2 * LANE:
                standing.setdefault(kind, list(self.place(row)))
        for kind, place in list(standing.items()):
            if scripts.away(self.here, place) <= (1 if dark else SEEN) and seen and not self.row_at(place, kind):
                standing.pop(kind)

    def place(self, row):
        return scripts.place(self.here, row)

    def off(self, row, place):
        """Tiles between a listed thing and a place."""
        return scripts.away(self.place(row), tuple(place))

    def row_at(self, place, key):
        """The thing of this kind that stands at a place in view, or None."""
        return next((row for row in self.rows if not row.get("item") and fits(row.get("type"), key) and self.off(row, place) == 0), None)

    def on_her(self, key):
        return sum(much(row) for row in self.mine if fits(row.get("type"), key, row.get("name") or ""))

    def lying(self, key, place=None, reach=1):
        """Loose things of this kind within reach of a place (where she stands), nearest first."""
        place = place or self.here
        return [row for row in self.loose if fits(row.get("type"), key, row.get("name") or "") and self.off(row, place) <= reach]

    def stock(self, key):
        """How many lie at the shop, as she saw it last."""
        return sum(amount for kind, name, amount in self.memo.get("stock") or [] if fits(kind, key, name or ""))

    def have(self, key):
        """How many she has: on her, beside her and at the shop. Of things that stand, those she knows of."""
        if self.is_station(key):
            return 1 if self.standing(key) else 0
        near = sum(much(row) for row in self.lying(key) if not self.shop or self.off(row, self.shop) > 1)
        return self.on_her(key) + near + (self.stock(key) if self.shop else 0)

    def is_station(self, key):
        return key.startswith("/obj/structure") or key in ways.GROUPS and ways.GROUPS[key][0].startswith("/obj/structure")

    def standing(self, key):
        """(type, place) of a station of hers that will do, or None."""
        for kind, place in self.memo.get("stands", {}).items():
            if fits(kind, key):
                return kind, tuple(place)
        for row in self.rows:
            if not row.get("item") and fits(row.get("type"), key):
                return row["type"], self.place(row)
        return None

    def is_kit(self, row):
        name = scripts._lower(row.get("name"))
        return goods.named(name, KIT) or bool(self.sit.kit.is_food(row))

    def room(self):
        """What her bag still takes."""
        worn = prerequisites.fields(self.me, "worn_slots").get("back")
        room = worn.get("room") if isinstance(worn, dict) else None
        return room if prerequisites.number(room) else 0

    # Choosing a way --------------------------------------------------------------------------------------------

    def bad(self):
        """Ways that failed lately."""
        now, bad = time.time(), self.memo.setdefault("bad", {})
        for name in [name for name, until in bad.items() if until < now]:
            bad.pop(name)
        return frozenset(bad)

    def owned(self):
        return frozenset(used for used in self.ways.standing if self.have(used) >= 1)

    def prices(self):
        return self.ways.prices(self.known, self.era, self.owned(), self.bad())

    def choose(self, key, count):
        """The way she makes so many, kept while she is at it."""
        prices, bad = self.prices(), self.bad()
        chosen = self.memo.setdefault("chosen", {})
        open_ways = [way for used in self.ways.options(key) for way in self.ways.by_key[used] if self.ways.open(way, self.known, self.era, bad, self.learning)]
        kept = next((way for way in open_ways if way.id == chosen.get(key)), None)
        if kept:
            return kept
        costs = [(cost, way.id, way) for way in open_ways if (cost := self.ways.cost(way, count, prices, self.have)) is not None]
        if not costs:
            return None
        way = min(costs)[2]
        chosen[key] = way.id
        return way

    def spoil(self, way, why=""):
        """This way does not work now: leave it alone for a while."""
        self.memo.setdefault("bad", {})[way.id] = time.time() + PAUSE
        self.memo["spoiled"] = f"{way.id}: {why}"[:120]
        chosen = self.memo.setdefault("chosen", {})
        for key in [key for key, name in chosen.items() if name == way.id]:
            chosen.pop(key)

    # The next step ----------------------------------------------------------------------------------------------

    def get(self, key, count=1, depth=0):
        """The next step towards so many of a thing on her or at the shop."""
        have = self.have(key)
        trip = self.memo.get("trip") == key
        if have >= (max(count, BATCH.get(key, 0)) if trip else count):
            if trip:
                self.memo.pop("trip")
            self.memo.setdefault("chosen", {}).pop(key, None)
            return DONE
        if not self.is_station(key) and (row := next((row for row in self.lying(key, reach=5) if not self.shop or self.off(row, self.shop) > 1), None)) \
                and self.off(row, self.here) > 0:
            return self.pick_up(row)
        if depth > 12:
            return None
        for _ in range(6):
            way = self.choose(key, count - have)
            if not way:
                return None
            step = self.follow(way, count - have, depth)
            if step is not None:
                return step
            self.spoil(way, "no step")
        return None

    def follow(self, way, count, depth=0):
        """The next step of one way: its station, its tools, its parts, then the work itself."""
        if self._failed(way):
            return None
        runs = math.ceil(count / way.count)
        later = False
        for key, needed in [(key, 1) for key in way.stations + way.tools] + [(key, math.ceil(each * runs)) for key, each in way.takes[1:] + way.takes[:1]]:
            step = self.get(key, min(needed, 4 * PILE), depth + 1)
            if step == LATER:
                later = True
            elif step != DONE:
                return step
        if later:
            self.waits = True
            return LATER
        return JOBS[way.how](self, way, runs)

    def _failed(self, way):
        """True when this way was tried and brought nothing, twice."""
        tried, tries = self.memo.get("attempt"), self.memo.setdefault("tries", {})
        if tried and tried["way"] == way.id:
            self.memo.pop("attempt")
            if self.have(way.makes) > tried["had"]:
                tries.pop(way.id, None)
            else:
                tries[way.id] = tries.get(way.id, 0) + 1
        if tries.get(way.id, 0) >= TRIES:
            tries.pop(way.id)
            return True
        return False

    def attempt(self, way):
        """The steps of this turn should bring the thing itself: the next look tells whether they did."""
        self.memo["attempt"] = {"way": way.id, "had": self.have(way.makes)}

    def work(self, steps, why, patience=0, way=None):
        """Raw game steps as a plan step. The same steps over and over with nothing gained end a way."""
        steps = steps.steps if isinstance(steps, Hands) else steps
        sign = json.dumps([steps, list(self.here), sorted((row.get("type") or "", much(row)) for row in self.mine)], sort_keys=True)
        last = self.memo.get("last") or ["", 0]
        self.memo["last"] = [sign, last[1] + 1 if last[0] == sign else 1]
        if way and self.memo["last"][1] >= SAME:
            self.memo["last"] = ["", 0]
            return None
        return [{"do": "work", "steps": steps, "patience": patience, "why": why}]

    # Moving about -----------------------------------------------------------------------------------------------

    def walk(self, place, reach=0):
        """The walk to a place, DONE once she is there."""
        if scripts.away(self.here, place) <= reach:
            return DONE
        x, y = place[:2]
        if reach:
            x, y = min(((x + dx, y + dy) for dx in range(-reach, reach + 1) for dy in range(-reach, reach + 1) if (dx or dy) and self.is_open(x + dx, y + dy)),
                       key=lambda tile: (max(abs(tile[0] - self.here[0]), abs(tile[1] - self.here[1])), abs(tile[0] - x) + abs(tile[1] - y)), default=(x, y))
        return [{"do": "travel", "x": x, "y": y}]

    def ground(self):
        """Heights of the tiles round her, None where nobody can walk."""
        if not hasattr(self, "_ground"):
            self._ground = blueprints.ground_heights(self.sit.observation, self.here) or {}
            for row in self.rows:
                kind = str(row.get("type", ""))
                if not row.get("item") and not row.get("mob") and not kind.startswith("/obj/structure/wild"):
                    self._ground[self.place(row)[:2]] = None
        return self._ground

    def is_open(self, x, y):
        """False for a tile she sees is taken."""
        return self.ground().get((x, y), 0) is not None

    def beside(self, place):
        """The way to a tile from which a station can be worked: a click over a corner fails when both sides of it are taken."""
        x, y = place[:2]
        dx, dy = self.here[0] - x, self.here[1] - y
        if abs(dx) + abs(dy) == 1 or (abs(dx) == abs(dy) == 1 and (self.is_open(x + dx, y) or self.is_open(x, y + dy))):
            return DONE
        lane = set(self.lanes())
        sides = [(x + sx, y + sy) for sx, sy in ((1, 0), (-1, 0), (0, 1), (0, -1)) if self.is_open(x + sx, y + sy)]
        if not sides:
            return self.walk(place, 1)
        side = min(sides, key=lambda tile: (tile not in lane, max(abs(tile[0] - self.here[0]), abs(tile[1] - self.here[1]))))
        return [{"do": "travel", "x": side[0], "y": side[1]}]

    def pick_up(self, row):
        """Fetch a loose thing in view into her bag."""
        if self.off(row, self.here) > 1:
            return self.walk(self.place(row), 1)
        hands = Hands(self)
        hands.take(row)
        if (row.get("size") or 4) <= hands.room:
            hands.do({"do": "equip"})
        return self.work(hands, f"pick up {row.get('name')}")

    # The shop ----------------------------------------------------------------------------------------------------

    def settle(self):
        """Find the ground for the workshop: DONE once it has a place, or the walk to the research bench it starts from."""
        if self.shop:
            return DONE
        bench = (self.sit.box.get("study") or {}).get("bench")
        if not bench:
            return DONE  # before the first bench everything is made where she stands
        if scripts.away(self.here, bench) > 2:
            return self.walk(tuple(bench), 1)
        x, y, z = bench
        best = None
        for dx, dy in ((0, -1), (0, 1), (1, 0), (-1, 0)):
            score = 0
            for step in range(1, SEEN + 1):
                if self.ground().get((x + dx * step, y + dy * step)) is None:
                    break
                score += 1 + sum(self.ground().get((x + dx * step + side * dy, y + dy * step + side * dx)) is not None for side in (1, -1))
            if score and (best is None or score > best[0]):
                best = (score, dx, dy)
        if not best:
            return DONE
        self.memo["shop"] = {"at": [x + best[1], y + best[2], z], "dir": [best[1], best[2]]}
        self._look()
        return DONE

    def lanes(self, aisle=0):
        """The tiles of a lane that stay free."""
        if not self.shop:
            return []
        (dx, dy), (x, y) = self.memo["shop"]["dir"], self.shop[:2]
        return [(x + dx * step + dy * aisle, y + dy * step + dx * aisle) for step in range(LANE)]

    def plot(self):
        """(tile, None) for the next station along the lanes, or (None, the step that shows her more of them)."""
        if not self.shop:
            step = goods.yard(self.sit)
            return (self.here[:2], None) if step == DONE else (None, step)
        dx, dy = self.memo["shop"]["dir"]
        level = self.memo["shop"].get("level", self.ground().get(self.here[:2], 0))
        margins = set()
        for name, site in (self.sit.box.get("prosperity") or {}).get("buildings", {}).items():
            margins |= {(x + sx, y + sy) for x, y in blueprints.footprint(dict(site, name=name)) for sx in (-1, 0, 1) for sy in (-1, 0, 1)}
        spoiled = {tuple(tile) for tile in self.memo.setdefault("no_plot", [])}
        for aisle in AISLES:
            for x, y in self.lanes(aisle):
                if (x, y) not in self.ground():
                    if scripts.away(self.here, (x, y, self.shop[2])) > SEEN:
                        return None, self.walk((x - dx, y - dy, self.shop[2]), 1)
                if self.ground().get((x, y)) is None:
                    break  # the lane ends here
                for side in (1, -1):
                    tile = (x + dy * side, y + dx * side)
                    height = self.ground().get(tile)
                    if height is not None and height == level and tile not in margins and tile not in spoiled:
                        return tile, None
        return None, None

    def lay_down(self, keep=()):
        """At the shop, before a trip: what she needs not carry stays there. DONE when there is nothing to lay down."""
        if not self.at_shop:
            return DONE
        hands = Hands(self)
        extra = [row for row in self.sit.me.get("items") or [] if isinstance(row, dict) and not self.is_kit(row)
                 and not any(fits(row.get("type"), key, row.get("name") or "") for key in keep)]
        for hand in ("active", "other"):
            row = getattr(hands, hand)
            if isinstance(row, dict) and any(row.get("type") == other.get("type") for other in extra):
                if hand == "other":
                    hands.swap()
                hands.do({"do": "drop"})
                hands.active = None
                extra = [other for other in extra if other.get("type") != row.get("type")]
        for row in extra[:8]:
            hands.empty().do({"do": "take", "item": row.get("type")}).do({"do": "drop"})
            hands.active = None
        return self.work(hands, "lay down what she needs not carry") or DONE if hands.steps else DONE

    # Hands -------------------------------------------------------------------------------------------------------

    def at_hand(self, needs, place=None):
        """True when all of these lie on her or within reach of a place."""
        return all(self.on_her(key) + sum(much(row) for row in self.lying(key, place) if self.off(row, self.here) <= SEEN) >= count for key, count in needs)

    def grip(self, hands, key, count, exactly=False):
        """Get so many of a stack into the working hand. False when they lie in several piles or a bag must be opened first: the steps so far do that."""
        piles = [row for row in (hands.active, hands.other) if isinstance(row, dict)]
        held = {row.get("ref") for row in piles}
        piles += [row for row in self.sit.me.get("items") or [] if isinstance(row, dict) and not any(row.get("type") == hand.get("type") and much(row) == much(hand) for hand in piles)]
        piles += [row for row in self.lying(key) if row.get("ref") not in held]
        piles = [row for row in piles if fits(row.get("type"), key, row.get("name") or "")]
        enough = [row for row in piles if much(row) >= count]
        if enough:
            row = min(enough, key=lambda row: (row.get("ref") not in held, much(row)))
            return hands.take(row, count if exactly else 0)
        # Piles laid down on one tile become one.
        for row in piles:
            if row.get("ref") and row.get("ref") not in held and self.off(row, self.here) == 0:
                continue
            hands.take(row)
            hands.do({"do": "drop"})
            hands.active = None
        return False

    def bring(self, needs, place):
        """Carry what a job away from the shop takes: DONE when all of it is on her or lies beside the place."""
        short = [(key, count) for key, count in needs if self.on_her(key) + sum(much(row) for row in self.lying(key, place)) < count]
        if not short:
            return DONE
        if not self.shop:
            return None
        if not self.at_shop:
            return self.walk(self.shop)
        if self.room() < 6 and (step := self.lay_down([key for key, _ in needs])) != DONE:
            return step
        hands = Hands(self)
        for key, count in short[:3]:
            rows = self.lying(key)
            if not rows:
                return None
            hands.take(rows[0], count if much(rows[0]) > count and much(rows[0]) > PILE / 2 else 0)
            if (rows[0].get("size") or 4) <= hands.room:
                hands.do({"do": "equip"})
                hands.room -= rows[0].get("size") or 4
                hands.active = None
        return self.work(hands, "take " + ", ".join(key.rsplit("/", 1)[-1] for key, _ in short[:3]))


STATIONS = tuple(sorted({used for used in (ways.CAMPFIRE, ways.STONE_ANVIL, ways.IRON_ANVIL, ways.FACED_ANVIL, ways.STEEL_ANVIL, ways.KILN, ways.BLOOMERY, ways.CLAMP,
                                           ways.CARBURIZING_POT, ways.CEMENTATION, ways.TOOLSMITH, ways.MILL)}))


def works(sit):
    """This turn's Works."""
    if getattr(sit, "works", None) is None:
        sit.works = Works(sit)
    return sit.works


def craft(work, way, runs):
    """A hand recipe. A thing that stands is made on the tile where it is to stand, everything else at the shop."""
    stands = way.makes.startswith("/obj/structure")
    main, each = way.takes[0]
    each = math.ceil(each)
    runs = 1 if stands else min(runs, max(1, PILE // each))
    needs = [(main, each * runs)] + [(key, math.ceil(count * runs)) for key, count in way.takes[1:]] + [(tool, 1) for tool in way.tools]
    if (step := work.settle()) != DONE:
        return step
    if stands:
        tile, step = work.plot()
        if tile is None:
            return step
        place = (*tile, work.here[2])
        if (step := work.bring(needs, place)) != DONE:
            return step
        if (step := work.walk(place)) != DONE:
            return step
    elif not work.at_hand(needs):
        if not work.shop or work.at_shop:
            return None
        return work.walk(work.shop)
    hands = Hands(work)
    if not work.grip(hands, main, each * runs):
        return work.work(hands, f"gather {way.takes[0][0].rsplit('/', 1)[-1]} in one pile", way=way)
    hands.do(dict({"do": "craft", "recipe": way.recipe}, **({"amount": runs} if runs > 1 else {})))
    work.attempt(way)
    return work.work(hands, f"make {way.recipe}", patience=120, way=way)


JOBS["craft"] = craft
