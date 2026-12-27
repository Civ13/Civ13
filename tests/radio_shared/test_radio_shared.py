"""Structure and handheld radios share one Topic and broadcast implementation.

The fixtures freeze the /obj/structure/radio Topic and broadcast bodies that
/obj/item/weapon/radio had copied. The shared procs read the radio's vars by
name (R:freq); after normalising that prefix and src -> R, each must equal its
frozen original apart from documented defensive guard changes. Source checks only.
"""
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[2]
HERE = Path(__file__).resolve().parent
RADIO = ROOT / 'code/modules/1713/radio.dm'
PAIRS = {'radio_topic': 'original_Topic.dm.txt', 'radio_broadcast': 'original_broadcast.dm.txt'}


def body(source, header):
    match = re.search(r'(?m)^' + re.escape(header) + r'.*\n((?:\t.*\n|[ \t]*\n)*)', source)
    return match.group(1) if match else ''


def normalise(text):
    # Spirits skip the observers' radio (spirit_observe.dm), added after the freeze.
    text = text.replace('\t\tif (O.is_spirit_observer())\n\t\t\tcontinue\n', '')
    # Clientless NPCs and offline bodies skip per-hearer view() scans; browser/Discord players stay online via broadcast_online().
    text = text.replace('\t\tif (!hearer.broadcast_online())\n\t\t\tcontinue\n', '')
    # Tuning still accepts the same frequencies, but commits only with current access.
    text = text.replace('if (QDELETED(R) || QDELETED(user) || user.lying)', 'if (!user || user.lying)')
    text = text.replace(' || !radio_tuning_available(R, user)', '')
    # Storey-aware reach (loft_storeys.dm) replaced the raw range check.
    text = text.replace('if (!in_range(R, user))', 'if (!locate(user) in range(1,R))')
    # Radio bands (radio_bands.dm): each set tunes its own era's range and the
    # messages name the band; the prompt and clamp are otherwise unchanged.
    text = text.replace('var/input = radio_tune_prompt(R, user)', 'var/input = player_input(user, "Choose the frequency to sintonize, in kHz: (150-300, no decimals)", null, null, "num", null, FALSE)')
    text = text.replace('min=R:tune_min, max=R:tune_max, default=R:tune_min', 'min=150, max=300, default=150')
    text = text.replace('to_chat(user, "Frequency set to [radio_freq_text(R:freq)]: [radio_band_text(R:freq)].")', 'to_chat(user, "Frequency set to [R:freq]kHz.")')
    text = text.replace('Set to [radio_freq_text(R:freq)]."', 'Set to [R:freq]kHz."')
    # A direction finder notes each station heard on the air (sea_heading_instruments.dm).
    text = text.replace('\tsea_rdf_heard(R) // a direction finder can take its bearing (naval/sea_heading_instruments.dm)\n', '')
    # Box music invalidation is independent of the existing radio controls.
    text = text.replace('\t\t\tciv_radio_music?.box_changed(R)\n', '')
    # Frequency pub-sub registry retune hooks keep tuned-receiver buckets synchronized.
    text = text.replace('\t\t\tvar/old_freq = R:freq\n', '')
    text = text.replace('\t\t\tif (!(old_freq in R:multifreqlist))\n\t\t\t\tciv_radio_retune(R, old_freq, R:freq)\n', '')
    text = text.replace('\t\t\tciv_radio_retune(R, old_freq, R:freq)\n', '')
    # O(N_tuned_receivers) pub-sub broadcast dispatch replaced human_mob_list x view(7).
    text = re.sub(
        r'\tvar/list/tried_mobs = (?:alist|list)\(\)\n.*?(?=\t// let observers hear it)',
        '\t__BROADCAST_DELIVERY__\n',
        text,
        flags=re.S,
    )
    lines = []
    for line in text.splitlines():
        line = re.sub(r'//.*', '', line).rstrip()
        if not line.strip() or line.strip() == 'var/mob/user = usr':
            continue
        # Jammed sets send nothing abroad and scrambled ones send warble (secure_comms.dm);
        # a set deep underground on a band that cannot get out sends nothing either (radio_bands.dm).
        if line.strip() in ('if (!radio_jammed(R))', 'if (!radio_jammed(R) && radio_reaches_surface(R, R:freq))', 'radio_underground_warn(R, speaker)'):
            continue
        line = line.replace('radio_scrambled_text(R, null, msg)', 'msg').replace('\t\tciv_relay_outbound', '\tciv_relay_outbound')
        # The rusty bolt hook (rusty_bolt.dm) was added after the freeze.
        if line.strip() == 'rusty_bolt_from_radio(R, msg, speaker)':
            continue
        # Civ13 circuits listen to the same radio traffic. This additive hook
        # leaves the frozen broadcast body unchanged.
        if line.strip() == 'wiremod_radio_heard(R:freq, msg, speaker, source, R)':
            continue
        line = re.sub(r'\bR[:.]', '', line)
        line = re.sub(r'\bsrc\b', 'R', line)
        lines.append(line)
    return lines


