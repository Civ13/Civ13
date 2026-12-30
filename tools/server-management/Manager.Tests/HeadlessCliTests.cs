using System.Net;
using System.Net.Http.Headers;
using System.Text;
using System.Text.Json;
using System.Text.Json.Nodes;
using Civ13.ServerManagement.Manager;
using Civ13.ServerManagement.Manager.Cli;

internal static class HeadlessCliTests {
    public static async Task RunAsync(Action<bool, string> check, DateTimeOffset t0) {
        var scratchRoot = Path.Combine(Path.GetTempPath(), "bsm-headless-tests-" + Guid.NewGuid().ToString("N"));
        Directory.CreateDirectory(scratchRoot);
        try {
            await TestCompanionDiscoveryAndMultiGroupReconcileAsync(check, t0, Path.Combine(scratchRoot, "multi"));
            await TestCliArgValidationAndSubcommandsAsync(check, t0, Path.Combine(scratchRoot, "cli"));
            await TestOperatorHttpApiAndLiveLoopbackAsync(check, t0, Path.Combine(scratchRoot, "http"));
            await TestEdgeStatusPusherAndPayloadSanitizationAsync(check, t0, Path.Combine(scratchRoot, "edge"));
            await TestDaemonLifecycleAndCompanion24HourCapAsync(check, t0, Path.Combine(scratchRoot, "daemon"));
        } finally {
            try { Directory.Delete(scratchRoot, recursive: true); } catch (IOException) { }
        }
    }

    private sealed record SyntheticFleet(
        string BaseDir,
        string MainConfig,
        string ShardGroupScript,
        string OperatorTokenFile,
        string StatusTokenFile,
        string OperatorToken,
        string StatusToken,
        IReadOnlyDictionary<string, string> CompanionConfigs,
        IReadOnlyDictionary<string, string> StateDirs);

    private static SyntheticFleet CreateFleetWithAllTenGames(string baseDir, IReadOnlySet<string>? dormantCompanions = null) {
        Directory.CreateDirectory(baseDir);
        var repoDir = Path.Combine(baseDir, "repo", "Civ13");
        var shardScript = Path.Combine(repoDir, "scripts", "shard-group", "shard_group.py");
        var gaiaScript = Path.Combine(repoDir, "scripts", "gaia-host", "gaia_host.py");
        var transferScript = Path.Combine(repoDir, "tools", "transfer_storage", "agent.py");
        Directory.CreateDirectory(Path.GetDirectoryName(shardScript)!);
        Directory.CreateDirectory(Path.GetDirectoryName(gaiaScript)!);
        Directory.CreateDirectory(Path.GetDirectoryName(transferScript)!);
        File.WriteAllText(shardScript, "# synthetic shard_group.py\n");
        File.WriteAllText(gaiaScript, "# synthetic gaia_host.py\n");
        File.WriteAllText(transferScript, "# synthetic agent.py\n");

        var configsDir = Path.Combine(baseDir, "configs");
        Directory.CreateDirectory(configsDir);
        var mainConfig = Path.Combine(configsDir, "group.json");
        var mainRoot = Path.Combine(baseDir, "roots", "main-world");
        Directory.CreateDirectory(mainRoot);

        var companionSpecs = new (string Slug, string Game, int Port, (string Id, string Kind, string? Map)[] Regions)[] {
            ("tdm", "civ13", 1961, [("barracks", "BARRACKS", "maps/special/tdm_barracks.dmm"), ("battle", "BATTLE", "maps/1013/karak.dmm")]),
            ("pocket-stronghold", "ps13", 1981, [("stronghold", "PS13_ROUND", null)]),
            ("fortress", "ps13", 2001, [("lobby", "PS13_LOBBY", null), ("fort1", "PS13_FORT", null)]),
            ("hotel", "civ13", 2021, [("hotel", "HOTEL", "maps/special/hotel_delphine.dmm")]),
            ("deep-crew", "civ13", 1941, [("deep-crew", "ROUNDS", "maps/EFT/deep_crew.dmm")]),
            ("sol-zero", "civ13", 2041, [("sol-zero", "ROUNDS", "maps/landing_party/landing_party.dmm")]),
            ("outbreak", "civ13", 1921, [("outbreak", "OUTBREAK", "maps/outbreak/outbreak.dmm")]),
            ("station", "civ13", 1901, [("station", "STATION", "maps/EFT/station_extended.dmm")]),
            ("kepler-station", "kepler", 1925, [("station", "KEPLER_STATION", null)]),
        };

        var companionConfigs = new Dictionary<string, string>(StringComparer.Ordinal);
        var stateDirs = new Dictionary<string, string>(StringComparer.Ordinal) {
            ["main-world"] = mainRoot,
        };
        var alsoServePaths = new JsonArray();

        foreach (var spec in companionSpecs) {
            var compRoot = Path.Combine(baseDir, "roots", spec.Slug);
            Directory.CreateDirectory(compRoot);
            var compPath = Path.Combine(configsDir, spec.Slug + ".json");
            var isDormant = dormantCompanions != null && dormantCompanions.Contains(spec.Slug);

            var regArray = new JsonArray();
            var idx = 0;
            foreach (var r in spec.Regions) {
                var rObj = new JsonObject {
                    ["id"] = r.Id,
                    ["name"] = r.Id,
                    ["kind"] = r.Kind,
                    ["port"] = spec.Port + idx++,
                };
                if (r.Map != null) rObj["map"] = r.Map;
                if (isDormant) rObj["keep_down"] = true;
                regArray.Add(rObj);
            }

            var compJson = new JsonObject {
                ["group"] = "grp-" + spec.Slug,
                ["game"] = spec.Game,
                ["repository"] = spec.Game == "civ13" ? repoDir : Path.Combine(baseDir, "repo", spec.Game),
                ["root"] = compRoot,
                ["served_by"] = mainConfig,
                ["regions"] = regArray,
            };
            File.WriteAllText(compPath, compJson.ToJsonString());
            companionConfigs[spec.Slug] = compPath;
            stateDirs[spec.Slug] = compRoot;
            alsoServePaths.Add(compPath);
        }

        var mainJson = new JsonObject {
            ["group"] = "civ13-live",
            ["game"] = "civ13",
            ["repository"] = repoDir,
            ["root"] = mainRoot,
            ["relay_port"] = 1714,
            ["also_serve"] = alsoServePaths,
            ["regions"] = new JsonArray {
                new JsonObject { ["id"] = "gate", ["name"] = "Gateway", ["kind"] = "GATEWAY", ["port"] = 1714 },
                new JsonObject { ["id"] = "gaia", ["name"] = "Gaia", ["kind"] = "SURFACE", ["port"] = 1715 },
            },
        };
        File.WriteAllText(mainConfig, mainJson.ToJsonString());

        var opToken = "op_token_0123456789abcdef_secret_value";
        var stToken = "status_token_fedcba9876543210_secret";
        var opTokenFile = Path.Combine(baseDir, "operator.token");
        var stTokenFile = Path.Combine(baseDir, "status.token");
        File.WriteAllText(opTokenFile, opToken + "\n");
        File.WriteAllText(stTokenFile, stToken + "\n");

        return new SyntheticFleet(baseDir, mainConfig, shardScript, opTokenFile, stTokenFile, opToken, stToken, companionConfigs, stateDirs);
    }

