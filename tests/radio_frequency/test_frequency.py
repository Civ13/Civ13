"""Offline projections of radio frequency checks; no BYOND runtime or gameplay."""
import importlib.util
from itertools import product
from pathlib import Path
from types import SimpleNamespace
import unittest

ROOT = Path(__file__).resolve().parents[2]
HERE = Path(__file__).parent
RADIO = ROOT / 'code/modules/1713/radio.dm'
SPEC = importlib.util.spec_from_file_location('source_adapter', ROOT / 'tests/save_movement/source_adapter.py')
ADAPTER = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(ADAPTER)
ADAPTER.FIELDS += ('freq', 'multifreq', 'multifreqlist', 'crystal_freq')

ITEM = '/obj/item/weapon/radio'
STRUCTURE = '/obj/structure/radio'
SENT = '/proc/radio_sent_freq'


def istype(obj, path):
    return obj is not None and (obj.path == path or obj.path.startswith(path + '/'))


def project(source, declaration, args, *, method=False, env=None):
    # DM type paths in istype() become opaque strings for the fake type boundary.
    source = source.replace(', ' + ITEM + ')', ', "' + ITEM + '")')
    source = source.replace(', ' + STRUCTURE + ')', ', "' + STRUCTURE + '")')
    return ADAPTER.project(source, declaration, args, dict(env or {}, istype=istype), method=method)


def new_checks(source):
    sent = project(source, SENT, 'original')
    # No crystal unit (gem_science.dm) and no crew headset (crew_comms.dm) in
    # the baseline; tests/crew_comms sends on the headset channels natively.
    return [project(source, path + '/proc/check_freq', 'src, original', method=True,
                    env={'radio_sent_freq': sent, 'isnull': lambda value: value is None,
                         'radio_crew_channel_matches': lambda receiver, channel: False})
            for path in (ITEM, STRUCTURE)]


def old_checks():
    baseline = (HERE / 'before.dm.txt').read_text(encoding='utf-8')
    return [project(baseline, path + '/proc/check_freq', 'src, original', method=True)
            for path in (ITEM, STRUCTURE)]


def radio(path, freq=150, multifreq=False, channels=()):
    return SimpleNamespace(path=path, freq=freq, multifreq=multifreq, multifreqlist=list(channels), crystal_freq=0)


class FrequencyTests(unittest.TestCase):
    def test_equivalence_with_original_both_transmitter_and_receiver_types(self):
        old, new = old_checks(), new_checks(RADIO.read_text(encoding='utf-8-sig'))
        targets = [None, SimpleNamespace(path='/obj/structure/chair')]
        targets += [radio(path, freq, True, [999]) for path, freq in product(
            (ITEM, ITEM + '/headset', STRUCTURE, STRUCTURE + '/receiver'),
            (150, 151, '150', 0))]
        for index, source_path in enumerate((ITEM, STRUCTURE)):
            for freq, multi, channels, target in product(
                    (150, '150', 0), (False, True), ((), (150,), ('150',), (151, 0)), targets):
                with self.subTest(source=source_path, freq=freq, multi=multi, channels=channels, target=target):
                    receiver = radio(source_path, freq, multi, channels)
                    # Without a transmitter the original answered null instead of FALSE. A set with
                    # several frequencies was deaf to the one it is tuned to when its list lacked it.
                    tuned = getattr(target, 'freq', None) == freq
                    self.assertEqual(bool(new[index](receiver, target)), tuned or bool(old[index](receiver, target)))

    def test_only_what_the_receiver_listens_to_matters(self):
        for check, path in zip(new_checks(RADIO.read_text(encoding='utf-8-sig')), (ITEM, STRUCTURE)):
            receiver = radio(path, 150, True, [151])
            self.assertFalse(check(receiver, None))
            self.assertIs(check(receiver, SimpleNamespace(path='/obj/item')), False)
            self.assertTrue(check(receiver, radio(ITEM, 151, True, [999])))
            # Two sets that share a channel stay apart while one sends on another.
            self.assertFalse(check(receiver, radio(ITEM, 152, True, [151, 152])))
            self.assertTrue(check(receiver, radio(ITEM, 150, True, [999])))
            receiver.multifreq = False
            self.assertTrue(check(receiver, radio(STRUCTURE, 150, True, [999])))
            self.assertFalse(check(receiver, radio(STRUCTURE, 151, True, [150])))
            self.assertFalse(check(receiver, radio(ITEM, '150')))

    def test_a_crystal_holds_a_second_frequency(self):
        check = new_checks(RADIO.read_text(encoding='utf-8-sig'))[0]
        receiver = radio(ITEM, 150)
        self.assertFalse(check(receiver, radio(ITEM, 170)))
        receiver.crystal_freq = 170
        self.assertTrue(check(receiver, radio(ITEM, 170)))
        self.assertTrue(check(receiver, radio(ITEM, 150)))

    def test_a_message_asks_the_receiver_what_it_hears(self):
        source = RADIO.read_text(encoding='utf-8-sig')
        broadcast = source.split('/proc/radio_broadcast(', 1)[1].split('\n/', 1)[0]
        self.assertIn('!rec:check_freq(R)', broadcast)
        self.assertNotIn('R:check_freq(', broadcast)

    def test_negative_controls_detect_reversed_and_wrong_comparisons(self):
        source = RADIO.read_text(encoding='utf-8-sig')
        for before, after, sent in (('(sent in multifreqlist)', '(freq in original.multifreqlist)', 151),
                                    ('sent == freq ||', 'sent != freq ||', 150)):
            self.assertEqual(source.count(before), 2)
            mutant = new_checks(source.replace(before, after, 1))[0]
            receiver = radio(ITEM, 150, True, [151])
            target = radio(STRUCTURE, sent, True, [999])
            self.assertTrue(new_checks(source)[0](receiver, target))
            self.assertFalse(mutant(receiver, target))


if __name__ == '__main__':
    unittest.main()
