using System.Diagnostics;
using System.Text.Json.Nodes;
using Civ13.ServerManagement.Mesh;

namespace Civ13.Launcher;

// What the Mesh tab shows: whether a node answers in this launcher's mesh folder, and its own words.
public sealed record MeshStatus(bool Running, string Summary, IReadOnlyList<string> Details);

// Summary of planned loopback tunnels derived from control.group (works offline without a running node).
public sealed record MeshTunnelSummary(string Header, IReadOnlyList<string> Lines, IReadOnlyList<string> Warnings, IReadOnlyList<MeshTunnelSpec> Specs);

// The rigmesh node beside this launcher (host.json "mesh"; BSM tools/mesh-node). The launcher owns the
// node process like the bot (OwnedBot: a Windows job object ends it with the launcher). It only ever
// talks to the node over 127.0.0.1 with the token the node wrote in <launcher data>\mesh, never to a peer.
// The node starts and stops nothing else: servers keep starting and stopping through the launcher.
public static class LocalMesh {
    public const string StateFolder = "mesh";
    public static readonly TimeSpan ProbeLimit = TimeSpan.FromSeconds(15);
    public static readonly TimeSpan ReadyLimit = TimeSpan.FromSeconds(20);
    public static readonly TimeSpan StopLimit = TimeSpan.FromSeconds(10);

    // Beside host.json in the launcher's data folder (%LOCALAPPDATA%\Civ13\mesh by default): a new
    // subfolder, so nothing that is already there moves.
    public static string StateDir(string launcherRoot) => Path.Combine(launcherRoot, StateFolder);

    public static (MeshControlClient? Client, string? Problem) ControlClient(string stateDir, TimeSpan? timeout = null) {
        if (MeshIpcInfo.Read(stateDir, out var problem) is not { } info)
            return (null, problem ?? "The mesh node is not running.");
        return (new MeshControlClient(MeshClient.For(info, timeout ?? TimeSpan.FromSeconds(15))), null);
    }

    public static MeshTunnelSummary PlanTunnels(HostControl? control) {
        if (control?.Group is not { } group)
            return new("No region group configured.", [], [], []);
        MeshGroupTopology topology;
        try {
            topology = MeshConfig.ReadGroupFile(group.Config);
        } catch (Exception e) when (e is IOException or UnauthorizedAccessException or InvalidDataException or System.Text.Json.JsonException) {
            return new("Could not read group config for tunnels.", [], [e.Message], []);
        }
        var specs = topology.RequiredTunnels(out var warnings);
        if (specs.Count == 0)
            return new("No remote tunnels needed (single-host or no remote regions).", [], warnings, []);
        var lines = specs
            .Select(s => $"{s.Purpose}  {s.RegionId}  ({s.HostId}/{s.PeerId})  127.0.0.1:{s.LocalPort} -> {s.RemotePort}")
            .ToList();
        return new($"Planned loopback tunnels ({specs.Count}):", lines, warnings, specs);
    }

    public static IReadOnlyList<string> FormatPeers(IReadOnlyList<MeshPeerSummary> peers) {
        if (peers.Count == 0) return ["No paired peers."];
        return peers.Select(p => {
            var state = p.Connected ? "connected" : "offline";
            var scopes = p.Scopes.Count > 0 ? string.Join(",", p.Scopes) : "none";
            return $"{p.PeerId} ({state}) scopes={scopes}" + (p.Label != null ? $" label={p.Label}" : "");
        }).ToList();
    }

    public static IReadOnlyList<string> FormatPlacementPreview(
            HostControl? control,
            IReadOnlyList<MeshHostMetrics>? metrics = null,
            DateTimeOffset? now = null,
            IReadOnlyDictionary<string, int>? players = null) {
        if (control?.Group is not { } group)
            return ["Single-host group: no multi-machine placement proposals."];
        MeshGroupTopology topology;
        try {
            topology = MeshConfig.ReadGroupFile(group.Config);
        } catch (Exception e) when (e is IOException or UnauthorizedAccessException or InvalidDataException or System.Text.Json.JsonException) {
            return ["Placement preview unavailable: " + e.Message];
        }
        if (!topology.IsMultiHost || topology.Regions.Count == 0)
            return ["Single-host group: no multi-machine placement proposals."];

        var hostMetrics = metrics ?? topology.Hosts.Values
            .OrderBy(h => h.HostId, StringComparer.Ordinal)
            .Select(h => new MeshHostMetrics(
                h.HostId,
                Online: false,
                IsPrimary: h.Primary,
                HasRelay: h.Roles.Contains("relay") || h.Primary,
                FreeCores: null,
                FreeMemoryMb: null,
                FreeDiskMb: null,
                UsedPorts: new HashSet<int>()))
            .ToList();

        var demands = topology.Regions.Select(r => {
            var ports = new List<int>();
            if (r.Port is { } p) ports.Add(p);
            if (r.TransferPort is { } tp) ports.Add(tp);
            var owner = topology.EffectiveOwner(r) ?? "";
            int? count = players != null && players.TryGetValue(r.Id, out var c) ? c : null;
            return new RegionDemand(
                r.Id,
                owner,
                Players: count,
                CoresNeeded: 1.0,
                MemoryMbNeeded: 512.0,
                DiskMbNeeded: 1024.0,
                RequiredPorts: ports,
                IsGateway: string.Equals(r.Kind, "GATEWAY", StringComparison.OrdinalIgnoreCase));
        }).ToList();

        var plans = RegionPlacement.Plan(demands, hostMetrics, now ?? DateTimeOffset.UtcNow);
        return plans
            .Select(p => $"{p.RegionId}: {RegionPlacement.VerdictName(p.Verdict)} ({p.FromHostId} -> {p.ToHostId ?? "stay"}) - {p.Reason} [operator approval required]")
            .ToList();
    }

