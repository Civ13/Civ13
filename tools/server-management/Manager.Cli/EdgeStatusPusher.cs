using System.Net.Http.Headers;
using System.Text;
using System.Text.Json;
using System.Text.Json.Nodes;

namespace Civ13.ServerManagement.Manager.Cli;

public sealed record StatusPushResult(bool Ok, int StatusCode, string? Error, DateTimeOffset Timestamp);

public interface IStatusPushTransport {
    Task<StatusPushResult> SendAsync(HttpMethod method, Uri endpoint, string statusToken, byte[] utf8Payload, CancellationToken ct);
}

public sealed class HttpStatusPushTransport : IStatusPushTransport, IDisposable {
    public static readonly TimeSpan DefaultTimeout = TimeSpan.FromSeconds(10);
    private readonly HttpClient client;

    public HttpStatusPushTransport(TimeSpan? timeout = null) {
        var handler = new SocketsHttpHandler {
            // Never follow redirects when sending X-Status-Token.
            AllowAutoRedirect = false,
            PooledConnectionLifetime = TimeSpan.FromMinutes(5),
        };
        client = new HttpClient(handler, disposeHandler: true) {
            Timeout = timeout ?? DefaultTimeout,
        };
        client.DefaultRequestHeaders.UserAgent.ParseAdd("Civ13-BSM-Manager/1.0");
    }

    public async Task<StatusPushResult> SendAsync(HttpMethod method, Uri endpoint, string statusToken, byte[] utf8Payload, CancellationToken ct) {
        var now = DateTimeOffset.UtcNow;
        try {
            using var request = new HttpRequestMessage(method, endpoint);
            request.Headers.TryAddWithoutValidation("X-Status-Token", statusToken);
            request.Content = new ByteArrayContent(utf8Payload);
            request.Content.Headers.ContentType = new MediaTypeHeaderValue("application/json") { CharSet = "utf-8" };

            using var response = await client.SendAsync(request, HttpCompletionOption.ResponseHeadersRead, ct);
            var code = (int)response.StatusCode;
            var ok = code is >= 200 and < 300;
            return new StatusPushResult(ok, code, ok ? null : "http_" + code, now);
        } catch (OperationCanceledException) when (!ct.IsCancellationRequested) {
            return new StatusPushResult(false, 0, "timeout", now);
        } catch (HttpRequestException e) {
            return new StatusPushResult(false, 0, PayloadSanitizer.RedactText(e.GetType().Name, 64), now);
        }
    }

    public void Dispose() => client.Dispose();
}

// Periodically pushes a <= 64 KiB public discovery/status JSON document to Cloudflare Worker /status.json.
public sealed class EdgeStatusPusher {
    public const int MaxEdgePayloadBytes = 64 * 1024;
    private readonly Uri endpoint;
    private readonly string tokenFilePath;
    private readonly HttpMethod method;
    private readonly IStatusPushTransport transport;
    private readonly IClock clock;
    private StatusPushResult? lastResult;

    public EdgeStatusPusher(Uri endpoint, string tokenFilePath, HttpMethod method, IStatusPushTransport transport, IClock clock) {
        ValidateEndpoint(endpoint);
        if (method != HttpMethod.Put && method != HttpMethod.Post)
            throw new ArgumentException("Edge status push method must be PUT or POST.", nameof(method));
        // Validate token file immediately on construction so misconfigurations fail fast at startup.
        _ = PayloadSanitizer.ReadSecretTokenFile(tokenFilePath, "--status-token-file");

        this.endpoint = endpoint;
        this.tokenFilePath = Path.GetFullPath(tokenFilePath);
        this.method = method;
        this.transport = transport;
        this.clock = clock;
    }

    public StatusPushResult? LastResult => Volatile.Read(ref lastResult);

    public static Uri ParseAndValidateUrl(string rawUrl) {
        if (!Uri.TryCreate(rawUrl, UriKind.Absolute, out var uri))
            throw new ArgumentException("--status-push-url must be an absolute URL.");
        ValidateEndpoint(uri);
        return uri;
    }

    public static void ValidateEndpoint(Uri uri) {
        if (!string.IsNullOrEmpty(uri.UserInfo))
            throw new ArgumentException("--status-push-url must not embed credentials in userinfo.");
        if (string.Equals(uri.Scheme, Uri.UriSchemeHttps, StringComparison.OrdinalIgnoreCase))
            return;
        // Plain HTTP is refused everywhere except strict IPv4 loopback 127.0.0.1 for local integration tests.
        if (string.Equals(uri.Scheme, Uri.UriSchemeHttp, StringComparison.OrdinalIgnoreCase) &&
            string.Equals(uri.Host, "127.0.0.1", StringComparison.Ordinal))
            return;
        throw new ArgumentException("--status-push-url must use https:// (plain http:// is only allowed to 127.0.0.1).");
    }

    public async Task<StatusPushResult> PushAsync(JsonObject publicPayload, CancellationToken ct) {
        var now = clock.Now;
        string token;
        try {
            token = PayloadSanitizer.ReadSecretTokenFile(tokenFilePath, "--status-token-file");
        } catch (Exception e) when (e is IOException or InvalidDataException or UnauthorizedAccessException) {
            var fail = new StatusPushResult(false, 0, "token_file_invalid", now);
            Volatile.Write(ref lastResult, fail);
            return fail;
        }

        var bytes = SerializeBoundedPublicPayload(publicPayload);
        var result = await transport.SendAsync(method, endpoint, token, bytes, ct);
        var recorded = result with { Timestamp = now };
        Volatile.Write(ref lastResult, recorded);
        return recorded;
    }

    public static byte[] SerializeBoundedPublicPayload(JsonObject payload) {
        var json = payload.ToJsonString();
        var bytes = Encoding.UTF8.GetBytes(json);
        if (bytes.Length <= MaxEdgePayloadBytes)
            return bytes;

        // If a host has huge world lists that push past 64 KiB, drop per-game world detail arrays while keeping game summaries.
        var trimmed = (JsonObject)payload.DeepClone();
        if (trimmed["games"] is JsonArray games) {
            foreach (var item in games) {
                if (item is JsonObject gameObj)
                    gameObj.Remove("worlds");
            }
        }
        trimmed["truncated"] = true;
        bytes = Encoding.UTF8.GetBytes(trimmed.ToJsonString());
        if (bytes.Length > MaxEdgePayloadBytes)
            throw new InvalidDataException($"Edge status payload exceeds {MaxEdgePayloadBytes} bytes even after trimming.");
        return bytes;
    }

    public JsonObject HealthSnapshot() {
        var last = LastResult;
        return new JsonObject {
            ["enabled"] = true,
            ["method"] = method.Method,
            ["last_attempt_at"] = last?.Timestamp.ToString("o"),
            ["last_ok"] = last?.Ok,
            ["last_status_code"] = last?.StatusCode,
            ["last_error"] = last?.Error,
        };
    }
}
