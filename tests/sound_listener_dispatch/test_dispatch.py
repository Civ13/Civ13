"""Offline source projection of sound dispatch; no BYOND server is launched."""
import importlib.util
from pathlib import Path
import re
import sys
from types import SimpleNamespace
import unittest

ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / 'code/game/sound.dm'
MACROS = ROOT / 'code/_macros.dm'
spec = importlib.util.spec_from_file_location('sound_adapter', ROOT / 'tests/save_movement/source_adapter.py')
adapter = importlib.util.module_from_spec(spec)
spec.loader.exec_module(adapter)
DECL = '/proc/playsound'
OLD = 'istype(source) && isnewplayer(M)'
NEW = 'isnewplayer(M) && istype(source)'


class Exclusions:
    def __init__(self, entries):
        self.entries = entries

    def Find(self, value):
        return value in self.entries


class Listener:
    def __init__(self, name, kinds, z=1, client=True, on_play=None):
        self.name, self.kinds, self.client, self.on_play = name, kinds, client, on_play
        self.loc = SimpleNamespace(z=z)

    def playsound_local(self, *args):
        self.events.append(('play', self.name))
        if self.on_play:
            self.on_play()


def execute(source_text, source, players, excluded=(), distance=1, footstep_storey=None, footstep_barriers=None, loft_pieces=(1,), aloft=False):
    events, calls = [], []
    for player in players:
        if player is not None:
            player.events = events
    def istype(value):
        calls.append('source')
        return bool(getattr(value, 'atom', False))
    def isnewplayer(value):
        calls.append('listener')
        return '/mob/new_player' in getattr(value, 'kinds', ())
    def get_turf(value):
        return getattr(value, 'loc', None)
    env = {
        'sound_listeners': lambda: players, 'agent_characters': [],
        'discord_play_session': lambda listener: getattr(listener, 'discord', False),
        'isarea': lambda value: False, 'istype': istype, 'isnewplayer': isnewplayer,
        'get_sfx': lambda sound: sound, 'storey_sound_volume': lambda listener, source, vol: vol, 'get_rand_frequency': lambda: 123,
        'get_turf': get_turf, 'get_dist': lambda mob, turf: distance if turf is not None else 99,
        'echofiends_hear': lambda *args: events.append(('echo',)),
        'agent_hear_sound': lambda *args: events.append(('agent',)),
        'outbreak_sound': lambda *args: None,
        'isnull': lambda value: value is None, 'length': len, 'loft_pieces': loft_pieces, 'aloft_any': lambda: aloft,
        'storey_of': lambda listener: getattr(listener, 'storey', 0),
        'storey_footstep_barriers': lambda source, origin, listener, storey: footstep_barriers.get(storey, 0),
        'storey_footstep_volume': lambda volume, distance, floors: round(volume * 0.5 ** floors / (1 + distance / 4)),

    }
    body = adapter.extract(source_text, DECL)
    body = body.replace('players_who_heard += M', 'players_who_heard.append(M)')
    body = body.replace('agent_characters.len', 'len(agent_characters)')
    # The projector accepts Python strings but not DM's file or null literals.
    body = body.replace("M.playsound_local(null, 'sound/effects/thud.ogg',", "M.playsound_local(None, 'sound/effects/thud.ogg',")
    fn = adapter.project(DECL + '(source,soundin,vol,vary,extrarange,falloff,is_global,excluded,footstep_storey)\n' + body + '\n',
                         DECL, 'source,soundin,vol,vary,extrarange,falloff,is_global,excluded,footstep_storey', env)
    heard = fn(source, 'sound', 50, False, 0, None, False, Exclusions(excluded), footstep_storey)
    return events, [item.name for item in heard], calls


