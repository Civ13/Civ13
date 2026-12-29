using System.Globalization;
using System.Net;
using System.Net.Sockets;
using System.Text;
using System.Text.Json;
using System.Text.Json.Nodes;

namespace Civ13.ServerManagement.Manager.Cli;

public sealed record OperatorHttpRequest(
    string Method,
    string RawTarget,
    IReadOnlyDictionary<string, string> Headers,
    byte[] Body);

public sealed record OperatorHttpResponse(
    int StatusCode,
    string ReasonPhrase,
    JsonObject Body,
    IReadOnlyDictionary<string, string>? ExtraHeaders = null);

public sealed class SlidingWindowRateLimiter(IClock clock, int maxRequests, TimeSpan window) {
    private readonly Queue<DateTimeOffset> timestamps = new();
    private readonly object sync = new();

    public bool TryAcquire() {
        var now = clock.Now;
        lock (sync) {
            while (timestamps.Count > 0 && now - timestamps.Peek() >= window)
                timestamps.Dequeue();
            if (timestamps.Count >= maxRequests)
                return false;
            timestamps.Enqueue(now);
            return true;
        }
    }
}

// Pure HTTP handler for BSM's loopback operator API, usable both directly in unit tests and over 127.0.0.1 sockets.
public sealed class OperatorApiHandler {
    public const int MaxHeaderBytes = 8 * 1024;
    public const int MaxBodyBytes = 4 * 1024;
    public const int DefaultReadRatePerMinute = 60;
    public const int DefaultCommandRatePerMinute = 15;

    private static readonly HashSet<string> AllowedCommands = new(StringComparer.Ordinal) {
        "ack", "pause", "resume", "game-on", "game-off", "check-update",
    };

    private static readonly HashSet<string> AllowedCommandFields = new(StringComparer.Ordinal) {
        "cmd", "game", "region", "finding", "since", "port", "apply",
    };

    private readonly MultiGroupCoordinator coordinator;
    private readonly string mainConfigPath;
    private readonly IHostRunner runner;
    private readonly IClock clock;
    private readonly string tokenFilePath;
    private readonly EdgeStatusPusher? statusPusher;
    private readonly SlidingWindowRateLimiter readLimiter;
    private readonly SlidingWindowRateLimiter commandLimiter;

    public OperatorApiHandler(
            MultiGroupCoordinator coordinator,
            string mainConfigPath,
            IHostRunner runner,
            IClock clock,
            string tokenFilePath,
            EdgeStatusPusher? statusPusher = null,
            int readRatePerMinute = DefaultReadRatePerMinute,
            int commandRatePerMinute = DefaultCommandRatePerMinute) {
        // Validate token file immediately so startup fails fast on missing/weak tokens.
        _ = PayloadSanitizer.ReadSecretTokenFile(tokenFilePath, "--token-file");
        this.coordinator = coordinator;
        this.mainConfigPath = Path.GetFullPath(mainConfigPath);
        this.runner = runner;
        this.clock = clock;
        this.tokenFilePath = Path.GetFullPath(tokenFilePath);
        this.statusPusher = statusPusher;
        readLimiter = new SlidingWindowRateLimiter(clock, readRatePerMinute, TimeSpan.FromMinutes(1));
        commandLimiter = new SlidingWindowRateLimiter(clock, commandRatePerMinute, TimeSpan.FromMinutes(1));
    }

