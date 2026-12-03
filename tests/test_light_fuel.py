"""Source checks for light fuel, refuelling and handle torches.

No compiler, game or network. They pin the declarations that give portable
lights finite fuel and a refill route, and that make torches from tool handles.
"""
from pathlib import Path
import importlib.util
import re
import sys
import unittest

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))
from tools.dmi import Dmi

LANTERN = 'code/modules/1713/lantern.dm'
FUEL = 'code/modules/1713/light_fuel.dm'
LIGHTERS = 'code/game/objects/items/weapons/cigs_lighters.dm'
FLASHLIGHT = 'code/game/objects/items/devices/flashlight.dm'
PHONE = 'code/modules/1713/telephone.dm'


def source(path):
    return (ROOT / path).read_text(encoding='utf-8')


def type_block(text, path):
    match = re.search(r'^' + re.escape(path) + r'\n((?:\t[^\n]*\n|\n)*)', text, re.M)
    if not match:
        raise AssertionError('missing type block ' + path)
    return match[1]


def proc_body(text, path):
    match = re.search(r'^' + re.escape(path) + r'\([^\n]*\)\n((?:\t[^\n]*\n|\n)*)', text, re.M)
    if not match:
        raise AssertionError('missing proc ' + path)
    return match[1]


class LightFuelTests(unittest.TestCase):
    def test_handheld_flares_join_only_their_own_fuel_scheduler(self):
        constructor = proc_body(source(LANTERN), '/obj/item/flashlight/New')
        self.assertIn('if (!unlimited && !istype(src, /obj/item/flashlight/flare))\n\t\tdo_torch()', constructor)
        text = source(FLASHLIGHT)
        flare = '/obj/item/flashlight/flare'
        self.assertIn('turn_on()', proc_body(text, flare + '/attack_self'))
        self.assertIn('processing_objects |= src', proc_body(text, flare + '/proc/turn_on'))
        restore = proc_body(text, flare + '/after_load')
        self.assertIn('if (on)\n\t\tprocessing_objects |= src\n\telse\n\t\tprocessing_objects -= src', restore)
        self.assertNotIn('turn_on()', restore)
        self.assertIn('fuel - configured_seconds,', proc_body(text, flare + '/process_interval'))

    def test_anchored_lantern_toggle_refreshes_light_and_preserves_pickup_dispatch(self):
        spec = importlib.util.spec_from_file_location('light_adapter', ROOT / 'tests/save_movement/source_adapter.py')
        adapter = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(adapter)
        body = proc_body(source(LANTERN), '/obj/item/flashlight/lantern/attack_hand')
        icon = proc_body(source(FLASHLIGHT), '/obj/item/flashlight/update_icon')
        self.assertIn('icon_state = on_state\n\t\tset_light(brightness_on)', icon)
        self.assertIn('icon_state = off_state\n\t\tset_light(0)', icon)

        def exercise(selected_body):
            # Project the actual hand handler; these substitutions bind its DM fields
            # and parent call to a fake light rather than simulating the game engine.
            projected = re.sub(r'\b(loc|anchored|on|fuel)\b', r'src.\1', selected_body)
            projected = projected.replace('update_icon()', 'src.update_icon()').replace('..()', 'parent()')
            run = adapter.project('/test/proc/run()\n' + projected, '/test/proc/run', 'src, user, parent', {})

            class Light:
                def __init__(self, loc, anchored, on, fuel):
                    self.loc, self.anchored, self.on, self.fuel = loc, anchored, on, fuel
                    self.rendered = None
                    self.refreshes = 0
                def update_icon(self):
                    self.rendered = self.on
                    self.refreshes += 1

            user = object()
            for initial, fuel, expected in ((True, 10, False), (True, 0, False),
                                             (False, 10, True), (False, 0, False)):
                light = Light(object(), True, initial, fuel)
                parent_calls = []
                run(light, user, lambda: parent_calls.append(True))
                self.assertEqual((light.on, light.rendered, light.refreshes, parent_calls),
                                 (expected, expected, 1, []))
            for loc, anchored in ((user, True), (object(), False)):
                light = Light(loc, anchored, False, 10)
                parent_calls = []
                run(light, user, lambda: parent_calls.append(True))
                self.assertEqual((light.on, light.refreshes, parent_calls), (False, 0, [True]))

        exercise(body)
        with self.assertRaises(AssertionError):
            exercise(body.replace('\t\tupdate_icon()\n', '', 1))

    def test_map_lantern_has_visible_sprites_when_switched_off_and_relit(self):
        text = source(LANTERN)
        base = '/obj/item/flashlight/lantern'
        definitions = '\n'.join(type_block(text, base + suffix)
                                for suffix in ('', '/on', '/on/anchored'))
        selected = dict(re.findall(r'^\t(on_state|off_state) = "([^"]+)"$', definitions, re.M))

        flashlight = type_block(source(FLASHLIGHT), '/obj/item/flashlight')
        icon = re.search(r"^\ticon = '([^']+)'$", flashlight, re.M)[1]
        sheet = Dmi.from_file(ROOT / icon)
        states = {state.name: state for state in sheet.states}
        self.assertNotEqual(selected['off_state'], selected['on_state'])
        for transition, state in selected.items():
            with self.subTest(transition=transition):
                self.assertTrue(state in states, f'{icon} has no {state} sprite')
                for frame in states[state].frames:
                    self.assertIsNotNone(frame.getchannel('A').getbbox(), f'{state} is transparent')

    def test_military_lens_cycles_keep_both_sprite_families_and_effect_order(self):
        text = source(LANTERN)
        base = '/obj/item/flashlight/militarylight'
        for subtype, prefix in (('', 'militarylight'), ('/alt', 'militarylightalt')):
            body = proc_body(text, base + subtype + '/secondary_attack_self')
            self.assertEqual(body.strip(),
                'return cycle_lens(user, "{0}_on_red", "{0}_on_green", "{0}_on")'.format(prefix))

        body = proc_body(text, base + '/proc/cycle_lens')
        self.assertRegex(body, r'^\s*\tlens \+=1\n\tif \(lens > 3\)\n\t\tlens = 1\n\n\tswitch \(lens\)')
        cases = re.findall(r'(?ms)^\t\tif \(([123])\)\n(.*?)(?=^\t\tif \(|\Z)', body)
        self.assertEqual([number for number, _ in cases], ['1', '2', '3'])
        expected = {
            '1': ('1.5', '2.5', '#ad2005', 'red_state', 'red', ('message', 'icon')),
            '2': ('1.5', '2.5', '#17ad2a', 'green_state', 'green', ('icon', 'message')),
            '3': ('5', '5', '#fcffd6', 'clear_state', 'remove', ('message', 'icon')),
        }
        for number, case in cases:
            light_range, brightness, color, sprite, message, order = expected[number]
            self.assertIn('light_range = ' + light_range + '\n', case)
            self.assertIn('brightness_on = ' + brightness + '\n', case)
            self.assertIn('light_color = "' + color + '"\n', case)
            self.assertIn('on_state = ' + sprite + '\n', case)
            self.assertIn('lens = ' + number + '\n', case)
            self.assertIn(message, case)
            events = tuple('message' if line.strip().startswith('to_chat(') else 'icon'
                           for line in case.splitlines()
                           if line.strip().startswith(('to_chat(', 'update_icon(')))
            self.assertEqual(events, order)
            self.assertTrue(case.rstrip().endswith('return'))

    def test_electric_flashlights_are_finite_and_take_batteries(self):
        text = source(LANTERN)
        for path in ('/obj/item/flashlight/flashlight', '/obj/item/flashlight/modern',
                     '/obj/item/flashlight/militarylight', '/obj/item/flashlight/militarylight/alt'):
            block = type_block(text, path)
            self.assertNotIn('unlimited = TRUE', block, path)
            self.assertNotIn('uses_batteries = FALSE', block, path)
        base = type_block(source(FLASHLIGHT), '/obj/item/flashlight')
        self.assertIn('var/uses_batteries = TRUE', base)
        self.assertIn('var/max_fuel', base)
        fuel = source(FUEL)
        self.assertIn('/obj/item/weapon/battery\n', fuel)
        self.assertIn('istype(W, /obj/item/weapon/battery)', proc_body(fuel, '/obj/item/flashlight/attackby'))

    def test_dynamo_flashlight_winds(self):
        block = type_block(source(LANTERN), '/obj/item/flashlight/japflashlight')
        self.assertNotIn('unlimited = TRUE', block)
        self.assertIn('uses_batteries = FALSE', block)
        body = proc_body(source(FUEL), '/obj/item/flashlight/japflashlight/proc/wind_dynamo')
        self.assertIn('do_after(user', body)
        self.assertIn('fuel = min(max_fuel', body)

    def test_burning_lights_refill_with_oil(self):
        text = source(LANTERN)
        for path in ('/obj/item/flashlight/lantern', '/obj/item/flashlight/torch', '/obj/item/flashlight/tiki_torch'):
            block = type_block(text, path)
            self.assertIn('refuel_reagents = list(', block, path)
            self.assertIn('max_fuel = ', block, path)
            self.assertIn('"fat_oil"', block, path)
        # The old lantern handler took the whole container regardless of capacity.
        self.assertNotIn('/obj/item/flashlight/lantern/attackby(', text)
        refuel = proc_body(source(FUEL), '/obj/item/flashlight/proc/refuel_from_container')
        self.assertIn('max_fuel - max(0, fuel)', refuel)

    def test_lighters_burn_fluid_and_refill(self):
        text = source(LIGHTERS)
        block = type_block(text, '/obj/item/weapon/flame/lighter')
        self.assertIn('var/fuel = ', block)
        self.assertIn('"gasoline"', block)
        self.assertIn('fuel = ', type_block(text, '/obj/item/weapon/flame/lighter/zippo'))
        drain = proc_body(text, '/obj/item/weapon/flame/lighter/process_interval')
        self.assertIn('fuel = max(0, fuel - configured_seconds)', drain)
        self.assertIn('return PROCESS_KILL', drain)
        self.assertIn('fuel <= 0', proc_body(text, '/obj/item/weapon/flame/lighter/attack_self'))
        self.assertIn('light_fuel_from_container', proc_body(source(FUEL), '/obj/item/weapon/flame/lighter/attackby'))

    def test_smartphone_torch_uses_charge(self):
        text = source(PHONE)
        self.assertIn('var/torch_charge = ', type_block(text, '/obj/item/weapon/telephone/mobile/smartphone'))
        self.assertIn('torch_charge <= 0', proc_body(text, '/obj/item/weapon/telephone/mobile/smartphone/secondary_attack_self'))
        drain = proc_body(source(FUEL), '/obj/item/weapon/telephone/mobile/smartphone/process_interval')
        self.assertIn('torch_charge - configured_seconds', drain)

    def test_torches_come_from_handles_and_return_them(self):
        fuel = source(FUEL)
        make = proc_body(fuel, '/obj/item/weapon/material/handle/attackby')
        self.assertIn('/obj/item/weapon/reagent_containers/food/snacks/animalfat', make)
        self.assertIn('make_torch(', make)
        craft = proc_body(fuel, '/obj/item/weapon/material/handle/proc/make_torch')
        self.assertIn('torch.handle_material = material.name', craft)
        burn = proc_body(fuel, '/obj/item/flashlight/torch/burn_out_light')
        self.assertIn('new(handle_loc, handle_material', burn)
        self.assertIn('refresh_light_holder_later(holder)', burn)
        loop = proc_body(source(LANTERN), '/obj/item/flashlight/proc/do_torch')
        self.assertIn('burn_out_light()', loop)
        self.assertNotIn('qdel(src)', loop)

    def test_unlit_tiki_torches_come_apart_into_handle_and_wood(self):
        fuel = source(FUEL)
        self.assertIn('var/frame_material = "wood"', type_block(source(LANTERN), '/obj/item/flashlight/tiki_torch'))
        hit = proc_body(fuel, '/obj/item/flashlight/tiki_torch/attackby')
        self.assertLess(hit.index('if (try_refuel_from_animal_fat'), hit.index('if (tiki_torch_dismantle_tool(W))'))
        self.assertIn('dismantle_tiki_torch(user)', hit)
        tool = proc_body(fuel, '/proc/tiki_torch_dismantle_tool')
        self.assertIn('is_tool(W, TOOL_HAMMER)', tool)
        self.assertIn('W.edge || W.sharp', tool)
        body = proc_body(fuel, '/obj/item/flashlight/tiki_torch/proc/dismantle_tiki_torch')
        # Mapped fixtures and lit torches stay; the do_after rechecks both.
        self.assertLess(body.index('if (unlimited)'), body.index('do_after(user'))
        self.assertLess(body.index('if (on)'), body.index('do_after(user'))
        self.assertIn('QDELETED(src) || on', body)
        self.assertIn('take_apart_tiki_torch()', body)
        apart = proc_body(fuel, '/obj/item/flashlight/tiki_torch/proc/take_apart_tiki_torch')
        self.assertIn('/obj/item/weapon/material/handle/H = new(T, M.name)', apart)
        self.assertIn('new M.stack_type(T, TIKI_TORCH_REFUND)', apart)
        self.assertIn('#define TIKI_TORCH_REFUND 2', fuel)
        crafted = source('code/game/objects/items/stacks/stack.dm')
        self.assertIn('tiki.frame_material = pole_stack.material.name', crafted)

    def test_recipes(self):
        for path in sorted((ROOT / 'config/crafting').glob('material_recipes_*.txt')):
            text = path.read_text(encoding='utf-8')
            self.assertNotRegex(text, r'(?m)^RECIPE: [^,]*,torch,/obj/item/flashlight/torch,', path.name)
        global_text = source('config/crafting/material_recipes_global.txt')
        self.assertRegex(global_text, r'(?m)^RECIPE: /material/copper/,battery,/obj/item/weapon/battery,')
        self.assertIn('"/obj/item/weapon/battery" = "electricity"', source('code/modules/research_tree/research_node.dm'))


if __name__ == '__main__':
    unittest.main()
