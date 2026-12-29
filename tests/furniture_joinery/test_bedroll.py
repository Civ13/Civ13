"""Portable bedding identity and actual generic structure-refund regression.

Source bodies run through bounded offline constructor/chat/wait adapters.
The compiled crafting fixture separately executes the actual DM procedures.
"""
import importlib.util
import json
from pathlib import Path
import re
import struct
import subprocess
import sys
import tempfile
from types import SimpleNamespace as NS
import unittest
import zlib

ROOT=Path(__file__).resolve().parents[2]
sys.path.insert(0,str(ROOT/'tests/primitive_woodworking'))
from source_adapter import block,expr,compile_body
SOURCE=(ROOT/'code/game/objects/items/weapons/nomadstuff.dm').read_text()
BED=(ROOT/'code/game/objects/structures/stool_bed_chair_nest/bed.dm').read_text()
STRUCTURE=(ROOT/'code/game/objects/structures.dm').read_text()
PLATING=(ROOT/'code/modules/1713/electroplating.dm').read_text()
ITEM='/obj/item/weapon/bedroll'
UNROLLED='/obj/structure/bed/bedroll'
FIELDS=('loc','used','running','unrolled_type','rolled_type','not_disassemblable','contents')


def defaults(signature):
    text=SOURCE if signature.startswith((ITEM,UNROLLED)) else BED
    # Typepaths also occur as default values before their declarations.
    start=re.search('^'+re.escape(signature)+r'\n',text,re.M)
    if not start:raise AssertionError('Missing type declaration: '+signature)
    text=text[start.start():]
    result={}
    for line in block(text,signature+'\n').splitlines()[1:]:
        m=re.fullmatch(r'\t(?:var/)?(\w+) = (.+)',line.split('//')[0].rstrip())
        if m and m[1] in FIELDS+('bedding_material',):
            value=m[2]
            result[m[1]]=True if value=='TRUE' else False if value=='FALSE' else json.loads(value) if value.startswith('"') else value
    return result


def procedure(signature,env,hammer=False):
    body=block(SOURCE,signature).splitlines()[1:]
    if hammer:
        text=block(STRUCTURE,'/obj/structure/attackby(')
        body=text[text.index('\telse if (istype(O, /obj/item/weapon/hammer)'):].splitlines()
        body[0]=body[0].replace('else if','if',1)
    output=['def action(self,user,O=None):']
    for raw in body:
        line=raw.split('//')[0].rstrip()
        if not line.strip():continue
        depth=len(line)-len(line.lstrip('\t'));line=line.strip()
        if line.startswith('var/'):
            left,sep,right=line.partition(' = ')
            if not re.fullmatch(r'var/(?:[\w/]+/)?\w+', left):
                raise AssertionError('Unreviewed variable declaration: '+line)
            line=left.rsplit('/',1)[-1]+' = '+(right if sep else 'null')
        m=re.fullmatch(r'(?:(\w+) = )?new\s+([\w/]+)\((.*)\)',line)
        if m:line=(m[1]+' = ' if m[1] else '')+'construct('+expr(m[2],FIELDS)+','+expr(m[3],FIELDS)+')'
        elif line.startswith('if ('):line='if '+expr(line[4:-1],FIELDS)+':'
        elif line.startswith('for (var/'):
            match=re.fullmatch(r'for \(var/[\w/]+/(\w+) in (\w+)\)',line)
            if not match:raise AssertionError('Unreviewed loop: '+line)
            line='for '+match[1]+' in '+expr(match[2],FIELDS)+':'
        elif line.startswith('return '):line='return '+expr(line[7:],FIELDS)
        else:line=expr(line,FIELDS)
        if hammer:
            line=line.replace('can_dismantle_with_hammer(user)', 'can_dismantle_with_hammer(self,user)')
        output.append('    '*depth+line)
    # Furniture has no part slots: handing back fitted machine parts does nothing here.
    # crafted_refund_stack (dismantle_refund.dm) reads the loaded recipe lists;
    # these fixtures load none, so it returns its no-recipe fallback.
    namespace=dict(env);namespace.setdefault('machine_drop_fitted_parts',lambda obj:None);namespace.setdefault('dismantle_gives_back',lambda:False);namespace.setdefault('furniture_drop_base',lambda obj:None)
    namespace.setdefault('QDELETED',lambda obj:obj.deleted)
    if hammer:
        guard,_=compile_body(STRUCTURE,'/obj/structure/proc/can_dismantle_with_hammer(', 'self,user', {})
        namespace.setdefault('can_dismantle_with_hammer',guard)
    namespace.setdefault('crafted_refund_stack',lambda path,fallback=None:fallback);exec(compile('\n'.join(output)+'\n','<production bedroll>','exec'),namespace)
    return namespace['action']


