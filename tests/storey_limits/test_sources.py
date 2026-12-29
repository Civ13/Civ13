"""Storey limits by material: offline seam checks.

The native probe (probe.dm, run.py) builds a tower of each material in a real
build and checks where it stops. These checks keep the numbers in one place
(code/__defines/building_tiers.dm), in step with the last storey that can be
drawn, and keep the quick support search wired into building and collapse.
"""
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[2]


def read(path):
    return (ROOT / path).read_text(encoding='utf-8')


TIERS = read('code/__defines/building_tiers.dm')
LEVELS = read('code/game/objects/building_levels.dm')
SUPPORT = read('code/modules/multiz/storey_support.dm')
BUILDING = read('code/modules/multiz/storey_building.dm')
LOFT = read('code/modules/multiz/loft_storeys.dm')
DME = read('civ13.dme')

NAMES = ('LIGHT', 'WOOD', 'CLAY', 'STONE', 'CONCRETE', 'STEEL')


def tier(name):
    return int(re.search(r'^#define BUILDING_TIER_%s (\d+)\b' % name, TIERS, re.M).group(1))


def storey_hide_level(storey):
    """The draw level of a storey above ground, as loft_storeys.dm reckons it: 0 when it cannot be drawn."""
    first = int(re.search(r'#define STOREY_FIRST_LEVEL (\d+)', LOFT).group(1))
    observer = int(re.search(r'#define STOREY_OBSERVER_LEVEL (\d+)', LOFT).group(1))
    last = int(re.search(r'#define STOREY_LAST_LEVEL (\d+)', LOFT).group(1))
    level = first + storey - 1 if storey <= 5 else 37 + 2 * (storey - 6)
    if level >= observer:
        level += 1
    return level if level <= last else 0


