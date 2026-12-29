using System.Diagnostics;
using System.Text.Json;
using System.Text.RegularExpressions;

namespace Civ13.ServerManagement.Manager.Cli;

public sealed record GroupRegionSpec(string Id, string Name, string Kind, int? Port, bool KeepDown);

public sealed record GroupTarget(
    string GroupId,
    string GameSlug,
    string DisplayName,
    string ConfigPath,
    string StateDir,
    HostPaths Paths,
    bool IsMain,
    bool Enabled,
    bool Dormant,
    bool Public,
    int? Port,
    IReadOnlyList<GroupRegionSpec> Regions);

public sealed record HostScriptPaths(string Python, string GaiaHost, string ShardGroup, string TransferAgent) {
    public static readonly IReadOnlySet<string> TransferVerbs = new HashSet<string>(StringComparer.Ordinal) {
        "stuck", "abort-stale",
    };

    public static HostScriptPaths Resolve(string configPath, string? shardGroupOverride = null, string? pythonOverride = null) {
        if (string.IsNullOrWhiteSpace(configPath))
            throw new ArgumentException("A group config path is required.", nameof(configPath));
        var fullConfig = Path.GetFullPath(configPath);
        if (!File.Exists(fullConfig))
            throw new FileNotFoundException("Group config file was not found.", fullConfig);

        using var doc = JsonDocument.Parse(File.ReadAllText(fullConfig));
        if (doc.RootElement.ValueKind != JsonValueKind.Object)
            throw new InvalidDataException("The group config is not a JSON object.");
        var root = doc.RootElement;

        var python = !string.IsNullOrWhiteSpace(pythonOverride)
            ? pythonOverride.Trim()
            : TryGetString(root, "python") is { Length: > 0 } configuredPython
                ? configuredPython
                : OperatingSystem.IsWindows() ? "python" : "python3";

        string shardGroup;
        if (!string.IsNullOrWhiteSpace(shardGroupOverride)) {
            shardGroup = Path.GetFullPath(shardGroupOverride);
        } else {
            var repo = ResolveHostRepository(root);
            if (repo == null)
                throw new InvalidDataException("Could not resolve host repository from group config; pass --shard-group explicitly.");
            shardGroup = Path.Combine(repo, "scripts", "shard-group", "shard_group.py");
        }

        var shardDir = Path.GetDirectoryName(shardGroup)
            ?? throw new InvalidDataException("Invalid shard_group.py path.");
        var repoRoot = Path.GetFullPath(Path.Combine(shardDir, "..", ".."));
        var gaiaHost = Path.Combine(repoRoot, "scripts", "gaia-host", "gaia_host.py");
        var transferAgent = Path.Combine(repoRoot, "tools", "transfer_storage", "agent.py");
        return new HostScriptPaths(python, gaiaHost, shardGroup, transferAgent);
    }

    private static string? ResolveHostRepository(JsonElement groupJson) {
        if (TryGetString(groupJson, "repository") is { Length: > 0 } repo && Path.IsPathFullyQualified(repo)) {
            var fullRepo = Path.GetFullPath(repo);
            var candidate = Path.Combine(fullRepo, "scripts", "shard-group", "shard_group.py");
            if (File.Exists(candidate) || !groupJson.TryGetProperty("served_by", out _))
                return fullRepo;
        }
        if (TryGetString(groupJson, "served_by") is { Length: > 0 } servedBy && Path.IsPathFullyQualified(servedBy) && File.Exists(servedBy)) {
            try {
                using var mainDoc = JsonDocument.Parse(File.ReadAllText(servedBy));
                if (mainDoc.RootElement.ValueKind == JsonValueKind.Object &&
                    TryGetString(mainDoc.RootElement, "repository") is { Length: > 0 } mainRepo &&
                    Path.IsPathFullyQualified(mainRepo)) {
                    return Path.GetFullPath(mainRepo);
                }
            } catch (Exception e) when (e is IOException or JsonException) { }
        }
        return null;
    }

    private static string? TryGetString(JsonElement obj, string name) =>
        obj.TryGetProperty(name, out var val) && val.ValueKind == JsonValueKind.String ? val.GetString() : null;
}

