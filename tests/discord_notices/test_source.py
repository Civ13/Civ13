"""Offline source checks for the Discord owner notices; no BYOND or network."""
import re
from pathlib import Path
import unittest


ROOT = Path(__file__).resolve().parents[2]


def source(path):
    return (ROOT / path).read_text(encoding='utf-8')


def proc(text, declaration):
    body = text.split(declaration + '\n', 1)[1]
    return re.split(r'\n(?=/)', body, maxsplit=1)[0]


class DiscordNoticeTests(unittest.TestCase):
    def setUp(self):
        self.notices = source('code/modules/webhooks/discord_notices.dm')

    def test_module_is_included_once(self):
        dme = source('civ13.dme')
        self.assertEqual(dme.count('#include "code\\modules\\webhooks\\discord_notices.dm"'), 1)

    def test_only_player_accounts_are_told(self):
        body = proc(self.notices, '/proc/discord_notice_account(owner_key)')
        for guard in ('is_agent_account(account)', 'is_managed_player_account(account)', 'persistence_guest_account(account)'):
            self.assertIn(guard, body)
        self.assertIn('owner_key_account(owner_key)', body)

    def test_payload_is_bounded_and_queued_asynchronously(self):
        body = proc(self.notices, '/proc/discord_notice(owner_key, kind, text, character = null, list/more = null)')
        self.assertIn('if (!webhook_enabled()', body)
        self.assertIn('"text" = copytext(text, 1, DISCORD_NOTICE_TEXT + 1)', body)
        self.assertIn('webhook_send("player_notice", query)', body)
        self.assertIn('webhook_add_region(query)', body)
        self.assertNotIn('world.Export', self.notices)

    def test_notices_never_name_attackers_or_places(self):
        for name in ('discord_notice_death(mob/living/human/H)', 'discord_notice_hurt(mob/living/human/H, damage, damagetype)'):
            body = proc(self.notices, '/proc/' + name)
            self.assertIn('discord_notice_away()', body)
            self.assertNotIn('used_weapon', body)
            self.assertNotIn('get_area', body)
            self.assertNotIn('.x', body)

    def test_hurt_is_throttled_and_ignores_stamina(self):
        body = proc(self.notices, '/proc/discord_notice_hurt(mob/living/human/H, damage, damagetype)')
        self.assertIn('damagetype == HALLOSS', body)
        self.assertIn('DISCORD_NOTICE_HURT_MIN', body)
        self.assertIn('world.time - last < DISCORD_NOTICE_HURT_GAP', body)
        self.assertIn('LAZYINITLIST(discord_notice_hurt_at)', body)
        self.assertRegex(self.notices, r'var/global/list/discord_notice_hurt_at\s*//')

    def test_ai_job_notice_skips_reclaim_and_the_test_job(self):
        body = proc(self.notices, '/proc/discord_notice_ai_job(datum/agent_character/inactive_slot/J, new_status, reason)')
        self.assertIn('new_status == "cancelled"', body)
        self.assertIn('J.action == "gather_flint"', body)

    def test_hooks_are_wired(self):
        death = source('code/game/mob/living/carbon/human/death.dm')
        self.assertIn('discord_notice_death(src)', proc(death, '/mob/living/human/death(gibbed = FALSE)'))
        damage = proc(source('code/game/mob/living/carbon/human/human_damage.dm'), '/mob/living/human/apply_damage(var/damage = FALSE, var/damagetype = BRUTE, var/def_zone = null, var/blocked = FALSE, var/obj/used_weapon = null, var/sharp = FALSE, var/edge = FALSE, var/toxic = FALSE)')
        self.assertLess(damage.index('offline_sleep_protected()'), damage.index('discord_notice_hurt(src, damage, damagetype)'))
        orders = source('code/game/objects/structures/faction_work_orders.dm')
        post = proc(orders, '/obj/structure/noticeboard/proc/work_orders_post(mob/living/human/H, commodity, quantity, denomination, pay, urgent, remote = FALSE)')
        self.assertIn('O.poster_owner = H.persistence_owner_ckey', post)
        deliver = proc(orders, '/obj/structure/noticeboard/proc/work_orders_deliver(mob/living/human/H, id, obj/item/I, list/held_payment)')
        self.assertLess(deliver.index('discord_notice_order_filled(O, work_order_faction)'), deliver.index('qdel(O)'))
        jobs = proc(source('code/modules/agent_control/inactive_slot_jobs.dm'), '/datum/agent_character/inactive_slot/proc/finish_job(new_status, reason)')
        self.assertIn('discord_notice_ai_job(src, new_status, reason)', jobs)
        shutdown = proc(source('code/modules/persistence/shutdown_notice.dm'), '/proc/planned_shutdown_countdown(kind, seconds, reason = null, warn_players = TRUE, cancellable = TRUE, defer_for_vehicle_risk = FALSE)')
        self.assertIn('text2path("/proc/discord_notice_planned_shutdown")', shutdown, 'isolated countdown fixtures build without the notices')

    def test_defines_are_file_local(self):
        for name in ('DISCORD_NOTICE_TEXT', 'DISCORD_NOTICE_HURT_GAP', 'DISCORD_NOTICE_HURT_MIN'):
            self.assertIn('#undef ' + name, self.notices)


if __name__ == '__main__':
    unittest.main()
