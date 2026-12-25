"""Offline skin, persistence wiring and source-bound key policy checks.

No engine is launched. Native fixture acceptance is reported separately.
"""
import ast
import json
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[2]
SOURCE = 'code/modules/client/action_keybindings.dm'
SAVE = 'code/modules/client/preferencesSQLite/preferences_saving&loading&del.dm'


def read(path):
    return (ROOT / path).read_text(encoding='utf-8')


def strings(text):
    return re.findall(r'"([^"\n]*)"', text)


def catalog(source):
    source = source.split('/proc/action_keybinding_yielding()')[0]
    rows = re.findall(r'^\t\t\t"(\w+)" = list\("([^"]+)", "([^"]+)", list\(([^)]*)\), list\(([^)]*)\)\)', source, re.M)
    if len(rows) != 23:
        raise AssertionError('Catalog grammar or action count changed; review skin capacity')
    return {key: (label, command, strings(normal), strings(hotkey)) for key, label, command, normal, hotkey in rows}


def skin(source):
    modes = {}
    for mode, body in re.findall(r'^macro "(\w+)"\n(.*?)(?=^(?:macro|menu|window) |\Z)', source, re.M | re.S):
        modes[mode] = []
        for identifier, params in re.findall(r'^\telem([^\n]*)\n((?:\t\t[^\n]*\n|\n)*)', body, re.M):
            name = re.search(r'^\t\tname = "([^"]*)"$', params, re.M)
            command = re.search(r'^\t\tcommand = "(.*)"$', params, re.M)
            if not name or not command:
                raise AssertionError('Unsupported macro declaration')
            modes[mode].append({'id': identifier.strip().strip('"'), 'key': name[1], 'command': command[1],
                                'disabled': 'is-disabled = true' in params})
    return modes


def held_catalog(source):
    body = source.split('/proc/held_keybinding_catalog()')[1].split('/proc/')[0]
    rows = re.findall(r'^\t\t\t"(\w+)" = list\("([^"]+)", "([^"]+)", list\(([^)]*)\), list\(([^)]*)\)\)', body, re.M)
    return {key: (label, command, strings(normal), strings(hotkey)) for key, label, command, normal, hotkey in rows}


def held_candidates(source):
    body = source.split('/proc/held_keybinding_candidates()')[1].split('/proc/')[0]
    return set(strings(body))


def managed(row):
    return row['id'].startswith(('action_', 'held_'))


def candidates(source, mode):
    bases = strings(re.search(r'var/list/bases = list\(([^\n]*)\)', source)[1])
    modifiers = strings(re.search(r'for \(var/modifier in list\(([^\n]*)\)\)', source)[1])
    typing_plain = strings(re.search(r'!\(base in list\(([^\n]*)\)\)', source)[1])
    return {modifier + base for base in bases for modifier in modifiers
            if mode != 'macro' or (modifier != 'SHIFT+' and (modifier or base in typing_plain))}


def reserved(source, mode):
    body = source.split('/proc/action_keybinding_reserved(mode)')[1].split('/datum/preferences')[0]
    base = strings(re.search(r'var/list/keys = list\(([^\n]*)\)', body)[1])
    extra = strings(re.search(r'keys \+= list\(([^\n]*)\)', body)[1])
    return set(base + (extra if mode == 'hotkeymode' else []))


def slot_guard(source):
    # DM's `in` has lower precedence than ||. Require parenthesized membership
    # operands before projecting this one expression into Python.
    line = next(line.strip() for line in source.splitlines() if 'slot in bindings' in line)
    if line != 'if (!(slot in bindings) || (slot in seen))':
        raise AssertionError('Slot membership must stay parenthesized')
    expression = line[4:-1].replace('!', 'not ').replace('||', ' or ')
    tree = ast.parse(expression, mode='eval')
    return lambda slot, bindings, seen: eval(compile(tree, '<production slot guard>', 'eval'),
                                            {'__builtins__': {}}, dict(slot=slot, bindings=bindings, seen=seen))


