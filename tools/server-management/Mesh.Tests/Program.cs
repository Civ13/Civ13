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

// DynamicMeshClient picks up ipc.json / ipc-token dynamically and follows restarts.
var dynDir = Path.Combine(Path.GetTempPath(), "mesh-dyn-" + Guid.NewGuid().ToString("N"));
Directory.CreateDirectory(dynDir);
try {
    var dynamic = new DynamicMeshClient(dynDir, TimeSpan.FromSeconds(5));
    var dynMissing = false;
    try { await dynamic.Request("bsm.hello"); } catch (IOException) { dynMissing = true; }
    Check(dynMissing, "DynamicMeshClient throws IOException when ipc.json is absent");

    (TcpListener Listener, Task Task) StartOneReply(string expectedToken, string label) {
        var l = new TcpListener(IPAddress.Loopback, 0);
        l.Start();
        var t = Task.Run(async () => {
            using var conn = await l.AcceptTcpClientAsync();
            var stream = conn.GetStream();
            var buf = new MemoryStream();
            var chunk = new byte[4096];
            Rm01Frame? req = null;
            while (req == null) {
                var n = await stream.ReadAsync(chunk);
                if (n == 0) break;
                buf.Write(chunk, 0, n);
                req = Rm01.TryDecode(buf.ToArray(), out _);
            }
            var ok = req?.Header["token"]?.GetValue<string>() == expectedToken;
            await stream.WriteAsync(Rm01.Encode(new JsonObject { ["ok"] = ok, ["node"] = label }));
        });
        return (l, t);
    }
    void WriteIpc(int p, string tok) {
        File.WriteAllText(Path.Combine(dynDir, MeshIpcInfo.TokenFile), tok);
        File.WriteAllText(Path.Combine(dynDir, MeshIpcInfo.InfoFile), System.Text.Json.JsonSerializer.Serialize(new {
            schema = MeshIpcInfo.Schema, host = "127.0.0.1", port = p, pid = Environment.ProcessId,
            php_version = "8.6.1", started_unix = 1798000000, token_file = MeshIpcInfo.TokenFile,
        }));
    }
    var tok1 = new string('1', 64);
    var (l1, t1) = StartOneReply(tok1, "first");
    WriteIpc(((IPEndPoint)l1.LocalEndpoint).Port, tok1);
    var r1 = await dynamic.Request("bsm.hello");
    await t1; l1.Stop();
    Check(r1.Ok && r1.Text("node") == "first", "DynamicMeshClient hits first node");

    var tok2 = new string('2', 64);
    var (l2, t2) = StartOneReply(tok2, "second");
    WriteIpc(((IPEndPoint)l2.LocalEndpoint).Port, tok2);
    var r2 = await dynamic.Request("bsm.hello");
    await t2; l2.Stop();
    Check(r2.Ok && r2.Text("node") == "second", "DynamicMeshClient follows rotated port and token");
} finally { Directory.Delete(dynDir, true); }

Console.WriteLine($"Mesh client tests passed ({assertions} assertions).");

// ---- MeshActionPolicy ----
{
    var policyAssertions = 0;
    void PCheck(bool cond, string name) { policyAssertions++; if (!cond) throw new Exception("Policy failed: " + name); }
    var observe = new HashSet<string> { MeshScopes.Observe };
    var lifecycle = new HashSet<string> { MeshScopes.Lifecycle };
    var control = new HashSet<string> { MeshScopes.Control };
    var all = MeshScopes.All;
    const string receipt = "rcpt_12345678";

    foreach (var v in new[] { "status", "diagnose", "check-update" }) {
        PCheck(MeshActionPolicy.Authorize("shard_group", null, [v], observe) is { Allowed: true, RequiredScope: MeshScopes.Observe }, "group observe " + v);
        PCheck(MeshActionPolicy.Authorize("shard_group", "ocean", [v, "--region", "ocean"], observe) is { Allowed: true, Region: "ocean" }, "group observe region " + v);
        PCheck(MeshActionPolicy.Authorize("gaia_host", null, [v], observe).Allowed, "gaia observe " + v);
        PCheck(!MeshActionPolicy.Authorize("shard_group", null, [v], lifecycle).Allowed, "wrong scope refused " + v);
    }
    foreach (var v in new[] { "start", "thaw" }) {
        PCheck(MeshActionPolicy.Authorize("shard_group", "ocean", [v, "--region", "ocean"], lifecycle).Allowed, "lifecycle " + v);
        PCheck(!MeshActionPolicy.Authorize("shard_group", null, [v], all).Allowed, "all-region refused " + v);
        PCheck(!MeshActionPolicy.Authorize("shard_group", "ocean", [v, "--region", "ocean"], observe).Allowed, "observe cannot " + v);
    }
    foreach (var v in new[] { "stop", "restart", "freeze" }) {
        PCheck(!MeshActionPolicy.Authorize("shard_group", "ocean", [v, "--region", "ocean"], all).Allowed, "unconfirmed refused " + v);
        PCheck(!MeshActionPolicy.Authorize("shard_group", "ocean", [v, "--region", "ocean"], all, confirmed: true, receiptId: "short").Allowed, "short receipt refused " + v);
        PCheck(MeshActionPolicy.Authorize("shard_group", "ocean", [v, "--region", "ocean"], lifecycle, confirmed: true, receiptId: receipt).Allowed, "confirmed allowed " + v);
        PCheck(!MeshActionPolicy.Authorize("shard_group", null, [v], all, confirmed: true, receiptId: receipt).Allowed, "all-region confirmed refused " + v);
    }
    PCheck(MeshActionPolicy.Authorize("shard_group", "ocean", ["stage", "--region", "ocean"], control).Allowed, "stage allowed with control");
    PCheck(!MeshActionPolicy.Authorize("shard_group", "ocean", ["stage", "--region", "ocean"], lifecycle).Allowed, "stage requires control");
    PCheck(MeshActionPolicy.Authorize("shard_group", "ocean", ["heal", "--region", "ocean", "--finding", "L7"], control).Allowed, "heal L7 allowed");
    PCheck(!MeshActionPolicy.Authorize("shard_group", "ocean", ["heal", "--region", "ocean", "--finding", "Z9"], all).Allowed, "heal unknown finding refused");
    PCheck(!MeshActionPolicy.Authorize("shard_group", "ocean", ["heal", "--region", "ocean", "--finding", "L3"], all).Allowed, "heal non-host finding refused");
    PCheck(MeshActionPolicy.Authorize("shard_group", "ocean", ["clear-travel-hold", "--region", "ocean"], control, confirmed: true, receiptId: receipt).Allowed, "clear-travel-hold confirmed allowed");
    PCheck(!MeshActionPolicy.Authorize("shard_group", "ocean", ["clear-travel-hold", "--region", "ocean"], control).Allowed, "clear-travel-hold requires confirm");
    PCheck(MeshActionPolicy.Authorize("transfer_agent", "ocean", ["stuck"], observe).Allowed, "transfer stuck allowed");
    PCheck(!MeshActionPolicy.Authorize("transfer_agent", null, ["stuck"], all).Allowed, "transfer stuck requires region");
    PCheck(MeshActionPolicy.Authorize("transfer_agent", "ocean", ["abort-stale", "--transfer", "tx-1", "--min-age", "900", "--peer", "mainland"], control).Allowed, "abort-stale allowed");
    PCheck(!MeshActionPolicy.Authorize("transfer_agent", "ocean", ["abort-stale", "--transfer", "tx-1", "--min-age", "60"], all).Allowed, "abort-stale min-age floor enforced");
    PCheck(!MeshActionPolicy.Authorize("transfer_agent", "ocean", ["commit", "--transfer", "tx-1"], all).Allowed, "transfer commit refused");
    PCheck(!MeshActionPolicy.Authorize("gaia_host", "ocean", ["start"], all).Allowed, "gaia_host mutating verb refused");
    foreach (var bad in new[] { "kill", "force-restart", "update-unsaved", "fresh-world", "group-fresh-world", "epoch", "unlock", "force-unlock", "setup", "config-apply", "deploy", "maintenance", "update-offline", "match-mainland", "update" })
        PCheck(!MeshActionPolicy.Authorize("shard_group", "ocean", [bad, "--region", "ocean"], all, confirmed: true, receiptId: receipt).Allowed, "forbidden verb refused: " + bad);
    foreach (var flag in new[] { "--config", "--store", "--peer-store", "--peer-url", "--peer-token-file", "--root", "--force", "--skip-countdown", "--unsaved" }) {
        PCheck(!MeshActionPolicy.Authorize("shard_group", "ocean", ["status", flag, "x"], all).Allowed, "forbidden flag refused: " + flag);
        PCheck(!MeshActionPolicy.Authorize("shard_group", "ocean", ["status", flag + "=x"], all).Allowed, "forbidden flag= refused: " + flag);
    }
    PCheck(!MeshActionPolicy.Authorize("shard_group", "ocean", ["status", "--region", "desert"], all).Allowed, "region mismatch refused");
    PCheck(!MeshActionPolicy.Authorize("shard_group", "../bad", ["status"], all).Allowed, "path region refused");
    PCheck(!MeshActionPolicy.Authorize("shard_group", "ocean", ["status\nfoo"], all).Allowed, "newline in arg refused");
    PCheck(!MeshActionPolicy.Authorize("other_script", null, ["status"], all).Allowed, "unknown script refused");
    PCheck(!MeshActionPolicy.Authorize("shard_group", null, [], all).Allowed, "empty args refused");
    PCheck(!MeshActionPolicy.Authorize("shard_group", "ocean", ["status", "--region", "ocean"], new HashSet<string>()).Allowed, "empty scopes refused");
    Console.WriteLine($"Mesh action policy tests passed ({policyAssertions} assertions).");
}

