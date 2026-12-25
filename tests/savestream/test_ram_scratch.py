"""Offline unit tests for opt-in rigmesh-ram scratch discovery (tools/savestream/ram_scratch.py)."""
from __future__ import annotations

import json
import os
from pathlib import Path
import shutil
import sys
import tempfile
import unittest
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT))

from tools.savestream import ram_scratch  # noqa: E402


class RamScratchTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory(prefix='ram-scratch-test-')
        self.base = Path(self.tmp.name)
        self.fallback = self.base / 'fallback'
        self.fallback.mkdir()

    def tearDown(self):
        self.tmp.cleanup()

    def test_unconfigured_defaults_to_fallback_tempdir(self):
        selection = ram_scratch.resolve_scratch_dir(
            env={},
            fallback_dir=self.fallback,
        )
        self.assertEqual('tempdir', selection.backend)
        self.assertEqual('unconfigured', selection.reason)
        self.assertTrue(selection.fallback)
        self.assertEqual(str(self.fallback), selection.path)

    def test_configured_mount_via_env_and_arg(self):
        mount = self.base / 'rigmesh-ram'
        mount.mkdir()
        fake_usage = shutil._ntuple_diskusage(1024 * 1024 * 1024, 0, 512 * 1024 * 1024)
        with patch.object(ram_scratch.shutil, 'disk_usage', return_value=fake_usage):
            from_env = ram_scratch.resolve_scratch_dir(
                min_free_bytes=128 * 1024 * 1024,
                allowed_root=self.base,
                purpose='savestream',
                create=True,
                fallback_dir=self.fallback,
                env={ram_scratch.RAM_DIR_ENV: str(mount)},
            )
            self.assertEqual('rigmesh-ram', from_env.backend)
            self.assertEqual('configured', from_env.reason)
            self.assertFalse(from_env.fallback)
            self.assertTrue(from_env.created)
            self.assertEqual(str(mount / 'savestream'), from_env.path)
            self.assertTrue((mount / 'savestream').is_dir())

            # Explicit arg overrides env var.
            other = self.base / 'other-ram'
            other.mkdir()
            from_arg = ram_scratch.resolve_scratch_dir(
                other,
                min_free_bytes=64 * 1024 * 1024,
                fallback_dir=self.fallback,
                env={ram_scratch.RAM_DIR_ENV: '/nonexistent/should-be-ignored'},
            )
            self.assertEqual('rigmesh-ram', from_arg.backend)
            self.assertEqual(str(other), from_arg.path)

    def test_symlink_and_parent_symlink_and_purpose_symlink_rejected(self):
        real_dir = self.base / 'real'
        real_dir.mkdir()
        link_dir = self.base / 'link'
        os.symlink(real_dir, link_dir)

        fake_usage = shutil._ntuple_diskusage(1024 * 1024 * 1024, 0, 512 * 1024 * 1024)
        with patch.object(ram_scratch.shutil, 'disk_usage', return_value=fake_usage):
            # Direct symlink mount rejected.
            direct = ram_scratch.resolve_scratch_dir(
                link_dir,
                min_free_bytes=1024,
                fallback_dir=self.fallback,
            )
            self.assertEqual('tempdir', direct.backend)
            self.assertEqual('symlink_rejected', direct.reason)
            self.assertTrue(direct.fallback)

            # Child under symlinked parent rejected.
            nested = link_dir / 'sub'
            nested.mkdir()
            child = ram_scratch.resolve_scratch_dir(
                nested,
                min_free_bytes=1024,
                fallback_dir=self.fallback,
            )
            self.assertEqual('tempdir', child.backend)
            self.assertEqual('symlink_rejected', child.reason)

            # Symlinked purpose subdirectory rejected.
            escape = self.base / 'escape'
            escape.mkdir()
            os.symlink(escape, real_dir / 'savestream')
            purpose_sel = ram_scratch.resolve_scratch_dir(
                real_dir,
                min_free_bytes=1024,
                purpose='savestream',
                fallback_dir=self.fallback,
            )
            self.assertEqual('tempdir', purpose_sel.backend)
            self.assertEqual('symlink_rejected', purpose_sel.reason)

    def test_traversal_relative_and_outside_allowed_root_rejected(self):
        root = self.base / 'allowed'
        root.mkdir()
        outside = self.base / 'outside'
        outside.mkdir()
        fake_usage = shutil._ntuple_diskusage(1024 * 1024 * 1024, 0, 512 * 1024 * 1024)
        with patch.object(ram_scratch.shutil, 'disk_usage', return_value=fake_usage):
            rel = ram_scratch.resolve_scratch_dir('relative/ram', min_free_bytes=0, fallback_dir=self.fallback)
            self.assertEqual('relative_path_rejected', rel.reason)
            self.assertTrue(rel.fallback)

            trav = ram_scratch.resolve_scratch_dir(
                str(root) + '/../outside',
                min_free_bytes=0,
                allowed_root=root,
                fallback_dir=self.fallback,
            )
            self.assertEqual('traversal_rejected', trav.reason)
            self.assertTrue(trav.fallback)

            escaped = ram_scratch.resolve_scratch_dir(
                outside,
                min_free_bytes=0,
                allowed_root=root,
                fallback_dir=self.fallback,
            )
            self.assertEqual('outside_allowed_root', escaped.reason)
            self.assertTrue(escaped.fallback)

    def test_insufficient_space_falls_back_cleanly(self):
        mount = self.base / 'tiny-ram'
        mount.mkdir()
        low_usage = shutil._ntuple_diskusage(100 * 1024 * 1024, 90 * 1024 * 1024, 10 * 1024 * 1024)
        fallback_usage = shutil._ntuple_diskusage(10 * 1024**3, 1 * 1024**3, 9 * 1024**3)

        def fake_usage(path):
            return low_usage if Path(path) == mount else fallback_usage

        with patch.object(ram_scratch.shutil, 'disk_usage', side_effect=fake_usage):
            sel = ram_scratch.resolve_scratch_dir(
                mount,
                min_free_bytes=64 * 1024 * 1024,
                fallback_dir=self.fallback,
            )
        self.assertEqual('tempdir', sel.backend)
        self.assertEqual('insufficient_space', sel.reason)
        self.assertTrue(sel.fallback)
        self.assertEqual(str(self.fallback), sel.path)
        self.assertEqual(10 * 1024 * 1024, sel.candidate_free_bytes)

    def test_unavailable_mount_and_context_manager_and_cli(self):
        missing = self.base / 'missing-mount'
        sel = ram_scratch.resolve_scratch_dir(missing, min_free_bytes=0, fallback_dir=self.fallback)
        self.assertEqual('unavailable', sel.reason)
        self.assertTrue(sel.fallback)

        mount = self.base / 'scratch-mount'
        mount.mkdir()
        fake_usage = shutil._ntuple_diskusage(1024 * 1024 * 1024, 0, 512 * 1024 * 1024)
        with patch.object(ram_scratch.shutil, 'disk_usage', return_value=fake_usage):
            with ram_scratch.scratch_directory(
                prefix='unit-',
                ram_dir=mount,
                min_free_bytes=1024,
                purpose='idx',
                fallback_dir=self.fallback,
            ) as (tmp_dir, info):
                self.assertEqual('rigmesh-ram', info.backend)
                self.assertTrue(tmp_dir.is_dir())
                self.assertEqual(mount / 'idx', tmp_dir.parent)
                marker = tmp_dir / 'test.bin'
                marker.write_bytes(b'ok')
            self.assertFalse(tmp_dir.exists())

        with patch.object(ram_scratch.shutil, 'disk_usage', return_value=fake_usage):
            with patch('sys.stdout') as fake_out:
                rc = ram_scratch.main(['--ram-dir', str(mount), '--min-free-mb', '1', '--json'])
            self.assertEqual(0, rc)
            written = ''.join(call.args[0] for call in fake_out.write.call_args_list)
            parsed = json.loads(written)
            self.assertEqual('rigmesh-ram', parsed['backend'])
            self.assertEqual(str(mount), parsed['path'])

    def test_invalid_purpose_rejected_explicitly(self):
        with self.assertRaises(ValueError):
            ram_scratch.resolve_scratch_dir(self.base, purpose='../evil')
        with self.assertRaises(ValueError):
            ram_scratch.resolve_scratch_dir(self.base, purpose='a/b')
        with self.assertRaises(ValueError):
            ram_scratch.resolve_scratch_dir(self.base, min_free_bytes=-1)
        with self.assertRaises(ValueError):
            ram_scratch.resolve_scratch_dir(self.base, min_free_bytes=True)

    def test_ntfs_junction_rejected_via_isjunction(self):
        mount = self.base / 'junction-ram'
        mount.mkdir()
        allowed = self.base / 'allowed'
        allowed.mkdir()
        sub = allowed / 'ram'
        sub.mkdir()
        fake_usage = shutil._ntuple_diskusage(1024 * 1024 * 1024, 0, 512 * 1024 * 1024)

        def is_junction_for(target):
            return lambda path: Path(path) == target

        with patch.object(ram_scratch.shutil, 'disk_usage', return_value=fake_usage):
            with patch.object(ram_scratch.os.path, 'isjunction', side_effect=is_junction_for(mount)):
                sel = ram_scratch.resolve_scratch_dir(mount, min_free_bytes=1024, fallback_dir=self.fallback)
            self.assertEqual('tempdir', sel.backend)
            self.assertEqual('symlink_rejected', sel.reason)

            with patch.object(ram_scratch.os.path, 'isjunction', side_effect=is_junction_for(allowed)):
                sel_parent = ram_scratch.resolve_scratch_dir(sub, min_free_bytes=1024, fallback_dir=self.fallback)
            self.assertEqual('tempdir', sel_parent.backend)
            self.assertEqual('symlink_rejected', sel_parent.reason)

            # Junctioned allowed_root rejected cleanly.
            with patch.object(ram_scratch.os.path, 'isjunction', side_effect=is_junction_for(allowed)):
                sel_root = ram_scratch.resolve_scratch_dir(sub, allowed_root=allowed, min_free_bytes=1024, fallback_dir=self.fallback)
            self.assertEqual('tempdir', sel_root.backend)
            self.assertIn(sel_root.reason, ('symlink_rejected', 'allowed_root_symlink_rejected'))

            purpose_dir = mount / 'savestream'
            purpose_dir.mkdir()
            with patch.object(ram_scratch.os.path, 'isjunction', side_effect=is_junction_for(purpose_dir)):
                sel_purpose = ram_scratch.resolve_scratch_dir(mount, purpose='savestream', min_free_bytes=1024, fallback_dir=self.fallback)
            self.assertEqual('tempdir', sel_purpose.backend)
            self.assertEqual('symlink_rejected', sel_purpose.reason)

    def test_windows_short_path_expansion_accepted_and_escape_rejected(self):
        mount = self.base / 'RUNNER~1' / 'ram'
        mount.mkdir(parents=True)
        expanded_root = self.base / 'runneradmin'
        expanded_mount = expanded_root / 'ram'
        outside = self.base / 'outside'
        fake_usage = shutil._ntuple_diskusage(1024 * 1024 * 1024, 0, 512 * 1024 * 1024)
        real_resolve = Path.resolve

        def fake_resolve(path_self, strict=False):
            if path_self == mount:
                return expanded_mount
            if path_self == mount.parent:
                return expanded_root
            return real_resolve(path_self, strict=strict)

        def fake_resolve_escape(path_self, strict=False):
            if path_self == mount:
                return outside
            return real_resolve(path_self, strict=strict)

        import types
        nt_path = types.SimpleNamespace(**{**os.path.__dict__, 'isjunction': lambda _p: False})
        nt_os = types.SimpleNamespace(**{**os.__dict__, 'name': 'nt', 'path': nt_path, 'access': lambda *_a, **_k: True})

        with patch.object(ram_scratch.shutil, 'disk_usage', return_value=fake_usage), \
                patch.object(ram_scratch, 'os', nt_os):
            with patch.object(Path, 'resolve', fake_resolve):
                sel = ram_scratch.resolve_scratch_dir(
                    mount,
                    allowed_root=mount.parent,
                    min_free_bytes=1024,
                    fallback_dir=self.fallback,
                )
            self.assertEqual('rigmesh-ram', sel.backend, sel)
            self.assertEqual('configured', sel.reason)
            self.assertEqual(str(expanded_mount), sel.path)

            with patch.object(Path, 'resolve', fake_resolve_escape):
                escaped = ram_scratch.resolve_scratch_dir(
                    mount,
                    allowed_root=mount.parent,
                    min_free_bytes=1024,
                    fallback_dir=self.fallback,
                )
            self.assertEqual('tempdir', escaped.backend, escaped)
            self.assertEqual('outside_allowed_root', escaped.reason)


if __name__ == '__main__':
    unittest.main()
