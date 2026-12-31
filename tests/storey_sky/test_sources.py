"""Open sky by storey: offline seam checks.

The native probes (probe.dm, rooftop_probe.dm) check the behaviour in a real
build. These checks keep the callers on the shared helper.
"""
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]


def read(path):
    return (ROOT / path).read_text(encoding='utf-8')


def proc_body(text, head):
    return text.split(head, 1)[1].split('\n/', 1)[0]


CODE = read('code/modules/multiz/storey_sky.dm')


class Helper(unittest.TestCase):
    def test_included_and_lazy(self):
        self.assertIn('#include "code\\modules\\multiz\\storey_sky.dm"', read('civ13.dme'))
        self.assertIn('var/global/list/storey_sky_areas = null', CODE)
        for name in ('storey_open_rooftop', 'storey_rooftop_sky', 'storey_open_sky'):
            self.assertIn(f'/proc/{name}(atom/A)', CODE)
        for banned in ('sleep(', 'spawn(', ' in world'):
            self.assertNotIn(banned, CODE)

    def test_free_without_loft_pieces(self):
        self.assertIn('if (!length(loft_pieces) || !A || isturf(A) || isarea(A))\n\t\treturn null',
                      proc_body(CODE, '/proc/storey_open_rooftop('))
        self.assertIn('if (!length(loft_pieces))\n\t\treturn place.location == AREA_OUTSIDE',
                      proc_body(CODE, '/proc/storey_open_sky('))

    def test_probes_exist(self):
        for name in ('probe.dm', 'rooftop_probe.dm'):
            self.assertTrue((ROOT / 'tests/storey_sky' / name).exists())


class Callers(unittest.TestCase):
    def test_weather(self):
        sample = proc_body(read('code/modules/1713/weather_systems.dm'), '/proc/weather_sample(')
        self.assertIn('var/area/rooftop_sky = storey_rooftop_sky(A)', sample)
        self.assertIn('weather_sample_turf = rooftop_sky ? null : T', sample)
        self.assertIn('(mob_area.location == AREA_INSIDE && !storey_rooftop_sky(A)) || storey_covered(A)',
                      read('code/modules/1713/weather.dm'))
        rain = proc_body(read('code/modules/1713/rain_gear.dm'), '/mob/living/human/proc/rain_on_mob(')
        self.assertIn('weather_at(src) != WEATHER_WET', rain)
        self.assertIn('weather_look_at(src)', rain)
        hail = proc_body(read('code/modules/1713/weather_precip.dm'), '/proc/weather_hail_strike(')
        self.assertIn('if (!storey_open_sky(H) || under_canopy(get_turf(H), H))', hail)
        self.assertIn('storey_rooftop_sky(A)',
                      proc_body(read('code/modules/1713/weather_instruments.dm'), '/proc/weather_instrument_open('))

    def test_feels_like(self):
        text = read('code/modules/1713/feels_like.dm')
        self.assertIn('/proc/feels_like_parts(turf/T, temp_c, atom/who = null)', text)
        self.assertIn('(who && storey_covered(who))', text)
        self.assertIn('feels_like_parts(T, loc_temp, src)', text)

    def test_power(self):
        self.assertIn('/obj/structure/civ_generator/solar/rated_output()\n\t// Out of doors, on a rooftop, and not in a cellar or under a floor (storey_sky.dm).\n\tif (!storey_open_sky(src))',
                      read('code/modules/1713/machinery/modern_generation.dm'))
        self.assertIn('if (!map || !isturf(loc) || !storey_open_sky(src))',
                      read('code/modules/1713/machinery/renewable_generation.dm'))
        self.assertIn('if (!storey_open_sky(src))\n\t\treturn "It needs open sky to catch the wind."',
                      read('code/modules/1713/mechanical_power.dm'))

    def test_tornado(self):
        impact = proc_body(read('code/modules/1713/weather_tornado.dm'), '/datum/weather_tornado/proc/impact(')
        self.assertIn('var/rooftop_only = weather_tornado_sheltered(T, shelter)', impact)
        self.assertIn('rooftop_only ? !storey_open_rooftop(A) : (length(loft_pieces) && storey_of(A) < 0)', impact)

    def test_fallout(self):
        self.assertEqual(read('code/modules/1713/radiation.dm').count('multiz_top_z() && !ground_storey_of(src)'), 2)
        self.assertIn('z == multiz_top_z() && !ground_storey_of(src) && !civil_defence_air_clean(src)',
                      read('code/game/mob/living/carbon/human/human_helpers.dm'))
        self.assertIn('z == multiz_top_z() && !ground_storey_of(src)',
                      read('code/game/mob/living/simple_animal/simple_animal.dm'))


if __name__ == '__main__':
    unittest.main()
