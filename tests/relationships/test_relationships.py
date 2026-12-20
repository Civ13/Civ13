"""Offline source contracts for relationships (relationships.dm,
code/__defines/relationships.dm).

No compiler, native world or network. The native probe
(tests/relationships/probe.dm, run by tests/relationships/run.py) proves the
BYOND behaviour; this suite keeps the hooks and tables wired.
"""
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[2]


def source(path):
    return (ROOT / path).read_text(encoding='utf-8')


REL = source('code/game/mob/living/carbon/human/relationships.dm')
DEFINES = source('code/__defines/relationships.dm')
TRAITS = source('code/game/mob/living/carbon/human/traits.dm')
DME = source('civ13.dme')


def define(name):
    match = re.search(r'^#define\s+' + name + r'\s+(-?\d+)', DEFINES, re.M)
    return int(match.group(1))


class Thresholds(unittest.TestCase):
    def test_dwarf_fortress_thresholds(self):
        self.assertEqual([define(n) for n in ('BOND_ACQUAINTANCE', 'BOND_FRIEND', 'BOND_CLOSE_FRIEND', 'BOND_KINDRED', 'BOND_MAX')],
                         [10, 40, 100, 200, 400])

    def test_talk_counts_once_a_minute(self):
        self.assertEqual(define('RELATIONSHIP_CHAT_GAP'), 600)
        self.assertEqual(define('RELATIONSHIP_CHAT_RANGE'), 1)

    def test_words_put_spouse_and_grudge_first(self):
        body = REL[REL.index('/mob/living/human/proc/relationship_words(token)'):]
        self.assertLess(body.index('return "spouse"'), body.index('return "grudge"'))
        self.assertLess(body.index('return "grudge"'), body.index('return "kindred spirit"'))


class Grudges(unittest.TestCase):
    def test_every_clashing_trait_exists(self):
        table = REL[REL.index('/proc/relationship_trait_clashes()'):REL.index('/mob/living/human/proc/relationships_active()')]
        pairs = re.findall(r'list\("([^"]+)", "([^"]+)"\)', table)
        self.assertGreaterEqual(len(pairs), 4)
        for pair in pairs:
            for trait in pair:
                self.assertRegex(TRAITS, r'"' + re.escape(trait) + r'"\s*=\s*list\(', trait)

    def test_friends_never_fall_out(self):
        self.assertIn('max(entry_a["b"], entry_b["b"]) < BOND_FRIEND && prob(RELATIONSHIP_GRUDGE_CHANCE)', REL)

    def test_a_grudge_never_grows_a_bond(self):
        chat = REL[REL.index('/proc/relationship_chat('):REL.index('/mob/living/human/proc/relationship_add_bond(')]
        self.assertLess(chat.index('if (entry_a["g"] || entry_b["g"])'), chat.index('relationship_add_bond(entry_a, amount)'))


class Hooks(unittest.TestCase):
    def test_speech_grows_bonds(self):
        say = source('code/game/mob/living/carbon/human/playstyle_traits.dm')
        self.assertIn('relationship_spoke(message) // relationships.dm: talking grows bonds', say)

    def test_shared_leisure_is_talk(self):
        company = source('code/modules/1713/leisure_company.dm')
        self.assertIn('relationship_chat(src, H, LEISURE_DRINK_COMPANY)', company)
        self.assertIn('relationship_chat(dealer, target, LEISURE_DRINK_COMPANY)', company)

    def test_mood_death_and_travel_hooks(self):
        self.assertIn('relationship_mood_parts(parts) // relationships.dm', source('code/game/mob/living/carbon/human/mood_living.dm'))
        self.assertIn('relationship_on_death() // relationships.dm', source('code/game/mob/living/carbon/human/death.dm'))
        recognition = source('code/modules/recognition/recognition.dm')
        self.assertIn('relationships_travel_pack(P)', recognition)
        self.assertIn('relationships_travel_restore(P)', recognition)

    def test_chat_gap_is_not_saved(self):
        self.assertIn('return key == "relationship_chat_next" || ..()', REL)

    def test_no_eager_global_list(self):
        self.assertNotRegex(REL, r'^var/global/list/\w+\s*=\s*list\(', 'globals must be lazy')
        self.assertIn('var/static/list/clashes', REL)

    def test_included(self):
        self.assertIn('#include "code\\__defines\\relationships.dm"', DME)
        self.assertIn('#include "code\\game\\mob\\living\\carbon\\human\\relationships.dm"', DME)


if __name__ == '__main__':
    unittest.main()
