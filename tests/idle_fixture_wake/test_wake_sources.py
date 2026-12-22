"""Idle fixtures stay off the object loop until they have work.

Each fixture joins processing_objects only through its wake proc and leaves
through a PROCESS_KILL gate in process_interval. The native probe beside this
file checks the same behaviour in a running world.
"""
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]

# file, type, wake proc, idle condition in the kill gate
FIXTURES = (
    ('code/game/objects/structures/watercloset.dm', '/obj/structure/shower', 'shower_wake', '!on'),
    ('code/game/objects/structures/kitchen/pot.dm', '/obj/structure/pot', 'pot_wake', '!pot_busy()'),
    ('code/game/objects/structures/iv_drip.dm', '/obj/structure/iv_drip', 'iv_drip_wake', '!attached'),
)
FRAMES = ('noose', 'gallows', 'cross', 'pillory', 'post_execution')


def read(path):
    return (ROOT / path).read_text()


def body(source, header):
    start = source.index(header + '\n')
    rest = source[start + len(header) + 1:]
    match = re.search(r'^\S', rest, re.M)
    return rest[:match.start()] if match else rest


class IdleFixtureWake(unittest.TestCase):
    def test_new_does_not_join_the_loop_unconditionally(self):
        for path, type_path, wake, _ in FIXTURES:
            with self.subTest(type_path=type_path):
                new = body(read(path), type_path + '/New()')
                self.assertNotIn('processing_objects', new)

    def test_idle_fixtures_leave_the_loop(self):
        for path, type_path, wake, idle in FIXTURES:
            with self.subTest(type_path=type_path):
                source = read(path)
                gate = body(source, type_path + '/process_interval(configured_seconds)')
                self.assertIn('if (' + idle + ')\n\t\treturn PROCESS_KILL', gate)
                self.assertIn('processing_objects |= src', body(source, type_path + '/proc/' + wake + '()'))
                # after_load wakes directly or through update_icon, which wakes.
                reload = body(source, type_path + '/after_load()')
                self.assertTrue(wake + '()' in reload or 'update_icon()' in reload, reload)

    def test_state_changes_wake_through_update_icon(self):
        shower = read('code/game/objects/structures/watercloset.dm')
        for type_path in ('/obj/structure/shower', '/obj/structure/shower/bathtub'):
            self.assertIn('shower_wake()', body(shower, type_path + '/update_icon()'))
        self.assertIn('pot_wake()', body(read('code/game/objects/structures/kitchen/pot.dm'), '/obj/structure/pot/update_icon()'))
        drip = read('code/game/objects/structures/iv_drip.dm')
        self.assertIn('iv_drip_wake()', body(drip, '/obj/structure/iv_drip/proc/set_attached_patient(mob/living/human/patient)'))

    def test_lit_field_kitchen_stays_busy(self):
        kitchen = read('code/modules/1713/field_kitchen.dm')
        self.assertIn('return burning || ..()', body(kitchen, '/obj/structure/pot/field_kitchen/pot_busy()'))

    def test_operating_table_has_no_tick(self):
        table = read('code/game/objects/structures/optable.dm')
        self.assertNotIn('processing_objects', table)
        self.assertNotIn('/obj/structure/optable/process()', table)

    def test_punishment_frames_wake_when_filled(self):
        source = read('code/modules/1713/punishment.dm')
        self.assertNotIn('processing_objects |= src\n\n/obj/structure', source.split('/proc/punishment_wake()')[0])
        for frame in FRAMES:
            with self.subTest(frame=frame):
                type_path = '/obj/structure/' + frame
                self.assertIn('punishment_wake()', body(source, type_path + '/New()'))
                self.assertIn('punishment_wake()', body(source, type_path + '/after_load()'))
        self.assertEqual(source.count('SET_LAZY(hanging, target)\n'), len(FRAMES))
        self.assertEqual(len(re.findall(r'SET_LAZY\(hanging, target\)\n\t+punishment_wake\(\)', source)), len(FRAMES))
        self.assertEqual(source.count('return PROCESS_KILL'), len(FRAMES))


if __name__ == '__main__':
    unittest.main()