    public async Task<OperatorHttpResponse> HandleAsync(OperatorHttpRequest request, CancellationToken ct) {
        if (!AuthenticateBearer(request.Headers)) {
            return Reply(401, "Unauthorized", ErrorBody("unauthorized"),
                new Dictionary<string, string> { ["WWW-Authenticate"] = "Bearer realm=\"bsm-manager\"" });
        }

        if (request.Body.Length > MaxBodyBytes)
            return Reply(413, "Payload Too Large", ErrorBody("payload_too_large"));

        var (path, query) = SplitPathAndQuery(request.RawTarget);
        var isGet = string.Equals(request.Method, "GET", StringComparison.OrdinalIgnoreCase);
        var isPost = string.Equals(request.Method, "POST", StringComparison.OrdinalIgnoreCase);

        if (isGet) {
            if (!readLimiter.TryAcquire())
                return RateLimitedReply();

            return path switch {
                "/api/health" => HandleHealth(),
                "/api/status" => await HandleStatusAsync(ct),
                "/api/journal" => HandleJournal(query),
                _ => Reply(404, "Not Found", ErrorBody("not_found")),
            };
        }

        if (isPost && path == "/api/commands") {
            if (!commandLimiter.TryAcquire())
                return RateLimitedReply();
            return await HandleCommandAsync(request, ct);
        }

        if (path is "/api/health" or "/api/status" or "/api/journal" or "/api/commands")
            return Reply(405, "Method Not Allowed", ErrorBody("method_not_allowed"));

        return Reply(404, "Not Found", ErrorBody("not_found"));
    }

    private bool AuthenticateBearer(IReadOnlyDictionary<string, string> headers) {
        if (!TryGetHeader(headers, "Authorization", out var authHeader) || authHeader.Length > 600)
            return false;
        const string prefix = "Bearer ";
        if (!authHeader.StartsWith(prefix, StringComparison.OrdinalIgnoreCase))
            return false;
        var candidate = authHeader[prefix.Length..].Trim();
        string expected;
        try {
            expected = PayloadSanitizer.ReadSecretTokenFile(tokenFilePath, "--token-file");
        } catch (Exception e) when (e is IOException or InvalidDataException) {
            return false;
        }
        return PayloadSanitizer.VerifyTokenConstantTime(candidate, expected);
    }

    private OperatorHttpResponse HandleHealth() {
        var now = clock.Now;
        var uptime = Math.Max(0, (long)(now - coordinator.StartedAt).TotalSeconds);
        var pushHealth = statusPusher != null
            ? statusPusher.HealthSnapshot()
            : new JsonObject { ["enabled"] = false };

        var body = new JsonObject {
            ["schema"] = 1,
            ["ok"] = true,
            ["service"] = "bsm-manager",
            ["started"] = coordinator.StartedAt.ToString("o"),
            ["uptime_seconds"] = uptime,
            ["also_companions"] = coordinator.AlsoCompanions,
            ["active_groups"] = coordinator.ActiveGroupCount,
            ["paused"] = coordinator.AllPaused,
            ["busy"] = coordinator.AnyBusy,
            ["last_tick_at"] = coordinator.LastTickAt?.ToString("o"),
            ["last_status_push"] = pushHealth,
        };
        return Reply(200, "OK", body);
    }

    private async Task<OperatorHttpResponse> HandleStatusAsync(CancellationToken ct) {
        var status = await MultiGroupCoordinator.BuildStatusAsync(
            mainConfigPath,
            runner,
            clock,
            includeCompanions: true,
            inProcessCoordinator: true,
            activeCoordinator: coordinator,
            ct);
        return Reply(200, "OK", status);
    }

    private OperatorHttpResponse HandleJournal(IReadOnlyDictionary<string, string> query) {
        var tail = 20;
        if (query.TryGetValue("tail", out var rawTail)) {
            if (!int.TryParse(rawTail, NumberStyles.None, CultureInfo.InvariantCulture, out tail) || tail is < 1 or > LogRequest.LineLimit)
                return Reply(400, "Bad Request", ErrorBody("invalid_tail", $"tail must be 1 to {LogRequest.LineLimit}."));
        }
        query.TryGetValue("game", out var gameSlug);
        try {
            var journal = MultiGroupCoordinator.ReadJournalJson(mainConfigPath, gameSlug, tail);
            return Reply(200, "OK", journal);
        } catch (ArgumentException e) {
            return Reply(400, "Bad Request", ErrorBody("invalid_request", e.Message));
        }
    }

