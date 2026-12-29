using System.Text.Json;
using System.Text.Json.Nodes;

namespace Civ13.ServerManagement.Manager.Cli;

public sealed record GroupTickSummary(
    string GroupId,
    string GameSlug,
    string DisplayName,
    bool IsMain,
    bool Managed,
    bool LockConflict,
    long Tick,
    bool Paused,
    bool Busy,
    int FindingsCount,
    int EscalationsCount,
    IReadOnlyList<StateFinding> Findings,
    IReadOnlyList<StateEscalation> Escalations);

public sealed record MultiGroupTickReport(
    DateTimeOffset Timestamp,
    bool AnyBusy,
    bool AllPaused,
    IReadOnlyList<GroupTickSummary> Groups,
    IReadOnlyList<string> Warnings);

public sealed class GroupManagedSession(GroupTarget target, ManagerLock heldLock, ReconcileLoop loop) : IDisposable {
    public GroupTarget Target { get; set; } = target;
    public ManagerLock HeldLock { get; } = heldLock;
    public ReconcileLoop Loop { get; } = loop;
    public void Dispose() => HeldLock.Dispose();
}

// Drives BSM's self-healing ReconcileLoop across the main group and all enabled also_serve companion games.
public sealed class MultiGroupCoordinator : IDisposable {
    private readonly string mainConfigPath;
    private readonly IHostRunner runner;
    private readonly IClock clock;
    private readonly bool alsoCompanions;
    private GroupManagedSession mainSession;
    private readonly Dictionary<string, GroupManagedSession> companionSessions;
    private readonly Dictionary<string, ReconcileLoop> preservedCompanionLoops;
    private readonly SemaphoreSlim tickGate = new(1, 1);
    private readonly SemaphoreSlim commandGate = new(1, 1);
    private DateTimeOffset? lastTickAt;
    private MultiGroupTickReport? lastReport;
    private bool disposed;

    private MultiGroupCoordinator(
            string mainConfigPath,
            IHostRunner runner,
            IClock clock,
            bool alsoCompanions,
            GroupManagedSession mainSession) {
        this.mainConfigPath = mainConfigPath;
        this.runner = runner;
        this.clock = clock;
        this.alsoCompanions = alsoCompanions;
        this.mainSession = mainSession;
        var pathComparer = OperatingSystem.IsWindows() ? StringComparer.OrdinalIgnoreCase : StringComparer.Ordinal;
        companionSessions = new Dictionary<string, GroupManagedSession>(pathComparer);
        preservedCompanionLoops = new Dictionary<string, ReconcileLoop>(pathComparer);
    }

    public DateTimeOffset StartedAt { get; private init; }
    public bool AlsoCompanions => alsoCompanions;
    public DateTimeOffset? LastTickAt => lastTickAt;
    public MultiGroupTickReport? LastReport => Volatile.Read(ref lastReport);
    public string MainStateDir => mainSession.Target.StateDir;

    // Acquires the main group's manager.lock; returns null if another manager holds it.
    public static MultiGroupCoordinator? TryOpen(string mainConfigPath, IHostRunner runner, IClock clock, bool alsoCompanions) {
        var mainTarget = GroupDiscovery.LoadGroup(mainConfigPath, isMain: true);
        var held = ManagerLock.TryAcquire(mainTarget.StateDir);
        if (held == null) return null;
        var loop = new ReconcileLoop(runner, clock, mainTarget.StateDir, mainTarget.Paths);
        var session = new GroupManagedSession(mainTarget, held, loop);
        return new MultiGroupCoordinator(mainTarget.ConfigPath, runner, clock, alsoCompanions, session) {
            StartedAt = clock.Now,
        };
    }

    public int ActiveGroupCount {
        get {
            var report = LastReport;
            return report != null ? report.Groups.Count(g => g.Managed) : 1 + companionSessions.Count;
        }
    }

    public bool AnyBusy => LastReport?.AnyBusy ?? mainSession.Loop.Busy;
    public bool AllPaused => LastReport?.AllPaused ?? mainSession.Loop.Paused;

