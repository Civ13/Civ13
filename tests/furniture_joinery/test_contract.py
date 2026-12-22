"""Checked-in recipe parity, source-derived admission, Atlas and Help contracts.

The bounded projection executes guard expressions with offline inventory adapters;
native waits/consumption are covered separately by tests/crafting/furniture_joinery.dm.
"""
import importlib.util
import json
from pathlib import Path
import re
import struct
import subprocess
import sys
from types import SimpleNamespace as NS
import unittest
import zlib

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT/'tests/primitive_woodworking'))
from source_adapter import block, expr, compile_body, install_persistence_admission

TEXT = (ROOT/'code/game/objects/items/stacks/furniture_joinery.dm').read_text()
SPECS = json.loads((ROOT/'config/crafting/furniture_joinery.json').read_text())


def project_guard():
    body = block(TEXT, '/datum/furniture_joinery_action/proc/valid()')
    fields = ('spec', 'actor', 'stock', 'stock_loc', 'site', 'save_epoch', 'recipe', 'tools', 'component', 'base')
    lines = ['def valid(self):']
    for raw in body.splitlines()[1:]:
        line = raw.split('//')[0].rstrip()
        if not line.strip():
            continue
        depth = len(line)-len(line.lstrip('\t'))
        line = line.strip().replace('"[recipe.result_type]"', 'recipe.result_type')
        line = line.replace('stock:onfire', 'stock.onfire').replace('stock:splitting_in_progress', 'stock.splitting_in_progress')
        if line.startswith('var/'):
            left, right = line.split(' = ', 1)
            line = left.rsplit('/', 1)[-1]+' = '+expr(right, fields)
        elif line.startswith('if ('):
            line = 'if '+expr(line[4:-1], fields)+':'
        elif line.startswith('for (var/'):
            variable, iterable = line[9:-1].split(' in ', 1)
            line = 'for '+variable+' in '+expr(iterable, fields)+':'
        elif line.startswith('return '):
            line = 'return '+expr(line[7:], fields)
        else:
            raise AssertionError('Unreviewed DM syntax: '+line)
        lines.append('    '*depth+line)
    return '\n'.join(lines)


class DMList(dict):
    """A DM associative list: a missing key reads as null."""
    def __missing__(self, key):
        return None


class Fixture:
    def __setattr__(self, name, value):
        # The guard reads spec as a DM list; other suites assign plain JSON specs.
        if name == 'spec' and isinstance(value, dict) and not isinstance(value, DMList):
            value = DMList(value)
        super().__setattr__(name, value)

    def __init__(self):
        self.site=[]
        self.actor=NS(deleted=False, woodwork_owner=None, civilization='f', site=self.site)
        self.actor.incapacitated=lambda:False
        self.actor.item_is_in_hands=lambda item:item is self.component
        self.spec=DMList(SPECS['joinery: hewn table (wooden pegs)'])
        self.recipe=NS(result_type=self.spec['result_type'], req_amount=4, one_per_turf=True)
        self.stock_loc=self.actor
        self.stock=NS(deleted=False, type=self.spec['stock_type'], loc=self.actor, woodwork_owner=None, onfire=False, splitting_in_progress=False, amount=4)
        self.stock.can_use=lambda n:self.stock.amount>=n
        self.stock.crafting_stack_accessible=lambda actor:self.stock.loc is actor
        self.material=NS(type='/material/wood')
        self.stock.get_material=lambda:self.material
        self.component=NS(deleted=False, type='/obj/item/stack/wooden_dowels', loc=self.actor, woodwork_owner=None, amount=1, equipped=True)
        self.component.can_use=lambda n:self.component.amount>=n
        self.tools={role:NS(deleted=False,equipped=True,loc=self.actor,health=None) for role in self.spec['tools']}
        self.base=None
        self.save_epoch=object()
        self.researched=True
        env=dict(QDELETED=lambda x:x is None or x.deleted,
                 persistence_save_in_progress=False, persistence_active_operation=None, persistence_load_recovery_required=False,
                 persistence_admission_identity=self.save_epoch,
                 get_turf=lambda x:x.site, text2path=lambda x:x, locate=lambda x:x, storey_locate=lambda kind,tile,who:kind in tile,
                 istype=lambda x,p:x.type==p or x.type.startswith(p+'/'), get_recipe_node_req=lambda x:'basic_furniture',
                 map=NS(is_node_done=lambda f,n:self.researched),
                 crafting_node_allowed=lambda actor,node: bool(actor and node and self.researched),
                 furniture_joinery_equipped=lambda a,i:i is not None and not i.deleted and i.loc is a and i.equipped and (i.health is None or i.health>0) if hasattr(i,'health') else i is not None and not i.deleted and i.loc is a and i.equipped,
                 furniture_joinery_available=lambda a,i:i is not None and not i.deleted and ((i.loc is a and i.equipped and (i.health is None or i.health>0)) or i.loc is self.site),
                 furniture_joinery_tool=lambda i,r,m:i is not None and not i.deleted,
                 furniture_joinery_base_ok=lambda b,spec,site:b is not None and not b.deleted and b.type==spec['base_type'] and b.loc is site)
        install_persistence_admission(env)
        exec(compile(project_guard(), '<production joinery guard>', 'exec'),env)
        self.valid=lambda:env['valid'](self)
        self.env=env