    private async Task<OperatorHttpResponse> HandleCommandAsync(OperatorHttpRequest request, CancellationToken ct) {
        if (!TryGetHeader(request.Headers, "Content-Type", out var contentType) ||
            !contentType.StartsWith("application/json", StringComparison.OrdinalIgnoreCase)) {
            return Reply(415, "Unsupported Media Type", ErrorBody("unsupported_media_type", "Content-Type must be application/json."));
        }
        if (request.Body.Length == 0)
            return Reply(400, "Bad Request", ErrorBody("empty_body"));

        JsonDocument doc;
        try {
            doc = JsonDocument.Parse(request.Body, new JsonDocumentOptions { MaxDepth = 8 });
        } catch (JsonException) {
            return Reply(400, "Bad Request", ErrorBody("invalid_json"));
        }

        using (doc) {
            var root = doc.RootElement;
            if (root.ValueKind != JsonValueKind.Object)
                return Reply(400, "Bad Request", ErrorBody("invalid_json_object"));

            foreach (var prop in root.EnumerateObject()) {
                if (!AllowedCommandFields.Contains(prop.Name))
                    return Reply(400, "Bad Request", ErrorBody("unknown_field", $"Unsupported field '{prop.Name}'."));
            }

            if (!TryReadString(root, "cmd", out var cmd) || string.IsNullOrEmpty(cmd) || !AllowedCommands.Contains(cmd))
                return Reply(400, "Bad Request", ErrorBody("invalid_command"));

            if (!TryReadOptionalString(root, "game", out var gameSlug) ||
                !TryReadOptionalString(root, "region", out var region) ||
                !TryReadOptionalString(root, "finding", out var finding) ||
                !TryReadOptionalString(root, "since", out var sinceRaw)) {
                return Reply(400, "Bad Request", ErrorBody("invalid_field_type"));
            }

            int? port = null;
            if (root.TryGetProperty("port", out var portProp) && portProp.ValueKind != JsonValueKind.Null) {
                if (portProp.ValueKind != JsonValueKind.Number || !portProp.TryGetInt32(out var portVal))
                    return Reply(400, "Bad Request", ErrorBody("invalid_port"));
                port = portVal;
            }

            var apply = true;
            if (root.TryGetProperty("apply", out var applyProp) && applyProp.ValueKind != JsonValueKind.Null) {
                if (applyProp.ValueKind is not (JsonValueKind.True or JsonValueKind.False))
                    return Reply(400, "Bad Request", ErrorBody("invalid_apply"));
                apply = applyProp.GetBoolean();
            }

            switch (cmd) {
                case "ack": {
                    if (string.IsNullOrEmpty(finding) || string.IsNullOrEmpty(sinceRaw))
                        return Reply(400, "Bad Request", ErrorBody("missing_ack_fields", "ack requires finding and since."));
                    if (!DateTimeOffset.TryParse(sinceRaw, CultureInfo.InvariantCulture, DateTimeStyles.RoundtripKind, out var since))
                        return Reply(400, "Bad Request", ErrorBody("invalid_since", "since must be an ISO-8601 timestamp."));
                    if (port.HasValue || root.TryGetProperty("apply", out _))
                        return Reply(400, "Bad Request", ErrorBody("unexpected_fields"));
                    try {
                        var (target, resolvedRegion) = MultiGroupCoordinator.QueueAckCommand(mainConfigPath, gameSlug, region, finding, since);
                        return Reply(202, "Accepted", new JsonObject {
                            ["schema"] = 1,
                            ["ok"] = true,
                            ["cmd"] = "ack",
                            ["queued"] = true,
                            ["game"] = target.GameSlug,
                            ["group"] = target.GroupId,
                            ["region"] = resolvedRegion,
                            ["finding"] = finding,
                        });
                    } catch (ArgumentException e) {
                        return Reply(400, "Bad Request", ErrorBody("invalid_ack", e.Message));
                    }
                }
                case "pause":
                case "resume": {
                    if (!string.IsNullOrEmpty(region) || !string.IsNullOrEmpty(finding) || !string.IsNullOrEmpty(sinceRaw) || port.HasValue)
                        return Reply(400, "Bad Request", ErrorBody("unexpected_fields"));
                    try {
                        var targets = MultiGroupCoordinator.QueuePauseOrResumeCommand(mainConfigPath, cmd, coordinator.AlsoCompanions, gameSlug);
                        return Reply(202, "Accepted", new JsonObject {
                            ["schema"] = 1,
                            ["ok"] = true,
                            ["cmd"] = cmd,
                            ["queued"] = true,
                            ["groups_queued"] = targets.Count,
                        });
                    } catch (ArgumentException e) {
                        return Reply(400, "Bad Request", ErrorBody("invalid_target", e.Message));
                    }
                }
                case "game-on":
                case "game-off": {
                    if (!string.IsNullOrEmpty(region) || !string.IsNullOrEmpty(finding) || !string.IsNullOrEmpty(sinceRaw))
                        return Reply(400, "Bad Request", ErrorBody("unexpected_fields"));
                    var (code, body) = await coordinator.ExecuteHostCommandAsync(cmd, gameSlug, null, port, apply, failIfBusy: true, ct);
                    return Reply(code, ReasonFor(code), body);
                }
                case "check-update": {
                    if (!string.IsNullOrEmpty(finding) || !string.IsNullOrEmpty(sinceRaw) || port.HasValue)
                        return Reply(400, "Bad Request", ErrorBody("unexpected_fields"));
                    var (code, body) = await coordinator.ExecuteHostCommandAsync("check-update", gameSlug, region, null, apply: false, failIfBusy: true, ct);
                    return Reply(code, ReasonFor(code), body);
                }
                default:
                    return Reply(400, "Bad Request", ErrorBody("invalid_command"));
            }
        }
    }

