"""Execute production no-op/publication decisions; no native FPS assertion."""
from collections import defaultdict
from types import SimpleNamespace as N
import unittest
import importlib.util
import re
from pathlib import Path
_spec = importlib.util.spec_from_file_location('root_noop_contract', Path(__file__).with_name('test_contract.py'))
_contract = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(_contract)
ROOT, TREE, P, Values, compile_proc, environment = (_contract.ROOT, _contract.TREE, _contract.P, _contract.Values, _contract.compile_proc, _contract.environment)

class NoOpRefresh(unittest.TestCase):
    def test_frame_publication_uses_owned_identity_and_withdrawal(self):
        env=environment()
        f=compile_proc(TREE,'/datum/root_tree_presenter/proc/frame_needs_publication(','self, T, frame, source_appearance=None',env,True)
        class Atom(N):
            __hash__=object.__hash__
        t=Atom(appearance=object());frame=object()
        r=N(published_frames=defaultdict(lambda:None),source_appearances=defaultdict(lambda:None))
        self.assertTrue(f(r,t,frame))
        r.published_frames[t]=frame;r.source_appearances[t]=t.appearance
        for _ in range(10):self.assertFalse(f(r,t,frame))
        # Image.icon getter identity is deliberately not an input to the guard.
        self.assertNotIn('I.icon',P.fragment(TREE,'/datum/root_tree_presenter/proc/frame_needs_publication('))
        self.assertTrue(f(r,t,object()))
        t.appearance=object();self.assertTrue(f(r,t,frame))
        r.source_appearances[t]=t.appearance;r.published_frames.pop(t)
        self.assertTrue(f(r,t,frame))
        invalidate=P.fragment(TREE,'/datum/root_tree_presenter/proc/invalidate(')
        self.assertIn('withdraw_tree(I.loc, I)',invalidate)
        release=P.fragment(TREE,'/datum/root_tree_presenter/proc/release_owned_scene(')
        self.assertIn('published_frames.Cut()',release)

    def test_repeated_withdrawal_writes_only_the_first_live_lease(self):
        class Map(defaultdict):
            def __isub__(self,key):self.pop(key,None);return self
        class Image:
            def __init__(self):self.__dict__.update(writes=[],icon='frame',overlays=['art'],underlays=[],maptext='x',mouse_opacity=1)
            def __setattr__(self,key,value):self.writes.append((key,value));self.__dict__[key]=value
        env=environment();f=compile_proc(TREE,'/datum/root_tree_presenter/proc/withdraw_tree(','self, T, I',env,True)
        tree=object();frame=object();r=N(published_frames=Map(lambda:None,{tree:frame}));im=Image()
        self.assertTrue(f(r,tree,im));self.assertEqual(len(im.writes),5)
        self.assertIsNone(im.icon);self.assertEqual(im.mouse_opacity,0)
        for _ in range(10):self.assertFalse(f(r,tree,im))
        self.assertEqual(len(im.writes),5)
        # Republishing re-arms the immediate first-withdraw obligation.
        r.published_frames[tree]=frame;self.assertTrue(f(r,tree,im));self.assertEqual(len(im.writes),10)
        mutant=TREE.replace('if(!I || !published_frames[T])','if(!I)')
        bad=compile_proc(mutant,'/datum/root_tree_presenter/proc/withdraw_tree(','self, T, I',env,True)
        self.assertTrue(bad(r,tree,im));self.assertEqual(len(im.writes),15)

    def test_frame_input_cache_is_separate_from_publication_and_raw_changes(self):
        refresh = P.fragment(TREE, '/datum/root_tree_presenter/proc/refresh(')
        lookup = '\t\tvar/icon/frame = frames[T]'
        guard = refresh.split(lookup + '\n', 1)[1].splitlines()[0]
        self.assertTrue(guard.startswith('\t\tif(') and guard.endswith(')'))
        self.assertLess(refresh.index(guard), refresh.index('json_encode(T.color)'))
        expression = guard.removeprefix('\t\tif(').removesuffix(')')
        env = environment()

        def compile_miss(condition):
            return compile_proc(f'/proc/cache_miss()\n\treturn {condition}\n',
                                '/proc/cache_miss(', 'self, T, frame, rgb, source_appearance',
                                env, True)

        cache_miss = compile_miss(expression)

        class Atom(N):
            __hash__ = object.__hash__

        tree = Atom(dir=2)
        appearance, frame = object(), object()
        presenter = N(frames=defaultdict(lambda: None),
                      frame_appearances={tree: appearance},
                      frame_lights={tree: '#123456'},
                      frame_dirs={tree: tree.dir},
                      published_frames={})
        self.assertTrue(cache_miss(presenter, tree, None, '#123456', appearance))
        # A withdrawn frame can still be reused. Publication is independent.
        self.assertFalse(presenter.published_frames)
        self.assertFalse(cache_miss(presenter, tree, frame, '#123456', appearance))
        self.assertTrue(cache_miss(presenter, tree, frame, '#654321', appearance))
        self.assertTrue(cache_miss(presenter, tree, frame, '#123456', object()))
        tree.dir = 4
        self.assertTrue(cache_miss(presenter, tree, frame, '#123456', appearance))
        tree.dir = 2

        duplicate_lookup = compile_miss(expression.replace('!frame ||', '!frames[T] ||'))
        self.assertTrue(duplicate_lookup(presenter, tree, frame, '#123456', appearance))
        for condition, rgb, source in [
            (' || frame_appearances[T] != source_appearance', '#123456', object()),
            (' || frame_lights[T] != rgb', '#654321', appearance),
        ]:
            with self.subTest(condition=condition):
                self.assertFalse(compile_miss(expression.replace(condition, ''))(
                    presenter, tree, frame, rgb, source))
                self.assertTrue(cache_miss(presenter, tree, frame, rgb, source))
        for field in ['frame_appearances', 'frame_lights', 'frame_dirs']:
            self.assertIn(field + ' -= old', refresh)
            release = P.fragment(TREE, '/datum/root_tree_presenter/proc/release_owned_scene(')
            self.assertIn(field + '.Cut()', release)

    def test_overlay_daylight_tint_preserves_channels_and_lookup_order(self):
        source = (ROOT / 'code/modules/lighting/lighting_overlay.dm').read_text(encoding='utf-8')
        proc = P.fragment(source, '/atom/movable/lighting_overlay/proc/update_overlay(')
        start = proc.index('\tvar/client_tint =')
        end = proc.index('\n\t#ifdef OPENDREAM', start)
        body = proc[start:end].replace('if (', 'if(')
        # Give the source projector explicit initializers for the DM locals.
        body = re.sub(r'^(\tvar/TOD_[rgb])$', r'\1 = null', body, flags=re.M)

        def trace(block, tint, *, client_tint=False):
            calls = []

            class Tint(Values):
                def __getitem__(self, index):
                    calls.append(('channel', index))
                    return super().__getitem__(index)

            def window_coeff():
                calls.append('window')
                return 0.75

            def daylight_lum(coefficient):
                calls.append(('daylight', coefficient))
                return 0.5

            def sun_daylight_tint():
                calls.append('tint')
                return Tint(tint) if tint is not None else None

            env = environment()
            env.update(daylight_on_client=lambda: client_tint, daylight_lum=daylight_lum,
                       sun_daylight_tint=sun_daylight_tint)
            code = '/proc/project_overlay_daylight()\n' + block + '\n\treturn list(TOD_r, TOD_g, TOD_b)\n'
            project = compile_proc(code, '/proc/project_overlay_daylight(', 'T', env)
            return project(N(get_window_coeff=window_coeff)), calls

        daylight_calls = ['window', ('daylight', 0.75), 'tint']
        channel_reads = [('channel', 1), ('channel', 2), ('channel', 3)]
        tint = [0.5, 1, 1.5]
        self.assertEqual(trace(body, None), ([0.5, 0.5, 0.5], daylight_calls))
        self.assertEqual(trace(body, tint), ([0.25, 0.5, 0.75], daylight_calls + channel_reads))
        self.assertEqual(trace(body, tint[::-1]), ([0.75, 0.5, 0.25], daylight_calls + channel_reads))
        self.assertEqual(trace(body, tint, client_tint=True), ([0, 0, 0], ['tint'] + channel_reads))
        self.assertEqual(trace(body, None, client_tint=True), ([0, 0, 0], ['tint']))

        red = 'sun_tint[1]'
        self.assertIn(red, body)
        swapped = body.replace(red, 'sun_tint[3]', 1)
        self.assertEqual(trace(swapped, tint),
                         ([0.75, 0.5, 0.75], daylight_calls + [('channel', 3)] + channel_reads[1:]))

    def test_overlay_writes_rgb_into_each_corner_matrix_slot(self):
        source = (ROOT / 'code/modules/lighting/lighting_overlay.dm').read_text(encoding='utf-8')
        proc = P.fragment(source, '/atom/movable/lighting_overlay/proc/update_overlay(')
        writes = proc[proc.index('\n\t\tL[i'):proc.index('\n\tvar/matrix_len =')]
        writes = '\n'.join(line[1:] for line in writes.strip('\n').splitlines())
        writes = writes.replace('* .', '* factor')

        def project(block):
            code = '/proc/write_rgb()\n' + block + '\n'
            return compile_proc(code, '/proc/write_rgb(', 'L, i, adjusted_r, adjusted_g, adjusted_b, factor',
                                environment())

        write = project(writes)
        for index in (1, 5, 9, 13):
            for factor in (1, 0.25):
                with self.subTest(index=index, factor=factor):
                    matrix = Values([0] * 20)
                    write(matrix, index, 1, 2, 4, factor)
                    expected = [0] * 20
                    expected[index - 1:index + 2] = [factor, 2 * factor, 4 * factor]
                    self.assertEqual(matrix, expected)

        shifted = re.sub(r'L\[[^\n\]]+\]', 'L[i + 1]', writes, count=1)
        matrix = Values([0] * 20)
        project(shifted)(matrix, 5, 1, 2, 4, 0.25)
        self.assertEqual(list(matrix)[4:7], [0, 0.5, 1])

    def test_overlay_copies_only_validated_color_matrices(self):
        source = (ROOT / 'code/modules/lighting/lighting_overlay.dm').read_text(encoding='utf-8')
        proc = P.fragment(source, '/atom/movable/lighting_overlay/proc/update_overlay(')
        start = proc.index('\tvar/current_color = color')
        setup = proc[start:proc.index('\n\t#ifdef OPENDREAM', start)]
        copies = []

        class ColorMatrix(Values):
            def __bool__(self):
                return True

            def copy(self):
                copies.append(self)
                return ColorMatrix(self)

        def project(block):
            code = '/proc/scratch_matrix()\n' + block + '\n\treturn L\n'
            return compile_proc(code, '/proc/scratch_matrix(', 'color', environment())

        scratch = project(setup)
        for displayed in (ColorMatrix(), ColorMatrix([0.25] * 20)):
            with self.subTest(length=len(displayed)):
                copies.clear()
                result = scratch(displayed)
                self.assertIsNot(result, displayed)
                self.assertEqual(result, displayed)
                self.assertEqual(copies, [displayed])
        copies.clear()
        for value in (None, 0, 7, '#abcdef'):
            with self.subTest(color=value):
                self.assertEqual(scratch(value), [])
                self.assertIsNot(scratch(value), scratch(value))
        self.assertEqual(copies, [])

        alias = project(setup.replace('current_matrix.Copy()', 'current_matrix'))
        displayed = ColorMatrix([0.25] * 20)
        self.assertIs(alias(displayed), displayed)
        alias(displayed)[1] = 0.75
        self.assertEqual(displayed[1], 0.75)

    def commit_tail(self,old_invalidation=False, *, replace=None):
        source=(ROOT/'code/modules/lighting/lighting_overlay.dm').read_text(encoding='utf-8')
        proc=P.fragment(source,'/atom/movable/lighting_overlay/proc/update_overlay(')
        start = proc.index('\tvar/current_color = color')
        snapshot = proc[start:proc.index('\tvar/list/L =', start)]
        length_assignment = re.search(r'^\tvar/matrix_len = .+\n', proc, re.M)[0]
        tail=proc[proc.index('\t// Check against last values'):]
        # Select the BYOND assignment before dropping the presentation guard.
        tail, selections = re.subn(r'^\t#ifdef OPENDREAM\n[^\n]+\n\t#else\n([^\n]+)\n\t#endif$',
                                   r'\1', tail, flags=re.MULTILINE)
        self.assertEqual(selections, 1)
        tail='\n'.join(line for line in tail.splitlines() if not line.strip().startswith('#'))+'\n'
        if replace:
            self.assertIn(replace[0], tail)
            tail = tail.replace(*replace, 1)
        tail=tail.replace('if (','if(')
        if old_invalidation:
            tail=tail.replace('\troot_tree_light_changed(loc)\n','')
            tail='\troot_tree_light_changed(loc)\n'+tail
        code='/proc/commit_light()\n'+snapshot+length_assignment+tail+'\treturn list(color_committed, last_luminosity, color, luminosity)\n'
        calls=[];env=environment();env.update(root_tree_light_changed=lambda loc:calls.append(loc),loc='root')
        f=compile_proc(code,'/proc/commit_light(','L, new_luminosity, color_committed, color, last_luminosity',env)
        return f,calls

    def test_identical_light_does_not_invalidate_but_real_commit_does(self):
        f,calls=self.commit_tail()
        old=Values([0.25]*20)
        self.assertIsNone(f(Values(old),True,True,old,True));self.assertEqual(calls,[])
        incoming = Values([0.5] * 20)
        result = f(incoming, True, True, old, True)
        self.assertEqual(calls, ['root'])
        self.assertEqual(result[3], [0.5] * 20)
        self.assertIs(result[3], incoming)
        self.assertEqual(old, [0.25] * 20)
        self.assertTrue(result[1])
        copied, calls = self.commit_tail(replace=('color = L\n', 'color = L.Copy()\n'))
        copied_result = copied(incoming, True, True, old, True)
        self.assertEqual(copied_result, result)
        self.assertIsNot(copied_result[3], incoming)
        self.assertEqual(calls, ['root'])
        f,calls=self.commit_tail();f(Values(old),False,True,old,True)
        self.assertEqual(calls,['root'])
        for invalid_color in (None, 0, 7, '#abcdef'):
            with self.subTest(invalid_color=invalid_color):
                f, calls = self.commit_tail()
                self.assertIsNotNone(f(Values(), True, True, invalid_color, True))
                self.assertEqual(calls, ['root'])
        # An overlay that has never committed (pool reset) always commits.
        f,calls=self.commit_tail();f(Values(old),True,False,old,True)
        self.assertEqual(calls,['root'])
        compared_to_scratch, calls = self.commit_tail(replace=(
            'L[i] != current_matrix[i]', 'L[i] != L[i]'))
        self.assertIsNone(compared_to_scratch(incoming, True, True, old, True))
        self.assertEqual(calls, [])
        mutant,calls=self.commit_tail(old_invalidation=True)
        mutant(Values(old),True,True,old,True);self.assertEqual(calls,['root'])

    def test_matrix_comparison_checks_both_ends_and_mismatched_lengths(self):
        class MatrixValues(Values):
            def __bool__(self):
                return True

        commit, notifications = self.commit_tail()
        for length in (0, 1, 12, 20, 24):
            displayed = MatrixValues([0.25] * length)
            incoming_cases = [MatrixValues([0.25] * (length + 1))]
            if length:
                incoming_cases.append(MatrixValues([0.25] * (length - 1)))
                for index in (1, length):
                    changed = MatrixValues(displayed)
                    changed[index] = 0.5
                    incoming_cases.append(changed)

            with self.subTest(length=length):
                notifications.clear()
                self.assertIsNone(commit(MatrixValues(displayed), True, True, displayed, True))
                self.assertEqual(notifications, [])
                for incoming in incoming_cases:
                    notifications.clear()
                    result = commit(incoming, True, True, displayed, True)
                    self.assertEqual(result[3], incoming)
                    self.assertEqual(notifications, ['root'])

        displayed = MatrixValues([0.25] * 20)
        changed_tail = MatrixValues(displayed)
        changed_tail[20] = 0.5
        truncated, notifications = self.commit_tail(replace=('1 to matrix_len', '1 to matrix_len - 1'))
        self.assertIsNone(truncated(changed_tail, True, True, displayed, True))
        self.assertEqual(notifications, [])
        ignored_length, notifications = self.commit_tail(replace=('matrix_len == current_matrix.len', 'TRUE'))
        self.assertIsNone(ignored_length(MatrixValues([0.25] * 19), True, True, displayed, True))
        self.assertEqual(notifications, [])

    def test_one_neighborhood_materialization_for_audit_and_roots(self):
        refresh = P.fragment(TREE, '/datum/root_tree_presenter/proc/refresh(')
        audit = P.fragment(TREE, '/datum/root_tree_presenter/proc/composition_conflict(')
        self.assertEqual((refresh + audit).count('range('), 1)
        self.assertEqual(audit.count('for(var/atom/A in scene)'), 1)
        self.assertIn('composition_conflict(S, roots)', refresh)
        self.assertNotIn('scene_roots(', refresh)
        self.assertLess(refresh.index('if(reason)'), refresh.index('if(!roots.len)'))
        self.assertLess(refresh.index('if(!roots.len)'), refresh.index('if(!setup_scene())'))


