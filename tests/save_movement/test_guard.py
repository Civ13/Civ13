"""Source-bound save admission, movement and in-place sleep regressions."""
from types import MethodType, SimpleNamespace as NS
import re
import unittest

from source_adapter import ROOT, extract, project, read

MOVABLE = 'code/game/atoms_movable.dm'
FUNCTIONS = 'code/modules/persistence/functions.dm'
HELPERS = 'code/game/mob/living/carbon/human/human_helpers.dm'
DAMAGE = 'code/game/mob/mob_damage.dm'


class LightSource(NS):
    """Fixture for the engine-managed datum and its registered emitter."""


class Area:
    def __init__(self, admin=False):
        self.admin = admin
    def Entered(self, *args):
        pass
    def Exited(self, *args):
        pass


class Atom:
    """Engine boundary: ancestry, contents, raw loc, Entered/Exited callbacks."""
    def __init__(self, loc=None, turf=False, xyz=(0, 0, 0), human=False):
        self.contents, self._loc = [], None
        self.light_sources = None
        self.loc = loc
        self.turf, self.xyz, self.human = turf, xyz, human
        self.gcDestroyed = self.gc_destroyed = False
        self.sleeping = self.stat = 0
        self.inducedSSD = self.buckled = False
        self.s_active = None
        self.lastx = self.lasty = self.lastz = 0
        self.on_entry = self.on_release = self.on_drop = None
        self.drop_calls = self.sleep_calls = 0
        self.throw_flight_token = self.throw_launch_source = None
        self.throw_launch_dx = self.throw_launch_dy = self.throw_launch_x = self.throw_launch_y = None
    @property
    def loc(self):
        return self._loc
    @loc.setter
    def loc(self, target):
        if isinstance(self._loc, Atom):
            self._loc.contents.remove(self)
        self._loc = target
        if isinstance(target, Atom):
            target.contents.append(self)
    @property
    def x(self):
        return self.xyz[0] if self.turf else (self.loc.x if getattr(self.loc, 'turf', False) else 0)
    @property
    def y(self):
        return self.xyz[1] if self.turf else (self.loc.y if getattr(self.loc, 'turf', False) else 0)
    @property
    def z(self):
        return self.xyz[2] if self.turf else (self.loc.z if getattr(self.loc, 'turf', False) else 0)
    def __iter__(self):
        return iter(self.contents.copy())
    def Entered(self, *args):
        if self.on_entry:
            self.on_entry(*args)
    def Exited(self, *args):
        pass
    def Uncrossed(self, *args):
        pass
    def Crossed(self, *args):
        pass
    def release_protected_sleep_buckle(self):
        return self.on_release() if self.on_release else True
    def drop_item(self):
        self.drop_calls += 1
        if self.on_drop:
            self.on_drop()
    def sleep_update(self):
        self.sleep_calls += 1


def get_turf(atom):
    while isinstance(atom, Atom) and not atom.turf:
        atom = atom.loc
    return atom if isinstance(atom, Atom) and atom.turf else None


class Fixture:
    def __init__(self, movable_source=None, operation_source=None):
        self.save_results = []
        # Inert lifecycle boundary: save guards execute the real relocation
        # body; paper-session observer behavior belongs to paper_documents.
        self.paper_notifications = []
        self.load_dilation_resets = []
        self.env = dict(storey_fitting_drop=lambda *args: None, persistence_active_operation=None, persistence_save_in_progress=False, persistence_admission_identity=None,
                        persistence_load_recovery_required=False, world_z_budget=NS(active=False),
                        processes=NS(time_track=NS(ignore_load_dilation=lambda: self.load_dilation_resets.append(
                            self.env["persistence_active_operation"].kind))),
                        # Practice rooms own no saved state; their close hook is covered by tests/practice_rooms.
                        practice_rooms_close_for_save=lambda: True,
                        # A tutorial region never saves; these worlds are not one.
                        tutorial_region_here=lambda: False,
                        # Per-level input holds (restart_transaction.dm) are pinned in test_level_freeze.py.
                        persistence_release_all_levels=lambda: None,
                        lazy_ref_settle_waiting=lambda *args: None,
                        persistence_restart=NS(startup_hold=False, busy=False, exists=lambda: False),
                        subtile_pull_ownership=NS(save_ready=lambda: True, retire_member=lambda actor: None,
                                                  resolve_quiet=lambda reason, admission: True),
                        get_turf=get_turf, isturf=lambda a: isinstance(a, Atom) and a.turf,
                        isnull=lambda value: value is None,
                        ishuman=lambda a: a.human, ADMIN_AREA='admin',
                        # The animals' index of who is near (npc_lod/spatial_index.dm) holds no saved state.
                        isliving=lambda a: a.human, npc_spatial_index_mob=lambda mob: None, npc_spatial_unindex_mob=lambda mob: None,
                        istype=lambda a, kind: isinstance(a, Area) and a.admin,
                        list=lambda *args: args, EXCEPTION=RuntimeError,
                        typed_iter=lambda values, kind: [a for a in values if kind == '/atom/movable' or
                                                        (kind == '/obj' and not a.human) or
                                                        (kind == '/mob' and a.human) or
                                                        (kind == '/datum/light_source' and isinstance(a, LightSource))],
                        CONSCIOUS=0, UNCONSCIOUS=1, DEAD=2, world=NS(time=42, timeofday=42),
                        to_chat=lambda *args: None, SPAN_WARNING=lambda text: text,
                        paper_authoring_notify=lambda source, reason: self.paper_notifications.append((source, reason, source.loc)),
                        item_pile_moved=lambda source, origin, destination: None,
                        open_air_view_any=False, open_air_view_moved=lambda source, origin: None,
                        record_save_outcome=self.save_results.append,
                        notify_world_save=lambda event, operation, success=False: None)
        self.area, self.admin = Area(), Area(True)
        self.sleep = Atom(self.admin, turf=True, xyz=(1, 1, 1))
        self.home = Atom(self.area, turf=True, xyz=(3, 2, 2))
        self.same = Atom(self.area, turf=True, xyz=(4, 2, 2))
        self.other = Atom(self.area, turf=True, xyz=(3, 2, 3))
        self.same_plane = Atom(self.area, turf=True, xyz=(3, 2, 1))
        self.env['locate'] = lambda x, y, z: next((t for t in (self.sleep, self.home, self.same, self.other, self.same_plane) if t.xyz == (x, y, z)), None)
        movable = movable_source or read(MOVABLE)
        functions = operation_source or read(FUNCTIONS)
        self.env['persistence_save_active'] = project(functions, '/proc/persistence_save_active', '', self.env)
        self.env['persistence_sleep_transfer_blocked'] = project(functions, '/proc/persistence_sleep_transfer_blocked', '', self.env)
        self.env['persistence_live_contents'] = project(movable, '/proc/persistence_live_contents', 'container', self.env)
        self.allow = project(movable, '/proc/persistence_movement_allowed', 'mover, destination', self.env)
        self.env['persistence_movement_allowed'] = self.allow
        self.env['is_protected_sleep_location'] = project(read(HELPERS), '/proc/is_protected_sleep_location', 'location', self.env)
        self.move = project(movable, '/atom/movable/proc/forceMove', 'src, destination, special_event=None, throw_hop_token=None', self.env, True)
        self.clear_launch = project(movable, '/atom/movable/proc/clear_throw_launch', 'src', self.env, True)
        self.raw = project(movable, '/atom/movable/proc/persistence_set_loc', 'src, destination', self.env, True)
        self.zmove = project(movable, '/atom/movable/proc/persistence_set_z', 'src, target_z', self.env, True)
        self.enter = project(read(HELPERS), '/mob/living/human/proc/enter_bed_sleep', 'src', self.env, True)
        self.sleep_methods = {name: project(read(DAMAGE), '/mob/proc/' + name, 'src, amount', self.env, True)
                              for name in ('Sleeping', 'SetSleeping', 'AdjustSleeping')}
        self.stat = project(read('code/game/mob/mob.dm'), '/mob/proc/set_stat', 'src, new_stat', self.env, True)
        self.begin = project(functions, '/proc/begin_persistence_operation', 'storage, kind, transaction=None', self.env)
        self.env['begin_persistence_operation'] = self.begin
        self.op_methods = {name: project(functions, 'proc/' + name, args, self.env, True)
                           for name, args in (('current', 'src, expected_storage, expected_kind'),
                                              ('enter_backend', 'src, expected_storage, expected_kind'),
                                              ('enter_contents', 'src, expected_storage, expected_kind'),
                                              ('finish', 'src, success'),
                                              ('withdraw', 'src'))}
        self.env['new_operation'] = self.operation
        self.backend = project(functions, '/map_storage/proc/run_world_operation', 'src, kind, operation=None', self.env, True)
        self.store = NS(dimension_recovery_required=False, dimension_budget_hold=False, debug_recovery_hold=False, ship_placement_fault=False,
                        report_save_child_capture_failure=lambda operation: None)
    def operation(self):
        op = NS(storage=None, kind=None, admission_identity=object(), backend_started=False, contents_started=False,
                mutation_started=False, restoring_players=False)
        for name, function in self.op_methods.items():
            setattr(op, name, MethodType(function, op))
        return op
    def actor(self, loc=None, human=True):
        actor = Atom(loc or self.home, human=human)
        for name, method in dict(forceMove=self.move, clear_throw_launch=self.clear_launch, persistence_set_loc=self.raw,
                                 persistence_set_z=self.zmove,
                                 set_stat=self.stat, **self.sleep_methods).items():
            setattr(actor, name, MethodType(method, actor))
        return actor