// Cross-platform bounded script runner with strict script & transfer-agent verb allowlisting.
// Closes child stdin immediately so headless Linux scripts can never hang waiting for terminal input.
public sealed class BoundedHostRunner(HostScriptPaths paths) : IHostRunner {
    public async Task<HostReply> Run(string script, IReadOnlyList<string> args, TimeSpan limit, CancellationToken ct) {
        string scriptPath;
        try {
            scriptPath = ResolveScript(script, args);
        } catch (ArgumentException e) {
            return new HostReply(-1, null, e.Message, false);
        }

        var psi = new ProcessStartInfo(paths.Python) {
            RedirectStandardInput = true,
            RedirectStandardOutput = true,
            RedirectStandardError = true,
            UseShellExecute = false,
            CreateNoWindow = true,
        };
        if (Path.GetDirectoryName(scriptPath) is { Length: > 0 } workDir && Directory.Exists(workDir))
            psi.WorkingDirectory = workDir;

        psi.ArgumentList.Add("-I");
        psi.ArgumentList.Add("-B");
        psi.ArgumentList.Add(scriptPath);
        foreach (var arg in args) {
            if (arg == null) return new HostReply(-1, null, "null script argument", false);
            psi.ArgumentList.Add(arg);
        }

        Process? process;
        try {
            process = Process.Start(psi);
        } catch (Exception e) when (e is InvalidOperationException or System.ComponentModel.Win32Exception or IOException) {
            return new HostReply(-1, null, "could not start python: " + e.GetType().Name, false);
        }
        if (process == null)
            return new HostReply(-1, null, "could not start python", false);

        using (process) {
            try { process.StandardInput.Close(); } catch (Exception) { }
            var outTask = process.StandardOutput.ReadToEndAsync(CancellationToken.None);
            var errTask = process.StandardError.ReadToEndAsync(CancellationToken.None);
            ObserveFault(outTask);
            ObserveFault(errTask);
            using var cts = CancellationTokenSource.CreateLinkedTokenSource(ct);
            cts.CancelAfter(limit);
            var timedOut = false;
            try {
                await process.WaitForExitAsync(cts.Token);
            } catch (OperationCanceledException) {
                timedOut = !ct.IsCancellationRequested;
                // Only kill the direct script process; detached workers or running worlds must not be cut down.
                try { process.Kill(entireProcessTree: false); } catch (Exception) { }
                if (!timedOut) throw;
            }
            // Do not block forever if a detached child inherited stdout or stderr handles.
            try { await Task.WhenAll(outTask, errTask).WaitAsync(TimeSpan.FromSeconds(10), CancellationToken.None); }
            catch (TimeoutException) { }
            var stdout = outTask.IsCompletedSuccessfully ? outTask.Result : "";
            var stderr = errTask.IsCompletedSuccessfully ? errTask.Result : "";
            return new HostReply(timedOut ? -1 : process.ExitCode, HostRunner.ParseControl(stdout), stderr, timedOut);
        }
    }

    private static void ObserveFault(Task task) =>
        _ = task.ContinueWith(static t => _ = t.Exception, CancellationToken.None,
            TaskContinuationOptions.OnlyOnFaulted | TaskContinuationOptions.ExecuteSynchronously, TaskScheduler.Default);

    public string ResolveScript(string script, IReadOnlyList<string> args) {
        if (Matches(script, Scripts.Transfer, paths.TransferAgent)) {
            if (args.Count == 0 || !HostScriptPaths.TransferVerbs.Contains(args[0]))
                throw new ArgumentException("Transfer agent allows only stuck and abort-stale.");
            return paths.TransferAgent;
        }
        if (Matches(script, Scripts.Gaia, paths.GaiaHost)) return paths.GaiaHost;
        if (Matches(script, Scripts.Group, paths.ShardGroup)) return paths.ShardGroup;
        throw new ArgumentException("Unknown host script " + script);
    }

    private static bool Matches(string script, string logical, string fullPath) =>
        string.Equals(script, logical, StringComparison.Ordinal)
        || string.Equals(script, fullPath, StringComparison.OrdinalIgnoreCase)
        || string.Equals(script, Path.GetFileName(fullPath), StringComparison.OrdinalIgnoreCase)
        || string.Equals(script, Path.GetFileNameWithoutExtension(fullPath), StringComparison.OrdinalIgnoreCase);
}

public static class GroupDiscovery {
    public const string MainGameSlug = "main-world";

