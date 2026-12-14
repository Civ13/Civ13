"""Gaia's retired cave level cut from its map file (docs/retired-level-cut.md)."""
import re
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]


def read(path):
    return (ROOT / path).read_text(encoding='utf-8')


def body(source, signature):
    start = source.index(signature)
    end = source.find('\n/', start + len(signature))
    return source[start:end if end != -1 else len(source)]


CUT = 'code/modules/multiz/retired_level_cut.dm'


class RetiredLevelCutTests(unittest.TestCase):
    def test_gaia_map_file_holds_the_surface_alone(self):
        sys.path.insert(0, str(ROOT / 'tools'))
        from mapmerge2.dmm import DMM
        m = DMM.from_file(str(ROOT / 'maps/nomads/nomads_gaia.dmm'))
        self.assertEqual((m.size.x, m.size.y, m.size.z), (500, 350, 1))
        # The map object stands on the surface's south west corner, on grass.
        corner = m.dictionary[m.grid[(1, 1, 1)]]
        self.assertIn('/obj/map_metadata/nomads/gaia', corner)
        self.assertFalse(any(p.startswith('/turf/sky/building/unformed') for key in set(m.grid.values())
                             for p in m.dictionary[key]))

    def test_gaia_settings_name_z_1_as_the_surface(self):
        gaia = read('code/game/objects/map_metadata/nomads/nomads_gaia.dm')
        for line in ('\tcut_retired_levels = 1\n', '\tnew_player_start_z = 1\n', '\tedge_crossing_z = 1\n',
                     '\tseason_dry_min_z = 1\n'):
            self.assertIn(line, gaia)
        self.assertNotIn('retired_cave_z', gaia)
        for path in ('maps/heights/nomads_gaia.txt', 'maps/heights/nomads_gaia.flood.txt',
                     'maps/heights/nomads_gaia.flow.txt', 'maps/provinces/nomads_gaia.txt'):
            self.assertEqual(read(path).split('\n')[2], 'z 1', path)
        # The other maps with a retired cave keep it, and the old dry season rule.
        meta = read('code/game/objects/map_metadata/_map_metadata.dm')
        self.assertIn('/obj/map_metadata/var/season_dry_min_z = 2\n', meta)
        self.assertIn('(upper_only && T.z < season_dry_min_z)', meta)
        self.assertEqual(meta.count('.z >= season_dry_min_z)'), 3)
        self.assertNotIn('season_dry_min_z = 1', read('code/game/objects/map_metadata/nomads/nomads_desert.dm'))

    def test_mars_and_the_moon_hold_the_surface_alone(self):
        sys.path.insert(0, str(ROOT / 'tools'))
        from mapmerge2.dmm import DMM
        for name, metadata in (('barren', '/obj/map_metadata/nomads/barren'), ('moon', '/obj/map_metadata/nomads/barren/moon')):
            m = DMM.from_file(str(ROOT / ('maps/space/%s.dmm' % name)))
            self.assertEqual(m.size.z, 1, name)
            corner = m.dictionary[m.grid[(1, 1, 1)]]
            self.assertTrue(any(p.startswith(metadata + '{') or p == metadata for p in corner), name)
            self.assertFalse(any(p.startswith('/turf/sky/building/unformed') for key in set(m.grid.values())
                                 for p in m.dictionary[key]), name)
        barren = read('code/modules/space/barren_world.dm')
        for line in ('\tcut_retired_levels = 1\n', '\tedge_crossing_z = 1\n', '\tseason_dry_min_z = 1\n'):
            self.assertIn(line, barren)
        self.assertNotIn('retired_cave_z', barren)
        self.assertNotIn('retired_cave_z', read('code/modules/space/moon_world.dm'))

    def test_the_rail_yard_holds_the_yard_alone(self):
        sys.path.insert(0, str(ROOT))
        from tools.rail_yard import yard
        cells, width, height = yard.layout(96, 4)
        self.assertEqual({z for (_, _, z) in cells}, {1})
        self.assertIn('cut_retired_levels = 1', cells[(1, 1, 1)])
        self.assertIn('season_dry_min_z = 1', cells[(1, 1, 1)])
        self.assertFalse(any('/turf/wall/indestructable,' in c and '/area/caribbean/void' in c for c in cells.values()))

    def test_every_region_map_is_its_surface_alone(self):
        # The persistent world's region maps (docs/expedition-slots.md for the
        # free slot): one compiled level, and every region dries its z 1 surface.
        sys.path.insert(0, str(ROOT / 'tools'))
        from mapmerge2.dmm import DMM
        maps = ['nomads/nomads_gaia', 'nomads/nomads_americas_north', 'nomads/nomads_americas_south',
                'space/barren', 'space/moon', 'space/orbit', 'special/tutorial', 'special/gateway',
                'expedition/slot'] + ['nomads/nomads_earth_' + n for n in (
                    'europe', 'africa', 'asia', 'oceania', 'greenland', 'antarctica', 'mediterranean')] + [
                'nomads/nomads_ocean_' + n for n in ('atlantic', 'pacific', 'indian', 'arctic', 'southern')]
        for name in maps:
            self.assertEqual(DMM.from_file(str(ROOT / ('maps/%s.dmm' % name))).size.z, 1, name)
        for path, count in (('code/game/objects/map_metadata/nomads/nomads_earth.dm', 7),
                            ('code/game/objects/map_metadata/nomads/nomads_americas.dm', 2),
                            ('code/game/objects/map_metadata/nomads/nomads_ocean.dm', 1),
                            ('code/game/objects/map_metadata/nomads/nomads_gaia.dm', 1),
                            ('code/modules/persistence/expedition_land.dm', 1),
                            ('code/modules/space/barren_world.dm', 1),
                            ('code/modules/space/orbit_world.dm', 1),
                            ('code/modules/1713/tutorial_region.dm', 1),
                            ('code/modules/persistence/region_gateway.dm', 1)):
            self.assertEqual(read(path).count('\tseason_dry_min_z = 1\n'), count, path)

    def test_an_old_save_boots_only_for_the_cut(self):
        functions = read('code/modules/persistence/functions.dm')
        target = body(functions, '/map_storage/proc/saved_dimension_target()')
        self.assertLess(target.index('retired_level_cut_dimension_check(R)'), target.index('if(z == world.maxz) return z'))
        check = body(read(CUT), '/proc/retired_level_cut_dimension_check(list/R)')
        self.assertIn('R["levels_cut"] == map.cut_retired_levels', check)
        self.assertIn('if (!retired_level_cut_requested())\n\t\tthrow EXCEPTION', check)
        # A save made on the cut map says so, and the round check counts the field.
        self.assertIn('if(map && map.cut_retired_levels) round_state["levels_cut"] = map.cut_retired_levels',
                      read('code/modules/persistence/saving.dm'))
        self.assertIn('(version == 2 ? 12 : 11) + has_levels_cut + has_elevation', functions)
        self.assertIn('state["levels_cut"] != (map ? map.cut_retired_levels : 0)', functions)

    def test_the_cut_checks_moves_saves_and_reports(self):
        source = read(CUT)
        levels = body(source, '/proc/retired_level_cut_levels()')
        for needle in ('if (!retired_level_cut_pending)', 'underground_levels().len', 'storey_level_drop_check_idle()',
                       'retired_level_cut_leftovers(1)', 'retired_level_cut_records(plan, surface, report)',
                       'storey_level_drop_apply(levels, surface, report)'):
            self.assertIn(needle, levels)
        self.assertLess(levels.index('retired_level_cut_leftovers(1)'), levels.index('storey_level_drop_apply'))
        run = body(source, '/proc/retired_level_cut_run(dry = FALSE)')
        self.assertLess(run.index('if (!dry)'), run.index('ticker.savemap()'))
        self.assertIn('storey_level_drop_stale_files()', run)
        self.assertIn('"retired_level_cut.json"', run)
        self.assertIn('del(world)', run)
        self.assertIn('#include "code\\modules\\multiz\\retired_level_cut.dm"', read('civ13.dme'))

    def test_map_made_zones_take_the_cut_files_names(self):
        # Saved "map:" zone names count cells from the file's bottom level; after the cut they must match the
        # names the cut file gives its areas, or every boot retires the map's areas (a live cut failed on this).
        source = read(CUT)
        levels = body(source, '/proc/retired_level_cut_levels()')
        self.assertLess(levels.index('storey_level_drop_apply(levels, surface, report)'),
                        levels.index('retired_level_cut_zone_ids(cut, report)'))
        ids = body(source, '/proc/retired_level_cut_zone_ids(levels_cut, list/report)')
        for needle in ('world.maxx * world.maxy * levels_cut', 'findtext(id, "map:") != 1', 'anchor <= shift',
                       'anchor - shift', 'which another zone keeps', 'report["zone_ids_moved"]'):
            self.assertIn(needle, ids)
        # Same anchor rule as the boot (zone_topology.dm): z counts from 1, cells row by row.
        self.assertIn('((T.z - 1) * world.maxy + T.y - 1) * world.maxx + T.x', read('code/modules/persistence/zone_topology.dm'))

    def test_roofs_never_put_a_cell_in_a_retired_area(self):
        # new type(T) joins the first area of that type, even one a restore retired; the save then refuses it.
        areas = read('code/game/area/areas.dm')
        take = body(areas, '/proc/area_take_turf(area_type, turf/T)')
        for needle in ('area_list | P.zone_restore.pending', 'for (var/area/A in candidates)', '!QDELETED(A) && !A.gcDestroyed', 'A.contents += T',
                       'new area_type()', 'fresh.contents += T'):
            self.assertIn(needle, take)
        roofs = read('code/game/objects/roof_stuff.dm')
        self.assertNotRegex(roofs, r'new ?/area|new current_area_type')
        self.assertIn('area_take_turf(current_area_type, get_turf(src))', roofs)
        self.assertEqual(roofs.count('area_take_turf(/area/caribbean/roofed/'), 8)

    def test_spots_keep_their_kind_and_land(self):
        parse = body(read(CUT), '/proc/retired_level_cut_parse(text)')
        # "f:gaia:3,4,2" (faith tiles) names its land after the kind tag.
        self.assertIn('land = pre.len ? pre[pre.len] : null', parse)
        self.assertIn('if (length(land) <= 1)', parse)

    def test_records_outside_the_save_follow_once(self):
        source = read(CUT)
        travel = read('code/modules/persistence/region_travel.dm')
        self.assertIn('P["levels_cut"] = levels_cut', travel)
        self.assertLess(travel.index('H.region_travel_restore_divine(P["divine"])'),
                        travel.index('H.levels_cut_arrive(P["levels_cut"])'))
        arrive = body(source, '/mob/living/human/proc/levels_cut_arrive(list/lands)')
        self.assertIn('if (!here || (here in levels_cut_lands))', arrive)
        for field in ('field_finds', 'remembered_places', 'arcane_altar_spots', 'faith_points["tiles"]'):
            self.assertIn(field, arrive)
        shared = body(source, '/proc/retired_level_cut_shared_files()')
        self.assertIn('retired_level_cut_requested()', shared)
        self.assertIn('validate_save', shared)
        self.assertIn('if (islist(note[land]))', shared)
        self.assertLess(shared.index('pantheon_save()'), shared.index('account_whole_file_save(retired_level_cut_note_path()'))

    def test_the_host_runs_it_like_the_other_one_off_migrations(self):
        migration = read('scripts/shard-group/underground_migration.py')
        self.assertIn("'cut_retired_level': {'param': 'cut_retired_level=1', 'report': 'retired_level_cut.json'", migration)
        self.assertIn("kind='cut_retired_level', dry=args.dry", read('scripts/shard-group/shard_group.py'))
        bat = (ROOT / 'scripts/windows/host/cut-retired-level.bat').read_bytes()
        self.assertIn(b'cut-retired-level --region "%~1" --dry\r\n', bat)


if __name__ == '__main__':
    unittest.main()
