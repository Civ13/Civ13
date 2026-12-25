using System.Diagnostics;
using System.Text.Json;
using System.Text.Json.Nodes;

namespace Civ13.Launcher.WebPanel;

// What the phone sees: the Host tab's region board, built from the same status and update-check answers and the
// same manager state, then projected to a fixed set of fields. The panel only reads; it never starts an action.
public static class PanelStatus {
    public static JsonObject Project(IReadOnlyList<RegionCard> cards, IReadOnlyList<string> manager, DateTimeOffset? checkedAt, string? problem) {
        var regions = new JsonArray();
        foreach (var card in cards.OrderByDescending(card => card.Mainland)) {
            var problems = new JsonArray();
            foreach (var item in card.Problems)
                problems.Add(new JsonObject {
                    ["text"] = item.Text, ["nextStep"] = item.NextStep,
                    ["severity"] = item.Severity == ProblemSeverity.NeedsYou ? "needs-you" : "waiting",
                });
            if (card.Problems.Count == 0 && card.Problem != null)
                problems.Add(new JsonObject { ["text"] = card.Problem, ["nextStep"] = "", ["severity"] = "needs-you" });
            var row = new JsonObject {
                ["id"] = card.Id, ["name"] = card.Name, ["mainland"] = card.Mainland,
                ["run"] = card.Run.ToString().ToLowerInvariant(), ["runText"] = card.RunText, ["players"] = card.Players,
                ["build"] = card.Build.ToString().ToLowerInvariant(), ["buildText"] = card.BuildText,
                ["activity"] = card.Activity, ["notes"] = card.Notes,
                ["lastSave"] = card.LastSuccessfulSave?.UtcDateTime.ToString("O"),
                ["clock"] = card.Clock?.Describe(), ["problems"] = problems,
            };
            if (card.Host != null) row["host"] = card.Host;
            regions.Add(row);
        }
        return new JsonObject {
            ["checkedAt"] = checkedAt?.UtcDateTime.ToString("O"), ["problem"] = problem,
            ["regions"] = regions, ["manager"] = new JsonArray([.. manager.Select(line => (JsonNode?)JsonValue.Create(line))]),
        };
    }
}

public sealed record ExtraState(bool? Running, string Text);

// The group's daily maintenance from its status: the line the Host tab shows, whether a run (or a gateway-build
// match) is under way, and whether the group saves at all (a TDM group updates between rounds instead).
public sealed record MaintenanceState(string Text, bool Running, bool Persistent);

// One read of the board: the projected JSON, the cards it came from (for the actions), the Gateway regions
// (status kind GATEWAY), the bot's and translator's state when they are configured, and the group's daily maintenance.
public sealed record PanelSnapshot(JsonObject Json, IReadOnlyList<RegionCard> Cards, IReadOnlySet<string> Gateways, ExtraState? Bot, ExtraState? Translator,
        MaintenanceState? Maintenance = null);

// Reads the board for the panel, at most once per StatusEvery however many phones ask, and the slower update check
// (a git fetch) at most once per CheckEvery, in the background. The host's own status snapshot is used when fresh.
// A read that takes longer than WaitFor answers with the last board and finishes in the background, so a slow
// status never runs past a phone's connection budget.
public sealed class PanelBoard(HostProfile host, PanelRunners runners, Func<DateTimeOffset>? clock = null) {
    public static readonly TimeSpan StatusEvery = TimeSpan.FromSeconds(15);
    public static readonly TimeSpan CheckEvery = TimeSpan.FromMinutes(15);
    public static readonly TimeSpan WaitFor = TimeSpan.FromSeconds(7);
    private readonly Func<DateTimeOffset> now = clock ?? (() => DateTimeOffset.UtcNow);
    private readonly object gate = new();
    private PanelSnapshot? last;
    private DateTimeOffset lastAt;
    private Task<PanelSnapshot>? reading;
    private IReadOnlyDictionary<string, int>? behind;
    private DateTimeOffset checkAt = DateTimeOffset.MinValue;
    private int checking;

    public PanelBoard(HostProfile host, Func<ProcessStartInfo, (int Exit, string Output)>? run = null, Func<DateTimeOffset>? clock = null)
        : this(host, PanelRunners.System with { Captured = run ?? LocalHosting.RunCaptured }, clock) { }

    // After an action: the next read goes to the host again.
    public void Invalidate() { lock (gate) lastAt = DateTimeOffset.MinValue; }

    public async Task<PanelSnapshot> Read() {
        Task<PanelSnapshot> task;
        lock (gate) {
            if (last != null && now() - lastAt < StatusEvery) return last;
            reading ??= Task.Run(() => {
                try {
                    var snapshot = Build();
                    lock (gate) { last = snapshot; lastAt = now(); return snapshot; }
                } finally {
                    lock (gate) reading = null;
                }
            });
            task = reading;
        }
        if (await Task.WhenAny(task, Task.Delay(WaitFor)) == task) return await task;
        lock (gate) return last ?? new PanelSnapshot(PanelStatus.Project([], [], null, "Checking the servers. Refresh in a moment."), [], new HashSet<string>(), null, null);
    }

