using System.Text.Json;

namespace Civ13.ServerManagement.Manager;

// Observe -> classify -> act (at most one mutating call per region per tick) -> record. DESIGN.md sec. 2.
public sealed class ReconcileLoop(IHostRunner runner, IClock clock, string stateDir, HostPaths paths) {
    public static readonly TimeSpan BusyInterval = TimeSpan.FromSeconds(5);
    public static readonly TimeSpan IdleInterval = TimeSpan.FromSeconds(30);

    // Operator-confirmed fixes: only ever run from a run_fix command, never by the Playbook.
    public static readonly IReadOnlyDictionary<string, (string Script, string Action)> OperatorFixes = new Dictionary<string, (string, string)> {
        ["unlock"] = (Scripts.Group, "unlock"),
        ["force-unlock"] = (Scripts.Group, "force-unlock"),
        ["kill"] = (Scripts.Group, "kill"),
        ["clear-travel-hold"] = (Scripts.Group, "clear-travel-hold"),
        ["match-mainland"] = (Scripts.Group, "match-mainland"),
    };

    readonly Journal journal = new(stateDir);
    readonly Dictionary<(string Region, string Id), FindingHistory> history = [];
    readonly Dictionary<(string Region, string Id), DateTimeOffset> escalatedSince = [];
    readonly Dictionary<(string Region, string Id), string> escalatedStep = [];
    // Every automatic action per finding, kept across operator acks: an ack resets the retry bound, never this cap.
    readonly Dictionary<(string Region, string Id), List<DateTimeOffset>> actionLog = [];
    public static readonly TimeSpan CapWindow = TimeSpan.FromHours(24);
    public const int CapActions = 8;
    // How long a vanished finding keeps its history (attempts, first_seen, outcomes).
    public static readonly TimeSpan CoolDown = Playbook.FlapWindow;
    readonly DateTimeOffset started = clock.Now;
    long tick;
    public bool Paused { get; private set; }
    public bool Busy { get; private set; }
    public IReadOnlyDictionary<(string Region, string Id), FindingHistory> History => history;

    public async Task RunAsync(CancellationToken ct) {
        using var held = ManagerLock.TryAcquire(stateDir) ?? throw new InvalidOperationException("Another manager holds " + ManagerFiles.Lock(stateDir));
        while (!ct.IsCancellationRequested) {
            await Tick(ct);
            try { await clock.Delay(Busy ? BusyInterval : IdleInterval, ct); } catch (OperationCanceledException) { break; }
        }
    }

