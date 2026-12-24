using Civ13.Launcher;
using Civ13.ServerManagement.Mesh;
using System.Diagnostics;
using System.Net;
using System.Net.Sockets;
using System.Text.Json;
using System.Text.Json.Nodes;

// host.json "mesh", PHP choice, the node's serve command, and status/doctor/shutdown against a fake node on
// 127.0.0.1. PHP probes are injected; no PHP or rigmesh runs, and the only socket is the loopback fake.
static class LocalMeshTests {
    public static async Task<int> Run(string root) {
        var assertions = 0;
        void Require(bool condition, string message) {
            assertions++;
            if (!condition) throw new Exception("Local mesh contract: " + message);
        }
        var dir = Path.Combine(root, "local-mesh");
        var launcher = Path.Combine(dir, "launcher");
        var game = Path.Combine(dir, "game");
        var node = Path.Combine(dir, "mesh node");
        Directory.CreateDirectory(launcher);
        Directory.CreateDirectory(game);
        Directory.CreateDirectory(Path.Combine(node, "bin"));
        Directory.CreateDirectory(Path.Combine(node, "vendor"));
        File.WriteAllText(Path.Combine(game, "civ13.dmb"), "");
        var php = Path.Combine(dir, "php.exe");
        File.WriteAllText(php, "");
        void Write(object value) => File.WriteAllText(Path.Combine(launcher, LocalHosting.FileName), JsonSerializer.Serialize(value));
        HostProfile Load(object mesh) {
            Write(new { schema = 1, game_directory = game, world = "civ13.dmb", port = 1714, mesh });
            return LocalHosting.Load(launcher)!;
        }

        // ---- host.json ----
        Write(new { schema = 1, game_directory = game, world = "civ13.dmb", port = 1714 });
        var plain = LocalHosting.Load(launcher)!;
        Require(plain.Mesh is null && plain.MeshProblem is null && plain.Port == 1714, "a host.json without mesh is read exactly as before");
        var off = Load(new { enabled = false, root = Path.Combine(dir, "not set up yet") });
        Require(off.Mesh is { Enabled: false, Php: null } && off.MeshProblem is null, "a mesh that is off only needs an absolute root");
        var notReady = Load(new { enabled = true, root = node });
        Require(notReady.Mesh is null && notReady.MeshProblem!.Contains("composer install") && notReady.Port == 1714, "an enabled mesh without bin/bsm-mesh and vendor is a problem, and hosting still loads");
        File.WriteAllText(Path.Combine(node, "bin", "bsm-mesh"), "");
        File.WriteAllText(Path.Combine(node, "vendor", "autoload.php"), "");
        var on = Load(new { enabled = true, root = node, php });
        Require(on.Mesh is { Enabled: true } m && m.Root == Path.GetFullPath(node) && m.Php == php && on.MeshProblem is null, "enabled mesh read");
        foreach (var (bad, why) in new (object, string)[] {
                ("yes", "mesh that is not an object"),
                (new { root = node }, "mesh without enabled"),
                (new { enabled = "true", root = node }, "enabled that is not a boolean"),
                (new { enabled = true, root = "relative" }, "relative root"),
                (new { enabled = true }, "no root"),
                (new { enabled = true, root = node, php = "php" }, "relative php"),
                (new { enabled = true, root = node, php = Path.Combine(dir, "missing.exe") }, "missing php") }) {
            var loaded = Load(bad);
            Require(loaded.Mesh is null && loaded.MeshProblem is { Length: > 0 } && loaded.Port == 1714, why + " is a problem that keeps hosting");
        }

        // ---- PHP choice: mesh.php is final, otherwise bot.php ----
        var probed = new List<string>();
        (int, string) Answer(ProcessStartInfo step, string json) {
            probed.Add(step.FileName);
            Require(step.ArgumentList.SequenceEqual(MeshPhp.ProbeArgs) && LocalHosting.LimitOf(step) == LocalMesh.ProbeLimit && !step.UseShellExecute, "probe argv and limit");
            return (0, json + "\n");
        }
        var chosen = LocalMesh.ChoosePhp(on.Mesh!, null, step => Answer(step, "{\"version\":\"8.6.1\",\"sodium\":true}"));
        Require(chosen.Chosen is { Path: var p1, Source: "host.json mesh.php" } && p1 == php && probed.SequenceEqual([php]), "mesh.php chosen");
        probed.Clear();
        var oldPhp = LocalMesh.ChoosePhp(on.Mesh!, null, step => Answer(step, "{\"version\":\"8.3.0\",\"sodium\":true}"));
        Require(oldPhp.Chosen is null && oldPhp.Tried.Count == 1 && LocalMesh.DescribeNoPhp(oldPhp.Tried).Contains("older than 8.6"), "an old mesh.php is reported, not replaced");
        var botPhp = Path.Combine(dir, "bot-php.exe");
        File.WriteAllText(botPhp, "");
        var bot = new HostBot(botPhp, dir, Path.Combine(dir, "profile.json"), 25565);
        probed.Clear();
        var fromBot = LocalMesh.ChoosePhp(on.Mesh! with { Php = null }, bot, step => Answer(step, "{\"version\":\"8.6.1\",\"sodium\":true}"));
        Require(fromBot.Chosen?.Source == "host.json bot.php" && probed[0] == botPhp, "the host's bot PHP is used when mesh.php is not set");
        var broken = LocalMesh.ChoosePhp(on.Mesh!, null, _ => throw new IOException("boom"));
        Require(broken.Chosen is null && broken.Tried[0].Problem!.Contains("boom"), "a PHP that cannot run is reported");
        Require(LocalMesh.DescribeNoPhp([]).Contains("mesh.php"), "no PHP at all names mesh.php");

        // ---- serve command ----
        var state = LocalMesh.StateDir(launcher);
        Require(state == Path.Combine(launcher, "mesh"), "state folder is a new subfolder of the launcher data folder");
        var serve = LocalMesh.Serve(on.Mesh!, php, state);
        Require(serve.FileName == php && serve.WorkingDirectory == on.Mesh!.Root && !serve.UseShellExecute && serve.CreateNoWindow
            && serve.ArgumentList.SequenceEqual([Path.Combine(on.Mesh!.Root, "bin", "bsm-mesh"), "serve", "--state", state])
            && serve.RedirectStandardError && !serve.RedirectStandardOutput, "serve argv");
        var refused = false;
        try { LocalMesh.Serve(off.Mesh!, php, state); } catch (InvalidOperationException) { refused = true; }
        Require(refused, "a mesh that is off never starts");

        // ---- status, doctor and shutdown against a fake node ----
        var none = await LocalMesh.Status(state);
        Require(!none.Running && none.Summary == "Not running", "no node: not running");
        Require(!await LocalMesh.Shutdown(state), "no node: shutdown cannot be asked");
        var listener = new TcpListener(IPAddress.Loopback, 0);
        listener.Start();
        var port = ((IPEndPoint)listener.LocalEndpoint).Port;
        var token = new string('d', 64);
        Directory.CreateDirectory(state);
        File.WriteAllText(Path.Combine(state, MeshIpcInfo.TokenFile), token);
        File.WriteAllText(Path.Combine(state, MeshIpcInfo.InfoFile), JsonSerializer.Serialize(new {
            schema = MeshIpcInfo.Schema, host = "127.0.0.1", port, pid = Environment.ProcessId, php_version = "8.6.1", started_unix = 1798000000, token_file = MeshIpcInfo.TokenFile }));
        var ops = new List<string>();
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
                var op = request.Header["op"]!.GetValue<string>();
                lock (ops) ops.Add(op + (request.Header["token"]?.GetValue<string>() == token ? "" : " (bad token)"));
                JsonObject reply = op switch {
                    "bsm.hello" => new JsonObject { ["ok"] = true, ["schema"] = "bsm.mesh.v1", ["version"] = "0.1.0", ["peer_id"] = "abc123",
                        ["os_env"] = "windows", ["php_version"] = "8.6.1", ["network_exposed"] = false },
                    "doctor" => new JsonObject { ["ok"] = true, ["php"] = new JsonObject { ["ok"] = true } },
                    "shutdown" => new JsonObject { ["ok"] = true, ["stopping"] = true },
                    _ => new JsonObject { ["error"] = "unknown op" },
                };
                await stream.WriteAsync(Rm01.Encode(reply));
            }
        });
        var running = await LocalMesh.Status(state);
        Require(running.Running && running.Details.Contains("Peer ID: abc123") && running.Details.Contains("Network: off (local only)")
            && running.Details.Any(d => d.StartsWith($"Local port: {port} (127.0.0.1 only)")), "running node status: " + string.Join(" | ", running.Details));
        var doctor = await LocalMesh.Doctor(state);
        Require(doctor.Count == 1 && doctor[0].StartsWith("php: "), "doctor lines");
        Require(await LocalMesh.Shutdown(state), "shutdown asked");
        await server;
        listener.Stop();
        Require(ops.SequenceEqual(["bsm.hello", "doctor", "shutdown"]), "ops sent with the token: " + string.Join(", ", ops));
        // ipc.json left behind by a node that is gone reads as not answering, and the ready wait gives up when the node exits.
        var stale = await LocalMesh.Status(state);
        Require(!stale.Running && stale.Summary == "Not answering", "stale ipc.json");
        var gone = await LocalMesh.WaitReady(state, () => false, TimeSpan.FromSeconds(5));
        Require(!gone.Running && gone.Summary.Contains("stopped while starting"), "ready wait stops when the node exits");

        Console.WriteLine($"PASS local mesh: {assertions} assertions; host.json mesh, PHP choice, serve argv, loopback status/doctor/shutdown.");
        return assertions;
    }
}
