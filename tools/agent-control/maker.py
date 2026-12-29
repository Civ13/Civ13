"""How Ada makes any thing the game has a recipe for: the next step towards so many of it.

ways.py knows the ways and their prices. Works.get() picks one and follows it: the tools and the station first, then
the parts, then the main stack, which is worked in the hand. The answer is a plan step as in goods.py, DONE when the
things are there, None when they cannot be got now, and LATER while a fire burns and nothing else is left to do.

Whatever a job makes is a thing in stock at the next look, so a job goes on from where it stands after a meal, a
night's sleep or a restart. Work with exact things goes out as raw game steps, in a plan step "work" (autopilot.py).

The workshop is a lane of open ground that starts at the research bench: the tile beside the bench is the shop, where
she stands to craft and keeps her stock. The first four stations stand round it, so that she can work them without
carrying anything; the rest stand along both sides of the lane.
"""
import json
import math
import time
import zlib

import beasts
import blueprints
import goods
import prerequisites
import scripts
import settling
import ways
from ways import fits

DONE, LATER = scripts.DONE, "later"
BOOK = "/obj/item/weapon/book"
JOBS = {}  # Way.how -> the job that does it: job(works, way, runs) (workshop.py)
UNDERWAY = {}  # Way.how -> what is left to do of a job already begun, asked before anything is gathered for a new one
ROUNDS = {}  # Way.recipe -> how many goes one firing takes at most
STORES = []  # (lies(works, key): how many of hers lie somewhere else, fetch(works, key, count): the step towards them, None when it isn't worth the way)
GOES = 8  # times a hand recipe is made before she looks around again
TRIES = 2  # times a way fails before it is left alone
SAME = 4  # times the same steps bring no change before a way is left alone
STUCK = 3  # times she sets out for a place and gets nowhere
ROUNDS_MADE = 5  # times she sets out from one place for another with the very same things before a job is going round in circles
TRODDEN = 300  # such walks she remembers
PAUSE = 600  # seconds a way is left alone
OVERDUE = 5  # half minutes a fire may take longer than it should
WAIT = 45  # seconds she waits for a fire before she turns to other work
DEPTH = 12  # a thing made of things made of things
FAITH = 1.5  # how much cheaper another way must be before she leaves the one she is at
SEEN = 4  # tiles round her in which she finds what lies about
BESIDE = 1  # and in which nothing hides a thing: further off a wall may stand between
DARK = 0.2  # light in which only what lies next to her is seen
AFLOAT = ("/obj/covers", "/obj/structure/vehicleparts", "/obj/structure/vehicle")  # a bridge, a raft or a boat keeps her dry over water
LANE = 7  # length of the lane, in tiles
AISLES = (0, 4, -4)  # lanes beside the first one, when that is full
YARD = 8  # tiles round the shop whose ground she remembers
SKETCHED = 4  # tiles from her bench within which it looks at a thing she made to learn from
CLUTTER = 8  # things made only to learn from that may lie at the shop
HEAP = 9  # tiles from the shop to the heap they are thrown on
SLOPE = 2  # how much higher or lower than the shop a station may stand
CROSS = ((0, 1), (1, 0), (0, -1), (-1, 0))  # the tiles straight beside another
CARTS = "/obj/structure/closet/crate/cart"  # they stand where somebody let go of them
DRAGGED = 20  # things she remembers to have dragged off, with the times she tried
ROAM = 12  # tiles between the places she looks from when she searches the land round the shop
ROAMS = 49  # such places, a square round the shop: when all are seen in vain she turns to other work
VISITS = 3  # times she sets out for one of them before she passes it over
FAR_WALK = 40  # tiles from which she goes by the map of the land
LEG = 2  # logs the walk to one such place is worth: animals and seeds become dearer with each she looks from in vain
RESTED = 1800  # seconds until a search in vain is forgotten: animals move about
LAIR = 10  # tiles round a strong beast she saw lately in which she looks for nothing
PILE = 50  # a stack holds no more of most things
SMALL = 2  # the largest thing a pocket takes
# How many she brings home from one trip. Fewer would mean walking for each.
BATCH = {ways.LOG: 12, ways.STONE: 30, ways.CLAY: 6, ways.ORE + "iron": 40, ways.ORE + "copper": 24, ways.ORE + "tin": 12, ways.ORE + "coal": 30}
# What stays on her when she lays the rest down at the shop.
KIT = (goods.BY_KEY["axe"].words, goods.BY_KEY["mug"].words, goods.BY_KEY["bucket"].words, ("book",), ("bandage", "yarrow"), ("milk thistle",), ("sharpened flint",))
METALS = ("copper", "bronze", "iron", "steel")  # what a tool is made of, best last
SELDOM = (ways.CAMPFIRE, ways.CLAMP, ways.STEPS)  # these leave the places round the shop to others
STATIONS = (ways.CAMPFIRE, "kiln", "anvil", ways.BLOOMERY, ways.CLAMP, ways.CARBURIZING_POT, ways.CEMENTATION, ways.TOOLSMITH, ways.MILL, ways.LOOM,
            ways.FURNACE, ways.STEAM_ENGINE, ways.LAMP, ways.BAKELIZER)
# What works only with another station at its side.
PARTNERS = {ways.TOOLSMITH: ("iron anvil", "anvil"), "iron anvil": (ways.TOOLSMITH,), ways.STEAM_ENGINE: (ways.FURNACE,)}
# What runs on the current of the steam engine stands in its row, to the east or west, so that one straight line of cable joins them.
WIRED = (ways.LAMP, ways.BAKELIZER)
LINE = 5  # tiles from the engine that line goes at most


def much(row):
    """How many there are of a listed thing. Half a log is no log to a recipe."""
    value = row.get("amount")
    return math.floor(value) if prerequisites.number(value) else 1


def whole(row):
    """How many there are of it with what lies beneath: the game names three piles of one stuff on a tile and counts the rest on the last of them."""
    beneath = prerequisites.fields(row, "more").get("amount")
    return much(row) + (math.floor(beneath) if prerequisites.number(beneath) else 0)


def oil(row):
    """The petroleum in a vessel or a machine."""
    held = prerequisites.fields(row, "liquids").get(ways.PETROLEUM) if "liquids" in (row or {}) else (row or {}).get("petroleum")
    return held if prerequisites.number(held) else 0


def flag(row, key):
    return prerequisites.flag((row or {}).get(key)) is True


def fineness(row):
    """How good the stuff of a tool is, by its name: 0 for flint, stone and wood."""
    first = scripts._lower(row.get("name")).split(" ")[0]
    return METALS.index(first) + 1 if first in METALS else 0


def click(ref, **extra):
    return dict({"do": "click", "target": ref}, **extra)


def spiral(index):
    """The cells of a square spiral, each beside the last: 0 is the middle."""
    x = y = 0
    dx, dy, leg, left, turns = 1, 0, 1, 1, 0
    for _ in range(index):
        x, y, left = x + dx, y + dy, left - 1
        if not left:
            dx, dy, turns = -dy, dx, turns + 1
            leg += turns % 2 == 0
            left = leg
    return x, y


def short(key):
    """The last word of a key, for her log."""
    return key.rsplit("/", 1)[-1]