class Contracts(unittest.TestCase):
    def test_native_research_control_accounts_for_main_tree_baseline_grants(self):
        source=(ROOT/'code/modules/research_tree/research_faction.dm').read_text()
        fixture=(ROOT/'tests/crafting/furniture_joinery.dm').read_text()
        node=NS(tree='Main',era_tier=0)
        entries={};actor=NS(civilization='joinery_research_ci')
        state=NS(ordinal_age=0,faction_baseline_era={actor.civilization:0})
        state.ensure_node_entry=lambda faction,node_id:entries.setdefault((faction,node_id),{1:2})
        # The existing projection's literal-null translation names isnull isNone.
        env=dict(get_research_node=lambda node_id:node,research_node_dormant=lambda n:False,
                 get_node_entry=lambda faction,node_id:state.ensure_node_entry(faction,node_id),
                 isNone=lambda value:value is None,RNODE_ENTRY_STATUS=1,RNODE_DONE=4,
                 RNODE_AVAILABLE=2,map=state)
        done,_=compile_body(source,'/obj/map_metadata/proc/is_node_done(',
                            'self,faction,node_id',env,('ordinal_age','faction_baseline_era'))
        control,_=compile_body(fixture,'/proc/joinery_ci_research_control(',
                               'H,node_id,completed',env)
        # Negative control: the old fixture's baseline zero already grants it.
        self.assertTrue(done(state,actor.civilization,'basic_furniture'))
        for completed in (False,True):
            node.era_tier=0
            original=control(actor,'basic_furniture',completed)
            self.assertEqual(original,0)
            self.assertEqual(done(state,actor.civilization,'basic_furniture'),completed)
            entries[(actor.civilization,'basic_furniture')][1]=2
            self.assertFalse(done(state,actor.civilization,'basic_furniture'))
            node.era_tier=original
            self.assertTrue(done(state,actor.civilization,'basic_furniture'))

    def test_stool_route_reuses_wood_model_and_cannot_refund_its_full_inputs(self):
        route=SPECS['joinery: pegged wooden stool']
        self.assertEqual(route['result_type'],'/obj/item/weapon/stool/wood')
        self.assertEqual((route['stock_cost'],route['component_cost']),(2,1))
        rows=[r for r in (ROOT/'config/crafting/material_recipes_global.txt').read_text().splitlines() if ',joinery: pegged wooden stool,' in r]
        self.assertEqual(len(rows),1)
        self.assertTrue(rows[0].endswith(',8,wood'))
        source=(ROOT/'code/game/objects/structures/stool_bed_chair_nest/stools.dm').read_text()
        self.assertIn('material = "wood"',block(source,'/obj/item/weapon/stool/wood\n'))
        refund=block(source,'/obj/item/weapon/stool/proc/dismantle()')
        self.assertEqual(refund.count('material.place_sheet(get_turf(src))'),1) # frame wood
        self.assertIn('furniture_padding_sheet(padding_material, get_turf(src))',refund)
        materials=(ROOT/'code/modules/materials/materials.dm').read_text()
        self.assertIn('return new stack_type(target)',block(materials,'/material/proc/place_sheet('))
        self.assertIn('stack_type = /obj/item/stack/material/wood',block(materials,'/material/wood\n'))
        self.assertIn('"/obj/item/weapon/stool/wood" = "basic_furniture"',(ROOT/'code/modules/research_tree/research_node.dm').read_text())
        self.assertIn('prepare_furniture_padding(src, W, user, padding_material)',source)
        self.assertIn('add_padding(padding_type)',source)
        # Verify reused DMI state names from actual PNG metadata, without new art.
        blob=(ROOT/'icons/obj/bed_chair.dmi').read_bytes();pos=8;metadata=''
        while pos<len(blob):
            size=struct.unpack('>I',blob[pos:pos+4])[0];kind=blob[pos+4:pos+8];data=blob[pos+8:pos+8+size];pos+=size+12
            if kind==b'zTXt':metadata+=zlib.decompress(data.split(b'\0',1)[1][1:]).decode()
            elif kind==b'tEXt':metadata+=data.decode(errors='replace')
        self.assertIn('state = "stool_wood"',metadata)
        self.assertIn('state = "stool_base"',metadata)

    def test_dowel_rename_keeps_pins_and_recents(self):
        window=(ROOT/'code/game/objects/items/stacks/crafting_window.dm').read_text()
        pin=window.split('/proc/crafting_window_pin_key(',1)[1].split('// The player',1)[0]
        self.assertIn('R.result_type == /obj/item/stack/wooden_dowels && pin_title == "whittled wooden dowel set"',pin)
        self.assertIn('pin_title = "joinery: whittled wooden dowel set"',pin)
        self.assertIn('md5("[S.type]|[pin_title]|[R.result_type]")',pin)

    def test_legacy_rows_preserved_without_git_history(self):
        for item in json.loads((Path(__file__).parent/'legacy-furniture.json').read_text()):
            self.assertIn(item['row'], (ROOT/item['file']).read_text().splitlines())

    def test_explicit_route_data_matches_catalog_and_no_hidden_bulk(self):
        rows=[r.split('RECIPE: ',1)[1].split(',') for r in (ROOT/'config/crafting/material_recipes_global.txt').read_text().splitlines() if r.startswith('RECIPE: ') and (',joinery: ' in r or ',/obj/item/stack/wooden_dowels,' in r)]
        self.assertEqual(set(SPECS),{r[1] for r in rows})
        self.assertEqual(len(rows),7)
        self.assertIn('whittled wooden dowel set', SPECS)
        self.assertIn('R.result_type == /obj/item/stack/wooden_dowels', TEXT)
        for filename, var in (('stack.dm', 'recipe'), ('stack_makeable.dm', 'R')):
            route=(ROOT/'code/game/objects/items/stacks'/filename).read_text()
            self.assertIn(f'if (is_furniture_joinery_recipe({var}))', route)
        for row in rows:
            spec=SPECS[row[1]]
            self.assertEqual(spec['result_type'],row[2])
            self.assertEqual(spec['stock_cost'],int(row[3]))
            self.assertEqual(row[11],'8')
        stock=(ROOT/'code/game/objects/items/stacks/stack.dm').read_text()
        self.assertIn('quantity != 1 || !joinery.valid()', stock)
        self.assertLess(stock.index('if (joinery && !joinery.valid())'),stock.index('if (use(required, (joinery || carving) ? null : H))'))
        self.assertLess(stock.index('if (use(required, (joinery || carving) ? null : H))'),stock.index('joinery.consume_component()'))
        self.assertIn('component.use(spec["component_cost"])',TEXT)
        self.assertIn('blade.apply_wear(0.25, WEAR_WORK)',TEXT)

    def test_guard_rejects_changed_inputs_tools_research_and_saves(self):
        f=Fixture();self.assertTrue(f.valid())
        changes={
            'insufficient logs':lambda f:setattr(f.stock,'amount',3),
            'insufficient pegs':lambda f:setattr(f.component,'amount',0),
            'wrong component':lambda f:setattr(f.component,'type','/obj/item/stack/rods'),
            'nested pegs':lambda f:setattr(f.component,'loc',object()),
            'unequipped tool':lambda f:setattr(f.tools['chisel'],'equipped',False),
            'broken tool':lambda f:setattr(f.tools['hammer'],'health',0),
            'deleted tool':lambda f:setattr(f.tools['hammer'],'deleted',True),
            'foreign logs':lambda f:setattr(f.stock,'loc',object()),
            'crude planks':lambda f:setattr(f.stock,'type','/obj/item/stack/material/crude_plank'),
            'wrong material':lambda f:setattr(f.material,'type','/material/wood/hard'),
            'burning logs':lambda f:setattr(f.stock,'onfire',True),
            'busy stock':lambda f:setattr(f.stock,'woodwork_owner',object()),
            'lost research':lambda f:setattr(f,'researched',False),
            'occupied tile':lambda f:f.site.append(f.recipe.result_type),
            'save crossed':lambda f:f.env.update(persistence_admission_identity=object()),
            'saving':lambda f:f.env.update(persistence_save_in_progress=True),
        }
        for label,change in changes.items():
            with self.subTest(label=label):
                f=Fixture();change(f);self.assertFalse(f.valid())

    def test_wooden_chairs_only_come_from_a_stool(self):
        chair='/obj/structure/bed/chair/wood'
        rows=[r for r in (ROOT/'config/crafting/material_recipes_global.txt').read_text().splitlines()
              if r.startswith('RECIPE: ') and r.split(',')[2]==chair]
        self.assertEqual([r.split(',')[1] for r in rows],['joinery: wooden chair from a stool'])
        self.assertEqual([t for t,s in SPECS.items() if s['result_type']==chair],['joinery: wooden chair from a stool'])

    def test_upgrade_needs_its_base_piece_at_the_actors_feet(self):
        route=SPECS['joinery: wooden chair from a stool']
        self.assertEqual((route['base_type'],route['result_type'],route['stock_cost'],route['component_cost']),
                         ('/obj/item/weapon/stool/wood','/obj/structure/bed/chair/wood',2,1))
        f=Fixture();f.spec=DMList(route);f.recipe.req_amount=2;f.recipe.result_type=route['result_type']
        self.assertFalse(f.valid())
        f.base=NS(deleted=False,type=route['base_type'],loc=f.site);self.assertTrue(f.valid())
        f.base.loc=f.actor;self.assertFalse(f.valid())
        self.assertIn('if (spec["base_type"] && !furniture_joinery_base_ok(base, spec, site))',TEXT)
        self.assertIn('qdel(base)',block(TEXT,'/datum/furniture_joinery_action/proc/consume_component()'))

    def test_ordinary_preset_stock_subtypes_keep_actual_material_guards(self):
        f=Fixture();f.stock.type += '/twentyfive';self.assertTrue(f.valid())
        f=Fixture();f.spec=SPECS['whittled wooden dowel set']
        f.stock.type=f.spec['stock_type']+'/twentyfive'
        f.material.type='/material/wood/soft'
        f.recipe.result_type=f.spec['result_type'];f.recipe.req_amount=1
        f.tools={'shaping':NS(deleted=False,equipped=True,loc=f.actor,health=5)}
        self.assertTrue(f.valid())
        f.material.type='/material/wood'
        self.assertFalse(f.valid())

    def test_tools_at_feet_are_available_but_nested_and_remote_tools_reject(self):
        f=Fixture();tool=f.tools['chisel'];tool.equipped=False;tool.loc=f.site
        self.assertTrue(f.valid())
        tool.loc=[];self.assertFalse(f.valid())
        self.assertIn('if (++visited > 32)',TEXT)
        self.assertIn('for (var/atom/movable/A in storey_contents(site, H))',TEXT)

    def test_xp_moves_after_paid_commit_for_joinery_only(self):
        source=(ROOT/'code/game/objects/items/stacks/stack.dm').read_text()
        self.assertIn('if (H && !joinery && !carving && !cloth_payment)\n\t\t\tH.adaptStat',source)
        start=source.index('\tif (joinery && !joinery.valid())')
        end=source.index('\t\tif (needs_crafting_handle)',start)
        body=source[start:end]
        self.assertLess(body.index('if (use(required, (joinery || carving) ? null : H))'),body.index('H.adaptStat'))
        self.assertLess(body.index('joinery.consume_component()'),body.index('H.adaptStat'))
        # Execute this production commit fragment with isolated debit/XP adapters.
        text='def commit():\n'
        for raw in body.splitlines():
            line=raw.strip()
            if not line or line.startswith('//'):continue
            depth=len(raw)-len(raw.lstrip('\t'))
            line=line.replace('(joinery || carving) ? null : H','payer')
            if line.startswith('if ('):line='if '+expr(line[4:-1])+':'
            elif line=='return':line='return'
            else:line=expr(line)
            text+='    '*depth+line+'\n'
        for change in ('tool','stock','research','save','paid','debit failed'):
            f=Fixture();xp=[];debits=[]
            if change=='tool':f.tools['chisel'].equipped=False
            if change=='stock':f.stock.amount=0
            if change=='research':f.researched=False
            if change=='save':f.env['persistence_save_in_progress']=True
            env=dict(joinery=NS(valid=f.valid,consume_component=lambda:debits.append('pegs')),carving=None,cloth_payment=None,
                     H=NS(adaptStat=lambda *args:xp.append(args)),recipe=NS(time=4,req_amount=4,result_type='/obj/structure/table'),
                     required=4,payer=None,user=None,ship_craft=None,to_chat=lambda *args:None,SPAN_WARNING=lambda x:x,
                     use=lambda *args:debits.append('logs') is None and change!='debit failed')
            exec(compile(text,'<production joinery commit>','exec'),env);env['commit']()
            self.assertEqual(len(xp),1 if change=='paid' else 0,change)

    def test_atlas_secondary_ingredients_help_and_freshness(self):
        subprocess.run([sys.executable,str(ROOT/'scripts/build-crafting-atlas.py'),'--catalog-only','--check-game-catalog',str(ROOT/'UI/crafting-atlas.json')],cwd=ROOT,check=True,capture_output=True)
        data=json.loads((ROOT/'UI/crafting-atlas.json').read_text())
        selected=[r for r in data['recipes'] if r['name'] in SPECS]
        self.assertEqual(len(selected),7)
        spec=importlib.util.spec_from_file_location('help_joinery',ROOT/'scripts/player_help_bridge.py')
        helper=importlib.util.module_from_spec(spec);spec.loader.exec_module(helper)
        contexts=helper.recipe_context(ROOT/'UI/crafting-atlas.json')
        for row in selected:
            self.assertEqual(row['unlock_eras'],[2] if row['name']=='joinery: wooden document drawers' else [0])
            self.assertIn('Tools reused',row['conditions'])
            if SPECS[row['name']]['component_cost']:
                self.assertIn({'id':'/obj/item/stack/wooden_dowels','name':'wooden dowel set','quantity':str(SPECS[row['name']]['component_cost'])},row['inputs'])
            context=next(c['text'] for c in contexts if c['topic']==row['name'])
            self.assertIn('Tools equipped or at your feet',context)
            self.assertNotIn('unknown here',context)


    def test_dowel_shaping_judges_planks_as_the_wood_they_were_sawn_from(self):
        # Player report 2026-11-16: sawn planks have hardness 90, so no flint,
        # bronze or iron knife was "harder than the plank" and dowels were
        # impossible. Shaping now compares against plain wood (hardness 40).
        hardness=dict(re.findall(r'^(/material(?:/\w+)+)\n(?:\t[^\n]*\n)*?\thardness = (\d+)',(ROOT/'code/modules/materials/materials.dm').read_text(),re.M))
        self.assertGreater(int(hardness['/material/flint']),int(hardness['/material/wood']))
        self.assertGreater(int(hardness['/material/iron']),int(hardness['/material/wood']))
        self.assertGreaterEqual(int(hardness['/material/wood/soft']),int(hardness['/material/iron']))
        self.assertIn('if ("shaping") return woodwork_shaping_tool(I, furniture_joinery_carving_material(stock))',TEXT)
        carve=TEXT[TEXT.index('/proc/furniture_joinery_carving_material('):TEXT.index('/proc/furniture_joinery_tool(')]
        self.assertIn('istype(stock, /material/wood/soft)',carve)
        self.assertIn('get_material_by_name("wood")',carve)


if __name__=='__main__':
    unittest.main()