    public static (RegionMovePlan? Plan, string? Error) PlanRegionMove(HostControl? control, string regionId, string targetHostId) {
        if (control?.Group is not { } group)
            return (null, "No region group configured.");
        MeshGroupTopology topology;
        try {
            topology = MeshConfig.ReadGroupFile(group.Config);
        } catch (Exception e) when (e is IOException or UnauthorizedAccessException or InvalidDataException or System.Text.Json.JsonException) {
            return (null, "Could not read group config: " + e.Message);
        }
        return (RegionMovePlanner.Build(topology, regionId, targetHostId), null);
    }

    public static ProcessStartInfo Probe(string php) {
        var step = new ProcessStartInfo(php) { UseShellExecute = false, CreateNoWindow = true,
            RedirectStandardInput = true, RedirectStandardOutput = true, RedirectStandardError = true };
        foreach (var argument in MeshPhp.ProbeArgs) step.ArgumentList.Add(argument);
        return step.WithLimit(ProbeLimit);
    }

    // mesh.php if set, else the host's PHP (bot.php, then PATH). See MeshPhp for the rules.
    public static (PhpProbe? Chosen, IReadOnlyList<PhpProbe> Tried) ChoosePhp(HostMesh mesh, HostBot? bot,
            Func<ProcessStartInfo, (int Exit, string Output)>? run = null) =>
        ChoosePhp(mesh, bot, stateDir: null, pin: null, run: run);

    public static (PhpProbe? Chosen, IReadOnlyList<PhpProbe> Tried) ChoosePhp(HostMesh mesh, HostBot? bot,
            string? stateDir, MeshPhpPin? pin, Func<ProcessStartInfo, (int Exit, string Output)>? run = null,
            bool? isWindows = null) {
        var windows = isWindows ?? OperatingSystem.IsWindows();
        var candidates = MeshPhp.Candidates(mesh.Php, bot?.Php, Environment.GetEnvironmentVariable("PATH"), windows).ToList();
        if (string.IsNullOrWhiteSpace(mesh.Php) && windows && stateDir != null && pin != null
                && MeshPhpInstaller.InstalledExecutable(stateDir, pin) is { } installed) {
            var comparison = windows ? StringComparison.OrdinalIgnoreCase : StringComparison.Ordinal;
            if (!candidates.Any(c => string.Equals(Path.GetFullPath(c.Path), Path.GetFullPath(installed), comparison)))
                candidates.Add((installed, $"portable PHP {pin.Version}"));
        }
        return MeshPhp.Choose(candidates, (path, source) => ProbeOne(path, source, run));
    }

    // Host PHP (and cached portable PHP) first; when none fits and mesh.php was not explicitly set on Windows,
    // downloads and verifies the pinned portable PHP 8.6+ build into <stateDir>/php/<version>.
    public static async Task<(PhpProbe? Chosen, IReadOnlyList<PhpProbe> Tried, bool Downloaded)> EnsurePhp(
            HostMesh mesh, HostBot? bot, string stateDir, MeshPhpPin pin,
            Func<ProcessStartInfo, (int Exit, string Output)>? run = null,
            Func<string, string, CancellationToken, Task>? download = null,
            Action<string>? onStatus = null,
            bool? isWindows = null,
            CancellationToken ct = default) {
        var windows = isWindows ?? OperatingSystem.IsWindows();
        var (chosen, tried) = await Task.Run(() => ChoosePhp(mesh, bot, stateDir, pin, run, windows), ct);
        if (chosen != null) return (chosen, tried, false);
        if (!string.IsNullOrWhiteSpace(mesh.Php) || !windows) return (null, tried, false);
        onStatus?.Invoke($"Downloading pinned portable PHP {pin.Version}...");
        var exe = await MeshPhpInstaller.Ensure(pin, stateDir, download, onStatus, ct);
        var probe = await Task.Run(() => ProbeOne(exe, $"portable PHP {pin.Version}", run), ct);
        var allTried = new List<PhpProbe>(tried) { probe };
        return (probe.Suitable ? probe : null, allTried, true);
    }

