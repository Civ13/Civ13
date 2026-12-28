"""Exercise the gong's wrench branch with controlled timed-action completion."""
import sys
import unittest
from pathlib import Path
from types import SimpleNamespace

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / 'tests' / 'save_movement'))
import source_adapter


def wrench_action(wait):
    """The shared timed wrench action (code/_helpers/tools.dm), which the gong calls."""
    source = (ROOT / 'code/_helpers/tools.dm').read_text()
    start = source.index('/obj/proc/timed_toggle_anchor(')
    end = source.index('\n\n', start)
    # Keep the control flow from the wait on; what is above it checks wards and wall mounts and prints.
    lines = source[start:end].splitlines()
    first = next(i for i, line in enumerate(lines) if 'do_after(' in line)
    body = ['\tvar/was_anchored = anchored']
    for line in lines[first:]:
        if line.strip().startswith(('visible_message(', 'playsound(')):
            line = line[:len(line) - len(line.lstrip('\t'))] + 'notice()'
        body.append(line)
    fixture = '/gong/wrench()\n' + '\n'.join(body) + '\n'
    old_fields = source_adapter.FIELDS
    try:
        source_adapter.FIELDS += ('anchored',)
        return source_adapter.project(fixture, '/gong/wrench', 'src, user, delay',
                                      {'do_after': wait, 'notice': lambda: None, 'QDELETED': lambda thing: False,
                                       'bolts_down': lambda user: False, 'anchor_toggled': lambda: None}, method=True)
    finally:
        source_adapter.FIELDS = old_fields


class GongFasteningTests(unittest.TestCase):
    def test_two_actors_cannot_reverse_each_others_completed_action(self):
        for initial in (True, False):
            with self.subTest(initial=initial):
                gong = SimpleNamespace(anchored=initial)
                def wait(actor, delay, target):
                    if actor == 'first':
                        action(target, 'second', 50)
                    return True
                action = wrench_action(wait)
                action(gong, 'first', 50)
                self.assertEqual(gong.anchored, not initial)

    def test_gong_uses_the_shared_action(self):
        source = (ROOT / 'code/game/objects/structures/gong.dm').read_text()
        self.assertIn('if (istype(I, /obj/item/weapon/wrench))\n\t\t\ttimed_toggle_anchor(H)\n\t\t\treturn\n', source)

    def test_cancelled_action_does_not_change_fastening(self):
        gong = SimpleNamespace(anchored=True)
        wrench_action(lambda *args: False)(gong, 'actor', 50)
        self.assertTrue(gong.anchored)


if __name__ == '__main__':
    unittest.main()
