using System.Text.Json;

namespace Civ13.Launcher;

// The group's one "Ask for help" service: a single Python process that answers in every region's own
// queue (shard_group.py help-status / help-start / help-stop / help-restart, configured by "player_help"
// in the group config). Regions: how many regions the group has; Answering: how many it is answering in.
// OtherWorkers: regions still held by an older standalone bridge (Stop ends those).
public sealed record HelpService(bool Running, int? Pid, bool Starting, int Regions, int Answering, int? HeartbeatAgeSeconds,
    string? Log, IReadOnlyList<string> OtherWorkers) {
    // The service rewrites each region's health.json every second or so; an old one means it is stuck.
    public bool Stale => Running && !Starting && HeartbeatAgeSeconds is > 60;

    public string Describe() {
        if (!Running) return "Not running.";
        if (Starting) return $"Starting (PID {Pid}): loading what it knows for each region.";
        var line = $"Running (PID {Pid}), answering in {Answering} of {Regions} regions";
        line += HeartbeatAgeSeconds is { } age && age > 60 ? $"; no heartbeat for {age} s." : ".";
        if (OtherWorkers.Count > 0) line += " An older separate worker still holds " + string.Join(", ", OtherWorkers) + "; Restart ends it.";
        return line;
    }
}

public sealed record HelpStatus(bool Ok, bool Configured, bool Stopped, HelpService? Service, string? Error) {
    public bool Running => Service?.Running == true;

    public string Describe() {
        if (!Ok) return "Status unavailable: " + (Error ?? "no answer");
        if (!Configured) return "Not configured: add \"player_help\": {\"config\": \"...\"} to the group config so the host service runs it.";
        var service = Service?.Describe() ?? "Not running.";
        if (Stopped) return "Stopped on request; the host service leaves it stopped until Start." + (Running ? " " + service : "");
        return service + " The host service keeps it running and restarts it if it exits.";
    }
}

public static class LocalHelp {
    public static HelpStatus ParseStatus(int exit, string output) {
        HelpStatus Fail(string error) => new(false, false, false, null, error);
        var line = output.Split('\n').Select(text => text.Trim()).LastOrDefault(text => text.StartsWith('{'));
        if (line == null) return Fail(LocalBot.FailureText(exit, output));
        try {
            using var document = JsonDocument.Parse(line);
            var json = document.RootElement;
            if (json.ValueKind != JsonValueKind.Object || !json.TryGetProperty("ok", out var ok) || ok.ValueKind != JsonValueKind.True)
                return Fail(json.ValueKind == JsonValueKind.Object ? LocalBot.Str(json, "error") ?? LocalBot.Str(json, "refused") ?? $"exit {exit}" : $"exit {exit}");
            if (!LocalBot.Bool(json, "configured")) return new HelpStatus(true, false, false, null, null);
            HelpService? service = null;
            if (json.TryGetProperty("service", out var entry) && entry.ValueKind == JsonValueKind.Object) {
                var others = entry.TryGetProperty("other_workers", out var list) && list.ValueKind == JsonValueKind.Array
                    ? list.EnumerateArray().Where(item => item.ValueKind == JsonValueKind.String).Select(item => item.GetString()!).Take(LocalHosting.MaxRegions).ToList() : [];
                service = new HelpService(LocalBot.Bool(entry, "running"), Int(entry, "pid"), LocalBot.Bool(entry, "starting"),
                    Int(entry, "regions") ?? 0, Int(entry, "answering") ?? 0, Int(entry, "heartbeat_age_seconds"), LocalBot.Str(entry, "log"), others);
            }
            return new HelpStatus(true, true, LocalBot.Bool(json, "stopped"), service, null);
        } catch (JsonException) { return Fail($"exit {exit}"); }
    }

    // help-start, help-stop and help-restart: one line for the window.
    public static string DescribeAction(string action, int exit, string output) {
        var line = output.Split('\n').Select(text => text.Trim()).LastOrDefault(text => text.StartsWith('{'));
        if (line == null) return "Player help: " + LocalBot.FailureText(exit, output);
        try {
            using var document = JsonDocument.Parse(line);
            var json = document.RootElement;
            if (json.ValueKind != JsonValueKind.Object) return $"Player help: exit {exit}";
            if (!LocalBot.Bool(json, "ok")) return "Player help: " + (LocalBot.Str(json, "refused") ?? LocalBot.Str(json, "error") ?? $"exit {exit}");
            if (action == "help-restart" && json.TryGetProperty("restarted", out var restarted) && restarted.ValueKind == JsonValueKind.True) {
                var failed = Problems(json, "errors");
                return failed.Count > 0 ? "Player help stopped but could not start again: " + string.Join("; ", failed) + "." : "Player help restarted.";
            }
            if (action is "help-stop" or "help-restart") {
                var forced = Names(json, "forced");
                var pending = Problems(json, "not_ended");
                var outcome = "Player help stopped" + (forced.Count > 0 ? "; ended an older separate worker in " + string.Join(", ", forced) : "") + ".";
                if (pending.Count == 0) return outcome;
                var waiting = "Player help stop pending: " + string.Join("; ", pending) + "." + (action == "help-restart" ? " Press Start once it has finished." : "");
                return forced.Count > 0 ? waiting + " " + outcome : waiting;
            }
            var errors = Problems(json, "errors");
            var started = Names(json, "started");
            if (started.Count == 0 && errors.Count > 0) return "Player help could not start: " + string.Join("; ", errors) + ".";
            return (started.Count > 0 ? $"Player help starting for {started.Count} region{(started.Count == 1 ? "" : "s")}." : "Player help is already running.") +
                (errors.Count > 0 ? " Could not start " + string.Join("; ", errors) + "." : "");
        } catch (JsonException) { return $"Player help: exit {exit}"; }
    }

    private static List<string> Problems(JsonElement json, string name) =>
        json.TryGetProperty(name, out var entries) && entries.ValueKind == JsonValueKind.Object
            ? entries.EnumerateObject().Where(e => e.Value.ValueKind == JsonValueKind.String).Select(e => $"{e.Name}: {e.Value.GetString()}").ToList() : [];

    private static List<string> Names(JsonElement json, string name) =>
        json.TryGetProperty(name, out var list) && list.ValueKind == JsonValueKind.Array
            ? list.EnumerateArray().Where(item => item.ValueKind == JsonValueKind.String).Select(item => item.GetString()!).ToList() : [];

    private static int? Int(JsonElement json, string name) =>
        json.TryGetProperty(name, out var value) && value.ValueKind == JsonValueKind.Number && value.TryGetInt32(out var number) ? number : null;
}
