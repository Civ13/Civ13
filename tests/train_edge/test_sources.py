"""Offline contracts for trains driven over linked map edges (train_edge_crossing.dm).

Native evidence: python3 tests/train_edge/native_probe.py --byond-bin <pinned bin> --output <fresh dir>
(one world: capture, payload, arrival on the far line, turned-back rebuild) and
python3 tests/train_transfer_codec/run.py (edge_* checks: landing strips,
fresh track, rider collection, record and payload validation).
"""
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]
EDGE = (ROOT / 'code/modules/persistence/train_edge_crossing.dm').read_text(encoding='utf-8')
TRAVEL = (ROOT / 'code/modules/persistence/region_travel.dm').read_text(encoding='utf-8')
TRAINS = (ROOT / 'code/modules/1713/trains.dm').read_text(encoding='utf-8')
SHARD = (ROOT / 'code/modules/persistence/shard_group.dm').read_text(encoding='utf-8')
CODEC = (ROOT / 'code/modules/persistence/train_transfer_codec.dm').read_text(encoding='utf-8')
DME = (ROOT / 'civ13.dme').read_text(encoding='utf-8-sig')


def body(source, start, end):
    return source.split(start, 1)[1].split(end, 1)[0]


class TrainEdgeContracts(unittest.TestCase):
    def test_included(self):
        self.assertIn('#include "code\\modules\\persistence\\train_edge_crossing.dm"', DME)

    def test_drive_loop_asks_only_after_the_train_stopped(self):
        drive = body(TRAINS, '/obj/structure/trains/locomotive/proc/drive()', '// Forward: the front car')
        self.assertIn('if (way > 0 && lead && !get_step(lead, lead.train_heading()))', drive)
        self.assertLess(drive.index('drive_ended()'), drive.index('train_edge_reached(at_edge, 1)'))
        self.assertLess(drive.index('driving = FALSE'), drive.index('train_edge_reached(at_edge, 1)'))

    def test_payload_fields_are_admitted_and_validated(self):
        self.assertIn('"rail_trip", "rail_seat", "train", "rail_journey"', TRAVEL)
        self.assertIn('if(!train_edge_payload_ok(P)) return null', TRAVEL)
        self.assertIn('!islist(P["train"])', TRAVEL)
        self.assertIn('findtext(payload, "\\"train\\":")', TRAVEL)

    def test_arrival_and_replay_hooks(self):
        arrive = body(TRAVEL, '/proc/region_travel_arrive(', '/proc/region_travel_replay_departure(')
        self.assertLess(arrive.index('train_edge_arrival_turf(P, incoming)'), arrive.index('party_train_arrival_turf(P)'))
        self.assertLess(arrive.index('train_edge_arrival_turf(P, incoming)'), arrive.index('region_edge_arrival_turf(P, incoming)'))
        self.assertIn('train_edge_arrived(H, P, incoming)', arrive)
        replay = body(TRAVEL, '/proc/region_travel_replay_departure(', '/proc/region_travel_build(')
        self.assertIn('train_edge_replayed(H, P)', replay)

    def test_journeys_ride_with_the_train(self):
        journeys = (ROOT / 'code/modules/persistence/train_journeys.dm').read_text(encoding='utf-8')
        self.assertIn('#include "code\\modules\\persistence\\train_journeys.dm"', DME)
        self.assertIn('answer["rail_journeys"] = rail_journey_advert()', SHARD)
        self.assertIn('rail_journey_clean_advert(reply["rail_journeys"], peer["railheads"])', SHARD)
        self.assertIn('lead["rail_journey"] = journey_engine.rail_journey.Copy()', EDGE)
        self.assertIn('rail_journey_arrived(head, P["rail_journey"], H)', EDGE)
        self.assertIn('(isnull(P["train"]) || !rail_journey_ok(P["rail_journey"]))', EDGE)
        # Planning never moves anything: no transfer or deletion in the planner.
        for operation in ('depart_party(', 'forceMove(', 'qdel('):
            self.assertNotIn(operation, journeys)

    def test_railheads_are_advertised_and_cleaned(self):
        self.assertIn('answer["railheads"] = train_edge_railheads()', SHARD)
        self.assertIn('peer["railheads"] = train_edge_clean_railheads(reply["railheads"])', SHARD)
        heads = body(EDGE, '/proc/train_edge_railheads()', '/proc/train_edge_clean_railheads(')
        self.assertIn('train_edge_railheads_serial == rail_network_serial', heads)
        self.assertIn('TRAIN_EDGE_RAILHEADS_MAX', heads)

    def test_refusal_keeps_the_whole_train_in_place(self):
        self.assertIn('/obj/structure/region_gate/rail_edge/departure_whole_party()\n\treturn TRUE', EDGE)
        self.assertIn('/obj/structure/region_gate/rail_edge/departure_in_place()\n\treturn TRUE', EDGE)
        self.assertIn('/obj/structure/region_gate/rail_edge/departure_fast_escrow()\n\treturn FALSE', EDGE)
        departure = body(EDGE, '/proc/train_edge_cross(', '/proc/train_edge_strip(')
        self.assertIn('new(null)', departure)
        self.assertIn('travel_hold_end(held)', departure)
        self.assertIn('car.train_transfer_busy = FALSE', departure)
        self.assertNotIn('train_edge_strip(', departure)
        self.assertNotIn('forceMove(', departure)
        preparation = body(EDGE, '/rail_edge/departure_prepare_party(', '/rail_edge/attack_hand(')
        self.assertLess(preparation.index('train_edge_capture(head, route, TRUE)'), preparation.index('train_edge_record_ok(record)'))
        finished = preparation.split('/rail_edge/departure_party_finished()', 1)[1]
        self.assertIn('train_edge_strip(departure_capture)', finished)
        gate = body(TRAVEL, '/proc/depart_party(', '/proc/depart_finish(')
        self.assertLess(gate.index('departure_prepare_party(ready)'), gate.index('begin_escrow('))
        self.assertLess(gate.index('begin_escrow('), gate.index('departure_party_finished()'))

    def test_cab_and_drive_respect_the_crossing_hold(self):
        control = body(TRAINS, '/proc/work_control(', '/proc/start_problem(')
        self.assertIn('if (train_transfer_busy ||', control)
        drive = body(TRAINS, '/proc/drive()', '// Forward: the front car')
        self.assertIn('if (driving || train_transfer_busy)', drive)

    def test_native_recovery_probe_is_admitted_by_the_hosted_launcher(self):
        runner = (ROOT / 'tests/resource_extraction/run.ps1').read_text(encoding='utf-8')
        workflow = (ROOT / '.github/workflows/test.yml').read_text(encoding='utf-8')
        registered = body(runner, '[ValidateSet(', ')]')
        probe = 'tests/train_edge/recovery_probe.dm'
        self.assertIn(f"'{probe}'", registered)
        step = body(workflow, 'name: Run isolated rail-edge refusal regression', 'name: Run isolated resource extraction regressions')
        self.assertIn("'tests/train_edge'", step)
        self.assertIn(f'-Probe {probe}', step)

    def test_riders_travel_as_characters_not_inside_the_record(self):
        capture = body(CODEC, '/proc/train_transfer_capture(', '/proc/train_transfer_decode(')
        self.assertLess(capture.index('if(islist(riders) && istype(A, /mob/living/human))'), capture.index('if(istype(A, /mob/living/human))'))
        self.assertIn('"riders" = riders', capture)
        record = body(EDGE, '/proc/train_edge_record_ok(', '/proc/train_edge_payload_ok(')
        self.assertIn('length(M["accounts"])', record)

    def test_no_new_spawn_or_eager_globals(self):
        self.assertNotIn('spawn(', EDGE)
        for line in EDGE.splitlines():
            if line.startswith('var/global/list/'):
                self.assertTrue(line.endswith('= null'), line)


if __name__ == '__main__':
    unittest.main()
