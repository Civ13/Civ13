"""Parts cabinet, crafting from nearby containers and the autopilot's fetch step (offline source checks)."""
import json
from pathlib import Path
import sys
import unittest

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools/agent-control"))
import fetch  # noqa: E402
import autopilot  # noqa: E402

STORAGE = (ROOT / "code/game/objects/items/stacks/craft_storage.dm").read_text()
NEEDS = (ROOT / "code/game/objects/items/stacks/craft_needs.dm").read_text()
WINDOW = (ROOT / "code/game/objects/items/stacks/crafting_window.dm").read_text()
BENCH = (ROOT / "code/game/objects/structures/blacksmithing/component_workbench.dm").read_text()
CABINET = (ROOT / "code/modules/storage_window/parts_cabinet.dm").read_text()
AGENT = (ROOT / "code/modules/agent_control/agent_storage_fetch.dm").read_text()
CHARACTERS = (ROOT / "code/modules/agent_control/agent_characters.dm").read_text()
DME = (ROOT / "civ13.dme").read_text()


def body(text, head):
    return text.split(head, 1)[1].split("\n/", 1)[0]


class ContainerReach(unittest.TestCase):
    def test_files_are_compiled(self):
        for path in ("code\\game\\objects\\items\\stacks\\craft_storage.dm", "code\\modules\\storage_window\\parts_cabinet.dm",
                     "code\\modules\\agent_control\\agent_storage_fetch.dm"):
            self.assertIn(f'#include "{path}"', DME)

    def test_reach_follows_the_storage_window_rules(self):
        holders = body(STORAGE, "/proc/craft_storage_holders(")
        self.assertIn("storage_window_carried_holders(H)", holders)
        self.assertIn("storage_window_structure_holder(A)", holders)  # open crates/closets, chests, racks, cabinets
        self.assertIn("storage_window_access(H, S)", holders)          # locks and lids
        self.assertNotIn("worn_storage_group", holders)                # never someone else's bags
        self.assertIn("near.Adjacent(H)", holders)                     # a bench's surroundings only while at it

    def test_only_known_unhidden_things_count(self):
        usable = body(STORAGE, "/proc/craft_storage_item_usable(")
        for check in ("I.hidden_from_wards()", "I.extraction_surface_source", "I.magic_repo_id", "storage_item_seen(I, H)",
                      "craft_storage_carried(H, S)", "/obj/structure/storage_container/parts_cabinet"):
            self.assertIn(check, usable)
        items = body(STORAGE, "/proc/craft_storage_items(")
        self.assertIn("++visited > limit", items)  # bounded scan

    def test_hand_crafting_uses_stored_tools_inputs_and_handles(self):
        candidates = body(NEEDS, "/proc/craft_need_candidates(")
        self.assertIn("found |= craft_storage_items(H)", candidates)
        self.assertIn("craft_storage_holder_of(H, I)", body(NEEDS, "/proc/craft_need_reachable("))
        pay = body(NEEDS, "/proc/craft_needs_pay(")
        self.assertIn("craft_storage_use_stack(S, line[\"amount\"])", pay)
        self.assertIn("craft_storage_spend(H, I)", pay)
        self.assertIn("craft_storage_items(H)", body(NEEDS, "/proc/crafting_handle_find("))
        self.assertIn("craft_storage_take_out(handle, get_turf(H))", body(NEEDS, "/proc/crafting_handle_release("))
        stack = (ROOT / "code/game/objects/items/stacks/stack.dm").read_text()
        self.assertIn("crafting_handle_release(H, crafting_handle)", stack)
        binding = (ROOT / "code/game/objects/structures/blacksmithing/tool_heads.dm").read_text()
        self.assertIn("craft_storage_items(user)", body(binding, "/proc/find_tool_binding("))

    def test_the_list_looks_within_reach_once_and_payment_looks_again(self):
        # Every row used to scan the containers around the player again.
        for text, proc, field in (
                (STORAGE, "/proc/craft_storage_holders(", "holders"),
                (STORAGE, "/proc/craft_storage_items(", "items"),
                (NEEDS, "/proc/craft_need_candidates(", "candidates")):
            self.assertIn("return kept." + field, body(text, proc))
        snapshot = body(WINDOW, "/datum/crafting_window/proc/take_snapshot(")
        self.assertLess(snapshot.index("craft_reach_begin(viewer)"), snapshot.index("build_data()"))
        self.assertLess(snapshot.index("build_data()"), snapshot.index("craft_reach_end()"))
        self.assertIn("taken_at == world.time", body(STORAGE, "/proc/craft_reach_for("))
        pay = body(NEEDS, "/proc/craft_needs_pay(")
        self.assertLess(pay.index("craft_reach_end()"), pay.index("craft_need_lines("))

    def test_a_tall_building_does_not_slow_the_window(self):
        # Its floors and walls are skipped before the slower check of who can reach what.
        holders = body(STORAGE, "/proc/craft_storage_holders(")
        self.assertLess(holders.index("istype(A, /obj/structure/loft)"), holders.index("storey_out_of_reach(A, H)"))
        processing = (ROOT / "code/game/objects/items/stacks/crafting_window_processing.dm").read_text()
        around = body(processing, "/mob/living/human/proc/crafting_tools_around(")
        self.assertIn("return kept.tools", around)
        self.assertIn("!istype(O, /obj/structure/loft) && !storey_out_of_reach(src, O)", around)
        match = body(processing, "/mob/living/human/proc/crafting_tool_match(")
        self.assertIn("crafting_tools_around()", match)
        self.assertIn("O == worked", match)
        near = body(WINDOW, "/mob/living/human/proc/crafting_stacks_within_reach(")
        self.assertIn("storey_of(loose) != storey", near)

    def test_window_lists_stored_stacks_and_takes_them_out_before_crafting(self):
        self.assertIn("craft_storage_items(src)", body(WINDOW, "/mob/living/human/proc/crafting_stacks_within_reach("))
        take = body(WINDOW, "/obj/item/stack/proc/crafting_window_take_out(")
        self.assertIn("craft_storage_take_to_hand(H, src)", take)
        make = WINDOW.split('if (href_list["make"])', 1)[1]
        self.assertLess(make.index("S.crafting_window_take_out(H)"), make.index("S.produce_recipe("))
        # produce_recipe never sees a stack that is still inside a container.
        stack = (ROOT / "code/game/objects/items/stacks/stack.dm").read_text()
        self.assertNotIn("craft_storage", body(stack, "/obj/item/stack/proc/crafting_stack_accessible("))

    def test_spent_things_leave_their_container_cleanly(self):
        spend = body(STORAGE, "/proc/craft_storage_spend(")
        self.assertLess(spend.index("craft_storage_take_out(I, get_turf(H))"), spend.index("qdel(I)"))
        self.assertIn("remove_from_storage(I, where)", body(STORAGE, "/proc/craft_storage_take_out("))
        self.assertIn("transfer_held_item_to(I, S)", body(STORAGE, "/proc/craft_storage_put_back("))


