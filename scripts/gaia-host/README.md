# Gaia host control

`gaia_host.py` starts, saves and stops, restarts and updates a Civ13 server
that runs from a Windows scheduled task, the way live Gaia is hosted. The
Discord bot and the launcher both call it, so there is one control path.

Phones reach the same control path through the launcher's phone panel
(`tools/launcher/native/WebPanel/README.md`), never through the public doorman.

```powershell
py -3 scripts/gaia-host/gaia_host.py --config D:/private/gaia-host.json status
py -3 scripts/gaia-host/gaia_host.py --config D:/private/gaia-host.json start
```

| Action | What it does |
| --- | --- |
| `status` | Prints the port state, the last action's progress and, when the world answers, ready/busy/players/map/save. Changes nothing. |
| `start` | Checks `map_saves` (empty for a fresh world, or a complete save whose marker, `round.json`, `map.txt` and level files agree; a restart intent must belong to that save), fetches `origin/<branch>` and runs `update` unless the last build (`<state_dir>/build.json`, the revision and the `.dmb` it produced) is already of that revision, writes `config/lifecycle-revision.txt` from git HEAD and runs the scheduled task. A failed fetch or compile leaves the server stopped with the error, so it never runs a stale build. |
| `stop` | Asks the running world to save and shut down through its authenticated lifecycle topic, waits for the port to close, then copies `map_saves` to `<state_dir>/backups/<operation>` and checks every file's SHA-256. The newest `backups_kept` copies are kept. Players online first get a countdown of `shutdown_warning_seconds` (default 120, 0-3600) in chat, on the Status tab and on Discord. |
| `restart` | `stop`, then `start` (with its pull and compile). |
| `update` | Only while stopped: `git fetch` and a fast-forward merge of the branch, `git submodule update --init --recursive` when the source has submodules, then `dm.exe civ13.dme`, which must report 0 errors. |
| `freeze` | Only with no clients online and the world ready and not busy: suspends the dd.exe that listens on the port (optionally trimming its memory to the pagefile). The same process keeps every object exactly as it was. Answers at once. |
| `thaw` | Resumes the frozen process. `stop`, `restart` and `update` thaw first on their own. |
| `watch` | Runs until killed: freezes the server after `freeze_idle_minutes` with no clients and thaws it within a fraction of a second when a connection from an address outside `wake_ignore` reaches the port. Prints one JSON line per freeze or thaw. |
| `check-update` | Fetches `origin/<branch>` and prints `current`, `available`, `behind`, `can_update` and `reason` for the launcher's update panel. Never merges or touches the world; `can_update` is false while the server runs. |
| `stage` | Region hosts only: builds the group revision beside the running world (see [staged builds](../shard-group/README.md#staged-builds)). Answers at once; progress is in `<state_dir>/stage.json`. |
| `handover` | Region hosts only: moves the running world onto its ready staged build without stopping it for the load (see [handover](../shard-group/README.md#handover-updating-a-running-region-without-downtime)). The staged build boots as a standby on a loopback port, the world freezes play and saves, the standby loads the save, then the world reboots out and the standby opens its port. A failure leaves the old world running. |
| `serve` | Runs until killed: does `watch` for every config given (`--config a.json --config b.json`, one per game port) and for every region of each `--group group.json`, and runs the doorman on `doorman_port`. Use it instead of `watch`. |

Every action except `status` prints `{"ok": true, "accepted": true, ...}` within
seconds and continues in a detached worker. Its progress (`phase`, `error`,
`generation`, `backup`) is in `<state_dir>/operation.json`; `status` shows it.
One action runs at a time. A refused action prints `{"ok": false, "refused": ...}`,
exits 1 and changes nothing.

`status` reports a `state`: `awake` (running), `asleep` (frozen in memory),
`cold` (down after a power-down, starts from its save when woken) or `stopped`
(down on purpose; wakes are refused).

## Setup

1. Copy `gaia-host.example.json` outside the repository and set its paths.
2. Create `config/lifecycle-token.txt` in the game folder with 32 random
   lowercase hex characters (it is git-ignored), for example
   `py -3 -c "import secrets; print(secrets.token_hex(16))" > config/lifecycle-token.txt`.
   The world reads it at each lifecycle request; only `127.0.0.1` peers are accepted.
3. Keep the scheduled task's action as today:
   `dd.exe civ13.dmb 1714 -trusted -public -close -ip 0.0.0.0 -log logs/world.log`.
   `-close` makes DreamDaemon exit when the world shuts down after saving.

Callers pass only the action name. Paths, commands and the task come from the
config file. Tests: `python3 -I -B -m unittest discover -s tests/gaia_host -p 'test_*.py'`.

## Freezing while nobody plays

While frozen, BYOND's world.time stops, so the world does not age: crops,
seasons and animals pause until someone connects. The wall clock keeps
running, and the world shifts its own wall-clock schedules when it wakes
(`code/_helpers/wall_clock.dm`): the periodic save moves forward by the frozen
time, so the first player does not land in a save, and the timer subsystem's
midnight count stays right after a freeze of any length. Real-world cooldowns
such as bans, respawn and faction timers keep counting.

A player who connects to a frozen server waits in the TCP backlog until the
watcher thaws it, then logs in normally. Things to know before running `watch`:

- The BYOND hub drops the server from its list while it is frozen, so players
  who browse the hub will not see it. Direct `byond://` links, the launcher's
  saved server and Discord links still work and wake it.
- Status pollers on this machine (the Discord bot) connect from 127.0.0.1 and
  are in `wake_ignore`, so they do not keep the server awake. Their status
  topics wait or time out while it is frozen; `status` here reports `frozen`.
- Run `watch` as the same Windows user as dd.exe, without less privilege than
  it (a non-elevated watcher cannot suspend an elevated dd.exe).
- While frozen, `watch` reads the TCP table (GetExtendedTcpTable, with
  `netstat` as a fallback) every `wake_poll_seconds`. The launcher waits up to
  12 seconds for a status reply once connected, so a wake must finish within
  that. `freeze_trim_memory` hands the frozen process's memory to the pagefile;
  it stays off by default because paging Gaia back in can outlast that wait.
- Optional config keys: `freeze_idle_minutes` (15), `freeze_cold` (false: true shuts an idle, saved world down to its save instead of keeping it frozen in memory), `freeze_trim_memory`
  (false), `wake_ignore` (`["127.0.0.1", "::1"]`), `wake_poll_seconds` (0.2).

## The doorman (`serve`)

### In-game Regions wake grants

The OOC **Regions** menu offers **Wake** for sleeping regions on the same host. The host's BYOND account is identified by the instance's existing `config/host.txt` file. Keep that file under host-operator control and put the host's BYOND key on one line. The game reads it when the menu is opened and again before sending a wake. The declared host has access independently of the delegation settings.

Delegation is off by default. To delegate from a particular game instance, create `config/regions-admin-wake.txt` in that instance's runtime directory. Keep the file under host-operator control, with read access for the game process. Start with `enabled` on its own line, followed by one `allow` line for each approved admin's canonical BYOND ckey.

```text
enabled
allow exampleadmin
```

A delegated account must also have the existing Server admin right. A malformed delegation file disables delegated access. The game reads the file on each menu open and again before sending a wake. Remove an `allow` line to revoke that account, or remove the file to disable delegation for that instance. Replace either file atomically when editing it. No game restart is needed. If the host provisions a file from a region overlay, update the overlay and the runtime copy together. Only grant access on instances from which those admins should be able to wake local sleeping regions. Use **Refresh** in the menu to see when a waking region is online.

The action uses the host's existing wake-only request. It wakes a frozen region or resumes a region put to sleep on disk. It leaves stopped servers and the launcher, automatic and travel wake paths on their existing controls.

### Status and wake requests

`serve` adds a small always-on status service so the Civ13 launcher can list a
frozen server without waking it. It listens on TCP `doorman_port` (1713) on
`doorman_bind` (`0.0.0.0`); forward that port on the router like the game
ports. It speaks BYOND Topic framing and answers only:

- `?host_status=1`: every instance's port, state (`awake`, `asleep`, `waking`,
  `stopped`), `wake_estimate_seconds`, and the players, map and mode the world
  last reported with their age. Awake worlds are asked for `status` and
  `shard_region` from 127.0.0.1 every 30 seconds, which does not keep them
  awake; a world in a region group gets its `shard_region` answer under
  `region`, which is how its peers read its state without polling it.
- `?wake=1&port=1714`: thaws that instance, unless the machine has less than
  `wake_min_free_mb` (1024) of physical memory free, after first stopping the
  longest-asleep other world to make room (see below); then it stays asleep and
  the launcher tells the player the host is low on memory (0 turns the check
  off; a direct connection to the game port still thaws it). One wake per
  address and port every 30 seconds; all requests are limited to 40 per address per minute and 16 open
  connections.
- `?wake=1&port=1714&start=1` (only from this machine, which is how a region of
  the group asks for a traveller): the same, and a **stopped** instance is
  started for the traveller with its ordinary automatic start (`start` brings
  the build current first, one compile at a time on the host;
  `start-current` for the mainland and always-up kinds). Val, 2026-11-22. It
  reads `waking` with `preparing: true` while that start runs and its
  `wake_estimate` is `travel_start_estimate_seconds` (600). A start already
  running (the launcher's, or another traveller's) is only waited on, so many
  travellers cost one start. Refused, and nothing started, when the region is
  kept down (`keep_down` in the group config: `error: "kept down"`), busy with
  another action, given up on by the watchdog, not set up, the gateway, short
  of `cold_start_min_free_mb` or BYOND is signed out (`error: "not startable"`
  with a `reason`). A start that fails reads `stopped` again at once. A remote
  caller (the launcher's Join) never starts a stopped world. `host_status`
  marks a stopped instance a traveller may start with `startable: true`.

### Local launcher status

For groups with an absolute `root`, the host service writes
`<root>/launcher-host-status.json` about every five seconds. This is a private
operator snapshot, not a new public Topic or HTTP endpoint. It combines
one OS listening table and the local operation states with the latest replies
from the existing world watchdog and region status poll. A world observation is
omitted after 45 seconds without a fresh valid reply. The board labels its
revision as last observed, not as a fresh live confirmation. A sleeping or
offline world is not queried by the publisher. The launcher uses the snapshot for its
automatic refresh only when it is at most 20 seconds old and its config hash
matches the current group file. **Check status** still runs the live diagnostic
command, which also remains the fallback for missing, stale or incompatible
snapshots. No lifecycle command or confirmation uses the snapshot as authority.

### Watchdog

`watch` and `serve` also keep each world running. A world should be running once
a `start` finished or it was seen answering its lifecycle status; `stop` and a
forced stop (`kill`) clear that (`<state_dir>/running.json`), so a world stopped
on purpose stays down.

- **Crash.** When the port of such a world stays closed for
  `crash_grace_seconds` (120) and it is not asleep or cold, the watchdog runs
  the ordinary `start`, which loads the last completed save (and pulls and
  compiles first if master moved). A start refused because BYOND has not
  signed in yet is tried again every 15 seconds (the host starts the pager,
  see below); one refused for another reason (a broken save, a task that is
  not Ready) is tried again every five minutes. With less than
  `cold_start_min_free_mb` free it becomes cold instead and starts on its next
  wake.
- **Hang.** When a world that answered in this watch stops answering for
  `hang_minutes` (10; the `save_timeout_seconds` when its last answer said it
  was busy saving), the watchdog ends it without saving, as `kill` does, and
  starts it from its last completed save. A world that never answered (still
  loading, or lifecycle status off) is left alone.
- After `watchdog_max_restarts` (3) restarts in an hour it gives up and leaves
  the world for a person (`force-restart`); the next successful start watches
  it again. `watchdog: false` turns all of this off.

Each event is kept in `<state_dir>/watchdog.json` (`last_event`, `last_detail`,
`restarts`, `gave_up`) and shown by `status` under `watchdog`.

### Low-memory eviction

While less than `evict_below_free_mb` (1024; 0 turns it off) of physical memory
is free, `serve` stops the longest-frozen world, at most one a minute. A wake
that is short of memory does the same for the other worlds first. Only a world
that saved before it froze (`freeze_requires_save`) is stopped; it becomes cold
(below) and starts from that save on its next wake.

### Surviving a power-down

A frozen process does not survive the machine shutting down, so `serve` and
`watch` only freeze a server once `map_saves/save_complete.txt` is newer than
the last time a client was seen (`freeze_requires_save`, on by default). The
world saves itself when it empties; until that save completes the server stays
awake, and a refused or failed save just keeps it awake until a later save
lands. The time of the last client is kept in `<state_dir>/activity.json`.

If the frozen process is gone when `serve` next looks (the machine rebooted or
dd.exe was killed) and nothing listens on the port, the instance becomes cold
(`<state_dir>/cold.json`). It still shows as asleep in the launcher, with
`cold_start_estimate_seconds` (300) as its wait, and the next wake request runs
the ordinary `start` action, which loads that save (and pulls and compiles
first when master has moved, so allow for a compile). A cold start needs
`cold_start_min_free_mb` (2560) of free memory, since loading peaks far above a
thaw, and an action lock left by the power-down is cleared first. A save that
fails `start`'s checks keeps the server down, except an interrupted one: when
`map_saves/` has files but no `save_complete.txt` (the machine went down during
a save) and `map_backups/` holds the complete previous generation, `start`
swaps that generation back in first and keeps the interrupted files as
`map_saves.interrupted-<time>` (newest only). The world can also be asked to
save as soon as it empties with the lifecycle action `save_idle` (token only);
it answers `save: started` or `save: skipped:<reason>` such as
`players_online`, `nothing_played` or `busy`, and never saves while anyone
but the host is online. On Windows, `start` (and so a
cold start) also refuses while the BYOND pager (byond.exe) is not running in the
same logon session, since `-public` needs the host's BYOND account signed in
(`start_requires_byond_pager`, on by default); the launcher tells the player the
host is still signing in. The host starts the pager itself when it is missing
(`byond_pager`, default `byond.exe` beside the daemon or compiler), at most once
every `byond_pager_retry_seconds` (120), and counts a pager it saw start, or one
first seen within ten minutes of boot, as signed in after
`byond_pager_settle_seconds` (45). A command-line `start` (`start.bat`) waits up to
`byond_pager_wait_seconds` (300) for that before it starts the worlds. Tick
"remember me" in the pager once so it signs in by itself; otherwise sign in there
by hand and the waiting starts carry on. Run `serve` from a scheduled task
that starts at boot so the launcher can see and wake the instance.

The launcher lists asleep servers from this cache and offers "Wake and join":
it wakes the server, waits until the doorman reports it awake, then checks the
game port directly and joins. The doorman never forwards game traffic, so bans
and logs still see each player's own address. Without the doorman (plain
`watch`), the launcher still works: its direct status check wakes the server.

## One host service for Gaia and region groups

`serve` is the host service: run one per machine, and give it every world on
that machine. `--group` takes a [region group](../shard-group/README.md) config
and serves each of its regions like Gaia: freeze after idle and a save, thaw on
a connection or a launcher wake, and a cold start from the save after a
power-down. A region starts DreamDaemon directly (agent first), so it needs no
scheduled task; only a hub-listed (`public`) group needs the BYOND pager. Sleep
settings set in the group config (`freeze_idle_minutes`, `wake_min_free_mb`,
`cold_start_estimate_seconds` and the other keys above) apply to all its
regions; with only `--group` and no `--config`, the doorman port and bind come
from the first group.

Several games on one host: give `serve` one `--group` per game (for example a TDM
group and a Persistence group), each with its own ports. The service refuses to
start, and a changed group file is not taken, when two groups share a group id,
a root folder or any port (game, transfer, standby, relay or relay control), or
name different `doorman_port`s, since one service runs one doorman. The
low-memory checks already count every world on the machine, so the groups share
one memory budget.

A group file can name such groups itself: `also_serve`, a list of absolute paths, which
`shard_group.py add-station` fills in for the
[persistent station](../../docs/persistent-station.md#hosting) and `add-outbreak` for
[Outbreak](../../docs/outbreak.md#a-server-of-its-own). `serve` reads it when it
starts, so the logon task keeps its one `--group`. A group named there that cannot be read,
or that clashes with another one, is left out and reported as `group_not_served` in
`host-service.log`; the group that names it still runs.

Every 30 seconds the service also starts any of the group's transfer agents or
its coordinator that is not running. They stay up while their region sleeps or
is cold, so travellers to it are journaled and handed over when it wakes.

```powershell
py -3 scripts/gaia-host/gaia_host.py --config D:/Civ13-host/gaia-host.json --group D:/Civ13Regions/europe.json serve
```

On Windows, add `--group ...` to the existing `Civ13 Gaia Doorman` scheduled
task's arguments. On Linux, see [civ13-host.service.example](civ13-host.service.example).
`shard_group.py status` shows each region's `state` and never asks a frozen
region for its view, and `shard_group.py freeze|thaw [--region ID]` does a
one-off freeze or thaw.

A region's own `data/shard-host/host.json` (written by `shard_group.py setup`)
can be passed as `--config`: it is driven as that region (DreamDaemon started
directly, its agent first). Point the bot's `gaia_host` option and the
launcher's `control.config` at it once Gaia runs as a region.

The scheduled service runs under `pythonw`, which has no output, so what it
reports (helpers started, errors, a `supervise` pass over 20 seconds) goes to
`host-service.log` in the first group's root. Past 2 MB the older part moves to
`host-service.log.1`.

## Update and restart without saving (`update-unsaved`)

`gaia_host.py update-unsaved` (and `shard_group.py update-unsaved [--region ID]`,
the launcher's **Update and restart without saving…**) restarts a running world
onto the latest build without asking it to save. A region builds the update
beside the running world first, so a failed build stops nothing. Then the world
is ended like a forced stop, its last completed save is copied to
`<state_dir>/backups/<operation>` (kept like the save-and-stop backups) and the
new build starts from that save. Nothing is wiped. Stopped and asleep worlds are
refused: this action never starts a world someone stopped, and an asleep world
saved before it slept, so plain Update covers it.

## Host Controls in game

The admin verb **Host Controls** (Server tab) gives admins the launcher's
actions for their own world. The world writes `data/host_request.json`
(`id`, `action`, `by`); the host service takes it on its next pass while the
world is awake (about every 30 seconds), runs it for that world only and answers
in `data/host_reply.json`. Only `Host.WORLD_REQUESTS` are taken: `status`,
`stage`, `update-handover` (build, then hand over; a single server saves,
updates and restarts), `update-unsaved` and `update-when-empty-on|off` (the
group config's switch). A request older than ten minutes is answered as expired.
The service also writes `data/host_status.json` at most once a minute: busy
action and phase, build, staged update and the update-when-empty switch.
Save and stop, save and restart and cancelling a countdown stay world-side verbs,
which the same menu opens. Host Controls needs `serve` (or `watch`) running.

## Process safety

Every check and kill the host makes is sorted by how critical it is
(`process_safety.py`). On 2026-11-19 a broken WMI provider made `tasklist` hang
and every Gaia start crashed on the timeout, so these rules hold:

- **Looking never kills.** Process and pager checks ask the kernel directly
  (Toolhelp32, `OpenProcess`, `/proc`), never `tasklist`, `taskkill`, `wmic` or
  WMI/CIM, and answer "unknown" when they cannot tell.
- **A hung program never crashes the host.** `Platform.run` ends a program (and
  what it started) at its timeout and answers exit code 124 (`TIMED_OUT`), which
  callers treat like any failed command.
- **Boot gates fail open.** An unknown pager check counts as signed in, so the
  world starts; at worst it is up before the hub lists it.
- **Kills fail closed.** A world, standby, transfer agent, coordinator or help
  bridge is only ended after its executable is checked (DreamDaemon or Python),
  and a pid read from a file or recorded earlier must belong to a process older
  than that record. The check and the kill use one handle, so a reused pid
  cannot redirect it. An unverified process is left running: Force stop answers
  "nothing was ended" and names the process to end by hand.

- **A lock dies with its holder.** `action.lock` and a region's `stage.lock`
  are held by a detached worker, which records its pid and start time
  (`worker` in `operation.json` and `stage.json`). A lock whose worker is gone
  (it ended, never started within two minutes, or the machine restarted since
  the lock was taken) is released the next time status, a request or the host
  service looks, and its action is recorded as failed with "was interrupted".
  A helper's pid file (relay, coordinator, help bridge, translator) and a group
  slot (`compile.lock`, `handover.lock`) written before the machine last booted
  name nothing that runs now. Before this a restart or a killed worker left a
  region saying "another action is still running" until someone deleted the
  file, and a reused pid kept the relay or coordinator from being started.
- **A lock names its holder and its boot.** `action.lock` holds JSON
  `{token, pid, pid_started, boot_id, created}`, written whole to a temporary
  file and linked into place (no empty window). A plain-token lock still reads.
  The boot is `/proc/sys/kernel/random/boot_id` on Linux and, on Windows, an id
  written once at host start (`serve`) to `<state_dir>/boot.json` (tmp, fsync,
  replace) with the uptime then; reads never rewrite it, and a missing,
  unreadable or older-boot record reads as unknown. A boot-id change alone never
  releases a lock. Released automatically only when the holder is proven gone
  (pid not running, or the pid now another process): the worker ended; the
  requester gone and the lock older than `WORKER_START_SECONDS`+30 s with no
  matching operation, or older than `WORKER_START_SECONDS` while accepted with no
  worker; an empty lock older than 120 s. Never on age alone. Never released: a holder that cannot be
  inspected (reported, escalated after 1 h), a plain-token lock only the wall
  clock calls stale (escalated), any lock in a `state_dir` on a network share.
- **diagnose and heal.** `gaia_host.py --config C diagnose [--region R]` prints
  `{schema:1, ok, region, state_dir_local, findings:[{id, region, class, detail,
  evidence, heal, step}]}` and changes nothing. `class` is safe,
  bounded_retry or escalate. `heal --finding ID [--region R]` re-runs the check
  and acts only on a safe finding: L1/L2 (stale action lock), L8 (map_saves
  `.lk` with no listener, server pid or action), V4 (rewrite
  `config/server-build.json` to the answering world's revision). L3, L4, L10
  and V3 ("running X, record unverified") are escalate only. Answer:
  `{ok, healed, refused?, finding}`, exit 1 when refused.
- **Status files survive a reader.** Windows refuses replacing or deleting a
  file another process has open, and the launcher and host service read these
  every few seconds, so every status write and marker removal goes through
  `replace_file` or `remove_file`, which try again for a second.

`tests/gaia_host/test_gaia_host.py` (`ProcessToolGuardTests`) fails when host
scripts shell out to those tools again; `StaleLockTests` covers the locks.

## Routing relay (`relay.py`)

`relay.py` lets a region group publish one extra port instead of one router
port per region. It only forwards: the gate world (the group's mainland, which
players join directly) decides each player's region, writes a route for their
IP on the loopback control port, and links them to the relay. The relay then
pipes that IP's next connections to the routed region on 127.0.0.1. It is off
until a group sets `relay_port`; until then nothing changes.

- Public port: player logins only. A BYOND Topic frame is dropped, never
  forwarded, so nothing from the internet reaches a world as loopback (worlds
  trust loopback for Topics and agent control). An unrouted address is closed.
- Control port (127.0.0.1 only, token required): `?route=1&ip=A&ckey=K&port=P&token=T`,
  `?lookup=1&ckey=K&token=T`, `?relay_status=1&token=T`. A route may name only
  the `--region-port` values it was started with, never an agent port.
- Routes are last-write-wins per address. An unused route expires after 60
  seconds; a used one sticks for 6 hours after its last use, so the reconnect
  after a world reboot lands in the same world.
- Before piping, the relay asks the doorman (`--doorman-port`) to wake the
  region and holds the player up to 20 seconds until it reports `awake`. A
  frozen world still accepts TCP and the freeze watcher ignores loopback, so it
  never relies on a connection to thaw it.
- `relay-disconnects.log` in the relay working directory (the group root
  under the launcher) records one best-effort JSON row per finished routed
  connection: Unix time, route port, observed socket side (`client` or
  `world`), operation (`eof`, `recv_error`, or `send_error`), and elapsed
  milliseconds after connecting to the world. The first observed socket event
  wins, before the relay shuts both directions. A socket error identifies the
  failing operation's socket, not necessarily the root cause.
  No addresses, account keys, payloads or raw error text are included.
  One background writer keeps up to two 1 MiB rotated files in addition to
  the current log. Full queues or unavailable storage discard diagnostics,
  not game traffic. Existing route and capture logging is unchanged.
- `--capture` logs the first 64 bytes of every public connection as hex, to
  measure the real client login on the host. It may contain the player's key.

```powershell
py -3 scripts/gaia-host/relay.py --port 1730 --control-port 1731 --token-file D:/Civ13Regions/relay-token.txt --region-port 1714 --region-port 1716 --doorman-port 1713 --capture
```

## Asset packs and CDN/webroot hosting (opt-in)

Asset streaming remains dormant until `ASSET_CDN_BASE_URL` / `ASSET_MANIFEST_PATH`
are set in `config/config.txt`. To pack versioned `.zip` preload packs and UI
webroot files and atomically sync `data/assets/manifest.json`:

```powershell
py -3 scripts/gaia-host/asset_packs.py --repo . --out-dir D:/srv/civ13-assets --base-url https://cdn.example.invalid/civ13
```

Optional config keys for `gaia-host.json` (`do_update()`) and shard-group configs
(`stage_work()` and `group_deploy.py`):

- `asset_pack_out_dir`: output webroot/CDN directory (when unset, packing is skipped).
- `asset_pack_base_url`: optional `http://` or `https://` base URL passed to `--base-url`.
- `asset_pack_config`: optional config JSON path (default `config/assets.json`).
- `asset_pack_manifest_dest`: optional manifest copy target (default `data/assets/manifest.json`).

Cache-header examples live in `nginx-assets.conf.example` and
`Caddyfile-assets.example`:

- `packs/*` and `ui/*`: `Cache-Control: public, max-age=31536000, immutable`
- `manifest.json`: `Cache-Control: no-cache`
- Keep TLS 1.2 enabled (or HTTP fallback for `/packs/`) and verify real
  Windows/Wine Dream Seeker downloads before switching `preload_rsc` `.zip` URLs
  to `https://`.
