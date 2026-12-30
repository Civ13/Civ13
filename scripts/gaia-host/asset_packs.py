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
import contextlib
import hashlib
import json
import os
from pathlib import Path
import re
import subprocess
import sys
import threading
import time

DEFAULT_CONFIG_REL = 'config/assets.json'
DEFAULT_MANIFEST_DEST_REL = 'data/assets/manifest.json'
PACKER_REL = 'core/tools/assets/build_packs.py'
PUBLISHER_REL = 'core/tools/assets/publish_r2.py'
BASE_URL_RE = re.compile(r'^https?://[^/?#\\"\'<>\s:][^?#\\"\'<>\s]*$', re.IGNORECASE)
GAME_SLUG_RE = re.compile(r'^[a-z0-9][a-z0-9_-]{0,63}$')
MAX_FREE_TIER_GIB = 9.9
IMMUTABLE_CACHE_CONTROL = 'public, max-age=31536000, immutable'
MANIFEST_CACHE_CONTROL = 'no-cache'

_FORBIDDEN_INLINE_SECRET_KEYS = frozenset({
    'access_key_id', 'secret_access_key', 'r2_access_key_id', 'r2_secret_access_key',
    'aws_access_key_id', 'aws_secret_access_key',
})
_ALLOWED_R2_KEYS = frozenset({
    'enabled', 'game', 'prefix', 'credentials_file', 'creds_file', 'bucket', 'account_id',
    'endpoint_url', 'region', 'expect_base_url', 'keep_generations',
    'max_bucket_gib', 'max_gib', 'max_bucket_bytes', 'timeout', 'timeout_seconds', 'dry_run',
})
_SECRET_REDACT_RE = re.compile(
    r'(?i)((?:r2_|aws_)?(?:secret_access_key|access_key_id|authorization)\s*[:=]\s*)([^\s,"\']+)'
)
_OUT_DIR_THREAD_LOCKS_GUARD = threading.Lock()
_OUT_DIR_THREAD_LOCKS: dict[str, threading.Lock] = {}
_STALE_LOCK_MAX_AGE_S = 7200


def _pid_alive(pid: int) -> bool:
    if pid <= 0:
        return False
    if os.name == 'nt':
        import ctypes
        PROCESS_QUERY_LIMITED_INFORMATION = 0x1000
        STILL_ACTIVE = 259
        handle = ctypes.windll.kernel32.OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, False, pid)
        if not handle:
            return ctypes.GetLastError() == 5  # ERROR_ACCESS_DENIED -> alive under another user
        try:
            code = ctypes.c_ulong()
            if ctypes.windll.kernel32.GetExitCodeProcess(handle, ctypes.byref(code)):
                return code.value == STILL_ACTIVE
            return True
        finally:
            ctypes.windll.kernel32.CloseHandle(handle)
    try:
        os.kill(pid, 0)
        return True
    except ProcessLookupError:
        return False
    except PermissionError:
        return True


@contextlib.contextmanager
def _out_dir_lock(out_root: Path, timeout: int = 600):
    """Serialize concurrent build_packs (--clean) + publish_r2 + manifest copy against one out_dir."""
    resolved = out_root.resolve()
    key = str(resolved).lower() if os.name == 'nt' else str(resolved)
    with _OUT_DIR_THREAD_LOCKS_GUARD:
        tlock = _OUT_DIR_THREAD_LOCKS.setdefault(key, threading.Lock())
    lock_parent = resolved.parent
    lock_parent.mkdir(parents=True, exist_ok=True)
    lock_file = lock_parent / f'.{resolved.name}.asset-pack.lock'
    deadline = time.monotonic() + max(5, int(timeout))
    if not tlock.acquire(timeout=max(5.0, float(timeout))):
        raise AssetPackError(f'timed out waiting for in-process asset pack lock on {resolved}')
    fd = None
    try:
        while True:
            try:
                fd = os.open(str(lock_file), os.O_CREAT | os.O_EXCL | os.O_WRONLY)
                os.write(fd, f'{os.getpid()}\n'.encode('ascii'))
                os.close(fd)
                fd = None
                break
            except FileExistsError:
                stale = False
                try:
                    raw = lock_file.read_text(encoding='utf-8').strip()
                    holder = int(raw) if raw.isdigit() else 0
                    age = time.time() - lock_file.stat().st_mtime
                    if (holder and not _pid_alive(holder)) or (not holder and age > 30) or age > _STALE_LOCK_MAX_AGE_S:
                        stale = True
                except FileNotFoundError:
                    continue
                except OSError:
                    pass
                if stale:
                    try:
                        lock_file.unlink(missing_ok=True)
                        continue
                    except OSError:
                        pass
                if time.monotonic() >= deadline:
                    raise AssetPackError(f'timed out waiting for asset pack output lock {lock_file}')
                time.sleep(0.2)
        try:
            yield
        finally:
            try:
                lock_file.unlink(missing_ok=True)
            except OSError:
                pass
    finally:
        if fd is not None:
            try:
                os.close(fd)
            except OSError:
                pass
        tlock.release()


