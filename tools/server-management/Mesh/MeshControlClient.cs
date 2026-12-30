using System.Text.Json.Nodes;
using System.Text.RegularExpressions;

namespace Civ13.ServerManagement.Mesh;

public sealed record MeshControlResult<T>(bool Ok, T? Value, string? Error, JsonObject Raw) {
    public static MeshControlResult<T> Success(T value, JsonObject raw) => new(true, value, null, raw);
    public static MeshControlResult<T> Fail(string error, JsonObject raw) => new(false, default, error, raw);
}

public sealed record MeshPeerSummary(
    string PeerId,
    string? Label,
    bool Connected,
    IReadOnlyList<string> Scopes,
    long? LastSeenUnix);

public sealed record MeshPairOffer(
    string Token,
    long? ExpiresUnix,
    IReadOnlyList<string> Scopes,
    string? Address);

public sealed record MeshTunnelStatus(
    string Purpose,
    string RegionId,
    string PeerId,
    int LocalPort,
    int RemotePort,
    bool Active,
    string? Error);

public sealed record MeshPanelRegionSummary(
    string Id,
    string? Name,
    string Run,
    int? Players,
    bool Mainland,
    string? Host,
    string? LastSave,
    string? Build,
    int ProblemsCount);

public sealed record MeshPanelSnapshot(
    string Schema,
    string? HostId,
    string PeerId,
    IReadOnlyList<MeshPanelRegionSummary> Regions,
    MeshHostMetrics? HostMetrics,
    bool WanReady,
    int TunnelsActive,
    string Provenance);

public sealed record MeshPanelActionResult(
    string Action,
    string RegionId,
    bool Queued,
    string? RequestId);

public sealed record MeshStorageSyncResult(
    string Scope,
    string Direction,
    bool Ready,
    string? CheckpointId,
    int FilesCount,
    long TotalBytes,
    long BytesTransferred,
    long DedupedBytes,
    string? MissingMarker,
    string Provenance);

public sealed record MeshDelegationResult(
    string Op,
    JsonObject Header,
    byte[] Payload,
    string? PeerId,
    bool NoCapablePeer,
    string Provenance);

public sealed record MeshBuildDelegateResult(
    string JobId,
    string Project,
    string Target,
    string Status,
    string ArtifactsScope,
    string Provenance);

public sealed record MeshBuildJobStatus(
    string JobId,
    string Project,
    string Target,
    string State,
    string ArtifactsScope,
    long? UpdatedAtUnix,
    string? ErrorSummary,
    string Provenance);

public sealed record MeshBuildJobLogs(
    string JobId,
    string State,
    IReadOnlyList<string> Lines,
    bool Truncated);

public sealed record MeshBuildJobCancelResult(
    string JobId,
    string State,
    bool Canceled);

