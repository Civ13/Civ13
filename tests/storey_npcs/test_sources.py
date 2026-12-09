"""NPCs and animals on storeys: offline seam checks.

The native probe (probe.dm, run.py) climbs, walks a loft and chases someone up
and down the stairs. These checks keep the hooks in place: every simple animal
walks storeys, only hostile humans take ladders and hatches, the AI hands a
storey chase to storey_npcs.dm, the chase costs nothing where no loft lies,
and the planner keeps off stairs that refuse.
"""
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]


def read(path):
    return (ROOT / path).read_text(encoding='utf-8')


NPCS = read('code/modules/multiz/storey_npcs.dm')
ROUTES = read('code/modules/multiz/storey_routes.dm')
HUMAN = read('code/game/mob/living/simple_animal/hostile/humans/human.dm')
ANIMAL = read('code/game/mob/living/simple_animal/simple_animal.dm')
TACTICAL = read('code/game/mob/living/simple_animal/hostile/tactical_ai.dm')
DEFINES = read('code/__defines/turfs.dm')
DME = read('civ13.dme')


def body(text, head):
    return text.split(head, 1)[1].split('\n/', 1)[0]


class StoreyNpcSources(unittest.TestCase):
    def test_included(self):
        self.assertIn('#include "code\\modules\\multiz\\storey_npcs.dm"', DME)

    def test_free_without_lofts(self):
        wanted = body(NPCS, '/mob/living/simple_animal/proc/npc_storey_chase_wanted()\n')
        self.assertIn('if (!length(loft_pieces)', wanted.splitlines()[0])
        self.assertIn('if (!mine && !theirs)', wanted)

    def test_ai_hands_over_the_chase(self):
        attack = body(HUMAN, '/mob/living/simple_animal/hostile/human/AttackTarget()\n')
        self.assertIn('if (storey_of(src) != storey_of(target_mob))\n\t\tif (npc_storey_fire_through())', attack)
        self.assertLess(attack.index('npc_storey_chase()'), attack.index('var/has_los'))
        move = body(HUMAN, '/mob/living/simple_animal/hostile/human/MoveToTarget()\n')
        self.assertIn('if (loft_floor && npc_storey_chase())', move)
        life = body(ANIMAL, '/mob/living/simple_animal/Life()\n')
        self.assertIn('npc_storey_check()', life)
        self.assertLess(life.index('npc_storey_check()'), life.index('if (stat == DEAD)'))
        self.assertNotIn('npc_storey_check()', body(HUMAN, '/mob/living/simple_animal/hostile/human/Life()\n'))

    def test_animals_chase_on_their_own_storey(self):
        attack = body(TACTICAL, '/mob/living/simple_animal/proc/AttackTarget()\n')
        self.assertIn('if (storey_of(src) != storey_of(target_mob))\n\t\tif (!npc_storey_chase())', attack)
        move = body(TACTICAL, '/mob/living/simple_animal/proc/MoveToTarget()\n')
        self.assertIn('if (loft_floor && npc_storey_chase())', move)
        find = body(TACTICAL, '/mob/living/simple_animal/proc/FindTarget()\n')
        self.assertIn('if (storey_of(L) != storey_of(src)) continue', find)
        ready = body(read('code/game/mob/living/simple_animal/subtile_movement.dm'), '/mob/living/simple_animal/proc/npc_subtile_ready()\n')
        self.assertIn('!loft_floor', ready)

    def test_ranged_npcs_fire_before_climbing(self):
        attack = body(HUMAN, '/mob/living/simple_animal/hostile/human/AttackTarget()\n')
        self.assertLess(attack.index('npc_storey_fire_through()'), attack.index('npc_storey_chase()'))
        fire = body(NPCS, '/mob/living/simple_animal/hostile/human/proc/npc_storey_fire_through()\n')
        self.assertIn('check_friendly_fire(target_mob)', fire)
        self.assertIn('OpenFire(target_mob)', fire)

    def test_npc_figure_overhead(self):
        loft = read('code/modules/multiz/loft_storeys.dm')
        self.assertIn('/mob/living/var/tmp/obj/effect/loft_tread/loft_tread = null', loft)
        self.assertIn('var/tmp/mob/living/walker = null', loft)
        self.assertIn('npc_loft_cues()', body(NPCS, '/mob/living/simple_animal/proc/npc_loft_board('))
        self.assertIn('npc_loft_cues_clear()', body(NPCS, '/mob/living/simple_animal/proc/npc_loft_leave('))

    def test_animals_take_stairs_not_ladders(self):
        take = body(ROUTES, '/proc/storey_route_take_stairs(mob/living/M, obj/structure/loft_stairs/S, up)\n')
        self.assertIn('if (istype(M, /mob/living/simple_animal))', take)
        self.assertIn('if (!ishuman(M) || QDELETED(S))', take)
        can = body(NPCS, '/mob/living/simple_animal/proc/npc_storey_can_take(obj/structure/loft_stairs/S)\n')
        for ladder in ('hatch', 'folding', 'deck_ladder', 'upper_ladder'):
            self.assertIn('/obj/structure/loft_stairs/%s)' % ladder, can)
        self.assertIn('/mob/living/simple_animal/hostile/human/npc_storey_can_take(obj/structure/loft_stairs/S)\n\treturn TRUE', NPCS)

    def test_planner_minds_refusals(self):
        plan = body(ROUTES, '/proc/storey_route_plan(')
        self.assertIn('!S.climb_refusal(M)', plan)
        self.assertIn('!S.descent_refusal(M)', plan)

    def test_shared_defines(self):
        self.assertIn('#define LOFT_WALKER_LAYER', DEFINES)
        self.assertIn('#define LOFT_STAIRS_GLIDE', DEFINES)
        self.assertNotIn('#define LOFT_STAIRS_GLIDE', read('code/modules/multiz/loft_storeys.dm'))


if __name__ == '__main__':
    unittest.main()
