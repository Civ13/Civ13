"""Source contracts: holy sites beyond altars (clergy rebuild PR 9). Never launches BYOND.

Native evidence: python3 tests/ecology_spawning/run_linux.py . tests/divine_approval/holy_sites_probe.dm 300
"""
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]


def read(rel):
    return (ROOT / rel).read_text(encoding='utf-8')


SITES = read('code/game/mob/groups/faith_holy_sites.dm')
RULES = read('code/modules/divine/faith_site_rules.dm')
WORSHIP = read('code/game/mob/groups/faith_worship.dm')
RELIGIONS = read('code/game/mob/groups/religions.dm')
RECIPES = read('config/crafting/material_recipes_global.txt')
NODES = read('code/modules/research_tree/research_node.dm')


class HolySiteSources(unittest.TestCase):
    def test_built(self):
        dme = read('civ13.dme')
        self.assertIn('#include "code\\game\\mob\\groups\\faith_holy_sites.dm"', dme)
        self.assertIn('#include "code\\modules\\divine\\faith_site_rules.dm"', dme)
        self.assertIn('Hidden mechanic: keep it out', RULES)
        self.assertNotIn('Hidden mechanic', SITES)

    def test_sites_are_altars(self):
        for path in ('/obj/structure/altar/holy_site/menhir', '/obj/structure/altar/holy_site/fire_altar',
                     '/obj/structure/altar/holy_site/shrine', '/obj/structure/altar/holy_site/stupa',
                     '/obj/structure/altar/holy_site/prayer_wheel', '/obj/structure/altar/holy_site/marker'):
            self.assertIn(path + '\n', SITES)
        self.assertIn('/obj/structure/religious/torii\n', SITES)

    def test_worship_asks_the_site(self):
        self.assertLess(WORSHIP.index('A.faith_site_ready(src)'), WORSHIP.index('A.session = TRUE'))
        self.assertIn('A.faith_site_hold(src, duration, start)', WORSHIP)
        self.assertIn('A.faith_hold_movable(src, duration)', WORSHIP)
        self.assertIn('A.faith_site_took_part(M)', WORSHIP)
        self.assertIn('attendees = A.faith_site_cap(attendees)', WORSHIP)
        self.assertIn('faith_altar_dress(look)', RELIGIONS)
        self.assertIn('faith_dedicate_site()', RELIGIONS)

    def test_limits(self):
        for name, value in (('FAITH_SITES_EACH', '3'), ('FAITH_SITE_SPACING', '3'), ('FAITH_SHRINE_ATTENDEES', '4')):
            self.assertIn('#define %s %s' % (name, value), SITES)

    def test_god_rule_and_hooks(self):
        self.assertIn('faith_site_catalogue()', read('code/modules/divine/faith_gods.dm'))
        self.assertIn('M.faith_site_rule_note(A)', read('code/modules/divine/faith_altars.dm'))
        self.assertIn('!A.faith_site_temple_ok()', read('code/modules/divine/faith_temples.dm'))
        self.assertIn('faith_wheel_turned(W)', SITES)

    def test_recipes_are_gated(self):
        for path, node in (('/obj/structure/altar/holy_site/menhir', 'ritual_worship'),
                           ('/obj/structure/altar/holy_site/fire_altar', 'stone_masonry'),
                           ('/obj/structure/altar/holy_site/shrine', 'workshops'),
                           ('/obj/structure/altar/holy_site/stupa', 'monuments'),
                           ('/obj/structure/altar/holy_site/prayer_wheel', 'fine_arts'),
                           ('/obj/structure/religious/torii', 'fine_arts')):
            self.assertIn(',%s,' % path, RECIPES)
            self.assertIn('"%s" = "%s"' % (path, node), NODES)

    def test_the_torii_takes_the_faith(self):
        self.assertIn('istype(O, /obj/structure/religious/torii)', read('code/game/objects/items/stacks/stack.dm'))

    def test_phase0_clergy_altar_book_nations_monk_and_succession_fixes(self):
        self.assertIn('var/tmp/session = FALSE', RELIGIONS)
        self.assertNotIn('var/session = FALSE', RELIGIONS)
        self.assertNotIn('/obj/item/weapon/book/holybook/examine(mob/user)\n\treturn', RELIGIONS)
        factions = read('code/game/mob/groups/factions.dm')
        make_nation = factions.split('/mob/living/human/proc/make_nation()', 1)[1].split('\n/', 1)[0]
        self.assertIn('verbs += /mob/living/human/proc/clergy', make_nation)
        stack = read('code/game/objects/items/stacks/stack.dm')
        self.assertNotIn('H.religious_leader != "Clerics"', stack)
        self.assertIn('H.religious_clergy != "Clerics"', stack)
        self.assertIn('ispath(recipe.result_type, /obj/structure/altar)', stack)
        self.assertIn('ispath(recipe.result_type, /obj/structure/altar/holy_site/shrine)', stack)
        self.assertNotIn('else if (findtext(recipe.title, "altar"))', stack)
        research = read('code/modules/1713/research.dm')
        study = research.split('You begin reading the [name]', 1)[1].split('completed += research_book_reader_id(user)', 1)[0]
        self.assertNotIn('16*k_level)/modif', study)
        self.assertNotIn('8*k_level)/modif', study)
        ranks = read('code/game/mob/groups/faith_ranks.dm')
        sync = ranks.split('/mob/living/human/proc/faith_sync()', 1)[1].split('\n/', 1)[0]
        self.assertIn('faith_change(religion, /proc/faith_vote_resolve)', sync)
        may_vote = ranks.split('/proc/faith_may_vote(', 1)[1].split('\n/', 1)[0]
        self.assertIn('faith_clergy_count(F) > 0', may_vote)
        self.assertIn('faith_rank_count(F, "novice") > 0', may_vote)
        self.assertIn('faith_may_vote(F, src)', RELIGIONS)


if __name__ == '__main__':
    unittest.main()