class HammockSwayContracts(unittest.TestCase):
    def action(self):
        return compile_body(BED, '/obj/structure/bed/hammock/proc/fire()', 'self', {},
                            fields=('buckled_mob', 'pixel_y', 'icon_state', 'swing_direction'))[0]

    def test_occupied_hammock_swings_both_ways_with_its_occupant(self):
        occupant = NS(pixel_y=0)
        hammock = NS(pixel_y=0, swing_direction=1, buckled_mob=occupant, icon_state='')
        action = self.action()
        for expected in (1, 0, -1, 0, 1):
            action(hammock)
            self.assertEqual((hammock.pixel_y, occupant.pixel_y), (expected, expected))
            self.assertEqual(hammock.icon_state, 'hammockf_static')

    def test_empty_hammock_recenters_and_restarts_sway(self):
        action = self.action()
        for offset in (-1, 1):
            hammock = NS(pixel_y=offset, swing_direction=-offset, buckled_mob=None, icon_state='')
            action(hammock)
            self.assertEqual((hammock.pixel_y, hammock.icon_state), (0, 'hammockf'))
            hammock.buckled_mob = NS(pixel_y=0)
            action(hammock)
            self.assertEqual((hammock.pixel_y, hammock.buckled_mob.pixel_y), (1, 1))


class Bedding:
    def __init__(self):
        self.objects=[]
        self.env=dict(construct=self.new,qdel=lambda obj:setattr(obj,'deleted',True),
                      to_chat=lambda *a:None,playsound=lambda *a:None,SPAN_NOTICE=lambda text:text,
                      do_after=lambda *a:True,do_ship_fixture_after=lambda *a:True,
                      QDELETED=lambda obj:obj.deleted,get_turf=lambda obj:'floor',istype=lambda obj,kind:obj.type==kind)

    def new(self,kind,loc='floor'):
        if kind.startswith(ITEM):values=defaults(ITEM)
        elif kind.startswith(UNROLLED):
            values=defaults('/obj/structure/bed');values.update(defaults(UNROLLED))
        else:values={}
        if kind.endswith('/cloth'):values.update(defaults(ITEM+'/cloth' if kind.startswith(ITEM) else UNROLLED+'/cloth'))
        obj=NS(**values,type=kind,loc=loc,contents=[],deleted=False)
        if kind.startswith(UNROLLED):
            obj.placed_by = None
            obj.note_persistence_bed_placement = lambda user: setattr(obj, 'placed_by', user)
        self.objects.append(obj);return obj