class SoundDispatchTests(unittest.TestCase):
    def setUp(self):
        self.after = SOURCE.read_text(encoding='utf-8')
        self.assertEqual(self.after.count(NEW), 1)
        self.before = self.after.replace(NEW, OLD, 1)
        self.assertIn('#define isnewplayer(A) istype(A, /mob/new_player)', MACROS.read_text(encoding='utf-8'))

    def test_input_matrix_and_modeled_type_checks(self):
        for source_kind in ('atom', 'null', 'invalid'):
            for listener_kind in ('human', 'lobby', 'null', 'invalid'):
                with self.subTest(source=source_kind, listener=listener_kind):
                    source = SimpleNamespace(atom=True, loc=SimpleNamespace(z=1)) if source_kind == 'atom' else (None if source_kind == 'null' else 42)
                    listener = None if listener_kind == 'null' else Listener(listener_kind,
                        {'/mob/new_player'} if listener_kind == 'lobby' else ({'/mob/living'} if listener_kind == 'human' else set()), client=listener_kind != 'invalid')
                    old = execute(self.before, source, [listener])
                    new = execute(self.after, source, [listener])
                    self.assertEqual(old[:2], new[:2])
                    expected = -1 if source_kind == 'atom' and listener_kind != 'lobby' else (1 if source_kind != 'atom' and listener_kind == 'lobby' else 0)
                    self.assertEqual(len(new[2]) - len(old[2]), expected)

    def test_filters_and_source_mutation_preserve_order(self):
        def run(text):
            source = SimpleNamespace(atom=True, loc=SimpleNamespace(z=1))
            first = Listener('first', {'/mob/living'}, on_play=lambda: setattr(source, 'atom', False))
            lobby = Listener('lobby', {'/mob/new_player'})
            excluded = Listener('excluded', {'/mob/living'})
            remote = Listener('remote', {'/mob/living'}, z=2)
            offline = Listener('offline', {'/mob/living'}, client=False)
            return execute(text, source, [first, lobby, excluded, remote, offline], [excluded])[:2]
        self.assertEqual(run(self.before), run(self.after))
        self.assertEqual(run(self.after), ([('echo',), ('play', 'first'), ('play', 'lobby')], ['first', 'lobby']))
        self.assertNotEqual(run(self.after.replace(NEW, 'isnewplayer(M) || istype(source)', 1)), run(self.before))

    def test_footsteps_keep_clear_audio_but_closed_floors_use_nonpositional_thuds(self):
        source = SimpleNamespace(atom=True, loc=SimpleNamespace(z=1))
        actual = {}
        listeners = [Listener(str(i), {'/mob/living'}) for i in range(4)]
        for i, listener in enumerate(listeners):
            listener.storey = i
            listener.playsound_local = lambda *args, i=i: actual.setdefault(i, args)
        execute(self.after, source, listeners, footstep_storey=0,
                footstep_barriers={2: 1, 3: 2})
        self.assertEqual(actual[0][:3], (source.loc, 'sound', 50))
        self.assertEqual(actual[1][:3], (source.loc, 'sound', 50))
        self.assertEqual(actual[2][:3], (None, 'sound/effects/thud.ogg', 20))
        self.assertEqual(actual[3][:3], (None, 'sound/effects/thud.ogg', 10))

    def test_landing_surface_step_does_not_play_for_a_vehicle_at_a_sentinel_storey(self):
        source = SimpleNamespace(atom=True, loc=SimpleNamespace(z=1))
        listener = Listener('sky', {'/mob/living'})
        listener.storey = 1000
        result = execute(self.after, source, [listener], footstep_storey=0,
                         footstep_barriers={1000: -1}, loft_pieces=(), aloft=True)
        self.assertEqual(result[1], [])

    def test_flat_map_keeps_the_original_footstep(self):
        source = SimpleNamespace(atom=True, loc=SimpleNamespace(z=1))
        listener = Listener('ground', {'/mob/living'})
        got = []
        listener.playsound_local = lambda *args: got.append(args)
        execute(self.after, source, [listener], footstep_storey=0, loft_pieces=())
        self.assertEqual(got[0][:3], (source.loc, 'sound', 50))

    def test_step_emitters_preserve_stealth_and_dont_play_ground_terrain_for_loft_steps(self):
        ground = (ROOT / 'code/game/turfs/turf.dm').read_text()
        loft = (ROOT / 'code/modules/multiz/loft_storeys.dm').read_text()
        self.assertIn('if (!H.loft_floor && H.m_intent != "stealth" && H.m_intent != "proning")', ground)
        self.assertIn('playsound(src, footstepsound, fsvol, TRUE, footstep_storey = storey_of(H))', ground)
        self.assertIn('if (m_intent != "stealth" && m_intent != "proning" && !carried_by_vehicle())\n'
                      '			playsound(dest, "woodfootsteps", L.step_volume, TRUE, footstep_storey = L.storey)', loft)

    def test_muffled_agent_footsteps_are_not_published_with_exact_coordinates(self):
        source = (ROOT / 'code/modules/agent_control/agent_characters.dm').read_text()
        dispatch = adapter.extract(source, '/proc/agent_hear_sound')
        guard = dispatch.index('storey_footstep_barriers(source, footstep_storey, T, storey_of(M))')
        agent_event = dispatch.index('C.hear_sound(source, label, vol, kind)')
        self.assertIn('continue', dispatch[guard:agent_event])

    def test_a_character_played_from_discord_hears_without_a_client(self):
        source = SimpleNamespace(atom=True, loc=SimpleNamespace(z=1))
        played, idle = Listener('played', (), client=None), Listener('idle', (), client=None)
        played.discord = True
        self.assertEqual(execute(self.after, source, [played, idle])[1], ['played'])

    def test_out_of_range_does_not_play(self):
        source = SimpleNamespace(atom=True, loc=SimpleNamespace(z=1))
        player = Listener('far', {'/mob/living'})
        self.assertEqual(execute(self.after, source, [player], distance=22)[:2],
                         execute(self.before, source, [player], distance=22)[:2])
        self.assertEqual(execute(self.after, source, [player], distance=22)[1], [])


