"""Learning from research books and using what was learned (tools/agent-control/progress.py), without the game."""
import re
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools" / "agent-control"))

import autopilot  # noqa: E402
import blueprints  # noqa: E402
import memory  # noqa: E402
import progress  # noqa: E402
import routines  # noqa: E402
import scripts  # noqa: E402

ME = "[0xme]"
BENCH = {"ref": "[0xbench]", "name": "research bench", "type": "/obj/structure/research_bench", "dx": 1, "dy": 0}
FIRE = {"ref": "[0xfire]", "name": "campfire", "type": "/obj/structure/oven/fireplace", "dx": 2, "dy": 0}
AXE = {"ref": "[0xaxe]", "name": "flint hatchet", "type": "/obj/item/weapon/material/hatchet/tribal/flint"}
BOOK = {"ref": "[0xbook]", "name": "book", "type": "/obj/item/weapon/book"}


def route(name, subject, source, amount, **extra):
    return dict({"name": name, "kind": "Material / global", "inputs": [(source, source, str(amount))], "tools": [], "how": "", "era": 0, "research": subject}, **extra)


class Tree:
    """The few recipes these tests need, shaped like techtree.TechTree.routes."""

    def __init__(self):
        self.routes = {
            "/obj/item/handle": [route("crude wooden handle", "basic_tools", "/material/wood", 1)],
            "/obj/item/drill": [route("fire drill", "basic_tools", "/material/wood", 2)],
            "/obj/item/iron": [route("iron thing", "basic_tools", "/material/iron", 1)],
            "/obj/structure/big": [route("big thing", "basic_tools", "/material/wood", 90)],
            "/obj/covers/floor": [route("thatch floor", "primitive_construction", "/material/wood", 1)],
            "/obj/item/wedge": [route("wooden wedge", "primitive_construction", "/material/wood", 1)],
            "/obj/structure/support": [route("roof support", "primitive_construction", "/material/wood", 2)],
        }


def item(name, kind, amount=1, ref=None):
    return {"ref": ref or f"[0x{name}]", "name": name, "type": kind, "amount": amount}


def me(left=None, right=None, items=(), known=(), opened=("basic_tools", "primitive_construction"), **kw):
    held = [row for row in (left, right) if row]
    state = {"ref": ME, "x": 50, "y": 50, "z": 1, "left_hand": left or "empty", "right_hand": right or "empty", "active_hand": "right", "intent": "help",
             "stat": 0, "carried": [f"{row['name']} (pocket)" for row in items], "items": held + list(items), "worn": [],
             "nutrition": 500, "max_nutrition": 500, "water": 300, "max_water": 300,
             "research": {"book_mode": 1, "exempt": 0, "known": list(known), "open": list(opened)}}
    state.update(kw)
    return state


def study_row(**kw):
    return dict({"book": "book", "subject": "basic_tools", "points": 0, "target": 100, "trials_left": 50, "prototypes_left": 5, "inspected": []}, **kw)


def look(actor, nearby=(), study=None):
    out = {"self": actor, "nearby": list(nearby), "terrain": [], "here": {}, "surroundings": {}}
    if study is not None:
        out["screens"] = [{"screen": 1, "ref": BENCH["ref"], "status": "interactive", "study": study}]
    return out


def situation(observation, box=None, tree=True):
    kit = autopilot.routine_kit()
    kit.tree = Tree() if tree else None
    refs = [ME] + [row["ref"] for row in observation["nearby"]]
    return routines.Situation(observation, refs, kit, box=box if box is not None else {})


class ProofTests(unittest.TestCase):
    def test_only_what_one_person_gathers_is_made_to_learn_from(self):
        names = [row[0] for row in progress.proofs(Tree(), "basic_tools")]
        self.assertEqual(names, ["crude wooden handle", "fire drill"])
        self.assertEqual([row[0] for row in progress.proofs(Tree(), "primitive_construction")], ["wooden wedge", "roof support"])

    def test_named_chapters_and_recipes_exist_in_the_game(self):
        nodes = (ROOT / "code/modules/research_tree/research_node.dm").read_text(encoding="utf-8", errors="replace")
        ids = set(re.findall(r'new /datum/research_node\("(\w+)"', nodes))
        chapters = set(progress.ORDER) | {row[1] for row in progress.GOODS} | {chapter for _, needs in progress.BUILDINGS for chapter in needs}
        self.assertEqual(chapters - ids, set())
        recipes = {}
        for line in (ROOT / "config/crafting/material_recipes_global.txt").read_text(encoding="utf-8", errors="replace").splitlines():
            if line.startswith("RECIPE:"):
                fields = [field.strip() for field in line[7:].split(",")]
                recipes[(fields[1], fields[0].rstrip("/"))] = (fields[2], float(fields[3]))
        stacks = {stack: source for source, (stack, _) in progress.MATERIALS.items()}
        wanted = [(recipe, stack, count, chapter) for _, chapter, recipe, stack, count, _ in progress.GOODS]
        wanted += [(part[2], part[3], part[4], "basic_tools") for parts in progress.PARTS.values() for part in parts if part[2]]
        wanted += [("research bench", progress.PLANK, 8, "basic_tools"), ("book", progress.PLANK, 4, None)]
        for recipe, stack, count, chapter in wanted:
            with self.subTest(recipe=recipe):
                path, amount = recipes[(recipe, stacks[stack])]
                self.assertEqual(amount, count)
                if chapter:
                    self.assertIn(f'"{path}" = "{chapter}"', nodes)


