"""Offline checks for the solar generator sheet: the committed DMI matches its
generator and every solar generator draws its own state from it."""
from pathlib import Path
import re
import sys
import unittest

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / 'tests/sprites'))
import create_solar_panels  # noqa: E402

# type -> the state it must draw
GENERATORS = {
    '/obj/structure/civ_generator/solar': ('code/modules/1713/machinery/modern_generation.dm', 'solar_array'),
    '/obj/structure/civ_generator/solar/panel': ('code/modules/1713/machinery/renewable_generation.dm', 'solar_panel'),
    '/obj/structure/civ_generator/solar/wing': ('code/modules/space/orbit_station.dm', 'solar_wing'),
    '/obj/structure/civ_generator/solar/wing/tracking': ('code/modules/space/orbit_station.dm', 'solar_wing_tracking'),
}


def body(path, type_path):
    text = (ROOT / path).read_text(encoding='utf-8')
    start = text.index(type_path + '\n')
    return text[start:text.index('\n\n', start)]


class SolarPanelSheet(unittest.TestCase):
    def test_sheet_matches_generator(self):
        self.assertTrue(create_solar_panels.check(), 'rerun tests/sprites/create_solar_panels.py')

    def test_states_are_distinct_and_fill_the_tile(self):
        frames = create_solar_panels.states()
        self.assertEqual(len({fr.tobytes() for _, fr in frames}), len(frames))
        for name, fr in frames:
            solid = fr.getchannel('A').histogram()[255]
            self.assertGreater(solid, 500, name)

    def test_each_generator_draws_its_own_state(self):
        names = {name for name, _ in create_solar_panels.states()}
        self.assertEqual({state for _, state in GENERATORS.values()}, names)
        for type_path, (path, state) in GENERATORS.items():
            text = body(path, type_path)
            self.assertEqual(re.findall(r'icon_state = "(\w+)"', text), [state], type_path)
        # the sheet is set once, on the parent, and no child points elsewhere
        parent = body(*[(p, t) for t, (p, _) in GENERATORS.items()][0])
        self.assertIn("icon = 'icons/obj/solar_panels.dmi'", parent)
        for type_path, (path, _) in list(GENERATORS.items())[1:]:
            self.assertNotIn('icon = ', body(path, type_path), type_path)

    def test_old_saves_take_the_new_sprite(self):
        text = (ROOT / 'code/modules/1713/machinery/modern_generation.dm').read_text(encoding='utf-8')
        self.assertIn('/obj/structure/civ_generator/solar/after_load()\n\t..()\n\ticon = initial(icon)\n\ticon_state = initial(icon_state)\n', text)

    def test_old_panel_left_the_renewable_sheet(self):
        from PIL import Image
        with Image.open(ROOT / 'icons/obj/renewable_power.dmi') as sheet:
            meta = sheet.info['Description']
        self.assertNotIn('solar', meta)


if __name__ == '__main__':
    unittest.main()
