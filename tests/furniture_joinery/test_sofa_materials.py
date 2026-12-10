"""Fixed-art sofa material and chair rotation checks using production-body adapters."""
import importlib.util
import json
from pathlib import Path
import re
import sys
from types import SimpleNamespace as NS
import unittest

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / 'tests/primitive_woodworking'))
from source_adapter import block, compile_body
BED = (ROOT / 'code/game/objects/structures/stool_bed_chair_nest/bed.dm').read_text()
STOOL = (ROOT / 'code/game/objects/structures/stool_bed_chair_nest/stools.dm').read_text()
PADDING_CALLERS = (
    (BED, '/obj/structure/bed/attackby('),
    (STOOL, '/obj/item/weapon/stool/attackby('),
)
BASES = ('/obj/structure/bed/sofa', '/obj/structure/bed/chair/sofa')
KINDS = tuple(base + suffix for base in BASES for suffix in ('', '/left', '/right'))


def disassembly_setting(kind):
    value = True  # /obj/structure default
    chairs = (ROOT / 'code/game/objects/structures/stool_bed_chair_nest/chairs.dm').read_text()
    parts = kind.split('/')
    for end in range(2, len(parts) + 1):
        path = '/'.join(parts[:end])
        for source in (BED, chairs):
            if re.search('^' + re.escape(path) + r'\n', source, re.M):
                match = re.search(r'\tnot_disassemblable = (TRUE|FALSE)', block(source, path + '\n'))
                if match:
                    value = match[1] == 'TRUE'
    return value


def material_stack(material='cloth', amount=3):
    stack = NS(type='/obj/item/stack/material/' + material, amount=amount,
               material=NS(name=material, flags=1))
    stack.use = lambda count: setattr(stack, 'amount', stack.amount - count)
    return stack


def padding_parent(furniture, stock, caller=PADDING_CALLERS[0], *, floor=None):
    events = []
    env = dict(istype=lambda obj, kind: getattr(obj, 'type', '').startswith(kind),
               MATERIAL_PADDING=1, to_chat=lambda user, message: events.append(('chat', message)),
               qdel=lambda item: events.append(('delete', item)),
               get_turf=lambda item: floor)
    # Project the shared proc and each caller's stack branch from production.
    signature = '/proc/prepare_furniture_padding('
    helper = block(BED, signature)
    helper = (helper.replace('\n\tvar/padding_type\n', '\n\tvar/padding_type = null\n')
              .replace('"[padding_stack.material.name]"', 'padding_stack.material.name')
              .replace(r'\The [furniture]', 'The furniture')
              .replace(r'\the [furniture]', 'the furniture'))
    env['prepare_furniture_padding'], _ = compile_body(
        helper, signature, 'furniture,stock,user,installed_padding', env)
    body, signature = caller
    source = block(body, signature)
    stack_branch = source.index('if (istype(W,/obj/item/stack))')
    wirecutters = source.index('\n\telse if (istype(W, /obj/item/weapon/wirecutters))', stack_branch)
    action, _ = compile_body(signature + '\n\t' + source[stack_branch:wirecutters],
                             signature, 'self,W,user', env, ('padding_material', 'add_padding'))
    user = NS(drop_from_inventory=lambda item: events.append(('drop', item)))
    action(furniture, stock, user)
    return events


def recovery_environment(outputs):
    materials = (ROOT / 'code/modules/materials/materials.dm').read_text()
    def construct(kind, loc):
        item = NS(type=kind, loc=loc, amount=1)
        outputs.append(item)
        return item
    generic = block(materials, '/material/proc/place_sheet(').replace(
        'return new stack_type(target)', 'return construct(stack_type, target)')
    place, _ = compile_body(generic, '/material/proc/place_sheet(', 'self,target',
                            dict(construct=construct), ('stack_type',))
    def material(name):
        body = block(materials, '/material/' + name + '\n')
        stack = re.search(r'\tstack_type = (/[\w/]+)', body)
        datum = NS(type='/material/' + name, stack_type=stack[1] if stack else None)
        datum.place_sheet = lambda site: place(datum, site)
        return datum
    factory = block(BED, '/proc/furniture_padding_sheet(')
    factory = re.sub(r'return new (/[\w/]+)\(([^\n]*)\)',
                     lambda m: 'return construct(' + json.dumps(m[1]) + ', ' + m[2] + ')', factory)
    sheet, _ = compile_body(factory, '/proc/furniture_padding_sheet(', 'padding,site',
                            dict(construct=construct))
    return material, dict(furniture_padding_sheet=sheet, construct=construct,
                         get_turf=lambda obj: 'floor')


