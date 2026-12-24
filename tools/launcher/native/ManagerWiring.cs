using System.ComponentModel;
using System.Diagnostics;
using System.Text.Json;
using System.Text.RegularExpressions;
using Civ13.ServerManagement.Manager;

namespace Civ13.Launcher;

// The launcher's side of the self-healing manager (tools/server-management/Manager, design sec. 2-3).
// The manager library owns the loop, playbook, journal, state file and lock; this file only:
//  - runs host scripts for it through LocalHosting's bounded runner (LocalHostRunner),
//  - starts it headless (Civ13.exe --manage [--once]) or inside the window (ManagerHost),
//  - reads its state file and writes its command files for the window (ManagerView, ManagerCommands),
//  - turns that state into region board problems (ManagerAdvice).
// It never edits a lock, record or transfer file itself, and never runs an operator-confirmed fix on its own.

// IHostRunner over LocalHosting.RunCapturedSplit: "python -I -B <script> <args>", stdout's last line starting
// with "{" is the answer (the same rule as LocalHosting.ParseControl). The manager names scripts logically
// (Scripts.Gaia, Scripts.Group, Scripts.Transfer); only the configured gaia_host.py and shard_group.py can be run,
// by logical name, path or file name, and tools/transfer_storage/agent.py only for its "stuck" and "abort-stale" verbs.
public sealed record HostScripts(string Python, string GaiaHost, string ShardGroup, string TransferAgent) {
    public static readonly string[] TransferVerbs = ["stuck", "abort-stale"];

    // agent.py sits in the same checkout as shard_group.py: <repo>/scripts/shard-group -> <repo>/tools/transfer_storage.
    public static HostScripts From(HostControl control) {
        var group = control.Group ?? throw new InvalidDataException("The manager needs host.json control.group (it diagnoses the whole group).");
        var repo = Path.GetFullPath(Path.Combine(Path.GetDirectoryName(Path.GetFullPath(group.ShardScript))!, "..", ".."));
        return new HostScripts(control.Python, control.Script, group.ShardScript, Path.Combine(repo, "tools", "transfer_storage", "agent.py"));
    }
}

public sealed class LocalHostRunner(HostScripts paths, Func<ProcessStartInfo, (int Exit, string Output, string Error)>? run = null) : IHostRunner {
    public Task<HostReply> Run(string script, IReadOnlyList<string> args, TimeSpan limit, CancellationToken ct) =>
        Task.Run(() => RunNow(script, args, limit), ct);

    public HostReply RunNow(string script, IReadOnlyList<string> args, TimeSpan limit) {
        var step = Step(script, args).WithLimit(limit);
        try {
            var (exit, output, error) = (run ?? LocalHosting.RunCapturedSplit)(step);
            return new HostReply(exit, LastJson(output), error, false);
        } catch (LocalHosting.StepTimedOut timedOut) {
            return new HostReply(-1, null, timedOut.Message, true);
        } catch (Exception e) when (e is Win32Exception or IOException or InvalidOperationException) {
            return new HostReply(-1, null, e.Message, false);
        }
    }

    public ProcessStartInfo Step(string script, IReadOnlyList<string> args) {
        var path = Script(script, args);
        var step = new ProcessStartInfo(paths.Python) { UseShellExecute = false, CreateNoWindow = true,
            WorkingDirectory = Path.GetDirectoryName(path)!, RedirectStandardInput = true, RedirectStandardOutput = true, RedirectStandardError = true };
        foreach (var argument in new[] { "-I", "-B", path }) step.ArgumentList.Add(argument);
        foreach (var argument in args) step.ArgumentList.Add(argument ?? throw new ArgumentException("A host script argument is missing.", nameof(args)));
        return step;
    }

