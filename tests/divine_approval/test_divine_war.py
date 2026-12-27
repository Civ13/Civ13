"""Source contracts: holy wars, defiler marks and the restore rite (staff gods plan PR 6). Never launches BYOND.

Native evidence: python3 tests/ecology_spawning/run_linux.py . tests/divine_approval/divine_war_probe.dm 300
"""
from pathlib import Path
import json
import unittest

ROOT = Path(__file__).resolve().parents[2]


def read(path):
    return (ROOT / path).read_text(encoding='utf-8')


WAR = read('code/modules/divine/divine_holy_war.dm')
MENU = read('code/modules/admin/verbs/divine_holy_war.dm')
BALANCE = json.loads(read('config/god_balance.json'))


def body(text, path):
    return text.split(path, 1)[1].split('\n/', 1)[0]


class DivineWarSources(unittest.TestCase):
    def test_built_and_hidden(self):
        dme = read('civ13.dme')
        self.assertIn('#include "code\\modules\\divine\\divine_holy_war.dm"', dme)
        self.assertIn('#include "code\\modules\\admin\\verbs\\divine_holy_war.dm"', dme)
        self.assertIn('Hidden mechanic: keep it', WAR)
        self.assertNotIn('var/global/list', WAR)
        self.assertNotIn('/mob/living/human/verb/', WAR)
        self.assertIn("icon = 'icons/obj/blast_quarry.dmi'", WAR)  # reused art

    def test_balance(self):
        self.assertEqual(BALANCE['war_days'], 7)
        self.assertEqual(BALANCE['war_pause_days'], 14)
        self.assertEqual(BALANCE['war_bonus_days'], 30)
        self.assertEqual(BALANCE['war_spoils'], 0.1)
        self.assertEqual(BALANCE['restore_offering'], 10)
        self.assertTrue(BALANCE['enabled']['holy_war'])

    def test_declaring_limits(self):
        refusal = body(WAR, '/proc/divine_war_refusal(')
        for needle in ('god_feature_enabled("holy_war")', 'pantheon_relation(god, foe) != "rival"', 'divine_war_of(god) || divine_war_of(foe)', 'war_pause_days'):
            self.assertIn(needle, refusal)
        declare = body(WAR, '/proc/divine_war_declare(')
        self.assertIn('clamp(round(days), 1, god_balance_num("war_days", 7))', declare)
        self.assertIn('divine_log_add(', declare)

    def test_outcome(self):
        end = body(WAR, '/proc/divine_war_end(')
        self.assertIn('pantheon_set_feud(', end)
        self.assertIn('divine_reserve_move(loser, winner', end)
        self.assertIn('war_bonus_until', end)
        self.assertIn('divine_war_might_bonus(god)', read('code/modules/divine/god_might.dm'))

    def test_hooks(self):
        temples = body(read('code/modules/divine/faith_temples.dm'), '/obj/structure/altar/proc/faith_altar_broken(')
        self.assertLess(temples.index('divine_altar_broken(user)'), temples.index('taboo_record_act(user, "desecrate_altar"'))
        self.assertIn('if (!excused && istype(user)', temples)
        theft = read('code/modules/divine/repository_theft.dm')
        self.assertIn('var/at_war = divine_war_draw(god, victim, amount)', theft)
        self.assertIn('else if (repo_theft_taboo(god, victim))', theft)
        self.assertIn('if (!divine_in_challenge())', read('code/game/mob/living/carbon/human/death.dm'))
        self.assertIn('divine_marks_examine(viewer)', read('code/modules/divine/divine_favour.dm'))
        self.assertIn('divine_challenge_refresh_verbs(champion)', read('code/modules/divine/divine_trials.dm'))

    def test_restore_rite(self):
        restore = body(WAR, '/mob/living/human/proc/divine_restore(')
        self.assertIn('religion != R.ruin_religion', restore)
        self.assertIn('restore_offering', restore)
        self.assertIn('do_after(src, DIVINE_RESTORE_TIME, R)', restore)
        self.assertIn('ispath(path, /obj/structure/altar)', restore)

    def test_menu_is_staff_and_claim_checked(self):
        menu = body(MENU, '/client/proc/divine_holy_war_menu(')
        self.assertIn('divine_rights()', menu)
        self.assertIn('divine_claim_of(src) != god', menu)
        self.assertIn('"Holy war"', read('code/modules/admin/verbs/divine_patron.dm'))

    def test_war_notices_iterate_clients_directly(self):
        tell = body(WAR, '/proc/divine_war_tell_gods(')
        self.assertIn('for (var/client/C in divine_staff_for(god))', tell)
        self.assertNotIn('directory[who]', tell)
        self.assertIn('/proc/divine_war_drop_ally(', WAR)


if __name__ == '__main__':
    unittest.main()
