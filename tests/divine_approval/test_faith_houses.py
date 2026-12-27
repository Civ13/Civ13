"""Source contracts: houses of worship and faith points (clergy rebuild PR 10). Never launches BYOND.

Native evidence: python3 tests/ecology_spawning/run_linux.py . tests/divine_approval/faith_houses_probe.dm 300
"""
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]


def read(rel):
    return (ROOT / rel).read_text(encoding='utf-8')


HOUSES = read('code/game/mob/groups/faith_houses.dm')


class FaithHouseSources(unittest.TestCase):
    def test_built_in(self):
        self.assertIn('#include "code\\game\\mob\\groups\\faith_houses.dm"', read('civ13.dme'))
        self.assertIn('faith_clean_houses(F, clean)', read('code/game/mob/groups/faith_registry.dm'))

    def test_measures_and_grades(self):
        self.assertIn('#define FAITH_HOUSE_MAX_TILES 400', HOUSES)
        self.assertIn('sqrt(size) * quality * repair * furnish', HOUSES)
        for score in ('score >= 80', 'score >= 50', 'score >= 25', 'score >= 10'):
            self.assertIn(score, HOUSES)
        self.assertIn('FAITH_HOUSE_NEGLECT ? 1 : 0', HOUSES)

    def test_grade_benefits(self):
        worship = read('code/game/mob/groups/faith_worship.dm')
        self.assertIn('faith_uplift_length(FAITH_UPLIFT_LASTS)', worship)
        self.assertIn('faith_pride_mood(parts)', worship)
        self.assertIn('faith_house_after_worship(A)', worship)
        self.assertIn('faith_house_grade(name)', read('code/modules/divine/faith_temples.dm'))
        might = read('code/modules/divine/god_might.dm')
        self.assertIn('houses += min(3, max(0, faith_house_grade(name)))', might)
        self.assertIn('houses = min(12, houses)', might)
        self.assertNotIn('for (var/name in faith_god_faiths(god))', might)
        self.assertIn('caster.faith_points_gift_mult()', read('code/modules/divine/covenant.dm'))

    def test_points_sources(self):
        self.assertIn('faith_house_built(H, O)', read('code/game/objects/items/stacks/stack.dm'))
        self.assertIn('faith_house_repaired(user, src, before)', read('code/game/turfs/wall_decay.dm'))
        self.assertIn('faith_house_cleaned(user, src, messes)', read('code/game/turfs/turf.dm'))
        self.assertIn('faith_credit_take_back()', read('code/game/objects/objs.dm'))
        self.assertIn('#define FAITH_POINTS_DAILY 20', HOUSES)
        self.assertIn('faith_points_ready_for_clergy(M)', read('code/game/mob/groups/religions.dm'))
        self.assertIn('faith_points_clean(F["points"])', read('code/modules/persistence/region_travel_faith.dm'))

    def test_defines_are_file_local(self):
        for line in HOUSES.splitlines():
            if line.startswith('#define '):
                self.assertIn('#undef ' + line.split()[1], HOUSES)

    def test_the_offering_box_is_built(self):
        self.assertIn(',offering box,/obj/structure/faith_offering_box,', read('config/crafting/material_recipes_global.txt'))
        self.assertIn('"/obj/structure/faith_offering_box" = "ritual_worship"', read('code/modules/research_tree/research_node.dm'))

    def test_past_cap_does_not_eat_daily_cap(self):
        add = HOUSES.split('/mob/living/human/proc/faith_points_add(', 1)[1].split('\n/', 1)[0]
        self.assertIn('if (!past_cap)\n\t\tfaith_points["today"] += amount', add)

    def test_offering_box_is_physical_lockable_destructible_and_exploit_free(self):
        box = HOUSES.split('\n/obj/structure/faith_offering_box\n', 1)[1]
        self.assertIn('breakable = TRUE', box)
        self.assertIn('health = 80', box)
        self.assertIn('var/datum/lock/fitted_lock = null', box)
        self.assertIn('/obj/structure/faith_offering_box/Destroy()', box)
        self.assertIn('I.forceMove(T)', box)
        self.assertIn('lock_attackby(src, I, user)', box)
        self.assertIn('lock_hand_access(src, user)', box)
        self.assertIn('M.is_metal_coin()', box)
        self.assertNotIn('faith_points_add(', box)


if __name__ == '__main__':
    unittest.main()
