"""Exact-event shallow preparation and failed-selection regression controls."""
import ast
from contextlib import contextmanager, redirect_stdout
import json
import io
import importlib.util
import os
from pathlib import Path
import re
import shutil
import subprocess
import tempfile
import sys
import time
import unittest
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[1]
spec = importlib.util.spec_from_file_location('checkout_refs', ROOT / 'scripts/ci_checkout_refs.py')
refs = importlib.util.module_from_spec(spec)
spec.loader.exec_module(refs)
spec = importlib.util.spec_from_file_location('checkout_baseline', ROOT / 'scripts/ci_baseline.py')
baseline = importlib.util.module_from_spec(spec)
spec.loader.exec_module(baseline)


@contextmanager
def branch_fixture(*, introduce_core=False):
    """Fresh Git objects/source snapshots; no dependency on repository history."""
    with tempfile.TemporaryDirectory(prefix='ci-new-branch-') as directory:
        folder = Path(directory)
        origin, clone = folder / 'origin', folder / 'clone'
        origin.mkdir()
        def run(*args, cwd=origin):
            return subprocess.check_output(['git', *args], cwd=cwd, stderr=subprocess.PIPE,
                                           text=True, timeout=30).strip()
        run('init', '-q')
        run('config', 'user.name', 'CI fixture')
        run('config', 'user.email', 'fixture@example.invalid')
        los_path = ROOT / 'tests/los_context/test_offline.py'
        spec = importlib.util.spec_from_file_location('new_branch_los', los_path)
        los = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(los)
        current = {name: (ROOT/name).read_text(encoding='utf-8') for name in los.ADDITIONS}
        initial = dict(current)
        if introduce_core:
            initial = {name: text.replace(los.ADDITIONS[name], '', 1) for name, text in current.items()}
            initial['code/game/mob/mob.dm'] = initial['code/game/mob/mob.dm'].replace(los.TURN_GUARD, los.TURN_OFF, 1)
        def write(rows):
            for name, text in rows.items():
                target = origin/name; target.parent.mkdir(parents=True, exist_ok=True)
                target.write_text(text, encoding='utf-8', newline='\n')
        write(initial)
        for name in ('ci_checkout_refs.py','ci_baseline.py','select-ci.py','ci_skill_prose.py','byond_toolchain.py'):
            target=origin/'scripts'/name; target.parent.mkdir(exist_ok=True)
            shutil.copyfile(ROOT/'scripts'/name,target)
        target=origin/'tools/byond/version.json'; target.parent.mkdir(parents=True)
        shutil.copyfile(ROOT/'tools/byond/version.json',target)
        run('add', '.'); run('commit', '-qm', 'baseline')
        base = run('rev-parse', 'HEAD')
        if introduce_core:
            changed = dict(current)
            changed['code/modules/client/client_procs.dm'] = changed['code/modules/client/client_procs.dm'].replace(
                '\thuman_subtile_release_visuals()\n', '\thuman_subtile_release_visuals()\n\tunexpected_fixture_change()\n', 1)
            write(changed)
        (origin/'early.txt').write_text('first push commit')
        run('add', '.'); run('commit', '-qm', 'early change')
        first = run('rev-parse', 'HEAD')
        (origin/'late.txt').write_text('second push commit')
        run('add', '.'); run('commit', '-qm', 'late change')
        head = run('rev-parse', 'HEAD')
        run('clone', '-q', '--depth=1', origin.as_uri(), str(clone))
        def payload(ids):
            return dict(before='0'*40,after=head,created=True,deleted=False,ref='refs/heads/new',
                        commits=[dict(id=x,message='data') for x in ids],size=len(ids),head_commit=dict(id=head))
        yield dict(folder=folder,origin=origin,clone=clone,run=run,base=base,first=first,
                   head=head,payload=payload,los=los)