// ---- MeshHostRunner & multi-host ReconcileLoop ----
{
    var runnerAssertions = 0;
    void RCheck(bool cond, string name) { runnerAssertions++; if (!cond) throw new Exception("Runner failed: " + name); }
    var localCalls = new List<(string Script, string[] Args)>();
    var fakeLocal = new FakeHostRunner((s, a, _) => {
        localCalls.Add((s, [.. a]));
        if (a.Contains("diagnose")) {
            var json = System.Text.Json.JsonDocument.Parse("""
                {"schema":1,"ok":true,"findings":[
                  {"id":"L7","region":"mainland","class":"safe","detail":"local","evidence":{},"heal":"L7","step":null},
                  {"id":"L7","region":"ocean","class":"safe","detail":"remote","evidence":{},"heal":"L7","step":null},
                  {"id":"T1","region":"ocean","class":"bounded_retry","detail":"stuck","evidence":{"transfer_id":"tx9","channel":"out:mainland","phase":"Escrowed","age_s":1200,"peer_pending_outbox":0,"hold_reason":null},"heal":null,"step":"review"}
                ]}
                """).RootElement.Clone();
            return new Civ13.ServerManagement.Manager.HostReply(0, json, "", false);
        }
        return new Civ13.ServerManagement.Manager.HostReply(0, System.Text.Json.JsonDocument.Parse("{\"ok\":true,\"healed\":true}").RootElement.Clone(), "", false);
    });
    var meshCalls = new List<(string Op, JsonObject Fields)>();
    var fakeMesh = new FakeMeshClient((op, fields) => {
        meshCalls.Add((op, (JsonObject)(fields?.DeepClone() ?? new JsonObject())));
        if (fields?["peer"]?.GetValue<string>() == "peer-timeout") throw new TimeoutException("timed out");
        return new MeshReply(true, null, new JsonObject { ["ok"] = true, ["exit"] = 0, ["control_line"] = "noise\n{\"ok\":true,\"healed\":true,\"from\":\"box2\"}" }, []);
    });
    var mainStore = Path.Combine(Path.GetTempPath(), "stores", "mainland", "transfers.sqlite");
    var oceanStore = Path.Combine(Path.GetTempPath(), "stores", "ocean", "transfers.sqlite");
    var map = new MeshRegionMap("box1",
        new Dictionary<string, string> { ["mainland"] = "box1", ["ocean"] = "box2", ["orphan"] = "box3" },
        new Dictionary<string, string> { ["box2"] = "peer-box2" },
        new Dictionary<string, string> { [mainStore] = "mainland", [oceanStore] = "ocean" },
        new Dictionary<string, string> { ["http://127.0.0.1:1814"] = "mainland", ["http://127.0.0.1:1820"] = "ocean" });
    var runner = new MeshHostRunner(fakeLocal, fakeMesh, map, MeshScopes.All);

    // Local region goes straight to local runner unchanged.
    var localHeal = await runner.Run("shard_group", ["--config", "/c.json", "heal", "--region", "mainland", "--finding", "L7"], TimeSpan.FromSeconds(10), CancellationToken.None);
    RCheck(localHeal.Exit == 0 && localCalls.Count == 1 && meshCalls.Count == 0, "local region stays local");

    // Remote region strips --config and parses verbatim control_line.
    var remoteHeal = await runner.Run("shard_group", ["--config", "/c.json", "heal", "--region", "ocean", "--finding", "L7"], TimeSpan.FromSeconds(10), CancellationToken.None);
    RCheck(remoteHeal.Exit == 0 && remoteHeal.Json?.GetProperty("from").GetString() == "box2", "remote control_line parsed");
    RCheck(meshCalls.Count == 1 && meshCalls[0].Op == "bsm.invoke"
        && meshCalls[0].Fields["peer"]!.GetValue<string>() == "peer-box2"
        && !meshCalls[0].Fields["args"]!.AsArray().Any(x => x!.GetValue<string>() == "--config"), "remote call stripped --config");

    // Remote transfer maps --store/--peer-store away to logical --peer.
    var remoteTransfer = await runner.Run("transfer_agent", ["abort-stale", "--store", oceanStore, "--transfer", "tx9", "--min-age", "900", "--peer-store", mainStore], TimeSpan.FromSeconds(10), CancellationToken.None);
    RCheck(remoteTransfer.Exit == 0 && meshCalls[1].Fields["region"]!.GetValue<string>() == "ocean"
        && meshCalls[1].Fields["args"]!.AsArray().Select(x => x!.GetValue<string>()).SequenceEqual(["abort-stale", "--transfer", "tx9", "--min-age", "900", "--peer", "mainland"]),
        "remote transfer mapped --peer-store to --peer without paths");

    // Remote transfer maps --peer-url to --peer and strips --peer-token-file.
    var remoteUrlTransfer = await runner.Run("transfer_agent", ["abort-stale", "--store", oceanStore, "--transfer", "tx9", "--min-age", "900", "--peer-url", "HTTP://127.0.0.1:1814/", "--peer-token-file", "/tok/main.txt"], TimeSpan.FromSeconds(10), CancellationToken.None);
    RCheck(remoteUrlTransfer.Exit == 0
        && meshCalls[2].Fields["args"]!.AsArray().Select(x => x!.GetValue<string>()).SequenceEqual(["abort-stale", "--transfer", "tx9", "--min-age", "900", "--peer", "mainland"]),
        "remote transfer mapped --peer-url to --peer and stripped --peer-token-file");

    // Unmapped --peer-url and --peer-store fail closed without calling mesh or local.
    var badPeerStore = await runner.Run("transfer_agent", ["abort-stale", "--store", oceanStore, "--transfer", "tx9", "--min-age", "900", "--peer-store", "/unknown/db"], TimeSpan.FromSeconds(10), CancellationToken.None);
    var badPeerUrl = await runner.Run("transfer_agent", ["abort-stale", "--store", oceanStore, "--transfer", "tx9", "--min-age", "900", "--peer-url", "http://127.0.0.1:9999", "--peer-token-file", "/tok/x.txt"], TimeSpan.FromSeconds(10), CancellationToken.None);
    var danglingTok = await runner.Run("transfer_agent", ["abort-stale", "--store", oceanStore, "--transfer", "tx9", "--min-age", "900", "--peer-token-file"], TimeSpan.FromSeconds(10), CancellationToken.None);
    RCheck(badPeerStore.Exit == -1 && badPeerUrl.Exit == -1 && danglingTok.Exit == -1 && meshCalls.Count == 3, "unmapped --peer-store/--peer-url/dangling token file fail closed");
    meshCalls.RemoveAt(2);

    // Unmapped remote host fails closed (never falls back to local).
    var orphanReply = await runner.Run("shard_group", ["--config", "/c.json", "status", "--region", "orphan"], TimeSpan.FromSeconds(10), CancellationToken.None);
    RCheck(orphanReply.Exit == -1 && orphanReply.Stderr.Contains("box3") && localCalls.Count == 1, "unmapped host fails closed");

    // Forbidden action refused locally before reaching mesh.
    var refused = await runner.InvokeRemote("peer-box2", "box2", "shard_group", "ocean", ["kill", "--region", "ocean"], TimeSpan.FromSeconds(10), confirmed: true, receiptId: "rcpt_12345678");
    RCheck(refused.Exit == -1 && refused.Stderr.StartsWith("refused:") && meshCalls.Count == 2, "forbidden action refused before IPC");

    // Timeout surfaces as TimedOut=true.
    var timedOut = await runner.InvokeRemote("peer-timeout", "box2", "shard_group", "ocean", ["status", "--region", "ocean"], TimeSpan.FromSeconds(5));
    RCheck(timedOut.TimedOut && timedOut.Exit == -1, "timeout propagated");

    // timeout_ms preserves Limits.Start (10 min) and Limits.Long (30 min) and clamps larger values to MaxInvokeTimeoutMs.
    var beforeLimit = meshCalls.Count;
    await runner.InvokeRemote("peer-box2", "box2", "shard_group", "ocean", ["start", "--region", "ocean"], Civ13.ServerManagement.Manager.Limits.Start);
    await runner.InvokeRemote("peer-box2", "box2", "shard_group", "ocean", ["stage", "--region", "ocean"], Civ13.ServerManagement.Manager.Limits.Long);
    await runner.InvokeRemote("peer-box2", "box2", "shard_group", "ocean", ["stage", "--region", "ocean"], TimeSpan.FromHours(2));
    RCheck(meshCalls[beforeLimit].Fields["timeout_ms"]!.GetValue<int>() == 600_000
        && meshCalls[beforeLimit + 1].Fields["timeout_ms"]!.GetValue<int>() == 1_800_000
        && meshCalls[beforeLimit + 2].Fields["timeout_ms"]!.GetValue<int>() == MeshActionPolicy.MaxInvokeTimeoutMs,
        "InvokeRemote preserves Limits.Start/Long and clamps to MaxInvokeTimeoutMs");

    // Caller limit bounds hanging bsm.invoke even when IMeshClient only honors CancellationToken.
    var hangingRunner = new MeshHostRunner(fakeLocal, new HangingMeshClient(), map, MeshScopes.All);
    var deadlineReply = await hangingRunner.InvokeRemote("peer-box2", "box2", "shard_group", "ocean", ["status", "--region", "ocean"], TimeSpan.FromMilliseconds(150), ct: CancellationToken.None);
    RCheck(deadlineReply.TimedOut && deadlineReply.Exit == -1 && deadlineReply.Stderr.Contains("may have run"),
        "InvokeRemote enforces caller limit on hanging request");
    using (var callerCts = new CancellationTokenSource(TimeSpan.FromMilliseconds(50))) {
        var cancelledPropagated = false;
        try {
            await hangingRunner.InvokeRemote("peer-box2", "box2", "shard_group", "ocean", ["status", "--region", "ocean"], TimeSpan.FromSeconds(30), ct: callerCts.Token);
        } catch (OperationCanceledException) {
            cancelledPropagated = true;
        }
        RCheck(cancelledPropagated, "InvokeRemote propagates caller cancellation");
    }

    // Full ReconcileLoop tick across local + remote regions.
    var loopDir = Path.Combine(Path.GetTempPath(), "mesh-loop-" + Guid.NewGuid().ToString("N"));
    Directory.CreateDirectory(loopDir);
    try {
        localCalls.Clear(); meshCalls.Clear();
        var paths = new Civ13.ServerManagement.Manager.HostPaths("/c.json", null, new Dictionary<string, string> { ["mainland"] = mainStore, ["ocean"] = oceanStore });
        var loop = new Civ13.ServerManagement.Manager.ReconcileLoop(runner, new FixedTestClock(DateTimeOffset.Parse("2026-06-01T00:00:00Z")), loopDir, paths);
        await loop.Tick(CancellationToken.None);
        RCheck(localCalls.Any(c => c.Args.Contains("diagnose")), "ReconcileLoop ran diagnose locally");
        RCheck(localCalls.Any(c => c.Args.Contains("heal") && c.Args.Contains("mainland")), "ReconcileLoop healed mainland locally");
        RCheck(meshCalls.Any(c => c.Fields["region"]?.GetValue<string>() == "ocean" && c.Fields["args"]!.AsArray().Any(x => x!.GetValue<string>() == "heal")),
            "ReconcileLoop routed ocean heal over rigmesh");
    } finally { Directory.Delete(loopDir, true); }
    Console.WriteLine($"Mesh host runner tests passed ({runnerAssertions} assertions).");
}

