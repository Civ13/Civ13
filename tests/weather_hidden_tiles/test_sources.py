"""Weather stays off tiles the viewer cannot see: offline checks.

A tile hidden by line of sight (los_presenter.dm) or by a loft wall
(loft_storeys.dm) is blanked with a black image on its own plane. Weather is
drawn on the lighting plane, above that, so each blank also carries a piece
of the weather roof mask, which the lighting plane master cuts away.
"""
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[2]


def read(path):
    return (ROOT / path).read_text(encoding='utf-8')


def proc_body(text, signature):
    start = text.index(signature)
    match = re.search(r'\n(?=\S)', text[start + len(signature):])
    end = start + len(signature) + (match.start() if match else len(text))
    return text[start:end]


class WeatherHiddenTiles(unittest.TestCase):
    def test_cut_is_on_the_roof_mask_plane(self):
        body = proc_body(read('code/modules/visibility/los_presenter.dm'), '/proc/los_weather_cut()')
        self.assertIn('WEATHER_ROOF_PLANE', body)
        self.assertIn("'icons/effects/weather_roof.dmi'", body)
        # Made once on first use: never an eagerly initialised global.
        self.assertIn('var/static/image/cut\n', body)
        self.assertIn('if(!cut)', body)

    def test_lighting_plane_is_cut_by_the_roof_mask(self):
        text = read('code/_onclick/hud/plane_master.dm')
        self.assertIn('render_target = "*weather_roof"', read('code/modules/1713/weather_chunks.dm'))
        self.assertIn('filter(type = "alpha", render_source = "*weather_roof", flags = MASK_INVERSE)', text)

    def test_hidden_turf_carries_the_cut(self):
        body = proc_body(read('code/modules/visibility/los_presenter.dm'), '/datum/los_presenter/proc/hidden_image(atom/A)')
        turf_branch = body[body.index('if(isturf(A))'):]
        self.assertIn('I.overlays += los_weather_cut()', turf_branch)

    def test_loft_wall_blank_carries_the_cut(self):
        body = proc_body(read('code/modules/multiz/loft_storeys.dm'), '/mob/living/human/proc/loft_wall_sight_update()')
        self.assertIn('blank.overlays += los_weather_cut()', body)


if __name__ == '__main__':
    unittest.main()
