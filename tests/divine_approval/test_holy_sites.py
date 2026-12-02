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
        self.assertIn('A.faith_site_hold(src, FAITH_WORSHIP_TIME, start)', WORSHIP)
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


if __name__ == '__main__':
    unittest.main()
