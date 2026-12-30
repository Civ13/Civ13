"""What Ada wears, arms herself with and carries things in (tools/agent-control/gear.py), without the game."""
import sys
import unittest
from pathlib import Path
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parent))

from test_progress import AXE, BENCH, item, lay, logs, look, me, recipe, situation  # noqa: E402

import autopilot  # noqa: E402
import gear  # noqa: E402
import maker  # noqa: E402
import progress  # noqa: E402
import prosperity  # noqa: E402
import routines  # noqa: E402
import ways  # noqa: E402

BODY = ["chest", "groin", "legs", "arms"]
UNDER = {"slots": ["uniform"], "covers": BODY, "warms": BODY, "warm_to": -34, "patched": 1, "takes": ["utility", "decor", "cape", "armor"], "takes_one": ["utility", "armor"]}
LOINCLOTH, ROBE, SANDALS = ("/obj/item/clothing/under/loinleather", "/obj/item/clothing/under/customtribalrobe", "/obj/item/clothing/shoes/sandal")
WARPLATE, HEADBAND = "/obj/item/clothing/suit/armor/plate", "/obj/item/clothing/head/helmet/hatchigane"
CLOSED = "/obj/item/clothing/head/helmet/dragoon"
SHEATH = "/obj/item/clothing/accessory/storage/knifesheath"
HARNESS, POUCH, CAPE = "/obj/item/clothing/accessory/storage/harness", "/obj/item/clothing/accessory/storage/belt_pouch", "/obj/item/clothing/suit/straw_rain_cape"
BASKET, FRAME, COAT = "/obj/item/weapon/storage/backpack/pack_basket", "/obj/item/weapon/storage/backpack/pack_frame", "/obj/item/clothing/suit/storage/coat"
SHEET = {  # as the game answers gear_sheet
    LOINCLOTH: dict(UNDER, name="leather loincloth"),
    ROBE: dict(UNDER, name="tribal robe", sun=30),
    SANDALS: {"name": "sandals", "slots": ["shoes"], "slow": -0.2, "covers": []},
    WARPLATE: {"name": "bone armor", "slots": ["suit"], "slow": 0.5, "covers": BODY, "armor": {"melee": 39, "arrow": 52}, "rain": 10, "takes": ["cape"], "takes_one": ["cape"]},
    HEADBAND: {"name": "hatchigane headband", "slots": ["head"], "covers": ["head"], "warms": ["head"], "warm_to": -114, "armor": {"melee": 26, "arrow": 27}},
    CLOSED: {"name": "dragoon helmet", "slots": ["head"], "covers": ["head", "face"], "warms": ["head", "face"], "warm_to": -114, "armor": {"melee": 60, "arrow": 60, "gun": 20}},
    HARNESS: {"name": "leather harness", "slots": [], "hangs": "utility", "covers": [], "holds": {"places": 4, "size": 3, "space": 12, "only": ["/obj/item/weapon/material/hatchet", "/obj/item/weapon/hammer"]}},
    SHEATH: {"name": "knife sheath", "slots": [], "hangs": "utility", "covers": [], "holds": {"places": 1, "size": 3, "space": 4}},
    POUCH: {"name": "leather belt pouch", "slots": ["belt"], "hangs": "decor", "covers": [], "holds": {"places": 6, "size": 2, "space": 12}},
    CAPE: {"name": "straw rain cape", "slots": ["suit"], "cape": 1, "covers": ["chest"], "warms": ["chest"], "warm_to": -14, "rain": 70, "takes": ["cape"], "takes_one": ["cape"]},
    BASKET: {"name": "pack basket", "slots": ["back"], "holds": {"places": None, "size": 3, "space": 18}},
    FRAME: {"name": "pack frame", "slots": ["back"], "slow": 0.3, "holds": {"places": None, "size": 4, "space": 28}},
    COAT: {"name": "leather coat", "slots": ["suit"], "coat": 1, "covers": BODY, "warms": BODY, "warm_to": -34},
}
WEAR = ways.Ways([
    recipe("tribal robe", ROBE, "weaving", (ways.CLOTH, 3)),
    recipe("sandals", SANDALS, "weaving", (ways.LOG, 1)),
    recipe("pack basket", BASKET, "weaving", (ways.LOG, 4)),
    recipe("bone armor", WARPLATE, "padded_armor", (ways.LOG, 10)),
    recipe("campfire", ways.CAMPFIRE, "", (ways.LOG, 4)),
    recipe("loom", ways.LOOM, "weaving", (ways.PLANK, 8)),
    recipe("digging stick", ways.PLOUGH + "/digging_stick", "", (ways.LOG, 2)),
], {})
RIVER = {"ref": "turf:52,50,1", "name": "river", "type": "/turf/floor/beach/water/deep/river", "dx": 2, "dy": 0}


