"""Pure source preparation and evidence-parser adversaries; never launch BYOND."""
import importlib.util
from pathlib import Path
import re
import unittest
spec = importlib.util.spec_from_file_location('smoke_runner', Path(__file__).with_name('run.py'))
runner = importlib.util.module_from_spec(spec)
spec.loader.exec_module(runner)

class HarnessTests(unittest.TestCase):
    def test_prepared_production_and_pinned_historical_bodies(self):
        for historical in (False, True):
            files = runner.prepare(runner.ROOT, '.smoke_test', historical)
            self.assertNotIn('.dmm"', files['.smoke_test.dme'])
            self.assertIn('/datum/global_init/New()\n\treturn\n', files['.smoke_test_world.dm'])
            self.assertEqual(files['.smoke_test_chem.dm'].count('smoke_fixture_observe('), 1)
            self.assertEqual('spawn_owned_smoke' in files['.smoke_test_chem.dm'], not historical)

    def test_emission_and_particle_bodies_preserve_historical_behavior(self):
        baseline = (runner.ROOT/'tests/chemical_smoke_ownership/baseline.dm').read_text()
        fixed = (runner.ROOT/'code/game/objects/effects/chem/chemsmoke.dm').read_text()
        old = baseline.split('/datum/effect/effect/system/smoke_spread/chem/start()\n', 1)[1].split('//------------------------------------------', 1)[0].strip()
        new = fixed.split('/datum/effect/effect/system/smoke_spread/chem/proc/emit_cloud()\n', 1)[1].split('/datum/effect/effect/system/smoke_spread/chem/proc/spawn_owned_smoke', 1)[0].strip()
        new = new.replace('var/list/activation = system_lifetime\n', '').lstrip()
        new = re.sub(r'^\s*pending_smoke\+\+\n', '', new, flags=re.M).replace('spawn_owned_smoke(activation, ', 'spawnSmoke(')
        # The storey a cloud fills (#9986) is checked by tests/storey_edges; strip its lines.
        new = re.sub(r'\n\t*if \(length\(loft_pieces\) && storey_of\(A\) != smoke_storey\)\n\t*continue', '', new)
        new = new.replace(' // any storey: the storey is checked below', '')
        # Proc doc comments (///) were added after the baseline; they change no behaviour.
        new = re.sub(r'(?m)^///[^\n]*(\n|$)', '', new).strip()
        self.assertEqual(old, new)
        anchor = '/datum/effect/effect/system/smoke_spread/chem/proc/spawnSmoke('
        fixed_tail = re.sub(r'(?m)^\tsmoke\.smoke_storey = smoke_storey\n', '', fixed.split(anchor, 1)[1])
        fixed_tail = re.sub(r'(?m)^///[^\n]*\n', '', fixed_tail)
        self.assertEqual(baseline.split(anchor, 1)[1], fixed_tail)

    def test_strict_positive(self):
        runner.verify('DONE chemical smoke ownership\nPASS chemical smoke ownership\n', 0)

    def test_strict_historical_failure(self):
        runner.verify('FAIL automatic systems release hidden holders\nDONE chemical smoke ownership\n', 0, True)

    def test_rejects_infrastructure_and_wrong_controls(self):
        good = 'FAIL automatic systems release hidden holders\nDONE chemical smoke ownership\n'
        for log, code in [(good,1), (good+'RUNTIME null\n',0), (good+'Bad ref\n',0),
                          (good+'FAIL unrelated\n',0), (good.replace('hidden holders','changed'),0),
                          (good+'PASS chemical smoke ownership\n',0),
                          (good.replace('DONE chemical smoke ownership',''),0), (good+good,0)]:
            with self.subTest(log=log, code=code), self.assertRaises(ValueError):
                runner.verify(log, code, True)

if __name__ == '__main__': unittest.main()