    private static JsonElement ParseJson(string json) => JsonDocument.Parse(json).RootElement.Clone();

    private static async Task TestCompanionDiscoveryAndMultiGroupReconcileAsync(
            Action<bool, string> check, DateTimeOffset t0, string dir) {
        var fleet = CreateFleetWithAllTenGames(dir, new HashSet<string> { "hotel" });

        // 1. Discovery across main + all 9 companion games
        var (main, companions, warnings) = GroupDiscovery.DiscoverAll(fleet.MainConfig, includeAlsoServe: true);
        check(warnings.Count == 0, "discover 10 games with zero warnings");
        check(main.IsMain && main.GameSlug == "main-world" && main.Regions.Count == 2, "main group discovered");
        check(companions.Count == 9, "all 9 companion games discovered");
        foreach (var expectedSlug in GroupDiscovery.CompanionGameOrder)
            check(companions.Any(c => c.GameSlug == expectedSlug), "discovered companion slug " + expectedSlug);

        var hotelTarget = companions.First(c => c.GameSlug == "hotel");
        check(hotelTarget.Dormant && !hotelTarget.Enabled, "keep_down companion detected as dormant");
        check(companions.Where(c => c.GameSlug != "hotel").All(c => c.Enabled && !c.Dormant), "other 8 companions enabled");

        // HostScriptPaths resolves shard_group.py from main group.json AND from a PS13/Kepler companion via served_by
        var mainScripts = HostScriptPaths.Resolve(fleet.MainConfig);
        check(Path.GetFullPath(mainScripts.ShardGroup) == Path.GetFullPath(fleet.ShardGroupScript), "resolve shard_group.py from main group.json");
        var keplerScripts = HostScriptPaths.Resolve(fleet.CompanionConfigs["kepler-station"]);
        check(Path.GetFullPath(keplerScripts.ShardGroup) == Path.GetFullPath(fleet.ShardGroupScript), "resolve shard_group.py from kepler companion via served_by");

        // 2. Reconcile across main + 8 enabled companions (hotel dormant -> skipped, outbreak externally locked -> lock_conflict)
        using var externalOutbreakLock = ManagerLock.TryAcquire(fleet.StateDirs["outbreak"]);
        check(externalOutbreakLock != null, "acquired simulated external lock on outbreak");

        var clock = new TestClock(t0);
        var runner = new TestRunner();
        runner.On = (_, args) => {
            var cfgIdx = Array.IndexOf(args, "--config");
            var cfgPath = cfgIdx >= 0 && cfgIdx + 1 < args.Length ? args[cfgIdx + 1] : "";
            var groupStem = Path.GetFileNameWithoutExtension(cfgPath);
            if (args.Contains("diagnose")) {
                if (groupStem == "kepler-station") {
                    return new HostReply(0, ParseJson("{\"schema\":1,\"ok\":true,\"findings\":[{\"id\":\"L1\",\"region\":\"station\",\"class\":\"safe\",\"detail\":\"stale lock\",\"heal\":\"L1\",\"evidence\":{\"players\":0}}]}"), "", false);
                }
                if (groupStem == "pocket-stronghold") {
                    return new HostReply(0, ParseJson("{\"schema\":1,\"ok\":true,\"findings\":[{\"id\":\"P11\",\"region\":\"stronghold\",\"class\":\"bounded_retry\",\"detail\":\"start failed\",\"heal\":null,\"evidence\":{\"world_running\":false,\"players\":0}}]}"), "", false);
                }
                return new HostReply(0, ParseJson("{\"schema\":1,\"ok\":true,\"findings\":[]}"), "", false);
            }
            if (args.Contains("heal"))
                return new HostReply(0, ParseJson("{\"ok\":true,\"healed\":true}"), "", false);
            if (args.Contains("start"))
                return new HostReply(0, ParseJson("{\"ok\":true}"), "", false);
            return new HostReply(0, ParseJson("{\"ok\":true}"), "", false);
        };

        using var coordinator = MultiGroupCoordinator.TryOpen(fleet.MainConfig, runner, clock, alsoCompanions: true);
        check(coordinator != null, "coordinator opened main group lock");
        check(MultiGroupCoordinator.TryOpen(fleet.MainConfig, runner, clock, alsoCompanions: false) == null, "second coordinator refused while main lock held");

        var report1 = await coordinator!.TickAsync(CancellationToken.None);
        check(report1.Groups.Count == 10, "tick report lists main + 9 companions");
        check(report1.Groups.Count(g => g.Managed) == 8, "main + 7 unlocked enabled companions managed (hotel dormant, outbreak lock_conflict)");
        check(report1.Groups.Single(g => g.GameSlug == "hotel") is { Managed: false, LockConflict: false }, "dormant hotel skipped cleanly");
        check(report1.Groups.Single(g => g.GameSlug == "outbreak") is { Managed: false, LockConflict: true }, "externally locked outbreak reported lock_conflict without crashing others");

        // Verify per-group state.json & journal.jsonl & heals executed for kepler-station and pocket-stronghold
        check(runner.Calls.Any(c => c.Args.Contains(fleet.CompanionConfigs["kepler-station"]) && c.Args.Contains("heal") && c.Args.Contains("L1")),
            "kepler-station healed L1");
        check(runner.Calls.Any(c => c.Args.Contains(fleet.CompanionConfigs["pocket-stronghold"]) && c.Args.Contains("start") && c.Args.Contains("stronghold")),
            "pocket-stronghold cold-started stronghold");
        check(!runner.Calls.Any(c => c.Args.Contains(fleet.CompanionConfigs["hotel"])), "dormant hotel never diagnosed");
        check(!runner.Calls.Any(c => c.Args.Contains(fleet.CompanionConfigs["outbreak"])), "locked outbreak never diagnosed");
        check(StateFile.Read(fleet.StateDirs["main-world"])?.Tick == 1, "main state.json written");
        check(StateFile.Read(fleet.StateDirs["kepler-station"])?.Tick == 1, "kepler-station state.json written");
        check(File.Exists(ManagerFiles.Journal(fleet.StateDirs["kepler-station"])), "kepler-station journal.jsonl written");

        // 3. Dynamic switch-on of hotel & release of external lock on outbreak: next tick picks up all 10 games!
        externalOutbreakLock!.Dispose();
        var hotelObj = JsonNode.Parse(File.ReadAllText(fleet.CompanionConfigs["hotel"]))!.AsObject();
        hotelObj["regions"]![0]!["keep_down"] = false;
        File.WriteAllText(fleet.CompanionConfigs["hotel"], hotelObj.ToJsonString());

        clock.Now = clock.Now.AddSeconds(30);
        var report2 = await coordinator.TickAsync(CancellationToken.None);
        check(report2.Groups.Count(g => g.Managed) == 10, "all 10 games managed after hotel enabled and outbreak lock freed");
        check(MultiGroupCoordinator.IsLockHeld(fleet.StateDirs["hotel"]), "hotel manager.lock acquired");

        // Dynamic switch-off of hotel releases its manager.lock on the next tick
        hotelObj["regions"]![0]!["keep_down"] = true;
        File.WriteAllText(fleet.CompanionConfigs["hotel"], hotelObj.ToJsonString());
        clock.Now = clock.Now.AddSeconds(30);
        var report3 = await coordinator.TickAsync(CancellationToken.None);
        check(!report3.Groups.Single(g => g.GameSlug == "hotel").Managed, "hotel unmanaged when switched off");
        check(!MultiGroupCoordinator.IsLockHeld(fleet.StateDirs["hotel"]), "hotel manager.lock released when switched off");
    }

