"""Check the player lifecycle around the native turret presentation probe."""
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[2]


class TurretRendering(unittest.TestCase):
    def test_human_life_refreshes_turrets(self):
        life = (ROOT / "code/game/mob/living/carbon/human/human_life.dm").read_text()
        self.assertIn("\n\tprocess_turret_roofs()\n", life)

    def test_login_discards_the_cache_when_clearing_client_images(self):
        login = (ROOT / "code/game/mob/login.dm").read_text()
        self.assertRegex(login, re.compile(
            r"^\t\tclient\.images = null[^\n]*\n\t\tclient\.turret_images_shown = null$", re.M))