class GuardTests(unittest.TestCase):
    def test_pull_hold_rejects_save_before_backend_or_failure_reset(self):
        f = Fixture()
        calls, messages, writes = [], [], []
        def resolve_quiet(reason, admission):
            # Settling runs under this save's own reservation, never unheld.
            calls.append(('resolve:' + reason, admission is f.env['persistence_active_operation'],
                          f.env['persistence_save_in_progress'], admission.backend_started))
            return True
        f.env['subtile_pull_ownership'].save_ready = lambda: calls.append('checkpoint') or False
        f.env['subtile_pull_ownership'].resolve_quiet = resolve_quiet
        f.env['to_chat'] = lambda target, text: messages.append(text)
        f.env['new_operation'] = lambda: calls.append('new_operation') or f.operation()
        prior = object()
        f.store.last_save_reference_failure = prior
        f.store.save_world_contents = lambda operation: writes.append(operation) or True
        self.assertFalse(f.backend(f.store, 'save'))
        # The unstarted reservation is withdrawn: no operation or save flag remains.
        self.assertIsNone(f.env['persistence_active_operation'])
        self.assertFalse(f.env['persistence_save_in_progress'])
        self.assertIs(f.store.last_save_reference_failure, prior)
        self.assertEqual(writes, [])
        self.assertEqual(calls, ['new_operation', ('resolve:save_admission', True, True, False), 'checkpoint'])
        self.assertEqual(messages, ['Map save held: a smooth pull requires an aligned checkpoint.'])
        # A settle that cannot validate final positions holds without a checkpoint read.
        f.env['subtile_pull_ownership'].resolve_quiet = lambda reason, admission: calls.append('unsettled') and False
        self.assertIsNone(f.begin(f.store, 'save'))
        self.assertEqual(calls[-1], 'unsettled')
        self.assertIsNone(f.env['persistence_active_operation'])
        self.assertFalse(f.env['persistence_save_in_progress'])
        f.env['subtile_pull_ownership'].resolve_quiet = resolve_quiet
        del calls[:]
        # Loads retain their original admission; this is not a new global lock.
        operation = f.begin(f.store, 'load')
        self.assertEqual(calls, ['new_operation'])
        self.assertEqual(operation.kind, 'load')
        operation.finish(True)
        # Releasing all pair holds restores normal save admission.
        f.env['subtile_pull_ownership'].save_ready = lambda: True
        operation = f.begin(f.store, 'save')
        self.assertEqual(operation.kind, 'save')
        operation.finish(True)

    def test_stomach_release_frees_a_sleeper_in_place(self):
        f = Fixture()
        host = f.actor()
        sleeper, contained = f.actor(host), f.actor(host)
        class Contents(list):
            def Copy(self):
                return Contents(self)
            def Remove(self, value):
                self.remove(value)
        host.stomach_contents = Contents([sleeper, contained])
        self.assertTrue(f.enter(sleeper))
        release = project(read('code/game/mob/living/carbon/carbon.dm'),
                          '/mob/living/human/proc/release_stomach_contents', 'src', f.env, True)
        f.begin(f.store, 'save')
        self.assertTrue(release(host))
        self.assertIs(sleeper.loc, f.home)
        self.assertTrue(sleeper.inducedSSD)
        self.assertIs(contained.loc, f.home)
        self.assertEqual(host.stomach_contents, [])

    def test_actual_movable_destroy_retires_nested_contents_before_detaching(self):
        f = Fixture()
        retired = []
        f.env['subtile_pull_ownership'].retire_member = retired.append
        f.env.update(parent=lambda: 0, istype=lambda value: isinstance(value, Atom),
                     GC_CURRENTLY_BEING_QDELETED=-1, QDEL_HINT_LETMELIVE=1, COMSIG_QDELETING='qdeleting', force=False,
                     SEND_SIGNAL=lambda *_: 0,
                     ground_placing=False, streamed_ground=None, ground_mark=None,  # no streamed map here
                     core_hooks=lambda: NS(qdel_destroy=lambda thing, force: thing.Destroy()))
        # Execute the core's production qdel up to its post-Destroy boundary.
        # Queueing/hard deletion after this boundary is an engine adapter.
        source = read('core/core/datums/datum.dm')
        start = source.index('/proc/qdel(')
        end = source.index('\n\tif (!D) // Destroy() deleted it natively', start)
        retire = project(source[start:end], '/proc/qdel', 'D', f.env)
        f.env['qdel'] = retire
        # The core's /atom/movable/Destroy() destroys what is held; Civ13's calls it before it detaches.
        held = project(source.replace('..()', 'parent()').replace('if (. ==', 'if (result =='), '/atom/movable/Destroy', 'src', f.env, True)
        destroy = project(read(MOVABLE).replace('..()', 'held_destroy(src)'), '/atom/movable/Destroy', 'src',
                          dict(f.env, held_destroy=held), True)
        box = f.actor(human=False)
        inner, human = f.actor(box, human=False), f.actor(box)
        item = f.actor(inner, human=False)
        for atom in (box, inner, human, item):
            atom.pulledby = None
            atom.Destroy = MethodType(destroy, atom)
        f.begin(f.store, 'save')
        retire(box)
        self.assertEqual(set(retired), {box, inner, human, item})
        self.assertLess(retired.index(box), retired.index(inner))
        self.assertLess(retired.index(inner), retired.index(item))
        for atom in (box, inner, human, item):
            self.assertEqual(atom.gc_destroyed, -1)
            self.assertIsNone(atom.loc)
            self.assertEqual(atom.contents, [])
        destroy_call = ('var/hint = hooks.qdel_destroy(D, force)'
                        if 'var/hint = hooks.qdel_destroy(D, force)' in source[start:]
                        else 'var/hint = core_hooks().qdel_destroy(D, force)')
        self.assertLess(source.index('D.gc_destroyed = GC_CURRENTLY_BEING_QDELETED', start),
                        source.index(destroy_call, start))

    def test_closet_dump_keeps_live_contents_on_original_level_while_saving(self):
        f = Fixture()
        box, human = f.actor(human=False), f.actor()
        human.loc = box
        human.client = None
        item = f.actor(box, human=False)
        dump = project(read('code/game/objects/structures/crates_lockers/closets.dm'),
                       '/obj/structure/closet/proc/dump_contents', 'src, retained_item=None', f.env, True)
        f.begin(f.store, 'save')
        box.gc_destroyed = -1
        dump(box)
        self.assertIs(human.loc, f.home)
        self.assertIs(item.loc, f.home)
        self.assertEqual(box.contents, [])
        self.assertTrue(box.forceMove(None))

    def test_transport_cancellation_releases_controls_without_waiting(self):
        f = Fixture()
        floor = NS(opacity=True, density=True, has_opaque_atom=True)
        floor.recalc_atom_opacity = lambda: setattr(floor, 'has_opaque_atom', floor.opacity)
        floor.reconsider_lights = lambda: None
        f.env.update(range=lambda distance, source: [floor], typed_iter=lambda values, kind: values,
                     orange=lambda distance, source: [], los_invalidate=lambda turf, possible_opacity: None)
        lever = NS(position='launched', icon_state='lever_pulled', none_state='lever_none', next_activation=400)
        source = read('code/modules/1713/transporter/lever.dm')
        set_ramps_blocked = project(source, '/obj/structure/transport_lever/proc/set_ramps_blocked',
                                    'src, blocked', f.env)
        lever.set_ramps_blocked = MethodType(set_ramps_blocked, lever)
        cancel = project(source,
                         '/obj/structure/transport_lever/proc/cancel_save_transfer', 'src, previous_position', f.env, True)
        self.assertFalse(cancel(lever, 'docked'))
        self.assertEqual((lever.position, lever.icon_state, lever.next_activation), ('docked', 'lever_none', 42))
        self.assertEqual((floor.opacity, floor.density), (False, False))

    def test_warning_is_once_per_admitted_save_including_direct_api(self):
        f = Fixture()
        messages = []
        f.env['to_chat'] = lambda target, message: messages.append(message)
        first = f.begin(f.store, 'save')
        self.assertIn('Stairs, ladders and other level changes are blocked until it finishes', messages[0])
        self.assertIsNone(f.begin(f.store, 'save'))
        self.assertEqual(len(messages), 1)
        first.finish(False)
        f.begin(f.store, 'load').finish(True)
        self.assertEqual(len(messages), 1)
        f.begin(f.store, 'save')
        self.assertEqual(len(messages), 2)
        ticker = extract(read(FUNCTIONS), '/datum/controller/gameticker/proc/savemap')
        self.assertNotIn('SAVING THE MAP!', ticker)

    def test_admission_identity_survives_completed_operation_and_rejected_attempt(self):
        f = Fixture()
        old = f.env['persistence_admission_identity']
        save = f.begin(f.store, 'save')
        first = f.env['persistence_admission_identity']
        self.assertIs(first, save.admission_identity)
        self.assertIsNot(first, old)
        self.assertIsNone(f.begin(f.store, 'save'))
        self.assertIs(f.env['persistence_admission_identity'], first)
        save.finish(True)
        self.assertFalse(f.env['persistence_save_in_progress'])
        self.assertIs(f.env['persistence_admission_identity'], first)
        load = f.begin(f.store, 'load')
        self.assertIs(f.env['persistence_admission_identity'], load.admission_identity)
        self.assertIsNot(f.env['persistence_admission_identity'], first)
        load.finish(True)

    def test_hands_refuse_before_slot_changes_and_accept_already_contained_items(self):
        for side in ('l', 'r'):
            f = Fixture()
            human, item = f.actor(), f.actor(f.other, human=False)
            events = []
            setattr(human, side + '_hand', None)
            setattr(human, 'update_inv_' + side + '_hand', lambda: events.append('hud'))
            item.equipped = item.add_fingerprint = item.on_changed_slot = lambda *args: events.append('equipped')
            # prosthetic_hand_can_hold (arm_prostheses.dm): a real hand holds anything.
            f.env.update(parent=lambda: True, prosthetic_hand_can_hold=lambda W, hand: True,
                         exercise_hand_equipped=lambda: events.append('exercise-hand'),
                         **{'slot_' + side + '_hand': side})
            # Parent dispatch is an explicit engine boundary; the entire child body runs.
            source = read('code/game/mob/living/carbon/human/human.dm').replace('..()', 'parent()')
            put = project(source, '/mob/living/human/put_in_' + side + '_hand', 'src, W', f.env, True)
            op = f.begin(f.store, 'save')
            self.assertFalse(put(human, item))
            self.assertIsNone(getattr(human, side + '_hand'))
            self.assertEqual(events, [])
            self.assertIs(item.loc, f.other)
            op.finish(True)
            self.assertTrue(put(human, item))
            self.assertIs(getattr(human, side + '_hand'), item)
            self.assertEqual(events.count('exercise-hand'), 1)
            setattr(human, side + '_hand', None)
            self.assertTrue(put(human, item))  # forceMove itself reports FALSE for no-op
            self.assertEqual(events.count('exercise-hand'), 2)

    def test_safe_equip_refusal_does_not_delete_and_propagates_actual_result(self):
        f = Fixture()
        human, item = f.actor(), f.actor(f.other, human=False)
        events = []
        f.env.update(istype=lambda value: isinstance(value, Atom), qdel=lambda value: events.append('delete'),
                     to_chat=lambda *args: events.append('message'))
        item.mob_can_equip = lambda *args: events.append('equip-check') or True
        human.equip_to_slot = lambda *args: events.append('equip') or False
        equip = project(read('code/game/mob/inventory.dm'), '/mob/proc/equip_to_slot_if_possible',
                        'src, W, slot, del_on_fail=False, disable_warning=False, redraw_mob=True', f.env, True)
        op = f.begin(f.store, 'save')
        events.clear()  # admission itself emits the required save warning
        self.assertFalse(equip(human, item, 1, True))
        self.assertEqual(events, [])
        op.finish(False)
        self.assertFalse(equip(human, item, 1))
        self.assertEqual(events, ['equip-check', 'equip'])

    def test_extraction_hand_guard_survives_save_movement_projection(self):
        f = Fixture()
        human, item = f.actor(), f.actor(f.other, human=False)
        calls = []
        human.l_hand = None
        human.update_inv_l_hand = lambda: None
        item.equipped = item.add_fingerprint = item.on_changed_slot = lambda *args: None
        item.extraction_surface_source = NS(service=None)
        f.env.update(parent=lambda: True, slot_l_hand='l')
        source = read('code/game/mob/living/carbon/human/human.dm').replace('..()', 'parent()')
        put = project(source, '/mob/living/human/put_in_l_hand', 'src, W', f.env, True)
        self.assertFalse(put(human, item))
        item.extraction_surface_source.service = NS(movement_allowed=lambda *args: calls.append(args) or False)
        self.assertFalse(put(human, item))
        self.assertEqual(calls, [(item, human)])
        self.assertIs(item.loc, f.other)
        self.assertIsNone(human.l_hand)

    def test_active_explosive_nullspace_commit_refuses_save_and_retries(self):
        f = Fixture()
        human, charge = f.actor(), f.actor(human=False)
        commit = project(read('code/game/objects/items/weapons/explosives.dm'),
                         '/obj/item/weapon/plastique/proc/commit_planting', 'src, user', f.env, True)
        op = f.begin(f.store, 'save')
        self.assertFalse(commit(charge, human))
        self.assertEqual(human.drop_calls, 0)
        self.assertIs(charge.loc, f.home)
        op.finish(False)
        human.on_drop = lambda: f.begin(f.store, 'save')
        self.assertFalse(commit(charge, human))
        self.assertIs(charge.loc, f.home)
        f.env['persistence_active_operation'].finish(True)
        human.on_drop = None
        self.assertTrue(commit(charge, human))
        self.assertIsNone(charge.loc)

    def test_operating_table_refuses_before_resting_or_announcing(self):
        f = Fixture()
        human, table = f.actor(), f.actor(f.other, human=False)
        events = []
        human.resting = False
        human.visible_message = lambda *args: events.append('message')
        f.env.update(visible_message=lambda *args: events.append('message'),
                     add_fingerprint=lambda *args: events.append('fingerprint'))
        take = project(read('code/game/objects/structures/optable.dm'), '/obj/structure/optable/proc/take_victim', 'src, C, user', f.env, True)
        operation = f.begin(f.store, 'save')
        self.assertFalse(take(table, human, human))
        self.assertFalse(human.resting)
        self.assertEqual(events, [])
        self.assertIs(human.loc, f.home)
        operation.finish(True)
        take(table, human, human)
        self.assertTrue(human.resting)
        self.assertIs(human.loc, f.other)

    def test_football_preflight_is_noop_for_cross_z_but_allows_same_z_save_reset(self):
        f = Fixture()
        human, ball = f.actor(), f.actor(human=False)
        human.original_job = NS(spawn_location='player-spawn')
        human.football = ball
        events = []
        class Client:
            def __lshift__(self, value):
                events.append('sound')
        human.client = Client()
        ball.owner, ball.last_owner = human, None
        class World:
            time = 42
            def __iter__(self):
                return iter([ball])
        def typed(values, kind):
            return [a for a in values if kind == '/atom/movable' or
                    (kind.startswith('/mob') and a.human) or
                    (kind.startswith('/obj') and not a.human)]
        f.env.update(world=World(), player_list=[human], typed_iter=typed,
                     latejoin_turfs={'player-spawn': [f.same], 'football': [f.other]},
                     list=lambda *args: tuple(args) if args else {}, pick=lambda values: values[0],
                     sound=lambda *args, **kwargs: 'whistle', to_chat=lambda *args: events.append('message'),
                     deferred=lambda delay: False)
        source = read('code/game/objects/map_metadata/football.dm')
        points = project(source, '/obj/map_metadata/football/proc/goal_return_points', 'src', f.env, True)
        f.env['goal_return_points'] = lambda: points(metadata)
        reset = project(source, '/obj/map_metadata/football/proc/reset_ball', 'src', f.env, True)
        metadata = NS(stopped=False, stopped_until=0)
        f.begin(f.store, 'save')
        events.clear()  # distinguish match effects from the save announcement
        self.assertFalse(reset(metadata))
        self.assertEqual((metadata.stopped, metadata.stopped_until), (False, 0))
        self.assertEqual(events, [])
        self.assertIs(ball.owner, human)
        self.assertIs(human.loc, f.home)
        f.env['latejoin_turfs']['football'] = [f.same]
        self.assertTrue(reset(metadata))
        self.assertIs(human.loc, f.same)
        self.assertIs(ball.loc, f.same)
        self.assertIsNone(ball.owner)
        self.assertIsNone(human.football)
        self.assertTrue(metadata.stopped)

    def test_area_callback_refusal_does_not_update_covers_and_can_retry(self):
        f = Fixture()
        cover, human = f.actor(human=False), f.actor()
        cover.is_cover = True
        events = []
        cover.updateturf = lambda: events.append('cover-update')
        teleporter, callback = self.area_teleporter(f, [cover, human])
        operation = f.begin(f.store, 'save')
        callback(teleporter)
        self.assertEqual(events, [])
        self.assertIs(cover.loc, f.home)
        self.assertIs(human.loc, f.home)
        self.assertEqual(teleporter.movement_location, 'DOWN')
        operation.finish(True)
        callback(teleporter)
        self.assertEqual(events, ['cover-update'])
        self.assertIs(cover.loc, f.other)
        self.assertIs(human.loc, f.other)
        # Up is spent until the area comes back down.
        self.assertEqual(teleporter.movement_location, 'UP')
        callback(teleporter)
        self.assertIs(human.loc, f.other)

    def area_teleporter(self, f, scope):
        source = read('code/modules/multiz/area_teleporter.dm')
        f.env.update(get_area=lambda source: source.scope, deferred=lambda ticks: True,
                     CALLBACK=lambda *args: args, PROC_REF=lambda name: name,
                     retry_area_members='retry_area_members')
        teleporter = NS(movement_location='DOWN', scope=scope, timers=[])
        f.env['addtimer'] = lambda callback, delay: teleporter.timers.append((callback, delay))
        for name, args in (('move_area_members', 'src, target_z, dz, keep_teleporters'),
                           ('area_member_can_move', 'src, member, target_z, dz'),
                           ('area_member_move', 'src, member, target_z, dz'),
                           ('area_member_destination', 'src, member, target_z, dz')):
            setattr(teleporter, name, MethodType(project(source, '/obj/effect/area_teleporter/proc/' + name, args, f.env, True), teleporter))
        return teleporter, project(source, '/obj/effect/area_teleporter/proc/Simple_Up', 'src', f.env, True)

    def test_area_missing_destination_moves_nobody(self):
        f = Fixture()
        cover, human = f.actor(human=False), f.actor(f.same)
        teleporter, callback = self.area_teleporter(f, [cover, human])
        # f.other sits above f.home; nothing is above f.same, so the whole batch is refused.
        callback(teleporter)
        self.assertIs(cover.loc, f.home)
        self.assertIs(human.loc, f.same)
        self.assertEqual(teleporter.movement_location, 'DOWN')
        self.assertEqual(teleporter.timers, [])

    def test_area_member_refused_part_way_is_retried(self):
        f = Fixture()
        cover, human = f.actor(human=False), f.actor()
        cover.is_cover = False
        human.persistence_set_loc = lambda destination: False
        teleporter, callback = self.area_teleporter(f, [cover, human])
        callback(teleporter)
        self.assertIs(cover.loc, f.other)
        self.assertIs(human.loc, f.home)
        self.assertEqual(teleporter.movement_location, 'UP')
        self.assertEqual(len(teleporter.timers), 1)
        (_, proc, left, target_z, dz, attempt), delay = teleporter.timers[0]
        self.assertEqual((proc, tuple(left), target_z, dz, attempt, delay),
                         ('retry_area_members', (human,), None, 1, 1, 50))

    def test_old_sleep_zone_no_longer_forces_sleep(self):
        f = Fixture()
        box = f.actor(f.sleep, human=False)
        for visitor in (f.actor(f.sleep), f.actor(box)):
            visitor.sleeping = 3
            for _ in range(100):
                visitor.AdjustSleeping(-1)
            self.assertEqual(visitor.sleeping, 0)
            visitor.Sleeping(0)
            visitor.SetSleeping(0)
            visitor.set_stat(0)
            self.assertEqual((visitor.sleeping, visitor.stat), (0, 0))
        visitor = f.actor(f.sleep)
        operation = f.begin(f.store, 'save')
        self.assertFalse(visitor.forceMove(f.home))
        operation.finish(True)
        self.assertTrue(visitor.forceMove(f.home))
        visitor.SetSleeping(0)
        visitor.set_stat(0)
        self.assertEqual((visitor.sleeping, visitor.stat), (0, 0))

    def test_sleep_waits_for_every_save_phase_and_stays_in_place(self):
        f = Fixture()
        human = f.actor(f.same_plane)
        for phase in ('preparation', 'backend', 'contents', 'cleanup'):
            with self.subTest(phase=phase):
                operation = f.begin(f.store, 'save')
                if phase != 'preparation':
                    operation.enter_backend(f.store, 'save')
                if phase in ('contents', 'cleanup'):
                    operation.enter_contents(f.store, 'save')
                # Prove helpers are not relying on the compatibility flag.
                f.env['persistence_save_in_progress'] = False
                self.assertTrue(f.allow(human, f.sleep))  # generic same-z motion
                self.assertFalse(f.enter(human))
                self.assertFalse(human.inducedSSD)
                self.assertIs(human.loc, f.same_plane)
                operation.finish(False)
        self.assertTrue(f.enter(human))
        self.assertIs(human.loc, f.same_plane)
        self.assertTrue(human.inducedSSD)

    def test_retired_and_nullspace_carriers_cannot_launder_live_contents(self):
        f = Fixture()
        box = f.actor(human=False)
        retired_inner = f.actor(box, human=False)
        human = f.actor(retired_inner)
        box.gc_destroyed = retired_inner.gc_destroyed = -1
        operation = f.begin(f.store, 'save')
        self.assertFalse(box.forceMove(None))
        self.assertIs(get_turf(human), f.home)
        self.assertFalse(box.forceMove(f.other))
        operation.finish(False)
        box.loc = None  # already unplaced carrier at next admission
        f.begin(f.store, 'save')
        self.assertFalse(box.forceMove(f.other))
        box.gc_destroyed = retired_inner.gc_destroyed = False
        self.assertFalse(box.persistence_set_loc(f.other))
        self.assertIs(human.loc, retired_inner)
        fresh = Atom()
        fresh.forceMove = MethodType(f.move, fresh)
        fresh.clear_throw_launch = MethodType(f.clear_launch, fresh)
        self.assertTrue(fresh.forceMove(f.other))  # empty creation exception
        fresh.gc_destroyed = -1
        self.assertTrue(fresh.forceMove(None))  # empty deletion exception
        self.assertFalse(fresh.forceMove(f.home))

    def test_success_false_and_exception_keep_guard_through_backend_and_cleanup(self):
        for outcome in (True, False, RuntimeError('cancelled/failing writer')):
            with self.subTest(outcome=outcome):
                f = Fixture()
                observed = []
                def backend(operation):
                    observed.append(f.env['persistence_active_operation'] is operation)
                    self.assertIsNone(f.begin(f.store, 'save'))
                    self.assertFalse(f.allow(f.actor(), f.other))
                    self.assertTrue(operation.enter_contents(f.store, 'save'))
                    if isinstance(outcome, Exception):
                        raise outcome
                    return outcome
                def cleanup():
                    observed.append(f.env['persistence_active_operation'] is not None)
                f.store.save_world_contents = backend
                f.store.cleanup_world_operation = cleanup
                if isinstance(outcome, Exception):
                    with self.assertRaisesRegex(RuntimeError, 'cancelled'):
                        f.backend(f.store, 'save')
                else:
                    self.assertEqual(f.backend(f.store, 'save'), outcome)
                self.assertTrue(all(observed))
                self.assertEqual(f.save_results, [outcome is True])
                self.assertEqual(len(observed), 1 if outcome is True else 2)
                self.assertIsNone(f.env['persistence_active_operation'])
                self.assertFalse(f.env['persistence_save_in_progress'])
                self.assertTrue(f.allow(f.actor(), f.other))

    def test_stale_finish_overlap_reentry_and_load_recovery(self):
        f = Fixture()
        first = f.begin(f.store, 'save')
        self.assertIsNone(f.begin(f.store, 'save'))
        self.assertTrue(first.enter_backend(f.store, 'save'))
        self.assertFalse(first.enter_backend(f.store, 'save'))
        self.assertTrue(first.finish(False))  # cancellation before writer
        second = f.begin(f.store, 'save')
        self.assertFalse(f.backend(f.store, 'save', first))
        self.assertFalse(first.finish(True))
        self.assertIs(f.env['persistence_active_operation'], second)
        self.assertFalse(f.allow(f.actor(), f.other))
        second.finish(True)
        self.assertEqual(f.load_dilation_resets, [])
        load = f.begin(f.store, 'load')
        self.assertEqual(f.load_dilation_resets, ['load'])
        self.assertIsNone(f.begin(f.store, 'load'))
        self.assertEqual(f.load_dilation_resets, ['load'])
        self.assertTrue(f.allow(f.actor(), f.other))
        load.enter_backend(f.store, 'load')
        load.finish(False)
        self.assertTrue(f.env['persistence_load_recovery_required'])
        self.assertTrue(f.env['persistence_save_in_progress'])

    def test_cleanup_exceptions_still_release_only_the_owned_guard(self):
        f = Fixture()
        attempts, logs = [], []
        class Log:
            def __lshift__(self, message):
                logs.append(message)
        f.env['world'] = NS(log=Log())
        cleanup = project(read(FUNCTIONS), '/map_storage/proc/cleanup_world_operation', 'src', f.env, True)
        def failing_cleanup(label):
            def callback():
                self.assertIsNotNone(f.env['persistence_active_operation'])
                attempts.append(label)
                raise RuntimeError(label)
            return callback
        def roof_cleanup():
            self.assertIsNotNone(f.env['persistence_active_operation'])
            attempts.append('roof')
        f.store.clear_saved_roof_areas = roof_cleanup
        f.store.clear_saved_zones = lambda: attempts.append('zones')
        f.store.clear_zone_export = lambda: attempts.append('zone-export')
        f.store.clear_bookkeeping = failing_cleanup('bookkeeping')
        f.store.release_durable_world = failing_cleanup('durable')
        f.store.cleanup_world_operation = lambda: cleanup(f.store)
        f.store.save_world_contents = lambda operation: False
        self.assertFalse(f.backend(f.store, 'save'))
        self.assertEqual(attempts, ['zones', 'zone-export', 'roof', 'bookkeeping', 'durable'])
        self.assertEqual(len(logs), 2)
        self.assertIsNone(f.env['persistence_active_operation'])
        self.assertFalse(f.env['persistence_save_in_progress'])

    def test_failure_context_reset_only_for_accepted_save_not_busy_or_load(self):
        f = Fixture()
        prior = object()
        f.store.last_save_reference_failure = prior
        owner = f.begin(f.store, 'save')
        self.assertFalse(f.backend(f.store, 'save'))
        self.assertIs(f.store.last_save_reference_failure, prior)
        owner.finish(True)
        seen = []
        f.store.save_world_contents = lambda operation: seen.append(f.store.last_save_reference_failure) or True
        self.assertTrue(f.backend(f.store, 'save'))
        self.assertEqual(seen, [None])
        self.assertIsNone(f.store.last_save_reference_failure)
        f.store.last_save_reference_failure = prior
        f.store.load_world_contents = lambda operation: True
        self.assertTrue(f.backend(f.store, 'load'))
        self.assertIs(f.store.last_save_reference_failure, prior)

    def test_raw_relocation_notifies_after_commit_and_not_after_refusal(self):
        f = Fixture()
        human = f.actor()
        operation = f.begin(f.store, 'save')
        self.assertFalse(human.persistence_set_loc(f.other))
        self.assertEqual(f.paper_notifications, [])
        self.assertTrue(human.persistence_set_loc(f.same))
        self.assertEqual(f.paper_notifications, [(human, 'relocated', f.same)])
        self.assertIs(human.loc, f.same)
        operation.finish(True)

    def test_raw_floor_move_refreshes_carried_and_self_lights_after_new_location(self):
        f = Fixture()
        human = f.actor()
        portable = f.actor(human, human=False)
        updates = []
        human.update_light = lambda: updates.append((human, get_turf(human)))
        portable.update_light = lambda: updates.append((portable, get_turf(portable)))
        human.light_sources = [LightSource(source_atom=human), None,
                               LightSource(source_atom=portable), LightSource(source_atom=None)]
        # Raw movement must not call normal callbacks as a shortcut.
        f.home.Exited = f.other.Entered = lambda *_: self.fail('raw move fired a turf callback')
        self.assertTrue(human.persistence_set_z(3))
        self.assertEqual(updates, [(human, f.other), (portable, f.other)])

    def test_refused_and_same_location_raw_moves_do_not_refresh_emitters(self):
        f = Fixture()
        human = f.actor()
        human.update_light = lambda: self.fail('unchanged movement queued a light')
        human.light_sources = [LightSource(source_atom=human)]
        operation = f.begin(f.store, 'save')
        self.assertFalse(human.persistence_set_loc(f.other))
        self.assertTrue(human.persistence_set_loc(f.home))
        self.assertIs(human.loc, f.home)
        operation.finish(True)

    def test_legacy_z_setter_uses_physical_container_turf_and_rejects_invalid_target(self):
        f = Fixture()
        container = f.actor(human=False)
        human = f.actor(container)
        f.begin(f.store, 'save')
        self.assertFalse(human.persistence_set_z(3))
        self.assertFalse(container.persistence_set_z(3))
        self.assertFalse(container.persistence_set_z(99))
        self.assertIs(human.loc, container)
        f.env['persistence_active_operation'].finish(True)
        self.assertTrue(container.persistence_set_z(3))
        self.assertIs(get_turf(human), f.other)

    def test_objects_and_nested_players_cannot_cross_z_or_detour_via_null(self):
        f = Fixture()
        box = f.actor(human=False)
        inner = f.actor(box, human=False)
        human = f.actor(inner)
        self.assertEqual(human.z, 0)  # native coordinates hide containment
        operation = f.begin(f.store, 'save')
        for method in (box.forceMove, box.persistence_set_loc):
            box.persistence_set_loc(f.home)
            self.assertFalse(method(f.other))
            self.assertIs(get_turf(human), f.home)
            self.assertFalse(method(None))
            self.assertIs(box.loc, f.home)
            self.assertTrue(method(f.same))
            self.assertIs(get_turf(human), f.same)
        self.assertFalse(human.forceMove(f.other))
        operation.finish(True)
        self.assertTrue(box.forceMove(f.other))
        self.assertIs(get_turf(human), f.other)

    def test_internal_same_z_transfer_and_retirement_do_not_wait(self):
        f = Fixture()
        rack = f.actor(human=False)
        item = f.actor(rack, human=False)
        f.begin(f.store, 'save')
        self.assertTrue(item.forceMove(f.home))
        self.assertFalse(item.forceMove(None))
        item.gc_destroyed = -1  # qdel marks this before Destroy, not gcDestroyed
        self.assertTrue(item.forceMove(None))
        self.assertNotIn('sleep(', extract(read(MOVABLE), '/proc/persistence_movement_allowed'))

    def test_sleep_entry_busy_retry_keeps_body_in_place(self):
        f = Fixture()
        human = f.actor()
        operation = f.begin(f.store, 'save')
        self.assertFalse(f.enter(human))
        self.assertIs(human.loc, f.home)
        self.assertFalse(human.inducedSSD)
        operation.finish(True)
        self.assertTrue(f.enter(human))
        self.assertIs(human.loc, f.home)
        self.assertEqual((human.lastx, human.lasty, human.lastz), (0, 0, 0))
        self.assertTrue(human.inducedSSD)
        self.assertEqual((human.sleeping, human.drop_calls, human.sleep_calls), (66, 0, 1))
        self.assertFalse(f.enter(human))
        human.inducedSSD, human.stat = False, 2
        self.assertFalse(f.enter(human))

    def test_guard_and_stale_owner_negative_controls_are_observable(self):
        source = read(MOVABLE)
        f = Fixture(movable_source=source.replace('return origin.z == target.z', 'return TRUE'))
        f.begin(f.store, 'save')
        self.assertTrue(f.actor(human=False).forceMove(f.other))
        source = read(FUNCTIONS)
        source = source.replace('if(persistence_active_operation != src) return FALSE', 'if(FALSE) return FALSE')
        f = Fixture(operation_source=source)
        first = f.begin(f.store, 'save')
        first.finish(True)
        f.begin(f.store, 'save')
        self.assertTrue(first.finish(True))
        self.assertIsNone(f.env['persistence_active_operation'])


