"""Execute complete return/claim DM bodies with explicit engine boundaries.

Source-flow evidence only: no BYOND, disk save, client or world is launched.
"""
import html
import importlib.util
import json
from pathlib import Path
import re
from types import MethodType, SimpleNamespace as NS
import unittest
from unittest.mock import patch

SPEC = importlib.util.spec_from_file_location('return_source_adapter', Path(__file__).with_name('source_adapter.py'))
adapter = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(adapter)

GATEWAY = adapter.read('code/modules/persistence/region_gateway.dm')
EXPECTED_SLOT = '/proc/region_gateway_expected_slot_ok('
SOURCE = '\n'.join((adapter.read('code/modules/persistence/player_reclaim.dm'),
                    adapter.read('code/modules/persistence/bed_return.dm'),
                    EXPECTED_SLOT + GATEWAY.split(EXPECTED_SLOT, 1)[1].split('\n/proc/', 1)[0]))
HELPERS = 'code/game/mob/living/carbon/human/human_helpers.dm'


class DMList(list):
    @property
    def len(self):
        return len(self)

    def __getitem__(self, key):
        return super().__getitem__(key - 1)

    def __ior__(self, value):
        if value not in self:
            self.append(value)
        return self


class AssocList(DMList):
    """A DM list read by key as well as by position."""
    def __init__(self, *args):
        super().__init__(*args)
        self.assoc = {}

    def __getitem__(self, key):
        return self.assoc.get(key) if isinstance(key, str) else super().__getitem__(key)

    def __setitem__(self, key, value):
        if isinstance(key, str):
            self.assoc[key] = value
        else:
            super().__setitem__(key - 1, value)


class Assoc(dict):
    def __getitem__(self, key):
        return self.get(key)

    def Remove(self, key):
        self.pop(key, None)


class Body:
    def __init__(self, fixture, turf, owner='account'):
        self.fixture, self.loc = fixture, turf
        self.persistence_owner_ckey = owner
        self.persistence_restored = True
        self.event_return_spot_pending = False
        self.pending_ship_arrival_save = False
        self.stat, self.client, self._key = 1, None, None
        self.inducedSSD, self.sleeping = True, 66
        self.buckled = None
        self.s_active = None
        self.riding = self.driver = self.driver_vehicle = self.riding_mob = None
        self.lastx = self.lasty = self.lastz = 0
        self.inventory = [object(), object()]
        self.health, self.nutrition = 23, 83
        self.water = 29
        self.organs = [NS(damage=37), NS(damage=11)]
        self.kind, self.density = '/mob/living/human', True
        self.move_hook = None
        self.gc_destroyed = self.gcDestroyed = False
        self.refuse_move = False
        self.refuse_key = False
        self.sleep_updates = 0
        self.rest_notes = []

    @property
    def key(self):
        return self._key

    @key.setter
    def key(self, key):
        if self.refuse_key:
            return
        self._key = key
        client = self.fixture.client
        old_lobby = client.mob
        client.mob = self
        old_lobby.client = None
        self.client = client

    @property
    def x(self): return self.loc.x
    @property
    def y(self): return self.loc.y
    @property
    def z(self): return self.loc.z

    def forceMove(self, destination):
        if not self.refuse_move:
            self.loc = destination
        if self.move_hook:
            self.move_hook()

    def release_protected_sleep_buckle(self):
        self.buckled = None
        return True

    def record_persistence_owner(self):
        if self.client: self.persistence_owner_ckey = self.client.ckey

    def sleep_update(self):
        self.sleep_updates += 1

    def character_rest_note(self, resting, *account_and_slot):
        self.rest_notes.append(resting)


class Turf(list):
    def __init__(self, xyz=(3, 2, 1), kind='/turf/floor', protected=False):
        super().__init__()
        self.x, self.y, self.z = xyz
        self.kind, self.protected, self.density = kind, protected, False

    def __bool__(self): return True
    def __eq__(self, other): return self is other
    def __ne__(self, other): return self is not other


