"""Storeys seen from outside: offline seam checks.

The native probe (probe.dm, run.py) checks the behaviour in a real build.
These checks keep the hooks in place.
"""
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]


def read(path):
    return (ROOT / path).read_text(encoding='utf-8')


EXTERIOR = read('code/modules/multiz/storey_exterior.dm')
LOFT = read('code/modules/multiz/loft_storeys.dm')
ROOF = read('code/game/objects/roof_stuff.dm')
LIFE = read('code/game/mob/living/life.dm')
HELPERS = read('code/game/mob/living/carbon/human/human_helpers.dm')


class StoreyExteriorSources(unittest.TestCase):
    def test_shadows_are_never_saved_and_lazy(self):
        self.assertIn('should_save = FALSE', EXTERIOR)
        self.assertIn('var/global/list/storey_roof_shadows = null', EXTERIOR)

    def test_refresh_hooks(self):
        self.assertIn('storey_roof_examine(src, user)', ROOF)
        self.assertEqual(ROOF.count('storey_shadow_refresh_around('), 2)
        self.assertEqual(LOFT.count('storey_shadow_refresh(loc)'), 2)

    def test_hill_sight_hooks(self):
        self.assertIn('else if (storey_hill_peek_storey > 0)', LIFE)
        self.assertIn('var/obj/structure/loft/peek = storey_hill_peek_update()', HELPERS)
        self.assertIn('storey = storey_hill_peek_storey', LOFT)
        self.assertIn('if (loft_under_blanks && !storey_hill_peek_storey && !storey_remote_watched)', LOFT)


if __name__ == '__main__':
    unittest.main()