    public async Task<MultiGroupTickReport> TickAsync(CancellationToken ct) {
        await tickGate.WaitAsync(ct);
        try {
            ObjectDisposedException.ThrowIf(disposed, this);
            var (mainTarget, companions, discoveredWarnings) = GroupDiscovery.DiscoverAll(mainConfigPath, alsoCompanions);
            var warnings = new List<string>(discoveredWarnings);
            var pathComp = companionSessions.Comparer;

            var mainManaged = true;
            var mainLockConflict = false;
            if (!pathComp.Equals(mainSession.Target.StateDir, mainTarget.StateDir)) {
                var newMainLock = ManagerLock.TryAcquire(mainTarget.StateDir);
                if (newMainLock == null) {
                    warnings.Add($"main group state_dir moved to a locked directory; retaining previous lock until available");
                    mainManaged = false;
                    mainLockConflict = true;
                } else {
                    var oldMain = mainSession;
                    mainSession = new GroupManagedSession(
                        mainTarget,
                        newMainLock,
                        new ReconcileLoop(runner, clock, mainTarget.StateDir, mainTarget.Paths));
                    oldMain.Dispose();
                }
            } else if (!HostPathsEquivalent(mainSession.Target.Paths, mainTarget.Paths)) {
                mainSession = new GroupManagedSession(
                    mainTarget,
                    mainSession.HeldLock,
                    new ReconcileLoop(runner, clock, mainTarget.StateDir, mainTarget.Paths));
            } else {
                mainSession.Target = mainTarget;
            }

            var summaries = new List<GroupTickSummary>();
            if (mainManaged) {
                try {
                    await mainSession.Loop.Tick(ct);
                } catch (Exception ex) when (ex is not OperationCanceledException || !ct.IsCancellationRequested) {
                    warnings.Add($"main group '{mainSession.Target.GroupId}' tick failed: {ex.Message}");
                }
                summaries.Add(BuildSummary(mainSession.Target, mainSession.Loop, managed: true, lockConflict: false));
            } else {
                summaries.Add(BuildUnmanagedSummary(mainTarget, lockConflict: mainLockConflict));
            }

            if (alsoCompanions) {
                var activeStateDirs = companions
                    .Where(c => c.Enabled && !c.Dormant)
                    .Select(c => c.StateDir)
                    .ToHashSet(companionSessions.Comparer);

                // Release locks for companions that were switched off (dormant) or removed from also_serve,
                // while retaining their ReconcileLoop history, timeout holds, and 24-hour action caps.
                foreach (var key in companionSessions.Keys.Where(k => !activeStateDirs.Contains(k)).ToList()) {
                    var oldSession = companionSessions[key];
                    preservedCompanionLoops[key] = oldSession.Loop;
                    oldSession.Dispose();
                    companionSessions.Remove(key);
                }

                foreach (var companion in companions) {
                    if (!companion.Enabled || companion.Dormant) {
                        summaries.Add(BuildUnmanagedSummary(companion, lockConflict: false));
                        continue;
                    }
                    if (!companionSessions.TryGetValue(companion.StateDir, out var compSession)) {
                        var compLock = ManagerLock.TryAcquire(companion.StateDir);
                        if (compLock == null) {
                            summaries.Add(BuildUnmanagedSummary(companion, lockConflict: true));
                            continue;
                        }
                        if (!preservedCompanionLoops.Remove(companion.StateDir, out var compLoop)) {
                            compLoop = new ReconcileLoop(runner, clock, companion.StateDir, companion.Paths);
                        }
                        compSession = new GroupManagedSession(companion, compLock, compLoop);
                        companionSessions[companion.StateDir] = compSession;
                    } else if (!HostPathsEquivalent(compSession.Target.Paths, companion.Paths)) {
                        compSession = new GroupManagedSession(
                            companion,
                            compSession.HeldLock,
                            new ReconcileLoop(runner, clock, companion.StateDir, companion.Paths));
                        companionSessions[companion.StateDir] = compSession;
                    } else {
                        compSession.Target = companion;
                    }

                    try {
                        await compSession.Loop.Tick(ct);
                    } catch (Exception ex) when (ex is not OperationCanceledException || !ct.IsCancellationRequested) {
                        warnings.Add($"companion '{compSession.Target.GameSlug}' tick failed: {ex.Message}");
                    }
                    summaries.Add(BuildSummary(compSession.Target, compSession.Loop, managed: true, lockConflict: false));
                }
            }

            var now = clock.Now;
            lastTickAt = now;
            var managedGroups = summaries.Where(s => s.Managed).ToList();
            var report = new MultiGroupTickReport(
                now,
                AnyBusy: managedGroups.Any(s => s.Busy),
                AllPaused: managedGroups.Count > 0 && managedGroups.All(s => s.Paused),
                Groups: summaries,
                Warnings: warnings.Select(w => PayloadSanitizer.RedactText(w, 200)).ToList());
            Volatile.Write(ref lastReport, report);
            return report;
        } finally {
            tickGate.Release();
        }
    }

    private static GroupTickSummary BuildSummary(GroupTarget target, ReconcileLoop loop, bool managed, bool lockConflict) {
        var state = StateFile.Read(target.StateDir);
        var findings = state?.Regions.SelectMany(r => r.Value.Findings).ToList() ?? [];
        var escalations = state?.Escalations ?? [];
        return new GroupTickSummary(
            target.GroupId,
            target.GameSlug,
            target.DisplayName,
            target.IsMain,
            managed,
            lockConflict,
            state?.Tick ?? 0,
            loop.Paused,
            loop.Busy,
            findings.Count,
            escalations.Count,
            findings,
            escalations);
    }