def wearing(**slots):
    """worn_slots as the game lists them: {slot: kind, (kind, row) or (kind, row, [what hangs from it])}."""
    out = {}
    for slot, what in slots.items():
        kind, row, hung = (*(what if isinstance(what, tuple) else (what,)), {}, [])[:3]
        out[slot] = dict(item(SHEET.get(kind, {"name": slot})["name"], kind, ref=f"[0x{slot}]"), **row)
        if hung:
            out[slot]["accessories"] = [item(SHEET[one]["name"], one, ref=f"[0x{slot}{number}]") for number, one in enumerate(hung)]
    return out


def on_ground(kind, dx=0, dy=0, **kw):
    return lay(item(SHEET[kind]["name"], kind, ref=f"[0xg{SHEET[kind]['name']}]", **kw), dx, dy)


def told(sit, *left_out):
    """The game has answered about everything but these."""
    sit.kit.sheet.learn([kind for kind in SHEET if kind not in left_out], SHEET)
    return sit


def dressed(near=(), box=None, terrain=(), feel="cool", worn=None, answered=True, **kw):
    """Ada with a sheet the game has filled in, in a loincloth unless told otherwise."""
    state = me(worn_slots=wearing(**(worn if worn is not None else {"uniform": LOINCLOTH})), dress={"feel": feel, "skin": "dry"}, **dict({"known": ["weaving"]}, **kw))
    sit = situation(look(state, near, terrain=terrain, light=1), box)
    sit.kit.ways, sit.kit.sheet = WEAR, gear.Sheet()
    return told(sit) if answered else sit


def outfit(cold=0, era=0, *kinds, **worn):
    pieces = [gear.Piece(kind, dict(SHEET[kind], carries=gear._carries(SHEET[kind]))) for kind in kinds]
    pieces += [gear.Piece(kind, dict(SHEET[kind], carries=gear._carries(SHEET[kind])), at=slot) for slot, kind in worn.items()]
    best = gear.best(pieces, cold, era)
    return {slot: piece.row["name"] for slot, piece in best.worn.items() if piece}, [(piece.row["name"], on) for piece, on in best.hung]


def said(steps):
    """Steps in short: what is done to what."""
    out = []
    for step in steps:
        what = step.get("target") or step.get("item") or step.get("slot") or step.get("name") or ""
        out.append(f"{step['do']} {what}".strip())
    return out


