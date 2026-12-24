"""The games a host runs beside its main world, switched on and off (the launcher's Games tab).

    python shard_group.py --config group.json games
    python shard_group.py --config group.json game-on --game ID [--port N] [--apply]
    python shard_group.py --config group.json game-off --game ID [--apply]

`games` lists every game this checkout can host: the main world, each server of its own
(shard_group.BESIDE: its group file is <id>.json beside the main group's), and Hotel
Delphine, which has no server but opens inside the tutorial region for the page in Discord.
It changes nothing.

`game-on` sets a game up when it is not yet (add_beside, after fetching Pocket Stronghold's
own repository when it needs that), clears keep_down on its worlds and starts its front ones.
`game-off` sets keep_down on every one of its worlds, so nothing wakes them, and asks those
that run to stop as Save and stop does. Its group file, folders, saves and records stay, and
game-on brings it back as it was. The main world is never switched here.

Both print the plan and change nothing until --apply. A plan says what will happen to whoever
is playing, and every problem that stops it. The guides for each game are in docs/hosting/.
"""
import concurrent.futures
import json
from pathlib import Path
import shutil

from gaia_host import Refused

# In the order the launcher shows them. about: one line on what it is. stop: what a stop does to
# the people playing and to what they made. memory: roughly what it needs while it runs.
GAMES = {
    'tdm': {'name': 'Civ13 Barracks and Battle', 'about': 'Team battles, with a Barracks to practise and wait in.',
            'stop': 'Neither world saves: a battle ends unfinished and everyone is disconnected at once, without a countdown. '
                    'Records, leaderboards and safe rooms stay.'},
    'pocket-stronghold': {'name': 'Pocket Stronghold 13', 'about': 'The dwarf fortress game with everybody in one world, round after round.',
                          'stop': 'Its rounds are not saved: this one ends and everyone is disconnected at once, without a countdown.'},
    'fortress': {'name': 'Fortress Mode', 'about': 'Pocket Stronghold with a lobby, where every party has a fortress of its own that is saved.',
                 'stop': 'Each fortress gives its players the usual countdown, saves and stops. The lobby ends at once.',
                 'memory': 'Each running fortress needs about 700 MB of memory, besides the lobby.'},
    'hotel': {'name': 'Hotel Delphine', 'about': 'A hotel to meet and dance in, on the Civ13 page inside Discord.',
              'stop': 'Guests are sent out within a minute. Nothing in the hotel is saved. The tutorial and the game\'s own page keep running.'},
    'deep-crew': {'name': 'Deep Crew', 'about': 'A crew takes a submarine out on jobs, round after round.',
                  'stop': 'Its rounds are not saved: this one ends and everyone is disconnected at once, without a countdown.'},
    'outbreak': {'name': 'Outbreak', 'about': 'Survival among the dead, in a county that remembers what happened in it.',
                 'stop': 'Players get the usual countdown, and the world writes everything down before it ends.'},
    'station': {'name': 'Extended Station', 'about': 'The space station, kept for good.',
                'stop': 'Players get the usual countdown, and the station saves before it stops.'},
}
HOTEL_KIND = 'TUTORIAL'  # always up and never saves, which is what the hotel asks of its region
RUNNING = ('awake', 'asleep')


def game_group(sg, group, game):
    """(the game's group, whether the main group's host service is told to serve it). A file that is
    there but not named in also_serve was set up by hand or taken out. (None, False) without one."""
    listed = sg.beside_group(group, game)
    if listed:
        return listed, True
    path = Path(group['_path']).with_name(game + '.json')
    if not path.is_file() or path.resolve() == Path(group['_path']).resolve():
        return None, False
    found = sg.check_group(json.loads(path.read_text(encoding='utf-8-sig')), path)
    if all(region['kind'] != sg.BESIDE[game]['kind'] for region in found['regions']):
        raise ValueError('%s is not a group for this game' % path)
    return found, False


