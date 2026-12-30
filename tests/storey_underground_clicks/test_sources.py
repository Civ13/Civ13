"""Source checks for clicking down in a cellar or the rock.

The behaviour is checked natively by tests/storey_underground_clicks/run.py (needs the pinned compiler).
"""
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]


def read(path):
    return (ROOT / path).read_text(encoding='utf-8')


SIGHT = read('code/modules/multiz/storey_rock_sight.dm')
PLANES = read('code/__defines/_planes+layers.dm')
LOFT = read('code/modules/multiz/loft_storeys.dm')
CELLARS = read('code/modules/multiz/storey_cellars.dm')
ROOFS = read('code/game/mob/living/carbon/human/human_helpers.dm')


def proc_body(text, header):
    return text.split(header, 1)[1].split('\n/', 1)[0]


class UndergroundClickSources(unittest.TestCase):
    def test_rock_dark_on_an_unclickable_plane(self):
        # BYOND gives an image the mouse_opacity of the atom it is on, so the
        # dark on each tile took every click in a gallery while on the game plane.
        self.assertIn('#define STOREY_DARK_PLANE 11\n', PLANES)
        self.assertIn('/obj/screen/plane_master/storey_dark\n\tname = "storey dark plane master"\n\tplane = STOREY_DARK_PLANE\n\tmouse_opacity = 0\n', SIGHT)
        update = proc_body(SIGHT, '/mob/living/human/proc/rock_storey_sight_update()\n')
        self.assertIn('dark.plane = STOREY_DARK_PLANE', update)
        self.assertNotIn('GAME_PLANE', update)

    def test_earth_click_answered_before_out_of_reach(self):
        refused = proc_body(LOFT, '/proc/loft_reach_refused(mob/user, atom/A)\n')
        self.assertLess(refused.index('storey_earth_click(user, A)'), refused.index('reach_out_text'))
        click = proc_body(CELLARS, '/proc/storey_earth_click(mob/living/human/user, atom/A)\n')
        self.assertIn('if (loft_at(T, storey))\n\t\treturn FALSE', click)
        self.assertIn('istype(W, /obj/item/weapon/material/shovel) && !rock_storey(storey) && get_dist(user, T) == 1', click)
        self.assertIn('storey_dig_cellar_wider(user)', click)
        self.assertIn('user.loft_floor.edge_text', click)

    def test_no_roofs_underground(self):
        roofs = proc_body(ROOFS, '/mob/living/human/proc/process_static_roofs()\n')
        self.assertIn('if (loft_floor && (loft_floor.earth_bound || loft_floor.storey < 0))\n\t\troofs_underground = TRUE\n\t\tsync_static_roofs(client, client.images, TRUE, null)\n\t\treturn', roofs)
        self.assertIn('if (roofs_underground)\n\t\troofs_underground = FALSE\n\t\troofs_removed = TRUE', roofs)
        self.assertIn('key == "roofs_underground"', ROOFS)
        sync = proc_body(ROOFS, '/mob/living/human/proc/sync_static_roofs(viewer, list/images, inside, turf/where)\n')
        # Every step and Life tick underground costs a length check, not a pass over every roof.
        self.assertIn('if (!roofs_hidden_cover && length(roofs_hidden) == length(roofs_list))\n\t\t\t\treturn', sync)

    def test_no_faint_picture_from_under_the_ground(self):
        ghost = proc_body(LOFT, '/obj/structure/loft/proc/loft_ghost_show()\n')
        self.assertIn('if (storey < 0)\n\t\tif (ghost)\n\t\t\tqdel(ghost)', ghost)
        self.assertIn('under.loft_ghost_show()', read('code/modules/multiz/storey_building.dm'))

    def test_ground_walls_do_not_blind_the_cellar(self):
        los = read('code/modules/visibility/los_context.dm')
        self.assertIn('/proc/los_body_underground(mob/body)\n\treturn body && body.loft_floor && !QDELETED(body.loft_floor) && body.loft_floor.earth_bound', los)
        capture = proc_body(los, '/datum/los_context/proc/capture(presentation = FALSE, atom/focus = null)\n')
        self.assertIn('S.underground = los_body_underground(body)', capture)
        self.assertIn('if (!S.underground)\n\t\tterrain = los_terrain_for(', capture)
        self.assertIn('if (S.underground)\n\t\thigh_x = low_x - 1', capture)
        own = proc_body(los, '/proc/los_turf_blocks_own_sight(mob/body)\n')
        self.assertIn('if (los_body_underground(body))\n\t\treturn FALSE', own)
        terrain = read('code/modules/visibility/los_terrain.dm')
        see_over = proc_body(terrain, '/proc/los_snapshot_see_over(datum/los_snapshot/S)\n')
        self.assertIn('if (S.underground || S.over_ground)\n\t\tS.see_over = TRUE', see_over)


if __name__ == '__main__':
    unittest.main()
