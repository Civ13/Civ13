"""Source checks for the chainsaw, the jackhammer's tree-felling counterpart.

No compiler, game or network. They pin the declarations that make the chainsaw
reachable (recipes, research gate, sprites) and fast at felling trees.
"""
from pathlib import Path
import re
import struct
import unittest
import zlib

ROOT = Path(__file__).resolve().parents[1]
CHAINSAW = '/obj/item/weapon/material/hatchet/chainsaw'
JACKHAMMER = '/obj/item/weapon/material/pickaxe/jackhammer'


def source(path):
    return (ROOT / path).read_text(encoding='utf-8')


def type_block(text, path):
    start = text.index('\n' + path + '\n') + 1
    end = re.search(r'\n(?=\S)', text[start + len(path) + 1:])
    return text[start:] if end is None else text[start:start + len(path) + 1 + end.start()]


def dmi_states(path):
    data = (ROOT / path).read_bytes()
    offset = 8
    while offset < len(data):
        length, kind = struct.unpack('>I4s', data[offset:offset + 8])
        chunk = data[offset + 8:offset + 8 + length]
        if kind == b'zTXt':
            keyword, rest = chunk.split(b'\0', 1)
            if keyword == b'Description':
                text = zlib.decompress(rest[1:]).decode()
                return {m[0]: int(m[1]) for m in re.findall(r'state = "([^"]*)"\n\tdirs = (\d+)', text)}
        offset += 12 + length
    return {}


class ChainsawTests(unittest.TestCase):
    def setUp(self):
        self.block = type_block(source('code/modules/1713/tools.dm'), CHAINSAW)

    def test_is_fastest_tree_felling_tool(self):
        speed = float(re.search(r'chopping_speed = ([\d.]+)', self.block)[1])
        others = [float(v) for path in ROOT.joinpath('code').rglob('*.dm')
                  for v in re.findall(r'^\tchopping_speed = ([\d.]+)', path.read_text(encoding='utf-8', errors='replace'), re.M)]
        others.remove(speed)
        self.assertLess(speed, min(others))

    def test_tree_chop_accepts_hatchet_subtypes(self):
        wild = source('code/game/objects/structures/wild.dm')
        chop = wild[wild.index('/obj/structure/wild/proc/chop_with_tool('):wild.index('/obj/structure/wild/on_break()')]
        gate = wild[wild.index('/proc/tree_chopping_tool('):wild.index('/proc/bump_choppable_tree(')]
        self.assertIn('is_tool(W, TOOL_HATCHET)', gate)
        self.assertIn('work_delay(user, CHOP_TREE_TIME, WORK_CHOP, HT)', chop)

    def test_heavy_two_handed_power_tool_like_jackhammer(self):
        for line in ('w_class = ITEM_SIZE_GARGANTUAN', 'slot_flags = SLOT_BACK', 'health = 350'):
            self.assertIn(line, self.block)

    def test_recipe_follows_every_jackhammer_recipe(self):
        files = sorted((ROOT / 'config/crafting').glob('material_recipes_*.txt'))
        jack_files = [f for f in files if JACKHAMMER in f.read_text(encoding='utf-8', errors='replace')]
        self.assertTrue(jack_files)
        for path in files:
            text = path.read_text(encoding='utf-8', errors='replace')
            self.assertEqual(JACKHAMMER in text, CHAINSAW in text, path.name)
        recipe = 'RECIPE: /material/steel/,chainsaw,' + CHAINSAW + ',12,160,0,1,tools,178,0,0,8,null'
        for path in jack_files:
            self.assertIn(recipe, path.read_text(encoding='utf-8', errors='replace'), path.name)

    def test_recipe_takes_metal_machine_parts(self):
        import json
        need = json.loads(source('config/craft_needs.json'))[CHAINSAW]
        self.assertEqual(need['tools'], ['wrench'])
        self.assertIs(need['metal_parts'], True)
        self.assertEqual(need['inputs'], {
            '/obj/item/machine_part/gear': 1,
            '/obj/item/machine_part/shaft': 1,
            '/obj/item/machine_part/bearing': 2,
            '/obj/item/machine_part/spring': 1,
            '/obj/item/machine_part/belt': 1,
        })
        needs = source('code/game/objects/items/stacks/craft_needs.dm')
        items = needs[needs.index('/proc/craft_need_items('):needs.index('// One list(')]
        self.assertIn('P.part_is_metal()', items)
        self.assertIn('craft_need_items(input_type, amount, input_candidates, metal_parts)', needs)
        self.assertIn('"metal drive chain"', needs)
        parts = source('code/modules/materials/machine_parts.dm')
        self.assertIn('(part_material in anvil_mold_costs)', parts)

    def test_jackhammer_takes_metal_machine_parts(self):
        import json
        need = json.loads(source('config/craft_needs.json'))[JACKHAMMER]
        self.assertEqual(need['tools'], ['wrench'])
        self.assertIs(need['metal_parts'], True)
        self.assertEqual(need['inputs'], {
            '/obj/item/machine_part/gear': 1,
            '/obj/item/machine_part/shaft': 1,
            '/obj/item/machine_part/bearing': 2,
            '/obj/item/machine_part/spring': 2,
        })
        recipe = 'RECIPE: /material/steel/,jackhammer,' + JACKHAMMER + ',12,160,0,1,tools,178,0,0,8,null'
        files = sorted((ROOT / 'config' / 'crafting').glob('material_recipes_*.txt'))
        jack_files = [p for p in files if JACKHAMMER in p.read_text(encoding='utf-8', errors='replace')]
        self.assertTrue(jack_files)
        for path in jack_files:
            text = path.read_text(encoding='utf-8', errors='replace')
            self.assertIn(recipe, text, path.name)
            self.assertNotIn(',jackhammer,' + JACKHAMMER + ',24,', text, path.name)

    def test_research_gate_matches_jackhammer(self):
        nodes = source('code/modules/research_tree/research_node.dm')
        self.assertIn('"' + JACKHAMMER + '" = "power_tools"', nodes)
        self.assertIn('"' + CHAINSAW + '" = "power_tools"', nodes)

    def test_sprite_states_exist(self):
        states = dmi_states('icons/obj/chainsaw.dmi')
        self.assertEqual(states.get('chainsaw'), 1)
        for state in ('chainsaw_l', 'chainsaw_r', 'chainsaw_back'):
            self.assertEqual(states.get(state), 4, state)
            self.assertIn('"' + state + '"', self.block)


