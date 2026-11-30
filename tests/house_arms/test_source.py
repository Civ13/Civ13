"""Unaligned-house arms: source contract checks.

    python3 tests/house_arms/test_source.py
Native probe: python3 tests/ecology_spawning/run_linux.py . tests/house_arms/probe.dm
"""
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / 'code/game/mob/groups/house_arms.dm'


def read(path):
    return (ROOT / path).read_text(encoding='utf-8')


class HouseArmsSource(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.text = SOURCE.read_text(encoding='utf-8')

    def test_included_after_houses(self):
        dme = read('civ13.dme')
        self.assertIn('#include "code\\game\\mob\\groups\\house_arms.dm"', dme)

    def test_arms_need_a_verified_unaligned_house(self):
        menu = self.text.split('/mob/living/human/proc/house_arms_menu(', 1)[1].split('\n/proc/', 1)[0]
        self.assertIn('account_verified(account)', menu)
        self.assertIn('house_arms_unaligned_house(src)', menu)
        # Recheck everything after the menus close.
        self.assertIn('persistence_admission_blocked()', menu)
        self.assertIn('HOUSE_ARMS_CHANGE_GAP', menu)

    def test_no_sleep_or_globals(self):
        self.assertNotIn('sleep(', self.text)
        self.assertNotIn('spawn(', self.text)
        self.assertNotRegex(self.text, r'(?m)^var/')
        self.assertIn('#undef HOUSE_ARMS_CHANGE_GAP', self.text)

    def test_player_houses_menu_calls_the_hook(self):
        self.assertIn('house_arms_menu(id) // house_arms.dm', read('code/game/mob/groups/player_houses.dm'))

    def test_crafting_hooks(self):
        stack = read('code/game/objects/items/stacks/stack.dm')
        self.assertIn('house_banner_may_craft(H)', stack)
        self.assertIn('house_banner_dress(H, O) // house_arms.dm', stack)
        # The faction branch must never index custom_civs for an unaligned crafter.
        self.assertLess(stack.index('house_banner_dress(H, O)'), stack.index('FB.symbol = map.custom_civs[H.civilization][6]'))

    def test_banner_skips_faction_rows_for_houses(self):
        factions = read('code/game/mob/groups/factions.dm')
        self.assertIn('var/house_arms = FALSE', factions)
        self.assertIn('house_arms ? null : faction_banner_civ_data(faction)', factions)
        self.assertIn('house_arms ? null : map.get_faction_symbol_icon(faction)', factions)


if __name__ == '__main__':
    unittest.main()
