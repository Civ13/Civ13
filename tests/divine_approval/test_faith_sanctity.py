"""Source contracts: sanctity and redemption (clergy rebuild PR 8). Never launches BYOND.

Native evidence: python3 tests/ecology_spawning/run_linux.py . tests/divine_approval/faith_sanctity_probe.dm 300
"""
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]


def read(rel):
    return (ROOT / rel).read_text(encoding='utf-8')


SANCT = read('code/modules/divine/faith_sanctity.dm')
GODS = read('code/modules/divine/faith_gods.dm')
MIGHT = read('code/modules/divine/god_might.dm')
RELIGIONS = read('code/game/mob/groups/religions.dm')
WORSHIP = read('code/game/mob/groups/faith_worship.dm')
TRAVEL = read('code/modules/persistence/region_travel_faith.dm')


class FaithSanctitySources(unittest.TestCase):
    def test_built_and_hidden(self):
        self.assertIn('#include "code\\modules\\divine\\faith_sanctity.dm"', read('civ13.dme'))
        self.assertIn('Hidden mechanic: keep it out', SANCT)

    def test_god_rules(self):
        self.assertIn('faith_sanct_catalogue()', GODS)
        self.assertIn('faith_clean_sanctity(F, clean)', GODS)
        self.assertIn('faith_clergy_all_sanctified(F)', GODS)
        self.assertIn('faith_god_asks(claim)', GODS)
        self.assertIn('"weight" = 0, "scope" = "setting"', SANCT)

    def test_sanctity_is_lost(self):
        self.assertIn('faith_sanct_lose()', read('code/modules/divine/taboo_thresholds.dm'))
        self.assertIn('taboo_stain >= FAITH_SANCT_STAIN', SANCT)

    def test_clergy_powers_need_sanctity(self):
        self.assertIn('faith_sanctity_options(rank)', RELIGIONS)
        self.assertIn('if (faith_sanctity_choice(choice))', RELIGIONS)
        self.assertIn('faith_sanct_blocks()', RELIGIONS)
        self.assertIn('faith_cast_out_rite(M, step)', RELIGIONS)
        self.assertIn('if (faith_sanctified())', read('code/modules/divine/faith_altars.dm'))

    def test_worship_and_penance(self):
        self.assertIn('M.faith_sanct_note_worship()', WORSHIP)
        self.assertIn('M.faith_penance_worship(attendees.len)', WORSHIP)
        self.assertIn('taboo_absolve(src, 100, P["floor"], "penance"', SANCT)
        self.assertIn('taboo_absolve(M, FAITH_PETITION_STAIN, null, "petition", row["by"], R)', SANCT)
        self.assertIn('faith_stain_feed_mult(name)', read('code/modules/divine/faith_temples.dm'))

    def test_excommunicated_leave_strictness(self):
        self.assertIn('row["out"] = 1', MIGHT)
        self.assertIn('!F["out"]', MIGHT)

    def test_travels(self):
        self.assertIn('D["sanctity"] = faith_sanct_travel()', TRAVEL)
        self.assertIn('faith_sanct_restore(D["sanctity"])', TRAVEL)
        self.assertIn('faith_sanct_travel_clean(D["sanctity"])', TRAVEL)

    def test_defines_are_file_local(self):
        for line in SANCT.splitlines():
            if line.startswith('#define '):
                self.assertIn('#undef ' + line.split()[1], SANCT)


if __name__ == '__main__':
    unittest.main()
