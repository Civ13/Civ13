"""Offline collision source drift checks; this does not classify passability."""
from pathlib import Path
import tempfile
import unittest

import collision_manifest


class CollisionManifestTests(unittest.TestCase):
    def test_current_source_matches_review_inventory(self):
        import json
        expected = json.loads(collision_manifest.OUTPUT.read_text(encoding='utf-8'))
        self.assertEqual(collision_manifest.inventory(collision_manifest.ROOT), expected)

    def test_tile_only_candidate_does_not_claim_fractional_collision_classification(self):
        source = (collision_manifest.ROOT / 'code/modules/persistence/saving.dm').read_text(encoding='utf-8')
        self.assertNotIn('/proc/human_spatial_generic_object(path)', source)
        tile = source.split('/map_storage/proc/inspect_human_saved_tile_and_links(', 1)[1].split('\n/map_storage/proc/', 1)[0]
        self.assertIn('Human saved tile has a dense object', tile)
        self.assertNotIn('CanPass(', tile)

    def test_new_nested_override_parent_change_and_body_change_are_visible(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            code = root / 'code'
            code.mkdir()
            (root / 'civ13.dme').write_text('#include "code/fixture.dm"\n', encoding='utf-8')
            fixture = code / 'fixture.dm'
            fixture.write_text('/obj/example\n\tCanPass(atom/A)\n\t\treturn !density\n', encoding='utf-8')
            original = collision_manifest.inventory(root)
            self.assertEqual(len(original['files'][0]['declarations']), 1)
            fixture.write_text('/obj/example\n\tCanPass(atom/A)\n\t\treturn TRUE\n', encoding='utf-8')
            self.assertNotEqual(collision_manifest.inventory(root), original)
            fixture.write_text('/obj/example\n\tparent_type = /obj/other\n\tCheckExit()\n\t\treturn TRUE\n', encoding='utf-8')
            changed = collision_manifest.inventory(root)
            self.assertEqual(len(changed['files'][0]['declarations']), 2)
            self.assertNotEqual(changed, original)
            unrelated = collision_manifest.inventory(root)
            fixture.write_text('// header comment\n/obj/unrelated\n\tvar/x = 1\n\n'
                               '/obj/example\n\tparent_type = /obj/other\n\tCheckExit()\n\t\treturn TRUE\n'
                               '\tproc/other()\n\t\treturn 2\n', encoding='utf-8')
            self.assertEqual(collision_manifest.inventory(root), unrelated)
            fixture.write_text('/obj/moved\n\tparent_type = /obj/other\n\tCheckExit()\n\t\treturn TRUE\n', encoding='utf-8')
            self.assertNotEqual(collision_manifest.inventory(root), unrelated)
            (root / 'civ13.dme').write_text('#include "outside/hidden.dm"\n', encoding='utf-8')
            with self.assertRaisesRegex(ValueError, 'outside collision inventory'):
                collision_manifest.inventory(root)


    def test_frame_check_exit_checks_every_crossed_diagonal_face(self):
        import re
        frame_src = (collision_manifest.ROOT / 'code/modules/1713/machinery/modular_vehicles/frame.dm').read_text(encoding='utf-8')
        body = frame_src.split('/obj/structure/vehicleparts/frame/CheckExit(atom/movable/O as mob|obj, target as turf, exit_direction = null)\n', 1)[1].split('\n/obj/structure/vehicleparts/frame/CanPass(', 1)[0]
        self.assertNotIn('switch(chdir)', body)
        for flag in ('NORTH', 'SOUTH', 'WEST', 'EAST'):
            self.assertIn(f'if (chdir & {flag})', body)
        NORTH, SOUTH, EAST, WEST = 1, 2, 4, 8
        NORTHEAST, NORTHWEST, SOUTHEAST, SOUTHWEST = NORTH | EAST, NORTH | WEST, SOUTH | EAST, SOUTH | WEST
        lines = []
        in_switch = False
        first_case = False
        for raw in body.splitlines():
            stripped = raw.lstrip('\t')
            tabs = len(raw) - len(stripped)
            if not stripped:
                continue
            if stripped.startswith('var/chdir ='):
                lines.append('    chdir = exit_direction')
                continue
            if stripped == 'switch(dir)':
                in_switch = True
                first_case = True
                continue
            if in_switch and tabs <= 1:
                in_switch = False
            if in_switch and tabs == 3 and stripped.startswith('if ('):
                cond = stripped[4:-1]
                kw = 'if' if first_case else 'elif'
                first_case = False
                lines.append('    ' * (tabs - 1) + f'{kw} src.dir == {cond}:')
                continue
            if in_switch and tabs > 3:
                tabs -= 1
            stmt = stripped
            stmt = stmt.replace('FALSE', 'False').replace('TRUE', 'True')
            stmt = re.sub(r'\b(dir|w_front|w_back|w_left|w_right)\b', r'src.\1', stmt)
            stmt = stmt.replace('&&', ' and ').replace('!= ""', '!= ""')
            stmt = re.sub(r'!(?!=)', 'not ', stmt)
            if stmt.startswith('if '):
                stmt += ':'
            lines.append('    ' * tabs + stmt)
        ns = {'NORTH': NORTH, 'SOUTH': SOUTH, 'EAST': EAST, 'WEST': WEST}
        fn_src = 'def check_exit(src, exit_direction):\n' + '\n'.join(lines) + '\n'
        exec(fn_src, ns)
        check_exit = ns['check_exit']
        from types import SimpleNamespace
        closed = [None, 'wall', False, True, 0, 10, False, False, False]
        opened = [None, 'wall', False, True, 0, 10, True, True, False]
        empty = [None, '', False, False, 0, 0, False, False, False]
        def face_wall(frame_dir, side):
            mapping = {
                NORTH: {NORTH: 'w_front', SOUTH: 'w_back', WEST: 'w_left', EAST: 'w_right'},
                SOUTH: {NORTH: 'w_back', SOUTH: 'w_front', WEST: 'w_right', EAST: 'w_left'},
                WEST: {NORTH: 'w_right', SOUTH: 'w_left', WEST: 'w_front', EAST: 'w_back'},
                EAST: {NORTH: 'w_left', SOUTH: 'w_right', WEST: 'w_back', EAST: 'w_front'},
            }
            return mapping[frame_dir][side]
        for frame_dir in (NORTH, SOUTH, EAST, WEST):
            # Open frame allows all 8 directions, denies 0.
            f = SimpleNamespace(dir=frame_dir, w_front=empty, w_back=empty, w_left=empty, w_right=empty)
            self.assertFalse(check_exit(f, 0))
            for chdir in (NORTH, SOUTH, EAST, WEST, NORTHEAST, NORTHWEST, SOUTHEAST, SOUTHWEST):
                self.assertTrue(check_exit(f, chdir))
            # Closing a single cardinal face blocks that cardinal and both diagonals touching it.
            for blocked_side in (NORTH, SOUTH, EAST, WEST):
                walls = {'w_front': empty, 'w_back': empty, 'w_left': empty, 'w_right': empty}
                walls[face_wall(frame_dir, blocked_side)] = closed
                f = SimpleNamespace(dir=frame_dir, **walls)
                for chdir in (NORTH, SOUTH, EAST, WEST, NORTHEAST, NORTHWEST, SOUTHEAST, SOUTHWEST):
                    self.assertEqual(check_exit(f, chdir), not bool(chdir & blocked_side), (frame_dir, blocked_side, chdir))
                # Opening that wall restores passage.
                walls[face_wall(frame_dir, blocked_side)] = opened
                f = SimpleNamespace(dir=frame_dir, **walls)
                for chdir in (NORTH, SOUTH, EAST, WEST, NORTHEAST, NORTHWEST, SOUTHEAST, SOUTHWEST):
                    self.assertTrue(check_exit(f, chdir))
        # Non-cardinal frame dir returns FALSE.
        f = SimpleNamespace(dir=NORTHEAST, w_front=empty, w_back=empty, w_left=empty, w_right=empty)
        self.assertFalse(check_exit(f, NORTH))


if __name__ == '__main__':
    unittest.main()
