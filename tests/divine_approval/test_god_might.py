"""Source contracts: a god's might and strictness (clergy rebuild PR 7). Never launches BYOND.

Native evidence: python3 tests/ecology_spawning/run_linux.py . tests/divine_approval/god_might_probe.dm 300
"""
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]
MIGHT = (ROOT / 'code/modules/divine/god_might.dm').read_text(encoding='utf-8')
GODS = (ROOT / 'code/modules/divine/faith_gods.dm').read_text(encoding='utf-8')
REPOSITORY = (ROOT / 'code/modules/divine/repository.dm').read_text(encoding='utf-8')
COVENANT = (ROOT / 'code/modules/divine/covenant.dm').read_text(encoding='utf-8')
BLESS = (ROOT / 'code/modules/divine/arcane_bless.dm').read_text(encoding='utf-8')
ENCHANT = (ROOT / 'code/modules/divine/arcane_enchant.dm').read_text(encoding='utf-8')


def read(path):
    return (ROOT / path).read_text(encoding='utf-8')


class GodMightSources(unittest.TestCase):
    def test_built_and_hidden(self):
        self.assertIn('#include "code\\modules\\divine\\god_might.dm"', read('civ13.dme'))
        self.assertIn('Hidden mechanic: keep it out', MIGHT)
        for name in ('god_might_data', 'god_might_cache'):
            self.assertIn(f'var/global/list/{name} = null', MIGHT)  # lazy, never eager

    def test_curve_and_caps(self):
        self.assertIn('#define GOD_MIGHT_CAP 1.75', MIGHT)
        self.assertIn('#define GOD_MIGHT_STRICT_CAP 1.4', MIGHT)
        self.assertIn('1 + 0.25 * log(2, 1 + score / 6)', MIGHT)
        self.assertIn('F["schism_at"]', MIGHT)
        self.assertIn('followers.len + 3 * min(5, faiths) + min(6, 2 * martyrs)', MIGHT)
        self.assertIn('1 + 0.04 * strictness', MIGHT)
        self.assertIn('#define GOD_MIGHT_ACTIVE_MINUTES 300', MIGHT)

    def test_applied_to_gifts_not_costs(self):
        self.assertIn('if (god_might_feeds(source))', REPOSITORY)
        self.assertIn('magic_god_power(0.25, god)', COVENANT)
        self.assertIn('magic_god_power(0.4, god)', COVENANT)
        self.assertIn('divine_drain(caster, magic_era_cost(0.3))', COVENANT)  # costs untouched
        self.assertIn('I.arcane_bless_might = magic_god_might(', BLESS)
        self.assertIn('arcane_imbue_charges(kind, list/materials, god = null)', ENCHANT)

    def test_conduct_hooks(self):
        self.assertIn('god_conduct_tick()', read('code/modules/diet/calories.dm'))
        self.assertIn('H.god_conduct_eat(F)', read('code/modules/divine/taboo_hooks.dm'))
        self.assertIn('god_conduct_hit(victim, attacker)', read('code/modules/1713/round_facts.dm'))
        self.assertIn('M.faith_note_worship()', read('code/modules/divine/faith_altars.dm'))
        self.assertIn('god_conduct_catalogue()', GODS)
        LEDGER = (ROOT / 'code/modules/divine/god_ledger.dm').read_text(encoding='utf-8')
        self.assertIn('god_rules_since(row, draft)', LEDGER)
        self.assertIn('god_ledger_might_at(M, strict_draft)', LEDGER)


if __name__ == '__main__':
    unittest.main()
