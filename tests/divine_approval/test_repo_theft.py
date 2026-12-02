"""Source contracts: drawing from other repositories (clergy rebuild PR 11). Never launches BYOND.

Native evidence: python3 tests/ecology_spawning/run_linux.py . tests/divine_approval/repo_theft_probe.dm 300
"""
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[2]


def read(rel):
    return (ROOT / rel).read_text(encoding='utf-8')


THEFT = read('code/modules/divine/repository_theft.dm')
MIGHT = read('code/modules/divine/god_might.dm')
REPO = read('code/modules/divine/repository.dm')


class RepositoryTheftSources(unittest.TestCase):
    def test_built_and_hidden(self):
        self.assertIn('#include "code\\modules\\divine\\repository_theft.dm"', read('civ13.dme'))
        self.assertIn('Hidden mechanic: keep it out', THEFT)

    def test_the_agreed_limits(self):
        for name, value in (('REPO_DRAW_SHARE', '0.05'), ('REPO_DRAW_TIME', '600'), ('REPO_DRAW_EACH', '3'),
                            ('REPO_DRAW_DAY_LOSS', '0.25'), ('REPO_SEIZE_SHARE', '0.02'), ('REPO_SEIZE_HOLD', '0.5'),
                            ('REPO_SEIZE_LOSS', '0.5')):
            self.assertRegex(THEFT, r'#define %s %s\b' % (name, re.escape(value)))
            self.assertIn('#undef ' + name, THEFT)

    def test_stance_and_strictness(self):
        self.assertIn('repo_theft_catalogue()', read('code/modules/divine/faith_gods.dm'))
        self.assertIn('return repo_theft_weight(values)', MIGHT)
        self.assertIn('return repo_theft_kept(values)', MIGHT)
        self.assertIn('god_might_seized_apply(god, .)', MIGHT)
        self.assertIn('god_seized_prune(G)', MIGHT)
        self.assertIn('row["draws"]', MIGHT)

    def test_stolen_charge_is_tracked_and_spent_by_kind(self):
        self.assertIn('repo.magic_repo_stolen_scale(before)', REPO)
        self.assertIn('magic_draw_options()', REPO)
        self.assertIn('ward_spend(source, seed, "upkeep")', REPO)
        self.assertIn('ward_spend(O, take, "invocations")', read('code/modules/divine/repository_nations.dm'))
        self.assertIn('ward_spend(repo, cost, "blessings", by_ckey)', read('code/modules/divine/taboo_stain.dm'))
        self.assertEqual(read('code/game/mob/groups/faction_magic_law.dm').count('"laws"') >= 4, True)

    def test_taboo_only_when_forbidden_or_own_god(self):
        self.assertIn('if (repo_theft_taboo(god, victim))', THEFT)
        self.assertIn('taboo_record_act(src, "rob_repository", null, "repo:[T.magic_repo_id]")', THEFT)

    def test_the_record_travels(self):
        self.assertIn('repo.magic_repo_stolen = list(', read('tests/travel_roundtrip/native_probe.dm'))


if __name__ == '__main__':
    unittest.main()