    // The 9 companion games supported beside the main world (scripts/shard-group/host_games.py GAMES).
    public static readonly IReadOnlyList<string> CompanionGameOrder = [
        "tdm",
        "pocket-stronghold",
        "fortress",
        "hotel",
        "deep-crew",
        "sol-zero",
        "outbreak",
        "station",
        "kepler-station",
    ];

    public static readonly IReadOnlyDictionary<string, string> CompanionGameNames = new Dictionary<string, string>(StringComparer.Ordinal) {
        ["tdm"] = "Civ13 Barracks and Battle",
        ["pocket-stronghold"] = "Pocket Stronghold 13",
        ["fortress"] = "Fortress Mode",
        ["hotel"] = "Hotel Delphine",
        ["deep-crew"] = "Deep Crew",
        ["sol-zero"] = "Sol Zero",
        ["outbreak"] = "Outbreak",
        ["station"] = "Extended Station",
        ["kepler-station"] = "Kepler Station",
    };

    public static readonly IReadOnlySet<string> KnownCompanionGames = new HashSet<string>(CompanionGameOrder, StringComparer.Ordinal);
    public static readonly Regex RegionIdPattern = new("^[a-z0-9][a-z0-9_-]{0,31}$", RegexOptions.CultureInvariant);
    public static readonly Regex FindingIdPattern = new("^[A-Z][0-9]{1,2}$", RegexOptions.CultureInvariant);
    public static readonly Regex GameSlugPattern = new("^[a-z0-9][a-z0-9_-]{0,31}$", RegexOptions.CultureInvariant);

    public static bool IsValidCompanionGame(string? slug) =>
        slug != null && KnownCompanionGames.Contains(slug);

    // Parses a group.json file and builds its StateDir and HostPaths identically to ManagerWiring.ManagerPaths.
    public static GroupTarget LoadGroup(string configPath, bool isMain) {
        if (string.IsNullOrWhiteSpace(configPath))
            throw new ArgumentException("Group config path is required.", nameof(configPath));
        var fullPath = Path.GetFullPath(configPath);
        if (!File.Exists(fullPath))
            throw new FileNotFoundException("Group config file was not found.", fullPath);

        using var doc = JsonDocument.Parse(File.ReadAllText(fullPath));
        if (doc.RootElement.ValueKind != JsonValueKind.Object)
            throw new InvalidDataException("The group config is not a JSON object.");
        return ParseGroupElement(doc.RootElement, fullPath, isMain);
    }

