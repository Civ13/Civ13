using System.Diagnostics;
using System.Net;
using System.Net.Security;
using System.Net.Sockets;
using System.Security.Cryptography.X509Certificates;
using System.Text;
using System.Text.Json.Nodes;
using Civ13.Launcher;
using Civ13.Launcher.WebPanel;

// The phone panel (Civ13.exe --web-panel): settings, certificates, pairing, request parsing and routing, the status
// projection, and one real HTTPS round trip on loopback. Fake host scripts only; no server or real network is used.
static class WebPanelTests {
    private static int assertions;
    private static void Require(bool condition, string message) { assertions++; if (!condition) throw new Exception(message); }
    private static void Rejects(string json, string message) {
        try { PanelSettings.Parse(json); } catch (InvalidDataException) { assertions++; return; }
        throw new Exception("Accepted: " + message);
    }

    public static async Task<int> Run(string root) {
        assertions = 0;
        Settings();
        Certificates(root);
        Devices(root);
        await Parsing();
        await Routing(root);
        Projection();
        await Board(root);
        await Https(root);
        Console.WriteLine($"PASS web panel: {assertions} assertions; home-subnet settings, single-address CA with discarded key, pairing codes/tries/revoke, strict request parsing, origin/host/cookie checks, certificate download only while pairing, status allowlist, cached board, loopback HTTPS.");
        return assertions;
    }

    private static PanelSettings Home => PanelSettings.Parse("""{"schema":1,"bind":"192.168.1.8","lan_cidr":"192.168.1.0/24","port":8443}""");

    private static void Settings() {
        var home = Home;
        Require(home.Origin == "https://192.168.1.8:8443" && home.SetupPort == 8444 && home.CertificateAddress == "http://192.168.1.8:8444/ca.cer", "settings addresses");
        Require(home.Admits(IPAddress.Parse("192.168.1.77")) && home.Admits(IPAddress.Parse("192.168.1.77").MapToIPv6()), "home peer admitted");
        Require(!home.Admits(IPAddress.Parse("192.168.2.77")) && !home.Admits(IPAddress.Parse("8.8.8.8")) && !home.Admits(IPAddress.IPv6Loopback) && !home.Admits(null), "outside peer refused");
        Require(PanelSettings.Parse("""{"schema":1,"bind":"10.0.5.2","lan_cidr":"10.0.0.0/16","port":9000}""").Admits(IPAddress.Parse("10.0.200.1")), "10/16 home subnet");
        Rejects("""{"schema":1,"bind":"8.8.8.8","lan_cidr":"8.8.8.0/24","port":8443}""", "public subnet");
        Rejects("""{"schema":1,"bind":"0.0.0.0","lan_cidr":"192.168.1.0/24","port":8443}""", "wildcard bind");
        Rejects("""{"schema":1,"bind":"192.168.2.8","lan_cidr":"192.168.1.0/24","port":8443}""", "bind outside the subnet");
        Rejects("""{"schema":1,"bind":"192.168.1.0","lan_cidr":"192.168.1.0/24","port":8443}""", "network address as bind");
        Rejects("""{"schema":1,"bind":"192.168.1.255","lan_cidr":"192.168.1.0/24","port":8443}""", "broadcast as bind");
        Rejects("""{"schema":1,"bind":"192.168.1.8","lan_cidr":"192.168.1.5/24","port":8443}""", "subnet not at its first address");
        Rejects("""{"schema":1,"bind":"192.168.1.8","lan_cidr":"192.168.0.0/8","port":8443}""", "subnet wider than /16");
        Rejects("""{"schema":1,"bind":"fe80::1","lan_cidr":"192.168.1.0/24","port":8443}""", "IPv6");
        Rejects("""{"schema":1,"bind":"192.168.1.8","lan_cidr":"192.168.1.0/24","port":65535}""", "no room for the setup port");
        Rejects("""{"schema":1,"bind":"192.168.1.8","lan_cidr":"192.168.1.0/24","port":8443,"public":true}""", "unknown setting");
        Rejects("""{"schema":2,"bind":"192.168.1.8","lan_cidr":"192.168.1.0/24","port":8443}""", "future schema");
    }

