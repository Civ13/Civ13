"""The ocean regions (docs/ocean-regions.md): maps, metadata and sea links.

Run: python3 -m unittest discover -s tests/ocean_maps
"""
import ast
import re
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / 'tools'))

from world_links import crossings, load  # noqa: E402
from ocean_maps import generate  # noqa: E402

LAND_MAPS = {
    'northamerica': ('maps/nomads/nomads_americas_north.dmm', 1),
    'southamerica': ('maps/nomads/nomads_americas_south.dmm', 1),
    'europe': ('maps/nomads/nomads_earth_europe.dmm', 1),
    'mediterranean': ('maps/nomads/nomads_earth_mediterranean.dmm', 1),
    'africa': ('maps/nomads/nomads_earth_africa.dmm', 1),
    'asia': ('maps/nomads/nomads_earth_asia.dmm', 1),
    'oceania': ('maps/nomads/nomads_earth_oceania.dmm', 1),
    'greenland': ('maps/nomads/nomads_earth_greenland.dmm', 1),
    'antarctica': ('maps/nomads/nomads_earth_antarctica.dmm', 1),
    'gaia': ('maps/nomads/nomads_gaia.dmm', 2),
    'desert': ('maps/nomads/nomads_desert.dmm', 2),
    'jungle': ('maps/nomads/nomads_jungle.dmm', 2),
}

LEGACY_MAPS = {name: (f'maps/nomads/nomads_{name}.dmm', 1) for name in ('asia', 'europe', 'oceania')}


def load_level(path, z):
    text = (ROOT / path).read_text(encoding='utf-8')
    keys = {}
    for m in re.finditer(r'^"(\w+)" = \((.*)\)$', text, re.M):
        keys[m.group(1)] = m.group(2)
    width = len(next(iter(keys)))
    m = re.search(r'^\(1,1,%d\) = \{"\n(.*?)\n"\}' % z, text, re.M | re.S)
    rows = [[keys[r[i:i + width]] for i in range(0, len(r), width)] for r in m.group(1).split('\n')]
    return rows[::-1]  # rows[y - 1][x - 1]


def edge_row(rows, side):
    if side == 'south':
        return rows[0]
    if side == 'north':
        return rows[-1]
    return [r[0] if side == 'west' else r[-1] for r in rows]


def stretch(row, lo, hi):
    n = len(row)
    first = min(max(round(lo * n) + 1, 1), n)
    last = min(max(round(hi * n), first), n)
    return row[first - 1:last]


def turf_type(cell):
    return re.search(r'/turf/[\w/]+', cell).group()


def water(cell):
    turf = turf_type(cell)
    return turf.startswith('/turf/floor/beach/water') and '/ice' not in turf


class OceanMapTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.table = load()
        cls.sea = crossings(cls.table, 'sail')
        cls.levels = {}

    def level(self, region):
        if region not in self.levels:
            if region in self.table['oceans']:
                self.levels[region] = load_level('maps/nomads/nomads_ocean_%s.dmm' % region, 1)
            else:
                self.levels[region] = load_level(*LAND_MAPS[region])
        return self.levels[region]

    def test_maps_are_written_from_the_table(self):
        self.assertEqual(generate.main(['--check']), 0)

    def test_five_oceans(self):
        self.assertEqual(set(self.table['oceans']), {'atlantic', 'pacific', 'indian', 'arctic', 'southern'})

    def test_each_map_has_its_size_metadata_and_one_landing(self):
        for oid, ocean in self.table['oceans'].items():
            with self.subTest(oid):
                text = (ROOT / ('maps/nomads/nomads_ocean_%s.dmm' % oid)).read_text(encoding='utf-8')
                self.assertEqual(text.count('/obj/map_metadata/nomads/ocean/%s,' % oid), 1)
                self.assertEqual(text.count('JoinLateCiv'), 1)
                rows = self.level(oid)
                self.assertEqual((len(rows[0]), len(rows)), tuple(ocean['size']))
                self.assertNotIn('(1,1,2)', text)
                landings = [cell for row in rows for cell in row if 'JoinLateCiv' in cell]
                self.assertEqual(len(landings), 1)
                self.assertIn('/turf/floor/beach/sand,', landings[0])

    def test_insets_are_breakers(self):
        for oid, ocean in self.table['oceans'].items():
            rows = self.level(oid)
            for inset in ocean.get('insets', []):
                x0, y0, x1, y1 = inset['box']
                with self.subTest(oid=oid, land=inset['land']):
                    self.assertTrue(all('breakers' in rows[y - 1][x - 1] for y in (y0, y1) for x in (x0, x1)))
                    self.assertTrue(water(rows[y0 - 2][x0 - 2]) and water(rows[y1][x1]))

    def test_every_ocean_edge_leads_on_or_is_ice(self):
        for oid, ocean in self.table['oceans'].items():
            sides = set(self.sea.get(oid, {})) | set(ocean.get('wrap', []))
            if 'west' in ocean.get('wrap', []):
                sides.add('east')
            if ocean.get('ice'):
                sides.add(ocean['ice'][0])
            with self.subTest(oid):
                self.assertEqual(sides, {'north', 'south', 'east', 'west'})

    def test_sea_links_have_open_water_both_ends(self):
        for link in self.table['links']:
            if link['kind'] == 'walk':
                continue
            for region, side, lo, hi in (link['a'], link['b']):
                with self.subTest(region=region, side=side, lo=lo):
                    cells = stretch(edge_row(self.level(region), side), lo, hi)
                    turfs = [turf_type(cell) for cell in cells]
                    self.assertTrue(any(turf.startswith('/turf/floor/beach/water/deep')
                                        and '/breakers' not in turf and '/underwater' not in turf for turf in turfs))
                    if link['kind'] == 'sail':
                        self.assertGreater(sum(water(cell) for cell in cells) / len(cells), 0.5)

    def test_island_lands_are_insets(self):
        lands = {i['land'] for o in self.table['oceans'].values() for i in o.get('insets', [])}
        self.assertEqual(lands, {'gaia', 'greenland'})

    def test_metadata_is_cheap_and_registered(self):
        dm = (ROOT / 'code/game/objects/map_metadata/nomads/nomads_ocean.dm').read_text(encoding='utf-8')
        base = dm.split('/obj/map_metadata/nomads/ocean\n')[1].split('\n\n')[0]
        for line in ('building_levels = 0', 'ecology_wildlife_cap = 0',
                     'wild_plant_cap = 0', 'new_player_start_z = 1'):
            self.assertIn(line, base)
        # No map digs down to a cave level any more; open sea has no underground at all.
        self.assertNotIn('dig_down_underground', dm)
        self.assertNotIn('underground_compiled_z', base)
        dme = (ROOT / 'civ13.dme').read_text(encoding='utf-8')
        self.assertIn('#include "code\\modules\\naval\\ocean_regions.dm"', dme)
        self.assertIn('#include "code\\game\\objects\\map_metadata\\nomads\\nomads_ocean.dm"', dme)
        defines = (ROOT / 'code/__defines/maps.dm').read_text(encoding='utf-8')
        durable = (ROOT / 'code/modules/persistence/durable_nomads.dm').read_text(encoding='utf-8')
        jobs = (ROOT / 'code/modules/1713/jobs/nomads.dm').read_text(encoding='utf-8')
        supervisor = (ROOT / 'scripts/nomads-lifecycle/supervisor.py').read_text(encoding='utf-8')
        for oid in self.table['oceans']:
            with self.subTest(oid):
                map_id = 'MAP_NOMADS_OCEAN_%s' % oid.upper()
                self.assertIn('#define %s "NOMADS_OCEAN_%s"' % (map_id, oid.upper()), defines)
                block = dm.split('/obj/map_metadata/nomads/ocean/%s\n' % oid)[1].split('\n\n')[0]
                self.assertIn('ID = %s' % map_id, block)
                self.assertIn('ocean = "%s"' % oid, block)
                self.assertIn('/obj/map_metadata/nomads/ocean/%s,' % oid, durable)
                self.assertIn(map_id + ',', jobs)
                self.assertIn("'NOMADS_OCEAN_%s': 'nomads_ocean_%s.dmm'" % (oid.upper(), oid), supervisor)

    def test_dm_tables_name_the_oceans(self):
        dm = (ROOT / 'code/modules/persistence/world_links.dm').read_text(encoding='utf-8')
        for oid in self.table['oceans']:
            self.assertIn('\t"%s" = list(' % oid, dm.split('var/global/list/world_oceans')[1].split('\n)\n')[0])
        self.assertIn('"gaia" = list(250, 560, 299, 594)', dm)
        # Oceans are no voyage destination: the continent layout lists lands only.
        layout = dm.split('var/global/list/continent_layout')[1]
        for oid in self.table['oceans']:
            self.assertNotIn('"%s"' % oid, layout)


