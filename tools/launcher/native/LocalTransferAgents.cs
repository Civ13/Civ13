using System.Globalization;
using System.Text;
using System.Text.Json;

namespace Civ13.Launcher;

// One region's transfer agent (tools/transfer_storage/agent.py), kept running by the host
// service (shard_group.py transfer-agents-status / transfer-agent-start / -stop / -restart).
// The agent moves characters, cargo and radio between regions on loopback ports.
public sealed record TransferAgentRegion(
    string Id, string Name, int Port, bool Running, bool Starting, bool Stopped, bool Outdated, bool Answering,
    int? Pid, IReadOnlyList<int> Pids, int? StartedSecondsAgo, string? HoldReason, int? Active, int? Pending,
    int? Journal, int? LedgerSeq, string? Log, string? Error) {
    // A running agent that has not answered /status yet is still opening during its first two minutes.
    public bool Unanswered => Running && !Answering && StartedSecondsAgo is null or > 120;
    public bool Stuck => Running && !Answering && StartedSecondsAgo is > 120;

    public string StatusText =>
        Stopped && Running ? "Stopping"
        : Running ? !Answering ? Unanswered ? "Not answering" : "Starting"
            : Outdated ? "Restart needed"
            : "Running"
        : Starting ? "Starting"
        : Stopped ? "Stopped on request"
        : "Not running";

    public string PidText {
        get {
            if (Pids.Count > 1) return string.Join(", ", Pids.Select(pid => pid.ToString(CultureInfo.InvariantCulture)));
            if (Pids.Count == 1) return Pids[0].ToString(CultureInfo.InvariantCulture);
            return Pid is { } pid ? pid.ToString(CultureInfo.InvariantCulture) : "";
        }
    }

    public string TransferText {
        get {
            if (!Answering) return "";
            string Count(int? value) => value?.ToString(CultureInfo.InvariantCulture) ?? "?";
            return $"active {Count(Active)}, waiting {Count(Pending)}, journal {Count(Journal)}";
        }
    }

    public string NoteText {
        get {
            var notes = new List<string>();
            if (!string.IsNullOrEmpty(HoldReason)) notes.Add("On hold: " + HoldReason);
            if (!string.IsNullOrEmpty(Error)) notes.Add("Error: " + Error);
            if (Outdated && Running) notes.Add("Started from older code or settings.");
            if (Stopped && Running) notes.Add("Stop requested; waiting for the process to end.");
            return string.Join(" ", notes);
        }
    }
}

public sealed record TransferAgentsStatus(bool Ok, bool Configured, bool Coordinator, IReadOnlyList<TransferAgentRegion> Regions, string? Error) {
    public string Describe() {
        if (!Ok) return "Status unavailable: " + (Error ?? "no answer");
        if (!Configured) return "This group has no transfer agents (transfer ports are not set).";
        if (Regions.Count == 0) return "No region in this group has a transfer agent.";
        var running = Regions.Count(region => region.Running);
        var stopped = Regions.Count(region => region.Stopped && !region.Running);
        var missing = Regions.Count(region => !region.Running && !region.Stopped && !region.Starting);
        var starting = Regions.Count(region => region.Starting || (region.Running && !region.Answering && !region.Unanswered));
        var outdated = Regions.Count(region => region.Running && region.Outdated);
        var unanswered = Regions.Count(region => region.Unanswered);
        var held = Regions.Count(region => region.HoldReason != null);
        var parts = new List<string> { $"{running} of {Regions.Count} transfer agents running" };
        if (outdated > 0) parts.Add($"{outdated} need restart");
        if (unanswered > 0) parts.Add($"{unanswered} not answering");
        if (held > 0) parts.Add($"{held} on hold");
        if (stopped > 0) parts.Add($"{stopped} stopped on request");
        if (starting > 0) parts.Add($"{starting} starting");
        if (missing > 0) parts.Add($"{missing} not running");
        var line = string.Join(", ", parts) + ".";
        return line + (Coordinator ? " Coordinator running." : " Coordinator is not running (the host service starts it).");
    }
}

