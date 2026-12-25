using System.IO.Compression;
using System.Net.Sockets;
using System.Text;
using System.Text.Json;
using Civ13.Launcher;
using Civ13.Launcher.ViewRender;

// The view picture service: Node lookup, the pinned renderer download (filter, hash, cache), drawing through a fake
// node, the busy limit, and one real loopback HTTP round trip with the token, Host and Origin checks. No real node runs.
static class ViewRenderTests {
    private static int assertions;
    private static void Require(bool condition, string message) { assertions++; if (!condition) throw new Exception(message); }

    private static readonly byte[] Png = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 1, 2, 3];
    private const string Dump = """{"region":[1,1,1,1,2],"icon_size":32,"appearances":[],"icons":[],"cells":[]}""";

    public static async Task<int> Run(string root) {
        assertions = 0;
        var top = Path.Combine(root, "view-render");
        Directory.CreateDirectory(top);
        NodeLookup(top);
        Archive(top);
        await Pinned(top);
        await Drawing(top);
        await Busy(top);
        await Service(top);
        Console.WriteLine($"PASS view pictures: {assertions} assertions; Node 22 lookup, renderer download keeps src and package.json only, odd names refused, pin checked and cached, dump shape and size checks, fake-node draw with temp clean-up, busy limit, loopback token/Host/Origin checks, announce file kept only while ours.");
        return assertions;
    }

    private static void NodeLookup(string top) {
        Require(ViewRenderer.ParseNodeMajor("v22.11.0\n") == 22 && ViewRenderer.ParseNodeMajor("v20.1.0") == 20, "node version not read");
        Require(ViewRenderer.ParseNodeMajor("node") == null && ViewRenderer.ParseNodeMajor("") == null, "bad node version text accepted");
        var name = OperatingSystem.IsWindows() ? "node.exe" : "node";
        var old = Path.Combine(top, "old");
        var fresh = Path.Combine(top, "fresh");
        Directory.CreateDirectory(old);
        Directory.CreateDirectory(fresh);
        File.WriteAllText(Path.Combine(old, name), "");
        File.WriteAllText(Path.Combine(fresh, name), "");
        int? Major(string path) => path.StartsWith(old, StringComparison.Ordinal) ? 20 : 22;
        var path = old + Path.PathSeparator + fresh;
        Require(ViewRenderer.FindNode(key => key == "PATH" ? path : null, Major) == Path.Combine(fresh, name), "Node 22 after an old one not found");
        Require(ViewRenderer.FindNode(key => key == "PATH" ? old : null, Major) == null, "Node 20 accepted");
        Require(ViewRenderer.FindNode(key => key == "ProgramFiles" ? top : null, Major) == null, "missing default install accepted");
    }

    private static byte[] Zip(params (string Name, string Text)[] files) {
        using var memory = new MemoryStream();
        using (var zip = new ZipArchive(memory, ZipArchiveMode.Create, true)) {
            foreach (var (name, text) in files) {
                using var writer = new StreamWriter(zip.CreateEntry(name).Open());
                writer.Write(text);
            }
        }
        return memory.ToArray();
    }

    private static readonly (string, string)[] Good = [
        ("byond-devtools-abc/package.json", "{\"type\":\"module\"}"), ("byond-devtools-abc/src/cli.js", "console.log(1)"),
        ("byond-devtools-abc/src/inner/png.js", "x"), ("byond-devtools-abc/test/a.test.js", "skip"), ("byond-devtools-abc/README.md", "skip"),
    ];

    private static void Archive(string top) {
        var into = Path.Combine(top, "extract");
        ViewRenderer.Extract(Zip(Good), into);
        var kept = Directory.EnumerateFiles(into, "*", SearchOption.AllDirectories).Select(path => Path.GetRelativePath(into, path).Replace('\\', '/')).OrderBy(x => x, StringComparer.Ordinal).ToList();
        Require(kept.SequenceEqual(["package.json", "src/cli.js", "src/inner/png.js"]), "extract kept more than src and package.json: " + string.Join(",", kept));
        Require(ViewRenderer.TreeHash(into) == ViewRenderer.TreeHash(into) && ViewRenderer.TreeHash(into).Length == 64, "tree hash not stable");
        File.AppendAllText(Path.Combine(into, "src", "cli.js"), " ");
        var changed = ViewRenderer.TreeHash(into);
        File.WriteAllText(Path.Combine(into, "src", "cli.js"), "console.log(1)");
        Require(changed != ViewRenderer.TreeHash(into), "tree hash missed a changed file");
        foreach (var bad in new[] { "t/src/../../evil.js", "t/src/a b.js", "t/src/ok/..\\x.js" }) {
            try { ViewRenderer.Extract(Zip((bad, "x")), Path.Combine(top, "bad-" + Guid.NewGuid().ToString("N"))); throw new Exception("odd name accepted: " + bad); }
            catch (InvalidDataException) { assertions++; }
        }
        // Compressed entry exceeding MaxArchiveBytes must be aborted based on streamed bytes.
        var bombDir = Path.Combine(top, "bomb");
        byte[] bombZip;
        using (var ms = new MemoryStream()) {
            using (var zip = new ZipArchive(ms, ZipArchiveMode.Create, true)) {
                using var stream = zip.CreateEntry("t/src/big.js", CompressionLevel.Fastest).Open();
                var zeros = new byte[1024 * 1024];
                for (var i = 0; i < (ViewRenderer.MaxArchiveBytes / zeros.Length) + 1; i++) stream.Write(zeros);
            }
            bombZip = ms.ToArray();
        }
        try { ViewRenderer.Extract(bombZip, bombDir); throw new Exception("oversized decompressed entry accepted"); }
        catch (InvalidDataException) { assertions++; }
        Require(!File.Exists(Path.Combine(bombDir, "src", "big.js")), "oversized extracted file was not cleaned up");
    }

    private static async Task Pinned(string top) {
        var reference = Path.Combine(top, "reference");
        ViewRenderer.Extract(Zip(Good), reference);
        var pin = ViewRenderer.TreeHash(reference);
        var launcher = Path.Combine(top, "launcher");
        var downloads = 0;
        Task<byte[]> Download(string url, CancellationToken _) {
            downloads++;
            Require(url == ViewRenderer.ArchiveUrl("c0ffee"), "wrong download address " + url);
            return Task.FromResult(Zip(Good));
        }
        var first = new ViewRenderer(launcher, top, () => null, Download, null, "c0ffee", pin);
        var folder = await first.Devtools(CancellationToken.None);
        await first.Devtools(CancellationToken.None);
        Require(downloads == 1 && folder == Path.Combine(launcher, ViewRenderer.DevtoolsFolder, "c0ffee") && File.Exists(Path.Combine(folder, "src", "cli.js")), "renderer not fetched once");
        await new ViewRenderer(launcher, top, () => null, Download, null, "c0ffee", pin).Devtools(CancellationToken.None);
        Require(downloads == 1, "a checked renderer folder was fetched again");
        File.AppendAllText(Path.Combine(folder, "src", "cli.js"), "// changed");
        await new ViewRenderer(launcher, top, () => null, Download, null, "c0ffee", pin).Devtools(CancellationToken.None);
        Require(downloads == 2 && ViewRenderer.TreeHash(folder) == pin, "a changed renderer folder was not replaced");
        var wrong = new ViewRenderer(Path.Combine(top, "launcher-wrong"), top, () => null, Download, null, "c0ffee", new string('0', 64));
        try { await wrong.Devtools(CancellationToken.None); throw new Exception("pin mismatch accepted"); }
        catch (InvalidDataException) { assertions++; }
        Require(!Directory.Exists(wrong.DevtoolsDirectory) && !Directory.EnumerateDirectories(Path.Combine(top, "launcher-wrong", ViewRenderer.DevtoolsFolder)).Any(),
            "a refused download left files behind");
        Require(ViewRenderer.DevtoolsCommit.Length == 40 && ViewRenderer.DevtoolsTreeHash.Length == 64 && ViewRenderer.DevtoolsTreeHash.All(Uri.IsHexDigit), "pin is not a full commit and SHA-256");
    }

    // A renderer whose folder is already in place and whose "node" is the given runner.
    private static ViewRenderer Fake(string top, string game, RenderRunner run, Func<string?>? node = null) {
        var launcher = Path.Combine(top, "fake-" + Guid.NewGuid().ToString("N"));
        var folder = Path.Combine(launcher, ViewRenderer.DevtoolsFolder, "c0ffee");
        ViewRenderer.Extract(Zip(Good), folder);
        return new ViewRenderer(launcher, game, node ?? (() => "/fake/node"), (_, _) => throw new IOException("no download in tests"), run, "c0ffee", ViewRenderer.TreeHash(folder));
    }

    private static Task<(int, string)> WritePng(string file, IReadOnlyList<string> arguments, string work, TimeSpan limit, CancellationToken cancel) {
        File.WriteAllBytes(arguments[arguments.ToList().IndexOf("--out") + 1], Png);
        return Task.FromResult((0, ""));
    }

    private static async Task Drawing(string top) {
        var game = Path.Combine(top, "game");
        Directory.CreateDirectory(game);
        string? work = null;
        IReadOnlyList<string>? seen = null;
        var renderer = Fake(top, game, (file, arguments, folder, limit, cancel) => {
            work = folder;
            seen = arguments;
            Require(file == "/fake/node" && limit == ViewRenderer.RenderLimit, "node or limit not passed");
            return WritePng(file, arguments, folder, limit, cancel);
        });
        var drawn = await renderer.Render(Encoding.UTF8.GetBytes(Dump), CancellationToken.None);
        Require(drawn.Status == 200 && drawn.Png!.SequenceEqual(Png), "fake draw did not return the PNG: " + drawn.Error);
        Require(seen![0].EndsWith(Path.Combine("src", "cli.js"), StringComparison.Ordinal) && seen[1] == "ingame" && seen[2] == "--root" && seen[3] == game
            && seen[4] == "--dump" && seen[6] == "--out", "renderer arguments changed: " + string.Join(" ", seen));
        Require(work != null && !Directory.Exists(work), "temp folder left behind");
        Require((await renderer.Render(Encoding.UTF8.GetBytes("[1,2]"), CancellationToken.None)).Status == 400, "non-dump accepted");
        Require((await renderer.Render(Encoding.UTF8.GetBytes("{\"region\":1"), CancellationToken.None)).Status == 400, "broken JSON accepted");
        Require((await renderer.Render(new byte[ViewRenderer.MaxDumpBytes + 1], CancellationToken.None)).Status == 413, "oversized dump accepted");
        Require((await renderer.Render([], CancellationToken.None)).Status == 413, "empty dump accepted");
        var noNode = Fake(top, game, WritePng, () => null);
        var missing = await noNode.Render(Encoding.UTF8.GetBytes(Dump), CancellationToken.None);
        Require(missing.Status == 503 && missing.Error!.Contains("Node.js", StringComparison.Ordinal), "missing node not reported");
        var noGame = await Fake(top, Path.Combine(top, "no-game"), WritePng).Render(Encoding.UTF8.GetBytes(Dump), CancellationToken.None);
        Require(noGame.Status == 503, "missing game folder not reported");
        var failing = Fake(top, game, (_, _, _, _, _) => Task.FromResult((1, "warming\nError: dump.region must be [x1, y1, x2, y2, z]\n")));
        var failed = await failing.Render(Encoding.UTF8.GetBytes(Dump), CancellationToken.None);
        Require(failed.Status == 500 && failed.Error!.EndsWith("dump.region must be [x1, y1, x2, y2, z]", StringComparison.Ordinal), "renderer failure not reported: " + failed.Error);
        var notPng = Fake(top, game, (_, arguments, _, _, _) => { File.WriteAllText(arguments[^1], "not a png at all"); return Task.FromResult((0, "")); });
        Require((await notPng.Render(Encoding.UTF8.GetBytes(Dump), CancellationToken.None)).Status == 500, "non-PNG output accepted");
    }

    private static async Task Busy(string top) {
        var game = Path.Combine(top, "game");
        var gate = new TaskCompletionSource();
        var started = 0;
        var renderer = Fake(top, game, async (file, arguments, work, limit, cancel) => {
            Interlocked.Increment(ref started);
            await gate.Task;
            return await WritePng(file, arguments, work, limit, cancel);
        });
        var dump = Encoding.UTF8.GetBytes(Dump);
        var queued = Enumerable.Range(0, ViewRenderer.MaxWaiting + 1).Select(_ => renderer.Render(dump, CancellationToken.None)).ToList();
        for (var i = 0; i < 100 && Volatile.Read(ref started) == 0; i++) await Task.Delay(10);
        var refused = await renderer.Render(dump, CancellationToken.None);
        Require(refused.Status == 503 && Volatile.Read(ref started) == 1, "busy limit not kept (one drawing, three waiting)");
        gate.SetResult();
        Require((await Task.WhenAll(queued)).All(result => result.Status == 200), "queued views not drawn");
        Require(started == ViewRenderer.MaxWaiting + 1, "views not drawn one at a time");
    }

    private static async Task<(int Status, string Type, byte[] Body)> Ask(int port, string request, byte[]? body = null) {
        using var client = new TcpClient();
        await client.ConnectAsync("127.0.0.1", port);
        var stream = client.GetStream();
        await stream.WriteAsync(Encoding.ASCII.GetBytes(request));
        if (body != null) await stream.WriteAsync(body);
        using var memory = new MemoryStream();
        await stream.CopyToAsync(memory);
        var all = memory.ToArray();
        var end = all.AsSpan().IndexOf("\r\n\r\n"u8);
        var head = Encoding.ASCII.GetString(all, 0, end).Split("\r\n");
        var type = head.First(line => line.StartsWith("Content-Type:", StringComparison.Ordinal))[13..].Trim();
        return (int.Parse(head[0].Split(' ')[1]), type, all[(end + 4)..]);
    }

    private static async Task Service(string top) {
        var groupRoot = Path.Combine(top, "group-root");
        Directory.CreateDirectory(groupRoot);
        var config = Path.Combine(top, "group.json");
        File.WriteAllText(config, JsonSerializer.Serialize(new { root = groupRoot }));
        var control = new HostControl("py", "gaia_host.py", "gaia.json", new HostGroup(config, "shard_group.py", "deploy.bat", "restart-host.bat"));
        var host = new HostProfile(Path.Combine(top, "game"), "civ13.dmb", 1714, null, Control: control);
        Require(RenderService.GroupRoot(host) == Path.GetFullPath(groupRoot), "group root not read");
        Require(RenderService.GroupRoot(host with { Control = control with { Group = null } }) == null, "group root without a group");
        File.WriteAllText(Path.Combine(top, "group-relative.json"), "{\"root\":\"relative\"}");
        Require(RenderService.GroupRoot(host with { Control = control with { Group = control.Group! with { Config = Path.Combine(top, "group-relative.json") } } }) == null, "relative group root accepted");

        using var service = new RenderService(groupRoot, Fake(top, Path.Combine(top, "game"), WritePng), () => true);
        service.Start();
        using (var announce = JsonDocument.Parse(File.ReadAllText(service.AnnouncePath))) {
            Require(announce.RootElement.GetProperty("schema").GetInt32() == 1 && announce.RootElement.GetProperty("port").GetInt32() == service.Port
                && announce.RootElement.GetProperty("token").GetString() == service.Token && service.Token.Length >= 40, "announce file wrong");
        }
        var port = service.Port;
        var auth = "Authorization: Bearer " + service.Token + "\r\n";
        var status = await Ask(port, $"GET /status HTTP/1.1\r\nHost: 127.0.0.1:{port}\r\n{auth}\r\n");
        Require(status.Status == 200 && Encoding.UTF8.GetString(status.Body).Contains("\"node\":true", StringComparison.Ordinal), "status not answered");
        Require((await Ask(port, $"GET /status HTTP/1.1\r\nHost: 127.0.0.1:{port}\r\n\r\n")).Status == 401, "missing token accepted");
        Require((await Ask(port, $"GET /status HTTP/1.1\r\nHost: 127.0.0.1:{port}\r\nAuthorization: Bearer {service.Token}x\r\n\r\n")).Status == 401, "wrong token accepted");
        Require((await Ask(port, $"GET /status HTTP/1.1\r\nHost: evil.example:{port}\r\n{auth}\r\n")).Status == 400, "other Host accepted");
        Require((await Ask(port, $"GET /status HTTP/1.1\r\nHost: 127.0.0.1:{port}\r\nOrigin: http://evil.example\r\n{auth}\r\n")).Status == 403, "web page Origin accepted");
        Require((await Ask(port, $"GET /render HTTP/1.1\r\nHost: 127.0.0.1:{port}\r\n{auth}\r\n")).Status == 404, "GET /render accepted");
        Require((await Ask(port, $"POST /render HTTP/1.1\r\nHost: 127.0.0.1:{port}\r\n{auth}\r\n")).Status == 411, "render without length accepted");
        Require((await Ask(port, $"POST /render HTTP/1.1\r\nHost: 127.0.0.1:{port}\r\n{auth}Content-Length: {ViewRenderer.MaxDumpBytes + 1}\r\n\r\n")).Status == 413, "oversized render accepted");
        var dump = Encoding.UTF8.GetBytes(Dump);
        var drawn = await Ask(port, $"POST /render HTTP/1.1\r\nHost: 127.0.0.1:{port}\r\n{auth}Content-Length: {dump.Length}\r\n\r\n", dump);
        Require(drawn.Status == 200 && drawn.Type == "image/png" && drawn.Body.SequenceEqual(Png), "render round trip failed");
        var bad = Encoding.UTF8.GetBytes("{}");
        var refused = await Ask(port, $"POST /render HTTP/1.1\r\nHost: localhost:{port}\r\n{auth}Content-Length: {bad.Length}\r\n\r\n", bad);
        Require(refused.Status == 400 && refused.Type.StartsWith("application/json", StringComparison.Ordinal), "bad dump not refused as JSON");
        service.Stop();
        Require(!File.Exists(service.AnnouncePath), "announce file left after stop");

        using var second = new RenderService(groupRoot, Fake(top, Path.Combine(top, "game"), WritePng), () => true);
        second.Start();
        File.WriteAllText(second.AnnouncePath, "{\"schema\":1,\"port\":1,\"token\":\"someone-else\"}");
        second.Stop();
        Require(File.Exists(second.AnnouncePath), "stop removed another launcher's announce file");
    }
}
