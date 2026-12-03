"""Buried Ruins (docs/treasure-maps/README.md): the ruin map generator and the
game's ruin maps, stair and ruin world, checked offline.

- tools/procedural_maps/ruin.py: every tier builds, from the seed alone, a
  bounded map whose rooms and caches are all reachable with the side doors
  shut, with only the game's own types in it.
- code/modules/persistence/ruin_world.dm: the loot tables are exactly the
  reviewed epoch tables (docs/treasure-maps/loot-tables.json) and the caps and
  deadlines the reviewed tier profiles (tier-profiles.json).
- ruin_maps.dm and the mine code it rides: the map, the dig, the stair and the
  group switch.
"""
import json
from pathlib import Path
import re
import sys
import unittest

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT))
from tools.procedural_maps import ruin  # noqa: E402

DOCS = ROOT / 'docs' / 'treasure-maps'
CODE = ROOT / 'code' / 'modules' / 'persistence'


def record(flavor='ruin_expedition', number=1, seed='0123456789abcdef'):
    return {'id': 'mine-%d' % number, 'seed': seed, 'flavor': flavor, 'side': ruin.TIERS[flavor]['side'], 'generation': 1}


def proc(text, header):
    start = text.index(header)
    following = re.search(r'\n(?=/|#undef)', text[start + 1:])
    return text[start:start + 1 + following.start()] if following else text[start:]


def dm_paths():
    """Every type path the game defines, roughly: lines that start with a path."""
    paths = set()
    for path in (ROOT / 'code').rglob('*.dm'):
        for line in path.read_text(encoding='utf-8', errors='replace').splitlines():
            found = re.match(r'^/?((?:obj|turf|mob|area)/[A-Za-z0-9_/]+)\s*$', line) \
                or re.match(r'^/?((?:obj|turf|mob|area)/[A-Za-z0-9_/]+)/(?:proc/)?\w+\(', line)
            if found:
                paths.add('/' + found.group(1))
    return paths


