# Single-file Windows launcher

Run `Civ13.exe --help` to list launcher and operator options without starting the
normal launcher flow. The launcher is optional for ordinary BYOND gameplay.

The launcher targets BYOND 516.1688. The stable feed identifies the currently
published launcher; this source declares its build version in version.json.
Publishing requires exact-head packaging/CI, independent review and the applicable
acceptance checks. No HTTPS server directory or additional backend deployment is
required. See [SERVER-DISCOVERY.md](SERVER-DISCOVERY.md).
One successful status query alone does not establish prejoin or gameplay acceptance.

Opening `Civ13.exe` shows the launcher window. Its header shows launcher and BYOND
status with **BYOND sign in** (or **Set up BYOND** when setup is still needed). The
**Play** tab lists Civ13.com or ValZarGaming.com servers with Refresh and Join; a
deferred join becomes **Recheck and join** after the displayed wait. Community links
sit along the bottom beside links to the launcher data folder and read-only server
management, and the launcher log shows update and BYOND messages. A
**Host server** tab appears only when `host.json` enables local hosting.
Select **Dark mode** in the header to change the launcher skin immediately.
The launcher remembers the choice in its data folder (`appearance.txt`).
The standard skin is the default; Windows High Contrast takes precedence.
The skin does not affect BYOND, the game, or any hosted server.
`Civ13.exe --console`, or redirected input, keeps the numbered text menu described
below. Build.ps1 publishes the window build with `-p:Civ13Gui=true`; other projects
reference the plain `net8.0` build, so their offline restores need no desktop packs.

For native play, open `Civ13.exe`, sign into BYOND Pager with your own account,
then choose **Civ13.com servers** or **ValZarGaming.com servers**. The launcher
queries that hostname's explicitly configured candidate game ports, 1714 and 1715,
using BYOND status. Only responding valid game services are selectable. The menu
shows player counts (including zero), map, mode and round information where
available; unavailable metadata is labeled rather than invented. An unreachable
or invalid service does not become a zero-player server. Refresh/Back are available.
Before joining, DNS is checked again. A successful response from this launcher
process can be reused for at most 60 seconds, including monotonic time, so joining
does not send a duplicate rate-limited status request. The exact responding IP
must still be in the complete safe DNS answer set. DreamSeeker connects to that
verified literal and configured port. Status reuse cannot detect a round change
within its short freshness window. Public port overrides and
arbitrary scans are rejected. BYOND 516.1688 prerequisite verification/installation
remains unchanged.

Public status checks share conservative request spacing across launcher instances
for this Windows account. A check can be deferred for up to 137 seconds after a
request. Fresh history is checked immediately, and restarting keeps the actual
remaining cooldown instead of adding another startup wait. During cooldown the
menu displays cached results, their age and the remaining wait. A cached success
is last verified status, not a claim that the server is still online; cached
failures and checks with no result are distinguished. Persisted cache entries expire after
ten minutes and never contain a connection/launch token. The join proof is
process-local and keeps its original timestamp; cached display data after restart
requires one eligible status request. J then joins directly after a successful
check, without a new refresh/discovery cycle. Existing 1.0.5 history
has no cache or monotonic timestamp, so its affected endpoint retains one
conservative 133-second migration wait until a new reservation is recorded.
The menu stays responsive. For a
deferred join, press **J** after the displayed wait for its eligible check, or
**B** to cancel.
No countdown silently sends a request or launches a game. Refresh uses the same
limiter. Local timing-state problems are reported as paused checks, not an offline
game. Timing state lives in `%LOCALAPPDATA%/Civ13/status-requests`, independent of
`--root`; do not delete it to bypass spacing. Waiting cannot clear an existing
server ban or prove server game time advanced during lag. Known blocked sources
must wait for owner-coordinated normal eligibility before further public checks.

## Isolated operator verification

The pending isolated DreamDaemon test path accepts
`Civ13.exe --root D:\isolated\launcher --local-dreamdaemon D:\isolated\host.json`.
It reads and checks the host receipt before updater, client setup or menu work.
The receipt has schema 1, `port`, `pid`, `startTimeUtcTicks`, absolute `daemon`
and `world` paths, `worldSha256`, 40-character `sourceCommit` and `map`.
The trusted host owner supplies it after starting the isolated host. The launcher
checks the live PID/start time, executable path and the embedded requirement's exact 516.1688 PE version, and world
hash, then constructs only `byond://127.0.0.1:<port>` for the verified installed
Dream Seeker. This operator-configured test path is not automatic engine detection.
Source/map labels belong to the trusted host receipt; they are not inferred from
the game binary. The hash checks the current file on disk, not the loaded world;
the receipt's port does not prove TCP ownership by that PID. Before actual host
acceptance, the host owner must establish receipt provenance, the original frozen
world hash, immutable staging and process/port ownership. Receipts must identify the real serving process rather than a GUI parent.
Normal public Play continues to enforce the fresh DNS policy.
Local receipts accept the official BYOND `DreamDaemon.exe` and console `dd.exe`
hosts, with the same pinned version, process start, executable path and world
hash checks for both entry points.

Normal BYOND settings/cache are allowed under the current storage policy. The
launcher does not move accounts/cache or change preferences. `--root` can be any
absolute unlinked folder chosen with measured headroom; the prepared child uses
it for working directory and TEMP/TMP/TMPDIR. Normal launcher-owned update
files use that root, which is retained on update restart. This does not imply
third-party native client files stay there. The injectable strict-D source mode
still rejects unknown or C: user-data settings; it is not the normal CLI path.
Host admission requires the owner's genuine receipt, verified serving process
and sufficient output space, with monitoring and an owned-output cleanup plan.
Local compilation and 73 injected controls passed without accounts or game
processes. Actual dispatch remains pending runtime admission and a genuine host
receipt. The earlier 84 checks do not establish an actual DreamDaemon join.

`Civ13.exe` is a native .NET 8, Windows x64, self-contained console launcher.
Players need no .NET installation or companion scripts. Double-click the file
and select a server using the native player flow above. The
menu also offers numbered Website, Wiki, Discord and GitHub links, with their
full addresses visible. Enter 5, 6, 7 or 8 to open the selected resource in your
default browser. If opening fails, the launcher prints the address to copy.