    private string Script(string script, IReadOnlyList<string> args) {
        if (Matches(script, Scripts.Transfer, paths.TransferAgent)) {
            if (args.Count == 0 || !HostScripts.TransferVerbs.Contains(args[0]))
                throw new ArgumentException("The manager may run the transfer agent only for stuck and abort-stale.", nameof(args));
            return paths.TransferAgent;
        }
        if (Matches(script, Scripts.Gaia, paths.GaiaHost)) return paths.GaiaHost;
        if (Matches(script, Scripts.Group, paths.ShardGroup)) return paths.ShardGroup;
        throw new ArgumentException("The manager may only run the configured gaia_host.py, shard_group.py or the transfer agent.", nameof(script));

        static bool Matches(string script, string logical, string known) =>
            script == logical || string.Equals(script, known, StringComparison.OrdinalIgnoreCase)
            || string.Equals(script, Path.GetFileName(known), StringComparison.OrdinalIgnoreCase)
            || string.Equals(script, Path.GetFileNameWithoutExtension(known), StringComparison.OrdinalIgnoreCase);
    }

    // The answer object, or null when the script printed none (ParseControl's "gave no answer").
    public static JsonElement? LastJson(string output) {
        var line = output.Split('\n').Select(text => text.Trim()).LastOrDefault(text => text.StartsWith('{'));
        if (line == null) return null;
        try {
            using var document = JsonDocument.Parse(line);
            return document.RootElement.ValueKind == JsonValueKind.Object ? document.RootElement.Clone() : null;
        } catch (JsonException) { return null; }
    }
}

// Where the manager's records live: <state_dir>/manager (design sec. 2.3). state_dir is the group config's
// "state_dir" when set, else its "root" (a group config has no state_dir of its own). Transfer stores are each
// region's <root>/<region>/data/shard-host/transfers.sqlite, as shard_group.region_config lays them out.
public static class ManagerPaths {
    public static HostPaths From(HostControl control) {
        var group = Group(control, out var config);
        Dictionary<string, string> stores = [];
        var root = Root(config);
        if (root != null && config.TryGetProperty("regions", out var regions) && regions.ValueKind == JsonValueKind.Array)
            foreach (var region in regions.EnumerateArray())
                if (region.ValueKind == JsonValueKind.Object && region.TryGetProperty("id", out var id) && id.ValueKind == JsonValueKind.String && id.GetString() is { Length: > 0 } name
                        && name.IndexOfAny(['/', '\\', ':']) < 0 && name is not ("." or ".."))
                    stores[name] = Path.Combine(root, name, "data", "shard-host", "transfers.sqlite");
        Dictionary<string, TransferAgentEndpoint>? agents = null;
        if (root != null) {
            try {
                var topology = Civ13.ServerManagement.Mesh.MeshConfig.ReadGroupFile(group.Config);
                if (topology.HasRemoteRegions) {
                    foreach (var region in topology.Regions) {
                        if (topology.IsRemote(region) && region.TransferPort is >= 1024 and <= 65535 and var transferPort) {
                            agents ??= new Dictionary<string, TransferAgentEndpoint>(StringComparer.Ordinal);
                            agents[region.Id] = new TransferAgentEndpoint(
                                $"http://127.0.0.1:{transferPort}",
                                Path.Combine(root, "remote-tokens", $"{region.Id}-transfer-token.txt"));
                        }
                    }
                }
            } catch (Exception e) when (e is IOException or UnauthorizedAccessException or InvalidDataException or JsonException) { }
        }
        return new HostPaths(group.Config, null, stores, agents);
    }

    public static string StateDir(HostControl control) {
        Group(control, out var config);
        if (config.TryGetProperty("state_dir", out var value) && value.ValueKind == JsonValueKind.String && value.GetString() is { Length: > 0 } dir && Path.IsPathFullyQualified(dir))
            return Path.GetFullPath(dir);
        return Root(config) ?? throw new InvalidDataException("The group config needs an absolute state_dir or root for the manager's records.");
    }

    public static string Folder(string stateDir) => ManagerFiles.Dir(stateDir);

    private static string? Root(JsonElement config) =>
        config.TryGetProperty("root", out var value) && value.ValueKind == JsonValueKind.String && value.GetString() is { Length: > 0 } root && Path.IsPathFullyQualified(root)
            ? Path.GetFullPath(root) : null;

    private static HostGroup Group(HostControl control, out JsonElement config) {
        var group = control.Group ?? throw new InvalidDataException("The manager needs host.json control.group (it diagnoses the whole group).");
        using var document = JsonDocument.Parse(File.ReadAllText(group.Config));
        if (document.RootElement.ValueKind != JsonValueKind.Object) throw new InvalidDataException("The group config is not a JSON object.");
        config = document.RootElement.Clone();
        return group;
    }
}

