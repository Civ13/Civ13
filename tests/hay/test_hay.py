"""Offline source contracts for hay. Gameplay behaviour is covered by the
native probe: python3 tests/ecology_spawning/run_linux.py . tests/hay/probe.dm
"""
from pathlib import Path
import re
import struct
import unittest
import zlib

ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / 'code/modules/1713/hay.dm'
ICON = ROOT / 'icons/obj/hay.dmi'


def dmi_states(path):
    data = path.read_bytes()
    pos = 8
    while pos < len(data):
        length, kind = struct.unpack('>I4s', data[pos:pos + 8])
        chunk = data[pos + 8:pos + 8 + length]
        pos += 12 + length
        if kind == b'zTXt' and chunk.startswith(b'Description\0'):
            text = zlib.decompress(chunk[len(b'Description\0') + 1:]).decode('utf-8')
            return set(re.findall(r'state = "([^"]*)"', text))
    return set()


class HaySourceTests(unittest.TestCase):
    def setUp(self):
        self.source = SOURCE.read_text(encoding='utf-8')

    def test_included_after_animal_code(self):
        dme = (ROOT / 'civ13.dme').read_text(encoding='utf-8').splitlines()
        hay = dme.index('#include "code\\modules\\1713\\hay.dm"')
        # The simple_animal and floor overrides chain to the originals with ..().
        for original in ('code\\game\\mob\\living\\simple_animal\\simple_animal.dm',
                         'code\\game\\turfs\\floor_attackby.dm'):
            self.assertLess(dme.index('#include "%s"' % original), hay)

    def test_every_icon_state_exists(self):
        states = dmi_states(ICON)
        used = set(re.findall(r'"(drying_grass(?:_half)?|hay_bale(?:_half)?|hay)"', self.source))
        self.assertEqual(used, {'hay', 'drying_grass', 'drying_grass_half', 'hay_bale', 'hay_bale_half'})
        self.assertLessEqual(used, states)

    def test_overrides_fall_through(self):
        for proc in ('/turf/floor/attackby', '/mob/living/simple_animal/attackby'):
            start = self.source.index('\n' + proc + '(')
            end = self.source.find('\n/', start + 1)
            self.assertIn('return ..()', self.source[start:end], proc)

    def test_hay_seeking_uses_live_pasture_and_eats_on_arrival(self):
        seek = self.source.split('/mob/living/simple_animal/proc/seek_hay_bale()', 1)[1].split('#undef', 1)[0]
        self.assertIn('F.pasture_ready()', seek)
        self.assertNotIn('locate(/turf/floor/grass)', seek)
        self.assertIn('if (closest_distance <= 1)\n\t\treturn eat_hay_bale(closest)', seek)
        self.assertIntactNearbyFeeding()

    def assertIntactNearbyFeeding(self):
        animal = ROOT / 'code/game/mob/living/simple_animal'
        ai = (animal / 'simple_ai.dm').read_text(encoding='utf-8')
        self.assertRegex(ai, r'herbivore && .*eat_nearby_hay\(\).*seek_hay_bale\(\)')
        buffalo = (animal / 'hostile/buffalo.dm').read_text(encoding='utf-8').split('/mob/living/simple_animal/bison', 1)[0]
        self.assertRegex(buffalo, r'(?m)^\therbivore = (TRUE|1)$')

    def test_drying_requires_actual_precipitation_and_preserves_shelter(self):
        rain = self.source.split('/obj/structure/hay_drying/proc/rained_on()', 1)[1].split('\n/', 1)[0]
        self.assertIn('weather_intensity_at(T) > 0 && !!weather_precip_at(T)', rain)
        self.assertLess(rain.index('A.location != AREA_OUTSIDE'), rain.index('weather_precip_at(T)'))
        self.assertLess(rain.index('locate(/obj/roof)'), rain.index('weather_precip_at(T)'))

    def test_bale_footing_rejects_uncovered_liquid_water_before_spending_hay(self):
        tie = self.source.split('/obj/item/stack/hay/proc/tie_hay_bale(', 1)[1].split('\n/', 1)[0]
        self.assertLess(tie.index('hay_bale_site_clear(T)'), tie.index('hay_bale_site_clear(T, user)'))
        self.assertLess(tie.index('hay_bale_site_clear(T, user)'), tie.index('use(HAY_BALE_SIZE)'))
        site = self.source.split('/proc/hay_bale_site_clear(', 1)[1].split('\n/', 1)[0]
        self.assertIn('if (is_liquid_water(T) && !tile_floor_cover(T))\n\t\treturn FALSE', site)
        self.assertIn('!tile_has_floor(T)', site)

    def test_thatch_uses_roofing_knowledge_and_callback_epoch_is_runtime(self):
        self.assertIn('crafting_recipe_allowed(user, "/obj/item/weapon/roofbuilder/leaves")', self.source)
        self.assertIn('var/tmp/drying_epoch', self.source)
        self.assertIn('return key == "drying_epoch" || ..()', self.source)

    def test_empty_recipe_menu_explains_both_costs_before_the_picker(self):
        use = self.source.split('/obj/item/stack/hay/attack_self(mob/user)', 1)[1].split('\n/', 1)[0]
        refusal = use.split('if (amount < min(HAY_BALE_SIZE, HAY_THATCH_COST))', 1)[1].split('var/bale_choice', 1)[0]
        self.assertIn('[HAY_THATCH_COST] hay for thatch roofing or [HAY_BALE_SIZE] hay for a bale.', refusal)
        self.assertIn('\n\t\treturn\n', refusal)


if __name__ == '__main__':
    unittest.main()
