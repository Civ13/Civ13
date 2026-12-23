"""Which water a crop finds nearby, from production source; run with unittest discovery here.

The search was three range() scans in water_proc() and is now one, in
farming_surface_freshwater(). It must still find the same water as the audited
baseline. What the crop does with it (rain, wells, thirst) changed on purpose
and is covered by tests/crop_watering and tests/tree_planting.
"""
import itertools
import unittest
from source_adapter import ROOT, baseline, compile_proc, entity, execute, procedure, Record

PATH = "code/game/objects/farming.dm"
SIGNATURE = "/obj/structure/farming/plant/proc/water_proc()"
AFTER = (ROOT / PATH).read_text(encoding="utf-8")
WATER_TURFS = (ROOT / "code/_helpers/water_turfs.dm").read_text(encoding="utf-8")
OLD = procedure(baseline(PATH), SIGNATURE)
NEW = procedure(AFTER, SIGNATURE)
SEARCH = procedure(AFTER, "/proc/farming_surface_freshwater(turf/plot)")
OLD_CODE = compile_proc(OLD, water=True)
NEW_CODE = compile_proc(NEW, water=True)
SEARCH_CODE = compile_proc(SEARCH)
LIQUID_CODE = compile_proc(procedure(WATER_TURFS, "/proc/is_liquid_water(turf/T)"))


def search(objects=(), code=SEARCH_CODE):
    """Whether the current search finds fresh water, and how often it scanned."""
    result = execute(code, objects, plot=entity("/turf/floor/dirt"),
                     is_liquid_water=lambda turf: execute(LIQUID_CODE, T=turf)[0])
    return bool(result[0]), result[-1]["range_calls"]


def old_search(objects=(), climate="temperate", heat=False, water=25):
    """The same for the baseline: only found water leaves the plant full."""
    plant = entity("/obj/structure/farming/plant")
    result = execute(OLD_CODE, objects, src=plant, loc=plant, water=water, max_water=60,
                     area=Record(icon_state="", climate=climate), map=Record(heat_wave=heat),
                     stage=4, death=None)
    return result[1] == 60, result[-1]["range_calls"]


def water_step(objects=(), *, weather="", mushroom="", area=True, water=45):
    """One run of the current water_proc() with the real search and no other causes."""
    plant = entity("/obj/structure/farming/plant" + mushroom)
    searches = []

    def freshwater(plot):
        searches.append(plot)
        return search(objects)[0]

    result = execute(NEW_CODE, objects, src=plant, loc=plant, water=water, max_water=60,
                     area=Record(climate="temperate") if area else None,
                     winter_hardy=False, stage=4, death=None, max=max,
                     frost_plant_step=lambda: False, hail_plant_step=lambda: False,
                     flood_plant_step=lambda: False,
                     crop_blight_step=lambda: False, crop_well_step=lambda climate: False,
                     crop_water_drain=lambda climate: 15, crop_gene_water_saved=lambda lost: 0,
                     crop_thirst_step=lambda: None, get_turf=lambda thing: thing,
                     weather_look_at=lambda thing: weather, farming_surface_freshwater=freshwater)
    return result[1], result[3], len(searches)


