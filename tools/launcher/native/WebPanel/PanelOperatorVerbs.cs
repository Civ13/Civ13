using System.Security.Cryptography;
using System.Text.Json.Nodes;
using System.Text.RegularExpressions;

namespace Civ13.Launcher.WebPanel;

// ---- Admin verbs from the PC's list (phase 3) ----
// "verbs" lists the verbs in the PC's list (PanelVerbs) that the region's world still offers the panel agent.
// "run-verb" checks the verb and its arguments and answers with a question and a 60 second confirmation;
// "confirm-verb" writes a receipt, sends one call_verb as the panel agent naming the phone, and waits up to
// VerbWait for the world's job to finish, putting its output in the receipt. Verbs share the 10-a-minute write limit.
public sealed partial class PanelOperator {
    public static readonly TimeSpan VerbWait = TimeSpan.FromSeconds(10);
    private string? verbsDir;
    private Func<TimeSpan, Task> pause = delay => Task.Delay(delay);
    private readonly Dictionary<string, PendingVerb> pendingVerbs = [];

    private sealed record PendingVerb(string Token, (string Id, string Name, int Port) Region, PanelVerb Verb, JsonArray Arguments, string Shown, DateTimeOffset Expires);

    public PanelOperator WithVerbs(string stateDir, Func<TimeSpan, Task>? wait = null) {
        verbsDir = stateDir;
        if (wait != null) pause = wait;
        return this;
    }

    [GeneratedRegex(@"<[^>]*>")]
    private static partial Regex TagPattern();

    public async Task<PanelResponse> Verbs(PanelDevice device, JsonObject body) {
        if (!device.Operator) return PanelResponse.Error(403, "This phone does not have the operator page. Turn it on in the launcher on the PC.");
        if (Text(body, "region", 32) is not { } regionId || Regions().FirstOrDefault(region => region.Id == regionId) is not { Port: > 0 } region)
            return PanelResponse.Error(404, "No such region.");
        var chosen = verbsDir == null ? [] : PanelVerbs.List(verbsDir);
        if (chosen.Count == 0) return PanelResponse.Json(200, new JsonObject { ["region"] = regionId, ["verbs"] = new JsonArray() });
        if (Halted(regionId) is { } stopped) return PanelResponse.Error(409, stopped);
        if (!Allow(reads, device.Id, ReadsPerMinute)) return PanelResponse.Error(429, "Too many lookups from this phone. Wait a minute.");
        var (error, offered) = await Offered(device, region);
        if (error != null) return error;
        return PanelResponse.Json(200, new JsonObject {
            ["region"] = regionId,
            ["verbs"] = new JsonArray([.. chosen.Where(verb => offered!.Contains(verb.Verb)).Select(verb => (JsonNode)new JsonObject {
                ["verb"] = verb.Verb, ["label"] = verb.Label, ["args"] = new JsonArray([.. verb.Args.Select(kind => (JsonNode)JsonValue.Create(kind)!)]),
            })]),
        });
    }