class ChairRotationTests(unittest.TestCase):
    def test_turn_verbs_preserve_admission_and_direction(self):
        source = (ROOT / 'code/game/objects/structures/stool_bed_chair_nest/chairs.dm').read_text()
        chair_path = '/obj/structure/bed/chair'
        floor = object()
        mouse_type = '/mob/living/simple_animal/mouse'
        human = NS(loc=floor, stat=0, restrained=lambda: False)
        actors = {
            'human': human,
            'mouse': NS(**vars(human), type=mouse_type),
            'off turf': NS(loc=object(), stat=0, restrained=lambda: False),
            'incapacitated': NS(loc=floor, stat=1, restrained=lambda: False),
            'restrained': NS(loc=floor, stat=0, restrained=lambda: True),
            'no actor': None,
        }
        config = NS(ghost_interaction=False)
        rotate, _ = compile_body(source, chair_path + '/proc/rotate_chair(', 'self,user,angle', {
            'config': config,
            'istype': lambda actor, kind: getattr(actor, 'type', None) == kind,
            'isturf': lambda site: site is floor,
            'turn': lambda direction, angle: (direction, angle),
        }, ('set_dir', 'dir'))
        for name, angle in (('right', -90), ('left', 90)):
            signature = chair_path + '/verb/rotate_' + name + '('
            header, *body = block(source, signature).splitlines()
            self.assertEqual(body[:3], [f'\tset name = "Rotate {name.title()}"',
                                       '\tset category = null', '\tset src in oview(1)'])
            verb, _ = compile_body('\n'.join([header, *body[3:]]), signature, 'self,usr', {},
                                   ('rotate_chair',))
            for ghost_interaction in (False, True):
                config.ghost_interaction = ghost_interaction
                for kind, actor in actors.items():
                    with self.subTest(verb=name, enabled=ghost_interaction, actor=kind):
                        turns = []
                        chair = NS(dir='north', set_dir=turns.append)
                        chair.rotate_chair = lambda user, degrees: rotate(chair, user, degrees)
                        verb(chair, actor)
                        expected = [('north', angle)] if ghost_interaction or kind == 'human' else []
                        self.assertEqual(turns, expected)


