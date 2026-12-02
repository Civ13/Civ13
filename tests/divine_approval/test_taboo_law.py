"""Offline source contract for the taboo law tie-ins (Seal, breaking a sworn deed); does not execute DM."""
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]


def read(rel):
    return (ROOT / rel).read_text(encoding='utf-8')


TEXT = read('code/modules/divine/taboo_law.dm')
LAW = read('code/game/mob/groups/faction_magic_law.dm')


def body(text, header):
    return text.split(header, 1)[1].split('\n/', 1)[0]


class TabooLawSource(unittest.TestCase):
    def test_included_and_hidden(self):
        self.assertIn('#include "code\\modules\\divine\\taboo_law.dm"', read('civ13.dme'))
        self.assertIn('Hidden mechanic', TEXT)
        self.assertNotIn('var/global/list', TEXT)
        self.assertIn('var/tmp/taboo_sealed', TEXT)

    def test_seal_is_a_sentence_bane_only(self):
        self.assertIn('"seal" = list("a seal on forbidden powers", "bane")', LAW)
        self.assertIn('if (effect != "seal")', body(LAW, '/mob/living/human/proc/justice_nation_effects_menu('))
        tick = body(LAW, '/proc/justice_magic_tick()')
        self.assertIn('H.taboo_sealed = FALSE', tick)
        self.assertIn('H.taboo_sealed = TRUE', tick)
        powers = read('code/modules/divine/taboo_powers.dm')
        self.assertIn('return !taboo_sealed && taboo_holds(path, tier)', powers)
        self.assertIn('if (taboo_sealed)', body(powers, '/mob/living/human/proc/taboo_draw()'))
        self.assertNotIn('taboo_has(', body(powers, '/mob/living/human/proc/taboo_refresh_verbs()'))

    def test_sworn_deed(self):
        self.assertIn('taboo_record_act(H, "sworn_deed"', body(TEXT, '/proc/taboo_on_sworn_broken('))
        self.assertIn('taboo_on_sworn_broken(justice_character_of(C["account"])', read('code/game/mob/groups/faction_civil.dm'))
        self.assertIn('taboo_custody_check(H)', body(read('code/game/mob/groups/faction_custody.dm'), '/proc/justice_custody_tick()'))
        check = body(TEXT, '/proc/taboo_custody_check(')
        for part in ('justice_custody_kind != "sentence"', 'H.handcuffed', 'justice_courts_at(T)', 'taboo_fled_from'):
            self.assertIn(part, check)


if __name__ == '__main__':
    unittest.main()
