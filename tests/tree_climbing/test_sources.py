"""Climbing trees: offline seam checks.

The native probe (probe.dm, run.py) checks the behaviour in a real build:
climbing from the next tile, sight from the canopy, animals that cannot follow,
climbing down to the starting spot and falling when the tree goes away. These
checks keep the hooks that the probe cannot reach in place.
"""
from contextlib import redirect_stdout
from io import StringIO
import json
from pathlib import Path
import runpy
import tempfile
import re
import unittest

ROOT = Path(__file__).resolve().parents[2]


def read(path):
    return (ROOT / path).read_text(encoding='utf-8')


CLIMB = read('code/game/objects/structures/tree_climbing.dm')
TERRAIN = read('code/modules/visibility/los_terrain.dm')
CONTEXT = read('code/modules/visibility/los_context.dm')
CLICK = read('code/_onclick/other_mobs.dm')
MOVE = read('code/game/mob/mob_movement.dm')
AI = read('code/game/mob/living/simple_animal/hostile/tactical_ai.dm')
HUMAN = read('code/game/mob/living/carbon/human/human.dm')
DME = read('civ13.dme')
CLICK_CORE = read('code/_onclick/click.dm')
ITEM_ATTACK = read('code/_onclick/item_attack.dm')
ATTACK_HAND = read('code/game/mob/living/carbon/human/human_attackhand.dm')
MOB = read('code/game/mob/mob.dm')
NPC = read('code/game/mob/living/simple_animal/hostile/humans/human.dm')
ANIM = read('code/game/mob/animations.dm')


def proc(text, name):
    start = text.index(name)
    end = re.search(r'\n(?=/|#define|\Z)', text[start + 1:])
    return text[start:start + 1 + end.start()] if end else text[start:]



class ReceiptTests(unittest.TestCase):
    def test_marker_requires_complete_receipt_and_clean_exit(self):
        validate = runpy.run_path(str(ROOT / 'tests/tree_climbing/run.py'))['probe_passed']
        build = int(json.loads(read('tools/byond/version.json'))['version'].split('.')[1])
        good = {'checks': 46, 'byond_build': build, 'error': None}
        with tempfile.TemporaryDirectory() as temp, redirect_stdout(StringIO()) as output:
            work = Path(temp)
            marker = work / 'result.txt'
            receipt = work / 'receipt.json'
            marker.write_text('PASS')
            self.assertFalse(validate(work, 0))
            receipt.write_text('{"checks":')
            self.assertFalse(validate(work, 0))
            for invalid in ([], {}, dict(good, checks=45), dict(good, byond_build=build - 1),
                            dict(good, error='stun_falls'), {k: v for k, v in good.items() if k != 'error'}):
                with self.subTest(receipt=invalid):
                    receipt.write_text(json.dumps(invalid))
                    self.assertFalse(validate(work, 0))
            receipt.write_text(json.dumps(good))
            self.assertFalse(validate(work, 23))
            self.assertTrue(all(line.startswith('FAIL') for line in output.getvalue().splitlines()))
            self.assertTrue(validate(work, 0))
            marker.write_text('FAIL stun_falls')
            self.assertFalse(validate(work, 0))


class TreeClimbingSources(unittest.TestCase):
    def test_included_before_wild(self):
        self.assertLess(DME.index('structures\\tree_climbing.dm'), DME.index('structures\\wild.dm'))

    def test_climber_sight(self):
        # Trees hide nobody: no foliage cover for climbers or anyone else.
        self.assertNotIn('los_foliage_hides', TERRAIN)
        self.assertIn('return LOS_EYE_CLIMBED', proc(TERRAIN, '/proc/los_eye_level('))
        self.assertIn('los_canopy_field_for(', proc(TERRAIN, '/proc/los_terrain_for('))
        self.assertIn('los_up_tree(body)', proc(CONTEXT, '/datum/los_context/proc/policy_key('))

    def test_click_move_and_look_hooks(self):
        unarmed = proc(CLICK, '/mob/living/human/UnarmedAttack(')
        self.assertLess(unarmed.index('grab_climb_ledge(A)'), unarmed.index('grab_climb_tree(A)'))
        self.assertLess(unarmed.index('grab_climb_tree(A)'), unarmed.index('A.attack_hand('))
        self.assertIn('start_climb_down()', proc(MOVE, '/client/Move('))
        self.assertIn('if (climbed_tree)', proc(HUMAN, '/mob/living/human/proc/look_into_distance('))

    def test_animals_left_at_the_foot(self):
        self.assertIn('if (!can_reach_tree_climber(L)) continue', proc(AI, '/mob/living/simple_animal/proc/FindTarget('))
        self.assertIn('!can_reach_tree_climber(target_mob)', proc(AI, '/mob/living/simple_animal/proc/AttackTarget('))
        reach = proc(CLIMB, '/mob/living/simple_animal/proc/can_reach_tree_climber(')
        self.assertIn('can_climb_trees', reach)
        self.assertIn('/mob/living/simple_animal/hostile/human', reach)

    def test_gorilla_foraging_and_hiding_keep_grab(self):
        grab = proc(CLIMB, '/mob/living/human/proc/grab_climb_tree(')
        self.assertIn('gorillaman && W.edible && W.leaves >= 1', grab)
        self.assertIn('W.stored_unit', grab)


    def test_no_melee_across_the_canopy(self):
        # Clicks: a gun still fires at someone in or under the tree; anything
        # else is refused before an item or bare hand is used.
        self.assertRegex(CLICK_CORE, r'if \(ismob\(A\) && tree_melee_blocked\(src, A\)\)\n\t+if \(istype\(W, /obj/item/weapon/gun\)\)\n\t+W\.afterattack\(A, src, FALSE, params\)')
        self.assertIn('tree_melee_refused(M, src)', proc(CLICK_CORE, '/atom/proc/middle_click_intent_check('))
        self.assertIn('if (tree_melee_refused(user, src))', proc(ITEM_ATTACK, '/mob/living/attackby('))
        self.assertIn('if (tree_melee_refused(M, src))', proc(ATTACK_HAND, '/mob/living/human/attack_hand('))
        self.assertIn('if (tree_melee_refused(src, AM))', proc(MOB, '/mob/proc/start_pulling('))
        npc = proc(NPC, '/mob/living/simple_animal/hostile/human/AttackTarget(')
        self.assertIn('if (dist <= 1 && !tree_melee_blocked(src, target_mob))', npc)
        self.assertIn('OpenFire(target_mob)', npc)

    def test_climber_drawn_at_treetop(self):
        # Behind the leaves: the climber never takes a layer over trees.
        self.assertNotIn('layer =', CLIMB)
        self.assertIn('#define TREE_CLIMB_HEAD_Y 22', CLIMB)
        self.assertIn('tree_climb_apply_pose()', proc(CLIMB, '/mob/living/human/proc/tree_climb_check('))
        self.assertIn('pixel_y = rest_pixel_y()', ANIM)
        # Aloft on a leaning ship the deck's drawn shift comes on top.
        self.assertIn('return tree_climb_pixel_y + (lean ? lean[1][2] : 0)', CLIMB)


if __name__ == '__main__':
    unittest.main()