    private static GroupTickSummary BuildUnmanagedSummary(GroupTarget target, bool lockConflict) {
        var state = StateFile.Read(target.StateDir);
        var findings = state?.Regions.SelectMany(r => r.Value.Findings).ToList() ?? [];
        var escalations = state?.Escalations ?? [];
        return new GroupTickSummary(
            target.GroupId,
            target.GameSlug,
            target.DisplayName,
            target.IsMain,
            Managed: false,
            LockConflict: lockConflict,
            Tick: state?.Tick ?? 0,
            Paused: state?.Paused ?? false,
            Busy: false,
            FindingsCount: findings.Count,
            EscalationsCount: escalations.Count,
            Findings: findings,
            Escalations: escalations);
    }

    public static JsonObject SerializeTickReport(MultiGroupTickReport report) {
        var groupsArr = new JsonArray();
        var totalEscalations = 0;
        foreach (var g in report.Groups) {
            totalEscalations += g.EscalationsCount;
            var escalationsArr = new JsonArray();
            foreach (var e in g.Escalations) {
                escalationsArr.Add(new JsonObject {
                    ["region"] = e.Region,
                    ["id"] = e.Id,
                    ["step"] = PayloadSanitizer.RedactText(e.Step, 300),
                    ["since"] = e.Since.ToString("o"),
                });
            }
            groupsArr.Add(new JsonObject {
                ["group"] = g.GroupId,
                ["game"] = g.GameSlug,
                ["name"] = g.DisplayName,
                ["is_main"] = g.IsMain,
                ["managed"] = g.Managed,
                ["lock_conflict"] = g.LockConflict,
                ["tick"] = g.Tick,
                ["paused"] = g.Paused,
                ["busy"] = g.Busy,
                ["findings_count"] = g.FindingsCount,
                ["escalations_count"] = g.EscalationsCount,
                ["escalations"] = escalationsArr,
            });
        }
        var warningsArr = new JsonArray();
        foreach (var w in report.Warnings) warningsArr.Add(w);
        return new JsonObject {
            ["schema"] = 1,
            ["ok"] = true,
            ["timestamp"] = report.Timestamp.ToString("o"),
            ["any_busy"] = report.AnyBusy,
            ["paused"] = report.AllPaused,
            ["escalations_total"] = totalEscalations,
            ["groups"] = groupsArr,
            ["warnings"] = warningsArr,
        };
    }

    // Builds sanitized operator status for CLI `status` or `GET /api/status` (zero filesystem paths or secrets).
    public static async Task<JsonObject> BuildStatusAsync(
            string mainConfigPath,
            IHostRunner? runner,
            IClock clock,
            bool includeCompanions,
            bool inProcessCoordinator = false,
            MultiGroupCoordinator? activeCoordinator = null,
            CancellationToken ct = default) {
        var (main, companions, _) = GroupDiscovery.DiscoverAll(mainConfigPath, includeAlsoServe: true);

        JsonElement? mainHostStatus = null;
        JsonElement? gamesReport = null;
        if (runner != null) {
            var statusReply = await runner.Run(Scripts.Group, ["--config", main.ConfigPath, "status"], Limits.Status, ct);
            if (!statusReply.TimedOut && statusReply.Json is { ValueKind: JsonValueKind.Object } sObj)
                mainHostStatus = sObj;

            if (includeCompanions) {
                var gamesReply = await runner.Run(Scripts.Group, ["--config", main.ConfigPath, "games"], Limits.Status, ct);
                if (!gamesReply.TimedOut && gamesReply.Json is { ValueKind: JsonValueKind.Object } gObj)
                    gamesReport = gObj;
            }
        }

        var mainState = StateFile.Read(main.StateDir);
        var mainLockHeld = inProcessCoordinator || IsLockHeld(main.StateDir);
        var totalEscalations = mainState?.Escalations.Count ?? 0;

        var mainNode = BuildGroupStatusNode(main, mainState, mainLockHeld, mainHostStatus);

        var companionsArr = new JsonArray();
        if (includeCompanions) {
            var bySlug = companions.ToDictionary(c => c.GameSlug, StringComparer.Ordinal);
            var hostGamesBySlug = new Dictionary<string, JsonElement>(StringComparer.Ordinal);
            if (gamesReport is { } gr && gr.TryGetProperty("games", out var gamesEl) && gamesEl.ValueKind == JsonValueKind.Array) {
                foreach (var entry in gamesEl.EnumerateArray()) {
                    if (entry.ValueKind == JsonValueKind.Object &&
                        entry.TryGetProperty("id", out var idEl) &&
                        idEl.ValueKind == JsonValueKind.String &&
                        idEl.GetString() is { } slug) {
                        hostGamesBySlug[slug] = entry;
                    }
                }
            }

            foreach (var slug in GroupDiscovery.CompanionGameOrder) {
                bySlug.TryGetValue(slug, out var target);
                // Also inspect sibling <slug>.json if set up on disk but not currently in also_serve.
                if (target == null) {
                    var sibling = Path.Combine(Path.GetDirectoryName(main.ConfigPath)!, slug + ".json");
                    if (File.Exists(sibling)) {
                        try { target = GroupDiscovery.LoadGroup(sibling, isMain: false); }
                        catch (Exception e) when (e is IOException or JsonException or InvalidDataException) { }
                    }
                }

                var compState = target != null ? StateFile.Read(target.StateDir) : null;
                var compManaged = target != null && (
                    (activeCoordinator != null && activeCoordinator.companionSessions.ContainsKey(target.StateDir))
                    || (!inProcessCoordinator && IsLockHeld(target.StateDir)));
                if (compState != null) totalEscalations += compState.Escalations.Count;

                hostGamesBySlug.TryGetValue(slug, out var hostGameEntry);
                var hasHostEntry = hostGamesBySlug.ContainsKey(slug);
                companionsArr.Add(BuildCompanionStatusNode(slug, target, compState, compManaged, hasHostEntry ? hostGameEntry : null));
            }
        }

        return new JsonObject {
            ["schema"] = 1,
            ["ok"] = true,
            ["generated_at"] = clock.Now.ToString("o"),
            ["main_group"] = mainNode,
            ["companions"] = companionsArr,
            ["escalations_total"] = totalEscalations,
        };
    }

