"""Exercise completed door transitions with the production turf lighting hooks."""
import sys
import unittest
from pathlib import Path
from types import SimpleNamespace

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / 'tests' / 'save_movement'))
import source_adapter

DOOR_TYPE = '/obj/structure/simple_door'
DOOR_SOURCE = 'code/game/objects/structures/door.dm'
KEY_DOOR_SOURCE = 'code/game/objects/structures/key_doors/key_door.dm'
CONTROLS_SOURCE = 'code/game/objects/controls.dm'
GATE_CONTROLLERS = (
    '/obj/structure/gatecontrol/blastcontrol',
    '/obj/structure/gatecontrol/blastcontrol/garage',
)


def completed_transition(body, indent, density):
    start = '\n' + indent + 'density = ' + density
    end = '\n' + indent + 'update_icon()'
    state_change = body.split(start, 1)[1].split(end, 1)[0]
    return '/fixture/transition()\n\tdensity = ' + density + state_change.replace('\n' + indent, '\n\t') + '\n'


def completed_gate_transition(body, density):
    indent = '\t' * 5
    lines = body.splitlines()
    start = lines.index(indent + 'G.density = ' + density)
    transition = []
    for line in lines[start:]:
        if not line.startswith(indent):
            break
        transition.append(line[len(indent) - 1:])
    return '/fixture/transition()\n' + '\n'.join(transition) + '\n'


class DoorLightingTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        door = source_adapter.read(DOOR_SOURCE)
        key_door = source_adapter.read(KEY_DOOR_SOURCE)
        controls = source_adapter.read(CONTROLS_SOURCE)
        turf = source_adapter.read('code/modules/lighting/lighting_turf.dm')
        opened = source_adapter.extract(door, DOOR_TYPE + '/proc/Open')
        closed = source_adapter.extract(door, DOOR_TYPE + '/proc/Close')
        breached = key_door.split("playsound(src.loc, 'sound/weapons/heavysmash.ogg', 50, 1)", 1)[1]
        env = {
            'isturf': lambda value: isinstance(value, Turf),
            'los_invalidate': lambda *_: None,
            'typed_iter': lambda objects, _kind: objects,
        }
        fields = source_adapter.FIELDS
        try:
            source_adapter.FIELDS += (
                'opacity', 'density', 'state', 'override_opacity', 'refresh_door_lighting',
                'has_opaque_atom', 'affecting_lights',
            )
            for name, source, declaration, args in (
                ('recalc', turf, '/turf/proc/recalc_atom_opacity', 'src'),
                ('reconsider', turf, '/turf/proc/reconsider_lights', 'src'),
                ('refresh_lighting', door, DOOR_TYPE + '/proc/refresh_door_lighting', 'src, old_opacity'),
                ('refresh_gate_lighting', controls, '/obj/structure/gate/blast/proc/refresh_gate_lighting', 'src'),
                ('open', completed_transition(opened, '\t\t', 'FALSE'), '/fixture/transition', 'src'),
                ('close', completed_transition(closed, '\t\t', 'TRUE'), '/fixture/transition', 'src'),
                ('breach', completed_transition(breached, '\t\t\t', 'FALSE'), '/fixture/transition', 'src'),
            ):
                setattr(cls, name, staticmethod(source_adapter.project(source, declaration, args, env.copy(), method=True)))
            cls.gate_transitions = {}
            for controller in GATE_CONTROLLERS:
                body = source_adapter.extract(controls, controller + '/attack_hand')
                for density in ('FALSE', 'TRUE'):
                    cls.gate_transitions[controller, density] = source_adapter.project(
                        completed_gate_transition(body, density), '/fixture/transition', 'G', env.copy()
                    )
        finally:
            source_adapter.FIELDS = fields

    def fixture(self, *, transparent=False, extra_blocker=False):
        door = SimpleNamespace(opacity=not transparent, density=True, state=False, override_opacity=transparent)
        door.refresh_door_lighting = self.refresh_lighting.__get__(door)
        turf = door.loc = Turf()
        turf.opacity = False
        turf.contents = [door, SimpleNamespace(opacity=extra_blocker)]
        turf.recalc_atom_opacity = self.recalc.__get__(turf)
        turf.reconsider_lights = self.reconsider.__get__(turf)
        turf.recalc_atom_opacity()
        updates = []
        turf.affecting_lights = [SimpleNamespace(vis_update=lambda: updates.append(turf.has_opaque_atom))]
        return door, turf, updates

    def test_open_and_close_queue_stationary_light_after_recalculating_opacity(self):
        door, turf, updates = self.fixture()
        self.open(door)
        self.assertEqual((door.density, door.opacity, turf.has_opaque_atom, door.state), (False, False, False, True))
        self.assertEqual(updates, [False])
        self.close(door)
        self.assertEqual((door.density, door.opacity, turf.has_opaque_atom, door.state), (True, True, True, False))
        self.assertEqual(updates, [False, True])

    def test_opening_preserves_a_second_opaque_object_in_the_doorway(self):
        door, turf, updates = self.fixture(extra_blocker=True)
        self.open(door)
        self.assertFalse(door.opacity)
        self.assertTrue(turf.has_opaque_atom)
        self.assertEqual(updates, [True])

    def test_transparent_casement_stays_transparent_without_queueing_lights(self):
        door, turf, updates = self.fixture(transparent=True)
        self.open(door)
        self.close(door)
        self.assertTrue(door.density)
        self.assertFalse(door.opacity)
        self.assertFalse(turf.has_opaque_atom)
        self.assertEqual(updates, [])

    def test_breach_recalculates_then_queues_stationary_light(self):
        door, turf, updates = self.fixture()
        self.breach(door)
        self.assertEqual((door.density, door.opacity, turf.has_opaque_atom, door.state), (False, False, False, True))
        self.assertEqual(updates, [False])

    def test_gate_controls_refresh_stationary_light_when_opening_and_closing(self):
        for controller in GATE_CONTROLLERS:
            with self.subTest(controller=controller):
                gate, turf, updates = self.fixture()
                gate.refresh_gate_lighting = self.refresh_gate_lighting.__get__(gate)
                self.gate_transitions[controller, 'FALSE'](gate)
                self.assertEqual((gate.density, gate.opacity, turf.has_opaque_atom), (False, False, False))
                self.assertEqual(updates, [False])
                self.gate_transitions[controller, 'TRUE'](gate)
                self.assertEqual((gate.density, gate.opacity, turf.has_opaque_atom), (True, True, True))
                self.assertEqual(updates, [False, True])

    def test_gate_controls_preserve_other_opaque_objects_when_opening(self):
        for controller in GATE_CONTROLLERS:
            with self.subTest(controller=controller):
                gate, turf, updates = self.fixture(extra_blocker=True)
                gate.refresh_gate_lighting = self.refresh_gate_lighting.__get__(gate)
                self.gate_transitions[controller, 'FALSE'](gate)
                self.assertFalse(gate.opacity)
                self.assertTrue(turf.has_opaque_atom)
                self.assertEqual(updates, [True])


class Turf:
    """Provide engine fields while the production turf procs run."""


if __name__ == '__main__':
    unittest.main()