class BedrollContracts(unittest.TestCase):
    def test_compact_inventory_retains_review_metadata_and_includes_bedding(self):
        spec=importlib.util.spec_from_file_location('bedroll_audit',ROOT/'scripts/audit-crafting-recipes.py')
        audit=importlib.util.module_from_spec(spec);spec.loader.exec_module(audit)
        current=audit.inventory()
        self.assertEqual(sum('/obj/item/weapon/bedroll' in row['output'] for row in current['furniture']),12)
        checked=json.loads((ROOT/'docs/crafting-recipe-audit-index.json').read_text())
        for key in ('catalogs','categories'):self.assertEqual(checked[key],current[key])
        self.assertEqual(checked['current_furniture_candidates'],len(current['furniture']))
        with tempfile.TemporaryDirectory() as directory:
            output=Path(directory)/'summary.json'
            output.write_text(json.dumps(dict(reviewed=['keep'],furniture=['omit raw rows'])))
            subprocess.run([sys.executable,str(ROOT/'scripts/audit-crafting-recipes.py'),'--summary','--output',str(output)],check=True,capture_output=True)
            summary=json.loads(output.read_text())
            self.assertEqual(summary['reviewed'],['keep']);self.assertNotIn('furniture',summary)
            self.assertEqual(summary['current_furniture_candidates'],len(current['furniture']))

    def test_legacy_routes_are_preserved_and_cloth_recipe_pays_for_weaving(self):
        rows=[dict(file=p.relative_to(ROOT).as_posix(),row=line) for p in (ROOT/'config/crafting').glob('material_recipes_*.txt') for line in p.read_text().splitlines() if line.startswith('RECIPE: ')]
        for old in json.loads((Path(__file__).parent/'legacy-bedrolls.json').read_text()):self.assertIn(old,rows)
        cloth=[r['row'].split('RECIPE: ',1)[1].split(',') for r in rows if ',cloth bedroll,' in r['row']]
        self.assertEqual(cloth,[['/material/cloth/','cloth bedroll',ITEM+'/cloth','4','100','0','1','furniture','0','0','0','8','null']])
        nodes=(ROOT/'code/modules/research_tree/research_node.dm').read_text()
        self.assertIn('"'+ITEM+'/cloth" = "weaving"',nodes)
        self.assertIn('"'+ITEM+'" = "weaving"',nodes)

    def test_production_unroll_and_fold_preserve_each_type_without_duplication(self):
        for suffix in ('','/cloth'):
            f=Bedding();user=NS(loc='floor');rolled=f.new(ITEM+suffix)
            for _ in range(3):
                procedure(ITEM+'/attack_self(',f.env)(rolled,user)
                bed=f.objects[-1];self.assertTrue(rolled.deleted);self.assertEqual(bed.type,UNROLLED+suffix)
                self.assertIs(bed.placed_by, user)
                rolled=procedure(UNROLLED+'/proc/fold_up(',f.env)(bed,user)
                self.assertTrue(bed.deleted);self.assertEqual(rolled.type,ITEM+suffix)
                self.assertEqual(sum(not obj.deleted for obj in f.objects),1)
                self.assertEqual(defaults(bed.type)['bedding_material'] if suffix else defaults(UNROLLED)['bedding_material'],'cloth' if suffix else 'leather')

    def test_used_bedding_cannot_be_folded(self):
        for suffix in ('','/cloth'):
            f=Bedding();bed=f.new(UNROLLED+suffix);bed.used=True
            self.assertIsNone(procedure(UNROLLED+'/proc/fold_up(',f.env)(bed,None))
            self.assertFalse(bed.deleted);self.assertEqual(f.objects,[bed])

    def test_actual_generic_hammer_branch_no_longer_manufactures_wood(self):
        for suffix in ('','/cloth'):
            f=Bedding();bed=f.new(UNROLLED+suffix)
            procedure('',f.env,hammer=True)(bed,None,NS(type='/obj/item/weapon/hammer'))
            self.assertFalse(bed.deleted);self.assertEqual(f.objects,[bed])
            # Old inherited FALSE admits the real branch: one log from textile.
            bed.not_disassemblable=False
            procedure('',f.env,hammer=True)(bed,None,NS(type='/obj/item/weapon/hammer'))
            self.assertTrue(bed.deleted);self.assertEqual(f.objects[-1].type,'/obj/item/stack/material/wood')

    def test_generic_hammer_notifies_only_if_bed_deletion_commits(self):
        for commits in (True, False):
            f=Bedding()
            notices=[]
            f.env['persistence_queue_bed_notice']=lambda *notice:notices.append(notice)
            if not commits:
                f.env['qdel']=lambda obj:None
            bed=NS(type='/obj/structure/bed',loc='floor',contents=[],deleted=False,
                   padding_material=None,not_disassemblable=False,
                   strip_modular_upholstery=lambda:None,
                   persistence_bed_notice_recipient=lambda user:'owner')
            hammer=NS(type='/obj/item/weapon/hammer')
            procedure('',f.env,hammer=True)(bed,NS(real_name='Character Name'),hammer)
            self.assertEqual(notices,[('owner','Character Name')] if commits else [])

    def test_atlas_and_help_name_the_paid_cloth_alternative(self):
        data=json.loads((ROOT/'UI/crafting-atlas.json').read_text())
        row=next(r for r in data['recipes'] if r['name']=='cloth bedroll')
        self.assertEqual(row['inputs'],[dict(id='/material/cloth',name='cloth',quantity='4')])
        self.assertEqual(row['outputs'],[dict(id=ITEM+'/cloth',name='cloth bedroll',quantity='1')])
        self.assertEqual(row['unlock_eras'],[0]);self.assertIn('weaving',row['conditions'])
        spec=importlib.util.spec_from_file_location('bedroll_help',ROOT/'scripts/player_help_bridge.py')
        helper=importlib.util.module_from_spec(spec);spec.loader.exec_module(helper)
        context=next(x['text'] for x in helper.recipe_context(ROOT/'UI/crafting-atlas.json') if x['topic']=='cloth bedroll')
        self.assertIn('4 x cloth',context);self.assertIn('1 x cloth bedroll',context)

    def test_reused_real_bedroll_states_exist(self):
        blob=(ROOT/'icons/obj/items.dmi').read_bytes();position=8;metadata=''
        while position<len(blob):
            length=struct.unpack('>I',blob[position:position+4])[0];kind=blob[position+4:position+8];data=blob[position+8:position+8+length];position+=length+12
            if kind==b'zTXt':metadata+=zlib.decompress(data.split(b'\0',1)[1][1:]).decode()
            elif kind==b'tEXt':metadata+=data.decode(errors='replace')
        for state in ('bedroll_r','bedroll_o','bedroll_w'):self.assertIn('state = "'+state+'"',metadata)


