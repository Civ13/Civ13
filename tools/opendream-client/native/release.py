"""Stage exact native launcher drafts and publish exact tags without overwriting assets."""
import argparse
import base64
import hashlib
import json
from pathlib import Path
import re
import subprocess
import tempfile
from urllib.parse import quote, unquote, urlparse

REPO = 'Civ13/Civ13'
FEED = 'native-launcher-updates'
VERSION = re.compile(r'(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\Z')
SHA = re.compile(r'[a-f0-9]{40}\Z')


def digest(path):
    with open(path, 'rb') as stream:
        return hashlib.file_digest(stream, 'sha256').hexdigest()


def encoded(value):
    return (json.dumps(value, sort_keys=True, indent=2) + '\n').encode('utf-8')


def byond_identity(contract):
    """Bind packaging to the complete exact-tag compiler contract, including hashes."""
    if (not isinstance(contract, dict) or type(contract.get('schema')) is not int or contract['schema'] != 1
            or not isinstance(contract.get('version'), str)
            or not re.fullmatch(r'[1-9][0-9]{0,4}\.[1-9][0-9]{0,4}', contract['version'])
            or any(int(part) > 65534 for part in contract['version'].split('.'))
            or not isinstance(contract.get('sha256'), str)
            or not re.fullmatch(r'[a-fA-F0-9]{64}', contract['sha256'])
            or type(contract.get('bytes')) is not int or not 0 < contract['bytes'] <= 64 * 1024 * 1024
            or contract.get('url') != 'https://www.byond.com/download/build/'
                + contract['version'].split('.')[0] + '/' + contract['version'] + '_byond.exe'):
        raise ValueError('Invalid compiler BYOND contract.')
    return {'version': contract['version'], 'contract_sha256': hashlib.sha256(encoded(contract)).hexdigest()}


def inspect_byond(executable):
    # This entrypoint returns embedded data before updates, registry access or UI.
    result = subprocess.run([str(executable.resolve()), '--byond-contract'], capture_output=True,
                            check=True, timeout=30, text=True, encoding='utf-8')
    return json.loads(result.stdout)


def verify_byond(executable, contract, inspect=inspect_byond):
    identity = byond_identity(contract)
    embedded = inspect(executable)
    if byond_identity(embedded) != identity or embedded != contract:
        raise ValueError('Published launcher BYOND contract differs from the compiler contract.')
    return identity


def version(value):
    if not isinstance(value, str) or not VERSION.fullmatch(value):
        raise ValueError('Expected a three-part numeric launcher version.')
    result = tuple(map(int, value.split('.')))
    if any(component > 65534 for component in result):
        raise ValueError('Launcher version exceeds Windows PE version limits.')
    return result


def make_plan(event, configured, head, tagged_head, byond):
    release = event.get('release', {})
    tag = release.get('tag_name', '')
    if (event.get('action') != 'published' or event.get('repository', {}).get('full_name', '').lower() != REPO.lower()
            or release.get('draft') is not False or type(release.get('prerelease')) is not bool
            or type(release.get('id')) is not int or release['id'] <= 0
            or not isinstance(tag, str) or not re.fullmatch(r'[A-Za-z0-9][A-Za-z0-9._/-]{0,199}', tag)
            or '..' in tag or not SHA.fullmatch(head) or tagged_head != head):
        raise ValueError('Release identity, publication state or exact tag commit is invalid.')
    if tag.lower().startswith('byond-toolchain-cache-'):
        raise ValueError('BYOND toolchain cache releases are not launcher releases.')
    if tag.lower().startswith('social-sdk-runtime-'):
        raise ValueError('Social SDK runtime releases are not launcher releases.')
    return release_plan(release, configured, head, byond)


def release_plan(release, configured, head, byond):
    tag = release['tag_name']
    configured_version = configured.get('version')
    if configured.get('schema') != 1:
        raise ValueError('Invalid launcher version configuration.')
    version(configured_version)
    # Existing dated game release names remain supported via exact-tag version.json.
    semantic_tag = re.fullmatch(r'(?:launcher-)?v?(\d+\.\d+\.\d+)', tag)
    if semantic_tag and semantic_tag.group(1) != configured_version:
        raise ValueError('Semantic release tag differs from exact-tag launcher version.json.')
    return {'schema': 1, 'repo': REPO, 'release_id': release['id'], 'tag': tag,
            'head': head, 'version': configured_version, 'prerelease': release['prerelease'],
            'byond': byond_identity(byond)}


