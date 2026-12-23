"""Contracts for the work-board and exact-slot integration."""
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]


def read(path):
    return (ROOT / path).read_text(encoding="utf-8")


class FactionWorkOrderSource(unittest.TestCase):
    def test_player_and_worker_use_the_same_physical_delivery(self):
        board = read("code/game/objects/structures/noticeboard.dm")
        worker = read("code/modules/agent_control/inactive_faction_orders.dm")
        self.assertIn("work_orders_deliver(H, id, I)", board)
        self.assertIn("B.work_orders_read(H)", worker)
        self.assertIn('B.work_orders_deliver(H, selected["id"], I, payment)', worker)
        self.assertIn("agent_control.agent_walk_step", worker)
        self.assertIn("R.search_rock_flint", worker)

    def test_faction_and_money_admission_are_independent_of_company_stalls(self):
        source = read("code/game/objects/structures/faction_work_orders.dm")
        self.assertIn("H.civilization == work_order_faction", source)
        self.assertIn('map.faction_power(H, work_order_faction, "treasury")', source)
        self.assertIn("map.faction_strongbox(work_order_faction)", source)
        self.assertIn("I.loc != H || !H.item_is_in_hands(I)", source)
        self.assertNotIn("/obj/structure/supplier", source)
        self.assertNotIn("new/obj/item/stack/money", source)

    def test_worker_uses_exact_slot_dispatch_and_revocation(self):
        jobs = read("code/modules/agent_control/inactive_slot_jobs.dm")
        worker = read("code/modules/agent_control/inactive_faction_orders.dm")
        self.assertIn('action == "complete_work_orders" && world_key != "local" && !dispatch', jobs)
        dispatch = read("code/modules/agent_control/inactive_dispatch.dm")
        self.assertIn('command["grant"] != command["id"]', dispatch)
        self.assertIn('"complete_work_orders"', dispatch)
        self.assertIn("cancel_queue(reason)", jobs)
        self.assertIn("generation != queue_generation", worker)
        self.assertIn("gather_current(R, generation, origin)", worker)

    def test_hauling_orders_are_unpaid_and_counted_in_the_stockpile(self):
        source = read("code/game/objects/structures/faction_work_orders.dm")
        post = source.split("/obj/structure/noticeboard/proc/work_orders_post_haul(", 1)[1].split("\n/", 1)[0]
        self.assertIn("work_orders_haul_officer(H)", post)
        self.assertIn("O.unit_pay = 0", post)
        self.assertIn("map.can_manage_stockpiles(H, work_order_faction)", source)
        self.assertIn("stooper.body_motion_stoop(stoop_from)\n\t\t\t\thaul_from = stoop_from", read("code/game/objects/items.dm").replace("\r", ""))
        self.assertIn("faction_haul_set_down(W)", read("code/game/mob/inventory.dm"))
        self.assertIn("work_orders_drop_hauls(row", read("code/game/mob/groups/faction_stockpiles.dm"))
        haul = read("code/modules/agent_control/inactive_faction_haul.dm")
        self.assertIn("verify_custody(generation)", haul)
        self.assertIn("away_player_near(I.loc)", haul)

    def test_leader_rest_choice_stops_board_work(self):
        for path in ("inactive_slot_jobs.dm", "inactive_faction_orders.dm"):
            self.assertIn("map.faction_away_works(H.civilization)", read("code/modules/agent_control/" + path))

    def test_plank_trip_uses_normal_waits_and_only_collects_its_own_yield(self):
        source = read("code/modules/agent_control/inactive_faction_wood.dm")
        waits = read("code/_helpers/mobs.dm").split("/proc/do_after(", 1)[1]
        agents = read("code/modules/agent_control/agent_characters.dm")
        self.assertIn("agent_handover_in_progress(user)", waits)
        self.assertIn("handover.handover_current(generation, TRUE)", waits)
        self.assertIn("faction_work_handover(user)", agents)
        self.assertIn("force ? plan.allow_commit() : plan.still_authorized()", source)
        self.assertIn("job.verify_custody(generation)", source)
        self.assertIn("H.use_by_hand(tree, axe)", source)
        self.assertIn("mill.cut_primitive_log(log, H, TRUE)", source)
        self.assertIn("clean_yield_tile(mill, /obj/item/stack/material/woodplank)", source)
        self.assertIn("clean_yield_tile(tree, /obj/item/stack/material/wood)", source)
        self.assertIn("mill.flint_blade_uses == blade_uses", source)
        self.assertIn("mill.inactive_blade_owner == job.owner", source)
        self.assertNotIn("new /obj/item/stack/material", source)