    public async Task<PanelResponse> PrepareVerb(PanelDevice device, JsonObject body) {
        if (!device.Operator) return PanelResponse.Error(403, "This phone does not have the operator page. Turn it on in the launcher on the PC.");
        if (Text(body, "region", 32) is not { } regionId || Regions().FirstOrDefault(region => region.Id == regionId) is not { Port: > 0 } region)
            return PanelResponse.Error(404, "No such region.");
        if (Text(body, "verb", 64) is not { } name || verbsDir == null || PanelVerbs.List(verbsDir).FirstOrDefault(each => each.Verb == name) is not { } verb
                || PanelVerbs.Refused(name) != null)
            return PanelResponse.Error(403, "That verb is not on the PC's list for the phone.");
        var given = body["args"] as JsonArray ?? [];
        if (given.Count != verb.Args.Count) return PanelResponse.Error(400, verb.Label + " takes " + string.Join(", ", verb.Args) + ".");
        var arguments = new JsonArray();
        var shown = new List<string>();
        for (var index = 0; index < verb.Args.Count; index++) {
            if (Argument(verb.Args[index], given[index]) is not { } encoded) return PanelResponse.Error(400, "Argument " + (index + 1) + " must be " + Kind(verb.Args[index]) + ".");
            arguments.Add(encoded.Value);
            shown.Add(encoded.Shown);
        }
        if (Halted(regionId) is { } stopped) return PanelResponse.Error(409, stopped);
        if (!Allow(reads, device.Id, ReadsPerMinute)) return PanelResponse.Error(429, "Too many lookups from this phone. Wait a minute.");
        var (error, offered) = await Offered(device, region);
        if (error != null) return error;
        if (!offered!.Contains(verb.Verb)) return PanelResponse.Error(403, region.Name + " does not offer " + verb.Verb + " to the phone panel.");
        var text = shown.Count == 0 ? "" : " with " + string.Join(", ", shown);
        var token = Convert.ToHexString(RandomNumberGenerator.GetBytes(32)).ToLowerInvariant();
        lock (gate) pendingVerbs[device.Id] = new PendingVerb(token, region, verb, arguments, text, now() + ConfirmFor);
        return PanelResponse.Json(200, new JsonObject {
            ["confirmation"] = token, ["expiresIn"] = (int)ConfirmFor.TotalSeconds, ["caution"] = true,
            ["question"] = $"Run {verb.Label} ({verb.Verb}) in {region.Name}{text}? The world logs it under this phone's name.",
        });
    }

    public async Task<PanelResponse> ConfirmVerb(PanelDevice device, JsonObject body) {
        if (!device.Operator) return PanelResponse.Error(403, "This phone does not have the operator page. Turn it on in the launcher on the PC.");
        if (Text(body, "confirmation", 64) is not { Length: 64 } token || !token.All(char.IsAsciiHexDigitLower)) return PanelResponse.Error(400, "Send the confirmation.");
        var id = PanelReceipts.IdOf(token);
        PendingVerb run;
        lock (gate) {
            if (receipts?.Find(id) is { } done) return done.DeviceId == device.Id ? PanelResponse.Json(200, done.ToJson()) : PanelResponse.Error(403, "That confirmation belongs to another phone.");
            if (!pendingVerbs.TryGetValue(device.Id, out var mine) || mine.Token != token || now() >= mine.Expires)
                return PanelResponse.Error(410, "That confirmation has expired. Ask again.");
            if (!Allow(writes, device.Id, WritesPerMinute)) return PanelResponse.Error(429, "Too many changes from this phone. Wait a minute.");
            pendingVerbs.Remove(device.Id);
            run = mine;
        }
        if (Halted(run.Region.Id) is { } stopped) return PanelResponse.Error(409, stopped);
        // The PC's list may have changed while the phone was asking.
        if (verbsDir == null || !PanelVerbs.List(verbsDir).Any(each => each.Verb == run.Verb.Verb)) return PanelResponse.Error(403, "That verb is no longer on the PC's list for the phone.");
        var label = "Run " + run.Verb.Label + run.Shown;
        var receipt = new PanelReceipt(id, device.Name, label, run.Region.Id, "running", "Sent.", now(), null, device.Id);
        receipts?.Save(receipt);
        PanelResponse Finish(string result, string message) {
            var final = receipt with { Result = result, Message = message, Finished = now() };
            receipts?.Save(final);
            log?.WriteLine($"Panel operator: {device.Name} {label} in {run.Region.Name}: {result}.");
            return PanelResponse.Json(200, final.ToJson());
        }
        var (failed, report) = await Ask(device, run.Region, "call_verb", new JsonObject { ["verb"] = run.Verb.Verb, ["arguments"] = run.Arguments.DeepClone() });
        if (failed != null) return Finish("refused", "Not run: " + Message(failed));
        var waited = TimeSpan.Zero;
        while (report is JsonObject job && job["done"] is JsonValue flag && flag.TryGetValue<bool>(out var finished) && !finished && waited < VerbWait) {
            await pause(TimeSpan.FromMilliseconds(500));
            waited += TimeSpan.FromMilliseconds(500);
            if (job["job"] is not JsonValue jobId) break;
            var (lost, next) = await Ask(device, run.Region, "job", new JsonObject { ["job"] = jobId.DeepClone() });
            if (lost != null) return Finish("unknown", "Sent, but its progress could not be read: " + Message(lost) + " Check on the PC.");
            report = next;
        }
        if (report is not JsonObject answer || answer["done"] is not JsonValue end || !end.TryGetValue<bool>(out var over))
            return Finish("unknown", "Sent, but the world's answer was not readable. Check on the PC.");
        var output = Output(answer["output"]);
        if (!over) return Finish("unknown", "Still running in the world after " + (int)VerbWait.TotalSeconds + " seconds" + (output.Length > 0 ? ": " + output : ".") + " It may be waiting for an answer on screen; check on the PC.");
        if (answer["error"] is JsonValue fault && fault.TryGetValue<string>(out var why)) return Finish("failed", "It stopped with an error: " + Cut(why, 200) + (output.Length > 0 ? " " + output : ""));
        return Finish("done", output.Length > 0 ? output : "Done.");
    }