    private static bool TryReadString(JsonElement obj, string name, out string? value) {
        value = null;
        if (!obj.TryGetProperty(name, out var prop)) return false;
        if (prop.ValueKind != JsonValueKind.String) return false;
        value = prop.GetString();
        return true;
    }

    private static bool TryReadOptionalString(JsonElement obj, string name, out string? value) {
        value = null;
        if (!obj.TryGetProperty(name, out var prop) || prop.ValueKind == JsonValueKind.Null) return true;
        if (prop.ValueKind != JsonValueKind.String) return false;
        value = prop.GetString();
        return true;
    }

    private static bool TryGetHeader(IReadOnlyDictionary<string, string> headers, string key, out string value) {
        foreach (var (k, v) in headers) {
            if (string.Equals(k, key, StringComparison.OrdinalIgnoreCase)) {
                value = v;
                return true;
            }
        }
        value = "";
        return false;
    }

    private static (string Path, IReadOnlyDictionary<string, string> Query) SplitPathAndQuery(string rawTarget) {
        if (string.IsNullOrEmpty(rawTarget)) return ("/", new Dictionary<string, string>());
        var qIndex = rawTarget.IndexOf('?');
        var path = qIndex >= 0 ? rawTarget[..qIndex] : rawTarget;
        var query = new Dictionary<string, string>(StringComparer.Ordinal);
        if (qIndex >= 0 && qIndex + 1 < rawTarget.Length) {
            foreach (var part in rawTarget[(qIndex + 1)..].Split('&', StringSplitOptions.RemoveEmptyEntries)) {
                var eq = part.IndexOf('=');
                var k = Uri.UnescapeDataString(eq >= 0 ? part[..eq] : part);
                var v = eq >= 0 ? Uri.UnescapeDataString(part[(eq + 1)..]) : "";
                if (k.Length > 0 && query.Count < 16)
                    query[k] = v;
            }
        }
        return (path, query);
    }

    private static OperatorHttpResponse RateLimitedReply() =>
        Reply(429, "Too Many Requests", ErrorBody("rate_limited"),
            new Dictionary<string, string> { ["Retry-After"] = "5" });