class ApiError(RuntimeError):
    def __init__(self, message, status=None):
        super().__init__(message)
        self.status = status


class GitHub:
    def api(self, endpoint, body=None, method=None):
        command = ['gh', 'api', f'repos/{REPO}/{endpoint}']
        if method:
            command += ['--method', method]
        if body is not None:
            command += ['--input', '-']
        response = subprocess.run(command, input=encoded(body) if body is not None else None,
                                  capture_output=True, check=False)
        if response.returncode:
            # Never print request headers or credentials. Preserve only bounded API diagnostics.
            stderr = response.stderr.decode('utf-8', errors='replace')
            raise ApiError(stderr[:1000], 404 if 'HTTP 404' in stderr else None)
        return json.loads(response.stdout)

    def upload(self, tag, paths):
        subprocess.run(['gh', 'release', 'upload', tag, *map(str, paths), '--repo', REPO], check=True)

    def download(self, tag, name, destination):
        subprocess.run(['gh', 'release', 'download', tag, '--repo', REPO,
                        '--pattern', name, '--dir', str(destination)], check=True)
        return destination / name

    def upload_draft_asset(self, release_id, path):
        url = f'https://uploads.github.com/repos/{REPO}/releases/{release_id}/assets?name={quote(path.name)}'
        result = subprocess.run(['gh', 'api', url, '--method', 'POST', '--input', str(path),
                                 '--header', 'Content-Type: application/octet-stream'], capture_output=True)
        if result.returncode:
            raise ApiError(f'GitHub did not confirm upload of {path.name} to draft {release_id}.')

    def download_asset(self, asset_id, destination):
        with destination.open('wb') as stream:
            result = subprocess.run(['gh', 'api', f'repos/{REPO}/releases/assets/{asset_id}',
                                     '--header', 'Accept: application/octet-stream'],
                                    stdout=stream, stderr=subprocess.PIPE)
        if result.returncode:
            raise ApiError(f'GitHub did not return the contents of draft asset {asset_id}.')


def check_release(api, plan):
    release = api.api(f"releases/{plan['release_id']}")
    if (release.get('id') != plan['release_id'] or release.get('tag_name') != plan['tag']
            or release.get('draft') is not False or release.get('prerelease') != plan['prerelease']):
        raise ValueError('Release changed during deployment.')
    if api.api('commits/' + quote(plan['tag'], safe=''))['sha'] != plan['head']:
        raise ValueError('Release tag moved during deployment.')


def asset_map(api, plan):
    assets = api.api(f"releases/{plan['release_id']}/assets?per_page=100")
    if len(assets) >= 100:
        raise ValueError('Release assets exceed bounded deployment inventory.')
    result = {}
    for asset in assets:
        if asset['name'] in result:
            raise ValueError('Duplicate release asset names.')
        result[asset['name']] = asset
    return result


def asset_url(asset, plan):
    url = asset.get('browser_download_url', '')
    parsed = urlparse(url)
    prefix = '/Civ13/Civ13/releases/download/'
    suffix = '/' + asset['name']
    if (parsed.scheme != 'https' or parsed.netloc != 'github.com' or parsed.query or parsed.fragment
            or not parsed.path.startswith(prefix) or not parsed.path.endswith(suffix)
            or unquote(parsed.path[len(prefix):-len(suffix)]) != plan['tag']):
        raise ValueError('Release asset URL differs from the planned repository/tag.')
    return url


def verify_asset(api, plan, asset, local):
    asset_url(asset, plan)
    expected = verify_asset_metadata(asset, local)
    with tempfile.TemporaryDirectory(prefix='civ13-release-readback-') as temporary:
        received = api.download(plan['tag'], local.name, Path(temporary))
        if digest(received) != expected:
            raise ValueError('Release asset readback hash differs; feed unchanged.')


def verify_asset_metadata(asset, local):
    expected = digest(local)
    if asset.get('state') != 'uploaded' or asset.get('size') != local.stat().st_size:
        raise ValueError('Existing or uploaded release asset is incomplete or differs in size.')
    if asset.get('digest') and asset['digest'] != 'sha256:' + expected:
        raise ValueError('Release asset digest differs; immutable assets will not be overwritten.')
    return expected


def verify_draft_asset(api, asset, local):
    expected = verify_asset_metadata(asset, local)
    asset_id = asset.get('id')
    if type(asset_id) is not int or asset_id <= 0:
        raise ValueError('Draft asset ID is invalid.')
    with tempfile.TemporaryDirectory(prefix='civ13-draft-readback-') as temporary:
        received = Path(temporary) / local.name
        api.download_asset(asset_id, received)
        if digest(received) != expected:
            raise ValueError('Draft asset readback hash differs.')


