"""Offline source contracts for admin help tickets (ahelp_tickets.dm): every
adminhelp, mentorhelp and staff-player PM joins one ticket per player, each
change goes to CivilizationBot as a "ticket" webhook, and Discord closes
tickets through SQL/discord2ticket.txt. The tickets are the shared core's.
In a running world: python3 tests/ecology_spawning/run_linux.py . tests/ahelp_tickets/probe.dm 300
"""
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / 'code/modules/admin/verbs/ahelp_tickets.dm'
CORE = ROOT / 'core/core/modules/discord/discord_tickets.dm'


def proc(text, name):
    start = text.index(name)
    end = text.find('\n/', start + 1)
    return text[start:] if end < 0 else text[start:end]


class AhelpTicketSourceTests(unittest.TestCase):
    def setUp(self):
        self.source = SOURCE.read_text(encoding='utf-8')
        self.core = CORE.read_text(encoding='utf-8')
        self.read = lambda p: (ROOT / p).read_text(encoding='utf-8')

    def test_included(self):
        dme = self.read('civ13.dme').splitlines()
        self.assertIn('#include "code\\modules\\admin\\verbs\\ahelp_tickets.dm"', dme)

    def test_civ13_answers_for_the_core_tickets(self):
        self.assertIn('discord_tickets_type = /datum/discord_tickets/civ13', self.read('code/datums/core_hooks_civ13.dm'))
        self.assertIn('return webhook_staff_online()', proc(self.source, '/datum/discord_tickets/civ13/staff_online('))
        self.assertIn('message_admins(message)', proc(self.source, '/datum/discord_tickets/civ13/notify_staff('))
        self.assertIn('game_id', proc(self.source, '/datum/discord_tickets/civ13/round_id('))

    def test_helps_open_tickets_after_the_existing_relay(self):
        for path, kind, relay, mute in (
                ('code/modules/admin/verbs/adminhelp.dm', 'ahelp', 'discord_ahelp_log(', 'MUTE_ADMINHELP'),
                ('code/modules/admin/verbs/mentorhelp.dm', 'mhelp', 'discord_mentorhelp_log(', 'MUTE_MENTORHELP')):
            text = self.read(path)
            note = f'ahelp_ticket_note(src, "{kind}", key_name(src), msg, holder ? TRUE : FALSE)'
            self.assertIn(note, text)
            self.assertLess(text.index(relay), text.index(note))
            self.assertLess(text.index(f'handle_spam_prevention(msg,{mute})'), text.index(note))

    def test_pms_join_the_players_ticket(self):
        pm = self.read('code/modules/admin/verbs/adminpm.dm')
        to_player = proc(pm, '/client/proc/cmd_admin_pm(')
        self.assertIn('ahelp_ticket_note(C, "ahelp", key_name(src), msg, TRUE)', to_player)
        # A player's PM to staff adds to an open ticket but never opens one.
        self.assertIn('ahelp_ticket_note(src, "ahelp", key_name(src), msg, FALSE)', to_player)
        to_discord = proc(pm, '/client/proc/cmd_admin_pm_todiscord(')
        self.assertIn('ahelp_ticket_note(src, "ahelp", key_name(src), msg, FALSE)', to_discord)
        # Lines that came from Discord are not echoed back to the bot.
        self.assertNotIn('ahelp_ticket_note', proc(pm, '/proc/cmd_admin_pm_fromdiscord('))

    def test_tickets_name_their_region(self):
        bridge = proc(self.read('code/modules/webhooks/webhooks.dm'), '/datum/discord_bridge/civ13/context(')
        self.assertIn('method == "ticket" ? webhook_add_region(data)', bridge)
        send = proc(self.core, '/datum/discord_tickets/proc/send_event(')
        for key in ('event', 'id', 'kind', 'ckey', 'key', 'author', 'from_staff', 'message', 'staff_online'):
            self.assertIn(f'"{key}" =', send)

    def test_discord_closes_are_read_from_the_messaging_loop(self):
        loop = proc(self.read('code/world.dm'), '/proc/start_messaging_loop(')
        self.assertLess(loop.index('discord_tickets()'), loop.index('discord_bridge().poll()'))
        self.assertIn('on_record("ticket", src, PROC_REF(close_from_discord), 4)', self.core)
        close = proc(self.core, '/datum/discord_tickets/proc/close_from_discord(')
        self.assertIn('html_encode(trim(copytext_char(closer, 1, 46)))', close)
        # The bot names the ticket, so a stale button never closes a newer one.
        self.assertIn('T.id != trim(ticket_id)', close)

    def test_close_verb_for_every_staff_tier(self):
        verbs = self.read('code/modules/admin/admin_verbs.dm')
        self.assertEqual(verbs.count('/client/proc/cmd_ticket_close,'), 3)
        verb = proc(self.source, '/client/proc/cmd_ticket_close(')
        self.assertIn('(R_ADMIN|R_MOD)', verb)
        self.assertIn('T.kind != "mhelp"', verb)


if __name__ == '__main__':
    unittest.main()