    // Builds sanitized <= 64 KiB public discovery payload for Cloudflare Worker /status.json.
    public async Task<JsonObject> BuildPublicEdgeStatusAsync(CancellationToken ct) {
        var operatorStatus = await BuildStatusAsync(mainConfigPath, runner, clock, includeCompanions: true, inProcessCoordinator: true, activeCoordinator: this, ct);
        var gamesArr = new JsonArray();
        var gamesEnabled = 0;
        var gamesRunning = 0;
        var gamesAsleep = 0;
        var totalPlayers = 0;
        var allHealthy = true;

        if (operatorStatus["main_group"] is JsonObject mainObj) {
            var mainPublic = BuildPublicMainGameEntry(mainObj);
            gamesArr.Add(mainPublic);
            gamesEnabled++;
            var st = mainPublic["state"]?.GetValue<string>() ?? "unknown";
            if (st == "running") gamesRunning++;
            else if (st == "asleep") gamesAsleep++;
            if (mainPublic["players"] is JsonValue pv && pv.TryGetValue<int>(out var p) && p > 0) totalPlayers += p;
            if (mainPublic["healthy"] is JsonValue hv && hv.TryGetValue<bool>(out var h) && !h) allHealthy = false;
        }

        if (operatorStatus["companions"] is JsonArray comps) {
            foreach (var item in comps) {
                if (item is not JsonObject cObj) continue;
                var enabled = cObj["enabled"] is JsonValue ev && ev.TryGetValue<bool>(out var eb) && eb;
                var setUp = cObj["set_up"] is JsonValue sv && sv.TryGetValue<bool>(out var sb) && sb;
                if (!enabled && !setUp) continue;

                var state = cObj["state"]?.GetValue<string>() ?? "unknown";
                var healthy = (cObj["escalations"] as JsonArray)?.Count is null or 0;
                if (enabled) {
                    gamesEnabled++;
                    if (!healthy) allHealthy = false;
                }
                if (state == "running") gamesRunning++;
                else if (state == "asleep") gamesAsleep++;

                int? players = cObj["players"] is JsonValue cpv && cpv.TryGetValue<int>(out var cp) ? cp : null;
                if (players is > 0) totalPlayers += players.Value;

                var worldsPublic = new JsonArray();
                if (cObj["worlds"] is JsonArray worldsArr) {
                    foreach (var w in worldsArr) {
                        if (w is not JsonObject wObj) continue;
                        worldsPublic.Add(new JsonObject {
                            ["id"] = wObj["id"]?.DeepClone(),
                            ["name"] = wObj["name"]?.DeepClone(),
                            ["state"] = wObj["state"]?.DeepClone(),
                            ["port"] = wObj["port"]?.DeepClone(),
                            ["players"] = wObj["players"]?.DeepClone(),
                            ["front"] = wObj["front"]?.DeepClone(),
                        });
                    }
                }

                gamesArr.Add(new JsonObject {
                    ["id"] = cObj["game"]?.DeepClone(),
                    ["name"] = cObj["name"]?.DeepClone(),
                    ["enabled"] = enabled,
                    ["state"] = state,
                    ["port"] = cObj["port"]?.DeepClone(),
                    ["players"] = players.HasValue ? JsonValue.Create(players.Value) : null,
                    ["healthy"] = healthy,
                    ["worlds"] = worldsPublic,
                });
            }
        }

        return new JsonObject {
            ["schema"] = 1,
            ["ok"] = true,
            ["updated_at"] = clock.Now.ToString("o"),
            ["games"] = gamesArr,
            ["summary"] = new JsonObject {
                ["games_total"] = gamesArr.Count,
                ["games_enabled"] = gamesEnabled,
                ["games_running"] = gamesRunning,
                ["games_asleep"] = gamesAsleep,
                ["players_online"] = totalPlayers,
                ["healthy"] = allHealthy,
            },
        };
    }

