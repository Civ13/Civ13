"""Offline contracts; the native carrier probe is separate."""
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]
depth = (ROOT / 'code/modules/naval/hull_depth.dm').read_text()
ledger = (ROOT / 'code/modules/naval/hull_ledger.dm').read_text()


class HullDepth(unittest.TestCase):
    def test_foundering_goes_down_the_water_storeys(self):
        step = depth.split('/datum/hull_ledger/proc/step_hull_depth()', 1)[1].split('\n/', 1)[0]
        self.assertIn('if (dive_storey)\n\t\treturn sea_step_sunk()', step)
        self.assertIn('if (rising && is_liquid_water(at))', step)
        self.assertIn('if (!rising && sea_storey_founder())', step)
        self.assertNotIn('multiz_level_below', depth)
        self.assertIn('return !!sea_dived_ledger_at(T)', depth)

    def test_same_hull_persists_and_requires_repair_to_refloat(self):
        self.assertIn('!holes && fill() < 0.40', depth)
        self.assertIn('persistence_save_active()', depth)
        self.assertNotIn('qdel(', depth)
        self.assertIn('"depth_disabled" = depth_disabled', ledger)
        self.assertIn('depth_disabled = state["depth_disabled"]', ledger)
        sink = ledger.split('/datum/hull_ledger/proc/sink(', 1)[1].split('// ---- The step', 1)[0]
        self.assertNotIn('decommission()', sink)
        self.assertIn('T.crossing_hold_current()', sink)

    def test_a_sunk_deck_drowns_without_gear(self):
        drowning = (ROOT / 'code/game/mob/living/carbon/human/human_helpers.dm').read_text()
        self.assertIn('(on_sunken_deck || sea_storey_under(src)) && !free_diving && !seabed_diving_rating()', drowning)
        self.assertIn('if (exposed_seabed && !seabed_diving_rating())', drowning)
        self.assertIn('var/datum/craft/C = craft_holding(T)', depth)