def publication_signature(
    out_dir: str | Path | None,
    base_url: str | None = None,
    config_path: str | Path | None = DEFAULT_CONFIG_REL,
    manifest_dest: str | Path | None = DEFAULT_MANIFEST_DEST_REL,
    r2_config: dict | bool | None = None,
    default_game: str | None = None,
) -> str | None:
    """Deterministic fingerprint of asset-pack and R2 publication settings for stage cache invalidation."""
    if not out_dir:
        return None
    try:
        norm_base = normalize_base_url(base_url)
        validated_r2 = validate_r2_config(r2_config, default_game=default_game)
    except AssetPackError:
        return 'invalid'
    payload = {
        'out_dir': str(out_dir),
        'base_url': norm_base,
        'config_path': str(config_path or DEFAULT_CONFIG_REL),
        'manifest_dest': str(manifest_dest or DEFAULT_MANIFEST_DEST_REL),
        'r2': validated_r2,
    }
    return hashlib.sha256(json.dumps(payload, sort_keys=True).encode('utf-8')).hexdigest()[:24]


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


def _redact_secrets(text: str) -> str:
    return _SECRET_REDACT_RE.sub(r'\1[REDACTED]', text or '')


def validate_r2_config(r2_config: dict | bool | None, default_game: str | None = None) -> dict | None:
    """Validate and normalize an asset_pack_r2 mapping; return None when disabled."""
    if r2_config is None or r2_config is False:
        return None
    if not isinstance(r2_config, dict):
        raise AssetPackError('asset_pack_r2 must be an object')
    for key in r2_config:
        if str(key).lower() in _FORBIDDEN_INLINE_SECRET_KEYS:
            raise AssetPackError(
                f'asset_pack_r2 must not store inline secret {key!r}; use credentials_file outside the repository or environment variables'
            )
        if key not in _ALLOWED_R2_KEYS:
            raise AssetPackError(f'asset_pack_r2 has unknown key {key!r}')
    enabled = r2_config.get('enabled', True)
    if type(enabled) is not bool:
        raise AssetPackError('asset_pack_r2 enabled must be true or false')
    if not enabled:
        return None
    raw_game = r2_config.get('game')
    if raw_game is None and r2_config.get('prefix') is not None:
        if not isinstance(r2_config['prefix'], str):
            raise AssetPackError('asset_pack_r2 prefix must be a non-empty game slug')
        raw_game = r2_config['prefix'].strip().strip('/')
    if raw_game is None:
        raw_game = default_game
    if not isinstance(raw_game, str) or not GAME_SLUG_RE.fullmatch(raw_game.strip()):
        raise AssetPackError(f'asset_pack_r2 game/prefix must match {GAME_SLUG_RE.pattern}: {raw_game!r}')
    norm: dict = {'enabled': True, 'game': raw_game.strip()}
    raw_creds = r2_config.get('credentials_file', r2_config.get('creds_file'))
    if raw_creds is not None:
        if not isinstance(raw_creds, str) or not raw_creds.strip():
            raise AssetPackError('asset_pack_r2 credentials_file must be a non-empty string')
        norm['credentials_file'] = raw_creds.strip()
    for str_key in ('bucket', 'account_id', 'region'):
        val = r2_config.get(str_key)
        if val is not None:
            if not isinstance(val, str) or not val.strip():
                raise AssetPackError(f'asset_pack_r2 {str_key} must be a non-empty string')
            norm[str_key] = val.strip()
    if r2_config.get('endpoint_url') is not None:
        endpoint = normalize_base_url(r2_config['endpoint_url'])
        if not endpoint:
            raise AssetPackError('asset_pack_r2 endpoint_url must be a non-empty http(s):// URL')
        norm['endpoint_url'] = endpoint
    if r2_config.get('expect_base_url') is not None:
        expect_url = normalize_base_url(r2_config['expect_base_url'])
        if not expect_url:
            raise AssetPackError('asset_pack_r2 expect_base_url must be a non-empty http(s):// URL')
        norm['expect_base_url'] = expect_url
    if r2_config.get('keep_generations') is not None:
        keep = r2_config['keep_generations']
        if type(keep) is not int or not 1 <= keep <= 100:
            raise AssetPackError('asset_pack_r2 keep_generations must be an integer from 1 to 100')
        norm['keep_generations'] = keep
    raw_gib = r2_config.get('max_bucket_gib', r2_config.get('max_gib'))
    if raw_gib is not None:
        if type(raw_gib) not in (int, float) or raw_gib <= 0 or raw_gib > MAX_FREE_TIER_GIB:
            raise AssetPackError(f'asset_pack_r2 max_bucket_gib must be > 0 and <= {MAX_FREE_TIER_GIB}')
        norm['max_bucket_gib'] = float(raw_gib)
    if r2_config.get('max_bucket_bytes') is not None:
        max_bytes = r2_config['max_bucket_bytes']
        if type(max_bytes) is not int or max_bytes <= 0:
            raise AssetPackError('asset_pack_r2 max_bucket_bytes must be a positive integer')
        norm['max_bucket_bytes'] = max_bytes
    raw_timeout = r2_config.get('timeout', r2_config.get('timeout_seconds'))
    if raw_timeout is not None:
        if type(raw_timeout) is not int or not 1 <= raw_timeout <= 3600:
            raise AssetPackError('asset_pack_r2 timeout must be an integer from 1 to 3600')
        norm['timeout'] = raw_timeout
    if r2_config.get('dry_run') is not None:
        if type(r2_config['dry_run']) is not bool:
            raise AssetPackError('asset_pack_r2 dry_run must be true or false')
        norm['dry_run'] = r2_config['dry_run']
    return norm


