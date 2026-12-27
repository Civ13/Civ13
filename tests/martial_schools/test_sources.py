"""Martial schools: offline seam checks.

The native probe (probe.dm, run.py) checks choosing, ranks, forms, practice and
travel in a real build. These checks keep the wiring it cannot reach: the era
coverage of the school list against the research tree, the rank defines, the
include and the region travel hooks.
"""
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[2]


def read(path):
    return (ROOT / path).read_text(encoding='utf-8-sig')


LEARNING = read('code/modules/research_tree/learning_by_doing.dm')
SOURCE = read('code/modules/1713/martial_arts/martial_schools.dm')
NODES = read('code/modules/research_tree/research_node.dm')
DEFINES = read('code/__defines/martial.dm')
TRAVEL = read('code/modules/persistence/region_travel.dm')
MOVES = read('code/modules/1713/martial_arts/martial_moves.dm')
GRAB = read('code/game/mob/grab.dm')
LIVING = read('code/game/mob/living/living.dm')
MIND = read('code/datums/mind.dm')
TRAINING = read('code/modules/1713/martial_arts/martial_training.dm')
RECIPES = read('config/crafting/material_recipes_global.txt')
ATTACK = read('code/game/mob/living/carbon/human/human_attackhand.dm')
CONDITIONING = read('code/modules/1713/martial_arts/hand_conditioning.dm')
DME = read('civ13.dme')
WEAPONS = read('code/modules/1713/martial_arts/martial_weapons.dm')
REACTIONS = read('code/game/mob/combat_reactions.dm')
ITEM_ATTACK = read('code/_onclick/item_attack.dm')
GUN = read('code/modules/projectiles/gun.dm')
BOW = read('code/modules/1713/weapons/guns/bow.dm')
SETUP = read('code/modules/1713/martial_arts/martial_setup.dm')
PREFS = read('code/modules/client/preferencesSQLite/preferences.dm')
PREFS_SAVE = read('code/modules/client/preferencesSQLite/preferences_saving&loading&del.dm')
SETUP_UI = read('code/modules/client/preferencesSQLite/character_setup_ui.dm')
NEW_PLAYER = read('code/game/mob/new_player/new_player.dm')

SCHOOL = re.compile(r'^\t"(\w+)" = list\("([^"]+)", (\d), "(\w+)", "[^"]+"\)', re.M)


class Schools(unittest.TestCase):
    def setUp(self):
        self.schools = SCHOOL.findall(SOURCE)

    def test_every_era_opens_a_school(self):
        self.assertEqual(len(self.schools), 19)
        self.assertEqual({int(era) for _, _, era, _ in self.schools}, set(range(10)))

    def test_each_school_has_its_node_in_its_era(self):
        for school_id, name, era, node in self.schools:
            m = re.search(r'research_node\("%s", "%s", "Military", \d+, \d+, RESEARCH_MODE_ANALYSIS, '
                          r'list\("martial_disciplines"\), (\d)\)' % (node, re.escape(name)), NODES)
            self.assertTrue(m, school_id)
            self.assertEqual(m[1], era, school_id)

    def test_schools_never_retire_and_weapons_stay_out_of_the_framework(self):
        # Minimum era only: nothing in the file closes a school later.
        self.assertNotIn('ordinal_age', SOURCE)
        self.assertNotIn('ordinal_age', WEAPONS)
        # The school framework names no weapon; martial_weapons.dm does.
        self.assertNotIn('/obj/item/weapon', SOURCE)

    def test_school_picker_keeps_confirmation_and_revalidates_both_replies(self):
        verb = SOURCE.split('/mob/living/human/verb/choose_martial_school()', 1)[1].split('// --- Forms', 1)[0]
        pick = verb.index('picked = pick_option(')
        confirm = verb.index('player_alert(', pick)
        apply = verb.index('set_martial_school(picked)', confirm)
        self.assertIn('martial_school_choice_live(chooser, had_client, current_school, current_lock)', verb[pick:confirm])
        self.assertIn('martial_school_choice_live(chooser, had_client, current_school, current_lock)', verb[confirm:apply])
        self.assertIn('!martial_school_known(picked)', verb[confirm:apply])
        live = SOURCE.split('/mob/living/human/proc/martial_school_choice_live(', 1)[1].split('\n\n', 1)[0]
        for check in ('stat != DEAD', 'client == chooser', 'martial_school == current_school', 'martial_school_lock == current_lock'):
            self.assertIn(check, live)


