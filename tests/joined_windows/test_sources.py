"""Joined full-tile windows: offline checks.

The native probe (probe.dm, run.py) builds wall and window runs on the pinned
DreamDaemon and checks joins, glazing, breaking, corners and the sill. These
checks keep the sheet, the build paths and the wall join wired together.
"""
from pathlib import Path
import re
import subprocess
import sys
import unittest

ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / 'code/game/objects/structures/window_joined.dm'
FAMILIES = ('woodwall', 'new_brick', 'new_stonebrick')


def read(path):
    return (ROOT / path).read_text(encoding='utf-8')


class JoinedWindowSources(unittest.TestCase):
    def test_included(self):
        self.assertIn('#include "code\\game\\objects\\structures\\window_joined.dm"', read('civ13.dme'))

    def test_sheet_has_every_state(self):
        sys.path.insert(0, str(ROOT / 'tools'))
        from dmi import Dmi
        sheet = Dmi.from_file(str(ROOT / 'icons/obj/windows_joined.dmi'))
        names = {state.name for state in sheet.states}
        for fam in FAMILIES:
            for mask in range(16):
                self.assertIn(f'{fam}_winframe{mask}', names)
                self.assertIn(f'{fam}_window{mask}', names)
                for height in ('high', 'low'):
                    self.assertIn(f'{fam}_winframe_{height}{mask}', names)
                    self.assertIn(f'{fam}_window_{height}{mask}', names)
            for face in (1, 2, 4, 8):
                self.assertIn(f'{fam}_sill{face}', names)

    def test_sheet_matches_generator(self):
        result = subprocess.run([sys.executable, str(ROOT / 'tests/sprites/create_joined_windows.py'), '--check'],
                                capture_output=True, text=True)
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)

    def test_fittings_sheet_has_every_state(self):
        sys.path.insert(0, str(ROOT / 'tools'))
        from dmi import Dmi
        sheet = Dmi.from_file(str(ROOT / 'icons/obj/doors/window_fittings_joined.dmi'))
        states = {state.name: state for state in sheet.states}
        for kind in ('casement', 'shutters_wood', 'shutters_iron'):
            for height in ('', '_high', '_low'):
                for mask in (0, 1, 2, 3, 4, 8, 12):
                    for suffix in ('', 'open', 'opening', 'closing'):
                        name = f'{kind}{height}{mask}{suffix}'
                        self.assertIn(name, states)
                        self.assertEqual(states[name].dirs, 4, name)

    def test_fittings_sheet_matches_generator(self):
        result = subprocess.run([sys.executable, str(ROOT / 'tests/sprites/create_joined_window_fittings.py'), '--check'],
                                capture_output=True, text=True)
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)

    def test_fittings_and_recipes_use_joined_windows(self):
        fittings = read('code/game/objects/structures/window_fittings.dm')
        self.assertIn('istype(frame, /obj/structure/window_frame/joined)', fittings)
        self.assertIn('joined_window_climb_refusal(src, user)', fittings)
        self.assertIn('window_door_restyle()', read('code/game/objects/structures/door_fittings.dm'))
        recipes = read('config/crafting/material_recipes_global.txt')
        for path in ('/obj/structure/window_frame/joined,', '/obj/structure/window_frame/joined/high,',
                     '/obj/structure/window_frame/joined/low,', '/obj/structure/window_frame/joined/stonebrick,',
                     '/obj/structure/window_frame/joined/stonebrick/high,', '/obj/structure/window_frame/joined/stonebrick/low,'):
            self.assertIn(path, recipes)
        self.assertNotIn(',/obj/structure/window_frame,', recipes)
        self.assertNotIn(',/obj/structure/window_frame/stone,', recipes)

    def test_families_name_their_walls(self):
        source = SOURCE.read_text(encoding='utf-8')
        for fam, wall in (('woodwall', '/obj/covers/wood_wall/adjustable'),
                          ('new_brick', '/obj/covers/brick_wall'),
                          ('new_stonebrick', '/obj/covers/stone_wall/brick')):
            self.assertIn(f'if ("{fam}")', source)
            self.assertIn(f'{wall}/verb/cut_window_opening()', source)

    def test_walls_join_their_windows(self):
        covers = read('code/game/objects/covers_types/cover_walltypes.dm')
        self.assertIn('joined_window_family(W) == base_icon_state', covers)

    def test_brick_wall_window_choice_builds_joined_frame(self):
        source = read('code/game/objects/covers_types/covers_buildable.dm')
        self.assertIn('new /obj/structure/window_frame/joined/brick(loc, ', source)
        self.assertIn('"High Window","Low Window"', source)
        self.assertNotIn('"Full Window"', source)

    def test_cut_refuses_corners_and_filled_tiles(self):
        source = SOURCE.read_text(encoding='utf-8')
        body = source[source.index('/proc/joined_window_cut('):]
        self.assertLess(body.index('joined_window_at_corner(C)'), body.index('do_after(user, 80, C)'))
        self.assertLess(body.index('Something already fills'), body.index('do_after(user, 80, C)'))
        # The frame goes in before the wall goes, so a roof never loses its support.
        self.assertLess(body.index('new frame_type(site, heights[pick])'), body.index('qdel(C)'))

    def test_shatter_and_crowbar_keep_the_family_and_sill(self):
        source = SOURCE.read_text(encoding='utf-8')
        self.assertEqual(len(re.findall(r'new frame(?:_type)?\(site, (?:window_height|heights\[pick\])\)', source)), 3)
        self.assertGreaterEqual(source.count('F.set_sill('), 2)


    def test_heights_keep_through_glazing_and_breaking(self):
        source = SOURCE.read_text(encoding='utf-8')
        self.assertIn('new glazed_type(get_turf(src), window_height)', source)
        self.assertIn('if (window_height == "high" && ismob(mover))', source)
        self.assertIn('if (!(M.lying || M.resting || M.prone))', source)
        # High and low windows take no sill.
        self.assertIn('if (istype(W, fill_stack) && !sill_dir && !window_height)', source)


if __name__ == '__main__':
    unittest.main()