// ---- MeshActionWorker (incl. loopback RM01 broker round-trip) ----
{
    var workerAssertions = 0;
    void WCheck(bool cond, string name) { workerAssertions++; if (!cond) throw new Exception("Worker failed: " + name); }
    var paths = new Civ13.ServerManagement.Manager.HostPaths("/etc/group.json", null,
        new Dictionary<string, string> { ["ocean"] = "/data/ocean/transfers.sqlite" },
        new Dictionary<string, Civ13.ServerManagement.Manager.TransferAgentEndpoint> {
            ["mainland"] = new("http://127.0.0.1:1814", "/data/remote-tokens/mainland-transfer-token.txt"),
        });
    var executed = new List<(string Script, string[] Args, TimeSpan Limit)>();
    var workerRunner = new FakeHostRunner((s, a, limit) => {
        executed.Add((s, [.. a], limit));
        return new Civ13.ServerManagement.Manager.HostReply(0, System.Text.Json.JsonDocument.Parse("{\"ok\":true,\"healed\":true}").RootElement.Clone(), "note", false);
    });
    var queue = new Queue<JsonObject>();
    var replies = new List<JsonObject>();
    var broker = new FakeMeshClient((op, fields) => {
        if (op == "bsm.next") {
            WCheck(fields != null && fields.ContainsKey("timeout_ms") && !fields.ContainsKey("wait_ms"), "bsm.next sends timeout_ms");
            return queue.Count > 0
                ? new MeshReply(true, null, new JsonObject { ["ok"] = true, ["request"] = queue.Dequeue() }, [])
                : new MeshReply(true, null, new JsonObject { ["ok"] = true, ["empty"] = true }, []);
        }
        if (op == "bsm.reply") {
            replies.Add((JsonObject)(fields?.DeepClone() ?? new JsonObject()));
            return new MeshReply(true, null, new JsonObject { ["ok"] = true }, []);
        }
        return new MeshReply(false, "unexpected op", new JsonObject(), []);
    });
    var worker = new MeshActionWorker(broker, workerRunner, paths, MeshScopes.All, new HashSet<string> { "ocean" }, TimeSpan.FromMilliseconds(200));
    WCheck((await worker.StepOnce()).Kind == MeshWorkKind.Idle, "empty queue is idle");

    // Authorized heal executes with local paths and replies verbatim.
    queue.Enqueue(new JsonObject {
        ["request_id"] = "req-1", ["script"] = "shard_group", ["region"] = "ocean",
        ["args"] = new JsonArray("heal", "--region", "ocean", "--finding", "L7"),
        ["scopes"] = new JsonArray("control"), ["timeout_ms"] = 999999999,
    });
    var handled = await worker.StepOnce();
    WCheck(handled is { Kind: MeshWorkKind.Handled, Exit: 0 } && executed.Count == 1
        && executed[0].Args.SequenceEqual(["--config", "/etc/group.json", "heal", "--region", "ocean", "--finding", "L7"])
        && executed[0].Limit == Civ13.ServerManagement.Manager.Limits.For("heal"), "authorized heal executed with clamped timeout");
    WCheck(replies[0]["control_line"]!.GetValue<string>() == "{\"ok\":true,\"healed\":true}" && replies[0]["ok"]!.GetValue<bool>(), "reply carries verbatim control_line");

    // Incoming remote abort-stale --peer mainland expands locally to --peer-url / --peer-token-file via TransferAgents.
    queue.Enqueue(new JsonObject {
        ["request_id"] = "req-xfer", ["script"] = "transfer_agent", ["region"] = "ocean",
        ["args"] = new JsonArray("abort-stale", "--transfer", "tx9", "--min-age", "900", "--peer", "mainland"),
        ["scopes"] = new JsonArray("control"),
    });
    var xferHandled = await worker.StepOnce();
    WCheck(xferHandled is { Kind: MeshWorkKind.Handled, Exit: 0 } && executed.Count == 2
        && executed[1].Args.SequenceEqual(["abort-stale", "--store", "/data/ocean/transfers.sqlite", "--transfer", "tx9", "--min-age", "900",
            "--peer-url", "http://127.0.0.1:1814", "--peer-token-file", "/data/remote-tokens/mainland-transfer-token.txt"]),
        "worker expanded abort-stale --peer via TransferAgents");

    // Missing scope, forbidden verb, and non-owned region are refused without running runner.
    queue.Enqueue(new JsonObject {
        ["request_id"] = "req-2", ["script"] = "shard_group", ["region"] = "ocean",
        ["args"] = new JsonArray("heal", "--region", "ocean", "--finding", "L7"),
    });
    queue.Enqueue(new JsonObject {
        ["request_id"] = "req-3", ["script"] = "shard_group", ["region"] = "ocean",
        ["args"] = new JsonArray("kill", "--region", "ocean"),
        ["scopes"] = new JsonArray("observe", "lifecycle", "control"), ["confirmed"] = true, ["receipt_id"] = "rcpt_12345678",
    });
    queue.Enqueue(new JsonObject {
        ["request_id"] = "req-4", ["script"] = "shard_group", ["region"] = "mainland",
        ["args"] = new JsonArray("status", "--region", "mainland"),
        ["scopes"] = new JsonArray("observe"),
    });
    WCheck((await worker.StepOnce()).Kind == MeshWorkKind.Refused, "missing scopes fails closed");
    WCheck((await worker.StepOnce()).Kind == MeshWorkKind.Refused, "kill refused on receiver");
    WCheck((await worker.StepOnce()).Kind == MeshWorkKind.Refused, "non-owned region refused on receiver");
    WCheck(executed.Count == 2 && replies.Count == 5 && replies[2..].All(r => !r["ok"]!.GetValue<bool>()), "refusals never invoked runner");

    // Loopback TCP RM01 broker round-trip.
    var brokerListener = new TcpListener(IPAddress.Loopback, 0);
    brokerListener.Start();
    var brokerPort = ((IPEndPoint)brokerListener.LocalEndpoint).Port;
    var brokerToken = new string('e', 64);
    JsonObject? receivedReply = null;
    var brokerTask = Task.Run(async () => {
        for (var i = 0; i < 2; i++) {
            using var conn = await brokerListener.AcceptTcpClientAsync();
            var stream = conn.GetStream();
            var buf = new MemoryStream();
            var chunk = new byte[4096];
            Rm01Frame? req = null;
            while (req == null) {
                var n = await stream.ReadAsync(chunk);
                if (n == 0) break;
                buf.Write(chunk, 0, n);
                req = Rm01.TryDecode(buf.ToArray(), out _);
            }
            if (req == null) continue;
            var op = req.Header["op"]!.GetValue<string>();
            if (op == "bsm.next") {
                var payload = new JsonObject {
                    ["ok"] = true,
                    ["request"] = new JsonObject {
                        ["request_id"] = "tcp-1", ["script"] = "shard_group", ["region"] = "ocean",
                        ["args"] = new JsonArray("status", "--region", "ocean"),
                        ["scopes"] = new JsonArray("observe"),
                    },
                };
                await stream.WriteAsync(Rm01.Encode(payload));
            } else if (op == "bsm.reply") {
                receivedReply = req.Header;
                await stream.WriteAsync(Rm01.Encode(new JsonObject { ["ok"] = true }));
            }
        }
    });
    var tcpWorker = new MeshActionWorker(new MeshClient(brokerPort, brokerToken, TimeSpan.FromSeconds(5)), workerRunner, paths, MeshScopes.All, new HashSet<string> { "ocean" }, TimeSpan.FromMilliseconds(200));
    var tcpOutcome = await tcpWorker.StepOnce();
    await brokerTask;
    brokerListener.Stop();
    WCheck(tcpOutcome.Kind == MeshWorkKind.Handled && receivedReply?["request_id"]?.GetValue<string>() == "tcp-1" && receivedReply["ok"]!.GetValue<bool>(), "TCP RM01 broker round-trip succeeded");

    // GaiaConfig is used for gaia_host; missing GaiaConfig fails closed without calling runner.
    var gaiaPaths = paths with { GaiaConfig = "/etc/gaia.json" };
    var gaiaWorker = new MeshActionWorker(broker, workerRunner, gaiaPaths, MeshScopes.All, new HashSet<string> { "ocean" }, TimeSpan.FromMilliseconds(200));
    var beforeGaia = executed.Count;
    queue.Enqueue(new JsonObject {
        ["request_id"] = "req-gaia-ok", ["script"] = "gaia_host",
        ["args"] = new JsonArray("status"), ["scopes"] = new JsonArray("observe"),
    });
    WCheck((await gaiaWorker.StepOnce()).Kind == MeshWorkKind.Handled
        && executed.Count == beforeGaia + 1
        && executed[^1].Args.SequenceEqual(["--config", "/etc/gaia.json", "status"]),
        "gaia_host uses GaiaConfig instead of GroupConfig");
    queue.Enqueue(new JsonObject {
        ["request_id"] = "req-gaia-missing", ["script"] = "gaia_host",
        ["args"] = new JsonArray("status"), ["scopes"] = new JsonArray("observe"),
    });
    WCheck((await worker.StepOnce()).Kind == MeshWorkKind.Refused && executed.Count == beforeGaia + 1,
        "gaia_host refused when GaiaConfig is absent");

    // Confirmed clear-travel-hold appends trusted --apply; unconfirmed or wire-supplied --apply is refused.
    queue.Enqueue(new JsonObject {
        ["request_id"] = "req-hold-ok", ["script"] = "shard_group", ["region"] = "ocean",
        ["args"] = new JsonArray("clear-travel-hold", "--region", "ocean"),
        ["scopes"] = new JsonArray("control"), ["confirmed"] = true, ["receipt_id"] = "rcpt_12345678",
    });
    WCheck((await worker.StepOnce()).Kind == MeshWorkKind.Handled
        && executed[^1].Args.SequenceEqual(["--config", "/etc/group.json", "clear-travel-hold", "--region", "ocean", "--apply"]),
        "confirmed clear-travel-hold appends --apply");
    var afterHold = executed.Count;
    queue.Enqueue(new JsonObject {
        ["request_id"] = "req-hold-wire-apply", ["script"] = "shard_group", ["region"] = "ocean",
        ["args"] = new JsonArray("clear-travel-hold", "--region", "ocean", "--apply"),
        ["scopes"] = new JsonArray("control"), ["confirmed"] = true, ["receipt_id"] = "rcpt_12345678",
    });
    queue.Enqueue(new JsonObject {
        ["request_id"] = "req-hold-unconfirmed", ["script"] = "shard_group", ["region"] = "ocean",
        ["args"] = new JsonArray("clear-travel-hold", "--region", "ocean"),
        ["scopes"] = new JsonArray("control"),
    });
    WCheck((await worker.StepOnce()).Kind == MeshWorkKind.Refused
        && (await worker.StepOnce()).Kind == MeshWorkKind.Refused
        && executed.Count == afterHold, "wire --apply and unconfirmed clear-travel-hold refused");

    // Null localRegions fails closed for region-scoped actions; empty set refuses region-scoped while allowing region-less status.
    var nullOwnerWorker = new MeshActionWorker(broker, workerRunner, paths, MeshScopes.All, localRegions: null, TimeSpan.FromMilliseconds(200));
    queue.Enqueue(new JsonObject {
        ["request_id"] = "req-null-xfer", ["script"] = "transfer_agent", ["region"] = "ocean",
        ["args"] = new JsonArray("stuck"), ["scopes"] = new JsonArray("observe"),
    });
    queue.Enqueue(new JsonObject {
        ["request_id"] = "req-null-group", ["script"] = "shard_group", ["region"] = "ocean",
        ["args"] = new JsonArray("status", "--region", "ocean"), ["scopes"] = new JsonArray("observe"),
    });
    WCheck((await nullOwnerWorker.StepOnce()).Kind == MeshWorkKind.Refused
        && (await nullOwnerWorker.StepOnce()).Kind == MeshWorkKind.Refused
        && executed.Count == afterHold, "null localRegions fails closed for region-scoped actions");

    var emptyOwnerWorker = new MeshActionWorker(broker, workerRunner, paths, MeshScopes.All, new HashSet<string>(), TimeSpan.FromMilliseconds(200));
    queue.Enqueue(new JsonObject {
        ["request_id"] = "req-empty-region", ["script"] = "shard_group", ["region"] = "ocean",
        ["args"] = new JsonArray("status", "--region", "ocean"), ["scopes"] = new JsonArray("observe"),
    });
    queue.Enqueue(new JsonObject {
        ["request_id"] = "req-empty-groupless", ["script"] = "shard_group",
        ["args"] = new JsonArray("status"), ["scopes"] = new JsonArray("observe"),
    });
    WCheck((await emptyOwnerWorker.StepOnce()).Kind == MeshWorkKind.Refused
        && (await emptyOwnerWorker.StepOnce()).Kind == MeshWorkKind.Handled
        && executed.Count == afterHold + 1, "empty localRegions refuses region-scoped but allows region-less status");

    // bsm.reply Ok=false reports MeshWorkKind.Error for both executed (no retry) and refused actions.
    var replyRejectBroker = new FakeMeshClient((op, _) => {
        if (op == "bsm.next") return new MeshReply(true, null, new JsonObject { ["ok"] = true, ["request"] = queue.Dequeue() }, []);
        return new MeshReply(false, "reply dropped", new JsonObject { ["ok"] = false, ["error"] = "reply dropped" }, []);
    });
    var rejectWorker = new MeshActionWorker(replyRejectBroker, workerRunner, paths, MeshScopes.All, new HashSet<string> { "ocean" }, TimeSpan.FromMilliseconds(200));
    var beforeReject = executed.Count;
    queue.Enqueue(new JsonObject {
        ["request_id"] = "req-reply-fail-ok", ["script"] = "shard_group", ["region"] = "ocean",
        ["args"] = new JsonArray("status", "--region", "ocean"), ["scopes"] = new JsonArray("observe"),
    });
    var failHandled = await rejectWorker.StepOnce();
    WCheck(failHandled is { Kind: MeshWorkKind.Error, Exit: 0 } && (failHandled.Detail?.Contains("reply dropped") ?? false) && executed.Count == beforeReject + 1,
        "rejected bsm.reply after execution reports Error preserving Exit=0 without re-running");
    queue.Enqueue(new JsonObject {
        ["request_id"] = "req-reply-fail-ref", ["script"] = "shard_group", ["region"] = "ocean",
        ["args"] = new JsonArray("kill", "--region", "ocean"), ["scopes"] = new JsonArray("observe", "lifecycle", "control"),
        ["confirmed"] = true, ["receipt_id"] = "rcpt_12345678",
    });
    var failRefused = await rejectWorker.StepOnce();
    WCheck(failRefused.Kind == MeshWorkKind.Error && (failRefused.Detail?.Contains("reply dropped") ?? false) && executed.Count == beforeReject + 1,
        "rejected bsm.reply after refusal reports Error");

    Console.WriteLine($"Mesh action worker tests passed ({workerAssertions} assertions).");
}

