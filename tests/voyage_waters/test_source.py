"""Voyages plotted over different map edges sail different waters (voyage_waters.dm)."""
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[2]
NAVAL = ROOT / "code/modules/naval"


def source(name):
    return (NAVAL / f"{name}.dm").read_text(encoding="utf-8")


def proc(name, path):
    return re.search(r"^" + re.escape(path) + r"\(.*?(?=^/|^#undef|\Z)", source(name), re.M | re.S).group()


class VoyageWaters(unittest.TestCase):
    def test_included_once_after_the_voyage_files(self):
        dme = (ROOT / "civ13.dme").read_text(encoding="utf-8")
        self.assertEqual(dme.count('#include "code\\modules\\naval\\voyage_waters.dm"'), 1)

    def test_sea_comes_from_the_world_links_of_that_edge(self):
        sea = proc("voyage_waters", "/proc/voyage_waters_sea_beyond")
        for needle in ("sea_edge_inset_ocean(region)", "world_sea_links[region]", "sides[side]",
                       "f < S[1] || f > S[2]", ': "coastal"', "world_oceans[region]"):
            self.assertIn(needle, sea)

    def test_every_band_and_sea_has_its_own_character(self):
        waters = proc("voyage_waters", "/proc/voyage_waters")
        for band in ('"icy"', '"tropic"'):
            self.assertIn(f"if ({band})", waters)
        for sea in ("southern", "arctic", "atlantic", "pacific", "indian", "mediterranean", "coastal"):
            self.assertIn(f'if ("{sea}")', waters)
        band = proc("voyage_waters", "/proc/voyage_waters_band")
        self.assertIn('sea == "arctic" || sea == "southern"', band)

    def test_no_eager_global_tables(self):
        self.assertNotRegex(source("voyage_waters"), r"var/global/|^var/", "profiles are built by a proc")

    def test_departure_and_plotting_use_the_edge_she_sails_over(self):
        orders = proc("sea_routes", "/obj/structure/hull_tiller/proc/sea_chart_orders")
        self.assertIn("voyage_waters_text(W,", orders)
        depart = proc("sea_routes", "/obj/structure/hull_tiller/proc/sea_chart_depart")
        self.assertIn("voyage_waters_toward(heading, list(x, y))", depart)
        self.assertIn("voyage_rations_needed(length(voyage_crew()), tiles, waters)", depart)
        self.assertIn("tile_time, waters))", depart)

    def test_set_out_applies_winds_and_cold_rations(self):
        set_out = proc("ship_voyage", "/obj/structure/hull_tiller/proc/set_out")
        self.assertIn("voyage_tile_in_waters(planned_tile_time || voyage_tile_time(), waters)", set_out)
        self.assertIn('"rations" = voyage_rations_needed(crew, tiles_time, waters), "waters" = waters', set_out)
        tile = proc("voyage_provisions", "/proc/voyage_tile_in_waters")
        self.assertIn("tile <= VOYAGE_TILE_ENGINE", tile, "engines are not driven by the wind, instrument-shortened sail tiles are")

    def test_hazards_follow_the_waters(self):
        event = proc("voyage_provisions", "/obj/structure/hull_tiller/proc/voyage_event")
        self.assertIn('VOYAGE_SIGHTING_CHANCE * (islist(W) ? W["sight"] : 1)', event)
        hazard = proc("voyage_provisions", "/obj/structure/hull_tiller/proc/voyage_hazard")
        for kind in ('"fog"', '"calm"'):
            self.assertIn(f"if ({kind})", hazard)
        self.assertIn("craft.sustained_full_ahead()", hazard, "engines carry her through a calm")
        self.assertIn("return voyage_storm(mine, kind)", hazard)
        resolve = proc("voyage_provisions", "/obj/structure/hull_tiller/proc/voyage_storm_resolve")
        self.assertIn('kind == "cyclone" ? 2 : 1', resolve)
        self.assertIn('if (kind == "ice")', resolve)
        ice = resolve[resolve.index('if (kind == "ice")'):resolve.index("var/losses")]
        self.assertNotIn("qdel(", ice, "ice never takes cargo")

    def test_menu_orders_name_the_hazard(self):
        menu = proc("ship_voyage", "/obj/structure/hull_tiller/proc/voyage_status_menu")
        self.assertIn('"Detour around the [noun]"', menu)
        self.assertIn("choice == press_order", menu)


    def test_departure_guards_disconnected_crew_client(self):
        depart = proc("sea_routes", "/obj/structure/hull_tiller/proc/sea_chart_depart")
        self.assertIn("if (sea_route_by && R.client && R.client.ckey == sea_route_by", depart)


if __name__ == "__main__":
    unittest.main()