The executable validates HTTPS Civ13 release URLs and mandatory SHA-256 hashes
and keeps its data under `%LOCALAPPDATA%/Civ13`. `launcher.lock` there keeps two
launchers from updating at once. The launcher needs no administrator access or
machine-wide installation.

Executable updates use `native-launcher-channel.json` on the dedicated
`native-launcher-updates` branch. Its schema is `{ "schema": 1, "version": "1.0.1",
"url": "https://github.com/Civ13/Civ13/releases/download/<immutable-tag>/Civ13.exe",
"sha256": "<64 hexadecimal characters>" }`. Publish an accepted immutable EXE,
verify its downloaded hash, then activate the feed through the release workflow.
No native channel activates merely by merging this PR. A missing/offline channel continues the current
launcher. Only newer semantic versions update; the candidate PE product version
must match its manifest. Never point this channel at an unaccepted candidate.

The launcher is moving to valzargaming/byond-server-manager. From 1.5.67 it reads
the channel on that repository's `native-launcher-updates` branch as well as this
one, trusts release URLs under either repository's `/releases/download/`, and
installs the newer valid release of the two. A missing or broken channel in either
home is skipped, so releases can move to the new repository once 1.5.67 is installed.

Startup reports the installed/latest versions and check/download/restart stage.
Transport resets and timeouts get at most five attempts, waiting 1, 2, 4 then 8
seconds between them (250 ms apart was too quick to outlast a reset during the
TLS handshake). The manifest has a 60-second total budget (six seconds per attempt).
Downloads retain a ten-minute total budget, including the body, with 20-second
response-header deadlines. Each retry starts from the original URL and a new
empty staged file; only the failed attempt's own file is removed. Certificate
validation/native authentication errors, HTTP rejections, untrusted redirects,
and checksum/version mismatches do not receive transport retries. TLS validation
and the release redirect allowlist remain enabled. Diagnostic failures report
only bounded exception classifications/codes, never signed URLs or raw messages.

The updater stages and verifies the EXE, starts a copied native helper, and exits.
The helper waits for the original process identity to exit, reacquires the update
lock, rechecks the hash/version, and uses same-volume atomic `File.Replace` beside
the original launcher. It preserves `Civ13.exe.previous` and restarts the launcher.
A read-only launch directory or timeout leaves the original file intact. A failed
update's staging stays for manual diagnosis until a later check finds no newer
release. That check deletes used `launcher-stage-*` folders and, when no other
launcher runs, the runtime files older versions unpacked under the data folder's
`.net`. Files in use, links and every other folder are left alone. Unsigned binary warnings are possible; this
build does not fabricate a signing identity.

Build with `Build.ps1 -Dotnet <verified SDK path>`. Run the offline production-code
tests with `dotnet run --project tests/Launcher.Tests.csproj -- <published-exe>`.
Tests cover successful mock updates, hashes/origins, concurrency,
version/downgrade controls, account retention and actual executable replacement.
`--version` and `--self-check` exercise the single-file entrypoint without
network, accounts or installation. Actual live update-channel delivery and real client sign-in/gameplay need separate acceptance.
The same tests also run on Linux (`dotnet run --project tests/Launcher.Tests.csproj`,
or `-- --hosting-only` for the hosting, process-safety and manager parts). Cases that
depend on Windows file sharing (request-lock contention) or C:/D: drive paths (local
DreamDaemon receipts) print SKIP there and run only on Windows.

## Local DreamDaemon hosting (operators)

An operator can host a server from the launcher by placing `host.json` in the
launcher root (`%LOCALAPPDATA%\Civ13`, or the `--root` folder). Without that file
the menu is unchanged. With it, `H: Host local DreamDaemon server` appears:

```json
{"schema": 1, "game_directory": "D:/GitHub/Civ13", "world": "civ13.dmb", "port": 1714,
 "bot": {"php": "C:/php/php.exe", "root": "D:/Civilizationbot-local/bot", "profile": "D:/Civilizationbot-local/profile.json"}}
```

`H` starts the verified BYOND `dd.exe` with `-trusted`, `-public` (always; the
hosted world is listed on the hub), `-close` and `-log logs/world.log` in `game_directory`, unless something already listens on
`port`. When `bot` is present it also starts the Civilizationbot portable supervisor
(`control.php start <profile>`) unless the bot's `http_port` from that profile is
already listening. `bot` is optional. Paths must be absolute and exist, and `world`
must be a compiled `.dmb` inside `game_directory`; an invalid file disables hosting
with a message.

An optional `"update": {"git": "C:/Program Files/Git/cmd/git.exe", "branch": "master"}`
updates the server before starting it: `git fetch origin <branch>`, then
`git merge --ff-only FETCH_HEAD` (local uncommitted edits are kept; a diverged
checkout stops), then `git submodule update --init --recursive` for the shared
code a game pins, then the verified BYOND `dm.exe -max_errors 0 <world>.dme`, which
must report `0 errors, 0 warnings`. Any failed step leaves DreamDaemon unstarted.
A server already listening on `port` is never updated, because it holds its `.dmb`.

An optional `"control": {"python": "C:/.../python.exe", "script": "D:/GitHub/Civ13/scripts/gaia-host/gaia_host.py", "config": "D:/private/gaia-host.json"}`
hands the server to Civ13's host control script, the same path the Discord bot
uses (see `scripts/gaia-host/README.md`). It replaces `update` (both together are
rejected). Start then runs the script's `start` (save checks, then the scheduled
task) instead of DreamDaemon directly, and the **Host server** tab adds **Save and
stop**, **Restart** and **Update** (each confirmed first except Update), an
**Open world log** link, and a status line (port, world ready, players, last action
and its phase) that refreshes every five seconds while an action runs. Only the
action name reaches the script. `tests/LocalHostingTests.cs` injects process
starts, update steps, control answers and port probes, so it launches nothing.

### A second server: the persistent station

