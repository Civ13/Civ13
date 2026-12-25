"""Wait until every region of a group (or one) reaches a state, for deploy.bat.

    py -3 wait_group.py --config group.json --until staged|stopped|compiled|awake|handed-over [--region ID ...] [--timeout SECONDS]

Polls `shard_group.py status` every 15 seconds and prints each change. Exits 0 when
every selected region is there, 1 when a region that is not there yet reports an error
or fails (for stopped: a region still running with no save under way, such as one whose
world refused or failed the save), and 2 on timeout. Only --apply-mainland requests a handover.
"""
import argparse
import importlib.util
import json
import os
import subprocess
import sys
import time
from pathlib import Path

SHARD = Path(__file__).resolve().parents[2] / 'shard-group' / 'shard_group.py'


def reached(entry, until):
    operation = entry.get('operation') or {}
    phase = operation.get('phase')
    if until == 'staged':  # the update is built beside the running world (or it already runs it)
        return (entry.get('stage') or {}).get('phase') in ('ready', 'current')
    if until == 'stopped':
        return not entry.get('listening') and entry.get('state') in ('stopped', 'cold') and not entry.get('busy')
    if until == 'compiled':
        return operation.get('action') == 'update' and phase in ('compiled', 'done') and not entry.get('busy')
    if until == 'handed-over':
        if entry.get('busy'):
            return False
        state = entry.get('state')
        if state in ('stopped', 'cold', 'asleep'):
            return True  # the host service installs the staged build when the region starts or wakes
        stage = entry.get('stage') or {}
        revision = stage.get('revision')
        # An older handover can still be the last action if the new request was refused.
        # The answering world also confirms updates that finished by another route.
        return (state == 'awake' and entry.get('listening') and stage.get('phase') in ('ready', 'current')
                and bool(revision) and (entry.get('world') or {}).get('revision') == revision)
    if until == 'mainland-active':
        stage = entry.get('stage') or {}
        world = entry.get('world') or {}
        return (reached(entry, 'handed-over') and entry.get('state') == 'awake'
                and not entry.get('busy') and world.get('ready') == 1
                and bool(stage.get('revision')) and stage['revision'] == world.get('revision'))
    return entry.get('state') == 'awake' and (entry.get('world') or {}).get('ready') == 1 and not entry.get('busy')




def failed(entry, until=None):
    """Why a region that has not reached `until` never will, or None while it still might."""
    if until == 'staged':  # only the stage counts; the world's own last action does not matter here
        stage = entry.get('stage')
        if not stage:
            return 'no build is being staged (see the answer above)'
        if stage.get('phase') == 'failed':
            return stage.get('error') or 'the staged build failed'
        return None
    operation = entry.get('operation') or {}
    if operation.get('error') or operation.get('phase') == 'failed':
        return operation.get('error') or '%s failed' % (operation.get('action') or 'the last action')
    # A stop that was refused (the world was busy or not ready) leaves the region running
    # with no action under way; waiting would only run into the timeout.
    if until == 'stopped' and entry.get('listening') and not entry.get('busy'):
        return 'it is still running and not saving (its stop was refused; see the answer above)'
    if until == 'mainland-active' and entry.get('state') in ('stopped', 'cold', 'asleep') and not entry.get('busy'):
        return 'the mainland must be awake before other regions can update'
    if until in ('handed-over', 'mainland-active') and entry.get('state') == 'awake' and not entry.get('busy'):
        stage = entry.get('stage') or {}
        handover = operation.get('action') in ('handover', 'auto-handover')
        if stage.get('phase') == 'current' or (handover and operation.get('phase') == 'done'):
            running = (entry.get('world') or {}).get('revision')
            if running and stage.get('revision') and running != stage['revision']:
                return 'its running build does not match the staged build'
        elif not handover:
            return 'its handover was refused (see the answer above); it keeps running on the old build'
    return None


def run_shard(config, action, region=None, extra=()):
    command = [sys.executable, '-I', '-B', str(SHARD), '--config', config, action]
    if region:
        command.extend(('--region', region))
    command.extend(extra)
    no_window = 0x08000000 if os.name == 'nt' else 0  # CREATE_NO_WINDOW
    out = subprocess.run(command, capture_output=True, text=True, timeout=120, creationflags=no_window).stdout
    return json.loads(out)