class OperatingTableOccupancyTests(unittest.TestCase):
    def test_lying_patient_is_detected_even_after_a_standing_person(self):
        source = read('code/game/objects/structures/optable.dm')
        env = {'typed_iter': lambda values, kind: [m for m in values if m.human],
               'storey_contents': lambda place, who: place}  # No lofts in this fixture.
        check = project(source, '/obj/structure/optable/proc/check_victim', 'src', env, True)
        standing = NS(human=True, lying=False)
        patient = NS(human=True, lying=True)
        table = NS(loc=[standing, patient], victim=None)
        self.assertTrue(check(table))
        self.assertIsNone(table.victim)
        table.loc.remove(patient)
        self.assertFalse(check(table))
        self.assertIsNone(table.victim)
        table.loc.clear()
        self.assertFalse(check(table))

    def test_table_occupancy_guard_uses_refreshed_patient(self):
        source = read('code/game/objects/structures/optable.dm')
        env = {'typed_iter': lambda values, kind: [m for m in values if m.human],
               'get_turf': lambda obj: obj.loc, 'to_chat': lambda *args: None, 'usr': None,
               'storey_contents': lambda place, who: place}
        check = project(source, '/obj/structure/optable/proc/check_victim', 'src', env, True)
        table = NS(loc=[], victim=None)
        env['check_victim'] = lambda: check(table)
        # The guard uses the detection result without retaining a patient pointer.
        guard = project(source, '/obj/structure/optable/proc/check_table', 'src, patient', env, True)
        patient = NS(human=True, lying=True, loc=table.loc, buckled=False)
        table.loc.append(patient)
        self.assertFalse(guard(table, patient))
        table.loc.clear()
        self.assertTrue(guard(table, patient))
        patient.buckled = True
        self.assertFalse(guard(table, patient))


