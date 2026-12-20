"""Offline source contracts for admin help tickets (ahelp_tickets.dm): every
adminhelp, mentorhelp and staff-player PM joins one ticket per player, each
change goes to CivilizationBot as a "ticket" webhook, and Discord closes
tickets through SQL/discord2ticket.txt."""
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / 'code/modules/admin/verbs/ahelp_tickets.dm'


def proc(text, name):
    start = text.index(name)
    end = text.find('\n/', start + 1)
    return text[start:] if end < 0 else text[start:end]


class AhelpTicketSourceTests(unittest.TestCase):
    def setUp(self):
        self.source = SOURCE.read_text(encoding='utf-8')
        self.read = lambda p: (ROOT / p).read_text(encoding='utf-8')

    def test_included(self):
        dme = self.read('civ13.dme').splitlines()
        self.assertIn('#include "code\\modules\\admin\\verbs\\ahelp_tickets.dm"', dme)

    def test_globals_are_lazy(self):
        self.assertIn('var/global/list/ahelp_tickets = null', self.source)
        self.assertNotRegex(self.source, r'var/global/list/\w+ = list\(')
        self.assertIn('LAZYSET(ahelp_tickets, C.ckey, T)', self.source)

    def test_file_local_defines_are_undefined(self):
        for name in ('AHELP_TICKET_REOPEN', 'AHELP_TICKET_IDLE'):
            self.assertIn(f'#define {name}', self.source)
            self.assertIn(f'#undef {name}', self.source)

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

    def test_note_opens_reopens_and_sends_one_event(self):
        note = proc(self.source, '/proc/ahelp_ticket_note(')
        for event in ('"message"', '"open"', '"reopen"'):
            self.assertIn(event, note)
        self.assertIn('if (!open)', note)
        self.assertEqual(note.count('webhook_send_ticket('), 1)

    def test_idle_tickets_expire_on_lookup_and_stay_closed(self):
        lookup = proc(self.source, '/proc/ahelp_ticket_of(')
        self.assertIn('AHELP_TICKET_IDLE', lookup)
        self.assertIn('T.state = "expired"', lookup)
        self.assertIn('webhook_send_ticket("expired"', lookup)
        self.assertIn('T.state != "expired"', lookup)
        self.assertIn('AHELP_TICKET_REOPEN', lookup)

    def test_close_limits_outcomes_and_skips_echo_to_discord(self):
        close = proc(self.source, '/proc/ahelp_ticket_close(')
        self.assertIn('how != "resolved" && how != "rejected"', close)
        self.assertIn('how = "closed"', close)
        self.assertIn('if (!from_discord)', close)
        self.assertLess(close.index('if (!from_discord)'), close.index('webhook_send_ticket(how'))

    def test_webhook_payload(self):
        send = proc(self.source, '/proc/webhook_send_ticket(')
        for key in ('event', 'id', 'kind', 'ckey', 'key', 'author', 'from_staff', 'message', 'staff_online'):
            self.assertIn(f'"{key}" =', send)
        self.assertIn('webhook_add_region(query)', send)
        self.assertIn('webhook_send("ticket", query)', send)

    def test_discord_closes_are_read_from_the_messaging_loop(self):
        world = self.read('code/world.dm')
        loop = proc(world, '/proc/start_messaging_loop(')
        self.assertIn('ahelp_ticket_read_discord()', loop)
        reader = proc(self.source, '/proc/ahelp_ticket_read_discord(')
        self.assertIn('SQL/discord2ticket.txt', reader)
        self.assertIn('sanitize(copytext_char(parts[1], 1, 46), 0)', reader)
        self.assertIn('ckey(parts[2])', reader)
        # The bot names the ticket, so a stale button never closes a newer one.
        self.assertIn('parts.len != 4', reader)
        self.assertIn('T.id != trim(parts[4])', reader)
        self.assertIn('ahelp_ticket_close(ck, "[closer] (Discord)", how, TRUE)', reader)
        self.assertIn('fdel(F)', reader)

    def test_close_verb_for_every_staff_tier(self):
        verbs = self.read('code/modules/admin/admin_verbs.dm')
        self.assertEqual(verbs.count('/client/proc/cmd_ticket_close,'), 3)
        verb = proc(self.source, '/client/proc/cmd_ticket_close(')
        self.assertIn('(R_ADMIN|R_MOD)', verb)
        self.assertIn('T.kind != "mhelp"', verb)


if __name__ == '__main__':
    unittest.main()