class GeneratorTests(unittest.TestCase):

    def test_every_tier_builds_a_valid_ruin_for_many_seeds(self):
        for flavor, tier in ruin.TIERS.items():
            steps = []
            for number in range(1, 61):
                layout, floors, objects, doors, checks = ruin.ruin_tiles(record(flavor, number, '%016x' % (number * 104729)))
                low, high = tier['rooms']
                self.assertTrue(low <= checks['rooms'] <= high, (flavor, number, checks))
                self.assertIn('vault', checks['caches'])
                self.assertIn('supply', checks['caches'])
                self.assertEqual(tier['premium'], 'premium' in checks['caches'], (flavor, number))
                for x, y in floors:
                    self.assertTrue(2 < x < tier['side'] - 1 and 2 < y < tier['side'] - 1)
                steps.append(checks['steps_to_vault'])
            self.assertGreater(min(steps), 15, flavor)
        self.assertLess(max(ruin.TIERS[f]['side'] ** 2 for f in ruin.TIERS), 4500, 'the reviewed one-plane cap')

    def test_the_same_seed_builds_the_same_ruin_and_another_seed_another(self):
        one, _ = ruin.ruin_dmm(record())
        self.assertEqual(one, ruin.ruin_dmm(record())[0])
        self.assertNotEqual(one, ruin.ruin_dmm(record(seed='fedcba9876543210'))[0])
        self.assertNotEqual(one, ruin.ruin_dmm(record('ruin_deep'))[0])

    def test_a_record_of_the_wrong_size_or_flavor_is_refused(self):
        with self.assertRaisesRegex(ValueError, 'RUIN_SIDE'):
            ruin.ruin_dmm(dict(record(), side=64))
        with self.assertRaisesRegex(ValueError, 'RUIN_FLAVOR'):
            ruin.ruin_dmm(dict(record(), flavor='pit'))

    def test_the_map_holds_one_way_up_the_metadata_and_only_real_types(self):
        text, checks = ruin.ruin_dmm(record('ruin_deep', 7))
        keys = dict(re.findall(r'^"(\w+)" = \((.*)\)$', text, re.M))
        grid = text.split('(1,1,1) = {"\n', 1)[1].split('\n"}', 1)[0].splitlines()
        self.assertEqual(66, len(grid))
        self.assertTrue(all(len(row) == 66 * 2 for row in grid))
        cells = [row[i:i + 2] for row in grid for i in range(0, len(row), 2)]
        used = [keys[c] for c in cells]
        self.assertEqual(1, sum('mine_way_up' in u for u in used))
        self.assertEqual(1, sum(ruin.METADATA in u for u in used))
        self.assertIn(ruin.METADATA, keys[grid[-1][:2]], 'the metadata sits on the bottom-left tile')
        self.assertEqual(1, sum(ruin.CACHES['vault'] in u for u in used))
        self.assertEqual(checks['guardians'], sum(u.count(ruin.GUARDIAN) for u in used))
        known = dm_paths() | {'/obj/map_metadata/nomads/mine/ruin'}
        for contents in keys.values():
            for path in contents.split(','):
                bare = path.split('{', 1)[0].strip()
                self.assertTrue(bare in known, bare)
                if path.endswith('/area/caribbean/void/caves/ruins'):
                    break

    def test_rooms_have_purposes_and_their_dressing_never_closes_the_way(self):
        self.assertEqual(2, ruin.GENERATOR)
        for flavor in ruin.TIERS:
            for number in range(1, 41):
                layout, floors, objects, doors, checks = ruin.ruin_tiles(record(flavor, number, '%016x' % (number * 7919)))
                rooms = layout['rooms']
                self.assertEqual('landing', rooms[layout['arrival']]['theme'])
                self.assertEqual('vault', rooms[layout['vault']]['theme'])
                self.assertTrue(all(r['theme'] in ruin.THEMES for r in rooms.values()))
                self.assertGreaterEqual(len({r['theme'] for r in rooms.values()}), 4, (flavor, number))
                solid = {t for t, paths in objects.items() if any(ruin._bare(p) in ruin.SOLID for p in paths)}
                # Every tile of floor that can be stood on is reached with the side doors shut.
                ax, ay = rooms[layout['arrival']]['centre']
                shut = ruin._reach((ax, ay - 1), floors, objects, doors, False)
                self.assertEqual(set(floors) - solid - doors, set(shut), (flavor, number))
                # The wide passages keep their three lanes, and every room its eight tiles round the middle.
                for tiles in (layout['passage_tiles'][pair] for pair in layout['passages']):
                    self.assertFalse(solid & set(tiles), (flavor, number))
                for room in rooms.values():
                    x, y = room['centre']
                    ring = {(x + dx, y + dy) for dx in (-1, 0, 1) for dy in (-1, 0, 1)} - {(x, y)}
                    self.assertFalse(solid & ring, (flavor, number, room['theme']))
                    self.assertLessEqual(max(room['hw'], room['hh']), ruin.REACH)
                # Rock from a cave-in is never floor, a sconce always hangs on a wall, guardians stand on floor.
                self.assertFalse(layout['rock'] & set(floors))
                for (x, y), paths in objects.items():
                    self.assertIn((x, y), floors)
                    for path in paths:
                        if path.startswith(ruin.SCONCE):
                            way = {1: (0, 1), 2: (0, -1), 4: (1, 0), 8: (-1, 0)}[int(re.search(r'dir = (\d)', path).group(1))]
                            self.assertNotIn((x + way[0], y + way[1]), floors, (flavor, number))
                    if ruin.GUARDIAN in paths or ruin.SNAKE in paths:
                        self.assertNotIn((x, y), solid)
                self.assertEqual(checks['guardians'], sum(paths.count(ruin.GUARDIAN) for paths in objects.values()))
                self.assertEqual(checks['snakes'], sum(paths.count(ruin.SNAKE) for paths in objects.values()))

    def test_every_purpose_is_built_and_every_fixture_is_a_real_type(self):
        seen, used = set(), set()
        for flavor in ruin.TIERS:
            for number in range(1, 41):
                layout, floors, objects, doors, checks = ruin.ruin_tiles(record(flavor, number, '%016x' % (number * 7919)))
                seen |= {r['theme'] for r in layout['rooms'].values()}
                used |= {ruin._bare(p) for paths in objects.values() for p in paths} | set(floors.values())
        self.assertEqual(set(ruin.THEMES), seen)
        known = dm_paths()
        self.assertFalse(sorted(used - known))
        self.assertFalse(sorted((ruin.SOLID | {ruin.ROCK, ruin.WALL, ruin.BEDROCK}) - known - {ruin.WAY_UP}))

    def test_build_writes_the_map_and_its_summary(self):
        import tempfile
        with tempfile.TemporaryDirectory() as folder:
            out = Path(folder) / 'mine-3'
            path = ruin.build_ruin(record('ruin_survey', 3), out)
            summary = json.loads((out / 'ruin.json').read_text())
            self.assertEqual(('mine-3', 'ruin_survey', ruin.GENERATOR), (summary['ruin'], summary['flavor'], summary['generator']))
            self.assertTrue(path.read_text().startswith('// mine-3, a buried ruin'))
            with self.assertRaises(FileExistsError):
                ruin.build_ruin(record('ruin_survey', 3), out)