class SourcePathTests(unittest.TestCase):
    def test_russian_charge_keeps_its_placed_overlay_after_parent_initialization(self):
        source = read('code/game/objects/items/weapons/explosives.dm')
        parent = extract(source, '/obj/item/weapon/plastique/New')
        russian = extract(source, '/obj/item/weapon/plastique/russian/New')
        self.assertIn('image_overlay = image(icon, "plastic-explosive2")', parent)
        self.assertLess(russian.index('..()'),
                        russian.index('image_overlay = image(icon, "russian_charge_placed")'))

    def test_finite_remaining_relationship_paths_have_source_ownership_evidence(self):
        carbon = read('code/game/mob/living/carbon/carbon.dm')
        relay = extract(carbon, '/mob/living/human/relaymove')
        self.assertLess(relay.index('if (!release_stomach_contents()) return FALSE'), relay.index('gib()'))
        self.assertNotIn('A.loc = loc', relay)
        stationary = read('code/modules/1713/weapons/guns/mg/_stationary.dm')
        self.assertEqual(extract(stationary, '/obj/item/weapon/gun/projectile/automatic/stationary/proc/can_climb').strip(), 'return FALSE')
        climb = extract(stationary, '/obj/item/weapon/gun/projectile/automatic/stationary/proc/do_climb')
        self.assertTrue(climb.lstrip().startswith('if (!can_climb(user))'))
        cannons = read('code/modules/1713/siege/piece.dm')
        for direction in ('left', 'right'):
            body = extract(cannons, '/obj/structure/cannon/verb/rotate_' + direction)
            self.assertIn('for (var/obj/structure/bed/chair/chair in behind)', body)
            self.assertEqual(len(re.findall(r'behind = locate\([^\n]+src.z\)', body)), 8)
            until_commit = body.split('chair_found.buckled_mob.loc = new_behind')[0]
            self.assertNotRegex(until_commit, r'\b(?:sleep|spawn|do_after|WWinput|input)\s*\(')

    def test_remaining_modal_and_timed_gameplay_commits_admit_before_ownership(self):
        camel = extract(read('code/game/mob/living/simple_animal/friendly/farm_animals.dm'),
                        '/mob/living/simple_animal/camel/verb/remove_from_storage')
        self.assertLess(camel.index('if (!ITS.persistence_set_loc(get_turf(usr))) return FALSE'), camel.index('packed_items -= ITS'))
        transport = read('code/game/objects/structures/transports.dm')
        self.assertEqual(transport.count('if (!O.persistence_set_loc(get_turf(src))) return FALSE'), 2)
        self.assertEqual(transport.count('if (!O.persistence_set_loc(get_turf(user))) return FALSE'), 2)
        self.assertNotRegex(transport, re.compile(r'^\s+O.loc\s*=', re.M))
        cannon = read('code/modules/1713/siege/piece.dm').split('chosen = WWinput')[1]
        self.assertLess(cannon.index('if (!chosen.persistence_set_loc(src))'), cannon.index('loaded += chosen'))
        refusal = cannon.split('if (!chosen.persistence_set_loc(src))')[1].split('loaded += chosen')[0]
        self.assertIn('is_loading = FALSE', refusal)
        self.assertIn('return FALSE', refusal)
        turret = read('code/modules/1713/siege/turret.dm')
        choose = extract(turret, '/obj/structure/turret/proc/choose_autoload_shell')
        self.assertIn('if (!chosen.persistence_set_loc(src))\n\t\treturn FALSE\n\tcannon.loaded += chosen', choose)
        # The same cleanup runs when selection fails at the movement boundary.
        finish = extract(turret, '/obj/structure/turret/proc/finish_autoload')
        self.assertIn('var/did_load = choose_autoload_shell(cannon, actor, loadable)\n'
                      '\tif (QDELETED(cannon))\n\t\treturn\n\tcannon.is_loading = FALSE', finish)
        self.assertLess(finish.index('cannon.is_loading = FALSE'), finish.index('if (did_load && !QDELETED(src))'))
        shots = read('code/modules/projectiles/projectile.dm')
        self.assertNotRegex(shots, re.compile(r'^\s+loc = (curloc|get_turf\(user\))', re.M))
        self.assertEqual(shots.count('if (!persistence_set_loc(curloc)) return TRUE'), 2)
        self.assertIn('if (!persistence_set_loc(get_turf(user))) return TRUE', shots)
        self.assertIn('if (!persistence_set_loc(curloc)) return TRUE', read('code/modules/projectiles/projectile/cannon.dm'))
        self.assertIn('if (!G.affecting.persistence_set_loc(src.loc)) return FALSE', read('code/modules/1713/weapons/football.dm'))

    def test_remote_bench_and_post_prompt_construction_commit_guards(self):
        bench = read('code/modules/magic/magic_wands_parts.dm')
        for part in ('wood_part', 'core_part'):
            self.assertLess(bench.index('if (!persistence_movement_allowed(' + part + ', user)) return FALSE'),
                            bench.index('user.put_in_active_hand(' + part + ')'))
            self.assertIn('if (!' + part + '.persistence_set_loc(get_turf(user))) return FALSE', bench)
        self.assertNotRegex(bench, r'\b(?:W|wood_part|core_part)\.loc\s*=')
        construction = read('code/game/objects/items/stacks/stack.dm')
        self.assertNotRegex(construction, re.compile(r'^\s+\w+\.loc\s*=', re.M))
        mailbox = construction.split('var/obj/structure/closet/crate/wall_mailbox/M = O')[1]
        self.assertLess(mailbox.index('if (!M.persistence_set_loc(get_step(user, user.dir))) return FALSE'),
                        mailbox.index('M.mailbox_color = input'))
        explosive = extract(read('code/game/objects/items/weapons/explosives.dm'), '/obj/item/weapon/plastique/afterattack')
        self.assertLess(explosive.index('if (!commit_planting(user)) return FALSE'), explosive.index('add_logs('))
        equipment = extract(read('code/game/mob/living/carbon/human/inventory.dm'), '/mob/living/human/equip_to_slot')
        self.assertLess(equipment.index('if (W.loc != src) return FALSE'), equipment.index('switch(slot)'))

    def test_planted_charge_keeps_live_target_or_original_turf(self):
        source = read('code/game/objects/items/weapons/explosives.dm')
        planting = extract(source, '/obj/item/weapon/plastique/afterattack')
        snapshot = 'var/turf/planted_turf = get_turf(target)'
        self.assertLess(planting.index('in_range(user, target)'), planting.index(snapshot))
        self.assertLess(planting.index(snapshot), planting.index('if (!planted_turf) return FALSE'))
        self.assertLess(planting.index('if (!planted_turf) return FALSE'), planting.index('commit_planting(user)'))
        self.assertLess(planting.index('spawn(timer*10)'), planting.index('var/turf/current_turf'))
        self.assertIn(
            'var/turf/current_turf = get_turf(target)'
            '\n\t\t\tif (current_turf && !isturf(target))\n\t\t\t\texplode(current_turf, storey_of(target), target)'
            '\n\t\t\telse\n\t\t\t\texplode(current_turf ? current_turf : planted_turf, planted_storey)',
            planting,
        )

    def test_delayed_attachments_admit_before_recording_relationships(self):
        source = read('code/modules/1713/punishment.dm')
        for family in ('noose', 'gallows', 'cross', 'pillory', 'post_execution'):
            body = extract(source, '/obj/structure/' + family + '/MouseDrop_T')
            self.assertLess(body.index('if (!target.persistence_set_loc(get_turf(src))) return FALSE'), body.index('SET_LAZY(hanging, target)'))
            self.assertNotIn('target.loc =', body)
        devour = extract(read('code/game/mob/mob_grab_specials.dm'), '/obj/item/weapon/grab/proc/devour')
        self.assertLess(devour.index('if (!target.persistence_set_loc(user)) return FALSE'), devour.index('admin_attack_log'))
        self.assertLess(devour.index('persistence_set_loc(user)'), devour.index('stomach_contents.Add(target)'))

    def test_confirmed_remote_writers_have_actual_commit_guards(self):
        jobs = read('code/game/jobs/job_controller.dm')
        self.assertIn('if (!H.persistence_set_loc(spawnpoint)) return FALSE', jobs)
        self.assertIn('if (!H.persistence_set_loc(null)) return FALSE', jobs)
        objective = extract(read('code/game/objects/effects/spawner.dm'), '/obj/effect/spawner/objective_spawner/proc/spawnerproc')
        self.assertIn('new/obj/item/cursedtreasure(locationtomove)', objective)
        self.assertNotIn('targetobjective.loc =', objective)
        goals = extract(read('code/modules/1713/weapons/football.dm'), '/obj/effect/step_trigger/goal/Trigger')
        self.assertLess(goals.index('if (!MF.stop_for_goal()) return FALSE'), goals.index('MF.teams[team][2] += 1'))
        table = extract(read('code/game/objects/structures/table.dm'), '/obj/structure/table/proc/tablepush')
        self.assertLess(table.index('if (!G.affecting.persistence_set_loc(loc)) return FALSE'), table.index('G.affecting.Weaken(2)'))
        drone = read('code/game/objects/items/devices/drone.dm')
        self.assertLess(drone.index('if (!I || !persistence_movement_allowed(I, src)) return FALSE'), drone.index('user.remove_from_mob(I)'))
        self.assertIn('if (!I.persistence_set_loc(src)) return FALSE', drone)
        self.assertIn('if (!payload.persistence_set_loc(T)) return FALSE', drone)

    def test_generic_storage_admits_before_hooks_and_guards_the_actual_assignment(self):
        for path in ('code/game/objects/items/weapons/storage/storage.dm', 'code/game/objects/items/weapons/storage/misc.dm'):
            source = read(path)
            self.assertIn('if (!persistence_movement_allowed(W, src)) return FALSE', source)
            self.assertIn('if (!persistence_movement_allowed(W, new_location ? new_location : get_turf(src))) return FALSE', source)
            self.assertIn('if (!W.persistence_set_loc(new_location)) return FALSE', source)
            self.assertNotRegex(source, re.compile(r'^\s+W.loc = (src|new_location|get_turf\(src\))$', re.M))

    def test_move_and_turf_admission_guard_before_callbacks_and_after_collision(self):
        for path, proc in (('code/game/mob/mob_movement.dm', '/atom/movable/Move'),
                           ('code/game/turfs/turf.dm', '/turf/Enter')):
            body = extract(read(path), proc)
            self.assertTrue(body.lstrip().startswith('if (!persistence_movement_allowed('))
        body = extract(read('code/game/turfs/turf.dm'), '/turf/Enter')
        self.assertIn('return persistence_movement_allowed(mover, src)', body)

    def test_explicit_cross_z_transports_have_no_raw_coordinate_writes(self):
        for path in ('code/modules/multiz/structures.dm', 'code/modules/multiz/movement.dm',
                     'code/modules/multiz/open_space.dm', 'code/modules/multiz/area_teleporter.dm',
                     'code/game/objects/effects/step_triggers.dm', 'code/game/objects/controls.dm',
                     'code/modules/1713/transporter/lever.dm',
                     'code/game/objects/effects/bump_teleporter.dm'):
            source = '\n'.join(line.split('//')[0] for line in read(path).splitlines())
            self.assertNotRegex(source, r'(?:\.|\b)z\s*(?:=(?!=)|[+-]=)')
            if path != 'code/game/objects/controls.dm':
                self.assertNotRegex(source, r'(?:\.|\b)loc\s*=(?!=)')
            self.assertIn('persistence_set_', source)

    def test_ladder_relocates_directly_to_the_admitted_link_tile(self):
        ladder = extract(read('code/modules/multiz/structures.dm'), '/obj/structure/multiz/ladder/attack_hand')
        self.assertIn('locate(src.x, src.y, destination_z)', ladder)
        self.assertEqual(ladder.count('M.persistence_set_loc(destination)'), 1)
        self.assertEqual(ladder.count('M.pulling.persistence_set_loc(destination)'), 1)
        self.assertLess(ladder.index('persistence_movement_allowed(M.pulling, destination)'),
                        ladder.index('M.pulling.persistence_set_loc(destination)'))
        self.assertNotIn('persistence_set_z(', ladder)
        self.assertNotRegex(ladder, r'\.(?:x|y)\s*=(?!=)')

    def test_delayed_transfers_check_at_callback_time(self):
        for path in ('code/game/objects/effects/bump_teleporter.dm',
                     'code/game/objects/controls.dm', 'code/modules/1713/transporter/lever.dm'):
            source = read(path)
            self.assertLess(source.index('spawn'), source.index('persistence_set_'))
        stairs = read('code/game/objects/effects/step_triggers.dm').split('/obj/effect/step_trigger/teleporter/stairs\n')[1]
        self.assertLess(stairs.index('spawn(timer)'), stairs.index('persistence_set_loc'))
        for path in ('code/game/objects/controls.dm', 'code/modules/1713/transporter/lever.dm'):
            self.assertNotIn('while (persistence_active_operation', read(path))
            self.assertIn('if (persistence_save_active()) return cancel_save_transfer(', read(path))
            self.assertIn('if (gcDestroyed || gc_destroyed) return FALSE', read(path))

    def test_status_and_forced_writers_have_no_zone_override(self):
        body = extract(read('code/game/mob/living/carbon/human/human_life.dm'), '/mob/living/human/handle_regular_status_updates')
        self.assertNotIn('in_protected_sleep_zone', body)
        self.assertNotIn('in_protected_sleep_zone', read(DAMAGE) + read('code/game/mob/mob.dm'))
        self.assertNotIn('stat = CONSCIOUS', body)
        self.assertIn('AdjustSleeping(-5)', read('code/game/mob/living/carbon/carbon.dm'))
        self.assertIn('M.SetSleeping(0)', read('code/modules/reagents/Chemistry-Reagents/Chemistry-Reagents-Other.dm'))
        self.assertNotIn('M.sleeping = max(0,', read('code/modules/reagents/Chemistry-Reagents/Chemistry-Reagents-Food-Drinks.dm'))
        for path in ('code/game/mob/living/living.dm', 'code/game/mob/living/carbon/human/human_damage.dm'):
            self.assertNotIn('stat = CONSCIOUS', read(path))

    def test_delayed_sleep_verbs_still_pin_the_initiating_client(self):
        source = read(HELPERS)
        for proc, client in (('mob_sleep', 'sleeping_client'), ('mob_wakeup', 'waking_client')):
            body = extract(source, '/mob/living/human/verb/' + proc)
            self.assertIn(f'client != {client} || {client}.mob != src', body)
        wake = extract(source, '/mob/living/human/verb/mob_wakeup')
        self.assertLess(wake.index('spawn(300)'), wake.index('inducedSSD = FALSE'))
        # A body still in the old zone is returned before waking, never left there silently.
        self.assertLess(wake.index('is_protected_sleep_location(src)'), wake.index('persistence_character_turf_safe(return_turf, src)'))
        self.assertLess(wake.index('forceMove(return_turf)'), wake.index('inducedSSD = FALSE'))
        self.assertIn('Ask an administrator to move you back.', wake)
        for retired in ('enter_protected_sleep', 'complete_protected_wakeup', 'locate(1,1,1)\n\tif (!return_turf'):
            self.assertNotIn(retired, source)


if __name__ == '__main__':
    unittest.main()
