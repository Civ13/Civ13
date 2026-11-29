"""Past the map edge, and on cells whose turf has no icon, nothing draws.

Dream Seeker does not clear those pixels between frames, so they kept old
frames and smeared into streaks as the camera moved (a player saw it near a
map edge after climbing down a hole). Every HUD carries one black sheet on
the lowest plane, and every path that puts the plane masters back on a
screen puts the sheet back too.
"""
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[2]


def read(rel):
    return (ROOT / rel).read_text(encoding='utf-8', errors='replace')


def proc_body(text, header):
    start = text.index(header)
    rest = text[start + len(header):]
    end = re.search(r'\n(?=\S)', rest)
    return rest[:end.start()] if end else rest


def planes():
    found = {}
    for name, value in re.findall(r'^#define\s+(\w+_PLANE)\s+(-?\d+)', read('code/__defines/_planes+layers.dm'), re.M):
        found[name] = int(value)
    return found


class VoidBackdrop(unittest.TestCase):
    def setUp(self):
        self.src = read('code/_onclick/hud/void_backdrop.dm')

    def test_included(self):
        self.assertIn('#include "code\\_onclick\\hud\\void_backdrop.dm"', read('civ13.dme'))

    def test_lowest_plane(self):
        found = planes()
        self.assertIn('VOID_BACKDROP_PLANE', found)
        lowest = found.pop('VOID_BACKDROP_PLANE')
        self.assertLess(lowest, min(found.values()))
        self.assertIn('plane = VOID_BACKDROP_PLANE', self.src)

    def test_opaque_black_sheet_past_any_view(self):
        self.assertIn("icon = 'icons/mob/screen/effects.dmi'", self.src)
        self.assertIn('icon_state = "black"', self.src)
        self.assertIn('mouse_opacity = 0', self.src)
        self.assertIn('should_save = FALSE', self.src)
        self.assertNotIn('PLANE_MASTER', self.src)
        scale = re.search(r'matrix\((\d+), 0, 0, 0, (\d+), 0\)', self.src)
        self.assertTrue(scale)
        # 32px * scale must cover far more than any view or zoom in tiles.
        self.assertGreaterEqual(int(scale.group(1)), 100)
        self.assertEqual(scale.group(1), scale.group(2))

    def test_every_hud_shows_it(self):
        hud = read('code/_onclick/hud/hud.dm')
        new = proc_body(hud, '/datum/hud/New(mob/owner)')
        self.assertIn('void_backdrop = new /obj/screen/void_backdrop()', new)
        self.assertIn('mymob.client.screen |= void_backdrop', new)
        destroy = proc_body(hud, '/datum/hud/Destroy()')
        self.assertIn('qdel(void_backdrop)', destroy)

    def test_screen_restores_keep_it(self):
        show = proc_body(read('code/game/mob/living/living_hud.dm'), '/mob/living/proc/show_HUD()')
        self.assertIn('client.screen |= hud_used.void_backdrop', show)
        put_back = proc_body(read('code/modules/admin/verbs/admin_spectate.dm'), '/datum/admin_player_view/proc/put_back(')
        self.assertIn('screen |= ghost.hud_used.void_backdrop', put_back)

    def test_scope_and_agent_view_leave_it_alone(self):
        scope = proc_body(read('code/game/mob/living/carbon/human/human.dm'), '/mob/living/human/proc/handle_ui_visibility()')
        self.assertIn('istype(O, /obj/screen/void_backdrop)', scope)
        self.assertIn('istype(O, /obj/screen/void_backdrop)', read('code/modules/agent_control/agent_view.dm'))


if __name__ == '__main__':
    unittest.main()