class SheetTests(unittest.TestCase):
    def test_the_game_is_asked_about_what_she_has_and_can_make_a_few_kinds_a_turn(self):
        sit = dressed(answered=False)
        plan = gear.look(sit)
        self.assertFalse(plan.whole)
        self.assertEqual((plan.next, gear.dress(sit)), ("", gear.DONE))  # nothing is changed or made before the game has told about it
        asked = sit.kit.sheet.ask()
        self.assertEqual(asked[0], LOINCLOTH)
        self.assertEqual(set(asked), {LOINCLOTH, ROBE, SANDALS, BASKET})
        many = gear.Sheet()
        for number in range(40):
            many.get(f"/obj/item/clothing/{number}", later=number < 20)
        self.assertEqual(many.ask(), [f"/obj/item/clothing/{number}" for number in range(20, 20 + gear.ASKED)])

    def test_the_autopilot_puts_the_question_and_keeps_the_answer(self):
        class Client:
            asked = []

            def request(self, action, args):
                self.asked.append((action, args["types"]))
                return {"ok": True, "result": {"sheet": {kind: SHEET[kind] for kind in args["types"] if kind in SHEET}}}

        sheet = gear.Sheet()
        sheet.get(ROBE)
        sheet.get("/obj/item/clothing/unheard_of")
        autopilot.ask_gear(Client(), sheet)
        self.assertEqual(Client.asked, [("gear_sheet", [ROBE, "/obj/item/clothing/unheard_of"])])
        self.assertEqual((sheet.get(ROBE)["name"], sheet.get("/obj/item/clothing/unheard_of"), sheet.ask()), ("tribal robe", {}, []))

    def test_a_game_that_tells_nothing_about_clothes_is_left_alone(self):
        sit = situation(look(me()))
        self.assertIsNone(gear.look(sit))
        self.assertEqual(gear.dress(sit), gear.DONE)
        self.assertIsNone(gear.wash(sit))


class OutfitTests(unittest.TestCase):
    def test_she_picks_warm_clothes_armor_and_the_larger_bag(self):
        self.assertEqual(outfit(0, 0, ROBE, WARPLATE, HEADBAND, SANDALS, FRAME, uniform=LOINCLOTH, back=BASKET)[0],
                         {"uniform": "tribal robe", "suit": "bone armor", "head": "hatchigane headband", "shoes": "sandals", "back": "pack frame"})

    def test_what_hangs_from_clothes_is_hung_where_it_goes(self):
        worn, hung = outfit(0, 0, ROBE, WARPLATE, HARNESS, POUCH, CAPE)
        self.assertEqual((worn["suit"], sorted(hung)), ("bone armor", [("leather belt pouch", "uniform"), ("leather harness", "uniform"), ("straw rain cape", "suit")]))

    def test_two_of_a_kind_do_not_make_her_change_all_day(self):
        self.assertEqual(outfit(0, 0, SANDALS, shoes=SANDALS)[0], {"shoes": "sandals"})
        pieces = [gear.Piece(SANDALS, dict(SHEET[SANDALS], carries=(0, 0)), at=at) for at in ("", "shoes")]
        self.assertEqual(gear.best(pieces, 0, 0).worn["shoes"].at, "shoes")

    def test_a_second_layer_warms_little_and_a_torn_robe_hardly_dresses_her(self):
        piece = lambda kind, shape=1.0: gear.Piece(kind, dict(SHEET[kind], carries=(0, 0)), shape)  # noqa: E731
        one = gear.warmth(gear.Outfit({"uniform": piece(ROBE)}), -20)
        two = gear.warmth(gear.Outfit({"uniform": piece(ROBE), "suit": piece(COAT)}), -20)
        self.assertAlmostEqual(one, 0.48)
        self.assertAlmostEqual(two - one, 0.096)
        self.assertEqual(gear.warmth(gear.Outfit({"uniform": piece(ROBE)}), -40), 0)
        self.assertGreater(gear.worth(gear.Outfit({"uniform": piece(LOINCLOTH)}), 0, 0) + 0.1, gear.worth(gear.Outfit({"uniform": piece(ROBE, 0.2)}), 0, 0))

    def test_a_coat_is_left_for_the_heat_of_a_house(self):
        self.assertEqual(outfit(0, 0, COAT, uniform=ROBE)[0], {"uniform": "tribal robe"})