def feed_policy(current, desired):
    for manifest in (current, desired):
        if (manifest.get('schema') != 1 or not re.fullmatch(r'[a-f0-9]{64}', manifest.get('sha256', ''))):
            raise ValueError('Invalid native feed manifest.')
        version(manifest['version'])
    if version(desired['version']) < version(current['version']):
        raise ValueError('Stable launcher feed cannot downgrade.')
    if version(desired['version']) == version(current['version']):
        if desired != current:
            raise ValueError('Same launcher version cannot change bytes or release URL.')
        return False
    return True


def activate_feed(api, desired):
    parent = None
    tree = None
    try:
        ref = api.api('git/ref/heads/' + FEED)
    except ApiError as error:
        if error.status != 404:
            raise
    else:
        parent = ref['object']['sha']
        # Read through the exact parent, so concurrent deployments cannot mix snapshots.
        current_file = api.api('contents/native-launcher-channel.json?ref=' + parent)
        current = json.loads(base64.b64decode(current_file['content'], validate=False))
        if not feed_policy(current, desired):
            return 'unchanged'
        tree = api.api('git/commits/' + parent)['tree']['sha']
    blob = api.api('git/blobs', {'encoding': 'base64', 'content': base64.b64encode(encoded(desired)).decode('ascii')}, 'POST')['sha']
    tree_request = {'tree': [{'path': 'native-launcher-channel.json', 'mode': '100644', 'type': 'blob', 'sha': blob}]}
    if tree:
        tree_request['base_tree'] = tree
    new_tree = api.api('git/trees', tree_request, 'POST')['sha']
    commit = api.api('git/commits', {'message': 'Publish verified native launcher ' + desired['version'],
                    'tree': new_tree, 'parents': [parent] if parent else []}, 'POST')['sha']
    published = api.api('contents/native-launcher-channel.json?ref=' + commit)
    if json.loads(base64.b64decode(published['content'])) != desired:
        raise ValueError('Committed feed content differs; previous feed unchanged.')
    if parent:
        # No force: a competing sibling commit fails without changing the winning feed.
        api.api('git/refs/heads/' + FEED, {'sha': commit, 'force': False}, 'PATCH')
    else:
        api.api('git/refs', {'ref': 'refs/heads/' + FEED, 'sha': commit}, 'POST')
    return 'activated'


def release_assets(plan, executable, output, client_channel):
    sha256 = digest(executable)
    output.mkdir(parents=True, exist_ok=True)
    checksum = output / 'Civ13.exe.sha256'
    checksum.write_text(sha256 + '  Civ13.exe\n', encoding='utf-8')
    metadata = output / 'native-launcher-release.json'
    metadata.write_bytes(encoded({**plan, 'exe': {'name': 'Civ13.exe', 'sha256': sha256,
                        'size': executable.stat().st_size}, 'client_channel_sha256': digest(client_channel)}))
    return executable, checksum, metadata


def check_draft(api, release_id, head, configured_version):
    if type(release_id) is not int or release_id <= 0 or not SHA.fullmatch(head):
        raise ValueError('Expected a numeric draft release ID and full build SHA.')
    draft = api.api(f'releases/{release_id}')
    if (draft.get('id') != release_id or draft.get('draft') is not True
            or draft.get('prerelease') is not False or draft.get('target_commitish') != head
            or draft.get('tag_name') != 'launcher-v' + configured_version):
        raise ValueError('Expected the unpublished stable launcher draft for this exact build SHA.')
    tag = quote(draft['tag_name'], safe='')
    try:
        api.api('git/ref/tags/' + tag)
    except ApiError as error:
        if error.status != 404:
            raise
    else:
        if api.api('commits/' + tag)['sha'] != head:
            raise ValueError('An existing draft tag resolves to a different commit.')
    return draft


