"""Source contracts for the tank crew instrument panel and the turret fixes. Never launches BYOND."""
from pathlib import Path
import re
import struct
import subprocess
import sys
import unittest
import zlib

ROOT = Path(__file__).resolve().parents[2]
HUD = (ROOT / 'code/_onclick/hud/hud_tanks.dm').read_text(encoding='utf-8')
CREW = (ROOT / 'code/modules/1713/machinery/modular_vehicles/tank_crew_hud.dm').read_text(encoding='utf-8')
TURRET = (ROOT / 'code/modules/1713/siege/turret.dm').read_text(encoding='utf-8')
DEFINES = (ROOT / 'code/__defines/tank_crew.dm').read_text(encoding='utf-8')
LIFE = (ROOT / 'code/game/mob/living/carbon/human/human_life.dm').read_text(encoding='utf-8')
HUD_BASE = (ROOT / 'code/_onclick/hud/hud.dm').read_text(encoding='utf-8')
DMI = ROOT / 'icons/mob/screen/tank.dmi'


def dmi_description(path):
    """The DMI metadata from a PNG's zTXt/tEXt chunk, without image libraries."""
    data = path.read_bytes()
    pos = 8
    while pos < len(data):
        length = struct.unpack('>I', data[pos:pos + 4])[0]
        kind = data[pos + 4:pos + 8]
        body = data[pos + 8:pos + 8 + length]
        pos += 12 + length
        if kind in (b'zTXt', b'tEXt') and body.startswith(b'Description\0'):
            rest = body[len(b'Description\0'):]
            return (zlib.decompress(rest[1:]) if kind == b'zTXt' else rest).decode('utf-8')
        if kind == b'iTXt' and body.startswith(b'Description\0'):
            rest = body[len(b'Description\0'):]
            compressed = rest[0]
            rest = rest[2:]
            rest = rest.split(b'\0', 2)[2]
            return (zlib.decompress(rest) if compressed else rest).decode('utf-8')
    return ''


STATES = set(re.findall(r'state = "([^"]*)"', dmi_description(DMI)))


def proc_body(source, header):
    start = source.index(header)
    following = re.search(r'\n/[a-z#]', source[start + 1:])
    return source[start:start + 1 + following.start()] if following else source[start:]


