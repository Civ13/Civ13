"""One-off migration of a stopped region's save to the unformed underground level.

Gaia, Desert, Jungle, Barren and the Moon used to ship a filled cave level at z 1
(docs/underground-level.md). `shard_group.py migrate-underground --region ID` turns a
stopped region's save over to the new level:

1. refuse unless the region is stopped (or cold), idle, built and has a completed save;
2. back the save up to <state_dir>/underground-migration/<stamp> (never pruned);
3. copy the build, helpers, config and save into <group root>/.migration/<ID> and boot
   it with -params migrate_underground=1: the world lifts people, loose objects and
   crates to the surface, turns the old level into unformed rock, saves and ends
   (code/modules/multiz/underground_migration.dm);
4. boot the same copy with -params validate_save=1 (the outside save validator);
5. only when both report ok, swap the migrated save (with its validated.json) into the
   region. The old save stays in the backup.

A region saved and stopped through the launcher keeps the stop's restart intent
(map_saves/restart_intent.json) for its next boot. When that intent names the
completed save, the region counts as saved: the migration works on that save, and the
swap retires the intent with it (its hashes name the old files), so the next start
loads the migrated save as after any cold stop. An intent for another generation
means a save or handover is still pending, and the migration refuses.

Run it after Update has built the region on the latest master, and start the region
afterwards as usual.

`shard_group.py migrate-storeys --region ID` runs the same steps for the storey
migration (code/modules/multiz/storey_upper_migration.dm): the world moves what
stands on the upper building levels down onto storeys of the surface. Add --dry to
migrate a copy in memory and report without saving or touching the region.

`shard_group.py drop-upper-levels --region ID` removes the upper building levels
once storeys replace them (code/modules/multiz/storey_level_drop.dm): the world runs
the storey migration, moves the cave levels above the upper levels down, lowers
world.maxz and saves. --dry does it all in memory and reports.

Once a land's caves and sea are on storeys, three more do the same steps
(docs/rock-storeys.md), in this order and each with --dry:

- `migrate-caves --region ID` moves everything on the cave levels onto rock storeys
  of the surface (code/modules/multiz/storey_cave_migration.dm);
- `migrate-sea --region ID` (Gaia) moves the sea layer onto the water storeys and
  closes it (code/modules/multiz/storey_sea_migration.dm);
- `drop-underground-levels --region ID` removes the cave levels added over the map,
  retires the compiled cave and stops new cave levels; it refuses while either
  migration has left anything down there (code/modules/multiz/storey_underground_drop.dm).
"""
import json
import os
import secrets
import shutil
import subprocess
import time
from pathlib import Path

from gaia_host import Refused, copy_save, release_lock, write_lock

MIGRATION_DIR = '.migration'
MIGRATION_TIMEOUT_SECONDS = 3 * 3600  # Gaia: load, migrate and save, on a slow disk

# What each kind of migration passes the world, the report it writes and where the
# region's save is kept while the migrated one is swapped in.
KINDS = {
    'underground': {'param': 'migrate_underground=1', 'report': 'underground_migration.json',
                    'backup': 'underground-migration', 'name': 'underground'},
    'storeys': {'param': 'migrate_storeys=1', 'report': 'storey_migration.json',
                'backup': 'storey-migration', 'name': 'storeys'},
    'drop_levels': {'param': 'drop_upper_levels=1', 'report': 'storey_level_drop.json',
                    'backup': 'level-drop', 'name': 'drop-levels'},
    'caves': {'param': 'migrate_caves=1', 'report': 'cave_migration.json',
              'backup': 'cave-migration', 'name': 'caves'},
    'sea': {'param': 'migrate_sea=1', 'report': 'sea_migration.json',
            'backup': 'sea-migration', 'name': 'sea'},
    'drop_underground': {'param': 'drop_underground_levels=1', 'report': 'underground_level_drop.json',
                         'backup': 'level-drop', 'name': 'drop-underground'},
}
# The kinds that can migrate a copy in memory and only report.
DRY_KINDS = ('storeys', 'drop_levels', 'caves', 'sea', 'drop_underground')