class NewBranchComparisonTests(unittest.TestCase):
    def test_shallow_multi_commit_range_and_conservative_selection(self):
        with branch_fixture() as f:
            payload=f['payload']([f['head'],f['first']])  # Order is not ancestry evidence.
            proof=refs.new_branch_comparison(f['head'],payload,fetch=True,cwd=f['clone'])
            self.assertEqual(proof['base'],f['base']);self.assertEqual(proof['kind'],'new-branch-push-range')
            self.assertEqual(f['run']('rev-parse','HEAD',cwd=f['clone']),f['head'])
            with patch.object(baseline,'ROOT',f['clone']):
                plan=baseline.selection_receipt('0'*40,f['head'],True,False,[],'unavailable diff','push',payload=payload)
                self.assertIsNone(plan['base']);self.assertEqual(plan['requested_base'],'0'*40)
                self.assertEqual(plan['comparison']['status'],'unavailable')
                self.assertTrue(all(x['selected'] for x in plan['baseline']['suites'].values()))
                self.assertEqual(plan['source_comparison'],proof)
                env=baseline.suite_environment('los_context',plan)
            with patch.dict(os.environ,env),patch.object(f['los'],'ROOT',f['clone']):
                f['los'].SourceBoundaries().test_disabled_projection_against_event_base()

    def test_ref_only_creation_uses_real_parent_and_strict_comparator(self):
        with branch_fixture() as f:
            payload=f['payload']([])
            proof=refs.new_branch_comparison(f['head'],payload,fetch=True,cwd=f['clone'])
            self.assertEqual(proof['base'],f['first']);self.assertEqual(proof['kind'],'new-branch-tip-parent')
            with patch.dict(os.environ,{'LOS_EVENT_BASE':proof['base'],'LOS_EVENT_HEAD':f['head']}),patch.object(f['los'],'ROOT',f['clone']):
                f['los'].SourceBoundaries().test_disabled_projection_against_event_base()

    def test_early_disabled_path_change_is_not_hidden_by_head_parent(self):
        with branch_fixture(introduce_core=True) as f:
            proof=refs.new_branch_comparison(f['head'],f['payload']([f['first'],f['head']]),fetch=True,cwd=f['clone'])
            read=lambda commit:{name:f['run']('show',commit+':'+name,cwd=f['clone'])+'\n' for name in f['los'].ADDITIONS}
            current=read(f['head'])
            self.assertEqual(proof['base'],f['base'])
            with self.assertRaisesRegex(AssertionError,'differs from event base'):
                f['los'].verify_adapters(read(proof['base']),current)
            self.assertTrue(f['los'].verify_adapters(read(f['first']),current))

    def test_normal_push_uses_original_before_without_metadata_fallback(self):
        with branch_fixture() as f:
            old=os.getcwd()
            try:
                os.chdir(f['clone'])
                with patch.object(refs,'new_branch_comparison',side_effect=AssertionError('fallback on normal push')):
                    self.assertIsNone(refs.prepare(f['head'],f['first'],'push',payload={}))
                    with self.assertRaises(RuntimeError):
                        refs.prepare(f['head'],'f'*40,'push',payload=f['payload']([]))
            finally:os.chdir(old)
            with patch.object(baseline,'ROOT',f['clone']):
                plan=baseline.selection_receipt(f['first'],f['head'],False,False,[],'normal','push')
                self.assertNotIn('source_comparison',plan)
                self.assertEqual(plan['base'],f['first'])
                self.assertEqual(plan['comparison']['paths'],['late.txt'])
                self.assertEqual(baseline.suite_environment('los_context',plan)['LOS_EVENT_BASE'],f['first'])

    def test_missing_history_and_failed_fetch_cannot_produce_a_baseline(self):
        with branch_fixture() as f:
            payload=f['payload']([f['first'],f['head']])
            with self.assertRaises(refs.MissingHistory):refs.new_branch_comparison(f['head'],payload,cwd=f['clone'])
            f['run']('remote','set-url','origin',(f['folder']/'absent-origin').as_uri(),cwd=f['clone'])
            with self.assertRaisesRegex(RuntimeError,'Git preparation failed'):
                refs.new_branch_comparison(f['head'],payload,fetch=True,cwd=f['clone'])
            self.assertEqual(f['run']('rev-parse','HEAD',cwd=f['clone']),f['head'])

    def test_invalid_metadata_never_fetches_or_invents_a_baseline(self):
        with branch_fixture() as f:
            good=f['payload']([f['first'],f['head']])
            cases=[]
            for key,value in [('created',False),('deleted',True),('after',f['first']),
                              ('before','f'*40),('ref','refs/tags/not-a-branch'),
                              ('commits',None),('size',3),('size',True),('distinct_size',3),
                              ('head_commit',dict(id=f['first']))]:
                changed=json.loads(json.dumps(good));changed[key]=value;cases.append(changed)
            for ids in ([f['head'],f['head']],['HEAD'],[f['first']],[f['head']]*2048):
                changed=f['payload'](ids);cases.append(changed)
            for payload in cases:
                with self.subTest(payload=payload.get('size')),patch.object(refs,'git',wraps=refs.git) as calls:
                    with self.assertRaises(ValueError):refs.new_branch_comparison(f['head'],payload,fetch=True,cwd=f['clone'])
                    self.assertFalse(any(c.args[0]=='fetch' for c in calls.call_args_list))

    def test_root_and_disconnected_history_remain_rejected(self):
        with branch_fixture() as f:
            f['run']('branch','root-only',f['base'])
            root_clone=f['folder']/'root-clone'
            f['run']('clone','-q','--depth=1','--branch','root-only',f['origin'].as_uri(),str(root_clone))
            payload=f['payload']([]);payload.update(after=f['base'],head_commit=dict(id=f['base']))
            with self.assertRaisesRegex(ValueError,'no real comparison parent'):
                refs.new_branch_comparison(f['base'],payload,fetch=True,cwd=root_clone)
            tree=f['run']('rev-parse',f['base']+'^{tree}')
            unrelated=f['run']('commit-tree',tree,'-m','unrelated root')
            f['run']('update-ref','refs/heads/unrelated',unrelated)
            f['run']('fetch','-q','--depth=1','origin','unrelated',cwd=f['clone'])
            with self.assertRaisesRegex(ValueError,'disconnected'):
                refs.new_branch_comparison(f['head'],f['payload']([f['head'],f['first'],unrelated]),fetch=True,cwd=f['clone'])

    def test_merge_uses_real_first_parent_boundary_with_side_commits(self):
        with branch_fixture() as f:
            f['run']('checkout','-qb','merge-fixture',f['base'])
            f['run']('merge','--no-ff','-qm','merge introduced side',f['head'])
            merged=f['run']('rev-parse','HEAD');clone=f['folder']/'merge-clone'
            f['run']('clone','-q','--depth=1',f['origin'].as_uri(),str(clone))
            payload=f['payload']([f['head'],merged,f['first']]);payload.update(after=merged,head_commit=dict(id=merged))
            proof=refs.new_branch_comparison(merged,payload,fetch=True,cwd=clone)
            self.assertEqual(proof['base'],f['base'])
            self.assertEqual(f['run']('rev-parse','HEAD',cwd=clone),merged)

    def test_merged_new_branch_uses_proven_full_frontier_and_retains_early_change_control(self):
        for introduce_core in (False,True):
            with self.subTest(introduce_core=introduce_core),branch_fixture(introduce_core=introduce_core) as f:
                f['run']('checkout','-qb','advanced-main',f['base'])
                (f['origin']/'main-only.txt').write_text('outside pushed range')
                f['run']('add','.');f['run']('commit','-qm','outside main commit')
                main=f['run']('rev-parse','HEAD')
                f['run']('merge','--no-ff','-qm','merge side',f['head'])
                merged=f['run']('rev-parse','HEAD');clone=f['folder']/'merged-clone'
                f['run']('clone','-q','--depth=1',f['origin'].as_uri(),str(clone))
                payload=f['payload']([f['first'],f['head'],merged]);payload.update(after=merged,head_commit=dict(id=merged))
                proof=refs.new_branch_comparison(merged,payload,fetch=True,cwd=clone)
                self.assertEqual(proof['base'],f['base'])
                self.assertEqual(proof['kind'],'new-branch-merge-frontier')
                self.assertEqual(proof['frontier'],sorted([f['base'],main]))
                self.assertEqual(f['run']('rev-parse','HEAD',cwd=clone),merged)
                read=lambda commit:{name:f['run']('show',commit+':'+name,cwd=clone)+'\n' for name in f['los'].ADDITIONS}
                if introduce_core:
                    with self.assertRaisesRegex(AssertionError,'differs from event base'):
                        f['los'].verify_adapters(read(proof['base']),read(merged))
                else:self.assertTrue(f['los'].verify_adapters(read(proof['base']),read(merged)))
                with patch.object(baseline,'ROOT',clone):
                    plan=baseline.selection_receipt('0'*40,merged,True,False,[],'merge frontier','push',payload=payload)
                    baseline.validate_source_comparison(plan)
                    plan['source_comparison']['frontier']=[main]
                    with self.assertRaisesRegex(ValueError,'immutable ancestry'):baseline.validate_source_comparison(plan)
                with patch.object(refs,'MAX_MERGE_FRONTIER',1),self.assertRaisesRegex(ValueError,'frontier exceeds bound'):
                    refs.new_branch_comparison(merged,payload,cwd=clone)

    def test_reused_branch_deepens_until_the_old_common_ancestor_is_proven(self):
        # A deleted branch name pushed again after taking in master: only the merge is new,
        # and its two sides meet well below the pushed chain.
        with branch_fixture() as f:
            f['run']('checkout','-qb','advanced-main',f['base'])
            for number in range(6):f['run']('commit','-q','--allow-empty','-m','main %d'%number)
            main=f['run']('rev-parse','HEAD')
            f['run']('merge','--no-ff','-qm','take in the old branch',f['head'])
            merged=f['run']('rev-parse','HEAD');clone=f['folder']/'reused-clone'
            f['run']('clone','-q','--depth=1',f['origin'].as_uri(),str(clone))
            payload=f['payload']([merged]);payload.update(after=merged,head_commit=dict(id=merged))
            with patch.object(refs,'INITIAL_ATLAS_DEPTH',3),patch.object(refs,'INTERMEDIATE_ATLAS_DEPTH',9),patch.object(refs,'git',wraps=refs.git) as calls:
                proof=refs.new_branch_comparison(merged,payload,fetch=True,cwd=clone)
            self.assertEqual(proof['base'],f['base'])
            self.assertEqual(proof['frontier'],sorted([f['head'],main]))
            depths=[a for c in calls.call_args_list if c.args[0]=='fetch' for a in c.args if a.startswith('--depth')]
            self.assertEqual(depths,['--depth=2','--depth=3','--depth=9'])
            self.assertEqual(f['run']('rev-parse','HEAD',cwd=clone),merged)

    def test_criss_cross_common_ancestor_ambiguity_still_requires_explicit_base(self):
        with branch_fixture() as f:
            tree=f['run']('rev-parse',f['base']+'^{tree}')
            a=f['run']('commit-tree',tree,'-p',f['base'],'-m','left')
            b=f['run']('commit-tree',tree,'-p',f['base'],'-m','right')
            left=f['run']('commit-tree',tree,'-p',a,'-p',b,'-m','left merge')
            right=f['run']('commit-tree',tree,'-p',b,'-p',a,'-m','right merge')
            merged=f['run']('commit-tree',tree,'-p',left,'-p',right,'-m','new branch merge')
            f['run']('checkout','-q','--detach',merged)
            payload=f['payload']([merged]);payload.update(after=merged,head_commit=dict(id=merged))
            self.assertEqual(len(f['run']('merge-base','--all','--octopus',left,right).splitlines()),2)
            with self.assertRaisesRegex(ValueError,'Ambiguous.*comparison_base'):
                refs.new_branch_comparison(merged,payload,cwd=f['origin'])

    def test_unavailable_frontier_history_stops_at_the_depth_bound_and_never_invents_a_base(self):
        with branch_fixture() as f:
            f['run']('checkout','-qb','advanced-main',f['base'])
            (f['origin']/'main-only.txt').write_text('main outside push')
            f['run']('add','.');f['run']('commit','-qm','outside main')
            f['run']('merge','--no-ff','-qm','merge side',f['head'])
            merged=f['run']('rev-parse','HEAD');clone=f['folder']/'history-clone'
            f['run']('clone','-q','--depth=1',f['origin'].as_uri(),str(clone))
            payload=f['payload']([merged]);payload.update(after=merged,head_commit=dict(id=merged))
            # The history needed is deeper than every bounded step: refuse, never guess.
            bounds=[patch.object(refs,name,value) for name,value in (('INITIAL_ATLAS_DEPTH',1),('INTERMEDIATE_ATLAS_DEPTH',2),('MAX_ATLAS_COMMITS',1))]
            for bound in bounds:bound.start();self.addCleanup(bound.stop)
            with patch.object(refs,'git',wraps=refs.git) as calls,self.assertRaisesRegex(refs.MissingHistory,'ancestry unavailable'):
                refs.new_branch_comparison(merged,payload,fetch=True,cwd=clone)
            fetches=[call for call in calls.call_args_list if call.args[0]=='fetch']
            self.assertEqual(len(fetches),1);self.assertIn('--depth=2',fetches[0].args)
            self.assertEqual(f['run']('rev-parse','HEAD',cwd=clone),merged)

    def test_job_receipts_retain_and_bind_the_immutable_source_baseline(self):
        with branch_fixture() as f:
            payload=f['payload']([])
            refs.new_branch_comparison(f['head'],payload,fetch=True,cwd=f['clone'])
            spec=importlib.util.spec_from_file_location('comparison_selector',ROOT/'scripts/select-ci.py')
            selector=importlib.util.module_from_spec(spec);spec.loader.exec_module(selector)
            with patch.object(baseline,'ROOT',f['clone']), patch.dict(os.environ,{'GITHUB_RUN_ID':'77','GITHUB_RUN_ATTEMPT':'1'}):
                plan=baseline.selection_receipt('0'*40,f['head'],False,False,[],'receipt component test','push',
                                                selector.eligibility('push',payload,True),payload)
                real_run=subprocess.run
                def unit_dispatch(command,*args,**kwargs):
                    # Test only receipt plumbing here. The actual strict
                    # comparator and CLI run in other cases above/below.
                    if command[0]==sys.executable and 'unit' in command:
                        counts=Path(command[command.index('--output')+1])
                        counts.write_text(json.dumps(dict(status='passed',tests=1,errors=0,failures=0,skipped=0)))
                        return subprocess.CompletedProcess(command,0)
                    return real_run(command,*args,**kwargs)
                output=f['folder']/'baseline'
                with patch.object(baseline.subprocess,'run',side_effect=unit_dispatch), redirect_stdout(io.StringIO()):
                    self.assertEqual(baseline.execute(plan,output),0)
                compile_path=f['folder']/'compile/compile.json'
                self.assertEqual(baseline.compile_receipt(plan,'skipped',compile_path),0)
                tested=json.loads((output/'baseline.json').read_text())
                compiled=json.loads(compile_path.read_text())
                self.assertEqual(tested['source_comparison'],plan['source_comparison'])
                self.assertEqual(compiled['source_comparison'],plan['source_comparison'])
                jobs={name:dict(result='success') for name in ('changes','baseline','evidence-checker','build')}
                jobs['extraction-instances']=dict(result='skipped')
                self.assertEqual(baseline.aggregate(plan,tested,compiled,jobs,False),[])
                tested['source_comparison']['base']=f['head']
                self.assertIn('baseline offline source comparison mismatch',baseline.aggregate(plan,tested,compiled,jobs,False))
                tested['source_comparison']=json.loads(json.dumps(plan['source_comparison']))
                compiled.pop('source_comparison')
                self.assertIn('compile offline source comparison mismatch',baseline.aggregate(plan,tested,compiled,jobs,False))

    def test_zero_base_receipt_event_is_bound_before_optional_proof_validation(self):
        with branch_fixture() as f:
            payload=f['payload']([])
            refs.new_branch_comparison(f['head'],payload,fetch=True,cwd=f['clone'])
            event=f['folder']/'event.json';event.write_text(json.dumps(payload))
            env=dict(GITHUB_EVENT_NAME='push',GITHUB_EVENT_PATH=str(event),GITHUB_RUN_ID='77',GITHUB_RUN_ATTEMPT='1')
            spec=importlib.util.spec_from_file_location('event_bound_selector',ROOT/'scripts/select-ci.py')
            selector=importlib.util.module_from_spec(spec);spec.loader.exec_module(selector)
            with patch.object(baseline,'ROOT',f['clone']),patch.dict(os.environ,env):
                plan=baseline.selection_receipt('0'*40,f['head'],False,False,[],'event identity fixture','push',
                                                selector.eligibility('push',payload,False),payload)
                path=f['folder']/'selection.json';baseline.write_json(path,plan)
                self.assertEqual(baseline.load_selection(path,f['head'],'0'*40),plan)
                for label in ('workflow_dispatch','pull_request','',None):
                    for remove_proof in (False,True):
                        bad=json.loads(json.dumps(plan));bad['event']=label
                        if remove_proof:bad.pop('source_comparison')
                        baseline.write_json(path,bad)
                        with self.subTest(event=label,remove_proof=remove_proof),self.assertRaisesRegex(ValueError,'event mismatch'):
                            baseline.load_selection(path,f['head'],'0'*40)
                baseline.write_json(path,plan)
                for actual in ('workflow_dispatch','pull_request',''):
                    with patch.dict(os.environ,{'GITHUB_EVENT_NAME':actual}),self.subTest(actual=actual),self.assertRaisesRegex(ValueError,'event mismatch'):
                        baseline.load_selection(path,f['head'],'0'*40)
                with patch.dict(os.environ):
                    os.environ.pop('GITHUB_EVENT_NAME',None)
                    with self.assertRaisesRegex(ValueError,'event mismatch'):
                        baseline.load_selection(path,f['head'],'0'*40)

    def test_real_cli_records_baseline_without_changing_selection_or_native_admission(self):
        with branch_fixture() as f:
            event=f['folder']/'event.json';event.write_text(json.dumps(f['payload']([])))
            env=dict(os.environ,GITHUB_EVENT_NAME='push',GITHUB_EVENT_PATH=str(event),GITHUB_RUN_ID='77',GITHUB_RUN_ATTEMPT='1',PYTHONDONTWRITEBYTECODE='1')
            commands=[
                [sys.executable,'-B','scripts/ci_checkout_refs.py','--head',f['head'],'--base','0'*40,'--event','push'],
                [sys.executable,'-B','scripts/select-ci.py','--head',f['head'],'--base','0'*40,'--event','push',
                 '--build-prefix','true','--output',str(f['folder']/'outputs'),'--receipt',str(f['folder']/'selection.json')]]
            for command in commands:
                result=subprocess.run(command,cwd=f['clone'],env=env,capture_output=True,text=True,timeout=30)
                self.assertEqual(result.returncode,0,result.stdout+result.stderr)
            plan=json.loads((f['folder']/'selection.json').read_text())
            self.assertIsNone(plan['base']);self.assertEqual(plan['source_comparison']['base'],f['first'])
            self.assertTrue(plan['compile']['selected'])
            self.assertTrue(all(x['selected'] for x in plan['baseline']['suites'].values()))
            self.assertFalse(plan['eligibility']['native']['eligible']);self.assertFalse(plan['eligibility']['gating']['eligible'])
            self.assertEqual(plan['new_tests'],[])
            with patch.object(baseline,'ROOT',f['clone']),patch.dict(os.environ,env):
                loaded=baseline.load_selection(f['folder']/'selection.json',f['head'],'0'*40)
                self.assertEqual(loaded['source_comparison'],plan['source_comparison'])
                for key,value in [('base',f['head']),('base','0'*40),('base','f'*40),
                                  ('kind','invented'),('head',f['first'])]:
                    bad=json.loads(json.dumps(plan));bad['source_comparison'][key]=value
                    baseline.write_json(f['folder']/'bad.json',bad)
                    with self.subTest(key=key),self.assertRaises(ValueError):
                        baseline.load_selection(f['folder']/'bad.json',f['head'],'0'*40)
                bad=dict(plan);bad.pop('source_comparison');baseline.write_json(f['folder']/'bad.json',bad)
                with self.assertRaisesRegex(ValueError,'Missing/invalid'):
                    baseline.load_selection(f['folder']/'bad.json',f['head'],'0'*40)
                changed=f['payload']([]);changed['ref']='refs/heads/different-event'
                event.write_text(json.dumps(changed))
                with self.assertRaisesRegex(ValueError,'event metadata'):
                    baseline.load_selection(f['folder']/'selection.json',f['head'],'0'*40)