    private static async Task TestCliArgValidationAndSubcommandsAsync(
            Action<bool, string> check, DateTimeOffset t0, string dir) {
        var fleet = CreateFleetWithAllTenGames(dir);

        // Non-loopback HTTP binds must always be refused
        foreach (var badBind in new[] { "0.0.0.0", "::", "::1", "localhost", "192.168.1.5", "*" }) {
            var badErr = new StringWriter();
            var code = await CliApplication.RunAsync(
                ["daemon", "--config", fleet.MainConfig, "--http-bind", badBind, "--http-port", "47310", "--token-file", fleet.OperatorTokenFile],
                TextWriter.Null, badErr);
            check(code == 2 && badErr.ToString().Contains("127.0.0.1"), "CLI refuses non-loopback bind " + badBind);
        }

        // Invalid flag combinations
        string[][] invalidInvocations = [
            ["unknown-cmd", "--config", fleet.MainConfig],
            ["tick"],
            ["daemon", "--config", fleet.MainConfig, "--http-port", "47310"],
            ["daemon", "--config", fleet.MainConfig, "--token-file", fleet.OperatorTokenFile],
            ["daemon", "--config", fleet.MainConfig, "--status-push-url", "https://edge.example.com/status.json"],
            ["daemon", "--config", fleet.MainConfig, "--status-push-url", "http://edge.example.com/status.json", "--status-token-file", fleet.StatusTokenFile],
            ["daemon", "--config", fleet.MainConfig, "--status-push-url", "https://user:secret@edge.example.com/status.json", "--status-token-file", fleet.StatusTokenFile],
            ["daemon", "--config", fleet.MainConfig, "--interval-seconds", "0"],
            ["journal", "--config", fleet.MainConfig, "--tail", "0"],
            ["journal", "--config", fleet.MainConfig, "--tail", "65"],
            ["ack", "--config", fleet.MainConfig, "--finding", "L1"],
            ["ack", "--config", fleet.MainConfig, "--finding", "BAD", "--since", "2026-12-29T15:00:00Z"],
            ["game-on", "--config", fleet.MainConfig, "--game", "unknown-game"],
            ["game-on", "--config", fleet.MainConfig, "--game", "main-world"],
            ["game-off", "--config", fleet.MainConfig, "--game", "hotel", "--port", "2021"],
        ];
        foreach (var badArgs in invalidInvocations) {
            var code = await CliApplication.RunAsync(badArgs, TextWriter.Null, TextWriter.Null);
            check(code == 2, "CLI rejects invalid args: " + string.Join(' ', badArgs));
        }

        // Weak token file rejected with exit 2
        var weakTokenFile = Path.Combine(dir, "weak.token");
        File.WriteAllText(weakTokenFile, "short");
        check(await CliApplication.RunAsync(
            ["tick", "--config", fleet.MainConfig, "--status-push-url", "https://edge.example.com/status.json", "--status-token-file", weakTokenFile],
            TextWriter.Null, TextWriter.Null, new TestRunner(), new TestClock(t0), new TestPushTransport()) == 2,
            "CLI rejects weak <16-char token file");

        // End-to-end CLI subcommands: tick, pause, resume, ack (with auto-resolved region), status, journal, games, game-on, game-off, check-update
        var clock = new TestClock(t0);
        var pushTransport = new TestPushTransport();
        var runner = new TestRunner();
        runner.On = (_, args) => {
            if (args.Contains("diagnose")) {
                if (args.Contains(fleet.MainConfig))
                    return new HostReply(0, ParseJson("{\"schema\":1,\"ok\":true,\"findings\":[{\"id\":\"T9\",\"region\":\"gaia\",\"class\":\"escalate\",\"detail\":\"relay err\",\"heal\":null,\"step\":\"Check relay log at /opt/civ13/secret/relay.jsonl\"}]}"), "", false);
                return new HostReply(0, ParseJson("{\"schema\":1,\"ok\":true,\"findings\":[]}"), "", false);
            }
            if (args.Contains("games"))
                return new HostReply(0, ParseJson("{\"games\":[{\"id\":\"main-world\",\"config\":\"" + fleet.MainConfig.Replace("\\", "/") + "\",\"enabled\":true},{\"id\":\"kepler-station\",\"enabled\":true,\"set_up\":true,\"state\":\"running\",\"port\":1925,\"players\":6,\"config\":\"" + fleet.CompanionConfigs["kepler-station"].Replace("\\", "/") + "\"}]}"), "", false);
            if (args.Contains("game-on") || args.Contains("game-off"))
                return new HostReply(0, ParseJson("{\"accepted\":true,\"config\":\"/opt/civ13/configs/kepler-station.json\"}"), "", false);
            if (args.Contains("check-update"))
                return new HostReply(0, ParseJson("{\"ok\":true,\"update_available\":false,\"repository\":\"/opt/civ13/repo\"}"), "", false);
            if (args.Contains("status"))
                return new HostReply(0, ParseJson("{\"regions\":{\"gaia\":{\"state\":\"awake\",\"busy\":false,\"region_view\":{\"players\":3}}}}"), "", false);
            return new HostReply(0, ParseJson("{\"ok\":true}"), "", false);
        };

        var tickOut = new StringWriter();
        var tickExit = await CliApplication.RunAsync(
            ["tick", "--config", fleet.MainConfig, "--also-companions", "--status-push-url", "https://edge.example.com/status.json", "--status-token-file", fleet.StatusTokenFile],
            tickOut, TextWriter.Null, runner, clock, pushTransport);
        check(tickExit == 0, "CLI tick --also-companions exits 0");
        var tickJson = ParseJson(tickOut.ToString());
        check(tickJson.GetProperty("groups").GetArrayLength() == 10 && tickJson.GetProperty("escalations_total").GetInt32() == 1, "CLI tick JSON reports 10 groups and 1 escalation");
        check(pushTransport.Calls.Count == 1 && pushTransport.Calls[0].Token == fleet.StatusToken, "CLI tick pushed public status with X-Status-Token");

        // CLI ack without --region auto-infers region 'gaia' from state.json escalation!
        var mainState = StateFile.Read(fleet.StateDirs["main-world"])!;
        var escSince = mainState.Escalations.Single(e => e.Id == "T9").Since.ToString("o");
        var ackOut = new StringWriter();
        var ackExit = await CliApplication.RunAsync(
            ["ack", "--config", fleet.MainConfig, "--finding", "T9", "--since", escSince],
            ackOut, TextWriter.Null, runner, clock);
        check(ackExit == 0 && ParseJson(ackOut.ToString()).GetProperty("region").GetString() == "gaia",
            "CLI ack infers unique escalated region from state.json when --region is omitted");

        // CLI pause --also-companions queues pause for main + 9 companions, applied on next tick
        var pauseOut = new StringWriter();
        check(await CliApplication.RunAsync(["pause", "--config", fleet.MainConfig, "--also-companions"], pauseOut, TextWriter.Null) == 0, "CLI pause exits 0");
        check(ParseJson(pauseOut.ToString()).GetProperty("groups_queued").GetInt32() == 10, "CLI pause --also-companions queued 10 groups");

        check(await CliApplication.RunAsync(["tick", "--config", fleet.MainConfig, "--also-companions"], new StringWriter(), TextWriter.Null, runner, clock) == 0, "CLI tick consumes pause and ack");
        check(StateFile.Read(fleet.StateDirs["main-world"])!.Paused && StateFile.Read(fleet.StateDirs["kepler-station"])!.Paused, "pause applied to main and companions");

        check(await CliApplication.RunAsync(["resume", "--config", fleet.MainConfig, "--also-companions"], new StringWriter(), TextWriter.Null) == 0, "CLI resume exits 0");
        check(await CliApplication.RunAsync(["tick", "--config", fleet.MainConfig, "--also-companions"], new StringWriter(), TextWriter.Null, runner, clock) == 0, "CLI tick consumes resume");
        check(!StateFile.Read(fleet.StateDirs["main-world"])!.Paused && !StateFile.Read(fleet.StateDirs["kepler-station"])!.Paused, "resume applied to main and companions");

        // CLI status & journal & games & game-on & game-off & check-update
        var statusOut = new StringWriter();
        check(await CliApplication.RunAsync(["status", "--config", fleet.MainConfig, "--also-companions"], statusOut, TextWriter.Null, runner, clock) == 0, "CLI status exits 0");
        check(!statusOut.ToString().Contains(fleet.BaseDir, StringComparison.OrdinalIgnoreCase), "CLI status strips local filesystem paths");

        var journalOut = new StringWriter();
        check(await CliApplication.RunAsync(["journal", "--config", fleet.MainConfig, "--tail", "5"], journalOut, TextWriter.Null) == 0, "CLI journal exits 0");
        check(journalOut.ToString().Contains("[path]") && !journalOut.ToString().Contains("/opt/civ13/secret"), "CLI journal redacts embedded paths");

        var gamesOut = new StringWriter();
        check(await CliApplication.RunAsync(["games", "--config", fleet.MainConfig], gamesOut, TextWriter.Null, runner, clock) == 0, "CLI games exits 0");
        check(!gamesOut.ToString().Contains("kepler-station.json"), "CLI games strips config paths");

        var gameOnOut = new StringWriter();
        check(await CliApplication.RunAsync(["game-on", "--config", fleet.MainConfig, "--game", "kepler-station", "--port", "1925", "--apply"], gameOnOut, TextWriter.Null, runner, clock) == 0, "CLI game-on exits 0");
        check(runner.Calls.Any(c => c.Args.SequenceEqual(new[] { "--config", Path.GetFullPath(fleet.MainConfig), "game-on", "--game", "kepler-station", "--port", "1925", "--apply" })),
            "CLI game-on delegates exact argv to shard_group.py");

        check(await CliApplication.RunAsync(["game-off", "--config", fleet.MainConfig, "--game", "hotel", "--apply"], new StringWriter(), TextWriter.Null, runner, clock) == 0, "CLI game-off exits 0");
        check(await CliApplication.RunAsync(["check-update", "--config", fleet.MainConfig, "--game", "kepler-station", "--region", "station"], new StringWriter(), TextWriter.Null, runner, clock) == 0, "CLI check-update companion exits 0");
        check(runner.Calls.Any(c => c.Args.SequenceEqual(new[] { "--config", Path.GetFullPath(fleet.CompanionConfigs["kepler-station"]), "check-update", "--region", "station" })),
            "CLI check-update delegates to companion config");
    }