class BarracksAmbienceTests(unittest.TestCase):
    def test_crowd_is_allowed_on_the_pitch_and_stands_but_not_at_the_entrance(self):
        sys.path.insert(0, str(ROOT / 'tools'))
        from mapmerge2.dmm import DMM

        barracks = (ROOT / 'code/modules/tdm_barracks/barracks_world.dm').read_text(encoding='utf-8')
        allowed = set(re.search(r'ambience_area_types = list\(([^)]+)\)', barracks)[1].split(', '))
        venue = DMM.from_file(ROOT / 'maps/special/tdm_barracks.dmm')
        to_check = {
            (86, 10, 1): True,  # midfield
            (79, 3, 1): True,   # south bleachers
            (89, 17, 1): True,  # north bleachers
            (92, 18, 1): True,  # football kit apron
            (85, 19, 1): False, # auditorium entrance
            (74, 17, 1): False, # west passage
            (1, 1, 1): False,   # blocking border inherits the football map's track
        }
        for point, audible in to_check.items():
            with self.subTest(point=point):
                self.assertEqual(audible, venue.get_tile(point)[-1] in allowed)

    def test_leaving_the_venue_clears_the_loop_before_falling_back_to_area_sound(self):
        area = (ROOT / 'code/game/area/areas.dm').read_text(encoding='utf-8')
        proc = adapter.extract(area, '/area/proc/play_ambience')
        gate = proc.index('!is_type_in_list(src, map.ambience_area_types)')
        selection = proc.index('pick(src.ambience)')
        self.assertLess(gate, selection)
        self.assertRegex(proc[gate:selection], r'if \(lastsound\)\s+stop_ambience\(L\)\s+return')
        self.assertIn('sound(null, channel = SOUND_CHANNEL_AMBIENCE)', adapter.extract(area, '/proc/stop_ambience'))


class FixtureSoundOriginTest(unittest.TestCase):
    def test_doors_and_fireplaces_keep_their_object_as_sound_origin(self):
        root = Path(__file__).resolve().parents[2] / "code/game/objects/structures"
        for path in ("door.dm", "door_bars.dm", "door_features.dm", "fire_doors.dm", "kitchen/oven.dm"):
            with self.subTest(path=path):
                source = (root / path).read_text(encoding="utf-8")
                self.assertIn("playsound(src,", source)
                self.assertNotIn("playsound(get_turf(src),", source)