    private static bool HostPathsEquivalent(HostPaths a, HostPaths b) {
        if (!string.Equals(a.GroupConfig, b.GroupConfig, StringComparison.Ordinal) ||
            !string.Equals(a.GaiaConfig, b.GaiaConfig, StringComparison.Ordinal))
            return false;
        var storesA = a.TransferStores;
        var storesB = b.TransferStores;
        if ((storesA?.Count ?? 0) != (storesB?.Count ?? 0)) return false;
        if (storesA != null && storesB != null) {
            foreach (var (k, v) in storesA) {
                if (!storesB.TryGetValue(k, out var vb) || !string.Equals(v, vb, StringComparison.Ordinal))
                    return false;
            }
        }
        var agentsA = a.TransferAgents;
        var agentsB = b.TransferAgents;
        if ((agentsA?.Count ?? 0) != (agentsB?.Count ?? 0)) return false;
        if (agentsA != null && agentsB != null) {
            foreach (var (k, v) in agentsA) {
                if (!agentsB.TryGetValue(k, out var vb) || v != vb)
                    return false;
            }
        }
        return true;
    }

    private static JsonObject BuildPublicMainGameEntry(JsonObject mainObj) {
        var worldsArr = new JsonArray();
        var anyRunning = false;
        var allAsleep = true;
        var anyUnknown = false;
        var hasRegions = false;
        var playersSum = 0;
        var allRunningPlayersKnown = true;

        if (mainObj["regions"] is JsonArray regs) {
            foreach (var r in regs) {
                if (r is not JsonObject rObj) continue;
                hasRegions = true;
                var state = rObj["state"]?.GetValue<string>() ?? "unknown";
                int? rPlayers = rObj["players"] is JsonValue rpv && rpv.TryGetValue<int>(out var rp) ? rp : null;
                if (state == "awake" || state == "running") {
                    anyRunning = true;
                    allAsleep = false;
                    if (rPlayers.HasValue) playersSum += Math.Max(0, rPlayers.Value);
                    else allRunningPlayersKnown = false;
                } else {
                    if (state != "asleep") allAsleep = false;
                    if (state == "unknown") anyUnknown = true;
                    if (rPlayers.HasValue) playersSum += Math.Max(0, rPlayers.Value);
                }

                worldsArr.Add(new JsonObject {
                    ["id"] = rObj["id"]?.DeepClone(),
                    ["name"] = rObj["name"]?.DeepClone(),
                    ["state"] = state,
                    ["port"] = rObj["port"]?.DeepClone(),
                    ["players"] = rPlayers.HasValue ? JsonValue.Create(rPlayers.Value) : null,
                    ["front"] = true,
                });
            }
        }

        var overallState = !hasRegions ? "unknown"
            : anyRunning ? "running"
            : allAsleep ? "asleep"
            : anyUnknown ? "unknown"
            : "stopped";
        var publishPlayers = hasRegions && (anyRunning ? allRunningPlayersKnown : !anyUnknown);
        var healthy = (mainObj["escalations"] as JsonArray)?.Count is null or 0;
        return new JsonObject {
            ["id"] = mainObj["game"]?.DeepClone() ?? JsonValue.Create(GroupDiscovery.MainGameSlug),
            ["name"] = mainObj["name"]?.DeepClone() ?? JsonValue.Create("Main world"),
            ["enabled"] = true,
            ["state"] = overallState,
            ["port"] = mainObj["port"]?.DeepClone(),
            ["players"] = publishPlayers ? JsonValue.Create(playersSum) : null,
            ["healthy"] = healthy,
            ["worlds"] = worldsArr,
        };
    }

    private static JsonObject BuildGroupStatusNode(GroupTarget target, ManagerState? state, bool managed, JsonElement? hostStatus) {
        var regionsArr = new JsonArray();
        JsonObject? hostRegionsObj = null;
        if (hostStatus is { } hs && hs.TryGetProperty("regions", out var hr) && hr.ValueKind == JsonValueKind.Object)
            hostRegionsObj = PayloadSanitizer.SanitizeJsonElement(hr) as JsonObject;

        foreach (var reg in target.Regions) {
            var regState = "unknown";
            int? players = null;
            var busy = false;
            if (hostRegionsObj != null && hostRegionsObj[reg.Id] is JsonObject liveReg) {
                regState = liveReg["state"]?.GetValue<string>() ?? "unknown";
                busy = liveReg["busy"] is JsonValue bv && bv.TryGetValue<bool>(out var b) && b;
                if (liveReg["region_view"] is JsonObject rv && TryGetInt(rv["players"], out var p) && p >= 0)
                    players = p;
            }
            regionsArr.Add(new JsonObject {
                ["id"] = reg.Id,
                ["name"] = reg.Name,
                ["kind"] = reg.Kind,
                ["port"] = reg.Port,
                ["keep_down"] = reg.KeepDown,
                ["state"] = regState,
                ["busy"] = busy,
                ["players"] = players.HasValue ? JsonValue.Create(players.Value) : null,
            });
        }

        return new JsonObject {
            ["group"] = target.GroupId,
            ["game"] = target.GameSlug,
            ["name"] = target.DisplayName,
            ["port"] = target.Port,
            ["managed"] = managed,
            ["paused"] = state?.Paused ?? false,
            ["tick"] = state?.Tick ?? 0,
            ["regions"] = regionsArr,
            ["findings"] = SerializeFindings(state),
            ["escalations"] = SerializeEscalations(state),
        };
    }