    private static async Task TestOperatorHttpApiAndLiveLoopbackAsync(
            Action<bool, string> check, DateTimeOffset t0, string dir) {
        var fleet = CreateFleetWithAllTenGames(dir);
        var clock = new TestClock(t0);
        var runner = new TestRunner();
        runner.On = (_, args) => {
            if (args.Contains("diagnose")) {
                if (args.Contains(fleet.CompanionConfigs["kepler-station"]))
                    return new HostReply(0, ParseJson("{\"schema\":1,\"ok\":true,\"findings\":[{\"id\":\"T9\",\"region\":\"station\",\"class\":\"escalate\",\"detail\":\"err\",\"heal\":null,\"step\":\"Fix relay token=my_secret_token_123 at /etc/civ13/secret.json and /var/lib/civ13/relay.db\\u001b[31mRED\"}]}"), "", false);
                return new HostReply(0, ParseJson("{\"schema\":1,\"ok\":true,\"findings\":[]}"), "", false);
            }
            if (args.Contains("status"))
                return new HostReply(0, ParseJson("{\"regions\":{\"gaia\":{\"state\":\"awake\",\"busy\":false,\"region_view\":{\"players\":5}},\"gate\":{\"state\":\"awake\",\"busy\":false,\"region_view\":{\"players\":0}}}}"), "", false);
            if (args.Contains("games"))
                return new HostReply(0, ParseJson("{\"games\":[{\"id\":\"kepler-station\",\"enabled\":true,\"set_up\":true,\"state\":\"running\",\"port\":1925,\"players\":2,\"config\":\"/opt/civ13/kepler-station.json\"}]}"), "", false);
            if (args.Contains("game-on") || args.Contains("game-off") || args.Contains("check-update"))
                return new HostReply(0, ParseJson("{\"ok\":true,\"accepted\":true,\"root\":\"D:\\\\secret\\\\root\"}"), "", false);
            return new HostReply(0, ParseJson("{\"ok\":true}"), "", false);
        };

        // 1. Strict non-loopback bind refusal in LoopbackOperatorServer constructor
        using var coordinator = MultiGroupCoordinator.TryOpen(fleet.MainConfig, runner, clock, alsoCompanions: true)!;
        await coordinator.TickAsync(CancellationToken.None);

        var apiHandler = new OperatorApiHandler(
            coordinator, fleet.MainConfig, runner, clock, fleet.OperatorTokenFile,
            readRatePerMinute: 6, commandRatePerMinute: 10);

        foreach (var refusedHost in new[] { "0.0.0.0", "::", "::1", "localhost", "10.0.0.1", "" }) {
            var threw = false;
            try { using var _ = new LoopbackOperatorServer(refusedHost, 0, apiHandler); }
            catch (ArgumentException) { threw = true; }
            check(threw, "LoopbackOperatorServer refuses bind host '" + refusedHost + "'");
        }

        // 2. Live ephemeral loopback 127.0.0.1:0 HTTP integration tests
        using var server = new LoopbackOperatorServer("127.0.0.1", 0, apiHandler);
        server.Start();
        check(server.BoundPort > 0, "ephemeral 127.0.0.1:0 bound port > 0");
        var baseUri = new Uri($"http://127.0.0.1:{server.BoundPort}");

        using var http = new HttpClient { BaseAddress = baseUri, Timeout = TimeSpan.FromSeconds(5) };

        // Unauthenticated & wrong bearer token -> 401
        using (var unauthResp = await http.GetAsync("/api/health")) {
            check(unauthResp.StatusCode == HttpStatusCode.Unauthorized, "unauthenticated GET /api/health returns 401");
            check(unauthResp.Headers.WwwAuthenticate.Any(h => h.Scheme == "Bearer"), "401 includes WWW-Authenticate Bearer");
        }
        using (var wrongReq = new HttpRequestMessage(HttpMethod.Get, "/api/status")) {
            wrongReq.Headers.Authorization = new AuthenticationHeaderValue("Bearer", "wrong_token_0123456789abcdef");
            using var wrongResp = await http.SendAsync(wrongReq);
            check(wrongResp.StatusCode == HttpStatusCode.Unauthorized, "wrong bearer token returns 401");
        }

        http.DefaultRequestHeaders.Authorization = new AuthenticationHeaderValue("Bearer", fleet.OperatorToken);

        // GET /api/health
        using (var healthResp = await http.GetAsync("/api/health")) {
            check(healthResp.StatusCode == HttpStatusCode.OK, "authenticated GET /api/health returns 200");
            check(healthResp.Headers.CacheControl?.NoStore == true, "HTTP response sets Cache-Control: no-store");
            var body = ParseJson(await healthResp.Content.ReadAsStringAsync());
            check(body.GetProperty("ok").GetBoolean() && body.GetProperty("active_groups").GetInt32() == 10, "/api/health reports 10 active groups");
        }

        // GET /api/status (verify companions + escalations + zero paths/secrets leaked)
        string keplerEscalationSince;
        using (var statusResp = await http.GetAsync("/api/status")) {
            check(statusResp.StatusCode == HttpStatusCode.OK, "GET /api/status returns 200");
            var rawStatus = await statusResp.Content.ReadAsStringAsync();
            check(!rawStatus.Contains("/opt/civ13") && !rawStatus.Contains("/var/lib/civ13") && !rawStatus.Contains(fleet.BaseDir, StringComparison.OrdinalIgnoreCase),
                "/api/status strips all filesystem paths");
            var statusJson = ParseJson(rawStatus);
            check(statusJson.GetProperty("companions").GetArrayLength() == 9, "/api/status lists all 9 companion games");
            var keplerNode = statusJson.GetProperty("companions").EnumerateArray().Single(c => c.GetProperty("game").GetString() == "kepler-station");
            var esc = keplerNode.GetProperty("escalations")[0];
            keplerEscalationSince = esc.GetProperty("since").GetString()!;
            check(esc.GetProperty("step").GetString()!.Contains("[path]"), "/api/status redacts paths inside escalation steps");
        }

        // GET /api/journal?tail=5&game=kepler-station (verify LogProjection control escaping + secret/path redaction)
        File.AppendAllText(ManagerFiles.Journal(fleet.StateDirs["kepler-station"]),
            "raw_trace token=my_secret_token_123 /etc/civ13/secret.json \u001b[31mRED\n");
        using (var journalResp = await http.GetAsync("/api/journal?tail=5&game=kepler-station")) {
            check(journalResp.StatusCode == HttpStatusCode.OK, "GET /api/journal returns 200");
            var rawJournal = await journalResp.Content.ReadAsStringAsync();
            check(!rawJournal.Contains("my_secret_token_123") && !rawJournal.Contains("/etc/civ13/secret.json"),
                "/api/journal leaks neither tokens nor paths");
            var journalJson = ParseJson(rawJournal);
            var lines = journalJson.GetProperty("lines").EnumerateArray().Select(e => e.GetString()!).ToList();
            check(lines.Count >= 2 && lines.All(l => l.Contains("[redacted-secret]") && l.Contains("[path]"))
                && lines.Any(l => l.Contains("\\u001B[31mRED", StringComparison.OrdinalIgnoreCase)),
                "/api/journal sanitizes secrets, paths, and escapes ANSI controls via LogProjection");
        }

        // POST /api/commands: media type check, payload size limit, forbidden command refusal, and valid commands
        using (var badMedia = await http.PostAsync("/api/commands", new StringContent("{\"cmd\":\"pause\"}", Encoding.UTF8, "text/plain"))) {
            check(badMedia.StatusCode == HttpStatusCode.UnsupportedMediaType, "POST /api/commands rejects text/plain with 415");
        }
        var oversized = "{\"cmd\":\"pause\",\"game\":\"" + new string('a', OperatorApiHandler.MaxBodyBytes + 100) + "\"}";
        using (var tooBig = await http.PostAsync("/api/commands", new StringContent(oversized, Encoding.UTF8, "application/json"))) {
            check(tooBig.StatusCode == HttpStatusCode.RequestEntityTooLarge, "POST /api/commands rejects >4 KiB body with 413");
        }
        foreach (var forbiddenCmd in new[] { "kill", "force-unlock", "deploy", "fresh-world" }) {
            using var badCmdResp = await http.PostAsync("/api/commands", new StringContent($"{{\"cmd\":\"{forbiddenCmd}\"}}", Encoding.UTF8, "application/json"));
            check(badCmdResp.StatusCode == HttpStatusCode.BadRequest, "POST /api/commands rejects forbidden cmd " + forbiddenCmd);
        }

        // Valid POST /api/commands: ack, pause, game-on, check-update
        using (var ackResp = await http.PostAsync("/api/commands",
                new StringContent($"{{\"cmd\":\"ack\",\"game\":\"kepler-station\",\"finding\":\"T9\",\"since\":\"{keplerEscalationSince}\"}}", Encoding.UTF8, "application/json"))) {
            check(ackResp.StatusCode == HttpStatusCode.Accepted, "POST /api/commands ack returns 202");
            check(Directory.GetFiles(ManagerFiles.Commands(fleet.StateDirs["kepler-station"]), "*.json").Length == 1, "HTTP ack queued command file in kepler-station stateDir");
        }
        using (var gameOnResp = await http.PostAsync("/api/commands",
                new StringContent("{\"cmd\":\"game-on\",\"game\":\"tdm\",\"port\":1961,\"apply\":false}", Encoding.UTF8, "application/json"))) {
            var txt = await gameOnResp.Content.ReadAsStringAsync();
            check(gameOnResp.StatusCode == HttpStatusCode.OK && !txt.Contains("D:\\secret"), "POST /api/commands game-on returns sanitized 200");
        }
        using (var updateResp = await http.PostAsync("/api/commands",
                new StringContent("{\"cmd\":\"check-update\",\"game\":\"pocket-stronghold\"}", Encoding.UTF8, "application/json"))) {
            check(updateResp.StatusCode == HttpStatusCode.OK, "POST /api/commands check-update returns 200");
        }

        // 3. Deterministic rate limit enforcement & window recovery using FakeClock
        // Read limiter was configured with 6/min; we already made 3 GET requests above, so 3 more succeed and the 7th returns 429!
        for (var i = 0; i < 3; i++) {
            using var okGet = await http.GetAsync("/api/health");
            check(okGet.StatusCode == HttpStatusCode.OK, "GET within rate budget succeeds #" + i);
        }
        using (var throttled = await http.GetAsync("/api/health")) {
            check(throttled.StatusCode == HttpStatusCode.TooManyRequests, "exceeding GET rate budget returns 429");
        }
        // We sent 8 POSTs routed through commandLimiter so far (badMedia + 4 forbidden + ack + game-on + check-update); 2 more hit 10/min, 11th returns 429!
        for (var i = 0; i < 2; i++) {
            using var okPost = await http.PostAsync("/api/commands", new StringContent("{\"cmd\":\"pause\"}", Encoding.UTF8, "application/json"));
            check(okPost.StatusCode == HttpStatusCode.Accepted, "POST within rate budget succeeds #" + i);
        }
        using (var throttledPost = await http.PostAsync("/api/commands", new StringContent("{\"cmd\":\"pause\"}", Encoding.UTF8, "application/json"))) {
            check(throttledPost.StatusCode == HttpStatusCode.TooManyRequests, "exceeding POST command rate budget returns 429");
        }
        clock.Now = clock.Now.AddMinutes(1).AddSeconds(1);
        using (var recovered = await http.GetAsync("/api/health")) {
            check(recovered.StatusCode == HttpStatusCode.OK, "rate limiter recovers after 1-minute clock window");
        }
    }

