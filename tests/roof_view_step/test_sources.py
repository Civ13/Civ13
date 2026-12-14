"""Roofs show or hide on the step that crosses into or out of a roofed area.

The static roof view used to refresh only from the human's Life(), which the
mob process runs about once a second, so stepping under a roof could leave the
roof drawn over the player for up to a second (longer on a busy tick). Tile
changes now refresh it at once: Move, forceMove and the subtile re-filing to
the centre tile, which can cross into a roofed area without any Entered()
event. Life() keeps the refresh as the fallback for raw loc writes.

Indoors hides only the roof of the building the body stands in (roofs joined
through cardinal neighbours); tests/roof_support_load checks it natively.
"""
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[2]
HUMAN = (ROOT / 'code/game/mob/living/carbon/human/human.dm').read_text(encoding='utf-8')
SUBTILE = (ROOT / 'code/game/mob/living/carbon/human/subtile_movement.dm').read_text(encoding='utf-8')
HELPERS = (ROOT / 'code/game/mob/living/carbon/human/human_helpers.dm').read_text(encoding='utf-8')
LIFE = (ROOT / 'code/game/mob/living/carbon/human/human_life.dm').read_text(encoding='utf-8')


def proc(text, name):
    start = text.index(name)
    end = re.search(r'\n(?=/|#define|\Z)', text[start + 1:])
    return text[start:start + 1 + end.start()] if end else text[start:]


class RoofViewStep(unittest.TestCase):
    def test_move_refreshes_before_early_returns(self):
        body = proc(HUMAN, '/mob/living/human/Move()')
        call = body.index('process_static_roofs()')
        self.assertLess(call, body.index('if (human_subtile_pulse)'))
        self.assertGreater(call, body.index('if (loc != old_location)'))

    def test_force_move_refreshes_after_a_tile_change(self):
        body = proc(HUMAN, '/mob/living/human/forceMove(')
        self.assertGreater(body.index('process_static_roofs()'), body.index('origin == target'))

    def test_centre_refiling_refreshes_on_an_area_change(self):
        body = proc(SUBTILE, '/mob/living/human/proc/human_subtile_anchor()')
        self.assertRegex(body, r'if \(old_loc\.loc != T\.loc\)\n\t\tprocess_static_roofs\(\)')
        self.assertGreater(body.index('process_static_roofs()'), body.index('loc = T'))

    def test_life_keeps_the_fallback(self):
        self.assertIn('\tprocess_static_roofs()\n', LIFE)

    def test_same_building_is_cheap(self):
        body = proc(HELPERS, '/mob/living/human/proc/sync_static_roofs(')
        held = body.index('roof_building_holds(roofs_hidden, where, roofs_hidden_cover)')
        self.assertLess(held, body.index('roof_building_images(where, cover_out = cover)'))
        self.assertIn('\t\t\treturn\n', body[held:])

    def test_indoors_hides_only_its_building(self):
        body = proc(HELPERS, '/mob/living/human/proc/sync_static_roofs(')
        self.assertIn('images |= roofs_hidden', body)
        self.assertIn('images -= want', body)
        self.assertNotIn('images -= roofs_list', body)

    def test_building_joins_through_natural_cover(self):
        roofs = (ROOT / 'code/game/objects/roof_stuff.dm').read_text(encoding='utf-8')
        body = proc(roofs, '/proc/roof_building_images(')
        self.assertIn('roof_natural_cover(N)', body)
        self.assertIn('ROOF_COVER_REACH', body)
        cover = proc(roofs, '/proc/roof_natural_cover(')
        self.assertIn('A.location == AREA_INSIDE', cover)
        self.assertIn('T.density', cover)

if __name__ == '__main__':
    unittest.main()
