namespace Civ13.Launcher;

// Candidates are configuration, not an assertion that a game is running.
public sealed record GameTarget(string Provider, int Port) {
    public string Host => ServerCatalog.Host(Provider);
    public string Name => Host + ":" + Port;
    public void Validate() {
        if (!ServerCatalog.Candidates(Provider).Contains(this))
            throw new IOException("Game endpoint is outside the configured candidates.");
    }
}

// Only a valid direct BYOND response constructs selectable status.
public sealed class GameServer {
    public const int FreshSeconds = 60;
    public GameTarget Target { get; }
    public string Provider => Target.Provider;
    public string Host => Target.Host;
    public int Port => Target.Port;
    public string Name => Target.Name;
    public string Engine => "BYOND";
    public int Players { get; }
    public string Map { get; }
    public string Mode { get; }
    public string Epoch { get; }
    public string RoundId { get; }
    public int? RoundDurationSeconds { get; }
    public DateTimeOffset CheckedAt { get; }
    // The world answers launcher presence asks (GamePresence): only then does a join carry a key.
    public bool Presence { get; }
    internal GameServer(GameTarget target, int players, string map, string mode, string epoch,
        string roundId, int? duration, DateTimeOffset checkedAt, bool presence = false) {
        Target = target; Players = players; Map = map; Mode = mode; Epoch = epoch;
        RoundId = roundId; RoundDurationSeconds = duration; CheckedAt = checkedAt; Presence = presence;
    }
    public void Validate(DateTimeOffset now) {
        Target.Validate();
        if (now < CheckedAt || now - CheckedAt > TimeSpan.FromSeconds(FreshSeconds))
            throw new IOException("Game status expired. Refresh and choose again.");
    }
    internal bool Matches(GameServer current, bool allowSameRoundModeChange = false) {
        if (Target != current.Target || (Map.Length > 0 && Map != current.Map) ||
                (RoundId.Length > 0 && RoundId != current.RoundId)) return false;
        if (Mode.Length == 0 || Mode == current.Mode) return true;

        // Persistence settings can change the mode label within a running round.
        // Require an established map and Civ13 round ID before accepting the new label.
        return allowSameRoundModeChange && current.Mode.Length > 0 && Map.Length > 0 && Map != "Loading..." &&
            RoundId.Length == 8 && RoundId[3] == '-' &&
            RoundId.Where((_, index) => index != 3).All(char.IsAsciiLetterOrDigit);
    }
}

// Bind the status, literal and configured port to one successful probe.
public sealed class VerifiedGameServer {
    public GameServer Status { get; }
    internal PublicEndpoint Endpoint { get; }
    internal RecentGameStatus? Recent { get; }
    internal VerifiedGameServer(GameServer status, PublicEndpoint endpoint, RecentGameStatus? recent = null) {
        Status = status; Endpoint = endpoint; Recent = recent;
    }
}

// A process-local response proof cannot be reconstructed from persisted display metadata.
internal sealed class RecentGameStatus(Guid requestId, GameServer status, System.Net.IPAddress address, Func<long> monotonic) {
    internal Guid RequestId { get; } = requestId;
    internal GameServer Status { get; } = status;
    internal System.Net.IPAddress Address { get; } = address;
    private readonly long observedTick = monotonic();
    internal bool IsFresh(DateTimeOffset now) => now >= Status.CheckedAt && now - Status.CheckedAt <= TimeSpan.FromSeconds(GameServer.FreshSeconds) &&
        monotonic() - observedTick is >= 0 and <= GameServer.FreshSeconds * 1000L;
}

public sealed record CachedStatus(GameServer? Server, DateTimeOffset CheckedAt, int AgeSeconds) {
    internal RecentGameStatus? Recent { get; init; }
}
public sealed record DeferredTarget(GameTarget Target, int Seconds, CachedStatus? Cached = null);
// Dormant: instances the host's doorman reports asleep or waking. They were not
// queried directly, so browsing does not wake them.
public sealed record ServerSnapshot(IReadOnlyList<GameServer> Servers, int Unverified, IReadOnlyList<DeferredTarget>? Deferred = null,
    bool PacingPaused = false, IReadOnlyList<DormantServer>? Dormant = null) {
    // An omitted direct answer can be transient. These targets are withheld from the Play list.
    internal IReadOnlyCollection<GameTarget> RoutedTargets { get; init; } = [];
}

public interface IServerDiscovery {
    Task<ServerSnapshot> Fetch(string provider);
    Task<VerifiedGameServer> Recheck(GameServer selected);
    // Read-only host status. It cannot verify a game endpoint or wake an instance.
    Task<string?> CheckGateway(string provider) => Task.FromResult<string?>(null);
    // Thaw a dormant instance through its host, wait until it reports awake, then
    // verify the game port directly exactly as a normal refresh would.
    Task<VerifiedGameServer> WakeAndVerify(DormantServer server, Action<string> progress,
        CancellationToken token = default, Func<Task>? prepareJoin = null) =>
        throw new IOException("This server list cannot wake servers.");
}

