"""Source contracts for seasonal crop watering (code/modules/1713/crop_watering.dm).

Native behaviour is covered by probe.dm:
    python3 tests/ecology_spawning/run_linux.py . tests/crop_watering/probe.dm
"""
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[2]


def read(path):
    return (ROOT / path).read_text(encoding='utf-8')


def proc(source, signature):
    start = source.index(signature)
    end = re.search(r'\n/[^/*]', source[start + len(signature):])
    return source[start:start + len(signature) + end.start()] if end else source[start:]


SRC = read('code/modules/1713/crop_watering.dm')
FARMING = read('code/game/objects/farming.dm')
WATER = proc(FARMING, '/obj/structure/farming/plant/proc/water_proc()')


class CropWateringSource(unittest.TestCase):
    def test_included_after_genetics(self):
        dme = read('civ13.dme')
        self.assertLess(dme.index('code\\modules\\1713\\crop_genetics.dm'), dme.index('code\\modules\\1713\\crop_watering.dm'))

    def test_dry_crops_wilt_instead_of_dying(self):
        self.assertNotIn('set_dead("dry")', FARMING)
        self.assertIn('if (water <= 0)\n\t\tcrop_thirst_step()', WATER)

    def test_rain_is_a_full_watering(self):
        rain = WATER.split('if (findtext(falling, "rain") || falling == "monsoon")', 1)[1]
        self.assertTrue(rain.startswith('\n\t\twater = max_water\n\t\treturn'))

    def test_drain_spreads_a_watering_over_the_season(self):
        self.assertIn('water = max(0, water - crop_water_drain(A.climate))', WATER)
        drain = proc(SRC, '/obj/structure/farming/plant/proc/crop_water_drain(climate)')
        self.assertIn('max_water * crop_waterings_per_season(climate) / crop_season_minutes()', drain)
        per_season = proc(SRC, '/obj/structure/farming/plant/proc/crop_waterings_per_season(climate)')
        for rule in ('"desert", "savanna", "semiarid"', 'season == SEASON_DRY', 'weather_heat_at(src)'):
            self.assertIn(rule, per_season)

    def test_wilting_slows_growth_and_costs_harvest(self):
        stage = proc(FARMING, '/obj/structure/farming/plant/proc/stageGrowth()')
        self.assertLess(stage.index('if (stage >= readyStageMin)'), stage.index('crop_wilting_holds_growth()'))
        produce = proc(FARMING, '/obj/structure/farming/plant/proc/spawn_produce(')
        self.assertEqual(produce.count('crop_thirst_yield('), 2)
        self.assertIn('#define CROP_THIRST_MAX_LOSS 0.5', SRC)
        self.assertIn('max(1, round(amount * (1 - loss), 1))', SRC)

    def test_wells_water_like_irrigation(self):
        fresh = proc(FARMING, '/proc/farming_has_freshwater(turf/plot)')
        self.assertIn('if (crop_well_waters(plot))', fresh)
        self.assertIn('#define CROP_WELL_RANGE 3', SRC)
        self.assertIn('return farming_surface_freshwater(plot)', fresh)

    def test_a_well_waters_out_of_what_it_holds(self):
        # Open water and rain come first and are free; only then is a well asked, and it pays.
        surface = WATER.index('if (farming_surface_freshwater(get_turf(src)))')
        rain = WATER.index('if (findtext(falling, "rain") || falling == "monsoon")')
        well = WATER.index('if (crop_well_step(A.climate))')
        self.assertLess(surface, rain)
        self.assertLess(rain, well)
        self.assertLess(well, WATER.index('crop_water_drain(A.climate)'))
        self.assertNotIn('farming_has_freshwater', WATER)
        self.assertIn('#define CROP_WELL_WATERING 20', SRC)
        need = proc(SRC, '/obj/structure/farming/plant/proc/crop_well_need(climate)')
        self.assertIn('CROP_WELL_WATERING * crop_waterings_per_season(climate) / crop_season_minutes()', need)
        draw = proc(SRC, '/proc/crop_well_draw(turf/plot, amount)')
        self.assertLess(draw.index('W.dug_settle()'), draw.index('W.volume -= max(0, amount)'))
        self.assertIn('W.volume < amount || W.heat_dried()', draw)
        step = proc(SRC, '/obj/structure/farming/plant/proc/crop_well_step(climate)')
        self.assertIn('if (wild || vstatic)\n\t\treturn crop_well_waters(plot)', step)

    def test_file_local_defines_are_undefined(self):
        for name in re.findall(r'(?m)^#define (\w+)', SRC):
            self.assertIn('#undef ' + name, SRC)


if __name__ == '__main__':
    unittest.main()
