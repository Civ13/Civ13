"""Offline checks: a faction seat whose character the save cannot write is vacated before capture."""
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[2]


def read(path):
    return (ROOT / path).read_text(encoding='utf-8').replace('\r\n', '\n')


class FactionSeatSource(unittest.TestCase):
    def test_save_vacates_seats_before_capturing_metadata(self):
        saving = read('code/modules/persistence/saving.dm')
        body = saving.split('/map_storage/proc/save_world_contents(', 1)[1].split('\n/map_storage/proc/', 1)[0]
        call = 'if(map.uses_durable_metadata()) map.release_unsaved_faction_seats()'
        self.assertIn(call, body)
        self.assertLess(body.index(call), body.index('capture_durable_world()'))

    def test_writable_rule_matches_the_metadata_encoder(self):
        graph = read('code/modules/persistence/durable_graph.dm')
        refusal = re.search(r'if\(!get_turf\(A\) \|\| !A\.should_save \|\| istype\(A, /obj/screen\) \|\| istype\(A, /mob/new_player\)\)', graph)
        self.assertIsNotNone(refusal, 'encoder refusal changed: update durable_seat_writable() to match')
        seats = read('code/modules/persistence/durable_faction_seats.dm')
        self.assertIn('return !QDELETED(A) && get_turf(A) && A.should_save && !istype(A, /obj/screen) && !istype(A, /mob/new_player)', seats)

    def test_metadata_still_lists_the_seated_fields(self):
        contract = read('code/modules/persistence/durable_contract.dm')
        self.assertIn('"custom_civs"', contract)
        self.assertIn('"faction_research_director"', contract)

    def test_file_is_included_and_fixture_stub_exists(self):
        self.assertIn('#include "code\\modules\\persistence\\durable_faction_seats.dm"', read('civ13.dme'))
        self.assertIn('/obj/map_metadata/proc/release_unsaved_faction_seats()', read('tests/world_save/stubs.dm'))


if __name__ == '__main__':
    unittest.main()