    private static JsonObject ErrorBody(string error, string? detail = null) {
        var obj = new JsonObject {
            ["schema"] = 1,
            ["ok"] = false,
            ["error"] = error,
        };
        if (!string.IsNullOrEmpty(detail))
            obj["detail"] = PayloadSanitizer.RedactText(detail, 200);
        return obj;
    }

    private static OperatorHttpResponse Reply(int statusCode, string reason, JsonObject body, IReadOnlyDictionary<string, string>? extraHeaders = null) =>
        new(statusCode, reason, body, extraHeaders);

    private static string ReasonFor(int code) => code switch {
        200 => "OK",
        202 => "Accepted",
        400 => "Bad Request",
        401 => "Unauthorized",
        404 => "Not Found",
        405 => "Method Not Allowed",
        409 => "Conflict",
        413 => "Payload Too Large",
        415 => "Unsupported Media Type",
        429 => "Too Many Requests",
        504 => "Gateway Timeout",
        _ => "Error",
    };
}

// Strict IPv4 loopback-only (127.0.0.1) HTTP/1.1 listener for Cloudflare Tunnel + Access operator control.
public sealed class LoopbackOperatorServer : IDisposable {
    public const int MaxConcurrentConnections = 16;
    public static readonly TimeSpan SocketReadTimeout = TimeSpan.FromSeconds(5);

    private readonly TcpListener listener;
    private readonly OperatorApiHandler handler;
    private readonly SemaphoreSlim connectionSlots = new(MaxConcurrentConnections, MaxConcurrentConnections);
    private readonly System.Collections.Concurrent.ConcurrentDictionary<int, Task> activeClientTasks = new();
    private int nextClientId;
    private readonly CancellationTokenSource stopCts = new();
    private Task? acceptLoopTask;
    private bool disposed;

    public LoopbackOperatorServer(string bindHost, int port, OperatorApiHandler handler) {
        ValidateLoopbackBind(bindHost);
        if (port is < 0 or > 65535)
            throw new ArgumentOutOfRangeException(nameof(port), "Port must be 0 to 65535.");
        this.handler = handler;
        listener = new TcpListener(IPAddress.Loopback, port);
    }

    public int BoundPort { get; private set; }

    // Strictly refuses anything other than literal IPv4 loopback 127.0.0.1.
    public static void ValidateLoopbackBind(string? bindHost) {
        if (!string.Equals(bindHost, "127.0.0.1", StringComparison.Ordinal))
            throw new ArgumentException("Operator HTTP API strictly enforces loopback bind '127.0.0.1'; refused '" + (bindHost ?? "<null>") + "'.", nameof(bindHost));
    }

    public void Start() {
        ObjectDisposedException.ThrowIf(disposed, this);
        listener.Start();
        BoundPort = ((IPEndPoint)listener.LocalEndpoint).Port;
        acceptLoopTask = Task.Run(() => AcceptLoopAsync(stopCts.Token));
    }

    private async Task AcceptLoopAsync(CancellationToken ct) {
        while (!ct.IsCancellationRequested) {
            TcpClient client;
            try {
                client = await listener.AcceptTcpClientAsync(ct);
            } catch (OperationCanceledException) {
                break;
            } catch (ObjectDisposedException) {
                break;
            } catch (SocketException) when (ct.IsCancellationRequested) {
                break;
            }

            if (!await connectionSlots.WaitAsync(0, CancellationToken.None)) {
                client.Dispose();
                continue;
            }

            var clientId = Interlocked.Increment(ref nextClientId);
            Task clientTask = null!;
            clientTask = Task.Run(async () => {
                try {
                    await ServeClientAsync(client, ct);
                } finally {
                    client.Dispose();
                    activeClientTasks.TryRemove(clientId, out _);
                    try { connectionSlots.Release(); } catch (ObjectDisposedException) { }
                }
            }, CancellationToken.None);
            activeClientTasks[clientId] = clientTask;
            if (clientTask.IsCompleted)
                activeClientTasks.TryRemove(clientId, out _);
        }
    }