All regions > More > **Station server…** sets up the persistent orbital station as a
server of its own beside the main world (`shard_group.py add-station`; what it is and
how it saves: `docs/persistent-station.md`). The host script says what it will
do; after a yes it writes the station's group config and makes its folder, and the
launcher restarts the host service. The station is left stopped: **Start** builds and
starts it. A host that never opens this has one server and sees no change.

With a station, a **Server** row above the buttons picks which server the tab shows.
Everything below it then acts on that one: the board, both button rows, Host settings,
Hub names, Daily maintenance, front door and ports, and **Save, update and restart** here
and on the Updates tab. The same row sums up the server that is not shown.
**Restart host service** restarts the one service that runs both; the worlds keep running.
The Civilizationbot, Player help, Translator and Transfer agents tabs and the phone panel stay with the
main world. The manager runs once per server, here and with `--manage`.

`host.json` does not change. The main group's config names the station's in `also_serve`,
and `LocalHosting.ServedGroups` reads it from there. `deploy.bat` gets the shown group in
`CIV13_GROUP_CONFIG` and always the region's id with it, so host scripts from before that
variable stop with "no region" instead of deploying the main world.

### Reading the Host server tab

The top of the tab is a status board with one row per region (or one row for a
single server). Each row answers three separate questions:

- **State**: a pill saying Running (green), Asleep (blue), Stopped (grey) or
  Working (amber, with what it is doing beside it, such as "update: compiling").
- **Build**: Up to date (green), "3 behind" (amber, from the last update check),
  Update built (blue, waiting to be handed over or installed), Building (amber),
  Build failed (red) or Not checked.
- **Problems**: a region that needs you gets a red edge and a second line in red
  saying what is wrong (a failed action, a failed update build, a watchdog that
  gave up, a running world without its travel agent, a world not answering as its
  region). Everything else (port, epoch, last action) is in quiet grey.

The band above the rows counts them, most urgent first ("2 problems", "1 working",
"3 out of date", "4 running"...), and shows when the status was last checked. Every
pill has a shape and a word as well as a colour. Click a row, or use Up and Down,
to choose the region the **Selected region** buttons act on. The board refreshes
every 30 seconds while the tab is open and every five seconds while an action
runs; action results are written to the launcher log under the tabs.

Buttons are locked per region. While one region starts, saves or updates, only
that region's **Selected region** buttons are greyed out (its **Force stop** in
More stays available for a world that hangs); choose another row and its buttons
work. **All regions** actions leave a busy region alone and say so in their
question, and Save, update and restart opens with busy regions unticked. Only a
running Save, update and restart, a host-service restart, Advance epoch or a
group fresh world lock every row until they finish.

Each button row shows the everyday actions; **More** holds the rarer ones and
everything forceful (force stop, lock files, fresh world). **Setup details** shows
the folders and scripts `host.json` configured. The Civilizationbot, Player help,
Translator, Transfer agents and Updates tabs use the same pills, and the Play tab
colours each server's status.

To review a change to these tabs without a host, make a pretend setup and draw it:

```
py -3 tests/render/host_fixture.py make D:\temp\launcher-fixture
publish\Civ13.exe --render-tabs D:\temp\launcher-fixture\launcher D:\temp\launcher-render
```

`--render-tabs` builds the window from that folder's `host.json`, asks its scripts
only for `status`, `check-update`, `help-status` and `transfer-agents-status`, and
writes one PNG per tab at 96 DPI. The fixture's scripts are stand-ins that print fixed answers covering every
state and refuse every other action. CI draws them on each launcher pull request and
uploads them with the executable. Add `--single` to `make` for a host without a
region group.

### Automatic fixes (the manager)

With a region group, the launcher runs a self-healing manager
(tools/server-management/Manager, compiled into the launcher; wiring in
ManagerWiring.cs). Every few seconds it asks `shard_group.py diagnose` what is
stuck, and for findings the host scripts themselves mark safe (a lock whose holder
is proven dead, a stale install marker, a server-build.json that disagrees with the
answering world, ...) it calls `heal --finding <id>`, which re-checks its own guard
and may refuse. Anything that could lose player data, double a character or stop a
world with players stays on the board as "The manager stopped at <id> and needs
you" with one next step and an Acknowledge button. The manager never deploys,
force-unlocks, kills, clears travel holds, matches the mainland, makes a fresh world
or touches credentials. Stuck transfers are resolved only through
`tools/transfer_storage/agent.py stuck` / `abort-stale`, which recheck the escrow state.
Records: `<state_dir>/manager/journal.jsonl` (one line per decision) and
`state.json`, where state_dir is the group config's `state_dir`, else its `root`;
commands from the window go to `<state_dir>/manager/commands/`.

Only one manager runs per group (`manager.lock`, released when its process ends).
The window hosts it unless a headless one already holds the lock, in which case the
window only shows its state. All regions > More > Pause/Resume automatic fixes
stops or restarts its actions; status checks continue.

Headless: `Civ13.exe --manage [--once] [--root <folder>]` uses that folder's
host.json (control.group). `--once` runs one check and exits, printing the
findings; without it the loop runs until Ctrl+C. Exit 2: no group configured;
exit 3: another manager already runs.

### One region and group status

