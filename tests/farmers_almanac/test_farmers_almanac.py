"""Farmer's almanac source projection: its weather table, temperatures and crop
rule must match the production weather, climate and farming code. Stdlib only; no BYOND runtime."""
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
ALMANAC = (ROOT / 'code/modules/1713/farmers_almanac.dm').read_text(encoding='utf-8')
WEATHER = (ROOT / 'code/modules/1713/weather.dm').read_text(encoding='utf-8')
NORMALS = (ROOT / 'code/modules/1713/climate_normals.dm').read_text(encoding='utf-8')
FARMING = (ROOT / 'code/game/objects/farming.dm').read_text(encoding='utf-8')
SEASONS = ('WINTER', 'SPRING', 'SUMMER', 'FALL', 'Wet Season', 'Dry Season')
CLIMATES = ('tundra', 'taiga', 'temperate', 'sea', 'semiarid', 'desert', 'savanna', 'jungle')


def body(source, signature):
    start = source.index(signature)
    end = re.search(r'\n(?=/)', source[start + len(signature):])
    return source[start:start + len(signature) + (end.start() if end else len(source))]


def blocks(text, indent):
    """Split text at `if (...)` / `else` lines of exactly `indent` tabs."""
    pattern = re.compile(r'^' + '\t' * indent + r'(if \((.*)\)|else)\s*$', re.M)
    found = list(pattern.finditer(text))
    for index, match in enumerate(found):
        end = found[index + 1].start() if index + 1 < len(found) else len(text)
        labels = re.findall(r'"([^"]*)"|(WEATHER_\w+)', match.group(2) or '')
        yield [a or b for a, b in labels] or ['else'], text[match.end():end]


def production_weather():
    """(climate, season) -> (wet icon, storm icon) from climate_weather_state()."""
    source = body(WEATHER, '/proc/climate_weather_state(climate, weather, weather_intensity)')
    table = {}
    for climates, climate_text in blocks(source, 2):
        for seasons, season_text in blocks(climate_text, 4):
            icons = {}
            weathers = list(blocks(season_text, 6))
            if not weathers:  # no inner switch: one outcome for every weather
                icon = re.search(r'look = "([^"]*)"', season_text).group(1)
                icons = {'WEATHER_WET': icon, 'WEATHER_EXTREME': icon}
            for names, weather_text in weathers:
                icon = re.search(r'look = "([^"]*)"', weather_text).group(1)
                for name in names:
                    icons[name] = icon
                if names == ['else']:
                    icons.setdefault('WEATHER_WET', icon)
                    icons.setdefault('WEATHER_EXTREME', icon)
            for climate in climates:
                for season in seasons:
                    table[(climate, season)] = (icons['WEATHER_WET'], icons['WEATHER_EXTREME'])
    return table


def climate_normals():
    """climate -> (cold mean, warm mean, daily swing) from climate_normals.dm."""
    table = {}
    for name, cold, warm, swing in re.findall(r'\t"(\w+)" = list\((-?\d+), (-?\d+), (\d+)\)', NORMALS):
        table[name] = (int(cold), int(warm), int(swing))
    return table


def almanac_table():
    table = {}
    section = ALMANAC[ALMANAC.index('var/global/list/farmers_almanac_climates'):]
    section = section[:section.index('\n\n')]
    climate = None
    for line in section.splitlines():
        heading = re.match(r'\t"(\w+)" = list\($', line)
        if heading:
            climate = heading.group(1)
            continue
        row = re.match(r'\t\t"([^"]+)" = list\("([^"]*)", "([^"]*)"\)', line)
        if row:
            table[(climate, row.group(1))] = (row.group(2), row.group(3))
    return table