class CheckoutRefsTests(unittest.TestCase):
    def test_unselected_evidence_never_hides_a_fixture(self):
        workflow = (ROOT / '.github/workflows/test.yml').read_text(encoding='utf-8')
        build = workflow.split('\n  build:\n', 1)[1].split('\n  ci-required:\n', 1)[0]
        evidence = workflow.split('\n  evidence-checker:\n', 1)[1].split('\n  extraction-instances:\n', 1)[0]
        def condition(block, name):
            step = block.split('      - name: ' + name + '\n', 1)[1].split('\n      - ', 1)[0]
            return next(line.strip() for line in step.splitlines() if line.startswith('        if: '))
        self.assertEqual(condition(evidence, 'Explain unselected evidence fixtures'),
                         condition(build, 'Check out simple compilation source'))
        self.assertEqual(condition(evidence, 'Check out selected evidence sources and history'),
                         condition(build, 'Check out history for selected or manual fixtures'))
        self.assertIn('this job did not execute native or source fixtures', evidence)
        self.assertIn("coverage: ${{ steps.no_evidence.outputs.coverage || 'selected_or_unknown' }}", evidence)
        self.assertIn("echo 'coverage=not_selected' >> \"$GITHUB_OUTPUT\"", evidence)

        def require_closed_guards(section):
            self.assertEqual(re.findall(r'^      - (?!name:)[^\n]*', section, re.M), [])
            steps = re.split(r'\n      - name: ', section)[1:]
            fixtures = [x for x in steps if not x.startswith(('Explain unselected evidence fixtures\n',
                                                               'Check out selected evidence sources and history\n'))]
            self.assertGreaterEqual(len(fixtures), 40)
            for step in fixtures:
                guards = [line.strip()[4:] for line in step.splitlines() if line.startswith('        if: ')]
                self.assertEqual(len(guards), 1, step.splitlines()[0])
                expression = guards[0]
                roof = "(github.event_name == 'pull_request' && github.event.action != 'edited' && needs.changes.outputs.game == 'true' && contains(github.event.pull_request.labels.*.name, format('roof-ci:{0}', github.event.pull_request.head.sha)))"
                expression = expression.replace(roof, 'False')
                expression = expression.replace("needs.changes.outputs.extensive == 'true'", 'False')
                expression = re.sub(r"contains\(fromJSON\(needs\.changes\.outputs\.new_tests \|\| '\[\]'\), '[a-zA-Z0-9_./-]+'\)", 'False', expression)
                expression = re.sub(r'inputs\.(?:save_latency_regressions|protected_sleep_regressions|persistence_integration_regressions) == true', 'False', expression)
                expression = expression.replace('||', ' or ')
                parsed = ast.parse(expression, mode='eval')
                for node in ast.walk(parsed):
                    self.assertIsInstance(node, (ast.Expression, ast.BoolOp, ast.Or, ast.Constant))
                    if isinstance(node, ast.Constant):
                        self.assertIs(node.value, False)
                self.assertFalse(eval(compile(parsed, '<unselected fixture>', 'eval'), {'__builtins__': {}}, {}))

        require_closed_guards(evidence)
        guard = "needs.changes.outputs.extensive == 'true' || contains(fromJSON(needs.changes.outputs.new_tests || '[]'), 'tests/aotd_map')"
        self.assertIn(guard, evidence)
        with self.assertRaises((AssertionError, SyntaxError)):
            require_closed_guards(evidence.replace(guard, guard + ' || true', 1))

    def test_build_checkout_conditions_partition_simple_and_fixture_events(self):
        workflow = (ROOT / '.github/workflows/test.yml').read_text(encoding='utf-8')
        build = workflow.split('\n  build:\n', 1)[1].split('\n  ci-required:\n', 1)[0]
        expressions = []
        for name in ('Check out simple compilation source', 'Check out history for selected or manual fixtures'):
            block = build.split('      - name: ' + name + '\n', 1)[1].split('\n      - ', 1)[0]
            expressions.append(next(line.strip()[4:] for line in block.splitlines() if line.startswith('        if: ')))
        self.assertIn('fetch-depth: 1', build)
        self.assertIn('fetch-depth: 0', build)
        self.assertIn('Prepare simple compilation comparison commit', build)
        receipt = build.split('      - name: Record compilation outcome and source receipts\n', 1)[1].split('\n      - ', 1)[0]
        self.assertIn("steps.simple_checkout.outcome == 'success' && steps.simple_prepare.outcome == 'success' || steps.history_checkout.outcome == 'success'", receipt)
        self.assertIn('Compilation receipt did not complete', receipt)
        upload = build.split('      - name: Retain compiler diagnostics and source receipts including failures\n', 1)[1].split('\n      - ', 1)[0]
        self.assertIn("steps.compile_receipt.outcome != 'skipped' && steps.compile_receipt.outcome != ''", upload)
        # roof: the PR carries the exact-head roof-ci:<sha> label. Other labels
        # (skip-ci, area tags) must not pay for a full-history checkout.
        roof_label = "contains(github.event.pull_request.labels.*.name, format('roof-ci:{0}', github.event.pull_request.head.sha))"
        for event, extensive, new_tests, roof, expected in (
                ('pull_request', 'false', '[]', False, 'shallow'),
                ('push', 'false', '[]', False, 'shallow'),
                ('pull_request', 'false', '[]', True, 'history'),
                ('pull_request', 'false', '["tests/fixture"]', False, 'history'),
                ('pull_request', 'true', '[]', False, 'history'),
                ('workflow_dispatch', 'false', '[]', False, 'history'),
                ('pull_request', 'false', '', False, 'history')):
            values = dict(event=event, extensive=extensive, new_tests=new_tests, roof=roof)
            outcomes = []
            for expression in expressions:
                for old, new in (('!' + roof_label, ' not roof'), (roof_label, 'roof'),
                                 ('github.event_name', 'event'),
                                 ('needs.changes.outputs.extensive', 'extensive'),
                                 ('needs.changes.outputs.new_tests', 'new_tests'),
                                 ('&&', ' and '), ('||', ' or ')):
                    expression = expression.replace(old, new)
                parsed = ast.parse(expression, mode='eval')
                for node in ast.walk(parsed):
                    self.assertIsInstance(node, (ast.Expression, ast.BoolOp, ast.And, ast.Or,
                                                 ast.UnaryOp, ast.Not,
                                                 ast.Compare, ast.Eq, ast.NotEq, ast.Name,
                                                 ast.Load, ast.Constant))
                    if isinstance(node, ast.Name):
                        self.assertIn(node.id, values)
                outcomes.append(bool(eval(compile(parsed, '<checkout admission>', 'eval'), {'__builtins__': {}}, values)))
            with self.subTest(values=values):
                self.assertEqual(outcomes, [expected == 'shallow', expected == 'history'])

    def test_shallow_build_never_runs_fixture_steps(self):
        workflow = (ROOT / '.github/workflows/test.yml').read_text(encoding='utf-8')
        build = workflow.split('\n  build:\n', 1)[1].split('\n  ci-required:\n', 1)[0]
        steps = re.split(r'\n      - ', build)[1:]
        # Only the compiler and its plumbing may run on the simple path.
        plumbing = {
            'Require successful change selection', 'Explain compilation skip',
            'Check out simple compilation source', 'Prepare simple compilation comparison commit',
            'Check out history for selected or manual fixtures', 'Read reviewed BYOND archive cache identity',
            'Restore exact BYOND archive only', 'Compile selected exact-head game',
            'Save verified BYOND archive after successful compilation',
            'Record compilation outcome and source receipts',
            'Retain compiler diagnostics and source receipts including failures',
            'Explain opt-in runtime coverage',
        }
        named = {}
        by_id = {}
        for step in steps:
            first = step.splitlines()[0]
            if first.startswith('uses: '):
                self.assertEqual(first, 'uses: actions/download-artifact@d3f86a106a0bac45b974a628896c90dbdf5c8093')
                continue
            self.assertTrue(first.startswith('name: '), first)
            name = first[6:]
            self.assertNotIn(name, named)
            named[name] = step
            ids = re.findall(r'^        id: ([\w-]+)$', step, re.M)
            self.assertLessEqual(len(ids), 1)
            if ids:
                self.assertNotIn(ids[0], by_id)
                by_id[ids[0]] = name
        self.assertTrue(plumbing <= named.keys())
        self.assertEqual(named['Explain opt-in runtime coverage'].count('\n        run: echo '), 1)
        self.assertEqual(len(named['Explain opt-in runtime coverage'].splitlines()), 3)
        self.assertGreaterEqual(len(named) - len(plumbing), 140)

        def fixture_cannot_run(name, checking):
            self.assertNotIn(name, plumbing, name)
            self.assertNotIn(name, checking, name)
            checking = checking | {name}
            step = named[name]
            guards = re.findall(r'^        if: (.*)$', step, re.M)
            self.assertEqual(len(guards), 1, name)
            expression = guards[0]
            # Compilation may succeed on the shallow path; treat it as true,
            # so it cannot by itself make a fixture guard pass this check.
            expression = expression.replace("steps.compile.outcome == 'success'", 'True')
            expression = expression.removeprefix('${{').removesuffix('}}').strip()
            for ref in set(re.findall(r'steps\.([\w-]+)\.', expression)):
                self.assertIn(ref, by_id, name)
                fixture_cannot_run(by_id[ref], checking)
            expression = re.sub(r"steps\.[\w-]+\.(?:outcome != 'skipped'|outputs\.started == 'true')", 'False', expression)
            expression = re.sub(r"contains\(fromJSON\(needs\.changes\.outputs\.new_tests \|\| '\[\]'\), '[a-zA-Z0-9_./-]+'\)", 'False', expression)
            expression = expression.replace("needs.changes.outputs.extensive == 'true'", 'False')
            expression = expression.replace('(inputs.world_save_regressions || inputs.save_latency_regressions) == true', 'False')
            expression = re.sub(r'inputs\.[\w_]+(?: == true)?', 'False', expression)
            expression = expression.replace("github.event_name == 'workflow_dispatch'", 'False')
            expression = expression.replace("github.event_name == 'pull_request'", 'True')
            expression = expression.replace("github.event.action != 'edited'", 'True')
            expression = expression.replace("needs.changes.outputs.game == 'true'", 'True')
            expression = expression.replace("needs.changes.result == 'success'", 'True')
            expression = expression.replace("contains(github.event.pull_request.labels.*.name, format('roof-ci:{0}', github.event.pull_request.head.sha))", 'False')
            expression = expression.replace('always()', 'True').replace('!cancelled()', 'True').replace('&&', ' and ').replace('||', ' or ')
            parsed = ast.parse(expression, mode='eval')
            for node in ast.walk(parsed):
                self.assertIsInstance(node, (ast.Expression, ast.BoolOp, ast.And, ast.Or, ast.Constant), f'{name}: {expression}')
                if isinstance(node, ast.Constant):
                    self.assertIsInstance(node.value, bool)
            self.assertFalse(eval(compile(parsed, '<shallow build fixture>', 'eval'), {'__builtins__': {}}, {}), name)

        # The sweep needs no history. The serial fallback still runs after
        # compilation; ordinary public upstream runs use a dedicated job.
        always_on = 'Verify every saveable type constructs the way a load does'
        self.assertEqual(re.findall(r'^        if: (.*)$', named[always_on], re.M),
                         ["needs.changes.outputs.game == 'true' && steps.compile.outcome == 'success' && (toJSON(github.event.repository.private) != 'false' || github.event_name == 'workflow_dispatch')"])
        self.assertIn('tests/load_construction/run.py --byond-bin', named[always_on])
        self.assertNotIn('--negative-control', named[always_on])
        for name in named.keys() - plumbing - {always_on}:
            fixture_cannot_run(name, set())
        name = 'Compile Art of the Deal with current game declarations'
        original = named[name]
        named[name] = original.replace("needs.changes.outputs.extensive == 'true'", 'true', 1)
        with self.assertRaises((AssertionError, SyntaxError)):
            fixture_cannot_run(name, set())

    def test_constructor_sweep_has_one_route_and_required_non_skipped_result(self):
        import itertools
        workflow = (ROOT / '.github/workflows/test.yml').read_text(encoding='utf-8')
        job = workflow.split('\n  load-construction:\n', 1)[1]
        self.assertIn('needs: [changes, local-attestation]', job)
        self.assertIn('runs-on: ubuntu-latest', job)
        self.assertIn("ref: ${{ github.event.pull_request.head.sha || github.sha }}", job)
        self.assertIn('persist-credentials: false', job)
        self.assertIn('test "$(git rev-parse HEAD)" = "$CI_HEAD"', job)
        self.assertIn('travis_pre_byond.sh --setup-only', job)
        self.assertEqual(job.count('tests/load_construction/run.py --byond-bin'), 1)
        self.assertIn('Run the full save/load constructor sweep', job)
        self.assertNotIn('--range', job)
        self.assertNotIn('continue-on-error', job)
        aggregate = workflow.split('      - name: Require the selected parallel load construction sweep\n', 1)[1].split('      - name:', 1)[0]
        build_step = workflow.split('      - name: Verify every saveable type constructs the way a load does\n', 1)[1].split('      - name:', 1)[0]
        self.assertIn('${{ needs.load-construction.result }}', aggregate)
        self.assertIn('[ "$LOAD_CONSTRUCTION_RESULT" != success ]', aggregate)
        self.assertIn('exit 1', aggregate)
        guards = [re.search(r'(?m)^ +if: (.*)$', block)[1] for block in (job, aggregate, build_step)]
        for upstream, public, manual, game, waived, duplicate, selected in itertools.product((False, True), repeat=7):
            env = {
                "github.event.repository.full_name == 'Civ13/Civ13'": upstream,
                "github.event.repository.full_name != 'Civ13/Civ13'": not upstream,
                "toJSON(github.event.repository.private) == 'false'": public,
                "toJSON(github.event.repository.private) != 'false'": not public,
                "github.event_name != 'workflow_dispatch'": not manual,
                "github.event_name == 'workflow_dispatch'": manual,
                "needs.changes.outputs.game == 'true'": game,
                "needs.local-attestation.outputs.skip != 'true'": not waived,
                "needs.changes.outputs.skip_duplicate != 'true'": not duplicate,
                "needs.changes.result == 'success'": selected,
                "steps.compile.outcome == 'success'": selected and not duplicate and not waived,
                "always()": True,
                "!cancelled()": True,
            }
            def evaluate(expression):
                for fragment, truth in env.items():
                    expression = expression.replace(fragment, str(truth))
                expression = expression.replace('&&', ' and ').replace('||', ' or ')
                self.assertRegex(expression, r'^[() TrueFalsndor]+$')
                return eval(expression, {'__builtins__': {}}, {})
            parallel, required, serial = map(evaluate, guards)
            self.assertEqual(parallel, required)
            self.assertFalse(parallel and serial)
            self.assertEqual(parallel or serial, selected and not duplicate and not waived and game)
            # Forks shard like upstream; only privacy and manual runs pick the serial sweep.
            self.assertEqual(parallel, selected and not duplicate and not waived and game and public and not manual)

    def test_build_rejects_missing_and_invalid_suite_output(self):
        workflow = (ROOT / '.github/workflows/test.yml').read_text(encoding='utf-8')
        build = workflow.split('\n  build:\n', 1)[1].split('\n  ci-required:\n', 1)[0]
        block = build.split('      - name: Require successful change selection\n', 1)[1].split('\n      - ', 1)[0]
        script = '\n'.join(line[10:] for line in block.split('        run: |\n', 1)[1].splitlines())
        bash = r'C:\Program Files\Git\bin\bash.exe' if os.name == 'nt' else shutil.which('bash')
        self.assertTrue(bash and Path(bash).is_file(), 'Git Bash or bash is required')
        if os.name == 'nt':
            import sys
            script = script.replace('python3 -c ', "'" + Path(sys.executable).as_posix() + "' -c ")
        for value, expected in (('[]', 0), ('["tests/sawmill"]', 0), ('', 1), ('null', 1), ('[1]', 1), ('[""]', 1)):
            env = dict(os.environ, SELECTION_RESULT='success', GAME_SELECTION='true',
                       EXTENSIVE_SELECTION='false', GATING_SELECTION='1', NEW_TEST_SELECTION=value)
            result = subprocess.run([bash, '-e', '-c', script], env=env, capture_output=True, text=True, timeout=10)
            with self.subTest(value=value):
                self.assertEqual(result.returncode == 0, expected == 0)

    def test_real_depth_one_checkout_fetches_exact_base_and_preserves_head(self):
        with tempfile.TemporaryDirectory(prefix='ci-refs-') as directory:
            origin, clone = Path(directory) / 'origin', Path(directory) / 'clone'
            origin.mkdir()
            def run(*args, cwd=origin):
                return subprocess.check_output(['git', *args], cwd=cwd, stderr=subprocess.PIPE, text=True).strip()
            run('init', '-q')
            run('config', 'user.email', 'fixture@example.invalid')
            run('config', 'user.name', 'CI fixture')
            (origin / 'README.md').write_text('base', encoding='utf-8')
            run('add', '.')
            run('commit', '-qm', 'base')
            base = run('rev-parse', 'HEAD')
            (origin / 'README.md').write_text('head', encoding='utf-8')
            run('commit', '-qam', 'docs')
            head = run('rev-parse', 'HEAD')
            run('clone', '-q', '--depth=1', origin.as_uri(), str(clone))
            self.assertEqual(run('rev-parse', '--is-shallow-repository', cwd=clone), 'true')
            self.assertNotEqual(subprocess.run(['git', 'cat-file', '-e', base + '^{commit}'], cwd=clone).returncode, 0)
            previous = os.getcwd()
            try:
                os.chdir(clone)
                refs.prepare(head, base, 'pull_request')
                self.assertEqual(run('rev-parse', 'HEAD', cwd=clone), head)
                with patch.object(baseline, 'ROOT', clone):
                    plan = baseline.selection_receipt(base, head, False, False, [], 'docs', 'pull_request')
                self.assertEqual(plan['comparison']['status'], 'available')
                self.assertEqual(plan['comparison']['paths'], ['README.md'])
                refs.prepare(head, '0' * 40, 'push', payload=dict(before='0'*40, after=head, created=True, deleted=False, ref='refs/heads/new', commits=[], size=0, head_commit=dict(id=head)))
                with self.assertRaises(ValueError):
                    refs.prepare(head, '', 'pull_request')
                with self.assertRaises(ValueError):
                    refs.prepare('1' * 40, base, 'pull_request')
                with self.assertRaises(RuntimeError):
                    refs.prepare(head, '2' * 40, 'pull_request')
            finally:
                os.chdir(previous)

    def test_manual_baseline_and_aggregate_prepare_separate_exact_base_checkouts(self):
        workflow = (ROOT / '.github/workflows/test.yml').read_text(encoding='utf-8')
        comparison = "${{ github.event_name == 'workflow_dispatch' && inputs.comparison_base || github.event.pull_request.base.sha || github.event.before || '' }}"
        baseline_job = workflow.split('\n  baseline:\n', 1)[1].split('\n  evidence-checker:\n', 1)[0]
        aggregate_job = workflow.split('\n  ci-required:\n', 1)[1]
        for job in (baseline_job, aggregate_job):
            preparation = job.split('      - name: Prepare exact comparison commit\n', 1)[1].split('\n      - ', 1)[0]
            self.assertIn('          BASE_REF: ' + comparison + '\n', preparation)
            self.assertIn('          HEAD_REF: ${{ github.event.pull_request.head.sha || github.sha }}\n', preparation)
            self.assertIn('scripts/ci_checkout_refs.py --head "$HEAD_REF" --base "$BASE_REF" --event "$EVENT_NAME"', preparation)
            self.assertIn('          CI_BASE: ' + comparison + '\n', job)
        with tempfile.TemporaryDirectory(prefix='manual-ci-refs-') as directory:
            root = Path(directory); origin = root / 'origin'; origin.mkdir()
            def git(*args, cwd=origin):
                return subprocess.check_output(['git', *args], cwd=cwd, stderr=subprocess.PIPE, text=True).strip()
            git('init', '-q'); git('config', 'user.email', 'fixture@example.invalid'); git('config', 'user.name', 'CI fixture')
            (origin / 'README.md').write_text('base', encoding='utf-8')
            git('add', '.'); git('commit', '-qm', 'base'); base = git('rev-parse', 'HEAD')
            (origin / 'README.md').write_text('head', encoding='utf-8')
            git('commit', '-qam', 'head'); head = git('rev-parse', 'HEAD')
            previous = os.getcwd()
            try:
                for name in ('baseline', 'aggregate'):
                    clone = root / name
                    git('clone', '-q', '--depth=1', origin.as_uri(), str(clone))
                    self.assertNotEqual(subprocess.run(['git', 'cat-file', '-e', base + '^{commit}'], cwd=clone, capture_output=True).returncode, 0)
                    os.chdir(clone)
                    refs.prepare(head, base, 'workflow_dispatch')
                    self.assertEqual(git('rev-parse', 'HEAD', cwd=clone), head)
                    eligibility = {'action': None, 'metadata_valid': True,
                                   **{key: {'eligible': key != 'gating', 'reason': 'manual fixture'}
                                      for key in ('compile', 'native', 'gating')}}
                    with patch.object(baseline, 'ROOT', clone), patch.dict(os.environ, {'GITHUB_EVENT_NAME': 'workflow_dispatch', 'GITHUB_RUN_ID': '123', 'GITHUB_RUN_ATTEMPT': '2'}):
                        receipt = baseline.selection_receipt(base, head, False, False, [], 'manual', 'workflow_dispatch', eligibility)
                        import json
                        receipt_path = clone / 'selection.json'
                        receipt_path.write_text(json.dumps(receipt), encoding='utf-8')
                        self.assertEqual(baseline.load_selection(receipt_path, head, base, selection_attempt='2'), receipt)
                        with self.assertRaisesRegex(ValueError, 'Selection provenance mismatch'):
                            baseline.load_selection(receipt_path, head, head, selection_attempt='2')
                        with self.assertRaisesRegex(ValueError, 'run_attempt'):
                            baseline.load_selection(receipt_path, head, base, selection_attempt='1')
                    self.assertEqual(receipt['requested_base'], base)
                    self.assertEqual(receipt['head'], head)
                    self.assertEqual(receipt['comparison']['status'], 'available')
                    self.assertEqual(receipt['comparison']['paths'], ['README.md'])
            finally:
                os.chdir(previous)

    def test_fetch_timeout_fails_closed(self):
        with patch.object(refs, 'git', side_effect=subprocess.TimeoutExpired('git', 90)):
            with self.assertRaises(subprocess.TimeoutExpired):
                refs.prepare('1' * 40, '2' * 40, 'pull_request')

    def test_fetch_retries_transient_errors_then_succeeds(self):
        head, base = '1' * 40, '2' * 40
        ok_head = subprocess.CompletedProcess(['git'], 0, stdout=head + '\n', stderr='')
        ok_missing = subprocess.CompletedProcess(['git'], 1, stdout='', stderr='')
        ok_present = subprocess.CompletedProcess(['git'], 0, stdout='', stderr='')
        cases = (
            ('timeout', [subprocess.TimeoutExpired('git', 30), ok_present]),
            ('shallow_boundary', [refs.ShallowBoundaryChanged('Git preparation failed: shallow.lock'), ok_present]),
            ('transport_502', [RuntimeError('Git preparation failed: error: RPC failed; HTTP 502 returned error: 502'),
                               RuntimeError('Git preparation failed: fatal: early EOF'),
                               ok_present]),
        )
        for name, fetch_outcomes in cases:
            with self.subTest(case=name):
                outcomes = iter([ok_head, ok_missing, *fetch_outcomes, ok_present, ok_head])
                calls = []
                def fake_git(*args, **kwargs):
                    calls.append((args, kwargs))
                    item = next(outcomes)
                    if isinstance(item, BaseException):
                        raise item
                    return item
                with patch.object(refs, 'git', side_effect=fake_git), \
                     patch.object(refs.time, 'sleep') as sleep_mock:
                    refs.prepare(head, base, 'pull_request')
                fetches = [(args, kwargs) for args, kwargs in calls if args[0] == 'fetch']
                self.assertEqual(len(fetches), len(fetch_outcomes))
                for args, kwargs in fetches:
                    self.assertEqual(args, ('fetch', '--no-tags', '--no-recurse-submodules', '--depth=1', 'origin', base))
                    self.assertLessEqual(kwargs['timeout'], refs.FETCH_ATTEMPT_TIMEOUT_SECONDS)
                    self.assertGreater(kwargs['timeout'], 0)
                self.assertEqual([c.args[0] for c in sleep_mock.call_args_list],
                                 [refs.FETCH_RETRY_DELAY_SECONDS * i for i in range(1, len(fetch_outcomes))])

    def test_fetch_retries_exhausted_and_non_transient_errors_fail_closed(self):
        head, base = '1' * 40, '2' * 40
        ok_head = subprocess.CompletedProcess(['git'], 0, stdout=head + '\n', stderr='')
        ok_missing = subprocess.CompletedProcess(['git'], 1, stdout='', stderr='')
        # Exhausted timeouts raise TimeoutExpired after FETCH_ATTEMPTS attempts.
        timeout_outcomes = iter([ok_head, ok_missing, *(subprocess.TimeoutExpired('git', 30) for _ in range(refs.FETCH_ATTEMPTS))])
        calls = []
        def fake_timeout(*args, **kwargs):
            calls.append((args, kwargs))
            item = next(timeout_outcomes)
            if isinstance(item, BaseException):
                raise item
            return item
        with patch.object(refs, 'git', side_effect=fake_timeout), \
             patch.object(refs.time, 'sleep') as sleep_mock:
            with self.assertRaises(subprocess.TimeoutExpired):
                refs.prepare(head, base, 'pull_request')
        self.assertEqual(sum(args[0] == 'fetch' for args, _ in calls), refs.FETCH_ATTEMPTS)
        self.assertEqual(sleep_mock.call_count, refs.FETCH_ATTEMPTS - 1)
        # Non-transient fetch errors fail on the first attempt without sleeping or retrying.
        for label, message, pattern in (
            ('missing_ref', "Git preparation failed: fatal: couldn't find remote ref " + base, "couldn't find remote ref"),
            ('rpc_http_403', 'Git preparation failed: error: RPC failed; HTTP 403', 'HTTP 403'),
        ):
            with self.subTest(non_transient=label):
                fatal_outcomes = iter([ok_head, ok_missing, RuntimeError(message)])
                calls = []
                def fake_fatal(*args, **kwargs):
                    calls.append((args, kwargs))
                    item = next(fatal_outcomes)
                    if isinstance(item, BaseException):
                        raise item
                    return item
                with patch.object(refs, 'git', side_effect=fake_fatal), \
                     patch.object(refs.time, 'sleep') as sleep_mock:
                    with self.assertRaisesRegex(RuntimeError, pattern):
                        refs.prepare(head, base, 'pull_request')
                self.assertEqual(sum(args[0] == 'fetch' for args, _ in calls), 1)
                sleep_mock.assert_not_called()
        # Worst-case retry budget stays safely inside the 2-minute workflow step.
        worst_case = (refs.FETCH_ATTEMPTS * refs.FETCH_ATTEMPT_TIMEOUT_SECONDS
                      + sum(refs.FETCH_RETRY_DELAY_SECONDS * i for i in range(1, refs.FETCH_ATTEMPTS)))
        self.assertLessEqual(worst_case, refs.FETCH_TOTAL_BUDGET_SECONDS)
        self.assertLess(refs.FETCH_TOTAL_BUDGET_SECONDS, 120)

    def test_fetch_deadline_clamps_timeout_and_sleep_budget(self):
        base = '2' * 40
        # Remaining budget clamps attempt timeout, and retry sleep clamps to remaining budget.
        clock = {'now': 100.0}
        timeouts = []
        sleeps = []

        def fake_monotonic():
            return clock['now']

        def fake_sleep(seconds):
            sleeps.append(seconds)
            clock['now'] += seconds

        def fake_git(*args, **kwargs):
            timeouts.append(kwargs['timeout'])
            if len(timeouts) == 1:
                clock['now'] += 99.0  # 1.0s left; retry delay 2s must clamp to 1.0s
                raise RuntimeError('Git preparation failed: error: RPC failed; HTTP 502')
            return subprocess.CompletedProcess(['git'], 0, stdout='', stderr='')

        with patch.object(refs.time, 'monotonic', side_effect=fake_monotonic), \
             patch.object(refs.time, 'sleep', side_effect=fake_sleep), \
             patch.object(refs, 'git', side_effect=fake_git):
            # Advance clock inside sleep to leave 0.5s for attempt 2 instead of exhausting it.
            def fake_sleep_partial(seconds):
                sleeps.append(seconds)
                clock['now'] += seconds * 0.5
            with patch.object(refs.time, 'sleep', side_effect=fake_sleep_partial):
                refs._fetch_comparison_commit(base)
        self.assertEqual(timeouts, [refs.FETCH_ATTEMPT_TIMEOUT_SECONDS, 0.5])
        self.assertEqual(sleeps, [1.0])

        # Spending the entire budget during attempt 1 re-raises without sleeping.
        clock['now'] = 100.0
        timeouts.clear()
        sleeps.clear()
        def fake_git_spent(*args, **kwargs):
            timeouts.append(kwargs['timeout'])
            clock['now'] += refs.FETCH_TOTAL_BUDGET_SECONDS
            raise RuntimeError('Git preparation failed: error: RPC failed; HTTP 502')

        with patch.object(refs.time, 'monotonic', side_effect=fake_monotonic), \
             patch.object(refs.time, 'sleep', side_effect=fake_sleep), \
             patch.object(refs, 'git', side_effect=fake_git_spent):
            with self.assertRaisesRegex(RuntimeError, 'HTTP 502'):
                refs._fetch_comparison_commit(base)
        self.assertEqual(timeouts, [refs.FETCH_ATTEMPT_TIMEOUT_SECONDS])
        self.assertEqual(sleeps, [])

        # Zero remaining budget before an attempt raises TimeoutExpired without calling git.
        calls = []
        clock['now'] = 100.0
        with patch.object(refs.time, 'monotonic', side_effect=[100.0, 100.0 + refs.FETCH_TOTAL_BUDGET_SECONDS]), \
             patch.object(refs, 'git', side_effect=lambda *a, **kw: calls.append(a)):
            with self.assertRaises(subprocess.TimeoutExpired):
                refs._fetch_comparison_commit(base)
        self.assertEqual(calls, [])

    def test_timed_out_fetch_cleans_abandoned_shallow_lock_only(self):
        with tempfile.TemporaryDirectory(prefix='ci-shallow-lock-') as directory:
            repo = Path(directory)
            git_dir = repo / '.git'
            git_dir.mkdir()
            lock = git_dir / 'shallow.lock'
            real_popen = subprocess.Popen

            def spawn_creator(cmd, **kwargs):
                script = (
                    "import pathlib, time; "
                    f"pathlib.Path({str(lock)!r}).write_text('lock', encoding='utf-8'); "
                    "time.sleep(30)"
                )
                proc = real_popen([sys.executable, '-c', script], **kwargs)
                wait_until = time.monotonic() + 5.0
                while not lock.exists() and time.monotonic() < wait_until:
                    time.sleep(0.01)
                self.assertTrue(lock.exists(), 'child did not create shallow.lock before timeout')
                return proc

            with patch.object(refs.subprocess, 'Popen', side_effect=spawn_creator):
                with self.assertRaises(subprocess.TimeoutExpired):
                    refs.git('fetch', '--depth=1', 'origin', '2' * 40, cwd=repo, timeout=0.3, cleanup_on_timeout=True)
            self.assertFalse(lock.exists(), 'lock created by timed-out fetch should be removed after exit')

            # A lock that already existed before the timed-out fetch must never be removed.
            lock.write_text('existing-owner', encoding='utf-8')
            def spawn_sleeper(cmd, **kwargs):
                return real_popen([sys.executable, '-c', 'import time; time.sleep(30)'], **kwargs)

            with patch.object(refs.subprocess, 'Popen', side_effect=spawn_sleeper):
                with self.assertRaises(subprocess.TimeoutExpired):
                    refs.git('fetch', '--depth=1', 'origin', '2' * 40, cwd=repo, timeout=0.3, cleanup_on_timeout=True)
            self.assertTrue(lock.exists(), 'pre-existing lock must not be removed')
            self.assertEqual(lock.read_text(encoding='utf-8'), 'existing-owner')

    def test_failed_selection_step_writes_verdict_and_fails(self):
        workflow = (ROOT / '.github/workflows/test.yml').read_text(encoding='utf-8')
        block = workflow.split('      - name: Record failed selection verdict\n', 1)[1].split('\n      - ', 1)[0]
        script = '\n'.join(line[10:] for line in block.split('        run: |\n', 1)[1].splitlines())
        bash = r'C:\Program Files\Git\bin\bash.exe' if os.name == 'nt' else shutil.which('bash')
        self.assertTrue(bash and Path(bash).is_file(), 'Git Bash or bash is required')
        with tempfile.TemporaryDirectory(prefix='ci-selection-failed-') as directory:
            result = subprocess.run([bash, '-c', script], cwd=directory, capture_output=True, text=True, timeout=10)
            self.assertNotEqual(result.returncode, 0)
            import json
            verdict = json.loads((Path(directory) / '.ci/aggregate/selection-failed.json').read_text())
            self.assertEqual(verdict, {'status': 'failed', 'reason': 'selection job did not succeed'})

    def test_failed_baseline_step_writes_verdict_and_fails(self):
        workflow = (ROOT / '.github/workflows/test.yml').read_text(encoding='utf-8')
        block = workflow.split('      - name: Record failed baseline verdict\n', 1)[1].split('\n      - ', 1)[0]
        self.assertIn("if: always() && needs.changes.result == 'success' && needs.local-attestation.outputs.skip != 'true' && needs.baseline.result != 'success'", block)
        script = '\n'.join(line[10:] for line in block.split('        run: |\n', 1)[1].splitlines())
        bash = r'C:\Program Files\Git\bin\bash.exe' if os.name == 'nt' else shutil.which('bash')
        self.assertTrue(bash and Path(bash).is_file(), 'Git Bash or bash is required')
        with tempfile.TemporaryDirectory(prefix='ci-baseline-failed-') as directory:
            env = dict(os.environ, BASELINE_RESULT='cancelled')
            result = subprocess.run([bash, '-c', script], cwd=directory, env=env, capture_output=True, text=True, timeout=10)
            self.assertNotEqual(result.returncode, 0)
            import json
            verdict = json.loads((Path(directory) / '.ci/aggregate/baseline-failed.json').read_text())
            self.assertEqual(verdict, {'status': 'failed', 'reason': 'baseline job did not succeed', 'result': 'cancelled'})
            env['BASELINE_RESULT'] = 'unexpected"value'
            result = subprocess.run([bash, '-c', script], cwd=directory, env=env, capture_output=True, text=True, timeout=10)
            self.assertNotEqual(result.returncode, 0)
            verdict = json.loads((Path(directory) / '.ci/aggregate/baseline-failed.json').read_text())
            self.assertEqual(verdict['result'], 'unknown')

    def test_failed_build_step_writes_verdict_and_fails(self):
        workflow = (ROOT / '.github/workflows/test.yml').read_text(encoding='utf-8')
        block = workflow.split('      - name: Record failed build verdict\n', 1)[1].split('\n      - ', 1)[0]
        self.assertIn("if: always() && needs.changes.result == 'success' && needs.local-attestation.outputs.skip != 'true' && needs.baseline.result == 'success' && needs.build.result != 'success'", block)
        script = '\n'.join(line[10:] for line in block.split('        run: |\n', 1)[1].splitlines())
        bash = r'C:\Program Files\Git\bin\bash.exe' if os.name == 'nt' else shutil.which('bash')
        self.assertTrue(bash and Path(bash).is_file(), 'Git Bash or bash is required')
        with tempfile.TemporaryDirectory(prefix='ci-build-failed-') as directory:
            env = dict(os.environ, BUILD_RESULT='failure')
            result = subprocess.run([bash, '-c', script], cwd=directory, env=env, capture_output=True, text=True, timeout=10)
            self.assertNotEqual(result.returncode, 0)
            import json
            verdict = json.loads((Path(directory) / '.ci/aggregate/build-failed.json').read_text())
            self.assertEqual(verdict, {'status': 'failed', 'reason': 'build job did not succeed', 'result': 'failure'})
            env['BUILD_RESULT'] = 'unexpected"value'
            result = subprocess.run([bash, '-c', script], cwd=directory, env=env, capture_output=True, text=True, timeout=10)
            self.assertNotEqual(result.returncode, 0)
            verdict = json.loads((Path(directory) / '.ci/aggregate/build-failed.json').read_text())
            self.assertEqual(verdict['result'], 'unknown')

    def test_workflow_preserves_failed_verdict_and_guarded_downloads(self):
        selection = (ROOT / '.github/workflows/ci-selection.yml').read_text(encoding='utf-8')
        workflow = (ROOT / '.github/workflows/test.yml').read_text(encoding='utf-8')
        aggregate = workflow.split('\n  ci-required:\n', 1)[1]
        self.assertIn('fetch-depth: 1', selection)
        self.assertIn('scripts/ci_checkout_refs.py', selection)
        self.assertIn('if: needs.changes.result == \'success\'', aggregate)
        self.assertIn('fetch-depth: 1', aggregate)
        self.assertIn("if: always() && needs.changes.result != 'success'", aggregate)
        verdict = aggregate.split('      - name: Record failed selection verdict\n', 1)[1].split('\n      - ', 1)[0]
        self.assertIn('selection-failed.json', verdict)
        self.assertIn('exit 1', verdict)
        self.assertNotIn('fromJSON(needs.changes.outputs.new_tests)', workflow)
        build = workflow.split('\n  build:\n', 1)[1].split('\n  ci-required:\n', 1)[0]
        self.assertIn("    if: always() && !cancelled() && needs.local-attestation.outputs.skip != 'true' && (needs.changes.result != 'success' || needs.changes.outputs.skip_duplicate != 'true'", build)
        self.assertIn("if: always() && needs.changes.result == 'success'", build)
        self.assertIn('test "$SELECTION_RESULT" = success', build)
        self.assertNotIn('if: always()\n', build)
        baseline = re.split(r'\n  [\w-]+:\n', workflow.split('\n  baseline:\n', 1)[1], 1)[0]
        self.assertIn('fetch-depth: 1', baseline)
        self.assertIn('scripts/ci_checkout_refs.py', baseline)
        self.assertIn("if: always() && steps.baseline.outcome != 'skipped' && steps.baseline.outcome != ''", baseline)
        self.assertIn('Baseline execution did not complete', baseline)
        for name in ('evidence-checker', 'build'):
            block = re.split(r'\n  [\w-]+:\n', workflow.split('\n  ' + name + ':\n', 1)[1], 1)[0]
            self.assertIn('fetch-depth: 0', block)



