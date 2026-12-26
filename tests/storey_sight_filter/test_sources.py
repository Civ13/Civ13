"""Source checks for what each viewer sees of other storeys (storey_sight_filter.dm).

The behaviour is checked natively by tests/storey_sight_filter/run.py (needs the pinned compiler).
"""
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]


def read(path):
    return (ROOT / path).read_text(encoding='utf-8')


FILTER = read('code/modules/multiz/storey_sight_filter.dm')
LOFT = read('code/modules/multiz/loft_storeys.dm')
GHOST = read('code/game/mob/observer/ghost/ghost.dm')
TREES = read('code/modules/visibility/root_tree_presenter.dm')
DME = read('civ13.dme')


class StoreySightFilterSources(unittest.TestCase):
    def test_included(self):
        self.assertIn('#include "code\\modules\\multiz\\storey_sight_filter.dm"', DME)

    def test_humans_and_ghosts_use_the_filter(self):
        self.assertIn('storey_view_hidden(src, here, storey, earth_bound', LOFT)
        self.assertIn('ghost_storey_sight_update()', GHOST)
        self.assertEqual(GHOST.count('ghost_storey_sight_update()'), 2)

    def test_blanks_take_no_clicks(self):
        self.assertIn('loft_sight_blank(A)', FILTER)
        self.assertIn('blank.mouse_opacity = 0', LOFT)

    def test_ground_hidden_underground_except_cellar_windows(self):
        self.assertIn('cellar_window_seen_turfs(centre, view_storey, radius, radius)', FILTER)
        self.assertIn('if (!through || !through[T])', FILTER)

    def test_who_comes_up_is_shown_at_once(self):
        # Without a client nobody has blanks to take away, so the probe cannot see this one.
        self.assertIn('H.loft_under_blanks -= A', FILTER)
        self.assertIn('C.creature_depth_refresh()', FILTER)
        self.assertEqual(LOFT.count('storey_sight_arrived('), 2)
        self.assertEqual(read('code/modules/multiz/storey_npcs.dm').count('storey_sight_arrived(src)'), 3)

    def test_a_tilted_look_settles_what_is_cut_away_first(self):
        # What stands on a gallery is shown or hidden with it, so the look goes over the things only after that.
        look = read('core/core/modules/free_view/free_view.dm').split('/datum/free_view/proc/look_over(')[1].split('\n/')[0]
        self.assertLess(look.index('look_cut(tiles, bearing)'), look.index('others = other_pictures()'))
        self.assertLess(look.index('others = other_pictures()'), look.index('for (var/atom/A as anything in here)'))

    def test_trees_left_out_of_root_scene(self):
        self.assertIn('owner.mob.storey_sight_blanked(T)', TREES)

    def test_ghost_storey_verbs(self):
        self.assertIn('set name = "Storey Up"', FILTER)
        self.assertIn('set name = "Storey Down"', FILTER)

    def test_observer_arrows_keys_and_move_verbs_share_the_flow(self):
        movement = read('code/modules/multiz/movement.dm')
        self.assertIn('ghost_updown(UP)', movement)
        self.assertIn('ghost_updown(DOWN)', movement)
        self.assertIn('set name = "go-up"', FILTER)
        self.assertIn('set name = "go-down"', FILTER)
        self.assertIn('G.ghost_updown(direction)', FILTER)
        self.assertIn('ghost_updown_buttons_refresh()', GHOST)

    def test_login_forgets_the_pictures_it_emptied(self):
        login = read('code/game/mob/login.dm')
        images = read('code/game/mob/login_images.dm')
        self.assertLess(login.index('client.images = null'), login.index('client.login_images_reset()'))
        self.assertLess(login.index('client.login_images_reset()'), login.index('\tlogin_images_lost()'))
        for kept in ('weather_chunk_shown', 'weather_tornado_shown', 'creature_depth_shown', 'item_pile_images'):
            self.assertIn(f'\t{kept} = null\n', images)
        for clear in ('loft_wall_sight_clear()', 'loft_under_sight_clear()', 'rock_storey_sight_clear()',
                      'storey_dug_water_clear()', 'below_deck_sight_clear(src)', 'roofs_client = null'):
            self.assertIn(clear, images)

    def test_hiding_follows_the_scope(self):
        for path in ('code/modules/multiz/loft_storeys.dm', 'code/modules/multiz/storey_rock_sight.dm',
                     'code/modules/multiz/storey_dug_water.dm'):
            self.assertIn('loft_sight_half(client.view, client.pixel_x, client.pixel_y)', read(path))
        self.assertIn('loft_sight_half(C.view, C.pixel_x, C.pixel_y)', read('code/modules/naval/below_deck.dm'))

    def test_dizziness_ending_leaves_a_scope_alone(self):
        sway = read('code/game/mob/animations.dm').split('/mob/living/proc/dizzy_process()\n', 1)[1].split('\n/', 1)[0]
        self.assertIn('if (client && !dizzycheck)\n\t\tclient.pixel_x = 0', sway)

    def test_periscope_sees_the_surface(self):
        sub = (ROOT / 'code/modules/1713/machinery/modular_vehicles/ships/submarine.dm').read_text(encoding='utf-8')
        # Raising it, keeping it up under way and lowering it each set what the watcher sees.
        self.assertEqual(sub.count('periscope_sight(user, view)'), 1)
        self.assertEqual(sub.count('periscope_sight(M, view)'), 1)
        self.assertEqual(sub.count('periscope_sight(user, null)'), 1)


if __name__ == '__main__':
    unittest.main()
