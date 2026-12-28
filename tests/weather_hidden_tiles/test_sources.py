"""Weather stays off tiles the viewer cannot see: offline checks.

A tile hidden by line of sight (los_presenter.dm) or by a loft wall
(loft_storeys.dm) is blanked with a black image on its own plane. Weather is
drawn on the lighting plane, above that, so each blank also carries a piece
of the weather roof mask, which the lighting plane master cuts away.

The 2.5D view draws the weather on the ground instead, so there the black lies
over the weather and the roofs over both.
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

    def test_the_mask_is_made_solid_before_it_is_read(self):
        # The client reads a render target before the plane master's own colour is laid on it.
        text = read('code/modules/1713/weather_chunks.dm')
        master = text[text.index('/obj/screen/plane_master/weather_roof_mask\n'):text.index('/area/proc/weather_roof_mask()')]
        self.assertIn('filters += filter(type = "color", color = list(1,0,0,0, 0,1,0,0, 0,0,1,0, 0,0,0,255, 0,0,0,0))', master)
        self.assertNotRegex(master, r'\n\tcolor = ')

    def test_the_tilted_view_lays_the_black_over_the_weather(self):
        layers = {name: float(value) for name, value in re.findall(r'#define (GROUND_\w+_LAYER) ([\d.]+)', read('code/__defines/_planes+layers.dm'))}
        self.assertLess(layers['GROUND_SHADOW_LAYER'], layers['GROUND_WEATHER_LAYER'])
        self.assertLess(layers['GROUND_WEATHER_LAYER'], layers['GROUND_UNSEEN_LAYER'])
        self.assertLess(layers['GROUND_UNSEEN_LAYER'], 11.1) # the roofs
        for path, signature in (
            ('code/modules/visibility/los_presenter.dm', '/datum/los_presenter/proc/lay_black(image/I, atom/A)'),
            ('code/modules/multiz/loft_storeys.dm', '/mob/living/human/proc/loft_wall_sight_update()'),
        ):
            body = proc_body(read(path), signature)
            black = body[body.index('weather_on_ground()'):]
            self.assertIn('.plane = GAME_PLANE', black)
            self.assertIn('.layer = GROUND_UNSEEN_LAYER', black)

    def test_an_area_is_drawn_where_its_layer_says(self):
        # The client adds a layer for every 8,192 rows to what an area wears.
        core = read('core/core/modules/free_view/free_view.dm')
        self.assertIn('(T.y * 32 + T.x) / 262144', proc_body(core, '/proc/free_view_area_lift(turf/T)'))
        self.assertIn('weather_layer - free_view_area_lift(centre)', core)


if __name__ == '__main__':
    unittest.main()
