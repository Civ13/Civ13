"""A full sink parks its refill loop; every draw wakes it (native probe: probe.dm)."""
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
CLOSET = (ROOT / 'code/game/objects/structures/watercloset.dm').read_text(encoding='utf-8')

# Every place outside the sink's own fill code that takes water out of a sink.
DRAWS = {
    'code/game/objects/structures/watercloset.dm': 2,  # the proc and one draw
    'code/modules/1713/dug_wells.dm': 3,
    'code/modules/1713/crop_watering.dm': 1,
    'code/modules/1713/firefighting.dm': 1,
    'code/modules/1713/firefighting_water.dm': 1,
    'code/modules/1713/firefighting_pump.dm': 1,
    'code/game/objects/items/stacks/sheets/leather.dm': 2,
}


class SinkRefillPark(unittest.TestCase):
    def test_full_sink_parks(self):
        refill = CLOSET.split('/obj/structure/sink/proc/refill()', 1)[1].split('\n/', 1)[0]
        self.assertRegex(refill, r'if \(volume >= max_volume\)\n\t\trefill_parked = TRUE\n\t\treturn\n\tspawn\(60\)')
        self.assertIn('refill_parked = TRUE // the pipes fill it', refill)

    def test_draws_wake(self):
        for path, count in DRAWS.items():
            with self.subTest(path=path):
                self.assertEqual((ROOT / path).read_text(encoding='utf-8').count('sink_wake()'), count)


if __name__ == '__main__':
    unittest.main()
