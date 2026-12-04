"""Offline harness contracts and omission controls. Never launch native code."""
from copy import deepcopy
from datetime import datetime,timezone
import importlib.util,json,sys,tempfile,unittest
from pathlib import Path
from types import SimpleNamespace as N
from unittest.mock import patch
HERE=Path(__file__).resolve().parent
ROOT=HERE.parents[1]
sys.path.insert(0,str(HERE))
import protocol as P
import prepare as Q
import supervisor as S
import runner as R
import acquire as A
import dependency_audit as D
import client_prerequisites as C
import firewall_witness as F
from budget import EvidenceBudget

class FirewallCoverageTests(unittest.TestCase):
    ranges = ['0.0.0.0-126.255.255.255', '128.0.0.0-255.255.255.255',
              '::/128', '::2-ffff:ffff:ffff:ffff:ffff:ffff:ffff:ffff']

    def test_complete_and_partial_address_families(self):
        self.assertTrue(F.complete_policy(self.ranges))
        for i in range(len(self.ranges)):
            self.assertFalse(F.complete_policy(self.ranges[:i] + self.ranges[i+1:]))

    def test_loopback_block_and_interface_gap_are_rejected(self):
        self.assertFalse(F.complete_policy(self.ranges + ['::1']))
        self.assertFalse(F.complete_policy(['1.0.0.0-126.255.255.255', *self.ranges[1:]]))


def modeled_trace(row,case,before,after,phases):
    # Protocol-only synthetic samples, never runtime or pixel evidence.
    enabled=row['class']=='viewer_move' and row['iteration']==1
    row.update(trace_enabled=int(enabled),trace=[],trace_bytes=0,trace_entered_calls=0,trace_pulses=0)
    if not enabled:return
    def state(source,failed=False):
        front=source['identities'][0]
        return dict(client=1,body='body1',position=[12,12,1,0,0],dirty=int(failed),mask_dirty=int(failed),context_retired=0,
                    revision=1,mutations=int(failed),eye_owned=1,turf_matches=int(not failed),mask_epoch_present=1,mask_epoch_matches=1,
                    mask_count=10,hidden_mask='mask1',hidden_denial=1,scene_active=int(case['mode']=='root'),fallback_reason=source['fallback_reason'],
                    root_frames=case['roots'] if front['published_frame'] else 0,fallback_images=int(case['mode']=='fallback' and front['image'] is not None),
                    root=front['root'],image=front['image'],frame=front['published_frame'],icon_present=front['native_icon_present'],image_member=int(front['image'] is not None))
    gone=phases[0]['clients'][0]
    sequence=[('event_begin',before[0]),('native_begin',before[0]),('entered_begin',before[0]),
              ('root_invalidate_before',before[0]),('root_invalidate_after',gone),('mask_invalidate_before',gone),('mask_invalidate_after',gone),
              ('entered_end',gone),('native_return',gone),('postmove',gone),('root_refresh_return',after[0]),('mask_refresh_return',after[0]),
              ('reconcile_return',after[0]),('mutation_control_begin',after[0]),('reconcile_begin',gone),
              ('mutation_suspended',gone),('reconcile_return',gone),('mutation_control_observed',gone),('mutation_control_recovered',after[0]),('event_end',after[0])]
    row['trace_pulses']=1;row['trace_entered_calls']=1
    for index,(phase,source) in enumerate(sequence):
        invalid='invalidate' in phase
        reason='entered_mover' if invalid else 'mutation_control' if 13<=index<=18 else 'movement'
        row['trace'].append(dict(seq=index+1,phase=phase,tick=1,usage=index,native_seq=int(index>0),reason=reason,
                                subject='subject',changed='body1' if invalid else None,changed_is_body=int(invalid),possible_opacity=0 if invalid else None,
                                viewer_refresh=0 if invalid else None,result=2 if phase=='native_return' else None,
                                state=state(source,14<=index<=17)))
    row['trace_bytes']=len(json.dumps(row['trace'],separators=(',',':')).encode())

def witness():
    rows=[]
    for case in P.CASES:
        for kind in P.CLASSES:
            for iteration in range(1,26):
                def state(index,after=False):
                    moved=kind=='viewer_move' and case['mode']=='fallback' and index==1 and after
                    return dict(client=index,view='15x15',pan=[0,0],client_engine=[516,1689],scene_active=int(case['mode']=='root'),fallback_reason=None if case['mode']=='root' else 'native foreground or mixed-layer appearance',discovered=case['roots'],identities=[dict(root='root'+str(index),image='image'+str(index)+('new' if moved else ''),published_frame='frame' if case['mode']=='root' else None,native_icon_present=1,in_client_images=1,override=1,plane=1,mouse_opacity=1)])
                before=[state(i) for i in range(1,case['viewers']+1)];after=[state(i,True) for i in range(1,case['viewers']+1)]
                phases=[]
                if kind=='viewer_move':
                    entered=deepcopy(before);front=entered[0]['identities'][0];front.update(published_frame=None,native_icon_present=0)
                    if case['mode']=='fallback':front['image']=None
                    phases=[dict(phase='entered',clients=entered),dict(phase='postmove',clients=deepcopy(entered))]
                timer=dict(name='event',start_tick=1,end_tick=1,start_usage=1,end_usage=2,tick_lag=.5)
                row=dict(case=case['id'],**{'class':kind},iteration=iteration,viewers=case['viewers'],roots=case['roots'],mode=case['mode'],native_returns=[dict(result=2,sx=2,sy=0)] if kind=='viewer_move' else [],scene_valid=1,safe=1,other_sync_captures=0,before=before,after=after,phases=phases,timings=[dict(timer,name='reconcile',client=1)],event_timer=timer,allowance_ms=12.5,scheduled=dict(timings=[dict(timer,name='reconcile',client=i) for i in range(1,case['viewers']+1)],counters={}))
                if kind=='viewer_move' and iteration==1:row['capture_failed']=deepcopy(phases[0]['clients'])
                if kind=='queued_light':
                    row['pending_committed']=deepcopy(before);row['light_notifications']=dict(calls=128,resolved=128,unresolved=0,sum_ms=2,max_ms=.02)
                modeled_trace(row,case,before,after,phases)
                rows.append(row)
    return dict(head='a'*40,binding='run',engine=[516,1689],world=dict(map=[64,64,1],view='15x15',fps=20,tick_lag=.5,icon_size=32,seed=13013),error=None,cleanup=1,events=800,pixels_verified=0,trace_schema=1,trace_events=8,trace_bytes=sum(r['trace_bytes'] for r in rows)),rows

