using System.Diagnostics;
using System.Text.Json;
using Civ13.Launcher;
using Civ13.ServerManagement.Manager;

// The launcher's wiring of the self-healing manager: host runner adapter, --manage, state view, commands and
// board advice. Fake host scripts only; no server, network or real state folder is touched.
static class ManagerWiringTests {
    private static int assertions;
    private static void Require(bool condition, string message) { assertions++; if (!condition) throw new Exception(message); }
    private static void Throws<T>(Action action, string message) where T : Exception {
        try { action(); } catch (T) { assertions++; return; }
        throw new Exception("Accepted: " + message);
    }

    private sealed class FixedClock(DateTimeOffset now) : IClock {
        public DateTimeOffset Now => now;
        // Time stands still: a running loop waits here until it is stopped.
        public Task Delay(TimeSpan span, CancellationToken ct) => Task.Delay(Timeout.Infinite, ct);
    }

    public static async Task<int> Run(string root) {
        assertions = 0;
        var paths = new HostScripts("/usr/bin/python3", Path.Combine(root, "g", "gaia_host.py"), Path.Combine(root, "s", "shard_group.py"), Path.Combine(root, "t", "agent.py"));
        RunnerAdapter(paths);
        Commands(root);
        Advice();
        await Manage(root);
        Console.WriteLine($"PASS manager wiring: {assertions} assertions; host runner adapter (incl. transfer agent verbs), --manage --once against the real Playbook (safe healed, escalate and missing-evidence not acted on), lock exclusion, commands, board advice.");
        return assertions;
    }

    private static void RunnerAdapter(HostScripts paths) {
        ProcessStartInfo? seen = null;
        var runner = new LocalHostRunner(paths, step => { seen = step; return (0, "progress\n{\"ok\":true,\"healed\":true,\"finding\":\"L7\"}\n", "warn"); });
        var reply = runner.RunNow(Scripts.Group, ["--config", "c.json", "heal", "--region", "mainland", "--finding", "L7"], TimeSpan.FromMinutes(2));
        Require(seen!.ArgumentList.Take(3).SequenceEqual(["-I", "-B", paths.ShardGroup]) && seen.ArgumentList.Contains("heal")
            && LocalHosting.LimitOf(seen) == TimeSpan.FromMinutes(2) && seen.FileName == paths.Python, "runner did not build the host script step with its limit");
        Require(reply.Exit == 0 && reply.Json?.GetProperty("healed").GetBoolean() == true && reply.Stderr == "warn" && !reply.TimedOut, "runner lost the heal answer");
        Require(runner.RunNow(paths.GaiaHost, ["--config", "c", "diagnose"], TimeSpan.FromSeconds(30)).Json != null, "runner refused the configured gaia_host.py by path");
        Require(runner.RunNow(Scripts.Gaia, ["--config", "c", "diagnose"], TimeSpan.FromSeconds(30)).Json != null && seen.ArgumentList[2] == paths.GaiaHost, "runner refused gaia_host by logical name");
        // The transfer agent: only the stuck and abort-stale verbs the manager uses for stuck transfers.
        foreach (var verb in HostScripts.TransferVerbs) {
            runner.RunNow(Scripts.Transfer, [verb, "--store", "/s/transfers.sqlite"], TimeSpan.FromMinutes(2));
            Require(seen.ArgumentList[2] == paths.TransferAgent && seen.ArgumentList[3] == verb, "runner did not run agent.py " + verb);
        }
        foreach (var verb in new[] { "abort", "commit", "clear-hold", "serve", "" })
            Throws<ArgumentException>(() => runner.RunNow(Scripts.Transfer, verb.Length == 0 ? [] : [verb, "--store", "x"], TimeSpan.FromSeconds(1)), "runner ran agent.py " + verb);
        Throws<ArgumentException>(() => runner.RunNow("deploy.bat", [], TimeSpan.FromSeconds(1)), "runner ran a script other than the host scripts");
        Throws<ArgumentException>(() => runner.RunNow("/elsewhere/shard_group.py.evil", [], TimeSpan.FromSeconds(1)), "runner ran an unconfigured path");
        var timedOut = new LocalHostRunner(paths, _ => throw new LocalHosting.StepTimedOut("hung")).RunNow(Scripts.Gaia, [], TimeSpan.FromSeconds(1));
        Require(timedOut.TimedOut && timedOut.Json == null && timedOut.Exit == -1, "a hung host script was not reported as timed out");
        var failed = new LocalHostRunner(paths, _ => throw new IOException("no python")).RunNow(Scripts.Gaia, [], TimeSpan.FromSeconds(1));
        Require(!failed.TimedOut && failed.Json == null && failed.Stderr == "no python", "a script that could not start was not reported");
        // Same answer rule as ParseControl: a reply the launcher reads as "gave no answer" is null JSON here, and the reverse.
        foreach (var output in new[] { "", "no json", "{bad", "[1]", "{\"ok\":true}", "x\n{\"ok\":false,\"refused\":\"busy\"}\n", "{\"ok\":true}\n{\"ok\":false,\"error\":\"later\"}", "  {\"ok\":true,\"busy\":true}  \r\n" }) {
            var noAnswer = LocalHosting.ParseControl("unlock", 1, output).Message.Contains("gave no answer");
            var json = LocalHostRunner.LastJson(output);
            Require(noAnswer == (json is not { } j || !j.TryGetProperty("ok", out var ok) || ok.ValueKind is not (JsonValueKind.True or JsonValueKind.False)),
                "adapter and ParseControl disagree on " + output);
        }
        Require(LocalHostRunner.LastJson("{\"ok\":true}\n{\"ok\":false}")?.GetProperty("ok").GetBoolean() == false, "adapter did not take the last answer line");
    }