    private static async Task TestEdgeStatusPusherAndPayloadSanitizationAsync(
            Action<bool, string> check, DateTimeOffset t0, string dir) {
        var fleet = CreateFleetWithAllTenGames(dir);
        var clock = new TestClock(t0);
        var runner = new TestRunner();
        runner.On = (_, args) => {
            if (args.Contains("diagnose")) {
                if (args.Contains(fleet.MainConfig))
                    return new HostReply(0, ParseJson("{\"schema\":1,\"ok\":true,\"findings\":[{\"id\":\"L3\",\"region\":\"gaia\",\"class\":\"escalate\",\"detail\":\"secret=top_secret_val /home/ubuntu/civ13\",\"heal\":null,\"step\":\"Internal operator step /etc/civ13/host.json\"}]}"), "", false);
                return new HostReply(0, ParseJson("{\"schema\":1,\"ok\":true,\"findings\":[]}"), "", false);
            }
            if (args.Contains("status"))
                return new HostReply(0, ParseJson("{\"regions\":{\"gaia\":{\"state\":\"awake\",\"region_view\":{\"players\":7}},\"gate\":{\"state\":\"awake\",\"region_view\":{\"players\":0}}}}"), "", false);
            if (args.Contains("games"))
                return new HostReply(0, ParseJson("{\"games\":[{\"id\":\"tdm\",\"name\":\"Civ13 Barracks and Battle\",\"enabled\":true,\"set_up\":true,\"state\":\"running\",\"port\":1961,\"players\":4,\"config\":\"/home/ubuntu/configs/tdm.json\",\"problem\":\"Bearer secret_jwt_token at /opt/civ13/tdm\",\"worlds\":[{\"id\":\"barracks\",\"name\":\"Barracks\",\"port\":1961,\"front\":true,\"state\":\"awake\",\"players\":4,\"path\":\"/opt/civ13/tdm/barracks\"}]}]}"), "", false);
            return new HostReply(0, ParseJson("{\"ok\":true}"), "", false);
        };

        using var coordinator = MultiGroupCoordinator.TryOpen(fleet.MainConfig, runner, clock, alsoCompanions: true)!;
        await coordinator.TickAsync(CancellationToken.None);

        var publicPayload = await coordinator.BuildPublicEdgeStatusAsync(CancellationToken.None);
        var transport = new TestPushTransport();
        var pusher = new EdgeStatusPusher(
            new Uri("https://assets.example.com/status.json"),
            fleet.StatusTokenFile,
            HttpMethod.Put,
            transport,
            clock);

        var pushRes = await pusher.PushAsync(publicPayload, CancellationToken.None);
        check(pushRes.Ok && pushRes.StatusCode == 200, "EdgeStatusPusher PUT succeeded");
        check(transport.Calls.Count == 1 && transport.Calls[0].Method == HttpMethod.Put, "EdgeStatusPusher sent PUT");
        check(transport.Calls[0].Token == fleet.StatusToken, "EdgeStatusPusher sent X-Status-Token");
        check(transport.Calls[0].Payload.Length <= EdgeStatusPusher.MaxEdgePayloadBytes, "edge payload <= 64 KiB");

        var sentText = Encoding.UTF8.GetString(transport.Calls[0].Payload);
        check(!sentText.Contains("top_secret_val") && !sentText.Contains("secret_jwt_token")
            && !sentText.Contains("/home/ubuntu") && !sentText.Contains("/etc/civ13") && !sentText.Contains("/opt/civ13")
            && !sentText.Contains("Internal operator step") && !sentText.Contains("\"pid\""),
            "public edge /status.json contains zero secrets, zero paths, zero operator escalation text, and zero PIDs");

        var sentJson = ParseJson(sentText);
        check(sentJson.GetProperty("schema").GetInt32() == 1, "edge status schema 1");
        check(sentJson.GetProperty("summary").GetProperty("players_online").GetInt32() == 11, "edge status aggregates 7 + 4 = 11 players online");
        check(!sentJson.GetProperty("summary").GetProperty("healthy").GetBoolean(), "edge status reflects unhealthy boolean when main group has escalation");

        // Oversized >64 KiB world array automatically trims worlds detail to stay strictly <= 64 KiB
        var hugeGames = new JsonArray();
        for (var g = 0; g < 10; g++) {
            var hugeWorlds = new JsonArray();
            for (var w = 0; w < 200; w++) {
                hugeWorlds.Add(new JsonObject {
                    ["id"] = $"slot-{g}-{w}",
                    ["name"] = new string('W', 40),
                    ["state"] = "asleep",
                    ["port"] = 20000 + w,
                });
            }
            hugeGames.Add(new JsonObject { ["id"] = "game-" + g, ["enabled"] = true, ["state"] = "asleep", ["worlds"] = hugeWorlds });
        }
        var hugePayload = new JsonObject { ["schema"] = 1, ["ok"] = true, ["games"] = hugeGames };
        var trimmedBytes = EdgeStatusPusher.SerializeBoundedPublicPayload(hugePayload);
        check(trimmedBytes.Length <= EdgeStatusPusher.MaxEdgePayloadBytes && ParseJson(Encoding.UTF8.GetString(trimmedBytes)).GetProperty("truncated").GetBoolean(),
            "oversized edge status payload is trimmed below 64 KiB");
    }

