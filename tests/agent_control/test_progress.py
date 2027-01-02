"""Learning from research books and using what was learned (tools/agent-control/study.py, goods.py, progress.py), without the game."""
import re
import sys
import tempfile
import time
import types
import unittest
from pathlib import Path
from unittest import mock
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools" / "agent-control"))

import autopilot  # noqa: E402
import blueprints  # noqa: E402
import care  # noqa: E402
import gear  # noqa: E402
import goods  # noqa: E402
import maker  # noqa: E402
import memory  # noqa: E402
import progress  # noqa: E402
import prosperity  # noqa: E402
import routines  # noqa: E402
import scripts  # noqa: E402
import study  # noqa: E402
import water  # noqa: E402
import ways  # noqa: E402

ME = "[0xme]"
BENCH = {"ref": "[0xbench]", "name": "research bench", "type": "/obj/structure/research_bench", "dx": 1, "dy": 0}
FIRE = {"ref": "[0xfire]", "name": "campfire", "type": "/obj/structure/oven/fireplace", "dx": 2, "dy": 0}
AXE = {"ref": "[0xaxe]", "name": "flint hatchet", "type": "/obj/item/weapon/material/hatchet/tribal/flint", "condition": 90}
FLINT = {"ref": "[0xflint]", "name": "sharpened flint", "type": "/obj/item/weapon/flint/sharpened"}
BOOK = {"ref": "[0xbook]", "name": "book", "type": "/obj/item/weapon/book"}
MOLD = "/obj/item/weapon/clay/mold/axehead"
STONE_AGE = ["basic_tools", "primitive_construction", "basic_furniture"]


def recipe(name, makes, chapter, *takes, era=99):
    """A hand recipe as the catalog lists it."""
    return {"name": name, "kind": "Material / global", "outputs": [{"id": makes}], "inputs": [{"id": key, "quantity": str(count)} for key, count in takes],
            "research_nodes": [chapter], "maximum_era": era}


# The few recipes these tests need beside what is gathered, smelted and cast.
FEW = ways.Ways([
    recipe("campfire", ways.CAMPFIRE, "", (ways.LOG, 4)),
    recipe("wooden spade", "/obj/item/weapon/material/shovel/spade/wood", "", (ways.LOG, 3)),
    recipe("bucket", "/obj/item/weapon/reagent_containers/glass/bucket/wood", "", (ways.PLANK, 2)),
    recipe("research bench", BENCH["type"], "", (ways.PLANK, 8)),
    recipe("crude wooden handle", "/obj/item/handle", "basic_tools", (ways.LOG, 1)),
    recipe("fire drill", "/obj/item/drill", "basic_tools", (ways.LOG, 2)),
    recipe("iron thing", "/obj/item/iron", "basic_tools", (ways.IRON, 1)),
    recipe("big thing", "/obj/structure/big", "basic_tools", (ways.LOG, 90)),
    recipe("thatch floor", "/obj/covers/floor", "primitive_construction", (ways.LOG, 1)),
    recipe("wooden wedge", "/obj/item/wedge", "primitive_construction", (ways.LOG, 2)),
    recipe("roof support", "/obj/structure/support", "primitive_construction", (ways.LOG, 2)),
    recipe("leaf wrap", "/obj/item/wrap", "weaving", (ways.LEAF, 1)),
    recipe("wooden club", "/obj/item/club", "stone_arms", (ways.LOG, 3)),
    recipe("wood mug", "/obj/item/mug", "pottery_storage", (ways.LOG, 1)),
    recipe("stone anvil", "/obj/item/anvil", "bronze_working", (ways.LOG, 5)),
    recipe("unfired axehead mold", MOLD, "stone_arms", (ways.CLAY, 1.5)),
], {})


HANDLE, DRILL = (f"craft {name} > {kind}" for name, kind in (("crude wooden handle", "/obj/item/handle"), ("fire drill", "/obj/item/drill")))


def item(name, kind, amount=1, ref=None, **kw):
    return dict({"ref": ref or f"[0x{name}]", "name": name, "type": kind, "amount": amount}, **kw)


def lay(row, dx=0, dy=0):
    """The same thing on the ground."""
    return dict(row, item=True, dx=dx, dy=dy)


def logs(count):
    return item("wood logs", "/obj/item/stack/material/wood", count)


def boards(count):
    return item("woodplank planks", "/obj/item/stack/material/woodplank", count)


def leaves(count):
    return item("leaf bundles", "/obj/item/stack/material/leaf", count)


def clay(count):
    return item("clay sheets", "/obj/item/stack/material/clay", count)


def me(left=None, right=None, items=(), known=(), opened=("basic_tools", "primitive_construction"), advances=(), era=0, **kw):
    held = [row for row in (left, right) if row]
    state = {"ref": ME, "x": 50, "y": 50, "z": 1, "left_hand": left or "empty", "right_hand": right or "empty", "active_hand": "right", "intent": "help",
             "stat": 0, "carried": [f"{row['name']} (pocket)" for row in items], "items": held + list(items), "worn": [], "worn_slots": {},
             "nutrition": 500, "max_nutrition": 500, "water": 300, "max_water": 300, "health": 100, "calorie_reserve": "healthy", "mood_rest": 65,
             "research": {"book_mode": 1, "exempt": 0, "known": list(known), "open": list(opened), "advances": list(advances), "era": era}}
    state.update(kw)
    return state


def study_row(**kw):
    return dict({"book": "book", "subject": "basic_tools", "points": 0, "target": 100, "trials_left": 50, "prototypes_left": 5, "inspected": []}, **kw)


def hunted(*names, **box):
    """Her box when the chat has just said that these animals are after her."""
    return dict(box, after_her={name: 9e12 for name in names})


def look(actor, nearby=(), study=None, terrain=(), **here):
    out = {"self": actor, "nearby": list(nearby), "terrain": list(terrain), "here": here, "surroundings": {}}
    if study is not None:
        out["screens"] = [{"screen": 1, "ref": BENCH["ref"], "status": "interactive", "study": study}]
    return out


def situation(observation, box=None, tree=True):
    kit = autopilot.routine_kit()
    kit.tree, kit.ways = object() if tree else None, FEW
    refs = [ME] + [row["ref"] for row in observation["nearby"] + observation["terrain"]]
    return routines.Situation(observation, refs, kit, box=box if box is not None else {})


def ground(kind, dx=0, dy=0, name="ground"):
    return {"ref": f"[0x{kind[-4:]}{dx}{dy}]", "name": name, "type": kind, "dx": dx, "dy": dy}


def standing_house(name="hut", **kw):
    """A box in which a building of hers stands with its lower left corner beside the place where these tests happen."""
    site = dict({"x": 60, "y": 60, "z": 1, "share": 1.0, "whole": True}, **kw)
    return {"character": "Ada", "prosperity": {"buildings": {name: site}, "home": prosperity.front(name, site), "chapters": 0}}