    private static void Commands(string root) {
        var state = Path.Combine(root, "commands-state");
        var since = DateTimeOffset.Parse("2026-01-01T00:00:00Z");
        var ack = ManagerCommands.Write(state, "ack", "mainland", "L3", since: since);
        using (var doc = JsonDocument.Parse(File.ReadAllText(ack))) {
            var json = doc.RootElement;
            Require(json.GetProperty("schema").GetInt32() == 1 && json.GetProperty("cmd").GetString() == "ack" && json.GetProperty("region").GetString() == "mainland"
                && json.GetProperty("finding").GetString() == "L3" && json.GetProperty("since").GetDateTimeOffset() == since && Path.GetDirectoryName(ack) == Path.Combine(state, "manager", "commands"), "ack command file shape");
        }
        Require(File.Exists(ManagerCommands.Write(state, "pause")) && File.Exists(ManagerCommands.Write(state, "resume")), "pause/resume not written");
        foreach (var fix in ManagerCommands.OperatorFixes) Require(File.Exists(ManagerCommands.Write(state, "run_fix", "mainland", "L8", fix)), "operator-confirmed fix not written: " + fix);
        Require(Civ13.ServerManagement.Manager.Commands.Drain(state).Count(entry => entry.Cmd != null) == 3 + ManagerCommands.OperatorFixes.Count(), "the Manager library did not read the launcher's command files");
        Require(!Directory.EnumerateFiles(Path.Combine(state, "manager", "commands"), "*.tmp").Any(), "command write left a temporary file");
        foreach (var fix in new[] { "deploy", "fresh-world", "update-unsaved", "start", "heal", "stage", "restart-host", "" })
            Throws<ArgumentException>(() => ManagerCommands.Write(state, "run_fix", "mainland", "L8", fix), "run_fix accepted " + fix);
        Throws<ArgumentException>(() => ManagerCommands.Write(state, "deploy"), "unknown command");
        Throws<ArgumentException>(() => ManagerCommands.Write(state, "ack", "mainland"), "ack without a finding");
        Throws<ArgumentException>(() => ManagerCommands.Write(state, "ack", "mainland", "L1"), "ack without the escalation time");
        Throws<ArgumentException>(() => ManagerCommands.Write(state, "run_fix", null, null, "match-mainland"), "run_fix without a region");
        Throws<ArgumentException>(() => ManagerCommands.Write(state, "ack", "../x", "L1", since: since), "path-shaped region");
        Throws<ArgumentException>(() => ManagerCommands.Write(state, "ack", "mainland", "L1; rm", since: since), "malformed finding");
        Throws<ArgumentException>(() => ManagerCommands.Write(state, "pause", "mainland"), "pause for one region");
        Throws<ArgumentException>(() => ManagerCommands.Write(state, "ack", "mainland", "L1", "kill"), "ack carrying a fix");
    }