class SofaMaterials(unittest.TestCase):
    def test_prison_stool_constructor_retains_zero_force(self):
        source = (ROOT / 'code/game/objects/structures/stool_bed_chair_nest/stools.dm').read_text()
        base = block(source, '/obj/item/weapon/stool/New(')
        assignment = next(line for line in base.splitlines() if 'force = round(' in line)
        parent, _ = compile_body('/fixture\n' + assignment, '/fixture', 'self',
                                 {'round': round}, ('force', 'material'))
        subtype = block(source, '/obj/item/weapon/stool/prison/New(')
        subtype = subtype.replace('..(newloc, new_material, new_padding_material)', '..()')
        subtype = subtype.replace('initial(force)', 'initial_force')

        def construct(body):
            stool = NS(force=0, material=NS(get_blunt_damage=lambda: 18))
            run, _ = compile_body(body, '/obj/item/weapon/stool/prison/New(', 'self',
                                  {'parent_new': lambda: parent(stool), 'initial_force': 0}, ('force',))
            run(stool)
            return stool.force

        ordinary = NS(force=10, material=NS(get_blunt_damage=lambda: 18))
        parent(ordinary)
        self.assertEqual(ordinary.force, 7)
        self.assertEqual(construct(subtype), 0)
        # Omission control: the parent assignment alone reproduces the bug.
        self.assertEqual(construct(subtype.replace('\n\tforce = initial_force', '')), 7)

    def test_padding_recovery_pays_exact_identity_or_keeps_unrecoverable_padding(self):
        for source, signature in ((BED, '/obj/structure/bed/proc/remove_padding('),
                ((ROOT / 'code/game/objects/structures/stool_bed_chair_nest/stools.dm').read_text(),
                 '/obj/item/weapon/stool/proc/remove_padding(')):
            for name, stack_name in (('cloth', 'cloth'), ('leather', 'leather'),
                                     ('cotton', 'cotton'), ('leather/dark', None)):
                with self.subTest(signature=signature, material=name):
                    outputs = []
                    make_material, env = recovery_environment(outputs)
                    material = make_material(name)
                    furniture = NS(padding_material=material, update_icon=lambda: None)
                    remove, _ = compile_body(source, signature, 'self',
                        env,
                        ('padding_material', 'update_icon'))
                    self.assertEqual(bool(remove(furniture)), bool(stack_name))
                    if stack_name:
                        self.assertIsNone(furniture.padding_material)
                        self.assertEqual([(x.type, x.amount) for x in outputs],
                                         [('/obj/item/stack/material/' + stack_name, 1)])
                        self.assertFalse(remove(furniture))
                        self.assertEqual(len(outputs), 1)
                    else:
                        self.assertIs(furniture.padding_material, material)
                        self.assertEqual(outputs, [])

    def test_all_six_fixed_art_types_refuse_stacks_without_debit(self):
        for kind in KINDS:
            parent = next(base for base in BASES if kind == base or kind.startswith(base + '/'))
            # /bed/chair/sofa is not a descendant of /bed/sofa.
            source = block(BED, parent + '/attackby(')
            for material in ('cloth', 'leather', 'steel'):
                with self.subTest(kind=kind, material=material):
                    calls = []
                    stock = material_stack(material)
                    action, _ = compile_body(source, parent + '/attackby(', 'self,W,user',
                        dict(istype=lambda obj, path: obj.type.startswith(path),
                             to_chat=lambda *args: None, SPAN_NOTICE=lambda text: text,
                             parent_new=lambda: calls.append('parent')))
                    action(NS(), stock, None)
                    self.assertEqual((stock.amount, calls), (3, []))
                    action(NS(), NS(type='/obj/item/weapon/wrench'), None)
                    self.assertEqual(calls, ['parent'])

    def test_existing_noop_padding_path_is_an_explicit_loss_control(self):
        for parent in BASES:
            source = block(BED, parent + '/add_padding(')
            self.assertEqual(source.splitlines()[1].strip(), 'return')
            sofa = NS(padding_material=None, loc=NS(type='/turf'), add_padding=lambda kind: None)
            stock = material_stack()
            padding_parent(sofa, stock)
            self.assertEqual(stock.amount, 2)
            self.assertIsNone(sofa.padding_material)

    def test_supported_furniture_padding_pays_and_records_material(self):
        floor = NS(type='/turf')
        for caller in PADDING_CALLERS:
            for material in ('cloth', 'leather'):
                with self.subTest(caller=caller[1], material=material):
                    furniture = NS(padding_material=None, loc=NS(type='/mob'))
                    stock = material_stack(material, amount=1)

                    def use_last_sheet(count):
                        stock.amount -= count
                        stock.material = None

                    def apply_padding(kind):
                        self.assertEqual(stock.amount, 0)
                        self.assertIs(furniture.loc, floor)
                        furniture.padding_material = kind

                    stock.use = use_last_sheet
                    furniture.add_padding = apply_padding
                    events = padding_parent(furniture, stock, caller, floor=floor)
                    self.assertEqual(furniture.padding_material, material)
                    self.assertEqual(events, [('drop', furniture), ('chat', 'You add padding to the furniture.')])

    def test_furniture_padding_rejects_ineligible_stock_before_placement(self):
        for caller in PADDING_CALLERS:
            with self.subTest(caller=caller[1]):
                held = NS(type='/mob')
                furniture = NS(padding_material='cloth', loc=held)
                empty = material_stack(amount=0)
                stock = material_stack('wood')
                stock.material.flags = 0
                non_material = NS(type='/obj/item/stack', amount=2)
                missing_material = material_stack()
                missing_material.material = None

                self.assertEqual(padding_parent(furniture, empty, caller),
                                 [('chat', 'The furniture is already padded.')])
                furniture.padding_material = None
                self.assertEqual(padding_parent(furniture, empty, caller),
                                 [('drop', empty), ('delete', empty)])
                for rejected in (stock, non_material, missing_material):
                    self.assertEqual(padding_parent(furniture, rejected, caller),
                                     [('chat', 'You cannot pad the furniture with that.')])
                self.assertEqual((stock.amount, non_material.amount, missing_material.amount), (3, 2, 3))
                self.assertIs(furniture.loc, held)

    def test_actual_hammer_dispatch_preserves_sofas_and_unrelated_bed(self):
        spec = importlib.util.spec_from_file_location('sofa_refund_adapter', Path(__file__).with_name('test_bedroll.py'))
        helper = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(helper)
        for parent in BASES:
            self.assertIn('not_disassemblable = TRUE', block(BED, parent + '\n'))
            for suffix in ('', '/left', '/right'):
                with self.subTest(kind=parent + suffix):
                    f = helper.Bedding()
                    sofa = NS(type=parent + suffix, padding_material=None, loc='floor', contents=[],
                              not_disassemblable=disassembly_setting(parent + suffix), deleted=False)
                    hammer = NS(type='/obj/item/weapon/hammer')
                    action = helper.procedure('', f.env, hammer=True)
                    action(sofa, None, hammer)
                    self.assertFalse(sofa.deleted)
                    self.assertEqual(f.objects, [])
                    # The old inherited FALSE enters the real wood-producing branch.
                    sofa.not_disassemblable = False
                    action(sofa, None, hammer)
                    self.assertTrue(sofa.deleted)
                    self.assertEqual(f.objects[-1].type, '/obj/item/stack/material/wood')
        self.assertIn('not_disassemblable = FALSE', block(BED, '/obj/structure/bed\n'))
        self.assertFalse(disassembly_setting('/obj/structure/bed/wood'))

    def hammer_case(self, kind, padding_name, after=lambda obj: True):
        outputs = []
        make_material, env = recovery_environment(outputs)
        padding = make_material(padding_name) if padding_name else None
        furniture = NS(type=kind, padding_material=padding, material=make_material('wood'),
                       loc='floor', contents=[], not_disassemblable=False, deleted=False,
                       update_icon=lambda: None)
        env.update(qdel=lambda obj: setattr(obj, 'deleted', True),
                   do_after=lambda *args: after(furniture),
                   do_ship_fixture_after=lambda *args: after(furniture),
                   QDELETED=lambda obj: obj.deleted,
                   to_chat=lambda *args: None, SPAN_NOTICE=lambda text: text,
                   playsound=lambda *args: None,
                   istype=lambda obj, path: getattr(obj, 'type', '').startswith(path))
        stool = kind.startswith('/obj/item/weapon/stool')
        source = (ROOT / 'code/game/objects/structures/stool_bed_chair_nest/stools.dm').read_text() if stool else BED
        prefix = '/obj/item/weapon/stool' if stool else '/obj/structure/bed'
        remove, _ = compile_body(source, prefix + '/proc/remove_padding(', 'self', env,
                                ('padding_material', 'update_icon'))
        furniture.remove_padding = lambda: remove(furniture)
        hammer = NS(type='/obj/item/weapon/hammer')
        if stool:
            dismantle, _ = compile_body(source, prefix + '/proc/dismantle(', 'self', env,
                                        ('material', 'padding_material'))
            furniture.dismantle = lambda: dismantle(furniture)
            branch = block(source, prefix + '/attackby(')
            branch = branch[:branch.index('\n\telse if (istype(W,/obj/item/stack))')]
            action, _ = compile_body(branch, prefix + '/attackby(', 'self,W,user', env,
                                    ('padding_material', 'remove_padding', 'dismantle', 'loc'))
            action(furniture, hammer, None)
        else:
            # This fixture has no Persistence registration or player client.
            furniture.persistence_bed_notice_recipient = lambda user: None
            furniture.strip_modular_upholstery = lambda: None
            spec = importlib.util.spec_from_file_location('padding_hammer_adapter', Path(__file__).with_name('test_bedroll.py'))
            helper = importlib.util.module_from_spec(spec)
            spec.loader.exec_module(helper)
            helper.procedure('', env, hammer=True)(furniture, None, hammer)
        return furniture, padding, outputs

    def test_actual_hammer_paths_recover_padding_or_preserve_everything(self):
        for kind in ('/obj/structure/bed/wood', '/obj/item/weapon/stool/wood'):
            for name in ('cloth', 'leather', 'leather/dark', None):
                with self.subTest(kind=kind, padding=name):
                    furniture, padding, outputs = self.hammer_case(kind, name)
                    if name == 'leather/dark':
                        self.assertFalse(furniture.deleted)
                        self.assertIs(furniture.padding_material, padding)
                        self.assertEqual(outputs, [])
                    else:
                        self.assertTrue(furniture.deleted)
                        self.assertIsNone(furniture.padding_material)
                        expected = ['/obj/item/stack/material/wood']
                        if name:
                            expected.append('/obj/item/stack/material/' + name)
                        self.assertCountEqual([x.type for x in outputs], expected)
                        self.assertTrue(all(x.amount == 1 for x in outputs))

    def test_bed_hammer_cancellation_and_late_unmapped_padding_have_no_output(self):
        for after in (lambda obj: False,
                      lambda obj: setattr(obj, 'padding_material', NS(type='/material/leather/dark',
                                          place_sheet=lambda site: None)) or True):
            furniture, padding, outputs = self.hammer_case('/obj/structure/bed/wood', 'cloth', after)
            self.assertFalse(furniture.deleted)
            self.assertIsNotNone(furniture.padding_material)
            self.assertEqual(outputs, [])
        # The shared hammer path for non-bed structures stays outside the new guard.
        furniture, padding, outputs = self.hammer_case('/obj/structure/wooden_control', None)
        self.assertTrue(furniture.deleted)
        self.assertEqual([x.type for x in outputs], ['/obj/item/stack/material/wood'])

    def test_existing_sofa_costs_research_and_art_are_preserved(self):
        rows = [r for r in json.loads((Path(__file__).parent / 'legacy-furniture.json').read_text())
                if any(',' + base + suffix + ',' in r['row'] for base in BASES for suffix in ('', '/left', '/right'))]
        self.assertTrue(rows)
        for row in rows:
            self.assertIn(row['row'], (ROOT / row['file']).read_text().splitlines())
        nodes = (ROOT / 'code/modules/research_tree/research_node.dm').read_text()
        for kind in KINDS[:3]:
            self.assertIn('"' + kind + '" = "fine_furniture"', nodes)
        for base in BASES:
            self.assertIn("icon = 'icons/obj/junk.dmi'", block(BED, base + '\n'))

    def test_nonwood_comfy_frame_cannot_use_generic_wood_recovery(self):
        chairs = (ROOT / 'code/game/objects/structures/stool_bed_chair_nest/chairs.dm').read_text()
        self.assertIn('not_disassemblable = TRUE', block(chairs, '/obj/structure/bed/chair/comfy\n'))
        for subtype in re.findall(r'^(/obj/structure/bed/chair/comfy[^\s(]*)\n', chairs, re.M):
            self.assertTrue(disassembly_setting(subtype), subtype)

    def test_comfy_chair_presets_keep_frame_and_padding(self):
        chairs = (ROOT / 'code/game/objects/structures/stool_bed_chair_nest/chairs.dm').read_text()
        comfy = '/obj/structure/bed/chair/comfy'
        expected = {
            'brown': 'leather', 'red': 'carpet', 'teal': 'teal', 'black': 'black',
            'green': 'green', 'purp': 'purple', 'blue': 'blue', 'beige': 'beige', 'lime': 'lime',
        }
        presets = dict(re.findall(r'^' + comfy + r'/([\w/]+)\n\tpreset_padding = "(\w+)"$', chairs, re.M))
        self.assertEqual(presets, expected)

        signature = comfy + '/New('
        source = block(chairs, signature)
        # Adapt parent calls, including BYOND's implicit argument forwarding.
        source = source.replace('..()', '..(newloc, new_material, new_padding_material)')
        source = source.replace('..(', 'parent_new(')
        calls = []
        constructor, _ = compile_body(source, signature, 'self,newloc,new_material,new_padding_material',
                                      {'parent_new': lambda *args: calls.append(args)}, ('preset_padding',))
        site = object()
        for subtype in ('', 'fancy_sofa', 'diner_booth', *expected):
            with self.subTest(subtype=subtype):
                calls.clear()
                constructor(NS(preset_padding=presets.get(subtype)), site, 'wood', 'cotton')
                materials = ('steel', expected[subtype]) if subtype in expected else ('wood', 'cotton')
                self.assertEqual(calls, [(site, *materials)])


