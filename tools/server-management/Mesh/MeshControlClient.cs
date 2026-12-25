using System.Text.Json.Nodes;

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

// Typed client over IMeshClient for B2/B4 rigmesh node control operations (design sec. 2.1).
public sealed class MeshControlClient(IMeshClient client) {
    public static readonly HashSet<string> AllowedTunnelPurposes = new(StringComparer.Ordinal) { "game", "transfer", "doorman", "relay_control" };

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

    private static string? Str(JsonObject obj, string name) =>
        obj[name] is JsonValue v && v.TryGetValue<string>(out var s) ? s : null;
    private static bool Bool(JsonObject obj, string name) =>
        obj[name] is JsonValue v && v.TryGetValue<bool>(out var b) && b;
    private static int? Int(JsonObject obj, string name) =>
        obj[name] is JsonValue v && v.TryGetValue<int>(out var n) ? n : null;
    private static long? Long(JsonObject obj, string name) =>
        obj[name] is JsonValue v && v.TryGetValue<long>(out var n) ? n : null;
}
