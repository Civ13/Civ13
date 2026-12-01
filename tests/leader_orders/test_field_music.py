"""Volley order and field music (drum, fife, bugle): source contract checks.

    python3 tests/leader_orders/test_field_music.py
Native checks are in tests/leader_orders/probe.dm (run.py).
"""
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]


def read(path):
    return (ROOT / path).read_text(encoding='utf-8')


class FieldMusicSource(unittest.TestCase):
    def test_included_after_leader_orders(self):
        self.assertIn('leader_orders.dm"\n#include "code\\modules\\1713\\military_music.dm"', read('civ13.dme'))

    def test_volley_routes_through_the_replacement_rule(self):
        text = read('code/modules/1713/leader_orders.dm')
        receive = text.split('/mob/living/human/proc/receive_leader_order(', 1)[1].split('\n/', 1)[0]
        volley = receive.split('if (LEADER_ORDER_VOLLEY)\n\t\t\t', 1)[1]
        self.assertIn('leader_order_replaces(world.time, order_focus_strength, order_focus_until, volley, until)', volley)
        self.assertIn('duration = min(duration, LEADER_ORDER_VOLLEY_TIME)', receive)
        self.assertIn('"Volley"', text)

    def test_heard_orders_are_runtime_only(self):
        text = read('code/modules/1713/leader_orders.dm')
        for var in ('order_heard', 'order_heard_strength', 'order_heard_until'):
            self.assertIn('/mob/living/human/var/tmp/' + var, text)
            self.assertIn('"' + var + '"', text)

    def test_gates_and_sprites(self):
        nodes = read('code/modules/research_tree/research_node.dm')
        for item in ('drum', 'fife', 'bugle'):
            self.assertIn('"/obj/item/field_music/%s" = "gunsmithing"' % item, nodes)
        self.assertTrue((ROOT / 'icons/obj/military_music.dmi').exists())
        self.assertTrue((ROOT / 'tests/sprites/create_military_music.py').exists())


if __name__ == '__main__':
    unittest.main()
