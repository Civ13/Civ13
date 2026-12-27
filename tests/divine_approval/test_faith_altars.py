"""Source contracts: faith altars and worship sessions (clergy rebuild PR 5). Never launches BYOND.

Native evidence: python3 tests/ecology_spawning/run_linux.py . tests/divine_approval/faith_altars_probe.dm 300
"""
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]
ALTARS = (ROOT / 'code/modules/divine/faith_altars.dm').read_text(encoding='utf-8')
WORSHIP = (ROOT / 'code/game/mob/groups/faith_worship.dm').read_text(encoding='utf-8')
ARCANE = (ROOT / 'code/modules/divine/arcane_altars.dm').read_text(encoding='utf-8')
REPOSITORY = (ROOT / 'code/modules/divine/repository.dm').read_text(encoding='utf-8')
RELIGIONS = (ROOT / 'code/game/mob/groups/religions.dm').read_text(encoding='utf-8')
MOOD = (ROOT / 'code/game/mob/living/carbon/human/mood_living.dm').read_text(encoding='utf-8')
TRAVEL = (ROOT / 'code/modules/persistence/region_travel_faith.dm').read_text(encoding='utf-8')


class FaithAltarSources(unittest.TestCase):
    def test_built_and_hidden(self):
        dme = (ROOT / 'civ13.dme').read_text(encoding='utf-8')
        self.assertIn('#include "code\\modules\\divine\\faith_altars.dm"', dme)
        self.assertIn('#include "code\\game\\mob\\groups\\faith_worship.dm"', dme)
        self.assertIn('Hidden mechanic: keep it out', ALTARS)
        # The public worship file names no hidden mechanic beyond the hook.
        for word in ('repository', 'ward_refill', 'arcane', 'magic'):
            self.assertNotIn(word, WORSHIP, word)

    def test_one_altar_system(self):
        self.assertIn('istype(O, /obj/structure/altar)', ARCANE)
        self.assertIn('/obj/structure/altar/arcane_altar_live()', ALTARS)
        self.assertIn('O.arcane_altar_fixed()', ARCANE)
        self.assertIn('"worship" = list("flat" = 200)', REPOSITORY)
        self.assertIn('"worship" = 40', REPOSITORY)

    def test_worship_session(self):
        self.assertIn('#define FAITH_WORSHIP_TIME 450', WORSHIP)
        self.assertIn('#define FAITH_PRIEST_WORSHIP_TIME 300', WORSHIP)
        self.assertIn('#define FAITH_WORSHIP_RANGE 3', WORSHIP)
        self.assertIn('H.faith_hold_worship(src)', RELIGIONS)
        self.assertIn('faith_god_worship(A, attendees, round(weight))', WORSHIP)
        self.assertIn('faith_uplift_mood(parts)', MOOD)
        self.assertIn('faith_uplifted_at', TRAVEL)

    def test_any_tradition_clergy_destroy_rival_relics(self):
        self.assertNotIn('religious_clergy == "Cultists")', RELIGIONS)


if __name__ == '__main__':
    unittest.main()