class LootTests(unittest.TestCase):
    """The game's tables are the reviewed ones."""

    @classmethod
    def setUpClass(cls):
        cls.world = (CODE / 'ruin_world.dm').read_text()
        cls.tables = json.loads((DOCS / 'loot-tables.json').read_text())
        cls.tiers = {t['id']: t for t in json.loads((DOCS / 'tier-profiles.json').read_text())['tiers']}

    def test_every_epoch_table_matches_the_review(self):
        body = proc(self.world, '/proc/ruin_loot_table(epoch)')
        starts = [(int(m.group(1)), m.end()) for m in re.finditer(r'\n\t\tif\((\d)\) return list\(', body)]
        starts.append((9, body.index('\n\treturn list(')))
        found = {}
        for (epoch, start), (_, stop) in zip(starts, starts[1:] + [(None, len(body))]):
            found[epoch] = body[start:stop]
        items = self.tables['items']
        for table in self.tables['epoch_tables']:
            text = found[table['ordinal']]
            for slot, lots in table['lots'].items():
                line = re.search(r'"%s" = list\((.*)\)' % slot, text).group(1)
                got = re.findall(r'list\((/[\w/]+), (\d+), (\d+)\)', line)
                want = [(items[lot['item']]['type'], str(lot['quantity']), str(lot['weight'])) for lot in lots]
                self.assertEqual(want, got, (table['ordinal'], slot))

    def test_caps_and_deadlines_match_the_tier_profiles(self):
        caps = proc(self.world, '/proc/ruin_slot_cap(')
        self.assertIn('if("supply") return tier >= 3 ? 4 : (tier == 2 ? 3 : 2)', caps)
        self.assertIn('if("cache") return tier >= 2 ? 2 : 1', caps)
        self.assertIn('if("premium") return tier >= 3 ? 2 : 0', caps)
        self.assertEqual((2, 3, 4), tuple(self.tiers[t]['supply_units_cap'] for t in ('survey', 'expedition', 'deep-reliquary')))
        self.assertEqual((1, 2, 2), tuple(self.tiers[t]['ordinary_cache_units_cap'] for t in ('survey', 'expedition', 'deep-reliquary')))
        self.assertEqual((0, 0, 2), tuple(self.tiers[t]['premium_cache_units_cap'] for t in ('survey', 'expedition', 'deep-reliquary')))
        minutes = proc(self.world, '/proc/ruin_tier_minutes(')
        for tier, flavor in (('survey', 1), ('expedition', 2), ('deep-reliquary', 3)):
            self.assertIn('if(%d) return %d' % (flavor, self.tiers[tier]['deadline_minutes_proposed']), minutes)
        lot = proc(self.world, '/proc/ruin_cache_lot(')
        # Survey ordinary, Expedition 60/40, Deep featured; Deep adds one supply unit and one vault support unit.
        self.assertIn('tier >= 3 || (tier == 2 && ruin_draw(info, "vault") < lots[1][3])', lot)
        self.assertIn('(slot == "supply" && tier >= 3 ? 1 : 0)', lot)
        self.assertIn('lots += list(list(supply[1][1], 1))', proc(self.world, '/proc/ruin_cache_fill('))

    def test_a_cache_is_filled_once_from_a_fixed_draw(self):
        cache = proc(self.world, '/obj/structure/closet/crate/ruin_cache/open()')
        self.assertLess(cache.index('sealed = FALSE'), cache.index('ruin_cache_fill('))
        self.assertIn('if(sealed && !opened)', cache)
        self.assertIn('sealed', re.search(r'ruin_cache\n(?:\t.*\n)*?\tmap_storage_saved_vars = "([^"]*)"', self.world).group(1))
        draw = proc(self.world, '/proc/ruin_draw(')
        self.assertIn('md5("[info["mine"]]:[info["seed"]]:[slot]")', draw)
        self.assertNotIn('rand(', proc(self.world, '/proc/ruin_cache_lot('))


