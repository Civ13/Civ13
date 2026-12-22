"""The ready-made maps in maps/liminal: current, distinct, and each with its own map ID and title."""
from pathlib import Path
import re
import unittest
from tools.liminal_maps.native import DEAD_LIGHT,ESCAPE_TYPES,LIGHT,parse_dmm
from tools.liminal_maps.ready_maps import FOLDER,READY,ready_document,ready_maps

ROOT=Path(__file__).resolve().parents[2]
META=(ROOT/'code/game/objects/map_metadata/liminal_facility.dm').read_text(encoding='utf-8')


class ReadyMapTests(unittest.TestCase):
    def test_files_match_the_generator(self):
        self.assertEqual([],ready_maps(check=True),'run python3 -m tools.liminal_maps ready')
        self.assertEqual(sorted(READY),sorted(p.stem for p in FOLDER.glob('*.dmm')))
    def test_no_main_floor_room_is_on_two_maps(self):
        hubs=[r['archetype'] for name in READY for r in ready_document(name)['rooms'] if re.fullmatch(r'hub\d',r['id'])]
        self.assertEqual(9,len(hubs));self.assertEqual(9,len(set(hubs)))
    def test_the_car_park_map_has_dark_places(self):
        # Its creature sees people only in the light.
        self.assertIn('threat_type = /mob/living/simple_animal/hostile/prowler/attendant',META.split('/obj/map_metadata/liminal_facility/second\n')[1].split('\n\n')[0])
        for name in READY:
            grid,_,_=parse_dmm((FOLDER/(name+'.dmm')).read_text(encoding='utf-8'))
            parts=[part for entry in grid.values() for part in entry];lit,dead=parts.count(LIGHT),parts.count(DEAD_LIGHT)
            self.assertTrue(0.1<lit/(lit+dead)<0.4 if name=='liminal_facility_2' else lit>4*dead,(name,lit,dead))
    def test_each_map_runs_its_own_metadata(self):
        defines=(ROOT/'code/__defines/maps.dm').read_text(encoding='utf-8');titles=set()
        job=re.search(r'allowed_maps = list\((.*?)\)',META).group(1).split(', ')
        for name,(_,suffix) in READY.items():
            grid,_,_=parse_dmm((FOLDER/(name+'.dmm')).read_text(encoding='utf-8'))
            found=[part for entry in grid.values() for part in entry if part.startswith('/obj/map_metadata')]
            self.assertEqual([ESCAPE_TYPES['metadata']+suffix],found)
            block=META.split('\n'+found[0]+'\n')[1].split('\n\n')[0]
            define='MAP_'+name.upper();self.assertIn('\tID = '+define+'\n',block)  # servers find the file by this ID
            self.assertIn(f'#define {define} "{name.upper()}"\n',defines);self.assertIn(define,job)
            titles.add(re.search(r'title = "(.+)"',block).group(1))
        self.assertEqual(3,len(titles))