class ViewerPublication(unittest.TestCase):
    def test_root_lease_survives_only_postmove_transparent_viewer_refresh(self):
        env=environment();calls=[]
        env['withdraw_tree']=lambda tree,image:calls.append(tree)
        f=compile_proc(TREE,'/datum/root_tree_presenter/proc/invalidate(',
                       'self, changed=None, possible_opacity=False, viewer_refresh=False',env,True)
        body=N(opacity=False);tree=N(loc=object());image=N(loc=tree)
        r=N(retired=False,owner=N(los_dirty=False),context=N(body=body),owned_images=[image])
        f(r,body,False,True);self.assertEqual(calls,[])
        self.assertTrue(r.owner.los_dirty)
        for changed,opacity,refresh in [(body,False,False),(body,True,True),(None,False,True)]:
            body.opacity=opacity;f(r,changed,False,refresh)
        self.assertEqual(len(calls),3)
        lifecycle=(ROOT/'code/modules/visibility/los_lifecycle.dm').read_text(encoding='utf-8')
        capture=P.fragment(lifecycle,'/client/proc/reconcile_geometric_los(')
        failed=capture[capture.index('if(!S)'):capture.index('var/published = TRUE')]
        self.assertIn('root_tree_presenter.invalidate()',failed)
        self.assertIn('los_presenter.invalidate()',failed)