class Benches(unittest.TestCase):
    def test_every_bench_offers_load_from_storage(self):
        action = body(BENCH, "/obj/structure/component_workbench/proc/bench_action(")
        self.assertIn("options = options.Copy()", action)
        self.assertIn("craft_storage_holders(H, src)", action)
        self.assertIn('load_from_storage(H)', action)
        self.assertIn("return null", action)  # bench menus never see the option

    def test_loading_goes_through_each_benchs_own_insert(self):
        load = body(BENCH, "/obj/structure/component_workbench/proc/load_from_storage(")
        self.assertIn("craft_storage_items(H, src)", load)
        self.assertLess(load.index("craft_storage_take_to_hand(H, I)"), load.index("insert(I, H)"))
        self.assertIn("craft_storage_put_back(H, I, holder)", load)  # refused things go back
        self.assertIn("do_after(H, 10, src)", load)
        self.assertIn("++tries > 32", load)


class PartsCabinet(unittest.TestCase):
    def test_cabinet_is_a_storage_container_for_parts(self):
        self.assertIn("/obj/structure/storage_container/parts_cabinet\n", CABINET)
        takes = body(CABINET, "/proc/parts_cabinet_takes(")
        for part in ("/obj/item/machine_part", "/obj/item/weapon/material/part", "/obj/item/weapon/material/handle",
                     "/obj/item/stack/wooden_dowels", "/obj/item/stack/arrowhead", "is_tool_binding(I)"):
            self.assertIn(part, takes)
        self.assertIn("parts_cabinet_takes(W)", body(CABINET, "/obj/structure/storage_container/parts_cabinet/internal_storage_accepts("))

    def test_dispenser_hands_out_one_part(self):
        hand = body(CABINET, "/obj/structure/storage_container/parts_cabinet/attack_hand(")
        self.assertIn("storage_access_allowed(user)", hand)
        self.assertIn("pick_option(", hand)
        self.assertIn("return ..()", hand)  # agents and classic clients keep the storage window/strip
        dispense = body(CABINET, "/obj/structure/storage_container/parts_cabinet/proc/dispense(")
        self.assertIn("do_after(H, 5, src)", dispense)
        self.assertIn("craft_storage_take_to_hand(H, I)", dispense)

    def test_made_by_joinery_by_hand_or_at_the_joiners_bench(self):
        spec = json.loads((ROOT / "config/crafting/furniture_joinery.json").read_text())["joinery: parts cabinet"]
        self.assertEqual(spec["result_type"], "/obj/structure/storage_container/parts_cabinet")
        self.assertEqual(spec["component_type"], "/obj/item/stack/wooden_dowels")
        recipes = (ROOT / "config/crafting/material_recipes_global.txt").read_text()
        self.assertIn("RECIPE: /material/wood/soft/,joinery: parts cabinet,/obj/structure/storage_container/parts_cabinet,8,", recipes)
        research = (ROOT / "code/modules/research_tree/research_node.dm").read_text()
        self.assertIn('"/obj/structure/storage_container/parts_cabinet" = "basic_furniture"', research)

    def test_sprite_states_exist(self):
        from PIL import Image
        with Image.open(ROOT / "icons/obj/parts_cabinet.dmi") as sheet:
            meta = sheet.info["Description"]
        for state in ("parts_cabinet", "parts_cabinet_full"):
            self.assertIn(f'state = "{state}"', meta)
        required = json.loads((ROOT / "tests/sprites/required-types.json").read_text())
        self.assertIn("/obj/structure/storage_container/parts_cabinet", required)


