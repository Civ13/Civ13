"""First aid: what Ada does about her own wounds, and the bandages she keeps ready for them.

  tend()    a routine of hers (routines.py): what she carries goes on the worst wound; a hand held on it slows a grave one
            while she gets a bandage from whatever is quickest
  rest()    a routine too: she keeps out of harm's way while she is weak, and sees to her wounds first
  splint()  the same for a broken limb
  stock()   a job of hers (progress.py): a few bandages on her before she needs them
  herbs()   another: yarrow and milk thistle she passes come along
  antidote() another: tea of milk thistle, or charcoal, against the poison in her
  sweep()   before any job: sharp shards at her bare feet are thrown out of the way

What the game does with a wound (code/modules/organs/wound.dm, organs/internal/heart.dm): it bleeds a second for each point of its
damage, but one of more than 30 points bleeds until it is bandaged, and a big bite so drains a body within minutes. An empty hand held
on it slows that, a cord tied above it halves it, and both together stop it until the cord slips. A wound of more than 15 points
never closes without a bandage (needs.unclosed()), and each bandage covers one wound. A few such wounds hurt so much that they fell her
within two minutes, for good while they stay open (needs.pain()), so the deepest are bandaged first and small cuts not at all.

Poison, from a meal eaten with dirty hands, bad water or thirst, never leaves a body by itself: rest gives back all but that share of her
health. Milk thistle steeped in clean water takes it away (wild_herbs.dm), but only a handful of patches grow on a whole land. From the
Middle Ages on charcoal does, which an extraction kit crumbles fine enough to swallow (ores.dm).
Plain steps from an observation, as in goods.py: no sockets, no model.
"""
import time

import gear
import goods
import homestead
import maker
import needs
import prerequisites
import scripts
import study
import water
import ways
from maker import click

DONE = scripts.DONE
TEACHES = "herbalism"  # the chapter for bandages and splints
ENDLESS = 30  # damage above which a wound bleeds until it is bandaged
KEPT = 3  # dressings she carries: a pair of wolves leaves her two or three wounds that never close by themselves
CHEAP = 5  # logs a dressing may cost while nothing is at stake but a wound that does not close
FIRST, MORE = 40, 12  # logs the first dressing she carries, and any after it, may cost before she needs it
CLOSE = 7  # tiles she goes for yarrow, or for grass to twist into a cord
CORDS = (ways.ROPE, ways.TWINE)
PATCH = "/obj/structure/wild/flowers/wild_herb/yarrow"  # its leaves staunch a wound as a bandage does, and nobody has to learn that
THISTLES, THISTLE = "/obj/structure/wild/flowers/wild_herb/milk_thistle", "/obj/item/stack/medical/wild_herb/milk_thistle"  # where it grows, and a head of it
THISTLE_PLACE = "milk thistle"  # what memory.py calls the places where she saw it
HEADS = 2  # of them she takes along: each clears up to 60 points
STEEP = 10  # units of water one takes
SICK = 15  # points of poison from which a cure is worth the way to it
MEDICINE, EXTRACTOR = "apothecary", "/obj/item/weapon/reagent_containers/glass/extraction_kit"  # the chapter that teaches it
CRUMBLES = 30  # seconds she gives the kit
TEA_WORKS, COAL_WORKS = 420, 40  # seconds a cup of tea, and a piece of charcoal, takes to do its work
KNOT = 30  # seconds she gives a cord
THROW = 6  # tiles each way that a shard flies
SWEEPS, SWEPT = 3, 600  # goes at the shards about her, within so many seconds


def _damage(wound):
    return wound.get("damage") or 0


def grave(wound):
    """True for a wound she can bleed to death from. A hand or a cord on it only holds it for a while."""
    return needs.unclosed(wound) and (_damage(wound) > ENDLESS or bool(wound.get("artery_cut")))


def _or_wait(step):
    """A job's answer as a routine's."""
    return [{"do": "wait", "ticks": 50}] if step == study.LATER else None if step == DONE else step


def _makes(sit):
    """True where she learns from books and knows the recipes. Elsewhere she only uses what she carries."""
    return study.scholar(sit) is not None and getattr(sit.kit, "tree", None) is not None


# Wounds ---------------------------------------------------------------------------------------------------------