// ---- RegionPlacement ----
{
    var placeAssertions = 0;
    void LCheck(bool cond, string name) { placeAssertions++; if (!cond) throw new Exception("Placement failed: " + name); }
    var now = DateTimeOffset.Parse("2026-06-01T12:00:00Z");
    var hosts = new[] {
        new MeshHostMetrics("box1", true, true, true, 2, 1024, 10000, new HashSet<int> { 1714 }),
        new MeshHostMetrics("box2", true, false, false, 8, 8192, 60000, new HashSet<int> { 1720 }),
        new MeshHostMetrics("box3", true, false, false, 8, 8192, 60000, new HashSet<int> { 1730 }),
        new MeshHostMetrics("down", false, false, true, 16, 16384, 100000, new HashSet<int>()),
    };
    var empty = new RegionDemand("ocean", "box1", 0, 1, 512, 2000, [1730]);
    var proposal = RegionPlacement.Evaluate(empty, hosts, [empty], now);
    LCheck(proposal is { Verdict: PlacementVerdict.Benefits, ToHostId: "box2", OperatorApprovalRequired: true } && RegionPlacement.VerdictName(proposal.Verdict) == "benefits",
        "benefits proposal picks box2 (box3 collides on port 1730)");
    LCheck(RegionPlacement.Evaluate(empty with { CurrentHostId = "down" }, hosts, [empty], now).Verdict == PlacementVerdict.Unknown, "offline host => unknown");
    LCheck(RegionPlacement.Evaluate(empty with { Players = null }, hosts, [empty], now).Verdict == PlacementVerdict.Unknown, "missing players => unknown");
    LCheck(RegionPlacement.Evaluate(empty with { Players = 2 }, hosts, [empty], now).Verdict == PlacementVerdict.DoesNotBenefit, "players online => stay");
    LCheck(RegionPlacement.Evaluate(empty with { IsSingleton = true }, hosts, [empty], now).Verdict == PlacementVerdict.DoesNotBenefit, "singleton => stay");
    LCheck(RegionPlacement.Evaluate(empty with { IsGateway = true }, hosts, [empty], now).Verdict == PlacementVerdict.DoesNotBenefit, "gateway requires relay on target");
    LCheck(RegionPlacement.Evaluate(empty with { LastMovedAt = now - TimeSpan.FromMinutes(10) }, hosts, [empty], now).Verdict == PlacementVerdict.DoesNotBenefit, "cooldown => stay");
    var pairA = empty with { SharedFileGroup = "shared-prefs" };
    var pairB = empty with { RegionId = "desert", SharedFileGroup = "shared-prefs", RequiredPorts = [1740] };
    LCheck(RegionPlacement.Evaluate(pairA, hosts, [pairA, pairB], now).Verdict == PlacementVerdict.DoesNotBenefit, "shared-file group => stay");
    var pairAStorageOnly = pairA with { StorageBackedSharedGroup = true };
    LCheck(RegionPlacement.Evaluate(pairAStorageOnly, hosts, [pairAStorageOnly, pairB], now) is { Verdict: PlacementVerdict.DoesNotBenefit, OperatorApprovalRequired: true },
        "shared-file group with only one storage-backed peer => stay");
    var pairBStorage = pairB with { StorageBackedSharedGroup = true };
    LCheck(RegionPlacement.Evaluate(pairAStorageOnly, hosts, [pairAStorageOnly, pairBStorage], now) is { Verdict: PlacementVerdict.Benefits, ToHostId: "box2", OperatorApprovalRequired: true },
        "shared-file group with both storage-backed peers => eligible with operator approval");
    var pairCUnbacked = empty with { RegionId = "tundra", SharedFileGroup = "shared-prefs", RequiredPorts = [1741], StorageBackedSharedGroup = false };
    LCheck(RegionPlacement.Evaluate(pairAStorageOnly, hosts, [pairAStorageOnly, pairBStorage, pairCUnbacked], now) is { Verdict: PlacementVerdict.DoesNotBenefit, OperatorApprovalRequired: true },
        "shared-file group with third non-storage-backed peer on same host => stay");
    var strict = new PlacementPolicy(MinScoreImprovement: 0.99);
    LCheck(RegionPlacement.Evaluate(empty, hosts, [empty], now, strict).Verdict == PlacementVerdict.DoesNotBenefit, "hysteresis blocks small delta");
    var tied = empty with { RequiredPorts = [1799] };
    LCheck(RegionPlacement.Evaluate(tied, hosts, [tied], now).ToHostId == "box2", "deterministic tie-break picks box2 over box3");
    var planned = RegionPlacement.Plan([pairB, empty], hosts, now);
    LCheck(planned.Select(p => p.RegionId).SequenceEqual(["desert", "ocean"]), "Plan returns deterministic sorted order");

    // RegionMovePlanner
    var singleTopo = MeshConfig.ParseGroupJson("""{"group":"g","regions":[{"id":"mainland","port":1714}]}""");
    LCheck(!RegionMovePlanner.Build(singleTopo, "mainland", "box2").Allowed, "move-plan refuses single-host");
    var moveTopo = MeshConfig.ParseGroupJson("""
        {
          "group": "earth",
          "host_id": "box1",
          "mainland": "mainland",
          "relay_port": 1750,
          "gate": "gateway",
          "hosts": {
            "box1": { "primary": true, "roles": ["relay"] },
            "box2": { "peer_id": "peer-box2" },
            "box3": {}
          },
          "regions": [
            { "id": "mainland", "kind": "SURFACE", "port": 1714, "transfer_port": 1814 },
            { "id": "gateway", "kind": "GATEWAY", "port": 1716, "transfer_port": 1816 },
            { "id": "ocean", "kind": "SURFACE", "host": "box2", "port": 1720, "transfer_port": 1820 }
          ]
        }
        """);
    var goodMove = RegionMovePlanner.Build(moveTopo, "mainland", "box2");
    LCheck(goodMove is { Allowed: true, FromHostId: "box1", ToHostId: "box2", OperatorApprovalRequired: true }
        && goodMove.Steps.Count == 6
        && goodMove.Steps[1].Contains("wait until") && goodMove.Steps[1].Contains("transfer-agent-stop") && goodMove.Steps[1].Contains("WAL")
        && goodMove.Steps[2].Contains("shard_group setup") && goodMove.Steps[2].Contains("transfer-agent-stop") && goodMove.Steps[2].Contains("setup token")
        && goodMove.Steps[3].Contains("Copy") && goodMove.Steps[3].Contains("-wal/-shm")
        && goodMove.Steps[4].Contains("transfer-agent-start") && goodMove.Steps[4].Contains("running")
        && goodMove.Steps[4].IndexOf("transfer-agent-start", StringComparison.Ordinal) < goodMove.Steps[4].IndexOf("enrol", StringComparison.Ordinal)
        && goodMove.Warnings.Any(w => w.Contains("version and epoch"))
        && goodMove.Warnings.Any(w => w.Contains("shared-prefs"))
        && goodMove.Warnings.Any(w => w.Contains("tunnels")),
        "move-plan happy path stops/restarts target transfer agent around copy, waits for stop/WAL, and emits advisory warnings");
    var noTransferTopo = MeshConfig.ParseGroupJson("""
        {
          "group": "plain",
          "host_id": "box1",
          "hosts": { "box1": { "primary": true }, "box2": { "peer_id": "peer-box2" } },
          "regions": [ { "id": "mainland", "port": 1714 }, { "id": "ocean", "host": "box2", "port": 1720 } ]
        }
        """);
    var noXferMove = RegionMovePlanner.Build(noTransferTopo, "mainland", "box2");
    LCheck(noXferMove.Allowed && noXferMove.Steps.All(s => !s.Contains("transfer-agent") && !s.Contains("transfers.sqlite") && !s.Contains("enrol")),
        "move-plan omits transfer steps when group has no transfers");
    LCheck(RegionMovePlanner.Build(moveTopo, "missing", "box2").Refusal!.Contains("unknown region"), "move-plan refuses unknown region");
    LCheck(RegionMovePlanner.Build(moveTopo, "mainland", "missing").Refusal!.Contains("unknown target host"), "move-plan refuses unknown host");
    LCheck(RegionMovePlanner.Build(moveTopo, "ocean", "box2").Refusal!.Contains("already hosted"), "move-plan refuses same host");
    LCheck(RegionMovePlanner.Build(moveTopo, "mainland", "box3").Refusal!.Contains("peer_id"), "move-plan refuses target without peer_id");
    LCheck(RegionMovePlanner.Build(moveTopo, "gateway", "box2").Refusal!.Contains("relay role"), "move-plan refuses gateway move off relay host");
    Console.WriteLine($"Region placement tests passed ({placeAssertions} assertions).");
}

// ---- MeshPhpPin & MeshPhpInstaller ----
{
    var pinAssertions = 0;
    void ICheck(bool cond, string name) { pinAssertions++; if (!cond) throw new Exception("PHP installer failed: " + name); }
    void IThrows<T>(Action action, string name) where T : Exception {
        try { action(); } catch (T) { pinAssertions++; return; }
        throw new Exception("PHP installer did not reject: " + name);
    }
    const string validHash = "48dc7691fd204713785e348f1556abf799524ef53694d5b237de388342dbe397";
    const string ntsUrl = "https://downloads.php.net/~windows/releases/archives/php-8.6.1-nts-Win32-vs18-x64.zip";
    const string tsUrl = "https://downloads.php.net/~windows/releases/php-8.6.1-Win32-vs18-x64.zip";
    var goodJson = $$"""{"schema":1,"version":"8.6.1","platform":"win-x64","url":"{{ntsUrl}}","sha256":"{{validHash}}"}""";
    var parsedPin = MeshPhpPin.Read(goodJson);
    ICheck(parsedPin is { Schema: 1, Version: "8.6.1", Platform: "win-x64", Url: ntsUrl, Sha256: validHash }, "valid nts pin");
    ICheck(MeshPhpPin.Read(goodJson.Replace(ntsUrl, tsUrl)).Url == tsUrl, "valid ts pin");
    IThrows<InvalidDataException>(() => MeshPhpPin.Read(goodJson.Replace("https://", "http://")), "http rejected");
    IThrows<InvalidDataException>(() => MeshPhpPin.Read(goodJson.Replace("downloads.php.net", "evil.example")), "wrong host rejected");
    IThrows<InvalidDataException>(() => MeshPhpPin.Read(goodJson.Replace("/archives/", "/archives/../evil/")), "traversal url rejected");
    IThrows<InvalidDataException>(() => MeshPhpPin.Read(goodJson.Replace("downloads.php.net", "user:pass@downloads.php.net")), "userinfo rejected");
    IThrows<InvalidDataException>(() => MeshPhpPin.Read(goodJson.Replace("downloads.php.net", "downloads.php.net:444")), "non-default port rejected");
    IThrows<InvalidDataException>(() => MeshPhpPin.Read(goodJson.Replace("8.6.1", "8.5.9")), "PHP < 8.6 rejected");
    IThrows<InvalidDataException>(() => MeshPhpPin.Read(goodJson.Replace("win-x64", "linux-x64")), "wrong platform rejected");
    IThrows<InvalidDataException>(() => MeshPhpPin.Read(goodJson.Replace(validHash, "ABCD" + validHash[4..])), "uppercase/bad sha256 rejected");
    IThrows<InvalidDataException>(() => MeshPhpPin.Read("""{"schema":1,"Schema":1}"""), "duplicate case-insensitive keys rejected");

    static byte[] BuildZip(params (string Name, string Content)[] entries) {
        using var ms = new MemoryStream();
        using (var zip = new System.IO.Compression.ZipArchive(ms, System.IO.Compression.ZipArchiveMode.Create, true)) {
            foreach (var (name, content) in entries) {
                var e = zip.CreateEntry(name);
                using var w = new StreamWriter(e.Open(), Encoding.ASCII);
                w.Write(content);
            }
        }
        return ms.ToArray();
    }
    var phpState = Path.Combine(Path.GetTempPath(), "mesh-php-inst-" + Guid.NewGuid().ToString("N"));
    Directory.CreateDirectory(phpState);
    try {
        var goodZip = BuildZip(("php.exe", "fake-exe"), ("ext/php_sodium.dll", "fake-sodium"));
        var goodSha = Convert.ToHexString(System.Security.Cryptography.SHA256.HashData(goodZip)).ToLowerInvariant();
        var pin = new MeshPhpPin(1, "8.6.1", "win-x64", ntsUrl, goodSha);
        var downloads = 0;
        Task FakeDownload(string _, string dest, CancellationToken __) {
            downloads++;
            return File.WriteAllBytesAsync(dest, goodZip);
        }
        var exe = await MeshPhpInstaller.Ensure(pin, phpState, FakeDownload);
        ICheck(downloads == 1 && File.Exists(exe) && File.Exists(Path.Combine(Path.GetDirectoryName(exe)!, MeshPhpInstaller.ReceiptFile)), "downloaded and extracted");
        var ini = File.ReadAllText(Path.Combine(Path.GetDirectoryName(exe)!, "php.ini"));
        ICheck(ini.Contains("extension=sodium"), "php.ini enables sodium");
        var cached = await MeshPhpInstaller.Ensure(pin, phpState, FakeDownload);
        ICheck(cached == exe && downloads == 1, "second Ensure reuses cached install");

        // Tampered receipt forces clean re-download.
        File.WriteAllText(Path.Combine(Path.GetDirectoryName(exe)!, MeshPhpInstaller.ReceiptFile), "{bad");
        ICheck(MeshPhpInstaller.InstalledExecutable(phpState, pin) == null, "corrupt receipt ignored");
        var repaired = await MeshPhpInstaller.Ensure(pin, phpState, FakeDownload);
        ICheck(repaired == exe && downloads == 2, "corrupt receipt triggers re-download");

        // SHA-256 mismatch leaves no part, staging, or target folder behind.
        var badDir = Path.Combine(phpState, "mismatch");
        var mismatchCaught = false;
        try {
            await MeshPhpInstaller.Ensure(pin with { Sha256 = new string('0', 64) }, badDir, FakeDownload);
        } catch (InvalidDataException) { mismatchCaught = true; }
        ICheck(mismatchCaught && MeshPhpInstaller.InstalledExecutable(badDir, pin) == null
            && !Directory.EnumerateFileSystemEntries(Path.Combine(badDir, MeshPhpInstaller.InstallFolder)).Any(), "hash mismatch cleans up");

        // Unsafe zip entries and missing ext/php_sodium.dll rejected.
        foreach (var (badZip, why) in new[] {
            (BuildZip(("../evil.txt", "x"), ("php.exe", "x"), ("ext/php_sodium.dll", "x")), "zip-slip"),
            (BuildZip(("C:evil.txt", "x"), ("php.exe", "x"), ("ext/php_sodium.dll", "x")), "drive-letter"),
            (BuildZip(("php.exe", "x")), "missing sodium dll"),
        }) {
            var badZipPath = Path.Combine(phpState, Guid.NewGuid().ToString("N") + ".zip");
            var extractDir = Path.Combine(phpState, "ex-" + Guid.NewGuid().ToString("N"));
            File.WriteAllBytes(badZipPath, badZip);
            IThrows<InvalidDataException>(() => MeshPhpInstaller.ExtractVerifiedZip(badZipPath, extractDir), why);
        }

        // Concurrent Ensure callers serialize the commit and keep a single clean installation.
        var raceDir = Path.Combine(phpState, "race");
        var raceCount = 0;
        var raceReady = new TaskCompletionSource(TaskCreationOptions.RunContinuationsAsynchronously);
        async Task BarrierDownload(string _, string dest, CancellationToken __) {
            if (Interlocked.Increment(ref raceCount) == 4) raceReady.TrySetResult();
            await raceReady.Task;
            await File.WriteAllBytesAsync(dest, goodZip);
        }
        var raceResults = await Task.WhenAll(Enumerable.Range(0, 4).Select(_ => Task.Run(() => MeshPhpInstaller.Ensure(pin, raceDir, BarrierDownload))));
        ICheck(raceResults.Distinct().Count() == 1 && MeshPhpInstaller.InstalledExecutable(raceDir, pin) == raceResults[0],
            "concurrent Ensure callers converge on one valid installation");
        var raceLeftovers = Directory.EnumerateFileSystemEntries(Path.Combine(raceDir, MeshPhpInstaller.InstallFolder))
            .Select(Path.GetFileName).ToList();
        ICheck(!raceLeftovers.Any(name => name != null && (name.StartsWith(".staging-", StringComparison.Ordinal) || name.StartsWith(".stale-", StringComparison.Ordinal))),
            "concurrent Ensure leaves no staging or stale folders: " + string.Join(",", raceLeftovers));
    } finally { Directory.Delete(phpState, true); }
    Console.WriteLine($"Mesh PHP installer tests passed ({pinAssertions} assertions).");
}

