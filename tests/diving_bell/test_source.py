"""Diving bells, air pumps and air hoses: source contract checks.

    python3 tests/diving_bell/test_source.py
Native probe: python3 tests/ecology_spawning/run_linux.py . tests/diving_bell/probe.dm
"""
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
FREE = 'code/modules/1713/machinery/modular_vehicles/ships/free_diving.dm'


def read(path):
    return (ROOT / path).read_text(encoding='utf-8')


class DivingBellSource(unittest.TestCase):
    def test_included_after_free_diving(self):
        self.assertIn('free_diving.dm"\n#include "code\\modules\\1713\\diving_bell.dm"', read('civ13.dme'))

    def test_gates(self):
        nodes = read('code/modules/research_tree/research_node.dm')
        for needle in ('"/obj/structure/diving_bell" = "wagons_ships"',
                       '"/obj/structure/diving_air_pump" = "naval_mines"',
                       '"/obj/item/pressure_tank/air_hose" = "naval_mines"',
                       '"/obj/item/clothing/suit/pressure_suit/diving" = "naval_mines"',
                       '"/obj/item/clothing/head/pressure_helmet/diving" = "naval_mines"',
                       '"/obj/item/pressure_tank/diving" = "submarines"'):
            self.assertIn(needle, nodes)

    def test_free_diving_hooks(self):
        free = read(FREE)
        limit = free.split('/mob/living/human/proc/free_dive_zone_limit()', 1)[1].split('\n/', 1)[0]
        self.assertIn('diving_bell_near(get_turf(src), storey_of(src))', limit)
        tick = free.split('/mob/living/human/proc/free_dive_tick(', 1)[1].split('\n/', 1)[0]
        self.assertIn('diving_bell_at(T, storey_of(src))', tick)
        self.assertLess(tick.index('diving_bell_at(T, storey_of(src))'), tick.index('swim_breath = max(0, swim_breath - 1)'))

    def test_lazy_list_and_unsaved_couplings(self):
        text = read('code/modules/1713/diving_bell.dm')
        self.assertIn('var/global/list/diving_bells //', text)
        self.assertIn('var/tmp/obj/structure/diving_air_pump/pump', text)
        self.assertIn('var/tmp/list/hoses', text)

    def test_sprites_have_their_generator(self):
        self.assertTrue((ROOT / 'icons/obj/diving_bell.dmi').exists())
        self.assertTrue((ROOT / 'tests/sprites/create_diving_bell.py').exists())


if __name__ == '__main__':
    unittest.main()
