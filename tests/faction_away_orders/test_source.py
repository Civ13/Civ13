"""Away workers' orders: source contract checks.

    python3 tests/faction_away_orders/test_source.py
Native probes: python3 tests/ecology_spawning/run_linux.py . tests/faction_away_orders/probe.dm 280
(and runway_probe.dm)
"""
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]


def read(path):
    return (ROOT / path).read_text(encoding='utf-8')


def proc(source, name):
    return source.split(name + '(', 1)[1].split('\n/', 1)[0]


class AwayOrdersSource(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.sites = read('code/modules/agent_control/faction_away_sites.dm')
        cls.orders = read('code/game/mob/groups/faction_orders.dm')

    def test_workers_only_build_approved_orders(self):
        self.assertIn('map.faction_open_plans(', proc(self.sites, 'proc/find_order'))
        self.assertIn('map.faction_open_plans(', proc(self.sites, 'proc/open_order'))

    def test_a_worker_may_only_propose(self):
        calls = re.findall(r'order_faction_works\(([^()\n]*)\)', self.sites)
        self.assertEqual(calls, ['H.civilization, need[1], 1, FALSE, H.real_name, owner, need[2]'])

    def test_every_built_workshop_is_counted(self):
        stack = read('code/game/objects/items/stacks/stack.dm')
        self.assertEqual(stack.count('faction_works_built(H, O)'), 1)

    def test_pegging_out_takes_the_players_time(self):
        self.assertIn('house_peg_time(D)', proc(self.sites, 'proc/peg_out_order'))
        self.assertIn('house_peg_time(D)', proc(read('code/game/objects/house_plan_pegs.dm'), 'proc/house_peg_menu'))

    def test_a_runway_is_pegged_and_laid_as_a_player_would(self):
        self.assertIn('house_peg_time_for(', proc(self.sites, 'proc/peg_out_runway'))
        recipes = read('config/crafting/material_recipes_global.txt')
        self.assertRegex(recipes, r'(?m)^RECIPE: [^,]+,[^,]+,/obj/covers/roads/modern/runway,')

    def test_ordered_workshops_have_a_recipe(self):
        recipes = read('config/crafting/material_recipes_global.txt')
        for path in re.findall(r'= list\("[^"]+", (/obj/structure/car_workshop[/\w]*)\)', self.orders):
            self.assertRegex(recipes, r'(?m)^RECIPE: [^,]+,[^,]+,' + re.escape(path) + ',')


if __name__ == '__main__':
    unittest.main()
