"""Static DMM export of the default chapter: determinism, parse-back and refusals."""
from copy import deepcopy
import json
from pathlib import Path
import re
import tempfile
import unittest
from tools.liminal_maps.prototype import preset,generate
from tools.liminal_maps.__main__ import write_bundle
from tools.liminal_maps.native import AREA,FLOORS,WALL,WALLS,ExportError,build_cells,dmm_text,export,parse_dmm,verify_export
from tools.liminal_maps.rooms import ASSETS

ROOT=Path(__file__).resolve().parents[2]
# Update together with an intended change to the rooms, turfs or exporter.
DEFAULT_MAP_SHA256='a3528742b17f6da9a2b872f755c08ae8d343353a95b715be35dea40309bc14b0'


def defined_types():
    types=set()
    for path in (ROOT/'code').rglob('*.dm'):
        for line in path.read_text(encoding='utf-8',errors='ignore').splitlines():
            m=re.match(r'(/[A-Za-z0-9_/]+)\s*(?://.*)?$',line)
            if m:types.add(m.group(1))
    return types


class ExportTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.doc=generate(preset())['document'];cls.tmp=tempfile.TemporaryDirectory();cls.root=Path(cls.tmp.name)
        cls.complete=export(cls.doc,cls.root/'export')
    @classmethod
    def tearDownClass(cls):cls.tmp.cleanup()
    def test_default_map_is_deterministic(self):
        self.assertEqual(DEFAULT_MAP_SHA256,self.complete['files']['map.dmm'])
        again=export(self.doc,self.root/'again')
        self.assertEqual(self.complete['files'],again['files'])
    def test_parse_back_and_verify(self):
        report=verify_export(self.root/'export',self.doc)
        self.assertEqual('VERIFIED_STATIC_DMM',report['status']);self.assertFalse(report['native_ready'])
        proof=json.loads((self.root/'export/parse-back.json').read_text())
        self.assertEqual('PARSED_BACK_EQUAL',proof['status']);self.assertEqual(87*45,proof['tiles']);self.assertEqual(66,proof['apertures'])
    def test_every_type_exists_in_the_codebase(self):
        known=defined_types();paths=[AREA,*FLOORS.values(),*WALLS.values(),*(t for t,_ in ASSETS.values())]
        self.assertEqual([],[p for p in paths if p not in known])
    def test_walkable_floor_stays_walkable(self):
        cells,_=build_cells(self.doc);rows=self.doc['blueprint']['rows'];dense={t for t,solid in ASSETS.values() if solid}
        for (x,y),entry in cells.items():
            is_wall=entry[-2].startswith(WALL)
            self.assertEqual(rows[y][x] in 'WV',is_wall,(x,y))
            if rows[y][x]=='F':self.assertFalse(any(part.split('{')[0] in dense or 'density = 1' in part for part in entry[:-2]),(x,y))
            if rows[y][x]=='B':self.assertTrue(any(part.split('{')[0] in dense or 'density = 1' in part for part in entry[:-2]),(x,y))
    def test_wall_joints_are_written_into_the_map(self):
        cells,_=build_cells(self.doc);rows=self.doc['blueprint']['rows'];w,h=len(rows[0]),len(rows)
        for (x,y),entry in cells.items():
            if rows[y][x] not in 'WV':continue
            joint=int(re.search(r'icon_state = "[a-z]+(\d+)"',entry[-2]).group(1))
            for dx,dy,bit in ((0,1,1),(0,-1,2),(1,0,4),(-1,0,8)):
                if 0<=x+dx<w and 0<=y+dy<h:self.assertEqual(rows[y+dy][x+dx] in 'WV',bool(joint&bit),(x,y))
    def test_sidecar_anchors(self):
        side=json.loads((self.root/'export/sidecar.json').read_text())
        self.assertEqual('STATIC_EXPORT_ONLY_NO_MODE',side['status'])
        self.assertEqual(['find-marker','service-task'],[o['id'] for o in side['objectives']])
        self.assertEqual(['SERVICE_DONE'],side['exits'][0]['requires_flags'])
        grid,_,_=parse_dmm((self.root/'export/map.dmm').read_text())
        floors=set(FLOORS.values())
        for anchor in side['spawns']+side['objectives']+side['exits']:
            x,y=anchor['at'];self.assertIn(grid[(x-1,y-1)][-2].split('{')[0],floors,anchor['id'])
    def test_tampered_export_is_refused(self):
        folder=self.root/'tampered';export(self.doc,folder)
        text=(folder/'map.dmm').read_text();(folder/'map.dmm').write_text(text.replace(WALL+'{','/turf/floor/plating/steel{',1))
        with self.assertRaises(ExportError):verify_export(folder,self.doc)
    def test_existing_output_is_refused(self):
        with self.assertRaises(ValueError):export(self.doc,self.root/'export')
    def test_plan_from_other_rooms_is_refused(self):
        doc=deepcopy(self.doc);doc['content_version']='liminal-authored-rooms/0.2.0'
        with self.assertRaises(ExportError) as caught:build_cells(doc)
        self.assertIn('VERSION',str(caught.exception))
    def test_furniture_on_the_wrong_kind_of_tile_is_refused(self):
        rows=self.doc['blueprint']['rows'];solid=next((x,y) for y,r in enumerate(rows) for x,c in enumerate(r) if c=='B')
        for tile,code in (('F','WALKABLE_BLOCKED'),('W','WALL_CONTENT'),('V','VOID')):
            doc=deepcopy(self.doc);r=doc['blueprint']['rows'];r[solid[1]]=r[solid[1]][:solid[0]]+tile+r[solid[1]][solid[0]+1:]
            with self.assertRaises(ExportError) as caught:build_cells(doc)
            self.assertIn(code,str(caught.exception))
    def test_parser_rejects_malformed_maps(self):
        cells,_=build_cells(self.doc);text=dmm_text(cells,87,45)
        for broken in [text.replace('/area/caribbean/roofed)','/area/caribbean/roofed,/obj/structure/sink)',1),
                       text.replace('(1,1,1) = {"\n','(1,1,1) = {"\nzz\n',1),
                       text.replace('"}\n','')]:
            with self.assertRaises(ExportError):parse_dmm(broken)
    def test_cli_bundle_round_trip(self):
        from tools.liminal_maps.__main__ import main
        import contextlib,io,sys
        chapter=self.root/'chapter';chapter.mkdir();write_bundle(chapter,generate(preset()))
        argv=sys.argv
        try:
            sys.argv=['liminal_maps','export',str(chapter),'--out',str(self.root/'cli')]
            with contextlib.redirect_stdout(io.StringIO()):self.assertEqual(0,main())
            sys.argv=['liminal_maps','verify-export',str(self.root/'cli'),'--chapter',str(chapter)]
            with contextlib.redirect_stdout(io.StringIO()):self.assertEqual(0,main())
        finally:sys.argv=argv
