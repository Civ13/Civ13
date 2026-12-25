using System.Net;
using System.Net.Sockets;
using System.Security.Cryptography;
using System.Text;
using System.Text.Json;
using System.Text.Json.Nodes;
using System.Text.RegularExpressions;

namespace Civ13.Launcher.WebPanel;

// The operator page's backend (phase 2: reads only). The launcher asks a region's world itself, over a loopback
// Topic request as the group's limited "panel" agent (Civ13 shard_group.py writes its line and <root>/panel-token.txt),
// and names the phone in the request's actor field so the world's log says who looked. The phone never sees the
// token, a port or a path; it sends a region id, one of the read actions below and checked arguments.
//
// Guards:
// - Only phones the desktop marked Operator (PanelDevice.Operator) reach this.
// - Reads only: status, players, inspect, get_vars, find. No globals and no client objects, so config values and
//   players' addresses stay on the PC.
// - The world locks 127.0.0.1 out for 10 minutes after 5 failed sign-ins, which would also lock out every other tool on
//   the host. The first "unauthorized" or "locked_out" stops all operator requests to that region until panel-token.txt
//   changes (the next config apply or daily update) or the launcher restarts.
// - At most ReadsPerMinute reads per phone.
public interface IPanelOperator {
    Task<PanelResponse> Operator(PanelDevice device, JsonObject body);
}

public delegate Task<string> OperatorTransport(int port, string query, CancellationToken token);

public sealed partial class PanelOperator {
    public const string Agent = "panel";
    public const string TokenFile = "panel-token.txt";
    public const int ReadsPerMinute = 60;
    public static readonly TimeSpan Timeout = TimeSpan.FromSeconds(10);
    public static readonly string[] Reads = ["status", "players", "inspect", "get_vars", "find"];
    // Types whose values never go to a phone, even read-only.
    private static readonly string[] HiddenTypes = ["/client", "/datum/configuration", "/datum/agent_control", "/datum/agent_identity", "/datum/admins"];

    private readonly HostProfile host;
    private readonly OperatorTransport transport;
    private readonly Func<DateTimeOffset> now;
    private readonly TextWriter? log;
    private readonly object gate = new();
    private readonly Dictionary<string, Queue<DateTimeOffset>> reads = [];
    private readonly Dictionary<string, (DateTimeOffset TokenTime, string Why)> halted = [];

    public PanelOperator(HostProfile host, OperatorTransport? transport = null, Func<DateTimeOffset>? clock = null, TextWriter? log = null) {
        this.host = host;
        this.transport = transport ?? Topic;
        now = clock ?? (() => DateTimeOffset.UtcNow);
        this.log = log;
    }

    [GeneratedRegex(@"^(\[0x[0-9a-fA-F]{1,10}\]|ckey:[a-z0-9]{1,30}|turf:\d{1,4},\d{1,4},\d{1,3})$")]
    private static partial Regex TargetPattern();
    [GeneratedRegex(@"^/[a-z0-9_/]{1,120}$")]
    private static partial Regex TypePattern();
    [GeneratedRegex(@"^[A-Za-z_][A-Za-z0-9_]{0,63}$")]
    private static partial Regex VarPattern();

    // The regions the page can pick, with the world's port kept here.
    public IReadOnlyList<(string Id, string Name, int Port)> Regions() {
        if (host.Control?.Group is not { } group) return [];
        try {
            return [.. LocalHosting.GroupRegions(group).Where(region => region.Port is > 0 and < 65536).Select(region => (region.Id, region.Name, region.Port))];
        } catch (Exception e) when (e is IOException or UnauthorizedAccessException or JsonException or InvalidDataException) { return []; }
    }

    public JsonObject RegionList() => new() {
        ["regions"] = new JsonArray([.. Regions().Select(region => (JsonNode)new JsonObject {
            ["id"] = region.Id, ["name"] = region.Name, ["stopped"] = Halted(region.Id) is { } why ? why : null,
        })]),
    };

    public async Task<PanelResponse> Read(PanelDevice device, JsonObject body) {
        if (!device.Operator) return PanelResponse.Error(403, "This phone does not have the operator page. Turn it on in the launcher on the PC.");
        if (Text(body, "region", 32) is not { } regionId || Text(body, "action", 16) is not { } action || !Reads.Contains(action))
            return PanelResponse.Error(400, "Send a region and one of: " + string.Join(", ", Reads) + ".");
        if (Regions().FirstOrDefault(region => region.Id == regionId) is not { Port: > 0 } region) return PanelResponse.Error(404, "No such region.");
        if (Arguments(action, body["args"] as JsonObject) is not { } args) return PanelResponse.Error(400, "Those details are not valid for " + action + ".");
        if (Halted(regionId) is { } stopped) return PanelResponse.Error(409, stopped);
        if (!Allow(reads, device.Id, ReadsPerMinute)) return PanelResponse.Error(429, "Too many lookups from this phone. Wait a minute.");
        var (error, result) = await Ask(device, region, action, args);
        if (error != null) return error;
        return PanelResponse.Json(200, new JsonObject { ["region"] = regionId, ["action"] = action, ["result"] = result });
    }