// ---- MeshConfig & MeshControlClient ----
{
    var cfgAssertions = 0;
    void CCheck(bool cond, string name) { cfgAssertions++; if (!cond) throw new Exception("Config/control failed: " + name); }
    void CThrows<T>(Action action, string name) where T : Exception {
        try { action(); } catch (T) { cfgAssertions++; return; }
        throw new Exception("Config/control did not reject: " + name);
    }
    async Task CThrowsAsync<T>(Func<Task> action, string name) where T : Exception {
        try { await action(); } catch (T) { cfgAssertions++; return; }
        throw new Exception("Config/control did not reject async: " + name);
    }

    var single = MeshConfig.ParseGroupJson("""{"group":"g","regions":[{"id":"mainland","port":1714,"transfer_port":1814},{"id":"ocean","port":1715}]}""");
    CCheck(!single.IsMultiHost && !single.HasRemoteRegions && single.LocalRegionIds().SetEquals(["mainland", "ocean"])
        && single.RequiredTunnels(out var singleProblems).Count == 0 && singleProblems.Count == 0, "single-host topology stays plain");

    var multiJson = """
        {
          "group": "earth",
          "host_id": "box1",
          "hosts": {
            "box1": { "primary": true, "doorman_port": 1700, "roles": ["coordinator", "relay"] },
            "box2": { "peer_id": "peer-box2", "public_host": "box2.example", "doorman_port": 1701 },
            "box3": { "doorman_port": 1702 }
          },
          "regions": [
            { "id": "mainland", "port": 1714, "transfer_port": 1814 },
            { "id": "ocean", "host": "box2", "port": 1720, "transfer_port": 1820 },
            { "id": "desert", "host": "box3", "port": 1730 }
          ]
        }
        """;
    var box1 = MeshConfig.ParseGroupJson(multiJson);
    CCheck(box1.IsMultiHost && box1.HasRemoteRegions && box1.LocalRegionIds().SetEquals(["mainland"]), "box1 owns only hostless primary region");
    var box2 = MeshConfig.ParseGroupJson(multiJson, envHostId: "box2");
    CCheck(box2.LocalHostId == "box2" && box2.LocalRegionIds().SetEquals(["ocean"]), "CIV13_HOST_ID overrides host_id");
    var map = box1.ToRegionMap(
        new Dictionary<string, string> { ["ocean"] = "/data/ocean/transfers.sqlite" },
        new Dictionary<string, Civ13.ServerManagement.Manager.TransferAgentEndpoint> {
            ["desert"] = new("http://127.0.0.1:1830/", "/tok/desert.txt"),
        });
    CCheck(map.ResolveRegion("mainland").IsRemote == false && map.ResolveRegion("ocean") == (true, "box2", "peer-box2")
        && map.ResolveRegion("desert") == (true, "box3", null), "ToRegionMap omits unpaired host peer_id so it fails closed");
    CCheck(map.RegionForStore("/data/ocean/transfers.sqlite") == "ocean", "ToRegionMap inverts transferStores");
    CCheck(map.RegionForAgentUrl("HTTP://127.0.0.1:1820/") == "ocean"
        && map.RegionForAgentUrl("http://127.0.0.1:1830") == "desert"
        && map.RegionForAgentUrl("http://127.0.0.1:1999") == null, "ToRegionMap populates RegionForAgentUrl from TransferPort and transferAgents");
    var tunnels = box1.RequiredTunnels(out var tProblems);
    CCheck(tunnels.Select(t => $"{t.Purpose}:{t.RegionId}:{t.LocalPort}").SequenceEqual(["doorman:box2:1701", "game:ocean:1720", "transfer:ocean:1820"]),
        "RequiredTunnels emits sorted game/transfer/doorman tunnels");
    CCheck(tProblems.Count == 2 && tProblems.Any(p => p.Contains("desert")) && tProblems.Any(p => p.Contains("box3")),
        "unpaired remote region and doorman reported as problems");

    var dupJson = """
        {
          "host_id": "box1",
          "hosts": { "box1": { "primary": true }, "box2": { "peer_id": "peer-box2" } },
          "regions": [
            { "id": "mainland", "port": 1714 },
            { "id": "ocean", "host": "box2", "port": 1714, "transfer_port": 1820 }
          ]
        }
        """;
    var dupTunnels = MeshConfig.ParseGroupJson(dupJson).RequiredTunnels(out var dupProblems);
    CCheck(dupProblems.Any(p => p.Contains("duplicate port 1714")) && dupTunnels.Select(t => t.LocalPort).SequenceEqual([1820]),
        "duplicate port reported and excluded from tunnels");

    var relayJson = """
        {
          "group": "earth",
          "host_id": "box2",
          "mainland": "mainland",
          "relay_port": 1750,
          "hosts": {
            "box1": { "primary": true, "peer_id": "peer-box1", "roles": ["relay"] },
            "box2": { "peer_id": "peer-box2" }
          },
          "regions": [
            { "id": "mainland", "port": 1714 },
            { "id": "ocean", "host": "box2", "port": 1720 }
          ]
        }
        """;
    var nonRelayTunnels = MeshConfig.ParseGroupJson(relayJson).RequiredTunnels(out var nrProblems);
    CCheck(nrProblems.Count == 0 && nonRelayTunnels.Any(t => t.Purpose == "relay_control" && t.RegionId == "relay" && t.LocalPort == 1751 && t.PeerId == "peer-box1"),
        "relay_control tunnel emitted on non-relay host with default port relay_port+1");
    var relayHostTunnels = MeshConfig.ParseGroupJson(relayJson, envHostId: "box1").RequiredTunnels(out var rhProblems);
    CCheck(rhProblems.Count == 0 && relayHostTunnels.All(t => t.Purpose != "relay_control"),
        "relay_control tunnel omitted on relay host");
    var unpairedRelayJson = """
        {
          "host_id": "box2",
          "relay_port": 1750,
          "relay_control_port": 1755,
          "hosts": { "box1": { "primary": true, "roles": ["relay"] }, "box2": {} },
          "regions": [ { "id": "mainland", "port": 1714 } ]
        }
        """;
    var unpairedRelayTunnels = MeshConfig.ParseGroupJson(unpairedRelayJson).RequiredTunnels(out var urProblems);
    CCheck(unpairedRelayTunnels.Count == 0 && urProblems.Any(p => p.Contains("relay control port 1755") && p.Contains("peer_id")),
        "missing relay host peer_id reported as problem");
    var dupRelayJson = """
        {
          "host_id": "box2",
          "relay_port": 1750,
          "relay_control_port": 1714,
          "hosts": { "box1": { "primary": true, "peer_id": "peer-box1", "roles": ["relay"] }, "box2": {} },
          "regions": [ { "id": "mainland", "port": 1714 } ]
        }
        """;
    var dupRelayTunnels = MeshConfig.ParseGroupJson(dupRelayJson).RequiredTunnels(out var drProblems);
    CCheck(dupRelayTunnels.Count == 0 && drProblems.Any(p => p.Contains("duplicate port 1714")),
        "duplicate relay_control port reported and excluded");
    var singleRelay = MeshConfig.ParseGroupJson("""{"group":"g","relay_port":1750,"regions":[{"id":"mainland","port":1714}]}""");
    CCheck(singleRelay.RequiredTunnels(out var srProblems).Count == 0 && srProblems.Count == 0,
        "single-host with relay_port emits no tunnels");
    var autoRelayJson = """
        {
          "group": "earth",
          "host_id": "box2",
          "mainland": "mainland",
          "relay_port": "auto",
          "hosts": {
            "box1": { "primary": true, "peer_id": "peer-box1", "roles": ["relay"] },
            "box2": { "peer_id": "peer-box2" }
          },
          "regions": [
            { "id": "mainland", "port": 1714 },
            { "id": "ocean", "host": "box2", "port": 1720 }
          ]
        }
        """;
    var autoRelay = MeshConfig.ParseGroupJson(autoRelayJson);
    var autoTunnels = autoRelay.RequiredTunnels(out var autoProblems);
    CCheck(autoRelay.RelayPortAuto && autoRelay.RelayPort == null && autoRelay.IsMultiHost
        && autoRelay.LocalRegionIds().SetEquals(["ocean"])
        && autoRelay.ToRegionMap().ResolveRegion("mainland") == (true, "box1", "peer-box1")
        && autoTunnels.All(t => t.Purpose != "relay_control")
        && autoProblems.Any(p => p.Contains("relay_port") && p.Contains("auto")),
        "relay_port 'auto' parses cleanly and reports allocation warning on non-relay host");
    CThrows<InvalidDataException>(() => MeshConfig.ParseGroupJson("""{"relay_port":"bad","regions":[]}"""), "invalid relay_port string rejected");

    CThrows<InvalidDataException>(() => MeshConfig.ParseGroupJson("""{"hosts":{"a":{"primary":true},"b":{"primary":true}},"regions":[]}"""), "multiple primaries rejected");
    CThrows<InvalidDataException>(() => MeshConfig.ParseGroupJson("""{"hosts":{"a":{"primary":true}},"regions":[{"id":"x","host":"missing"}]}"""), "unknown region host rejected");
    CThrows<InvalidDataException>(() => MeshConfig.ParseGroupJson("""{"hosts":{"a":{"doorman_port":80}},"regions":[]}"""), "privileged doorman port rejected");

    // MeshControlClient
    var lastOp = "";
    JsonObject? lastFields = null;
    var controlFake = new FakeMeshClient((op, fields) => {
        lastOp = op;
        lastFields = fields;
        return op switch {
            "bsm.hello" => new MeshReply(true, null, new JsonObject { ["ok"] = true, ["version"] = "0.1.0" }, []),
            "doctor" => new MeshReply(true, null, new JsonObject { ["ok"] = true }, []),
            "bsm.peers" => new MeshReply(true, null, new JsonObject {
                ["ok"] = true,
                ["peers"] = new JsonArray(new JsonObject {
                    ["peer_id"] = "peer-box2", ["label"] = "Box 2", ["connected"] = true,
                    ["scopes"] = new JsonArray("observe", "control"), ["last_seen_unix"] = 1798000000L,
                }),
            }, []),
            "bsm.pair.begin" => new MeshReply(true, null, new JsonObject {
                ["ok"] = true, ["token"] = "tok-abc123", ["expires_unix"] = 1798000300L, ["scopes"] = new JsonArray("observe"),
            }, []),
            "bsm.pair.accept" => new MeshReply(true, null, new JsonObject { ["ok"] = true }, []),
            "bsm.revoke" => new MeshReply(true, null, new JsonObject { ["ok"] = true }, []),
            "bsm.estop" => new MeshReply(true, null, new JsonObject { ["ok"] = true }, []),
            "bsm.tunnels" => new MeshReply(true, null, new JsonObject {
                ["ok"] = true,
                ["tunnels"] = new JsonArray(new JsonObject {
                    ["purpose"] = "game", ["region"] = "ocean", ["peer_id"] = "peer-box2",
                    ["local_port"] = 1720, ["remote_port"] = 1720, ["active"] = true,
                }),
            }, []),
            "bsm.metrics" => fields?["peer"]?.GetValue<string>() == "peer-box2"
                ? new MeshReply(true, null, new JsonObject {
                    ["ok"] = true, ["host_id"] = "box2", ["peer_id"] = "peer-box2", ["online"] = true,
                    ["is_primary"] = false, ["has_relay"] = false,
                    ["free_cores"] = 8, ["logical_cores"] = 16,
                    ["cpu_utilization_pct"] = 50.0, ["thermal_celsius"] = 48.5, ["battery_pct"] = 95,
                    ["free_memory_mb"] = 8192.5, ["total_memory_mb"] = 16384, ["free_disk_mb"] = 60000,
                    ["used_ports"] = new JsonArray(1720),
                }, [])
                : new MeshReply(true, null, new JsonObject {
                    ["ok"] = true, ["host_id"] = "box1", ["peer_id"] = "peer-box1", ["online"] = true,
                    ["is_primary"] = true, ["has_relay"] = true,
                    ["free_cores"] = 1.5, ["logical_cores"] = 4,
                    ["cpu_utilization_pct"] = 62.5, ["thermal_celsius"] = 71.0, ["battery_pct"] = 100,
                    ["free_memory_mb"] = 1024, ["total_memory_mb"] = 8192, ["free_disk_mb"] = 8192,
                    ["used_ports"] = new JsonArray(1714),
                }, []),
            "bsm.panel.snapshot" => new MeshReply(true, null, new JsonObject {
                ["ok"] = true, ["schema"] = "bsm.panel.v1", ["host_id"] = fields?["peer"]?.GetValue<string>() == "peer-box2" ? "box2" : "box1",
                ["peer_id"] = fields?["peer"]?.GetValue<string>() == "peer-box2" ? "peer-box2" : "peer-box1",
                ["wan_ready"] = true, ["tunnels_active"] = 2, ["provenance"] = "measured",
                ["regions"] = new JsonArray(new JsonObject {
                    ["id"] = "ocean", ["name"] = "Ocean", ["run"] = "awake", ["players"] = 3,
                    ["mainland"] = false, ["build"] = "current", ["problems_count"] = 1,
                }),
                ["host_metrics"] = new JsonObject {
                    ["host_id"] = "box1", ["peer_id"] = "peer-box1", ["online"] = true,
                    ["free_cores"] = 1.5, ["free_memory_mb"] = 1024, ["free_disk_mb"] = 8192,
                    ["used_ports"] = new JsonArray(1714),
                },
            }, []),
            "bsm.panel.action" => new MeshReply(true, null, new JsonObject {
                ["ok"] = true, ["action"] = fields?["action"]?.GetValue<string>(),
                ["region_id"] = fields?["region_id"]?.GetValue<string>(),
                ["queued"] = true, ["request_id"] = "pnl-abc123",
            }, []),
            "bsm.storage.sync" => fields?["scope"]?.GetValue<string>() == "savestream" && fields?["direction"]?.GetValue<string>() == "push" && fields?["required_marker"] == null
                ? new MeshReply(false, null, new JsonObject {
                    ["ok"] = false, ["scope"] = "savestream", ["direction"] = "push", ["ready"] = false,
                    ["files_count"] = 0, ["total_bytes"] = 0, ["bytes_transferred"] = 0, ["deduped_bytes"] = 0,
                    ["missing_marker"] = "save_complete.txt", ["provenance"] = "measured",
                }, [])
                : new MeshReply(true, null, new JsonObject {
                    ["ok"] = true, ["scope"] = fields?["scope"]?.GetValue<string>(),
                    ["direction"] = fields?["direction"]?.GetValue<string>(),
                    ["ready"] = true, ["checkpoint_id"] = "chk-0123456789abcdef",
                    ["files_count"] = 3, ["total_bytes"] = 4096L, ["bytes_transferred"] = 2048L,
                    ["deduped_bytes"] = 2048L, ["provenance"] = "measured",
                }, []),
            _ => new MeshReply(false, "nope", new JsonObject(), []),
        };
    });
    var ctrl = new MeshControlClient(controlFake);
    CCheck((await ctrl.Hello()).Ok && (await ctrl.Doctor()).Ok, "hello and doctor");
    var peers = await ctrl.Peers();
    CCheck(peers.Ok && peers.Value!.Count == 1 && peers.Value[0] is { PeerId: "peer-box2", Connected: true }, "peers parsed");
    var localMetrics = await ctrl.Metrics();
    CCheck(localMetrics.Ok && lastOp == "bsm.metrics" && lastFields == null
        && localMetrics.Value is { HostId: "box1", Online: true, IsPrimary: true, HasRelay: true, FreeCores: 1.5, FreeMemoryMb: 1024, FreeDiskMb: 8192, CpuUtilizationPct: 62.5, ThermalCelsius: 71.0, BatteryPct: 100 }
        && localMetrics.Value.UsedPorts.SetEquals([1714]), "local bsm.metrics parsed with live telemetry");
    var peerMetrics = await ctrl.Metrics("peer-box2");
    CCheck(peerMetrics.Ok && lastOp == "bsm.metrics" && lastFields?["peer"]?.GetValue<string>() == "peer-box2"
        && peerMetrics.Value is { HostId: "box2", Online: true, IsPrimary: false, HasRelay: false, FreeCores: 8.0, FreeMemoryMb: 8192.5, FreeDiskMb: 60000, CpuUtilizationPct: 50.0, ThermalCelsius: 48.5, BatteryPct: 95 }
        && peerMetrics.Value.UsedPorts.SetEquals([1720]), "peer bsm.metrics parsed with live telemetry");
    var noFreeCores = MeshControlClient.ParseHostMetrics(new JsonObject {
        ["host_id"] = "", ["peer_id"] = "peer-box3", ["online"] = true,
        ["free_cores"] = null, ["logical_cores"] = 12,
        ["free_memory_mb"] = 4096, ["free_disk_mb"] = 20000,
    }, fallbackHostId: "box3");
    CCheck(noFreeCores is { HostId: "box3", Online: true, FreeCores: null, FreeMemoryMb: 4096, FreeDiskMb: 20000, CpuUtilizationPct: null, ThermalCelsius: null, BatteryPct: null },
        "ParseHostMetrics uses fallbackHostId and keeps free_cores null instead of copying logical_cores");
    var badMetrics = MeshControlClient.ParseHostMetrics(new JsonObject {
        ["peer_id"] = "peer-bad", ["free_cores"] = -1, ["free_memory_mb"] = double.NaN,
        ["cpu_utilization_pct"] = 150.0, ["thermal_celsius"] = 500.0, ["battery_pct"] = 120,
        ["used_ports"] = new JsonArray(0, 70000, 1730, "bad"),
    });
    CCheck(badMetrics is { HostId: "peer-bad", Online: false, FreeCores: null, FreeMemoryMb: null, FreeDiskMb: null, CpuUtilizationPct: null, ThermalCelsius: null, BatteryPct: null }
        && badMetrics.UsedPorts.SetEquals([1730]), "ParseHostMetrics fails closed on omitted online and sanitizes invalid values");
    var pairPubKey = Convert.ToBase64String(Enumerable.Range(1, 32).Select(i => (byte)i).ToArray());
    var offer = await ctrl.PairBegin([MeshScopes.Observe], 300);
    CCheck(offer.Ok && offer.Value!.Token == "tok-abc123" && lastOp == "bsm.pair.begin", "pair-begin parsed");
    CCheck((await ctrl.PairAccept("tok-abc123", "10.0.0.2:7777", [MeshScopes.Observe], pairPubKey)).Ok
        && lastOp == "bsm.pair.accept"
        && lastFields?["pairing_token"]?.GetValue<string>() == "tok-abc123"
        && lastFields?["public_key_b64"]?.GetValue<string>() == pairPubKey
        && !lastFields.ContainsKey("token"), "pair-accept sends pairing_token and public_key_b64 separately from IPC token");
    // Real loopback TCP RM01 test verifies both distinct tokens and public_key_b64 survive MeshClient.Request's merge.
    var pairListener = new TcpListener(IPAddress.Loopback, 0);
    pairListener.Start();
    var pairPort = ((IPEndPoint)pairListener.LocalEndpoint).Port;
    var pairIpcToken = new string('d', 64);
    const string pairOpToken = "pair-secret-token-xyz";
    JsonObject? pairHeader = null;
    var pairServer = Task.Run(async () => {
        using var conn = await pairListener.AcceptTcpClientAsync();
        var stream = conn.GetStream();
        var buf = new MemoryStream();
        var chunk = new byte[4096];
        Rm01Frame? req = null;
        while (req == null) {
            var n = await stream.ReadAsync(chunk);
            if (n == 0) break;
            buf.Write(chunk, 0, n);
            req = Rm01.TryDecode(buf.ToArray(), out _);
        }
        pairHeader = req?.Header;
        await stream.WriteAsync(Rm01.Encode(new JsonObject { ["ok"] = true }));
    });
    var tcpPairClient = new MeshControlClient(new MeshClient(pairPort, pairIpcToken, TimeSpan.FromSeconds(5)));
    var tcpPairRes = await tcpPairClient.PairAccept(pairOpToken, "10.0.0.2:7777", [MeshScopes.Observe], pairPubKey);
    await pairServer;
    pairListener.Stop();
    CCheck(tcpPairRes.Ok
        && pairHeader?["op"]?.GetValue<string>() == "bsm.pair.accept"
        && pairHeader["token"]?.GetValue<string>() == pairIpcToken
        && pairHeader["pairing_token"]?.GetValue<string>() == pairOpToken
        && pairHeader["public_key_b64"]?.GetValue<string>() == pairPubKey,
        "TCP RM01 PairAccept preserves IPC token, pairing_token, and public_key_b64");
    CCheck((await ctrl.Revoke("peer-box2")).Ok && lastOp == "bsm.revoke", "revoke ok");
    CCheck((await ctrl.EmergencyStop("maintenance")).Ok && lastFields?["reason"]?.GetValue<string>() == "maintenance", "estop ok");
    var synced = await ctrl.SyncTunnels([
        new MeshTunnelSpec("game", "ocean", "box2", "peer-box2", 1720, 1720),
        new MeshTunnelSpec("relay_control", "relay", "box1", "peer-box1", 1751, 1751),
    ]);
    CCheck(synced.Ok && synced.Value!.Count == 1 && synced.Value[0].Active && lastFields?["action"]?.GetValue<string>() == "sync", "tunnels sync ok (including relay_control)");
    CCheck((await ctrl.Tunnels()).Ok, "tunnels list ok");
    await CThrowsAsync<ArgumentException>(() => ctrl.Metrics("../bad"), "invalid peer id rejected in Metrics");
    await CThrowsAsync<ArgumentException>(() => ctrl.PairBegin(["admin"]), "bad scope rejected in PairBegin");
    await CThrowsAsync<ArgumentOutOfRangeException>(() => ctrl.PairBegin([MeshScopes.Observe], 5), "short TTL rejected");
    await CThrowsAsync<ArgumentException>(() => ctrl.PairAccept("bad token", null, [MeshScopes.Observe], pairPubKey), "whitespace token rejected");
    await CThrowsAsync<ArgumentException>(() => ctrl.PairAccept("tok-abc123", null, [MeshScopes.Observe], ""), "empty public_key_b64 rejected");
    await CThrowsAsync<ArgumentException>(() => ctrl.PairAccept("tok-abc123", null, [MeshScopes.Observe], "not-base64!"), "invalid base64 public_key_b64 rejected");
    await CThrowsAsync<ArgumentException>(() => ctrl.PairAccept("tok-abc123", null, [MeshScopes.Observe], Convert.ToBase64String([1, 2, 3])), "wrong-length public_key_b64 rejected");
    await CThrowsAsync<ArgumentException>(() => ctrl.Revoke("../bad"), "invalid peer id rejected");
    await CThrowsAsync<ArgumentException>(() => ctrl.SyncTunnels([
        new MeshTunnelSpec("game", "a", "b", "peer-1", 1720, 1720),
        new MeshTunnelSpec("transfer", "a", "b", "peer-1", 1720, 1820),
    ]), "duplicate local tunnel port rejected");
    await CThrowsAsync<ArgumentException>(() => ctrl.SyncTunnels([new MeshTunnelSpec("ssh", "a", "b", "peer-1", 2222, 22)]), "bad tunnel purpose rejected");
    await CThrowsAsync<ArgumentException>(() => ctrl.SyncTunnels([new MeshTunnelSpec("game", "a", "b", "peer-1", 80, 80)]), "privileged tunnel port rejected");
    var errorClient = new MeshControlClient(new FakeMeshClient((_, _) => new MeshReply(false, "boom", new JsonObject(), [])));
    CCheck((await errorClient.Peers()) is { Ok: false, Error: "boom" }, "error reply propagated");
    CCheck((await errorClient.Metrics()) is { Ok: false, Error: "boom" }, "metrics error reply propagated");

    // PanelSnapshot, PanelAction, and StorageSync
    var localSnap = await ctrl.PanelSnapshot();
    CCheck(localSnap.Ok && lastOp == "bsm.panel.snapshot"
        && localSnap.Value is { Schema: "bsm.panel.v1", HostId: "box1", WanReady: true, TunnelsActive: 2, Provenance: "measured" }
        && localSnap.Value.Regions.Count == 1 && localSnap.Value.Regions[0] is { Id: "ocean", Run: "awake", Players: 3, ProblemsCount: 1 }
        && localSnap.Value.HostMetrics is { FreeCores: 1.5 }, "local bsm.panel.snapshot parsed");
    var peerSnap = await ctrl.PanelSnapshot("peer-box2");
    CCheck(peerSnap.Ok && lastFields?["peer"]?.GetValue<string>() == "peer-box2" && peerSnap.Value?.HostId == "box2", "peer bsm.panel.snapshot parsed");
    await CThrowsAsync<ArgumentException>(() => ctrl.PanelSnapshot("../bad"), "invalid peer id rejected in PanelSnapshot");

    foreach (var allowedAction in new[] { "start", "stop", "restart", "wake" }) {
        var actRes = await ctrl.PanelAction("ocean", allowedAction, "peer-box2");
        CCheck(actRes.Ok && lastOp == "bsm.panel.action"
            && actRes.Value is { RegionId: "ocean", Queued: true, RequestId: "pnl-abc123" }
            && actRes.Value.Action == allowedAction, "panel action allowed: " + allowedAction);
    }
    await CThrowsAsync<ArgumentException>(() => ctrl.PanelAction("ocean", "kill"), "panel action rejects kill");
    await CThrowsAsync<ArgumentException>(() => ctrl.PanelAction("ocean", "update"), "panel action rejects update");
    await CThrowsAsync<ArgumentException>(() => ctrl.PanelAction("../ocean", "start"), "panel action rejects traversal region id");
    await CThrowsAsync<ArgumentException>(() => ctrl.PanelAction("bad..id", "start"), "panel action rejects .. region id");
    await CThrowsAsync<ArgumentException>(() => ctrl.PanelAction("ocean", "start", "../bad"), "panel action rejects invalid peer id");

    var syncReady = await ctrl.StorageSync("savestream", "plan", requiredMarker: "save_complete.txt", targetPeer: "peer-box2", relPath: "slot1", checkpointId: "chk-1");
    CCheck(syncReady.Ok && lastOp == "bsm.storage.sync"
        && syncReady.Value is { Scope: "savestream", Direction: "plan", Ready: true, CheckpointId: "chk-0123456789abcdef", FilesCount: 3, TotalBytes: 4096, BytesTransferred: 2048, DedupedBytes: 2048, Provenance: "measured" },
        "storage sync ready reply parsed");
    var syncGated = await ctrl.StorageSync("savestream", "push");
    CCheck(!syncGated.Ok && syncGated.Value is { Ready: false, MissingMarker: "save_complete.txt" },
        "storage sync missing_marker propagated with structured result");
    await CThrowsAsync<ArgumentException>(() => ctrl.StorageSync("secrets", "plan"), "storage sync rejects unknown scope");
    await CThrowsAsync<ArgumentException>(() => ctrl.StorageSync("records", "delete"), "storage sync rejects unknown direction");
    await CThrowsAsync<ArgumentException>(() => ctrl.StorageSync("records", "plan", relPath: "../escape"), "storage sync rejects traversal relPath");
    await CThrowsAsync<ArgumentException>(() => ctrl.StorageSync("records", "plan", relPath: "/etc/passwd"), "storage sync rejects absolute relPath");
    await CThrowsAsync<ArgumentException>(() => ctrl.StorageSync("records", "plan", relPath: "C:/windows"), "storage sync rejects drive letter relPath");
    await CThrowsAsync<ArgumentException>(() => ctrl.StorageSync("records", "plan", relPath: "a\\b"), "storage sync rejects backslash relPath");
    await CThrowsAsync<ArgumentException>(() => ctrl.StorageSync("records", "plan", requiredMarker: "../evil"), "storage sync rejects invalid marker");
    await CThrowsAsync<ArgumentException>(() => ctrl.StorageSync("records", "plan", targetPeer: "../bad"), "storage sync rejects invalid targetPeer");
    await CThrowsAsync<ArgumentException>(() => ctrl.StorageSync("records", "plan", checkpointId: "../bad"), "storage sync rejects invalid checkpointId");

    // End-to-end RegionPlacement.Plan from parsed bsm.metrics payloads.
    var planNow = DateTimeOffset.Parse("2026-06-01T12:00:00Z");
    var parsedHosts = new[] { localMetrics.Value!, peerMetrics.Value!, noFreeCores };
    var parsedDemands = new[] {
        new RegionDemand("alpha", "box1", Players: 0, 1, 512, 1024, [1799]),
        new RegionDemand("beta", "box1", Players: 2, 1, 512, 1024, [1798]),
        new RegionDemand("gamma", "box3", Players: 0, 1, 512, 1024, [1797]),
    };
    var parsedPlan = RegionPlacement.Plan(parsedDemands, parsedHosts, planNow);
    CCheck(parsedPlan.Count == 3
        && parsedPlan[0] is { RegionId: "alpha", Verdict: PlacementVerdict.Benefits, ToHostId: "box2", OperatorApprovalRequired: true }
        && parsedPlan[1] is { RegionId: "beta", Verdict: PlacementVerdict.DoesNotBenefit, ToHostId: null, OperatorApprovalRequired: true }
        && parsedPlan[2] is { RegionId: "gamma", Verdict: PlacementVerdict.Unknown, ToHostId: null, OperatorApprovalRequired: true },
        "RegionPlacement.Plan produces Benefits/DoesNotBenefit/Unknown from parsed bsm.metrics payloads");
    Console.WriteLine($"Mesh config and control client tests passed ({cfgAssertions} assertions).");
}

