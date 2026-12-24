#!/usr/bin/env python3
"""A pretend hosting setup for drawing the launcher's hosting tabs (Civ13.exe --render-tabs).

    python host_fixture.py make <new-folder> [--single]

writes a launcher data folder with a host.json whose control scripts, region group and
bot are copies of this file. Run as one of those copies it only prints a canned status
or check-update line, so the launcher can be drawn in every state (running, asleep,
stopped, working, out of date, failed) without a game server, a compiler or a network.
Nothing here starts, stops or changes anything: every other action is refused.
"""
import json
import shutil
import sys
from pathlib import Path

OLD = '4f1c2d7' + '0' * 33
NEW = '9be03aa' + '1' * 33

REGIONS = [
    ('gaia', 'Gaia', 1714, 1814, {
        'state': 'awake', 'listening': True, 'busy': False, 'world': {'ready': 1, 'clients': 7, 'revision': '123456789abcdef0123456789abcdef012345678', 'committed': 1795831200},
        'last_successful_save_utc': '2026-12-02 08:06',
        'operation': {'action': 'start', 'phase': 'done', 'error': None},
        'stage': {'phase': 'ready', 'pending': True}, 'transfer_agent': True,
        'region_view': {'epoch': {'ordinal': 3}, 'calendar': {
            'clock': '06:40 AM', 'phase': 'Early Morning', 'season': 'WINTER', 'zone': -2, 'season_left': 37}}}, 3),
    ('railyard', 'Rail Yard', 1715, 1815, {
        'state': 'asleep', 'listening': True, 'busy': False,
        'last_successful_save_utc': '2026-12-02 12:17',
        'operation': {'action': 'update', 'phase': 'compiled', 'error': None},
        'stage': {'phase': 'current'}, 'transfer_agent': True}, 0),
    ('barren', 'Mars', 1716, 1816, {
        'state': 'awake', 'listening': True, 'busy': False, 'world': {'ready': 1, 'clients': 2},
        'operation': {'action': 'start', 'phase': 'done', 'error': None},
        'watchdog': {'restarts': [1], 'last_event': 'hang'}, 'transfer_agent': True,
        'region_view': {'epoch': {'ordinal': 3}}}, 3),
    ('moon', 'Moon', 1717, 1817, {
        'state': 'stopped', 'listening': False, 'busy': False,
        'operation': {'action': 'stop', 'phase': 'done', 'error': None}, 'transfer_agent': False}, 3),
    ('opensea', 'Open Sea', 1718, 1818, {
        'state': 'awake', 'listening': True, 'busy': True, 'world': {'ready': 1, 'clients': 1},
        'operation': {'action': 'handover', 'phase': 'loading the standby', 'error': None},
        'stage': {'phase': 'ready', 'pending': True}, 'standby': {'port': 1728, 'listening': True},
        'transfer_agent': True, 'region_view': {'calendar': {
            'clock': '09:40 PM', 'phase': 'Night', 'season': 'SUMMER', 'zone': 13, 'season_left': 212}}}, 3),
    ('barracks', 'Barracks', 1719, 1819, {
        'state': 'stopped', 'listening': False, 'busy': False,
        'operation': {'action': 'update', 'phase': 'failed',
                      'error': 'compile failed: code/modules/tdm_barracks/vote.dm:212: error: undefined var'},
        'transfer_agent': False}, 3),
    ('orbit', 'Orbit', 1720, 1820, {
        'state': 'awake', 'listening': True, 'busy': False, 'world': {'ready': 1, 'clients': 0},
        'operation': {'action': 'start', 'phase': 'done', 'error': None},
        'stage': {'phase': 'failed', 'error': 'compile.lock is held by another build'},
        'transfer_agent': True, 'region_view': {'epoch': {'ordinal': 3}}}, 3),
    ('europe', 'Europe', 1722, 1822, {
        'state': 'awake', 'listening': True, 'busy': False, 'world': {'ready': 1, 'clients': 0},
        'operation': {'action': 'start', 'phase': 'done', 'error': None}, 'stage': {'phase': 'current'},
        'transfer_agent': True, 'region_view': {'epoch': {'ordinal': 3}, 'calendar': {
            'clock': '09:40 AM', 'phase': 'Morning', 'season': 'WINTER', 'zone': 1, 'season_left': 37}}}, 0),
    ('island', 'Island', 1721, 1821, {
        'state': 'cold', 'listening': False, 'busy': False,
        'operation': {'action': 'stop', 'phase': 'done', 'error': None}, 'stage': {'phase': 'current'},
        'transfer_agent': False}, 0),
    # Val's board (2026-11-22): a refused save, a deferred handover that is only waiting, and several asleep lands
    # whose running build cannot guard an automatic handover (drawn as one shared banner).
    ('moonbase', 'Moon', 1723, 1823, {
        'state': 'awake', 'listening': True, 'busy': False, 'world': {'ready': 0, 'clients': 0,
            'error': 'World save refused: the saved world did not load; it is kept as it was until it can be loaded.'},
        'watchdog': {'restarts': [1, 2], 'last_event': 'crash'}, 'transfer_agent': True}, 27),
    ('greenland', 'Greenland', 1747, 1847, {
        'state': 'awake', 'listening': True, 'busy': False, 'world': {'ready': 1, 'clients': 0},
        'operation': {'action': 'auto-handover', 'phase': 'failed', 'updated': 1763823000,
                      'error': 'the world has not saved since the last player; automatic update deferred'},
        'stage': {'phase': 'ready', 'pending': True}, 'transfer_agent': True}, 3),
] + [(rid, name, port, port + 100, {
        'state': 'asleep', 'listening': True, 'busy': False,
        'operation': {'action': 'auto-handover', 'phase': 'failed', 'updated': 1763823000,
                      'error': 'the running build cannot guard an empty handover; automatic update deferred'},
        'stage': {'phase': 'ready', 'pending': True}, 'transfer_agent': True}, 3)
    for rid, name, port in (('africa', 'Africa', 1741), ('asia', 'Asia', 1743), ('oceania', 'Oceania', 1742))]