class MouthTests(unittest.TestCase):
    """On the live land she forged a dragoon helmet, put it on, and could neither eat nor drink: every bite and gulp ended with "is in the way!"."""

    def test_a_helmet_over_the_face_is_neither_worn_nor_made(self):
        self.assertEqual(outfit(0, 0, CLOSED, HEADBAND, ROBE)[0]["head"], "hatchigane headband")
        self.assertNotIn("head", outfit(0, 0, CLOSED, ROBE)[0])
        self.assertNotIn("head", outfit(0, 0, uniform=ROBE, head=CLOSED)[0])
        forge = ways.Ways([recipe("dragoon helmet", CLOSED, "", (ways.LOG, 2)), recipe("hatchigane headband", HEADBAND, "", (ways.LOG, 2))], {})
        sit = dressed([dict(BENCH, dx=3)], worn={"uniform": ROBE, "back": BASKET, "shoes": SANDALS, "suit": WARPLATE})
        sit.kit.ways = forge
        self.assertEqual(gear.look(sit).next, HEADBAND)

    def test_the_one_she_wears_comes_off_before_anything_else(self):
        beside = dict(RIVER, dx=1, ref="turf:51,50,1", sickness=0)

        def turn(head, **kw):
            sit = dressed(terrain=[beside], worn={"uniform": ROBE, "head": head} if head else {"uniform": ROBE}, water=20, **kw)
            return routines.Routines().choose(sit)
        step = turn(CLOSED)
        self.assertEqual((step.name, step.plan[0]["why"]), ("bare her mouth", "take off the dragoon helmet to eat and drink"))
        self.assertEqual(said(step.plan[0]["steps"]), ["take [0xhead]", "drop"])
        held = turn(CLOSED, left=item("stone blocks", "/obj/item/stack/material/stone", 3), right=AXE)
        self.assertEqual(said(held.plan[0]["steps"])[-2:], ["take [0xhead]", "drop"])
        self.assertGreater(len(held.plan[0]["steps"]), 2)  # a hand is made free first
        for head in (HEADBAND, None):
            self.assertEqual(turn(head).name, "drink")

    def test_an_open_one_takes_its_place(self):
        sit = dressed([on_ground(HEADBAND)], worn={"uniform": ROBE, "head": CLOSED})
        step = gear.dress(sit)[0]
        self.assertEqual((step["why"], said(step["steps"])), ("put on the hatchigane headband", ["take [0xhead]", "drop", "click [0xghatchigane headband]", "equip head"]))
        self.assertIsNone(gear.bare_mouth(dressed(worn={"uniform": ROBE, "head": HEADBAND})))
        self.assertIsNone(gear.bare_mouth(situation(look(me()))))  # a game that tells nothing about clothes