def status(config):
    """Every region's status, by region id."""
    return run_shard(config, 'status')['regions']


def apply_mainland(config, region, timeout, skip_warning=False):
    """Finish the launcher-selected mainland first without inheriting an automatic empty-world guard.
    skip_warning asks for the handover without the players' countdown (deploy.bat skip-warning)."""
    group = read_deploy_config(config)
    if deploy_plan(group, [region])[0] != region:
        raise ValueError('this action requires the persistent group mainland')
    # The persistent station is alone in its group, so nothing waits for its build.
    station = any(r['id'] == region and r['kind'] == 'STATION' for r in group['regions'])
    deadline = time.monotonic() + timeout
    target = requested = competing_auto = None
    last = None
    refused = None
    previous_action = None
    status_errors = 0
    while time.monotonic() < deadline:
        try:
            entry = run_shard(config, 'status', region)['regions'][region]
            status_errors = 0
        except (OSError, ValueError, KeyError, subprocess.SubprocessError) as error:
            status_errors += 1
            if status_errors >= 3:
                return 1, 'status unavailable: %s' % error
            time.sleep(min(2, max(0, deadline - time.monotonic())))
            continue
        stage = entry.get('stage') or {}
        world = entry.get('world') or {}
        operation = entry.get('operation') or {}
        action, active = operation.get('action'), operation.get('operation')
        if target is None:
            target = stage.get('revision')
            if not target or stage.get('phase') not in ('ready', 'current'):
                return 1, 'no completed staged build to apply'
        if (not entry.get('busy') and entry.get('state') == 'awake' and not world.get('busy')
                and world.get('ready') and world.get('revision') == target):
            return 0, 'running the staged build'
        if stage.get('revision') != target:
            return 1, 'the staged mainland build changed; run the update again'
        if requested and active != requested:
            return 1, 'the requested handover was superseded; check the mainland status'
        if requested and operation.get('phase') in ('failed', 'killed'):
            return 1, operation.get('error') or 'the requested handover failed'
        if requested and active == requested and not entry.get('busy') and operation.get('phase') not in ('done', 'failed', 'killed'):
            return 1, operation.get('error') or 'the requested handover worker stopped before finishing'
        if refused and action == 'auto-handover' and active != previous_action:
            # The automatic job can finish deferring before the next status poll.
            competing_auto = active
            if operation.get('retryable'):
                refused = None
        if competing_auto and active == competing_auto and operation.get('phase') in ('failed', 'killed'):
            if operation.get('phase') == 'killed' or not operation.get('retryable'):
                return 1, operation.get('error') or 'the concurrent automatic handover failed'
        if requested:
            phase = 'waiting for manual handover (%s)' % operation.get('phase')
        elif entry.get('busy') and action == 'auto-handover':
            competing_auto = active
            refused = None
            phase = 'waiting for the automatic handover to finish or defer'
        elif entry.get('busy'):
            return 1, 'another mainland action is still running: %s' % action
        elif station and entry.get('state') == 'stopped':
            return 0, 'stopped; its next start installs the staged build'
        elif entry.get('state') != 'awake':
            return 1, 'the mainland must be awake before other regions can update'
        elif world.get('busy'):
            refused = None
            phase = 'waiting for the mainland save or other world operation to finish'
        elif refused is not None:
            return 1, refused
        else:
            previous_action = active
            reply = (run_shard(config, 'handover', region, extra=('--skip-warning',)) if skip_warning
                     else run_shard(config, 'handover', region))
            requested = (reply.get('accepted') or {}).get(region, {}).get('operation')
            if not requested:
                reason = reply.get('refused')
                refused = (reason.get(region) if isinstance(reason, dict) else reason) or 'manual handover was not accepted'
                # Re-read once: the watchdog or a world save may have acquired its
                # lock between status and request. Only a proven wait can clear this refusal.
                continue
            phase = 'manual handover accepted'
        if phase != last:
            print('%s: %s' % (region, phase), flush=True)
            last = phase
        time.sleep(min(2, max(0, deadline - time.monotonic())))
    return 2, 'timed out waiting for the staged mainland build to come online'