class ChairPaddingAppearance(unittest.TestCase):
    def test_occupied_armrest_uses_the_current_dye_and_separate_cache_entries(self):
        chairs = (ROOT / 'code/game/objects/structures/stool_bed_chair_nest/chairs.dm').read_text()
        fabric = (ROOT / 'code/modules/1713/furniture_fabric_dye.dm').read_text()
        shade, _ = compile_body(fabric, '/proc/furniture_padding_shade(',
                                'padding_material,padding_color', {})
        bed_shade, _ = compile_body(fabric, '/obj/structure/bed/proc/padding_shade()', 'self',
                                    dict(furniture_padding_shade=shade),
                                    ('padding_color', 'padding_material'))
        update = block(chairs, '/obj/structure/bed/chair/update_icon()')
        # Project the occupied branch, adapting DM image construction, list
        # union, and interpolated strings to their fixture equivalents.
        armrest = update[update.index('\n\tif (buckled_mob && padding_material)'):]
        armrest = armrest.replace('isnull(stool_cache[cache_key])', 'stool_cache.get(cache_key) is None')
        armrest = armrest.replace('overlays |= stool_cache[cache_key]', 'overlays.append(stool_cache[cache_key])')
        armrest = re.sub(r'"([^"\n]*)"', lambda match: 'f"' +
                         re.sub(r'\[([^\]]+)\]', r'{\1}', match[1]) + '"', armrest)
        armrest = armrest.replace('{base_icon}', '{self.base_icon}').replace(
            '{padding_material.name}', '{self.padding_material.name}')
        chair = NS(base_icon='chair', icon='bed_chair.dmi', buckled_mob=True,
                   padding_material=NS(name='cloth', icon_colour='#ffffff'))
        apply, _ = compile_body('/armrest' + armrest, '/armrest', 'self',
                                dict(stool_cache={}, MOB_LAYER=4,
                                     image=lambda icon, state: NS(icon=icon, state=state),
                                     padding_shade=lambda: bed_shade(chair)),
                                ('buckled_mob', 'padding_material', 'icon', 'overlays'))
        for dye in (None, '#a8342c', '#3e5a86', '#a8342c', None):
            chair.overlays = []
            chair.padding_color = dye
            apply(chair)
            self.assertEqual([(arm.state, arm.color, arm.layer) for arm in chair.overlays],
                             [('chair_armrest', dye or '#ffffff', 4.1)])

        chair.overlays = []
        chair.buckled_mob = None
        apply(chair)
        self.assertEqual(chair.overlays, [])