@contextmanager
def atlas_graph():
    """Real local Git DAG, independent of Civ13 history or remote services."""
    with tempfile.TemporaryDirectory(prefix='ci-atlas-') as directory:
        root = Path(directory)/'origin'; root.mkdir()
        def run(*args, cwd=root, input=None):
            return subprocess.check_output(['git', *args], cwd=cwd, input=input,
                                           stderr=subprocess.PIPE, text=True, timeout=15).strip()
        run('init', '-q'); run('config', 'user.name', 'Atlas fixture'); run('config', 'user.email', 'atlas@example.invalid')
        run('config', 'commit.gpgsign', 'false')
        paths = ('tests/test_crafting_atlas.py', 'tests/crafting_atlas/probe.dm',
                 'tests/crafting_atlas/resource-search.test.mjs')
        def commit(name, content, message='fixture change'):
            target=root/name; target.parent.mkdir(parents=True,exist_ok=True); target.write_text(content)
            run('add', '--', name); run('commit', '-qm', message); return run('rev-parse', 'HEAD')
        for name in paths:
            target=root/name; target.parent.mkdir(parents=True,exist_ok=True); target.write_text('initial\n')
        run('add','.');run('commit','-qm','root'); initial=run('rev-parse','HEAD')
        fork=commit(paths[1],'fork\n')
        run('branch','pr',fork);run('branch','base',fork)
        spec=importlib.util.spec_from_file_location('atlas_graph_selection', ROOT/'scripts/select-ci.py')
        selection=importlib.util.module_from_spec(spec);spec.loader.exec_module(selection)
        previous=os.getcwd()
        try:
            os.chdir(root)
            yield dict(root=root, run=run, commit=commit, initial=initial, fork=fork, paths=paths, selection=selection, directory=Path(directory))
        finally:
            os.chdir(previous)


