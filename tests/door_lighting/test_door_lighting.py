"""Exercise completed door transitions with the production turf lighting hooks."""
import re
import sys
import unittest
from pathlib import Path
from types import SimpleNamespace

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / 'tests' / 'save_movement'))
import source_adapter

DOOR_TYPE = '/obj/structure/simple_door'
DOOR_SOURCE = 'code/game/objects/structures/door.dm'
DOOR_FEATURES_SOURCE = 'code/game/objects/structures/door_features.dm'
KEY_DOOR_SOURCE = 'code/game/objects/structures/key_doors/key_door.dm'
CONTROLS_SOURCE = 'code/game/objects/controls.dm'
ELEVATOR_DOOR_TYPE = '/obj/structure/gate/elevator_door'
SHIPWALLS_SOURCE = 'code/game/turfs/ships/shipwalls.dm'
CANNON_PORT_TYPE = '/obj/structure/barricade/ship/aport0'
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
        door_features = source_adapter.read(DOOR_FEATURES_SOURCE).replace(
            'open ? TRUE : FALSE', '(TRUE if open else FALSE)'
        )
        key_door = source_adapter.read(KEY_DOOR_SOURCE)
        controls = source_adapter.read(CONTROLS_SOURCE)
        shipwalls = source_adapter.read(SHIPWALLS_SOURCE)
        cannon_port = shipwalls.split(CANNON_PORT_TYPE + '\n', 1)[1].split(CANNON_PORT_TYPE + '/proc/toggle_port(', 1)[0]
        cannon_port = cannon_port.replace('\t\t..()\n', '\t\tparent_attack(H)\n', 1)
        cannon_port = cannon_port.replace('\t\tset src in range(1)\n', '')
        cannon_port = cannon_port.replace('istype(usr, /mob/living/human)', 'is_human(usr)')
        turf = source_adapter.read('code/modules/lighting/lighting_turf.dm')
        opened = source_adapter.extract(door, DOOR_TYPE + '/proc/Open')
        closed = source_adapter.extract(door, DOOR_TYPE + '/proc/Close')
        breached = key_door.split("playsound(src.loc, 'sound/weapons/heavysmash.ogg', 50, 1)", 1)[1]
        env = {
            'isturf': lambda value: isinstance(value, Turf),
            'los_invalidate': lambda door, possible_opacity: door.los_invalidations.append(
                (door.opacity, possible_opacity)
            ),
            'sun_wall_geometry_changed': lambda _turf: None,
            'typed_iter': lambda objects, _kind: objects,
        }
        fields = source_adapter.FIELDS
        try:
            source_adapter.FIELDS += (
                'opacity', 'density', 'state', 'override_opacity', 'judas_open', 'storey_fitting', 'refresh_door_lighting',
                'has_opaque_atom', 'affecting_lights', 'update_fitting_overlays',
                'open', 'ispartial', 'protection_chance', 'update_icon', 'toggle_port',
                'autoclose', 'cooldown', 'distance', 'opacity_objects', 'refresh_panel_lighting', 'visible_message',
            )
            for name, source, declaration, args in (
                ('recalc', turf, '/turf/proc/recalc_atom_opacity', 'src'),
                ('reconsider', turf, '/turf/proc/reconsider_lights', 'src'),
                ('refresh_lighting', door, DOOR_TYPE + '/proc/refresh_door_lighting', 'src, old_opacity'),
                ('set_judas_open', door_features, DOOR_TYPE + '/proc/set_judas_open', 'src, open'),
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
            elevator_env = {
                **env,
                'deferred': lambda delay: delay == 6,
                'flick': lambda *_: None,
                'list': DmList,
                'playsound': lambda *_: None,
                'range': lambda _distance, turf: turf.contents,
                'world': SimpleNamespace(time=0),
            }
            cls.elevator_time = elevator_env['world']
            constructor = source_adapter.extract(controls, ELEVATOR_DOOR_TYPE + '/New')
            constructor = constructor.replace('\t..()\n', '').replace('new (locate(x+1,y,z))', 'src.make_panel()')
            for name, source, declaration, args in (
                ('new_elevator', '/fixture/New()\n' + constructor + '\n', '/fixture/New', 'src'),
                ('press_elevator', controls.replace('world.time + 6 SECONDS', 'world.time + 60'),
                 '/obj/structure/gatecontrol/elevator_door/attack_hand', 'src, user'),
                ('toggle_elevator', controls, ELEVATOR_DOOR_TYPE + '/proc/toggle', 'src'),
                ('refresh_panel_lighting', controls, ELEVATOR_DOOR_TYPE + '/proc/refresh_panel_lighting', 'src, state'),
            ):
                projected = source_adapter.project(source, declaration, args, elevator_env.copy(), method=True)
                setattr(cls, name, staticmethod(projected))
            port_env = {
                **env,
                'parent_attack': lambda _user: None,
                'is_human': lambda user: user.human,
                'do_after': lambda user, duration, port: user.waits.append((duration, port)) or user.complete,
                'to_chat': lambda user, message: user.messages.append(message),
            }
            cls.port_controls = {
                declaration: source_adapter.project(cannon_port, declaration, args, port_env.copy(), method=True)
                for declaration, args in (('attack_hand', 'src, H'), ('verb/open_close', 'src, usr'))
            }
            cls.toggle_port = staticmethod(source_adapter.project(
                shipwalls, CANNON_PORT_TYPE + '/proc/toggle_port', 'src, user', port_env.copy(), method=True
            ))
            cls.update_port_icon = staticmethod(
                source_adapter.project(cannon_port, 'update_icon', 'src', port_env.copy(), method=True)
            )
        finally:
            source_adapter.FIELDS = fields

    def fixture(self, *, transparent=False, extra_blocker=False):
        door = SimpleNamespace(opacity=not transparent, density=True, state=False, override_opacity=transparent,
                               judas_open=False, storey_fitting=0, los_invalidations=[], update_fitting_overlays=lambda: None)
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

    def test_closing_door_with_open_hatch_keeps_lighting_clear(self):
        door, turf, updates = self.fixture()
        self.open(door)
        door.judas_open = True
        updates.clear()

        self.close(door)

        self.assertEqual((door.density, door.opacity, turf.has_opaque_atom, door.state), (True, False, False, False))
        self.assertEqual(updates, [])

    def test_sliding_hatch_invalidates_los_on_each_opacity_change(self):
        door, turf, updates = self.fixture()
        self.set_judas_open(door, True)
        self.assertEqual((door.judas_open, door.opacity, turf.has_opaque_atom), (True, False, False))
        self.assertEqual(door.los_invalidations, [(True, True)])

        self.set_judas_open(door, False)
        self.assertEqual((door.judas_open, door.opacity, turf.has_opaque_atom), (False, True, True))
        self.assertEqual(door.los_invalidations, [(True, True), (False, True)])
        self.assertEqual(updates, [False, True])

    def test_sliding_hatch_on_transparent_door_does_not_invalidate_los(self):
        door, _, updates = self.fixture(transparent=True)
        self.set_judas_open(door, True)
        self.set_judas_open(door, False)
        self.assertFalse(door.opacity)
        self.assertEqual(door.los_invalidations, [])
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

    def test_elevator_button_refreshes_stationary_lighting_on_both_tiles(self):
        door, west, _ = self.fixture()
        panel, east, _ = self.fixture(transparent=True)
        door.open = False
        door.opacity_objects = DmList()
        door.make_panel = lambda: panel
        door.visible_message = lambda _message: None
        door.autoclose = lambda: None
        door.toggle = self.toggle_elevator.__get__(door)
        door.refresh_panel_lighting = self.refresh_panel_lighting.__get__(door)
        panel.verbs = SimpleNamespace(Cut=lambda: None)
        button = SimpleNamespace(loc=SimpleNamespace(contents=[door]), distance=5, cooldown=0)
        self.new_elevator(door)
        initial_opacity = west.has_opaque_atom, east.has_opaque_atom

        updates = []
        for name, turf in (('west', west), ('east', east)):
            turf.affecting_lights[0].vis_update = lambda name=name: updates.append(
                (name, west.has_opaque_atom, east.has_opaque_atom)
            )

        self.elevator_time.time = 0
        self.press_elevator(button, None)
        self.assertEqual((door.open, door.opacity, panel.opacity), (True, False, False))
        self.assertEqual(updates, [('west', False, False), ('east', False, False)])
        self.assertEqual(initial_opacity, (True, True))

        self.elevator_time.time = button.cooldown
        self.press_elevator(button, None)
        self.assertEqual((door.open, door.opacity, panel.opacity), (False, True, True))
        self.assertEqual(updates[2:], [('west', True, True), ('east', True, True)])

    def test_cannon_port_controls_update_stationary_light_and_cover_after_the_wait(self):
        for control, activate in self.port_controls.items():
            with self.subTest(control=control):
                port, turf, updates = self.fixture()
                port.open, port.protection_chance, port.ispartial = False, 100, False
                port.toggle_port = self.toggle_port.__get__(port)
                port.update_icon = self.update_port_icon.__get__(port)
                port.update_icon()
                user = SimpleNamespace(human=True, complete=False, messages=[], waits=[])

                activate(port, user)
                self.assertEqual((port.open, port.opacity, turf.has_opaque_atom), (False, True, True))
                self.assertEqual(updates, [])
                self.assertEqual(user.messages, [])

                user.complete = True
                activate(port, user)
                self.assertEqual((port.open, port.opacity, turf.has_opaque_atom), (True, False, False))
                self.assertEqual((port.density, port.protection_chance, port.ispartial, port.icon_state),
                                 (True, 60, True, 'boat1_port1'))
                self.assertEqual(updates, [False])

                activate(port, user)
                self.assertEqual((port.open, port.opacity, turf.has_opaque_atom), (False, True, True))
                self.assertEqual((port.density, port.protection_chance, port.ispartial, port.icon_state),
                                 (True, 100, False, 'boat1_port0'))
                self.assertEqual(updates, [False, True])
                self.assertEqual(user.messages, ['You open the port.', 'You close the port.'])
                self.assertEqual(user.waits, [(35, port)] * 3)


class ElevatorTravelTests(unittest.TestCase):
    def test_elevator_moves_loose_cargo_and_passengers_but_keeps_installed_lamps(self):
        controls = source_adapter.read(CONTROLS_SOURCE)
        body = source_adapter.extract(controls, '/obj/structure/elevator_button/attack_hand')
        body = re.sub(r'\b(\d+) SECONDS\b', r'(\1 * 10)', body)
        body = re.sub(r'(?<=, )(/obj/[\w/]+)(?=\))', r'"\1"', body)

        def istype(entity, kind):
            kind = kind.rstrip('/')
            return entity.dm_type == kind or entity.dm_type.startswith(kind + '/')

        def movable(dm_type, level, *, anchored=False):
            entity = SimpleNamespace(dm_type=dm_type, z=level, anchored=anchored)

            def set_z(destination):
                entity.z = destination
                return True

            entity.persistence_set_z = set_z
            return entity

        for level in (1, 2):
            with self.subTest(level=level):
                button = movable('/obj/structure/elevator_button', level)
                button.x, button.y = 43, 154
                button.loc = button
                button.next_activation = 0
                button.gcDestroyed = button.gc_destroyed = False
                button.visible_message = lambda _message: None
                button.cancel_save_transfer = lambda: self.fail('Travel unexpectedly canceled')
                lamp = movable('/obj/structure/lamp/lamp_big/alwayson', level, anchored=True)
                passenger = movable('/mob/living/human', level)
                cargo = movable('/obj/item', level)
                cover = movable('/obj/covers', level)
                entities = [button, lamp, passenger, cargo, cover]
                env = {
                    'deferred': lambda _delay: True,
                    'istype': istype,
                    'locate': lambda x, y, z: SimpleNamespace(x=x, y=y, z=z),
                    'persistence_save_active': lambda: False,
                    'playsound': lambda *_: None,
                    'range': lambda _distance, center: [entity for entity in entities if entity.z == center.z],
                    'to_chat': lambda *_: None,
                    'typed_iter': lambda objects, kind: [obj for obj in objects if istype(obj, kind)],
                    'world': SimpleNamespace(time=0),
                }
                fields = source_adapter.FIELDS
                try:
                    source_adapter.FIELDS += ('gcDestroyed', 'gc_destroyed', 'visible_message', 'cancel_save_transfer')
                    travel = source_adapter.project(
                        '/fixture/travel()\n' + body + '\n', '/fixture/travel', 'src, user', env, method=True
                    )
                finally:
                    source_adapter.FIELDS = fields
                travel(button, passenger)

                destination = 3 - level
                self.assertEqual((passenger.z, cargo.z), (destination, destination))
                self.assertEqual((button.z, cover.z), (level, level))
                self.assertEqual(lamp.z, level, 'The installed ceiling lamp traveled with the elevator')


class Turf:
    """Provide engine fields while the production turf procs run."""


class DmList(list):
    def __iadd__(self, value):
        self.append(value)
        return self

    def __ior__(self, value):
        if value not in self:
            self.append(value)
        return self


if __name__ == '__main__':
    unittest.main()