class PaddingAppearance(unittest.TestCase):
    def test_bed_and_stool_keep_padding_colours_and_labels(self):
        source = (ROOT / 'code/modules/1713/furniture_fabric_dye.dm').read_text()
        # Translate the one interpolated DM string for the source adapter.
        source = source.replace('"[dye] [base]"', 'f"{dye} {base}"')
        dye_label, _ = compile_body(
            source, '/proc/fabric_dye_label(', 'color',
            dict(FABRIC_UNDYED='#ffffff', lowertext=str.lower,
                 tailoring_dye_name={'#a8342c': 'madder red'}.get))
        shade, _ = compile_body(source, '/proc/furniture_padding_shade(',
                                'padding_material,padding_color', {})
        label, _ = compile_body(source, '/proc/furniture_padding_label(',
                                'padding_material,padding_color,use_name',
                                dict(fabric_dye_label=dye_label))
        cloth = NS(name='cloth', display_name='cloth', use_name='fabric', icon_colour='#dedcce')
        leather = NS(name='leather', display_name='leather', use_name='hide', icon_colour='#80604a')
        cases = (
            (cloth, None, '#dedcce', 'cloth', 'fabric'),
            (cloth, '#FFFFFF', '#FFFFFF', 'cloth', 'fabric'),
            (cloth, '#a8342c', '#a8342c', 'madder red cloth', 'madder red fabric'),
            (cloth, '#123456', '#123456', 'dyed cloth', 'dyed fabric'),
            (leather, '#a8342c', '#80604a', 'leather', 'hide'),
        )
        fields = ('padding_material', 'padding_color')
        for furniture_type in ('/obj/structure/bed', '/obj/item/weapon/stool'):
            get_shade, _ = compile_body(
                source, furniture_type + '/proc/padding_shade()', 'self',
                dict(furniture_padding_shade=shade), fields)
            get_label, _ = compile_body(
                source, furniture_type + '/proc/padding_label(', 'self,use_name=False',
                dict(furniture_padding_label=label), fields)
            self.assertIsNone(get_shade(NS(padding_material=None, padding_color='#a8342c')))
            for material, colour, expected_shade, display_name, use_name in cases:
                with self.subTest(furniture=furniture_type, material=material.name, colour=colour):
                    item = NS(padding_material=material, padding_color=colour)
                    self.assertEqual(get_shade(item), expected_shade)
                    self.assertEqual(get_label(item), display_name)
                    self.assertEqual(get_label(item, True), use_name)