class Training(unittest.TestCase):
    def test_gear_recipes_and_research(self):
        for material, name, path, node in (
                ('leather', 'heavy bag', '/obj/structure/martial_gear/heavy_bag', 'martial_disciplines'),
                ('wood', 'wooden dummy', '/obj/structure/martial_gear/wooden_dummy', 'school_wing_chun'),
                ('leather', 'wrestling mat', '/obj/structure/martial_gear/wrestling_mat', 'school_grappling')):
            self.assertRegex(RECIPES, r'RECIPE: /material/%s/,%s,%s,\d+,\d+,1,1,sports,' % (material, name, path))
            self.assertIn('"%s" = "%s",' % (path, node), NODES)

    def test_company_multipliers(self):
        for name, value in (('PARTNER', '1.5'), ('MASTER', '2'), ('SPARRING', '2.5')):
            self.assertIn('#define MARTIAL_%s_MULT %s' % (name, value), TRAINING)
        # The Master bonuses are behind the verified soft whitelist.
        self.assertIn('account_verified(other.ckey)', TRAINING)
        self.assertIn('amount *= martial_training_mult(sparring)', SOURCE)
        self.assertIn('H.practice_unarmed(0.5, src)', ATTACK)
        self.assertIn('martial_practice(amount / 2, sparring)', CONDITIONING)

    def test_training_defines_are_undefined(self):
        for name in re.findall(r'^#define (\w+)', TRAINING, re.M):
            self.assertIn('#undef %s' % name, TRAINING)
        self.assertIn('#include "code\\modules\\1713\\martial_arts\\martial_training.dm"', DME)


class Moves(unittest.TestCase):
    def test_every_school_has_moves_or_a_weapon(self):
        weapons = 0
        for school_id, _, _, _ in SCHOOL.findall(SOURCE):
            in_moves = 'if ("%s")' % school_id in MOVES
            in_weapons = 'if ("%s")' % school_id in WEAPONS
            self.assertTrue(in_moves != in_weapons, school_id)
            weapons += in_weapons
        self.assertEqual(weapons, 7)

    def test_moves_ride_the_normal_paths(self):
        self.assertIn('real_damage *= H.martial_punch_mult(hit_zone)', ATTACK)
        self.assertIn('ratio *= martial_grapple_edge(assailant, affecting)', GRAB)
        self.assertEqual(LIVING.count('martial_grapple_edge(src, G.assailant)'), 2)
        self.assertIn('#include "code\\modules\\1713\\martial_arts\\martial_moves.dm"', DME)

    def test_old_ss13_arts_are_retired(self):
        for name in ('_martial', 'boxing', 'kravmaga', 'sleepingcarp', 'wrestling'):
            self.assertFalse((ROOT / ('code/modules/1713/martial_arts/%s.dm' % name)).exists(), name)
            self.assertNotIn('martial_arts\\%s.dm' % name, DME)
        self.assertNotIn('martial_art', MIND)
        self.assertNotIn('mind.martial_art', ATTACK)

    def test_no_new_global_initialisers(self):
        # The world's global initialiser is at the compiler's size limit.
        self.assertNotRegex(MOVES, r'(?m)^var/global/')
        self.assertEqual(len(re.findall(r'(?m)^var/global/', SOURCE)), 1)

    def test_fight_gains_are_capped_and_mastery_pays_once(self):
        self.assertIn('var/fight = sparring && sparring != src && !martial_teacher_ok(sparring)', SOURCE)
        self.assertIn('amount = min(amount, martial_fight_room())', SOURCE)
        self.assertIn('note_martial_mastery(MARTIAL_MASTERY_LEVELS)', SOURCE)
        self.assertIn('skill_mastery_key("military", "school")', LEARNING)


