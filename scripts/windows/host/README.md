# Windows host scripts

Double-click or command-line wrappers for running Civ13 worlds on Windows
through the [host service](../../gaia-host/README.md#one-host-service-for-gaia-and-region-groups)
and [region groups](../../shard-group/README.md). They only call
`gaia_host.py` and `shard_group.py`; Linux hosts use those scripts directly
(see `scripts/gaia-host/civ13-host.service.example`).

| Script | What it does |
| --- | --- |
| `status.bat [REGION]` | Each region's state (`awake`, `asleep`, `cold`, `stopped`) and last action. |
| `start.bat`, `stop.bat`, `restart.bat [REGION]` | Start; save and stop (with a verified backup); both. They run in the background, so follow them with `status.bat`. |
| `update.bat [REGION]` | Fetch, check out the group's revision and compile. Stop the regions first. |
| `deploy.bat [REGION ...]` | The whole update in one go: `git pull --ff-only --autostash` the source checkout, stage the build beside every running region (or only the ones named, such as `deploy.bat gaia`), and once every build is ready hand each running region over to it (the new build boots beside the old world, which saves while holding only the level being saved; the new one loads the save, then players reconnect to it), then restart the host service. Each step waits for the last and it stops at the first failure; no world is ever left stopped. See [deploying](#deploying-a-new-master). The launcher's **Save, update and restart** button runs it, for the ticked regions on the All regions row and the Updates tab, or from the One region row with only the chosen region ticked (the operator may tick more; the ticked regions are deployed). `deploy.bat skip-warning [REGION ...]` (the dialog's **Skip the players' countdown** box) saves and hands each region over at once, without the players' countdown, even with players online. |
| `update-offline.bat [REGION]` | Pull the source checkout, then update every region that is **not** running to its permitted build (Gaia's live revision for peer regions in persistence). Running regions are left alone (never stopped, woken or rebuilt). Stopped regions build it one at a time at low priority and install it; asleep regions build it and the host service installs it while they sleep. The launcher's **Update offline regions** button does the same. |
| `stage.bat [REGION]` | Pull the source checkout, then build the update beside the running regions. Each region installs it by itself the next time it is empty and saved (or asleep), so nobody is kicked. `status.bat` shows its progress under `stage`. |
| `force-stop.bat`, `force-restart.bat [REGION]` | For a world that hangs (a save that never finishes): end it at once **without saving**, or end it and start it again. The start loads the last completed save (an interrupted save is swapped for the copy in `map_backups`), and the BYOND lock files (`*.lk`) the dead world left in `map_saves` are removed so the start is not refused. The launcher's Force stop and Force restart buttons do the same. |
| `restart-host.bat` | Restart the `Civ13 Host` task so it loads changed host scripts or new regions. The worlds keep running. `restart-host.bat start` only starts it (nothing happens while it runs). |
| `freeze.bat`, `thaw.bat [REGION]` | Put an empty, saved region to sleep now, or wake it. The host service does this on its own. The launcher's One region row has Sleep now and Wake. |
| `setup.bat [REGION]` | Create or refresh each region's worktree and config. Safe to run again. With a region, adds or refreshes only that one while the others keep running. |
| `enrol.bat REGION` | Enrol a set-up region with the transfer agents and coordinator while they run. `setup.bat REGION` already does this; use it for a region added before it did. Safe to repeat. |
| `unlock.bat`, `force-unlock.bat [REGION]` | Check each region's save for BYOND lock files (`*.lk`, left when a world is killed) and remove them, then report whether the save loads. `unlock` refuses for a region that runs or has an action in progress; `force-unlock` skips that check, for a world whose process is gone but still looks alive. Removing a lock a live world holds can corrupt its save. The launcher's Clear lock files and Force clear lock files buttons do the same. |
| `config-apply.bat [REGION]` | Write the overlays and each region's merged `config.local.txt` into the regions without a compile. Running worlds use the new config from their next restart. See [host config settings](../../shard-group/README.md#host-config-settings). |
| `epoch.bat EPOCH` | Advance the whole group to an epoch (`epoch.bat 2026`, or its number 0-9) while the worlds run. The mainland takes it first (it must be awake), then every running region; a region asleep or stopped follows the mainland when it next runs. Epochs only move forward. The launcher's Advance epoch button does the same. |
| `migrate-underground.bat REGION` | One-off: turn a stopped region's save over to the unformed underground level (Gaia, Desert, Jungle, Barren, Moon). Save and stop the region and run `update.bat` first. It backs the save up to the region's `data\shard-host\underground-migration\<time>`, migrates and validates a private copy, and swaps it in only when both succeed; then start the region. See docs/underground-level.md. |
| `migrate-storeys.bat REGION [dry]` | One-off: move what stands on a stopped region's upper building levels (the old open-air levels over the surface) down onto storeys of the surface: floors, walls, ladders, furniture, items and people. Save and stop the region and run `update.bat` first. With `dry` it migrates a private copy in memory and prints the counts, changing nothing. Without it, it backs the save up to the region's `data\shard-host\storey-migration\<time>`, migrates and validates a private copy, and swaps it in only when both succeed; then start the region. See docs/storey-migration.md. |
| `drop-upper-levels.bat REGION [dry]` | One-off, at a planned restart: remove a stopped region's upper building levels once storeys replace them. It runs the storey migration first, then moves the cave levels above the upper levels down and lowers the level count. Save and stop the region and run `update.bat` first. With `dry` it does it all on a private copy in memory and prints the report, changing nothing. Without it, it backs the save up to the region's `data\shard-host\level-drop\<time>`, works on a validated private copy and swaps it in only when both succeed; then start the region. See docs/storey-migration.md. |
| `migrate-caves.bat REGION [dry]` | One-off, once a land's caves go to rock storeys: move what is on a stopped region's cave levels (galleries, built walls and floors, furniture, items, people, ladders and tunnels) onto rock storeys of the surface. Save and stop the region and run `update.bat` first. With `dry` it migrates a private copy in memory and prints the counts, changing nothing. Without it, it backs the save up to the region's `data\shard-host\cave-migration\<time>`, migrates and validates a private copy, and swaps it in only when both succeed. See docs/rock-storeys.md. |
| `migrate-sea.bat REGION [dry]` | One-off, Gaia only, after `migrate-caves`: move what is on the sea layer (submarines, wrecks, seabed bases, cables, divers) onto the water storeys and close the layer. Same steps and `dry`; backups go to `data\shard-host\sea-migration\<time>`. See docs/rock-storeys.md. |
| `drop-underground-levels.bat REGION [dry]` | One-off, after `migrate-caves` (and on Gaia `migrate-sea`): remove the cave levels added over the map, turn a compiled cave level back to unformed rock nothing reaches, and stop making new cave levels. It refuses, naming what is left, while anything but rock is still down there. Same steps and `dry`; backups go to `data\shard-host\level-drop\<time>`. See docs/rock-storeys.md. |
| `ports.bat` | List every port of the group (game, transfer agent, standby, relay, doorman), who holds it, which ones to forward on the router, and any clash. Changes nothing. |
| `set-gate.bat REGION [apply]` | Make a region the front door (the world on the public port that players and the Discord Play button join and the bot watches). Without `apply` it prints the plan; with it, the two worlds are saved and stopped, swap ports and start again, and the bot link settings, the shared admins file and the bot profile follow. See [ports and the front door](../../shard-group/README.md#ports-and-the-front-door). |
| `set-port.bat REGION PORT [apply]` | Move one region's world to another game port, the same way. |
| `config-migrate.bat` | Once: turn each overlay's whole `config\config.txt` into a `config.local.txt` holding only the lines that differ from the repository, so master's new settings reach the host. The old file stays as `config.txt.migrated`. |
| `serve.bat` | Run the host service in this window, for testing. |
| `install-host-task.bat` | Register the host service as the `Civ13 Host` logon task and start it. Needs an administrator terminal. |
| `make-gaia-overlay.bat` | Copy live Gaia's local-only files (config with the webhook key, host.txt, Kestrel DLL and settings) into its overlay folder. |
| `retire-standalone-gaia.bat` | Disable the old doorman and Gaia tasks and save-and-stop standalone Gaia. |
| `adopt-gaia.bat` | Copy the stopped standalone Gaia's save, SQL and runtime data into the Gaia region. The originals are not touched. |

Every script reads `settings.bat` from this folder (copy `settings.example.bat`;
it is git-ignored). The update check for the launcher is
`py -3 scripts\shard-group\shard_group.py --config <group.json> check-update`.

## Moving live Gaia onto the host service

Gaia becomes the mainland region `gaia` of a live group on port 1714, run from
its own worktree under `D:\Civ13Regions`. `D:\GitHub\Civ13` stays on master and
is only the source the worktree is made from. Run each step from
`D:\GitHub\Civ13\scripts\windows\host` in a normal (not elevated) command prompt,
as the user who runs Gaia. Gaia is offline from step 4 until step 8.

1. **Settings.** Copy `settings.example.bat` to `settings.bat` and check the
   paths. Copy `group.example.json` to `D:\Civ13Regions\earth.json` and set
   `public_host` to the address players use. `save_minutes` is 0, so the
   group adds no autosaves during play.
2. **Overlay.** Run `make-gaia-overlay.bat`. Check that
   `D:\Civ13Regions\overlay\gaia\config\config.txt` has the webhook lines.
3. **Clean master.** The live config now lives in the overlay, so the local
   edits to it can go: `git checkout -- config/config.txt config/host.txt`
   (and `maps/nomads/nomads_europe.dmm` too, if that change was not on
   purpose), then `git pull --ff-only`. Gaia keeps running from its compiled build.
   From now on Gaia reads its config only from the region folder
   (`D:\Civ13Regions\earth\gaia\config`, refreshed from the overlay on every
   update), so `D:\GitHub\Civ13\config` going back to the repository's
   defaults (for example `host.txt` saying Tais) does not affect it. Change
   live settings in the overlay's `config\config.local.txt` (only the lines that
   differ from the repository; run `config-migrate.bat` once to turn an older
   whole `config.txt` into one), then run `config-apply.bat`. Editing the
   region's own copy is only a quick fix that the next update replaces.
4. **Stop standalone Gaia.** Run `retire-standalone-gaia.bat`, then follow it
   with the status command it prints until `phase` is `stopped` (a Gaia save
   takes about ten minutes).
5. **Build the region.** Run `setup.bat`, then build and start the mainland (for Earth: `update.bat gaia`, then `start.bat gaia`) before updating persistent peers. Run `status.bat`
   until the gaia region's phase is `compiled`.
6. **Move the save.** Run `adopt-gaia.bat`. It refuses unless standalone Gaia
   is stopped with a complete save, and it checks every copied save file.
7. **Start.** Run `start.bat` (it starts the BYOND pager if needed and waits
   for it to sign in, so tick "remember me" in the pager once), then run `status.bat`
   until gaia is `awake`. Join and check your character.
8. **Host service.** Run `install-host-task.bat` from an administrator
   terminal (Windows requires admin rights to register a logon task; the
   task itself still runs as you with normal rights). It replaces the old doorman
   on TCP 1713, so the router forward still works.
9. **Bot and launcher.** The bot reads Gaia's status files (`serverdata.txt`,
   `SQL/`) from the server's folder, so until this step it shows the old,
   stopped checkout. In the bot's `profile.json`, point the `test1714`
   server's `basedir` at `D:/Civ13Regions/earth/gaia` and its `gaia_host`
   config at `D:/Civ13Regions/earth/gaia/data/shard-host/host.json`, then
   restart the bot. In the launcher's `host.json`, point `control.config` at
   the same `host.json`. Start, Stop, Restart, Update and the update check then
   drive the Gaia region.

**Rollback.** Stop the region with `stop.bat`, re-enable the
`Civ13 Gaia On-Demand` and `Civ13 Gaia Doorman` tasks, and start Gaia the old
way. Its old save in `D:\GitHub\Civ13\map_saves` is untouched, but anything
played on the region since step 7 is only in the region's save
(`D:\Civ13Regions\earth\gaia\map_saves`). Copy that back first if you need it.

Adding regions later: add them to `earth.json` (with `transfer_port` on every
region for travel), run `setup.bat REGION` and `update.bat REGION`, then
`start.bat REGION` and `restart-host.bat`. Nothing else stops: setup enrols the
new region with the running transfer agents and coordinator at once, and the
running worlds get the new peer in their config and use it from their next restart.
The host service picks them up when restarted with `restart-host.bat`.

## Deploying a new master

Run `deploy.bat` from a normal command prompt, or press **Save, update and
restart** on the launcher's Updates or Host server tab and tick the regions to
update (all of them, or for example only Gaia). It pulls `D:\GitHub\Civ13`
first (its local edits are kept). In a persistent group, a selected mainland
is staged and handed over first. The other selected regions stage against
its running build once it confirms the handover. Deploying only peer regions
uses the already-running mainland build; it cannot advance the mainland.
Within each phase it stages the chosen builds beside the running worlds,
one region at a time at low priority, like `stage.bat`. A failed peer build
prevents further handovers; the mainland may already have updated. Each
running region with a ready build is then
handed over to its new build, one region at a time
([how it works](../../shard-group/README.md#handover-updating-a-running-region-without-downtime)):
the new build boots beside the old world on a loopback port, the old world
saves one level at a time (players are held only while their own level is
captured, then play on), the new world loads that save while the old one still
runs, and then the players reconnect to the new world within seconds. Play
after a level was saved is end-of-round activity and is not carried over (#3991). Regions
that are asleep, cold or stopped are left alone; the host service installs the
staged build when they wake or start. A region that already runs the latest
build is skipped. Finally the host service restarts so it also runs the new host
scripts. `wait_group.py` does the waiting; it only reads `status`.

**The first deploy of a region still on a build from before handovers** (its
lifecycle status has no `handover` field) cannot hand over: that world does not
know how to save for a standby. The same step then saves, stops,
installs the staged build and starts the region, so its players are kicked for
the save and the load, as a plain restart would. Every later deploy of that
region is a handover. `data/shard-host/build.json` in each region names the
revision it runs; a region on a build from before #3906 takes this path once.

**A world that will not save or a build that will not load** leaves that region
running on its old build: the standby is stopped, any level still held is released and
`deploy.bat` stops with exit code 1 and the region's error. Nothing is stopped
and nothing needs restoring; fix the cause and run `deploy.bat` again (the
staged builds are kept). The machine must hold both worlds during a handover
(the new Gaia peaks near 2 GB while it loads), so a region is refused while less
than `cold_start_min_free_mb` is free.


### Bring regions up to the mainland build

Use **Host → All regions → More → Match mainland build…** to update a persistent
group to the exact verified build its mainland is running, without pulling
latest first or restarting the mainland or Gateway. The launcher refuses a
match if a selected installed build is unknown, diverged, or newer. Region
builds are staged before players are warned; asleep and stopped regions are
updated without waking. The Host tab shows the pinned commit and progress.
The pin is released after the run; future automatic updates continue to use
the mainland's running build as their ceiling. To advance to the latest
configured commit, include the mainland in **Save, update and restart**,
or use **Run daily maintenance now**. If it is unavailable, other regions
keep their installed builds. Bulk updates and handovers include the Gateway, which restarts in place on its own port;
an explicitly requested Gateway update cannot go past the mainland either.
