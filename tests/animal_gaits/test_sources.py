"""Walking animals: the gait sheets match the sprites they come from, and no code gives a walking animal a state its gait sheet lacks."""
from pathlib import Path
import re
import subprocess
import sys
import unittest

from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
ANIMALS = ROOT / 'code/game/mob/living/simple_animal'
GAITS = (ANIMALS / 'gaits.dm').read_text(encoding='utf-8')
SHEETS = ROOT / 'icons/mob/gaits'


def states(path):
    with Image.open(path) as sheet:
        text = sheet.info['Description']
    return set(re.findall(r'state = "(.*?)"', text))


class AnimalGaits(unittest.TestCase):
    def test_sheets_are_up_to_date(self):
        made = subprocess.run([sys.executable, str(ROOT / 'tests/sprites/create_animal_gaits.py'), '--check'], capture_output=True, text=True)
        self.assertEqual(made.returncode, 0, made.stdout + made.stderr)

    def test_side_views_face_opposite_ways(self):
        """The bison cow once faced right in both, and walked backwards when heading left."""
        sys.path.insert(0, str(ROOT / 'tests/sprites'))
        import create_animal_gaits as gaits
        backwards = []
        for sheet, rules in gaits.SHEETS.items():
            _, _, standing = gaits.read_sheet(ROOT / 'icons/mob' / f'{sheet}.dmi')
            for name, _, _ in gaits.moving_states(standing, rules):
                east, west = standing[name][2][gaits.EAST], standing[name][2][gaits.WEST]
                if gaits.same_view(east, west) and not gaits.same_view(east, {(-x, y): c for (x, y), c in west.items()}):
                    backwards.append(f'{sheet}: {name}')
        self.assertEqual(backwards, [])

    def test_every_sheet_is_used_and_exists(self):
        named = set(re.findall(r"return 'icons/mob/gaits/(\w+)\.dmi'", GAITS))
        self.assertEqual(named, {path.stem for path in SHEETS.glob('*.dmi')})
        for name in named:
            self.assertIn(f'"icons/mob/{name}.dmi"', GAITS)

    def test_every_walk_has_a_run_and_a_standing_state(self):
        for path in SHEETS.glob('*.dmi'):
            own = states(ROOT / 'icons/mob' / path.name)
            for state in states(path):
                if state.endswith('-run'):
                    self.assertIn(state[:-4], states(path))
                else:
                    self.assertIn(state, own, path.name)
                    self.assertIn(state + '-run', states(path))

    def test_a_new_picture_ends_the_walk_first(self):
        """In a proc of an animal that can walk, gait_stop() comes before another icon_state."""
        files = [ANIMALS / name for name in ('riding.dm', 'simple_animal.dm', 'friendly/farm_animals.dm', 'friendly/birds.dm',
                                             'hostile/bear.dm', 'hostile/wolf.dm')]
        files += [ROOT / 'code/modules/1713/horse_breeding.dm', ROOT / 'code/modules/1713/complex_animal/_helpers.dm']
        missing = []
        for path in files:
            stopped = in_proc = False
            for number, line in enumerate(path.read_text(encoding='utf-8').splitlines(), 1):
                if re.match(r'/', line) and not line.startswith('//'):
                    in_proc, stopped = '(' in line and '/New(' not in line and '/set_' not in line, False
                if 'gait_stop()' in line:
                    stopped = True
                # Life() revives a dead animal, which is not walking.
                if in_proc and re.match(r'\t+icon_state = ', line) and not stopped and 'icon_living' not in line:
                    missing.append(f'{path.name}:{number} {line.strip()}')
        self.assertEqual(missing, [])

    def test_the_picture_changes_before_the_slide_starts(self):
        draw = (ANIMALS / 'smooth_draw.dm').read_text(encoding='utf-8')
        for name in ('npc_smooth_pulse', 'npc_tile_step_slide'):
            body = draw[draw.index(f'/proc/{name}('):].split('\n/', 1)[0]
            self.assertLess(body.index('gait_moved('), body.index('npc_smooth_slide('))

    def test_complex_animal_wander_and_dog_process_guards(self):
        animal = (ROOT / 'code/modules/1713/complex_animal/__complex_animal.dm').read_text(encoding='utf-8')
        wander = animal.split('var/list/possible_wander_locations = list()\n', 1)[1].split('possible_wander_locations += T', 1)[0]
        self.assertIn('var/blocked = FALSE', wander)
        self.assertIn('if (AM != src && AM.density)\n\t\t\t\t\t\t\t\tblocked = TRUE\n\t\t\t\t\t\t\t\tbreak', wander)
        self.assertIn('if (blocked)\n\t\t\t\t\t\t\tcontinue', wander)
        dog = (ROOT / 'code/processes/dog.dm').read_text(encoding='utf-8')
        self.assertIn('if (QDELETED(dog.walking_to) || !isturf(dog.loc) || dog.z != dog.walking_to.z)', dog)
        self.assertIn('if (QDELETED(dog.walking_to))\n\t\t\t\t\t\t\tSET_LAZY_ON(dog, walking_to, null)', dog)
        self.assertIn('if (!target || target.density)\n\t\t\t\t\t\t\tcontinue', dog)


if __name__ == '__main__':
    unittest.main()