class PendingLightPublication(unittest.TestCase):
    def snapshot(self):
        env=environment()
        f=compile_proc(_contract.SNAP,'/proc/root_light_mask_snapshot(','root, allow_pending=False',env)
        root=N(type='/turf/floor')
        root.lighting_overlay=N(loc=root,needs_update=True,color=Values([.25]*20),color_committed=True)
        return env,f,root

    def test_pending_queue_uses_only_still_displayed_committed_matrix(self):
        env,f,root=self.snapshot()
        self.assertIsNone(f(root))  # Existing strict callers stay strict.
        self.assertEqual(f(root,True),[.25]*20)
        for case in ['foreign','missing','partial','changed','startup']:
            env,f,root=self.snapshot()
            if case=='foreign':root.lighting_overlay.loc=object()
            if case=='missing':root.lighting_overlay=None
            if case=='partial':root.lighting_overlay.color=Values([.25])
            if case=='changed':root.lighting_overlay.color_committed=False
            if case=='startup':env['lighting_startup_in_progress']=True
            self.assertIsNone(f(root,True),case)

    def test_queue_and_commit_mark_only_owners_without_withdrawing_frames(self):
        env=environment()
        changed=compile_proc(TREE,'/proc/root_tree_light_changed(','root',env)
        # Turf contents is the native lookup boundary; presenter images are
        # DM associative lists, so a missing key reads as null.
        class Keyed(dict):
            def __getitem__(self,k):return self.get(k)
        class Atom(N):__hash__=object.__hash__
        root,other=N(contents=[]),N(contents=[])
        mine,theirs=Atom(loc=root),Atom(loc=other)
        # Native contents also lists atoms that merely overlap the turf.
        overhang=Atom(loc=other)
        root.contents+=[mine,overhang];other.contents.append(theirs)
        own=N(retired=False,owner=N(los_dirty=False),images=Keyed({mine:'frame'}))
        foreign=N(retired=False,owner=N(los_dirty=False),images=Keyed({theirs:'foreign',overhang:'foreign'}))
        env['root_tree_presenters']=_contract.Items([own,foreign])
        for _ in range(10):changed(root)
        self.assertTrue(own.owner.los_dirty)
        self.assertFalse(foreign.owner.los_dirty)
        self.assertEqual(list(own.images.values()),['frame'])
        # A treeless turf marks nobody, however many presenters exist.
        bare=N(contents=[]);own.owner.los_dirty=False
        changed(bare)
        self.assertFalse(own.owner.los_dirty)
        self.assertFalse(foreign.owner.los_dirty)
        light=(ROOT/'code/modules/lighting/lighting_overlay.dm').read_text(encoding='utf-8')
        corner=(ROOT/'code/modules/lighting/lighting_corner.dm').read_text(encoding='utf-8')
        self.assertIn('root_tree_light_changed(T)',corner)
        self.assertNotIn('root_tree_invalidate(T)',corner)
        self.assertIn('root_tree_light_changed(loc)',light)
        cached=P.fragment(TREE,'/datum/root_tree_presenter/proc/cached_light(')
        self.assertIn('root_light_mask_snapshot(root, TRUE)',cached)
        self.assertIn('root_light_rgb(root, context.body, TRUE, sample)',cached)

    def test_corner_queues_each_available_master_in_order(self):
        signature = '/datum/lighting_corner/proc/update_lumcount('
        path = ROOT / 'code/modules/lighting/lighting_corner.dm'
        corner = path.read_text(encoding='utf-8')
        source = corner[corner.index(signature):]
        # Project the queued branch, with root-tree notifications enabled.
        source = '\n'.join(
            line for line in source.splitlines()
            if not line.lstrip().startswith(('#', '//')) and line.strip() != 'overlay.update_overlay()'
        )
        source = re.sub(r'\b(lum_[rgb]|master_turf)\b', r'self.\1', source).replace('if (', 'if(')

        def trace(body):
            lookups, notifications = [], []
            masters = [None, N(slot=2, needs_update=True), N(slot=3, needs_update=False), N(slot=4, needs_update=False)]

            def master_turf(index):
                lookups.append(index)
                overlay = masters[index - 1]
                return N(slot=index, lighting_overlay=overlay) if overlay is not None else None

            def changed(turf):
                notifications.append((turf.slot, turf.lighting_overlay.needs_update))

            env = dict(environment(), root_tree_light_changed=changed)
            update = compile_proc(body, signature, 'self, delta_r, delta_g, delta_b, lighting_update_overlays', env)
            queue = Values([])
            state = N(master_turf=master_turf, lum_r=1, lum_g=2, lum_b=3)
            update(state, 2, 0.5, -1, queue)
            return lookups, notifications, [overlay.slot for overlay in queue], (
                state.lum_r, state.lum_g, state.lum_b
            )

        self.assertEqual(trace(source), ([1, 2, 3, 4], [(3, False), (4, False)], [3, 4], (3, 2.5, 2)))
        truncated = source.replace('1 to 4', '1 to 3', 1)
        self.assertEqual(trace(truncated), ([1, 2, 3], [(3, False)], [3], (3, 2.5, 2)))

    def test_legacy_queue_rejects_same_committed_pending_mask_control(self):
        env,f,root=self.snapshot()
        old=_contract.SNAP.replace('(owner.needs_update && !allow_pending)','owner.needs_update')
        reject=compile_proc(old,'/proc/root_light_mask_snapshot(','root, allow_pending=False',env)
        self.assertEqual(f(root,True),[.25]*20)
        self.assertIsNone(reject(root,True))




