using System.Buffers.Binary;
using System.Net;
using System.Net.Sockets;
using System.Text;
using System.Text.Json.Nodes;
using Civ13.ServerManagement.Mesh;

// Offline mesh client tests: the RM01 codec, ipc.json reading, PHP selection and one request against a
// fake node on 127.0.0.1. No PHP, rigmesh or network beyond loopback is used.
var assertions = 0;
void Check(bool condition, string name) {
    assertions++;
    if (!condition) throw new Exception("Failed: " + name);
}
void Throws<T>(Action action, string name) where T : Exception {
    try { action(); } catch (T) { assertions++; return; }
    throw new Exception("Failed (no " + typeof(T).Name + "): " + name);
}

// ---- RM01 codec: byte layout matches FrameCodec.php ----
var frame = Rm01.Encode(new JsonObject { ["op"] = "status" }, "abc"u8);
Check(Encoding.ASCII.GetString(frame, 0, 4) == "RM01", "magic");
var headerJson = "{\"op\":\"status\"}";
Check(BinaryPrimitives.ReadUInt32BigEndian(frame.AsSpan(4)) == headerJson.Length, "header length big-endian");
Check(BinaryPrimitives.ReadUInt32BigEndian(frame.AsSpan(8)) == 3, "payload length big-endian");
Check(Encoding.UTF8.GetString(frame, 12, headerJson.Length) == headerJson, "header bytes");
var decoded = Rm01.TryDecode(frame, out var used);
Check(decoded != null && used == frame.Length && decoded.Header["op"]!.GetValue<string>() == "status" && decoded.Payload.SequenceEqual("abc"u8.ToArray()), "round trip");
for (var cut = 0; cut < frame.Length; cut++) Check(Rm01.TryDecode(frame.AsSpan(0, cut), out var none) == null && none == 0, "partial " + cut + " waits");
var two = frame.Concat(Rm01.Encode(new JsonObject { ["n"] = 2 })).ToArray();
Check(Rm01.TryDecode(two, out var first)?.Header["op"] != null && first == frame.Length, "first of two frames");
Check(Rm01.TryDecode(two.AsSpan(first), out _)?.Header["n"]!.GetValue<int>() == 2, "second of two frames");
// PHP json_encode([]) is "[]": an empty header from PHP must decode as an empty object.
var phpEmpty = Encoding.ASCII.GetBytes("RM01").Concat(new byte[] { 0, 0, 0, 2, 0, 0, 0, 0 }).Concat("[]"u8.ToArray()).ToArray();
Check(Rm01.TryDecode(phpEmpty, out _) is { Header.Count: 0 }, "PHP empty header");
byte[] Raw(string magic, uint h, uint p, string body = "") =>
    Encoding.ASCII.GetBytes(magic).Concat(BitConverter.GetBytes(BinaryPrimitives.ReverseEndianness(h))).Concat(BitConverter.GetBytes(BinaryPrimitives.ReverseEndianness(p))).Concat(Encoding.UTF8.GetBytes(body)).ToArray();
Throws<InvalidDataException>(() => Rm01.TryDecode(Raw("RM02", 2, 0, "{}"), out _), "bad magic");
Throws<InvalidDataException>(() => Rm01.TryDecode(Raw("RM01", 0, 0), out _), "zero header");
Throws<InvalidDataException>(() => Rm01.TryDecode(Raw("RM01", Rm01.MaxHeaderBytes + 1, 0), out _), "header too large");
Throws<InvalidDataException>(() => Rm01.TryDecode(Raw("RM01", 2, Rm01.MaxPayloadBytes + 1), out _), "payload too large");
Throws<InvalidDataException>(() => Rm01.TryDecode(Raw("RM01", 3, 0, "\"x\""), out _), "header not an object");
Throws<InvalidDataException>(() => Rm01.TryDecode(Raw("RM01", 2, 0, "{x"), out _), "header not JSON");
Throws<InvalidDataException>(() => Rm01.TryDecode(Raw("RM01", 3, 0, "[1]"), out _), "non-empty list header");
Throws<ArgumentException>(() => Rm01.Encode(new JsonObject(), new byte[Rm01.MaxPayloadBytes + 1]), "encode refuses large payload");