// One running manager: it takes the ManagerLock exactly once, here, and keeps it until disposed. The loop is driven
// with ReconcileLoop.Tick (which takes no lock); ReconcileLoop.RunAsync is never used, since it takes the lock again.
public sealed class ManagerSession : IDisposable {
    private readonly ManagerLock held;
    private readonly IClock clock;
    public ReconcileLoop Loop { get; }
    public string StateDir { get; }

    private ManagerSession(ManagerLock held, IClock clock, ReconcileLoop loop, string stateDir) { this.held = held; this.clock = clock; Loop = loop; StateDir = stateDir; }

    // Null when another manager (headless or a window) holds the lock.
    public static ManagerSession? Open(HostControl control, IClock? clock = null,
            Func<ProcessStartInfo, (int Exit, string Output, string Error)>? run = null,
            Civ13.ServerManagement.Mesh.IMeshClient? mesh = null,
            IReadOnlySet<string>? meshScopes = null) {
        var stateDir = ManagerPaths.StateDir(control);
        var paths = ManagerPaths.From(control);
        var scripts = HostScripts.From(control);
        var held = ManagerLock.TryAcquire(stateDir);
        if (held == null) return null;
        clock ??= new SystemClock();
        IHostRunner hostRunner = new LocalHostRunner(scripts, run);
        if (mesh != null) {
            try {
                var topology = Civ13.ServerManagement.Mesh.MeshConfig.ReadGroupFile(control.Group!.Config);
                if (topology.HasRemoteRegions)
                    hostRunner = new Civ13.ServerManagement.Mesh.MeshHostRunner(
                        hostRunner, mesh, topology.ToRegionMap(paths.TransferStores, paths.TransferAgents),
                        meshScopes ?? Civ13.ServerManagement.Mesh.MeshScopes.All);
            } catch (Exception e) when (e is IOException or UnauthorizedAccessException or InvalidDataException or JsonException) { }
        }
        return new ManagerSession(held, clock, new ReconcileLoop(hostRunner, clock, stateDir, paths), stateDir);
    }

    public Task Tick(CancellationToken cancel) => Loop.Tick(cancel);

    // ReconcileLoop.RunAsync's schedule, under the lock this session already holds.
    public async Task Run(CancellationToken cancel) {
        while (!cancel.IsCancellationRequested) {
            try {
                await Loop.Tick(cancel);
                await clock.Delay(Loop.Busy ? ReconcileLoop.BusyInterval : ReconcileLoop.IdleInterval, cancel);
            } catch (OperationCanceledException) when (cancel.IsCancellationRequested) { break; }
        }
    }

    public void Dispose() => held.Dispose();
}

// Civ13.exe --manage [--once] [--root <folder>]: the headless manager. --once runs one observe/classify/act/record
// tick and exits; without it the loop runs until Ctrl+C. Exit 0 ran, 2 not set up, 3 another manager holds the lock.
public static class ManageCommand {
    public const string Option = "--manage";

    public static (bool Once, string? Root) Parse(string[] args) {
        if (args.Length == 0 || args[0] != Option) throw new ArgumentException("Not a --manage command.");
        var once = false;
        string? root = null;
        for (var index = 1; index < args.Length; index++) {
            if (args[index] == "--once" && !once) once = true;
            else if (args[index] == "--root" && root == null && index + 1 < args.Length) {
                root = args[++index];
                if (!Path.IsPathFullyQualified(root)) throw new ArgumentException("--root takes an absolute folder.");
            } else throw new ArgumentException("--manage takes only --once and --root <absolute folder>.");
        }
        return (once, root);
    }

