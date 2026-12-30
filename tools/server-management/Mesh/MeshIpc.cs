using System.Net;
using System.Net.Sockets;
using System.Text.Json;
using System.Text.Json.Nodes;
using System.Text.RegularExpressions;

namespace Civ13.ServerManagement.Mesh;

// Where a running rigmesh node listens, read from <state>/ipc.json and <state>/ipc-token
// (rigmesh src/Service/IpcService.php, schema rigmesh.ipc.v1). The node only ever binds 127.0.0.1.
public sealed record MeshIpcInfo(int Port, int Pid, string PhpVersion, long StartedUnix, string Token) {
    public const string Schema = "rigmesh.ipc.v1";
    public const string InfoFile = "ipc.json";
    public const string TokenFile = "ipc-token";
    private const int MaxInfoBytes = 4096;
    private static readonly Regex TokenShape = new("^[0-9a-f]{64}$", RegexOptions.CultureInvariant);

    // The node's address, or null with a reason. Nothing here trusts the file beyond its shape:
    // the token is what the node checks, and a stale file just fails to connect.
    public static MeshIpcInfo? Read(string stateDir, out string? problem) {
        problem = null;
        var infoPath = Path.Combine(stateDir, InfoFile);
        try {
            var file = new FileInfo(infoPath);
            if (!file.Exists) { problem = "the node is not running (no ipc.json)"; return null; }
            if (file.Length > MaxInfoBytes) { problem = "ipc.json is too large"; return null; }
            using var document = JsonDocument.Parse(File.ReadAllText(infoPath));
            var json = document.RootElement;
            if (json.ValueKind != JsonValueKind.Object) { problem = "ipc.json is not an object"; return null; }
            if (Str(json, "schema") != Schema) { problem = "ipc.json has an unknown schema"; return null; }
            if (Str(json, "host") != "127.0.0.1") { problem = "ipc.json does not name 127.0.0.1"; return null; }
            if (Str(json, "token_file") != TokenFile) { problem = "ipc.json names an unexpected token file"; return null; }
            if (!Int(json, "port", out var port) || port is < 1 or > 65535) { problem = "ipc.json has no valid port"; return null; }
            if (!Int(json, "pid", out var pid) || pid < 1) { problem = "ipc.json has no valid pid"; return null; }
            var started = json.TryGetProperty("started_unix", out var s) && s.ValueKind == JsonValueKind.Number && s.TryGetInt64(out var t) ? t : 0;
            var tokenPath = Path.Combine(stateDir, TokenFile);
            if (!File.Exists(tokenPath) || new FileInfo(tokenPath).Length > 256) { problem = "the node's token file is missing"; return null; }
            var token = File.ReadAllText(tokenPath).Trim();
            if (!TokenShape.IsMatch(token)) { problem = "the node's token file is malformed"; return null; }
            return new MeshIpcInfo(port, pid, Str(json, "php_version") ?? "", started, token);
        } catch (Exception e) when (e is IOException or UnauthorizedAccessException or JsonException) {
            problem = "could not read ipc.json: " + e.GetType().Name;
            return null;
        }
    }

    private static string? Str(JsonElement json, string name) =>
        json.TryGetProperty(name, out var value) && value.ValueKind == JsonValueKind.String ? value.GetString() : null;
    private static bool Int(JsonElement json, string name, out int number) {
        number = 0;
        return json.TryGetProperty(name, out var value) && value.ValueKind == JsonValueKind.Number && value.TryGetInt32(out number);
    }
}

// One reply from the node. Ok is the header's "ok": true; Error is its "error" text otherwise.
public sealed record MeshReply(bool Ok, string? Error, JsonObject Header, byte[] Payload) {
    public string? Text(string name) => Header[name] is JsonValue v && v.TryGetValue<string>(out var s) ? s : null;
}