def watched(sg, other, platform=None):
    """Whether the running host service has loaded this game's group (its host-service.json). It takes a new
    game only when it starts, so being named in also_serve is not enough: a switch-on that broke off, or a
    restart that failed, leaves a game nothing restarts after a crash or updates."""
    return sg.group_ports.service_state(sg, other, platform or sg.Platform()) == 'reloads'


def main_game(sg, group):
    """The id of the game the main group itself is, by its mainland, or None for the persistent world."""
    kind = next(region['kind'] for region in group['regions'] if region['id'] == group['mainland'])
    return next((game for game, spec in sg.BESIDE.items() if spec['kind'] == kind), None)


def read_worlds(sg, group, platform=None):
    """What each world of a group is doing, front worlds first."""
    status = sg.group_status(group, platform=platform)['regions']
    front = {region['id'] for region, _host in sg.front_worlds(group, platform)}
    worlds = []
    for region in sorted(group['regions'], key=lambda region: region['id'] not in front):
        entry = status.get(region['id']) or {}
        view, last = entry.get('region_view') or {}, entry.get('operation') or {}
        players = view.get('players')
        worlds.append({'id': region['id'], 'name': region['name'], 'port': region['port'], 'front': region['id'] in front,
                       'state': entry.get('state', 'unknown'), 'busy': bool(entry.get('busy')),
                       'action': last.get('action'), 'phase': last.get('phase'),
                       'players': players if type(players) is int and players >= 0 else None,
                       'answers': entry.get('state') != 'awake' or bool(view) and 'error' not in view,
                       'error': str(last.get('error') or '')[:300] if last.get('phase') == 'failed' else entry.get('error')})
    return worlds


def head_count(worlds):
    """How many play on a game's worlds, or None while one that runs has not said. A sleeping one is empty."""
    if any(w['players'] is None and w['state'] in ('awake', 'unknown') for w in worlds):
        return None
    up = [w for w in worlds if w['state'] in RUNNING]
    return sum(w['players'] or 0 for w in up) if up else None


def describe(enabled, worlds):
    """(state, problem) of a server from its worlds. A lent fortress slot that is down is no trouble."""
    up = [w for w in worlds if w['state'] in RUNNING]
    busy = next((w for w in worlds if w['busy']), None)
    failed = next((w for w in worlds if w['error'] and (w['front'] or w['state'] in RUNNING)), None)
    problem = '%s: %s' % (failed['name'], failed['error']) if failed and not busy else None
    if any(w['state'] == 'unknown' for w in worlds):
        return 'unknown', problem
    if not enabled:
        if busy:
            return 'stopping', None
        if up:
            return 'running', problem or 'It is switched off, but %s still runs. Switch it off again to stop it.' % ' and '.join(w['name'] for w in up)
        return 'off', None
    if busy and busy['front']:
        return ('stopping' if busy['action'] == 'stop' else 'starting' if busy['state'] not in RUNNING else 'working'), None
    front = [w for w in worlds if w['front']]
    if all(w['state'] == 'asleep' for w in front):
        return 'asleep', problem
    if all(w['state'] in RUNNING for w in front):
        silent = next((w for w in front if not w['answers']), None)
        return 'running', problem or ('%s runs but does not answer; it may still be loading.' % silent['name'] if silent else None)
    return 'stopped', problem