class AgentFetch(unittest.TestCase):
    def test_observation_lists_known_contents_of_structures(self):
        self.assertIn("agent_known_contents(M, kept_in)", CHARACTERS)
        self.assertIn("craft_storage_item_usable(H, I, S)", body(AGENT, "/proc/agent_known_contents("))
        self.assertIn("agent_take_from_structure_storage", CHARACTERS)
        self.assertEqual(CHARACTERS.count("M.ClickOn(target, params)"), 1)

    ROWS = {
        "chest": {"ref": "chest", "name": "parts cabinet", "dx": 4, "dy": 0,
                  "contents": [{"ref": "gear1", "name": "brass gear set"}, {"ref": "planks", "name": "wood planks", "amount": 20}]},
        "bench": {"ref": "bench", "name": "joiner's bench", "dx": 1, "dy": 0},
    }

    @staticmethod
    def _free(active, other):
        return [{"do": "equip"}]

    def test_fetch_walks_takes_and_carries_to_the_bench(self):
        me = {"left_hand": None, "right_hand": None, "active_hand": "right", "intent": "help"}
        steps, error = fetch.plan({"item": "gear set", "to": "bench"}, me, self.ROWS, self._free)
        self.assertEqual(error, "")
        self.assertEqual(steps, [{"do": "go", "target": "chest"}, {"do": "click", "target": "gear1"},
                                 {"do": "go", "target": "bench"}, {"do": "click", "target": "bench"}])

    def test_fetch_frees_the_active_hand_and_reports_missing_items(self):
        me = {"left_hand": {"name": "hammer"}, "right_hand": {"name": "chisel"}, "active_hand": "left", "intent": "harm"}
        steps, _ = fetch.plan({"item": "wood plank"}, me, self.ROWS, self._free)
        self.assertEqual(steps, [{"do": "go", "target": "chest"}, {"do": "equip"}, {"do": "intent", "intent": "help"},
                                 {"do": "click", "target": "planks"}])
        steps, error = fetch.plan({"item": "spring"}, me, self.ROWS, self._free)
        self.assertEqual(steps, [])
        self.assertIn("no container you know of holds spring", error)

    def test_craft_fetches_its_material_only_when_not_carried(self):
        me = {"left_hand": None, "right_hand": None, "active_hand": "right", "carried": ["wood planks (in bag)"]}
        self.assertEqual(fetch.before_craft({"material": "wood planks"}, me, self.ROWS, self._free), [])
        me["carried"] = []
        self.assertEqual(fetch.before_craft({"material": "wood planks"}, me, self.ROWS, self._free)[-1],
                         {"do": "click", "target": "planks"})

    def test_autopilot_parses_and_expands_fetch(self):
        refs = ["me", "chest", "gear1", "bench"]
        step = autopilot.parse_decision(json.dumps({"do": "fetch", "item": "gear set", "to": 3}), refs)
        self.assertEqual(step, {"do": "fetch", "item": "gear set", "to": "bench"})
        self.assertIsNone(autopilot.parse_decision(json.dumps({"do": "fetch"}), refs))
        me = {"left_hand": None, "right_hand": None, "active_hand": "right", "intent": "help"}
        steps, error = autopilot.expand_plan([step], me, self.ROWS)
        self.assertEqual(error, "")
        self.assertEqual(steps[-1], {"do": "click", "target": "bench"})


if __name__ == "__main__":
    unittest.main()