def tend(sit):
    """The next step for her wounds, or None when nothing more can be done for them now."""
    hurt = [row for row in sit.me.get("wounds") or [] if isinstance(row, dict) and row.get("zone")]
    if not hurt:
        return None
    steps, error = sit.kit.treat_plan(sit.me)
    treat = [{"skill": "treat", "target": 0}] if steps and not error else None
    if not _makes(sit):
        return treat
    works, down = maker.works(sit), needs.is_down(sit.me)
    if treat and not down:
        return works.out_of_the_water() or treat
    worst = max(filter(needs.unclosed, hurt), key=lambda row: (grave(row), _damage(row)), default=None)
    if not worst:
        return None
    urgent = grave(worst) or homestead.weak(sit)
    holds = grave(worst) and bool(worst.get("bleeding")) and not study.drafting(sit)  # what she makes with the draft wants both hands, and is soon made
    if holds and not works.lame and (step := press(sit, worst)):
        return step
    if down:  # nobody on the ground can do more than that
        return None
    if step := quick(sit, strip=urgent):
        return step
    if holds and (step := tie(sit, worst)):
        return step
    if urgent and TEACHES not in works.known:
        return _or_wait(study.study(sit, TEACHES, first=True))
    if urgent or (works.price("dressing") or CHEAP + 1) <= CHEAP:
        return _or_wait(works.get("dressing"))
    return None


def press(sit, wound):
    """An empty hand held on a wound. It stays there while it holds nothing, and the other one does the work (autopilot.favour())."""
    works, zone, side = maker.works(sit), str(wound["zone"]), sit.me.get("active_hand") or "right"
    hands, own = maker.Hands(works), zone[0] if zone[2:] in ("arm", "hand") else ""  # no hand reaches the arm it is on
    if own == side[0] or hands.active and not hands.other and not own:
        hands.swap()
    hands.put_away()
    hands.do({"do": "intent", "intent": "grab"}).do(click(sit.me.get("ref"), zone=zone)).do({"do": "intent", "intent": "help"})
    return works.work(hands, "press a hand on her wound")


def tie(sit, wound):
    """A cord tied above a wound on an arm or a leg, which holds for some minutes. None when there is no cord to be had here."""
    if wound.get("tourniquet") or str(wound["zone"])[1:2] != "_":
        return None
    works = maker.works(sit)
    if cord := next((key for key in CORDS if works.at_hand(key)), None):
        hands = maker.Hands(works)
        if works.grip(hands, cord):
            hands.do(click(sit.me.get("ref"), zone=wound["zone"]))
        return works.work(hands, "tie a cord above her wound", patience=KNOT)
    if scripts.amount(sit.me, "grass cutting") >= 2:
        return [{"do": "twist_twine", "target": 0}]
    grass = sit.nearest(sit.kit.skill_targets["cut_grass"][0])
    if grass and scripts._distance(grass) <= CLOSE and sit.carrying(lambda name: "sharpened flint" in scripts._lower(name)):
        return [{"do": "cut_grass", "target": grass["ref"]}]
    return None


def quick(sit, strip=False):
    """The next step towards a dressing from what is near: one of hers, yarrow in sight, or a bandage from cloth, leather or an old garment.

    A loincloth she wears will do too, and with strip any of her clothes. None when there is nothing of the kind."""
    works = maker.works(sit)
    if works.have("dressing"):
        return _or_wait(works.take_up("dressing"))
    return _pick(sit, works, PATCH, "pick yarrow to staunch a wound") or _from_cloth(sit, works, strip, wound=True)


def _patch(sit, kind):
    """The nearest patch of a healing herb close by that has something to pick, or None."""
    herb = sit.nearest(lambda row: str(row.get("type", "")).startswith(kind) and row.get("ripe"))
    return herb if herb and scripts._distance(herb) <= CLOSE else None


def _pick(sit, works, kind, why):
    """The step to a sprig of it, picked with an empty hand, or None when none grows close by."""
    herb = _patch(sit, kind)
    if not herb:
        return None
    if (step := works.beside(works.place(herb))) != DONE:
        return step
    return works.work(maker.Hands(works).empty().do(click(herb["ref"])), why)


def _from_cloth(sit, works, strip=False, wound=False):
    """The step to a bandage from stuff she has, or to rags from a garment. None without either."""
    if TEACHES not in works.known:
        return None
    if any(all(works.have(key) >= each for key, each in way.takes) for made in works.ways.options("dressing") for way in works.ways.by_key[made]
           if works.ways.open(way, works.known, works.era)):
        return _or_wait(works.get("dressing", works.have("dressing") + 1, depth=1))  # here and now: the shop can wait
    old = gear.spare(sit, strip, wound)
    return gear.tear(sit, old) if old else None


# Rest -----------------------------------------------------------------------------------------------------------


