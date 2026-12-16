"""Rock storeys: offline seam checks.

The native probe (probe.dm, run.py) checks the behaviour in a real build.
These checks keep the hooks in place.
"""
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[2]


def read(path):
    return (ROOT / path).read_text(encoding='utf-8')


ROCK = read('code/modules/multiz/storey_rock.dm')
CELLARS = read('code/modules/multiz/storey_cellars.dm')
LOFT = read('code/modules/multiz/loft_storeys.dm')
ROUTES = read('code/modules/multiz/storey_routes.dm')
ORES = read('code/modules/multiz/underground_ores.dm')
RESOURCES = read('code/modules/provinces/continent_resources.dm')
MINING = read('code/game/turfs/floor_attackby.dm')
SIGHT = read('code/modules/multiz/storey_rock_sight.dm')
LIGHTS = read('code/modules/lighting/lighting_source.dm')


class RockStoreySources(unittest.TestCase):
    def test_included_after_cellars(self):
        dme = read('civ13.dme')
        self.assertLess(dme.index('multiz\\storey_cellars.dm'), dme.index('multiz\\storey_rock.dm'))
        self.assertIn('#define ROCK_STOREY_TOP -3', read('code/__defines/turfs.dm'))

    def test_local_defines_undone(self):
        for name in re.findall(r'^#define (\w+)', ROCK, re.M):
            self.assertIn(f'#undef {name}', ROCK)
        self.assertNotIn('sleep(', ROCK)
        self.assertNotIn('spawn(', ROCK)

    def test_rock_never_stored_until_dug(self):
        # Faces come only from rock_faces_around, which runs when a tile opens
        # and, after a load, round each dug tile (rock_faces_restore).
        self.assertEqual(ROCK.count('rock_faces_around('), 3)
        self.assertIn('rock_faces_around(L.loc, L.storey)', ROCK.split('/proc/rock_faces_restore(z)', 1)[1])
        self.assertIn('rock_faces_around(T, storey)\n\t// New faces round the gallery', ROCK)
        self.assertIn('md5("[dug_underground_seed()]:rock:[storey]:[x]:[y]")', ROCK)

    def test_faces_never_opaque_and_on_their_storey(self):
        body = ROCK.split('/obj/structure/rock_face\n', 1)[1].split('\n\n', 1)[0]
        self.assertIn('opacity = FALSE', body)
        self.assertIn('F.storey_fitting_put(storey)', ROCK)

    def test_vein_odds_follow_mining(self):
        # The vein table mirrors mining_proc's ore chances; change both together.
        for line in ('var/iron_chance = map.ordinal_age >= 1 ? 32 : 0',
                     'var/zinc_chance = map.ordinal_age >= 1 ? 6 : 0',
                     'var/fuel_chance = map.ordinal_age >= 2 && map.ID != MAP_ANTARCTICA ? 3 : 0'):
            self.assertIn(line, MINING)
            self.assertIn(line, ROCK)
        self.assertIn('/proc/continent_ore_factor(resource, turf/T = null, depth = null)', RESOURCES)
        self.assertIn('underground_ore_factor(resource, T, depth)', RESOURCES)
        self.assertIn('/proc/underground_ore_factor(resource, turf/T, depth = null)', ORES)

    def test_cellars_stop_at_the_rock(self):
        body = CELLARS.split('/proc/storey_cellar_dig_refusal(turf/T, storey)\n', 1)[1].split('\n/', 1)[0]
        self.assertIn('if (rock_storey(storey))', body)
        self.assertIn('if (rock_storey(user.loft_floor.storey))', CELLARS)

    def test_sight_and_routes(self):
        self.assertIn('if (rock ? !((hi ? (T.rock_dug_hi | T.rock_face_hi) : (T.rock_dug_lo | T.rock_face_lo)) & mask) : !loft_at(T, storey))', LOFT)
        self.assertIn('return rock_floor_near(z, minx, maxx, miny, maxy)', ROUTES)
        self.assertIn('LAZYDISTINCTADD(loft_pieces, rock_floor_marker)', ROCK)
        self.assertIn('LAZYREMOVE(loft_pieces, rock_floor_marker)', ROCK)

    def test_dark_included_and_hooked(self):
        dme = read('civ13.dme')
        self.assertIn('#include "code\\modules\\multiz\\storey_rock.dm"\n#include "code\\modules\\multiz\\storey_rock_index.dm"\n#include "code\\modules\\multiz\\storey_rock_sight.dm"\n', dme)
        update = LOFT.split('/mob/living/human/proc/loft_wall_sight_update()\n', 1)[1].split('\n/', 1)[0]
        self.assertTrue(update.startswith('\trock_storey_sight_update()'))
        check = LOFT.split('/mob/living/human/proc/loft_check()\n', 1)[1].split('\n/', 1)[0]
        gone = check.split('if (!loft_floor)\n', 1)[1].split('\n\t\treturn\n', 1)[0]
        self.assertIn('rock_storey_sight_update()', gone)
        self.assertEqual(LOFT.count('rock_storey_sight_update()'), 2)

    def test_dark_local_defines_undone(self):
        names = re.findall(r'^#define (\w+)', SIGHT, re.M)
        self.assertIn('ROCK_DARK_LAYER', names)
        for name in names:
            self.assertIn(f'#undef {name}', SIGHT)
        self.assertNotIn('sleep(', SIGHT)
        self.assertNotIn('spawn(', SIGHT)
        self.assertNotIn('var/global', SIGHT)
        self.assertNotIn('\u2014', SIGHT)

    def test_dark_drawn_over_roofs_for_one_client(self):
        self.assertIn('#define ROCK_DARK_LAYER 12\n', SIGHT)
        self.assertIn('layer=11.1', read('code/game/objects/roof_stuff.dm'))
        update = SIGHT.split('/mob/living/human/proc/rock_storey_sight_update()\n', 1)[1].split('\n/', 1)[0]
        self.assertIn("image('icons/effects/effects.dmi', T, \"white\", ROCK_DARK_LAYER)", update)
        self.assertIn('dark.plane = STOREY_DARK_PLANE', update)
        # Never clicked: a picture on a tile takes the tile's clicks (tests/storey_underground_clicks).
        self.assertIn('/obj/screen/plane_master/storey_dark\n\tname = "storey dark plane master"\n\tplane = STOREY_DARK_PLANE\n\tmouse_opacity = 0\n', SIGHT)
        self.assertIn('dark.mouse_opacity = 0', update)
        self.assertIn('client.images += dark', update)
        # Still cheap: nothing is worked out again inside the refresh, nor while the lights and rock stand.
        self.assertIn('if (key == rock_dark_key && world.time < rock_dark_keyed_at + ROCK_SIGHT_REFRESH)\n\t\treturn', update)
        self.assertIn('if (made_from == rock_dark_made_from && rock_dark_images)', update)
        self.assertIn('[epochs]', update)
        self.assertIn('rock_sight_epochs_text(here.z', update)
        self.assertIn('rock_sight_lights_text(lights)', update)
        for name in ('rock_dark_images', 'rock_dark_client', 'rock_dark_key', 'rock_dark_keyed_at',
                     'rock_dark_made_from', 'rock_weather_hidden', 'rock_roofs_lifted'):
            self.assertRegex(SIGHT, rf'/mob/living/human/var/tmp/(\S+/)*{name} = ')

    def test_dark_only_from_the_storeys_own_lights(self):
        lights = SIGHT.split('/proc/rock_sight_lights(turf/here, storey, reach)\n', 1)[1].split('\n/', 1)[0]
        self.assertIn('rock_light_cells["[here.z]:[cx]:[cy]"]', lights)
        self.assertIn('if (storey_of(A) != storey)', lights)
        self.assertNotIn('range(', lights)
        alpha = SIGHT.split('/proc/rock_dark_alpha(turf/T, turf/here, storey, list/lights, hi = null, mask = null)\n', 1)[1].split('\n/', 1)[0]
        self.assertIn('if (T != here && !((hi ? (T.rock_dug_hi | T.rock_face_hi) : (T.rock_dug_lo | T.rock_face_lo)) & mask))\n\t\treturn 255', alpha)
        self.assertIn('!rock_light_reaches(at, T, storey, hi, mask)', SIGHT)

    def test_weather_hidden_and_given_back(self):
        hide = SIGHT.split('/mob/living/human/proc/rock_weather_hide()\n', 1)[1].split('\n/', 1)[0]
        self.assertIn('hud_used.plane_masters["[LIGHTING_PLANE]"]', hide)
        self.assertIn('#if LIGHTING_COMPOSITION_V2', hide)
        self.assertIn('R.plane == ROOT_WEATHER_PLANE', hide)
        show = SIGHT.split('/mob/living/human/proc/rock_weather_show()\n', 1)[1].split('\n/', 1)[0]
        self.assertIn('S.alpha = 255', show)
        clear = SIGHT.split('/mob/living/human/proc/rock_storey_sight_clear()\n', 1)[1].split('\n#undef', 1)[0]
        for line in ('held_by.images -= rock_dark_images[T]', 'rock_weather_show()', 'rock_roof_give_back(I)'):
            self.assertIn(line, clear)
        # The root tree scene reads the weather plane master but never checks its alpha.
        presenter = read('code/modules/visibility/root_tree_presenter.dm')
        admitted = presenter.split('/datum/root_tree_presenter/proc/planes_admitted()\n', 1)[1].split('\n/', 1)[0]
        self.assertNotIn('W.alpha', presenter)
        self.assertNotIn('weather', admitted)

    def test_rock_lamps_keep_their_reach(self):
        self.assertIn('\tif (light_storey < 0 && !rock_storey(light_storey))\n\t\tstorey_light_cut()', LIGHTS)
        self.assertEqual(LIGHTS.count('storey_light_cut()'), 2)

    def test_ground_temperature_hooks(self):
        cellars = read('code/modules/1713/cool_cellars.dm')
        self.assertIn('if (ground_storey_of(A))', cellars)
        self.assertIn('return ground_storey_temperature(', cellars)
        self.assertIn('!floor.earth_bound', cellars)
        self.assertIn('/proc/climate_annual_mean(climate)', read('code/modules/1713/climate_normals.dm'))
        self.assertIn('loc_temp = cool_cellar_temperature(loc_temp, A)', read('code/modules/1713/weather.dm'))

    def test_caverns_open_when_reached(self):
        caverns = read('code/modules/multiz/storey_rock_caverns.dm')
        self.assertIn('if (!rock_cavern_opening && rock_cavern_open(N, storey))', ROCK)
        self.assertIn('rock_cavern_opened = 0\n\trock_storey_open(T, storey)', ROCK)
        self.assertIn('#include "code\\modules\\multiz\\storey_rock_caverns.dm"', read('civ13.dme'))
        self.assertIn('return isnull(rock_storey_dig_refusal(T, storey))', caverns)
        self.assertIn('/obj/map_metadata/var/rock_caverns = TRUE', caverns)

    def test_flooded_passages(self):
        floods = read('code/modules/multiz/storey_rock_floods.dm')
        caverns = read('code/modules/multiz/storey_rock_caverns.dm')
        self.assertIn('#include "code\\modules\\multiz\\storey_rock_floods.dm"', read('civ13.dme'))
        self.assertIn('rock_flood_lay(T, storey, rock_cavern_passage, rock_cavern_flood_share)', caverns)
        self.assertIn('var/flooded = rock_flood_share(T, storey)', read('code/modules/multiz/storey_water.dm'))
        self.assertIn('rock_flood_share(get_turf(H), storey) >= STOREY_WATER_WET', ROCK)
        self.assertIn('rock_flood_seeps(get_turf(src), storey_fitting)', ROCK)
        # Runtime registry stays lazy: no eager global list.
        self.assertIn('var/global/list/rock_flood_passages\n', floods)
        self.assertIn('LAZYINITLIST(rock_flood_passages)', floods)
        for define in ('ROCK_FLOOD_NOISE', 'ROCK_FLOOD_TILE', 'ROCK_FLOOD_MINUTE', 'ROCK_FLOOD_LIFT_LEVER', 'ROCK_FLOOD_LIFT_STEAM', 'ROCK_FLOOD_LIFT_SUMP'):
            self.assertIn('#undef ' + define, floods)


    def test_gas_in_the_rock(self):
        gas = read('code/modules/multiz/storey_rock_gas.dm')
        damp = read('code/modules/1713/mine_damp.dm')
        self.assertIn('#include "code\\modules\\multiz\\storey_rock_gas.dm"', read('civ13.dme'))
        self.assertIn('rock_gas_release(T, storey, H, held == "coal") // storey_rock_gas.dm', ROCK)
        self.assertIn('rock_gas_cell(get_turf(src), storey_fitting)', ROCK)
        # Damp on a storey never shakes the land above.
        self.assertIn('rock_gas_blast(T, blast_storey)', damp)
        self.assertIn('if (D.z != T.z || D.storey != storey)', damp)
        self.assertIn('if (storey_of(A) != storey)', damp)
        for define in ('ROCK_GAS_NOISE', 'ROCK_GAS_NOISE_SHALLOW', 'ROCK_GAS_CAP_JITTER', 'ROCK_GAS_SPREAD', 'ROCK_GAS_BLAST_REACH'):
            self.assertIn('#undef ' + define, gas)


if __name__ == '__main__':
    unittest.main()