def server_entry(sg, group, game, platform=None):
    entry = {'id': game, 'name': GAMES[game]['name'], 'about': GAMES[game]['about'], 'kind': 'server', 'enabled': False,
             'set_up': False, 'state': 'not_set_up', 'port': None, 'players': None, 'problem': None, 'worlds': []}
    try:
        other, served = game_group(sg, group, game)
        if not other:
            return entry
        worlds = read_worlds(sg, other, platform)
        enabled = not sg.dormant(other) and (served or any(w['state'] in RUNNING for w in worlds))
        state, problem = describe(enabled, worlds)
        if state == 'off' and not served and not sg.dormant(other):
            problem = 'It is set up, but the host service does not run it. Switch it on to add it.'
        elif enabled and state in ('running', 'asleep') and not problem and not watched(sg, other, platform):
            problem = 'It runs, but the host service does not watch it. Use Restart host service on the Host server tab.'
        front = next(w for w in worlds if w['front'])
        entry.update(enabled=enabled, set_up=True, state=state, problem=problem, worlds=worlds, config=other['_path'],
                     port=other.get('relay_port') or front['port'], players=head_count(worlds))
    except (OSError, RuntimeError, ValueError, KeyError) as error:
        entry.update(set_up=True, state='unknown', problem=str(error)[:300])
    return entry


def hotel_region(group):
    return (group.get('discord_activity') or {}).get('hotel')


def hotel_doors(sg, group):
    """The regions whose own settings let the page's token into the hotel (write_agent_control). The group
    file and these are written one after the other, so one that failed is found here and tried again."""
    def open_in(region):
        try:
            lines = (sg.region_dir(group, region['id']) / sg.AGENT_CONTROL).read_text(encoding='utf-8-sig').splitlines()
        except OSError:
            return False
        return any(line.split()[:2] == ['agent', sg.DISCORD_PLAY_AGENT] and 'hotel' in line.split()[-1].split(',') for line in lines)
    return [region['id'] for region in group['regions'] if open_in(region)]


def page_config(group):
    """The Discord page's private config, or {}. Only who may come in is read from it."""
    try:
        value = json.loads(Path(group['discord_activity']['config']).read_text(encoding='utf-8-sig'))
    except (OSError, ValueError, KeyError, TypeError):
        return {}
    return value if isinstance(value, dict) else {}


def hotel_entry(sg, group, platform=None):
    entry = {'id': 'hotel', 'name': GAMES['hotel']['name'], 'about': GAMES['hotel']['about'], 'kind': 'page', 'enabled': False,
             'set_up': bool(hotel_region(group)), 'state': 'off', 'port': None, 'players': None, 'problem': None, 'worlds': []}
    try:
        if not group.get('discord_activity'):
            return dict(entry, state='not_set_up')
        chosen = hotel_region(group)
        doors = hotel_doors(sg, group)
        if not chosen:
            return dict(entry, state='running', problem='It is closed on the page, but %s still lets the page in. Switch it off again.'
                        % ' and '.join(doors)) if doors else entry
        app = sg.discord_app_status(group)
        (region, host), = sg.hosts(group, chosen, platform)
        up = host.platform.listening(region['port'])
        entry.update(enabled=True, state='running' if app['running'] and up and chosen in doors else 'stopped', region=chosen, worlds=[])
        if app['stopped']:
            entry['problem'] = 'The Discord page was stopped by hand (discord-app-start starts it).'
        elif not up:
            entry['problem'] = 'It opens in %s, which is not running.' % region['name']
        elif chosen not in doors:
            entry['problem'] = '%s does not let the page in yet. Switch it on again.' % region['name']
        elif not app['running']:
            entry['problem'] = 'The Discord page is not running yet; the host service starts it.'
    except (OSError, RuntimeError, ValueError, KeyError) as error:
        entry.update(state='unknown', problem=str(error)[:300])
    return entry


def main_entry(sg, group):
    game = main_game(sg, group)
    known = GAMES.get(game, {'name': 'Main world', 'about': 'The world the Host server tab runs. Start, stop and update it there.'})
    return {'id': game or 'main-world', 'name': known['name'], 'about': known['about'], 'kind': 'main', 'enabled': True, 'set_up': True,
            'state': 'main', 'port': group.get('relay_port') or next(r['port'] for r in group['regions'] if r['id'] == sg.front_region(group)),
            'players': None, 'problem': None, 'worlds': [], 'config': group['_path']}


