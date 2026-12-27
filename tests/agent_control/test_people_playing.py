"""People playing from Discord have no client, so what waits for players must ask people_playing() or people_mobs()."""
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[2]


def read(rel):
    return (ROOT / rel).read_text(encoding='utf-8', errors='replace').replace('\r\n', '\n')


def proc_body(source, signature):
    match = re.search(r'^' + re.escape(signature) + r'[^\n]*\n(.*?)(?=^\S|\Z)', source, re.M | re.S)
    if not match:
        raise AssertionError(f'Missing proc: {signature}')
    return match.group(1)


# Work that stops in an empty world.
RUNS_WHILE_PLAYED = {
    'code/modules/submarine/flooding_controller.dm': ('/datum/flooding_controller/proc/air_may_tick()',),
    'code/modules/space/surface_hazards.dm': ('/proc/barren_hazards_clock_tick()',),
    'code/modules/space/orbit_eva.dm': ('/proc/orbit_drift_wake()', '/proc/orbit_drift_tick()'),
    'code/modules/space/orbit_station.dm': ('/proc/orbit_day_advance()',),
    'code/modules/space/orbit_lab.dm': ('/obj/structure/zero_g_lab/process()',),
    'code/modules/space/orbit_artillery.dm': ('/obj/structure/orbital_battery/process()',),
    'code/modules/space/self_sufficiency.dm': ('/obj/structure/reagent_dispensers/propellant_plant/process()',),
    'code/modules/1713/radio_relay.dm': ('/proc/civ_relay_tick()',),
}

# Work that finds or tells the people near something.
FINDS_PEOPLE = {
    'code/game/objects/map_metadata/nomads/newcomer_start.dm': ('/obj/map_metadata/nomads/proc/newcomer_hosts()',),
    'code/modules/1713/immigration_fires.dm': ('/obj/structure/oven/fireplace/proc/immigration_host_near()',),
    'code/modules/1713/weather_systems.dm': ('/proc/weather_systems_tell()',),
    'code/modules/compartments/air_alarms.dm': ('/proc/air_alarm_notify_crew(',),
    'code/modules/space/surface_hazards.dm': ('/proc/barren_hazard_announce(',),
    'code/modules/space/orbit_station.dm': ('/proc/orbit_day_announce(',),
    'code/modules/space/orbit_upkeep.dm': ('/proc/orbit_station_announce(',),
    'code/modules/ecology/on_demand_spawning.dm': ('/datum/on_demand_population/proc/visitors()',),
    'code/modules/multiz/storey_cave_fauna.dm': (
        '/datum/on_demand_population/cave_fauna/proc/cavern_visitors()', '/datum/on_demand_population/cave_fauna/proc/watched('),
    'code/modules/multiz/storey_sea_life.dm': ('/datum/on_demand_population/sea_life/proc/sea_visitors()',),
}


class PeoplePlaying(unittest.TestCase):
    def test_helpers_count_clients_and_discord(self):
        source = read('code/modules/agent_control/agent_discord_play.dm')
        self.assertIn('return length(clients) + discord_players()', proc_body(source, '/proc/people_playing()'))
        mobs = proc_body(source, '/proc/people_mobs()')
        self.assertIn('for (var/client/C in clients)', mobs)
        self.assertIn('if (discord_play_session(M))', mobs)

    def test_the_world_runs_for_people_on_discord(self):
        for rel, signatures in RUNS_WHILE_PLAYED.items():
            for signature in signatures:
                with self.subTest(proc=signature):
                    body = proc_body(read(rel), signature)
                    self.assertIn('people_playing()', body)
                    self.assertNotRegex(body, r'clients\.len|length\(clients\)')

    def test_people_on_discord_are_found_and_told(self):
        for rel, signatures in FINDS_PEOPLE.items():
            for signature in signatures:
                with self.subTest(proc=signature):
                    body = proc_body(read(rel), signature)
                    self.assertIn('in people_mobs())', body)
                    self.assertNotIn('in clients)', body)

    def test_animals_act_whenever_their_life_runs(self):
        # Life() rests only in a world nobody watches (ecology_spawning.dm). A stricter test here starves them.
        animal = proc_body(read('code/game/mob/living/simple_animal/simple_ai.dm'), '/mob/living/simple_animal/proc/handle_ai()')
        human = proc_body(read('code/game/mob/living/simple_animal/hostile/humans/human.dm'), '/mob/living/simple_animal/hostile/human/Life()')
        for body in (animal, human):
            self.assertIn('ecology_world_unwatched', body)
            self.assertNotIn('clients.len', body)

    def test_ground_loads_and_stays_around_people_on_discord(self):
        source = read('code/modules/streamed_ground/streamed_ground.dm')
        for signature in ('/datum/streamed_ground/proc/visitors()', '/datum/streamed_ground/proc/visitor_near_square('):
            self.assertIn('discord_play_session(L)', proc_body(source, signature))


if __name__ == '__main__':
    unittest.main()
