using System.Diagnostics;
using System.Net;
using System.Net.Security;
using System.Net.Sockets;
using System.Security.Cryptography.X509Certificates;
using System.Text;
using System.Text.Json;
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
        await Actions(root);
        await Operator(root);
        await OperatorView(root);
        await Https(root);
        Console.WriteLine($"PASS web panel: {assertions} assertions; home-subnet settings, automatic home networks, multi-address CA with discarded key, pairing codes/tries/revoke, strict request parsing, origin/host/cookie checks, certificate download only while pairing, status allowlist, cached board, phone actions (offer rules, Gateway hour, confirm, replay, expiry, busy, desktop-only refusals, unsaved deploy, bot, ack, interrupted receipts), operator reads (role, allowlist, argument checks, hidden types, stop on first unauthorized, read limit, loopback Topic framing), operator value changes (plain values, never-set names, confirm, changed-since-look refusal, one set_var, read-back, replay, expiry, write limit), operator verbs (PC list, refused names, offered by the world, arguments, confirm, job follow, output, replay, taken off the list), operator pictures (job and poll, owner only, handed over once, renderer details kept on the PC, role, target and radius checks, parts in order with pacing, view swapped mid-read, renderer errors, picture limit, stop on unauthorized), loopback HTTPS.");
        return assertions;
    }

    private static PanelSettings Home => PanelSettings.Parse("""{"schema":1,"bind":"192.168.1.8","lan_cidr":"192.168.1.0/24","port":8443}""")!;

    private static void Settings() {
        var home = Home;
        Require(home.Origin == "https://192.168.1.8:8443" && home.SetupPort == 8444 && home.CertificateAddress == "http://192.168.1.8:8444/ca.cer", "settings addresses");
        Require(home.Admits(IPAddress.Parse("192.168.1.77")) && home.Admits(IPAddress.Parse("192.168.1.77").MapToIPv6()), "home peer admitted");
        Require(!home.Admits(IPAddress.Parse("192.168.2.77")) && !home.Admits(IPAddress.Parse("8.8.8.8")) && !home.Admits(IPAddress.IPv6Loopback) && !home.Admits(null), "outside peer refused");
        Require(PanelSettings.Parse("""{"schema":1,"bind":"10.0.5.2","lan_cidr":"10.0.0.0/16","port":9000}""")!.Admits(IPAddress.Parse("10.0.200.1")), "10/16 home subnet");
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
        Rejects("""{"schema":1,"bind":"192.168.1.8","port":8443}""", "bind without lan_cidr");
        Rejects("""{"schema":1,"enabled":"no"}""", "enabled must be a boolean");
        Require(!home.Automatic && home.FirewallCommand.Contains("localport=8443-8444 remoteip=localsubnet profile=private"), "one firewall rule for the home subnets");

        // No setup (Val 2026-12-20): no file or a file without an address means automatic on 8443; enabled false turns it off.
        Require(PanelSettings.Parse("""{"schema":1}""") is { Automatic: true, Port: 8443, Homes.Count: 0 }, "schema-only file is automatic");
        Require(PanelSettings.Parse("""{"schema":1,"port":9000}""") is { Automatic: true, Port: 9000 }, "automatic on another port");
        Require(PanelSettings.Parse("""{"schema":1,"enabled":false}""") == null && PanelSettings.Parse("""{"schema":1,"enabled":true}""") is { Automatic: true }, "enabled switch");
        PanelSettings.PanelAdapter Adapter(string address, int prefix, bool gateway = true) => new(IPAddress.Parse(address), prefix, gateway);
        var homes = PanelSettings.Discover([
            Adapter("192.168.0.17", 24), Adapter("172.29.80.1", 20, gateway: false), Adapter("10.2.3.4", 8), Adapter("8.8.4.4", 24),
            Adapter("192.168.0.17", 24), Adapter("192.168.5.0", 24), Adapter("100.64.1.2", 10), Adapter("192.168.9.9", 32)]);
        Require(homes.Count == 2 && homes[0] == new PanelHome(IPAddress.Parse("192.168.0.17"), IPAddress.Parse("192.168.0.0"), 24), "home Wi-Fi found first");
        Require(homes[1] == new PanelHome(IPAddress.Parse("10.2.3.4"), IPAddress.Parse("10.2.0.0"), 16), "a /8 office network narrowed to the /16 around this PC");
        var root = Path.Combine(Path.GetTempPath(), "panel-settings-" + Guid.NewGuid().ToString("N"));
        Directory.CreateDirectory(root);
        try {
            var auto = PanelSettings.Load(root, () => [Adapter("192.168.0.17", 24), Adapter("10.2.3.4", 16)])!;
            Require(auto.Automatic && auto.Origin == "https://192.168.0.17:8443" && auto.Origins.SequenceEqual(["https://192.168.0.17:8443", "https://10.2.3.4:8443"])
                && auto.CertificateAddress == "http://192.168.0.17:8444/ca.cer" && PanelSettings.Enabled(root), "no file: on, on every home network");
            Require(auto.Admits(IPAddress.Parse("10.2.200.1")) && auto.Admits(IPAddress.Parse("192.168.0.40")) && !auto.Admits(IPAddress.Parse("172.29.80.5")), "peers of every home admitted, others not");
            Require(auto.HomeFor("10.2.3.4:8443", IPAddress.Parse("10.2.9.9"), false)?.Bind.ToString() == "10.2.3.4"
                && auto.HomeFor("10.2.3.4:8443", IPAddress.Parse("192.168.0.40"), false) == null
                && auto.HomeFor("192.168.0.17:8444", IPAddress.Parse("192.168.0.40"), true) != null
                && auto.HomeFor("192.168.0.17:8444", IPAddress.Parse("192.168.0.40"), false) == null, "Host must be the address of the peer's own home");
            Require(PanelSettings.Load(root, () => [])!.Homes.Count == 0, "no home network found");
            File.WriteAllText(Path.Combine(root, PanelSettings.FileName), """{"schema":1,"enabled":false}""");
            Require(PanelSettings.Load(root) == null && !PanelSettings.Enabled(root), "turned off by the file");
            File.WriteAllText(Path.Combine(root, PanelSettings.FileName), """{"schema":1,"bind":"192.168.0.17","lan_cidr":"192.168.0.0/24","port":8443}""");
            Require(PanelSettings.Load(root, () => [Adapter("10.2.3.4", 16)]) is { Automatic: false, Homes.Count: 1 } fixedHome && fixedHome.Origin == "https://192.168.0.17:8443",
                "a fixed address in the file keeps working (hosts set up before 2.3)");
        } finally { Directory.Delete(root, true); }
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

        // Several home networks: one certificate names them all, and its authority is limited to exactly those.
        IPAddress[] both = [IPAddress.Parse("192.168.0.17"), IPAddress.Parse("10.2.3.4")];
        var (multi, multiAuthority, multiMade) = PanelCertificates.Ensure(dir, both, now);
        using (multi) {
            var names = multi.Extensions.OfType<X509SubjectAlternativeNameExtension>().Single().EnumerateIPAddresses().ToArray();
            Require(multiMade && names.Length == 2 && names.Contains(both[0]) && names.Contains(both[1]), "server certificate names every home address");
            using var ca = new X509Certificate2(multiAuthority);
            var constraint = ca.Extensions.Cast<X509Extension>().Single(extension => extension.Oid?.Value == "2.5.29.30").RawData.AsSpan();
            Require(constraint.IndexOf((byte[])[192, 168, 0, 17, 255, 255, 255, 255]) >= 0 && constraint.IndexOf((byte[])[10, 2, 3, 4, 255, 255, 255, 255]) >= 0,
                "authority limited to the home addresses");
            Require(Trusted(multi, multiAuthority), "multi-address server chains to its authority");
        }
        var (kept, keptAuthority, keptMade) = PanelCertificates.Ensure(dir, [both[0]], now);
        using (kept) Require(!keptMade && keptAuthority.SequenceEqual(multiAuthority), "an adapter going away keeps the certificate (phones need not reinstall)");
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
        Require(!PanelDevices.Find(dir, token)!.Operator, "a new phone has no operator page");
        Require(PanelDevices.SetOperator(dir, device.Id, true) && PanelDevices.Find(dir, token)!.Operator && PanelDevices.List(dir).Single(each => each.Id == device.Id).Operator,
            "operator page given on the desktop");
        Require(PanelDevices.SetOperator(dir, device.Id, false) && !PanelDevices.Find(dir, token)!.Operator && !PanelDevices.SetOperator(dir, "ffffffff", true), "operator page taken away");
        Require(PanelCommand.Parse(["--web-panel", "--operator", device.Id, "on"], out var on) == ("operator", device.Id, null) && on, "--operator parsed");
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
        var backend = new FakeBackend();
        var server = new PanelServer(Home, dir, null!, ca, backend, () => now);
        Require((await server.Respond(Request("GET", "/", IPAddress.Parse("8.8.8.8")), true)).Status == 403, "outside peer refused");
        Require((await server.Respond(Request("GET", "/", host: "evil.example:8443"), true)).Status == 421, "foreign Host refused (DNS rebinding)");
        Require((await server.Respond(Request("GET", "/", host: null), true)).Status == 421, "missing Host refused");
        var page = await server.Respond(Request("GET", "/"), true);
        Require(page.Status == 200 && page.ContentType.StartsWith("text/html") && Encoding.UTF8.GetString(page.Body).Contains("panel.js"), "page served from the launcher");
        Require((await server.Respond(Request("GET", "/panel.js"), true)).Status == 200 && (await server.Respond(Request("GET", "/../host.json"), true)).Status == 404, "only the page's own files");
        Require((await server.Respond(Request("GET", "/api/status"), true)).Status == 401 && backend.Reads == 0, "status needs a paired phone");
        var session = await server.Respond(Request("GET", "/api/session"), true);
        Require(Encoding.UTF8.GetString(session.Body) == """{"paired":false,"device":null,"operator":false}""", "unpaired session");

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
        Require(status.Status == 200 && backend.Reads == 1, "paired phone reads status");
        Require((await server.Respond(Request("GET", "/api/status", cookie: pair + "; " + pair), true)).Status == 401, "two panel cookies refused");
        Require((await server.Respond(Request("POST", "/api/status", origin: Home.Origin, cookie: pair, body: "{}"), true)).Status == 405, "status is GET only");
        Require((await server.Respond(Request("POST", "/api/act", origin: "https://evil.example", cookie: pair, body: "{}"), true)).Status == 403 && backend.Acts == 0, "cross-site action refused");
        Require((await server.Respond(Request("POST", "/api/act", origin: Home.Origin, body: "{}"), true)).Status == 401 && backend.Acts == 0, "unpaired action refused");
        Require((await server.Respond(Request("POST", "/api/act", origin: Home.Origin, cookie: pair, body: "{}", type: "text/plain"), true)).Status == 415, "non-JSON action refused");
        Require((await server.Respond(Request("POST", "/api/prepare", origin: Home.Origin, cookie: pair, body: "{\"action\":\"stop\"}"), true)).Status == 200 && backend.Prepares == 1, "paired question reaches the backend");
        Require((await server.Respond(Request("POST", "/api/act", origin: Home.Origin, cookie: pair, body: "[]"), true)).Status == 400, "non-object action refused");
        Require((await server.Respond(Request("GET", "/api/receipts", cookie: pair), true)).Status == 200, "receipts for a paired phone");
        for (var i = 0; i < 40; i++) await server.Respond(Request("POST", "/api/act", origin: Home.Origin, cookie: pair, body: "{}"), true);
        Require((await server.Respond(Request("POST", "/api/act", origin: Home.Origin, cookie: pair, body: "{}"), true)).Status == 429, "actions limited per phone per minute");

        // The certificate download: plain HTTP, only while a code is open, only at the setup address.
        Require((await server.Respond(Request("GET", "/ca.cer", host: "192.168.1.8:8444"), false)).Status == 404, "no download without an open code");
        PanelDevices.StartPairing(dir, now);
        var download = await server.Respond(Request("GET", "/ca.cer", host: "192.168.1.8:8444"), false);
        Require(download.Status == 200 && download.Body.SequenceEqual(ca) && download.ContentType == "application/x-x509-ca-cert", "certificate download while pairing");
        Require((await server.Respond(Request("GET", "/api/status", host: "192.168.1.8:8444", cookie: pair), false)).Status == 404, "plain HTTP serves nothing else");
        Require((await server.Respond(Request("GET", "/ca.cer", host: "evil:8444"), false)).Status == 404, "setup port checks Host");
        for (var i = 0; i < 9; i++) await server.Respond(Request("POST", "/api/pair", origin: Home.Origin, body: """{"code":"1","name":"x"}"""), true);
        Require((await server.Respond(Request("POST", "/api/pair", origin: Home.Origin, body: pairBody), true)).Status == 429, "pairing tries limited per minute");

        // Automatic settings with two home networks: each answers only for its own peers, with its own origin.
        var wifi = new PanelHome(IPAddress.Parse("192.168.1.8"), IPAddress.Parse("192.168.1.0"), 24);
        var wired = new PanelHome(IPAddress.Parse("10.2.3.4"), IPAddress.Parse("10.2.0.0"), 16);
        var multi = new PanelServer(new PanelSettings([wifi, wired], 8443, true), Path.Combine(root, "panel-routing-multi"), null!, ca, new FakeBackend(), () => now);
        var wiredPeer = IPAddress.Parse("10.2.9.9");
        Require((await multi.Respond(Request("GET", "/", wiredPeer, host: "10.2.3.4:8443"), true)).Status == 200, "second home network served");
        Require((await multi.Respond(Request("GET", "/", wiredPeer, host: "192.168.1.8:8443"), true)).Status == 421, "a peer may not use another home's address");
        Require((await multi.Respond(Request("POST", "/api/pair", wiredPeer, host: "10.2.3.4:8443", origin: "https://192.168.1.8:8443", body: pairBody), true)).Status == 403,
            "origin must be the address the page was opened on");
        multi.Update(new PanelSettings([wifi], 8443, true), null!, ca);
        Require((await multi.Respond(Request("GET", "/", wiredPeer, host: "10.2.3.4:8443"), true)).Status == 403, "a home network that went away is no longer served");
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
        var remote = card with { Id = "box2-land", Name = "Far", Mainland = false, Run = RegionRun.Remote, RunText = "Remote", Host = "box2", Problems = [] };
        var remoteJson = PanelStatus.Project([remote], [], DateTimeOffset.Parse("2026-12-06T06:00:00Z"), null);
        var remoteRow = remoteJson["regions"]![0]!.AsObject();
        Require(remoteRow["run"]!.GetValue<string>() == "remote" && remoteRow["host"]!.GetValue<string>() == "box2", "remote region emits host");
        var underscoreRemote = remote with { Host = "box_2" };
        var underscoreRow = PanelStatus.Project([underscoreRemote], [], DateTimeOffset.Parse("2026-12-06T06:00:00Z"), null)["regions"]![0]!.AsObject();
        Require(underscoreRow["host"]!.GetValue<string>() == "box_2", "remote region preserves underscore in PanelStatus host");
        Require(PanelCatalog.ForRegion(remote, false, DateTimeOffset.Parse("2026-12-06T06:00:00Z")).Count == 0, "remote card offers no local panel actions");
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
        var status = (await board.Read()).Json;
        Require(status["regions"]!.AsArray().Count == 2 && status["regions"]![0]!["players"]!.GetValue<int>() == 3 && status["problem"] == null, "board from group status");
        await board.Read();
        lock (steps) Require(steps.Count(step => step.EndsWith(" status")) == 1, "status cached for phones");
        for (var wait = 0; wait < 50 && !steps.Any(step => step.Contains("check-update")); wait++) await Task.Delay(20);
        lock (steps) Require(steps.All(step => step.EndsWith(" status") || step.EndsWith(" check-update") || step.EndsWith(" translator-status")), "reading the board runs only status reads and check-update");
        now += PanelBoard.StatusEvery;
        await Task.Delay(100);
        status = (await board.Read()).Json;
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
        var server = new PanelServer(loopback, dir, certificate, authority, new FakeBackend());
        var running = server.Run(stop.Token, port, setupPort);
        try {
            using var client = new TcpClient();
            await client.ConnectAsync(IPAddress.Loopback, port);
            using var tls = new SslStream(client.GetStream(), false, (_, presented, _, _) => presented != null && Trusted(new X509Certificate2(presented), authority));
            await tls.AuthenticateAsClientAsync(new SslClientAuthenticationOptions { TargetHost = "127.0.0.1" });
            await tls.WriteAsync(Encoding.ASCII.GetBytes($"GET /api/session HTTP/1.1\r\nHost: 127.0.0.1:{port}\r\n\r\n"));
            var answer = await new StreamReader(tls).ReadToEndAsync();
            Require(answer.StartsWith("HTTP/1.1 200 ") && answer.EndsWith("""{"paired":false,"device":null,"operator":false}"""), "HTTPS round trip on loopback");
        } finally {
            stop.Cancel();
            await running;
        }
    }

    private sealed class FakeBackend : IPanelBackend {
        public int Reads, Prepares, Acts;
        public Task<JsonObject> Status() { Reads++; return Task.FromResult(new JsonObject { ["regions"] = new JsonArray() }); }
        public Task<PanelResponse> Prepare(PanelDevice device, JsonObject body) { Prepares++; return Task.FromResult(PanelResponse.Json(200, new JsonObject())); }
        public PanelResponse Act(PanelDevice device, JsonObject body) { Acts++; return PanelResponse.Error(410, "x"); }
        public JsonObject Receipts() => new() { ["receipts"] = new JsonArray() };
    }

    private static async Task Operator(string root) {
        var dir = Path.Combine(root, "panel-operator");
        var groupRoot = Path.Combine(dir, "regions");
        Directory.CreateDirectory(groupRoot);
        var config = Path.Combine(dir, "earth.json");
        File.WriteAllText(config, JsonSerializer.Serialize(new { root = groupRoot, regions = new object[] { new { id = "gaia", name = "Gaia", port = 5001 }, new { id = "asia", name = "Asia", port = 5002 } } }));
        var control = new HostControl("/usr/bin/python3", Path.Combine(dir, "gaia_host.py"), Path.Combine(dir, "gaia.json"),
            new HostGroup(config, Path.Combine(dir, "shard_group.py"), Path.Combine(dir, "deploy.bat"), Path.Combine(dir, "restart-host.bat")));
        var host = new HostProfile(dir, "civ13.dmb", 1714, null, null, control);
        var now = DateTimeOffset.Parse("2026-12-20T22:00:00Z");
        var sent = new List<(int Port, Dictionary<string, string> Query)>();
        Func<Dictionary<string, string>, string> answer = query => $$$"""{"ok":true,"request_id":"{{{query["request_id"]}}}","result":{"players":1}}""";
        Task<string> Transport(int port, string query, CancellationToken token) {
            var fields = query.TrimStart('?').Split('&').Select(part => part.Split('=', 2)).ToDictionary(pair => pair[0], pair => Uri.UnescapeDataString(pair[1]));
            lock (sent) sent.Add((port, fields));
            return Task.FromResult(answer(fields));
        }
        var backend = new PanelBackend(host, Path.Combine(dir, "state"), new PanelRunners((_ => (0, "{}")), ((_, _) => 0), BotCommand.System, ((_, _, _, _, _) => "")), () => now, null, Transport, _ => Task.CompletedTask);
        var page = (IPanelOperator)backend;
        var plain = new PanelDevice("bbbb0001", "Plain", now);
        var val = new PanelDevice("bbbb0002", "Val's", now, true);
        async Task<(int Status, JsonObject Json)> Ask(PanelDevice device, string body) {
            var response = await page.Operator(device, JsonNode.Parse(body)!.AsObject());
            return (response.Status, JsonNode.Parse(response.Body)!.AsObject());
        }

        Require((await Ask(plain, "{}")).Status == 403 && (await Ask(plain, """{"region":"gaia","action":"players"}""")).Status == 403 && sent.Count == 0, "operator page needs the desktop's OK");
        var list = (await Ask(val, "{}")).Json["regions"]!.AsArray();
        Require(list.Count == 2 && list[0]!["id"]!.GetValue<string>() == "gaia" && list[0]!["port"] == null, "regions listed without ports");
        Require((await Ask(val, """{"region":"gaia","action":"players"}""")).Status == 409 && sent.Count == 0, "no key file: nothing is sent");
        File.WriteAllText(Path.Combine(groupRoot, PanelOperator.TokenFile), new string('a', 48) + "\n");

        var players = await Ask(val, """{"region":"gaia","action":"players"}""");
        Require(players.Status == 200 && players.Json["result"]!["players"]!.GetValue<int>() == 1, "players read");
        var (port, query) = sent.Single();
        Require(port == 5001 && query["agent"] == "panel" && query["token"] == new string('a', 48) && query["action"] == "players" && query["args"] == "{}"
            && query["actor"] == "Val's phone" && query["request_id"].Length == 32, "loopback request as the panel agent, naming the phone");
        Require(!players.Json.ToJsonString().Contains(new string('a', 48)), "the key never reaches the phone");

        foreach (var refused in new[] {
                """{"region":"gaia","action":"set_var","args":{"target":"ckey:val","name":"x","value":1}}""",
                """{"region":"gaia","action":"call_proc"}""", """{"region":"gaia","action":"get_vars","args":{"target":"global"}}""",
                """{"region":"gaia","action":"get_vars","args":{"target":"global:config"}}""", """{"region":"gaia","action":"get_vars","args":{"target":"client:val"}}""",
                """{"region":"gaia","action":"get_vars","args":{"target":"ckey:val","names":["a b"]}}""", """{"region":"gaia","action":"get_vars","args":{"target":"ckey:val","extra":1}}""",
                """{"region":"gaia","action":"players","args":{"x":1}}""", """{"region":"gaia","action":"find","args":{"type":"/client"}}""",
                """{"region":"gaia","action":"find","args":{"type":"/obj","proc":"x"}}""", """{"region":"nowhere","action":"players"}""" })
            Require((await Ask(val, refused)).Status is 400 or 404, "refused: " + refused);
        Require(sent.Count == 1, "refused reads send nothing");
        Require(PanelOperator.Arguments("find", JsonNode.Parse("""{"type":"/obj/item","name":"engine","z":2,"limit":500}""")!.AsObject())!.ToJsonString()
            == """{"type":"/obj/item","limit":50,"name":"engine","z":2}""", "find arguments rebuilt with a fixed limit");
        Require(PanelOperator.Arguments("get_vars", JsonNode.Parse("""{"target":"[0x2000017]","names":["fuel","reagents"]}""")!.AsObject()) != null
            && PanelOperator.Arguments("inspect", JsonNode.Parse("""{"target":"turf:10,20,2"}""")!.AsObject()) != null, "ref and turf targets accepted");

        answer = query => "{\"ok\":true,\"request_id\":\"" + query["request_id"] + "\",\"result\":{\"target\":{\"ref\":\"[0x1]\",\"type\":\"/client\"},\"vars\":{\"address\":\"x\"}}}";
        var client = await Ask(val, """{"region":"gaia","action":"get_vars","args":{"target":"[0x1]"}}""");
        Require(client.Status == 403 && !client.Json.ToJsonString().Contains("address"), "client values stay on the PC");
        answer = query => """{"ok":true,"request_id":"0000","result":{}}""";
        Require((await Ask(val, """{"region":"gaia","action":"status"}""")).Status == 502, "an answer for another request is refused");

        // The first refused key stops lookups to that region, so the world never locks loopback out.
        answer = query => $$$"""{"ok":false,"error":"unauthorized","request_id":"{{{query["request_id"]}}}"}""";
        var count = sent.Count;
        Require((await Ask(val, """{"region":"asia","action":"status"}""")).Status == 409 && sent.Count == count + 1, "unauthorized reported");
        Require((await Ask(val, """{"region":"asia","action":"status"}""")).Status == 409 && sent.Count == count + 1, "no second try after unauthorized");
        Require((await Ask(val, "{}")).Json["regions"]![1]!["stopped"] is JsonValue, "the region list says lookups are off there");
        Require((await Ask(val, """{"region":"gaia","action":"status"}""")).Status == 409 && sent.Count == count + 2, "other regions still asked");
        answer = query => $$$"""{"ok":true,"request_id":"{{{query["request_id"]}}}","result":{}}""";
        File.SetLastWriteTimeUtc(Path.Combine(groupRoot, PanelOperator.TokenFile), DateTime.UtcNow.AddMinutes(1));
        Require((await Ask(val, """{"region":"asia","action":"status"}""")).Status == 200, "a new key turns lookups back on");

        // Reads per phone per minute.
        var allowed = 0;
        for (var i = 0; i < PanelOperator.ReadsPerMinute + 5; i++) if ((await Ask(val, """{"region":"gaia","action":"status"}""")).Status == 200) allowed++;
        Require(allowed < PanelOperator.ReadsPerMinute, "reads limited per phone per minute");
        now += TimeSpan.FromMinutes(1);
        Require((await Ask(val, """{"region":"gaia","action":"status"}""")).Status == 200, "the limit resets after a minute");

        // Changing one value: plain values only, confirm, refused if it moved since the phone looked, one set_var, read back.
        JsonNode? fuel = JsonValue.Create(5);
        var sets = new List<Dictionary<string, string>>();
        answer = query => {
            var args = JsonNode.Parse(query["args"])!.AsObject();
            if (query["action"] == "set_var") {
                lock (sets) sets.Add(query);
                var old = fuel?.DeepClone();
                fuel = args["value"]?.DeepClone();
                return new JsonObject { ["ok"] = true, ["request_id"] = query["request_id"], ["result"] = new JsonObject { ["name"] = "fuel", ["old"] = old, ["new"] = fuel?.DeepClone() } }.ToJsonString();
            }
            var name = args["names"]![0]!.GetValue<string>();
            var vars = new JsonObject();
            if (name == "fuel") vars["fuel"] = fuel?.DeepClone();
            if (name == "reagents") vars["reagents"] = new JsonObject { ["list_len"] = 2 };
            return new JsonObject { ["ok"] = true, ["request_id"] = query["request_id"],
                ["result"] = new JsonObject { ["target"] = new JsonObject { ["ref"] = "[0x2000017]", ["type"] = "/obj/item/engine", ["name"] = "small engine" }, ["vars"] = vars } }.ToJsonString();
        };
        now += TimeSpan.FromMinutes(1);
        async Task<(int Status, JsonObject Json)> Change(PanelDevice device, string name, JsonNode? value) =>
            await Ask(device, new JsonObject { ["region"] = "gaia", ["action"] = "change", ["target"] = "[0x2000017]", ["name"] = name, ["value"] = value?.DeepClone() }.ToJsonString());
        async Task<(int Status, JsonObject Json)> Confirm(PanelDevice device, string token) =>
            await Ask(device, new JsonObject { ["action"] = "confirm-change", ["confirmation"] = token }.ToJsonString());

        Require((await Change(plain, "fuel", 7)).Status == 403, "changes need the operator page");
        foreach (var bad in new JsonNode?[] { new JsonObject { ["ref"] = "[0x1]" }, new JsonArray(1), JsonValue.Create(true), JsonValue.Create(new string('x', PanelOperator.MaxText + 1)), JsonValue.Create("a\nb"), JsonValue.Create(1e16) })
            Require((await Change(val, "fuel", bad)).Status == 400, "only plain values: " + bad?.ToJsonString());
        foreach (var locked in new[] { "ckey", "key", "loc", "x", "contents", "type", "vars", "holder", "computer_id", "a b" })
            Require((await Change(val, locked, 1)).Status == 400, "never set from the phone: " + locked);
        Require((await Ask(val, """{"region":"gaia","action":"change","target":"global","name":"fuel","value":1}""")).Status == 400, "globals are not targets");
        Require((await Ask(val, """{"region":"gaia","action":"change","target":"[0x2000017]","name":"fuel"}""")).Status == 400, "the new value must be sent");
        Require((await Change(val, "reagents", 1)).Status == 409, "a list value is not changed from the phone");
        Require(sets.Count == 0, "refused changes send no set_var");

        var asked = await Change(val, "fuel", 7);
        Require(asked.Status == 200 && asked.Json["before"]!.GetValue<string>() == "5" && asked.Json["after"]!.GetValue<string>() == "7"
            && asked.Json["question"]!.GetValue<string>().Contains("small engine") && asked.Json["expiresIn"]!.GetValue<int>() == 60 && sets.Count == 0, "the change is asked first, with the value now");
        var token = asked.Json["confirmation"]!.GetValue<string>();
        Require((await Confirm(plain, token)).Status == 403, "another phone without the page cannot confirm");
        var other = new PanelDevice("bbbb0003", "Other", now, true);
        Require((await Confirm(other, token)).Status == 410 && sets.Count == 0, "another phone cannot confirm this one's change");
        var done = await Confirm(val, token);
        Require(done.Status == 200 && done.Json["result"]!.GetValue<string>() == "done" && done.Json["message"]!.GetValue<string>().Contains("is 7 now (was 5)"), "changed and read back");
        Require(sets.Count == 1 && sets[0]["agent"] == "panel" && sets[0]["actor"] == "Val's phone"
            && JsonNode.Parse(sets[0]["args"])!.ToJsonString() == """{"target":"[0x2000017]","name":"fuel","value":7}""", "one set_var as the panel agent, naming the phone");
        var again = await Confirm(val, token);
        Require(again.Status == 200 && again.Json["id"]!.GetValue<string>() == done.Json["id"]!.GetValue<string>() && sets.Count == 1, "a repeated tap returns the receipt and sends nothing");
        Require((await Confirm(other, token)).Status == 403, "a receipt is only shown to its phone");

        // Moved since the phone looked.
        var stale = (await Change(val, "fuel", 9)).Json["confirmation"]!.GetValue<string>();
        fuel = JsonValue.Create(3);
        var moved = await Confirm(val, stale);
        Require(moved.Json["result"]!.GetValue<string>() == "refused" && moved.Json["message"]!.GetValue<string>().Contains("it is 3 now") && sets.Count == 1, "no change over a value the phone has not seen");

        // Text and nothing; a world that keeps its own value reads back as unknown.
        var text = (await Change(val, "fuel", "diesel")).Json;
        Require(text["after"]!.GetValue<string>() == "\"diesel\"" && (await Confirm(val, text["confirmation"]!.GetValue<string>())).Json["result"]!.GetValue<string>() == "done", "text set");
        var cleared = (await Change(val, "fuel", null)).Json;
        Require(cleared["after"]!.GetValue<string>() == "nothing" && (await Confirm(val, cleared["confirmation"]!.GetValue<string>())).Json["result"]!.GetValue<string>() == "done" && fuel is null, "set to nothing");
        var keep = answer;
        answer = query => query["action"] == "set_var"
            ? new JsonObject { ["ok"] = true, ["request_id"] = query["request_id"], ["result"] = new JsonObject() }.ToJsonString()
            : keep(query);
        var ignored = await Confirm(val, (await Change(val, "fuel", 4)).Json["confirmation"]!.GetValue<string>());
        Require(ignored.Json["result"]!.GetValue<string>() == "unknown" && ignored.Json["message"]!.GetValue<string>().Contains("reads nothing now"), "read-back mismatch is unknown");
        answer = query => query["action"] == "set_var"
            ? new JsonObject { ["ok"] = false, ["request_id"] = query["request_id"], ["error"] = "locked_var" }.ToJsonString()
            : keep(query);
        Require((await Confirm(val, (await Change(val, "fuel", 4)).Json["confirmation"]!.GetValue<string>())).Json["result"]!.GetValue<string>() == "refused", "the world's refusal is a refused receipt");
        answer = keep;

        // Expiry, one pending change per phone, and the write limit.
        var first = (await Change(val, "fuel", 1)).Json["confirmation"]!.GetValue<string>();
        var second = (await Change(val, "fuel", 2)).Json["confirmation"]!.GetValue<string>();
        Require((await Confirm(val, first)).Status == 410, "a newer question replaces the older one");
        now += PanelOperator.ConfirmFor;
        Require((await Confirm(val, second)).Status == 410, "confirmations expire");
        now += TimeSpan.FromMinutes(1);
        var changed = 0;
        for (var i = 0; i < PanelOperator.WritesPerMinute + 3; i++) {
            var step = await Change(val, "fuel", i);
            if (step.Status == 200 && (await Confirm(val, step.Json["confirmation"]!.GetValue<string>())).Status == 200) changed++;
        }
        Require(changed == PanelOperator.WritesPerMinute, "changes limited per phone per minute");
        Require(!File.ReadAllText(Path.Combine(groupRoot, PanelOperator.TokenFile)).Contains("bbbb") && !string.Join("", Directory.GetFiles(Path.Combine(dir, "state", "receipts")).Select(File.ReadAllText)).Contains(new string('a', 48)),
            "receipts never hold the key");

        // Admin verbs from the PC's list.
        var stateDir = Path.Combine(dir, "state");
        Require(PanelVerbs.Refused("cmd_admin_delete") != null && PanelVerbs.Refused("kick_player") != null && PanelVerbs.Refused("cmd_admin_world_narrate") != null
            && PanelVerbs.Refused("restart_world") != null && PanelVerbs.Refused("spawn_ai_character") != null && PanelVerbs.Refused("quickBan_person") != null
            && PanelVerbs.Refused("callproc") != null && PanelVerbs.Refused("dsay") != null && PanelVerbs.Refused("Bad Name") != null
            && PanelVerbs.Refused("Getmob") == null && PanelVerbs.Refused("PlayerNotes") == null && PanelVerbs.Refused("cmd_admin_clean_player") == null && PanelVerbs.Refused("see_processes") == null, "deleting, spawning, kicking, restarting, messages and procs never run from a phone");
        Require(PanelVerbs.Add(stateDir, "cmd_admin_delete", []) != null && PanelVerbs.Add(stateDir, "cmd_admin_clean_player", ["target", "colour"]) != null
            && PanelVerbs.List(stateDir).Count == 0, "refused verbs and unknown argument kinds are not saved");
        Require(PanelVerbs.Add(stateDir, "cmd_admin_clean_player", ["target"]) == null && PanelVerbs.Add(stateDir, "toggleooc", []) == null
            && PanelVerbs.Add(stateDir, "set_radiation", ["number", "text"]) == null && PanelVerbs.Add(stateDir, "end_all_grace_periods", []) == null
            && PanelVerbs.List(stateDir).Count == 4 && PanelVerbs.List(stateDir)[0].Label == "Clean player", "verbs added on the PC");
        Require(PanelVerbs.Remove(stateDir, "end_all_grace_periods") && !PanelVerbs.Remove(stateDir, "end_all_grace_periods") && PanelVerbs.List(stateDir).Count == 3, "verb removed");
        // A hand-edited file cannot sneak a refused verb in.
        File.WriteAllText(Path.Combine(stateDir, PanelVerbs.FileName), File.ReadAllText(Path.Combine(stateDir, PanelVerbs.FileName)).Replace("\"toggleooc\"", "\"cmd_admin_delete\""));
        Require(!PanelVerbs.List(stateDir).Any(verb => verb.Verb == "cmd_admin_delete"), "refused verbs in the file are ignored");
        PanelVerbs.Add(stateDir, "toggleooc", []);
        Require(PanelCommand.Parse(["--web-panel", "--verb", "add", "set_radiation", "number", "text"], out _, out var kinds) == ("verb-add", "set_radiation", null)
            && kinds.SequenceEqual(["number", "text"]) && PanelCommand.Parse(["--web-panel", "--verb", "remove", "x"]) == ("verb-remove", "x", null)
            && PanelCommand.Parse(["--web-panel", "--verbs"]).Action == "verbs", "--verb parsed");

        var calls = new List<JsonObject>();
        var polls = 0;
        var jobDone = true;
        answer = query => {
            var args = JsonNode.Parse(query["args"])!.AsObject();
            JsonNode result = query["action"] switch {
                "list_verbs" => new JsonObject { ["verbs"] = new JsonArray("/client/proc/cmd_admin_clean_player", "/datum/admins/proc/toggleooc", "/client/proc/cmd_admin_delete") },
                "call_verb" => Record(args),
                "job" => Poll(),
                _ => new JsonObject(),
            };
            return new JsonObject { ["ok"] = true, ["request_id"] = query["request_id"], ["result"] = result }.ToJsonString();
        };
        JsonNode Record(JsonObject args) {
            lock (calls) calls.Add(args);
            return jobDone ? new JsonObject { ["job"] = "7", ["done"] = true, ["result"] = null, ["output"] = new JsonArray("<span class='notice'>Cleaned <b>Bob</b> &amp; his kit.</span>") }
                : new JsonObject { ["job"] = "7", ["done"] = false };
        }
        JsonNode Poll() => ++polls < 3 ? new JsonObject { ["job"] = "7", ["done"] = false } : new JsonObject { ["job"] = "7", ["done"] = true, ["output"] = new JsonArray("Grace ended.") };
        now += TimeSpan.FromMinutes(1);

        Require((await Ask(plain, """{"region":"gaia","action":"verbs"}""")).Status == 403, "verbs need the operator page");
        var offered = (await Ask(val, """{"region":"gaia","action":"verbs"}""")).Json["verbs"]!.AsArray();
        Require(offered.Count == 2 && offered[0]!["verb"]!.GetValue<string>() == "cmd_admin_clean_player" && offered[0]!["args"]![0]!.GetValue<string>() == "target"
            && offered[0]!["label"]!.GetValue<string>() == "Clean player", "only listed verbs the world offers are shown");
        foreach (var refused in new[] {
                """{"region":"gaia","action":"run-verb","verb":"cmd_admin_delete","args":[]}""", """{"region":"gaia","action":"run-verb","verb":"set_radiation","args":[1,"x"]}""" })
            Require((await Ask(val, refused)).Status == 403, "not on the list or not offered: " + refused);
        foreach (var bad in new[] {
                """{"region":"gaia","action":"run-verb","verb":"cmd_admin_clean_player","args":[]}""", """{"region":"gaia","action":"run-verb","verb":"cmd_admin_clean_player","args":["global"]}""",
                """{"region":"gaia","action":"run-verb","verb":"cmd_admin_clean_player","args":[{"ref":"[0x1]"}]}""", """{"region":"gaia","action":"run-verb","verb":"toggleooc","args":[1]}""" })
            Require((await Ask(val, bad)).Status == 400, "bad verb arguments: " + bad);
        Require(calls.Count == 0, "nothing run before a confirm");

        var verbAsk = await Ask(val, """{"region":"gaia","action":"run-verb","verb":"cmd_admin_clean_player","args":["ckey:bob"]}""");
        Require(verbAsk.Status == 200 && verbAsk.Json["question"]!.GetValue<string>().Contains("Clean player") && verbAsk.Json["question"]!.GetValue<string>().Contains("ckey:bob"), "a verb is asked first");
        var verbToken = verbAsk.Json["confirmation"]!.GetValue<string>();
        Require((await Confirm(val, verbToken)).Status == 410 && calls.Count == 0, "a verb confirmation is not a change confirmation");
        var ran = await Ask(val, new JsonObject { ["action"] = "confirm-verb", ["confirmation"] = verbToken }.ToJsonString());
        Require(ran.Status == 200 && ran.Json["result"]!.GetValue<string>() == "done" && ran.Json["message"]!.GetValue<string>() == "Cleaned Bob & his kit.", "verb run, output in the receipt");
        Require(calls.Count == 1 && calls[0].ToJsonString() == """{"verb":"cmd_admin_clean_player","arguments":[{"ckey":"bob"}]}""" && sent.Last().Query["actor"] == "Val's phone", "one call_verb naming the phone");
        Require((await Ask(val, new JsonObject { ["action"] = "confirm-verb", ["confirmation"] = verbToken }.ToJsonString())).Json["id"]!.GetValue<string>() == ran.Json["id"]!.GetValue<string>()
            && calls.Count == 1, "a repeated tap returns the receipt");

        jobDone = false;
        var slow = await Ask(val, new JsonObject { ["action"] = "confirm-verb", ["confirmation"] = (await Ask(val, """{"region":"gaia","action":"run-verb","verb":"toggleooc","args":[]}""")).Json["confirmation"]!.GetValue<string>() }.ToJsonString());
        Require(slow.Json["result"]!.GetValue<string>() == "done" && slow.Json["message"]!.GetValue<string>() == "Grace ended." && polls == 3, "a job that takes a moment is followed to its end");
        polls = -100;
        var stuck = await Ask(val, new JsonObject { ["action"] = "confirm-verb", ["confirmation"] = (await Ask(val, """{"region":"gaia","action":"run-verb","verb":"toggleooc","args":[]}""")).Json["confirmation"]!.GetValue<string>() }.ToJsonString());
        Require(stuck.Json["result"]!.GetValue<string>() == "unknown" && stuck.Json["message"]!.GetValue<string>().Contains("Still running"), "a job still running after the wait is unknown");

        // Taken off the PC's list between the question and the confirm.
        var late = (await Ask(val, """{"region":"gaia","action":"run-verb","verb":"toggleooc","args":[]}""")).Json["confirmation"]!.GetValue<string>();
        PanelVerbs.Remove(stateDir, "toggleooc");
        var callsBefore = calls.Count;
        Require((await Ask(val, new JsonObject { ["action"] = "confirm-verb", ["confirmation"] = late }.ToJsonString())).Status == 403 && calls.Count == callsBefore, "a verb taken off the list does not run");

        // Topic framing against a local listener that answers like a world.
        var listener = new System.Net.Sockets.TcpListener(IPAddress.Loopback, 0);
        listener.Start();
        var listenPort = ((IPEndPoint)listener.LocalEndpoint).Port;
        var serve = Task.Run(async () => {
            using var peer = await listener.AcceptTcpClientAsync();
            var stream = peer.GetStream();
            var head = new byte[4];
            await stream.ReadExactlyAsync(head);
            var body = new byte[(head[2] << 8) | head[3]];
            await stream.ReadExactlyAsync(body);
            var text = Encoding.UTF8.GetString(body, 5, body.Length - 6);
            var reply = Encoding.UTF8.GetBytes("{\"echo\":\"" + text.Length + "\"}\0");
            var packet = new byte[5 + reply.Length];
            packet[1] = 0x83; packet[2] = (byte)((reply.Length + 1) >> 8); packet[3] = (byte)(reply.Length + 1); packet[4] = 0x06;
            reply.CopyTo(packet, 5);
            await stream.WriteAsync(packet);
            return text;
        });
        var echoed = await PanelOperator.Topic(listenPort, "?agent_control=1", CancellationToken.None);
        Require(await serve == "?agent_control=1" && echoed == "{\"echo\":\"16\"}", "Topic framing");
        listener.Stop();
    }

    private static async Task OperatorView(string root) {
        var dir = Path.Combine(root, "panel-operator-view");
        var groupRoot = Path.Combine(dir, "regions");
        Directory.CreateDirectory(groupRoot);
        var config = Path.Combine(dir, "earth.json");
        File.WriteAllText(config, JsonSerializer.Serialize(new { root = groupRoot, regions = new object[] { new { id = "gaia", name = "Gaia", port = 5001 } } }));
        var control = new HostControl("/usr/bin/python3", Path.Combine(dir, "gaia_host.py"), Path.Combine(dir, "gaia.json"),
            new HostGroup(config, Path.Combine(dir, "shard_group.py"), Path.Combine(dir, "deploy.bat"), Path.Combine(dir, "restart-host.bat")));
        var host = new HostProfile(dir, "civ13.dmb", 1714, null, null, control);
        var now = DateTimeOffset.Parse("2026-12-21T16:00:00Z");
        File.WriteAllText(Path.Combine(groupRoot, PanelOperator.TokenFile), new string('b', 48));
        // A dump of 40 parts (the world cuts by characters; "é" checks the text is joined unchanged).
        const int partSize = 24000;
        var dump = "{\"region\":[1,1,15,15,1],\"name\":\"é\",\"pad\":\"" + new string('x', partSize * 40 - 60) + "\"}";
        var parts = (dump.Length + partSize - 1) / partSize;
        var sent = new List<Dictionary<string, string>>();
        var viewId = 7;
        string? failWith = null;
        Task<string> Transport(int port, string query, CancellationToken token) {
            var fields = query.TrimStart('?').Split('&').Select(part => part.Split('=', 2)).ToDictionary(pair => pair[0], pair => Uri.UnescapeDataString(pair[1]));
            lock (sent) sent.Add(fields);
            var id = fields["request_id"];
            if (failWith != null) return Task.FromResult($$"""{"ok":false,"request_id":"{{id}}","error":"{{failWith}}","detail":"no"}""");
            var args = JsonNode.Parse(fields["args"])!.AsObject();
            var part = args["part"]?.GetValue<int>() ?? 1;
            var result = new JsonObject { ["view"] = part == 1 ? viewId : args["view"]!.GetValue<int>(), ["part"] = part, ["parts"] = parts,
                ["chars"] = dump.Length, ["text"] = dump.Substring((part - 1) * partSize, Math.Min(partSize, dump.Length - (part - 1) * partSize)) };
            if (part == 1) result["name"] = "Ada";
            return Task.FromResult(new JsonObject { ["ok"] = true, ["request_id"] = id, ["result"] = result }.ToJsonString());
        }
        var drawn = new List<string>();
        var drawResult = new Civ13.Launcher.ViewRender.RenderResult(200, [0x89, 0x50, 0x4E, 0x47, 1, 2, 3], null);
        Task<Civ13.Launcher.ViewRender.RenderResult> Draw(byte[] bytes, CancellationToken cancel) {
            drawn.Add(Encoding.UTF8.GetString(bytes));
            return Task.FromResult(drawResult);
        }
        var rests = new List<TimeSpan>();
        var backend = new PanelBackend(host, Path.Combine(dir, "state"), new PanelRunners((_ => (0, "{}")), ((_, _) => 0), BotCommand.System, ((_, _, _, _, _) => "")),
            () => now, null, Transport, delay => { rests.Add(delay); return Task.CompletedTask; }, Draw);
        var page = (IPanelOperator)backend;
        var plain = new PanelDevice("cccc0001", "Plain", now);
        var val = new PanelDevice("cccc0002", "Val's", now, true);
        async Task<(int Status, JsonObject Json)> Ask(PanelDevice device, string body) {
            var response = await page.Operator(device, JsonNode.Parse(body)!.AsObject());
            return (response.Status, JsonNode.Parse(response.Body)!.AsObject());
        }
        // A picture is a job: "view" answers with its id at once, "view-result" with the picture once it is drawn.
        async Task<(int Status, JsonObject Json)> Picture(PanelDevice device, string body, IPanelOperator? on = null) {
            on ??= page;
            var started = await on.Operator(device, JsonNode.Parse(body)!.AsObject());
            var json = JsonNode.Parse(started.Body)!.AsObject();
            for (var tries = 0; started.Status == 200 && json["pending"] != null && tries < 500; tries++) {
                await Task.Delay(5);
                started = await on.Operator(device, new JsonObject { ["action"] = "view-result", ["job"] = json["job"]!.GetValue<string>() });
                json = JsonNode.Parse(started.Body)!.AsObject();
            }
            return (started.Status, json);
        }

        Require((await Picture(plain, """{"region":"gaia","action":"view","target":"ckey:ada"}""")).Status == 403 && sent.Count == 0, "pictures need the operator page");
        foreach (var refused in new[] {
                """{"region":"gaia","action":"view"}""", """{"region":"gaia","action":"view","target":"global"}""",
                """{"region":"gaia","action":"view","target":"client:ada"}""", """{"region":"gaia","action":"view","target":"ckey:ada","radius":8}""",
                """{"region":"gaia","action":"view","target":"ckey:ada","radius":0}""", """{"region":"gaia","action":"view","target":"ckey:ada","radius":"7"}""",
                """{"region":"gaia","action":"view","target":"ckey:ada","view":3}""" })
            Require((await Picture(val, refused)).Status == 400, "picture request refused: " + refused);
        Require((await Picture(val, """{"region":"mars","action":"view","target":"ckey:ada"}""")).Status == 404 && sent.Count == 0, "unknown region refused before sending");

        var picture = await Picture(val, """{"region":"gaia","action":"view","target":"turf:10,12,1","radius":3}""");
        Require(picture.Status == 200 && picture.Json["name"]!.GetValue<string>() == "Ada" && picture.Json["radius"]!.GetValue<int>() == 3
            && Convert.FromBase64String(picture.Json["png"]!.GetValue<string>()).SequenceEqual(drawResult.Png!), "picture drawn and sent as PNG");
        Require(drawn.Single() == dump, "parts joined in order, unchanged");
        Require(sent.Count == parts && sent.All(query => query["action"] == "panel_view" && query["agent"] == "panel" && query["actor"] == "Val's phone"), "every part asked as the panel agent naming the phone");
        var first = JsonNode.Parse(sent[0]["args"])!.AsObject();
        Require(first["target"]!.GetValue<string>() == "turf:10,12,1" && first["radius"]!.GetValue<int>() == 3 && first.Count == 2, "part 1 names the target and radius");
        Require(sent.Skip(1).Select((query, index) => JsonNode.Parse(query["args"])!.AsObject()).All(args => args.Count == 2 && args["view"]!.GetValue<int>() == 7)
            && JsonNode.Parse(sent[^1]["args"])!["part"]!.GetValue<int>() == parts, "later parts name only the view and part");
        Require(rests.Count == (parts - 1) / PanelOperator.ViewPartsPerSecond && rests.All(rest => rest == TimeSpan.FromSeconds(1)), "parts paced under the world's rate");
        Require(!picture.Json.ToJsonString().Contains(new string('b', 48)) && picture.Json["text"] == null, "no key and no dump to the phone");

        // A part from another view (replaced mid-read) is refused, not drawn.
        sent.Clear(); drawn.Clear();
        var swap = 0;
        Task<string> Swapping(int port, string query, CancellationToken token) {
            var text = Transport(port, query, token).Result;
            return Task.FromResult(++swap == 3 ? text.Replace("\"view\":7", "\"view\":8") : text);
        }
        var swapped = new PanelBackend(host, Path.Combine(dir, "state2"), new PanelRunners((_ => (0, "{}")), ((_, _) => 0), BotCommand.System, ((_, _, _, _, _) => "")),
            () => now, null, Swapping, _ => Task.CompletedTask, Draw);
        var gone = await Picture(val, """{"region":"gaia","action":"view","target":"ckey:ada"}""", swapped);
        Require(gone.Status == 502 && drawn.Count == 0 && sent.Count == 3, "a part from a replaced view stops the picture");

        drawResult = Civ13.Launcher.ViewRender.RenderResult.Fail(503, "Node.js 22 or newer is not installed on this PC (it draws the views).");
        var noNode = await Picture(val, """{"region":"gaia","action":"view","target":"ckey:ada"}""");
        Require(noNode.Status == 503 && noNode.Json["error"]!.GetValue<string>().Contains("Node.js 22"), "renderer problem explained");
        drawResult = Civ13.Launcher.ViewRender.RenderResult.Fail(500, "The renderer failed: C:\\Users\\someone\\AppData\\Local\\Civ13\\byond-devtools: boom");
        var hidden = await Picture(val, """{"region":"gaia","action":"view","target":"ckey:ada"}""");
        Require(hidden.Status == 503 && !hidden.Json["error"]!.GetValue<string>().Contains("Users") && hidden.Json["error"]!.GetValue<string>().Contains("log"), "renderer details stay on the PC");
        now += TimeSpan.FromMinutes(1);
        drawResult = new Civ13.Launcher.ViewRender.RenderResult(200, [0x89, 0x50, 0x4E, 0x47], null);

        // Jobs: an unknown or another phone's job is gone; a finished answer is handed over once.
        Require((await Ask(val, """{"action":"view-result","job":"00000000000000000000000000000000"}""")).Status == 410, "unknown job is gone");
        Require((await Ask(val, """{"action":"view-result"}""")).Status == 400 && (await Ask(val, """{"action":"view-result","job":"x","more":1}""")).Status == 400, "job id checked");
        var job = (await Ask(val, """{"region":"gaia","action":"view","target":"ckey:ada","radius":1}""")).Json["job"]!.GetValue<string>();
        await Task.Delay(50);
        Require((await Ask(plain, $$"""{"action":"view-result","job":"{{job}}"}""")).Status == 403, "a phone without the page gets no job");
        var other = new PanelDevice("cccc0003", "Other", now, true);
        Require((await Ask(other, $$"""{"action":"view-result","job":"{{job}}"}""")).Status == 410, "another phone's job is gone to it");
        Require((await Ask(val, $$"""{"action":"view-result","job":"{{job}}"}""")).Json["png"] != null, "the owner collects the picture");
        Require((await Ask(val, $$"""{"action":"view-result","job":"{{job}}"}""")).Status == 410, "a picture is handed over once");

        for (var made = 1; made < PanelOperator.ViewsPerMinute; made++)
            Require((await Picture(val, """{"region":"gaia","action":"view","target":"ckey:ada","radius":1}""")).Status == 200, "picture within the limit");
        var before = sent.Count;
        Require((await Picture(val, """{"region":"gaia","action":"view","target":"ckey:ada"}""")).Status == 429 && sent.Count == before, "picture limit per phone");
        now += TimeSpan.FromMinutes(1);

        failWith = "not_found";
        Require((await Picture(val, """{"region":"gaia","action":"view","target":"[0x2000017]"}""")).Status == 404, "missing target explained");
        failWith = "unauthorized";
        Require((await Picture(val, """{"region":"gaia","action":"view","target":"ckey:ada"}""")).Status == 409, "refused key stops the region");
        before = sent.Count;
        Require((await Picture(val, """{"region":"gaia","action":"view","target":"ckey:ada"}""")).Status == 409 && sent.Count == before, "nothing more is sent after unauthorized");

        var none = new PanelBackend(host, Path.Combine(dir, "state3"), new PanelRunners((_ => (0, "{}")), ((_, _) => 0), BotCommand.System, ((_, _, _, _, _) => "")), () => now, null, Transport);
        Require((await Picture(val, """{"region":"gaia","action":"view","target":"ckey:ada"}""", none)).Status == 503, "no renderer: refused");
    }

    private static async Task Actions(string root) {
        var dir = Path.Combine(root, "panel-actions");
        Directory.CreateDirectory(dir);
        var botRoot = Path.Combine(dir, "bot");
        var control = new HostControl("/usr/bin/python3", Path.Combine(dir, "gaia_host.py"), Path.Combine(dir, "gaia.json"),
            new HostGroup(Path.Combine(dir, "missing-group.json"), Path.Combine(dir, "shard_group.py"), Path.Combine(dir, "deploy.bat"), Path.Combine(dir, "restart-host.bat")));
        var host = new HostProfile(dir, "civ13.dmb", 1714, new HostBot("/usr/bin/php", botRoot, Path.Combine(dir, "bot.json"), 8010), null, control);
        // 06:00 UTC is 1 AM in New York: outside the Gateway's maintenance hour.
        var now = DateTimeOffset.Parse("2026-12-06T06:00:00Z");
        var steps = new List<string>();
        var botRunning = true;
        var deployExit = 0;
        var manager = new List<string>();
        var status = """{"ok":true,"regions":{"gaia":{"state":"awake","world":{"clients":3}},"gateway":{"state":"awake","kind":"GATEWAY"},"deep":{"state":"stopped"},"asia":{"state":"asleep"}}}""";
        (int, string) Captured(ProcessStartInfo step) {
            var line = string.Join(' ', step.ArgumentList);
            lock (steps) steps.Add(line);
            if (line.Contains("control.php status")) return (0, $$"""{"ok":true,"running":{{(botRunning ? "true" : "false")}}}""");
            if (line.Contains("control.php stop")) { botRunning = false; return (0, "{\"ok\":true}"); }
            if (line.EndsWith("translator-status")) return (0, """{"ok":true,"configured":true,"running":false}""");
            if (line.EndsWith(" status")) return (0, status);
            if (line.EndsWith("check-update")) return (0, "{\"ok\":true,\"regions\":{}}");
            var action = step.ArgumentList[5];
            if (step.ArgumentList.Count < 8) return (0, action == "maintenance" ? "{\"ok\":true,\"accepted\":true,\"action\":\"maintenance\"}"
                : "{\"ok\":true,\"accepted\":{\"gaia\":{\"action\":\"" + action + "\"}}}");
            return (0, "{\"ok\":true,\"accepted\":{\"" + step.ArgumentList[7] + "\":{\"action\":\"" + action + "\"}}}");
        }
        int Streamed(ProcessStartInfo step, Action<string> line) {
            lock (steps) steps.Add(string.Join(' ', step.ArgumentList));
            line("Saving gaia...");
            return deployExit;
        }
        var runners = new PanelRunners(Captured, Streamed, new BotCommand.Hooks(Captured, _ => Task.CompletedTask),
            (stateDir, cmd, region, finding, since) => { lock (manager) manager.Add($"{cmd} {region} {finding} {since:O}"); return "sent"; });
        var phone = new PanelDevice("aaaa0001", "Phone", now);
        var other = new PanelDevice("aaaa0002", "Tablet", now);
        var backend = new PanelBackend(host, dir, runners, () => now);

        var board = await backend.Status();
        JsonObject Region(JsonObject json, string id) => json["regions"]!.AsArray().OfType<JsonObject>().Single(region => region["id"]!.GetValue<string>() == id);
        string[] Ids(JsonObject region) => [.. region["actions"]!.AsArray().Select(action => action!["id"]!.GetValue<string>())];
        Require(Ids(Region(board, "gaia")).SequenceEqual(new[] { "deploy", "restart", "stop", "freeze" }), "running region actions");
        Require(Ids(Region(board, "deep")).SequenceEqual(new[] { "start", "update" }) && Ids(Region(board, "asia")).SequenceEqual(new[] { "thaw", "update", "stop" }), "stopped and asleep region actions");
        Require(Ids(Region(board, "gateway")).Length == 0, "Gateway cannot be taken down outside the maintenance hour");
        var quiet = new RegionCard("gateway", "Gateway", false, RegionRun.Stopped, "Stopped", null, RegionBuild.Current, "", null, "", null);
        Require(PanelCatalog.ForRegion(quiet, true, now).Select(action => action.Id).SequenceEqual(new[] { "start" }), "a stopped Gateway can always be started");
        var maintenance = DateTimeOffset.Parse("2026-12-06T08:30:00Z"); // 3:30 AM in New York
        Require(PanelCatalog.MaintenanceHour(maintenance) && !PanelCatalog.MaintenanceHour(now), "maintenance hour in New York time");
        Require(PanelCatalog.ForRegion(quiet with { Run = RegionRun.Running }, true, maintenance).Any(action => action.Id == "restart"), "Gateway restart offered in the maintenance hour");
        var extras = board["extras"]!.AsArray().OfType<JsonObject>().ToList();
        string[] ExtraIds(JsonObject extra) => [.. extra["actions"]!.AsArray().Select(action => action!["id"]!.GetValue<string>())];
        Require(extras.Select(extra => extra["id"]!.GetValue<string>()).SequenceEqual(new[] { "all", "group", "bot", "translator" })
            && ExtraIds(extras[2]).SequenceEqual(new[] { "bot-restart", "bot-stop" })
            && extras[3]["actions"]![0]!["id"]!.GetValue<string>() == "translator-start", "services and their actions");
        // Without the group's maintenance status (or a manager), only the plain every-region actions are offered.
        Require(ExtraIds(extras[0]).SequenceEqual(new[] { "start", "stage", "update-offline" }) && ExtraIds(extras[1]).SequenceEqual(new[] { "restart-host" }),
            "every-region row without maintenance status");
        Require(extras[0]["actions"]![0]!["label"]!.GetValue<string>() == "Start stopped regions", "every-region labels");

        async Task<JsonObject> Prepare(PanelDevice device, string action, string target, string? arg = null, int expect = 200) {
            var answer = await backend.Prepare(device, new JsonObject { ["action"] = action, ["target"] = target, ["arg"] = arg });
            Require(answer.Status == expect, $"prepare {action} {target}: {answer.Status}");
            return JsonNode.Parse(answer.Body)!.AsObject();
        }
        JsonObject Act(PanelDevice device, string token, int expect = 200) {
            var answer = backend.Act(device, new JsonObject { ["confirmation"] = token });
            Require(answer.Status == expect, $"act: {answer.Status} {Encoding.UTF8.GetString(answer.Body)}");
            return JsonNode.Parse(answer.Body)!.AsObject();
        }
        foreach (var desktop in new[] { "kill", "force-restart", "update-unsaved", "fresh-world", "group-fresh-world", "epoch", "config-apply", "force-unlock", "unlock", "setup" })
            await Prepare(phone, desktop, "gaia", expect: 409);
        // Taking every region down at once (the Gateway with them) stays on the desktop.
        foreach (var desktop in new[] { "stop", "restart", "deploy", "update-unsaved", "epoch", "group-fresh-world", "maintenance" })
            await Prepare(phone, desktop, "all", expect: 409);
        await Prepare(phone, "restart", "gateway", expect: 409);
        await Prepare(phone, "start", "gaia", expect: 409); // already running: not offered

        var question = await Prepare(phone, "stop", "gaia");
        Require(question["question"]!.GetValue<string>().Contains("gaia") && question["caution"]!.GetValue<bool>(), "question names the region");
        var token = question["confirmation"]!.GetValue<string>();
        Act(other, token, 410);
        var receipt = Act(phone, token);
        Require(receipt["result"]!.GetValue<string>() == "running", "receipt reserved before the action");
        await backend.Idle();
        var again = Act(phone, token);
        Require(again["result"]!.GetValue<string>() == "done" && again["id"]!.GetValue<string>() == receipt["id"]!.GetValue<string>(), "a repeated tap returns the same receipt");
        lock (steps) Require(steps.Count(step => step.Contains("stop --region gaia")) == 1, "the action was sent once");
        Act(other, token, 403);

        var expiring = (await Prepare(phone, "freeze", "gaia"))["confirmation"]!.GetValue<string>();
        now += PanelBackend.ConfirmFor;
        Act(phone, expiring, 410);
        now -= PanelBackend.ConfirmFor;
        var first = (await Prepare(phone, "freeze", "gaia"))["confirmation"]!.GetValue<string>();
        var second = (await Prepare(phone, "restart", "gaia"))["confirmation"]!.GetValue<string>();
        Act(phone, first, 410); // a newer question replaced it

        // An update that cannot save is cancelled and the region started again; nothing is force-stopped.
        deployExit = LocalHosting.DeployUnsaved;
        var deploy = (await Prepare(phone, "deploy", "gaia"))["confirmation"]!.GetValue<string>();
        Act(phone, deploy);
        var busy = (await Prepare(other, "stop", "gaia"))["confirmation"]!.GetValue<string>();
        await backend.Idle();
        var deployed = backend.Receipts()["receipts"]!.AsArray().OfType<JsonObject>().Single(item => item["label"]!.GetValue<string>() == "Save, update and restart");
        Require(deployed["result"]!.GetValue<string>() == "refused" && deployed["message"]!.GetValue<string>().Contains("nothing was force-stopped"), "unsaved update refused");
        lock (steps) Require(steps.Any(step => step.Contains("deploy.bat gaia")) && steps.Any(step => step.Contains("start --region gaia")) && !steps.Any(step => step.Contains(" kill")), "unsaved update starts the region again, never kills");
        Act(other, busy);
        await backend.Idle();

        var bot = (await Prepare(phone, "bot-stop", "bot"))["confirmation"]!.GetValue<string>();
        Act(phone, bot);
        await backend.Idle();
        Require(!botRunning && backend.Receipts()["receipts"]!.AsArray().OfType<JsonObject>().Single(item => item["label"]!.GetValue<string>() == "Stop bot")["result"]!.GetValue<string>() == "done", "bot stopped through its control script");

        // Every region at once: one group request, no region named.
        var started = await Prepare(phone, "start", "all");
        Require(started["question"]!.GetValue<string>().Contains("every stopped region"), "every-region question");
        Act(phone, started["confirmation"]!.GetValue<string>());
        await backend.Idle();
        lock (steps) Require(steps.Any(step => step.EndsWith("--config " + control.Group!.Config + " start")), "start sent for the whole group");

        // Daily maintenance: offered once the group's status says it saves and no run is under way.
        status = """{"ok":true,"regions":{"gaia":{"state":"awake","world":{"clients":3}},"gateway":{"state":"awake","kind":"GATEWAY"}},"maintenance":{"persistent":true,"enabled":true,"next":"2026-12-07 03:00","running":false}}""";
        backend.Board.Invalidate();
        var daily = (await backend.Status())["extras"]!.AsArray().OfType<JsonObject>().First();
        Require(ExtraIds(daily).SequenceEqual(new[] { "maintenance", "start", "stage", "update-offline", "match-mainland" })
            && daily["text"]!.GetValue<string>().Contains("Daily maintenance next at 2026-12-07 03:00"), "maintenance offered and its next run shown");
        var run = await Prepare(phone, "maintenance", "all");
        Require(run["caution"]!.GetValue<bool>() && run["question"]!.GetValue<string>().Contains("countdown"), "maintenance question");
        Act(phone, run["confirmation"]!.GetValue<string>());
        await backend.Idle();
        var ran = backend.Receipts()["receipts"]!.AsArray().OfType<JsonObject>().First(item => item["label"]!.GetValue<string>() == "Run daily maintenance now");
        Require(ran["result"]!.GetValue<string>() == "done" && ran["message"]!.GetValue<string>().StartsWith("Daily maintenance started"), "maintenance accepted");
        lock (steps) Require(steps.Count(step => step.EndsWith(" maintenance")) == 1, "maintenance sent once");
        status = status.Replace("\"running\":false", "\"running\":true");
        backend.Board.Invalidate();
        Require(!ExtraIds((await backend.Status())["extras"]!.AsArray().OfType<JsonObject>().First()).Contains("maintenance"), "no second run while one is under way");
        await Prepare(phone, "maintenance", "all", expect: 409);
        status = status.Replace("\"persistent\":true", "\"persistent\":false").Replace("\"running\":true", "\"running\":false");
        backend.Board.Invalidate();
        Require(!ExtraIds((await backend.Status())["extras"]!.AsArray().OfType<JsonObject>().First()).Contains("maintenance"), "no daily maintenance for a group that does not save");

        var escalation = DateTimeOffset.Parse("2026-12-06T05:00:00Z");
        var alerted = new RegionCard("deep", "Deep", false, RegionRun.Stopped, "Stopped", null, RegionBuild.Current, "", null, "", null) {
            Problems = [new RegionProblem("manager:T9", "The manager needs you.", "Look.", [new RegionFix("Acknowledge", ManagerAdvice.AckPrefix + "T9@" + escalation.ToString("O"))])],
        };
        var ack = PanelCatalog.ForRegion(alerted, false, now).Single(action => action.Id == "ack");
        Require(ack.Arg == "T9@" + escalation.ToString("O"), "manager acknowledgement offered");
        Require(PanelCatalog.ForRegion(alerted with { Problems = [new RegionProblem("x", "Hold", "Clear it", [new RegionFix("Clear hold", "clear-travel-hold")])] }, false, now)
            .First().Id == "clear-travel-hold", "a problem's own phone fix is offered first");

        // A panel that stopped mid-action leaves "running"; the next one marks it unknown.
        new PanelReceipts(dir).Save(new PanelReceipt("0123456789abcdef0123456789abcdef", "Phone", "Save and stop", "gaia", "running", "Sent.", now, null));
        var restarted = new PanelBackend(host, dir, runners, () => now);
        Require(restarted.Receipts()["receipts"]!.AsArray().Any(item => item!["id"]!.GetValue<string>() == "0123456789abcdef0123456789abcdef" && item["result"]!.GetValue<string>() == "unknown"), "interrupted action marked unknown");

        // Two phones sharing the same display name are isolated by Device.Id.
        var phoneTwin = new PanelDevice("aaaa0099", "Phone", now);
        var twinPrep = await Prepare(phone, "freeze", "gaia");
        var twinTok = twinPrep["confirmation"]!.GetValue<string>();
        Act(phone, twinTok, 200);
        await backend.Idle();
        Act(phoneTwin, twinTok, 403);
        Act(phone, twinTok, 200);

        // Malformed receipt JSON (non-string values / bad date) does not throw in PanelReceipts.Find.
        File.WriteAllText(Path.Combine(dir, "receipts", "badreceipt0000000000000000000000.json"), "{\"id\":123,\"device\":null,\"at\":\"not-a-date\",\"finished\":42}");
        Require(new PanelReceipts(dir).Find("badreceipt0000000000000000000000") == null, "malformed receipt ignored safely");

        // Faulted PanelBoard read is not permanently cached and recovers on next poll.
        var failOnce = 1;
        var flakyBoard = new PanelBoard(host, step => {
            if (step.ArgumentList.Contains("status") && Interlocked.Exchange(ref failOnce, 0) == 1)
                throw new FormatException("transient fault");
            return (0, status);
        }, () => now);
        var faulted = false;
        try { await flakyBoard.Read(); } catch (FormatException) { faulted = true; }
        Require(faulted && (await flakyBoard.Read()).Cards.Count > 0, "PanelBoard retries after a faulted read");

        // Non-string request_id from world returns 502 instead of throwing.
        var badGroupRoot = Path.Combine(dir, "op-bad-req");
        Directory.CreateDirectory(badGroupRoot);
        var badGroupCfg = Path.Combine(dir, "op-bad-req.json");
        File.WriteAllText(badGroupCfg, JsonSerializer.Serialize(new { root = badGroupRoot, regions = new object[] { new { id = "gaia", name = "Gaia", port = 5001 } } }));
        File.WriteAllText(Path.Combine(badGroupRoot, PanelOperator.TokenFile), new string('c', 48));
        var badOpHost = host with { Control = control with { Group = control.Group! with { Config = badGroupCfg } } };
        var nonStringReq = await new PanelOperator(badOpHost, (_, _, _) => Task.FromResult("{\"ok\":true,\"request_id\":12345,\"result\":{}}"), () => now)
            .Read(new PanelDevice("dddd0001", "Op", now, true), JsonNode.Parse("{\"region\":\"gaia\",\"action\":\"status\"}")!.AsObject());
        Require(nonStringReq.Status == 502, "non-string request_id returns 502");

        // Oversized view chunk is rejected before building the full dump.
        var hugeChunk = new string('z', Civ13.Launcher.ViewRender.ViewRenderer.MaxDumpBytes + 16);
        var hugeViewOp = new PanelOperator(badOpHost, (_, query, _) => {
            var q = query.TrimStart('?').Split('&').Select(part => part.Split('=', 2)).ToDictionary(p => p[0], p => Uri.UnescapeDataString(p[1]));
            return Task.FromResult(new JsonObject {
                ["ok"] = true, ["request_id"] = q["request_id"],
                ["result"] = new JsonObject { ["view"] = 1, ["part"] = 1, ["parts"] = 2, ["text"] = hugeChunk },
            }.ToJsonString());
        }, () => now).WithViews((_, _) => throw new Exception("renderer must not be called for oversized view"));
        var opDev = new PanelDevice("dddd0002", "Op2", now, true);
        var hugeStart = await Task.FromResult(hugeViewOp.View(opDev, JsonNode.Parse("{\"region\":\"gaia\",\"action\":\"view\",\"target\":\"ckey:ada\"}")!.AsObject()));
        var hugeJob = JsonNode.Parse(hugeStart.Body)!["job"]!.GetValue<string>();
        PanelResponse hugeAns = hugeStart;
        for (var i = 0; i < 500; i++) {
            await Task.Delay(10);
            hugeAns = hugeViewOp.ViewResult(opDev, new JsonObject { ["action"] = "view-result", ["job"] = hugeJob });
            if (JsonNode.Parse(hugeAns.Body)!["pending"] == null) break;
        }
        Require(hugeAns.Status == 413, "oversized view part rejected with 413");

        // Unexpected FormatException inside Run still releases busy lane for the next action.
        var throwOnce = true;
        var wedgeRunners = runners with {
            Captured = step => {
                if (throwOnce && step.ArgumentList.Contains("freeze")) { throwOnce = false; throw new FormatException("boom"); }
                return Captured(step);
            },
        };
        var wedgeBackend = new PanelBackend(host, Path.Combine(dir, "wedge-state"), wedgeRunners, () => now);
        var wedgePrep1 = JsonNode.Parse((await wedgeBackend.Prepare(phone, new JsonObject { ["action"] = "freeze", ["target"] = "gaia" })).Body)!.AsObject();
        wedgeBackend.Act(phone, new JsonObject { ["confirmation"] = wedgePrep1["confirmation"]!.GetValue<string>() });
        await wedgeBackend.Idle();
        var wedgePrep2 = JsonNode.Parse((await wedgeBackend.Prepare(phone, new JsonObject { ["action"] = "freeze", ["target"] = "gaia" })).Body)!.AsObject();
        Require(wedgeBackend.Act(phone, new JsonObject { ["confirmation"] = wedgePrep2["confirmation"]!.GetValue<string>() }).Status == 200, "busy lane released after exception in Run");
        await wedgeBackend.Idle();

        _ = second;
    }
}