    public static async Task<int> Run(string[] args, TextWriter output, CancellationToken cancel,
            IClock? clock = null, Func<ProcessStartInfo, (int Exit, string Output, string Error)>? run = null) {
        var (once, explicitRoot) = Parse(args);
        var root = explicitRoot ?? Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "Civ13");
        var host = LocalHosting.Load(root);
        if (host?.Control is not { Group: not null } control) {
            output.WriteLine("Manager: no host.json with control.group in " + root + ". Set up a region group first (Host server tab > Setup details).");
            return 2;
        }
        Civ13.ServerManagement.Mesh.IMeshClient? mesh = null;
        if (host.Mesh is { Enabled: true } && Civ13.ServerManagement.Mesh.MeshIpcInfo.Read(LocalMesh.StateDir(root), out _) is { } meshInfo)
            mesh = Civ13.ServerManagement.Mesh.MeshClient.For(meshInfo, Limits.Long);
        using var session = ManagerSession.Open(control, clock, run, mesh);
        if (session == null) {
            output.WriteLine("Manager: another manager (headless or a launcher window) already runs for " + ManagerPaths.StateDir(control) + ". Close it first, or view it in the launcher.");
            return 3;
        }
        output.WriteLine("Manager: records in " + ManagerPaths.Folder(session.StateDir));
        // The groups beside the main one get a manager each; one that cannot start is reported and changes nothing here.
        var sessions = new List<ManagerSession> { session };
        try {
            var (groups, problems) = LocalHosting.ServedGroups(control.Group);
            foreach (var problem in problems) output.WriteLine("Manager: " + problem);
            foreach (var served in groups.Where(served => served.Group.Beside)) {
                try {
                    if (ManagerSession.Open(control with { Group = served.Group }, clock, run, mesh) is not { } beside) {
                        output.WriteLine($"Manager: another manager already runs for {served.Name}.");
                        continue;
                    }
                    sessions.Add(beside);
                    output.WriteLine($"Manager: records of {served.Name} in " + ManagerPaths.Folder(beside.StateDir));
                } catch (Exception e) when (e is IOException or UnauthorizedAccessException or InvalidDataException or JsonException) {
                    output.WriteLine($"Manager: {served.Name} is left out: " + e.Message);
                }
            }
            if (once) foreach (var each in sessions) await each.Tick(cancel);
            else await Task.WhenAll(sessions.Select(each => each.Run(cancel)));
            foreach (var each in sessions)
                if (ManagerView.TryRead(each.StateDir) is { } state) foreach (var line in ManagerAdvice.Lines(state)) output.WriteLine(line);
        } finally { foreach (var beside in sessions.Skip(1)) beside.Dispose(); }
        return 0;
    }
}

// The window's own manager: the same session, run in-process when no headless manager holds the lock (design 2.4).
// Null from Start means another manager runs; the window then only views its state and sends commands.
public sealed class ManagerHost : IDisposable {
    private readonly ManagerSession session;
    private readonly CancellationTokenSource stop = new();
    public string StateDir => session.StateDir;
    public Task Running { get; }

    private ManagerHost(ManagerSession session) {
        this.session = session;
        Running = Task.Run(() => session.Run(stop.Token));
    }

    public static ManagerHost? Start(HostControl control, IClock? clock = null,
            Func<ProcessStartInfo, (int Exit, string Output, string Error)>? run = null,
            Civ13.ServerManagement.Mesh.IMeshClient? mesh = null,
            IReadOnlySet<string>? meshScopes = null) =>
        ManagerSession.Open(control, clock, run, mesh, meshScopes) is { } session ? new ManagerHost(session) : null;

    public void Dispose() {
        stop.Cancel();
        try { Running.Wait(TimeSpan.FromSeconds(10)); } catch (AggregateException) { }
        session.Dispose();
        stop.Dispose();
    }
}

public sealed record ManagerFinding(string Region, string Id, string Class, string Decision, int Attempts, string? Step);
public sealed record ManagerEscalation(string Region, string Id, string Step, string Since);

// state.json schema 1 as the window shows it (design sec. 2.3), read-only.
public sealed record ManagerView(int Pid, long Tick, IReadOnlyList<ManagerFinding> Findings, IReadOnlyList<ManagerEscalation> Escalations) {
    public static string PathOf(string stateDir) => ManagerFiles.State(stateDir);