class FarmingDiscovery(unittest.TestCase):
    def test_one_scan_replaces_three(self):
        self.assertEqual(OLD.count("range(2, src)"), 3)
        self.assertEqual(SEARCH.count("range(2, plot)"), 1)
        self.assertEqual(NEW.count("farming_surface_freshwater("), 1)
        self.assertNotIn("range(", NEW)

    def test_sources_and_boundaries(self):
        comparisons = 0
        kinds = ("/turf/floor/beach/water", "/turf/floor/beach/water/deep",
                 "/turf/floor/trench/flooded", "/turf/floor/trench/flooded/subtype",
                 "/turf/floor/trench", "/turf/floor/dirt", "/turf/wall",
                 "/obj/structure")
        for kind, salty, flooded, irrigation, position in itertools.product(
                kinds, (False, True), (False, True), (False, True),
                ((0, 0, 1), (2, 2, 1), (3, 0, 1), (0, 0, 2))):
            obj = entity(kind, salty=salty, flooded=flooded, irrigation=irrigation,
                         x=position[0], y=position[1], z=position[2])
            found = search([obj])[0]
            for climate, heat, water in itertools.product(
                    ("temperate", "desert", "savanna", "semiarid"),
                    (False, True), (0, 15, 25, 60)):
                self.assertEqual(old_search([obj], climate, heat, water)[0], found,
                                 (kind, salty, flooded, irrigation, position))
                comparisons += 1
        print(f"farming source/boundary parity comparisons={comparisons}")

    def test_mixed_source_order_and_counts(self):
        fresh = entity("/turf/floor/beach/water", salty=False, flooded=False, irrigation=False)
        trench = entity("/turf/floor/trench/flooded", salty=False, flooded=True, irrigation=False)
        irrigation = entity("/turf/floor/dirt", salty=False, flooded=True, irrigation=True)
        salt = entity("/turf/floor/beach/water", salty=True, flooded=True, irrigation=True)
        for objects in itertools.permutations((fresh, trench, irrigation, salt)):
            self.assertTrue(old_search(objects)[0])
            self.assertTrue(search(objects)[0])
        for label, objects, expected_old in (
                ("dry", [], 3), ("salt only", [salt], 3),
                ("freshwater", [fresh], 1), ("trench", [trench], 2),
                ("irrigation", [irrigation], 3)):
            self.assertEqual(old_search(objects)[1], expected_old)
            self.assertEqual(search(objects)[1], 1)
            print(f"farming {label}: range calls {expected_old}->1")

    def test_independent_semantic_oracles(self):
        for kind, flooded, irrigation, expected in (
                ("/turf/floor/beach/water", False, False, True),
                ("/turf/floor/beach/water/ice", False, False, False),
                ("/turf/floor/beach/water/coastwater", False, False, False),
                ("/turf/floor/trench/flooded", False, False, False),
                ("/turf/floor/trench/flooded", True, False, True),
                ("/turf/floor/dirt", True, False, False),
                ("/turf/floor/dirt", False, True, False),
                ("/turf/floor/dirt", True, True, True)):
            obj = entity(kind, salty=False, flooded=flooded, irrigation=irrigation)
            self.assertEqual(search([obj])[0], expected, kind)
            self.assertEqual(water_step([obj])[0], 60 if expected else 30, kind)
            obj.salty = True
            self.assertFalse(search([obj])[0], kind)

    def test_weather_mushroom_and_missing_area_precedence(self):
        # Storms kill a crop beside water, so they are asked before the search.
        fresh = entity("/turf/floor/beach/water", salty=False, flooded=False, irrigation=False)
        for objects in ([], [fresh]):
            self.assertEqual(water_step(objects, weather="snow_storm"), (45, "frozen", 0))
            self.assertEqual(water_step(objects, weather="sandstorm"), (45, "destroyed", 0))
            self.assertEqual(water_step(objects, area=False), (45, None, 0))
            for mushroom in ("/mushroom", "/mushroom/subtype", "/mushroompsy"):
                self.assertEqual(water_step(objects, mushroom=mushroom), (45, None, 0))
            for weather in ("rain", "monsoon"):
                self.assertEqual(water_step(objects, weather=weather), (60, None, 1))
        self.assertEqual(water_step([]), (30, None, 1))
        self.assertEqual(water_step([fresh]), (60, None, 1))

    def test_generated_source_negative_controls(self):
        salt = entity("/turf/floor/beach/water", salty=True, flooded=True, irrigation=True)
        dry_channel = entity("/turf/floor/dirt", salty=False, flooded=False, irrigation=True)
        far = entity("/turf/floor/beach/water", x=3, salty=False, flooded=False, irrigation=False)
        for target, replacement, obj in (
                ("source.salty ||", "FALSE ||", salt),
                ("source.flooded &&", "TRUE &&", dry_channel),
                ("range(2, plot)", "range(3, plot)", far)):
            self.assertEqual(SEARCH.count(target), 1)
            mutant = compile_proc(SEARCH.replace(target, replacement))
            self.assertFalse(old_search([obj])[0])
            self.assertFalse(search([obj])[0])
            self.assertTrue(search([obj], mutant)[0], target)


if __name__ == "__main__":
    unittest.main(verbosity=2)