class StoreyLimitSources(unittest.TestCase):
    def test_included_before_its_users(self):
        lines = DME.split('\n')
        define = lines.index('#include "code\\__defines\\building_tiers.dm"')
        for user in ('code\\__defines\\house_plans.dm', 'code\\game\\objects\\building_levels.dm',
                     'code\\modules\\multiz\\storey_support.dm', 'code\\modules\\multiz\\storey_lifts.dm'):
            self.assertLess(define, lines.index('#include "%s"' % user), user)

    def test_numbers_rise_with_the_material(self):
        values = [tier(name) for name in NAMES]
        self.assertEqual(values, [2, 4, 6, 10, 20, 36])
        self.assertEqual(values, sorted(set(values)))

    def test_steel_stops_at_the_last_drawn_storey(self):
        # The formula read here is the one in the game.
        self.assertIn('\t\tlevel = STOREY_FIRST_LEVEL + storey - 1\n', LOFT)
        self.assertIn('\t\tlevel = 37 + 2 * (storey - 6)\n', LOFT)
        self.assertIn('\tif (level >= STOREY_OBSERVER_LEVEL)\n\t\tlevel++\n\treturn level <= STOREY_LAST_LEVEL ? level : 0\n', LOFT)
        self.assertTrue(storey_hide_level(tier('STEEL')))
        self.assertFalse(storey_hide_level(tier('STEEL') + 1))

    def test_soft_ground_carries_what_a_light_wall_does(self):
        unfounded = int(re.search(r'#define BUILDING_UNFOUNDED_STOREYS (\d+)', LEVELS).group(1))
        self.assertEqual(unfounded, tier('LIGHT'))

    def test_search_depth_covers_every_storey(self):
        depth = int(re.search(r'#define STOREY_SUPPORT_DEPTH (\d+)', TIERS).group(1))
        self.assertGreater(depth, tier('STEEL') * 2)
        self.assertIn('depth > STOREY_SUPPORT_DEPTH)', SUPPORT)

    def test_no_support_states_its_storeys_as_a_bare_number(self):
        for path in ('code/game/objects/building_levels.dm', 'code/modules/multiz/storey_building.dm',
                     'code/game/objects/building_support_hints.dm', 'code/modules/multiz/storey_scaffolding.dm'):
            text = read(path)
            for match in re.finditer(r'^/[\w/]+/building_support_tier\(\)\n((?:\t.*\n)+)', text, re.M):
                if 'scaffold' in match.group(0):
                    continue
                for line in match.group(1).split('\n'):
                    if 'return' in line:
                        self.assertNotRegex(line, r'(return|\?|:) [1-9]\d*\b', '%s: %s' % (path, match.group(0).split('\n')[0]))

    def test_every_material_has_its_tier(self):
        covers = LEVELS.split('/obj/covers/building_support_tier()\n', 1)[1].split('\n\n', 1)[0]
        for wanted in ('if ("steel", "iron")\n\t\t\treturn BUILDING_TIER_STEEL',
                       'if ("concrete")\n\t\t\treturn BUILDING_TIER_CONCRETE + building_brace_tier_bonus(src)',
                       'if ("stone")\n\t\t\treturn BUILDING_TIER_STONE + building_brace_tier_bonus(src)',
                       'if ("clay")\n\t\t\treturn BUILDING_TIER_CLAY',
                       'return building_light_wall() ? BUILDING_TIER_LIGHT : BUILDING_TIER_WOOD',
                       '\treturn BUILDING_TIER_LIGHT'):
            self.assertIn(wanted, covers)
        for light in ('straw_wall', 'tent', 'divider_wall', 'wood_wall/bamboo', 'wood_wall/shoji',
                      'wood_wall/shoji_divider', 'wood_wall/particle_board', 'snow_wall'):
            self.assertIn('/obj/covers/%s/building_light_wall()\n\treturn TRUE\n' % light, LEVELS)
        # A storey wall built like one on the ground bears what that one bears (storey_walls.dm); a plain one is wood.
        self.assertIn('/obj/structure/loft/wall/built/building_support_tier()\n\tif (wall_type) // storey_walls.dm\n\t\treturn !QDELETED(src) && storey > 0 ? storey_wall_sample(wall_type)[1] : 0\n\treturn !QDELETED(src) && storey > 0 ? BUILDING_TIER_WOOD : 0\n', BUILDING)
        self.assertIn('/obj/structure/loft/wall/built/stone/building_support_tier()\n\treturn !QDELETED(src) && storey > 0 ? BUILDING_TIER_STONE : 0\n', BUILDING)

    def test_jail_bars_hold_a_roof_and_no_storey(self):
        self.assertEqual(tier('BARS'), 1)
        self.assertLess(tier('BARS'), tier('LIGHT'))
        bars = LEVELS.split('/obj/covers/jail/building_support_tier()\n', 1)[1].split('\n\n', 1)[0]
        self.assertIn('\treturn BUILDING_TIER_BARS', bars)
        self.assertNotIn('building_brace_tier_bonus', bars)
        # Bars stay wall pieces, so the plain roof rule still counts them (roof_stuff.dm).
        jail = read('code/game/objects/covers_types/cover_jail.dm')
        for kind in ('woodjail', 'steeljail'):
            body = jail.split('/obj/covers/jail/%s\n' % kind, 1)[1].split('\n\n', 1)[0]
            self.assertIn('\twall = TRUE\n', body)
            self.assertNotIn('building_support_tier', body)

    def test_the_builder_is_told_every_number(self):
        summary = LEVELS.split('/proc/building_tier_summary()\n', 1)[1].split('\n\n', 1)[0]
        for name in NAMES:
            self.assertIn('[BUILDING_TIER_%s]' % name, summary)
        self.assertIn('[building_tier_summary()]', SUPPORT)
        self.assertIn('[building_tier_summary()]', LEVELS)
        self.assertIn('[building_tier_summary()]', read('code/modules/multiz/storey_fire_escape.dm'))

    def test_quick_search_answers_whether_a_floor_is_held(self):
        self.assertIn('/proc/storey_support_info(turf/T, storey, list/memo, depth = 0, need = 0)', SUPPORT)
        self.assertIn('/proc/storey_held(turf/T, storey)', SUPPORT)
        error = SUPPORT.split('/proc/storey_support_error(', 1)[1].split('\n\n', 1)[0]
        self.assertIn('if (storey_held(T, storey))', error)
        supported = SUPPORT.split('/obj/structure/loft/proc/storey_supported()', 1)[1].split('\n\n', 1)[0]
        self.assertIn('return storey_held(loc, storey)', supported)
        # Over a real building level the storeys under it count too: the quick search gives way to the full one.
        held = SUPPORT.split('/proc/storey_held(turf/T, storey)\n', 1)[1].split('\n\n', 1)[0]
        self.assertIn('memo["deep"]', held)

    def test_lifts_ride_every_storey(self):
        self.assertIn('#define STOREY_LIFT_MAX BUILDING_TIER_STEEL\n', read('code/modules/multiz/storey_lifts.dm'))


if __name__ == '__main__':
    unittest.main()
