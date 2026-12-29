"""Production admission contracts and eye-relative arithmetic, not native pixels."""
from fractions import Fraction as Q
import re
import unittest
import importlib.util
from pathlib import Path
_spec = importlib.util.spec_from_file_location("production_los_offline", Path(__file__).with_name("test_offline.py"))
_offline = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(_offline)
CORE, fragment, projected_geometry, reference_footprint_hit, reference_entry = (_offline.CORE, _offline.fragment, _offline.projected_geometry, _offline.reference_footprint_hit, _offline.reference_entry)



class AdvancingClock:
    def __init__(self, step=10):
        self.now=0;self.step=step
    @property
    def time(self):
        self.now+=self.step
        return self.now

class ProductionGeometry(unittest.TestCase):
    def test_fractional_eye_and_large_map_translation(self):
        functions = projected_geometry()
        footprint = functions['los_footprint_hits_cell']
        ray = functions['los_ray_entry']
        # Native smooth steps use 2px = 1/16 of a tile. Production feeds relative
        # coordinates, so the same oracle applies near x=1000 and x=30000.
        count = 0
        for step in range(0, 16, 3):
            eye = Q(step, 16)
            for target in [(3, 0), (3, 2), (-3, -2), (0, 4)]:
                for cell in [(1, 0), (2, 1), (-1, -1), (0, 2)]:
                    tx, ty = target[0] - eye, Q(target[1])
                    cx, cy = cell[0] - eye, Q(cell[1])
                    actual = footprint(0, 0, float(tx), float(ty), .25, float(cx), float(cy))
                    expected = reference_footprint_hit(0, 0, tx, ty, cx, cy)
                    self.assertEqual(actual, expected)
                    result = ray(0, 0, float(tx), float(ty), float(cx), float(cy))
                    expected_ray = reference_entry(0, 0, tx, ty, cx, cy)
                    self.assertEqual(None if result is None else Q(result[1]) / Q(result[2]), expected_ray)
                    for origin in [1000, 30000]:
                        self.assertEqual(float(Q(origin) + target[0] - (Q(origin) + eye)), float(tx))
                    count += 1
        self.assertEqual(count, 96)

    def broadphase_helpers(self):
        import math
        source = CORE.read_text()
        env = projected_geometry(source)
        env['round'] = math.floor  # BYOND round(A), NOT Python banker's round.
        for name in ['los_bucket_index', 'los_bucket_lower', 'los_bucket_upper', 'los_target_blocked']:
            _offline.project(source, '/proc/' + name + '(', env)
        return env

    def test_spatial_bins_preserve_every_blocking_pair(self):
        env = self.broadphase_helpers()
        index, lower, upper, blocked = [env[n] for n in [
            'los_bucket_index', 'los_bucket_lower', 'los_bucket_upper', 'los_target_blocked']]
        self.assertEqual([index(x) for x in [-4.0625, -4, -.0625, 0, 3.9375, 4]], [-2, -1, -1, 0, 0, 1])
        cases = 0
        for eye in [0, .125, .875]:
            # Include offset blockers with distinct native tile coordinates.
            blockers = [(x-eye+offset, y, x-eye, y)
                        for x in range(-8, 9, 2) for y in range(-8, 9, 2)
                        for offset in [0, .5]]
            bins = {}
            for b in blockers:
                bins.setdefault((index(b[0]), index(b[1])), []).append(b)
            for tx0, ty in [(x, y) for x in [-7, -3, 0, 3, 7] for y in [-7, -3, 0, 3, 7]]:
                for offset in [0, .125]:
                    tx, tile_x = tx0-eye+offset, tx0-eye
                    for opaque in [False, True]:
                        half = 0 if opaque else .25
                        keys = {(bx, by) for bx in range(lower(tx, half), upper(tx, half)+1)
                                for by in range(lower(ty, half), upper(ty, half)+1)}
                        candidates = [b for key in keys for b in bins.get(key, [])]
                        flat_result = False
                        for cx, cy, native_x, native_y in blockers:
                            hit = blocked(tx, ty, cx, cy, tile_x, ty, native_x, native_y, opaque)
                            if hit:
                                self.assertIn((index(cx), index(cy)), keys)
                                flat_result = True
                            cases += 1
                        bucket_result = any(blocked(tx, ty, cx, cy, tile_x, ty, native_x, native_y, opaque)
                                            for cx, cy, native_x, native_y in candidates)
                        self.assertEqual(flat_result, bucket_result)
        self.assertEqual(cases, 48600)
        # Exact upper contact falls on the next bucket boundary; omitting it
        # would miss a cell touching the footprint at x=3.5.
        self.assertEqual(upper(3.25, .25), 1)
        self.assertTrue(blocked(3.25, 0, 4, 0, 3, 0, 4, 0, False))
        self.assertFalse(index(4) < upper(3.25, .25))  # exclusive-upper mutation loses it

    def test_dense_candidate_counts_and_sparse_source_path(self):
        env = self.broadphase_helpers()
        index, lower, upper = [env[n] for n in ['los_bucket_index', 'los_bucket_lower', 'los_bucket_upper']]
        blockers = [(x, y) for x in range(-8, 9) for y in range(-8, 9)]
        bins = {}
        for b in blockers:
            bins.setdefault((index(b[0]), index(b[1])), []).append(b)
        total, lookups = 0, 0
        for tx in range(-7, 8):
            for ty in range(-7, 8):
                for bx in range(lower(tx, .25), upper(tx, .25)+1):
                    for by in range(lower(ty, .25), upper(ty, .25)+1):
                        total += len(bins.get((bx, by), []))
                        lookups += 1
        self.assertEqual(total, 23104)
        self.assertEqual(lookups, 1444)
        self.assertLess(total, len(blockers)*225/2)
        source = CORE.read_text()
        build = fragment(source, '/datum/los_snapshot/proc/index_blockers(')
        bins_build = fragment(source, '/datum/los_snapshot/proc/ensure_blocker_bins(')
        query = fragment(source, '/datum/los_snapshot/proc/blocks_target(')
        self.assertIn('if(blockers.len <= 16)', build)
        self.assertIn('blocker_bins = null', build)
        self.assertIn('blocker_grid = null', build)
        self.assertIn('blocker_grid[slot] = B', build)
        self.assertIn('loose_blockers += B', build)
        # Tree surface bins are built on demand from the same flat list.
        self.assertIn('bin += B', bins_build)
        self.assertIn('los_bucket_index(B.cell_x)', bins_build)
        self.assertIn('los_bucket_index(B.cell_y)', bins_build)
        self.assertIn('ensure_blocker_bins()', fragment(source, '/datum/los_snapshot/proc/surface_blockers('))
        self.assertIn('if(!blocker_grid)', query)
        self.assertIn('for(var/datum/los_cell/B in blockers)', query)
        self.assertIn('for(var/datum/los_cell/B in loose_blockers)', query)
        self.assertIn('blocker_grid[base + kv * stride]', query)
        self.assertEqual(query.count('los_target_blocked(tx, ty, B.cell_x, B.cell_y, target_tile_x, target_tile_y, B.tile_x, B.tile_y, opaque_target)'), 3)
        self.assertNotIn('list()', query)
        self.assertIn('S.index_blockers()', fragment(source, '/datum/los_context/proc/capture('))

    def test_viewport_cache_reparses_only_changed_scalar(self):
        from types import SimpleNamespace
        import re
        source = CORE.read_text()
        fields = ['viewport_cache_ready', 'viewport_cached_view', 'viewport_cached_dimensions']
        for field in fields:
            source = re.sub(r'(?<!\.)\b' + field + r'\b', 'self.' + field, source)
        source = source.replace('dimensions.len', 'len(dimensions)')
        calls = []
        def getviewsize(view):
            calls.append(view)
            if isinstance(view, int):
                return _offline.DMList([view*2+1, view*2+1])
            return _offline.DMList([int(x) for x in view.split('x')])
        env = {'getviewsize': getviewsize, 'len': len}
        viewport = _offline.project(source, '/datum/los_context/proc/viewport(', env, True)
        context = SimpleNamespace(owner=SimpleNamespace(view=7), viewport_cache_ready=False,
                                  viewport_cached_view=None, viewport_cached_dimensions=None)
        first = viewport(context)
        self.assertEqual(first, [15, 15])
        self.assertIs(viewport(context), first)
        context.owner.view = '23x15'
        self.assertEqual(viewport(context), [23, 15])
        context.owner.view = '65x15'
        self.assertIsNone(viewport(context))
        self.assertIsNone(viewport(context))
        context.owner.view = 7
        self.assertEqual(viewport(context), [15, 15])
        self.assertEqual(calls, [7, '23x15', '65x15', 7])
        context.owner = None
        self.assertIsNone(viewport(context))
        retire = fragment(CORE.read_text(), '/datum/los_context/proc/retire(')
        for field in fields:
            self.assertIn(field + ' = ', retire)
        # Fresh policy guard remains on EVERY decision, not bypassed by bins.
        decision = fragment(CORE.read_text(), '/datum/los_context/proc/decision_snapshot(')
        self.assertIn('S.policy != policy_key()', decision)

    def test_bbox_rejection_matches_unpruned_geometry(self):
        source = CORE.read_text()
        gate = ('\tif (max(ex, tx+half_size) < cx-0.5 || min(ex, tx-half_size) > cx+0.5 || '
                'max(ey, ty+half_size) < cy-0.5 || min(ey, ty-half_size) > cy+0.5)\n\t\treturn FALSE\n')
        self.assertIn(gate, source)
        candidate = projected_geometry(source)['los_footprint_hits_cell']
        triangle = projected_geometry(source)['los_triangle_hits_cell']
        def unpruned(ex, ey, tx, ty, h, cx, cy):
            corners = [(tx-h,ty-h),(tx+h,ty-h),(tx+h,ty+h),(tx-h,ty+h)]
            return any(triangle(ex,ey,*corners[j],*corners[(j+1)%4],cx,cy) for j in range(4))
        count = 0
        for ex, ey in [(0, 0), (.125, -.875)]:
            for tx, ty in [(3, 0), (-3, -2), (0, 4)]:
                for cx in [-4, -1, 0, .5, 2.5, 3.75, 5]:
                    for cy in [-3, -.75, -.5, 0, .5, .75, 4.75]:
                        args = (ex, ey, tx, ty, .25, cx, cy)
                        self.assertEqual(candidate(*args), unpruned(*args))
                        count += 1
        self.assertEqual(count, 294)
        # A separated cell does no triangle work. Touching endpoints still hit.
        env = projected_geometry(source)
        def unexpected_triangle(*args):
            raise AssertionError('disjoint bounding box reached triangle checks')
        env['los_hull_axis_separates'] = unexpected_triangle
        self.assertFalse(env['los_footprint_hits_cell'](0, 0, 3, 0, .25, 5, 0))
        self.assertTrue(candidate(0, 0, 3, 0, .25, 3.75, 0))

    def test_hull_sat_matches_legacy_triangles_and_bounded_segments(self):
        import random
        env = projected_geometry()
        candidate = env['los_footprint_hits_cell']
        triangle = env['los_triangle_hits_cell']
        ray = env['los_ray_entry']
        rng = random.Random(20261030)
        counts = {'hull': 0, 'legacy': 0}
        for name, key in [('los_hull_axis_separates', 'hull'), ('los_axis_separates', 'legacy')]:
            original = env[name]
            def counted(*args, original=original, key=key):
                counts[key] += 1
                return original(*args)
            env[name] = counted
        for i in range(20000):
            ex, ey = rng.randrange(-32, 33)/32, rng.randrange(-32, 33)/32
            tx, ty = rng.randrange(-512, 513)/32, rng.randrange(-512, 513)/32
            cx, cy = rng.randrange(-17, 18), rng.randrange(-17, 18)
            h = [0, .25, .5][i % 3]
            corners = [(tx-h,ty-h),(tx+h,ty-h),(tx+h,ty+h),(tx-h,ty+h)]
            legacy = any(triangle(ex,ey,*corners[j],*corners[(j+1)%4],cx,cy) for j in range(4))
            self.assertEqual(candidate(ex,ey,tx,ty,h,cx,cy), legacy)
            if h == 0:
                self.assertEqual(candidate(ex,ey,tx,ty,0,cx,cy), ray(ex,ey,tx,ty,cx,cy) is not None)
        self.assertLess(counts['hull'], counts['legacy'])
        # Closed contact, points and bounded segments: not an infinite ray.
        self.assertTrue(candidate(0,0,3,0,0,3.5,0))
        self.assertFalse(candidate(0,0,3,0,0,4,0))
        self.assertTrue(candidate(0,0,0,0,0,.5,.5))
        self.assertFalse(candidate(0,0,0,0,0,1,1))

    def test_empty_ground_does_not_allocate_cell(self):
        capture = fragment(CORE.read_text(), '/datum/los_context/proc/capture(')
        self.assertIn('if (owner_count)\n\t\t\t\tvar/datum/los_cell/B = new', capture)
        self.assertIn('B.owners = owner_count', capture)
        self.assertIn('B.surface_owner = cell_owner', capture)
        self.assertEqual(capture.count('var/datum/los_cell/B = new'), 1)

    def test_same_native_tile_exemption_with_offset_objects_and_opaque_owners(self):
        source = CORE.read_text()
        env = projected_geometry(source)
        blocked = _offline.project(source, '/proc/los_target_blocked(', env)
        for eye_offset in [0, .125, .5, .875]:
            tile = 3 - eye_offset
            for target_offset in [0, .125, -.5]:
                tx = tile + target_offset
                for blocker_offset in [0, .125, -.5]:
                    cx = tile + blocker_offset
                    for opaque in [False, True]:
                        # Ground, objects and opaque objects share native turf
                        # even if their geometric centers differ during motion.
                        self.assertFalse(blocked(tx, 0, cx, 0, tile, 0, tile, 0, opaque))
                        # Every intervening native tile retains occlusion.
                        self.assertTrue(blocked(tx, 0, 1-eye_offset, 0, tile, 0, 1-eye_offset, 0, opaque))
                        self.assertTrue(blocked(5-eye_offset, 0, cx, 0, 5-eye_offset, 0, tile, 0, opaque))
            # Two distinct opaque owners on target's native turf are both exempt;
            # insertion order and surface_owner selection cannot change result.
            self.assertFalse(any(blocked(tile, 0, center, 0, tile, 0, tile, 0, True)
                                 for center in [tile, tile+.125]))
            # Equal geometric centers on DIFFERENT native tiles are not exempt.
            self.assertTrue(blocked(tile, 0, tile, 0, tile, 0, tile-1, 0, False))
            # Other y-coordinate also means another tile, regardless of x.
            self.assertTrue(blocked(tile, 0, tile, 0, tile, 0, tile, -1, False))
        broken = source.replace('target_tile_x == blocker_tile_x && target_tile_y == blocker_tile_y', 'FALSE', 1)
        old = _offline.project(broken, '/proc/los_target_blocked(', projected_geometry(broken))
        self.assertTrue(old(3.125, 0, 3, 0, 3, 0, 3, 0, False))
        self.assertTrue(old(3, 0, 3, 0, 3, 0, 3, 0, True))
        decision = fragment(source, '/datum/los_context/proc/decision_snapshot(')
        self.assertIn('"[target.opacity]|[target_tile_x],[target_tile_y]|[tx],[ty]"', decision)
        self.assertIn('S.blocks_target(tx, ty, target_tile_x, target_tile_y, target.opacity)', decision)
        capture = fragment(source, '/datum/los_context/proc/capture(')
        for prefix in ['B', 'moving_blocker']:
            self.assertIn(prefix + '.tile_x = cx - S.eye_x', capture)
            self.assertIn(prefix + '.tile_y = cy - S.eye_y', capture)

    def test_opaque_target_checks_center_and_transparent_target_checks_footprint(self):
        source = CORE.read_text()
        # The footprint touches the blocker, but the center ray passes below it.
        witness = (4, .75, 2, 1, 4, 1, 2, 1)

        def blocked(core, opaque):
            return _offline.project(
                core, '/proc/los_target_blocked(', projected_geometry(core),
            )(*witness, opaque)

        self.assertFalse(blocked(source, True))
        self.assertTrue(blocked(source, False))
        for opaque, original, changed in [(True, '0', '0.25'), (False, '0.25', '0')]:
            mutated = source.replace(
                f'los_footprint_hits_cell(0, 0, tx, ty, {original}, cx, cy)',
                f'los_footprint_hits_cell(0, 0, tx, ty, {changed}, cx, cy)',
                1,
            )
            self.assertEqual(blocked(mutated, opaque), opaque)

    def test_save_allows_read_only_capture_but_load_suspends(self):
        from types import SimpleNamespace
        import re
        policy = fragment(CORE.read_text(), '/datum/los_context/proc/policy_key(')
        condition = re.search(r'\((persistence_active_operation && persistence_active_operation.kind != "save")\)', policy)
        self.assertIsNotNone(condition)
        expression = condition[1].replace('&&', 'and')
        for operation, blocked in [(None, False), (SimpleNamespace(kind='save'), False),
                                   (SimpleNamespace(kind='load'), True), (SimpleNamespace(kind='restore'), True)]:
            self.assertEqual(bool(eval(expression, {'__builtins__': {}}, {'persistence_active_operation': operation})), blocked)
        # Historical unconditional gate denied saves as well; keep that witness.
        self.assertTrue(bool(SimpleNamespace(kind='save')))

    def test_facing_and_pull_key_the_policy_only_with_the_facing_cone(self):
        import re
        source = CORE.read_text()
        policy = fragment(source, '/datum/los_context/proc/policy_key(')
        self.assertIn('var/fov = config && !config.disable_fov', policy)
        self.assertIn('[fov ? body.dir : 0]', policy)
        self.assertIn('[fov ? "\\ref[body.pulling]" : null]', policy)
        self.assertNotRegex(policy, r'\|\[body\.dir\]\|')
        # Every verdict that reads facing or the pull sits behind the cone's switch,
        # so leaving them out of the key with the cone off cannot hide a change.
        decision = fragment(source, '/datum/los_context/proc/decision_snapshot(')
        lines = decision.splitlines()
        for i, line in enumerate(lines):
            if re.search(r'body\.(dir|pulling)\b', line):
                guard = '\n'.join(lines[max(0, i - 3):i + 1])
                self.assertIn('!config.disable_fov', guard, line)

    def test_production_policy_and_snapshot_contracts(self):
        source = CORE.read_text()
        capture = fragment(source, '/datum/los_context/proc/capture(')
        decision = fragment(source, '/datum/los_context/proc/decision_snapshot(')
        eligible = fragment(source, '/datum/los_context/proc/eligible(')
        policy = fragment(source, '/datum/los_context/proc/policy_key(')
        self.assertIn('A.opacity && A != body', capture)
        self.assertNotIn('A.type', capture)
        self.assertNotIn('T.type', capture)
        self.assertIn('body.step_x / 32', capture)
        self.assertIn('AM.step_x / 32', capture)
        self.assertIn('locate(cx, cy, S.eye_z)', capture)
        self.assertIn('cx - S.eye_x', capture)
        self.assertNotIn('view(', decision)
        self.assertIn('los_footprint_hits_cell(0, 0, tx, ty, 0,', fragment(source, '/proc/los_target_blocked('))
        self.assertIn('S.clear_footprints[footprint_key]', decision)
        self.assertIn('owner.eye == body', eligible)
        self.assertNotIn('is_blind', eligible)
        self.assertIn('is_blind(body)', policy)
        self.assertIn('persistence_active_operation', policy)
        self.assertIn('owner.los_presenter.retire()', source)
        self.assertIn('owner.los_presenter.invalidate()', source)


