"""Offline wiring checks for secure communications (code/modules/1713/secure_comms.dm).

The native probe (probe.dm, run with tests/ecology_spawning/run_linux.py)
checks the behaviour.
"""
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]


def read(path):
    return (ROOT / path).read_text(encoding='utf-8-sig')


class Wiring(unittest.TestCase):
    def test_included(self):
        self.assertIn('#include "code\\modules\\1713\\secure_comms.dm"', read('civ13.dme'))

    def test_gated_and_craftable(self):
        nodes = read('code/modules/research_tree/research_node.dm')
        recipes = read('config/crafting/material_recipes_global.txt')
        for path, node in (('/obj/structure/cipher_machine', 'electricity'), ('/obj/structure/radio_jammer', 'mechanized_war'),
                           ('/obj/item/voice_scrambler', 'electronic_computing'), ('/obj/item/listening_bug', 'electronic_computing'),
                           ('/obj/item/bug_receiver', 'electronic_computing')):
            self.assertIn('"%s" = "%s"' % (path, node), nodes)
            self.assertIn(',%s,' % path, recipes)

    def test_art_present(self):
        self.assertTrue((ROOT / 'icons/obj/secure_comms.dmi').exists())
        self.assertTrue((ROOT / 'tests/sprites/create_secure_comms.py').exists())

    def test_hooks(self):
        self.assertIn('message = radio_scrambled_text(origin, destination, message)', read('code/game/mob/hear_say.dm'))
        self.assertIn('if (radio_jammed(origin) || radio_jammed(destination))', read('code/game/mob/hear_say.dm'))
        radio = read('code/modules/1713/radio.dm')
        self.assertIn('civ_relay_outbound(R:freq, speaker, radio_scrambled_text(R, null, msg), verbage)', radio)
        self.assertIn('radio_scrambler_attackby(src, W, user)', radio)
        self.assertIn('radio_scrambler_attackby(src, W, user)', read('code/modules/1713/gem_science.dm'))
        self.assertIn('listening_bugs_hear(src, message, verb, speaking, hear)', read('code/game/mob/living/say.dm'))


if __name__ == '__main__':
    unittest.main()