def dm_body(text, signature):
    start = text.index(signature + '\n')
    end = re.search(r'^/[^/*]', text[start + len(signature) + 1:], re.M)
    return text[start:start + len(signature) + 1 + end.start()] if end else text[start:]


def read(path):
    return (ROOT / path).read_text(encoding='utf-8')


class ShipEdgeCrossingTests(unittest.TestCase):
    """Ships over linked map edges (code/modules/naval/ship_edge_crossing.dm)."""

    @classmethod
    def setUpClass(cls):
        cls.table = load()
        cls.sea = crossings(cls.table, 'sail')

    def test_every_sail_stretch_leads_back_from_the_far_side(self):
        # What sea_edge_link_at() looks up leaving, sea_edge_anchorage() looks up
        # arriving: the far side's opposite edge names this region.
        opposite = {'north': 'south', 'south': 'north', 'east': 'west', 'west': 'east'}
        for region, sides in self.sea.items():
            for side, stretches in sides.items():
                for dest, lo, hi, kind, dlo, dhi in stretches:
                    with self.subTest(region=region, side=side, dest=dest):
                        back = [s for s in self.sea[dest][opposite[side]] if s[0] == region]
                        self.assertEqual(len(back), 1)
                        self.assertEqual((back[0][1], back[0][2]), (dlo, dhi))

    def test_crew_leave_as_one_party(self):
        ship = read('code/modules/naval/ship_crossing.dm')
        away = dm_body(ship, '/obj/structure/hull_tiller/proc/cross_away(id, voyage, list/hold, list/sea_edge = null, datum/sleep_sailing/berth_order = null, mob/living/human/berth_pilot = null, datum/agent_sea_crossing/agent_order = null)')
        self.assertIn('gate.depart_party(crew)', away)
        self.assertNotIn('gate.depart(H)', away)
        # Her record rides with the first of them; the edge with her record.
        self.assertIn('var/list/lead = pending[ready[1]]', ship)
        self.assertIn('lead["ship"] = record', ship)
        self.assertIn('if (H == crew[1] && islist(sea_edge))', away)
        self.assertIn('extra["sea_edge"] = sea_edge', away)
        travel = read('code/modules/persistence/region_travel.dm')
        party = dm_body(travel, '/obj/structure/region_gate/proc/depart_party(list/members)')
        # One escrow for everyone, never one per traveller.
        self.assertEqual(party.count('transfer_bridge.begin_escrow('), 1)
        self.assertIn('transfer_bridge.begin_escrow(destination, payloads, departure_fast_escrow(), return_scholars, departure_escrow_guard(hold), locked_vehicle)', party)
        self.assertIn('/obj/structure/region_gate/proc/departure_fast_escrow()\n\treturn TRUE', travel)
        self.assertIn('return !agent_order', dm_body(ship, '/obj/structure/region_gate/sea_crossing/departure_fast_escrow()'))
        self.assertIn('REGION_TRAVEL_PARTY_MAX', party)
        self.assertIn('length(json_encode(payload))', party)
        # A lone traveller goes the same way.
        self.assertIn('depart_party(list(H))', dm_body(travel, '/obj/structure/region_gate/proc/depart(mob/living/human/H)'))
        self.assertIn('#define REGION_TRAVEL_PARTY_MAX 1000000', travel)
        self.assertIn("MAX_BODY = 1 << 20", read('tools/transfer_storage/agent.py'))

    def test_sea_edge_rides_the_payload_and_is_checked(self):
        travel = read('code/modules/persistence/region_travel.dm')
        self.assertIn('"sea_edge", "voyage", "ship", "edge"', travel)
        self.assertIn('if(!sea_edge_payload_ok(P)) return null', travel)
        edge = read('code/modules/naval/ship_edge_crossing.dm')
        ok = dm_body(edge, '/proc/sea_edge_payload_ok(list/P)')
        self.assertIn('E.len == 2', ok)
        self.assertIn('islist(P["ship"])', ok)
        ship = read('code/modules/naval/ship_crossing.dm')
        arrival = dm_body(ship, '/proc/sea_crossing_arrival_turf(list/P, incoming)')
        self.assertIn('sea_crossing_arrival_anchorage(R, P, incoming)', arrival)
        search = dm_body(ship, '/proc/sea_crossing_arrival_anchorage(list/R, list/P, incoming, intact = FALSE)')
        self.assertIn('sea_edge_anchorage(offsets, P["sea_edge"], P["from"], hold, upper)', search)
        self.assertLess(search.index('sea_edge_anchorage'),
                        search.index('sea_crossing_anchorage(offsets, sides, hold, upper)'))

    def test_only_a_seaworthy_crewed_ship_sails_on_and_only_when_switched_on(self):
        edge = read('code/modules/naval/ship_edge_crossing.dm')
        refusal = dm_body(edge, '/obj/structure/hull_tiller/proc/sea_edge_refusal(mob/living/human/H, list/route, datum/agent_sea_crossing/agent_order = null, managed_helm = FALSE)')
        for line in ('sea_edge_seaworthy_refusal(agent_order, managed_helm)', 'crossing_refusal(H, route[1])', 'sea_crossing_load(src)', 'landfall_rest_refusal()'):
            self.assertIn(line, refusal)
        seaworthy = dm_body(edge, '/obj/structure/hull_tiller/proc/sea_edge_seaworthy_refusal(datum/agent_sea_crossing/agent_order = null, managed_helm = FALSE)')
        for line in ('craft.max_speed() < VESSEL_SPEED_SLOW', '!length(voyage_crew())', 'agent_order?.helm == src && agent_order.can_sail_unattended()'):
            self.assertIn(line, seaworthy)
        # Round the world in the same ocean: only the seaworthy checks, and no crossing.
        self.assertLess(refusal.index('route[1] == shard_group.region'), refusal.index('crossing_refusal(H, route[1])'))
        self.assertIn('wraps ? sea_edge_wrap(route) : cross(', dm_body(edge, '/obj/structure/hull_tiller/proc/sea_edge_continue(mob/living/human/H, datum/agent_sea_crossing/agent_order)'))
        # One sailor is crew enough: no two-player minimum for the open sea or a voyage.
        self.assertNotIn('MIN_CREW', edge)
        self.assertNotIn('MIN_CREW', read('code/modules/naval/ship_voyage.dm'))
        voyage = dm_body(read('code/modules/naval/ship_voyage.dm'), '/obj/structure/hull_tiller/proc/voyage_refusal(mob/living/human/H)')
        self.assertIn('if (!length(voyage_crew()))', voyage)
        self.assertIn('shard_group.edge_travel_oceans', dm_body(edge, '/proc/sea_edge_travel_on()'))
        group = read('code/modules/persistence/shard_group.dm')
        self.assertIn('var/edge_travel_oceans = FALSE', group)
        self.assertIn('edge_travel_oceans = settings["edge_travel_oceans"] == TRUE', group)
        host = read('scripts/shard-group/shard_group.py')
        self.assertIn("group.setdefault('edge_travel_oceans', False)", host)
        self.assertIn("'edge_travel_oceans': group['edge_travel_oceans'],", host)
        hull = read('code/modules/naval/built_hull.dm')
        self.assertIn('if (istype(edge_body) && edge_body.sea_edge_link())\n\t\toptions.Insert(2, "Sail over the horizon")', hull)
        self.assertIn('if (choice == "Sail over the horizon")\n\t\tsea_edge_continue(H)', hull)

    def test_islands_lead_into_their_ocean_box(self):
        edge = read('code/modules/naval/ship_edge_crossing.dm')
        link = dm_body(edge, '/proc/sea_edge_link_at(here, list/B)')
        self.assertIn('var/list/boxes = world_insets[here]', link)
        self.assertIn('var/ocean = sea_edge_inset_ocean(here)', link)
        anchor = dm_body(edge, '/proc/sea_edge_anchorage(list/offsets, list/E, from, list/hold = null, list/upper = null, frame_ship = FALSE)')
        self.assertIn('boxes[from]', anchor)
        self.assertIn('map.edge_crossing_z', anchor)
        self.assertIn('#include "code\\modules\\naval\\ship_edge_crossing.dm"', read('civ13.dme'))

    def test_shipped_arrival_levels_match_the_map_landmarks(self):
        table = load()
        self.assertEqual(set(LAND_MAPS), set(table['lands']))
        oceans = {name: (f'maps/nomads/nomads_ocean_{name}.dmm', 1) for name in table['oceans']}
        host = ast.parse(read('scripts/shard-group/shard_group.py'))
        presets = {
            target.id: ast.literal_eval(node.value)
            for node in host.body if isinstance(node, ast.Assign)
            for target in node.targets if isinstance(target, ast.Name)
            and target.id in ('EARTH_REGIONS', 'EARTH_MAINLAND_MAP')
        }
        shipped = {name: path for name, (path, _) in (LAND_MAPS | oceans).items()
                   if name not in ('gaia', 'desert', 'jungle')}
        self.assertEqual({region: path for region, _, _, path, _ in presets['EARTH_REGIONS']}, shipped)
        self.assertEqual(presets['EARTH_MAINLAND_MAP'], LAND_MAPS['gaia'][0])
        meta = {'/obj/map_metadata': read('code/modules/persistence/region_edge.dm')}
        for path in sorted((ROOT / 'code/game/objects/map_metadata/nomads').glob('*.dm')):
            for block in re.split(r'^(?=/obj/map_metadata\b)', path.read_text(encoding='utf-8'), flags=re.M):
                name = block.split('\n', 1)[0]
                if re.fullmatch(r'/obj/map_metadata/nomads(?:/\w+)*', name):
                    meta[name] = block
        for path, z in (*LAND_MAPS.values(), *LEGACY_MAPS.values(), *oceans.values()):
            with self.subTest(map=path):
                source = read(path)
                map_type = re.search(r'/obj/map_metadata/nomads(?:/\w+)+', source).group()
                self.assertIn(map_type, meta)
                settings = {}
                while map_type:
                    for setting, level in re.findall(r'\b(edge_crossing_z|new_player_start_z) = (\d+)', meta.get(map_type, '')):
                        settings.setdefault(setting, int(level))
                    map_type = map_type.rsplit('/', 1)[0]
                self.assertEqual(settings['edge_crossing_z'], z)
                if settings.get('new_player_start_z'):
                    self.assertEqual(settings['new_player_start_z'], z)
                levels = re.findall(r'^\(1,1,(\d+)\) = ', source, re.M)
                for level in map(int, levels):
                    rows = load_level(path, level)
                    self.assertEqual(any('JoinLateCiv' in cell for row in rows for cell in row), level == z)

    def test_retained_desert_jungle_link_has_two_dry_ends(self):
        directory = 'code/game/objects/map_metadata/nomads'
        legacy = {
            'desert': {'south': 'jungle'},
            'jungle': {'north': 'desert'},
        }
        for region, links in legacy.items():
            settings = read(f'{directory}/nomads_{region}.dm')
            pair_list = re.search(r'^\tedge_crossings = list\(([^\n]+)\)', settings, re.M).group(1)
            self.assertEqual(dict(re.findall(r'"(\w+)" = "(\w+)"', pair_list)), links)
            for side in links:
                row = edge_row(load_level(*LAND_MAPS[region]), side)
                turfs = [turf_type(cell) for cell in row]
                self.assertTrue(any(turf.startswith('/turf/floor/') and not turf.startswith((
                    '/turf/floor/beach/water', '/turf/floor/dirt/underground', '/turf/floor/lava')) for turf in turfs))


if __name__ == '__main__':
    unittest.main()
