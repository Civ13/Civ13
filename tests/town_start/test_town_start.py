#!/usr/bin/env python3
"""Offline source contracts for starting near a town."""
import pathlib
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[2]


def read(path):
    return (ROOT / path).read_text(encoding='utf-8', errors='replace').replace('\r\n', '\n')


SOURCE = read('code/modules/provinces/province_town_start.dm')


def proc(name):
    start = SOURCE.index(name)
    end = SOURCE.find('\n/', start + 1)
    return SOURCE[start:end if end > 0 else len(SOURCE)]


class TownStart(unittest.TestCase):
    def test_compiled_once(self):
        self.assertEqual(read('civ13.dme').count('provinces\\province_town_start.dm"'), 1)

    def test_village_rank_and_a_standing_seat(self):
        seat = proc('/proc/town_start_seat(c)')
        self.assertIn('province_rank_effective(c) < 2', seat)
        self.assertIn('province_seat(c, group)', seat)
        self.assertIn('seat.z != N.new_player_start_z', seat)
        self.assertIn('istype(N)', seat)

    def test_start_is_outside_the_settlement(self):
        # The settlement is RANK_SETTLEMENT (40) tiles round the seat.
        ranks = read('code/modules/provinces/province_ranks.dm')
        self.assertIn('#define RANK_SETTLEMENT 40\n', ranks)
        self.assertIn('#define TOWN_START_MIN 44\n', SOURCE)
        ground = proc('/proc/town_start_ground(')
        self.assertIn('N.new_player_has_exit(T)', ground)

    def test_rechecked_and_used_once(self):
        turf = proc('/proc/town_start_turf(')
        self.assertLess(turf.index('lobby.town_start_choice = null'), turf.index('town_start_seat(c)'))
        self.assertIn('return null', turf)

    def test_never_joins_a_faction_or_saves(self):
        self.assertNotIn('faction_roster_add', SOURCE)
        self.assertNotIn('civilization =', SOURCE)
        self.assertIn('/mob/new_player/var/town_start_choice = null', SOURCE)

    def test_lobby_and_start_order(self):
        prompt = read('code/game/mob/groups/faction_start.dm')
        self.assertIn('var/list/towns = town_start_choices()', prompt)
        self.assertIn('town_start_choice = towns[answer]', prompt)
        start = read('code/game/objects/map_metadata/nomads/nomads_start.dm')
        self.assertLess(start.index('immigration_start_turf(lobby)'), start.index('town_start_turf(lobby)'))
        self.assertLess(start.index('town_start_turf(lobby)'), start.index('region_home_bed('))

    def test_heartbeat_field_is_last_and_encoded(self):
        world = read('code/world.dm')
        packaged = world[world.index('/proc/get_packaged_server_status_data()'):world.index('/proc/start_serverdata_loop()')]
        self.assertIn('serverdata_writer().build()', packaged)
        extra = world[world.index('/datum/serverdata_writer/civ13/extra_fields(list/fields)'):world.index('/datum/serverdata_writer/civ13/should_write()')]
        self.assertLess(extra.index('<b>Joining</b>'), extra.index('fields += town_listing_field()'))
        core_serverdata = read('core/core/modules/host/serverdata.dm')
        build = core_serverdata[core_serverdata.index('/datum/serverdata_writer/proc/build()'):core_serverdata.index('/datum/serverdata_writer/proc/write()')]
        self.assertLess(build.index('extra_fields(fields)'), build.index('return jointext(fields, ";") + ";"'))
        field = proc('/proc/town_listing_field()')
        self.assertIn('url_encode(title)', field)
        self.assertIn('"towns=[jointext(encoded, "&")]"', field)

    def test_defines_undone(self):
        for name in ('TOWN_START_MIN', 'TOWN_START_MAX', 'TOWN_START_ATTEMPTS', 'TOWN_START_GREET_RANGE'):
            self.assertIn('#undef ' + name + '\n', SOURCE)


if __name__ == '__main__':
    unittest.main()
