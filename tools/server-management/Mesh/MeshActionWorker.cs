using System.ComponentModel;
using System.Net.Sockets;
using System.Text.Json;
using System.Text.Json.Nodes;
using Civ13.ServerManagement.Manager;

namespace Civ13.ServerManagement.Mesh;

public enum MeshWorkKind { Idle, Handled, Refused, Error }

public sealed record MeshWorkOutcome(MeshWorkKind Kind, string? RequestId = null, string? Detail = null, int? Exit = null, bool TimedOut = false);

// Polls the local rigmesh node (bsm.next), independently re-authorizes every incoming remote action against
// MeshActionPolicy + intersected peer scopes + local region ownership, constructs safe local argv through
// HostPaths.Argv, runs the bounded IHostRunner, and replies through bsm.reply.
public sealed class MeshActionWorker(
    IMeshClient mesh,
    IHostRunner runner,
    HostPaths paths,
    IReadOnlySet<string>? allowedScopes = null,
    IReadOnlySet<string>? localRegions = null,
    TimeSpan? pollWait = null) {

    public const int MaxStderrChars = 4096;
    private readonly IReadOnlySet<string> allowed = allowedScopes ?? MeshScopes.All;
    private readonly TimeSpan wait = pollWait ?? TimeSpan.FromSeconds(15);

    public async Task<MeshWorkOutcome> StepOnce(CancellationToken ct = default) {
        var next = await mesh.Request("bsm.next", new JsonObject {
            ["timeout_ms"] = (int)Math.Clamp(wait.TotalMilliseconds, 100, 60000),
        }, ct: ct);
        if (!next.Ok) return new MeshWorkOutcome(MeshWorkKind.Error, Detail: next.Error ?? "bsm.next failed");
        if (next.Header["empty"] is JsonValue empty && empty.TryGetValue<bool>(out var isEmpty) && isEmpty)
            return new MeshWorkOutcome(MeshWorkKind.Idle);

        JsonObject req;
        if (next.Header["request"] is JsonObject nested) req = nested;
        else if (next.Header.ContainsKey("request_id")) req = next.Header;
        else return new MeshWorkOutcome(MeshWorkKind.Idle);

        var requestId = ReadText(req, "request_id");
        if (requestId == null || !MeshActionPolicy.RequestId.IsMatch(requestId))
            return new MeshWorkOutcome(MeshWorkKind.Error, Detail: "bsm.next returned missing or invalid request_id");

        var script = ReadText(req, "script") ?? "";
        var region = ReadText(req, "region");
        var confirmed = req["confirmed"] is JsonValue c && c.TryGetValue<bool>(out var cb) && cb;
        var receiptId = ReadText(req, "receipt_id");
        int? timeoutMs = req["timeout_ms"] is JsonValue tm && tm.TryGetValue<int>(out var tv) ? tv : null;

        if (!TryReadStrings(req, "args", out var args))
            return await Refuse(requestId, "args must be an array of strings", ct);
        if (!TryReadOptionalStrings(req, "scopes", out var peerScopes))
            return await Refuse(requestId, "scopes must be an array of strings", ct);

        var effectiveScopes = new HashSet<string>(StringComparer.Ordinal);
        foreach (var scope in peerScopes) {
            if (allowed.Contains(scope)) effectiveScopes.Add(scope);
        }

        var verdict = MeshActionPolicy.Authorize(script, region, args, effectiveScopes, confirmed, receiptId);
        if (!verdict.Allowed)
            return await Refuse(requestId, verdict.Refusal ?? "action refused", ct);

        if (verdict.Region != null) {
            if (localRegions == null)
                return await Refuse(requestId, "local region ownership is unavailable on this host", ct);
            if (!localRegions.Contains(verdict.Region))
                return await Refuse(requestId, "region " + verdict.Region + " is not owned by this host", ct);
        }

        if (verdict.Script == Scripts.Gaia && string.IsNullOrWhiteSpace(paths.GaiaConfig))
            return await Refuse(requestId, "gaia_host config is not configured on this host", ct);

        var execArgs = verdict.Script == Scripts.Group && verdict.Verb == "clear-travel-hold"
            ? [.. args, "--apply"]
            : args.ToArray();
        var argv = paths.Argv(verdict.Script!, verdict.Region ?? "", execArgs);
        if (argv == null)
            return await Refuse(requestId, "could not build local argv for " + verdict.Script + " " + (verdict.Region ?? ""), ct);

        var ceiling = Limits.For(verdict.Verb!);
        var limit = timeoutMs is >= 1000
            ? TimeSpan.FromMilliseconds(Math.Min(timeoutMs.Value, ceiling.TotalMilliseconds))
            : ceiling;

        HostReply hostReply;
        var uncertainOutcome = false;
        try { hostReply = await runner.Run(verdict.Script!, argv, limit, ct); }
        catch (Exception e) when (e is not OperationCanceledException) {
            uncertainOutcome = true;
            hostReply = new HostReply(-1, null, e.Message, TimedOut: true);
        }
        var stderr = Truncate(hostReply.Stderr ?? "", MaxStderrChars);
        var controlLine = hostReply.Json is { } json
            ? json.GetRawText()
            : JsonSerializer.Serialize(new {
                ok = false,
                uncertain = uncertainOutcome || hostReply.TimedOut,
                error = uncertainOutcome
                    ? "action outcome uncertain: " + (stderr.Length > 0 ? Truncate(stderr, 512) : "runner exception")
                    : (hostReply.TimedOut ? "timed out" : (stderr.Length > 0 ? Truncate(stderr, 512) : "no answer from host script")),
            });

        var detail = $"{verdict.Script} {verdict.Verb}" + (verdict.Region != null ? " " + verdict.Region : "");
        var replyFields = new JsonObject {
            ["request_id"] = requestId,
            ["ok"] = !hostReply.TimedOut && !uncertainOutcome && hostReply.Json != null,
            ["exit"] = hostReply.Exit,
            ["timed_out"] = hostReply.TimedOut,
            ["control_line"] = controlLine,
            ["stderr"] = stderr,
        };
        if (uncertainOutcome)
            replyFields["uncertain"] = true;
        var delivered = await mesh.Request("bsm.reply", replyFields, ct: ct);
        if (!delivered.Ok)
            return new MeshWorkOutcome(MeshWorkKind.Error, requestId, $"reply delivery failed for {detail}: {delivered.Error ?? "bsm.reply rejected"}", hostReply.Exit, hostReply.TimedOut);

        return new MeshWorkOutcome(MeshWorkKind.Handled, requestId, detail, hostReply.Exit, hostReply.TimedOut);
    }

    public async Task RunAsync(CancellationToken ct, Action<MeshWorkOutcome>? onOutcome = null, TimeSpan? errorBackoff = null) {
        var backoff = errorBackoff ?? TimeSpan.FromSeconds(2);
        while (!ct.IsCancellationRequested) {
            MeshWorkOutcome outcome;
            try {
                outcome = await StepOnce(ct);
            } catch (OperationCanceledException) when (ct.IsCancellationRequested) {
                break;
            } catch (Exception e) when (e is IOException or TimeoutException or SocketException or InvalidDataException or Win32Exception or InvalidOperationException or UnauthorizedAccessException) {
                outcome = new MeshWorkOutcome(MeshWorkKind.Error, Detail: e.Message);
            }
            onOutcome?.Invoke(outcome);
            if (outcome.Kind == MeshWorkKind.Error) {
                try { await Task.Delay(backoff, ct); }
                catch (OperationCanceledException) when (ct.IsCancellationRequested) { break; }
            }
        }
    }

    private async Task<MeshWorkOutcome> Refuse(string requestId, string reason, CancellationToken ct) {
        var controlLine = JsonSerializer.Serialize(new { ok = false, refused = reason });
        var delivered = await mesh.Request("bsm.reply", new JsonObject {
            ["request_id"] = requestId,
            ["ok"] = false,
            ["exit"] = 1,
            ["timed_out"] = false,
            ["refused"] = reason,
            ["control_line"] = controlLine,
        }, ct: ct);
        if (!delivered.Ok)
            return new MeshWorkOutcome(MeshWorkKind.Error, requestId, $"refusal reply delivery failed ({reason}): {delivered.Error ?? "bsm.reply rejected"}", 1, false);
        return new MeshWorkOutcome(MeshWorkKind.Refused, requestId, reason, 1, false);
    }

    private static string? ReadText(JsonObject obj, string name) =>
        obj[name] is JsonValue v && v.TryGetValue<string>(out var s) ? s : null;

    private static bool TryReadStrings(JsonObject obj, string name, out List<string> values) {
        values = [];
        if (obj[name] is not JsonArray arr) return false;
        foreach (var item in arr) {
            if (item is not JsonValue v || !v.TryGetValue<string>(out var s)) return false;
            values.Add(s);
        }
        return true;
    }

    private static bool TryReadOptionalStrings(JsonObject obj, string name, out List<string> values) {
        values = [];
        if (obj[name] is null) return true;
        return TryReadStrings(obj, name, out values);
    }

    private static string Truncate(string value, int max) => value.Length <= max ? value : value[..max];
}