class Protocol(unittest.TestCase):
    def test_complete_native_schema_and_limits(self):
        receipt,rows=witness();s=P.validate(receipt,rows,'a'*40,'run')
        self.assertTrue(s['native_dispatch_validated']);self.assertFalse(s['pixels_verified']);self.assertEqual(len(rows),800)
        self.assertEqual(sum(r['iteration']>5 for r in rows),640)
        self.assertEqual(P.LIMITS['rss_bytes'],1920*1024**2)
    def test_diagnostic_trace_is_bounded_correlated_and_not_recorded_measurement_data(self):
        receipt,rows=witness();P.validate(receipt,rows,'a'*40,'run')
        self.assertEqual(sum(r['trace_enabled'] for r in rows),8)
        for mutation in ('missing','sequence','reason','native_seq','native_result','mask_fact','stale_capture','row_bound','byte_bound','measured','receipt'):
            with self.subTest(mutation=mutation):
                receipt,rows=witness();row=next(r for r in rows if r['trace_enabled']);trace=row['trace']
                if mutation=='missing':row['trace']=[]
                if mutation=='sequence':trace[1]['seq']=99
                if mutation=='reason':
                    for item in trace:
                        if 'invalidate' in item['phase']:item['reason']='movement'
                if mutation=='native_seq':next(x for x in trace if x['phase']=='native_return')['native_seq']=0
                if mutation=='native_result':next(x for x in trace if x['phase']=='native_return')['result']=None
                if mutation=='mask_fact':trace[0]['state']['mask_epoch_matches']=None
                if mutation=='stale_capture':next(x for x in trace if x['phase']=='mutation_control_observed')['state']['icon_present']=1
                if mutation=='row_bound':row['trace']=trace*4
                if mutation=='byte_bound':row['trace_bytes']=65537
                if mutation=='measured':
                    target=next(r for r in rows if r['class']=='viewer_move' and r['iteration']==6);target.update(deepcopy({k:row[k] for k in ('trace_enabled','trace','trace_bytes','trace_entered_calls','trace_pulses')}))
                if mutation=='receipt':receipt['trace_events']=7
                with self.assertRaises(ValueError):P.validate(receipt,rows,'a'*40,'run')

    def test_mutation_suspension_requires_actual_branch_cause_not_failed_capture(self):
        _,rows=witness();baseline=next(r for r in rows if r['trace_enabled']);case=P.CASES[0]
        P.validate_trace(baseline,case)
        for defect in ('failed_capture_label','missing_reconcile','no_mutation','wrong_reason','unowned','unclosed','capture_phase'):
            with self.subTest(defect=defect):
                row=deepcopy(baseline);trace=row['trace']
                suspended=next(x for x in trace if x['phase']=='mutation_suspended')
                if defect=='failed_capture_label':suspended['phase']='capture_unavailable'
                if defect=='missing_reconcile':trace[14]['phase']='event_begin'
                if defect=='no_mutation':suspended['state']['mutations']=0
                if defect=='wrong_reason':suspended['reason']='movement'
                if defect=='unowned':suspended['state']['eye_owned']=0
                if defect=='unclosed':next(x for x in trace if x['phase']=='mutation_control_recovered')['state']['mutations']=1
                if defect=='capture_phase':trace[16]['phase']='capture_unavailable'
                with self.assertRaises(ValueError):P.validate_trace(row,case)

    def test_native_omission_and_unsafe_identity_controls(self):
        for mutation in ('entered','root_stale','fallback_retained','unrelated','capture_failed','pending','budget_fallback','density','extra_event'):
            with self.subTest(mutation=mutation):
                receipt,rows=witness();root=next(r for r in rows if r['class']=='viewer_move' and r['mode']=='root' and r['iteration']==1)
                fallback=next(r for r in rows if r['class']=='viewer_move' and r['mode']=='fallback')
                if mutation=='entered':root['phases']=root['phases'][1:]
                if mutation=='root_stale':root['phases'][0]['clients'][0]['identities'][0]['published_frame']='stale'
                if mutation=='fallback_retained':fallback['phases'][0]['clients'][0]['identities'][0]['image']='retained'
                if mutation=='unrelated':next(r for r in rows if r['class']=='opaque_move' and r['viewers']==2)['other_sync_captures']=1
                if mutation=='capture_failed':root['capture_failed'][0]['identities'][0]['native_icon_present']=1
                if mutation=='pending':next(r for r in rows if r['class']=='queued_light')['pending_committed'][0]['identities'][0]['image']=None
                if mutation=='budget_fallback':fallback['before'][0]['fallback_reason']='scene atom audit budget exceeded'
                if mutation=='density':root['before'][0]['discovered']=63
                if mutation=='extra_event':rows.append(rows[0])
                with self.assertRaises(ValueError):P.validate(receipt,rows,'a'*40,'run')
    def test_notification_aggregation_overflow_and_unresolved_controls(self):
        receipt,rows=witness();row=next(r for r in rows if r['class']=='queued_light')
        self.assertTrue(P.validate(receipt,rows,'a'*40,'run')['native_dispatch_validated'])
        row['light_notifications']['calls']=129
        with self.assertRaises(ValueError):P.validate(receipt,rows,'a'*40,'run')
        row['light_notifications'].update(calls=128,resolved=127,unresolved=1)
        self.assertFalse(P.validate(receipt,rows,'a'*40,'run')['cost_accepted'])

    def test_absent_native_image_flags_are_numeric_not_null(self):
        source=(HERE/'probe.dm').read_text()
        self.assertIn('"native_icon_present"=(I && !isnull(I.icon)) ? 1 : 0',source)
        self.assertIn('"in_client_images"=(I && (I in C.images)) ? 1 : 0',source)
        receipt,rows=witness()
        row=next(r for r in rows if r['class']=='viewer_move' and r['mode']=='fallback' and r['iteration']==1)
        self.assertEqual(row['capture_failed'][0]['identities'][0]['native_icon_present'],0)
        row['capture_failed'][0]['identities'][0]['native_icon_present']=None
        with self.assertRaises(ValueError):P.validate(receipt,rows,'a'*40,'run')

    def test_invalid_native_receipts_never_pass(self):
        for field,value in [('head','b'*40),('binding','other'),('engine',[516,1681]),('cleanup',0),('pixels_verified',1),('error','native failure')]:
            receipt,rows=witness();receipt[field]=value
            with self.subTest(field=field),self.assertRaises(ValueError):P.validate(receipt,rows,'a'*40,'run')
    def test_unresolved_timers_are_never_zero_or_accepted(self):
        for tick,end in [(2,3),(1,0)]:
            row=dict(start_tick=1,end_tick=tick,start_usage=1,end_usage=end,tick_lag=.5)
            self.assertIsNone(P.same_tick_ms(row))
        self.assertEqual(P.same_tick_ms(dict(start_tick=1,end_tick=1,start_usage=10,end_usage=20,tick_lag=.5)),5)
        receipt,rows=witness();rows[0]['timings'][0]['end_tick']=2
        summary=P.validate(receipt,rows,'a'*40,'run');self.assertFalse(summary['cost_accepted']);self.assertEqual(len(summary['unresolved']),1)
        receipt,rows=witness();rows[5]['event_timer']['end_tick']=2
        self.assertFalse(P.validate(receipt,rows,'a'*40,'run')['cost_accepted'])
    def test_review_hash_deadline_and_host_binding(self):
        env=dict(RUNNER_ENVIRONMENT='github-hosted',RUNNER_OS='Windows',GITHUB_REPOSITORY='Civ13/Civ13',GITHUB_EVENT_NAME='workflow_dispatch',GITHUB_RUN_ATTEMPT='1',GITHUB_SHA='a'*40,GITHUB_WORKFLOW_SHA='a'*40)
        now=datetime(2026,11,2,6,tzinfo=timezone.utc);raw=b'manifest';until='2026-11-02T13:23:00Z'
        self.assertGreater(P.admit('a'*40,raw,P.digest(raw),until,env,now),now.timestamp())
        for key,value in [('RUNNER_ENVIRONMENT','self-hosted'),('GITHUB_RUN_ATTEMPT','2'),('GITHUB_SHA','b'*40),('RUNNER_OS','Linux')]:
            with self.subTest(key=key),self.assertRaises(ValueError):P.admit('a'*40,raw,P.digest(raw),until,dict(env,**{key:value}),now)
        with self.assertRaises(ValueError):P.admit('a'*40,raw,P.digest(raw),'2026-11-03T13:23:00Z',env,now)
        with self.assertRaises(ValueError):P.admit('a'*40,raw,'0'*64,until,env,now)
        with self.assertRaises(ValueError):P.admit('a'*40,raw,P.digest(raw),'2026-11-02T06:00:01Z',env,now)