def deploy_plan(group, chosen=None):
    """The selected persistent mainland goes first, without adding unticked regions."""
    regions = {region['id']: region for region in group['regions']}
    missing = sorted(set(chosen or ()) - regions.keys())
    if missing:
        raise ValueError('no region %s in the group' % ', '.join(missing))
    if not group['persistent']:
        return '', chosen or ()  # no Gaia ceiling; preserve the legacy whole-group action
    selected = list(dict.fromkeys(chosen or (name for name, region in regions.items() if region['kind'] != 'GATEWAY')))
    mainland = group['mainland'] if group['mainland'] in selected else ''
    return mainland, [name for name in selected if name != mainland]


def read_deploy_config(config):
    spec = importlib.util.spec_from_file_location('shard_group', SHARD)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module.load_group(config, persist_ports=False)


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument('--config', required=True)
    action = parser.add_mutually_exclusive_group(required=True)
    action.add_argument('--until', choices=('staged', 'stopped', 'compiled', 'awake', 'handed-over', 'mainland-active'))
    action.add_argument('--apply-mainland', action='store_true', help='request and verify an explicit mainland handover')
    action.add_argument('--deploy-plan', action='store_true', help='print the mainland and peer selection for deploy.bat')
    parser.add_argument('--region', action='append', help='only this region; repeat for several (default: every region)')
    parser.add_argument('--timeout', type=int, default=5400)
    parser.add_argument('--skip-warning', action='store_true',
                        help="--apply-mainland: hand over without the players' countdown, even with players online")
    args = parser.parse_args(argv)
    if args.skip_warning and not args.apply_mainland:
        parser.error('--skip-warning only goes with --apply-mainland')
    if args.apply_mainland:
        if not args.region or len(args.region) != 1:
            parser.error('--apply-mainland requires exactly one --region')
        region, = args.region
        try:
            code, message = apply_mainland(args.config, region, args.timeout, args.skip_warning)
        except (OSError, ValueError, KeyError, RuntimeError, subprocess.SubprocessError) as error:
            code, message = 1, str(error)
        print('%s: %s' % (region, message), flush=True)
        return code
    if args.deploy_plan:
        try:
            mainland, peers = deploy_plan(read_deploy_config(args.config), args.region)
        except (OSError, ValueError, RuntimeError) as error:
            print('Could not plan the deploy: %s' % error, file=sys.stderr)
            return 1
        print('MAINLAND:' + (mainland or '-'))
        print('PEERS:' + (' '.join(peers) or '-'))
        return 0
    deadline = time.monotonic() + args.timeout
    last = None
    while True:
        try:
            regions = status(args.config)
        except (OSError, ValueError, KeyError, subprocess.SubprocessError) as error:
            regions, line = None, 'status unavailable: %s' % error
        else:
            if args.region:
                missing = sorted(set(args.region) - set(regions))
                if missing:
                    print('No region %s in the group.' % ', '.join(missing), flush=True)
                    return 1
                regions = {name: regions[name] for name in args.region}
            line = ', '.join('%s %s/%s' % (name, entry.get('state'), (entry.get('operation') or {}).get('phase'))
                             for name, entry in sorted(regions.items()))
        if line != last:
            print(time.strftime('%H:%M:%S'), line, flush=True)
            last = line
        if regions:
            # A region already there counts even after a failed action: a stop whose
            # world was force-stopped mid-save fails its backup but is down, and the
            # start step checks (and restores) the save before anything runs.
            waiting = {name: entry for name, entry in regions.items() if not reached(entry, args.until)}
            if not waiting:
                return 0
            broken = {name: failed(entry, args.until) for name, entry in waiting.items()}
            broken = {name: reason for name, reason in broken.items() if reason}
            if broken:
                for name, reason in sorted(broken.items()):
                    print('%s failed: %s' % (name, reason), flush=True)
                return 1
        if time.monotonic() > deadline:
            print('Timed out waiting for %s.' % args.until, flush=True)
            return 2
        time.sleep(5 if args.until in ('handed-over', 'mainland-active') else 15)


if __name__ == '__main__':
    sys.exit(main())