    // Null when no manager has written a state yet or it does not parse (the board then shows nothing from it).
    public static ManagerView? TryRead(string stateDir) {
        try { return File.Exists(PathOf(stateDir)) ? Parse(File.ReadAllText(PathOf(stateDir))) : null; }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException or InvalidDataException or JsonException) { return null; }
    }

    public static ManagerView Parse(string text) {
        using var document = JsonDocument.Parse(text);
        var json = document.RootElement;
        if (json.ValueKind != JsonValueKind.Object || !json.TryGetProperty("schema", out var schema) || schema.ValueKind != JsonValueKind.Number || schema.GetInt32() != 1)
            throw new InvalidDataException("Manager state requires schema 1.");
        static string? Str(JsonElement e, string name) => e.TryGetProperty(name, out var v) && v.ValueKind == JsonValueKind.String ? v.GetString() : null;
        static long Num(JsonElement e, string name) => e.TryGetProperty(name, out var v) && v.ValueKind == JsonValueKind.Number && v.TryGetInt64(out var n) ? n : 0;
        var findings = new List<ManagerFinding>();
        if (json.TryGetProperty("regions", out var regions) && regions.ValueKind == JsonValueKind.Object)
            foreach (var region in regions.EnumerateObject()) {
                if (!region.Value.TryGetProperty("findings", out var list) || list.ValueKind != JsonValueKind.Array) continue;
                foreach (var item in list.EnumerateArray()) {
                    if (item.ValueKind != JsonValueKind.Object || Str(item, "id") is not { } id) continue;
                    findings.Add(new(region.Name, id, Str(item, "class") ?? "escalate", Str(item, "decision") ?? "escalate", (int)Num(item, "attempts"), Str(item, "step")));
                }
            }
        var escalations = new List<ManagerEscalation>();
        if (json.TryGetProperty("escalations", out var raised) && raised.ValueKind == JsonValueKind.Array)
            foreach (var item in raised.EnumerateArray()) {
                if (item.ValueKind != JsonValueKind.Object || Str(item, "region") is not { } region || Str(item, "id") is not { } id) continue;
                var since = item.TryGetProperty("since", out var s) ? s.ValueKind == JsonValueKind.String ? s.GetString()! : s.GetRawText() : "";
                escalations.Add(new(region, id, Str(item, "step") ?? "Check the region's status and log.", since));
            }
        return new ManagerView((int)Num(json, "pid"), Num(json, "tick"), findings, escalations);
    }
}

// Command files the manager consumes and deletes (design sec. 2.4), written through the Manager library's
// Commands.Send. run_fix only carries the operator-confirmed fixes the playbook itself never runs
// (ReconcileLoop.OperatorFixes); the window asks first, exactly as for its own buttons. An ack names the
// escalation's "since", so it never clears a newer escalation.
public static class ManagerCommands {
    public static readonly string[] Commands = ["ack", "pause", "resume", "run_fix"];
    public static IEnumerable<string> OperatorFixes => ReconcileLoop.OperatorFixes.Keys;
    private static readonly Regex RegionId = new("^[a-z0-9][a-z0-9_-]{0,31}$");
    private static readonly Regex FindingId = new("^[A-Z][0-9]{1,2}$");

    public static string Write(string stateDir, string cmd, string? region = null, string? finding = null, string? fix = null, DateTimeOffset? since = null) {
        if (!Commands.Contains(cmd)) throw new ArgumentException("Unknown manager command.", nameof(cmd));
        if (region != null && !RegionId.IsMatch(region)) throw new ArgumentException("Not a region id.", nameof(region));
        if (finding != null && !FindingId.IsMatch(finding)) throw new ArgumentException("Not a finding id.", nameof(finding));
        if (cmd == "ack" && (region == null || finding == null || since == null)) throw new ArgumentException("ack names one region, finding and escalation time.");
        if (cmd != "ack" && since != null) throw new ArgumentException("Only ack names an escalation time.", nameof(since));
        if (cmd == "run_fix" ? fix == null || region == null || !OperatorFixes.Contains(fix) : fix != null)
            throw new ArgumentException("run_fix takes one region and one operator-confirmed fix; other commands take none.", nameof(fix));
        if (cmd is "pause" or "resume" && (region != null || finding != null)) throw new ArgumentException("pause and resume act on the whole manager.");
        return Civ13.ServerManagement.Manager.Commands.Send(stateDir, new ManagerCommand(1, cmd, region, finding, fix, since));
    }
}

