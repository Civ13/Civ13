"""Offline projection of door hand intents from production DM, without starting BYOND."""
from pathlib import Path
import re
import sys
from types import SimpleNamespace
import unittest

ROOT = Path(__file__).resolve().parents[2]
DOOR = (ROOT / 'code/game/objects/structures/door.dm').read_text()
KEY_DOOR = (ROOT / 'code/game/objects/structures/key_doors/key_door.dm').read_text()
sys.path.insert(0, str(ROOT / 'tests' / 'save_movement'))
import source_adapter


def proc_body(source, header):
    start = source.index(header + '(')
    lines = source[start:].splitlines()[1:]
    body = []
    for line in lines:
        if line and not line.startswith('\t'):
            break
        body.append(line)
    return body


def interact(state=False, intent='help', locked=False, switching=False):
    """Evaluate door_intent_interact's if/return ladder against synthetic state."""
    values = {
        '!user || !istype(user) || isSwitchingStates': switching,
        'state': state,
        'user.a_intent == I_HELP': intent == 'help',
        'door_hand_locked(user)': locked,
        'user.a_intent == I_DISARM || user.a_intent == I_GRAB': intent in ('disarm', 'grab'),
    }
    skip_depth = None
    for line in proc_body(DOOR, '/obj/structure/simple_door/proc/door_intent_interact'):
        if not line.strip():
            continue
        depth = len(line) - len(line.lstrip('\t'))
        if skip_depth is not None:
            if depth > skip_depth:
                continue
            skip_depth = None
        text = line.strip()
        match = re.fullmatch(r'if \((.*)\)', text)
        if match:
            condition = match.group(1)
            assert condition in values, condition
            if not values[condition]:
                skip_depth = depth
            continue
        match = re.fullmatch(r'return (\w+)(?:\(user\))?', text)
        assert match, text
        return match.group(1)
    raise AssertionError('door_intent_interact fell through')


class DoorIntentContract(unittest.TestCase):
    def test_closed_door_follows_intent(self):
        self.assertEqual(interact(intent='help'), 'TryToSwitchState')
        self.assertEqual(interact(intent='help', locked=True), 'door_rattle')
        for intent in ('disarm', 'grab'):
            with self.subTest(intent=intent):
                self.assertEqual(interact(intent=intent), 'door_knock')
                self.assertEqual(interact(intent=intent, locked=True), 'door_knock')
        self.assertEqual(interact(intent='harm'), 'door_kick')
        self.assertEqual(interact(intent='harm', locked=True), 'door_kick')

    def test_open_door_closes_on_every_intent_even_when_locked(self):
        # A key locked while open, or a faction outsider, still closes the door.
        for intent in ('help', 'disarm', 'grab', 'harm'):
            for locked in (False, True):
                with self.subTest(intent=intent, locked=locked):
                    self.assertEqual(interact(state=True, intent=intent, locked=locked), 'TryToSwitchState')

    def test_switching_door_ignores_hands(self):
        self.assertEqual(interact(switching=True, state=True), 'FALSE')

    def test_faction_doors_take_no_kick_damage(self):
        kick = proc_body(KEY_DOOR, '/obj/structure/simple_door/key_door/door_kick')
        self.assertIn('\tif (. && door_takes_kick_damage())', kick)
        self.assertIn('\t\tupdate_damage(-10)', kick)
        faction = proc_body(KEY_DOOR, '/obj/structure/simple_door/key_door/faction_door/door_takes_kick_damage')
        # Round maps: membership is the lock and kicks only make noise. Persistent
        # worlds: an ordinary door with a fitted lock (faction_door_parity.dm).
        self.assertEqual([line.strip() for line in faction if line.strip()], ['return !membership_door()'])
        ordinary = proc_body(KEY_DOOR, '/obj/structure/simple_door/key_door/proc/door_takes_kick_damage')
        self.assertEqual([line.strip() for line in ordinary if line.strip()],
                         ['return !istype(src, /obj/structure/simple_door/key_door/custom)'])


if __name__ == '__main__':
    unittest.main()


