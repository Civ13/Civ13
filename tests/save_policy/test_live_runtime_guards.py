"""Regression guards for live client-disconnect and autoassembler runtimes.

Covers:
- NanoUI on_close_winset() guards user and user.client before and inside spawn(2).
- Region relay prepare_player_link() guards C after yielding calls before reading
  C.mob or C.ckey.
- Autoassembler guards QDELETED(src)/!loc in spawn(10), deletes orphaned
  autoassemblers on !central, deduplicates frames against A/AA instead of src,
  guards central.axis.engine before attaching a fueltank, and compares license
  plate axis against central.axis instead of src.
"""
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[2]
NANOUI_SOURCE = ROOT / 'code/modules/nano/_nanoui.dm'
RELAY_SOURCE = ROOT / 'code/modules/persistence/region_relay.dm'
AUTOASSEMBLER_SOURCE = ROOT / 'code/game/objects/effects/autoassembler.dm'


def proc_body(text, header):
    after = text.split(header, 1)[1]
    return re.split(r'\n/(?!/)', after, maxsplit=1)[0]


class LiveRuntimeGuardsTest(unittest.TestCase):
    def test_nanoui_on_close_winset_guards_user_and_client(self):
        body = proc_body(
            NANOUI_SOURCE.read_text(encoding='utf-8'),
            '/datum/nanoui/proc/on_close_winset()',
        )
        self.assertRegex(
            body,
            re.compile(
                r'^\tif \(!user \|\| !user\.client\)\n\t\treturn\n'
                r'.*?\tspawn\(2\)\n'
                r'\t\tif \(!user \|\| !user\.client\)\n\t\t\treturn\n'
                r'\t\twinset\(user\.client,',
                re.M | re.S,
            ),
        )

    def test_region_relay_prepare_player_link_guards_client_after_yields(self):
        body = proc_body(
            RELAY_SOURCE.read_text(encoding='utf-8'),
            '/datum/shard_group/proc/prepare_player_link(client/C, id, wake = TRUE, expected_slot = 0)',
        )
        self.assertRegex(
            body,
            re.compile(
                r'refresh_peer\(id\)\n'
                r'\t\tif\(peer\["state"\] != "UP"\)\n'
                r'\t\t\tif\(!C\)\n'
                r'\t\t\t\treturn FALSE\n'
                r'\t\t\tvar/why = wake_peer\(id, C\.mob\)',
            ),
        )
        self.assertRegex(
            body,
            re.compile(
                r'if\(!reply \|\| !reply\["ok"\]\)\n'
                r'\t\tif\(!C\)\n'
                r'\t\t\treturn FALSE\n'
                r'\t\tlog_game\("Region relay: could not route \[C\.ckey\] to \[id\]\."\)',
            ),
        )

    def test_autoassembler_orphan_and_reference_guards(self):
        body = proc_body(
            AUTOASSEMBLER_SOURCE.read_text(encoding='utf-8'),
            '/obj/effect/autoassembler/New()',
        )
        self.assertRegex(
            body,
            re.compile(
                r'\tspawn\(10\)\n'
                r'\t\tif \(QDELETED\(src\) \|\| !loc\)\n'
                r'\t\t\treturn\n'
                r'\t\tvar/rangeto = range\(rangef,loc\)',
            ),
        )
        self.assertRegex(
            body,
            re.compile(
                r'\t\tif \(!central\)\n'
                r'\t\t\tworld\.log << "<b>Axis error! \(\[x\],\[y\]\)</b>"\n'
                r'\t\t\tqdel\(src\)\n'
                r'\t\t\treturn',
            ),
        )
        self.assertIn(
            'if (F == A)\n\t\t\t\t\t\tfound = TRUE\n\t\t\t\tif (!found)\n\t\t\t\t\tcentral.axis.components += A',
            body,
        )
        self.assertIn(
            'if (F == AA)\n\t\t\t\t\t\tfound = TRUE\n\t\t\t\tif (!found)\n\t\t\t\t\tcentral.axis.components += AA',
            body,
        )
        self.assertNotIn('if (F == src)', body)
        self.assertIn(
            'if (central.axis.engine)\n\t\t\t\t\tSET_LAZY_ON(central.axis.engine, fueltank, E)',
            body,
        )
        self.assertIn('if (!LP.axis || LP.axis != central.axis)', body)
        self.assertNotIn('LP.axis != src', body)


if __name__ == '__main__':
    unittest.main()
