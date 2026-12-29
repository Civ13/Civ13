"""Walking between lands over shared map edges (code/modules/persistence/region_edge.dm).

Every edge crossing a map names must be answered by the land beyond it on the
facing edge, and both stretches must have dry ground to walk onto.
Run: python3 -m unittest discover -s tests/edge_crossings
"""
import re
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / 'tools'))

from world_links import OPPOSITE, crossings, load  # noqa: E402
from world_links import build  # noqa: E402

# Region id (earth.json) = the map that region runs.
MAPS = {
    'northamerica': 'maps/nomads/nomads_americas_north.dmm',
    'southamerica': 'maps/nomads/nomads_americas_south.dmm',
    # The Earth-shaped lands (docs/earth-continents.md); Africa takes the place
    # of the older Desert and Jungle regions.
    'europe': 'maps/nomads/nomads_earth_europe.dmm',
    'mediterranean': 'maps/nomads/nomads_earth_mediterranean.dmm',
    'africa': 'maps/nomads/nomads_earth_africa.dmm',
    'asia': 'maps/nomads/nomads_earth_asia.dmm',
    'oceania': 'maps/nomads/nomads_earth_oceania.dmm',
    'greenland': 'maps/nomads/nomads_earth_greenland.dmm',
    'antarctica': 'maps/nomads/nomads_earth_antarctica.dmm',
    'gaia': 'maps/nomads/nomads_gaia.dmm',
}
# The land links walked over (only where the land carries on). No two land
# maps cover the same ground, so these follow the frames in tests/earth_maps.
EXPECTED = {
    ('northamerica', 'south', 'southamerica'), ('southamerica', 'north', 'northamerica'),
    ('europe', 'east', 'asia'), ('asia', 'west', 'europe'),
    ('asia', 'west', 'africa'), ('africa', 'east', 'asia'),
    ('europe', 'south', 'mediterranean'), ('mediterranean', 'north', 'europe'),
    ('mediterranean', 'south', 'africa'), ('africa', 'north', 'mediterranean'),
    ('mediterranean', 'east', 'asia'), ('asia', 'west', 'mediterranean'),
    ('asia', 'south', 'oceania'), ('oceania', 'north', 'asia'),
}
SURFACE_Z = {'gaia': 1}


def load_level(path, z):
    text = (ROOT / path).read_text(encoding='utf-8')
    keys = {}
    for m in re.finditer(r'^"(\w+)" = \((.*)\)$', text, re.M):
        keys[m.group(1)] = next((p for p in re.findall(r'(/[\w/]+)', m.group(2)) if p.startswith('/turf')), '')
    width = len(next(iter(keys)))
    m = re.search(r'^\(1,1,%d\) = \{"\n(.*?)\n"\}' % z, text, re.M | re.S)
    rows = [[keys[r[i:i + width]] for i in range(0, len(r), width)] for r in m.group(1).split('\n')]
    return rows[::-1]  # rows[y - 1][x - 1], y counted north


def dry(turf):
    return (turf.startswith('/turf/floor') and not turf.startswith('/turf/floor/dirt/underground')
            and 'lava' not in turf and not turf.startswith('/turf/floor/beach/water'))


def edge_row(rows, side):
    if side == 'south':
        return rows[0]
    if side == 'north':
        return rows[-1]
    return [r[0] if side == 'west' else r[-1] for r in rows]


def stretch_dry(rows, side, lo, hi):
    row = edge_row(rows, side)
    n = len(row)
    first = min(max(round(lo * n) + 1, 1), n)
    last = min(max(round(hi * n), first), n)
    return [a for a in range(first, last + 1) if dry(row[a - 1])]


class EdgeCrossingTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.table = load()
        cls.links = crossings(cls.table)
        cls.levels = {}

    def level(self, region):
        if region not in self.levels:
            self.levels[region] = load_level(MAPS[region], SURFACE_Z.get(region, 1))
        return self.levels[region]

    def test_dm_table_is_written_from_the_json(self):
        self.assertEqual(build.main(['--check']), 0)
        dm = (ROOT / 'code/modules/persistence/world_links.dm').read_text(encoding='utf-8')
        self.assertIn('#include "code\\modules\\persistence\\world_links.dm"', (ROOT / 'civ13.dme').read_text(encoding='utf-8'))
        self.assertIn('var/global/list/world_links = world_links_table()', dm)
        self.assertIn('var/global/list/continent_layout = continent_layout_table()', dm)
        lanes = (ROOT / 'code/modules/naval/sea_lanes.dm').read_text(encoding='utf-8')
        self.assertNotIn('var/global/list/continent_layout', lanes)

    def test_walk_links_are_the_land_links(self):
        found = set()
        for region, sides in self.links.items():
            for side, stretches in sides.items():
                for s in stretches:
                    if s[3] in ('walk', 'both'):
                        found.add((region, side, s[0]))
        self.assertEqual(found, EXPECTED)

    def test_every_walk_link_has_dry_ground_both_ends(self):
        for link in self.table['links']:
            if link['kind'] == 'sail':
                continue
            for region, side, lo, hi in (link['a'], link['b']):
                with self.subTest(region=region, side=side):
                    ground = stretch_dry(self.level(region), side, lo, hi)
                    self.assertGreaterEqual(len(ground), 10, f'{region} {side} stretch has little dry ground')

    def test_bering_strait_is_the_one_narrows_for_small_boats(self):
        small = crossings(self.table, 'small')
        self.assertEqual(set(small), {'asia', 'northamerica'})
        self.assertEqual([s[0] for s in small['asia']['east']], ['northamerica'])
        self.assertEqual([s[0] for s in small['northamerica']['west']], ['asia'])
        dm = (ROOT / 'code/modules/persistence/world_links.dm').read_text(encoding='utf-8')
        self.assertIn('/proc/world_small_boat_links()', dm)
        self.assertNotIn('var/global/list/world_small_boat_links', dm)
        # Open water at both ends, so a boat can lie against the edge and come out on it.
        for region, side in (('asia', 'east'), ('northamerica', 'west')):
            lo, hi = small[region][side][0][1:3]
            row = edge_row(self.level(region), side)
            first, last = round(lo * len(row)) + 1, round(hi * len(row))
            water = [t for t in row[first - 1:last] if t.startswith('/turf/floor/beach/water') and '/ice' not in t]
            with self.subTest(region=region):
                self.assertGreater(len(water), 50)

    def test_ends_face_each_other(self):
        for link in self.table['links']:
            self.assertEqual(link['b'][1], OPPOSITE[link['a'][1]])

    def test_coasts_face_open_sea(self):
        for region, land in self.table['lands'].items():
            if region not in MAPS:
                continue  # retired lands (desert, jungle) keep their chart place only
            rows = self.level(region)
            for coast in land['coasts']:
                side = {'N': 'north', 'S': 'south', 'E': 'east', 'W': 'west'}[coast]
                row = edge_row(rows, side)
                sea = sum(('saltwater' in t or 'ice/salty' in t or 'beach/water' in t) for t in row) / len(row)
                with self.subTest(region=region, coast=coast):
                    self.assertGreater(sea, 0.5)

    def test_metadata_no_longer_names_links(self):
        for f in ('nomads_earth.dm', 'nomads_americas.dm'):
            text = (ROOT / 'code/game/objects/map_metadata/nomads' / f).read_text(encoding='utf-8')
            self.assertNotIn('edge_crossings =', text)
            self.assertNotIn('sea_coasts =', text)
        edge = (ROOT / 'code/modules/persistence/region_edge.dm').read_text(encoding='utf-8')
        self.assertIn('var/list/links = world_links[shard_group.region]', edge)
        self.assertNotIn('map.edge_crossings[', edge)

    def test_source_walks_the_surface_level(self):
        edge = (ROOT / 'code/modules/persistence/region_edge.dm').read_text(encoding='utf-8')
        wagon = (ROOT / 'code/modules/persistence/region_edge_carriage.dm').read_text(encoding='utf-8')
        self.assertIn('/obj/map_metadata/var/edge_crossing_z = 1', edge)
        self.assertIn('T.z != map.edge_crossing_z', edge)
        self.assertIn('z != map.edge_crossing_z', wagon)
        self.assertNotIn('T.z != 1', edge)
        # The crossing carries the land it led to, so a walker turned back
        # comes out on the stretch they left from.
        self.assertIn('gate.crossing = list(side, region_edge_fraction(side, id, T), id)', edge)
        self.assertIn('gate.crossing = list(side, region_edge_fraction(side, id, T), id)', wagon)
        self.assertIn('E.len == 3', edge)
        self.assertIn('var/id = incoming ? P["from"] : E[3]', edge)