class DressTests(unittest.TestCase):
    def test_she_changes_into_the_better_garment_and_takes_up_what_fell_from_her_pockets(self):
        sit = dressed([on_ground(ROBE)], worn={"uniform": LOINCLOTH, "l_store": ("/obj/item/weapon/flint", {"name": "flint"})})
        step = gear.dress(sit)[0]
        self.assertEqual(step["why"], "put on the tribal robe")
        self.assertEqual(said(step["steps"]), ["take [0xuniform]", "drop", "click [0xgtribal robe]", "equip uniform", "click [0xl_store]", "equip"])
        self.assertEqual([bool(one.get("soft")) for one in step["steps"]], [False] * 4 + [True] * 2)
        self.assertEqual(gear.memo(sit)["left"], [50, 50, 1])  # she comes back to it if she is called away

    def test_the_armor_over_it_comes_off_first_and_goes_on_again(self):
        sit = dressed([on_ground(ROBE)], worn={"uniform": LOINCLOTH, "suit": WARPLATE}, known=["weaving", "padded_armor"])
        self.assertEqual(said(gear.dress(sit)[0]["steps"]),
                         ["take [0xsuit]", "drop", "take [0xuniform]", "drop", "click [0xgtribal robe]", "equip uniform", "click [0xsuit]", "equip suit"])

    def test_what_hung_from_the_old_garment_goes_onto_the_new_one(self):
        sit = dressed([on_ground(ROBE)], worn={"uniform": (LOINCLOTH, {}, [HARNESS, POUCH])})
        steps = gear.dress(sit)[0]["steps"]
        off = [one for one in steps if one["do"] == "verb"]
        self.assertEqual([(one["name"], one["target"], one.get("choose")) for one in off],
                         [("Remove Accessory", "[0xuniform]", "leather harness"), ("Remove Accessory", "[0xuniform]", None)])
        self.assertEqual(said(steps)[-4:], ["click [0xuniform0]", "click [0xgtribal robe]", "click [0xuniform1]", "click [0xgtribal robe]"])

    def test_a_harness_is_hung_on_and_a_poorer_sheath_in_its_place_comes_off_first(self):
        harness = item("leather harness", HARNESS)
        step = gear.dress(dressed(right=harness, worn={"uniform": ROBE}))[0]
        self.assertEqual((step["why"], said(step["steps"])), ("hang the leather harness on", ["click [0xuniform]"]))
        sit = dressed(right=harness, worn={"uniform": (ROBE, {}, [SHEATH])})
        self.assertEqual([(what, slot, piece.row["name"]) for what, slot, piece in gear.changes(sit, gear.look(sit))],
                         [("take off", "uniform", "knife sheath"), ("hang", "uniform", "leather harness")])
        step = gear.dress(sit)[0]
        self.assertEqual(step["steps"][-2:], [{"do": "verb", "name": "Remove Accessory", "target": "[0xuniform]"}, {"do": "drop"}])

    def test_her_things_go_from_the_old_bag_into_the_new_one_first(self):
        axe = dict(AXE, **{"in": "pack basket"})
        sit = dressed([on_ground(FRAME)], worn={"uniform": ROBE, "back": BASKET}, items=[axe])
        step = gear.dress(sit)[0]
        self.assertEqual(step["why"], "move her things into the pack frame")
        self.assertEqual(said(step["steps"]), [f"take {AXE['type']}", "click [0xgpack frame]", "drop"])
        self.assertTrue(all(one["soft"] for one in step["steps"]))  # what does not fit stays beside it, and the rest goes on
        empty = dressed([on_ground(FRAME)], worn={"uniform": ROBE, "back": BASKET})
        self.assertEqual(said(gear.dress(empty)[0]["steps"]), ["take [0xback]", "drop", "click [0xgpack frame]", "equip back"])

    def test_a_piece_that_will_not_go_on_is_left_alone_for_a_while(self):
        sit = dressed([on_ground(ROBE)])
        for _ in range(gear.TRIES):
            self.assertIn("tribal robe", gear.dress(sit)[0]["why"])
            gear.memo(sit).pop("left")
        self.assertEqual(gear.dress(sit), gear.DONE)
        self.assertIn(ROBE, gear.memo(sit)["no"])

    def test_what_the_bench_has_yet_to_look_at_stays_beside_it(self):
        made = "craft sandals > " + SANDALS
        for seen, slot in (([], None), ([SANDALS], "shoes")):
            box = {"study": {"tried": {"padded_armor": [made]}, "row": {"subject": "padded_armor", "inspected": seen}}}
            with self.subTest(seen=seen):
                changes = gear.changes(sit := dressed([on_ground(SANDALS)], box, opened=["padded_armor"]), gear.look(sit))
                self.assertEqual([where for _, where, _ in changes], [slot] if slot else [])

    def test_she_goes_back_for_clothes_she_left_lying(self):
        box = {"work": {"gear": {"left": [57, 50, 1]}}}
        sit = dressed(box=box)
        self.assertTrue(gear.due(sit, gear.look(sit)))
        self.assertEqual(gear.dress(sit), [{"do": "travel", "x": 56, "y": 50}])
        far = dressed(box={"work": {"gear": {"left": [250, 50, 1]}}})
        self.assertEqual(gear.dress(far), gear.DONE)


