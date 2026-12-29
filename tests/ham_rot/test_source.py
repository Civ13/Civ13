"""Raw ham ageing: source contracts. Behaviour is in probe.dm:

    python3 tests/ham_rot/test_source.py
    python3 tests/ecology_spawning/run_linux.py . tests/ham_rot/probe.dm
"""
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
SOURCE = (ROOT / 'code/modules/1713/complex_production.dm').read_text(encoding='utf-8')


def block(header):
    return SOURCE.split('\n' + header + '\n', 1)[1].split('\n\n', 1)[0]


class HamRot(unittest.TestCase):
    def test_raw_ham_is_food_that_rots(self):
        ham = block('/obj/item/weapon/pigleg')
        self.assertIn('parent_type = /obj/item/weapon/reagent_containers/food', ham)
        self.assertIn('decay = 15*600', ham)
        self.assertIn('rots = TRUE', ham)

    def test_cured_ham_keeps(self):
        for header in ('/obj/item/weapon/pigleg/salted',
                       '/obj/item/weapon/reagent_containers/food/snacks/curedham'):
            self.assertRegex(block(header), r'(?m)^\tdecay = 0\b')

    def test_spoiled_meat_is_refused(self):
        for header in ('/obj/structure/salting_container/attackby(', '/obj/structure/meat_grinder/attackby('):
            body = SOURCE.split(header, 1)[1].split('\n/', 1)[0]
            self.assertIn('is_rotten_meat(W)', body)

    def test_every_ground_batch_records_its_age(self):
        body = SOURCE.split('/obj/structure/meat_grinder/attackby(', 1)[1].split('\n/', 1)[0]
        self.assertEqual(len(re.findall(r'input_age = age', body)), body.count('icon_state = full_state'))


if __name__ == '__main__':
    unittest.main()