    private static JsonObject BuildCompanionStatusNode(
            string slug,
            GroupTarget? target,
            ManagerState? state,
            bool managed,
            JsonElement? hostGameEntry) {
        var name = GroupDiscovery.CompanionGameNames.GetValueOrDefault(slug, slug);
        var setUp = target != null;
        var dormant = target?.Dormant ?? false;
        var enabled = target is { Enabled: true, Dormant: false };
        var gameState = setUp ? (dormant ? "off" : "unknown") : "not_set_up";
        int? port = target?.Port;
        int? players = null;
        string? problem = null;
        var worldsArr = new JsonArray();

        if (hostGameEntry is { ValueKind: JsonValueKind.Object } hge) {
            if (hge.TryGetProperty("set_up", out var su) && su.ValueKind is JsonValueKind.True or JsonValueKind.False)
                setUp = su.GetBoolean();
            if (hge.TryGetProperty("enabled", out var en) && en.ValueKind is JsonValueKind.True or JsonValueKind.False)
                enabled = en.GetBoolean();
            if (hge.TryGetProperty("state", out var st) && st.ValueKind == JsonValueKind.String)
                gameState = st.GetString() ?? gameState;
            if (hge.TryGetProperty("port", out var pt) && pt.ValueKind == JsonValueKind.Number && pt.TryGetInt32(out var ptn))
                port = ptn;
            if (hge.TryGetProperty("players", out var pl) && pl.ValueKind == JsonValueKind.Number && pl.TryGetInt32(out var pln))
                players = pln;
            if (hge.TryGetProperty("problem", out var pr) && pr.ValueKind == JsonValueKind.String && pr.GetString() is { Length: > 0 } prText)
                problem = PayloadSanitizer.RedactText(prText, 300);
            if (hge.TryGetProperty("worlds", out var wl) && wl.ValueKind == JsonValueKind.Array &&
                PayloadSanitizer.SanitizeJsonElement(wl) is JsonArray cleanWorlds) {
                worldsArr = cleanWorlds;
            }
        } else if (target != null) {
            foreach (var r in target.Regions) {
                worldsArr.Add(new JsonObject {
                    ["id"] = r.Id,
                    ["name"] = r.Name,
                    ["port"] = r.Port,
                    ["front"] = true,
                    ["state"] = r.KeepDown ? "off" : "unknown",
                    ["players"] = null,
                });
            }
        }

        return new JsonObject {
            ["game"] = slug,
            ["group"] = target?.GroupId,
            ["name"] = name,
            ["set_up"] = setUp,
            ["enabled"] = enabled,
            ["dormant"] = dormant,
            ["managed"] = managed,
            ["state"] = gameState,
            ["port"] = port,
            ["players"] = players.HasValue ? JsonValue.Create(players.Value) : null,
            ["paused"] = state?.Paused ?? false,
            ["tick"] = state?.Tick ?? 0,
            ["problem"] = problem,
            ["worlds"] = worldsArr,
            ["findings"] = SerializeFindings(state),
            ["escalations"] = SerializeEscalations(state),
        };
    }

    private static JsonArray SerializeFindings(ManagerState? state) {
        var arr = new JsonArray();
        if (state == null) return arr;
        foreach (var (region, sr) in state.Regions) {
            foreach (var f in sr.Findings) {
                arr.Add(new JsonObject {
                    ["region"] = region,
                    ["id"] = f.Id,
                    ["class"] = f.Class,
                    ["decision"] = f.Decision,
                    ["attempts"] = f.Attempts,
                    ["first_seen"] = f.FirstSeen.ToString("o"),
                    ["next_at"] = f.NextAt?.ToString("o"),
                    ["step"] = f.Step != null ? PayloadSanitizer.RedactText(f.Step, 300) : null,
                });
            }
        }
        return arr;
    }

    private static JsonArray SerializeEscalations(ManagerState? state) {
        var arr = new JsonArray();
        if (state == null) return arr;
        foreach (var e in state.Escalations) {
            arr.Add(new JsonObject {
                ["region"] = e.Region,
                ["id"] = e.Id,
                ["step"] = PayloadSanitizer.RedactText(e.Step, 300),
                ["since"] = e.Since.ToString("o"),
            });
        }
        return arr;
    }

    public static bool IsLockHeld(string stateDir) {
        var lockPath = ManagerFiles.Lock(stateDir);
        if (!File.Exists(lockPath)) return false;
        try {
            using var probe = new FileStream(lockPath, FileMode.Open, FileAccess.ReadWrite, FileShare.None);
            return false;
        } catch (IOException) {
            return true;
        } catch (UnauthorizedAccessException) {
            return true;
        }
    }