class AtlasPRComparisonTests(unittest.TestCase):
    def test_upstream_only_test_change_does_not_select_pr_native(self):
        with atlas_graph() as f:
            g=f['run'];g('checkout','-q','base');base=f['commit'](f['paths'][1],'upstream\n')
            g('checkout','-q','pr');head=f['commit']('docs/pr.md','PR prose\n')
            self.assertEqual(f['selection'].changed_atlas_tests(base,head,'pull_request'),[])
            self.assertIn(f['paths'][1],g('diff','--name-only','--diff-filter=AM',base,head))
            proof=refs.atlas_pr_comparison(base,head)
            self.assertEqual((proof['event_base'],proof['head'],proof['ancestor']),(base,head,f['fork']))

    def test_actual_add_modify_and_deletion_semantics(self):
        for operation in ('add','modify','delete'):
            with self.subTest(operation=operation), atlas_graph() as f:
                g=f['run'];path=f['paths'][1]
                if operation=='add':
                    g('rm','--',path);g('commit','-qm','remove baseline file')
                    fork=g('rev-parse','HEAD');g('branch','-f','pr',fork)
                else:fork=f['fork']
                g('checkout','-q','pr')
                if operation=='delete':
                    g('rm','--',path);g('commit','-qm','PR deletion');head=g('rev-parse','HEAD')
                else:head=f['commit'](path,'PR edit\n')
                expected=[] if operation=='delete' else ['tests/crafting_atlas']
                self.assertEqual(f['selection'].changed_atlas_tests(fork,head,'pull_request'),expected)

    def test_intentional_revert_before_and_after_merging_base(self):
        for merged in (False,True):
            with self.subTest(merged=merged), atlas_graph() as f:
                g=f['run'];g('checkout','-q','base');base=f['commit'](f['paths'][1],'upstream\n')
                g('checkout','-q','pr');f['commit']('docs/pr.md','PR prose\n')
                if merged:
                    g('merge','--no-ff','-qm','merge event base',base);g('revert','--no-edit',base)
                else:g('revert','--no-edit',f['fork'])
                head=g('rev-parse','HEAD')
                self.assertEqual(f['selection'].changed_atlas_tests(base,head,'pull_request'),['tests/crafting_atlas'])
                self.assertEqual(refs.atlas_pr_comparison(base,head)['ancestor'],base if merged else f['fork'])

    def test_no_net_change_reversal_does_not_select(self):
        with atlas_graph() as f:
            g=f['run'];g('checkout','-q','base');base=f['commit'](f['paths'][1],'upstream\n')
            g('checkout','-q','pr');edit=f['commit'](f['paths'][1],'temporary PR change\n');g('revert','--no-edit',edit)
            head=g('rev-parse','HEAD')
            self.assertEqual(f['selection'].changed_atlas_tests(base,head,'pull_request'),[])

    def test_recent_shallow_pr_proves_ancestry_without_deep_fetch(self):
        with atlas_graph() as f:
            g=f['run'];g('checkout','-q','base');base=f['commit']('base.txt','base\n')
            g('checkout','-q','pr');head=f['commit']('pr.txt','PR\n')
            expected=refs.atlas_pr_comparison(base,head)
            clone=f['directory']/'shallow';g('clone','-q','--depth=1','--branch','pr',f['root'].as_uri(),str(clone))
            with self.assertRaises(refs.MissingHistory):refs.atlas_pr_comparison(base,head,cwd=clone)
            with patch.object(refs,'git',wraps=refs.git) as commands:
                proof=refs.atlas_pr_comparison(base,head,fetch=True,cwd=clone)
            fetches=[c for c in commands.call_args_list if 'fetch' in c.args]
            self.assertEqual(len(fetches),1)
            self.assertEqual(fetches[0].args,('--no-replace-objects','fetch','--no-tags','--no-recurse-submodules','--depth=32','origin',base,head))
            self.assertEqual(proof,expected);self.assertEqual(g('rev-parse','HEAD',cwd=clone),head)

    def test_shallow_older_pr_deepens_and_returns_the_same_proof(self):
        cases = (
            (refs.INITIAL_ATLAS_DEPTH + 2, [32, 64]),
            (refs.INTERMEDIATE_ATLAS_DEPTH + 2, [32, 64, 2049]),
        )
        for base_commits, expected_depths in cases:
            with self.subTest(base_commits=base_commits), atlas_graph() as f:
                git = f['run']
                git('checkout', '-q', 'base')
                for i in range(base_commits):
                    base = f['commit']('base.txt', str(i))
                git('checkout', '-q', 'pr')
                head = f['commit']('pr.txt', 'PR\n')
                expected = refs.atlas_pr_comparison(base, head)
                clone = f['directory'] / 'shallow'
                git('clone', '-q', '--depth=1', '--branch', 'pr', f['root'].as_uri(), str(clone))
                original_git = refs.git
                interrupted = []

                def record_git(*args, **kwargs):
                    try:
                        return original_git(*args, **kwargs)
                    except refs.ShallowBoundaryChanged:
                        interrupted.append(args)
                        raise

                with patch.object(refs, 'git', side_effect=record_git) as commands:
                    proof = refs.atlas_pr_comparison(base, head, fetch=True, cwd=clone)
                fetches = [call for call in commands.call_args_list if 'fetch' in call.args]
                expected_calls = [
                    ('--no-replace-objects', 'fetch', '--no-tags', '--no-recurse-submodules', f'--depth={depth}', 'origin', base, head)
                    for depth in expected_depths
                ]
                self.assertLessEqual(len(interrupted), 1)
                if interrupted:
                    expected_calls.insert(expected_calls.index(interrupted[0]), interrupted[0])
                self.assertEqual([call.args for call in fetches], expected_calls)
                timeouts = [call.kwargs['timeout'] for call in fetches]
                self.assertLessEqual(timeouts[0], 90)
                for previous, remaining in zip(timeouts, timeouts[1:]):
                    self.assertGreater(previous, remaining)
                self.assertEqual(proof, expected)
                self.assertEqual(git('rev-parse', 'HEAD', cwd=clone), head)

    def test_only_one_shallow_boundary_failure_is_retryable(self):
        stale = 'fatal: shallow file has changed since we read it'
        lock_busy = "fatal: Unable to create '/tmp/fixture/shallow/.git/shallow.lock': File exists."
        other_lock = lock_busy.replace('shallow.lock', 'index.lock')
        cases = ((2, [stale], True, [1, 2, 2, 2049]),
                 (2, [lock_busy], True, [1, 2, 2, 2049]),
                 (1, [lock_busy], True, [1, 1, 2, 2049]),
                 (2, [stale, stale], False, [1, 2, 2]),
                 (2, [lock_busy, lock_busy], False, [1, 2, 2]),
                 (2, [other_lock], False, [1, 2]),
                 (2, ['fatal: failed to fetch'], False, [1, 2]))
        with atlas_graph() as f:
            git = f['run']
            git('checkout', '-q', 'base')
            for i in range(4):
                base = f['commit']('base.txt', str(i))
            git('checkout', '-q', 'pr')
            head = f['commit']('pr.txt', 'PR')
            expected = refs.atlas_pr_comparison(base, head)
            for index, (fault_depth, errors, passes, expected_depths) in enumerate(cases):
                with self.subTest(errors=errors):
                    clone = f['directory'] / str(index)
                    git('clone', '-q', '--depth=1', '--branch', 'pr', f['root'].as_uri(), str(clone))
                    depths = []
                    pending = list(errors)
                    original_run = subprocess.run

                    def fetch_result(command, **kwargs):
                        if 'fetch' in command:
                            depth = int(next(arg.split('=')[1] for arg in command if arg.startswith('--depth=')))
                            depths.append(depth)
                            if depth == fault_depth and pending:
                                return subprocess.CompletedProcess(command, 128, '', pending.pop(0))
                        return original_run(command, **kwargs)

                    with patch.object(refs, 'INITIAL_ATLAS_DEPTH', 1), patch.object(refs, 'INTERMEDIATE_ATLAS_DEPTH', 2), \
                         patch.object(refs.subprocess, 'run', side_effect=fetch_result):
                        if passes:
                            self.assertEqual(refs.atlas_pr_comparison(base, head, fetch=True, cwd=clone), expected)
                        else:
                            with self.assertRaisesRegex(RuntimeError, re.escape(errors[-1])):
                                refs.atlas_pr_comparison(base, head, fetch=True, cwd=clone)
                    self.assertEqual(depths, expected_depths)
                    self.assertEqual(git('rev-parse', 'HEAD', cwd=clone), head)

    def test_incomplete_bounded_fetch_fails_without_exceeding_depth_limit(self):
        with atlas_graph() as f:
            g=f['run'];g('checkout','-q','base')
            for i in range(4):base=f['commit']('base.txt',str(i))
            g('checkout','-q','pr')
            for i in range(4):head=f['commit']('pr.txt',str(i))
            clone=f['directory']/'shallow';g('clone','-q','--depth=1','--branch','pr',f['root'].as_uri(),str(clone))
            with patch.object(refs,'MAX_ATLAS_COMMITS',1),patch.object(refs,'git',wraps=refs.git) as commands:
                with self.assertRaises(refs.MissingHistory):refs.atlas_pr_comparison(base,head,fetch=True,cwd=clone)
            self.assertEqual(sum('fetch' in c.args for c in commands.call_args_list),1)
            self.assertEqual(g('rev-parse','HEAD',cwd=clone),head)

    def test_criss_cross_ambiguity_and_unrelated_roots_fail(self):
        with atlas_graph() as f:
            g=f['run'];g('checkout','-q','base');left=f['commit']('left.txt','left')
            g('checkout','-q','pr');right=f['commit']('right.txt','right')
            first=g('commit-tree',g('rev-parse',left+'^{tree}'),'-p',left,'-p',right,'-m','cross one')
            second=g('commit-tree',g('rev-parse',right+'^{tree}'),'-p',right,'-p',left,'-m','cross two')
            g('reset','--hard',second)
            with patch.object(refs,'git',wraps=refs.git) as commands:
                with self.assertRaisesRegex(ValueError,'unique'):
                    refs.atlas_pr_comparison(first,second,fetch=True)
            self.assertFalse(any('fetch' in c.args for c in commands.call_args_list))
            empty=g('hash-object','-t','tree','--stdin',input='')
            orphan=g('commit-tree',empty,'-m','unrelated');g('reset','--hard',orphan)
            with self.assertRaisesRegex(ValueError,'unrelated'):refs.atlas_pr_comparison(first,orphan)

    def test_apparent_unique_base_with_hidden_parent_still_fails_closed(self):
        with atlas_graph() as f:
            g=f['run'];g('checkout','-q','base');left=f['commit']('left.txt','left')
            g('checkout','-q','pr');right=f['commit']('right.txt','right')
            tree=g('rev-parse',right+'^{tree}')
            hidden=g('commit-tree',tree,'-p',right,'-m','hidden right edge')
            base=g('commit-tree',tree,'-p',left,'-p',right,'-m','base two parents')
            head=g('commit-tree',tree,'-p',left,'-p',hidden,'-m','PR two parents')
            g('reset','--hard',head)
            shallow=f['root']/'.git/shallow';shallow.write_text(hidden+'\n')
            # Git sees one candidate after the cut hides a second common base.
            self.assertEqual(g('merge-base','--all',base,head),left)
            with self.assertRaisesRegex(refs.MissingHistory,'shallow boundary'):
                refs.atlas_pr_comparison(base,head)

    def test_mismatched_missing_and_invalid_identities_fail(self):
        with atlas_graph() as f:
            head=f['commit']('pr.txt','PR')
            with self.assertRaisesRegex(ValueError,'checked-out'):refs.atlas_pr_comparison(f['fork'],f['initial'])
            with self.assertRaises(refs.MissingHistory):refs.atlas_pr_comparison('f'*40,head)
            for base in ('','0'*40,'main'):
                with self.subTest(base=base),self.assertRaises(ValueError):refs.atlas_pr_comparison(base,head)

    def test_non_pr_admission_and_preparation_are_unchanged(self):
        with atlas_graph() as f:
            head=f['commit']('pr.txt','PR')
            with patch.object(refs,'atlas_pr_comparison',side_effect=AssertionError('Atlas PR only')):
                for event in ('push','workflow_dispatch'):
                    self.assertIsNone(refs.prepare(head,f['fork'],event,atlas_ancestry=True))
                self.assertIsNone(refs.prepare(head,f['fork'],'pull_request'))
            with patch.object(f['selection'],'atlas_comparison',side_effect=AssertionError('Atlas PR only')):
                for event in ('push','workflow_dispatch'):
                    self.assertEqual(f['selection'].changed_atlas_tests(f['fork'],head,event),[])

    def test_actual_selector_records_ancestor_without_replacing_event_base(self):
        with atlas_graph() as f:
            g=f['run'];g('checkout','-q','base');base=f['commit'](f['paths'][1],'upstream\n')
            g('checkout','-q','pr');head=f['commit']('docs/pr.md','PR prose\n')
            out=f['directory']/'out';receipt=f['directory']/'selection.json'
            payload=dict(action='opened',pull_request=dict(title='Atlas test',base=dict(ref='master',sha=base),head=dict(sha=head)))
            argv=['select-ci.py','--base',base,'--head',head,'--event','pull_request','--build-prefix','true','--output',str(out),'--receipt',str(receipt)]
            with patch.object(sys,'argv',argv),patch.object(f['selection'],'load_event',return_value=payload), \
                 patch.object(baseline,'ROOT',f['root']),patch.dict(sys.modules,{'ci_baseline':baseline}):
                f['selection'].main()
            plan=json.loads(receipt.read_text())
            self.assertEqual((plan['base'],plan['requested_base'],plan['head']),(base,base,head))
            self.assertEqual(plan['atlas_comparison']['ancestor'],f['fork']);self.assertEqual(plan['new_tests'],[])
            self.assertIn('atlas_ancestor='+f['fork'],out.read_text())
            out.unlink();receipt.unlink();payload['pull_request']['base']['sha']=f['fork']
            with patch.object(sys,'argv',argv),patch.object(f['selection'],'load_event',return_value=payload):
                with self.assertRaisesRegex(RuntimeError,'matching event'):f['selection'].main()
            self.assertFalse(out.exists());self.assertFalse(receipt.exists())


if __name__ == '__main__':
    unittest.main()