    // One request to a region's world as the panel agent. Returns an error answer for the phone, or the result.
    private async Task<(PanelResponse? Error, JsonNode? Result)> Ask(PanelDevice device, (string Id, string Name, int Port) region, string action, JsonObject args) {
        if (Token() is not { } token) return (PanelResponse.Error(409, "The worlds have no key for the phone panel yet. The next daily update or a config apply on the PC writes it."), null);
        var requestId = Convert.ToHexString(RandomNumberGenerator.GetBytes(16)).ToLowerInvariant();
        var query = "?" + string.Join("&", new[] {
            ("agent_control", "1"), ("agent", Agent), ("token", token), ("action", action), ("args", args.ToJsonString()),
            ("request_id", requestId), ("actor", device.Name + " phone"),
        }.Select(pair => pair.Item1 + "=" + Uri.EscapeDataString(pair.Item2)));
        string reply;
        try {
            using var cancel = new CancellationTokenSource(Timeout);
            reply = await transport(region.Port, query, cancel.Token);
        } catch (Exception e) when (e is IOException or SocketException or OperationCanceledException) {
            return (PanelResponse.Error(502, region.Name + " did not answer. It may be stopped, asleep or busy."), null);
        }
        JsonObject answer;
        try {
            if (JsonNode.Parse(reply) is not JsonObject parsed) return (PanelResponse.Error(502, "The world's answer was not readable."), null);
            answer = parsed;
        } catch (JsonException) {
            return (PanelResponse.Error(502, "The world's answer was not readable."), null);
        }
        if (answer.TryGetPropertyValue("request_id", out var reqNode) && reqNode is not null
                && (reqNode is not JsonValue reqVal || !reqVal.TryGetValue<string>(out var echoed) || echoed != requestId))
            return (PanelResponse.Error(502, "The world's answer was for another request."), null);
        if (answer["ok"] is not JsonValue ok || !ok.TryGetValue<bool>(out var fine) || !fine) {
            var code = answer["error"] is JsonValue error && error.TryGetValue<string>(out var text) ? text : "failed";
            if (code is "unauthorized" or "locked_out") {
                Halt(region.Id, code == "locked_out"
                    ? "This world has locked out loopback sign-ins for a while. Operator lookups stay off until the PC's key changes or the launcher restarts."
                    : "This world refused the phone panel's key. Lookups stay off until the next daily update or a config apply writes the key, or the launcher restarts.");
                log?.WriteLine($"Panel operator: {region.Name} answered {code}; lookups there are off until the key changes.");
                return (PanelResponse.Error(409, Halted(region.Id)!), null);
            }
            var detail = answer["detail"] is JsonValue more && more.TryGetValue<string>(out var said) ? said : "";
            return (PanelResponse.Error(code is "not_found" or "bad_target" ? 404 : 409, Explain(code, detail)), null);
        }
        var result = answer["result"]?.DeepClone();
        if (Hidden(result)) return (PanelResponse.Error(403, "That object's values stay on the PC."), null);
        return (null, result);
    }

    // ---- Changing one value (phase 3) ----
    // The phone asks to change one value: the panel reads the value now and answers with a question and a confirmation
    // (60 seconds, one per phone). On confirm it reads the value again and refuses if it changed since the phone saw it,
    // sends one set_var (the world logs old and new under "AGENT panel (<phone> phone)"), reads it back and writes a
    // receipt. Only plain values (numbers, short text, nothing) are set from the phone, at most WritesPerMinute a minute.

    public const int WritesPerMinute = 10;
    public const int MaxText = 200;
    public static readonly TimeSpan ConfirmFor = TimeSpan.FromSeconds(60);
    // Never changed from the phone, on top of the world's own locked and protected names.
    private static readonly string[] NeverSet = ["ckey", "key", "client", "computer_id", "address", "lastKnownIP", "holder", "vars", "type", "parent_type",
        "tag", "gc_destroyed", "loc", "locs", "contents", "x", "y", "z", "token", "password"];
    private readonly Dictionary<string, Queue<DateTimeOffset>> writes = [];
    private readonly Dictionary<string, PendingChange> pending = [];
    private PanelReceipts? receipts;