    private async Task<(PanelResponse? Error, HashSet<string>? Names)> Offered(PanelDevice device, (string Id, string Name, int Port) region) {
        var (error, result) = await Ask(device, region, "list_verbs", new JsonObject());
        if (error != null) return (error, null);
        var names = new HashSet<string>(StringComparer.Ordinal);
        if (result is JsonObject json && json["verbs"] is JsonArray paths)
            foreach (var path in paths)
                if (path is JsonValue value && value.TryGetValue<string>(out var text)) names.Add(text[(text.LastIndexOf('/') + 1)..]);
        return (null, names);
    }

    // One checked argument for call_verb, and how the question shows it.
    private static (JsonNode Value, string Shown)? Argument(string kind, JsonNode? given) {
        switch (kind) {
            case "target":
                if (given is not JsonValue item || !item.TryGetValue<string>(out var target) || !TargetPattern().IsMatch(target)) return null;
                if (target.StartsWith('[')) return (new JsonObject { ["ref"] = target }, target);
                if (target.StartsWith("ckey:", StringComparison.Ordinal)) return (new JsonObject { ["ckey"] = target[5..] }, target);
                var at = target[5..].Split(',').Select(int.Parse).ToArray();
                return (new JsonObject { ["turf"] = new JsonArray(at[0], at[1], at[2]) }, target);
            case "number":
                if (given is not JsonValue number || !number.TryGetValue<double>(out var amount) || !double.IsFinite(amount) || Math.Abs(amount) > 1e15) return null;
                return (JsonValue.Create(amount), Show(JsonValue.Create(amount)));
            case "text":
                if (given is not JsonValue words || !words.TryGetValue<string>(out var text) || text.Length is 0 or > MaxText || text.Any(char.IsControl)) return null;
                return (new JsonObject { ["text"] = text }, Show(JsonValue.Create(text)));
        }
        return null;
    }

    private static string Kind(string kind) => kind switch {
        "target" => "an object, a player (ckey:name) or a tile (turf:x,y,z)",
        "number" => "a number",
        _ => "short text on one line",
    };

    // The job's chat output as plain text, short enough for a receipt.
    private static string Output(JsonNode? lines) {
        if (lines is not JsonArray list) return "";
        var text = string.Join(" ", list.Select(line => line is JsonValue value && value.TryGetValue<string>(out var said) ? System.Net.WebUtility.HtmlDecode(TagPattern().Replace(said, " ")) : "")
            .Select(line => string.Join(" ", line.Split((char[]?)null, StringSplitOptions.RemoveEmptyEntries))).Where(line => line.Length > 0));
        return Cut(text, 400);
    }

    private static string Cut(string text, int max) => text.Length > max ? text[..(max - 1)] + "…" : text;
}