STAMPS = (ROOT / 'code/modules/persistence/world_time_stamps.dm').read_text()


class DoorRebootTimers(unittest.TestCase):
    """world.time restarts at zero after a reboot, so saved stamps must not block doors."""

    def test_bump_and_knock_stamps_are_not_saved(self):
        self.assertIn('\t"last_bumped" = list(/atom),\n', STAMPS)
        self.assertIn('\t"next_attack_hand" = list(/obj/structure/simple_door),\n', STAMPS)

    def test_future_bump_stamp_is_cleared_before_the_cooldown(self):
        body = [line.strip() for line in proc_body(DOOR, '/obj/structure/simple_door/proc/TryToSwitchState')]
        reset = body.index('if (user.last_bumped > world.time)')
        self.assertEqual(body[reset + 1], 'user.last_bumped = FALSE')
        self.assertLess(reset, body.index('if (user.last_bumped && world.time - user.last_bumped <= 60)'))

    def test_future_noise_stamp_is_cleared(self):
        body = [line.strip() for line in proc_body(DOOR, '/obj/structure/simple_door/proc/door_noise_ready')]
        reset = body.index('if (next_attack_hand > world.time + 10)')
        self.assertEqual(body[reset + 1], 'next_attack_hand = -1')
        self.assertLess(reset, body.index('if (world.time < next_attack_hand)'))


class FactionDoorLockpick(unittest.TestCase):
    """A faction door ignores its keyslot, so a picked lock must open the door itself."""

    def test_lockpick_goes_to_the_faction_pick(self):
        body = [line.strip() for line in proc_body(KEY_DOOR, '/obj/structure/simple_door/key_door/faction_door/attackby') if line.strip()]
        self.assertEqual(body[:3], ['if (istype(W, /obj/item/weapon/lockpick) && membership_door())', 'faction_door_pick(W, user)', 'return'])
        self.assertEqual(body[-1], 'return ..()')

    def test_successful_pick_opens_the_door_after_rechecking(self):
        body = [line.strip() for line in proc_body(KEY_DOOR, '/obj/structure/simple_door/key_door/faction_door/proc/faction_door_pick')]
        recheck = body.index('if (QDELETED(src) || QDELETED(W) || state || isSwitchingStates || !H.Adjacent(src))')
        self.assertLess(body.index('if (!do_after(H, 35*H.getStatCoeff("dexterity"), src))'), recheck)
        opened = body.index('Open()')
        self.assertLess(recheck, opened)
        self.assertEqual(body[opened - 3], 'if (prob(H.getStatCoeff("dexterity")*35))')
        self.assertNotIn('keyslot.locked = FALSE', body)


class OrdinaryDoorKeyDispatch(unittest.TestCase):
    """Project the ordinary door's key dispatch; custom and jail doors differ."""

    def project(self, source, kind, anyone, matches, locked):
        lines = proc_body(source, '/obj/structure/simple_door/key_door/attackby')
        start = next(i for i, line in enumerate(lines) if line.startswith('\tif (istype(W,'))
        end = next(i for i in range(start, len(lines))
                   if lines[i].startswith('\telse if (istype(W, /obj/item/weapon/lockpick))'))
        translated = ['def dispatch():']
        replacements = {
            'istype(W, /obj/item/weapon/key)': "kind == 'key'",
            'istype(W, /obj/item/weapon/storage/belt/keychain)': "kind == 'chain'",
            'istype(src, /obj/structure/simple_door/key_door/anyone)': 'anyone',
            'keyslot.check_weapon(W, user, TRUE)': 'check_weapon()',
            'keyslot.locked = !keyslot.locked': "state['locked'] = not state['locked']",
            '||': 'or', '&&': 'and',
        }
        for line in lines[start:end]:
            depth = len(line) - len(line.lstrip('\t'))
            text = line.strip()
            for old, new in replacements.items():
                text = text.replace(old, new)
            if text.startswith('else if '):
                text = 'elif ' + text[8:]
            if text.startswith(('if ', 'elif ')):
                text += ':'
            translated.append('    ' * depth + text)
        translated.extend(['    else:', "        state['other'] = True"])
        state = {'locked': locked, 'checks': 0, 'other': False}

        def check_weapon():
            state['checks'] += 1
            return matches

        env = dict(kind=kind, anyone=anyone, state=state, check_weapon=check_weapon)
        exec(compile('\n'.join(translated), '<ordinary key dispatch>', 'exec'), env)
        env['dispatch']()
        return state

    def test_keys_and_chains_keep_guards_and_toggle_once(self):
        for kind in ('key', 'chain', 'other'):
            for anyone in (False, True):
                for matches in (False, True):
                    for locked in (False, True):
                        with self.subTest(kind=kind, anyone=anyone, matches=matches, locked=locked):
                            result = self.project(KEY_DOOR, kind, anyone, matches, locked)
                            checked = kind != 'other' and not anyone
                            self.assertEqual(result, {'locked': not locked if checked and matches else locked,
                                                      'checks': int(checked), 'other': kind == 'other'})

    def test_negative_control_rejects_a_broken_combined_type_check(self):
        broken = KEY_DOOR.replace('istype(W, /obj/item/weapon/key) || istype(W, /obj/item/weapon/storage/belt/keychain)',
                                  'istype(W, /obj/item/weapon/key) && istype(W, /obj/item/weapon/storage/belt/keychain)', 1)
        self.assertNotEqual(broken, KEY_DOOR)
        self.assertEqual(self.project(broken, 'chain', False, True, False)['checks'], 0)


