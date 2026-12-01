"""Shared note player: one earshot scan per beat, a chord cap, and the single
rate-limited entry point for live notes (code/game/objects/items/devices/
instrument_song.dm)."""
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
SHARED = ROOT / 'code/game/objects/items/devices/instrument_song.dm'
NAMES = ('Cn', 'C#', 'Dn', 'D#', 'En', 'Fn', 'F#', 'Gn', 'G#', 'An', 'A#', 'Bn')


def body(source, header):
    start = source.index(header)
    end = re.search(r'\n(?=/|#undef)', source[start + len(header):])
    return source[start:start + len(header) + end.start()]


def midi_name(number):
    """Python mirror of instrument_midi_note_name."""
    semitone = number - 12
    if semitone < 0 or semitone >= 121:
        return None
    return NAMES[semitone % 12] + str(semitone // 12)


class InstrumentPlayerTest(unittest.TestCase):
    source = SHARED.read_text(encoding='utf-8')

    def test_one_scan_per_beat(self):
        play = body(self.source, '/proc/instrument_play_note(')
        self.assertNotIn('hearers(', play)
        self.assertIn('instrument_listeners(I, source)', play)
        listeners = body(self.source, '/proc/instrument_listeners(')
        self.assertEqual(listeners.count('hearers(INSTRUMENT_REACH, source)'), 1)
        self.assertIn('beat[1] == world.time && beat[2] == source', listeners)
        self.assertIn('if (M.hears_instruments())', listeners)
        self.assertIn('return client != null', self.source)

    def test_chord_cap(self):
        listeners = body(self.source, '/proc/instrument_listeners(')
        self.assertIn('if (beat[4] >= INSTRUMENT_CHORD_MAX)\n\t\t\treturn null', listeners)
        self.assertIn('#define INSTRUMENT_CHORD_MAX 10', self.source)
        self.assertIn('#define INSTRUMENT_LIVE_RATE 20', self.source)

    def test_caches_are_lazy_and_bounded(self):
        self.assertIn('var/global/list/instrument_beats = null', self.source)
        self.assertIn('var/global/list/instrument_live_windows = null', self.source)
        self.assertIn('instrument_beats = null', body(self.source, '/proc/instrument_listeners('))
        self.assertIn('instrument_live_windows = null', body(self.source, '/proc/instrument_live_note('))

    def test_live_note_gate(self):
        live = body(self.source, '/proc/instrument_live_note(')
        self.assertIn('user.stat || user.restrained()', live)
        self.assertIn('I.loc != user', live)
        self.assertIn('in_range(I, user)', live)
        self.assertIn('if (window[2] >= INSTRUMENT_LIVE_RATE)\n\t\treturn FALSE', live)
        self.assertIn('I:playnote(note)', live)

    def test_midi_note_names(self):
        self.assertEqual(midi_name(60), 'Cn4')
        self.assertEqual(midi_name(61), 'C#4')
        self.assertEqual(midi_name(69), 'An4')
        self.assertEqual(midi_name(12), 'Cn0')
        self.assertIsNone(midi_name(11))
        self.assertIsNone(midi_name(133))
        proc = body(self.source, '/proc/instrument_midi_note_name(')
        self.assertIn('var/semitone = number - 12', proc)
        self.assertIn('list("' + '", "'.join(NAMES) + '")', proc)
        self.assertIn('names[semitone % 12 + 1] + "[round(semitone / 12)]"', proc)

    def test_defines_undefined(self):
        for name in ('INSTRUMENT_REACH', 'INSTRUMENT_CHORD_MAX', 'INSTRUMENT_LIVE_RATE', 'INSTRUMENT_BEAT_CACHE'):
            self.assertIn(f'#undef {name}', self.source)


class MidiSongTest(unittest.TestCase):
    def test_midi_file_and_probe_events_are_current(self):
        import subprocess, sys
        here = Path(__file__).resolve().parent
        result = subprocess.run([sys.executable, '-I', str(here / 'midi_song.py')], capture_output=True, text=True)
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertEqual((here / 'ode_to_joy.mid').read_bytes()[:4], b'MThd')
        self.assertIn('#include "song_events.dm"', (here / 'probe.dm').read_text(encoding='utf-8'))


if __name__ == '__main__':
    unittest.main()


class MidiKeyboardTest(unittest.TestCase):
    """The launcher's MIDI keyboard path (instrument_midi.dm, MidiKeyboard.cs)."""
    dm = (ROOT / 'code/game/objects/items/devices/instrument_midi.dm').read_text(encoding='utf-8')
    cs = (ROOT / 'tools/opendream-client/native/MidiKeyboard.cs').read_text(encoding='utf-8')

    def test_join_key_and_cleanup_hooks(self):
        client = (ROOT / 'code/modules/client/client_procs.dm').read_text(encoding='utf-8')
        self.assertIn('var/midi_topic_key = midi_key_from_topic(TopicData)', client)
        self.assertLess(client.index('midi_key_from_topic(TopicData)'), client.index('TopicData = null'))
        self.assertIn('midi_keyboards().attach(src, midi_topic_key)', client)
        self.assertIn('midi_keyboards().detach(src)', client)

    def test_world_topic_route_comes_before_the_cooldown(self):
        world = (ROOT / 'code/world.dm').read_text(encoding='utf-8')
        route = world.index('return midi_keyboards().handle_topic(params2list(T))')
        self.assertLess(world.index('if (bannedsourceaddrs[addr])'), route)
        self.assertLess(route, world.index('var/list/filtering_whitelist = config.topic_filtering_whitelist'))

    def test_notes_go_through_the_live_entry_point(self):
        handler = body(self.dm, '/datum/midi_keyboards/proc/handle_topic(list/input)')
        self.assertIn('instrument_live_note(I, M, number)', handler)
        self.assertNotIn('playnote', handler)

    def test_launcher_and_world_agree_on_the_wire(self):
        self.assertIn('sha1("civ13-midi:[key]")', self.dm)
        self.assertIn('"civ13-midi:" + key', self.cs)
        self.assertIn('"?civ13_midi=" + pollId + "&n="', self.cs)
        self.assertIn('input["civ13_midi"]', self.dm)
        self.assertIn('input["n"]', self.dm)
        self.assertIn('public const int MaxNotes = 10;', self.cs)
        self.assertIn('#define MIDI_NOTES_MAX 10', self.dm)

    def test_key_never_logged_or_sent_after_join(self):
        self.assertIn('/client/var/tmp/midi_key = null', self.dm)
        self.assertNotIn('log_', self.dm)
        self.assertIn('helper.StandardInput.WriteLine(key)', self.cs)

    def test_globals_are_lazy_and_defines_undefined(self):
        self.assertIn('var/global/datum/midi_keyboards/midi_keyboards = null', self.dm)
        for name in re.findall(r'(?m)^#define (\w+)', self.dm):
            self.assertIn(f'#undef {name}', self.dm)