    public static GroupTarget ResolveTargetGroup(string mainConfigPath, string? gameSlug) {
        var (main, companions, _) = GroupDiscovery.DiscoverAll(mainConfigPath, includeAlsoServe: true);
        if (string.IsNullOrWhiteSpace(gameSlug) ||
            string.Equals(gameSlug, GroupDiscovery.MainGameSlug, StringComparison.Ordinal) ||
            string.Equals(gameSlug, main.GameSlug, StringComparison.Ordinal) ||
            string.Equals(gameSlug, main.GroupId, StringComparison.Ordinal)) {
            return main;
        }
        if (!GroupDiscovery.GameSlugPattern.IsMatch(gameSlug))
            throw new ArgumentException("Invalid game slug.");
        var match = companions.FirstOrDefault(c =>
            string.Equals(c.GameSlug, gameSlug, StringComparison.Ordinal) ||
            string.Equals(c.GroupId, gameSlug, StringComparison.Ordinal));
        if (match != null) return match;

        var sibling = Path.Combine(Path.GetDirectoryName(main.ConfigPath)!, gameSlug + ".json");
        if (GroupDiscovery.IsValidCompanionGame(gameSlug) && File.Exists(sibling))
            return GroupDiscovery.LoadGroup(sibling, isMain: false);

        throw new ArgumentException($"Unknown or unconfigured game '{gameSlug}'.");
    }

    public static (GroupTarget Target, string Region) QueueAckCommand(
            string mainConfigPath,
            string? gameSlug,
            string? region,
            string finding,
            DateTimeOffset since) {
        if (!GroupDiscovery.FindingIdPattern.IsMatch(finding))
            throw new ArgumentException("Invalid finding id (expected e.g. L1, T1, P17).");
        var target = ResolveTargetGroup(mainConfigPath, gameSlug);

        string resolvedRegion;
        if (!string.IsNullOrWhiteSpace(region)) {
            if (!GroupDiscovery.RegionIdPattern.IsMatch(region))
                throw new ArgumentException("Invalid region id.");
            resolvedRegion = region;
        } else {
            var state = StateFile.Read(target.StateDir);
            var matches = state?.Escalations
                .Where(e => e.Id == finding && e.Since.ToUnixTimeMilliseconds() == since.ToUnixTimeMilliseconds())
                .Select(e => e.Region)
                .Distinct(StringComparer.Ordinal)
                .ToList() ?? [];
            if (matches.Count == 1) {
                resolvedRegion = matches[0];
            } else if (matches.Count > 1) {
                throw new ArgumentException("Multiple regions match that finding and timestamp; specify --region explicitly.");
            } else if (finding == "P17") {
                resolvedRegion = "group";
            } else if (target.Regions.Count == 1) {
                resolvedRegion = target.Regions[0].Id;
            } else {
                throw new ArgumentException("No matching escalation found to infer region; specify --region explicitly.");
            }
        }

        Commands.Send(target.StateDir, new ManagerCommand(1, "ack", resolvedRegion, finding, null, since));
        return (target, resolvedRegion);
    }

    public static IReadOnlyList<GroupTarget> QueuePauseOrResumeCommand(
            string mainConfigPath,
            string cmd,
            bool alsoCompanions,
            string? gameSlug) {
        if (cmd is not ("pause" or "resume"))
            throw new ArgumentException("Command must be pause or resume.");
        var targets = new List<GroupTarget>();
        if (!string.IsNullOrWhiteSpace(gameSlug)) {
            targets.Add(ResolveTargetGroup(mainConfigPath, gameSlug));
        } else {
            var (main, companions, _) = GroupDiscovery.DiscoverAll(mainConfigPath, alsoCompanions);
            targets.Add(main);
            if (alsoCompanions)
                targets.AddRange(companions.Where(c => c.Enabled && !c.Dormant));
        }
        foreach (var target in targets)
            Commands.Send(target.StateDir, new ManagerCommand(1, cmd, null, null, null));
        return targets;
    }

    public static JsonObject ReadJournalJson(string mainConfigPath, string? gameSlug, int tailLines) {
        if (tailLines is < 1 or > LogRequest.LineLimit)
            throw new ArgumentException($"tail must be between 1 and {LogRequest.LineLimit}.");
        var target = ResolveTargetGroup(mainConfigPath, gameSlug);
        var view = PayloadSanitizer.ProjectJournal(target.GroupId, target.StateDir, tailLines, out var totalAvailable);
        var linesArr = new JsonArray();
        foreach (var line in view.Lines)
            linesArr.Add(line);
        return new JsonObject {
            ["schema"] = 1,
            ["ok"] = view.Status == LogViewStatus.Available,
            ["game"] = target.GameSlug,
            ["group"] = target.GroupId,
            ["status"] = view.Status.ToString().ToLowerInvariant(),
            ["truncated"] = view.Truncated || view.InputTruncated,
            ["has_earlier"] = view.HasEarlier,
            ["total_recent_lines"] = totalAvailable,
            ["lines"] = linesArr,
        };
    }