def report(sg, group, platform=None):
    """Every game, the main world first. The games are asked side by side: a world that does not
    answer takes several seconds to say so."""
    if group.get('served_by'):
        raise Refused('this group is itself a game beside a main group; ask the main group')
    first = main_entry(sg, group)
    wanted = [game for game in GAMES if game != first['id']]
    one = lambda game: hotel_entry(sg, group, platform) if game == 'hotel' else server_entry(sg, group, game, platform)
    if platform is None:
        with concurrent.futures.ThreadPoolExecutor(max_workers=len(wanted)) as pool:
            return {'games': [first] + list(pool.map(one, wanted))}
    return {'games': [first] + [one(game) for game in wanted]}


def check_game(sg, group, game):
    if group.get('served_by'):
        raise Refused('this group is itself a game beside a main group; switch games on the main group')
    if game == main_entry(sg, group)['id'] or game == 'main-world':
        raise Refused('that is this host\'s main world; start and stop it from the Host server tab')
    if game not in GAMES:
        raise Refused('no game is called %s here' % game)


def answer(game, plan, accepted, **more):
    return dict({'game': game, 'plan': plan, 'accepted': accepted}, **more)


def new_plan(game):
    return {'game': game, 'name': GAMES[game]['name'], 'already': False, 'steps': [], 'problems': [], 'warnings': [], 'players': None}


# -- on ------------------------------------------------------------------------------

def awake(group):
    """The group as it is once it is switched on."""
    return dict(group, regions=[{key: value for key, value in region.items() if key != 'keep_down'} for region in group['regions']])


def clash(sg, group, other):
    """Why the game cannot run beside what this host runs now, or None."""
    try:
        sg.check_groups_together([group] + [g for g in sg.companions(group) if g['_path'] != other['_path']] + [awake(other)])
    except ValueError as error:
        return '%s, so the two cannot run together. Switch the other one off first, or give one of them another port.' % error
    return None


