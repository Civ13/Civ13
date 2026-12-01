"""Offline source contract for magic scaling by the land's era; does not execute DM."""
import json
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]


def read(rel):
    return (ROOT / rel).read_text(encoding='utf-8')


ERA = read('code/modules/divine/magic_era.dm')
BALANCE = json.loads(read('config/magic_law_balance.json'))


class MagicEraSource(unittest.TestCase):
    def test_included(self):
        self.assertIn('#include "code\\modules\\divine\\magic_era.dm"', read('civ13.dme'))

    def test_table_falls_with_the_era(self):
        table = BALANCE['era_strength']
        self.assertEqual(len(table), 10)
        self.assertEqual(table[0], 1.5)
        self.assertEqual(table[3], 1.0)
        self.assertEqual(table[-1], 0.35)
        self.assertEqual(table, sorted(table, reverse=True))
        self.assertIn('list(1.5, 1.4, 1.25, 1.0, 0.85, 0.7, 0.6, 0.5, 0.4, 0.35)', ERA)

    def test_reads_the_land_era(self):
        self.assertIn('map.ordinal_age', ERA)
        self.assertIn('amount * magic_era_mult()', ERA)
        self.assertIn('amount / magic_era_mult()', ERA)

    def test_every_magic_system_scales(self):
        cases = {
            'code/modules/divine/covenant.dm': ('arcane_component_bonus(component, spell) * magic_era_mult()',
                                                'divine_drain(caster, magic_era_cost(0.3))',
                                                'divine_drain(M, magic_era_cost(0.25))'),
            'code/modules/divine/arcane_enchant.dm': ('magic_era_power(charges[',),
            'code/modules/divine/arcane_bless.dm': ('magic_era_power(0.08)', 'magic_era_power(0.05)', 'magic_era_power(3)'),
            'code/modules/divine/arcane_unbind.dm': ('ward_drain(repo, magic_era_power(amount), src)',),
            'code/modules/divine/repository_tiers.dm': ('magic_era_mult())) // magic_era.dm',
                                                        'magic_repo_capacity = magic_repo_capacity_for(src, magic_repo_tier, magic_repo_skill)\n\tmagic_repo_check_seat()'),
            'code/game/mob/groups/faction_magic_law.dm': ('return magic_era_cost(costs[action])', 'magic_era_cost(1)',
                                                          'magic_era_cost(0.1 * banes.len)'),
            'code/modules/persistence/region_travel.dm': ('H.magic_era_felt()',),
        }
        for path, needles in cases.items():
            text = read(path)
            for needle in needles:
                self.assertIn(needle, text, f'{path}: {needle}')

    def test_no_numbers_shown(self):
        felt = ERA.split('/mob/living/human/proc/magic_era_felt()', 1)[1]
        self.assertNotIn('[mult]', felt)
        self.assertNotIn('ordinal_age', felt)


if __name__ == '__main__':
    unittest.main()