With `control.group` set, the Host server tab has two rows of group buttons under
the board. **All
regions** runs each action for the whole group; its **Update offline regions**
(`shard_group.py update-offline`) brings every region that is not running to the
latest master so it is ready when it starts, and leaves running regions alone. **Selected region** has a region list, kept in step with the row chosen on the board (each with its game and travel port; the
list re-reads the group config whenever it opens) and the same `shard_group.py`
actions with `--region`: Start, Save and stop, Restart, Update, **Build update**,
**Save, update and restart** (the handover deploy, `deploy.bat REGION`: its dialog
starts with only that region ticked and deploys whatever is ticked when confirmed;
it builds the latest master beside the running world and moves players across once
the new world has loaded the save. A region still on a build from before handovers
is saved, stopped and started instead, once, so its players are kicked that time.
Restart always kicks them while it saves, stops and starts, and its confirmation
says so),
**Sleep now** and **Wake** (freeze or thaw an empty, saved world), **Apply host
settings** (`config-apply`), **Set up** (create or refresh the region's worktree and
config and enrol it with the running travel agents; refused while it runs, so a new
region is added without stopping the others), the forced actions, the lock-file
cleanups and **Open its world log**. Each is confirmed first. A third row holds
**Check status** and **Setup details**. It is captioned **This host** when the
server `host.json` names is one of the group's regions (matched by port): that
server is then run only through the region rows, and its own Start server button
and More menu are not offered. If it is not one of the regions the row is **This
server**, with those buttons and its own card on the board. The status line lists,
per region, its port, what an expedition slot holds (a land across the sea, or a mine
with its flavor, depths and the land it hangs from), a staged update and its phase, a handover's new build and
port, what the watchdog did (restarts, gave up, could not start it), a travel agent
that is down and a world that does not answer as that region, and whether the
travel coordinator runs.

### Advance epoch

The All regions row's **Advance epoch** moves the whole group to a chosen epoch
with no restart (`shard_group.py epoch --epoch N`). The mainland's world takes it
first through its lifecycle Topic (`set_epoch`) and must be awake; then every
running region does. A region asleep or stopped follows the mainland by itself
when it next runs. Epochs only move forward, and a world refuses while it saves.
The group status line shows each running region's epoch.
For a TDM group (Barracks and battle regions) it also shows what the battle is
doing: forming, in progress, over (map vote), sending players back, or building
the next map (`battle_phase` in `shard_group.py status`).

### Fresh world (all regions)

The All regions row's **Fresh world (all regions)…** resets a linked region
group at once (`shard_group.py group-fresh-world`). Save and stop every region
first, then type the group id from the group config to confirm. It archives every
region's world saves and travel store plus the coordinator store, then starts
every region fresh; see `docs/launcher-fresh-world.md`.

### Host settings

With `control.group` set, the Host server tab's group row adds **Host settings**.
It edits the host's own files in the group config's overlay folders: the group's
`overlay` (shared by every region) and each region's. Those folders are outside the
Civ13 checkout, so a pull or update never replaces them. Each folder offers
`config/config.local.txt` (only the lines this host changes in the repository's
`config/config.txt`; see `scripts/shard-group/README.md`, "Host config settings"),
`config/host.txt`, and the other `.txt` and `.json` files already in its `config`
folder. Files setup writes and kept copies are not offered. **Save** checks the
text (setting lines, valid JSON) and keeps the old version as `<name>.previous`.
**Save and apply** also runs `shard_group.py config-apply` for that folder's
regions, so they get the change without a rebuild; a running world uses it from
its next restart. **Bug report GitHub token...** asks for a fine-grained GitHub
token (Issues: Read and write) and puts `BUG_REPORT_GITHUB_TOKEN` into the shown
folder's `config.local.txt`, replacing an older token line; the editor shows that line as
`BUG_REPORT_GITHUB_TOKEN (hidden)` and saving keeps the real value. Save and apply then sends
it to the regions. The game reads the token only when an admin approves an in-game bug
report, so a running world uses it at once. **Screenshot token...** does the same for
`BUG_REPORT_SCREENSHOT_TOKEN`, a second fine-grained token with Contents: Read and write on
only the public repository named in `BUG_REPORT_SCREENSHOT_REPO`; with both set, a screenshot an
admin attaches to an approved report is uploaded there and shown on the issue. It is hidden the same way. `HostSettings.cs` holds the file rules and is covered by
`tests/LocalHostingTests.cs`.

**Hub names** (next to Host settings) sets the name each world shows in bold on the
BYOND hub and in the game window's title, the `SERVER_NAME` setting. It has one box for
the shared overlay (when the group config names one) and one per region overlay, and
shows each region's current name from its merged `config/config.txt`. It changes only
the `SERVER_NAME` line of that overlay's `config.local.txt`; an empty box removes the
line, so the region follows the shared name, then the repository's ("Civilization 13").
Quotes, backslashes and `< >` are refused. **Name each region after itself** fills every
region box with "<shared name> - <region>". **Save and apply to every region** saves the
changed names and runs `config-apply` for the group; a running world shows its new name
from its next restart or handover.

### Civilizationbot tab and Updates

When `bot` is present the window adds a **Civilizationbot** tab. It drives the
bot through its own `scripts/windows/control.php`: **Start**, **Stop**, **Restart**
and **Update**, a status line from `control.php status` (falling back to the bot's
`http_port` for a bot checkout without that command), a live view of the bot's
output and error logs, an **Open log folder** link, and **Clear old stop request**
when a stop marker left by an exited bot blocks starting it. The window starts the
supervisor itself, including when **Start server** brings the bot up, and closing
the window first runs `control.php stop` and waits up to 90 seconds. A Windows job
object with kill-on-close ends a launcher-started bot if the launcher exits any
other way. A bot started outside the launcher is shown but left running on close.
The console `H` option still starts the bot detached.

**Repair and update** fixes anything the bot's default-branch source check refuses
for (local edits, a modified `composer.lock`, another branch or a detached HEAD,
local commits) with git directly, so it also works on bot checkouts too old to
repair themselves: local edits and untracked files go to a stash named
`Civ13 launcher repair <UTC time>`, local commits stay on a
`civilizationbot-backup-<UTC time>` branch, the folder is set to a clean `main`
equal to `origin/main`, a local `composer.lock` is put back when upstream did not
change it, and the bot is started again. When **Update** or **Start** is refused
by the source check the window offers it at once. Nothing is deleted.
`tests/BotRepairTests.cs` runs it against real temporary Git repositories.

**Start Civilizationbot if it is not already running** (the "When the launcher opens"
tick box) makes the window start the bot as it opens, the same way as **Start**, when
`control.php status` answers that it is not running and no stop request is waiting. A bot
that is already running, here or elsewhere, is left alone, and nothing starts when the
status cannot be read. The choice is kept in `bot-autostart.json` in the launcher data
folder and is off when that file is missing; `Civ13.exe --bot auto-start [on|off]` shows or
sets it without the window. A bot started this way still stops when the window closes.