// ---- Delegation helpers (DelegateOp, TranslateViaMesh, RenderViewViaMesh, DelegateBuild) ----
{
    var delAssertions = 0;
    void DCheck(bool cond, string name) { delAssertions++; if (!cond) throw new Exception("Delegation failed: " + name); }
    async Task DThrowsAsync<T>(Func<Task> action, string name) where T : Exception {
        try { await action(); } catch (T) { delAssertions++; return; }
        throw new Exception("Delegation failed (no " + typeof(T).Name + "): " + name);
    }

    byte[] pngBytes = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x11, 0x22, 0x33];
    byte[] dumpBytes = System.Text.Encoding.UTF8.GetBytes("""{"region":[1,1,2,2,1],"icon_size":32,"appearances":[],"icons":[],"cells":[]}""");
    var seenCalls = new List<(string Op, JsonObject? Fields, byte[]? Payload)>();

    var delClient = new MeshControlClient(new PayloadFakeMeshClient((op, fields, payload) => {
        seenCalls.Add((op, fields == null ? null : (JsonObject)fields.DeepClone(), payload));
        if (op == "bsm.delegate") {
            var targetOp = fields?["target_op"]?.GetValue<string>();
            var firstFeature = fields?["required_features"] is JsonArray fa && fa.Count > 0 ? fa[0]?.GetValue<string>() : null;
            if (targetOp == "ai.translate") {
                return firstFeature == "ai_router"
                    ? new MeshReply(true, null, new JsonObject { ["ok"] = true, ["text"] = "hola mundo", ["peer_id"] = "peer-ai", ["provenance"] = "simulated" }, [])
                    : new MeshReply(false, "no capable peer", new JsonObject { ["ok"] = false, ["no_capable_peer"] = true }, []);
            }
            if (targetOp == "edge.translate") {
                return new MeshReply(true, null, new JsonObject { ["ok"] = true, ["text"] = "bonjour", ["peer_id"] = "peer-edge" }, []);
            }
            if (targetOp == "render.view") {
                return new MeshReply(true, null, new JsonObject { ["ok"] = true, ["peer_id"] = "peer-render", ["provenance"] = "measured" }, pngBytes);
            }
            return new MeshReply(false, "no capable peer", new JsonObject { ["ok"] = false, ["no_capable_peer"] = true }, []);
        }
        if (op == "bsm.build.delegate") {
            return new MeshReply(true, null, new JsonObject {
                ["ok"] = true, ["job_id"] = "bld-0123456789abcdef",
                ["project"] = fields?["project"]?.GetValue<string>(),
                ["target"] = fields?["target"]?.GetValue<string>(),
                ["status"] = "completed", ["artifacts_scope"] = "builds", ["provenance"] = "simulated",
            }, []);
        }
        if (op == "bsm.build.status") {
            var jobId = fields?["job_id"]?.GetValue<string>();
            if (jobId == "bld-missing")
                return new MeshReply(false, "unknown build job_id", new JsonObject { ["ok"] = false, ["job_id"] = jobId }, []);
            return new MeshReply(true, null, new JsonObject {
                ["ok"] = true, ["job_id"] = jobId, ["project"] = "civ13", ["target"] = "release-win",
                ["state"] = "failed", ["artifacts_scope"] = "builds",
                ["updated_at_unix"] = 1798000123, ["error_summary"] = "compile failed", ["provenance"] = "simulated",
            }, []);
        }
        if (op == "bsm.build.logs") {
            var jobId = fields?["job_id"]?.GetValue<string>();
            if (jobId == "bld-missing")
                return new MeshReply(false, "unknown build job_id", new JsonObject { ["ok"] = false, ["job_id"] = jobId }, []);
            return new MeshReply(true, null, new JsonObject {
                ["ok"] = true, ["job_id"] = jobId, ["state"] = "failed",
                ["lines"] = new JsonArray("step 1", "step 2"), ["truncated"] = true,
            }, []);
        }
        if (op == "bsm.build.cancel") {
            var jobId = fields?["job_id"]?.GetValue<string>();
            if (jobId == "bld-missing")
                return new MeshReply(false, "unknown build job_id", new JsonObject { ["ok"] = false, ["job_id"] = jobId }, []);
            return new MeshReply(true, null, new JsonObject {
                ["ok"] = true, ["job_id"] = jobId, ["state"] = "canceled", ["canceled"] = true,
            }, []);
        }
        return new MeshReply(false, "unexpected op", new JsonObject(), []);
    }));

    var directOp = await delClient.DelegateOp("ai.translate", new JsonObject { ["text"] = "hello" }, ["ai_router"], "peer-ai", TimeSpan.FromSeconds(5));
    DCheck(directOp.Ok && directOp.Value is { Op: "ai.translate", PeerId: "peer-ai", NoCapablePeer: false, Provenance: "simulated" }
        && seenCalls[^1].Op == "bsm.delegate" && seenCalls[^1].Fields?["target_op"]?.GetValue<string>() == "ai.translate",
        "DelegateOp happy path over bsm.delegate");

    var translated = await delClient.TranslateViaMesh("hello world", "en", "es");
    DCheck(translated.Ok && translated.Value == "hola mundo", "TranslateViaMesh prefers ai.translate");

    // Fallback from ai.translate (no capable peer) to edge.translate.
    var fallbackTranslate = new MeshControlClient(new PayloadFakeMeshClient((op, fields, _) => {
        var targetOp = fields?["target_op"]?.GetValue<string>();
        return targetOp == "edge.translate"
            ? new MeshReply(true, null, new JsonObject { ["ok"] = true, ["text"] = "fallback-ok" }, [])
            : new MeshReply(false, "no capable peer", new JsonObject { ["ok"] = false, ["no_capable_peer"] = true }, []);
    }));
    var fbRes = await fallbackTranslate.TranslateViaMesh("hello", "auto", "fr");
    DCheck(fbRes.Ok && fbRes.Value == "fallback-ok", "TranslateViaMesh falls back from ai.translate to edge.translate");

    // RenderViewViaMesh sends dump bytes and checks PNG magic signature.
    var rendered = await delClient.RenderViewViaMesh(dumpBytes);
    DCheck(rendered.Ok && rendered.Value!.SequenceEqual(pngBytes)
        && seenCalls[^1].Payload != null && seenCalls[^1].Payload!.SequenceEqual(dumpBytes)
        && seenCalls[^1].Fields?["required_features"]?.AsArray().Select(n => n?.GetValue<string>()).SequenceEqual(["node22_devtools"]) == true,
        "RenderViewViaMesh sends dump payload, requires node22_devtools, and verifies PNG signature");

    var badPngClient = new MeshControlClient(new PayloadFakeMeshClient((_, _, _) =>
        new MeshReply(true, null, new JsonObject { ["ok"] = true }, System.Text.Encoding.ASCII.GetBytes("NOT-A-PNG-IMAGE"))));
    var badPngRes = await badPngClient.RenderViewViaMesh(dumpBytes);
    DCheck(!badPngRes.Ok && (badPngRes.Error?.Contains("PNG", StringComparison.OrdinalIgnoreCase) ?? false),
        "RenderViewViaMesh rejects non-PNG bytes");

    var buildRes = await delClient.DelegateBuild("civ13", "release-win", "peer-build");
    DCheck(buildRes.Ok && buildRes.Value is { JobId: "bld-0123456789abcdef", Project: "civ13", Target: "release-win", Status: "completed", ArtifactsScope: "builds", Provenance: "simulated" },
        "DelegateBuild happy path");

    var statusRes = await delClient.BuildStatus("bld-0123456789abcdef", "peer-build");
    DCheck(statusRes.Ok && statusRes.Value is {
            JobId: "bld-0123456789abcdef", Project: "civ13", Target: "release-win",
            State: "failed", ArtifactsScope: "builds", UpdatedAtUnix: 1798000123L,
            ErrorSummary: "compile failed", Provenance: "simulated"
        }, "BuildStatus happy path");

    var logsRes = await delClient.BuildLogs("bld-0123456789abcdef", limit: 999, peerId: "peer-build");
    DCheck(logsRes.Ok && logsRes.Value is { JobId: "bld-0123456789abcdef", State: "failed", Truncated: true }
        && logsRes.Value.Lines.SequenceEqual(["step 1", "step 2"])
        && seenCalls[^1].Fields?["limit"]?.GetValue<int>() == MeshControlClient.MaxBuildLogLines,
        "BuildLogs happy path and upper limit clamp");

    await delClient.BuildLogs("bld-0123456789abcdef", limit: 0);
    DCheck(seenCalls[^1].Fields?["limit"]?.GetValue<int>() == 1, "BuildLogs clamps lower limit to 1");

    var cancelRes = await delClient.BuildCancel("bld-0123456789abcdef", "peer-build");
    DCheck(cancelRes.Ok && cancelRes.Value is { JobId: "bld-0123456789abcdef", State: "canceled", Canceled: true },
        "BuildCancel happy path");

    DCheck(!(await delClient.BuildStatus("bld-missing")).Ok, "BuildStatus propagates ok:false");
    DCheck(!(await delClient.BuildLogs("bld-missing")).Ok, "BuildLogs propagates ok:false");
    DCheck(!(await delClient.BuildCancel("bld-missing")).Ok, "BuildCancel propagates ok:false");

    var badJobReplyClient = new MeshControlClient(new PayloadFakeMeshClient((op, _, _) => op switch {
        "bsm.build.status" => new MeshReply(true, null, new JsonObject { ["ok"] = true, ["state"] = "bogus", ["artifacts_scope"] = "builds" }, []),
        "bsm.build.logs" => new MeshReply(true, null, new JsonObject { ["ok"] = true, ["state"] = "bogus", ["lines"] = new JsonArray() }, []),
        _ => new MeshReply(true, null, new JsonObject { ["ok"] = true, ["state"] = "bogus", ["canceled"] = false }, []),
    }));
    DCheck(!(await badJobReplyClient.BuildStatus("bld-1")).Ok, "BuildStatus rejects invalid state");
    DCheck(!(await badJobReplyClient.BuildLogs("bld-1")).Ok, "BuildLogs rejects invalid state");
    DCheck(!(await badJobReplyClient.BuildCancel("bld-1")).Ok, "BuildCancel rejects invalid state");

    var badScopeBuild = new MeshControlClient(new PayloadFakeMeshClient((_, _, _) =>
        new MeshReply(true, null, new JsonObject { ["ok"] = true, ["job_id"] = "bld-1", ["status"] = "queued", ["state"] = "queued", ["artifacts_scope"] = "records" }, [])));
    DCheck(!(await badScopeBuild.DelegateBuild("civ13", "nightly")).Ok, "DelegateBuild rejects unexpected artifacts_scope");
    DCheck(!(await badScopeBuild.BuildStatus("bld-1")).Ok, "BuildStatus rejects unexpected artifacts_scope");

    // Live free_cores/cpu_utilization_pct/thermal_celsius/battery_pct parsed directly into RegionPlacement.Plan => Benefits.
    var liveTelemetryHosts = new[] {
        MeshControlClient.ParseHostMetrics(new JsonObject {
            ["host_id"] = "box-busy", ["online"] = true, ["is_primary"] = true, ["has_relay"] = true,
            ["logical_cores"] = 8, ["cpu_utilization_pct"] = 87.5, ["free_cores"] = 1.0,
            ["thermal_celsius"] = 78.2, ["battery_pct"] = 60,
            ["free_memory_mb"] = 1536, ["free_disk_mb"] = 12000, ["used_ports"] = new JsonArray(1714),
        }),
        MeshControlClient.ParseHostMetrics(new JsonObject {
            ["host_id"] = "box-idle", ["online"] = true, ["is_primary"] = false, ["has_relay"] = false,
            ["logical_cores"] = 8, ["cpu_utilization_pct"] = 0.0, ["free_cores"] = 8.0,
            ["thermal_celsius"] = 39.5, ["battery_pct"] = 100,
            ["free_memory_mb"] = 8192, ["free_disk_mb"] = 60000, ["used_ports"] = new JsonArray(1720),
        }),
    };
    DCheck(liveTelemetryHosts[0] is { FreeCores: 1.0, CpuUtilizationPct: 87.5, ThermalCelsius: 78.2, BatteryPct: 60 }
        && liveTelemetryHosts[1] is { FreeCores: 8.0, CpuUtilizationPct: 0.0, ThermalCelsius: 39.5, BatteryPct: 100 },
        "Live telemetry samples preserve free_cores/cpu_utilization_pct/thermal_celsius/battery_pct");
    var livePlacement = RegionPlacement.Plan(
        [new RegionDemand("ocean", "box-busy", Players: 0, 1.0, 512.0, 2048.0, [1730])],
        liveTelemetryHosts,
        DateTimeOffset.Parse("2026-06-01T12:00:00Z"));
    DCheck(livePlacement.Count == 1
        && livePlacement[0] is { RegionId: "ocean", Verdict: PlacementVerdict.Benefits, FromHostId: "box-busy", ToHostId: "box-idle", OperatorApprovalRequired: true },
        "Live free_cores telemetry flows straight into RegionPlacement.Plan yielding Benefits verdict");

    // Input validation / fail-closed checks.
    await DThrowsAsync<ArgumentException>(() => delClient.DelegateOp("shell.exec", new JsonObject()), "DelegateOp rejects non-allowlisted op");
    await DThrowsAsync<ArgumentException>(() => delClient.DelegateOp("ai.translate", new JsonObject { ["command"] = "whoami" }), "DelegateOp rejects forbidden arg key");
    await DThrowsAsync<ArgumentException>(() => delClient.DelegateOp("ai.translate", new JsonObject(), ["../bad"]), "DelegateOp rejects traversal feature");
    await DThrowsAsync<ArgumentException>(() => delClient.DelegateOp("ai.translate", new JsonObject(), peerId: "../bad"), "DelegateOp rejects bad peer id");
    await DThrowsAsync<ArgumentException>(() => delClient.TranslateViaMesh("", "en", "es"), "TranslateViaMesh rejects empty text");
    await DThrowsAsync<ArgumentException>(() => delClient.TranslateViaMesh(new string('x', MeshControlClient.MaxTranslateTextChars + 1), "en", "es"), "TranslateViaMesh rejects oversized text");
    await DThrowsAsync<ArgumentException>(() => delClient.TranslateViaMesh("hi", "en;rm", "es"), "TranslateViaMesh rejects invalid source lang");
    await DThrowsAsync<ArgumentException>(() => delClient.TranslateViaMesh("hi", "en", "../es"), "TranslateViaMesh rejects invalid target lang");
    await DThrowsAsync<ArgumentException>(() => delClient.RenderViewViaMesh([]), "RenderViewViaMesh rejects empty dump");
    await DThrowsAsync<ArgumentException>(() => delClient.RenderViewViaMesh(new byte[MeshControlClient.MaxRenderDumpBytes + 1]), "RenderViewViaMesh rejects oversized dump");
    await DThrowsAsync<ArgumentException>(() => delClient.DelegateBuild("../civ13", "main"), "DelegateBuild rejects traversal project");
    await DThrowsAsync<ArgumentException>(() => delClient.DelegateBuild("civ13", "bad target"), "DelegateBuild rejects invalid target");
    await DThrowsAsync<ArgumentException>(() => delClient.DelegateBuild("civ13", "main", "../peer"), "DelegateBuild rejects invalid peer id");
    foreach (var badJobId in new[] { "", ".", "..", "../bld", "bld id", new string('j', 65) }) {
        await DThrowsAsync<ArgumentException>(() => delClient.BuildStatus(badJobId), "BuildStatus rejects invalid job_id: " + badJobId);
        await DThrowsAsync<ArgumentException>(() => delClient.BuildLogs(badJobId), "BuildLogs rejects invalid job_id: " + badJobId);
        await DThrowsAsync<ArgumentException>(() => delClient.BuildCancel(badJobId), "BuildCancel rejects invalid job_id: " + badJobId);
    }
    await DThrowsAsync<ArgumentException>(() => delClient.BuildStatus("bld-1", "../peer"), "BuildStatus rejects invalid peer id");
    await DThrowsAsync<ArgumentException>(() => delClient.BuildLogs("bld-1", peerId: "../peer"), "BuildLogs rejects invalid peer id");
    await DThrowsAsync<ArgumentException>(() => delClient.BuildCancel("bld-1", "../peer"), "BuildCancel rejects invalid peer id");
    Console.WriteLine($"Mesh delegation client tests passed ({delAssertions} assertions).");
}