class HandcartReplayTests(unittest.TestCase):
    def test_captured_id_survives_character_travel_and_is_used_for_replay(self):
        edge = (ROOT / 'code/modules/persistence/region_edge.dm').read_text(encoding='utf-8')
        travel = (ROOT / 'code/modules/persistence/region_travel.dm').read_text(encoding='utf-8')
        self.assertIn('.["cart_id"] = cart.ensure_region_cart_id()', edge)
        extra = travel.split('for(var/key in extra)', 1)[1].split('P[key] = extra[key]', 1)[0]
        self.assertIn('"cart_id"', extra)
        self.assertIn('region_edge_cart_replayed(H, P["cart"], P["cart_id"], P["cart_cargo_ids"])', edge)
        replay = edge.split('/proc/region_edge_cart_replayed(', 1)[1].split('/proc/', 1)[0]
        self.assertIn('C.region_cart_id != id', replay)
        self.assertNotIn('range(', replay)


class BicycleReplayTests(unittest.TestCase):
    def setUp(self):
        self.edge = (ROOT / 'code/modules/persistence/region_edge.dm').read_text(encoding='utf-8')
        self.travel = (ROOT / 'code/modules/persistence/region_travel.dm').read_text(encoding='utf-8')
        self.bike = (ROOT / 'code/game/objects/structures/bicycle.dm').read_text(encoding='utf-8')

    def test_identity_is_saved_and_survives_arrival(self):
        self.assertIn('var/region_crossing_id = null', self.bike)
        self.assertIn('bicycle/on_runtime_spawn()\n\t..()\n\tensure_region_crossing_id()', self.bike)
        restore = self.bike.split('bicycle/persistence_restore_finished()\n')[1].split('\n/obj/')[0]
        self.assertIn('ensure_region_crossing_id()', restore)
        exclusions = self.bike.split('bicycle/persistence_runtime_var(key)\n')[1].split('\n/obj/')[0]
        self.assertNotIn('region_crossing_id', exclusions)
        self.assertIn('.["bike_id"] = bike.ensure_region_crossing_id()', self.edge)
        self.assertIn('"port", "bike_id"', self.travel)
        self.assertIn('region_edge_bike_build(P["bike"], get_turf(H), P["bike_id"])', self.edge)
        self.assertIn('B.region_crossing_id = id', self.edge)
        self.assertIn('region_edge_bikes |= src', self.bike)
        self.assertIn('region_edge_bikes -= src', self.bike)

    def test_legacy_arrivals_remain_valid_but_naked_id_is_rejected(self):
        self.assertIn('R.len != 3', self.edge)
        self.assertIn('region_edge_bike_build(list/R, turf/T, id = null)', self.edge)
        self.assertIn('isnull(P["wagon"]) && isnull(P["bike_id"])', self.edge)
        self.assertIn('if (!isnull(P["bike_id"]) && (isnull(P["bike"]) || !region_edge_bike_id_valid(P["bike_id"])))', self.edge)

    def test_checkpoint_before_rider_can_replay_only_the_identified_bike(self):
        departure = self.travel.split('/proc/region_travel_replay_departure(')[1].split('\n/proc/')[0]
        self.assertIn('if(H.persistence_owner_ckey != P["owner"] || QDELETED(H)) continue\n\t\t\treplayed_body = TRUE', departure)
        self.assertIn('\n\t\tif(!replayed_body && islist(P["bike"]))\n\t\t\tregion_edge_bike_replayed(null, P["bike"], P["bike_id"])', departure)
        replay = self.edge.split('/proc/region_edge_bike_replayed(')[1].split('#undef')[0]
        self.assertLess(replay.index('if (!H && (match.buckled_mob || length(match.ontop)))\n\t\treturn'), replay.index('qdel(match)'))

    def test_replay_never_deletes_a_subtype_only_or_first_id_match(self):
        self.assertIn('region_edge_bike_replayed(H, P["bike"], P["bike_id"])', self.edge)
        dispatch = self.edge.split('/proc/region_edge_replayed(')[1].split('/proc/region_edge_bike_replayed(')[0]
        self.assertNotIn('for (var/obj/structure/vehicle/bicycle', dispatch)
        replay = self.edge.split('/proc/region_edge_bike_replayed(')[1].split('#undef')[0]
        self.assertIn('if (!region_edge_bike_id_valid(id))', replay)
        self.assertIn('B in region_edge_bikes)', replay)
        self.assertIn('if (QDELETED(B) || B.region_crossing_id != id)\n\t\t\tcontinue', replay)
        self.assertRegex(replay, r'if \(match\)\n\t{3}log_game[^\n]*duplicate bicycle ID[^\n]*\n\t{3}return')
        self.assertIn('!match || match.type != text2path(R[1])', replay)
        self.assertIn('(match.driver && match.driver != H)', replay)
        self.assertEqual(replay.count('qdel('), 1)
        self.assertIn('\n\tqdel(match)', replay)