class ReturnFixture:
    def __init__(self):
        self.enabled, self.blocked, self.ready = True, False, True
        self.artifacts = []
        self.world, self.messages, self.deleted, self.pickers = [], [], [], []
        self.claims, self.registered = Assoc(), Assoc()
        self.home, self.bed_turf = Turf(), Turf((4, 2, 2))
        self.zone = Turf((1, 1, 1), protected=True)
        self.body = Body(self, self.home)
        self.world.append(self.body)
        self.bed = NS(kind='/obj/structure/bed', loc=self.bed_turf,
                      persistence_bed_owner_ckey='account', anchored=True,
                      buckle_lying=True, buckled_mob=None, gc_destroyed=False,
                      gcDestroyed=False, density=False)
        self.world.append(self.bed)
        self.client = NS(ckey='account', key='Account', owner_key=lambda: 'account', quickBan_isbanned=lambda kind: False,
                         character_slot=1, gateway_expected_slot=0,
                         open_character_sleep_picker=lambda: self.pickers.append(self.client.mob))
        self.active_slot = 1
        self.lobby = NS(client=self.client, spawning=False, close_spawn_windows=lambda: None)
        self.client.mob = self.lobby
        self.registered['account'] = DMList([self.body])
        self.held, self.nearby = [], []
        self.page_player = False  # played from the browser page, without a game client
        self.env = dict(world=self.world, discord_play_session=lambda body: self.page_player,
                        character_away_account=lambda key: key, owner_key_slot=lambda key: 1, map=NS(uses_durable_metadata=lambda: self.enabled),
                        persistence_player_claims=self.claims,
                        persistence_restored_bodies=self.registered,
                        persistence_player_restore_ready=True,
                        persistence_active_operation=None, persistence_load_recovery_required=False,
                        persistence_save_in_progress=False,
                        istype=lambda value, kind: getattr(value, 'kind', '').startswith(kind),
                        isturf=lambda value: isinstance(value, Turf),
                        get_turf=lambda value: value if isinstance(value, Turf) else getattr(value, 'loc', None),
                        is_protected_sleep_location=lambda value: getattr(value, 'loc', value).protected,
                        # Mirrors tile_has_floor: a floor turf, or a floor cover (upper storeys).
                        tile_has_floor=lambda T: T is not None and (getattr(T, 'kind', '').startswith('/turf/floor') or any(
                            getattr(A, 'kind', '').startswith('/obj/covers') and not getattr(A, 'wall', False) for A in T)),
                        liquid_lava_at=lambda T, storey=0: getattr(T, 'loose_lava', False),
                        IsGuestKey=lambda key: key.startswith('Guest'), DEAD=2,
                        typed_iter=lambda values, kind: [v for v in values if
                            (getattr(v, 'kind', '').startswith(('/obj', '/mob')) if kind == '/atom/movable'
                             else getattr(v, 'kind', '').startswith(kind))],
                        list=DMList, length=len, fexists=lambda path: path in self.artifacts,
                        flist=lambda path: DMList(self.artifacts),
                        locate=lambda x, y, z: next((t for t in (self.home, self.zone, self.bed_turf)
                                                   if (t.x, t.y, t.z) == (x, y, z)), None),
                        qdel=self.deleted.append, EXCEPTION=RuntimeError,
                        SPAN_WARNING=lambda text: text, to_chat=lambda actor, text: self.messages.append(text),
                        log_game=self.held.append, message_admins=lambda text: None, key_name=lambda actor: 'key',
                        orange=lambda radius, center: DMList(self.nearby), get_dist=lambda a, b: max(abs(a.x - b.x), abs(a.y - b.y)),
                        PERSISTENCE_RETURN_SEARCH_RANGE=7)
        self.env.update(accolade_client_ckey=lambda C: C.ckey,
                        region_home_enabled=lambda: True,
                        character_slot_state=lambda account: {'active': self.active_slot},
                        region_gateway_active_slot=lambda C, state: state['active'])
        self.env['region_gateway_expected_slot_ok'] = self.proc('/proc/region_gateway_expected_slot_ok', 'C')
        self.env['persistence_bed_return_enabled'] = self.proc('/proc/persistence_bed_return_enabled', '')
        self.env['persistence_sleep_transfer_blocked'] = lambda: self.blocked
        self.env['death_legacy_now'] = lambda: 235000  # real hours (death_legacy.dm)
        self.env['persistence_round_active'] = lambda: True
        self.env['persistence_retire_starter_kit'] = lambda *args: None  # Native fixture checks the milestone file.
        self.env['storey_bed_return_storey'] = lambda *args: 0  # No lofts in this fixture.
        self.env['storey_of'] = lambda atom: 0
        self.env['same_storey'] = lambda atom, who: True
        self.env['isnull'] = lambda value: value is None
        self.env['accolade_meet_mob'] = lambda *args: False  # lifetime accolades (accolades.dm)
        self.env['justice_exile_refusal'] = lambda *args: None  # court exile (faction_binding.dm)
        # Mirrors tile_floor_cover (tile_occupancy.dm): a low, non-wall cover on the tile.
        self.env['tile_floor_cover'] = lambda T: next((A for A in T if getattr(A, 'kind', '').startswith('/obj/covers')
                                                       and not getattr(A, 'wall', False)), None)
        self.env['persistence_deck_over_water'] = self.proc('/proc/persistence_deck_over_water', 'T')
        self.env['persistence_character_floor_usable'] = self.proc('/proc/persistence_character_floor_usable', 'T')
        self.env['persistence_character_turf_safe'] = self.proc('/proc/persistence_character_turf_safe', 'T, H, storey=None')
        self.env['persistence_assigned_return_bed'] = self.proc('/proc/persistence_assigned_return_bed', 'owner')
        self.wire_bed(self.bed)
        self.store = NS(dimension_recovery_required=False, dimension_budget_hold=False,
                        player_restoration_blocked=lambda: self.blocked,
                        find_restored_player=lambda account: self.body if self.ready else None)
        for name in ('character_return_turf', 'prepare_character_return', 'local_character_bodies',
                     'character_recovery_unready', 'character_return_pending', 'allow_new_character',
                     'reclaim_saved_player', 'return_player_eligible', 'finish_character_return',
                     'restored_bodies_destroyed'):
            argument = {'character_return_turf': 'H', 'prepare_character_return': 'H',
                        'local_character_bodies': 'account', 'character_return_pending': 'account',
                        'restored_bodies_destroyed': 'registered',
                        'allow_new_character': 'lobby', 'reclaim_saved_player': 'lobby',
                        'return_player_eligible': 'H, account', 'finish_character_return': 'H'}.get(name)
            function = self.proc('/map_storage/proc/' + name, 'src' + (', ' + argument if argument else ''), True)
            setattr(self.store, name, MethodType(function, self.store))
        # Noting the map as shipped has its own probe (tests/sparse_baselines).
        self.store.record_authored_map = lambda: False
        # The admin reason text is DM string formatting outside this boundary.
        self.store.note_character_return_hold = lambda lobby: self.held.append('Join held for ' + lobby.client.ckey)
        self.env['map_storage'] = self.store
        self.env['agent_control'] = NS(reclaim_inactive_slot=lambda owner: None)
        for name, args in (('enter_saved_bed_sleep', 'src'), ('saved_sleep_bed', 'src'),
                           ('saved_bed_sleep_refusal', 'src'), ('saved_bed_placement_refusal', 'src, bed'),
                           ('apply_saved_bed_sleep', 'src, bed, owner'), ('bed_owner_key', 'src')):
            setattr(self.body, name, MethodType(self.proc('/mob/living/human/proc/' + name, args, True), self.body))

    def wire_bed(self, bed):
        for name, argument in (('valid_character_bed', 'H'), ('valid_sleep_bed', 'H'),
                               ('sleep_occupant', 'H'), ('assigned_to_other', 'ckey')):
            setattr(bed, name, MethodType(self.proc('/obj/structure/bed/proc/' + name, 'src, ' + argument, True), bed))

    def proc(self, declaration, args, method=False):
        # Native type paths and one-based lists are injected engine boundaries.
        source = re.sub(r'(istype\([^,\n]+, )(/[\w/]+)', r'\1"\2"', SOURCE)
        # DM gives an uninitialized local null; Python requires explicit binding.
        source = re.sub(r'^(\t+)var/(?:\w+/)*(\w+)\s*$', r'\1var/\2 = null', source, flags=re.M)
        fields = (*adapter.FIELDS, 'gc_destroyed', 'gcDestroyed', 'anchored', 'buckle_lying',
                  'buckled_mob', 'client', 'persistence_owner_ckey', 'x', 'y', 'z',
                  'record_persistence_owner', 'player_restoration_blocked', 'prepare_character_return',
                  'local_character_bodies', 'character_return_turf', 'character_recovery_unready',
                  'character_return_pending', 'reclaim_saved_player', 'find_restored_player',
                  'return_player_eligible', 'finish_character_return', 'restored_bodies_destroyed',
                  'dimension_recovery_required', 'dimension_budget_hold', 'persistence_bed_owner_ckey',
                  'persistence_bed_assigned_at',
                  'note_character_return_hold', 'sleep_occupant', 'valid_sleep_bed', 'saved_sleep_bed',
                  'saved_bed_sleep_refusal', 'saved_bed_placement_refusal', 'apply_saved_bed_sleep',
                  'assigned_to_other', 'character_rest_note', 'bed_owner_key')
        with patch.object(adapter, 'FIELDS', fields):
            return adapter.project(source, declaration, args, self.env, method)

    def fresh_round_admission(self, can_start=True, startup_hold=False, round_restored=False, persistent=False, manual=False):
        # Execute real setup admission through PLAYING. Later seeding/hooks are
        # outside this offline boundary; file writes remain an explicit adapter.
        full_source = adapter.read('code/game/gameticker.dm')
        source = full_source
        declaration = '/datum/controller/gameticker/proc/setup'
        start = source.index(declaration + '(')
        end = source.index('\tstop_lobby_music()\n', start)
        source = source[start:end] + '\treturn TRUE\n'
        self.store.round_restored = round_restored
        self.env.update(persistence_restart=NS(startup_hold=startup_hold),
                        sleep=lambda ticks: None, GAME_STATE_PREGAME=1, GAME_STATE_SETTING_UP=2, GAME_STATE_PLAYING=3,
                        job_master=NS(ResetOccupations=lambda: None))
        self.env['map'].can_start = lambda: can_start
        self.env['map'].required_players = 0
        self.env['map'].persistence = persistent
        ticker = NS(current_state=1, admin_started=manual, pregame_timeleft=90, pregame_autostart_cancelled=False)
        helpers = ('cancel_pregame_autostart', 'pregame_autostart_blocked')
        fields = (*adapter.FIELDS, 'current_state', 'admin_started', 'pregame_timeleft', 'pregame_autostart_cancelled', *helpers)
        with patch.object(adapter, 'FIELDS', fields):
            for name in helpers:
                projected = adapter.project(full_source, '/datum/controller/gameticker/proc/' + name, 'src', self.env, True)
                setattr(ticker, name, MethodType(projected, ticker))
            return adapter.project(source, declaration, 'src', self.env, True)(ticker)


