"""Offline checks for memory extraction: reading, joining and comparing copies.
The copying itself runs on the engine in tests/snapshot_custody/run.py."""
import contextlib
import io
import json
from pathlib import Path
import stat
import sys
import tempfile
import unittest
from unittest import mock

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / 'tools/agent-control'))
import extract  # noqa: E402

SOURCE = (ROOT / 'code/modules/agent_control/agent_extract.dm').read_text(encoding='utf-8')


def rows(crate='[0x1]', jar='[0x2]', amount=5, lost='[0x9]'):
    return [
        {'ref': crate, 'type': '/obj/crate', 'depth': 0, 'saved': 1, 'name': 'crate', 'at': [1, 2, 3],
         'contents': {'list_len': 1, 'list': [jar]}, 'vars': {'thrower': {'ref': lost, 'type': '/mob'}}, 'dropped': ['thrower']},
        {'ref': crate, 'more': 1, 'vars': {'late': 1}, 'dropped': ['late']},
        {'ref': jar, 'type': '/obj/jar', 'depth': 1, 'saved': 0, 'from': [crate, 'contents'], 'vars': {'amount': amount, 'home': {'ref': crate, 'type': '/obj/crate'}}},
    ]


def document(*args, **kwargs):
    return {'format': extract.FORMAT, 'head': {}, 'objects': extract.join(rows(*args, **kwargs))}


class World:
    """Answers like the operator API: one copy, two parts, busy once and slow once."""

    def __init__(self):
        self.asked = []
        self.replies = [
            {'ok': False, 'error': 'rate_limited'},
            {'ok': True, 'result': {'extract': '4', 'done': 0, 'parts': 1}},
            {'ok': True, 'result': {'extract': '4', 'done': 1, 'parts': 2, 'one_moment': 1}},
            {'ok': True, 'result': {'rows': rows()[:1]}},
            {'ok': True, 'result': {'rows': rows()[1:]}},
        ]

    def request(self, action, args=None):
        self.asked.append((action, args))
        return self.replies.pop(0)


class ExtractTests(unittest.TestCase):
    def test_fetch_waits_and_joins_the_parts(self):
        world = World()
        with mock.patch.object(extract.time, 'sleep'):
            found = extract.fetch(extract.caller(world), {'target': '[0x1]'})
        self.assertEqual([thing['ref'] for thing in found['objects']], ['[0x1]', '[0x2]'])
        self.assertEqual(found['objects'][0]['vars']['late'], 1)
        self.assertEqual(found['objects'][0]['dropped'], ['thrower', 'late'])
        self.assertEqual(world.asked[-1], ('extract_read', {'extract': '4', 'part': 2, 'end': True}))
        self.assertFalse(world.asked[-2][1]['end'])

    def test_a_refusal_keeps_the_reason(self):
        world = World()
        world.replies = [{'ok': False, 'error': 'not_found', 'detail': 'no mob for x'}]
        with self.assertRaisesRegex(extract.AgentError, 'not_found no mob for x'):
            extract.fetch(extract.caller(world), {'target': 'ckey:x'})

    def test_same_run_diff(self):
        found = extract.diff(document(), document(amount=6))
        self.assertEqual(found, {'gone': [], 'came': [], 'changed': [('[0x2]', 'amount', 5, 6)]})

    def test_diff_by_path_ignores_new_references(self):
        after = document('[0x71]', '[0x72]', lost='[0x79]')
        self.assertTrue(extract.diff(document(), after)['gone'])
        self.assertEqual(extract.diff(document(), after, by_path=True), {'gone': [], 'came': [], 'changed': []})
        self.assertEqual(extract.paths(after)['[0x72]'], 'target/contents[1]')

    def test_lost(self):
        found = extract.lost(document())
        self.assertEqual([thing['ref'] for thing in found['objects']], ['[0x2]'])
        self.assertEqual([name for _, name in found['variables']], ['thrower', 'late'])

    def test_take_writes_a_private_file_and_never_replaces_one(self):
        with tempfile.TemporaryDirectory() as folder:
            out = Path(folder, 'copy.json')
            with mock.patch.object(extract.AgentClient, 'from_env', return_value=World()), mock.patch.object(extract.time, 'sleep'), contextlib.redirect_stdout(io.StringIO()):
                extract.main(['take', '[0x1]', '--out', str(out), '--frozen'])
            if sys.platform != 'win32':
                self.assertEqual(stat.S_IMODE(out.stat().st_mode), 0o600)
            self.assertEqual(len(extract.load(out)['objects']), 2)
            with self.assertRaisesRegex(extract.AgentError, 'already exists'):
                extract.main(['take', '[0x1]', '--out', str(out)])
            out.write_text(json.dumps({'format': 'other'}))
            with self.assertRaisesRegex(extract.AgentError, 'not a memory extract'):
                extract.load(out)

    def test_the_game_side_only_reads_and_hides_secrets(self):
        self.assertIn('agent_protected_field(D, name)', SOURCE)
        self.assertIn('agent_conceals(name, value)', SOURCE)
        self.assertIn('agent_conceals(key, held)', SOURCE)
        self.assertIn('agent_protected_target(D)', SOURCE)
        self.assertNotRegex(SOURCE, r'\.vars\[\w+\]\s*=[^=]')


if __name__ == '__main__':
    unittest.main()