class StudyTests(unittest.TestCase):
    def test_a_settler_without_a_bench_cuts_planks_for_one(self):
        logs = item("wood logs", "/obj/item/stack/material/wood", 4)
        sit = situation(look(me(right=AXE, left=logs), [FIRE]))
        self.assertEqual(progress.study(sit), [{"do": "drop", "material": "wood log"}])
        ground = dict(logs, item=True, dx=0, dy=0)
        self.assertEqual(progress.study(situation(look(me(right=AXE), [FIRE, ground]))), [{"do": "cut_logs", "target": logs["ref"]}])
        boards = item("woodplank planks", "/obj/item/stack/material/wood/soft", 8)
        self.assertEqual(progress.study(situation(look(me(left=boards), [FIRE]))), [{"do": "craft", "recipe": "research bench", "material": "plank"}])

    def test_the_bench_is_opened_given_a_book_and_a_subject(self):
        box = {}
        self.assertEqual(progress.study(situation(look(me(), [BENCH]), box)), [{"do": "click", "target": BENCH["ref"]}])
        self.assertEqual(box["study"]["bench"], [51, 50, 1])
        boards = item("woodplank planks", "/obj/item/stack/material/wood/soft", 4)
        empty = {"book": None, "subject": None}
        self.assertEqual(progress.study(situation(look(me(left=boards), [BENCH], empty), box)),
                         [{"do": "craft", "recipe": "book", "material": "plank"}])
        dropped = dict(BOOK, item=True, dx=0, dy=0)
        self.assertEqual(progress.study(situation(look(me(left=boards), [BENCH, dropped], empty), box)), [{"do": "pick_up", "target": BOOK["ref"]}])
        self.assertEqual(progress.study(situation(look(me(right=BOOK), [BENCH], empty), box)), [{"do": "click", "target": BENCH["ref"]}])
        laid = {"book": "book", "subject": None}
        self.assertEqual(progress.study(situation(look(me(), [BENCH], laid), box)), [{"do": "screen", "screen": 1, "act": "assign", "value": "basic_tools"}])

    def test_trials_then_a_look_at_what_stands_near_then_a_prototype(self):
        box = {}
        press = lambda act: [{"do": "screen", "screen": 1, "act": act, "value": "1"}]  # noqa: E731
        self.assertEqual(progress.study(situation(look(me(), [BENCH], study_row()), box)), press("run_experiment"))
        self.assertEqual(progress.study(situation(look(me(), [BENCH], study_row(points=50, trials_left=0, inspect="wooden spade")), box)), press("inspect_structure"))
        done = study_row(points=50, trials_left=0)
        tree = {"ref": "[0xtree]", "name": "tree", "type": "/obj/structure/wild/tree", "branches": 0, "dx": 3, "dy": 0}
        self.assertEqual(progress.study(situation(look(me(right=AXE), [BENCH, tree], done), box)), [{"do": "chop", "target": tree["ref"]}])
        logs = item("wood logs", "/obj/item/stack/material/wood", 3)
        self.assertEqual(progress.study(situation(look(me(left=logs), [BENCH], done), box)), press("take_book"))
        both = me(left=logs, right=AXE)
        both["active_hand"] = "left"  # the wood stays in hand while the axe goes
        self.assertEqual(progress.study(situation(look(both, [BENCH], done), {})), [{"do": "swap_hand"}, {"do": "drop"}] + press("take_book"))
        self.assertEqual(box["study"]["proof"]["name"], "crude wooden handle")

    def test_the_prototype_is_made_with_the_draft_in_hand_and_laid_by_the_bench(self):
        logs = item("wood logs", "/obj/item/stack/material/wood", 3)
        box = {"study": {"proof": {"name": "crude wooden handle", "stack": "wood log", "count": 1, "kind": "/obj/item/handle", "subject": "basic_tools"}, "row": study_row(points=50, trials_left=0)}}
        self.assertEqual(progress.study(situation(look(me(left=logs, right=BOOK), [BENCH]), box)),
                         [{"do": "craft", "recipe": "crude wooden handle", "material": "wood log"}])
        handle = item("crude wooden handle", "/obj/item/handle")
        self.assertEqual(progress.study(situation(look(me(left=logs, right=BOOK, items=[handle]), [BENCH]), box)),
                         [{"do": "drop", "material": "crude wooden handle"}])
        ground = dict(handle, item=True, dx=0, dy=0)
        self.assertEqual(progress.study(situation(look(me(left=logs, right=BOOK), [BENCH, ground]), box)), [{"do": "click", "target": BENCH["ref"]}])
        self.assertNotIn("proof", box["study"])

    def test_a_kind_already_inspected_is_not_made_again_and_a_dead_end_is_set_aside(self):
        logs = item("wood logs", "/obj/item/stack/material/wood", 3)
        box = {}
        row = study_row(points=90, trials_left=0, inspected=["/obj/item/handle"])
        progress.study(situation(look(me(left=logs), [BENCH], row), box))
        self.assertEqual(box["study"]["proof"]["name"], "fire drill")
        row = study_row(points=90, trials_left=0, inspected=["/obj/item/handle", "/obj/item/drill"])
        box["study"]["tried"] = {"basic_tools": ["crude wooden handle"]}
        progress.study(situation(look(me(left=logs), [BENCH], row), box))
        self.assertEqual(box["study"]["proof"]["name"], "fire drill")  # another prototype of what she made least
        box["study"]["tried"] = {"basic_tools": ["fire drill"] * progress.PROOF_LIMIT}
        self.assertEqual(progress.study(situation(look(me(left=logs), [BENCH], row), box)),
                         [{"do": "screen", "screen": 1, "act": "assign", "value": "primitive_construction"}])
        self.assertEqual(box["study"]["set_aside"], ["basic_tools"])

    def test_she_walks_back_to_her_bench_and_forgets_one_from_far_away(self):
        row = study_row(points=20)
        box = {"study": {"bench": [80, 50, 1], "row": row}}
        self.assertEqual(progress.study(situation(look(me()), box)), [{"do": "travel", "x": 80, "y": 50}])
        box = {"study": {"bench": [450, 50, 1], "row": row}}
        boards = item("woodplank planks", "/obj/item/stack/material/wood/soft", 8)
        self.assertEqual(progress.study(situation(look(me(left=boards)), box)), [{"do": "craft", "recipe": "research bench", "material": "plank"}])

    def test_nobody_studies_where_knowledge_is_not_in_books(self):
        for research in ({"book_mode": 0}, {"book_mode": 1, "exempt": 1, "open": ["basic_tools"]}, {}):
            with self.subTest(research=research):
                self.assertIsNone(progress.step(situation(look(me(research=research), [BENCH]))))
        self.assertIsNone(progress.step(situation(look(me(opened=()), [BENCH]))))
        self.assertIsNone(progress.study(situation(look(me(), [BENCH]), tree=False)))