class CharacterReturnTests(unittest.TestCase):
    def test_persistent_admission_requires_manual_start_and_keeps_recovery_hold(self):
        for manual, held in ((False, False), (True, False), (True, True)):
            with self.subTest(manual=manual, held=held):
                f = ReturnFixture()
                f.env['persistence_player_restore_ready'] = False
                if held:
                    f.artifacts.append('map_saves/1.sav')
                f.fresh_round_admission(persistent=True, manual=manual)
                self.assertEqual(f.env['persistence_player_restore_ready'], manual and not held)

    def test_fresh_round_readiness_survives_ordinary_save_artifacts(self):
        for action in ('new_character', 'reconnect', 'bed_sleep'):
            with self.subTest(action=action):
                f = ReturnFixture()
                f.env['persistence_player_restore_ready'] = False
                f.registered.clear()
                f.body.persistence_restored = f.body.inducedSSD = False
                self.assertTrue(f.fresh_round_admission())
                # Same paths produced by an ordinary in-round save; no disk IO.
                f.artifacts.extend(('map_saves/map.txt', 'map_saves/save_complete.txt'))
                self.assertFalse(f.store.character_recovery_unready())
                self.assertTrue(f.env['persistence_player_restore_ready'])
                if action == 'new_character':
                    f.world.remove(f.body)
                    self.assertTrue(f.store.allow_new_character(f.lobby))
                elif action == 'reconnect':
                    self.assertTrue(f.store.reclaim_saved_player(f.lobby))
                    self.assertIs(f.client.mob, f.body)
                    self.assertIs(f.body.loc, f.home)
                else:
                    f.body.client, f.client.mob = f.client, f.body
                    f.body.loc, f.body.buckled = f.bed_turf, f.bed
                    f.bed.buckled_mob = f.body
                    f.bed_turf.append(f.bed)
                    self.assertTrue(f.body.enter_saved_bed_sleep())

    def test_fresh_admission_does_not_release_saved_or_failed_recovery(self):
        for hold in ('saved_artifacts', 'restart', 'restored_import', 'load_recovery', 'dimension', 'budget', 'error', 'not_started'):
            with self.subTest(hold=hold):
                f = ReturnFixture()
                f.env['persistence_player_restore_ready'] = False
                if hold == 'saved_artifacts': f.artifacts.append('map_saves/1.sav')
                if hold == 'load_recovery': f.env['persistence_load_recovery_required'] = True
                if hold == 'dimension': f.store.dimension_recovery_required = True
                if hold == 'budget': f.store.dimension_budget_hold = True
                if hold == 'error': f.blocked = True
                f.fresh_round_admission(can_start=hold != 'not_started', startup_hold=hold == 'restart',
                                        round_restored=hold == 'restored_import')
                self.assertFalse(f.env['persistence_player_restore_ready'])

    def test_live_readiness_cannot_bypass_save_or_error_holds(self):
        f = ReturnFixture()
        f.env['persistence_player_restore_ready'] = False
        self.assertTrue(f.fresh_round_admission())
        f.artifacts.append('map_saves/1.sav')
        f.env['persistence_active_operation'] = NS(current=lambda *args: False, restoring_players=False)
        self.assertTrue(f.store.character_recovery_unready())
        f.env['persistence_active_operation'] = None
        f.blocked = True  # Actual player_restoration_blocked error/hold boundary.
        self.assertTrue(f.store.character_recovery_unready())
        self.assertTrue(f.env['persistence_player_restore_ready'])
        f.blocked = False
        self.assertFalse(f.store.character_recovery_unready())

    def test_changed_var_export_selects_nondefault_nutrition_and_water(self):
        fields = adapter.extract(adapter.read('code/modules/persistence/functions.dm'), '/datum/proc/get_saved_vars')
        fields = re.sub(r'(?<!\w)/(?:mob|turf|obj|datum|atom)(?:/[\w]+)*', lambda m: repr(m[0]), fields)
        fields = fields.replace('initial(src.vars[key])', 'initial_var(src, key)')
        defaults = {}
        source = adapter.read('code/game/mob/living/carbon/carbon_defines.dm')
        for key in ('nutrition', 'water'):
            defaults[key] = float(re.search(r'var/' + key + r' = ([\d.]+)', source)[1])
        human = NS(vars=dict(nutrition=83, water=29, name='saved person'), defaults=defaults)
        env = dict(list=AssocList, params2list=lambda value: [], map_storage_saved_vars='',
                   istype=lambda value, kind: kind in ('/mob', '/datum'),
                   initial_var=lambda value, key: value.defaults.get(key),
                   persistence_runtime_var=lambda key: False, type='/mob/living/human',
                   persistence_reads_changes=False,
                   persistence_counts_skips=lambda: True,  # the field by field way
                   persistence_runtime_var_cache=Assoc(), persistence_runtime_var_instance_keys=Assoc(),
                   isnull=lambda value: value is None)
        saved = adapter.project('/datum/proc/get_saved_vars()\n' + fields + '\n',
                                '/datum/proc/get_saved_vars', 'src', env)(human)
        self.assertIn('nutrition', saved)
        self.assertIn('water', saved)
        self.assertEqual((human.vars['nutrition'], human.vars['water']), (83, 29))

    def test_arriving_ship_passenger_cannot_load_in_before_the_checkpoint(self):
        f = ReturnFixture()
        f.body.pending_ship_arrival_save = True
        self.assertFalse(f.store.reclaim_saved_player(f.lobby))
        self.assertIs(f.client.mob, f.lobby)
        f.body.pending_ship_arrival_save = False
        self.assertTrue(f.store.reclaim_saved_player(f.lobby))
        self.assertIs(f.client.mob, f.body)

    def test_valid_bed_reclaims_same_body_inventory_and_medical_graph(self):
        f = ReturnFixture()
        items, organs = f.body.inventory, f.body.organs
        self.assertTrue(f.store.reclaim_saved_player(f.lobby))
        self.assertIs(f.client.mob, f.body)
        self.assertIs(f.body.loc, f.bed_turf)
        self.assertIs(f.body.inventory, items)
        self.assertIs(f.body.organs, organs)
        self.assertEqual((f.body.health, f.body.nutrition, f.body.water, f.body.stat), (23, 83, 29, 1))
        self.assertTrue(f.body.inducedSSD)
        self.assertFalse(f.claims)
        self.assertFalse(f.registered)

    def test_failed_event_return_keeps_spot_until_successful_retry(self):
        f = ReturnFixture()
        f.body.event_return_spot_pending = True
        f.body.refuse_key = True
        with self.assertRaisesRegex(RuntimeError, 'did not receive'):
            f.store.reclaim_saved_player(f.lobby)
        self.assertIs(f.body.loc, f.home)
        self.assertTrue(f.body.event_return_spot_pending)
        self.assertIs(f.registered['account'][1], f.body)
        f.body.refuse_key = False
        self.assertTrue(f.store.reclaim_saved_player(f.lobby))
        self.assertIs(f.client.mob, f.body)
        self.assertIs(f.body.loc, f.home)
        self.assertFalse(f.body.event_return_spot_pending)

    def test_event_spot_that_became_unsafe_keeps_the_valid_bed_fallback(self):
        f = ReturnFixture()
        f.body.event_return_spot_pending = True
        f.home.density = True
        self.assertTrue(f.store.reclaim_saved_player(f.lobby))
        self.assertIs(f.body.loc, f.bed_turf)
        self.assertFalse(f.body.event_return_spot_pending)

    def test_missing_or_ambiguous_bed_falls_back_to_saved_location(self):
        for case in ('missing', 'duplicate', 'occupied', 'carried', 'rolling', 'chair', 'destroyed', 'wrong_owner'):
            f = ReturnFixture()
            if case == 'missing': f.world.remove(f.bed)
            if case == 'duplicate': f.world.append(NS(kind='/obj/structure/bed', persistence_bed_owner_ckey='account'))
            if case == 'occupied': f.bed.buckled_mob = NS(gc_destroyed=False, gcDestroyed=False, buckled=f.bed, loc=f.bed_turf)
            if case == 'carried': f.bed.loc = NS(kind='/obj/container')
            if case == 'rolling': f.bed.anchored = False
            if case == 'chair': f.bed.buckle_lying = False
            if case == 'destroyed': f.bed.gc_destroyed = True
            if case == 'wrong_owner': f.bed.persistence_bed_owner_ckey = 'other'
            with self.subTest(case=case):
                self.assertTrue(f.store.reclaim_saved_player(f.lobby))
                self.assertIs(f.body.loc, f.home)

    def test_legacy_protected_body_uses_valid_return_without_guessing(self):
        f = ReturnFixture()
        f.world.remove(f.bed)
        f.body.loc = f.zone
        f.body.lastx, f.body.lasty, f.body.lastz = (3, 2, 1)
        self.assertTrue(f.store.reclaim_saved_player(f.lobby))
        self.assertIs(f.body.loc, f.home)

    def test_unsafe_missing_return_holds_and_never_falls_through_to_fresh(self):
        f = ReturnFixture()
        f.world.remove(f.bed)
        f.body.loc = f.zone
        self.assertFalse(f.store.allow_new_character(f.lobby))
        self.assertIs(f.client.mob, f.lobby)
        self.assertIs(f.body.loc, f.zone)
        self.assertTrue(f.body.inducedSSD)
        self.assertIs(f.registered['account'][1], f.body)
        self.assertTrue(f.messages)

    def test_unsafe_own_tile_returns_to_nearest_safe_floor(self):
        # Live Gaia 2026-11-11: a restored body whose own tile failed the safety
        # check (an animal on it) held its account's Join with no way out.
        f = ReturnFixture()
        f.world.remove(f.bed)
        f.home.append(NS(kind='/mob/living/simple_animal/cat', density=False))
        far, near = Turf((6, 2, 1)), Turf((4, 2, 1))
        water = Turf((3, 3, 1), kind='/turf/floor/beach/water')
        f.nearby.extend([far, water, near])
        self.assertTrue(f.store.allow_new_character(f.lobby) is False)
        self.assertIs(f.client.mob, f.body)
        self.assertIs(f.body.loc, near)
        f2 = ReturnFixture()
        f2.world.remove(f2.bed)
        f2.home.append(NS(kind='/mob/living/simple_animal/cat', density=False))
        f2.nearby.append(Turf((4, 2, 1), kind='/turf/floor/lava'))
        self.assertFalse(f2.store.allow_new_character(f2.lobby))
        self.assertIs(f2.client.mob, f2.lobby)
        self.assertIs(f2.body.loc, f2.home)
        self.assertEqual(['Join held for account'], f2.held)

    def test_refused_move_preserves_claim_and_retry_succeeds(self):
        f = ReturnFixture()
        f.body.refuse_move = True
        self.assertFalse(f.store.allow_new_character(f.lobby))
        self.assertFalse(f.claims)
        self.assertFalse(f.lobby.spawning)
        f.body.refuse_move = False
        self.assertTrue(f.store.reclaim_saved_player(f.lobby))

    def test_reentrant_claim_and_new_character_creation_are_held(self):
        f = ReturnFixture()
        results = []
        f.body.move_hook = lambda: results.extend((f.store.reclaim_saved_player(f.lobby),
                                                  f.store.allow_new_character(f.lobby)))
        self.assertTrue(f.store.reclaim_saved_player(f.lobby))
        self.assertEqual(results, [False, False])
        self.assertIs(f.client.mob, f.body)

    def test_generated_omission_controls_expose_reservation_and_fresh_fallthrough(self):
        omitted = SOURCE.replace('persistence_player_claims[owner] || character_recovery_unready()',
                                 'character_recovery_unready()')
        self.assertNotEqual(omitted, SOURCE)
        with patch.dict(globals(), SOURCE=omitted):
            f = ReturnFixture()
            f.claims['account'] = object()
            self.assertTrue(f.store.reclaim_saved_player(f.lobby))  # would violate the reservation oracle
        omitted = SOURCE.replace('if(character_return_pending(lobby.client.owner_key()))', 'if(FALSE)')
        self.assertNotEqual(omitted, SOURCE)
        with patch.dict(globals(), SOURCE=omitted):
            f = ReturnFixture()
            f.world.remove(f.bed)
            f.body.loc = f.zone
            self.assertTrue(f.store.allow_new_character(f.lobby))  # would violate the recovery oracle

    def test_move_callback_save_start_holds_without_waking_or_consuming_claim(self):
        f = ReturnFixture()
        f.body.move_hook = lambda: setattr(f, 'blocked', True)
        self.assertFalse(f.store.reclaim_saved_player(f.lobby))
        self.assertIs(f.client.mob, f.lobby)
        self.assertTrue(f.body.inducedSSD)
        self.assertTrue(f.registered['account'])
        self.assertTrue(f.body.inducedSSD)

    def test_move_callback_ban_keeps_lobby_and_claim_for_valid_retry(self):
        for kind in ('Playing', 'Server'):
            with self.subTest(kind=kind):
                f = ReturnFixture()
                banned = set()
                f.client.quickBan_isbanned = banned.__contains__
                f.body.move_hook = lambda: banned.add(kind)
                items, organs = f.body.inventory, f.body.organs
                self.assertFalse(f.store.reclaim_saved_player(f.lobby))
                self.assertIs(f.client.mob, f.lobby)
                self.assertIs(f.lobby.client, f.client)
                self.assertIs(f.registered['account'][1], f.body)
                self.assertFalse(f.claims)
                self.assertFalse(f.lobby.spawning)
                self.assertFalse(f.deleted)
                self.assertIsNone(f.body.key)
                self.assertTrue(f.body.inducedSSD)
                self.assertIs(f.body.inventory, items)
                self.assertIs(f.body.organs, organs)
                banned.clear()
                f.body.move_hook = None
                self.assertTrue(f.store.reclaim_saved_player(f.lobby))
                self.assertIs(f.client.mob, f.body)
                self.assertFalse(f.registered)
                self.assertFalse(f.claims)

    def test_changed_reservation_or_owner_after_callback_cannot_claim(self):
        for case in ('reservation', 'owner', 'retired'):
            f = ReturnFixture()
            def callback():
                if case == 'reservation': f.claims['account'] = object()
                if case == 'owner': f.body.persistence_owner_ckey = 'other'
                if case == 'retired': f.body.gc_destroyed = True
            f.body.move_hook = callback
            with self.subTest(case=case):
                self.assertFalse(f.store.reclaim_saved_player(f.lobby))
                self.assertIs(f.client.mob, f.lobby)
                self.assertTrue(f.body.inducedSSD)
                if case == 'reservation': self.assertIsNotNone(f.claims['account'])
        self.assertFalse(f.claims)

    def test_duplicate_owner_callback_defensively_holds_for_valid_retry(self):
        f = ReturnFixture()
        duplicate = Body(f, f.home)
        # Deliberately skip normal owner recording, which clears the old owner.
        f.body.move_hook = lambda: f.world.append(duplicate)
        items, organs = f.body.inventory, f.body.organs
        self.assertFalse(f.store.reclaim_saved_player(f.lobby))
        self.assertIs(f.client.mob, f.lobby)
        self.assertIs(f.lobby.client, f.client)
        self.assertIs(f.registered['account'][1], f.body)
        self.assertEqual(f.body.persistence_owner_ckey, 'account')
        self.assertFalse(f.claims)
        self.assertFalse(f.lobby.spawning)
        self.assertFalse(f.deleted)
        self.assertIsNone(f.body.key)
        self.assertTrue(f.body.inducedSSD)
        self.assertIs(f.body.inventory, items)
        self.assertIs(f.body.organs, organs)
        self.assertFalse(f.store.allow_new_character(f.lobby))
        f.world.remove(duplicate)
        f.body.move_hook = None
        self.assertTrue(f.store.reclaim_saved_player(f.lobby))
        self.assertIs(f.client.mob, f.body)
        self.assertFalse(f.registered)
        self.assertFalse(f.claims)

    def test_key_failure_cleans_only_owned_reservation(self):
        f = ReturnFixture()
        f.body.refuse_key = True
        with self.assertRaisesRegex(RuntimeError, 'did not receive'):
            f.store.reclaim_saved_player(f.lobby)
        self.assertFalse(f.claims)
        self.assertTrue(f.registered['account'])
        self.assertFalse(f.lobby.spawning)
        self.assertTrue(f.body.inducedSSD)
        f.body.refuse_key = False
        f.body.loc = f.home
        self.assertTrue(f.store.reclaim_saved_player(f.lobby))
        self.assertIs(f.body.loc, f.bed_turf, 'failed key handoff consumed pending bed return')
        self.assertTrue(f.body.persistence_restored)

    def test_corrupt_missing_and_in_progress_generation_never_create_fresh(self):
        for case in ('error', 'partial', 'complete_not_loaded', 'save', 'load_recovery', 'dimension_hold'):
            f = ReturnFixture()
            f.world.remove(f.body)
            f.registered.clear()
            f.env['persistence_player_restore_ready'] = False
            if case == 'error': f.blocked = True
            if case == 'partial': f.artifacts.append('map_saves/1.sav')
            if case == 'complete_not_loaded': f.artifacts.append('map_saves/save_complete.txt')
            if case == 'save': f.env['persistence_active_operation'] = NS(current=lambda *args: False, restoring_players=False)
            if case == 'load_recovery': f.env['persistence_load_recovery_required'] = True
            if case == 'dimension_hold': f.store.dimension_budget_hold = True
            with self.subTest(case=case):
                self.assertFalse(f.store.allow_new_character(f.lobby))

    def test_authoritative_operation_blocks_return_but_owned_final_import_admits(self):
        f = ReturnFixture()
        f.env['persistence_active_operation'] = NS(current=lambda *args: False, restoring_players=False)
        self.assertFalse(f.store.reclaim_saved_player(f.lobby))
        self.assertFalse(f.body.client)
        f.env['persistence_active_operation'] = NS(current=lambda *args: True, restoring_players=True)
        self.assertTrue(f.store.reclaim_saved_player(f.lobby))

    def test_dead_body_not_resurrected_and_tdm_policy_unchanged(self):
        f = ReturnFixture()
        f.body.stat = 2
        self.assertFalse(f.store.reclaim_saved_player(f.lobby))
        self.assertTrue(f.store.allow_new_character(f.lobby))
        self.assertEqual(f.body.stat, 2)
        f.enabled, f.blocked = False, True
        self.assertTrue(f.store.allow_new_character(f.lobby))

    def test_known_missing_occupied_and_duplicate_bodies_hold(self):
        for case in ('missing', 'occupied', 'duplicate', 'ambiguous_registry'):
            f = ReturnFixture()
            if case == 'missing': f.world.remove(f.body)
            if case == 'occupied': f.body.client = object()
            if case == 'duplicate': f.world.append(Body(f, f.home))
            if case == 'ambiguous_registry': f.registered['account'].append(None)
            with self.subTest(case=case):
                self.assertFalse(f.store.allow_new_character(f.lobby))

    def test_destroyed_restored_body_releases_join_for_ordinary_respawn(self):
        # Gaia 2026-10-29: a restored body decayed into remains, leaving its stale
        # registry entry to hold Join forever with no character to return.
        for case in ('queued_delete', 'hard_deleted'):
            f = ReturnFixture()
            f.world.remove(f.body)
            if case == 'queued_delete': f.body.gc_destroyed = True
            if case == 'hard_deleted': f.registered['account'] = DMList([None])
            with self.subTest(case=case):
                self.assertTrue(f.store.allow_new_character(f.lobby))
                self.assertIsNone(f.registered['account'])

    def test_new_character_owner_drops_stale_restored_registration(self):
        # Gaia 2026-11-05 (Chasha): the restored body was dead, so a new
        # character spawned and took ownership on Login. The old registration
        # stayed and held Join forever once the new character died too.
        f = ReturnFixture()
        f.body.stat = 2
        self.assertTrue(f.store.allow_new_character(f.lobby))
        fresh = Body(f, f.home)
        fresh.persistence_owner_ckey, fresh.persistence_restored = None, False
        fresh.client = f.client
        f.world.append(fresh)
        fresh.record_persistence_owner = MethodType(f.proc('/mob/living/human/proc/record_persistence_owner', 'src', True), fresh)
        fresh.record_persistence_owner()
        self.assertIsNone(f.body.persistence_owner_ckey)
        self.assertIsNone(f.registered['account'])
        fresh.client, fresh.stat = None, 2
        self.assertTrue(f.store.allow_new_character(f.lobby))
        # The registered body itself logging in keeps its own registration.
        f = ReturnFixture()
        f.body.client = f.client
        f.body.record_persistence_owner = MethodType(f.proc('/mob/living/human/proc/record_persistence_owner', 'src', True), f.body)
        f.body.record_persistence_owner()
        self.assertIs(f.registered['account'][1], f.body)

    def test_live_or_missing_registered_body_still_holds_join(self):
        # Only a fully destroyed registration is released; a body that still
        # exists (even outside the world list) or an extra live owner keeps the hold.
        f = ReturnFixture()
        f.world.remove(f.body)
        self.assertFalse(f.store.allow_new_character(f.lobby))
        self.assertIs(f.registered['account'][1], f.body)
        f = ReturnFixture()
        f.body.gc_destroyed = True
        f.world.append(Body(f, f.home))
        self.assertFalse(f.store.allow_new_character(f.lobby))
        self.assertTrue(f.registered['account'])

    def test_fresh_account_is_allowed_only_without_pending_owned_recovery(self):
        f = ReturnFixture()
        f.world.remove(f.body)
        f.registered.clear()
        self.assertTrue(f.store.allow_new_character(f.lobby))
        f.env['persistence_player_restore_ready'] = False
        self.assertTrue(f.store.allow_new_character(f.lobby))  # genuine first world

    def test_runtime_body_reconnect_does_not_teleport(self):
        f = ReturnFixture()
        f.registered.clear()
        f.body.persistence_restored = f.body.inducedSSD = False
        self.assertTrue(f.store.reclaim_saved_player(f.lobby))
        self.assertIs(f.body.loc, f.home)
        self.assertFalse(f.pickers)

    def test_imported_body_first_return_is_consumed_before_later_lobby_reclaim(self):
        f = ReturnFixture()
        self.assertTrue(f.store.reclaim_saved_player(f.lobby))
        self.assertIs(f.body.loc, f.bed_turf)
        self.assertTrue(f.body.persistence_restored)
        self.assertFalse(f.registered)
        # Explicit engine boundaries: walk away, disconnect, enter a new lobby.
        # Both returns below still execute the complete production reclaim flow.
        f.body.loc = f.home
        f.body.client, f.body._key = None, None
        second_lobby = NS(client=f.client, spawning=False, close_spawn_windows=lambda: None)
        f.client.mob = second_lobby
        self.assertTrue(f.store.reclaim_saved_player(second_lobby))
        self.assertIs(f.client.mob, f.body)
        self.assertIs(f.body.loc, f.home, 'consumed first return teleported to bed twice')
        self.assertTrue(f.body.persistence_restored, 'customization suppression marker was cleared')

    def test_pending_import_and_ordinary_induced_sleep_have_distinct_return_admission(self):
        for pending in (True, False):
            for sleeping in (True, False):
                f = ReturnFixture()
                f.body.inducedSSD = sleeping
                if not pending: f.registered.clear()
                with self.subTest(pending=pending, sleeping=sleeping):
                    self.assertTrue(f.store.reclaim_saved_player(f.lobby))
                    self.assertIs(f.body.loc, f.bed_turf if pending else f.home)
                    self.assertEqual(f.body.inducedSSD, sleeping)
                    self.assertEqual(f.body.sleep_updates, 1 if sleeping else 0)
                    self.assertTrue(f.body.persistence_restored)

    def test_legacy_physical_zone_return_is_not_disabled_by_consumed_import_claim(self):
        f = ReturnFixture()
        f.registered.clear()
        f.body.loc = f.zone
        self.assertTrue(f.store.reclaim_saved_player(f.lobby))
        self.assertIs(f.body.loc, f.bed_turf)
        self.assertTrue(f.body.inducedSSD)
        self.assertEqual(f.body.sleep_updates, 1)

    def test_voluntary_sleeper_stays_asleep_on_reconnect(self):
        f = ReturnFixture()
        self.assertTrue(f.store.reclaim_saved_player(f.lobby))
        self.assertIs(f.client.mob, f.body)
        self.assertTrue(f.body.inducedSSD, 'reconnect woke a player who chose to sleep')
        self.assertEqual(f.body.sleeping, 66)
        self.assertEqual(f.body.sleep_updates, 1, 'sleep refresh loop was not restarted after the save')

    def test_gateway_handoff_rejects_slot_change_without_claiming_or_resurrecting(self):
        for changes_after_close in (False, True):
            with self.subTest(changes_after_close=changes_after_close):
                f = ReturnFixture()
                f.client.gateway_expected_slot = 1
                if changes_after_close:
                    f.lobby.close_spawn_windows = lambda: setattr(f, 'active_slot', 2)
                else:
                    f.active_slot = 2
                self.assertFalse(f.store.reclaim_saved_player(f.lobby))
                self.assertIs(f.client.mob, f.lobby)
                self.assertIsNone(f.body.key)
                self.assertEqual(f.registered['account'][1], f.body)
                self.assertFalse(f.claims)
                self.assertFalse(f.lobby.spawning)
                self.assertFalse(f.pickers)
                self.assertEqual(f.client.gateway_expected_slot, 1)

    def test_stale_gateway_selection_never_falls_through_to_fresh_creation(self):
        f = ReturnFixture()
        f.world.remove(f.body)
        f.registered.clear()
        f.client.gateway_expected_slot = 1
        f.active_slot = 2
        self.assertFalse(f.store.allow_new_character(f.lobby))
        self.assertIs(f.client.mob, f.lobby)
        self.assertFalse(f.claims)
        self.assertFalse(f.pickers)

    def test_gateway_matching_slot_uses_saved_body_and_consumes_hint(self):
        f = ReturnFixture()
        f.client.gateway_expected_slot = 1
        self.assertTrue(f.store.reclaim_saved_player(f.lobby))
        self.assertIs(f.client.mob, f.body)
        self.assertEqual(f.client.gateway_expected_slot, 0)
        self.assertEqual(f.pickers, [f.body])

    def test_sleep_refresh_loop_is_single_per_body(self):
        proc = adapter.extract(adapter.read(HELPERS), '/mob/living/human/proc/sleep_update')
        self.assertIn('/mob/living/human/var/tmp/sleep_update_queued', adapter.read(HELPERS))
        self.assertLess(proc.index('sleeping = 66'), proc.index('if (sleep_update_queued)'))
        self.assertLess(proc.index('if (sleep_update_queued)'), proc.index('spawn(600)'))
        self.assertLess(proc.index('sleep_update_queued = FALSE'), proc.rindex('sleep_update()'))

    def test_reclaim_leaves_delayed_customization_suppression_intact(self):
        nomads = adapter.extract(adapter.read('code/game/mob/living/carbon/human/nomads_spawn.dm'),
                                 '/mob/living/human/proc/nomads_spawn')
        self.assertRegex(nomads, r'if\(persistence_restored\)\n\s+return')
        reclaim = adapter.extract(SOURCE, '/map_storage/proc/reclaim_saved_player')
        self.assertNotIn('persistence_restored =', reclaim)
        self.assertLess(reclaim.index('if(C.mob != H)'), reclaim.index('persistence_restored_bodies.Remove(owner)'))

    def test_saved_container_and_vehicle_relationships_hold_without_extraction(self):
        for case in ('container', 'riding', 'driver', 'driver_vehicle', 'riding_mob'):
            f = ReturnFixture()
            if case == 'container': f.body.loc = NS(kind='/obj/container', loc=f.home)
            else: setattr(f.body, case, object())
            origin, items = f.body.loc, f.body.inventory
            with self.subTest(case=case):
                self.assertFalse(f.store.allow_new_character(f.lobby))
                self.assertIs(f.client.mob, f.lobby)
                self.assertIs(f.body.loc, origin)
                self.assertIs(f.body.inventory, items)

    def test_registered_bicycle_rider_reclaims_only_a_valid_seat(self):
        for case in ('valid', 'moved', 'occupant', 'unbuckled', 'unsafe_floor', 'airship'):
            with self.subTest(case=case):
                f = ReturnFixture()
                bike = NS(kind='/obj/structure/vehicle/bicycle', loc=f.home,
                          driver=f.body, buckled_mob=f.body, ontop=[f.body],
                          gc_destroyed=False, gcDestroyed=False, health=100, density=True)
                f.home.append(bike)
                f.body.inducedSSD = False
                f.body.driver = True
                f.body.driver_vehicle = f.body.buckled = bike
                if case == 'moved':
                    bike.loc = f.bed_turf
                elif case == 'occupant':
                    bike.buckled_mob = object()
                elif case == 'unbuckled':
                    f.body.buckled = None
                elif case == 'unsafe_floor':
                    f.home.kind = '/turf/floor/lava'
                elif case == 'airship':
                    bike.kind += '/airship'

                self.assertEqual(f.store.reclaim_saved_player(f.lobby), case == 'valid')
                self.assertIs(f.client.mob, f.body if case == 'valid' else f.lobby)
                self.assertIs(f.body.loc, f.home)
                self.assertIs(bike.driver, f.body)
                self.assertFalse(f.claims)
                if case == 'valid':
                    self.assertIs(f.body.buckled, bike)
                    self.assertNotIn('account', f.registered)
                else:
                    self.assertIs(f.registered['account'][1], f.body)

    def test_bed_sleep_keeps_items_location_and_unique_scalar_assignment(self):
        f = ReturnFixture()
        f.body.loc = f.bed_turf
        f.body.inducedSSD = False
        f.body.client = f.client
        f.bed_turf.append(f.bed)
        old = NS(kind='/obj/structure/bed', persistence_bed_owner_ckey='account')
        f.world.append(old)
        inventory = f.body.inventory
        self.assertTrue(f.body.enter_saved_bed_sleep())
        self.assertIs(f.body.loc, f.bed_turf)
        self.assertIs(f.body.inventory, inventory)
        self.assertIsNone(old.persistence_bed_owner_ckey)
        self.assertTrue(f.body.inducedSSD)
        self.assertEqual([True], f.body.rest_notes)  # the gateway learns of the bed sleep
        self.assertEqual(f.bed.persistence_bed_owner_ckey, 'account')
        # Sleeping again in a bed already theirs keeps its claim date (death_legacy.dm).
        self.assertFalse(hasattr(f.bed, 'persistence_bed_assigned_at'))
        f.bed.persistence_bed_owner_ckey = None
        f.body.inducedSSD = False
        self.assertTrue(f.body.enter_saved_bed_sleep())
        self.assertEqual(f.bed.persistence_bed_assigned_at, 235000)

    def test_assigned_bed_blocks_other_accounts_and_reports_previous_bed(self):
        f = ReturnFixture()
        f.body.loc, f.body.client = f.bed_turf, f.client
        f.bed_turf.append(f.bed)
        f.bed.assigned_to_other = MethodType(f.proc('/obj/structure/bed/proc/assigned_to_other', 'src, ckey', True), f.bed)
        taken = MethodType(f.proc('/mob/living/human/proc/saved_bed_taken_here', 'src', True), f.body)
        where = MethodType(f.proc('/mob/living/human/proc/saved_bed_assignment', 'src', True), f.body)
        self.assertFalse(taken())
        self.assertEqual(where(), 'here')
        f.bed.persistence_bed_owner_ckey = None
        self.assertFalse(taken())
        self.assertIsNone(where())
        f.world.append(NS(kind='/obj/structure/bed', loc=f.home, persistence_bed_owner_ckey='account'))
        self.assertEqual(where(), 'elsewhere')
        f.bed.persistence_bed_owner_ckey = 'other'
        self.assertTrue(taken())
        f.body.client = None
        self.assertFalse(taken())

    def test_people_on_the_browser_page_sleep_in_and_own_beds(self):
        f = self.own_bed_sleeper()
        f.body.client, f.page_player = None, True
        f.bed.persistence_bed_owner_ckey = None
        self.assertEqual(f.body.bed_owner_key(), 'account')
        self.assertIsNone(f.body.saved_bed_sleep_refusal())
        self.assertTrue(f.body.enter_saved_bed_sleep())
        self.assertEqual(f.bed.persistence_bed_owner_ckey, 'account')
        f = self.own_bed_sleeper()
        f.body.client = None  # nobody plays them
        self.assertIsNone(f.body.bed_owner_key())
        self.assertFalse(f.body.enter_saved_bed_sleep())

    def test_bed_sleep_refusal_does_not_claim_or_move(self):
        for case in ('save', 'guest', 'another_owner', 'dead'):
            f = ReturnFixture()
            f.body.loc, f.body.client, f.body.inducedSSD = f.bed_turf, f.client, False
            f.bed_turf.append(f.bed)
            if case == 'save': f.blocked = True
            if case == 'guest': f.client.key = 'Guest123'
            if case == 'another_owner': f.bed.persistence_bed_owner_ckey = 'other'
            if case == 'dead': f.body.stat = 2
            with self.subTest(case=case):
                self.assertFalse(f.body.enter_saved_bed_sleep())
                self.assertFalse(f.body.inducedSSD)
                self.assertIs(f.body.loc, f.bed_turf)

    def own_bed_sleeper(self):
        f = ReturnFixture()
        f.body.loc, f.body.client, f.body.inducedSSD = f.bed_turf, f.client, False
        f.bed_turf.append(f.bed)
        return f

    def test_own_bed_sleep_ignores_tile_clutter_and_stale_buckles(self):
        # Player report: Sleep refused the bed assigned to the sleeper's own account.
        for case in ('animal', 'corpse', 'crate', 'stale_buckle', 'deleted_sleeper', 'left_bed', 'owned_of_two'):
            f = self.own_bed_sleeper()
            if case == 'animal': f.bed_turf.append(NS(kind='/mob/living/simple_animal/mouse', density=False))
            if case == 'corpse': f.bed_turf.append(NS(kind='/mob/living/human', density=True, stat=2))
            if case == 'crate': f.bed_turf.append(NS(kind='/obj/structure/closet/crate', density=True))
            if case == 'stale_buckle': f.bed.buckled_mob = NS(gc_destroyed=False, gcDestroyed=False, buckled=None, loc=f.bed_turf)
            if case == 'deleted_sleeper': f.bed.buckled_mob = NS(gc_destroyed=True, gcDestroyed=False, buckled=f.bed, loc=f.bed_turf)
            if case == 'left_bed': f.bed.buckled_mob = NS(gc_destroyed=False, gcDestroyed=False, buckled=f.bed, loc=f.home)
            other = None
            if case == 'owned_of_two':
                other = NS(kind='/obj/structure/bed', loc=f.bed_turf, persistence_bed_owner_ckey=None, anchored=True,
                           buckle_lying=True, buckled_mob=None, gc_destroyed=False, gcDestroyed=False, density=False)
                f.wire_bed(other)
                f.bed_turf.insert(0, other)
            with self.subTest(case=case):
                self.assertIsNone(f.body.saved_bed_sleep_refusal())
                self.assertTrue(f.body.enter_saved_bed_sleep())
                self.assertEqual(f.bed.persistence_bed_owner_ckey, 'account')
                if other is not None:
                    self.assertIsNone(other.persistence_bed_owner_ckey)

    def test_free_bed_is_claimed_and_refusals_name_their_cause(self):
        f = self.own_bed_sleeper()
        f.bed.persistence_bed_owner_ckey = None
        self.assertTrue(f.body.enter_saved_bed_sleep())
        self.assertEqual(f.bed.persistence_bed_owner_ckey, 'account')
        for case, words in (('save', 'save or load'), ('recovery', 'recovery'), ('occupied', 'lying in this bed'),
                            ('loose', 'fastened'), ('water', 'solid, dry floor'), ('another_owner', 'someone else')):
            f = self.own_bed_sleeper()
            if case == 'save': f.blocked = True
            if case == 'recovery': f.env['persistence_player_restore_ready'] = False; f.artifacts.append('map_saves/1.sav')
            if case == 'occupied': f.bed.buckled_mob = NS(gc_destroyed=False, gcDestroyed=False, buckled=f.bed, loc=f.bed_turf)
            if case == 'loose': f.bed.anchored = False
            if case == 'water': f.bed_turf.kind = '/turf/floor/beach/water'
            if case == 'another_owner': f.bed.persistence_bed_owner_ckey = 'other'
            with self.subTest(case=case):
                refusal = f.body.saved_bed_sleep_refusal()
                self.assertIn(words, refusal)
                self.assertFalse(f.body.enter_saved_bed_sleep())
                self.assertFalse(f.body.inducedSSD)

    def test_bed_aboard_a_deck_over_water_is_slept_in(self):
        # Atlantic 2026-12-02: Sleep in a bed aboard a ship was refused as "not on
        # solid, dry floor", because the water under the deck counted, not the deck.
        for deck in (NS(kind='/obj/covers/repairedfloor/ship', density=False, wall=False),
                     NS(kind='/obj/structure/vehicleparts/frame/ship', density=True)):
            f = self.own_bed_sleeper()
            f.bed.persistence_bed_owner_ckey = None
            f.bed_turf.kind = '/turf/floor/beach/water/deep/saltwater'
            f.bed_turf.append(deck)
            with self.subTest(deck=deck.kind):
                self.assertIsNone(f.body.saved_bed_sleep_refusal())
                self.assertTrue(f.body.enter_saved_bed_sleep())
                self.assertEqual(f.bed.persistence_bed_owner_ckey, 'account')
                self.assertTrue(f.env['persistence_character_turf_safe'](f.bed_turf, f.body))
        # Open water with no deck still holds nobody, and a wall cover is no deck.
        f = self.own_bed_sleeper()
        f.bed_turf.kind = '/turf/floor/beach/water'
        f.bed_turf.append(NS(kind='/obj/covers/wood_wall', density=False, wall=True))
        self.assertIn('solid, dry floor', f.body.saved_bed_sleep_refusal())

    def test_sleep_verb_reports_cause_and_clears_a_stopped_sleep_flag(self):
        sleep = adapter.extract(adapter.read(HELPERS), '/mob/living/human/verb/mob_sleep')
        self.assertNotIn('Choose an available stationary bed', sleep)
        self.assertLess(sleep.index('if (sleeping)'), sleep.index('inducedSSD = FALSE'))
        self.assertLess(sleep.index('inducedSSD = FALSE'), sleep.index('saved_bed_sleep_refusal()'))
        self.assertLess(sleep.index('saved_bed_sleep_refusal()'), sleep.index('WWinput('))
        self.assertIn('log_game("Sleep refused for', sleep)

    def test_unsafe_turfs_rejected_without_arbitrary_spawn(self):
        f = ReturnFixture()
        safe = f.env['persistence_character_turf_safe']
        for kind in ('/turf/wall', '/turf/space', '/turf/floor/beach/water', '/turf/floor/lava'):
            self.assertFalse(safe(Turf(kind=kind), f.body))
        f.home.append(NS(kind='/obj/wall', density=True))
        self.assertFalse(safe(f.home, f.body))

    def test_upper_storey_floor_holds_a_character(self):
        f = ReturnFixture()
        safe = f.env['persistence_character_turf_safe']
        sky = Turf(kind='/turf/sky/building')
        self.assertFalse(safe(sky, f.body))
        sky.append(NS(kind='/obj/covers/repairedfloor', density=False, wall=False))
        self.assertTrue(safe(sky, f.body))

    def test_admission_and_sleep_source_paths_are_wired_before_creation(self):
        join = adapter.read('code/game/mob/new_player/new_player.dm')
        for name in ('handle_lobby_join', 'AttemptLateSpawn', 'fresh_character_admitted'):
            body = adapter.extract(join, '/mob/new_player/proc/' + name)
            self.assertIn('map_storage.allow_new_character(src)', body)
        create = adapter.extract(join, '/mob/new_player/proc/create_character')
        self.assertLess(create.index('fresh_character_admitted()'), create.index('new mobtype'))
        sleep = adapter.extract(adapter.read(HELPERS), '/mob/living/human/verb/mob_sleep')
        self.assertLess(sleep.index('enter_saved_bed_sleep()'), sleep.index('enter_bed_sleep()'))
        self.assertNotIn('enter_protected_sleep', sleep)
        self.assertIn('Only a completed world save preserves it on disk', sleep)
        wake = adapter.extract(adapter.read(HELPERS), '/mob/living/human/verb/mob_wakeup')
        self.assertNotIn('complete_protected_wakeup', wake)
        self.assertLess(wake.index('persistence_sleep_transfer_blocked()', wake.index('spawn(300)')), wake.index('inducedSSD = FALSE'))
        self.assertNotIn('in_protected_sleep_zone', adapter.read('code/game/mob/living/carbon/human/human_life.dm'))


