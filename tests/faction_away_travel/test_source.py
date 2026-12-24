"""Away members who carry freight abroad: source contract checks.

    python3 tests/faction_away_travel/test_source.py
Native probe: python3 tests/ecology_spawning/run_linux.py . tests/faction_away_travel/probe.dm 130
"""
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]


def read(path):
    return (ROOT / path).read_text(encoding='utf-8')


class FactionAwayTravelSource(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.travel = read('code/modules/agent_control/faction_away_travel.dm')

    def test_travel_is_off_until_the_player_chooses_it(self):
        self.assertIn('"away_travel", FALSE)', self.travel)

    def test_they_use_what_a_player_uses(self):
        for shared in ('C.take(H)', 'Q.hand_in_bale(H, I)', 'Q.hand_in_receipt(H)', 'H.region_edge_step('):
            self.assertIn(shared, self.travel)
        for shortcut in ('forceMove(', 'escrow_depart(', 'begin_escrow('):
            self.assertNotIn(shortcut, self.travel)

    def test_a_truck_is_driven_as_a_player_drives_it(self):
        haulage = read('code/modules/agent_control/faction_away_haulage.dm')
        for shared in ('take_the_wheel(', 'drive_over(', 'H.use_by_hand(hold, I)'):
            self.assertIn(shared, haulage)
        for shortcut in ('forceMove(', 'escrow_depart(', 'begin_escrow(', 'ground_edge_cross('):
            self.assertNotIn(shortcut, haulage)
        self.assertIn('answer["away_truck"] = TRUE', read('code/modules/persistence/shard_group.dm'))

    def test_a_ship_is_sailed_as_a_player_sails_her(self):
        sailing = read('code/modules/agent_control/faction_away_sailing.dm')
        for shared in ('voyage_plan_start(', 'C.order_dock(Q)', 'S.handle_sail(body, SAIL_FULL)', 'R.do_climb(body)', 'gangplank_refusal()'):
            self.assertIn(shared, sailing)
        for shortcut in ('forceMove(', 'set_canvas(', 'sea_cross(', 'escrow_depart(', 'begin_escrow(', 'landfall_at = '):
            self.assertNotIn(shortcut, sailing)
        self.assertIn('answer["away_ship"] = TRUE', read('code/modules/persistence/shard_group.dm'))

    def test_a_plane_is_flown_as_a_player_flies_it(self):
        flying = read('code/modules/agent_control/faction_away_flying.dm')
        for shortcut in ('forceMove(', 'air_cross(', 'escrow_depart(', 'begin_escrow(', 'flight_height ='):
            self.assertNotIn(shortcut, flying)
        self.assertIn('answer["away_plane"] = TRUE', read('code/modules/persistence/shard_group.dm'))

    def test_the_trip_is_saved_and_travels(self):
        self.assertIn('/mob/living/human/var/list/away_errand', self.travel)  # saved: not tmp
        record = read('code/modules/persistence/region_travel.dm')
        self.assertEqual(record.count('away_errand_clean('), 2)
        self.assertIn('H.away_errand = P["away_errand"]', record)

    def test_other_lands_are_told_and_the_host_keeps_them_awake(self):
        self.assertIn('answer["away_travel"] = TRUE', read('code/modules/persistence/shard_group.dm'))
        self.assertIn('"away_travellers" = away_travellers()', read('code/modules/persistence/nomads_lifecycle.dm'))
        self.assertIn("world.get('away_travellers')", read('scripts/gaia-host/gaia_host.py'))


if __name__ == '__main__':
    unittest.main()