    public async Task Tick(CancellationToken ct) {
        tick++;
        var now = clock.Now;
        await HandleCommands(now, ct);
        var (findings, observed) = await Observe(ct);
        var seen = findings.Select(f => (f.Region, f.Id)).ToHashSet();
        // A failed diagnose says nothing about the other findings: keep them untouched. A finding that is
        // really gone keeps its history for the cool-down window; one that failed, timed out or escalated
        // after an automatic action keeps it until an operator acks, so a failing heal runs at most its bound,
        // ever. An escalation the manager never acted on (T9, P17 and other no-fix rows) bounds nothing, so it
        // clears by itself once the finding has stayed gone for the cool-down.
        foreach (var (key, h) in observed ? history.ToList() : []) {
            if (seen.Contains(key)) continue;
            h.GoneAt ??= now;
            if (now - h.GoneAt.Value < CoolDown) continue;
            if (NeverActed(h) && escalatedSince.Remove(key)) {
                escalatedStep.Remove(key);
                journal.Append(new JournalLine(now, key.Region, key.Id, "", "cleared", null, null, "gone for " + CoolDown.TotalMinutes + " min with no automatic action"));
            }
            var sticky = h.Failures > 0 || h.TimedOut || escalatedSince.ContainsKey(key);
            if (!sticky) history.Remove(key);
        }
        var regions = new Dictionary<string, List<StateFinding>>();
        var actedRegions = new HashSet<string>();
        Busy = false;
        foreach (var f in findings) {
            var key = (f.Region, f.Id);
            if (!history.TryGetValue(key, out var h)) history[key] = h = FindingHistory.New(now);
            h.GoneAt = null;
            var decision = Playbook.Classify(f, h, now);
            if (decision is Act && RecentActions(key, now) >= CapActions)
                decision = new Escalate($"Needed {CapActions} automatic fixes in {CapWindow.TotalHours:0} h; find the cause before acking again: "
                    + (f.Step ?? (Playbook.Entries.TryGetValue(f.Id, out var capped) ? capped.Step : f.Detail)));
            string? action = null, result = null;
            DateTimeOffset? next = null;
            string? step = null;
            switch (decision) {
                case Act a when Paused:
                    result = "paused"; action = Describe(a); break;
                case Act a when actedRegions.Contains(f.Region):
                    result = "deferred"; action = Describe(a); next = now + BusyInterval; Busy = true; break;
                case Act a:
                    actedRegions.Add(f.Region); Busy = true; action = Describe(a);
                    result = await Perform(a, f, h, now, ct);
                    if (h.TimedOut || result.StartsWith("no store")) {
                        step = result.StartsWith("no store") ? result + ": " + (f.Step ?? f.Detail)
                            : $"{Describe(a)} ran past its limit and may be half done: check {f.Region} before acting";
                        Escalated(key, now, step);
                    }
                    next = now + Playbook.Backoff[Math.Min(Math.Max(h.Attempts - 1, 0), Playbook.Backoff.Length - 1)];
                    break;
                case Wait w:
                    next = w.Until; Busy = true;
                    // Wait rows (L4, V*) count polls; a backoff wait on a heal row does not use up an attempt.
                    if (Playbook.Entries.TryGetValue(f.Id, out var row) && row.Kind == AutoKind.Wait) h.Attempts++;
                    break;
                case Escalate e:
                    step = e.Step;
                    Escalated(key, now, step);
                    break;
                case Info i: step = i.Note; break;
            }
            var name = decision.GetType().Name.ToLowerInvariant();
            journal.Append(new JournalLine(now, f.Region, f.Id, ClassName(f.Class), name, action, result, step ?? f.Detail));
            if (!regions.TryGetValue(f.Region, out var list)) regions[f.Region] = list = [];
            list.Add(new StateFinding(f.Id, ClassName(f.Class), name, h.Attempts, h.FirstSeen, next, step));
        }
        StateFile.Write(stateDir, new ManagerState(1, Environment.ProcessId, started, tick, Paused,
            regions.ToDictionary(p => p.Key, p => new StateRegion(p.Value)),
            escalatedSince.Select(p => new StateEscalation(p.Key.Region, p.Key.Id, escalatedStep.GetValueOrDefault(p.Key) ?? "", p.Value)).ToList()));
    }

    static bool NeverActed(FindingHistory h) => h.Attempts == 0 && h.Heals == 0 && h.Failures == 0 && !h.TimedOut && h.LastAction == null;

    void Escalated((string, string) key, DateTimeOffset now, string step) {
        if (!escalatedSince.ContainsKey(key)) escalatedSince[key] = now;
        escalatedStep[key] = step;
    }

    static string ClassName(SafetyClass c) => c switch { SafetyClass.Safe => "safe", SafetyClass.BoundedRetry => "bounded_retry", _ => "escalate" };
    static string Describe(Act a) => a.Script + " " + string.Join(' ', a.Args);

    int RecentActions((string, string) key, DateTimeOffset now) {
        if (!actionLog.TryGetValue(key, out var times)) return 0;
        times.RemoveAll(t => now - t >= CapWindow);
        if (times.Count == 0) actionLog.Remove(key);
        return times.Count;
    }

