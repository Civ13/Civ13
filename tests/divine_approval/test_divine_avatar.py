"""Source contracts: avatars and defiler marks (staff gods plan PR 4). Never launches BYOND.

Native evidence: python3 tests/ecology_spawning/run_linux.py . tests/divine_approval/divine_avatar_probe.dm 300
"""
from pathlib import Path
import json
import unittest

ROOT = Path(__file__).resolve().parents[2]


def read(path):
    return (ROOT / path).read_text(encoding='utf-8')


AVATAR = read('code/modules/divine/divine_avatar.dm')
BALANCE = json.loads(read('config/god_balance.json'))


def body(text, path):
    return text.split(path, 1)[1].split('\n/', 1)[0]


class DivineAvatarSources(unittest.TestCase):
    def test_built_hidden_and_lazy(self):
        self.assertIn('#include "code\\modules\\divine\\divine_avatar.dm"', read('civ13.dme'))
        self.assertIn('Hidden mechanic: keep it', AVATAR)
        self.assertIn('var/global/list/divine_avatars = null', AVATAR)
        self.assertIn('/mob/observer/ghost/proc/divine_take_avatar, // divine_avatar.dm', read('code/modules/divine/divine_sight.dm'))

    def test_balance(self):
        self.assertEqual(BALANCE['avatar_cost'], 300)
        self.assertEqual(BALANCE['avatar_hours'], 1)
        self.assertEqual(BALANCE['avatar_slain_bar_hours'], 24)
        self.assertEqual(BALANCE['defiler_mark_days'], 14)
        self.assertTrue(BALANCE['enabled']['avatar'])

    def test_taking_one_is_checked_paid_and_logged(self):
        take = body(AVATAR, '/mob/observer/ghost/proc/divine_take_avatar()')
        self.assertIn('divine_allowed()', take)
        self.assertIn('divine_avatar_refusal(god, T)', take)
        self.assertIn('pantheon_daily_use(god, "avatar", 1)', take)
        self.assertIn('divine_reserve_spend(god, cost, ckey, "took an avatar"', take)
        refusal = body(AVATAR, '/proc/divine_avatar_refusal(')
        for needle in ('magic_access_applies()', 'god_feature_enabled("avatar")', 'pantheon_god_awake(god)',
                       'divine_avatar_of(god)', 'divine_avatar_barred_until(god)', 'divine_holy_ground(god, T)'):
            self.assertIn(needle, refusal)

    def test_never_saved_and_never_dies(self):
        rooms = body(read('code/modules/1713/practice_rooms.dm'), '/proc/practice_rooms_close_for_save()')
        self.assertTrue(rooms.lstrip().startswith('divine_avatars_dismiss_for_save()'))
        self.assertIn('kind == "save" && !practice_rooms_close_for_save()', read('code/modules/persistence/functions.dm'))
        self.assertIn('if (divine_avatar_god)', body(read('code/modules/divine/magic_access.dm'), '/mob/living/human/proc/magic_allowed()'))
        death = body(read('code/game/mob/living/carbon/human/death.dm'), '/mob/living/human/death(')
        self.assertLess(death.index('divine_avatar_slain()'), death.index('taboo_on_death(src)'))
        self.assertLess(death.index('divine_avatar_slain()'), death.index('death_legacy_note(src, gibbed)'))

    def test_ending_drops_everything(self):
        end = body(AVATAR, '/mob/living/human/proc/divine_avatar_end(why)')
        self.assertIn('get_equipped_items(TRUE)', end)
        self.assertIn('drop_from_inventory(I, T, TRUE)', end)
        self.assertIn('qdel(src)', end)
        self.assertIn('divine_sight_start(entry)', end)

    def test_avatar_exit_never_escalates_admin_ghost(self):
        make = body(AVATAR, '/proc/divine_avatar_make(')
        self.assertIn('H.divine_avatar_was_admin_ghost = G.admin_ghosted && divine_staff_client(G.client)', make)
        end = body(AVATAR, '/mob/living/human/proc/divine_avatar_end(why)')
        self.assertNotIn('N.admin_ghosted = TRUE', end)
        self.assertIn('N.admin_ghosted = divine_avatar_was_admin_ghost && divine_staff_client(N.client)', end)
        stop = body(read('code/modules/divine/divine_sight.dm'), '/mob/observer/ghost/proc/divine_sight_stop()')
        self.assertIn('if (admin_ghosted && !divine_staff_client(client))', stop)
        self.assertIn('admin_ghosted = FALSE', stop)

    def test_avatar_preserves_mind_on_gib_crush_and_disconnect(self):
        death_src = read('code/game/mob/living/carbon/human/death.dm')
        gib = body(death_src, '/mob/living/human/gib()')
        crush = body(death_src, '/mob/living/human/crush()')
        self.assertLess(gib.index('divine_avatar_slain()'), gib.index('ghostize()'))
        self.assertIn('divine_avatar_slain()', crush)
        logout = body(read('code/modules/divine/covenant.dm'), '/mob/living/human/Logout()')
        self.assertIn('divine_avatar_logout()', logout)
        self.assertIn('divine_avatar_end("disconnect")', body(AVATAR, '/mob/living/human/proc/divine_avatar_logout()'))

    def test_marks_travel(self):
        travel = read('code/modules/persistence/region_travel_faith.dm')
        self.assertIn('D["marks"] = divine_marks', travel)
        self.assertIn('divine_marks_clean(D["marks"])', travel)
        self.assertIn('divine_marks = D["marks"]', travel)
        self.assertIn('H.divine_marked_by(god)', read('code/modules/divine/divine_favour.dm'))


    def test_chosen_look(self):
        look = read('code/modules/divine/divine_avatar_look.dm')
        self.assertIn('H.divine_apply_look(god)', body(AVATAR, '/proc/divine_avatar_make('))
        self.assertIn('divine_look_clean(row["look"])', read('code/modules/divine/pantheon.dm'))
        clean = body(look, '/proc/divine_look_clean(')
        self.assertIn('hair_styles_list[look["hair"]]', clean)  # only the game's own styles, no new art
        self.assertIn('facial_hair_styles_list[look["beard"]]', clean)
        self.assertNotIn('icon(', look)
        self.assertNotIn('input(', look)  # menus live under admin/verbs
        self.assertIn('pantheon_look_menu(god)', read('code/modules/admin/verbs/pantheon.dm'))

    def test_touch_and_mortal_affairs(self):
        touch = read('code/modules/divine/divine_avatar_touch.dm')
        self.assertIn('#include "code\\modules\\divine\\divine_avatar_touch.dm"', read('civ13.dme'))
        self.assertTrue(BALANCE['enabled']['avatar_touch'])
        refusal = body(touch, '/mob/living/human/proc/divine_touch_refusal(')
        for needle in ('magic_access_applies()', 'god_feature_enabled("avatar_touch")', 'pantheon_god_awake(god)',
                       'within_reach(src, H)', 'divine_person_refusal(H, player_ckey)', '"touch_daily"', 'divine_touch_cost(god, kind)'):
            self.assertIn(needle, refusal)
        self.assertIn('divine_avatar_act_m(god)', body(read('code/modules/divine/divine_domains.dm'), '/proc/divine_act_cost('))
        # No faction or house, so no rank, office, seat or jury place; and no vote.
        self.assertIn('H.faction_barred = ', body(AVATAR, '/proc/divine_avatar_make('))
        member = read('code/game/mob/groups/faction_membership.dm')
        self.assertIn('if (faction_barred)', body(member, '/mob/living/human/proc/faction_enrollment_block('))
        self.assertIn('H.faction_barred', body(read('code/game/mob/groups/faction_houses.dm'), '/proc/faction_house_key('))
        self.assertIn('faction_barred', body(read('code/game/mob/groups/factions.dm'), '/mob/living/human/proc/create_faction()'))
        self.assertIn('faction_barred', body(read('code/game/mob/groups/colony_charter.dm'), '/obj/structure/colony_charter/proc/plant_block('))
        self.assertIn('divine_avatar_voteless(usr)', read('code/datums/vote.dm'))
        self.assertIn('divine_avatar_voteless(user)', read('code/modules/1713/voting.dm'))


if __name__ == '__main__':
    unittest.main()
