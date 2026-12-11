"""Subsidence of the land above: offline seam checks.

The native probe (probe.dm, run.py) checks the behaviour in a real build.
These checks keep the hooks and the rules in place.
"""
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[2]


def read(path):
    return (ROOT / path).read_text(encoding='utf-8')


SUBSIDENCE = read('code/modules/multiz/storey_rock_subsidence.dm')
ROCK = read('code/modules/multiz/storey_rock.dm')


class SubsidenceSources(unittest.TestCase):
    def test_included_after_props(self):
        dme = read('civ13.dme')
        self.assertLess(dme.index('multiz\\storey_rock_props.dm'), dme.index('multiz\\storey_rock_subsidence.dm'))

    def test_local_defines_undone_and_no_waits(self):
        for name in re.findall(r'^#define (\w+)', SUBSIDENCE, re.M):
            self.assertIn(f'#undef {name}', SUBSIDENCE)
        self.assertNotIn('spawn(', SUBSIDENCE)
        self.assertNotIn('sleep(', SUBSIDENCE)
        self.assertNotRegex(SUBSIDENCE, r'^var/(global/)?list/', 'no eager global lists')

    def test_rolled_only_when_the_roof_held(self):
        hook = ROCK.split('rock_roof_fall(T, storey, H))', 1)[1].split('\n\tvar/list/kind', 1)[0]
        self.assertIn('else if (!was_rubble)\n\t\trock_subsidence_roll(T, storey)', hook)

    def test_only_buildings_collapse(self):
        # The land is marked, never changed into another turf, and the gallery is never filled.
        self.assertNotIn('ChangeTurf', SUBSIDENCE)
        self.assertNotIn('rock_storey_fill', SUBSIDENCE)
        self.assertNotIn('qdel(R', SUBSIDENCE)
        self.assertIn("!istype(T, /turf/wall/rockwall)", SUBSIDENCE)
        self.assertIn('C.try_destroy()', SUBSIDENCE)
        self.assertIn('R.collapse_check()', SUBSIDENCE)

    def test_props_and_soft_beds_gate_it(self):
        wide = SUBSIDENCE.split('/proc/rock_subsidence_wide(', 1)[1].split('\n\n', 1)[0]
        self.assertIn('rock_roof_fall_bed_chance(rock_strata_at(T, storey))', wide)
        self.assertIn('rock_prop_near(T, storey)', wide)

    def test_documented(self):
        doc = read('docs/rock-storeys.md')
        self.assertIn('## Subsidence of the land above', doc)
        self.assertIn('tests/storey_subsidence/run.py', doc)
        self.assertNotIn('Subsidence of the land above is not built yet', doc)


if __name__ == '__main__':
    unittest.main()