class Keybindings(unittest.TestCase):
    def test_factory_defaults_and_every_fixed_macro_are_preserved(self):
        frozen = json.loads(Path(__file__).with_name('default_macros.json').read_text())
        current = skin(read('interface/skin.dmf'))
        for mode in frozen:
            self.assertEqual(sorted((row['key'], row['command']) for row in frozen[mode]),
                             sorted((row['key'], row['command']) for row in current[mode]
                                    if not row['disabled'] and not row['id'].startswith('held_')))
            fixed = {row['key']: row for row in current[mode] if not managed(row)}
            for row in frozen[mode]:
                if row['key'] in fixed:
                    self.assertEqual(fixed[row['key']], row)

    def test_catalog_has_exact_two_slot_capacity_and_static_commands(self):
        entries = catalog(read(SOURCE))
        for mode, rows in skin(read('interface/skin.dmf')).items():
            managed = {row['id']: row for row in rows if row['id'].startswith('action_')}
            self.assertEqual(len(managed), 46)
            for action, (_, command, normal, hotkey) in entries.items():
                defaults = normal if mode == 'macro' else hotkey
                for index in range(2):
                    row = managed[f'action_{action}_{index + 1}']
                    self.assertEqual(row['command'], command)
                    self.assertEqual(row['key'], defaults[index] if index < len(defaults) else '')
                    self.assertEqual(row['disabled'], index >= len(defaults))

    def test_available_keys_cannot_shadow_fixed_or_release_macros(self):
        source = read(SOURCE)
        for mode, rows in skin(read('interface/skin.dmf')).items():
            available = candidates(source, mode) - reserved(source, mode)
            for row in rows:
                if not managed(row):
                    self.assertNotIn(row['key'], available)
                    self.assertNotIn(row['key'].split('+')[-1], held_candidates(source))
            self.assertFalse(available & held_candidates(source))
            for key in available:
                self.assertNotRegex(key, r'[;&=|/{}"\[\]]|UP|REP|Any|Mouse')
                self.assertNotIn(key.split('+')[-1], ('W', 'A', 'S', 'D', 'Q', 'R', 'X', 'Y', 'Z'))
            if mode == 'macro':
                self.assertEqual({key for key in available if '+' not in key}, {'F', 'Space'})
                self.assertIn('if (mode == "macro" && modifier == "SHIFT+")\n\t\t\t\tcontinue', source)
                self.assertNotIn('SHIFT+K', available)

    def test_held_keys_have_paired_press_and_release_slots(self):
        source = read(SOURCE)
        held = held_catalog(source)
        self.assertEqual(set(held), {'voice_radio', 'voice_talk', 'voice_team', 'view_left', 'view_right', 'view_square'})
        self.assertEqual(held['voice_radio'][1:], ('voice-radio', ['F4'], ['F4']))
        self.assertEqual(held['voice_talk'][1:], ('voice-talk', ['F5'], ['F5']))
        self.assertEqual(held['voice_team'][1:], ('voice-team', ['F6'], ['F6']))
        self.assertEqual([held[a][3] for a in ('view_left', 'view_right', 'view_square')], [['F7'], ['F8'], ['F9']])
        self.assertEqual(held_candidates(source), {'F4', 'F5', 'F6', 'F7', 'F8', 'F9', 'F10', 'Numpad0'})
        verbs = read('code/modules/voice/voice_chat.dm') + read('code/modules/free_view/free_view.dm')
        for mode, rows in skin(read('interface/skin.dmf')).items():
            slots = {row['id']: row for row in rows if row['id'].startswith('held_')}
            self.assertEqual(len(slots), 2 * len(held))
            for action, (_, command, normal, hotkey) in held.items():
                key = (normal if mode == 'macro' else hotkey)[0]
                press, release = slots[f'held_{action}_1'], slots[f'held_{action}_1_up']
                self.assertEqual((press['key'], press['command'], press['disabled']), (key, f'{command}-down', False))
                self.assertEqual((release['key'], release['command'], release['disabled']), (key + '+UP', f'{command}-up', False))
                for edge, down in (('down', 'TRUE'), ('up', 'FALSE')):
                    verb = verbs.split(f'set name = "{command}-{edge}"')[1].split('\n/')[0]
                    self.assertIn('set hidden = TRUE', verb)
                    self.assertIn(f'hold_action("{action}", {down})', verb)
        apply = source.split('/client/proc/apply_held_keybindings(')[1].split('/client/proc/')[0]
        self.assertLess(apply.index('release_held_actions()'), apply.index('winset('))
        self.assertLess(apply.index('"is-disabled" = "true"'), apply.index('"name" = keys[1]'))
        self.assertIn('"name" = "[keys[1]]+UP"', apply)
        self.assertIn('apply_held_keybindings(bindings)', source.split('/client/proc/apply_action_keybindings()')[1])
        hold = source.split('/client/proc/action_held(action)')[1].split('/client/proc/')[0]
        self.assertIn('world.time < until && world.time >= until - HELD_ACTION_MAX', hold)

    def test_slot_guard_rejects_unknown_and_duplicate_records_and_control(self):
        source = read(SOURCE)
        reject = slot_guard(source)
        valid = {'macro/aim', 'hotkeymode/prone'}
        for slot in ('unknown/prone', 'macro/unknown', 'macro/aim/extra', '', None):
            self.assertTrue(reject(slot, valid, set()))
        self.assertTrue(reject('macro/aim', valid, {'macro/aim'}))
        self.assertFalse(reject('macro/aim', valid, set()))
        with self.assertRaises(AssertionError):
            slot_guard(source.replace('|| (slot in seen)', '|| slot in seen'))

    def test_persistence_and_reconnect_are_wired_to_current_owner(self):
        saving = read(SAVE)
        self.assertIn('vars_to_save += "action_keybindings"', saving)
        self.assertIn('sanitize_action_keybindings()\n\tif (client && client.prefs == src)\n\t\tclient.apply_action_keybindings()', saving)
        connecting = read('code/modules/client/client_procs.dm').split('/client/New(TopicData)')[1].split('/client/MouseEntered')[0]
        self.assertLess(connecting.index('prefs.client = src'), connecting.index('. = ..()'))
        self.assertIn('apply_action_keybindings()', connecting)
        self.assertIn('client.apply_action_keybindings()', read('code/game/mob/login.dm'))

    def test_apply_changes_only_owned_skin_slots_without_focus_or_key_state(self):
        source = read(SOURCE)
        apply = source.split('/client/proc/apply_action_keybindings()')[1].split('/client/verb/')[0]
        apply = re.sub(r'//[^\n]*', '', apply)
        self.assertEqual(apply.count('winset('), 2)
        self.assertNotRegex(apply, r'focus|macro=|command|moving\s*=|disactivation\(')
        self.assertLess(apply.index('"is-disabled" = "true"'), apply.index('"name" = keys[i]'))
        self.assertIn('"[mode].action_[action]_[i]"', apply)

    def test_saved_records_are_bounded_validated_and_applied_atomically(self):
        source = read(SOURCE)
        for guard in ('!islist(records) || records.len > bindings.len', '!istext(record) || length(record) > 100',
                      'parts.len != 3', 'key != "NONE" && !action_keybinding_allowed(mode, action, key)',
                      'if (key in used)'):
            self.assertIn(guard, source)
        setter = source.split('/datum/preferences/proc/set_action_keybinding(')[1].split('/client/proc/')[0]
        self.assertLess(setter.index('if (!action_keybinding_map(updated))'), setter.index('action_keybindings = updated'))

    def test_new_storage_defaults_yield_to_older_saved_keys(self):
        source = read(SOURCE)
        entries = catalog(source) | held_catalog(source)
        body = source.split('/proc/action_keybinding_yielding()')[1].split('/proc/')[0]
        yielding = strings(body)
        self.assertEqual(yielding, ['storage', 'storage_back', 'storage_belt', 'storage_clothing', 'resist', 'craft', 'sprint', 'crouch', 'view_left', 'view_right', 'view_square', 'voice_radio'])
        for action in yielding:
            self.assertIn(action, entries)
        self.assertEqual(entries['storage_belt'][1], 'open-belt-storage')
        mapping = source.split('/datum/preferences/proc/action_keybinding_map(')[1].split('/datum/preferences/proc/')[0]
        # Defaults are trimmed before the duplicate check, and only for slots
        # without a saved record, per mode.
        self.assertLess(mapping.index('action_keybinding_yielding()'), mapping.index('if (key in used)'))
        self.assertIn('if (slot in seen)\n\t\t\t\tcontinue', mapping)
        self.assertIn('if (!("[mode]/[key]" in claimed))', mapping)
        verbs = read('code/game/mob/living/carbon/human/worn_storage.dm')
        for _, command, _, _ in (entries[action] for action in yielding if action.startswith('storage')):
            self.assertIn(f'set name = "{command}"', verbs)
        self.assertIn('worn_storage.dm', read('civ13.dme'))

    def test_craft_key_opens_the_window_without_touching_materials(self):
        entries = catalog(read(SOURCE))
        self.assertEqual(entries['craft'][1:], ('craft-within-reach', ['CTRL+SHIFT+C'], ['SHIFT+C', 'CTRL+SHIFT+C']))
        window = read('code/game/objects/items/stacks/crafting_window.dm')
        self.assertIn('set name = "craft-within-reach"', window)
        opener = window.split('/mob/living/human/proc/open_crafting_within_reach()')[1].split('\n/')[0]
        self.assertLess(opener.index('!window_viewer(src) || stat || restrained()'), opener.index('crafting_stacks_within_reach()'))
        for action in ('put_in_hands', 'drop', 'produce_recipe', '.use('):
            self.assertNotIn(action, opener)
        reach = window.split('/mob/living/human/proc/crafting_stacks_within_reach()')[1].split('\n/')[0]
        self.assertIn('range(1, here)', reach)
        self.assertIn('loose.crafting_stack_accessible(src)', reach)
        self.assertIn('found.len >= CRAFTING_WINDOW_REACH_LIMIT', reach)

    def test_holster_key_addresses_the_wearer_not_an_item_verb(self):
        entries = catalog(read(SOURCE))
        self.assertEqual(entries['holster'][1:], ('toggle-worn-holster', [], ['H', 'CTRL+H']))
        holster = read('code/game/objects/items/clothing/under/accessories/holster.dm')
        self.assertIn('/mob/living/human/verb/toggle_worn_holster()', holster)
        self.assertIn('set name = "toggle-worn-holster"', holster)

    def test_resist_hotkey_calls_the_resist_verb(self):
        entries = catalog(read(SOURCE))
        self.assertEqual(entries['resist'][1:], ('Resist', ['CTRL+B'], ['CTRL+B']))
        source = read('code/game/mob/living/living.dm')
        verb = source.split('/mob/living/verb/resist()')[1].split('\n/')[0]
        action = source.split('/mob/living/proc/attempt_resist()')[1].split('\n/')[0]
        self.assertIn('set name = "Resist"', verb)
        self.assertLess(verb.index('client.agent_human_input()'), verb.index('return attempt_resist()'))
        self.assertIn('if (!stat && canClick())', action)

    def test_ui_cancellation_and_final_validation_follow_yielding_prompts(self):
        ui = read(SOURCE).split('/client/verb/configure_action_keybindings()')[1]
        self.assertIn('set category = "OOC"', ui)
        self.assertIn('action_keybinding_editor_open = TRUE', ui)
        self.assertEqual(ui.count('pick_option(user,'), 4)
        self.assertLess(ui.rindex('if (!action_keybinding_editor_current(user, owner, records))'), ui.index('owner.set_action_keybinding('))
        self.assertLess(ui.index('owner.set_action_keybinding('), ui.rindex('owner.save_preferences()'))
        self.assertIn('available -= bindings["[mode]/[other]"]', ui)
        self.assertIn('if (!key)\n\t\t\t\tcontinue', ui)
        self.assertIn('factory defaults', read('interface/interface.dm'))


if __name__ == '__main__':
    unittest.main()