    public static GroupTarget ParseGroupElement(JsonElement config, string fullConfigPath, bool isMain) {
        var rootDir = TryGetQualifiedPath(config, "root");
        var stateDir = TryGetQualifiedPath(config, "state_dir") ?? rootDir
            ?? throw new InvalidDataException("The group config needs an absolute state_dir or root for the manager's records.");

        var groupId = TryGetString(config, "group") is { Length: > 0 } gid ? gid : Path.GetFileNameWithoutExtension(fullConfigPath);
        var regions = new List<GroupRegionSpec>();
        var stores = new Dictionary<string, string>(StringComparer.Ordinal);
        Dictionary<string, TransferAgentEndpoint>? endpoints = null;

        // Detect multi-host topology so remote regions derive loopback transfer-agent endpoints identically to ManagerWiring.
        var hostIds = new List<string>();
        string? primaryHostId = null;
        if (config.TryGetProperty("hosts", out var hostsObj) && hostsObj.ValueKind == JsonValueKind.Object) {
            foreach (var hp in hostsObj.EnumerateObject()) {
                if (string.IsNullOrWhiteSpace(hp.Name) || hp.Value.ValueKind != JsonValueKind.Object) continue;
                hostIds.Add(hp.Name);
                if (primaryHostId == null && hp.Value.TryGetProperty("primary", out var prim) && prim.ValueKind == JsonValueKind.True)
                    primaryHostId = hp.Name;
            }
            if (primaryHostId == null && hostIds.Count > 0)
                primaryHostId = hostIds[0];
        }
        var envHostId = Environment.GetEnvironmentVariable("CIV13_HOST_ID");
        var localHostId = !string.IsNullOrWhiteSpace(envHostId)
            ? envHostId.Trim()
            : (TryGetString(config, "host_id") ?? primaryHostId);
        var hasPerRegionHost = false;
        var regionHostOwners = new List<(string Id, string? RegionHost, int? TransferPort)>();

        if (config.TryGetProperty("regions", out var regionsArr) && regionsArr.ValueKind == JsonValueKind.Array) {
            foreach (var region in regionsArr.EnumerateArray()) {
                if (region.ValueKind != JsonValueKind.Object) continue;
                var id = TryGetString(region, "id");
                if (string.IsNullOrEmpty(id) || id.IndexOfAny(['/', '\\', ':']) >= 0 || id is "." or "..") continue;
                var name = TryGetString(region, "name") ?? id;
                var kind = TryGetString(region, "kind") ?? "SURFACE";
                int? regionPort = region.TryGetProperty("port", out var p) && p.ValueKind == JsonValueKind.Number && p.TryGetInt32(out var pn) ? pn : null;
                int? transferPort = region.TryGetProperty("transfer_port", out var tp) && tp.ValueKind == JsonValueKind.Number && tp.TryGetInt32(out var tpn) ? tpn : null;
                var regHost = TryGetString(region, "host");
                if (regHost != null) hasPerRegionHost = true;
                var keepDown = region.TryGetProperty("keep_down", out var kd) && kd.ValueKind == JsonValueKind.True;
                regions.Add(new GroupRegionSpec(id, name, kind, regionPort, keepDown));
                regionHostOwners.Add((id, regHost, transferPort));
            }
        }

        var isMultiHost = hostIds.Count > 0 || hasPerRegionHost;
        foreach (var (id, regHost, transferPort) in regionHostOwners) {
            var effectiveOwner = regHost ?? primaryHostId ?? localHostId;
            var isRemote = isMultiHost && localHostId != null && effectiveOwner != null &&
                !string.Equals(effectiveOwner, localHostId, StringComparison.Ordinal);
            if (isRemote) {
                if (rootDir != null && transferPort is >= 1024 and <= 65535 and var remoteTransferPort) {
                    endpoints ??= new Dictionary<string, TransferAgentEndpoint>(StringComparer.Ordinal);
                    endpoints[id] = new TransferAgentEndpoint(
                        $"http://127.0.0.1:{remoteTransferPort}",
                        Path.Combine(rootDir, "remote-tokens", $"{id}-transfer-token.txt"));
                }
            } else if (rootDir != null) {
                stores[id] = Path.Combine(rootDir, id, "data", "shard-host", "transfers.sqlite");
            }
        }

        if (config.TryGetProperty("transfer_agents", out var agentsObj) && agentsObj.ValueKind == JsonValueKind.Object) {
            endpoints ??= new Dictionary<string, TransferAgentEndpoint>(StringComparer.Ordinal);
            foreach (var prop in agentsObj.EnumerateObject()) {
                if (prop.Value.ValueKind != JsonValueKind.Object) continue;
                var url = TryGetString(prop.Value, "url");
                var tokenFile = TryGetString(prop.Value, "token_file");
                if (!string.IsNullOrWhiteSpace(url) && !string.IsNullOrWhiteSpace(tokenFile))
                    endpoints[prop.Name] = new TransferAgentEndpoint(url, tokenFile);
            }
        }

        var dormant = regions.Count > 0 && regions.All(r => r.KeepDown);
        var enabled = isMain || !dormant;
        var slug = InferGameSlug(config, fullConfigPath, regions, isMain);
        var displayName = CompanionGameNames.TryGetValue(slug, out var knownName)
            ? knownName
            : isMain ? "Main world" : groupId;

        int? port = config.TryGetProperty("relay_port", out var rp) && rp.ValueKind == JsonValueKind.Number && rp.TryGetInt32(out var rpn)
            ? rpn
            : regions.FirstOrDefault(r => r.Port.HasValue)?.Port;
        var isPublic = config.TryGetProperty("public", out var pub) && pub.ValueKind == JsonValueKind.True;

        var hostPaths = new HostPaths(fullConfigPath, null, stores, endpoints);
        return new GroupTarget(groupId, slug, displayName, fullConfigPath, stateDir, hostPaths, isMain, enabled, dormant, isPublic, port, regions);
    }

