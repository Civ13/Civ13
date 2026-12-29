"""Build and atomically sync content-hashed asset packs for Civ13 hosts.

Wraps `core/tools/assets/build_packs.py` (which lives in the civ13-core submodule)
so host/deploy pipelines (`gaia_host.py`, `shard_group.py`, `group_deploy.py`, or
direct CLI invocations) share one safe, opt-in build + manifest sync path.

Cache-header contract for the webroot/CDN serving `<out_dir>`:
- `packs/*` and `ui/*` carry content hashes in their filenames and should be served
  with `Cache-Control: public, max-age=31536000, immutable`.
- `manifest.json` must be served with `Cache-Control: no-cache` so clients and
  servers observe rotated pack hashes immediately after deploy.

BYOND 516 TLS note:
- Dream Seeker downloads `client.preload_rsc` `.zip` URLs through its own HTTP(S)
  stack rather than the embedded browser control. Prefer HTTP or TLS 1.2 with
  broadly compatible cipher suites for `preload_rsc` `.zip` URLs, and test real
  Windows/Wine Dream Seeker downloads before switching a live server to `https://`.
"""
from __future__ import annotations

import argparse
import json
import os
from pathlib import Path
import re
import subprocess
import sys
import time

DEFAULT_CONFIG_REL = 'config/assets.json'
DEFAULT_MANIFEST_DEST_REL = 'data/assets/manifest.json'
PACKER_REL = 'core/tools/assets/build_packs.py'
BASE_URL_RE = re.compile(r'^https?://[^/?#\\"\'<>\s:][^?#\\"\'<>\s]*$', re.IGNORECASE)
IMMUTABLE_CACHE_CONTROL = 'public, max-age=31536000, immutable'
MANIFEST_CACHE_CONTROL = 'no-cache'


class AssetPackError(RuntimeError):
    """Raised when asset pack configuration, build, or manifest sync fails."""


def normalize_base_url(url: str | None) -> str | None:
    if url is None:
        return None
    cleaned = str(url).strip()
    if not cleaned:
        return None
    if len(cleaned) > 512 or not BASE_URL_RE.match(cleaned):
        raise AssetPackError(f'base_url must be a valid http(s):// URL without query/fragment: {cleaned!r}')
    if any(ord(ch) <= 32 or ord(ch) >= 127 for ch in cleaned):
        raise AssetPackError(f'base_url contains control or non-ASCII characters: {cleaned!r}')
    norm = cleaned.rstrip('/')
    if norm.lower() in ('http:', 'https:'):
        raise AssetPackError(f'base_url is missing a host: {cleaned!r}')
    return norm


def tls_warnings(base_url: str | None) -> list[str]:
    """Return operator warnings relevant to BYOND 516 preload_rsc downloads."""
    warnings: list[str] = []
    if base_url and base_url.lower().startswith('https://'):
        warnings.append(
            'BYOND 516 TLS compatibility: verify Dream Seeker can fetch preload_rsc .zip '
            'URLs over this HTTPS endpoint (TLS 1.2 compatible ciphers; HTTP fallback if needed).'
        )
    return warnings


def _replace_file(source: Path, target: Path, attempts: int = 20, delay: float = 0.05) -> None:
    for attempt in range(attempts):
        try:
            os.replace(source, target)
            return
        except PermissionError:
            if attempt == attempts - 1:
                raise
            time.sleep(delay)


def _atomic_copy(source: Path, destination: Path) -> None:
    destination.parent.mkdir(parents=True, exist_ok=True)
    data = source.read_bytes()
    temporary = destination.with_name(f'.{destination.name}.{os.getpid()}.tmp')
    try:
        temporary.write_bytes(data)
        _replace_file(temporary, destination)
    except BaseException:
        try:
            temporary.unlink(missing_ok=True)
        except OSError:
            pass
        raise


def _default_run(argv: list[str], cwd: Path | None = None, timeout: int = 600) -> tuple[int, str]:
    try:
        done = subprocess.run(
            argv,
            cwd=str(cwd) if cwd is not None else None,
            stdin=subprocess.DEVNULL,
            stdout=subprocess.PIPE,
            stderr=subprocess.STDOUT,
            text=True,
            timeout=timeout,
            check=False,
        )
        return done.returncode, done.stdout or ''
    except subprocess.TimeoutExpired:
        return 124, f'timed out after {timeout}s'
    except OSError as exc:
        return 127, str(exc)


def _resolve_repo_relative(repo: Path, value: str | Path, label: str) -> Path:
    path = Path(value)
    if path.is_absolute():
        return path
    if '..' in path.parts:
        raise AssetPackError(f'{label} must not contain "..": {value!r}')
    return repo / path


def resolve_manifest_dest(base_dir: str | Path, manifest_dest: str | Path | None = None) -> Path:
    """Resolve manifest_dest (default data/assets/manifest.json) relative to base_dir."""
    base = Path(base_dir).resolve()
    if manifest_dest is None:
        return base / DEFAULT_MANIFEST_DEST_REL
    return _resolve_repo_relative(base, manifest_dest, 'manifest_dest')


def sync_manifest_file(source: str | Path, destination: str | Path) -> str:
    """Atomically copy an existing manifest.json to destination, wrapping filesystem errors."""
    src = Path(source)
    dest = Path(destination)
    if not src.is_file():
        raise AssetPackError(f'missing source manifest at {src}')
    try:
        same_target = dest.resolve() == src.resolve()
    except OSError as exc:
        raise AssetPackError(f'failed to resolve manifest destination {dest}: {exc}') from exc
    if not same_target:
        try:
            _atomic_copy(src, dest)
        except OSError as exc:
            raise AssetPackError(f'failed to sync manifest to {dest}: {exc}') from exc
    return str(dest)