class SeaEdgeTests(unittest.TestCase):
    """Ships at the sea's edge: the helm, the hint and what counts as cargo."""

    def test_leftover_animation_is_not_cargo(self):
        crossing = (ROOT / 'code/modules/naval/ship_crossing.dm').read_text(encoding='utf-8')
        # Packing reads each deck and hold tile through sea_crossing_pack_tile().
        pack = crossing.split('/proc/sea_crossing_pack(')[1].split('\n/proc/')[0]
        self.assertIn('sea_crossing_pack_tile(', pack)
        tile = crossing.split('/proc/sea_crossing_pack_tile(')[1].split('\n/proc/')[0]
        self.assertIn('region_travel_ignorable(M)', tile)
        self.assertIn('!M.craft_cargo()', tile)
        generic = (ROOT / 'code/modules/persistence/region_travel_generic.dm').read_text(encoding='utf-8')
        ignorable = generic.split('/proc/region_travel_ignorable(')[1].split('\n/proc/')[0]
        for kind in ('/atom/movable/overlay', '/obj/chat_text', '/obj/effect', '/mob/observer'):
            self.assertIn('istype(M, %s)' % kind, ignorable)
        bubble = (ROOT / 'code/game/mob/living/chat_overlay.dm').read_text(encoding='utf-8')
        # Speech is images on the listener's client; the object is only a type and never lands anywhere.
        self.assertIn('loc = null\n\treturn FALSE', bubble.split('/obj/chat_text/forceMove(')[1].split('\n/')[0])
        self.assertNotIn('new /obj/chat_text', bubble)
        living = (ROOT / 'code/game/mob/living/living.dm').read_text(encoding='utf-8')
        self.assertNotIn('CT.forceMove(', living)
        # Ghosts and admin observers are not cargo either.
        self.assertLess(tile.index('region_travel_ignorable(M)'), tile.index('if (ismob(M))'))

    def test_refused_things_are_marked_on_deck(self):
        crossing = (ROOT / 'code/modules/naval/ship_crossing.dm').read_text(encoding='utf-8')
        pack = crossing.split('/proc/sea_crossing_pack(')[1].split('\n/proc/')[0]
        tile = crossing.split('/proc/sea_crossing_pack_tile(')[1].split('\n/proc/')[0]
        self.assertEqual(tile.count('refused |= '), tile.count('blocking |= '))
        self.assertLess(pack.index('sea_crossing_mark(S["blocking"])'), pack.index('return "Put these ashore first'))
        mark = crossing.split('/proc/sea_crossing_mark(')[1].split('\n/proc/')[0]
        self.assertIn('new(T)', mark)
        self.assertIn('QDEL_IN(P, 100)', mark)

    def test_big_maps_cross_and_bad_records_never_strip(self):
        crossing = (ROOT / 'code/modules/naval/ship_crossing.dm').read_text(encoding='utf-8')
        ok = crossing.split('/proc/sea_crossing_record_fault(')[1].split('\n/proc/')[0]
        self.assertNotIn('v > 1000', ok)
        self.assertIn('v > 4096', ok)
        prepare = crossing.split('/sea_crossing/departure_prepare_party(')[1].split('\n/')[0]
        self.assertLess(prepare.index('sea_crossing_pack_fault(record)'), prepare.index('lead["ship"] = record'))

    def test_ship_and_crew_stay_in_place_until_the_whole_party_is_escrowed(self):
        crossing = (ROOT / 'code/modules/naval/ship_crossing.dm').read_text(encoding='utf-8')
        travel = (ROOT / 'code/modules/persistence/region_travel.dm').read_text(encoding='utf-8')
        cross = crossing.split('/obj/structure/hull_tiller/proc/cross_away(')[1].split('\n/')[0]
        self.assertIn('gate.depart_party(crew)', cross)
        for mutation in ('sea_crossing_strip(', 'sea_crossing_build(', 'forceMove(', 'unbuckle_mob('):
            self.assertNotIn(mutation, cross)
        for hook in ('departure_whole_party', 'departure_in_place'):
            self.assertIn(f'/sea_crossing/{hook}()\n\treturn TRUE', crossing)
        finish = crossing.split('/sea_crossing/departure_party_finished()')[1].split('\n/')[0]
        self.assertIn('sea_crossing_strip(helm, TRUE)', finish)
        self.assertIn('qdel(helm)', finish)
        party = travel.split('/proc/depart_party(')[1].split('\n/')[0]
        self.assertLess(party.index('if(!result)'), party.index('departure_party_finished()'))
        self.assertIn('departure_whole_party() && payloads.len != members.len', party)

    def test_spare_oar_points_to_the_helm(self):
        hull = (ROOT / 'code/modules/naval/built_hull.dm').read_text(encoding='utf-8')
        hand = hull.split('/obj/structure/hull_tiller/attack_hand(')[1].split('\n/obj/')[0]
        self.assertLess(hand.index('craft_at(get_turf(src))'), hand.index('commission_menu(H)'))
        self.assertIn('does not steer the [aboard.name]', hand)

    def test_edge_of_the_world_names_the_voyage(self):
        under_way = (ROOT / 'code/modules/craft/under_way.dm').read_text(encoding='utf-8')
        self.assertIn('last_refusal == "the edge of the world" && istype(body, /datum/craft_body/built)', under_way)
        self.assertIn('plot a course at the chart station', under_way)


class AircraftEscrowTests(unittest.TestCase):
    def test_aircraft_leaves_together_via_fast_journaled_escrow(self):
        crossing = (ROOT / 'code/modules/1713/machinery/modular_vehicles/aircraft/aircraft_crossing.dm').read_text(encoding='utf-8')
        for hook, value in (('departure_whole_party', 'TRUE'), ('departure_in_place', 'TRUE'), ('departure_fast_escrow', 'TRUE')):
            self.assertIn(f'/air_crossing/{hook}()\n\treturn {value}', crossing)
        crew = crossing.split('/proc/air_cross_crew(')[1].split('\n/proc/')[0]
        self.assertIn('gate.depart_party(crew)', crew)
        self.assertNotIn('gate.depart(', crew)
        self.assertNotIn('forceMove(', crew)
        self.assertNotIn('remove_reagent(', crossing)
        finish = crossing.split('/air_crossing/departure_party_finished()')[1].split('\n/proc/')[0]
        self.assertIn('qdel(airframe)', finish)


if __name__ == '__main__':
    unittest.main()