    private static PhpProbe ProbeOne(string path, string source, Func<ProcessStartInfo, (int Exit, string Output)>? run) {
        try {
            var (exit, output) = (run ?? LocalHosting.RunCaptured)(Probe(path));
            return MeshPhp.ParseProbe(path, source, exit, output);
        } catch (Exception e) when (e is IOException or System.ComponentModel.Win32Exception or InvalidOperationException) {
            return new PhpProbe(path, source, null, false, "could not run it: " + e.Message);
        }
    }

    // One line per PHP tried, for the tab when none fits.
    public static string DescribeNoPhp(IReadOnlyList<PhpProbe> tried) =>
        tried.Count == 0
            ? "No PHP 8.6 found: set host.json mesh.php to a PHP 8.6 (or newer) with the sodium extension."
            : "No suitable PHP: " + string.Join("; ", tried.Select(p => $"{p.Path} ({p.Source}): {p.Problem}")) +
              ". Set host.json mesh.php to a PHP 8.6 (or newer) with the sodium extension.";

    // php <root>/bin/bsm-mesh serve --state <launcher data>\mesh. stderr is kept for the tab (OwnedBot reads it);
    // stdout is not redirected because nothing reads it after the first line, and a full pipe would stall the node.
    public static ProcessStartInfo Serve(HostMesh mesh, string php, string stateDir) {
        if (!mesh.Enabled) throw new InvalidOperationException("host.json mesh is not enabled.");
        var step = new ProcessStartInfo(php) { UseShellExecute = false, CreateNoWindow = true, WorkingDirectory = mesh.Root,
            RedirectStandardError = true };
        foreach (var argument in new[] { Path.Combine(mesh.Root, "bin", "bsm-mesh"), "serve", "--state", stateDir }) step.ArgumentList.Add(argument);
        return step;
    }

    // Waits for the node to write ipc.json and answer bsm.hello, while it is still running.
    public static async Task<MeshStatus> WaitReady(string stateDir, Func<bool> alive, TimeSpan? limit = null, CancellationToken ct = default) {
        var until = DateTimeOffset.UtcNow + (limit ?? ReadyLimit);
        MeshStatus status = new(false, "Starting", []);
        while (DateTimeOffset.UtcNow < until) {
            status = await Status(stateDir, ct);
            if (status.Running) return status;
            if (!alive()) return status with { Summary = "The node stopped while starting" };
            await Task.Delay(250, ct);
        }
        return status with { Summary = "The node did not answer within " + (limit ?? ReadyLimit).TotalSeconds + " seconds" };
    }

    public static async Task<MeshStatus> Status(string stateDir, CancellationToken ct = default) {
        if (MeshIpcInfo.Read(stateDir, out var problem) is not { } info) return new(false, "Not running", problem == null ? [] : [problem]);
        var client = MeshClient.For(info);
        try {
            var hello = await client.Request("bsm.hello", ct: ct);
            if (!hello.Ok) return new(false, "Not answering", ["bsm.hello: " + hello.Error]);
            var details = new List<string>();
            void Add(string label, JsonNode? value) { if (value is JsonValue v && v.ToString() is { Length: > 0 } text) details.Add(label + ": " + text); }
            Add("bsm-mesh", hello.Header["version"]);
            Add("Peer ID", hello.Header["peer_id"]);
            Add("System", hello.Header["os_env"]);
            Add("PHP", hello.Header["php_version"]);
            Add("Network", hello.Header["network_exposed"] is JsonValue n && n.TryGetValue<bool>(out var exposed) ? (exposed ? "listening" : "off (local only)") : null);
            details.Add($"Local port: {info.Port} (127.0.0.1 only), pid {info.Pid}");
            return new(true, "Running", details);
        } catch (Exception e) when (e is IOException or TimeoutException or System.Net.Sockets.SocketException or InvalidDataException) {
            // ipc.json left behind by a node that is gone: the next start replaces it.
            return new(false, "Not answering", [e.Message]);
        }
    }

    // The node's rigmesh-env doctor report, one line per check.
    public static async Task<IReadOnlyList<string>> Doctor(string stateDir, CancellationToken ct = default) {
        if (MeshIpcInfo.Read(stateDir, out var problem) is not { } info) return [problem ?? "Not running"];
        var reply = await MeshClient.For(info, TimeSpan.FromSeconds(20)).Request("doctor", ct: ct);
        if (!reply.Ok) return ["doctor: " + reply.Error];
        var lines = new List<string>();
        foreach (var (name, value) in reply.Header)
            if (name != "ok") lines.Add(name + ": " + (value?.ToJsonString() ?? "null"));
        return lines;
    }

    // Asks the node to stop (rigmesh's shutdown op). False when it could not be asked.
    public static async Task<bool> Shutdown(string stateDir, CancellationToken ct = default) {
        if (MeshIpcInfo.Read(stateDir, out _) is not { } info) return false;
        try { return (await MeshClient.For(info).Request("shutdown", ct: ct)).Ok; }
        catch (Exception e) when (e is IOException or TimeoutException or System.Net.Sockets.SocketException or InvalidDataException) { return false; }
    }
}
