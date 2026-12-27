"""Real-life parity on persistent worlds: offline seam checks.

On a persistent world no name, faction or account check stands in for a
lock, key or what a character knows (skill civ13-real-life-parity). These
checks keep each identity check gated on real_life_parity_world().
"""
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[2]


def read(path):
    return (ROOT / path).read_text(encoding='utf-8')


def body(text, head):
    start = text.index(head)
    nxt = re.search(r'\n(?=/)', text[start + len(head):])
    return text[start:start + len(head) + (nxt.start() if nxt else len(text))]


PARITY = read('code/game/objects/structures/key_doors/faction_door_parity.dm')
KEY_DOOR = read('code/game/objects/structures/key_doors/key_door.dm')
FITTED = read('code/game/objects/structures/key_doors/fitted_locks.dm')
FITTINGS = read('code/game/objects/structures/door_fittings.dm')
HAZARD = read('code/modules/1713/hazard_knowledge.dm')
MECH = read('code/modules/1713/mechanisms.dm')
GEAR = read('code/modules/1713/cmss13_gear.dm')
PIT = read('code/modules/1713/stone_age_traps.dm')
WINCH = read('code/modules/naval/strait_boom.dm')
STACK = read('code/game/objects/items/stacks/stack.dm')
LIVING = read('code/game/mob/living/living.dm')
DME = read('civ13.dme')


class RealLifeParity(unittest.TestCase):
    def test_parity_world_is_persistence(self):
        self.assertIn('/proc/real_life_parity_world()\n\treturn map && map.persistence', PARITY)
        self.assertIn('faction_door_parity.dm', DME)
        self.assertIn('hazard_knowledge.dm', DME)

    def test_faction_door_membership_only_off_persistent_worlds(self):
        self.assertIn('/obj/structure/simple_door/key_door/faction_door/membership_door()\n\treturn !real_life_parity_world()', PARITY)
        for head in ('/obj/structure/simple_door/key_door/faction_door/door_hand_locked(',
                     '/obj/structure/simple_door/key_door/faction_door/Bumped(',
                     '/obj/structure/simple_door/key_door/faction_door/Crossed(',
                     '/obj/structure/simple_door/key_door/faction_door/attackby('):
            with self.subTest(head=head):
                b = body(KEY_DOOR, head)
                self.assertLess(b.index('membership_door()'), b.index('\n', b.index('membership_door()')) + 1)
                if 'faction_door_admits' in b:
                    self.assertLess(b.index('membership_door()'), b.index('faction_door_admits'))
        b = body(FITTED, '/obj/structure/simple_door/key_door/faction_door/door_locked_against(')
        self.assertLess(b.index('membership_door()'), b.index('faction_door_admits'))
        self.assertIn('istype(D, /obj/structure/simple_door/key_door/faction_door) && !D.membership_door()', FITTED)
        self.assertNotIn('istype(src, /obj/structure/simple_door/key_door/faction_door) || istype(src, /obj/structure/simple_door/blast)', FITTINGS)

    def test_faction_door_gets_a_real_lock_and_keys(self):
        b = body(PARITY, '/obj/structure/simple_door/key_door/faction_door/proc/parity_fit_lock(')
        self.assertIn('/obj/item/fitted_lock/warded', b)
        self.assertIn('host_set_lock(src, L)', b)
        self.assertIn('parity_fit_lock(user, FALSE)', STACK)
        self.assertEqual(STACK.count('faction_override_door.parity_hand_key(H)'), 2)

    def test_old_member_key_only_for_members_before_the_lock(self):
        b = body(PARITY, '/obj/structure/simple_door/key_door/faction_door/proc/parity_old_member_key(')
        self.assertIn('row[1] > parity_lock_fitted_at', b)
        self.assertIn('parity_keyed', b)

    def test_traps_spare_only_who_knows(self):
        for text, head in ((MECH, '/obj/structure/mechanism/pressure_plate/proc/is_friend('),
                           (GEAR, '/obj/structure/tripwire_alarm/proc/is_friend('),
                           (PIT, '/obj/structure/stone_age_trap/pit/proc/knows_pit(')):
            with self.subTest(head=head):
                b = body(text, head)
                gate = b.index('if (real_life_parity_world())')
                self.assertIn("return hazard_known(H)", b[gate:gate + 140])
                for identity in ('real_name', 'civilization', 'answers_to_name', 'pit_side_of'):
                    if identity in b:
                        self.assertLess(gate, b.index(identity))
        self.assertIn('P.hazard_set_by(user)', MECH)
        self.assertIn('A.hazard_set_by(user)', GEAR)
        self.assertIn('hazard_set_by(user)', PIT)

    def test_pointing_shows_known_traps(self):
        self.assertIn('point_out_hazards(A)', body(LIVING, '/mob/living/pointed('))
        b = body(HAZARD, '/mob/living/proc/point_out_hazards(')
        self.assertIn('S.hazard_known(src)', b)
        self.assertIn('trapdoor_cover_knows(D, src)', b)

    def test_winch_works_by_its_key(self):
        b = body(WINCH, '/obj/structure/strait_winch/proc/owns(')
        gate = b.index('if (real_life_parity_world())')
        self.assertLess(gate, b.index('owner_ckey'))
        self.assertIn('K.check_user(H)', b)
        b = body(WINCH, '/obj/structure/strait_winch/proc/lay_refusal(')
        self.assertLess(b.index('real_life_parity_world()'), b.index('owner_ckey'))

    def test_mooring_and_train_door_by_key_and_combination(self):
        moor = read('code/modules/naval/floating_homes.dm')
        b = body(moor, '/proc/mooring_take_up(')
        self.assertLess(b.index('real_life_parity_world()'), b.index('owner_ckey'))
        self.assertIn('B.mooring_key_held(H)', b)
        self.assertIn('TOOL_WIRECUTTER', b)
        train = read('code/modules/persistence/party_train.dm')
        self.assertIn('/obj/structure/simple_door/party_train/proc/party_door()\n\treturn !real_life_parity_world()', train)
        b = body(train, '/obj/structure/simple_door/party_train/canOpen(')
        self.assertLess(b.index('party_door()'), b.index('party_member(user)'))
        self.assertIn('/obj/item/fitted_lock/combination', body(train, '/obj/structure/simple_door/party_train/proc/parity_fit_lock('))
        self.assertIn('(istype(D, /obj/structure/simple_door/party_train) && !real_life_parity_world())', FITTED)

    def test_skill_is_listed(self):
        self.assertTrue((ROOT / '.agents/skills/civ13-real-life-parity/SKILL.md').is_file())
        self.assertTrue((ROOT / '.claude/skills/civ13-real-life-parity/SKILL.md').is_file())
        self.assertIn('.agents/skills/civ13-real-life-parity/SKILL.md', read('AGENTS.md'))

    def test_offering_box_and_lock_crafting_respect_parity(self):
        houses = read('code/game/mob/groups/faith_houses.dm')
        self.assertIn('/obj/structure/faith_offering_box/proc/offering_box_membership_gate()\n\treturn !real_life_parity_world()', houses)
        hand = body(houses, '/obj/structure/faith_offering_box/attack_hand(')
        self.assertLess(hand.index('lock_hand_access(src, user)'), hand.index('offering_box_membership_gate()'))
        self.assertEqual(STACK.count('!real_life_parity_world() && H.faction_text == INDIANS'), 2)
        self.assertNotIn('if (H.faction_text == INDIANS)', STACK)


if __name__ == '__main__':
    unittest.main()