class LoadedBathHammerContracts(unittest.TestCase):
    def hammer_case(self, start, insert):
        f = Bedding()
        piece = NS(type='/obj/item/workpiece')
        bath = NS(type='/obj/structure/plating_bath', loc='floor', contents=[],
                  deleted=False, not_disassemblable=False, anode=None)
        bath.workpiece = lambda: next(iter(bath.contents), None)
        waits = []

        def put(kind):
            if kind == 'anode':
                bath.anode = 'silver'
            elif kind == 'workpiece':
                bath.contents.append(piece)

        def during_wait(*_):
            waits.append(True)
            put(insert)
            return True

        body = block(PLATING, '/obj/structure/plating_bath/can_dismantle_with_hammer(')
        base_guard,_ = compile_body(STRUCTURE, '/obj/structure/proc/can_dismantle_with_hammer(',
                                   'self,user', {})
        guard,_ = compile_body(body.replace('return ..()', 'return parent_guard(self,user)'),
                               '/obj/structure/plating_bath/can_dismantle_with_hammer(',
                               'self,user', dict(parent_guard=base_guard, to_chat=lambda *_: None,
                                                 SPAN_WARNING=lambda text: text), ('anode', 'workpiece'))
        f.env.update(do_ship_fixture_after=during_wait, can_dismantle_with_hammer=guard)
        put(start)
        procedure('', f.env, hammer=True)(bath, None, NS(type='/obj/item/weapon/hammer'))
        return bath, piece, waits, f.objects

    def test_either_paid_input_is_preserved_even_if_inserted_during_wait(self):
        for kind in ('anode', 'workpiece'):
            for late in (False, True):
                with self.subTest(kind=kind, late=late):
                    bath, piece, waits, outputs = self.hammer_case(None if late else kind, kind if late else None)
                    self.assertEqual(waits, [True] if late else [])
                    self.assertFalse(bath.deleted)
                    self.assertEqual(outputs, [])
                    if kind == 'anode':
                        self.assertEqual(bath.anode, 'silver')
                    else:
                        self.assertIs(bath.workpiece(), piece)

    def test_empty_bath_preserves_ordinary_dismantle_and_refund_path(self):
        bath, _, waits, outputs = self.hammer_case(None, None)
        self.assertEqual(waits, [True])
        self.assertTrue(bath.deleted)
        self.assertEqual([item.type for item in outputs], ['/obj/item/stack/material/wood'])


