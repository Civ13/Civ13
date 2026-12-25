"""Opt-in rigmesh-ram scratch directory discovery for 64-bit savestream and build tooling.

NOTE: rigmesh-ram accelerates 64-bit helper processes (savestream_helper /
savestream_helper.exe indexes, OS page cache, and build scratch RAM disks).
It does NOT expand or bypass 32-bit dreamdaemon.exe's own 4 GB virtual address
space ceiling.

Discovery is strictly opt-in via the explicit ``ram_dir`` argument or the
``RIGMESH_RAM_DIR`` environment variable. Missing, unmounted, symlinked,
unconfined, or space-constrained directories fall back gracefully to the
standard temporary directory. Standard library only.
"""
from __future__ import annotations

import argparse
from contextlib import contextmanager
from dataclasses import asdict, dataclass
import json
import os
from pathlib import Path
import re
import shutil
import sys
import tempfile

RAM_DIR_ENV = 'RIGMESH_RAM_DIR'
DEFAULT_MIN_FREE_BYTES = 256 * 1024 * 1024  # 256 MiB
_PURPOSE_RE = re.compile(r'^[A-Za-z0-9._-]{1,64}$')


@dataclass(frozen=True)
class ScratchSelection:
    path: str
    backend: str
    reason: str
    free_bytes: int | None
    required_bytes: int
    fallback: bool
    created: bool = False
    candidate_free_bytes: int | None = None

    def to_dict(self) -> dict:
        return asdict(self)


def _disk_free(path: Path) -> int | None:
    try:
        return shutil.disk_usage(path).free
    except OSError:
        return None


def _check_path_text(raw, label: str) -> tuple[Path | None, str | None]:
    if not isinstance(raw, (str, os.PathLike)):
        return None, f'invalid_{label}'
    text = os.fspath(raw)
    if isinstance(text, bytes):
        if b'\x00' in text:
            return None, f'invalid_{label}'
        text = text.decode('utf-8', errors='surrogateescape')
    elif '\x00' in text:
        return None, f'invalid_{label}'
    text = text.strip()
    if not text:
        return None, 'unconfigured' if label == 'ram_dir' else f'invalid_{label}'
    path = Path(text)
    if '..' in path.parts:
        return None, f'traversal_rejected'
    if not path.is_absolute():
        return None, f'relative_path_rejected'
    return path, None


def _is_link(path: Path) -> bool:
    return path.is_symlink() or (hasattr(os.path, 'isjunction') and os.path.isjunction(path))


def _has_symlink_component(path: Path, stop_at: Path | None = None) -> bool:
    current = Path(os.path.abspath(path))
    stop = Path(os.path.abspath(stop_at)) if stop_at is not None else None
    while True:
        if _is_link(current):
            return True
        if stop is not None and current == stop:
            return False
        parent = current.parent
        if parent == current:
            return False
        current = parent


def _fallback_selection(
    reason: str,
    required_bytes: int,
    fallback_dir: str | os.PathLike | None = None,
    candidate_free_bytes: int | None = None,
) -> ScratchSelection:
    if fallback_dir is not None:
        fb_path = Path(os.fspath(fallback_dir))
    else:
        fb_path = Path(tempfile.gettempdir())
    return ScratchSelection(
        path=str(fb_path),
        backend='tempdir',
        reason=reason,
        free_bytes=_disk_free(fb_path),
        required_bytes=required_bytes,
        fallback=True,
        created=False,
        candidate_free_bytes=candidate_free_bytes,
    )