// ---- ipc.json ----
var temp = Path.Combine(Path.GetTempPath(), "mesh-tests-" + Guid.NewGuid().ToString("N"));
Directory.CreateDirectory(temp);
try {
    var token = new string('a', 64);
    void Write(string json, string? tok = null) {
        File.WriteAllText(Path.Combine(temp, MeshIpcInfo.InfoFile), json);
        if (tok != null) File.WriteAllText(Path.Combine(temp, MeshIpcInfo.TokenFile), tok);
    }
    Check(MeshIpcInfo.Read(temp, out var p0) == null && p0!.Contains("not running"), "no file: not running");
    var good = "{\"schema\":\"rigmesh.ipc.v1\",\"host\":\"127.0.0.1\",\"port\":47301,\"pid\":1234,\"php_version\":\"8.6.1\",\"started_unix\":1798000000,\"token_file\":\"ipc-token\"}\n";
    Write(good, token + "\n");
    var info = MeshIpcInfo.Read(temp, out var p1);
    Check(info is { Port: 47301, Pid: 1234, PhpVersion: "8.6.1", StartedUnix: 1798000000 } && info.Token == token && p1 == null, "valid file");
    Write(good.Replace("rigmesh.ipc.v1", "rigmesh.ipc.v2"));
    Check(MeshIpcInfo.Read(temp, out _) == null, "future schema refused");
    Write(good.Replace("127.0.0.1", "0.0.0.0"));
    Check(MeshIpcInfo.Read(temp, out _) == null, "non-loopback host refused");
    Write(good.Replace("\"ipc-token\"", "\"..\\\\secret\""));
    Check(MeshIpcInfo.Read(temp, out _) == null, "token file must be ipc-token");
    Write(good.Replace("47301", "70000"));
    Check(MeshIpcInfo.Read(temp, out _) == null, "port out of range");
    Write(good, "short");
    Check(MeshIpcInfo.Read(temp, out var p2) == null && p2!.Contains("malformed"), "malformed token");
    Write("[1]", token);
    Check(MeshIpcInfo.Read(temp, out _) == null, "not an object");
    Write("{", token);
    Check(MeshIpcInfo.Read(temp, out var p3) == null && p3 != null, "broken JSON gives a reason");
    Write(new string(' ', 5000), token);
    Check(MeshIpcInfo.Read(temp, out var p4) == null && p4!.Contains("too large"), "oversized file");
} finally { Directory.Delete(temp, true); }

// ---- PHP selection ----
PhpProbe Parse(string stdout, int exit = 0) => MeshPhp.ParseProbe("php", "test", exit, stdout);
Check(Parse("{\"version\":\"8.6.1\",\"sodium\":true}\n").Suitable, "8.6.1 with sodium");
Check(Parse("warning first\n{\"version\":\"9.0.0-dev\",\"sodium\":true}").Suitable, "newer major, warnings ignored");
Check(Parse("{\"version\":\"8.6.0RC1\",\"sodium\":true}") is { Suitable: true, Version.Minor: 6 }, "release candidate suffix");
Check(Parse("{\"version\":\"8.5.9\",\"sodium\":true}") is { Suitable: false, Problem: var old } && old!.Contains("older"), "8.5 too old");
Check(Parse("{\"version\":\"8.6.1\",\"sodium\":false}") is { Suitable: false, Problem: var ns } && ns!.Contains("sodium"), "no sodium");
Check(!Parse("", 255).Suitable && !Parse("{\"version\":5}").Suitable && !Parse("{oops").Suitable, "no or bad answer");
Check(MeshPhp.Candidates(@"C:\php-8.6.1\php.exe", @"C:\bot\php.exe", null, true) is [(@"C:\php-8.6.1\php.exe", "host.json mesh.php")], "mesh.php is final");
var botOnly = MeshPhp.Candidates(null, "/opt/php/bin/php", "relative/dir", false);
Check(botOnly.Count == 1 && botOnly[0].Source == "host.json bot.php", "bot.php then no relative PATH entries");
var calls = new List<string>();
var choice = MeshPhp.Choose([("/missing/php", "a"), (typeof(MeshPhp).Assembly.Location, "b"), (typeof(MeshPhp).Assembly.Location, "c")], (path, source) => {
    calls.Add(source);
    return new PhpProbe(path, source, new Version(8, 6, 1), true, null);
});
Check(choice.Chosen?.Source == "b" && choice.Tried.Count == 2 && choice.Tried[0].Problem == "file not found" && calls.SequenceEqual(["b"]), "first suitable wins, missing files not run");

