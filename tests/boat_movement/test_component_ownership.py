"""Execute the production teardown control flow against inert registry boundaries.

This source projection does not execute BYOND or model engine garbage collection.
"""
from pathlib import Path
import re
import sys
from types import SimpleNamespace
import unittest

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / 'tests/save_movement'))
from source_adapter import project

MOVEMENT = ROOT / 'code/modules/1713/machinery/modular_vehicles/movement.dm'
SAIL = ROOT / 'code/modules/1713/machinery/modular_vehicles/ships/movement.dm'


def destroy_body():
    source = MOVEMENT.read_text(encoding='utf-8')
    bodies = re.findall(r'(?m)^\tDestroy\(\)\n((?:\t\t.*\n)+)', source)
    if len(bodies) != 1:
        raise AssertionError('Expected exactly one movement Destroy body')
    return ''.join(line[1:] for line in bodies[0].splitlines(keepends=True))


def teardown(body):
    # Lazy fields (code/datums/lazy_fields.dm) are plain fields here.
    body = re.sub(r'SET_LAZY\((\w+), (.+)\)$', r'\1 = \2', body, flags=re.M)
    body = re.sub(r'SET_LAZY_ON\((\w+), (\w+), (.+)\)$', r'\1.\2 = \3', body, flags=re.M)
    body = re.sub(r'(?<![\w.])(?:axis|connected)\b', lambda m: 'src.' + m[0], body)
    body = re.sub(r'(?m)^(\t*)while \((.*)\)$', r'\1while \2:', body)
    body = body.replace('..()', 'parent()')
    return project('/destroy()\n' + body, '/destroy', 'src', {'parent': lambda: None})


class Registry(list):
    def __isub__(self, item):
        # Model one-at-a-time removal, the more demanding list boundary.
        if item in self:
            self.remove(item)
        return self


class ComponentTeardownTests(unittest.TestCase):
    def setUp(self):
        self.destroy = teardown(destroy_body())

    def test_duplicate_entries_and_replacement_slot(self):
        for registry in ('wheels', 'masts'):
            with self.subTest(registry=registry):
                part, replacement = SimpleNamespace(), object()
                owner = SimpleNamespace(wheels=Registry(), masts=Registry())
                getattr(owner, registry).extend([part, replacement, part])
                frame = SimpleNamespace(mwheel=replacement)
                part.axis, part.connected = owner, frame
                self.destroy(part)
                self.assertEqual(getattr(owner, registry), [replacement])
                self.assertIs(frame.mwheel, replacement)
                self.assertIsNone(part.axis)
                self.assertIsNone(part.connected)

    def test_owned_slot_and_detached_component(self):
        part = SimpleNamespace(axis=None, connected=SimpleNamespace(mwheel=None))
        part.connected.mwheel = part
        frame = part.connected
        self.destroy(part)
        self.assertIsNone(frame.mwheel)
        self.destroy(part)

    def test_sail_override_delegates_to_movement_cleanup(self):
        body = SAIL.read_text(encoding='utf-8').split('/movement/sail/Destroy()', 1)[1]
        self.assertIn('\n\t..()', body)
        self.assertNotIn('axis.wheels -= src', body)

    def test_previous_behavior_would_lose_replacement_and_leave_mast(self):
        previous = '\tif (axis)\n\t\taxis.wheels -= src\n\tif (connected)\n\t\tconnected.mwheel = null\n\t..()\n'
        part, replacement = SimpleNamespace(), object()
        owner = SimpleNamespace(wheels=Registry(), masts=Registry([part]))
        frame = SimpleNamespace(mwheel=replacement)
        part.axis, part.connected = owner, frame
        teardown(previous)(part)
        self.assertIsNone(frame.mwheel)
        self.assertIn(part, owner.masts)


class SailCooldownTests(unittest.TestCase):
    def test_cooldown_preserves_wheel_masts_and_retry_deadline(self):
        topic = SAIL.with_name('wheels.dm').read_text(encoding='utf-8')
        sail_action = topic.split('\n\tif (href_list["set_sails"])\n', 1)[1].split(
            '\n\tif (href_list["set_heading_left"])', 1)[0]
        sail_action = re.sub(r'(?<![\w.])(?:spamtimer|sails_on)\b',
                             lambda m: 'src.' + m[0], sail_action)
        sail_action = sail_action.replace('ship.masts.len', 'len(ship.masts)')
        source = '/sails()\n' + '\n'.join(line[1:] for line in sail_action.splitlines())
        now, messages, refreshes = SimpleNamespace(time=110), [], []
        action = project(source, '/sails', 'src, ship, user', {
            'world': now, 'typed_iter': lambda values, _kind: values,
            'SPAN_NOTICE': str, 'to_chat': lambda _user, message: messages.append(message),
        })
        wheel = SimpleNamespace(sails_on=False, spamtimer=120)
        masts = [SimpleNamespace(sails_on=False, update_icon=lambda: refreshes.append(1)) for _ in range(2)]
        ship = SimpleNamespace(masts=masts)
        for time in (110, 120):
            now.time = time
            action(wheel, ship, None)
            self.assertFalse(wheel.sails_on)
            self.assertEqual([mast.sails_on for mast in masts], [False, False])
            self.assertEqual(wheel.spamtimer, 120)
            self.assertFalse(refreshes)
            self.assertIn('Wait', messages[-1])
        now.time = 121
        action(wheel, ship, None)
        self.assertTrue(wheel.sails_on)
        self.assertEqual([mast.sails_on for mast in masts], [True, True])
        self.assertEqual(wheel.spamtimer, 141)
        self.assertEqual(len(refreshes), 2)
        self.assertIn('hoist', messages[-1])
        now.time = 132
        action(wheel, ship, None)
        self.assertTrue(wheel.sails_on)
        self.assertEqual(wheel.spamtimer, 141)
        self.assertEqual(len(refreshes), 2)
        now.time = 142
        action(wheel, ship, None)
        self.assertFalse(wheel.sails_on)
        self.assertEqual([mast.sails_on for mast in masts], [False, False])
        self.assertEqual(wheel.spamtimer, 162)
        self.assertEqual(len(refreshes), 4)
        self.assertIn('retract', messages[-1])


class ShipwheelInteractAndOrderTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.wheels = SAIL.with_name('wheels.dm').read_text(encoding='utf-8')

    def test_unanchored_interact_warns_caller_clears_user_and_returns(self):
        body = self.wheels.split('/obj/structure/vehicleparts/shipwheel/interact(var/mob/m)\n', 1)[1].split('\n/obj/structure/vehicleparts/shipwheel/Topic(', 1)[0]
        self.assertIn('if (!anchored)\n\t\tto_chat(m, ', body)
        self.assertIn('SET_WEAK(user, null)\n\t\treturn', body)
        self.assertLess(body.index('if (!anchored)'), body.index('do_html(user)'))

    def test_wheel_order_returns_true_only_when_state_changes(self):
        body = self.wheels.split('/obj/structure/vehicleparts/shipwheel/proc/wheel_order(mob/user, list/href_list)\n', 1)[1].split('\n/// Returns the ship', 1)[0]
        body = body.replace('ship.currentspeed>', 'ship.currentspeed > ')
        # Extract the four engine/reverse/speed branches and verify explicit returns.
        rev = body.split('\tif (href_list["set_reversed"])\n', 1)[1].split('\n//engine stuff', 1)[0]
        self.assertIn('if (!ship)\n\t\t\treturn FALSE', rev)
        self.assertIn('to_chat(user, SPAN_WARNING("A ship under sail alone cannot go astern."))\n\t\t\treturn FALSE', rev)
        self.assertIn('\n\t\treturn TRUE', rev)
        eng = body.split('\tif (href_list["set_engine"])\n', 1)[1].split('\n\tif (href_list["increase_speed"])', 1)[0]
        self.assertIn('if (!ship || !ship.engine)\n\t\t\treturn FALSE', eng)
        self.assertIn('ship.engine.update_icon()\n\t\t\t\treturn TRUE', eng)
        self.assertIn('return (ship?.engine && ship.engine.on != was_on)', eng)
        inc = body.split('\tif (href_list["increase_speed"])\n', 1)[1].split('\n\tif (href_list["decrease_speed"])', 1)[0]
        self.assertIn('if (!ship || !ship.engine)\n\t\t\treturn FALSE', inc)
        self.assertIn('return (ship.currentspeed != prev_speed)', inc)
        self.assertNotRegex(inc, r'(?m)^\s+return\s*$')
        dec = body.split('\tif (href_list["decrease_speed"])\n', 1)[1].split('\n\n\treturn TRUE', 1)[0]
        self.assertIn('if (!ship || !ship.engine)\n\t\t\treturn FALSE', dec)
        self.assertIn('ship.engine.update_icon()\n\t\t\t\treturn TRUE\n\t\t\treturn FALSE', dec)
        self.assertNotRegex(dec, r'(?m)^\s+return\s*$')

    def test_turndir_has_no_unreachable_return(self):
        turndir = self.wheels.split('/obj/structure/vehicleparts/shipwheel/proc/turndir(', 1)[1].split('\n/obj/structure/vehicleparts/shipwheel/attack_hand(', 1)[0]
        self.assertTrue(turndir.rstrip().endswith('return ship.do_matrix(ship.dir,TURN_RIGHT(ship.dir), newdir, mob)'))
        self.assertNotIn('\n\treturn TRUE', turndir)


class SailAttachAndSiphonTests(unittest.TestCase):
    def test_sail_attach_rechecks_after_do_after_and_returns(self):
        source = SAIL.read_text(encoding='utf-8')
        attackby = source.split('/obj/structure/vehicleparts/movement/sail/attackby(', 1)[1].split('\n/obj/structure/vehicleparts/movement/sail/ex_act(', 1)[0]
        attach = attackby.split('if (istype(I, /obj/item/sail) && !sails)\n', 1)[1].split('\tif (is_tool(I, TOOL_HAMMER)', 1)[0]
        guard = 'if (QDELETED(src) || QDELETED(H) || QDELETED(I) || sails || !H.item_is_in_hands(I))\n\t\t\t\treturn'
        self.assertIn(guard, attach)
        self.assertLess(attach.index('do_after(H,25,src)'), attach.index(guard))
        self.assertLess(attach.index(guard), attach.index('sails = I'))
        self.assertTrue(attach.rstrip().endswith('\t\treturn'))

    def test_vehicle_siphon_guards_tank_vessel_reagents_and_mob(self):
        source = (ROOT / 'code/modules/1713/machinery/modular_vehicles/vehicle_theft.dm').read_text(encoding='utf-8')
        siphon = source.split('/proc/vehicle_siphon(', 1)[1].split('\n#undef SIPHON_TIME', 1)[0]
        self.assertIn('while (!QDELETED(tank) && tank.reagents && !QDELETED(vessel) && vessel.reagents && ', siphon)
        self.assertIn('!tank.reagents || QDELETED(vessel) || !vessel.reagents || QDELETED(H) || H.get_active_hand() != vessel', siphon)
        post = 'if (QDELETED(vessel) || !vessel.reagents || QDELETED(H))\n\t\treturn TRUE'
        self.assertIn(post, siphon)
        self.assertLess(siphon.index(post), siphon.index('round(vessel.reagents.total_volume)'))


if __name__ == '__main__':
    unittest.main()
