"""Offline source projection of the legacy browser program entry gate."""
import importlib.util
from pathlib import Path
import re
from types import SimpleNamespace
import unittest

ROOT = Path(__file__).resolve().parents[2]
DIRECTORY = ROOT / "code/modules/1713/computers"
PROGRAMS = (DIRECTORY / "programs.dm").read_text()
OS = (DIRECTORY / "os.dm").read_text()
COMPUTERS = (DIRECTORY / "computers.dm").read_text()
SPEC = importlib.util.spec_from_file_location(
    "legacy_session_adapter", ROOT / "tests/save_movement/source_adapter.py")
ADAPTER = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(ADAPTER)


class LegacyProgramAuthorityTests(unittest.TestCase):
    def test_only_public_topic_dispatches_with_bound_actor(self):
        self.assertEqual(re.findall(r"^/datum/program[^\n]*?/Topic\(", PROGRAMS, re.M),
                         ["/datum/program/Topic("])
        self.assertEqual(len(re.findall(r"^/datum/program/(?!proc/)\w+/program_action\(", PROGRAMS, re.M)), 12)
        topic = ADAPTER.extract(PROGRAMS, "/datum/program/Topic")
        self.assertLess(topic.index("var/mob/living/human/actor = usr"),
                        topic.index("if (!program_actor_ready(actor))"))
        self.assertLess(topic.index("if (!program_actor_ready(actor))"),
                        topic.index("return program_action(href_list, actor, origin.console_session_generation)"))

    def test_gate_requires_current_actor_installed_program_and_generation(self):
        actor, second, current = object(), object(), object()
        origin = SimpleNamespace(user=actor, active_console_program=current,
                                 programs=[current], console_session_generation=8,
                                 console_operator_ready=lambda user: user is actor)
        env = dict(usr=actor, user=actor, origin=origin, src=current,
                   isnull=lambda value: value is None, QDELETED=lambda value: False)
        check = ADAPTER.project(PROGRAMS, "/datum/program/proc/program_actor_ready",
                                "actor, generation=None", env)
        self.assertTrue(check(actor))
        self.assertTrue(check(actor, 8))
        self.assertFalse(check(actor, 7))
        self.assertFalse(check(second))
        for field, changed in (("user", second), ("active_console_program", object()),
                               ("programs", []), ("console_operator_ready", lambda _: False)):
            original = getattr(origin, field)
            setattr(origin, field, changed)
            self.assertFalse(check(actor, 8), field)
            setattr(origin, field, original)

    def test_physical_open_binds_operator_and_selecting_program_rotates_epoch(self):
        hand = ADAPTER.extract(COMPUTERS, "/obj/structure/computer/attack_hand")
        self.assertIn("interact(H)", hand)
        opening = ADAPTER.extract(OS, "/obj/structure/computer/interact")
        self.assertLess(opening.index("console_operator_ready(m)"), opening.index("SET_WEAK(user, m)"))
        self.assertLess(opening.index("console_session_generation++"), opening.index("do_html(user)"))
        select = ADAPTER.extract(OS, "/obj/structure/computer/Topic")
        self.assertLess(select.index("H != user"), select.index("active_console_program = loadedprogram"))
        self.assertLess(select.index("console_session_generation++"), select.index("loadedprogram.do_html(H)"))
        ready = ADAPTER.extract(OS, "/obj/structure/computer/proc/console_operator_ready")
        for term in ("!active", "H.stat", "H.restrained()", "H.can_use_hands()",
                     "H.z != z", "!within_reach(src, H)", "H.client?.mob == H",
                     "agent_character_for(H)", "!powerneeded || draw_cable_power()"):
            self.assertIn(term, ready)

    def test_delayed_draft_and_payment_handlers_recheck_session(self):
        for name, after in (
            ("monkeysoftmail", 'tmp_comp_vars["mail_subj"] = prompt_result'),
            ("deepnet", "order[4] = newprice*4"),
            ("nilestore", "order[4] = newprice*4"),
            ("cartrader", "var/basecolor = chosencolor"),
            ("bail", "M.use(U.bail_price/5)"),
            ("swiftfix", "M.use(100/5)"),
            ("warrants", "map.warrants += U.real_name"),
            ("junglebank", "map.marketplaceaccounts[user.name] += cost"),
        ):
            with self.subTest(program=name):
                handler = ADAPTER.extract(PROGRAMS, f"/datum/program/{name}/program_action")
                self.assertLess(handler.index("program_actor_ready(user, session_generation)"),
                                handler.index(after))

    def test_cartrader_uses_catalog_lookup_and_scaled_money_value(self):
        catalog = ADAPTER.extract(PROGRAMS, "/datum/program/cartrader/proc/car_prices")
        entries = re.findall(r'"([^"]+ \((\d+)\))" = (\d+)', catalog)
        self.assertEqual(len(entries), 8)
        for label, listed, mapped in entries:
            self.assertEqual(listed, mapped, label)
        handler = ADAPTER.extract(PROGRAMS, "/datum/program/cartrader/program_action")
        self.assertNotIn("splittext(", handler)
        self.assertNotIn("D.amount-=", handler)
        self.assertNotIn("D.amount*5", handler)
        for guard in (
            "var/list/catalog = car_prices()",
            "if (!(selection in catalog))",
            "var/c_cost = catalog[selection]",
            "var/cost_value = c_cost * 4",
            "QDELETED(D)",
            "is_counterfeit_money(D)",
            "D.value <= 0",
            "D.amount * D.value < cost_value",
            "!D.use(ceil(cost_value / D.value))",
        ):
            self.assertIn(guard, handler)

    def test_carspawn_whitelists_faction_vehicle_and_spawns_key_at_origin(self):
        handler = ADAPTER.extract(PROGRAMS, "/datum/program/carspawn/program_action")
        buy = handler.split('if (href_list["vehiclegiver"])', 1)[1]
        for guard in (
            "allowed_choice = dutch_choice",
            "allowed_choice = rus_choice",
            "allowed_choice = british_choice",
            "if (!(selection in allowed_choice))",
            "if (parts.len < 2)",
            "if (!isnum(cost) || cost <= 0)",
        ):
            self.assertIn(guard, buy)
        self.assertLess(buy.index("if (!(selection in allowed_choice))"), buy.index("get_area_turfs("))
        pool_else = buy.split("Your faction does not have any points pool", 1)[1].split("switch (selection)", 1)[0]
        self.assertIn("\n\t\t\t\treturn", pool_else)
        self.assertNotIn("/obj/item/weapon/key/dutch(src)", buy)
        self.assertNotIn("/obj/item/weapon/key/russian(src)", buy)
        self.assertNotIn("/obj/item/weapon/key/british(src)", buy)
        for faction_key in ("dutch", "russian", "british"):
            self.assertIn(f"new /obj/item/weapon/key/{faction_key}(origin.loc)", buy)

    def test_elektra_validates_assignment_stock_and_type_before_charging(self):
        handler = ADAPTER.extract(PROGRAMS, "/datum/program/elektra/program_action")
        buy = handler.split('if (findtext(href_list["elektra"], "B-") == 1)', 1)[1].split(
            'if (href_list["elektra"] == "2")', 1)[0]
        for guard in (
            "if (!map)",
            'var/selectedprec = copytext(href_list["elektra"], 3)',
            "var/list/assigned = map.assign_precursors[user.civilization]",
            "!islist(assigned) || !(selectedprec in assigned)",
            "var/list/chosenprec = map.precursor_stocks[selectedprec]",
            "!islist(chosenprec) || chosenprec.len < 2 || !isnum(chosenprec[1]) || chosenprec[1] <= 0 || !isnum(chosenprec[2]) || chosenprec[2] <= 0",
            "if (!forsale)",
            "!is_counterfeit_money(mstack)",
            "mstack.value > 0",
            "mstack.value * mstack.amount >= cost",
            "mstack.use(ceil(cost / mstack.value))",
        ):
            self.assertIn(guard, buy)
        self.assertNotIn("mstack.amount -=", buy)
        self.assertLess(buy.index("if (!forsale)"), buy.index("mstack.use(ceil(cost / mstack.value))"))

    def test_junglebank_gates_access_and_revalidates_stock_sales(self):
        handler = ADAPTER.extract(PROGRAMS, "/datum/program/junglebank/program_action")
        self.assertLess(
            handler.index('if (!map || (user.original_job_title != "Legitimate Business" && !(user.civilization in aotd_companies())))'),
            handler.index('if (href_list["bank"])'),
        )
        buy = handler.split('if (findtext(href_list["bank"], "b") == 1)', 1)[1].split(
            'if (findtext(href_list["bank"], "s") == 1)', 1)[0]
        for guard in (
            'var/tcode = copytext(href_list["bank"], 2)',
            "!islist(order)",
            "order.len < 7",
            'order[5] != "bank"',
            "order[6] != tcode",
            "map.globalmarketplace[tcode][7] != 1",
            "order[2] != null",
            "!isnum(order[4]) || order[4] <= 0",
        ):
            self.assertIn(guard, buy)
        sell = handler.split('if (findtext(href_list["bank"], "s") == 1)', 1)[1].split(
            'switch(href_list["bank"])', 1)[0]
        for guard in (
            'var/tcode = copytext(href_list["bank"], 2)',
            "!islist(order)",
            "order.len < 7",
            'order[5] != "bank"',
            "order[6] != tcode",
            "order[7] != 0",
            "order[2] != user",
            "!isnum(order[4]) || order[4] <= 0",
        ):
            self.assertLess(sell.index(guard), sell.index("WWinput("))
        self.assertIn("if (!program_actor_ready(user, session_generation) || !map)", sell)
        post = sell.split("if (!program_actor_ready(user, session_generation) || !map)", 1)[1]
        self.assertLess(post.index("cost = map.globalmarketplace[tcode][4]"),
                        post.index("map.marketplaceaccounts[user.name] += cost"))


if __name__ == "__main__":
    unittest.main()