    private static void Certificates(string root) {
        var dir = Path.Combine(root, "panel-certs");
        var now = DateTimeOffset.UtcNow;
        var address = IPAddress.Parse("192.168.1.8");
        var (server, authority, created) = PanelCertificates.Ensure(dir, address, now);
        using (server) {
            Require(created && server.HasPrivateKey, "a new server certificate with its key");
            Require(server.NotAfter.ToUniversalTime() <= (now + TimeSpan.FromDays(825)).UtcDateTime, "server lifetime within Apple's 825 days");
            using var ca = new X509Certificate2(authority);
            Require(!ca.HasPrivateKey, "the authority file holds no key");
            var constraint = ca.Extensions.Cast<X509Extension>().Single(extension => extension.Oid?.Value == "2.5.29.30");
            Require(constraint.Critical && constraint.RawData.AsSpan().IndexOf((byte[])[192, 168, 1, 8, 255, 255, 255, 255]) >= 0, "authority limited to the one address");
            Require(Trusted(server, authority), "server chains to the panel authority");
            using var other = new X509Certificate2(PanelCertificates.Create(IPAddress.Parse("192.168.1.9"), now).AuthorityDer);
            Require(!Trusted(server, other.RawData), "another panel authority does not vouch for this server");
        }
        var (again, sameAuthority, remade) = PanelCertificates.Ensure(dir, address, now);
        using (again) Require(!remade && sameAuthority.SequenceEqual(authority), "a valid certificate is kept");
        var (moved, newAuthority, movedMade) = PanelCertificates.Ensure(dir, IPAddress.Parse("192.168.1.20"), now);
        using (moved) Require(movedMade && !newAuthority.SequenceEqual(authority), "a new address makes a new authority");
        var (late, _, renewed) = PanelCertificates.Ensure(dir, IPAddress.Parse("192.168.1.20"), now + TimeSpan.FromDays(790));
        using (late) Require(renewed, "a certificate near expiry is renewed");
    }

    private static bool Trusted(X509Certificate2 server, byte[] authorityDer) {
        using var chain = new X509Chain();
        using var ca = new X509Certificate2(authorityDer);
        chain.ChainPolicy.TrustMode = X509ChainTrustMode.CustomRootTrust;
        chain.ChainPolicy.CustomTrustStore.Add(ca);
        chain.ChainPolicy.RevocationMode = X509RevocationMode.NoCheck;
        chain.ChainPolicy.ApplicationPolicy.Add(new System.Security.Cryptography.Oid("1.3.6.1.5.5.7.3.1"));
        return chain.Build(new X509Certificate2(server.RawData));
    }

    private static void Devices(string root) {
        var dir = Path.Combine(root, "panel-devices");
        var now = DateTimeOffset.UtcNow;
        Require(PanelDevices.Pair(dir, "12345678", "x", now).Result == PanelDevices.PairResult.NoCode, "no code open");
        var code = PanelDevices.StartPairing(dir, now);
        Require(code.Length == 8 && code.All(char.IsAsciiDigit) && PanelDevices.PairingOpen(dir, now), "code opened");
        Require(!File.ReadAllText(Path.Combine(dir, PanelDevices.PairingFile)).Contains(code), "code stored only as a hash");
        var wrong = code == "00000000" ? "00000001" : "00000000";
        Require(PanelDevices.Pair(dir, wrong, "x", now).Result == PanelDevices.PairResult.WrongCode, "wrong code");
        Require(PanelDevices.Pair(dir, code, "x", now + PanelDevices.CodeLifetime).Result == PanelDevices.PairResult.NoCode, "expired code");
        code = PanelDevices.StartPairing(dir, now);
        var (result, token, device) = PanelDevices.Pair(dir, code, "  Val's <phone>\u0007 ", now);
        Require(result == PanelDevices.PairResult.Paired && token is { Length: 43 } && device!.Name == "Val's phone", "paired with a clean name");
        Require(PanelDevices.Pair(dir, code, "again", now).Result == PanelDevices.PairResult.NoCode, "a used code is spent");
        Require(!File.ReadAllText(Path.Combine(dir, PanelDevices.DevicesFile)).Contains(token!), "device key stored only as a hash");
        Require(PanelDevices.Find(dir, token)?.Id == device!.Id && PanelDevices.Find(dir, token![..42] + (token[42] == 'A' ? "B" : "A")) == null && PanelDevices.Find(dir, null) == null, "device lookup");
        code = PanelDevices.StartPairing(dir, now);
        for (var i = 0; i < PanelDevices.MaxTries - 1; i++) Require(PanelDevices.Pair(dir, wrong, "x", now).Result == PanelDevices.PairResult.WrongCode, "wrong try");
        Require(PanelDevices.Pair(dir, wrong, "x", now).Result == PanelDevices.PairResult.TooManyTries && !PanelDevices.PairingOpen(dir, now), "five wrong tries close the code");
        Require(PanelDevices.Pair(dir, code, "x", now).Result == PanelDevices.PairResult.NoCode, "the right code after lockout");
        Require(PanelDevices.Revoke(dir, device.Id) && PanelDevices.Find(dir, token) == null && !PanelDevices.Revoke(dir, device.Id), "revoke signs out");
        for (var i = 0; i < PanelDevices.MaxDevices; i++)
            Require(PanelDevices.Pair(dir, PanelDevices.StartPairing(dir, now), "p" + i, now).Result == PanelDevices.PairResult.Paired, "fill devices");
        Require(PanelDevices.Pair(dir, PanelDevices.StartPairing(dir, now), "one more", now).Result == PanelDevices.PairResult.Full, "device cap");
    }

