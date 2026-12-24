# Launcher: scoped agent notes

Read only the entries relevant to the paths or behavior being changed.
Code paths and commands below are relative to the repository root unless
shown as Markdown links. These dated notes preserve subsystem contracts
and historical evidence; they are not a task-wide completion checklist.
Use the [PR completion skill](../../../.agents/skills/civ13-pr-completion/SKILL.md) for the finish line.

Explicit restrictions on live actions, held runners, credentials and feature
activation still apply to those actions. Missing native, graphical or
save/load evidence belongs in the report and never blocks a source fix.
Do not turn an evidence limitation into a new approval requirement.

<!-- 2026-12-24: Games tab -->
Launcher 2.22.0 in byond-server-manager has a **Games** tab (LocalGames.cs, Gui/GamesPage.cs) that switches every
game hosted beside the main world on and off through `shard_group.py games`, `game-on` and `game-off`
(scripts/shard-group/host_games.py). The list, its words and its states come from the script, so a new game needs no
launcher release. Each game's guide is `docs/hosting/<id>.md`; the tab links its headings Setup, Management,
Configuration and Troubleshooting, so keep those four names. The older launcher copy in this repository does not have
the tab.

<!-- 2026-12-23: Transfer agents tab -->
Launcher 1.8.0 (2.21.0 in byond-server-manager) adds a Transfer agents tab to the window when `control.group` is set,
on the main world only like Player Help and Translator. It polls `shard_group.py transfer-agents-status` every five
seconds and lists each region with a transfer port: running/starting/not answering/restart needed/stopped on request,
port, PID, active/waiting/journal counts and any hold or error; the log view tails the selected region's
`<state_dir>/agent.log`. Start, Stop (confirmed) and Restart (confirmed) run `transfer-agent-start`, `transfer-agent-stop`
and `transfer-agent-restart`; Clear travel hold runs `clear-travel-hold --apply` for a rollback hold.
The host scripts implement these actions (`scripts/shard-group/shard_group.py`): Stop writes `<state_dir>/agent.stopped`,
which `supervise()` and `start_agent()` honour until Start, settles a recorded agent that is still starting, and ends
only verified Python listener processes; Restart refuses to start a fresh agent while the old listener remains; both
Start and Restart refuse while a group fresh-world recovery journal exists. Status reports Starting only after checking
that the recorded pid is still a live Python process that started before its record was written and after the last
boot. Hosts with older scripts report the status as unavailable rather than failing the window.
`tests/LocalTransferAgentsTests.cs` and `tests/gaia_host/test_shard_group.py` cover the contract.

<!-- 2026-12-22: A second group, the station -->
Launcher 1.7.0 (2.19.0 in byond-server-manager) runs the persistent station as a group of its own beside the main
world (docs/persistent-station.md, Hosting). The main group's config names it in `also_serve`, never `host.json`, whose
schema stays 1 and whose `games` list is still never started. `LocalHosting.ServedGroups` lists the groups and
`Showing` gives the profile the Host server tab acts through; `host.Control.Group` is therefore the *shown* group, and
`hostMain` the one host.json names. Give anything that belongs to the main world only (bot, Player Help, Translator,
phone panel) `hostMain` or the profile it was built with. A `Beside` group's deploy.bat runs with
`CIV13_GROUP_CONFIG` and always names its regions. With no `also_serve` the picker stays hidden and every step is
the one it was; LocalHostingTests pins that.

<!-- 2026-11-30: MIDI keyboards -->
Launcher 1.5.56 adds MIDI keyboards (MidiKeyboard.cs, game side instrument_midi.dm). BYOND 516's browser refuses
Web MIDI, so when Windows lists a MIDI input the join link carries `civ13_midi=<random key>` and the launcher starts
itself again as `--midi --host --port --watch-pid` (key on stdin, no window). The helper opens every MIDI input
through winmm and sends each chord as one world topic with only the key's sha1; it closes with the game, and stops
after 20 answers of `-1` (the player left that world). No settings or UI: VMPK works through loopMIDI.

<!-- 2026-11-28: Explicit mainland updates -->
The Windows **Save, update and restart** action still does a normal warned save and
validated handover on the mainland with players connected. If an automatic handover
already took the slot, the deploy waits: if that handover defers, the launcher submits a
separate manual request, not an empty-only request. A failed save or load still stops the
deploy. Peers are staged only after the answering mainland world is on the expected build.
This behavior lives in the host scripts and does not require a new launcher executable.

