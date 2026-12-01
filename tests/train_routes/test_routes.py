"""Offline source contracts for physical route wiring, not native acceptance."""
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]
ROUTES = (ROOT / 'code/modules/persistence/train_routes.dm').read_text()


class RouteContracts(unittest.TestCase):
    def test_advertisements_are_bounded_and_revalidated(self):
        self.assertIn('records.len > TRAIN_ROUTE_STATIONS_MAX', ROUTES)
        self.assertIn('seen[id]', ROUTES)
        self.assertIn('completed && party_train_valid_party(party) && !station_problem()', ROUTES)
        self.assertIn('train_route_station(station_id, party)', ROUTES)

    def test_ids_are_hex_and_no_preview_menu(self):
        self.assertIn('findtext("0123456789abcdef", copytext(id, i, i + 1))', ROUTES)
        # Journeys are planned at station boards now (train_journeys.dm).
        self.assertNotIn("train_route_menu", ROUTES)
        station = (ROOT / "code/modules/persistence/party_train.dm").read_text()
        self.assertIn("boarded;freight;train_station_id", station)

    def test_berths_are_authoritative_without_home_mutation(self):
        self.assertIn('/obj/structure/region_gate/rail_berth/train_endpoint_ready()', ROUTES)
        self.assertIn('shard_group.kind != "RAILYARD" || berth < 1', ROUTES)
        self.assertNotIn('party_train_assign_berth(', ROUTES)
        self.assertNotIn('home_region =', ROUTES)
        self.assertIn('S.train_endpoint_party() == party', ROUTES)

    def test_topology_revisions_bind_both_endpoints(self):
        self.assertIn('md5(json_encode(sortList(records)))', ROUTES)
        self.assertIn('route["source_revision"] != train_route_revision(S)', ROUTES)
        self.assertIn('expected_revision != train_route_revision(S)', ROUTES)

    def test_no_partial_overflow_network(self):
        self.assertIn('if(pending.len > 50000) return null', ROUTES)
        self.assertIn('if(!islist(network)) return null', ROUTES)
        # Cached only until a rail is laid or removed.
        self.assertIn('if(train_route_network_cache_serial != rail_network_serial)', ROUTES)

    def test_arrival_full_consist_and_deck(self):
        self.assertIn('count > TRAIN_ROUTE_SEGMENTS_MAX', ROUTES)
        self.assertIn('if(!left || !right) return FALSE', ROUTES)
        self.assertIn('if(!train_route_segment_clear(T, heading, network))', ROUTES)
        self.assertIn('!rail_straight_along(T, heading)', ROUTES)
        self.assertIn('clear && centres.len == count', ROUTES)
        self.assertIn('isliving(A)', ROUTES)
        self.assertIn('istype(A, /obj/structure/train_part)', ROUTES)
        self.assertIn('centres.Insert(1, T)', ROUTES)

    def test_routes_are_hub_only_and_enrolled(self):
        self.assertIn('destination in transfer_bridge.peers', ROUTES)
        self.assertIn('shard_group.kind == "RAILYARD" || peer["kind"] == "RAILYARD"', ROUTES)

    def test_discovery_wired_and_preview_gone(self):
        shard = (ROOT / 'code/modules/persistence/shard_group.dm').read_text()
        menu = (ROOT / 'code/modules/persistence/party_freight.dm').read_text()
        self.assertIn('train_route_advertisements()', shard)
        self.assertIn('train_route_clean_advertisements(reply["train_stations"])', shard)
        self.assertNotIn('train_route_menu(H)', menu)
        self.assertNotIn('physical train route (preview)', menu)

    def test_no_destructive_transport_in_routes(self):
        for operation in ('qdel(', 'begin_escrow(', 'send_player_soon('):
            self.assertNotIn(operation, ROUTES)


if __name__ == '__main__':
    unittest.main()