def rest(sit):
    """What she does while she stays out of harm's way: she sees to her wounds, then waits indoors, or where she is when she has no house.

    A beast in sight that she had better not meet she runs from first, unless she stands in her house."""
    if not homestead.staying(sit):
        return None
    beast = min((row for row in sit.observation.get("nearby") or [] if isinstance(row, dict) and sit.kit.dreads(sit.observation, row)), key=scripts._distance, default=None)
    if beast and not homestead.inside(sit.box, scripts.position(sit.me)):
        return [{"do": "flee", "target": beast["ref"]}]
    wet = maker.works(sit).out_of_the_water() if _makes(sit) else None
    return tend(sit) or homestead.shelter(sit) or wet or [{"do": "wait", "ticks": 50}]


# Dressings to carry ---------------------------------------------------------------------------------------------


def short(sit):
    """How many dressings are missing from what she should carry."""
    return max(0, KEPT - maker.works(sit).have("dressing"))


def due(sit):
    """True when she should see to her dressings: some are missing, or all of them lie at her shop."""
    works = maker.works(sit)
    return TEACHES in works.known and bool(short(sit) or not works.on_her("dressing"))


def worth(sit):
    """What the next dressing may cost her, in logs, while she only wants to carry it."""
    return MORE if maker.works(sit).have("dressing") else FIRST


def cost(sit):
    """What the next dressing would cost her, in logs, or None when she cannot make one. An old garment is there to be torn up."""
    works = maker.works(sit)
    return None if TEACHES not in works.known else 1.0 if gear.spare(sit) or not short(sit) else works.price("dressing")


def stock(sit):
    """The next step towards the dressings she carries: DONE once she has them on her."""
    works = maker.works(sit)
    if not short(sit):
        return works.take_up("dressing")
    return _from_cloth(sit, works) or works.get("dressing", KEPT)


def wanted(sit):
    """The kind of a healing herb close by that she should take along, or ""."""
    works = maker.works(sit)
    if works.lame:
        return ""
    return next((kind for kind, lacks in ((THISTLES, works.have(THISTLE) < HEADS), (PATCH, short(sit))) if lacks and _patch(sit, kind)), "")


def herbs(sit):
    """The next step towards the healing herbs she passes: DONE when none is close by that she lacks."""
    kind = wanted(sit)
    return _pick(sit, maker.works(sit), kind, "take a healing herb along") if kind else DONE


# Poison ---------------------------------------------------------------------------------------------------------


def sick(sit):
    """True while there is so much poison in her that a cure is worth the way to it, and none is at work yet."""
    return needs.poison(sit.me) >= SICK and time.time() >= (goods.memo(sit).get("cure") or 0)


def remedy(sit):
    """True when she can do something about it: tea in her mug, milk thistle she has or knows of, or charcoal and the kit for it."""
    if water.tea(water.mug(sit.observation), (water.TEA,)):
        return True
    if not sick(sit):
        return False
    works = maker.works(sit)
    heads = works.have(THISTLE) or _patch(sit, THISTLES) or scripts.known_water(sit, (THISTLE_PLACE,))
    return bool(heads and water.can_boil(sit.observation) or works.have(EXTRACTOR) or works.could(EXTRACTOR))


def antidote(sit):
    """The next step towards a cure for the poison in her: DONE once one is at work, None when she can get none."""
    works = maker.works(sit)
    if water.tea(water.mug(sit.observation), (water.TEA,)):
        return [{"do": "boil_water"}]  # tea in her mug is drunk before anything else (water.next_need)
    if not sick(sit):
        return DONE
    if works.lame:
        return study.LATER  # it takes both hands
    if water.can_boil(sit.observation):
        if works.have(THISTLE):
            step = works.take_up(THISTLE)
            return _steep(sit, works) if step == DONE else step
        if step := _pick(sit, works, THISTLES, "pick milk thistle against the poison"):
            return step
        if spot := scripts.known_water(sit, (THISTLE_PLACE,)):
            return study.LATER if homestead.night(sit) else works.walk(spot, scripts.WATER_SEEN)
    return _charcoal(sit, works)


def _steep(sit, works):
    """A head of milk thistle goes into clean water in her mug, which she fills and boils first."""
    mugs = [row for row in [*works.hands, *works.bag, *works.lying(ways.MUG)] if row and maker.fits(row.get("type"), ways.MUG)]
    cup = next((row for row in mugs if water.boiled(row) and water._liquid(row, "water") >= STEEP), None)
    return _onto(works, THISTLE, cup, "steep milk thistle against the poison", TEA_WORKS) if cup else scripts.water(sit, thirsty=False)