# The persistent station: a second group of the same host (also_serve in earth.json).
STATION = {'port': 1901, 'name': 'Extended Station', 'kind': 'STATION', 'state': 'awake', 'listening': True, 'busy': False,
           'world': {'ready': 1, 'clients': 3}, 'last_successful_save_utc': '2026-12-02 11:40',
           'operation': {'action': 'start', 'phase': 'done', 'error': None}, 'stage': {'phase': 'current'}}


def check(component, behind, running=False):
    reason = None if behind and not running else ('stop the server before updating' if behind else 'up to date')
    return {'component': component, 'current': OLD if behind else NEW, 'available': NEW, 'behind': behind,
            'can_update': reason is None, 'reason': reason}


def answer(role, action, config=''):
    if role == 'shard_group.py' and Path(config).name == 'station.json':
        if action == 'status':
            return {'group': 'station', 'mainland': 'station', 'regions': {'station': STATION}}
        if action == 'check-update':
            return dict(check('server', 0), regions={'station': dict(check('server', 0), region='station')})
    elif role == 'shard_group.py':
        if action == 'status':
            return {'group': 'earth', 'coordinator': True,
                    'regions': {rid: dict(entry, name=name, port=port) for rid, name, port, _, entry, _ in REGIONS}}
        if action == 'check-update':
            regions = {rid: dict(check('server', behind, entry['listening']), region=rid)
                       for rid, _, _, _, entry, behind in REGIONS}
            return dict(check('server', 3, True), regions=regions)
        if action == 'help-status':
            return {'configured': True, 'stopped': False, 'config': 'player-help.json', 'regions': {
                'gaia': {'running': True, 'pid': 4312, 'wanted': True, 'enabled': True, 'heartbeat_age_seconds': 1},
                'railyard': {'running': True, 'pid': 4980, 'wanted': True, 'enabled': True, 'heartbeat_age_seconds': 2},
                'barren': {'running': False, 'pid': None, 'wanted': False, 'enabled': False}}}
        if action == 'transfer-agents-status':
            regions = {}
            for rid, name, port, travel, entry, _ in REGIONS:
                running = bool(entry.get('transfer_agent'))
                pid = 5000 + port if running else None
                regions[rid] = {
                    'name': name, 'port': travel, 'running': running, 'pid': pid,
                    'pids': [pid] if pid else [], 'answering': running, 'stopped': False, 'outdated': False,
                    'starting': False, 'active': 2 if rid == 'gaia' and running else 0,
                    'pending': 1 if rid == 'gaia' and running else 0,
                    'journal': 7 if rid == 'gaia' and running else 0, 'ledger_seq': 7 if rid == 'gaia' and running else 0,
                    'hold_reason': 'rollback: loaded save ledger 3, store ledger 7' if rid == 'orbit' else None,
                    'log': str(Path(config).parent / 'regions' / rid / 'data' / 'shard-host' / 'agent.log')}
            return {'configured': True, 'coordinator': True, 'regions': regions}
    elif role == 'gaia_host.py':
        if action == 'status':
            return dict(REGIONS[0][4], port=REGIONS[0][2], lifecycle_token=True)
        if action == 'check-update':
            return check('server', 3, True)
    elif role == 'control.php':
        if action == 'status':
            return {'running': True, 'stop_pending': False, 'reload_pending': False}
        if action == 'check-update':
            return dict(check('bot', 0), fresh=True, running=True)
    return None