The same actions run without the window as `Civ13.exe --bot status|check-update|start|stop|restart|update|repair`
(add `--root <folder>` for another launcher data folder). `start` asks Windows to create the supervisor
(CIM `Win32_Process.Create`), so the bot keeps running after the command exits and outside any job object
of the caller; it waits up to 30 seconds for `control.php status` to report it running. `stop` waits up to
90 seconds for it to save and close, and `restart` starts again only after the stop finished.
`tests/BotCommandTests.cs` covers the parsing and each action's control.php sequence with a scripted fake.

### View pictures for the bot

With a region group in `host.json`, the window (and `Civ13.exe --web-panel` in a console) also runs a
small picture service for Civilizationbot's Discord view: the bot fetches a character's 15x15 view from
the world (`discord_view`) and the launcher draws it as a PNG. It listens only on `127.0.0.1` at a port
the system picks and writes `launcher-render.json` (`schema`, `port`, `token`) into the group root, next
to the agent token files; the file is removed when the launcher closes. Every request needs that token
as `Authorization: Bearer`, a `Host` of `127.0.0.1:<port>` and no `Origin`; `GET /status` answers
`{"ok":true,"node":...}` and `POST /render` takes the dump (at most 8 MB) and answers `image/png` or
`{"error":...}`. One view is drawn at a time with three waiting; more get 503.

Drawing needs Node.js 22 or newer (on `PATH` or in `Program Files\nodejs`). The renderer is
byond-devtools' `ingame --dump`, pinned in `ViewRender/ViewRenderer.cs` to a commit and a SHA-256 over its
`src/` files and `package.json`: the launcher downloads that commit's source once into
`byond-devtools\<commit>` in the launcher data folder, keeps only those files, and refuses it unless the
hash matches. Icons are read from the game folder in `host.json`. To move the pin, change the commit and
the hash together. `tests/ViewRenderTests.cs` covers it with a fake node.

### Player help tab

When `control.group` is set the window adds a **Player help** tab for the
group's one "Ask for help" service, a single process that answers in every
region and that the host service keeps running (the group config's
`player_help`; see `scripts/shard-group/README.md`). It shows
`shard_group.py help-status` every 5 seconds while open: the service's PID, how
many regions it answers in, whether its heartbeat is fresh, and whether it was
stopped on request. **Start** runs `help-start`, **Stop** runs `help-stop` (it
finishes the answers in progress, then stays stopped until **Start**) and
**Restart** runs `help-restart`. The log view below shows
`player-help/shared/worker.log`. The service belongs to the host service, so
closing the launcher leaves it running.
`tests/LocalHelpTests.cs` covers the argv and answer parsing.

### Transfer agents tab

When `control.group` is set the window adds a **Transfer agents** tab for the
group's per-region travel agents (`tools/transfer_storage/agent.py`; see
`scripts/shard-group/README.md`). It shows `shard_group.py
transfer-agents-status` every 5 seconds while open: one row per region with a
transfer port, its state (running, starting, not answering, needs restart,
stopped on request or not running), port, PID, active/waiting/journal counts,
and any rollback hold or error the agent answers with. The log view below tails
`<state_dir>/agent.log` for the selected region. **Start** runs
`transfer-agent-start`, **Stop** confirms then runs `transfer-agent-stop` (it
writes `agent.stopped`, which the host service honours until **Start**, and ends
only verified Python listener processes; travel to and from that region waits
meanwhile), and **Restart** confirms then runs `transfer-agent-restart`.
**Clear travel hold** runs `clear-travel-hold --apply` for a selected rollback
hold, backing up the travel store first and reminding the operator to restart
the region. The agents belong to the host service, so closing the launcher
leaves them running. `tests/LocalTransferAgentsTests.cs` covers the argv, status
parsing and action messages.

An **Updates** tab appears with `control` or `bot`. It has one row each for the
server (`gaia_host.py check-update`) and the bot (`control.php check-update`).
With `control.group` set the server row is captioned **Regions**: it checks every
region (`shard_group.py check-update`) and its button is **Save, update and
restart**, the same handover deploy as the All regions row.
Both commands only fetch and print one JSON line with `current`, `available`,
`behind`, `can_update` and `reason`. The tab checks at startup, when opened and
every 30 minutes, and its title shows how many updates are waiting. **Update** is
enabled only when `can_update` is true: the server's runs its control `update`
(the server must be stopped first), and the bot's stops the bot, runs
`control.php update` (a fast-forward of a clean `main`) and starts it again.
`tests/LocalBotTests.cs` covers the argv, answer parsing and log tail without
starting anything.

## Discord activity

When the Discord desktop app is running, the GUI shows "In the launcher" and,
after a join, "Playing Civ13" with `MAP on host` and the elapsed time on the
player's Discord profile, then returns to "In the launcher" when DreamSeeker
exits. It writes to Discord's local RPC pipe (`\\.\pipe\discord-ipc-N`) with
only a public application ID: no Discord SDK, login, OAuth or token. The BYOND
key, character and location are never sent. The built-in ID is
VZGCivilizationBot's (`PresenceSettings.BuiltInApplicationId`), so Discord shows
that application's name; `discord.json` beside the launcher
(`{"application_id": "...", "show_activity": true}`) can override it. The footer's
**Show on Discord** box saves the player's choice there.
`tests/DiscordPresenceTests.cs` replaces the pipe with an in-memory stream.

The region and map follow the player. Every region behind a host's relay shares
one public port, so the joined world's name goes stale once the player travels.
When the joined world's status carries `launcher_presence` (Civ13
`code/modules/launcher_presence/`), the join link gets a fresh random
`civ13_presence` key that the game carries on every region link, and the
launcher asks that address every 30 seconds with `?civ13_presence=<sha1 of
"civ13-presence:" + key>` (`GamePresence.cs`). Discord then shows "Playing Civ13
on host" over "Region: Gaia - Map: ...". The answer names only the region and
map; a world without the flag never gets a key or an ask, and a world that
answers anything malformed is not asked again for that game.

### Presence and Join through the Social SDK (opt-in)

