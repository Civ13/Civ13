using System.Text.Json;

namespace Civ13.ServerManagement.Manager;

// Host contract (DESIGN.md sec. 3.4). The manager only calls host scripts; it never edits lock, record or transfer files.
public interface IHostRunner { Task<HostReply> Run(string script, IReadOnlyList<string> args, TimeSpan limit, CancellationToken ct); }
public sealed record HostReply(int Exit, JsonElement? Json, string Stderr, bool TimedOut);
public enum SafetyClass { Safe, BoundedRetry, Escalate }
// Evidence is an additive optional field: string values of the diagnose "evidence" object.
public sealed record Finding(string Id, string Region, SafetyClass Class, string Detail, string? Heal, string? Step,
    IReadOnlyDictionary<string, string>? Evidence = null) {
    public string? Ev(string key) => Evidence != null && Evidence.TryGetValue(key, out var v) ? v : null;
}

public abstract record Decision;
public sealed record Act(string Script, string[] Args) : Decision;
public sealed record Wait(DateTimeOffset Until) : Decision;
public sealed record Escalate(string Step) : Decision;
// Informational rows (L11, P4, P22, T7): shown, never acted on (additive to the design's three).
public sealed record Info(string Note) : Decision;

public interface IClock { DateTimeOffset Now { get; } Task Delay(TimeSpan span, CancellationToken ct); }
public sealed class SystemClock : IClock {
    public DateTimeOffset Now => DateTimeOffset.UtcNow;
    public Task Delay(TimeSpan span, CancellationToken ct) => Task.Delay(span, ct);
}

// Logical script names used in Act.Script.
public static class Scripts {
    public const string Gaia = "gaia_host";
    public const string Group = "shard_group";
    public const string Transfer = "transfer_agent";
}

// Remote transfer agent endpoint reachable over a loopback rigmesh tunnel (agent.py abort-stale --peer-url / --peer-token-file).
public sealed record TransferAgentEndpoint(string Url, string TokenFile);

// Where the host scripts and config live. Script paths are resolved by the IHostRunner.
// TransferStores maps a region id to its travel store (agent.py --store); TransferStore is the fallback.
// TransferAgents optionally maps remote region ids to authenticated loopback transfer agent endpoints.
// GaiaConfig optionally holds the single-host gaia_host.py config path.
public sealed record HostPaths(string GroupConfig, string? TransferStore = null, IReadOnlyDictionary<string, string>? TransferStores = null,
    IReadOnlyDictionary<string, TransferAgentEndpoint>? TransferAgents = null, string? GaiaConfig = null) {
    public string? StoreFor(string region) => TransferStores != null && TransferStores.TryGetValue(region, out var s) ? s : TransferStore;
    public string[] Prefix(string script) => script switch {
        Scripts.Transfer => [],
        Scripts.Gaia when !string.IsNullOrWhiteSpace(GaiaConfig) => ["--config", GaiaConfig],
        _ => ["--config", GroupConfig],
    };
    // Full argv for an action. agent.py wants its subcommand first: "abort-stale --store DB --transfer ID --min-age S".
    public string[]? Argv(string script, string region, string[] args) {
        if (script == Scripts.Gaia && args.Contains("--region") && (args.Length == 0 || (args[0] != "diagnose" && args[0] != "heal")))
            return null;
        if (script != Scripts.Transfer) return [.. Prefix(script), .. args];
        var store = StoreFor(region);
        if (store == null) return null;
        var rest = args[1..].ToList();
        // "--peer REGION" names the destination; prefer a configured remote transfer agent endpoint, else its local store.
        var at = rest.IndexOf("--peer");
        if (at >= 0) {
            if (at + 1 >= rest.Count) return null;
            var dest = rest[at + 1];
            if (TransferAgents != null && TransferAgents.TryGetValue(dest, out var endpoint)
                    && !string.IsNullOrWhiteSpace(endpoint.Url) && !string.IsNullOrWhiteSpace(endpoint.TokenFile)) {
                rest.RemoveAt(at + 1);
                rest[at] = "--peer-url";
                rest.InsertRange(at + 1, [endpoint.Url, "--peer-token-file", endpoint.TokenFile]);
            } else if (TransferStores != null && TransferStores.TryGetValue(dest, out var peerStore)) {
                rest[at] = "--peer-store";
                rest[at + 1] = peerStore;
            } else {
                return null;
            }
        }
        return [args[0], "--store", store, .. rest];
    }
}

// Limits moved from LocalHosting.cs (A5).
public static class Limits {
    public static readonly TimeSpan Status = TimeSpan.FromSeconds(30);
    public static readonly TimeSpan Heal = TimeSpan.FromMinutes(2);
    public static readonly TimeSpan Start = TimeSpan.FromMinutes(10);
    public static readonly TimeSpan Long = TimeSpan.FromMinutes(30);
    public static TimeSpan For(string action) => action switch {
        "status" or "diagnose" or "stuck" => Status,
        "heal" or "unlock" or "force-unlock" or "abort-stale" or "stop" or "kill" => Heal,
        "start" or "restart" or "force-restart" => Start,
        _ => Long,
    };
}