class FarmersAlmanacTests(unittest.TestCase):
    def test_weather_table_matches_production_weather(self):
        weather, almanac = production_weather(), almanac_table()
        expected = {(c, s): weather[(c, s)] for c in CLIMATES for s in SEASONS}
        self.assertEqual(len(expected), 48)
        self.assertEqual(almanac, expected)

    def test_temperatures_come_from_the_climate_normals(self):
        # The almanac prints each season's middle from the same normals get_temp() uses.
        self.assertIn('[climate_season_mean(climate, season_name)]&deg;C', ALMANAC)
        self.assertIn('loc_temp = climate_air_temperature(A, mob_area)', body(WEATHER, '/proc/get_temp(var/atom/A)'))
        normals = climate_normals()
        self.assertEqual(sorted(normals), sorted(CLIMATES))
        for climate, (cold, warm, swing) in normals.items():
            self.assertLess(cold, warm, climate)
            self.assertGreater(swing, 0, climate)

    def test_climate_map_list_matches_crop_growth(self):
        growth = body(FARMING, '/obj/structure/farming/plant/proc/growth()')
        maps = body(FARMING, '/proc/field_crops_check_climate(map_id)')
        waive = body(FARMING, '/proc/field_crop_climate_waives_season(climate)')
        self.assertIn('MAP_NOMADS_ASIA', maps)
        self.assertIn('climate in list("jungle", "desert", "savanna")', waive)
        self.assertIn('field_crops_check_climate(map.ID)', growth)
        self.assertIn('field_crop_climate_waives_season(currcl)', growth)
        self.assertIn('field_crops_check_climate(map.ID)', ALMANAC)
        self.assertIn('field_crop_climate_waives_season(climate)', ALMANAC)

    def test_crop_catalogue_uses_inert_plant_samples_instead_of_seed_distribution(self):
        catalogue = body(ALMANAC, '/proc/farmers_almanac_seeds()')
        self.assertIn('initial(seed_type:plant)', catalogue)
        self.assertIn('new plant_path(null)', catalogue)
        self.assertIn('sample.biomes?.Copy()', catalogue)
        self.assertIn('sample.seasons?.Copy()', catalogue)
        self.assertIn('qdel(sample)', catalogue)
        constructor = FARMING[FARMING.index('//stages: 1-6 growth'):]
        self.assertLess(constructor.index('if (!loc)'), constructor.index('growth()'))
        self.assertNotIn('new seed_type', catalogue)

    def test_in_hand_opens_a_bound_snapshot_with_classic_fallback(self):
        entry = body(ALMANAC, '/obj/item/weapon/farmers_almanac/attack_self(mob/user)')
        self.assertLess(entry.index('if (!A)'), entry.index('open_reader_ui(user, src'))
        self.assertIn('ui.legacy_snapshot = almanac_text(A, local_temp, user)', entry)
        self.assertIn('user.client?.modern_ui_failed', entry)
        self.assertIn('almanac_data(A, local_temp, user)', entry)
        self.assertIn('fixed_classic_page = TRUE', ALMANAC)

    def test_both_readers_treat_overhead_cover_as_shelter(self):
        # Outdoor-tagged tiles can have a physical roof or lean-to over them.
        # Both readers must use the shared sky test, not only the area's tag.
        modern = body(ALMANAC, '/obj/item/weapon/farmers_almanac/proc/almanac_data(')
        classic = body(ALMANAC, '/obj/item/weapon/farmers_almanac/proc/almanac_text(')
        for reader in (modern, classic):
            self.assertIn('sky_at && !weather_instrument_open(sky_at)', reader)
        self.assertIn('"sky" = sheltered ? "Sheltered"', modern)
        self.assertIn('"outlook" = sheltered ? null', modern)
        self.assertIn('sheltered ? "sheltered" : farmers_almanac_weather_phrase(sky)', classic)
        self.assertIn('if (sky_at && !sheltered)', classic)

    def test_crafting_is_gated_by_farming_skill_and_registered(self):
        stack = (ROOT / 'code/game/objects/items/stacks/stack.dm').read_text(encoding='utf-8')
        gate = stack[stack.index('findtext(recipe.title, "farmer\'s almanac")'):]
        self.assertIn('H.getStatCoeff("farming") < GET_MIN_STAT_COEFF(STAT_HIGH)', gate.split('else if')[0])
        recipes = (ROOT / 'config/crafting/material_recipes_global.txt').read_text(encoding='utf-8')
        rows = [line for line in recipes.splitlines() if '/obj/item/weapon/farmers_almanac,' in line]
        self.assertEqual(len(rows), 1)
        self.assertEqual(len(rows[0].replace('RECIPE: ', '').split(',')), 13)
        self.assertIn("farmer's almanac", rows[0])
        dme = (ROOT / 'civ13.dme').read_text(encoding='utf-8')
        self.assertEqual(dme.count('#include "code\\modules\\1713\\farmers_almanac.dm"'), 1)
        research = (ROOT / 'code/modules/research_tree/research_node.dm').read_text(encoding='utf-8')
        self.assertIn('"/obj/item/weapon/farmers_almanac" = "basic_agriculture"', research)


if __name__ == '__main__':
    unittest.main()