class FabricDyeAdmission(unittest.TestCase):
    def test_cloth_is_only_spent_if_post_prompt_checks_pass(self):
        source = (ROOT / 'code/modules/1713/furniture_fabric_dye.dm').read_text()
        can_apply, _ = compile_body(source, '/proc/fabric_dye_can_apply(',
                                    'target, user, sheet, colour', {})
        callers = (
            ('/obj/structure/bed/proc/fabric_dye_step(', True),
            ('/obj/item/weapon/stool/proc/fabric_dye_step(', True),
            ('/obj/structure/curtain/attackby(', False),
        )
        cases = (
            # Colour, adjacent, holding cloth, cloth amount, padding material.
            ('#ffffff', True, True, 1, 'cloth'),
            (None, True, True, 1, 'cloth'),
            ('#ffffff', False, True, 1, 'cloth'),
            ('#ffffff', True, False, 1, 'cloth'),
            ('#ffffff', True, True, 0, 'cloth'),
            ('#ffffff', True, True, 1, None),
            ('#ffffff', True, True, 1, 'leather'),
        )
        for caller, requires_padding in callers:
            lines = block(source, caller).splitlines()
            prompt = next(i for i, line in enumerate(lines)
                          if line.startswith('\tvar/colour = furniture_choose_dye('))
            spend = lines.index('\tC.use(1)')
            self.assertLess(prompt, spend)
            after_prompt = '\n'.join(['/test', *lines[prompt + 1:spend + 1], '\treturn TRUE'])
            apply_dye, _ = compile_body(after_prompt, '/test', 'self, user, C, colour',
                                        dict(fabric_dye_can_apply=can_apply), fields=('padding_material',))
            for colour, adjacent, holding, amount, padding in cases:
                with self.subTest(caller=caller, colour=colour, adjacent=adjacent,
                                  holding=holding, amount=amount, padding=padding):
                    target = NS(padding_material=NS(name=padding) if padding else None)
                    user = NS(Adjacent=lambda other: adjacent and other is target)
                    sheet = material_stack(amount=amount)
                    sheet.loc = user if holding else None
                    spends = bool(colour and adjacent and holding and amount
                                  and (padding == 'cloth' or not requires_padding))
                    self.assertIs(apply_dye(target, user, sheet, colour), True)
                    self.assertEqual(sheet.amount, amount - spends)


if __name__ == '__main__':
    unittest.main()