class GoodsTests(unittest.TestCase):
    def test_a_chapter_is_put_to_use(self):
        logs = item("wood logs", "/obj/item/stack/material/wood", 3)
        box = {}
        self.assertIsNone(progress.goods(situation(look(me(left=logs)), box)))
        actor = me(left=logs, known=["basic_tools"])
        self.assertEqual(progress.goods(situation(look(actor), box)), [{"do": "craft", "recipe": "wooden spade", "material": "wood log"}])
        spade = item("wooden spade", "/obj/item/weapon/material/shovel/spade/wood")
        self.assertIsNone(progress.goods(situation(look(me(items=[spade], known=["basic_tools"])), box)))
        self.assertTrue(box["goods"]["spade"]["done"])

    def test_a_cart_waits_for_its_wheels_and_a_raft_for_rope(self):
        logs = item("wood logs", "/obj/item/stack/material/wood", 10)
        box = {"goods": {name: {"tries": 0, "done": True} for name, *_ in progress.GOODS if name not in ("raft", "wooden cart")}}
        lay = lambda name, dx, ref: {"ref": ref, "name": name, "type": "/obj/item/part", "item": True, "dx": dx, "dy": 0}  # noqa: E731
        stones = item("stone block", "/obj/item/stack/material/stone", 8)
        self.assertEqual(progress.goods(situation(look(me(left=stones, known=["carts"])), box)),
                         [{"do": "craft", "recipe": "chisel", "material": "stone block"}])  # a wheel is cut with one
        chisel, wheels = lay("chisel", 0, "[0xc]"), [lay("wooden wheel", 1, "[0xw1]"), lay("wooden wheel", 0, "[0xw2]")]
        self.assertEqual(progress.goods(situation(look(me(left=logs, known=["carts"]), [chisel]), box)),
                         [{"do": "craft", "recipe": "wooden wheel", "material": "wood log"}])
        boards = item("woodplank planks", "/obj/item/stack/material/woodplank", 40)
        self.assertEqual(progress.goods(situation(look(me(left=boards, known=["carts"]), [chisel] + wheels), box)),
                         [{"do": "craft", "recipe": "wooden cart", "material": "plank"}])
        far = [chisel, lay("wooden wheel", 4, "[0xw1]")]
        self.assertEqual(progress.goods(situation(look(me(left=boards, known=["carts"]), far), box)), [{"do": "go", "target": "[0xw1]"}])
        rope = item("rope", "/obj/item/stack/material/rope", 2)
        self.assertEqual(progress.goods(situation(look(me(left=logs, right=rope, known=["carts"])), box)),
                         [{"do": "craft", "recipe": "raft", "material": "wood log"}])

    def test_a_better_building_is_planned_once_its_chapters_are_known(self):
        box = {"project": None}
        known = ["primitive_construction", "basic_furniture"]
        self.assertEqual(progress.building(situation(look(me(known=known)), box)), [{"do": "blueprint", "name": "hut"}])
        self.assertIsNone(progress.building(situation(look(me(known=known)), box)))
        self.assertEqual(progress.building(situation(look(me(known=known + ["stone_masonry"])), box)), [{"do": "blueprint", "name": "house"}])

    def test_a_building_waits_for_the_skill_its_walls_need(self):
        unskilled = me(right=AXE, known=["primitive_construction", "basic_furniture"], log_wall_skill={"need": 110, "have": 108, "ok": 0})
        self.assertIsNone(progress.building(situation(look(unskilled), {})))
        planned = {"project": blueprints.start("hut", look(me()))}
        self.assertEqual(routines.Routines().choose(situation(look(unskilled, [FIRE, BENCH]), planned)).name, "work: get on")

    def test_a_roof_waits_for_a_stack_large_enough(self):
        project = blueprints.start("hut", look(me()))
        roof = next(piece for piece in blueprints.pieces(project) if piece["role"] == "roof")
        leaves = lambda count: {"left_hand": {"name": "leaf bundle"}, "items": [{"name": "leaf bundle", "amount": count}]}  # noqa: E731
        self.assertIsNone(blueprints.recipe_for(roof, project, leaves(1))[0])
        self.assertEqual(blueprints.recipe_for(roof, project, leaves(2))[0], "thatch roofing")

    def test_open_ground_is_looked_for_before_a_building_is_planned(self):
        box, known = {"project": None}, ["primitive_construction", "basic_furniture"]
        forest = [{"ref": f"[0xt{dx}{dy}]", "name": "tree", "type": "/obj/structure/wild/tree", "dx": dx, "dy": dy} for dx in range(-4, 5) for dy in range(-4, 5)]
        for _ in range(progress.SITE_LOOKS):
            self.assertEqual(progress.building(situation(look(me(known=known), forest), box))[0]["do"], "explore")
        self.assertIsNone(progress.building(situation(look(me(known=known), forest), box)))  # back to the book
        self.assertEqual(progress.building(situation(look(me(known=known)), box)), [{"do": "blueprint", "name": "hut"}])

    def test_a_building_goes_on_dry_ground_and_its_roof_is_laid_from_beside_the_support(self):
        near = look(me(), [])
        ground = lambda level: {"ground": [[level(dx, dy) for dx in range(-4, 5)] for dy in range(-4, 5)]}  # noqa: E731
        near["here"] = ground(lambda dx, dy: None if dx < 2 else 0)
        self.assertIsNone(blueprints.choose_site("hut", near))  # three dry columns are too narrow
        near["here"] = ground(lambda dx, dy: 3 * dx)
        self.assertIsNone(blueprints.choose_site("hut", near))  # whoever comes from above would walk onto the roof
        near["here"] = ground(lambda dx, dy: None if dx < 1 else 5)
        self.assertEqual(blueprints.choose_site("hut", near)[0], 51)
        project = blueprints.start("hut", near)
        self.assertIsNotNone(project)
        pieces = blueprints.pieces(project)
        support = next(piece for piece in pieces if piece["role"] == "roof support")
        for roof in (piece for piece in pieces if piece["role"] == "roof"):
            stand = blueprints.stand_tile(roof, project, [support])
            self.assertNotEqual(stand[:2], (support["x"], support["y"]))

    def test_her_place_is_kept_over_a_restart(self):
        with tempfile.TemporaryDirectory() as folder:
            kept = memory.CharacterMemory.load("Ada", folder)
            progress.study(situation(look(me(), [BENCH], study_row()), kept.data))
            progress.goods(situation(look(me(left=item("wood logs", "/obj/item/stack/material/wood", 10)), []), kept.data))
            progress.building(situation(look(me(known=["primitive_construction", "basic_furniture"])), kept.data))
            kept.dirty = True
            kept.save()
            again = memory.CharacterMemory.load("Ada", folder)
            for part in ("study", "goods", "buildings"):
                self.assertTrue(kept.data[part])
                self.assertEqual(again.data[part], kept.data[part])