STRIKE_SOURCE = (ROOT/'code/game/mob/animations.dm').read_text(encoding='utf-8')

class ResourceStrikes(unittest.TestCase):
    """Execute the new ownership/LOS gate and cleanup; not a pixel renderer."""
    class Ref(N):
        __hash__ = object.__hash__
        def __eq__(self, other):
            return self is other

    class Map(defaultdict):
        def __init__(self, values=()):
            super().__init__(lambda: None, values)
        def __getitem__(self, key):
            return self.get(key)
        def copy(self):
            return dict(self)
        def __isub__(self, key):
            self.pop(key, None)
            return self
        def Cut(self):
            self.clear()
        def Copy(self):
            return self.copy()

    class Images(list):
        def __iadd__(self, item):
            self.append(item)
            return self
        def __isub__(self, item):
            if item in self:
                self.remove(item)
            return self

    def subject(self, rgb='#123456'):
        atom = self.Ref(appearance=object())
        worker = self.Ref()
        prototype = self.Ref(appearance=object(), loc=atom)
        producer = self.Ref(target=atom, actor=worker, strike=prototype,
                            strike_appearance=prototype.appearance, valid=lambda: True)
        C = self.Ref(images=self.Images(), los_dirty=False)
        V = self.Ref(root_tree_admitted=lambda t: t is atom,
                     capture=lambda presentation: self.Ref(),
                     decision_snapshot=lambda target, snapshot, operation: 1)
        frame = object()
        P = self.Ref(retired=False, scene_active=True, owner=C, context=V,
                     work_images=self.Map(), owned_images=self.Images(),
                     published_frames=self.Map({atom: frame}),
                     source_appearances=self.Map({atom: atom.appearance}),
                     frame_lights=self.Map({atom: rgb}))
        C.root_tree_presenter, C.los_context = P, V
        env = environment()
        env.update(LOS_DENY=0, planes_admitted=lambda: True,
                   image=lambda appearance, target: self.Ref(appearance=appearance, loc=target,
                       plane=1, color=None, appearance_flags=0, override=False, mouse_opacity=1))
        return atom, worker, producer, P, env

    def gate(self, source=STRIKE_SOURCE):
        # Each subject supplies its own lease oracle and image constructor.
        def run(P, A, overrides=None):
            scope = self.subject()[-1]
            scope.update(overrides or {})
            f = compile_proc(source, '/datum/root_tree_presenter/proc/resource_strike(',
                             'self, A', scope, True)
            return f(P, A)
        return run

    def test_two_viewers_keep_forest_and_root_lighting_during_strike(self):
        T, actor, A, unused, unused_env = self.subject()
        viewers = []
        for rgb in ('#123456', '#c0d0e0'):
            unused_t, unused_actor, unused_a, P, env = self.subject(rgb)
            P.context.root_tree_admitted = lambda target: target is T
            P.published_frames = self.Map({T: object()})
            P.source_appearances = self.Map({T: T.appearance})
            P.frame_lights = self.Map({T: rgb})
            ordinary = object()
            P.owner.images.append(ordinary)
            before = (dict(P.published_frames), dict(P.source_appearances), P.scene_active)
            seen = []
            P.context.decision_snapshot = lambda target, snapshot, operation: seen.append((target, operation)) or 1
            I = self.gate()(P, A)
            self.assertIsNotNone(I)
            self.assertEqual(I.plane, env['ROOT_TREE_PLANE'])
            self.assertEqual(I.color, rgb)
            self.assertFalse(I.override)
            self.assertEqual(I.mouse_opacity, 0)
            self.assertIs(I.loc, T)
            self.assertIs(I.appearance, A.strike_appearance)
            self.assertEqual(seen, [(T, 'visual'), (actor, 'visual')])
            self.assertIn(I, P.owned_images)
            self.assertIs(P.work_images[I], T)
            self.assertIn(ordinary, P.owner.images)
            self.assertEqual(before, (dict(P.published_frames), dict(P.source_appearances), P.scene_active))
            viewers.append((P, I))
        first, first_image = viewers[0]
        second, second_image = viewers[1]
        env = environment()
        remove = compile_proc(TREE, '/datum/root_tree_presenter/proc/remove_work_image(', 'self, I', env, True)
        remove(first, first_image)
        self.assertIn(second_image, second.owner.images)
        self.assertEqual(second_image.color, '#c0d0e0')

    def test_hidden_actor_target_or_unsettled_lease_withholds_only_effect(self):
        changes = [
            lambda T, A, P, e: setattr(P, 'retired', True),
            lambda T, A, P, e: setattr(P, 'scene_active', False),
            lambda T, A, P, e: setattr(P.owner, 'root_tree_presenter', object()),
            lambda T, A, P, e: setattr(P.owner, 'los_context', object()),
            lambda T, A, P, e: setattr(P.owner, 'los_dirty', True),
            lambda T, A, P, e: e.update(planes_admitted=lambda: False),
            lambda T, A, P, e: setattr(A, 'valid', lambda: False),
            lambda T, A, P, e: setattr(A.strike, 'appearance', object()),
            lambda T, A, P, e: setattr(A.strike, 'loc', object()),
            lambda T, A, P, e: setattr(P.context, 'root_tree_admitted', lambda target: False),
            lambda T, A, P, e: P.published_frames.clear(),
            lambda T, A, P, e: setattr(T, 'appearance', object()),
            lambda T, A, P, e: P.frame_lights.clear(),
            lambda T, A, P, e: setattr(P.context, 'capture', lambda presentation: None),
            lambda T, A, P, e: setattr(P.context, 'decision_snapshot', lambda target, snapshot, operation: 0 if target is T else 1),
            lambda T, A, P, e: setattr(P.context, 'decision_snapshot', lambda target, snapshot, operation: 0 if target is A.actor else 1),
            lambda T, A, P, e: P.work_images.update({object(): T for _ in range(64)}),
        ]
        for change in changes:
            T, actor, A, P, env = self.subject()
            change(T, A, P, env)
            before = dict(P.published_frames)
            f = compile_proc(STRIKE_SOURCE, '/datum/root_tree_presenter/proc/resource_strike(', 'self, A', env, True)
            self.assertIsNone(f(P, A), change)
            self.assertFalse(P.owner.images)
            self.assertEqual(before, dict(P.published_frames))

    def test_removing_authorization_or_seal_guards_is_detected(self):
        controls = [
            (' || owner.los_dirty', lambda T, A, P: setattr(P.owner, 'los_dirty', True)),
            (' || A.strike.appearance != A.strike_appearance', lambda T, A, P: setattr(A.strike, 'appearance', object())),
            (' || context.decision_snapshot(A.actor, S, "visual") == LOS_DENY',
             lambda T, A, P: setattr(P.context, 'decision_snapshot', lambda target, snapshot, operation: 0 if target is A.actor else 1)),
            (' || context.decision_snapshot(T, S, "visual") == LOS_DENY',
             lambda T, A, P: setattr(P.context, 'decision_snapshot', lambda target, snapshot, operation: 0 if target is T else 1)),
        ]
        for deleted, change in controls:
            self.assertIn(deleted, STRIKE_SOURCE)
            T, actor, A, P, env = self.subject()
            change(T, A, P)
            self.assertIsNone(self.gate()(P, A))
            self.assertIsNotNone(self.gate(STRIKE_SOURCE.replace(deleted, '', 1))(P, A))

    def test_empty_cleanup_skips_copy_and_preserves_other_images(self):
        class CountingMap(self.Map):
            copies = 0

            def copy(self):
                self.copies += 1
                return super().copy()

        root, _, _, presenter, env = self.subject()
        presenter.work_images = CountingMap()
        unrelated = self.Ref()
        presenter.owner.images += unrelated
        removals = []
        env['remove_work_image'] = removals.append
        signature = '/datum/root_tree_presenter/proc/clear_work_images('
        clear = compile_proc(TREE, signature, 'self, T=None', env, True)
        self.assertIsNone(clear(presenter, root))
        self.assertIsNone(clear(presenter))
        self.assertEqual(presenter.work_images.copies, 0)
        self.assertEqual(removals, [])
        self.assertEqual(presenter.owner.images, [unrelated])

        original = TREE.replace('\tif(!work_images.len)\n\t\treturn\n', '', 1)
        clear_original = compile_proc(original, signature, 'self, T=None', env, True)
        self.assertIsNone(clear_original(presenter, root))
        self.assertIsNone(clear_original(presenter))
        self.assertEqual(presenter.work_images.copies, 2)
        self.assertEqual(removals, [])
        self.assertEqual(presenter.owner.images, [unrelated])

    def test_removal_is_scoped_idempotent_and_all_invalidation_paths_clear_fx(self):
        T, actor, A, P, env = self.subject()
        I = self.gate()(P, A)
        other_root = object()
        other_image = self.Ref()
        P.work_images[other_image] = other_root
        P.owned_images += other_image
        P.owner.images += other_image
        remove = compile_proc(TREE, '/datum/root_tree_presenter/proc/remove_work_image(', 'self, I', env, True)
        env['remove_work_image'] = lambda image: remove(P, image)
        clear = compile_proc(TREE, '/datum/root_tree_presenter/proc/clear_work_images(', 'self, T=None', env, True)
        clear(P, T)
        clear(P, T)
        self.assertNotIn(I, P.owner.images)
        self.assertIn(other_image, P.owner.images)
        self.assertIn(other_image, P.owned_images)
        clear(P)
        self.assertFalse(P.owner.images)
        self.assertFalse(P.work_images)
        invalid = globals()['P'].fragment(TREE, '/datum/root_tree_presenter/proc/invalidate(')
        self.assertLess(invalid.index('clear_work_images()'), invalid.index('if(viewer_refresh'))
        refresh = globals()['P'].fragment(TREE, '/datum/root_tree_presenter/proc/refresh(')
        self.assertLess(refresh.index('clear_work_images(T)'), refresh.index('root_tree_set_frame(I, T, frame)'))
        self.assertIn('clear_work_images(old)', refresh)
        self.assertIn('clear_work_images(T)', globals()['P'].fragment(TREE, '/datum/root_tree_presenter/proc/withdraw_tree('))
        self.assertIn('work_images.Cut()', globals()['P'].fragment(TREE, '/datum/root_tree_presenter/proc/release_owned_scene('))

    def test_foreign_foreground_images_still_fall_back_and_producer_owns_cleanup(self):
        audit = P.fragment(TREE, '/datum/root_tree_presenter/proc/composition_conflict(')
        self.assertNotIn('resource_work_animation', audit)
        self.assertNotIn('work_images', audit)
        self.assertIn('if(presenter_images[I])', audit)
        self.assertIn('"client-owned foreground image"', audit)
        animation = (ROOT/'code/game/mob/animations.dm').read_text(encoding='utf-8')
        show = P.fragment(animation, '/datum/resource_work_animation/proc/show_strike(')
        self.assertLess(show.index('strike_appearance = strike.appearance'), show.index('P.resource_strike(src)'))
        self.assertIn('if (P && P.scene_active && root_tree_family(target))', show)
        self.assertIn('animate(I, alpha = 175', show)
        cleanup = P.fragment(animation, '/datum/resource_work_animation/proc/clear_projected_strikes(')
        self.assertIn('P.remove_work_image(I)', cleanup)
        self.assertIn('C.images -= I', cleanup)
        self.assertIn('projected_strikes.Cut()', cleanup)
        self.assertIn('projection_owners.Cut()', cleanup)
        self.assertIn('clear_projected_strikes()', P.fragment(animation, '/datum/resource_work_animation/proc/clear_strike('))


    def test_actual_foreground_audit_accepts_owned_strike_but_rejects_lookalike(self):
        T, actor, A, presenter, env = self.subject()
        T.z, T.plane, T.layer = 2, 1, 5.11
        I = self.gate()(presenter, A)
        audit = _contract.SceneFallback()
        audit.setUp()
        self.assertIsNone(audit.audit([], presenter.owner.images, presenter.owned_images))
        foreign = audit.appearance(layer=6.11, loc=T)
        self.assertEqual(audit.audit([], [foreign]), 'client-owned foreground image')
        # A foreign image remains rejected even beside our owned projection.
        self.assertEqual(audit.audit([], [I, foreign], presenter.owned_images),
                         'client-owned foreground image')

    def test_producer_cleanup_executes_per_client_and_leaves_unrelated_art(self):
        T, actor, A, first, env = self.subject()
        I = self.gate()(first, A)
        unused_t, unused_actor, unused_a, second, unused_env = self.subject()
        J = self.gate()(second, unused_a)
        unrelated = object()
        first.owner.images.append(unrelated)
        remove = compile_proc(TREE, '/datum/root_tree_presenter/proc/remove_work_image(', 'self, I', env, True)
        first.remove_work_image = lambda image: remove(first, image)
        second.remove_work_image = lambda image: remove(second, image)
        projections = self.Map({first.owner: I, second.owner: J})
        owners = self.Map({first.owner: first, second.owner: second})
        env.update(projected_strikes=projections, projection_owners=owners)
        source = STRIKE_SOURCE.replace('for (', 'for(').replace('if (', 'if(')
        clear = compile_proc(source, '/datum/resource_work_animation/proc/clear_projected_strikes(', '', env)
        clear()
        clear()
        self.assertEqual(first.owner.images, [unrelated])
        self.assertFalse(second.owner.images)
        self.assertFalse(first.work_images)
        self.assertFalse(second.work_images)
        self.assertFalse(projections)
        self.assertFalse(owners)

    def test_transparent_equip_custody_does_not_withdraw_two_viewers_forest(self):
        calls = []
        env = environment()
        env.update(withdraw_tree=lambda tree, image: calls.append(tree),
                   clear_work_images=lambda *args: None)
        invalid = compile_proc(TREE, '/datum/root_tree_presenter/proc/invalidate(',
                               'self, changed=None, possible_opacity=False, viewer_refresh=False', env, True)
        axe = N(opacity=False)
        for owner_body in (object(), object()):
            presenter = N(retired=False, owner=N(los_dirty=False),
                          context=N(body=owner_body), owned_images=[N(loc=object())])
            # forceMove invalidates the transparent item before/after custody;
            # neither recipient body is the changed item.
            invalid(presenter, axe)
            invalid(presenter, axe)
            self.assertTrue(presenter.owner.los_dirty)
        self.assertEqual(calls, [])
        atom_source = (ROOT/'code/game/atoms.dm').read_text(encoding='utf-8')
        self.assertNotIn('los_invalidate', P.fragment(atom_source, '/atom/Entered('))
        inventory = (ROOT/'code/game/mob/living/carbon/human/inventory.dm').read_text(encoding='utf-8')
        equip = P.fragment(inventory, '/mob/living/human/equip_to_slot(')
        self.assertIn('!W.forceMove(src)', equip)
        self.assertNotIn('prepare_resource_work_animation', inventory)
        icons = (ROOT/'code/game/mob/living/carbon/human/update_icons.dm').read_text(encoding='utf-8')
        for hand in ('r', 'l'):
            held = P.fragment(icons, '/mob/living/human/update_inv_'+hand+'_hand(')
            self.assertIn('layer = layer+0.02', held)
        progress = (ROOT/'code/datums/progressbar.dm').read_text(encoding='utf-8')
        self.assertIn('bar.plane = HUD_PLANE', progress)



