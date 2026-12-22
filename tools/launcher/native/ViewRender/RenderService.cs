using System.Net;
using System.Net.Sockets;
using System.Security.Cryptography;
using System.Text;
using System.Text.Json;
using System.Text.Json.Nodes;

namespace Civ13.Launcher.ViewRender;

// The launcher's local picture service: the bot (and later the phone panel) posts a view dump and gets a PNG back.
// It listens only on 127.0.0.1 at a port the system picks, and announces itself in <group root>\launcher-render.json
// ({schema, port, token}), next to the world agent tokens the bot already reads. Every request needs that token as a
// Bearer header and a Host of 127.0.0.1:<port> (so a web page cannot reach it), one request per connection:
//   GET /status  -> {"ok":true,"node":bool}
//   POST /render -> image/png, or {"error":...} with 400/401/404/413/500/503
public sealed class RenderService : IDisposable {
    public const string FileName = "launcher-render.json";
    public const int MaxHeaderBytes = 8192;
    public const int MaxConnections = 4;
    public static readonly TimeSpan ConnectionBudget = TimeSpan.FromSeconds(60);

    private readonly string groupRoot;
    private readonly ViewRenderer renderer;
    private readonly Func<bool> nodeReady;
    private readonly TextWriter? log;
    private readonly SemaphoreSlim connections = new(MaxConnections, MaxConnections);
    private TcpListener? listener;
    private CancellationTokenSource? stop;
    private Task? loop;

    public RenderService(string groupRoot, ViewRenderer renderer, Func<bool>? nodeReady = null, TextWriter? log = null) {
        this.groupRoot = groupRoot;
        this.renderer = renderer;
        this.nodeReady = nodeReady ?? (() => ViewRenderer.FindNode(Environment.GetEnvironmentVariable) != null);
        this.log = log;
    }

    public int Port { get; private set; }
    public string Token { get; private set; } = "";
    public string AnnouncePath => Path.Combine(groupRoot, FileName);
    public bool Running => loop is { IsCompleted: false };
    // The renderer, shared with the phone panel's pictures so both draw one at a time.
    public ViewRenderer Renderer => renderer;

    // The group root from shard_group's config ("root"), or null when it is not set up.
    public static string? GroupRoot(HostProfile host) {
        if (host.Control?.Group is not { } group) return null;
        try {
            using var document = JsonDocument.Parse(File.ReadAllText(group.Config));
            return document.RootElement.ValueKind == JsonValueKind.Object && document.RootElement.TryGetProperty("root", out var value)
                && value.ValueKind == JsonValueKind.String && value.GetString() is { Length: > 0 } root && Path.IsPathFullyQualified(root)
                && Directory.Exists(root) ? Path.GetFullPath(root) : null;
        } catch (Exception e) when (e is IOException or UnauthorizedAccessException or JsonException) { return null; }
    }

    // Starts the service for a host with a region group; returns the running service (or null) and a line for the log.
    public static (RenderService? Service, string Line) StartFor(string launcherRoot, HostProfile host, TextWriter? log = null) {
        if (GroupRoot(host) is not { } groupRoot) return (null, "View pictures: off (no region group root in host.json's group config).");
        var service = new RenderService(groupRoot, new ViewRenderer(launcherRoot, host.GameDirectory), log: log);
        try {
            service.Start();
            return (service, $"View pictures: on 127.0.0.1:{service.Port} for the bot.");
        } catch (Exception e) when (e is IOException or UnauthorizedAccessException or SocketException) {
            service.Dispose();
            return (null, "View pictures: not started: " + e.Message);
        }
    }

    public void Start() {
        if (Running) return;
        Token = Convert.ToBase64String(RandomNumberGenerator.GetBytes(32)).TrimEnd('=').Replace('+', '-').Replace('/', '_');
        listener = new TcpListener(IPAddress.Loopback, 0);
        listener.Start(MaxConnections * 2);
        Port = ((IPEndPoint)listener.LocalEndpoint).Port;
        try { Announce(); }
        catch { listener.Stop(); listener = null; throw; }
        stop = new CancellationTokenSource();
        loop = Accept(listener, stop.Token);
    }

    private void Announce() {
        var text = new JsonObject { ["schema"] = 1, ["port"] = Port, ["token"] = Token }.ToJsonString();
        var temporary = AnnouncePath + "." + Guid.NewGuid().ToString("N") + ".tmp";
        File.WriteAllText(temporary, text + "\n", new UTF8Encoding(false));
        File.Move(temporary, AnnouncePath, overwrite: true);
    }

    public void Stop() {
        stop?.Cancel();
        listener?.Stop();
        try { loop?.Wait(TimeSpan.FromSeconds(5)); } catch (AggregateException) { }
        // Only remove the file while it is still ours (another launcher may have started since).
        try {
            if (Token.Length > 0 && File.Exists(AnnouncePath) && File.ReadAllText(AnnouncePath).Contains("\"" + Token + "\"", StringComparison.Ordinal))
                File.Delete(AnnouncePath);
        } catch (Exception e) when (e is IOException or UnauthorizedAccessException) { }
        stop?.Dispose();
        stop = null;
        loop = null;
        listener = null;
    }

    public void Dispose() => Stop();