class EngineMakerParts(unittest.TestCase):
    """Engines take the same metal machine parts as the chainsaw and jackhammer."""

    def setUp(self):
        self.engines = source('code/modules/1713/machinery/engines/engines.dm')
        start = self.engines.index('/obj/item/weapon/enginemaker/attack_self(')
        self.maker = self.engines[start:self.engines.index('/obj/structure/engine/proc/disconnect_cables()')]

    def test_parts_scale_with_size_and_valves(self):
        parts = self.engines[self.engines.index('/proc/enginemaker_parts(path, cc)'):self.engines.index('/proc/enginemaker_parts_text(')]
        self.assertIn('var/blocks = max(1, -round(-max(cc, 1) / 10000))', parts)
        for line in ('/obj/item/machine_part/shaft = 1', '/obj/item/machine_part/gear = 1',
                     '/obj/item/machine_part/bearing = 2 * blocks', 'parts[/obj/item/machine_part/spring] = 2 * blocks'):
            self.assertIn(line, parts)
        self.assertIn('!ispath(path, /obj/structure/engine/internal/gasoline/twostroke)', parts)

    def test_parts_must_be_metal(self):
        for name in ('/proc/machine_parts_refusal(', '/proc/take_machine_parts('):
            body = self.engines[self.engines.index(name):]
            body = body[:body.index('\n\n')]
            self.assertIn('craft_need_items(part_type, parts[part_type], candidates, TRUE)', body)
        self.assertIn('machine_parts_refusal(H, enginemaker_parts(path, cc))', self.engines)
        self.assertIn('take_machine_parts(H, enginemaker_parts(path, cc))', self.engines)

    def test_every_engine_checks_parts_before_and_after_the_wait_then_pays(self):
        chunks = self.maker.split('to_chat(H, "You start building the engine...")')[1:]
        self.assertEqual(len(chunks), 11)
        self.assertEqual(self.maker.count('else if (!enginemaker_has_parts(H, /obj/structure/engine/internal/'), 11)
        for chunk in chunks:
            path = re.search(r'= new(/obj/structure/engine/internal[\w/]*)\(', chunk)[1]
            check = chunk.index('if (!enginemaker_has_parts(H, %s, enginesize))' % path)
            steel = chunk.index('if (!enginemaker_pay_steel(H,')
            pay = chunk.index('enginemaker_pay_parts(H, %s, enginesize)' % path)
            built = chunk.index('= new' + path)
            self.assertLess(chunk.index('if (do_after(H,'), check)
            self.assertTrue(check < steel < pay < built, path)

    def test_picker_lists_the_parts(self):
        self.assertIn('"Also needs, up to 10,000 cc: [enginemaker_parts_text(path, facts[1])]"', self.engines)