def resolve_scratch_dir(
    ram_dir: str | os.PathLike | None = None,
    *,
    min_free_bytes: int = DEFAULT_MIN_FREE_BYTES,
    allowed_root: str | os.PathLike | None = None,
    purpose: str | None = None,
    create: bool = False,
    fallback_dir: str | os.PathLike | None = None,
    env: dict | None = None,
) -> ScratchSelection:
    """Select an opt-in rigmesh-ram directory or fall back to a normal temp dir."""
    if type(min_free_bytes) is not int or min_free_bytes < 0:
        raise ValueError('min_free_bytes must be a non-negative integer')
    if purpose is not None:
        if not isinstance(purpose, str) or purpose in ('.', '..') or not _PURPOSE_RE.fullmatch(purpose):
            raise ValueError('purpose must be a safe single path segment')

    source_env = os.environ if env is None else env
    raw_dir = ram_dir if ram_dir is not None else source_env.get(RAM_DIR_ENV)
    if raw_dir is None:
        return _fallback_selection('unconfigured', min_free_bytes, fallback_dir)

    base, err = _check_path_text(raw_dir, 'ram_dir')
    if err is not None or base is None:
        return _fallback_selection(err or 'invalid_ram_dir', min_free_bytes, fallback_dir)

    if _is_link(base) or _has_symlink_component(base):
        return _fallback_selection('symlink_rejected', min_free_bytes, fallback_dir)

    root_path: Path | None = None
    if allowed_root is not None:
        root_path, root_err = _check_path_text(allowed_root, 'allowed_root')
        if root_err is not None or root_path is None:
            return _fallback_selection('invalid_allowed_root', min_free_bytes, fallback_dir)
        if _is_link(root_path) or _has_symlink_component(root_path):
            return _fallback_selection('allowed_root_symlink_rejected', min_free_bytes, fallback_dir)
        if not root_path.is_dir():
            return _fallback_selection('allowed_root_unavailable', min_free_bytes, fallback_dir)
        try:
            Path(os.path.abspath(base)).relative_to(Path(os.path.abspath(root_path)))
            base.resolve(strict=False).relative_to(root_path.resolve(strict=True))
        except (OSError, ValueError):
            return _fallback_selection('outside_allowed_root', min_free_bytes, fallback_dir)
        if _has_symlink_component(base, stop_at=root_path):
            return _fallback_selection('symlink_rejected', min_free_bytes, fallback_dir)

    if not base.exists():
        return _fallback_selection('unavailable', min_free_bytes, fallback_dir)
    if not base.is_dir():
        return _fallback_selection('not_a_directory', min_free_bytes, fallback_dir)

    try:
        resolved_base = base.resolve(strict=True)
    except OSError:
        return _fallback_selection('unavailable', min_free_bytes, fallback_dir)
    if _is_link(base) or _has_symlink_component(base):
        return _fallback_selection('symlink_rejected', min_free_bytes, fallback_dir)
    if root_path is not None:
        try:
            resolved_base.relative_to(root_path.resolve(strict=True))
        except (OSError, ValueError):
            return _fallback_selection('outside_allowed_root', min_free_bytes, fallback_dir)
    if os.name != 'nt' and resolved_base != Path(os.path.abspath(base)):
        return _fallback_selection('symlink_rejected', min_free_bytes, fallback_dir)

    if not os.access(resolved_base, os.W_OK | os.X_OK):
        return _fallback_selection('not_writable', min_free_bytes, fallback_dir)

    free_bytes = _disk_free(resolved_base)
    if free_bytes is None:
        return _fallback_selection('space_unknown', min_free_bytes, fallback_dir)
    if free_bytes < min_free_bytes:
        return _fallback_selection(
            'insufficient_space',
            min_free_bytes,
            fallback_dir,
            candidate_free_bytes=free_bytes,
        )

    target = resolved_base
    created = False
    if purpose is not None:
        target = resolved_base / purpose
        if _is_link(target):
            return _fallback_selection('symlink_rejected', min_free_bytes, fallback_dir)
        if target.exists():
            if not target.is_dir():
                return _fallback_selection('not_a_directory', min_free_bytes, fallback_dir)
            try:
                resolved_target = target.resolve(strict=True)
                resolved_target.relative_to(resolved_base)
            except (OSError, ValueError):
                return _fallback_selection('outside_ram_dir', min_free_bytes, fallback_dir)
            if not os.access(resolved_target, os.W_OK | os.X_OK):
                return _fallback_selection('not_writable', min_free_bytes, fallback_dir)
            target = resolved_target
        elif create:
            try:
                target.mkdir(mode=0o700, parents=False, exist_ok=True)
            except OSError:
                return _fallback_selection('create_failed', min_free_bytes, fallback_dir)
            if _is_link(target):
                return _fallback_selection('symlink_rejected', min_free_bytes, fallback_dir)
            try:
                resolved_target = target.resolve(strict=True)
                resolved_target.relative_to(resolved_base)
            except (OSError, ValueError):
                return _fallback_selection('outside_ram_dir', min_free_bytes, fallback_dir)
            target = resolved_target
            created = True

        target_free = _disk_free(target if target.exists() else resolved_base)
        if target_free is None:
            return _fallback_selection('space_unknown', min_free_bytes, fallback_dir)
        if target_free < min_free_bytes:
            return _fallback_selection(
                'insufficient_space',
                min_free_bytes,
                fallback_dir,
                candidate_free_bytes=target_free,
            )
        free_bytes = target_free

    return ScratchSelection(
        path=str(target),
        backend='rigmesh-ram',
        reason='configured',
        free_bytes=free_bytes,
        required_bytes=min_free_bytes,
        fallback=False,
        created=created,
        candidate_free_bytes=free_bytes,
    )


@contextmanager
def scratch_directory(
    prefix: str = 'savestream-',
    *,
    ram_dir: str | os.PathLike | None = None,
    min_free_bytes: int = DEFAULT_MIN_FREE_BYTES,
    allowed_root: str | os.PathLike | None = None,
    purpose: str | None = None,
    fallback_dir: str | os.PathLike | None = None,
    env: dict | None = None,
):
    """Create a temporary scratch directory under rigmesh-ram or the fallback temp dir."""
    selection = resolve_scratch_dir(
        ram_dir,
        min_free_bytes=min_free_bytes,
        allowed_root=allowed_root,
        purpose=purpose,
        create=purpose is not None,
        fallback_dir=fallback_dir,
        env=env,
    )
    created_dir = Path(tempfile.mkdtemp(prefix=prefix, dir=selection.path))
    try:
        yield created_dir, selection
    finally:
        shutil.rmtree(created_dir, ignore_errors=True)


def main(argv=None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--ram-dir', help=f'explicit rigmesh-ram directory (overrides {RAM_DIR_ENV})')
    parser.add_argument('--min-free-mb', type=int, default=DEFAULT_MIN_FREE_BYTES // (1024 * 1024),
                        help='minimum free MiB required to select rigmesh-ram')
    parser.add_argument('--allowed-root', help='optional parent directory confining rigmesh-ram')
    parser.add_argument('--purpose', help='optional safe single-segment subdirectory name')
    parser.add_argument('--create', action='store_true', help='create --purpose subdirectory when selected')
    parser.add_argument('--fallback-dir', help='optional fallback temp directory')
    parser.add_argument('--json', action='store_true', help='print JSON metadata instead of only the path')
    args = parser.parse_args(argv)
    if args.min_free_mb < 0:
        parser.error('--min-free-mb must be non-negative')
    selection = resolve_scratch_dir(
        args.ram_dir,
        min_free_bytes=args.min_free_mb * 1024 * 1024,
        allowed_root=args.allowed_root,
        purpose=args.purpose,
        create=args.create,
        fallback_dir=args.fallback_dir,
    )
    if args.json:
        print(json.dumps(selection.to_dict(), sort_keys=True))
    else:
        print(selection.path)
    return 0


if __name__ == '__main__':
    sys.exit(main())
