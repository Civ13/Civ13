"""Source checks for wall-mounted furniture (code/game/objects/structures/wall_mount.dm).

The native probe (run.py) checks the behaviour; these keep the wiring that
the probe cannot see from drifting: both wrench helpers ask wall_mount_holds()
before unfastening, the file is compiled, and the state stays plain numbers
the map object saver keeps.
"""
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / 'code/game/objects/structures/wall_mount.dm'
HELPERS = ROOT / 'code/_helpers/tools.dm'
MOUNTABLE = ('/obj/structure/component_workbench', '/obj/structure/bookcase', '/obj/structure/filingcabinet',
             '/obj/structure/repair', '/obj/structure/research_bench', '/obj/structure/writing_desk',
             '/obj/structure/storage_container/parts_cabinet')


def proc(text, name):
    start = text.index(name)
    match = re.search(r'\n(?=[/\S])', text[start + 1:])
    return text[start:start + 1 + match.start()] if match else text[start:]


class WallMountTest(unittest.TestCase):
    def setUp(self):
        self.source = SOURCE.read_text(encoding='utf-8')

    def test_compiled(self):
        dme = (ROOT / 'civ13.dme').read_text(encoding='utf-8')
        self.assertIn('#include "code\\game\\objects\\structures\\wall_mount.dm"', dme)

    def test_wrench_helpers_refuse_fixed_pieces(self):
        helpers = HELPERS.read_text(encoding='utf-8')
        for name in ('/obj/proc/toggle_anchor(', '/obj/proc/timed_toggle_anchor('):
            body = proc(helpers, name)
            self.assertIn('if (wall_mount_holds(user))', body, name)
            self.assertLess(body.index('wall_mount_holds(user)'), body.index('anchored = !anchored'), name)

    def test_each_mountable_kind_gets_the_action(self):
        for path in MOUNTABLE:
            self.assertIn(f'{path}\n\twall_mountable = TRUE', self.source, path)
            self.assertIn(f'WALL_MOUNT_VERB({path})', self.source, path)

    def test_state_is_numbers_and_defines_are_local(self):
        self.assertIn('\tvar/wall_mountable = FALSE', self.source)
        self.assertIn('\tvar/wall_mount_dir = 0', self.source)
        self.assertNotIn('var/global', self.source)
        for define in re.findall(r'^#define (\w+)', self.source, re.M):
            self.assertIn(f'#undef {define}', self.source, define)

    def test_fixed_piece_stops_blocking_and_taken_down_restores(self):
        apply = proc(self.source, '/obj/structure/proc/wall_mount_apply(')
        self.assertIn('density = FALSE', apply)
        release = proc(self.source, '/obj/structure/proc/wall_mount_release(')
        self.assertIn('density = initial(density)', release)
        self.assertIn('pixel_x = initial(pixel_x)', release)
        self.assertIn('pixel_y = initial(pixel_y)', release)


if __name__ == '__main__':
    unittest.main()
