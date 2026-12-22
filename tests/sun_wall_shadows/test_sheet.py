"""The wall shadow sheet always matches the script that draws it and the game code that reads it.

Offline, needs Pillow: python3 -m unittest tests/sun_wall_shadows/test_sheet.py
"""
import importlib.util
from pathlib import Path
import re
import unittest

from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
SCRIPT = ROOT / "tests/sprites/create_sun_wall_shadow.py"
SOURCE = (ROOT / "code/modules/1713/sun_wall_shadows.dm").read_text(encoding="utf-8")
spec = importlib.util.spec_from_file_location("create_sun_wall_shadow", SCRIPT)
sheet_script = importlib.util.module_from_spec(spec)
spec.loader.exec_module(sheet_script)


class Sheet(unittest.TestCase):
    def test_committed_sheet_is_what_the_script_draws(self):
        drawn, description = sheet_script.draw()
        with Image.open(sheet_script.OUTPUT) as committed:
            again = "run python3 tests/sprites/create_sun_wall_shadow.py and commit the sheet"
            self.assertEqual(committed.info["Description"], description, again)
            self.assertEqual(committed.size, drawn.size, again)
            self.assertEqual(committed.convert("RGBA").tobytes(), drawn.tobytes(), again)

    def test_game_uses_the_same_grid(self):
        cells = re.search(r"#define SUN_WALL_SAMPLES (\d+)", SOURCE)
        self.assertEqual(int(cells[1]), sheet_script.CELLS)
        self.assertIn(str(sheet_script.OUTPUT.relative_to(ROOT)), SOURCE)

    def test_game_never_builds_an_icon(self):
        code = re.sub(r"//.*", "", SOURCE)
        self.assertNotRegex(code, r"new\s*/icon|\bicon\(|DrawBox|\.Blend\(|/icon/")


if __name__ == "__main__":
    unittest.main()
