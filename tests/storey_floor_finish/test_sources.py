"""Carpets and tiles on storey boards: offline seam checks.

The native probe (probe.dm, run.py) checks the behaviour in a real build.
These checks keep the hooks in the stack build flow in place.
"""
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]


def read(path):
    return (ROOT / path).read_text(encoding='utf-8')


STACK = read('code/game/objects/items/stacks/stack.dm')
FITTINGS = read('code/modules/multiz/storey_fittings.dm')
SUB = read('code/modules/naval/sub_storeys.dm')


class StoreyFloorFinishSources(unittest.TestCase):
    def test_stack_flow(self):
        body = STACK[STACK.index('/obj/item/stack/proc/produce_recipe('):]
        target = body.index('var/obj/structure/loft/storey_finish = ')
        first = body.index('\t\ttile_refusal = tile_build_refusal(get_turf(build_loc), recipe.result_type, user)')
        recheck = body.index('tile_refusal = storey_floor_finish_refusal(user, recipe.result_type)')
        lay = body.index('storey_finish.storey_floor_finish_lay(recipe.result_type, type, quantity * recipe.req_amount, user)')
        pay = body.index('if (use(required,')
        self.assertLess(target, first)
        self.assertLess(first, recheck)
        self.assertLess(pay, lay)
        self.assertIn('building_floor_recipe = !storey_finish && ', body)

    def test_refusal_and_hammer_hooks(self):
        self.assertIn('return storey_floor_finish_refusal(user, path)', FITTINGS)
        self.assertIn('if (storey_floor_finish_attack(W, user))', SUB)


if __name__ == '__main__':
    unittest.main()