The footer's **Show Join button on Discord** box sets this up in one click
(`Social/CompanionInstaller.cs`). It downloads `civ13-social.zip` from this
launcher's own release (`launcher-v<version>`) and refuses it unless its SHA-256
matches the digest GitHub records for that asset. The zip may hold only the
companion's own files. It then installs them in `social\` beside `Civ13.exe`,
replacing any earlier copy whole, and sets `"sdk_presence": true`. Clearing the
box stops the companion, removes `social\` and sets it back to false. The
player's Discord sign-in, if any, is not in that folder and stays.

With `"sdk_presence": true` in `discord.json` and the companion installed in
`social\civ13-social-companion.exe` beside `Civ13.exe` (the box above, or unzip
the release's `civ13-social.zip` into a `social` folder, or build it with
`companion/Build-Companion.ps1 -SdkRoot <SDK folder>`), presence goes through the
Discord Social SDK in that child process instead (`Social/SdkPresence.cs`).
"Playing Civ13" then also shows the server's player count as a party with a
**Join** button. The join secret names only the catalog server
(`{"v":1,"target":"official-1714"}`, `JoinIntent.SecretFor`): never an address,
the BYOND key, a character or the Discord sign-in ticket. When a friend clicks
Join, their launcher receives that secret and runs the normal Refresh, select and
Join path for that server, so the usual verification and sign-in ticket apply.
It uses the Discord desktop app over RPC: no login, OAuth scope or token. If
the setting is off, the companion is missing, or it fails at any point, the
launcher uses the RPC pipe above for the rest of the session.

When the companion starts, it registers the launcher beside it with Discord
(`RegisterLaunchCommand`: `"<folder>\Civ13.exe" --from-discord`, where
`<folder>` holds `social\`). A Join clicked in Discord while the launcher is
closed then starts it. Once the companion is running, the join arrives through
the same callback and takes the Join path above. If Discord starts the launcher
before the minimum-age question is answered yes, or with **Show Join button on
Discord** off, the launcher says why the join cannot arrive instead of
joining.

#### The Discord entry and Discord's minimum age

The footer's **Discord** link is always shown (`DiscordLink.cs`,
`Gui/DiscordDialog.cs`). It first asks whether the player meets Discord's
minimum age: 13, or older where their country sets a higher age
(`DiscordAge.cs`). The answer stays in `discord-age.json` in the launcher data
folder and nowhere else; "Change my age answer" asks again. Until the answer is
yes, **Show on Discord**, **Show Join button on Discord** and **Voice chat**
are hidden, presence and the companion are off, joins carry no Discord sign-in
ticket, and the voice app (and with it team chat) does not start. A "no" also
unlinks everything below. When voice starts, the join link carries
`civ13_age=1` beside `civ13_voice`; the game reports it in the voice roster and
the Civilizationbot refuses to give a player a voice account without it.

After a yes, the window explains what linking does and offers **Sign in with
Discord** or **Not now**. One sign-in links both the Civ13 account sign-in (the
browser page, for join tickets) and, when the companion runs, friends and
messages (Discord's own prompt). Cancelling on Discord's page, Discord not
connecting or the companion not running each get a plain message and
**Retry**. **Unlink** asks Discord to revoke both grants, forgets them here and
clears friends and messages at once. If Discord or the companion cannot be
reached, the local sign-ins are still removed and the window says to remove
Civ13 under Discord Settings > Authorized Apps.

#### Friends and messages

A companion built with social extension 1 (its `social\civ13-social.json`
says `"social": 1`) also adds **Friends** to the footer (`Gui/FriendsDialog.cs`,
`Social/FriendsSession.cs`). **Sign in with Discord** asks the player once in
Discord; the companion then keeps the sign-in (encrypted for the Windows user)
and lists Discord friends and Civ13 game friends with their status and what
they are playing. A friend in a listed Civ13 server gets a **Join** button
that runs the same Join path as above. Picking a friend shows this session's
direct messages with them and a send box (200 characters); unread counts show
in the list and on the footer link. Messages are kept in memory only and never
logged. A DM from one of Civ13's bot accounts is a ticket-reply notice: the
launcher says an admin replied and lists it under "Civ13 tickets"
(`discord.json` `"ticket_notice_senders": ["<user id>", ...]` replaces the two
built-in bot ids). Without the manifest, with `sdk_presence` off or with the
companion missing, nothing here appears.

The list says "Loading friends..." while the companion connects and until its
first full list arrives, and "Couldn't load friends." with **Retry** when the
connection fails (Retry signs in again). Friends are grouped: **Discord
friends**, **Civ13 friends** (game friends who are not Discord friends; a
provisional account is marked "(Civ13 only)"), others you have messages with,
and **Blocked**. A conversation says "This conversation syncs with Discord.",
or "This conversation stays in Civ13." for a provisional account.

Outgoing messages have a state. While Discord connects or reconnects, a message
shows "Waiting to send" and is sent in order once it is back (at most 20 wait,
in memory only, never logged). One that Discord refuses, or that waited two
minutes, shows "Not sent" with **Retry**, which sends the same text again. If
Discord signs the player out by itself, waiting messages become "Not sent"; the
player's own Sign out or Unlink forgets them with everything else.

#### Friend requests, remove, block and ignore

A companion whose manifest says `"social": 3` also lists pending friend
requests under "Friend requests:" with **Accept** / **Decline** (incoming) and
**Cancel request** (outgoing). Friends then offers:
- **Add friend...**: a Discord username, sent as a Discord friend request
  (they become friends on Discord too) or a Civ13 friend request.
- **Add as Civ13 friend** for a Discord friend, **Add on Discord** for a Civ13
  friend who is not provisional.
- **Remove friend** and **Block** / **Unblock**. Remove and Block ask first;
  removing a Discord friend removes them on Discord too. A blocked person's
  compose box is off with "You can't message this person."
- **Ignore** / **Unignore**. The Social SDK has no ignore, so this is the
  launcher's own: the ignored user's new messages, invites and friend requests
  are hidden in Civ13 and raise no notification. Discord is not told. The list
  of ignored user ids is kept in `%LOCALAPPDATA%\Civ13\discord-ignored.json`
  (`{"schema":1,"ignored":["<user id>", ...]}`, at most 1000) and never logged.
  Ignore works with any companion that has friends and messages.

Each action shows its outcome in words, and the buttons for that person wait
until Discord answers. A level 1 or 2 companion keeps working without these
buttons.

#### Invites and Ask to Join

A companion whose manifest says `"social": 2` also handles Discord invites,
once the player is linked:
- **Incoming.** An invite to a friend's game ("Alex invited you to Civ13 on
  civ13.com:1714") or a friend asking to join ("Alex asks to join you") shows
  in Friends and in the footer with **Accept** / **Decline**.
  - Accept on a join request answers Discord
    (`SendActivityJoinRequestReply`), and Discord then sends the friend an
    invite.
  - Accept on an invite accepts it (`AcceptActivityInvite`). Discord's join
    secret then takes the same Join path as a Join click, so only catalog
    servers are joined.
  - Decline only dismisses the invite in the launcher.
  - An invite Discord marks invalid (the sender left) is removed, and so is
    an older invite from the same friend.
- **Outgoing.** While the player is in a listed server, Friends offers
  **Invite** for the selected friend: it sends "Join me in Civ13!" with the
  invite. **Ask to join** is offered for a friend whose game has a party. The
  result is shown in words. A friend who is offline or not playing "will see
  the invite in Discord; Discord opens Civ13 for them if it is closed". If the
  friend's game ended in the meantime, the launcher says there is nothing to
  join right now.

The companion keeps each invite under its own local number and sends the
launcher only the sender's id and name, the kind and the sender's party id.
Join secrets come back only as join frames and are never logged.

#### Voice chat install and updates

The footer's **Voice chat** box (Windows) downloads `civ13-voice.zip` from
this launcher's own GitHub release, `launcher-v<version>`. The release
workflow builds and attaches that file. The box then:
- refuses the zip unless its SHA256 matches the digest GitHub records for
  that file;
- accepts only the voice app's known files;
- installs into `voice\` beside `Civ13.exe`, with a
  `civ13-voice-installed.json` stamp naming the release.

On each start, a launcher from another release replaces a stamped install
from its own release. While a game's voice app is running, its files are in
use, so the update waits for the next start and the old app keeps working.
Unticking the box removes `voice\`. A voice app unpacked by hand has no stamp
and is never updated or replaced automatically. Nothing under
`%LOCALAPPDATA%\Civ13` or `host.json` changes.

#### Team chat (voice app)

Team chat comes from the voice app, not the Social SDK companion. When
`voice\civ13-voice.json` says `"team_chat": 1` or more (the released voice app
ships `2`), the launcher starts `civ13-voice.exe` with `--chat 1` (or `--chat 2`,
below), keeps its stdin open and reads its stdout (`TeamChat.cs`, protocol in
`companion/voice/team_chat.hpp`). While the voice app is in the player's team
lobby, the footer shows **Team chat** (`Gui/TeamChatDialog.cs`) with an unread
count. The window lists the team lobby's lines, including the game's Team OOC
lines that Civilizationbot posts as each speaker, marked "(in game)". It also
has a send box of up to 1024 characters. Sends go to that lobby, and the bot
carries them into the game. Changing teams clears the list, and the window
closes with the game. Lines are kept in memory only and never logged. An
older voice app without the file starts exactly as before, and the CLI join
never asks for team chat.

#### Voice controls and voice errors (voice app level 2)

A voice app whose `civ13-voice.json` says `"team_chat": 2` starts with
`--chat 2` (`VoiceControl.cs`, protocol in
`companion/voice/voice_controls.hpp`). Its output is always read, with or
without a team, so its errors and exit code reach the launcher. While the game
runs, the footer shows **Voice** (`Gui/VoiceDialog.cs`) with:
- the voice state (waiting for the game and Civ13's voice service, connecting,
  connected, disconnected);
- **Mute my microphone**, **Deafen (hear no one)** and **Incoming volume (%)**
  (0 to 200), through the SDK's client-wide `SetSelfMuteAll`,
  `SetSelfDeafAll` and `SetOutputVolume`. The launcher keeps the choices for
  the game and sends them again when the voice app starts again;
- **Talking now**: who is talking in region voice and on the team radio, by
  their Discord display name, from the SDK's speaking callback. Only players
  the player can hear are listed: region players in sight and the team radio
  while the game opens it;
- **Leave voice**: the voice app leaves both calls and exits; the game keeps
  running. **Join voice** starts it again for the same game;
- any problem, with **Retry**:
  - exit code 8 (the Discord voice runtime is missing): "Voice chat needs
    reinstalling". **Reinstall and retry** reinstalls through the Voice chat
    install (`VoiceInstaller.cs`) and starts the voice app again;
  - Civ13's voice service not answering or refusing the token request three
    times in a row: "Voice chat could not reach Civ13's voice service" (or that
    it gave no voice sign-in). **Retry** asks the running voice app to try
    again at once;
  - Discord refusing the sign-in, or dropping voice with an error;
  - any other exit, with its code. **Retry** starts the voice app again.

A restart reuses the game's voice key: the game learned it from the join link
and knows no other. The key stays in memory for that game only and is never
logged or written to disk. The footer link reads "Voice - problem", "Voice -
muted" or "Voice - deafened" when that applies, and goes away with the game. A
level 1 voice app gets `--chat 1` and no control commands; its exit code still
shows as a problem with Retry.

## Release deployment

If the original 1.5.53 release run cannot be retried after a startup failure,
maintainers can open **Actions → Deploy Windows launcher installer → Run
workflow**, select `master`, and check `recover_1_5_53` to explicitly publish
that existing stable release. This temporary recovery path builds only
`launcher-v1.5.53` at commit `19dbb3f94af80bb5b3072705828d7b0311f88110`.
It uses the usual build, readback and stable-feed checks and does not move the
tag or create a release. Do not run it after a newer installer has gone stable;
remove the manual recovery entry point once 1.5.53 no longer needs recovery.

Publishing any GitHub release triggers `native-launcher-release.yml`. It checks
out that release's exact tag, records its resolved commit, and builds the version
declared in that tag's `native/version.json`. Tags `vX.Y.Z`, `X.Y.Z` and
`launcher-vX.Y.Z` must agree with that configuration. Dated existing release names
use the exact-tag configuration. Bump the version before publishing a new stable
launcher; the stable feed rejects downgrades and same-version changed bytes/URLs.
Tags predating this implementation cannot generate it; do not move an old tag.

Build, startup, isolated updater tests, and simulated release controls must pass
before uploading `Civ13.exe`, `Civ13.exe.sha256`, and `native-launcher-release.json`.
Every existing asset must match; reruns never overwrite different bytes. Every
uploaded asset is downloaded and hash-checked. Only then does a stable release
atomically advance the dedicated feed branch with a non-forced commit. Prereleases
generate downloads but never activate the stable feed. Partial uploads/readback
failures leave the prior feed intact; verified matching partial uploads can resume.
The release's tag is rechecked before activation. A concurrent feed write fails
without forcing over it. An ambiguous final GitHub API write requires readback
before retrying; never assume it failed and overwrite the feed.

The release job has `contents: write`; PR checks have read permission. A feed
commit created with `GITHUB_TOKEN` does not trigger another workflow, and this
deployment does not depend on such a trigger. The workflow creates no release,
tag or game deployment. A release published through
`GITHUB_TOKEN` does not itself trigger this workflow: publish manually, through
the GitHub UI, or an appropriately authorized release token. The stable feed
branch must permit the workflow's non-forced write; a protection rejection fails
activation rather than bypassing protection.

Run `test_release.py` with a verified Python interpreter. Its injected API tests
exercise metadata/tag mismatch, idempotence, interrupted uploads, immutable assets,
readback/commit corruption, stable/prerelease policy and compare-and-swap failure
without creating a live release or feed.

## BYOND prerequisite

Launcher release versions (for example 1.0.8) are independent of BYOND engine
versions. Launcher 1.0.7 bundled an exact 516.1681 requirement, so an installed
516.1688 was rejected even when discovered correctly. Build from the shared
compiler contract below to accept 516.1688. Do not loosen detection to accept
unreviewed future builds or edit a published executable/feed in place.

`../../byond/version.json` is the shared compiler/server/client requirement, embedded
as the resource `byond.json`. It targets **516.1688**, separately from the minimum
compiler 516.1681 and the savefile major 516. A source upgrade is not runtime or
client compatibility acceptance; see [the upgrade matrix](../../../docs/byond-5161688.md).
The official [BYOND build archive](https://www.byond.com/download/build/516/)
provides `516.1688_byond.exe`. Its SHA-256 and size were observed from an official
HTTPS download on 2026-10-24. They provide exact-byte reproducibility, not a
BYOND-published or independently authenticated checksum. The
installer's PE version and NSIS format were checked without executing it.

The accepted client version is the exact compiler target, not `minimumCompiler`.
Both client executables must have canonical matching PE metadata. Older builds,
mixed/malformed versions, and unknown future builds remain unsupported. A future
engine upgrade changes `tools/byond/version.json` with its reviewed installer
URL, SHA-256 and size. That same file is embedded at build time; startup never
fetches a mutable engine requirement and remains usable offline.

`Civ13.exe --byond-contract` only prints the validated embedded contract, before
network requests, registry discovery, setup or sign-in. `Build.ps1` compares that
data from the produced artifact with the complete source contract. Both PR and
exact-tag release workflows call this build guard. `release.py` repeats the
comparison before uploading any asset, binds the contract identity to its plan,
and records its version and canonical SHA-256 in release metadata. A compiler
bump without rebuilding the launcher therefore fails before publication. Existing
immutable asset readback and stable-feed version guards still apply: shipping
different launcher bytes requires a new launcher semantic version.

The offline release tests include compiler-bump, stale artifact, hash/size/URL
drift and malformed-contract controls. Run the focused detection fixture with
`Launcher.Tests.exe --byond-only`; optionally pass an installed BYOND bin folder
for read-only Windows PE/discovery checks. The fixture uses injected setup and
transport adapters and never downloads, installs, starts a game or signs in.

Detection checks both BYOND and DreamSeeker PE versions through the managed
install receipt, 32/64-bit HKLM/HKCU Dantom registry locations, known program
folders and BYOND_BIN. Users can identify another existing portable folder.
Missing/wrong versions offer a verified official installer, with no silent switch
or license/Windows prompt bypass. NSIS's [documented /D option](https://nsis.sourceforge.io/Docs/Chapter3.html#installerusage)
suggests a separate `%LOCALAPPDATA%/Civ13/BYOND/516.1688` directory; incomplete
existing directories cause a new suffix rather than being overwritten. User
changes to the installer's directory remain under their control. Installed PE
versions are checked again before recording success; failure/cancellation can be
retried, and cached downloads are rehashed. Actual BYOND installation/UI was not
run during offline verification.

This prerequisite prepares the BYOND binaries. It neither logs a user into BYOND
nor validates or implements the separate PR18 BYOND-derived identity handshake.

## Player server selection and discovery

Main-menu order: 1 BYOND sign-in, 2 Civ13.com, 3 ValZarGaming.com, 4 Exit,
5-8 existing community links.

[The direct status and rollout checklist](SERVER-DISCOVERY.md) describes
bounded game-service queries, status details, Refresh/Back, selection revalidation,
provider hostname checks and fresh public IPv4 validation for both providers.
Each validated address is bound to its approved hostname for one join attempt
with a 15-second monotonic lifetime. There is no port override for public choices.
No live availability is inferred from old website links,
static mode names, DNS alone, or a cached snapshot.

Local DreamDaemon verification still uses its genuine host receipt.

## Phone panel

The [phone panel](WebPanel/README.md) serves the Host tab's board and everyday
actions to paired phones on the home network. It is off until `web-panel.json`
exists; the launcher window then runs it and the Host tab's **Phone panel**
button pairs and removes phones.
