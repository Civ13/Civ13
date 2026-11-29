"""Offline authored-map and injected build tests; never starts BYOND or Git."""
import importlib.util
import json
from pathlib import Path
import re
import sys
import tempfile
from types import SimpleNamespace as NS
import unittest
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / 'tests/save_movement'))
from source_adapter import extract, project
spec = importlib.util.spec_from_file_location('nomads_catalog_supervisor', ROOT/'scripts/nomads-lifecycle/supervisor.py')
core = importlib.util.module_from_spec(spec)
spec.loader.exec_module(core)


class NomadsCatalogTests(unittest.TestCase):
    def test_every_declared_subtype_is_explicitly_audited(self):
        declarations = {}
        for path in (ROOT/'code/game/objects/map_metadata/nomads').glob('*.dm'):
            for match in re.finditer(r'^(/obj/map_metadata/nomads[^\r\n()]*)\r?\n((?:[\t ][^\n]*\n|\r?\n)*)', path.read_text(), re.M):
                identity = re.search(r'^\tID = (MAP_\w+)$', match[2], re.M)
                if identity:
                    declarations[match[1]] = (identity[1].removeprefix('MAP_'), path)
        source = (ROOT/'code/modules/persistence/durable_nomads.dm').read_text().split('/obj/map_metadata\n', 1)[0]
        admitted = set(re.findall(r'/obj/map_metadata/nomads(?:/[a-z_]+)*', source))
        # Region-only profiles declared outside the Nomads catalog folder.
        regions = {'/obj/map_metadata/nomads/barren', '/obj/map_metadata/nomads/barren/moon', '/obj/map_metadata/nomads/orbit',
                   '/obj/map_metadata/nomads/expedition', '/obj/map_metadata/nomads/mine'}
        self.assertEqual(set(declarations) | regions, admitted)
        self.assertEqual(len(admitted), 45)
        # The native probe and the --spatial runner pin the same count; keep them in
        # step here so a new profile fails offline instead of in the native lane.
        probe = (ROOT/'tests/nomads_persistence/probe.dm').read_text()
        self.assertIn(f'nomads_assert(index == {len(admitted)}, "audited profile count differs")', probe)
        self.assertIn(f'; {len(admitted)} profile metadata disk roundtrips', probe)
        runner = (ROOT/'tests/nomads_persistence/run.py').read_text()
        self.assertIn(f'range(1, {len(admitted) + 1}) if args.spatial', runner)
        dme = (ROOT/'civ13.dme').read_text().replace('\\', '/')
        for _, path in declarations.values():
            self.assertIn(str(path.relative_to(ROOT)).replace('\\', '/'), dme)

    def test_every_region_map_profile_can_save(self):
        # A shard-group region whose map metadata is missing here refuses
        # every save-and-stop ("supports native BYOND Gaia and Europe only").
        source = (ROOT/'code/modules/persistence/durable_nomads.dm').read_text().split('/obj/map_metadata\n', 1)[0]
        admitted = set(re.findall(r'/obj/map_metadata/nomads(?:/[a-z_]+)*', source))
        for path in list((ROOT/'maps/space').glob('*.dmm')) + list((ROOT/'maps/expedition').glob('*.dmm')):
            for profile in set(re.findall(r'/obj/map_metadata/nomads(?:/[a-z_]+)*', path.read_text())):
                with self.subTest(map=path.name):
                    self.assertIn(profile, admitted)

    def test_catalog_binds_every_authored_nomads_map_to_its_actual_id(self):
        declarations = {}
        for path in (ROOT/'code/game/objects/map_metadata/nomads').glob('*.dm'):
            text = path.read_text()
            for match in re.finditer(r'^(/obj/map_metadata/nomads[^\r\n()]*)\r?\n((?:[\t ][^\n]*\n|\r?\n)*)', text, re.M):
                identity = re.search(r'^\tID = (MAP_\w+)$', match[2], re.M)
                if identity: declarations[match[1]] = identity[1].removeprefix('MAP_')
        actual = {}
        for path in (ROOT/'maps/nomads').glob('*.dmm'):
            types = set(re.findall(r'/obj/map_metadata/nomads(?:/[a-z_]+)*', path.read_text()))
            self.assertEqual(len(types), 1, path.name)
            actual[declarations[types.pop()]] = path.name
        self.assertEqual(core.NOMADS_MAPS, actual)
        self.assertEqual(len(actual), 39)
        self.assertNotIn('NOMADS_WASTELAND_3', core.NOMADS_MAPS)

    def test_all_authored_maps_build_the_configured_map_and_verify_cache(self):
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            config = root/'config'
            config.mkdir()
            (config/'lifecycle-token.txt').write_text('a'*32)
            for identity, map_file in core.NOMADS_MAPS.items():
                with self.subTest(map=identity):
                    supervisor = core.Supervisor(dict(root=str(root/identity), map=identity, port=1714,
                        config_directory=str(config), repository=str(root/'unused'), git='GIT_DISABLED', python='PYTHON_DISABLED', compiler='NATIVE_DISABLED'))
                    def command(arguments, cwd=None, log=None, timeout=1800):
                        if arguments[:2] == ['GIT_DISABLED', 'clone']:
                            game = Path(arguments[-1])
                            (game/'code/modules/persistence').mkdir(parents=True)
                            (game/'code/modules/persistence/nomads_lifecycle.dm').write_text('// inert fixture')
                            (game/'civ13.dme').write_text('#include "maps/original.dmm"\n')
                        elif arguments[:2] == ['GIT_DISABLED', 'checkout']:
                            pass
                        elif arguments[0] == 'PYTHON_DISABLED':
                            pass
                        elif arguments[0] == 'NATIVE_DISABLED':
                            game = Path(cwd)
                            self.assertEqual((game/'civ13.dme').read_text().strip(), '#include "maps\\nomads\\'+map_file+'"')
                            for name in ('civ13.dmb', 'civ13.rsc'): (game/name).write_bytes(b'inert compiler result')
                            return '0 errors, 0 warnings'
                        else:
                            self.fail('Unexpected external action: '+repr(arguments))
                        return ''
                    with patch.object(supervisor, 'command', side_effect=command):
                        build = supervisor.build('a'*40)
                    manifest = json.loads((build/'build.json').read_text())
                    self.assertEqual(manifest['map'], identity)
                    with patch.object(supervisor, 'command', side_effect=AssertionError('cache invoked external action')):
                        self.assertEqual(supervisor.build('a'*40), build)
                    manifest['map'] = 'WRONG_MAP'
                    (build/'build.json').write_text(json.dumps(manifest))
                    with self.assertRaisesRegex(RuntimeError, 'identity changed'):
                        supervisor.build('a'*40)

    def test_unknown_map_refused_before_build_actions(self):
        with tempfile.TemporaryDirectory() as temporary:
            config = Path(temporary)/'config'
            config.mkdir()
            (config/'lifecycle-token.txt').write_text('a'*32)
            supervisor = core.Supervisor(dict(root=temporary, config_directory=str(config), map='UNREVIEWED_MAP', port=1714))
            with patch.object(supervisor, 'command') as command:
                with self.assertRaisesRegex(RuntimeError, 'Unsupported Nomads build map'):
                    supervisor.build('a'*40)
                command.assert_not_called()
            self.assertFalse((Path(temporary)/'builds').exists())

    def test_real_conditional_dme_selects_only_the_configured_map(self):
        source = (ROOT/'civ13.dme').read_text()
        for identity, name in core.NOMADS_MAPS.items():
            selected = core.select_nomads_map(source, identity)
            includes = re.findall(r'^#include "[^"\r\n]*\.dmm"', selected, re.M)
            self.assertEqual(includes, ['#include "maps\\nomads\\'+name+'"'])
            self.assertEqual(source.split('// BEGIN_SELECTED_MAP')[0], selected.split('// BEGIN_SELECTED_MAP')[0])
            self.assertEqual(source.split('// END_SELECTED_MAP')[1], selected.split('// END_SELECTED_MAP')[1])

    def test_malformed_map_blocks_and_external_includes_are_rejected(self):
        source = (ROOT/'civ13.dme').read_text()
        for bad in (source.replace('// END_SELECTED_MAP', ''),
                    source.replace('// BEGIN_SELECTED_MAP', '// BEGIN_SELECTED_MAP\n// BEGIN_SELECTED_MAP'),
                    source.replace('#ifdef EXTRACTION_MODERN_CITY_MAP', '#ifdef UNREVIEWED_MAP'),
                    re.sub(r'#include "maps\\nomads\\[a-z_0-9]+\.dmm"', lambda m: '#include "maps\\other\\unreviewed.dmm"', source),
                    source+'\n#include "maps/other.dmm"\n',
                    '#include "one.dmm"\n#include "two.dmm"\n'):
            with self.subTest(input=bad[-70:]), self.assertRaises(RuntimeError):
                core.select_nomads_map(bad, 'NOMADS')

    def test_lava_check_reads_the_register_not_the_world(self):
        # A save asks once a second while the world settles. Searching the
        # world took 0.28 s a time on the 1,041,440-cell North America map.
        nomads = (ROOT/'code/modules/persistence/durable_nomads.dm').read_text()
        body = nomads.split('/obj/map_metadata/proc/durable_nomads_lava_active()', 1)[1].split('\n/obj/map_metadata/proc/', 1)[0]
        self.assertNotIn('in world', body)
        self.assertIn('for(var/turf/T in lava_turfs)', body)
        # A turf keeps its reference when it changes type: stale entries are dropped, not trusted.
        self.assertLess(body.index('if(!istype(L))'), body.index('if(L.dries || L.spreads) return TRUE'))
        self.assertIn('lava_turfs -= T', body)
        lava = (ROOT/'code/modules/1713/natural_disasters.dm').read_text()
        self.assertEqual(lava.count('var/global/list/lava_turfs = list()'), 1)
        constructor = lava.split('/turf/floor/lava\n', 1)[1].split('/turf/floor/lava/persistence_runtime_var', 1)[0]
        # Registered before the parent constructor and for every lava turf, whatever its flags.
        self.assertLess(constructor.index('lava_turfs[src] = TRUE'), constructor.index('..(loc, floortype)'))
        self.assertLess(constructor.index('lava_turfs[src] = TRUE'), constructor.index('if (dries)'))



