"""Source contracts for mine damps (firedamp, blackdamp) and mine safety gear."""
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[2]
SRC = (ROOT / 'code/modules/1713/mine_damp.dm').read_text(encoding='utf-8')
MINING = (ROOT / 'code/game/turfs/floor_attackby.dm').read_text(encoding='utf-8')
NODES = (ROOT / 'code/modules/research_tree/research_node.dm').read_text(encoding='utf-8')
RECIPES = (ROOT / 'config/crafting/material_recipes_global.txt').read_text(encoding='utf-8')
DME = (ROOT / 'civ13.dme').read_text(encoding='utf-8')

GATES = {
    '/obj/item/flashlight/lantern/safety': 'blast_furnaces',
    '/obj/item/canary_cage': 'deep_quarrying',
    '/obj/structure/mine_fan': 'steam_power',
}


def body(head):
    return SRC.split(head, 1)[1].split('\n/', 1)[0]


class MineDampTest(unittest.TestCase):
    def test_mining_calls_the_hook_only_below_ground(self):
        proc = MINING.split('/turf/proc/mining_proc(', 1)[1].split('\n/', 1)[0]
        self.assertIn('mining_damp(H, area_above || istype(map, /obj/map_metadata/nomads/mine), found_coal)', proc)
        self.assertIn('found_coal = TRUE', proc)
        hook = body('/turf/proc/mining_damp(')
        self.assertIn('if (!underground || !map || map.ordinal_age < DAMP_MIN_AGE)', hook)
        self.assertIn('mine_damp_fan_near(src)', hook)

    def test_damp_is_never_saved_and_expires(self):
        effect = body('/obj/effect/mine_damp\n')
        self.assertIn('should_save = FALSE', effect)
        self.assertIn('var/tmp/expires', effect)
        self.assertIn('world.time >= expires', body('/obj/effect/mine_damp/process('))
        self.assertIn('LAZYREMOVE(mine_damps, src)', body('/obj/effect/mine_damp/Destroy('))

    def test_firedamp_needs_an_open_flame_and_the_safety_lamp_is_not_one(self):
        self.assertIn('isflamesource(H.l_hand) || isflamesource(H.r_hand)', body('/obj/effect/mine_damp/proc/flame_here('))
        self.assertIn('open_flame = FALSE', body('/obj/item/flashlight/lantern/safety\n'))

    def test_safety_lamp_warns_when_damp_distance_is_zero(self):
        lamp = body('/obj/item/flashlight/lantern/safety/process(')
        self.assertIn('if (!isnull(near["firedamp"]))', lamp)
        self.assertIn('else if (!isnull(near["blackdamp"]))', lamp)

    def test_blackdamp_spares_gas_masks(self):
        self.assertIn('istype(H.wear_mask, /obj/item/clothing/mask/gas)', body('/obj/effect/mine_damp/process('))

    def test_gear_is_gated_and_craftable(self):
        for path, node in GATES.items():
            self.assertIn(f'"{path}" = "{node}"', NODES)
            self.assertRegex(RECIPES, rf'(?m)^RECIPE: [^,]+,[^,]+,{re.escape(path)},')

    def test_fan_needs_bolting(self):
        self.assertIn('if (!anchored', body('/obj/structure/mine_fan/process('))
        self.assertIn('toggle_anchor(user)', body('/obj/structure/mine_fan/attackby('))

    def test_globals_lazy_and_defines_undone(self):
        self.assertIn('var/global/list/mine_damps = null', SRC)
        self.assertIn('var/global/list/mine_fans = null', SRC)
        self.assertIn('#include "code\\modules\\1713\\mine_damp.dm"', DME)
        for name in set(re.findall(r'(?m)^#define (\w+)', SRC)):
            self.assertIn(f'#undef {name}', SRC)


if __name__ == '__main__':
    unittest.main()