class CustomDoorKeyDispatch(unittest.TestCase):
    """Project the custom key paths and shared toggle with fake engine effects."""

    def project(self, source, kind, code, keys, locked):
        events = []
        door = SimpleNamespace(locked=locked)
        user = SimpleNamespace(visible_message=lambda *messages: events.append(('message', *messages)))
        item = SimpleNamespace(kind=kind, code=code,
                               contents=[SimpleNamespace(kind='key', code=k) for k in keys])
        env = {'SPAN_WARNING': lambda text: ('warning', text.replace('__exclamation__', '!')),
               'SPAN_NOTICE': lambda text: ('notice', text),
               'playsound': lambda *args: events.append(('sound', *args)),
               'get_turf': lambda actor: actor,
               'to_chat': lambda actor, text: events.append(('chat', text)),
               'is_key': lambda obj: obj.kind == 'key',
               'is_chain': lambda obj: obj.kind == 'chain',
               'typed_iter': lambda objects, _type: (obj for obj in objects if obj.kind == 'key'),
               # Keys and keychains are not door fittings (door_fittings.dm).
               'door_fitting_attackby': lambda W, user: False}
        original_fields = source_adapter.FIELDS
        try:
            source_adapter.FIELDS += ('locked',)
            toggle = source_adapter.project(source,
                '/obj/structure/simple_door/key_door/custom/proc/toggle_key_lock',
                'src, user', env, method=True)
        finally:
            source_adapter.FIELDS = original_fields
        lines = proc_body(source, '/obj/structure/simple_door/key_door/custom/attackby')
        end = next(i for i, line in enumerate(lines)
                   if line.startswith('\telse if (istype(W, /obj/item/weapon/lockpick))'))
        branch = '\n'.join(lines[:end]).replace('istype(W, /obj/item/weapon/key)', 'is_key(W)')
        branch = branch.replace('istype(W, /obj/item/weapon/storage/belt/keychain)', 'is_chain(W)')
        # The projection translates DM negation even inside literals.
        branch = branch.replace('lock!"', 'lock__exclamation__"')
        dispatch = source_adapter.project('/proc/projected()\n' + branch + '\n', '/proc/projected',
            'W, user, custom_code, toggle_key_lock', env)
        dispatch(item, user, 42, lambda actor: toggle(door, actor))
        return door.locked, events

    def test_key_and_keychain_preserve_matching_and_feedback(self):
        for initially_locked in (False, True):
            for kind, code, keys, matches, mismatch in (
                ('key', 42, [], True, None),
                ('key', 1, [], False, 'This key does not match this lock!'),
                ('chain', -1, [1, 42, 42], True, None),
                ('chain', -1, [1, 2], False, 'None of the keys match this lock!'),
                ('chain', 42, [], False, None),
                ('other', -1, [], False, None),
            ):
                with self.subTest(locked=initially_locked, kind=kind, code=code, keys=keys):
                    final, events = self.project(KEY_DOOR, kind, code, keys, initially_locked)
                    self.assertEqual(final, not initially_locked if matches else initially_locked)
                    if matches:
                        label = 'notice' if initially_locked else 'warning'
                        action = 'unlock' if initially_locked else 'lock'
                        self.assertEqual(events[0], ('message', (label, '[user] ' + action + 's the door.'),
                                                     (label, 'You ' + action + ' the door.')))
                        self.assertEqual(events[1][0], 'sound')
                        self.assertEqual(events[1][2:], ('sound/effects/door_lock_unlock.ogg', 100))
                        self.assertEqual(len(events), 2)
                    elif mismatch:
                        self.assertEqual(events, [('chat', ('warning', mismatch))])
                    else:
                        self.assertEqual(events, [])

    def test_negative_control_detects_a_missing_key_toggle(self):
        broken = KEY_DOOR.replace('\t\t\ttoggle_key_lock(user)', '\t\t\treturn', 1)
        self.assertNotEqual(broken, KEY_DOOR)
        self.assertEqual(self.project(broken, 'key', 42, [], False), (False, []))


