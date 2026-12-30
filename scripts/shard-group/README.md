# Region groups (sharded servers)

`shard_group.py` runs several Civ13 worlds on one host as one region group.
Each region is its own git worktree of the repository with its own selected
map, build (`region.dmb`), `config/` and `map_saves/`, so regions never share a
save, a lock or a lifecycle token. Nothing here touches the live server: port
1714 is refused, and the source checkout's own files are never changed.

```
python scripts/shard-group/shard_group.py --config group.json setup
python scripts/shard-group/shard_group.py --config group.json update
python scripts/shard-group/shard_group.py --config group.json start [--region ID]
python scripts/shard-group/shard_group.py --config group.json status
python scripts/shard-group/shard_group.py --config group.json stop|restart [--region ID]
```

- `setup` creates `<root>/<id>` as a detached worktree for every region and
  writes `config/shard_region.json` (the whole group, which region this is,
  and the local doorman's address: regions ask the doorman which peers sleep,
  because any connection to a frozen world wakes it, and a trail asks it to
  wake its destination before sending a traveller), `config/lifecycle-token.txt` and the region's host config. It refuses
  while any region is listening.
- `setup`, `update` and `config-apply` also give every region the group's host
  `operator` agent in `config/agent-control.txt` (token in
  `<root>/operator-token.txt`; [agent control](../../docs/agent-control.md#host-operator-agent)),
  unless the group sets `"operator_agent": false`.
- `update` checks every region out at the group's `revision`, writes
  `region.dme` (civ13.dme with only the region's map selected) and compiles it.
  A map path inside the repository is used as is; an absolute path is copied to
  `maps/regions/<id>.dmm` in that region's worktree.
- `start` and `restart` refresh the region against its permitted update target.
  In a group with a Gateway, the Gateway follows the configured ref and every
  other region builds exactly its installed build (see **Gateway version
  authority**). In a persistent group without one the mainland follows the
  configured ref and its live build is the ceiling for every other region. A
  first start needs a verified target; start the Gateway (or the mainland)
  first when bringing up a new group.
- `start`, `stop` and `restart` reuse the host logic of
  [gaia-host](../gaia-host/README.md): one detached worker per action, progress
  in `data/shard-host/operation.json`, save-and-stop through the lifecycle
  topic and a verified backup of every save. Like Gaia, `stop` only saves a
  world that is playing and idle; a world still in the lobby is refused.
- `stage` builds each region's permitted target beside its running world; see
  [staged builds](#staged-builds).
- `status` reports each region's host state, and for a listening region what
  it answers to the `shard_region` topic, including how it sees its peers
  (`UP`, `DOWN`, `MISMATCH`, `UNKNOWN`).

See [group.example.json](group.example.json). Required keys: `group`,
`repository`, `root` (outside the repository), `compiler`, `daemon`, `git`,
`public_host` (the address players use to join) and 1 to 32 `regions`, each
with a unique `id`, `name`, `kind` (`SURFACE`, `OCEANIC`, `UNDERGROUND`, `RAILYARD`, `RAID`,
`ORBIT`, `BARRACKS`, `BATTLE`, `EVENT`, `TUTORIAL` or `OTHER`; a `RAID`, `BATTLE`, `EVENT` or `TUTORIAL` region cannot be the mainland;
a `TUTORIAL` region only runs the practice rooms and never saves, see [docs/practice-rooms.md](../../docs/practice-rooms.md#tutorial-region)), `port` and `map`. Optional: `revision` (default `HEAD`), `public`
(default false, so the worlds are not listed on the hub),
`save_timeout_seconds`, `start_timeout_seconds`, `backups_kept`, `min_free_disk_mb`
(default 2048; `stage` and `handover` refuse while the regions' drive has less free, 0 turns it off)
and `shutdown_warning_seconds` (default 120, 0-3600: the countdown players online get in chat,
on the Status tab and on Discord before a `stop`, `restart` or `handover` saves; 0 saves at once.
Each action reads it from the group config, so the launcher's **Players' warning** applies at once).

In game, every region polls its peers once a minute and players see the group
with the OOC verb **Regions**, with join links for regions that are up.

With travel on, each player belongs to one region at a time (the home world
ledger in [tools/transfer_storage](../../tools/transfer_storage/README.md#home-worlds-one-land-per-player)).
New players, and players whose character died without an assigned bed in the
land they died in, start in the `start_region` region (optional key, default
the `mainland`, which itself defaults to the first region) and reach the others
only by travelling. Joining any other region shows where the character lives
instead of starting a new one. Accounts that already call a land home keep it.

The start region and the mainland are separate settings. The mainland stays
the group's era source, the land-stage reference, the moon/space return and
the bot's region when there is no relay gate; `start_region` only says where new
characters begin. It cannot be a `RAID`, `ORBIT`, `BATTLE`, `EVENT`,
`EXPEDITION` or `TUTORIAL` region. Change it with the launcher's **All regions
> More > Start region…** or by editing the group config: the host service
restarts the coordinator on the new value at its next helper check, and
running worlds pick it up from their agent within about a minute (no world
restart). `status` reports both `mainland` and `start_region`.

The mainland can move while the regions run too. With a relay, set `gate` to
the region on the public port before changing `mainland`, so the front door,
the bot's admins file (`../<gate>/SQL/admins.txt`) and Discord OOC/ASAY
posting stay where the bot is (they follow the gate, else the mainland). The
host service restarts the coordinator on the new mainland, and running worlds
take it from their agent within about a minute: the era source, land stages
and the lander's home follow with no world restart. `config-apply` then brings
each region's `config/shard_region.json` up to date, so a world started later
agrees. To move the gate itself or a region's port, use
[`set-gate` and `set-port`](#ports-and-the-front-door), which save, stop, move
and start the worlds in the right order.

### Player preferences

Every region reads and writes one preferences file per account beside the
region folders, `<root>/shared-prefs/<k>/<ckey>.txt`, so HUD, chat and
keybinding settings and tutorial progress travel with the player. An account
with no shared file yet is seeded from its row in the mainland's
`SQL/charprefs.txt`, else the region it joins, else another land's (never the
gateway's, which only reads). A world that already holds a returning player's
preferences reloads them on login. A lone server keeps `SQL/charprefs.txt`.

The other files that belong to an account rather than a land live in
`<root>/shared-accounts/` the same way: ship design sketches, the sticker
album, nomad reputation (one file per player), god names, rites and customs,
and bed loss notices, which name the land the bed was in. Each is seeded from
the region copies on first use, in the same order. Back up `shared-prefs/` and
`shared-accounts/` with the group root.

## TDM: Barracks and battle worlds

A group with one `BARRACKS` and one `BATTLE` region runs TDM as two worlds: the
Barracks is always up, and players wait and practise there; the battle world
runs the rounds and its map rotation. See [docs/tdm-barracks.md](../../docs/tdm-barracks.md)
and [tdm.example.json](tdm.example.json). Use `persistent: false` (neither world
saves) and a very large `freeze_idle_minutes`: the battle world reports to the
Barracks every 10 seconds, and a frozen Barracks would hold those reports.

- `setup` writes the group's shared `config/tdm-token.txt` into both worlds and
  `config/shard_build.json` into the battle world.
- When the map vote ends, the battle world runs
  `scripts/shard-group/battle_mapswap.py MAP` from its worktree: it compiles that
  map in `<root>/.rotation/<id>` at the region's own commit and renames the new
  `region.dmb`/`region.rsc` over the live build slot. The world sends everyone to
  the Barracks, waits for the build (`data/shard-host/rotation.json`), then reboots
  onto the new map. A failed build reboots on the map it has.
- A `start` or `update` of the battle region builds the last voted map again
  (`rotation.json` state `ready` or `building`), or its configured `map` when
  there is none, so a rebuild after master moves keeps the voted map.
- `"battle_fixed_map": "MAP_ID"` in the group config (for example
  `THE_ART_OF_THE_DEAL`) runs that map every round: every region's config gets
  `BATTLE_FIXED_MAP MAP_ID`, the battle holds no epoch or map vote and builds that
  map on every start, update and round, and the Barracks offers no battle map
  vote. It must be a map the battle could be voted onto. Remove the key and
  restart to bring the votes back.

### One-step deploy (`group_deploy.py`)

`group_deploy.py` does the manual TDM update in one go, for CivilizationBot's
`tdmdeploy` or a person at the shell:

```sh
python3 scripts/shard-group/group_deploy.py --config /home/civ13/tdm.json \
    --host-unit civ13-tdm-host.service start
python3 scripts/shard-group/group_deploy.py --config /home/civ13/tdm.json status
```

`start` answers one JSON line within seconds and leaves the work to a detached
worker. The worker refuses a source checkout (`--source`, default the group's
`repository`) with local changes, runs `git pull --ff-only` there, restarts the
host unit only when `scripts/` changed, fetches the submodules when there are any
(a failed download stops here), then `restart`s every region except
`GATEWAY` ones with the freshly pulled `shard_group.py`, and waits for each to
report `done` or `failed`. Progress is in `<root>/.deploy/status.json` (the
worker's output in `deploy.log`); one deploy runs at a time.

The worker is in a session of its own, but a session does not leave a systemd
cgroup: a caller run by a systemd service (the bot) starts it through
`systemd-run --scope`, so stopping or restarting that service cannot end a
deploy halfway or take down the worlds it started. Set `systemd_scope` in the
group config as well, so every world gets its own scope.

When the deploy does not run as root it restarts the host unit through
`sudo -n`, which needs exactly this rule (`visudo -f /etc/sudoers.d/civ13-tdm-deploy`):

```sudoers
civ13 ALL=(root) NOPASSWD: /usr/bin/systemctl restart civ13-tdm-host.service
```

## Event regions

A region of kind `EVENT` is a world for admin-run events. An admin uses
**Event Transfer** (Admin tab) to send everyone, or chosen players, from their
land to it; their characters stay in their own land, saved and out of play,
until they come back, where they stood or beside their bed. See
[docs/event-regions.md](../../docs/event-regions.md).

- An `EVENT` region never saves (`setup` writes `save_minutes` 0 for it), keeps
  no homes, and cannot be the mainland or the relay gate. Trails never lead
  there, and the Regions panel offers no Join link for it.
- `setup` writes the group's shared `config/event-token.txt` into every region
  of a group that has an `EVENT` region. Re-run `setup` after adding one, and
  restart the other regions so they learn the new peer and token.
- `status` shows `event_away` in a region's `region_view`: how many characters
  wait there while their players are at an event. The launcher shows it on the
  region's row, and marks the event region.

## Expedition slots

A region of kind `EXPEDITION` is a slot for one land across the sea at a time,
built from a world-chart template ([docs/expedition-slots.md](../../docs/expedition-slots.md)).

```sh
python shard_group.py --config group.json expedition-land --region far1 --template tile.json --key 24,16
python shard_group.py --config group.json update-offline --region far1   # compiles the land
python shard_group.py --config group.json expedition-archive --region far1
python shard_group.py --config group.json expedition-status
```

- A slot cannot be the mainland or the relay gate; trails never lead there and
  the Regions panel offers no Join link for it.
- Lands and archived saves are kept under `<root>/expeditions/`; nothing is deleted.
- A slot can hold a mine instead (`mine-issue`, `mine-give`, `mine-release`,
  `mine-status`; [expedition-slots.md](../../docs/expedition-slots.md#mines)).
  A mine collapses once its world reports nobody inside: what was left lying
  in it moves to its entrance store, its save is deleted, and its next opening
  forms it afresh once that store is empty.

## Pocket Stronghold groups (`"game": "ps13"`)

A group can host Pocket Stronghold 13 instead of Civ13: set `"game": "ps13"` and point
`repository` at a Pocket-Stronghold-13 checkout. Such a group uses its own region kinds:

- `PS13_LOBBY`: the always-up setup world. There is exactly one, and it is the group's
  mainland, so it is also the version every other region builds at. It never saves.
- `PS13_FORT`: a fortress slot. Its optional `"site"` object becomes the slot's
  `cfg/fortress.json` (`seed`, `relief`, `trees`, `river`, `lakes`, `temperature`, `evil`,
  `savagery`, `roster`), and the slot's `cfg/config.txt` gets `ENABLE_GENERATION`, plus
  `PERSISTENT_WORLD` when the group is persistent.

PS13 regions name no `map`, because PS13 generates its levels. `region.dme` is a copy of
`tgstation.dme`. An overlay's `config/config.local.txt` is merged into `cfg/config.txt`.
Before DreamMaker, every PS13 build runs the game's own build step in the worktree,
`tools/build/build tgui storeys`: the tgui bundles and the storey maps are build outputs git
does not hold, and the world reads both at run time. On Linux the pinned Node is downloaded
once into `<root>/.build-cache` (so the host needs `curl`, and network for the first tgui
packages and the pinned byond-devtools). The storey converter runs DreamMaker from the group's
`byond_bin` (BYOND's own `bin` folder); set it when `compiler` is a wrapper script elsewhere.
The host service runs PS13 worlds without `map_saves`. A fortress slot keeps its world save in
`data/world_save/current` and loads it by itself. A stop asks it to `save_shutdown`, then
checks for a new `complete.txt` and backs the folder up. The lobby never saves, so stopping it
ends it. PS13 has no standby handover: an update, including one installed while the world is
empty, saves, stops and starts the world on the new build.
A group of one `PS13_ROUND` region has no lobby and no slots: it plays the game's classic rounds.
Civ13-only switches (`mines`, `ruins`, `edge_travel_oceans`, `vehicle_lock_handoffs`,
transfer ports, gateway verified access, `compile_source_region`) are refused. A PS13 group can run
next to Civ13 groups in one host service; the host service README (`scripts/gaia-host/README.md`, "Several games on one host") lists the clash checks.

### Fortress slots (Fortress Mode)

Every PS13 world's `cfg/config.txt` gets `FORTRESS_ROLE lobby` or `FORTRESS_ROLE fort`, and
`FORTRESS_PUBLIC_ADDRESS` set to the group's `public_host`, the address players are sent to between
worlds. A `PS13_FORT` region with no `"site"` is a slot that the host lends to the lobby's
fortresses, one at a time (`ps13_slots.py`). Every host service pass (about every 30 seconds):

1. The host asks the lobby for its fortress store (lifecycle action `fortresses`) and tells it how
   many fortresses fit in free memory, at about 180 MB each. The lobby shows that to admins as
   the recommended limit.
2. While fewer fortresses run than the lobby's limit, the first fortress in its queue gets a free
   slot. The slot's `cfg/fortress.json` is what the lobby wrote for it in `slot.json` beside the
   record (site, first wagon, home civilization, neighbours, prices), or the record's own site
   and wagon from an older lobby, plus its roster, whether it is public and the lobby's port.
   PS13 owns that format, so new settings need no change here. Its saved world goes into
   `data/world_save/current`. Then the slot starts, and the lobby hears `loading`, and later
   `running` with the port, and sends the waiting players there.
3. A slot that has been empty for 10 minutes, or that sleeps, is stopped. Stopping saves it. Its
   world save is copied back to `data/fortresses/<id>/save/` in the lobby, and the lobby hears
   `parked`. A slot that doesn't come up in 20 minutes puts its fortress back in the queue.
   Lowering the limit never stops a running fortress.

Slot records are kept in `<root>/fortress-slots/<region>.json`. All PS13 regions share
`config/fortress-link-token.txt`, which the lobby uses to push roster changes to a running slot
straight away. A slot with a `"site"` keeps that fixed fortress and is never lent.

### One game at a time (`switch-game`)

A small host that runs one game at a time (civ13.com: TDM or Fortress Mode) serves both groups
from one host service (`serve --group tdm.json --group fortress.json`) and switches between
them with:

```
python3 scripts/shard-group/shard_group.py --config fortress.json switch-game --from tdm.json
```

It first refuses, changing nothing, while the `--config` group's mainland or an always-up
world is busy (its first build, say) or has no build yet. Then it sets `keep_down` on every region of the `--from` group (so no traveller or readiness check
wakes it) and stops what runs there, players getting the usual countdown; fortress slots stop
first and save, and are parked into the lobby's store the next time Fortress Mode runs. Then it
clears `keep_down` on the `--config` group and starts its mainland and always-up worlds (gateway,
tutorial, Fortress lobby). Both group files are backed up before they change. Swap the two
files to switch back.

A group whose every region is kept down is dormant: the host service serves none of its
worlds and starts none of its helpers, and its ports do not count against the others. So both
games can name the same public port (on civ13.com, TDM's gateway and the Fortress lobby both on
1714, both groups `"live": true`). The switch then waits, up to 15 minutes, for the old world's
countdown to end and the port to free (ending the old group's relay if the port is its relay
port) before it starts the new one. Two awake groups never share a port, and switching from
the awake one of a pair that shares ports is refused.

Players can vote for the switch. Give each group `switch_to`, the absolute path of the other
group's config, and optionally `switch_after_minutes` (1-240, default 30). The front world
(the TDM Barracks or the Fortress lobby) then offers **Vote Game Mode**. A passed vote asks the
host for `switch-game` through `data/host_request.json`, and the host writes
`<root>/game-switch.json`. The host service runs the switch above, in a detached worker logging
to `<root>/.game-switch/switch.log`, as soon as one of these is true:

- the front world says its rounds are over (`switch-game-ready`: the Barracks sends it once no
  battle round is being fought),
- nobody is in a world beyond the front (the battle, the fortress slots),
- `switch_after_minutes` have passed since the vote. Running worlds get their countdown, and
  fortresses save.

The front world's `data/host_status.json` carries `game_switch` (the other game, planned,
started, seconds left, the address to reconnect to), so it can announce each step.

## The live group (Gaia)

Gaia itself can be a region: set `"live": true` on its group, which allows
port 1714, and give that region `"public": true` so only it is listed on the
hub (a region's `public` overrides the group's). Optional keys for it:

- `overlay` (group or region, an absolute folder): copied over the region's
  worktree after every checkout, region last. It holds what git does not, such
  as `config/host.txt`, native DLLs and the host's own config settings. It must
  not contain `map_saves`, `data` or the files `setup` writes into `config/`.
  A file that already matches is not rewritten, so a DLL a running world loaded
  is left alone. Kept earlier versions (`*.previous`, `*.migrated`,
  `*.bak`, `*.bak-*`) stay in the overlay and are not copied.

### Host config settings

The repository's `config/config.txt` is the default (and what a Linux host
deployed from master runs). A host keeps only its own lines in
`config/config.local.txt` inside an overlay, and every update merges them over
the checked-out `config.txt`, so new settings and changed defaults on master
still arrive:

```
# comments and blank lines are ignored
WEBHOOK_CAN_FIRE
WEBHOOK_KEY <key>
#SKIP_PERSISTENCE_SAVING
```

`KEY value` (or a bare `KEY`) replaces that setting's active line, else
uncomments its `#KEY` line, else is added at the end; `#KEY` turns the setting
off. The group overlay's file is merged first, then the region's, so put shared
settings in the group overlay and the webhook in Gaia's. The persistent-round
lines (`ALLOWED_GAMEMODES PERSISTENCE`, saving on) are still applied last.

- `config-apply [--region ID]` writes the overlays and the merged config into
  set-up regions without a checkout or compile (running regions too). A world
  reads `config.txt` when it starts, so a change takes effect at its next
  restart; `host.txt` is read at each login.
- `config-migrate` turns each overlay's whole `config/config.txt` (the old way)
  into a `config.local.txt` with only its differences from the repository's
  `config.txt` at the group revision, checks that the merge reproduces every
  setting, and keeps the old file as `config.txt.migrated`.
- `fetch` (a remote name such as `origin`): `setup`, `update` and
  `check-update` run `git fetch` there once first, so `revision` can be
  `origin/master`.
- When the source has git submodules (a `.gitmodules` file), every worktree is
  brought to their recorded commits after its checkout and before it compiles
  (`scripts/gaia-host/source_modules.py`). A commit another worktree of the group
  or the source checkout already has is copied from there; only the first build of
  a new commit downloads it, beside the running worlds. When that download fails
  the build is refused before the compiler runs, the worlds keep running and the
  next update check tries again.

`adopt --region gaia --from D:/GitHub/Civ13` moves a stopped standalone server
into a region that has no save yet: it copies `map_saves` (checking each
file's SHA-256) and the runtime state outside it (`SQL/`, player notes, memos,
faction symbols, reputation and extraction data). The source is not changed.
`check-update [--region ID]` prints one JSON line for the launcher's update
panel (`component`, `current`, `available`, `behind`, `can_update`, `reason`,
plus `regions`); it fetches but never merges or touches a world. The Windows
walkthrough is in [scripts/windows/host](../windows/host/README.md).

## Sleeping regions

Regions sleep like Gaia: run the host service
`gaia_host.py --group group.json serve` (see
[gaia-host](../gaia-host/README.md#one-host-service-for-gaia-and-region-groups)).
It freezes an empty region once it has saved, wakes it on a connection or a
launcher request, cold-starts it from its save after a power-down, and keeps
the transfer agents and coordinator running. `status` shows each region's
`state` (`awake`, `asleep`, `cold` or `stopped`); `freeze` and `thaw` do it
by hand. Sleep settings such as `freeze_idle_minutes` can be set once in the
group config.

Regions ask the doorman which peers sleep, and ask it to wake one, over HTTP
(`GET /?host_status=1`) through rust_g. `world.Export("byond://...")` cannot
reach the doorman: it opens a BYOND world handshake that only DreamDaemon
answers.

## Two public ports (routing relay)

Set `relay_port` (0 = off) to put every region behind two public ports: the
gate region's own port (`gate`, the mainland by default) and the relay port.
Forward only those two on the router; the other region ports and every agent
port stay closed. A routed region is never listed on the hub, even with
`"public": true`, because its own port is not reachable from outside. `relay_control_port` (default `relay_port + 1`) is loopback
only; `relay_bind` (`0.0.0.0`) and `relay_capture` (false) are optional. Setup
writes `relay`, `relay_control` and `gate` into each region's
`shard_region.json` and the group token into `config/relay-token.txt`; the host
service starts `relay.py` with the other helpers.
The relay reads the game ports when it starts, so `setup --region ID` also sends
a running relay every port of the group (control `add_port`, reported as
`relay_ports`; `null` when no relay answered); a region added later is routed
without restarting the relay or dropping relayed players.

- A player joins the gate directly, so it sees their real address. If the
  coordinator says their character lives elsewhere, the gate wakes that region,
  writes a route for the player's address on the relay and links them to the
  relay port. Admins stay at the gate with a Go there link.
- A trail, a raid reset, the Regions panel and the home notice route the player
  the same way from whichever region they are in.
- A region reached through the relay sees no client address; it asks the relay
  for the address it routed for that key, and bans, login logs and the alt
  check use it (`client.public_address()`). Local-only admin verbs use
  `client.local_connection()`, which is false for a relayed player.
- A player behind the same address as someone heading elsewhere at the same
  moment can land in the wrong region (routes are per address, last write
  wins); the region's Join check then offers the way to their home.

Not yet measured on a real host: whether Dream Seeker reconnects through the
relay after `link()` and a world reboot, and what its first packet looks like
(`relay_capture` logs it). A routed player who connects with DreamDaemon instead
of Dream Seeker reaches a region as a loopback Topic caller; token-checked
Topics (agent control, lifecycle) stay closed, but the Topic rate limit does
not apply to them.

## Ports and the front door

```
python shard_group.py --config group.json ports
python shard_group.py --config group.json set-gate --region gaia [--apply]
python shard_group.py --config group.json set-port --region moon --port 1721 [--transfer-port N] [--standby-port N] [--apply]
```

`ports` lists every port of the group (each region's game, transfer agent and
standby port, the relay, its control port and the doorman), whether something
listens on it, which ones must be forwarded on the router (`public_ports`) and
any port used twice (`problems`). It changes nothing.

**Ports are optional.** A region without `port` gets the next free one (the
front door first, starting at the lowest port in the file, else `port_base`,
else 1724, or 1714 for a `live` group); with `"transfers": true`, or once any
region has a `transfer_port`, the others get theirs (port + 10 when free);
`"relay_port": "auto"` gets two free ports in a row. A port another program on
the machine listens on is skipped, a port already in the file is never moved,
and what was chosen is written back to the group file at once (the file as it
was is kept as `<name>.bak-<time>`), so every reader sees the same ports and a
region added later never moves an older one.

`set-gate` makes another region the front door, the `gate`: the world on the
public port, which players and the Discord Play button join and which the bot
watches. The new gate takes the
public port and the old gate takes the new gate's port, so the router forward,
the Play button, the launcher address and the bot's address stay as they are.
`set-port` moves one region to other ports.

Both answer with a **plan** and change nothing until `--apply`: the ports that
move, what happens to each world, and every `problem` that would stop it (a
port another region or another program holds, a world that cannot save right
now, an action or handover still running). A plan with problems is refused.
`--apply` hands the plan to one detached worker ([group_ports.py](group_ports.py)),
which works in this order:

1. **Stop.** Each world whose port moves is saved and stopped like `stop`
   (players get the usual countdown, the save is backed up). A world that is
   asleep saved before it slept and is only ended. If a world cannot be stopped,
   the ones already stopped are started again and nothing is changed.
2. **Write.** The group file (the old one is kept beside it as
   `<name>.bak-<time>`), every set-up region's `config/shard_region.json` and
   host config. The first `set-gate` also moves what belongs to the front
   door, whichever region that is, into `<root>/front-door`: the bot link lines
   (`WEBHOOK_CAN_FIRE`, `WEBHOOK_ADDRESS`, `WEBHOOK_KEY`) leave the gate's
   overlay `config.local.txt` for `front-door/config.local.txt`, which is
   merged into the front door's `config.txt` only, and `SQL/admins.txt` is
   copied to `front-door/SQL`, where every region reads it from then on (regions need a build that knows the folder). Later moves
   carry nothing between regions. The bot's `profile.json` is pointed at the
   new gate (`port`, and `basedir`, `admin_file` and `gaia_host.config` where
   the entry has them, for every server whose `region_group` is this group
   file); a bot entry with `"follow_front_door": true` takes those paths from the
   group file by itself and is only restarted.
   Choosing the current gate (`set-gate --region <gate> --apply`) does only this
   move and check. Name the profile
   with the group key `bot_profile` or `--bot-profile PATH`; the bot reads it
   when it starts, so restart the bot afterwards. Every changed file keeps a
   `.bak-<time>` copy.
3. **Host service.** The service watches each world by its port, so the worker
   waits until it has loaded the new group file. `gaia_host.py serve` checks the
   file on every pass, takes the new ports by itself and records each load in
   `<root>/host-service.json`; no `restart-host` is needed. A host service
   started before this existed leaves no record: the plan then lists it as a
   problem, and one `restart-host.bat` fixes it for good.
4. **Start.** The worlds it stopped are started on their new ports, the new
   gate first. The gate is started even when it was not running.
5. **Tell.** A running relay is given the ports, and every other running world
   reads the new directory through its lifecycle Topic (`reload_group`): peer
   addresses, the gate and the shared admins file follow without a restart. A
   world on a build from before `reload_group` is listed under
   `restart_needed`; it learns the ports at its next restart.

Progress is in `<root>/port-change.json` (`phase`: `stopping`, `writing`,
`host service`, `starting`, `telling`, `done` or `failed` with `error`, and a
`log`), and `ports` shows it under `change`. Once step 2 has run (`changed` is
true) the same command converges: run it again and it finds the ports already
moved, checks the files and the bot again, and starts what is not running.
`set-gate` for the region that already is the gate does exactly that and stops
nothing.

The Windows wrappers are `ports.bat`, `set-gate.bat REGION [apply]` and
`set-port.bat REGION PORT [apply]`.

## Gateway world

A region of kind `GATEWAY` is a small world ([maps/special/gateway.dmm](../../maps/special/gateway.dmm),
[region_gateway.dm](../../code/modules/persistence/region_gateway.dm)) that sits on
the front door's port for good and hosts no play. The BYOND hub lists a world by
the port its DreamDaemon was started on; a standby handover that takes the port
over with `world.OpenPort` is not listed again, so a playable front door drops off
the hub after its updates. The gateway is started on its port and stays there:

- Every player who joins it (admins and guests too) is sent on through the relay to
  the land their character lives in, or to the start region when they have none.
  It asks its own transfer agent the Join check's question (`/account` claim
  without a body), which for a world that is nobody's home and not the start region
  never claims anything: a pending, travelling or unanswered account is told why
  and tried again every few seconds for two minutes, then offered Try again. A
  character on a laid-up land across the sea has its land summoned first. Nobody
  can Join, start a character or be sent there; trails and the Regions panel skip it.
- It never saves (`save_minutes` 0, `SKIP_PERSISTENCE_SAVING`) and never sleeps.
  It never stages a build and always stays on its port (Val, 2026-11-21). The host
  service never stages, updates or restarts it, not even while it is empty; a
  group-wide `restart`, `force-restart`, `update`, `stage`, `handover`,
  `update-unsaved` or `update-handover` (and deploy.bat) reports it as refused and
  leaves it running. To put new code on it, name it: `restart --region ID`. A
  crashed gateway comes back at once on the build it has (`start-current`).
- Its hub entry and `status` topic describe the lands behind it: the mainland's map
  and the connected player total for the configured regions in that group,
  including practice and battle worlds when present. It excludes the gateway's
  own forwarding clients. The total comes from the existing polls, without
  waking regions. Confirmed asleep, cold or stopped regions contribute zero;
  unchecked, unreachable, waking, invalid or expired observations make the
  count partial. The Hub description shows the known sum as a plain number, and
  leaves the line out while no region is confirmed. The `status` topic supplies the
  known sum in `group_players` and the number of unconfirmed regions in
  `group_players_unknown_regions`; `players` still counts local clients only.
  BYOND's built-in listing count is for the gateway world itself, not the sum
  shown in the description.
- It is the world the bot watches (it is the gate), and it is always awake to post
  other lands' OOC to Discord.
- A group has at most one; it cannot be the mainland or the start region, and it
  needs the routing relay (`relay_port`).

Putting one in front of a group that already plays takes two commands; the
launcher has both under All regions > More > Front door and ports:

```
python shard_group.py --config group.json add-gateway [--region gateway] [--apply]
python shard_group.py --config group.json set-gate --region gateway [--apply]
```

`add-gateway` plans, and with `--apply` adds the region to the group file (ports
chosen like any omitted port), sets it up and starts it on that port while the
front door keeps playing; its first start compiles it. Once it runs, `set-gate`
swaps the two worlds' ports as for any front door move: the gateway takes the public
port and the old front door (Gaia on the live host) moves behind the relay on the
gateway's port, saved and started again once. `set-gate` refuses a gateway that is
not running yet, so the public port never waits on a first build. The mainland and
the start region stay as they were.

With the whole group stopped for maintenance, neither step launches anything:
`add-gateway --apply` only sets the gateway up, and `set-gate` only swaps the ports
(and moves the front door files). The next start brings the gateway up on the public
port; its first start compiles it.

## Adding the missing Earth regions

A group that hosts Earth (Gaia or any Earth land) can take every Earth land and sea it
lacks in one step (launcher: All regions > More > Front door and ports > Add missing
Earth regions):

```
python shard_group.py --config group.json add-regions [--apply]
```

The list is `EARTH_REGIONS` in shard_group.py (the lands of docs/earth-continents.md
and the seas of docs/ocean-regions.md). A region is missing when neither its id nor
its map is in the group. Each keeps its usual port (1740-1754) when that is free,
otherwise one is chosen like any omitted port. With `--apply` they are added to the
group file and set up stopped; running regions keep playing and learn the new peers
on their next start.

## The persistent station (`add-station`)

`add-station` gives a persistent Civ13 group a second server beside it, the
[persistent station](../../docs/persistent-station.md#hosting) (launcher: All regions >
More > Station server…):

```
python shard_group.py --config group.json add-station [--port N] [--apply]
```

It is a group of its own in `station.json` beside this file. Two keys tie the groups:

| Key | In | Meaning |
| --- | --- | --- |
| `also_serve` | the main group | Absolute paths of the other group files the same host service runs. Left out, the host service runs this group alone. |
| `served_by` | the station's group | Absolute path of the main group's file. |

`add-outbreak` does the same for the [Outbreak](../../docs/outbreak.md#a-server-of-its-own) mode, in `outbreak.json`.
Its group has `persistent: false`: the world writes its own records, and a stop asks it to finish them
(`write_records`), waits for the answer and copies them to the region's backups. When it cannot, the stop fails and
the world stays up.

The port commands of either group keep off the other's ports. Every other command
takes one group: `--config station.json` acts on the station only.

### Every game at once (`games`, `game-on`, `game-off`)

`games` lists each game a host can run beside its main world, with its state, port, players and any problem.
`game-on --game ID` does what `add-station` does for that game the first time, then starts it; `game-off --game ID`
stops its worlds as `stop` does and keeps them down (`keep_down` on every region), so the host service, a restart and
daily maintenance leave them alone and its ports count as free. Both print the plan and change nothing without
`--apply`. The launcher's Games tab runs them. `BESIDE` in `shard_group.py` says how each group is made,
[`host_games.py`](host_games.py) what a host reads about it, and [docs/hosting](../../docs/hosting/README.md) has the
guide for each.

Three kinds of region run a standalone game on a server of its own, alone in a `persistent: false` group:

- `ROUNDS`: a Civ13 map played round after round (`deep-crew.json`). When a round ends it restarts onto the same map,
  with no map vote.
- `HOTEL`: Hotel Delphine (`hotel.json`), played on the Civ13 page inside Discord (`docs/hotel.md`). It stays off the
  BYOND hub (`public: false`) and never touches the tutorial region.
- `PS13_ROUND`: Pocket Stronghold's classic rounds, one fortress for everybody (`"game": "ps13"`).
- `KEPLER_STATION`: Kepler Station Close Combat 13 rounds (`"game": "kepler"`).

All four are always up, save nothing, stop at once, and restart onto an update by themselves while they are empty.

## Travel between regions

Travel is off unless every region has a `transfer_port` (a free loopback
port, unique in the group, never 1714). Then:

- `setup` writes each region's `config/transfer-token.txt` and
  `config/transfer_agent.json`, with every other region as a peer.
- `start` launches the region's transfer agent
  ([tools/transfer_storage](../../tools/transfer_storage/README.md)) before
  DreamDaemon, enrolled both ways with every peer, and starts one
  coordinator for the group (`<root>/coordinator.pid`).
- `status` shows each region's `transfer_agent` and the group's
  `coordinator`.

### Managing transfer agents

`transfer-agents-status` reports every region with a `transfer_port` in one
answer: whether its agent listens and answers `/status` (with the token from
its region's `config/transfer-token.txt`, never printed), whether the code or
flags it started with differ from the checkout (`outdated`), whether it is
still starting, stopped on request, or waiting on a store hold, plus the
active, waiting and journal counts and the log path. Hold reasons and the
active/waiting/journal counts are null when the agent is stopped or does not
answer; they cannot establish that the store has no hold. Running agents are
asked on loopback concurrently, each with a two-second timeout, but the
command waits for every query before returning, so when all 16 workers are
occupied a later region waits for a free worker and stalled agents can delay
the group answer.

`transfer-agent-start --region ID`, `transfer-agent-stop --region ID` and
`transfer-agent-restart --region ID` act on one region and refuse when the
group has no transfers, the region has no `transfer_port`, or the region is
not set up yet (no `.git` or `config/transfer-token.txt`). Start and Restart
also refuse while a group fresh-world journal is present. **Stop** writes
`<state_dir>/agent.stopped`; both the host service's supervision and
`start_agent` leave that region's agent stopped until **Start** (or
**Restart**) removes the marker. It ends only processes listening on the
transfer port whose image matches Python (`process_safety.python_expect()`),
also settles a recorded agent that is still starting, waits up to five seconds
for the port to close, and reports the process it could not verify instead of
killing it. Travel to and from that region waits while its agent is down.
**Restart** ends the old agent the same way, refusing to start a fresh one if
the old listener is still there. The launcher's Transfer agents tab uses these
three actions and shows the status every five seconds; see
`tools/launcher/native/README.md`.

The same agents and coordinator carry cross-region radio once players build
and key long-range radio relays on both sides; see
[docs/cross-shard-radio.md](../../docs/cross-shard-radio.md). No extra
service is needed.

A character trip completes in seconds: each region's agent journals the
departure and the arrival as soon as it records them. A region that reloads a
save made before a trip replays that trip from its journal, so a crash can
neither bring the traveller back nor lose them. A world save that lists a trip
clears it from the journal, so the group still keeps saves regular:

- `save_minutes` (default 15, 1 to 1440) is the longest gap between autosaves.
- `travel_save_seconds` (default 60) is how soon a region saves after
  someone leaves through a gate.
- `persistent` (default true) makes `update` set `ALLOWED_GAMEMODES
  PERSISTENCE` and comment out `SKIP_PERSISTENCE_SAVING` in each region's
  `config/config.txt`. Without saves the journal only grows, and goods sent
  through trade posts (which still wait for saves) never arrive.
- A save of a 155x225 map takes over a minute, so keep `save_minutes` at 5 or
  more. Gates refuse travel while their region is saving.
- A `RAID` region may set `reset_minutes` (0 = never, or 30 to 1440). It
  never saves (`SKIP_PERSISTENCE_SAVING` stays on, `save_minutes` 0). Each
  boot loads a fresh map and adopts the agent's ledger. Before each reset
  the world confirms the cycle's trips and removes everyone still inside,
  whose home goes back to the land they came from. See
  `docs/persistence-raids.md`.

Other optional keys:

- `python` is the interpreter for the agents and the coordinator (default:
  the one running the script).
- `rust_g` is a rust_g library copied into each region on `update` (needed on
  Linux).
- `systemd_scope` (Linux, `""` by default) set to `"user"` or `"system"` starts
  each region's DreamDaemon through `systemd-run --scope` as unit
  `civ13-<group>-<region>`, so every world has its own cgroup: `systemctl
  status` and memory accounting per world, and a world can be stopped alone.
  Use `"user"` when the host service runs as a user unit, `"system"` when it
  runs as a system unit with the right to create scopes.

Players travel through an admin-placed `/obj/structure/region_gate`, with its
`destination` set to a peer's region id; see
[region_travel.dm](../../code/modules/persistence/region_travel.dm). The
character arrives at a gate in the destination, or at a late-join point when
the destination has no gate. Its owner gets it back on joining that server.

Tests: `python3 -m unittest tests/gaia_host/test_shard_group.py` (fake
machine, no BYOND). A Linux smoke run with the pinned compiler on two test
maps (setup, update, start, status with both peers `UP`) passed on 2026-11-05.
A two-region travel run passed on 2026-11-05 on two generated playable maps
(before trips were journaled).
A Nomad left through a gate and arrived in the other region about 2.5 minutes
later, with name, owner, clothes and coins. The transfer settled on both agents
after the destination saved, and there were no runtime errors.

## Epoch

Every region keeps the mainland's epoch: a running region asks the mainland about
itself and moves forward to its epoch (`follow_mainland_epoch` in
`code/modules/persistence/shard_group.dm`), and its own save keeps it. To advance
the whole group without a restart, run
`shard_group.py --config group.json epoch --epoch 2026` (or the epoch's number,
0-9; `epoch.bat 2026` on Windows, or the launcher's Advance epoch). The mainland's
world takes it first through its lifecycle Topic (`set_epoch`), so the mainland must
be awake; if it refuses (saving, round not started, or a build without `set_epoch`)
no region is changed. Every other running region is then told at once; a region
asleep or stopped follows the mainland when it next runs. Epochs only move forward.
`status` shows each running region's epoch under `region_view`.

With book research (the default on persistent worlds) no region follows the
mainland: each land keeps the era whose capstone is written down in it, and a
capstone book carried between lands slowly moves its era with it
(`code/modules/research_tree/era_loss.dm`, `docs/land-eras.md`). An epoch the host
sets on such a land stays only while that land holds the capstone; without it the
land falls back after the two-hour return window, one era an hour.

## Staged builds

`stage [--region ID]` builds the next update while the regions keep running, so
players are not kicked for a compile. For each region it fetches, resolves the
group `revision` and, unless the region already runs that build, checks it out
in a second worktree, `<root>/.staging/<id>`, with the same overlays, config
and `region.dme` as `update`, and compiles it at below-normal priority. Regions
take turns (`<root>/.staging/compile.lock`), so a deploy never compiles every
region at once. Progress is in `data/shard-host/stage.json` (`phase` is
`ready`, `current` or `failed` with `error`) and `status` shows it under
`stage`, with `pending` true while a ready build is newer than the running one.
A stage a person waits on (`stage`, deploy.bat, the in-game Save, update and
restart, Update on an asleep region) writes `<root>/.staging/urgent/<id>`, and
the host service's background stages let it take the next compile first
(`waiting for a requested build of another region`); a background stage of the
same region already in the queue is moved up the same way. When its turn comes
a stage builds what the group `revision` names then (local refs, no fetch), so
a stage queued before a pull never builds the older revision.
A plain `update` of a stopped region takes the same compile slot at the same
priority, and runs DreamMaker once more when it stops without reporting any
result (killed or crashed while loading), so updating every region at once
no longer runs a dozen compilers side by side.

The host service (`gaia_host.py serve`) installs a ready build by itself:

- an awake region that is empty and has saved since its last player (the moment
  it would otherwise go to sleep) is restarted, and its `update` copies
  `region.dmb` and `region.rsc` from the staging worktree instead of compiling;
- an asleep or cold non-mainland region can take the staged build before its
  next wake. The mainland retains its existing build until a standby handover.

A staged build is never installed over a newer build, and an `update` of any
other revision compiles as before. `auto_stage_minutes` (group key, 0 = off)
runs `stage` on that interval; with `revision: origin/master` and `fetch:
origin`, merged changes then reach each region the next time it is empty.

**Travel starts** (Val, 2026-11-22): a traveller bound for a region that is
not running (trail, map edge, ship, plane, admin send) starts it through the
doorman (`wake=1&port=N&start=1`) and hears it is being prepared, the way one
bound for a sleeping region wakes it; one already being prepared is only waited
on. `keep_down` (region key, `true` or absent) keeps a region down on purpose:
travellers are turned back there and the admins are told. `status` shows
`keep_down: true` for it. The launcher sets it in **Travel starts…**.

**Ready lands** (Val, 2026-11-22; `ready_neighbours`, group key, default `true`;
`cold_after_minutes`, default 15, 0 = never): for every region in
`tools/world_links/world_links.json`, the host service's doorman checks every 30
seconds which regions have players. A region next to one with players (a map
edge walked or sailed over, or an island inset in an ocean) stays suspended in
memory, so a traveller wakes it in seconds; one in cold storage is started
ahead, one at a time and only with `cold_start_min_free_mb` free. A stopped or
`keep_down` region is never started ahead. A frozen region with nobody next
door for `cold_after_minutes` goes to cold storage (it saved before it froze),
freeing its memory; its next wake loads that save. The mainland, the
always-up kinds and the oceans next to the mainland (the Atlantic around Gaia)
are always kept ready and never go to cold storage. Low-memory eviction takes
regions nobody is next to first. 15 minutes matches `freeze_idle_minutes`: a
cold start loads the save (minutes, `cold_start_estimate_seconds` 300) while a
thaw takes seconds, so a shorter wait would put a land in cold storage while a
player who just logged out of the land next door may still return. Regions
outside the table (TDM, nomads groups) are left alone.

**Lands kept for their sleepers** (Val, 2026-12-03; `sleeper_suspend_days`,
group key, default 7, 0 = off): a region with players asleep in it (Sleep used,
then logged off) whose most recently online one was in the game within that many
days stays suspended in memory instead of shutting down to disk. The world
reports `sleeper_seen_seconds` in its lifecycle status (the body's last login or
logout, `code/modules/persistence/sleeper_suspend.dm`; a body saved before that
stamp existed uses the account's newest recorded connection), and the host
keeps it in the freeze record as `sleepers_seen_at`. Such a region is not put in
cold storage for having nobody next door, nor slept on disk by `freeze_cold`;
one that went to disk anyway (an update installed while it slept, a power-down)
is started ahead again like a land next to players, and freezes once idle.
Low-memory eviction still stops it, after every other frozen region except those
next to players, and a region stopped for memory is not started ahead again.

**Daily maintenance** (`maintenance`, group key; `daily_maintenance.py`): once a
day every region moves onto one build together. `{"enabled": true, "time":
"03:00", "warning_minutes": 10, "late_minutes": 90}`; `time` is the host's local
time (the quietest hours on the Earth host were 1-5 AM Eastern). It is on by
default only for the live group (`live: true`) that saves and fetches a remote,
and off for TDM groups, which update between rounds. The host service starts one
detached run per day at the time (`maintenance --scheduled`), or up to
`late_minutes` later if the host was off or busy. Setting `late_minutes` to zero
allows the run to start during the scheduled minute only. A scheduled run that finds
the mainland busy (an empty-world handover or a save under way) waits up to an
hour for it to settle rather than giving up the day. A region's handover that
fails because the mainland could not confirm its build (it was saving or
loading) is asked again a minute later, up to ten times. The run resolves the group
revision once and pins it in `<root>/.maintenance/pin.json`, so every stage and
handover (and any empty-region update meanwhile) uses that commit once the
mainland is running it. Maintenance stages and hands over the mainland first.
Its players get the configured warning (`planned_notice`, `warning_minutes`);
if its build or handover fails, or an admin cancels it, no other region is
updated. Once the mainland confirms its live build, the other running regions
follow one straight after the other: the Atlantic Ocean, then outward by their
distance from the mainland in the world-links table, those with players first
among regions as far out as each other. The next region's build is made while
the one before it hands over, one build at a time. A busy region, or one whose
build fails, is passed over and holds nobody back. Asleep, cold and stopped
regions come last and install without waking. Every occupied region shares one
countdown (`warning_minutes`), and builds go on during it. An admin's **Cancel
Planned Restart** keeps that region on its current build. The Gateway is never
staged or moved by the bulk action. The result per
region is in `<root>/.maintenance/state.json`, `maintenance-status` and the
group status; the launcher's **Daily maintenance...** sets it and **Run daily
maintenance now** starts a run at once.

**Gateway version authority:** In a group with a `GATEWAY` region (the front
door when it is one), the Gateway is the only region that follows the
configured revision. Every other region, the mainland and the Barracks
included, builds exactly the Gateway's installed build, never a newer or
different one, and waits while the Gateway is updating or has no verified
build. Daily maintenance updates the Gateway first, on its own port; if it does
not come up on the pinned build, no other region changes in that run. **Match
gateway build** brings every other region, the mainland included, to the
Gateway's running build and leaves the Gateway running. A group without a
Gateway keeps the mainland ceiling below. `compile_source_region` still opts
a group into one shared compile checkout, but it no longer picks whose build
the others follow when a Gateway exists.

**Mainland build ceiling (groups without a Gateway):** The mainland (Gaia in the Earth group) can advance
to the configured revision. A persistent group's other regions check the
mainland's live lifecycle reply against the verified active DreamDaemon
artifact and build that revision, not the source checkout, a staged artifact
or the newest remote commit. An exact maintenance pin must be on that live
build's Git history. Missing or inconsistent evidence defers updating; an
ordinary start can still use its verified installed build. A newer or
diverged installed build is never downgraded automatically. Gateway keeps
its existing bulk/automatic exclusions; a named Gateway update obeys the
same ceiling. TDM groups have no Gaia ceiling.

**Compile priority:** The configured mainland (Gaia in the Earth group) and
the Gateway share first priority for the next free compile slot (the Gateway
ahead), then the mainland's own neighbours (the Atlantic Ocean), the tutorial,
and the rest outward by link distance. Regions the world-links table does not
join to the mainland follow: lands, then oceans, then expeditions and other
specialty worlds. A compile already in progress finishes normally. Requested stages
go before background stages within the same tier. The Gateway's existing exclusions
from bulk updates and maintenance do not change.

Background builds use a separate lock from live region actions. **Start** on
the mainland or Gateway can use the verified installed build during a compile
instead of waiting for an unstaged update; a ready newer build is still
installed if available. **Save and stop** remains independent of background
staging. In the Windows launcher's deploy flow, these two per-region controls
stay available for Gaia and the Gateway during the build step unless the
region has a live operation. The safeguards for saves, handovers, and the
other deploy steps still apply.

**Automatic updates** (`update_when_empty`, group key, default `true`): the host
service does not wait for `auto_stage_minutes` or the idle minutes before sleep.
As soon as an awake region that saves is empty and has saved since its last
player, it checks for a permitted update (at most every
`update_check_minutes`, default 5) and stages it if it can advance; the region does
not fall asleep while that build runs, and is handed over to it (`handover`)
as soon as it is ready, if it is still empty and saved. An unattended update is
never a plain restart: the handover backs up the save, the new build loads it
beside the running world, and only a successful load takes the port. A save the
new code cannot read (an unknown durable timer, say) fails that load and the old
world plays on; that build is not tried again unattended, and a refused handover
(low memory) waits for the next check rather than restarting. The host checks
for players again after the standby boots and defers if anyone has joined; this
status check is not atomic with the subsequent save request. A failed build leaves the world
running (and is not retried until the revision changes or a Build update runs).
Background builds also wait until the newest commit is `update_quiet_minutes` old
(group key, default 10 for a group that saves and 0 otherwise; 0 turns the wait off),
so a run of merges costs one round of compiles. Only the region that follows the
group revision (the gateway) waits; the others build what it runs. A build a person
asks for and the daily maintenance do not wait.
They also wait while less than `cold_start_min_free_mb` of memory is free (on Windows,
physical memory or commit limit, whichever has less left).

A region that saves also updates with players online. Once its build has run for
`occupied_update_minutes` (group key, default 120; 0 updates it only when empty), the
host builds the update beside it and hands over: players get the usual warning
(`shutdown_warning_seconds`), are saved with the world and reconnect to the new one.
A group whose warning is 0 never does this. The daily maintenance slot, a build that
already failed to take over, an ocean's wait for its coasts and **Automatic updates**
switched off hold it back like any other unattended update.

Worlds that restart in place instead of handing over (the gateway, the tutorial, the
barracks, Outbreak, the hotel, round servers, Pocket Stronghold, Kepler Station) follow
the same rule: with players online the host builds the update beside the world, has it
count down for them (`planned_notice`), then restarts it, which disconnects them for up
to about a minute. A round server restarts only between two rounds (status `gamestate`),
after 20 seconds. An admin's **Cancel Planned Restart** keeps that build waiting until
the world is empty or the daily maintenance. A world built before it could count down
waits until it is empty. A fortress saves, stops and starts; its lobby is still updated
by hand.

An ocean can stage a build once the mainland has reached it. It only installs a different revision
after every awake or asleep configured surface land bordering that ocean in the world-links table
has a verified active build containing that revision (including islands inside
the ocean). A cold or stopped land does not hold the ocean back, because it is
brought current before it next runs. Other oceans, the gateway and unconfigured lands do not count. A
source checkout or staged artifact is not an installed build. A blocked ocean
keeps its current build, including when it wakes or recovers after a stop;
ordinary land updates do not wait on oceans. Daily maintenance does not wait for
the coasts: it takes the Atlantic Ocean straight after the mainland and brings
every coast to the same commit in the same run. Until a coast has had its turn,
the travel check refuses a crossing to it from a newer build.

Asleep regions are staged the same way. A cold region is not: it has no players
next door, so its update is built when it next starts, or by the daily maintenance.
A cold ocean is still staged, because its start keeps the build it has. The mainland keeps its old
build while asleep or cold and automatically starts that recorded build on a
wake or watchdog recovery; it takes an update only after an awake, empty and
saved standby handover. An older mainland build without handover support defers
automatic updates until an operator updates it manually. A nonpersistent
mainland likewise defers, because it has no save for the standby to validate.
If the recorded mainland build is missing or changed, automatic recovery is
refused for manual investigation. A rejected handover revision stays rejected
across recovery; an explicit handover retry or a different revision can proceed.
Non-mainland cold regions take the build at their next start. It
never wipes a world. The key is read at each
check, so the launcher's **Automatic updates** switch applies without a setup;
turning it on also sets `fetch: origin` and `revision: origin/master` for a
group that does not fetch, since otherwise new commits only appear once the
source checkout is pulled.

The same key updates a group that does not save (`persistent: false`, the TDM
pair) between rounds. The battle world takes the update with its next map: when
its round ends, `battle_mapswap.py` fetches and, if the group revision has moved
past the world's, builds the voted map (or, after a round with no vote, its
current map: `battle_mapswap.py --update`) at that revision, moves the region's
worktree onto it and puts the build in the live slot, so the reboot that ends
the round starts the new code. A fetch or build that fails falls back to the map
alone at the old revision, and that revision is not tried again
(`data/shard-host/round-update.json`). The barracks (or any other region of such
a group) has no save to load, so it stages the update beside itself and restarts
onto it, once it is empty or after a countdown (above). It does so only after the battle has taken an
update at the end of a round (the battle's worktree is ahead of its build), so it
restarts at most once a round rather than on every merge, and never while the
battle is between rounds (its `rotation.json` reads `building`), when its players
are on their way back. Such a group is never handed over: a world in pregame
reports no round yet, which otherwise reads as saving.

### Updating the regions that are not running

`update-offline [--region ID]` brings every region that is not running up to the
permitted update target, so it is ready when it next starts, and never touches a
running region (it is not stopped, woken, staged or restarted). Each stopped or
cold region is staged as above (taking its turn at the compile slot, at low
priority) with an `install-after-stage` marker in `data/shard-host`; when its
stage is ready the stage worker runs `update`, which copies the build in. A
region that started while it built is left on its old build (`stage.json`
`install` says so) and gets the new one at its next empty restart. An asleep
region is staged the same way while it keeps sleeping (a join still thaws it at
once); when the build is ready it is stopped (it saved before it froze), its port
is let go and `update` copies the build in, so it starts on it at its next wake.
This does not need the host service. A region with an action running or an interrupted fresh-world
archive is skipped. It answers `{"accepted": {id: {"state": "stopped" | "cold" |
"asleep", ...}}, "skipped": {id: reason}}`. `update` of an asleep region does the same
instead of waking it: with a ready staged build it installs at once, otherwise it
answers `{"action": "stage", "state": "asleep"}` and installs once built. `update-offline.bat` pulls the source
checkout first, and the launcher's **Update offline regions** button runs it.

## Handover: updating a running region without downtime

`handover [--region ID]` moves a running region onto its ready staged build
without stopping it for the load:

1. The staged `region.dmb`/`region.rsc` are copied into the region's spare build
   slot (`region.dmb` or `region.b.dmb`; `data/shard-host/build.json` names the
   live one in `file`) and started as a **standby world** on a loopback port
   (`standby_port`; by default the region's port + 10, or the next port above
   it that no region, transfer agent, relay or doorman of the group uses) with
   `-params standby=PORT` (its own port, so a world that took over and later
   reboots on the region's port comes back as the region, not as a standby).
   It boots the map and lighting (about 3 minutes for Gaia) and then waits; it
   is hidden from the hub, refuses joins and never saves. While it waits it
   does load work ahead (`code/modules/persistence/standby_prepare.dm`): it
   deletes the boot map's mobs and objects and turns each turf into the type the
   last completed save recorded (`map_saves/validated.json`, read at boot), so the
   load only changes turfs that changed since then. `standby_load` stops it first.
2. The running world saves, freezing each level only while it is captured
   (players there can look and chat but not move or act; crossing between levels
   is blocked for the whole save). Play on a level after its capture is
   end-of-round activity that does not carry over, and players are warned. It then
   publishes
   its restart intent (lifecycle action `handover_save`).
3. The standby loads that save (`standby_load`) while `map_saves` is backed up
   beside it, as a stop would (both only read the save; the switch waits for the
   copy, and a failed copy rolls back). Its preflight and load are the
   validation of both the save and the new build; while it loads, the old world
   is still up. A land of one level whose two builds both can does steps 2 and 3
   at once: see [Loading while the old world saves](#loading-while-the-old-world-saves).
4. The old world is released (`handover_release`): it reboots out (DreamDaemon
   exits with `-close`), and once its port is free the standby opens the
   region's port too (`standby_open`, `world.OpenPort`). Players' clients
   reconnect to the same address within seconds and find their characters as
   after any restart. The region's worktree is checked out at the new revision
   and `build.json` records the live slot.

Automatic handovers additionally require the running world's
`handover_empty_guard` capability, and start only once a region is empty and
saved. Players who join after that do not stop the handover (Val, 2026-12-08):
anyone on when the save starts gets the usual players' warning and is saved with
the world; anyone who connects while the world is moving is held still (look and
chat only) until the release, so nothing they do is lost, and then reconnects to
the new world with everyone else. A world that stops being ready (busy, restarted
or no longer advertising the capability) before the save still defers the update
for a later retry. Hosts from before 2026-12-09 sent `only_if_empty`; worlds
still accept the field but no longer refuse or cancel for arriving players.
Manual handovers behave the same way.

### Loading while the old world saves

When both worlds report `live_handover` in their status (one level, the stream
save helper present and new enough), the host sends `handover_save` and
`standby_load` with `live=1`, one right after the other. The old world saves to
disk as always, and after each finished part of its level its save helper lists
that part in `map_saves/1.stream.sav.live`. The standby follows that file and
restores each part as it comes (`code/modules/persistence/stream/live_handoff.dm`).
When the save is complete the host checks it as before and sends
`standby_finish`; only then does the standby check the finished files, load
whatever it does not have yet, and report ready. So:

- the switch still waits for a complete, checked and backed-up save on disk;
- an old world that dies or fails while saving leaves the standby closed, and
  the last completed save is the one that counts, as in any failed save;
- a standby that turns the live load down, fails or dies costs only time: the
  host loads the finished save the ordinary way, in a fresh standby if the first
  had begun, and notes the reason in the state as `live_load_warning`.

An unplayed world whose last save is moved as it is has nothing to follow, so it
uses the ordinary load. `tests/live_handoff/run.py` runs it between two real worlds.

A failure before step 4 (the standby does not boot, the save fails, the load is
rejected or times out after `load_timeout_seconds`, default 1800) stops the
standby and cancels the freeze (`handover_cancel`); the old world carries on and
the staged build stays ready for another try. A frozen world whose host never
comes back releases itself after an hour. Regions take turns
(`<root>/.staging/handover.lock`) because the machine must hold both worlds:
`handover` is refused while less than `cold_start_min_free_mb` of memory or
`min_free_disk_mb` of disk is free (a full disk once failed a Gaia handover midway), while
the region is asleep, cold or stopped (those get the staged build on their next
wake or start), or when it already runs the staged revision. The standby logs to
`logs/world.standby.log` until the region's next plain start. `status` shows the
live slot under `build` and, during a handover, the standby port under `standby`.
`deploy.bat` ([Windows](../windows/host/README.md#deploying-a-new-master)) runs
pull, stage and handover in one go.

A running world built before handovers existed cannot freeze and save for a
standby (its lifecycle status has no `handover` field); `handover` then saves,
stops, installs and starts it under the same action, so the first update onto a
build that can hand over is still one `deploy.bat`.

To rehearse a handover without a live region, point a group config at a spare
root and loopback ports (one region with `standby_port`, `public: false`), run
`setup`, `update --region ID`, `start --region ID`, then after a commit `stage
--region ID` and `handover --region ID`, and follow
`data/shard-host/operation.json` phases (`copying the staged build`, `booting the standby`, `saving`,
`backing up`, `loading the standby`, `switching`, `checking out`, `handed over`,
`done`). Rehearsed on Linux 516.1688 with the Rail Yard map: standby boot 4 s,
frozen save about 60 s, standby load about 55 s, switch a few seconds. The first
live test belongs on Rail Yard.

Engine notes behind the switch: `world.OpenPort(port)` closes the world's own
port before binding the new one and fails while another process still holds
it, so the host waits for the old port to close (and kills a world that keeps
it past two minutes) and the standby reopens its own port when the bind fails;
Linux DreamDaemon has no `-close`, so a released world leaves with `del(world)`
there instead of rebooting out.

## Save validator: faster starts after a crash

A start skips the per-entry walk of its save when `map_saves/validated.json`
vouches for those files on the running build. Handover and ordinary saves
leave only a structural record (or none), so without help the next start after
a crash, a power loss or a restart without new code walks every saved entry
(Gaia: about 2.5 minutes).

The host service (`supervise`, every half minute) fills that gap. When a
region has a completed save with no full record and no pending restart
intent, it copies the save and the region's build files (the dmb slots, the
live `.rsc`, the savestream shim and helper, `config/` without its tokens) into
`<root>/.validator/<region>` and boots DreamDaemon there with
`-params validate_save=1` (`code/modules/persistence/save_validator.dm`). That
world never opens the round, hub entry, scheduler or any link, refuses every
Topic, runs the full check at the save's height, writes the record and ends.
The supervisor copies the record into the region only while the region's own
files still match its checksums, so a newer save just leaves it unused.

One validator runs at a time for the whole group, never during a handover or
an action, and only with `save_validator_min_free_mb` (default 2560) of free
memory. A failed check is reported once in `supervise`'s result and waits for
the next save; a validator still running after an hour is ended. Set
`"save_validator": false` in the group config to turn it off. A Gaia check
needs about 1 GB for a few minutes. The state is in `<root>/.validator/state.json`.

## Shared compile checkout

Add `"compile_source_region": "<region id>"` to share one compile checkout.
For Persistence it must be the mainland; for TDM it must be the Barracks.
In a group with a Gateway every region compiles the Gateway's installed build
in that checkout (**Gateway version authority** above). This changes where the existing launcher/CLI build actions compile, not how
they start a server or how they save a region. See the
[operator migration and rollback plan](../../docs/shared-region-compiles.md).

Add `"shared_build": true` as well and a saving group compiles once per
revision for all its lands: one build holds every land's map, and each world
lays the land its config names (`REGION_MAP`) as it starts. Regions that need
a build of their own still get one. See
[one build for every land](../../docs/shared-region-compiles.md#one-build-for-every-land).

## Player help ("Ask for help")

With a `player_help` key, the host service (`gaia_host.py serve`) runs one
shared Python service for this group, answering in every region:

```json
"player_help": {"config": "D:/GitHub/Civ13/data/player-help-config.json"}
```

`config` names one private config for the group; a relative path is resolved
next to the group JSON. An older `regions` list is ignored: every region of the
group gets help, and so do the Civ13 servers beside it (Sol Zero, Outbreak, Deep Crew, the station).
Beside `regions.json` it writes `games.json`, the checkouts whose wikis answer questions about Pocket
Stronghold and Kepler Station; `"games": {"ps13": "<absolute path>"}` in `player_help` names one outright
([how they are used](../../docs/player-help.md#the-new-modes-and-the-other-games)).
With a Magic card game beside the group it also writes `cards.json`, the folder where that server asks for help
with decks ([decks for the card game](../../docs/player-help.md#decks-for-the-card-game)). The service watches each region's private `SQL/player-help`
folder independently. Requests, replies, limits,
heartbeats, and knowledge for different game builds stay separate; identical
knowledge indexes can share memory. `workers` limits total concurrent model
requests for the group; ready regions take turns. If a question cannot start
within about 30 seconds, it returns a busy message instead of using a model
slot too late to deliver the answer. Do not point different game
worlds at the same spool or share it between Persistence and TDM.

Update the source checkout used by the host service to pick up these scripts.
The running service reads the region list (`player-help/regions.json`) every
second, so it starts answering in every region once the host service has
rewritten that list; game worlds do not need a rebuild or restart. An older
standalone worker keeps its spool lock; **Restart** in the launcher (or
`help-restart`) ends it once its answers finish.

- `help-status` reports the one service: `running`, `pid`, `starting` (still
  loading), `regions`, `answering` (regions it is answering in), the freshest
  `heartbeat_age_seconds`, `other_workers` (regions held by an older standalone
  worker) and its `log`, `player-help/shared/worker.log` under the group
  directory. `regions` lists each region's spool for detail.
- `help-stop` stops admitting new questions, lets answers in progress finish,
  and keeps the service stopped until `help-start`. A stop that times out
  reports what is still draining rather than killing the service.
- `help-start` clears the stop and starts the service.
- `help-restart` stops, waits for the service to exit, then starts it again.
  If it is still draining it stays stopped and says so.

These actions act on the whole group and refuse `--region`. The launcher's
**Player help** tab exposes the same controls. Individual game directories can
still run a standalone bridge when not managed by a group, but do not run two
workers against one spool.

## Fresh world (unlinked regions)

The launcher offers a recoverable, exact-region-confirmed fresh-world action for
stopped unlinked regions. Connected transfers and separate extraction persistence
are refused there; the group fresh world archives them for every region. See [scope, recovery and coordinated-reset plan](../../docs/launcher-fresh-world.md).

## Chat translator

With `"chat_translator": {}` in the group config (optional `"port"` (55581), `"node"`, `"npm"`, `"edge"`
(msedge.exe) and `"profile"` (Edge's profile; default `<root>/chat-translator/edge-profile`)), the host
service keeps the Edge chat translator (`tools/edge-translator`) running for the whole group: it copies the
service into `<root>/chat-translator/app`, runs `npm ci --ignore-scripts` there when the lock file changes,
and restarts it if it exits. Every region's merged config gets `CHAT_TRANSLATE_URL http://127.0.0.1:<port>`
at its next update or `config-apply`, unless its config.local.txt sets or turns off that line.
`translator-status`, `translator-start` and `translator-stop` (kept stopped until start) back the launcher's
Translator tab.

## Civ13 inside Discord

With `"discord_activity": {"config": "<private config>"}` in the group config (optional `"node"`), the host
service keeps the page behind Civ13 inside Discord running for the whole group and gives the worlds its token.
When a standalone Hotel Delphine server (`hotel.json`, kind `HOTEL`) is enabled beside the group, the host service
passes `--hotel` and `--hotel-root` so the page serves it at `/hotel/` (`docs/hotel.md`). Legacy `discord_activity.hotel`
keys are ignored.
`discord-app-status`, `discord-app-start` and `discord-app-stop` (kept stopped until start) control it. See
`tools/discord_activity/README.md`.

## Diagnose and heal (self-healing manager)
`shard_group.py --config C diagnose [--region R]` prints one JSON (schema 1) with every finding:
each region's gaia_host diagnose (when that host has it), shard_group's own stage/slot findings, the mainland
version findings and stuck transfers (`tools/transfer_storage/agent.py stuck`). Each finding carries a
class (safe, bounded_retry, escalate), a heal id or null, and one operator step.
`heal --region R --finding ID` rechecks the guard itself and answers {ok, healed, refused?}:
- L5 stage.lock empty or matching no stage, older than 120 s, no stage worker: released. A running worker escalates.
- L6 compile.lock/handover.lock whose holder pid is gone (or was taken before the last boot): released. A
  handover.lock whose holder may still run, or any holder that cannot be checked, escalates.
- L7 install-after-stage marker without a stage.lock: removed.
- L9 git index.lock: cleared only while heal holds the compile slot and no process has that worktree as its
  working folder. Where that cannot be checked (Windows) it waits for the 30 min age rule.
- V7 failed stage record beside an intact build: cleared. Without an intact build it escalates.
- V1/V5/V8 (standby, mainland not ready or not answering, downstream waiting) are bounded_retry; V2/V6
  (unknown process on the port, live build differs from the record) escalate. Transfer rows (T*) are reported
  only; shard_group heals none of them. Heals that touch locks are refused when the state folder is not local (L10).
