using System.Globalization;
using Civ13.ServerManagement.Mesh;

namespace Civ13.Launcher;

public sealed record MeshCliArgs(
    string Action,
    string? Root,
    string? Target,
    string? Address,
    IReadOnlyList<string> Scopes,
    int TtlSeconds,
    bool Sync,
    string? Reason,
    string? ToHost = null,
    string? PublicKeyB64 = null);

// Cross-OS CLI for inspecting and controlling the local rigmesh node (B2/B4/B5).
// Usage: Civ13.exe --mesh status|doctor|peers|tunnels|placement|move-plan|pair-begin|pair-accept|revoke|estop [options]
// Exit 0 ok, 1 node refused/failed, 2 missing/invalid host.json or group config, 3 local node not running.
public static class MeshCommand {
    public const string Option = "--mesh";
    private static readonly HashSet<string> Actions = new(StringComparer.Ordinal) {
        "status", "doctor", "peers", "pair-begin", "pair-accept", "revoke", "estop", "tunnels", "placement", "move-plan",
    };

    public static MeshCliArgs Parse(string[] args) {
        if (args.Length < 2 || args[0] != Option)
            throw new ArgumentException("Usage: --mesh status|doctor|peers|tunnels|placement|move-plan|pair-begin|pair-accept|revoke|estop [options]");
        var action = args[1];
        if (!Actions.Contains(action))
            throw new ArgumentException("Unknown --mesh action: " + action);

        string? root = null;
        string? target = null;
        string? address = null;
        string? publicKeyB64 = null;
        IReadOnlyList<string>? scopes = null;
        int? ttl = null;
        var sync = false;
        string? reason = null;
        string? toHost = null;

        for (var i = 2; i < args.Length; i++) {
            var arg = args[i];
            if (arg == "--root") {
                if (root != null || i + 1 >= args.Length) throw new ArgumentException("--root takes one absolute folder.");
                root = args[++i];
                if (!Path.IsPathFullyQualified(root)) throw new ArgumentException("--root takes an absolute folder.");
            } else if (arg == "--scopes") {
                if (action is not ("pair-begin" or "pair-accept"))
                    throw new ArgumentException("--scopes is only allowed for pair-begin and pair-accept.");
                if (scopes != null || i + 1 >= args.Length) throw new ArgumentException("--scopes takes one comma-separated list.");
                scopes = ParseScopes(args[++i]);
            } else if (arg == "--ttl") {
                if (action != "pair-begin") throw new ArgumentException("--ttl is only allowed for pair-begin.");
                if (ttl != null || i + 1 >= args.Length) throw new ArgumentException("--ttl takes one integer (30..3600).");
                if (!int.TryParse(args[++i], NumberStyles.None, CultureInfo.InvariantCulture, out var parsed) || parsed is < 30 or > 3600)
                    throw new ArgumentException("--ttl must be an integer from 30 to 3600.");
                ttl = parsed;
            } else if (arg == "--address") {
                if (action != "pair-accept") throw new ArgumentException("--address is only allowed for pair-accept.");
                if (address != null || i + 1 >= args.Length) throw new ArgumentException("--address takes one host:port.");
                address = args[++i];
                if (string.IsNullOrWhiteSpace(address) || address.Any(c => char.IsWhiteSpace(c) || char.IsControl(c)))
                    throw new ArgumentException("--address must be a non-empty host:port without whitespace.");
            } else if (arg == "--public-key") {
                if (action != "pair-accept") throw new ArgumentException("--public-key is only allowed for pair-accept.");
                if (publicKeyB64 != null || i + 1 >= args.Length) throw new ArgumentException("--public-key takes one base64 Ed25519 public key.");
                publicKeyB64 = MeshControlClient.ValidatePublicKeyB64(args[++i], "--public-key");
            } else if (arg == "--sync") {
                if (action != "tunnels") throw new ArgumentException("--sync is only allowed for tunnels.");
                if (sync) throw new ArgumentException("Repeated --sync.");
                sync = true;
            } else if (arg == "--reason") {
                if (action != "estop") throw new ArgumentException("--reason is only allowed for estop.");
                if (reason != null || i + 1 >= args.Length) throw new ArgumentException("--reason takes one message.");
                reason = args[++i];
            } else if (arg == "--to") {
                if (action != "move-plan") throw new ArgumentException("--to is only allowed for move-plan.");
                if (toHost != null || i + 1 >= args.Length) throw new ArgumentException("--to takes one host id.");
                toHost = args[++i];
                if (!MeshActionPolicy.PeerId.IsMatch(toHost))
                    throw new ArgumentException("--to must be a valid host id.");
            } else if (arg.StartsWith("--", StringComparison.Ordinal)) {
                throw new ArgumentException("Unknown --mesh option: " + arg);
            } else {
                if (action is not ("pair-accept" or "revoke" or "move-plan"))
                    throw new ArgumentException($"Unexpected argument for --mesh {action}: {arg}");
                if (target != null)
                    throw new ArgumentException($"--mesh {action} accepts only one argument.");
                target = arg;
            }
        }

        if (action == "pair-accept") {
            if (string.IsNullOrEmpty(target))
                throw new ArgumentException("--mesh pair-accept requires a pairing token.");
            if (string.IsNullOrEmpty(publicKeyB64))
                throw new ArgumentException("--mesh pair-accept requires --public-key <base64 Ed25519 public key>.");
        }
        if (action == "revoke" && (string.IsNullOrEmpty(target) || !MeshActionPolicy.PeerId.IsMatch(target)))
            throw new ArgumentException("--mesh revoke requires a valid peer id.");
        if (action == "move-plan") {
            if (string.IsNullOrEmpty(target) || !MeshActionPolicy.RegionId.IsMatch(target))
                throw new ArgumentException("--mesh move-plan requires a valid region id.");
            if (string.IsNullOrEmpty(toHost))
                throw new ArgumentException("--mesh move-plan requires --to <host>.");
        }

        return new MeshCliArgs(
            action,
            root,
            target,
            address,
            scopes ?? [MeshScopes.Observe],
            ttl ?? 300,
            sync,
            reason,
            toHost,
            publicKeyB64);
    }