    private static void Advice() {
        var known = Playbook.Entries.Keys.First();
        Throws<InvalidDataException>(() => ManagerView.Parse("{\"schema\":2}"), "state of another schema");
        var state = ManagerView.Parse(JsonSerializer.Serialize(new {
            schema = 1, pid = 42, started = "2026-01-01T00:00:00Z", tick = 7,
            regions = new Dictionary<string, object> {
                ["mainland"] = new { findings = new object[] {
                    new { id = known, @class = "safe", decision = "act", attempts = 2, first_seen = "x", next_at = (string?)null, step = (string?)null },
                    new { id = "Z9", @class = "safe", decision = "act", attempts = 1, first_seen = "x", next_at = (string?)null, step = (string?)null },
                } },
                ["ocean"] = new { findings = new object[] { new { id = "L8", @class = "escalate", decision = "escalate", attempts = 0, first_seen = "x", next_at = (string?)null, step = "Use Force unlock" } } },
            },
            escalations = new object[] { new { region = "ocean", id = "L8", step = "Use Force unlock", since = "2026-01-01T00:00:00Z" },
                new { region = "faraway", id = "V2", step = "Check which process holds the port", since = "s" } },
        }));
        Require(state.Pid == 42 && state.Tick == 7 && state.Findings.Count == 3 && state.Escalations.Count == 2, "state.json schema 1 not read");
        var acting = ManagerAdvice.Problem(state.Findings.Single(f => f.Id == known), state.Escalations)!;
        Require(acting.Severity == ProblemSeverity.Waiting && acting.Fixes.All(fix => !fix.Action.StartsWith(ManagerAdvice.AckPrefix)), "an automatic fix was shown as needing the operator");
        var unknown = ManagerAdvice.Problem(state.Findings.Single(f => f.Id == "Z9"), state.Escalations)!;
        Require(unknown.Severity == ProblemSeverity.NeedsYou, "a finding the playbook does not know was left to the manager");
        var raised = ManagerAdvice.Problem(state.Findings.Single(f => f.Id == "L8"), state.Escalations)!;
        Require(raised.Severity == ProblemSeverity.NeedsYou && raised.NextStep == "Use Force unlock" && ManagerAdvice.ParseAck(raised.Fixes.Single().Action) is { Finding: "L8" } parsed && parsed.Since == DateTimeOffset.Parse("2026-01-01T00:00:00Z"),
            "an escalation lost its one next step or acknowledge button");
        var card = new RegionCard("ocean", "Ocean", false, RegionRun.Running, "Running", 0, RegionBuild.Current, "Current", null, "", null);
        var main = card with { Id = "mainland", Name = "Mainland", Mainland = true };
        var (cards, other) = ManagerAdvice.Merge([card, main], state);
        Require(cards.Single(c => c.Id == "ocean").Problems.Count == 1 && cards.Single(c => c.Id == "mainland").Problems.Count == 2, "manager problems not merged onto their cards");
        Require(other.Count == 1 && other[0].Contains("faraway") && other[0].Contains("holds the port"), "escalation for a region off the board was dropped");
        Require(ManagerAdvice.Merge([card], null).Cards.Single() == card, "no manager state changed the board");
        Require(ManagerAdvice.Lines(state).Any(line => line.Contains("NEEDS YOU ocean L8")), "summary omitted an escalation");
    }

    private static string? Python() {
        foreach (var dir in (Environment.GetEnvironmentVariable("PATH") ?? "").Split(Path.PathSeparator)) {
            foreach (var name in new[] { "python3", "python3.exe", "python.exe" }) {
                var path = Path.Combine(dir, name);
                if (dir.Length > 0 && Path.IsPathFullyQualified(path) && File.Exists(path)) return path;
            }
        }
        return null;
    }