class GameSourceTests(unittest.TestCase):

    @classmethod
    def setUpClass(cls):
        cls.maps = (CODE / 'ruin_maps.dm').read_text()
        cls.world = (CODE / 'ruin_world.dm').read_text()
        cls.mine_world = (CODE / 'mine_world.dm').read_text()
        cls.heads = (CODE / 'mine_heads.dm').read_text()

    def test_old_sconces_register_their_full_warm_light(self):
        update = proc(self.world, '/obj/structure/torch_stand/ruin_sconce/update_icon()')
        self.assertIn('set_light(4, l_color = "#FCDA7C")', update)

    def test_everything_waits_for_the_ruins_switch(self):
        self.assertIn('return mines_enabled() && shard_group.ruins', self.maps)
        self.assertIn('!ruins_enabled()', proc(self.maps, '/proc/ruin_map_issue('))
        self.assertIn('!ruins_enabled()', proc(self.maps, '/proc/ruin_map_dig_refusal('))
        group = (CODE / 'shard_group.dm').read_text()
        self.assertIn('ruins = mines && (settings["ruins"] == TRUE || settings["ruins"] == 1)', group)

    def test_maps_are_scarce_and_never_issued_in_a_mine_or_slot(self):
        issue = proc(self.maps, '/proc/ruin_map_issue(')
        self.assertIn('map.ruin_map_issued >= RUIN_MAP_DAILY', issue)
        self.assertIn('shard_group.kind == "EXPEDITION"', issue)
        self.assertIn('istype(map, /obj/map_metadata/nomads/mine)', issue)
        self.assertIn('M.epoch = map.ordinal_age', issue)
        mining = (ROOT / 'code' / 'game' / 'turfs' / 'floor_attackby.dm').read_text()
        self.assertIn('ruin_map_found_in_rock(src, H)', mining)
        self.assertIn('land;mark_x;mark_y;mark_z;tier;epoch;dug', self.maps, 'a map keeps its X through a save')

    def test_the_dig_checks_again_after_the_wait_and_uses_the_map_up(self):
        dig = proc(self.maps, '/proc/ruin_map_dig(')
        self.assertLess(dig.index('do_after('), dig.rindex('ruin_map_dig_refusal(M, H)'))
        self.assertLess(dig.rindex('ruin_map_dig_refusal(M, H)'), dig.index('ruin_map_open_stair(M, H)'))
        stair = proc(self.maps, '/proc/ruin_map_open_stair(')
        self.assertIn('qdel(M)', stair)
        self.assertIn('S.set_ruin(M.tier, M.epoch)', stair)

    def test_the_stair_asks_for_its_ruin_and_crumbles_only_once_explored_and_emptied(self):
        ask = proc(self.maps, '/obj/structure/region_gate/mine_head/ruin_stair/dig_request(')
        self.assertIn('"epoch" = epoch', ask)
        self.assertIn('"depth" = 0', ask)
        hand = proc(self.maps, '/obj/structure/region_gate/mine_head/ruin_stair/attack_hand(')
        self.assertIn('isnull(entry["store"])', hand)
        self.assertLess(hand.index('refresh_store()'), hand.index('qdel(src)'))
        self.assertIn('spent_reason()', proc(self.heads, '/obj/structure/region_gate/mine_head/proc/needs_opening('))
        self.assertIn('var/spent = spent_reason()', proc(self.heads, '/obj/structure/region_gate/mine_head/closed_reason('))
        self.assertIn('istype(map, /obj/map_metadata/nomads/mine/ruin)', proc(self.heads, '/proc/mine_head_flavor_at('))

    def test_a_built_things_own_holder_is_never_spilled(self):
        spill = proc(self.mine_world, '/proc/mine_world_spill_add(')
        self.assertIn('istype(M, /obj/item/weapon/storage/internal) && !istype(M.loc, /turf)', spill)
        self.assertLess(spill.index('storage/internal'), spill.index('region_travel_worn_entry(M)'))

    def test_the_deadline_runs_from_the_first_arrival(self):
        watch = proc(self.mine_world, '/proc/mine_world_watch()')
        self.assertIn('mine_world_opened(!!ruin_world())', watch)
        check = proc(self.mine_world, '/proc/mine_world_check()')
        self.assertIn('if(!mine_world_opened_at)\n\t\t\tmine_world_ruin_begins()', check)
        self.assertIn('return ruin_world_deadline() || MINE_OPEN_LIMIT', self.mine_world)
        self.assertIn('ruin ? list(5, 1) : list(15, 5, 1)', proc(self.mine_world, '/proc/mine_world_timing()'))


if __name__ == '__main__':
    unittest.main()