class FittedLockAdmissionTest(unittest.TestCase):
    """Exercise the shared admission rules with ordinary lock states and no game runtime."""

    SOURCE = (ROOT / 'code/game/objects/structures/key_doors/fitted_locks.dm').read_text(encoding='utf-8')

    def helper(self, name, args):
        body = source_adapter.extract(self.SOURCE, '/proc/' + name)
        # The chat boundary is inert; retain every executable policy condition.
        body = re.sub(r'(?m)^(\t+)to_chat\(.*\)$', r'\1notify()', body)
        env = dict(
            LOCK_SEAL='seal',
            LOCK_CATCH='catch',
            host_lock=lambda host: host.lock,
            host_has_other_lock=lambda host: host.other_lock,
            host_takes_hasp_lock=lambda host, kind: host.hasp and kind == 'padlock',
            host_lock_refusal=lambda host, kind: getattr(host, 'refusal', None),
            host_is_shut=lambda host: host.shut,
            host_lock_side=lambda host, lock, user: user.side,
            notify=lambda: None,
        )
        return source_adapter.project('/check()\n' + body + '\n', '/check', args, env)

    def test_fit_policy_for_empty_hosts_resealing_and_other_locks(self):
        allowed = self.helper('lock_fit_allowed', 'host, kind, user')
        host = SimpleNamespace(lock=None, other_lock=False, hasp=False, shut=True)
        self.assertTrue(allowed(host, 'warded', None))
        host.lock = SimpleNamespace(kind='seal')
        self.assertFalse(allowed(host, 'warded', None))
        self.assertTrue(allowed(host, 'seal', None))
        host.lock = SimpleNamespace(kind='warded')
        self.assertFalse(allowed(host, 'seal', None))
        host.lock = None
        host.shut = False
        self.assertFalse(allowed(host, 'seal', None))
        host.shut, host.other_lock = True, True
        self.assertFalse(allowed(host, 'warded', None))
        host.hasp = True
        self.assertTrue(allowed(host, 'padlock', None))
        host.refusal = 'Only a padlock goes through a wheel.'
        self.assertFalse(allowed(host, 'padlock', None))

    def test_remove_policy_preserves_unlocked_thumb_and_known_catch_access(self):
        allowed = self.helper('lock_removal_allowed', 'host, L, user')
        lock = SimpleNamespace(kind='padlock', locked=False, blocks=lambda: lock.locked,
                               catch_known=lambda user: user.knows_catch)
        user = SimpleNamespace(side='key', knows_catch=False)
        self.assertTrue(allowed(None, lock, user))
        lock.locked = True
        self.assertFalse(allowed(None, lock, user))
        for side in ('thumb', 'both'):
            user.side = side
            self.assertTrue(allowed(None, lock, user))
        user.side, lock.kind = 'key', 'catch'
        self.assertFalse(allowed(None, lock, user))
        user.knows_catch = True
        self.assertTrue(allowed(None, lock, user))

    def test_timed_actions_use_same_policy_before_wait_and_before_commit(self):
        for procedure, guard, commit in (
            ('fit_lock', 'if (!lock_fit_allowed(host, F.lock_kind, user))', 'F.make_lock(user)'),
            ('remove_lock', 'if (!lock_removal_allowed(host, L, user))', 'host_set_lock(host, null)'),
        ):
            with self.subTest(procedure=procedure):
                body = source_adapter.extract(self.SOURCE, '/proc/' + procedure)
                before, after = body.split('do_after(', 1)
                self.assertIn(guard, before)
                commit_start = after.index(commit)
                self.assertIn(guard + '\n\t\treturn FALSE', after[:commit_start])