class Hands:
    """Raw steps that move things between hands, bag and ground, with what each hand holds after them."""

    def __init__(self, works):
        self.works, self.steps = works, []
        self.active, self.other = works.hands
        self.room, self.pockets, self.racks = works.room(), works.pockets, [dict(rack) for rack in works.racks]

    def do(self, step):
        self.steps.append(step)
        return self

    def use_up(self, step):
        """A step that takes what the working hand holds out of it."""
        self.active = None
        return self.do(step)

    def swap(self):
        self.active, self.other = self.other, self.active
        return self.do({"do": "swap_hand"})

    def fits(self, row):
        """True when a thing still finds room on her."""
        size = row.get("size") or 4
        return size <= self.room or size <= SMALL and self.pockets > 0 or bool(self.works.rack(row, self.racks))

    def stow(self, row):
        """True when a thing still finds room on her, which is then taken: a small one in a pocket, a tool in a harness, the rest in her bag."""
        size, rack = row.get("size") or 4, self.works.rack(row, self.racks)
        if not self.fits(row):
            return False
        if size <= SMALL and self.pockets > 0:  # the game fills them first
            self.pockets -= 1
        elif rack:
            rack.update(places=rack["places"] - 1, room=rack["room"] - size)
        else:
            self.room -= size
        return True

    def put_away(self):
        """Lay down what the working hand holds: at the shop on the ground, on the way into the bag when it fits. A tool goes back into its harness."""
        if isinstance(self.active, dict):
            keeps = not self.works.at_shop or self.works.is_kit(self.active) or self.works.rack(self.active, self.racks)
            self.use_up({"do": "equip"} if keeps and self.stow(self.active) else {"do": "drop"})
        return self

    def empty(self):
        """The working hand is free after this. The draft she works from stays in a hand, and on the way what does not fit into the bag."""
        if isinstance(self.active, dict):
            if self.works.lame:
                self.put_away()
            elif isinstance(self.other, dict):
                if self._stays(self.active) and not self._stays(self.other):
                    self.swap()
                self.put_away()
            else:
                self.swap()
        return self

    def free(self, wanted):
        """At the shop the working hand is free after this, and what she wants to take along is still on her: False when she can carry no more."""
        hands = enumerate((self.active,) if self.works.lame else (self.active, self.other))
        for turn, row in sorted(hands, key=lambda hand: isinstance(hand[1], dict)):  # an empty one first
            needed = isinstance(row, dict) and wanted(row)
            if needed and not self.fits(row):
                continue
            if turn:
                self.swap()
            if isinstance(row, dict):
                self.use_up({"do": "equip"} if (needed or self.works.is_kit(row)) and self.stow(row) else {"do": "drop"})
            return True
        return False

    def _stays(self, row):
        if self.works.learning:
            return str(row.get("type", "")).startswith(BOOK)
        return not self.works.at_shop and not self.fits(row)

    def take(self, row, exactly=0):
        """Get a thing into the working hand, out of the other hand, the bag or from the ground beside her.

        With `exactly` only so many of a pile. False when they are still in the bag: a pile is split once it is in a hand."""
        ref, split = row.get("ref"), bool(exactly) and much(row) > exactly
        part = {"modifier": "alt", "choose": str(exactly)} if split else {}
        held = [isinstance(hand, dict) and ref is not None and hand.get("ref") == ref for hand in (self.active, self.other)]
        if held[0] and split:
            self.swap().put_away().do(click(ref, **part))
        elif held[1] and split:
            self.put_away().do(click(ref, **part))
        elif held[1]:
            self.swap()
        elif not held[0] and ref:
            self.empty().do(click(ref, **part))
        elif not held[0]:
            self.empty().do({"do": "take", "item": row.get("type")})
            self.active = dict(row)
            return not split
        self.active = dict(row, amount=exactly) if split else dict(row)
        return True


