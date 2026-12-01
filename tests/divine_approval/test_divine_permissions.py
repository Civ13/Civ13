"""Offline source contract for grant permissions; does not execute DM."""
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]


def read(rel):
    return (ROOT / rel).read_text(encoding='utf-8')


TEXT = read('code/modules/divine/divine_permissions.dm')
COVENANT = read('code/modules/divine/covenant.dm')
APPROVAL = read('code/modules/divine/approval.dm')
PATRON = read('code/modules/admin/verbs/divine_patron.dm')
PAGES = read('code/modules/admin/verbs/divine_permissions.dm')


def body(text, header):
    return text.split(header, 1)[1].split('\n/', 1)[0]


class DivinePermissionsSource(unittest.TestCase):
    def test_included(self):
        dme = read('civ13.dme')
        self.assertIn('#include "code\\modules\\divine\\divine_permissions.dm"', dme)
        self.assertIn('#include "code\\modules\\admin\\verbs\\divine_permissions.dm"', dme)

    def test_globals_are_lazy(self):
        self.assertIn('var/global/list/divine_permissions = null', TEXT)
        self.assertIn('var/global/list/divine_recent_uses = null', TEXT)
        self.assertNotIn('= list(', ''.join(l for l in TEXT.splitlines() if l.startswith('var/global')))

    def test_omen_always_asks_and_rites_follow_the_grant(self):
        mode = body(TEXT, '/mob/living/human/proc/divine_ability_mode(')
        self.assertLess(mode.index('spell == "omen"'), mode.index('divine_policy_catch_up()'))
        self.assertIn('magic_repo_rite_spell(spell) ? "repository" : spell', body(TEXT, '/proc/divine_mode_key('))

    def test_free_use_still_costs_and_is_shown_to_the_god(self):
        free = body(COVENANT, '/proc/divine_use_freely(')
        self.assertIn('divine_begin_vigil(R)', free)
        self.assertIn('R.approve_free()', free)
        self.assertIn('divine_note_free_use(R)', free)
        self.assertIn('divine_dispatch(', free)  # slot, focus and pouch item are charged there
        note = body(TEXT, '/proc/divine_note_free_use(')
        self.assertIn('divine_online_operators(', note)
        self.assertIn('DIVINE_RECENT_USES_MAX', note)

    def test_standing_grant_skips_only_the_operator_check(self):
        approve = body(APPROVAL, '/datum/divine_use_request/proc/approve_free()')
        self.assertIn('current()', approve)
        self.assertIn('free = TRUE', approve)
        consume = body(APPROVAL, '/datum/divine_use_request/proc/consume(')
        self.assertIn('(!free && covenant.operator_key(approver) != approver_ckey)', consume)
        self.assertIn('covenant.deity_id != approved_deity', consume)

    def test_beseech_needs_a_god_online_only_when_asking(self):
        beseech = body(COVENANT, '/mob/living/human/proc/divine_beseech()')
        self.assertIn('if (!operators.len && !free)', beseech)

    def test_policy_rows_are_keyed_by_scope(self):
        self.assertIn('/proc/divine_policy_of(god, scope = "all")', TEXT)
        clean = body(TEXT, '/proc/divine_permissions_clean_row(')
        for who in ('"grants"', '"followers"', '"existing"'):
            self.assertIn(who, clean)
        self.assertIn('account_shared_whole_file("divine_permissions.json"', TEXT)

    def test_existing_followers_catch_up(self):
        catch = body(TEXT, '/mob/living/human/proc/divine_policy_catch_up()')
        self.assertIn('row["who"] != "existing"', catch)
        self.assertIn('divine_policy_version >= row["version"]', catch)

    def test_divine_patron_pages(self):
        for action in ('"Permissions"', '"Permission policy"', '"Recent uses"'):
            self.assertIn(action, PATRON)
        for page in ('/client/proc/divine_follower_permissions(claim)', '/client/proc/divine_edit_policy(claim)',
                     '/client/proc/divine_recent_uses_page(claim)'):
            self.assertIn(page, PAGES)
        self.assertIn('divine_permissions_save()', body(PAGES, '/client/proc/divine_edit_policy('))
        self.assertIn('H.divine_set_mode(spell, mode)', PATRON)
        self.assertIn('H.divine_joined(claim)', PATRON)
        self.assertIn('divine_joined(claim)', body(PATRON, '/mob/living/human/proc/divine_answer_invitation('))

    def test_release_keeps_knowledge(self):
        release = PATRON.split('if ("Release a follower")', 1)[1].split('if ("Permissions")', 1)[0]
        self.assertIn('H.divine_patron = null', release)
        self.assertNotIn('divine_known = null', release)
        self.assertNotIn('forget everything', PATRON)


if __name__ == '__main__':
    unittest.main()