class Preparation(unittest.TestCase):
    def test_current_source_anchors_are_exact_and_instrumented_only(self):
        for rel in set(Q.SPANS)|{'code/datums/observation/moved.dm','code/modules/visibility/root_light_snapshot.dm'}:
            text=(ROOT/rel).read_text();adapted=Q.adapt(rel,text)
            self.assertIn('tree_native_',adapted)
            for header,name in Q.SPANS.get(rel,[]):
                self.assertEqual(adapted.count('tree_native_begin("'+name+'", src)'),1)
                self.assertIn(header,adapted)
        text=(ROOT/'code/modules/client/client_procs.dm').read_text()
        for header in ('/client/New(TopicData)','/client/Topic(href, href_list, hsrc)','/client/Del()'):Q.proc(text,header)
        Q.proc((ROOT/'tests/human_subtile/probe.dm').read_text(),'/proc/human_subtile_fixture_initialize()')
    def test_frame_cache_counter_preserves_current_and_baseline_calls(self):
        relative = 'code/modules/visibility/root_tree_presenter.dm'
        source = (ROOT / relative).read_text()
        current = (
            '!frame || frame_appearances[T] != source_appearance || '
            'frame_lights[T] != rgb || frame_dirs[T] != T.dir'
        )
        baseline = '!frame_inputs_unchanged(T, rgb, source_appearance)'
        for call in (current, baseline):
            with self.subTest(call=call):
                adapted = Q.adapt(relative, source.replace(current, call))
                self.assertEqual(adapted.count(f'var/tree_native_cache_miss = {call}'), 1)
                self.assertEqual(adapted.count('tree_native_count("frame_cache_hits", src)'), 1)
                self.assertEqual(adapted.count('if(tree_native_cache_miss)'), 1)
        with self.assertRaises(ValueError):
            Q.adapt(relative, source.replace(current, 'FALSE'))

    def test_incremental_trace_observations_strip_to_the_existing_adapters(self):
        import re
        for rel in set(Q.SPANS)|{'code/datums/observation/moved.dm','code/modules/visibility/root_light_snapshot.dm'}:
            original=(ROOT/rel).read_text();traced=Q.adapt(rel,original);base=Q.adapt(rel,original,trace=False)
            stripped=''.join(line for line in traced.splitlines(True) if 'tree_native_trace' not in line)
            with self.subTest(source=rel):self.assertEqual(stripped,base)
        source=(ROOT/'code/datums/observation/moved.dm').read_text()
        traced=Q.adapt('code/datums/observation/moved.dm',source)
        self.assertIn('los_invalidate(old_loc, am.opacity)',traced);self.assertIn('los_invalidate(am)',traced)
        self.assertLess(traced.index('entered_old_loc'),traced.index('los_invalidate(old_loc, am.opacity)'))
        self.assertLess(traced.index('entered_mover'),traced.index('los_invalidate(am)'))
        native=Q.adapt('code/game/mob/mob_movement.dm',(ROOT/'code/game/mob/mob_movement.dm').read_text())
        self.assertEqual(native.count('tree_native_trace_native_begin(src)'),native.count('tree_native_engine_return(src, .)'))
        probe=(HERE/'probe.dm').read_text()
        for control in ('trace_row_limit','trace_byte_limit','trace_total_byte_limit','trace_missing_native_begin','trace_entered_limit','trace_native_pulse_limit'):
            self.assertIn(control,probe)
        self.assertIn('row["iteration"] == 1',probe)
        self.assertLess(probe.index('tree_native_trace_finish(row)'),probe.index('var/list/scheduled = list('))

    def test_mutation_suspension_phase_is_in_actual_early_return_before_capture(self):
        relative='code/modules/visibility/los_lifecycle.dm'
        source=(ROOT/relative).read_text();adapted=Q.adapt(relative,source)
        start=adapted.index('if(((persistence_active_operation')
        end=adapted.index('var/key = V.presentation_key()',start)
        branch=adapted[start:end]
        self.assertEqual(branch.count('tree_native_trace("mutation_suspended", src)'),1)
        self.assertLess(branch.index('root_tree_presenter.invalidate()'),branch.index('"mutation_suspended"'))
        self.assertLess(branch.index('los_dirty = TRUE'),branch.index('"mutation_suspended"'))
        self.assertLess(branch.index('"mutation_suspended"'),branch.index('tree_native_end(tree_native_clock)'))
        self.assertLess(branch.index('"mutation_suspended"'),branch.index('"reconcile_return"'))
        self.assertTrue(branch.rstrip().endswith('return'))
        self.assertNotIn('V.capture(',branch);self.assertNotIn('"capture_unavailable"',branch)
        self.assertLess(end,adapted.index('var/datum/los_snapshot/S = V.capture(TRUE)'))
        failed=adapted[adapted.index('if(!S)'):]
        self.assertIn('tree_native_trace("capture_unavailable", src)',failed)
        with self.assertRaises(ValueError):Q.adapt(relative,source.replace('|| V.mutations.len) && V.eligible())','|| FALSE) && V.eligible())',1))

    def test_source_selector_drift_fails_closed(self):
        with self.assertRaises(ValueError):Q.adapt('code/datums/observation/moved.dm','/atom/Entered()\n\treturn\n')
        with self.assertRaises(ValueError):Q.instrument('/proc/f()\n\treturn\n/proc/f()\n\treturn\n','/proc/f()','span')
    def test_prepared_input_tampering_fails_before_launch(self):
        with tempfile.TemporaryDirectory() as d:
            root=Path(d);(root/'stage').mkdir();(root/'stage/input.dm').write_bytes(b'good');m=dict(input_files={'input.dm':dict(bytes=4,sha256=P.digest(b'good'))})
            self.assertEqual(R.inputs(root,m),root/'stage');(root/'stage/input.dm').write_bytes(b'evil')
            with self.assertRaises(ValueError):R.inputs(root,m)
            (root/'stage/input.dm').write_bytes(b'good');(root/'stage/extra.dm').write_bytes(b'unreviewed')
            with self.assertRaises(ValueError):R.inputs(root,m)
    def test_wrong_pinned_download_never_reaches_extraction_or_installation(self):
        import io
        with tempfile.TemporaryDirectory() as d,patch.dict(A.os.environ,{'RUNNER_ENVIRONMENT':'github-hosted','RUNNER_OS':'Windows'}):
            pin=dict(version='516.1689',url='https://www.byond.com/download/build/516/516.1689_byond.exe',bytes=3,sha256='0'*64)
            with patch.object(A.urllib.request,'urlopen',return_value=io.BytesIO(b'bad')),patch.object(A.subprocess,'run') as extraction:
                with self.assertRaises(ValueError):A.acquire(Path(d)/'new',pin)
                extraction.assert_not_called()

    def test_notification_source_bound_and_universal_failed_row_retention(self):
        source=(HERE/'probe.dm').read_text()
        self.assertIn('notifications["calls"] <= 128',source)
        self.assertLess(source.index('if(clock["name"] == "light_notify")'),source.index('timings.len < 64'))
        overlay=(ROOT/'code/modules/lighting/lighting_overlay.dm').read_text()
        _,_,body=Q.proc(overlay,'/atom/movable/lighting_overlay/proc/update_overlay()')
        self.assertEqual(body.count('root_tree_light_changed('),1)
        _,_,finish=Q.proc(source,'/proc/tree_native_finish(error)')
        self.assertLess(finish.index('tree_native_save_failure(error)'),finish.index('tree_native_active_row = null'))
        self.assertIn('length(encoded) <= 131072',source)

    def test_global_cleanup_has_explicit_world_receivers(self):
        # The first native compile rejected implicit world members in this
        # global proc. Check both operations and independent omission controls.
        source=(HERE/'probe.dm').read_text()
        _,_,finish=Q.proc(source,'/proc/tree_native_finish(error)')
        def check(body):
            self.assertRegex(body,r'world\.OpenPort\("none"\)')
            self.assertRegex(body,r'!world\.port\b')
            self.assertNotRegex(body,r'(?<![\w.])OpenPort\(')
            self.assertNotRegex(body,r'!port\b')
        check(finish)
        for member in ('OpenPort','port'):
            with self.subTest(member=member),self.assertRaises(AssertionError):
                check(finish.replace('world.'+member,member,1))

    def test_no_model_or_frozen_fixture_in_native_entry(self):
        text=(HERE/'probe.dm').read_text();self.assertIn('H.SelfMove(',text);self.assertIn('begin_change()',text);self.assertIn('C.reconcile_geometric_los()',text)
        self.assertNotIn('IdentityTrace',text);self.assertNotIn('test_production.py',(HERE/'prepare.py').read_text())
        self.assertIn('new /obj/tree_native_fallback(C.mob.loc)',text)
        self.assertNotIn('root_tree_presentation/fixture.dm',(HERE/'prepare.py').read_text())