    private static async Task<PanelRequest?> Parse(string text) => await PanelServer.Read(new MemoryStream(Encoding.Latin1.GetBytes(text)), IPAddress.Loopback, CancellationToken.None);

    private static async Task Parsing() {
        var post = await Parse("POST /api/pair?x=1 HTTP/1.1\r\nHost: a\r\nContent-Length: 4\r\n\r\nabcd");
        Require(post is { Method: "POST", Path: "/api/pair" } && Encoding.ASCII.GetString(post.Body) == "abcd", "POST parsed");
        Require(await Parse("GET / HTTP/1.1\r\nHost: a\r\nHost: b\r\n\r\n") == null, "duplicate header refused");
        Require(await Parse("POST / HTTP/1.1\r\nTransfer-Encoding: chunked\r\n\r\n") == null, "chunked refused");
        Require(await Parse("POST / HTTP/1.1\r\nContent-Length: 2000\r\n\r\n") == null, "large body refused");
        Require(await Parse("GET / HTTP/1.1\r\nX: " + new string('a', 9000) + "\r\n\r\n") == null, "large headers refused");
        Require(await Parse("GET http://evil/ HTTP/1.1\r\n\r\n") == null && await Parse("BREW / HTTP/1.1\r\n\r\n") == null, "odd request lines refused");
        Require(await Parse("GET / HTTP/1.1\r\nHost: a\r\n\r\nextra") == null, "body without a length refused");
        var stream = new MemoryStream();
        await PanelServer.Write(stream, PanelResponse.Error(404, "x"), CancellationToken.None);
        var head = Encoding.Latin1.GetString(stream.ToArray());
        Require(head.StartsWith("HTTP/1.1 404 ") && head.Contains("Content-Security-Policy: default-src 'self'") && head.Contains("Cache-Control: no-store"), "security headers on every answer");
    }

