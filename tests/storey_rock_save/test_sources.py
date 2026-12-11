"""Rock faces left out of the save: offline seam checks.

The native probe (probe.dm, run.py) saves and loads a dug world for real.
These checks keep the hooks in place.
"""
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]


def read(path):
    return (ROOT / path).read_text(encoding='utf-8')


ROCK = read('code/modules/multiz/storey_rock.dm')
PROPS = read('code/modules/multiz/storey_rock_props.dm')
PERSIST = read('code/modules/persistence/functions.dm')


def face_type():
    return ROCK.split('/obj/structure/rock_face\n', 1)[1].split('\n\n', 1)[0]


class RockFaceSaveSources(unittest.TestCase):
    def test_faces_not_saved_by_default(self):
        self.assertIn('should_save = FALSE', face_type())

    def test_overlays_not_saved(self):
        # A vein face's overlay carries the whole mining icon file in a save.
        self.assertIn('return key == "mining" || key == "overlays" || ..()', ROCK)

    def test_only_faces_that_differ_are_kept(self):
        self.assertIn('/obj/structure/rock_face/proc/rock_face_kept()', ROCK)
        self.assertIn('should_save = rock_face_kept()', ROCK)
        self.assertIn('F.rock_face_kept_update()', PROPS)

    def test_rebuilt_after_the_era_is_back(self):
        # Veins depend on map.ordinal_age, which load_map_metadata restores after the levels.
        loadmap = PERSIST.split('load_map_metadata(', 1)[1]
        self.assertIn('storage.restore_rock_faces_after_load()', loadmap)
        self.assertLess(PERSIST.index('storage.restore_dug_levels_after_load()'),
                        PERSIST.index('storage.restore_rock_faces_after_load()'))
        self.assertIn('/map_storage/proc/restore_rock_faces_after_load()', PERSIST)
        self.assertIn('rock_faces_restore_all()', PERSIST)

    def test_old_saves_sorted_after_load(self):
        self.assertIn('LAZYADD(rock_faces_loaded, src)', ROCK)
        self.assertIn('rock_faces_loaded = null', ROCK)

    def test_rebuild_does_not_open_caverns(self):
        body = ROCK.split('/proc/rock_faces_restore(z)', 1)[1]
        self.assertIn('rock_cavern_opening = TRUE', body)
        self.assertIn('rock_cavern_opening = was_opening', body)
        self.assertNotIn('spawn(', body)


if __name__ == '__main__':
    unittest.main()