def build_and_sync_packs(
    repo: str | Path,
    out_dir: str | Path,
    base_url: str | None = None,
    config_path: str | Path = DEFAULT_CONFIG_REL,
    manifest_dest: str | Path | None = None,
    clean: bool = True,
    check: bool = False,
    run=None,
    python: str = sys.executable,
    timeout: int = 600,
) -> dict:
    """Run core's build_packs.py and atomically sync manifest.json into the server tree."""
    repo_root = Path(repo).resolve()
    packer = repo_root / PACKER_REL
    if not packer.is_file():
        raise AssetPackError(f'missing core packer at {packer} (is the core submodule initialized?)')

    cfg = _resolve_repo_relative(repo_root, config_path, 'config_path')
    if not cfg.is_file():
        raise AssetPackError(f'missing asset pack config at {cfg}')

    out_root = Path(out_dir)
    if not out_root.is_absolute():
        out_root = (repo_root / out_root).resolve()

    norm_base_url = normalize_base_url(base_url)
    warnings = tls_warnings(norm_base_url)

    manifest_out = out_root / 'manifest.json'
    dest = resolve_manifest_dest(repo_root, manifest_dest)

    argv = [
        python,
        '-I',
        '-B',
        str(packer),
        '--config',
        str(cfg),
        '--root',
        str(repo_root),
        '--out-dir',
        str(out_root),
        '--json',
    ]
    if norm_base_url is not None:
        argv.extend(['--base-url', norm_base_url])
    if check:
        argv.append('--check')
    elif clean:
        argv.append('--clean')

    runner = run or _default_run
    code, output = runner(argv, cwd=repo_root, timeout=timeout)
    if code != 0:
        raise AssetPackError(f'build_packs.py failed (exit {code}): {output.strip()[-400:]}')

    summary: dict = {}
    for line in reversed(output.splitlines()):
        text = line.strip()
        if text.startswith('{'):
            try:
                parsed = json.loads(text)
            except ValueError:
                continue
            if isinstance(parsed, dict):
                summary = parsed
                break
    if not summary:
        # Handle multi-line pretty-printed JSON from build_packs.py --json.
        start = output.find('{')
        if start != -1:
            try:
                parsed = json.loads(output[start:])
                if isinstance(parsed, dict):
                    summary = parsed
            except ValueError:
                pass

    if not check:
        if not manifest_out.is_file():
            raise AssetPackError(f'build_packs.py succeeded without writing {manifest_out}')
        sync_manifest_file(manifest_out, dest)

    return {
        'ok': True,
        'mode': 'check' if check else 'build',
        'out_dir': str(out_root),
        'manifest_out': str(manifest_out),
        'manifest_dest': str(dest),
        'base_url': norm_base_url,
        'packs': summary.get('packs'),
        'ui_groups': summary.get('ui_groups'),
        'files': summary.get('files'),
        'written': len(summary.get('written', [])) if isinstance(summary.get('written'), list) else None,
        'removed': len(summary.get('removed', [])) if isinstance(summary.get('removed'), list) else None,
        'warnings': warnings,
        'cache_headers': {
            'packs/*': IMMUTABLE_CACHE_CONTROL,
            'ui/*': IMMUTABLE_CACHE_CONTROL,
            'manifest.json': MANIFEST_CACHE_CONTROL,
        },
    }


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description='Build content-hashed Civ13 asset packs and sync manifest.json.')
    parser.add_argument('--repo', default='.', help='Game repository root (default: .)')
    parser.add_argument('--config', default=DEFAULT_CONFIG_REL, help=f'Pack config JSON (default: {DEFAULT_CONFIG_REL})')
    parser.add_argument('--out-dir', '--out', dest='out_dir', required=True, help='Webroot/CDN output directory')
    parser.add_argument('--base-url', default=None, help='Override manifest base_url (http:// or https://)')
    parser.add_argument(
        '--manifest-dest',
        default=DEFAULT_MANIFEST_DEST_REL,
        help=f'Destination manifest.json path synced for DreamDaemon (default: {DEFAULT_MANIFEST_DEST_REL})',
    )
    parser.add_argument('--no-clean', action='store_true', help='Keep stale pack/UI files in managed subdirectories')
    parser.add_argument('--check', action='store_true', help='Verify existing outputs without writing or syncing')
    parser.add_argument('--json', action='store_true', help='Print machine-readable JSON result')
    args = parser.parse_args(argv)

    try:
        result = build_and_sync_packs(
            args.repo,
            args.out_dir,
            base_url=args.base_url,
            config_path=args.config,
            manifest_dest=args.manifest_dest,
            clean=not args.no_clean,
            check=args.check,
        )
    except AssetPackError as exc:
        if args.json:
            print(json.dumps({'ok': False, 'error': str(exc)}))
        else:
            print(f'ERROR: {exc}', file=sys.stderr)
        return 1

    if args.json:
        print(json.dumps(result, indent=2))
    else:
        print(
            f"{result['mode']}: {result['packs']} pack(s), {result['ui_groups']} UI group(s) -> "
            f"{result['out_dir']} (manifest synced to {result['manifest_dest']})"
        )
        for warning in result['warnings']:
            print(f'WARNING: {warning}', file=sys.stderr)
    return 0


if __name__ == '__main__':
    raise SystemExit(main())
