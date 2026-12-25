using Civ13.Launcher;
using System.Diagnostics;
using System.Security.Cryptography;
using System.Text.Json;

// Process starts and port probes are injected. This suite launches nothing and opens no socket.
static class LocalHostingTests {
    public static int Run(string root) {
        var assertions = 0;
        void Require(bool condition, string message) {
            assertions++;
            if (!condition) throw new Exception("Local hosting contract: " + message);
        }
        void Reject(Action action, string message) {
            try { action(); } catch (InvalidDataException) { assertions++; return; }
            throw new Exception("Local hosting negative control accepted: " + message);
        }
        var dir = Path.Combine(root, "local-hosting");
        var launcher = Path.Combine(dir, "launcher");
        var game = Path.Combine(dir, "game & spaces");
        var bot = Path.Combine(dir, "bot");
        Directory.CreateDirectory(launcher);
        Directory.CreateDirectory(game);
        Directory.CreateDirectory(Path.Combine(bot, "scripts", "windows"));
        File.WriteAllText(Path.Combine(game, "civ13.dmb"), "");
        File.WriteAllText(Path.Combine(bot, "scripts", "windows", "control.php"), "");
        var php = Path.Combine(dir, "php.exe");
        File.WriteAllText(php, "");
        var profile = Path.Combine(dir, "profile.json");
        File.WriteAllText(profile, JsonSerializer.Serialize(new { http_port = 25565 }));
        void Write(object value) => File.WriteAllText(Path.Combine(launcher, LocalHosting.FileName), JsonSerializer.Serialize(value));

        Require(LocalHosting.Load(launcher) is null, "hosting enabled without host.json");
        var saveCards = HostBoard.Regions("""
            {"ok":true,"regions":{"gaia":{"state":"awake","last_successful_save_utc":"2026-12-02 08:06","operation":{"action":"stop","phase":"failed","error":"save failed"}},"deep":{"state":"asleep","last_successful_save_utc":"2026-12-02 12:17"},"old":{"state":"stopped"},"invalid":{"state":"cold","last_successful_save_utc":"2026-13-02 08:06"}}}
            """, null);
        Require(saveCards.Select(card => card.LastSuccessfulSaveText).SequenceEqual(new[] {
            "Last successful save: 2026-12-02 08:06 UTC", "Last successful save: 2026-12-02 12:17 UTC",
            "Last successful save: Unavailable", "Last successful save: Unavailable"
        }), "the region board shows each successful save in UTC and handles older or invalid reports");
        Require(saveCards[0].Describe().Contains(saveCards[0].LastSuccessfulSaveText), "the save is included in the accessible region description");
        Require(LocalHosting.BattlePhase("rotating") == "building the next map" && LocalHosting.BattlePhase("pregame") == "forming"
            && LocalHosting.BattlePhase("odd<phase>") == "oddphase", "TDM battle phase words");
        using (var details = JsonDocument.Parse("{\"port\":1715,\"region_view\":{\"players\":4,\"battle_phase\":\"playing\"}}"))
            Require(LocalHosting.RegionDetails(details.RootElement).EndsWith("battle in progress"), "battle phase on the region row: " + LocalHosting.RegionDetails(details.RootElement));
        using (var away = JsonDocument.Parse("{\"port\":1714,\"region_view\":{\"players\":0,\"event_away\":3}}"))
            Require(LocalHosting.RegionDetails(away.RootElement).EndsWith("3 players away at an event"), "event away count on the region row: " + LocalHosting.RegionDetails(away.RootElement));
        using (var eventRegion = JsonDocument.Parse("{\"port\":1760,\"kind\":\"EVENT\",\"region_view\":{\"players\":5}}")) {
            Require(LocalHosting.RegionDetails(eventRegion.RootElement).Contains("event region"), "event region on the region row: " + LocalHosting.RegionDetails(eventRegion.RootElement));
            Require(HostBoard.Card("fair", "Fair", false, eventRegion.RootElement, 0).Notes.StartsWith("port 1760, event region"), "event region on the board card");
        }
        using (var mine = JsonDocument.Parse("{\"port\":1811,\"kind\":\"EXPEDITION\",\"slot\":{\"state\":\"MINE\",\"content\":\"mine\",\"mine\":\"mine-12\",\"flavor\":\"deep\",\"origin\":\"gaia\",\"top_depth\":5,\"floors\":4}}")) {
            Require(LocalHosting.RegionDetails(mine.RootElement).Contains("mine-12, deep shaft, depths 5-8, under gaia"), "mine on the region row: " + LocalHosting.RegionDetails(mine.RootElement));
            Require(HostBoard.Card("far1", "Far Land 1", false, mine.RootElement, 0).Notes.StartsWith("port 1811, mine-12, deep shaft"), "mine on the board card");
        }
        using (var drift = JsonDocument.Parse("{\"slot\":{\"state\":\"MINE\",\"mine\":\"mine-3<b>\",\"flavor\":\"drift\",\"top_depth\":6,\"floors\":1}}"))
            Require(LocalHosting.SlotText(drift.RootElement) == "mine-3b, drift mine, depth 6", "drift mine text: " + LocalHosting.SlotText(drift.RootElement));
        using (var ruin = JsonDocument.Parse("{\"slot\":{\"state\":\"MINE\",\"mine\":\"mine-9\",\"flavor\":\"ruin_deep\",\"origin\":\"gaia\",\"top_depth\":1,\"floors\":1}}"))
            Require(LocalHosting.SlotText(ruin.RootElement) == "mine-9, buried ruin (deep reliquary), under gaia", "ruin text: " + LocalHosting.SlotText(ruin.RootElement));
        using (var landSlot = JsonDocument.Parse("{\"slot\":{\"state\":\"LAND\",\"key\":\"3,4\"}}"))
            Require(LocalHosting.SlotText(landSlot.RootElement) == "land across the sea (3,4)", "land slot text");
        using (var freeSlot = JsonDocument.Parse("{\"slot\":{\"state\":\"FREE\"}}"))
            Require(LocalHosting.SlotText(freeSlot.RootElement) == "free expedition slot", "free slot text");
        using (var noSlot = JsonDocument.Parse("{\"port\":1714}"))
            Require(LocalHosting.SlotText(noSlot.RootElement) == null, "a region that is no slot has no slot text");
        using (var land = JsonDocument.Parse("{\"port\":1740,\"land\":{\"stage\":\"OPEN\",\"paused\":true,\"readiness\":{\"homes\":12,\"suggest\":\"RESUME\"}}}")) {
            Require(LocalHosting.RegionDetails(land.RootElement).EndsWith("settled land (new starts paused), 12 homes, ready to resume new starts"), "land stage on the region row: " + LocalHosting.RegionDetails(land.RootElement));
            Require(HostBoard.Card("europe", "Europe", false, land.RootElement, 0).Notes.Contains("settled land (new starts paused)"), "land stage on the board card");
        }
        using (var mainlandLand = JsonDocument.Parse("{\"port\":1714,\"land\":{\"stage\":\"MAINLAND\",\"paused\":false}}"))
            Require(LocalHosting.RegionDetails(mainlandLand.RootElement) == ", port 1714", "no land stage on the mainland: " + LocalHosting.RegionDetails(mainlandLand.RootElement));
        using (var awayCard = JsonDocument.Parse("{\"state\":\"awake\",\"region_view\":{\"event_away\":1}}"))
            Require(HostBoard.Card("gaia", "Gaia", true, awayCard.RootElement, 0).Notes.Contains("1 player away at an event"), "event away count on the board card");
        using (var heldCard = JsonDocument.Parse("{\"state\":\"awake\",\"region_view\":{\"transfers_held\":true}}"))
        {
            var held = HostBoard.Card("gaia", "Gaia", true, heldCard.RootElement, 0);
            Require(held.Problem?.Contains("Travel in is on hold") == true, "a held transfer agent is a problem on the board card");
            Require(held.Problems[0].Fixes.Select(fix => fix.Action).SequenceEqual(["clear-travel-hold", "restart", RegionFix.OpenLog])
                && !held.Problems[0].NextStep.Contains("lifts by itself"), "a travel hold offers Clear travel hold, then Restart");
            Require(BoardAdvice.ForServer(held.Problems[0]).Fixes.All(fix => fix.Action != "clear-travel-hold"), "the single server has no travel store to clear");
        }
        using (var clockCard = JsonDocument.Parse("{\"state\":\"awake\",\"region_view\":{\"calendar\":{\"clock\":\"06:40 AM\",\"phase\":\"Early Morning\",\"season\":\"WINTER\",\"zone\":-2,\"season_left\":37}}}")) {
            var card = HostBoard.Card("gaia", "Gaia", true, clockCard.RootElement, 0);
            Require(card.Clock is { Time: "06:40 AM", Phase: "Early Morning", SeasonText: "Winter", Zone: -2, SeasonLeft: 37, Daylight: true }, "the world calendar on the board card");
            Require(card.Clock!.ZoneText == "UTC\u22122" && card.Describe().Contains("06:40 AM early morning, winter (37 min left), UTC-2"), "the clock line reads: " + card.Describe());
        }
        foreach (var badClock in new[] { "{\"clock\":\"6:40\",\"phase\":\"Night\",\"season\":\"FALL\",\"zone\":0}", "{\"clock\":\"06:40 AM\",\"phase\":\"Dusk\",\"season\":\"FALL\",\"zone\":0}",
                "{\"clock\":\"06:40 AM\",\"phase\":\"Night\",\"season\":\"FALL\",\"zone\":20}", "{\"clock\":\"06:40 AM\",\"phase\":\"Night\",\"season\":\"monsoon\",\"zone\":0}" })
            using (var bad = JsonDocument.Parse("{\"state\":\"awake\",\"region_view\":{\"calendar\":" + badClock + "}}"))
                Require(HostBoard.Card("gaia", "Gaia", true, bad.RootElement, 0).Clock == null, "a bad calendar shows no clock: " + badClock);
        using (var noClock = JsonDocument.Parse("{\"state\":\"awake\",\"region_view\":{\"players\":0}}"))
            Require(HostBoard.Card("gaia", "Gaia", true, noClock.RootElement, 0).Clock == null && new RegionClock("12:00 PM", "Night", "SUMMER", 0, null).ZoneText == "UTC", "no calendar, no clock; UTC+0 reads UTC");
        using (var down = JsonDocument.Parse("{\"port\":1714,\"listening\":false,\"watchdog\":{\"last_refusal\":\"the save still has BYOND lock files\"}}"))
            Require(LocalHosting.RegionDetails(down.RootElement).Contains("watchdog could not restart it"), "refusal on a stopped region");
        using (var up = JsonDocument.Parse("{\"port\":1714,\"listening\":true,\"watchdog\":{\"last_refusal\":\"the save still has BYOND lock files\"}}"))
            Require(LocalHosting.RegionDetails(up.RootElement) == ", port 1714", "stale refusal on a running region: " + LocalHosting.RegionDetails(up.RootElement));
        using (var plain = new StringWriter()) {
            Civ13.Launcher.Program.WriteMainMenu(plain);
            Require(!plain.ToString().Contains(LocalHosting.Menu), "player menu showed the hosting option");
        }
        using (var hosting = new StringWriter()) {
            Civ13.Launcher.Program.WriteMainMenu(hosting, true);
            Require(hosting.ToString().TrimEnd().EndsWith(LocalHosting.Menu), "hosting option missing after the existing options");
        }

        Write(new { schema = 1, game_directory = game, world = "civ13.dmb", port = 1714, bot = new { php, root = bot, profile } });
        var host = LocalHosting.Load(launcher) ?? throw new Exception("valid host.json not loaded");
        Require(host.Port == 1714 && host.World == "civ13.dmb" && host.Bot is { HttpPort: 25565 }, "valid profile fields not read");

        var started = new List<ProcessStartInfo>();
        var lines = LocalHosting.Run(host, @"C:\BYOND\bin", _ => false, started.Add);
        Require(started.Count == 2 && lines.Count == 2, "cold start did not start both server and bot supervisor");
        var daemon = started[0];
        Require(daemon.FileName == Path.Combine(@"C:\BYOND\bin", "dd.exe") && daemon.WorkingDirectory == host.GameDirectory && !daemon.UseShellExecute,
            "DreamDaemon start used the wrong executable, folder or shell");
        Require(daemon.ArgumentList.SequenceEqual(new[] { "civ13.dmb", "1714", "-trusted", "-public", "-close", "-log", "logs/world.log" }),
            "DreamDaemon arguments changed: " + string.Join(" ", daemon.ArgumentList));
        Require(Directory.Exists(Path.Combine(game, "logs")), "log folder not created before DreamDaemon start");
        var supervisor = started[1];
        Require(supervisor.FileName == php && supervisor.WorkingDirectory == bot &&
            supervisor.ArgumentList.SequenceEqual(new[] { "scripts/windows/control.php", "start", profile }), "bot supervisor start changed");

        started.Clear();
        lines = LocalHosting.Run(host, @"C:\BYOND\bin", port => port == 1714, started.Add);
        Require(started.Count == 1 && started[0].FileName == php && lines[0].Contains("already running"), "running server was restarted or bot not started");
        started.Clear();
        lines = LocalHosting.Run(host, @"C:\BYOND\bin", port => port == 25565, started.Add);
        Require(started.Count == 1 && started[0].FileName.EndsWith("dd.exe") && lines[1].Contains("already running"), "running bot supervisor was started twice");
        started.Clear();
        LocalHosting.Run(host, @"C:\BYOND\bin", _ => true, started.Add);
        Require(started.Count == 0, "started a component that was already running");

        Write(new { schema = 1, game_directory = game, world = "civ13.dmb", port = 1715 });
        host = LocalHosting.Load(launcher)!;
        started.Clear();
        LocalHosting.Run(host, @"C:\BYOND\bin", _ => false, started.Add);
        Require(host.Bot is null && started.Count == 1 && started[0].ArgumentList.Contains("-public") && !started[0].ArgumentList.Contains("-invisible"), "server-only profile changed");

        var git = Path.Combine(dir, "git.exe");
        File.WriteAllText(git, "");
        Reject(() => { Write(new { schema = 1, game_directory = game, world = "civ13.dmb", port = 1714, update = new { git, branch = "master" } }); LocalHosting.Load(launcher); }, "update without the world's .dme");
        File.WriteAllText(Path.Combine(game, "civ13.dme"), "");
        Reject(() => { Write(new { schema = 1, game_directory = game, world = "civ13.dmb", port = 1714, update = new { git, branch = "--upload-pack=x" } }); LocalHosting.Load(launcher); }, "option-shaped branch");
        Write(new { schema = 1, game_directory = game, world = "civ13.dmb", port = 1714, update = new { git, branch = "master" } });
        host = LocalHosting.Load(launcher)!;
        Require(host.Update is { Branch: "master" } && host.Update.Git == git, "update section not read");
        var ran = new List<ProcessStartInfo>();
        (int, string) Ok(ProcessStartInfo step) {
            ran.Add(step);
            return (0, step.FileName.EndsWith("dm.exe") ? "civ13.dmb - 0 errors, 0 warnings (12/10/26 10:09 pm)\r\nTotal time: 0:00" : "");
        }
        started.Clear();
        lines = LocalHosting.Run(host, @"C:\BYOND\bin", _ => false, started.Add, Ok);
        Require(ran.Count == 4 && ran.All(step => step.WorkingDirectory == host.GameDirectory && step.RedirectStandardOutput && !step.UseShellExecute), "update steps not run in the game folder");
        Require(ran[0].FileName == git && ran[0].ArgumentList.SequenceEqual(new[] { "fetch", "origin", "master" }), "fetch step changed");
        Require(ran[1].ArgumentList.SequenceEqual(new[] { "merge", "--ff-only", "FETCH_HEAD" }), "update is not fast-forward only");
        Require(ran[2].FileName == git && ran[2].ArgumentList.SequenceEqual(new[] { "submodule", "update", "--init", "--recursive" }), "submodules are not filled before the compile");
        Require(ran[3].FileName == Path.Combine(@"C:\BYOND\bin", "dm.exe") && ran[3].ArgumentList.SequenceEqual(new[] { "-max_errors", "0", "civ13.dme" }), "compile step changed");
        Require(started.Count == 1 && lines[0].StartsWith("Updated to origin/master"), "server not started after a successful update");
        foreach (var (failAt, output, label) in new[] {
            (1, "fatal: Not possible to fast-forward", "diverged merge"),
            (2, "fatal: unable to access the submodule", "a submodule that cannot be fetched"),
            (3, "civ13.dmb - 0 errors, 3 warnings", "compile warnings"),
            (3, "civ13.dmb - 10 errors, 0 warnings", "compile errors"),
        }) {
            ran.Clear(); started.Clear();
            lines = LocalHosting.Run(host, @"C:\BYOND\bin", _ => false, started.Add, step => {
                ran.Add(step);
                return ran.Count - 1 == failAt ? (failAt == 3 ? 0 : 1, output) : (0, step.FileName.EndsWith("dm.exe") ? "0 errors, 0 warnings" : "");
            });
            Require(started.Count == 0 && ran.Count == failAt + 1 && lines[0].Contains("DreamDaemon was not started"), "started DreamDaemon after " + label);
        }
        ran.Clear(); started.Clear();
        LocalHosting.Run(host, @"C:\BYOND\bin", port => port == 1714, started.Add, Ok);
        Require(ran.Count == 0 && started.Count == 0, "updated or restarted a running world");
        // control: the shared gaia_host.py path replaces the direct start and update.
        var python = Path.Combine(dir, "python.exe");
        var script = Path.Combine(dir, "gaia_host.py");
        var controlConfig = Path.Combine(dir, "gaia-host.json");
        foreach (var file in new[] { python, script, controlConfig }) File.WriteAllText(file, "");
        Reject(() => { Write(new { schema = 1, game_directory = game, world = "civ13.dmb", port = 1714, update = new { git, branch = "master" }, control = new { python, script, config = controlConfig } }); LocalHosting.Load(launcher); }, "control and update together");
        Reject(() => { Write(new { schema = 1, game_directory = game, world = "civ13.dmb", port = 1714, control = new { python = "python", script, config = controlConfig } }); LocalHosting.Load(launcher); }, "relative control python");
        Write(new { schema = 1, game_directory = game, world = "civ13.dmb", port = 1714, control = new { python, script, config = controlConfig } });
        host = LocalHosting.Load(launcher)!;
        Require(host.Control is { } loaded && loaded.Python == python && loaded.Script == script && loaded.Config == controlConfig && host.Update is null, "control section not read");
        var controlStep = LocalHosting.ControlStep(host.Control!, "stop");
        Require(controlStep.FileName == python && !controlStep.UseShellExecute && controlStep.RedirectStandardOutput && controlStep.RedirectStandardInput &&
            controlStep.ArgumentList.SequenceEqual(new[] { "-I", "-B", script, "--config", controlConfig, "stop" }), "control argv changed: " + string.Join(" ", controlStep.ArgumentList));
        try { LocalHosting.ControlStep(host.Control!, "mapswap"); throw new Exception("unsupported control action accepted"); } catch (ArgumentException) { assertions++; }
        ran.Clear(); started.Clear();
        lines = LocalHosting.Run(host, @"C:\BYOND\bin", _ => false, started.Add, s => { ran.Add(s); return (0, "{\"ok\": true, \"accepted\": true, \"action\": \"start\", \"operation\": \"x\"}"); });
        Require(started.Count == 0 && ran.Count == 1 && ran[0].ArgumentList.Last() == "start" && lines[0] == "Starting the server...", "control start did not go through the script");
        ran.Clear();
        lines = LocalHosting.Run(host, @"C:\BYOND\bin", _ => false, started.Add, s => { ran.Add(s); return (1, "{\"ok\": false, \"refused\": \"level 2 of the save is missing\"}"); });
        Require(started.Count == 0 && lines.Single() == "Refused: level 2 of the save is missing", "a refused start was not reported");
        var status = LocalHosting.ParseControl("status", 0, "{\"ok\": true, \"listening\": true, \"busy\": true, \"world\": {\"ready\": false, \"clients\": 4, \"error\": null}, \"operation\": {\"action\": \"restart\", \"phase\": \"saving\", \"error\": null}}");
        Require(status.Ok && status.Busy && status.Message == "Server port is open. World not ready. 4 players. Last action: restart (saving).", "status line: " + status.Message);
        status = LocalHosting.ParseControl("status", 0, "{\"ok\": true, \"listening\": false, \"busy\": false, \"operation\": {\"action\": \"update\", \"phase\": \"failed\", \"error\": \"compile failed\"}}");
        Require(!status.Busy && status.Message == "Server is not running. Last action: update (failed): compile failed.", "failure line: " + status.Message);
        status = LocalHosting.ParseControl("status", 0, "{\"ok\": true, \"listening\": true, \"state\": \"awake\", \"busy\": false, \"world\": {\"ready\": true, \"clients\": 2}, \"regions\": [{\"id\": \"gaia\", \"name\": \"Gaia\", \"state\": \"awake\", \"players\": 2}, {\"id\": \"deep\", \"name\": \"The Deep\", \"state\": \"asleep\", \"players\": null}, 7]}");
        Require(status.Message == "Server port is open. World ready. 2 players.\nRegions: Gaia: awake, 2 players; The Deep: asleep.", "region line: " + status.Message);
        // A region host passes the world's own answer through, and DM writes TRUE as 1: a ready world read "World not ready."
        status = LocalHosting.ParseControl("status", 0, "{\"ok\": true, \"listening\": true, \"state\": \"awake\", \"busy\": false, \"world\": {\"ready\": 1, \"clients\": 3}}");
        Require(status.Message == "Server port is open. World ready. 3 players.", "a DM true (1) is ready: " + status.Message);
        status = LocalHosting.ParseControl("status", 0, "{\"ok\": true, \"listening\": true, \"state\": \"awake\", \"busy\": false, \"world\": {\"ready\": 0, \"clients\": 2.0e0}, \"regions\": [{\"name\": \"Gaia\", \"state\": \"awake\", \"players\": 1.0e0}]}");
        Require(status.Ok && status.Message == "Server port is open. World not ready. 2 players.\nRegions: Gaia: awake, 1 players.", "a count written as 2.0e0 must not throw: " + status.Message);
        status = LocalHosting.ParseControl("status", 0, "{\"ok\": true, \"listening\": true, \"state\": \"awake\", \"busy\": false, \"world\": {\"ready\": 1, \"clients\": 2.5}}");
        Require(status.Message == "Server port is open. World ready.", "2.5 is not a player count: " + status.Message);
        status = LocalHosting.ParseControl("status", 0, "{\"ok\": true, \"listening\": false, \"state\": \"cold\", \"busy\": false}");
        Require(status.Message.StartsWith("Server is asleep (stopped"), "cold line: " + status.Message);
        status = LocalHosting.ParseControl("status", 0, "{\"ok\": true, \"regions\": [{\"name\": \"\u0915\u0940" + string.Concat(Enumerable.Repeat("\u5317", 70)) + " <@&1>\", \"state\": \"awake\"}]}");
        Require(status.Message.EndsWith("Regions: \u0915\u0940" + string.Concat(Enumerable.Repeat("\u5317", 62)) + ": awake."), "unicode region name: " + status.Message);
        Require(!LocalHosting.ParseControl("stop", 0, "{\"ok\": true, \"accepted\": true, \"action\": \"start\"}").Ok, "acceptance for another action counted");
        Require(LocalHosting.ParseControl("update", 1, "Traceback (most recent call last)") is { Ok: false, Busy: false } garbage && garbage.Message.Contains("no answer"), "garbage output accepted");
        Require(LocalHosting.ParseControl("restart", 0, "warning: x\n{\"ok\": true, \"accepted\": true, \"action\": \"restart\"}") is { Ok: true, Busy: true }, "answer after a warning line not found");

        // control.group: every region through shard_group.py, plus deploy.bat and restart-host.bat, all from control.script's checkout.
        var checkout = Path.Combine(dir, "checkout");
        var hostScript = Path.Combine(checkout, "scripts", "gaia-host", "gaia_host.py");
        var shard = Path.Combine(checkout, "scripts", "shard-group", "shard_group.py");
        var deploy = Path.Combine(checkout, "scripts", "windows", "host", "deploy.bat");
        var restartHost = Path.Combine(checkout, "scripts", "windows", "host", "restart-host.bat");
        var groupConfig = Path.Combine(dir, "earth.json");
        foreach (var file in new[] { hostScript, shard, deploy, restartHost, groupConfig }) {
            Directory.CreateDirectory(Path.GetDirectoryName(file)!);
            File.WriteAllText(file, "");
        }
        Write(new { schema = 1, game_directory = game, world = "civ13.dmb", port = 1714, control = new { python, script = hostScript, config = controlConfig, group = groupConfig } });
        host = LocalHosting.Load(launcher)!;
        Require(host.Control?.Group is { } grouped && grouped.Config == groupConfig && grouped.ShardScript == shard && grouped.Deploy == deploy && grouped.RestartHost == restartHost,
            "control.group not read");
        var statusRoot = Path.Combine(dir, "host status outside checkout");
        Directory.CreateDirectory(statusRoot);
        File.WriteAllText(groupConfig, JsonSerializer.Serialize(new { root = statusRoot, group = "earth" }));
        var snapshotPath = Path.Combine(statusRoot, "launcher-host-status.json");
        var sampleTime = DateTimeOffset.FromUnixTimeSeconds(100);
        var cliCalls = 0;
        (int Exit, string Output) LiveStatus(ProcessStartInfo step) {
            cliCalls++;
            Require(step.ArgumentList.Last() == "status", "snapshot fallback must only run status");
            return (0, "{\"ok\":true,\"regions\":{\"gaia\":{\"state\":\"awake\",\"busy\":true}}}");
        }
        void Snapshot(int timestamp) => File.WriteAllText(snapshotPath, JsonSerializer.Serialize(new {
            schema = 1, sampled_at = timestamp, config_sha256 = Convert.ToHexString(SHA256.HashData(File.ReadAllBytes(groupConfig))),
            status = new { ok = true, group = "earth", regions = new { gaia = new { state = "stopped", port = 1714 } } }
        }));
        LocalHosting.GroupStatus(host.Control!, false, LiveStatus, sampleTime);
        Require(cliCalls == 1, "an older host should fall back to the live status CLI");
        Snapshot(99);
        var cachedStatus = LocalHosting.GroupStatus(host.Control!, false, LiveStatus, sampleTime);
        Require(cliCalls == 1 && cachedStatus.SampledAt == sampleTime.AddSeconds(-1) &&
            LocalHosting.ParseGroup("status", cachedStatus.Exit, cachedStatus.Output).Message.Contains("gaia: stopped"),
            "a fresh snapshot should supply the board without a subprocess");
        LocalHosting.GroupStatus(host.Control!, true, LiveStatus, sampleTime);
        Require(cliCalls == 2, "an explicit check should bypass a fresh snapshot");
        LocalHosting.GroupStatus(host.Control!, false, LiveStatus, sampleTime.AddSeconds(21));
        Snapshot(103);
        LocalHosting.GroupStatus(host.Control!, false, LiveStatus, sampleTime);
        Snapshot(100);
        File.AppendAllText(groupConfig, "\n");
        LocalHosting.GroupStatus(host.Control!, false, LiveStatus, sampleTime);
        File.WriteAllText(snapshotPath, "invalid JSON");
        LocalHosting.GroupStatus(host.Control!, false, LiveStatus, sampleTime);
        Require(cliCalls == 6, "stale, future, configuration-mismatched and malformed snapshots should fall back");
        Snapshot(99);
        var automatic = LocalHosting.GroupStatus(host.Control!, false, LiveStatus, sampleTime.AddSeconds(5), notBefore: sampleTime);
        Require(cliCalls == 7 && automatic.SampledAt == null && HostBoard.BusyRegions(automatic.Output).Contains("gaia"),
            "an older snapshot must not overwrite a fresh busy observation");
        Snapshot(101);
        automatic = LocalHosting.GroupStatus(host.Control!, false, LiveStatus, sampleTime.AddSeconds(5), notBefore: sampleTime);
        Require(cliCalls == 7 && automatic.SampledAt == sampleTime.AddSeconds(1) && !HostBoard.BusyRegions(automatic.Output).Contains("gaia"),
            "a more recent host snapshot must still report a settled operation without probing live");
        Require(LocalHosting.GroupStep(host.Control!, "fresh-world", "gaia", null, "gaia").ArgumentList.SequenceEqual(
            new[] { "-I", "-B", shard, "--config", groupConfig, "fresh-world", "--region", "gaia", "--confirm-region", "gaia" }), "fresh world explicit region confirmation argv");
        foreach (var (selected, confirmation) in new (string?, string?)[] { (null, null), ("gaia", null), ("gaia", "deep"), ("gaia", "GAIA") })
            try { LocalHosting.GroupStep(host.Control!, "fresh-world", selected, null, confirmation); throw new Exception("unsafe fresh world accepted"); } catch (ArgumentException) { assertions++; }
        try { LocalHosting.GroupStep(host.Control!, "start", "gaia", null, "gaia"); throw new Exception("confirmation on ordinary start accepted"); } catch (ArgumentException) { assertions++; }
        Require(LocalHosting.GroupStep(host.Control!, "group-fresh-world", null, null, null, "earth").ArgumentList.SequenceEqual(
            new[] { "-I", "-B", shard, "--config", groupConfig, "group-fresh-world", "--confirm-group", "earth" }), "group fresh world confirmation argv");
        foreach (var (selected, confirmation) in new (string?, string?)[] { (null, null), ("gaia", "earth"), (null, "-x"), (null, "EARTH") })
            try { LocalHosting.GroupStep(host.Control!, "group-fresh-world", selected, null, null, confirmation); throw new Exception("unsafe group fresh world accepted"); } catch (ArgumentException) { assertions++; }
        try { LocalHosting.GroupStep(host.Control!, "stop", null, null, null, "earth"); throw new Exception("group confirmation on ordinary stop accepted"); } catch (ArgumentException) { assertions++; }
        Require(LocalHosting.GroupStep(host.Control!, "clear-travel-hold", "africa").ArgumentList.SequenceEqual(
            new[] { "-I", "-B", shard, "--config", groupConfig, "clear-travel-hold", "--region", "africa", "--apply" }), "clear travel hold argv");
        try { LocalHosting.GroupStep(host.Control!, "clear-travel-hold"); throw new Exception("clear travel hold without a region accepted"); } catch (ArgumentException) { assertions++; }
        Require(LocalHosting.ParseGroup("clear-travel-hold", 0, "{\"region\": \"africa\", \"cleared\": true, \"ok\": true}").Message.EndsWith("Next: Restart africa so its world picks it up."), "clear travel hold answer");
        Require(LocalHosting.ParseGroup("clear-travel-hold", 1, "{\"ok\": false, \"refused\": \"travel is still in flight in africa (active 1)\"}") is { Ok: false } refusedHold
            && refusedHold.Message.Contains("in flight"), "clear travel hold refusal");
        // Players dialog: Send Player to Region (RegionPlayers, shard_group.py players / send-players).
        Require(RegionPlayers.PlayersStep(host.Control!, "gaia").ArgumentList.SequenceEqual(
            new[] { "-I", "-B", shard, "--config", groupConfig, "players", "--region", "gaia" }), "players argv");
        Require(RegionPlayers.SendStep(host.Control!, "northamerica", ["Ann", "bob_2"], "gaia", "shore", null, false, false).ArgumentList.SequenceEqual(
            new[] { "-I", "-B", shard, "--config", groupConfig, "send-players", "--region", "northamerica", "--players", "Ann,bob_2", "--to", "gaia", "--landing", "shore" }), "dry-run send argv");
        Require(RegionPlayers.SendStep(host.Control!, "northamerica", ["ann"], "gaia", "coords", "10,20,1", false, true).ArgumentList.SequenceEqual(
            new[] { "-I", "-B", shard, "--config", groupConfig, "send-players", "--region", "northamerica", "--players", "ann", "--to", "gaia", "--landing", "coords", "--at", "10,20,1", "--send" }), "coords send argv");
        Require(RegionPlayers.SendStep(host.Control!, "gaia", ["ann"], "moon", "arrival", null, true, false).ArgumentList.Contains("--ship"), "ship send argv");
        foreach (var (keys, to, landing, at) in new (string[], string, string, string?)[] { ([], "gaia", "shore", null), (["a,b"], "gaia", "shore", null), (["-x"], "gaia", "shore", null),
                (["ann"], "northamerica", "shore", null), (["ann"], "--to", "shore", null), (["ann"], "gaia", "sky", null), (["ann"], "gaia", "coords", null),
                (["ann"], "gaia", "shore", "1,2,3"), (["ann"], "gaia", "coords", "1,2"), (["ann"], "gaia", "coords", "1,2,3;x") })
            try { RegionPlayers.SendStep(host.Control!, "northamerica", keys, to, landing, at, false, false); throw new Exception("unsafe send accepted: " + string.Join(",", keys) + " " + to + " " + landing + " " + at); } catch (ArgumentException) { assertions++; }
        var roster = RegionPlayers.ParseRoster(0, "noise\n{\"ok\": true, \"players\": [{\"ckey\": \"ann\", \"name\": \"Ann\\u0007 Smith\", \"playing\": 1, \"at\": [5, 6, 1], \"aboard\": \"Gnome 2\", \"held\": 1}, {\"ckey\": \"<b>\"}], " +
            "\"destinations\": {\"Gaia (up)\": \"gaia\", \"Bad\": \"--x\"}, \"recent\": [{\"time\": 1, \"text\": \"host sent ann\"}], \"running\": false}");
        Require(roster.Ok && roster.Players.Count == 1 && roster.Players[0] is { Ckey: "ann", Name: "Ann Smith", Playing: true, Aboard: "Gnome 2", At: "5,6,1", Held: true }
            && roster.Destinations.Count == 1 && roster.Destinations[0].Id == "gaia" && roster.Recent.SequenceEqual(["host sent ann"]), "roster parse");
        Require(!RegionPlayers.ParseRoster(1, "{\"ok\": false, \"refused\": \"gaia is asleep\"}").Ok, "roster refusal");
        var badCoords = RegionPlayers.ParseRoster(0, "{\"ok\": true, \"players\": [{\"ckey\": \"ann\", \"at\": [1.5, 2, 3]}, {\"ckey\": \"bob\", \"at\": [9999999999999, 2, 3]}]}");
        Require(badCoords.Ok && badCoords.Players is [{ Ckey: "ann", At: null }, { Ckey: "bob", At: null }], "non-Int32 player coordinates handled without throwing");
        var dry = RegionPlayers.ParseSend(0, "{\"ok\": true, \"send\": \"dry_run\", \"rows\": [{\"ckey\": \"ann\", \"name\": \"Ann\", \"ok\": 1, \"warnings\": [\"they leave the horse behind\"]}, " +
            "{\"ckey\": \"bob\", \"name\": \"Bob\", \"ok\": 0, \"reason\": \"They are dead.\"}]}");
        Require(dry.Ok && dry.Ready == 1 && !dry.Started && RegionPlayers.Describe(dry).Contains("Refused: bob (Bob): They are dead.") && RegionPlayers.Describe(dry).Contains("Nothing has moved yet"), "dry run parse");
        Require(RegionPlayers.Describe(dry).Contains("Ready: ann (Ann): they leave the horse behind") && !RegionPlayers.Describe(dry).Contains("Sending"), "dry run rows say Ready");
        Require(RegionPlayers.ParseSend(0, "{\"ok\": true, \"send\": \"started\", \"rows\": []}").Started, "started parse");
        // A real send answers with its own second check; held players show as frozen in the roster.
        foreach (var held in new[] { "0", "false" })
            Require(RegionPlayers.ParseRoster(0, "{\"ok\": true, \"players\": [{\"ckey\": \"ann\", \"held\": " + held + "}, {\"ckey\": \"bob\"}]}").Players is [{ Held: false }, { Held: false }], "not held parse");
        var sent = RegionPlayers.ParseSend(0, "{\"ok\": true, \"send\": \"started\", \"rows\": [{\"ckey\": \"ann\", \"name\": \"Ann\", \"ok\": 1}, {\"ckey\": \"bob\", \"name\": \"Bob\", \"ok\": 0, \"reason\": \"They are dead.\"}]}");
        Require(sent.Started && sent.Ready == 1 && RegionPlayers.Describe(sent).Contains("Sending: ann (Ann)") && RegionPlayers.Describe(sent).Contains("Refused: bob (Bob): They are dead.")
            && RegionPlayers.Describe(sent).Contains("Sending 1 now, one at a time. They are frozen until they leave; anyone not ready was released.") && !RegionPlayers.Describe(sent).Contains("Ready:"), "started describe");
        Require(RegionPlayers.Describe(RegionPlayers.ParseSend(0, "{\"ok\": true, \"send\": \"refused:nobody can be sent now\", \"rows\": []}")).Contains("Not sent: nobody can be sent now. Anyone frozen for it was released."), "recheck refusal");
        Require(RegionPlayers.NewRecent(["a", "b"], ["b", "b", "c"]).SequenceEqual(["b", "c"]) && RegionPlayers.NewRecent([], []).Count == 0, "new recent lines");
        var during = RegionPlayers.ParseRoster(0, "{\"ok\": true, \"players\": [{\"ckey\": \"ann\", \"held\": 1}, {\"ckey\": \"bob\"}], \"recent\": [{\"time\": 1, \"text\": \"old\"}], \"running\": 1}");
        var following = RegionPlayers.DescribeFollow(sent, during, ["old"], 6, RegionPlayers.FollowState.Running);
        Require(during.Running && following.Contains("Sending... (6s)") && following.Contains("Frozen now: ann.") && following.Contains("No outcome yet.") && !following.Contains("old"), "follow running");
        Require(RegionPlayers.DescribeFollow(sent, new RegionPlayers.Roster(false, "Refused: asleep", [], [], [], false), ["old"], 9, RegionPlayers.FollowState.Running).Contains("did not answer the last look (Refused: asleep)"), "follow missed look");
        var after = RegionPlayers.ParseRoster(0, "{\"ok\": true, \"players\": [{\"ckey\": \"bob\"}], \"recent\": [{\"time\": 1, \"text\": \"old\"}, {\"time\": 2, \"text\": \"sent ann to gaia\"}], \"running\": 0}");
        var ended = RegionPlayers.DescribeFollow(sent, after, ["old"], 12, RegionPlayers.FollowState.Ended);
        Require(!after.Running && ended.Contains("The send has ended (12s).") && ended.Contains("None of the players sent are in this region now.") && ended.Contains("sent ann to gaia") && !ended.Contains("No outcome yet"), "follow ended");
        Require(RegionPlayers.DescribeFollow(sent, during, ["old"], 12, RegionPlayers.FollowState.Ended).Contains("Still here: ann. The lines below say why."), "follow ended with one left");
        Require(RegionPlayers.DescribeFollow(sent, during, ["old"], 900, RegionPlayers.FollowState.TimedOut).Contains("Stopped following after 15 minutes."), "follow timed out");
        Require(RegionPlayers.Describe(RegionPlayers.ParseSend(0, "{\"ok\": true, \"send\": \"refused:another transfer is running\", \"rows\": []}")).Contains("Not sent: another transfer is running."), "refused send");
        // Front door and ports dialog (GroupPorts, shard_group.py ports / set-gate / set-port).
        var pickerConfig = Path.Combine(dir, "port-picker.json");
        File.WriteAllText(pickerConfig, """
            {"regions":[
              {"id":"main","name":"Main","kind":"SURFACE","port":2100},
              {"id":"fair","name":"Fair","kind":"EVENT","port":2101},
              {"id":"raid","name":"Raid","kind":"RAID","port":2102},
              {"id":"tutorial","name":"Tutorial","kind":"TUTORIAL","port":2103},
              {"id":"expedition","name":"Expedition","kind":"EXPEDITION","port":2104},
              {"id":"ocean","name":"Ocean","kind":"OCEANIC","port":2105}
            ]}
            """);
        var pickerGroup = host.Control!.Group! with { Config = pickerConfig };
        var (gateChoices, portChoices) = GroupPorts.PickerChoices(pickerGroup);
        Require(gateChoices.Select(choice => choice.Id).SequenceEqual(["main", "ocean"]), "ineligible front door choices");
        Require(portChoices.Select(choice => choice.Id).SequenceEqual(["main", "fair", "raid", "tutorial", "expedition", "ocean"]),
            "the game-port picker omitted configured regions that cannot be the front door");
        var fairChoice = portChoices.Single(choice => choice.Id == "fair");
        Require(fairChoice.Port == 2101 && GroupPorts.Step(host.Control!, "set-port", fairChoice.Id, 2301).ArgumentList
            .TakeLast(4).SequenceEqual(["--region", "fair", "--port", "2301"]), "the game-port picker targeted the wrong region");
        Require(GroupPorts.Step(host.Control!, "ports").ArgumentList.SequenceEqual(new[] { "-I", "-B", shard, "--config", groupConfig, "ports" }), "ports argv");
        Require(LocalHosting.LimitOf(GroupPorts.Step(host.Control!, "ports")) == LocalHosting.RequestLimit
            && LocalHosting.LimitOf(GroupPorts.Step(host.Control!, "set-port", "moon", 1721, true)) == LocalHosting.RequestLimit
            && LocalHosting.LimitOf(GroupPorts.Step(host.Control!, "add-regions", null, null, true)) == LocalHosting.LongLimit, "ports steps carry their own limit");
        Require(GroupPorts.Step(host.Control!, "set-gate", "gaia").ArgumentList.SequenceEqual(
            new[] { "-I", "-B", shard, "--config", groupConfig, "set-gate", "--region", "gaia" }), "set-gate plan argv never applies");
        Require(GroupPorts.Step(host.Control!, "set-gate", "gaia", null, true, @"D:\bot\profile.json").ArgumentList.SequenceEqual(
            new[] { "-I", "-B", shard, "--config", groupConfig, "set-gate", "--region", "gaia", "--bot-profile", @"D:\bot\profile.json", "--apply" }), "set-gate apply argv");
        Require(GroupPorts.Step(host.Control!, "set-port", "moon", 1721, true).ArgumentList.SequenceEqual(
            new[] { "-I", "-B", shard, "--config", groupConfig, "set-port", "--region", "moon", "--port", "1721", "--apply" }), "set-port argv");
        Require(GroupPorts.Step(host.Control!, "add-gateway").ArgumentList.SequenceEqual(
            new[] { "-I", "-B", shard, "--config", groupConfig, "add-gateway" }), "add-gateway plan argv never applies");
        Require(GroupPorts.Step(host.Control!, "add-gateway", null, null, true).ArgumentList.SequenceEqual(
            new[] { "-I", "-B", shard, "--config", groupConfig, "add-gateway", "--apply" }), "add-gateway apply argv");
        Require(GroupPorts.Step(host.Control!, "add-regions", null, null, true).ArgumentList.SequenceEqual(
            new[] { "-I", "-B", shard, "--config", groupConfig, "add-regions", "--apply" }), "add-regions apply argv");
        var gatewayPlan = GroupPorts.ParsePlan(0, "{\"ok\": true, \"accepted\": false, \"plan\": {\"region\": \"gateway\", \"already\": false, "
            + "\"steps\": [\"Add the region gateway (Gateway) on port 1771.\"], \"problems\": [], \"warnings\": []}}");
        Require(gatewayPlan.Ok && !gatewayPlan.Accepted && !gatewayPlan.Already && gatewayPlan.Steps.Count == 1, "add-gateway plan parsed");
        foreach (var unsafeStep in new Action[] { () => GroupPorts.Step(host.Control!, "setup"), () => GroupPorts.Step(host.Control!, "set-gate"),
                () => GroupPorts.Step(host.Control!, "set-gate", "--apply"), () => GroupPorts.Step(host.Control!, "ports", "gaia"), () => GroupPorts.Step(host.Control!, "add-regions", "gaia"),
                () => GroupPorts.Step(host.Control!, "ports", null, null, true), () => GroupPorts.Step(host.Control!, "set-port", "moon"),
                () => GroupPorts.Step(host.Control!, "set-port", "moon", 80), () => GroupPorts.Step(host.Control!, "set-gate", "gaia", 1721),
                () => GroupPorts.Step(host.Control!, "set-gate", "gaia", null, true, "--config"), () => GroupPorts.Step(host.Control!, "add-gateway", "gaia"),
                () => GroupPorts.Step(host.Control!, "add-gateway", null, null, true, @"D:\bot\profile.json") })
            try { unsafeStep(); throw new Exception("unsafe ports step accepted"); } catch (ArgumentException) { assertions++; }
        var doors = GroupPorts.ParseReport(0, "noise\n{\"ok\": true, \"gate\": \"north\", \"public_host\": \"play.example\", \"public_ports\": [1713, 1714, 1717], \"problems\": [], \"host_service\": \"reloads\", " +
            "\"ports\": [{\"port\": 1714, \"use\": \"game\", \"region\": \"north\", \"name\": \"North\\u0007 America\", \"public\": true, \"gate\": true, \"listening\": true}, " +
            "{\"port\": 1754, \"use\": \"standby (handover)\", \"region\": \"gaia\", \"name\": \"Gaia\", \"public\": false, \"listening\": null}, {\"port\": 99999, \"use\": \"game\"}, " +
            "{\"port\": 1717, \"use\": \"relay\", \"region\": null, \"public\": true, \"listening\": false}], " +
            "\"change\": {\"kind\": \"set-gate\", \"phase\": \"failed\", \"error\": \"north did not stop: the save failed; nothing was changed\", \"changed\": false, \"running\": false, " +
            "\"log\": [\"gaia: stopped\"], \"restart_needed\": null, \"bot\": null}}");
        Require(doors.Ok && doors.Gate == "north" && doors.PublicPorts.SequenceEqual([1713, 1714, 1717]) && doors.Ports.Count == 3 && doors.HostService == "reloads"
            && doors.Ports[0] is { Port: 1714, Gate: true, Public: true, Listening: true, Name: "North America" } && doors.Ports[1].Listening == null && doors.Ports[2].Region == null, "ports report parse");
        Require(GroupPorts.Summary(doors) == "Front door: North America on port 1714. Players and the Discord Play button join here. Ports to forward on the router: 1713, 1714, 1717.", "front door summary: " + GroupPorts.Summary(doors));

        var frontDoorId = $"land{LocalHosting.MaxRegions - 1}";
        var regionPorts = Enumerable.Range(0, LocalHosting.MaxRegions).SelectMany(index => {
            var id = $"land{index}";
            var name = $"Land {index}";
            var gate = id == frontDoorId;
            return new GroupPorts.PortRow[] {
                new(2000 + index, "game", id, name, gate, gate, false),
                new(3000 + index, "transfer agent", id, name, false, false, false),
                new(4000 + index, "standby (handover)", id, name, false, false, null),
            };
        }).ToArray();
        var doorman = new GroupPorts.PortRow(5002, "doorman", null, null, true, false, false);
        var portJson = new JsonSerializerOptions { PropertyNamingPolicy = JsonNamingPolicy.SnakeCaseLower };
        GroupPorts.Report ReadPorts(IEnumerable<GroupPorts.PortRow> rows, string? gate) {
            var sorted = rows.OrderBy(row => row.Port).ToArray();
            var output = JsonSerializer.Serialize(new { ok = true, gate, ports = sorted,
                public_ports = sorted.Where(row => row.Public).Select(row => row.Port) }, portJson);
            return GroupPorts.RunReport(host.Control!, _ => (0, output));
        }
        var routed = ReadPorts([.. regionPorts, new(5000, "relay", null, null, true, false, false),
            new(5001, "relay control", null, null, false, false, false), doorman], frontDoorId);
        Require(routed.Ports.Count == regionPorts.Length + 3 && routed.Ports[^1].Port == doorman.Port
            && GroupPorts.Summary(routed).StartsWith($"Front door: Land {LocalHosting.MaxRegions - 1} on port {2000 + LocalHosting.MaxRegions - 1}."),
            $"full routed group lost port rows or its front door ({routed.Ports.Count} rows)");
        var direct = ReadPorts(regionPorts.Select(row => row with { Public = row.Use == "game", Gate = false }).Append(doorman), null);
        Require(direct.PublicPorts.SequenceEqual(Enumerable.Range(2000, LocalHosting.MaxRegions).Append(doorman.Port))
            && direct.Ports.Count == regionPorts.Length + 1 && GroupPorts.Summary(direct).Contains($"{LocalHosting.MaxRegions + 1} ports to forward"),
            $"full direct group lost forwarding ports ({direct.PublicPorts.Count} ports)");

        Require(GroupPorts.Finished(doors.Change) && GroupPorts.Describe(doors.Change!).StartsWith("Failed. north did not stop: the save failed; nothing was changed") && GroupPorts.Describe(doors.Change!).Contains("Nothing was changed.")
            && GroupPorts.Describe(doors.Change!).Contains("  - gaia: stopped"), "failed change text: " + GroupPorts.Describe(doors.Change!));
        Require(!GroupPorts.ParseReport(1, "{\"ok\": false, \"error\": \"config: no such file\"}").Ok && !GroupPorts.ParseReport(1, "").Ok, "ports refusal");
        var running = GroupPorts.ParseReport(0, "{\"ok\": true, \"gate\": \"gaia\", \"ports\": [], \"change\": {\"kind\": \"set-gate\", \"phase\": \"host service\", \"running\": true, \"changed\": true, \"log\": []}}").Change!;
        Require(!GroupPorts.Finished(running) && GroupPorts.Describe(running) == "Waiting for the host service to load the new ports...", "running change text");
        var finished = GroupPorts.ParseReport(0, "{\"ok\": true, \"ports\": [], \"change\": {\"kind\": \"set-gate\", \"phase\": \"done\", \"running\": true, \"changed\": true, \"log\": [], \"restart_needed\": [\"moon\"], \"bot\": {\"restart\": true}}}").Change!;
        Require(GroupPorts.Finished(finished) && finished.BotRestart && GroupPorts.Describe(finished).Contains("learn the new ports at their next restart: moon."), "finished change text");
        var doorPlan = GroupPorts.ParsePlan(0, "{\"ok\": true, \"applied\": false, \"plan\": {\"kind\": \"set-gate\", \"already\": false, \"steps\": [\"Gaia: port 1744 -> 1714.\", \"Gaia becomes the front door on port 1714; North America moves behind the relay.\"], " +
            "\"problems\": [], \"warnings\": [], \"public_ports\": [1713, 1714, 1717], \"bot\": {\"profile\": \"x\", \"servers\": {}, \"restart\": true}}}");
        Require(doorPlan.Ok && !doorPlan.Accepted && doorPlan.Steps.Count == 2 && doorPlan.BotRestart && GroupPorts.Describe(doorPlan).StartsWith("What will happen:")
            && GroupPorts.Describe(doorPlan).EndsWith("Nothing has changed yet."), "plan text: " + GroupPorts.Describe(doorPlan));
        var blocked = GroupPorts.ParsePlan(0, "{\"ok\": true, \"applied\": false, \"plan\": {\"steps\": [\"Moon: port 1719 -> 1714.\"], \"problems\": [\"region moon needs a unique port from 1024 to 65535\"], \"warnings\": []}}");
        Require(blocked.Ok && blocked.Problems.Count == 1 && GroupPorts.Describe(blocked).StartsWith("This cannot run yet:") && !GroupPorts.Describe(blocked).Contains("Nothing has changed yet"), "blocked plan text");
        Require(GroupPorts.ParsePlan(0, "{\"ok\": true, \"accepted\": true, \"operation\": \"ab\", \"plan\": {\"steps\": [], \"problems\": []}}").Accepted, "accepted plan");
        var refusedPlan = GroupPorts.ParsePlan(1, "{\"ok\": false, \"refused\": \"a TUTORIAL region cannot be the front door\"}");
        Require(!refusedPlan.Ok && GroupPorts.Describe(refusedPlan) == "Cannot do that: a TUTORIAL region cannot be the front door", "refused plan text");
        Require(!GroupPorts.ParsePlan(0, "{\"ok\": true}").Ok, "an answer without a plan (an older checkout) is not a plan");
        // Player activity window (PlayerActivity, shard_group.py activity): a read-only report for the whole group.
        Require(PlayerActivity.Step(host.Control!).ArgumentList.SequenceEqual(
            new[] { "-I", "-B", shard, "--config", groupConfig, "activity" }), "player activity argv");
        var activity = PlayerActivity.Parse(0, "noise\n{\"ok\": true, \"db\": \"D:/x/player-activity.sqlite\", \"read\": 12, \"recording\": [\"gaia\", \"<b>\"], " +
            "\"off\": [\"europe\"], \"active\": {\"day\": 3, \"week\": 9, \"month\": 20}, \"text\": \"Player activity\\nActive players: 3 today\\u0007\"}");
        Require(activity.Ok && activity.Recording.SequenceEqual(["gaia"]) && activity.Off.SequenceEqual(["europe"]) && activity.Read == 12
            && activity.ActiveToday == 3 && activity.ActiveWeek == 9 && activity.Text == "Player activity" + Environment.NewLine + "Active players: 3 today"
            && PlayerActivity.Describe(activity).StartsWith("Recording: gaia. Off: europe."), "player activity parse");
        Require(PlayerActivity.Describe(PlayerActivity.Parse(0, "{\"ok\": true, \"recording\": [], \"off\": [\"gaia\"], \"text\": \"\"}")).Contains("PLAYER_ACTIVITY 1"), "player activity off hint");
        Require(!PlayerActivity.Parse(1, "{\"ok\": false, \"refused\": \"player activity covers the whole group\"}").Ok && !PlayerActivity.Parse(1, "").Ok, "player activity refusal");
        // Player records window (PlayerRecords, shard_group.py records): summary, one player, search, export.
        Require(PlayerRecords.Step(host.Control!).ArgumentList.SequenceEqual(new[] { "-I", "-B", shard, "--config", groupConfig, "records" }), "records argv");
        Require(PlayerRecords.Step(host.Control!, ckey: " Bob Smith ").ArgumentList.TakeLast(2).SequenceEqual(new[] { "--ckey", "Bob Smith" }), "records ckey argv");
        Require(PlayerRecords.Step(host.Control!, search: "10.0.0.1").ArgumentList.TakeLast(2).SequenceEqual(new[] { "--search", "10.0.0.1" }), "records search argv");
        try { PlayerRecords.Step(host.Control!, ckey: "a", search: "b"); throw new Exception("two record requests accepted"); } catch (ArgumentException) { assertions++; }
        try { PlayerRecords.Step(host.Control!, ckey: "--export"); throw new Exception("a flag accepted as a key"); } catch (ArgumentException) { assertions++; }
        try { PlayerRecords.Step(host.Control!, export: "records.json"); throw new Exception("a relative export path accepted"); } catch (ArgumentException) { assertions++; }
        var records = PlayerRecords.Parse(0, "noise\n{\"ok\": true, \"db\": \"D:/x/coordinator.sqlite\", \"text\": \"2 players have records\\ngaia: old notes copied\\u0007\"}");
        Require(records.Ok && records.Text == "2 players have records" + Environment.NewLine + "gaia: old notes copied" && records.File == null, "records parse");
        var exported = PlayerRecords.Parse(0, "{\"ok\": true, \"exported\": 12, \"file\": \"D:/x/records.json\", \"text\": \"Exported 12 records\"}");
        Require(exported.Ok && exported.Exported == 12 && exported.File == "D:/x/records.json", "records export parse");
        Require(!PlayerRecords.Parse(1, "{\"ok\": false, \"refused\": \"give a player key\"}").Ok && !PlayerRecords.Parse(1, "").Ok, "records refusal");
        // AI characters window (AgentRuns, shard_group.py agents): status, stop one run, restart one watcher.
        Require(AgentRuns.Step(host.Control!).ArgumentList.SequenceEqual(new[] { "-I", "-B", shard, "--config", groupConfig, "agents" }), "agents argv");
        Require(AgentRuns.Step(host.Control!, stopRun: 156612).ArgumentList.TakeLast(2).SequenceEqual(new[] { "--stop-run", "156612" }), "agents stop argv");
        Require(AgentRuns.Step(host.Control!, restartWatcher: 65704).ArgumentList.TakeLast(2).SequenceEqual(new[] { "--restart-watcher", "65704" }), "agents restart argv");
        try { AgentRuns.Step(host.Control!, stopRun: 1, restartWatcher: 2); throw new Exception("two agent actions accepted"); } catch (ArgumentException) { assertions++; }
        try { AgentRuns.Step(host.Control!, stopRun: 0); throw new Exception("pid 0 accepted"); } catch (ArgumentException) { assertions++; }
        var agents = AgentRuns.Parse(0, "noise\n{\"ok\": true, \"watchers\": [{\"pid\": 65704, \"agent\": \"ada\", \"port\": \"1714\", \"restartable\": true, " +
            "\"runs\": [{\"pid\": 156612, \"character\": \"[0x3000135]\", \"stalled\": true, \"idle_s\": 900, \"needs\": \"thirst 98\"}, {\"pid\": \"x\"}]}], " +
            "\"text\": \"Watcher for agent ada\\n  STALLED\\u0007\"}");
        Require(agents.Ok && agents.Watchers.Count == 1 && agents.Watchers[0].Restartable && agents.Watchers[0].Runs.Count == 1
            && agents.Watchers[0].Runs[0] is { Pid: 156612, Stalled: true, IdleSeconds: 900, Needs: "thirst 98" }
            && agents.Text == "Watcher for agent ada" + Environment.NewLine + "  STALLED"
            && AgentRuns.Label(agents.Watchers[0], agents.Watchers[0].Runs[0]) == "ada [0x3000135] (pid 156612) - stalled", "agents parse");
        var selectedWatcher = agents.Watchers.Single();
        var selectedRun = selectedWatcher.Runs.Single();
        var otherWatcher = new AgentRuns.Watcher(201, "other", "1714", true,
            [new AgentRuns.Run(202, "Other character", false, 4, "")]);
        var selectedChoice = AgentRuns.Choices([otherWatcher, selectedWatcher])[1];
        var recoveredChoices = AgentRuns.Choices([otherWatcher,
            selectedWatcher with { Runs = [selectedRun with { Stalled = false, IdleSeconds = 2 }] }]);
        var recoveredIndex = AgentRuns.SelectionIndex(recoveredChoices, selectedChoice);
        Require(recoveredIndex == 1 && recoveredChoices[recoveredIndex].Run?.Pid == selectedRun.Pid,
            $"refresh selected a different run after the stalled label changed (index {recoveredIndex})");
        Require(AgentRuns.Step(host.Control!, stopRun: recoveredChoices[recoveredIndex].Run!.Pid).ArgumentList
            .TakeLast(2).SequenceEqual(["--stop-run", "156612"]), "the refreshed Stop run action targeted a different run");
        Require(AgentRuns.SelectionIndex(AgentRuns.Choices([otherWatcher]), selectedChoice) == -1,
            "refresh silently selected another run after the chosen run exited");
        Require(AgentRuns.SelectionIndex(recoveredChoices, null) == -1, "refresh replaced a cleared selection");
        var agentsRefused = AgentRuns.Parse(1, "{\"ok\": false, \"refused\": \"pid 5 is not an AI character run on this host\"}");
        Require(!agentsRefused.Ok && agentsRefused.Error == "Refused: pid 5 is not an AI character run on this host" && !AgentRuns.Parse(1, "").Ok, "agents refusal");
        var groupStep = LocalHosting.GroupStep(host.Control!, "stop");
        Require(groupStep.FileName == python && groupStep.CreateNoWindow && !groupStep.UseShellExecute && groupStep.RedirectStandardInput &&
            groupStep.ArgumentList.SequenceEqual(new[] { "-I", "-B", shard, "--config", groupConfig, "stop" }), "group argv changed: " + string.Join(" ", groupStep.ArgumentList));
        try { LocalHosting.GroupStep(host.Control!, "adopt"); throw new Exception("unsupported group action accepted"); } catch (ArgumentException) { assertions++; }
        foreach (var bad in new[] { "config-migrate", "enrol" })
            try { LocalHosting.GroupStep(host.Control!, bad, "gaia"); throw new Exception("unsupported group action accepted: " + bad); } catch (ArgumentException) { assertions++; }
        foreach (var one in new[] { "freeze", "thaw", "stage", "setup" })
            Require(LocalHosting.GroupStep(host.Control!, one, "moon").ArgumentList.SequenceEqual(new[] { "-I", "-B", shard, "--config", groupConfig, one, "--region", "moon" }), "one-region " + one + " argv");
        var deployStep = LocalHosting.GroupScriptStep(host.Control!, "deploy");
        Require(deployStep.FileName.EndsWith("cmd.exe", StringComparison.OrdinalIgnoreCase) && deployStep.CreateNoWindow && deployStep.RedirectStandardOutput && deployStep.RedirectStandardInput &&
            deployStep.ArgumentList.SequenceEqual(new[] { "/d", "/c", deploy }), "deploy step changed");
        Require(LocalHosting.GroupScriptStep(host.Control!, "restart-host").ArgumentList.Last() == restartHost, "restart-host step changed");
        Require(LocalHosting.GroupScriptStep(host.Control!, "start-host").ArgumentList.SequenceEqual(new[] { "/d", "/c", restartHost, "start" })
            && LocalHosting.LimitOf(LocalHosting.GroupScriptStep(host.Control!, "start-host")) == LocalHosting.RequestLimit
            && LocalHosting.LimitOf(LocalHosting.GroupScriptStep(host.Control!, "deploy")) == LocalHosting.DeployLimit, "start-host step and script limits");
        Require(LocalHosting.GroupScriptStep(host.Control!, "deploy", resume: true).ArgumentList.SequenceEqual(new[] { "/d", "/c", deploy, "continue" }), "deploy continue step changed");
        try { LocalHosting.GroupScriptStep(host.Control!, "restart-host", resume: true); throw new Exception("restart-host continue accepted"); } catch (ArgumentException) { assertions++; }
        Require(LocalHosting.GroupScriptStep(host.Control!, "deploy", true, ["gaia", "mars"]).ArgumentList.SequenceEqual(new[] { "/d", "/c", deploy, "continue", "gaia", "mars" })
            && LocalHosting.GroupScriptStep(host.Control!, "deploy", regions: ["gaia"]).ArgumentList.SequenceEqual(new[] { "/d", "/c", deploy, "gaia" }), "deploy for chosen regions");
        foreach (var bad in new[] { "&calc", "Gaia", "-x x" }) {
            try { LocalHosting.GroupScriptStep(host.Control!, "deploy", regions: [bad]); throw new Exception("bad deploy region accepted: " + bad); } catch (ArgumentException) { assertions++; }
        }
        try { LocalHosting.GroupScriptStep(host.Control!, "restart-host", regions: ["gaia"]); throw new Exception("restart-host regions accepted"); } catch (ArgumentException) { assertions++; }
        Require(LocalHosting.GroupScriptStep(host.Control!, "deploy", regions: ["gaia"], skipWarning: true).ArgumentList.SequenceEqual(new[] { "/d", "/c", deploy, "skip-warning", "gaia" })
            && LocalHosting.GroupScriptStep(host.Control!, "deploy", skipWarning: true).ArgumentList.SequenceEqual(new[] { "/d", "/c", deploy, "skip-warning" }), "deploy without the players' countdown");
        try { LocalHosting.GroupScriptStep(host.Control!, "restart-host", skipWarning: true); throw new Exception("restart-host skip-warning accepted"); } catch (ArgumentException) { assertions++; }
        File.WriteAllText(groupConfig, "{\"group\": \"earth\", \"mainland\": \"gaia\", \"regions\": [{\"id\": \"railyard\", \"name\": \"Rail Yard\"}, {\"id\": \"gaia\", \"name\": \"Gaia\"}, {\"id\": \"Bad Id\", \"name\": \"x\"}, {\"id\": \"mars\", \"name\": \"Mars\"}]}");
        var listed = LocalHosting.GroupRegions(host.Control!.Group!);
        Require(listed.SequenceEqual(new[] { new LocalHosting.GroupRegion("railyard", "Rail Yard", false), new LocalHosting.GroupRegion("gaia", "Gaia", true), new LocalHosting.GroupRegion("mars", "Mars", false) }),
            "group regions: " + string.Join(" | ", listed));
        File.WriteAllText(groupConfig, "{\"root\": \"" + dir.Replace("\\", "/") + "/regions\", \"regions\": [{\"id\": \"gaia\", \"name\": \"Gaia\", \"port\": 1714, \"transfer_port\": 1724}, {\"id\": \"mars\", \"name\": \"Mars\", \"port\": 99999}]}");
        var ported = LocalHosting.GroupRegions(host.Control!.Group!);
        Require(ported[0].Mainland && ported[0].Port == 1714 && ported[0].TransferPort == 1724, "the first region is the default mainland, with its ports");
        Require(ported[1].Port == 0 && ported[1].TransferPort == 0, "an out-of-range port was kept");
        // host.json's own server on a region's port (the earth Gateway's 1714) is that region: its stale
        // single-server entry is retired. Elsewhere it stays a server of its own; without a group it is the only one.
        Require(LocalHosting.ServerIsRegion(host with { Port = 1714 }, ported), "a server on a region's port kept its own entry");
        Require(!LocalHosting.ServerIsRegion(host with { Port = 1730 }, ported), "a server beside the group lost its entry");
        Require(!LocalHosting.ServerIsRegion(host with { Port = 1714, Control = host.Control! with { Group = null } }, ported), "a server without a group lost its entry");
        Require(!LocalHosting.ServerIsRegion(host with { Port = 1714 }, [new LocalHosting.GroupRegion("mars", "Mars", false)]), "a region with no port matched the server");
        Require(LocalHosting.RegionLog(host.Control!.Group!, "mars") == Path.Combine(Path.GetFullPath(Path.Combine(dir, "regions")), "mars", "logs", "world.log"), "region log path");
        try { LocalHosting.RegionLog(host.Control!.Group!, "../gaia"); throw new Exception("bad region id accepted for a log"); } catch (ArgumentException) { assertions++; }
        File.WriteAllText(groupConfig, "{\"regions\": [{\"id\": \"gaia\", \"name\": \"Gaia\"}]}");
        Require(LocalHosting.RegionLog(host.Control!.Group!, "gaia") == null, "a log without a group root");
        File.WriteAllText(groupConfig, "{\"regions\": []}");
        Reject(() => LocalHosting.GroupRegions(host.Control!.Group!), "a group with no regions");
        // Host settings live in the group's overlays, never in the checkout a pull updates.
        var sharedOverlay = Path.Combine(dir, "overlay", "shared");
        var gaiaOverlay = Path.Combine(dir, "overlay", "gaia");
        Directory.CreateDirectory(Path.Combine(gaiaOverlay, "config"));
        foreach (var name in new[] { "account_signin.json", "config.txt", "config.txt.migrated", "config.local.txt.previous", "config.txt.bak-20261106", "transfer-token.txt", "kestrel.dll" })
            File.WriteAllText(Path.Combine(gaiaOverlay, "config", name), "{}");
        File.WriteAllText(groupConfig, JsonSerializer.Serialize(new { overlay = sharedOverlay, regions = new object[] {
            new { id = "gaia", name = "Gaia", overlay = gaiaOverlay }, new { id = "mars", name = "Mars" }, new { id = "moon", overlay = "relative" } } }));
        // Players' warning: the group config's shutdown_warning_seconds, defaulting to two minutes.
        Require(HostSettings.ShutdownWarningSeconds(host.Control!.Group!) == HostSettings.DefaultShutdownWarningSeconds, "default players' warning");
        HostSettings.SetShutdownWarningSeconds(host.Control!.Group!, 300);
        Require(HostSettings.ShutdownWarningSeconds(host.Control!.Group!) == 300 && HostSettings.Locations(host.Control!.Group!).Count == 2,
            "players' warning saved, other settings kept");
        Reject(() => HostSettings.SetShutdownWarningSeconds(host.Control!.Group!, 3601), "a warning over an hour");
        // Update when empty: on unless the group config says false; turning it on makes the group follow origin/master.
        Require(HostSettings.UpdateWhenEmpty(host.Control!.Group!) && !HostSettings.FollowsRemote(host.Control!.Group!), "update when empty on by default");
        Require(!HostSettings.SetUpdateWhenEmpty(host.Control!.Group!, false) && !HostSettings.UpdateWhenEmpty(host.Control!.Group!), "update when empty off");
        Require(HostSettings.SetUpdateWhenEmpty(host.Control!.Group!, true) && HostSettings.UpdateWhenEmpty(host.Control!.Group!)
            && HostSettings.FollowsRemote(host.Control!.Group!) && !HostSettings.SetUpdateWhenEmpty(host.Control!.Group!, true), "update when empty follows origin/master once");
        Require(HostSettings.ShutdownWarningSeconds(host.Control!.Group!) == 300 && HostSettings.Locations(host.Control!.Group!).Count == 2, "update when empty kept other settings");
        // Daily maintenance: off for a group that is not the live one, on at 03:00 for the live group that follows a remote.
        Require(HostSettings.DailyMaintenance(host.Control!.Group!) is { Enabled: false, Time: "03:00", WarningMinutes: 10, Persistent: true }, "maintenance off for a test group");
        HostSettings.SetDailyMaintenance(host.Control!.Group!, true, "04:30", 15);
        Require(HostSettings.DailyMaintenance(host.Control!.Group!) is { Enabled: true, Time: "04:30", WarningMinutes: 15 }
            && HostSettings.ShutdownWarningSeconds(host.Control!.Group!) == 300 && HostSettings.UpdateWhenEmpty(host.Control!.Group!), "maintenance saved, other settings kept");
        Reject(() => HostSettings.SetDailyMaintenance(host.Control!.Group!, true, "4:30", 15), "a time that is not HH:MM");
        Reject(() => HostSettings.SetDailyMaintenance(host.Control!.Group!, true, "24:00", 15), "an hour past 23");
        Reject(() => HostSettings.SetDailyMaintenance(host.Control!.Group!, true, "03:00", 61), "a countdown over an hour");
        using (var daily = JsonDocument.Parse("{\"enabled\": true, \"persistent\": true, \"next\": \"2026-11-23 03:00\", \"running\": false, "
                + "\"last\": {\"day\": \"2026-11-22\", \"phase\": \"done with problems\", \"revision\": \"" + new string('b', 40) + "\", "
                + "\"result\": {\"problems\": {\"moon\": \"handover failed (the old world plays on): low memory\"}}}}"))
            Require(LocalHosting.DescribeMaintenance(daily.RootElement) == "Daily maintenance next at 2026-11-23 03:00. Last run 2026-11-22 onto bbbbbbbb: "
                + "done with problems: moon (handover failed (the old world plays on): low memory).", "maintenance status line");
        using (var tdm = JsonDocument.Parse("{\"enabled\": false, \"persistent\": false}"))
            Require(LocalHosting.DescribeMaintenance(tdm.RootElement).Contains("between rounds"), "TDM groups do not use daily maintenance");
        Require(LocalHosting.GroupStep(host.Control!, "match-mainland").ArgumentList.Last() == "match-mainland"
            && LocalHosting.LimitOf(LocalHosting.GroupStep(host.Control!, "match-mainland")) == LocalHosting.RequestLimit,
            "match mainland requests detached group action");
        try { LocalHosting.GroupStep(host.Control!, "match-mainland", "gaia"); throw new Exception("match mainland accepted a single region"); } catch (ArgumentException) { assertions++; }
        Require(LocalHosting.ParseGroup("match-mainland", 0, "{\"accepted\": true, \"action\": \"match-mainland\", \"pid\": 5, \"ok\": true}").Message.StartsWith("Mainland match requested"),
            "match mainland request answer");
        Require(!LocalHosting.ParseGroup("match-mainland", 0, "{\"ok\": true}").Ok,
            "an incomplete host reply cannot claim the match started");
        Require(LocalHosting.ParseGroup("maintenance", 0, "{\"accepted\": true, \"action\": \"maintenance\", \"pid\": 5, \"ok\": true}").Message.StartsWith("Daily maintenance started"),
            "run maintenance now answer");
        // Start region: the mainland unless start_region names another; never a kind nobody can start in.
        File.WriteAllText(groupConfig, "{\"mainland\": \"northamerica\", \"shutdown_warning_seconds\": 60, \"regions\": [{\"id\": \"northamerica\", \"name\": \"North America\", \"kind\": \"SURFACE\"}, "
            + "{\"id\": \"gaia\", \"name\": \"Gaia\", \"kind\": \"SURFACE\"}, {\"id\": \"orbit\", \"name\": \"Orbit\", \"kind\": \"ORBIT\"}, {\"id\": \"tutorial\", \"kind\": \"TUTORIAL\"}, "
            + "{\"id\": \"gateway\", \"name\": \"Gateway\", \"kind\": \"GATEWAY\"}]}");
        var startRegion = HostSettings.StartRegion(host.Control!.Group!);
        Require(startRegion.Mainland == "northamerica" && startRegion.Current == "northamerica"
            && startRegion.Choices.Select(choice => choice.Id + "=" + choice.Name).SequenceEqual(new[] { "northamerica=North America", "gaia=Gaia" }), "start region choices");
        HostSettings.SetStartRegion(host.Control!.Group!, "gaia");
        Require(HostSettings.StartRegion(host.Control!.Group!).Current == "gaia" && HostSettings.ShutdownWarningSeconds(host.Control!.Group!) == 60, "start region saved, other settings kept");
        Reject(() => HostSettings.SetStartRegion(host.Control!.Group!, "orbit"), "an orbit start region");
        Reject(() => HostSettings.SetStartRegion(host.Control!.Group!, "atlantis"), "an unknown start region");
        HostSettings.SetStartRegion(host.Control!.Group!, "northamerica");
        Require(!File.ReadAllText(groupConfig).Contains("start_region") && HostSettings.StartRegion(host.Control!.Group!).Current == "northamerica", "start region back on the mainland");
        // Travel starts: every land but the gateway is listed; unticked ones are kept down (keep_down), other settings kept.
        Require(HostSettings.TravelStarts(host.Control!.Group!).Select(region => region.Id + "=" + region.KeptDown).SequenceEqual(new[] {
            "northamerica=False", "gaia=False", "orbit=False", "tutorial=False" }), "travel starts list every land but the gateway");
        HostSettings.SetKeptDown(host.Control!.Group!, new[] { "gaia", "gateway" });
        Require(HostSettings.TravelStarts(host.Control!.Group!).Where(region => region.KeptDown).Select(region => region.Id).SequenceEqual(new[] { "gaia" })
            && !File.ReadAllText(groupConfig).Contains("\"keep_down\": false") && HostSettings.ShutdownWarningSeconds(host.Control!.Group!) == 60, "gaia kept down, the gateway never");
        HostSettings.SetKeptDown(host.Control!.Group!, Array.Empty<string>());
        Require(!File.ReadAllText(groupConfig).Contains("keep_down"), "nothing kept down");
        var configTime = File.GetLastWriteTimeUtc(groupConfig);
        var sawConflict = false;
        try {
            HostSettings.SetKeptDown(host.Control!.Group!, new RegionsChangedDuringSave(() => {
                HostSettings.SetShutdownWarningSeconds(host.Control!.Group!, 180);
                File.SetLastWriteTimeUtc(groupConfig, configTime);
            }));
        } catch (IOException e) when (e.Message.Contains("changed by something else while saving")) {
            sawConflict = true;
        }
        Require(sawConflict && HostSettings.ShutdownWarningSeconds(host.Control!.Group!) == 180
            && !HostSettings.TravelStarts(host.Control!.Group!).Any(region => region.KeptDown),
            "travel-start save refuses to overwrite a newer group file, even with the same timestamp");
        HostSettings.SetKeptDown(host.Control!.Group!, ["gaia"]);
        Require(HostSettings.TravelStarts(host.Control!.Group!).Single(region => region.Id == "gaia").KeptDown
            && HostSettings.ShutdownWarningSeconds(host.Control!.Group!) == 180,
            "retry uses the current file and preserves the other setting");
        HostSettings.SetKeptDown(host.Control!.Group!, []);
        HostSettings.SetShutdownWarningSeconds(host.Control!.Group!, 60);
        // Ready lands: on with 15 minutes by default; saved values read back, other settings kept.
        Require(HostSettings.Readiness(host.Control!.Group!) == (true, 15), "ready lands on, 15 minutes by default");
        HostSettings.SetReadiness(host.Control!.Group!, false, 30);
        Require(HostSettings.Readiness(host.Control!.Group!) == (false, 30) && HostSettings.ShutdownWarningSeconds(host.Control!.Group!) == 60, "ready lands saved");
        Reject(() => HostSettings.SetReadiness(host.Control!.Group!, true, 1441), "cold storage over a day");
        File.WriteAllText(groupConfig, JsonSerializer.Serialize(new { overlay = sharedOverlay, shutdown_warning_seconds = 300, update_when_empty = true, fetch = "origin", regions = new object[] {
            new { id = "gaia", name = "Gaia", overlay = gaiaOverlay }, new { id = "mars", name = "Mars" }, new { id = "moon", overlay = "relative" } } }));
        var places = HostSettings.Locations(host.Control!.Group!);
        Require(places.Select(place => (place.Label, place.Folder, place.Region)).SequenceEqual(new[] {
            ("Every region (shared)", Path.GetFullPath(sharedOverlay), (string?)null), ("Gaia only", Path.GetFullPath(gaiaOverlay), "gaia") }),
            "host settings locations: " + string.Join(" | ", places));
        Require(HostSettings.Files(places[1]).SequenceEqual(new[] { HostSettings.LocalConfig, "config/host.txt", "config/account_signin.json", "config/config.txt" }),
            "host settings files: " + string.Join(", ", HostSettings.Files(places[1])));
        Require(HostSettings.Files(places[0]).SequenceEqual(HostSettings.Offered) && HostSettings.Read(places[0], HostSettings.LocalConfig) == "",
            "a missing overlay folder offers the usual files, empty");
        HostSettings.Save(places[0], HostSettings.LocalConfig, "# shared\nDAYNIGHT_CLIENT_TINT\n#SKIP_PERSISTENCE_SAVING\n");
        HostSettings.Save(places[0], HostSettings.LocalConfig, "WEBHOOK_ADDRESS http://127.0.0.1\n");
        HostSettings.Save(places[0], HostSettings.LocalConfig, "WEBHOOK_ADDRESS http://127.0.0.1\n");
        Require(HostSettings.Read(places[0], HostSettings.LocalConfig) == "WEBHOOK_ADDRESS http://127.0.0.1\n"
            && File.ReadAllText(Path.Combine(sharedOverlay, "config", "config.local.txt.previous")).Contains("DAYNIGHT_CLIENT_TINT"), "save keeps the previous version");
        Require(HostSettings.WithSetting("# shared\nWEBHOOK_KEY k\n#BUG_REPORT_GITHUB_TOKEN old\nbug_report_github_token older\n", HostSettings.BugReportToken, "github_pat_new")
            == "# shared\nWEBHOOK_KEY k\nBUG_REPORT_GITHUB_TOKEN github_pat_new\n", "bug report token replaces the old lines in place");
        Require(HostSettings.WithSetting("WEBHOOK_KEY k", HostSettings.BugReportToken, " ghp_x ") == "WEBHOOK_KEY k\nBUG_REPORT_GITHUB_TOKEN ghp_x\n"
            && HostSettings.WithSetting("", HostSettings.BugReportToken, "ghp_x") == "BUG_REPORT_GITHUB_TOKEN ghp_x\n", "bug report token is appended");
        Require(HostSettings.TokenValid("github_pat_11AAAAAAAAAAAAAAAAAAAA") && !HostSettings.TokenValid("short")
            && !HostSettings.TokenValid("github_pat_with space inside it"), "bug report token format");
        Require(HostSettings.Problem(HostSettings.LocalConfig, HostSettings.WithSetting("", HostSettings.BugReportToken, "ghp_x")) == null, "the token line is a valid setting");
        Reject(() => HostSettings.WithSetting("", "BAD KEY", "x"), "a setting name with a space");
        var withToken = "WEBHOOK_KEY k\nBUG_REPORT_GITHUB_TOKEN github_pat_secret\n";
        Require(HostSettings.HideSecrets(withToken) == "WEBHOOK_KEY k\nBUG_REPORT_GITHUB_TOKEN (hidden)\n"
            && !HostSettings.HideSecrets(withToken).Contains("github_pat_secret"), "the editor never shows the token");
        Require(HostSettings.RestoreSecrets("WEBHOOK_KEY other\nBUG_REPORT_GITHUB_TOKEN (hidden)\n", withToken)
            == "WEBHOOK_KEY other\nBUG_REPORT_GITHUB_TOKEN github_pat_secret\n", "saving puts the hidden token back");
        Require(HostSettings.RestoreSecrets("WEBHOOK_KEY k\n", withToken) == "WEBHOOK_KEY k\n", "deleting the hidden line removes the token");
        var bothTokens = "BUG_REPORT_GITHUB_TOKEN github_pat_issues\nBUG_REPORT_SCREENSHOT_REPO Civ13/shots\nbug_report_screenshot_token github_pat_pictures\n";
        var shownBoth = HostSettings.HideSecrets(bothTokens);
        Require(shownBoth == "BUG_REPORT_GITHUB_TOKEN (hidden)\nBUG_REPORT_SCREENSHOT_REPO Civ13/shots\nBUG_REPORT_SCREENSHOT_TOKEN (hidden)\n"
            && !shownBoth.Contains("github_pat_"), "the screenshot token is hidden too");
        Require(HostSettings.RestoreSecrets(shownBoth, bothTokens) == bothTokens, "each hidden token gets its own value back");
        Require(HostSettings.WithSetting(bothTokens, HostSettings.ScreenshotToken, "github_pat_new")
            == "BUG_REPORT_GITHUB_TOKEN github_pat_issues\nBUG_REPORT_SCREENSHOT_REPO Civ13/shots\nBUG_REPORT_SCREENSHOT_TOKEN github_pat_new\n",
            "setting the screenshot token leaves the issue token alone");
        Require(HostSettings.Problem(HostSettings.LocalConfig, "OK 1\n=bad\n") == "Line 2 is not a setting (\"KEY value\", \"KEY\" or \"#KEY\").", "bad override line");
        Require(HostSettings.Problem("config/account_signin.json", "{") is { } jsonProblem && jsonProblem.StartsWith("Not valid JSON"), "bad JSON");
        Reject(() => HostSettings.Save(places[1], "config/account_signin.json", "{"), "invalid JSON saved");
        Reject(() => HostSettings.Save(places[1], "config/transfer-token.txt", "x"), "a file setup writes");
        Reject(() => HostSettings.Save(places[1], "../outside.txt", "x"), "a path outside the overlay");
        // Hub names: only the SERVER_NAME line of config.local.txt changes; an empty name removes it.
        Require(HostSettings.WithServerName("WEBHOOK_KEY k\n#SERVER_NAME\nserver_name Old\n", " Civ13 - Gaia ") == "WEBHOOK_KEY k\nSERVER_NAME Civ13 - Gaia\n", "hub name replaces old lines in place");
        Require(HostSettings.WithServerName("WEBHOOK_KEY k", "Civ13") == "WEBHOOK_KEY k\nSERVER_NAME Civ13\n", "hub name is appended");
        Require(HostSettings.WithServerName("# keep me\nSERVER_NAME Old\nWEBHOOK_KEY k\n#SERVER_NAME\n", "") == "# keep me\nWEBHOOK_KEY k\n", "an empty hub name removes its lines");
        Require(HostSettings.WithServerName("SERVER_NAME Old\n", " ") == "", "removing the only line leaves an empty file");
        Require(HostSettings.Problem(HostSettings.LocalConfig, HostSettings.WithServerName("", "Civ13 Gaia (EU) #1")) == null, "the hub name line is a valid setting");
        foreach (var bad in new[] { "Val's world", "say \"hi\"", "a\\b", "<b>x</b>", "#hidden", "tab\there", new string('x', HostSettings.ServerNameLength + 1) })
            Require(HostSettings.ServerNameProblem(bad) != null, "bad hub name accepted: " + bad);
        Reject(() => HostSettings.WithServerName("", "Val's"), "a hub name with a quote saved");
        Require(HostSettings.SettingValue("SERVER_NAME A\n#SERVER_NAME B\n# SERVER_NAME C\nserver_name  D \n", HostSettings.ServerName) == "D"
            && HostSettings.SettingValue("#SERVER_NAME A\n", HostSettings.ServerName) == null, "setting value as the game reads it");
        File.WriteAllText(groupConfig, JsonSerializer.Serialize(new { root = Path.Combine(dir, "regions"), regions = new object[] { new { id = "gaia" } } }));
        Require(HostSettings.RegionServerName(host.Control!.Group!, "mars") == null, "a region not set up has no hub name");
        Directory.CreateDirectory(Path.Combine(dir, "regions", "gaia", "config"));
        File.WriteAllText(Path.Combine(dir, "regions", "gaia", "config", "config.txt"), "#SERVER_NAME x\n");
        Require(HostSettings.RegionServerName(host.Control!.Group!, "gaia") == HostSettings.DefaultServerName, "no active line falls back to the game default");
        File.WriteAllText(Path.Combine(dir, "regions", "gaia", "config", "config.txt"), "SERVER_NAME Civilization 13\nSERVER_NAME Civ13 Gaia\n");
        Require(HostSettings.RegionServerName(host.Control!.Group!, "gaia") == "Civ13 Gaia", "the merged region config's hub name");
        try { HostSettings.RegionServerName(host.Control!.Group!, "../gaia"); throw new Exception("bad region id accepted for a hub name"); } catch (ArgumentException) { assertions++; }
        Require(LocalHosting.GroupStep(host.Control!, "config-apply", "gaia").ArgumentList.SequenceEqual(new[] { "-I", "-B", shard, "--config", groupConfig, "config-apply", "--region", "gaia" }), "config-apply argv");
        var applied = LocalHosting.ParseGroup("config-apply", 0, "{\"done\": {\"gaia\": {\"copied\": [\"config/config.local.txt\"], \"running\": true}, \"mars\": {\"copied\": [], \"running\": false}}, \"refused\": {\"moon\": \"the region is not set up\"}, \"ok\": true}");
        Require(applied is { Ok: true, Busy: false } && applied.Message == "gaia: 1 file written (running: used from its next restart). mars: already current. Refused: moon: the region is not set up.",
            "config-apply answer: " + applied.Message);
        File.WriteAllText(groupConfig, "");
        // Advance epoch: one epoch for the whole group, never per region; regions follow the mainland.
        Require(LocalHosting.GroupStep(host.Control!, "epoch", null, 9).ArgumentList.SequenceEqual(new[] { "-I", "-B", shard, "--config", groupConfig, "epoch", "--epoch", "9" }), "epoch argv");
        foreach (var (badRegion, badEpoch) in new (string?, int?)[] { (null, null), ("gaia", 9), (null, 10), (null, -1) })
            try { LocalHosting.GroupStep(host.Control!, "epoch", badRegion, badEpoch); throw new Exception($"bad epoch step accepted: {badRegion} {badEpoch}"); } catch (ArgumentException) { assertions++; }
        try { LocalHosting.GroupStep(host.Control!, "stop", null, 9); throw new Exception("an epoch on another action accepted"); } catch (ArgumentException) { assertions++; }
        var advanced = LocalHosting.ParseGroup("epoch", 0, "{\"epoch\": 9, \"name\": \"2026\", \"mainland\": \"gaia\", \"regions\": {\"gaia\": \"set\", \"moon\": \"current\", \"railyard\": \"asleep: follows the mainland when it wakes\"}, \"ok\": true}");
        Require(advanced is { Ok: true, Busy: false } && advanced.Message == "Epoch 2026: gaia: now 2026; moon: already at 2026 or later; railyard: asleep: follows the mainland when it wakes.", "epoch answer: " + advanced.Message);
        Require(LocalHosting.ParseGroup("epoch", 1, "{\"ok\": false, \"refused\": \"the mainland gaia is not awake; start or wake it first (every region follows its epoch)\"}").Message.StartsWith("Refused: the mainland gaia is not awake"), "epoch refusal");
        var withEpoch = LocalHosting.ParseGroup("status", 0, "{\"regions\": {\"gaia\": {\"name\": \"Gaia\", \"state\": \"awake\", \"region_view\": {\"players\": 0, \"epoch\": {\"ordinal\": 8, \"name\": \"2013\"}}}}, \"ok\": true}");
        Require(withEpoch.Message == "Group: Gaia: awake, epoch 2013.", "status epoch: " + withEpoch.Message);
        Require(LocalHosting.GroupStep(host.Control!, "kill", "gaia").ArgumentList.SequenceEqual(new[] { "-I", "-B", shard, "--config", groupConfig, "kill", "--region", "gaia" }), "one-region kill argv");
        Require(LocalHosting.GroupStep(host.Control!, "check-update").ArgumentList.Last() == "check-update", "group check-update not allowed");
        foreach (var bad in new[] { "--all", "Gaia", "", "a b", @"..\x", new string('a', 33) }) {
            try { LocalHosting.GroupStep(host.Control!, "kill", bad); throw new Exception("bad region id accepted: " + bad); } catch (ArgumentException) { assertions++; }
        }
        // deploy.bat exit 3: which regions did not save (still running, nothing under way) and why.
        var deployOutput = "[2/6] Saving and stopping every region...\n{\"accepted\": {\"railyard\": {\"accepted\": true}, \"mars\": {\"accepted\": true}}, \"refused\": {\"gaia\": \"the world is busy or not ready, so it cannot save now\", \"moon\": \"the server is not running\"}, \"ok\": true}\n" +
            "gaia failed: it is still running and not saving\n";
        var afterStop = "{\"group\": \"earth\", \"regions\": {" +
            "\"gaia\": {\"name\": \"Gaia\", \"state\": \"awake\", \"listening\": true, \"busy\": false, \"operation\": {\"action\": \"start\", \"phase\": \"done\", \"error\": null}}, " +
            "\"railyard\": {\"name\": \"Rail Yard\", \"state\": \"stopped\", \"listening\": false, \"busy\": false, \"operation\": {\"action\": \"stop\", \"phase\": \"stopped\", \"error\": null}}, " +
            "\"mars\": {\"name\": \"Mars\", \"state\": \"awake\", \"listening\": true, \"busy\": false, \"operation\": {\"action\": \"stop\", \"phase\": \"failed\", \"error\": \"the world reported a save error: disk full\"}}, " +
            "\"moon\": {\"name\": \"Moon\", \"state\": \"cold\", \"listening\": false, \"busy\": false}, " +
            "\"barren\": {\"name\": \"Still saving\", \"state\": \"awake\", \"listening\": true, \"busy\": true}}, \"ok\": true}";
        var unsaved = LocalHosting.UnsavedRegions(afterStop, deployOutput);
        Require(unsaved.Count == 2 && unsaved[0] == new LocalHosting.UnsavedRegion("gaia", "Gaia", "its save was refused: the world is busy or not ready, so it cannot save now")
            && unsaved[1] == new LocalHosting.UnsavedRegion("mars", "Mars", "the world reported a save error: disk full"),
            "unsaved regions: " + string.Join(" | ", unsaved));
        Require(LocalHosting.UnsavedRegions("Traceback", deployOutput).Count == 0 && LocalHosting.UnsavedRegions(afterStop, "").Count == 2, "unsaved garbage");
        Require(LocalHosting.UnsavedRegions("{\"regions\": {\"../x\": {\"listening\": true}}}", "").Count == 0, "unsafe region id offered for a kill");
        try { LocalHosting.GroupScriptStep(host.Control!, @"..\evil"); throw new Exception("unknown group script accepted"); } catch (ArgumentException) { assertions++; }
        File.Delete(deploy);
        Reject(() => LocalHosting.Load(launcher), "control.group without deploy.bat in the checkout");
        File.WriteAllText(deploy, "");
        var groupStatus = LocalHosting.ParseGroup("status", 0, "{\"group\": \"earth\", \"regions\": {\"gaia\": {\"name\": \"Gaia\", \"state\": \"awake\", \"busy\": false, \"world\": {\"ready\": 1, \"clients\": 5}, \"operation\": {\"action\": \"start\", \"phase\": \"done\", \"error\": null}}, \"railyard\": {\"name\": \"Rail Yard\", \"state\": \"stopped\", \"busy\": true, \"operation\": {\"action\": \"update\", \"phase\": \"compiling\", \"error\": null}}}, \"coordinator\": true, \"ok\": true}");
        Require(groupStatus.Ok && groupStatus.Busy && groupStatus.Message == "Group: Gaia: awake, 5 players, last start (done); Rail Yard: stopped, last update (compiling). Travel coordinator running.", "group status line: " + groupStatus.Message);
        // Staged builds and handovers: the status line shows the build beside each world, the standby during a handover.
        var stagedStatus = LocalHosting.ParseGroup("status", 0, "{\"regions\": {" +
            "\"gaia\": {\"name\": \"Gaia\", \"state\": \"awake\", \"stage\": {\"phase\": \"ready\", \"pending\": true}, \"operation\": {\"action\": \"handover\", \"phase\": \"loading the standby\"}, \"standby\": {\"port\": 1728, \"listening\": true}}, " +
            "\"railyard\": {\"name\": \"Rail Yard\", \"state\": \"asleep\", \"stage\": {\"phase\": \"waiting for another region's compile\"}}, " +
            "\"barren\": {\"name\": \"Mars\", \"state\": \"awake\", \"stage\": {\"phase\": \"failed\", \"error\": \"compile failed\"}}, " +
            "\"moon\": {\"name\": \"Moon\", \"state\": \"awake\", \"stage\": {\"phase\": \"current\"}, \"operation\": {\"action\": \"handover\", \"phase\": \"handed over\"}}}, \"ok\": true}");
        Require(stagedStatus.Ok && stagedStatus.Message == "Group: Gaia: awake, last handover (loading the standby), update built (ready to hand over), new build running beside it; " +
            "Rail Yard: asleep, building update (waiting for another region's compile); Mars: awake, update build failed: compile failed; Moon: awake, last handover (handed over).",
            "staged status line: " + stagedStatus.Message);
        Require(LocalHosting.GroupStep(host.Control!, "stage").ArgumentList.SequenceEqual(new[] { "-I", "-B", shard, "--config", groupConfig, "stage" })
            && LocalHosting.GroupStep(host.Control!, "handover", "gaia").ArgumentList.SequenceEqual(new[] { "-I", "-B", shard, "--config", groupConfig, "handover", "--region", "gaia" }), "stage and handover argv");
        Require(LocalHosting.ParseGroup("stage", 0, "{\"accepted\": {\"gaia\": {\"accepted\": true}}, \"refused\": {\"moon\": \"a build is already being staged\"}, \"ok\": true}").Message
            == "Building the update beside gaia... Refused: moon: a build is already being staged.", "stage line");
        // Update offline regions: stopped and asleep regions build the update, running ones are left alone.
        Require(LocalHosting.GroupStep(host.Control!, "update-offline").ArgumentList.SequenceEqual(new[] { "-I", "-B", shard, "--config", groupConfig, "update-offline" }), "update-offline argv");
        var offline = LocalHosting.ParseGroup("update-offline", 0, "{\"accepted\": {\"railyard\": {\"accepted\": true, \"state\": \"stopped\"}, "
            + "\"moon\": {\"accepted\": true, \"state\": \"asleep\"}}, \"skipped\": {\"gaia\": \"running\"}, \"ok\": true}");
        Require(offline.Ok && offline.Busy && offline.Message == "Building the latest update, one region at a time, for railyard (stopped: installs once built), "
            + "moon (asleep: installs while it sleeps). Left alone: gaia (running).", "update-offline line: " + offline.Message);
        var allRunning = LocalHosting.ParseGroup("update-offline", 0, "{\"accepted\": {}, \"skipped\": {\"gaia\": \"running\"}, \"ok\": true}");
        Require(allRunning.Ok && !allRunning.Busy && allRunning.Message == "No region needed updating while stopped or asleep. Left alone: gaia (running).", "update-offline none: " + allRunning.Message);
        var notInstalled = LocalHosting.ParseGroup("status", 0, "{\"regions\": {\"moon\": {\"name\": \"Moon\", \"state\": \"awake\", "
            + "\"stage\": {\"phase\": \"ready\", \"pending\": true, \"install\": \"not installed: the region started while its update was building\"}}}, \"ok\": true}");
        Require(notInstalled.Message == "Group: Moon: awake, update built (not installed: the region started while its update was building).", "update-offline status: " + notInstalled.Message);
        // The group status also tells staged updates, handovers, the watchdog and travel.
        var detailed = LocalHosting.ParseGroup("status", 0, "{\"group\": \"earth\", \"regions\": {"
            + "\"gaia\": {\"name\": \"Gaia\", \"state\": \"awake\", \"port\": 1714, \"stage\": {\"phase\": \"ready\", \"pending\": true}, \"standby\": {\"port\": 1728, \"listening\": true}, \"transfer_agent\": true}, "
            + "\"railyard\": {\"name\": \"Rail Yard\", \"state\": \"stopped\", \"port\": 1715, \"stage\": {\"phase\": \"compiling\"}, \"watchdog\": {\"gave_up\": 5, \"last_event\": \"crash\", \"restarts\": [1, 2, 3]}, \"transfer_agent\": false}, "
            + "\"barren\": {\"name\": \"Mars\", \"state\": \"awake\", \"stage\": {\"phase\": \"failed\", \"error\": \"compile failed\"}, \"watchdog\": {\"restarts\": [9], \"last_event\": \"hang\"}, \"region_view\": {\"error\": \"no matching shard_region answer\"}}, "
            + "\"moon\": {\"name\": \"Moon\", \"state\": \"asleep\", \"stage\": {\"phase\": \"current\"}}}, \"coordinator\": false, \"ok\": true}");
        Require(detailed.Ok && detailed.Message == "Group: Gaia: awake, port 1714, update built (ready to hand over), new build running beside it; "
            + "Rail Yard: stopped, port 1715, building update (compiling), watchdog gave up after repeated restarts (crash); start it by hand, travel agent not running; "
            + "Mars: awake, update build failed: compile failed, watchdog restarted it 1 time recently (last: hang), not answering as this region; Moon: asleep. "
            + "Travel coordinator is not running (a start or restart starts it).", "detailed group status: " + detailed.Message);
        // The Host tab's board: the same status as three separate answers per region (running, build, problem).
        var boardStatus = "noise\n{\"group\": \"earth\", \"regions\": {"
            + "\"gaia\": {\"name\": \"Gaia\", \"state\": \"awake\", \"listening\": true, \"port\": 1714, \"world\": {\"ready\": 1, \"clients\": 5}, \"operation\": {\"action\": \"start\", \"phase\": \"done\", \"error\": null}, \"stage\": {\"phase\": \"ready\", \"pending\": true}, \"transfer_agent\": true, \"region_view\": {\"epoch\": {\"ordinal\": 3}}}, "
            + "\"railyard\": {\"name\": \"Rail Yard\", \"state\": \"asleep\", \"stage\": {\"phase\": \"current\"}}, "
            + "\"barren\": {\"name\": \"Mars\", \"state\": \"stopped\", \"busy\": true, \"operation\": {\"action\": \"update\", \"phase\": \"compiling\", \"error\": null}, \"transfer_agent\": false}, "
            + "\"moon\": {\"name\": \"Moon\", \"state\": \"stopped\", \"operation\": {\"action\": \"update\", \"phase\": \"failed\", \"error\": \"compile failed:\\n  x.dm:1: error\"}, \"watchdog\": {\"gave_up\": 5, \"last_event\": \"crash\"}}, "
            + "\"orbit\": {\"name\": \"Orbit\", \"state\": \"awake\", \"world\": {\"ready\": 0, \"clients\": 0}, \"stage\": {\"phase\": \"failed\", \"error\": \"compile.lock is held\"}, \"transfer_agent\": false, \"region_view\": {\"error\": \"no answer\"}}, "
            + "\"island\": {\"name\": \"Island\", \"state\": \"cold\", \"stage\": {\"phase\": \"compiling\"}}, "
            + "\"sea\": {\"name\": \"Open Sea\", \"state\": \"awake\", \"world\": {\"ready\": 1, \"clients\": 1}, \"busy\": true, \"operation\": {\"action\": \"handover\", \"phase\": \"loading the standby\"}, \"standby\": {\"port\": 1728, \"listening\": true}, "
            + "\"stage\": {\"phase\": \"ready\", \"pending\": true, \"install\": \"not installed: the region started while its update was building\"}}, "
            + "\"lost\": {\"state\": \"unknown\", \"error\": \"config unreadable\"}}, \"coordinator\": false, \"ok\": true}";
        const string liveSha = "123456789abcdef0123456789abcdef012345678";
        const string stagedSha = "fedcba9876543210fedcba9876543210fedcba98";
        var buildReport = $$$"""{"state":"awake","listening":true,"world":{"revision":"{{{liveSha}}}","committed":1795831200},"stage":{"phase":"ready","pending":true,"revision":"{{{stagedSha}}}"}}""";
        RegionCard BuildCard(string report) {
            using var document = JsonDocument.Parse(report);
            return HostBoard.Card("gaia", "Gaia", true, document.RootElement, 3);
        }
        // A running region's update that waits for the mainland's live answer is not a failed build.
        using (var waiting = JsonDocument.Parse("{\"state\":\"awake\",\"listening\":true,\"world\":{\"ready\":1,\"clients\":2},\"transfer_agent\":true,"
            + "\"stage\":{\"phase\":\"failed\",\"retryable\":true,\"error\":\"the mainland did not confirm its active build; try again when it is ready\"}}")) {
            var card = HostBoard.Card("railyard", "Rail Yard", false, waiting.RootElement, 2);
            Require(card is { Build: RegionBuild.Behind, BuildText: "Update waiting" }
                && card.Problem == "Update waiting: the mainland did not confirm its active build; try again when it is ready."
                && card.Problems.Single().Severity == ProblemSeverity.Waiting, "mainland wait row: " + card.Describe());
        }
        // An update refused because the gateway moved on meanwhile waits too; any other refused update still failed.
        const string movedOn = "{\"state\":\"cold\",\"operation\":{\"action\":\"update\",\"phase\":\"failed\",\"retryable\":true,\"error\":\"the candidate must match the gateway build\"}}";
        var movedCard = BuildCard(movedOn);
        Require(movedCard.Problem == "Update waiting: the candidate must match the gateway build."
            && movedCard.Problems.Single().Severity == ProblemSeverity.Waiting, "gateway wait row: " + movedCard.Describe());
        var failedCard = BuildCard(movedOn.Replace("\"retryable\":true,", ""));
        Require(failedCard.Problem == "Update failed: the candidate must match the gateway build."
            && failedCard.Problems.Single().Severity == ProblemSeverity.NeedsYou, "failed update row: " + failedCard.Describe());
        var revisionCard = BuildCard(buildReport);
        var commitTime = DateTimeOffset.FromUnixTimeSeconds(1795831200);
        Require(revisionCard.Build == RegionBuild.Built && revisionCard.Revision?.Sha == liveSha
            && revisionCard.Revision.Describe(commitTime.AddHours(3)) == "commit 1234567 (3 hours ago)",
            "the running commit uses commit time rather than the staged revision or its deployment time");
        Require(revisionCard.Describe().Contains(liveSha) && !revisionCard.Describe().Contains(stagedSha),
            "the board tooltip exposes the full running SHA only");
        Require(BuildCard(buildReport.Replace("1795831200", "null")).Revision?.Describe(commitTime) == "commit 1234567 (age unknown)"
            && revisionCard.Revision?.Describe(commitTime.AddSeconds(-1)) == "commit 1234567 (age unknown)",
            "older host scripts and clock skew must not invent an age");
        Require(BuildCard(buildReport.Replace(liveSha, "not a valid SHA")).Revision == null
            && BuildCard(buildReport.Replace("awake", "asleep")).Revision == null
            && BuildCard(buildReport.Insert(1, "\"standby\":{\"listening\":true},")).Revision == null
            && BuildCard(buildReport.Insert(1, "\"region_view\":{\"error\":\"wrong region\"},")).Revision == null,
            "the board must not label an unverified or transitioning world as running a commit");

        var cachedRevisionCard = BuildCard(buildReport.Insert(1, "\"world_cached\":true,"));
        Require(cachedRevisionCard.Build == RegionBuild.Built && cachedRevisionCard.Revision?.Sha == liveSha
            && cachedRevisionCard.Revision.Describe(commitTime.AddHours(3)) == "last observed commit 1234567 (3 hours ago)"
            && !cachedRevisionCard.Describe().Contains(stagedSha), "cached running build must be labelled and kept distinct from staged");
        var needsVerification = BuildCard(buildReport.Replace("\"pending\":true", "\"pending\":null"));
        Require(needsVerification.BuildText == "Update staged" && needsVerification.Notes.Contains("verify handover readiness"),
            "an unverified stage must not disappear or be presented as ready for handover");
        var behindNow = HostBoard.RegionsBehind("{\"component\": \"server\", \"behind\": 3, \"regions\": {\"gaia\": {\"behind\": 3}, \"railyard\": {\"behind\": 0}, \"barren\": {\"behind\": 3}, \"moon\": {\"behind\": -1}, \"orbit\": \"x\"}, \"ok\": true}");
        Require(behindNow.Count == 3 && behindNow["gaia"] == 3 && behindNow["railyard"] == 0, "regions behind: " + behindNow.Count);
        Require(HostBoard.RegionsBehind("{\"ok\": false, \"regions\": {\"gaia\": {\"behind\": 3}}}").Count == 0 && HostBoard.RegionsBehind("Traceback").Count == 0, "a refused check counted");
        // Only the regions that hold an action lock or are being handed over lock their buttons; a region that is
        // merely loading its world, or whose last action failed, stays usable, and so does every other region.
        var busyNow = HostBoard.BusyRegions(boardStatus);
        Require(busyNow.SetEquals(["barren", "sea"]), "busy regions: " + string.Join(",", busyNow));
        Require(HostBoard.BusyRegions("{\"ok\": false, \"refused\": \"x\"}").Count == 0 && HostBoard.BusyRegions("Traceback").Count == 0, "busy regions from a refusal");
        Require(HostBoard.MaintenanceFinished("{\"ok\": true, \"regions\": {}, \"maintenance\": {\"last\": {\"finished\": 1796630644}}}") == 1796630644
            && HostBoard.MaintenanceFinished("{\"ok\": true, \"maintenance\": {\"last\": {\"finished\": null}}}") == null
            && HostBoard.MaintenanceFinished("{\"ok\": false, \"maintenance\": {\"last\": {\"finished\": 5}}}") == null
            && HostBoard.MaintenanceFinished("Traceback") == null, "the last maintenance run's end from group status");
        const string handover = """
            {"ok":true,"regions":{"a":{"state":"awake","standby":{"port":1731}},"b":{"state":"awake","busy":false}}}
            """;
        const string partialStatus = """
            {"ok":true,"regions":{"a":{"state":"unknown","busy":false,"error":"not readable"},"b":{"state":"awake","busy":false}}}
            """;
        const string verifiedIdle = """
            {"ok":true,"regions":{"a":{"state":"awake","busy":false},"b":{"state":"awake","busy":false}}}
            """;
        var handoverBusy = HostBoard.BusyRegions(handover);
        var partialBusy = HostBoard.BusyRegions(partialStatus, handoverBusy);
        Require(handoverBusy.SetEquals(["a"]) && partialBusy.SetEquals(["a"]) &&
            HostBoard.Regions(partialStatus, null).Single(row => row.Id == "a").Run == RegionRun.Unknown &&
            HostBoard.BusyRegions(verifiedIdle, partialBusy).Count == 0,
            "a failed row must stay unknown and hold only its old lock until a healthy status confirms idle");
        const string priorityStatus = """
            {"ok":true,"mainland":"gaia","regions":{"gaia":{"kind":"SURFACE"},"front":{"kind":"GATEWAY"},"ocean":{"kind":"OCEANIC"}}}
            """;
        Require(HostBoard.IsPriorityRegion(priorityStatus, "gaia") && HostBoard.IsPriorityRegion(priorityStatus, "front"),
            "the configured mainland and Gateway get the staging control exception");
        Require(!HostBoard.IsPriorityRegion(priorityStatus, "ocean") && !HostBoard.IsPriorityRegion(priorityStatus, "missing") &&
            !HostBoard.IsPriorityRegion(priorityStatus.Replace("true", "false"), "gaia"),
            "priority controls never activate for other regions or an unavailable status");
        Require(HostBoard.DeployBuilding(false, "[2/5] Building the update beside region gaia while the worlds keep running...") &&
            HostBoard.DeployBuilding(true, "compiler progress") &&
            !HostBoard.DeployBuilding(true, "[3/5] Handing region gaia over to the new build") &&
            !HostBoard.DeployBuilding(false, "[3/5] Waiting for region gaia to finish its handover..."),
            "the staging-only gate ends before handover, including a resumed deploy");
        var board = HostBoard.Regions(boardStatus, behindNow, "gaia");
        RegionCard Row(string id) => board.Single(card => card.Id == id);
        Require(board.Count == 8 && board[0].Id == "gaia" && board[7].Id == "lost", "board rows: " + board.Count);
        Require(Row("gaia") is { Name: "Gaia", Mainland: true, Run: RegionRun.Running, RunText: "Running", Players: 5, Build: RegionBuild.Built, BuildText: "Update built", Activity: null, Problem: null } gaiaRow
            && gaiaRow.Notes == "port 1714, epoch 1713, last start done, ready to hand over", "running row: " + Row("gaia").Describe());
        Require(Row("railyard") is { Mainland: false, Run: RegionRun.Asleep, Players: null, Build: RegionBuild.Current, BuildText: "Up to date", Problem: null, Notes: "" }, "asleep row: " + Row("railyard").Describe());
        // A stopped region without its travel agent is normal; a compile under way shows as working, not stopped.
        Require(Row("barren") is { Run: RegionRun.Working, RunText: "Working", Activity: "update: compiling", Build: RegionBuild.Behind, BuildText: "3 behind", Problem: null, Notes: "travel agent not running" },
            "working row: " + Row("barren").Describe());
        Require(Row("moon") is { Run: RegionRun.Stopped, Build: RegionBuild.Unknown, BuildText: "Not checked" } moonRow
            && moonRow.Problem == "Update failed: compile failed: x.dm:1: error. Watchdog gave up after repeated restarts (crash); start it by hand.", "failed row: " + Row("moon").Problem);
        // A world that is up but not ready is still loading; a running world without its travel agent is a problem.
        Require(Row("orbit") is { Run: RegionRun.Working, Activity: "loading the world", Players: 0, Build: RegionBuild.Failed, BuildText: "Build failed" } orbitRow
            && orbitRow.Problem == "Update build failed: compile.lock is held. Travel agent not running. Not answering as this region.", "orbit row: " + Row("orbit").Problem);
        Require(Row("island") is { Run: RegionRun.Asleep, RunText: "Asleep", Build: RegionBuild.Building, BuildText: "Building" } islandRow
            && islandRow.Notes == "saved and shut down; a wake or travel starts it, building update: compiling", "cold row: " + Row("island").Notes);
        Require(Row("sea") is { Run: RegionRun.Working, Activity: "handover: loading the standby", Players: 1, Build: RegionBuild.Built } seaRow
            && seaRow.Notes == "new build running beside it, not installed: the region started while its update was building", "handover row: " + Row("sea").Notes);
        Require(Row("lost") is { Name: "lost", Run: RegionRun.Unknown, Problem: "Status unavailable: config unreadable." }, "unknown row: " + Row("lost").Describe());
        Require(Row("gaia").Describe() == "Gaia: running, 5 players, build update built, Last successful save: Unavailable, port 1714, epoch 1713, last start done, ready to hand over."
            && Row("moon").Describe().StartsWith("Moon: stopped, build not checked, Last successful save: Unavailable. Update failed:"), "row sentence: " + Row("gaia").Describe());
        Require(string.Join("; ", HostBoard.Summary(board).Select(count => count.Kind + "=" + count.Text))
            == "problem=3 problems; working=3 working; behind=5 out of date; running=1 running; asleep=2 asleep; stopped=1 stopped; unknown=1 unknown; players=6 players online",
            "board summary: " + string.Join("; ", HostBoard.Summary(board).Select(count => count.Text)));
        Require(HostBoard.Coordinator(boardStatus) == false && HostBoard.Coordinator("{\"regions\": {}, \"ok\": true}") == null, "coordinator flag");
        // Every problem carries a next step in plain words and the buttons that address it (BoardAdvice).
        Require(board.SelectMany(card => card.Problems).All(problem => problem.NextStep.Length > 20 && problem.Text.Length > 0), "a problem without a next step");
        Require(Row("moon").Problems.Select(problem => problem.Kind).SequenceEqual(["action", "watchdog"])
            && Row("moon").Problems[0].Fixes.Select(fix => fix.Action).SequenceEqual(["update"]) && Row("moon").Problems[0].NextStep.Contains("Update again")
            && Row("moon").Problems[1].Fixes.Select(fix => fix.Action).SequenceEqual(["start", RegionFix.OpenLog]), "moon fixes");
        Require(Row("orbit").Problems is [{ Kind: "build", Severity: ProblemSeverity.Waiting } lockProblem, { Kind: "travel" } agentProblem, { Kind: "region" } regionProblem]
            && lockProblem.Fixes[0].Action == "stage" && agentProblem.Fixes is [{ Action: RegionFix.RestartHost, Group: true }]
            && regionProblem.Fixes.Select(fix => fix.Action).SequenceEqual(["config-apply", "restart"]), "orbit fixes");
        Require(Row("lost").Problems is [{ Kind: "status" } statusProblem] && statusProblem.Fixes[0].Action == RegionFix.CheckStatus, "status fix");
        RegionCard Problem(string entry) => HostBoard.Card("north", "North America", false, JsonDocument.Parse(entry).RootElement, 0);
        // Val's board (2026-11-22): the auto handover a running build cannot guard needs one Save, update and restart.
        var guard = Problem("{\"state\": \"asleep\", \"operation\": {\"action\": \"auto-handover\", \"phase\": \"failed\", \"updated\": 1763823000, "
            + "\"error\": \"the running build cannot guard an empty handover; automatic update deferred\"}}");
        Require(guard.Problem == "Auto handover failed: the running build cannot guard an empty handover; automatic update deferred."
            && guard.Problems is [{ Kind: "handover", Severity: ProblemSeverity.NeedsYou, Stamp: "1763823000" } guardProblem]
            && guardProblem.Fixes is [{ Action: "deploy", Label: "Save, update and restart" }] && guardProblem.NextStep.Contains("Save, update and restart"), "guard handover: " + guard.Describe());
        // A deferral the host retries by itself is waiting, not an error, and is not counted as a problem.
        var deferred = Problem("{\"state\": \"awake\", \"operation\": {\"action\": \"auto-handover\", \"phase\": \"failed\", \"error\": \"the world has not saved since the last player; automatic update deferred\"}}");
        Require(deferred.Problems is [{ Severity: ProblemSeverity.Waiting }] && HostBoard.Summary([deferred]).All(count => count.Kind != "problem"), "deferred handover counted");
        var refused = Problem("{\"state\": \"awake\", \"world\": {\"ready\": 0, \"error\": \"World save refused: the saved world did not load; it is kept as it was until it can be loaded.\"}}");
        Require(refused.Problems is [{ Kind: "world" } worldProblem] && worldProblem.Fixes[0].Action == RegionFix.OpenLog
            && worldProblem.NextStep.StartsWith("The save is kept as it was"), "save refused advice");
        Require(Problem("{\"state\": \"stopped\", \"operation\": {\"action\": \"start\", \"phase\": \"failed\", \"error\": \"the scheduled task is not Ready\"}}").Problems
            is [{ Fixes: [{ Action: "start" }, { Action: RegionFix.OpenLog }] }], "retry start");
        Require(Problem("{\"state\": \"stopped\", \"operation\": {\"action\": \"update-unsaved\", \"phase\": \"failed\", \"error\": \"x\"}}").Problems
            is [{ Fixes: [{ Action: RegionFix.OpenLog }] }], "a forceful action is never offered again from a problem");
        Require(Problem("{\"state\": \"weird\"}").Problems is [{ Kind: "unknown" }], "unknown state advice");
        var remoteCard = Problem("{\"state\": \"remote\", \"host\": \"box2\", \"port\": 1720}");
        Require(remoteCard is { Run: RegionRun.Remote, RunText: "Remote", Host: "box2", Problem: null, Notes: "on host box2, port 1720" }
            && string.Join("; ", HostBoard.Summary([remoteCard]).Select(c => c.Kind + "=" + c.Text)) == "remote=1 remote",
            "remote region card: " + remoteCard.Describe());
        var underscoreCard = Problem("{\"state\": \"remote\", \"host\": \"box_2\", \"port\": 1720}");
        Require(underscoreCard is { Run: RegionRun.Remote, RunText: "Remote", Host: "box_2", Problem: null, Notes: "on host box_2, port 1720" },
            "remote region card preserves underscore in host id: " + underscoreCard.Describe());
        Require(HostBoard.BusyRegions("{\"ok\":true,\"regions\":{\"a\":{\"state\":\"remote\",\"host\":\"box2\"}}}", new HashSet<string> { "a" }).Count == 0,
            "remote region counts as known in BusyRegions so stale locks clear");
        Require(HostBoard.Server("civ13.dmb", "{\"state\": \"awake\", \"listening\": true, \"operation\": {\"action\": \"handover\", \"phase\": \"failed\", \"error\": \"boom\"}, \"ok\": true}", 0)
            is { Problems: [{ Fixes: [{ Action: "update" }, { Action: RegionFix.OpenLog }] }] }, "the single server's handover fix is its update");
        Require(BoardAdvice.MessageStep("Group status unavailable: did not answer within 60 s").Contains("Windows process check") && BoardAdvice.MessageStep("x").Contains("Check status"), "message steps");
        // Dismissing hides a problem in this launcher only; the same failure again, or a new one, shows again.
        var guardOne = guard.Problems[0];
        var statusOne = Row("lost").Problems[0];
        var dismissDir = Path.Combine(dir, "dismissed");
        Directory.CreateDirectory(dismissDir);
        var dismissed = new DismissedProblems(dismissDir);
        dismissed.Dismiss([guardOne.Key(guard.Id)]);
        Require(dismissed.IsDismissed(guard, guardOne) && new DismissedProblems(dismissDir).IsDismissed(guard, guardOne), "dismissal kept");
        Require(HostBoard.Summary([guard], dismissed.Shown).All(count => count.Kind != "problem") && dismissed.Hidden([guard]) == 1, "a dismissed problem still counted");
        var again = guard with { Problems = [guardOne with { Stamp = "1763829999" }] };
        Require(!dismissed.IsDismissed(again, again.Problems[0]), "the same failure happening again stayed hidden");
        Require(!dismissed.Prune([guard with { Problems = [statusOne] }]) && dismissed.Count == 1, "a region whose status failed forgot its dismissal");
        Require(dismissed.Prune([again]) && dismissed.Count == 0 && new DismissedProblems(dismissDir).Count == 0, "a gone problem kept its dismissal");
        dismissed.Dismiss([guardOne.Key(guard.Id)]);
        dismissed.Restore([guardOne.Key(guard.Id)]);
        Require(dismissed.Count == 0, "restore");
        File.WriteAllText(Path.Combine(dismissDir, DismissedProblems.FileName), "{not json");
        Require(new DismissedProblems(dismissDir).Count == 0, "a broken dismissal file");
        // Before any update check has answered, nothing claims to be up to date.
        Require(HostBoard.Regions(boardStatus, null).All(card => card.Build != RegionBuild.Current && !card.Mainland), "unchecked builds claimed current");
        Require(HostBoard.Regions("{\"ok\": false, \"refused\": \"x\"}", null).Count == 0 && HostBoard.Regions("Traceback", null).Count == 0, "board from a refusal");
        // One server without a region group: the same card from gaia_host.py status.
        var lone = HostBoard.Server("civ13.dmb", "{\"port\": 1714, \"listening\": true, \"state\": \"awake\", \"busy\": false, \"world\": {\"ready\": true, \"clients\": 1, \"error\": \"\"}, \"ok\": true}", 0);
        Require(lone is { Id: "server", Name: "civ13.dmb", Run: RegionRun.Running, Players: 1, Build: RegionBuild.Current, Problem: null, Notes: "port 1714" }, "single server card: " + lone?.Describe());
        Require(HostBoard.Server("civ13.dmb", "{\"ok\": false, \"refused\": \"x\"}", null) == null && HostBoard.Server("civ13.dmb", "", null) == null, "server card from a refusal");
        var frozen = LocalHosting.ParseGroup("freeze", 0, "{\"done\": {\"moon\": {\"frozen\": true, \"pid\": 4}}, \"refused\": {\"gaia\": \"1 client(s) are connected\"}, \"ok\": true}");
        Require(frozen is { Ok: true, Busy: false } && frozen.Message == "Asleep now (a join or travel wakes it): moon. Refused: gaia: 1 client(s) are connected.", "freeze: " + frozen.Message);
        Require(LocalHosting.ParseGroup("thaw", 0, "{\"done\": {\"moon\": {\"thawed\": true}}, \"refused\": {}, \"ok\": true}").Message == "Woken: moon.", "thaw");
        Require(LocalHosting.ParseGroup("thaw", 1, "{\"ok\": false, \"refused\": {\"moon\": \"the server is not frozen\"}}") is { Ok: false } notFrozen
            && notFrozen.Message == "Refused: moon: the server is not frozen", "thaw refusal");
        var setUp = LocalHosting.ParseGroup("setup", 0, "{\"revision\": \"" + new string('a', 40) + "\", \"created\": [\"moon\"], \"regions\": [\"gaia\", \"moon\"], \"region\": \"moon\", \"running\": [\"gaia\"], \"enrolled\": [\"gaia\"], \"ok\": true}");
        Require(setUp is { Ok: true, Busy: false } && setUp.Message == "Set up moon. Enrolled it for travel with the running agents. Running regions learn about it at their next restart. Next: Update, then Start.", "setup: " + setUp.Message);
        Require(LocalHosting.ParseGroup("setup", 0, "{\"created\": [], \"region\": \"moon\", \"running\": [], \"enrolled\": [], \"ok\": true}").Message.StartsWith("Refreshed the config of moon."), "setup refresh");
        Require(LocalHosting.ParseGroup("setup", 1, "{\"ok\": false, \"refused\": \"region moon is running; stop it before setup\"}").Message == "Refused: region moon is running; stop it before setup", "setup refusal");
        var groupStop = LocalHosting.ParseGroup("stop", 0, "{\"accepted\": {\"gaia\": {\"accepted\": true}}, \"refused\": {\"railyard\": \"the server is not running\"}, \"ok\": true}");
        Require(groupStop is { Ok: true, Busy: true } && groupStop.Message == "Saving, then stopping gaia... Refused: railyard: the server is not running.", "group stop line: " + groupStop.Message);
        var groupRefused = LocalHosting.ParseGroup("start", 1, "{\"ok\": false, \"refused\": {\"gaia\": \"already running\"}}");
        Require(groupRefused is { Ok: false, Busy: false } && groupRefused.Message == "Refused: gaia: already running", "group refusal line: " + groupRefused.Message);
        Require(LocalHosting.ParseGroup("update", 1, "{\"ok\": false, \"refused\": \"git fetch origin failed\"}").Message == "Refused: git fetch origin failed", "whole-group refusal");
        // Update on an asleep region builds it while it sleeps instead of being refused.
        var sleeper = LocalHosting.ParseGroup("update", 0, "{\"ok\": true, \"accepted\": {\"gaia\": {\"accepted\": true, \"action\": \"update\"}, " +
            "\"moon\": {\"accepted\": true, \"action\": \"stage\", \"state\": \"asleep\"}}, \"refused\": {}}");
        Require(sleeper.Ok && sleeper.Message.Contains("Asleep, so not woken: moon (") && !sleeper.Message.Contains("woken: gaia"), "asleep update: " + sleeper.Message);
        Require(!LocalHosting.ParseGroup("restart", 0, "{\"ok\": true, \"accepted\": {}, \"refused\": {}}").Ok, "an empty acceptance counted");
        Require(!LocalHosting.ParseGroup("status", 1, "Traceback").Ok, "group garbage accepted");
        // Forced stop and restart: no save, the next start loads the last completed one.
        Require(LocalHosting.ParseControl("kill", 0, "{\"killed\": true, \"pid\": 4, \"reason\": \"forced stop\", \"ok\": true}") is { Ok: true, Busy: false } killed
            && killed.Message.Contains("without saving"), "kill answer");
        Require(LocalHosting.ParseControl("kill", 1, "{\"ok\": false, \"refused\": \"the server is not running\"}").Message == "Refused: the server is not running", "kill refusal");
        Require(LocalHosting.ParseControl("force-restart", 0, "{\"accepted\": true, \"action\": \"start\", \"operation\": \"x\", \"killed\": true, \"ok\": true}") is { Ok: true, Busy: true } forced
            && forced.Message.StartsWith("Server force-stopped without saving; starting"), "force-restart answer");
        Require(LocalHosting.ControlStep(host.Control!, "kill").ArgumentList.Last() == "kill" && LocalHosting.GroupStep(host.Control!, "force-restart").ArgumentList.Last() == "force-restart", "force actions not allowed");
        var groupKill = LocalHosting.ParseGroup("kill", 0, "{\"done\": {\"gaia\": {\"killed\": true}}, \"refused\": {\"railyard\": \"the server is not running\"}, \"ok\": true}");
        Require(groupKill is { Ok: true, Busy: false } && groupKill.Message.StartsWith("Force-stopped gaia without saving") && groupKill.Message.Contains("railyard: the server is not running"), "group kill: " + groupKill.Message);
        // Lock files a killed world left: unlock reports what it removed and whether the save loads.
        var unlocked = LocalHosting.ParseControl("unlock", 0, "{\"removed\": [\"1.sav.lk\"], \"forced\": false, \"server_running\": false, \"save\": \"round-v2:x\", \"ok\": true}");
        Require(unlocked is { Ok: true, Busy: false } && unlocked.Message == "removed 1 lock file. The save is ready to load.", "unlock answer: " + unlocked.Message);
        Require(LocalHosting.ParseControl("unlock", 1, "{\"ok\": false, \"refused\": \"the server is running\"}").Message == "Refused: the server is running", "unlock refusal");
        var groupUnlock = LocalHosting.ParseGroup("force-unlock", 0, "{\"done\": {\"gaia\": {\"removed\": [], \"save_refused\": \"level 2 of the save is missing\"}}, \"refused\": {}, \"ok\": true}");
        Require(groupUnlock is { Ok: true } && groupUnlock.Message == "gaia: no lock files. The save still does not load: level 2 of the save is missing.", "group unlock: " + groupUnlock.Message);
        var stageUnlock = LocalHosting.ParseGroup("unlock", 0, "{\"done\": {\"desert\": {\"removed\": [], \"save\": \"g\", \"stage_cleared\": true}}, \"refused\": {}, \"ok\": true}");
        Require(stageUnlock is { Ok: true } && stageUnlock.Message == "desert: no lock files. The save is ready to load. Cleared an old failed update build message.", "unlock stage clear: " + stageUnlock.Message);
        Require(LocalHosting.GroupStep(host.Control!, "unlock", "gaia").ArgumentList.SequenceEqual(new[] { "-I", "-B", shard, "--config", groupConfig, "unlock", "--region", "gaia" }), "one-region unlock argv");
        var groupForce = LocalHosting.ParseGroup("force-restart", 0, "{\"accepted\": {\"gaia\": {}, \"railyard\": {}}, \"refused\": {}, \"ok\": true}");
        Require(groupForce is { Ok: true, Busy: true } && groupForce.Message.EndsWith("gaia, railyard..."), "group force-restart: " + groupForce.Message);
        // Update and restart without saving: built first, then ended without a save from its backed-up last save.
        Require(LocalHosting.GroupStep(host.Control!, "update-unsaved", "gaia").ArgumentList.SequenceEqual(new[] { "-I", "-B", shard, "--config", groupConfig, "update-unsaved", "--region", "gaia" }), "update-unsaved argv");
        var noSave = LocalHosting.ParseGroup("update-unsaved", 0, "{\"accepted\": {\"gaia\": {}}, \"refused\": {\"moon\": \"the server is not running\"}, \"ok\": true}");
        Require(noSave is { Ok: true, Busy: true } && noSave.Message.StartsWith("Building the update first") && noSave.Message.Contains("gaia...") && noSave.Message.Contains("moon"), "group update-unsaved: " + noSave.Message);
        Require(LocalHosting.ParseControl("update-unsaved", 0, "{\"accepted\": true, \"action\": \"update-unsaved\", \"operation\": \"x\", \"ok\": true}") is { Ok: true, Busy: true } single
            && single.Message.StartsWith("Updating without saving"), "update-unsaved answer");

        Reject(() => { Write(new { schema = 2, game_directory = game, world = "civ13.dmb", port = 1714 }); LocalHosting.Load(launcher); }, "future schema");
        Reject(() => { Write(new { schema = 1.5, game_directory = game, world = "civ13.dmb", port = 1714 }); LocalHosting.Load(launcher); }, "fractional schema");
        Reject(() => { Write(new { schema = long.MaxValue, game_directory = game, world = "civ13.dmb", port = 1714 }); LocalHosting.Load(launcher); }, "schema outside the integer range");
        Reject(() => { Write(new { schema = 1, game_directory = game, world = "civ13.dmb", port = 1714, control = Array.Empty<object>() }); LocalHosting.Load(launcher); }, "control array instead of an object");
        Reject(() => { Write(new { schema = 1, game_directory = game, world = "civ13.dmb", port = 1714, update = false }); LocalHosting.Load(launcher); }, "update flag instead of an object");
        Reject(() => { Write(new { schema = 1, game_directory = "relative", world = "civ13.dmb", port = 1714 }); LocalHosting.Load(launcher); }, "relative game folder");
        Reject(() => { Write(new { schema = 1, game_directory = game, world = @"..\civ13.dmb", port = 1714 }); LocalHosting.Load(launcher); }, "world outside the game folder");
        Reject(() => { Write(new { schema = 1, game_directory = game, world = "missing.dmb", port = 1714 }); LocalHosting.Load(launcher); }, "missing world");
        Reject(() => { Write(new { schema = 1, game_directory = game, world = "civ13.dmb", port = 70000 }); LocalHosting.Load(launcher); }, "invalid port");
        Reject(() => { Write(new { schema = 1, game_directory = game, world = "civ13.dmb", port = 1714, bot = new { php, root = game, profile } }); LocalHosting.Load(launcher); }, "bot root without control.php");
        File.WriteAllText(profile, "{}");
        Reject(() => { Write(new { schema = 1, game_directory = game, world = "civ13.dmb", port = 1714, bot = new { php, root = bot, profile } }); LocalHosting.Load(launcher); }, "bot profile without http_port");

        // The persistent station: a group of its own that the main group's config names in also_serve.
        var mainGroup = host.Control!.Group!;
        var alone = LocalHosting.ServedGroups(mainGroup);
        Require(alone.Problems.Count == 0 && alone.Groups.Single() == new ServedGroup(LocalHosting.MainWorld, mainGroup), "a host without also_serve lists only its own group");
        Require(ReferenceEquals(LocalHosting.Showing(host, alone.Groups[0].Group), host), "the main world acts through host.json's own profile");
        foreach (var groupBat in new[] { "deploy", "restart-host", "start-host" })
            Require(!LocalHosting.GroupScriptStep(host.Control!, groupBat).Environment.ContainsKey("CIV13_GROUP_CONFIG"), groupBat + " of the main group names no other group");
        var stationConfig = Path.Combine(dir, "station.json");
        var brokenConfig = Path.Combine(dir, "broken.json");
        File.WriteAllText(stationConfig, "{\"group\": \"station\", \"regions\": [{\"id\": \"station\", \"name\": \"Extended Station\", \"kind\": \"STATION\", \"port\": 1901}]}");
        File.WriteAllText(brokenConfig, "{\"regions\": []}");
        File.WriteAllText(groupConfig, JsonSerializer.Serialize(new { regions = new[] { new { id = "gaia", name = "Gaia" }, new { id = "mars", name = "Mars" } },
            also_serve = new object[] { stationConfig, stationConfig, groupConfig, 7, "station.json", Path.Combine(dir, "missing.json"), brokenConfig } }));
        var (served, servedProblems) = LocalHosting.ServedGroups(mainGroup);
        Require(served.Select(group => group.Name).SequenceEqual([LocalHosting.MainWorld, "Extended Station"]) && served[0].Group == mainGroup
            && served[1].Group == mainGroup with { Config = stationConfig, Beside = true }, "the station is listed once, through the same checkout: " + string.Join(", ", served));
        Require(servedProblems.Count == 3 && servedProblems[0].Contains("absolute path") && servedProblems[1].Contains("missing.json") && servedProblems[2].Contains("broken.json"),
            "a group that cannot be read is named and holds nothing back: " + string.Join(" | ", servedProblems));
        var stationHost = LocalHosting.Showing(host, served[1].Group);
        Require(stationHost.Control == host.Control! with { Group = served[1].Group } && stationHost with { Control = host.Control } == host, "the station's profile differs only in its group");
        Require(LocalHosting.GroupStep(stationHost.Control!, "stop").ArgumentList.SequenceEqual(new[] { "-I", "-B", shard, "--config", stationConfig, "stop" }), "station stop argv");
        var stationDeploy = LocalHosting.GroupScriptStep(stationHost.Control!, "deploy", regions: ["station"]);
        Require(stationDeploy.ArgumentList.SequenceEqual(new[] { "/d", "/c", deploy, "station" }) && stationDeploy.Environment["CIV13_GROUP_CONFIG"] == stationConfig
            && LocalHosting.LimitOf(stationDeploy) == LocalHosting.DeployLimit, "station deploy names its group and its region");
        try { LocalHosting.GroupScriptStep(stationHost.Control!, "deploy"); throw new Exception("station deploy without regions accepted"); } catch (ArgumentException) { assertions++; }
        // Setting it up: a plan first, then --apply, both on the main group's config.
        Require(GroupPorts.Step(host.Control!, "add-station").ArgumentList.SequenceEqual(new[] { "-I", "-B", shard, "--config", groupConfig, "add-station" })
            && GroupPorts.Step(host.Control!, "add-station", null, null, true).ArgumentList.SequenceEqual(new[] { "-I", "-B", shard, "--config", groupConfig, "add-station", "--apply" })
            && LocalHosting.LimitOf(GroupPorts.Step(host.Control!, "add-station")) == LocalHosting.LongLimit, "add-station argv");
        foreach (var unsafeStep in new Action[] { () => GroupPorts.Step(host.Control!, "add-station", "gaia"), () => GroupPorts.Step(host.Control!, "add-station", null, null, true, @"D:\bot\profile.json") })
            try { unsafeStep(); throw new Exception("unsafe add-station step accepted"); } catch (ArgumentException) { assertions++; }
        var stationPlan = GroupPorts.RunAddStation(host.Control!, false, _ => (0, "{\"ok\": true, \"accepted\": false, \"plan\": {\"already\": false, \"steps\": [\"Write station.json.\"], \"problems\": [], \"warnings\": [\"Forward port 1901.\"]}}"));
        Require(stationPlan is { Ok: true, Accepted: false, Already: false } && stationPlan.Steps.Count == 1 && stationPlan.Warnings.Single() == "Forward port 1901.", "add-station plan parsed");
        var oldCheckout = GroupPorts.RunAddStation(host.Control!, false, _ => (2, "shard_group.py: error: argument action: invalid choice: 'add-station' (choose from 'setup')"));
        Require(!oldCheckout.Ok && oldCheckout.Error!.Contains("older than the station server"), "an older checkout says to update first");
        File.WriteAllText(profile, "[]");
        Reject(() => LocalHosting.Load(launcher), "bot profile array instead of an object");
        Console.WriteLine($"PASS local hosting: {assertions} assertions; opt-in host.json, menu visibility, DreamDaemon/bot supervisor starts only when absent, strict profile validation, fast-forward update and 0-warning rebuild before start, shared control script.");
        return assertions;
    }

    // The input is read after SetKeptDown parses its group snapshot.
    private sealed class RegionsChangedDuringSave(Action change) : IReadOnlyCollection<string> {
        private bool changed;
        public int Count => 1;
        public IEnumerator<string> GetEnumerator() {
            if (!changed) {
                changed = true;
                change();
            }
            yield return "gaia";
        }
        System.Collections.IEnumerator System.Collections.IEnumerable.GetEnumerator() => GetEnumerator();
    }
}