def turn_on(sg, group, game, port=None, apply=False, platform=None):
    check_game(sg, group, game)
    if game == 'hotel':
        if port is not None:
            raise Refused('the hotel has no port of its own')
        return hotel_on(sg, group, apply, platform)
    platform = platform or sg.Platform()
    plan, spec = new_plan(game), sg.BESIDE[game]
    ps13 = spec.get('game') == 'ps13'
    try:
        other, served = game_group(sg, group, game)
    except (OSError, ValueError) as error:
        raise Refused('%s cannot be used: %s; correct it or move it away' % (Path(group['_path']).with_name(game + '.json'), str(error)[:300]))
    clone = None
    if ps13:
        checkout = Path(other['repository']) if other else sg.ps13_checkout(group)
        if not (checkout / '.git').exists():
            if checkout.exists() and any(checkout.iterdir()):
                plan['problems'].append('%s is there but is not a copy of Pocket Stronghold 13; move it away' % checkout)
            else:
                clone = checkout
                plan['steps'].append('Download Pocket Stronghold 13 from %s to %s.' % (sg.PS13_REPOSITORY, checkout))
    made = bool(other) and all((sg.region_dir(other, r['id']) / '.git').exists() for r in other['regions'])
    ready = served and made
    if ready and port is not None and port != next(r['port'] for r in other['regions'] if r['kind'] == spec['kind']):
        raise Refused('%s is already set up; use set-port on %s to move it' % (plan['name'], other['_path']))
    if not ready:
        setup = sg.add_beside(group, game, port, False, platform)['plan']
        for key in ('steps', 'problems', 'warnings'):
            plan[key] += setup[key]
    else:
        plan['port'] = next(r['port'] for r in other['regions'] if r['kind'] == spec['kind'])
    fronts = sg.front_worlds(other, platform) if other else []
    down = [(r, h) for r, h in fronts if not h.frozen(reconcile=False) and not h.platform.listening(r['port'])]
    owed = not ready or not watched(sg, other, platform)  # a restart of the host service, whoever began the switch
    restart = 'Restart the host service, so that it watches %s. Running worlds keep running.' % plan['name']
    if ready and not sg.dormant(other) and not down:
        if owed:
            plan['steps'] = ['%s is on, but the host service does not watch it yet.' % plan['name'], restart]
            return answer(game, plan, apply, starting={}, refused={}, restart_host=apply)
        plan.update(already=True, steps=['%s is already on.' % plan['name']])
        return answer(game, plan, False)
    if other:
        problem = clash(sg, group, other)
        if problem:
            plan['problems'].append(problem)
        for region, host in fronts:
            if sg.dormant(other) and not host.frozen(reconcile=False) and host.platform.listening(region['port']) and host.world() is None:
                plan['problems'].append('another program uses port %d, which %s needs' % (region['port'], region['name']))
            elif (region, host) in down and (host.busy() if apply else host.lock.exists()):  # only a switch settles a stale lock
                plan['problems'].append('%s is busy (%s); switch it on once that finishes' % (region['name'], host.read_state().get('action') or 'an action'))
    names = ' and '.join(r['name'] for r, _h in fronts) or spec['name']
    plan['steps'].append('Start %s. A new build is compiled first, which can take several minutes.' % names)
    if owed:
        plan['steps'].append(restart)
    if GAMES[game].get('memory'):
        plan['warnings'].append(GAMES[game]['memory'])
    if not apply:
        return answer(game, plan, False)
    if plan['problems']:
        raise Refused(plan['problems'][0])
    if clone:
        clone.parent.mkdir(parents=True, exist_ok=True)
        code, out = platform.run([group['git'], 'clone', sg.PS13_REPOSITORY, str(clone)], cwd=str(clone.parent), timeout=3600)
        if code != 0:
            raise Refused('Pocket Stronghold 13 could not be downloaded: %s' % out.strip()[-300:])
    if not ready:
        sg.add_beside(group, game, port, True, platform)
        other, _served = game_group(sg, sg.load_group(group['_path']), game)
    sg.set_keep_down(other['_path'], False)
    other = sg.load_group(other['_path'])
    waited = False
    for region, host in sg.front_worlds(other, platform):
        # As start: only a world on the BYOND hub needs the pager signed in, and it signs in once for all.
        if not waited and host.config['start_requires_byond_pager'] and not host.platform.listening(region['port']):
            waited = True
            host.wait_for_byond()
    starting, refused = sg.start_front_worlds(other, platform)
    return answer(game, plan, True, starting=starting, refused=refused, restart_host=owed)


# -- off -----------------------------------------------------------------------------

def turn_off(sg, group, game, apply=False, platform=None):
    check_game(sg, group, game)
    if game == 'hotel':
        return hotel_off(sg, group, apply, platform)
    plan = new_plan(game)
    try:
        other, _served = game_group(sg, group, game)
    except (OSError, ValueError) as error:
        raise Refused('its group file cannot be read: %s' % str(error)[:300])
    if not other:
        plan.update(already=True, steps=['%s is not set up on this host.' % plan['name']])
        return answer(game, plan, False)
    worlds = read_worlds(sg, other, platform)
    up = [w for w in worlds if w['state'] in RUNNING]
    busy = [w for w in worlds if w['busy']]
    if sg.dormant(other) and not up and not busy:
        plan.update(already=True, steps=['%s is already off.' % plan['name']])
        return answer(game, plan, False)
    for world in busy:
        # A start under way would bring the world up after the switch.
        plan['problems'].append('%s is busy (%s); switch it off once that finishes' % (world['name'], world['action'] or 'an action'))
    plan['players'] = head_count(up) if up else 0
    known = sum(w['players'] or 0 for w in up)
    if up:
        plan['steps'].append('Stop %s. %s' % (' and '.join(w['name'] for w in up), GAMES[game]['stop']))
        if known:
            plan['warnings'].append('%s%d %s on it now.' % ('At least ' if plan['players'] is None else '', known, 'player is' if known == 1 else 'players are'))
        if any(w['state'] == 'awake' and w['players'] is None for w in up):
            plan['warnings'].append('Not every world answered, so somebody may be playing.')
    plan['steps'].append('Keep it off, whatever restarts, until it is switched on again. Its folder, settings and saves stay.')
    if not apply:
        return answer(game, plan, False)
    if plan['problems']:
        raise Refused(plan['problems'][0])
    sg.set_keep_down(other['_path'], True)
    stopping, refused = sg.stop_worlds(sg.load_group(other['_path']), platform)
    return answer(game, plan, True, stopping=stopping, refused=refused)