class Containment(unittest.TestCase):
    def test_only_exact_loopback_endpoint_is_admitted(self):
        listen=dict(protocol='tcp',address='127.0.0.1',port=59479,remote_address='0.0.0.0',remote_port=0,state='listen')
        self.assertTrue(S.socket_ok(listen,59479,True));self.assertFalse(S.socket_ok(listen,59479,False))
        client=dict(protocol='tcp',address='127.0.0.1',port=40000,remote_address='127.0.0.1',remote_port=59479,state='5')
        self.assertTrue(S.socket_ok(client,59479,False))
        for bad in (dict(client,address='0.0.0.0'),dict(client,remote_address='1.1.1.1'),dict(client,remote_port=59478),dict(client,protocol='udp')):
            self.assertFalse(S.socket_ok(bad,59479,False))
    def test_derived_launcher_changes_only_reviewed_binary_guard(self):
        import ast
        text=(ROOT/'tests/human_subtile/native_1688/windows.py').read_text()
        tree=ast.parse(text);method=next(n for c in tree.body if isinstance(c,ast.ClassDef) and c.name=='Adapter' for n in c.body if isinstance(n,ast.FunctionDef) and n.name=='launch')
        original=''.join(text.splitlines(True)[method.lineno-1:method.end_lineno])
        derived=S.derive_launch(original);compile(derived,'<offline derived source>','exec')
        self.assertIn('AssignProcessToJobObject',derived);self.assertIn('ResumeThread',derived)
        self.assertIn('APPDATA=str(envroot)',derived);self.assertNotIn('from guard_config',derived)
        with self.assertRaises(ValueError):S.derive_launch('def launch():\n    return None\n')

    def test_unexpected_cumulative_child_is_rejected_without_launch(self):
        adapter=N(accounting=lambda:N(total=1,terminated=0,active=1));fake=N(a=adapter,windows=N(),owned=N(query_members=lambda a:dict(pids=[])))
        with tempfile.TemporaryDirectory() as d,patch.object(S,'facade',return_value=fake):
            owned=S.OwnedRun(Path(d),{})
            with self.assertRaises(ValueError):owned.poll()
            failed=json.loads((Path(d)/'supervision.jsonl').read_text());self.assertIn('error',failed);self.assertEqual(failed['total'],1)
    def test_supervision_stream_is_linear_and_preserves_bounds(self):
        fake=N(a=N(),windows=N(),owned=N())
        with tempfile.TemporaryDirectory() as d,patch.object(S,'facade',return_value=fake):
            owned=S.OwnedRun(Path(d),{})
            for n in range(100):owned.record_sample(dict(sample=n,rss=n))
            path=Path(d)/'supervision.jsonl';rows=[json.loads(x) for x in path.read_text().splitlines()]
            self.assertEqual(len(rows),100);self.assertEqual(rows[0]['sample'],0);self.assertEqual(rows[-1]['sample'],99)
            self.assertLess(path.stat().st_size,100*100)
            summary=owned.summary();self.assertEqual(summary['records'],100);self.assertEqual(summary['peak_rss'],99)
            owned.stream_bytes=4*1024**2;before=path.read_bytes()
            with self.assertRaises(ValueError):owned.record_sample(dict(sample=101))
            self.assertEqual(path.read_bytes(),before)

    def test_live_budget_includes_stage_logself_nested_and_unexpected_logs(self):
        with tempfile.TemporaryDirectory() as d:
            root=Path(d);stage=root/'stage';out=root/'out';stage.mkdir();out.mkdir();(stage/'input.dm').write_bytes(b'ok')
            budget=EvidenceBudget(stage,out,{'input.dm':dict(bytes=2)});budget.state_cap=4096
            (stage/'tree_refresh.log').write_bytes(b'x'*2000);nested=stage/'data/logs/runtime';nested.mkdir(parents=True);(nested/'native.txt').write_bytes(b'y'*3000)
            with self.assertRaises(ValueError):budget.check(force=True)
            row=json.loads((out/'evidence-budget.jsonl').read_text());self.assertGreaterEqual(row['state_bytes'],5000);self.assertIn('error',row)
            self.assertIn('stage/tree_refresh.log',budget.generated)
    def test_live_budget_unknown_paths_and_source_growth_fail_closed(self):
        with tempfile.TemporaryDirectory() as d:
            root=Path(d);stage=root/'stage';out=root/'out';stage.mkdir();out.mkdir();source=stage/'input.dm';source.write_bytes(b'ok')
            budget=EvidenceBudget(stage,out,{'input.dm':dict(bytes=2)});budget.state_cap=4096
            rogue=stage/'code';rogue.mkdir();(rogue/'rogue.log').write_bytes(b'x'*5000)
            with self.assertRaises(ValueError):budget.check(force=True)
            self.assertIn('stage/code/rogue.log',budget.generated)
            source.write_bytes(b'grown')
            with self.assertRaises(ValueError):budget.check(force=True)
    def test_live_budget_resource_exemption_is_narrow_and_bounded(self):
        with tempfile.TemporaryDirectory() as d:
            root=Path(d);stage=root/'stage';out=root/'out';stage.mkdir();out.mkdir()
            (stage/'tree_refresh.rsc').write_bytes(b'x'*256)
            budget=EvidenceBudget(stage,out,{});budget.artifact_cap=128
            with self.assertRaises(ValueError):budget.check(force=True)
            self.assertIn('resources',budget.last_row['error'])

    def test_retention_rejects_doubled_nine_mib_event_copy(self):
        with tempfile.TemporaryDirectory() as d:
            root=Path(d);stage=root/'stage';out=root/'out';stage.mkdir();out.mkdir()
            (stage/'events.jsonl').write_bytes(b'x'*(9*1024**2))
            budget=EvidenceBudget(stage,out,{});budget.check(force=True)
            self.assertLess(budget.last_row['state_bytes'],16*1024**2)
            receipt=dict(status='passed')
            def persist():(out/'execution-receipt.json').write_text(json.dumps(receipt))
            R.retain_evidence(stage,out,budget,receipt,persist)
            self.assertEqual(receipt['status'],'failed')
            self.assertTrue(receipt['diagnostics'][0]['truncated'])
            self.assertLessEqual((out/'native-events.jsonl').stat().st_size,1024**2)
            self.assertLess(budget.last_row['state_bytes'],16*1024**2)

    def test_retention_discovers_late_cleanup_log_and_rejects_overflow(self):
        for size,expected in [(1024,'passed'),(17*1024**2,'failed')]:
            with self.subTest(size=size),tempfile.TemporaryDirectory() as d:
                root=Path(d);stage=root/'stage';out=root/'out';stage.mkdir();out.mkdir()
                budget=EvidenceBudget(stage,out,{});budget.check(force=True)
                # This diagnostic appears after the previous live poll, during cleanup.
                late=stage/'late/cleanup.log';late.parent.mkdir();late.write_bytes(b'x'*size)
                receipt=dict(status='passed')
                def persist():(out/'execution-receipt.json').write_text(json.dumps(receipt))
                R.retain_evidence(stage,out,budget,receipt,persist)
                self.assertEqual(receipt['status'],expected)
                self.assertIn('stage/late/cleanup.log',budget.generated)
                if expected=='passed':self.assertEqual((out/'diagnostics/stage/late/cleanup.log').stat().st_size,size)
                else:self.assertFalse((out/'diagnostics/stage/late/cleanup.log').exists())

    def test_final_census_runs_after_actual_receipt_and_copies(self):
        with tempfile.TemporaryDirectory() as d:
            root=Path(d);stage=root/'stage';out=root/'out';stage.mkdir();out.mkdir()
            budget=EvidenceBudget(stage,out,{});receipt=dict(status='passed')
            def persist():
                (out/'execution-receipt.json').write_text(json.dumps(receipt))
                (out/'late-receipt-diagnostic.log').write_bytes(b'x'*(17*1024**2))
            R.retain_evidence(stage,out,budget,receipt,persist)
            self.assertEqual(receipt['status'],'failed')
            self.assertIn('output/late-receipt-diagnostic.log',budget.generated)
            self.assertIn('error',budget.last_row)

    def test_census_accounts_for_its_own_final_append(self):
        with tempfile.TemporaryDirectory() as d:
            root=Path(d);stage=root/'stage';out=root/'out';stage.mkdir();out.mkdir()
            (stage/'log.txt').write_bytes(b'x'*4090)
            budget=EvidenceBudget(stage,out,{});budget.state_cap=4096
            with self.assertRaisesRegex(ValueError,'append exceeds'):budget.check(force=True)

    def test_expired_or_unreviewed_execution_emits_failure_before_native(self):
        with tempfile.TemporaryDirectory() as d:
            root=Path(d);prep=root/'prep';prep.mkdir();(prep/'tree-native-manifest.json').write_text(json.dumps(dict(head='a'*40)))
            with patch.object(R,'OwnedRun') as native,self.assertRaises(ValueError):R.execute(prep,root,'0'*64,'2026-11-02T13:23:00Z',root/'out',1)
            native.assert_not_called();receipt=json.loads((root/'out/execution-receipt.json').read_text());self.assertEqual(receipt['status'],'failed');self.assertFalse(receipt['native_executed'])


