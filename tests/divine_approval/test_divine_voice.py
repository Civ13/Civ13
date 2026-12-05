"""Source contracts: the divine voice (staff gods plan PR 2). Never launches BYOND.

Native evidence: python3 tests/ecology_spawning/run_linux.py . tests/divine_approval/divine_voice_probe.dm 300
"""
from pathlib import Path
import json
import unittest

ROOT = Path(__file__).resolve().parents[2]


def read(path):
    return (ROOT / path).read_text(encoding='utf-8')


VOICE = read('code/modules/divine/divine_voice.dm')


def body(text, path):
    return text.split(path, 1)[1].split('\n/', 1)[0]


class DivineVoiceSources(unittest.TestCase):
    def test_built_and_hidden(self):
        self.assertIn('#include "code\\modules\\divine\\divine_voice.dm"', read('civ13.dme'))
        self.assertIn('Hidden mechanic: keep it', VOICE)
        for name in ('divine_alert_gods', 'divine_alert_next'):
            self.assertIn(f'var/global/list/{name} = null', VOICE)

    def test_speaking_is_checked_capped_and_logged(self):
        speak = body(VOICE, '/client/proc/divine_speak_faithful(god)')
        self.assertIn('check_rights(R_ADMIN)', speak)
        self.assertIn('divine_claim_of(src) != god', speak)
        self.assertIn('god_feature_enabled("voice")', speak)
        self.assertIn('pantheon_daily_use(god, "voice", cap)', speak)
        self.assertIn('divine_log_add(god, ckey, "spoke to the faithful"', speak)
        self.assertEqual(json.loads(read('config/god_balance.json'))['voice_daily'], 6)

    def test_followers_only_and_never_nearby(self):
        deliver = body(VOICE, '/proc/divine_voice_deliver(god, msg)')
        self.assertIn('divine_book_key(H.divine_patron) != key', deliver)
        self.assertIn('H.faith_god_dormant()', deliver)
        self.assertIn('to_chat(H,', deliver)
        self.assertNotIn('visible_message', deliver)
        self.assertNotIn('hearers(', deliver)

    def test_never_to_discord(self):
        outbound = body(VOICE, '/proc/divine_voice_outbound(')
        self.assertIn('"posted" = TRUE', outbound)
        asay = read('code/modules/persistence/region_asay.dm')
        receive = body(asay, '/proc/region_asay_receive(list/envelope)')
        self.assertLess(receive.index('divine_voice_envelope(envelope)'), receive.index('discord_asay_log('))
        self.assertLess(receive.index('divine_voice_envelope(envelope)'), receive.index('log_admin("ASAY:'))

    def test_pantheon_channel_shows_divine_names(self):
        say = body(VOICE, '/client/proc/divine_pantheon_say()')
        self.assertIn('divine_identity_label(entry)', say)
        show = body(VOICE, '/proc/divine_pantheon_show(')
        self.assertNotIn('ckey', show)

    def test_name_alert_hooks(self):
        self.assertIn('divine_name_heard(message_without_html)', read('code/game/mob/living/carbon/human/say.dm'))
        self.assertIn('divine_name_heard(msg, "prayed")', read('code/game/mob/pray.dm'))
        self.assertIn('"alerts"', read('code/modules/divine/pantheon.dm'))
        self.assertIn('"Name alerts"', read('code/modules/admin/verbs/pantheon.dm'))
        heard = body(VOICE, '/mob/proc/divine_name_heard(')
        self.assertIn('DIVINE_ALERT_GAP', heard)
        self.assertIn('divine_staff_for(key)', heard)

    def test_menus(self):
        patron = read('code/modules/admin/verbs/divine_patron.dm')
        self.assertIn('divine_speak_faithful(claim)', patron)
        self.assertIn('divine_pantheon_say()', patron)
        sight = read('code/modules/divine/divine_sight.dm')
        self.assertIn('divine_speak_faithful_verb', sight)
        self.assertIn('divine_pantheon_say_verb', sight)


if __name__ == '__main__':
    unittest.main()