<!-- 2026-11-28: Launcher timestamps and running commit -->
Launcher 1.5.50 timestamps its shared window log (including streamed host-script output)
and the Windows process check log. Each nonblank line uses local wall time with its UTC
offset, captured before posting to the window. Service log tails and CLI output stay as-is.
The Host server board shows the answering world's short Git revision and commit age in
Details; hover for the full SHA. The host reads commit time only from the matching
`config/server-build.json` record. Never substitute the checkout, a staged build, or the
deploy timestamp. The running revision is hidden during handover and if the region identity
check fails.

<!-- 2026-11-22: Launcher and host audit -->
Launcher 1.5.41 (audit): a flag or count that started in a world is read with `Flag`/`Count` in LocalHosting.cs, never
`Bool`/`GetInt32` (DM writes TRUE as 1, and a float count threw). Group config writes go through
`HostSettings.WriteGroup` (retries while the host has the file open). `GroupPorts.Step` carries its own limit. Host side:
see "A lock dies with its holder" in scripts/gaia-host/README.md; group status asks regions in parallel and reports a
region it cannot read as `state: unknown` with `error`, which the board shows as "Status unavailable".

Launcher 1.5.42: deploy.bat and restart-host.bat run through `LocalHosting.RunStreamed` with a limit
(`GroupScriptLimit`: 3 h for a deploy, above deploy.bat's own 90 + 60 min waits; 2 min for restart-host) and the
Host tab shows "Cancel running script" while one runs. Both end the script tree only: no world is stopped, and a
build or handover already requested carries on. `ProcessSafety.EndScript` ends what a cut-short step started but
spares handed-over work (a `--worker` process or a world, which can still be the step's own child); `RunCaptured`
uses it too. After a cut-short script the launcher runs `restart-host.bat start`, so the host service is never
left ended between its stop and its start. Run any new long script the same way.

<!-- 2026-11-22: Send hold and follow -->
Launcher 1.5.40: Val asked (2026-11-22) why Send was greyed out in **Players…**, and that Send freeze the chosen
players at once until their data is secured. The world now holds them on a real `send_players`, checks them again and
answers with the rows of that second check, releasing anyone who fails (region_admin_send.dm); roster rows carry `held`.
PlayersDialog explains Check (dry run) and Send in its intro, shows a hint line under the buttons saying why Send is
off (a disabled button shows no tooltip), and after a "started" answer follows the send: RegionPlayers.RunPlayers every
3 s off the UI thread while `running`, up to 15 minutes (the world's own hold lapse) or until the dialog closes.
RegionPlayers.DescribeFollow builds that text and NewRecent picks the transfer lines newer than the last listing; held
players show as "(frozen for a send)". Keep the wording in RegionPlayers so LocalHostingTests can pin it.

<!-- 2026-11-22: Actionable board problems -->
Launcher 1.5.39: every region-board problem is a RegionProblem with a plain "Next:" step and fix buttons from
BoardAdvice (HostBoard.cs); add advice there for any new problem text. Fixes run through RunFix in LauncherWindow with the
same questions and HostGate locks as the buttons below the board. Waiting problems (deferred auto handovers) are amber
and not counted. Dismiss is launcher-local (DismissedProblems, `dismissed-problems.json`, keyed by region, problem and
operation time) and is forgotten once a region answers without the problem. Problem text wraps; 3+ regions sharing a
problem collapse into one banner. Fable 5.2 owns RegionBoardView's layout.

<!-- 2026-11-22: Ready lands -->
Launcher 1.5.38 renames the menu item to **Travel and ready lands…** and adds the group's `ready_neighbours` checkbox and
`cold_after_minutes` (HostSettings.Readiness/SetReadiness), read by the host service at each check.

<!-- 2026-11-22: Travel starts -->
Launcher 1.5.37 adds **All regions > More > Travel starts…** (HostSettings.TravelStarts/SetKeptDown): one tick per
land (the gateway is left out); an unticked land gets `"keep_down": true` in the group config, so a traveller is turned
back instead of starting it. The doorman and shard_group.py read it at each request, so saving restarts nothing.

<!-- 2026-11-21: Translator tab (Edge chat translator) -->
Val asked (2026-11-21) that the Edge chat translator (tools/edge-translator, docs/chat-translation.md) run as part of the
launcher. Like Player Help it belongs to the host service: with `"chat_translator": {}` in the group config
(optional `port` 55581, `node`, `npm`, `edge`, `profile`), `supervise` copies the service into
`<root>/chat-translator/app`, runs `npm ci --ignore-scripts` when its lock changes, starts it and restarts it, and every
region's merged config gets `CHAT_TRANSLATE_URL http://127.0.0.1:<port>` (a host line wins). Launcher 1.5.36 adds the
**Translator** tab (Gui/TranslatorPage.cs, LocalTranslator.cs): status from `translator-status` (running, answering
/health, counts), Start/Stop (`translator-start`/`translator-stop`, a stop marker the host service honours; stop ends only a
verified Node process tree), and the service log.

<!-- 2026-11-21: region clocks on the host board -->
Launcher 1.5.35: the region board shows a LOCAL TIME column (sun/moon glyph, clock, season, UTC zone) for regions on
the shared world calendar (docs/world-calendar.md). Data path: `world_calendar_status()` in DM -> shard_group
describe `calendar` -> `shard_group.py` `calendar_view` (validated) -> `region_view.calendar` -> `RegionClock.From`.
Off-calendar rows leave the slot blank; at narrow widths DETAILS shrinks first, then the zone and season drop.

<!-- 2026-11-21: up to 24 regions and missing Earth regions -->
Launcher 1.5.34: every list of regions reads up to `LocalHosting.MaxRegions` (32, the same as shard_group.py MAX_REGIONS
and REGION_MAX_REGIONS in the shared core's region_directory.dm) instead of 16, and Ports and front door gains "Add missing Earth regions"
(`shard_group.py add-regions`): it plans, confirms, then adds the Earth lands and seas the group lacks
(EARTH_REGIONS: the Mediterranean and the five oceans on the live host) and sets them up stopped.

<!-- 2026-11-21: process safety and the experimental WMI check -->
After WMI broke on 2026-11-19 (tasklist hung, Gaia stayed down), Val approved the criticality plan (2026-11-21).
Launcher 1.5.33: `LocalHosting.RunCaptured` reads both streams asynchronously and enforces a per-step limit
(`WithLimit`; status 30 s, stop/kill/unlock/freeze/thaw/help 2 min, start/restart 10 min for the pager wait,
everything else 30 min), ending the step's tree and throwing `StepTimedOut` (an IOException), so a hung host
script no longer freezes the board. ProcessSafety.cs lists, inspects and ends processes through the kernel
(never tasklist, taskkill or WMI) and only ends a verified target; the bot's Force stop uses it, and
`--bot start` falls back to a direct `CreateProcess` when WMI's `Win32_Process.Create` fails or takes over 20 s.
All regions > More > **Windows process check (experimental)…** (WmiHealth.cs, Gui/WmiHealthDialog.cs) checks
WMI read-only and offers the five repairs, each elevated only on a click; its checkbox (`experimental.json`
`wmi_health_check`, off by default) turns on a 10-minute watch that warns on the board. `Civ13.exe --wmi check`
prints the same check. `tests/gaia_host/test_gaia_host.py` ProcessToolGuardTests fails on new process-tool
calls in host scripts and the launcher (WmiHealth.cs and BotCommand.cs are allowed).

<!-- 2026-11-19: Player records window -->
Val asked (2026-11-19) that admin notes and similar systems be visible on every region. All regions > More >
**Player records…** (Gui/PlayerRecordsDialog.cs, PlayerRecords.cs, launcher 1.5.31) runs `shard_group.py records`
[`--ckey K` | `--search T` | `--export F.json`], a read-only look at the shared player records in
`<group root>/coordinator.sqlite` (tools/transfer_storage/records.py report/export): a summary, one player's records,
a search (key, text or IP), each region's copy of its old notes/bans/memos files and its uncollected journal.
Staff add and remove records in game only. Admin tooling: no changelog line or wiki page.
A player lookup (`--ckey`) starts with that account's lifetime points and character slots
(records.py account_summary, docs/character-slots.md); `shard_group.py accounts --ckey K` answers the
summary alone as JSON (`points`, `spent`, `balance`, `claimed`, `slots`).

<!-- 2026-11-17: Civilizationbot log level -->
Val asked (2026-11-17) for the bot's logger level in the launcher, info by default instead of debug. The
Civilizationbot tab's **Log level** list (Gui/BotPage.cs, launcher 1.5.30) and `Civ13.exe --bot log-level [LEVEL]`
write `log_level` into the bot's portable profile (LocalBot.WriteLogLevel keeps every other field, no BOM, via a
temporary file). The bot reads it at start (Civilizationbot LogLevelSetting); a missing or unknown value is info
and never blocks boot. A running bot is offered a restart.

<!-- 2026-11-17: AI characters window -->
Val asked (2026-11-17) for Ada's controls in the launcher. All regions > More > **AI characters…**
(Gui/AgentRunsDialog.cs, AgentRuns.cs, launcher 1.5.29) runs `shard_group.py agents` (agent_runs.py), which
finds autopilot watchers (`--watch`) and runs (`--character`) by command line and shows each run's latest
needs and log tail, refreshing every 15 s. **Stop run** kills only an autopilot run (its watcher plays the
character again); **Restart watcher** needs the watcher.json that watcher wrote at start and never a raw token.

<!-- 2026-11-16: Player activity window -->
Val asked (2026-11-15) for player metadata: who is active and what they do. All regions > More > **Player
activity…** (Gui/PlayerActivityDialog.cs, PlayerActivity.cs, launcher 1.5.27) runs `shard_group.py activity`,
which reads new lines from every region into `<group root>/player-activity.sqlite` and returns the report text
plus which regions record (`PLAYER_ACTIVITY 1`). Read-only; see docs/player-activity.md.

<!-- 2026-11-15: Magic whitelist dialog (removed 2026-12-01) -->
The Magic whitelist dialog (2026-11-15) and `shard_group.py magic-whitelist` were removed on 2026-12-01: Val opened
magic to every Discord-verified player (code/modules/divine/magic_access.dm), so there is no list to edit. Hidden
mechanic: no changelog line or wiki page.

<!-- 2026-11-15: Players dialog (Send Player to Region) -->
Val asked (2026-11-15) for tooling instead of hand-run call_proc transfers between regions. The selected
region's More menu has **Players…** (Gui/PlayersDialog.cs, RegionPlayers.cs): `shard_group.py players` and
`send-players` reach the world's loopback lifecycle Topic (`players`, `send_players`, region_admin_send.dm).
A send always shows the dry run first; Send is enabled only for the exact choice a dry run approved, and
only then is `--send` passed. Keep the argv checks in step with shard_group.py CKEY_LIST/SEND_LANDINGS.
See [docs/region-admin-send.md](../../region-admin-send.md).

<!-- 2026-11-09: --bot command line -->
Val asked (2026-11-09) that the bot be manageable through the launcher without its window, so a remote
helper can restart it. `Civ13.exe --bot ACTION` (BotCommand.cs) reuses LocalBot.Control; only start
differs from the window: CIM Win32_Process.Create detaches the supervisor, paths passed through env vars.

<!-- 2026-11-09: Start-menu entry -->
Val asked (2026-11-09) that agents can open the launcher later. The window keeps a per-user Start-menu
entry "Civ13 Launcher" (StartMenuShortcut.cs) pointing at the running Civ13.exe, rewritten only when
missing or pointing elsewhere; temp-folder copies and non-Civ13.exe hosts are skipped. Computer use
resolves apps from the Start menu, so a portable exe without an entry cannot be opened by name.

<!-- 2026-11-07: One region row -->
The Host server tab's One region row passes `--region` to shard_group.py for every group action,
including freeze, thaw, stage and setup (GroupActions). Setup is offered per region only; adopt,
enrol and config-migrate stay off the launcher, and handover runs only through deploy (since
2026-11-08 the One region row also has Save, update and restart: the deploy dialog with only that region ticked, whose ids stay explicit,
Val asked for the handover to be reachable per region; plain Restart's confirmation points to it). RegionDetails
adds the port, DescribeStage (stage and standby), the watchdog record, transfer_agent and region_view;
ParseGroup adds the coordinator. Keep them in step with RegionHost.status and gaia_host status.

<!-- 2026-11-07: Host settings -->
Val asked (2026-11-07) that the Windows host keep its own hosting config through the launcher, so master
(what a Linux host deploys) stays the default and pulls never clobber the host's files. HostSettings.cs
edits only the group config's overlay folders, offers a fixed list (config.local.txt, host.txt, existing
config/*.txt|json minus shard_group.py GENERATED and kept copies), and its rules mirror shard_group.py
merge_config and KEPT_COPY; change both together. Save and apply runs `config-apply` (no compile).

<!-- 2026-11-07: staged builds and handover in the Host tab -->
Since #3906 deploy.bat hands running regions over to the staged build instead of stopping them; the
deploy dialog (DeployQuestion) says so. The Host tab has **Build update** (`shard_group.py stage`, no
kick) and the group status line shows each region's `stage` phase and a `standby` world via
LocalHosting.DescribeStage; keep its wording in step with shard_group.py stage phases.
**Update offline regions** (All regions row, `update-offline`, launcher 1.5.17) stages and installs
every stopped region, stages asleep ones for the host service, and never touches a running region;
ParseGroup reads its `accepted`/`skipped` answer and DescribeStage shows a stage `install` refusal.

<!-- 2026-11-06: Save, update and restart -->
With control.group set, the Updates tab's server row uses `shard_group.py check-update` and its button
runs deploy.bat for the ticked regions (all ticked = whole group), the same as the Host tab button. Val
chose (2026-11-06) that it stages first and saves/stops only once every staged build is ready. Only
the "stop the server/region before updating" reason is passed over. deploy.bat exit 3 = a world did not
save and is still running; the window lists those (UnsavedRegions) and either kills them one by one and
runs `deploy.bat continue REGION...`, or starts the stopped ones again. Region ids reach argv only after
the launcher's region-id check.

<!-- 2026-11-05: Civilizationbot tab and Updates -->
Val chose that a bot started by the window stops when the launcher closes (control.php
stop, 90 s wait, then a kill-on-close job object). A bot started elsewhere is left
running. LocalBot.cs holds the control.php argv and parsers; check-update is a
shared read-only JSON contract with gaia_host.py (Civ13 #3790) and control.php
(Civilizationbot #66). Keep Gui/BotPage.cs and Gui/UpdatesPage.cs separate from the
Host tab so region work there does not conflict.

<!-- 2026-11-04: launcher window -->
Civ13.exe opens a WinForms window by default; `--console` or redirected input keeps
the numbered text menu, and every other option stays console-only. Only Build.ps1's
`-p:Civ13Gui=true` publish targets net8.0-windows and compiles `Gui/`; test projects
reference the plain net8.0 build so offline restores never need desktop packs. On
Linux the window build needs a Microsoft SDK (the Ubuntu source-built SDK lacks the
WindowsDesktop SDK) plus `-p:EnableWindowsTargeting=true`. The exe stays a console
subsystem binary for scripted exit codes; a double-clicked window frees its console.

<!-- 2026-10-21: direct BYOND status discovery -->
Public native menus probe only the configured Civ13.com and ValZarGaming hostnames
on ports 1714 and 1715. These are candidates, never an online assertion or a mode
mapping. No HTTPS server directory, backend deployment, port ranges or arbitrary
public --server-port override is involved. Resolve the entire A-answer set and
reject any nonpublic member before opening sockets. Try literals sequentially
within one three-second total deadline per candidate, with fair remaining slices.
Each menu refresh checks only its provider's two candidates concurrently. Valid
integer players=0 is online; optional metadata is unknown when absent and rejects
the response when malformed. Before joining, validate fresh DNS against the exact
respondent. A <=60-second UTC/monotonic process-local response proof can avoid a
duplicate Topic request during cooldown; never reconstruct it from disk cache.
Reject changed or missing selected map/mode/round identity on new status queries;
bounded response reuse cannot observe a round change during that short window. Bind verified
status, literal and configured port together, validate freshness at dispatch,
and launch only the verified BYOND client. Never add a permanent
IP pin. Source merge does not activate the launcher feed;
exact-head packaging/CI, independent review and a genuine public join gate release.
See tools/launcher/native/SERVER-DISCOVERY.md.
A host doorman on fixed TCP 1713 (scripts/gaia-host serve) may report instances
asleep; those are listed from its cache, never queried directly, and Wake and
join wakes, polls the doorman, then verifies the game port directly. The
doorman's answer never becomes a GameServer, an address or join authority.
Public Topic writes use the fixed per-account status-requests lock/state,
independent of --root. Reserve before writing, retain failed reservations and
correlate validated IP aliases plus configured port. Spacing defers locally;
never sleep inside the three-second IO budget or silently retry after a write.
The 137-second reservation covers 130 seconds plus IO/clock margins; new instances
reuse system-wide monotonic anchors and cached result/age without adding another
startup wait. Legacy 1.0.5 wall-only history retains the 133-second migration guard
for its matching endpoint until its next reservation. A lower uptime waits only
through the new boot's first 133 seconds. Schema 2 caches bounded validated
metadata, never launch tokens; late results are tied to reservation IDs. Older
1.0.5 instances fail closed on schema 2. Clock/state/link failures pause locally. J explicitly rechecks a deferred selection; B cancels with no
background callback. Joining needs fresh safe DNS and an original-age recent proof
or one eligible new status response. Never extend status age or DNS token life;
recheck original monotonic and UTC60-second expiry at dispatch. Persisted cache
is display-only after process restart. See SERVER-DISCOVERY.md for join controls.
Wall time cannot prove game-time advancement or clear a server ban. Do not probe
the known banned Desktop source until owner-coordinated normal eligibility.

<!-- 2026-10-24: offline launcher social contracts -->
tools/launcher/native/Social is inert; production Main stays unwired.
tests/SocialContracts runs injected adapters/clocks/discovery/dispatch only,
separate from updater replacement tests. Reuse NativeStart and existing proofs;
dispatch is not connected gameplay or shard-travel evidence. See its README.
Keep player presence/native callbacks separate from DiscordPHP backend APIs.
SDK linking/distribution and native acceptance remain separate gates. Application
profiles are explicit per host; no application ID is a universal default.
PumpedSocialClient needs one explicit worker pump; Accepted/ClearIssued are local
evidence, not Discord UI/remote cleanup proof. No native transport is supplied;
CompanionPresenceTransport adds original bounded framing over an injected channel.
The companion/ C++ core and C-ABI backend use fake SDK functions for tests.
Concrete Windows parent process/pipe source is fixed off and tested through
injected OS stages only; native endpoint hosting, SDK loading and startup
composition remain absent. See SOCIAL-SDK-WINDOWS-PROVIDER.md and
SOCIAL-SDK-COMPANION.md in the native launcher directory for the boundaries.
Before an isolated .NET CLI home's first use, set
DOTNET_GENERATE_ASPNET_CERTIFICATE=false to avoid automatic development-cert setup.

<!-- 2026-10-15: native graceful shutdown boundary -->
Native BYOND `del(world)` can return before process exit. Yield before declaring
shutdown failure, or transaction cleanup can erase the published recovery intent.
The lifecycle disk fixture checks the intent after exit; its `shutdown-return`
negative control reproduces the old immediate cleanup.

<!-- 2026-10-19: bounded launcher transport retries -->
Launcher retry tests use injected HTTP handlers, never BYOND/accounts. Retry only
classified resets/timeouts with finite attempts and an overall body-read budget;
certificate/auth failures, untrusted redirects and bad hashes remain fail-closed.
Delete only a failed attempt's newly created staged file, never a pre-existing
path. Preserve TLS validation and redact errors. Proxy IsBypassed(false) alone
does not prove traffic used a proxy. Source changes do not activate a release.

<!-- 2026-10-14: native launcher packaging -->
`tools/launcher/native/Build.ps1` builds the single-file self-contained
Windows x64 launcher. Its offline console tests cover mock updates plus actual
EXE replacement after parent exit and BYOND prerequisite adapters, without accounts
or a game. Release publication builds the exact tag and verifies immutable asset
readback before advancing the separate native feed; prereleases do not activate it.
Preserve the existing client channel and distinguish package integrity/BYOND setup
from identity/gameplay acceptance. Never silently accept installer licenses.

To prepare an unpublished release, use a successful Native Windows launcher run
whose exact source commit is already on master. Make a draft for
`launcher-v<version>` targeting that full commit SHA, then dispatch **Stage
verified Windows launcher draft** on master with the source SHA, build run ID,
and draft ID. It verifies the packaged Windows version and source revision and
reads back all three draft assets. The published-release workflow still checks
the exact tag and existing asset bytes before activating the stable feed.

<!-- 2026-11-16: Front door and ports dialog -->
Val asked (2026-11-16) that moving the gate and managing ports need no technical knowledge. All regions > More >
**Front door and ports…** (Gui/FrontDoorDialog.cs, GroupPorts.cs) runs `shard_group.py ports`, `set-gate --region ID`
and `set-port --region ID --port N` (scripts/shard-group/group_ports.py). The dialog always asks for the plan first
(no `--apply`), shows it for one confirmation, then applies and follows `<root>/port-change.json` through `ports`
every 3 s. It passes `--bot-profile` from host.json's bot and restarts a running bot itself when the change ends
with `bot.restart`. Keep the wording plain: the dialog says "front door", never "gate" or "relay".

<!-- 2026-11-22: Daily maintenance -->
Val asked (2026-11-22) that every server shut down, update and restart on the same build at a set time
of day. All regions > More > **Daily maintenance…** (HostSettings.DailyMaintenance/SetDailyMaintenance)
writes the group config's `maintenance` {enabled, time, warning_minutes}; the host service starts the run
(scripts/shard-group/daily_maintenance.py), so it works while the launcher is closed. **Run daily
maintenance now** runs `shard_group.py maintenance` (it only starts the detached run). The group status
line ends with LocalHosting.DescribeMaintenance (next start, a run under way, the last run's problems);
keep its wording in step with daily_maintenance.py phases. HostSettings mirrors check_settings' default
(on only for a live, saving group that fetches); change both together. Launcher 1.5.43.

Stuck transfers (slice S3, DESIGN 3.3/4.3): `python -I -B tools/transfer_storage/agent.py stuck --store <db> --older-than <s>`
prints one JSON line {ok, rows:[{transfer_id, channel, phase, age_s, peer, peer_pending_outbox, hold_reason, finding}]}
(finding T1 Escrowed, T2 Requested, T4 CommitDecided, T5 CommitReceived, T6 any row under a rollback hold). Phase ages
come from the store's phase_clock table (triggers on active; rows older than the upgrade start at the upgrade).
`abort-stale --store <db> --transfer <id> --min-age <s> --peer-store <peer db>` aborts only an outgoing Escrowed
transfer aged >= min-age (min-age floor 900 s) whose outbox still holds its ESCROW and whose peer store (read only, must
be the named peer, enrolled, sequence unsettled, no row for the transfer) shows the ESCROW never arrived, so no PREPARE
was sent (DESIGN 3.3); anything else, including no readable peer store, returns aborted:false with "refused" and the
manager escalates. The manager passes `--peer <region>` and HostPaths.Argv swaps in that region's own store. The coordinator also appends relay failures to relay-errors.jsonl beside coordinator.sqlite (T9).

2026-12-05 - Manager wiring (slice S5, DESIGN 2-3): ManagerWiring.cs compiles tools/server-management/Manager into the
launcher. ManagerSession takes manager.lock exactly once and drives ReconcileLoop.Tick itself; never call
ReconcileLoop.RunAsync from the launcher (it takes the lock again and throws). `Civ13.exe --manage [--once] [--root <dir>]`
exits 0 ran, 2 no control.group, 3 another manager holds the lock; the window hosts the same session or only views
state.json. Records live in <state_dir>/manager, where state_dir is the group config's state_dir, else its root;
transfer stores are <root>/<region>/data/shard-host/transfers.sqlite. LocalHostRunner runs only the configured
gaia_host.py and shard_group.py, and tools/transfer_storage/agent.py (beside shard_group's checkout) only for stuck and
abort-stale. Command files go through Manager Commands.Send; run_fix takes only ReconcileLoop.OperatorFixes and a region;
ack carries the escalation's since. ManagerAdvice may only make a verdict stricter (unknown id or escalate class shows
NeedsYou). Tests: tests/ManagerWiringTests.cs runs --manage --once against the real Playbook with fake scripts.