class MakingTests(unittest.TestCase):
    def test_her_first_outfit_is_a_bag_and_then_what_is_easiest_for_each_bare_place(self):
        def outfit(**worn):
            made = []
            while (plan := gear.look(dressed(worn=worn, known=["weaving", "padded_armor"]))).pressing:
                made.append(plan.next)
                worn[SHEET[plan.next]["slots"][0]] = plan.next
            return made

        self.assertEqual(outfit(uniform=LOINCLOTH), [BASKET, SANDALS, WARPLATE, ROBE])
        self.assertEqual(outfit(uniform=ROBE, back=FRAME), [SANDALS, WARPLATE])
        with patch.object(gear, "DEAR", 10):  # a costly armor is no part of it, and waits its turn
            self.assertEqual(outfit(uniform=LOINCLOTH), [BASKET, SANDALS, ROBE])
            plan = gear.look(dressed(worn={"uniform": ROBE, "back": BASKET, "shoes": SANDALS}, known=["weaving", "padded_armor"]))
            self.assertEqual((plan.next, plan.pressing), (WARPLATE, False))
        plan = gear.look(dressed(worn={"uniform": ROBE, "back": BASKET, "shoes": SANDALS}))
        self.assertEqual((plan.next, plan.pressing), ("", False))
        self.assertEqual([gear.called(kind) for kind in (BASKET, SANDALS)], ["a pack basket", "sandals"])

    def test_a_new_piece_is_made_until_a_sound_one_lies_ready(self):
        sit = dressed([lay(logs(3))])
        with patch.object(maker.Works, "get", return_value=["made"]) as made:
            self.assertEqual(gear.fetch(sit, SANDALS), ["made"])
        made.assert_called_once_with(SANDALS, 1)
        self.assertEqual(gear.fetch(dressed([on_ground(SANDALS)]), SANDALS), gear.DONE)
        self.assertNotEqual(gear.fetch(dressed([on_ground(SANDALS, condition=20)]), SANDALS), gear.DONE)

    def test_a_chapter_is_worth_what_it_would_let_her_wear(self):
        sit = dressed(worn={"uniform": ROBE, "back": BASKET, "shoes": SANDALS}, opened=["padded_armor"])
        self.assertGreater(gear.promise(sit, "padded_armor"), 0.1)
        self.assertEqual(gear.promise(sit, "basic_furniture"), 0)

    def test_the_list_of_jobs_has_her_dress_make_and_mend(self):
        sit = dressed([on_ground(ROBE)], worn={"uniform": LOINCLOTH, "back": BASKET})
        self.assertEqual(prosperity.jobs(sit)[0].name, "dress")
        bare = [job.name for job in prosperity.jobs(dressed())]
        self.assertEqual(bare[0], "wear:" + BASKET)
        self.assertNotIn("basket", bare)  # the gear's own list has taken its place
        torn = [job for job in prosperity.jobs(dressed(worn={"uniform": (ROBE, {"condition": 40}), "back": BASKET, "shoes": SANDALS})) if job.name == "mend"]
        self.assertEqual(len(torn), 1)
        self.assertIn("mend", prosperity.UPKEEP)
        self.assertEqual(prosperity.describe("wear:" + ROBE), "make a tribal robe to wear")

    def test_the_tool_in_her_hand_does_not_go_where_the_new_bag_goes(self):
        # Trial climb: the spade from the well hung on her back, the pack basket no longer fitted there, and she went to hunt for a hide bag instead.
        hatchet = item("flint hatchet", ways.FLINT_AXE, ref="[0xaxe]", size=2)
        logs = item("wood logs", "/obj/item/stack/material/wood", 5, ref="[0xlogs]", size=5)
        held = dict(left=logs, right=hatchet, items=[logs, hatchet])
        step = said(gear.dress(dressed([on_ground(BASKET)], **held))[0]["steps"])
        self.assertLess(step.index("drop"), step.index("equip back"))
        self.assertEqual(step[step.index("equip back") + 1:][:2], ["click [0xaxe]", "equip"])
        self.assertNotIn("equip", step[:step.index("equip back")])
        there = dressed([on_ground(BASKET)], worn={"uniform": LOINCLOTH, "back": (ways.FLINT_AXE, {"name": "flint hatchet"})})
        step = said(gear.dress(there)[0]["steps"])
        self.assertEqual(step[:2], ["take [0xback]", "drop"])
        self.assertEqual(step[-2:], ["click [0xback]", "equip"])

    def test_a_change_of_clothes_goes_before_the_job_in_hand(self):
        box = {"work": {"now": "campfire", "steps": {"campfire": 1}}}
        sit = dressed([on_ground(ROBE), dict(BENCH, dx=3)], box=box, worn={"uniform": LOINCLOTH, "back": BASKET})
        self.assertEqual(progress.step(sit)[0]["why"], "put on the tribal robe")