class ViewReset(unittest.TestCase):
    """Project the real passive-interface/reset/withdraw path, not client pixels."""

    class Ref(N):
        __hash__ = object.__hash__

        def __eq__(self, other):
            return self is other

    class Frames(dict):
        def __getitem__(self, key):
            return self.get(key)

        def __isub__(self, key):
            self.pop(key, None)
            return self

    def scene(self, mutate=lambda source: source):
        env = environment()
        body = self.Ref(loc=N(type='/turf/floor'), opacity=False)
        trees = [self.Ref(loc=body.loc) for _ in range(8)]
        images = [N(loc=tree, icon=object()) for tree in trees]
        writes, invalidations = [], []

        class Client(N):
            def __setattr__(self, key, value):
                if key in ('eye', 'perspective'):
                    # Every real camera write must follow synchronous withdrawal.
                    writes.append((key, all(image.icon is None for image in images)))
                super().__setattr__(key, value)

        client = Client(mob=body, eye=body, perspective=1, los_dirty=False,
                        screen=N(Remove=lambda *args: None))
        presenter = N(retired=False, owner=client, context=N(body=body),
                      owned_images=images,
                      published_frames=self.Frames(zip(trees, [i.icon for i in images])))
        withdraw = compile_proc(TREE, '/datum/root_tree_presenter/proc/withdraw_tree(',
                                'self, T, I', env, True)
        env['withdraw_tree'] = lambda tree, image: withdraw(presenter, tree, image)
        invalidate = compile_proc(TREE, '/datum/root_tree_presenter/proc/invalidate(',
                                  'self, changed=None, possible_opacity=False, viewer_refresh=False', env, True)

        def invalidate_view(changed):
            invalidations.append(changed)
            invalidate(presenter, changed)

        env.update(client=client, self=body, loc=body.loc, EYE_PERSPECTIVE=0,
                   MOB_PERSPECTIVE=1, root_tree_invalidate=invalidate_view)
        source = P.fragment((ROOT/'code/game/mob/mob.dm').read_text(encoding='utf-8'), '/mob/proc/reset_view(')
        source = mutate(source)
        source = '\n'.join(line for line in source.splitlines()
                           if not line.strip().startswith('#')) + '\n'
        source = source.replace('istype(A, /atom/movable)', 'ismovable(A)').replace('if (', 'if(')
        reset = compile_proc(source, '/mob/proc/reset_view(', 'A=None', env)
        # The human override forwards to this parent. UI refresh FALSE skips
        # its independent HUD callback; camera decisions remain production code.
        env['reset_view'] = lambda A=None, refresh=True: reset(A)
        eye = compile_proc((ROOT/'code/datums/datum.dm').read_text(encoding='utf-8'), '/atom/proc/check_eye(', 'user', env)
        stack = N(check_eye=eye)
        env.update(using_object=stack, laddervision=None, sight=0,
                   global_hud=N(**{key: None for key in ['blurry', 'druggy', 'vimpaired', 'darkMask', 'nvg', 'thermal']}),
                   look_up_vision=lambda: None,
                   update_equipment_vision=lambda: None, update_sight_fog=lambda: None, storey_remote_sight_update=lambda: None, species=N(handle_vision=lambda src: None))
        vision_source = (ROOT/'code/game/mob/living/carbon/human/human_life.dm').read_text(encoding='utf-8').replace('if (', 'if(')
        vision = compile_proc(vision_source, '/mob/living/human/handle_vision(', '', env)
        writes.clear()
        return N(env=env, body=body, client=client, trees=trees, images=images,
                 presenter=presenter, writes=writes, invalidations=invalidations,
                 reset=reset, vision=vision, stack=stack)

    def assert_published(self, scene):
        self.assertEqual(len(scene.presenter.published_frames), 8)
        self.assertTrue(all(image.icon is not None for image in scene.images))
        self.assertEqual(scene.invalidations, [])
        self.assertEqual(scene.writes, [])
        self.assertFalse(scene.client.los_dirty)

    def test_passive_crafting_repeated_updates_close_and_reopen(self):
        scene = self.scene()
        self.assertEqual(scene.stack.check_eye(scene.body), -1)
        for opened in [True, False, True, False, True]:
            scene.env['using_object'] = scene.stack if opened else None
            for _ in range(5):
                scene.vision()
                self.assert_published(scene)
                self.assertIs(scene.client.eye, scene.body)
                self.assertEqual(scene.client.perspective, 1)

    def test_already_active_camera_container_and_turf_requests_are_noops(self):
        for kind in ['camera', 'container', 'turf_argument', 'null_location']:
            with self.subTest(kind=kind):
                scene = self.scene()
                target = None
                if kind == 'camera':
                    target = self.Ref(vis_contents=[])
                    scene.client.eye = target
                    scene.client.perspective = 0
                elif kind in ['container', 'null_location']:
                    scene.env['loc'] = self.Ref() if kind == 'container' else None
                    scene.client.eye = scene.env['loc']
                    scene.client.perspective = 0
                else:
                    target = N(type='/turf/floor')  # Not a movable camera target.
                scene.writes.clear()
                for _ in range(5):
                    scene.reset(target)
                    self.assert_published(scene)

    def test_eye_and_perspective_changes_withdraw_before_camera_writes(self):
        for kind in ['camera', 'return_from_camera', 'container', 'leave_container', 'perspective_only']:
            with self.subTest(kind=kind):
                scene = self.scene()
                target, expected_eye, expected_perspective = None, scene.body, 1
                if kind == 'camera':
                    target = expected_eye = self.Ref(vis_contents=[])
                    expected_perspective = 0
                elif kind in ['return_from_camera', 'leave_container']:
                    scene.client.eye = self.Ref()
                    scene.client.perspective = 0
                elif kind == 'container':
                    scene.env['loc'] = expected_eye = self.Ref()
                    expected_perspective = 0
                else:
                    scene.client.perspective = 0  # Same eye alone is not a no-op.
                scene.writes.clear()
                scene.reset(target)
                self.assertEqual(scene.invalidations, [scene.body])
                self.assertTrue(scene.client.los_dirty)
                self.assertFalse(scene.presenter.published_frames)
                self.assertEqual(len(scene.writes), 2)
                self.assertTrue(all(withdrawn for _, withdrawn in scene.writes))
                self.assertIs(scene.client.eye, expected_eye)
                self.assertEqual(scene.client.perspective, expected_perspective)
                scene.reset(target)
                self.assertEqual(len(scene.invalidations), 1)
                self.assertEqual(len(scene.writes), 2)

    def test_no_client_leaves_publication_alone(self):
        scene = self.scene()
        scene.env['client'] = None
        scene.reset()
        self.assert_published(scene)

    def test_missing_noop_guard_reproduces_passive_crafting_withdrawal(self):
        guard = '\tif(client.eye == new_eye && client.perspective == new_perspective)\n\t\treturn\n'
        scene = self.scene(lambda source: source.replace(guard, ''))
        scene.vision()
        self.assertEqual(scene.invalidations, [scene.body])
        self.assertTrue(all(image.icon is None for image in scene.images))
        with self.assertRaises(AssertionError):
            self.assert_published(scene)

    def test_missing_transition_invalidation_is_detected(self):
        scene = self.scene(lambda source: source.replace('\troot_tree_invalidate(src)\n', ''))
        scene.reset(self.Ref(vis_contents=[]))
        self.assertEqual(scene.invalidations, [])
        self.assertTrue(scene.writes)
        self.assertFalse(any(withdrawn for _, withdrawn in scene.writes))


if __name__=='__main__':unittest.main()