class HammockContracts(unittest.TestCase):
    def test_occupancy_changed_during_wait_rejects_before_payment(self):
        source=(ROOT/'code/game/objects/items/stacks/stack.dm').read_text()
        production=block(source,'/obj/item/stack/proc/produce_recipe(')
        start=production.index('\t\tif (!ship_craft && recipe.result_type == /obj/structure/bed/hammock')
        end=production.index('\t\t// The builder may have moved, turned',start)
        self.assertLess(production.index('if (!do_after(user, buildtime, ship_craft = ship_craft) || !crafting_recipe_allowed(H, "[recipe.result_type]"))'),start)
        self.assertLess(start,production.index('H.adaptStat("crafting"'))
        self.assertLess(start,production.index('\tif (use(required,'))
        body='\n'.join(line[1:] for line in production[start:end].splitlines())
        guard,_=compile_body('/proc/completion_occupancy()\n'+body+'\n\treturn TRUE\n',
                             '/proc/completion_occupancy()', 'recipe,user',
                             dict(locate=lambda path:path,storey_locate=lambda path,site,who:path if path in site else None,to_chat=lambda *args:None,secondary_refund=lambda *args:None,H=None,ship_craft=None))
        path='/obj/structure/bed/hammock'
        for one_per,late_output,paid in ((True,path,False),(True,None,True),
                                        (True,'/obj/structure/bed/wood',True),(False,path,True)):
            recipe=NS(one_per_turf=one_per,result_type=path)
            user=NS(loc=[]);stock=12;own_output=0
            self.assertTrue(guard(recipe,user))
            # The wait starts clear, then a competitor may commit its output.
            if late_output:user.loc.append(late_output)
            if guard(recipe,user):stock-=6;own_output+=1
            self.assertEqual((stock,own_output),(6,1) if paid else (12,0))
        # A powered sawmill prepays its circuit before the wait. This new
        # rejection path must not interrupt that unrelated legacy transaction.
        sawmill='/obj/structure/sawmill/powered'
        powered=NS(one_per_turf=True,result_type=sawmill)
        self.assertTrue(guard(powered,NS(loc=[sawmill])))
        broad_body=body.replace('recipe.result_type == /obj/structure/bed/hammock && ','')
        broad_guard,_=compile_body('/proc/old_completion()\n'+broad_body+'\n\treturn TRUE\n',
                                  '/proc/old_completion()', 'recipe,user',
                                  dict(locate=lambda path:path,storey_locate=lambda path,site,who:path if path in site else None,to_chat=lambda *args:None,secondary_refund=lambda *args:None,H=None,ship_craft=None))
        self.assertFalse(broad_guard(powered,NS(loc=[sawmill])))
        prepayment=production[production.index('else if (recipe.result_type == '+sawmill+')'):]
        prepayment=prepayment[:prepayment.index('\n\telse if (')]
        self.assertIn('var/needed = 1 * quantity',prepayment)
        self.assertIn('secondary_take(NR, needed, H)',prepayment)
        self.assertIn('qdelHandReturn(',prepayment)
        self.assertLess(production.index(prepayment),production.index('if (!do_after(user, buildtime, ship_craft = ship_craft) || !crafting_recipe_allowed(H, "[recipe.result_type]"))'))
        rows=(ROOT/'config/crafting/material_recipes_global.txt').read_text().splitlines()
        fields=next(row.split('RECIPE: ',1)[1].split(',') for row in rows if ','+sawmill+',' in row)
        self.assertEqual(fields[5],'1')

    def test_paid_route_research_and_catalog_are_consistent(self):
        path='/obj/structure/bed/hammock'
        lines=(ROOT/'config/crafting/material_recipes_global.txt').read_text().splitlines()
        rows=[x.split('RECIPE: ',1)[1].split(',') for x in lines if x.startswith('RECIPE: ') and ','+path+',' in x]
        self.assertEqual(rows,[['/material/rope/','rope hammock',path,'6','180','1','1','furniture','0','0','0','8','rope']])
        self.assertIn('"'+path+'" = "weaving"',(ROOT/'code/modules/research_tree/research_node.dm').read_text())
        data=json.loads((ROOT/'UI/crafting-atlas.json').read_text())
        row=next(r for r in data['recipes'] if r['name']=='rope hammock')
        self.assertEqual(row['inputs'],[dict(id='/material/rope',name='rope',quantity='6')])
        self.assertEqual(row['outputs'],[dict(id=path,name='hammock',quantity='1')])
        self.assertEqual(row['unlock_eras'],[0]);self.assertIn('weaving',row['conditions'])

    def test_hammock_refuses_real_generic_wood_refund_with_old_default_control(self):
        f=Bedding()
        values=defaults('/obj/structure/bed') | defaults('/obj/structure/bed/hammock')
        bed=NS(**values,type='/obj/structure/bed/hammock',loc='floor',contents=[],deleted=False)
        f.objects.append(bed)
        hammer=NS(type='/obj/item/weapon/hammer')
        procedure('',f.env,hammer=True)(bed,None,hammer)
        self.assertFalse(bed.deleted);self.assertEqual(f.objects,[bed])
        bed.not_disassemblable=False
        procedure('',f.env,hammer=True)(bed,None,hammer)
        self.assertTrue(bed.deleted);self.assertEqual(f.objects[-1].type,'/obj/item/stack/material/wood')
        # Ordinary wooden beds retain their existing dispatch policy.
        self.assertFalse(defaults('/obj/structure/bed')['not_disassemblable'])


if __name__=='__main__':unittest.main()