class CareTests(unittest.TestCase):
    def test_a_loincloth_she_wears_is_torn_up_for_a_wound_unless_it_is_cold(self):
        robe = {"uniform": ROBE}
        for sit, asked, kind in ((dressed(), {}, None), (dressed(), {"wound": True}, LOINCLOTH), (dressed(feel="cold"), {"wound": True}, None),
                                 (dressed(worn=robe), {"wound": True}, None), (dressed(worn=robe), {"strip": True}, ROBE)):
            with self.subTest(asked=asked, kind=kind):
                old = gear.spare(sit, **asked)
                self.assertEqual(old and old.kind, kind)

    def test_a_rag_mends_a_torn_robe_and_an_old_garment_gives_the_rags(self):
        worn = {"uniform": (ROBE, {"condition": 40}), "back": BASKET, "shoes": SANDALS}
        rags = item("rags", "/obj/item/stack/material/rags", 3)
        step = gear.mend(dressed(right=rags, worn=worn))[0]
        self.assertEqual((step["why"], said(step["steps"])), ("patch the tribal robe", ["click [0xuniform]"]))
        old = item("leather loincloth", LOINCLOTH)
        step = gear.mend(dressed(right=old, worn=worn))[0]
        self.assertEqual((step["why"], step["steps"]), ("tear the leather loincloth into rags", [{"do": "use", "alternate": True}]))
        self.assertEqual(gear.mend(dressed(worn={"uniform": ROBE})), gear.DONE)

    def test_a_garment_that_will_not_tear_is_left_whole_for_a_while(self):
        """On the live land she tried a hundred times to tear up a tunic while the pain threw her down each second."""
        old, box = item("leather loincloth", LOINCLOTH), {}

        def tears(row):
            box.get("work", {}).pop("maker", None)  # she did other work in between
            sit = dressed(right=row, box=box, worn={"uniform": ROBE})
            one = gear.spare(sit)
            return bool(one and gear.tear(sit, one))

        self.assertEqual([tears(old) for _ in range(gear.TEARS + 3)], [True] * gear.TEARS + [False] * 3)
        with patch.object(gear.time, "time", return_value=gear.time.time() + gear.WHOLE + 1):
            self.assertTrue(tears(old))
        box.clear()
        self.assertTrue(all(tears(dict(old, ref=f"[0x{one}]")) for one in range(gear.TEARS + 3)))  # each of them was torn

    def test_she_washes_every_garment_and_herself_and_dresses_again(self):
        beside = dict(RIVER, dx=1, ref="turf:51,50,1")
        sit = dressed(terrain=[beside], worn={"uniform": ROBE, "suit": WARPLATE, "back": BASKET}, hygiene=20)
        step = gear.wash(sit)[0]
        self.assertEqual(said(step["steps"]), [
            "take [0xsuit]", "click turf:51,50,1", "drop", "take [0xuniform]", "click turf:51,50,1", "drop", "click turf:51,50,1",
            "click [0xuniform]", "equip uniform", "click [0xsuit]", "equip suit"])
        self.assertEqual(step["steps"][6]["zone"], "chest")
        self.assertEqual(step["patience"], gear.SCRUB)

    def test_no_bath_in_biting_cold_or_with_a_beast_about(self):
        beside = dict(RIVER, dx=1, ref="turf:51,50,1")
        self.assertIsNone(gear.wash(dressed(terrain=[beside], feel="bitter")))
        sit = dressed(terrain=[beside])
        sit.levels["safety"] = 60
        self.assertIsNone(gear.wash(sit))

    def test_hands_are_washed_before_a_meal(self):
        beside, meal = dict(RIVER, dx=1, ref="turf:51,50,1"), item("roasted meat", "/obj/item/weapon/reagent_containers/food/snacks/meat")

        def eats(*terrain, near=(), items=(), box=None, safety=100, **kw):
            sit = dressed(near, box, terrain, **dict({"items": [meal, *items], "carried": ["roasted meat"], "dirty_hands": 1}, **kw))
            sit.levels["safety"] = safety
            return (routines.plan_eat(sit) or [None])[0]
        step, hungry = eats(beside), {"calories": 6000}
        self.assertEqual((step["why"], step["steps"]), ("wash her hands", [{"do": "click", "target": "turf:51,50,1", "zone": "r_hand"}]))
        self.assertEqual((eats(RIVER)["do"], eats(RIVER)["x"]), ("travel", 51))  # to the bank first
        eat = {"skill": "eat", "target": 0}
        self.assertEqual(eats(beside, dirty_hands=0), eat)
        self.assertEqual(eats(beside, calories=0, nutrition=0, calorie_reserve="starving"), eat)
        well = {"ref": "[0xwell]", "name": "well", "type": "/obj/structure/sink/well", "dx": 1, "dy": 0, "water_down": 4}
        mug = item("wood mug", ways.MUG, liquids={"water": 40}, volume=60)
        self.assertEqual(said(eats(near=[well], items=[mug])["steps"]), ["click [0xwood mug]", "click [0xme]"])  # her hands do not reach the water in that well
        self.assertEqual(said(eats(items=[mug], safety=40)["steps"])[-1], "click [0xme]")  # with a beast about she washes where she is
        self.assertEqual((eats(beside, safety=40), eats(beside, safety=40, **hungry)), (None, eat))  # well fed she lets the meal wait
        self.assertEqual(eats(near=[well], items=[dict(mug, liquids={})]), {"skill": "fill_vessel", "target": "[0xwell]", "item": "wood mug"})
        self.assertEqual(eats(items=[dict(mug, liquids={"water": 40, "food_poisoning": 1})], **hungry), eat)

    def eats(self, box=None, at=50, near=(), terrain=(), **kw):
        """What she does about a meal in her bag, her hands dirty, with little in store unless told otherwise."""
        meal = item("roasted meat", "/obj/item/weapon/reagent_containers/food/snacks/meat")
        plan = routines.plan_eat(dressed(near, box, terrain, **dict({"items": [meal], "carried": ["roasted meat"], "dirty_hands": 1, "calories": 6000, "x": at}, **kw)))
        return plan and (plan[0].get("skill") or plan[0]["do"])

    def test_hungry_she_eats_with_dirty_hands_when_no_water_is_near(self):
        known = lambda x: {"places": {"clean water": [{"x": x, "y": 50, "z": 1, "name": "well"}]}}  # noqa: E731
        for box, step in (({}, "eat"), (known(80), "eat"), (known(65), "travel")):
            with self.subTest(box=box):
                self.assertEqual(self.eats(box), step)
        self.assertEqual((self.eats({}, calories=15000), self.eats(known(65), calories=15000)), (None, "travel"))  # with much in store the meal waits for water
        sit = dict(box={}, terrain=[dict(RIVER, dx=1, ref="turf:51,50,1")])
        self.assertEqual([self.eats(**sit) for _ in range(5)], ["work"] * 3 + ["eat"] * 2)  # they do not come clean

    def test_where_there_was_no_water_says_nothing_of_other_places(self):
        # Trial 5: she had found none 25 tiles off, ate at home beside her well with the same dirty hands, and caught cholera.
        box = {"places": {"clean water": [{"x": 90, "y": 50, "z": 1, "name": "well"}]}}
        self.assertEqual(self.eats(box), "eat")
        self.assertEqual(self.eats(box, at=52), "eat")
        self.assertEqual(self.eats(box, at=88, terrain=[dict(RIVER, dx=1, ref="turf:89,50,1", sickness=0)]), "work")

    def test_washing_is_a_need_and_warm_clothes_come_before_the_fire(self):
        wash = next(row for row in routines.NEED_ROUTINES if row[0] == "wash")
        self.assertEqual((wash[1], wash[3]), ("hygiene", gear.wash))
        sit = dressed([on_ground(ROBE)], bodytemperature=280)
        self.assertEqual(routines.plan_warm(sit)[0]["why"], "put on the tribal robe")


if __name__ == "__main__":
    unittest.main()