// Board problems from the manager's state, classified once more against this launcher's Playbook: a finding the
// playbook does not know is shown as needing the operator even when the state says the manager is acting
// (the launcher may only make a verdict stricter, design sec. 3.1).
public static class ManagerAdvice {
    public const string AckPrefix = "manager-ack:";

    // "manager-ack:<id>@<since>" back to the finding and the escalation time the operator saw.
    public static (string Finding, DateTimeOffset Since)? ParseAck(string action) {
        if (!action.StartsWith(AckPrefix, StringComparison.Ordinal)) return null;
        var rest = action[AckPrefix.Length..];
        var at = rest.IndexOf('@');
        if (at <= 0 || !DateTimeOffset.TryParse(rest[(at + 1)..], System.Globalization.CultureInfo.InvariantCulture, System.Globalization.DateTimeStyles.RoundtripKind, out var since)) return null;
        return (rest[..at], since);
    }

    public static bool Known(string id) => Playbook.Entries.ContainsKey(id);

    public static RegionProblem? Problem(ManagerFinding finding, IReadOnlyList<ManagerEscalation> escalations) {
        if (escalations.FirstOrDefault(e => e.Region == finding.Region && e.Id == finding.Id) is { } escalation) return Raised(escalation);
        if (finding.Decision == "escalate" || finding.Class == "escalate" || !Known(finding.Id))
            return Raised(new ManagerEscalation(finding.Region, finding.Id, finding.Step ?? "Check the region's status and log, then use its fix buttons.", ""));
        return new RegionProblem("manager:" + finding.Id,
            $"The manager is fixing {finding.Id} by itself ({(finding.Decision == "act" ? "acting" : "waiting")}, attempt {Math.Max(1, finding.Attempts)}).",
            "Nothing to do; it escalates here if the fix does not hold.", [new RegionFix("Check status", RegionFix.CheckStatus)], ProblemSeverity.Waiting, finding.Id);
    }

    private static RegionProblem Raised(ManagerEscalation escalation) =>
        new("manager:" + escalation.Id, $"The manager stopped at {escalation.Id} and needs you.", escalation.Step,
            [new RegionFix("Acknowledge", AckPrefix + escalation.Id + "@" + escalation.Since)], ProblemSeverity.NeedsYou, escalation.Since);

    // Adds the manager's problems to their region cards; returns the cards and the lines for regions not on the board.
    public static (IReadOnlyList<RegionCard> Cards, IReadOnlyList<string> Other) Merge(IReadOnlyList<RegionCard> cards, ManagerView? state) {
        if (state == null) return (cards, []);
        var entries = state.Findings.Select(f => (f.Region, f.Id, Problem: Problem(f, state.Escalations)))
            .Concat(state.Escalations.Where(e => !state.Findings.Any(f => f.Region == e.Region && f.Id == e.Id)).Select(e => (e.Region, e.Id, Problem: (RegionProblem?)Raised(e))))
            .Where(entry => entry.Problem != null).ToList();
        var merged = cards.Select(card => {
            var mine = entries.Where(entry => entry.Region == card.Id).Select(entry => entry.Problem!).ToList();
            return mine.Count == 0 ? card : card with { Problems = [.. card.Problems, .. mine] };
        }).ToList();
        var other = entries.Where(entry => !cards.Any(card => card.Id == entry.Region))
            .Select(entry => $"Manager, {entry.Region}: {entry.Problem!.Text} {entry.Problem.NextStep}").ToList();
        return (merged, other);
    }

    public static IEnumerable<string> Lines(ManagerView state) {
        yield return $"Manager tick {state.Tick}: {state.Findings.Count} finding(s), {state.Escalations.Count} need you.";
        foreach (var finding in state.Findings)
            yield return $"  {finding.Region} {finding.Id}: {finding.Decision} (class {finding.Class}, attempt {finding.Attempts})";
        foreach (var escalation in state.Escalations)
            yield return $"  NEEDS YOU {escalation.Region} {escalation.Id}: {escalation.Step}";
    }
}