# -- Hotel Delphine --------------------------------------------------------------------

def write_hotel(sg, group, region):
    """Set or clear discord_activity.hotel in the main group's file, backed up first. The host service
    reads the file again and starts the page afresh by itself (ensure_discord_app)."""
    path = Path(group['_path'])
    raw = json.loads(path.read_text(encoding='utf-8-sig'))
    if region:
        raw['discord_activity']['hotel'] = region
    else:
        raw['discord_activity'].pop('hotel', None)
    sg.check_group(json.loads(json.dumps(raw)), path)
    shutil.copy2(path, sg.unused_backup_path(path))
    sg.write_json_atomic(path, raw)
    return sg.load_group(path)


def give_scope(sg, group, regions, platform):
    """Give the page's token its scope for the hotel in the region the group file names, or take it away in the others."""
    done, refused = {}, {}
    for region in regions:
        for total, part in zip((done, refused), sg.apply_config(group, region, platform)):
            total.update(part)
    return {'done': sorted(done), 'refused': refused}


def hotel_on(sg, group, apply, platform):
    plan, chosen = new_plan('hotel'), hotel_region(group)
    if chosen and chosen in hotel_doors(sg, group):
        plan.update(already=True, steps=['%s is already on, in %s.' % (plan['name'], hotel_region(group))])
        return answer('hotel', plan, False)
    home = next((r for r in group['regions'] if (r['id'] == chosen if chosen else r['kind'] == HOTEL_KIND and len(r['id']) <= 24)), None)
    if not group.get('discord_activity'):
        plan['problems'].append('it is played on the Civ13 page inside Discord, which this host has not set up (discord_activity)')
    elif not group.get('discord_play_agent'):
        plan['problems'].append('discord_play_agent is off in the group file, so the page has no way in')
    elif page_config(group).get('everyone'):
        plan['problems'].append('the Discord page is open to everyone, and the hotel\'s chat has no moderation yet; list who may come in instead')
    if not home:
        plan['problems'].append('it opens inside a tutorial region, and this host has none')
    else:
        plan['steps'].append('Open it in %s, for the people the Discord page already lets in.' % home['name'])
        plan['steps'].append('The host service starts the page again within a minute. No world restarts.')
    plan['warnings'].append('Its chat has no moderation yet: let in only people you know.')
    if not apply:
        return answer('hotel', plan, False)
    if plan['problems']:
        raise Refused(plan['problems'][0])
    return answer('hotel', plan, True, config_apply=give_scope(sg, group if chosen else write_hotel(sg, group, home['id']), [home['id']], platform))


def hotel_off(sg, group, apply, platform):
    plan, old = new_plan('hotel'), hotel_region(group)
    doors = sorted({*hotel_doors(sg, group), *([old] if old else [])})
    if not doors:
        plan.update(already=True, steps=['%s is already off.' % plan['name']])
        return answer('hotel', plan, False)
    plan['steps'] += ['Close it. ' + GAMES['hotel']['stop'], 'Keep it off until it is switched on again.']
    if not apply:
        return answer('hotel', plan, False)
    return answer('hotel', plan, True, config_apply=give_scope(sg, write_hotel(sg, group, None) if old else group, doors, platform))