class DependencyAudit(unittest.TestCase):
    @staticmethod
    def pe(normal=None, delay=None, machine=0x14c):
        import struct
        raw=bytearray(1024);raw[:2]=b'MZ';struct.pack_into('<I',raw,0x3c,0x80);raw[0x80:0x84]=b'PE\0\0'
        bits64=machine==0x8664;size=240 if bits64 else 224;opt=0x98
        struct.pack_into('<HH',raw,0x84,machine,1);struct.pack_into('<H',raw,0x94,size)
        struct.pack_into('<H',raw,opt,0x20b if bits64 else 0x10b);struct.pack_into('<I',raw,opt+60,512);struct.pack_into('<I',raw,opt+(108 if bits64 else 92),16)
        struct.pack_into('<Q' if bits64 else '<I',raw,opt+(24 if bits64 else 28),0x400000)
        struct.pack_into('<IIII',raw,opt+size+8,512,0x1000,512,512);directory=opt+(112 if bits64 else 96)
        if normal:
            struct.pack_into('<II',raw,directory+8,0x1000,40);struct.pack_into('<IIIII',raw,512,0,0,0,0x1040,0)
            raw[576:576+len(normal)+1]=normal.encode()+b'\0'
        if delay:
            struct.pack_into('<II',raw,directory+13*8,0x1080,64);struct.pack_into('<IIIIIIII',raw,640,1,0x10c0,0,0,0,0,0,0)
            raw[704:704+len(delay)+1]=delay.encode()+b'\0'
        return bytes(raw)
    @staticmethod
    def inputs(root, raw):
        binary=root/'bin';binary.mkdir();(binary/'app.exe').write_bytes(raw)
        return binary,dict(files={'app.exe':dict(bytes=len(raw),sha256=P.digest(raw))})
    def test_normal_and_delay_imports_remain_distinct(self):
        imports=D.pe_imports(self.pe('mfc140u.dll','steam_api.dll'))['imports']
        self.assertEqual(imports,[dict(kind='normal',name='mfc140u.dll'),dict(kind='delay',name='steam_api.dll')])
        with self.assertRaises(ValueError):D.pe_imports(self.pe('../escape.dll'))
        with self.assertRaises(ValueError):D.pe_imports(b'not a PE')
    def test_missing_provider_is_a_bounded_fact_and_api_set_is_not_a_file(self):
        import time
        with tempfile.TemporaryDirectory() as d:
            root=Path(d);binary,manifest=self.inputs(root,self.pe('mfc140u.dll','api-ms-win-crt-runtime-l1-1-0.dll'))
            result=D.collect(binary,manifest,root/'windows',time.monotonic()+5)
            self.assertEqual(len(result['unresolved_normal_imports']),1)
            self.assertEqual(result['unresolved_normal_imports'][0]['name'],'mfc140u.dll')
            self.assertEqual(result['provider_facts'][1]['classification'],'api_set_contract')
    def test_provider_architecture_and_toolchain_tamper_fail_closed(self):
        import time
        with tempfile.TemporaryDirectory() as d:
            root=Path(d);binary,manifest=self.inputs(root,self.pe('mfc140u.dll'))
            system=root/'windows/SysWOW64';system.mkdir(parents=True);provider=system/'mfc140u.dll';provider.write_bytes(self.pe())
            result=D.collect(binary,manifest,root/'windows',time.monotonic()+5);self.assertFalse(result['unresolved_normal_imports'])
            provider.write_bytes(self.pe(machine=0x8664));self.assertEqual(len(D.collect(binary,manifest,root/'windows',time.monotonic()+5)['unresolved_normal_imports']),1)
            (binary/'app.exe').write_bytes(b'tampered')
            with self.assertRaisesRegex(ValueError,'hash drift'):D.collect(binary,manifest,root/'windows',time.monotonic()+5)
    def test_source_repository_event_and_attempt_are_bound_before_acquisition(self):
        env=dict(RUNNER_ENVIRONMENT='github-hosted',RUNNER_OS='Windows',GITHUB_REPOSITORY='Civ13/Civ13',GITHUB_EVENT_NAME='workflow_dispatch',GITHUB_SHA='a'*40,GITHUB_WORKFLOW_SHA='a'*40,GITHUB_RUN_ATTEMPT='1')
        D.admit_source('a'*40,env,'nt')
        for key,value in [('GITHUB_SHA','b'*40),('GITHUB_WORKFLOW_SHA','b'*40),('GITHUB_RUN_ATTEMPT','2'),('GITHUB_REPOSITORY','other/repo'),('GITHUB_EVENT_NAME','push')]:
            with self.subTest(key=key),self.assertRaises(ValueError):D.admit_source('a'*40,dict(env,**{key:value}),'nt')

    def test_official_https_redirects_never_allow_observed_http_endpoint(self):
        D.https_url('https://www.byond.com/download/build/516/516.1689_byond.exe')
        for url in ('http://104.21.51.125:80/','http://www.byond.com/','https://www.byond.com:80/','https://byond.com.evil/','https://user:secret@www.byond.com/'):
            with self.subTest(url=url),self.assertRaises(ValueError):D.https_url(url)
        with self.assertRaises(ValueError):D.OfficialRedirect().redirect_request(None,None,302,'',{},'http://104.21.51.125:80/')
    def test_nonhosted_audit_refuses_acquisition_and_emits_failure(self):
        with tempfile.TemporaryDirectory() as d,patch.dict(D.os.environ,{'RUNNER_ENVIRONMENT':'self-hosted'}),patch.object(D.A,'acquire') as acquire:
            root=Path(d);self.assertFalse(D.audit('a'*40,root/'data',root/'out'));acquire.assert_not_called()
            receipt=json.loads((root/'out/audit.json').read_text());self.assertFalse(receipt['native_executed']);self.assertFalse(receipt['native_ready']);self.assertEqual(receipt['status'],'failed')
    def test_deadline_paths_and_output_bounds(self):
        import time
        with tempfile.TemporaryDirectory() as d:
            root=Path(d)
            with self.assertRaisesRegex(ValueError,'deadline'):D.Reader(time.monotonic()-1).read(root/'x')
            reader=D.Reader(time.monotonic()+5);reader.paths={str(i) for i in range(128)}
            with self.assertRaisesRegex(ValueError,'path bound'):reader.read(root/'x')
            with self.assertRaisesRegex(ValueError,'evidence bound'):D.write_report(root,dict(oversize='x'*D.EVIDENCE_CAP))
    def test_oversize_report_retains_small_explicit_failure(self):
        with tempfile.TemporaryDirectory() as d:
            report=D.retain_report(Path(d),dict(source='a'*40,status='completed_file_facts',oversize='x'*D.EVIDENCE_CAP))
            self.assertEqual(report['status'],'failed');self.assertFalse(report['native_executed'])
            saved=Path(d)/'audit.json';self.assertLess(saved.stat().st_size,4096)
            self.assertEqual(json.loads(saved.read_text()),report)

    def test_audit_mode_has_no_native_fixture_entry_or_permission_expansion(self):
        workflow=(ROOT/'.github/workflows/tree-refresh-native.yml').read_text();job=workflow.split('  dependency-audit:\n',1)[1]
        self.assertIn("(inputs.mode == 'prepare' || inputs.mode == 'execute')",workflow.split('  dependency-audit:\n',1)[0])
        self.assertIn('timeout-minutes: 5',job);self.assertIn('dependency_audit.py',job);self.assertNotIn('runner.py',job);self.assertNotIn('prepare.py',job)
        self.assertIn('contents: read',workflow);self.assertNotIn('contents: write',workflow)
        import ast
        tree=ast.parse((HERE/'dependency_audit.py').read_text());calls=[n.func.attr for n in ast.walk(tree) if isinstance(n,ast.Call) and isinstance(n.func,ast.Attribute)]
        for forbidden in ('Popen','LoadLibrary','WinDLL','startfile','system'):self.assertNotIn(forbidden,calls)

