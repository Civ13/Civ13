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

    def test_plank_trip_uses_normal_waits_and_only_collects_its_own_yield(self):
        source = read("code/modules/agent_control/inactive_faction_wood.dm")
        waits = read("code/_helpers/mobs.dm").split("/proc/do_after(", 1)[1]
        agents = read("code/modules/agent_control/agent_characters.dm")
        self.assertIn("agent_handover_in_progress(user)", waits)
        self.assertIn("handover.handover_current(generation, TRUE)", waits)
        self.assertIn("faction_work_handover(user)", agents)
        self.assertIn("force ? plan.allow_commit() : plan.still_authorized()", source)
        self.assertIn("job.verify_custody(generation)", source)
        self.assertIn("tree.attackby(axe, H)", source)
        self.assertIn("mill.cut_primitive_log(log, H, TRUE)", source)
        self.assertIn("clean_yield_tile(mill, /obj/item/stack/material/woodplank)", source)
        self.assertIn("clean_yield_tile(tree, /obj/item/stack/material/wood)", source)
        self.assertIn("mill.flint_blade_uses == blade_uses", source)
        self.assertIn("mill.inactive_blade_owner == job.owner", source)
        self.assertNotIn("new /obj/item/stack/material", source)
