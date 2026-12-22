"""Source contracts: the God role - players who play a god with no staff rights. Never launches BYOND.

Native evidence: python3 tests/ecology_spawning/run_linux.py . tests/divine_approval/divine_god_role_probe.dm 300
"""
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]


def read(path):
    return (ROOT / path).read_text(encoding='utf-8')


ROLE = read('code/modules/divine/divine_god_role.dm')
RANKS = read('code/modules/admin/admin_ranks.dm')
TOPIC = read('code/modules/admin/topic.dm')
PATRON = read('code/modules/admin/verbs/divine_patron.dm')
PANTHEON_MENU = read('code/modules/admin/verbs/pantheon.dm')
SIGHT = read('code/modules/divine/divine_sight.dm')


def body(text, path):
    return text.split(path, 1)[1].split('\n/', 1)[0]


class GodRoleSources(unittest.TestCase):
    def test_built_hidden_and_lazy(self):
        self.assertIn('#include "code\\modules\\divine\\divine_god_role.dm"', read('civ13.dme'))
        self.assertIn('Hidden mechanic: keep it out', ROLE)
        self.assertIn('var/global/list/divine_god_role = null', ROLE)
        self.assertIn('var/global/datum/divine_god_links/divine_god_links_datum = null', ROLE)
        self.assertIn('#define DIVINE_GOD_RANK "God"', read('code/__defines/admin.dm'))

    def test_rank_has_no_rights(self):
        lines = [l.strip() for l in read('config/admin_ranks.txt').splitlines() if l.strip() and not l.startswith('#')]
        self.assertIn('God', lines)  # no keywords: rights 0
        loader = body(RANKS, '/proc/load_admins(')
        self.assertIn('divine_god_role_reset()', loader)
        god = loader.split('if (rank == DIVINE_GOD_RANK)', 1)[1].split('var/rights', 1)[0]
        self.assertIn('divine_god_role_add(ckey)', god)
        self.assertIn('continue', god)  # never reaches new/datum/admins
        self.assertLess(loader.index('if (rank == DIVINE_GOD_RANK)'), loader.index('new/datum/admins('))
        self.assertIn('divine_god_role_refresh_clients()', loader)
        self.assertIn('divine_god_role_verbs()', read('code/modules/client/client_procs.dm'))

    def test_permissions_panel(self):
        rank = TOPIC.split('else if (task == "rank")', 1)[1].split('else if (task == "permissions")', 1)[0]
        god = rank.split('if (new_rank == DIVINE_GOD_RANK)', 1)[1].split('\t\t\telse\n', 1)[0]
        self.assertIn('admin_datums -= adm_ckey', god)
        self.assertIn('G.holder.disassociate()', god)
        self.assertIn('G.deadmin_holder = null', god)
        self.assertNotIn('new /datum/admins', god)
        self.assertIn('divine_god_role_remove(adm_ckey)', rank)
        remove = TOPIC.split('if (task == "remove")', 1)[1].split('else if (task == "rank")', 1)[0]
        self.assertIn('divine_god_role_remove(adm_ckey)', remove)
        self.assertIn('for (var/god_ckey in divine_god_role)', read('code/modules/admin/permissionverbs/permissionedit.dm'))

    def test_rights_helper(self):
        staff = body(ROLE, '/proc/divine_staff_client(')
        self.assertIn('C.holder.rights & R_ADMIN', staff)
        allowed = body(ROLE, '/proc/divine_client_allowed(')
        self.assertIn('divine_staff_client(C)', allowed)
        self.assertIn('divine_god_role_has(C.ckey)', allowed)
        rights = body(ROLE, '/proc/divine_rights(')
        self.assertIn('P.has_rights(R_ADMIN)', rights)
        verbs = body(ROLE, '/client/proc/divine_god_role_verbs()')
        self.assertIn('/client/proc/cmd_admin_divine_patron', verbs)
        self.assertIn('/client/proc/divine_sight', verbs)
        self.assertEqual(verbs.count('/client/proc/'), 2)  # nothing else

    def test_staff_only_tools_stay_staff_only(self):
        for path, proc in (('code/modules/admin/verbs/divine_repositories.dm', None),
                           ('code/modules/admin/verbs/divine_book.dm', None)):
            self.assertNotIn('divine_rights(', read(path))
        self.assertIn('check_rights(R_ADMIN)', body(PATRON, '/client/proc/divine_heteromorph_menu()'))
        self.assertIn('check_rights(R_ADMIN)', body(read('code/modules/admin/verbs/taboo_admin.dm'), '/client/proc/taboo_list_stained()'))
        edit = body(read('code/modules/divine/identity.dm'), '/client/proc/divine_edit_identity()')
        self.assertIn('check_rights(R_ADMIN)', edit)  # God-role players can't rename their god
        tools = body(read('code/modules/divine/god_window.dm'), '/proc/god_window_tools(')
        staff = tools.split('if ("staff")', 1)[1]
        self.assertIn('return staff ? list(', staff)
        for item in ('"Set my divine name"', '"Tend repositories"', '"List the stained"', '"Heteromorph forms"', '"Offerings of the self"'):
            self.assertEqual(tools.count(item), 1)
            self.assertIn(item, staff)

    def test_god_role_sees_only_its_own_god(self):
        menu = body(PANTHEON_MENU, '/client/proc/pantheon_menu()')
        self.assertIn('staff ? list("List the pantheon", "Divine log") : list("Divine log")', menu)
        self.assertIn('if (staff || key == god)', menu)
        self.assertIn('divine_log_line(row, staff)', menu)
        give = body(PANTHEON_MENU, '/client/proc/pantheon_give_god_player()')
        self.assertIn('check_rights(R_PERMISSIONS)', give)
        self.assertIn('divine_god_role_has(who)', give)
        data = body(SIGHT, '/mob/observer/ghost/proc/divine_panel_data()')
        self.assertIn('if (!staff || !P.current())', data)
        self.assertIn('staff ? spirit_binding(who) : null', data)
        self.assertIn('if (staff)\n\t\t.["actions"] += list(list("label" = "Admin Map"', data)
        verb = body(SIGHT, '/client/proc/divine_sight()')
        self.assertIn('divine_god_role_ghost()', verb)
        self.assertLess(verb.index('divine_staff_client(src)'), verb.index('admin_ghost()'))

    def test_no_keys_or_karma_for_god_role(self):
        admit = body(PATRON, '/client/proc/magic_access_admit(')
        self.assertIn('divine_staff_client(src) ? " ([length(key)', admit)
        who = body(ROLE, '/client/proc/divine_who(')
        self.assertIn('divine_staff_client(src)', who)
        self.assertIn('divine_staff_client(src)', body(ROLE, '/client/proc/divine_karma_badge('))
        prayer = body(ROLE, '/proc/divine_god_prayer_text(')
        self.assertNotIn('ckey', prayer)
        self.assertNotIn('_src_=holder', prayer)
        alert = body(read('code/modules/divine/covenant.dm'), '/proc/divine_alert_text(')
        self.assertIn('var/staff = divine_staff_client(C)', alert)
        self.assertIn('if (staff)\n\t\ttext += " | <a href=\'?_src_=holder;adminplayerobservefollow', alert)
        self.assertIn('divine_god_prayer_text(src, deity_label, answer_kind, msg)', read('code/game/mob/pray.dm'))
        self.assertIn('divine_who(H)', body(PATRON, '/client/proc/divine_pick_human('))

    def test_god_notices_and_pages_hide_keys(self):
        # Every line a god's own player reads names the character; keys are for staff.
        divine = 'code/modules/divine/'
        verbs = 'code/modules/admin/verbs/'
        self.assertIn('[C.divine_who(src)] has renounced', read(divine + 'arcane_apostate.dm'))
        self.assertIn('lines += "[divine_who(H)]', body(read(divine + 'arcane_apostate.dm'), '/client/proc/arcane_list_apostates('))
        self.assertIn('[C.divine_who(src)] [text]', read(divine + 'taboo_stain.dm'))
        self.assertIn('[C.divine_who(src)] has taken', read(divine + 'taboo_thresholds.dm'))
        note = body(read(divine + 'divine_permissions.dm'), '/proc/divine_note_free_use(')
        self.assertIn('divine_staff_client(C) ? staff_line : god_line', note)
        for line in note.splitlines():
            if 'god_line' in line and 'staff_line' not in line:
                self.assertNotIn('ckey', line)
        self.assertIn('divine_staff_client(src) ? "staff" : "god"', read(verbs + 'divine_permissions.dm'))
        self.assertIn('divine_staff_client(src) ? " ([C["account"]])" : ""', read(verbs + 'divine_trials.dm'))
        self.assertIn('divine_staff_client(src) ? " ([key])" : ""', PATRON)

    def test_pray_list_keeps_names(self):
        choices = body(read('code/modules/divine/identity.dm'), '/proc/divine_god_choices()')
        self.assertIn('sorted[label] = .[label]', choices)  # sortList drops merged values

    def test_probe_registered(self):
        select = read('scripts/select-ci.py')
        self.assertIn("'tests/divine_approval/test_divine_god_role.py'", select)
        self.assertIn("'tests/divine_approval/divine_god_role_probe.dm'", select)
        self.assertIn("'tests/divine_approval/test_divine_god_role.py'", read('scripts/ci_baseline.py'))


if __name__ == '__main__':
    unittest.main()
