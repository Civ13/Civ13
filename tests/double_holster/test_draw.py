"""Source-projected double-holster draw effects with fake engine boundaries."""
from pathlib import Path
from types import SimpleNamespace
import re
import sys
import unittest

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'save_movement'))
from source_adapter import extract, project, read

HOLSTER = 'code/game/objects/items/clothing/under/accessories/holster.dm'
PROC = '/obj/item/clothing/accessory/holster/proc/'
FIELDS = r'(?<![\w.])(capacity|holstered2|holstered|w_class|name)\b'


class Weapon:
    def __init__(self, size):
        self.w_class = size
        self.fingerprints = []

    def add_fingerprint(self, user):
        self.fingerprints.append(user)


def project_holster_proc(source, name, args, env):
    body = extract(source, PROC + name)
    # Adapt DM's implicit instance fields and type/initial operators.
    body = re.sub(r'\binitial\((\w+)\)', r'initial("\1")', body)
    parts = re.split(r'("(?:[^"\\]|\\.)*")', body)
    for index in range(0, len(parts), 2):
        parts[index] = re.sub(FIELDS, r'src.\1', parts[index]).replace(',/obj)', ',object)')
    proc = '/proc/' + name
    return project(f'{proc}()\n' + ''.join(parts) + '\n', proc, args, env)


def draw(first, second=None, *, capacity=2, full=False, placement='active', harm=False):
    initial = {'w_class': 2, 'name': 'holster'}
    holster = SimpleNamespace(capacity=capacity, holstered=first, holstered2=second,
                              w_class=3, name='occupied holster')
    user = SimpleNamespace(a_intent='harm' if harm else 'help', drawn=[], events=[])
    user.get_active_hand = lambda: object() if full else None
    user.get_inactive_hand = lambda: object() if full else None
    user.update_inv_l_hand = lambda: user.events.append('update left')
    user.update_inv_r_hand = lambda: user.events.append('update right')
    user.visible_message = lambda *messages: user.events.append(('user', messages))
    usr = SimpleNamespace(visible_message=lambda *messages: user.events.append(('usr', messages)))

    def put_in_hand(hand, item):
        user.events.append(hand)
        if hand != placement:
            return False
        user.drawn.append(item)
        item.add_fingerprint(user)  # Human hand placement also fingerprints it.
        return True

    user.put_in_active_hand = lambda item: put_in_hand('active', item)
    user.put_in_inactive_hand = lambda item: put_in_hand('inactive', item)
    env = {'initial': initial.__getitem__,
           'istype': lambda value, kind: value is not None and isinstance(value, kind),
           'I_HARM': 'harm', 'usr': usr, 'SPAN_WARNING': lambda message: message,
           'to_chat': lambda recipient, message: recipient.events.append(('chat', message))}
    source = read(HOLSTER)
    clear = project_holster_proc(source, 'clear_holster', 'src', env)
    draw_into_hand = project_holster_proc(source, 'holster_draw_into_hand', 'src, user, G', env)
    draw_item = project_holster_proc(source, 'draw_holstered_item', 'src, user, I', env)
    env['clear_holster'] = lambda: clear(holster)
    env['holster_draw_into_hand'] = lambda user, item: draw_into_hand(holster, user, item)
    env['draw_holstered_item'] = lambda user, item: draw_item(holster, user, item)
    unholster = project_holster_proc(source, 'unholster', 'src, user', env)
    unholster(holster, user)
    return holster, user


class DoubleHolsterDraw(unittest.TestCase):
    def test_draw_fingerprints_the_drawn_weapon(self):
        first, second = Weapon(3), Weapon(3)
        holster, user = draw(first, second)
        self.assertEqual(user.drawn, [second])
        self.assertEqual(second.fingerprints, [user, user])
        self.assertEqual(first.fingerprints, [])
        self.assertIs(holster.holstered, first)
        self.assertIsNone(holster.holstered2)
        self.assertEqual(holster.name, 'occupied holster')
        self.assertEqual(user.events[:3], ['active', 'update left', 'update right'])
        self.assertEqual(user.events[3][0], 'user')
        self.assertIn('pointing it at the ground', user.events[3][1][1])

    def test_remaining_normal_weapon_preserves_holster_size(self):
        holster, _ = draw(Weapon(3), Weapon(3))
        self.assertEqual(holster.w_class, 3)

    def test_remaining_small_weapon_restores_small_holster_size(self):
        holster, _ = draw(Weapon(2), Weapon(3))
        self.assertEqual(holster.w_class, 2)

    def test_draw_works_if_only_second_slot_is_occupied(self):
        second = Weapon(3)
        holster, user = draw(None, second)
        self.assertEqual(user.drawn, [second])
        self.assertEqual(holster.w_class, 2)
        self.assertEqual(holster.name, 'occupied holster')

    def test_successful_first_slot_draw_resets_name_and_size(self):
        for capacity in (1, 2):
            with self.subTest(capacity=capacity):
                first = Weapon(3)
                holster, user = draw(first, capacity=capacity, placement='inactive', harm=True)
                self.assertEqual(user.drawn, [first])
                self.assertEqual(user.events[:4], ['active', 'inactive', 'update left', 'update right'])
                self.assertEqual(user.events[4][0], 'usr')
                self.assertIn('ready to shoot', user.events[4][1][1])
                self.assertEqual(first.fingerprints, [user, user])
                self.assertIsNone(holster.holstered)
                self.assertEqual(holster.name, 'holster')
                self.assertEqual(holster.w_class, 2)

    def test_failed_draw_retains_selected_item_and_holster_state(self):
        for size, occupied_slots in ((1, (True, False)), (2, (True, True)), (2, (True, False))):
            for full in (False, True):
                with self.subTest(capacity=size, occupied_slots=occupied_slots, full=full):
                    first, second = (Weapon(3) if occupied else None for occupied in occupied_slots)
                    holster, user = draw(first, second, capacity=size, full=full, placement=None)
                    self.assertIs(holster.holstered, first)
                    self.assertIs(holster.holstered2, second)
                    self.assertEqual(holster.name, 'occupied holster')
                    self.assertEqual(holster.w_class, 3)
                    self.assertEqual(user.drawn, [])
                    for item in (first, second):
                        if item:
                            self.assertEqual(item.fingerprints, [])
                    self.assertEqual(user.events[:-1], [] if full else ['active', 'inactive'])
                    self.assertEqual(user.events[-1][0], 'chat')
                    message = 'You need an empty hand' if full else "You can't get"
                    self.assertIn(message, user.events[-1][1])
