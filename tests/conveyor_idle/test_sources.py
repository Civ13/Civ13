"""Belts tick only while running; switches act when flipped (native probe: probe.dm)."""
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
SOURCE = (ROOT / 'code/modules/1713/machinery/conveyor2.dm').read_text(encoding='utf-8')


def block(header):
    start = SOURCE.index(header)
    end = SOURCE.find('\n/', start + 1)
    return SOURCE[start:end if end != -1 else None]


class ConveyorIdle(unittest.TestCase):
    def test_registries_are_lazy(self):
        # The world's global initialiser is at its size limit (civ13-global-init-limit).
        self.assertIn('var/list/conveyor_belt_registry = null', SOURCE)
        self.assertIn('var/list/conveyor_switch_registry = null', SOURCE)

    def test_lookups_use_registries_not_the_object_loop(self):
        self.assertNotRegex(SOURCE, r'in processing_objects')

    def test_only_running_belts_join_the_loop(self):
        new = block('/obj/machinery/conveyor/New(')
        self.assertNotIn('processing_objects', new)
        move = block('/obj/machinery/conveyor/proc/setmove()')
        self.assertRegex(move, r'if \(movedir && !QDELETED\(src\)\)\n\t\tprocessing_objects \|= src\n\telse\n\t\tprocessing_objects -= src')
        gate = block('/obj/machinery/conveyor/process_interval(')
        self.assertIn('if (!operating || !movedir)\n\t\treturn PROCESS_KILL', gate)

    def test_switches_apply_on_flip(self):
        self.assertNotIn('processing_objects', block('/obj/machinery/conveyor_switch/New('))
        for header in ('/obj/machinery/conveyor_switch/attack_hand(', '/obj/machinery/conveyor_switch/oneway/attack_hand('):
            with self.subTest(header=header):
                self.assertRegex(block(header), r'\n\tprocess\(\)')
        self.assertIn('PROC_REF(process)', block('/obj/machinery/conveyor_switch/after_load()'))


if __name__ == '__main__':
    unittest.main()
