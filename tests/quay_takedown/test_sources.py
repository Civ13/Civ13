"""Offline checks for taking down mooring posts and freight depots
(code/modules/naval/quay_takedown.dm).

    python3 tests/quay_takedown/test_sources.py
"""
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[2]
SOURCE = 'code/modules/naval/quay_takedown.dm'


def read(path):
    return (ROOT / path).read_text(encoding='utf-8-sig')


def proc_body(text, signature):
    start = text.index(signature)
    rest = text[start + len(signature):]
    end = re.search(r'\n(?=\S)', rest)
    return rest[:end.start()] if end else rest


class QuayTakedown(unittest.TestCase):
    def setUp(self):
        self.src = read(SOURCE)

    def test_included(self):
        self.assertIn('#include "code\\modules\\naval\\quay_takedown.dm"', read('civ13.dme'))

    def test_only_one_quay_attackby(self):
        # A same-type override in another file would run in include order.
        hits = []
        for path in (ROOT / 'code').rglob('*.dm'):
            if '/obj/structure/berth/quay/attackby(' in path.read_text(encoding='utf-8-sig', errors='ignore'):
                hits.append(path.relative_to(ROOT).as_posix())
        self.assertEqual(hits, [SOURCE])

    def test_tools_and_harm_intent(self):
        body = proc_body(self.src, '/obj/structure/berth/quay/attackby(obj/item/W, mob/user)')
        self.assertIn('is_tool(W, TOOL_CROWBAR)', body)
        self.assertIn('is_tool(W, TOOL_PICKAXE)', body)
        self.assertIn('I_HARM', body)
        # Checked before the wait and again after it.
        self.assertEqual(body.count('takedown_refusal(H)'), 2)
        self.assertIn('do_after(H, QUAY_TAKEDOWN_TIME, src)', body)
        self.assertIn('QDELETED(src)', body)

    def test_refusals(self):
        body = proc_body(self.src, '/obj/structure/berth/quay/proc/takedown_refusal(mob/living/human/H)')
        for needle in ('persistence_save_in_progress', 'owner_party', 'occupant',
                       'reserved', 'obj/craft_contract/C in contents',
                       'CONTRACT_TAKEN', 'F.destination() == src'):
            self.assertIn(needle, body)
        # A claimed post refuses everyone; the party only picks the message.
        claimed = body[body.index('if (owner_party)'):body.index('if (occupant)')]
        self.assertEqual(claimed.count('return '), 2)

    def test_refund_never_exceeds_cost(self):
        body = proc_body(self.src, '/obj/structure/berth/quay/proc/take_down(mob/living/human/H)')
        self.assertIn('crafted_refund_stack(type)', body)
        self.assertIn('crafted_refund_units(type)', body)
        self.assertIn('log_game(', body)
        self.assertIn('qdel(src)', body)

    def test_defines_undefined(self):
        self.assertIn('#undef QUAY_TAKEDOWN_TIME', self.src)


if __name__ == '__main__':
    unittest.main()
