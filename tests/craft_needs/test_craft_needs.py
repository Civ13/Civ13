"""Tools and second materials declared as data (config/craft_needs.json).

code/game/objects/items/stacks/craft_needs.dm reads the file; produce_recipe()
checks it at the start and again after the wait, and pays only then.

- Every entry names a product some catalog row makes, tool qualities the game
  knows, and input types that exist: stacks, or whole items listed in
  LOOSE_INPUTS.
- A second material is never the stack the recipe itself is made from.
- produce_recipe() checks before the wait, rechecks and pays after it, and the
  old title-matched rope blocks (which also charged "aircraft hangar" and
  "drafting set" for containing "raft") are gone.
- The Crafting window and Atlas read the same data.
"""
from pathlib import Path
import json
import re
import subprocess
import sys
import unittest

ROOT = Path(__file__).resolve().parents[2]
NEEDS = json.loads((ROOT / 'config/craft_needs.json').read_text(encoding='utf-8'))
SOURCE = (ROOT / 'code/game/objects/items/stacks/craft_needs.dm').read_text(encoding='utf-8')
STACK = (ROOT / 'code/game/objects/items/stacks/stack.dm').read_text(encoding='utf-8', errors='ignore').replace('\r', '')
GUARDS = (ROOT / 'code/game/objects/items/stacks/craft_guards.dm').read_text(encoding='utf-8').replace('\r', '')
SHEETS = (ROOT / 'code/modules/materials/material_sheets.dm').read_text(encoding='utf-8', errors='ignore')
ATLAS = (ROOT / 'scripts/build-crafting-atlas.py').read_text(encoding='utf-8')
DME = (ROOT / 'civ13.dme').read_text(encoding='utf-8', errors='ignore')


# Second inputs that are whole items, not stacks: type -> the file that defines it.
# Stack inputs declared outside material_sheets.dm.
OTHER_STACKS = {
    '/obj/item/stack/hay': 'code/modules/1713/hay.dm',
    '/obj/item/stack/teeth': 'code/modules/organs/organ_external.dm',
    '/obj/item/stack/grass_cuttings': 'code/modules/1713/animal_harvest.dm',
    '/obj/item/stack/material/aluminium': 'code/modules/1713/aluminium.dm',
    '/obj/item/stack/cable_coil': 'code/modules/1713/machinery/cables_types.dm',
}
LOOSE_INPUTS = {
    '/obj/item/machine_frame': 'code/game/objects/structures/blacksmithing/sand_casting.dm',
    '/obj/item/dentures/porcelain': 'code/modules/1713/dentistry.dm',
    '/obj/item/armor_part/lames/leather': 'code/game/objects/structures/blacksmithing/armour_parts.dm',
    '/obj/item/armor_part/lames/metal': 'code/game/objects/structures/blacksmithing/armour_parts.dm',
    '/obj/item/armor_part/rings': 'code/game/objects/structures/blacksmithing/armour_parts.dm',
    '/obj/item/armor_part/rivets': 'code/game/objects/structures/blacksmithing/armour_parts.dm',
    '/obj/item/weapon/reagent_containers/food/snacks/animalfat':
        'code/modules/reagents/reagent_containers/food/snacks/meat.dm',
    '/obj/item/machine_part/gear': 'code/modules/materials/machine_parts.dm',
    '/obj/item/machine_part/shaft': 'code/modules/materials/machine_parts.dm',
    '/obj/item/machine_part/bearing': 'code/modules/materials/machine_parts.dm',
    '/obj/item/machine_part/belt': 'code/modules/materials/machine_parts.dm',
    '/obj/item/machine_part/spring': 'code/modules/materials/machine_parts.dm',
    '/obj/item/machine_part/wheel': 'code/modules/materials/machine_parts.dm',
}


def catalog_rows():
    rows = []
    for path in sorted((ROOT / 'config/crafting').glob('material_recipes_*.txt')):
        for line in path.read_text(encoding='utf-8', errors='ignore').splitlines():
            if line.startswith('RECIPE: ') and '//' not in line:
                cols = line[len('RECIPE: '):].strip().split(',')
                if len(cols) == 13:
                    rows.append(cols)
    return rows