// Typed client over IMeshClient for B2/B4 rigmesh node control operations (design sec. 2.1).
public sealed class MeshControlClient(IMeshClient client) {
    public static readonly HashSet<string> AllowedTunnelPurposes = new(StringComparer.Ordinal) { "game", "transfer", "doorman", "relay_control" };
    public static readonly HashSet<string> AllowedPanelActions = new(StringComparer.Ordinal) { "start", "stop", "restart", "wake" };
    public static readonly HashSet<string> AllowedStorageScopes = new(StringComparer.Ordinal) { "records", "front_door", "savestream", "builds" };
    public static readonly HashSet<string> AllowedStorageDirections = new(StringComparer.Ordinal) { "plan", "push", "pull" };
    public static readonly HashSet<string> AllowedDelegatedOps = new(StringComparer.Ordinal) { "ai.translate", "edge.translate", "render.view", "audio.tts_synthesize" };
    public static readonly HashSet<string> AllowedBuildJobStates = new(StringComparer.Ordinal) { "queued", "running", "succeeded", "failed", "canceled", "timed_out" };
    private static readonly HashSet<string> ForbiddenDelegateArgKeys = new(StringComparer.OrdinalIgnoreCase) {
        "command", "cmd", "shell", "argv", "script", "flags", "path", "cwd", "env",
    };
    private static readonly byte[] PngSignature = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A];
    public const int MaxDelegatedFeatures = 16;
    public const int MaxBuildLogLines = 200;
    public const int MaxTranslateTextChars = 2000;
    public const int MaxRenderDumpBytes = 8 * 1024 * 1024;
    public const int MaxRenderPngBytes = 16 * 1024 * 1024;
    public static readonly TimeSpan DefaultTranslateTimeout = TimeSpan.FromSeconds(5);
    public static readonly TimeSpan DefaultRenderTimeout = TimeSpan.FromSeconds(15);
    public static readonly TimeSpan DefaultBuildTimeout = TimeSpan.FromSeconds(30);
    public static readonly Regex PanelRegionId = new("^[A-Za-z0-9._-]{1,64}$", RegexOptions.CultureInvariant);
    public static readonly Regex BuildId = new("^[A-Za-z0-9._-]{1,64}$", RegexOptions.CultureInvariant);
    public static readonly Regex FeatureToken = new("^[A-Za-z0-9._-]{1,64}$", RegexOptions.CultureInvariant);
    public static readonly Regex LangTag = new("^[A-Za-z]{2,8}(?:-[A-Za-z0-9]{2,8})?$", RegexOptions.CultureInvariant);
    public static readonly Regex MarkerName = new("^[A-Za-z0-9._-]{1,128}$", RegexOptions.CultureInvariant);

    public static bool HasPngSignature(ReadOnlySpan<byte> bytes) =>
        bytes.Length >= PngSignature.Length && bytes[..PngSignature.Length].SequenceEqual(PngSignature);

    public async Task<MeshControlResult<JsonObject>> Hello(CancellationToken ct = default) {
        var reply = await client.Request("bsm.hello", ct: ct);
        return reply.Ok
            ? MeshControlResult<JsonObject>.Success(reply.Header, reply.Header)
            : MeshControlResult<JsonObject>.Fail(reply.Error ?? "bsm.hello failed", reply.Header);
    }

    public async Task<MeshControlResult<JsonObject>> Doctor(CancellationToken ct = default) {
        var reply = await client.Request("doctor", ct: ct);
        return reply.Ok
            ? MeshControlResult<JsonObject>.Success(reply.Header, reply.Header)
            : MeshControlResult<JsonObject>.Fail(reply.Error ?? "doctor failed", reply.Header);
    }

    public async Task<MeshControlResult<IReadOnlyList<MeshPeerSummary>>> Peers(CancellationToken ct = default) {
        var reply = await client.Request("bsm.peers", ct: ct);
        if (!reply.Ok) return MeshControlResult<IReadOnlyList<MeshPeerSummary>>.Fail(reply.Error ?? "bsm.peers failed", reply.Header);
        var list = new List<MeshPeerSummary>();
        if (reply.Header["peers"] is JsonArray arr) {
            foreach (var item in arr.OfType<JsonObject>()) {
                var peerId = Str(item, "peer_id") ?? Str(item, "id");
                if (string.IsNullOrEmpty(peerId)) continue;
                var label = Str(item, "label") ?? Str(item, "name");
                var connected = Bool(item, "connected");
                var scopes = ReadScopes(item["scopes"]);
                var lastSeen = Long(item, "last_seen_unix") ?? Long(item, "last_seen");
                list.Add(new MeshPeerSummary(peerId, label, connected, scopes, lastSeen));
            }
        }
        return MeshControlResult<IReadOnlyList<MeshPeerSummary>>.Success(list, reply.Header);
    }

    public async Task<MeshControlResult<MeshHostMetrics>> Metrics(string? peerId = null, CancellationToken ct = default) {
        JsonObject? fields = null;
        if (peerId != null) {
            if (string.IsNullOrEmpty(peerId) || !MeshActionPolicy.PeerId.IsMatch(peerId))
                throw new ArgumentException("Invalid peer id.", nameof(peerId));
            fields = new JsonObject { ["peer"] = peerId };
        }
        var reply = await client.Request("bsm.metrics", fields, ct: ct);
        if (!reply.Ok)
            return MeshControlResult<MeshHostMetrics>.Fail(reply.Error ?? "bsm.metrics failed", reply.Header);
        return MeshControlResult<MeshHostMetrics>.Success(ParseHostMetrics(reply.Header, peerId), reply.Header);
    }

    public static MeshHostMetrics ParseHostMetrics(JsonObject obj, string? fallbackHostId = null) {
        var rawHostId = Str(obj, "host_id");
        var hostId = !string.IsNullOrWhiteSpace(rawHostId)
            ? rawHostId
            : !string.IsNullOrWhiteSpace(fallbackHostId)
                ? fallbackHostId
                : Str(obj, "peer_id") ?? "";
        var online = Bool(obj, "online");
        var isPrimary = Bool(obj, "is_primary");
        var hasRelay = Bool(obj, "has_relay");
        // Do not substitute logical_cores for free_cores: missing headroom must stay null so placement stays unknown.
        var freeCores = NonNegativeDouble(obj, "free_cores");
        var cpuUtilizationPct = BoundedDouble(obj, "cpu_utilization_pct", 0.0, 100.0);
        var thermalCelsius = BoundedDouble(obj, "thermal_celsius", -50.0, 200.0);
        var batteryPct = BoundedInt(obj, "battery_pct", 0, 100);
        var freeMemoryMb = NonNegativeDouble(obj, "free_memory_mb");
        var freeDiskMb = NonNegativeDouble(obj, "free_disk_mb");
        var usedPorts = ReadPorts(obj["used_ports"]);
        return new MeshHostMetrics(
            hostId,
            online,
            isPrimary,
            hasRelay,
            freeCores,
            freeMemoryMb,
            freeDiskMb,
            usedPorts,
            cpuUtilizationPct,
            thermalCelsius,
            batteryPct);
    }

    public async Task<MeshControlResult<MeshPanelSnapshot>> PanelSnapshot(string? peerId = null, CancellationToken ct = default) {
        JsonObject? fields = null;
        if (peerId != null) {
            if (string.IsNullOrEmpty(peerId) || !MeshActionPolicy.PeerId.IsMatch(peerId))
                throw new ArgumentException("Invalid peer id.", nameof(peerId));
            fields = new JsonObject { ["peer"] = peerId };
        }
        var reply = await client.Request("bsm.panel.snapshot", fields, ct: ct);
        if (!reply.Ok)
            return MeshControlResult<MeshPanelSnapshot>.Fail(reply.Error ?? "bsm.panel.snapshot failed", reply.Header);
        return MeshControlResult<MeshPanelSnapshot>.Success(ParsePanelSnapshot(reply.Header), reply.Header);
    }

    public async Task<MeshControlResult<MeshPanelSnapshot>> PushPanelSnapshot(
        IReadOnlyList<MeshPanelRegionSummary> regions,
        CancellationToken ct = default) {
        var arr = new JsonArray();
        foreach (var region in regions) {
            if (string.IsNullOrEmpty(region.Id) || region.Id.Contains("..", StringComparison.Ordinal) || !PanelRegionId.IsMatch(region.Id))
                throw new ArgumentException("Invalid region id: " + region.Id, nameof(regions));
            var obj = new JsonObject {
                ["id"] = region.Id,
                ["run"] = region.Run,
                ["mainland"] = region.Mainland,
                ["problems_count"] = Math.Max(0, region.ProblemsCount),
            };
            if (!string.IsNullOrWhiteSpace(region.Name)) obj["name"] = region.Name;
            if (region.Players is { } p && p >= 0) obj["players"] = p;
            else obj["players"] = null;
            if (!string.IsNullOrWhiteSpace(region.Host)) obj["host"] = region.Host;
            if (!string.IsNullOrWhiteSpace(region.LastSave)) obj["last_save"] = region.LastSave;
            if (!string.IsNullOrWhiteSpace(region.Build)) obj["build"] = region.Build;
            arr.Add(obj);
        }
        var reply = await client.Request("bsm.panel.snapshot", new JsonObject { ["regions"] = arr }, ct: ct);
        if (!reply.Ok)
            return MeshControlResult<MeshPanelSnapshot>.Fail(reply.Error ?? "bsm.panel.snapshot failed", reply.Header);
        return MeshControlResult<MeshPanelSnapshot>.Success(ParsePanelSnapshot(reply.Header), reply.Header);
    }

    public static MeshPanelSnapshot ParsePanelSnapshot(JsonObject obj) {
        var schema = Str(obj, "schema") ?? "";
        var hostId = Str(obj, "host_id");
        var peerId = Str(obj, "peer_id") ?? "";
        var wanReady = Bool(obj, "wan_ready");
        var tunnelsActive = Math.Max(0, NonNegativeInt(obj, "tunnels_active") ?? 0);
        var provenance = Str(obj, "provenance") ?? "untested";
        var metrics = obj["host_metrics"] is JsonObject hm ? ParseHostMetrics(hm, hostId) : null;
        var regions = new List<MeshPanelRegionSummary>();
        if (obj["regions"] is JsonArray arr) {
            foreach (var item in arr.OfType<JsonObject>()) {
                var id = Str(item, "id") ?? Str(item, "region_id");
                if (string.IsNullOrEmpty(id)) continue;
                regions.Add(new MeshPanelRegionSummary(
                    Id: id,
                    Name: Str(item, "name"),
                    Run: Str(item, "run") ?? "unknown",
                    Players: NonNegativeInt(item, "players"),
                    Mainland: Bool(item, "mainland"),
                    Host: Str(item, "host"),
                    LastSave: Str(item, "last_save"),
                    Build: Str(item, "build"),
                    ProblemsCount: Math.Max(0, NonNegativeInt(item, "problems_count") ?? 0)));
            }
        }
        return new MeshPanelSnapshot(schema, hostId, peerId, regions, metrics, wanReady, tunnelsActive, provenance);
    }

    public async Task<MeshControlResult<MeshPanelActionResult>> PanelAction(
        string regionId,
        string action,
        string? peerId = null,
        CancellationToken ct = default) {
        if (string.IsNullOrEmpty(regionId) || regionId.Contains("..", StringComparison.Ordinal) || !PanelRegionId.IsMatch(regionId))
            throw new ArgumentException("Invalid region id.", nameof(regionId));
        if (string.IsNullOrEmpty(action) || !AllowedPanelActions.Contains(action))
            throw new ArgumentException("Unsupported panel action: " + action, nameof(action));
        var fields = new JsonObject {
            ["region_id"] = regionId,
            ["action"] = action,
        };
        if (peerId != null) {
            if (string.IsNullOrEmpty(peerId) || !MeshActionPolicy.PeerId.IsMatch(peerId))
                throw new ArgumentException("Invalid peer id.", nameof(peerId));
            fields["peer"] = peerId;
        }
        var reply = await client.Request("bsm.panel.action", fields, ct: ct);
        if (!reply.Ok)
            return MeshControlResult<MeshPanelActionResult>.Fail(reply.Error ?? "bsm.panel.action failed", reply.Header);
        return MeshControlResult<MeshPanelActionResult>.Success(new MeshPanelActionResult(
            Action: Str(reply.Header, "action") ?? action,
            RegionId: Str(reply.Header, "region_id") ?? regionId,
            Queued: Bool(reply.Header, "queued"),
            RequestId: Str(reply.Header, "request_id")), reply.Header);
    }

    public async Task<MeshControlResult<MeshStorageSyncResult>> StorageSync(
        string scope,
        string direction,
        string? requiredMarker = null,
        string? targetPeer = null,
        string? relPath = null,
        string? checkpointId = null,
        CancellationToken ct = default) {
        if (string.IsNullOrEmpty(scope) || !AllowedStorageScopes.Contains(scope))
            throw new ArgumentException("Unsupported storage scope: " + scope, nameof(scope));
        if (string.IsNullOrEmpty(direction) || !AllowedStorageDirections.Contains(direction))
            throw new ArgumentException("Unsupported storage direction: " + direction, nameof(direction));
        var fields = new JsonObject {
            ["scope"] = scope,
            ["direction"] = direction,
        };
        if (requiredMarker != null) {
            if (requiredMarker.Length == 0 || requiredMarker.Contains("..", StringComparison.Ordinal) || !MarkerName.IsMatch(requiredMarker))
                throw new ArgumentException("Invalid required marker name.", nameof(requiredMarker));
            fields["required_marker"] = requiredMarker;
        }
        if (targetPeer != null) {
            if (string.IsNullOrEmpty(targetPeer) || !MeshActionPolicy.PeerId.IsMatch(targetPeer))
                throw new ArgumentException("Invalid target peer id.", nameof(targetPeer));
            fields["target_peer"] = targetPeer;
        }
        if (relPath != null) {
            ValidateRelativePath(relPath, nameof(relPath));
            if (relPath.Length > 0) fields["rel_path"] = relPath;
        }
        if (checkpointId != null) {
            if (checkpointId.Length == 0 || checkpointId.Contains("..", StringComparison.Ordinal) || !MeshActionPolicy.RequestId.IsMatch(checkpointId))
                throw new ArgumentException("Invalid checkpoint id.", nameof(checkpointId));
            fields["checkpoint_id"] = checkpointId;
        }
        var reply = await client.Request("bsm.storage.sync", fields, ct: ct);
        if (!reply.Ok) {
            if (reply.Header.ContainsKey("ready") && Str(reply.Header, "missing_marker") is { Length: > 0 } marker) {
                var gated = ParseStorageSync(reply.Header, scope, direction);
                return new MeshControlResult<MeshStorageSyncResult>(false, gated, reply.Error ?? "missing required marker: " + marker, reply.Header);
            }
            return MeshControlResult<MeshStorageSyncResult>.Fail(reply.Error ?? "bsm.storage.sync failed", reply.Header);
        }
        return MeshControlResult<MeshStorageSyncResult>.Success(ParseStorageSync(reply.Header, scope, direction), reply.Header);
    }

    public static MeshStorageSyncResult ParseStorageSync(JsonObject obj, string fallbackScope = "", string fallbackDirection = "") =>
        new(
            Scope: Str(obj, "scope") ?? fallbackScope,
            Direction: Str(obj, "direction") ?? fallbackDirection,
            Ready: Bool(obj, "ready"),
            CheckpointId: Str(obj, "checkpoint_id"),
            FilesCount: NonNegativeInt(obj, "files_count") ?? 0,
            TotalBytes: NonNegativeLong(obj, "total_bytes") ?? 0,
            BytesTransferred: NonNegativeLong(obj, "bytes_transferred") ?? 0,
            DedupedBytes: NonNegativeLong(obj, "deduped_bytes") ?? 0,
            MissingMarker: Str(obj, "missing_marker"),
            Provenance: Str(obj, "provenance") ?? "untested");

    public Task<MeshControlResult<MeshDelegationResult>> DelegateOp(
        string op,
        JsonObject args,
        IReadOnlyList<string>? requiredFeatures = null,
        string? peerId = null,
        TimeSpan? timeout = null,
        CancellationToken ct = default) =>
        DelegateOpWithPayload(op, args, requiredFeatures, peerId, timeout, payload: null, ct);

    private async Task<MeshControlResult<MeshDelegationResult>> DelegateOpWithPayload(
        string op,
        JsonObject args,
        IReadOnlyList<string>? requiredFeatures,
        string? peerId,
        TimeSpan? timeout,
        byte[]? payload,
        CancellationToken ct) {
        if (string.IsNullOrEmpty(op) || !AllowedDelegatedOps.Contains(op))
            throw new ArgumentException("Unsupported delegated op: " + op, nameof(op));
        ArgumentNullException.ThrowIfNull(args);
        foreach (var (key, _) in args) {
            if (ForbiddenDelegateArgKeys.Contains(key))
                throw new ArgumentException("Forbidden key in delegated args: " + key, nameof(args));
        }
        var fields = new JsonObject {
            ["target_op"] = op,
            ["args"] = args.DeepClone(),
        };
        if (requiredFeatures != null && requiredFeatures.Count > 0) {
            if (requiredFeatures.Count > MaxDelegatedFeatures)
                throw new ArgumentException($"Too many required features (max {MaxDelegatedFeatures}).", nameof(requiredFeatures));
            var featArr = new JsonArray();
            var seen = new HashSet<string>(StringComparer.Ordinal);
            foreach (var raw in requiredFeatures) {
                if (string.IsNullOrEmpty(raw) || raw.Contains("..", StringComparison.Ordinal) || !FeatureToken.IsMatch(raw))
                    throw new ArgumentException("Invalid required feature token: " + raw, nameof(requiredFeatures));
                if (seen.Add(raw)) featArr.Add(raw);
            }
            fields["required_features"] = featArr;
        }
        if (peerId != null) {
            if (string.IsNullOrEmpty(peerId) || peerId.Contains("..", StringComparison.Ordinal) || !MeshActionPolicy.PeerId.IsMatch(peerId))
                throw new ArgumentException("Invalid peer id.", nameof(peerId));
            fields["peer"] = peerId;
        }
        var effectiveTimeout = timeout ?? DefaultRenderTimeout;
        if (effectiveTimeout <= TimeSpan.Zero)
            throw new ArgumentOutOfRangeException(nameof(timeout), "Delegation timeout must be positive.");
        var timeoutMs = (int)Math.Clamp(effectiveTimeout.TotalMilliseconds, 1000, 300_000);
        fields["timeout_ms"] = timeoutMs;

        using var budget = CancellationTokenSource.CreateLinkedTokenSource(ct);
        budget.CancelAfter(effectiveTimeout);
        MeshReply reply;
        try {
            reply = await client.Request("bsm.delegate", fields, payload, budget.Token).WaitAsync(budget.Token);
        } catch (OperationCanceledException) when (!ct.IsCancellationRequested) {
            return MeshControlResult<MeshDelegationResult>.Fail($"{op} timed out", new JsonObject { ["timed_out"] = true });
        } catch (TimeoutException) when (!ct.IsCancellationRequested) {
            return MeshControlResult<MeshDelegationResult>.Fail($"{op} timed out", new JsonObject { ["timed_out"] = true });
        }
        var result = new MeshDelegationResult(
            Op: op,
            Header: reply.Header,
            Payload: reply.Payload,
            PeerId: Str(reply.Header, "peer_id") ?? peerId,
            NoCapablePeer: Bool(reply.Header, "no_capable_peer"),
            Provenance: Str(reply.Header, "provenance") ?? "untested");
        if (!reply.Ok)
            return new MeshControlResult<MeshDelegationResult>(false, result, reply.Error ?? op + " failed", reply.Header);
        return MeshControlResult<MeshDelegationResult>.Success(result, reply.Header);
    }

    public async Task<MeshControlResult<string>> TranslateViaMesh(
        string text,
        string sourceLang,
        string targetLang,
        CancellationToken ct = default) {
        if (string.IsNullOrWhiteSpace(text))
            throw new ArgumentException("Translation text must be non-empty.", nameof(text));
        if (text.Length > MaxTranslateTextChars)
            throw new ArgumentException($"Translation text exceeds {MaxTranslateTextChars} characters.", nameof(text));
        var cleanSource = string.Equals(sourceLang, "auto", StringComparison.OrdinalIgnoreCase) ? "auto" : sourceLang;
        if (cleanSource != "auto" && (string.IsNullOrEmpty(cleanSource) || !LangTag.IsMatch(cleanSource)))
            throw new ArgumentException("Invalid source language tag.", nameof(sourceLang));
        if (string.IsNullOrEmpty(targetLang) || !LangTag.IsMatch(targetLang))
            throw new ArgumentException("Invalid target language tag.", nameof(targetLang));

        using var budget = CancellationTokenSource.CreateLinkedTokenSource(ct);
        budget.CancelAfter(DefaultTranslateTimeout);
        var args = new JsonObject {
            ["text"] = text,
            ["source_lang"] = cleanSource,
            ["target_lang"] = targetLang,
        };
        var candidates = new (string Op, string[] Features)[] {
            ("ai.translate", ["ai_router"]),
            ("ai.translate", ["ollama"]),
            ("edge.translate", ["edge_translator"]),
        };
        MeshControlResult<MeshDelegationResult>? lastFailure = null;
        foreach (var (op, features) in candidates) {
            if (budget.IsCancellationRequested) break;
            try {
                var attempt = await DelegateOp(op, args, features, peerId: null, timeout: DefaultTranslateTimeout, budget.Token);
                if (attempt.Ok && attempt.Value != null) {
                    var translated = Str(attempt.Value.Header, "text") ?? Str(attempt.Value.Header, "translation");
                    if (!string.IsNullOrWhiteSpace(translated) && translated.Length <= MaxTranslateTextChars * 4)
                        return MeshControlResult<string>.Success(translated, attempt.Raw);
                    lastFailure = MeshControlResult<MeshDelegationResult>.Fail(op + " reply missing valid translation text", attempt.Raw);
                    continue;
                }
                lastFailure = attempt;
            } catch (OperationCanceledException) when (ct.IsCancellationRequested) {
                throw;
            } catch (OperationCanceledException) {
                break;
            } catch (Exception e) {
                lastFailure = MeshControlResult<MeshDelegationResult>.Fail(e.Message, new JsonObject());
            }
        }
        return MeshControlResult<string>.Fail(
            lastFailure?.Error ?? "translation via mesh timed out or no capable peer available",
            lastFailure?.Raw ?? new JsonObject { ["no_capable_peer"] = true });
    }

    public async Task<MeshControlResult<byte[]>> RenderViewViaMesh(byte[] dump, CancellationToken ct = default) {
        ArgumentNullException.ThrowIfNull(dump);
        if (dump.Length == 0 || dump.Length > MaxRenderDumpBytes)
            throw new ArgumentException($"View dump must be 1 byte to {MaxRenderDumpBytes} bytes.", nameof(dump));

        var reply = await DelegateOpWithPayload(
            "render.view",
            new JsonObject { ["format"] = "png" },
            ["node22_devtools"],
            peerId: null,
            timeout: DefaultRenderTimeout,
            payload: dump,
            ct: ct);
        if (!reply.Ok || reply.Value == null)
            return MeshControlResult<byte[]>.Fail(reply.Error ?? "render.view failed", reply.Raw);
        var png = reply.Value.Payload;
        if (png.Length > MaxRenderPngBytes || !HasPngSignature(png))
            return MeshControlResult<byte[]>.Fail("render.view reply did not contain a valid PNG image", reply.Raw);
        return MeshControlResult<byte[]>.Success(png, reply.Raw);
    }

    public async Task<MeshControlResult<MeshBuildDelegateResult>> DelegateBuild(
        string project,
        string target,
        string? peerId = null,
        CancellationToken ct = default) {
        if (string.IsNullOrEmpty(project) || project.Contains("..", StringComparison.Ordinal) || !BuildId.IsMatch(project))
            throw new ArgumentException("Invalid build project.", nameof(project));
        if (string.IsNullOrEmpty(target) || target.Contains("..", StringComparison.Ordinal) || !BuildId.IsMatch(target))
            throw new ArgumentException("Invalid build target.", nameof(target));
        var fields = new JsonObject {
            ["project"] = project,
            ["target"] = target,
            ["artifacts_scope"] = "builds",
            ["timeout_ms"] = (int)DefaultBuildTimeout.TotalMilliseconds,
        };
        if (peerId != null) {
            if (string.IsNullOrEmpty(peerId) || peerId.Contains("..", StringComparison.Ordinal) || !MeshActionPolicy.PeerId.IsMatch(peerId))
                throw new ArgumentException("Invalid peer id.", nameof(peerId));
            fields["peer"] = peerId;
        }
        using var budget = CancellationTokenSource.CreateLinkedTokenSource(ct);
        budget.CancelAfter(DefaultBuildTimeout);
        MeshReply reply;
        try {
            reply = await client.Request("bsm.build.delegate", fields, ct: budget.Token).WaitAsync(budget.Token);
        } catch (OperationCanceledException) when (!ct.IsCancellationRequested) {
            return MeshControlResult<MeshBuildDelegateResult>.Fail("bsm.build.delegate timed out", new JsonObject { ["timed_out"] = true });
        } catch (TimeoutException) when (!ct.IsCancellationRequested) {
            return MeshControlResult<MeshBuildDelegateResult>.Fail("bsm.build.delegate timed out", new JsonObject { ["timed_out"] = true });
        }
        if (!reply.Ok)
            return MeshControlResult<MeshBuildDelegateResult>.Fail(reply.Error ?? "bsm.build.delegate failed", reply.Header);
        var artifactsScope = Str(reply.Header, "artifacts_scope") ?? "";
        if (artifactsScope != "builds")
            return MeshControlResult<MeshBuildDelegateResult>.Fail("bsm.build.delegate returned unexpected artifacts_scope", reply.Header);
        var status = Str(reply.Header, "status") ?? "";
        if (status is not ("queued" or "completed"))
            return MeshControlResult<MeshBuildDelegateResult>.Fail("bsm.build.delegate returned invalid status", reply.Header);
        var jobId = Str(reply.Header, "job_id") ?? "";
        if (string.IsNullOrEmpty(jobId))
            return MeshControlResult<MeshBuildDelegateResult>.Fail("bsm.build.delegate reply missing job_id", reply.Header);
        return MeshControlResult<MeshBuildDelegateResult>.Success(
            new MeshBuildDelegateResult(
                JobId: jobId,
                Project: Str(reply.Header, "project") ?? project,
                Target: Str(reply.Header, "target") ?? target,
                Status: status,
                ArtifactsScope: artifactsScope,
                Provenance: Str(reply.Header, "provenance") ?? "untested"),
            reply.Header);
    }

    public async Task<MeshControlResult<MeshBuildJobStatus>> BuildStatus(
        string jobId,
        string? peerId = null,
        CancellationToken ct = default) {
        ValidateJobId(jobId, nameof(jobId));
        ValidateOptionalPeerId(peerId, nameof(peerId));
        var fields = new JsonObject { ["job_id"] = jobId };
        if (peerId != null) fields["peer"] = peerId;
        var reply = await client.Request("bsm.build.status", fields, ct: ct);
        if (!reply.Ok)
            return MeshControlResult<MeshBuildJobStatus>.Fail(reply.Error ?? "bsm.build.status failed", reply.Header);
        var artifactsScope = Str(reply.Header, "artifacts_scope") ?? "";
        if (artifactsScope != "builds")
            return MeshControlResult<MeshBuildJobStatus>.Fail("bsm.build.status returned unexpected artifacts_scope", reply.Header);
        var state = Str(reply.Header, "state") ?? "";
        if (!AllowedBuildJobStates.Contains(state))
            return MeshControlResult<MeshBuildJobStatus>.Fail("bsm.build.status returned invalid state", reply.Header);
        return MeshControlResult<MeshBuildJobStatus>.Success(
            new MeshBuildJobStatus(
                JobId: Str(reply.Header, "job_id") ?? jobId,
                Project: Str(reply.Header, "project") ?? "",
                Target: Str(reply.Header, "target") ?? "",
                State: state,
                ArtifactsScope: artifactsScope,
                UpdatedAtUnix: NonNegativeLong(reply.Header, "updated_at_unix"),
                ErrorSummary: Str(reply.Header, "error_summary"),
                Provenance: Str(reply.Header, "provenance") ?? "untested"),
            reply.Header);
    }

    public async Task<MeshControlResult<MeshBuildJobLogs>> BuildLogs(
        string jobId,
        int limit = 50,
        string? peerId = null,
        CancellationToken ct = default) {
        ValidateJobId(jobId, nameof(jobId));
        ValidateOptionalPeerId(peerId, nameof(peerId));
        var clampedLimit = Math.Clamp(limit, 1, MaxBuildLogLines);
        var fields = new JsonObject {
            ["job_id"] = jobId,
            ["limit"] = clampedLimit,
        };
        if (peerId != null) fields["peer"] = peerId;
        var reply = await client.Request("bsm.build.logs", fields, ct: ct);
        if (!reply.Ok)
            return MeshControlResult<MeshBuildJobLogs>.Fail(reply.Error ?? "bsm.build.logs failed", reply.Header);
        var state = Str(reply.Header, "state") ?? "";
        if (!AllowedBuildJobStates.Contains(state))
            return MeshControlResult<MeshBuildJobLogs>.Fail("bsm.build.logs returned invalid state", reply.Header);
        var lines = new List<string>();
        if (reply.Header["lines"] is JsonArray arr) {
            foreach (var item in arr) {
                if (item is JsonValue v && v.TryGetValue<string>(out var line))
                    lines.Add(line);
            }
        }
        return MeshControlResult<MeshBuildJobLogs>.Success(
            new MeshBuildJobLogs(
                JobId: Str(reply.Header, "job_id") ?? jobId,
                State: state,
                Lines: lines,
                Truncated: Bool(reply.Header, "truncated")),
            reply.Header);
    }

    public async Task<MeshControlResult<MeshBuildJobCancelResult>> BuildCancel(
        string jobId,
        string? peerId = null,
        CancellationToken ct = default) {
        ValidateJobId(jobId, nameof(jobId));
        ValidateOptionalPeerId(peerId, nameof(peerId));
        var fields = new JsonObject { ["job_id"] = jobId };
        if (peerId != null) fields["peer"] = peerId;
        var reply = await client.Request("bsm.build.cancel", fields, ct: ct);
        if (!reply.Ok)
            return MeshControlResult<MeshBuildJobCancelResult>.Fail(reply.Error ?? "bsm.build.cancel failed", reply.Header);
        var state = Str(reply.Header, "state") ?? "";
        if (!AllowedBuildJobStates.Contains(state))
            return MeshControlResult<MeshBuildJobCancelResult>.Fail("bsm.build.cancel returned invalid state", reply.Header);
        return MeshControlResult<MeshBuildJobCancelResult>.Success(
            new MeshBuildJobCancelResult(
                JobId: Str(reply.Header, "job_id") ?? jobId,
                State: state,
                Canceled: Bool(reply.Header, "canceled")),
            reply.Header);
    }

    private static void ValidateJobId(string jobId, string paramName) {
        if (string.IsNullOrEmpty(jobId) || jobId == "." || jobId.Contains("..", StringComparison.Ordinal) || !BuildId.IsMatch(jobId))
            throw new ArgumentException("Invalid job id.", paramName);
    }

    private static void ValidateOptionalPeerId(string? peerId, string paramName) {
        if (peerId != null && (string.IsNullOrEmpty(peerId) || peerId.Contains("..", StringComparison.Ordinal) || !MeshActionPolicy.PeerId.IsMatch(peerId)))
            throw new ArgumentException("Invalid peer id.", paramName);
    }

    private static void ValidateRelativePath(string relPath, string paramName) {
        if (relPath.Length == 0) return;
        if (relPath.IndexOfAny(['\0', '\r', '\n', '\\']) >= 0)
            throw new ArgumentException("Relative storage path must be a POSIX path without control chars or backslashes.", paramName);
        if (relPath.StartsWith('/') || (relPath.Length >= 2 && char.IsAsciiLetter(relPath[0]) && relPath[1] == ':'))
            throw new ArgumentException("Relative storage path must not be absolute.", paramName);
        foreach (var segment in relPath.Split('/')) {
            if (segment == "..")
                throw new ArgumentException("Relative storage path must not contain parent traversal.", paramName);
        }
    }

    private static int? NonNegativeInt(JsonObject obj, string name) {
        var val = NonNegativeLong(obj, name);
        return val is >= 0 and <= int.MaxValue ? (int)val.Value : null;
    }

    private static long? NonNegativeLong(JsonObject obj, string name) {
        if (obj[name] is not JsonValue v) return null;
        if (v.TryGetValue<long>(out var l)) return l >= 0 ? l : null;
        if (v.TryGetValue<int>(out var i)) return i >= 0 ? i : null;
        return null;
    }

    public async Task<MeshControlResult<MeshPairOffer>> PairBegin(
        IReadOnlyCollection<string> scopes,
        int ttlSeconds = 300,
        CancellationToken ct = default) {
        var cleanScopes = ValidateScopes(scopes);
        if (ttlSeconds is < 30 or > 3600)
            throw new ArgumentOutOfRangeException(nameof(ttlSeconds), "Pairing TTL must be between 30 and 3600 seconds.");
        var scopeArr = new JsonArray();
        foreach (var s in cleanScopes) scopeArr.Add(s);
        var reply = await client.Request("bsm.pair.begin", new JsonObject {
            ["scopes"] = scopeArr,
            ["ttl_seconds"] = ttlSeconds,
        }, ct: ct);
        if (!reply.Ok) return MeshControlResult<MeshPairOffer>.Fail(reply.Error ?? "bsm.pair.begin failed", reply.Header);
        var token = Str(reply.Header, "pairing_token") ?? Str(reply.Header, "token");
        if (string.IsNullOrWhiteSpace(token))
            return MeshControlResult<MeshPairOffer>.Fail("bsm.pair.begin reply missing token", reply.Header);
        var offeredScopes = reply.Header["scopes"] is JsonArray ? ReadScopes(reply.Header["scopes"]) : cleanScopes;
        return MeshControlResult<MeshPairOffer>.Success(
            new MeshPairOffer(token, Long(reply.Header, "expires_unix"), offeredScopes, Str(reply.Header, "address")),
            reply.Header);
    }

    public static string ValidatePublicKeyB64(string? publicKeyB64, string paramName = "publicKeyB64") {
        if (string.IsNullOrWhiteSpace(publicKeyB64))
            throw new ArgumentException("Ed25519 public key (base64) is required.", paramName);
        var trimmed = publicKeyB64.Trim();
        if (trimmed.Length > 128 || trimmed.Any(c => char.IsWhiteSpace(c) || char.IsControl(c)))
            throw new ArgumentException("Ed25519 public key must be base64 without whitespace.", paramName);
        byte[] raw;
        try { raw = Convert.FromBase64String(trimmed); }
        catch (FormatException e) { throw new ArgumentException("Ed25519 public key must be valid base64.", paramName, e); }
        if (raw.Length != 32)
            throw new ArgumentException("Ed25519 public key must decode to exactly 32 bytes.", paramName);
        return Convert.ToBase64String(raw);
    }

    public async Task<MeshControlResult<JsonObject>> PairAccept(
        string token,
        string? peerAddress,
        IReadOnlyCollection<string> scopes,
        string publicKeyB64,
        CancellationToken ct = default) {
        ValidateToken(token, nameof(token));
        var cleanScopes = ValidateScopes(scopes);
        var cleanPublicKey = ValidatePublicKeyB64(publicKeyB64, nameof(publicKeyB64));
        if (peerAddress != null) {
            if (peerAddress.Length == 0 || peerAddress.Length > 256 || peerAddress.Any(c => char.IsWhiteSpace(c) || char.IsControl(c)))
                throw new ArgumentException("Peer address must be a non-empty host:port without whitespace.", nameof(peerAddress));
        }
        var scopeArr = new JsonArray();
        foreach (var s in cleanScopes) scopeArr.Add(s);
        var fields = new JsonObject {
            ["pairing_token"] = token,
            ["scopes"] = scopeArr,
            ["public_key_b64"] = cleanPublicKey,
        };
        if (peerAddress != null) fields["address"] = peerAddress;
        var reply = await client.Request("bsm.pair.accept", fields, ct: ct);
        return reply.Ok
            ? MeshControlResult<JsonObject>.Success(reply.Header, reply.Header)
            : MeshControlResult<JsonObject>.Fail(reply.Error ?? "bsm.pair.accept failed", reply.Header);
    }

    public async Task<MeshControlResult<JsonObject>> Revoke(string peerId, CancellationToken ct = default) {
        if (string.IsNullOrEmpty(peerId) || !MeshActionPolicy.PeerId.IsMatch(peerId))
            throw new ArgumentException("Invalid peer id.", nameof(peerId));
        var reply = await client.Request("bsm.revoke", new JsonObject { ["peer_id"] = peerId }, ct: ct);
        return reply.Ok
            ? MeshControlResult<JsonObject>.Success(reply.Header, reply.Header)
            : MeshControlResult<JsonObject>.Fail(reply.Error ?? "bsm.revoke failed", reply.Header);
    }

    public async Task<MeshControlResult<JsonObject>> EmergencyStop(string? reason = null, CancellationToken ct = default) {
        var fields = new JsonObject();
        if (!string.IsNullOrWhiteSpace(reason)) {
            var trimmed = reason.Trim();
            fields["reason"] = trimmed.Length <= 200 ? trimmed : trimmed[..200];
        }
        var reply = await client.Request("bsm.estop", fields, ct: ct);
        return reply.Ok
            ? MeshControlResult<JsonObject>.Success(reply.Header, reply.Header)
            : MeshControlResult<JsonObject>.Fail(reply.Error ?? "bsm.estop failed", reply.Header);
    }

    public async Task<MeshControlResult<IReadOnlyList<MeshTunnelStatus>>> Tunnels(CancellationToken ct = default) {
        var reply = await client.Request("bsm.tunnels", ct: ct);
        if (!reply.Ok) return MeshControlResult<IReadOnlyList<MeshTunnelStatus>>.Fail(reply.Error ?? "bsm.tunnels failed", reply.Header);
        return MeshControlResult<IReadOnlyList<MeshTunnelStatus>>.Success(ParseTunnels(reply.Header), reply.Header);
    }

    public async Task<MeshControlResult<IReadOnlyList<MeshTunnelStatus>>> SyncTunnels(
        IReadOnlyList<MeshTunnelSpec> specs,
        CancellationToken ct = default) {
        var usedPorts = new HashSet<int>();
        var arr = new JsonArray();
        foreach (var spec in specs) {
            if (!AllowedTunnelPurposes.Contains(spec.Purpose))
                throw new ArgumentException("Invalid tunnel purpose: " + spec.Purpose, nameof(specs));
            if (string.IsNullOrEmpty(spec.PeerId) || !MeshActionPolicy.PeerId.IsMatch(spec.PeerId))
                throw new ArgumentException("Invalid tunnel peer id: " + spec.PeerId, nameof(specs));
            if (spec.LocalPort is < 1024 or > 65535 || spec.RemotePort is < 1024 or > 65535)
                throw new ArgumentException($"Tunnel ports must be 1024..65535 (got {spec.LocalPort}->{spec.RemotePort}).", nameof(specs));
            if (!usedPorts.Add(spec.LocalPort))
                throw new ArgumentException($"Duplicate local tunnel port: {spec.LocalPort}.", nameof(specs));
            arr.Add(new JsonObject {
                ["purpose"] = spec.Purpose,
                ["region"] = spec.RegionId,
                ["host"] = spec.HostId,
                ["peer_id"] = spec.PeerId,
                ["local_port"] = spec.LocalPort,
                ["remote_port"] = spec.RemotePort,
                ["bind"] = "127.0.0.1",
            });
        }
        var reply = await client.Request("bsm.tunnels", new JsonObject {
            ["action"] = "sync",
            ["tunnels"] = arr,
        }, ct: ct);
        if (!reply.Ok) return MeshControlResult<IReadOnlyList<MeshTunnelStatus>>.Fail(reply.Error ?? "bsm.tunnels sync failed", reply.Header);
        return MeshControlResult<IReadOnlyList<MeshTunnelStatus>>.Success(ParseTunnels(reply.Header), reply.Header);
    }

    public async Task<MeshControlResult<JsonObject>> Shutdown(CancellationToken ct = default) {
        var reply = await client.Request("shutdown", ct: ct);
        return reply.Ok
            ? MeshControlResult<JsonObject>.Success(reply.Header, reply.Header)
            : MeshControlResult<JsonObject>.Fail(reply.Error ?? "shutdown failed", reply.Header);
    }

    private static IReadOnlyList<string> ValidateScopes(IReadOnlyCollection<string>? scopes) {
        if (scopes == null || scopes.Count == 0)
            throw new ArgumentException("At least one mesh scope is required.", nameof(scopes));
        var list = new List<string>();
        var seen = new HashSet<string>(StringComparer.Ordinal);
        foreach (var raw in scopes) {
            if (string.IsNullOrWhiteSpace(raw) || !MeshScopes.All.Contains(raw))
                throw new ArgumentException("Unsupported mesh scope: " + raw, nameof(scopes));
            if (seen.Add(raw)) list.Add(raw);
        }
        return list;
    }

    private static void ValidateToken(string? token, string paramName) {
        if (string.IsNullOrEmpty(token) || token.Length > 256 || token.Any(c => char.IsWhiteSpace(c) || char.IsControl(c)))
            throw new ArgumentException("Pairing token must be 1 to 256 non-whitespace characters.", paramName);
    }

    private static IReadOnlyList<MeshTunnelStatus> ParseTunnels(JsonObject header) {
        var list = new List<MeshTunnelStatus>();
        if (header["tunnels"] is not JsonArray arr) return list;
        foreach (var item in arr.OfType<JsonObject>()) {
            var purpose = Str(item, "purpose") ?? "";
            var region = Str(item, "region") ?? "";
            var peerId = Str(item, "peer_id") ?? "";
            var localPort = Int(item, "local_port") ?? 0;
            var remotePort = Int(item, "remote_port") ?? 0;
            var active = Bool(item, "active");
            var error = Str(item, "error");
            list.Add(new MeshTunnelStatus(purpose, region, peerId, localPort, remotePort, active, error));
        }
        return list;
    }

    private static IReadOnlyList<string> ReadScopes(JsonNode? node) {
        if (node is not JsonArray arr) return [];
        var list = new List<string>();
        foreach (var item in arr)
            if (item is JsonValue v && v.TryGetValue<string>(out var s) && s.Length > 0) list.Add(s);
        return list;
    }

    private static HashSet<int> ReadPorts(JsonNode? node) {
        var ports = new HashSet<int>();
        if (node is not JsonArray arr) return ports;
        foreach (var item in arr) {
            if (item is not JsonValue v) continue;
            int port;
            if (v.TryGetValue<int>(out var i)) port = i;
            else if (v.TryGetValue<long>(out var l) && l is >= int.MinValue and <= int.MaxValue) port = (int)l;
            else continue;
            if (port is >= 1 and <= 65535) ports.Add(port);
        }
        return ports;
    }

    private static double? NonNegativeDouble(JsonObject obj, string name) {
        if (obj[name] is not JsonValue v) return null;
        double d;
        if (v.TryGetValue<double>(out var dv)) d = dv;
        else if (v.TryGetValue<int>(out var iv)) d = iv;
        else if (v.TryGetValue<long>(out var lv)) d = lv;
        else if (v.TryGetValue<decimal>(out var mv)) d = (double)mv;
        else return null;
        return double.IsFinite(d) && d >= 0.0 ? d : null;
    }

    private static double? BoundedDouble(JsonObject obj, string name, double min, double max) {
        if (obj[name] is not JsonValue v) return null;
        double d;
        if (v.TryGetValue<double>(out var dv)) d = dv;
        else if (v.TryGetValue<int>(out var iv)) d = iv;
        else if (v.TryGetValue<long>(out var lv)) d = lv;
        else if (v.TryGetValue<decimal>(out var mv)) d = (double)mv;
        else return null;
        return double.IsFinite(d) && d >= min && d <= max ? d : null;
    }

    private static int? BoundedInt(JsonObject obj, string name, int min, int max) {
        if (obj[name] is not JsonValue v) return null;
        int n;
        if (v.TryGetValue<int>(out var iv)) n = iv;
        else if (v.TryGetValue<long>(out var lv) && lv is >= int.MinValue and <= int.MaxValue) n = (int)lv;
        else return null;
        return n >= min && n <= max ? n : null;
    }

    private static string? Str(JsonObject obj, string name) =>
        obj[name] is JsonValue v && v.TryGetValue<string>(out var s) ? s : null;
    private static bool Bool(JsonObject obj, string name) =>
        obj[name] is JsonValue v && v.TryGetValue<bool>(out var b) && b;
    private static int? Int(JsonObject obj, string name) =>
        obj[name] is JsonValue v && v.TryGetValue<int>(out var n) ? n : null;
    private static long? Long(JsonObject obj, string name) =>
        obj[name] is JsonValue v && v.TryGetValue<long>(out var n) ? n : null;
}