class Works:
    """What she has, knows and remembers this turn, and the next step towards what she wants."""

    def __init__(self, sit):
        self.sit, self.me = sit, sit.me
        self.here = scripts.position(sit.me)
        self.storey = prerequisites.fields(sit.observation, "here").get("storey") or 0  # floors above or below the ground
        self.memo = goods.memo(sit).setdefault("maker", {})
        self.ways = getattr(sit.kit, "ways", None) or ways.load()
        research = prerequisites.fields(sit.me, "research")
        self.known = frozenset(research.get("known") or ())
        self.begun = frozenset(chapter for chapter in research.get("open") or () if isinstance(chapter, str))  # what she could study now
        self.era = research.get("era") or 0
        skill = prerequisites.fields(sit.me, "skills").get("crafting")
        self.skill = skill if prerequisites.number(skill) else 99
        self.lame = any(isinstance(hand, dict) and hand.get("name") in scripts.TAKEN for hand in goods.hands(sit.me))  # the hand she does not work with holds nothing
        self.learning = ""  # a chapter whose recipes the draft she carries opens
        self.equipping = False  # she works on the pickaxe or the shovel for her mine
        self.asked = ()  # names of things that goods.py is gathering: they stay on her
        self.leash = ROAMS  # places she looks from at most for this turn's job
        self.far = {}  # key -> how many of hers lie where STORES tells
        self.doing = ""  # what this turn's step is for, in her log
        self.hands, self.bag = self._carried()
        # What she wears is taken off by its kind (Hands.take), so its ref stays out of these rows.
        self.worn = [{name: value for name, value in row.items() if name != "ref"}
                     for slot, row in prerequisites.fields(sit.me, "worn_slots").items() if isinstance(row, dict) and not slot.endswith("_store")]
        self.racks, dressed = self._racks(), prerequisites.fields(sit.me, "worn_slots")
        self.pockets = sum(pocket not in dressed for pocket in ("l_store", "r_store")) if dressed.get("uniform") else 0  # the free ones
        season = prerequisites.fields(sit.observation, "here").get("season")
        self.resting = frozenset(way.id for crop, seasons in ways.GROWS.items() if season and season not in seasons for way in self.ways.by_key.get(crop, ()))
        self.mine = [row for row in self.hands if row] + self.bag + self.worn
        self.rows = sorted((row for row in sit.observation.get("nearby") or [] if isinstance(row, dict) and scripts._distance(row) < 99), key=scripts._distance)
        self.loose = [row for row in self.rows if row.get("item") and row.get("ref") not in sit.ignored and row.get("ref") not in self.memo.get("left", ())]
        light = (sit.observation.get("here") or {}).get("light")
        self.dark = prerequisites.number(light) and light < DARK
        self._look()

    # What she sees and remembers ------------------------------------------------------------------------------

    def _carried(self):
        """((what the working hand holds, what the other holds), what is stowed away). Only a thing in a hand has a ref."""
        stowed, held = [row for row in self.me.get("items") or [] if isinstance(row, dict)], []
        for hand in goods.hands(self.me):
            if isinstance(hand, dict) and hand.get("name") not in scripts.TAKEN:
                row = next((row for row in stowed if (row.get("type"), row.get("name")) == (hand.get("type"), hand.get("name"))), None)
                if row:
                    stowed.remove(row)
                held.append(dict(row or {}, ref=hand.get("ref"), type=hand.get("type"), name=hand.get("name")))
            else:
                held.append(None)
        return tuple(held), stowed

    def _racks(self):
        """What still finds a place in the harnesses, sheaths and loops she wears: [{"name", "places", "room", "largest", "only"}]."""
        sheet, racks = getattr(getattr(self.sit.kit, "sheet", None), "rows", None) or {}, []
        for worn in prerequisites.fields(self.me, "worn_slots").values():
            for hung in (worn.get("accessories") or []) if isinstance(worn, dict) else []:
                holds = (sheet.get(hung.get("type")) or {}).get("holds") or {}
                if holds.get("only") or holds.get("places") == 1:
                    racks.append({"name": hung.get("name"), "places": hung.get("places") or 0, "room": hung.get("room") or 0,
                                  "largest": 2 ** (holds.get("size", 1) - 1), "only": holds.get("only") or []})
        return racks

    def rack(self, row, racks=None):
        """The harness, sheath or loop of hers that still takes a tool, or None. What hangs there is in nobody's way."""
        size, kind = row.get("size") or 4, str(row.get("type")) + "/"
        return next((rack for rack in (self.racks if racks is None else racks) if rack["places"] > 0 and size <= min(rack["room"], rack["largest"])
                     and (not rack["only"] or any(kind.startswith(taken + "/") for taken in rack["only"]))), None)

    def _look(self):
        at = self.memo.get("shop")
        self.shop = tuple(at["at"]) if at else None
        self.at_shop = bool(self.shop) and not self.storey and scripts.away(self.here, self.shop) == 0
        if self.storey:  # what stands and lies on the ground is out of sight, not gone
            for name, empty in (("stands", {}), ("burnt", []), ("fires", [])):
                self.memo.setdefault(name, empty)
            return
        if not self.set_out_here():  # what she laid out for a job is hers to pick up again once she has left it
            self.memo.pop("out", None)
        if self.shop and scripts.away(self.here, self.shop) < (2 if self.dark else SEEN):  # by night she sees things two tiles off
            lying = [[row.get("type"), row.get("name"), whole(row), row.get("condition"), oil(row)] for row in self.loose if self.reaches(self.shop, self.place(row))]
            close = scripts.away(self.here, self.shop) <= BESIDE
            if self._all_told(scripts.away(self.here, self.shop) + 1) and (lying or close):
                self.memo["stock"] = lying
            elif close:  # more lies there than one look can name: the rest is there for all she knows
                named = [row[:2] for row in lying]
                self.memo["stock"] = lying + [row for row in self.memo.get("stock") or [] if row[:2] not in named]
        standing, burnt = self.memo.setdefault("stands", {}), self.memo.setdefault("burnt", [])
        for row in self.rows:  # a lamp whose bulb is broken gives no light any more: another takes over beside it
            if fits(row.get("type"), ways.LAMP) and row.get("refusal") and list(self.place(row)) not in burnt:
                burnt.append(list(self.place(row)))
        for kind, place in list(standing.items()):
            row = self.row_at(place, kind)
            if not self._sound(row) if row else self._sees(place):
                standing.pop(kind)
        if self.shop:
            for row in self.rows:
                kind = str(row.get("type", ""))
                if not row.get("item") and any(fits(kind, used) for used in STATIONS) and scripts.away(self.place(row), self.shop) <= 2 * LANE and self._sound(row):
                    standing.setdefault(kind, list(self.place(row)))
        if machine := next((row for row in self.rows if fits(row.get("type"), ways.BAKELIZER)), None):
            self.memo["oil"] = 0 if flag(machine, "lit") else oil(machine)  # what is in it while it runs is spoken for
        self._look_at_fires()
        if self.shop and self._steps_to(self.shop) <= YARD:
            self.yard()  # what stands there is kept in mind for the hours when she can't see it

    def _all_told(self, reach):
        """True when her look names every loose thing so many tiles round her: the nearest come first, and where much lies about the list ends."""
        here = prerequisites.fields(self.sit.observation, "here")
        unlisted = here.get("unlisted")
        if unlisted is None:  # an older game doesn't tell what it left out
            return len(self.sit.observation.get("nearby") or []) < blueprints.LISTING_CAP or reach <= BESIDE
        if reach <= BESIDE and not here.get("unlisted_near"):  # what lies within arm's reach is always named
            return True
        return unlisted == 0 or reach < max((self._steps_to(self.place(row)) for row in self.rows if row.get("item")), default=0)  # its last ring may be cut short

    def _sees(self, place):
        """True for a place she is so close to that no wall hides what stands there."""
        return scripts.away(self.here, place) <= min(BESIDE, blueprints.sight_of(self.sit.observation))

    def _look_at_fires(self):
        """A fire of hers she sees is done with when what it makes lies there or in it, and has failed when it went out without that."""
        kept = []
        for fire in self.memo.get("fires") or []:
            place = tuple(fire["at"])
            station = self.row_at(place, fire["station"]) or {}
            if scripts.away(self.here, place) > (1 if self.dark else SEEN) or not station and not self._sees(place):
                kept.append(fire)
                continue
            if sum(whole(row) for row in self.lying(fire["makes"], place)) > fire["had"] or station.get("ready") and not flag(station, "lit"):
                continue
            if flag(station, "lit"):
                if time.time() > fire["until"]:
                    fire["until"], fire["late"] = time.time() + 30, fire.get("late", 0) + 1
                if fire.get("late", 0) <= OVERDUE:
                    kept.append(fire)
                    continue
            tries = self.memo.setdefault("tries", {})
            tries[fire["way"]] = tries.get(fire["way"], 0) + 1
        self.memo["fires"] = kept

    def soon(self):
        """True when a fire of hers is done so soon that it pays to wait for it."""
        return any(fire["until"] - time.time() < WAIT for fire in self.memo.get("fires") or [])

    def lit(self, row, way, makes, count, seconds, had=None):
        """Remember a fire she lights, so nothing it is making is gathered for again. had is how many lie there already."""
        place = self.place(row)
        self.memo["fires"] = [fire for fire in self.memo["fires"] if tuple(fire["at"]) != place] + [
            {"at": list(place), "station": row["type"], "way": way.id, "makes": makes, "count": count, "until": time.time() + seconds,
             "had": sum(whole(lying) for lying in self.lying(makes, place)) if had is None else had}]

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
        near = (lambda row: self.off(row, place) <= reach) if reach > 1 else (lambda row: self.reaches(place, self.place(row)))
        return [row for row in self.loose if fits(row.get("type"), key, row.get("name") or "") and near(row)]

    def stray(self, key):
        """A loose thing of this kind in view that lies neither at the shop nor set out for the job she is at, or None."""
        kept = [place for place in (self.shop or self.here, self.here if self.set_out_here() else None) if place]
        return next((row for row in self.lying(key, reach=SEEN + 1) if not any(self.reaches(place, self.place(row)) for place in kept)), None)

    def stock(self, key):
        """How many lie at the shop, as she saw it last, or beside her before she has one."""
        if not self.shop:
            return sum(whole(row) for row in self.lying(key))
        return sum(row[2] for row in self.memo.get("stock") or [] if fits(row[0], key, row[1] or ""))

    def stocked(self, words):
        """The best thing of these names that lies at the shop, as a row, or None."""
        rows = [{"type": row[0], "name": row[1], "condition": row[3] if len(row) > 3 else None} for row in self.memo.get("stock") or []]
        return max((row for row in rows if goods.named(row["name"], words)), key=goods.shape, default=None)

    def shape(self, thing):
        """What is left of a thing of hers that is sound enough to go on with, on her or at the shop, 0 when there is none."""
        if self.is_station(thing.makes):
            return float(bool(self.standing(thing.makes)))
        rows = [row for row in self.mine if goods.named(row.get("name"), thing.words)] + [self.stocked(thing.words) or {"condition": 0}]
        best = max(map(goods.shape, rows))
        return best if best > goods.WORN else 0.0

    def renew(self, thing):
        """The next step towards a sound one of a thing. Worn ones are kept, and do not count."""
        if self.shape(thing):
            return DONE
        return self.get(thing.makes, 1 if self.is_station(thing.makes) else self.have(thing.makes) + 1)

    def could(self, key, wider=False):
        """True when she could make one in this era with the chapters she knows, or (wider) could begin now."""
        return self.ways.could(key, self.known | self.begun if wider else self.known, self.era)

    def price(self, key):
        """What one of a thing would cost her now, in logs, or None when she cannot make it."""
        prices, bad = self.prices(), self.bad()
        return min((cost for used in self.ways.options(key) for way in self.ways.by_key[used] if self.ways.open(way, self.known, self.era, bad)
                    if (cost := self.cost(way, 1, prices)) is not None), default=None)

    def cost(self, way, count, prices):
        """What so many of a thing would cost her by this way, in logs, or None when she cannot make them so."""
        cost = self.ways.cost(way, count, prices, self._owns)
        return None if cost is None else cost + dict(self.weary()).get(way.search, 0)

    def _owns(self, key):
        """How many she has, with those she would have to fetch from where they lie."""
        if key not in self.far:
            self.far[key] = sum(lies(self, key) for lies, _ in STORES)
        return self.have(key) + self.far[key]

    def take_up(self, key):
        """A thing of hers from the shop onto her: DONE once she has it."""
        return DONE if self.is_station(key) or self.on_her(key) else self.load([(key, 1)])

    def put_down(self, key):
        """A thing of hers comes out of her hands or her bag onto the ground of the shop: DONE when none is on her."""
        row = next((row for row in self.mine if fits(row.get("type"), key, row.get("name") or "")), None)
        if not row:
            return DONE
        if self.shop and not self.at_shop:
            return self.walk(self.shop)
        hands = Hands(self)
        hands.take(row)
        return self.work(hands.use_up({"do": "drop"}), f"lay down the {row.get('name')}")

    def waste(self, key):
        """Remember a thing that was made only to learn from. What some way uses is worth keeping."""
        if key not in self.ways.used:
            self.memo["waste"] = (self.memo.get("waste") or [])[-60:] + [ways.path(key)]

    def useless(self, row):
        """True for something dense that is of no use where it stands: made only to learn from, or a cart somebody let go of."""
        kind = str(row.get("type", ""))
        return flag(row, "dense") and not row.get("mob") and (kind in (self.memo.get("waste") or ()) or kind.startswith(CARTS)) \
            and list(self.place(row)) not in list(self.memo.get("stands", {}).values())

    def clear_lanes(self):
        """The step that drags off what is of no use in the lanes, or None: a lane ends where something stands in it."""
        if self.storey or not self.shop:
            return None
        lanes = {tile for aisle in AISLES for tile in self.lanes(aisle)}
        return next((step for row in self.rows if self.useless(row) and self.place(row)[:2] in lanes and (step := self.drag_off(row))), None)

    def clear_out(self):
        """What was made only to learn from goes onto a heap once much of it lies about the shop: DONE when little does."""
        if step := self.clear_lanes():
            return step
        waste = self.memo.get("waste") or []
        junk = lambda row: row.get("type") in waste and not self.is_kit(row)  # noqa: E731
        carried = [row for row in self.bag if junk(row)]
        if not self.shop or not carried and sum(row[0] in waste for row in self.memo.get("stock") or []) < CLUTTER:
            return DONE
        if not carried and not self.at_shop:
            return self.walk(self.shop)
        room = self.room()
        for row in self.loose if self.at_shop else ():
            if junk(row) and self.reaches(self.here, self.place(row)) and (row.get("size") or 4) <= room and (step := self.pick_up(row)):
                return step
        if not carried:
            return DONE
        (dx, dy), heap = self.memo["shop"]["dir"], self.memo.get("heap")
        if not heap:
            heap = self.memo["heap"] = [self.shop[0] + dx * HEAP, self.shop[1] + dy * HEAP, self.shop[2]]
        step = self.walk(tuple(heap), 1)
        if step is None:  # there is no way there: here will do
            self.memo["heap"] = list(self.here)
        return self.work(self._unpack(Hands(self), carried[:8]), "throw what is of no use on the heap") if step in (DONE, None) else step

    def have(self, key):
        """How many she has, on her, at the shop and set out beside her. Of things that stand, whether she knows of one."""
        if self.is_station(key):
            return 1 if self.standing(key) else 0
        if key == ways.PETROLEUM:
            at_shop = [row[4] for row in self.memo.get("stock") or [] if len(row) > 4] if self.shop else map(oil, self.lying(ways.BUCKET))
            return math.floor(sum(map(oil, self.mine)) + sum(at_shop) + (self.memo.get("oil") or 0))
        poured = 0
        if key.startswith(ways.ORE):  # what lies in a melting pot already
            poured = sum(prerequisites.fields(row, "raw").get(short(key)) or 0 for row in self.vessels())
        beside = sum(whole(row) for row in self.lying(key) if self.shop and not self.reaches(self.shop, self.place(row))) if self.set_out_here() else 0
        return self.on_her(key) + self.stock(key) + beside + math.floor(poured)

    def set_out_here(self):
        """True while she stands where she laid out what a job takes."""
        return self.memo.get("out") == list(self.here)

    def vessels(self, key="vessel"):
        """Her melting pots or molds, on her or in view."""
        return [row for row in self.mine + self.lying(key, reach=SEEN) if fits(row.get("type"), key)]

    def is_station(self, key):
        return key.startswith("/obj/structure") or key in ways.GROUPS and ways.GROUPS[key][0].startswith("/obj/structure")

    def standing(self, key):
        """(type, place) of a station of hers that will do, or None."""
        for kind, place in self.memo.get("stands", {}).items():
            if fits(kind, key):
                return kind, tuple(place)
        for row in self.rows:
            if not row.get("item") and fits(row.get("type"), key) and self._sound(row):
                return row["type"], self.place(row)
        return None

    def _sound(self, row):
        """False for a lamp that burnt out, and for a fire that stands under water."""
        return not flag(row, "flooded") and (not fits(row.get("type"), ways.LAMP) or list(self.place(row)) not in self.memo.get("burnt", []))

    def is_kit(self, row):
        """True for what stays on her: food, the everyday things, the best one of each, and a shard, which she throws away by day (care.sweep)."""
        if self.sit.kit.is_food(row.get("name")) or fits(row.get("type"), ways.SHARD):
            return True
        words = next((words for words in KIT if goods.named(row.get("name"), words)), None)
        if not words:
            return False
        others = [one for one in self.mine if one is not row and goods.named(one.get("name"), words)]
        return not any((fineness(one), goods.shape(one)) > (fineness(row), goods.shape(row)) for one in others)

    def room(self):
        """What her bag still takes."""
        worn = prerequisites.fields(self.me, "worn_slots").get("back")
        room = worn.get("room") if isinstance(worn, dict) else None
        return room if prerequisites.number(room) else 0

    # Choosing a way --------------------------------------------------------------------------------------------

    def bad(self):
        """Ways that failed lately, and crops out of their season."""
        now, bad = time.time(), self.memo.setdefault("bad", {})
        for name in [name for name, until in bad.items() if until < now]:
            bad.pop(name)
        return self.resting.union(bad)

    def owned(self):
        return frozenset(used for used in self.ways.standing if self.have(used) >= 1)

    def prices(self):
        return self.ways.prices(self.known, self.era, self.owned(), self.bad(), self.weary())

    def weary(self):
        """(Way.search, logs) for what she has looked for in vain for a while: how much dearer that has become."""
        now = time.time()
        return frozenset((search, legs // 4 * 4 * LEG) for search, (legs, when) in (self.memo.get("sought") or {}).items()  # by fours, since every change prices all things anew
                         if legs >= 4 and now - when < RESTED and search.startswith(("game", "farm")))

    def choose(self, key, count):
        """The way she makes so many, kept while she is at it unless another has become far cheaper."""
        prices, bad = self.prices(), self.bad()
        chosen = self.memo.setdefault("chosen", {})
        open_ways = [way for used in self.ways.options(key) for way in self.ways.by_key[used] if self.ways.open(way, self.known, self.era, bad, self.learning)]
        costs = [(cost / (FAITH if way.id == chosen.get(key) else 1), way.id, way) for way in open_ways
                 if (cost := self.cost(way, count, prices)) is not None]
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
        self._judge()
        if not depth and (step := self.settle()) != DONE:
            return step
        have, trip = self.have(key), self.memo.get("trip") or ["", 0]
        if trip[0] == key and not self.equipping:  # what the pickaxe for that trip takes is no more than its parts need
            count = max(count, trip[1])
        if have >= count:
            if trip[0] == key:
                self.memo.pop("trip")
            self.memo.setdefault("chosen", {}).pop(key, None)
            return DONE
        if not self.is_station(key) and (row := self.stray(key)):
            return self.pick_up(row)
        coming = 0
        for fire in self.memo["fires"]:
            if fits(ways.path(fire["makes"]), key):
                if time.time() > fire["until"] and (step := self.beside(tuple(fire["at"]))) != DONE:
                    return step
                coming += fire["count"]
        if have + coming >= count:
            return LATER
        if depth > DEPTH:
            return None
        for _, fetch in STORES:
            if step := fetch(self, key, count - have - coming):
                return step
        for _ in range(6):
            way = self.choose(key, count - have - coming)
            if not way:
                return None
            step = self.follow(way, count - have - coming, depth)
            if step is not None:
                return step
            self.spoil(way, "no step")
        return None

    def get_all(self, needs, depth=0):
        """The next step towards all of these things, DONE when they are there. What burns is waited for last."""
        later = False
        for key, count in needs:
            step = self.get(key, min(count, 4 * PILE), depth)
            if step == LATER:
                later = True
            elif step != DONE:
                return step
        return LATER if later else DONE

    def follow(self, way, count, depth=0):
        """The next step of one way: its station, its tools, its parts, then the work itself."""
        step = UNDERWAY[way.how](self, way) if way.how in UNDERWAY else None  # what is done already is hers, whatever came of the rest
        if step is None:
            if self._failed(way):
                return None
            runs = min(math.ceil(count / way.count), ROUNDS.get(way.recipe, math.inf))
            step = self.prepare(way, runs, depth)
            if step == DONE:
                step = self.practise(depth) if way.skill > self.skill else JOBS[way.how](self, way, runs)
                if isinstance(step, list) and step[0].get("do") not in ("explore", "travel"):
                    self.memo.get("sought", {}).pop(way.search, None)  # she has found some
        if isinstance(step, list) and step[0].get("do") == "explore":
            step = self.roam(way.search)
        if isinstance(step, list) and not self.doing:
            self.doing = f"{way.how} for {short(way.makes)}"
        return step

    def prepare(self, way, runs=1, depth=0):
        """The next step towards everything a way takes, before the work itself."""
        return self.get_all([(key, 1) for key in way.stations + way.tools] + [(key, math.ceil(each * runs)) for key, each in way.takes[1:] + way.takes[:1]], depth + 1)

    def practise(self, depth=0):
        """The next step towards a thing she has never made: only new work makes a hand much better."""
        made, prices = self.memo.setdefault("made", []), self.prices()
        for _ in range(6):
            bad = self.bad()
            lessons = {way.id: way for way in self.ways.lessons if way.id not in made and way.skill <= self.skill and self.ways.open(way, self.known, self.era, bad)}
            way = lessons.get(self.memo.get("lesson"))
            if not way:
                costs = [(cost, name) for name, way in lessons.items() if (cost := self.cost(way, 1, prices)) is not None]
                if not costs:
                    return None
                way = lessons[min(costs)[1]]
                self.memo["lesson"] = way.id
            self.doing = self.doing or f"practise crafting on {short(way.makes)}"
            step = self.follow(way, 1, depth + 1)
            if step is not None:
                return step
            self.spoil(way, "no step")
        return None

    def _judge(self):
        """Whether what she set her hand to last turn came of it."""
        tried = self.memo.pop("attempt", None)
        if tried and "makes" in tried:
            tries = self.memo.setdefault("tries", {})
            if self.have(tried["makes"]) > tried["had"]:
                tries.pop(tried["way"], None)
                made = self.memo.setdefault("made", [])
                if tried["way"] not in made:
                    made.append(tried["way"])
            else:
                tries[tried["way"]] = tries.get(tried["way"], 0) + 1

    def _failed(self, way):
        """True when this way was tried and brought nothing, twice."""
        self._judge()
        if self.memo.setdefault("tries", {}).get(way.id, 0) >= TRIES:
            self.memo["tries"].pop(way.id)
            return True
        return False

    def attempt(self, way):
        """The steps of this turn should bring the thing itself: the next look tells whether they did."""
        self.memo["attempt"] = {"way": way.id, "makes": way.makes, "had": self.have(way.makes)}

    def work(self, steps, why, patience=0):
        """Raw game steps as a plan step. None when the same steps have changed nothing over and over."""
        if step := self.out_of_the_water():
            return step
        steps = goods.calm(self.me) + (steps.steps if isinstance(steps, Hands) else steps)
        sign = json.dumps([steps, list(self.here), sorted((row.get("type") or "", much(row), oil(row)) for row in self.mine)], sort_keys=True)
        last = self.memo.get("last") or ["", 0]
        self.memo["last"] = [sign, last[1] + 1 if last[0] == sign else 1]
        if self.memo["last"][1] >= SAME:
            self.memo["last"] = ["", 0]
            return None
        return [{"do": "work", "steps": steps, "patience": patience, "why": why}]

    # Moving about -----------------------------------------------------------------------------------------------

    def out_of_the_water(self):
        """The step onto the nearest dry tile when she stands in water, where a current breaks off all work, else None."""
        if not str(prerequisites.fields(self.sit.observation, "here").get("type", "")).startswith(goods.OPEN_WATER):
            return None
        if any(scripts._distance(row) == 0 and str(row.get("type", "")).startswith(AFLOAT) for row in self.rows):
            return None
        bank = min((tile for tile, height in self.ground().items() if height is not None), key=self._steps_to, default=None)
        return self.travel(*bank) if bank else None

    def travel(self, x, y):
        """The walk to a tile. She steps aside when somebody stands in her way, and it is None once that has not helped."""
        if tree := self.shut_in():
            return [{"do": "chop", "target": tree["ref"]}]
        goal, here = [x, y], list(self.here)
        if self._in_circles(goal):
            return None
        last = self.memo.get("walk") or [None, None, 0, 0]
        same = last[0] == goal
        stood = last[2] + 1 if same and last[1] == here else 0  # times she set out from here for it in vain
        tries = last[3] + (stood > 0) if same else 0
        self.memo["walk"] = [goal, here, stood, tries]
        if tries > STUCK * 3:
            self.memo.pop("walk")
            return None
        if stood >= STUCK:
            aside = [name for name, (dx, dy) in blueprints.DIRS.items() if self.is_open(self.here[0] + dx, self.here[1] + dy)]
            if aside:
                return [{"do": "move", "dir": aside[tries % len(aside)]}]
        return self._stretch(goal) or [{"do": "travel", "x": x, "y": y}]

    def _stretch(self, goal):
        """The next stretch of a long way by the map of the land, or None: the game's own search looks only so far to either side."""
        if self.storey or self._steps_to(goal) <= FAR_WALK:
            return None
        route = self.memo.get("route") or {}
        if route.get("to") != goal:
            route = self.memo["route"] = {"to": goal, "way": settling.way_to(settling.region_of(self.sit), self.here, [tuple(goal)])[0]}
        return settling.follow(route, self.here)

    def _in_circles(self, goal):
        """True when she has set out on this walk over and over while nothing she has changed: two steps of a job undo each other."""
        things = [sorted((row.get("type") or "", much(row), oil(row)) for row in self.mine), self.memo.get("stock"), self.memo.get("stands")]
        sign = str(zlib.crc32(json.dumps([goal, list(self.here), things], sort_keys=True).encode()))
        trodden = self.memo.setdefault("trodden", {})
        times = trodden.pop(sign, 0) + 1
        if times > ROUNDS_MADE:
            return True
        trodden[sign] = times  # the newest stands last
        while len(trodden) > TRODDEN:
            trodden.pop(next(iter(trodden)))
        return False

    def shut_in(self):
        """The tree that has grown across the only way out of where she stands, or None."""
        if any(self.is_open(self.here[0] + dx, self.here[1] + dy) for dx, dy in ((0, 1), (1, 0), (0, -1), (-1, 0))):
            return None
        is_tree = self.sit.kit.skill_targets["chop"][0]
        return next((row for row in self.rows if scripts._distance(row) == 1 and 0 in (row.get("dx"), row.get("dy")) and is_tree(row)), None)

    def walk(self, place, reach=0):
        """The walk to a place, DONE once she is there."""
        if self.shop and not reach and tuple(place) == self.shop:
            if step := self.free_shop():
                return step
            place = self.shop  # it may have moved
        if scripts.away(self.here, place) <= reach:
            return DONE
        x, y = place[:2]
        if reach:
            x, y = min(((x + dx, y + dy) for dx in range(-reach, reach + 1) for dy in range(-reach, reach + 1) if (dx or dy) and self.is_open(x + dx, y + dy)),
                       key=lambda tile: (self._steps_to(tile), abs(tile[0] - x) + abs(tile[1] - y)), default=(x, y))
        return self.travel(x, y)

    def roam(self, search, middle=None):
        """The walk to the next place to look from: round the shop (or another place) in widening circles, so that a search never leads far away.

        Each kind of search goes on where it found something last. None once she has looked everywhere, or as far out as the job is worth."""
        x, y = (middle or self.shop or self.here)[:2]
        leg, stood, visits = ((self.memo.setdefault("roam", {}).get(search) or [1, None]) + [0])[:3]
        if leg >= self.leash:  # another job led her farther out than this one is worth
            leg, stood, visits = 1, None, 0
        now, cut_off = time.time(), self.memo.setdefault("cut off", {})  # the places no way led to, until when
        while leg < self.leash:
            goal = tuple(at + ROAM * off for at, off in zip((x, y), spiral(leg)))
            if stood == list(self.here) or visits >= VISITS:
                cut_off[f"{goal[0]},{goal[1]}"] = now + PAUSE
            elif self._steps_to(goal) > 2 and cut_off.get(f"{goal[0]},{goal[1]}", 0) < now and not self.in_lair(goal):
                self.memo["roam"][search] = [leg, list(self.here), visits + 1]
                if not visits:
                    sought = self.memo.setdefault("sought", {})
                    sought[search] = [(sought.get(search) or [0])[0] + 1, now]
                return [{"do": "travel", "x": goal[0], "y": goal[1]}]
            leg, stood, visits = leg + 1, None, 0
        self.memo["roam"].pop(search, None)
        self.memo["cut off"] = {place: until for place, until in cut_off.items() if until > now}
        return None

    def in_lair(self, tile):
        """True near a place where she has seen a strong beast lately."""
        return bool(beasts.about(self.sit.box, (tile[0], tile[1], self.here[2]), LAIR))

    def _steps_to(self, tile):
        return max(abs(tile[0] - self.here[0]), abs(tile[1] - self.here[1]))

    def bars(self, row):
        """True for what nobody walks over. A barrel is a loose thing, and bars the way all the same. A fire burns whoever does, and steps lead under the ground."""
        return not row.get("mob") and (flag(row, "dense") or str(row.get("type", "")).startswith((ways.CAMPFIRE, ways.STEPS)))

    def ground(self):
        """Heights of the tiles round her, None where nobody can walk. What the dark or her walls hide stands where she last saw it."""
        if not hasattr(self, "_ground"):
            self._ground = blueprints.ground_heights(self.sit.observation, self.here) or {}
            barred = {self.place(row)[:2]: flag(row, "dense") for row in sorted(self.rows, key=lambda row: bool(flag(row, "dense"))) if self.bars(row)}
            self._low = {tile for tile, dense in barred.items() if not dense and self._ground.get(tile) is not None}  # a hand reaches over these
            self._ground.update(dict.fromkeys(barred))
            sight = 0 if any(self.here[:2] in blueprints.interior(site) for site in self._buildings()) else blueprints.sight_of(self.sit.observation)
            for name, height in self.memo.get("yard", {}).items():
                tile = tuple(map(int, name.split(",")))
                if height is None and tile in self._ground and self._steps_to(tile) > sight:
                    self._ground[tile] = None
        return self._ground

    def is_open(self, x, y):
        """False for a tile she sees is taken."""
        return self.ground().get((x, y), 0) is not None

    def reaches(self, tile, place):
        """True when a thing can be clicked from a tile: a click over a corner fails when both sides of it are taken."""
        dx, dy = tile[0] - place[0], tile[1] - place[1]
        return max(abs(dx), abs(dy)) == 0 or abs(dx) + abs(dy) == 1 \
            or abs(dx) == abs(dy) == 1 and any(self.is_open(*side) or side in self._low for side in ((place[0] + dx, place[1]), (place[0], place[1] + dy)))

    def beside(self, place):
        """The way to a tile from which a thing can be worked or picked up: the shop when that is one. None when every side of it is taken.

        What is of no use and stands on one of its sides is dragged off then."""
        if self.reaches(self.here, place):
            return DONE
        if self.shop and self.reaches(self.shop, place):
            return self.walk(self.shop)
        x, y = place[:2]
        lane = set(self.lanes())
        sides = [(x + sx, y + sy) for sx, sy in CROSS if self.is_open(x + sx, y + sy)]
        if sides:
            return self.travel(*min(sides, key=lambda tile: (tile not in lane, self._steps_to(tile))))
        if self._steps_to(place) > BESIDE:  # nearer by she sees what stands round it
            return self.walk(place, BESIDE)
        if not any(self.bars(row) for row in self.rows if self.off(row, place) == 0):  # in the water, say
            return self.walk(place)
        return next((step for row in self.rows if self.useless(row) and self._straight(row, place) and (step := self.drag_off(row))), None)

    def walled_in(self, row):
        """True for a thing out of her reach that has something solid on all four sides."""
        x, y = self.place(row)[:2]
        return not self.reaches(self.here, (x, y)) and not any(self.is_open(x + sx, y + sy) for sx, sy in CROSS)

    def _straight(self, row, place):
        """True for a thing that stands on one of the four tiles straight beside a place."""
        return tuple(at - to for at, to in zip(self.place(row), place[:2])) in CROSS

    def pick_up(self, row):
        """Fetch a loose thing in view into her bag, or into a hand when it does not fit."""
        hands = Hands(self)
        size = self.takes_up(row)
        full = hands.active and hands.other and size and not any(map(hands.fits, (row, hands.active, hands.other)))
        if not self.reaches(self.here, self.place(row)):
            step = self.beside(self.place(row))
        elif full and self.shop and not self.at_shop:
            return self.go_home()
        else:
            hands.take(row)
            if not size or hands.fits(row):
                hands.do({"do": "equip", "soft": True})
                for more in self._alike(row):  # they go onto the same pile in the bag
                    hands.active = None
                    hands.take(more)
                    hands.do({"do": "equip", "soft": True})
            step = self.work(hands, f"pick up {row.get('name')}")
        if step is None:
            self.memo["left"] = (self.memo.get("left") or [])[-20:] + [row.get("ref")]
        return step

    def _alike(self, row):
        """Up to three more piles of the same stuff within reach that go into her bag with this one."""
        total, more = much(row) + self.on_her(str(row.get("type"))), []
        for other in self.loose if prerequisites.number(row.get("amount")) else ():
            if other is not row and other.get("type") == row.get("type") and self.reaches(self.here, self.place(other)) and total + much(other) <= PILE and len(more) < 3:
                total += much(other)
                more.append(other)
        return more

    def takes_up(self, row):
        """The room a loose thing takes in her bag: none for a tool that goes into a harness, or for more of what is there, until that pile is full."""
        joins = any(held.get("type") == row.get("type") and much(held) + much(row) <= PILE and prerequisites.number(row.get("amount")) for held in self.bag)
        return 0 if joins or self.rack(row) else row.get("size") or 4

    # The shop ----------------------------------------------------------------------------------------------------

    def settle(self):
        """Find the ground for the workshop: DONE once it has a place, or the walk to the research bench it starts from.

        Before she has a bench it starts where she stands."""
        bench = (self.sit.box.get("study") or {}).get("bench")
        if self.shop and not (bench and (self.memo["shop"].get("camp") or scripts.away(self.shop, bench) > 1)):
            return self.free_shop() or self.clear_lanes() or (self.go_home() if self.memo.get("home") else DONE)
        if bench and scripts.away(self.here, bench) > 2:
            return self.walk(tuple(bench), 1)
        self._pick_ground(bench)
        return DONE

    def _pick_ground(self, bench):
        """The shop comes to the side of the bench with the most open ground, or to where she stands. False when no side is free."""
        x, y, z = bench or self.here
        best = None
        for dx, dy in ((0, -1), (0, 1), (1, 0), (-1, 0)):
            score = 0
            for step in range(1, SEEN + 1):
                if self.ground().get((x + dx * step, y + dy * step)) is None:
                    break
                score += 1 + sum(self.ground().get((x + dx * step + side * dy, y + dy * step + side * dx)) is not None for side in (1, -1))
            if score and (best is None or score > best[0]):
                best = (score, dx, dy)
        if best:
            self.memo["shop"] = {"at": [x + best[1], y + best[2], z] if bench else [x, y, z], "dir": [best[1], best[2]], **({} if bench else {"camp": True})}
            self._look()
        return best is not None

    def free_shop(self):
        """The step that clears the shop's own tile of what has come to stand there, or None while it is free: nobody can work on a tile that is barred.

        What is of use there, or won't come away, keeps it, and the shop moves to another side of the bench."""
        if self.storey or not self.shop or self._steps_to(self.shop) > BESIDE:
            return None
        row = next((row for row in self.rows if flag(row, "dense") and not row.get("mob") and self.off(row, self.shop) == 0), None)
        if not row:
            return None
        used = list(self.place(row)) in list(self.memo.get("stands", {}).values())
        if not used and (step := self.drag_off(row)):
            return step
        bench = (self.sit.box.get("study") or {}).get("bench")
        if bench and scripts.away(self.here, bench) <= 2 and self._pick_ground(bench):
            return None
        return self.drag_off(row) if used else None

    def drag_off(self, row, first=True):
        """The step that drags a thing to where it bars nothing, as anybody would: None when it won't come or there is no such place.

        What she drags stands on the tile she has just left, so she walks one tile past the place it is to have. With no side open to take
        hold of it from, something of no use beside it goes first."""
        tried, name = self.memo.setdefault("dragged", {}), str(row.get("ref"))
        if tried.get(name, 0) >= TRIES or not row.get("ref"):
            return None
        x, y = self.place(row)[:2]
        ways_off = [way for dx, dy in CROSS if (way := self._way_off((x + dx, y + dy)))]
        if not ways_off:
            beside = [other for other in self.rows if self.useless(other) and self._straight(other, (x, y))]
            return next((step for other in beside if (step := self.drag_off(other, False))), None) if first else None
        way = min(ways_off, key=lambda way: self._steps_to(way[0]) + len(way))
        if self.here[:2] != way[0]:
            if not (step := self.travel(*way[0])):  # nobody gets there
                tried[name] = TRIES
            return step
        times = tried.pop(name, 0) + 1
        tried[name] = times  # the newest stands last
        while len(tried) > DRAGGED:
            tried.pop(next(iter(tried)))
        hands = Hands(self).empty().do({"do": "intent", "intent": "grab"}).do(click(row["ref"], modifier="ctrl"))
        for (x, y), (to_x, to_y) in zip(way, way[1:]):
            side = next(side for side, off in blueprints.DIRS.items() if off == (to_x - x, to_y - y))
            hands.do({"do": "move", "dir": side, "soft": True})
        hands.do({"do": "verb", "name": "Stop Pulling", "soft": True})
        return self.work(hands, f"drag the {row.get('name')} out of the way", patience=60)

    def _way_off(self, start):
        """The tiles somebody walks from a start who drags a thing off, or None. It is left on the last but one, off the lanes and the places beside them."""
        ground, z = self.ground(), self.here[2]
        if ground.get(start) is None:
            return None
        yard = {**self.yard(), **ground} if self.shop else ground
        lanes = {tile for aisle in AISLES for tile in self.lanes(aisle)}
        taken = self.built() | lanes | {(x + dx, y + dy) for x, y in lanes for dx, dy in CROSS}
        near = [place for place in (self.shop, (self.sit.box.get("study") or {}).get("bench")) if place]
        came, queue = {start: None}, [start]
        for x, y in queue:
            onward = [(x + dx, y + dy) for dx, dy in CROSS if ground.get((x + dx, y + dy)) is not None and abs(ground[x + dx, y + dy] - ground[x, y]) <= SLOPE / 2]
            beyond = next((tile for tile in onward if tile != came[x, y]), None)
            if beyond and (x, y) not in taken and all(scripts.away((x, y, z), tuple(place)) > BESIDE for place in near) and self._clears(yard, (x, y)):
                way = [beyond, (x, y)]
                while came[way[-1]]:
                    way.append(came[way[-1]])
                return way[::-1]
            for tile in onward:
                if tile not in came:
                    came[tile] = (x, y)
                    queue.append(tile)
        return None

    def lanes(self, aisle=0):
        """The tiles of a lane that stay free."""
        if not self.shop:
            return []
        (dx, dy), (x, y) = self.memo["shop"]["dir"], self.shop[:2]
        return [(x + dx * step + dy * aisle, y + dy * step + dx * aisle) for step in range(LANE)]

    def yard(self):
        """Heights of the ground round the shop as she saw it last, None where something stands."""
        kept = self.memo.setdefault("yard", {})
        if not getattr(self, "_yard_seen", False):
            self._yard_seen = True
            for (x, y), height in self.ground().items():
                if max(abs(x - self.shop[0]), abs(y - self.shop[1])) <= YARD:
                    kept[f"{x},{y}"] = height
            kept.setdefault(f"{self.shop[0]},{self.shop[1]}", self.ground().get(self.here[:2], 0))
        return {tuple(map(int, name.split(","))): height for name, height in kept.items()}

    def plot(self, kind):
        """(tile, None) for a new station by the lanes, or (None, the step that shows her more of them)."""
        if not self.shop:
            step = goods.yard(self.sit)
            return (self.here[:2], None) if step == DONE else (None, step)
        yard, (dx, dy), z = self.yard(), self.memo["shop"]["dir"], self.shop[2]
        near = [yard[tile] for tile in self.lanes() if yard.get(tile) is not None]
        level = near[0] if near else 0  # of the shop, or beside it when a fire burns there
        taken = self.built() | {tuple(place[:2]) for place in self.memo.get("stands", {}).values()}
        partner = self._partner(kind)
        lane = set(self.lanes())

        def free(tile):
            height = yard.get(tile)
            return height is not None and abs(height - level) <= SLOPE and tile not in taken

        wired = {tuple(place[:2]) for station, place in self.memo.get("stands", {}).items() if any(fits(station, used) for used in WIRED)}
        wired |= {tuple(place[:2]) for place in self.memo.get("burnt", [])}  # the cable goes on under these

        def row_of(tile, but=None):  # the free places in an engine's row that a straight cable reaches, nearest first
            found = []
            for side in (1, -1):
                for off in range(1, LINE + 1):
                    spot = (tile[0] + side * off, tile[1])
                    if spot in wired:
                        continue
                    if spot == but or yard.get(spot) is None or abs(yard[spot] - level) > SLOPE:
                        break
                    if spot not in lane and spot not in taken:
                        found.append((off, spot))
            return [spot for _, spot in sorted(found)]

        def round_it(tile):
            return [(tile[0] + sx, tile[1] + sy) for sx in (-1, 0, 1) for sy in (-1, 0, 1) if (sx or sy) and (tile[0] + sx, tile[1] + sy) not in lane]

        def fine(tile):
            if not free(tile) or partner and scripts.away((*tile, z), partner) != 1:
                return False
            if kind == ways.FURNACE:  # it wants room for an engine, and for what runs on that
                return any(free(engine) and len(row_of(engine, tile)) >= len(WIRED) for engine in round_it(tile))
            return kind != ways.STEAM_ENGINE or len(row_of(tile)) >= len(WIRED)

        if any(fits(kind, used) for used in WIRED):
            engine = self.standing(ways.STEAM_ENGINE)
            return next(iter(row_of(engine[1][:2])), None) if engine else None, None

        sketch = self.learning and not any(fits(kind, used) for used in STATIONS + SELDOM)  # made only to learn from: the bench looks at what stands near it
        for aisle in () if sketch else AISLES:
            for step, (x, y) in enumerate(self.lanes(aisle)):
                if (x, y) not in yard and scripts.away(self.here, (x, y, z)) > SEEN and (walk := self.walk((x, y, z), 1)) not in (None, DONE):
                    return None, walk
                if yard.get((x, y)) is None:
                    break  # the lane ends here
                for side in (1, -1):
                    tile = (x + dy * side, y + dx * side)
                    if fine(tile) and not (step < 2 and kind in SELDOM):
                        return tile, None
        # No room by the lanes: any place near the shop where it blocks no way.
        bench = (self.sit.box.get("study") or {}).get("bench") or self.shop
        spots = [tile for tile in yard if fine(tile) and tile not in lane and 1 < scripts.away((*tile, z), self.shop) and self._clears(yard, tile)
                 and (not sketch or scripts.away((*tile, z), tuple(bench)) <= SKETCHED)]
        far = -1 if sketch else 1  # the places nearest the shop are kept for what is used
        return min(spots, default=None, key=lambda tile: (far * scripts.away((*tile, z), self.shop), tile)), None

    def built(self):
        """The tiles of her buildings with those round them, and the ways down into her mines: nothing else is put there."""
        taken = {tuple(tile) for tile in (self.memo.get("pit") or {}).get("taken", ())}
        for site in self._buildings():
            taken |= {(x + sx, y + sy) for x, y in blueprints.footprint(site) for sx in (-1, 0, 1) for sy in (-1, 0, 1)}
        return taken

    def _buildings(self):
        return [dict(site, name=name) for name, site in (self.sit.box.get("prosperity") or {}).get("buildings", {}).items()]

    def _partner(self, kind):
        """The place of the station that a new one has to stand beside, or None."""
        found = next((found for key, others in PARTNERS.items() if fits(kind, key) for other in others if (found := self.standing(other))), None)
        return found[1] if found else None

    def _clears(self, yard, tile):
        """True when the free ground round a tile stays in one piece once something stands on it."""
        ring = [yard.get((tile[0] + sx, tile[1] + sy)) is not None for sx, sy in ((0, 1), (1, 1), (1, 0), (1, -1), (0, -1), (-1, -1), (-1, 0), (-1, 1))]
        return any(ring[::2]) and sum(ring[index] != ring[index - 1] for index in range(8)) <= 2

    def go_home(self):
        """Her bag and hands are full: carry it all to the shop and lay it down. DONE once that is done."""
        self.memo["home"] = True
        step = self.walk(self.shop) if self.shop else DONE
        if step == DONE:
            step = self.lay_down()
        if step in (DONE, None):
            self.memo.pop("home")
        return step

    def lay_down(self, keep=(), kit=True):
        """At the shop, before a trip: what she needs not carry stays there, without kit her everyday tools too. DONE when there is nothing to lay down."""
        if not self.at_shop:
            return DONE
        needless = [row for row in self.needless(keep, kit) if row in self.bag]
        hands = Hands(self)
        for hand in ("active", "other"):
            if (row := getattr(hands, hand)) and not self._wanted(row, keep, kit):
                if hand == "other":
                    hands.swap()
                hands.use_up({"do": "drop"})
        return (self.work(self._unpack(hands, needless[:8]), "lay down what she needs not carry") or DONE) if hands.steps or needless else DONE

    def needless(self, keep=(), kit=True):
        """What she carries and needs not for a job with these tools. What hangs in a harness weighs nothing and stays."""
        racked = {rack["name"] for rack in self.racks}
        return [row for row in list(self.hands) + self.bag if row and row.get("in") not in racked and not self._wanted(row, keep, kit)]

    def _wanted(self, row, keep, kit=True):
        return kit and self.is_kit(row) or any(fits(row.get("type"), key, row.get("name") or "") for key in keep) or goods.named(row.get("name"), self.asked)

    def carries(self, rows, keep):
        """True when she finds room for all these things in her bag, her pockets and her hands beside what she keeps."""
        hands = Hands(self)
        free = sum(not row or not self._wanted(row, keep, False) for row in self.hands[:1 if self.lame else 2])
        return sum(not hands.stow(row) for row in rows) <= free

    def _unpack(self, hands, rows):
        """Things come out of the bag onto the ground."""
        for row in rows:
            hands.empty().do({"do": "take", "item": row.get("type")}).use_up({"do": "drop"})
        return hands

    def set_out(self, needs):
        """What a job takes comes out of the bag onto the ground beside her, where each thing can be picked by itself: DONE once it lies there."""
        rows = [row for row in self.bag if any(fits(row.get("type"), key, row.get("name") or "") for key, _ in needs)]
        self.memo["out"] = list(self.here)
        return self.work(self._unpack(Hands(self), rows[:8]), "set out what she needs") if rows else DONE

    # Hands -------------------------------------------------------------------------------------------------------

    def open_draft(self, hands):
        """The draft she makes something from goes into the hand she does not work with."""
        is_book = lambda row: isinstance(row, dict) and str(row.get("type", "")).startswith(BOOK)  # noqa: E731
        if self.learning and not is_book(hands.active) and not is_book(hands.other) and (book := next(filter(is_book, self.bag), None)):
            hands.take(book)
            hands.swap()
        return hands

    def at_hand(self, key, count=1):
        """True when so many are on her or within reach."""
        return self.on_her(key) + sum(much(row) for row in self.lying(key)) >= count

    def grip(self, hands, key, count=1, exactly=False):
        """Get so many of a stack into the working hand. False when the steps so far only gather several piles into one, or open the bag."""
        held = [row for row in (hands.active, hands.other) if isinstance(row, dict)]
        refs = {row.get("ref") for row in held}
        piles = held + self.bag + self.worn + [row for row in self.lying(key) if row.get("ref") not in refs]
        piles = [row for row in piles if fits(row.get("type"), key, row.get("name") or "")]
        enough = [row for row in piles if much(row) >= count]
        if enough:
            return hands.take(min(enough, key=lambda row: (row.get("ref") not in refs, not row.get("ref"), much(row))), count if exactly else 0)
        # A pile clicked with another in the hand takes that one in.
        heap = max((row for row in piles if row.get("ref") and row["ref"] not in refs), key=much, default=None)
        for row in piles:
            if row is not heap:
                hands.take(row)
                hands.use_up(click(heap["ref"]) if heap else {"do": "drop"})
        return False

    def load(self, needs, keep=()):
        """Take these along, from beside her or from the shop: the step for it, None when they are not there or she can carry no more. keep is what else she wants on her."""
        if row := next((row for key, _ in needs for row in self.lying(key) if not self.shop or not self.reaches(self.shop, self.place(row))), None):
            return self.pick_up(row)
        if not self.shop:
            return None
        if not self.at_shop:
            return self.walk(self.shop)
        wanted, taken = [key for key, _ in needs] + list(keep), []
        if self.room() < 8 and (step := self.lay_down(wanted)) != DONE:
            return step
        hands = Hands(self)
        for key, count in needs[:4]:
            row = next(iter(self.lying(key)), None)
            if not row:
                return None
            if not hands.free(lambda held: self._wanted(held, wanted, False)):  # the rest is for another trip
                break
            hands.take(row, count if much(row) >= 2 * count else 0)
            if hands.stow(row):
                hands.use_up({"do": "equip"})
            taken.append(short(key))
        return self.work(hands, "take " + ", ".join(taken)) if taken else None

    def at_station(self, key, needs=()):
        """(the station, None) once she can work it with all of these at hand, or (None, the next step)."""
        found = self.standing(key)
        if not found:
            return None, None
        kind, place = found
        if self.shop and self.reaches(self.shop, place):  # worked from the shop, where everything lies
            if not self.at_shop and not all(self.at_hand(need, count) for need, count in needs):
                return None, self.walk(self.shop)
        else:
            there = self.reaches(self.here, place)
            lacking = [(need, count) for need, count in needs if self.on_her(need) + sum(much(row) for row in self.lying(need, place)) < count
                       and not (there and self.at_hand(need, count))]
            if lacking:
                return None, self.load(lacking)
        if (step := self.beside(place)) != DONE:
            return None, step
        row = self.row_at(place, key)
        if not row:
            self.memo["stands"].pop(kind, None)  # it is gone
        return row, None


def works(sit):
    """This turn's Works."""
    if getattr(sit, "works", None) is None:
        sit.works = Works(sit)
    return sit.works


def craft(work, way, runs):
    """A hand recipe. A thing that stands is made on the tile where it is to stand, everything else at the shop."""
    stands = way.makes.startswith(ways.SOLID)
    if way.both and work.lame:
        return None
    main, each = way.takes[0]
    each = math.ceil(each)
    runs = 1 if stands else min(runs, GOES, max(1, PILE // each))
    needs = [(main, each * runs)] + [(key, math.ceil(count * runs)) for key, count in way.takes[1:]] + [(tool, 1) for tool in way.tools]
    if stands:
        tile, step = work.plot(way.makes)
        if tile is None:
            return step
        place = (*tile, work.here[2])
        away = [(key, count) for key, count in needs if work.on_her(key) + sum(much(row) for row in work.lying(key, place)) < count]
        # What lies at the shop is in reach from a tile beside it.
        if away and not (work.shop and scripts.away(place, work.shop) <= 1 and not work.at_shop and work.here != place):
            return work.load(away)
        if (step := work.walk(place)) != DONE:
            return step
    elif not all(work.at_hand(key, count) for key, count in needs):
        return work.walk(work.shop) if work.shop and not work.at_shop else None
    hands = work.open_draft(Hands(work))
    if way.both:  # the second material first, then the hand for the other one is made free
        held, many = needs[1]
        if not work.grip(hands, held, many):
            return work.work(hands, f"gather {short(held)} in one pile")
        if (row := hands.other) and not (fits(row.get("type"), main, row.get("name") or "") and much(row) >= each * runs):
            hands.swap().put_away()
    if not work.grip(hands, main, each * runs):
        return work.work(hands, f"gather {short(main)} in one pile")
    for _ in range(runs):  # the game makes one at a time
        hands.do({"do": "craft", "recipe": way.recipe})
    work.attempt(way)
    return work.work(hands, f"make {way.recipe}", patience=60 + 60 * runs)


JOBS["craft"] = craft
