"""Faction stockpiles: source contract checks.

    python3 tests/faction_stockpiles/test_source.py
Native probe: python3 tests/ecology_spawning/run_linux.py . tests/faction_stockpiles/probe.dm
"""
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]


def read(path):
    return (ROOT / path).read_text(encoding='utf-8')


class FactionStockpilesSource(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.text = read('code/game/mob/groups/faction_stockpiles.dm')

    def proc(self, name):
        return self.text.split('proc/%s(' % name, 1)[1].split('\n/', 1)[0]

    def test_verb_granted_with_the_faction_verbs(self):
        factions = read('code/game/mob/groups/factions.dm')
        self.assertEqual(factions.count('verbs += /mob/living/human/proc/faction_stockpiles_menu'), 2)

    def test_stores_power_and_rename_hook(self):
        self.assertIn('"stores" = "keep the stockpiles"', read('code/game/mob/groups/faction_offices.dm'))
        self.assertIn('faction_rename_assoc_key(S["stockpiles"], old_name, new_name)', read('code/game/mob/groups/faction_recruitment.dm'))

    def test_no_eager_global(self):
        self.assertIsNone(re.search(r'(?m)^(/?var/|/var/)', self.text))

    def test_counts_are_made_in_person(self):
        # A faction list must not show what lies in a far-off store.
        self.assertIn('faction_stockpile_beside(row, H)', self.proc('faction_stockpile_tally'))
        self.assertNotIn('faction_stockpile_count(', self.proc('faction_stocks_sections'))
        self.assertIn('in view(', self.proc('faction_loose_goods'))
        self.assertIn('faction_stockpile_inside(O)', self.proc('faction_stockpile_count'))
        self.assertIn('faction_stockpile_in_sight(', self.proc('faction_stockpile_count'))
        for lock in ('host_lock(', 'box.locked', 'is_shut()', 'storage_contents_accessible()'):
            self.assertIn(lock, self.proc('faction_stockpile_inside'))

    def test_managing_is_rechecked_after_the_prompts(self):
        menu = self.proc('faction_stockpiles_menu')
        self.assertEqual(menu.count('can_manage_stockpiles(src, faction)'), 3)


if __name__ == '__main__':
    unittest.main()