def _charcoal(sit, works):
    """A piece of charcoal crumbled in the extraction kit, then swallowed. None while she cannot make the kit."""
    if not works.have(EXTRACTOR) and not works.could(EXTRACTOR):
        return None
    for key in (EXTRACTOR, ways.CHARCOAL):
        kit = next((row for row in works.mine if maker.fits(row.get("type"), EXTRACTOR)), {})
        if water._liquid(kit, "") > water._liquid(kit, "charcoal"):  # with anything else in it the kit takes no charcoal
            hands = maker.Hands(works)
            hands.take(kit)
            hands.steps += water.pour_out(works.rows)
            return works.work(hands, "empty the extraction kit")
        if water._liquid(kit, "charcoal") > 0:
            hands = maker.Hands(works)
            hands.take(kit)
            goods.memo(sit)["cure"] = time.time() + COAL_WORKS
            return works.work(hands.do(click(sit.me.get("ref"), zone="mouth")), "swallow charcoal against the poison")
        if (step := works.get(key)) != DONE or (step := works.take_up(key)) != DONE:
            return step
    coal = next(row for row in works.mine if maker.fits(row.get("type"), ways.CHARCOAL))
    return _onto(works, EXTRACTOR, coal, "crumble charcoal in the extraction kit", patience=CRUMBLES)


def _onto(works, tool, target, why, cure=0, patience=0):
    """What her working hand holds, used on a thing of hers in the other hand. What comes out of the bag for it shows its ref only in the next look."""
    hands = maker.Hands(works)
    if target is not hands.other:
        hands.take(target)
        hands.swap()
    if not (hands.active and maker.fits(hands.active.get("type"), tool)):
        hands.put_away()
        works.grip(hands, tool)
    if ref := hands.other.get("ref"):
        hands.do(click(ref))
        if cure:
            goods.memo(works.sit)["cure"] = time.time() + cure
    return works.work(hands, why, patience)


# Broken limbs ---------------------------------------------------------------------------------------------------


def splint(sit):
    """The next step towards a splint on a broken limb of hers, or None. Only a splinted bone heals, and a hand on a loose arm holds nothing."""
    limb = sit.kit.loose_limb(sit.me)
    if not limb:
        return None
    if limb.get("dislocated"):
        return [{"do": "verb", "name": "Undislocate Joint", "choose": limb["zone"]}]
    if sit.carrying(lambda name: "splint" in scripts._lower(name)):
        return [{"skill": "treat", "target": 0}]
    if not _makes(sit):
        return None
    works = maker.works(sit)
    if TEACHES not in works.known:
        return _or_wait(study.study(sit, TEACHES))
    step = works.get(ways.SPLINT)
    return _or_wait(works.take_up(ways.SPLINT) if step == DONE else step)


# Sharp shards ---------------------------------------------------------------------------------------------------


def sweep(sit):
    """The step that keeps shards from her bare feet: one within reach is picked up, and by day all she has are thrown away. DONE when there is nothing to do.

    A step onto one costs five health and a fall (shards.dm). Failed knapping leaves them, and by night she can't see far enough to throw."""
    memo, works, sharp = goods.memo(sit), maker.works(sit), lambda row: maker.fits(row.get("type"), ways.SHARD)
    tries, since = memo.get("swept") or (0, 0)
    if time.time() - since >= SWEPT:
        tries = 0
    if None in works.here or tries >= SWEEPS or prerequisites.fields(sit.me, "worn_slots").get("shoes"):
        return DONE
    lies, (dx, dy) = [row for row in works.loose if sharp(row) and scripts._distance(row) <= 1], _past_the_shop(works)
    in_the_way = any(row.get("mob") and (row.get("dx") or 0) * dx > 0 and (row.get("dy") or 0) * dy > 0 for row in sit.observation.get("nearby") or [] if isinstance(row, dict))
    throws = not works.dark and not in_the_way
    rows = [row for row in works.mine if sharp(row)] if throws else []
    if not lies and not rows:
        return DONE
    memo["swept"] = [tries + 1, time.time()]
    hands = maker.Hands(works)
    for row in (rows + lies)[:4]:
        hands.take(row)
        if throws:
            hands.do({"do": "throw", "target": f"turf:{works.here[0] + dx},{works.here[1] + dy},{works.here[2]}", "soft": True})
        hands.use_up({"do": "equip", "soft": True})  # where it can't fly it goes into a pocket
    return works.work(hands, "get the sharp shards out of her way") or DONE


def _past_the_shop(works):
    """Where she throws them, from where she stands: past the back of her shop, away from its lanes."""
    dx, dy = (works.memo.get("shop") or {}).get("dir") or (0, 1)
    return -(dx + dy) * THROW, (dx - dy) * THROW
