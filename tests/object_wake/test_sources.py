"""Objects with work only at a known time wait in the object wake queue
(code/processes/object_wake.dm) instead of the 2 s object loop. Native
checks live in tests/mechanisms, tests/river_flow/defences_probe.dm and
tests/rain_barrel."""
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]


def read(path):
    return (ROOT / path).read_text(encoding='utf-8')


def body(source, head):
    return source.split(head, 1)[1].split('\n/', 1)[0]


class ObjectWake(unittest.TestCase):
    def test_process_registered(self):
        self.assertIn('var/process/object_wake/object_wake = null', read('code/processes/__processes.dm'))
        self.assertIn('#include "code\\processes\\object_wake.dm"', read('civ13.dme'))
        wake = read('code/processes/object_wake.dm')
        self.assertIn('var/global/datum/deadline_queue/object_wakes\n', wake)  # lazy, no list() init
        self.assertIn('object_wakes.pop_due(world.time', wake)

    def test_screw_and_cistern_leave_object_loop(self):
        flood = read('code/modules/1713/flood_defences.dm')
        for head in ('/obj/structure/water_lift/archimedes_screw/New()',
                     '/obj/structure/reagent_dispensers/cistern/New()'):
            with self.subTest(head=head):
                section = body(flood, head)
                self.assertIn('object_wake_at(src', section)
                self.assertNotIn('processing_objects', section)
        for head in ('/obj/structure/water_lift/archimedes_screw/Destroy()',
                     '/obj/structure/reagent_dispensers/cistern/Destroy()'):
            self.assertIn('object_wake_cancel(src)', body(flood, head))
        self.assertIn('object_wake_at(src', body(flood, '/obj/structure/water_lift/archimedes_screw/deadline_wake()'))
        self.assertIn('collect_minute()', body(flood, '/obj/structure/reagent_dispensers/cistern/deadline_wake()'))

    def test_idle_barrel_parks(self):
        barrel = read('code/modules/1713/rain_barrel.dm')
        tick = body(barrel, '/obj/item/weapon/reagent_containers/glass/barrel/process_interval(')
        self.assertIn('object_wake_at(src, world.time + BARREL_IDLE_RECHECK)\n\t\treturn PROCESS_KILL', tick)
        self.assertIn('object_wake_cancel(src)', body(barrel, '/obj/item/weapon/reagent_containers/glass/barrel/proc/start_rain_collection()'))
        self.assertIn('object_wake_cancel(src)', body(read('code/modules/1713/mead.dm'), '/obj/item/weapon/reagent_containers/glass/barrel/Destroy()'))

    def test_chimney_top_looks_from_queue(self):
        chimney = read('code/game/objects/storey_chimney.dm')
        self.assertNotIn('processing_objects', chimney)
        self.assertIn('object_wake_at(src, world.time + CHIMNEY_SMOKE_CHECK SECONDS)',
                      body(chimney, '/obj/structure/chimney/deadline_wake()'))
        self.assertIn('object_wake_cancel(src)', body(chimney, '/obj/structure/chimney/Destroy()'))

    def test_round_four_tickers(self):
        blood = read('code/game/objects/effects/decals/Cleanable/humans.dm')
        self.assertNotIn('processing_objects', blood)
        self.assertIn('object_wake_at(src, drytime + 1)', body(blood, '/obj/effect/decal/cleanable/blood/New()'))
        wand = read('code/modules/magic/magic_wands.dm')
        self.assertNotIn('processing_objects', wand)
        self.assertIn('wand_recharge()', body(wand, '/obj/item/weapon/material/magic/wand/deadline_wake()'))
        charger = read('code/modules/1713/machinery/cell.dm')
        self.assertIn('return PROCESS_KILL', body(charger, '/obj/machinery/cell_charger/process_interval('))
        self.assertNotIn('processing_objects += src', charger)
        boiler = read('code/modules/1713/machinery/steam_power.dm')
        self.assertIn('object_wake_at(src, world.time + BOILER_COLD_LOOK)', body(boiler, '/obj/structure/steam_boiler/process_interval('))
        self.assertIn('!powerneeded', body(boiler, '/obj/structure/steam_boiler/process_interval('))
        battery = read('code/modules/space/orbit_artillery.dm')
        self.assertIn('return PROCESS_KILL', body(battery, '/obj/structure/orbital_battery/process_interval('))
        self.assertIn('strike_needs_commit = TRUE\n\tbattery_wake()', battery)


if __name__ == '__main__':
    unittest.main()
