"""Regression checks for Stage 3 Phase 2 broadcast & telecomms fixes."""
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[2]


def read(rel):
    return (ROOT / rel).read_text(encoding='utf-8-sig')


class BroadcastPhase2Tests(unittest.TestCase):
    def test_browser_discord_session_parity(self):
        self.assertIn('return !!(client || discord_play_session(src))', read('code/modules/1713/modern_telecom.dm'))
        self.assertIn('discord_play_session(src)', read('code/modules/1713/radio.dm'))
        self.assertIn('discord_play_session(src)', read('code/modules/1713/radio_relay.dm'))
        self.assertIn('discord_play_session(src)', read('code/modules/1713/rusty_bolt.dm'))
        self.assertIn('discord_play_session(H)', read('code/modules/1713/civil_defence.dm'))
        self.assertIn('discord_play_session(src)', read('code/modules/research_tree/node_broadcast.dm'))
        self.assertIn('discord_play_session(M)?.hear_loop(777,', read('code/game/objects/structures/bells.dm'))
        self.assertIn('play.watch?.hear_loop(POSTWAR_MUSIC_CHANNEL,', read('code/modules/1713/postwar_home.dm'))
        for rel in ('code/modules/1713/telex.dm', 'code/modules/1713/fax_machine.dm', 'code/modules/1713/pigeon_post.dm'):
            self.assertIn('control_session(H)', read(rel), rel)

    def test_discord_watch_supports_tv_and_overwatch_camera_eyes(self):
        watch = read('code/modules/agent_control/agent_discord_watch.dm')
        self.assertIn('/proc/discord_watch_eye(mob/living/human/H)', watch)
        self.assertIn('/obj/structure/telecom/tv', watch)
        self.assertIn('/obj/item/overwatch_laptop', watch)
        self.assertIn('SET_WEAK_ON(W, last_eye, eye)', watch)

    def test_no_world_scans_in_telephone_and_bounded_numbers(self):
        tel = read('code/modules/1713/telephone.dm')
        self.assertNotIn(' in world)', tel)
        self.assertIn('/proc/world_telephones()', tel)
        self.assertIn('release_phonenumber()', tel)
        self.assertNotIn('new_phonenumber()\n\t\treturn', tel)

    def test_relay_batches_outbound_and_supports_all_radio_bands(self):
        relay = read('code/modules/1713/radio_relay.dm')
        self.assertIn('#define CIV_RELAY_FREQ_MAX 3000000', relay)
        self.assertIn('freq < 1 || freq > CIV_RELAY_FREQ_MAX', relay)
        self.assertIn('civ_relay_send_batch(batch, send_meta)', relay)
        self.assertIn('state == "ASLEEP" || state == "COLD" || state == "STOPPED"', relay)
        self.assertIn('state == "WAKING"', relay)
        self.assertIn('!hearer.broadcast_online()', relay)

    def test_bug_receivers_and_voicepipes_use_registries(self):
        sec = read('code/modules/1713/secure_comms.dm')
        self.assertIn('var/global/list/bug_receivers', sec)
        self.assertNotIn('H.get_contents()', sec)
        voyage = read('code/game/objects/map_metadata/voyage.dm')
        self.assertIn('/proc/world_voicepipes()', voyage)
        self.assertNotIn('for (var/mob/living/human/hearer in human_mob_list)', voyage)

    def test_telegraph_bells_music_and_tv_hygiene(self):
        telegraph = read('code/modules/1713/telegraph.dm')
        self.assertIn('var/list/sp2 = storedphrases.Copy()', telegraph)
        self.assertIn('WWinput(user, "What phrase to remove?", "Voice Recorder", "Cancel", sp2)', telegraph)
        self.assertIn('if (!TLG.ringing && !TLG.connected)', telegraph)
        bells = read('code/game/objects/structures/bells.dm')
        self.assertIn('var/tmp/cooldown_bell_stand = FALSE', bells)
        self.assertIn('cooldown_bell_stand = FALSE', bells.split('/obj/structure/bell_stand/after_load()', 1)[1].split('\n/', 1)[0])
        music = read('code/modules/1713/radio_music.dm')
        self.assertIn('/proc/civ_radio_music_script()', music)
        tv = read('code/modules/1713/television.dm')
        self.assertIn('if (loc != previous && enabled && length(civ_tv_receivers)) civ_tick_tv_views()', tv)
        self.assertIn('register_tv_camera()', tv)


if __name__ == '__main__':
    unittest.main()