    private async Task ServeClientAsync(TcpClient client, CancellationToken daemonCt) {
        if (client.Client.RemoteEndPoint is not IPEndPoint remote || !IPAddress.IsLoopback(remote.Address))
            return;

        using var readCts = CancellationTokenSource.CreateLinkedTokenSource(daemonCt);
        readCts.CancelAfter(SocketReadTimeout);
        var ct = readCts.Token;

        await using var stream = client.GetStream();
        OperatorHttpResponse response;
        try {
            var parsed = await ReadHttpRequestAsync(stream, ct);
            if (parsed.ErrorResponse != null) {
                response = parsed.ErrorResponse;
            } else {
                response = await handler.HandleAsync(parsed.Request!, daemonCt);
            }
        } catch (OperationCanceledException) {
            return;
        } catch (IOException) {
            return;
        } catch (Exception) {
            response = new OperatorHttpResponse(500, "Internal Server Error", new JsonObject {
                ["schema"] = 1,
                ["ok"] = false,
                ["error"] = "internal_error",
            });
        }

        try {
            await WriteHttpResponseAsync(stream, response, daemonCt);
            try { client.Client.Shutdown(SocketShutdown.Send); } catch (Exception) { }
            // Drain up to 16 KiB / 150 ms so closing an early-rejected request sends FIN instead of TCP RST.
            using var drainCts = CancellationTokenSource.CreateLinkedTokenSource(daemonCt);
            drainCts.CancelAfter(TimeSpan.FromMilliseconds(150));
            var discard = new byte[4096];
            var drained = 0;
            while (drained < 16 * 1024) {
                var n = await stream.ReadAsync(discard, drainCts.Token);
                if (n <= 0) break;
                drained += n;
            }
        } catch (Exception) { }
    }

    private static async Task<(OperatorHttpRequest? Request, OperatorHttpResponse? ErrorResponse)> ReadHttpRequestAsync(
            NetworkStream stream, CancellationToken ct) {
        var headerBuf = new byte[OperatorApiHandler.MaxHeaderBytes + 1];
        var totalRead = 0;
        var headerEnd = -1;

        while (headerEnd < 0) {
            if (totalRead >= headerBuf.Length) {
                return (null, new OperatorHttpResponse(431, "Request Header Fields Too Large", new JsonObject {
                    ["schema"] = 1, ["ok"] = false, ["error"] = "headers_too_large",
                }));
            }
            var n = await stream.ReadAsync(headerBuf.AsMemory(totalRead, headerBuf.Length - totalRead), ct);
            if (n == 0)
                return (null, new OperatorHttpResponse(400, "Bad Request", new JsonObject {
                    ["schema"] = 1, ["ok"] = false, ["error"] = "bad_request",
                }));
            totalRead += n;
            headerEnd = FindHeaderTerminator(headerBuf.AsSpan(0, totalRead));
        }

        var headerText = Encoding.ASCII.GetString(headerBuf, 0, headerEnd);
        var lines = headerText.Split("\r\n");
        if (lines.Length == 0)
            return (null, BadRequest("malformed_request_line"));

        var reqParts = lines[0].Split(' ');
        if (reqParts.Length != 3 || !reqParts[2].StartsWith("HTTP/1.", StringComparison.Ordinal))
            return (null, BadRequest("malformed_request_line"));

        var method = reqParts[0];
        var target = reqParts[1];
        var headers = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);
        for (var i = 1; i < lines.Length; i++) {
            if (lines[i].Length == 0) continue;
            var colon = lines[i].IndexOf(':');
            if (colon <= 0) return (null, BadRequest("malformed_header"));
            var name = lines[i][..colon].Trim();
            var val = lines[i][(colon + 1)..].Trim();
            headers[name] = val;
        }