    private sealed record PendingChange(string Token, (string Id, string Name, int Port) Region, string Target, string Name, JsonNode? Value,
        string Before, string Label, DateTimeOffset Expires);

    public PanelOperator WithReceipts(PanelReceipts store) { receipts = store; return this; }

    // A plain value for set_var, or false when the phone sent anything else.
    public static bool PlainValue(JsonNode? value, out JsonNode? plain) {
        plain = null;
        if (value is null) return true;
        if (value is not JsonValue item) return false;
        if (item.TryGetValue<double>(out var number)) {
            if (!double.IsFinite(number) || Math.Abs(number) > 1e15) return false;
            plain = JsonValue.Create(number);
            return true;
        }
        if (item.TryGetValue<string>(out var text) && text.Length <= MaxText && !text.Any(char.IsControl)) {
            plain = JsonValue.Create(text);
            return true;
        }
        return false;
    }

    public async Task<PanelResponse> PrepareChange(PanelDevice device, JsonObject body) {
        if (!device.Operator) return PanelResponse.Error(403, "This phone does not have the operator page. Turn it on in the launcher on the PC.");
        if (Text(body, "region", 32) is not { } regionId || Regions().FirstOrDefault(region => region.Id == regionId) is not { Port: > 0 } region)
            return PanelResponse.Error(404, "No such region.");
        if (Text(body, "target", 40) is not { } target || !TargetPattern().IsMatch(target) || Text(body, "name", 64) is not { } name || !VarPattern().IsMatch(name)
                || NeverSet.Contains(name) || body.ContainsKey("value") is false || !PlainValue(body["value"], out var value))
            return PanelResponse.Error(400, "Only a number, short text or nothing can be set from the phone, on an object's own value.");
        if (Halted(regionId) is { } stopped) return PanelResponse.Error(409, stopped);
        if (!Allow(reads, device.Id, ReadsPerMinute)) return PanelResponse.Error(429, "Too many lookups from this phone. Wait a minute.");
        var (error, now) = await Current(device, region, target, name);
        if (error != null) return error;
        var (label, before) = now!.Value;
        var token = Convert.ToHexString(RandomNumberGenerator.GetBytes(32)).ToLowerInvariant();
        lock (gate) pending[device.Id] = new PendingChange(token, region, target, name, value, before, label, this.now() + ConfirmFor);
        return PanelResponse.Json(200, new JsonObject {
            ["confirmation"] = token, ["expiresIn"] = (int)ConfirmFor.TotalSeconds, ["caution"] = true,
            ["question"] = $"Change {name} on {label} in {region.Name} from {before} to {Show(value)}? The world logs it under this phone's name.",
            ["before"] = before, ["after"] = Show(value),
        });
    }

    public async Task<PanelResponse> ConfirmChange(PanelDevice device, JsonObject body) {
        if (!device.Operator) return PanelResponse.Error(403, "This phone does not have the operator page. Turn it on in the launcher on the PC.");
        if (Text(body, "confirmation", 64) is not { Length: 64 } token || !token.All(char.IsAsciiHexDigitLower)) return PanelResponse.Error(400, "Send the confirmation.");
        var id = PanelReceipts.IdOf(token);
        PendingChange change;
        lock (gate) {
            if (receipts?.Find(id) is { } done) return done.DeviceId == device.Id ? PanelResponse.Json(200, done.ToJson()) : PanelResponse.Error(403, "That confirmation belongs to another phone.");
            if (!pending.TryGetValue(device.Id, out var mine) || mine.Token != token || now() >= mine.Expires)
                return PanelResponse.Error(410, "That confirmation has expired. Ask again.");
            if (!Allow(writes, device.Id, WritesPerMinute)) return PanelResponse.Error(429, "Too many changes from this phone. Wait a minute.");
            pending.Remove(device.Id);
            change = mine;
        }
        if (Halted(change.Region.Id) is { } stopped) return PanelResponse.Error(409, stopped);
        var label = $"Set {change.Name} on {change.Label}";
        var receipt = new PanelReceipt(id, device.Name, label, change.Region.Id, "running", "Sent.", now(), null, device.Id);
        receipts?.Save(receipt);
        PanelReceipt Finish(string result, string message) {
            var final = receipt with { Result = result, Message = message, Finished = now() };
            receipts?.Save(final);
            log?.WriteLine($"Panel operator: {device.Name} {label} in {change.Region.Name}: {result}. {message}");
            return final;
        }
        // Refuse when it changed since the phone looked, so a phone never overwrites a value it has not seen.
        var (error, still) = await Current(device, change.Region, change.Target, change.Name);
        if (error != null) return PanelResponse.Json(200, Finish("refused", "Not changed: " + Message(error)).ToJson());
        if (still!.Value.Before != change.Before)
            return PanelResponse.Json(200, Finish("refused", $"Not changed: it is {still.Value.Before} now, not {change.Before}. Look again first.").ToJson());
        var args = new JsonObject { ["target"] = change.Target, ["name"] = change.Name, ["value"] = change.Value?.DeepClone() };
        var (failed, _) = await Ask(device, change.Region, "set_var", args);
        if (failed != null) return PanelResponse.Json(200, Finish("refused", "Not changed: " + Message(failed)).ToJson());
        var (unread, after) = await Current(device, change.Region, change.Target, change.Name);
        if (unread != null) return PanelResponse.Json(200, Finish("unknown", "Sent, but reading it back failed: " + Message(unread) + " Check it again.").ToJson());
        var wanted = Show(change.Value);
        return PanelResponse.Json(200, (after!.Value.Before == wanted
            ? Finish("done", $"{change.Name} is {after.Value.Before} now (was {change.Before}).")
            : Finish("unknown", $"Sent, but it reads {after.Value.Before} now, not {wanted}. The game may have changed it again.")).ToJson());
    }

