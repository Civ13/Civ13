"""Check the chemical dispenser's refill and loading branches, from source, not BYOND."""
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / 'code/modules/reagents/Chemistry-Machinery.dm'
DECL = '/obj/structure/chemical_dispenser/attackby('

# The pre-fix proc, frozen as a negative control.
OLD_BODY = '''
	if (beaker)
		if (B && B.reagents && B.reagents.reagent_list.len)
			to_chat(user, "You transfer the reagents to the dispenser.")
			B.reagents.clear_reagents()
			sanitize_reagents()
			return
		else
			return
	if (istype(B, /obj/item/weapon/reagent_containers/glass) || istype(B, /obj/item/weapon/reagent_containers/food))
		if (!accept_glass && istype(B,/obj/item/weapon/reagent_containers/food))
			to_chat(user, "<span class='notice'>You should only use beakers to manage chemicals.</span>")
		beaker =  B
'''


def attackby_body(source):
    start = source.index(DECL)
    end = source.find('\n/', start + 1)
    return source[start:end]


def problems(body):
    found = []
    transfer = body.find('You transfer the reagents')
    lid = body.find('if (!B.is_open_container())')
    if lid == -1 or lid > transfer or 'return' not in body[lid:transfer]:
        found.append('a sealed container is emptied into the dispenser (#4749)')
    clear = body.find('B.reagents.clear_reagents()')
    refill_end = body.find('return', clear)
    if 'GLOB.nanomanager.update_uis(src)' not in body[clear:refill_end]:
        found.append('open windows are not refreshed after a refill (#4750)')
    warn = body.find('You should only use beakers')
    load = body.find('beaker =  B')
    if 'return' not in body[warn:load]:
        found.append('a rejected food container is still loaded (#4748)')
    return found


class ChemDispenserRefillTest(unittest.TestCase):
    def test_dispenser_branches(self):
        self.assertEqual(problems(attackby_body(SOURCE.read_text(encoding='utf-8'))), [])

    def test_mixed_alcohol_refill_credits_each_entry_in_both_stock_paths(self):
        source = attackby_body(SOURCE.read_text(encoding='utf-8'))
        credit = source[source.index('for (var/datum/reagent/R'):source.index('B.reagents.clear_reagents()')]
        self.assertIn('refill_stock(R.id, R.volume)', credit)
        helper = SOURCE.read_text(encoding='utf-8').split('/proc/refill_stock(id, volume)', 1)[1].split(DECL, 1)[0]
        self.assertIn('stock[2] += volume', helper)
        self.assertIn('list(list(id, volume))', helper)
        self.assertNotIn('get_reagent_amount', credit)

    def test_negative_control_old_proc_fails_all_three(self):
        self.assertEqual(len(problems(OLD_BODY)), 3)


class AlcoholDistilleryTest(unittest.TestCase):
    def setUp(self):
        self.source = SOURCE.read_text(encoding='utf-8').split('/obj/structure/distillery/proc/process_machine()', 1)[1]

    def test_rechecks_current_collector_after_timed_wait(self):
        self.assertIn('spawn(150)\n\t\tfinish_distilling()', self.source)
        guard = self.source.index('if (QDELETED(collector) || collector.loc != src || !collector.reagents)')
        self.assertIn('active = FALSE\n\tupdate_icon()', self.source[:guard])
        self.assertIn('return FALSE', self.source[guard:self.source.index('var/ethanol_sum')])

    def test_complete_exact_entry_yield_must_fit_before_consumption(self):
        body = self.source.split('/obj/structure/distillery/proc/finish_distilling()', 1)[1]
        self.assertIn('ethanol_sum += r.volume * (1 - r.strength / 100)', body)
        self.assertNotIn('get_reagent_amount', body)
        guard = body.index('if (ethanol_sum > collector.reagents.get_free_space())')
        add = body.index('!collector.reagents.add_reagent("ethanol", ethanol_sum)')
        clear = body.index('reagents.clear_reagents()')
        self.assertLess(guard, add)
        self.assertLess(add, clear)
        self.assertIn('return FALSE', body[guard:add])
        self.assertIn('return FALSE', body[add:clear])


class ChemMasterTopicGuardsTest(unittest.TestCase):
    def setUp(self):
        self.topic = SOURCE.read_text(encoding='utf-8').split('/obj/structure/chem_master/Topic(href, href_list)', 1)[1].split('\n/obj/structure/chem_master/', 1)[0]

    def test_custom_amounts_check_isnum_before_clamp(self):
        for key in ('addcustom', 'removecustom'):
            branch = self.topic.split(f'else if (href_list["{key}"])', 1)[1].split('\n\t\telse if ', 1)[0]
            guard = branch.index('if (QDELETED(src) || !isnum(amount))\n\t\t\t\treturn')
            self.assertLess(guard, branch.index('useramount = Clamp(amount, FALSE, 200)'))

    def test_createbottle_guards_volume_and_revalidates_after_input(self):
        branch = self.topic.split('else if (href_list["createbottle"])', 1)[1].split('\n\t\telse if ', 1)[0]
        pre_guard = branch.index('if (!reagents || reagents.total_volume < 1)\n\t\t\t\treturn')
        self.assertLess(pre_guard, branch.index('if (!condi)'))
        prompt = branch.index('player_input(')
        post_guard = branch.index('if (QDELETED(src) || !beaker || !reagents || reagents.total_volume < 1 || CanUseTopic(usr, default_state) != STATUS_INTERACTIVE)\n\t\t\t\t\treturn')
        self.assertLess(prompt, post_guard)
        self.assertLess(post_guard, branch.index('new/obj/item/weapon/reagent_containers/glass/bottle('))


class ReagentIdFixesTest(unittest.TestCase):
    def test_fixed_dispenser_and_container_ids_exist(self):
        import re
        ids = set()
        for path in (ROOT / 'code/modules/reagents/Chemistry-Reagents').rglob('*.dm'):
            for match in re.finditer(r'(?m)^\s+id\s*=\s*"([^"]+)"', path.read_text(encoding='utf-8', errors='ignore')):
                ids.add(match.group(1))
        mach = SOURCE.read_text(encoding='utf-8')
        for cls in ('/obj/structure/chemical_dispenser/drugs', '/obj/structure/chemical_dispenser/debug'):
            block = mach.split(cls, 1)[1].split('\n/', 1)[0]
            listed = re.findall(r'"([^"]+)"', block.split('var/list/elements = list(', 1)[1].split(')', 1)[0])
            self.assertEqual([x for x in listed if x not in ids], [], cls)
            self.assertEqual(len(listed), len(set(listed)), cls)
        checks = {
            'code/modules/reagents/reagent_containers/glass.dm': ('reagents.add_reagent("tequilla",250)', 'add_reagent("tequila"'),
            'code/modules/reagents/reagent_containers/food/snacks.dm': ('reagents.add_reagent("methamphetamine", 1)', 'add_reagent("pervitin"'),
            'code/modules/reagents/reagent_containers/syringe.dm': ('reagents.add_reagent("dragon_powder", 5)', 'add_reagent("dragonpowder"'),
        }
        for rel, (expected, banned) in checks.items():
            text = (ROOT / rel).read_text(encoding='utf-8')
            self.assertIn(expected, text, rel)
            self.assertNotIn(banned, text, rel)
        syringe = (ROOT / 'code/modules/reagents/reagent_containers/syringe.dm').read_text(encoding='utf-8')
        self.assertIn('reagents.add_reagent("methamphetamine", 1)', syringe)
        self.assertNotIn('add_reagent("pervitin"', syringe)


if __name__ == '__main__':
    unittest.main()