    private async Task Accept(TcpListener server, CancellationToken cancel) {
        while (!cancel.IsCancellationRequested) {
            TcpClient client;
            try { client = await server.AcceptTcpClientAsync(cancel); }
            catch (Exception e) when (e is OperationCanceledException or ObjectDisposedException or SocketException) { return; }
            if (!await connections.WaitAsync(0, CancellationToken.None)) { client.Dispose(); continue; }
            _ = Task.Run(async () => {
                try { await Serve(client, cancel); }
                catch (Exception e) when (e is IOException or SocketException or OperationCanceledException or ObjectDisposedException) { }
                finally { client.Dispose(); connections.Release(); }
            }, CancellationToken.None);
        }
    }

    private async Task Serve(TcpClient client, CancellationToken cancel) {
        using var budget = CancellationTokenSource.CreateLinkedTokenSource(cancel);
        budget.CancelAfter(ConnectionBudget);
        var stream = client.GetStream();
        var (status, type, body) = await Handle(stream, budget.Token);
        var head = $"HTTP/1.1 {status} {Reason(status)}\r\nContent-Type: {type}\r\nContent-Length: {body.Length}\r\nCache-Control: no-store\r\nConnection: close\r\n\r\n";
        await stream.WriteAsync(Encoding.ASCII.GetBytes(head), budget.Token);
        await stream.WriteAsync(body, budget.Token);
    }

    private static (int, string, byte[]) Error(int status, string message) =>
        (status, "application/json; charset=utf-8", Encoding.UTF8.GetBytes(new JsonObject { ["error"] = message }.ToJsonString()));

    // Reads and answers one request.
    private async Task<(int Status, string Type, byte[] Body)> Handle(Stream stream, CancellationToken cancel) {
        var header = new byte[MaxHeaderBytes];
        var filled = 0;
        var end = -1;
        while (end < 0) {
            if (filled >= MaxHeaderBytes) return Error(431, "The request headers are too large.");
            var read = await stream.ReadAsync(header.AsMemory(filled, MaxHeaderBytes - filled), cancel);
            if (read == 0) return Error(400, "The request ended early.");
            filled += read;
            end = header.AsSpan(0, filled).IndexOf("\r\n\r\n"u8);
        }
        var lines = Encoding.ASCII.GetString(header, 0, end).Split("\r\n");
        var request = lines[0].Split(' ');
        if (request.Length != 3 || request[2] != "HTTP/1.1") return Error(400, "Not an HTTP/1.1 request.");
        var headers = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);
        foreach (var line in lines.Skip(1)) {
            var colon = line.IndexOf(':');
            if (colon <= 0) return Error(400, "A header line is not valid.");
            if (!headers.TryAdd(line[..colon].Trim(), line[(colon + 1)..].Trim())) return Error(400, "A header is repeated.");
        }
        var already = header.AsSpan(end + 4, filled - end - 4).ToArray();
        var answer = Check(request[0], request[1], headers);
        if (answer != null) return answer.Value;
        if (request[0] == "GET") return (200, "application/json; charset=utf-8", Encoding.UTF8.GetBytes(new JsonObject { ["ok"] = true, ["node"] = nodeReady() }.ToJsonString()));
        if (!headers.TryGetValue("Content-Length", out var lengthText) || headers.ContainsKey("Transfer-Encoding")
                || !int.TryParse(lengthText, System.Globalization.NumberStyles.None, System.Globalization.CultureInfo.InvariantCulture, out var length))
            return Error(411, "Send the view with a Content-Length.");
        if (length > ViewRenderer.MaxDumpBytes) return Error(413, $"The view must be at most {ViewRenderer.MaxDumpBytes / (1024 * 1024)} MB.");
        if (already.Length > length) return Error(400, "More bytes than the Content-Length.");
        var body = new byte[length];
        already.CopyTo(body, 0);
        var got = already.Length;
        while (got < length) {
            var read = await stream.ReadAsync(body.AsMemory(got, length - got), cancel);
            if (read == 0) return Error(400, "The view ended early.");
            got += read;
        }
        var result = await renderer.Render(body, cancel);
        if (result.Png is { } png) return (200, "image/png", png);
        log?.WriteLine("View renderer: " + result.Error);
        return Error(result.Status, result.Error ?? "The view could not be drawn.");
    }

    // Method, path, Host and token checks; null when the request may go on.
    public (int, string, byte[])? Check(string method, string path, IReadOnlyDictionary<string, string> headers) {
        if (!headers.TryGetValue("Host", out var host) || (host != $"127.0.0.1:{Port}" && host != $"localhost:{Port}"))
            return Error(400, "Wrong Host.");
        if (headers.ContainsKey("Origin")) return Error(403, "Not for web pages.");
        if (!headers.TryGetValue("Authorization", out var authorization) || !authorization.StartsWith("Bearer ", StringComparison.Ordinal)
                || !CryptographicOperations.FixedTimeEquals(Encoding.UTF8.GetBytes(authorization[7..].Trim()), Encoding.UTF8.GetBytes(Token)))
            return Error(401, "Missing or wrong token.");
        if (method == "GET" && path == "/status") return null;
        if (method == "POST" && path == "/render") return null;
        return Error(404, "Only GET /status and POST /render.");
    }

    private static string Reason(int status) => status switch {
        200 => "OK", 400 => "Bad Request", 401 => "Unauthorized", 403 => "Forbidden", 404 => "Not Found", 411 => "Length Required",
        413 => "Payload Too Large", 431 => "Request Header Fields Too Large", 500 => "Internal Server Error", 503 => "Service Unavailable", _ => "Error",
    };
}
