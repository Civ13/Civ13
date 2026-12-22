from copy import deepcopy
import hashlib
import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
from tools.liminal_maps.catalog import CATALOG,CATALOG_SHA256,HUBS,by_role,validate_catalog
from tools.liminal_maps.common import stable_u64,canonical_hash
from tools.liminal_maps.prototype import preset,generate,validate,validate_config,materialize
from tools.liminal_maps.__main__ import write_bundle,verify_bundle
from tools.liminal_maps.contracts import level_template,escape_scenario

ROOT=Path(__file__).resolve().parents[2]


class IndoorTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.result=generate(preset());assert cls.result['document'] is not None,cls.result
    def changed(self,mutate,code):
        d=deepcopy(self.result['document']);mutate(d);r=validate(d)
        self.assertFalse(r['accepted']);self.assertEqual(code,r['reasons'][0]['code'],r)
    def test_original_families(self):
        roles={r:len(by_role(r)) for r in ('ARRIVAL','HUB','ALCOVE','TRANSITION','LOWER','SERVICE','EXIT')}
        self.assertEqual(dict(ARRIVAL=2,HUB=10,ALCOVE=4,TRANSITION=1,LOWER=13,SERVICE=2,EXIT=2),roles);self.assertEqual([],validate_catalog())
        self.assertTrue(all(a['authoring']=='ORIGINAL_ABSTRACT_MASK_NO_ASSET_COPY' and a['native_admission']=='PENDING' for a in CATALOG['archetypes'].values()))
    def test_catalog_golden(self):self.assertEqual('bb984bec3b9692eb18bc481f53a4311f9fd130473fdf033dd4e9561d0a8886a8',CATALOG_SHA256)
    def test_design_example_config(self):
        self.assertEqual(preset(),json.loads((ROOT/'tools/liminal_maps/example-config.json').read_text()))
    def test_reused_helper_source_provenance(self):
        import ast
        package=ROOT/'tools/liminal_maps';proof=json.loads((package/'SOURCE-PROVENANCE.json').read_text());text=(package/'common.py').read_text()
        for node in ast.parse(text).body:
            if isinstance(node,ast.FunctionDef) and node.name in proof['copied_function_sha256']:
                self.assertEqual(proof['copied_function_sha256'][node.name],hashlib.sha256(ast.get_source_segment(text,node).encode()).hexdigest())
        self.assertEqual(proof['reused_io_sha256'],hashlib.sha256((ROOT/proof['reused_io_source_path']).read_bytes()).hexdigest())
        from tools.liminal_maps import io as liminal_io
        from tools.procedural_maps import io as procedural_io
        for name in ('read_json','new_output','json_text'):
            self.assertIs(getattr(liminal_io,name),getattr(procedural_io,name))

    def test_shared_io_rejects_invalid_input_and_existing_output(self):
        from tools.liminal_maps.io import read_json,new_output
        from unittest.mock import patch
        with tempfile.TemporaryDirectory() as path:
            folder=Path(path);source=folder/'input.json'
            for text in ('{"a":1,"a":2}','{"a":NaN}'):
                source.write_text(text,encoding='utf-8')
                with self.assertRaises(ValueError):read_json(source)
            with self.assertRaises(ValueError):read_json(folder/'world.sav')
            with self.assertRaises(ValueError):new_output(source)
            with patch.object(Path,'is_symlink',return_value=True):
                with self.assertRaisesRegex(ValueError,'symlink'):new_output(folder/'new')
    def test_manifest_version_binding_after_rehashed_file(self):
        with tempfile.TemporaryDirectory() as path:
            folder=Path(path);write_bundle(folder,self.result)
            p=folder/'manifest.json';m=json.loads(p.read_text());m['profile_version']='wrong/1';p.write_text(json.dumps(m),encoding='utf-8')
            complete=json.loads((folder/'complete.json').read_text());complete['files']['manifest.json']=hashlib.sha256(p.read_bytes()).hexdigest()
            (folder/'complete.json').write_text(json.dumps(complete),encoding='utf-8')
            with self.assertRaisesRegex(ValueError,'VERSION_BINDING'):verify_bundle(folder)
    def test_existing_random_golden(self):self.assertEqual('588a81055b889362',f"{stable_u64('42','a/1','c/1','SURFACE/1','flora','SURFACE',0,0):016x}")
    def test_default_valid(self):
        p=validate(self.result['document']);self.assertTrue(p['accepted']);self.assertFalse(p['native_ready']);self.assertEqual([204],p['completed_exit_distances'])
    def test_plan_golden(self):self.assertEqual('af172a9af72d546fca5d031d66db94ad42626cbe7d1ba6093502247d621fc02f',canonical_hash(self.result['document']))
    def test_reverse_materialization_and_immutable_input(self):
        c=preset();old=deepcopy(c);r=generate(c,traversal='reverse');self.assertEqual(self.result,r);self.assertEqual(old,c)
        d=self.result['document'];self.assertEqual(materialize(d)[0],materialize(d,iteration='reverse')[0])
    def test_all_authored_hub_families(self):
        for hub in HUBS:
            c=preset();c.update(hub_allowlist=[hub],hub_count=1);r=generate(c);self.assertIsNotNone(r['document'],r)
            self.assertEqual(hub,next(x['archetype'] for x in r['document']['rooms'] if x['id']=='hub1'))
    def test_hubs_differ_and_the_first_lower_room_is_one_seen_above(self):
        seen=set()
        for i in range(60):
            r=generate(preset(f'variety-{i}'));self.assertIsNotNone(r['document'],r)
            kinds={x['id']:x['archetype'] for x in r['document']['rooms']};hubs=[kinds[f'hub{n}'] for n in (1,2,3)]
            self.assertEqual(3,len(set(hubs)));self.assertIn(kinds['lower1'],[h+'_below' for h in hubs]);self.assertNotEqual(kinds['lower1'],kinds['lower2'])
            seen|=set(kinds.values())
        self.assertEqual(set(CATALOG['archetypes']),seen)  # no room is left unused
    def test_every_size_of_map_is_valid(self):
        for hubs in (1,4):
            for lowers in (1,4):
                c=preset();c.update(hub_count=hubs,lower_count=lowers,max_rooms=16,min_spawn_exit_tiles=20);r=generate(c)
                self.assertIsNotNone(r['document'],(hubs,lowers,r));self.assertEqual(4+2*hubs+lowers,len(r['document']['rooms']))
    def test_more_hubs_than_allowed_kinds_is_refused(self):
        c=preset();c['hub_allowlist']=c['hub_allowlist'][:2];self.assertTrue(validate_config(c))
    def test_optional_alcove_seals_unused_socket(self):
        c=preset();c['branch_alcove']=False;r=generate(c);self.assertIsNotNone(r['document'],r)
        self.assertEqual(9,len(r['document']['rooms']));self.assertEqual([dict(room=f'hub{i}',socket='N') for i in (1,2,3)],r['document']['sealed_sockets'][:3])
    def test_catalog_version_binding(self):
        c=preset();c['catalog_sha256']='0'*64;self.assertTrue(validate_config(c))
    def test_config_invariant_switch(self):
        c=preset();c['disable_exit_checks']=True;self.assertEqual('CONFIG_REJECTED',generate(c)['status'])
    def test_no_surface_profile_fallback(self):
        c=preset();c['profile']='SURFACE';self.assertEqual('CONFIG_REJECTED',generate(c)['status'])
    def test_config_room_budget(self):
        c=preset();c['max_rooms']=11;self.assertTrue(validate_config(c))
    def test_malformed_allowlist(self):
        c=preset();c['hub_allowlist']=[{}];self.assertTrue(validate_config(c))
    def test_state_search_budget_is_hard(self):
        c=preset();c.update(max_search_states=1,max_candidates=2);r=generate(c)
        self.assertIsNone(r['document']);self.assertEqual(2,len(r['ledger']))
        self.assertTrue(all(e['reasons'][0]['code']=='SEARCH_BUDGET' for e in r['ledger']))
    def test_area_budget_is_hard(self):
        c=preset();c.update(max_blueprint_tiles=256,max_candidates=2);r=generate(c)
        self.assertIsNone(r['document']);self.assertEqual(2,len(r['ledger']));self.assertTrue(all(x['reasons'][0]['code']=='TILE_BUDGET' for x in r['ledger']))
    def test_boolean_budget_rejected(self):
        c=preset();c['max_candidates']=True;self.assertTrue(validate_config(c))
    def test_native_z_not_inferred(self):self.changed(lambda d:d.update(native_z=2),'SCHEMA')
    def test_native_claim_rejected(self):self.changed(lambda d:d['links'][0].update(native_admission='APPROVED'),'SCHEMA')
    def test_wrong_plan_profile(self):self.changed(lambda d:d.update(profile='UNDERGROUND_CAVERN'),'SCHEMA')
    def test_malformed_plan_configuration_rejects_cleanly(self):self.changed(lambda d:d.update(configuration=[]),'CONFIG')
    def test_nonobject_plan_rejects_cleanly(self):self.assertEqual('SCHEMA',validate(None)['reasons'][0]['code'])
    def test_missing_socket(self):self.changed(lambda d:d['links'][0]['a'].update(socket='missing'),'SOCKET_UNKNOWN')
    def test_reused_socket(self):
        def mutate(d):
            link=deepcopy(d['links'][0]);link['id']='duplicate';d['links'].append(link)
        self.changed(mutate,'SOCKET_REUSED')
    def test_misaligned_room(self):
        def mutate(d):next(r for r in d['rooms'] if r['id']=='exit')['origin'][1]+=1
        self.changed(mutate,'SOCKET_ALIGNMENT')
    def test_wrong_facing(self):
        def mutate(d):next(l for l in d['links'] if l['id']=='lower1--lower2')['b']['socket']='W'
        self.changed(mutate,'SOCKET_MATE')
    def test_unapproved_portal_does_not_become_walk_edge(self):self.changed(lambda d:d['links'][0].update(kind='LEVEL_PORTAL'),'SOCKET_TYPE')
    def test_unknown_progress_flag(self):self.changed(lambda d:d['links'][0].update(requires_flags=['UNPRODUCED']),'FLAGS')
    def test_key_behind_its_lock(self):
        def mutate(d):next(l for l in d['links'] if l['b']['room']==next(o['room'] for o in d['objectives'] if o['id']=='find-marker'))['requires_flags']=['FOUND_MARKER']
        self.changed(mutate,'OBJECTIVE_UNREACHABLE')
    def test_objective_dependency_cycle(self):self.changed(lambda d:d['objectives'][0].update(requires_flags=['SERVICE_DONE']),'OBJECTIVE_UNREACHABLE')
    def test_blocked_marker_anchor(self):self.changed(lambda d:d['spawns'][0].update(local_at=[0,0]),'MARKER_CLEARANCE')
    def test_duplicate_spawn(self):self.changed(lambda d:d['spawns'].append(dict(d['spawns'][0],id='spawn-1')),'SPAWN_DUPLICATE')
    def test_blueprint_cannot_smuggle_floor_or_wall(self):
        def mutate(d):d['blueprint']['rows'][0]='F'+d['blueprint']['rows'][0][1:]
        self.changed(mutate,'BLUEPRINT')
    def test_overlap(self):
        def mutate(d):
            by_id={r['id']:r for r in d['rooms']};by_id['exit']['origin']=by_id['arrival']['origin'][:]
        self.changed(mutate,'ROOM_OVERLAP')
    def test_unused_socket_must_be_sealed(self):
        c=preset();c['branch_alcove']=False;d=generate(c)['document'];d['sealed_sockets']=[]
        self.assertEqual('UNSEALED_SOCKET',validate(d)['reasons'][0]['code'])
    def test_broken_room_graph(self):
        def mutate(d):
            d['links']=[l for l in d['links'] if l['id']!='stairs--lower1']
            d['sealed_sockets']=sorted(d['sealed_sockets']+[dict(room='lower1',socket='E'),dict(room='stairs',socket='W2')],key=lambda e:(e['room'],e['socket']))
            d['blueprint']=materialize(d)[0]
        self.changed(mutate,'ROOM_GRAPH')
    def test_zone_transition_requires_buffer(self):
        # An office alcove swapped for the utility room below it: the two zones would touch without the stairs between.
        catalog=deepcopy(CATALOG);d=self.result['document'];alcove=next(r['archetype'] for r in d['rooms'] if r['id']=='alcove1')
        catalog['archetypes'][alcove].update(role='LOWER',zone='UTILITY');c=preset();c['catalog_sha256']=canonical_hash(catalog);d=deepcopy(d)
        d.update(configuration=c,catalog_sha256=c['catalog_sha256'])
        for r in d['rooms']:r['zone']=catalog['archetypes'][r['archetype']]['zone']
        self.assertEqual('ZONE_ADJACENCY',validate(d,catalog)['reasons'][0]['code'])
    def test_catalog_clearance_failure(self):
        c=deepcopy(CATALOG);a=c['archetypes']['front_desk'];a['mask'][6]=a['mask'][6][:11]+'X#'
        self.assertTrue(validate_catalog(c));self.assertEqual('CATALOG_REJECTED',generate(preset(),c)['status'])
    def test_catalog_never_carries_native_approval(self):
        c=deepcopy(CATALOG);c['native_approved']=True;self.assertTrue(validate_catalog(c))
    def test_catalog_weight_bounds(self):
        c=deepcopy(CATALOG);c['archetypes']['missing_column']['tags']['rarity_weight']=0;self.assertEqual(['CATALOG_TAGS'],validate_catalog(c))
    def test_invalid_config_cannot_relax_route_length(self):self.changed(lambda d:d['configuration'].update(min_spawn_exit_tiles=255),'EXIT_DISTANCE')
    def test_roundtrip_bundle(self):
        with tempfile.TemporaryDirectory() as path:
            folder=Path(path);write_bundle(folder,self.result);v=verify_bundle(folder)
            self.assertFalse(v['native_ready']);self.assertEqual({'plan.json','manifest.json','proof.json','level-template.json','escape-scenario.json','complete.json'},{p.name for p in folder.iterdir()})
    def test_shared_template_omits_escape_predicates(self):
        d=deepcopy(self.result['document']);a=level_template(d)
        next(e for e in d['links'] if e['id']=='service--exit')['requires_flags']=[]
        b=level_template(d);self.assertEqual(a['template_id'],b['template_id']);self.assertEqual(a['identity'],b['identity'])
        self.assertTrue(all('requires_flags' not in e for e in a['identity']['geometry']['links']))
    def test_template_is_not_inhabited_instance(self):
        template=level_template(self.result['document'])
        self.assertNotIn('instance_id',template);self.assertNotIn('inhabited',template);self.assertFalse(template['native_export']['native_ready'])
    def test_template_geometry_canonical_under_list_order(self):
        d=deepcopy(self.result['document']);before=level_template(d);d['rooms'].reverse();d['links'].reverse()
        after=level_template(d);self.assertEqual(before['template_id'],after['template_id'])
    def test_default_era_is1990_and_not_native_admission(self):
        d=self.result['document'];s=escape_scenario(d,level_template(d))
        self.assertEqual(1990,s['scenario_year']);self.assertEqual('PENDING_PERIOD_ALLOWLIST',s['era_policy']['native_admission'])
        self.assertFalse(s['native_ready']);self.assertEqual([],s['era_policy']['research_ids'])
    def test_year_changes_scenario_not_template(self):
        d=self.result['document'];t=level_template(d);a=escape_scenario(d,t);b=escape_scenario(d,t,1991)
        self.assertEqual(a['template_id'],b['template_id']);self.assertNotEqual(canonical_hash(a),canonical_hash(b))
    def test_later_year_and_boolean_refused(self):
        d=self.result['document'];t=level_template(d)
        for year in [2013,1989,True]:
            with self.assertRaisesRegex(ValueError,'SCENARIO_YEAR'):escape_scenario(d,t,year)
    def test_no_gateway_power_mechanics_in_escape_spec(self):
        d=self.result['document'];s=escape_scenario(d,level_template(d))
        self.assertEqual('LIMINAL_ESCAPE',s['scenario']);self.assertNotIn('gateway_power',s);self.assertNotIn('persistence',s)
    def test_template_tamper_rejected(self):
        d=self.result['document'];t=level_template(d);t['identity']['geometry_sha256']='0'*64
        with self.assertRaisesRegex(ValueError,'TEMPLATE_BINDING'):escape_scenario(d,t)
    def test_corrupt_bundle(self):
        with tempfile.TemporaryDirectory() as path:
            folder=Path(path);write_bundle(folder,self.result);(folder/'plan.json').write_text('{}')
            with self.assertRaisesRegex(ValueError,'BUNDLE_HASH'):verify_bundle(folder)
    def test_cli_generate_verify(self):
        with tempfile.TemporaryDirectory() as path:
            folder=Path(path);config=folder/'config.json';output=folder/'plan'
            for args in [['preset','--out',str(config)],['generate','--config',str(config),'--out',str(output)],['verify',str(output)]]:
                r=subprocess.run([sys.executable,'-B','-m','tools.liminal_maps',*args],cwd=ROOT,text=True,capture_output=True);self.assertEqual(0,r.returncode,r.stdout+r.stderr)
            self.assertFalse(any(p.suffix in {'.dmm','.png'} for p in output.iterdir()))
    def test_existing_destination_preserved(self):
        with tempfile.TemporaryDirectory() as path:
            target=Path(path)/'existing.json';target.write_text('keep')
            r=subprocess.run([sys.executable,'-B','-m','tools.liminal_maps','preset','--out',str(target)],cwd=ROOT,text=True,capture_output=True)
            self.assertEqual(2,r.returncode);self.assertEqual('keep',target.read_text())
    def test_native_save_input_refused(self):
        with tempfile.TemporaryDirectory() as path:
            source=Path(path)/'world.sav';source.write_text('{}')
            r=subprocess.run([sys.executable,'-B','-m','tools.liminal_maps','validate',str(source)],cwd=ROOT,text=True,capture_output=True)
            self.assertEqual(2,r.returncode);self.assertIn('native saves are not read',r.stdout)


if __name__=='__main__':unittest.main(verbosity=2)
