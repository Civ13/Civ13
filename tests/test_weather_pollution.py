import pathlib
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[1]


class WeatherPollutionTests(unittest.TestCase):
    def test_weather_pollution_included_and_clean_defines(self):
        dme = (ROOT / "civ13.dme").read_text(encoding="utf-8")
        self.assertIn('#include "code\\modules\\1713\\weather_pollution.dm"', dme)
        src = (ROOT / "code/modules/1713/weather_pollution.dm").read_text(encoding="utf-8")
        for macro in (
            "AIR_POLLUTION_MAX",
            "AIR_POLLUTION_ACID_RAIN_THRESHOLD",
            "AIR_POLLUTION_DECAY",
            "AIR_POLLUTION_DIFFUSE",
            "AIR_POLLUTION_RAIN_WASHOUT",
            "STANDING_WATER_ACID_MAX",
            "STANDING_WATER_ACID_THRESHOLD",
            "STANDING_WATER_FOUL_MAX",
            "STANDING_WATER_LIME_ACID_CLEAR",
            "STANDING_WATER_LIME_FOUL_CLEAR",
            "STANDING_WATER_CLEAN_RAIN_DECAY",
            "STANDING_WATER_NATURAL_DECAY",
        ):
            self.assertIn(f"#define {macro} ", src)
            self.assertIn(f"#undef {macro}", src)

    def test_weather_air_and_engine_hooks(self):
        air = (ROOT / "code/modules/1713/weather_air.dm").read_text(encoding="utf-8")
        self.assertIn("init_pollution_arrays()", air)
        self.assertIn("settle_pollution(snap)", air)
        engines = (ROOT / "code/modules/1713/machinery/engines/engines.dm").read_text(encoding="utf-8")
        self.assertIn("air_pollution_emit(loc,", engines)

    def test_acid_rain_barrels_and_water_purification_hooks(self):
        barrel = (ROOT / "code/modules/1713/rain_barrel.dm").read_text(encoding="utf-8")
        self.assertIn("weather_acid_rain_at(loc)", barrel)
        self.assertIn('reagents.add_reagent("sacid", acid_vol)', barrel)

        water = (ROOT / "code/modules/1713/water_quality.dm").read_text(encoding="utf-8")
        self.assertIn("standing_water_purified_at(src)", water)
        self.assertIn("standing_water_foul_germs(src)", water)
        self.assertIn("standing_water_acid_at(src)", water)

        finishes = (ROOT / "code/modules/1713/home_finishes.dm").read_text(encoding="utf-8")
        self.assertIn("purify_standing_water_with_lime(target, user, src)", finishes)


if __name__ == "__main__":
    unittest.main()
