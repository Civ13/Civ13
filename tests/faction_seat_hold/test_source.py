"""Offline checks: a leader who leaves the land keeps the seat for their house."""
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]


def read(path):
    return (ROOT / path).read_text(encoding='utf-8').replace('\r\n', '\n')


def body(text, start):
    return text.split(start, 1)[1].split('\n/', 1)[0]


class FactionSeatHoldSource(unittest.TestCase):
    def test_deletion_hands_or_holds_the_seat(self):
        destroy = body(read('code/game/mob/living/carbon/human/human.dm'), '/mob/living/human/Destroy()')
        self.assertIn('faction_seat_departs()', destroy)
        self.assertLess(destroy.index('faction_seat_departs()'), destroy.index('return ..()'))

    def test_arrival_takes_the_seat_back_after_rejoining(self):
        build = body(read('code/modules/persistence/region_travel.dm'), '/proc/region_travel_build(')
        self.assertLess(build.index('colony_arrival(H, P)'), build.index('H.faction_seat_returns()'))

    def test_claims_and_elections_respect_the_hold(self):
        verb = body(read('code/game/mob/groups/factions.dm'), '/mob/living/human/proc/become_leader()')
        self.assertLess(verb.index('map.faction_seat_blocks_claim(U.civilization, U)'), verb.index('map.change_faction_leader(U.civilization, null, U)'))
        offices = read('code/game/mob/groups/faction_offices.dm')
        self.assertIn('if (faction_seat_blocks_claim(faction, null))\n\t\treturn FALSE', body(offices, '/obj/map_metadata/proc/office_leader_open('))
        self.assertIn('if (!previous && faction_seat_blocks_claim(faction, W))', offices)

    def test_hold_is_in_the_durable_office_record(self):
        hold = read('code/game/mob/groups/faction_seat_hold.dm')
        self.assertIn('R["away_leader"] = list(house, recruitment_now())', hold)
        self.assertIn('var/list/R = map.office_record(faction)', hold)
        self.assertIn('"faction_recruitment"', read('code/modules/persistence/durable_contract.dm'))
        self.assertIn('#include "code\\game\\mob\\groups\\faction_seat_hold.dm"', read('civ13.dme'))


if __name__ == '__main__':
    unittest.main()