class ClientPrerequisiteContracts(unittest.TestCase):
    def test_installer_inventory_requires_matching_client_members(self):
        manifest = {'version': '516.1689', 'installer_bytes': 100, 'installer_sha256': 'a'*64,
                    'files': {'dreamseeker.exe': {'bytes': 12, 'sha256': 'b'*64}}}
        contract = deepcopy(manifest)
        C.validate_inventory(manifest, contract)
        manifest['files']['dreamseeker.exe']['sha256'] = 'c'*64
        with self.assertRaisesRegex(ValueError, 'client member'):
            C.validate_inventory(manifest, contract)
        manifest['version'] = '516.1688'
        with self.assertRaisesRegex(ValueError, 'installer identity'):
            C.validate_inventory(manifest, contract)

    def test_only_fixed_candidate_urls_can_be_selected(self):
        url, redirects = C.archive_source('community')
        self.assertEqual(url, 'https://byond-builds.dm-lang.org/516/516.1689_byond.zip')
        self.assertIsNone(redirects.redirect_request(None, None, 302, '', {}, 'https://elsewhere/'))
        with self.assertRaises(ValueError):
            C.archive_source('https://elsewhere/')

    def test_reject_bad_outer_bytes_before_zip_processing(self):
        with patch.object(C.zipfile, 'ZipFile', side_effect=AssertionError('opened')):
            with self.assertRaisesRegex(ValueError, 'official observation'):
                C.archive_digest(b'wrong build')

    def test_check_member_against_independent_contract(self):
        buffer = C.io.BytesIO()
        with C.zipfile.ZipFile(buffer, 'w') as archive:
            archive.writestr('byond/bin/test.exe', b'control')
        data = buffer.getvalue()
        member = {'bytes': 7, 'sha256': C.hashlib.sha256(b'control').hexdigest()}
        with patch.object(C, 'ARCHIVE_BYTES', len(data)), patch.object(
                C, 'ARCHIVE_SHA256', C.hashlib.sha256(data).hexdigest()):
            self.assertEqual(C.archive_digest(data), C.ARCHIVE_SHA256)
            C.check_members(data, {'test.exe': member})
            member['sha256'] = '0' * 64
            with self.assertRaisesRegex(ValueError, 'SHA-256 for test.exe'):
                C.check_members(data, {'test.exe': member})

    def test_provider_rejects_wrong_architecture_and_hash(self):
        with tempfile.TemporaryDirectory() as tmp:
            file = Path(tmp) / 'provider.dll'
            self.assertEqual(C.provider(file), 'absent')
            file.write_bytes(b'sample')
            with patch.object(C, 'pe_machine', return_value=0x8664):
                self.assertEqual(C.provider(file), 'wrong architecture')
            with patch.object(C, 'pe_machine', return_value=0x14c):
                self.assertTrue(C.provider(file, '0' * 64).startswith('unreviewed hash '))


if __name__=='__main__':unittest.main()