class TankCrewHud(unittest.TestCase):
    def test_files_are_compiled(self):
        dme = (ROOT / 'civ13.dme').read_text(encoding='utf-8')
        for path in ('code\\__defines\\tank_crew.dm', 'code\\_onclick\\hud\\hud_tanks.dm',
                     'code\\modules\\1713\\machinery\\modular_vehicles\\tank_crew_hud.dm'):
            self.assertIn(f'#include "{path}"', dme)

    def test_panel_is_watched_each_life_tick_and_freed_with_the_hud(self):
        self.assertIn('hud_used.watch_tank_station(src)', proc_body(LIFE, '/mob/living/human/handle_regular_hud_updates()'))
        self.assertIn('remove_tank_hud(mymob)', proc_body(HUD_BASE, '/datum/hud/Destroy()'))

    def test_every_state_the_panel_names_is_drawn(self):
        named = set(re.findall(r'icon_state = "([a-z_0-9]+)"', HUD))
        named |= set(re.findall(r'lay\(list\("([a-z_]+)"\)\)', HUD))
        self.assertGreater(len(named), 15)
        self.assertEqual(named - STATES, set())
        needles = int(re.search(r'#define TANK_HUD_NEEDLES (\d+)', HUD).group(1))
        for n in range(needles + 1):
            self.assertIn(f'needle_{n}', STATES)
        for n in range(16):
            self.assertIn(f'gun_{n}', STATES)
        for side in ('front', 'back', 'left', 'right'):
            for n in range(4):
                self.assertIn(f'hull_{side}_{n}', STATES)
        for station in ('driver', 'gunner', 'loader', 'commander'):
            for n in range(3):
                self.assertIn(f'crew_{station}_{n}', STATES)
        self.assertLessEqual({'track_left_out', 'track_right_out'}, STATES)

    def test_every_station_lays_out_tiles_on_distinct_squares(self):
        layout = proc_body(HUD, '/proc/tank_hud_layout(station)')
        for station in ('DRIVER', 'GUNNER', 'LOADER', 'COMMANDER'):
            block = layout.split(f'if (TANK_STATION_{station})')[1].split('if (TANK_STATION_')[0].split('return list()')[0]
            spots = re.findall(r'= "(\d+,\d+)"', block)
            self.assertTrue(spots, station)
            self.assertEqual(len(spots), len(set(spots)), station)
            self.assertIn('/obj/screen/tank/notes', block)

    def test_controls_check_the_seat_and_the_vehicle_lock(self):
        worked = proc_body(HUD, '/obj/screen/tank/proc/worked_turret(station)')
        self.assertIn('usr != parentmob', worked)
        self.assertIn('parentmob.stat != CONSCIOUS', worked)
        self.assertIn('tank_crew_station(parentmob)', worked)
        click = proc_body(HUD, '/obj/screen/tank/control/Click()')
        self.assertLess(click.index('worked_turret(TANK_STATION_GUNNER)'), click.index('work(T)'))
        self.assertLess(click.index('vehicle_fitting_refusal(T, parentmob)'), click.index('work(T)'))
        breech = proc_body(HUD, '/obj/screen/tank/breech/Click()')
        self.assertLess(breech.index('vehicle_fitting_refusal(T, parentmob)'), breech.index('cycle_breech(parentmob)'))

    def test_aircraft_keep_their_own_row(self):
        station = proc_body(CREW, '/proc/tank_crew_station(mob/living/human/H)')
        self.assertIn('istype(A, /obj/structure/vehicleparts/axis/aircraft)', station)

    def test_turret_redraws_are_batched_without_time_stamps(self):
        self.assertIn('var/tmp/tank_hud_pending = FALSE', CREW)
        poke = proc_body(CREW, '/obj/structure/turret/proc/tank_hud_poke()')
        self.assertIn('addtimer(CALLBACK(src, PROC_REF(tank_hud_redraw)), TANK_HUD_POKE_DELAY)', poke)
        self.assertNotIn('world.time', CREW)


class TurretFixes(unittest.TestCase):
    def test_aim_distance_is_clamped_to_the_weapon(self):
        self.assertIn('#define TURRET_GUN_AIM_DISTANCE 30', DEFINES)
        clamp = proc_body(TURRET, '/obj/structure/turret/proc/set_target_distance(')
        self.assertIn('clamp(round(value), 5, max_aim_distance())', clamp)
        self.assertIn('set_target_distance(distance + value)', proc_body(TURRET, '/obj/structure/turret/proc/increase_target_distance('))
        self.assertIn('set_target_distance(distance)', proc_body(TURRET, '/obj/structure/turret/proc/switch_weapon()'))
        self.assertIn('C.maxrange', proc_body(TURRET, '/obj/structure/turret/proc/max_aim_distance()'))

    def test_fire_with_no_weapon_releases_the_trigger(self):
        fire = proc_body(TURRET, '/obj/structure/turret/proc/fire()')
        self.assertIn('if(weapons.len < selected_weapon)\n\t\tis_firing = FALSE\n\t\treturn', fire)

    def test_commander_seat_is_typed_as_one(self):
        self.assertIn('LAZY_VAR(/obj/structure/bed/chair/commander, commander_seat)', TURRET)

    def test_breech_button_says_what_it_does(self):
        self.assertNotIn('panel_button("Load", "load")', TURRET)
        self.assertIn('panel_button(breech_button_label(), "load")', TURRET)
        label = proc_body(TURRET, '/obj/structure/turret/proc/breech_button_label()')
        self.assertIn('return "Reload"', label)
        self.assertIn('return "Unload"', label)


class SpriteSheet(unittest.TestCase):
    def test_committed_sheet_matches_its_generator(self):
        try:
            import PIL  # noqa: F401
        except ImportError:
            self.skipTest('Pillow is not installed')
        result = subprocess.run([sys.executable, str(ROOT / 'tests/sprites/create_tank_crew_hud.py'), '--check'],
                                cwd=ROOT, capture_output=True, text=True)
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)


if __name__ == '__main__':
    unittest.main()