    // Discovers all companion groups referenced by the main group's also_serve list (plus any set-up sibling <game>.json files for status inspection).
    public static (GroupTarget Main, IReadOnlyList<GroupTarget> AlsoServeCompanions, IReadOnlyList<string> LoadWarnings) DiscoverAll(
            string mainConfigPath, bool includeAlsoServe) {
        var mainPath = Path.GetFullPath(mainConfigPath);
        using var doc = JsonDocument.Parse(File.ReadAllText(mainPath));
        if (doc.RootElement.ValueKind != JsonValueKind.Object)
            throw new InvalidDataException("The group config is not a JSON object.");

        var main = ParseGroupElement(doc.RootElement, mainPath, isMain: true);
        if (!includeAlsoServe)
            return (main, [], []);

        var warnings = new List<string>();
        var companions = new List<GroupTarget>();
        var seenConfigs = new HashSet<string>(OperatingSystem.IsWindows() ? StringComparer.OrdinalIgnoreCase : StringComparer.Ordinal) {
            main.ConfigPath,
        };
        var seenStateDirs = new HashSet<string>(OperatingSystem.IsWindows() ? StringComparer.OrdinalIgnoreCase : StringComparer.Ordinal) {
            main.StateDir,
        };

        if (doc.RootElement.TryGetProperty("also_serve", out var alsoServe) && alsoServe.ValueKind == JsonValueKind.Array) {
            foreach (var item in alsoServe.EnumerateArray()) {
                if (item.ValueKind != JsonValueKind.String || item.GetString() is not { Length: > 0 } rawPath) continue;
                if (!Path.IsPathFullyQualified(rawPath)) {
                    warnings.Add("Ignored non-absolute also_serve entry.");
                    continue;
                }
                var fullCompanionPath = Path.GetFullPath(rawPath);
                if (!seenConfigs.Add(fullCompanionPath)) continue;
                if (!File.Exists(fullCompanionPath)) {
                    warnings.Add("Companion config missing for " + Path.GetFileName(fullCompanionPath));
                    continue;
                }
                try {
                    var target = LoadGroup(fullCompanionPath, isMain: false);
                    if (!seenStateDirs.Add(target.StateDir)) {
                        warnings.Add("Skipped companion " + target.GameSlug + " sharing state_dir with another group.");
                        continue;
                    }
                    companions.Add(target);
                } catch (Exception e) when (e is IOException or JsonException or InvalidDataException) {
                    warnings.Add("Failed to load companion " + Path.GetFileName(fullCompanionPath) + ": " + e.GetType().Name);
                }
            }
        }

        return (main, companions, warnings);
    }

    public static string InferGameSlug(JsonElement config, string fullConfigPath, IReadOnlyList<GroupRegionSpec> regions, bool isMain) {
        var stem = Path.GetFileNameWithoutExtension(fullConfigPath).ToLowerInvariant();
        if (KnownCompanionGames.Contains(stem))
            return stem;

        var gameField = TryGetString(config, "game");
        if (string.Equals(gameField, "kepler", StringComparison.OrdinalIgnoreCase) || regions.Any(r => r.Kind == "KEPLER_STATION"))
            return "kepler-station";
        if (string.Equals(gameField, "ps13", StringComparison.OrdinalIgnoreCase)) {
            return regions.Any(r => r.Kind == "PS13_LOBBY") ? "fortress" : "pocket-stronghold";
        }
        if (regions.Any(r => r.Kind == "BARRACKS")) return "tdm";
        if (regions.Any(r => r.Kind == "HOTEL")) return "hotel";
        if (regions.Any(r => r.Kind == "STATION")) return "station";
        if (regions.Any(r => r.Kind == "OUTBREAK")) return "outbreak";
        if (regions.Count == 1 && regions[0].Kind == "ROUNDS") {
            if (config.TryGetProperty("regions", out var arr) && arr.ValueKind == JsonValueKind.Array && arr.GetArrayLength() == 1) {
                var map = TryGetString(arr[0], "map") ?? "";
                if (map.Contains("deep_crew", StringComparison.OrdinalIgnoreCase)) return "deep-crew";
                if (map.Contains("landing_party", StringComparison.OrdinalIgnoreCase)) return "sol-zero";
            }
        }
        return isMain ? MainGameSlug : (GameSlugPattern.IsMatch(stem) ? stem : MainGameSlug);
    }

    private static string? TryGetString(JsonElement obj, string name) =>
        obj.TryGetProperty(name, out var val) && val.ValueKind == JsonValueKind.String ? val.GetString() : null;

    private static string? TryGetQualifiedPath(JsonElement obj, string name) =>
        TryGetString(obj, name) is { Length: > 0 } p && Path.IsPathFullyQualified(p) ? Path.GetFullPath(p) : null;
}