    public async Task<(int HttpStatus, JsonObject Body)> ExecuteHostCommandAsync(
            string cmd,
            string? gameSlug,
            string? region,
            int? port,
            bool apply,
            bool failIfBusy,
            CancellationToken ct) {
        if (failIfBusy) {
            if (!await commandGate.WaitAsync(0, ct))
                return (409, ErrorJson("command_busy", "Another host command is currently running."));
        } else {
            await commandGate.WaitAsync(ct);
        }

        try {
            List<string> argv;
            TimeSpan timeout;
            switch (cmd) {
                case "games":
                    argv = ["--config", mainConfigPath, "games"];
                    timeout = Limits.Status;
                    break;
                case "game-on":
                case "game-off":
                    if (!GroupDiscovery.IsValidCompanionGame(gameSlug))
                        return (400, ErrorJson("invalid_game", "Unknown companion game slug."));
                    if (cmd == "game-off" && port.HasValue)
                        return (400, ErrorJson("invalid_port", "game-off does not accept a port."));
                    if (port is < 1024 or > 65535)
                        return (400, ErrorJson("invalid_port", "Port must be between 1024 and 65535."));
                    argv = ["--config", mainConfigPath, cmd, "--game", gameSlug!];
                    if (port.HasValue) { argv.Add("--port"); argv.Add(port.Value.ToString()); }
                    if (apply) argv.Add("--apply");
                    timeout = apply ? Limits.Long : Limits.Status;
                    break;
                case "check-update": {
                    GroupTarget target;
                    try { target = ResolveTargetGroup(mainConfigPath, gameSlug); }
                    catch (ArgumentException e) { return (400, ErrorJson("invalid_game", e.Message)); }
                    argv = ["--config", target.ConfigPath, "check-update"];
                    if (!string.IsNullOrWhiteSpace(region)) {
                        if (!GroupDiscovery.RegionIdPattern.IsMatch(region))
                            return (400, ErrorJson("invalid_region", "Invalid region id."));
                        argv.Add("--region");
                        argv.Add(region);
                    }
                    timeout = Limits.Heal;
                    break;
                }
                default:
                    return (400, ErrorJson("invalid_command", "Unsupported host command."));
            }

            var reply = await runner.Run(Scripts.Group, argv, timeout, ct);
            if (reply.TimedOut)
                return (504, ErrorJson("timeout", $"{cmd} timed out."));

            var sanitizedResult = reply.Json.HasValue
                ? PayloadSanitizer.SanitizeJsonElement(reply.Json.Value)
                : null;
            var ok = reply.Exit == 0 && !(reply.Json is { ValueKind: JsonValueKind.Object } ro &&
                ro.TryGetProperty("ok", out var okProp) && okProp.ValueKind == JsonValueKind.False);
            var status = ok ? 200 : 409;
            var response = new JsonObject {
                ["schema"] = 1,
                ["ok"] = ok,
                ["cmd"] = cmd,
                ["exit"] = reply.Exit,
                ["result"] = sanitizedResult,
            };
            if (!ok && reply.Stderr.Length > 0)
                response["error"] = PayloadSanitizer.RedactText(reply.Stderr.Trim(), 300);
            return (status, response);
        } finally {
            commandGate.Release();
        }
    }

    private static bool TryGetInt(JsonNode? node, out int value) {
        if (node is JsonValue v) {
            if (v.TryGetValue<int>(out value)) return true;
            if (v.TryGetValue<long>(out var l) && l is >= int.MinValue and <= int.MaxValue) {
                value = (int)l;
                return true;
            }
        }
        value = 0;
        return false;
    }

    private static JsonObject ErrorJson(string code, string detail) => new() {
        ["schema"] = 1,
        ["ok"] = false,
        ["error"] = code,
        ["detail"] = PayloadSanitizer.RedactText(detail, 240),
    };

    public void Dispose() {
        if (disposed) return;
        disposed = true;
        // Wait for any in-flight tick or host command (whose child process exits on cancellation)
        // before releasing manager locks or disposing semaphores.
        var tickAcquired = false;
        var cmdAcquired = false;
        try { tickAcquired = tickGate.Wait(TimeSpan.FromSeconds(15)); } catch (Exception) { }
        try { cmdAcquired = commandGate.Wait(TimeSpan.FromSeconds(15)); } catch (Exception) { }
        try {
            foreach (var session in companionSessions.Values)
                session.Dispose();
            companionSessions.Clear();
            preservedCompanionLoops.Clear();
            mainSession.Dispose();
        } finally {
            if (cmdAcquired) { try { commandGate.Release(); } catch (Exception) { } }
            if (tickAcquired) { try { tickGate.Release(); } catch (Exception) { } }
            tickGate.Dispose();
            commandGate.Dispose();
        }
    }
}
