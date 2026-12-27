"""Offline source contracts for Stage 3 Phase 2 local chat, speech, language, and browser parity fixes."""
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]


def read(rel):
    return (ROOT / rel).read_text(encoding='utf-8')


class CommsChatPhase2Contracts(unittest.TestCase):
    def test_to_chat_wrapper_preserves_native_media_and_preencodes_broadcasts(self):
        src = read('code/modules/chat/chat.dm')
        self.assertIn('isfile(message) || istype(message, /image) || istype(message, /sound)', src)
        self.assertIn('/datum/chat/proc/send_encoded_message(message, encoded_message)', src)
        self.assertIn('var/pre_encoded = isnull(encoded_message) ? url_encode(extract_json_message(message)) : encoded_message', src)

    def test_no_per_obj_spawn_storms_in_speech_and_messages(self):
        mob_dm = read('code/game/mob/mob.dm')
        vis = mob_dm.split('/mob/visible_message(', 1)[1].split('/atom/proc/drain_power(', 1)[0]
        aud = mob_dm.split('/mob/audible_message(', 1)[1].split('/mob/proc/findname(', 1)[0]
        self.assertNotIn('spawn(0)', vis)
        self.assertNotIn('spawn(0)', aud)
        self.assertIn('get_mobs_or_objects_in_view(range, src, TRUE, FALSE)', aud)

        living_say = read('code/game/mob/living/say.dm')
        self.assertIn('if (O.hears_speech)', living_say)
        self.assertIn('hearturfs[O.locs[1]] = TRUE', living_say)
        self.assertIn('if (length(listening_obj))\n\t\tvar/obj_verb = verb\n\t\tspawn(0)', living_say)

        whisper = read('code/game/mob/living/carbon/human/whisper.dm')
        self.assertEqual(whisper.count('hearers('), 1)
        self.assertIn('O.hears_speech && !storey_blocks(O, src)', whisper)
        self.assertNotIn('voice_sub', whisper)

        objs = read('code/game/objects/objs.dm')
        self.assertIn('/obj/var/hears_speech = FALSE', objs)
        self.assertIn('/obj/structure/telecom/station/hears_speech = TRUE', objs)
        self.assertEqual(read('code/modules/1713/smart_home.dm').count('hears_speech = TRUE'), 2)
        self.assertIn('hears_speech = TRUE', read('code/modules/1713/tape_recorder.dm'))

    def test_human_say_gates_on_spoke_and_fixes_devices(self):
        src = read('code/game/mob/living/carbon/human/say.dm')
        self.assertIn("style='font-size: 1.1em;'", src)
        self.assertIn("style='font-size: 1.2em;'", src)
        self.assertNotIn("class = 'font-size:", src)
        self.assertLess(src.index('if (spoke != TRUE)'), src.index('outbreak_noise('))
        self.assertLess(src.index('if (spoke != TRUE)'), src.index('RD.broadcast('))
        self.assertIn('TL.broadcast(message_without_html, src, verb)', src)
        self.assertNotIn('TL.broadcast(message_without_html, src, , verb)', src)
        self.assertIn('var/has_radio_prefix = dd_hasprefix(message_without_html, ";")', src)
        self.assertGreaterEqual(src.count('storey_out_of_reach(src,'), 4)

    def test_muffled_storey_and_eavesdropped_whispers_not_understood(self):
        hear = read('code/game/mob/hear_say.dm')
        self.assertIn('var/muffled = FALSE)', hear)
        self.assertIn('var/understood = !muffled', hear)
        self.assertIn('if (!muffled && language && ishuman(src) && speaker)', hear)
        self.assertIn('muffled = muffled)', read('code/game/mob/living/say.dm'))
        self.assertIn('muffled = TRUE)', read('code/game/mob/living/carbon/human/whisper.dm'))
        self.assertIn('/proc/storey_speech_isolated(', read('code/modules/multiz/storey_hearing.dm'))

    def test_discord_activity_players_receive_chat_and_devices(self):
        game_dm = read('code/_helpers/game.dm')
        self.assertIn('if (M.client || agent_character_for(M))', game_dm)
        hear = read('code/game/mob/hear_say.dm')
        for proc_name in ('hear_radio(', 'hear_phone(', 'hear_voicepipe(', 'hear_signlang('):
            section = hear.split('/mob/proc/' + proc_name, 1)[1][:320]
            self.assertIn('agent_character_for(src)', section, proc_name)
        self.assertIn('/proc/cached_radio_flat_icon(', hear)
        verbs = read('code/modules/client/client_verbs.dm')
        self.assertIn('discord_players_hear(', verbs)
        self.assertIn('listening_discord', verbs)
        self.assertNotIn('listening_obj', verbs)

    def test_language_scramble_cache_and_nonhuman_fallback(self):
        lang = read('code/game/mob/language/language.dm')
        scramble = lang.split('/datum/language/proc/scramble(', 1)[1].split('/datum/language/proc/format_message(', 1)[0]
        self.assertIn('if (!has_partial && (input in scramble_cache))', scramble)
        self.assertNotIn('if (!ishuman(H))\n\t\treturn', scramble)
        self.assertIn('if (!has_partial)\n\t\tscramble_cache[input] = scrambled_text', scramble)


if __name__ == '__main__':
    unittest.main()
