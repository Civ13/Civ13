using System.Net;
using System.Net.Security;
using System.Net.Sockets;
using System.Reflection;
using System.Security.Authentication;
using System.Security.Cryptography.X509Certificates;
using System.Text;
using System.Text.Json;
using System.Text.Json.Nodes;

namespace Civ13.Launcher.WebPanel;

// What the panel serves beyond pairing: the board, confirmations, confirmed actions and their receipts.
public interface IPanelBackend {
    Task<JsonObject> Status();
    Task<PanelResponse> Prepare(PanelDevice device, JsonObject body);
    PanelResponse Act(PanelDevice device, JsonObject body);
    JsonObject Receipts();
}

public sealed record PanelRequest(string Method, string Path, IReadOnlyDictionary<string, string> Headers, byte[] Body, IPAddress? Peer);
public sealed record PanelResponse(int Status, string ContentType, byte[] Body, IReadOnlyList<(string Name, string Value)> Headers) {
    public static PanelResponse Json(int status, JsonNode body, params (string, string)[] headers) =>
        new(status, "application/json; charset=utf-8", Encoding.UTF8.GetBytes(body.ToJsonString()), headers);
    public static PanelResponse Error(int status, string message) => Json(status, new JsonObject { ["error"] = message });
}

// A deliberately small HTTPS server for the phone panel: one request per connection, GET and POST only, bounded
// headers (8 KiB) and bodies (1 KiB), a 10 second budget per connection, at most 16 connections at once. Peers outside
// the home subnet are dropped before the TLS handshake. Every answer carries a strict Content-Security-Policy.
// The plain-HTTP setup port serves only the panel's public authority certificate, and only while a pairing code is open.
// Automatic settings listen on every adapter but answer only on a current home address, for a peer in that home's
// subnet; Update swaps in new homes and a new certificate when the adapters change, without dropping the listeners.
public sealed class PanelServer(PanelSettings settings, string stateDir, X509Certificate2 certificate, byte[] authorityDer,
        IPanelBackend backend, Func<DateTimeOffset>? clock = null, TextWriter? log = null) {
    private sealed record Current(PanelSettings Settings, X509Certificate2 Certificate, byte[] AuthorityDer);
    private Current current = new(settings, certificate, authorityDer);
    private readonly object certGate = new();
    private readonly List<X509Certificate2> ownedCertificates = [];

    public PanelSettings Settings => Volatile.Read(ref current).Settings;

    public static readonly TimeSpan FollowEvery = TimeSpan.FromSeconds(30);

    // For automatic settings: reads the adapters every 30 seconds and, when the home addresses change, makes sure the
    // certificate covers them (a new one only for an address it does not cover yet) and answers on the new set.
    public async Task Follow(Func<PanelSettings?> reload, CancellationToken cancel) {
        if (!Settings.Automatic) return;
        while (!cancel.IsCancellationRequested) {
            try { await Task.Delay(FollowEvery, cancel); } catch (OperationCanceledException) { return; }
            try {
                if (reload() is not { Automatic: true } next) continue;
                var was = Settings;
                if (next.Addresses.SequenceEqual(was.Addresses)) continue;
                var live = Volatile.Read(ref current);
                if (next.Homes.Count == 0) { Update(next, live.Certificate, live.AuthorityDer); log?.WriteLine("Panel: no home network now; waiting for one."); continue; }
                var (fresh, der, made) = PanelCertificates.Ensure(stateDir, next.Addresses, now());
                if (!ReferenceEquals(fresh, live.Certificate)) {
                    lock (certGate) ownedCertificates.Add(fresh);
                }
                Update(next, fresh, der);
                log?.WriteLine("Panel: now on " + string.Join(", ", next.Origins) + "." + (made ? " A new certificate was made: phones install the new one when they pair again." : ""));
            } catch (Exception error) when (error is IOException or UnauthorizedAccessException or System.Security.Cryptography.CryptographicException
                    or InvalidDataException or JsonException) {
                log?.WriteLine("Panel: could not follow the network change: " + error.Message);
            }
        }
    }

    // New homes (and the certificate that covers them) for automatic settings.
    public void Update(PanelSettings next, X509Certificate2 nextCertificate, byte[] nextAuthorityDer) {
        var existing = Volatile.Read(ref current);
        Volatile.Write(ref current, new Current(next with { Port = existing.Settings.Port }, nextCertificate, nextAuthorityDer));
    }

    public void DisposeOwnedCertificates() {
        List<X509Certificate2> toDispose;
        lock (certGate) {
            toDispose = [.. ownedCertificates];
            ownedCertificates.Clear();
        }
        foreach (var cert in toDispose) cert.Dispose();
    }

    public const string Cookie = "civ13_panel";
    public const int MaxHeaderBytes = 8192;
    public const int MaxBodyBytes = 1024;
    public static readonly TimeSpan ConnectionBudget = TimeSpan.FromSeconds(10);
    private readonly Func<DateTimeOffset> now = clock ?? (() => DateTimeOffset.UtcNow);
    private readonly SemaphoreSlim connections = new(16, 16);
    private readonly object pairGate = new();
    private readonly Queue<DateTimeOffset> pairTries = new();
    private readonly Dictionary<string, Queue<DateTimeOffset>> deviceTries = [];

    public static readonly (string, string)[] Security = [
        ("Content-Security-Policy", "default-src 'self'; base-uri 'none'; form-action 'self'; frame-ancestors 'none'; object-src 'none'"),
        ("X-Content-Type-Options", "nosniff"), ("Referrer-Policy", "no-referrer"), ("X-Frame-Options", "DENY"),
        ("Cache-Control", "no-store"), ("Cross-Origin-Opener-Policy", "same-origin"), ("Cross-Origin-Resource-Policy", "same-origin"),
    ];

    public async Task Run(CancellationToken cancel, int? httpsPort = null, int? setupPort = null) {
        var start = Settings;
        var bind = start.Automatic ? IPAddress.Any : start.Primary?.Bind ?? throw new InvalidOperationException("No home network address to listen on.");
        var secure = new TcpListener(bind, httpsPort ?? start.Port);
        var setup = new TcpListener(bind, setupPort ?? start.SetupPort);
        try {
            secure.Start(32);
            setup.Start(8);
            await Task.WhenAll(Accept(secure, true, cancel), Accept(setup, false, cancel));
        } finally {
            secure.Stop();
            setup.Stop();
        }
    }

    private async Task Accept(TcpListener listener, bool tls, CancellationToken cancel) {
        while (!cancel.IsCancellationRequested) {
            TcpClient client;
            try { client = await listener.AcceptTcpClientAsync(cancel); }
            catch (OperationCanceledException) { return; }
            catch (SocketException) { continue; }
            var local = (client.Client.LocalEndPoint as IPEndPoint)?.Address;
            if (local is { IsIPv4MappedToIPv6: true }) local = local.MapToIPv4();
            var peer = (client.Client.RemoteEndPoint as IPEndPoint)?.Address;
            if (!Settings.Homes.Any(home => home.Bind.Equals(local) && home.Admits(peer)) || !connections.Wait(0)) {
                client.Dispose();
                continue;
            }
            _ = Task.Run(async () => {
                try { await Serve(client, tls, cancel); }
                finally { connections.Release(); client.Dispose(); }
            }, CancellationToken.None);
        }
    }

    private async Task Serve(TcpClient client, bool tls, CancellationToken cancel) {
        using var budget = CancellationTokenSource.CreateLinkedTokenSource(cancel);
        budget.CancelAfter(ConnectionBudget);
        var peer = (client.Client.RemoteEndPoint as IPEndPoint)?.Address;
        try {
            await using Stream stream = tls ? new SslStream(client.GetStream(), false) : client.GetStream();
            if (stream is SslStream ssl) {
                await ssl.AuthenticateAsServerAsync(new SslServerAuthenticationOptions {
                    ServerCertificate = Volatile.Read(ref current).Certificate, ClientCertificateRequired = false,
                    EnabledSslProtocols = SslProtocols.Tls12 | SslProtocols.Tls13,
                    AllowRenegotiation = false, ApplicationProtocols = [SslApplicationProtocol.Http11],
                }, budget.Token);
            }
            var request = await Read(stream, peer, budget.Token);
            var response = request == null ? PanelResponse.Error(400, "Bad request.") : await Respond(request, tls);
            await Write(stream, response, budget.Token);
        } catch (Exception error) when (error is IOException or AuthenticationException or OperationCanceledException or SocketException or ObjectDisposedException) {
            // A dropped or slow connection only ends that connection.
        } catch (Exception error) {
            log?.WriteLine("Panel: request failed: " + error.GetType().Name);
        }
    }

    // Parses one HTTP/1.x request; null when it is malformed or over a limit.
    public static async Task<PanelRequest?> Read(Stream stream, IPAddress? peer, CancellationToken cancel) {
        var buffer = new byte[MaxHeaderBytes + MaxBodyBytes];
        var filled = 0;
        var end = -1;
        while (end < 0) {
            if (filled >= MaxHeaderBytes) return null;
            var read = await stream.ReadAsync(buffer.AsMemory(filled, MaxHeaderBytes - filled), cancel);
            if (read == 0) return null;
            filled += read;
            end = buffer.AsSpan(0, filled).IndexOf("\r\n\r\n"u8);
        }
        var head = Encoding.Latin1.GetString(buffer, 0, end).Split("\r\n");
        if (head[0].Split(' ') is not [var method, var target, var version] || version is not ("HTTP/1.1" or "HTTP/1.0")
                || method is not ("GET" or "POST" or "HEAD" or "PUT" or "DELETE" or "OPTIONS" or "PATCH") || !target.StartsWith('/'))
            return null;
        var headers = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);
        foreach (var line in head.Skip(1)) {
            var colon = line.IndexOf(':');
            if (colon <= 0 || line[..colon].Any(c => c <= ' ' || c >= 127)) return null;
            var name = line[..colon];
            if (headers.ContainsKey(name)) return null; // one of each, so no header can be smuggled past a check
            headers[name] = line[(colon + 1)..].Trim();
        }
        if (headers.ContainsKey("Transfer-Encoding")) return null;
        var length = 0;
        if (headers.TryGetValue("Content-Length", out var lengthText)
                && (!int.TryParse(lengthText, System.Globalization.NumberStyles.None, System.Globalization.CultureInfo.InvariantCulture, out length) || length > MaxBodyBytes))
            return null;
        var bodyStart = end + 4;
        var have = filled - bodyStart;
        if (have > length) return null;
        var body = new byte[length];
        Array.Copy(buffer, bodyStart, body, 0, have);
        while (have < length) {
            var read = await stream.ReadAsync(body.AsMemory(have, length - have), cancel);
            if (read == 0) return null;
            have += read;
        }
        var path = target.Split('?')[0];
        return new PanelRequest(method, path, headers, body, peer);
    }

    public static async Task Write(Stream stream, PanelResponse response, CancellationToken cancel) {
        var text = new StringBuilder();
        text.Append("HTTP/1.1 ").Append(response.Status).Append(' ').Append(Reason(response.Status)).Append("\r\n");
        text.Append("Content-Type: ").Append(response.ContentType).Append("\r\n");
        text.Append("Content-Length: ").Append(response.Body.Length).Append("\r\n");
        text.Append("Connection: close\r\n");
        foreach (var (name, value) in Security.Concat(response.Headers)) text.Append(name).Append(": ").Append(value).Append("\r\n");
        text.Append("\r\n");
        await stream.WriteAsync(Encoding.Latin1.GetBytes(text.ToString()), cancel);
        await stream.WriteAsync(response.Body, cancel);
        await stream.FlushAsync(cancel);
    }

    public async Task<PanelResponse> Respond(PanelRequest request, bool tls) {
        var live = Settings;
        if (!live.Admits(request.Peer)) return PanelResponse.Error(403, "Only the home network can use this panel.");
        if (!tls) return Setup(request);
        request.Headers.TryGetValue("Host", out var host);
        if (live.HomeFor(host, request.Peer, false) is not { } home)
            return PanelResponse.Error(421, "Open the panel at " + (live.Homes.FirstOrDefault(each => each.Admits(request.Peer)) is { } near ? live.OriginOf(near) : live.Origin) + ".");
        var ownOrigin = live.OriginOf(home);
        if (request.Method == "GET") {
            switch (request.Path) {
                case "/": return Asset("index.html", "text/html; charset=utf-8");
                case "/panel.css": return Asset("panel.css", "text/css; charset=utf-8");
                case "/panel.js": return Asset("panel.js", "text/javascript; charset=utf-8");
                case "/favicon.ico": return new PanelResponse(204, "text/plain", [], []);
                case "/api/session": {
                    var device = Device(request);
                    return PanelResponse.Json(200, new JsonObject { ["paired"] = device != null, ["device"] = device?.Name,
                        ["operator"] = device?.Operator == true && backend is IPanelOperator });
                }
                case "/api/status":
                    if (Device(request) == null) return PanelResponse.Error(401, "This phone is not paired.");
                    return PanelResponse.Json(200, (await backend.Status()).DeepClone());
                case "/api/receipts":
                    if (Device(request) == null) return PanelResponse.Error(401, "This phone is not paired.");
                    return PanelResponse.Json(200, backend.Receipts());
                default: return PanelResponse.Error(404, "Not found.");
            }
        }
        if (request.Method == "POST" && request.Path == "/api/pair") {
            // Browsers always send Origin on a POST; a missing or foreign one is a cross-site request.
            if (!request.Headers.TryGetValue("Origin", out var origin) || origin != ownOrigin) return PanelResponse.Error(403, "Cross-site request refused.");
            if (!request.Headers.TryGetValue("Content-Type", out var type) || type.Split(';')[0].Trim() != "application/json")
                return PanelResponse.Error(415, "Send JSON.");
            if (!AllowPairTry()) return PanelResponse.Error(429, "Too many pairing tries. Wait a minute.");
            string code, name;
            try {
                if (JsonNode.Parse(request.Body) is not JsonObject body || body["code"] is not JsonValue codeValue || !codeValue.TryGetValue<string>(out var codeText)
                        || body["name"] is not JsonValue nameValue || !nameValue.TryGetValue<string>(out var nameText))
                    return PanelResponse.Error(400, "Send a code and a name.");
                (code, name) = (new string(codeText.Where(char.IsAsciiDigit).ToArray()), nameText);
            } catch (JsonException) {
                return PanelResponse.Error(400, "Send a code and a name.");
            }
            var (result, token, device) = PanelDevices.Pair(stateDir, code, name, now());
            switch (result) {
                case PanelDevices.PairResult.Paired:
                    log?.WriteLine($"Panel: paired {device!.Name} ({device.Id}) from {request.Peer}.");
                    return PanelResponse.Json(200, new JsonObject { ["paired"] = true, ["device"] = device!.Name },
                        ("Set-Cookie", $"{Cookie}={token}; Path=/; Max-Age=31536000; Secure; HttpOnly; SameSite=Strict"));
                case PanelDevices.PairResult.WrongCode: return PanelResponse.Error(403, "That code is not right. Check the launcher and try again.");
                case PanelDevices.PairResult.TooManyTries: return PanelResponse.Error(429, "Too many wrong codes. Make a new code in the launcher.");
                case PanelDevices.PairResult.Full: return PanelResponse.Error(403, "Already " + PanelDevices.MaxDevices + " paired devices. Remove one in the launcher first.");
                default: return PanelResponse.Error(403, "No pairing code is open. Make one in the launcher.");
            }
        }
        if (request.Method == "POST" && request.Path is "/api/prepare" or "/api/act" or "/api/operator") {
            if (!request.Headers.TryGetValue("Origin", out var origin) || origin != ownOrigin) return PanelResponse.Error(403, "Cross-site request refused.");
            if (!request.Headers.TryGetValue("Content-Type", out var type) || type.Split(';')[0].Trim() != "application/json")
                return PanelResponse.Error(415, "Send JSON.");
            if (Device(request) is not { } device) return PanelResponse.Error(401, "This phone is not paired.");
            // The operator page has its own budget (PanelOperator.ReadsPerMinute reads plus region lists), apart from actions.
            if (request.Path == "/api/operator" ? !AllowDeviceTry(device.Id + ":operator", 2 * PanelOperator.ReadsPerMinute) : !AllowDeviceTry(device.Id))
                return PanelResponse.Error(429, "Too many requests from this phone. Wait a minute.");
            JsonObject body;
            try {
                if (JsonNode.Parse(request.Body) is not JsonObject parsed) return PanelResponse.Error(400, "Send a JSON object.");
                body = parsed;
            } catch (JsonException) {
                return PanelResponse.Error(400, "Send a JSON object.");
            }
            if (request.Path == "/api/operator")
                return backend is IPanelOperator page ? await page.Operator(device, body) : PanelResponse.Error(404, "Not available.");
            return request.Path == "/api/prepare" ? await backend.Prepare(device, body) : backend.Act(device, body);
        }
        return PanelResponse.Error(request.Path.StartsWith("/api/", StringComparison.Ordinal) ? 405 : 404, "Not available.");
    }

    // The plain-HTTP setup port: the authority certificate the phone installs, while a pairing code is open.
    private PanelResponse Setup(PanelRequest request) {
        if (request.Method != "GET" || request.Path is not ("/" or "/ca.cer") || !PanelDevices.PairingOpen(stateDir, now())
                || !request.Headers.TryGetValue("Host", out var host) || Settings.HomeFor(host, request.Peer, true) == null)
            return PanelResponse.Error(404, "Not available.");
        return new PanelResponse(200, "application/x-x509-ca-cert", Volatile.Read(ref current).AuthorityDer,
            [("Content-Disposition", "attachment; filename=\"civ13-launcher-panel.cer\"")]);
    }

    private PanelDevice? Device(PanelRequest request) {
        if (!request.Headers.TryGetValue("Cookie", out var cookies)) return null;
        string? token = null;
        foreach (var part in cookies.Split(';')) {
            var pair = part.Trim();
            if (!pair.StartsWith(Cookie + "=", StringComparison.Ordinal)) continue;
            if (token != null) return null; // two panel cookies: refuse rather than pick one
            token = pair[(Cookie.Length + 1)..];
        }
        try { return PanelDevices.Find(stateDir, token); }
        catch (Exception error) when (error is IOException or InvalidDataException or JsonException) { return null; }
    }

    // At most 10 pairing tries a minute from anyone, on top of the code's own 5 tries.
    private bool AllowPairTry() {
        lock (pairGate) {
            var at = now();
            while (pairTries.Count > 0 && at - pairTries.Peek() >= TimeSpan.FromMinutes(1)) pairTries.Dequeue();
            if (pairTries.Count >= 10) return false;
            pairTries.Enqueue(at);
            return true;
        }
    }

    // At most 30 action requests (questions and confirmations) a minute from one phone.
    private bool AllowDeviceTry(string device, int limit = 30) {
        lock (pairGate) {
            var at = now();
            if (!deviceTries.TryGetValue(device, out var tries)) deviceTries[device] = tries = new();
            while (tries.Count > 0 && at - tries.Peek() >= TimeSpan.FromMinutes(1)) tries.Dequeue();
            if (tries.Count >= limit) return false;
            tries.Enqueue(at);
            return true;
        }
    }

    private static PanelResponse Asset(string name, string type) {
        using var stream = Assembly.GetExecutingAssembly().GetManifestResourceStream("webpanel/" + name);
        if (stream == null) return PanelResponse.Error(500, "The panel page is missing from this launcher build.");
        using var copy = new MemoryStream();
        stream.CopyTo(copy);
        return new PanelResponse(200, type, copy.ToArray(), []);
    }

    private static string Reason(int status) => status switch {
        200 => "OK", 204 => "No Content", 400 => "Bad Request", 401 => "Unauthorized", 403 => "Forbidden", 404 => "Not Found",
        405 => "Method Not Allowed", 409 => "Conflict", 410 => "Gone", 415 => "Unsupported Media Type", 421 => "Misdirected Request", 429 => "Too Many Requests",
        _ => "Internal Server Error",
    };
}