    private static async Task TestDaemonLifecycleAndCompanion24HourCapAsync(
            Action<bool, string> check, DateTimeOffset t0, string dir) {
        var fleet = CreateFleetWithAllTenGames(dir);
        var clock = new TestClock(t0);
        var runner = new TestRunner();
        var pushTransport = new TestPushTransport();

        // Companion 24-hour escalation bound (8 automatic actions max in 24h even across operator acks)
        runner.On = (_, args) => {
            if (args.Contains("diagnose")) {
                if (args.Contains(fleet.CompanionConfigs["tdm"]))
                    return new HostReply(0, ParseJson("{\"schema\":1,\"ok\":true,\"findings\":[{\"id\":\"L2\",\"region\":\"barracks\",\"class\":\"safe\",\"detail\":\"lock\",\"heal\":\"L2\",\"evidence\":{\"players\":5}}]}"), "", false);
                return new HostReply(0, ParseJson("{\"schema\":1,\"ok\":true,\"findings\":[]}"), "", false);
            }
            if (args.Contains("heal"))
                return new HostReply(1, ParseJson("{\"ok\":false,\"healed\":false,\"refused\":\"still busy\"}"), "", false);
            return new HostReply(0, ParseJson("{\"ok\":true}"), "", false);
        };

        using (var coord = MultiGroupCoordinator.TryOpen(fleet.MainConfig, runner, clock, alsoCompanions: true)!) {
            for (var round = 0; round < 4; round++) {
                for (var i = 0; i < 20; i++) {
                    await coord.TickAsync(CancellationToken.None);
                    clock.Now = clock.Now.AddSeconds(60);
                }
                var tdmState = StateFile.Read(fleet.StateDirs["tdm"])!;
                if (tdmState.Escalations.FirstOrDefault(e => e.Id == "L2") is { } esc)
                    MultiGroupCoordinator.QueueAckCommand(fleet.MainConfig, "tdm", "barracks", "L2", esc.Since);
            }
            var tdmHeals = runner.Calls.Count(c => c.Args.Contains(fleet.CompanionConfigs["tdm"]) && c.Args.Contains("heal"));
            check(tdmHeals == ReconcileLoop.CapActions, "companion tdm respects 24-hour CapActions=8 bound across acks, got " + tdmHeals);
        }

        // Daemon subcommand lifecycle: runs tick + pushes edge status + serves HTTP on 127.0.0.1:0 + shuts down cleanly on token cancel
        using var daemonCts = new CancellationTokenSource();
        var daemonTicks = 0;
        var daemonClock = new CallbackClock(t0, () => {
            daemonTicks++;
            if (daemonTicks >= 2)
                daemonCts.Cancel();
        });
        var daemonOut = new StringWriter();
        var daemonExit = await CliApplication.RunAsync(
            [
                "daemon", "--config", fleet.MainConfig,
                "--also-companions", "--interval-seconds", "30",
                "--http-port", "0", "--token-file", fleet.OperatorTokenFile,
                "--status-push-url", "https://assets.example.com/status.json", "--status-token-file", fleet.StatusTokenFile,
            ],
            daemonOut, TextWriter.Null, runner, daemonClock, pushTransport, daemonCts.Token);
        check(daemonExit == 0, "daemon subcommand exits 0 on clean cancellation");
        var startedEvent = ParseJson(daemonOut.ToString().Trim().Split('\n')[0]);
        check(startedEvent.GetProperty("event").GetString() == "daemon_started" && startedEvent.GetProperty("http_bound_port").GetInt32() > 0,
            "daemon emits daemon_started with bound loopback port");
        check(pushTransport.Calls.Count >= 2, "daemon pushed edge status on each reconcile pass");
        foreach (var stateDir in fleet.StateDirs.Values)
            check(!MultiGroupCoordinator.IsLockHeld(stateDir), "daemon released manager.lock on shutdown for " + Path.GetFileName(stateDir));

        // Regression: PayloadSanitizer.ProjectJournal retains the newest rows when older rows exceed 8192 chars.
        var fleetRoot = Path.GetDirectoryName(fleet.MainConfig)!;
        var bigJournalDir = Path.Combine(fleetRoot, "big-journal-state");
        Directory.CreateDirectory(ManagerFiles.Dir(bigJournalDir));
        var bigLines = new List<string>();
        for (var i = 1; i <= 25; i++) {
            var detail = $"row-{i:00}-" + new string('x', 500);
            bigLines.Add(System.Text.Json.JsonSerializer.Serialize(new { t = "2026-12-29T00:00:00Z", ev = "tick", detail }));
        }
        File.WriteAllLines(ManagerFiles.Journal(bigJournalDir), bigLines);
        var projected = PayloadSanitizer.ProjectJournal("earth", bigJournalDir, 20, out _);
        check(projected.Status == Civ13.ServerManagement.LogViewStatus.Available && projected.Lines.Count > 0,
            "ProjectJournal available on large journal rows");
        check(projected.Lines[^1].Contains("row-25-", StringComparison.Ordinal) && projected.HasEarlier,
            "ProjectJournal preserves newest journal row under character budget and marks HasEarlier");

        // Regression: GroupDiscovery derives remote transfer-agent endpoints from multi-host topology.
        var hybridCfgPath = Path.Combine(fleetRoot, "hybrid-earth.json");
        File.WriteAllText(hybridCfgPath, $$"""
        {
          "group": "earth",
          "root": {{System.Text.Json.JsonSerializer.Serialize(Path.Combine(fleetRoot, "hybrid-root"))}},
          "hosts": {
            "oci-arm-primary": { "primary": true, "doorman_port": 1713 },
            "oci-x86-micro-1": { "doorman_port": 1813 }
          },
          "regions": [
            { "id": "gaia", "host": "oci-arm-primary", "port": 1716, "transfer_port": 1726 },
            { "id": "tutorial", "host": "oci-x86-micro-1", "port": 1723, "transfer_port": 1733 }
          ]
        }
        """);
        var hybridTarget = GroupDiscovery.LoadGroup(hybridCfgPath, isMain: true);
        var transferArgv = hybridTarget.Paths.Argv(Scripts.Transfer, "gaia", ["abort-stale", "--transfer", "tx-1", "--peer", "tutorial"]);
        check(transferArgv != null && transferArgv.Contains("--peer-url") && transferArgv.Contains("http://127.0.0.1:1733"),
            "GroupDiscovery derives --peer-url http://127.0.0.1:1733 for remote topology regions");
    }