    private static async Task Manage(string root) {
        var empty = Path.Combine(root, "manage-empty");
        Directory.CreateDirectory(empty);
        using (var text = new StringWriter())
            Require(await ManageCommand.Run(["--manage", "--once", "--root", empty], text, CancellationToken.None) == 2 && text.ToString().Contains("control.group"),
                "--manage without a group did not stop with a next step");
        Throws<ArgumentException>(() => ManageCommand.Parse(["--manage", "--once", "--once"]), "repeated --once");
        Throws<ArgumentException>(() => ManageCommand.Parse(["--manage", "--root", "relative"]), "relative --root");
        Throws<ArgumentException>(() => ManageCommand.Parse(["--manage", "--deploy"]), "unknown --manage option");
        var python = Python();
        if (python == null) { Console.WriteLine("SKIP: --manage --once fake-script run needs python3 on PATH."); return; }

        var dir = Path.Combine(root, "manage");
        var repo = Path.Combine(dir, "repo");
        var calls = Path.Combine(dir, "calls.log");
        var groupRoot = Path.Combine(dir, "group-root");
        foreach (var sub in new[] { "scripts/gaia-host", "scripts/shard-group", "tools/transfer_storage", "scripts/windows/host" }) Directory.CreateDirectory(Path.Combine(repo, sub));
        Directory.CreateDirectory(Path.Combine(dir, "game"));
        File.WriteAllText(Path.Combine(dir, "game", "civ13.dmb"), "fixture");
        File.WriteAllText(Path.Combine(repo, "scripts", "windows", "host", "deploy.bat"), "rem fixture, never run");
        File.WriteAllText(Path.Combine(repo, "scripts", "windows", "host", "restart-host.bat"), "rem fixture, never run");
        // Fake host scripts that answer with real diagnose JSON (design sec. 3.1) and record every argv. The verdicts come
        // from the real Playbook: L7 (host class safe, heal offered) must be healed; L8 (host class escalate) must not
        // be acted on; V4 claims safe but lacks the answering world's revision, so it must not be acted on either;
        // T1 is a full stuck-transfer row, which the manager may only resolve through agent.py abort-stale.
        var log = "import json, sys\nopen(" + JsonSerializer.Serialize(calls) + ", 'a').write(sys.argv[0].replace('\\\\', '/').split('/')[-1] + ' ' + ' '.join(sys.argv[1:]) + '\\n')\na = sys.argv[1:]\n";
        var shard = log +
            "if 'diagnose' in a:\n" +
            "    print('checking')\n" +
            "    print(json.dumps({'schema': 1, 'ok': True, 'group': 'g', 'state_dir_local': True, 'findings': [\n" +
            "        {'id': 'L7', 'region': 'mainland', 'class': 'safe', 'detail': 'install marker without stage.lock', 'evidence': {'marker': 'install-after-stage', 'stage_lock': False}, 'heal': 'L7', 'step': None},\n" +
            "        {'id': 'L8', 'region': 'ocean', 'class': 'escalate', 'detail': 'save lock with a listener', 'evidence': {'listener': True}, 'heal': None, 'step': 'Confirm the world is down, then Force unlock'},\n" +
            "        {'id': 'V4', 'region': 'desert', 'class': 'safe', 'detail': 'server-build.json differs from the answering world', 'evidence': {}, 'heal': 'V4', 'step': None},\n" +
            "        {'id': 'T1', 'region': 'plains', 'class': 'bounded_retry', 'detail': 'escrowed transfer, peer silent', 'evidence': {'transfer_id': 'tx1', 'channel': 'out:ocean', 'phase': 'Escrowed', 'age_s': 1200, 'peer_pending_outbox': 0, 'hold_reason': None}, 'heal': None, 'step': 'Review the transfer'}]}))\n" +
            "elif 'heal' in a:\n" +
            "    f = a[a.index('--finding') + 1]\n" +
            "    print(json.dumps({'ok': True, 'healed': True, 'finding': f}))\n" +
            "else:\n" +
            "    print(json.dumps({'ok': False, 'refused': 'not in this fixture'}))\n";
        var agent = log + "print(json.dumps({'ok': True, 'aborted': a[0] == 'abort-stale', 'transfer': a[a.index('--transfer') + 1] if '--transfer' in a else None}))\n";
        File.WriteAllText(Path.Combine(repo, "scripts", "gaia-host", "gaia_host.py"), log + "print(json.dumps({'ok': False, 'refused': 'the manager goes through shard_group'}))\n");
        File.WriteAllText(Path.Combine(repo, "scripts", "shard-group", "shard_group.py"), shard);
        File.WriteAllText(Path.Combine(repo, "tools", "transfer_storage", "agent.py"), agent);
        File.WriteAllText(Path.Combine(dir, "group.json"), JsonSerializer.Serialize(new { group = "g", root = groupRoot,
            regions = new[] { new { id = "mainland" }, new { id = "ocean" }, new { id = "desert" }, new { id = "plains" } } }));
        File.WriteAllText(Path.Combine(dir, "server.json"), "{}");
        var launcher = Path.Combine(dir, "launcher");
        Directory.CreateDirectory(launcher);
        File.WriteAllText(Path.Combine(launcher, "host.json"), JsonSerializer.Serialize(new {
            schema = 1, game_directory = Path.Combine(dir, "game"), world = "civ13.dmb", port = 1714,
            control = new { python, script = Path.Combine(repo, "scripts", "gaia-host", "gaia_host.py"), config = Path.Combine(dir, "server.json"), group = Path.Combine(dir, "group.json") } }));
        var control = LocalHosting.Load(launcher)!.Control!;
        Require(ManagerPaths.StateDir(control) == Path.GetFullPath(groupRoot), "the manager's records are not under the group root");

        var clock = new FixedClock(DateTimeOffset.Parse("2026-01-02T03:04:05Z"));
        using (var text = new StringWriter()) {
            var exit = await ManageCommand.Run(["--manage", "--once", "--root", launcher], text, CancellationToken.None, clock);
            Require(exit == 0, "--manage --once failed: " + text);
            Require(text.ToString().Contains("NEEDS YOU ocean L8"), "--manage --once did not print the escalation: " + text);
        }
        var journal = ManagerFiles.Journal(groupRoot);
        Require(File.Exists(journal) && File.Exists(ManagerFiles.State(groupRoot)), "--manage --once wrote no journal or state");
        var lines = File.ReadAllLines(journal).Where(line => line.Length > 0).Select(line => JsonDocument.Parse(line).RootElement).ToList();
        JsonElement Line(string id) => lines.Single(line => line.GetProperty("finding").GetString() == id);
        var argv = File.ReadAllLines(calls);
        Require(argv.Count(line => line.StartsWith("shard_group.py ") && line.Contains(" diagnose")) == 1, "the manager did not diagnose exactly once");

        // 1. Safe finding: healed through the host script.
        Require(Line("L7").GetProperty("decision").GetString() == "act" && Line("L7").GetProperty("result").GetString() == "healed", "the safe finding was not healed");
        Require(argv.Contains("shard_group.py --config " + Path.Combine(dir, "group.json") + " heal --region mainland --finding L7"), "the manager did not heal L7 through shard_group.py");
        // 2. Escalate finding: escalated, never acted on.
        Require(Line("L8").GetProperty("decision").GetString() == "escalate" && Line("L8").GetProperty("action").ValueKind == JsonValueKind.Null, "the escalate finding was acted on");
        Require(!argv.Any(line => line.Contains("L8") || line.Contains("--region ocean")), "the manager ran something for the escalate finding");
        // 3. Missing evidence: the host said safe, but without the world's revision the Playbook only waits.
        Require(Line("V4").GetProperty("decision").GetString() == "wait" && Line("V4").GetProperty("action").ValueKind == JsonValueKind.Null, "a finding with missing evidence was acted on");
        Require(!argv.Any(line => line.Contains("V4") || line.Contains("--region desert")), "the manager ran something for the finding with missing evidence");
        // The stuck transfer goes through agent.py abort-stale with the region's own store and the peer's store to check.
        var store = Path.Combine(groupRoot, "plains", "data", "shard-host", "transfers.sqlite");
        var peerStore = Path.Combine(groupRoot, "ocean", "data", "shard-host", "transfers.sqlite");
        Require(argv.Contains("agent.py abort-stale --store " + store + " --transfer tx1 --min-age 900 --peer-store " + peerStore) && Line("T1").GetProperty("result").GetString() == "healed",
            "the stuck transfer was not aborted through agent.py abort-stale");
        Require(!argv.Any(line => line.StartsWith("gaia_host.py")), "the manager ran gaia_host.py directly");
        Require(!argv.Any(line => line.Split(' ').Any(word => Playbook.Forbidden.Contains(word))), "the manager ran an operator-confirmed or forbidden action");
        var view = ManagerView.TryRead(groupRoot)!;
        Require(view.Escalations.Any(e => e.Region == "ocean" && e.Id == "L8" && e.Step.Contains("Force unlock")) && view.Escalations.All(e => e.Id == "L8"),
            "state.json escalations wrong");
        Require(view.Findings.Single(f => f.Id == "V4").Decision == "wait", "state.json lost the wait for missing evidence");

        // One lock, taken once: a session holds it for its whole run, and nothing else gets it meanwhile.
        using (var held = ManagerHost.Start(control, clock, _ => (0, "{\"schema\":1,\"ok\":true,\"findings\":[]}", ""))) {
            Require(held != null, "the window could not host the manager while none ran");
            using var text = new StringWriter();
            Require(await ManageCommand.Run(["--manage", "--once", "--root", launcher], text, CancellationToken.None, clock) == 3
                && text.ToString().Contains("already runs"), "--manage ran beside another manager");
            Require(ManagerHost.Start(control, clock) == null, "a second window hosted a manager beside the first");
        }
        using (var again = ManagerSession.Open(control, clock, _ => (0, "{\"schema\":1,\"ok\":true,\"findings\":[]}", ""))) {
            Require(again != null, "the lock was not released when the window's manager stopped");
            await again!.Tick(CancellationToken.None);
            Require(ManagerView.TryRead(groupRoot)!.Tick == 1, "a session tick did not run under the held lock");
        }

        // A group beside the main one (also_serve): it gets a manager and records of its own.
        var stationRoot = Path.Combine(dir, "station-root");
        File.WriteAllText(Path.Combine(dir, "station.json"), JsonSerializer.Serialize(new { group = "station", root = stationRoot, regions = new[] { new { id = "station", name = "Extended Station" } } }));
        File.WriteAllText(Path.Combine(dir, "group.json"), JsonSerializer.Serialize(new { group = "g", root = groupRoot, regions = new[] { new { id = "mainland" }, new { id = "ocean" } },
            also_serve = new[] { Path.Combine(dir, "station.json"), Path.Combine(dir, "gone.json") } }));
        using (var text = new StringWriter()) {
            Require(await ManageCommand.Run(["--manage", "--once", "--root", launcher], text, CancellationToken.None, clock) == 0, "--manage --once with a station failed: " + text);
            Require(text.ToString().Contains("records of Extended Station in") && text.ToString().Contains("gone.json"), "--manage did not name the station and the group it cannot read: " + text);
        }
        Require(ManagerPaths.StateDir(control with { Group = control.Group! with { Config = Path.Combine(dir, "station.json"), Beside = true } }) == Path.GetFullPath(stationRoot)
            && File.Exists(ManagerFiles.State(stationRoot)), "the station's records are not under its own root");
        Require(File.ReadAllLines(calls).Any(line => line == "shard_group.py --config " + Path.Combine(dir, "station.json") + " diagnose"
            || line.StartsWith("shard_group.py --config " + Path.Combine(dir, "station.json") + " diagnose")), "the station was not diagnosed through its own config");

        // Multi-host ManagerSession routes remote findings through IMeshClient and leaves single-host untouched.
        var meshOps = new List<string>();
        var fakeMesh = new TestMeshClient((op, fields) => {
            meshOps.Add(op + ":" + (fields?["region"]?.GetValue<string>() ?? ""));
            return new Civ13.ServerManagement.Mesh.MeshReply(true, null,
                new System.Text.Json.Nodes.JsonObject { ["ok"] = true, ["exit"] = 0, ["control_line"] = "{\"ok\":true,\"healed\":true,\"finding\":\"L7\"}" }, []);
        });
        var singleRoot = Path.Combine(dir, "single-mesh-root");
        var singleCfg = Path.Combine(dir, "single-mesh.json");
        File.WriteAllText(singleCfg, JsonSerializer.Serialize(new { group = "s", root = singleRoot, regions = new[] { new { id = "mainland" } } }));
        using (var singleSession = ManagerSession.Open(control with { Group = control.Group! with { Config = singleCfg } }, clock,
                _ => (0, "{\"schema\":1,\"ok\":true,\"findings\":[{\"id\":\"L7\",\"region\":\"mainland\",\"class\":\"safe\",\"detail\":\"local\",\"evidence\":{},\"heal\":\"L7\",\"step\":null}]}", ""),
                fakeMesh)) {
            await singleSession!.Tick(CancellationToken.None);
        }
        Require(meshOps.Count == 0, "single-host ManagerSession never calls IMeshClient");

        var multiRoot = Path.Combine(dir, "multi-mesh-root");
        var multiCfg = Path.Combine(dir, "multi-mesh.json");
        File.WriteAllText(multiCfg, JsonSerializer.Serialize(new {
            group = "m", root = multiRoot, host_id = "box1",
            hosts = new Dictionary<string, object> { ["box1"] = new { primary = true }, ["box2"] = new { peer_id = "peer-box2" } },
            regions = new object[] { new { id = "mainland" }, new { id = "ocean", host = "box2" } },
        }));
        var localSeen = new List<string>();
        using (var multiSession = ManagerSession.Open(control with { Group = control.Group! with { Config = multiCfg } }, clock,
                step => {
                    localSeen.Add(string.Join(" ", step.ArgumentList));
                    if (step.ArgumentList.Contains("diagnose"))
                        return (0, "{\"schema\":1,\"ok\":true,\"findings\":[" +
                            "{\"id\":\"L7\",\"region\":\"mainland\",\"class\":\"safe\",\"detail\":\"local\",\"evidence\":{},\"heal\":\"L7\",\"step\":null}," +
                            "{\"id\":\"L7\",\"region\":\"ocean\",\"class\":\"safe\",\"detail\":\"remote\",\"evidence\":{},\"heal\":\"L7\",\"step\":null}]}", "");
                    return (0, "{\"ok\":true,\"healed\":true,\"finding\":\"L7\"}", "");
                }, fakeMesh)) {
            await multiSession!.Tick(CancellationToken.None);
        }
        Require(localSeen.Any(l => l.Contains("heal") && l.Contains("mainland")) && !localSeen.Any(l => l.Contains("ocean")),
            "multi-host ManagerSession healed mainland locally without touching ocean locally");
        Require(meshOps.SequenceEqual(["bsm.invoke:ocean"]),
            "multi-host ManagerSession routed ocean heal through IMeshClient: " + string.Join(",", meshOps));

        var singlePaths = ManagerPaths.From(control with { Group = control.Group! with { Config = singleCfg } });
        Require(singlePaths.TransferAgents == null, "single-host ManagerPaths.From leaves TransferAgents null");

        var multiPortCfg = Path.Combine(dir, "multi-port.json");
        File.WriteAllText(multiPortCfg, JsonSerializer.Serialize(new {
            group = "m", root = multiRoot, host_id = "box1",
            hosts = new Dictionary<string, object> { ["box1"] = new { primary = true }, ["box2"] = new { peer_id = "peer-box2" } },
            regions = new object[] {
                new { id = "mainland", transfer_port = 1814 },
                new { id = "ocean", host = "box2", transfer_port = 1820 },
                new { id = "desert", host = "box2" },
            },
        }));
        var multiPaths = ManagerPaths.From(control with { Group = control.Group! with { Config = multiPortCfg } });
        Require(multiPaths.TransferAgents != null && multiPaths.TransferAgents.Count == 1
            && multiPaths.TransferAgents.TryGetValue("ocean", out var ep)
            && ep.Url == "http://127.0.0.1:1820"
            && ep.TokenFile == Path.Combine(multiRoot, "remote-tokens", "ocean-transfer-token.txt"),
            "multi-host ManagerPaths.From populates TransferAgents only for remote regions with TransferPort");
        Require(multiPaths.Argv(Scripts.Transfer, "mainland", ["abort-stale", "--transfer", "tx1", "--min-age", "900", "--peer", "ocean"])!
            .SequenceEqual(["abort-stale", "--store", Path.Combine(multiRoot, "mainland", "data", "shard-host", "transfers.sqlite"),
                "--transfer", "tx1", "--min-age", "900", "--peer-url", "http://127.0.0.1:1820",
                "--peer-token-file", Path.Combine(multiRoot, "remote-tokens", "ocean-transfer-token.txt")]),
            "multi-host HostPaths.Argv emits --peer-url and --peer-token-file for remote peer");
        Require(multiPaths.Argv(Scripts.Transfer, "ocean", ["abort-stale", "--transfer", "tx2", "--min-age", "900", "--peer", "mainland"])!
            .SequenceEqual(["abort-stale", "--store", Path.Combine(multiRoot, "ocean", "data", "shard-host", "transfers.sqlite"),
                "--transfer", "tx2", "--min-age", "900", "--peer-store", Path.Combine(multiRoot, "mainland", "data", "shard-host", "transfers.sqlite")]),
            "multi-host HostPaths.Argv falls back to --peer-store for local peer");
        Require(multiPaths.GaiaConfig == control.Config
            && multiPaths.Argv(Scripts.Gaia, "", ["status"])!.SequenceEqual(["--config", control.Config, "status"])
            && multiPaths.Argv(Scripts.Group, "mainland", ["status", "--region", "mainland"])!.SequenceEqual(["--config", multiPortCfg, "status", "--region", "mainland"]),
            "ManagerPaths.From separates GaiaConfig from GroupConfig");

        // DynamicMeshClient lets ManagerSession start before ipc.json exists and route once the node starts.
        var dynState = Path.Combine(dir, "dyn-mesh-state");
        Directory.CreateDirectory(dynState);
        var dynClient = new Civ13.ServerManagement.Mesh.DynamicMeshClient(dynState, TimeSpan.FromSeconds(5));
        var dynLocalCalls = new List<string>();
        var dynControl = control with { Group = control.Group! with { Config = multiCfg } };
        using (var dynSession = ManagerSession.Open(dynControl, clock,
                step => {
                    dynLocalCalls.Add(string.Join(" ", step.ArgumentList));
                    if (step.ArgumentList.Contains("diagnose"))
                        return (0, "{\"schema\":1,\"ok\":true,\"findings\":[" +
                            "{\"id\":\"L7\",\"region\":\"ocean\",\"class\":\"safe\",\"detail\":\"remote\",\"evidence\":{},\"heal\":\"L7\",\"step\":null}]}", "");
                    return (0, "{\"ok\":true,\"healed\":true,\"finding\":\"L7\"}", "");
                }, dynClient)) {
            await dynSession!.Tick(CancellationToken.None);
            Require(!dynLocalCalls.Any(l => l.Contains("ocean")), "missing ipc.json fails closed without running remote region locally");
        }

        using (var dynListener = new System.Net.Sockets.TcpListener(System.Net.IPAddress.Loopback, 0)) {
            dynListener.Start();
            var dynPort = ((System.Net.IPEndPoint)dynListener.LocalEndpoint).Port;
            var dynToken = new string('7', 64);
            var dynSeen = new List<string>();
            var dynServer = Task.Run(async () => {
                using var conn = await dynListener.AcceptTcpClientAsync();
                var stream = conn.GetStream();
                var buf = new MemoryStream();
                var chunk = new byte[4096];
                Civ13.ServerManagement.Mesh.Rm01Frame? req = null;
                while (req == null) {
                    var n = await stream.ReadAsync(chunk);
                    if (n == 0) break;
                    buf.Write(chunk, 0, n);
                    req = Civ13.ServerManagement.Mesh.Rm01.TryDecode(buf.ToArray(), out _);
                }
                if (req != null) {
                    dynSeen.Add(req.Header["op"]!.GetValue<string>() + ":" + req.Header["region"]?.GetValue<string>());
                    await stream.WriteAsync(Civ13.ServerManagement.Mesh.Rm01.Encode(new System.Text.Json.Nodes.JsonObject {
                        ["ok"] = true, ["exit"] = 0, ["control_line"] = "{\"ok\":true,\"healed\":true,\"finding\":\"L7\"}",
                    }));
                }
            });
            File.WriteAllText(Path.Combine(dynState, Civ13.ServerManagement.Mesh.MeshIpcInfo.TokenFile), dynToken);
            File.WriteAllText(Path.Combine(dynState, Civ13.ServerManagement.Mesh.MeshIpcInfo.InfoFile), JsonSerializer.Serialize(new {
                schema = Civ13.ServerManagement.Mesh.MeshIpcInfo.Schema, host = "127.0.0.1", port = dynPort,
                pid = Environment.ProcessId, php_version = "8.6.1", started_unix = 1798000000,
                token_file = Civ13.ServerManagement.Mesh.MeshIpcInfo.TokenFile,
            }));
            using var dynSession2 = ManagerSession.Open(dynControl, new FixedClock(clock.Now + TimeSpan.FromMinutes(10)),
                step => {
                    dynLocalCalls.Add(string.Join(" ", step.ArgumentList));
                    if (step.ArgumentList.Contains("diagnose"))
                        return (0, "{\"schema\":1,\"ok\":true,\"findings\":[" +
                            "{\"id\":\"L7\",\"region\":\"ocean\",\"class\":\"safe\",\"detail\":\"remote\",\"evidence\":{},\"heal\":\"L7\",\"step\":null}]}", "");
                    return (0, "{\"ok\":true,\"healed\":true,\"finding\":\"L7\"}", "");
                }, dynClient);
            await dynSession2!.Tick(CancellationToken.None);
            await dynServer;
            Require(dynSeen.SequenceEqual(["bsm.invoke:ocean"]), "DynamicMeshClient routes remote heal once ipc.json appears: " + string.Join(",", dynSeen));
        }

        // Single-host ManagerSession with DynamicMeshClient pointing at nonexistent folder never touches it.
        var missingDynState = Path.Combine(dir, "never-exists-mesh");
        var missingDyn = new Civ13.ServerManagement.Mesh.DynamicMeshClient(missingDynState, TimeSpan.FromSeconds(5));
        using (var singleDyn = ManagerSession.Open(control with { Group = control.Group! with { Config = singleCfg } }, clock,
                _ => (0, "{\"schema\":1,\"ok\":true,\"findings\":[{\"id\":\"L7\",\"region\":\"mainland\",\"class\":\"safe\",\"detail\":\"local\",\"evidence\":{},\"heal\":\"L7\",\"step\":null}]}", ""),
                missingDyn)) {
            await singleDyn!.Tick(CancellationToken.None);
        }
        Require(!Directory.Exists(missingDynState), "single-host ManagerSession with DynamicMeshClient leaves runner unwrapped");
    }

    private sealed class TestMeshClient(Func<string, System.Text.Json.Nodes.JsonObject?, Civ13.ServerManagement.Mesh.MeshReply> handler)
        : Civ13.ServerManagement.Mesh.IMeshClient {
        public Task<Civ13.ServerManagement.Mesh.MeshReply> Request(string op, System.Text.Json.Nodes.JsonObject? fields = null, byte[]? payload = null, CancellationToken ct = default) =>
            Task.FromResult(handler(op, fields));
    }
}