class Wiring(unittest.TestCase):
    def test_rank_defines(self):
        for i, rank in enumerate(('NONE', 'NOVICE', 'STUDENT', 'ADEPT', 'MASTER')):
            self.assertIn('#define MARTIAL_RANK_%s %d' % (rank, i), DEFINES)

    def test_included(self):
        self.assertIn('#include "code\\__defines\\martial.dm"', DME)
        self.assertIn('#include "code\\modules\\1713\\martial_arts\\martial_schools.dm"', DME)

    def test_rank_api_for_the_reaction_engine(self):
        self.assertIn('/mob/living/human/proc/martial_rank(school_id)', SOURCE)
        self.assertRegex(SOURCE, r'\n\tvar/martial_school = null')

    def test_solo_training_and_practice_hooks(self):
        self.assertIn('verb/practise_martial_forms_verb()', SOURCE)
        
    def test_travel_hooks(self):
        self.assertIn('P["martial"] = martial', TRAVEL)
        self.assertIn('!martial_travel_valid(P["martial"])', TRAVEL)
        self.assertIn('H.martial_travel_restore(P["martial"])', TRAVEL)

    def test_file_local_defines_are_undefined(self):
        for name in re.findall(r'^#define (\w+)', SOURCE, re.M):
            self.assertIn('#undef %s' % name, SOURCE)


class WeaponSchools(unittest.TestCase):
    def test_hooks_on_the_normal_attack_paths(self):
        self.assertIn('power *= martial_weapon_hit(user, src, target)', ITEM_ATTACK)
        self.assertEqual(GUN.count('var/dmg = martial_bayonet_damage(user, src, L, '), 1)
        self.assertIn('L.apply_damage(dmg, BRUTE, zone, sharp = TRUE, used_weapon = a)', GUN)
        self.assertIn('accuracy_mod * martial_weapon_mult(user, src)', BOW)
        self.assertIn('#include "code\\modules\\1713\\martial_arts\\martial_weapons.dm"', DME)

    def test_reflex_and_training_rules(self):
        self.assertIn('return "weapon_parry"', REACTIONS)
        self.assertIn('martial_reflex_hands_ok()', REACTIONS)
        self.assertIn('if (!martial_school_weapon(martial_school))\n\t\tmartial_practice(amount / 2, sparring)', CONDITIONING)
        self.assertIn('H.drill_martial_gear(src, I)', TRAINING)
        self.assertNotRegex(WEAPONS, r'(?m)^var/')


class CharacterSetup(unittest.TestCase):
    def test_pick_is_saved_and_reaches_the_new_body(self):
        self.assertIn('var/martial_school = "none"', PREFS)
        self.assertIn('"birth_chart", "martial_school")', PREFS_SAVE)
        self.assertIn('character.martial_school_wish = martial_setup_choice_valid(martial_school)', PREFS)
        self.assertIn('new_character.apply_martial_school_wish()', NEW_PLAYER)

    def test_setup_window_wiring(self):
        self.assertIn('"martial_school", "verify_discord")', SETUP_UI)
        self.assertIn('data["martial"] = martial_setup_data(user)', SETUP_UI)
        self.assertIn('setup_martial_school(value)', SETUP_UI)
        self.assertIn('#include "code\\modules\\1713\\martial_arts\\martial_setup.dm"', DME)

    def test_birth_pick_respects_era_and_saves(self):
        self.assertIn('era <= martial_setup_era()', SETUP)
        self.assertIn('persistence_restored', SETUP)
        self.assertIn('/mob/living/human/var/tmp/martial_school_wish', SETUP)
        self.assertNotRegex(SETUP, r'(?m)^var/')


if __name__ == '__main__':
    unittest.main()
