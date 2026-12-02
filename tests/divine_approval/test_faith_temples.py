"""Source contracts: temples (clergy rebuild PR 6). Never launches BYOND.

Native evidence: python3 tests/ecology_spawning/run_linux.py . tests/divine_approval/faith_temples_probe.dm 300
"""
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]
TEMPLES = (ROOT / 'code/modules/divine/faith_temples.dm').read_text(encoding='utf-8')
ARCANE = (ROOT / 'code/modules/divine/arcane_altars.dm').read_text(encoding='utf-8')
RITES = (ROOT / 'code/modules/divine/arcane_rites.dm').read_text(encoding='utf-8')
TIERS = (ROOT / 'code/modules/divine/repository_tiers.dm').read_text(encoding='utf-8')
GODS = (ROOT / 'code/modules/divine/faith_gods.dm').read_text(encoding='utf-8')
ALTARS = (ROOT / 'code/modules/divine/faith_altars.dm').read_text(encoding='utf-8')
RELIGIONS = (ROOT / 'code/game/mob/groups/religions.dm').read_text(encoding='utf-8')
STONE = next((ROOT / 'code/modules').glob('*/stone_age_rites.dm')).read_text(encoding='utf-8')


class FaithTempleSources(unittest.TestCase):
    def test_built_and_hidden(self):
        dme = (ROOT / 'civ13.dme').read_text(encoding='utf-8')
        self.assertIn('#include "code\\modules\\divine\\faith_temples.dm"', dme)
        self.assertIn('Hidden mechanic: keep it out', TEMPLES)

    def test_mark_moves_with_the_repository(self):
        # The move rite copies every magic_repo_ field, so the temple mark goes with it.
        self.assertIn('/obj/var/magic_repo_temple = null', TEMPLES)
        self.assertIn('findtext(v, "magic_repo_") == 1', TIERS)
        self.assertIn('faith_clean_temples(F, clean)', GODS)

    def test_feeds(self):
        self.assertIn('faith_temple_from(O, added / 2, "offering", target)', ARCANE)
        self.assertIn('faith_temple_from(O, added / 2, "rite", target)', RITES)
        self.assertIn('faith_temple_worship(A, weight)', ALTARS)
        self.assertIn('faith_temple_burial(user)', STONE)
        self.assertIn('faith_temple_feast(host, people)', STONE)

    def test_forms_desecration_and_view(self):
        self.assertIn('if (faith_temple_form(O))', TIERS)
        self.assertIn('faith_altar_broken(user)', RELIGIONS)
        self.assertIn('"desecrate_altar"', TEMPLES)
        self.assertIn('F["temples"][land]', (ROOT / 'code/modules/divine/god_ledger.dm').read_text(encoding='utf-8'))
        self.assertIn('"Make this the faith\'s temple"', ARCANE)


if __name__ == '__main__':
    unittest.main()