class ProofTests(unittest.TestCase):
    def test_only_what_one_person_gathers_is_made_to_learn_from(self):
        sit = situation(look(me(opened=["basic_tools", "primitive_construction"])))
        names = lambda chapter: [way.recipe for way in study.proofs(sit, chapter)]  # noqa: E731
        self.assertEqual(names("basic_tools"), ["crude wooden handle", "fire drill", "big thing"])  # on the road to the later eras dear things pay too
        self.assertEqual(names("primitive_construction"), ["wooden wedge", "roof support"])  # a thing that stands takes up ground; a floor she would stand on
        self.assertEqual(names("weaving"), ["leaf wrap"])

    def test_named_chapters_recipes_and_needs_are_the_games_own(self):
        nodes = (ROOT / "code/modules/research_tree/research_node.dm").read_text(encoding="utf-8", errors="replace")
        ids = set(re.findall(r'new /datum/research_node\("(\w+)"', nodes))
        chapters = set(prosperity.ORDER) | {thing.chapter for thing in goods.THINGS if thing.chapter} | {chapter for _, needs in prosperity.BUILDINGS for chapter in needs}
        self.assertEqual(chapters - ids, set())
        recipes = {}
        for line in (ROOT / "config/crafting/material_recipes_global.txt").read_text(encoding="utf-8", errors="replace").splitlines():
            if line.startswith("RECIPE:"):
                fields = [field.strip() for field in line[7:].split(",")]
                recipes[(fields[1], fields[0].rstrip("/"))] = (fields[2], float(fields[3]))
        stacks = {stack: source for source, (stack, _) in goods.MATERIALS.items()}
        wanted = [(thing.recipe, thing.stack, thing.amount, thing.chapter) for thing in goods.THINGS if thing.recipe]
        wanted += [(part.recipe, part.stack, part.amount, "") for thing in goods.THINGS for part in thing.parts if part.recipe]
        wanted += [("research bench", goods.PLANK, 8, ""), ("book", goods.PLANK, 4, ""), ("bone chisel", goods.BONE, 4, ""), ("unfired axehead mold", goods.CLAY, 2, "stone_arms")]
        for recipe, stack, count, chapter in wanted:
            with self.subTest(recipe=recipe):
                path, amount = recipes[(recipe, stacks[stack])]
                self.assertEqual(-int(-amount // 1), count)
                if chapter:
                    self.assertIn(f'"{path}" = "{chapter}"', nodes)
        self.assertRegex(nodes, r'"bronze_working",[^\n]*' + re.escape(MOLD) + r"\)")


class StudyTests(unittest.TestCase):
    def test_a_settler_without_a_bench_cuts_planks_for_one(self):
        four = logs(4)
        self.assertEqual(study.study(situation(look(me(right=AXE, left=four), [FIRE])), "basic_tools"), [{"do": "drop", "material": "wood log"}])
        self.assertEqual(study.study(situation(look(me(right=AXE), [FIRE, lay(four)])), "basic_tools"), [{"do": "cut_logs", "target": four["ref"]}])
        self.assertEqual(study.study(situation(look(me(left=boards(8)), [FIRE])), "basic_tools"),
                         [{"do": "craft", "recipe": "research bench", "material": "plank"}])

    def test_the_bench_is_opened_given_a_book_and_a_subject(self):
        box = {}
        turn = lambda actor, *more: study.study(situation(look(actor, [BENCH], *more), box), "basic_tools")  # noqa: E731
        self.assertEqual(turn(me()), [{"do": "click", "target": BENCH["ref"]}])
        self.assertEqual(box["study"]["bench"], [51, 50, 1])
        empty = {"book": None, "subject": None}
        self.assertEqual(turn(me(left=boards(4)), empty), [{"do": "craft", "recipe": "book", "material": "plank"}])
        self.assertEqual(study.study(situation(look(me(left=boards(4)), [BENCH, lay(BOOK)], empty), box), "basic_tools"), [{"do": "pick_up", "target": BOOK["ref"]}])
        self.assertEqual(turn(me(right=BOOK), empty), [{"do": "click", "target": BENCH["ref"]}])
        self.assertEqual(turn(me(), {"book": "book", "subject": None}), [{"do": "screen", "screen": 1, "act": "assign", "value": "basic_tools"}])

    def test_trials_then_a_look_at_what_stands_near_then_a_prototype(self):
        box = {}
        press = lambda act: [{"do": "screen", "screen": 1, "act": act, "value": "1"}]  # noqa: E731
        self.assertEqual(study.study(situation(look(me(), [BENCH], study_row()), box)), press("run_experiment"))
        self.assertEqual(study.study(situation(look(me(), [BENCH], study_row(points=50, trials_left=0, inspect="wooden spade")), box)), press("inspect_structure"))
        done = study_row(points=50, trials_left=0)
        tree = {"ref": "[0xtree]", "name": "tree", "type": "/obj/structure/wild/tree", "branches": 0, "dx": 3, "dy": 0}
        self.assertEqual(study.study(situation(look(me(right=AXE), [BENCH, tree], done), box)), [{"do": "chop", "target": tree["ref"]}])
        self.assertEqual(study.study(situation(look(me(left=logs(12)), [BENCH], done), box)), press("take_book"))  # one trip brings a batch
        both = me(left=logs(3), right=AXE)
        both["active_hand"] = "left"
        self.assertEqual(study.study(situation(look(both, [BENCH], done), {})), [{"do": "drop"}] + press("take_book"))
        self.assertEqual(box["study"]["proof"]["way"], HANDLE)

    def test_the_prototype_is_made_with_the_draft_in_hand_and_laid_by_the_bench(self):
        box = {"study": {"proof": {"way": HANDLE, "subject": "basic_tools", "had": 0}, "row": study_row(points=50, trials_left=0)}}
        turn = lambda *more, near=(): study.study(situation(look(me(left=logs(3), right=BOOK, items=more), [BENCH, *near]), box))  # noqa: E731
        made = turn()[0]
        self.assertEqual(made["steps"], [{"do": "swap_hand"}, {"do": "craft", "recipe": "crude wooden handle"}])  # the book stays in the other hand
        handle = item("crude wooden handle", "/obj/item/handle")
        laid = turn(handle)[0]["steps"]
        self.assertEqual((laid[-2:], {"do": "click", "target": BENCH["ref"]} in laid), ([{"do": "click", "target": handle["ref"]}, {"do": "drop"}], False))
        self.assertEqual(turn(near=[lay(handle)])[-1], {"do": "click", "target": BENCH["ref"]})
        self.assertNotIn("proof", box["study"])
        self.assertEqual(box["study"]["tried"], {"basic_tools": [HANDLE]})

    def test_a_kind_already_inspected_is_not_made_again_and_a_dead_end_is_set_aside(self):
        box = {}
        turn = lambda row: study.study(situation(look(me(left=logs(3)), [BENCH], row), box), "primitive_construction")  # noqa: E731
        turn(study_row(points=90, trials_left=0, inspected=["/obj/item/handle"]))
        self.assertEqual(box["study"]["proof"]["way"], DRILL)
        row = study_row(points=90, trials_left=0, inspected=["/obj/item/handle", "/obj/item/drill", "/obj/structure/big"])
        turn(row)
        self.assertEqual(box["study"]["proof"]["way"], HANDLE)  # another prototype of what is made most easily
        box["study"]["tried"] = {"basic_tools": [DRILL] * study.PROOF_LIMIT}
        self.assertEqual(turn(row), [{"do": "screen", "screen": 1, "act": "assign", "value": "primitive_construction"}])
        self.assertEqual(box["study"]["set_aside"], ["basic_tools"])

    def test_a_writing_tool_is_left_on_the_bench_so_that_the_chapter_goes_on_while_she_works(self):
        slate, stylus = item("writing slate", "/obj/item/weapon/writing_slate"), item("stylus", "/obj/item/weapon/pen/stylus")
        kinds = ways.Ways([recipe("writing slate", slate["type"], "basic_tools", (ways.LOG, 2)), recipe("reed stylus", stylus["type"], "pottery_storage", (ways.LOG, 1)),
                           recipe("fire drill", "/obj/item/drill", "basic_tools", (ways.LOG, 2)), recipe("wooden club", "/obj/item/club", "stone_arms", (ways.LOG, 3))], {})
        trial = [{"do": "screen", "screen": 1, "act": "run_experiment", "value": "1"}]

        def turn(actor, subject="stone_arms", known=("basic_tools",), box=None, near=(), **row):
            sit = situation(look(dict(actor, research=me(known=known, opened=[subject])["research"]), [BENCH, *near], study_row(subject=subject, **row)), box if box is not None else {})
            sit.kit.ways = kinds
            return study.study(sit)

        self.assertEqual(turn(me()), trial)  # an older game doesn't say what lies on the bench
        self.assertEqual(turn(me(), writing_tool="stylus"), trial)
        self.assertEqual(turn(me(left=logs(3)), writing_tool="")[-1]["steps"][-1], {"do": "craft", "recipe": "writing slate"})
        self.assertEqual(turn(me(left=logs(3)), known=("basic_tools", "pottery_storage"), writing_tool="")[-1]["steps"][-1], {"do": "craft", "recipe": "reed stylus"})
        self.assertEqual(turn(me(left=logs(3)), "basic_tools", (), writing_tool=""), trial)  # its own slate would be taken apart and studied
        box = {}
        for _ in range(study.maker.TRIES):
            self.assertEqual(turn(me(right=slate), box=box, writing_tool="")[-1]["steps"][-1], {"do": "click", "target": BENCH["ref"]})
        self.assertEqual(turn(me(right=slate), box=box, writing_tool=""), trial)  # the bench doesn't take it

    def test_from_1713_on_the_instrument_of_the_subject_lies_by_the_bench(self):
        press = [{"do": "screen", "screen": 1, "act": "run_experiment", "value": "1"}]
        mug, kind = item("wood mug", "/obj/item/mug"), {"instrument": ["/obj/item/beaker", "/obj/item/mug"]}  # the game names what would do
        box = {"work": {"maker": {"shop": {"at": [50, 50, 1], "dir": [0, -1]}, "waste": ["/obj/item/mug"]}}}
        turn = lambda actor, near=(), known=("pottery_storage",), **row: study.study(  # noqa: E731
            situation(look(dict(actor, research=me(known=known, opened=["stone_arms"])["research"]), [BENCH, *near], study_row(subject="stone_arms", **row)), box))
        self.assertEqual(turn(me(left=logs(3))), press)
        self.assertEqual(turn(me(left=logs(3)), **kind)[-1]["steps"][-1], {"do": "craft", "recipe": "wood mug"})
        laid = turn(me(right=mug), **kind)
        self.assertEqual((laid[0]["steps"], box["work"]["maker"]["waste"], "row" in box["study"]), ([{"do": "drop"}], [], False))
        self.assertEqual(turn(me(left=logs(3)), known=(), **kind), press)  # she can't make one: the bench teaches by trials all the same
        box["study"]["laid"] = {"stone_arms": study.maker.TRIES}
        self.assertEqual(turn(me(right=mug), **kind), press)  # the bench doesn't count it

    def test_she_stays_by_the_bench_while_it_writes(self):
        box = {"study": {"tried": {"basic_tools": [DRILL] * study.PROOF_LIMIT}}}
        sit = lambda actor=None, **row: situation(look(actor or me(), [BENCH], study_row(**dict({"trials_left": 0, "points": 60, "writing_tool": "stylus"}, **row))), box)  # noqa: E731
        wait = [{"do": "wait", "ticks": study.LINGER}]
        self.assertEqual(study.study(sit()), study.LATER)  # nothing is left to make, but the chapter isn't lost
        self.assertEqual(study.linger(sit()), wait)
        for other in (sit(writing_tool=""), sit(instrument=["/obj/item/abacus"]), sit(trials_left=9), sit(points=100), sit(me(right=BOOK))):
            self.assertIsNone(study.linger(other))
        box["study"]["tried"] = {}
        self.assertEqual(study.study(sit(me(left=logs(12)), points=90)), study.LATER)  # the last points write themselves sooner than she makes a thing
        for points in (91, 92):  # as long as it grows she stays
            self.assertEqual([study.linger(sit(points=points)) for _ in range(study.STALLED)], [wait] * study.STALLED)
        self.assertIsNone(study.linger(sit(points=92)))
        self.assertEqual(box["study"]["set_aside"], ["basic_tools"])

    def test_her_wait_at_the_bench_has_a_name(self):
        """In a trial climb a wait without one ended her turn 52 times."""
        sit, wait = situation(look(me(), [BENCH], study_row())), [{"do": "wait", "ticks": study.LINGER}]
        with mock.patch.object(prosperity, "jobs", return_value=[]), mock.patch.object(prosperity, "next_era", return_value=""), mock.patch.object(study, "linger", return_value=wait):
            self.assertEqual(progress.step(sit), wait)
        self.assertEqual(prosperity.describe(goods.memo(sit)["now"]), "stay by the bench while she writes")

    def test_a_wooden_handle_is_not_a_pile_of_planks(self):
        """In a trial climb she picked up a handle for planks and laid it down for a board, 36 times."""
        handle, board = item("woodplank handle", "/obj/item/weapon/material/handle"), item("woodplank planks", "/obj/item/stack/material/woodplank", 1)
        self.assertIsNone(goods.pile(situation(look(me(), [lay(handle)])), goods.PLANK))
        self.assertEqual(goods.pile(situation(look(me(), [lay(handle), lay(board)])), goods.PLANK)["ref"], board["ref"])

    def test_she_keeps_to_the_bench_her_book_lies_on(self):
        other = dict(BENCH, ref="[0xother]", dx=0, dy=1)
        turn = lambda x, *near, box=None, **here: study.bench(situation(look(me(x=x), near, **here), box))  # noqa: E731
        box = {"study": {"bench": [56, 50, 1]}}
        self.assertEqual(turn(50, other, box=box), (None, [{"do": "travel", "x": 56, "y": 50}]))
        self.assertEqual(turn(53, other, box=box, light=0.1)[1], [{"do": "travel", "x": 56, "y": 50}])  # by night she sees what stands beside her
        self.assertEqual(turn(53, other, box=box)[0]["ref"], "[0xother]")  # somebody took it away
        box = {"study": {"bench": [56, 50, 1]}}
        self.assertEqual(turn(55, unlisted_standing=3, box=box), (None, study.LATER))
        self.assertEqual(box["study"].get("lost", 0), 0)  # it may only stand among more than a look can name

    def test_she_comes_back_to_the_bench_only_with_the_tool_that_is_to_rest_on_it(self):
        slate = item("writing slate", "/obj/item/weapon/writing_slate")
        kinds = ways.Ways([recipe("writing slate", slate["type"], "basic_tools", (ways.LOG, 2)), recipe("wooden club", "/obj/item/club", "stone_arms", (ways.LOG, 3))], {})
        box = {"work": {"maker": {"shop": {"at": [50, 50, 1], "dir": [0, -1]}}}}

        def turn(actor, near=(), **row):
            sit = situation(look(dict(actor, research=me(known=("basic_tools",), opened=["stone_arms"])["research"]), near, study_row(subject="stone_arms", **row) if row else None), box)
            sit.kit.ways = kinds
            return study.study(sit)

        tree = {"ref": "[0x77]", "name": "tree", "type": "/obj/structure/wild/tree/live_tree/pine", "branches": 2, "dx": 1, "dy": 0}
        turn(me(right=AXE), [BENCH], writing_tool="")  # the bench says that nothing rests on it
        self.assertEqual(turn(me(right=AXE, x=75), [tree]), [{"do": "chop", "target": tree["ref"]}])  # among the trees, the bench out of sight
        self.assertEqual(turn(me(right=slate, x=75))[0]["do"], "travel")

    def test_the_last_few_points_come_from_the_easiest_thing_made_again(self):
        sit = situation(look(me(right=AXE), [BENCH]), {})
        for points, chosen in ((96, HANDLE), (84, DRILL)):  # one more handle for the last four, but not four of them when a new kind takes less
            with self.subTest(points=points):
                row = study_row(points=points, trials_left=0, prototype_points=4, inspected=["/obj/item/handle"])
                self.assertEqual(study._proof(sit, study.notes(sit), row).id, chosen)

    def test_she_walks_back_to_her_bench_and_forgets_one_far_from_home(self):
        row = study_row(points=20)
        box = {"study": {"bench": [80, 50, 1], "row": row}}
        self.assertEqual(study.study(situation(look(me()), box)), [{"do": "travel", "x": 80, "y": 50}])
        camp = dict(box, home={"x": 20, "y": 50, "z": 1})  # a fire she made on the way does not make her build another bench
        self.assertEqual(study.study(situation(look(me()), camp)), [{"do": "travel", "x": 80, "y": 50}])
        for far in ({"study": {"bench": [450, 50, 1], "row": row}}, {"study": {"bench": [80, 50, 1], "row": row}, "prosperity": {"home": [50, 50, 1]}}):
            with self.subTest(bench=far["study"]["bench"]):
                self.assertEqual(study.study(situation(look(me(left=boards(8))), far)), [{"do": "craft", "recipe": "research bench", "material": "plank"}])

    def test_a_bench_a_beast_stands_by_is_waited_for_and_not_built_again(self):
        bear = {"ref": "[0xbear]", "name": "brown bear", "type": "/mob/living/simple_animal/hostile/bear", "mob": 1, "stat": 0, "dx": 3, "dy": 0}
        box = {"study": {"bench": [51, 50, 1], "row": study_row(points=20)}}
        turn = lambda *near: study.study(situation(look(me(left=boards(8)), near), box))  # noqa: E731
        for _ in range(study.MAX_LOST + 1):
            self.assertEqual(turn(BENCH, bear), study.LATER)
        self.assertEqual((box["study"]["bench"], box["study"].get("lost", 0)), ([51, 50, 1], 0))
        box["study"]["guarded"] -= study.GUARDED + 1  # it has settled there
        for _ in range(study.MAX_LOST):
            self.assertEqual(turn(BENCH, bear), study.LATER)
        self.assertEqual(turn(BENCH, bear)[0].get("recipe"), "research bench")

    def test_a_bench_out_of_sight_counts_once_a_turn_and_the_first_chapter_stays_first(self):
        box = {"study": {"bench": [51, 50, 1]}}
        sit = situation(look(me(right=AXE, opened=["basic_tools", "primitive_construction"]), [FIRE]), box)
        with mock.patch.object(prosperity, "jobs", lambda sit: [prosperity.Job(name, "living", 1) for name in ("chapter:basic_tools", "chapter:primitive_construction", "axe")]):
            progress.step(sit)
        self.assertEqual((box["study"]["lost"], box["work"]["waiting"]), (1, "chapter:basic_tools"))

    def test_a_dark_bench_gets_a_fire_beside_it(self):
        tree = {"ref": "[0xtree]", "name": "tree", "type": "/obj/structure/wild/tree", "branches": 0, "dx": 3, "dy": 0}
        press = [{"do": "screen", "screen": 1, "act": "run_experiment", "value": "1"}]
        dark, box = study_row(lit=0), {}
        turn = lambda actor, *near, row=dark: study.study(situation(look(actor, [BENCH, *near], row), box))  # noqa: E731
        self.assertEqual(turn(me(right=AXE), tree), [{"do": "chop", "target": tree["ref"]}])
        self.assertEqual(study.study(situation(look(me(right=AXE, left=logs(2), x=60), [tree]), box)), [{"do": "chop", "target": tree["ref"]}])  # away from the bench
        self.assertEqual(study.study(situation(look(me(right=AXE, left=logs(4), x=60)), box)), [{"do": "travel", "x": 51, "y": 50}])
        self.assertEqual(turn(me(left=logs(4)), dict(FIRE, dx=-2)), [{"do": "craft", "recipe": "campfire", "material": "wood log"}])  # that fire is too far off
        cold = dict(FIRE, dx=0, dy=1, lit=0, fuel=4)
        self.assertEqual(turn(me(), cold), [{"do": "light_fire", "target": FIRE["ref"]}])
        self.assertEqual(turn(me(left=logs(2)), dict(cold, fuel=0)), [{"do": "fuel_fire", "target": FIRE["ref"]}])
        burning = dict(cold, lit=1)
        self.assertEqual(turn(me(), burning, row=study_row(lit=1)), press)
        self.assertEqual(turn(me(), burning), study.LATER)
        self.assertEqual(turn(me(), row=study_row(lit=1)), study.LATER)  # not yet: she only just turned to something else
        box["study"]["pause"] = 0
        self.assertEqual(turn(me(), row=study_row(lit=1)), press)

    def test_a_bench_that_teaches_nothing_is_left_for_a_while(self):
        box = {}
        turn = lambda points: study.study(situation(look(me(), [BENCH], study_row(points=points)), box))  # noqa: E731
        for _ in range(study.IDLE_PRESSES):
            self.assertEqual(turn(10)[0]["act"], "run_experiment")
        self.assertEqual(turn(25)[0]["act"], "run_experiment")
        for _ in range(study.IDLE_PRESSES - 1):
            turn(25)
        self.assertEqual(turn(25), study.LATER)

    def test_nobody_studies_where_knowledge_is_not_in_books(self):
        for research in ({"book_mode": 0}, {"book_mode": 1, "exempt": 1, "open": ["basic_tools"]}, {}):
            with self.subTest(research=research):
                self.assertIsNone(progress.step(situation(look(me(research=research), [BENCH]))))
                self.assertEqual(prosperity.line(situation(look(me(research=research), [BENCH]))), "")
        self.assertIsNone(study.study(situation(look(me(), [BENCH]), tree=False), "basic_tools"))


class FoundBookTests(unittest.TestCase):
    """A bench of an old camp, with a book on it that holds finished chapters."""

    def press(self, act, value="1"):
        return [{"do": "screen", "screen": 1, "act": act, "value": value}]

    def test_what_a_found_book_holds_is_read_before_anything_is_written(self):
        box, old = {}, {"book": "book", "books": 1, "subject": None, "lit": 1, "readable": ["basic_tools", "pottery_storage"], "barred": []}
        turn = lambda actor, page=old, near=(BENCH,): progress.step(situation(look(actor, [FIRE, *near], page), box))  # noqa: E731
        with patch.object(study, "chapters", return_value=(["weaving"], [])):
            study.study(situation(look(me(), [FIRE, BENCH], old), box), "weaving")  # what the page says is kept
            self.assertEqual(turn(me()), self.press("study", "basic_tools"))
            self.assertEqual(box["work"]["now"], "read")
            self.assertEqual(turn(me(known=["basic_tools"]), None), [{"do": "click", "target": BENCH["ref"]}])  # the page has closed
            self.assertEqual(turn(me(known=["basic_tools"])), self.press("study", "pottery_storage"))
            self.assertNotEqual((turn(me(known=["basic_tools", "pottery_storage"])) or [{}])[0].get("act"), "study")
        self.assertEqual(study.read(situation(look(me(known=["basic_tools", "pottery_storage"]), [BENCH], old), box)), study.DONE)

    def test_a_chapter_she_is_always_called_away_from_is_left_alone(self):
        box, old = {}, {"book": "book", "books": 1, "subject": None, "lit": 1, "readable": ["basic_tools", "weaving"], "barred": []}
        turn = lambda page=old: study.read(situation(look(me(), [BENCH], page), box))  # noqa: E731
        for _ in range(study.READS):
            self.assertEqual(turn(), self.press("study", "basic_tools"))
        self.assertEqual(turn(), self.press("study", "weaving"))
        study.start_over(situation(look(me(), [BENCH], old), box))
        self.assertEqual(turn(), self.press("study", "basic_tools"))
        self.assertEqual(turn(dict(old, lit=0)), scripts.wood(situation(look(me(), [BENCH])), 4))  # she can't read in the dark: a fire beside the bench first

    def test_a_chapter_in_a_strange_tongue_is_written_into_another_book(self):
        box, old = {}, {"book": "book", "books": 1, "subject": None, "lit": 1, "readable": [], "barred": ["basic_tools"]}
        turn = lambda actor, page: study.study(situation(look(actor, [BENCH], page), box), "basic_tools")  # noqa: E731
        self.assertEqual(turn(me(left=boards(4)), old), [{"do": "craft", "recipe": "book", "material": "plank"}])
        self.assertEqual(turn(me(right=BOOK), old), [{"do": "click", "target": BENCH["ref"]}])
        two = dict(old, books=2)
        self.assertEqual(turn(me(), two), self.press("swap_books"))
        self.assertEqual(turn(me(), dict(two, barred=[])), self.press("assign", "basic_tools"))
        self.assertEqual(turn(me(), two), self.press("swap_books"))
        self.assertIsNone(turn(me(), two))  # both books hold it so

    def test_the_draft_of_two_books_is_the_one_written_in_again(self):
        box, both = {}, dict(points=50, trials_left=0, books=2, readable=[], barred=[])
        turn = lambda actor, page: study.study(situation(look(actor, [BENCH], page), box), "basic_tools")  # noqa: E731
        self.assertEqual(turn(me(left=logs(12)), study_row(**both)), self.press("take_book"))
        box["study"]["proof"]["over"] = True
        self.assertEqual(turn(me(right=BOOK), study_row(books=1, points=0))[-1], {"do": "click", "target": BENCH["ref"]})
        self.assertEqual(turn(me(), study_row(books=2, points=0)), self.press("swap_books"))
        self.assertEqual(turn(me(), study_row(**dict(both, trials_left=5))), self.press("run_experiment"))

    def test_an_older_game_that_refuses_a_chapter_lets_her_read_it(self):
        box, page = {}, {"book": "book", "subject": None}
        turn = lambda: study.study(situation(look(me(), [BENCH], page), box), "basic_tools")  # noqa: E731
        self.assertEqual([turn()[0]["act"] for _ in range(4)], ["assign", "study", "assign", "study"])


class NewEraTests(unittest.TestCase):
    """The chapter that moves the land into a new era wants one finished piece of its own first."""
    KNOWN = STONE_AGE + ["weaving", "stone_arms"]
    NEEDED = study_row(subject="bronze_working", trials_left=50, needs_prototype=MOLD)

    def turn(self, actor, near=(), row=None, box=None):
        return study.study(situation(look(actor, [BENCH, *near], row), box), "bronze_working")

    def scholar(self, **kw):
        return me(known=self.KNOWN, opened=["bronze_working", "hygiene"], advances=["bronze_working"], **kw)

    def test_a_new_era_is_kept_apart_from_what_can_be_learned_here(self):
        self.assertEqual(study.chapters(situation(look(self.scholar()))), ([], ["bronze_working"]))  # nothing of hygiene can be made
        self.assertEqual(study.chapters(situation(look(me(known=STONE_AGE, opened=["weaving", "stone_arms"])))), (["weaving", "stone_arms"], []))

    def test_the_first_piece_is_made_and_handed_in(self):
        box = {}
        made = self.turn(self.scholar(left=clay(2)), row=self.NEEDED, box=box)[0]
        self.assertEqual(made["steps"][-1], {"do": "craft", "recipe": "unfired axehead mold"})
        mold = item("unfired axehead mold", MOLD)
        self.assertEqual(self.turn(self.scholar(), [lay(mold)], self.NEEDED, box)[0]["steps"],
                         [{"do": "click", "target": mold["ref"]}, {"do": "click", "target": BENCH["ref"]}])
        self.assertEqual(self.turn(self.scholar(right=mold), row=self.NEEDED, box=box)[0]["steps"], [{"do": "click", "target": BENCH["ref"]}])
        self.assertEqual(self.turn(self.scholar(), row=dict(self.NEEDED, needs_prototype=None), box=box)[0]["act"], "run_experiment")

    def test_people_nearby_are_told_once_before_it_begins(self):
        box, bran = {}, {"ref": "[0xbran]", "name": "Bran", "type": "/mob/living/human", "mob": True, "stat": 0, "dx": 3, "dy": 0}
        said = self.turn(self.scholar(left=clay(2)), [bran], self.NEEDED, box)
        self.assertEqual(said[0]["do"], "say")
        self.assertIn("bronze working", said[0]["text"])
        self.assertEqual(self.turn(self.scholar(left=clay(2)), [bran], self.NEEDED, box)[0]["do"], "work")

    def test_a_piece_she_does_not_know_how_to_make_sets_the_chapter_aside(self):
        box, actor = {}, me(known=STONE_AGE, opened=["bronze_working"], advances=["bronze_working"], left=clay(2))
        self.assertIsNone(self.turn(actor, row=self.NEEDED, box=box))
        self.assertEqual(box["study"]["set_aside"], ["bronze_working"])

    def test_the_finished_book_goes_back_on_the_bench(self):
        proof = {"name": "stone anvil", "stack": "wood log", "count": 5, "kind": "/obj/item/anvil", "subject": "bronze_working", "tried": True}
        box = {"study": {"proof": proof, "bench": [53, 50, 1]}, "home": {"x": 50, "y": 50, "z": 1}}
        anvil, far = item("stone anvil", "/obj/item/anvil"), dict(BENCH, dx=3)
        carrying = me(known=self.KNOWN + ["bronze_working"], opened=[], era=1, left=BOOK, right=anvil)
        turn = lambda actor, bench: progress.step(situation(look(actor, [bench]), box))  # noqa: E731
        self.assertEqual(turn(carrying, far), [{"do": "go", "target": BENCH["ref"]}])
        self.assertEqual(turn(carrying, dict(BENCH, dx=1)), [{"do": "swap_hand"}, {"do": "click", "target": BENCH["ref"]}])
        self.assertEqual(goods.memo(situation(look(carrying), box))["now"], "shelve")
        self.assertNotIn("proof", box["study"])
        self.assertIsNone(study.finished(situation(look(carrying), box)))

    def test_the_book_is_opened_again_every_week(self):
        week = study.BOOK_DAYS * 86400
        box = {"study": {"opened": 1000}}
        due = lambda era, now: study.book_due(situation(look(self.scholar(era=era), [BENCH]), box), now=now)  # noqa: E731
        self.assertEqual([due(0, 1000 + 2 * week), due(1, 900 + week), due(1, 1100 + week)], [False, False, True])
        finished = {"book": "book", "subject": "bronze_working"}
        turn = lambda actor, row: study.open_book(situation(look(actor, [BENCH], row), box))  # noqa: E731
        self.assertEqual(turn(self.scholar(era=1), finished), [{"do": "screen", "screen": 1, "act": "take_book", "value": "1"}])
        self.assertEqual(turn(self.scholar(era=1, right=BOOK), None), [{"do": "click", "target": BENCH["ref"]}])
        self.assertEqual(turn(self.scholar(era=1), finished), "done")


class GoodsTests(unittest.TestCase):
    def get(self, key, actor, near=(), box=None, terrain=()):
        return goods.get(situation(look(actor, near, terrain=terrain), box), goods.BY_KEY[key])

    def test_a_thing_is_made_once_and_kept_until_half_worn(self):
        spade = lambda condition: item("wooden spade", "/obj/item/weapon/material/shovel/spade/wood", condition=condition)  # noqa: E731
        make = [{"do": "craft", "recipe": "wooden spade", "material": "wood log"}]
        self.assertEqual(self.get("spade", me(left=logs(3))), make)
        self.assertEqual(self.get("spade", me(items=[spade(60)])), "done")
        self.assertEqual(self.get("spade", me(left=logs(3), items=[spade(40)])), [{"do": "drop", "material": "wooden spade"}])
        thrown = lay(spade(40))
        box = {"work": {"old": [thrown["ref"]]}}
        self.assertEqual(self.get("spade", me(left=logs(3)), [thrown], box), make)  # what she threw away stays there

    def test_two_refusals_are_enough(self):
        box = {}
        self.assertEqual([bool(self.get("spade", me(left=logs(3)), box=box)) for _ in range(3)], [True, True, False])

    def test_sandals_go_on_her_feet_and_a_basket_on_her_back(self):
        sandals = item("leaf sandals", "/obj/item/clothing/shoes/sandal")
        self.assertEqual(self.get("sandals", me(right=sandals)), [{"do": "equip", "slot": "shoes"}])
        self.assertEqual(self.get("sandals", me(worn_slots={"shoes": sandals})), "done")
        basket = item("pack basket", "/obj/item/weapon/storage/backpack/pack_basket")
        self.assertEqual(self.get("pack basket", me(items=[basket]))[-1], {"do": "take", "item": "pack basket"})
        self.assertEqual(self.get("pack basket", me(right=basket)), [{"do": "equip", "slot": "back"}])
        weaver = me(right=basket, known=STONE_AGE + ["weaving"])
        self.assertEqual(progress.step(situation(look(weaver))), [{"do": "equip", "slot": "back"}])  # in her hand it carries nothing

    def test_clay_is_dirt_from_the_spade_and_water_from_the_bucket(self):
        spade, dry = item("wooden spade", "/obj/item/weapon/material/shovel/spade/wood"), item("bucket", "/obj/item/weapon/reagent_containers/glass/bucket", liquids=[])
        wet = dict(dry, liquids={"water": 19})
        turn = lambda actor, near=(), terrain=(), box=None: goods.clay(situation(look(actor, near, terrain=terrain), box), 2)  # noqa: E731
        pool = {"ref": "[0xpool]", "name": "puddle", "type": "/obj/structure/sink/puddle", "dx": 2, "dy": 0}
        self.assertEqual(turn(me(left=spade, right=dry), [pool]), [{"do": "fill_vessel", "target": pool["ref"]}])
        grass, box = ground("/turf/floor/grass", 1, 0), {}
        self.assertEqual(turn(me(left=wet, right=spade), terrain=[grass], box=box), [{"do": "click", "target": grass["ref"]}] * 2)  # the turf, then its earth
        self.assertEqual(turn(me(left=wet, right=spade), terrain=[ground("/turf/floor/grass", 3, 0)])[0]["do"], "go")
        for _ in range(goods.DIGS - 1):
            turn(me(left=wet, right=spade), terrain=[grass], box=box)
        self.assertEqual(turn(me(left=wet, right=spade), terrain=[grass], box=box)[0]["do"], "explore")  # that tile is dug out
        dirt = {"ref": "[0xdirt]", "name": "dirt", "type": "/obj/item/weapon/barrier", "item": True, "dx": 1, "dy": 0}
        self.assertEqual(turn(me(left=spade, right=wet), [dirt]), [{"do": "click", "target": dirt["ref"]}])
        jug = item("unfired clay jug", "/obj/item/weapon/clay/jug")
        self.assertEqual((goods.count(me(items=[jug]), goods.CLAY), goods.count(me(items=[clay(3)]), goods.CLAY)), (0, 3))

    def test_a_joint_takes_wood_in_one_hand_pegs_in_the_other_and_its_tools_within_reach(self):
        chisel, mallet, pegs = item("chisel", "/obj/item/chisel"), item("wooden mallet", "/obj/item/mallet"), item("wooden dowels", "/obj/item/dowels")
        stool = goods.BY_KEY["stool"]
        turn = lambda actor, near=(): goods.make(situation(look(actor, near)), stool)  # noqa: E731
        bagged = me(left=logs(2), right=pegs, items=[chisel, mallet])
        self.assertEqual(turn(bagged), [{"do": "drop", "material": "chisel"}])
        ready = [lay(chisel), lay(mallet)]
        self.assertEqual(turn(me(left=logs(2), right=pegs), ready), [{"do": "swap_hand"}])  # the wood belongs in the working hand
        self.assertEqual(turn(me(right=logs(2), left=pegs), ready), [{"do": "craft", "recipe": stool.recipe, "material": "wood log"}])
        self.assertEqual(turn(me(left=boards(1), items=[FLINT]), ready), [{"do": "drop", "material": "sharpened flint"}])

    def test_a_part_that_is_still_to_be_made_comes_before_those_that_lie_ready(self):
        """In a trial climb she picked her pegs up and laid them down again a dozen times on the way to a chisel."""
        pegs, away = lay(item("wooden dowels", "/obj/item/dowels"), 3), [{"do": "travel", "x": 60, "y": 50}]
        sit = situation(look(me(left=boards(2)), [pegs]))
        sit.works = types.SimpleNamespace(get=lambda key: away, take_up=lambda key: goods.DONE, asked=())
        self.assertEqual(goods.make(sit, goods.BY_KEY["stool"]), away)
        sit.works.get = lambda key: goods.DONE
        self.assertEqual(goods.make(sit, goods.BY_KEY["stool"]), [{"do": "pick_up", "target": pegs["ref"]}])
        self.assertEqual(sit.works.asked, ("wooden dowel", "chisel", "mallet"))  # those stay on her when she lays things down

    def test_the_workshop_knows_the_cheapest_way_to_a_chisel_and_a_mallet(self):
        """Live 2026-12-28 and in a trial climb: eight stones for one chisel, three minutes of sifting each, while a pickaxe breaks as many in half a minute."""
        asked, plan = [], [{"do": "travel", "x": 60, "y": 50}]
        works = types.SimpleNamespace(get=lambda key: asked.append(key) or answers.pop(0), take_up=lambda key: [{"do": "take", "item": key}])
        for need, name in ((goods.CHISEL, "chisel"), (goods.MALLET, "simple wooden mallet")):
            answers = [plan, goods.DONE]
            sit = situation(look(me()))
            sit.works = works
            self.assertEqual(goods.part(sit, need), plan)
            self.assertEqual(goods.part(sit, need), [{"do": "take", "item": need.key}])  # it lies at the shop
            sit = situation(look(me(right=item(name, need.key))))
            sit.works = works
            self.assertEqual(goods.part(sit, need), goods.DONE)
        self.assertEqual(asked, [goods.CHISEL.key] * 2 + [goods.MALLET.key] * 2)
        self.assertEqual(goods.effort(goods.BY_KEY["stool"], {goods.CHISEL.key: 3.0, goods.MALLET.key: 0.0}.get) - goods.effort(goods.BY_KEY["stool"]._replace(parts=(goods.DOWELS,))), 3.0)

    def test_only_what_furnishes_a_room_takes_up_one_of_its_tiles(self):
        """In a trial climb she laid the chisel down to whittle pegs, was sent on to the next free tile and took it along, over and over."""
        box = standing_house("cabin")
        tiles = [list(tile[:2]) + [1] for tile in progress._floor(prosperity.site_of(situation(look(me()), box), "cabin"))]
        goes = lambda: progress.furnish(situation(look(me()), box), goods.BY_KEY["torch mount"])  # noqa: E731
        spots = []
        with patch.object(goods, "make", side_effect=lambda sit, thing, spot, **kw: spots.append(spot(sit)[0])):
            goes()
            box["prosperity"]["things"] = {"chisel": tiles[0]}
            goes()
            box["prosperity"]["things"] = {"woven basket": tiles[0]}
            goes()
        self.assertEqual([[step["x"], step["y"]] for step in spots], [tiles[0][:2], tiles[0][:2], tiles[1][:2]])

    def test_a_cart_waits_for_its_wheels(self):
        part = lambda name, dx, ref: {"ref": ref, "name": name, "type": "/obj/item/part", "item": True, "dx": dx, "dy": 0}  # noqa: E731
        turn = lambda actor, near=(): goods.make(situation(look(actor, near)), goods.BY_KEY["cart"])  # noqa: E731
        stones = item("stone block", "/obj/item/stack/material/stone", 8)
        self.assertEqual(turn(me(left=stones)), [{"do": "craft", "recipe": "chisel", "material": "stone block"}])  # a wheel is cut with one
        chisel, wheels = part("chisel", 0, "[0xc]"), [part("wooden wheel", 1, "[0xw1]"), part("wooden wheel", 0, "[0xw2]")]
        self.assertEqual(turn(me(left=logs(10)), [chisel]), [{"do": "craft", "recipe": "wooden wheel", "material": "wood log"}])
        self.assertEqual(turn(me(left=boards(40)), [chisel] + wheels), [{"do": "craft", "recipe": "wooden cart", "material": "plank"}])
        self.assertEqual(turn(me(left=boards(40)), [chisel, part("wooden wheel", 4, "[0xw1]")]), [{"do": "pick_up", "target": "[0xw1]"}])

    def test_a_raft_is_lashed_with_cord_from_sinew_and_set_up_at_the_shore(self):
        turn = lambda actor, near=(), **kw: progress.do(situation(look(actor, near, **kw)), "raft")  # noqa: E731
        deer = {"ref": "[0xdeer]", "name": "deer", "type": "/mob/living/simple_animal/deer/male", "mob": True, "stat": 0, "dx": 4, "dy": 0}
        rabbit = dict(deer, ref="[0xrab]", name="rabbit", type="/mob/living/simple_animal/rabbit", dx=2)
        self.assertEqual(turn(me(right=AXE), [rabbit, deer]), [{"do": "attack", "target": deer["ref"]}])  # a rabbit has no sinew to speak of
        self.assertEqual(turn(me(right=AXE), [rabbit, dict(deer, stat=2)]), [{"do": "butcher", "target": deer["ref"]}])
        sinew = item("sinew", "/obj/item/stack/sinew")
        self.assertEqual(turn(me(right=sinew)), [{"do": "use"}])
        cord = lambda count: item("sinew binding cord", "/obj/item/stack/material/rope", count)  # noqa: E731
        ready = me(left=logs(10), right=cord(2))
        sea = ground("/turf/floor/beach/water/shallowsaltwater", 5, 0, name="saltwater")
        self.assertEqual(turn(ready, terrain=[sea]), [{"do": "go", "target": sea["ref"]}])
        self.assertEqual(turn(ready, terrain=[dict(sea, dx=1)]), [{"do": "craft", "recipe": "raft", "material": "wood log"}])

    def test_things_are_set_up_on_open_ground_near_home_clear_of_the_house(self):
        box = standing_house(x=52)
        spot = lambda **kw: goods.yard(situation(look(me(**kw), [FIRE]), box))  # noqa: E731
        self.assertEqual(spot(), "done")
        self.assertEqual(spot(x=53, y=58)[0]["do"], "travel")  # against the wall: a step away
        self.assertEqual(spot(x=100)[0]["do"], "travel")

    def test_things_are_set_up_and_fires_are_lit_above_the_tide(self):
        shore = lambda level, band=None: {"ground": [[level(dx, dy) for dx in range(-4, 5)] for dy in range(-4, 5)], **({"flood_band": band} if band else {})}  # noqa: E731
        beach, inland, higher = lambda dx, dy: 0.5 if dx < 3 else 1.5, lambda dx, dy: 1.5, [{"do": "travel", "x": 53, "y": 50}]
        turn = lambda level, band=None, script=scripts.campfire, near=(): script(situation(look(me(left=logs(4)), near, **shore(level, band)), {}))  # noqa: E731
        self.assertEqual([turn(level, script=goods.yard) for level in (inland, beach)], ["done", higher])
        self.assertEqual([turn(level)[0] for level in (inland, beach, lambda dx, dy: 0.5)], [{"do": "craft", "recipe": "campfire", "material": "wood log"}, higher[0],
                                                                                           {"do": "craft", "recipe": "campfire", "material": "wood log"}])
        # A river in flood covers what is higher than the tide too: a level more keeps her fire dry, and when there is none she goes to look for it.
        self.assertEqual(turn(lambda dx, dy: 2 if dx < 3 else 3, 1), higher)
        self.assertEqual(turn(lambda dx, dy: 2 if dx < 3 else 2.5, 1)[0]["do"], "explore")

    def test_a_fire_that_stands_in_water_is_none(self):
        drowned = dict(FIRE, flooded=1, lit=0)
        sit = situation(look(me(left=logs(4)), [drowned]), {})
        self.assertEqual((scripts.is_fire(sit, drowned), scripts.is_fire(sit, FIRE), water.fire({"nearby": [drowned]})), (False, True, None))
        self.assertEqual(scripts.campfire(sit)[0]["do"], "craft")  # another one, where it is dry
        self.assertEqual(scripts.campfire(situation(look(me(left=logs(4)), [dict(drowned, flooded=0)]), {})), "done")
        box = {"study": {"bench": [51, 50, 1]}}
        for row, known in ((FIRE, True), (drowned, False), (FIRE, True)):
            sit = situation(look(me(), [row]), box)
            prosperity.look(sit)
            self.assertEqual("campfire" in prosperity.notes(sit)["things"], known)


class WalledInTests(unittest.TestCase):
    """Fifth trial: her new hatchet lay on the toolsmith's bench between two anvils, a kiln and a cart, and each job that wanted an axe walked to it in vain."""
    AROUND = {(51, 50): "/obj/structure/anvil", (52, 49): "/obj/structure/anvil/stone", (51, 48): ways.KILN}

    def step(self, west, job="axe"):
        axe = lay(dict(AXE, size=2), 1, -1)
        near = [axe] + [{"ref": f"[0x{x}{y}]", "name": kind.rsplit("/", 1)[-1], "type": kind, "dense": 1, "dx": x - 50, "dy": y - 50}
                        for (x, y), kind in {(51, 49): ways.TOOLSMITH, (50, 49): west, **self.AROUND}.items()]
        flat = [[0] * 9 for _ in range(9)]
        box = {"work": {"maker": {"shop": {"at": [50, 50, 1], "dir": [0, -1]}, "stands": {kind: [x, y, 1] for (x, y), kind in self.AROUND.items()}}}}
        sit = situation(look(me(known=STONE_AGE), near, light=1, ground=flat, type="/turf/floor/grass"), box)
        return progress.do(sit, job), sit

    def test_the_cart_beside_it_is_dragged_off(self):
        plan, _ = self.step(maker.CARTS + "/wooden")
        self.assertEqual((plan[0]["do"], plan[0]["why"]), ("work", "drag the wooden out of the way"))

    def test_behind_things_she_needs_it_is_let_be(self):
        plan, sit = self.step("/obj/structure/closet/chest")
        self.assertIn(AXE["ref"], sit.ignored)
        self.assertNotIn(AXE["ref"], str(plan))

    def test_what_she_can_get_at_is_picked_up_as_before(self):
        with patch.dict(self.AROUND):
            self.AROUND.pop((51, 50))
            plan, sit = self.step("/obj/structure/closet/chest")
        self.assertEqual((plan, list(sit.ignored)), ([{"do": "pick_up", "target": AXE["ref"]}], []))


class HouseTests(unittest.TestCase):
    def test_a_better_building_is_planned_once_its_chapters_are_known(self):
        turn = lambda known, box: progress.house(situation(look(me(known=known)), box))  # noqa: E731
        self.assertEqual(turn(STONE_AGE[:2], {}), "done")
        self.assertEqual(turn(STONE_AGE, {}), [{"do": "blueprint", "name": "cabin"}])  # there is room for a chest in it
        self.assertEqual(turn(STONE_AGE, standing_house("cabin")), "done")
        self.assertEqual(turn(STONE_AGE + ["stone_masonry"], standing_house(x=52, y=70)), [{"do": "blueprint", "name": "house"}])

    def test_a_house_with_pieces_missing_is_gone_back_to(self):
        box = standing_house("cabin", share=0.9, x=52, y=70)
        door = prosperity.front("cabin", box["prosperity"]["buildings"]["cabin"])
        self.assertEqual(progress.house(situation(look(me(known=STONE_AGE)), box)), [{"do": "travel", "x": door[0], "y": door[1]}])
        there = situation(look(me(known=STONE_AGE, x=door[0], y=door[1])), box)
        self.assertEqual(progress.house(there)[0]["do"], "wait")
        self.assertEqual((box["project"]["name"], box["project"]["x"]), ("cabin", 52))
        self.assertEqual([bool(progress.house(there)) for _ in range(2)], [True, False])
        # Another piece found missing is another reason to go back.
        box["prosperity"]["buildings"]["cabin"]["share"] = 0.8
        self.assertEqual([bool(progress.house(there)) for _ in range(3)], [True, True, False])

    def test_small_things_are_made_until_a_wall_is_within_her_skill(self):
        unskilled = lambda **kw: me(known=STONE_AGE, log_wall_skill={"need": 110, "have": 108, "ok": 0}, **kw)  # noqa: E731
        box = {}
        turn = lambda: progress.house(situation(look(unskilled(left=logs(3))), box))  # noqa: E731
        made = [turn()[0]["steps"][-1]["recipe"] for _ in range(4)]
        self.assertEqual(made, ["fire drill", "fire drill", "wooden spade", "wooden spade"])  # nothing came of it, so she turns to the next
        box["work"]["maker"].update(tries={}, bad={}, made=[DRILL])
        self.assertEqual(turn()[0]["steps"][-1]["recipe"], "wooden spade")  # each kind teaches her once
        planned = {"project": blueprints.start("hut", look(me()))}
        self.assertEqual(routines.Routines().choose(situation(look(unskilled(right=AXE, opened=[]), [FIRE, BENCH]), planned)).name, "work: make a campfire")

    def test_open_ground_is_looked_for_round_home(self):
        box = {}
        rocks = [{"ref": f"[0xt{dx}{dy}]", "name": "boulder", "type": "/obj/structure/boulder", "dense": 1, "dx": dx, "dy": dy} for dx in range(-4, 5) for dy in range(-4, 5)]
        turn = lambda at=(50, 50), near=rocks: progress.house(situation(look(me(known=STONE_AGE, x=at[0], y=at[1]), near), box))  # noqa: E731
        seen, step = [], turn()
        while step:
            seen.append((step[0]["x"], step[0]["y"]))
            step = turn(seen[-1])
        self.assertEqual(seen[:4], [(62, 50), (62, 62), (50, 62), (38, 62)])  # in widening circles round where the search began
        self.assertEqual(len(seen), maker.ROAMS - 1)
        self.assertNotIn("ground", goods.memo(situation(look(me()), box)))
        self.assertEqual(turn()[0]["x"], 62)
        self.assertEqual(turn((62, 50), []), [{"do": "blueprint", "name": "cabin"}])
        self.assertNotIn("ground", box["work"])  # the next building is looked for round the home she has then
        self.assertEqual(progress.house(situation(look(me(known=STONE_AGE), rocks), {"home": {"x": 90, "y": 50, "z": 1}})), [{"do": "travel", "x": 88, "y": 50}])

    def test_no_building_goes_where_the_tide_comes(self):
        shore = lambda level: dict(look(me(), []), here={"ground": [[level(dx, dy) for dx in range(-4, 5)] for dy in range(-4, 5)]})  # noqa: E731
        self.assertIsNone(blueprints.choose_site("hut", shore(lambda dx, dy: 0.5 if dx < 2 else 1)))  # three columns above it are too narrow
        self.assertEqual(blueprints.choose_site("hut", shore(lambda dx, dy: 0.5 if dx < 1 else 1))[0], 51)
        self.assertIsNotNone(blueprints.choose_site("hut", shore(lambda dx, dy: 0.5)))  # she knows no other ground

    def test_a_roof_waits_for_a_stack_large_enough(self):
        project = blueprints.start("hut", look(me()))
        roof = next(piece for piece in blueprints.pieces(project) if piece["role"] == "roof")
        holding = lambda count: {"left_hand": {"name": "leaf bundle"}, "items": [{"name": "leaf bundle", "amount": count}]}  # noqa: E731
        self.assertIsNone(blueprints.recipe_for(roof, project, holding(1))[0])
        self.assertEqual(blueprints.recipe_for(roof, project, holding(2))[0], "thatch roofing")

    def test_a_building_goes_on_dry_ground_and_its_roof_is_laid_from_beside_the_support(self):
        near = look(me(), [])
        flat = lambda level: {"ground": [[level(dx, dy) for dx in range(-4, 5)] for dy in range(-4, 5)]}  # noqa: E731
        near["here"] = flat(lambda dx, dy: None if dx < 2 else 0)
        self.assertIsNone(blueprints.choose_site("hut", near))  # three dry columns are too narrow
        near["here"] = flat(lambda dx, dy: 3 * dx)
        self.assertIsNone(blueprints.choose_site("hut", near))  # whoever comes from above would walk onto the roof
        near["here"] = flat(lambda dx, dy: None if dx < 1 else 5)
        self.assertEqual(blueprints.choose_site("hut", near)[0], 51)
        project = blueprints.start("hut", near)
        self.assertIsNotNone(project)
        pieces = blueprints.pieces(project)
        support = next(piece for piece in pieces if piece["role"] == "roof support")
        for roof in (piece for piece in pieces if piece["role"] == "roof"):
            stand = blueprints.stand_tile(roof, project, [support])
            self.assertNotEqual(stand[:2], (support["x"], support["y"]))


class RoomTests(unittest.TestCase):
    """What goes into a finished hut, whose lower left corner is at (60, 60)."""

    def setUp(self):
        self.box = standing_house()
        self.tiles = progress._floor(prosperity.site_of(situation(look(me()), self.box), "hut"))

    def turn(self, key, tile=None, near=(), **kw):
        x, y = tile[:2] if tile else (50, 50)
        return progress.do(situation(look(me(known=STONE_AGE, x=x, y=y, **kw), near), self.box), key)

    def test_the_torch_is_put_up_on_a_free_tile_inside(self):
        first = self.tiles[0]
        self.assertEqual(self.turn("torch mount", left=logs(1)), [{"do": "travel", "x": first[0], "y": first[1]}])
        self.assertEqual(self.turn("torch mount", first, left=logs(1)), [{"do": "craft", "recipe": "torch mount", "material": "wood log"}])
        self.box["prosperity"]["things"] = {"torch mount": [*first[:2], 1]}
        self.assertEqual(self.turn("figurine", first, left=logs(1)), [{"do": "travel", "x": self.tiles[1][0], "y": self.tiles[1][1]}])

    def test_the_sign_hangs_on_a_wall_and_names_the_house(self):
        tile = next(tile for tile in self.tiles if tile[2])
        self.assertEqual(self.turn("sign", tile, left=logs(3)),
                         [{"do": "build", "recipe": "custom rustic sign", "material": "wood log", "dir": tile[2], "choose": "Ada's house"}])

    def test_mats_are_all_cut_first_and_cover_half_the_floor(self):
        tiles = self.tiles
        half = (len(blueprints.interior(prosperity.site_of(situation(look(me()), self.box), "hut"))) + 1) // 2
        self.assertEqual(self.turn("mat", left=leaves(half - 1))[0]["do"], "explore")
        self.assertEqual(self.turn("mat", left=leaves(half)), [{"do": "travel", "x": tiles[0][0], "y": tiles[0][1]}])
        self.assertEqual(self.turn("mat", tiles[0], left=leaves(half))[0]["recipe"], "rush matting")
        mats = [{"ref": f"[0xm{n}]", "name": "rush matting", "type": "/obj/covers/mat", "dx": tile[0] - tiles[0][0], "dy": tile[1] - tiles[0][1]}
                for n, tile in enumerate(tiles[:half])]
        self.assertEqual(self.turn("mat", tiles[0], mats[:1], left=leaves(half - 1)), [{"do": "travel", "x": tiles[1][0], "y": tiles[1][1]}])
        self.assertEqual(self.turn("mat", tiles[0], mats), "done")

    def test_she_goes_in_to_see_how_it_is(self):
        first = self.tiles[0]
        self.assertEqual(self.turn("visit"), [{"do": "travel", "x": first[0], "y": first[1]}])
        self.assertEqual(self.turn("visit", first), "done")


class LarderTests(unittest.TestCase):
    MEAT = item("raw meat", "/obj/item/weapon/reagent_containers/food/snacks/meat")
    COOKED = item("roasted meat", "/obj/item/weapon/reagent_containers/food/snacks/meat")

    def turn(self, actor, near=(), box=None):
        return progress.larder(situation(look(actor, near), box))

    def test_food_is_hunted_cooked_at_home_and_kept(self):
        box = {"prosperity": {"things": {"campfire": [70, 50, 1]}}}
        self.assertEqual(self.turn(me(right=AXE), box=box)[0]["do"], "explore")
        self.assertEqual(self.turn(me(right=self.MEAT), box=box), [{"do": "travel", "x": 69, "y": 50}])
        cold = dict(FIRE, dx=1, lit=0, fuel=5)
        self.assertEqual(self.turn(me(right=self.MEAT), [cold], box), [{"do": "cook", "target": FIRE["ref"]}])
        self.assertEqual(self.turn(me(), [cold], box), [{"do": "light_fire", "target": FIRE["ref"]}])
        self.assertEqual(self.turn(me(), [dict(cold, lit=1)], box), [{"do": "wait", "ticks": 50}])
        self.assertEqual(self.turn(me(), [dict(cold, lit=1), lay(self.COOKED, 1)], box), [{"do": "pick_up", "target": self.COOKED["ref"]}])
        self.assertEqual(self.turn(me(right=self.COOKED), box=box), "done")

    def test_food_on_a_fire_out_of_sight_is_gone_back_for(self):
        box = {"work": {"cooking": 1}, "prosperity": {"things": {"campfire": [70, 50, 1]}}}
        self.assertEqual(self.turn(me(right=AXE), box=box), [{"do": "travel", "x": 69, "y": 50}])
        lost = {"work": {"cooking": 1}}
        self.assertEqual(self.turn(me(right=AXE), box=lost)[0]["do"], "explore")  # no fire she knows of: hunt again
        self.assertNotIn("cooking", lost["work"])

    def test_food_that_never_cooks_is_let_be(self):
        box = {"work": {"cooking": 1}}
        burning = dict(FIRE, dx=1, lit=1, fuel=5)
        waits = [self.turn(me(right=AXE), [burning], box)[0]["do"] for _ in range(progress.COOKING_LOOKS + 1)]
        self.assertEqual(waits, ["wait"] * progress.COOKING_LOOKS + ["explore"])


class StepTests(unittest.TestCase):
    def test_one_job_is_seen_through_before_the_next(self):
        box = {}
        first = progress.step(situation(look(me(right=AXE), [FIRE]), box))
        self.assertTrue(first)
        job = box["work"]["now"]
        self.assertEqual(box["work"]["steps"][job], 1)
        progress.step(situation(look(me(right=AXE, calorie_reserve="starving"), [FIRE]), box))
        self.assertEqual((box["work"]["now"], box["work"]["steps"][job]), (job, 2))

    def test_a_job_that_takes_too_long_is_given_up_until_a_new_chapter(self):
        box = {}
        turn = lambda known=("weaving",): situation(look(me(right=AXE, known=known, opened=[]), [FIRE]), box)  # noqa: E731
        prosperity.look(turn(), now=0)
        progress.step(turn())
        job = box["work"]["now"]
        box["work"]["steps"][job] = prosperity.WORK_LIMIT
        progress.step(turn())
        self.assertNotEqual(box["work"]["now"], job)
        self.assertTrue(prosperity.given_up(turn(), job))
        prosperity.look(turn(("weaving", "basic_tools")), now=10)
        self.assertFalse(prosperity.given_up(turn(), job))

    def test_a_thing_that_takes_far_longer_than_reckoned_is_let_be_for_a_while(self):
        """In a trial climb she sifted soil for an hour for the stone of one stool, a new step every three minutes."""
        box, start = {}, time.time()

        def turn(after):
            sit = situation(look(me(right=AXE, known=("weaving",), opened=[]), [FIRE]), box)
            with patch.object(progress.time, "time", return_value=start + after):
                progress.step(sit)
            return box["work"]["now"]

        prosperity.look(situation(look(me(right=AXE, known=("weaving",), opened=[]), [FIRE]), box), now=0)
        job = turn(0)
        self.assertIn(job, goods.BY_KEY)
        self.assertEqual([turn(after) for after in (progress.TURN, 9 * progress.TURN, 10 * progress.TURN)], [job] * 3)  # a turn counts for no more than TURN
        self.assertEqual(box["work"]["spent"][job], 3 * progress.TURN)
        self.assertEqual([turn((10 + more) * progress.TURN) for more in (1, 2)] + [job], [job, box["work"]["now"], job])
        self.assertNotEqual(box["work"]["now"], job)
        self.assertLess(box["work"]["out"][job], prosperity.YEAR)

    def test_she_goes_far_only_for_what_cannot_wait(self):
        """The live Ada walked 35 tiles from home for the sinew of a headband, and met a bear there."""
        def leash(job, pressing=False):
            sit = situation(look(me(), [FIRE]), {})
            with patch.object(gear, "look", return_value=types.SimpleNamespace(pressing=pressing)), patch.object(gear, "fetch"), patch.object(gear, "mend"), \
                    patch.object(care, "stock"), patch.object(progress, "furnish"), patch.object(goods, "get"), patch.object(goods, "make"):
                progress.do(sit, job)
            return maker.works(sit).leash

        self.assertEqual({leash(job) for job in ("wear:head", "mend", "bandages", "stool")}, {progress.CLOSE})
        self.assertEqual({leash("wear:suit", pressing=True), leash("campfire"), leash("spade")}, {maker.ROAMS})

    def test_a_job_that_has_to_wait_stays_on_the_list(self):
        box = {"study": {"row": study_row(points=20), "bench": [51, 50, 1], "pause": 4e9}}
        turn = situation(look(me(right=AXE, known=("weaving",), opened=["basic_tools"]), [BENCH, FIRE]), box)
        self.assertEqual(study.study(turn), study.LATER)
        self.assertTrue(progress.step(turn))
        self.assertNotIn("chapter", box["work"]["now"])
        self.assertFalse(prosperity.given_up(turn, "chapter:basic_tools"))

    def test_her_place_is_kept_over_a_restart(self):
        with tempfile.TemporaryDirectory() as folder:
            kept = memory.CharacterMemory.load("Ada", folder)
            for actor, near, row in ((me(), [BENCH], study_row()), (me(right=AXE, known=STONE_AGE, left=logs(10)), [FIRE], None)):
                sit = situation(look(actor, near, row), kept.data)
                prosperity.look(sit, now=0)
                progress.step(sit)
            kept.dirty = True
            kept.save()
            again = memory.CharacterMemory.load("Ada", folder)
            for part in progress.STATE:
                self.assertTrue(kept.data[part])
                self.assertEqual(again.data[part], kept.data[part])


class RoutineTests(unittest.TestCase):
    def test_a_need_that_goes_first_leaves_the_work_untried(self):
        box = {"prosperity": {"things": {"campfire": [52, 50, 1]}}}
        actor = me(right=AXE, left=logs(4), known=["weaving"], opened=[])
        busy = look(actor, [FIRE], on_roof=1)
        self.assertEqual(routines.Routines().choose(situation(busy, box)).name, "climb down")
        self.assertFalse(box.get("work"))
        self.assertEqual(routines.Routines().choose(situation(look(actor, [FIRE]), box)).plan, [{"do": "craft", "recipe": "pack basket", "material": "wood log"}])
        self.assertEqual(box["work"]["now"], "pack basket")

    def test_a_job_whose_steps_come_to_nothing_is_let_go(self):
        box = {"prosperity": {"things": {"campfire": [52, 50, 1]}}}
        tree = {"ref": "[0xtree]", "name": "tree", "type": "/obj/structure/wild/tree", "branches": 0, "dx": 3, "dy": 0}
        turn = situation(look(me(right=AXE, known=["weaving"], opened=[]), [FIRE, tree]), box)
        keeper = routines.Routines()
        for _ in range(routines.STUCK_LIMIT):
            choice = keeper.choose(turn)
            self.assertEqual(box["work"]["now"], "pack basket")
            keeper.record(choice, "not possible: chop needs an axe")
            keeper.directed("{}")  # the director has looked at it and lets the work go on
        keeper.choose(turn)
        self.assertNotEqual(box["work"]["now"], "pack basket")
        self.assertTrue(prosperity.given_up(turn, "pack basket"))
        self.assertEqual(keeper.fruitless, 0)
        keeper.record(choice, "equip failed (no_slot); click ok (done)")  # something was done
        self.assertEqual(keeper.fruitless, 0)

    def test_the_stick_for_a_hatchet_comes_off_her_back(self):
        stick, twine = item("sharpened stick", "/obj/item/weapon/branch/sharpened"), item("crude twine", "/obj/item/stack/crude_twine")
        held = me(left=twine, right=FLINT, items=[stick], worn=["sharpened stick"], worn_slots={"back": stick})
        self.assertEqual(scripts.axe(situation(look(held))), [{"do": "drop", "material": "sharpened stick"}])
        self.assertEqual(scripts.axe(situation(look(me(right=FLINT, items=[twine]), [lay(stick)]))), [{"do": "bind_axe", "target": stick["ref"]}])
        self.assertEqual(scripts.axe(situation(look(me(right=FLINT, left=stick), [lay(twine)]))), [{"do": "bind_axe", "target": 0}])
        packed = me(right=FLINT, left=stick, items=[twine], worn_slots={"back": item("pack basket", "/obj/item/weapon/storage/backpack/pack_basket")})
        self.assertEqual(scripts.axe(situation(look(packed))), [{"do": "drop", "material": "crude twine"}])  # out of the bag

    def test_someone_stranded_on_a_roof_climbs_down(self):
        choice = routines.Routines().choose(situation(look(me(right=AXE), [FIRE, BENCH], on_roof=1)))
        self.assertEqual((choice.name, choice.plan), ("climb down", [{"do": "verb", "name": "Climb Down"}]))

    def test_a_camp_with_its_tools_gets_on_by_itself(self):
        choice = routines.Routines().choose(situation(look(me(right=AXE), [FIRE, BENCH])))
        self.assertEqual(choice.name, "work: learn basic tools")  # the log says what she is at
        self.assertTrue(choice.plan)

    def test_half_a_log_does_not_count_as_a_whole_one(self):
        actor = lambda count: me(right=logs(3), items=[AXE, item("wood log", "/obj/item/stack/material/wood", count, ref="[0xhalf]")])  # noqa: E731
        self.assertEqual(scripts.campfire(situation(look(actor(1))))[0]["do"], "craft")
        self.assertEqual(scripts.campfire(situation(look(actor(0.5))))[0]["do"], "explore")

    def test_one_campfire_is_enough_for_a_camp(self):
        actor = me(right=AXE, left=logs(4), opened=[])
        near = {"home": {"x": 70, "y": 50, "z": 1}, "prosperity": {"things": {"campfire": [70, 50, 1]}}}
        self.assertEqual(routines.Routines().choose(situation(look(actor), near)).name, "work: build a research bench")
        far = {"home": {"x": 300, "y": 50, "z": 1}}
        self.assertEqual(routines.Routines().choose(situation(look(actor), far)).plan[0]["recipe"], "campfire")

    def test_the_director_may_order_it(self):
        self.assertEqual(scripts.name_of("research"), "progress")
        self.assertEqual(scripts.from_text("Study the next chapter at the bench"), "progress")

    def test_a_fire_the_game_calls_unlit_is_lit(self):
        for lit, want in ((0, "light_fire"), (False, "light_fire"), (1, None), (None, None)):
            with self.subTest(lit=lit):
                step = scripts.cook(situation(look(me(), [dict(FIRE, lit=lit)])), laid=True)
                self.assertEqual(step and step[0]["do"], want)

    def test_flint_is_knapped_until_stone_arms_is_learned(self):
        actor = me(left=item("flint", "/obj/item/weapon/flint", ref="[0xf1]"), right=item("flint", "/obj/item/weapon/flint", ref="[0xf2]"),
                   recipe_gates={"sharpen_flint": 0})
        self.assertEqual(scripts.flint(situation(look(actor))), [{"do": "knap", "target": 0}])
        self.assertEqual(autopilot.expand_skill({"skill": "knap", "target": ME}, actor), ([{"do": "click", "target": "[0xf1]", "choose": "Sharp flake"}], ""))
        one = me(left=item("flint", "/obj/item/weapon/flint", ref="[0xf1]"))
        self.assertIn("two raw flints", autopilot.expand_skill({"skill": "knap", "target": ME}, one)[1])

    def test_an_axe_is_knapped_with_one_hand(self):
        # Live Gaia: with a broken arm she turned from one hand to the other 289 times and never drank.
        flint = lambda ref, **kw: item("flint", "/obj/item/weapon/flint", ref=ref, **kw)  # noqa: E731
        def turn(right, items=(), beside=()):
            actor = me(left=dict(item(scripts.LAME, "", ref=None)), right=right, known=["basic_tools"], opened=[], items=[row for row in (right, *items) if row])
            actor["active_hand"] = "right"
            rows = [dict(row, item=True, dx=0, dy=0) for row in beside]
            step = scripts.axe(situation(look(actor, rows)))[0]
            return step["do"], autopilot.expand_skill({"skill": step["do"], "target": step["target"]}, actor, {row["ref"]: row for row in rows})[0]

        held, other = flint("[0xf1]"), flint("[0xf2]")
        self.assertEqual(turn(held, [flint(None)]), ("knap_axe", [{"do": "drop"}]))
        self.assertEqual(turn(None, [flint(None)], [other]), ("knap_axe", [{"do": "take", "item": "flint"}]))
        self.assertEqual(turn(held, [], [other]), ("knap_axe", [{"do": "click", "target": "[0xf2]", "choose": "Hand axe"}]))

    def test_an_axe_is_knapped_from_flint_once_toolmaking_is_known(self):
        flints = dict(left=item("flint", "/obj/item/weapon/flint", ref="[0xf1]"), right=item("flint", "/obj/item/weapon/flint", ref="[0xf2]"))
        knows, unread = dict(known=["basic_tools"], opened=[]), dict(known=[], opened=["basic_tools"])
        self.assertEqual(scripts.axe(situation(look(me(**flints, **knows)))), [{"do": "knap_axe", "target": 0}])
        self.assertEqual(autopilot.expand_skill({"skill": "knap_axe", "target": ME}, me(**flints)), ([{"do": "click", "target": "[0xf1]", "choose": "Hand axe"}], ""))
        rock = {"ref": "[0xrock]", "name": "rock", "type": "/obj/structure/wild/rock", "dx": 2, "dy": 0}
        self.assertEqual(scripts.axe(situation(look(me(**knows), [rock]))), [{"do": "find_flint", "target": rock["ref"]}])
        self.assertNotIn("knap_axe", str(scripts.axe(situation(look(me(**flints, **unread), [rock])))))
        self.assertNotIn("knap_axe", str(scripts.axe(situation(look(me(**flints, **knows), [rock])), another=True, knapped=False)))
        self.assertEqual(scripts.ladder(situation(look(me(right=FLINT, **knows), [rock]))), "axe")  # no stick is wanted for its handle
        raw = item("flint", "/obj/item/weapon/flint", ref="[0xf1]")
        self.assertEqual(scripts.ladder(situation(look(me(right=raw, **knows), [rock]))), "axe")  # a blade made of it first would be laid down for the next
        self.assertEqual(scripts.ladder(situation(look(me(right=FLINT, **unread), [rock]))), "spear")


if __name__ == "__main__":
    unittest.main()