public static class LocalTransferAgents {
    public static TransferAgentsStatus ParseStatus(int exit, string output) {
        TransferAgentsStatus Fail(string error) => new(false, false, false, [], error);
        var line = output.Split('\n').Select(text => text.Trim()).LastOrDefault(text => text.StartsWith('{'));
        if (line == null) return Fail(LocalBot.FailureText(exit, output));
        try {
            using var document = JsonDocument.Parse(line);
            var json = document.RootElement;
            if (json.ValueKind != JsonValueKind.Object || !json.TryGetProperty("ok", out var ok) || ok.ValueKind != JsonValueKind.True)
                return Fail(json.ValueKind == JsonValueKind.Object
                    ? LocalBot.Str(json, "refused") ?? LocalBot.Str(json, "error") ?? $"exit {exit}" : $"exit {exit}");
            if (!LocalBot.Bool(json, "configured")) return new(true, false, false, [], null);
            var regions = new List<TransferAgentRegion>();
            if (json.TryGetProperty("regions", out var list) && list.ValueKind == JsonValueKind.Object) {
                foreach (var property in list.EnumerateObject().Take(LocalHosting.MaxRegions)) {
                    if (property.Value.ValueKind != JsonValueKind.Object) continue;
                    var id = CleanId(property.Name);
                    if (id.Length == 0) continue;
                    var entry = property.Value;
                    var name = CleanText(LocalBot.Str(entry, "name"), 80);
                    var pids = IntList(entry, "pids");
                    var pid = Int(entry, "pid") ?? (pids.Count > 0 ? pids[0] : null);
                    regions.Add(new TransferAgentRegion(
                        id, name.Length > 0 ? name : id, Int(entry, "port") ?? 0,
                        LocalBot.Bool(entry, "running"), LocalBot.Bool(entry, "starting"), LocalBot.Bool(entry, "stopped"),
                        LocalBot.Bool(entry, "outdated"), LocalBot.Bool(entry, "answering"), pid, pids,
                        Int(entry, "started_seconds_ago"), NullIfEmpty(CleanText(LocalBot.Str(entry, "hold_reason"), 300)),
                        Int(entry, "active"), Int(entry, "pending"), Int(entry, "journal"), Int(entry, "ledger_seq"),
                        NullIfEmpty(CleanText(LocalBot.Str(entry, "log"), 500)), NullIfEmpty(CleanText(LocalBot.Str(entry, "error"), 240))));
                }
            }
            return new(true, true, LocalBot.Bool(json, "coordinator"), regions, null);
        } catch (JsonException) { return Fail($"exit {exit}"); }
    }

    // transfer-agent-start / transfer-agent-stop / transfer-agent-restart: one line for the window.
    public static string DescribeAction(string action, string regionLabel, int exit, string output) {
        var line = output.Split('\n').Select(text => text.Trim()).LastOrDefault(text => text.StartsWith('{'));
        if (line == null) return "Transfer agent: " + LocalBot.FailureText(exit, output);
        try {
            using var document = JsonDocument.Parse(line);
            var json = document.RootElement;
            if (json.ValueKind != JsonValueKind.Object) return $"Transfer agent: exit {exit}";
            if (!LocalBot.Bool(json, "ok"))
                return "Transfer agent: " + (LocalBot.Str(json, "refused") ?? LocalBot.Str(json, "error") ?? $"exit {exit}");
            if (action == "transfer-agent-start")
                return LocalBot.Bool(json, "started") ? $"Transfer agent for {regionLabel} started."
                    : LocalBot.Bool(json, "running") ? $"Transfer agent for {regionLabel} is already running."
                    : $"Transfer agent for {regionLabel} was not started.";
            if (action == "transfer-agent-stop") {
                if (LocalBot.Str(json, "not_ended") is { Length: > 0 } refused)
                    return $"Transfer agent for {regionLabel} kept stopped, but its process was not ended: {refused}";
                if (LocalBot.Bool(json, "was_running") && LocalBot.Bool(json, "stopped"))
                    return $"Transfer agent for {regionLabel} stopped; the host service leaves it stopped until Start.";
                if (LocalBot.Bool(json, "stopped"))
                    return $"Transfer agent for {regionLabel} was not running; it stays stopped.";
                return $"Transfer agent for {regionLabel} is still running.";
            }
            if (LocalBot.Str(json, "not_ended") is { Length: > 0 } reason)
                return $"Transfer agent for {regionLabel} was not restarted: {reason}";
            return LocalBot.Bool(json, "restarted") ? $"Transfer agent for {regionLabel} restarted."
                : $"Transfer agent for {regionLabel} did not restart.";
        } catch (JsonException) { return $"Transfer agent: exit {exit}"; }
    }

    private static string CleanId(string? text) {
        if (string.IsNullOrEmpty(text) || text.Length > 32 || !(char.IsAsciiLetterLower(text[0]) || char.IsAsciiDigit(text[0])))
            return "";
        foreach (var character in text)
            if (!(char.IsAsciiLetterLower(character) || char.IsAsciiDigit(character) || character is '_' or '-')) return "";
        return text;
    }

    private static string CleanText(string? text, int limit) {
        if (string.IsNullOrEmpty(text)) return "";
        var cleaned = new StringBuilder();
        foreach (var rune in text.EnumerateRunes()) {
            if (cleaned.Length >= limit) break;
            if (Rune.IsControl(rune)) {
                if (rune.Value is '\n' or '\r' or '\t') cleaned.Append(' ');
                continue;
            }
            cleaned.Append(rune.ToString());
        }
        return cleaned.ToString().Trim();
    }

    private static string? NullIfEmpty(string text) => text.Length == 0 ? null : text;

    private static int? Int(JsonElement json, string name) =>
        json.TryGetProperty(name, out var value) && value.ValueKind == JsonValueKind.Number && value.TryGetInt32(out var number) && number >= 0
            ? number : null;

    private static IReadOnlyList<int> IntList(JsonElement json, string name) {
        if (!json.TryGetProperty(name, out var value) || value.ValueKind != JsonValueKind.Array) return [];
        var list = new List<int>();
        foreach (var item in value.EnumerateArray()) {
            if (list.Count >= 8) break;
            if (item.ValueKind == JsonValueKind.Number && item.TryGetInt32(out var number) && number > 0) list.Add(number);
        }
        return list;
    }
}