def errors(source):
    found = []
    for proc, fixture in PAIRS.items():
        original = (HERE / fixture).read_text(encoding='utf-8').split('\n', 1)[1]
        if normalise(body(source, f'/proc/{proc}(')) != normalise(original):
            found.append(f'{proc} differs from the frozen original')
    for kind in ('/obj/structure/radio', '/obj/item/weapon/radio'):
        if body(source, kind + '/Topic(').strip() != 'radio_topic(src, usr, href_list)':
            found.append(f'{kind} Topic must call radio_topic')
        if body(source, kind + '/proc/broadcast(').strip() != 'radio_broadcast(src, msg, speaker, verbage)':
            found.append(f'{kind} broadcast must call radio_broadcast')
        if body(source, kind + '/interact(').strip() != 'radio_interact(src, m)':
            found.append(f'{kind} interact must call radio_interact')
    return found


class RadioShared(unittest.TestCase):
    def setUp(self):
        self.source = RADIO.read_text(encoding='utf-8')

    def test_shared_procs_match_frozen_originals(self):
        self.assertEqual(errors(self.source), [])

    def test_detects_changed_frequency_bounds(self):
        altered = self.source.replace('min=R:tune_min, max=R:tune_max', 'min=100, max=R:tune_max', 1)
        self.assertTrue(errors(altered))

    def test_both_prompt_paths_require_current_access_before_writing(self):
        helper = body(self.source, '/proc/radio_tuning_available(')
        for token in ('!QDELETED(R)', '!QDELETED(user)', '!user.lying',
                      'in_range(R, user)', 'user.can_use_hands()'):
            self.assertIn(token, helper)
        topic = body(self.source, '/proc/radio_topic(')
        for prompt, write in (('WWinput(', 'R:freq = input'),
                              ('radio_tune_prompt(', 'R:freq = sanitize_integer(')):
            after_prompt = topic[topic.index(prompt):topic.index(write)]
            self.assertIn('!radio_tuning_available(R, user)', after_prompt)
            self.assertIn('return', after_prompt)
        self.assertIn('return list("set_frequency", "receiver", "transmitter")', self.source)

    def test_pubsub_registers_subtypes_crystal_and_crew_channels(self):
        self.assertIn('if (IR.crystal_freq)', self.source)
        self.assertIn('if (islist(CH.channels))', self.source)
        collect = body(self.source, '/proc/civ_radio_collect_targets(')
        self.assertIn('freqs |= R:freq', collect)
        self.assertIn('for (var/f in R:multifreqlist)', collect)
        tank_new = body(self.source, '/obj/structure/radio/transmitter_receiver/nopower/tank/New(')
        self.assertIn('..()', tank_new)
        self.assertIn('civ_radio_register(src)', tank_new)
        self.assertIn('civ_radio_register(src)', (ROOT / 'code/modules/1713/gem_science.dm').read_text(encoding='utf-8'))
        crew = (ROOT / 'code/modules/crew_round/crew_comms.dm').read_text(encoding='utf-8')
        self.assertGreaterEqual(crew.count('civ_radio_register('), 2)
        self.assertIn('civ_radio_register(src)', (ROOT / 'code/modules/station_operatives/raider_kit.dm').read_text(encoding='utf-8'))


if __name__ == '__main__':
    unittest.main()