    private PanelSnapshot Build() {
        if (host.Control is not { } control)
            return new PanelSnapshot(PanelStatus.Project([], [], null, "This launcher has no server control configured (host.json control)."), [], new HashSet<string>(), null, null);
        StartCheck(control);
        var cards = new List<RegionCard>();
        var gateways = new HashSet<string>();
        MaintenanceState? maintenance = null;
        string? problem = null;
        DateTimeOffset? checkedAt = null;
        try {
            if (control.Group is { } group) {
                var (exit, output, sampled) = LocalHosting.GroupStatus(control, false, runners.Captured, now());
                var answer = LocalHosting.ParseGroup("status", exit, output);
                if (answer.Ok) {
                    string? mainland = null;
                    try { mainland = LocalHosting.GroupRegions(group).FirstOrDefault(region => region.Mainland)?.Id; }
                    catch (Exception e) when (e is IOException or UnauthorizedAccessException or JsonException or InvalidDataException) { }
                    cards.AddRange(HostBoard.Regions(output, behind, mainland));
                    gateways = Gateways(output);
                    maintenance = Maintenance(output);
                    checkedAt = sampled ?? now();
                } else problem = answer.Message;
            } else {
                var (exit, output) = runners.Captured(LocalHosting.ControlStep(control, "status"));
                if (HostBoard.Server(host.World, output, behind?.GetValueOrDefault("server")) is { } own) { cards.Add(own); checkedAt = now(); }
                else problem = exit == 0 ? "The server's status did not answer." : "Server status unavailable.";
            }
        } catch (Exception e) when (e is IOException or InvalidOperationException or System.ComponentModel.Win32Exception) {
            problem = "Status unavailable: " + e.Message;
        }
        IReadOnlyList<string> other = [];
        if (control.Group != null) {
            try {
                var (merged, lines) = ManagerAdvice.Merge(cards, ManagerView.TryRead(ManagerPaths.StateDir(control)));
                cards = [.. merged];
                other = lines;
            } catch (Exception e) when (e is IOException or UnauthorizedAccessException or JsonException or InvalidDataException) { }
        }
        return new PanelSnapshot(PanelStatus.Project(cards, other, checkedAt, problem), cards, gateways, BotState(), TranslatorState(control), maintenance);
    }

    private ExtraState? BotState() {
        if (host.Bot is not { } bot) return null;
        try {
            var (exit, output) = runners.Captured(LocalBot.Control(bot, "status"));
            var status = LocalBot.ParseStatus(exit, output);
            return !status.Ok ? new ExtraState(null, "Status unavailable: " + status.Error)
                : status.StopPending ? new ExtraState(null, "Stopping") : new ExtraState(status.Running, status.Running ? "Running" : "Stopped");
        } catch (Exception e) when (e is IOException or InvalidOperationException or System.ComponentModel.Win32Exception) {
            return new ExtraState(null, "Status unavailable: " + e.Message);
        }
    }

    private ExtraState? TranslatorState(HostControl control) {
        if (control.Group == null) return null;
        try {
            var (exit, output) = runners.Captured(LocalHosting.GroupStep(control, "translator-status"));
            var status = LocalTranslator.ParseStatus(exit, output);
            if (status.Ok && !status.Configured) return null;
            return !status.Ok ? new ExtraState(null, "Status unavailable: " + status.Error)
                : new ExtraState(status.Running, status.Running ? (status.Answering ? "Running" : "Starting") : "Stopped");
        } catch (Exception e) when (e is IOException or InvalidOperationException or System.ComponentModel.Win32Exception) {
            return new ExtraState(null, "Status unavailable: " + e.Message);
        }
    }

    // Regions whose status names kind GATEWAY.
    private static HashSet<string> Gateways(string output) {
        var found = new HashSet<string>();
        var line = output.Split('\n').Select(text => text.Trim()).LastOrDefault(text => text.StartsWith('{'));
        try {
            if (line != null && JsonNode.Parse(line) is JsonObject json && json["regions"] is JsonObject regions)
                foreach (var (id, entry) in regions)
                    if (entry is JsonObject row && row["kind"] is JsonValue kind && kind.TryGetValue<string>(out var text) && text == "GATEWAY") found.Add(id);
        } catch (JsonException) { }
        return found;
    }

    // The status answer's "maintenance" (daily_maintenance.py status), or null when the host sends none.
    public static MaintenanceState? Maintenance(string output) {
        var line = output.Split('\n').Select(text => text.Trim()).LastOrDefault(text => text.StartsWith('{'));
        if (line == null) return null;
        try {
            using var document = JsonDocument.Parse(line);
            if (!document.RootElement.TryGetProperty("maintenance", out var daily) || daily.ValueKind != JsonValueKind.Object) return null;
            static bool Flag(JsonElement json, string name) => json.TryGetProperty(name, out var value) && value.ValueKind == JsonValueKind.True;
            return new MaintenanceState(LocalHosting.DescribeMaintenance(daily), Flag(daily, "running"), Flag(daily, "persistent"));
        } catch (JsonException) { return null; }
    }

    private void StartCheck(HostControl control) {
        if (now() - checkAt < CheckEvery || Interlocked.Exchange(ref checking, 1) == 1) return;
        checkAt = now();
        _ = Task.Run(() => {
            try {
                var step = control.Group != null ? LocalHosting.GroupStep(control, "check-update") : LocalHosting.ControlStep(control, "check-update");
                var (exit, output) = runners.Captured(step);
                if (control.Group != null) {
                    // RegionsBehind reads only a complete ok answer; an incomplete row stays unknown, as on the Host tab.
                    if (HostBoard.RegionsBehind(output) is { Count: > 0 } counts) behind = counts;
                } else if (UpdateCheck.Parse("server", exit, output) is { Ok: true, IsIncomplete: false } check) {
                    behind = new Dictionary<string, int> { ["server"] = check.Behind };
                }
            } catch (Exception e) when (e is IOException or InvalidOperationException or System.ComponentModel.Win32Exception) {
            } finally { Interlocked.Exchange(ref checking, 0); }
        });
    }
}
