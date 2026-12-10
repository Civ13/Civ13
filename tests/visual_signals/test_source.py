"""Source contracts for visual signalling (flags, semaphore, heliograph, lamp)."""
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[2]
SRC = (ROOT / 'code/modules/1713/visual_signals.dm').read_text(encoding='utf-8')
NODES = (ROOT / 'code/modules/research_tree/research_node.dm').read_text(encoding='utf-8')
RECIPES = (ROOT / 'config/crafting/material_recipes_global.txt').read_text(encoding='utf-8')
DME = (ROOT / 'civ13.dme').read_text(encoding='utf-8')

GATES = {
    '/obj/item/signal_flags': 'wagons_ships',
    '/obj/structure/semaphore_tower': 'optics_instruments',
    '/obj/item/flash_signaller/heliograph': 'field_artillery',
    '/obj/item/flash_signaller/signal_lamp': 'electricity',
}


def body(head):
    return SRC.split(head, 1)[1].split('\n/', 1)[0]


class VisualSignalsTest(unittest.TestCase):
    def test_gated_by_era_and_craftable(self):
        for path, node in GATES.items():
            self.assertIn(f'"{path}" = "{node}"', NODES)
            self.assertRegex(RECIPES, rf'(?m)^RECIPE: [^,]+,[^,]+,{re.escape(path)},')

    def test_compiled_and_defines_undone(self):
        self.assertIn('#include "code\\modules\\1713\\visual_signals.dm"', DME)
        for name in set(re.findall(r'(?m)^#define (\w+)', SRC)):
            self.assertIn(f'#undef {name}', SRC)

    def test_watchers_are_outdoors_on_the_level_and_in_range(self):
        send = body('/proc/visual_signal_send(')
        for term in ('H.z != T.z', 'signal_fire_open_sky(H)', 'signal_fire_can_see(H)', 'dist > reach'):
            self.assertIn(term, send)
        self.assertIn('reach *= 2', send)

    def test_heliograph_needs_sun_and_lamp_does_not(self):
        self.assertIn('needs_sun = TRUE', body('/obj/item/flash_signaller/heliograph\n'))
        self.assertNotIn('needs_sun', body('/obj/item/flash_signaller/signal_lamp\n'))
        self.assertIn('needs_sun && !visual_signal_daylight()', body('/obj/item/flash_signaller/attack_self('))

    def test_heliograph_rechecks_daylight_before_delivering(self):
        attack = body('/obj/item/flash_signaller/attack_self(')
        _, wait, finish = attack.partition('var/done = do_after(')
        self.assertTrue(wait, 'The flash should finish before delivery.')
        before_delivery, delivery, _ = finish.partition('	visual_signal_report(')
        self.assertTrue(delivery, 'A completed flash should report delivery.')
        self.assertRegex(
            before_delivery,
            r'(?m)^\tif \(needs_sun && !visual_signal_daylight\(\)\)\n'
            r'\t\tto_chat\(.*\)\n\t\treturn$',
        )

    def test_tower_reads_only_towers_in_sight_by_day(self):
        sight = body('/obj/structure/semaphore_tower/proc/towers_in_sight(')
        self.assertIn('O.z != T.z', sight)
        self.assertIn('signal_fire_open_sky(O)', sight)
        self.assertIn('!visual_signal_daylight()', body('/obj/structure/semaphore_tower/proc/send('))

    def test_tower_only_announces_a_relay_to_outdoor_watchers(self):
        receive = body('/obj/structure/semaphore_tower/proc/receive(')
        self.assertIn('received += list(list("text" = msg, "line" = line))', receive)
        self.assertIn(
            'for (var/mob/living/human/H in range(VSIGNAL_TOWER_WATCH, src))\n'
            '\t\tif (signal_fire_can_see(H) && signal_fire_open_sky(H))\n'
            '\t\t\tto_chat(H, line)',
            receive,
        )

    def test_tower_state_is_never_saved_and_registry_is_lazy(self):
        self.assertIn('var/tmp/list/received = null', SRC)
        self.assertIn('var/global/list/semaphore_towers = null', SRC)
        self.assertIn('LAZYREMOVE(semaphore_towers, src)', body('/obj/structure/semaphore_tower/Destroy('))

    def test_messages_are_sanitized_and_capped(self):
        self.assertIn('sanitize(text, VSIGNAL_MAX_LENGTH)', body('/proc/visual_signal_clean('))

    def test_sprites_exist(self):
        for path in ('icons/obj/visual_signals.dmi', 'icons/obj/structures/semaphore_tower.dmi'):
            self.assertTrue((ROOT / path).exists(), path)


if __name__ == '__main__':
    unittest.main()