public sealed class ServerDiscovery : IServerDiscovery {
    private readonly Func<GameTarget, Task<VerifiedGameServer>> query;
    private readonly Func<string, Task<IReadOnlyDictionary<GameTarget, DormantServer>>>? doorman;
    private readonly Func<GameTarget, Task<string>> wake;
    private readonly Func<TimeSpan, CancellationToken, Task> delay;
    private readonly Func<TimeSpan> elapsed;
    // Production asks each host's doorman first; an injected query alone keeps the direct-only behavior.
    public ServerDiscovery(Func<GameTarget, Task<VerifiedGameServer>>? query = null,
        Func<string, Task<IReadOnlyDictionary<GameTarget, DormantServer>>>? doorman = null,
        Func<GameTarget, Task<string>>? wake = null, Func<TimeSpan, CancellationToken, Task>? delay = null,
        Func<TimeSpan>? elapsed = null) {
        this.query = query ?? (target => ByondStatus.Query(target));
        this.doorman = doorman ?? (query == null ? provider => HostStatus.Query(provider) : null);
        this.wake = wake ?? (target => HostStatus.Wake(target));
        this.delay = delay ?? Task.Delay;
        var started = System.Diagnostics.Stopwatch.StartNew();
        this.elapsed = elapsed ?? (() => started.Elapsed);
    }
    public async Task<ServerSnapshot> Fetch(string provider) {
        // A missing or failing doorman just means every candidate is checked directly.
        IReadOnlyDictionary<GameTarget, DormantServer> hosted = new Dictionary<GameTarget, DormantServer>();
        var unanswered = false;
        if (doorman != null) {
            try { hosted = await doorman(provider); }
            catch (IOException) { unanswered = true; }
        }
        // A routed world is reached through the gate world only: never listed or queried.
        var routed = hosted.Values.Where(server => server.Routed).Select(server => server.Target).ToHashSet();
        // Without the doorman's answer a host with a gate still lists only the gate, so
        // a routed world is never offered while the gate is down (it would send its
        // players back to the gate).
        if (unanswered && ServerCatalog.GatePort(provider) is int gate)
            routed.UnionWith(ServerCatalog.Candidates(provider).Where(target => target.Port != gate));
        var dormant = hosted.Values.Where(server => !server.Routed && server.State is "asleep" or "waking").OrderBy(server => server.Target.Port).ToArray();
        // Exactly two configured endpoints per provider, at most two active sockets.
        var results = await Task.WhenAll(ServerCatalog.Candidates(provider)
            .Where(target => !routed.Contains(target) && !dormant.Any(server => server.Target == target)).Select(async target => {
            try { return (Server: (GameServer?)(await query(target)).Status, Wait: (DeferredTarget?)null, Paused: false); }
            catch (TopicWaitException wait) { return (Server: wait.Cached?.Server, Wait: (DeferredTarget?)new DeferredTarget(target, wait.Seconds, wait.Cached), Paused: false); }
            catch (TopicPacingException) { return (Server: (GameServer?)null, Wait: (DeferredTarget?)null, Paused: true); }
            catch (IOException) { return (Server: (GameServer?)null, Wait: (DeferredTarget?)null, Paused: false); }
        }));
        return new ServerSnapshot(Array.AsReadOnly(results.Select(item => item.Server).OfType<GameServer>().ToArray()),
            results.Count(item => item.Server == null && item.Wait == null && !item.Paused),
            Array.AsReadOnly(results.Select(item => item.Wait).OfType<DeferredTarget>().ToArray()), results.Any(item => item.Paused),
            Array.AsReadOnly(dormant)) { RoutedTargets = routed };
    }
    public async Task<string?> CheckGateway(string provider) {
        if (ServerCatalog.GatePort(provider) is not int port || doorman == null) return null;
        var hosted = await doorman(provider);
        return hosted.TryGetValue(new GameTarget(provider, port), out var gateway) && !gateway.Routed ? gateway.State : null;
    }
    public Task<VerifiedGameServer> Recheck(GameServer selected) => ServerCatalog.NativeEndpoint(selected);
    public async Task<VerifiedGameServer> WakeAndVerify(DormantServer server, Action<string> progress,
        CancellationToken token = default, Func<Task>? prepareJoin = null) {
        server.Target.Validate();
        if (doorman == null) throw new IOException("This server list cannot wake servers.");
        // A host that lost power starts the world from its last save, which takes minutes, not seconds.
        var limit = TimeSpan.FromSeconds(Math.Max(HostStatus.WakeLimit.TotalSeconds, server.WakeEstimateSeconds + 60));
        var verb = server.WakeEstimateSeconds > HostStatus.WakeLimit.TotalSeconds ? "Starting" : "Waking";
        progress($"{verb} {server.Name}...");
        var started = elapsed();
        var state = await wake(server.Target);
        while (state != "awake") {
            if (state == "stopped") throw new IOException(server.Name + " is not running. Refresh later.");
            var waited = elapsed() - started;
            if (waited > limit) throw new IOException(server.Name + " did not wake in time. Refresh and try again.");
            progress($"{verb} {server.Name}... {(int)waited.TotalSeconds}s of about {server.WakeEstimateSeconds}s");
            await delay(HostStatus.PollInterval, token);
            var current = await doorman(server.Provider);
            state = current.TryGetValue(server.Target, out var latest) ? latest.State : "stopped";
        }
        // Optional sign-in can take longer than a fresh endpoint proof lasts.
        // Do it after the world wakes (tickets expire too), but before the proof.
        if (prepareJoin != null) {
            progress($"Preparing sign-in for {server.Name}...");
            await prepareJoin();
        }
        progress($"Verifying {server.Name}...");
        return await query(server.Target);
    }
}