class DoorMaterialAndCustomInitTest(unittest.TestCase):
    """Door flammability, override_opacity, and custom key door initialization."""

    def test_only_wood_and_bamboo_doors_are_flammable(self):
        new_body = '\n'.join(proc_body(DOOR, '/obj/structure/simple_door/New'))
        self.assertIn('if (get_material_name() in list("wood", "bamboo"))', new_body)
        self.assertNotIn('get_material_name() == "wood" || "bamboo"', new_body)
        match = re.search(r'if \(get_material_name\(\) in list\(([^)]+)\)\)', new_body)
        self.assertIsNotNone(match)
        allowed = set(re.findall(r'"([^"]+)"', match.group(1)))
        for mat in ('wood', 'bamboo'):
            self.assertTrue(mat in allowed, mat)
        for mat in ('iron', 'steel', 'stone', 'marble', 'gold'):
            self.assertFalse(mat in allowed, mat)
        # Negative control: the old DM expression treated non-empty "bamboo" as truthy.
        self.assertTrue(('iron' == 'wood') or bool('bamboo'))

    def test_new_and_update_material_respect_override_opacity(self):
        new_body = '\n'.join(proc_body(DOOR, '/obj/structure/simple_door/New'))
        update_body = '\n'.join(proc_body(DOOR, '/obj/structure/simple_door/proc/update_material'))
        self.assertIn('if (!override_opacity)\n\t\topacity = TRUE', new_body)
        self.assertIn('if (!override_opacity)\n\t\tif (material.opacity < 0.5)', update_body)

    def test_custom_key_door_initializes_parent_and_preserves_subtype_health(self):
        type_block = re.search(r'^/obj/structure/simple_door/key_door/custom\n((?:\t[^\n]*\n)+)', KEY_DOOR, re.M)
        self.assertIsNotNone(type_block)
        self.assertIn('\thealth = 600\n', type_block.group(1))
        self.assertIn('\tinitial_health = 600\n', type_block.group(1))
        custom_new = '\n'.join(proc_body(KEY_DOOR, '/obj/structure/simple_door/key_door/custom/New'))
        self.assertIn('var/preset_health = health', custom_new)
        self.assertIn('..(_loc, _material ? _material : (istext(material) ? material : "iron"))', custom_new)
        self.assertIn('health = preset_health', custom_new)
        self.assertIn('initial_health = health', custom_new)
        self.assertNotIn('material = "iron"', custom_new)
        # Check custom_keydoor.dm subtypes keep distinct health values and valid material names.
        subtypes = (ROOT / 'code/game/objects/structures/key_doors/types/custom_keydoor.dm').read_text(encoding='utf-8')
        self.assertIn('\thealth = 150\n', subtypes)
        self.assertIn('\thealth = 200\n', subtypes)
        self.assertIn('\thealth = 400\n', subtypes)

    def test_key_door_spawn_rename_preserves_post_new_name(self):
        key_new = '\n'.join(proc_body(KEY_DOOR, '/obj/structure/simple_door/key_door/New'))
        self.assertIn('var/mat_door_name = name\n\tspawn (2)\n\t\tif (name == mat_door_name)', key_new)