    async Task<string> Perform(Act a, Finding f, FindingHistory h, DateTimeOffset now, CancellationToken ct) {
        h.Attempts++; h.LastAction = now;
        var key = (f.Region, f.Id);
        if (!actionLog.TryGetValue(key, out var times)) actionLog[key] = times = [];
        times.Add(now);
        var argv = paths.Argv(a.Script, f.Region, a.Args);
        if (argv == null) { h.Failures++; h.LastFailed = now; return "no store for region " + f.Region; }
        HostReply reply;
        try { reply = await runner.Run(a.Script, argv, Limits.For(a.Args[0]), ct); }
        catch (Exception e) when (e is not OperationCanceledException) { h.Failures++; h.LastFailed = now; return "error: " + Trim(e.Message); }
        if (reply.TimedOut) { h.TimedOut = true; h.Failures++; h.LastFailed = now; return "timeout"; }
        var json = reply.Json;
        string? fail = null;
        if (json is { ValueKind: JsonValueKind.Object } o) {
            // A start that reached a world already up: shard_group refuses it before writing anything
            // (tests/gaia_host test_manager_start_leaves_a_running_world_alone), so it is neither a fix nor a failure.
            if (a.Args[0] == "start" && AlreadyRunning(o)) return "already running";
            var ok = !o.TryGetProperty("ok", out var okv) || okv.ValueKind == JsonValueKind.True;
            var hasAccepted = o.TryGetProperty("accepted", out var acc) && acc.ValueKind == JsonValueKind.Object && acc.EnumerateObject().Any();
            if (FormatRefusals(o) is { } refused && (!ok || !hasAccepted)) fail = "refused: " + refused;
            else {
                bool True(string k) => o.TryGetProperty(k, out var v) && v.ValueKind == JsonValueKind.True;
                var done = a.Args[0] switch { "heal" => True("healed"), "abort-stale" => True("aborted"), _ => ok && reply.Exit == 0 };
                if (done) { h.Heals++; h.LastHealed = now; return "healed"; }
                if (!ok && o.TryGetProperty("error", out var err) && err.ValueKind == JsonValueKind.String) fail = "error: " + Trim(err.GetString()!);
            }
        } else if (a.Args[0] is not ("heal" or "abort-stale") && reply.Exit == 0) { h.Heals++; h.LastHealed = now; return "ok"; }
        h.Failures++; h.LastFailed = now;
        return fail ?? "failed exit " + reply.Exit;
    }

    static string? FormatRefusals(JsonElement o) {
        if (!o.TryGetProperty("refused", out var r)) return null;
        if (r.ValueKind == JsonValueKind.String) return r.GetString() is { Length: > 0 } s ? s : "no reason given";
        if (r.ValueKind == JsonValueKind.Object) {
            var parts = r.EnumerateObject()
                .Select(p => p.Name + ": " + (p.Value.ValueKind == JsonValueKind.String ? p.Value.GetString() : p.Value.GetRawText()))
                .ToList();
            return parts.Count > 0 ? string.Join("; ", parts) : null;
        }
        return null;
    }

    static bool AlreadyRunning(JsonElement o) =>
        o.TryGetProperty("refused", out var r) && r.ValueKind == JsonValueKind.Object && r.EnumerateObject().Any()
        && r.EnumerateObject().All(p => p.Value.ValueKind == JsonValueKind.String && p.Value.GetString()!.Contains("already running", StringComparison.OrdinalIgnoreCase))
        && !(o.TryGetProperty("accepted", out var acc) && acc.ValueKind == JsonValueKind.Object && acc.EnumerateObject().Any());

    async Task<(List<Finding>, bool)> Observe(CancellationToken ct) {
        HostReply reply;
        try { reply = await runner.Run(Scripts.Group, [.. paths.Prefix(Scripts.Group), "diagnose"], Limits.Status, ct); }
        catch (Exception e) when (e is not OperationCanceledException) { reply = new HostReply(-1, null, e.Message, false); }
        if (reply.TimedOut || reply.Json is not { ValueKind: JsonValueKind.Object } o || !o.TryGetProperty("findings", out var arr)
            || arr.ValueKind != JsonValueKind.Array || (o.TryGetProperty("ok", out var ok) && ok.ValueKind == JsonValueKind.False))
            return ([new Finding("P17", "group", SafetyClass.BoundedRetry, reply.TimedOut ? "diagnose timed out" : "diagnose gave no usable reply: " + Trim(reply.Stderr), null, null)], false);
        var list = new List<Finding>();
        foreach (var item in arr.EnumerateArray()) {
            var f = ParseFinding(item);
            if (f != null) list.Add(f);
        }
        return (list, true);
    }

    static string Trim(string s) => s.Length > 200 ? s[^200..] : s;