// ---- Optional live E2E against a running bsm-mesh node ----
{
    // MeshActionWorker catches runner exceptions and still delivers bsm.reply.
    JsonObject? delivered = null;
    var step = 0;
    var mesh = new FakeMeshClient((op, fields) => {
        if (op == "bsm.next") {
            step++;
            if (step == 1) {
                return new MeshReply(true, null, new JsonObject {
                    ["request"] = new JsonObject {
                        ["request_id"] = "req-err-1",
                        ["script"] = "shard_group",
                        ["region"] = "gaia",
                        ["args"] = new JsonArray("status", "--region", "gaia"),
                        ["scopes"] = new JsonArray("observe"),
                    }
                }, []);
            }
            return new MeshReply(true, null, new JsonObject { ["empty"] = true }, []);
        }
        if (op == "bsm.reply") {
            delivered = fields;
            return new MeshReply(true, null, new JsonObject { ["ok"] = true }, []);
        }
        return new MeshReply(false, "unexpected op", new JsonObject(), []);
    });
    var throwingRunner = new FakeHostRunner((_, _, _) => throw new InvalidOperationException("python missing"));
    var paths = new Civ13.ServerManagement.Manager.HostPaths("group.json", null, new Dictionary<string, string>());
    var worker = new MeshActionWorker(mesh, throwingRunner, paths, new HashSet<string> { "observe" }, new HashSet<string> { "gaia" });
    var outcome = await worker.StepOnce();
    Check(outcome.Kind == MeshWorkKind.Handled && delivered != null && delivered["ok"]?.GetValue<bool>() == false
        && delivered["timed_out"]?.GetValue<bool>() == true && delivered["uncertain"]?.GetValue<bool>() == true,
        "MeshActionWorker preserves uncertain outcome when runner throws");
}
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
    var liveCtrl = new MeshControlClient(live);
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
    var liveMetrics = await live.Request("bsm.metrics");
    CheckE2e(liveMetrics.Ok
        && liveMetrics.Header["online"]?.GetValue<bool>() == true
        && liveMetrics.Text("peer_id") == liveHello.Text("peer_id")
        && liveMetrics.Header.ContainsKey("free_cores")
        && liveMetrics.Header.ContainsKey("cpu_utilization_pct")
        && liveMetrics.Header.ContainsKey("thermal_celsius")
        && liveMetrics.Header.ContainsKey("battery_pct")
        && liveMetrics.Header["used_ports"] is JsonArray
        && liveMetrics.Header["features"] is JsonArray
        && liveMetrics.Text("provenance") is "measured" or "simulated" or "untested",
        "e2e bsm.metrics ok with sanitized telemetry");
    var liveBuild = await liveCtrl.DelegateBuild("civ13", "e2e-check");
    CheckE2e(liveBuild.Ok && liveBuild.Value is { Status: "queued", ArtifactsScope: "builds" }, "e2e bsm.build.delegate ok");
    var liveBuildStatus = await liveCtrl.BuildStatus(liveBuild.Value!.JobId);
    CheckE2e(liveBuildStatus.Ok && liveBuildStatus.Value is { State: "queued", Project: "civ13", Target: "e2e-check" }, "e2e bsm.build.status ok");
    var liveBuildLogs = await liveCtrl.BuildLogs(liveBuild.Value.JobId);
    CheckE2e(liveBuildLogs.Ok && liveBuildLogs.Value is { State: "queued" } && liveBuildLogs.Value.Lines.Count >= 1, "e2e bsm.build.logs ok");
    var liveBuildCancel = await liveCtrl.BuildCancel(liveBuild.Value.JobId);
    CheckE2e(liveBuildCancel.Ok && liveBuildCancel.Value is { State: "canceled", Canceled: true }, "e2e bsm.build.cancel ok");
    var liveBuildCancelRepeat = await liveCtrl.BuildCancel(liveBuild.Value.JobId);
    CheckE2e(liveBuildCancelRepeat.Ok && liveBuildCancelRepeat.Value is { State: "canceled", Canceled: false }, "e2e bsm.build.cancel idempotent");
    CheckE2e(!(await liveCtrl.BuildStatus("bld-does-not-exist")).Ok, "e2e unknown build job_id refused");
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

