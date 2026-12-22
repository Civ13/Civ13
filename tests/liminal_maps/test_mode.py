"""Escape-bound DMM export and the source contract of the Liminal Facility round (slice 4)."""
from copy import deepcopy
import json
from pathlib import Path
import re
import tempfile
import unittest
from tools.liminal_maps.prototype import preset,generate
from tools.liminal_maps.catalog import ARCHETYPES,PLANS
from tools.liminal_maps.native import (DEAD_LIGHT,ESCAPE_TYPES,LIGHT,SWALLOWED,THREAT_MIN_DISTANCE,THREAT_ROLES,ExportError,build_cells,
                                       escape_cells,export,gated_cells,parse_dmm,room_lights,threat_site,verify_export)
from tools.liminal_maps.rooms import ASSETS,WALL_LOOKS
from test_export import DEFAULT_MAP_SHA256,ROOT,defined_types

# Update together with an intended change to the rooms, turfs, exporter or escape binding.
ESCAPE_MAP_SHA256='a8834e947ea1ba318ca74414d7772da8fc38f785293ff0fc704f64c8ec22d297'
ROUND_DM=ROOT/'code/modules/1713/liminal/liminal_round.dm'
META_DM=ROOT/'code/game/objects/map_metadata/liminal_facility.dm'


def dm_list(text,name):
    body=re.search(r'var/list/'+name+r' = list\((.*?)\)\n',text,re.S).group(1)
    return [p.strip() for p in body.split(',') if p.strip()]


class ModeTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.doc=generate(preset())['document'];cls.tmp=tempfile.TemporaryDirectory();cls.root=Path(cls.tmp.name)
        cls.complete=export(cls.doc,cls.root/'escape',mode='escape')
        cls.side=json.loads((cls.root/'escape/sidecar.json').read_text())
        cls.grid,_,_=parse_dmm((cls.root/'escape/map.dmm').read_text())
    @classmethod
    def tearDownClass(cls):cls.tmp.cleanup()
    def test_escape_map_is_pinned_and_static_map_unchanged(self):
        self.assertEqual(ESCAPE_MAP_SHA256,self.complete['files']['map.dmm'])
        self.assertEqual('ESCAPE_DMM_EXPORTED',self.complete['status']);self.assertFalse(self.complete['mode_registered'])
        static=export(self.doc,self.root/'static')
        self.assertEqual(DEFAULT_MAP_SHA256,static['files']['map.dmm'])
    def test_verify_rebuilds_the_bound_map(self):
        report=verify_export(self.root/'escape',self.doc)
        self.assertEqual('VERIFIED_ESCAPE_DMM',report['status']);self.assertFalse(report['native_ready'])
        manifest=json.loads((self.root/'escape/export-manifest.json').read_text())
        self.assertEqual(('escape','LIMINAL_FACILITY'),(manifest['mode'],manifest['mode_adapter']))
    def test_anchors_carry_their_objects(self):
        def at(xy):return self.grid[(xy[0]-1,xy[1]-1)]
        self.assertEqual('ESCAPE_MODE_BOUND',self.side['status'])
        objective={o['grants_flag']:o['at'] for o in self.side['objectives']}
        self.assertIn(ESCAPE_TYPES['FOUND_MARKER']+'{pixel_y = 27}',at(objective['FOUND_MARKER']))  # hung on the wall above
        self.assertIn(ESCAPE_TYPES['SERVICE_DONE']+'{pixel_y = 27}',at(objective['SERVICE_DONE']))
        self.assertIn(ESCAPE_TYPES['spawn'],at(self.side['spawns'][0]['at']))
        self.assertEqual(ESCAPE_TYPES['extraction'],at(self.side['exits'][0]['at'])[-1])
        self.assertEqual(ESCAPE_TYPES['metadata'],self.grid[(0,0)][0])
        self.assertEqual(1,sum(e.count(ESCAPE_TYPES['metadata']) for e in self.grid.values()))
    def test_only_the_gated_link_is_sealed(self):
        self.assertEqual({'service--exit'},set(self.side['gates']))
        gates=sorted(p for p,e in self.grid.items() if ESCAPE_TYPES['gate'] in e)
        self.assertEqual(sorted((x-1,y-1) for x,y in self.side['gates']['service--exit']),gates)
        self.assertEqual(3,len(gates))
        for p in gates:self.assertEqual((ESCAPE_TYPES['gate'],ESCAPE_TYPES['extraction']),(self.grid[p][0],self.grid[p][-1]))
        self.assertEqual(['SEALED_UNTIL_FLAGS'],[l['native'] for l in self.side['links'] if l['requires_flags']])
    def test_extraction_area_is_the_exit_room(self):
        _,notes=build_cells(self.doc)
        exit_room=self.doc['exits'][0]['room']
        for p,entry in self.grid.items():
            self.assertEqual(ESCAPE_TYPES['extraction'] if notes['owner'].get(p)==exit_room else ESCAPE_TYPES['area'],entry[-1],p)
    def test_walkable_floor_gets_no_dense_mode_object(self):
        rows=self.doc['blueprint']['rows']
        for p,entry in self.grid.items():
            if rows[p[1]][p[0]]=='F' and ESCAPE_TYPES['gate'] not in entry:
                self.assertFalse({ESCAPE_TYPES['metadata']}&set(entry),p)
        self.assertNotIn('density = TRUE',ROUND_DM.read_text().split('/obj/structure/liminal_marker/service\n')[1].split('\n\n')[0])
    def test_mode_types_exist_in_code(self):
        known=defined_types()
        for key,path in ESCAPE_TYPES.items():self.assertIn(path.split('{')[0],known,key)
    def test_policy_props_cover_the_map_exactly(self):
        text=ROUND_DM.read_text()
        props=set(dm_list(text,'props'))
        used={part.split('{')[0] for entry in self.grid.values() for part in entry[:-2]}-{ESCAPE_TYPES['metadata'],ESCAPE_TYPES['spawn'].split('{')[0]}
        pieces={ASSETS[o['asset']][0] for plan in PLANS.values() for o in plan['objects'] if o['asset'] not in WALL_LOOKS}
        self.assertEqual(props,pieces|{ESCAPE_TYPES['FOUND_MARKER'],ESCAPE_TYPES['SERVICE_DONE'],ESCAPE_TYPES['gate'],SWALLOWED,LIGHT,DEAD_LIGHT})
        self.assertLessEqual(used,props)
    def test_issued_kit_is_on_the_equipment_allowlist(self):
        equipment=set(dm_list(ROUND_DM.read_text(),'equipment'))
        issued=set(re.findall(r'P\.issue\((/[a-z0-9_/]+)',META_DM.read_text()))
        self.assertTrue(issued);self.assertLessEqual(issued,equipment)
        self.assertNotIn('new /obj/item',META_DM.read_text())
    def test_only_the_pve_vote_offers_the_mode_and_avoids_lights_out_hazards(self):
        users=sorted(p.relative_to(ROOT).as_posix() for p in (ROOT/'code').rglob('*.dm') if 'MAP_LIMINAL_FACILITY' in p.read_text(encoding='utf-8',errors='ignore'))
        self.assertEqual(['code/__defines/maps.dm','code/game/objects/map_metadata/liminal_facility.dm','code/modules/1713/roundstart_etc.dm','code/processes/mapswap.dm'],users)
        defines=(ROOT/'code/__defines/maps.dm').read_text(encoding='utf-8')
        ids=re.findall(r'#define (MAP_LIMINAL_FACILITY\w*) "(\w+)"',defines)
        self.assertEqual(3,len(ids))
        pve=(ROOT/'code/processes/mapswap.dm').read_text(encoding='utf-8').split('if ("PvE (Voyage, Antarctica, etc)")')[1].split('if ("')[0]
        for name,map_id in ids:
            self.assertRegex(pve,rf'(?m)^\t+{name} = 0,')
            # scripts/mapswap.py finds the map by its file name.
            self.assertTrue((ROOT/'maps/liminal'/(map_id.lower()+'.dmm')).is_file(),map_id)
        dme=(ROOT/'civ13.dme').read_text()
        selected=dme[dme.index('// BEGIN_SELECTED_MAP'):dme.index('// END_SELECTED_MAP')]
        self.assertNotIn('liminal',selected.lower())
        meta="\n".join(l for l in META_DM.read_text().splitlines() if not l.lstrip().startswith("//"))
        for hazard in ['spawn_canopy_stranglers','piranha','extraction_timer++','gamemode_vote = TRUE']:self.assertNotIn(hazard,meta)
        # Nothing is deleted but the body of someone who got out of a Scattered round.
        self.assertEqual(1,meta.count('qdel('));self.assertIn('H.ghostize(FALSE)\n\t\tqdel(H)',meta)
        self.assertIn('gamemode_vote = FALSE',meta)
        self.assertFalse((ROOT/'config/crafting/material_recipes_liminal.txt').exists())
    def test_timer_uses_elapsed_time(self):
        text=ROUND_DM.read_text()
        self.assertIn('now - hold_started >= hold_needed',text);self.assertIn('now - started_at >= deadline_length',text)
        self.assertIn('advance(world.time)',META_DM.read_text())
    def test_tampered_escape_map_is_refused(self):
        folder=self.root/'tampered';export(self.doc,folder,mode='escape')
        text=(folder/'map.dmm').read_text();(folder/'map.dmm').write_text(text.replace(ESCAPE_TYPES['gate']+',','',1))
        with self.assertRaises(ExportError):verify_export(folder,self.doc)
    def test_unknown_mode_is_refused(self):
        with self.assertRaises(ExportError) as caught:export(self.doc,self.root/'unknown',mode='survival')
        self.assertIn('MODE',str(caught.exception))
    def test_missing_objective_is_refused(self):
        doc=deepcopy(self.doc);doc['objectives']=[o for o in doc['objectives'] if o['grants_flag']!='FOUND_MARKER']
        cells,notes=build_cells(doc)
        with self.assertRaises(ExportError) as caught:escape_cells(doc,cells,notes)
        self.assertIn('OBJECTIVES',str(caught.exception))
    def test_blocked_gate_cell_is_refused(self):
        cells,notes=build_cells(self.doc)
        p=gated_cells(self.doc,notes)['service--exit'][0];cells[p]=('/obj/structure/closet',*cells[p])
        with self.assertRaises(ExportError) as caught:escape_cells(self.doc,cells,notes)
        self.assertIn('GATE',str(caught.exception))
    # Slice 5: one threat site and steady room lights.
    def test_threat_site_is_one_safe_landmark(self):
        sites=[p for p,e in self.grid.items() if ESCAPE_TYPES['threat'] in e]
        self.assertEqual(1,len(sites))
        self.assertEqual([sites[0][0]+1,sites[0][1]+1],self.side['threat']['at'])
        room=self.side['threat']['room']
        reserved={s['room'] for s in self.doc['spawns']}|{o['room'] for o in self.doc['objectives']}|{e['room'] for e in self.doc['exits']}
        self.assertNotIn(room,reserved)
        self.assertIn(ARCHETYPES[next(r for r in self.doc['rooms'] if r['id']==room)['archetype']]['role'],THREAT_ROLES)
        self.assertEqual('lower2',room)  # the reachable eligible room farthest from the arrival
        for s in self.side['spawns']:
            self.assertGreaterEqual(abs(s['at'][0]-sites[0][0]-1)+abs(s['at'][1]-sites[0][1]-1),THREAT_MIN_DISTANCE)
        self.assertEqual('F',self.doc['blueprint']['rows'][sites[0][1]][sites[0][0]])
        self.assertFalse([e for e in self.grid[sites[0]][1:-2] if not e.startswith(LIGHT)])  # nothing but a light may share the site
        self.assertTrue(ESCAPE_TYPES['threat'].startswith('/obj/effect/landmark'))  # never on the era-policy prop list
    def test_threat_site_is_dropped_when_no_room_qualifies(self):
        doc=deepcopy(self.doc);cells,notes=build_cells(doc)
        def block(room):doc['spawns']=doc['spawns']+[dict(id='spawn-'+room,room=room,local_at=[2,2])]
        block('lower2');self.assertEqual('hub3',threat_site(doc,cells,notes,{})[1])  # now the farthest from both starts
        for room in ('lower1','stairs','hub1','hub2','hub3'):block(room)
        self.assertEqual((None,None),threat_site(doc,cells,notes,{}))
    def test_every_room_is_lit(self):
        _,notes=build_cells(self.doc);lights=room_lights(self.doc)
        for room in self.doc['rooms']:
            here=[kind for p,kind in lights.items() if notes['owner'][p]==room['id']];intent=ARCHETYPES[room['archetype']]['tags']['light_intent']
            self.assertIn(LIGHT,here,room['id'])
            if intent=='DIM':self.assertEqual([LIGHT],here,room['id'])
            if intent=='ON':self.assertNotIn(DEAD_LIGHT,here,room['id'])
        placed=[p for p,e in self.grid.items() if LIGHT in e];self.assertEqual(sorted([x+1,y+1] for x,y in placed),self.side['lights'])
    def test_lights_hang_over_open_tiles(self):
        for x,y in room_lights(self.doc):self.assertIn(self.doc['blueprint']['rows'][y][x],'FB')
        text=ROUND_DM.read_text()
        self.assertIn('location = AREA_INSIDE',text.split('/area/caribbean/liminal\n')[1].split('\n\n')[0])
        self.assertIn('times_of_day = list("Night")',META_DM.read_text())
    def test_lamp_types_need_no_power(self):
        text=(ROOT/'code/modules/1713/modern_items.dm').read_text();parent=LIGHT.rpartition('/')[0]
        self.assertIn(parent+'\n\tpowerneeded = 0\n\ton = TRUE',text)
    def test_threat_site_is_never_behind_a_gate(self):
        doc=deepcopy(self.doc);cells,notes=build_cells(doc)
        for l in doc['links']:
            if l['id']=='lower1--lower2':l['requires_flags']=['SERVICE_DONE']
        self.assertEqual('lower1',threat_site(doc,cells,notes,{})[1])  # nothing past the gate qualifies
        for l in doc['links']:
            if l['id']=='stairs--lower1':l['requires_flags']=['SERVICE_DONE']
        self.assertEqual('stairs',threat_site(doc,cells,notes,{})[1])