    public static Finding? ParseFinding(JsonElement e) {
        string? S(string k) => e.TryGetProperty(k, out var v) && v.ValueKind == JsonValueKind.String ? v.GetString() : null;
        var id = S("id"); var region = S("region");
        if (id == null || region == null) return null;
        // Anything unrecognised is treated as escalate: never looser than the host said.
        var cls = S("class") switch { "safe" => SafetyClass.Safe, "bounded_retry" => SafetyClass.BoundedRetry, _ => SafetyClass.Escalate };
        Dictionary<string, string>? ev = null;
        if (e.TryGetProperty("evidence", out var evo) && evo.ValueKind == JsonValueKind.Object) {
            ev = [];
            foreach (var p in evo.EnumerateObject())
                ev[p.Name] = p.Value.ValueKind switch {
                    JsonValueKind.String => p.Value.GetString()!, JsonValueKind.True => "true", JsonValueKind.False => "false", _ => p.Value.GetRawText() };
        }
        return new Finding(id, region, cls, S("detail") ?? "", S("heal"), S("step"), ev);
    }

    async Task HandleCommands(DateTimeOffset now, CancellationToken ct) {
        foreach (var (file, cmd) in Commands.Drain(stateDir)) {
            if (cmd == null) { journal.Append(new JournalLine(now, "", "", "", "command", null, "rejected", "malformed command " + file)); continue; }
            string result = "ok";
            string? action = null;
            switch (cmd.Cmd) {
                case "pause": Paused = true; break;
                case "resume": Paused = false; break;
                case "ack":
                    // An ack names the escalation it saw (its "since"); it never applies to a newer one.
                    if (cmd.Region == null || cmd.Finding == null) result = "rejected: ack needs region and finding";
                    else if (!escalatedSince.TryGetValue((cmd.Region, cmd.Finding), out var since)) result = "rejected: no current escalation";
                    else if (cmd.Since is not { } seen || seen.ToUnixTimeMilliseconds() != since.ToUnixTimeMilliseconds()) result = "rejected: stale ack (escalation since " + since.ToString("o") + ")";
                    else { var k = (cmd.Region, cmd.Finding); history.Remove(k); escalatedSince.Remove(k); escalatedStep.Remove(k); }
                    break;
                case "run_fix":
                    if (cmd.Fix == null || cmd.Region == null || !OperatorFixes.TryGetValue(cmd.Fix, out var fix)) { result = "rejected: unknown fix"; break; }
                    var args = new[] { fix.Action, "--region", cmd.Region };
                    action = fix.Script + " " + string.Join(' ', args);
                    var argv = paths.Argv(fix.Script, cmd.Region, args);
                    if (argv == null) { result = "rejected: cannot build argv for " + fix.Script; break; }
                    HostReply reply;
                    try { reply = await runner.Run(fix.Script, argv, Limits.For(fix.Action), ct); }
                    catch (Exception e) when (e is not OperationCanceledException) { result = "error: " + Trim(e.Message); break; }
                    if (reply.TimedOut) {
                        result = "timeout";
                        Escalated((cmd.Region, "fix:" + cmd.Fix), now, $"{action} ran past its limit and may be half done: check {cmd.Region}");
                    } else if (reply.Json is { ValueKind: JsonValueKind.Object } fixJson) {
                        var ok = !fixJson.TryGetProperty("ok", out var okv) || okv.ValueKind == JsonValueKind.True;
                        var hasAccepted = fixJson.TryGetProperty("accepted", out var acc) && acc.ValueKind == JsonValueKind.Object && acc.EnumerateObject().Any();
                        if (FormatRefusals(fixJson) is { } refused && (!ok || !hasAccepted)) result = "refused: " + refused;
                        else if (!ok && fixJson.TryGetProperty("error", out var err) && err.ValueKind == JsonValueKind.String) result = "error: " + Trim(err.GetString()!);
                        else result = "exit " + reply.Exit;
                    } else {
                        result = "exit " + reply.Exit;
                    }
                    break;
            }
            journal.Append(new JournalLine(now, cmd.Region ?? "", cmd.Finding ?? "", "", "command:" + cmd.Cmd, action, result, cmd.Fix));
        }
    }
}