    private sealed class CallbackClock(DateTimeOffset now, Action onDelay) : IClock {
        public DateTimeOffset Now { get; set; } = now;
        public Task Delay(TimeSpan span, CancellationToken ct) {
            Now += span;
            onDelay();
            ct.ThrowIfCancellationRequested();
            return Task.CompletedTask;
        }
    }

    private sealed class TestClock(DateTimeOffset now) : IClock {
        public DateTimeOffset Now { get; set; } = now;
        public Task Delay(TimeSpan span, CancellationToken ct) {
            ct.ThrowIfCancellationRequested();
            Now += span;
            return Task.CompletedTask;
        }
    }

    private sealed class TestRunner : IHostRunner {
        public List<(string Script, string[] Args, TimeSpan Limit)> Calls { get; } = [];
        public Func<string, string[], HostReply> On { get; set; } = (_, _) => new HostReply(0, null, "", false);
        public Task<HostReply> Run(string script, IReadOnlyList<string> args, TimeSpan limit, CancellationToken ct) {
            var copy = args.ToArray();
            lock (Calls) Calls.Add((script, copy, limit));
            return Task.FromResult(On(script, copy));
        }
    }

    private sealed class TestPushTransport : IStatusPushTransport {
        public List<(HttpMethod Method, Uri Endpoint, string Token, byte[] Payload)> Calls { get; } = [];
        public Task<StatusPushResult> SendAsync(HttpMethod method, Uri endpoint, string statusToken, byte[] utf8Payload, CancellationToken ct) {
            Calls.Add((method, endpoint, statusToken, utf8Payload));
            return Task.FromResult(new StatusPushResult(true, 200, null, DateTimeOffset.UtcNow));
        }
    }
}