def stage_draft(api, release_id, configured, head, executable, output, client_channel, byond,
                inspect=inspect_byond):
    configured_version = configured.get('version')
    version(configured_version)
    draft = check_draft(api, release_id, head, configured_version)
    if executable.name != 'Civ13.exe' or executable.stat().st_size == 0:
        raise ValueError('A nonempty tested Civ13.exe is required.')
    plan = release_plan(draft, configured, head, byond)
    verify_byond(executable, byond, inspect)
    paths = release_assets(plan, executable, output, client_channel)
    assets = asset_map(api, plan)
    for path in paths:
        if path.name in assets:
            verify_draft_asset(api, assets[path.name], path)
    for path in paths:
        if path.name not in assets:
            check_draft(api, release_id, head, configured_version)
            api.upload_draft_asset(release_id, path)
    assets = asset_map(api, plan)
    for path in paths:
        if path.name not in assets:
            raise ValueError('Draft upload incomplete.')
        verify_draft_asset(api, assets[path.name], path)
    check_draft(api, release_id, head, configured_version)
    return {'draft': True, 'release_id': release_id, 'tag': plan['tag'], 'head': head, 'version': plan['version'],
            'assets': [{key: assets[path.name].get(key) for key in ('id', 'name', 'size', 'digest')}
                       for path in paths], 'sha256': digest(executable)}


def publish(api, plan, executable, output, client_channel, byond, inspect=inspect_byond):
    # Refuse stale/wrong embedded requirements before touching release assets/feed.
    if verify_byond(executable, byond, inspect) != plan['byond']:
        raise ValueError('BYOND compiler contract changed after release planning.')
    check_release(api, plan)
    paths = release_assets(plan, executable, output, client_channel)
    assets = asset_map(api, plan)
    # Validate every pre-existing asset before adding missing ones; never --clobber.
    for path in paths:
        if path.name in assets:
            verify_asset(api, plan, assets[path.name], path)
    missing = [path for path in paths if path.name not in assets]
    if missing:
        api.upload(plan['tag'], missing)
    check_release(api, plan)
    assets = asset_map(api, plan)
    for path in paths:
        if path.name not in assets:
            raise ValueError('Release upload incomplete; feed unchanged.')
        verify_asset(api, plan, assets[path.name], path)
    check_release(api, plan)
    sha256 = digest(executable)
    desired = {'schema': 1, 'version': plan['version'], 'url': asset_url(assets['Civ13.exe'], plan), 'sha256': sha256}
    # Stable releases only. Prereleases generate assets without changing the stable feed.
    result = 'prerelease-not-activated' if plan['prerelease'] else activate_feed(api, desired)
    return {'head': plan['head'], 'version': plan['version'], 'sha256': sha256, 'feed': result, 'url': desired['url']}


def git(*args):
    return subprocess.check_output(['git', *args], text=True).strip()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('mode', choices=['plan', 'publish', 'verify-byond', 'stage-draft'])
    parser.add_argument('--event', type=Path)
    parser.add_argument('--output', type=Path)
    parser.add_argument('--executable', type=Path)
    parser.add_argument('--draft-release-id', type=int)
    options = parser.parse_args()
    native = Path(__file__).resolve().parent
    byond = json.loads((native.parents[1] / 'byond/version.json').read_text(encoding='utf-8'))
    if options.mode == 'verify-byond':
        if not options.executable:
            parser.error('--executable is required')
        print(json.dumps(verify_byond(options.executable, byond)))
        return
    configured = json.loads((native / 'version.json').read_text())
    if options.mode == 'stage-draft':
        if not options.draft_release_id or not options.output or not options.executable:
            parser.error('--draft-release-id, --output and --executable are required for draft staging')
        print(json.dumps(stage_draft(GitHub(), options.draft_release_id, configured, git('rev-parse', 'HEAD'),
                                     options.executable, options.output, native.parent / 'channel.json', byond)))
        return
    if not options.event or not options.output:
        parser.error('--event and --output are required for release planning/publication')
    event = json.loads(options.event.read_text(encoding='utf-8-sig'))
    tag = event.get('release', {}).get('tag_name', '')
    plan = make_plan(event, configured, git('rev-parse', 'HEAD'),
                     git('rev-parse', '--verify', 'refs/tags/' + tag + '^{commit}'), byond)
    options.output.mkdir(parents=True, exist_ok=True)
    if options.mode == 'plan':
        (options.output / 'plan.json').write_bytes(encoded(plan))
        print(json.dumps(plan))
        return
    if not options.executable or options.executable.name != 'Civ13.exe':
        raise ValueError('The checked and tested Civ13.exe is required.')
    if json.loads((options.output / 'plan.json').read_text()) != plan:
        raise ValueError('Build plan differs from current exact-tag identity.')
    print(json.dumps(publish(GitHub(), plan, options.executable, options.output, native.parent / 'channel.json', byond)))


if __name__ == '__main__':
    main()