    // The object's label and the value now, as shown to the phone.
    private async Task<(PanelResponse? Error, (string Label, string Before)? Value)> Current(PanelDevice device, (string Id, string Name, int Port) region, string target, string name) {
        var (error, result) = await Ask(device, region, "get_vars", new JsonObject { ["target"] = target, ["names"] = new JsonArray(name) });
        if (error != null) return (error, null);
        if (result is not JsonObject json || json["vars"] is not JsonObject vars || !vars.ContainsKey(name))
            return (PanelResponse.Error(404, "It has no value called " + name + "."), null);
        var label = json["target"] is JsonObject item && item["name"] is JsonValue called && called.TryGetValue<string>(out var text) && text.Length > 0 ? text : target;
        var before = vars[name];
        if (before is not null && before is not JsonValue) return (PanelResponse.Error(409, name + " holds an object or a list, which the phone does not change."), null);
        return (null, (label.Length > 60 ? label[..60] : label, Show(before)));
    }

    private static string Show(JsonNode? value) => value switch {
        null => "nothing",
        JsonValue item when item.TryGetValue<string>(out var text) => "\"" + text + "\"",
        JsonValue item when item.TryGetValue<double>(out var number) => number.ToString("0.############", System.Globalization.CultureInfo.InvariantCulture),
        _ => value.ToJsonString(),
    };

    private static string Message(PanelResponse response) {
        try { return JsonNode.Parse(response.Body)?["error"] is JsonValue err && err.TryGetValue<string>(out var text) ? text : "it failed."; }
        catch (JsonException) { return "it failed."; }
    }

    // Checked arguments for each read, rebuilt so nothing the phone sent passes through unread.
    public static JsonObject? Arguments(string action, JsonObject? given) {
        given ??= [];
        switch (action) {
            case "status" or "players": return given.Count == 0 ? [] : null;
            case "inspect": return Text(given, "target", 40) is { } inspected && TargetPattern().IsMatch(inspected) && given.Count == 1 ? new JsonObject { ["target"] = inspected } : null;
            case "get_vars": {
                if (Text(given, "target", 40) is not { } target || !TargetPattern().IsMatch(target)) return null;
                var args = new JsonObject { ["target"] = target };
                if (given["names"] is JsonArray names) {
                    if (names.Count is 0 or > 32) return null;
                    var list = new JsonArray();
                    foreach (var name in names)
                        if (name is JsonValue value && value.TryGetValue<string>(out var text) && VarPattern().IsMatch(text)) list.Add(text);
                        else return null;
                    args["names"] = list;
                }
                return given.Count == args.Count ? args : null;
            }
            case "find": {
                if (given.Any(pair => pair.Key is not ("type" or "name" or "z" or "limit"))) return null;
                if (Text(given, "type", 121) is not { } type || !TypePattern().IsMatch(type) || type.Contains("//") || IsHiddenType(type)) return null;
                var args = new JsonObject { ["type"] = type, ["limit"] = 50 };
                if (given["name"] is not null) {
                    if (Text(given, "name", 60) is not { } name || name.Any(char.IsControl)) return null;
                    args["name"] = name;
                }
                if (given["z"] is not null) {
                    if (given["z"] is not JsonValue z || !z.TryGetValue<int>(out var level) || level is < 1 or > 999) return null;
                    args["z"] = level;
                }
                return args;
            }
        }
        return null;
    }

