"""scripts/shard-group/region_maps.py: a land's map as code and a grid for a shared build."""
import json
from pathlib import Path
import sys
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / 'scripts' / 'shard-group'))
import region_maps  # noqa: E402

CELLS = '"aa" = (/turf/floor/dirt,/area/caribbean)\n"ab" = (/obj/a{name = "x, (y)"},/mob/b,/turf/floor/grass,/area/caribbean/sea)\n'


def grid(*blocks):
    return CELLS + '\n' + '\n'.join('(%d,1,1) = {"\n%s\n"}' % (x, '\n'.join(rows)) for x, rows in blocks) + '\n'


class MapModelTests(unittest.TestCase):
    def test_runs_go_along_the_rows_from_the_lower_left(self):
        width, height, kinds, runs = region_maps.map_model(grid((1, ['aaaaab', 'abaaaa'])))
        self.assertEqual((3, 2), (width, height))
        self.assertEqual([['/area/caribbean/sea', '/turf/floor/grass', '/obj/a{name = "x, (y)"}', '/mob/b'],
                          ['/area/caribbean', '/turf/floor/dirt']], kinds)
        self.assertEqual([1, 1, 2, 4, 1, 1], runs)

    def test_a_map_saved_in_columns_reads_the_same(self):
        whole = region_maps.map_model(grid((1, ['aaaaab', 'abaaaa'])))
        self.assertEqual(whole, region_maps.map_model(grid((1, ['aa', 'ab']), (2, ['aa', 'aa']), (3, ['ab', 'aa']))))
        self.assertEqual(whole, region_maps.map_model(grid((1, ['aaaaab', 'abaaaa'])).replace('\n', '\r\n')))

    def test_maps_that_need_their_own_build_say_why(self):
        plain = grid((1, ['aaaa']))
        for text, reason in ((plain + '\n(1,1,2) = {"\naaaa\n"}\n', 'more than one level'),
                             (plain.replace('/area/caribbean)', '/area/caribbean{name = "x"})'), 'settings of its own'),
                             (plain.replace('/turf/floor/dirt', '/turf/floor/dirt,/turf/floor/grass'), '2 turfs'),
                             (grid((1, ['aa']), (3, ['aa'])), 'gap'), (grid((1, ['aaac'])), 'not defined'), ('', 'no grid')):
            with self.subTest(reason=reason), self.assertRaisesRegex(region_maps.Unsupported, reason):
                region_maps.map_model(text)

    def test_the_repository_lands_can_share(self):
        lands = [path for folder in ('nomads', 'space') for path in sorted((ROOT / 'maps' / folder).glob('*.dmm'))
                 if path.name.startswith(('nomads_earth', 'nomads_ocean_', 'nomads_americas', 'nomads_gaia', 'moon', 'barren'))]
        self.assertGreater(len(lands), 12)
        for path in lands:
            with self.subTest(land=path.name):
                width, height, kinds, runs = region_maps.map_model(path.read_text(encoding='utf-8'))
                self.assertEqual(width * height, sum(runs[1::2]))
                self.assertEqual(len(kinds), max(runs[::2]))


class SourcesTests(unittest.TestCase):
    def test_regions_with_the_same_map_share_its_code(self):
        with tempfile.TemporaryDirectory() as folder:
            tree = Path(folder)
            (tree / 'a.dmm').write_text(grid((1, ['aaab'])))
            (tree / 'deep.dmm').write_text(grid((1, ['aaab'])) + '(1,1,2) = {"\naaab\n"}\n')
            lands, own = region_maps.write_sources(tree, {'far1': tree / 'a.dmm', 'far2': tree / 'a.dmm', 'deep': tree / 'deep.dmm'})
            self.assertEqual({'far1', 'far2'}, set(lands))
            self.assertIn('more than one level', own['deep'])
            made = tree / region_maps.FOLDER
            code = (made / 'lands.dm').read_text()
            self.assertEqual(2, code.count('if ("far1", "far2")'))
            self.assertEqual([[2, 1, 1, 1, 2, 1]], [json.loads(path.read_text()) for path in made.glob('*.json')])


if __name__ == '__main__':
    unittest.main()