class RoutineTests(unittest.TestCase):
    def test_a_need_that_goes_first_leaves_the_work_untried(self):
        known, box = ["basic_tools", "primitive_construction", "basic_furniture"], {}
        box["goods"] = {name: {"tries": 0, "done": True} for name, *_ in progress.GOODS}
        before = dict(box["goods"])
        busy = look(me(right=AXE, known=known), [FIRE, BENCH])
        busy["here"] = {"on_roof": 1}
        self.assertEqual(routines.Routines().choose(situation(busy, box)).name, "climb down")
        self.assertEqual((box.get("buildings"), box["goods"]), (None, before))
        self.assertEqual(routines.Routines().choose(situation(look(me(right=AXE, known=known), [FIRE, BENCH]), box)).plan, [{"do": "blueprint", "name": "hut"}])
        self.assertEqual(box["buildings"]["begun"], ["hut"])

    def test_someone_stranded_on_a_roof_climbs_down(self):
        up = look(me(right=AXE), [FIRE, BENCH])
        up["here"] = {"on_roof": 1}
        choice = routines.Routines().choose(situation(up))
        self.assertEqual((choice.name, choice.plan), ("climb down", [{"do": "verb", "name": "Climb Down"}]))

    def test_a_camp_with_its_tools_gets_on_by_itself(self):
        scheduler = routines.Routines()
        choice = scheduler.choose(situation(look(me(right=AXE), [FIRE, BENCH])))
        self.assertEqual((choice.name, choice.plan), ("work: get on", [{"do": "swap_hand"}, {"do": "click", "target": 2}]))

    def test_one_campfire_is_enough_for_a_camp(self):
        logs = item("wood logs", "/obj/item/stack/material/wood", 4)
        away = {"home": {"x": 70, "y": 50, "z": 1}, "study": {"bench": [71, 50, 1], "row": study_row()}}
        self.assertEqual(routines.Routines().choose(situation(look(me(right=AXE, left=logs)), away)).plan, [{"do": "travel", "x": 71, "y": 50}])
        far = {"home": {"x": 200, "y": 50, "z": 1}}
        self.assertEqual(routines.Routines().choose(situation(look(me(right=AXE, left=logs)), far)).plan[0]["recipe"], "campfire")

    def test_the_director_may_order_it(self):
        self.assertEqual(scripts.name_of("research"), "progress")
        self.assertEqual(scripts.from_text("Study the next chapter at the bench"), "progress")

    def test_flint_is_knapped_until_stone_arms_is_learned(self):
        actor = me(left=item("flint", "/obj/item/weapon/flint", ref="[0xf1]"), right=item("flint", "/obj/item/weapon/flint", ref="[0xf2]"),
                   recipe_gates={"sharpen_flint": 0})
        self.assertEqual(scripts.flint(situation(look(actor))), [{"do": "knap", "target": 0}])
        self.assertEqual(autopilot.expand_skill({"skill": "knap", "target": ME}, actor), ([{"do": "click", "target": "[0xf1]", "choose": "Sharp flake"}], ""))
        one = me(left=item("flint", "/obj/item/weapon/flint", ref="[0xf1]"))
        self.assertIn("two raw flints", autopilot.expand_skill({"skill": "knap", "target": ME}, one)[1])


if __name__ == "__main__":
    unittest.main()
