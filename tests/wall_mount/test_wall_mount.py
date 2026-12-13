"""Source checks for wall-mounted furniture (code/game/objects/structures/wall_mount.dm).

The native probe (run.py) checks the behaviour; these keep the wiring that
the probe cannot see from drifting: both wrench helpers ask wall_mount_holds()
before unfastening, the file is compiled, the state stays plain numbers the
map object saver keeps, and each plumbing fixture's offset still matches the
gap its picture leaves against the wall.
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


FIXTURES = ('/obj/structure/sink', '/obj/structure/toilet', '/obj/structure/urinal', '/obj/structure/shower')
FREE_STANDING = ('/obj/structure/sink/puddle', '/obj/structure/sink/well', '/obj/structure/sink/aqueduct_fountain',
                 '/obj/structure/toilet/pit_latrine', '/obj/structure/toilet/outhouse', '/obj/structure/shower/bathtub')
# Fixture pictures: the icon state each draws and the gap the probe expects for a wall on N/S/E/W.
FIXTURE_OFFSETS = {
    '/obj/structure/sink': ('sink', {'N': 0, 'S': 0, 'E': 14, 'W': 14}),
    '/obj/structure/sink/kitchen': ('sink_alt', {'N': 0, 'S': 0, 'E': 12, 'W': 12}),
    '/obj/structure/toilet': ('toilet10', {'N': 0, 'S': 1, 'E': 0, 'W': 0}),
    '/obj/structure/urinal': ('urinal', {'N': 0, 'E': 0, 'W': 0}),
    '/obj/structure/shower': ('shower', {'N': 0, 'S': 0, 'E': 0, 'W': 0}),
}
DMI_DIRS = ('S', 'N', 'E', 'W')  # frame order inside a 4-dir state
OPPOSITE = {'N': 'S', 'S': 'N', 'E': 'W', 'W': 'E'}


def dmi_frames(path, wanted):
    """{state: {dir letter: RGBA frame}} for the 4-dir states in `wanted`."""
    from PIL import Image
    im = Image.open(path)
    meta = im.info['Description']
    width = int(re.search(r'width = (\d+)', meta).group(1))
    height = int(re.search(r'height = (\d+)', meta).group(1))
    cols = im.size[0] // width
    index, frames = 0, {}
    for match in re.finditer(r'state = "([^"]*)"\n\tdirs = (\d+)\n\tframes = (\d+)', meta):
        name, dirs, count = match.group(1), int(match.group(2)), int(match.group(3))
        if name in wanted and dirs == 4:
            frames[name] = {}
            for k, letter in enumerate(DMI_DIRS):
                x, y = ((index + k) % cols) * width, ((index + k) // cols) * height
                frames[name][letter] = im.crop((x, y, x + width, y + height)).convert('RGBA')
        index += dirs * count
    return frames, width, height


def picture_gap(frame, wall, width, height):
    """Transparent pixels between the picture and the tile edge on the wall's side, or None for a blank picture."""
    box = frame.getbbox()
    if box is None:
        return None
    left, top, right, bottom = box
    return {'N': top, 'S': height - bottom, 'W': left, 'E': width - right}[wall]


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


    def test_fixtures_get_the_action_and_free_standing_kinds_do_not(self):
        for path in FIXTURES:
            self.assertIn(f'{path}\n\twall_mountable = TRUE\n\twall_fixture = TRUE', self.source, path)
            self.assertIn(f'WALL_MOUNT_VERB({path})', self.source, path)
        for path in FREE_STANDING:
            self.assertIn(f'{path}\n\twall_mountable = FALSE', self.source, path)
        closet = (ROOT / 'code/game/objects/structures/watercloset.dm').read_text(encoding='utf-8')
        for path in ('/obj/structure/sink/New()', '/obj/structure/toilet/New()', '/obj/structure/shower/New()',
                     '/obj/structure/toilet/pit_latrine/New()', '/obj/structure/toilet/outhouse/New()'):
            self.assertIn('wall_mount_verb_check()', proc(closet, path), path)

    def test_fixture_pictures_keep_the_probe_offsets(self):
        # The game measures each picture at run time (wall_mount_picture_gap); the native probe
        # expects these numbers, so a redrawn sprite fails here first with a clear message.
        frames, width, height = dmi_frames(ROOT / 'icons/obj/watercloset.dmi', {v[0] for v in FIXTURE_OFFSETS.values()})
        for path, (state, offsets) in FIXTURE_OFFSETS.items():
            for wall, expected in offsets.items():
                # A fixture on a wall faces away from it, so it draws the opposite direction's picture.
                gap = picture_gap(frames[state][OPPOSITE[wall]], wall, width, height)
                self.assertEqual(gap, expected, f'{path} on a {wall} wall: picture gap {gap}, probe expects {expected}')
        self.assertIsNone(picture_gap(frames['urinal']['N'], 'S', width, height))
        self.assertIn('return side != SOUTH', proc(self.source, '/obj/structure/urinal/wall_mount_faces('))

    def test_offset_never_passes_the_picture_margin(self):
        body = proc(self.source, '/obj/structure/proc/wall_mount_offset(')
        self.assertIn('wall_mount_picture_gap(icon, wall_mount_picture_state(), dir, side)', body)
        self.assertIn('min(WALL_MOUNT_OFFSET, gap)', body)
        self.assertIn('return "toilet10"', proc(self.source, '/obj/structure/toilet/wall_mount_picture_state('))

    def test_fixtures_back_onto_walls_when_built_or_placed(self):
        stack = (ROOT / 'code/game/objects/items/stacks/stack.dm').read_text(encoding='utf-8')
        self.assertIn('wall_fixture_after_build(O, user)', stack)
        self.assertLess(stack.index('O.set_dir(stairs_down ? stairs_down[2] : user.dir)'), stack.index('wall_fixture_after_build(O, user)'))
        points = (ROOT / 'code/modules/1713/machinery/power_points.dm').read_text(encoding='utf-8')
        self.assertIn('wall_fixture_spawn_settle()', proc(points, '/obj/structure/on_runtime_spawn()'))
        self.assertIn('wall_mount_is_wall(', proc(points, '/obj/structure/power_point/outlet/proc/face_wall('))
        apply = proc(self.source, '/obj/structure/proc/wall_mount_apply(')
        self.assertLess(apply.index('wall_mount_turn(side)'), apply.index('wall_mount_offset(side)'))


    def test_outlet_draws_on_its_wall(self):
        frames, width, height = dmi_frames(ROOT / 'icons/obj/power_distribution.dmi', {'wall_outlet', 'wall_outlet_live'})
        body = proc((ROOT / 'code/modules/1713/machinery/power_points.dm').read_text(encoding='utf-8'),
                    '/obj/structure/power_point/outlet/proc/face_wall(')
        shifts = {'E': int(re.search(r'\(d == EAST\) \? (\d+)', body).group(1)),
                  'W': int(re.search(r'\(d == WEST\) \? -(\d+)', body).group(1)),
                  'N': int(re.search(r'\(d == NORTH\) \? (\d+)', body).group(1)),
                  'S': int(re.search(r'\(d == SOUTH\) \? -(\d+)', body).group(1))}
        for state in ('wall_outlet', 'wall_outlet_live'):
            for wall, shift in shifts.items():
                # The outlet faces its wall; the shift moves the picture's room-side edge onto the tile edge.
                left, top, right, bottom = frames[state][wall].getbbox()
                room_edge = {'N': bottom, 'S': height - top, 'E': width - left, 'W': right}[wall]
                self.assertEqual(shift, room_edge, f'{state} on a {wall} wall')
        self.assertIn('pixel_x = initial(pixel_x)', body)

if __name__ == '__main__':
    unittest.main()
