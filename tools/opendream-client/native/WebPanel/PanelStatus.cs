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
            regions.Add(new JsonObject {
                ["id"] = card.Id, ["name"] = card.Name, ["mainland"] = card.Mainland,
                ["run"] = card.Run.ToString().ToLowerInvariant(), ["runText"] = card.RunText, ["players"] = card.Players,
                ["build"] = card.Build.ToString().ToLowerInvariant(), ["buildText"] = card.BuildText,
                ["activity"] = card.Activity, ["notes"] = card.Notes,
                ["lastSave"] = card.LastSuccessfulSave?.UtcDateTime.ToString("O"),
                ["clock"] = card.Clock?.Describe(), ["problems"] = problems,
            });
        }
        return new JsonObject {
            ["checkedAt"] = checkedAt?.UtcDateTime.ToString("O"), ["problem"] = problem,
            ["regions"] = regions, ["manager"] = new JsonArray([.. manager.Select(line => (JsonNode?)JsonValue.Create(line))]),
        };
    }
}

// Reads the board for the panel, at most once per StatusEvery however many phones ask, and the slower update check
// (a git fetch) at most once per CheckEvery, in the background. The host's own status snapshot is used when fresh.
public sealed class PanelBoard(HostProfile host, Func<ProcessStartInfo, (int Exit, string Output)>? run = null, Func<DateTimeOffset>? clock = null) {
    public static readonly TimeSpan StatusEvery = TimeSpan.FromSeconds(15);
    public static readonly TimeSpan CheckEvery = TimeSpan.FromMinutes(15);
    private readonly SemaphoreSlim gate = new(1, 1);
    private readonly Func<ProcessStartInfo, (int Exit, string Output)> runStep = run ?? LocalHosting.RunCaptured;
    private readonly Func<DateTimeOffset> now = clock ?? (() => DateTimeOffset.UtcNow);
    private JsonObject? last;
    private DateTimeOffset lastAt;
    private IReadOnlyDictionary<string, int>? behind;
    private DateTimeOffset checkAt = DateTimeOffset.MinValue;
    private int checking;

    public async Task<JsonObject> Read() {
        await gate.WaitAsync();
        try {
            if (last != null && now() - lastAt < StatusEvery) return last;
            last = await Task.Run(Build);
            lastAt = now();
            return last;
        } finally { gate.Release(); }
    }

    private JsonObject Build() {
        if (host.Control is not { } control) return PanelStatus.Project([], [], null, "This launcher has no server control configured (host.json control).");
        StartCheck(control);
        var cards = new List<RegionCard>();
        string? problem = null;
        DateTimeOffset? checkedAt = null;
        try {
            if (control.Group is { } group) {
                var (exit, output, sampled) = LocalHosting.GroupStatus(control, false, runStep, now());
                var answer = LocalHosting.ParseGroup("status", exit, output);
                if (answer.Ok) {
                    string? mainland = null;
                    try { mainland = LocalHosting.GroupRegions(group).FirstOrDefault(region => region.Mainland)?.Id; }
                    catch (Exception e) when (e is IOException or UnauthorizedAccessException or JsonException or InvalidDataException) { }
                    cards.AddRange(HostBoard.Regions(output, behind, mainland));
                    checkedAt = sampled ?? now();
                } else problem = answer.Message;
            } else {
                var (exit, output) = runStep(LocalHosting.ControlStep(control, "status"));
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
        return PanelStatus.Project(cards, other, checkedAt, problem);
    }

    private void StartCheck(HostControl control) {
        if (now() - checkAt < CheckEvery || Interlocked.Exchange(ref checking, 1) == 1) return;
        checkAt = now();
        _ = Task.Run(() => {
            try {
                var step = control.Group != null ? LocalHosting.GroupStep(control, "check-update") : LocalHosting.ControlStep(control, "check-update");
                var (exit, output) = runStep(step);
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