def migration_argv(this, group, dmb, params):
    argv = this.validator_argv(group, dmb)
    argv[argv.index('validate_save=1')] = params
    argv[argv.index('validator.log')] = params.split('=')[0] + '.log'
    return argv


def run_world(argv, folder, timeout):
    """Run DreamDaemon in folder until the world ends. Returns its exit code."""
    with open(folder / (Path(argv[-1]).stem + '.out'), 'ab') as out:
        process = subprocess.Popen(argv, cwd=str(folder), stdout=out, stderr=subprocess.STDOUT)
        try:
            return process.wait(timeout=timeout)
        except subprocess.TimeoutExpired:
            process.kill()
            process.wait()
            raise Refused('the world in %s did not finish within %d s' % (folder, timeout))


def check_stopped(host):
    status = host.status()
    if status.get('state') not in ('stopped', 'cold') or status.get('listening'):
        raise Refused('Save and stop the region first (it is %s)' % status.get('state'))
    if status.get('busy') or host.stage_lock.exists():
        raise Refused('the region is busy; wait for its operation to finish')
    if host.platform.listening(host.standby_port()):
        raise Refused('the handover standby is still running')


def stopped_generation(this, saves):
    """The completed generation of a stopped region's save, or None.

    Like save_generation, but a restart intent left by the launcher's save-and-stop
    is accepted when it names that same completed generation.
    """
    generation = this.save_generation(saves)
    if generation:
        return generation
    intent_path = Path(saves) / 'restart_intent.json'
    marker = Path(saves) / 'save_complete.txt'
    if not intent_path.is_file() or not marker.is_file():
        return None
    try:
        intent = json.loads(intent_path.read_text(encoding='utf-8-sig'))
        generation = marker.read_text(encoding='utf-8-sig').strip()
    except (OSError, ValueError):
        return None
    if not generation or not isinstance(intent, dict) or intent.get('generation') != generation:
        return None
    return generation


def prepare(this, group, region_id, folder):
    """Copy region_id's save, build and config into folder. Returns (generation, dmb)."""
    path = this.region_dir(group, region_id)
    saves = path / 'map_saves'
    generation = stopped_generation(this, saves)
    if not generation:
        raise Refused('the region has no completed save to migrate')
    region = next(r for r in group['regions'] if r['id'] == region_id)
    config = this.region_config(group, region)
    live = this.read_record(Path(config['state_dir']) / 'build.json').get('file')
    live = live if live in this.DMB_SLOTS else this.DMB_SLOTS[0]
    if not (path / live).exists():
        raise Refused('the region has no build; run Update first')
    if folder.exists():
        shutil.rmtree(folder)
    (folder / 'map_saves').mkdir(parents=True)
    for item in saves.iterdir():
        if item.is_file() and item.name not in this.VALIDATOR_SKIPPED_SAVES:
            shutil.copy2(item, folder / 'map_saves' / item.name)
    for name in this.VALIDATOR_BUILD_FILES + this.VALIDATOR_HELPERS + (live[:-4] + '.rsc',):
        if (path / name).exists():
            shutil.copy2(path / name, folder / name)
    if (path / 'config').is_dir():
        shutil.copytree(path / 'config', folder / 'config', ignore=shutil.ignore_patterns('*token*'))
    return generation, live


def transfer_state(saves):
    """The transfer capture a save's round state carries, or None."""
    try:
        state = json.loads((Path(saves) / 'round.json').read_text(encoding='utf-8'))
    except (OSError, ValueError):
        return None
    return state.get('transfer') if isinstance(state, dict) else None


def swap_in(saves, migrated, generation, kind='underground'):
    """Replace saves with migrated, keeping the old files beside it until the swap is done."""
    old = saves.with_name('map_saves.pre-' + KINDS[kind]['name'])
    if old.exists():
        shutil.rmtree(old)
    staged = saves.with_name('map_saves.' + KINDS[kind]['name'])
    if staged.exists():
        shutil.rmtree(staged)
    shutil.copytree(migrated, staged)
    os.replace(saves, old)
    os.replace(staged, saves)
    shutil.rmtree(old)


