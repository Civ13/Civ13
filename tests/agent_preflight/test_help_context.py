"""agent_preflight's Help context check fails a recipe Help can no longer fit."""
import importlib.util
import json
from pathlib import Path
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[2]
spec = importlib.util.spec_from_file_location('agent_preflight_for_test', ROOT / 'scripts/agent_preflight.py')
preflight = importlib.util.module_from_spec(spec)
spec.loader.exec_module(preflight)

GATES = ('Legacy research I/M/M: 0/16/21; maximum era ordinal 8; time 80 deciseconds; category armor; '
         'one per turf 0; floor 1; supplied material null. Research-node and map gates also apply.')


def recipe(extra):
    return {'id': 'r1', 'name': 'test lames', 'kind': 'Material / global', 'conditions': GATES + extra}


class HelpContextCheckTests(unittest.TestCase):
    def check(self, recipes):
        with tempfile.TemporaryDirectory() as folder:
            atlas = Path(folder) / 'atlas.json'
            atlas.write_text(json.dumps({'recipes': recipes}), encoding='utf-8')
            return preflight.help_context_check(atlas)

    def test_installed_atlas_fits(self):
        self.assertEqual(preflight.help_context_check(ROOT / 'UI/crafting-atlas.json'), 0)

    def test_short_notes_pass(self):
        self.assertEqual(self.check([recipe(' Laced with 2 sinew, rope or twine.')]), 0)

    def test_notes_past_the_limit_fail(self):
        # The #9005 shape: several long notes pushed the gates out of Help's context.
        self.assertEqual(self.check([recipe(' Tools held, worn or at your feet: knife; reused.' * 4)]), 1)


if __name__ == '__main__':
    unittest.main()