class InventoryHoverName(unittest.TestCase):
    """Widget/callback source execution; fake client, weakref and view boundaries."""
    def model(self,source=None,core_source=None):
        import html,re,weakref
        from types import SimpleNamespace as N
        root=CORE.parents[3]
        source=source or (root/'code/_onclick/hud/hover_name.dm').read_text()
        spec=importlib.util.spec_from_file_location('inventory_hover_adapter',root/'tests/save_movement/source_adapter.py')
        A=importlib.util.module_from_spec(spec);spec.loader.exec_module(A)
        class Node:
            def __init__(self,**values):vars(self).update(values)
            def __getattribute__(self,key):
                values=object.__getattribute__(self,'__dict__')
                if key=='name' and values.get('name_reads') is not None:
                    values['name_reads'].append(values.get('name'))
                return object.__getattribute__(self,key)
        class Handle:
            def __init__(self,item):self.weak=weakref.ref(item)
            def resolve(self):
                item=self.weak();return item if item and not item.deleted else None
        def atom(kind='/obj/item',**values):
            defaults=dict(type=kind,loc=None,name='item',screen_loc=None,mouse_opacity=1,alpha=255,
                invisibility=0,x=1,y=1,z=1,deleted=False,gcDestroyed=False,gc_destroyed=False,
                hover_item=lambda viewer:None)  # /obj/screen/proc/hover_item: plain HUD tiles draw no item
            defaults.update(values);return Node(**defaults)
        body=atom('/mob/living/human',see_invisible=25,HUDneed={},HUDinventory=[],slots={},s_active=None)
        C=Node(mob=body,prefs=None,screen=[],view=7,eye=body,mouse_screen_x=1,mouse_screen_y=1,mouse_screen_pixel_x=0,mouse_screen_pixel_y=0)
        # No larger view is held (mob_view.dm): the player sees all of the view.
        C.shown_view = lambda: C.view
        C.shown_view_pad = lambda: {1: 0, 2: 0}
        # Pile presentation is exercised by the native pointer fixture.
        C.item_pile_images = {}
        C.item_pile_pointer_origin = None
        C.set_item_pile_pointer = lambda target: None
        C.refresh_item_pile_images = lambda: None
        body.client=C;body.get_equipped_item=lambda slot:body.slots.get(slot)
        W=atom('/obj/screen/hover_name',parentmob=body,hover_target=None,hover_origin=None,
               hover_inventory=False,hover_screen_loc=None,hover_storage=None,maptext='',
               hover_text=None,hover_text_width=0,hover_text_height=0,maptext_width=384,maptext_height=32,screen_loc='WEST:2,NORTH:-2')
        W.update_backdrop=lambda:None  # underlay rendering is an engine boundary; the native fixture checks it
        W.hover_font_px=11;W.hover_label_px=lambda:11  # 100% HUD scale; the native fixture checks other scales
        W.hover_measured=None;W.measured=[]  # client MeasureText is an engine round trip: record the request only
        W.measure_label=lambda text,px:W.measured.append((text,px))
        body.HUDneed['hover name']=W;C.screen.append(W)
        world_visible=set();on_screen=set();readable=set();read_calls=[];parents=[]
        def allowed(user,target,operation):
            read_calls.append((user,target,operation));return target in readable or storage_visible(user,target)
        env=dict(istype=lambda x,t:bool(x and x.type.startswith(t)),ismovable=lambda x:bool(x and not x.type.startswith('/turf/')),
            typed_iter=lambda xs,t:[x for x in xs if x and x.type.startswith(t)],
            isturf=lambda x:bool(x and x.type.startswith('/turf/')),ishuman=lambda x:bool(x and x.type.startswith('/mob/living/human')),
            los_read_allowed=allowed,view=lambda v,e:world_visible,WEAKREF=Handle,
            range=lambda v,e:world_visible|on_screen,los_tree_canopy_readable=lambda x:bool(x and x.type.startswith('/obj/structure/wild/tree') and getattr(x,'opacity',0) and x.loc and x.loc.type.startswith('/turf/')),
            resolve=lambda h:h.resolve() if h else None,length=lambda x:len(x) if x else 0,
            html_encode=html.escape,copytext=lambda text,start,end:text[start-1:end-1],
            parent_call=lambda:parents.append('parent'),parent_runtime=lambda key:key=='persistence_export_frame',
            list=lambda *xs:list(xs),
            # Panel placement boundaries: DM lists are 1-based, round() floors, and
            # the styled span is client rendering (the native fixture checks its markup).
            getviewsize=lambda v:{1:2*v+1,2:2*v+1},round=lambda a:__import__('math').floor(a),
            hover_name_span=lambda text,px=11:"<span style='text'>"+text+"</span>",
            hover_name_measure_key=lambda text,px:f'{px}|{text}',hover_name_estimate_width=lambda text,px:__import__('math').floor(7*px/11*len(text)),min=min,max=max,
            hover_name_pad_x=lambda px:max(3,px//2),hover_name_pad_y=lambda px:max(1,px//5),HOVER_NAME_MAX_WIDTH=384,
            # Each read advances past the move recheck window, so every pointer
            # event here takes the full visibility check (throttling is tested
            # separately in test_same_target_moves_recheck_after_window).
            world=AdvancingClock(),HOVER_NAME_RECHECK=2,
            # Round worlds show the visible name; per-viewer names on persistent
            # worlds (recognition.dm) are covered by tests/recognition/probe.dm.
            names_masked=lambda:False,
            # How solid a thing is without the limbs that stand in for a body (the core's limb_breath.dm).
            limbs_own_alpha=lambda thing:thing.alpha)
        W.hover_checked_at=-1
        helper_source=core_source or CORE.read_text()
        helper_source=re.sub(r'(, )(/obj/[\w/]+)(?=\))', lambda m:m[1]+repr(m[2]), helper_source)
        storage_visible=A.project(helper_source,'/proc/los_storage_hover_visible','user, target',env)
        env['los_storage_hover_visible']=storage_visible
        def method(text,declaration,args,fields):
            text=declaration+'('+args+')\n'+A.extract(text,declaration)+'\n'
            text=text.replace('hover_target?.resolve()','resolve(hover_target)').replace('hover_origin?.resolve()','resolve(hover_origin)')
            text=re.sub(r'(\w+)\.resolve\((hover_target|hover_origin)\)',r'resolve(\1.\2)',text)
            text=text.replace('label?.set_target(target)','optional_set(label, target)').replace('label?.clear_target()','optional_clear(label)')
            text=text.replace('|| ..()', '|| parent_runtime(key)').replace('..()', 'parent_call()')
            text=text.replace("[html_encode(copytext(label, 1, 129))]",'" + html_encode(copytext(label, 1, 129)) + "')
            text=text.replace('object ? object.x : 0','(object.x if object else 0)').replace('object ? object.y : 0','(object.y if object else 0)')
            text=text.replace('"[tx + 1]:[x - tx * 32],[ty + 1]:[y - ty * 32]"','f"{tx + 1}:{x - tx * 32},{ty + 1}:{y - ty * 32}"')
            lines=text.split('\n');head,tail=lines[0],'\n'.join(lines[1:])
            pieces=re.split(r'("(?:[^"\\]|\\.)*")',tail)
            for i in range(0,len(pieces),2):
                pieces[i]=re.sub(r'\bsrc\b','self',pieces[i])
                for field in fields:pieces[i]=re.sub(r'(?<![\w./])'+field+r'\b','self.'+field,pieces[i])
            text=head+'\n'+''.join(pieces)
            text=re.sub(r'(?<=, )(/obj/[\w/]+)(?=\))',lambda m:repr(m[1]),text)
            return A.project(text,declaration,'self'+(', '+args if args else ''),env)
        fields=['hover_target','hover_origin','hover_storage','hover_inventory','hover_screen_loc','maptext','parentmob','clear_target',
                'inventory_slot_visible','inventory_item_visible','inventory_target_current','pointer_target','target_visible','process','hud_tile_item_visible',
                'hover_text','hover_text_width','hover_text_height','maptext_width','maptext_height','screen_loc',
                'show_label','follow_pointer','update_backdrop','hover_font_px','hover_label_px',
                'hover_measured','set_panel_size','measure_label','hover_checked_at']
        for name,args in [('clear_target',''),('inventory_slot_visible','target'),('inventory_item_visible','target'),('inventory_target_current','target'),('pointer_target','origin'),('hud_tile_item_visible','target'),
                          ('target_visible','target'),('set_target','origin'),('process',''),('persistence_runtime_var','key'),
                          ('show_label','text'),('follow_pointer',''),('set_panel_size','text_w, text_h')]:
            sig='/obj/screen/hover_name'+('/'+name if name=='process' else '/proc/'+name)
            if name=='persistence_runtime_var':sig='/obj/screen/hover_name/'+name
            if name in ('show_label','follow_pointer','set_panel_size','hud_tile_item_visible') and sig+'(' not in source:
                continue  # the frozen top-left preimage has no pointer-following panel or HUD tile items
            f=method(source,sig,args,fields);setattr(W,name,lambda *a,_f=f:_f(W,*a))
        f=method(source,'/obj/screen/hover_name/Destroy','',fields);W.destroy=lambda _f=f:_f(W)
        for name,args in [('hover_name_widget',''),('update_hover_name','target'),('clear_hover_name','')]:
            f=method(source,'/client/proc/'+name,args,['mob','hover_name_widget','prefs','set_item_pile_pointer'])
            setattr(C,name,lambda *a,_f=f:_f(C,*a))
        env.update(optional_set=lambda w,t:w.set_target(t) if w else None,optional_clear=lambda w:w.clear_target() if w else None)
        callbacks=(root/'code/modules/client/client_procs.dm').read_text()
        env['pointed_on_hill']=lambda pointed,params:pointed  # no hills on these screens
        for name,args in [('MouseEntered','object, location=None, control="map", params=""'),
                          ('MouseMove','object, location=None, control="map", params=""'),
                          ('MouseDrag','src_object, over_object, src_location=None, over_location=None, src_control="map", over_control="map", params=""')]:
            f=method(callbacks,'/client/'+name,args,['mouse_x','mouse_y','update_hover_name','UpdateMouseScreenLoc'])
            setattr(C,name,lambda *a,_f=f:_f(C,*a))
        from urllib.parse import parse_qsl
        class Parts(list):
            def __getitem__(self, index):
                return super().__getitem__(index - 1)
        def text2num(value):
            try:
                return int(value)
            except (TypeError, ValueError):
                return None
        param_reads=[]
        class Params(dict):
            __missing__=lambda self,key:None

            def __getitem__(self, key):
                param_reads.append(key)
                return super().__getitem__(key)
        env.update(params2list=lambda p:Params(parse_qsl(p, keep_blank_values=True)),
                   splittext=lambda t,d:Parts(t.split(d)), text2num=text2num, isnum=lambda n:isinstance(n,int))
        f=method(callbacks,'/client/proc/UpdateMouseScreenLoc','params',
                 ['mouse_screen_x','mouse_screen_y','mouse_screen_pixel_x','mouse_screen_pixel_y'])
        C.UpdateMouseScreenLoc=lambda params,_f=f:_f(C,params)
        f=method(source,'/client/MouseExited','object, location=None, control="map", params=""',['hover_name_widget','item_pile_pointer_origin','set_item_pile_pointer'])
        C.MouseExited=lambda *a:f(C,*a)
        def slot(item=None,slot_id=1):
            S=atom('/obj/screen/inventory',parentmob=body,slot_id=slot_id,screen_loc=f'{slot_id},1')
            body.HUDinventory.append(S);C.screen.append(S)
            if item:
                item.loc=body;item.screen_loc=S.screen_loc;C.screen.append(item);readable.add(item)
            body.slots[slot_id]=item;return S
        return N(W=W,C=C,H=body,atom=atom,slot=slot,visible=world_visible,on_screen=on_screen,readable=readable,reads=read_calls,source=source,env=env,param_reads=param_reads)

    def test_mouse_callbacks_publish_only_complete_pointer_samples(self):
        m=self.model()
        def state():
            return (m.C.mouse_screen_x,m.C.mouse_screen_y,m.C.mouse_screen_pixel_x,m.C.mouse_screen_pixel_y)
        m.C.MouseEntered(None,None,"map","screen-loc=mapwindow.map:14:20,3:5")
        self.assertEqual(state(), (14,3,20,5))
        m.C.MouseMove(None,None,"map","screen-loc=1:0,-2:8")
        self.assertEqual(state(), (1,-2,0,8))
        m.C.MouseDrag(None,None,None,None,"map","map","screen-loc=mapwindow.map:-3:8,0:0")
        self.assertEqual(state(), (-3,0,8,0))
        for invalid in ["screen-loc=9:6,bad:7","screen-loc=9:6,2:bad","screen-loc=9:6,2",
                        "screen-loc=bad:8,2:7","screen-loc=","screen-loc=0","icon-x=4"]:
            m.C.MouseMove(None,None,"map",invalid)
            self.assertEqual(state(), (-3,0,8,0), invalid)

    def test_mouse_callbacks_read_screen_loc_once_per_packet(self):
        m = self.model()
        m.C.MouseEntered(None, None, "map", "screen-loc=2:0,3:4")
        m.C.MouseMove(None, None, "map", "screen-loc=4:5,6:7")
        m.C.MouseDrag(None, None, None, None, "map", "map", "icon-x=4")
        self.assertEqual(m.param_reads, ["screen-loc"] * 3)

    def test_hover_reads_tree_canopy_hidden_from_view(self):
        m=self.model();T=m.atom('/turf/grass',name='grass')
        tree=m.atom('/obj/structure/wild/tree',name='oak tree',opacity=1,loc=T)
        m.readable.add(tree);m.on_screen.add(tree)
        m.C.MouseEntered(tree)
        self.assertIn('oak tree',m.W.maptext)
        m.on_screen.discard(tree);m.W.process()
        self.assertEqual(m.W.maptext,'')
        rock=m.atom('/obj/structure/rock',name='rock',opacity=1,loc=T)
        m.readable.add(rock);m.on_screen.add(rock)
        m.C.MouseEntered(rock)
        self.assertEqual(m.W.maptext,'')

    def test_same_target_moves_recheck_after_window(self):
        # MouseMove arrives many times a tick while aiming; each full check
        # captures the whole LOS scene. Moves over the same target only move
        # the panel until HOVER_NAME_RECHECK deciseconds pass, then recheck.
        m=self.model();I=m.atom(name='oak tree',loc=m.atom('/turf/floor'))
        m.visible.add(I);m.readable.add(I)
        clock=N(time=100);m.env['world']=clock
        m.C.mouse_screen_x,m.C.mouse_screen_pixel_x,m.C.mouse_screen_y,m.C.mouse_screen_pixel_y=5,6,8,10
        m.C.MouseEntered(I);reads=len(m.reads)
        self.assertEqual(m.W.hover_checked_at,100)
        m.C.mouse_screen_pixel_x=7;m.C.MouseMove(I)
        self.assertEqual(len(m.reads),reads)  # same tick: panel moves, no LOS read
        self.assertEqual(m.W.screen_loc,'5:17,7:3')
        clock.time=101;m.C.MouseMove(I)
        self.assertEqual(len(m.reads),reads)
        m.readable.discard(I);clock.time=102;m.C.MouseMove(I)
        self.assertEqual(len(m.reads),reads+1)  # window over: full recheck
        self.assertEqual(m.W.maptext,'')
        # A new target always takes the full check at once.
        J=m.atom(name='rock',loc=m.atom('/turf/floor'));m.visible.add(J);m.readable.add(J)
        m.C.MouseEntered(J);self.assertIn('rock',m.W.maptext)
        clock.time=50;m.C.MouseMove(J)  # a clock behind the check never skips it
        self.assertEqual(m.W.hover_checked_at,50)

    def test_panel_follows_pointer_and_only_moves_on_an_unchanged_target(self):
        # view 7 is 15 tiles: a 480px map. Tooltip offset is (+10, -20). The
        # panel is the maptext box (text centred in it) plus a 1px border, so
        # its estimated size is the text estimate plus padding and border.
        m=self.model();I=m.atom(name='oak tree',loc=m.atom('/turf/floor'))
        m.visible.add(I);m.readable.add(I)
        def pointer(tx,px,ty,py):
            m.C.mouse_screen_x,m.C.mouse_screen_pixel_x,m.C.mouse_screen_y,m.C.mouse_screen_pixel_y=tx,px,ty,py
        pointer(5,6,8,10);m.C.MouseEntered(I)
        self.assertEqual(m.W.maptext,"<span style='text'>oak tree</span>")
        self.assertEqual(m.W.hover_text,'oak tree')
        # 8 chars * 7px = 56 + 2*5 padding = 66 wide, 14 + 2*2 = 18 high; +2 border
        self.assertEqual((m.W.maptext_width,m.W.maptext_height),(66,18))
        self.assertEqual((m.W.hover_text_width,m.W.hover_text_height),(68,20))
        self.assertEqual(m.W.measured,[('oak tree',11)])  # the client is asked for the real size
        # mouse at (134, 234): box left 144 -> tile 5 px 16; panel top 214, box bottom 214-20+1=195 -> tile 7 px 3
        self.assertEqual(m.W.screen_loc,'5:16,7:3')
        maptext=m.W.maptext;reads=len(m.reads)
        pointer(5,7,8,10);m.C.MouseMove(I)
        self.assertEqual(m.W.screen_loc,'5:17,7:3')
        self.assertIs(m.W.maptext,maptext)  # same target: no label rebuild
        self.assertEqual(len(m.reads),reads+1)  # but visibility is still re-read
        self.assertEqual(m.W.measured,[('oak tree',11)])
        self.assertIs(m.W.hover_target.resolve(),I)
        pointer(15,20,8,10);m.C.MouseMove(I)  # right edge: 468+10 clamps so the border ends at 480
        self.assertEqual(m.W.screen_loc,'13:29,7:3')
        pointer(5,6,1,0);m.C.MouseMove(I)  # bottom: flips above the pointer, panel 8..28
        self.assertEqual(m.W.screen_loc,'5:16,1:9')
        pointer(5,6,2,12);m.C.MouseMove(I)  # 44-20=24 still fits the 20px panel below
        self.assertEqual(m.W.screen_loc,'5:16,1:5')
        m.C.view=5;pointer(11,20,8,10);m.C.MouseMove(I)  # a smaller live view clamps earlier: 352-68+1
        self.assertEqual(m.W.screen_loc,'9:29,7:3')
        # Oversized art can report a pointer outside the 352px view. The whole
        # panel must stay inside it, or the client grows the map and drags it.
        pointer(13,5,13,5);m.C.MouseMove(I)  # (389, 389): clamped to (351, 351)
        self.assertEqual(m.W.screen_loc,'9:29,10:24')  # box bottom 331-20+1=312, top edge 331 <= 352
        pointer(-1,0,-1,0);m.C.MouseMove(I)  # below/left of the view: clamped to (0, 0)
        self.assertEqual(m.W.screen_loc,'1:10,1:9')
        # A measured size replaces the estimate for that text and size.
        class Assoc(dict):
            __missing__=lambda self,key:None  # a missing DM associative key reads null
        m.W.hover_measured=Assoc({'11|oak tree':{1:50,2:13}});m.W.hover_text=None;m.W.process()  # DM lists are 1-based
        self.assertEqual((m.W.maptext_width,m.W.maptext_height),(60,18))
        self.assertEqual(m.W.measured,[('oak tree',11)])
        # A long encoded name wraps: three estimated lines at the maximum width.
        long_item=m.atom(name='x'*120,loc=m.atom('/turf/floor'));m.visible.add(long_item);m.readable.add(long_item)
        m.C.MouseEntered(long_item)
        self.assertEqual((m.W.maptext_width,m.W.maptext_height),(384,46))
        self.assertEqual(m.W.hover_text,'x'*120)
        m.C.MouseExited(long_item)
        self.assertEqual((m.W.maptext,m.W.hover_text,m.W.hover_text_width,m.W.hover_text_height),('',None,0,0))

    def test_same_target_refresh_still_clears_a_target_that_became_unreadable(self):
        m=self.model();I=m.atom(name='oak tree',loc=m.atom('/turf/floor'))
        m.visible.add(I);m.readable.add(I);m.C.MouseEntered(I);self.assertTrue(m.W.maptext)
        m.readable.remove(I);m.C.MouseMove(I)
        self.assertEqual(m.W.maptext,'');self.assertIsNone(m.W.hover_target)
        m.readable.add(I);m.C.MouseMove(I);self.assertTrue(m.W.maptext)
        slot_item=m.atom(name='pouch');S=m.slot(slot_item);m.C.MouseEntered(S);self.assertTrue(m.W.hover_inventory)
        slot_item.screen_loc='9,9';S.screen_loc='9,9';m.C.MouseMove(S)  # moved slot: full re-entry, not a stale refresh
        self.assertTrue(m.W.maptext);self.assertEqual(m.W.hover_screen_loc,'9,9')

    def storage_view(self, m, name='visible <storage item>'):
        S=m.atom('/obj/item/weapon/storage',is_seeing=[m.H],contents=[])
        I=m.atom(name=name,loc=S,screen_loc='6:16,2:16')
        S.contents.append(I);m.H.s_active=S;m.C.screen.append(I)
        return S,I

    def test_open_storage_hover_enter_move_drag_and_close(self):
        for callback in ['MouseEntered','MouseMove','MouseDrag']:
            m=self.model();S,I=self.storage_view(m)
            if callback=='MouseDrag':m.C.MouseDrag(None,I)
            else:getattr(m.C,callback)(I)
            self.assertIn('visible &lt;storage item&gt;',m.W.maptext)
            self.assertIs(m.W.hover_storage.resolve(),S)
            self.assertTrue(m.W.hover_inventory)
            m.H.s_active=None;m.W.process()
            self.assertEqual(m.W.maptext,'')
            self.assertIsNone(m.W.hover_target)

    def test_unowned_stale_or_undisplayed_storage_never_reads_name(self):
        for revoke in ['closed','wrong-viewer','not-member','no-screen','no-location','foreign-container','deleted-storage','deleted-item','other-body','no-client']:
            with self.subTest(revoke=revoke):
                m=self.model();S,I=self.storage_view(m);names=[];I.name_reads=names
                if revoke=='closed':m.H.s_active=None
                if revoke=='wrong-viewer':S.is_seeing=[]
                if revoke=='not-member':S.contents=[]
                if revoke=='no-screen':m.C.screen.remove(I)
                if revoke=='no-location':I.screen_loc=None
                if revoke=='foreign-container':I.loc=m.atom('/obj/item/weapon/storage')
                if revoke=='deleted-storage':S.gc_destroyed=True
                if revoke=='deleted-item':I.gc_destroyed=True
                if revoke=='other-body':m.C.mob=m.atom('/mob/living/human')
                if revoke=='no-client':m.H.client=None
                m.W.set_target(I)
                self.assertEqual(names,[])
                self.assertEqual(m.W.maptext,'')

    def test_stationary_storage_hover_revalidates_item_container_and_screen(self):
        for revoke in ['closed','viewer-removed','item-moved','screen-moved','removed-screen','different-storage']:
            with self.subTest(revoke=revoke):
                m=self.model();S,I=self.storage_view(m);m.C.MouseEntered(I)
                self.assertTrue(m.W.maptext)
                if revoke=='closed':m.H.s_active=None
                if revoke=='viewer-removed':S.is_seeing=[]
                if revoke=='item-moved':I.loc=m.atom('/turf/floor')
                if revoke=='screen-moved':I.screen_loc='9,9'
                if revoke=='removed-screen':m.C.screen.remove(I)
                if revoke=='different-storage':
                    T=m.atom('/obj/item/weapon/storage',is_seeing=[m.H],contents=[I]);I.loc=T;m.H.s_active=T
                m.W.process();self.assertEqual(m.W.maptext,'')
                self.assertIsNone(m.W.hover_target)

    def test_storage_authority_omissions_are_observable(self):
        source=CORE.read_text()
        for old, new, revoke in [
            ('!(user in S.is_seeing)', 'FALSE', 'viewer'),
            ('!(target in S.contents)', 'FALSE', 'contents'),
            ('(I in C.screen)', 'TRUE', 'screen'),
        ]:
            self.assertEqual(source.count(old),1)
            m=self.model(core_source=source.replace(old,new,1));S,I=self.storage_view(m)
            if revoke=='viewer':S.is_seeing=[]
            if revoke=='contents':S.contents=[]
            if revoke=='screen':
                # Exercise the shared admission directly; the widget has an
                # independent screen guard and must continue to deny this hit.
                m.C.screen.remove(I)
                self.assertTrue(m.env['los_storage_hover_visible'](m.H,I))
                m.W.set_target(I);self.assertEqual(m.W.maptext,'')
                continue
            m.W.set_target(I)
            self.assertTrue(m.W.maptext, revoke)

    def test_omitting_storage_admission_reproduces_missing_name(self):
        source=(CORE.parents[3]/'code/_onclick/hud/hover_name.dm').read_text()
        gate='\tif(los_storage_hover_visible(parentmob, I))\n\t\treturn TRUE\n'
        self.assertEqual(source.count(gate),1)
        m=self.model(source.replace(gate,'',1));S,I=self.storage_view(m)
        m.C.MouseEntered(I)
        self.assertEqual(m.W.maptext,'')
        self.assertIsNone(m.W.hover_target)

    def test_storage_identity_omission_keeps_stale_label(self):
        source=(CORE.parents[3]/'code/_onclick/hud/hover_name.dm').read_text()
        original='if (hover_storage.resolve() != I.loc)'
        self.assertEqual(source.count(original),1)
        m=self.model(source.replace(original,'if (FALSE)',1));S,I=self.storage_view(m)
        m.C.MouseEntered(I);self.assertTrue(m.W.maptext)
        T=m.atom('/obj/item/weapon/storage',is_seeing=[m.H],contents=[I]);I.loc=T;m.H.s_active=T
        m.W.process();self.assertTrue(m.W.maptext)

    def test_hover_fixture_adapters_bind_helper_and_preserve_controls(self):
        import ast,json
        root=CORE.parents[3];fixture=root/'tests/hover_name'
        direct=(fixture/'run.py').read_text();save=(fixture/'run-weakref-save.py').read_text()
        ast.parse(direct);ast.parse(save)
        version=json.loads((root/'tools/byond/version.json').read_text())['version']
        self.assertEqual(version,'516.1694')
        for runner in [direct,save]:
            self.assertIn('los_storage_hover_visible(',runner)
            self.assertIn("'tools/byond/version.json'",runner)
            self.assertIn('0 errors, 0 warnings',runner)
            self.assertIn("replace('user.client', 'user.hover_client')",runner)
        for control in ['identity','exit','stale','parent','storage-viewer','storage-origin']:
            self.assertIn(control,direct)
        probe=(fixture/'fixture.dm').read_text()
        for assertion in ['open storage item hover','closed storage view clears hover','storage replacement clears hover']:
            self.assertIn(assertion,probe)
        self.assertIn('/proc/los_read_allowed',probe)

    def decision_model(self, m, core_source=None):
        import re
        source=core_source or CORE.read_text()
        spec=importlib.util.spec_from_file_location('los_decision_adapter',CORE.parents[3]/'tests/save_movement/source_adapter.py')
        adapter=importlib.util.module_from_spec(spec);spec.loader.exec_module(adapter)
        text='/datum/los_context/proc/decision(mob/user, atom/target, operation)\n'+adapter.extract(source,'/datum/los_context/proc/decision')+'\n'
        pieces=re.split(r'("(?:[^"\\]|\\.)*")',text)
        for i in range(0,len(pieces),2):
            pieces[i]=re.sub(r'\bsrc\b','self',pieces[i])
            for field in ['retired','owner','body','capture','decision_snapshot']:
                pieces[i]=re.sub(r'(?<![\w./])'+field+r'\b','self.'+field,pieces[i])
        text=''.join(pieces)
        env=dict(m.env,LOS_DENY=0,LOS_SELF=4,LOS_OWN_SLOT=3)
        projected=adapter.project(text,'/datum/los_context/proc/decision','self, user, target, operation',env)
        captures=[]
        ctx=type('Ctx',(),{})()
        ctx.retired=False;ctx.owner=m.C;ctx.body=m.H
        ctx.capture=lambda *args:captures.append('capture') or 'snapshot'
        ctx.decision_snapshot=lambda target,S,operation:0
        m.C.los_context=ctx
        return (lambda user,target,operation:projected(ctx,user,target,operation)),captures

    def test_open_storage_item_is_examinable(self):
        # Shift-click examine of an item in an open backpack used to be denied:
        # its loc is the storage, so geometry never admits it.
        m=self.model();S,I=self.storage_view(m);decision,captures=self.decision_model(m)
        self.assertEqual(decision(m.H,I,'examine'),3)
        self.assertEqual(decision(m.H,I,'hover'),3)
        self.assertEqual(captures,[])
        m.H.s_active=None
        self.assertEqual(decision(m.H,I,'examine'),0)
        self.assertEqual(captures,['capture'])
        hover_only=CORE.read_text().replace('\tif (los_storage_hover_visible(user, target))','\tif (operation == "hover" && los_storage_hover_visible(user, target))',1)
        m=self.model();S,I=self.storage_view(m);decision,_=self.decision_model(m,hover_only)
        self.assertEqual(decision(m.H,I,'examine'),0)

    def test_examining_storage_contents_is_not_broadcast(self):
        # Storage admission makes contents examinable; bystanders cannot see
        # inside the container, so only the examiner gets the "look" line.
        examine=fragment((CORE.parents[3]/'code/game/atoms.dm').read_text(),'/atom/proc/examine(')
        guard='if (istype(loc, /obj/item/weapon/storage))'
        self.assertIn(guard,examine)
        private=examine[examine.index(guard):examine.index('else',examine.index(guard))]
        self.assertNotIn('visible_message',private)
        self.assertIn('to_chat(user',private)
        self.assertLess(examine.index(guard),examine.index('user.visible_message('))

    def test_storage_los_admission_keeps_context_guards(self):
        source=CORE.read_text();decision=fragment(source,'/datum/los_context/proc/decision(')
        self.assertIn('if (los_storage_hover_visible(user, target))',decision)
        self.assertLess(decision.index('owner.los_context != src'),decision.index('los_storage_hover_visible(user, target)'))
        self.assertLess(decision.index('target.gcDestroyed'),decision.index('los_storage_hover_visible(user, target)'))
        self.assertIn('hover_storage',fragment((CORE.parents[3]/'code/_onclick/hud/hover_name.dm').read_text(),'/obj/screen/hover_name/persistence_runtime_var('))

    def test_entry_and_each_later_refresh_obtain_one_fresh_visibility_read(self):
        for mode in ['world','owned-item','slot-art']:
            with self.subTest(mode=mode):
                m=self.model();names=[]
                I=m.atom(name='visible <item>',name_reads=names,loc=m.atom('/turf/floor'))
                origin=I
                if mode=='world':m.visible.add(I);m.readable.add(I)
                else:
                    S=m.slot(I)
                    if mode=='slot-art':origin=S
                m.C.MouseEntered(origin)
                self.assertTrue(m.W.maptext)
                self.assertEqual(m.reads,[(m.H,I,'hover')])
                self.assertEqual(names,['visible <item>'])
                m.W.process()
                self.assertEqual(len(m.reads),2)
                m.readable.remove(I);names.clear()
                m.W.process()
                self.assertEqual(len(m.reads),3)
                self.assertEqual(names,[])
                self.assertEqual(m.W.maptext,'')
                self.assertIsNone(m.W.hover_target)

    def test_entry_outcomes_and_name_reads_match_frozen_preimage(self):
        before=(Path(__file__).with_name('fixtures')/'hover_entry_before.txt').read_text()
        after=(CORE.parents[3]/'code/_onclick/hud/hover_name.dm').read_text()
        def observe(source,case):
            m=self.model(source);names=[];masked=[]
            I=m.atom(name='raw <name>',name_reads=names,loc=m.atom('/turf/floor'))
            origin=I;m.visible.add(I);m.readable.add(I)
            if case in ['owned-item','slot-art','hidden-slot','foreign-slot','replaced-item']:
                S=m.slot(I)
                if case in ['slot-art','hidden-slot','foreign-slot']:origin=S
                if case=='hidden-slot':S.alpha=0
                if case=='foreign-slot':S.parentmob=m.atom('/mob/living/human')
                if case=='replaced-item':m.H.slots[S.slot_id]=m.atom()
            if case=='los-denied':m.readable.remove(I)
            if case=='outside-native-view':m.visible.remove(I)
            if case=='alpha-zero':I.alpha=0
            if case=='no-mouse':I.mouse_opacity=0
            if case=='invisible':I.invisibility=99
            if case=='deleted':I.deleted=True
            if case=='empty-name':I.name=''
            if case=='screen-object':I.type='/obj/screen/close'
            if case=='null-target':origin=None
            if case=='missing-parent':m.W.parentmob=None
            if case=='missing-client':m.H.client=None
            if case=='foreign-body':m.C.mob=m.atom('/mob/living/human')
            if case=='replaced-widget':m.H.HUDneed['hover name']=object()
            if case=='removed-widget':m.C.screen.remove(m.W)
            if case=='masked-human':
                I.type='/mob/living/human';I.real_name='private real name'
                I.get_visible_name=lambda:masked.append('read') or 'Unknown'
            if case in ['foreign-body','replaced-widget']:
                # Exercise a stale widget directly; the client's current widget
                # route belongs to the replacement body/HUD instead.
                m.W.set_target(origin)
            else:
                m.C.MouseEntered(origin)
            target=m.W.hover_target.resolve() if m.W.hover_target else None
            pointer=m.W.hover_origin.resolve() if m.W.hover_origin else None
            # The panel markup and padding changed; the disclosed text must not.
            shown=re.sub(r'<[^>]*>|&nbsp;','',m.W.maptext)
            return (shown,m.W.hover_inventory,m.W.hover_screen_loc,
                    target is I,pointer is origin and pointer is not None,names,masked)
        for case in ['world','owned-item','slot-art','hidden-slot','foreign-slot','replaced-item',
                     'los-denied','outside-native-view','alpha-zero','no-mouse','invisible','deleted',
                     'empty-name','screen-object','null-target','missing-parent','missing-client',
                     'foreign-body','replaced-widget','removed-widget','masked-human']:
            with self.subTest(case=case):
                self.assertEqual(observe(after,case),observe(before,case))

    def test_metadata_setup_cannot_reuse_an_earlier_visibility_authorization(self):
        # A deliberately adversarial weakref boundary changes admission during
        # setup. The later process check must deny before even reading a name.
        for change in ['los','alpha','body','widget','deleted']:
            with self.subTest(change=change):
                m=self.model();names=[]
                I=m.atom(name='private name',name_reads=names,loc=m.atom('/turf/floor'))
                m.visible.add(I);m.readable.add(I)
                original=m.env['WEAKREF']
                def revoke(target):
                    if change=='los':m.readable.discard(I)
                    if change=='alpha':I.alpha=0
                    if change=='body':m.C.mob=m.atom('/mob/living/human')
                    if change=='widget':m.H.HUDneed['hover name']=object()
                    if change=='deleted':I.deleted=True
                    return original(target)
                m.env['WEAKREF']=revoke
                m.C.MouseEntered(I)
                self.assertEqual(names,[])
                self.assertEqual(m.W.maptext,'')
                self.assertIsNone(m.W.hover_target)
                self.assertIsNone(m.W.hover_origin)

    def test_populated_label_is_cleared_before_a_denied_or_deleted_replacement(self):
        for kind in ['denied','deleted']:
            with self.subTest(kind=kind):
                m=self.model();old=m.atom(name='previous held item');slot=m.slot(old)
                m.C.MouseEntered(slot)
                self.assertTrue(m.W.maptext)
                self.assertTrue(m.W.hover_inventory)
                self.assertIsNotNone(m.W.hover_screen_loc)
                self.assertIs(m.W.hover_target.resolve(),old)
                names=[]
                target=m.atom(name='new private name',name_reads=names,loc=m.atom('/turf/floor'))
                m.visible.add(target)
                if kind=='deleted':m.readable.add(target);target.deleted=True
                m.C.MouseEntered(target)
                self.assertEqual(names,[])
                self.assertEqual(m.W.maptext,'')
                self.assertIsNone(m.W.hover_target)
                self.assertIsNone(m.W.hover_origin)
                self.assertFalse(m.W.hover_inventory)
                self.assertIsNone(m.W.hover_screen_loc)

    def test_omitting_process_fresh_visibility_is_an_observable_privacy_defect(self):
        source=(CORE.parents[3]/'code/_onclick/hud/hover_name.dm').read_text()
        guard='|| !target_visible(target)'
        self.assertEqual(source.count(guard),1)
        m=self.model(source.replace(guard,'|| FALSE',1));names=[]
        I=m.atom(name='private name',name_reads=names,loc=m.atom('/turf/floor'))
        m.visible.add(I)  # Native delivery alone must not authorize the read.
        m.C.MouseEntered(I)
        self.assertEqual(m.reads,[])
        self.assertEqual(names,['private name'])
        self.assertIn('private name',m.W.maptext)

    def test_displayed_owned_slot_routes_actual_item_and_matching_pointer_exit(self):
        m=self.model();I=m.atom(name='<rifle & sling>');S=m.slot(I)
        m.C.MouseEntered(S)
        self.assertIs(m.W.hover_target.resolve(),I);self.assertIs(m.W.hover_origin.resolve(),S)
        self.assertIn('&lt;rifle &amp; sling&gt;',m.W.maptext)
        self.assertTrue(all(t is I for _,t,_ in m.reads))
        m.C.MouseExited(S);self.assertEqual(m.W.maptext,'')
        m.C.MouseEntered(I);m.C.MouseEntered(S);m.C.MouseExited(I)
        self.assertTrue(m.W.maptext)  # Late item exit cannot erase new slot enter.
        m.C.MouseEntered(I);m.C.MouseExited(S);self.assertTrue(m.W.maptext)
        m.C.MouseExited(I);self.assertFalse(m.W.hover_target)
        m.C.MouseMove(S);self.assertTrue(m.W.maptext)
        m.C.MouseDrag(None,S);self.assertTrue(m.W.maptext)
        m.C.MouseMove(None);self.assertEqual(m.W.maptext,'')

    def test_inventory_removal_clears_even_if_item_is_now_visible_world_content(self):
        for via_slot in [False,True]:
            m=self.model();I=m.atom(name='held rifle');S=m.slot(I)
            m.C.MouseEntered(S if via_slot else I);self.assertTrue(m.W.maptext)
            I.loc=m.atom('/turf/floor');I.screen_loc=None;m.C.screen.remove(I);m.visible.add(I)
            m.W.process();self.assertEqual(m.W.maptext,'')
            m=self.model();I=m.atom();S=m.slot(I);m.C.MouseEntered(S if via_slot else I)
            I.screen_loc='9,9';S.screen_loc=I.screen_loc;m.W.process();self.assertEqual(m.W.maptext,'')
        for mutate in ['removed-slot','replaced-item','item-hidden','item-alpha','item-deleted','ui-rebuild','ui-removed','body-change','client-gone']:
            m=self.model();I=m.atom();S=m.slot(I);m.C.MouseEntered(S)
            if mutate=='removed-slot':m.H.HUDinventory.remove(S)
            if mutate=='replaced-item':m.H.slots[S.slot_id]=m.atom()
            if mutate=='item-hidden':I.invisibility=99
            if mutate=='item-alpha':I.alpha=0
            if mutate=='item-deleted':I.deleted=True
            if mutate=='ui-rebuild':m.H.HUDneed['hover name']=object()
            if mutate=='ui-removed':m.C.screen.remove(m.W)
            if mutate=='body-change':m.C.mob=m.atom('/mob/living/human')
            if mutate=='client-gone':m.H.client=None
            m.W.process();self.assertEqual(m.W.maptext,'',mutate)

    def test_foreign_hidden_undisplayed_or_mismatched_slots_do_not_disclose_names(self):
        for mutate in ['foreign-owner','foreign-item','container-item','not-displayed','no-screen-loc','wrong-location','slot-hidden','slot-alpha','slot-not-displayed','unregistered-slot','empty-slot']:
            m=self.model();I=m.atom(name='private item');S=m.slot(I)
            if mutate=='foreign-owner':S.parentmob=m.atom('/mob/living/human')
            if mutate=='foreign-item':I.loc=m.atom('/mob/living/human')
            if mutate=='container-item':I.loc=m.atom('/obj/item/storage')
            if mutate=='not-displayed':m.C.screen.remove(I)
            if mutate=='no-screen-loc':I.screen_loc=None
            if mutate=='wrong-location':I.screen_loc='9,9'
            if mutate=='slot-hidden':S.invisibility=99
            if mutate=='slot-alpha':S.alpha=0
            if mutate=='slot-not-displayed':m.C.screen.remove(S)
            if mutate=='unregistered-slot':m.H.HUDinventory.remove(S)
            if mutate=='empty-slot':m.H.slots[S.slot_id]=None
            m.C.MouseEntered(S);self.assertEqual(m.W.maptext,'',mutate)
        m=self.model();S=m.slot();S.master=m.atom(name='unrelated master')
        m.C.MouseEntered(S);self.assertEqual(m.W.maptext,'')

    def test_world_los_public_names_runtime_exclusions_and_destroy_are_preserved(self):
        m=self.model();world=m.atom(name='world item',loc=m.atom('/turf/floor'))
        m.visible.add(world);m.C.MouseEntered(world);self.assertEqual(m.W.maptext,'')
        m.readable.add(world);m.C.MouseEntered(world);self.assertTrue(m.W.maptext)
        m.readable.remove(world);m.W.process();self.assertEqual(m.W.maptext,'')
        human=m.atom('/mob/living/human',name='Secret identity',loc=m.atom('/turf/floor'),get_visible_name=lambda:'Unknown')
        m.visible.add(human);m.readable.add(human);m.C.MouseEntered(human)
        self.assertIn('Unknown',m.W.maptext);self.assertNotIn('Secret',m.W.maptext)
        for key in ['hover_target','hover_origin','hover_inventory','hover_screen_loc','hover_text','hover_text_width','hover_text_height','parentmob','maptext','persistence_export_frame']:
            self.assertTrue(m.W.persistence_runtime_var(key),key)
        self.assertFalse(m.W.persistence_runtime_var('durable_example'))
        m.W.destroy();self.assertEqual(m.W.maptext,'');self.assertIsNone(m.W.parentmob)

    def test_direct_item_hit_and_stationary_refresh_require_current_visible_equipped_slot(self):
        def mutate(m,I,S,kind):
            if kind=='slot-hidden':S.invisibility=99
            if kind=='slot-transparent':S.alpha=0
            if kind=='slot-inert':S.mouse_opacity=0
            if kind=='slot-empty-position':S.screen_loc=None
            if kind=='slot-removed':m.C.screen.remove(S)
            if kind=='unregistered':m.H.HUDinventory.remove(S)
            if kind=='foreign-slot':S.parentmob=m.atom('/mob/living/human')
            if kind=='equipment-replaced':m.H.slots[S.slot_id]=m.atom()
            if kind=='position-mismatch':S.screen_loc='9,9'
        kinds=['slot-hidden','slot-transparent','slot-inert','slot-empty-position',
               'slot-removed','unregistered','foreign-slot','equipment-replaced','position-mismatch']
        for kind in kinds:
            for during_hover in [False,True]:
                with self.subTest(kind=kind,during_hover=during_hover):
                    m=self.model();I=m.atom(name='pouch contents');S=m.slot(I)
                    if during_hover:
                        m.C.MouseEntered(I);self.assertTrue(m.W.maptext)
                    mutate(m,I,S,kind)
                    self.assertIs(I.loc,m.H);self.assertIn(I,m.C.screen);self.assertTrue(I.screen_loc)
                    if during_hover:m.W.process()
                    else:m.C.MouseEntered(I)
                    self.assertEqual(m.W.maptext,'')
        source=self.model().source
        start=source.index('\t// A stale displayed item')
        end=source.index('\n/obj/screen/hover_name/proc/inventory_target_current',start)
        old=source[:start]+'\treturn TRUE\n'+source[end:]
        m=self.model(old);I=m.atom(name='stale pouch');S=m.slot(I);S.invisibility=99
        m.C.MouseEntered(I);self.assertTrue(m.W.maptext)
        m=self.model(old);I=m.atom();S=m.slot(I);m.C.MouseEntered(I)
        S.invisibility=99;m.W.process();self.assertTrue(m.W.maptext)

    def test_named_omissions_reproduce_slot_routing_and_stale_pointer_regressions(self):
        source=self.model().source
        mutant=source.replace('var/atom/target = pointer_target(origin)','var/atom/target = origin',1)
        m=self.model(mutant);I=m.atom();S=m.slot(I);m.C.MouseEntered(S)
        self.assertEqual(m.W.maptext,'')
        mutant=source.replace('label.hover_origin?.resolve() == object','label.hover_target?.resolve() == object',1)
        m=self.model(mutant);I=m.atom();S=m.slot(I);m.C.MouseEntered(S);m.C.MouseExited(S)
        self.assertTrue(m.W.maptext)
        mutant=source.replace('(hover_inventory && !inventory_target_current(target)) || ','',1)
        m=self.model(mutant);I=m.atom();S=m.slot(I);m.C.MouseEntered(I)
        I.loc=m.atom('/turf/floor');I.screen_loc=None;m.C.screen.remove(I);m.visible.add(I)
        m.W.process();self.assertTrue(m.W.maptext)
        mutant=source.replace('(hover_inventory && !inventory_target_current(target))','(hover_inventory && !inventory_item_visible(target))',1)
        m=self.model(mutant);I=m.atom();S=m.slot(I);m.C.MouseEntered(I)
        I.screen_loc='9,9';S.screen_loc=I.screen_loc;m.W.process();self.assertTrue(m.W.maptext)


class BlockingTreeSurface(unittest.TestCase):
    """Actual DM arithmetic/control flow with Python list/storage adapters only."""
    def model(self, source=None):
        import re, math
        from types import SimpleNamespace as N
        from collections import defaultdict
        source = source or CORE.read_text()
        spec=importlib.util.spec_from_file_location('surface_adapter',CORE.parents[3]/'tests/save_movement/source_adapter.py')
        adapter=importlib.util.module_from_spec(spec);spec.loader.exec_module(adapter)
        class Atom(N):
            __eq__=object.__eq__
            __hash__=object.__hash__
        class Cells(_offline.DMList):
            def __iadd__(self,value):
                self.extend(value) if isinstance(value,list) else self.append(value)
                return self
        env=projected_geometry(source)
        _offline.project(source,'/proc/los_surface_shadow(',env)
        _offline.project(source,'/proc/los_target_blocked(',env)
        for name in ['los_bucket_index','los_bucket_lower','los_bucket_upper']:
            env['round']=math.floor;_offline.project(source,'/proc/'+name+'(',env)
        env.update(typed_iter=lambda xs,kind:xs if xs is not None else [], list=lambda *xs:Cells(xs),owner_map=lambda:defaultdict(lambda:None),
            inclusive_range=lambda lo,hi:range(int(lo),int(hi)+1),bin_key=lambda x,y:f'{x},{y}',
            unit_starts=lambda lo,hi:[lo+i for i in range(max(0,math.ceil(hi-lo)))],
            new_bounds=lambda:N(cells=None),new_surface=lambda:N(),
            isnull=lambda x:x is None, ismovable=lambda x:x.type.startswith('/obj/'),
            isturf=lambda x:x.type.startswith('/turf/'),ishuman=lambda x:x.type.startswith('/mob/'),
            istype=lambda x,t:x.type.startswith(t),config=None,
            root_tree_family=lambda x:x.type.startswith(('/obj/structure/wild/tree','/obj/structure/wild/jungle','/obj/structure/wild/palm')),
            LOS_DENY=0,LOS_WORLD=1,LOS_SURFACE=2,LOS_SELF=4,id=id)
        snapshot=N(blockers=Cells(),blocker_bins=None,tree_bounds=None,presentation=True,eye_x=0,eye_y=0,eye_z=1,
                   radius_x=15,radius_y=15,revision=1,policy='fresh',clear_footprints=defaultdict(lambda:None),blocking_tiles=None)
        def method(name,args,fields):
            declaration='/datum/los_snapshot/proc/'+name
            text=fragment(source,declaration+'(')
            head,body=text.split('\n',1)
            for field in fields:
                body=re.sub(r'(?<![\w./])'+field+r'\b','self.'+field,body)
            body=re.sub(r'for \(var/(b[xy]) in (min_[xy]) to ([^)]+)\)', r'for (var/\1 in inclusive_range(\2, \3))', body)
            body=body.replace('"[bx],[by]"','bin_key(bx, by)')
            body=body.replace('self.tree_bounds = list()','self.tree_bounds = owner_map()')
            body=body.replace('var/datum/los_tree_bounds/R = new','var/datum/los_tree_bounds/R = new_bounds()')
            body=body.replace('var/datum/los_surface_cell/C = new','var/datum/los_surface_cell/C = new_surface()')
            body=body.replace('for (var/cell_left = left, cell_left < right, cell_left++)','for (var/cell_left in unit_starts(left, right))')
            body=body.replace('for (var/cell_bottom = bottom, cell_bottom < top, cell_bottom++)','for (var/cell_bottom in unit_starts(bottom, top))')
            body=_offline.project_neighbour_ranges(body)
            body=body.replace('self.blocking_tiles = list()','self.blocking_tiles = owner_map()')
            body=body.replace('"[B.tile_x],[B.tile_y]"','bin_key(B.tile_x, B.tile_y)').replace('"[nx],[ny]"','bin_key(nx, ny)')
            body=body.replace('"0|[nx],[ny]|[nx],[ny]"','(0, nx, ny, nx, ny)')
            f=adapter.project(head+'\n'+body,declaration,'self, '+args,env)
            setattr(snapshot,name,lambda *a:f(snapshot,*a))
        # Bins are built on demand in game; this model presets them directly.
        snapshot.ensure_blocker_bins=lambda:snapshot.blocker_bins
        method('surface_blockers','tx, ty',['blocker_bins','blockers','ensure_blocker_bins'])
        method('surface_edge_visible','face, edge_low, edge_high, axis, direction, tile_x, tile_y, target, candidates',[])
        method('capture_tree_bounds','A',['tree_bounds','eye_x','eye_y'])
        method('owned_surface_cells','target',['tree_bounds','radius_x','radius_y'])
        method('tree_surface_visible','target, tx, ty, tile_x, tile_y',['owned_surface_cells','surface_blockers','surface_edge_visible','radius_x','radius_y'])
        method('opaque_borders_visible','target_tile_x, target_tile_y',['blocking_tiles','blockers','radius_x','radius_y','clear_footprints','blocks_target'])
        _offline.project(source,'/proc/los_own_tree(',env)
        # Every fixture body stands on the ground (a cellar viewer captures no blockers).
        env['los_body_underground']=lambda M:False
        # Nobody here rides a hull under way.
        env['los_deck']=lambda M:None
        snapshot.deck=None
        env['los_upstairs_storey']=lambda M:0
        env['los_under_own_floor']=lambda M,T:False
        env['los_up_tree']=lambda M:getattr(M,'up_tree',False)
        env['los_dancing']=lambda M:getattr(M,'dancing',False)
        env['los_open_doorway']=lambda A,storey=0:getattr(A,'doorway',False)
        env['los_on_vehicle_deck']=lambda M:getattr(M,'on_deck',False)
        snapshot.blocks_target=lambda tx,ty,tile_x,tile_y,opaque:any(env['los_target_blocked'](tx,ty,b.cell_x,b.cell_y,tile_x,tile_y,b.tile_x,b.tile_y,opaque) for b in snapshot.blockers)
        own_turf=Atom(type='/turf/floor',x=10,y=10,z=1,contents=[])
        body=N(type='/mob/living/human',see_invisible=25,x=10,y=10,z=1,loc=own_turf)
        context=N(body=body,revision=1,policy_key=lambda:'fresh',verified_snapshot=None,verified_snapshot_time=-1)
        text=fragment(source,'/datum/los_context/proc/decision_snapshot(')
        declaration,body_text=text.split('\n',1)
        for field in ['body','revision','policy_key','verified_snapshot_time','verified_snapshot']:
            body_text=re.sub(r'(?<![\w./])'+field+r'\b','self.'+field,body_text)
        body_text=body_text.replace('/mob/living/human',repr('/mob/living/human'))
        body_text=body_text.replace('target.opacity ? LOS_SURFACE : LOS_WORLD','(LOS_SURFACE if target.opacity else LOS_WORLD)')
        body_text=body_text.replace('"[target.opacity]|[target_tile_x],[target_tile_y]|[tx],[ty]"','(target.opacity, target_tile_x, target_tile_y, tx, ty)')
        body_text=body_text.replace(r'"|tree-surface-\ref[target]"','("tree-surface", id(target))')
        decision=adapter.project(declaration+'\n'+body_text,'/datum/los_context/proc/decision_snapshot','self, target, S, operation="visual"',env)
        def target(x,y,opaque=True,kind='/obj/structure/wild/tree'):
            return Atom(type=kind,x=x,y=y,z=1,step_x=0,step_y=0,opacity=opaque,alpha=255,
                     bound_x=0,bound_y=0,bound_width=32,bound_height=64 if kind.endswith('/jungle') else 32,
                     invisibility=0,gcDestroyed=False,gc_destroyed=False,loc=N(type='/turf/floor'))
        def cell(x,y,owner=None,tile=None,owners=1):
            if isinstance(owner,Atom):snapshot.capture_tree_bounds(owner)
            return N(cell_x=x,cell_y=y,tile_x=(tile or (x,y))[0],tile_y=(tile or (x,y))[1],surface_owner=owner,owners=owners)
        def capture(objects,opaque_tiles=(),presentation=True,eye_step=(0,0)):
            # Engine boundary: native contents lists every strictly overlapping
            # turf, including partial overlaps. Execute the entire DM capture.
            snapshot.tree_bounds=None;snapshot.blocking_tiles=None;snapshot.blockers=Cells();snapshot.clear_footprints.clear()
            body.x=10;body.y=10;body.z=1;body.loc=own_turf
            body.step_x,body.step_y=eye_step
            def locate(x,y,z):
                t=Atom(type='/turf/floor',x=x,y=y,z=z,opacity=(x,y) in opaque_tiles)
                t.contents=[a for a in objects if a.x+(a.step_x+a.bound_x)/32 < x+1 and a.x+(a.step_x+a.bound_x+a.bound_width)/32 > x
                            and a.y+(a.step_y+a.bound_y)/32 < y+1 and a.y+(a.step_y+a.bound_y+a.bound_height)/32 > y]
                return t
            env.update(locate=locate,world=N(maxx=40,maxy=40),new_snapshot=lambda:snapshot,new_cell=lambda:N(),
                       typed_iter=lambda xs,kind:getattr(xs,'contents',xs) if xs is not None else [])
            snapshot.index_blockers=lambda:None
            context.viewport=lambda:Cells([31,31])
            context.viewport_radii=lambda:Cells([15,15])
            text=fragment(source,'/datum/los_context/proc/capture(')
            head,code=text.split('\n',1)
            for field in ['body','revision','policy_key','viewport','viewport_radii']:
                code=re.sub(r'(?<![\w./])'+field+r'\b','self.'+field,code)
            code=code.replace('var/datum/los_snapshot/S = new','var/datum/los_snapshot/S = new_snapshot()')
            code=re.sub(r'(var/datum/los_cell/\w+) = new',r'\1 = new_cell()',code)
            code=_offline.project_capture_ranges(code)
            f=adapter.project(head+'\n'+code,'/datum/los_context/proc/capture','self, presentation=False, focus=None',env)
            return f(context,presentation)
        return N(S=snapshot,env=env,target=target,cell=cell,context=context,
                 capture=capture,own_turf=own_turf,
                 decision=lambda t,op='visual_tree':decision(context,t,snapshot,op))

    def test_static_and_moving_blockers_preserve_distinct_tile_and_cell_coordinates(self):
        source = CORE.read_text()

        def capture_coordinates(text, presentation):
            model = self.model(text)
            mover = model.target(12, 11, kind='/obj/structure/curtain')
            mover.step_x, mover.step_y = 7, -5
            # Keep this opaque footprint inside its native tile.
            mover.bound_y = 16
            mover.bound_width = mover.bound_height = 8
            snapshot = model.capture([mover], [(8, 13)], presentation, eye_step=(3, -9))
            static_x, static_y = 8 - snapshot.eye_x, 13 - snapshot.eye_y
            moving_x, moving_y = 12 - snapshot.eye_x, 11 - snapshot.eye_y
            expected = [
                (static_x, static_y, static_x, static_y),
                (moving_x, moving_y, moving_x + 7 / 32, moving_y - 5 / 32),
            ]
            actual = [(b.tile_x, b.tile_y, b.cell_x, b.cell_y) for b in snapshot.blockers]
            return actual, expected

        for presentation in (False, True):
            with self.subTest(presentation=presentation):
                actual, expected = capture_coordinates(source, presentation)
                self.assertEqual(actual, expected)

        controls = (
            (r'(?m)^(\s*B\.cell_x = )[^\n]+$', r'\g<1>B.tile_y'),
            (r'(?m)^(\s*moving_blocker\.cell_y = )[^\n]+$', r'\g<1>moving_blocker.tile_y'),
        )
        for pattern, replacement in controls:
            with self.subTest(control=pattern):
                mutant, changes = re.subn(pattern, replacement, source, count=1)
                self.assertEqual(changes, 1)
                actual, expected = capture_coordinates(mutant, False)
                self.assertNotEqual(actual, expected)

    def test_capture_reads_blocker_heights_only_with_terrain(self):
        from types import SimpleNamespace

        for with_terrain in (False, True):
            with self.subTest(with_terrain=with_terrain):
                model = self.model()
                tall = model.target(13, 11)
                short = model.target(13, 11, kind='/obj/structure/curtain')
                mover = model.target(15, 11, kind='/obj/structure/curtain')
                mover.step_x = 8
                mover.bound_width = 8
                height_reads = []
                heights = {tall: 5, short: 2, mover: 4}

                def target_top(atom):
                    height_reads.append((atom.type, atom.x, atom.y))
                    return heights.get(atom, 3)

                model.env['los_target_top'] = target_top
                model.env['los_blocker_top'] = lambda snapshot, turf, height: turf.x + height
                if with_terrain:
                    field = _offline.dm_list(SimpleNamespace(eye=7), 10, 10)
                    model.env['los_terrain_for'] = lambda body, radius: field
                snapshot = model.capture([tall, short, mover], [(11, 11), (13, 11)])

                self.assertEqual(
                    [(b.tile_x, b.cell_x, b.owners, b.surface_owner.type)
                     for b in snapshot.blockers],
                    [(1, 1, 1, '/turf/floor'), (3, 3, 3, short.type),
                     (5, 5.25, 1, mover.type)],
                )
                self.assertIs(snapshot.blockers[2].surface_owner, short)
                self.assertIs(snapshot.blockers[3].surface_owner, mover)
                if with_terrain:
                    self.assertEqual([b.top for b in snapshot.blockers], [14, 18, 19])
                    self.assertEqual(height_reads, [
                        ('/turf/floor', 11, 11), ('/turf/floor', 13, 11),
                        (tall.type, 13, 11), (short.type, 13, 11), (mover.type, 15, 11),
                    ])
                else:
                    self.assertEqual([getattr(b, 'top', None) for b in snapshot.blockers], [None] * 3)
                    self.assertEqual(height_reads, [])

    def test_wall_border_scan_checks_last_diagonal_and_reuses_cached_verdicts(self):
        snapshot = self.model().S
        visited = []
        def blocks_target(nx, ny, tile_x, tile_y, opaque):
            visited.append((nx, ny))
            return (nx, ny) != (1, 1)
        snapshot.blocks_target = blocks_target
        expected = [(-1, -1), (-1, 0), (-1, 1), (0, -1),
                    (0, 1), (1, -1), (1, 0), (1, 1)]
        self.assertTrue(snapshot.opaque_borders_visible(0, 0))
        self.assertEqual(visited, expected)
        self.assertTrue(snapshot.opaque_borders_visible(0, 0))
        self.assertEqual(visited, expected)

    def test_exposed_blocking_tree_renders_while_ground_entities_and_reads_stay_denied(self):
        m=self.model();tree=m.target(2,1)
        m.S.blockers=[m.cell(2,1,tree),m.cell(1,1)]
        self.assertTrue(m.S.blocks_target(2,1,2,1,True))  # Old center-ray omission.
        self.assertEqual(m.decision(tree),2)
        for operation in ['visual','hover','examine']:
            self.assertEqual(m.decision(tree,operation),0,operation)
        self.assertEqual(m.decision(m.target(2,1,False,'/turf/floor'),'visual'),0)
        self.assertEqual(m.decision(m.target(4,2,False,'/obj/item'),'visual'),0)
        m.S.presentation=False;self.assertEqual(m.decision(tree),0)
        m.S.presentation=True;m.S.policy='stale';self.assertEqual(m.decision(tree),0)

    def test_enclosed_surface_unowned_cells_and_multiple_owners(self):
        m=self.model();tree=m.target(3,0)
        m.S.blockers=[m.cell(3,0,tree),m.cell(1,0)]
        self.assertFalse(m.S.tree_surface_visible(tree,3,0,3,0))
        self.assertEqual(m.decision(tree),0)
        tree=m.target(2,1);m.S.tree_bounds=None;m.S.blockers=[m.cell(2,1,object()),m.cell(1,1)]
        self.assertFalse(m.S.tree_surface_visible(tree,2,1,2,1))
        m.S.blockers[0].owners=2;m.S.tree_bounds=None
        self.assertFalse(m.S.tree_surface_visible(tree,2,1,2,1))
        m.S.capture_tree_bounds(tree)
        self.assertTrue(m.S.tree_surface_visible(tree,2,1,2,1))
        m.S.tree_bounds=None;m.S.blockers=[m.cell(3,0,tree),m.cell(1,.5,tile=(1,1)),m.cell(1,-.5,tile=(1,-1))]
        self.assertFalse(m.S.tree_surface_visible(tree,3,0,3,0))

    def test_two_tile_jungle_cannot_hide_behind_its_own_nearer_blocker_cell(self):
        m=self.model();tree=m.target(0,-3,kind='/obj/structure/wild/jungle')
        m.S.blockers=[m.cell(0,-3,tree),m.cell(0,-2,tree)]
        self.assertTrue(m.S.blocks_target(0,-3,0,-3,True))
        self.assertEqual(m.decision(tree),2)
        self.assertEqual(m.decision(m.target(0,-4,False,'/obj/item'),'visual'),0)
        self.assertEqual(m.decision(m.target(0,-3,False,'/turf/floor'),'visual'),0)
        self.assertEqual(m.decision(tree,'hover'),0)
        index=m.S.tree_bounds;self.assertEqual(len(index[tree].cells),2)
        m.S.clear_footprints.clear();self.assertEqual(m.decision(tree),2)
        self.assertIs(m.S.tree_bounds,index)
        m.S.blockers.append(m.cell(0,-1));m.S.tree_bounds=None;m.S.clear_footprints.clear()
        self.assertEqual(m.decision(tree),0)
        capture=fragment(CORE.read_text(),'/datum/los_context/proc/capture(')
        self.assertIn('S.capture_tree_bounds(AM)',capture)

    def test_foreign_co_owner_still_blocks_tree_surface(self):
        m=self.model();tree=m.target(0,-3,kind='/obj/structure/wild/jungle')
        root=m.cell(0,-3,tree);front=m.cell(0,-1,tree,owners=2)
        m.S.blockers=[root,front]
        self.assertEqual(m.decision(tree),0)
        front.owners=1;m.S.clear_footprints.clear()
        self.assertEqual(m.decision(tree),2)

    def test_real_capture_uses_physical_overhang_not_shifted_full_overlap_cells(self):
        m=self.model();tree=m.target(10,13);tree.step_x=2
        S=m.capture([tree],[(10,12)])
        self.assertEqual(len([b for b in S.blockers if b.surface_owner is tree]),2)
        cells=S.owned_surface_cells(tree)
        self.assertEqual([(c.cell_x,c.cell_y,c.half_x,c.half_y) for c in cells],[(.0625,3,.5,.5)])
        self.assertEqual(m.decision(tree),0)
        self.assertEqual(m.decision(tree,'hover'),0)
        # Omission witness: the fabricated second full cell grants visibility.
        cells.append(type(cells[0])(cell_x=1.0625,cell_y=3,half_x=.5,half_y=.5))
        S.clear_footprints.clear();self.assertEqual(m.decision(tree),2)
        tree=m.target(10,7,kind='/obj/structure/wild/jungle');tree.step_y=2
        S=m.capture([tree]);self.assertEqual(len(S.owned_surface_cells(tree)),2)
        self.assertEqual(len([b for b in S.blockers if b.surface_owner is tree]),3)
        S=m.capture([tree],presentation=False);self.assertIsNone(S.tree_bounds)

    def test_viewer_standing_in_a_tree_tile_is_not_blinded_by_it(self):
        # Trees block only at their trunk, so a human can share the tree's
        # tile. That tree is not the viewer's blocker; every other one is.
        for presentation in (True,False):
            m=self.model();own=m.target(10,10);own.loc=m.own_turf
            far=m.target(13,10);item=m.target(14,10,opaque=False,kind='/obj/item')
            S=m.capture([own,far,item],presentation=presentation)
            self.assertEqual([b.surface_owner for b in S.blockers],[far])
            self.assertEqual(m.decision(m.target(12,10,opaque=False,kind='/obj/item'),'visual'),1)
            self.assertEqual(m.decision(item,'visual'),0)
            # A tree on another tile, or a curtain on the viewer's tile, still blinds.
            curtain=m.target(10,10,kind='/obj/structure/curtain');curtain.loc=m.own_turf
            S=m.capture([own,curtain],presentation=presentation)
            self.assertEqual([b.surface_owner for b in S.blockers],[curtain])
            self.assertEqual(m.decision(m.target(12,10,opaque=False,kind='/obj/item'),'visual'),0)
            S=m.capture([far],presentation=presentation)

    def test_trees_hide_nobody(self):
        # Trees in play are not opaque (wild.dm): people standing in a tree's
        # tile, or with trees between, are seen at every range both ways.
        def person(m,x,in_tree=False):
            p=m.target(x,10,opaque=False,kind='/mob/living/human')
            p.loc=type(m.own_turf)(type='/turf/floor',x=x,y=10,z=1,contents=[])
            if in_tree:
                tree=m.target(x,10,opaque=False);tree.loc=p.loc;p.loc.contents+=[tree,p]
            return p
        for presentation in (True,False):
            m=self.model();m.capture([],presentation=presentation)
            self.assertEqual([m.decision(person(m,x,True),'visual') for x in (12,13,14)],[1,1,1])
            m=self.model();own=m.target(10,10,opaque=False);own.loc=m.own_turf;m.own_turf.contents=[own]
            between=[m.target(x,10,opaque=False) for x in (11,12,13)]
            m.capture([own]+between,presentation=presentation)
            self.assertEqual([m.decision(person(m,x),'visual') for x in (12,13,14)],[1,1,1])
            m.own_turf.contents=[]
        self.assertNotIn('los_foliage_hides',(ROOT/'code/modules/visibility/los_context.dm').read_text())

    def test_partial_rectangles_clipping_and_stale_bound_records(self):
        m=self.model();tree=m.target(2,1);tree.bound_width=17;tree.bound_height=9
        m.S.blockers=[m.cell(2,1,tree),m.cell(1,1)]
        cells=m.S.owned_surface_cells(tree)
        self.assertEqual((cells[0].half_x,cells[0].half_y),(17/64,9/64))
        for field in ['step_x','bound_x','bound_y','bound_width','bound_height']:
            old=getattr(tree,field);setattr(tree,field,old+2)
            self.assertIsNone(m.S.owned_surface_cells(tree),field)
            setattr(tree,field,old)
        tree=m.target(15,0);tree.bound_width=64;m.S.capture_tree_bounds(tree)
        cells=m.S.owned_surface_cells(tree)
        self.assertTrue(all(c.cell_x+c.half_x<=15.5 for c in cells))
        self.assertEqual(sum(c.half_x*2 for c in cells),1)

    def test_root_outside_view_needs_a_captured_owned_blocker_inside_view(self):
        m=self.model();tree=m.target(0,-16,kind='/obj/structure/wild/jungle')
        m.S.blockers=[m.cell(0,-16,tree),m.cell(0,-15,tree)]
        self.assertEqual(m.decision(tree),2)
        self.assertEqual(m.decision(tree,'hover'),0)
        self.assertEqual(m.decision(m.target(0,-16,False,'/turf/floor'),'visual'),0)
        m=self.model();tree=m.target(0,-17,kind='/obj/structure/wild/jungle')
        m.S.blockers=[m.cell(0,-17,tree),m.cell(0,-16,tree)]
        self.assertEqual(m.decision(tree),0)
        m=self.model();tree=m.target(2,1);m.S.blockers=[m.cell(2,1,tree),m.cell(1,1)]
        tree.x=100  # A stale owner record cannot admit the moved root.
        self.assertEqual(m.decision(tree),0)

    def test_cache_and_surface_admission_omission_controls(self):
        for mode in ['normal','surface-omitted','cache-omitted']:
            source=CORE.read_text()
            if mode=='surface-omitted':source=source.replace('if (tree_presentation && S.tree_surface_visible','if (FALSE && S.tree_surface_visible',1)
            if mode=='cache-omitted':source=source.replace('if (tree_presentation)\n\t\tfootprint_key','if (FALSE)\n\t\tfootprint_key',1)
            m=self.model(source);tree=m.target(2,1);m.S.blockers=[m.cell(2,1,tree),m.cell(1,1)]
            self.assertEqual(m.decision(tree),0 if mode=='surface-omitted' else 2)
            self.assertEqual(m.decision(tree,'hover'),2 if mode=='cache-omitted' else 0)

    def test_offset_blocker_ownership_and_existing_visibility_guards(self):
        for step in [-16,-8,-2,0,2,8,16,30]:
            m=self.model();tree=m.target(2,1);tree.step_x=step;tx=2+step/32
            m.S.blockers=[m.cell(tx,1,tree,(2,1)),m.cell(1,1)]
            self.assertEqual(m.decision(tree),2)
            self.assertEqual(m.decision(tree,'examine'),0)
        for field,value in [('alpha',0),('invisibility',100),('gcDestroyed',True),
                            ('gc_destroyed',True),('z',2),('x',100)]:
            m=self.model();tree=m.target(2,1);m.S.blockers=[m.cell(2,1,tree),m.cell(1,1)]
            setattr(tree,field,value);self.assertEqual(m.decision(tree),0,field)
        m=self.model();tree=m.target(2,1);m.S.blockers=[m.cell(2,1,tree),m.cell(0,0)]
        self.assertFalse(m.S.tree_surface_visible(tree,2,1,2,1))

    def oracle(self,tx,ty,blockers,half_x=.5,half_y=.5):
        from fractions import Fraction as Q
        tx,ty=Q(tx),Q(ty)
        half_x,half_y=Q(half_x),Q(half_y)
        if abs(tx)<=half_x and abs(ty)<=half_y:return True
        for axis,sign,center,side,depth_half,side_half in [(0,1,tx,ty,half_x,half_y),(0,-1,-tx,ty,half_x,half_y),(1,1,ty,tx,half_y,half_x),(1,-1,-ty,tx,half_y,half_x)]:
            if center<=depth_half:continue
            face=center-depth_half;lo=side-side_half;hi=side+side_half;points={lo,hi}
            for x,y in blockers:
                depth,across=(Q(y)*sign,Q(x)) if axis else (Q(x)*sign,Q(y))
                near=max(Q(0),depth-Q(1,2));far=min(face,depth+Q(1,2))
                for d in [near,far]:
                    if d>0:
                        for v in [across-Q(1,2),across+Q(1,2)]:
                            p=face*v/d
                            if lo<p<hi:points.add(p)
            points=sorted(points)
            for a,b in zip(points,points[1:]):
                sidepoint=(a+b)/2
                point=(sidepoint,face*sign) if axis else (face*sign,sidepoint)
                entries=[reference_entry(0,0,*point,Q(x),Q(y)) for x,y in blockers]
                if not any(t is not None and t<1 for t in entries):return True
        return False

    def test_surface_blocker_bins_keep_endpoints_and_order(self):
        from collections import defaultdict

        m = self.model()
        self.assertIs(m.S.surface_blockers(8, -8), m.S.blockers)

        m.S.blocker_bins = defaultdict(lambda: None, {
            "-1,-3": ["first", "second"],
            "-1,0": ["last y"],
            "2,-3": ["last x"],
            "2,0": ["last x and y"],
            "3,0": ["outside x"],
            "2,1": ["outside y"],
        })
        self.assertEqual(
            m.S.surface_blockers(8, -8),
            ["first", "second", "last y", "last x", "last x and y"],
        )

    def test_rational_visibility_oracle_with_offsets_and_binned_flat_parity(self):
        import random
        from collections import defaultdict
        m=self.model();rng=random.Random(20261101);cases=0
        for _ in range(1800):
            tx,ty=[rng.randrange(-56,57)/16 for _ in range(2)]
            if abs(tx)<=.5 and abs(ty)<=.5:continue
            tree=m.target(tx,ty);tile=(20,20)
            coordinates=[(rng.randrange(-48,49)/16,rng.randrange(-48,49)/16) for _ in range(4)]
            m.S.tree_bounds=None;m.S.blockers=[m.cell(tx,ty,tree,tile)]+[m.cell(x,y,tile=(30+i,30+i)) for i,(x,y) in enumerate(coordinates)]
            expected=self.oracle(tx,ty,coordinates)
            m.S.blocker_bins=None
            self.assertEqual(m.S.tree_surface_visible(tree,tx,ty,*tile),expected,(tx,ty,coordinates))
            bins=defaultdict(lambda:None)
            for b in m.S.blockers:
                key=f'{m.env["los_bucket_index"](b.cell_x)},{m.env["los_bucket_index"](b.cell_y)}'
                if bins[key] is None:bins[key]=[]
                bins[key].append(b)
            m.S.blocker_bins=bins
            self.assertEqual(m.S.tree_surface_visible(tree,tx,ty,*tile),expected,(tx,ty,coordinates))
            cases+=1
        self.assertGreater(cases,1700)

    def test_partial_physical_edges_match_rational_oracle(self):
        import random
        rng=random.Random(3450)
        for _ in range(500):
            m=self.model();tree=m.target(rng.randrange(-5,6),rng.randrange(-5,6))
            tree.bound_width=rng.randrange(1,33);tree.bound_height=rng.randrange(1,33)
            tree.step_x=rng.randrange(-16,17);tree.step_y=rng.randrange(-16,17)
            coordinates=[(rng.randrange(-48,49)/16,rng.randrange(-48,49)/16) for _ in range(4)]
            m.S.blockers=[m.cell(tree.x,tree.y,tree)]+[m.cell(x,y) for x,y in coordinates]
            C=m.S.owned_surface_cells(tree)[1]
            expected=self.oracle(C.cell_x,C.cell_y,coordinates,C.half_x,C.half_y)
            self.assertEqual(m.S.tree_surface_visible(tree,0,0,tree.x,tree.y),expected,
                             (C,coordinates))

    def test_surface_work_is_cached_and_linear_and_scoped_to_tree_presenters(self):
        m=self.model();tree=m.target(2,1);m.S.blockers=[m.cell(2,1,tree),m.cell(1,1)]+[m.cell(10,i) for i in range(50)]
        calls=[];original=m.env['los_surface_shadow']
        m.env['los_surface_shadow']=lambda *a:(calls.append(a),original(*a))[1]
        self.assertEqual(m.decision(tree),2);count=len(calls)
        self.assertLessEqual(count,2*len(m.S.blockers))
        for _ in range(10):self.assertEqual(m.decision(tree),2)
        self.assertEqual(len(calls),count)
        root=CORE.parents[3]
        presenter=(root/'code/modules/visibility/root_tree_presenter.dm').read_text()
        self.assertIn('decision_snapshot(T, S, "visual_tree")',presenter)
        self.assertIn('I.appearance_flags &= ~TILE_BOUND',presenter)
        decision_text=fragment(CORE.read_text(),'/datum/los_context/proc/decision(')
        self.assertIn('return decision_snapshot(target, capture(), "visual_tree")',decision_text)
        self.assertIn('return decision_snapshot(target, capture(FALSE, focus), operation)',decision_text)


# Native-composition fallback source contracts (engine boundaries injected).
import importlib.util
from pathlib import Path
import re
from types import SimpleNamespace as N
import unittest

ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / 'code/modules/visibility/los_presenter.dm'
spec = importlib.util.spec_from_file_location('fallback_source', ROOT / 'tests/save_movement/source_adapter.py')
adapter = importlib.util.module_from_spec(spec);spec.loader.exec_module(adapter)
spec = importlib.util.spec_from_file_location('fallback_geometry', ROOT / 'tests/los_context/test_offline.py')
geometry = importlib.util.module_from_spec(spec);spec.loader.exec_module(geometry)


class Identity(N):
    # Drawn at the ground's level and seeing the living's levels unless a test says otherwise.
    invisibility = 0
    see_invisible = 25
    __eq__ = object.__eq__
    __hash__ = object.__hash__


class List:
    """DM associative/list operations at the engine storage boundary."""
    def __init__(self, items=()):self.items=list(items);self.assoc={}
    def __iter__(self):return iter(self.items)
    def __contains__(self,x):return x in self.items
    def __getitem__(self,k):return self.assoc.get(k)
    def __setitem__(self,k,v):
        if k not in self.items:self.items.append(k)
        self.assoc[k]=v
    def __bool__(self):return bool(self.items)
    def __iadd__(self,x):
        self.items.extend(x.items if isinstance(x,List) else [x]);return self
    def __ior__(self,x):
        for v in x.items if isinstance(x,List) else [x]:
            if v not in self.items:self.items.append(v)
        return self
    def __sub__(self,x):
        excluded=x.items if isinstance(x,List) else [x]
        return List(v for v in self.items if v not in excluded)
    def __isub__(self,x):
        result=self-x;self.items=result.items
        self.assoc={k:v for k,v in self.assoc.items() if k in self.items};return self
    def Copy(self):
        result=List(self.items);result.assoc=dict(self.assoc);return result
    def Cut(self):self.items.clear();self.assoc.clear()


def atom(x,y,*,tree=False,opaque=False,turf=False):
    tile=Identity(type='/turf/floor',x=x,y=y,z=1,opacity=False,contents=[],gcDestroyed=False,gc_destroyed=False)
    a=tile if turf else Identity(type='/obj/structure/wild/tree' if tree else '/obj/item',x=x,y=y,z=1,
                                loc=tile,step_x=0,step_y=0)
    a.opacity=opaque;a.gcDestroyed=a.gc_destroyed=False;a.mouse_opacity=2
    a.plane=0;a.layer=4;a.appearance=Identity(appearance_flags=16,plane=0,layer=4,
        color='#123456',alpha=200,pixel_x=9,pixel_y=-3,opacity=opaque)
    return a


def model(source=None):
    source=source or SOURCE.read_text()
    body=atom(10,10);owner=N(images=List(),creature_depth_sight=lambda A,seen:None,item_pile_images=List(),free_view=None,root_tree_presenter=None,los_held_at=-1,view_squash=1,
                                    weather_on_ground=lambda:False)
    context=N(body=body,revision=1,policy_key=lambda:'fresh',eligible=lambda:True,
              verified_snapshot=None,verified_snapshot_time=-1,clear_audit_scene=lambda:None)
    presenter=N(owner=owner,context=context,retired=False,dirty=True,deck=None,
                images=List(),owned_images=List(),visible_targets=List(),tree_images=List(),tree_appearances=List())
    owner.los_presenter=presenter;owner.los_context=context
    outcomes={};grid={};allocations=[]
    def image(appearance,A):
        I=Identity(**vars(appearance)) if appearance else Identity(appearance_flags=0,overlays=List())
        I.loc=A;allocations.append(I);return I
    env=geometry.projected_geometry()
    env.update(list=List,image=image,typed_iter=lambda x,t:getattr(x,'contents',x) if x is not None else [],
        get_turf=lambda a:a if a.type.startswith('/turf/') else a.loc,
        root_tree_family=lambda a:a.type.startswith('/obj/structure/wild/tree'),
        ismovable=lambda a:not a.type.startswith('/turf/'),ishuman=lambda a:False,
        isturf=lambda a:a.type.startswith('/turf/'),istype=lambda a,t:a.type.startswith(t),
        TILE_BOUND=16,RESET_COLOR=1,RESET_ALPHA=2,RESET_TRANSFORM=4,LOS_DENY=0,
        GAME_PLANE=1,GROUND_UNSEEN_LAYER=10.6,matrix=lambda *a:a,
        world=N(maxx=25,maxy=25,time=1),locate=lambda x,y,z:grid.get((x,y,z)),
        inclusive_range=lambda lo,hi:range(int(lo),int(hi)+1),
        los_weather_cut=lambda:None,los_eye_x=lambda m:0,los_eye_y=lambda m:0,
        alldirs=[(x,y) for x in (-1,0,1) for y in (-1,0,1) if x or y],
        get_step=lambda a,way:grid.get((a.x+way[0],a.y+way[1],a.z)),
        los_turf_blocks_sight=lambda t:t.opacity or any(a.opacity for a in t.contents),
        los_upstairs_storey=lambda M:0,los_open_doorway=lambda A,storey=0:getattr(A,'doorway',False))
    fields=list(vars(presenter))+['owns_atom','hidden_image','lay_black','native_tree_image','withdraw_tree_image','clear_images','invalidate','still_seen_past']
    def project(name,args):
        declaration='/datum/los_presenter/proc/'+name
        text=declaration+'('+args+')\n'+adapter.extract(source,declaration)+'\n'
        for field in fields:
            text=re.sub(r'(?<![\w./])'+field+r'\b','self.'+field,text)
        # Restore qualified proc name if field matching altered the declaration.
        text=text.replace('/proc/self.','/proc/')
        text=re.sub(r'\bsrc\b','self',text)
        for path in ['/obj/screen','/atom/movable/lighting_overlay','/atom/movable/lighting_fullbright','/obj/covers']:
            text=text.replace(path,repr(path))
        text=re.sub(r'= ([^\n]+) \? "visual_tree" : "visual"',
                    r'= ("visual_tree" if \1 else "visual")',text)
        text=re.sub(r'for\(var/(c[xy]) = (.*), \1 <= (.*), \1\+\+\)',
                    r'for(var/\1 in inclusive_range(\2, \3))',text)
        return adapter.project(text,declaration,'self'+(', '+args if args else ''),env)
    for name,args in [('withdraw_tree_image','A'),('hidden_image','A'),('lay_black','I, A'),('native_tree_image','A'),
                      ('owns_atom','A'),('invalidate','changed=None, possible_opacity=False, viewer_refresh=False'),
                      ('still_seen_past','A, tx, ty, cell'),('refresh','S=None'),('clear_images',''),('retire','')]:
        f=project(name,args);setattr(presenter,name,lambda *a,_f=f:_f(presenter,*a))
    core=(ROOT/'code/modules/visibility/los_context.dm').read_text()
    for name,args in [('begin_snapshot_pass','S'),('end_snapshot_pass','')]:
        declaration='/datum/los_context/proc/'+name
        text=declaration+'('+args+')\n'+adapter.extract(core,declaration)+'\n'
        for field in ['revision','policy_key','verified_snapshot_time','verified_snapshot']:
            text=re.sub(r'(?<![\w./])'+field+r'\b','self.'+field,text)
        f=adapter.project(text,declaration,'self'+(', '+args if args else ''),env)
        setattr(context,name,lambda *a,_f=f:_f(context,*a))
    S=N(policy='fresh',revision=1,eye_z=1,radius_x=4,radius_y=4,deck=None)
    context.capture=lambda presentation:S
    context.decision_snapshot=lambda a,s,op:outcomes.get(a,1)
    def include(A):
        grid[(A.loc.x,A.loc.y,A.z)]=A.loc;A.loc.contents.append(A)
    return N(P=presenter,C=owner,V=context,S=S,outcomes=outcomes,grid=grid,include=include,allocations=allocations,env=env)


class FallbackTreeSource(unittest.TestCase):
    def test_concealing_a_counted_item_withdraws_its_menu_appearance(self):
        m = model()
        item = atom(11, 10)
        label = Identity()
        m.C.item_pile_images[item] = label
        m.C.images += label
        m.P.hidden_image(item)
        self.assertNotIn(label, m.C.images)
        self.assertNotIn(item, m.C.item_pile_images)

    def test_turned_view_drops_what_sight_hides_and_draws_what_it_shows_again(self):
        m = model()
        crate = atom(12, 10)
        m.include(crate)
        hidden, drawn, lit = [], [], []
        m.C.free_view = N(shown=List(), hide_thing=hidden.append, show_thing=drawn.append, ground_light_look=lambda: lit.append(1))
        m.outcomes[crate] = 0
        self.assertTrue(m.P.refresh(m.S))
        self.assertIn(crate, hidden)
        self.assertEqual(drawn, [])
        m.outcomes[crate] = 1
        self.assertTrue(m.P.refresh(m.S))
        self.assertEqual(drawn, [crate])
        self.assertTrue(lit) # the light on the floors goes with what is seen

    def test_someone_s_own_picture_goes_and_comes_with_them(self):
        # Moving limbs are drawn apart from the body that is blanked: their picture itself must leave the screen.
        m = model()
        person = atom(12, 10)
        m.include(person)
        told = []
        m.C.creature_depth_sight = lambda A, seen: told.append(seen) if A is person else None
        self.assertTrue(m.P.refresh(m.S))
        self.assertEqual(told, [])
        m.outcomes[person] = 0
        self.assertTrue(m.P.refresh(m.S))
        self.assertTrue(m.P.refresh(m.S))
        self.assertEqual(told, [False])
        m.outcomes[person] = 1
        self.assertTrue(m.P.refresh(m.S))
        self.assertEqual(told, [False, True])
        m.outcomes[person] = 0
        self.assertTrue(m.P.refresh(m.S))
        m.P.clear_images()
        self.assertEqual(told, [False, True, False, True])

    def test_turned_view_draws_its_own_trees(self):
        m = model()
        tree = atom(12, 10, tree=True, opaque=True)
        m.include(tree)
        m.C.free_view = N(shown=List(), hide_thing=lambda a: None, show_thing=lambda a: None, ground_light_look=lambda: None)
        m.C.free_view.shown[tree] = True
        self.assertTrue(m.P.refresh(m.S))
        self.assertIsNone(m.P.tree_images[tree])
        self.assertTrue(m.P.visible_targets[tree])
        m.C.free_view = None
        self.assertTrue(m.P.refresh(m.S))
        self.assertIsNotNone(m.P.tree_images[tree])

    def test_refresh_leaves_atoms_drawn_above_the_body_sight_unmasked(self):
        m = model()
        upstairs = atom(12, 10)
        upstairs.invisibility = 30
        ground = atom(13, 10)
        for target in (upstairs, ground):
            m.include(target)
        decided = []
        m.V.decision_snapshot = lambda target, snapshot, operation: decided.append(target) or (0 if target is ground else 1)
        self.assertTrue(m.P.refresh(m.S))
        self.assertNotIn(upstairs, decided)
        self.assertIsNone(m.P.images[upstairs])
        self.assertIn(ground, decided)
        self.assertIsNotNone(m.P.images[ground])

    def test_thing_above_the_roofs_is_masked_only_in_the_flat_view(self):
        for squash, masked in ((1, True), (0.5, False)):
            m = model()
            m.C.view_squash = squash
            flying = atom(12, 10)
            flying.view_overhead = lambda: 1
            ground = atom(13, 10)
            ground.view_overhead = lambda: 0
            for target in (flying, ground):
                m.include(target)
            m.V.decision_snapshot = lambda target, snapshot, operation: 0 if target in (flying, ground) else 1
            self.assertTrue(m.P.refresh(m.S))
            self.assertEqual(m.P.images[flying] is not None, masked)
            self.assertIsNotNone(m.P.images[ground])

    def test_hull_moving_her_parts_leaves_masks_until_all_have_moved(self):
        m = model()
        door = atom(12, 10, opaque=True)
        behind = atom(14, 10)
        for held in (True, False):
            m.P.visible_targets = List([behind])
            m.P.images = List()
            m.P.owned_images = List()
            m.C.images = List()
            m.C.los_dirty = m.P.dirty = False
            m.C.los_held_at = 1 if held else 0  # The fixture's world.time is 1.
            m.P.invalidate(door, True)
            self.assertTrue(m.P.dirty and m.C.los_dirty)
            self.assertEqual(len(list(m.C.images)), 0 if held else 1)

    def test_shutting_door_leaves_its_own_wall_and_the_floor_before_it_alone(self):
        # A wall along y = 13 with a door at x = 7, seen from (10, 10), and a room behind it.
        m = model()
        walls, floors, behind = {}, {}, {}
        for x in range(4, 15):
            floors[x] = atom(x, 12, turf=True)
            m.grid[(x, 12, 1)] = floors[x]
            behind[x] = atom(x, 14)
            walls[x] = atom(x, 13, opaque=True)
            m.include(walls[x])
        door = walls.pop(7)
        door.opacity = False
        m.P.visible_targets = List()
        for target in [door, *walls.values(), *floors.values(), *behind.values()]:
            m.P.visible_targets[target] = True
        m.P.invalidate(door, True)
        for x, target in [*walls.items(), *floors.items()]:
            self.assertNotIn(target, m.P.images, f'{target.type} at x = {x} went black')
        self.assertIn(behind[6], m.P.images, 'the room behind a shutting door goes at once')
        self.assertTrue(m.C.los_dirty)

    def test_wall_seen_only_through_the_door_goes_with_the_room(self):
        m = model()
        door = atom(12, 10)
        floor = atom(14, 10, turf=True)
        thing = atom(14, 10)
        wall = atom(15, 10, opaque=True)
        m.grid[(14, 10, 1)] = floor
        m.include(door)
        m.include(wall)
        for target in (floor, thing, wall):
            m.P.visible_targets[target] = True
        m.P.invalidate(door, True)
        self.assertIn(thing, m.P.images)
        self.assertIn(wall, m.P.images)

    def test_hull_move_decides_her_crews_sight_once_at_the_end(self):
        source = (ROOT / 'code/modules/craft/vehicle_offset_hull.dm').read_text()
        declaration = '/datum/vehicle_offset/hull/commit(dir)'
        body = source.split(declaration, 1)[1].split('\n\n', 1)[0]
        hold = body.index('los_held_at = world.time')
        move = body.index('craft.offset_commit(dir)')
        lift = body.index('los_held_at = -1')
        decide = body.index('reconcile_geometric_los()')
        self.assertTrue(hold < move < lift < decide)
        life = (ROOT / 'code/modules/visibility/los_lifecycle.dm').read_text()
        reconcile = life.split('/client/proc/reconcile_geometric_los()', 1)[1]
        self.assertTrue(reconcile.startswith(
            '\n\tif(los_held_at == world.time)\n\t\tlos_dirty = TRUE\n\t\treturn TRUE\n'))

    def test_black_ground_covers_weather_drawn_on_the_ground(self):
        m = model()
        shore = atom(13, 10)
        m.include(shore)
        shore.loc.plane, shore.loc.layer = 0, 2
        m.env['los_deck_floor'] = lambda deck, T: None
        m.outcomes[shore.loc] = 0
        self.assertTrue(m.P.refresh(m.S))
        black = m.P.images[shore.loc]
        self.assertEqual((black.plane, black.layer, black.transform), (0, 2, None))
        m.C.weather_on_ground = lambda: True
        m.P.lay_black(black, shore.loc)
        self.assertEqual((black.plane, black.layer), (1, 10.6))
        self.assertGreater(black.transform[0], 1)
        m.C.weather_on_ground = lambda: False
        m.P.lay_black(black, shore.loc)
        self.assertEqual((black.plane, black.layer, black.transform), (0, 2, None))

    def test_hidden_deck_under_way_is_black_itself_not_its_tile(self):
        m = model()
        plank = atom(12, 10)
        plank.type = '/obj/covers/steelplating'
        shore = atom(13, 10)
        for target in (plank, shore):
            m.include(target)
            target.loc.plane, target.loc.layer = 0, 2
        m.env['los_deck_floor'] = lambda deck, T: plank if T is plank.loc and deck[plank] else None
        m.env['los_weather_cut'] = lambda: 'cut'
        make = m.env['image']

        def image(*args):
            made = make(*args)
            made.overlays = List()
            return made
        m.env['image'] = image
        walled = []
        m.env['los_deck_walled'] = lambda deck, T: T in walled
        m.V.decision_snapshot = lambda target, snapshot, operation: 0
        black = lambda target: getattr(m.P.images[target], 'icon_state', None) == 'black'
        self.assertTrue(m.P.refresh(m.S))
        self.assertEqual([black(a) for a in (plank.loc, plank, shore.loc, shore)], [True, False, True, False])
        # Under way her masks are made anew: the black rides on her own deck.
        m.S.deck = List()
        m.S.deck[plank] = [0, 0]
        self.assertTrue(m.P.refresh(m.S))
        self.assertEqual([black(a) for a in (plank.loc, plank, shore.loc, shore)], [False, True, True, False])
        # The water under a wall of hers is hidden even where the wall is seen.
        m.V.decision_snapshot = lambda target, snapshot, operation: 1
        self.assertTrue(m.P.refresh(m.S))
        self.assertIsNone(m.P.images[plank.loc])
        walled.append(plank.loc)
        self.assertTrue(m.P.refresh(m.S))
        self.assertIsNotNone(m.P.images[plank.loc])
        self.assertFalse(black(plank.loc))
        self.assertIsNone(m.P.images[plank])
        m.V.decision_snapshot = lambda target, snapshot, operation: 0
        m.S.deck = None
        self.assertTrue(m.P.refresh(m.S))
        self.assertEqual([black(a) for a in (plank.loc, plank, shore.loc, shore)], [True, False, True, False])

    def test_refresh_classifies_only_opaque_movables_as_tree_candidates(self):
        m = model()
        transparent_tree = atom(12, 10, tree=True)
        opaque_tree = atom(13, 10, tree=True, opaque=True)
        clutter = atom(14, 10)
        blocker = atom(15, 10, opaque=True)
        for target in (transparent_tree, opaque_tree, clutter, blocker):
            m.include(target)
        classified = []
        operations = {}
        family = m.env['root_tree_family']

        def classify(target):
            classified.append(target)
            return family(target)

        def decide(target, snapshot, operation):
            operations[target] = operation
            return 1

        m.env['root_tree_family'] = classify
        m.V.decision_snapshot = decide
        self.assertTrue(m.P.refresh(m.S))
        self.assertEqual(operations[transparent_tree], 'visual')
        self.assertEqual(operations[opaque_tree], 'visual_tree')
        self.assertEqual(operations[clutter], 'visual')
        self.assertEqual(operations[blocker], 'visual')
        self.assertEqual(classified, [opaque_tree, blocker])

    def test_allowed_copy_identity_light_plane_offsets_and_deduplication(self):
        m=model();tree=atom(13,10,tree=True,opaque=True);m.include(tree)
        other=atom(13,11,turf=True);other.contents=[tree];m.grid[(13,11,1)]=other
        self.assertTrue(m.P.refresh(m.S));I=m.P.tree_images[tree]
        self.assertIs(I.loc,tree);self.assertEqual(I.appearance_flags,7)
        self.assertEqual((I.plane,I.layer,I.color,I.alpha),(0,4,'#123456',200))
        self.assertEqual((I.pixel_x,I.pixel_y,I.mouse_opacity),(0,0,2))
        self.assertTrue(I.override);self.assertIn(I,m.C.images)
        self.assertEqual(tree.appearance.appearance_flags,16)
        self.assertEqual(len([i for i in m.P.owned_images if i.loc is tree]),1)
        self.assertTrue(m.P.refresh(m.S));self.assertIs(m.P.tree_images[tree],I)

    def test_fallback_denial_opacity_viewport_and_compositor_handoff(self):
        m=model();tree=atom(13,10,tree=True,opaque=True);m.include(tree)
        m.P.refresh(m.S);I=m.P.tree_images[tree]
        m.outcomes[tree]=0;m.P.refresh(m.S)
        self.assertNotIn(I,m.C.images);mask=m.P.images[tree]
        self.assertIs(mask.loc,tree);self.assertEqual(mask.mouse_opacity,0)
        m.outcomes[tree]=2;m.P.refresh(m.S);self.assertNotIn(mask,m.C.images)
        I=m.P.tree_images[tree];tree.opacity=False
        m.P.refresh(m.S);self.assertNotIn(I,m.C.images);self.assertIsNone(m.P.tree_images[tree])
        tree.opacity=True;m.P.refresh(m.S);I=m.P.tree_images[tree]
        tree.appearance=Identity(**{**vars(tree.appearance),'opacity':False})
        m.P.refresh(m.S);self.assertIsNot(m.P.tree_images[tree],I)
        I=m.P.tree_images[tree];m.grid.clear();m.P.refresh(m.S)
        self.assertNotIn(I,m.C.images);self.assertFalse(m.P.tree_images)
        m.include(tree);m.P.refresh(m.S);I=m.P.tree_images[tree]
        m.C.root_tree_presenter=N(retired=False,scene_active=True,owns_tree=lambda a:a is tree)
        m.P.refresh(m.S);self.assertNotIn(I,m.C.images)
        m.C.root_tree_presenter=None;m.P.refresh(m.S);I=m.P.tree_images[tree]
        m.V.eligible=lambda:False;m.P.refresh(m.S);self.assertNotIn(I,m.C.images)
        m.V.eligible=lambda:True;m.P.refresh(m.S);m.P.retire()
        self.assertFalse(m.C.images);self.assertIsNone(m.C.los_presenter)

    def test_edge_rooted_trees_match_compositor_discovery_radius(self):
        # Viewport radius 4 at (10,10): roots 3 to 6 tiles past the view can
        # still overhang it and need the unclipped copy without a compositor.
        m=model();edge=atom(19,10,tree=True,opaque=True);far=atom(21,10,tree=True,opaque=True)
        clutter=atom(19,11);m.include(edge);m.include(far);m.include(clutter)
        self.assertTrue(m.P.refresh(m.S))
        self.assertIn(m.P.tree_images[edge],m.C.images)
        self.assertIsNone(m.P.tree_images[far]);self.assertIsNone(m.P.images[clutter])
        m.outcomes[edge]=0;m.P.refresh(m.S);self.assertIn(m.P.images[edge],m.C.images)
        # An active compositor owns that discovery itself.
        m.outcomes[edge]=1;m.C.root_tree_presenter=N(retired=False,scene_active=True,owns_tree=lambda a:False)
        m.P.refresh(m.S);self.assertIsNone(m.P.tree_images[edge])

    def test_corner_viewport_scans_core_then_fallback_ring_in_order(self):
        m = model()
        m.V.body.x, m.V.body.y = 2, 24
        m.S.radius_x, m.S.radius_y = 3, 5
        core_tree = atom(7, 17, tree=True, opaque=True)
        wing_tree = atom(8, 17, tree=True, opaque=True)
        edge_tree = atom(11, 13, tree=True, opaque=True)
        far_tree = atom(12, 13, tree=True, opaque=True)
        for tree in (core_tree, wing_tree, edge_tree, far_tree):
            m.include(tree)
        wing_tree.loc.contents.insert(0, core_tree)
        visits = []
        decisions = []

        def locate(x, y, z):
            visits.append((x, y, z))
            return m.grid.get((x, y, z))

        def decide(target, _, operation):
            if operation == 'visual_tree':
                decisions.append(target)
            return 1

        m.env['locate'] = locate
        m.V.decision_snapshot = decide
        core = [(x, y, 1) for x in range(1, 8) for y in range(17, 26)]
        core_tiles = set(core)
        ring = [(x, y, 1) for x in range(1, 12) for y in range(13, 26)
                if (x, y, 1) not in core_tiles]

        self.assertTrue(m.P.refresh(m.S))
        self.assertEqual(visits, core + ring)
        self.assertEqual(decisions, [core_tree, wing_tree, edge_tree])
        self.assertEqual([image.loc for image in m.C.images], decisions)

        visits.clear()
        decisions.clear()
        m.C.root_tree_presenter = N(retired=False, scene_active=True, owns_tree=lambda _: False)
        self.assertTrue(m.P.refresh(m.S))
        self.assertEqual(visits, core)
        self.assertEqual(decisions, [core_tree])
        self.assertEqual([image.loc for image in m.C.images], decisions)

    def test_upper_cell_invalidation_is_synchronous_and_per_client(self):
        m=model();other=model();tree=atom(13,10,tree=True,opaque=True)
        m.include(tree);other.include(tree);m.P.refresh(m.S);other.P.refresh(other.S)
        I=m.P.tree_images[tree];other_I=other.P.tree_images[tree]
        # Door ray misses root footprint, but can conceal a second owned cell.
        door=atom(11,11);ordinary=atom(10,13);m.include(ordinary);m.P.refresh(m.S)
        m.P.invalidate(door,True)
        self.assertIsNone(m.P.tree_images[tree]);self.assertNotIn(I,m.C.images)
        self.assertIn(m.P.images[tree],m.C.images);self.assertIn(other_I,other.C.images)
        self.assertIsNone(m.P.images[ordinary])
        m.P.refresh(m.S);I=m.P.tree_images[tree]
        m.P.invalidate(atom(11,11))  # Transparent unrelated clutter preserves copy.
        self.assertIn(I,m.C.images)
        m.P.invalidate()  # Unknown/viewer context transition withdraws copy.
        self.assertNotIn(I,m.C.images)
        m.P.refresh(m.S);m.P.clear_images()
        self.assertFalse(m.C.images);self.assertFalse(m.P.tree_appearances)

    def test_full_refresh_reuses_both_kinds_of_invalidation_mask(self):
        class ClientImages(List):
            def __init__(self, items=()):
                super().__init__(items)
                self.additions = []

            def __ior__(self, other):
                self.additions.extend(other if isinstance(other, List) else [other])
                return super().__ior__(other)

        m = model()
        foreign = Identity()
        m.C.images = ClientImages([foreign])
        tree = atom(13, 13, tree=True, opaque=True)
        ordinary = atom(13, 12)
        ordinary.step_y = -24  # The blocker clips this mover but misses its turf.
        stale = atom(15, 15)
        newly_denied = atom(14, 14)
        for target in (tree, ordinary, stale, newly_denied):
            m.include(target)
        m.outcomes[stale] = 0
        self.assertTrue(m.P.refresh(m.S))
        old_tree = m.P.tree_images[tree]
        stale_mask = m.P.images[stale]

        m.P.invalidate(atom(12, 10), True)
        tree_mask = m.P.images[tree]
        ordinary_mask = m.P.images[ordinary]
        self.assertIsNotNone(tree_mask)
        self.assertIsNotNone(ordinary_mask)
        self.assertNotIn(old_tree, m.C.images)
        self.assertEqual(list(m.C.images), [foreign, stale_mask, tree_mask, ordinary_mask])
        self.assertTrue(m.P.owned_images[tree_mask], 'fallback tree mask must be keyed')
        self.assertTrue(m.P.owned_images[ordinary_mask], 'ordinary target mask must be keyed')

        m.outcomes.update({tree: 0, ordinary: 0, stale: 1, newly_denied: 0})
        m.C.images.additions.clear()
        self.assertTrue(m.P.refresh(m.S))
        new_mask = m.P.images[newly_denied]
        self.assertIs(m.P.images[tree], tree_mask)
        self.assertIs(m.P.images[ordinary], ordinary_mask)
        self.assertEqual(m.C.images.additions, [new_mask])
        self.assertEqual(list(m.C.images), [foreign, tree_mask, ordinary_mask, new_mask])
        self.assertEqual(list(m.P.owned_images), [ordinary_mask, tree_mask, new_mask])

        m.P.clear_images()
        self.assertEqual(list(m.C.images), [foreign])
        self.assertFalse(m.P.owned_images)

    def test_full_refresh_skips_empty_image_removals(self):
        class ClientImages(List):
            def __init__(self, items):
                super().__init__(items)
                self.removals = []

            def __isub__(self, other):
                self.removals.append(list(other))
                return super().__isub__(other)

        m = model()
        foreign = Identity()
        m.C.images = ClientImages([foreign])
        first = atom(12, 12)
        second = atom(13, 13)
        for target in (first, second):
            m.include(target)
            m.outcomes[target] = 0

        self.assertTrue(m.P.refresh(m.S))
        masks = [m.P.images[first], m.P.images[second]]
        self.assertTrue(m.P.refresh(m.S))
        self.assertEqual(m.C.images.removals, [])
        self.assertEqual(list(m.C.images), [foreign, *masks])

        m.outcomes.update({first: 1, second: 1})
        self.assertTrue(m.P.refresh(m.S))
        self.assertEqual(m.C.images.removals, [masks])
        self.assertEqual(list(m.C.images), [foreign])
        self.assertFalse(m.P.owned_images)

    def test_transparent_viewer_transaction_keeps_only_fresh_allowed_copies(self):
        m=model();tree=atom(13,10,tree=True,opaque=True);m.include(tree)
        m.P.refresh(m.S);image=m.P.tree_images[tree]
        for _ in range(10):
            m.P.invalidate(m.V.body,False,True)
            self.assertIn(image,m.C.images)
            self.assertTrue(m.P.refresh(m.S))
            self.assertIs(m.P.tree_images[tree],image)
        m.outcomes[tree]=0
        m.P.invalidate(m.V.body,False,True);m.P.refresh(m.S)
        self.assertNotIn(image,m.C.images)
        # The same call without the post-move transaction flag still revokes.
        m.outcomes[tree]=2;m.P.refresh(m.S);image=m.P.tree_images[tree]
        m.P.invalidate(m.V.body)
        self.assertNotIn(image,m.C.images)

    def test_deferred_copy_is_revoked_if_capture_or_policy_is_unavailable(self):
        for failure in ['capture','policy','revision']:
            m=model();tree=atom(13,10,tree=True,opaque=True);m.include(tree)
            m.P.refresh(m.S);image=m.P.tree_images[tree]
            m.P.invalidate(m.V.body,False,True)
            if failure=='capture':
                m.V.capture=lambda presentation:None
                snapshot=None
            elif failure=='policy':
                m.V.policy_key=lambda:'changed'
                snapshot=m.S
            else:
                m.V.revision+=1
                snapshot=m.S
            self.assertFalse(m.P.refresh(snapshot),failure)
            self.assertNotIn(image,m.C.images,failure)
            self.assertIsNone(m.P.tree_images[tree],failure)
            self.assertIn(m.P.images[tree],m.C.images,failure)

    def test_opaque_mover_replaces_withdrawn_copy_before_return_without_exposure(self):
        lifecycle=(ROOT/'code/modules/visibility/los_lifecycle.dm').read_text()
        def interval(source,denied):
            m=model();tree=atom(13,10,tree=True,opaque=True);m.include(tree)
            m.P.refresh(m.S);old=m.P.tree_images[tree]
            mover=atom(11,11,opaque=True)
            env=dict(CIV13_GEOMETRIC_LOS_CORE=True,list=List,ishuman=lambda a:False,
                     ismob=lambda a:False,get_turf=lambda a:a.loc,
                     los_active_contexts=List([m.V]),typed_iter=lambda x,t:x,
                     los_invalidate=lambda changed,possible=False,viewer_refresh=False:
                         (m.P.invalidate(changed,possible,viewer_refresh) or List([m.V])))
            after=adapter.project(source,'/proc/los_refresh_moved_viewer',
                                  'A, force_refresh=False, previous_contexts=None',env)
            def reconcile():
                m.C.los_dirty=not m.P.refresh(m.S)
            m.C.reconcile_geometric_los=reconcile
            m.V.owner=m.C
            m.P.invalidate(mover)  # Actual pre-write revocation.
            self.assertNotIn(old,m.C.images)
            if denied:m.outcomes[tree]=0
            after(mover)
            return m,tree
        visible,tree=interval(lifecycle,False)
        self.assertIn(visible.P.tree_images[tree],visible.C.images)
        hidden,tree=interval(lifecycle,True)
        self.assertIsNone(hidden.P.tree_images[tree])
        self.assertIn(hidden.P.images[tree],hidden.C.images)
        start=lifecycle.index('\tif(A.opacity)')
        end=lifecycle.index('\tif(!M)',start)
        waiting,tree=interval(lifecycle[:start]+lifecycle[end:],False)
        self.assertIsNone(waiting.P.tree_images[tree])
        self.assertTrue(waiting.C.los_dirty)

    def test_omission_controls_catch_each_confirmed_fallback_gap(self):
        source=SOURCE.read_text()
        m=model(source.replace('I.appearance_flags &= ~TILE_BOUND','I.appearance_flags |= TILE_BOUND'))
        tree=atom(13,10,tree=True,opaque=True);m.include(tree);m.P.refresh(m.S)
        self.assertTrue(m.P.tree_images[tree].appearance_flags & 16)
        start=source.index('\tif(!changed || changed == context.body')
        end=source.index('\t// Before a blocker write/move',start)
        m=model(source[:start]+source[end:]);tree=atom(13,10,tree=True,opaque=True)
        m.include(tree);m.P.refresh(m.S);I=m.P.tree_images[tree]
        m.P.invalidate(atom(11,11),True);self.assertIn(I,m.C.images)


if __name__=='__main__':unittest.main()