def migrate(this, group, host, region_id, run=run_world, now=time.time, kind='underground', dry=False):
    """The whole migration for one stopped region. Returns its report.

    dry (every kind but underground): migrate a copy in memory and report; nothing is saved or swapped.

    The region's action lock is held throughout, so the launcher (or a watchdog or
    traveller start) cannot start the region in the middle: Gaia, 2026-12-09, was
    started while its level removal ran and the swap was refused.
    """
    spec = KINDS[kind]
    if dry and kind not in DRY_KINDS:
        raise Refused('the underground migration has no dry run')
    check_stopped(host)
    operation = secrets.token_hex(16)
    host.state_dir.mkdir(parents=True, exist_ok=True)
    try:
        write_lock(host.lock, operation, host.state_dir)
    except FileExistsError:
        raise Refused('the region is busy; wait for its operation to finish')
    try:
        status = host.status()
        if status.get('state') not in ('stopped', 'cold') or status.get('listening'):
            raise Refused('Save and stop the region first (it is %s)' % status.get('state'))
        return migrate_held(this, group, host, region_id, run, now, kind, dry)
    finally:
        release_lock(host.lock, operation)


def migrate_held(this, group, host, region_id, run, now, kind, dry):
    """migrate() with the region's action lock held."""
    spec = KINDS[kind]
    folder = Path(group['root']) / MIGRATION_DIR / region_id
    generation, dmb = prepare(this, group, region_id, folder)
    report = {'region': region_id, 'from_generation': generation, 'kind': kind}
    if dry:
        run(migration_argv(this, group, dmb, spec['param'].replace('=1', '=dry')), folder, MIGRATION_TIMEOUT_SECONDS)
        migrated = this.read_record(folder / spec['report'])
        report['migration'] = migrated
        shutil.rmtree(folder, ignore_errors=True)
        if not migrated.get('ok'):
            raise Refused('dry run failed: %s' % (migrated.get('error') or 'no report'))
        report['ok'] = True
        report['dry'] = True
        return report
    stamp = time.strftime('%Y%m%d-%H%M%S', time.gmtime(now()))
    backup = host.state_dir / spec['backup'] / stamp
    copy_save(this.region_dir(group, region_id) / 'map_saves', backup)
    report['backup'] = str(backup)

    run(migration_argv(this, group, dmb, spec['param']), folder, MIGRATION_TIMEOUT_SECONDS)
    migrated = this.read_record(folder / spec['report'])
    report['migration'] = migrated
    if not migrated.get('ok'):
        raise Refused('migration failed, region left as it was: %s' % (migrated.get('error') or 'no report'))

    (folder / 'map_saves' / 'validated.json').unlink(missing_ok=True)
    run(this.validator_argv(group, dmb), folder, this.VALIDATOR_TIMEOUT_SECONDS)
    result = this.read_record(folder / 'validation_result.json')
    report['validation'] = {key: result.get(key) for key in ('ok', 'full', 'error') if key in result}
    record = this.read_record(folder / 'map_saves' / 'validated.json')
    new_generation = this.save_generation(folder / 'map_saves')
    if not result.get('ok') or not result.get('full') or not record \
            or not this.record_matches_saves(record, folder / 'map_saves', new_generation):
        raise Refused('the migrated save did not validate, region left as it was: %s'
                      % (result.get('error') or 'no full record'))

    saves = this.region_dir(group, region_id) / 'map_saves'
    if stopped_generation(this, saves) != generation:
        raise Refused('the region saved again during the migration; run it again')
    # The migration world runs without the transfer agent. A migrated save that
    # dropped or changed the transfer state would load as a rollback and put
    # the region's travel on hold.
    if transfer_state(folder / 'map_saves') != transfer_state(saves):
        raise Refused('the migrated save lost the transfer ledger, region left as it was')
    swap_in(saves, folder / 'map_saves', generation, kind)
    report['generation'] = new_generation
    report['ok'] = True
    shutil.rmtree(folder, ignore_errors=True)
    return report