class DesignSheetEngineParts(unittest.TestCase):
    """Engines built from design sheets take the engine maker's parts from their builder."""

    def test_vehicle_and_airship_sheets_check_then_take_parts(self):
        for path, refusal_proc, built in (
                ('code/modules/craft/vehicle_sheet_works.dm', '/obj/structure/car_workshop/proc/sheet_refusal(', 'A = result'),
                ('code/modules/naval/airship_yard.dm', '/obj/structure/car_workshop/airship_yard/proc/air_refusal(', 'helm = result')):
            text = source(path)
            refusal = text[text.index(refusal_proc):]
            refusal = refusal[:refusal.index('\n\n')]
            self.assertIn('machine_parts_refusal(H, engine_parts_total(D.engine_builds())', refusal, path)
            taken = text.index('take_machine_parts(H, engine_parts_total(D.engine_builds()))')
            self.assertLess(text.index(built), taken, path)
        for path in ('code/modules/craft/vehicle_draught.dm', 'code/modules/naval/air_draught.dm'):
            self.assertIn('proc/engine_builds()', source(path))

    def test_piece_by_piece_engines_take_parts_when_fitted(self):
        for path, finder in (('code/modules/1713/machinery/modular_vehicles/vehicle_projects.dm', 'sheet_piece_engines(project_done + 1)'),
                             ('code/modules/naval/slipway_draught.dm', 'draught_piece_engines(P, pieces_done + 1)')):
            text = source(path)
            check = text.index(finder)
            first = text.index('machine_parts_refusal(H, engine_parts)', check)
            second = text.index('machine_parts_refusal(H, engine_parts)', first + 1)
            take = text.index('take_machine_parts(H, engine_parts)', second)
            self.assertTrue(check < first < second < take, path)
        projects = source('code/modules/craft/vehicle_sheet_projects.dm')
        self.assertIn('/obj/structure/engine/internal/diesel/premade/submarine', projects[projects.index('proc/sheet_piece_engines('):])


class TreeBumpChopping(unittest.TestCase):
    """Walking into a tree with a chopping tool held reuses the click chop."""

    def setUp(self):
        self.wild = source('code/game/objects/structures/wild.dm')

    def proc(self, name):
        start = self.wild.index(name)
        end = self.wild.index('\n\n', start)
        return self.wild[start:end]

    def test_click_bump_and_jobs_use_the_same_chop_gate(self):
        attack = self.proc('/obj/structure/wild/attackby(')
        chop = self.proc('/obj/structure/wild/proc/chop_with_tool(')
        gate = self.proc('/proc/tree_chopping_tool(')
        self.assertIn('if (tree_chopping_tool(W))', attack)
        self.assertIn('chop_with_tool(W, user)', attack)
        self.assertIn('!tree_chopping_tool(HT)', chop)
        self.assertIn('is_tool(W, TOOL_HATCHET)', gate)

    def test_human_bump_dispatches_after_mining(self):
        carbon = source('code/game/mob/living/carbon/carbon.dm')
        bump = carbon[carbon.index('/mob/living/human/Bump('):carbon.index('/mob/living/human/slip(')]
        self.assertLess(bump.index('try_bump_mining(AM)'), bump.index('try_bump_chopping(AM)'))
        self.assertLess(bump.index('try_bump_chopping(AM)'), bump.index('\t..()'))

    def test_bump_reuses_click_chop_and_reserves_before_spawn(self):
        body = self.proc('/mob/living/human/proc/try_bump_chopping(')
        self.assertIn('bump_mining_authority()', body)
        self.assertLess(body.index('bump_chop_target = A'), body.index('perform_bump_chop(A, HT)'))
        chop = self.proc('/mob/living/human/proc/perform_bump_chop(')
        self.assertIn('set waitfor = FALSE', chop)
        self.assertIn('T.attackby(HT, src)', chop)
        self.assertIn('bump_chop_target ||', body)
        held = self.proc('/mob/living/human/proc/held_chopping_tool(')
        self.assertLess(held.index('get_active_hand()'), held.index('get_inactive_hand()'))
        self.assertNotIn('swap_hand(', body + held)

    def test_bump_chop_consumes_held_movement_key(self):
        body = self.proc('/mob/living/human/proc/try_bump_chopping(')
        self.assertLess(body.index('bump_chop_target = A'), body.index('halt_held_movement_toward(A)'))
        self.assertLess(body.index('halt_held_movement_toward(A)'), body.index('perform_bump_chop(A, HT)'))
        movement = source('code/game/mob/mob_movement.dm')
        start = movement.index('/mob/proc/halt_held_movement_toward(')
        halt = movement[start:movement.index('\n\n', start)]
        self.assertIn('held & get_dir(src, A)', halt)
        self.assertIn('movement_northsouth = null', halt)
        self.assertIn('movement_eastwest = null', halt)
        # Only a fresh key press restarts movement: the macro must not key-repeat.
        skin = source('interface/skin.dmf')
        for verb in ('startmovingup', 'startmovingdown', 'startmovingleft', 'startmovingright'):
            for block in re.findall(r'elem\s*\n\s*name = "([^"]*)"\s*\n\s*command = "\.' + verb + '"', skin):
                self.assertNotIn('+REP', block)

    def test_reservation_is_runtime_only(self):
        self.assertIn('/mob/living/human/var/tmp/obj/structure/wild/bump_chop_target', self.wild)
        functions = source('code/modules/persistence/functions.dm')
        self.assertIn('key == "bump_chop_target"', functions)


if __name__ == '__main__':
    unittest.main()