class SoundFalloffTests(unittest.TestCase):
    OLD = 'S.volume -= min(0, (max(distance - 7, 0) * 1.5))'
    NEW = 'S.volume = max(0, S.volume - max(distance - 7, 0) * 1.5)'

    def setUp(self):
        self.after = SOURCE.read_text(encoding='utf-8')
        self.assertEqual(self.after.count(self.NEW), 1)
        self.before = self.after.replace(self.NEW, self.OLD, 1)

    def _run_local(self, source_text, distance, vol, is_void_pair=False):
        played = []
        listener = SimpleNamespace(client=True, ear_deaf=0, loc=SimpleNamespace(x=0, y=0, z=1), hallucination=0, druggy=0, drowsyness=0, confused=0, sleeping=0)
        turf_source = SimpleNamespace(x=distance, y=0, z=1)
        area_src = SimpleNamespace(is_void_area=is_void_pair, sound_env=0)
        area_me = SimpleNamespace(is_void_area=False, sound_env=0)
        env = {
            'src': listener,
            'played': played,
            'discord_play_session': lambda mob: None,
            'get_sfx': lambda s: s,
            'sound': lambda s: SimpleNamespace(path=s, wait=False, channel=False, volume=0, environment=-1, frequency=0, x=0, y=0, z=0, falloff=0),
            'get_rand_frequency': lambda: 123,
            'isturf': lambda obj: obj is not None,
            'get_turf': lambda obj: obj.loc if hasattr(obj, 'loc') else obj,
            'get_dist': lambda a, b: distance,
            'get_area': lambda obj: area_src if obj is turf_source else area_me,
            'ceil': lambda v: int(-(-v // 1)),
            'istype': lambda obj, t=None: False,
            'FALLOFF_SOUNDS': 0.5,
            'PSYCHOTIC': 25,
            'DRUGGED': 23,
            'DIZZY': 24,
            'UNDERWATER': 22,
            'TRUE': True,
            'FALSE': False,
        }
        body = adapter.extract(source_text, '/mob/proc/playsound_local')
        body = (body
                .replace('client ? null : discord_play_session(src)', '(None if src.client else discord_play_session(src))')
                .replace('(!client && !play) || ear_deaf > 0', '(not src.client and not play) or src.ear_deaf > 0')
                .replace('(falloff ? falloff : FALLOFF_SOUNDS)', '(falloff if falloff else FALLOFF_SOUNDS)')
                .replace('istype(src,/mob/living/)', 'istype(src, "/mob/living/")')
                .replace('src << S', 'played.append(S)')
                .replace('play.hear_file(S)', 'played.append(S)'))
        fn = adapter.project(
            '/mob/proc/playsound_local(turf_source, soundin, vol, vary, frequency, falloff, is_global)\n' + body + '\n',
            '/mob/proc/playsound_local',
            'turf_source, soundin, vol, vary, frequency, falloff, is_global',
            env,
        )
        fn(turf_source, 'sound', vol, False, None, None, False)
        return played

    def test_distance_falloff_reduces_volume_and_clamps_to_zero(self):
        self.assertEqual(self._run_local(self.after, 0, 50)[0].volume, 50)
        self.assertEqual(self._run_local(self.after, 7, 50)[0].volume, 50)
        self.assertEqual(self._run_local(self.after, 8, 50)[0].volume, 48.5)
        self.assertEqual(self._run_local(self.after, 17, 50)[0].volume, 35)
        self.assertEqual(self._run_local(self.after, 21, 50)[0].volume, 29)
        self.assertEqual(self._run_local(self.after, 21, 20), [])

    def test_old_min_zero_formula_never_attenuates(self):
        self.assertEqual(self._run_local(self.before, 17, 50)[0].volume, 50)
        self.assertEqual(self._run_local(self.before, 21, 20)[0].volume, 20)


if __name__ == '__main__':
    unittest.main()
