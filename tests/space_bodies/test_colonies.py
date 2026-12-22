"""Body plans and the colonies tool (tools/space_bodies, docs/connected-regions-plan.md).

Native evidence: python3 tests/ecology_spawning/run_linux.py . tests/space_bodies/links_probe.dm
(the real plan files read by space_body_links.dm, both ways, the group filter).
"""
import json
from pathlib import Path
import re
import sys
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT))

from tools.space_bodies.colonies import colonies, edge_errors, links_of, plan_errors  # noqa: E402

MOON = json.loads((ROOT / 'config/space/bodies/moon.json').read_text(encoding='utf-8'))
EDGE = (ROOT / 'code/modules/persistence/region_edge.dm').read_text(encoding='utf-8')
BARREN = (ROOT / 'code/modules/space/barren_world.dm').read_text(encoding='utf-8')
DME = (ROOT / 'civ13.dme').read_text(encoding='utf-8-sig')


def tiny(**links):
    plan = {'body': 'testbody', 'colonies': {
        'tb_a': {'map': 'maps/space/tb_a.dmm', 'seed': 't-0', 'width': 64, 'height': 80},
        'tb_b': {'map': 'maps/space/tb_b.dmm', 'seed': 't-0', 'width': 64, 'height': 80}},
        'links': [dict({'from': 'tb_a', 'side': 'east', 'to': 'tb_b'}, **links)]}
    return plan


class PlanTests(unittest.TestCase):
    def test_moon_plan_is_sound(self):
        self.assertEqual(plan_errors(MOON), [])
        self.assertTrue(MOON['colonies']['moon']['existing'])

    def test_links_hold_both_ways(self):
        links = links_of(tiny(stretch=[0.2, 0.6], to_stretch=[0.1, 0.5]))
        self.assertEqual(links['tb_a']['east']['tb_b'], [0.2, 0.6])
        self.assertEqual(links['tb_b']['west']['tb_a'], [0.1, 0.5])

    def test_bad_plans_refused(self):
        self_link = tiny()
        self_link['links'][0]['to'] = 'tb_a'
        self.assertTrue(plan_errors(self_link))
        overlap = tiny()
        overlap['links'].append({'from': 'tb_a', 'side': 'east', 'to': 'tb_b', 'stretch': [0.5, 1]})
        self.assertTrue(any('overlapping' in e for e in plan_errors(overlap)))
        self.assertTrue(plan_errors(tiny(stretch=[0.6, 0.2])))
        shared = tiny()
        shared['colonies']['tb_b']['height'] = 96
        self.assertTrue(any('share the height file' in e for e in plan_errors(shared)))
        shared['colonies']['tb_b']['seed'] = 't-1'
        self.assertEqual(plan_errors(shared), [])
        shared['colonies']['tb_b']['seed'] = 'Moon-1'
        self.assertTrue(any('already in the game' in e for e in plan_errors(shared)))
        unknown = tiny()
        unknown['links'][0]['to'] = 'nowhere'
        self.assertTrue(plan_errors(unknown))

    def test_existing_moon_edge_has_open_ground(self):
        self.assertEqual(edge_errors(MOON, {'moon': ROOT / 'maps/space/moon.dmm'}), [])
        with tempfile.TemporaryDirectory() as tmp:
            # The same map under ice is refused.
            text = (ROOT / 'maps/space/moon.dmm').read_text(encoding='utf-8')
            icy = Path(tmp) / 'moon.dmm'
            icy.write_text(re.sub(r'/turf/floor/dirt/dust[\w/]*', '/turf/floor/beach/water/ice', text), encoding='utf-8')
            self.assertTrue(edge_errors(MOON, {'moon': icy}))

    def test_generates_two_linked_colonies(self):
        with tempfile.TemporaryDirectory() as tmp:
            report = colonies(tiny(), Path(tmp) / 'out')
            self.assertTrue(report['accepted'], report['errors'])
            self.assertEqual(report['generated'], ['tb_a', 'tb_b'])
            out = Path(tmp) / 'out'
            for cid in ('tb_a', 'tb_b'):
                self.assertTrue((out / 'maps' / (cid + '.dmm')).exists())
                self.assertTrue((out / 'survey' / (cid + '.json')).exists())
            group = json.loads((out / 'group.json').read_text())
            self.assertEqual([r['id'] for r in group['regions']], ['tb_a', 'tb_b'])
            self.assertNotIn('port', group['regions'][0])
            self.assertEqual(json.loads((out / 'links.json').read_text())['tb_b']['west']['tb_a'], [0.0, 1.0])
            self.assertIn('/obj/map_metadata/nomads/barren/moon', (out / 'maps' / 'tb_a.dmm').read_text())


class GameContracts(unittest.TestCase):
    def test_edges_fall_back_to_body_links(self):
        self.assertIn('return space_body_links(shard_group.region)', EDGE)
        self.assertIn('#include "code\\modules\\space\\space_body_links.dm"', DME)

    def test_barren_surface_is_walked(self):
        self.assertIn('edge_crossing_z = 1', BARREN)
        self.assertIn('cut_retired_levels = 1', BARREN)


if __name__ == '__main__':
    unittest.main()