    public static async Task<int> Run(string[] args, TextWriter output, CancellationToken cancel,
            Func<string, IMeshClient?>? connect = null) {
        var parsed = Parse(args);
        var root = parsed.Root ?? Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "Civ13");
        var stateDir = LocalMesh.StateDir(root);

        if (parsed.Action == "tunnels" && !parsed.Sync)
            return PrintPlannedTunnels(root, output);
        if (parsed.Action == "placement")
            return PrintPlacement(root, output);
        if (parsed.Action == "move-plan")
            return PrintMovePlan(root, parsed.Target!, parsed.ToHost!, output);

        IMeshClient? raw;
        if (connect != null) {
            raw = connect(stateDir);
            if (raw == null) {
                output.WriteLine("Mesh: local rigmesh node is not running in " + stateDir + ".");
                return 3;
            }
        } else {
            if (MeshIpcInfo.Read(stateDir, out var problem) is not { } info) {
                output.WriteLine("Mesh: " + (problem ?? "local rigmesh node is not running") + " (" + stateDir + ").");
                return 3;
            }
            raw = MeshClient.For(info, TimeSpan.FromSeconds(15));
        }

        var control = new MeshControlClient(raw);
        switch (parsed.Action) {
            case "status": {
                var res = await control.Hello(cancel);
                if (!res.Ok) { output.WriteLine("Mesh error: " + res.Error); return 1; }
                output.WriteLine("Mesh node running.");
                foreach (var (k, v) in res.Raw)
                    if (k != "ok") output.WriteLine($"  {k}: {v?.ToJsonString() ?? "null"}");
                return 0;
            }
            case "doctor": {
                var res = await control.Doctor(cancel);
                if (!res.Ok) { output.WriteLine("Mesh doctor error: " + res.Error); return 1; }
                output.WriteLine("Mesh doctor:");
                foreach (var (k, v) in res.Raw)
                    if (k != "ok") output.WriteLine($"  {k}: {v?.ToJsonString() ?? "null"}");
                return 0;
            }
            case "peers": {
                var res = await control.Peers(cancel);
                if (!res.Ok) { output.WriteLine("Mesh peers error: " + res.Error); return 1; }
                if (res.Value!.Count == 0) { output.WriteLine("No paired peers."); return 0; }
                foreach (var peer in res.Value) {
                    var state = peer.Connected ? "connected" : "offline";
                    var scopes = peer.Scopes.Count > 0 ? string.Join(",", peer.Scopes) : "none";
                    output.WriteLine($"  {peer.PeerId} ({state}) scopes={scopes}" + (peer.Label != null ? $" label={peer.Label}" : ""));
                }
                return 0;
            }
            case "pair-begin": {
                var res = await control.PairBegin(parsed.Scopes, parsed.TtlSeconds, cancel);
                if (!res.Ok) { output.WriteLine("Mesh pair-begin error: " + res.Error); return 1; }
                var offer = res.Value!;
                output.WriteLine("Pairing token (single-use; share only out of band):");
                output.WriteLine("  token: " + offer.Token);
                output.WriteLine("  scopes: " + string.Join(",", offer.Scopes));
                if (offer.ExpiresUnix is { } exp) output.WriteLine("  expires_unix: " + exp);
                if (offer.Address != null) output.WriteLine("  address: " + offer.Address);
                return 0;
            }
            case "pair-accept": {
                var res = await control.PairAccept(parsed.Target!, parsed.Address, parsed.Scopes, parsed.PublicKeyB64!, cancel);
                if (!res.Ok) { output.WriteLine("Mesh pair-accept error: " + res.Error); return 1; }
                output.WriteLine("Pairing accepted (scopes: " + string.Join(",", parsed.Scopes) + ").");
                return 0;
            }
            case "revoke": {
                var res = await control.Revoke(parsed.Target!, cancel);
                if (!res.Ok) { output.WriteLine("Mesh revoke error: " + res.Error); return 1; }
                output.WriteLine("Revoked peer " + parsed.Target + ".");
                return 0;
            }
            case "estop": {
                var res = await control.EmergencyStop(parsed.Reason, cancel);
                if (!res.Ok) { output.WriteLine("Mesh estop error: " + res.Error); return 1; }
                output.WriteLine("Mesh emergency stop activated.");
                return 0;
            }
            case "tunnels": {
                var topology = LoadTopology(root, output);
                if (topology == null) return 2;
                var specs = topology.RequiredTunnels(out var problems);
                foreach (var problem in problems) output.WriteLine("Mesh tunnel warning: " + problem);
                var res = await control.SyncTunnels(specs, cancel);
                if (!res.Ok) { output.WriteLine("Mesh tunnels sync error: " + res.Error); return 1; }
                output.WriteLine($"Synced {specs.Count} tunnel(s).");
                foreach (var t in res.Value!)
                    output.WriteLine($"  {t.Purpose} {t.RegionId} 127.0.0.1:{t.LocalPort} -> {t.PeerId}:{t.RemotePort} ({(t.Active ? "active" : "inactive")})" + (t.Error != null ? " " + t.Error : ""));
                return 0;
            }
            default:
                output.WriteLine("Unknown --mesh action: " + parsed.Action);
                return 2;
        }
    }

    private static int PrintPlannedTunnels(string root, TextWriter output) {
        var topology = LoadTopology(root, output);
        if (topology == null) return 2;
        var specs = topology.RequiredTunnels(out var problems);
        foreach (var problem in problems) output.WriteLine("Mesh tunnel warning: " + problem);
        if (specs.Count == 0) {
            output.WriteLine("No remote tunnels needed (single-host or no remote regions).");
            return 0;
        }
        output.WriteLine($"Planned loopback tunnels ({specs.Count}):");
        foreach (var spec in specs)
            output.WriteLine($"  {spec.Purpose} {spec.RegionId} ({spec.HostId}/{spec.PeerId}) 127.0.0.1:{spec.LocalPort} -> {spec.RemotePort}");
        return 0;
    }

    private static int PrintPlacement(string root, TextWriter output) {
        if (LoadTopology(root, output) == null) return 2;
        var host = LocalHosting.Load(root);
        output.WriteLine("Placement proposals (advisory):");
        foreach (var line in LocalMesh.FormatPlacementPreview(host!.Control))
            output.WriteLine("  " + line);
        return 0;
    }

    private static int PrintMovePlan(string root, string regionId, string targetHostId, TextWriter output) {
        var topology = LoadTopology(root, output);
        if (topology == null) return 2;
        var plan = RegionMovePlanner.Build(topology, regionId, targetHostId);
        if (!plan.Allowed) {
            output.WriteLine("Move plan refused: " + (plan.Refusal ?? "not allowed"));
            return 1;
        }
        output.WriteLine($"Move plan for {plan.RegionId}: {plan.FromHostId} -> {plan.ToHostId}");
        foreach (var warning in plan.Warnings)
            output.WriteLine("  warning: " + warning);
        for (var i = 0; i < plan.Steps.Count; i++)
            output.WriteLine($"  {i + 1}. {plan.Steps[i]}");
        output.WriteLine("Operator approval required; no changes were made.");
        return 0;
    }

    private static MeshGroupTopology? LoadTopology(string root, TextWriter output) {
        HostProfile? host;
        try { host = LocalHosting.Load(root); }
        catch (Exception e) when (e is IOException or InvalidDataException or System.Text.Json.JsonException) {
            output.WriteLine("Mesh: could not read host.json: " + e.Message);
            return null;
        }
        if (host?.Control is not { Group: not null } control) {
            output.WriteLine("Mesh: no host.json with control.group in " + root + ".");
            return null;
        }
        try { return MeshConfig.ReadGroupFile(control.Group.Config); }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException or InvalidDataException or System.Text.Json.JsonException) {
            output.WriteLine("Mesh: could not read group config: " + e.Message);
            return null;
        }
    }

    private static IReadOnlyList<string> ParseScopes(string raw) {
        if (string.IsNullOrWhiteSpace(raw))
            throw new ArgumentException("--scopes cannot be empty.");
        var list = new List<string>();
        var seen = new HashSet<string>(StringComparer.Ordinal);
        foreach (var item in raw.Split(',', StringSplitOptions.TrimEntries)) {
            if (!MeshScopes.All.Contains(item))
                throw new ArgumentException($"Invalid scope '{item}'. Allowed: observe, lifecycle, control.");
            if (seen.Add(item)) list.Add(item);
        }
        if (list.Count == 0) throw new ArgumentException("--scopes cannot be empty.");
        return list;
    }
}