    private static PanelRequest Request(string method, string path, IPAddress? peer = null, string? host = "192.168.1.8:8443", string? origin = null,
            string? cookie = null, string? body = null, string type = "application/json") {
        var headers = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);
        if (host != null) headers["Host"] = host;
        if (origin != null) headers["Origin"] = origin;
        if (cookie != null) headers["Cookie"] = cookie;
        if (body != null) headers["Content-Type"] = type;
        return new PanelRequest(method, path, headers, Encoding.UTF8.GetBytes(body ?? ""), peer ?? IPAddress.Parse("192.168.1.50"));
    }

    private static async Task Routing(string root) {
        var dir = Path.Combine(root, "panel-routing");
        var now = DateTimeOffset.UtcNow;
        var ca = PanelCertificates.Create(IPAddress.Parse("192.168.1.8"), now).AuthorityDer;
        var reads = 0;
        var server = new PanelServer(Home, dir, null!, ca, () => { reads++; return Task.FromResult(new JsonObject { ["regions"] = new JsonArray() }); }, () => now);
        Require((await server.Respond(Request("GET", "/", IPAddress.Parse("8.8.8.8")), true)).Status == 403, "outside peer refused");
        Require((await server.Respond(Request("GET", "/", host: "evil.example:8443"), true)).Status == 421, "foreign Host refused (DNS rebinding)");
        Require((await server.Respond(Request("GET", "/", host: null), true)).Status == 421, "missing Host refused");
        var page = await server.Respond(Request("GET", "/"), true);
        Require(page.Status == 200 && page.ContentType.StartsWith("text/html") && Encoding.UTF8.GetString(page.Body).Contains("panel.js"), "page served from the launcher");
        Require((await server.Respond(Request("GET", "/panel.js"), true)).Status == 200 && (await server.Respond(Request("GET", "/../host.json"), true)).Status == 404, "only the page's own files");
        Require((await server.Respond(Request("GET", "/api/status"), true)).Status == 401 && reads == 0, "status needs a paired phone");
        var session = await server.Respond(Request("GET", "/api/session"), true);
        Require(Encoding.UTF8.GetString(session.Body) == """{"paired":false,"device":null}""", "unpaired session");

        var code = PanelDevices.StartPairing(dir, now);
        var pairBody = $$"""{"code":"{{code[..4]}} {{code[4..]}}","name":"Phone"}""";
        Require((await server.Respond(Request("POST", "/api/pair", body: pairBody), true)).Status == 403, "pairing without Origin refused");
        Require((await server.Respond(Request("POST", "/api/pair", origin: "https://evil.example", body: pairBody), true)).Status == 403, "cross-site pairing refused");
        Require((await server.Respond(Request("POST", "/api/pair", origin: Home.Origin, body: pairBody, type: "text/plain"), true)).Status == 415, "non-JSON pairing refused");
        Require((await server.Respond(Request("POST", "/api/pair", origin: Home.Origin, body: "{\"code\":5}"), true)).Status == 400, "malformed pairing refused");
        var paired = await server.Respond(Request("POST", "/api/pair", origin: Home.Origin, body: pairBody), true);
        var cookie = paired.Headers.Single(header => header.Name == "Set-Cookie").Value;
        Require(paired.Status == 200 && cookie.Contains("Secure") && cookie.Contains("HttpOnly") && cookie.Contains("SameSite=Strict"), "paired with a locked-down cookie");
        var pair = cookie.Split(';')[0];
        var status = await server.Respond(Request("GET", "/api/status", cookie: "other=1; " + pair), true);
        Require(status.Status == 200 && reads == 1, "paired phone reads status");
        Require((await server.Respond(Request("GET", "/api/status", cookie: pair + "; " + pair), true)).Status == 401, "two panel cookies refused");
        Require((await server.Respond(Request("POST", "/api/status", origin: Home.Origin, cookie: pair, body: "{}"), true)).Status == 405, "no actions in phase 1");

        // The certificate download: plain HTTP, only while a code is open, only at the setup address.
        Require((await server.Respond(Request("GET", "/ca.cer", host: "192.168.1.8:8444"), false)).Status == 404, "no download without an open code");
        PanelDevices.StartPairing(dir, now);
        var download = await server.Respond(Request("GET", "/ca.cer", host: "192.168.1.8:8444"), false);
        Require(download.Status == 200 && download.Body.SequenceEqual(ca) && download.ContentType == "application/x-x509-ca-cert", "certificate download while pairing");
        Require((await server.Respond(Request("GET", "/api/status", host: "192.168.1.8:8444", cookie: pair), false)).Status == 404, "plain HTTP serves nothing else");
        Require((await server.Respond(Request("GET", "/ca.cer", host: "evil:8444"), false)).Status == 404, "setup port checks Host");
        for (var i = 0; i < 9; i++) await server.Respond(Request("POST", "/api/pair", origin: Home.Origin, body: """{"code":"1","name":"x"}"""), true);
        Require((await server.Respond(Request("POST", "/api/pair", origin: Home.Origin, body: pairBody), true)).Status == 429, "pairing tries limited per minute");
    }

    private static void Projection() {
        var card = new RegionCard("gaia", "Gaia", true, RegionRun.Running, "Running", 4, RegionBuild.Behind, "2 behind", null, "port 1720", null) {
            Problems = [new RegionProblem("k", "Save failed.", "Open the log.", [new RegionFix("Open log", RegionFix.OpenLog)])],
            LastSuccessfulSave = DateTimeOffset.Parse("2026-12-06T05:00:00Z"),
        };
        var other = card with { Id = "deep", Name = "Deep", Mainland = false, Problems = [], Run = RegionRun.Asleep };
        var json = PanelStatus.Project([other, card], ["Manager, x: y"], DateTimeOffset.Parse("2026-12-06T06:00:00Z"), null);
        var first = json["regions"]![0]!.AsObject();
        Require(first["id"]!.GetValue<string>() == "gaia" && json["regions"]![1]!["run"]!.GetValue<string>() == "asleep", "mainland first");
        Require(first.Select(property => property.Key).Order().SequenceEqual(new[] { "activity", "build", "buildText", "clock", "id", "lastSave", "mainland", "name", "notes", "players", "problems", "run", "runText" }), "fixed region fields only");
        Require(first["problems"]![0]!.AsObject().Select(property => property.Key).Order().SequenceEqual(new[] { "nextStep", "severity", "text" })
            && first["problems"]![0]!["severity"]!.GetValue<string>() == "needs-you", "problems without fix actions");
        Require(json["manager"]![0]!.GetValue<string>() == "Manager, x: y" && json["checkedAt"]!.GetValue<string>().StartsWith("2026-12-06T06:00"), "manager lines and time");
    }

    private static async Task Board(string root) {
        var dir = Path.Combine(root, "panel-board");
        Directory.CreateDirectory(dir);
        var control = new HostControl("/usr/bin/python3", Path.Combine(dir, "gaia_host.py"), Path.Combine(dir, "gaia.json"),
            new HostGroup(Path.Combine(dir, "missing-group.json"), Path.Combine(dir, "shard_group.py"), Path.Combine(dir, "deploy.bat"), Path.Combine(dir, "restart-host.bat")));
        var host = new HostProfile(dir, "civ13.dmb", 1714, null, null, control);
        var steps = new List<string>();
        var now = DateTimeOffset.UtcNow;
        var board = new PanelBoard(host, step => {
            lock (steps) steps.Add(string.Join(' ', step.ArgumentList));
            return step.ArgumentList.Contains("check-update")
                ? (0, """{"ok":true,"regions":{"gaia":{"behind":2,"can_update":true}}}""")
                : (0, """{"ok":true,"regions":{"gaia":{"state":"awake","world":{"clients":3}},"deep":{"state":"asleep"}}}""");
        }, () => now);
        var status = await board.Read();
        Require(status["regions"]!.AsArray().Count == 2 && status["regions"]![0]!["players"]!.GetValue<int>() == 3 && status["problem"] == null, "board from group status");
        await board.Read();
        lock (steps) Require(steps.Count(step => step.EndsWith(" status")) == 1, "status cached for phones");
        for (var wait = 0; wait < 50 && !steps.Any(step => step.Contains("check-update")); wait++) await Task.Delay(20);
        lock (steps) Require(steps.All(step => step.EndsWith(" status") || step.EndsWith(" check-update")), "the panel runs only status and check-update");
        now += PanelBoard.StatusEvery;
        await Task.Delay(100);
        status = await board.Read();
        Require(status["regions"]!.AsArray().Any(region => region!["build"]!.GetValue<string>() == "behind"), "update check shown on the board");
        lock (steps) Require(steps.Count(step => step.EndsWith(" check-update")) == 1, "update check not repeated within its interval");
    }

    private static async Task Https(string root) {
        var dir = Path.Combine(root, "panel-https");
        var now = DateTimeOffset.UtcNow;
        var (certificate, authority, _) = PanelCertificates.Ensure(dir, IPAddress.Loopback, now);
        using var _certificate = certificate;
        int Free() { var probe = new TcpListener(IPAddress.Loopback, 0); probe.Start(); var port = ((IPEndPoint)probe.LocalEndpoint).Port; probe.Stop(); return port; }
        var port = Free();
        var setupPort = Free();
        var loopback = new PanelSettings(IPAddress.Loopback, IPAddress.Parse("127.0.0.0"), 8, port);
        using var stop = new CancellationTokenSource();
        var server = new PanelServer(loopback, dir, certificate, authority, () => Task.FromResult(new JsonObject()));
        var running = server.Run(stop.Token, port, setupPort);
        try {
            using var client = new TcpClient();
            await client.ConnectAsync(IPAddress.Loopback, port);
            using var tls = new SslStream(client.GetStream(), false, (_, presented, _, _) => presented != null && Trusted(new X509Certificate2(presented), authority));
            await tls.AuthenticateAsClientAsync(new SslClientAuthenticationOptions { TargetHost = "127.0.0.1" });
            await tls.WriteAsync(Encoding.ASCII.GetBytes($"GET /api/session HTTP/1.1\r\nHost: 127.0.0.1:{port}\r\n\r\n"));
            var answer = await new StreamReader(tls).ReadToEndAsync();
            Require(answer.StartsWith("HTTP/1.1 200 ") && answer.EndsWith("""{"paired":false,"device":null}"""), "HTTPS round trip on loopback");
        } finally {
            stop.Cancel();
            await running;
        }
    }
}