class OilRushTreasuryTests(unittest.TestCase):
    def setUp(self):
        self.map_source = (ROOT/'code/game/objects/map_metadata/nomads/nomads_extended.dm').read_text()
        self.prefix = '/obj/map_metadata/nomads/extended'

    def test_status_win_and_restore_never_reuse_the_faction_tax_field(self):
        status = extract(self.map_source, self.prefix + '/proc/check_oil')
        win = extract(self.map_source, self.prefix + '/update_win_condition')
        self.assertNotIn('custom_civs', self.map_source)
        self.assertIn('oil_rush_progress = sample_oil_progress()', status)
        self.assertIn('oil_rush_progress[faction]', status)
        self.assertIn('oil_rush_progress[faction]', win)
        self.assertIn('durable_schedule("nomads_oil_check", 1200)', status)
        restore = (ROOT/'code/modules/persistence/durable_nomads.dm').read_text()
        section = restore.split('/map_storage/proc/restore_durable_nomads(', 1)[1].split('\n/obj/map_metadata/', 1)[0]
        self.assertIn('oil_map.oil_rush_progress = null', section)
        schema = restore.split('/obj/map_metadata/proc/durable_nomads_schema(', 1)[1].split('\n/obj/map_metadata/', 1)[0]
        self.assertNotIn('oil_rush_progress', schema)

    def test_oil_liters_not_coin_balance_determine_the_winner(self):
        class Assoc(dict):
            def __missing__(self, key):
                return None
        deposits = [NS(faction='Wolves', storedvalue=1000), NS(faction='Wolves', storedvalue=2000),
                    NS(faction='Bears', storedvalue=20), NS(faction=None, storedvalue=4000),
                    NS(faction='Bears', storedvalue=5000, deleted=True)]
        sample = project(self.map_source, self.prefix + '/proc/sample_oil_progress', '',
                         dict(world=deposits, list=Assoc, typed_iter=lambda entries, _: entries,
                              QDELETED=lambda atom: getattr(atom, 'deleted', False)))
        liters = sample()
        self.assertEqual(liters, {'Wolves': 3000, 'Bears': 20})
        taxes = {'Wolves': 2, 'Bears': 3500}

        def win(progress, after_grace):
            reports = []
            ticker = NS(finished=False)
            check = project(self.map_source, self.prefix + '/update_win_condition', 'win_condition_spam_check',
                            dict(win_condition_spam_check=False, oil_rush_open=lambda: after_grace,
                                 oil_rush_progress=progress, custom_faction_nr=['Bears', 'Wolves'],
                                 custom_civs=taxes, oiltarget=3000, world=None, to_chat=lambda *_: None,
                                 show_global_battle_report=reports.append, ticker=ticker))
            return check(False), reports, ticker.finished

        self.assertEqual(win(None, True), (False, [], False))
        self.assertEqual(win(liters, False), (False, [], False))
        self.assertEqual(win(Assoc(Bears=20), True), (None, [], False))
        self.assertEqual(win(liters, True), (True, [None], True))
        self.assertEqual(taxes, {'Wolves': 2, 'Bears': 3500})


if __name__ == '__main__':
    unittest.main()