def stub(argv):
    role = Path(argv[0]).name
    action = next((word for word in argv[1:] if word in ('status', 'check-update', 'help-status', 'transfer-agents-status')), None)
    config = argv[argv.index('--config') + 1] if '--config' in argv[:-1] else ''
    result = answer(role, action, config)
    if result is None:
        print(json.dumps({'ok': False, 'refused': 'this is a drawing fixture; nothing runs'}))
        return 1
    print(json.dumps(dict(result, ok=True)))
    return 0


def make(target, single):
    target = Path(target).resolve()
    if target.exists():
        raise SystemExit('refusing to write into an existing folder: %s' % target)
    repo, game, bot = target / 'checkout', target / 'game', target / 'bot'
    for folder in (repo / 'scripts' / 'gaia-host', repo / 'scripts' / 'shard-group', repo / 'scripts' / 'windows' / 'host',
                   game, bot / 'scripts' / 'windows', target / 'launcher'):
        folder.mkdir(parents=True)
    here = Path(__file__).resolve()
    for copy in (repo / 'scripts' / 'gaia-host' / 'gaia_host.py', repo / 'scripts' / 'shard-group' / 'shard_group.py',
                 bot / 'scripts' / 'windows' / 'control.php'):
        shutil.copyfile(here, copy)
    for name in ('deploy.bat', 'restart-host.bat'):
        (repo / 'scripts' / 'windows' / 'host' / name).write_text('@exit /b 1\r\n', encoding='ascii')
    (game / 'civ13.dmb').write_bytes(b'')
    (game / 'gaia-host.json').write_text('{}', encoding='utf-8')
    group = target / 'earth.json'
    group.write_text(json.dumps({'group': 'earth', 'mainland': 'gaia', 'root': str(target / 'regions'), 'regions': [
        {'id': rid, 'name': name, 'port': port, 'transfer_port': travel} for rid, name, port, travel, _, _ in REGIONS],
        'also_serve': [str(target / 'station.json')]}, indent=2), encoding='utf-8')
    (target / 'station.json').write_text(json.dumps({'group': 'station', 'root': str(target / 'station'), 'regions': [
        {'id': 'station', 'name': STATION['name'], 'kind': 'STATION', 'port': STATION['port']}]}, indent=2), encoding='utf-8')
    profile = bot / 'profile.json'
    profile.write_text(json.dumps({'http_port': 55555}), encoding='utf-8')
    control = {'python': sys.executable, 'script': str(repo / 'scripts' / 'gaia-host' / 'gaia_host.py'),
               'config': str(game / 'gaia-host.json')}
    if not single:
        control['group'] = str(group)
    host = {'schema': 1, 'game_directory': str(game), 'world': 'civ13.dmb', 'port': REGIONS[0][2], 'control': control,
            'bot': {'php': sys.executable, 'root': str(bot), 'profile': str(profile)},
            'mesh': {'enabled': False, 'root': str(target / 'mesh-node')}}
    (target / 'launcher' / 'host.json').write_text(json.dumps(host, indent=2), encoding='utf-8')
    print(target / 'launcher')


if __name__ == '__main__':
    if len(sys.argv) >= 3 and sys.argv[1] == 'make' and Path(sys.argv[0]).name == 'host_fixture.py':
        make(sys.argv[2], '--single' in sys.argv[3:])
    else:
        sys.exit(stub(sys.argv))
