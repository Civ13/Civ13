"""Offline source checks for The Art of the Deal economy; no BYOND world is started."""
from pathlib import Path
import re
import unittest


ROOT = Path(__file__).resolve().parents[2]
MODE = (ROOT / 'code/game/objects/map_metadata/the_art_of_the_deal.dm').read_text()
DISKS = (ROOT / 'code/modules/1713/computers/computers_objects.dm').read_text()
DEATH = (ROOT / 'code/game/mob/living/carbon/human/death.dm').read_text()
COLOURS = ('red', 'blue', 'green', 'yellow')


def proc_body(source, header):
    match = re.search(re.escape(header) + r'\n(.*?)(?=^\S|\Z)', source, re.M | re.S)
    assert match, header
    return match[1]


class RandomDiskTests(unittest.TestCase):
    def test_each_company_appears_once(self):
        for header, suffix in (('/obj/random/disk/spawn_choices()', ''),
                               ('/obj/random/disk/fake/spawn_choices()', '/fake')):
            body = proc_body(MODE, header)
            found = re.findall(r'/obj/item/weapon/disk/(\w+)' + re.escape(suffix) + r'\b', body)
            self.assertEqual(sorted(found), sorted(COLOURS), header)


class DiskPayoutTests(unittest.TestCase):
    def test_cash_matches_the_message(self):
        # Every payout pays the dollars its pop-up promises.
        read = proc_body(DISKS, '/obj/structure/computer/nopower/aotd/attackby(var/obj/item/W, var/mob/living/human/H)')
        paid = [int(n) for n in re.findall(r'aotd_pay_dollars\(loc, (\d+)\)', read)]
        promised = [int(n) for n in re.findall(r'You gain (\d+) dollars', read)]
        self.assertEqual(sorted(paid), [100, 200, 500])
        self.assertEqual(sorted(paid), sorted(promised))
        self.assertNotIn('DLR.amount =', read)

    def test_pay_helper_uses_display_rate(self):
        helper = proc_body(MODE, '/proc/aotd_pay_dollars(atom/where, dollars)')
        self.assertIn('dollars * 4 / DLR.value', helper)

    def test_swap_needs_both_companies(self):
        swap = proc_body(DISKS, '/obj/item/weapon/disk/attackby(var/obj/item/weapon/disk/D, var/mob/living/human/H)')
        guard = swap.index('aotd_missing_swap_party(H, src, D)')
        self.assertLess(guard, swap.index('exchange_state = 0'))
        helper = proc_body(MODE, '/proc/aotd_missing_swap_party(mob/living/human/H, obj/item/weapon/disk/A, obj/item/weapon/disk/B)')
        for needed in ('range(1, H)', 'M.stat != CONSCIOUS', 'M.restrained()'):
            self.assertIn(needed, helper)


class DeathScoringTests(unittest.TestCase):
    def block(self):
        start = DEATH.index('if (MAP_THE_ART_OF_THE_DEAL)')
        end = DEATH.index('if (MAP_OCCUPATION)', start)
        return DEATH[start:end]

    def test_medics_and_government_are_scored(self):
        block = self.block()
        self.assertIn('civilization == "Paramedics" || civilization == "Government"', block)
        self.assertNotIn('(civilization && civilization) in map.scores', block)
        self.assertIn('ishuman(last_harmed) && (last_harmed.civilization in map.scores)', block)

    def test_killer_pays_more_than_victim(self):
        self.assertIn('AD.score_company_death(src, last_harmed)', self.block())
        killer = int(re.search(r'#define AOTD_KILLER_PENALTY (\d+)', MODE)[1])
        victim = int(re.search(r'#define AOTD_VICTIM_PENALTY (\d+)', MODE)[1])
        self.assertGreater(killer, victim)
        body = proc_body(MODE, '/obj/map_metadata/art_of_the_deal/proc/score_company_death(mob/living/human/victim, mob/living/human/killer)')
        self.assertIn('scores[killer.civilization] -= AOTD_KILLER_PENALTY', body)
        self.assertIn('aotd_burn_carried_cash(victim)', body)

    def test_job_title_spelling(self):
        for path in ('code/game/mob/living/carbon/human/death.dm',
                     'code/game/mob/living/carbon/human/human_defense.dm',
                     'code/modules/1713/computers/programs.dm'):
            text = (ROOT / path).read_text()
            self.assertNotIn('"Legal Business', text, path)


class OrderTests(unittest.TestCase):
    def test_order_size_and_company_typo(self):
        self.assertIn('var/nr = rand(3,7)', MODE)
        self.assertNotIn('Krafsmen', MODE)


if __name__ == '__main__':
    unittest.main()
