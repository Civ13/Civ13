"""The authored rooms: furniture types and densities, chairs, lower-floor twins and drawing errors."""
from pathlib import Path
import re
import unittest
from tools.liminal_maps import rooms
from tools.liminal_maps.catalog import ARCHETYPES,PLANS
from tools.liminal_maps.native import SWALLOWED,furniture

ROOT=Path(__file__).resolve().parents[2]
DENSITY=re.compile(r'\tdensity\s*=\s*(\w+)')
TABLES={'desk','round_table','glass_table'}


def densities():
    """{type: density written in its own definition, or None} for every type in code/."""
    out={}
    for path in (ROOT/'code').rglob('*.dm'):
        current=None
        for line in path.read_text(encoding='utf-8',errors='ignore').splitlines():
            m=re.match(r'(/(?:obj|turf)/[A-Za-z0-9_/]+)\s*(?://.*)?$',line)
            if m:current=m.group(1);out.setdefault(current,None)
            elif line and not line[0].isspace() and not line.startswith('//'):current=None
            elif current and DENSITY.match(line):out[current]=DENSITY.match(line).group(1) in ('TRUE','1')
    return out


class RoomTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):cls.dense=densities()
    def test_assets_exist_and_are_solid_where_the_game_stops_a_walker(self):
        # Props stop every walker, dense or not: /obj/structure/props/CanPass lets nobody through.
        self.assertIn('/obj/structure/props/CanPass(',(ROOT/'code/modules/1713/structures.dm').read_text(encoding='utf-8'))
        for name,(path,solid) in rooms.ASSETS.items():
            self.assertIn(path,self.dense,name)
            parent=path
            while parent and self.dense.get(parent) is None:parent=parent.rpartition('/')[0]
            if name not in rooms.WALL_LOOKS:self.assertEqual(solid,path.startswith('/obj/structure/props/') or bool(parent and self.dense[parent]),name)
    def test_big_pieces_fill_the_tiles_their_collision_box_covers(self):
        code=(ROOT/'code/modules/1713/structures.dm').read_text(encoding='utf-8')
        for name,(w,h) in rooms.SPANS.items():
            path=rooms.ASSETS[name][0].replace('/van','')
            block=code.split('\n'+path+'\n')[1].split('\n/')[0]
            self.assertIn(f'bound_width = {w*32}\n',block+'\n',name);self.assertIn(f'bound_height = {h*32}\n',block+'\n',name)
        self.assertIn('bound_x = 0',furniture(dict(asset='boiler',position=[0,0],direction=2)))
        for name,plan in PLANS.items():
            for o in plan['objects']:
                for x,y in rooms.covered(o):self.assertEqual('X',plan['mask'][y][x],name)
    def test_every_asset_is_used(self):
        self.assertEqual(set(rooms.ASSETS),{o['asset'] for p in PLANS.values() for o in p['objects']})
    def test_main_floor_rooms_have_a_twin_as_walkable_as_they_are(self):
        hubs=[n for n,s in rooms.ROOMS.items() if s['role']=='HUB'];self.assertEqual(10,len(hubs))
        for name in hubs:
            above,under=PLANS[name],PLANS[name+'_below']
            self.assertEqual(above['mask'],under['mask'],name)
            self.assertFalse(any('swallowed' in o for o in above['objects']),name)
            gone=[o for o in under['objects'] if 'swallowed' in o];self.assertGreaterEqual(len(gone),3,name)
            for o in gone:
                side=o['swallowed'];x,y=o['position'];dx,dy={1:(0,1),2:(0,-1),4:(1,0),8:(-1,0)}[side['into']]
                self.assertTrue(0<side['depth']<32,name)
                if not o.get('hung') and side['into']!=2:self.assertIn((x+dx,y+dy),under['walls'],name)  # sideways only into a wall
                if o.get('hung'):self.assertIn((x,y),under['walls'],name)
    def test_twins_repeat_exactly(self):
        for name,spec in rooms.ROOMS.items():
            if spec['role']=='HUB':self.assertEqual(rooms.below(name,rooms.parse(name,spec)),{k:PLANS[name+'_below'][k] for k in ('width','height','mask','floor','walls','objects')})
    def test_things_on_a_desk_go_down_with_it(self):
        desk=dict(asset='desk',position=[1,1],direction=2,swallowed=dict(into=2,depth=10))
        paper=dict(desk,asset='paper',raised=True)
        self.assertEqual(SWALLOWED+'{prop = /obj/structure/table/modern/table; into = 2; depth = 10; density = 1}',furniture(desk,True))
        self.assertEqual('/obj/item/weapon/paper{pixel_y = -2}',furniture(paper))
    def test_raised_things_stand_on_a_table(self):
        for name,plan in PLANS.items():
            tables={tuple(o['position']) for o in plan['objects'] if o['asset'] in TABLES and not o.get('hung')}
            for o in plan['objects']:
                if o.get('raised'):self.assertIn(tuple(o['position']),tables,name)
    def test_false_doors_are_only_pictures(self):
        for name,plan in PLANS.items():
            for o in plan['objects']:
                if o['asset'] in rooms.WALL_LOOKS:self.assertTrue(o.get('hung') and furniture(o).startswith(SWALLOWED),name)
    def test_drawing_errors_are_refused(self):
        spec=dict(rows=['#####','#...#','#...#','#...#','#####'],floor='carpet',wall='paper',alt='steel',alt2='concrete',chair='wood_chair',legend={},hang=[],
                  anchors=dict(spawn=[],objective=[],exit=[]))
        self.assertEqual(9,len(rooms.parse('t',spec)['floor']))
        for change in (dict(rows=['#####','#..#','#####']),dict(rows=['#####','#.?.#','#####']),dict(hang=[(2,2,'clock')]),dict(hang=[(2,4,'clock')])):
            with self.assertRaises((ValueError,KeyError,IndexError)):rooms.parse('t',dict(spec,**change))
    def test_rooms_have_a_note_and_a_name(self):
        for name,spec in rooms.ROOMS.items():self.assertTrue(spec['note'].endswith('.'),name)
        self.assertEqual(set(ARCHETYPES),set(PLANS))


if __name__=='__main__':unittest.main()