        if (headers.ContainsKey("Transfer-Encoding"))
            return (null, new OperatorHttpResponse(411, "Length Required", new JsonObject {
                ["schema"] = 1, ["ok"] = false, ["error"] = "chunked_not_supported",
            }));

        var contentLength = 0;
        if (headers.TryGetValue("Content-Length", out var rawLen)) {
            if (!int.TryParse(rawLen, NumberStyles.None, CultureInfo.InvariantCulture, out contentLength) || contentLength < 0)
                return (null, BadRequest("invalid_content_length"));
            if (contentLength > OperatorApiHandler.MaxBodyBytes) {
                return (null, new OperatorHttpResponse(413, "Payload Too Large", new JsonObject {
                    ["schema"] = 1, ["ok"] = false, ["error"] = "payload_too_large",
                }));
            }
        }

        var bodyStart = headerEnd + 4;
        var alreadyBuffered = totalRead - bodyStart;
        var body = new byte[contentLength];
        if (contentLength > 0) {
            var copyCount = Math.Min(alreadyBuffered, contentLength);
            if (copyCount > 0)
                Array.Copy(headerBuf, bodyStart, body, 0, copyCount);
            var remaining = contentLength - copyCount;
            var offset = copyCount;
            while (remaining > 0) {
                var n = await stream.ReadAsync(body.AsMemory(offset, remaining), ct);
                if (n == 0) return (null, BadRequest("truncated_body"));
                offset += n;
                remaining -= n;
            }
        }

        return (new OperatorHttpRequest(method, target, headers, body), null);
    }

    private static int FindHeaderTerminator(ReadOnlySpan<byte> span) {
        for (var i = 0; i <= span.Length - 4; i++) {
            if (span[i] == (byte)'\r' && span[i + 1] == (byte)'\n' && span[i + 2] == (byte)'\r' && span[i + 3] == (byte)'\n')
                return i;
        }
        return -1;
    }

    private static OperatorHttpResponse BadRequest(string code) =>
        new(400, "Bad Request", new JsonObject { ["schema"] = 1, ["ok"] = false, ["error"] = code });

    private static async Task WriteHttpResponseAsync(NetworkStream stream, OperatorHttpResponse response, CancellationToken ct) {
        var payload = Encoding.UTF8.GetBytes(response.Body.ToJsonString());
        var sb = new StringBuilder(256);
        sb.Append("HTTP/1.1 ").Append(response.StatusCode).Append(' ').Append(response.ReasonPhrase).Append("\r\n");
        sb.Append("Content-Type: application/json; charset=utf-8\r\n");
        sb.Append("Content-Length: ").Append(payload.Length).Append("\r\n");
        sb.Append("Cache-Control: no-store\r\n");
        sb.Append("X-Content-Type-Options: nosniff\r\n");
        sb.Append("Connection: close\r\n");
        if (response.ExtraHeaders != null) {
            foreach (var (k, v) in response.ExtraHeaders) {
                if (k.IndexOfAny(['\r', '\n']) < 0 && v.IndexOfAny(['\r', '\n']) < 0)
                    sb.Append(k).Append(": ").Append(v).Append("\r\n");
            }
        }
        sb.Append("\r\n");
        var headerBytes = Encoding.ASCII.GetBytes(sb.ToString());
        await stream.WriteAsync(headerBytes, ct);
        await stream.WriteAsync(payload, ct);
        await stream.FlushAsync(ct);
    }

    public void Dispose() {
        if (disposed) return;
        disposed = true;
        stopCts.Cancel();
        try { listener.Stop(); } catch (Exception) { }
        if (acceptLoopTask != null) {
            try { acceptLoopTask.Wait(TimeSpan.FromSeconds(2)); } catch (Exception) { }
        }
        var pending = activeClientTasks.Values.ToArray();
        if (pending.Length > 0) {
            try { Task.WaitAll(pending, TimeSpan.FromSeconds(15)); } catch (Exception) { }
        }
        stopCts.Dispose();
        connectionSlots.Dispose();
    }
}