// ---- MeshClient against a fake node on loopback ----
var listener = new TcpListener(IPAddress.Loopback, 0);
listener.Start();
var port = ((IPEndPoint)listener.LocalEndpoint).Port;
var secret = new string('b', 64);
var seen = new List<JsonObject>();
var server = Task.Run(async () => {
    for (var i = 0; i < 3; i++) {
        using var conn = await listener.AcceptTcpClientAsync();
        var stream = conn.GetStream();
        var buffer = new MemoryStream();
        var chunk = new byte[4096];
        Rm01Frame? request = null;
        while (request == null) {
            var n = await stream.ReadAsync(chunk);
            if (n == 0) break;
            buffer.Write(chunk, 0, n);
            request = Rm01.TryDecode(buffer.ToArray(), out _);
        }
        if (request == null) continue;
        lock (seen) seen.Add(request.Header);
        JsonObject reply = request.Header["token"]?.GetValue<string>() != secret ? new JsonObject { ["error"] = "unauthorized" }
            : request.Header["op"]?.GetValue<string>() == "bsm.hello" ? new JsonObject { ["ok"] = true, ["schema"] = "bsm.mesh.v1" }
            : new JsonObject { ["error"] = "unknown op: " + request.Header["op"] };
        var bytes = Rm01.Encode(reply, request.Payload);
        // Split the reply so the client has to reassemble it.
        await stream.WriteAsync(bytes.AsMemory(0, 5));
        await stream.FlushAsync();
        await Task.Delay(20);
        await stream.WriteAsync(bytes.AsMemory(5));
    }
});
var client = new MeshClient(port, secret, TimeSpan.FromSeconds(5));
var hello = await client.Request("bsm.hello", new JsonObject { ["token"] = "spoofed", ["op"] = "spoofed", ["extra"] = 1 }, "ping"u8.ToArray());
Check(hello.Ok && hello.Text("schema") == "bsm.mesh.v1" && hello.Payload.SequenceEqual("ping"u8.ToArray()), "hello round trip with split reply");
Check(seen[0]["op"]!.GetValue<string>() == "bsm.hello" && seen[0]["token"]!.GetValue<string>() == secret && seen[0]["extra"]!.GetValue<int>() == 1, "fields cannot override op or token");
var unknown = await client.Request("bsm.nope");
Check(!unknown.Ok && unknown.Error == "unknown op: bsm.nope", "node error surfaces");
var denied = await new MeshClient(port, new string('c', 64)).Request("bsm.hello");
Check(!denied.Ok && denied.Error == "unauthorized", "wrong token refused");
await server;
listener.Stop();

// A node that accepts but never answers times out instead of hanging the launcher.
var silent = new TcpListener(IPAddress.Loopback, 0);
silent.Start();
var silentAccept = silent.AcceptTcpClientAsync();
try {
    await new MeshClient(((IPEndPoint)silent.LocalEndpoint).Port, secret, TimeSpan.FromMilliseconds(300)).Request("bsm.hello");
    Check(false, "silent node should time out");
} catch (TimeoutException) { assertions++; }
(await silentAccept).Dispose();
silent.Stop();

Console.WriteLine($"Mesh client tests passed ({assertions} assertions).");

// ---- Optional live E2E against a running bsm-mesh node ----
var e2eState = Environment.GetEnvironmentVariable("MESH_E2E_STATE");
if (!string.IsNullOrWhiteSpace(e2eState)) {
    var e2eAssertions = 0;
    void CheckE2e(bool condition, string name) {
        e2eAssertions++;
        if (!condition) throw new Exception("E2E failed: " + name);
    }
    var e2eInfo = MeshIpcInfo.Read(e2eState, out var e2eProblem);
    CheckE2e(e2eInfo != null && e2eProblem == null, "e2e ipc.json readable: " + e2eProblem);
    var live = MeshClient.For(e2eInfo!, TimeSpan.FromSeconds(10));
    var liveHello = await live.Request("bsm.hello");
    CheckE2e(liveHello.Ok, "e2e bsm.hello ok: " + liveHello.Error);
    CheckE2e(liveHello.Text("schema") == "bsm.mesh.v1", "e2e schema");
    CheckE2e(liveHello.Text("version") == "0.1.0", "e2e version");
    CheckE2e(!string.IsNullOrEmpty(liveHello.Text("peer_id")), "e2e peer_id non-empty");
    CheckE2e(!string.IsNullOrEmpty(liveHello.Text("os_env")), "e2e os_env non-empty");
    CheckE2e(!string.IsNullOrEmpty(liveHello.Text("php_version")), "e2e php_version non-empty");
    CheckE2e(liveHello.Header["network_exposed"]?.GetValue<bool>() == false, "e2e network_exposed false");
    var liveDoctor = await live.Request("doctor");
    CheckE2e(liveDoctor.Ok && liveDoctor.Header["toolchains"] is JsonObject toolchains && toolchains.ContainsKey("php"), "e2e doctor ok with toolchains.php");
    var liveDenied = await new MeshClient(e2eInfo!.Port, new string('0', 64), TimeSpan.FromSeconds(5)).Request("bsm.hello");
    CheckE2e(!liveDenied.Ok && liveDenied.Error == "unauthorized", "e2e wrong token refused");
    var liveUnknown = await live.Request("bsm.unknown_test_op");
    CheckE2e(!liveUnknown.Ok && (liveUnknown.Error?.Contains("unknown op") ?? false), "e2e unknown op refused");
    if (Environment.GetEnvironmentVariable("MESH_E2E_SHUTDOWN") == "1") {
        var liveShutdown = await live.Request("shutdown");
        CheckE2e(liveShutdown.Ok, "e2e shutdown ok");
    }
    Console.WriteLine($"Mesh E2E tests passed ({e2eAssertions} assertions).");
}