def _parse_json_output(output: str) -> dict:
    for line in reversed((output or '').splitlines()):
        text = line.strip()
        if text.startswith('{'):
            try:
                parsed = json.loads(text)
            except ValueError:
                continue
            if isinstance(parsed, dict):
                return parsed
    start = (output or '').find('{')
    if start != -1:
        try:
            parsed = json.loads(output[start:])
            if isinstance(parsed, dict):
                return parsed
        except ValueError:
            pass
    return {}


def publish_packs_to_r2(
    repo: str | Path,
    out_dir: str | Path,
    r2_config: dict | bool | None,
    check: bool = False,
    run=None,
    python: str = sys.executable,
    timeout: int = 600,
    default_game: str | None = None,
) -> dict | None:
    """Publish built packs and manifest.json in out_dir to Cloudflare R2 via core's publish_r2.py."""
    cfg = validate_r2_config(r2_config, default_game=default_game)
    if cfg is None:
        return None
    repo_root = Path(repo).resolve()
    publisher = repo_root / PUBLISHER_REL
    if not publisher.is_file():
        raise AssetPackError(f'missing core R2 publisher at {publisher} (is the core submodule initialized?)')
    out_root = Path(out_dir)
    if not out_root.is_absolute():
        out_root = (repo_root / out_root).resolve()

    argv = [
        python,
        '-I',
        '-B',
        str(publisher),
        '--dist-dir',
        str(out_root),
        '--game',
        cfg['game'],
        '--json',
    ]
    for flag, key in (
        ('--credentials-file', 'credentials_file'),
        ('--bucket', 'bucket'),
        ('--account-id', 'account_id'),
        ('--endpoint-url', 'endpoint_url'),
        ('--region', 'region'),
        ('--expect-base-url', 'expect_base_url'),
    ):
        if cfg.get(key) is not None:
            argv.extend([flag, str(cfg[key])])
    for flag, key in (
        ('--keep-generations', 'keep_generations'),
        ('--max-bucket-gib', 'max_bucket_gib'),
        ('--max-bucket-bytes', 'max_bucket_bytes'),
        ('--timeout', 'timeout'),
    ):
        if cfg.get(key) is not None:
            argv.extend([flag, str(cfg[key])])
    if check:
        argv.append('--check')
    elif cfg.get('dry_run'):
        argv.append('--dry-run')

    runner = run or _default_run
    code, output = runner(argv, cwd=repo_root, timeout=timeout)
    summary = _parse_json_output(output)
    if code != 0 or summary.get('ok') is False:
        detail = _redact_secrets(str(summary.get('error') or output or '').strip())[-400:]
        raise AssetPackError(f'publish_r2.py failed (exit {code}): {detail}')
    return summary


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
    r2_config: dict | bool | None = None,
    default_game: str | None = None,
) -> dict:
    """Run core's build_packs.py, optionally publish to R2, and atomically sync manifest.json."""
    repo_root = Path(repo).resolve()
    packer = repo_root / PACKER_REL
    if not packer.is_file():
        raise AssetPackError(f'missing core packer at {packer} (is the core submodule initialized?)')

    cfg = _resolve_repo_relative(repo_root, config_path, 'config_path')
    if not cfg.is_file():
        raise AssetPackError(f'missing asset pack config at {cfg}')

    validated_r2 = validate_r2_config(r2_config, default_game=default_game)
    if validated_r2 is not None and not (repo_root / PUBLISHER_REL).is_file():
        raise AssetPackError(
            f'missing core R2 publisher at {repo_root / PUBLISHER_REL} (is the core submodule initialized?)'
        )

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
    with _out_dir_lock(out_root, timeout=timeout):
        code, output = runner(argv, cwd=repo_root, timeout=timeout)
        if code != 0:
            raise AssetPackError(f'build_packs.py failed (exit {code}): {output.strip()[-400:]}')

        summary = _parse_json_output(output)

        if not check and not manifest_out.is_file():
            raise AssetPackError(f'build_packs.py succeeded without writing {manifest_out}')

        r2_summary = None
        if validated_r2 is not None:
            r2_summary = publish_packs_to_r2(
                repo_root,
                out_root,
                validated_r2,
                check=check,
                run=runner,
                python=python,
                timeout=timeout,
                default_game=default_game,
            )

        if not check:
            sync_manifest_file(manifest_out, dest)

    result = {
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
    if r2_summary is not None:
        result['r2'] = r2_summary
    return result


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
    parser.add_argument('--r2-game', default=None, help='Publish built packs to Cloudflare R2 under this game slug')
    parser.add_argument('--r2-credentials-file', default=None, help='Private R2 credentials JSON/.env file outside repo')
    parser.add_argument('--r2-bucket', default=None, help='Cloudflare R2 bucket name')
    parser.add_argument('--r2-account-id', default=None, help='Cloudflare R2 account ID')
    parser.add_argument('--r2-endpoint-url', default=None, help='Optional Cloudflare R2 endpoint URL override')
    parser.add_argument('--r2-keep-generations', type=int, default=None, help='Recent manifest generations to keep in R2')
    parser.add_argument('--r2-max-bucket-gib', type=float, default=None, help='Shared R2 bucket ceiling in GiB')
    parser.add_argument('--r2-dry-run', action='store_true', help='Plan R2 upload/prune without writing to R2')
    parser.add_argument('--json', action='store_true', help='Print machine-readable JSON result')
    args = parser.parse_args(argv)

    r2_config = None
    if args.r2_game:
        r2_config = {'enabled': True, 'game': args.r2_game}
        for key, val in (
            ('credentials_file', args.r2_credentials_file),
            ('bucket', args.r2_bucket),
            ('account_id', args.r2_account_id),
            ('endpoint_url', args.r2_endpoint_url),
            ('keep_generations', args.r2_keep_generations),
            ('max_bucket_gib', args.r2_max_bucket_gib),
        ):
            if val is not None:
                r2_config[key] = val
        if args.r2_dry_run:
            r2_config['dry_run'] = True

    try:
        result = build_and_sync_packs(
            args.repo,
            args.out_dir,
            base_url=args.base_url,
            config_path=args.config,
            manifest_dest=args.manifest_dest,
            clean=not args.no_clean,
            check=args.check,
            r2_config=r2_config,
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