def default_type(stack_type):
    block = re.search(r'^' + re.escape(stack_type) + r'\n((?:\t[^\n]*\n)+)', SHEETS, re.M)
    found = re.search(r'default_type = "([^"]+)"', block[1]) if block else None
    return found[1] if found else None


class CraftNeeds(unittest.TestCase):
    def test_entries_are_well_formed(self):
        qualities = set(re.findall(r'^\t"(\w+)" = TOOL_\w+,', SOURCE, re.M))
        self.assertGreaterEqual(len(qualities), 11)
        products = {cols[2] for cols in catalog_rows()}
        self.assertTrue(NEEDS)
        for product, need in NEEDS.items():
            self.assertIn(product, products, product)
            self.assertTrue({'tools', 'inputs'} <= set(need) <= {'tools', 'inputs', 'water', 'lacing', 'hold_inputs', 'metal_parts'}, product)
            self.assertTrue(need['tools'] or need['inputs'] or need.get('water') or need.get('lacing'), product)
            if 'hold_inputs' in need:
                self.assertIs(type(need['hold_inputs']), bool, product)
                self.assertTrue(need['inputs'], product)
            if 'metal_parts' in need:
                self.assertIs(need['metal_parts'], True, product)
                self.assertTrue(any(t.startswith('/obj/item/machine_part/') for t in need['inputs']), product)
            if 'water' in need:
                self.assertIsInstance(need['water'], int, product)
                self.assertGreater(need['water'], 0, product)
            for tool in need['tools']:
                self.assertIn(tool, qualities, product)
            for input_type, amount in need['inputs'].items():
                if input_type.startswith('/obj/item/stack/'):
                    source = SHEETS
                    if input_type in OTHER_STACKS:
                        source = (ROOT / OTHER_STACKS[input_type]).read_text(encoding='utf-8', errors='ignore')
                    self.assertRegex(source, r'(?m)^' + re.escape(input_type) + r'$')
                else:
                    self.assertIn(input_type, LOOSE_INPUTS, product)
                    defined = (ROOT / LOOSE_INPUTS[input_type]).read_text(encoding='utf-8', errors='ignore')
                    self.assertRegex(defined, r'(?m)^' + re.escape(input_type) + r'$')
                self.assertIsInstance(amount, int)
                self.assertGreater(amount, 0)

    def test_machine_parts_are_reachable_wherever_their_users_are(self):
        # A recipe list that replaces the global one (race and battle maps)
        # carries the hand-made part rows whenever it has a product that
        # takes machine parts, and every part shares the first research gate,
        # so a later product never waits on an unrelated node for its parts.
        part_rows = [line for line in (ROOT / 'config/crafting/material_recipes_global.txt').read_text(encoding='utf-8').splitlines()
                     if line.startswith('RECIPE:') and ',/obj/item/machine_part/' in line and ',machine parts,' in line]
        self.assertGreaterEqual(len(part_rows), 9)
        users = {product for product, need in NEEDS.items() if any(t.startswith('/obj/item/machine_part/') for t in need['inputs'])}
        for path in sorted((ROOT / 'config/crafting').glob('material_recipes_*.txt')):
            text = path.read_text(encoding='utf-8')
            products = set(re.findall(r'^RECIPE: [^,]*,[^,]*,([^,]+),', text, re.M))
            if products & users:
                for row in part_rows:
                    self.assertIn(row, text, path.name)
        research = (ROOT / 'code/modules/research_tree/research_node.dm').read_text(encoding='utf-8', errors='ignore')
        for part in ('gear', 'shaft', 'bearing', 'spring', 'belt', 'wheel'):
            self.assertIn('"/obj/item/machine_part/%s" = "basic_tools",' % part, research)

    def test_loose_inputs_pay_whole_items(self):
        lines = SOURCE[SOURCE.index('/proc/craft_need_lines('):SOURCE.index('/proc/craft_needs_refusal(')]
        self.assertIn('ispath(input_type, /obj/item/stack)', lines)
        self.assertIn('craft_need_items(input_type, amount, input_candidates, metal_parts)', lines)
        items = SOURCE[SOURCE.index('/proc/craft_need_items('):SOURCE.index('// One list(')]
        self.assertIn('found.len >= amount', items)
        self.assertIn('return null', items)
        pay = SOURCE[SOURCE.index('/proc/craft_needs_pay('):SOURCE.index('/datum/craft_guard/needs\n')]
        self.assertIn('craft_storage_use_stack(S, line["amount"])', pay)
        self.assertIn('craft_storage_spend(H, I)', pay)
        storage = (ROOT / 'code/game/objects/items/stacks/craft_storage.dm').read_text()
        self.assertIn('qdel(I)', storage[storage.index('/proc/craft_storage_spend('):])
        self.assertEqual(NEEDS['/obj/item/machine_part/bearing']['inputs'],
                         {'/obj/item/weapon/reagent_containers/food/snacks/animalfat': 1})

    def test_second_material_is_not_the_recipe_stack(self):
        materials = dict(re.findall(r'^(/material(?:/\w+)+)\n\tname = "([^"]+)"',
                                    (ROOT / 'code/modules/materials/materials.dm').read_text(encoding='utf-8', errors='ignore'), re.M))
        for cols in catalog_rows():
            need = NEEDS.get(cols[2])
            if not need:
                continue
            paying = materials.get(cols[0].rstrip('/'))
            for stack_type in need['inputs']:
                # A loose item (a wheel, a chain) is never the stack that pays.
                if default_type(stack_type) is not None:
                    self.assertNotEqual(default_type(stack_type), paying, cols[1])

    def test_rope_products_keep_their_cost(self):
        self.assertEqual(NEEDS['/obj/structure/vehicle/raft']['inputs'], {'/obj/item/stack/material/rope': 2})
        self.assertEqual(NEEDS['/obj/structure/vehicle/carriage']['inputs'], {'/obj/item/stack/material/rope': 20,
                                                                             '/obj/item/machine_part/wheel': 4})

    def test_mechanical_crafts_reuse_machine_parts(self):
        # Wheeled things take wheels, clockwork takes gears and springs, and
        # cranked or geared machines take shafts, so one set of anvil, lathe
        # and carving parts feeds every mechanical craft.
        part = '/obj/item/machine_part/'
        expected = {
            '/obj/structure/closet/crate/cart/wooden': {part + 'wheel': 2},
            '/obj/structure/wheelbarrow': {part + 'wheel': 1},
            '/obj/structure/closet/crate/cart/limber': {part + 'wheel': 2, part + 'shaft': 1},
            '/obj/structure/fire_pump': {part + 'wheel': 2, part + 'shaft': 1},
            '/obj/structure/tower_clock': {part + 'gear': 2, part + 'shaft': 1},
            '/obj/item/navigation_instrument/chronometer': {part + 'gear': 1, part + 'spring': 1},
            '/obj/item/fitted_lock/tumbler': {part + 'spring': 1},
            '/obj/item/weapon/beartrap': {part + 'spring': 1},
            '/obj/item/door_fitting/spring_closer': {part + 'spring': 1},
            '/obj/item/door_fitting/spring_hinge': {part + 'spring': 1},
            '/obj/item/fitted_lock/latch': {part + 'spring': 1},
            '/obj/structure/spinning': {part + 'wheel': 1, part + 'belt': 1},
            '/obj/structure/workshop_machine/sewing_machine': {part + 'gear': 1, part + 'shaft': 1, part + 'belt': 1},
            '/obj/structure/well_fitting/windlass': {'/obj/item/stack/material/rope': 2, part + 'shaft': 1},
            '/obj/structure/lift_drive/steam': {part + 'gear': 1, part + 'shaft': 1, part + 'bearing': 2},
            '/obj/item/weapon/reagent_containers/glass/mortar/coffee_mill': {part + 'gear': 1, part + 'shaft': 1},
            '/obj/item/weapon/turnspit': {part + 'gear': 1, part + 'spring': 1},
        }
        for product, inputs in expected.items():
            self.assertEqual(NEEDS[product]['inputs'], inputs, product)
        # Watches, clocks, chronometers and locks are fine metal work.
        for product in ('/obj/item/clothing/gloves/watch/watch', '/obj/structure/sign/clock',
                        '/obj/item/navigation_instrument/chronometer', '/obj/item/fitted_lock/combination'):
            self.assertIs(NEEDS[product].get('metal_parts'), True, product)
        # Machines with fitted part slots are built with their standard parts
        # (machine_slots.dm), so they must not also charge loose parts.
        slots = (ROOT / 'code/modules/materials/machine_slots.dm').read_text(encoding='utf-8', errors='ignore')
        table = slots[slots.index('/proc/machine_slot_tables_table()'):]
        table = table[:table.index('\n\n')]
        for slotted in re.findall(r'^\t(/obj/[\w/]+) = list\(', table, re.M):
            self.assertFalse(any(t.startswith(part) for t in NEEDS.get(slotted, {}).get('inputs', {})), slotted)

    def test_produce_recipe_checks_then_pays_after_the_wait(self):
        body = STACK[STACK.index('/obj/item/stack/proc/produce_recipe('):STACK.index('/obj/item/stack/proc/crafting_stack_accessible(')]
        first = body.index('craft_needs_refusal(H, recipe, quantity, src)')
        wait = body.index('CRAFT_GUARD_FINISH')
        second = body.index('craft_needs_refusal(H, recipe, quantity, src)', first + 1)
        use = body.index('if (use(required, (joinery || carving) ? null : H))')
        pay = body.index('craft_needs_pay(H, recipe, quantity, src, wall_materials, paid_parts)')
        self.assertLess(first, wait)
        self.assertLess(wait, second)
        self.assertLess(second, use)
        self.assertLess(use, pay)
        self.assertLess(pay, body.index('trial_craft_ruined('))
        self.assertNotIn('do_after', body[second:pay])
        self.assertNotIn('sleep(', body[second:pay])
        self.assertEqual(body.count('craft_needs_pay('), 1)

    def test_gong_requires_five_ingots_in_one_held_stack_in_crafting_and_atlas(self):
        spec = NEEDS['/obj/structure/gong']
        self.assertEqual(spec['inputs'], {'/obj/item/stack/material/bronze': 5})
        self.assertIs(spec['hold_inputs'], True)
        atlas = json.loads((ROOT / 'UI/crafting-atlas.json').read_text(encoding='utf-8'))
        gongs = [row for row in atlas['recipes'] if row['name'] == 'gong']
        self.assertTrue(gongs)
        for row in gongs:
            self.assertIn(('/material/bronze', '5'), [(item['id'], item['quantity']) for item in row['inputs']])
            self.assertIn('held in your hands (one stack per material)', row['conditions'])
        self.assertNotIn('findtext(recipe.title, "gong")', STACK)

    def test_title_matched_rope_blocks_are_gone(self):
        self.assertNotIn('at least 20 ropes', STACK)
        self.assertNotIn('stack of 2 ropes', STACK)
        self.assertNotIn('findtext(recipe.title, "raft")', STACK)

    def test_candidates_are_bounded_to_equipment_and_loose_touch_range(self):
        candidates = SOURCE[SOURCE.index('/proc/craft_need_candidates('):SOURCE.index('/proc/craft_need_tool(')]
        self.assertIn('slot_equipment_priority', candidates)
        self.assertIn('++visited > 64', candidates)
        self.assertNotIn('.contents', candidates)
        self.assertNotIn('get_contents', candidates)
        self.assertIn('range(1, site)', candidates)
        self.assertIn('T.Adjacent(H)', candidates)

    def test_window_and_atlas_read_the_same_data(self):
        self.assertIn('/datum/craft_guard/needs/describe_lines(', SOURCE)
        self.assertIn('G.describe_lines(H, R, paying)', GUARDS)
        self.assertIn('config/craft_needs.json', ATLAS)
        self.assertIn('craft_needs.dm', DME)
        self.assertIn("need.get('water')", ATLAS)

    def test_water_is_drawn_from_a_container_or_running_water(self):
        self.assertIn('if (spec["water"])', SOURCE)
        self.assertIn('craft_need_water(H, water, candidates)', SOURCE)
        self.assertIn('C.reagents.remove_reagent("water", line["amount"])', SOURCE)
        for product in ('/obj/item/weapon/clay/advclaybricks', '/obj/item/weapon/clay/advclaybricks/cement', '/obj/item/weapon/paper'):
            self.assertEqual(NEEDS[product].get('water'), 10, product)


    def test_logs_and_sawn_planks_both_pay_for_wood(self):
        # Player report 2026-11-16: the iron sickle asked for a "wooden plank"
        # (the log stack's old name) and never counted a sawn plank.
        self.assertIn('/obj/item/stack/material/wood = list(/obj/item/stack/material/woodplank)', SOURCE)
        self.assertIn('/obj/item/stack/material/wood = "wood (a log or a plank)"', SOURCE)
        stack = SOURCE[SOURCE.index('/proc/craft_need_stack('):SOURCE.index('// The loose items')]
        self.assertIn('craft_need_alternates[stack_type]', stack)
        self.assertIn('istype(S, accepted_type)', stack)
        self.assertNotIn('istype(S, stack_type)', stack)
        lines = SOURCE[SOURCE.index('/proc/craft_need_lines('):SOURCE.index('/proc/craft_needs_refusal(')]
        self.assertIn('craft_need_input_names[input_type]', lines)
        self.assertIn('[amount] [shown_name] (held, worn, or within reach or in storage beside you)', lines)
        for product, need in NEEDS.items():
            self.assertNotIn('/obj/item/stack/material/woodplank', need['inputs'], product)


    def test_loose_adjacent_tools_and_materials_use_real_touch_reach(self):
        loose = SOURCE.split('/proc/craft_nearby_loose_item(', 1)[1].split('\n/', 1)[0]
        for condition in ('QDELETED(I)', 'I.anchored', '!isturf(I.loc)', 'target == site',
                          'isturf(H.loc)', '!target.density', 'I.Adjacent(H)',
                          'I.extraction_surface_source', 'I.magic_repo_id', 'I.invisibility > H.see_invisible'):
            self.assertIn(condition, loose)
        candidates = SOURCE.split('/proc/craft_need_candidates(', 1)[1].split('\n/', 1)[0]
        self.assertIn('range(1, site)', candidates)
        self.assertIn('for (var/obj/item/I in storey_contents(T, H))', candidates)
        self.assertIn('if (craft_nearby_loose_item(H, I))', candidates)
        self.assertNotIn('get_contents', candidates)

    def test_tool_handle_sheets_match_their_script(self):
        done = subprocess.run([sys.executable, str(ROOT / 'tests/sprites/create_tool_handle.py'), '--check'], capture_output=True, text=True)
        self.assertEqual(done.returncode, 0, done.stdout + done.stderr + 'rerun tests/sprites/create_tool_handle.py')
        misc = (ROOT / 'code/game/objects/items/weapons/material/misc.dm').read_text(encoding='utf-8', errors='ignore').replace('\r', '')
        handle = misc.split('/obj/item/weapon/material/handle\n', 1)[1].split('\n/', 1)[0]
        for needle in ("icon = 'icons/obj/tool_handle.dmi'", 'icon_state = "handle"', 'item_state = "handle"',
                       "slot_l_hand_str = 'icons/mob/items/lefthand_tool_handle.dmi'", "slot_r_hand_str = 'icons/mob/items/righthand_tool_handle.dmi'",
                       "icon_override = 'icons/mob/tool_handle_worn.dmi'", 'item_state_slots = list(slot_shoulder_str = "handle_shoulder")'):
            self.assertIn(needle, handle)

    def test_gold_laurel_crown_requires_leaf_stack_and_gold_hand(self):
        imperial_header = 'else if (istype(src, /obj/item/stack/material/leaf) && findtext(recipe.title, "imperial gold laurel crown"))'
        standard_header = 'else if (istype(src, /obj/item/stack/material/leaf) && findtext(recipe.title, "gold laurel crown"))'
        leaf_header = 'else if (findtext(recipe.title, "leaf crown") || findtext(recipe.title, "ceremonial leaf crown"))'
        imp_idx = STACK.index(imperial_header)
        std_idx = STACK.index(standard_header)
        leaf_idx = STACK.index(leaf_header)
        self.assertLess(imp_idx, std_idx)
        self.assertLess(std_idx, leaf_idx)
        self.assertNotIn('one your hands', STACK[imp_idx:leaf_idx])
        for label, block in (('imperial', STACK[imp_idx:std_idx]), ('standard', STACK[std_idx:leaf_idx])):
            with self.subTest(branch=label):
                self.assertIn('\t\t\telse\n\t\t\t\tto_chat(user, SPAN_WARNING("Hold at least 1 gold in one hand."))\n\t\t\t\tsecondary_refund(H)\n\t\t\t\treturn', block)
                self.assertEqual(block.count('secondary_refund(H)'), 4)
        self.assertIn('Hold at least 3 leaves in one hand.', STACK[imp_idx:std_idx])
        self.assertIn('Hold at least 6 leaves in one hand.', STACK[std_idx:leaf_idx])
        # Pure-gold crown recipes in carib/gorilla/pygmy must bypass the leaf branch.
        for race in ('carib', 'gorilla', 'pygmy'):
            text = (ROOT / 'config/crafting' / f'material_recipes_{race}.txt').read_text(encoding='utf-8')
            self.assertRegex(text, r'(?m)^RECIPE: /material/gold/,gold laurel crown,')

    def test_plague_doctor_or_fire_lance_and_goose_totem(self):
        self.assertIn('findtext(recipe.title, "plague doctor mask") || findtext(recipe.title, "plague doctor suit") || findtext(recipe.title, "plague doctor hat")', STACK)
        self.assertNotIn('"plague doctor suit") | findtext(', STACK)
        self.assertIn('\n\tif (findtext(recipe.title, "fire lance"))\n\t\tif (!istype(H.l_hand, /obj/item/weapon/material/spear)', STACK)
        goose = STACK.split('if (H.original_job_title == "Red Goose Tribesman")', 1)[1].split('else if', 1)[0]
        self.assertIn('newtotem.name = "Stone Goose Totem"', goose)
        self.assertNotIn('customname = "Stone Goose Totem"', goose)

    def test_wood_armor_takes_its_wood_from_the_recipe_pile_alone(self):
        # Most people make it of planks and some of logs: asking for logs in the hand refused it to everyone else.
        text = (ROOT / 'config/crafting/material_recipes_global.txt').read_text(encoding='utf-8')
        self.assertRegex(text, r'(?m)^RECIPE: /material/wood/soft/,primitive wood armor,')
        block = STACK.split('else if (findtext(recipe.title, "primitive wood armor"))', 1)[1].split('else if (findtext(recipe.title, "primitive bone hair-pipe armor"))', 1)[0]
        self.assertNotIn('/obj/item/stack/material/wood', block)
        self.assertIn('var/needed = 3 * quantity', block)
        self.assertEqual(block.count('amount >= needed'), 2)
        self.assertEqual(block.count(', needed, H)'), 2)
        self.assertEqual(block.count('secondary_refund(H)'), 3)
        self.assertIn('\t\telse\n\t\t\tto_chat(user, SPAN_WARNING("Hold at least [needed] rope', block)

    def test_legacy_secondary_material_branches_scale_and_refuse_missing_other_hand(self):
        self.assertNotIn('one your hands', STACK)
        cases = (
            ('else if (recipe.result_type == /obj/structure/sawmill/powered)', 'var/needed = 1 * quantity', 'else if (recipe.result_type == /obj/structure/religious/totem)'),
            ('else if (findtext(recipe.title, "bell stand"))', 'var/needed = 3 * quantity', 'else if (findtext(recipe.title, "chimalli"))'),
            ('else if (findtext(recipe.title, "chimalli"))', 'var/needed = 2 * quantity', 'else if (findtext(recipe.title, "aztec harness"))'),
            ('else if (findtext(recipe.title, "aztec harness"))', 'var/needed = (2 * quantity) / 10', 'else if (findtext(recipe.title, "primitive wood armor"))'),
            ('else if (findtext(recipe.title, "primitive bone hair-pipe armor"))', 'var/needed = 3 * quantity', 'else if (findtext(recipe.title, "doge hat"))'),
            ('else if (findtext(recipe.title, "leaf crown") || findtext(recipe.title, "ceremonial leaf crown"))', 'var/needed = 2 * quantity', 'else if (findtext(recipe.title, "fiendish headdress"))'),
            ('else if (findtext(recipe.title, "black african mask") || findtext(recipe.title, "ceremonial black african mask"))', 'var/needed = 2 * quantity', '/*\n\telse if (findtext(recipe.title, "armorbench"))'),
            ('else if (findtext(recipe.title, "fortress wall"))', 'var/needed = 8 * quantity', 'else if (findtext(recipe.title, "sandstone fortress wall"))'),
            ('else if (findtext(recipe.title, "sandstone fortress wall"))', 'var/needed = 5 * quantity', 'else if (findtext(recipe.title, "purple arabic turban helmet")'),
            ('else if (findtext(recipe.title, "grandfather clock"))', 'var/needed = 2 * quantity', 'else if (findtext(recipe.title, "standing clock"))'),
            ('else if (findtext(recipe.title, "standing clock"))', 'var/needed = 2 * quantity', 'else if (findtext(recipe.title, "wooden house door"))'),
            ('else if (findtext(recipe.title, "wooden house door"))', 'var/needed = 2 * quantity', 'else if (findtext(recipe.title, "plague doctor mask"))'),
            ('else if (findtext(recipe.title, "khepresh war crown"))', 'var/needed = 1 * quantity', 'else if (findtext(recipe.title, "steppe leather helmet"))'),
            ('else if (findtext(recipe.title, "steppe leather helmet"))', 'var/needed = 2 * quantity', 'else if (findtext(recipe.title, "leather skullcap helmet"))'),
            ('else if (findtext(recipe.title, "leather skullcap helmet"))', 'var/needed = 2 * quantity', 'else if (findtext(recipe.title, "television"))'),
            ('else if (findtext(recipe.title, "television"))', 'var/needed = 4 * quantity', 'else if (needs_drill_steel(recipe))'),
            ('else if (findtext(recipe.title, "brown napoleonic bearskin hat"))', 'var/needed = 2 * quantity', 'else if (findtext(recipe.title, "black napoleonic bearskin hat"))'),
            ('else if (findtext(recipe.title, "black napoleonic bearskin hat"))', 'var/needed = 2 * quantity', 'else if (findtext(recipe.title, "white napoleonic bearskin hat"))'),
            ('else if (findtext(recipe.title, "white napoleonic bearskin hat"))', 'var/needed = 2 * quantity', '// Vertically paired sleeves'),
        )
        for start, needed_expr, end in cases:
            with self.subTest(branch=start):
                block = STACK.split(start, 1)[1].split(end, 1)[0]
                self.assertIn(needed_expr, block)
                self.assertEqual(block.count('amount >= needed'), 2)
                self.assertEqual(block.count(', needed, H)'), 2)
                self.assertEqual(block.count('secondary_refund(H)'), 5 if 'sawmill' in start else 4)
                self.assertIn('\t\t\telse\n\t\t\t\tto_chat(user, SPAN_WARNING("Hold at least [needed]' if 'sawmill' not in start else '\t\telse\n\t\t\tto_chat(user, SPAN_WARNING("Hold at least [needed]', block)


if __name__ == '__main__':
    unittest.main()