sealed class FakeHostRunner(Func<string, IReadOnlyList<string>, TimeSpan, Civ13.ServerManagement.Manager.HostReply> handler) : Civ13.ServerManagement.Manager.IHostRunner {
    public Task<Civ13.ServerManagement.Manager.HostReply> Run(string script, IReadOnlyList<string> args, TimeSpan limit, CancellationToken ct) =>
        Task.FromResult(handler(script, args, limit));
}

sealed class FakeMeshClient(Func<string, JsonObject?, MeshReply> handler) : IMeshClient {
    public Task<MeshReply> Request(string op, JsonObject? fields = null, byte[]? payload = null, CancellationToken ct = default) =>
        Task.FromResult(handler(op, fields));
}

sealed class PayloadFakeMeshClient(Func<string, JsonObject?, byte[]?, MeshReply> handler) : IMeshClient {
    public Task<MeshReply> Request(string op, JsonObject? fields = null, byte[]? payload = null, CancellationToken ct = default) =>
        Task.FromResult(handler(op, fields, payload));
}

sealed class HangingMeshClient : IMeshClient {
    public async Task<MeshReply> Request(string op, JsonObject? fields = null, byte[]? payload = null, CancellationToken ct = default) {
        await Task.Delay(Timeout.Infinite, ct);
        return new MeshReply(false, "unreachable", new JsonObject(), []);
    }
}

sealed class FixedTestClock(DateTimeOffset now) : Civ13.ServerManagement.Manager.IClock {
    public DateTimeOffset Now => now;
    public Task Delay(TimeSpan span, CancellationToken ct) => Task.CompletedTask;
}
