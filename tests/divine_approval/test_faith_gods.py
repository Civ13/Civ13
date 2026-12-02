"""Source contracts: gods taking up faiths (clergy rebuild PR 4). Never launches BYOND.

Native evidence: python3 tests/ecology_spawning/run_linux.py . tests/divine_approval/faith_gods_probe.dm 300
"""
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]
GODS = (ROOT / 'code/modules/divine/faith_gods.dm').read_text(encoding='utf-8')
RANKS = (ROOT / 'code/game/mob/groups/faith_ranks.dm').read_text(encoding='utf-8')
RELIGIONS = (ROOT / 'code/game/mob/groups/religions.dm').read_text(encoding='utf-8')
REGISTRY = (ROOT / 'code/game/mob/groups/faith_registry.dm').read_text(encoding='utf-8')
PERMISSIONS = (ROOT / 'code/modules/divine/divine_permissions.dm').read_text(encoding='utf-8')
COVENANT = (ROOT / 'code/modules/divine/covenant.dm').read_text(encoding='utf-8')
TRAVEL = (ROOT / 'code/modules/persistence/region_travel_faith.dm').read_text(encoding='utf-8')


class FaithGodSources(unittest.TestCase):
    def test_built_and_hidden(self):
        dme = (ROOT / 'civ13.dme').read_text(encoding='utf-8')
        self.assertIn('#include "code\\modules\\divine\\faith_gods.dm"', dme)
        self.assertIn('Hidden mechanic: keep it out', GODS)
        self.assertNotIn('var/global/list/faith_god_rules_cache = list(', GODS)  # lazy, never eager

    def test_three_day_grace_then_dropped(self):
        self.assertIn('#define FAITH_GOD_GRACE_DAYS 3', GODS)
        mark = GODS[GODS.index('/proc/faith_god_mark('):GODS.index('/proc/faith_god_seek(')]
        self.assertIn('faith_god_set(F, null, null)', mark)

    def test_registry_keeps_god_fields(self):
        self.assertIn('faith_clean_god(F, clean)', REGISTRY)

    def test_public_hooks(self):
        self.assertIn('faith_god_left(name, why)', RANKS)
        self.assertIn('faith_god_rank_changed(religion, rank)', RANKS)
        self.assertIn('faith_god_joined(name)', RELIGIONS)
        self.assertIn('H.faith_god_founded(newname)', RELIGIONS)

    def test_dormant_gifts_stop_prayer_and_travel(self):
        self.assertIn('if (spell && faith_god_dormant())', COVENANT)
        self.assertIn('faith_dormant_of = null', PERMISSIONS)
        self.assertIn('D["faith_dormant"] = faith_dormant_of', TRAVEL)
        self.assertIn('faith_dormant_of = D["faith_dormant"]', TRAVEL)

    def test_rank_rows_set_defaults_and_never_teach_omen(self):
        self.assertIn('faith_god_rank_row(god, faith_god_rank_for(god))', PERMISSIONS)
        self.assertIn('spell != "omen"', PERMISSIONS[PERMISSIONS.index('.["teach"]') - 400:])


if __name__ == '__main__':
    unittest.main()