class BedDestructionNoticeTests(unittest.TestCase):
    def test_hammer_notifies_only_after_accepted_removal(self):
        attack = adapter.read('code/game/objects/structures.dm').split(
            '/obj/structure/attackby(', 1)[1].split('// Called after a wrench', 1)[0]
        hammer = attack.split('else if (istype(O, /obj/item/weapon/hammer)', 1)[1]
        self.assertIn('if (do_ship_fixture_after(user, 25, src) && !QDELETED(src))', hammer)
        self.assertLess(hammer.index('!B.remove_padding()'), hammer.index('B.persistence_bed_notice_recipient(user)'))
        self.assertIn('\t\t\tqdel(src)\n\t\t\tif (bed_notice_owner && QDELETED(src))\n'
                      '\t\t\t\tpersistence_queue_bed_notice(bed_notice_owner, user.real_name)', hammer)
        bed = adapter.read('code/game/objects/structures/stool_bed_chair_nest/bed.dm')
        self.assertNotIn('persistence_queue_bed_notice', bed)

    def test_recipient_is_registered_owner_not_actor_or_account_alias(self):
        recipient = adapter.extract(SOURCE, '/obj/structure/bed/proc/persistence_bed_notice_recipient')
        self.assertIn('var/owner = persistence_bed_owner_ckey', recipient)
        self.assertIn('actor.mob != user', recipient)
        self.assertIn('IsGuestKey(actor.key)', recipient)
        self.assertIn('actor.owner_key() == owner', recipient)
        self.assertIn('return persistence_bed_notice_path(owner) ? owner : null', recipient)
        self.assertNotIn('account_key', recipient)
        path = adapter.extract(SOURCE, '/proc/persistence_bed_notice_path')
        self.assertIn('persistence_owner_valid(owner)', path)
        self.assertIn('IsGuestKey(owner_key_account(owner))', path)
        self.assertIn('length(owner) > 64', path)
        self.assertIn('data/persistence-bed-notices/bed-[owner].pending', path)

    def test_unread_notice_coalesces_and_is_consumed_only_by_owner(self):
        files, messages = {}, []
        clock = NS(realtime=1)
        def store(data, path):
            files[path] = data
            return True
        def remove(path):
            del files[path]
            return True
        def time2text(realtime, fmt, offset):
            self.assertEqual((fmt, offset), ('YYYY-MM-DD hh:00', 0))
            return {1: '2026-11-20 19:00', 2: '2026-11-20 21:00'}[realtime]
        class DmList(dict):
            def __getitem__(self, key):
                return self.get(key)

        def decode(text):
            value = json.loads(text)
            if isinstance(value, dict):
                return DmList(value)
            return DmList(enumerate(value, start=1)) if isinstance(value, list) else value

        env = dict(persistence_bed_return_enabled=lambda: True, IsGuestKey=lambda key: key.lower().startswith('guest'),
                   persistence_bed_notice_path=lambda owner: 'bed-' + owner, fexists=files.__contains__,
                   persistence_bed_notice_region=lambda: None,
                   text2file=store, fdel=remove, file2text=files.get, SPAN_WARNING=lambda message: message,
                   to_chat=lambda recipient, message: messages.append((recipient.ckey, message)),
                   log_world=self.fail, world=clock, time2text=time2text, list=DmList,
                   json_encode=json.dumps, json_decode=decode, islist=lambda value: isinstance(value, DmList),
                   length=len, istext=lambda value: isinstance(value, str), html_encode=html.escape)
        queue = adapter.project(SOURCE, '/proc/persistence_queue_bed_notice', 'owner, actor_name', env)
        env['persistence_bed_notice_message'] = adapter.project(
            SOURCE, '/proc/persistence_bed_notice_message', 'record', env)
        notice_source = SOURCE.split('\n#define PERSISTENCE_RETURN_SEARCH_RANGE', 1)[0]
        deliver = adapter.project(notice_source, '/proc/persistence_deliver_bed_notice', 'recipient', env)
        queue('owner', '<First Character>')
        clock.realtime = 2
        queue('owner', 'Different Character')
        deliver(NS(key='Another', ckey='another', account_key='owner', owner_key=lambda: 'another'))
        deliver(NS(key='Guest-1', ckey='owner', owner_key=lambda: 'owner'))
        self.assertEqual(json.loads(files['bed-owner']), {'hour_utc': '2026-11-20 19:00', 'actor_name': '<First Character>'})
        self.assertEqual(messages, [])
        deliver(NS(key='Owner', ckey='owner', owner_key=lambda: 'owner'))
        deliver(NS(key='Owner', ckey='owner', owner_key=lambda: 'owner'))
        self.assertEqual(files, {})
        self.assertEqual(messages, [('owner', '&lt;First Character&gt; destroyed your assigned bed in '
                                     'this region during the hour starting 2026-11-20 19:00 UTC.')])
        for contents in ('1', '[', '["Unrelated Time", "Unrelated Name"]', '{"unknown": true, "another": false}'):
            files['bed-owner'] = contents
            deliver(NS(key='Owner', ckey='owner', owner_key=lambda: 'owner'))
            self.assertNotIn('bed-owner', files)
            self.assertEqual(messages[-1], ('owner', 'Another player destroyed your assigned bed in this region.'))

    def test_chat_ready_is_common_to_lobby_and_reclaimed_connections(self):
        chat = adapter.read('code/modules/chat/chat.dm').split('\n#define MAX_CHAT_QUEUE', 1)[0]
        chat_ready = adapter.extract(chat, '/datum/chat/proc/on_ready')
        self.assertLess(chat_ready.index('is_ready = TRUE'), chat_ready.index('persistence_deliver_bed_notice(client)'))
        login = adapter.extract(adapter.read('code/modules/client/client_procs.dm'), '/client/New')
        self.assertLess(login.index('quickBan_rejected("Server")'), login.index('chat = new(src)'))
        self.assertLess(login.index('chat.load()'), login.index('if (!istype(mob, /mob/new_player))'))


if __name__ == '__main__':
    unittest.main()