    private static bool Hidden(JsonNode? result) {
        if (result is not JsonObject json) return false;
        foreach (var node in new[] { json["target"], json })
            if (node is JsonObject item && item["type"] is JsonValue type && type.TryGetValue<string>(out var path)
                    && IsHiddenType(path))
                return true;
        return false;
    }

    private static bool IsHiddenType(string path) => HiddenTypes.Any(hidden => path == hidden || path.StartsWith(hidden + "/", StringComparison.Ordinal));

    private static string Explain(string code, string detail) => code switch {
        "rate_limited" => "The world is busy answering. Try again in a moment.",
        "forbidden" => "The phone panel's agent is not allowed that here.",
        "disabled" => "Agent control is off on this world.",
        "address_not_allowed" => "This world does not accept loopback lookups.",
        "response_too_large" => "That answer is too large for the phone. Narrow it down.",
        "not_found" or "bad_target" => "Not found. It may have moved, been deleted or logged out.",
        "locked_var" => "That value is protected.",
        _ => detail.Length > 0 ? (detail.Length > 200 ? detail[..200] : detail) : "The world said no (" + code + ").",
    };

    private string? Token() {
        if (Root() is not { } root) return null;
        var path = Path.Combine(root, TokenFile);
        try {
            var text = File.Exists(path) ? File.ReadAllText(path).Trim() : "";
            return text.Length is >= 16 and <= 200 && text.All(char.IsAsciiHexDigit) ? text : null;
        } catch (Exception e) when (e is IOException or UnauthorizedAccessException) { return null; }
    }

    private DateTimeOffset TokenTime() {
        if (Root() is not { } root) return DateTimeOffset.MinValue;
        var path = Path.Combine(root, TokenFile);
        try { return File.Exists(path) ? File.GetLastWriteTimeUtc(path) : DateTimeOffset.MinValue; }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException) { return DateTimeOffset.MinValue; }
    }

    private string? Root() {
        if (host.Control?.Group is not { } group) return null;
        try {
            using var document = JsonDocument.Parse(File.ReadAllText(group.Config));
            return document.RootElement.ValueKind == JsonValueKind.Object && document.RootElement.TryGetProperty("root", out var value)
                && value.ValueKind == JsonValueKind.String && value.GetString() is { Length: > 0 } root && Path.IsPathFullyQualified(root) ? Path.GetFullPath(root) : null;
        } catch (Exception e) when (e is IOException or UnauthorizedAccessException or JsonException) { return null; }
    }

    private void Halt(string region, string why) { lock (gate) halted[region] = (TokenTime(), why); }

    private string? Halted(string region) {
        lock (gate) {
            if (!halted.TryGetValue(region, out var stop)) return null;
            if (TokenTime() != stop.TokenTime) { halted.Remove(region); return null; }
            return stop.Why;
        }
    }

    private bool Allow(Dictionary<string, Queue<DateTimeOffset>> book, string device, int limit) {
        lock (gate) {
            if (!book.TryGetValue(device, out var times)) book[device] = times = new Queue<DateTimeOffset>();
            var at = now();
            while (times.Count > 0 && at - times.Peek() >= TimeSpan.FromMinutes(1)) times.Dequeue();
            if (times.Count >= limit) return false;
            times.Enqueue(at);
            return true;
        }
    }

    private static string? Text(JsonObject body, string name, int max) =>
        body[name] is JsonValue value && value.TryGetValue<string>(out var text) && text.Length is > 0 && text.Length <= max ? text : null;

    // One BYOND Topic request to this PC's own world: 0x00 0x83, length, five zero bytes, the query and a NUL.
    public static async Task<string> Topic(int port, string query, CancellationToken token) {
        var bytes = Encoding.UTF8.GetBytes(query + "\0");
        if (bytes.Length + 5 > ushort.MaxValue) throw new IOException("The request is too long.");
        using var client = new TcpClient(AddressFamily.InterNetwork);
        await client.ConnectAsync(IPAddress.Loopback, port, token);
        await using var stream = client.GetStream();
        var request = new byte[9 + bytes.Length];
        request[1] = 0x83;
        var length = bytes.Length + 5;
        request[2] = (byte)(length >> 8); request[3] = (byte)length;
        bytes.CopyTo(request, 9);
        await stream.WriteAsync(request, token);
        var packet = (await ByondStatus.ReadResponse(stream, token)).ToArray();
        if (packet.Length < 6 || packet[4] != 0x06) throw new IOException("The world sent no text answer.");
        var end = packet[^1] == 0 ? packet.Length - 1 : packet.Length;
        return new UTF8Encoding(false, true).GetString(packet, 5, end - 5);
    }
}