// Minimal client interface for talking to the local rigmesh node over loopback IPC.
public interface IMeshClient {
    Task<MeshReply> Request(string op, JsonObject? fields = null, byte[]? payload = null, CancellationToken ct = default);
}

// Talks to the local node: one TCP connection to 127.0.0.1 per request, the token in the header,
// one reply frame back (Node::startLocalIpcServer closes after replying). Never another address.
public sealed class MeshClient(int port, string token, TimeSpan? timeout = null) : IMeshClient {
    public static readonly TimeSpan DefaultTimeout = TimeSpan.FromSeconds(5);
    private readonly TimeSpan limit = timeout ?? DefaultTimeout;

    public static MeshClient For(MeshIpcInfo info, TimeSpan? timeout = null) => new(info.Port, info.Token, timeout);

    public async Task<MeshReply> Request(string op, JsonObject? fields = null, byte[]? payload = null, CancellationToken ct = default) {
        if (port is < 1 or > 65535) throw new ArgumentOutOfRangeException(nameof(port));
        var header = new JsonObject();
        if (fields != null)
            foreach (var (name, value) in fields)
                if (name is not ("op" or "token")) header[name] = value?.DeepClone();
        header["op"] = op;
        header["token"] = token;
        var effectiveLimit = limit;
        if (fields != null && fields["timeout_ms"] is JsonValue tv && tv.TryGetValue<int>(out var tms) && tms > 0) {
            var opDeadline = TimeSpan.FromMilliseconds(tms) + TimeSpan.FromSeconds(2);
            if (opDeadline > effectiveLimit)
                effectiveLimit = opDeadline;
        }
        var request = Rm01.Encode(header, payload ?? []);
        using var cancel = CancellationTokenSource.CreateLinkedTokenSource(ct);
        cancel.CancelAfter(effectiveLimit);
        try {
            using var client = new TcpClient(AddressFamily.InterNetwork);
            await client.ConnectAsync(IPAddress.Loopback, port, cancel.Token);
            var stream = client.GetStream();
            await stream.WriteAsync(request, cancel.Token);
            var buffer = new MemoryStream();
            var chunk = new byte[16 * 1024];
            while (true) {
                var read = await stream.ReadAsync(chunk, cancel.Token);
                if (read == 0) throw new IOException("The node closed the connection before replying.");
                buffer.Write(chunk, 0, read);
                if (buffer.Length > Rm01.PrefixBytes + Rm01.MaxHeaderBytes + Rm01.MaxPayloadBytes)
                    throw new InvalidDataException("The node's reply is too large.");
                if (Rm01.TryDecode(buffer.GetBuffer().AsSpan(0, (int)buffer.Length), out _) is { } frame) {
                    var ok = frame.Header["ok"] is JsonValue v && v.TryGetValue<bool>(out var b) && b;
                    var error = frame.Header["error"] is JsonValue e && e.TryGetValue<string>(out var text) ? text : null;
                    return new MeshReply(ok, ok ? null : error ?? "no reason given", frame.Header, frame.Payload);
                }
            }
        } catch (OperationCanceledException) when (!ct.IsCancellationRequested) {
            throw new TimeoutException($"The node did not answer {op} within {effectiveLimit.TotalSeconds:0.#} seconds.");
        }
    }
}

// Reads <stateDir>/ipc.json and ipc-token per request so long-lived callers (such as the launcher's
// in-process manager started before the Mesh tab boots the node, or surviving a node restart) pick up the
// node's current loopback port and token without holding stale connection info.
public sealed class DynamicMeshClient(string stateDir, TimeSpan? timeout = null) : IMeshClient {
    public Task<MeshReply> Request(string op, JsonObject? fields = null, byte[]? payload = null, CancellationToken ct = default) {
        if (MeshIpcInfo.Read(stateDir, out var problem) is not { } info)
            throw new IOException(problem ?? "The local rigmesh node is not running.");
        return MeshClient.For(info, timeout).Request(op, fields, payload, ct);
    }
}
