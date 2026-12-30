"""Build, start, save-and-stop, restart, update, freeze and thaw a group of region worlds.

A region group (sharded servers) is several Civ13 worlds on one host. Each
region is its own git worktree of the repository with its own selected map,
build, config and map_saves, so regions never share a save or a lock:

    python shard_group.py --config group.json setup     # worktrees and region config
    python shard_group.py --config group.json update    # check out and compile every region
    python shard_group.py --config group.json update-offline [--region ID]  # update every region not running
    python shard_group.py --config group.json start|stop|restart [--region ID]
    python shard_group.py --config group.json status
    python shard_group.py --config group.json freeze|thaw [--region ID]
    python shard_group.py --config group.json adopt --region ID --from PATH
    python shard_group.py --config group.json check-update [--region ID]
    python shard_group.py --config group.json help-status|help-start|help-stop|help-restart
    python shard_group.py --config group.json translator-status|translator-start|translator-stop  # Edge chat translator
    python shard_group.py --config group.json transfer-agents-status               # every region's transfer agent
    python shard_group.py --config group.json transfer-agent-start|stop|restart --region ID
    python shard_group.py --config group.json discord-app-status|discord-app-start|discord-app-stop  # Civ13 inside Discord
    python shard_group.py --config group.json config-apply [--region ID]  # overlays + config.local.txt, no compile
    python shard_group.py --config group.json config-migrate  # whole overlay config.txt -> config.local.txt
    python shard_group.py --config group.json expedition-land --region ID --template T.json [--key X,Y]
    python shard_group.py --config group.json expedition-archive --region ID
    python shard_group.py --config group.json expedition-status
    python shard_group.py --config group.json mine-status                   # every mine and where its world is
    python shard_group.py --config group.json mine-issue --origin ID --origin-map MAP_ID --flavor pit|deep|drift --at X,Y,DEPTH [--top-depth N] [--parent mine-N]
    python shard_group.py --config group.json mine-give --region ID --mine mine-N  # a stopped free slot forms the mine afresh
    python shard_group.py --config group.json mine-release --region ID             # a stopped slot's mine collapses (save deleted)
    python shard_group.py --config group.json activity                      # player activity report (launcher)
    python shard_group.py --config group.json records [--ckey K | --search T | --export F]  # shared player records
    python shard_group.py --config group.json ports                         # every port, who holds it, clashes
    python shard_group.py --config group.json set-gate --region ID [--apply]  # make ID the front door (group_ports.py)
    python shard_group.py --config group.json set-port --region ID --port N [--apply]
    python shard_group.py --config group.json add-gateway [--region ID] [--apply]  # an always-up world for the front door
    python shard_group.py --config group.json add-station [--port N] [--apply]  # the persistent station, a server of its own
    python shard_group.py --config group.json add-outbreak [--port N] [--apply]  # the Outbreak county, a server of its own
    python shard_group.py --config group.json games  # every game this host can run beside the main world, and what each is doing
    python shard_group.py --config group.json game-on --game ID [--port N] [--apply]  # set a game up if need be, and run it
    python shard_group.py --config group.json game-off --game ID [--apply]  # stop a game and keep it down; its files stay

Sleeping (freeze after idle, wake on a connection or a launcher request, cold
start after a power-down) is done by the host service:
`gaia_host.py [--config gaia.json] --group group.json serve`, which also keeps
the group's transfer agents and coordinator running, and (when the group
config has "player_help") one shared "Ask for help" bridge, and (with
"chat_translator") the Edge chat translator, whose address every region's config gets, and (with
"discord_activity") the page behind Civ13 inside Discord.

Each region is driven by the same host logic as scripts/gaia-host/gaia_host.py
(one detached worker per action, progress in operation.json, save-and-stop
through the world's lifecycle topic, a verified backup of every save), except
that DreamDaemon is started directly instead of through a scheduled task.
Actions never take paths or commands from the caller; everything comes from
the group config. setup never touches the source checkout's own files.
"""
from __future__ import annotations

import argparse
import concurrent.futures
import contextlib
import filecmp
import hashlib
import io
import json
import os
from pathlib import Path
import platform as platform_mod
import re
import secrets
import shutil
import socket
import sqlite3
import struct
import subprocess
import sys
import threading
import time
import tempfile
import traceback
import urllib.error
import urllib.request

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent / 'gaia-host'))
import gaia_host  # noqa: E402
from byond_topic import frame_query  # noqa: E402
from gaia_host import Host, Platform, Refused  # noqa: E402
import process_safety  # noqa: E402
from process_safety import Unverified  # noqa: E402
import source_modules  # noqa: E402
sys.path.insert(0, str(HERE))
import expedition_slots  # noqa: E402
import ps13_slots  # noqa: E402
import region_maps  # noqa: E402
import fresh_world  # noqa: E402
import group_fresh_world  # noqa: E402
import agent_runs  # noqa: E402
import group_ports  # noqa: E402
import host_games  # noqa: E402
import underground_migration  # noqa: E402
import daily_maintenance  # noqa: E402
import verified_admission  # noqa: E402
import shared_replication  # noqa: E402
import remote_mesh  # noqa: E402
import mtgpocket_service  # noqa: E402
from shard_map_selection import select_map_block  # noqa: E402

GROUP_ACTIONS = ('setup', 'status', 'start', 'stop', 'restart', 'update', 'freeze', 'thaw', 'adopt', 'check-update',
                 'kill', 'force-restart', 'stage', 'enrol', 'help-status', 'help-start', 'help-stop', 'help-restart', 'unlock', 'force-unlock',
                 'config-apply', 'config-migrate', 'handover', 'epoch', 'fresh-world', 'group-fresh-world', 'update-offline',
                 'update-unsaved', 'expedition-land', 'expedition-archive', 'expedition-status', 'expedition-open', 'expedition-grow', 'add-gateway',
                 'mine-status', 'mine-issue', 'mine-give', 'mine-release',
                 'players', 'send-players', 'publish-verified-access', 'consume-verified-access',
                 'activity', 'agents', 'ports', 'set-gate', 'set-port',
                 'translator-status', 'translator-start', 'translator-stop', 'transfer-agents-status', 'transfer-agent-start', 'transfer-agent-stop', 'transfer-agent-restart',
                 'discord-app-status', 'discord-app-start', 'discord-app-stop', 'maintenance', 'maintenance-status', 'match-mainland',
                 'migrate-storeys', 'drop-upper-levels', 'cut-retired-level', 'records', 'accounts', 'add-regions', 'add-station', 'add-outbreak', 'games', 'game-on', 'game-off', 'clear-travel-hold', 'diagnose', 'heal',
                 'switch-game', 'build-record', 'shared-status', 'shared-export', 'shared-apply',
                 'tokens-export', 'tokens-apply')
# send-players landings (region_admin_send.dm): the nearest dry shore facing the source,
# exact coordinates, or the destination's normal arrival point.
SEND_LANDINGS = ('shore', 'coords', 'arrival')
CKEY_LIST = re.compile(r'^[A-Za-z0-9_ .@-]{1,32}(,[A-Za-z0-9_ .@-]{1,32}){0,19}$')
COORDS = re.compile(r'^\d{1,5},\d{1,5},\d{1,5}$')
# Kinds nobody can start in: worlds that reset, transit/orbit, battles, events,
# expedition slots, practice rooms and the gateway (the mainland's own rules).
START_REGION_REFUSED_KINDS = ('RAID', 'ORBIT', 'BATTLE', 'EVENT', 'EXPEDITION', 'TUTORIAL', 'GATEWAY')
HELP_STOP_SECONDS = 60  # help-stop waits this long for answers to drain
HELP_STARTING_SECONDS = 300  # compatibility with a standalone bridge still starting
HELP_SHARED_START_SECONDS = 10  # group bridge claims its host lock before loading corpora
HELP_HEARTBEAT_FRESH_SECONDS = 10  # match player_help.dm heartbeat_fresh()
# Chat translator (tools/edge-translator): the host service runs one for the whole group.
TRANSLATOR_PORT = 55581
TRANSLATOR_SOURCE = 'tools/edge-translator'
TRANSLATOR_FILES = ('edge_translator.js', 'detect.js', 'package.json', 'package-lock.json')
TRANSLATOR_INSTALL_SECONDS = 600  # npm ci of the pinned playwright-core
DISCORD_APP_SOURCE = 'tools/discord_activity'  # Civ13 inside Discord: one page service for the whole group
TRANSLATOR_STARTING_SECONDS = 120  # Edge may take this long to open before /health answers
# code/modules/persistence/functions.dm epoch_names, in order: a map's ordinal_age indexes it from 0.
EPOCH_NAMES = ('5000 B.C.', '313 B.C.', '1013', '1713', '1873', '1903', '1943', '1969', '2013', '2026')
STAGED_OUTPUTS = ('region.dmb', 'region.rsc')  # what a staged compile hands to the running worktree
# A handover boots the staged build beside the running world, so the region keeps two build
# slots and build.json names the live one ('file'); the other is free for the next standby.
DMB_SLOTS = ('region.dmb', 'region.b.dmb')
STANDBY_PORT_OFFSET = 10  # the standby's loopback control port unless the region sets standby_port
STANDBY_LOG = 'logs/world.standby.log'
SWITCH_SECONDS = 120  # how long the old world may take to close its port after it is released
OPEN_SECONDS = 180  # how long the loaded standby is asked to take the region port
# A world answers a request only at its next yield, and a large land can run longer than the
# 15 s reply time first: Earth Europe's standby_load and the Oceania and Antarctica
# handover_release timed out that way (2026-11-18). How long such a request is checked and resent.
ASK_SECONDS = 180
# A handover that fails after the old world let go used to leave the loaded standby running on
# its standby port. The region was then down with a second world still holding its save, the
# host service's restart met that world, and every later handover was refused because the
# standby port was in use. The old world saved before it let go, so the standby is ended and
# the host service starts the region from that save.
STANDBY_ENDED = 'the loaded standby was ended, and the host service starts the region again from the save'
STAGE_LOCK_HOURS = 3  # a stage lock older than this belongs to a worker that died
DEFAULT_UPDATE_CHECK_MINUTES = 5  # how often an empty or sleeping region fetches to look for an update
DEFAULT_OCCUPIED_UPDATE_MINUTES = 120  # least time between a region's updates while people play on it
DEFAULT_UPDATE_QUIET_MINUTES = 10  # how long a saving group's revision must rest before a background build
DEFAULT_MIN_FREE_DISK_MB = 2048  # stage and handover refuse below this much free disk (min_free_disk_mb)
# Runtime state a stopped standalone server keeps outside map_saves (bans, admins,
# player notes, faction symbols, ...). adopt copies whichever of these exist.
ADOPT_PATHS = ('SQL', 'data/player_saves', 'data/player_notes.sav', 'data/memo.sav', 'data/memo2.sav',
               'data/faction_symbols', 'data/nomad_reputation.json', 'data/nomad_raids.json', 'data/round_counter.txt',
               'data/paintings', 'data/ToR_ban.bdb', 'data/extraction_accounts', 'data/extraction_world',
               'data/extraction_surface', 'data/extraction_loot', 'data/vehicle_key_service', 'data/safehouse_spool')
# Live process state inside ADOPT_PATHS that adopt must not copy: the Player Help
# bridge's spool belongs to the worker serving the source folder. A copied
# worker.lock and health.json make the region's own bridge refuse to start (or
# its game read a frozen heartbeat and report help unavailable).
ADOPT_SKIP = {'SQL': ('player-help',)}
# Files setup writes for each region; an overlay must not replace them.
LOCAL_CONFIG = 'config/config.local.txt'  # an overlay's own lines for config/config.txt (merge_config)
KEPT_COPY = re.compile(r'\.(previous|migrated)$|\.bak(-|$)')  # earlier versions an overlay keeps, never copied
CONFIG_NAME = re.compile(r'^[A-Za-z][A-Za-z0-9_]*$')
GENERATED = ('config/shard_region.json', 'config/lifecycle-token.txt', 'config/lifecycle-revision.txt',
             'config/transfer-token.txt', 'config/transfer_agent.json', 'config/relay-token.txt',
             'config/tdm-token.txt', 'config/event-token.txt', 'config/fortress-link-token.txt', 'config/shard_build.json', 'config/server-build.json',
             expedition_slots.WORLD_FILE, expedition_slots.MINE_WORLD_FILE)
# BARRACKS is the always-on TDM world players wait and practise in; BATTLE runs the
# TDM rounds, rotates its map after each vote and sends everyone back to the
# barracks before it reboots (code/modules/tdm_barracks).
# EVENT is an admin-run event world: admins send players there and back while
# their characters wait, saved, in their own land (docs/event-regions.md). It
# never saves and nobody lives there. TUTORIAL only runs the practice rooms, never
# saves, and sends players back when they leave (code/modules/1713/tutorial_region.dm).
# EXPEDITION is a slot that holds one generated land at a time, reached only by
# ship (expedition_slots.py, docs/expedition-slots.md).
# GATEWAY is the always-up world on the front door's port: it hosts no play, never
# saves or sleeps, restarts on its own port to update (never a standby handover) and
# sends every player on to their land through the relay (code/modules/persistence/region_gateway.dm).
# STATION is the persistent station, a group of its own with one region (docs/persistent-station.md).
# OUTBREAK is the county of the dead, likewise on its own (docs/outbreak.md). Its world is far too
# large for a world save: it writes its own records as it goes, so its group is not "persistent",
# and the host asks it to finish them before it ends it (gaia_host.finish_own_records).
KINDS = ('SURFACE', 'OCEANIC', 'UNDERGROUND', 'RAILYARD', 'RAID', 'ORBIT', 'OTHER', 'BARRACKS', 'BATTLE', 'EVENT', 'TUTORIAL',
         'EXPEDITION', 'GATEWAY', 'STATION', 'OUTBREAK', 'ROUNDS', 'HOTEL')
# Pocket Stronghold 13 (Valgorithms/Pocket-Stronghold-13) runs as its own game: a group with
# "game": "ps13". PS13_LOBBY is its always-up setup world (the group's mainland, and its
# version authority); each PS13_FORT holds one party's fortress, generated from the site
# settings the host writes into the slot's cfg/fortress.json (embark_site.dm in PS13). PS13_ROUND
# is the game without Fortress Mode, alone in its group: everybody in one world, round after round.
PS13_KINDS = ('PS13_LOBBY', 'PS13_FORT', 'PS13_ROUND')
MTGPOCKET_KINDS = ('MTGPOCKET',)
KEPLER_KINDS = ('KEPLER_STATION',)
# What differs between the games a group can host: the .dme the world compiles from, the
# folder its config.txt lives in, whether regions pick a map into a selected-map block
# (PS13 generates its levels, so its regions name no map), which kinds it may use, and the
# game's own build targets run in the worktree before DreamMaker (prebuild_tree): PS13's tgui
# bundles and storey maps are build outputs that git does not hold, and the world reads both
# from its folder at run time (tgui windows, and the default df_storeys map).
GAME_PROFILES = {
    'civ13': {'dme': 'civ13.dme', 'config_dir': 'config', 'maps': True, 'kinds': KINDS, 'prebuild': ()},
    'ps13': {'dme': 'tgstation.dme', 'config_dir': 'cfg', 'maps': False, 'kinds': PS13_KINDS,
             'prebuild': ('tgui', 'storeys'),
             # Gitignored files the prebuild writes that the world reads at run time. A build made
             # in the staging or shared tree hands them over with the .dmb (copy_prebuilt).
             'prebuilt': ('tgui/public/*.bundle.*', '_maps/**/*.storeys.dmm')},
    'mtgpocket': {'dme': None, 'config_dir': 'config', 'maps': False, 'kinds': MTGPOCKET_KINDS,
                  'prebuild': (), 'sidecar': True},
    'kepler': {'dme': 'tgstation.dme', 'config_dir': 'config', 'maps': False, 'kinds': KEPLER_KINDS,
               'prebuild': ('tgui',),
               'prebuilt': ('tgui/public/*.bundle.*',)},
}
PREBUILD_SECONDS = 1800  # a first tgui build installs its packages
# Civ13-only group switches a PS13 group must leave off.
PS13_REFUSED_SWITCHES = ('mines', 'ruins', 'edge_travel_oceans', 'vehicle_lock_handoffs', 'gateway_verified_access',
                         'gateway_verified_access_inbox', 'transfers')
# The fortress.json settings a PS13_FORT region's "site" may set, and the JSON types each takes.
PS13_SITE_KEYS = {'seed': (int,), 'relief': (int, float), 'trees': (int, float), 'river': (str,), 'lakes': (bool,),
                  'temperature': (int, float), 'evil': (int, float), 'savagery': (int, float), 'roster': (list,)}


def default_r2_game_slug(group):
    """Default Cloudflare R2 namespace slug for a group's game repository."""
    return {'ps13': 'ps13', 'kepler': 'kepler'}.get(group.get('game', 'civ13'), 'civ13')


def game_profile(group):
    """The GAME_PROFILES entry for the game the group hosts (Civ13 unless it says otherwise)."""
    return GAME_PROFILES[group.get('game', 'civ13')]


# Kinds whose world never saves: an ordinary round with SKIP_PERSISTENCE_SAVING (region_mode_config).
UNSAVED_KINDS = ('EVENT', 'TUTORIAL', 'GATEWAY', 'OUTBREAK', 'ROUNDS', 'HOTEL', 'PS13_LOBBY', 'PS13_ROUND', 'KEPLER_STATION')
# Kinds that stay up for players even while the lands are down (Val, 2026-11-21: the
# tutorial stays current and available): never asleep, back at once after a crash, and
# updated by a plain restart on their own port while empty, never a standby handover. An
# Outbreak world cannot load beside itself either: two of them would write the same records.
ALWAYS_UP_KINDS = ('GATEWAY', 'TUTORIAL', 'OUTBREAK', 'ROUNDS', 'HOTEL', 'PS13_LOBBY', 'PS13_ROUND', 'KEPLER_STATION')
# One world alone in a group that does not save: Outbreak (which writes its own records), a server
# that plays one map round after round (ROUNDS, such as Deep Crew), Hotel Delphine (HOTEL), and
# Pocket Stronghold's rounds. It is its group's mainland, and still restarts onto an update by
# itself while it is empty.
LONE_KINDS = ('OUTBREAK', 'ROUNDS', 'HOTEL', 'PS13_ROUND', 'KEPLER_STATION')
# Worlds that play round after round: with players online they restart onto an update only between
# two rounds (a status gamestate of BETWEEN_ROUNDS: in the lobby, or finished), after a short notice.
ROUND_KINDS = ('ROUNDS', 'PS13_ROUND', 'KEPLER_STATION')
BETWEEN_ROUNDS = (1, 4)
BETWEEN_ROUNDS_WARNING_SECONDS = 20  # a finished Civ13 round reboots by itself after 35 seconds
GATEWAY_MAP = 'maps/special/gateway.dmm'
# Val (2026-12-06): the gateway has features of its own now, so it takes updates like the
# tutorial: the host service builds each update beside it and restarts it in place on its own
# port (always 1714 on the live groups) once it is empty, and group-wide actions include it.
# It is still never handed over to a standby or moved off its port.
ID = re.compile(r'^[a-z0-9_-]{1,32}$')
HOST_ID = re.compile(r'^[A-Za-z0-9][A-Za-z0-9._-]{0,63}$')
HOST = re.compile(r'^[A-Za-z0-9.-]{1,64}$')
HEX40 = re.compile(r'^[0-9a-f]{40}$')


def this_host(group, env=None):
    """This machine's host id from CIV13_HOST_ID or group['host_id'], or None when unset."""
    source = os.environ if env is None else env
    override = source.get('CIV13_HOST_ID')
    if isinstance(override, str) and override.strip():
        return override.strip()
    raw = group.get('host_id')
    return raw if isinstance(raw, str) and raw else None


def primary_host(group):
    """The single host id marked primary in group['hosts'], or None."""
    hosts_map = group.get('hosts')
    if not isinstance(hosts_map, dict):
        return None
    for host_id, entry in hosts_map.items():
        if isinstance(entry, dict) and entry.get('primary') is True:
            return host_id
    return None


def is_multi_host(group):
    """True when the group config declares hosts or any per-region host owner."""
    return bool(group.get('hosts')) or any(isinstance(r, dict) and r.get('host') is not None for r in group.get('regions') or ())


def region_owner(group, region, host_id=None):
    """Effective host id owning region (explicit host, primary host, or this host)."""
    owner = region.get('host') if isinstance(region, dict) else None
    if owner:
        return owner
    primary = primary_host(group)
    if primary:
        return primary
    return this_host(group) if host_id is None else host_id


def is_remote_region(group, region, host_id=None):
    """True only for multi-host groups when this host id is known and differs from the region's owner."""
    if not is_multi_host(group):
        return False
    me = this_host(group) if host_id is None else host_id
    if not me:
        return False
    owner = region_owner(group, region, me)
    return bool(owner) and owner != me


def local_regions(group, host_id=None):
    """Regions owned by this machine (all regions on single-host groups)."""
    return [r for r in group['regions'] if not is_remote_region(group, r, host_id)]


def host_has_role(group, role, host_id=None):
    """Whether this machine owns a singleton role (always True on single-host groups)."""
    if not is_multi_host(group):
        return True
    me = this_host(group) if host_id is None else host_id
    if not me:
        return True
    hosts_map = group.get('hosts') or {}
    if any(isinstance(entry, dict) and role in (entry.get('roles') or ()) for entry in hosts_map.values()):
        return role in ((hosts_map.get(me) or {}).get('roles') or ())
    primary = primary_host(group)
    if primary:
        return me == primary
    target_id = group.get('gate') if role == 'relay' and group.get('gate') else group.get('mainland')
    target = next((r for r in group.get('regions') or () if isinstance(r, dict) and r.get('id') == target_id), None)
    return target is not None and not is_remote_region(group, target, me)


SINGLETON_ROLES = frozenset({'coordinator', 'relay', 'maintenance', 'discord_app', 'expeditions', 'fortresses'})


def relay_owner(group, host_id=None):
    """Host id owning the group's routing relay, or None on single-host or non-relay groups."""
    if not is_multi_host(group) or not group.get('relay_port'):
        return None
    hosts_map = group.get('hosts') or {}
    with_role = sorted(
        hid for hid, entry in hosts_map.items()
        if isinstance(entry, dict) and 'relay' in (entry.get('roles') or ())
    )
    if with_role:
        return with_role[0]
    primary = primary_host(group)
    if primary:
        return primary
    target_id = group.get('gate') or group.get('mainland')
    target = next((r for r in group.get('regions') or () if isinstance(r, dict) and r.get('id') == target_id), None)
    return region_owner(group, target, host_id) if target is not None else (this_host(group) if host_id is None else host_id)


def _explicit_doorman_port(group, host_id=None):
    """Explicit host-map or top-level doorman_port declared on group, or None."""
    if is_multi_host(group):
        me = this_host(group) if host_id is None else host_id
        entry = (group.get('hosts') or {}).get(me) if me else None
        dport = entry.get('doorman_port') if isinstance(entry, dict) else None
        if type(dport) is int and 1 <= dport <= 65535:
            return dport
    top = group.get('doorman_port')
    if type(top) is int and 1 <= top <= 65535:
        return top
    return None


def local_doorman_port(group, host_id=None, _seen=None):
    """The doorman port this machine listens on (host map entry first, else group doorman_port, else served_by parent, else 1713)."""
    explicit = _explicit_doorman_port(group, host_id)
    if explicit is not None:
        return explicit
    served_by = group.get('served_by')
    if isinstance(served_by, str) and served_by:
        parent_path = str(Path(served_by).resolve())
        seen = set(_seen or ())
        if group.get('_path'):
            seen.add(str(Path(group['_path']).resolve()))
        if parent_path not in seen:
            try:
                parent = json.loads(Path(parent_path).read_text(encoding='utf-8-sig'))
                if isinstance(parent, dict):
                    parent.setdefault('_path', parent_path)
                    return local_doorman_port(parent, host_id=None, _seen=seen | {parent_path})
            except (OSError, ValueError):
                pass
    return gaia_host.FREEZE_DEFAULTS['doorman_port']


def all_doorman_ports(group):
    """Every doorman port declared by this group or its host map."""
    ports = {local_doorman_port(group)}
    top = group.get('doorman_port')
    if type(top) is int and 1 <= top <= 65535:
        ports.add(top)
    hosts_map = group.get('hosts')
    if isinstance(hosts_map, dict):
        for entry in hosts_map.values():
            if isinstance(entry, dict):
                dport = entry.get('doorman_port')
                if type(dport) is int and 1 <= dport <= 65535:
                    ports.add(dport)
    return ports


TUNNEL_IMAGES = frozenset({'php', 'php.exe', 'rigmesh', 'rigmesh.exe'})


def tunnel_ports(group, host_id=None):
    """Loopback ports reserved for remote regions/hosts over rigmesh tunnels (empty on single-host)."""
    if not is_multi_host(group):
        return set()
    me = this_host(group) if host_id is None else host_id
    ports = set()
    for region in group.get('regions') or ():
        if is_remote_region(group, region, me):
            for key in ('port', 'transfer_port'):
                val = region.get(key)
                if type(val) is int and 1024 <= val <= 65535:
                    ports.add(val)
    for hid, entry in (group.get('hosts') or {}).items():
        if me and hid != me and isinstance(entry, dict):
            dport = entry.get('doorman_port')
            if type(dport) is int and 1024 <= dport <= 65535:
                ports.add(dport)
    if group.get('relay_port') and not host_has_role(group, 'relay', me):
        rc_port = group.get('relay_control_port')
        if type(rc_port) is int and 1024 <= rc_port <= 65535:
            ports.add(rc_port)
    return ports


def remote_transfer_token_path(group, region_id):
    return Path(group['root']) / 'remote-tokens' / ('%s-transfer-token.txt' % region_id)


def transfer_token_path(group, region, host_id=None):
    if is_remote_region(group, region, host_id):
        return remote_transfer_token_path(group, region['id'])
    return region_dir(group, region['id']) / 'config' / 'transfer-token.txt'
RESERVED_PORTS = (1714,)  # live Gaia
AUTO_PORT_BASE = 1724  # where fill_ports starts when the group names no port at all (1714 for a live group)
TRANSFER_PORT_OFFSET = 10  # a transfer agent the group does not place sits this far above its region's port
# <root>/front-door holds what belongs to whichever region is the front door (the relay's gate,
# else the mainland), so moving the front door carries nothing: SQL/admins.txt, which every
# region reads, and config.local.txt, the bot link lines merged into the front
# door's config.txt only (adopt_front_door).
FRONT_FOLDER = 'front-door'
FRONT_FILES = ('admins.txt',)
FRONT_CONFIG_KEYS = ('WEBHOOK_CAN_FIRE', 'WEBHOOK_ADDRESS', 'WEBHOOK_KEY')
# Regions other than expedition slots. Slots come and go with ships' lands and
# factions' islands, and are never capped for the host (Val, 2026-11-22): the
# whole group may grow to MAX_REGIONS, a ceiling only the free ports set.
MAX_CORE_REGIONS = 32
MAX_REGIONS = 512
# The Earth regions a group that hosts Earth may be missing (add-regions): the lands of
# docs/earth-continents.md and the seas of docs/ocean-regions.md, with the ports the
# live host keeps for them (another free port when one is taken).
EARTH_REGIONS = (
    ('europe', 'Europe', 'SURFACE', 'maps/nomads/nomads_earth_europe.dmm', 1740),
    ('africa', 'Africa', 'SURFACE', 'maps/nomads/nomads_earth_africa.dmm', 1741),
    ('oceania', 'Oceania', 'SURFACE', 'maps/nomads/nomads_earth_oceania.dmm', 1742),
    ('asia', 'Asia', 'SURFACE', 'maps/nomads/nomads_earth_asia.dmm', 1743),
    ('northamerica', 'North America', 'SURFACE', 'maps/nomads/nomads_americas_north.dmm', 1744),
    ('southamerica', 'South America', 'SURFACE', 'maps/nomads/nomads_americas_south.dmm', 1746),
    ('greenland', 'Greenland', 'SURFACE', 'maps/nomads/nomads_earth_greenland.dmm', 1747),
    ('antarctica', 'Antarctica', 'SURFACE', 'maps/nomads/nomads_earth_antarctica.dmm', 1748),
    ('mediterranean', 'Mediterranean', 'SURFACE', 'maps/nomads/nomads_earth_mediterranean.dmm', 1749),
    ('atlantic', 'Atlantic Ocean', 'OCEANIC', 'maps/nomads/nomads_ocean_atlantic.dmm', 1750),
    ('pacific', 'Pacific Ocean', 'OCEANIC', 'maps/nomads/nomads_ocean_pacific.dmm', 1751),
    ('indian', 'Indian Ocean', 'OCEANIC', 'maps/nomads/nomads_ocean_indian.dmm', 1752),
    ('arctic', 'Arctic Ocean', 'OCEANIC', 'maps/nomads/nomads_ocean_arctic.dmm', 1753),
    ('southern', 'Southern Ocean', 'OCEANIC', 'maps/nomads/nomads_ocean_southern.dmm', 1754),
)
EARTH_MAINLAND_MAP = 'maps/nomads/nomads_gaia.dmm'
# The slots that hold lands across the sea (docs/expedition-slots.md): ships' voyages
# open them, and a faction's claimed island lives in one. add-regions adds the ones a
# group hosting Earth is missing, by id (they share one placeholder map), with the
# ports the plan gave them. A free slot stays stopped until a ship needs it.
EXPEDITION_SLOT_MAP = 'maps/expedition/slot.dmm'
EXPEDITION_SLOTS = (
    ('far1', 'Far Land 1', 1811, 1831),
    ('far2', 'Far Land 2', 1812, 1832),
    ('far3', 'Far Land 3', 1813, 1833),
    ('far4', 'Far Land 4', 1814, 1834),
)
# The servers of their own a host can run beside its main world (add_beside; host_games switches them):
# each is a group file of its own, <key>.json. kind: the kind of its first region, by which the file is
# known. port: the first one tried, far above the Earth regions and expedition slots, which grow
# upwards. hub_name: its first SERVER_NAME; the launcher's Hub names changes it. save_minutes None: its
# group is not persistent. more: its other regions, on the ports after the first. extra: what else its
# group file says. beside_saving: only beside a main world that saves.
BESIDE = {
    'station': {'kind': 'STATION', 'name': 'Extended Station', 'map': 'maps/EFT/station_extended.dmm', 'port': 1901,
                'save_minutes': 60, 'hub_name': 'Civilization 13 - Extended Station', 'noun': 'the station', 'beside_saving': True},
    'outbreak': {'kind': 'OUTBREAK', 'name': 'Outbreak', 'map': 'maps/outbreak/outbreak.dmm', 'port': 1921,
                 'save_minutes': None, 'hub_name': 'Civilization 13 - Outbreak', 'noun': 'the Outbreak server', 'beside_saving': True},
    'deep-crew': {'kind': 'ROUNDS', 'name': 'Deep Crew', 'map': 'maps/EFT/deep_crew.dmm', 'port': 1941,
                  'save_minutes': None, 'hub_name': 'Civilization 13 - Deep Crew', 'noun': 'the Deep Crew server'},
    'sol-zero': {'kind': 'ROUNDS', 'name': 'Sol Zero', 'map': 'maps/landing_party/landing_party.dmm', 'port': 2041,
                 'save_minutes': None, 'hub_name': 'Civilization 13 - Sol Zero', 'noun': 'the Sol Zero server'},
    'extraction': {'kind': 'ROUNDS', 'name': 'Extraction Survival', 'map': 'maps/extraction/extraction_factory.dmm', 'port': 2061,
                   'save_minutes': None, 'hub_name': 'Civilization 13 - Extraction Survival (EFT)', 'noun': 'the Extraction Survival server',
                   'description': 'Tactical extraction raids with persistent hideouts, Scav stealth routes, shared warzone Black Market, and Water/Power reserves.',
                   'extra': {'discord_play_agent': True}},
    'titanfall': {'kind': 'ROUNDS', 'name': 'Titanfall Frontier', 'map': 'maps/EFT/train_raid.dmm', 'port': 2081,
                  'save_minutes': None, 'hub_name': 'Civilization 13 - Titanfall Frontier', 'noun': 'the Titanfall Frontier server',
                  'description': 'High-mobility Pilot raids aboard the four-deck Dagger shuttle with NPC faction skirmishes, orbital Titanfalls, shared Black Market, and dropship evac.',
                  'extra': {'discord_play_agent': True}},
    'tdm': {'kind': 'BARRACKS', 'region': 'barracks', 'name': 'Barracks', 'map': 'maps/special/tdm_barracks.dmm', 'port': 1961,
            'save_minutes': None, 'hub_name': 'Civilization 13 - TDM Barracks', 'noun': 'the Barracks and battle worlds',
            'more': ({'id': 'battle', 'name': 'Battle', 'kind': 'BATTLE', 'map': 'maps/1013/karak.dmm'},),
            # Neither world may sleep: the battle reports to the Barracks every 10 seconds.
            'extra': {'compile_source_region': 'barracks', 'freeze_idle_minutes': 525600}},
    'pocket-stronghold': {'game': 'ps13', 'kind': 'PS13_ROUND', 'region': 'stronghold', 'name': 'Pocket Stronghold 13', 'port': 1981,
                          'save_minutes': None, 'hub_name': 'Pocket Stronghold 13', 'noun': 'the Pocket Stronghold server'},
    'fortress': {'game': 'ps13', 'kind': 'PS13_LOBBY', 'region': 'lobby', 'name': 'Fortress Lobby', 'port': 2001,
                 'save_minutes': 15, 'hub_name': 'Pocket Stronghold 13 - Fortress Mode', 'noun': 'Fortress Mode',
                 'more': ({'id': 'fort1', 'name': 'Fortress 1', 'kind': 'PS13_FORT'}, {'id': 'fort2', 'name': 'Fortress 2', 'kind': 'PS13_FORT'}),
                 # Its lobby is updated by hand; an empty fortress then follows it.
                 'extra': {'maintenance': {'enabled': False}}},
    'hotel': {'kind': 'HOTEL', 'name': 'Hotel Delphine', 'map': 'maps/special/hotel_delphine.dmm', 'port': 2021,
              'save_minutes': None, 'hub_name': 'Civilization 13 - Hotel Delphine', 'noun': 'Hotel Delphine',
              'public': False, 'extra': {'discord_play_agent': True}},
    'kepler-station': {'game': 'kepler', 'kind': 'KEPLER_STATION', 'region': 'station', 'name': 'Kepler Station', 'port': 1925,
                       'save_minutes': None, 'hub_name': 'Kepler Station (KSCC13)', 'noun': 'Kepler Station',
                       'description': 'Space station rounds on Kepler Station (KSCC13).',
                       'extra': {'discord_play_agent': True}},
}
# What such a server takes over from the main group's file: this machine's tools and address, and
# how its worlds are updated and backed up. Never its regions, bot, helpers or relay.
BESIDE_SHARED_KEYS = ('live', 'repository', 'revision', 'fetch', 'compiler', 'daemon', 'git', 'public_host', 'python', 'rust_g',
                       'dflib', 'byond_bin', 'ld_library_path', 'systemd_scope', 'doorman_port', 'doorman_bind',
                       'save_timeout_seconds', 'start_timeout_seconds', 'backups_kept', 'min_free_disk_mb',
                       'shutdown_warning_seconds', 'update_when_empty', 'update_check_minutes', 'update_quiet_minutes',
                       'occupied_update_minutes', 'freeze_cold', 'auto_update', 'auto_update_interval_minutes',
                       'auto_update_max_defer_minutes', 'asset_pack_out_dir', 'asset_pack_base_url',
                       'asset_pack_config', 'asset_pack_manifest_dest', 'asset_pack_r2')
# Pocket Stronghold is a repository of its own: its checkout, its master, and no rust_g of Civ13's.
PS13_REPOSITORY = 'https://github.com/Valgorithms/Pocket-Stronghold-13'
PS13_FOLDER = 'Pocket-Stronghold-13'
KEPLER_REPOSITORY = 'https://github.com/valzargaming/kepler-station'
KEPLER_FOLDER = 'Kepler-Station-13'


def unused_backup_path(path):
    """<name>.bak-<time>, with -2, -3... added when a rewrite in the same second already kept one,
    so an earlier backup (the file as the host wrote it) is never overwritten."""
    stem = '%s.bak-%s' % (path.name, time.strftime('%Y%m%d-%H%M%S', time.gmtime()))
    candidate, number = path.with_name(stem), 1
    while candidate.exists():
        number += 1
        candidate = path.with_name('%s-%d' % (stem, number))
    return candidate


class MainlandUpdateDeferred(Refused):
    """An update cannot be verified against the group's version authority (its gateway, or
    the mainland/Barracks in a group without one)."""


# Val (2026-12-15): "Regions should be able to restrict their games to compiling using their
# existing gateway's version... deprecate mainland syncing entirely and force games to match the
# gateway's checkout version. Maintenance runs should prioritize updating the gateways first."
# The gateway is the only region that follows the group revision; every other region builds
# exactly the gateway's installed build. compile_source_region (Gaia or the Barracks as the
# authority) is still read from old configs, but a group with a gateway ignores it.
def gateway_authority(group):
    """The group's gateway region id, or None. The front door (gate) when it is a gateway."""
    gateways = [r['id'] for r in group['regions'] if r.get('kind') == 'GATEWAY']
    if not gateways:
        return None
    return group.get('gate') if group.get('gate') in gateways else gateways[0]


def version_authority(group):
    """The region whose installed build every other region builds: the gateway, else the
    configured compile_source_region, else the mainland of a saving group. None: no authority
    (a group without a gateway that does not save follows the group revision everywhere)."""
    gateway = gateway_authority(group)
    if gateway:
        return gateway
    if group.get('compile_source_region'):
        return group['compile_source_region']
    if group.get('game', 'civ13') == 'ps13':
        return group['mainland']  # the PS13 lobby, whether or not the group saves
    return group['mainland'] if group.get('persistent', True) else None


def shared_compiles(group):
    """Whether every region builds in the one group compile checkout (#7855). Opted into by
    compile_source_region; which build they compile is version_authority's, not that key's."""
    return bool(group.get('compile_source_region'))


def shared_build_folder(group):
    return Path(group['root']).absolute() / '.staging' / '.artifacts' / region_maps.BUILD


def shareable_map(group, region):
    """(map path, whether it lies outside the repository) of a region that can take the shared
    build; None for one that needs its own: a slot whose land can change without a new revision."""
    if region['kind'] == 'EXPEDITION' and expedition_slots.land_map(group, region) is not None:
        return None
    source = Path(region['map'])
    return source, source.is_absolute()


def ready_shared_build(group, region, revision):
    """The folder of a finished shared build of revision that region can take, or None. The
    caller holds the compile slot."""
    source = shareable_map(group, region) if group['shared_build'] else None
    if source is None:
        return None
    folder = shared_build_folder(group)
    outside = source[0] if source[1] else None
    return folder if region_maps.ready(folder, revision, region_maps.overlay_digest(group, region),
                                       region['id'], outside) else None


def prepare_shared_build(group, region, tree):
    """Make region.dme in a prepared compile checkout build every land of the group. Returns what
    finish_shared_build records, or None when region needs its own build."""
    if not group['shared_build'] or shareable_map(group, region) is None or not (tree / region_maps.READER).is_file():
        return None
    maps = {}
    for other in group['regions']:
        source = shareable_map(group, other)
        path = tree / source[0] if source else None  # an absolute path stays as it is
        if path and path.is_file():
            maps[other['id']] = path
    lands, own = region_maps.write_sources(tree, maps)
    if region['id'] not in lands:
        return None
    dme = (tree / 'civ13.dme').read_text(encoding='utf-8')
    (tree / 'region.dme').write_text(selected_map_dme(dme, region_maps.includes()), encoding='utf-8', newline='')
    return {'overlay': region_maps.overlay_digest(group, region), 'lands': lands, 'own_build': own}


def finish_shared_build(group, tree, revision, record, manifest=None, asset_pack_sig=None):
    """Keep a shared build for the group's other regions; its record is written last."""
    folder = shared_build_folder(group)
    gaia_host.remove_file(folder / 'build.json')
    publish_compile_outputs(tree, folder)
    kept = folder / 'assets_manifest.json'
    if manifest and Path(manifest).is_file():
        shutil.copy2(manifest, kept)
    else:
        gaia_host.remove_file(kept)
    extra = {'asset_pack_sig': asset_pack_sig} if asset_pack_sig is not None else {}
    write_json_atomic(folder / 'build.json', dict(record, revision=revision, files=region_maps.outputs(folder), **extra))


def authority_label(group):
    if gateway_authority(group):
        return 'the gateway'
    return 'Gaia' if group.get('persistent', True) else 'Barracks'


class OceanUpdateDeferred(Refused):
    """The candidate is staged but the adjacent lands have not reached it."""


WORLD_LINKS_TABLE = HERE.parents[1] / 'tools' / 'world_links' / 'world_links.json'
_NEIGHBOURS = {}


def world_neighbours(table=None):
    """{region id: set of region ids next to it} from the world links table (map edges walked or
    sailed over, and the islands set inside an ocean), both ways round, or {} when it cannot be
    read. Cached until the file changes."""
    path = Path(table or WORLD_LINKS_TABLE)
    try:
        stamp = path.stat().st_mtime_ns
    except OSError:
        return {}
    cached = _NEIGHBOURS.get(str(path))
    if cached and cached[0] == stamp:
        return cached[1]
    try:
        data = json.loads(path.read_text(encoding='utf-8'))
    except (OSError, ValueError):
        return {}
    out = {}
    def join(a, b):
        if isinstance(a, str) and isinstance(b, str) and a != b:
            out.setdefault(a, set()).add(b)
            out.setdefault(b, set()).add(a)
    for rid in list((data.get('lands') or {})) + list((data.get('oceans') or {})):
        out.setdefault(rid, set())
    for link in data.get('links') or []:
        ends = [link.get(side) for side in ('a', 'b')]
        if all(isinstance(end, list) and end for end in ends):
            join(ends[0][0], ends[1][0])
    for oid, ocean in (data.get('oceans') or {}).items():
        for inset in (ocean or {}).get('insets') or []:
            join(oid, (inset or {}).get('land'))
    _NEIGHBOURS[str(path)] = (stamp, out)
    return out


def link_distances(start, links):
    """{region id: links walked from start} over a world_neighbours map (start itself is 0)."""
    distances = {start: 0}
    frontier = [start]
    while frontier:
        following = []
        for here in frontier:
            for there in sorted(links.get(here) or ()):
                if there not in distances:
                    distances[there] = distances[here] + 1
                    following.append(there)
        frontier = following
    return distances


def load_group(path, persist_ports=True):
    group = json.loads(Path(path).read_text(encoding='utf-8-sig'))
    if not isinstance(group, dict):
        raise ValueError('group config must be an object')
    if fill_ports(group) and persist_ports:
        # Ports the file left out were chosen: keep them, so every later reader (the launcher,
        # the bot, the host service) sees the same ones and a new region never moves an old one.
        path = Path(path)
        shutil.copy2(path, unused_backup_path(path))
        temporary = path.with_name(path.name + '.tmp')
        temporary.write_text(json.dumps(group, indent=2) + '\n', encoding='utf-8')
        gaia_host.replace_file(temporary, path)
    return check_group(group, path)


def check_ps13_site(region):
    """Refuse a PS13_FORT region's "site" (its cfg/fortress.json) unless it is an object of
    known settings with the right types; PS13 checks the values themselves when it boots."""
    site = region.get('site')
    if site is None:
        return
    if region.get('kind') != 'PS13_FORT':
        raise ValueError('region %s: only a PS13_FORT region has a site' % region['id'])
    if type(site) is not dict:
        raise ValueError('region %s site must be an object' % region['id'])
    for key, value in site.items():
        if key not in PS13_SITE_KEYS:
            raise ValueError('region %s site has unknown setting %s (known: %s)' % (region['id'], key, ', '.join(sorted(PS13_SITE_KEYS))))
        if type(value) not in PS13_SITE_KEYS[key]:
            raise ValueError('region %s site %s has the wrong type' % (region['id'], key))
    if any(type(entry) is not str or not ID.match(entry) for entry in site.get('roster', [])):
        raise ValueError('region %s site roster must list ckeys' % region['id'])


def check_ps13_group(group, regions, mainland):
    """A PS13 group: one PS13_LOBBY, which is the mainland (the version authority), or one
    PS13_ROUND alone, and none of Civ13's own switches."""
    lobbies = [r['id'] for r in regions if r['kind'] in ('PS13_LOBBY', 'PS13_ROUND')]
    if len(lobbies) != 1:
        raise ValueError('a ps13 group has exactly one PS13_LOBBY region')
    if mainland != lobbies[0]:
        raise ValueError('the mainland of a ps13 group must be its PS13_LOBBY region')
    for key in PS13_REFUSED_SWITCHES:
        if group.get(key):
            raise ValueError('%s is a Civ13 setting; a ps13 group must leave it off' % key)
    if group.get('compile_source_region') is not None:
        raise ValueError('compile_source_region is a Civ13 setting; a ps13 group must leave it out')


def check_kepler_group(group, regions, mainland):
    """A Kepler Station group: one KEPLER_STATION region alone, which is the mainland, and none
    of Civ13's own switches."""
    stations = [r['id'] for r in regions if r['kind'] == 'KEPLER_STATION']
    if len(regions) != 1 or len(stations) != 1:
        raise ValueError('a kepler group has exactly one KEPLER_STATION region')
    if mainland != stations[0]:
        raise ValueError('the mainland of a kepler group must be its KEPLER_STATION region')
    for key in PS13_REFUSED_SWITCHES:
        if group.get(key):
            raise ValueError('%s is a Civ13 setting; a kepler group must leave it off' % key)
    if group.get('compile_source_region') is not None:
        raise ValueError('compile_source_region is a Civ13 setting; a kepler group must leave it out')


def fill_ports(group, listening=None):
    """Choose every port the group file leaves out. Returns what was chosen ([] = nothing).

    A region without "port" gets the next free one, the front door first; a region without
    "transfer_port" gets one when the group travels ("transfers": true, or any region has
    one); "relay_port": "auto" gets two free ports in a row (the relay and its control
    port). Ports already in the file are never moved, and a port another program on this
    machine listens on is skipped. Anything malformed is left for check_group to refuse."""
    regions = group.get('regions')
    if type(regions) is not list or not regions or any(type(r) is not dict for r in regions):
        return []
    number = lambda value: value if type(value) is int else None
    missing = [r for r in regions if r.get('port') is None]
    travels = group.get('transfers') is True or any(number(r.get('transfer_port')) for r in regions)
    agents = [r for r in regions if r.get('transfer_port') is None] if travels else []
    relay = group.get('relay_port') == 'auto'
    if not missing and not agents and not relay:
        return []
    if listening is None:
        listening = Platform().listening
    taken = {number(r.get(key)) for r in regions for key in ('port', 'transfer_port', 'standby_port')}
    taken |= {number(group.get('relay_port')), number(group.get('relay_control_port')),
              number(group.get('doorman_port')) or gaia_host.FREEZE_DEFAULTS['doorman_port']}
    hosts_map = group.get('hosts')
    if isinstance(hosts_map, dict):
        taken |= {number(entry.get('doorman_port')) for entry in hosts_map.values() if isinstance(entry, dict)}
    taken |= companion_ports(group)  # a stopped station does not listen, but its port is its own
    taken.discard(None)
    reserved = () if group.get('live') is True else RESERVED_PORTS

    def free(start, run=1, game=False):
        port = max(1024, start)
        while any(p in taken or p in (reserved if game else RESERVED_PORTS) or listening(p) for p in range(port, port + run)):
            port += 1
            if port + run > 65536:
                raise ValueError('no free port left to choose; set the ports in the group file')
        taken.update(range(port, port + run))
        return port

    placed = [number(r.get('port')) for r in regions if number(r.get('port'))]
    base = number(group.get('port_base')) or (min(placed) if placed else 1714 if group.get('live') is True else AUTO_PORT_BASE)
    front = group.get('gate') if group.get('relay_port') and group.get('gate') else group.get('mainland', regions[0].get('id'))
    chosen = []
    for region in sorted(missing, key=lambda r: r.get('id') != front):
        region['port'] = free(base, game=True)
        chosen.append('%s port %d' % (region.get('id'), region['port']))
    for region in agents:
        if type(region.get('port')) is not int:
            continue
        region['transfer_port'] = free(region['port'] + TRANSFER_PORT_OFFSET)
        chosen.append('%s transfer port %d' % (region.get('id'), region['transfer_port']))
    if relay:
        group['relay_port'] = free(max(p for p in taken) + 1, run=2)
        group.setdefault('relay_control_port', group['relay_port'] + 1)
        chosen.append('relay port %d' % group['relay_port'])
    return chosen


def check_group(group, path):
    """Validate a group config read from path and fill in its defaults (load_group).
    group_ports checks a planned change with it before anything is written."""
    # A live group hosts the live server itself, so it may use its port.
    if type(group.setdefault('live', False)) is not bool:
        raise ValueError('live must be true or false')
    reserved = () if group['live'] else RESERVED_PORTS
    for key in ('group', 'repository', 'root', 'compiler', 'daemon', 'git', 'public_host'):
        if type(group.get(key)) is not str or not group[key]:
            raise ValueError('group config needs %s' % key)
    if not ID.match(group['group']):
        raise ValueError('group id must be 1-32 of a-z, 0-9, - and _')
    if not HOST.match(group['public_host']):
        raise ValueError('public_host must be a plain host name or IPv4 address')
    if type(group.setdefault('game', 'civ13')) is not str or group['game'] not in GAME_PROFILES:
        raise ValueError('game must be one of %s' % ', '.join(sorted(GAME_PROFILES)))
    profile = game_profile(group)
    fixed = group.get('battle_fixed_map')
    if fixed is not None and (type(fixed) is not str or not re.match(r'^[A-Z0-9_]{1,64}$', fixed)):
        raise ValueError('battle_fixed_map must be a map id such as THE_ART_OF_THE_DEAL')
    regions = group.get('regions')
    if type(regions) is not list or not 1 <= len(regions) <= MAX_REGIONS:
        raise ValueError('a group has 1 to %d regions besides its expedition slots, and %d in all' % (MAX_CORE_REGIONS, MAX_REGIONS))
    if sum(1 for r in regions if type(r) is dict and r.get('kind') != 'EXPEDITION') > MAX_CORE_REGIONS:
        raise ValueError('a group has 1 to %d regions besides its expedition slots, and %d in all' % (MAX_CORE_REGIONS, MAX_REGIONS))
    ids, ports = set(), set()
    for region in regions:
        if type(region) is not dict or not ID.match(str(region.get('id', ''))) or region['id'] in ids:
            raise ValueError('every region needs a unique id of 1-32 of a-z, 0-9, - and _')
        if type(region.get('name')) is not str or not 1 <= len(region['name']) <= 64:
            raise ValueError('region %s needs a name of 1 to 64 characters' % region['id'])
        if region.get('kind') not in profile['kinds']:
            raise ValueError('region %s kind must be one of %s' % (region['id'], ', '.join(profile['kinds'])))
        port = region.get('port')
        if type(port) is not int or not 1024 <= port <= 65535 or port in ports:
            raise ValueError('region %s needs a unique port from 1024 to 65535' % region['id'])
        if port in reserved:
            raise ValueError('port %d is reserved for the live server (set "live": true for the live group)' % port)
        if region.get('public') is not None and type(region['public']) is not bool:
            raise ValueError('region %s public must be true or false' % region['id'])
        if region.get('keep_down') is not None and type(region['keep_down']) is not bool:
            raise ValueError('region %s keep_down must be true or false' % region['id'])
        if region.get('overlay') is not None and (type(region['overlay']) is not str or not region['overlay']):
            raise ValueError('region %s overlay must be a folder path' % region['id'])
        if profile['maps'] and (type(region.get('map')) is not str or not region['map'].endswith('.dmm')):
            raise ValueError('region %s needs a map (.dmm)' % region['id'])
        if not profile['maps'] and region.get('map') is not None:
            raise ValueError('region %s names a map, but %s generates its levels' % (region['id'], group['game']))
        check_ps13_site(region)
        ids.add(region['id'])
        ports.add(port)
    # Optional multi-host topology (single-host configs omit host_id, hosts, and region.host).
    if 'host_id' in group and group['host_id'] is not None:
        if type(group['host_id']) is not str or not HOST_ID.match(group['host_id']):
            raise ValueError('host_id must be 1-64 of letters, digits, ., _ and -')
    env_host = os.environ.get('CIV13_HOST_ID')
    if env_host is not None and env_host.strip() and not HOST_ID.match(env_host.strip()):
        raise ValueError('CIV13_HOST_ID must be 1-64 of letters, digits, ., _ and -')
    hosts_map = group.get('hosts')
    if hosts_map is not None:
        if type(hosts_map) is not dict:
            raise ValueError('hosts must be an object mapping host id to host settings')
        seen_primary = None
        seen_singleton_roles = {}
        for hid, entry in hosts_map.items():
            if type(hid) is not str or not HOST_ID.match(hid):
                raise ValueError('invalid host id %s' % hid)
            if type(entry) is not dict:
                raise ValueError('host %s must be an object' % hid)
            primary = entry.get('primary')
            if primary is not None:
                if type(primary) is not bool:
                    raise ValueError('host %s primary must be true or false' % hid)
                if primary:
                    if seen_primary is not None:
                        raise ValueError('multiple primary hosts: %s and %s' % (seen_primary, hid))
                    seen_primary = hid
            peer_id = entry.get('peer_id')
            if peer_id is not None and (type(peer_id) is not str or not HOST_ID.match(peer_id)):
                raise ValueError('host %s peer_id must be 1-64 of letters, digits, ., _ and -' % hid)
            pub = entry.get('public_host')
            if pub is not None and (type(pub) is not str or not HOST.match(pub)):
                raise ValueError('host %s public_host must be a plain host name or IPv4 address' % hid)
            dport = entry.get('doorman_port')
            if dport is not None:
                if type(dport) is not int or not 1024 <= dport <= 65535 or dport in ports:
                    raise ValueError('host %s needs a unique doorman_port from 1024 to 65535' % hid)
                if dport in reserved:
                    raise ValueError('host %s doorman_port %d is reserved for the live server' % (hid, dport))
                ports.add(dport)
            roles = entry.get('roles')
            if roles is not None:
                if type(roles) is not list or not all(type(r) is str and r for r in roles):
                    raise ValueError('host %s roles must be a list of non-empty strings' % hid)
                for role in set(roles):
                    if role in SINGLETON_ROLES:
                        if role in seen_singleton_roles:
                            raise ValueError('singleton role %s is assigned to multiple hosts: %s and %s'
                                             % (role, seen_singleton_roles[role], hid))
                        seen_singleton_roles[role] = hid
    for region in regions:
        owner = region.get('host')
        if owner is not None:
            if type(owner) is not str or not HOST_ID.match(owner):
                raise ValueError('region %s host must be 1-64 of letters, digits, ., _ and -' % region['id'])
            if hosts_map and owner not in hosts_map:
                raise ValueError('region %s references unknown host %s' % (region['id'], owner))
    if hosts_map:
        me = this_host(group)
        if me is not None and me not in hosts_map:
            raise ValueError('host_id %s is not listed in hosts' % me)
    # Transfers (character travel and trade) need an agent port on every region.
    transfer_ports = [r.get('transfer_port') for r in regions]
    if any(p is not None for p in transfer_ports):
        for region, port in zip(regions, transfer_ports):
            if type(port) is not int or not 1024 <= port <= 65535 or port in ports or port in RESERVED_PORTS:
                raise ValueError('region %s needs a unique transfer_port from 1024 to 65535' % region['id'])
            ports.add(port)
        group['transfers'] = True
    else:
        group['transfers'] = False
    lock_handoffs = group.setdefault('vehicle_lock_handoffs', False)
    if type(lock_handoffs) is not bool or lock_handoffs and not (group['transfers'] and group.get('persistent', True)):
        raise ValueError('vehicle_lock_handoffs needs a persistent group with transfer agents')
    # New characters, and players whose character died, start in the mainland
    # region and reach the others only by travel.
    mainland = group.setdefault('mainland', regions[0]['id'])
    if mainland not in ids:
        raise ValueError('mainland must be one of the region ids')
    if group['game'] == 'ps13':
        check_ps13_group(group, regions, mainland)
    elif group['game'] == 'mtgpocket':
        mtgpocket_service.check_mtgpocket_group(group, regions, mainland)
    elif group['game'] == 'kepler':
        check_kepler_group(group, regions, mainland)
    # Raid worlds reset and send everyone home; nobody can live in one.
    if any(r['id'] == mainland and r['kind'] == 'RAID' for r in regions):
        raise ValueError('the mainland cannot be a RAID region')
    if any(r['id'] == mainland and r['kind'] == 'ORBIT' for r in regions):
        raise ValueError('the mainland cannot be an ORBIT region')
    # A TDM pair: at most one barracks and one battle world, and a battle world
    # needs a barracks to send its players back to.
    barracks = [r for r in regions if r['kind'] == 'BARRACKS']
    battles = [r for r in regions if r['kind'] == 'BATTLE']
    if len(barracks) > 1 or len(battles) > 1:
        raise ValueError('a group has at most one BARRACKS and one BATTLE region')
    if battles and not barracks:
        raise ValueError('a BATTLE region needs a BARRACKS region in its group')
    if any(r['id'] == mainland for r in battles):
        raise ValueError('the mainland cannot be a BATTLE region')
    if any(r['id'] == mainland and r['kind'] == 'EVENT' for r in regions):
        raise ValueError('the mainland cannot be an EVENT region')
    if any(r['id'] == mainland and r['kind'] == 'EXPEDITION' for r in regions):
        raise ValueError('the mainland cannot be an EXPEDITION slot')
    if FRONT_FOLDER in ids:
        raise ValueError('a region cannot be called %s: the group keeps its front door files there' % FRONT_FOLDER)
    if group.get('port_base') is not None and (type(group['port_base']) is not int or not 1024 <= group['port_base'] <= 65535):
        raise ValueError('port_base must be a port from 1024 to 65535')
    if expedition_slots.SLOTS_FOLDER in ids:
        raise ValueError('a region cannot be called %s: the expedition slots keep their lands there' % expedition_slots.SLOTS_FOLDER)
    tutorials = [r for r in regions if r['kind'] == 'TUTORIAL']
    if len(tutorials) > 1:
        raise ValueError('a group has at most one TUTORIAL region')
    if any(r['id'] == mainland for r in tutorials):
        raise ValueError('the mainland cannot be a TUTORIAL region')
    gateways = [r for r in regions if r['kind'] == 'GATEWAY']
    if len(gateways) > 1:
        raise ValueError('a group has at most one GATEWAY region')
    if any(r['id'] == mainland for r in gateways):
        raise ValueError('the mainland cannot be a GATEWAY region')
    if gateways and not group.get('relay_port'):
        raise ValueError('a GATEWAY region sends players on through the routing relay; set relay_port')
    # Where new characters start (and fallen ones whose bed does not keep their
    # home): the mainland unless the host names another region. The mainland
    # stays the era source, bot link and land-stage reference either way.
    start_region = group.setdefault('start_region', mainland)
    if start_region is None:
        start_region = group['start_region'] = mainland
    if start_region not in ids:
        raise ValueError('start_region must be one of the region ids')
    start_kind = next(r['kind'] for r in regions if r['id'] == start_region)
    if start_kind in START_REGION_REFUSED_KINDS:
        raise ValueError('the start region cannot be a %s region' % start_kind)
    for key, low, high, default in (('save_minutes', 0, 1440, 15), ('travel_save_seconds', 10, 3600, 60)):
        value = group.setdefault(key, default)
        if type(value) is not int or not low <= value <= high:
            raise ValueError('%s must be a whole number from %d to %d' % (key, low, high))
    # Val (2026-11-22): a land next to one with players stays ready to wake in seconds (suspended in
    # memory, started ahead from cold storage); one with nobody next door goes to cold storage after
    # cold_after_minutes. Only regions in the world links table take part (RegionHost.readiness).
    if type(group.setdefault('ready_neighbours', True)) is not bool:
        raise ValueError('ready_neighbours must be true or false')
    cold_after = group.setdefault('cold_after_minutes', 15)
    if type(cold_after) is not int or not 0 <= cold_after <= 1440:
        raise ValueError('cold_after_minutes must be a whole number from 0 (never) to 1440')
    # Ships sail over linked map edges (docs/ocean-regions.md); off until the oceans run.
    if type(group.setdefault('edge_travel_oceans', False)) is not bool:
        raise ValueError('edge_travel_oceans must be true or false')
    # Small mines (docs/multi-depth-mining.md): mine heads may be dug; off until Val turns them on.
    if type(group.setdefault('mines', False)) is not bool:
        raise ValueError('mines must be true or false')
    # Treasure maps to buried sites (docs/buried-sites.md); off until Val turns them on.
    if type(group.setdefault('ruins', False)) is not bool:
        raise ValueError('ruins must be true or false')
    # Routing relay (scripts/gaia-host/relay.py): one public port for every region.
    # Players join the gate region directly; it (or any region sending a traveller)
    # writes a route for the player's address and links them to relay_port.
    relay = group.setdefault('relay_port', 0)
    if relay:
        if type(relay) is not int or not 1024 <= relay <= 65535 or relay in ports or relay in RESERVED_PORTS:
            raise ValueError('relay_port must be a free port from 1024 to 65535 (0 = off)')
        control = group.setdefault('relay_control_port', relay + 1)
        if type(control) is not int or not 1024 <= control <= 65535 or control in ports or control == relay:
            raise ValueError('relay_control_port must be a free port from 1024 to 65535')
        gate = group.setdefault('gate', mainland)
        if gate not in ids or any(r['id'] == gate and r['kind'] in ('RAID', 'EVENT', 'TUTORIAL', 'EXPEDITION') for r in regions):
            raise ValueError('gate must be one of the region ids and not a RAID, EVENT, TUTORIAL or EXPEDITION region')
        if type(group.setdefault('relay_bind', '0.0.0.0')) is not str or not group['relay_bind']:
            raise ValueError('relay_bind must be an address')
        if type(group.setdefault('relay_capture', False)) is not bool:
            raise ValueError('relay_capture must be true or false')
    if type(group.setdefault('persistent', True)) is not bool:
        raise ValueError('persistent must be true or false')
    alone = next((r['kind'] for r in regions if r['kind'] in LONE_KINDS), None)
    if alone and (len(regions) > 1 or group['persistent']):
        why = ('its world writes its own records' if alone == 'OUTBREAK'
               else 'nothing in the hotel is saved' if alone == 'HOTEL'
               else 'its rounds are not saved')
        raise ValueError('an %s region runs alone in a group with "persistent": false: %s' % (alone, why))
    authority = group.get('compile_source_region')
    if authority is not None:
        expected = mainland if group['persistent'] else barracks[0]['id'] if barracks else None
        if type(authority) is not str or authority != expected:
            raise ValueError('compile_source_region must be the mainland (Persistence) or the barracks (TDM)')
    # One build for all lands: each lays its own map at start (region_maps.py).
    if type(group.setdefault('shared_build', False)) is not bool:
        raise ValueError('shared_build must be true or false')
    if group['shared_build'] and not (authority and group['persistent']):
        raise ValueError('shared_build needs a saving group with compile_source_region')
    if type(group.setdefault('gateway_verified_access', False)) is not bool:
        raise ValueError('gateway_verified_access must be true or false')
    if type(group.setdefault('gateway_verified_access_inbox', False)) is not bool:
        raise ValueError('gateway_verified_access_inbox must be true or false')
    if group['gateway_verified_access_inbox'] and not group['gateway_verified_access']:
        raise ValueError('gateway access inbox requires gateway verified access')
    if group['gateway_verified_access'] and (
            not (group['persistent'] or (barracks and battles)) or not group.get('relay_port')
            or not any(r['id'] == group.get('gate') and r['kind'] == 'GATEWAY' for r in regions)):
        raise ValueError('gateway_verified_access needs a dedicated relay gateway in a Persistence or TDM group')

    # A resetting raid world never saves; it reboots on a new map every
    # reset_minutes and sends everyone still inside home without their gear.
    for r in regions:
        reset = r.setdefault('reset_minutes', 0)
        if type(reset) is not int or not (reset == 0 or 30 <= reset <= 1440):
            raise ValueError('region %s reset_minutes must be 0 or 30 to 1440' % r['id'])
        if reset and r['kind'] != 'RAID':
            raise ValueError('only a RAID region can reset (region %s)' % r['id'])
    if group.get('python') is not None and (type(group['python']) is not str or not group['python']):
        raise ValueError('python must be a path')
    # The CivilizationBot profile.json that watches the gate; set-gate repoints it (group_ports).
    if group.get('bot_profile') is not None and (type(group['bot_profile']) is not str or not group['bot_profile']):
        raise ValueError('bot_profile must be a path')
    group.setdefault('python', sys.executable)
    if group.get('rust_g') is not None and (type(group['rust_g']) is not str or not group['rust_g']):
        raise ValueError('rust_g must be a path')
    if group.get('dflib') is not None and (type(group['dflib']) is not str or not group['dflib']):
        raise ValueError('dflib must be a path')
    # BYOND's own bin folder, for a game build step that runs DreamMaker itself (PS13's storey
    # maps) when compiler is a wrapper script outside it, and for Linux LD_LIBRARY_PATH.
    if group.get('byond_bin') is not None and (type(group['byond_bin']) is not str or not group['byond_bin']):
        raise ValueError('byond_bin must be a path')
    if group.get('ld_library_path') is not None and (type(group['ld_library_path']) is not str or not group['ld_library_path']):
        raise ValueError('ld_library_path must be a path list')
    for pack_key in ('asset_pack_out_dir', 'asset_pack_config', 'asset_pack_manifest_dest'):
        if group.get(pack_key) is not None and (type(group[pack_key]) is not str or not group[pack_key].strip()):
            raise ValueError('%s must be a non-empty path' % pack_key)
    if group.get('asset_pack_base_url') is not None:
        import asset_packs
        try:
            asset_packs.normalize_base_url(group['asset_pack_base_url'])
        except asset_packs.AssetPackError as error:
            raise ValueError('asset_pack_base_url: %s' % error) from error
    if group.get('asset_pack_r2') is not None:
        import asset_packs
        try:
            asset_packs.validate_r2_config(group['asset_pack_r2'], default_game=default_r2_game_slug(group))
        except asset_packs.AssetPackError as error:
            raise ValueError('asset_pack_r2: %s' % error) from error
    # The game-mode vote (Val, 2026-12-16): the other game's group config this host switches to
    # when players in the front world vote for it, and how long running rounds get before it
    # switches anyway (see plan_game_switch).
    if group.get('switch_to') is not None and (type(group['switch_to']) is not str
                                               or not Path(group['switch_to']).is_absolute()):
        raise ValueError("switch_to must be the absolute path of the other game's group config")
    # Other group configs the same host service serves beside this one (the persistent station,
    # add-station), and in such a group's own file the group that names it.
    served = group.get('also_serve')
    if served is not None and (type(served) is not list or not all(type(p) is str and Path(p).is_absolute() for p in served)):
        raise ValueError('also_serve must be a list of absolute paths of group configs')
    if group.get('served_by') is not None and (type(group['served_by']) is not str or not Path(group['served_by']).is_absolute()):
        raise ValueError('served_by must be the absolute path of the group config that serves this one')
    group.setdefault('switch_after_minutes', 30)
    if type(group['switch_after_minutes']) is not int or not 1 <= group['switch_after_minutes'] <= 240:
        raise ValueError('switch_after_minutes must be a whole number of minutes from 1 to 240')
    root, repository = Path(group['root']).resolve(), Path(group['repository']).resolve()
    if root == repository or repository in root.parents or root in repository.parents:
        raise ValueError('root must be outside the repository (and not contain it)')
    group.setdefault('revision', 'HEAD')
    # Every region gets a host operator agent (write_operator_agent) unless this is false.
    group.setdefault('operator_agent', True)
    if type(group['operator_agent']) is not bool:
        raise ValueError('operator_agent must be true or false')
    # And a discord_bridge-only agent for the Civilizationbot unless this is false.
    group.setdefault('discord_agent', True)
    if type(group['discord_agent']) is not bool:
        raise ValueError('discord_agent must be true or false')
    # And a limited agent for the launcher's phone panel operator page unless this is false.
    group.setdefault('panel_agent', True)
    if type(group['panel_agent']) is not bool:
        raise ValueError('panel_agent must be true or false')
    # And an agent for the play-in-Discord page (tools/discord_activity) when this is true,
    # which it is by default once the host service runs that page (discord_activity).
    settings = group.get('discord_activity')
    if settings is not None:
        if type(settings) is not dict or type(settings.get('config')) is not str or not settings['config']:
            raise ValueError('discord_activity needs a config path')
        if type(settings.setdefault('node', 'node')) is not str or not settings['node']:
            raise ValueError('discord_activity node must be a non-empty string')
        # Legacy discord_activity.hotel keys are ignored so existing group files keep loading;
        # Hotel Delphine now runs as its own HOTEL group (hotel.json).
    group.setdefault('discord_play_agent', _discord_play_agent_default(group, regions))
    if type(group['discord_play_agent']) is not bool:
        raise ValueError('discord_play_agent must be true or false')
    group.setdefault('public', False)
    if type(group['public']) is not bool:
        raise ValueError('public must be true or false')
    if group.get('overlay') is not None and (type(group['overlay']) is not str or not group['overlay']):
        raise ValueError('overlay must be a folder path')
    # update fetches this remote in the repository first, so revision can name origin/master.
    if group.get('fetch') is not None and (type(group['fetch']) is not str or not ID.match(group['fetch'])):
        raise ValueError('fetch must be a remote name such as origin')
    group.setdefault('save_timeout_seconds', 5400)
    group.setdefault('start_timeout_seconds', 300)
    group.setdefault('backups_kept', 3)
    # The players' countdown before a save and stop, restart or handover (seconds, 0-3600).
    group.setdefault('shutdown_warning_seconds', gaia_host.DEFAULT_SHUTDOWN_WARNING_SECONDS)
    gaia_host.check_shutdown_warning(group['shutdown_warning_seconds'])
    # A region that is empty and has saved since its last player moves onto the latest revision
    # at once (RegionHost.update_while_empty); the remote is checked at most this often.
    if type(group.setdefault('update_when_empty', True)) is not bool:
        raise ValueError('update_when_empty must be true or false')
    minutes = group.setdefault('update_check_minutes', DEFAULT_UPDATE_CHECK_MINUTES)
    if type(minutes) is not int or not 1 <= minutes <= 1440:
        raise ValueError('update_check_minutes must be a whole number of minutes, 1-1440')
    # Background updates wait until the newest commit is this old, so a run of merges costs one
    # round of compiles instead of one each (RegionHost.revision_settling). 0: no wait.
    quiet = group.setdefault('update_quiet_minutes',
                             DEFAULT_UPDATE_QUIET_MINUTES if group.get('persistent', True) or regions[0]['kind'] in LONE_KINDS else 0)
    if type(quiet) is not int or not 0 <= quiet <= 1440:
        raise ValueError('update_quiet_minutes must be a whole number of minutes, 0-1440')
    # A saving region also updates with players online, after their warning,
    # once its build has run this long (RegionHost.occupied_update_due). 0: only when empty.
    occupied = group.setdefault('occupied_update_minutes', DEFAULT_OCCUPIED_UPDATE_MINUTES)
    if type(occupied) is not int or not 0 <= occupied <= 10080:
        raise ValueError('occupied_update_minutes must be a whole number of minutes, 0-10080')
    # stage and handover refuse while the region's drive has less than this free: a handover
    # copies the build, writes a whole save and backs it up, and a full drive fails it midway.
    group.setdefault('min_free_disk_mb', DEFAULT_MIN_FREE_DISK_MB)
    if type(group['min_free_disk_mb']) is not int or group['min_free_disk_mb'] < 0:
        raise ValueError('min_free_disk_mb must be a whole number of MB, 0 or more')
    # Linux: run each region's DreamDaemon in its own systemd scope ("user" or "system"),
    # so every world has its own cgroup for memory accounting and can be stopped alone.
    group.setdefault('systemd_scope', '')
    if group['systemd_scope'] not in ('', 'user', 'system'):
        raise ValueError('systemd_scope must be "", "user" or "system"')
    # Sleep settings (gaia_host FREEZE_DEFAULTS) apply to every region of the group.
    for key, default in gaia_host.FREEZE_DEFAULTS.items():
        if key not in group:
            continue
        value = group[key]
        if type(default) is bool or type(value) is bool:
            ok = type(value) is type(default)
        elif isinstance(default, list):
            ok = type(value) is list and all(type(item) is str for item in value)
        elif isinstance(default, str):
            ok = type(value) is str and bool(value)
        elif key == 'doorman_port':
            ok = type(value) is int and 1 <= value <= 65535
        elif key == 'auto_update_interval_minutes':
            ok = type(value) is int and 1 <= value <= 1440
        elif key == 'auto_update_max_defer_minutes':
            ok = type(value) is int and 0 <= value <= 10080
        else:
            ok = type(value) in (int, float) and value >= 0
        if not ok:
            raise ValueError('%s has the wrong type' % key)
    # Player Help ("Ask for help"): one shared service answers in every region's own spool.
    settings = group.get('player_help')
    if settings is not None:
        if type(settings) is not dict or type(settings.get('config')) is not str or not settings['config']:
            raise ValueError('player_help needs a config path')
        # An older "regions" list chose which regions got help; every region does now.
        settings.pop('regions', None)
        games = settings.get('games', {})
        if type(games) is not dict or any(type(path) is not str or not Path(path).is_absolute() for path in games.values()):
            raise ValueError('player_help games must map a game to the absolute path of its checkout')
    # Chat translator: the host service keeps tools/edge-translator running and every
    # region's config gets CHAT_TRANSLATE_URL (code/modules/chat/chat_translate.dm).
    settings = group.get('chat_translator')
    if settings is not None:
        if type(settings) is not dict:
            raise ValueError('chat_translator must be an object')
        port = settings.setdefault('port', TRANSLATOR_PORT)
        if type(port) is not int or not 1024 <= port <= 65535:
            raise ValueError('chat_translator port must be 1024-65535')
        for key in ('node', 'npm', 'edge', 'profile'):
            if key in settings and (type(settings[key]) is not str or not settings[key]):
                raise ValueError('chat_translator %s must be a non-empty string' % key)
        settings.setdefault('node', 'node')
        settings.setdefault('npm', 'npm.cmd' if os.name == 'nt' else 'npm')
    # Daily maintenance (daily_maintenance.py): every region onto one build at a set time of day.
    daily_maintenance.check_settings(group)
    resolve_standby_ports(group)
    group['_path'] = str(Path(path).resolve())
    # While a maintenance run stands, every reader builds the one commit it pinned.
    daily_maintenance.apply_pin(group)
    return group


def listening_ports(group):
    """Every port this group's worlds and helpers listen on, port -> what it is. The doorman
    port is left out: one host service runs one doorman for all its groups."""
    ports = {}
    for region in group['regions']:
        for key, label in (('port', 'game'), ('transfer_port', 'transfer'), ('standby_port', 'standby')):
            if type(region.get(key)) is int:
                ports[region[key]] = '%s %s port' % (region['id'], label)
    if group.get('relay_port'):
        ports[group['relay_port']] = 'relay port'
        ports[group['relay_control_port']] = 'relay control port'
    return ports


def dormant(group):
    """A group whose every region is kept down: the game switch-game left. The host service
    serves none of its worlds, and its ports are free for the game that runs instead."""
    return bool(group['regions']) and all(r.get('keep_down') for r in group['regions'])


def companions(group):
    """The groups one host service serves beside this one: those its also_serve names, or for such
    a group the one in served_by and its others. A file that cannot be read is left out."""
    def read(path):
        try:
            other = json.loads(Path(path).read_text(encoding='utf-8-sig'))
            return check_group(other, path) if isinstance(other, dict) else None
        except (OSError, ValueError):
            return None

    names = lambda value: [p for p in value if type(p) is str] if type(value) is list else []
    paths = names(group.get('also_serve'))
    if type(group.get('served_by')) is str:
        paths.append(group['served_by'])
        paths += names((read(group['served_by']) or {}).get('also_serve'))
    found = {}
    for path in paths:
        key = str(Path(path).resolve())
        if key not in found:
            found[key] = read(path)
    return [other for other in found.values() if other and other['group'] != group.get('group')]


def companion_ports(group):
    """Every port the groups served beside this one use. A dormant one uses none."""
    return {port for other in companions(group) if not dormant(other) for port in listening_ports(other)}


def check_groups_together(groups):
    """Val (2026-12-15): one host may run several games at once (TDM, Persistence and Pocket
    Stronghold side by side), each lobby on its own port. Refuse groups that cannot share
    one host service: the same group id or root, a port two groups both use, or different
    doorman ports (the service runs one doorman). A dormant group's ports are not counted:
    on a one-game host the games take turns on the same public port (Val, 2026-12-16)."""
    by_path = {str(Path(g['_path']).resolve()): g for g in groups if g.get('_path')}

    def effective_doorman(g, seen=None):
        explicit = _explicit_doorman_port(g)
        if explicit is not None:
            return explicit
        served_by = g.get('served_by')
        if isinstance(served_by, str) and served_by:
            parent_key = str(Path(served_by).resolve())
            visited = set(seen or ())
            if g.get('_path'):
                visited.add(str(Path(g['_path']).resolve()))
            if parent_key in by_path and parent_key not in visited:
                return effective_doorman(by_path[parent_key], visited | {parent_key})
        return local_doorman_port(g)

    seen_ids, seen_roots, seen_ports, doormen = {}, {}, {}, set()
    for group in groups:
        name = group['group']
        if name in seen_ids:
            raise ValueError('two group configs are both group %s' % name)
        seen_ids[name] = group
        root = str(Path(group['root']).resolve())
        if root in seen_roots:
            raise ValueError('groups %s and %s share the root %s' % (seen_roots[root], name, root))
        seen_roots[root] = name
        doormen.add(effective_doorman(group))
        if dormant(group):
            continue
        for port, label in listening_ports(group).items():
            if port in seen_ports:
                other, other_label = seen_ports[port]
                raise ValueError('port %d is both group %s %s and group %s %s' % (port, other, other_label, name, label))
            seen_ports[port] = (name, label)
    if len(doormen) > 1:
        raise ValueError('groups served together must use one doorman_port, not %s' % ', '.join(str(p) for p in sorted(doormen)))


def resolve_standby_ports(group):
    """Give every region a standby port no other port of the group uses.

    A handover boots the staged build on this port beside the running world. The default
    is port + 10, the next free port when that one is taken: on a group whose transfer
    ports are port + 10 (the live earth group) the plain default was the region's own
    transfer agent, so every handover was refused as "standby port in use"."""
    regions = group['regions']
    taken = {r['port'] for r in regions} | {r['transfer_port'] for r in regions if r.get('transfer_port')}
    if group.get('relay_port'):
        taken |= {group['relay_port'], group['relay_control_port']}
    taken |= all_doorman_ports(group)
    beside = written_ports(group.get('also_serve') or ())
    for region in regions:
        standby = region.get('standby_port')
        if standby is None:
            continue
        if type(standby) is not int or not 1024 <= standby <= 65535 or standby in taken:
            raise ValueError('region %s standby_port must be a free port from 1024 to 65535 '
                             '(not a region, transfer, relay or doorman port of the group)' % region['id'])
        taken.add(standby)
    for region in regions:
        if region.get('standby_port') is not None:
            continue
        standby = region['port'] + STANDBY_PORT_OFFSET
        while standby in taken or standby in RESERVED_PORTS or standby in beside:
            standby += 1
        if standby > 65535:
            raise ValueError('region %s has no free standby port; set standby_port' % region['id'])
        region['standby_port'] = standby
        taken.add(standby)


def written_ports(paths):
    """The region ports these group files name themselves."""
    ports = set()
    for path in paths:
        try:
            regions = json.loads(Path(path).read_text(encoding='utf-8-sig'))['regions']
            ports |= {r.get(key) for r in regions for key in ('port', 'transfer_port', 'standby_port')}
        except (OSError, ValueError, KeyError, TypeError, AttributeError):
            continue  # reported where the group is loaded
    return ports


def region_dir(group, region_id):
    return Path(group['root']) / region_id


def front_region(group):
    """The region players join first and the bot watches: the relay's gate, else the mainland."""
    return group['gate'] if group.get('relay_port') and group.get('gate') else group['mainland']


def front_dir(group):
    return Path(group['root']) / FRONT_FOLDER


def front_shared(group):
    """True once the group keeps its shared files in <root>/front-door (adopt_front_door)."""
    return (front_dir(group) / 'SQL' / 'admins.txt').is_file()


def shared_file(group, name):
    """SQL/<name> as every region reads it (admins_file() in the
    game): the group's front-door folder once it is adopted, else the front door's own."""
    if front_shared(group):
        return front_dir(group) / 'SQL' / name
    return region_dir(group, front_region(group)) / 'SQL' / name


def front_config_lines(text):
    """The lines of a config.local.txt that link its world to the bot (set or switched off)."""
    return [line for line in text.splitlines() if (config_key(line) or commented_key(line)) in FRONT_CONFIG_KEYS]


def front_sources(group, also=()):
    """Region ids whose folders may hold the front door's files: the front door, then also
    (set-gate names both ends of a move, so a move that is run again still finds them)."""
    known = {r['id'] for r in group['regions']}
    return [region_id for region_id in dict.fromkeys([front_region(group), *also]) if region_id in known]


def front_link_file(group, also=()):
    """The first source overlay's config.local.txt that holds bot link lines, or None."""
    for region_id in front_sources(group, also):
        overlay = next(r for r in group['regions'] if r['id'] == region_id).get('overlay')
        local = Path(overlay) / LOCAL_CONFIG if overlay else None
        try:
            if local and front_config_lines(local.read_text(encoding='utf-8-sig')):
                return local
        except OSError:
            continue
    return None


def plan_front_door(group, also=()):
    """What adopt_front_door would still move: {'files': [names], 'keys': [setting names]}.
    Names only: the values (the webhook key) never leave the files."""
    front = front_dir(group)
    files = [name for name in FRONT_FILES if not (front / 'SQL' / name).exists()]
    local = front_link_file(group, also)
    keys = sorted({config_key(line) or commented_key(line)
                   for line in front_config_lines(local.read_text(encoding='utf-8-sig'))}) if local else []
    return {'files': files, 'keys': keys, 'folder': str(front)}


def adopt_front_door(group, stamp=None, also=()):
    """Move what belongs to the front door, whichever region that is, into <root>/front-door.

    The shared admins file is copied from the current front door's
    SQL folder (worlds find them by the admins file being there), and the bot link lines
    leave its overlay's config.local.txt for front-door/config.local.txt, which
    apply_overlays merges into the front door's config.txt only. Safe to repeat; a file
    that is rewritten keeps a .bak-<stamp> copy. Returns what moved."""
    stamp = stamp or time.strftime('%Y%m%d-%H%M%S', time.gmtime())
    plan, front = plan_front_door(group, also), front_dir(group)
    folders = [region_dir(group, region_id) / 'SQL' for region_id in front_sources(group, also)]
    (front / 'SQL').mkdir(parents=True, exist_ok=True)
    moved = []
    # The admins file last: it is what tells a world the folder is in use.
    for name in sorted(plan['files'], key=lambda name: name == 'admins.txt'):
        source = next((folder / name for folder in folders if (folder / name).is_file()), None)
        if source:
            shutil.copy2(source, front / 'SQL' / name)
        else:
            (front / 'SQL' / name).write_text('', encoding='utf-8')
        moved.append('SQL/' + name)
    if plan['keys']:
        local, target = front_link_file(group, also), front / 'config.local.txt'
        text = local.read_text(encoding='utf-8-sig')
        lines = front_config_lines(text)
        old = target.read_text(encoding='utf-8-sig') if target.exists() else \
            '# Settings of whichever region is the front door (scripts/shard-group/README.md).\n'
        kept = [line for line in old.splitlines() if line not in front_config_lines(old)]
        if target.exists():
            shutil.copy2(target, target.with_name('%s.bak-%s' % (target.name, stamp)))
        shutil.copy2(local, local.with_name('%s.bak-%s' % (local.name, stamp)))
        # The shared file first, so a failure between the two writes leaves the lines in both.
        target.write_text('\n'.join(kept + lines) + '\n', encoding='utf-8')
        local.write_text('\n'.join(line for line in text.splitlines() if line not in lines) + '\n', encoding='utf-8')
        moved.append('config.local.txt')
    return moved


def region_config(group, region):
    """The gaia_host-shaped config one region's host and worker run with."""
    path = region_dir(group, region['id'])
    # Behind the routing relay: the launcher offers only the gate region.
    routed = bool(group.get('relay_port')) and region['id'] != group.get('gate')
    # A routed region is reached only through the relay, and its own port stays closed on
    # the router, so a hub entry for it would point at a port nobody can join.
    public = region.get('public', group['public']) and not routed
    config = {'repository': str(path), 'port': region['port'], 'task': 'region:' + region['id'],
            'compiler': group['compiler'], 'daemon': group['daemon'], 'git': group['git'],
            'state_dir': str(path / 'data' / 'shard-host'), 'public': bool(public),
            'save_timeout_seconds': group['save_timeout_seconds'], 'start_timeout_seconds': group['start_timeout_seconds'],
            'backups_kept': group['backups_kept'], 'min_free_disk_mb': group['min_free_disk_mb'],
            'group_config': group['_path'], 'region': region['id'],
            # A PS13 lobby or Kepler Station never saves; PS13 fortress slots save when the group does.
            'persistent': group['persistent'] and region['kind'] not in ('PS13_LOBBY', 'PS13_ROUND', 'KEPLER_STATION'),
            'game': group.get('game', 'civ13'),
            'lobby_gateway': group['persistent'] and region['kind'] == 'GATEWAY',
            'vehicle_lock_handoffs': (group.get('vehicle_lock_handoffs', False) and group['save_minutes'] > 0
                                      and not region.get('reset_minutes') and region['kind'] not in UNSAVED_KINDS),
            'group': group['group'], 'python': group['python'], 'transfer_port': region.get('transfer_port'),
            'peers': [r['id'] for r in group['regions'] if r['id'] != region['id']],
            'systemd_scope': group.get('systemd_scope', ''),
            'routed': routed,
            'standby_port': region.get('standby_port'),
            '_path': str(path / 'data' / 'shard-host' / 'host.json'),
            # Only a hub-listed (-public) Windows world needs the BYOND pager signed in;
            # Linux DreamDaemon has no byond.exe logon-session pager.
            'start_requires_byond_pager': gaia_host.default_requires_byond_pager(public)}
    for opt_env_key in ('byond_bin', 'ld_library_path'):
        if group.get(opt_env_key):
            config[opt_env_key] = group[opt_env_key]
    for key in gaia_host.FREEZE_DEFAULTS:
        if key in group:
            config[key] = group[key]
    # An empty land across the sea sleeps on disk, not in memory, unless the group says otherwise.
    if region['kind'] == 'EXPEDITION' and 'freeze_cold' not in group:
        config['freeze_cold'] = True
    if is_multi_host(group):
        config['doorman_port'] = local_doorman_port(group)
        config['tunnel_ports'] = sorted(tunnel_ports(group))
    return config


def directory(group):
    """config/shard_region.json for one region: the whole group plus which region this is."""
    if not is_multi_host(group):
        return [{'id': r['id'], 'name': r['name'], 'kind': r['kind'], 'address': '%s:%d' % (group['public_host'], r['port'])}
                for r in group['regions']]
    hosts_map = group.get('hosts') or {}
    entries = []
    for r in group['regions']:
        owner = region_owner(group, r)
        pub = (hosts_map.get(owner) or {}).get('public_host') or group['public_host']
        entry = {
            'id': r['id'],
            'name': r['name'],
            'kind': r['kind'],
            'address': '%s:%d' % (pub, r['port']),
            'internal_address': '127.0.0.1:%d' % r['port'],
        }
        if owner and ID.fullmatch(owner):
            entry['host'] = owner
        entries.append(entry)
    return entries


def selected_map_dme(dme_text, include):
    return select_map_block(dme_text, include, 'civ13.dme')


TRANSFER_TOOLS = Path(__file__).resolve().parents[2] / 'tools' / 'transfer_storage'


def transfer_code():
    """A fingerprint of the transfer helpers' source (agent, coordinator, radio, region).

    A helper keeps the code it started with, so one started before an update never
    learns new routes: the agents and coordinator of Nov 6 had no group OOC and
    dropped every line (Rail Yard, 2026-11-08). supervise() restarts a helper whose
    fingerprint differs from the source on disk."""
    digest = hashlib.sha256()
    for path in sorted(TRANSFER_TOOLS.glob('*.py')):
        digest.update(path.name.encode('utf-8') + b'\0' + path.read_bytes())
    return digest.hexdigest()[:16]


def read_record(path):
    try:
        record = json.loads(Path(path).read_text(encoding='utf-8'))
    except (OSError, ValueError):
        return {}
    return record if type(record) is dict else {}


def write_record(path, **values):
    Path(path).write_text(json.dumps(values, sort_keys=True) + '\n', encoding='utf-8')


def detach(argv, cwd, log, env=None):
    """Start a process that outlives this one, with its output in log (or discarded)."""
    out = open(log, 'ab') if log else subprocess.DEVNULL
    extra = {'env': dict(os.environ, **env)} if env else {}
    try:
        # A hidden console (its own children open no window), outside the starter's job.
        return gaia_host.popen_detached(argv, cwd=cwd, stdin=subprocess.DEVNULL, stdout=out,
                                        stderr=subprocess.STDOUT if log else subprocess.DEVNULL,
                                        start_new_session=os.name != 'nt', close_fds=True, log=log,
                                        **extra).pid
    finally:
        if log:
            out.close()


def _detach_with_env(argv, cwd, log, env):
    if env is None:
        return detach(argv, cwd, log)
    try:
        return detach(argv, cwd, log, env=env)
    except TypeError:
        return detach(argv, cwd, log)


def scoped(argv, config):
    """argv wrapped in its own systemd scope when the group asks for one (Linux only)."""
    kind = config.get('systemd_scope') or ''
    if not kind or os.name == 'nt':
        return argv
    unit = 'civ13-%s-%s' % (config['group'], config['region'])
    wrapper = ['systemd-run', '--scope', '--quiet', '--collect', '--unit', unit]
    if kind == 'user':
        wrapper.insert(1, '--user')
    return wrapper + ['--'] + argv


class RegionPlatform(Platform):
    """Starts DreamDaemon for one region directly instead of a scheduled task."""

    def __init__(self, config):
        self.config = config
        self._listening_ports = config.get('_listening_ports')

    def listening(self, port):
        declared = self.config.get('tunnel_ports') or ()
        if port in declared:
            return False
        up = super().listening(port)
        if not up or not declared:
            return up
        if port in (self.config.get('port'), self.config.get('transfer_port')):
            pids = self.listener_pids(port)
            if pids:
                all_tunnel = True
                for pid in pids:
                    try:
                        ident = process_safety.identity(pid)
                    except (OSError, ValueError, RuntimeError):
                        all_tunnel = False
                        break
                    exe = (ident or {}).get('exe') if isinstance(ident, dict) else None
                    base = str(exe).replace('\\', '/').rsplit('/', 1)[-1].lower() if exe else ''
                    if base not in TUNNEL_IMAGES:
                        all_tunnel = False
                        break
                if all_tunnel:
                    return False
        return True

    def start_task(self, name, dmb=DMB_SLOTS[0]):
        path = Path(self.config['repository'])
        (path / 'logs').mkdir(exist_ok=True)
        # The world must find its agent when it loads, so the agent starts first.
        self.start_agent()
        argv = [self.config['daemon'], dmb, str(self.config['port']), '-trusted', '-close',
                '-public' if self.config['public'] else '-invisible', '-log', 'logs/world.log']
        _detach_with_env(scoped(argv, self.config), path, None, gaia_host.byond_env(self.config, work_dir=path))
        return 0, 'started'

    def start_standby(self, dmb, port):
        """Boot dmb as a standby world on a loopback control port: it loads the map and waits for the
        host to name the save (DM reads -params standby=PORT), hidden from the hub until it is opened.

        The parameter names the standby port: a standby that took over keeps its launch
        parameters, and a reboot on the region's port must come back as the region, not
        as a standby waiting for a move (North America and Jungle, 2026-11-16)."""
        path = Path(self.config['repository'])
        (path / 'logs').mkdir(exist_ok=True)
        self.start_agent()
        # -invisible would keep the world off the BYOND hub for good, even after the handover
        # opens the region's port, so a public region's standby launches -public and stays
        # hidden through world.visibility until then (Gaia, 2026-11-18).
        argv = [self.config['daemon'], dmb, str(port), '-trusted', '-close',
                '-public' if self.config['public'] else '-invisible', '-log', STANDBY_LOG,
                '-params', 'standby=%d' % port]
        return _detach_with_env(scoped(argv, self.config), path, None, gaia_host.byond_env(self.config, work_dir=path))

    def task_ready(self, name):
        return (Path(self.config['repository']) / 'region.dmb').exists()

    def agent_record(self):
        return Path(self.config['state_dir']) / 'agent.json'

    def listener_pids(self, port):
        """Every process listening on the port. Windows let several agents share one
        port (SO_REUSEADDR); Rail Yard had four on 1725, and any of them answered."""
        if os.name == 'nt':
            return sorted({row[3] for row in self.tcp_rows() if row[0] == port and row[2] == 'LISTENING'})
        pid = self.server_pid(port)
        return [pid] if pid else []

    def agent_unresponsive(self, port):
        """True when a recorded agent past the startup grace window stops answering /status.

        Only transport/timeout/refusal failures count; token or HTTP error responses mean
        the server loop is still alive and should not be restarted by supervise."""
        record_path = self.agent_record()
        try:
            age = time.time() - record_path.stat().st_mtime
        except OSError:
            return False
        if age <= TRANSFER_AGENT_STUCK_SECONDS:
            return False
        snapshot = transfer_agent_query(self.config, port)
        return isinstance(snapshot, dict) and snapshot.get('error') == 'the agent did not answer its status request'

    def start_agent(self, refresh=False, start=None):
        """Start this region's transfer agent unless it already listens or was stopped
        on request (transfer-agent-stop writes agent.stopped until transfer-agent-start).

        With refresh, an agent that runs other code than the source on disk (or one this
        host did not start and record, or one stuck past the startup grace window) is
        ended, with any duplicate on its port, and started again. Callers pass refresh
        only while no action or handover runs."""
        port = self.config.get('transfer_port')
        if not port:
            return False
        code = transfer_code()
        with transfer_agent_action_lock(self.config):
            if agent_stop_file(self.config).exists():
                return False
            if self.listening(port):
                record = self.agent_record_now()
                healthy = (record.get('code') == code and self.listener_pids(port) in ([], [record.get('pid')])
                           and record.get('lobby_gateway', False) == bool(self.config.get('lobby_gateway'))
                           and record.get('vehicle_lock_handoffs', False) == bool(self.config.get('vehicle_lock_handoffs')))
                if not refresh or (healthy and not self.agent_unresponsive(port)):
                    return False
                for pid in self.listener_pids(port):
                    try:
                        self.terminate(pid, expect=process_safety.python_expect())
                    except Unverified:
                        return False  # not an agent: never end it; the port stays taken until a person frees it
                if self.listening(port):
                    return False  # the next pass tries again
            path = Path(self.config['repository'])
            argv = [self.config['python'], str(TRANSFER_TOOLS / 'agent.py'), '--db', str(Path(self.config['state_dir']) / 'transfers.sqlite'),
                    '--region', self.config['region'], '--group', self.config['group'], '--port', str(port),
                    '--token-file', str(path / 'config' / 'transfer-token.txt')]
            if self.config.get('lobby_gateway'):
                argv.append('--lobby-gateway')
            argv += ['--shard-config', self.config['group_config']]
            key_handoffs = bool(self.config.get('vehicle_lock_handoffs'))
            if key_handoffs:
                key_store = path / 'data' / 'vehicle_key_service'
                key_store.mkdir(parents=True, exist_ok=True)
                argv += ['--vehicle-lock-root', str(key_store)]
            for peer in self.config['peers']:
                argv += ['--enroll', peer + ':out', '--enroll', peer + ':in']
            Path(self.config['state_dir']).mkdir(parents=True, exist_ok=True)
            log_path = Path(self.config['state_dir']) / 'agent.log'
            _rotate_agent_log(log_path)
            pid = (start or detach)(argv, path, log_path)
            write_record(self.agent_record(), pid=pid, code=code, lobby_gateway=bool(self.config.get('lobby_gateway')),
                         vehicle_lock_handoffs=key_handoffs)
            return True

    def agent_record_now(self):
        return read_record(self.agent_record())


def live_mainland_revision(host):
    """A fresh lifecycle reply must agree with the active, unmodified DMB stamp."""
    lock = host.lock
    if lock.exists() or host.frozen():
        raise MainlandUpdateDeferred('the mainland is not awake and idle; wait for its active build to settle')
    revision = host.built_revision()
    if not HEX40.fullmatch(revision or ''):
        raise MainlandUpdateDeferred('the mainland has no verified active build')
    world = host.world()
    if (not world or world.get('revision') != revision or not world.get('ready') or world.get('restart_hold')
            or world.get('standby') or not isinstance(world.get('session'), str)
            or not gaia_host.HEX32.fullmatch(world['session'])
            or not host.platform.listening(host.config['port']) or lock.exists()
            or host.built_revision() != revision):
        raise MainlandUpdateDeferred('the mainland did not confirm its active build; try again when it is ready')
    return revision


def recorded_mainland_revision(host):
    """The mainland's installed build, read from its build record and DMB stamp alone.

    Offline regions use this when the mainland cannot confirm its build live (it is
    loading, busy, asleep or down): a build record only moves once a handover's new
    world holds the port, so it never names a build the mainland will not run. Two
    equal reads guard against a record being rewritten between them. A world that does
    answer must not report another build than the record (a frozen one is not asked:
    probing it only queues a connection)."""
    first = host.built_revision()
    if not HEX40.fullmatch(first or ''):
        return None
    world = None if host.frozen() else host.world()
    if world and world.get('revision') not in (None, '', first):
        return None
    return first if host.built_revision() == first else None


_BUILD_WORLD_KEYS = ('revision', 'ready', 'restart_hold', 'standby', 'session')


def _project_build_world(world_raw):
    return ({key: world_raw.get(key) for key in _BUILD_WORLD_KEYS}
            if isinstance(world_raw, dict) else None)


def local_build_record(group, region_id, platform=None):
    """Build verification record for a local region (same shape as doorman build_record=1)."""
    (_region, host), = hosts(group, region_id, platform)
    lock_before = host.lock.exists()
    frozen = bool(host.frozen())
    listening = bool(host.platform.listening(host.config['port']))
    built = host.built_revision()
    world_raw = None if frozen else host.world()
    built_again = host.built_revision()
    lock_after = host.lock.exists()
    return {
        'schema': 1, 'ok': True, 'group': group['group'], 'region': region_id,
        'built': built, 'built_again': built_again,
        'lock_held': bool(lock_before or lock_after),
        'frozen': frozen, 'listening': listening,
        'world': _project_build_world(world_raw),
    }


def remote_build_record(group, region, platform=None, ask=None):
    """Query a remote host's doorman over loopback tunnel for its build record; None on any fault."""
    owner = region_owner(group, region)
    entry = (group.get('hosts') or {}).get(owner) if owner else None
    dport = entry.get('doorman_port') if isinstance(entry, dict) else None
    if type(dport) is not int or not (1024 <= dport <= 65535):
        return None
    if ask is None and platform is not None:
        # Bypass RegionPlatform.listening so declared tunnel ports (remote doorman_port) are still probed.
        is_up = Platform.listening(platform, dport) if isinstance(platform, RegionPlatform) else platform.listening(dport)
        if not is_up:
            return None
    query = 'build_record=1&group=%s&region=%s' % (group['group'], region['id'])
    try:
        if ask is None:
            import doorman
            raw = doorman.topic(dport, query, timeout=2)
        else:
            raw = ask(dport, query, timeout=2)
        payload = json.loads(raw) if isinstance(raw, str) else raw
    except (OSError, RuntimeError, ValueError, TypeError):
        return None
    if (not isinstance(payload, dict) or payload.get('ok') is not True
            or payload.get('group') != group['group']
            or payload.get('region') != region['id']):
        return None
    built, built_again = payload.get('built'), payload.get('built_again')
    if built is not None and (not isinstance(built, str) or not HEX40.fullmatch(built)):
        return None
    if built_again is not None and (not isinstance(built_again, str) or not HEX40.fullmatch(built_again)):
        return None
    if (type(payload.get('lock_held')) is not bool
            or type(payload.get('frozen')) is not bool
            or type(payload.get('listening')) is not bool):
        return None
    world_raw = payload.get('world')
    if world_raw is not None and not isinstance(world_raw, dict):
        return None
    return {
        'schema': 1, 'ok': True, 'group': group['group'], 'region': region['id'],
        'built': built, 'built_again': built_again,
        'lock_held': payload['lock_held'], 'frozen': payload['frozen'], 'listening': payload['listening'],
        'world': _project_build_world(world_raw),
    }


def _live_revision_from_record(rec):
    if not rec or rec['lock_held'] or rec['frozen']:
        raise MainlandUpdateDeferred('the mainland is not awake and idle; wait for its active build to settle')
    revision = rec['built']
    if not HEX40.fullmatch(revision or ''):
        raise MainlandUpdateDeferred('the mainland has no verified active build')
    world = rec['world']
    if (not world or world.get('revision') != revision or not world.get('ready') or world.get('restart_hold')
            or world.get('standby') or not isinstance(world.get('session'), str)
            or not gaia_host.HEX32.fullmatch(world['session'])
            or not rec['listening'] or rec['built_again'] != revision):
        raise MainlandUpdateDeferred('the mainland did not confirm its active build; try again when it is ready')
    return revision


def _recorded_revision_from_record(rec):
    if not rec:
        return None
    first = rec['built']
    if not HEX40.fullmatch(first or ''):
        return None
    world = None if rec['frozen'] else rec['world']
    if world and world.get('revision') not in (None, '', first):
        return None
    return first if rec['built_again'] == first else None


def travel_build_refusal(config_path, source, destination, platform=None, ask=None):
    """An authoritative source-agent check before creating any travel escrow."""
    pending = "The regions' builds cannot be verified right now. Try again later."
    try:
        group = load_group(config_path, persist_ports=False)
        by_id = {region['id']: region for region in group['regions']}
        origin, target = by_id[source], by_id[destination]
        if origin['kind'] == 'GATEWAY' or target['kind'] == 'GATEWAY':
            return None  # the gateway is intentionally pinned
        local_platform = platform or Platform()
        targets = [
            (region, None if is_remote_region(group, region) else RegionHost(region_config(group, region), platform))
            for region in (origin, target)
        ]

        def snapshot(item):
            region, host = item
            # A handover rewrites the active build record after port takeover. Never
            # trust either slot while a host operation could be changing custody.
            if host is None:
                rec = remote_build_record(group, region, local_platform, ask=ask)
                if not rec or rec['lock_held'] or not HEX40.fullmatch(rec['built'] or '') or rec['built_again'] != rec['built']:
                    return None
                return rec['built']
            if host.lock.exists():
                return None
            revision = host.built_revision()
            return revision if revision and not host.lock.exists() else None

        before = [snapshot(item) for item in targets]
        if not all(before):
            return pending
        old, new = before
        first_local = next((host for _r, host in targets if host is not None), None)
        run = (first_local.platform if first_local is not None else local_platform).run
        args = [group['git'], 'merge-base', '--is-ancestor']
        # Even equal stamps must name a real commit; --is-ancestor validates both.
        allowed, _ = run(args + [old, new], cwd=group['repository'], timeout=2)
        if allowed == 0 and before == [snapshot(item) for item in targets]:
            return None
        if allowed == 1:
            reverse, _ = run(args + [new, old], cwd=group['repository'], timeout=2)
            if reverse == 0 and before == [snapshot(item) for item in targets]:
                return 'The destination is on an older build. Wait for it to update before travelling.'
    except (OSError, ValueError, KeyError, RuntimeError, Refused, subprocess.SubprocessError):
        pass
    return pending


class RegionHost(Host):
    def __init__(self, config, platform=None):
        super().__init__(config, platform or RegionPlatform(config), script=Path(__file__).resolve())
        self.stage_lock = self.state_dir / 'stage.lock'
        self.stage_file = self.state_dir / 'stage.json'
        self.staged_file = self.state_dir / 'staged.json'
        self.failed_handover_file = self.state_dir / 'failed-handover.json'
        # update-offline: install the build into the stopped region as soon as its stage is ready.
        self.install_marker = self.state_dir / 'install-after-stage'
        self.next_install_attempt = 0.0  # update_while_empty: when to try a refused handover again
        self.unsaved_install = None  # update_unsaved_while_empty: the staged build last restarted onto
        self.update_notice = None  # update_unsaved_while_occupied: the players' countdown under way
        self.declined_update = None  # and the staged build whose countdown an admin called off

    def shutdown_warning(self):
        """The group config's current shutdown_warning_seconds (the launcher's Players' warning),
        read at each action so a change applies without a setup; the region's own config if
        the group config cannot be read; 0 when the operator skipped the countdown."""
        if self.warning_skipped():
            return 0
        try:
            group = load_group(self.config['group_config'])
        except (OSError, ValueError, KeyError):
            return super().shutdown_warning()
        # Players the daily maintenance already counted down get a short reminder only.
        reminder = daily_maintenance.handover_warning(group, self.config['region'])
        return group['shutdown_warning_seconds'] if reminder is None else reminder

    def status(self, observed_world=None):
        report = super().status(observed_world)
        stage = self.read_json(self.stage_file)
        cached = observed_world is not None
        if stage and not self.stage_failure_superseded(stage, observe_only=cached):
            if cached:
                # The regular world watch already checked the build policy. Do not
                # run git or probe the mainland to paint a staging badge every tick.
                seen = self.read_json(self.world_file('host_status.json')) or {}
                at = seen.get('at')
                staged = self.staged_revision()
                built = self.built_revision() if staged else None
                pending = False
                if staged and staged != built:
                    verified = (type(at) is int and 0 <= self.platform.now() - at <= 90
                                and staged == seen.get('staged') and built == seen.get('built'))
                    pending = bool(seen.get('update_pending')) if verified else None
            else:
                pending = self.update_pending()
            report['stage'] = dict(stage, pending=pending)
        report['build'] = self.live_dmb_name()
        if not cached and self.keep_down():
            report['keep_down'] = True  # travellers never start it (group config keep_down)
        operation = report['operation'] or {}
        action = operation.get('action')
        if self.lock.exists() and action in ('handover', 'auto-handover', 'update-handover'):
            if action == 'update-handover':
                # This action can spend hours building first. The handover records its port when it begins.
                port = operation.get('standby_port')
            else:
                port = self.config['standby_port'] if cached else self.standby_port()
            if type(port) is int:
                report['standby'] = {'port': port, 'listening': self.platform.listening(port)}
        return report

    def work(self, action, operation):
        if action == 'fresh-world':
            return fresh_world.work(self, operation)
        if action == 'stage':
            return self.stage_work(operation)
        return super().work(action, operation)

    # -- staged builds -----------------------------------------------------------
    # stage builds the group revision in <root>/.staging/<id>, a second worktree, at
    # low priority while the region keeps running. The build is installed (two file
    # copies instead of a compile) by the next update of that revision: the host
    # service runs it as a restart once the world is empty and saved, or into a
    # sleeping world, which wakes on the new build.
    def stage_dir(self):
        return self.repo.parent / '.staging' / self.config['region']

    def staged_output_dir(self, record=None):
        record = record if record is not None else self.read_json(self.staged_file) or {}
        if record.get('layout') == 'shared':
            return self.stage_dir().parent / '.artifacts' / self.config['region']
        return self.stage_dir()

    def stage_record(self, **values):
        state = self.read_json(self.stage_file) or {}
        state.update(values, updated=int(self.platform.now()))
        self.write_json(self.stage_file, state)

    def stale_stage_lock(self):
        """(why, operation) when the stage lock is held by nobody, else None (no lock, or its
        worker runs)."""
        try:
            operation = self.stage_lock.read_text().strip()
            held_since = self.stage_lock.stat().st_mtime
        except OSError:
            return None
        if self.booted_since(held_since):
            return 'the machine restarted', operation
        stage = self.read_json(self.stage_file) or {}
        worker = stage.get('worker')
        if operation and stage.get('operation') == operation and isinstance(worker, dict) and type(worker.get('pid')) is int:
            # Before the age check: a stage that waited hours for its compile slot still runs.
            alive = getattr(self.platform, 'worker_alive', None)
            return ('its worker ended', operation) if alive and not alive(worker['pid'], worker.get('started')) else None
        if time.time() - held_since > STAGE_LOCK_HOURS * 3600:
            return 'it ran for more than %d hours' % STAGE_LOCK_HOURS, operation
        if not operation or stage.get('operation') != operation:
            return None  # being taken right now
        if stage.get('phase') == 'accepted' and time.time() - held_since > gaia_host.WORKER_START_SECONDS:
            return 'its worker never started', operation
        return None

    def stage_running(self):
        """Whether a stage holds its lock. A stage whose worker is gone (the machine restarted
        or the worker was ended mid-build) used to keep "a build is already being staged" for
        STAGE_LOCK_HOURS, and Save, update and restart waited on it; the stage is recorded as
        failed and its lock released, so the next one builds. As Host.busy: the record is
        settled while the stale lock still keeps a new stage out, and only then is the lock
        taken away, if it is still that one."""
        if not self.stage_lock.exists():
            return False
        stale = self.stale_stage_lock()
        if not stale:
            return True
        reason, operation = stale
        try:
            stage = self.read_json(self.stage_file) or {}
            if stage.get('operation') == operation and stage.get('phase') not in ('ready', 'current', 'failed'):
                self.stage_record(phase='failed', error='the build was interrupted (%s) and did not finish' % reason)
            gaia_host.remove_file(self.urgent_marker())
        except OSError:
            return True  # not settled: the lock stays, and the next look tries again
        if not gaia_host.release_lock(self.stage_lock, operation):
            return self.stage_lock.exists()
        print('stale stage lock removed for %s (%s)' % (self.config['region'], reason), file=sys.stderr, flush=True)  # as Host.busy
        return False

    def stage_failure_superseded(self, stage, observe_only=False):
        """A failed stage is out of date once the region has a newer, intact build.

        stage.json is only written by a stage, so without this a failure (such as the
        compile.lock sharing violation fixed in #4701) stayed on the region's status line
        through every later update, kill and unlock, as if something still held its files.
        """
        if stage.get('phase') != 'failed' or (self.stage_lock.exists() if observe_only else self.stage_running()) or not self.built_revision():
            return False
        try:
            return self.build_file().stat().st_mtime_ns > self.stage_file.stat().st_mtime_ns
        except OSError:
            return False

    def clear_failed_stage(self):
        """Forget a failed stage record unless a stage is running; True when one was removed."""
        stage = self.read_json(self.stage_file)
        if not stage or stage.get('phase') != 'failed' or self.stage_running():
            return False
        gaia_host.remove_file(self.stage_file)
        return True

    def unlock(self, force=False):
        answer = super().unlock(force)
        if self.clear_failed_stage():
            answer['stage_cleared'] = True
        return answer

    def running_stage_operation(self):
        """The operation id of the stage holding the lock, so a caller who joins it can follow it."""
        try:
            return self.stage_lock.read_text().strip() or None
        except OSError:
            return (self.read_json(self.stage_file) or {}).get('operation')

    # -- diagnose and heal (DESIGN.md sec. 4.2; the manager calls these) -----------------
    # Every heal recomputes its own guard here and never trusts the caller; a finding that is
    # not provably safe is reported with one operator step instead (repo AGENTS.md boundary).
    EMPTY_LOCK_SECONDS = 120

    def read_lock_info(self, path):
        """{'token', 'pid', 'started', 'age'} for a lock file, or None when there is none.
        Takes the gaia_host lock format (JSON with token and pid, slice S1) and the older
        plain token / plain pid files."""
        path = Path(path)
        try:
            text = path.read_text(encoding='utf-8').strip()
            age = time.time() - path.stat().st_mtime
        except FileNotFoundError:
            return None
        except (OSError, ValueError):
            text, age = '', None
        info = None
        reader = getattr(gaia_host, 'read_lock', None)
        if reader is not None:
            try:
                parsed = reader(path)
            except (OSError, ValueError, TypeError):
                parsed = None
            if parsed is not None:
                get = parsed.get if isinstance(parsed, dict) else lambda key, default=None: getattr(parsed, key, default)
                info = {'token': get('token') or '', 'pid': get('pid'), 'started': get('pid_started')}
                if get('legacy') and text.isdigit():  # a plain pid file (group slots): its holder
                    info = None
        if info is None:
            try:
                value = json.loads(text) if text.startswith('{') else None
            except ValueError:
                value = None
            if isinstance(value, dict):
                info = {'token': str(value.get('token') or ''), 'pid': value.get('pid'), 'started': value.get('pid_started')}
            elif text.isdigit():
                info = {'token': '', 'pid': int(text), 'started': None}
            else:
                info = {'token': text, 'pid': None, 'started': None}
        if type(info.get('pid')) is not int:
            info['pid'] = None
        info['age'] = age
        return info

    def lock_holder_dead(self, pid, started=None):
        """True when the holder pid is proven gone, False when it runs, None when unknown."""
        if pid is None:
            return None
        worker_alive = getattr(self.platform, 'worker_alive', None)
        try:
            alive = worker_alive(pid, started) if worker_alive is not None else self.platform.alive(pid)
        except (OSError, ValueError, TypeError):
            return None
        return None if alive is None else not alive

    def stage_worker_running(self):
        """True/False for the stage worker recorded in stage.json, None when none is recorded."""
        worker = (self.read_json(self.stage_file) or {}).get('worker')
        if not isinstance(worker, dict) or type(worker.get('pid')) is not int:
            return None
        dead = self.lock_holder_dead(worker['pid'], worker.get('started'))
        return None if dead is None else not dead

    def group_slot_path(self, name):
        return self.repo.parent / '.staging' / name

    def worktree_in_use(self, path):
        """True when some process has its working directory inside path, False when none
        does, None when this machine cannot tell (Windows: no cwd query without WMI)."""
        probe = getattr(self.platform, 'processes_in', None)
        if probe is not None:
            found = probe(path)
            return None if found is None else bool(found)
        if os.name == 'nt' or not os.path.isdir('/proc'):
            return None
        root = os.path.realpath(path)
        try:
            names = os.listdir('/proc')
        except OSError:
            return None
        for name in names:
            if not name.isdigit():
                continue
            try:
                cwd = os.path.realpath(os.readlink('/proc/%s/cwd' % name))
            except OSError:
                continue
            if cwd == root or cwd.startswith(root + os.sep):
                return True
        return False

    def finding(self, finding_id, klass, detail, evidence=None, heal=None, step=None):
        return {'id': finding_id, 'region': self.config['region'], 'class': klass, 'detail': detail,
                'evidence': evidence or {}, 'heal': heal, 'step': step}

    def check_stage_lock(self):
        """L5: stage.lock whose token is empty or matches no stage record, past the claim time,
        with no stage worker running."""
        info = self.read_lock_info(self.stage_lock)
        if info is None:
            return None
        stage = self.read_json(self.stage_file) or {}
        if info['token'] and stage.get('operation') == info['token']:
            return None  # an owned stage; stage_running settles a dead worker on its own
        evidence = {'token': info['token'], 'stage_operation': stage.get('operation'), 'age_s': info['age']}
        if info['age'] is None or info['age'] <= self.EMPTY_LOCK_SECONDS:
            return None  # being taken right now
        if info['pid'] is not None and self.lock_holder_dead(info['pid'], info['started']) is False:
            return None
        if self.stage_worker_running():
            return self.finding('L5', 'escalate', 'stage.lock matches no stage record but a stage worker still runs',
                                evidence, step='Wait for the stage worker to end, then Unlock the region')
        return self.finding('L5', 'safe', 'stage.lock is empty or matches no stage, and no stage worker runs', evidence,
                            heal='L5')

    def check_group_slots(self):
        """L6: a group slot (compile.lock, handover.lock) whose holder is gone or reused."""
        found = []
        for name in ('compile.lock', 'handover.lock'):
            lock = self.group_slot_path(name)
            info = self.read_lock_info(lock)
            if info is None:
                continue
            evidence = {'slot': name, 'pid': info['pid'], 'age_s': info['age']}
            if info['pid'] is None:
                if info['age'] is not None and info['age'] > self.EMPTY_LOCK_SECONDS:
                    found.append(self.finding('L6', 'bounded_retry', '%s is empty past its claim time' % name, evidence,
                                              heal='L6'))
                continue
            dead = self.lock_holder_dead(info['pid'], info['started'])
            reused = dead is False and self.slot_from_before_boot(lock)
            if dead is False and not reused:
                continue  # held by a live process: busy, not stuck
            if reused:
                # S1: the clock alone never frees a lock. A live pid whose lock predates boot
                # may be a reused pid or the real holder; only an operator can tell.
                found.append(self.finding('L6', 'escalate', '%s holder pid %s is running but the lock predates the machine restart' % (name, info['pid']),
                                          evidence, step='Confirm pid %s is not the holder, then Unlock' % info['pid']))
            elif name == 'handover.lock' and dead is not True:
                found.append(self.finding('L6', 'escalate', 'handover.lock holder pid %s may still be running' % info['pid'],
                                          evidence, step='Confirm pid %s is not a handover, then Unlock' % info['pid']))
            elif dead is None:
                found.append(self.finding('L6', 'escalate', '%s holder pid %s cannot be checked' % (name, info['pid']),
                                          evidence, step='Confirm pid %s is gone, then Unlock' % info['pid']))
            else:
                found.append(self.finding('L6', 'bounded_retry', '%s holder pid %s is gone%s' % (
                    name, info['pid'], ' (taken before the machine restarted)' if reused else ''), evidence, heal='L6'))
        return found

    def check_install_marker(self):
        """L7: an install-after-stage marker with no stage running would install a later,
        unrelated stage."""
        if not self.install_marker.exists() or self.stage_lock.exists():
            return None
        # The asleep-update path writes the marker just before request_stage takes stage.lock,
        # so a fresh marker may belong to a live request: only an old one is provably orphaned.
        try:
            age = time.time() - self.install_marker.stat().st_mtime
        except OSError:
            return None
        if age < INSTALL_MARKER_MIN_AGE:
            return self.finding('L7', 'bounded_retry', 'install-after-stage marker is fresh; a stage may be starting',
                                {'age_seconds': int(age)}, step='Wait; check again after %d s' % INSTALL_MARKER_MIN_AGE)
        return self.finding('L7', 'safe', 'install-after-stage marker left without a stage', heal='L7')

    def index_locks(self):
        paths = [self.repo]
        shared = self.repo.parent / '.staging' / 'compile'
        if shared.exists():
            paths.append(shared)
        locks = []
        for path in paths:
            lock = worktree_index_lock(path)
            if lock is not None and lock.exists():
                locks.append((path, lock))
        return locks

    def check_index_locks(self):
        """L9: a git index.lock in this region's worktree or the shared compile tree."""
        found = []
        for path, lock in self.index_locks():
            try:
                age = time.time() - lock.stat().st_mtime
            except OSError:
                continue
            found.append(self.finding('L9', 'bounded_retry', 'git index.lock in %s' % path,
                                      {'lock': str(lock), 'age_s': age}, heal='L9',
                                      step='Wait for git in %s to end; it is cleared after %d s' % (path, STALE_INDEX_LOCK_SECONDS)))
        return found

    def check_failed_stage(self):
        """V7: a failed stage record kept on the status line."""
        stage = self.read_json(self.stage_file) or {}
        if stage.get('phase') != 'failed' or self.stage_lock.exists():
            return None
        evidence = {'error': stage.get('error')}
        if not self.built_revision():
            return self.finding('V7', 'escalate', 'the stage failed and the installed build is not intact', evidence,
                                step='Read the stage error, then run Build update')
        return self.finding('V7', 'safe', 'a failed stage record is left beside an intact build', evidence, heal='V7')

    def group_findings(self):
        found = []
        for check in (self.check_stage_lock, self.check_install_marker, self.check_failed_stage):
            one = check()
            if one:
                found.append(one)
        return found + self.check_group_slots() + self.check_index_locks()

    def take_compile_slot_now(self):
        """The compile slot without waiting, or None when someone holds it."""
        lock = self.group_slot_path('compile.lock')
        lock.parent.mkdir(parents=True, exist_ok=True)
        try:
            descriptor = os.open(lock, os.O_CREAT | os.O_EXCL | os.O_WRONLY)
        except OSError:
            return None
        with os.fdopen(descriptor, 'w') as handle:
            handle.write(str(os.getpid()))
        return lock

    def group_heal(self, finding_id):
        """Heal one shard_group finding after recomputing its guard: {'ok', 'healed', 'refused'?, 'finding'}."""
        def refused(reason):
            return {'ok': True, 'healed': False, 'refused': reason, 'finding': finding_id}

        def healed(**extra):
            return dict({'ok': True, 'healed': True, 'finding': finding_id}, **extra)
        local = getattr(gaia_host, 'state_dir_local', None)
        if local is not None and finding_id in ('L5', 'L6', 'L7', 'L9'):
            try:
                if local(self.state_dir) is False:
                    return refused('the state folder is not on a local disk (L10)')
            except (OSError, TypeError, ValueError):
                return refused('cannot tell whether the state folder is local (L10)')
        if finding_id == 'L5':
            now = self.check_stage_lock()
            if not now or now['class'] != 'safe':
                return refused(now['step'] if now else 'no stale stage lock now')
            info = self.read_lock_info(self.stage_lock)
            raw = self.stage_lock.read_text(encoding='utf-8').strip() if info else ''
            if not info or not gaia_host.release_lock(self.stage_lock, raw):
                return refused('the stage lock changed while it was checked')
            gaia_host.remove_file(self.urgent_marker(), quiet=True)
            return healed()
        if finding_id == 'L6':
            done = []
            for one in self.check_group_slots():
                if one['heal'] != 'L6':
                    continue
                lock = self.group_slot_path(one['evidence']['slot'])
                try:
                    raw = lock.read_text(encoding='utf-8').strip()
                except OSError:
                    continue
                if (self.read_lock_info(lock) or {}).get('pid') == one['evidence']['pid'] and gaia_host.release_lock(lock, raw):
                    done.append(one['evidence']['slot'])
            if not done:
                return refused('no group slot is provably free now')
            return healed(released=done)
        if finding_id == 'L7':
            now = self.check_install_marker()
            if not now or now['class'] != 'safe':
                return refused(now['step'] if now else 'no orphaned install marker now')
            gaia_host.remove_file(self.install_marker)
            return healed()
        if finding_id == 'L9':
            locks = self.index_locks()
            if not locks:
                return refused('no index.lock now')
            slot = self.take_compile_slot_now()
            if slot is None:
                return refused('another region holds the compile slot; wait for it or for the index.lock age rule')
            try:
                cleared = []
                for path, lock in locks:
                    if self.worktree_in_use(path) is not False:
                        return refused('a process may still run git in %s; wait for the index.lock age rule' % path)
                    lock.unlink(missing_ok=True)
                    cleared.append(str(lock))
                return healed(cleared=cleared)
            finally:
                gaia_host.remove_file(slot, quiet=True)
        if finding_id == 'V7':
            now = self.check_failed_stage()
            if not now or now['class'] != 'safe':
                return refused(now['step'] if now else 'no failed stage now')
            if not self.clear_failed_stage():
                return refused('a stage started meanwhile')
            return healed()
        return refused('%s is not healed by shard_group' % finding_id)

    def request_stage(self, urgent=False):
        """Build the latest revision beside the running world. urgent: a person is waiting on
        it (Save, update and restart, the in-game button, Build update), so it takes the group's
        next compile ahead of the host service's background stages; a stage already queued in
        the background is moved up the same way."""
        if not (self.repo / '.git').exists():
            raise Refused('the region is not set up; run setup first')
        self.check_disk('staging checks out and compiles a whole build')
        self.state_dir.mkdir(parents=True, exist_ok=True)
        self.stage_running()  # releases a lock whose worker is gone
        try:
            descriptor = os.open(self.stage_lock, os.O_CREAT | os.O_EXCL | os.O_WRONLY)
        except FileExistsError:
            if urgent:
                self.mark_stage_urgent()
            raise Refused('a build is already being staged')
        operation = secrets.token_hex(16)
        try:
            with os.fdopen(descriptor, 'w') as handle:
                handle.write(operation)
            self.write_json(self.stage_file, {'operation': operation, 'phase': 'accepted', 'error': None,
                                              'updated': int(self.platform.now())})
        except OSError:
            # The caller still owns the lock because the worker has yet to be requested.
            gaia_host.remove_file(self.urgent_marker(), quiet=True)
            gaia_host.remove_file(self.stage_lock, quiet=True)
            raise
        if urgent:
            self.mark_stage_urgent()
        self.platform.detach([sys.executable, '-I', '-B', str(self.script), '--config', self.config['_path'],
                              '--worker', 'stage', operation])
        return {'accepted': True, 'action': 'stage', 'operation': operation}

    def staged_revision(self):
        """The revision of the ready staged build, or None (none, or its files changed since)."""
        record = self.read_json(self.staged_file)
        if not record or not HEX40.match(str(record.get('revision'))):
            return None
        try:
            folder = self.staged_output_dir(record)
            names = STAGED_OUTPUTS if record.get('layout') == 'shared' else STAGED_OUTPUTS[:1]
            for name in names:
                stat = (folder / name).stat()
                if record.get(name.rsplit('.', 1)[1]) != [stat.st_size, stat.st_mtime_ns]:
                    return None
        except OSError:
            return None
        return record['revision']

    def update_pending(self):
        staged = self.staged_revision()
        if not staged or staged == self.built_revision():
            return False
        try:
            group = load_group(self.config['group_config'], persist_ports=False)
            self.require_mainland_update_ready(group, staged)
        except (MainlandUpdateDeferred, OSError, ValueError, KeyError):
            return False
        pin = daily_maintenance.active_pin_record({'root': self.repo.parent})
        matching_mainland = bool(pin and pin.get('mode') == 'match-mainland')
        if matching_mainland and staged != pin['revision']:
            return False  # an unrelated staged request must not move a region away from this exact match
        built = self.built_revision()
        if staged == built:
            return False
        if built is None:
            return not matching_mainland  # the match cannot prove that an unverified build is older
        # Never go back: a build updated by hand past the staged one leaves it unused.
        code, _ = self.platform.run([self.config['git'], 'merge-base', '--is-ancestor', built, staged],
                                    cwd=self.repo, timeout=60)
        return code == 0

    @contextlib.contextmanager
    def compile_slot(self, wait_seconds=7200):
        """One staged compile per group at a time, so a deploy never compiles every region at once.
        A background stage lets a person's stage of another region go first."""
        group = load_group(self.config['group_config'])
        def yield_to_urgent():
            if not self.urgent_marker().exists() and self.urgent_stage_waiting(group):
                return 'waiting for a requested build of another region'
        with self.group_slot('compile.lock', 'compile', self.stage_record, wait_seconds, yield_to=yield_to_urgent):
            yield

    # Val (2026-11-18): Save, update and restart sat a long time before anything happened. The
    # host service stages every region on each master commit, one compile at a time (about two
    # to three minutes each), so the region a person was updating queued behind up to a dozen
    # background builds. A stage a person waits on now marks itself in .staging/urgent, and
    # background stages wait while one is queued.
    def urgent_dir(self):
        return self.repo.parent / '.staging' / 'urgent'

    def urgent_marker(self):
        return self.urgent_dir() / self.config['region']

    def mark_stage_urgent(self):
        marker = self.urgent_marker()
        try:
            marker.parent.mkdir(parents=True, exist_ok=True)
            marker.write_text(str(self.stage_lock), encoding='utf-8')
        except OSError:
            pass  # only the order of the queue depends on it

    def urgent_stage_waiting(self, group):
        """Whether another region has a stage a person is waiting on. A marker whose stage has
        ended (its stage.lock is gone) is stale and removed."""
        try:
            entries = list(self.urgent_dir().iterdir())
        except OSError:
            return False
        waiting = False
        tier = self.compile_tier(group, self.config['region'])
        for entry in entries:
            if entry.name == self.config['region']:
                continue
            try:
                lock = Path(entry.read_text(encoding='utf-8').strip())
            except OSError:
                continue  # being written or removed right now
            if lock.name == 'stage.lock' and lock.exists():
                waiting |= self.compile_tier(group, entry.name) == tier
                continue
            try:
                entry.unlink()
            except OSError:
                pass
        return waiting

    @contextlib.contextmanager
    def handover_slot(self, wait_seconds=7200):
        """One handover per group at a time: two Gaias loading at once would not fit in memory."""
        with self.group_slot('handover.lock', 'handover', self.record, wait_seconds):
            yield

    # Val (2026-12-28): regions update in the order gateway, mainland (Gaia), Atlantic Ocean, then
    # outward by their link distance from the mainland over the world links table. The tutorial,
    # which has no links, follows the mainland's own neighbours. A region the table does not join
    # to the mainland follows every reachable one, land before sea before the specialty worlds.
    # daily_maintenance.py hands them over in this order too.
    MAINLAND_COMPILE_TIER = 2
    UNREACHED_COMPILE_TIER = 100

    @staticmethod
    def compile_tier(group, region_id, links=None):
        kind = next((r['kind'] for r in group['regions'] if r['id'] == region_id), None)
        mainland = group['mainland']
        if kind == 'GATEWAY':
            return 0
        tier = RegionHost.MAINLAND_COMPILE_TIER
        if region_id in (mainland, group.get('start_region')):
            return tier
        if kind == 'TUTORIAL':
            return tier + 2
        distance = link_distances(mainland, world_neighbours() if links is None else links).get(region_id)
        if distance:
            return tier + distance + (distance > 1)
        base = RegionHost.UNREACHED_COMPILE_TIER
        if kind in ('SURFACE', 'UNDERGROUND'):
            return base + 1
        if kind == 'OCEANIC':
            return base + 2
        return base + 3  # expedition, orbital, rail yard, battle and other specialty worlds

    def has_compile_priority(self, group=None):
        """The mainland and the gateway: the worlds every other region depends on."""
        group = group if group is not None else load_group(self.config['group_config'])
        return (self.compile_tier(group, self.config['region']) in (0, self.MAINLAND_COMPILE_TIER)
                and (self.config['region'] == group['mainland'] or self.is_gateway()))

    def higher_compile_waiting(self, directory, tier):
        for marker in directory.glob('*.json'):
            waiter = self.read_json(marker)
            if not waiter:
                continue  # a Windows sharing violation is retried on the next poll
            pid, started, other_tier = waiter.get('pid'), waiter.get('started'), waiter.get('tier')
            if type(pid) is not int or pid <= 0 or type(started) is not int or type(other_tier) is not int:
                continue
            worker_alive = getattr(self.platform, 'worker_alive', None)
            alive = worker_alive(pid, started) if worker_alive else (pid == os.getpid() or self.platform.alive(pid))
            if not alive or self.booted_since(started):
                gaia_host.remove_file(marker, quiet=True)
            elif 0 <= other_tier < tier:
                return True
        return False

    @contextlib.contextmanager
    def group_slot(self, name, what, record, wait_seconds, yield_to=None):
        # Every compiler goes through this gate, including stopped-world updates and
        # battle map rotations. Handover uses its own lock and is unchanged.
        marker = None
        if name == 'compile.lock':
            group = load_group(self.config['group_config'])
            tier = self.compile_tier(group, self.config['region'])
            directory = self.repo.parent / '.staging' / 'compile-queue'
            directory.mkdir(parents=True, exist_ok=True)
            marker = directory / (secrets.token_hex(16) + '.json')
            write_json_atomic(marker, {'pid': os.getpid(), 'started': int(time.time()), 'tier': tier})
            if tier == 0:
                yield_to = None  # the gateway, which every player enters through, yields to nobody
            else:
                # The mainland yields only to a compile ahead of it in the access order, never to another region's requested build.
                ordinary_yield = yield_to if tier > self.MAINLAND_COMPILE_TIER else None
                def priority_first():
                    if self.higher_compile_waiting(directory, tier):
                        return 'waiting for a higher-priority region compile'
                    return ordinary_yield() if ordinary_yield else None
                yield_to = priority_first
        try:
            with self.take_group_slot(name, what, record, wait_seconds, yield_to):
                if marker is not None:
                    gaia_host.remove_file(marker, quiet=True)
                yield
        finally:
            if marker is not None:
                gaia_host.remove_file(marker, quiet=True)

    @contextlib.contextmanager
    def take_group_slot(self, name, what, record, wait_seconds, yield_to=None):
        """Hold one of the group's slots (a lock file in .staging). yield_to: while it returns
        a phase string this waiter lets others take the slot first; yielding to eligible
        stages does not count against wait_seconds."""
        lock = self.repo.parent / '.staging' / name
        lock.parent.mkdir(parents=True, exist_ok=True)
        deadline = self.platform.now() + wait_seconds
        empty_since = None
        while True:
            if yield_to is not None and (waiting := yield_to()):
                record(phase=waiting)
                self.platform.sleep(10)
                deadline = max(deadline, self.platform.now() + wait_seconds)
                continue
            try:
                descriptor = os.open(lock, os.O_CREAT | os.O_EXCL | os.O_WRONLY)
            except PermissionError:
                # Windows: the lock is being deleted by its holder right now.
                if self.platform.now() > deadline:
                    raise RuntimeError('another region kept the %s slot busy too long' % what)
                self.platform.sleep(1)
                continue
            except FileExistsError:
                holder = self.slot_holder(lock)
                if holder is None:
                    continue  # released while we looked
                if holder:
                    empty_since = None
                    stale = not self.platform.alive(holder) or self.slot_from_before_boot(lock)
                else:
                    # The holder writes its pid just after creating the file (and Windows
                    # refuses reading a file another process has open), so an empty lock
                    # is only stale once it stays empty longer than a claim takes.
                    if empty_since is None:
                        empty_since = self.platform.now()
                    stale = self.platform.now() - empty_since >= self.SLOT_CLAIM_SECONDS
                if stale:
                    try:
                        lock.unlink(missing_ok=True)
                        continue
                    except PermissionError:
                        # Windows: another region has it open (it is creating or
                        # releasing it right now), so it is not stale after all.
                        pass
                if self.platform.now() > deadline:
                    raise RuntimeError('another region kept the %s slot busy too long' % what)
                record(phase='waiting for another region\'s %s' % what)
                self.platform.sleep(10)
                continue
            with os.fdopen(descriptor, 'w') as handle:
                handle.write(str(os.getpid()))
            try:
                # A priority waiter may have arrived since the pre-claim check.
                if yield_to is None or not (waiting := yield_to()):
                    yield
                    return
            finally:
                for _ in range(10):
                    try:
                        lock.unlink(missing_ok=True)
                        break
                    except PermissionError:  # Windows: another region is reading it
                        self.platform.sleep(1)
            record(phase=waiting)
            self.platform.sleep(10)
            deadline = self.platform.now() + wait_seconds

    SLOT_CLAIM_SECONDS = 60

    def slot_from_before_boot(self, lock):
        """A slot taken before the machine last started: its holder is gone, whatever process
        has its pid now (waiters sat out the whole wait on a reused pid)."""
        try:
            return self.booted_since(lock.stat().st_mtime)
        except OSError:
            return False

    def slot_holder(self, lock):
        """The pid written in a group slot lock: 0 when it is empty or unreadable,
        None when it is gone."""
        try:
            return int(lock.read_text(encoding='utf-8').strip() or 0)
        except FileNotFoundError:
            return None
        except (OSError, ValueError):
            return 0

    @staticmethod
    def _group_asset_pack_sig(group):
        if not group.get('asset_pack_out_dir'):
            return None
        import asset_packs
        return asset_packs.publication_signature(
            group.get('asset_pack_out_dir'),
            base_url=group.get('asset_pack_base_url'),
            config_path=group.get('asset_pack_config', asset_packs.DEFAULT_CONFIG_REL),
            manifest_dest=group.get('asset_pack_manifest_dest', asset_packs.DEFAULT_MANIFEST_DEST_REL),
            r2_config=group.get('asset_pack_r2'),
            default_game=default_r2_game_slug(group),
        )

    def _staged_asset_pack_matches(self, group):
        expected = self._group_asset_pack_sig(group)
        if expected is None:
            return True
        record = self.read_json(self.staged_file) or {}
        return record.get('asset_pack_sig') == expected

    def stage_work(self, operation):
        try:
            if self.stage_lock.read_text().strip() != operation:
                return
        except OSError:
            return
        ready = False
        try:
            self.stage_record(phase='checking for updates', error=None, install=None,
                              worker={'pid': os.getpid(), 'started': int(time.time())})
            latest = self.latest_revision()
            if not HEX40.match(latest):
                raise RuntimeError('could not read the latest revision')
            if self.built_revision() == latest:
                self.stage_record(phase='current', revision=latest)
                return
            group = load_group(self.config['group_config'])
            if self.staged_revision() == latest and self._staged_asset_pack_matches(group):
                self.stage_record(phase='ready', revision=latest)
                ready = True
                return
            region = next(r for r in group['regions'] if r['id'] == self.config['region'])
            path = self.stage_dir()
            with self.compile_slot():
                # The slot can take a while to come round, and master often moves meanwhile
                # (deploy.bat pulls before it stages, so a stage the host service queued earlier
                # would otherwise build the revision of its queueing and hand over onto that).
                # Build what the group revision names now; this reads the local refs only.
                group = load_group(self.config['group_config'], persist_ports=False)
                if self.bounded_by_mainland(group):
                    newest = self.configured_revision(group)
                    self.require_forward_update(group, newest)
                else:
                    try:
                        newest = self.git_text(['rev-parse', group['revision']], group['repository'])
                    except RuntimeError:
                        newest = latest
                if HEX40.match(newest or '') and newest != latest:
                    latest = newest
                    if self.built_revision() == latest:
                        self.stage_record(phase='current', revision=latest)
                        return
                    if self.staged_revision() == latest and self._staged_asset_pack_matches(group):
                        self.stage_record(phase='ready', revision=latest)
                        ready = True
                        return
                shared = shared_compiles(group)
                taken = ready_shared_build(group, region, latest)
                if taken:
                    path = taken
                elif shared:
                    path = shared_compile_tree(group, latest, self.platform, self.config['git'])
                elif not (path / '.git').exists():
                    if path.exists() and any(path.iterdir()):
                        raise RuntimeError('%s exists and is not a staging worktree' % path)
                    path.parent.mkdir(parents=True, exist_ok=True)
                    code, out = self.platform.run([self.config['git'], 'worktree', 'add', '--detach', str(path), latest],
                                                  cwd=group['repository'], timeout=600)
                    if code != 0:
                        raise RuntimeError('staging worktree failed: ' + out.strip()[-300:])
                self.stage_record(phase='preparing', revision=latest)
                if not shared:
                    gaia_host.remove_file(self.staged_file)
                lands = None
                if not taken:
                    prepare_tree(group, region, path, latest, self.platform, self.config['git'])
                    lands = prepare_shared_build(group, region, path)
                    if game_profile(group).get('prebuild'):
                        self.stage_record(phase='building %s' % ' and '.join(game_profile(group)['prebuild']))
                        prebuild_tree(group, path, self.platform)
                    self.stage_record(phase='compiling')
                    before = dmb_mtime(path / 'region.dmb')
                    code, out = gaia_host.run_with_env(
                        self.platform.run,
                        [self.config['compiler'], 'region.dme'],
                        env=gaia_host.byond_env(self.config, work_dir=path),
                        cwd=path,
                        timeout=1800,
                        low_priority=True,
                    )
                    if not compile_succeeded(code, out, path / 'region.dmb', before):
                        raise RuntimeError('compile failed: ' + out.strip()[-300:])
                artifact = {'revision': latest, 'staged_at': int(self.platform.now())}
                if shared:
                    self.require_mainland_update_ready(group, latest)
                    artifact['layout'] = 'shared'
                    folder = self.staged_output_dir(artifact)
                    gaia_host.remove_file(self.staged_file)
                    publish_compile_outputs(path, folder)
                    copy_prebuilt(group, path, folder)
                    for name in STAGED_OUTPUTS:
                        stat = (folder / name).stat()
                        artifact[name.rsplit('.', 1)[1]] = [stat.st_size, stat.st_mtime_ns]
                else:
                    stat = (path / 'region.dmb').stat()
                    artifact['dmb'] = [stat.st_size, stat.st_mtime_ns]
                pack_out_dir = group.get('asset_pack_out_dir')
                pack_sig = self._group_asset_pack_sig(group)
                staged_manifest = self.staged_output_dir(artifact) / 'assets_manifest.json'
                taken_build = (self.read_json(taken / 'build.json') or {}) if taken else {}
                if taken and pack_out_dir and (taken / staged_manifest.name).is_file() and taken_build.get('asset_pack_sig') == pack_sig:
                    shutil.copy2(taken / staged_manifest.name, staged_manifest)
                    artifact['assets_manifest'] = staged_manifest.name
                    artifact['asset_pack_sig'] = pack_sig
                elif pack_out_dir:
                    pack_tree = path
                    if taken:
                        pack_tree = shared_compile_tree(group, latest, self.platform, self.config['git']) if shared else self.stage_dir()
                        prepare_tree(group, region, pack_tree, latest, self.platform, self.config['git'])
                    self.stage_record(phase='packing assets')
                    import asset_packs
                    out_root = Path(pack_out_dir)
                    if not out_root.is_absolute():
                        out_root = (Path(group['repository']).resolve() / out_root).resolve()
                    try:
                        asset_packs.build_and_sync_packs(
                            pack_tree,
                            out_root,
                            base_url=group.get('asset_pack_base_url'),
                            config_path=group.get('asset_pack_config', asset_packs.DEFAULT_CONFIG_REL),
                            manifest_dest=staged_manifest,
                            run=self.platform.run,
                            r2_config=group.get('asset_pack_r2'),
                            default_game=default_r2_game_slug(group),
                        )
                    except asset_packs.AssetPackError as error:
                        raise RuntimeError('asset packing failed: %s' % error) from error
                    artifact['assets_manifest'] = staged_manifest.name
                    artifact['asset_pack_sig'] = pack_sig
                    if taken and (taken / 'build.json').is_file():
                        shutil.copy2(staged_manifest, taken / staged_manifest.name)
                        write_json_atomic(taken / 'build.json', dict(taken_build, asset_pack_sig=pack_sig))
                if lands:
                    finish_shared_build(group, path, latest, lands, staged_manifest if pack_out_dir else None, asset_pack_sig=pack_sig)
                self.write_json(self.staged_file, artifact)
            self.stage_record(phase='ready', revision=latest)
            ready = True
        except Exception as error:  # stage.json is the only place a detached worker can report
            self.stage_record(phase='failed', error=str(error)[:500],
                              retryable=isinstance(error, (MainlandUpdateDeferred, source_modules.ModulesUnavailable)))
        finally:
            install = self.install_marker.exists()
            gaia_host.remove_file(self.install_marker)
            self.urgent_marker().unlink(missing_ok=True)
            gaia_host.remove_file(self.stage_lock)
            if install and ready:
                self.install_after_stage()

    # -- updating an empty region -------------------------------------------------
    # Val (2026-11-13): once the last player leaves and the world has saved, a region with an
    # update waiting shuts down, takes the new build and starts again. The update is built
    # beside the running world first (stage), so a failed build never takes it down and a
    # player who joins meanwhile is never kicked: the restart waits until it is empty again.
    def update_settings(self):
        """(update_when_empty, update_check_minutes) from the group config, read at each check
        so the launcher's toggle applies without a setup or a host service restart."""
        try:
            group = load_group(self.config['group_config'])
            if group.get('auto_update'):
                interval = (group['auto_update_interval_minutes']
                            if 'auto_update_interval_minutes' in group else group['update_check_minutes'])
                return True, interval
            return group['update_when_empty'], group['update_check_minutes']
        except (OSError, ValueError, KeyError):
            return False, DEFAULT_UPDATE_CHECK_MINUTES

    def update_when_empty(self):
        return self.update_settings()[0]

    def region_kind(self, group=None):
        """This region's configured kind, or None."""
        if group is None:
            try:
                group = load_group(self.config['group_config'])
            except (OSError, ValueError, KeyError):
                return None
        return next((r['kind'] for r in group['regions'] if r['id'] == self.config['region']), None)

    def is_gateway(self):
        return self.region_kind() == 'GATEWAY'

    def always_up(self):
        return self.region_kind() in ALWAYS_UP_KINDS

    def may_sleep(self):
        # The gateway is every player's way in and the group's hub entry: a frozen world
        # stops answering the hub and holds each join until it thaws, so it never sleeps.
        if self.is_gateway():
            return False
        if not self.always_up() and not self.protects_mainland_uptime():
            return True
        # When a group explicitly enables freeze_cold (e.g. a 24 GB multi-game host running all
        # 10 games on demand), idle worlds sleep on disk at 0 MB RAM once empty.
        try:
            group = load_group(self.config['group_config'])
        except (OSError, ValueError, KeyError):
            return False
        if group.get('freeze_cold') is not True:
            return False
        kind = self.region_kind(group)
        if kind == 'PS13_LOBBY':
            for peer_region, peer_host in hosts(group, platform=self.platform):
                if peer_region['kind'] == 'PS13_FORT' and (
                        peer_host.lock.exists()
                        or (not peer_host.frozen() and peer_host.platform.listening(peer_region['port']))):
                    return False
        elif kind == 'BARRACKS':
            for peer_region, peer_host in hosts(group, platform=self.platform):
                if peer_region['kind'] == 'BATTLE' and not peer_host.frozen() and peer_host.platform.listening(peer_region['port']):
                    if ((peer_host.world() or {}).get('clients') or 0) > 0:
                        return False
        return True

    def protects_mainland_uptime(self):
        try:
            return load_group(self.config['group_config'])['mainland'] == self.config['region']
        except (OSError, ValueError, KeyError):
            return True  # a missing policy must not turn an automatic update into a restart

    def ocean_update_blockers(self, group, revision, ask=None):
        """Required coastal land builds not confirmed to include this ocean revision."""
        region_id = self.config['region']
        region = next((r for r in group['regions'] if r['id'] == region_id), None)
        if not region or region['kind'] != 'OCEANIC':
            return []
        if not isinstance(revision, str) or not HEX40.fullmatch(revision):
            return ['unknown candidate build']
        if self.built_revision() == revision:
            return []
        if group.get('unpinned_revision') and group['revision'] == revision:
            # A maintenance run takes every land to this commit within minutes, the oceans in their
            # own turn: the Atlantic follows Gaia (Val, 2026-12-28). Until a coast has its turn, the
            # travel check keeps ships off it.
            return []
        try:
            links = world_neighbours()
        except (OSError, TypeError, ValueError, AttributeError):
            links = {}
        if not links:
            return ['world links unavailable']
        borders = links.get(region_id, ())
        # world_neighbours includes both edge crossings and islands inside oceans.
        # Only configured playable surface lands participate; not ocean-to-ocean
        # links, the gateway, tutorial, TDM worlds or unconfigured map entries.
        coastal_lands = sorted(r['id'] for r in group['regions']
                               if r['kind'] == 'SURFACE' and r['id'] in borders)
        blockers = []
        for name in coastal_lands:
            peer_region = next(r for r in group['regions'] if r['id'] == name)
            if is_remote_region(group, peer_region):
                rec = remote_build_record(group, peer_region, self.platform, ask=ask)
                if rec is None or rec['lock_held']:
                    blockers.append(name)
                    continue
                if not rec['frozen'] and not rec['listening']:
                    continue  # cold or stopped: it is brought current before it next runs
                try:
                    active = rec['built']
                    reached = bool(active and active == revision and rec['built_again'] == active)
                    if active and not reached:
                        code, _ = self.platform.run([group['git'], 'merge-base', '--is-ancestor', revision, active],
                                                    cwd=group['repository'], timeout=10)
                        reached = code == 0
                        if reached:
                            rec2 = remote_build_record(group, peer_region, self.platform, ask=ask)
                            reached = bool(rec2 and not rec2['lock_held'] and rec2['built'] == active
                                           and rec2['built_again'] == active)
                except (OSError, RuntimeError, subprocess.SubprocessError):
                    reached = False
                if not reached:
                    blockers.append(name)
                continue
            _region, peer = hosts(group, name, self.platform)[0]
            if peer.lock.exists():
                blockers.append(name)
                continue
            if not peer.frozen() and not peer.platform.listening(peer.config['port']):
                continue  # cold or stopped: it is brought current before it next runs
            try:
                active = peer.built_revision()
                reached = active == revision
                if active and not reached:
                    code, _ = self.platform.run([group['git'], 'merge-base', '--is-ancestor', revision, active],
                                                cwd=group['repository'], timeout=10)
                    reached = code == 0
                # The active slot may have changed while ancestry was checked.
                reached = reached and not peer.lock.exists() and peer.built_revision() == active
            except (OSError, RuntimeError, subprocess.SubprocessError):
                reached = False
            # A staged artifact or HEAD alone must never release this dependency.
            if not reached:
                blockers.append(name)
        return blockers

    def require_ocean_update_ready(self, group, revision):
        blockers = self.ocean_update_blockers(group, revision)
        if blockers:
            raise OceanUpdateDeferred('ocean update waiting for coastal land builds: ' + ', '.join(blockers))

    def bounded_by_mainland(self, group):
        """Whether this region builds the authority's installed build instead of the group revision."""
        authority = version_authority(group)
        return bool(authority) and self.config['region'] != authority

    def mainland_ancestor(self, group, older, newer):
        cache = group.get('_check_cache')
        key = ('ancestor', older, newer)
        if cache is not None and key in cache:
            return cache[key]
        try:
            code, _ = self.platform.run([group['git'], 'merge-base', '--is-ancestor', older, newer],
                                        cwd=group['repository'], timeout=10)
            ok = code == 0
        except (OSError, RuntimeError, subprocess.SubprocessError):
            ok = False
        if cache is not None:
            cache[key] = ok
        return ok

    def offline(self):
        """Not serving players: stopped, cold or asleep. Such a region's build can be
        updated without the mainland answering; the build is checked again when it
        wakes or hands over (Val, 2026-11-29: Rail Yard and the other offline regions
        failed to update while Gaia was still loading after the 516.1693 cutover)."""
        return bool(self.frozen() or not self.platform.listening(self.config['port']))

    def current_mainland_revision(self, group, ask=None):
        """The authority's installed build: the build this region may run."""
        cache = group.get('_check_cache') if ask is None else None
        if cache is not None:
            authority = version_authority(group)
            offline_flag = False if (gateway_authority(group) or not group['persistent']) else self.offline()
            key = ('mainland_rev', authority, offline_flag)
            if key in cache:
                ok, value = cache[key]
                if ok:
                    return value
                raise MainlandUpdateDeferred(value)
            try:
                rev = self._resolve_mainland_revision(group, ask=None, offline_override=offline_flag)
            except MainlandUpdateDeferred as delay:
                cache[key] = (False, str(delay))
                raise
            cache[key] = (True, rev)
            return rev
        return self._resolve_mainland_revision(group, ask=ask)

    def _resolve_mainland_revision(self, group, ask=None, offline_override=None):
        authority = version_authority(group)
        authority_region = next((r for r in group['regions'] if r['id'] == authority), None)
        if authority_region is not None and is_remote_region(group, authority_region):
            rec = remote_build_record(group, authority_region, self.platform, ask=ask)
            if gateway_authority(group) or not group['persistent']:
                label = authority_label(group)
                if rec is not None and rec['lock_held']:
                    raise MainlandUpdateDeferred('%s is updating; wait for its build to settle' % label.capitalize())
                revision = _recorded_revision_from_record(rec)
                if not revision or not self.mainland_ancestor(group, revision, revision):
                    raise MainlandUpdateDeferred('%s has no verified installed build' % label.capitalize())
                return revision
            try:
                revision = _live_revision_from_record(rec)
            except MainlandUpdateDeferred:
                is_offline = self.offline() if offline_override is None else offline_override
                revision = _recorded_revision_from_record(rec) if is_offline else None
                if not revision:
                    raise
            if not self.mainland_ancestor(group, revision, revision):
                raise MainlandUpdateDeferred('the running mainland build is not available in the local repository')
            return revision
        _region, mainland = hosts(group, authority, self.platform)[0]
        if gateway_authority(group) or not group['persistent']:
            # The gateway restarts in place and holds no game state, so its build record is
            # the authority as soon as its world runs it (the Barracks likewise in old TDM groups).
            label = authority_label(group)
            if mainland.lock.exists():
                raise MainlandUpdateDeferred('%s is updating; wait for its build to settle' % label.capitalize())
            revision = recorded_mainland_revision(mainland)
            if (not revision or mainland.lock.exists()
                    or not self.mainland_ancestor(group, revision, revision)):
                raise MainlandUpdateDeferred('%s has no verified installed build' % label.capitalize())
            return revision
        try:
            revision = live_mainland_revision(mainland)
        except MainlandUpdateDeferred:
            # A running region keeps waiting for the live answer before it hands over;
            # an offline one follows the mainland's installed build instead.
            is_offline = self.offline() if offline_override is None else offline_override
            revision = recorded_mainland_revision(mainland) if is_offline else None
            if not revision:
                raise
        if not self.mainland_ancestor(group, revision, revision):
            raise MainlandUpdateDeferred('the running mainland build is not available in the local repository')
        return revision

    def require_mainland_update_ready(self, group, revision):
        if self.bounded_by_mainland(group):
            cap = self.current_mainland_revision(group)
            if gateway_authority(group):
                if revision != cap:
                    raise MainlandUpdateDeferred('the candidate must match the gateway build')
            elif group.get('compile_source_region'):
                pinned = (group.get('revision') if group['persistent'] and group.get('unpinned_revision')
                          and self.region_kind(group) != 'GATEWAY' else cap)
                if revision != pinned:
                    raise MainlandUpdateDeferred('the candidate must match the approved %s build' % authority_label(group))
            if not HEX40.fullmatch(revision or '') or not self.mainland_ancestor(group, revision, cap):
                raise MainlandUpdateDeferred('update waiting for the mainland: the candidate is not on its running build history')

    def require_loaded_build_still_wanted(self, group, revision, ask=None):
        """The last check before a loaded standby takes over. The candidate was the gateway's
        build when this handover began. Gaia's load takes about eight minutes and the gateway
        restarts onto a new build in seconds, so asking for the same build again threw away every
        handover while master kept moving (2026-12-21). A gateway that only moved forward lets
        the loaded world take over; the region stages the gateway's newer build next."""
        if not self.bounded_by_mainland(group) or not gateway_authority(group):
            self.require_mainland_update_ready(group, revision)
            return
        authority = version_authority(group)
        authority_region = next((r for r in group['regions'] if r['id'] == authority), None)
        if authority_region is not None and is_remote_region(group, authority_region):
            rec = remote_build_record(group, authority_region, self.platform, ask=ask)
            built = rec['built'] if rec and rec['built_again'] == rec['built'] else None
            if not HEX40.fullmatch(built or '') or not self.mainland_ancestor(group, revision, built):
                raise MainlandUpdateDeferred('the gateway no longer runs this build or a newer one')
            return
        _region, gateway = hosts(group, authority, self.platform)[0]
        built = gateway.built_revision()  # its lock may be held: it is taking the newer build
        if not HEX40.fullmatch(built or '') or not self.mainland_ancestor(group, revision, built):
            raise MainlandUpdateDeferred('the gateway no longer runs this build or a newer one')

    def require_forward_update(self, group, revision):
        if self.bounded_by_mainland(group):
            installed = self.built_revision()
            if installed and installed != revision and not self.mainland_ancestor(group, installed, revision):
                raise MainlandUpdateDeferred('the installed build is newer than or diverges from the mainland; it will not be downgraded')

    def configured_revision(self, group):
        if self.bounded_by_mainland(group):
            cap = self.current_mainland_revision(group)
            if (gateway_authority(group) or not group['persistent'] or not group.get('unpinned_revision')
                    or self.region_kind(group) == 'GATEWAY'):
                return cap
            # An exact maintenance/Match Gaia target may become an ancestor if
            # the mainland advances during the run; do not substitute a different build.
            pinned = group['revision']
            if not HEX40.fullmatch(pinned or '') or not self.mainland_ancestor(group, pinned, cap):
                raise MainlandUpdateDeferred('update waiting for the mainland to finish installing the maintenance build')
            return pinned
        ref = (group.get('unpinned_revision') or group['revision']) if self.region_kind(group) == 'GATEWAY' else group['revision']
        code, out = self.platform.run([self.config['git'], 'rev-parse', ref],
                                      cwd=group['repository'], timeout=60)
        revision = out.strip().splitlines()[-1] if code == 0 and out.strip() else ''
        if not HEX40.fullmatch(revision or ''):
            raise RuntimeError('could not resolve the group revision')
        return revision

    def require_offline_install_ready(self):
        """Do not evict a sleeper for a candidate the offline worker cannot install."""
        group = load_group(self.config['group_config'], persist_ports=False)
        if self.bounded_by_mainland(group):
            revision = self.configured_revision(group)
            self.require_forward_update(group, revision)
            if self.staged_revision() != revision:
                raise MainlandUpdateDeferred('the staged build is not the current mainland update target')
        elif self.region_kind() == 'OCEANIC':
            try:
                revision = self.configured_revision(group)
            except (OSError, ValueError, RuntimeError, subprocess.SubprocessError) as error:
                raise OceanUpdateDeferred('ocean update waiting for a readable candidate build') from error
        else:
            return
        self.require_ocean_update_ready(group, revision)

    def automatic_start_action(self):
        # The gateway is every player's way in: a watchdog start brings it back on the build it
        # has instead of compiling first; updates reach it by its empty-world restart.
        # An ocean's cold, travel and crash starts also keep its verified build;
        # installing a new ocean revision is separate from waking it.
        if (self.protects_mainland_uptime() or self.always_up()
                or (self.region_kind() == 'OCEANIC' and self.built_revision())):
            return 'start-current'
        return super().automatic_start_action()

    def keep_down(self):
        """The region's keep_down in the group config (read at each check): a person kept it
        down on purpose, so a traveller bound for it is turned back instead of starting it."""
        try:
            group = load_group(self.config['group_config'])
        except (OSError, ValueError, KeyError):
            return True  # an unreadable policy must not start a world
        return next((bool(r.get('keep_down')) for r in group['regions'] if r['id'] == self.config['region']), True)

    def readiness(self):
        """How this region takes part in keeping lands ready (doorman.Doorman.keep_ready), or None
        when it does not: the group turned it off, or the region is not in the world links table.
        exempt: never put in cold storage and always kept ready (the mainland, the always-up kinds
        and the oceans around the mainland)."""
        try:
            group = load_group(self.config['group_config'])
        except (OSError, ValueError, KeyError):
            return None
        if not group.get('ready_neighbours', True):
            return None
        region_id = self.config['region']
        region = next((r for r in group['regions'] if r['id'] == region_id), None)
        links = world_neighbours()
        if region is None or region_id not in links:
            return None
        ids = {r['id'] for r in group['regions']}
        mainland = group['mainland']
        exempt = False if group.get('freeze_cold') is True else (
            region_id == mainland or region['kind'] in ALWAYS_UP_KINDS
            or (region['kind'] == 'OCEANIC' and mainland in links.get(region_id, ()))
        )
        return {'group': group['group'], 'region': region_id, 'neighbours': sorted(links[region_id] & ids),
                'exempt': exempt, 'cold_after_minutes': group.get('cold_after_minutes', 15)}

    def travel_start_refusal(self):
        if not (self.repo / '.git').exists():
            return 'not set up'
        if fresh_world.pending(self).exists():
            return 'fresh-world archive needs recovery'
        if self.is_gateway():
            return 'the gateway is started by the host service only'
        return super().travel_start_refusal()

    def idle_update_action(self):
        try:
            self.require_offline_install_ready()
        except (MainlandUpdateDeferred, OceanUpdateDeferred):
            return None
        if not self.protects_mainland_uptime():
            return super().idle_update_action()
        try:
            return ('auto-handover' if load_group(self.config['group_config'])['persistent']
                    and not self.failed_staged_handover() else None)
        except (OSError, ValueError, KeyError):
            return None

    def install_staged_while_down(self):
        if self.protects_mainland_uptime() and not (self.config.get('freeze_cold') and (self.cold() or self.frozen())):
            return False
        if self.update_pending():
            try:
                self.require_offline_install_ready()
            except (MainlandUpdateDeferred, OceanUpdateDeferred):
                return False
        return super().install_staged_while_down()

    def failed_staged_handover(self):
        last = self.read_state()
        staged = self.staged_revision()
        rejected = self.read_json(self.failed_handover_file) or {}
        return bool(staged and (rejected.get('revision') == staged or
                    (last.get('action') in ('handover', 'auto-handover', 'update-handover') and last.get('phase') == 'failed'
                     and not last.get('retryable') and last.get('revision') == staged)))

    def ps13_update_while_empty(self, group, now):
        """An empty PS13 world with an update ready saves, stops and starts on it (update-handover's
        PS13 steps), unless the daily maintenance holds empty updates for its own countdown."""
        if daily_maintenance.holds_empty_updates(_THIS, group, now):
            return None
        try:
            self.log(dict(self.request('update-handover'), reason='installing the update while the world is empty'))
        except Refused as refusal:
            self.next_install_attempt = now + self.update_settings()[1] * 60
            self.log({'empty_update_refused': str(refusal)})
            return None
        return 30

    # Val (2026-12-22): every merge started a round of about 15 compiles, and merges came faster
    # than a round finished, so the PC compiled all night.
    def revision_settling(self, revision):
        """Whether revision is too new for a background build (update_quiet_minutes). Only the
        region that follows the group revision waits; the others follow its installed build.
        A commit whose time cannot be read does not wait."""
        try:
            group = load_group(self.config['group_config'])
            quiet = group['update_quiet_minutes'] * 60
            if not quiet or self.bounded_by_mainland(group):
                return False
            code, out = self.platform.run([self.config['git'], 'show', '-s', '--format=%ct', revision],
                                          cwd=group['repository'], timeout=60)
            age = self.platform.now() - int(out.strip())
        except (OSError, ValueError, KeyError, RuntimeError, subprocess.SubprocessError):
            return False
        return code == 0 and -300 <= age < quiet  # -300: the committer's clock may run a little ahead

    def stage_if_behind(self):
        """Stage the latest revision when the region's build is behind it; at most once per
        update_check_minutes (each check fetches). True when a stage was started."""
        now = self.platform.now()
        if now < self.next_update_check or self.stage_running():
            return False
        self.next_update_check = now + self.update_settings()[1] * 60
        try:
            latest = self.latest_revision()
        except (Refused, RuntimeError, OSError) as error:
            self.log({'update_check_failed': str(error)[:300]})
            return False
        if not HEX40.match(latest or '') or latest == self.built_revision() or latest == self.staged_revision():
            return False
        if self.revision_settling(latest):
            self.log({'update_waiting': 'new commits are still arriving', 'revision': latest})
            return False
        stage = self.read_json(self.stage_file) or {}
        if stage.get('phase') == 'failed' and stage.get('revision') == latest and not stage.get('retryable'):
            return False  # that build already failed; a new commit or a Build update tries again
        free = self.platform.free_memory_mb()
        if free is not None and free < self.config['cold_start_min_free_mb']:
            self.log({'update_waiting': 'only %d MB of memory is free' % free, 'revision': latest})
            return False
        try:
            self.log(dict(self.request_stage(), reason='update available', revision=latest))
        except Refused as refusal:
            self.log({'update_stage_refused': str(refusal)})
            return False
        return True

    def update_while_empty(self):
        """An awake region that is empty and saved: hand over to a ready update, or build the
        latest revision beside it. The next wait, or None to carry on towards sleep.

        Unattended updates always hand over rather than restart: the save is backed up, then
        the new build loads it beside the running world, and only a load that succeeds takes
        the region's port. A save the new code cannot read (such as a timer it no longer
        knows) fails that load and the old world plays on, so no unattended update can leave
        a region down on a broken load."""
        try:
            group = load_group(self.config['group_config'])
            if not group['persistent']:
                # A TDM world in pregame reports no round yet, which reads as saving; it has
                # no save to hand over (update_unsaved_while_empty covers these groups).
                return None
        except (OSError, ValueError, KeyError):
            return None
        if self.update_pending():
            now = self.platform.now()
            if now < self.next_install_attempt:
                return None
            if self.config.get('game') == 'ps13':
                return self.ps13_update_while_empty(group, now)
            if self.failed_staged_handover():
                return None  # this build already failed to take over (its load or save failed); a person looks
            held = daily_maintenance.holds_empty_updates(_THIS, group, now)
            if held:
                return None  # maintenance installs it with its own countdown, whoever joins
            try:
                self.require_ocean_update_ready(group, self.staged_revision())
                self.log(dict(self.request('auto-handover'), reason='installing the update while the world is empty'))
            except Refused as refusal:
                # Low memory, a busy world, ...: try again after the next check interval, never
                # by a plain restart, which would load the save on the new build unchecked.
                self.next_install_attempt = now + self.update_settings()[1] * 60
                self.log({'empty_handover_refused': str(refusal)})
                return None
            return 30
        if self.stage_running():
            return 30  # an update is building: restart onto it once it is ready, rather than sleep
        return 30 if self.stage_if_behind() else None

    def occupied_defer_minutes(self, group):
        if group.get('auto_update') and 'auto_update_max_defer_minutes' in group:
            return group['auto_update_max_defer_minutes']
        return group['occupied_update_minutes']

    def auto_update_defer_expired(self, group, now=None):
        """True when auto_update is on and a staged update has waited auto_update_max_defer_minutes."""
        if not group.get('auto_update') or not self.update_pending():
            return False
        minutes = self.occupied_defer_minutes(group)
        if not minutes:
            return False
        staged_at = (self.read_json(self.staged_file) or {}).get('staged_at')
        current = self.platform.now() if now is None else now
        return type(staged_at) is not int or current - staged_at >= minutes * 60

    # Val (2026-12-28): "Mainland should be allowed to handover to a new host even with players
    # online"; 2026-12-29, of every region: "servers don't wait to be emptied before updating".
    def occupied_update_due(self, group):
        """Whether this region may hand over with players online now: any region of a saving
        group that hands over, when players get a warning and its build has run for occupied_update_minutes.
        Merges come many times a day, and each handover makes everyone reconnect."""
        return bool(group['persistent']) and not self.always_up() and self.occupied_wait_over(group)

    def occupied_wait_over(self, group):
        """Whether the group lets this region update with players online, and its build has run
        for occupied_update_minutes (or auto_update_max_defer_minutes since staging)."""
        minutes = self.occupied_defer_minutes(group)
        enabled = bool(group.get('auto_update') or group['update_when_empty'])
        if not minutes or not enabled or not self.shutdown_warning():
            return False
        if group.get('auto_update'):
            return self.auto_update_defer_expired(group)
        installed = (self.read_json(self.build_file()) or {}).get('installed')
        return type(installed) is not int or self.platform.now() - installed >= minutes * 60

    def update_while_occupied(self):
        """A saving region with players online: hand over to a ready update, or build the latest
        revision beside it. Players are warned, saved with the world and reconnected; the old
        world plays on when the new build cannot load the save."""
        try:
            group = load_group(self.config['group_config'])
        except (OSError, ValueError, KeyError):
            return
        now = self.platform.now()
        if daily_maintenance.holds_empty_updates(_THIS, group, now):
            return
        if group.get('auto_update') and not self.update_pending():
            if not self.stage_running():
                self.stage_if_behind()
            return
        if now < self.next_install_attempt or not self.occupied_update_due(group):
            return
        if not self.update_pending():
            if not self.stage_running():
                self.stage_if_behind()
            return
        if self.failed_staged_handover():
            return  # this build already failed to take over; a person looks
        # Whatever comes of it, the next try waits for a check interval.
        self.next_install_attempt = now + self.update_settings()[1] * 60
        try:
            self.require_ocean_update_ready(group, self.staged_revision())
            # A PS13 world has no standby: it warns its players, saves, stops and starts on the update.
            action = 'update-handover' if self.config.get('game') == 'ps13' else 'auto-handover'
            self.log(dict(self.request(action), reason='installing the update with players online'))
        except Refused as refusal:
            self.log({'occupied_handover_refused': str(refusal)})

    # Val (2026-11-18): civ13.com's TDM servers update between rounds whenever they can. The
    # battle world takes the update with its next map at the end of each round
    # (battle_mapswap.py); a world that never saves and is empty (the barracks while everyone
    # is in the battle) has no save to load, so it restarts onto an update built beside it.
    def update_unsaved_while_empty(self):
        """An awake, empty region of a group that does not save (TDM): restart onto a ready
        update, or build the latest revision beside it. The next wait, or None.
        The gateway and the tutorial of a saving group take this path too (Val, 2026-12-06)."""
        try:
            group = load_group(self.config['group_config'])
        except (OSError, ValueError):
            return None
        region = self.restarting_region(group)
        if not region:
            return None  # saving groups hand over instead; a battle updates when its round ends
        if not shared_compiles(group) and not self.battle_moved_on(group):
            # Val (2026-11-18): a restart per merge pinged Discord every few minutes. The
            # barracks follows the battle instead: once per round, after the battle took an update.
            return None
        if self.update_pending():
            now = self.platform.now()
            if now < self.next_install_attempt or self.battle_ending(group):
                return None
            staged = self.staged_revision()
            last = self.read_state()
            if (self.unsaved_install == staged and last.get('action') == 'restart'
                    and last.get('phase') == 'failed'):
                return None  # this build already failed to start; a person looks
            try:
                if region['kind'] == 'OCEANIC':
                    self.require_ocean_update_ready(group, self.configured_revision(group))
                self.log(dict(self.request('restart'), reason='installing the update while the world is empty'))
            except Refused as refusal:
                self.next_install_attempt = now + self.update_settings()[1] * 60
                self.log({'empty_restart_refused': str(refusal)})
                return None
            self.unsaved_install = staged
            return 30
        if self.stage_running():
            return 30
        return 30 if self.stage_if_behind() else None

    def between_rounds(self, world):
        try:
            group = load_group(self.config['group_config'])
        except (OSError, ValueError):
            return False
        region = self.restarting_region(group)
        if not region or region['kind'] not in ROUND_KINDS:
            return False
        # A build older than the status' gamestate says nothing: one that has run for hours and
        # still is not ready is no longer starting, so it waits in its lobby.
        return world['gamestate'] in BETWEEN_ROUNDS if 'gamestate' in world else self.occupied_wait_over(group)

    def restarting_region(self, group):
        """This region's entry when it takes updates by a restart on its own port, else None."""
        region = next((r for r in group['regions'] if r['id'] == self.config['region']), None)
        always_up = bool(region) and region['kind'] in ALWAYS_UP_KINDS
        if not region:
            return None
        if region['kind'] == 'BATTLE':
            if group.get('auto_update') and (not self.platform.listening(self.config['port'])
                                             or ((self.world() or {}).get('clients') or 0) == 0):
                return region
            return None
        if ((group['persistent'] and not always_up)
                or (self.protects_mainland_uptime() and region['kind'] not in LONE_KINDS
                    and not (group.get('auto_update') and region['kind'] == 'BARRACKS'))):
            return None
        return region

    # Val (2026-12-29): "servers don't wait to be emptied before updating"; of the worlds that
    # cannot hand over: warn their players, then restart, a round server at the end of its round.
    def update_unsaved_while_occupied(self, world):
        """The same with players online, at most every occupied_update_minutes: the world counts
        down for them (planned_notice), then restarts onto the update built beside it. The watch
        loop keeps the countdown, so it is never held up. The next wait."""
        try:
            group = load_group(self.config['group_config'])
        except (OSError, ValueError):
            return 30
        now, staged = self.platform.now(), self.staged_revision()
        notice, self.update_notice = self.update_notice, None
        if notice and notice['session'] == world.get('session') and notice['revision'] == staged:
            left = notice['ends'] - now
            if left > 2 and world.get('shutdown_in') is None and not notice.get('local_timer'):
                self.declined_update = staged  # an admin called it off: this build waits until the world is empty
                self.log({'update_called_off': 'an admin called the restart off in the game', 'revision': staged})
                return 30
            if left > 0:
                self.update_notice = notice
                return min(30, max(1, left))
            return self.restart_with_players(group, now, staged)
        region = self.restarting_region(group)
        if not region or daily_maintenance.holds_empty_updates(_THIS, group, now):
            return 30
        if group.get('auto_update') and not self.update_pending():
            if not self.stage_running():
                self.stage_if_behind()
            return 30
        if (now < self.next_install_attempt or not self.occupied_wait_over(group)
                or (not shared_compiles(group) and not self.battle_moved_on(group))):
            return 30
        if not self.update_pending():
            if not self.stage_running():
                self.stage_if_behind()
            return 30
        last = self.read_state()
        if (staged == self.declined_update or self.battle_ending(group)
                or (self.unsaved_install == staged and last.get('action') == 'restart' and last.get('phase') == 'failed')):
            return 30
        seconds = self.shutdown_warning()
        defer_expired = self.auto_update_defer_expired(group, now)
        if region['kind'] in ROUND_KINDS:
            if world.get('gamestate') not in BETWEEN_ROUNDS and not defer_expired:
                return 10  # looks often: a finished round reboots within the minute
            if world.get('gamestate') in BETWEEN_ROUNDS:
                seconds = min(seconds, BETWEEN_ROUNDS_WARNING_SECONDS)
        if world.get('own_records') is not None:
            return self.restart_with_players(group, now, staged)  # it counts down as it writes its records
        if not (world.get('planned_notice') or 'planned_notice' in (world.get('actions') or ())):
            if not defer_expired:
                return 30  # an older build cannot warn its players: it waits until it is empty
            self.update_notice = {'session': world.get('session'), 'revision': staged,
                                  'ends': now + seconds, 'local_timer': True}
            self.log({'occupied_restart': 'max defer expired; restarting after %d s' % seconds, 'revision': staged})
            return min(30, max(1, seconds))
        try:
            answer = self.platform.query(self.config['port'], self.token(), 'planned_notice', extra={'seconds': str(seconds)})
        except (OSError, RuntimeError, ValueError) as error:
            answer = {'notice': str(error)[:200]}
        if answer.get('notice') != 'started':
            self.next_install_attempt = now + self.update_settings()[1] * 60
            self.log({'occupied_restart_refused': 'the players could not be warned: %s' % answer.get('notice')})
            return 30
        self.update_notice = {'session': world.get('session'), 'revision': staged, 'ends': now + seconds}
        self.log({'occupied_restart': 'players warned (%d s)' % seconds, 'revision': staged})
        return min(30, seconds)

    def restart_with_players(self, group, now, staged):
        try:
            if self.region_kind(group) == 'OCEANIC':
                self.require_ocean_update_ready(group, staged)
            self.log(dict(self.request('restart'), reason='installing the update with players online'))
            self.unsaved_install = staged
        except Refused as refusal:
            self.next_install_attempt = now + self.update_settings()[1] * 60
            self.log({'occupied_restart_refused': str(refusal)})
        return 30

    def battle_moved_on(self, group):
        """Whether the group's battle world runs a revision this region's build lacks (it took
        an update at the end of its last round). True for a group without a battle world."""
        battles = [r for r in group['regions'] if r['kind'] == 'BATTLE']
        if not battles:
            return True
        if group.get('auto_update'):
            battle_region = battles[0]
            if not is_remote_region(group, battle_region):
                _r, battle_host = hosts(group, battle_region['id'], self.platform)[0]
                if battle_host.frozen() or not battle_host.platform.listening(battle_region['port']):
                    return True
                if ((battle_host.world() or {}).get('clients') or 0) == 0:
                    return True
        built = self.built_revision()
        try:
            battle = self.git_text(['rev-parse', 'HEAD'], region_dir(group, battles[0]['id']))
        except (RuntimeError, OSError):
            return False
        if not HEX40.match(battle or '') or battle == built:
            return False
        if not built:
            return True
        code, _ = self.platform.run([self.config['git'], 'merge-base', '--is-ancestor', battle, built],
                                    cwd=self.repo, timeout=60)
        return code != 0

    @staticmethod
    def battle_ending(group):
        """Whether a battle world of the group is between rounds (its next map is building),
        when its players are on their way back here: a restart now would drop them."""
        for region in group['regions']:
            if region['kind'] != 'BATTLE':
                continue
            try:
                state = json.loads((region_dir(group, region['id']) / 'data' / 'shard-host' / 'rotation.json')
                                   .read_text(encoding='utf-8'))
            except (OSError, ValueError):
                continue
            if isinstance(state, dict) and state.get('state') == 'building':
                return True
        return False

    def keep_sleeper_current(self):
        """An asleep region: build the latest revision, so it is ready for a handover once the
        region is awake, empty and saved again (it keeps its old build until then). A cold
        region has no players next door, so it is not built for: its next start builds the
        update first, and the daily maintenance updates every region. One whose start keeps
        its installed build (an ocean) is still built while cold."""
        if not self.update_when_empty() or (self.cold() and self.automatic_start_action() != 'start-current'):
            return
        self.stage_if_behind()

    def update_asleep(self):
        """Update an asleep region without waking it (Val, 2026-11-13: asleep regions must be
        able to take the new update). A ready build is copied in at once: the world saved before
        it froze, so it is stopped and starts from that save on the new build at its next wake.
        Otherwise the update is built beside it while it keeps sleeping (it can still wake at
        once) and installed the same way as soon as the build is ready."""
        if self.update_pending():
            try:
                return dict(self.install_into_sleeper(), state='asleep')
            except MainlandUpdateDeferred:
                # A stale stage does not install; request the current authorized target.
                pass
        self.state_dir.mkdir(parents=True, exist_ok=True)
        self.install_marker.write_text('update\n', encoding='utf-8')
        try:
            return dict(self.request_stage(urgent=True), state='asleep')
        except Refused as refusal:
            if 'already being staged' in str(refusal):
                # The running stage installs it when it finishes (it reads the marker last).
                return {'accepted': True, 'action': 'stage', 'state': 'asleep', 'already_staging': True,
                        'operation': self.running_stage_operation()}
            gaia_host.remove_file(self.install_marker)
            raise

    def install_into_sleeper(self, close_seconds=60):
        """Stop an asleep region (it saved before it froze), wait for its port to close, then
        run update, which copies the ready build in; it starts on it at its next wake."""
        self.require_offline_install_ready()
        self.evict('installing the update')
        deadline = self.platform.now() + close_seconds
        while self.platform.listening(self.config['port']):
            if self.platform.now() > deadline:
                raise Refused('the stopped world kept its port open; it gets the update from the host service')
            self.platform.sleep(1)
        return Host.request(self, 'update')

    def install_after_stage(self):
        """update-offline: copy the build just staged into a region that is still not running,
        so its next start loads at once. An asleep region is stopped first (it saved before it
        froze) and wakes on the new build. A region that started meanwhile is left alone; it
        gets the build at its next empty restart, as after any stage."""
        try:
            if self.frozen():
                if self.update_pending():
                    self.install_into_sleeper()
                    self.stage_record(install='installing')
                return
            if self.platform.listening(self.config['port']):
                raise Refused('the region started while its update was building')
            if self.update_pending():
                self.require_offline_install_ready()
                self.request('update')
                self.stage_record(install='installing')
        except Refused as refusal:
            self.stage_record(install='not installed: %s' % str(refusal)[:200])

    def install_staged(self, revision):
        """Copy the staged build of revision into the region; False when there is none."""
        record = self.read_json(self.staged_file) or {}
        if self.staged_revision() != revision:
            return False
        source = self.staged_output_dir(record)
        group = load_group(self.config['group_config'], persist_ports=False)
        bounded = self.bounded_by_mainland(group)
        oceanic = self.region_kind(group) == 'OCEANIC'
        shared = record.get('layout') == 'shared'
        if shared or shared_compiles(group):
            def still_ready():
                if bounded:
                    self.require_mainland_update_ready(group, revision)
                if oceanic:
                    self.require_ocean_update_ready(group, revision)
                return self.read_json(self.staged_file) == record and self.staged_revision() == revision
            if record.get('revision') != revision:
                return False
            if shared:
                if not publish_compile_outputs(source, self.repo, validate=still_ready):
                    return False
                copy_prebuilt(group, source, self.repo)
                self.sync_staged_manifest(group, source)
                return True
            if not still_ready():
                return False
        guarded = bounded or oceanic or shared_compiles(group)
        copies = []
        try:
            for name in STAGED_OUTPUTS:
                if (source / name).is_file():
                    temporary = self.repo / (name + '.staged')
                    copies.append((name, temporary))
                    shutil.copy2(source / name, temporary)
            # A concurrent stage cannot silently install other bytes under the
            # revision whose mainland/coastal prerequisites were checked.
            if bounded:
                self.require_mainland_update_ready(group, revision)
            if guarded and (self.staged_revision() != revision or
                            (shared_compiles(group) and self.read_json(self.staged_file) != record)):
                return False
            if self.region_kind(group) == 'OCEANIC':
                self.require_ocean_update_ready(group, revision)
            for name, temporary in copies:
                os.replace(temporary, self.repo / name)
            copy_prebuilt(group, source, self.repo)
            self.sync_staged_manifest(group, source)
        finally:
            for _name, temporary in copies:
                temporary.unlink(missing_ok=True)
        return True

    def request(self, action, skip_warning=False):
        if fresh_world.pending(self).exists():
            raise Refused('interrupted fresh-world archive: manual recovery required before any host action')
        # Checked before the lock: taking it would create the folder setup needs empty.
        if action in ('start', 'start-current', 'restart', 'update', 'handover', 'auto-handover', 'update-unsaved', 'update-handover') and not (self.repo / '.git').exists():
            raise Refused('the region is not set up; run setup first')
        if action == 'update' and self.frozen():
            # Host.request would wake it first, only to refuse it as running.
            return self.update_asleep()
        if action == 'update' and self.platform.listening(self.config['port']):
            raise Refused('stop the region before updating')
        return super().request(action, skip_warning=skip_warning)

    def request_operator_start(self):
        # A plain Start must not queue the front door or mainland behind a compile
        # when it has an intact installed build. Travel and explicit updating keep
        # their own revision policies.
        if (self.has_compile_priority() and self.built_revision() and not self.update_pending()
                and (self.stage_running() or (self.repo.parent / '.staging' / 'compile.lock').exists())):
            return self.request('start-current')
        return self.request('start')

    def request_operator_restart(self, skip_warning=False):
        # A person pressing Restart on a stopped region wants it running: start it
        # (Start rebuilds a stale build first) instead of refusing a region that has
        # no world to save. An asleep region keeps Restart's own answer.
        if not self.frozen() and not self.platform.listening(self.config['port']):
            return self.request_operator_start()
        return self.request('restart', skip_warning=skip_warning)

    def remember_failed_handover(self):
        # Called under the action lock, before replacing or after writing operation state.
        last = self.read_state()
        if (last.get('action') in ('handover', 'auto-handover', 'update-handover') and last.get('phase') == 'failed'
                and not last.get('retryable') and last.get('revision') == self.staged_revision()
                and last.get('revision')):
            self.write_json(self.failed_handover_file, {'revision': last['revision']})

    def before_action_accepted(self, action):
        self.remember_failed_handover()

    def failure_fields(self, error):
        # The gateway (or a coast) took another build while this action ran: the region kept
        # its build and the next stage follows the gateway, so this is a wait, not a fault.
        return {'retryable': True} if isinstance(error, (MainlandUpdateDeferred, OceanUpdateDeferred)) else {}

    def action_failed(self, action):
        self.remember_failed_handover()

    def action_succeeded(self, action):
        if action in ('handover', 'update-handover'):
            # Keep the rejection through an early failure; only a completed retry clears it.
            gaia_host.remove_file(self.failed_handover_file)

    def watch_step(self, idle_since):
        if fresh_world.pending(self).exists() or (self.lock.exists() and self.read_state().get('action') == 'fresh-world'):
            return None, 30
        return super().watch_step(idle_since)

    def thaw(self, *args, **kwargs):
        if fresh_world.pending(self).exists() or (self.lock.exists() and self.read_state().get('action') == 'fresh-world'):
            raise Refused('fresh-world archive blocks wake until it finishes or is recovered')
        return super().thaw(*args, **kwargs)

    def region_manifest_dest(self, group):
        """Live region destination for manifest.json (relative paths always resolve against self.repo)."""
        import asset_packs
        return asset_packs.resolve_manifest_dest(self.repo, group.get('asset_pack_manifest_dest'))

    def sync_staged_manifest(self, group, source_dir=None):
        """Install the manifest for a staged or already-packed build into this region's live tree."""
        pack_out_dir = group.get('asset_pack_out_dir')
        if not pack_out_dir:
            return None
        import asset_packs
        try:
            dest = self.region_manifest_dest(group)
            candidates = []
            if source_dir is not None:
                candidates.append(Path(source_dir) / 'assets_manifest.json')
            out_root = Path(pack_out_dir)
            if not out_root.is_absolute():
                out_root = (Path(group['repository']).resolve() / out_root).resolve()
            candidates.append(out_root / 'manifest.json')
            for candidate in candidates:
                if candidate.is_file():
                    return asset_packs.sync_manifest_file(candidate, dest)
            result = asset_packs.build_and_sync_packs(
                self.repo,
                out_root,
                base_url=group.get('asset_pack_base_url'),
                config_path=group.get('asset_pack_config', asset_packs.DEFAULT_CONFIG_REL),
                manifest_dest=dest,
                run=self.platform.run,
                r2_config=group.get('asset_pack_r2'),
                default_game=default_r2_game_slug(group),
            )
            return result['manifest_dest']
        except asset_packs.AssetPackError as error:
            raise RuntimeError('asset packing failed: %s' % error)

    def do_start(self, operation):
        if fresh_world.pending(self).exists():
            raise Refused('interrupted fresh-world archive: manual recovery required')
        if 'group_config' in self.config:
            group = load_group(self.config['group_config'], persist_ports=False)
            if group.get('asset_pack_out_dir') and not self.region_manifest_dest(group).is_file():
                self.sync_staged_manifest(group)
        return super().do_start(operation)

    def precheck(self, action):
        # start compiles a missing or stale build itself (Host.do_refresh), so a
        # region with no build yet is not refused.
        if action in ('handover', 'auto-handover') and self.config.get('game') == 'ps13':
            raise Refused('a Pocket Stronghold world updates by saving, stopping and starting (restart), not a handover')
        if action in ('handover', 'auto-handover'):
            return self.precheck_handover()
        if action == 'start-current' and not self.built_revision():
            raise Refused('the current region build is missing or changed; manual recovery is required')
        if action == 'update-handover':
            # The build is made by the action itself; the handover checks run once it is ready.
            if self.frozen():
                raise Refused('the region is asleep; use Update, which installs the new build while it sleeps')
            return super().precheck('restart')
        super().precheck(action)

    # -- update and restart (in game, launcher) -------------------------------------
    def extra_steps(self, action):
        # The update is built beside the running world first; only a ready build ends it.
        steps = {'update-unsaved': [self.wait_for_build, self.require_update_ready, self.do_kill_unsaved, self.do_update, self.stop_if_killed, self.do_start],
                 'update-handover': [self.wait_for_build, self.do_handover_if_behind]}
        if self.config.get('game') == 'ps13':
            # No standby world: a PS13 world saves and stops, then starts on the update.
            steps['update-handover'] = [self.wait_for_build, self.do_stop, self.do_update, self.do_start]
        return steps[action]

    def require_update_ready(self, operation):
        """Refuse an update that do_update would defer (mainland or coastal builds not ready)
        while the world still runs, so update-unsaved never ends it without a save for nothing.
        do_update checks again after the kill."""
        group = load_group(self.config['group_config'])
        revision = self.configured_revision(group)
        if not self.mainland_match_can_install(group, revision):
            raise MainlandUpdateDeferred('the mainland match cannot replace a newer, diverged, or unknown build; the world was left running')
        self.require_mainland_update_ready(group, revision)
        self.require_ocean_update_ready(group, revision)

    BUILD_WAIT_SECONDS = 7200

    def wait_for_build(self, operation):
        """Build the latest revision beside the running world (stage) and wait until it is
        ready. Nothing is stopped yet: a failed build leaves the world running."""
        self.record(phase='checking for updates')
        latest = self.latest_revision()
        if not HEX40.match(latest or ''):
            raise RuntimeError('could not read the latest revision; the world was left running')
        if self.built_revision() == latest or self.staged_revision() == latest:
            self.record(revision=latest)
            return
        try:
            self.request_stage(urgent=True)
        except Refused as refusal:
            if 'already being staged' not in str(refusal):
                raise RuntimeError('%s; the world was left running' % refusal)
        self.record(phase='building the update beside the running world', revision=latest)
        deadline = self.platform.now() + self.BUILD_WAIT_SECONDS
        while self.stage_running():
            if self.platform.now() > deadline:
                raise RuntimeError('the update took too long to build; the world was left running')
            self.platform.sleep(10)
        if self.built_revision() == latest or self.staged_revision() == latest:
            return
        group = load_group(self.config['group_config'], persist_ports=False)
        if self.bounded_by_mainland(group):
            # The compile queue can race Gaia's deployment. A different approved
            # stage can be used by handover, but a deferral is not a compile failure.
            self.configured_revision(group)
        if self.update_pending():
            return
        stage = self.read_json(self.stage_file) or {}
        if stage.get('retryable'):
            raise MainlandUpdateDeferred(stage.get('error') or 'the mainland build could not be verified')
        raise RuntimeError('the update did not build (%s); the world was left running'
                           % (stage.get('error') or stage.get('phase') or 'no ready build'))

    def do_handover_if_behind(self, operation):
        """Hand the world over to the build wait_for_build made ready (players keep playing
        while the new build loads the save), or nothing when it already runs it."""
        if not self.update_pending():
            self.record(phase='already on the latest build')
            return
        try:
            self.precheck_handover()
        except Refused as refusal:
            raise RuntimeError('%s; the world was left running on its old build' % refusal)
        self.do_handover(operation)

    def set_update_when_empty(self, enabled):
        """The group's update_when_empty switch (the launcher's Update when empty...), written
        into the group config; it applies to every region at its next check."""
        path = Path(self.config['group_config'])
        try:
            raw = json.loads(path.read_text(encoding='utf-8-sig'))
        except (OSError, ValueError) as error:
            raise Refused('could not read the group config: %s' % str(error)[:200])
        if not isinstance(raw, dict):
            raise Refused('the group config is not an object')
        raw['update_when_empty'] = bool(enabled)
        if enabled and not (isinstance(raw.get('fetch'), str) and raw['fetch']):
            # As the launcher's toggle does: without a fetch, new commits would only show up
            # after the host's checkout is pulled by hand.
            raw['fetch'], raw['revision'] = 'origin', 'origin/master'
        write_json_atomic(path, raw)
        load_group(str(path))  # still valid

    WORLD_REQUESTS = Host.WORLD_REQUESTS + ('switch-game', 'switch-game-ready')

    def world_request_answer(self, action):
        if action not in ('switch-game', 'switch-game-ready'):
            return super().world_request_answer(action)
        group = load_group(self.config['group_config'], persist_ports=False)
        if self.config['region'] != group['mainland']:
            raise Refused('only %s, the front world, asks for a game switch' % group['mainland'])
        if action == 'switch-game-ready':
            return mark_game_switch_ready(group)
        record = plan_game_switch(group, by=self.world_request_by)
        return 'switching to %s once the rounds here end, at most %d minutes from the vote' % (
            record['to_group'], max(0, int(record['deadline']) - int(record['requested'])) // 60)

    def host_status(self):
        report = super().host_status()
        stage = self.read_json(self.stage_file)
        if stage and not self.stage_failure_superseded(stage):
            report['stage'] = {key: stage.get(key) for key in ('phase', 'revision', 'error', 'updated')}
        report['staged'] = self.staged_revision()
        try:
            group = load_group(self.config['group_config'])
            report['group'] = group['group']
            report['shutdown_warning_seconds'] = group['shutdown_warning_seconds']
            if self.config['region'] == group['mainland']:
                switch = game_switch_status(group)
                if switch:
                    report['game_switch'] = switch
        except (OSError, ValueError, KeyError):
            pass
        return report

    def task_ready_for_start(self):
        return True

    def start_task(self):
        return self.platform.start_task(self.config['task'], dmb=self.live_dmb_name())

    # -- build slots -------------------------------------------------------------
    def live_dmb_name(self):
        """The .dmb the region runs (or starts) from: build.json's 'file', else region.dmb."""
        record = self.read_json(self.build_file()) or {}
        name = record.get('file')
        return name if name in DMB_SLOTS else DMB_SLOTS[0]

    def spare_dmb_name(self):
        return DMB_SLOTS[1] if self.live_dmb_name() == DMB_SLOTS[0] else DMB_SLOTS[0]

    def dmb(self):
        return self.repo / self.live_dmb_name()

    def save_owner_ports(self):
        # A standby loading the save listens on its own port.
        return super().save_owner_ports() + [self.standby_port()]

    def standby_port(self):
        port = self.config.get('standby_port')
        if port:
            return int(port)
        # A host.json written before standby ports were resolved has none: ask the group,
        # which knows every other port the region's standby must not take.
        try:
            group = load_group(self.config['group_config'])
            return int(next(r['standby_port'] for r in group['regions'] if r['id'] == self.config['region']))
        except (OSError, ValueError, KeyError, StopIteration, TypeError):
            return self.config['port'] + STANDBY_PORT_OFFSET

    # -- handover: a staged build takes over the running world without downtime -------
    # The staged build boots beside the running world on a loopback port and waits. The
    # old world freezes play, saves and publishes its restart intent; the standby loads that
    # save (its load is the validation); then the old world reboots out (-close) and the
    # standby opens the region's port as well, so players reconnect to the same address. A
    # failure anywhere before the switch stops the standby and the old world carries on.
    def precheck_handover(self):
        if self.frozen():
            raise Refused('the region is asleep; it gets the staged build on its next wake')
        if not self.platform.listening(self.config['port']):
            raise Refused('the region is not running; start installs the staged build')
        if not self.token():
            raise Refused('config/lifecycle-token.txt is missing, so the world cannot be asked to save')
        staged = self.staged_revision()
        if not staged:
            raise Refused('no staged build is ready; run stage first')
        group = load_group(self.config['group_config'], persist_ports=False)
        self.require_mainland_update_ready(group, staged)
        self.require_forward_update(group, staged)
        if not self.update_pending():
            raise Refused('the region already runs the staged build')
        world = self.world()
        if not world:
            raise Refused('the world does not answer lifecycle status')
        if world.get('busy') or not world.get('ready'):
            raise Refused('the world is busy or not ready, so it cannot save now')
        if self.always_up():
            return  # it restarts on its own port (do_handover): no standby, no second world in memory
        if self.platform.listening(self.standby_port()):
            raise Refused('port %d (the standby port) is in use' % self.standby_port())
        free = self.platform.free_memory_mb()
        if free is not None and free < self.config['cold_start_min_free_mb']:
            raise Refused('only %d MB free; a standby world needs %d MB to load beside the running one'
                          % (free, self.config['cold_start_min_free_mb']))
        self.check_disk('a handover copies the build and writes and backs up a whole save')

    def check_disk(self, why):
        """Refuse while the region's drive is nearly full (min_free_disk_mb, 0 turns it off)."""
        need = self.config.get('min_free_disk_mb', DEFAULT_MIN_FREE_DISK_MB)
        measure = getattr(self.platform, 'free_disk_mb', None)
        free = measure(str(self.repo.parent)) if need and measure else None
        if free is not None and free < need:
            raise Refused('only %d MB free on the disk; %s, so it needs %d MB (min_free_disk_mb)'
                          % (free, why, need))

    def do_start_current(self, operation):
        if not self.built_revision():
            raise RuntimeError('the current region build is missing or changed')
        self.do_start(operation)

    def startup_revision(self):
        if self.read_state().get('action') == 'start-current':
            return self.built_revision() or ''
        group = load_group(self.config['group_config'], persist_ports=False)
        if self.bounded_by_mainland(group):
            # A persistent peer may deliberately keep an older installed build.
            # Do not label its world with the source checkout's revision.
            installed = self.built_revision()
            if installed:
                return installed
        return super().startup_revision()

    def do_auto_handover(self, operation):
        self.do_handover(operation, automatic=True)

    def do_handover(self, operation, automatic=False):
        group = load_group(self.config['group_config'])
        region = next(r for r in group['regions'] if r['id'] == self.config['region'])
        revision = self.staged_revision()
        if revision:
            try:
                self.require_mainland_update_ready(group, revision)
                self.require_forward_update(group, revision)
            except MainlandUpdateDeferred:
                self.record(retryable=True)
                raise
        if not revision or not self.update_pending():
            raise RuntimeError('no staged build newer than the running one')
        if region['kind'] == 'OCEANIC':
            try:
                self.require_ocean_update_ready(group, revision)
            except OceanUpdateDeferred:
                self.record(retryable=True)
                raise
        if region['kind'] in ALWAYS_UP_KINDS:
            # The hub lists a world by the port its DreamDaemon was started on; a standby
            # that takes the port over with world.OpenPort is not listed again. The gateway
            # and the tutorial keep nothing, so they restart on their own port onto the
            # staged build instead.
            if automatic and (self.world() or {}).get('clients'):
                raise RuntimeError('players are in the %s; automatic update deferred' % region['kind'].lower())
            self.record(phase='restarting the %s on its own port' % region['kind'].lower(), revision=revision)
            with self.handover_slot():
                self.require_mainland_update_ready(group, revision)
                self.do_stop(operation)
                try:
                    self.do_update(operation, revision=revision)
                except MainlandUpdateDeferred:
                    self.record(retryable=True)
                    self.do_start(operation)
                    raise
                self.do_start(operation)
            self.record(phase='restarted onto the staged build', revision=revision, staged=True)
            return
        port, spare_port, token = self.config['port'], self.standby_port(), self.token()
        before = self.world()
        if not token or not before:
            raise RuntimeError('the world does not answer lifecycle status')
        session = before.get('session', '')
        if not gaia_host.HEX32.match(session or ''):
            raise RuntimeError('the world gave no valid session')
        if self.platform.listening(spare_port):
            raise RuntimeError('port %d (the standby port) is in use' % spare_port)
        if automatic and not guards_empty_handover(before):
            self.record(revision=revision)
            raise RuntimeError('the running build cannot guard an empty handover; automatic update deferred')
        if 'handover' not in before:
            # The running build predates handovers (its status has no handover field), so it
            # cannot freeze and save for a standby: the first update onto a build that can is
            # the old save, stop, install and start, under this same action.
            self.record(phase='the running build predates handovers; saving, stopping and starting instead')
            with self.handover_slot():
                if region['kind'] == 'OCEANIC':
                    try:
                        self.require_ocean_update_ready(group, revision)
                    except OceanUpdateDeferred:
                        self.record(retryable=True)
                        raise
                    self.do_stop(operation)
                    try:
                        self.do_update(operation, revision=revision)
                    except (MainlandUpdateDeferred, OceanUpdateDeferred):
                        self.record(retryable=True)
                        self.do_start(operation)  # the mainland or a coast changed while we stopped
                        raise
                else:
                    self.require_mainland_update_ready(group, revision)
                    self.do_stop(operation)
                    try:
                        self.do_update(operation, revision=revision)
                    except MainlandUpdateDeferred:
                        self.record(retryable=True)
                        self.do_start(operation)
                        raise
                self.do_start(operation)
            self.record(phase='restarted onto the staged build', revision=revision, staged=True, legacy=True)
            return
        with self.handover_slot():
            if automatic:
                before = self.world()
                occupied = self.occupied_update_due(group)
                if (not before or before.get('busy') or not before.get('ready')
                        or (before.get('clients') != 0 and not occupied)):
                    # Record this as a deferral, not a failed build. The launcher may
                    # already be waiting to request an explicit handover with players on.
                    self.record(retryable=True)
                    raise RuntimeError('the world is not confirmed empty and ready; automatic update deferred')
                if not occupied and not (self.saved_since_last_client() or gaia_host.world_all_saved(before) or gaia_host.world_unplayed(before)):
                    raise RuntimeError('the world has not saved since the last player; automatic update deferred')
                session = before.get('session', '')
                if not gaia_host.HEX32.match(session or '') or not guards_empty_handover(before):
                    raise RuntimeError('the world no longer supports a safe handover')
            self.renewed_natives = []
            # Files the host supplies itself (rust_g, overlays): prepare_tree puts those in place.
            self.own_natives = {os.path.normcase(item.name) for source in (group.get('overlay'), region.get('overlay'))
                                if source and Path(source).is_dir() for item in Path(source).iterdir()}
            self.own_natives.add(os.path.normcase(Path(group.get('rust_g') or '').name))
            self.own_natives.add(os.path.normcase(Path(group.get('dflib') or '').name))
            try:
                self.handover_work(operation, group, region, revision, port, spare_port, token, before, session, automatic)
            except BaseException:
                self.restore_natives()  # the old build stays the region, so its own files go back
                raise

    def renew_natives(self, operation, revision, pattern):
        """Put revision's tracked top-level files matching pattern in place while the old world runs.

        Windows refuses to delete or overwrite a library a world has loaded, but lets it be
        renamed. A handover's checkout ran with the new world already up on the old file, so
        savestream.dll never changed on a region that only updates by handover (Gaia, 2026-12-21).
        Best effort: a file that cannot be renewed keeps the old one, as before."""
        git = self.config['git']
        code, out = self.platform.run([git, 'diff', '--name-only', '--diff-filter=MD', revision, '--', ':(glob)' + pattern],
                                      cwd=self.repo, timeout=120)
        if code != 0:
            self.record(library_warning='could not compare %s: %s' % (pattern, out.strip()[-250:]))
            return
        for name in out.split('\n'):
            name = name.strip()
            if not name or Path(name).name != name or os.path.normcase(name) in self.own_natives:
                continue
            target, aside = self.repo / name, self.repo / ('%s.old-%s' % (name, operation))
            try:
                if target.exists():
                    os.rename(target, aside)
                self.renewed_natives.append((target, aside))
                failed, out = self.platform.run([git, 'checkout', '--force', revision, '--', name], cwd=self.repo, timeout=120)
                if failed or not target.is_file():
                    raise OSError('git did not write it: ' + out.strip()[-200:])
            except OSError as error:
                self.record(library_warning='%s: %s' % (name, str(error)[:250]))
                if self.renewed_natives and self.renewed_natives[-1][0] == target:
                    self.restore_natives(self.renewed_natives.pop())

    def restore_natives(self, *renewed):
        """Undo renew_natives for the given files, or for every one of this handover."""
        if not renewed:
            renewed, self.renewed_natives = self.renewed_natives, []
        for target, aside in renewed:
            try:
                if aside.exists():
                    if target.exists():  # a standby that did not end may hold it: rename, never overwrite
                        os.rename(target, aside.with_name(aside.name + '-new'))
                    os.rename(aside, target)
            except OSError as error:
                self.record(library_warning='%s was not put back: %s' % (target.name, str(error)[:250]))

    def drop_old_natives(self):
        """Delete the renamed files, this handover's and any an earlier one could not."""
        self.renewed_natives = []
        for pattern in ('*.dll.old-*', '*.exe.old-*', '*.so.old-*', 'savestream_helper.old-*'):
            for aside in self.repo.glob(pattern):
                try:
                    aside.unlink()
                except OSError:
                    pass  # still loaded; the next handover deletes it

    def boot_standby(self, spare, spare_port, token):
        """Start the staged build and wait until it waits for a save: its pid, its session and
        whether it can load a save while the old world still writes it."""
        standby_pid = self.platform.start_standby(spare, spare_port)
        # A standby prepares the whole map before it waits, so a large land
        # (North America, 2026-11-16) can need longer than an empty boot. A
        # standby that never comes up is stopped here: left running, it holds
        # region.rsc and the next build fails on locked icons.
        boot_timeout = max(self.config['start_timeout_seconds'], self.config.get('load_timeout_seconds', 0))
        self._standby_pid = standby_pid
        try:
            standby = self.wait_world(spare_port, token, lambda s: s.get('standby') == 'waiting',
                                     boot_timeout, 'the standby world did not boot', standby=True)
        except BaseException:
            self.stop_standby(spare_port, standby_pid)
            raise
        finally:
            self._standby_pid = None
        standby_session = standby.get('session', '')
        if not gaia_host.HEX32.match(standby_session or ''):
            self.stop_standby(spare_port, standby_pid)
            raise RuntimeError('the standby world gave no valid session')
        return standby_pid, standby_session, bool(standby.get('live_handover'))

    def handover_work(self, operation, group, region, revision, port, spare_port, token, before, session, automatic=False):
        try:
            self.require_mainland_update_ready(group, revision)
        except MainlandUpdateDeferred:
            self.record(retryable=True)
            raise
        if region.get('kind') == 'OCEANIC':
            try:
                self.require_ocean_update_ready(group, revision)
            except OceanUpdateDeferred:
                self.record(retryable=True)
                raise
        if self.platform.listening(spare_port):
            raise RuntimeError('port %d (the standby port) is in use' % spare_port)
        # The standby reads config.txt as it starts, and an earlier update may have left it bare.
        write_region_settings(group, region, self.repo, self.platform, self.config['git'])
        if saving_turned_off(group, region, self.repo):
            raise RuntimeError('config.txt turns saving off for this region; the running world was kept')
        spare = self.spare_dmb_name()
        self.record(phase='copying the staged build', revision=revision, build=spare, standby_port=spare_port)
        staged_record = self.read_json(self.staged_file) or {}
        source = self.staged_output_dir(staged_record)
        for name in STAGED_OUTPUTS:
            target = self.repo / (spare[:-4] + name[-4:])  # region.b.dmb, region.b.rsc
            temporary = self.repo / (target.name + '.staged')
            shutil.copy2(source / name, temporary)
            gaia_host.replace_file(temporary, target)
        if ((self.bounded_by_mainland(group) or region.get('kind') == 'OCEANIC'
             or staged_record.get('layout') == 'shared') and
                (self.staged_revision() != revision or (staged_record.get('layout') == 'shared'
                 and self.read_json(self.staged_file) != staged_record))):
            self.record(retryable=True)
            raise RuntimeError('the staged build changed before the standby boot')
        self.sync_staged_manifest(group, source)
        self.renew_natives(operation, revision, '*.dll')  # before the standby loads them
        if os.name != 'nt':
            self.renew_natives(operation, revision, '*.so')
        self.record(phase='booting the standby')
        standby_pid, standby_session, standby_live = self.boot_standby(spare, spare_port, token)
        generation = None
        backup = None
        try:
            if automatic:
                # Val (2026-12-08): handovers succeed even when players join. Once an empty
                # world's automatic update has started, players who arrive meanwhile get the
                # usual warning, are saved with the world and reconnect to the new one; only a
                # world that is no longer ready (or was restarted under us) defers.
                before = self.world()
                if (not before or before.get('busy') or not before.get('ready')
                        or before.get('session') != session or not guards_empty_handover(before)):
                    self.record(retryable=True)
                    raise RuntimeError('the world is no longer ready; automatic update deferred')
                if before.get('clients'):
                    self.record(players_joined=before.get('clients'))
            warning = self.shutdown_warning()
            if before.get('clients') and warning and before.get('shutdown_warning'):
                self.record(phase='warning players (%d s), then saving' % warning, clients=before.get('clients'))
            else:
                self.record(phase='saving', clients=before.get('clients'))
            fields = gaia_host.warning_fields(before, warning)
            held = [item.name for item in self.save_locks()]
            if gaia_host.world_unplayed(before) and held:
                # Gaia, 2026-12-04: the running world still held 2.sav open from its load, and
                # the unsaved handover failed on its lock file. A save lets go of those files
                # first, so the world saves after all.
                self.record(phase='saving (the running world still holds %s open)' % ', '.join(held[:3]))
            elif gaia_host.world_unplayed(before):
                # The last save already holds everything: it is moved as it is (Val, 2026-12-29).
                # A player arriving first makes the world save after all.
                fields = {**(fields or {}), 'skip_save_if_unplayed': '1'}
                self.record(phase='moving the last save (nothing has happened since it was made)')
            # Both worlds' builds can: the standby then loads each part as the old world saves it.
            live = standby_live and bool(before.get('live_handover')) and 'skip_save_if_unplayed' not in (fields or {})
            if live:
                fields = {**(fields or {}), 'live': '1'}
            answer = (self.platform.query(port, token, 'handover_save', operation, session, extra=fields) if fields
                      else self.platform.query(port, token, 'handover_save', operation, session))
            if answer.get('operation') != operation:
                raise RuntimeError('the world did not accept the save: %s' % (answer.get('error') or 'no operation in its reply'))
            if live:
                live = self.follow_save(operation, spare_port, token, standby_session)
            self.wait_world(port, token, lambda s: s.get('handover') == 'saved', self.config['save_timeout_seconds'],
                            'the save did not finish in time; the world was left running')
            self.record(phase='backing up')
            saves = self.repo / 'map_saves'
            for _ in range(120):
                if not self.held_saves(saves):
                    break
                self.platform.sleep(0.5)
            else:
                if self.held_saves(saves):
                    raise RuntimeError('the save still has BYOND lock files after waiting')
            generation = gaia_host.check_save(saves)
            intent = saves / 'restart_intent.json'
            checked_intent = intent.read_bytes() if live and intent.exists() else None
            # The old world saved with its own helper programs; the standby loads with the new ones.
            self.renew_natives(operation, revision, '*.exe')
            if os.name != 'nt':
                self.renew_natives(operation, revision, 'savestream_helper')
            backups = self.state_dir / 'backups'
            # The backup copies while the standby loads (Val, 2026-11-13: the copy before the
            # load added to the pause). Both only read map_saves; the switch waits for it.
            backup = self.start_backup(saves, backups, operation)
            self.record(phase='loading the standby', generation=generation, backup=str(backups / operation))
            if live:
                live = self.finish_following(operation, spare_port, token, standby_session)
            if not live:
                # A standby that began to follow the save has changed: a fresh one loads it.
                if self.standby_used(spare_port, token):
                    self.stop_standby(spare_port, standby_pid)
                    self.wait_port_free(spare_port)
                    if checked_intent and not intent.exists():
                        # The standby ended after its load used up the intent, which allows one.
                        temporary = intent.with_name('%s.%d.tmp' % (intent.name, os.getpid()))
                        temporary.write_bytes(checked_intent)
                        gaia_host.replace_file(temporary, intent)
                        if gaia_host.check_save(saves) != generation:
                            raise RuntimeError('the save changed while the standby loaded it')
                    self.record(phase='booting another standby')
                    standby_pid, standby_session, _ = self.boot_standby(spare, spare_port, token)
                    self.record(phase='loading the standby')
                answer = self.ask_world(spare_port, token, 'standby_load', operation, standby_session,
                                        taken=lambda s: s.get('operation') == operation,
                                        untaken=lambda s: s.get('standby') == 'waiting')
                if answer.get('operation') != operation:
                    raise RuntimeError('the standby world did not accept the load: %s' % (answer.get('error') or 'no operation in its reply'))
                self.wait_loaded(spare_port, token)
            self.finish_backup(backup)
            self.require_loaded_build_still_wanted(group, revision)
            if region.get('kind') == 'OCEANIC':
                self.require_ocean_update_ready(group, revision)
        except Exception as error:
            if isinstance(error, (MainlandUpdateDeferred, OceanUpdateDeferred)):
                self.record(retryable=True)
            if backup is not None:
                backup.join()  # never leave a copy running into the next handover
            # The old world is still running: stop the standby and release the freeze.
            self.record(phase='rolling back', error=str(error)[:500])
            self.stop_standby(spare_port, standby_pid)
            try:
                self.platform.query(port, token, 'handover_cancel', operation, session)
            except (OSError, RuntimeError, ValueError):
                pass
            raise
        # The switch: from here the standby is the region, unless a person force-stopped it.
        try:
            self.stop_if_killed(operation)
        except RuntimeError:
            self.stop_standby(spare_port, standby_pid)
            raise
        self.record(phase='switching')
        try:
            self.ask_world(port, token, 'handover_release', operation, session,
                           taken=lambda s: s.get('handover') == 'released', untaken=lambda s: s.get('handover') == 'saved',
                           gone_is_taken=True)
        except Exception as error:
            # Not released: the old world stays the region, so the loaded standby must not keep
            # its port (the next handover would be refused with the standby port in use).
            self.stop_standby(spare_port, standby_pid)
            try:
                self.platform.query(port, token, 'handover_cancel', operation, session)
            except (OSError, RuntimeError, ValueError):
                pass
            raise
        # world.OpenPort on a port another process still holds fails and closes the standby's
        # own port (measured on 516.1693), so the old world's port must be free first.
        deadline = self.platform.now() + SWITCH_SECONDS
        killed = False
        while self.platform.listening(port):
            if self.platform.now() > deadline:
                pid = self.platform.server_pid(port)
                if pid and not killed:
                    self.platform.kill_tree(pid, expect=self.world_expect())
                    killed = True
                    deadline = self.platform.now() + 30
                    continue
                self.stop_standby(spare_port, standby_pid)
                raise RuntimeError('the old world kept port %d; %s' % (port, STANDBY_ENDED))
            self.platform.sleep(0.25)
        # The region is offline from here until the standby opens its port, so keep trying for
        # a while. Each try uses the session the standby reports now: on 2026-11-08 every
        # standby_open after a live Gaia load was refused for a minute and the region stayed
        # down, then one sent with the session read back from its status succeeded at once.
        deadline = self.platform.now() + OPEN_SECONDS
        while True:
            if self.killed_during(operation):
                self.stop_standby(spare_port, standby_pid)
                self.stop_if_killed(operation)
            try:
                current = self.platform.query(spare_port, token).get('session', '')
                if gaia_host.HEX32.match(current or ''):
                    standby_session = current
            except (OSError, RuntimeError, ValueError):
                pass
            try:
                self.platform.query(spare_port, token, 'standby_open', operation, standby_session, extra={'port': str(port)})
                break
            except (OSError, RuntimeError, ValueError) as error:
                if self.platform.listening(port):
                    # The old world left this port, so whatever serves it now is the standby: it
                    # switched and only its reply was lost. It is the region, never to be ended.
                    self.record(open_reply_lost=str(error)[:200])
                    break
                if self.platform.now() > deadline:
                    self.stop_standby(spare_port, standby_pid)
                    raise RuntimeError('the new world did not open port %d (%s); %s' % (port, error, STANDBY_ENDED))
                self.platform.sleep(3)
        deadline = self.platform.now() + 60
        while not self.platform.listening(port):
            if self.platform.now() > deadline:
                self.stop_standby(spare_port, standby_pid)
                raise RuntimeError('the new world did not open port %d; %s' % (port, STANDBY_ENDED))
            self.platform.sleep(0.25)
        self.stop_if_killed(operation)  # a forced stop now must not leave running.json for the watchdog
        self.drop_old_natives()  # the new world is the region now, whatever a later step does
        self.mark_running()
        gaia_host.remove_file(self.freeze_file)
        gaia_host.remove_file(self.cold_file)
        self.clear_watchdog_holds()
        rev_file = self.repo / 'config' / 'lifecycle-revision.txt'
        rev_tmp = rev_file.with_name('%s.%d.tmp' % (rev_file.name, os.getpid()))
        try:
            rev_tmp.write_text(revision + '\n', encoding='utf-8')
            gaia_host.replace_file(rev_tmp, rev_file)
        finally:
            try:
                rev_tmp.unlink()
            except OSError:
                pass
        self.record_build(revision, spare)
        self.write_server_build(revision, self.repo / spare)
        self.write_player_changelog(revision)
        self.record(phase='checking out', revision=revision)
        try:  # the sources beside the new build; the world itself needs nothing from them
            prepare_tree(group, region, self.repo, revision, self.platform, self.config['git'], compiles=False)
        except (OSError, RuntimeError) as error:
            self.record(checkout_warning=str(error)[:300])
        self.record(phase='handed over', revision=revision, generation=generation, build=spare, staged=True)

    def held_saves(self, saves):
        """BYOND's lock files in the save. A standby reading it makes value files of its own there."""
        return [p.name for p in saves.iterdir() if p.name.endswith('.lk') and not gaia_host.STREAM_VALUE_SCRATCH.match(p.name)]

    def wait_loaded(self, spare_port, token):
        self.wait_world(spare_port, token, lambda s: s.get('ready') and not s.get('restart_hold'),
                        self.config['load_timeout_seconds'], 'the standby world did not load the save in time', standby=True)

    def follow_save(self, operation, spare_port, token, session):
        """Have the standby load the save while the old world writes it. False when it will not:
        it then loads the finished save, as a standby of any older build does."""
        try:
            answer = self.ask_world(spare_port, token, 'standby_load', operation, session,
                                    taken=lambda s: s.get('operation') == operation,
                                    untaken=lambda s: s.get('standby') == 'waiting', extra={'live': '1'})
            if answer.get('operation') == operation:
                return True
            error = answer.get('error') or 'no operation in its reply'
        except (OSError, RuntimeError, ValueError) as failure:
            error = str(failure)
        self.record(live_load_warning=error[:300])
        return False

    def finish_following(self, operation, spare_port, token, session):
        """The save is whole and checked: let the standby that followed it finish and wait for
        that. False when it could not, which costs time and never the save."""
        try:
            self.ask_world(spare_port, token, 'standby_finish', operation, session,
                           taken=lambda s: s.get('following') == 'checked' or s.get('ready'),
                           untaken=lambda s: not s.get('error'))
            self.wait_loaded(spare_port, token)
            return True
        except (OSError, RuntimeError, ValueError) as error:
            self.stop_if_killed(operation)
            self.record(live_load_warning=str(error)[:300])
            return False

    def standby_used(self, spare_port, token):
        """Whether the standby can no longer take an ordinary load."""
        try:
            return self.platform.query(spare_port, token).get('standby') != 'waiting'
        except (OSError, RuntimeError, ValueError):
            return True

    def wait_port_free(self, port):
        deadline = self.platform.now() + SWITCH_SECONDS
        while self.platform.listening(port):
            if self.platform.now() > deadline:
                raise RuntimeError('port %d (the standby port) is still in use' % port)
            self.platform.sleep(0.25)

    def ask_world(self, port, token, action, operation, session, taken, untaken, gone_is_taken=False, extra=None):
        """Send a handover request that a busy world may answer late. A request that gets no
        reply in time (OSError: a timeout or reset, not a refusal) is checked through status:
        taken(status) means the world took it, untaken(status) that it did not, so it is sent
        again. A refusal raises at once. Returns the reply or the status that showed it taken."""
        deadline = self.platform.now() + ASK_SECONDS
        while True:
            try:
                if extra:
                    return self.platform.query(port, token, action, operation, session, extra=extra)
                return self.platform.query(port, token, action, operation, session)
            except OSError as error:
                self.record(phase='%s got no reply in time (%s); checking the world' % (action, error))
                last = error
            while True:
                if self.platform.now() > deadline:
                    raise RuntimeError('%s: the world did not answer (%s)' % (action, last))
                self.platform.sleep(5)
                if not self.platform.listening(port):
                    if gone_is_taken:
                        return {'ok': True}
                    continue
                try:
                    status = self.platform.query(port, token)
                except (OSError, RuntimeError, ValueError):
                    continue  # still busy
                if taken(status):
                    return status
                if untaken(status):
                    break  # send it again

    def wait_world(self, port, token, done, timeout, what, standby=False, standby_pid=None):
        """Poll a world's lifecycle status until done(status) is true; its status.

        A status error fails at once, as does a world whose port closed or a standby process
        that exited. A status that does not answer (a busy load) only counts against the timeout."""
        now = self.platform.now()
        deadline = now + timeout
        grace = now + 30 if standby else now  # a standby's port opens a moment after its process starts
        alive = getattr(self.platform, 'alive', None)
        pid = standby_pid if standby_pid is not None else (getattr(self, '_standby_pid', None) if standby else None)
        while True:
            status = None
            if self.platform.listening(port):
                try:
                    status = self.platform.query(port, token)
                except (OSError, RuntimeError, ValueError):
                    status = None
            elif pid and callable(alive) and not alive(pid):
                raise RuntimeError('%s: the standby world exited before answering' % what)
            elif self.platform.now() > grace:
                raise RuntimeError('%s: the %s is not listening' % (what, 'standby world' if standby else 'world'))
            if status:
                if status.get('error'):
                    raise RuntimeError('%s: %s' % (what, status['error']))
                if done(status):
                    return status
            if self.platform.now() > deadline:
                raise RuntimeError(what)
            self.platform.sleep(1)

    def kill(self, reason='forced stop', keep_running=False):
        """A forced stop during a handover also ends its standby, so the update cannot bring
        back a region a person stopped; the handover sees killed.json and gives up."""
        handing_over = self.lock.exists() and self.read_state().get('action') in ('handover', 'auto-handover', 'update-handover')
        if handing_over:
            self.note_kill_during_action(reason)
            standby = self.stop_standby(self.standby_port())
            if not (self.frozen() or self.platform.server_pid(self.config['port'])):
                if not keep_running:
                    gaia_host.remove_file(self.running_file)
                return {'killed': True, 'pid': standby, 'reason': reason, 'released_locks': [], 'standby': standby}
        return super().kill(reason, keep_running)

    def start_backup(self, saves, backups, operation):
        """Copy the save to backups/operation in a thread, then drop the oldest beyond backups_kept."""
        keep = self.config['backups_kept']

        def copy():
            try:
                gaia_host.prune_stream_leftovers(self.repo)
                gaia_host.copy_save(saves, backups / operation)
                kept = sorted((p for p in backups.iterdir() if p.is_dir()), key=lambda p: p.stat().st_mtime)
                if keep > 0:
                    for old in kept[:-keep]:
                        try:
                            shutil.rmtree(old)
                        except OSError as prune_error:
                            self.record(backup_warning='could not prune old backup %s: %s' % (old.name, str(prune_error)[:200]))
            except BaseException as error:  # reported by finish_backup
                worker.error = error
        worker = threading.Thread(target=copy, name='handover-backup', daemon=True)
        worker.error = None
        worker.start()
        return worker

    def finish_backup(self, worker):
        """Wait for the backup; a failed one stops the handover before the switch."""
        if self.read_state().get('phase') == 'loading the standby':
            self.record(phase='finishing the backup')
        worker.join()
        if worker.error is not None:
            raise RuntimeError('the save could not be backed up: %s' % worker.error)

    def stop_if_killed(self, operation):
        reason = self.killed_during(operation)
        if reason:
            raise RuntimeError('%s: the region stays stopped' % reason)

    def stop_standby(self, port, pid=None):
        pid = self.platform.server_pid(port) or pid
        if pid:
            try:
                self.platform.kill_tree(pid, expect=self.world_expect())
            except (OSError, Unverified) as error:  # already gone, or not a world: left running
                self.log({'standby_not_ended': str(error)[:300], 'port': port})
        return pid

    def latest_revision(self):
        """Fetch the group's remote, then the group revision this region should run."""
        group = load_group(self.config['group_config'])
        if self.bounded_by_mainland(group):
            latest = self.configured_revision(group)
            self.require_forward_update(group, latest)
            return latest
        pinned = group.get('mainland_match_revision')
        if pinned and self.config['region'] == group['mainland']:
            return pinned  # the operator explicitly left the mainland on this build during a match
        # Regions starting together share the repository; a fetch that meets
        # another region's ref lock is retried.
        for attempt in range(3):
            try:
                fetch_remote(group, self.platform)
                break
            except Refused:
                if attempt == 2:
                    raise
                self.platform.sleep(5)
        return self.configured_revision(group)

    def check_update(self):
        """Compare this region's build with the group's desired revision."""
        group = self.config.get('_group') or load_group(self.config['group_config'])
        if self.bounded_by_mainland(group):
            current = self.built_revision()
            available = None
            try:
                available = self.configured_revision(group)
                self.require_forward_update(group, available)
                if not current:
                    return dict(component='server', region=self.config['region'], current=None, available=available,
                                behind=0, can_update=False, reason='the installed build is unknown')
            except MainlandUpdateDeferred as delay:
                return dict(component='server', region=self.config['region'], current=current, available=available,
                            behind=0, can_update=False, reason=str(delay))
        else:
            fetch_remote(group, self.platform)
            available = self.configured_revision(group)
            # The checkout can move before an update successfully compiles the region.
            current = self.built_revision() or self.git_text(['rev-parse', 'HEAD'], self.repo)
        answer = self.update_answer(current, available, group['repository'])
        return dict(answer, region=self.config['region'])

    def mainland_match_can_install(self, group, revision):
        if group.get('mainland_match_revision') != revision or self.region_kind(group) == 'GATEWAY':
            return True
        current = self.built_revision()
        if not current:
            return False
        code, _ = self.platform.run([self.config['git'], 'merge-base', '--is-ancestor', current, revision],
                                    cwd=group['repository'], timeout=60)
        return code == 0

    def do_refresh(self, operation):
        """A restart of an always-up region (the gateway, the tutorial) installs the build
        staged beside it, even when the group has moved on since: compiling the newer
        revision with the world stopped kept the TDM front door shut for 35 seconds
        (2026-11-21). The newer revision is staged beside it next and installed by the
        next empty restart. Other regions, or one with nothing staged, refresh as before."""
        group = load_group(self.config['group_config'])
        pinned = group.get('mainland_match_revision')
        if pinned and not self.mainland_match_can_install(group, pinned):
            current = self.built_revision()
            if not current:
                raise Refused('the installed build is unknown; a safe mainland match is not possible')
            self.record(phase='keeping a newer or diverged build during mainland match', revision=current)
            return
        if self.bounded_by_mainland(group):
            current = self.built_revision()
            try:
                revision = self.configured_revision(group)
                self.require_forward_update(group, revision)
                if revision == current:
                    self.record(phase='build is current', revision=current)
                else:
                    self.do_update(operation, revision=revision)
            except (MainlandUpdateDeferred, OceanUpdateDeferred) as delay:
                if not current:
                    raise
                self.record(phase='keeping the current build', revision=current, update_deferred=str(delay))
            return
        if self.region_kind() == 'OCEANIC':
            current = self.built_revision()
            try:
                revision = self.latest_revision()
                if not HEX40.fullmatch(revision or ''):
                    raise RuntimeError('could not read the latest ocean revision')
            except (Refused, OSError, RuntimeError, subprocess.SubprocessError) as error:
                if not current:
                    raise
                self.record(phase='ocean refresh unavailable; keeping the current build', revision=current,
                            update_deferred=str(error)[:240])
                return
            if revision == current:
                self.record(phase='build is current', revision=current)
                return
            try:
                self.do_update(operation, revision=revision)
            except OceanUpdateDeferred as delay:
                if not current:
                    raise
                # 'start' (including forced recovery after a stop) still starts
                # the verified build, rather than staying down behind the policy.
                self.record(phase='keeping the current ocean build', revision=current, update_deferred=str(delay))
            return
        prefer_staged = (self.always_up() or not group['persistent']
                         or (self.read_state().get('action') == 'start' and self.has_compile_priority()))
        staged = self.staged_revision() if prefer_staged else None
        if staged and self.update_pending():
            group = load_group(self.config['group_config'])
            region = next(r for r in group['regions'] if r['id'] == self.config['region'])
            self.record(phase='installing the staged build', revision=staged)
            prepare_tree(group, region, self.repo, staged, self.platform, self.config['git'], compiles=False)
            if self.platform.listening(self.config['port']):
                raise RuntimeError('the region started during the update; not installing')
            if self.install_staged(staged):
                self.record_build(staged, DMB_SLOTS[0])
                self.record(phase='compiled', revision=staged, map=region.get('map'), staged=True)
                return
        return super().do_refresh(operation)

    def do_update(self, operation, revision=None):
        """Check out the group's revision in this region's worktree and compile region.dme."""
        group = load_group(self.config['group_config'])
        region = next(r for r in group['regions'] if r['id'] == self.config['region'])
        git, path = self.config['git'], self.repo
        self.record(phase='checking out')
        revision = self.configured_revision(group) if revision is None else revision
        if not self.mainland_match_can_install(group, revision):
            raise MainlandUpdateDeferred('the mainland match cannot replace a newer, diverged, or unknown build')
        bounded = self.bounded_by_mainland(group)
        self.require_mainland_update_ready(group, revision)
        self.require_forward_update(group, revision)
        self.require_ocean_update_ready(group, revision)
        if bounded:
            if self.built_revision() == revision:
                self.record(phase='build is current', revision=revision)
                return
            if self.staged_revision() != revision:
                self.wait_for_build(operation)
            self.require_mainland_update_ready(group, revision)
            if self.staged_revision() != revision:
                raise MainlandUpdateDeferred('the mainland target changed while waiting for the staged build; try the update again')
        prepare_tree(group, region, path, revision, self.platform, git, compiles=False)
        if self.platform.listening(self.config['port']):
            raise RuntimeError('the region started during the update; not compiling')
        if self.install_staged(revision):
            self.record_build(revision, DMB_SLOTS[0])
            self.record(phase='compiled', revision=revision, map=region.get('map'), staged=True)
            return
        if bounded:
            raise MainlandUpdateDeferred('the staged build changed before install; the current build was kept')
        # Val (2026-11-15): updating every stopped region at once ran twelve DreamMakers side by
        # side and Jungle's died right after "loading interface/skin.dmf", with no error line.
        # The update now takes the group's compile slot like a stage does, and a compiler that
        # died before reporting any result is run once more.
        with self.group_slot('compile.lock', 'compile', self.record, 7200):
            taken = ready_shared_build(group, region, revision)
            if taken:
                if self.platform.listening(self.config['port']):
                    raise RuntimeError('the region started during the update; not installing')
                publish_compile_outputs(taken, path)
                self.sync_staged_manifest(group, taken)
            else:
                self.compile_here(group, region, revision)
        self.record_build(revision, DMB_SLOTS[0])
        self.record(phase='compiled', revision=revision, map=region.get('map'))

    def compile_here(self, group, region, revision):
        """Compile the region's build and put it in its worktree. The caller holds the compile slot."""
        git, path = self.config['git'], self.repo
        self.record(phase='compiling', revision=revision)
        build, lands = path, None
        if shared_compiles(group):
            build = shared_compile_tree(group, revision, self.platform, git)
            prepare_tree(group, region, build, revision, self.platform, git)
            lands = prepare_shared_build(group, region, build)
        else:
            fill_modules(build, self.platform, git)
        if game_profile(group).get('prebuild'):
            self.record(phase='building %s' % ' and '.join(game_profile(group)['prebuild']), revision=revision)
            prebuild_tree(group, build, self.platform)
            self.record(phase='compiling', revision=revision)
        for attempt in range(2):
            before = dmb_mtime(build / 'region.dmb')
            code, out = gaia_host.run_with_env(
                self.platform.run,
                [self.config['compiler'], 'region.dme'],
                env=gaia_host.byond_env(self.config, work_dir=build),
                cwd=build,
                timeout=1800,
                low_priority=True,
            )
            if compile_succeeded(code, out, build / 'region.dmb', before):
                break
            if attempt or compile_reported(out):
                raise RuntimeError('compile failed: ' + out.strip()[-300:])
            self.record(phase='compiling (the compiler stopped without a result; trying again)',
                        revision=revision)
        if build != path:
            if self.platform.listening(self.config['port']):
                raise RuntimeError('the region started during the compile; not installing')
            publish_compile_outputs(build, path)
            copy_prebuilt(group, build, path)
        pack_out_dir = group.get('asset_pack_out_dir')
        if pack_out_dir:
            self.record(phase='packing assets', revision=revision)
            import asset_packs
            out_root = Path(pack_out_dir)
            if not out_root.is_absolute():
                out_root = (Path(group['repository']).resolve() / out_root).resolve()
            try:
                asset_packs.build_and_sync_packs(
                    build,
                    out_root,
                    base_url=group.get('asset_pack_base_url'),
                    config_path=group.get('asset_pack_config', asset_packs.DEFAULT_CONFIG_REL),
                    manifest_dest=self.region_manifest_dest(group),
                    run=self.platform.run,
                    r2_config=group.get('asset_pack_r2'),
                    default_game=default_r2_game_slug(group),
                )
            except asset_packs.AssetPackError as error:
                raise RuntimeError('asset packing failed: %s' % error)
        if lands:
            finish_shared_build(group, build, revision, lands, self.region_manifest_dest(group) if pack_out_dir else None)


def dmb_mtime(path):
    try:
        return path.stat().st_mtime_ns
    except OSError:
        return None


def compile_succeeded(code, out, dmb, before):
    """A clean compile: '0 errors' and a .dmb written by it. DreamMaker 516.1693 can crash on
    exit ("double free or corruption") after saving a clean build; that non-zero exit counts
    as success when the output reports the saved .dmb with 0 errors."""
    if '0 errors' not in (out or '') or dmb_mtime(dmb) is None:
        return False
    if code == 0:
        return True
    return dmb_mtime(dmb) != before and bool(re.search(r'\.dmb - 0 errors', out))


def compile_reported(out):
    """Whether DreamMaker got as far as reporting a result ("N errors"); a compiler that was
    killed or crashed while loading leaves only its loading lines."""
    return bool(re.search(r'\d+ errors?\b', out or ''))


# A checkout ended at its timeout leaves its worktree's index.lock behind, and every
# later checkout there then fails with "index.lock: File exists" (ten regions on
# 2026-11-22, after parallel checkouts of 148 commits ran past 600 s). No checkout
# holds the lock this long, so an older one is a leftover.
STALE_INDEX_LOCK_SECONDS = 1800
CHECKOUT_TIMEOUT_SECONDS = 1800


def worktree_index_lock(path):
    """The index.lock git takes for the worktree at path, or None when it cannot tell."""
    dotgit = Path(path) / '.git'
    try:
        if dotgit.is_dir():
            return dotgit / 'index.lock'
        text = dotgit.read_text(encoding='utf-8').strip()
    except OSError:
        return None
    if not text.startswith('gitdir:'):
        return None
    gitdir = Path(text[len('gitdir:'):].strip())
    if not gitdir.is_absolute():
        gitdir = Path(path) / gitdir
    return gitdir / 'index.lock'


def checkout_revision(path, revision, platform, git):
    """git checkout --force --detach revision in path, clearing an index.lock left by a
    checkout that was ended (here at its timeout, or earlier by a killed worker)."""
    lock = worktree_index_lock(path)
    if lock is not None:
        try:
            if time.time() - lock.stat().st_mtime > STALE_INDEX_LOCK_SECONDS:
                lock.unlink()
        except OSError:
            pass
    code, out = platform.run([git, 'checkout', '--force', '--detach', revision], cwd=path,
                             timeout=CHECKOUT_TIMEOUT_SECONDS)
    if code == gaia_host.TIMED_OUT and lock is not None:
        try:
            lock.unlink()  # its git was ended with the timeout, so nothing holds it
        except OSError:
            pass
    return code, out


def fill_modules(path, platform, git):
    """The submodules of a group worktree at their recorded commits; nothing without any."""
    if (path / '.gitmodules').is_file():
        source_modules.populate(path, platform.run, git, force=True, sleep=platform.sleep)


def shared_compile_tree(group, revision, platform, git):
    """Prepare the one disposable source checkout. The caller holds the group compile slot."""
    staging = Path(group['root']).absolute().resolve() / '.staging'
    path = staging / '.compile-source'
    if (staging.resolve() != staging or path.resolve() != path or
            path == Path(group['repository']).resolve()):
        raise RuntimeError('shared compiler must use its dedicated, non-linked staging directory')
    staging.mkdir(parents=True, exist_ok=True)
    if not (path / '.git').is_file():
        if path.exists() and (not path.is_dir() or any(path.iterdir())):
            raise RuntimeError('shared compiler directory exists and is not a linked worktree')
        code, out = platform.run([git, 'worktree', 'add', '--detach', str(path), revision],
                                 cwd=group['repository'], timeout=600)
        if code:
            raise RuntimeError('shared compiler worktree failed: ' + out.strip()[-300:])
    # Never clean a different repository or a live worktree reached via a link.
    def git_path(cwd, option):
        code, out = platform.run([git, 'rev-parse', '--path-format=absolute', option], cwd=cwd, timeout=60)
        return Path(out.strip()).resolve() if not code and out.strip() else None

    common = git_path(group['repository'], '--git-common-dir')
    if (not common or common != git_path(path, '--git-common-dir') or
            git_path(path, '--show-toplevel') != path):
        raise RuntimeError('shared compiler is not a worktree of the configured repository')
    code, out = platform.run([git, 'clean', '-ffdx'], cwd=path, timeout=600)
    if code:
        raise RuntimeError('could not clean the shared compiler checkout: ' + out.strip()[-300:])
    return path


def publish_compile_outputs(source, destination, slot=DMB_SLOTS[0], validate=None):
    """Copy both outputs to temporary files before touching either destination file."""
    destination.mkdir(parents=True, exist_ok=True)
    temporaries = []
    def copy_for_publish(path):
        with tempfile.NamedTemporaryFile(dir=destination, prefix='.shared-build-', delete=False) as handle:
            temporary = Path(handle.name)
        temporaries.append(temporary)
        shutil.copy2(path, temporary)
        return temporary

    dmb, rsc = destination / slot, destination / (slot[:-4] + '.rsc')
    try:
        new_dmb = copy_for_publish(source / 'region.dmb')
        new_rsc = copy_for_publish(source / 'region.rsc')
        old_rsc = copy_for_publish(rsc) if rsc.is_file() else None
        if validate is not None and not validate():
            return False
        gaia_host.replace_file(new_rsc, rsc)
        try:
            gaia_host.replace_file(new_dmb, dmb)
        except OSError:
            if old_rsc:
                gaia_host.replace_file(old_rsc, rsc)
            else:
                rsc.unlink(missing_ok=True)
            raise
        return True
    finally:
        for temporary in temporaries:
            temporary.unlink(missing_ok=True)


def prepare_tree(group, region, path, revision, platform, git, live=False, compiles=True):
    """Check a region's worktree (or its staging worktree) out at revision and write
    everything its compile needs: submodules, overlays, the persistent config, rust_g and
    region.dme.

    live: the world is still running from this worktree (a TDM battle taking an update
    between rounds), so rust_g, which it has loaded, is replaced only when it changed.
    compiles=False: the build comes from another tree, so a submodule that cannot be
    fetched is reported and does not hold up a start or an install."""
    config = path / game_profile(group)['config_dir'] / 'config.txt'
    before = config.read_bytes() if config.is_file() else None
    try:
        write_tree(group, region, path, revision, platform, git, live, compiles)
    except BaseException:
        # A checkout that stops halfway (a file Windows holds) has already put the repository's
        # config.txt back, which never saves. The next world here would start with it: Gaia ran
        # with saving off from 9 PM on 2026-12-21.
        try:
            write_region_settings(group, region, path, platform, git)
        except (OSError, RuntimeError):
            if before is not None:
                config.write_bytes(before)
        raise


def write_region_settings(group, region, path, platform, git):
    """Put the repository's config.txt back in a region's worktree, then the host's own
    settings over it. Returns what the overlays copied."""
    config = game_profile(group)['config_dir'] + '/config.txt'
    code, out = platform.run([git, 'checkout', '--force', 'HEAD', '--', config], cwd=path, timeout=120)
    if code != 0:
        raise RuntimeError('could not restore %s: %s' % (config, out.strip()[-300:]))
    copied = apply_overlays(group, region, path)
    if group.get('game', 'civ13') == 'ps13':
        ps13_config(group, region, path)
    elif group.get('game', 'civ13') != 'kepler':
        region_mode_config(group, region, path / 'config' / 'config.txt')
    return copied


def saving_turned_off(group, region, path):
    """True when a region whose world must save has a config.txt that turns saving off."""
    if (group.get('game', 'civ13') != 'civ13' or not group['persistent'] or region.get('reset_minutes')
            or region['kind'] in ('TUTORIAL', 'GATEWAY')):
        return False
    config = path / 'config' / 'config.txt'
    lines = config.read_text(encoding='utf-8').splitlines() if config.is_file() else []
    return 'SKIP_PERSISTENCE_SAVING' in [config_key(line) for line in lines]


def write_tree(group, region, path, revision, platform, git, live, compiles=True):
    """The steps of prepare_tree."""
    # --force: the region's config/config.txt override below is rewritten every update.
    code, out = checkout_revision(path, revision, platform, git)
    if code != 0:
        raise RuntimeError('checkout failed: ' + out.strip()[-300:])
    try:
        fill_modules(path, platform, git)
    except source_modules.ModulesUnavailable as error:
        if compiles and not live:
            raise
        print(json.dumps({'region': region['id'], 'submodules': str(error)[:300]}), file=sys.stderr, flush=True)
    apply_overlays(group, region, path)
    if group.get('game', 'civ13') == 'ps13':
        prepare_ps13_tree(group, region, path)
        return
    if group.get('game', 'civ13') == 'kepler':
        prepare_kepler_tree(group, region, path)
        return
    (path / 'config').mkdir(exist_ok=True)
    region_mode_config(group, region, path / 'config' / 'config.txt')
    if group.get('rust_g'):
        target = path / Path(group['rust_g']).name
        if not live:
            shutil.copyfile(group['rust_g'], target)
        elif not target.is_file() or target.read_bytes() != Path(group['rust_g']).read_bytes():
            # A new file under the name: the running world keeps the one it mapped.
            shutil.copyfile(group['rust_g'], target.with_name(target.name + '.new'))
            gaia_host.replace_file(target.with_name(target.name + '.new'), target)
    include = place_map(group, region, path)
    dme = (path / 'civ13.dme').read_text(encoding='utf-8')
    (path / 'region.dme').write_text(selected_map_dme(dme, include), encoding='utf-8', newline='')


def prepare_ps13_tree(group, region, path):
    """The rest of prepare_tree for a PS13 region: rust_g and dflib beside the world, the world save
    and generation turned on for a fortress slot, the slot's cfg/fortress.json from its
    site, and region.dme as a plain copy of tgstation.dme (PS13 picks no map)."""
    for native_key in ('rust_g', 'dflib'):
        if group.get(native_key):
            target = path / Path(group[native_key]).name
            if not target.is_file() or target.read_bytes() != Path(group[native_key]).read_bytes():
                shutil.copyfile(group[native_key], target.with_name(target.name + '.new'))
                gaia_host.replace_file(target.with_name(target.name + '.new'), target)
    ps13_config(group, region, path)
    (path / 'region.dme').write_bytes((path / game_profile(group)['dme']).read_bytes())


def prepare_kepler_tree(group, region, path):
    """The rest of prepare_tree for a Kepler Station region: optional rust_g beside the world,
    and region.dme as a plain copy of tgstation.dme (Kepler keeps its own config and maps)."""
    if group.get('rust_g'):
        target = path / Path(group['rust_g']).name
        if not target.is_file() or target.read_bytes() != Path(group['rust_g']).read_bytes():
            shutil.copyfile(group['rust_g'], target.with_name(target.name + '.new'))
            gaia_host.replace_file(target.with_name(target.name + '.new'), target)
    (path / 'region.dme').write_bytes((path / game_profile(group)['dme']).read_bytes())


def prebuild_tree(group, path, platform):
    """Run the game's own build targets in a prepared worktree before DreamMaker compiles it
    (GAME_PROFILES prebuild). PS13: tools/build/build tgui storeys. Node comes from the
    worktree's bootstrap (on Linux, the pinned Node is downloaded once into the group's
    .build-cache, shared by every region, unless running on ARM64 with a native system node),
    and the storey converter runs the DreamMaker in byond_bin, or else the group's compiler."""
    targets = game_profile(group).get('prebuild')
    if not targets:
        return
    env = {'TG_BOOTSTRAP_CACHE': str(Path(group['root']) / '.build-cache' / 'bootstrap')}
    if group.get('byond_bin'):
        env['DM_EXE'] = str(Path(group['byond_bin']) / ('dm.exe' if gaia_host._is_windows() else 'DreamMaker'))
        env['PATH'] = group['byond_bin'] + os.pathsep + os.environ.get('PATH', '')
    else:
        env['DM_EXE'] = group['compiler']
    if gaia_host._is_windows():
        argv = ['cmd', '/c', str(Path(path) / 'tools' / 'build' / 'build.bat')] + list(targets)
    else:
        is_arm = platform_mod.machine().lower() in ('aarch64', 'arm64')
        if not (is_arm and shutil.which('node')):
            env['TG_BOOTSTRAP_NODE_LINUX'] = '1'
        env = gaia_host.byond_env(group, work_dir=path, extra_env=env) or env
        argv = ['sh', 'tools/build/build'] + list(targets)
    code, out = gaia_host.run_with_env(platform.run, argv, env=env, cwd=path,
                                       timeout=PREBUILD_SECONDS, low_priority=True)
    if code != 0:
        raise RuntimeError('build step %s failed: %s' % (' '.join(targets), out.strip()[-300:]))


def copy_prebuilt(group, source, destination):
    """Copy the files the game's prebuild wrote in source (GAME_PROFILES prebuilt: PS13's tgui
    bundles and storey maps) into destination, beside the .dmb handed over from there. They are
    gitignored, so a region checkout never has them: without them a PS13 fortress slot found no
    storey map and fell back to a map with no surface (2026-12-16). Returns the copied paths."""
    copied = []
    source, destination = Path(source), Path(destination)
    if source.resolve() == destination.resolve():
        return copied
    for pattern in game_profile(group).get('prebuilt', ()):
        for item in sorted(source.glob(pattern)):
            if not item.is_file():
                continue
            relative = item.relative_to(source)
            target = destination / relative
            target.parent.mkdir(parents=True, exist_ok=True)
            temporary = target.with_name(target.name + '.staged')
            shutil.copy2(item, temporary)
            os.replace(temporary, target)
            copied.append(relative.as_posix())
    return copied


def served_by_group(group):
    """The parent group named by group['served_by'], or None when absent or unreadable."""
    served_by = group.get('served_by')
    if type(served_by) is not str or not served_by:
        return None
    try:
        return load_group(served_by)
    except (OSError, ValueError, Refused):
        return None


def ps13_config(group, region, path):
    """After the overlays: each PS13 world's Fortress Mode role (the lobby, a fortress or plain rounds),
    the address players are sent to between them, a fortress's generation and world save
    lines in cfg/config.txt, and a fixed fortress's cfg/fortress.json from its site. A
    slot without a site keeps the cfg/fortress.json ps13_slots wrote for the fortress it
    holds; the lobby has none."""
    config = path / 'cfg' / 'config.txt'
    text = config.read_text(encoding='utf-8') if config.exists() else ''
    lines = 'FORTRESS_ROLE %s\n' % {'PS13_LOBBY': 'lobby', 'PS13_ROUND': 'round'}.get(region['kind'], 'fort')
    if group.get('public_host'):
        lines += 'FORTRESS_PUBLIC_ADDRESS %s\n' % group['public_host']
    relay_group = group if group.get('relay_port') else served_by_group(group)
    relay_token_path = path / 'cfg' / 'relay-token.txt'
    if relay_group and relay_group.get('relay_port') and relay_group.get('relay_control_port') and relay_group.get('public_host'):
        rs = relay_settings(relay_group)
        lines += 'FORTRESS_RELAY_ADDRESS %s\nFORTRESS_RELAY_CONTROL %s\n' % (rs['relay'], rs['relay_control'])
        relay_token_path.parent.mkdir(parents=True, exist_ok=True)
        relay_token_path.write_text(relay_token(relay_group) + '\n', encoding='utf-8')
    else:
        relay_token_path.unlink(missing_ok=True)
    if region['kind'] == 'PS13_FORT':
        lines += 'ENABLE_GENERATION\n' + ('PERSISTENT_WORLD\n' if group['persistent'] else '#PERSISTENT_WORLD\n')
    elif region['kind'] == 'PS13_ROUND':
        lines += 'ENABLE_GENERATION\n#PERSISTENT_WORLD\n'
    text = merge_config(text, lines)
    config.parent.mkdir(parents=True, exist_ok=True)
    config.write_text(text, encoding='utf-8')
    site = path / 'cfg' / 'fortress.json'
    if region['kind'] == 'PS13_FORT' and region.get('site'):
        site.write_text(json.dumps(region['site'], indent=2) + '\n', encoding='utf-8')
    elif region['kind'] != 'PS13_FORT':
        site.unlink(missing_ok=True)


def _extract_bot_query_lines(text):
    """Derive non-broadcast DISCORD_BOT_ADDRESS / DISCORD_BOT_KEY lines from config.local.txt text, or None."""
    values = {}
    can_fire = True
    for raw in text.splitlines():
        line = raw.strip()
        if not line:
            continue
        if line.startswith('#'):
            off = commented_key(line)
            if off == 'WEBHOOK_CAN_FIRE' and ' ' not in line:
                can_fire = False
            elif off in ('WEBHOOK_ADDRESS', 'WEBHOOK_KEY') and ' ' not in line:
                values.pop(off, None)
            continue
        key = config_key(line)
        if key == 'WEBHOOK_CAN_FIRE':
            can_fire = True
        elif key in ('WEBHOOK_ADDRESS', 'WEBHOOK_KEY'):
            parts = line.split(None, 1)
            if len(parts) == 2 and parts[1].strip():
                values[key] = parts[1].strip()
            else:
                values.pop(key, None)
    if not can_fire or not values.get('WEBHOOK_ADDRESS') or not values.get('WEBHOOK_KEY'):
        return None
    return 'DISCORD_BOT_ADDRESS %s\nDISCORD_BOT_KEY %s\n' % (values['WEBHOOK_ADDRESS'], values['WEBHOOK_KEY'])


def _local_blocks_bot_query(local_texts):
    """Return True when the receiving world's config.local.txt overlays opt out of webhooks
    (#WEBHOOK_CAN_FIRE) or directly configure/disable DISCORD_BOT_ADDRESS or DISCORD_BOT_KEY,
    so the derived front-door address and key are treated as a single atomic grant."""
    webhooks_disabled = False
    for text in local_texts:
        for raw in text.splitlines():
            line = raw.strip()
            if not line:
                continue
            if line.startswith('#'):
                off = commented_key(line)
                if off == 'WEBHOOK_CAN_FIRE' and ' ' not in line:
                    webhooks_disabled = True
                elif off in ('DISCORD_BOT_ADDRESS', 'DISCORD_BOT_KEY') and ' ' not in line:
                    return True
                continue
            key = config_key(line)
            if key == 'WEBHOOK_CAN_FIRE':
                webhooks_disabled = False
            elif key in ('DISCORD_BOT_ADDRESS', 'DISCORD_BOT_KEY'):
                return True
    return webhooks_disabled


def _bot_query_lines_for_group(group):
    """Non-broadcast bot query settings derived from one group's front-door or overlay bot link, or None."""
    texts = []
    try:
        if group.get('overlay'):
            shared = Path(group['overlay']) / LOCAL_CONFIG
            if shared.is_file():
                texts.append(shared.read_text(encoding='utf-8-sig'))
        link = front_link_file(group)
        if link and link.is_file():
            texts.append(link.read_text(encoding='utf-8-sig'))
        front = front_dir(group) / 'config.local.txt'
        if front.is_file():
            texts.append(front.read_text(encoding='utf-8-sig'))
    except OSError:
        pass
    return _extract_bot_query_lines('\n'.join(texts)) if texts else None


def bot_query_config_lines(group, region):
    """Non-broadcast DISCORD_BOT_ADDRESS / DISCORD_BOT_KEY lines for Civ13 worlds that do not
    receive the front door's broadcast webhooks (non-front-door regions behind a gateway, and
    beside servers served by a main group), so Discord play entry, account linking and in-game
    verification still reach the bot without duplicating chat or save webhooks."""
    if group.get('game', 'civ13') != 'civ13':
        return None
    if not group.get('served_by') and region['id'] == front_region(group):
        return None
    if region['id'] != front_region(group):
        lines = _bot_query_lines_for_group(group)
        if lines:
            return lines
    if group.get('served_by'):
        try:
            return _bot_query_lines_for_group(load_group(group['served_by']))
        except (OSError, ValueError, KeyError, TypeError):
            return None
    return None


def apply_overlays(group, region, path):
    """Copy the group's overlay folder, then the region's, over the region's worktree.

    An overlay holds what git does not: config/host.txt, native DLLs and their
    settings, and config/config.local.txt, the host's own lines for config/config.txt
    (see merge_config). It is copied after every checkout, so a forced checkout
    never loses it. A file whose copy already matches is left alone, so a DLL a
    running world has loaded is not rewritten. Returns the copied paths.
    """
    copied, local = [], []
    for source in (group.get('overlay'), region.get('overlay')):
        if not source:
            continue
        source = Path(source)
        if not source.is_absolute() or not source.is_dir():
            raise RuntimeError('overlay %s is not an absolute folder' % source)
        files = sorted(p for p in source.rglob('*') if p.is_file())
        for item in files:
            relative = item.relative_to(source).as_posix()
            if relative in GENERATED or relative.split('/')[0] in ('map_saves', '.git', 'data'):
                raise RuntimeError('overlay %s must not contain %s' % (source, relative))
        for item in files:
            relative = item.relative_to(source)
            if relative.as_posix() in (LOCAL_CONFIG, '%s/config.local.txt' % game_profile(group)['config_dir']):
                local.append(item)
                continue
            if KEPT_COPY.search(item.name):
                continue  # the launcher's and config-migrate's kept copies stay in the overlay
            target = path / relative
            if target.is_file() and filecmp.cmp(item, target, shallow=False):
                continue
            target.parent.mkdir(parents=True, exist_ok=True)
            try:
                shutil.copy2(item, target)
            except PermissionError:
                raise RuntimeError('%s is in use (is the region running?); stop it and try again' % relative.as_posix())
            copied.append(relative.as_posix())
    # The front door's own lines (the bot link) follow whichever region is the front door. In a
    # Pocket Stronghold group every world takes them: the lobby and each fortress slot post their
    # own chat and fortress events to the bot's Fortress Mode server (CivilizationBot
    # docs/shard-group.md), and read Discord's SQL/discord2*.txt files themselves.
    front = front_dir(group) / 'config.local.txt'
    every_world = group.get('game', 'civ13') == 'ps13'
    if (every_world or region['id'] == front_region(group)) and front.is_file():
        local.append(front)
    # The chat translator is Civ13's; PS13 has no such setting.
    translator = translator_config_line(group) if group.get('game', 'civ13') == 'civ13' else None
    asset_lines = asset_pack_config_lines(group)
    bot_query = bot_query_config_lines(group, region)
    local_texts = [(item, item.read_text(encoding='utf-8-sig')) for item in local]
    if bot_query and _local_blocks_bot_query([body for _, body in local_texts]):
        bot_query = '#DISCORD_BOT_ADDRESS\n#DISCORD_BOT_KEY\n'
    if local_texts or translator or asset_lines or bot_query:
        config = path / game_profile(group)['config_dir'] / 'config.txt'
        text = config.read_text(encoding='utf-8') if config.exists() else ''
        # The group's translator, asset stream defaults, and derived bot query link first, so a host's own config.local.txt line wins.
        if translator:
            text = merge_config(text, translator)
        if asset_lines:
            text = merge_config(text, asset_lines)
        if bot_query:
            text = merge_config(text, bot_query)
        for item, body in local_texts:
            try:
                text = merge_config(text, body)
            except ValueError as error:
                raise RuntimeError('%s: %s' % (item, error))
        config.parent.mkdir(parents=True, exist_ok=True)
        config.write_text(text, encoding='utf-8')
        copied.append(LOCAL_CONFIG)
    if write_operator_agent(group, path):
        copied.append(AGENT_CONTROL)
    return copied


def asset_pack_config_lines(group):
    """ASSET_CDN_BASE_URL and ASSET_MANIFEST_PATH lines for Civ13, PS13, and Kepler config.txt when
    asset_pack_out_dir or asset_pack_base_url is configured on the group."""
    lines = []
    base_url = group.get('asset_pack_base_url')
    if isinstance(base_url, str) and base_url.strip():
        lines.append('ASSET_CDN_BASE_URL ' + base_url.strip().rstrip('/'))
    if group.get('asset_pack_out_dir'):
        import asset_packs
        manifest_rel = group.get('asset_pack_manifest_dest') or asset_packs.DEFAULT_MANIFEST_DEST_REL
        lines.append('ASSET_MANIFEST_PATH ' + str(manifest_rel).replace('\\', '/'))
    return '\n'.join(lines) if lines else None


def config_key(line):
    """The setting a config.txt line sets, as config.load reads it (upper case), or None."""
    line = line.strip()
    if not line or line.startswith('#'):
        return None
    return line.split(' ', 1)[0].upper()


def commented_key(line):
    """The setting a commented-out config.txt line would set ("#WEBHOOK_KEY"), or None.
    Prose comments ("# text", "## text") have a space or a second # after the first."""
    line = line.strip()
    if not line.startswith('#') or not CONFIG_NAME.match(line[1:].split(' ', 1)[0]):
        return None
    return line[1:].split(' ', 1)[0].upper()


def merge_config(base, overrides):
    """Apply a host's config.local.txt to the repository's config.txt.

    Each line of overrides is one of:
      KEY value / KEY  set the setting: replaces its active line, else uncomments its
                       commented line, else is added at the end;
      #KEY             turn the setting off: comments out its active lines;
      blank, "# text"  ignored (comments).
    Everything the host does not name keeps the repository's value, so new settings
    and changed defaults on master still arrive.
    """
    lines = base.splitlines()
    added = []
    for raw in overrides.splitlines():
        text = raw.strip()
        if not text:
            continue
        if text.startswith('#'):
            key = commented_key(text)
            if key is None or ' ' in text:
                continue  # a comment
            lines = ['#' + line.strip() if config_key(line) == key else line for line in lines]
            added = [line for line in added if config_key(line) != key]
            continue
        key = text.split(' ', 1)[0]
        if not CONFIG_NAME.match(key):
            raise ValueError('%r is not a config setting line' % raw)
        key = key.upper()
        active = [i for i, line in enumerate(lines) if config_key(line) == key]
        if active:
            lines[active[0]] = text
            for i in active[1:]:
                lines[i] = '#' + lines[i].strip()
            continue
        if any(config_key(line) == key for line in added):
            added = [text if config_key(line) == key else line for line in added]
            continue
        commented = next((i for i, line in enumerate(lines) if commented_key(line) == key), None)
        if commented is not None:
            lines[commented] = text
        else:
            added.append(text)
    if added:
        lines += ['', '## Host settings (config.local.txt)'] + added
    return '\n'.join(lines) + '\n'


def active_settings(text):
    """config.txt's active lines by setting (the first one config.load acts on last wins, as merge keeps one)."""
    settings = {}
    for line in text.splitlines():
        key = config_key(line)
        if key:
            settings[key] = line.strip()
    return settings


def overrides_for(base, full):
    """The config.local.txt lines that turn base (the repository's config.txt) into full
    (a whole config.txt an overlay used to carry). Comments are not compared."""
    want, have = active_settings(full), active_settings(base)
    lines = [want[key] for key in want if have.get(key) != want[key]]
    lines += ['#' + key for key in have if key not in want]
    return lines


def migrate_config(group, platform=None):
    """Turn each overlay's whole config/config.txt into a config/config.local.txt that
    holds only its differences from the repository's config.txt at the group revision.
    The old file is kept beside it as config.txt.migrated. Refuses an overlay that
    already has a config.local.txt, or whose result would not reproduce its settings."""
    platform = platform or Platform()
    code, out = platform.run([group['git'], 'rev-parse', group['revision']], cwd=group['repository'], timeout=60)
    revision = out.strip().splitlines()[-1] if code == 0 and out.strip() else ''
    if not HEX40.match(revision):
        raise Refused('could not resolve the group revision')
    shown = subprocess.run([group['git'], 'show', revision + ':config/config.txt'], cwd=group['repository'],
                           stdin=subprocess.DEVNULL, capture_output=True, timeout=60)
    if shown.returncode != 0:
        raise Refused('could not read config/config.txt at %s' % revision)
    base = shown.stdout.decode('utf-8')
    done, refused = {}, {}
    sources = [group.get('overlay')] + [r.get('overlay') for r in local_regions(group)]
    for source in dict.fromkeys(s for s in sources if s):
        full, local = Path(source) / 'config' / 'config.txt', Path(source) / LOCAL_CONFIG
        if not full.is_file():
            continue
        if local.exists():
            refused[source] = '%s already exists' % LOCAL_CONFIG
            continue
        text = full.read_text(encoding='utf-8-sig')
        lines = overrides_for(base, text)
        try:
            reproduced = active_settings(merge_config(base, '\n'.join(lines))) == active_settings(text)
        except ValueError:
            reproduced = False
        if not reproduced:
            refused[source] = 'the overrides would not reproduce config.txt; move it by hand'
            continue
        header = ['# Host settings merged over the repository config/config.txt on every update',
                  '# (scripts/shard-group/README.md). "KEY value" sets, "#KEY" turns a setting off.']
        local.write_text('\n'.join(header + lines) + '\n', encoding='utf-8')
        os.replace(full, full.with_name('config.txt.migrated'))  # KEPT_COPY: not copied into regions
        done[source] = lines
    return {'revision': revision, 'done': done, 'refused': refused}


def apply_config(group, region_id=None, platform=None):
    """Write the overlays and config.local.txt into set-up regions without a checkout
    or compile. The region's config/config.txt is first restored from its checkout.
    A world reads config.txt when it starts, so the change takes effect at its next
    restart; host.txt is read at each login. The mainland, start region and `mines` in each
    region's config/shard_region.json are brought up to the group config too, so a
    world started later agrees with the coordinator (running worlds take both from
    their transfer agent within a minute)."""
    platform = platform or Platform()
    if region_id is not None:
        chosen = [r for r in group['regions'] if r['id'] == region_id]
        if not chosen:
            raise Refused('no region %s in the group' % region_id)
        if is_remote_region(group, chosen[0]):
            raise Refused('region %s belongs to host %s, not %s' % (region_id, region_owner(group, chosen[0]), this_host(group)))
    else:
        chosen = local_regions(group)
    done, refused = {}, {}
    for region in chosen:
        path = region_dir(group, region['id'])
        if not (path / '.git').exists():
            refused[region['id']] = 'the region is not set up; run setup first'
            continue
        try:
            copied = write_region_settings(group, region, path, platform, group['git'])
        except (RuntimeError, OSError) as error:
            refused[region['id']] = str(error)
            continue
        done[region['id']] = {'copied': copied, 'running': platform.listening(region['port']),
                              'shard_region': refresh_shard_region(group, path)}
    return done, refused


def refresh_shard_region(group, path):
    """Rewrite the mainland, start region and group options `mines` and `ruins` of a region's
    config/shard_region.json when the group config changed them, so the option can be
    turned on without stopping every region for setup (a world reads it when it starts).
    True when the file changed; None without one."""
    target = path / 'config' / 'shard_region.json'
    if not target.exists():
        return None
    settings = json.loads(target.read_text(encoding='utf-8'))
    wanted = {'mainland': group['mainland'], 'start_region': group['start_region']}
    for option in ('mines', 'ruins'):
        if option in group:
            wanted[option] = group[option]
    if all(settings.get(key) == value for key, value in wanted.items()):
        return False
    settings.update(wanted)
    write_json_atomic(target, settings)
    return True


def adopt(group, region_id, source, platform=None):
    """Move a stopped standalone server (such as live Gaia's own checkout) into a region.

    Copies its map_saves, checking every file's SHA-256, and the runtime state in
    ADOPT_PATHS into the region's worktree. The source is left as it was, so it
    stays a rollback. Refuses unless the source is stopped with a complete save,
    the region is set up, not running and has no save of its own.
    """
    platform = platform or Platform()
    region = next((r for r in group['regions'] if r['id'] == region_id), None)
    if region is None:
        raise Refused('no region %s in the group' % region_id)
    source = Path(source)
    target = region_dir(group, region_id)
    if not (target / '.git').exists():
        raise Refused('region %s is not set up; run setup first' % region_id)
    if source.resolve() == target.resolve():
        raise Refused('the source is the region itself')
    if platform.listening(region['port']):
        raise Refused('region %s is running; stop it first' % region_id)
    saves = source / 'map_saves'
    if not saves.is_dir() or any(p.name.endswith('.lk') for p in saves.iterdir()):
        raise Refused('%s has no map_saves, or the save is still locked (is that server stopped?)' % source)
    if gaia_host.check_save(saves) is None:
        raise Refused('%s has an empty save; there is nothing to adopt' % source)
    destination = target / 'map_saves'
    if destination.exists() and any(destination.iterdir()):
        raise Refused('region %s already has a save; it was not replaced' % region_id)
    if destination.exists():
        destination.rmdir()
    receipt = gaia_host.copy_save(saves, destination)
    (destination / 'backup-receipt.json').unlink()
    copied = []
    for name in ADOPT_PATHS:
        item = source / name
        if item.is_dir():
            skip = ADOPT_SKIP.get(name, ())
            shutil.copytree(item, target / name, dirs_exist_ok=True,
                            ignore=lambda folder, names: [n for n in names if Path(folder) == item and n in skip])
        elif item.is_file():
            (target / name).parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(item, target / name)
        else:
            continue
        copied.append(name)
    return {'region': region_id, 'save': sorted(receipt), 'generation': gaia_host.check_save(destination), 'copied': copied}


def fetch_remote(group, platform=None):
    """git fetch the group's `fetch` remote in the repository, once, before setup or update."""
    if not group.get('fetch'):
        return False
    platform = platform or Platform()
    for attempt in range(FETCH_ATTEMPTS):
        if attempt:
            # 2026-12-07: another fetch in the same checkout held the ref locks ("unable to
            # update local ref") and the day's maintenance was lost on one failed try.
            platform.sleep(FETCH_RETRY_SECONDS * attempt)
        code, out = platform.run([group['git'], 'fetch', group['fetch']], cwd=group['repository'], timeout=600)
        if code == 0:
            return True
    raise Refused('git fetch %s failed: %s' % (group['fetch'], out.strip()[-300:]))


FETCH_ATTEMPTS = 4
FETCH_RETRY_SECONDS = 15


def region_mode_config(group, region, path):
    """Set a region's round mode after its overlays: a tutorial or gateway region never
    saves, even in a persistent group, nor does a server of rounds, and an Outbreak world writes
    its own records instead of a world save; the others follow the group."""
    if region['kind'] in ('TUTORIAL', 'GATEWAY', 'OUTBREAK', 'ROUNDS', 'HOTEL'):
        tutorial_config(path)
    elif group['persistent']:
        persistent_config(path, saving=not region.get('reset_minutes'))
    fixed_battle_map_config(path, group.get('battle_fixed_map'))
    if group['persistent'] and region.get('id'):
        region_map_config(path, region['id'])


def region_map_config(path, region_id):
    """Name the region's land for a shared build (region_maps.py). Written whatever the group's
    shared_build says now: the installed build may be a shared one from before."""
    lines = path.read_text(encoding='utf-8').splitlines() if path.exists() else []
    out = [line for line in lines if line.split(' ', 1)[0] != 'REGION_MAP'] + ['REGION_MAP ' + region_id]
    if out != lines:
        path.write_text('\n'.join(out) + '\n', encoding='utf-8')


def fixed_battle_map_config(path, fixed):
    """Write the group's battle_fixed_map as BATTLE_FIXED_MAP, or drop the line when the
    group has none. The battle then runs that map every round with no vote, and the
    Barracks offers no battle map vote (code/processes/mapswap.dm)."""
    lines = path.read_text(encoding='utf-8').splitlines() if path.exists() else []
    out = [line for line in lines if line.split(' ', 1)[0] != 'BATTLE_FIXED_MAP']
    if fixed:
        out.append('BATTLE_FIXED_MAP ' + fixed)
    if out != lines:
        path.write_text('\n'.join(out) + '\n', encoding='utf-8')


def tutorial_config(path):
    """A tutorial region is an ordinary round that never saves: ALLOWED_GAMEMODES ALL
    (whatever an overlay set) and SKIP_PERSISTENCE_SAVING on."""
    lines = path.read_text(encoding='utf-8').splitlines() if path.exists() else []
    out, skip = [], False
    for line in lines:
        key = line.lstrip('#').strip().split(' ', 1)[0]
        if key == 'ALLOWED_GAMEMODES':
            continue
        if key == 'SKIP_PERSISTENCE_SAVING':
            if not skip:
                out.append('SKIP_PERSISTENCE_SAVING')
                skip = True
            continue
        out.append(line)
    out.append('ALLOWED_GAMEMODES ALL')
    if not skip:
        out.append('SKIP_PERSISTENCE_SAVING')
    path.write_text('\n'.join(out) + '\n', encoding='utf-8')


def persistent_config(path, saving=True):
    """Make a region world a persistent round that saves: ALLOWED_GAMEMODES
    PERSISTENCE, and SKIP_PERSISTENCE_SAVING (on in the repository's development
    config) commented out. A resetting raid world keeps it on (saving=False)."""
    lines = path.read_text(encoding='utf-8').splitlines() if path.exists() else []
    out, found = [], False
    for line in lines:
        key = line.split(' ', 1)[0]
        if key == 'ALLOWED_GAMEMODES':
            line, found = 'ALLOWED_GAMEMODES PERSISTENCE', True
        elif key == 'SKIP_PERSISTENCE_SAVING' and saving:
            line = '#' + line
        out.append(line)
    if not found:
        out.append('ALLOWED_GAMEMODES PERSISTENCE')
    path.write_text('\n'.join(out) + '\n', encoding='utf-8')


def voted_battle_map(group, region, path):
    """The include for a BATTLE region's last voted map, or None.

    The map vote's winner is built by battle_mapswap.py, which records it in the
    region's data/shard-host/rotation.json. Any later update (a start after master
    moved, a watchdog restart, a staged build) builds that map again instead of the
    configured one, so a voted or admin-picked map is not lost to a rebuild. A group's
    battle_fixed_map wins over both: the battle runs that map every round."""
    if region.get('kind') != 'BATTLE':
        return None
    map_id = group.get('battle_fixed_map')
    if not map_id:
        try:
            state = json.loads((region_dir(group, region['id']) / 'data' / 'shard-host' / 'rotation.json').read_text(encoding='utf-8'))
        except (OSError, ValueError):
            return None
        if not isinstance(state, dict) or state.get('state') not in ('ready', 'building'):
            return None
        map_id = state.get('map')
    if type(map_id) is not str or not re.match(r'^[A-Za-z0-9_]{1,64}$', map_id):
        return None
    wanted = map_id.lower() + '.dmm'
    files = sorted(p for p in (path / 'maps').rglob('*.dmm') if p.is_file())
    # As battle_mapswap.find_map: the exact name first, then a partial match.
    found = next((p for p in files if p.name.lower() == wanted), None) or next((p for p in files if wanted in p.name.lower()), None)
    return str(found.relative_to(path)).replace('/', '\\') if found else None


def place_map(group, region, path=None):
    """Return the region.dme include for the region's map, copying an outside map into the worktree."""
    path = path or region_dir(group, region['id'])
    voted = voted_battle_map(group, region, path)
    if voted:
        return voted
    source = Path(region['map'])
    if region['kind'] == 'EXPEDITION':
        # A slot with a land compiles that land; a free slot its placeholder map.
        source = expedition_slots.place_world_file(group, region, path) or source
    if not source.is_absolute():
        if '..' in source.parts or not (path / source).is_file():
            raise RuntimeError('map %s is not a file in the repository' % region['map'])
        return str(source).replace('/', '\\')
    if not source.is_file():
        raise RuntimeError('map %s does not exist' % region['map'])
    target = path / 'maps' / 'regions' / (region['id'] + '.dmm')
    target.parent.mkdir(parents=True, exist_ok=True)
    shutil.copyfile(source, target)
    return 'maps\\regions\\%s.dmm' % region['id']


def setup(group, platform=None, region_id=None):
    """Create each region's worktree and write its config. Refuses while any region is running.

    With region_id, adds or refreshes that one region while the others keep
    running: only it must be stopped and only it gets a new worktree. Every set-up
    region's config is rewritten so it lists the new peer, and existing transfer
    agents and the coordinator enrol it in their stores (see enrol_region). A running
    world reads its config only at startup, so it learns the new region on its next start.
    """
    platform = platform or Platform()
    if region_id is not None:
        target = next((r for r in group['regions'] if r['id'] == region_id), None)
        if target is None:
            raise Refused('no region %s in the group' % region_id)
        if is_remote_region(group, target):
            raise Refused('region %s belongs to host %s, not %s' % (region_id, region_owner(group, target), this_host(group)))
    git, repository = group['git'], group['repository']
    code, out = platform.run([git, 'rev-parse', group['revision']], cwd=repository, timeout=60)
    revision = out.strip().splitlines()[-1] if code == 0 and out.strip() else ''
    if not HEX40.match(revision):
        raise Refused('could not resolve the group revision')
    owned = local_regions(group)
    running = []
    for region in owned:
        if platform.listening(region['port']):
            if region_id is None or region['id'] == region_id:
                raise Refused('region %s is running; stop it before setup' % region['id'])
            running.append(region['id'])
    Path(group['root']).mkdir(parents=True, exist_ok=True)
    made = []
    for region in owned:
        path = region_dir(group, region['id'])
        if region_id is not None and region['id'] != region_id and not (path / '.git').exists():
            continue  # another region not set up yet: left for a full setup
        if not (path / '.git').exists():
            if path.exists() and any(path.iterdir()) and not set_aside_agent_leftovers(path):
                raise Refused('%s exists and is not a region worktree' % path)
            code, out = platform.run([git, 'worktree', 'add', '--detach', str(path), revision], cwd=repository, timeout=600)
            if code != 0:
                raise Refused('worktree for %s failed: %s' % (region['id'], out.strip()[-300:]))
            made.append(region['id'])
        write_region_files(group, region, path)
    result = {'revision': revision, 'created': made, 'regions': [r['id'] for r in owned]}
    if region_id is not None:
        result['region'] = region_id
        result['running'] = running  # their worlds pick up the new peer list on their next start
        result['enrolled'] = enrol_region(group, region_id) if group['transfers'] else []
        if group['relay_port']:
            result['relay_ports'] = relay_add_ports(group)
    return result


def set_aside_agent_leftovers(path):
    """True when path held only what a transfer agent started before setup leaves behind
    (data/shard-host with its settings, log and records) and it was moved aside to
    <name>.agent-leftovers-<time>, so setup can make the worktree. Nothing is deleted."""
    path = Path(path)
    entries = [p for p in path.rglob('*')]
    files = [p for p in entries if p.is_file()]
    state = path / 'data' / 'shard-host'
    if not files or any(state not in f.parents for f in files):
        return False
    if any(f.suffix not in ('.json', '.log', '.pid', '.tmp') for f in files):
        return False
    stamp = time.strftime('%Y%m%d-%H%M%S', time.gmtime())
    target = path.with_name('%s.agent-leftovers-%s' % (path.name, stamp))
    number = 1
    while target.exists():
        number += 1
        target = path.with_name('%s.agent-leftovers-%s-%d' % (path.name, stamp, number))
    path.rename(target)
    return True


def write_region_files(group, region, path):
    """Write everything setup generates for one region: its shard_region.json, tokens,
    transfer agent settings and host config. Safe to repeat; existing tokens are kept."""
    (path / 'map_saves').mkdir(exist_ok=True)
    config = path / 'config'
    config.mkdir(exist_ok=True)
    settings = {'group': group['group'], 'region': region['id'], 'regions': directory(group), 'mainland': group['mainland'],
                'start_region': group['start_region'],
                'save_minutes': group['save_minutes'] if group['persistent'] and not region['reset_minutes'] and region['kind'] not in UNSAVED_KINDS else 0,
                'travel_save_seconds': group['travel_save_seconds'], 'reset_minutes': region['reset_minutes'],
                'edge_travel_oceans': group['edge_travel_oceans'], 'mines': group['mines'], 'ruins': group['ruins'],
                # The host service's doorman on this machine; regions ask it which peers
                # sleep (a direct poll would wake them) and to wake one for a traveller.
                'doorman': '127.0.0.1:%d' % local_doorman_port(group)}
    if group.get('gateway_verified_access'):
        settings['gateway_verified_access'] = True
    if is_multi_host(group):
        me = this_host(group)
        if me and ID.fullmatch(me):
            settings['host'] = me
    if group['relay_port']:
        settings.update(relay_settings(group))
        (config / 'relay-token.txt').write_text(relay_token(group) + '\n', encoding='utf-8')
    if region['kind'] == 'GATEWAY' and group.get('also_serve'):
        comps = gateway_companions(group)
        if comps:
            settings['companions'] = comps
    write_json_atomic(config / 'shard_region.json', settings)  # a running world may be rereading it (reload_group)
    write_operator_agent(group, path)
    if any(r['kind'] == 'BARRACKS' for r in group['regions']) and region['kind'] in ('BARRACKS', 'BATTLE'):
        (config / 'tdm-token.txt').write_text(group_token(group, 'tdm-token.txt') + '\n', encoding='utf-8')
    if any(r['kind'] == 'EVENT' for r in group['regions']):
        # Every region: home worlds and the event world tell each other who went where.
        (config / 'event-token.txt').write_text(group_token(group, 'event-token.txt') + '\n', encoding='utf-8')
    if group.get('game', 'civ13') == 'ps13':
        # The lobby pushes roster changes to its running fortress slots with it (PS13's
        # fortress_link, 32 hex).
        (config / 'fortress-link-token.txt').write_text(group_token(group, 'fortress-link-token.txt', 16) + '\n', encoding='utf-8')
    if region['kind'] == 'BATTLE':
        # What scripts/shard-group/battle_mapswap.py needs to build the next voted map.
        build = {'root': str(Path(group['root']).resolve()), 'region': region['id'], 'git': group['git'],
                 'compiler': group['compiler']}
        for opt_build_key in ('byond_bin', 'ld_library_path'):
            if group.get(opt_build_key):
                build[opt_build_key] = group[opt_build_key]
        (config / 'shard_build.json').write_text(json.dumps(build, indent=1) + '\n', encoding='utf-8')
    token = config / 'lifecycle-token.txt'
    if not token.exists():
        token.write_text(secrets.token_hex(16) + '\n', encoding='utf-8')
    if group['transfers']:
        secret = config / 'transfer-token.txt'
        if not secret.exists():
            secret.write_text(secrets.token_hex(24) + '\n', encoding='utf-8')
        peers = [r['id'] for r in group['regions'] if r['id'] != region['id']]
        agent = {'port': region['transfer_port'], 'token_file': 'config/transfer-token.txt', 'peers': peers, 'poll_seconds': 0.5}
        (config / 'transfer_agent.json').write_text(json.dumps(agent, indent=1) + '\n', encoding='utf-8')
    host = region_config(group, region)
    Path(host['state_dir']).mkdir(parents=True, exist_ok=True)
    write_json_atomic(Path(host['_path']), host)


def relay_known_ports(group):
    """Every game port this group's routing relay may forward to: its own regions plus active also_serve companions."""
    ports = {region['port'] for region in group['regions']}
    for other in companions(group):
        if not dormant(other):
            ports.update(region['port'] for region in other['regions'])
    return sorted(ports)


def gateway_companions(group):
    """Active public BYOND companion games reachable from this group's Gateway through its routing relay."""
    out = {}
    seen = set()
    for beside, spec in BESIDE.items():
        if spec.get('public') is False:
            continue
        other = beside_group(group, beside)
        if not other or dormant(other) or other.get('game') == 'mtgpocket':
            continue
        front = next((r for r in other['regions'] if r['kind'] == spec['kind']), other['regions'][0] if other.get('regions') else None)
        pub_host = other.get('public_host') or group.get('public_host')
        if not front or type(front.get('port')) is not int or not pub_host:
            continue
        meta = DISCORD_MODE_META.get(beside, {})
        out[beside] = {
            'name': meta.get('name') or spec.get('name') or front.get('name') or beside,
            'description': meta.get('description') or spec.get('description') or '',
            'port': front['port'],
            'address': '%s:%d' % (pub_host, front['port']),
        }
        if other.get('_path'):
            seen.add(str(Path(other['_path']).resolve()))
    for other in companions(group):
        if dormant(other) or other.get('game') == 'mtgpocket':
            continue
        path_key = str(Path(other['_path']).resolve()) if other.get('_path') else None
        if path_key and path_key in seen:
            continue
        if any(r.get('kind') in ('HOTEL', 'MTGPOCKET') for r in other.get('regions', [])):
            continue
        comp_id = (other.get('group') or '').lower()
        if not comp_id or comp_id in out:
            continue
        front = other['regions'][0] if other.get('regions') else None
        pub_host = other.get('public_host') or group.get('public_host')
        if not front or type(front.get('port')) is not int or not pub_host:
            continue
        out[comp_id] = {
            'name': other.get('name') or front.get('name') or comp_id,
            'description': other.get('description') or '',
            'port': front['port'],
            'address': '%s:%d' % (pub_host, front['port']),
        }
    return out


def sync_gateway_companions(group, platform=None):
    """Rewrite a group's Gateway shard_region.json with current companions and hot-reload it if running."""
    gw = next((r for r in group.get('regions', []) if r.get('kind') == 'GATEWAY'), None)
    if not gw:
        return False
    path = region_dir(group, gw['id'])
    if not path.is_dir():
        return False
    write_region_files(group, gw, path)
    if platform is not None and platform.listening(gw['port']):
        try:
            for _region, host in hosts(group, gw['id'], platform):
                if host.token():
                    host.platform.query(gw['port'], host.token(), 'reload_group')
        except (OSError, RuntimeError, ValueError):
            pass
    return True


def relay_add_ports(group, send=None):
    """Tell a running relay every game port of the group (and active companions), so it routes to a region added
    while it runs (it reads --region-port only when it starts). Returns the ports it took,
    or None when no relay answers (the next relay the host service starts gets them all)."""
    if send is None:
        import doorman
        send = doorman.topic
    token, taken = relay_token(group), []
    for port in relay_known_ports(group):
        try:
            reply = json.loads(send(group['relay_control_port'], 'add_port=1&port=%d&token=%s' % (port, token)))
        except (OSError, RuntimeError, ValueError):
            return None
        if isinstance(reply, dict) and reply.get('ok'):
            taken.append(port)
    return taken


def sync_relay_ports(group, send=None):
    """Tell the running relay every game port of the group (and active companions) once per relay process and port
    list. A region added or renumbered while the relay ran (by setup, or by editing the
    group file) was otherwise unroutable until the relay restarted: players sent there got
    "the way is closed" (South America, 2026-11-15). Returns the ports sent, or None when
    nothing needed sending or no relay answered (the next pass tries again)."""
    pid = relay_pid(group)
    if not group.get('relay_port') or not pid:
        return None
    ports = relay_known_ports(group)
    state = Path(group['root']) / 'relay-ports.json'
    try:
        if json.loads(state.read_text(encoding='utf-8')) == {'pid': pid, 'ports': ports}:
            return None
    except (OSError, ValueError):
        pass
    taken = relay_add_ports(group, send)
    if taken is None or sorted(taken) != ports:
        return None
    write_json_atomic(state, {'pid': pid, 'ports': ports})
    return taken


def write_json_atomic(path, value):
    """Write value as JSON through a temporary file, so a reader never sees half a file."""
    temporary = path.with_name(path.name + '.tmp')
    temporary.write_text(json.dumps(value, indent=1) + '\n', encoding='utf-8')
    gaia_host.replace_file(temporary, path)


def guards_empty_handover(status):
    """True when a world's lifecycle status advertises the empty-handover guard.

    DM's json_encode writes TRUE as 1, so a live world reports 1 rather than JSON
    true; testing `is True` deferred every automatic handover (2026-11-22)."""
    value = (status or {}).get('handover_empty_guard')
    return value is True or (type(value) is int and value == 1)


def enrol(group, region_id):
    """Enrol an already set-up region with the existing agents and coordinator.

    For a region added while the agents and coordinator kept running, before setup
    enrolled new regions itself. Safe while everything runs, and safe to repeat.
    """
    region = next((r for r in group['regions'] if r['id'] == region_id), None)
    if region is None:
        raise Refused('no region %s in the group' % region_id)
    if not group['transfers']:
        raise Refused('this group has no transfers')
    token_path = transfer_token_path(group, region)
    if not token_path.is_file():
        if is_remote_region(group, region):
            raise Refused('remote region %s has no transfer token at %s' % (region_id, token_path))
        raise Refused('region %s is not set up; run setup first' % region_id)
    return {'region': region_id, 'enrolled': enrol_region(group, region_id)}


def clear_travel_hold(group, region_id, apply=False):
    """Lift a region's rollback travel hold when nothing is in flight.

    A world that loaded a save older than its travel store (or one with no
    travel record) puts the store on hold, and every save it makes after that
    repeats the older ledger, so the hold returns at each start. With nothing in
    flight there is nothing to lose or duplicate: the store is backed up, its
    ledger is set back to the loaded save's, and the hold is cleared
    (RegionStore.clear_rollback_hold). The world keeps its own hold in memory,
    so it must be restarted afterwards. Without apply, only the plan.
    """
    region = next((r for r in group['regions'] if r['id'] == region_id), None)
    if region is None:
        raise Refused('no region %s in the group' % region_id)
    if not group['transfers']:
        raise Refused('this group has no transfers')
    store_path = Path(region_config(group, region)['state_dir']) / 'transfers.sqlite'
    if not store_path.exists():
        raise Refused('region %s has no travel store yet' % region_id)
    if str(TRANSFER_TOOLS.parents[1]) not in sys.path:
        sys.path.insert(0, str(TRANSFER_TOOLS.parents[1]))
    from tools.transfer_storage.region import RegionStore, TransferError
    store = RegionStore(str(store_path), region['id'], group['group'])
    try:
        plan = store.rollback_hold()
        if plan is None:
            reason = store.status()['hold_reason']
            raise Refused('region %s is not on a rollback hold%s' % (region_id, ' (%s)' % reason if reason else ''))
        result = {'region': region_id, 'hold': plan['reason'], 'in_flight': plan['in_flight'],
                  'ledger': {'store': plan['store_ledger'], 'loaded_save': plan['loaded_ledger']}}
        if plan['in_flight']:
            raise Refused('travel is still in flight in %s (%s); follow the travel storage recovery steps instead'
                          % (region_id, ', '.join('%s %d' % item for item in sorted(plan['in_flight'].items()))))
        if not apply:
            result['next'] = 'run again with --apply, then restart the region'
            return result
        backups = store_path.parent / 'travel-hold-backups'
        backups.mkdir(exist_ok=True)
        backup = backups / ('transfers-%s.sqlite' % time.strftime('%Y%m%d-%H%M%S'))
        copy = sqlite3.connect(str(backup))
        try:
            store.db.backup(copy)
        finally:
            copy.close()
        try:
            store.clear_rollback_hold(plan['reason'])
        except TransferError as error:
            raise Refused(str(error))
        result.update(cleared=True, backup=str(backup), next='restart the region so its world reconciles')
        return result
    finally:
        store.close()


def _enroll_peer_http(port, token, peer_id, direction, timeout=None):
    body = json.dumps({'peer': peer_id, 'direction': direction}).encode('utf-8')
    req = urllib.request.Request(
        'http://127.0.0.1:%d/enroll' % int(port),
        data=body,
        headers={'Content-Type': 'application/json', 'X-Transfer-Token': token},
        method='POST',
    )
    with _TRANSFER_OPENER.open(req, timeout=TRANSFER_AGENT_QUERY_SECONDS if timeout is None else timeout) as resp:
        reply = json.loads(resp.read(65536))
    return isinstance(reply, dict) and reply.get('ok') is True


def enrol_region(group, region_id, enroll_http=None):
    """Enrol region_id in the stores of agents and the coordinator that already exist.

    Running agents and the coordinator read their enrolments from SQLite on every
    transfer and relay pass, so writing to their stores lets them carry the new
    region's transfers without a restart. Remote peers are enrolled via authenticated
    loopback HTTP /enroll over their rigmesh tunnel. Returns the stores written, as
    region ids and "coordinator".
    """
    if str(TRANSFER_TOOLS.parents[1]) not in sys.path:
        sys.path.insert(0, str(TRANSFER_TOOLS.parents[1]))
    from tools.transfer_storage.coordinator import Coordinator
    from tools.transfer_storage.region import RegionStore
    enrolled = []
    send_enroll = enroll_http or _enroll_peer_http
    for region in group['regions']:
        if region['id'] == region_id:
            continue
        if is_remote_region(group, region):
            port = region.get('transfer_port')
            token_path = transfer_token_path(group, region)
            if not port or not token_path.is_file():
                continue
            try:
                token = token_path.read_text(encoding='utf-8').strip()
                if len(token) >= 32 and send_enroll(port, token, region_id, 'out') and send_enroll(port, token, region_id, 'in'):
                    enrolled.append(region['id'])
            except (OSError, ValueError, urllib.error.URLError):
                continue
            continue
        store_path = Path(region_config(group, region)['state_dir']) / 'transfers.sqlite'
        if not store_path.exists():
            continue
        store = RegionStore(str(store_path), region['id'], group['group'])
        try:
            store.enroll(region_id, 'out')
            store.enroll(region_id, 'in')
        finally:
            store.close()
        enrolled.append(region['id'])
    coordinator_path = Path(group['root']) / 'coordinator.sqlite'
    if host_has_role(group, 'coordinator') and coordinator_path.exists():
        region = next(r for r in group['regions'] if r['id'] == region_id)
        token_path = transfer_token_path(group, region)
        if token_path.is_file():
            token = token_path.read_text(encoding='utf-8').strip()
            coordinator = Coordinator(str(coordinator_path), group['group'], group['mainland'])
            try:
                coordinator.enroll(region_id, 'http://127.0.0.1:%d' % region['transfer_port'], token)
            finally:
                coordinator.close()
            enrolled.append('coordinator')
    return enrolled


def relay_token(group):
    """The group's relay control token (root/relay-token.txt), made on first use."""
    return group_token(group, 'relay-token.txt')


def group_token(group, name, size=24):
    """A token every region of the group shares (root/<name>, size random bytes as hex),
    made on first use."""
    path = Path(group['root']) / name
    if not path.exists():
        Path(group['root']).mkdir(parents=True, exist_ok=True)
        path.write_text(secrets.token_hex(size) + '\n', encoding='utf-8')
    return path.read_text(encoding='utf-8').strip()


AGENT_CONTROL = 'config/agent-control.txt'
OPERATOR_AGENT = 'operator'
DISCORD_AGENT = 'discordbot'
PANEL_AGENT = 'panel'
DISCORD_PLAY_AGENT = 'discordplay'
# The phone panel's operator page reads players, objects and vars and makes one
# logged change at a time; it never calls procs, spawns, deletes, kicks or restarts.
PANEL_SCOPES = 'observe,vars_read,vars_write,admin_verbs'


def write_operator_agent(group, path):
    """Give the region its loopback-only host agents (docs/agent-control.md).

    The host operator: one token for the group (root/operator-token.txt, never in
    an overlay or the repository), every scope and Host rights, so the host's own
    tools and LLM sessions on this machine can observe a region and run any admin
    verb there (tools/agent-control/civ13_agent.py with CIV13_GROUP and
    CIV13_REGION). The Discord bridge (group key discord_agent): its own token
    (root/discordbot-token.txt) and only the discord_bridge scope, for the
    Civilizationbot on this machine. The phone panel (group key panel_agent): its
    own token (root/panel-token.txt), PANEL_SCOPES and Admin rights, for the
    launcher's operator page; the launcher limits verbs further and names the
    phone in each request's actor field. The play-in-Discord page (group key
    discord_play_agent, on by default with discord_activity or a HOTEL group): its own
    token (root/discordplay-token.txt) with discord_watch, discord_plan and discord_play
    scopes on normal regions, and only the hotel scope on a HOTEL region. The world
    re-reads the file when it changes, so no restart is needed. Other agent lines (from
    an overlay or the host) are kept. Returns True when it wrote."""
    managed = {}
    if group.get('operator_agent', True):
        managed[OPERATOR_AGENT] = 'agent %s %s * Host' % (OPERATOR_AGENT, group_token(group, 'operator-token.txt'))
    if group.get('discord_agent', True):
        managed[DISCORD_AGENT] = 'agent %s %s discord_bridge' % (DISCORD_AGENT, group_token(group, 'discordbot-token.txt'))
    if group.get('panel_agent', True):
        managed[PANEL_AGENT] = 'agent %s %s %s Admin' % (PANEL_AGENT, group_token(group, 'panel-token.txt'), PANEL_SCOPES)
    if group.get('discord_play_agent', False):
        region = next((r for r in group['regions'] if Path(path) == region_dir(group, r['id'])), None)
        if region and region['kind'] == 'HOTEL':
            scopes = 'hotel'
        elif region and region['kind'] in PS13_KINDS:
            scopes = 'discord_watch,discord_play'
        else:
            scopes = 'discord_watch,discord_plan,discord_play'
        managed[DISCORD_PLAY_AGENT] = 'agent %s %s %s' % (
            DISCORD_PLAY_AGENT, group_token(group, 'discordplay-token.txt'), scopes)
    target = Path(path) / AGENT_CONTROL
    old = target.read_text(encoding='utf-8-sig') if target.exists() else ''
    lines = [line for line in old.splitlines() if line.split()[:1] != ['agent'] or line.split()[1:2] not in ([OPERATOR_AGENT], [DISCORD_AGENT], [PANEL_AGENT], [DISCORD_PLAY_AGENT])]
    while lines and not lines[-1].strip():
        lines.pop()
    if not managed and not old:
        return False
    lines.extend(managed.values())
    text = '\n'.join(lines) + '\n' if lines else ''
    if text == old:
        return False
    target.parent.mkdir(parents=True, exist_ok=True)
    target.write_text(text, encoding='utf-8')
    return True


def add_gateway(group, region_id=None, apply=False, platform=None):
    """The first half of putting a gateway world on the front door's port.

    Adds a GATEWAY region (maps/special/gateway.dmm, ports chosen like any omitted
    port) to the group file, sets it up and starts it on that port while the current
    front door keeps playing (with the front door stopped it is only set up). The second half is `set-gate --region <id> --apply`, which
    swaps the two worlds' ports: the gateway takes the public port (1714 on the live
    host) and stays on it, and the old front door moves behind the relay on the
    gateway's port. Without apply, only the plan. A group that already has a gateway
    gets only the next step."""
    platform = platform or Platform()
    if not group.get('relay_port'):
        raise Refused('a gateway sends players on through the routing relay, and this group has none (relay_port)')
    gate = group.get('gate')
    existing = next((r for r in group['regions'] if r['kind'] == 'GATEWAY'), None)
    if existing:
        done = gate == existing['id']
        steps = ['%s is already the gateway%s.' % (existing['name'], ' and the front door' if done else
                 '; make it the front door (set-gate --region %s --apply)' % existing['id'])]
        return {'plan': {'region': existing['id'], 'already': True, 'gate': gate, 'steps': steps, 'problems': [], 'warnings': []},
                'accepted': False, 'next': None if done else 'set-gate --region %s --apply' % existing['id']}
    region_id = region_id or 'gateway'
    if not ID.match(region_id) or any(r['id'] == region_id for r in group['regions']):
        raise Refused('%s is not a free region id' % region_id)
    path = Path(group['_path'])
    raw = json.loads(path.read_text(encoding='utf-8-sig'))
    raw['regions'].append({'id': region_id, 'name': 'Gateway', 'kind': 'GATEWAY', 'map': GATEWAY_MAP, 'public': True})
    planned = json.loads(json.dumps(raw))
    fill_ports(planned, platform.listening)
    try:
        check_group(json.loads(json.dumps(planned)), path)
    except ValueError as error:
        raise Refused(str(error))
    entry = planned['regions'][-1]
    front = next((r for r in group['regions'] if r['id'] == gate), None)
    # With the front door stopped (the whole group down for maintenance) nothing has to
    # keep playing, so the gateway is only set up; set-gate then just swaps the ports.
    offline = bool(front) and not platform.listening(front['port'])
    steps = ['Add the region %s (Gateway) on port %d%s; it never saves, never sleeps and hosts no play.'
             % (region_id, entry['port'], ', travel agent %d' % entry['transfer_port'] if entry.get('transfer_port') else ''),
             'Set it up there without starting it: %s is stopped, so the next start brings both up.' % front['name']
             if offline else
             'Set it up and start it there (the first start compiles it); %s keeps playing on port %d meanwhile.'
             % (front['name'], front['port']) if front else 'Set it up and start it there.',
             'Then run set-gate --region %s --apply: the gateway takes port %s for good and %s moves to port %d behind '
             'the relay (it is saved and started again once).' % (region_id, front['port'] if front else '?',
                                                                  front['name'] if front else 'the front door', entry['port'])]
    plan = {'region': region_id, 'port': entry['port'], 'transfer_port': entry.get('transfer_port'), 'gate': gate,
            'offline': offline, 'already': False, 'steps': steps, 'problems': [], 'warnings': []}
    if not apply:
        return {'plan': plan, 'accepted': False}
    shutil.copy2(path, unused_backup_path(path))
    write_json_atomic(path, planned)
    group = load_group(str(path))
    result = {'plan': plan, 'accepted': True, 'setup': setup(group, platform, region_id)}
    if offline:
        result['start'] = None
    else:
        (region, host), = hosts(group, region_id, platform)
        result['start'] = host.request('start')
    result['next'] = 'set-gate --region %s --apply' % region_id
    return result


def add_regions(group, apply=False, platform=None):
    """Add the Earth regions this group is missing (EARTH_REGIONS), and the slots for
    lands across the sea (EXPEDITION_SLOTS), to the group file.

    Only a group that hosts Earth (Gaia, or one of the Earth lands) is offered them; a
    region is missing when neither its id nor its map is in the group. Each is added
    stopped and set up, so the launcher lists it and the host starts it when wanted.
    Without apply, only the plan. Running regions keep playing; they learn the new
    peers on their next start."""
    platform = platform or Platform()
    maps = {r.get('map') for r in group['regions']}
    ids = {r['id'] for r in group['regions']}
    if EARTH_MAINLAND_MAP not in maps and not maps & {entry[3] for entry in EARTH_REGIONS}:
        raise Refused('this group does not host Earth (no Gaia or Earth land in it)')
    missing = [entry + (None,) for entry in EARTH_REGIONS if entry[0] not in ids and entry[3] not in maps]
    missing += [(region_id, name, 'EXPEDITION', EXPEDITION_SLOT_MAP, port, transfer)
                for region_id, name, port, transfer in EXPEDITION_SLOTS if region_id not in ids]
    path = Path(group['_path'])
    raw = json.loads(path.read_text(encoding='utf-8-sig'))
    taken = {r.get(key) for r in raw['regions'] for key in ('port', 'transfer_port', 'standby_port')}
    taken |= {raw.get(key) for key in ('relay_port', 'relay_control_port', 'doorman_port')} | all_doorman_ports(group) | companion_ports(group)
    for region_id, name, kind, map_path, port, transfer in missing:
        entry = {'id': region_id, 'name': name, 'kind': kind, 'map': map_path}
        if port not in taken and not platform.listening(port):
            entry['port'] = port
            taken.add(port)
        if transfer and transfer not in taken and not platform.listening(transfer):
            entry['transfer_port'] = transfer
            taken.add(transfer)
        raw['regions'].append(entry)
    planned = json.loads(json.dumps(raw))
    problems = []
    if missing:
        fill_ports(planned, platform.listening)
        try:
            check_group(json.loads(json.dumps(planned)), path)
        except ValueError as error:
            problems.append(str(error))
    added = planned['regions'][len(planned['regions']) - len(missing):] if missing else []
    steps = ['Add %s (%s) on port %d%s.' % (r['name'], r['id'], r['port'],
             ', travel agent %d' % r['transfer_port'] if r.get('transfer_port') else '') for r in added]
    if added:
        steps.append('Set each one up without starting it; start it from its region row when wanted.')
    plan = {'regions': [{'id': r['id'], 'name': r['name'], 'kind': r['kind'], 'port': r['port'],
                         'transfer_port': r.get('transfer_port')} for r in added],
            'already': not missing, 'steps': steps or ['Every Earth region is already in the group.'],
            'problems': problems, 'warnings': []}
    if not apply or not missing:
        return {'plan': plan, 'accepted': False}
    if problems:
        raise Refused(problems[0])
    shutil.copy2(path, unused_backup_path(path))
    write_json_atomic(path, planned)
    group = load_group(str(path))
    done = {}
    for r in added:
        try:
            done[r['id']] = setup(group, platform, r['id'])
        except Refused as error:
            done[r['id']] = {'refused': str(error)}
    return {'plan': plan, 'accepted': True, 'setup': done}


def matches_beside(other, beside):
    """Whether loaded group `other` belongs to BESIDE entry `beside`."""
    spec = BESIDE[beside]
    kind = spec['kind']
    if not any(r['kind'] == kind for r in other['regions']):
        return False
    if sum(1 for s in BESIDE.values() if s['kind'] == kind) <= 1:
        return True
    region_id = spec.get('region', beside)
    if other.get('group') == beside or any(r['id'] == region_id for r in other['regions']):
        return True
    if spec.get('map') and any(r.get('map') == spec['map'] for r in other['regions']):
        return True
    return False


def beside_group(group, beside):
    """The group in also_serve that is that server of BESIDE, or None."""
    return next((other for other in companions(group) if matches_beside(other, beside)), None)


def ps13_checkout(group):
    """Where this host keeps Pocket Stronghold 13: the checkout a group beside this one already
    builds from, else the folder beside the main game's checkout (made by game-on when missing)."""
    for beside, spec in BESIDE.items():
        other = beside_group(group, beside) if spec.get('game') == 'ps13' else None
        if other:
            return Path(other['repository'])
    folder = Path(group['repository']).resolve().parent
    if folder.is_dir():
        found = next((p for p in sorted(folder.iterdir()) if p.name.lower() == PS13_FOLDER.lower()), None)
        if found:
            return found
    return folder / PS13_FOLDER


def kepler_checkout(group):
    """Where this host keeps Kepler Station: the checkout a group beside this one already builds
    from, else the folder beside the main game's checkout (made by game-on when missing)."""
    for beside, spec in BESIDE.items():
        other = beside_group(group, beside) if spec.get('game') == 'kepler' else None
        if other:
            return Path(other['repository'])
    folder = Path(group['repository']).resolve().parent
    if folder.is_dir():
        found = next((p for p in sorted(folder.iterdir()) if p.name.lower() == KEPLER_FOLDER.lower()), None)
        if found:
            return found
    return folder / KEPLER_FOLDER


def beside_regions(spec, beside, port):
    """The regions of a new server of BESIDE, the first on port and the others after it."""
    first = {'id': spec.get('region', beside), 'name': spec['name'], 'kind': spec['kind'], 'port': port}
    if spec.get('map'):
        first['map'] = spec['map']
    return [first] + [dict(more, port=port + place) for place, more in enumerate(spec.get('more', ()), 1)]


def later(clock, hours):
    """'HH:MM' that many hours on."""
    hour, minute = daily_maintenance.parse_time(clock)
    return '%02d:%02d' % ((hour + hours) % 24, minute)


def plan_beside(group, beside, path, port, platform):
    """The group file of a new server of BESIDE next to this group (written to path by
    add_beside), and what the host should know about it."""
    spec = BESIDE[beside]
    raw = json.loads(Path(group['_path']).read_text(encoding='utf-8-sig'))
    root = Path(group['root'])
    taken = set(listening_ports(group)) | companion_ports(group) | all_doorman_ports(group)
    free = lambda p: p not in taken and p not in RESERVED_PORTS and not platform.listening(p)
    chosen = spec['port'] if port is None else port
    wanted = lambda first: range(first, first + 1 + len(spec.get('more', ())))
    while port is None and not all(free(p) for p in wanted(chosen)):
        chosen += 1
    held = next((p for p in wanted(chosen) if not free(p)), None)
    if held:
        raise Refused('port %d is already in use on this machine; choose another one' % held)
    game = spec.get('game', 'civ13')
    external = game != 'civ13'
    regions = beside_regions(spec, beside, chosen)
    taken.update(wanted(chosen))
    region = regions[0]
    region.update(  # Its own host settings (config/config.local.txt), which the launcher edits.
                  overlay=(root.parent / 'overlay' / beside).as_posix(),
                  # On the BYOND hub when the main world is, unless the game keeps itself off the hub.
                  public=(spec['public'] if 'public' in spec
                          else region_config(group, next(r for r in group['regions'] if r['id'] == front_region(group)))['public']))
    for each in regions:
        # Named, so the main group's own default standby ports keep off it (resolve_standby_ports).
        each['standby_port'] = next(p for p in range(each['port'] + STANDBY_PORT_OFFSET, 65536) if free(p))
        taken.add(each['standby_port'])
    saves = spec['save_minutes'] is not None
    server = {'group': beside, 'persistent': saves, 'save_minutes': spec['save_minutes'] or 0,
              'root': (root.parent / beside).as_posix(), 'served_by': Path(group['_path']).as_posix()}
    server.update({key: raw[key] for key in BESIDE_SHARED_KEYS if key in raw})
    resolved_doorman = local_doorman_port(group)
    if 'doorman_port' in raw or resolved_doorman != gaia_host.FREEZE_DEFAULTS['doorman_port']:
        server['doorman_port'] = resolved_doorman
    if external:
        checkout = ps13_checkout(group) if game == 'ps13' else kepler_checkout(group)
        server.update(game=game, repository=checkout.as_posix())
        server.pop('rust_g', None)
        if game != 'ps13':
            server.pop('dflib', None)
        # Namespace asset pack output folder, CDN base_url, and R2 game slug so external
        # repositories never overwrite Civ13's manifest or packs.
        if server.get('asset_pack_out_dir'):
            base_out = Path(server['asset_pack_out_dir'])
            if base_out.name.lower() == 'civ13':
                server['asset_pack_out_dir'] = (base_out.parent / game).as_posix()
            else:
                server['asset_pack_out_dir'] = f"{base_out.as_posix().rstrip('/')}-{game}"
        if isinstance(server.get('asset_pack_base_url'), str) and server['asset_pack_base_url'].strip():
            clean_url = server['asset_pack_base_url'].strip().rstrip('/')
            if clean_url.lower().endswith('/civ13'):
                server['asset_pack_base_url'] = clean_url[:-len('/civ13')] + '/' + game
            else:
                server['asset_pack_base_url'] = clean_url + '/' + game
        if isinstance(server.get('asset_pack_r2'), dict):
            r2_copy = dict(server['asset_pack_r2'])
            r2_copy.pop('prefix', None)
            r2_copy['game'] = game
            if 'expect_base_url' in r2_copy and server.get('asset_pack_base_url'):
                r2_copy['expect_base_url'] = server['asset_pack_base_url']
            server['asset_pack_r2'] = r2_copy
        # Never the main group's: a commit or branch of Civ13's is not in this repository, and the
        # launcher's deploy pulls only Civ13's checkout, so this one fetches its own updates.
        server.update(fetch='origin', revision='origin/master')
    elif raw.get('auto_update') and not server.get('fetch'):
        server['fetch'] = 'origin'
    server.update(json.loads(json.dumps(spec.get('extra', {}))))
    if raw.get('freeze_cold') is True and 'freeze_idle_minutes' in raw:
        server['freeze_idle_minutes'] = raw['freeze_idle_minutes']
    if saves and 'maintenance' not in server:
        # An hour after the main world's, so the two never compile and save at once.
        maintenance = dict(raw.get('maintenance') or {})
        maintenance['time'] = later(group['maintenance']['time'], 1)
        server['maintenance'] = maintenance
    warnings = []
    if raw.get('overlay') and not external:  # the shared overlay holds Civ13's settings
        local = Path(raw['overlay']) / LOCAL_CONFIG
        if local.is_file() and front_config_lines(local.read_text(encoding='utf-8-sig')):
            warnings.append('The shared overlay %s holds the bot link, which belongs to the main world, so %s does not use it.'
                            % (raw['overlay'], spec['noun']))
        else:
            server['overlay'] = raw['overlay']
    server['regions'] = regions
    return server, warnings


def region_set_up(group, region):
    """Whether setup finished for this region: its folder and the settings and host key setup writes
    into it. A folder alone is a setup that broke off: its world runs without knowing its group, and
    the host cannot ask it anything (Hotel Delphine ran like that from 2026-12-26)."""
    path = region_dir(group, region['id'])
    return (path / '.git').exists() and all((path / 'config' / name).is_file() for name in ('shard_region.json', 'lifecycle-token.txt'))


def setup_broke_off(group, region):
    """Whether a region has its folder but not all that setup writes into it."""
    return (region_dir(group, region['id']) / '.git').exists() and not region_set_up(group, region)


def add_beside(group, beside, port=None, apply=False, platform=None):
    """Set up a server of BESIDE (the persistent station, the Outbreak county, ...) next to this group.

    Writes <beside>.json beside the group file (a group with its own root, ports,
    saves and daily maintenance), sets its folder up and names the file in this group's
    also_serve, so the host service runs both from its next restart. The server is left
    stopped: its first start compiles it. Without apply, only the plan. This group's file is
    changed last, so a setup that fails leaves the main world's host as it was; run again, it
    carries on from what is there."""
    platform = platform or Platform()
    spec = BESIDE[beside]
    noun = spec['noun']
    if group.get('served_by') or any(r['kind'] == 'STATION' or r['kind'] in LONE_KINDS for r in group['regions']):
        raise Refused('this group is itself a server beside a main group; run add-%s on the main group' % beside)
    if group['game'] != 'civ13' or (spec.get('beside_saving') and not group['persistent']):
        raise Refused('%s goes beside a Civ13 group%s' % (noun, ' that saves (persistent)' if spec.get('beside_saving') else ''))
    path = Path(group['_path']).with_name('%s.json' % beside)
    listed = beside_group(group, beside)
    problems, warnings, server, new = [], [], listed, False
    if not server and path.exists():
        # Written by a run that did not finish, or taken out of also_serve earlier.
        try:
            server = check_group(json.loads(path.read_text(encoding='utf-8-sig')), path)
            if all(r['kind'] != spec['kind'] for r in server['regions']):
                raise ValueError('it is not the group of %s' % noun)
        except (OSError, ValueError) as error:
            raise Refused('%s cannot be used: %s; correct it or move it away' % (path, error))
    if not server:
        new = True
        written, warnings = plan_beside(group, beside, path, port, platform)
        try:
            server = check_group(json.loads(json.dumps(written)), path)
        except ValueError as error:
            raise Refused(str(error))
    region = next(r for r in server['regions'] if r['kind'] == spec['kind'])
    external = server['game'] != 'civ13'
    if not new and port is not None and port != region['port']:
        raise Refused('%s is already set up on port %d; use set-port on %s to move it' % (noun, region['port'], server['_path']))
    try:
        check_groups_together([group] + [g for g in companions(group) if g['_path'] != server['_path']] + [server])
    except ValueError as error:
        problems.append(str(error))
    made = all(region_set_up(server, r) for r in server['regions'])
    problems += ['the setup of %s did not finish, and its world is running: use Force stop on it, then try again' % r['name']
                 for r in server['regions'] if setup_broke_off(server, r) and platform.listening(r['port'])]
    plan = {'config': server['_path'], 'region': region['id'], 'name': region['name'], 'port': region['port'],
            'already': bool(listed) and made, 'problems': problems, 'warnings': warnings,
            'steps': ['%s is already set up on port %d.' % (region['name'], region['port'])]}
    if plan['already']:
        return {'plan': plan, 'accepted': False}
    for wanted in ([] if made else server['regions']):
        # Pocket Stronghold makes its levels: its regions name no map.
        if wanted.get('map') and platform.run([group['git'], 'cat-file', '-e', '%s:%s' % (server['revision'], wanted['map'])],
                                              cwd=group['repository'], timeout=60)[0] != 0:
            problems.append('the host\'s copy of the game has no %s map yet; update the server first' % beside)
            break
    steps = []
    if new:
        saved = ('its fortresses saved' if spec.get('kind') == 'PS13_LOBBY' else 'saved every %d minutes' % server['save_minutes'] if server['persistent']
                 else 'which writes down what changes as it goes,' if region['kind'] == 'OUTBREAK' else 'which keeps no saves,')
        ports = [r['port'] for r in server['regions']]
        steps.append('Write %s: %s as a server of its own on %s, %s in %s.'
                     % (path, region['name'], 'port %d' % ports[0] if len(ports) == 1 else 'ports %d to %d' % (ports[0], ports[-1]), saved, server['root']))
    if not made and any(setup_broke_off(server, r) for r in server['regions']):
        steps.append('Finish its setup, which broke off earlier. What its folder holds stays.')
    elif not made:
        steps.append('Make its folder there. It is not started; its first start compiles it.' if len(server['regions']) == 1
                     else 'Make a folder there for each of its %d worlds. None is started; a first start compiles it.' % len(server['regions']))
    admins = shared_file(group, 'admins.txt')
    # External games (Pocket Stronghold, Kepler Station) read their own admin list from their overlay.
    copy_admins = (not external and not front_shared(server) and not (region_dir(server, region['id']) / 'SQL' / 'admins.txt').is_file()
                   and admins.is_file())
    if copy_admins:
        steps.append('Copy the main world\'s admin list to it. Later changes to one list do not reach the other.')
    if not listed:
        steps.append('Add it to %s, so the host service runs both. The main world keeps running.' % group['_path'])
    plan['steps'] = steps
    if spec.get('public', True):
        if len(server['regions']) == 1 or server.get('relay_port'):
            warnings.append('Players join it on port %d: forward that port on the router too.' % (server.get('relay_port') or region['port']))
        else:
            warnings.append('Players join it on port %d and are sent on to its other worlds: forward ports %s on the router too.'
                            % (region['port'], ', '.join(str(r['port']) for r in server['regions'])))
    if region['kind'] == 'OUTBREAK':
        warnings.append('It needs about 2.5 GB of memory while it runs, and two to five minutes to start.')
    if not apply:
        return {'plan': plan, 'accepted': False}
    if problems:
        raise Refused(problems[0])
    if new:
        local = Path(region['overlay']) / LOCAL_CONFIG
        if not local.exists():
            local.parent.mkdir(parents=True, exist_ok=True)
            local.write_text('%s %s\n' % ('SERVERNAME' if external else 'SERVER_NAME', spec['hub_name']), encoding='utf-8')
        write_json_atomic(path, written)
    server = load_group(str(path) if new else server['_path'])
    done = {'created': []} if made else setup(server, platform)
    if copy_admins:
        target = front_dir(server) / 'SQL' / 'admins.txt'
        target.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(admins, target)
    if not listed:
        if not server.get('served_by'):
            # A file the host wrote before: from now on its port checks see the main group too.
            own = json.loads(path.read_text(encoding='utf-8-sig'))
            own['served_by'] = Path(group['_path']).as_posix()
            shutil.copy2(path, unused_backup_path(path))
            write_json_atomic(path, own)
        main = Path(group['_path'])
        raw = json.loads(main.read_text(encoding='utf-8-sig'))
        kept = [entry for entry in raw.get('also_serve') or [] if Path(entry).resolve() != Path(server['_path'])]
        raw['also_serve'] = kept + [Path(server['_path']).as_posix()]
        check_group(json.loads(json.dumps(raw)), main)
        shutil.copy2(main, unused_backup_path(main))
        write_json_atomic(main, raw)
    return {'plan': plan, 'accepted': True, 'setup': done,
            'next': 'restart the host service (restart-host.bat), then start %s' % noun}


def relay_settings(group):
    """The shard_region.json keys a region needs to send players through the relay."""
    pub = group['public_host']
    if is_multi_host(group):
        owner = relay_owner(group)
        pub = ((group.get('hosts') or {}).get(owner) or {}).get('public_host') or pub
    return {'relay': '%s:%d' % (pub, group['relay_port']),
            'relay_control': '127.0.0.1:%d' % group['relay_control_port'], 'gate': group['gate']}


def recorded_pid(path):
    """The pid a helper's pid file names while that helper can still be running, or None.

    A pid file outlives its process across a restart of the machine, and Windows soon gives
    the pid to something else: the relay, the coordinator and the other helpers then counted
    as running and were never started again. A file written before the machine last booted
    names nothing that runs now."""
    path = Path(path)
    try:
        pid = int(path.read_text(encoding='utf-8').strip())
        written = path.stat().st_mtime
    except (OSError, ValueError):
        return None
    if pid <= 0 or not process_alive(pid):
        return None
    boot = Platform().boot_time()
    return None if boot is not None and boot > written + 60 else pid


def relay_pid(group):
    return recorded_pid(Path(group['root']) / 'relay.pid')


def relay_code():
    """A fingerprint of the relay's source (relay.py and the doorman helpers it imports)."""
    digest = hashlib.sha256()
    for name in ('relay.py', 'doorman.py'):
        path = HERE.parent / 'gaia-host' / name
        digest.update(name.encode('utf-8') + b'\0' + path.read_bytes())
    return digest.hexdigest()[:16]


def refresh_relay(group, send=None, terminate=None):
    """End a relay that runs other code than the source on disk, but only while it pipes
    no connection, so nobody playing is cut off; ensure_relay then starts the new one.

    The relay keeps the code it started with, and nothing restarted it: the relay that
    learned to send unrouted logins to the gateway (2026-11-23) would otherwise wait
    for a reboot. A relay started before its code was recorded counts as outdated.
    Returns True when it was ended."""
    pid = relay_pid(group)
    if not group.get('relay_port') or not pid:
        return False
    root = Path(group['root'])
    if read_record(root / 'relay.json').get('code') == relay_code():
        return False
    if send is None:
        import doorman
        send = doorman.topic
    try:
        reply = json.loads(send(group['relay_control_port'], 'relay_status=1&token=%s' % relay_token(group)))
    except (OSError, RuntimeError, ValueError):
        return False
    if not isinstance(reply, dict) or not reply.get('ok') or reply.get('connections') != 0:
        return False
    try:
        born = (root / 'relay.pid').stat().st_mtime
    except OSError:
        born = None
    try:
        (terminate or Platform().terminate)(pid, expect=process_safety.python_expect(born_before=born))
    except Unverified:
        return False  # not the relay: leave that process alone
    gaia_host.remove_file(root / 'relay.pid', quiet=True)
    return True


def stop_relay(group, terminate=None):
    """End the group's routing relay (switch-game: the game left behind gives its public port,
    which its relay may hold, to the game that runs instead). True when one was ended."""
    pid = relay_pid(group)
    if not pid:
        return False
    root = Path(group['root'])
    try:
        born = (root / 'relay.pid').stat().st_mtime
    except OSError:
        born = None
    try:
        (terminate or Platform().terminate)(pid, expect=process_safety.python_expect(born_before=born))
    except Unverified:
        return False  # not the relay: leave that process alone
    gaia_host.remove_file(root / 'relay.pid', quiet=True)
    return True


def ensure_relay(group, start=detach):
    """Start the group's routing relay unless it is off or already runs."""
    if not group.get('relay_port') or relay_pid(group):
        return False
    root = Path(group['root'])
    relay_token(group)
    argv = [group['python'], str(HERE.parent / 'gaia-host' / 'relay.py'), '--port', str(group['relay_port']),
            '--bind', group['relay_bind'], '--control-port', str(group['relay_control_port']),
            '--token-file', str(root / 'relay-token.txt'),
            '--doorman-port', str(local_doorman_port(group))]
    for port in relay_known_ports(group):
        argv += ['--region-port', str(port)]
    if group['relay_capture']:
        argv.append('--capture')
    pid = start(argv, root, root / 'relay.log')
    (root / 'relay.pid').write_text('%d\n' % pid, encoding='utf-8')
    write_record(root / 'relay.json', pid=pid, code=relay_code())
    return True


def hosts(group, only=None, platform=None):
    if game_profile(group).get('sidecar'):
        return []
    if only is not None:
        chosen = [r for r in group['regions'] if r['id'] == only]
        if not chosen:
            raise Refused('no region %s in the group' % only)
        if is_remote_region(group, chosen[0]):
            raise Refused('region %s belongs to host %s, not %s' % (only, region_owner(group, chosen[0]), this_host(group)))
    else:
        chosen = local_regions(group)
    return [(r, RegionHost(region_config(group, r), platform)) for r in chosen]


# Val (2026-12-16): civ13.com runs one game at a time for its memory, and a host command
# switches it between TDM and Fortress Mode (Pocket Stronghold) until players can vote for it.
# The switch keeps every region of the game being left down on purpose (keep_down, so no
# traveller or readiness check wakes it) and stops what runs there, players getting the usual
# countdown; a fortress slot saves as it stops and is parked into the lobby's store the next
# time that game runs. Then the chosen game's front door comes up: its mainland and the
# always-up worlds (gateway, tutorial, Fortress lobby). Its other worlds start as usual.
def set_keep_down(path, value):
    """Set keep_down on every region of the group config at path (backed up first)."""
    path = Path(path)
    raw = json.loads(path.read_text(encoding='utf-8-sig'))
    changed = False
    for region in raw.get('regions') or []:
        if isinstance(region, dict) and bool(region.get('keep_down')) != value:
            if value:
                region['keep_down'] = True
            else:
                region.pop('keep_down', None)
            changed = True
    if changed:
        shutil.copy2(path, unused_backup_path(path))
        temporary = path.with_name(path.name + '.tmp')
        temporary.write_text(json.dumps(raw, indent=2) + '\n', encoding='utf-8')
        gaia_host.replace_file(temporary, path)
    return changed


SWITCH_WAIT_SECONDS = 900  # the old game's countdown and save before a shared port frees

# The game-mode vote (Val, 2026-12-16). Players in a group's front world (the TDM Barracks, the
# Fortress lobby) vote for the other game; the world asks the host for 'switch-game' and the
# host writes <root>/game-switch.json. The switch waits for the game's own worlds to finish: it
# runs once the front world says its rounds are over ('switch-game-ready', the Barracks at the
# end of the battle round), once nobody plays outside the front, or at the deadline the host
# set (switch_after_minutes), whichever comes first. switch_game then saves and stops the old
# game (a fortress saves on its stop) and starts the new one, in a detached worker.
GAME_SWITCH_FILE = 'game-switch.json'
GAME_SWITCH_KEEP_SECONDS = 3600  # a started switch's record, kept so the worlds can say it is under way


def game_switch_path(group):
    return Path(group['root']) / GAME_SWITCH_FILE


def read_game_switch(group):
    try:
        record = json.loads(game_switch_path(group).read_text(encoding='utf-8'))
    except (OSError, ValueError):
        return None
    return record if isinstance(record, dict) else None


def switch_target(group):
    """The group switch_to names, loaded; Refused when there is none or it cannot take over."""
    if not group.get('switch_to'):
        raise Refused('this host has no other game to switch to (set switch_to in the group config)')
    try:
        target = load_group(group['switch_to'], persist_ports=False)
    except (OSError, ValueError, KeyError) as error:
        raise Refused('the other game cannot be loaded: %s' % str(error)[:200])
    if target['group'] == group['group']:
        raise Refused('switch_to names this same group')
    return target


def front_address(group):
    """byond://host:port players reconnect to: the group's always-up front door, else its mainland."""
    regions = sorted(group['regions'], key=lambda region: (region['kind'] not in ALWAYS_UP_KINDS,
                                                           region['id'] != group['mainland']))
    host = group.get('public_host')
    if regions and is_multi_host(group):
        owner = region_owner(group, regions[0])
        host = ((group.get('hosts') or {}).get(owner) or {}).get('public_host') or host
    return 'byond://%s:%d' % (host, regions[0]['port']) if host and regions else None


def plan_game_switch(group, by='', now=None):
    """Record a passed game-mode vote. Returns the switch record (the one already planned, if any)."""
    now = int(time.time() if now is None else now)
    record = read_game_switch(group)
    if record and not record.get('started'):
        return record
    target = switch_target(group)
    record = {'to': group['switch_to'], 'to_game': target['game'], 'to_group': target['group'],
              'requested': now, 'deadline': now + group['switch_after_minutes'] * 60, 'ready': False,
              'by': str(by)[:32], 'address': front_address(target)}
    game_switch_path(group).parent.mkdir(parents=True, exist_ok=True)
    write_json_atomic(game_switch_path(group), record)
    return record


def mark_game_switch_ready(group):
    """The front world says its rounds are over: the planned switch may run now."""
    record = read_game_switch(group)
    if not record or record.get('started'):
        raise Refused('no game switch is planned')
    record['ready'] = True
    write_json_atomic(game_switch_path(group), record)
    return 'switching to %s now' % record['to_group']


def game_switch_status(group, now=None):
    """What the front world shows: whether a vote can switch games, and a planned or running switch."""
    if not group.get('switch_to'):
        return None
    now = int(time.time() if now is None else now)
    record = read_game_switch(group)
    if record:
        return {'to_game': record.get('to_game'), 'to_group': record.get('to_group'), 'address': record.get('address'),
                'planned': True, 'started': bool(record.get('started')), 'ready': bool(record.get('ready')),
                'deadline_minute': (int(record.get('deadline', now)) - gaia_host.BYOND_EPOCH) // 60,
                'seconds_left': max(0, int(record.get('deadline', now)) - now)}
    try:
        target = switch_target(group)
    except Refused:
        return None
    return {'to_game': target['game'], 'to_group': target['group'], 'address': front_address(target),
            'planned': False, 'started': False, 'switch_after_minutes': group['switch_after_minutes']}


def players_beyond_front(group, platform=None):
    """True while anyone may still play outside the front world (a battle, a fortress slot)."""
    for region, host in hosts(group, platform=platform):
        if region['id'] == group['mainland'] or region['kind'] in ALWAYS_UP_KINDS:
            continue
        if host.frozen():
            continue
        if not host.platform.listening(region['port']):
            continue
        world = host.world()
        if not isinstance(world, dict) or world.get('clients') != 0:
            return True  # a world that does not answer may still have players
    return False


def serve_game_switch(group, start, platform=None, now=None):
    """Run a planned game switch once it may (see GAME_SWITCH_FILE). Returns what it did, or None."""
    record = read_game_switch(group)
    if not record:
        return None
    now = int(time.time() if now is None else now)
    if record.get('started'):
        if now - int(record['started']) > GAME_SWITCH_KEEP_SECONDS:
            game_switch_path(group).unlink(missing_ok=True)
        return None
    if not (record.get('ready') or now >= int(record.get('deadline', 0)) or not players_beyond_front(group, platform)):
        return None
    argv = [group['python'], '-I', '-B', str(Path(__file__).resolve()), '--config', record['to'],
            'switch-game', '--from', group['_path']]
    folder = Path(group['root']) / '.game-switch'
    folder.mkdir(parents=True, exist_ok=True)
    pid = start(argv, str(Path(__file__).resolve().parent), folder / 'switch.log')
    record['started'] = now
    record['pid'] = pid
    write_json_atomic(game_switch_path(group), record)
    return 'switching to %s' % record['to_group']


def front_worlds(group, platform=None):
    """The (region, host) pairs that are a game's way in: its mainland and its always-up worlds."""
    return [(region, host) for region, host in hosts(group, platform=platform)
            if region['id'] == group['mainland'] or region['kind'] in ALWAYS_UP_KINDS]


def stop_worlds(group, platform=None):
    """Ask every running or sleeping world of a group to stop, as Save and stop does: ({region:
    answer}, {region: why not}). Fortress slots first, so each saves before its lobby goes."""
    stopping, refused = {}, {}
    order = sorted(hosts(group, platform=platform), key=lambda pair: pair[0]['kind'] in ALWAYS_UP_KINDS or pair[0]['id'] == group['mainland'])
    for region, host in order:
        if not host.frozen() and not host.platform.listening(region['port']):
            continue
        try:
            stopping[region['id']] = host.request('stop')
        except Refused as refusal:
            refused[region['id']] = str(refusal)
        except (OSError, RuntimeError, ValueError) as error:
            refused[region['id']] = 'stop failed: %s' % str(error)[:300]
    return stopping, refused


def start_front_worlds(group, platform=None):
    """Start a group's front worlds: ({region: answer}, {region: why not}). Its others start as usual."""
    starting, refused = {}, {}
    for region, host in front_worlds(group, platform):
        if host.platform.listening(region['port']):
            starting[region['id']] = 'already running'
            continue
        try:
            starting[region['id']] = host.request_operator_start()
        except Refused as refusal:
            refused[region['id']] = str(refusal)
        except (OSError, RuntimeError, ValueError) as error:
            refused[region['id']] = 'start failed: %s' % str(error)[:300]
    return starting, refused


def switch_game(path, source_path, platform=None, wait_seconds=SWITCH_WAIT_SECONDS, sleep=time.sleep, terminate=None):
    """Run the group at path on this host instead of the group at source_path (see above)."""
    group = load_group(path, persist_ports=False)
    source = load_group(source_path, persist_ports=False)
    if group['group'] == source['group']:
        raise Refused('--from names the same group')
    check_groups_together([group, source])  # one host service must be able to serve both
    try:
        return run_game_switch(group, source, path, source_path, platform, wait_seconds, sleep, terminate)
    except Refused:
        # A voted switch that cannot run lets the players vote again (serve_game_switch).
        game_switch_path(source).unlink(missing_ok=True)
        raise


def run_game_switch(group, source, path, source_path, platform, wait_seconds, sleep, terminate):
    # Refuse before anything stops: the game being left must stay up when the new one cannot
    # start (civ13.com went dark on 2026-12-16 while the lobby's first build still ran).
    front = front_worlds(group, platform)
    shared = set(listening_ports(group)) & set(listening_ports(source))
    if shared and not dormant(group):
        raise Refused('%s shares ports %s with %s, so it must be the one kept down; switch from it instead'
                      % (group['group'], ', '.join(str(p) for p in sorted(shared)), source['group']))
    for region, host in front:
        if region['port'] not in shared and host.platform.listening(region['port']):
            continue
        if host.lock.exists():
            raise Refused('%s is busy (%s); switch once it finishes' % (region['id'], host.read_state().get('action') or 'an action'))
        if not host.built_revision():
            raise Refused('%s has no build yet; run update for %s and switch once it is built' % (region['id'], group['group']))
    set_keep_down(source_path, True)
    stopping, refused = stop_worlds(source, platform)
    # A port the two games share (the public 1714) is free once the old world has had its
    # countdown and exited; the new one starts only then.
    waiting = sorted(port for port in shared if port in {r['port'] for r, _ in front})
    deadline = time.time() + wait_seconds
    probe = front[0][1].platform if front else None
    relay_shared = bool(source.get('relay_port')) and source['relay_port'] in shared
    source_ports = [r['port'] for r in source['regions']]
    while waiting and probe is not None and any(probe.listening(port) for port in waiting):
        if relay_shared and not any(probe.listening(port) for port in source_ports) and stop_relay(source, terminate):
            stopping['relay'] = 'ended'  # its worlds are down: the relay lets the public port go
            continue
        if time.time() >= deadline:
            return {'from': source['group'], 'to': group['group'], 'stopping': stopping, 'starting': {},
                    'refused': dict(refused, port='port %s is still in use after %d s; run switch-game again once %s has stopped'
                                    % (', '.join(str(p) for p in waiting), wait_seconds, source['group']))}
        sleep(5)
    set_keep_down(path, False)
    group = load_group(path, persist_ports=False)
    # A switch record left from when this game was last switched away from is over now.
    game_switch_path(group).unlink(missing_ok=True)
    starting, start_refused = start_front_worlds(group, platform)
    refused.update(start_refused)
    result = {'from': source['group'], 'to': group['group'], 'stopping': stopping, 'starting': starting, 'refused': refused}
    if group['transfers']:
        result['coordinator_started'] = ensure_coordinator(group)
    return result


def update_offline(group, only=None, platform=None):
    """Bring every region that is not running up to the latest group revision, so it is
    ready when it next starts; a running region is never stopped, woken or rebuilt.

    A stopped (or cold) region builds the update in its staging worktree, then copies it in
    (install_after_stage). An asleep region builds it the same way while it keeps sleeping,
    then is stopped (it saved before it froze) and the build copied in, so it wakes on it. The builds take turns in the
    group compile slot at low priority, so the running regions keep their CPU and memory.
    """
    accepted, skipped = {}, {}
    for region, host in hosts(group, only, platform):
        name = region['id']
        if not (host.repo / '.git').exists():
            skipped[name] = 'not set up'
            continue
        if fresh_world.pending(host).exists():
            skipped[name] = 'interrupted fresh-world archive'
            continue
        asleep = host.frozen()
        if not asleep and host.platform.listening(host.config['port']):
            skipped[name] = 'running'
            continue
        if host.lock.exists():
            skipped[name] = 'busy: %s' % (host.read_state() or {}).get('action')
            continue
        state = 'asleep' if asleep else 'cold' if host.cold() else 'stopped'
        host.state_dir.mkdir(parents=True, exist_ok=True)
        host.install_marker.write_text('update-offline\n', encoding='utf-8')
        try:
            accepted[name] = dict(host.request_stage(), state=state)
        except Refused as refusal:
            if 'already being staged' in str(refusal):
                # The running stage installs it when it finishes (it reads the marker last).
                accepted[name] = {'accepted': True, 'action': 'stage', 'state': state, 'already_staging': True,
                                  'operation': host.running_stage_operation()}
                continue
            gaia_host.remove_file(host.install_marker)
            skipped[name] = str(refusal)
    return {'accepted': accepted, 'skipped': skipped}


def region_view(port, timeout=10):
    """Ask a running region what it is and how it sees its peers (shard_region topic)."""
    try:
        with socket.create_connection(('127.0.0.1', port), timeout=timeout) as connection:
            connection.sendall(frame_query(b'shard_region=1&format=json&peers=1'))
            data = b''
            while len(data) < 4 or len(data) < 4 + struct.unpack('>H', data[2:4])[0]:
                part = connection.recv(65536)
                if not part:
                    return None
                data += part
        body = data[4:4 + struct.unpack('>H', data[2:4])[0]]
        if data[:2] != b'\x00\x83' or not body or body[0] != 6:
            return None
        answer = json.loads(body[1:].rstrip(b'\0').decode('utf-8'))
    except (OSError, ValueError):
        return None
    return answer if isinstance(answer, dict) else None


def process_alive(pid):
    """Whether pid runs. Asks the OS directly: the host service calls this every
    half minute, and a tasklist child flashed a console window on Windows."""
    return Platform().alive(pid)


def coordinator_pid(group):
    """The running coordinator's pid, or None."""
    return recorded_pid(Path(group['root']) / 'coordinator.pid')


def coordinator_never_established(database):
    """True when coordinator.sqlite exists but its coordinator never accepted any
    group: no roster, no decided home, recovery never ready, no bootstrap asked.

    Such a database holds no authority (nothing was ever decided), so asserting a
    clean bootstrap for it is the same as for a missing file. This happens when a
    coordinator without the flag starts first on a group Fresh world just cleared
    and creates the empty store; without this, every later start keeps the group
    held and no account can join. The coordinator still quarantines if any agent
    reports an earlier epoch or train history."""
    try:
        db = sqlite3.connect(Path(database).resolve().as_uri() + '?mode=ro', uri=True)
    except sqlite3.Error:
        return False
    try:
        ledger = dict(db.execute('SELECT key, value FROM ledger'))
        homes = db.execute('SELECT count(*) FROM home').fetchone()[0]
    except sqlite3.Error:
        return False
    finally:
        db.close()
    return (ledger.get('recovery') == 'unreconciled' and ledger.get('roster') == '[]' and ledger.get('rev') == '0'
            and ledger.get('bootstrap') == '0' and homes == 0)


def ensure_coordinator(group, start=detach, refresh=False, terminate=None):
    """Start the group's relay between region agents unless it already runs.

    With refresh, a coordinator started on other code than the source on disk is
    ended and started again (see transfer_code)."""
    if not group['transfers'] or not host_has_role(group, 'coordinator'):
        return False
    root = Path(group['root'])
    code = transfer_code()
    # Ships' courses open lands in these (docs/expedition-slots.md); a slot added
    # to the group restarts the coordinator like new code does.
    slots = [r['id'] for r in group['regions'] if r['kind'] == 'EXPEDITION']
    agents = {r['id']: r['transfer_port'] for r in group['regions']}
    lobby_gateway = next((r['id'] for r in group['regions'] if r['kind'] == 'GATEWAY'), None) if group['persistent'] else None
    pid = coordinator_pid(group)
    if pid:
        record = read_record(root / 'coordinator.json')
        # A new mainland or start region (the launcher's Start region) restarts it too.
        # A record from before either was kept counts as the current value.
        # So does a region whose agent moved to another port (set-port --transfer-port).
        if not refresh or (record.get('code') == code and record.get('slots', []) == slots
                           and record.get('agents', agents) == agents
                           and record.get('lobby_gateway') == lobby_gateway
                           and record.get('mainland', group['mainland']) == group['mainland']
                           and record.get('start_region', group['mainland']) == group['start_region']):
            return False
        try:
            # coordinator.pid can outlive its coordinator (a reboot) and name a reused pid.
            born = (root / 'coordinator.pid').stat().st_mtime
        except OSError:
            born = None
        try:
            (terminate or Platform().terminate)(pid, expect=process_safety.python_expect(born_before=born))
        except Unverified:
            pass  # not the coordinator: the pid file was stale, so leave that process alone and start one
    database = root / 'coordinator.sqlite'
    argv = [group['python'], str(TRANSFER_TOOLS / 'coordinator.py'), '--db', str(database), '--group', group['group'],
            '--mainland', group['mainland'], '--start-region', group['start_region']]
    if lobby_gateway:
        argv += ['--lobby-gateway', lobby_gateway]
    if not database.exists() or coordinator_never_established(database):
        # A new group, or one a group Fresh world just cleared. The coordinator
        # still quarantines if any agent reports an earlier epoch or train custody.
        argv.append('--bootstrap-new-group')
    for region in group['regions']:
        token = transfer_token_path(group, region)
        argv += ['--region', '%s=http://127.0.0.1:%d=%s' % (region['id'], region['transfer_port'], token)]
    if slots:
        argv += ['--slots', ','.join(slots), '--expeditions', str(expedition_slots.slots_dir(group))]
    pid = start(argv, root, root / 'coordinator.log')
    (root / 'coordinator.pid').write_text('%d\n' % pid, encoding='utf-8')
    write_record(root / 'coordinator.json', pid=pid, code=code, slots=slots, mainland=group['mainland'],
                 start_region=group['start_region'], agents=agents, lobby_gateway=lobby_gateway)
    return True


def version_findings(group, platform=None):
    """V1/V2/V5/V6/V8: what keeps the mainland from reporting the build it runs. Reported only;
    the fixes are a handover or update the manager runs through the normal actions."""
    authority = version_authority(group) or group['mainland']
    authority_region = next((r for r in group['regions'] if r['id'] == authority), None)
    if authority_region is not None and is_remote_region(group, authority_region):
        return []
    try:
        (_region, host), = hosts(group, authority, platform)
    except (ValueError, KeyError, Refused):
        return []
    if not host.platform.listening(host.config['port']) or host.frozen():
        return []  # down or asleep: the start and wake paths own that, not version reporting
    built = host.built_revision()
    world = host.world()
    evidence = {'built': built, 'running': (world or {}).get('revision')}
    found = []
    if world is None:
        found.append(host.finding('V5', 'bounded_retry', 'the mainland holds its port but does not answer', evidence,
                                  step='Wait for the mainland to load; if it never answers, check its log'))
    elif world.get('standby'):
        found.append(host.finding('V1', 'bounded_retry', 'a handover standby is present on the mainland', evidence,
                                  step='Wait for the handover to finish or time out'))
    elif not HEX40.fullmatch(str(world.get('revision') or '')):
        found.append(host.finding('V2', 'escalate', 'the world on the mainland port does not identify its build', evidence,
                                  step='Check which process holds port %s' % host.config['port']))
    elif built and world['revision'] != built:
        found.append(host.finding('V6', 'escalate', 'the mainland runs %s but its record says %s' % (world['revision'][:8], built[:8]),
                                  evidence, step='Update or hand over the mainland when it is empty'))
    elif not world.get('ready') or world.get('restart_hold'):
        found.append(host.finding('V5', 'bounded_retry', 'the mainland world is not ready', evidence,
                                  step='Wait; never restart it with players on it'))
    if found and len(group['regions']) > 1:
        first = found[0]
        found.append(host.finding('V8', 'bounded_retry',
                                  'other regions wait for the mainland: %s' % first['detail'],
                                  {'blocking': first['id']}, step=first['step']))
    return found


TRANSFER_STUCK_SECONDS = 300
TRANSFER_AGENT_QUERY_SECONDS = 2
TRANSFER_AGENT_STOP_SECONDS = 5
TRANSFER_AGENT_STUCK_SECONDS = 120
TRANSFER_AGENT_LOG_MAX_BYTES = 2 * 1024 * 1024


def _rotate_agent_log(log_path, max_bytes=TRANSFER_AGENT_LOG_MAX_BYTES):
    """Rotate agent.log to agent.log.1 once it reaches max_bytes.

    An open handle on Windows must never keep the replacement agent from starting."""
    try:
        if log_path.exists() and log_path.stat().st_size >= max_bytes:
            os.replace(log_path, log_path.with_name(log_path.name + '.1'))
    except OSError:
        pass
# Agents listen on loopback: never route their status request through a proxy.
_TRANSFER_OPENER = urllib.request.build_opener(urllib.request.ProxyHandler({}))
_AGENT_STOP_LOCK = threading.Lock()
_AGENT_STOP_HELD = threading.local()


def agent_stop_file(config):
    """While this exists the host service leaves this region's transfer agent stopped."""
    return Path(config['state_dir']) / 'agent.stopped'


@contextlib.contextmanager
def transfer_agent_action_lock(config):
    """Serialize start, stop and restart across this process and other shard_group
    processes. Stop holds it while it writes the marker and ends the old or pending
    agent; start and restart hold it across their launch so a Stop cannot race them."""
    lock_path = Path(config['state_dir']) / 'agent.action.lock'
    lock_path.parent.mkdir(parents=True, exist_ok=True)
    held = getattr(_AGENT_STOP_HELD, 'paths', None)
    if held is None:
        held = _AGENT_STOP_HELD.paths = set()
    key = str(lock_path)
    if key in held:
        yield
        return
    with _AGENT_STOP_LOCK:
        held.add(key)
        try:
            descriptor = os.open(lock_path, os.O_RDWR | os.O_CREAT, 0o600)
            stream = os.fdopen(descriptor, 'r+b')
            try:
                deadline = time.monotonic() + 60
                if os.name == 'nt':
                    import msvcrt
                    while True:
                        try:
                            stream.seek(0)
                            msvcrt.locking(stream.fileno(), msvcrt.LK_NBLCK, 1)
                            break
                        except OSError:
                            if time.monotonic() >= deadline:
                                raise RuntimeError('the transfer agent action lock is still held')
                            time.sleep(0.05)
                    try:
                        yield
                    finally:
                        stream.seek(0)
                        msvcrt.locking(stream.fileno(), msvcrt.LK_UNLCK, 1)
                else:
                    import fcntl
                    while True:
                        try:
                            fcntl.flock(stream.fileno(), fcntl.LOCK_EX | fcntl.LOCK_NB)
                            break
                        except BlockingIOError:
                            if time.monotonic() >= deadline:
                                raise RuntimeError('the transfer agent action lock is still held')
                            time.sleep(0.05)
                    try:
                        yield
                    finally:
                        fcntl.flock(stream.fileno(), fcntl.LOCK_UN)
            finally:
                stream.close()
        finally:
            held.discard(key)


def pending_transfer_agent(config):
    """The recorded transfer-agent pid while it is a live Python process that started
    before its record was written, else None. A pid reused by another process, or a
    record from before the machine last booted, is not an agent."""
    record_path = Path(config['state_dir']) / 'agent.json'
    try:
        record = read_record(record_path)
        pid = record.get('pid')
        written = record_path.stat().st_mtime
    except (OSError, ValueError):
        return None
    if type(pid) is not int or pid <= 0:
        return None
    boot = Platform().boot_time()
    if boot is not None and boot > written + 60:
        return None
    ident = process_safety.identity(pid)
    if ident is None:
        return None
    if process_safety.python_expect(born_before=written).problem(ident) is not None:
        return None
    return pid


def transfer_agent_query(config, port, timeout=TRANSFER_AGENT_QUERY_SECONDS):
    """Ask one loopback transfer agent for its store summary (/status), or return
    {'error': ...}. The token is read here and never returned or printed."""
    try:
        token = (Path(config['repository']) / 'config' / 'transfer-token.txt').read_text(encoding='utf-8').strip()
    except OSError:
        return {'error': 'the transfer token file is unreadable'}
    request = urllib.request.Request(
        'http://127.0.0.1:%d/status' % port, data=b'{}', method='POST',
        headers={'Content-Type': 'application/json', 'X-Transfer-Token': token})
    try:
        with _TRANSFER_OPENER.open(request, timeout=timeout) as response:
            answer = json.loads(response.read(1048576).decode('utf-8'))
    except urllib.error.HTTPError as error:
        try:
            refusal = json.loads(error.read(4096).decode('utf-8')).get('error')
        except (OSError, ValueError, AttributeError):
            refusal = None
        return {'error': 'the status request was refused (HTTP %d)%s'
                % (error.code, ': ' + str(refusal)[:120] if refusal else '')}
    except (OSError, ValueError):
        return {'error': 'the agent did not answer its status request'}
    if type(answer) is not dict or answer.get('ok') is not True or type(answer.get('result')) is not dict:
        refusal = answer.get('error') if type(answer) is dict else None
        return {'error': str(refusal)[:200] if refusal else 'the agent gave no status answer'}
    return answer['result']


def transfer_agent_status(group, region, platform=None, query=None, code=None):
    """One region's transfer-agent state and store counts, without changing anything."""
    config = region_config(group, region)
    port = region.get('transfer_port') or config.get('transfer_port')
    if not port:
        return None
    agent_platform = platform or RegionPlatform(config)
    entry = {'id': region['id'], 'name': region.get('name') or region['id'], 'port': int(port),
             'running': False, 'pid': None, 'pids': [], 'starting': False, 'stopped': False, 'outdated': False,
             'answering': False, 'started_seconds_ago': None, 'hold_reason': None, 'active': None, 'pending': None,
             'journal': None, 'ledger_seq': None, 'error': None,
             'log': str(Path(config['state_dir']) / 'agent.log')}
    try:
        entry['stopped'] = agent_stop_file(config).exists()
    except OSError:
        pass
    record_path = Path(config['state_dir']) / 'agent.json'
    try:
        entry['started_seconds_ago'] = max(0, int(time.time() - record_path.stat().st_mtime))
    except OSError:
        pass
    try:
        running = bool(agent_platform.listening(port))
    except (OSError, ValueError, AttributeError) as error:
        entry['error'] = 'could not check the transfer port: %s' % str(error)[:160]
        running = False
    entry['running'] = running
    pids = []
    if running:
        try:
            pids = [pid for pid in agent_platform.listener_pids(port) if type(pid) is int and pid > 0][:8]
        except (OSError, ValueError, AttributeError):
            pids = []
    entry['pids'] = pids
    record = {}
    try:
        record = (agent_platform.agent_record_now() if hasattr(agent_platform, 'agent_record_now')
                  else read_record(record_path))
    except (OSError, ValueError):
        record = {}
    if type(record) is not dict:
        record = {}
    record_pid = record.get('pid') if type(record.get('pid')) is int and record['pid'] > 0 else None
    if not running and not entry['stopped'] and record_pid is not None:
        entry['starting'] = pending_transfer_agent(config) == record_pid
    if pids:
        entry['pid'] = pids[0]
    elif entry['starting']:
        entry['pid'] = record_pid
    if running:
        if code is None:
            code = transfer_code()
        flags_match = (record.get('lobby_gateway', False) == bool(config.get('lobby_gateway'))
                       and record.get('vehicle_lock_handoffs', False) == bool(config.get('vehicle_lock_handoffs')))
        listeners_match = not pids or pids == [record.get('pid')]
        entry['outdated'] = record.get('code') != code or not flags_match or not listeners_match
        snapshot = (query or transfer_agent_query)(config, port)
        if isinstance(snapshot, dict) and snapshot.get('error'):
            entry['error'] = str(snapshot['error'])[:240]
        elif not isinstance(snapshot, dict):
            entry['error'] = 'the agent did not answer its status request'
        else:
            entry['answering'] = True
            hold = snapshot.get('hold_reason')
            if isinstance(hold, str) and hold.strip():
                entry['hold_reason'] = hold.replace('\r', ' ').replace('\n', ' ').strip()[:300]
            active = snapshot.get('active')
            if isinstance(active, list):
                entry['active'] = len(active)
            pending = snapshot.get('pending_transfers')
            if isinstance(pending, list):
                entry['pending'] = len(pending)
            journal = snapshot.get('journal')
            if type(journal) is int and journal >= 0:
                entry['journal'] = journal
            seq = snapshot.get('ledger_seq')
            if type(seq) is int and seq >= 0:
                entry['ledger_seq'] = seq
    return entry


def transfer_agents_status(group, platform=None, query=None):
    """Every region's transfer agent: running, stopped on request, outdated, held and
    the store summary the agent answers for itself (agent.py /status)."""
    if not group['transfers']:
        return {'configured': False}
    regions = [region for region in local_regions(group) if region.get('transfer_port')]
    code = transfer_code()

    def one(region):
        try:
            return transfer_agent_status(group, region, platform, query, code)
        except (OSError, ValueError, RuntimeError) as error:
            return {'id': region['id'], 'name': region.get('name') or region['id'], 'port': int(region['transfer_port']),
                    'running': False, 'pid': None, 'pids': [], 'starting': False, 'stopped': False, 'outdated': False,
                    'answering': False, 'started_seconds_ago': None, 'hold_reason': None, 'active': None,
                    'pending': None, 'journal': None, 'ledger_seq': None,
                    'error': 'its transfer agent status could not be read: %s' % str(error)[:200], 'log': None}
    # Each store answers for itself within the timeout; asking them together lets
    # stalled listeners overlap, though a query waits for a free worker when all 16 are busy.
    if platform is None and len(regions) > 1:
        with concurrent.futures.ThreadPoolExecutor(max_workers=min(16, len(regions))) as pool:
            entries = list(pool.map(one, regions))
    else:
        entries = [one(region) for region in regions]
    try:
        coordinator = coordinator_pid(group) is not None
    except (OSError, ValueError, RuntimeError):
        coordinator = False
    return {'configured': True, 'group': group['group'], 'coordinator': coordinator,
            'regions': {region['id']: entry for region, entry in zip(regions, entries)}}


def transfer_agent_target(group, region_id):
    """The region and its config for a single transfer-agent action, refusing any
    region this group does not have or has not set up."""
    if not group['transfers']:
        raise Refused('this group has no transfers')
    region = next((r for r in group['regions'] if r['id'] == region_id), None)
    if region is None:
        raise Refused('no region %s in the group' % region_id)
    if is_remote_region(group, region):
        raise Refused('region %s belongs to host %s, not %s' % (region_id, region_owner(group, region), this_host(group)))
    config = region_config(group, region)
    if not config.get('transfer_port'):
        raise Refused('region %s has no transfer port' % region_id)
    folder = region_dir(group, region_id)
    if not (folder / '.git').exists() or not (folder / 'config' / 'transfer-token.txt').is_file():
        raise Refused('region %s is not set up; run setup first' % region_id)
    return region, config


def end_transfer_agent(platform, port, kill=None, wait=TRANSFER_AGENT_STOP_SECONDS,
                       pending=None):
    """End every agent listening on port and any recorded pending start, never a
    non-Python process. Returns (was_running, still_running, not_ended_reason)."""
    try:
        pids = [pid for pid in platform.listener_pids(port) if type(pid) is int and pid > 0]
    except (OSError, ValueError, AttributeError) as error:
        return True, True, 'could not check the transfer port: %s' % str(error)[:160]
    if pending is not None and pending not in pids:
        pids.append(pending)
    try:
        listening = bool(platform.listening(port))
    except (OSError, ValueError):
        listening = bool(pids)
    was_running = bool(pids) or listening
    not_ended = None
    terminate = kill or platform.terminate

    def alive(pid):
        try:
            return bool(platform.alive(pid)) if hasattr(platform, 'alive') else process_alive(pid)
        except (OSError, ValueError):
            return False

    for pid in pids:
        try:
            terminate(pid, expect=process_safety.python_expect())
        except Unverified as error:
            not_ended = str(error)
        except (OSError, RuntimeError) as error:
            not_ended = str(error)
    deadline = time.monotonic() + max(0.0, wait)
    while not_ended is None and time.monotonic() < deadline:
        if not platform.listening(port) and (pending is None or not alive(pending)):
            break
        time.sleep(0.1)
    try:
        remaining = [pid for pid in platform.listener_pids(port) if type(pid) is int and pid > 0]
    except (OSError, ValueError, AttributeError):
        remaining = pids
    if pending is not None and alive(pending) and pending not in remaining:
        remaining.append(pending)
    try:
        running = bool(remaining) or bool(platform.listening(port))
    except (OSError, ValueError):
        running = bool(remaining)
    if running and not_ended is None:
        not_ended = 'the agent is still listening on port %d' % port
    return was_running, running, not_ended


def transfer_agent_start(group, region_id, start=None):
    """Start a region's transfer agent and clear its stopped-on-request marker."""
    _region, config = transfer_agent_target(group, region_id)
    if group_fresh_world.paused(group):
        raise Refused('a group fresh world is in progress; recover it before starting transfer agents')
    port = config['transfer_port']
    platform = RegionPlatform(config)
    with transfer_agent_action_lock(config):
        if group_fresh_world.paused(group):
            raise Refused('a group fresh world is in progress; recover it before starting transfer agents')
        agent_stop_file(config).unlink(missing_ok=True)
        started = platform.start_agent(start=start)
    try:
        running = bool(platform.listening(port))
    except (OSError, ValueError):
        running = False
    return {'region': region_id, 'started': bool(started), 'running': running, 'stopped': False}


def transfer_agent_stop(group, region_id, platform=None, kill=None, wait=TRANSFER_AGENT_STOP_SECONDS):
    """Stop one region's transfer agent and keep the host service from restarting it
    until transfer-agent-start. Travel to and from that region waits meanwhile."""
    _region, config = transfer_agent_target(group, region_id)
    platform = platform or RegionPlatform(config)
    port = config['transfer_port']
    stop_file = agent_stop_file(config)
    with transfer_agent_action_lock(config):
        stop_file.parent.mkdir(parents=True, exist_ok=True)
        stop_file.write_text('stopped on request\n', encoding='utf-8')
        pending = pending_transfer_agent(config)
        was_running, running, not_ended = end_transfer_agent(platform, port, kill, wait, pending)
        if not running and pending is not None:
            try:
                alive = platform.alive(pending) if hasattr(platform, 'alive') else process_alive(pending)
            except (OSError, ValueError):
                alive = False
            if alive:
                running = True
                not_ended = not_ended or 'the starting agent did not end'
    result = {'region': region_id, 'stop_requested': True, 'was_running': was_running,
              'stopped': not running, 'running': running}
    if not_ended:
        result['not_ended'] = not_ended
    return result


def transfer_agent_restart(group, region_id, platform=None, kill=None, start=None,
                           wait=TRANSFER_AGENT_STOP_SECONDS):
    """End a region's running transfer agent, if any, and start a fresh one."""
    _region, config = transfer_agent_target(group, region_id)
    if group_fresh_world.paused(group):
        raise Refused('a group fresh world is in progress; recover it before starting transfer agents')
    platform = platform or RegionPlatform(config)
    port = config['transfer_port']
    with transfer_agent_action_lock(config):
        if group_fresh_world.paused(group):
            raise Refused('a group fresh world is in progress; recover it before starting transfer agents')
        agent_stop_file(config).unlink(missing_ok=True)
        pending = pending_transfer_agent(config)
        _was_running, running, not_ended = end_transfer_agent(platform, port, kill, wait, pending)
        if running:
            return {'region': region_id, 'restarted': False, 'running': True, 'stopped': False,
                    'not_ended': not_ended or 'the old agent did not stop'}
        started = platform.start_agent(start=start)
    try:
        now_running = bool(platform.listening(port))
    except (OSError, ValueError):
        now_running = False
    return {'region': region_id, 'restarted': bool(started), 'started': bool(started),
            'running': now_running, 'stopped': False}


def transfer_stuck_rows(group, region):
    """The region's stuck transfer rows from tools/transfer_storage (agent.py stuck), or None
    when it has no store or the tool cannot answer."""
    store = Path(region_config(group, region)['state_dir']) / 'transfers.sqlite'
    if not store.exists():
        return []
    try:
        done = subprocess.run([sys.executable, '-I', '-B', str(TRANSFER_TOOLS / 'agent.py'), 'stuck', '--store', str(store),
                               '--older-than', str(TRANSFER_STUCK_SECONDS)], capture_output=True, text=True, timeout=20)
    except (OSError, subprocess.SubprocessError):
        return None
    line = next((l for l in reversed(done.stdout.splitlines()) if l.startswith('{') or l.startswith('[')), None)
    try:
        value = json.loads(line) if line else None
    except ValueError:
        return None
    if isinstance(value, dict):
        value = value.get('rows', value.get('stuck'))
    return value if isinstance(value, list) else None


def transfer_finding(region_id, row):
    """One stuck transfer row as a finding (DESIGN.md sec. 5, T1-T9). shard_group heals none of
    them: the manager wakes peers or calls request_save / abort-stale, which recheck their own guard."""
    phase, age = row.get('phase'), row.get('age_s') or 0
    evidence = dict(row)
    def make(finding_id, klass, detail, step):
        return {'id': finding_id, 'region': region_id, 'class': klass, 'detail': detail, 'evidence': evidence,
                'heal': None, 'step': step}
    if row.get('hold_reason') and 'rollback' in str(row['hold_reason']):
        return make('T6', 'escalate', 'travel store held: %s' % row['hold_reason'], 'Review the effects, then clear the travel hold')
    if phase == 'Escrowed' and age >= 900:
        return make('T1', 'bounded_retry', 'transfer %s escrowed for %d s' % (row.get('transfer_id'), age),
                    'Start %s; abort-stale only if it still never answers' % row.get('peer'))
    if phase == 'Requested':
        return make('T2', 'bounded_retry', 'transfer %s waiting for a save' % row.get('transfer_id'), 'Request a save')
    if row.get('peer_pending_outbox'):
        return make('T3', 'bounded_retry', '%d messages wait for %s' % (row['peer_pending_outbox'], row.get('peer')),
                    'Start %s' % row.get('peer'))
    if phase == 'CommitDecided':
        return make('T4', 'escalate', 'transfer %s committed but its destination is gone' % row.get('transfer_id'),
                    'Restore or start %s' % row.get('peer'))
    if phase == 'CommitReceived':
        return make('T5', 'bounded_retry', 'transfer %s arrived but did not land' % row.get('transfer_id'), 'Request a save')
    return make('T9', 'escalate', 'transfer %s stuck in %s' % (row.get('transfer_id'), phase), 'Read relay-errors.jsonl')


def region_diagnose(host):
    """The per-region gaia_host diagnose (slice S1) when this host has it, else nothing."""
    own = getattr(gaia_host.Host, 'diagnose', None)
    if own is None:
        return []
    answer = own(host)
    return list((answer or {}).get('findings') or [])


def diagnose_group(group, only=None, platform=None, per_region=region_diagnose, stuck=transfer_stuck_rows,
                   versions=version_findings):
    """One answer for the manager (DESIGN.md sec. 3.1): every region's gaia_host findings,
    shard_group's own stage/slot findings, the mainland version findings and stuck transfers.
    One region that cannot be read becomes a finding instead of hiding the rest."""
    if only is not None:
        target = next((r for r in group['regions'] if r['id'] == only), None)
        if target is None:
            raise Refused('no region %s in the group' % only)
        if is_remote_region(group, target):
            local = getattr(gaia_host, 'state_dir_local', None)
            state_local = True
            if local is not None:
                try:
                    state_local = local(Path(group['root'])) is not False
                except (OSError, TypeError, ValueError):
                    state_local = False
            return {'schema': 1, 'group': group['group'], 'state_dir_local': state_local, 'findings': []}
    findings, seen_slots = [], set()
    for region, host in hosts(group, only, platform):
        try:
            findings += per_region(host)
        except Exception as error:  # noqa: BLE001 - reported, never hidden
            findings.append(host.finding('P17', 'bounded_retry', 'region diagnose failed: %s' % str(error)[:200],
                                         step='Restart the host service'))
        for one in host.group_findings():
            if one['id'] == 'L6':  # group slots are shared: report each once
                key = one['evidence'].get('slot')
                if key in seen_slots:
                    continue
                seen_slots.add(key)
            findings.append(one)
        if group.get('transfers'):
            rows = stuck(group, region)
            if rows is None:
                findings.append(host.finding('T9', 'escalate', 'the travel store could not report stuck transfers',
                                             step='Check tools/transfer_storage agent.py stuck on this region'))
            else:
                findings += [transfer_finding(region['id'], row) for row in rows]
    if only is None:
        findings += versions(group, platform)
    local = getattr(gaia_host, 'state_dir_local', None)
    state_local = True
    if local is not None:
        try:
            state_local = local(Path(group['root'])) is not False
        except (OSError, TypeError, ValueError):
            state_local = False
    return {'schema': 1, 'group': group['group'], 'state_dir_local': state_local, 'findings': findings}


INSTALL_MARKER_MIN_AGE = 300  # seconds; the gap before request_stage takes stage.lock is far shorter

GROUP_HEALS = ('L5', 'L6', 'L7', 'L9', 'V7')


def heal_group(group, region_id, finding_id, platform=None):
    """shard_group heal --region R --finding ID. Region findings gaia_host owns are passed to it."""
    (_region, host), = hosts(group, region_id, platform)
    if finding_id in GROUP_HEALS:
        return host.group_heal(finding_id)
    own = getattr(gaia_host.Host, 'heal', None)
    if own is not None:
        return own(host, finding_id)
    return {'ok': True, 'healed': False, 'refused': '%s has no automatic heal' % finding_id, 'finding': finding_id}


def group_busy(group):
    """Whether a region runs an action or a handover: helpers are not restarted then,
    because the world saving or handing over talks to its agent."""
    root = Path(group['root'])
    if (root / '.staging' / 'handover.lock').exists():
        return True
    return any((Path(region_config(group, region)['state_dir']) / 'action.lock').exists() for region in local_regions(group))


def group_check_update(group, only=None, platform=None):
    """One update line for the group (the launcher's server row), with each region's
    own answer under "regions". Fetches at most once; never modifies a world."""
    if game_profile(group).get('sidecar'):
        return mtgpocket_service.check_update(group, only)
    selected = hosts(group, only, platform)
    if not selected:
        return {'component': 'server', 'current': None, 'available': None, 'behind': 0,
                'can_update': False, 'reason': 'no local regions on this host', 'regions': {}}
    if any(not host.bounded_by_mainland(group) for _region, host in selected):
        fetch_remote(group, platform)
    group = dict(group, fetch=None, _check_cache={})  # no more fetches; memoize repeated checks in this call
    listening_ports = Platform().listening_ports() if platform is None else None
    regions = {}
    for region, host in selected:
        host.config['_group'] = group
        if listening_ports is not None and isinstance(host.platform, Platform):
            host.platform._listening_ports = listening_ports
        regions[region['id']] = host.check_update()
    # The furthest-behind region is the group's line, so "current" is that region's
    # build: a region already updated must not show as "x -> x" beside its count.
    worst = max(regions.values(), key=lambda answer: (answer['behind'], answer['reason'] != 'up to date'))
    behind = worst['behind']
    reasons = sorted({answer['reason'] for answer in regions.values()
                      if answer['reason'] and (answer['behind'] or not behind and answer['reason'] != 'up to date')})
    return {'component': 'server', 'current': worst['current'], 'available': worst['available'], 'behind': behind,
            'can_update': bool(behind) and not reasons, 'reason': None if behind and not reasons else ('; '.join(reasons) or 'up to date'),
            'regions': regions}


def region_summary(group, platform=None):
    """Every region's state and player count, for the bot's status line. Never asks a
    sleeping world anything (that would queue a connection and wake it)."""
    summary = []
    for region in group['regions']:
        if is_remote_region(group, region):
            summary.append({'id': region['id'], 'name': region['name'], 'kind': region['kind'], 'port': region['port'],
                            'state': 'remote', 'host': region_owner(group, region), 'players': None})
            continue
        host = RegionHost(region_config(group, region), platform)
        try:
            entry = host.status()
        except (OSError, RuntimeError, ValueError) as error:
            entry = {'state': 'unknown', 'error': str(error)[:120]}
        world = entry.get('world') or {}
        summary.append({'id': region['id'], 'name': region['name'], 'kind': region['kind'], 'port': region['port'],
                        'state': entry.get('state', 'unknown'),
                        'players': world.get('clients') if type(world.get('clients')) is int else None})
    return summary


def help_dir(group):
    """Where the group keeps the shared Player Help control files and log."""
    return Path(group['root']).absolute() / 'player-help'


def help_stop_file(group):
    """While this exists the shared service stays stopped (help-stop)."""
    return help_dir(group) / 'stopped'


def help_legacy_markers(group):
    """Per-region <id>.off / <id>.on markers from when regions were started and stopped one
    by one. The shared service now serves every region; help-start and help-stop clear them."""
    folder = help_dir(group)
    return [folder / ('%s.%s' % (region['id'], kind)) for region in group['regions'] for kind in ('off', 'on')]


def help_spool(group, region_id, folder=None):
    return (folder or region_dir(group, region_id)) / 'SQL' / 'player-help'


def help_worlds(group):
    """{id: game folder} of every world the shared service answers in: this group's own, first, then
    those of the Civ13 servers beside it (Sol Zero, Outbreak, ...), which have no service of their own.
    A server that is switched off or not set up yet is left out."""
    worlds = {region['id']: region_dir(group, region['id']) for region in local_regions(group)}
    if group.get('served_by'):
        return worlds
    for other in companions(group):
        if other.get('game', 'civ13') != 'civ13' or other.get('player_help') or dormant(other):
            continue
        for region in local_regions(other):
            folder = region_dir(other, region['id'])
            name = region['id'] if region['id'] not in worlds else '%s-%s' % (other['group'], region['id'])
            if name not in worlds and re.fullmatch(r'[a-z0-9_-]{1,32}', name) and folder.is_dir():
                worlds[name] = folder
    return worlds


def help_games(group):
    """{game: checkout} of the other games whose wiki and code Help may read on this host.

    player_help.games names one outright. Otherwise it is the front world's folder of that game's
    group, which holds the build people play, or else the game's checkout (that one can be older)."""
    named = (group.get('player_help') or {}).get('games') or {}
    others = companions(group)
    if group.get('switch_to'):
        try:
            others.append(load_group(group['switch_to'], persist_ports=False))
        except (OSError, ValueError, Refused):
            pass
    found = {}
    for game, checkout, repository in (('ps13', ps13_checkout, PS13_REPOSITORY), ('kepler', kepler_checkout, KEPLER_REPOSITORY)):
        places = [Path(named[game])] if game in named else []
        for other in others:
            if other.get('game') == game:
                places += [region_dir(other, front_region(other)), Path(other['repository'])]
        # A developer's own copy beside the main game's, under the repository's name.
        places += [checkout(group), Path(group['repository']).resolve().parent / repository.rsplit('/', 1)[-1]]
        place = next((place for place in places if (place / 'wiki' / 'src').is_dir()), None)
        if place:
            found[game] = str(place.absolute())
    return found


def help_cards(group):
    """{'spool': folder} where the card game's server beside this group asks Help about decks, or {}."""
    if group.get('served_by'):
        return {}
    other = next((other for other in companions(group) if other.get('game') == 'mtgpocket' and not dormant(other)), None)
    return {'spool': str(mtgpocket_service.help_spool(other))} if other else {}


def help_pid(group, region_id, now=time.time, folder=None):
    """The process serving this region's spool, or None: the shared service, or an older
    standalone bridge. A standalone bridge we started recently may still be loading."""
    pid = recorded_pid(help_spool(group, region_id, folder) / 'worker.lock' / 'pid')
    if pid:
        return pid
    started = help_dir(group) / ('%s.pid' % region_id)
    try:
        if now() - started.stat().st_mtime < HELP_STARTING_SECONDS:
            return recorded_pid(started)
    except OSError:
        pass
    return None


def help_settings(group):
    settings = group.get('player_help')
    if not settings:
        raise Refused('player_help is not configured for this group')
    return settings


def help_wanted(group):
    """Whether the host service keeps the shared service running: configured and not stopped on request."""
    return bool(group.get('player_help')) and not help_stop_file(group).exists()


def help_shared_pid(group):
    return recorded_pid(help_dir(group) / 'shared' / 'worker.lock' / 'pid')


def help_shared_starting_pid(group):
    path = help_dir(group) / 'shared' / 'pid'
    try:
        if time.time() - path.stat().st_mtime < HELP_SHARED_START_SECONDS:
            return recorded_pid(path)
    except OSError:
        pass
    return None


def write_changed_json(path, data):
    """Write data to path in one step, unless it holds that already. Supervise and an operator's
    help-start can run at the same time."""
    try:
        if json.loads(path.read_text(encoding='utf-8')) == data:
            return
    except (OSError, ValueError):
        pass
    temp = None
    try:
        with tempfile.NamedTemporaryFile(mode='w', encoding='utf-8', dir=path.parent, prefix=path.stem + '-', delete=False) as handle:
            temp = Path(handle.name)
            json.dump(data, handle)
        gaia_host.replace_file(temp, path)
    finally:
        if temp is not None:
            temp.unlink(missing_ok=True)


def ensure_help(group, start=detach):
    """Keep one Player Help service running for the whole group and the servers beside it. It serves
    every region's own spool; the regions.json manifest tells it where they are, games.json
    where the other games' wikis are and cards.json where the card game asks about decks."""
    settings = group.get('player_help')
    folder = help_dir(group)
    manifest = folder / 'regions.json'
    if not settings and not manifest.is_file():
        return [], {}
    try:
        folder.mkdir(parents=True, exist_ok=True)
        worlds = help_worlds(group) if settings else {}
        # "listed" stays in the manifest for a service started by older host scripts.
        write_changed_json(manifest, {region_id: {'game_root': str(place.absolute()), 'listed': True} for region_id, place in worlds.items()})
        write_changed_json(folder / 'games.json', help_games(group) if settings else {})
        write_changed_json(folder / 'cards.json', help_cards(group) if settings else {})
        if not help_wanted(group):
            return [], {}
        wanted = [region_id for region_id, place in worlds.items() if not help_pid(group, region_id, folder=place)]
        if not wanted or help_shared_pid(group) or help_shared_starting_pid(group):
            return [], {}
        shared = folder / 'shared'
        shared.mkdir(exist_ok=True)
        starting = shared / 'pid'
        bridge = HERE.parent / 'player_help_bridge.py'
        if not bridge.is_file():
            raise OSError('Host Player Help bridge is missing; update the host scripts together.')
        config = Path(group['_path']).parent / settings['config']
        argv = [group['python'], '-I', '-B', str(bridge), '--group-manifest', str(manifest),
                '--config', str(config)]
        pid = start(argv, folder, shared / 'worker.log')
        starting.write_text('%d\n' % pid, encoding='utf-8')
        return wanted, {}
    except OSError as error:
        return [], {'host': str(error)[:300]}


def help_status(group, now=time.time):
    """The one shared service: whether it runs, its pid and log, how many regions it is
    answering in with a fresh heartbeat and its freshest heartbeat. "regions" has each region's spool for detail."""
    settings = group.get('player_help')
    if not settings:
        return {'configured': False}
    shared = help_shared_pid(group)
    pid = shared or help_shared_starting_pid(group)
    regions = {}
    ages = []
    answering = 0
    for region_id, place in help_worlds(group).items():
        owner = help_pid(group, region_id, now, place)
        entry = {'pid': owner, 'enabled': False}
        health = help_spool(group, region_id, place) / 'health.json'
        try:
            answer = json.loads(health.read_text(encoding='utf-8'))
            age = max(0, int(now() - health.stat().st_mtime))
            entry['enabled'] = owner is not None and type(answer) is dict and answer.get('enabled') is True
            entry['heartbeat_age_seconds'] = age
            if owner is not None and owner == shared:
                ages.append(age)
                if (entry['enabled'] and age < HELP_HEARTBEAT_FRESH_SECONDS
                        and isinstance(answer.get('sequence'), str) and answer['sequence']):
                    answering += 1
        except (OSError, ValueError):
            pass
        regions[region_id] = entry
    service = {'running': pid is not None, 'pid': pid, 'starting': shared is None and pid is not None,
               'log': str(help_dir(group) / 'shared' / 'worker.log'),
               'regions': len(regions),
               'answering': answering,
               'heartbeat_age_seconds': min(ages) if ages else None,
               'other_workers': sorted(r for r, entry in regions.items() if entry['pid'] and entry['pid'] != shared)}
    return {'configured': True, 'stopped': not help_wanted(group), 'config': settings['config'],
            'service': service, 'regions': regions}


def help_start(group, start=detach):
    """Clear the stop marker (and older per-region markers) so the host service keeps the
    shared service running, and start it now."""
    help_settings(group)
    help_dir(group).mkdir(parents=True, exist_ok=True)
    help_stop_file(group).unlink(missing_ok=True)
    for marker in help_legacy_markers(group):
        marker.unlink(missing_ok=True)
    started, errors = ensure_help(group, start)
    return {'started': started, 'errors': errors}


def help_stop(group, timeout=HELP_STOP_SECONDS, sleep=time.sleep, clock=time.monotonic, kill=None):
    """Stop the shared service and keep it stopped until help-start. It stops admitting
    questions and exits once its answers in progress finish. An older standalone bridge
    still holding a region's spool is ended after the wait."""
    help_settings(group)
    help_dir(group).mkdir(parents=True, exist_ok=True)
    help_stop_file(group).write_text('stopped on request\n', encoding='utf-8')
    for marker in help_legacy_markers(group):
        marker.unlink(missing_ok=True)
    ids = [r['id'] for r in group['regions']]
    shared = help_shared_pid(group)
    running = {r: help_pid(group, r) for r in ids}
    running = {r: pid for r, pid in running.items() if pid}
    stopped = sorted(running)

    def still_running(region, pid):
        if pid == shared:
            return recorded_pid(help_spool(group, region) / 'worker.lock' / 'pid') == pid
        return process_alive(pid)

    def host_draining():
        return help_shared_pid(group) or help_shared_starting_pid(group)

    deadline = clock() + timeout
    while (running or host_draining()) and clock() < deadline:
        sleep(1)
        running = {r: pid for r, pid in running.items() if still_running(r, pid)}
    kill = kill or Platform().kill_tree
    refused = {}
    for one, pid in running.items():
        if pid == shared or pid == help_shared_pid(group):
            # Never kill the shared service mid-answer; it exits on its own once drained.
            refused[one] = 'Player help is still finishing an answer here; try again shortly'
            continue
        # An older standalone bridge: verify the process before ending it; never clear a
        # refused owner's lock.
        try:
            kill(pid, expect=process_safety.python_expect(born_before=help_pid_written(group, one, pid)))
        except Unverified as error:
            refused[one] = str(error)
    if host_draining():
        refused['shared worker'] = 'Still shutting down; wait before starting Player Help again'
    for one in ids:
        if one not in refused:
            (help_dir(group) / ('%s.pid' % one)).unlink(missing_ok=True)
    result = {'stopped': [region for region in stopped if region not in refused],
              'forced': sorted(r for r in running if r not in refused)}
    if refused:
        result['not_ended'] = refused
    return result


def help_restart(group, start=detach, timeout=HELP_STOP_SECONDS, sleep=time.sleep, clock=time.monotonic, kill=None):
    """Stop the shared service, then start it again once it has exited. A stop still
    finishing an answer is reported and leaves it stopped, so help-start can follow."""
    stopped = help_stop(group, timeout, sleep, clock, kill)
    if stopped.get('not_ended'):
        return dict(stopped, restarted=False)
    return dict(stopped, restarted=True, **help_start(group, start))


def help_pid_written(group, region_id, pid):
    """When the newest pid file naming pid for this region's bridge was written, or None."""
    times = []
    for path in (help_spool(group, region_id) / 'worker.lock' / 'pid', help_dir(group) / ('%s.pid' % region_id)):
        try:
            if int(path.read_text(encoding='utf-8').strip()) == pid:
                times.append(path.stat().st_mtime)
        except (OSError, ValueError):
            pass
    return max(times) if times else None


# -- chat translator ---------------------------------------------------------------
# One Edge translator service (tools/edge-translator) per group, kept running by the host
# service like the Player Help bridges. It runs from its own copy under <root>/chat-translator
# (app/, with node_modules from npm ci), so region updates never pull files from under it,
# and keeps Edge's language packs in <root>/chat-translator/edge-profile.

def translator_dir(group):
    return Path(group['root']) / 'chat-translator'


def translator_stop_file(group):
    """While this exists the host service leaves the translator stopped (translator-stop)."""
    return translator_dir(group) / 'stopped'


def translator_config_line(group):
    """The CHAT_TRANSLATE_URL line every region's config gets, or None without chat_translator."""
    settings = group.get('chat_translator')
    if not settings:
        return None
    return 'CHAT_TRANSLATE_URL http://127.0.0.1:%d' % settings['port']


def translator_pid(group, now=time.time):
    return recorded_pid(translator_dir(group) / 'service.pid')


def translator_health(group, timeout=2):
    """The service's /health answer, or None when it does not answer."""
    settings = group.get('chat_translator')
    if not settings:
        return None
    try:
        with urllib.request.urlopen('http://127.0.0.1:%d/health' % settings['port'], timeout=timeout) as reply:
            answer = json.loads(reply.read(65536).decode('utf-8'))
        return answer if type(answer) is dict and answer.get('ok') is True else None
    except (OSError, ValueError):
        return None


def translator_source(group):
    """Where the service's files come from: the group repository's checkout."""
    return Path(group['repository']) / TRANSLATOR_SOURCE


def install_translator(group, run=None):
    """Copy the service's files into <root>/chat-translator/app and npm ci there when the
    lock file changed or node_modules is missing. Returns the app folder."""
    settings = group['chat_translator']
    source, app = translator_source(group), translator_dir(group) / 'app'
    app.mkdir(parents=True, exist_ok=True)
    changed = False
    for name in TRANSLATOR_FILES:
        item = source / name
        if not item.is_file():
            raise OSError('%s is missing (update the group repository)' % item)
        target = app / name
        if not target.is_file() or not filecmp.cmp(item, target, shallow=False):
            shutil.copyfile(item, target)
            changed = changed or name in ('package.json', 'package-lock.json')
    if changed or not (app / 'node_modules' / 'playwright-core' / 'package.json').is_file():
        run = run or (lambda argv, cwd: subprocess.run(argv, cwd=cwd, stdin=subprocess.DEVNULL, capture_output=True,
                                                       timeout=TRANSLATOR_INSTALL_SECONDS).returncode)
        if run([settings['npm'], 'ci', '--ignore-scripts', '--no-audit', '--no-fund'], app) != 0:
            raise OSError('npm ci failed in %s' % app)
    return app


def translator_argv(group, app):
    settings = group['chat_translator']
    argv = [settings['node'], str(app / 'edge_translator.js'), '--port', str(settings['port']),
            '--profile', settings.get('profile') or str(translator_dir(group) / 'edge-profile')]
    if settings.get('edge'):
        argv += ['--edge', settings['edge']]
    return argv


def ensure_translator(group, start=detach, install=None, now=time.time):
    """Start the translator when it is configured, not stopped on request and not running.
    Returns True when it was started."""
    if not group.get('chat_translator') or translator_stop_file(group).exists() or translator_pid(group, now):
        return False
    folder = translator_dir(group)
    folder.mkdir(parents=True, exist_ok=True)
    app = (install or install_translator)(group)
    pid = start(translator_argv(group, app), app, folder / 'service.log')
    (folder / 'service.pid').write_text('%d\n' % pid, encoding='utf-8')
    return True


def translator_status(group, now=time.time):
    settings = group.get('chat_translator')
    if not settings:
        return {'configured': False}
    pid = translator_pid(group, now)
    health = translator_health(group) if pid else None
    entry = {'configured': True, 'running': pid is not None, 'pid': pid, 'port': settings['port'],
             'stopped': translator_stop_file(group).exists(), 'answering': health is not None,
             'url': 'http://127.0.0.1:%d' % settings['port'], 'log': str(translator_dir(group) / 'service.log')}
    started = translator_dir(group) / 'service.pid'
    try:
        entry['started_seconds_ago'] = max(0, int(now() - started.stat().st_mtime)) if pid else None
    except OSError:
        entry['started_seconds_ago'] = None
    if health:
        entry['stats'] = {key: health[key] for key in ('translated', 'skipped', 'failed', 'busy', 'waiting') if type(health.get(key)) is int}
    return entry


def translator_settings(group):
    if not group.get('chat_translator'):
        raise Refused('chat_translator is not configured for this group')
    return group['chat_translator']


def translator_start(group, start=detach, install=None):
    translator_settings(group)
    translator_dir(group).mkdir(parents=True, exist_ok=True)
    translator_stop_file(group).unlink(missing_ok=True)
    return {'started': ensure_translator(group, start, install)}


def translator_stop(group, kill=None):
    """Stop the service and keep it stopped until translator-start. Worlds answer chat
    lines untranslated meanwhile (their calls fail and pause)."""
    translator_settings(group)
    folder = translator_dir(group)
    folder.mkdir(parents=True, exist_ok=True)
    translator_stop_file(group).write_text('stopped on request\n', encoding='utf-8')
    return stop_node_service(folder / 'service.pid', kill)


def stop_node_service(pid_file, kill=None):
    """End the Node service a pid file names, with everything it started. Only a Node process
    older than its pid file is ended; a refused one stays recorded."""
    pid = recorded_pid(pid_file)
    result = {'stopped': pid is not None}
    if pid:
        try:
            born = pid_file.stat().st_mtime
        except OSError:
            born = None
        try:
            (kill or Platform().kill_tree)(pid, expect=process_safety.node_expect(born_before=born))
        except Unverified as error:
            result['not_ended'] = str(error)
        else:
            pid_file.unlink(missing_ok=True)
    return result


# -- Civ13 inside Discord ----------------------------------------------------------
# One page service (tools/discord_activity) per group, kept running by the host service like
# the chat translator. It runs from the group repository, reads every file at its start and is
# started again when an update changes them. Its own config is private and stays with the host.

DISCORD_MODE_META = {
    'station': {
        'name': 'Extended Station',
        'description': 'Persistent station crew shifts with shared rooms and cargo.',
        'category': 'Station',
        'kind': 'live',
        'slots': [],
        'planners': False,
    },
    'outbreak': {
        'name': 'Outbreak',
        'description': 'Survive, scavenge, and hold out through an infected county.',
        'category': 'Survival',
        'kind': 'live',
        'slots': [],
        'planners': False,
    },
    'deep-crew': {
        'name': 'Deep Crew',
        'description': 'Round-based expedition dives with salvage and hazards.',
        'category': 'Rounds',
        'kind': 'live',
        'slots': [],
        'planners': False,
    },
    'sol-zero': {
        'name': 'Sol Zero',
        'description': 'A landing party settles Mars from orbit, builds a printed habitat, and survives to launch home or build a colony.',
        'category': 'Rounds',
        'kind': 'live',
        'slots': [],
        'planners': False,
    },
    'extraction': {
        'name': 'Extraction Survival',
        'description': 'Tactical extraction raids with persistent safehouses, Scav stealth routes, shared warzone Black Market, Water/Power reserves, and insurance returns.',
        'category': 'Rounds',
        'kind': 'live',
        'slots': [],
        'planners': False,
    },
    'titanfall': {
        'name': 'Titanfall Frontier',
        'description': 'High-speed Pilot mobility, four-deck Dagger shuttle safehouses, NPC faction skirmishes, orbital Titanfalls, shared warzone Black Market, and dropship evacuation.',
        'category': 'Rounds',
        'kind': 'live',
        'slots': [],
        'planners': False,
    },
    'tdm': {
        'name': 'TDM Barracks',
        'description': 'Team deathmatch staging barracks and rotating battle maps.',
        'category': 'Matches',
        'kind': 'live',
        'slots': [],
        'planners': False,
    },
    'pocket-stronghold': {
        'name': 'Pocket Stronghold 13',
        'description': 'Round-based fortress siege game. Join via BYOND.',
        'category': 'Stronghold',
        'kind': 'external',
    },
    'fortress': {
        'name': 'Fortress Mode',
        'description': 'Persistent player-built dwarf fortresses with a shared lobby and saved strongholds.',
        'category': 'Stronghold',
        'kind': 'live',
        'slots': [],
        'planners': False,
        'tgui_dir': 'tgui/public',
        'tgui_regex': r'^(tgui(?:-common|-panel|-say)?\.bundle|tgui-polyfill\.min)\.(js|css)$',
        'icon_dirs': ['icons', 'dwarfs/icons'],
        'sound_dirs': ['sound', 'dwarfs/sounds'],
        'lobby_land': 'lobby',
    },
}


def _discord_play_agent_default(group, regions):
    """True when this group runs discord_activity, runs HOTEL, or is a live companion served by a group with discord_activity."""
    if group.get('discord_activity') is not None or any(r['kind'] == 'HOTEL' for r in regions):
        return True
    served_by = group.get('served_by')
    if type(served_by) is not str:
        return False
    external_kinds = set()
    for beside, spec in BESIDE.items():
        meta = DISCORD_MODE_META.get(beside)
        if meta and meta.get('kind') != 'live':
            external_kinds.add(spec['kind'])
            external_kinds.update(more['kind'] for more in spec.get('more', ()))
    if any(r['kind'] in external_kinds for r in regions):
        return False
    try:
        parent = json.loads(Path(served_by).read_text(encoding='utf-8-sig'))
    except (OSError, ValueError):
        return False
    return isinstance(parent, dict) and isinstance(parent.get('discord_activity'), dict)


def discord_app_dir(group):
    return Path(group['root']) / 'discord-app'


def hotel_target(group):
    """(region id, group root) for the running Hotel Delphine world, or None when it is absent or off."""
    other = group if any(r['kind'] == 'HOTEL' for r in group['regions']) else beside_group(group, 'hotel')
    if not other or dormant(other):
        return None
    region = next((r for r in other['regions'] if r['kind'] == 'HOTEL'), None)
    return (region['id'], other['root']) if region else None


def discord_app_modes(group):
    """Mode metadata map for active non-Hotel companion groups, ready for modes.json."""
    modes = {}
    for beside, meta in DISCORD_MODE_META.items():
        if beside == 'hotel' or beside not in BESIDE:
            continue
        other = beside_group(group, beside)
        if not other or dormant(other):
            continue
        spec = BESIDE[beside]
        front = next((r for r in other['regions'] if r['kind'] == spec['kind']), other['regions'][0] if other.get('regions') else None)
        entry = {
            'name': meta['name'],
            'description': meta['description'],
            'category': meta['category'],
            'kind': meta['kind'],
            'group_root': other['root'],
        }
        pub_host = other.get('public_host') or group.get('public_host')
        gate_region = next((r for r in group.get('regions', ()) if r.get('id') == group.get('gate') and r.get('kind') == 'GATEWAY'), None) if group.get('relay_port') else None
        if pub_host and gate_region and type(gate_region.get('port')) is int:
            entry['join_url'] = 'byond://%s:%d?mode=%s' % (pub_host, gate_region['port'], beside)
        elif pub_host and front and type(front.get('port')) is int:
            entry['join_url'] = 'byond://%s:%d' % (pub_host, front['port'])
        if meta['kind'] == 'live':
            entry['slots'] = list(meta.get('slots', ()))
            entry['planners'] = bool(meta.get('planners', False))
            for opt_key in ('tgui_dir', 'tgui_regex'):
                if meta.get(opt_key):
                    entry[opt_key] = meta[opt_key]
            for list_key in ('icon_dirs', 'sound_dirs'):
                if meta.get(list_key):
                    entry[list_key] = list(meta[list_key])
            if meta.get('lobby_land'):
                entry['lobby_land'] = front['id'] if front else meta['lobby_land']
            if other.get('repository'):
                entry['repo_root'] = other['repository']
        modes[beside] = entry
    return modes


def discord_app_join_url(group):
    """Public byond:// join address for the primary group served by the Discord Activity."""
    pub_host = group.get('public_host')
    regions = group.get('regions') or ()
    if not pub_host or not regions:
        return None
    start_id = group.get('start_region')
    front = next((r for r in regions if start_id and r.get('id') == start_id and not r.get('keep_down')), None)
    if not front:
        front = next((r for r in regions if r.get('kind') == 'SURFACE' and not r.get('keep_down')), None)
    if not front:
        front = next((r for r in regions if not r.get('keep_down')), regions[0])
    if front and type(front.get('port')) is int:
        return 'byond://%s:%d' % (pub_host, front['port'])
    return None


def sync_companion_play_agents(group):
    """Provision discordplay-token.txt and config/agent-control.txt on initialized regions of live companion groups."""
    for beside, meta in DISCORD_MODE_META.items():
        if beside == 'hotel' or beside not in BESIDE or meta.get('kind') != 'live':
            continue
        other = beside_group(group, beside)
        if not other or dormant(other) or not other.get('discord_play_agent'):
            continue
        for region in other['regions']:
            rdir = region_dir(other, region['id'])
            if (rdir / '.git').exists() or (rdir / 'config').is_dir():
                write_operator_agent(other, rdir)


def discord_app_version(group):
    """A digest of the service's files, core files, hotel target, and companion modes, so a change starts it again."""
    repo = Path(group['repository'])
    source = repo / DISCORD_APP_SOURCE
    core_source = repo / 'core' / DISCORD_APP_SOURCE
    target = hotel_target(group)
    join_url = discord_app_join_url(group) or ''
    modes_json = json.dumps(discord_app_modes(group), sort_keys=True)
    digest = hashlib.sha256(('%s\0%s\0%s\0%s' % (target[0] if target else '', target[1] if target else '', join_url, modes_json)).encode('utf-8'))
    cfg_path = Path((group.get('discord_activity') or {}).get('config') or '')
    if cfg_path.is_file():
        try:
            digest.update(b'config\0' + cfg_path.read_bytes() + b'\0')
        except OSError:
            pass
    for label, root in (('wrapper', source), ('core', core_source)):
        if not root.is_dir():
            continue
        for path in sorted(p for p in root.rglob('*') if p.is_file()):
            digest.update(label.encode('utf-8') + b'\0' + path.relative_to(root).as_posix().encode('utf-8') + b'\0' + path.read_bytes() + b'\0')
    return digest.hexdigest()


def ensure_discord_app(group, start=detach, kill=None):
    """Start the page service when it is configured, not stopped on request and not running, or
    running from older files. Returns True when it was started."""
    settings, folder = group.get('discord_activity'), discord_app_dir(group)
    if not settings or (folder / 'stopped').exists():
        return False
    source = Path(group['repository']) / DISCORD_APP_SOURCE
    for item in (source / 'server.mjs', Path(settings['config'])):
        if not item.is_file():
            raise OSError('%s is missing' % item)
    sync_companion_play_agents(group)
    version, pid_file, noted = discord_app_version(group), folder / 'service.pid', folder / 'version'
    if recorded_pid(pid_file):
        if noted.is_file() and noted.read_text(encoding='utf-8').strip() == version:
            return False
        refused = stop_node_service(pid_file, kill).get('not_ended')
        if refused:
            raise OSError('the older service was not ended: %s' % refused)
    folder.mkdir(parents=True, exist_ok=True)
    join_url = discord_app_join_url(group)
    join_args = ['--game-join-url', join_url] if join_url else []
    target = hotel_target(group)
    hotel = ['--hotel', target[0], '--hotel-root', target[1]] if target else []
    modes = discord_app_modes(group)
    modes_file = folder / 'modes.json'
    if modes:
        modes_file.write_text(json.dumps({'modes': modes}, indent=2, sort_keys=True) + '\n', encoding='utf-8')
        modes_args = ['--modes-file', str(modes_file)]
    else:
        modes_file.unlink(missing_ok=True)
        modes_args = []
    translator = group.get('chat_translator')
    translator_args = (['--translator-url', 'http://127.0.0.1:%d' % translator['port']]
                       if translator and group.get('game', 'civ13') == 'civ13' and isinstance(translator.get('port'), int)
                       else [])
    pid = start([settings['node'], str(source / 'server.mjs'), '--config', settings['config'], *join_args, *hotel, *modes_args, *translator_args], folder, folder / 'service.log')
    pid_file.write_text('%d\n' % pid, encoding='utf-8')
    noted.write_text(version + '\n', encoding='utf-8')
    return True


def discord_app_status(group):
    if not group.get('discord_activity'):
        return {'configured': False}
    folder = discord_app_dir(group)
    pid = recorded_pid(folder / 'service.pid')
    return {'configured': True, 'running': pid is not None, 'pid': pid, 'stopped': (folder / 'stopped').exists(),
            'log': str(folder / 'service.log')}


def discord_app_start(group, start=detach):
    if not group.get('discord_activity'):
        raise Refused('discord_activity is not configured for this group')
    (discord_app_dir(group) / 'stopped').unlink(missing_ok=True)
    return {'started': ensure_discord_app(group, start)}


def discord_app_stop(group, kill=None):
    """Stop the page service and keep it stopped until discord-app-start."""
    if not group.get('discord_activity'):
        raise Refused('discord_activity is not configured for this group')
    folder = discord_app_dir(group)
    folder.mkdir(parents=True, exist_ok=True)
    (folder / 'stopped').write_text('stopped on request\n', encoding='utf-8')
    return stop_node_service(folder / 'service.pid', kill)


# -- outside save validator ---------------------------------------------------------
# A region's start skips the per-entry walk of its save when map_saves/validated.json
# vouches for the files on the running build. A handover or an ordinary save leaves
# only a structural record (or none), so the next start after a crash, a power loss or
# a restart without new code walked every entry in the world (Gaia: about 2.5 min).
# Between saves the supervisor copies the save and the region's build into a private
# folder and boots it there with -params validate_save=1 (code/modules/persistence/
# save_validator.dm): that world runs the full check, writes the record and ends. The
# record comes back only while the region's own files still match its checksums.
VALIDATOR_DIR = '.validator'
VALIDATOR_BUILD_FILES = ('civ13.dmb', 'region.dmb', 'region.b.dmb')  # persistence_build_identity() hashes these
VALIDATOR_HELPERS = ('savestream.dll', 'savestream_helper.exe', 'libsavestream.so', 'savestream_helper')
VALIDATOR_SKIPPED_SAVES = ('validated.json', 'restart_intent.json')
VALIDATOR_TIMEOUT_SECONDS = 3600
VALIDATOR_MIN_FREE_MB = 2560


def file_md5(path):
    digest = hashlib.md5()
    with open(path, 'rb') as handle:
        for block in iter(lambda: handle.read(1 << 20), b''):
            digest.update(block)
    return digest.hexdigest()


def save_generation(saves):
    """The generation of a completed save in saves, or None while there is none or a
    restart intent is pending (the world is saving, handing over or restoring)."""
    marker = saves / 'save_complete.txt'
    if (saves / 'restart_intent.json').exists() or not marker.exists():
        return None
    try:
        return marker.read_text(encoding='utf-8').strip() or None
    except OSError:
        return None


def full_record_for(saves, generation):
    record = read_record(saves / 'validated.json')
    return bool(record) and record.get('kind') == 'full' and record.get('generation') == generation


def save_snapshot(saves):
    """(name, size, mtime) of every save file the validator copies."""
    rows = []
    for path in sorted(saves.iterdir()):
        if path.is_file() and path.name not in VALIDATOR_SKIPPED_SAVES:
            stat = path.stat()
            rows.append((path.name, stat.st_size, stat.st_mtime_ns))
    return rows


def record_matches_saves(record, saves, generation):
    """Whether a validator record vouches for exactly the files now in saves."""
    files = record.get('files') if isinstance(record, dict) else None
    if record.get('kind') != 'full' or record.get('generation') != generation or not isinstance(files, dict) or not files:
        return False
    try:
        return all(file_md5(saves / name) == digest for name, digest in files.items())
    except OSError:
        return False


def validator_state_path(group):
    return Path(group['root']) / VALIDATOR_DIR / 'state.json'


def validator_argv(group, dmb):
    argv = [group['daemon'], dmb, '0', '-trusted', '-invisible', '-params', 'validate_save=1', '-log', 'validator.log']
    if os.name == 'nt':
        argv.insert(4, '-close')  # dd.exe would stay open after the world ends
    elif shutil.which('nice'):
        argv = ['nice', '-n', '10'] + argv  # the live worlds keep priority
    return argv


def prepare_validator(group, region_id, folder):
    """Copy region_id's completed save and build into folder. Returns the generation,
    or None when there is nothing to check or the save changed while it was copied."""
    path = region_dir(group, region_id)
    saves = path / 'map_saves'
    generation = save_generation(saves)
    if not generation or full_record_for(saves, generation):
        return None
    config = region_config(group, next(r for r in group['regions'] if r['id'] == region_id))
    live = read_record(Path(config['state_dir']) / 'build.json').get('file')  # RegionHost.live_dmb_name()
    live = live if live in DMB_SLOTS else DMB_SLOTS[0]
    if not (path / live).exists():
        return None
    if folder.exists():
        shutil.rmtree(folder)
    (folder / 'map_saves').mkdir(parents=True)
    before = save_snapshot(saves)
    for name, _size, _mtime in before:
        shutil.copy2(saves / name, folder / 'map_saves' / name)
    if save_snapshot(saves) != before or save_generation(saves) != generation:
        shutil.rmtree(folder)
        return None  # a save ran meanwhile; the next pass copies the new one
    for name in VALIDATOR_BUILD_FILES + VALIDATOR_HELPERS:
        if (path / name).exists():
            shutil.copy2(path / name, folder / name)
    rsc = live[:-4] + '.rsc'
    if (path / rsc).exists():
        shutil.copy2(path / rsc, folder / rsc)
    # The world reads its settings at boot; it never answers Topics, so no token is copied.
    if (path / 'config').is_dir():
        shutil.copytree(path / 'config', folder / 'config', ignore=shutil.ignore_patterns('*token*'))
    write_record(folder / 'validator.json', region=region_id, generation=generation, dmb=live)
    return generation


def finish_validator(group, state):
    """Read a finished validator's result; copy its record into the region if the region's
    files still match it. Returns the outcome."""
    folder = Path(state['dir'])
    saves = region_dir(group, state['region']) / 'map_saves'
    result = read_record(folder / 'validation_result.json')
    record = read_record(folder / 'map_saves' / 'validated.json')
    generation = state['generation']
    if not result.get('ok') or not result.get('full') or not record:
        outcome = 'failed: %s' % (result.get('error') or 'no result')[:300]
    elif save_generation(saves) != generation or not record_matches_saves(record, saves, generation):
        outcome = 'superseded'  # a newer save; the next pass checks that one
    elif full_record_for(saves, generation):
        outcome = 'already validated'
    else:
        temporary = saves / 'validated.json.validator'
        temporary.write_text(json.dumps(record), encoding='utf-8')
        gaia_host.replace_file(temporary, saves / 'validated.json')
        outcome = 'validated'
    shutil.rmtree(folder, ignore_errors=True)
    return outcome


def ensure_save_validation(group, start=None, free_mb=None, now=time.time, alive=None, terminate=None):
    """One step of the outside save validator. Returns what it did, or {} when idle."""
    if group.get('save_validator') is False:
        return {}
    alive = alive or process_alive
    state_path = validator_state_path(group)
    state = read_record(state_path)
    done = state.get('done') if isinstance(state.get('done'), dict) else {}
    if state.get('pid'):
        if alive(state['pid']):
            if now() - state.get('started', 0) < VALIDATOR_TIMEOUT_SECONDS:
                return {}
            (terminate or Platform().terminate)(state['pid'])
            outcome = 'failed: timed out'
            shutil.rmtree(state['dir'], ignore_errors=True)
        else:
            outcome = finish_validator(group, state)
        if outcome != 'superseded':
            done[state['region']] = {'generation': state['generation'], 'outcome': outcome, 'at': int(now())}
        write_record(state_path, done=done)
        return {'save_validation': {state['region']: outcome}}
    state_path.parent.mkdir(parents=True, exist_ok=True)
    if group_busy(group):
        return {}
    for region in local_regions(group):
        saves = region_dir(group, region['id']) / 'map_saves'
        generation = save_generation(saves)
        if not generation or full_record_for(saves, generation):
            continue
        if (done.get(region['id']) or {}).get('generation') == generation:
            continue  # checked once already; a failure waits for the next save
        free = free_mb() if free_mb else Platform().free_memory_mb()
        if free is not None and free < int(group.get('save_validator_min_free_mb', VALIDATOR_MIN_FREE_MB)):
            return {}
        folder = Path(group['root']) / VALIDATOR_DIR / region['id']
        try:
            generation = prepare_validator(group, region['id'], folder)
        except (OSError, StopIteration) as error:
            shutil.rmtree(folder, ignore_errors=True)
            return {'save_validation_error': {region['id']: str(error)[:300]}}
        if not generation:
            continue
        dmb = read_record(folder / 'validator.json')['dmb']
        if start is None:
            pid = detach(validator_argv(group, dmb), folder, folder / 'validator.out',
                         env=gaia_host.byond_env(group, work_dir=folder))
        else:
            pid = start(validator_argv(group, dmb), folder, folder / 'validator.out')
        write_record(state_path, done=done, pid=pid, region=region['id'], generation=generation, dir=str(folder), started=int(now()))
        return {'save_validation': {region['id']: 'started'}}
    return {}


def next_expedition_slot(group):
    """The next slot to add: far<N>, one past the highest far number in the group."""
    numbers = [int(r['id'][3:]) for r in group['regions'] if re.match(r'^far[0-9]{1,4}$', r['id'])]
    number = max(numbers, default=0) + 1
    return 'far%d' % number, 'Far Land %d' % number


def add_expedition_slot(group, platform=None):
    """Add one expedition slot to the group file, with ports nobody uses, and set it up
    stopped (setup --region). The coordinator is restarted with it on the next host pass
    (ensure_coordinator compares its slot list). Returns what was done."""
    platform = platform or Platform()
    path = Path(group['_path'])
    raw = json.loads(path.read_text(encoding='utf-8-sig'))
    region_id, name = next_expedition_slot(raw)
    raw['regions'].append({'id': region_id, 'name': name, 'kind': 'EXPEDITION', 'map': EXPEDITION_SLOT_MAP})
    fill_ports(raw, platform.listening)
    check_group(json.loads(json.dumps(raw)), path)
    shutil.copy2(path, unused_backup_path(path))
    write_json_atomic(path, raw)
    group = load_group(str(path))
    done = setup(group, platform, region_id)
    added = next(r for r in raw['regions'] if r['id'] == region_id)
    return {'region': region_id, 'port': added['port'], 'transfer_port': added.get('transfer_port'), 'setup': done}


def grow_expeditions(group, platform=None):
    """The coordinator asked for one more slot (<expeditions>/grow/request.json): every
    slot held a land and none was idle enough to lay up. Adds it and drops the wish.
    Never touches a running world. Returns what was done, or None with no wish."""
    wish = expedition_slots.slots_dir(group) / 'grow' / 'request.json'
    if not wish.exists():
        return None
    lock = wish.with_name('growing.lock')
    try:
        lock.touch(exist_ok=False)
    except FileExistsError:
        return {'busy': True}
    try:
        result = add_expedition_slot(group, platform)
        wish.unlink(missing_ok=True)
        return result
    finally:
        lock.unlink(missing_ok=True)


def serve_expeditions(group, start=detach, platform=None):
    """Open the lands ships' courses asked for in the group's EXPEDITION slots
    and start each once built (expedition_slots.serve). Asked for one more slot,
    the host adds it in a worker (expedition-grow)."""
    if not any(r['kind'] == 'EXPEDITION' for r in group['regions']):
        return {}
    folder = expedition_slots.slots_dir(group)
    grow = folder / 'grow'
    lock = grow / 'growing.lock'
    if (grow / 'request.json').exists() and not group_busy(group):
        if lock.exists() and time.time() - lock.stat().st_mtime > 3600:
            lock.unlink(missing_ok=True)  # a worker that died long ago
        if not lock.exists():
            start([sys.executable, '-I', '-B', str(Path(__file__).resolve()), '--config', group['_path'], 'expedition-grow'],
                  folder, folder / 'grow.log')

    def launch(region_id):
        folder.mkdir(parents=True, exist_ok=True)
        start([sys.executable, '-I', '-B', str(Path(__file__).resolve()), '--config', group['_path'], 'expedition-open',
               '--region', region_id], folder, folder / ('open-%s.log' % region_id))

    return expedition_slots.serve(group, hosts(group, platform=platform), launch)


def serve_fortresses(group, platform=None):
    """One pass over a PS13 group's fortress slots (ps13_slots.serve)."""
    if group.get('game', 'civ13') != 'ps13' or not any(ps13_slots.is_slot(r) for r in group['regions']):
        return {}
    return ps13_slots.serve(group, hosts(group, platform=platform))


def serve_waiting_fortresses(group, platform=None):
    """serve_fortresses between two supervise passes, so a player who wakes a fortress does not
    wait for the next one. Returns (what it did, whether to look again soon)."""
    if (group.get('game', 'civ13') != 'ps13' or not any(ps13_slots.is_slot(r) for r in group['regions'])
            or dormant(group) or not host_has_role(group, 'fortresses')):
        return {}, True
    waits = ps13_slots.due(group, hosts(group, platform=platform))
    if not waits:
        return {}, True
    done = serve_fortresses(group, platform=platform)
    # A full server or a slot that can't start is left to the supervise passes.
    return done, not ps13_slots.failed(done) and (bool(done) or waits == 'loading')


PLAYER_ACTIVITY_MINUTES = 15


def player_activity_db(group):
    """The host's player activity database, beside coordinator.sqlite."""
    return Path(group['root']) / 'player-activity.sqlite'


def ingest_player_activity(group, now=None):
    """Reads new player activity lines from every region when the last read is
    PLAYER_ACTIVITY_MINUTES old. Returns the lines read, or None when not due."""
    now = time.time() if now is None else now
    stamp = Path(group['root']) / 'player-activity.stamp'
    if stamp.exists() and now - stamp.stat().st_mtime < PLAYER_ACTIVITY_MINUTES * 60:
        return None
    dirs = {r['id']: region_dir(group, r['id']) for r in local_regions(group)}
    if not any((folder / 'data' / 'player_activity').is_dir() for folder in dirs.values()):
        return None
    aggregate = player_activity_module()
    db = aggregate.connect(player_activity_db(group))
    try:
        read = aggregate.ingest(db, dirs)
        # Totals only, for the Discord bot's activity command (no account keys).
        aggregate.write_weekly(aggregate.report(db, now=now), Path(group['root']) / aggregate.WEEKLY_FILE)
    finally:
        db.close()
    stamp.write_text(str(int(now)), encoding='utf-8')
    return read


_activity_reads = {}  # group root -> the thread reading its player activity


def start_player_activity(group, read=ingest_player_activity):
    """Runs ingest_player_activity in a thread of its own, one per group. On a busy disk a read
    has taken 11 minutes, and the host service watches every world from the thread that asks."""
    root = str(group['root'])
    running = _activity_reads.get(root)
    if running and running.is_alive():
        return running

    def work():
        said = {'time': int(time.time())}
        try:
            count = read(group)
            if count is None:
                return
            said['player_activity'] = count
        except Exception as error:  # a side job: said, and tried again on the next pass
            said['player_activity_error'] = str(error)[:300]
        said['seconds'] = round(time.time() - said['time'])
        print(json.dumps(said), flush=True)

    _activity_reads[root] = threading.Thread(target=work, name='player-activity', daemon=True)
    _activity_reads[root].start()
    return _activity_reads[root]


def player_activity_module():
    if str(TRANSFER_TOOLS.parents[1]) not in sys.path:
        sys.path.insert(0, str(TRANSFER_TOOLS.parents[1]))
    from tools.player_activity import aggregate
    return aggregate


def player_activity_recording(group):
    """The regions whose config/config.txt switches the recorder on (PLAYER_ACTIVITY 1)."""
    on = []
    for r in local_regions(group):
        path = region_dir(group, r['id']) / 'config' / 'config.txt'
        try:
            line = active_settings(path.read_text(encoding='utf-8', errors='replace')).get('PLAYER_ACTIVITY', '')
        except OSError:
            continue
        if line.split(' ', 1)[1:] and line.split(' ', 1)[1].strip() == '1':
            on.append(r['id'])
    return on


def player_activity_report(group, now=None):
    """The launcher's Player activity window: read new lines from every region now, then
    the host report (totals by account key only; no IPs, chat or positions are recorded)."""
    now = time.time() if now is None else now
    aggregate = player_activity_module()
    owned = local_regions(group)
    dirs = {r['id']: region_dir(group, r['id']) for r in owned}
    db = aggregate.connect(player_activity_db(group))
    try:
        read = aggregate.ingest(db, dirs)
        data = aggregate.report(db, now=now)
        aggregate.write_weekly(data, Path(group['root']) / aggregate.WEEKLY_FILE)
    finally:
        db.close()
    (Path(group['root']) / 'player-activity.stamp').write_text(str(int(now)), encoding='utf-8')
    text = io.StringIO()
    aggregate.print_report(data, text)
    recording = player_activity_recording(group)
    return {'db': str(player_activity_db(group)), 'read': read, 'recording': recording,
            'off': [r['id'] for r in owned if r['id'] not in recording],
            'active': data['active'], 'text': text.getvalue()}


def supervise(group, start=detach):
    """Start the group's routing relay, transfer agents, coordinator or Player Help bridges if any is not running.

    The host service calls this every half minute. Agents run even while their world
    sleeps or is cold, so travellers to it are journaled and handed over on wake.
    Returns what was started (empty when everything was already running).
    A dormant group (switch-game left it) starts nothing.
    """
    if dormant(group):
        return {}
    if game_profile(group).get('sidecar'):
        return mtgpocket_service.supervise(group, start=start)
    started = {}
    owned = local_regions(group)
    # A passed game-mode vote, once its rounds are over (serve_game_switch): a side job too.
    if not is_multi_host(group) or host_has_role(group, 'maintenance'):
        try:
            switched = serve_game_switch(group, start)
            if switched:
                started['game_switch'] = switched
        except (OSError, ValueError, KeyError, RuntimeError) as error:
            started['game_switch_error'] = str(error)[:300]
    # Publish only under the ordinary private gateway host process. The legacy
    # direct publisher is refused in inbox mode, so a queued proposal cannot
    # restore policy over a newer publication from a second independent writer.
    if (group.get('gateway_verified_access_inbox') and not group_fresh_world.paused(group)
            and any(r['id'] == group.get('gate') for r in owned)):
        try:
            receipt = verified_admission.publish(group, inbox=True)
            if receipt.get('changed'):
                started['gateway_verified_access'] = receipt['revision']
        except (OSError, ValueError):
            started['gateway_verified_access_error'] = 'gateway proposal refused'
    # A relay that cannot start must not keep the agents and the coordinator down.
    if host_has_role(group, 'relay'):
        try:
            if refresh_relay(group):
                started['relay_refreshed'] = True
            if ensure_relay(group, start):
                started['relay'] = True
            elif sync_relay_ports(group):
                started['relay_ports'] = True
        except OSError as error:
            started['relay_error'] = str(error)[:300]
    if owned or (help_dir(group) / 'regions.json').is_file():
        helped, help_errors = ensure_help(group, start)
        if helped:
            started['player_help'] = helped
        if help_errors:
            started['player_help_errors'] = help_errors
    # The chat translator: a side job too, so one that cannot start keeps nothing else down.
    if owned:
        try:
            if ensure_translator(group, start):
                started['chat_translator'] = True
        except (OSError, subprocess.SubprocessError) as error:
            started['chat_translator_error'] = str(error)[:300]
    # Civ13 inside Discord: likewise.
    if host_has_role(group, 'discord_app'):
        try:
            if ensure_discord_app(group, start):
                started['discord_app'] = True
        except (OSError, subprocess.SubprocessError) as error:
            started['discord_app_error'] = str(error)[:300]
    # Lands that ships' courses asked for (expedition_slots.serve): a side job too.
    if host_has_role(group, 'expeditions'):
        try:
            opened = serve_expeditions(group, start)
            if opened:
                started['expeditions'] = opened
        except (OSError, RuntimeError, ValueError, KeyError) as error:
            started['expeditions_error'] = str(error)[:300]
    # Player activity (docs/player-activity.md) is read into the host database every
    # PLAYER_ACTIVITY_MINUTES, beside this pass so a slow disk holds nothing else up.
    start_player_activity(group)
    # AI characters that look after themselves (docs/agent-control.md): their program is started again when it stopped.
    agent_runs.start_keeping([region_dir(group, r['id']) / 'data' / 'agent-control' for r in owned])
    # Daily maintenance (daily_maintenance.py): today's run starts at its time; a side job too.
    if owned:
        try:
            day = daily_maintenance.ensure(_THIS, group, start)
            if day:
                started['maintenance'] = day
        except (Refused, RuntimeError, OSError, ValueError, KeyError) as error:
            started['maintenance_error'] = str(error)[:300]
    # Fortress Mode: lend PS13 fortress slots to the lobby's queued fortresses (ps13_slots.py).
    if host_has_role(group, 'fortresses'):
        try:
            lent = serve_fortresses(group)
            if lent:
                started['fortress_slots'] = lent
        except (OSError, RuntimeError, ValueError, KeyError) as error:
            started['fortress_slots_error'] = str(error)[:300]
    # The validator is a side job: its failure must not keep the helpers down.
    try:
        started.update(ensure_save_validation(group, start))
    except (OSError, RuntimeError, ValueError, KeyError) as error:
        started['save_validation_error'] = str(error)[:300]
    if not group['transfers']:
        return started
    # A group fresh world stops the helpers and moves their stores; they stay down
    # until it has finished (or been recovered by hand).
    if group_fresh_world.paused(group):
        started['paused'] = 'group fresh world'
        return started
    # Helpers that run old code are restarted, but never in the middle of an action.
    refresh = not group_busy(group)
    for region in group['regions']:
        # A region added to the group file but not set up yet has no worktree or token
        # to run an agent from: starting one crashed and left a state folder behind that
        # made its setup refuse (far2-far4, 2026-11-22). Its setup starts it later.
        if is_remote_region(group, region):
            continue
        if not (region_dir(group, region['id']) / '.git').exists():
            continue
        # One region that cannot start its agent must not keep the others down.
        try:
            config = region_config(group, region)
            if agent_stop_file(config).exists():
                continue  # stopped on request (transfer-agent-stop) until transfer-agent-start
            if RegionPlatform(config).start_agent(refresh):
                started.setdefault('agents', []).append(region['id'])
        except (OSError, RuntimeError) as error:
            started.setdefault('errors', {})[region['id']] = str(error)[:300]
    if host_has_role(group, 'coordinator'):
        try:
            if ensure_coordinator(group, start, refresh):
                started['coordinator'] = True
        except (OSError, RuntimeError) as error:
            started['coordinator_error'] = str(error)[:300]
    return started


CALENDAR_PHASES = ('Early Morning', 'Morning', 'Midday', 'Afternoon', 'Evening', 'Night')
CALENDAR_SEASONS = ('SPRING', 'SUMMER', 'FALL', 'WINTER', 'Wet Season', 'Dry Season')


def calendar_view(calendar):
    """A region's world calendar answer (world_calendar.dm), checked, or None."""
    if not isinstance(calendar, dict):
        return None
    clock, phase, season, zone = (calendar.get(key) for key in ('clock', 'phase', 'season', 'zone'))
    if not (isinstance(clock, str) and re.fullmatch(r'\d\d:\d\d [AP]M', clock) and phase in CALENDAR_PHASES
            and season in CALENDAR_SEASONS and type(zone) is int and -12 <= zone <= 14):
        return None
    view = {'clock': clock, 'phase': phase, 'season': season, 'zone': zone}
    left = calendar.get('season_left')
    if type(left) is int and 0 <= left <= 1440:
        view['season_left'] = left
    return view


def region_status(group, region, host, view=region_view, platform=None, observation=None):
    """One region's entry of the group status."""
    entry = host.status() if observation is None else host.status(lambda: observation[0])
    entry.update(kind=region['kind'], name=region['name'], built=(region_dir(group, region['id']) / 'region.dmb').exists())
    if observation is not None and region.get('keep_down'):
        entry['keep_down'] = True
    if region['kind'] == 'EXPEDITION':
        # What the slot holds, for the launcher's Host tab: a land across the sea, a mine, or nothing.
        try:
            slot = expedition_slots.status({'root': group['root'], 'regions': [region]})[region['id']]
            entry['slot'] = {k: slot[k] for k in ('state', 'content', 'key', 'mine', 'flavor', 'origin', 'top_depth', 'floors',
                                                  'generation')
                             if slot.get(k) is not None}
        except (KeyError, OSError, ValueError):
            entry['slot'] = {'state': 'DAMAGED'}
    # A frozen world cannot answer; asking it would only queue a connection.
    if entry.get('listening') and entry.get('state') == 'awake' and (observation is None or observation[1] is not None):
        seen = view(region['port']) if observation is None else observation[1]
        # A world that answers for another group or id is not this region.
        if not seen or seen.get('group') != group['group'] or seen.get('region') != region['id']:
            entry['region_view'] = {'error': 'no matching shard_region answer'}
        else:
            entry['region_view'] = {'players': seen.get('players'), 'map': seen.get('map'), 'peers': seen.get('peers') or {}}
            # A TDM pair: what the battle is doing (pregame, playing, finished, rotating, ...).
            if type(seen.get('battle_phase')) is str:
                entry['region_view']['battle_phase'] = seen['battle_phase'][:16]
            # The land's transfer agent is on hold: nobody can arrive until it is cleared.
            if seen.get('transfers_held'):
                entry['region_view']['transfers_held'] = True
            # Characters kept here while their players are at an event region.
            if type(seen.get('event_away')) is int and seen['event_away'] >= 0:
                entry['region_view']['event_away'] = seen['event_away']
            # The world calendar: local clock, phase, season and time zone.
            calendar = calendar_view(seen.get('calendar'))
            if calendar:
                entry['region_view']['calendar'] = calendar
            age = seen.get('ordinal_age')
            if type(age) is int and 0 <= age < len(EPOCH_NAMES):
                entry['region_view']['epoch'] = {'ordinal': age, 'name': EPOCH_NAMES[age]}
    if group['transfers']:
        entry['transfer_agent'] = (platform or RegionPlatform(region_config(group, region))).listening(region['transfer_port'])
    return entry


def group_status(group, only=None, view=region_view, platform=None, observations=None):
    """Every region's status.

    The regions are asked side by side: each world gets up to 15 seconds to answer its
    status and 10 for its region view, so two worlds that did not answer (saving, loading,
    hung) made the whole status take longer than the launcher waits for it, and the board
    showed "did not answer" for every region. One region whose status cannot be read is
    reported with its error and the rest are still shown."""
    if game_profile(group).get('sidecar'):
        try:
            return mtgpocket_service.group_status(group, only)
        except KeyError as error:
            raise Refused(str(error).strip("'"))
    def one(pair):
        region, host = pair
        try:
            observation = None if observations is None else observations.get(region['port'], (None, None))
            return region_status(group, region, host, view, platform, observation)
        except (OSError, RuntimeError, ValueError) as error:
            try:
                held = host.lock.exists()
            except OSError:
                held = False  # an inaccessible lock is unknown, not proof of idle
            return {'port': region['port'], 'state': 'unknown', 'busy': held, 'kind': region['kind'], 'name': region['name'],
                    'error': 'its status could not be read: %s' % str(error)[:300]}
    selected = [r for r in group['regions'] if only in (None, r['id'])]
    if not selected:
        raise Refused('no region %s in the group' % only)
    listening_ports = Platform().listening_ports() if platform is None and len(selected) > 1 else None
    def make_host(region):
        cfg = region_config(group, region)
        if listening_ports is not None:
            cfg['_listening_ports'] = listening_ports
        return RegionHost(cfg, platform)
    pairs = [(r, make_host(r)) for r in selected if not is_remote_region(group, r)]
    if platform is None and len(pairs) > 1:
        with concurrent.futures.ThreadPoolExecutor(max_workers=min(16, len(pairs))) as pool:
            entries = list(pool.map(one, pairs))
    else:
        entries = [one(pair) for pair in pairs]
    local_report = {region['id']: entry for (region, _host), entry in zip(pairs, entries)}
    report = {}
    for region in selected:
        if region['id'] in local_report:
            report[region['id']] = local_report[region['id']]
        else:
            report[region['id']] = {'port': region['port'], 'state': 'remote',
                                    'host': region_owner(group, region), 'kind': region['kind'], 'name': region['name']}
    result = {'group': group['group'], 'regions': report, 'mainland': group['mainland'], 'start_region': group['start_region']}
    try:
        result['maintenance'] = daily_maintenance.status(_THIS, group)
    except (OSError, ValueError, KeyError) as error:
        result['maintenance'] = {'error': str(error)[:300]}
    if group['transfers']:
        result['coordinator'] = coordinator_pid(group) is not None
        # Land stages and readiness (docs/land-stages.md), read-only from the
        # coordinator's database, for the launcher's region board.
        for region_id, land in group_lands(group).items():
            if region_id in report:
                report[region_id]['land'] = land
    return result


def group_account(group, ckey):
    """One account's lifetime points and character slots (docs/character-slots.md),
    read from the coordinator's shared player records. Read-only: staff grant,
    remove and lock in game (Admin > Player Accolades)."""
    if str(TRANSFER_TOOLS.parents[1]) not in sys.path:
        sys.path.insert(0, str(TRANSFER_TOOLS.parents[1]))
    from tools.transfer_storage import records
    ckey = records.canonical_ckey(ckey or '')
    if not ckey:
        raise Refused('give a player key with --ckey')
    path = Path(group['root']) / 'coordinator.sqlite'
    if not path.exists():
        return {'db': str(path), 'ckey': ckey, 'text': 'No coordinator database yet: accounts are kept once the group runs.'}
    db = sqlite3.connect('file:%s?mode=ro' % path.as_posix(), uri=True)
    try:
        if not db.execute("SELECT name FROM sqlite_master WHERE name = 'player_record'").fetchone():
            return {'db': str(path), 'ckey': ckey, 'text': 'The coordinator has no player records yet.'}
        account = records.account_summary(db, ckey)
    finally:
        db.close()
    return dict(account, db=str(path), ckey=ckey, text='%s\n%s' % (ckey, account['text']))


def group_records(group, ckey=None, search=None, export=None, now=None):
    """The launcher's Player records window (records.py): read-only look at the shared
    player records (notes, warnings, bans, watchlist, memos) in the coordinator
    database, each region's copy of its old files, and an export to one JSON file."""
    now = time.time() if now is None else now
    if str(TRANSFER_TOOLS.parents[1]) not in sys.path:
        sys.path.insert(0, str(TRANSFER_TOOLS.parents[1]))
    from tools.transfer_storage import records
    if ckey is not None:
        ckey = records.canonical_ckey(ckey)
        if not ckey:
            raise Refused('give a player key')
    if search is not None and not 1 <= len(search.strip()) <= 64:
        raise Refused('search for 1 to 64 characters')
    regions = records.region_status({region['id']: str(region_dir(group, region['id'])) for region in local_regions(group)})
    path = Path(group['root']) / 'coordinator.sqlite'
    if not path.exists():
        text = 'No coordinator database yet: records stay in each region until the group runs.'
        return {'db': str(path), 'regions': regions, 'text': text}
    db = sqlite3.connect('file:%s?mode=ro' % path.as_posix(), uri=True)
    try:
        if not db.execute("SELECT name FROM sqlite_master WHERE name = 'player_record'").fetchone():
            return {'db': str(path), 'regions': regions,
                    'text': 'The coordinator has no player records yet: restart it on the current tools to start collecting.'}
        if export:
            count = records.export(db, export, now)
            return {'db': str(path), 'regions': regions, 'exported': count, 'file': str(export),
                    'text': 'Exported %d records to %s.' % (count, export)}
        result = records.report(db, now, ckey=ckey, search=search.strip() if search else None)
    finally:
        db.close()
    lines = [result['text'], '']
    for region in sorted(regions):
        entry = regions[region]
        copied = [name for name, done in entry['migrated'].items() if done]
        lines.append('%s: old %s copied; %d records waiting for the coordinator%s' % (
            region, ', '.join(copied) if copied else 'files not yet', entry['waiting'],
            ', %d refused' % entry['refused'] if entry['refused'] else ''))
    result['text'] = '\n'.join(lines)
    return dict(result, db=str(path), regions=regions)


def group_lands(group):
    """Each land's stage and readiness from the coordinator database, or {}."""
    path = Path(group['root']) / 'coordinator.sqlite'
    if not path.exists():
        return {}
    if str(TRANSFER_TOOLS.parents[1]) not in sys.path:
        sys.path.insert(0, str(TRANSFER_TOOLS.parents[1]))
    from tools.transfer_storage.coordinator import read_lands
    return read_lands(str(path), group['mainland'])


def parse_epoch(value):
    """An epoch ordinal from its index (0-9) or its name ('2026', '313 B.C.')."""
    text = str(value).strip()
    if text in EPOCH_NAMES:
        return EPOCH_NAMES.index(text)
    if text.isdigit() and int(text) < len(EPOCH_NAMES):
        return int(text)
    raise Refused('unknown epoch %r; choose one of %s' % (text, ', '.join(EPOCH_NAMES)))


def group_epoch(group, epoch, platform=None):
    """Advance the mainland to an epoch, then every awake region with it, without a restart.

    Every region keeps the mainland's epoch (follow_mainland_epoch in shard_group.dm), so the
    mainland must be awake to take it first; the others are told at once so they need not wait
    for their next poll of the mainland. A region asleep, cold or stopped follows the mainland by
    itself when it next runs. The epoch only moves forward: a region already there answers "current".
    With book research no region follows the mainland (era_loss.dm): each land keeps the era its own
    books hold, and an epoch set here falls back where that land has no copy of the capstone.
    """
    ordinal = parse_epoch(epoch)
    if is_multi_host(group):
        mainland_region = next((r for r in group['regions'] if r['id'] == group['mainland']), None)
        if mainland_region is not None and is_remote_region(group, mainland_region):
            raise Refused('epoch must run on host %s, which owns the mainland %s'
                          % (region_owner(group, mainland_region), group['mainland']))
    chosen = hosts(group, None, platform)
    chosen.sort(key=lambda item: item[0]['id'] != group['mainland'])  # the mainland first
    results = {}
    for region, host in chosen:
        mainland = region['id'] == group['mainland']
        if mainland and (host.frozen() or not host.platform.listening(region['port'])):
            raise Refused('the mainland %s is not awake; start or wake it first (every region follows its epoch)' % region['id'])
        if host.frozen():
            state = 'asleep: follows the mainland when it wakes'
        elif not host.platform.listening(region['port']):
            state = 'not running: follows the mainland when it starts'
        elif not host.token():
            state = 'refused: config/lifecycle-token.txt is missing'
        else:
            try:
                answer = host.platform.query(region['port'], host.token(), 'set_epoch', extra={'epoch': str(ordinal)})
            except (OSError, RuntimeError, ValueError) as error:
                answer = {'epoch': 'refused:%s' % str(error)[:100]}
            result = answer.get('epoch') if isinstance(answer, dict) else None
            state = result if isinstance(result, str) else 'refused:no answer (an older build without set_epoch)'
            state = state.replace('refused:', 'refused: ', 1)
        if mainland and state not in ('set', 'current'):
            raise Refused('the mainland %s did not take the epoch (%s); no region was changed' % (region['id'], state))
        results[region['id']] = state
    if is_multi_host(group):
        for region in group['regions']:
            if region['id'] not in results and is_remote_region(group, region):
                owner = region_owner(group, region)
                results[region['id']] = 'remote: host %s (follows the mainland on poll)' % owner
    return {'epoch': ordinal, 'name': EPOCH_NAMES[ordinal], 'mainland': group['mainland'], 'regions': results}


def awake_host(group, region_id, platform=None):
    """The (region, host) of an awake, running region with a lifecycle token, or Refused."""
    if not region_id:
        raise Refused('choose the region with --region')
    region, host = hosts(group, region_id, platform)[0]
    if host.frozen():
        raise Refused('%s is asleep; nobody is playing there' % region_id)
    if not host.platform.listening(region['port']):
        raise Refused('%s is not running' % region_id)
    if not host.token():
        raise Refused('%s has no config/lifecycle-token.txt' % region_id)
    return region, host


def region_players(group, region_id, platform=None):
    """Who is online in one region, the regions they can be sent to and the latest transfers."""
    region, host = awake_host(group, region_id, platform)
    try:
        answer = host.platform.query(region['port'], host.token(), 'players')
    except (OSError, RuntimeError, ValueError) as error:
        raise Refused('%s did not answer: %s' % (region_id, str(error)[:200]))
    if not isinstance(answer, dict) or not isinstance(answer.get('players'), list):
        raise Refused('%s did not list its players (an older build without the Players request?)' % region_id)
    return {'region': region_id, 'players': answer['players'], 'recent': answer.get('recent') or [],
            'running': bool(answer.get('running')), 'destinations': answer.get('destinations') or {}}


def send_players(group, region_id, ckeys, destination, landing='shore', at=None, ship=False, dry_run=True, platform=None):
    """Send players from one region to another (Send Player to Region, region_admin_send.dm).

    Always answers with the world's dry run, one row per player (ok, reason, warnings). With
    dry_run False the world starts the send after answering; the outcome shows in group admin
    chat and in the next `players` answer. The world checks everything again as it sends.
    """
    if not isinstance(ckeys, str) or not CKEY_LIST.match(ckeys):
        raise Refused('give up to 20 player keys separated by commas')
    ids = [r['id'] for r in group['regions']]
    if destination not in ids or destination == region_id:
        raise Refused('choose another region of the group to send them to')
    if landing not in SEND_LANDINGS:
        raise Refused('landing must be one of %s' % ', '.join(SEND_LANDINGS))
    if (landing == 'coords') != bool(at):
        raise Refused('coords landing needs --at X,Y,Z (and only it takes one)')
    if at and not COORDS.match(at):
        raise Refused('--at must be X,Y,Z')
    region, host = awake_host(group, region_id, platform)
    extra = {'ckeys': ckeys, 'to': destination, 'landing': landing, 'dry_run': '1' if dry_run else '0'}
    if at:
        extra['at'] = at
    if ship:
        extra['ship'] = '1'
    try:
        answer = host.platform.query(region['port'], host.token(), 'send_players', extra=extra)
    except (OSError, RuntimeError, ValueError) as error:
        raise Refused('%s did not answer: %s' % (region_id, str(error)[:200]))
    send = answer.get('send') if isinstance(answer, dict) else None
    if not isinstance(send, str):
        raise Refused('%s did not answer the send (an older build without Send Player to Region?)' % region_id)
    return {'region': region_id, 'to': destination, 'landing': landing, 'send': send, 'rows': answer.get('rows') or []}


class _ThisModule:
    """This module as group_ports sees it (it cannot import us back: we may be __main__)."""
    def __getattr__(self, name):
        try:
            return globals()[name]
        except KeyError:
            raise AttributeError(name)


_THIS = _ThisModule()


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument('--config', required=True)
    parser.add_argument('action', nargs='?', choices=GROUP_ACTIONS)
    parser.add_argument('--region')
    parser.add_argument('--confirm-region', help='fresh-world: type the exact selected region id')
    parser.add_argument('--dry', action='store_true', help='migrate-storeys, drop-upper-levels, cut-retired-level: '
                        'migrate a copy in memory and report only')
    parser.add_argument('--confirm-group', help='group-fresh-world: type the exact group id')
    parser.add_argument('--from', dest='source', help='adopt: the stopped standalone server folder; '
                        'switch-game: the group config of the game to stop')
    parser.add_argument('--epoch', help='epoch: the epoch to advance to, by name (2026) or index (0-9)')
    parser.add_argument('--template', help='expedition-land: a world-chart template (JSON file)')
    parser.add_argument('--key', help='expedition-land: the chart tile the land belongs to, X,Y')
    parser.add_argument('--mine', help='mine-give: the mine, mine-N')
    parser.add_argument('--origin', help='mine-issue: the land region the mine head stands in')
    parser.add_argument('--origin-map', help='mine-issue: the origin land\'s map id (NOMADS_GAIA); its continent rates apply in the mine')
    parser.add_argument('--flavor', choices=sorted(expedition_slots.mine_records.FLAVORS), help='mine-issue: the mine\'s flavor')
    parser.add_argument('--top-depth', type=int, help='mine-issue: true depth of its first floor (pit: 1; deep: head depth + 1; drift: head depth)')
    parser.add_argument('--parent', help='mine-issue: for a drift, the mine it is dug from')
    parser.add_argument('--players', help='send-players: player keys, comma separated')
    parser.add_argument('--to', help='send-players: the region to send them to')
    parser.add_argument('--landing', default='shore', choices=SEND_LANDINGS, help='send-players: where they land')
    parser.add_argument('--at', help='send-players: X,Y,Z for --landing coords')
    parser.add_argument('--ship', action='store_true', help='send-players: send the ship the first player is aboard, with everyone aboard')
    parser.add_argument('--send', action='store_true', help='send-players: really send (without it, only the dry run)')
    parser.add_argument('--stop-run', type=int, help='agents: stop this AI character run (its watcher plays the character again)')
    parser.add_argument('--restart-watcher', type=int, help='agents: restart this AI character watcher as it was started')
    parser.add_argument('--port', type=int, help='set-port: the game port; add-station, add-outbreak, game-on: its port (default: a free one)')
    parser.add_argument('--transfer-port', type=int, help='set-port: the transfer agent port')
    parser.add_argument('--standby-port', type=int, help='set-port: the handover standby port')
    parser.add_argument('--apply', action='store_true', help='set-gate, set-port, add-gateway, add-regions, add-station, add-outbreak, game-on, game-off, clear-travel-hold: carry the plan out (without it, only the plan)')
    parser.add_argument('--game', help='game-on, game-off: the id of a game from games')
    parser.add_argument('--bot-profile', help='set-gate: the bot profile.json to repoint (default: the group\'s bot_profile)')
    parser.add_argument('--ckey', help='records: every record about one player key; accounts: the player key to look up')
    parser.add_argument('--search', help='records: records whose key or text holds this')
    parser.add_argument('--export', help='records: write every record to this JSON file')
    parser.add_argument('--skip-warning', action='store_true',
                        help='handover: save at once, without the players\' countdown, even with players online')
    parser.add_argument('--scheduled', action='store_true', help=argparse.SUPPRESS)  # maintenance: the host service's daily run
    parser.add_argument('--run', action='store_true', help=argparse.SUPPRESS)  # maintenance: the detached run of Run maintenance now
    parser.add_argument('--finding', help='heal: the finding id from diagnose (L5, L6, L7, L9, V7; others go to gaia_host)')
    parser.add_argument('--all-hosts', action='store_true',
                        help='status, diagnose, check-update: aggregate read-only answers from remote hosts over rigmesh')
    parser.add_argument('--scope', choices=('all', 'records', 'front_door'), default='all',
                        help='shared-export, shared-apply: single-writer replication scope')
    parser.add_argument('--bundle', help='shared-export, shared-apply, tokens-export, tokens-apply: path to bundle JSON file')
    parser.add_argument('--worker', nargs=2, metavar=('ACTION', 'OPERATION'), help=argparse.SUPPRESS)
    parser.add_argument('--ports-worker', metavar='OPERATION', help=argparse.SUPPRESS)
    args = parser.parse_args(argv)
    if args.skip_warning and args.action not in gaia_host.SKIP_WARNING_ACTIONS:
        parser.error('--skip-warning only goes with %s' % ', '.join(gaia_host.SKIP_WARNING_ACTIONS))
    if args.worker:
        # A detached worker is started with one region's own host.json.
        config = json.loads(Path(args.config).read_text(encoding='utf-8'))
        RegionHost(config).work(*args.worker)
        return 0
    try:
        # These private publishers own the access snapshot, not the region ports; the games list and its
        # plans change nothing.
        reading = args.action in ('publish-verified-access', 'consume-verified-access', 'games', 'build-record',
                                  'shared-status', 'shared-export', 'shared-apply',
                                  'tokens-export', 'tokens-apply') or (
            args.action in ('game-on', 'game-off') and not args.apply)
        group = load_group(args.config, persist_ports=not reading)
    except (OSError, ValueError) as error:
        print(json.dumps({'ok': False, 'error': 'config: %s' % error}))
        return 2
    this = _THIS
    if args.ports_worker:
        # The detached worker of set-gate / set-port --apply (group_ports.apply).
        return 0 if group_ports.work(this, group, args.ports_worker) else 1
    if not args.action:
        parser.error('an action is required')
    try:
        if args.action in ('setup', 'update'):
            fetch_remote(group)
        if args.action == 'fresh-world':
            if not args.region or args.confirm_region != args.region:
                raise Refused('fresh-world requires one --region and matching --confirm-region')
            # The launcher reads the same {"accepted": ..., "ok": true} answer as start (LocalHosting.ParseGroup).
            result = {'accepted': {region['id']: fresh_world.request(host, args.confirm_region)
                                   for region, host in hosts(group, args.region)}, 'refused': {}}
        elif args.action == 'group-fresh-world':
            if args.region:
                raise Refused('the group fresh world acts on every region; leave out --region')
            result = group_fresh_world.request(group, hosts(group), args.confirm_group, coordinator_pid,
                                               Platform().terminate)
        elif args.action == 'migrate-storeys':
            if not args.region:
                raise Refused('migrate-storeys acts on one --region')
            [(_region, host)] = hosts(group, args.region)
            result = underground_migration.migrate(this, group, host, args.region, kind='storeys', dry=args.dry)
        elif args.action == 'drop-upper-levels':
            if not args.region:
                raise Refused('drop-upper-levels acts on one --region')
            [(_region, host)] = hosts(group, args.region)
            result = underground_migration.migrate(this, group, host, args.region, kind='drop_levels', dry=args.dry)
        elif args.action == 'cut-retired-level':
            if not args.region:
                raise Refused('cut-retired-level acts on one --region')
            [(_region, host)] = hosts(group, args.region)
            result = underground_migration.migrate(this, group, host, args.region, kind='cut_retired_level', dry=args.dry)
        elif args.action == 'setup':
            result = setup(group, region_id=args.region)
        elif args.action == 'enrol':
            if not args.region:
                parser.error('enrol needs --region')
            result = enrol(group, args.region)
        elif args.action == 'build-record':
            if not args.region:
                parser.error('build-record needs --region')
            result = local_build_record(group, args.region)
        elif args.action == 'shared-status':
            result = shared_replication.status(this, group)
        elif args.action == 'shared-export':
            if args.region:
                raise Refused('shared-export is group-wide; leave out --region')
            if not args.bundle:
                parser.error('shared-export needs --bundle')
            bundle = shared_replication.export_bundle(this, group, scopes=args.scope)
            shared_replication.write_bundle(args.bundle, bundle)
            result = {
                'source_host': bundle['source_host'],
                'scopes': bundle['scopes'],
                'files': len(bundle['files']),
                'deleted': len(bundle['deleted']),
                'bundle': args.bundle,
            }
        elif args.action == 'shared-apply':
            if args.region:
                raise Refused('shared-apply is group-wide; leave out --region')
            if not args.bundle:
                parser.error('shared-apply needs --bundle')
            bundle = shared_replication.read_bundle(args.bundle)
            result = shared_replication.apply_bundle(this, group, bundle, scopes=args.scope)
        elif args.action == 'tokens-export':
            if args.region:
                raise Refused('tokens-export is group-wide; leave out --region')
            if not args.bundle:
                parser.error('tokens-export needs --bundle')
            bundle = shared_replication.export_tokens_bundle(this, group)
            shared_replication.write_bundle(args.bundle, bundle)
            result = {
                'source_host': bundle['source_host'],
                'group_tokens': len(bundle['group_tokens']),
                'transfer_tokens': len(bundle['transfer_tokens']),
                'bundle': args.bundle,
            }
        elif args.action == 'tokens-apply':
            if args.region:
                raise Refused('tokens-apply is group-wide; leave out --region')
            if not args.bundle:
                parser.error('tokens-apply needs --bundle')
            bundle = shared_replication.read_bundle(args.bundle)
            result = shared_replication.apply_tokens_bundle(this, group, bundle)
        elif args.action == 'clear-travel-hold':
            if not args.region:
                parser.error('clear-travel-hold needs --region')
            result = clear_travel_hold(group, args.region, args.apply)
        elif args.action == 'transfer-agents-status':
            if args.region:
                raise Refused('transfer-agents-status reports every region; leave out --region')
            result = transfer_agents_status(group)
        elif args.action in ('transfer-agent-start', 'transfer-agent-stop', 'transfer-agent-restart'):
            if not args.region:
                parser.error(args.action + ' needs --region')
            result = {'transfer-agent-start': transfer_agent_start, 'transfer-agent-stop': transfer_agent_stop,
                      'transfer-agent-restart': transfer_agent_restart}[args.action](group, args.region)
        elif args.action == 'diagnose':
            result = remote_mesh.aggregate_diagnose(this, group, args.region) if args.all_hosts else diagnose_group(group, args.region)
        elif args.action == 'heal':
            if not args.region or not args.finding:
                parser.error('heal needs --region and --finding')
            result = heal_group(group, args.region, args.finding)
        elif args.action == 'status':
            result = remote_mesh.aggregate_status(this, group, args.region) if args.all_hosts else group_status(group, args.region)
        elif args.action == 'check-update':
            try:
                result = remote_mesh.aggregate_check_update(this, group, args.region) if args.all_hosts else group_check_update(group, args.region)
            except (OSError, RuntimeError, ValueError, subprocess.SubprocessError) as error:
                print(json.dumps({'ok': False, 'component': 'server', 'error': str(error)[:300]}))
                return 1
        elif args.action in ('help-status', 'help-start', 'help-stop', 'help-restart'):
            if args.region:
                raise Refused('player help is one service for the whole group; leave out --region')
            result = {'help-status': help_status, 'help-start': help_start, 'help-stop': help_stop,
                      'help-restart': help_restart}[args.action](group)
        elif args.action in ('translator-status', 'translator-start', 'translator-stop'):
            if args.region:
                raise Refused('the chat translator serves the whole group; leave out --region')
            result = {'translator-status': translator_status, 'translator-start': translator_start,
                      'translator-stop': translator_stop}[args.action](group)
        elif args.action in ('discord-app-status', 'discord-app-start', 'discord-app-stop'):
            if args.region:
                raise Refused('Civ13 inside Discord serves the whole group; leave out --region')
            result = {'discord-app-status': discord_app_status, 'discord-app-start': discord_app_start,
                      'discord-app-stop': discord_app_stop}[args.action](group)
        elif args.action == 'adopt':
            if not args.region or not args.source:
                parser.error('adopt needs --region and --from')
            result = adopt(group, args.region, args.source)
        elif args.action == 'epoch':
            if args.epoch is None or args.region:
                parser.error('epoch needs --epoch and acts on the whole group')
            result = group_epoch(group, args.epoch)
        elif args.action == 'update-offline':
            result = update_offline(group, args.region)
        elif args.action in ('maintenance', 'maintenance-status', 'match-mainland'):
            if args.region or (args.action == 'match-mainland' and args.scheduled):
                raise Refused('build synchronization is one manual group action; leave out --region and --scheduled')
            match_mainland = args.action == 'match-mainland'
            if args.action == 'maintenance-status':
                result = daily_maintenance.status(this, group)
            elif args.scheduled or args.run:
                result = daily_maintenance.run(this, group, scheduled=args.scheduled, match_mainland=match_mainland)
            else:
                result = daily_maintenance.request(this, group, lambda argv, cwd, log: detach(argv + ['--run'], cwd, log),
                                                   match_mainland=match_mainland)
        elif args.action == 'players':
            result = region_players(group, args.region)
        elif args.action == 'send-players':
            if not args.region or not args.players or not args.to:
                parser.error('send-players needs --region, --players and --to')
            result = send_players(group, args.region, args.players, args.to, args.landing, args.at, args.ship, not args.send)
        elif args.action == 'publish-verified-access':
            # Operator-local stdin only: do not add a remote administration,
            # Topic or chat route. Content never appears in a result or log.
            if args.region:
                raise Refused('gateway verified access is group-wide; leave out --region')
            try:
                wire = sys.stdin.buffer.read(verified_admission.MAX_WIRE + 1)
                result = verified_admission.publish_input(group, wire)
            except (OSError, ValueError):
                raise Refused('gateway verified access publication refused')
        elif args.action == 'consume-verified-access':
            if args.region:
                raise Refused('gateway verified access is group-wide; leave out --region')
            try:
                result = verified_admission.publish(group, inbox=True)
            except (OSError, ValueError):
                raise Refused('gateway verified access proposal refused')
        elif args.action == 'agents':
            # AI characters on this host (agent_runs.py): autopilot watchers, their runs and logs.
            if args.region:
                raise Refused('AI characters cover the whole host; leave out --region')
            if args.stop_run:
                result = agent_runs.stop_run(args.stop_run)
            elif args.restart_watcher:
                result = agent_runs.restart_watcher(args.restart_watcher)
            else:
                result = agent_runs.status()
            if result.get('ok') is False:
                raise Refused(result['refused'])
        elif args.action == 'activity':
            if args.region:
                raise Refused('player activity covers the whole group; leave out --region')
            result = player_activity_report(group)
        elif args.action == 'accounts':
            if args.region:
                raise Refused('accounts are shared by the whole group; leave out --region')
            result = group_account(group, args.ckey)
        elif args.action == 'records':
            if args.region:
                raise Refused('player records are shared by the whole group; leave out --region')
            result = group_records(group, args.ckey, args.search, args.export)
        elif args.action == 'ports':
            result = group_ports.report(this, group)
        elif args.action in ('set-gate', 'set-port'):
            if not args.region:
                parser.error('%s needs --region' % args.action)
            if args.action == 'set-gate':
                plan = group_ports.plan_gate(this, group, args.region, bot_profile=args.bot_profile)
            else:
                plan = group_ports.plan_port(this, group, args.region, args.port, args.transfer_port, args.standby_port,
                                             bot_profile=args.bot_profile)
            result = group_ports.apply(this, group, plan) if args.apply else {'plan': plan, 'applied': False}
        elif args.action == 'add-gateway':
            result = add_gateway(group, args.region, args.apply)
        elif args.action == 'add-regions':
            if args.region:
                raise Refused('add-regions adds every missing Earth region; leave out --region')
            result = add_regions(group, args.apply)
        elif args.action in ('add-station', 'add-outbreak'):
            if args.region:
                raise Refused('%s adds one group of its own; leave out --region' % args.action)
            result = add_beside(group, args.action[len('add-'):], args.port, args.apply)
        elif args.action == 'games':
            result = host_games.report(this, group)
        elif args.action in ('game-on', 'game-off'):
            if args.region or not args.game:
                raise Refused('%s takes --game and no --region' % args.action)
            result = (host_games.turn_on(this, group, args.game, args.port, args.apply) if args.action == 'game-on'
                      else host_games.turn_off(this, group, args.game, args.apply))
        elif args.action == 'config-migrate':
            result = migrate_config(group)
        elif args.action == 'expedition-land':
            if not args.region or not args.template:
                parser.error('expedition-land needs --region and --template')
            (region, host), = hosts(group, args.region)
            result = expedition_slots.give_land(group, host, args.region, expedition_slots.load_template(args.template),
                                                key=args.key)
        elif args.action == 'expedition-archive':
            if not args.region:
                parser.error('expedition-archive needs --region')
            (region, host), = hosts(group, args.region)
            result = expedition_slots.archive(group, host, args.region)
        elif args.action == 'expedition-open':
            # The host service's worker for a land a ship's course asked for (expedition_slots.serve).
            if not args.region:
                parser.error('expedition-open needs --region')
            (region, host), = hosts(group, args.region)
            expedition_slots.expedition_region(group, args.region)
            result = expedition_slots.open_land(group, host, args.region, update_offline)
        elif args.action == 'expedition-grow':
            result = grow_expeditions(group) or {'grown': False}
        elif args.action == 'expedition-status':
            result = {'slots': expedition_slots.status(group), 'parked': expedition_slots.parked(group)}
        elif args.action == 'mine-status':
            result = {'mines': expedition_slots.mine_status(group)}
        elif args.action == 'mine-issue':
            # Players open mines in game (a later phase); this is the operator's and the tests' way in.
            if not args.flavor or not args.at or (args.flavor != 'drift' and not (args.origin and args.origin_map)):
                parser.error('mine-issue needs --flavor, --at X,Y,DEPTH, --origin and --origin-map (a drift takes --parent instead)')
            try:
                x, y, depth = (int(part) for part in args.at.split(','))
            except ValueError:
                parser.error('mine-issue --at is X,Y,DEPTH (DEPTH 0 is the surface)')
            top = args.top_depth if args.top_depth is not None else {'pit': 1, 'deep': depth + 1}.get(args.flavor, depth)
            result = expedition_slots.mine_records.issue(group, expedition_slots.slots_dir(group), args.origin, args.flavor,
                                                         {'x': x, 'y': y, 'depth': depth}, top, parent=args.parent,
                                                         origin_map=args.origin_map)
        elif args.action in ('mine-give', 'mine-release'):
            if not args.region or (args.action == 'mine-give' and not args.mine):
                parser.error('%s needs --region%s' % (args.action, ' and --mine' if args.action == 'mine-give' else ''))
            (region, host), = hosts(group, args.region)
            if args.action == 'mine-give':
                result = expedition_slots.give_mine(group, host, args.region, args.mine)
            else:
                # By hand, for an operator: refused while the slot runs. Whoever is still inside must be
                # brought up by the mine world first (docs/multi-depth-mining.md, collapse).
                record = expedition_slots.read_slot(group, args.region)
                if record['state'] == 'MINE' and record.get('phase') == 'started' and not record.get('mine_empty'):
                    raise Refused('mine %s has not reported that nobody is inside; it collapses on its own once it does'
                                  % record.get('mine'))
                result = expedition_slots.release_mine(group, host, args.region)
        elif args.action == 'switch-game':
            if not args.source:
                raise Refused('switch-game needs --from <the group config of the game to stop>')
            if args.region:
                raise Refused('switch-game acts on whole groups, not one --region')
            result = switch_game(args.config, args.source)
        elif args.action == 'config-apply':
            done, refused = apply_config(group, args.region)
            if refused and not done:
                print(json.dumps({'ok': False, 'refused': refused}))
                return 1
            result = {'done': done, 'refused': refused}
        elif game_profile(group).get('sidecar') and args.action in mtgpocket_service.HANDLED_ACTIONS:
            try:
                result = mtgpocket_service.handle_action(group, args.action, args.region)
            except KeyError as error:
                raise Refused(str(error).strip("'"))
            if result.get('refused') and not (result.get('accepted') or result.get('done')):
                print(json.dumps({'ok': False, 'refused': result['refused']}))
                return 1
        elif args.action in ('freeze', 'thaw', 'kill', 'unlock', 'force-unlock'):
            # kill: forced stop without saving; the next start restores the last completed save.
            # unlock: remove stale BYOND lock files from stopped regions; force-unlock from any.
            done, refused = {}, {}
            for region, host in hosts(group, args.region):
                try:
                    if args.action in ('unlock', 'force-unlock'):
                        done[region['id']] = host.unlock(force=args.action == 'force-unlock')
                    else:
                        done[region['id']] = getattr(host, args.action)()  # freeze, thaw or kill
                except Refused as refusal:
                    refused[region['id']] = str(refusal)
                except (OSError, RuntimeError, ValueError) as error:
                    # One region that cannot be ended must not leave the rest running.
                    refused[region['id']] = '%s failed: %s' % (args.action, str(error)[:300])
            if refused and not done:
                print(json.dumps({'ok': False, 'refused': refused}))
                return 1
            result = {'done': done, 'refused': refused}
        else:
            accepted, refused = {}, {}
            waited = False
            for region, host in hosts(group, args.region):
                try:
                    if args.action == 'start' and not waited and host.config['start_requires_byond_pager']                             and not host.platform.listening(host.config['port']):
                        # start.bat after a reboot: the pager starts and signs in once for every region
                        waited = True
                        host.wait_for_byond()
                    if args.action == 'force-restart':
                        accepted[region['id']] = host.force_restart()
                    elif args.action == 'start':
                        accepted[region['id']] = host.request_operator_start()
                    elif args.action == 'restart' and args.region:
                        # One region's Restart button; a group-wide restart leaves stopped regions stopped.
                        accepted[region['id']] = host.request_operator_restart(skip_warning=args.skip_warning)
                    elif args.action == 'stage':  # deploy.bat and the launcher's Build update: a person waits
                        accepted[region['id']] = host.request_stage(urgent=True)
                    elif args.skip_warning:
                        accepted[region['id']] = host.request(args.action, skip_warning=True)
                    else:
                        accepted[region['id']] = host.request(args.action)
                except Refused as refusal:
                    refused[region['id']] = str(refusal)
                except (OSError, RuntimeError, ValueError) as error:
                    # One region that cannot take the action must not hide what the others
                    # answered (the launcher showed "the group script gave no answer").
                    refused[region['id']] = '%s failed: %s' % (args.action, str(error)[:300])
            result = {'accepted': accepted, 'refused': refused}
            if args.action in ('start', 'restart', 'force-restart') and accepted:
                result['coordinator_started'] = ensure_coordinator(group)
            if refused and not accepted:
                print(json.dumps({'ok': False, 'refused': refused}))
                return 1
    except Refused as refusal:
        print(json.dumps({'ok': False, 'refused': str(refusal)}))
        return 1
    except (OSError, RuntimeError, ValueError) as error:
        # Callers read one JSON line; a bare traceback reached them as "no answer".
        traceback.print_exc()
        print(json.dumps({'ok': False, 'refused': '%s failed: %s: %s' % (args.action, type(error).__name__, str(error)[:300])}))
        return 1
    print(json.dumps(dict(result, ok=True)))
    return 0


if __name__ == '__main__':
    sys.exit(main())
