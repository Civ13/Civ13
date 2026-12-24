using System.ComponentModel;
using System.Diagnostics;
using System.Globalization;
using System.Net.Sockets;
using System.Security.Cryptography;
using System.Text;
using System.Text.Json;

namespace Civ13.Launcher;

// Operator-only DreamDaemon hosting. Enabled only by <launcher root>\host.json, so
// player installs are unchanged. Starting the server also starts the configured
// Civilizationbot portable supervisor unless it is already running.
public sealed record HostBot(string Php, string Root, string Profile, int HttpPort);
public sealed record HostUpdate(string Git, string Branch);
// Civ13's scripts/gaia-host/gaia_host.py: the same start/save-and-stop/restart/update path the bot uses.
public sealed record HostControl(string Python, string Script, string Config, HostGroup? Group = null);
// The region group the server belongs to (control.group in host.json): scripts/shard-group/shard_group.py
// acts on every region at once, and scripts/windows/host's deploy.bat and restart-host.bat run the
// whole save, pull, compile and start sequence and restart the host service. All three come from the
// same checkout as control.script, so host.json names only the group config.
// Beside: not host.json's group but one its config names in also_serve (ServedGroups).
public sealed record HostGroup(string Config, string ShardScript, string Deploy, string RestartHost, bool Beside = false);
// A group the host service runs, as the Host server tab lists it.
public sealed record ServedGroup(string Name, HostGroup Group);
public sealed record HostProfile(string GameDirectory, string World, int Port, HostBot? Bot, HostUpdate? Update = null, HostControl? Control = null,
    HostMesh? Mesh = null, string? MeshProblem = null);
// The rigmesh node this launcher runs beside it (host.json "mesh"; launchers before 1.9 skip it). Root is a
// BSM tools/mesh-node folder with bin/bsm-mesh and its Composer vendor folder; Php is optional and, when set,
// is the only PHP tried (see MeshPhp). Enabled false keeps the tab but never starts the node.
public sealed record HostMesh(bool Enabled, string Root, string? Php);
// One answer from the control script. Busy means an action is still running in its worker.
public sealed record ControlAnswer(bool Ok, string Message, bool Busy);

public static class LocalHosting {
    public const string MenuKey = "H";
    public const string FileName = "host.json";
    // shard_group.py MAX_REGIONS: the most regions a group holds, so every list of them reads them all.
    public const int MaxRegions = 512;
    public static string Menu => MenuKey + ": Host local DreamDaemon server";

    public static HostProfile? Load(string root) {
        var path = Path.Combine(root, FileName);
        if (!File.Exists(path)) return null;
        using var document = JsonDocument.Parse(File.ReadAllText(path));
        var json = document.RootElement;
        if (json.ValueKind != JsonValueKind.Object || !json.TryGetProperty("schema", out var schema)
                || schema.ValueKind != JsonValueKind.Number || !schema.TryGetInt32(out var format) || format != 1)
            throw new InvalidDataException("host.json requires schema 1.");
        var game = AbsoluteDirectory(Text(json, "game_directory"), "game_directory");
        var world = Text(json, "world");
        if (Path.GetFileName(world) != world || !world.EndsWith(".dmb", StringComparison.OrdinalIgnoreCase) || !File.Exists(Path.Combine(game, world)))
            throw new InvalidDataException("host.json world must name a compiled .dmb inside game_directory.");
        var port = Port(json, "port");
        HostUpdate? update = null;
        if (json.TryGetProperty("update", out var updateJson) && updateJson.ValueKind != JsonValueKind.Null) {
            var git = AbsoluteFile(Text(updateJson, "git"), "update.git");
            var branch = Text(updateJson, "branch");
            if (!System.Text.RegularExpressions.Regex.IsMatch(branch, "^[A-Za-z0-9._/-]{1,100}$") || branch.StartsWith('-') || branch.Contains(".."))
                throw new InvalidDataException("host.json update.branch must be a plain branch name.");
            if (!File.Exists(Path.Combine(game, Path.ChangeExtension(world, ".dme"))))
                throw new InvalidDataException("host.json update requires the world's .dme beside it in game_directory.");
            update = new HostUpdate(git, branch);
        }
        HostControl? control = null;
        if (json.TryGetProperty("control", out var controlJson) && controlJson.ValueKind != JsonValueKind.Null) {
            if (update != null) throw new InvalidDataException("host.json control already updates the server; remove the update section.");
            var script = AbsoluteFile(Text(controlJson, "script"), "control.script");
            HostGroup? group = null;
            if (controlJson.TryGetProperty("group", out var groupJson) && groupJson.ValueKind != JsonValueKind.Null) {
                var repository = Path.GetFullPath(Path.Combine(Path.GetDirectoryName(script)!, "..", ".."));
                string Beside(string relative) {
                    var path = Path.Combine(repository, relative);
                    return File.Exists(path) ? path : throw new InvalidDataException($"host.json control.group needs {relative} in the checkout of control.script.");
                }
                group = new HostGroup(AbsoluteFile(Text(controlJson, "group"), "control.group"),
                    Beside(Path.Combine("scripts", "shard-group", "shard_group.py")),
                    Beside(Path.Combine("scripts", "windows", "host", "deploy.bat")),
                    Beside(Path.Combine("scripts", "windows", "host", "restart-host.bat")));
            }
            control = new HostControl(AbsoluteFile(Text(controlJson, "python"), "control.python"), script,
                AbsoluteFile(Text(controlJson, "config"), "control.config"), group);
        }
        HostBot? bot = null;
        if (json.TryGetProperty("bot", out var botJson) && botJson.ValueKind != JsonValueKind.Null) {
            var php = AbsoluteFile(Text(botJson, "php"), "bot.php");
            var botRoot = AbsoluteDirectory(Text(botJson, "root"), "bot.root");
            if (!File.Exists(Path.Combine(botRoot, "scripts", "windows", "control.php")))
                throw new InvalidDataException("host.json bot.root must be a Civilizationbot checkout with scripts/windows/control.php.");
            var profile = AbsoluteFile(Text(botJson, "profile"), "bot.profile");
            // The bot's HTTP listener is the liveness probe; read its port from the bot profile itself.
            using var botProfile = JsonDocument.Parse(File.ReadAllText(profile));
            bot = new HostBot(php, botRoot, profile, Port(botProfile.RootElement, "http_port"));
        }
        // A mistake in the mesh section never stops the server from being hosted.
        HostMesh? mesh = null;
        string? meshProblem = null;
        try { mesh = Mesh(json); }
        catch (InvalidDataException e) { meshProblem = e.Message; }
        return new HostProfile(game, world, port, bot, update, control, mesh, meshProblem);
    }

    // host.json "mesh": optional, and launchers before 1.9 skip it, so schema 1 is unchanged.
    // { "enabled": true, "root": "<absolute tools/mesh-node folder>", "php": "<optional absolute php>" }
    // A node that is off only needs an absolute root; one that is on must point at a ready mesh-node.
    private static HostMesh? Mesh(JsonElement json) {
        if (!json.TryGetProperty("mesh", out var mesh) || mesh.ValueKind == JsonValueKind.Null) return null;
        if (mesh.ValueKind != JsonValueKind.Object) throw new InvalidDataException("host.json mesh must be an object.");
        if (!mesh.TryGetProperty("enabled", out var flag) || flag.ValueKind is not (JsonValueKind.True or JsonValueKind.False))
            throw new InvalidDataException("host.json mesh needs enabled: true or false.");
        var enabled = flag.ValueKind == JsonValueKind.True;
        var root = Text(mesh, "root");
        if (!Path.IsPathFullyQualified(root)) throw new InvalidDataException("host.json mesh.root must be an absolute folder.");
        root = Path.GetFullPath(root);
        string? php = null;
        if (mesh.TryGetProperty("php", out var phpJson) && phpJson.ValueKind != JsonValueKind.Null) php = AbsoluteFile(Text(mesh, "php"), "mesh.php");
        if (enabled) {
            if (!Directory.Exists(root)) throw new InvalidDataException("host.json mesh.root must be an existing absolute folder.");
            if (!File.Exists(Path.Combine(root, "bin", "bsm-mesh")) || !File.Exists(Path.Combine(root, "vendor", "autoload.php")))
                throw new InvalidDataException("host.json mesh.root must be a mesh-node folder with bin/bsm-mesh and vendor/autoload.php (run composer install there).");
        }
        return new HostMesh(enabled, root, php);
    }

    // The hosted world is always listed publicly on the BYOND hub.
    public static ProcessStartInfo DaemonStart(HostProfile host, string byondBin) {
        var start = new ProcessStartInfo(Path.Combine(byondBin, "dd.exe")) {
            UseShellExecute = false, CreateNoWindow = true, WorkingDirectory = host.GameDirectory };
        foreach (var argument in new[] { host.World, host.Port.ToString(), "-trusted", "-public", "-close", "-log", "logs/world.log" })
            start.ArgumentList.Add(argument);
        return start;
    }

    public static ProcessStartInfo BotStart(HostBot bot) {
        var start = new ProcessStartInfo(bot.Php) { UseShellExecute = false, CreateNoWindow = true, WorkingDirectory = bot.Root };
        foreach (var argument in new[] { "scripts/windows/control.php", "start", bot.Profile }) start.ArgumentList.Add(argument);
        return start;
    }

    // Fast-forward the checkout to origin/<branch>, then rebuild the world. Local edits are kept;
    // anything but a clean fast-forward or a 0-error/0-warning compile stops the start.
    public static IReadOnlyList<ProcessStartInfo> UpdateSteps(HostProfile host, string byondBin) {
        var update = host.Update ?? throw new InvalidOperationException("No update configured.");
        ProcessStartInfo Step(string file, params string[] arguments) {
            var step = new ProcessStartInfo(file) { UseShellExecute = false, CreateNoWindow = true, WorkingDirectory = host.GameDirectory,
                RedirectStandardInput = true, RedirectStandardOutput = true, RedirectStandardError = true };
            foreach (var argument in arguments) step.ArgumentList.Add(argument);
            return step;
        }
        return [
            Step(update.Git, "fetch", "origin", update.Branch),
            Step(update.Git, "merge", "--ff-only", "FETCH_HEAD"),
            // A merge moves only a submodule's recorded commit; this fetches its files. Without a submodule it does nothing.
            Step(update.Git, "submodule", "update", "--init", "--recursive"),
            Step(Path.Combine(byondBin, "dm.exe"), "-max_errors", "0", Path.ChangeExtension(host.World, ".dme")),
        ];
    }

    // How long a captured step may run before it (and everything it started) is ended. Status reads are
    // short so a hung host script never freezes the board; requests that hand their work to a detached
    // worker answer in seconds; builds, deploys and git work keep the long limit (criticality plan,
    // scripts/gaia-host/README.md, Process safety).
    public static readonly TimeSpan StatusLimit = TimeSpan.FromSeconds(30);
    public static readonly TimeSpan TransferAgentsStatusLimit = TimeSpan.FromSeconds(90);
    public static readonly TimeSpan RequestLimit = TimeSpan.FromMinutes(2);
    // A start after a reboot waits up to byond_pager_wait_seconds (5 min) for the BYOND pager to sign in.
    public static readonly TimeSpan StartLimit = TimeSpan.FromMinutes(10);
    public static readonly TimeSpan LongLimit = TimeSpan.FromMinutes(30);
    private static readonly System.Runtime.CompilerServices.ConditionalWeakTable<ProcessStartInfo, object> Limits = new();

    // Gives a step its own limit; RunCaptured (and every hook that wraps it) honours it.
    public static ProcessStartInfo WithLimit(this ProcessStartInfo step, TimeSpan limit) {
        Limits.AddOrUpdate(step, limit);
        return step;
    }

    public static TimeSpan LimitOf(ProcessStartInfo step) => Limits.TryGetValue(step, out var limit) ? (TimeSpan)limit : LongLimit;

    // A captured step that ran past its limit and was ended with everything it started.
    public sealed class StepTimedOut(string message) : IOException(message);

    // Runs a step to completion, returning its exit code and combined output.
    // Captured steps get an empty, closed stdin rather than the launcher's console input: Python's subprocess
    // duplicates an inherited console handle and fails with WinError 50 ("The request is not supported").
    // Both streams are read asynchronously, so the limit holds even while a hung child keeps its pipes open
    // (reading stdout to the end first made the old 15 minute timeout unreachable).
    public static (int Exit, string Output) RunCaptured(ProcessStartInfo step) {
        var (exit, output, error) = RunCapturedSplit(step);
        return (exit, output + error);
    }

    // RunCaptured with stdout and stderr kept apart, for the manager's host runner (ManagerWiring.cs), which reads
    // the JSON answer from stdout only.
    public static (int Exit, string Output, string Error) RunCapturedSplit(ProcessStartInfo step) {
        var limit = LimitOf(step);
        using var process = Process.Start(step) ?? throw new IOException("Could not start " + Path.GetFileName(step.FileName) + ".");
        if (step.RedirectStandardInput) process.StandardInput.Close();
        var output = new StringBuilder();
        var error = new StringBuilder();
        var readOutput = step.RedirectStandardOutput ? Capture(process.StandardOutput, output) : Task.CompletedTask;
        var readError = step.RedirectStandardError ? Capture(process.StandardError, error) : Task.CompletedTask;
        if (!process.WaitForExit(limit)) {
            // Everything the step started is ended, except work it already handed to a detached worker.
            ProcessSafety.EndScript(process);
            process.WaitForExit(5000);
            throw new StepTimedOut($"{Path.GetFileName(step.FileName)} did not answer within {Describe(limit)} and was ended.");
        }
        // Keep the output already read even when an inherited pipe never reaches EOF.
        Task.WaitAll([readOutput, readError], TimeSpan.FromSeconds(10));
        return (process.ExitCode, Text(output), Text(error));

        static async Task Capture(StreamReader stream, StringBuilder text) {
            var buffer = new char[4096];
            int count;
            while ((count = await stream.ReadAsync(buffer.AsMemory()).ConfigureAwait(false)) != 0) {
                lock (text) text.Append(buffer, 0, count);
            }
        }

        static string Text(StringBuilder text) {
            lock (text) return text.ToString();
        }
    }

    private static string Describe(TimeSpan limit) => limit.TotalHours >= 1 && limit.TotalMinutes % 60 == 0 ? $"{limit.TotalHours:0} h"
        : limit.TotalMinutes >= 1 ? $"{limit.TotalMinutes:0} min" : $"{limit.TotalSeconds:0} s";

    // A streamed step the operator cancelled; it was ended with everything it started.
    public sealed class StepCancelled(string message) : IOException(message);

    // deploy.bat waits on its own clocks (wait_group.py: 90 min for the builds, 60 min for the handovers), so a
    // deploy that is still going after three hours is hung; restart-host.bat is a few schtasks calls.
    public static readonly TimeSpan DeployLimit = TimeSpan.FromHours(3);
    public static TimeSpan GroupScriptLimit(string script) => script == "deploy" ? DeployLimit : RequestLimit;

    // Runs a step to completion, handing each line of either stream to `line` as it arrives; returns its exit
    // code. Past its limit, or when `cancel` fires, the step is ended with everything it started and this throws
    // StepTimedOut or StepCancelled, so a hung script can never hold the Host tab for good.
    public static int RunStreamed(ProcessStartInfo step, Action<string> line, CancellationToken cancel = default) {
        var limit = LimitOf(step);
        using var process = Process.Start(step) ?? throw new IOException("Could not start " + Path.GetFileName(step.FileName) + ".");
        if (step.RedirectStandardInput) process.StandardInput.Close();
        // A null line is that stream's end; both are waited for (bounded) so the last lines are never dropped.
        using var drained = new CountdownEvent((step.RedirectStandardOutput ? 1 : 0) + (step.RedirectStandardError ? 1 : 0) + 1);
        void Line(object _, DataReceivedEventArgs e) {
            if (e.Data == null) { try { drained.Signal(); } catch (Exception x) when (x is ObjectDisposedException or InvalidOperationException) { } }
            else if (e.Data.Length > 0) line(e.Data);
        }
        process.OutputDataReceived += Line;
        process.ErrorDataReceived += Line;
        if (step.RedirectStandardOutput) process.BeginOutputReadLine();
        if (step.RedirectStandardError) process.BeginErrorReadLine();
        using var exited = new ManualResetEventSlim();
        process.EnableRaisingEvents = true;
        process.Exited += (_, _) => { try { exited.Set(); } catch (ObjectDisposedException) { } };
        if (process.HasExited) exited.Set();
        var watch = Stopwatch.StartNew();
        var ended = 0;
        try { ended = WaitHandle.WaitAny([exited.WaitHandle, cancel.WaitHandle], limit) == 0 ? 0 : cancel.IsCancellationRequested ? 2 : 1; }
        catch (ObjectDisposedException) { ended = 2; }
        if (ended != 0) {
            // Everything the script started is ended, except work it already handed to a detached worker.
            ProcessSafety.EndScript(process);
            process.WaitForExit(5000);
            var name = Path.GetFileName(step.FileName);
            throw ended == 2 ? new StepCancelled($"{name} was cancelled after {Describe(Whole(watch.Elapsed))} and ended.")
                : new StepTimedOut($"{name} did not finish within {Describe(limit)} and was ended.");
        }
        // Drain the last lines, but never wait long on a grandchild that kept the pipes open.
        drained.Signal();
        drained.Wait(TimeSpan.FromSeconds(10));
        return process.ExitCode;
    }

    private static TimeSpan Whole(TimeSpan elapsed) => elapsed.TotalMinutes >= 1 ? TimeSpan.FromMinutes(Math.Floor(elapsed.TotalMinutes)) : TimeSpan.FromSeconds(Math.Floor(elapsed.TotalSeconds));

    // The limit for a host or group action: status reads, quick requests, or long work.
    public static TimeSpan ActionLimit(string action) => action switch {
        "status" or "help-status" or "translator-status" or "ports" or "maintenance-status" => StatusLimit,
        // A full 512-region group takes 32 batches of 16 two-second loopback queries, about 64 s.
        "transfer-agents-status" => TransferAgentsStatusLimit,
        // Run maintenance now only starts the detached run (daily_maintenance.py); it answers at once.
        "maintenance" or "match-mainland" => RequestLimit,
        "start" or "restart" or "force-restart" => StartLimit,
        "stop" or "kill" or "unlock" or "force-unlock" or "freeze" or "thaw" or "help-start" or "help-stop" or "help-restart" or "translator-stop"
            or "transfer-agent-start" or "transfer-agent-stop" or "transfer-agent-restart" => RequestLimit,
        _ => LongLimit,
    };

    // kill is a forced stop without a save; force-restart kills if running, then starts from the last completed save.
    // unlock removes stale BYOND lock files from a stopped server's save; force-unlock even if it looks running.
    // update-unsaved: update and restart without saving (the last completed save is backed up and loaded; nothing is wiped).
    public static readonly string[] ControlActions = ["status", "start", "stop", "restart", "update", "check-update", "kill", "force-restart", "unlock", "force-unlock", "update-unsaved"];

    // Only the action name reaches the script; its config file names every path and command.
    public static ProcessStartInfo ControlStep(HostControl control, string action) {
        if (!ControlActions.Contains(action)) throw new ArgumentException("Unsupported control action.", nameof(action));
        var step = new ProcessStartInfo(control.Python) { UseShellExecute = false, CreateNoWindow = true,
            WorkingDirectory = Path.GetDirectoryName(control.Script)!, RedirectStandardInput = true, RedirectStandardOutput = true, RedirectStandardError = true };
        foreach (var argument in new[] { "-I", "-B", control.Script, "--config", control.Config, action }) step.ArgumentList.Add(argument);
        return step.WithLimit(ActionLimit(action));
    }

    public static ControlAnswer RunControl(HostControl control, string action, Func<ProcessStartInfo, (int Exit, string Output)>? run = null) {
        var (exit, output) = (run ?? RunCaptured)(ControlStep(control, action));
        return ParseControl(action, exit, output);
    }

    public static ControlAnswer ParseControl(string action, int exit, string output) {
        var line = output.Split('\n').Select(text => text.Trim()).LastOrDefault(text => text.StartsWith('{')) ?? "";
        JsonDocument document;
        try { document = JsonDocument.Parse(line); }
        catch (JsonException) { return new ControlAnswer(false, $"The host script gave no answer (exit {exit}).", false); }
        using (document) {
            var json = document.RootElement;
            if (json.ValueKind != JsonValueKind.Object || !json.TryGetProperty("ok", out var ok) || ok.ValueKind is not (JsonValueKind.True or JsonValueKind.False))
                return new ControlAnswer(false, $"The host script gave no answer (exit {exit}).", false);
            if (!ok.GetBoolean())
                return new ControlAnswer(false, "Refused: " + (Str(json, "refused") ?? Str(json, "error") ?? "no reason given"), false);
            if (action == "status") return new ControlAnswer(true, Describe(json), Bool(json, "busy"));
            if (action is "unlock" or "force-unlock") return new ControlAnswer(true, DescribeUnlock(json), false);
            if (action == "kill")
                return Bool(json, "killed") ? new ControlAnswer(true, "Server force-stopped without saving. The next start loads the last completed save.", false)
                    : new ControlAnswer(false, "The host script did not stop the server.", false);
            // force-restart answers with the start it requested.
            if (!Bool(json, "accepted") || Str(json, "action") != (action == "force-restart" ? "start" : action))
                return new ControlAnswer(false, "The host script did not accept " + action + ".", false);
            return new ControlAnswer(true, action switch {
                "start" => "Starting the server...",
                "stop" => "Saving the world, then stopping the server...",
                "restart" => "Saving the world, then restarting the server...",
                "force-restart" => (Bool(json, "killed") ? "Server force-stopped without saving; s" : "S") + "tarting it from the last completed save...",
                "update-unsaved" => "Updating without saving: the server is ended without a save, its last completed save is backed up, then it is updated and started from that save...",
                _ => "Pulling and compiling master...",
            }, true);
        }
    }

    // freeze/thaw: sleep an empty, saved region now, or wake it; setup: create or refresh a region's worktree and
    // config and enrol it for travel (refused while it runs). stage and handover: staged builds (#3936).
    public static readonly string[] GroupActions = ["status", "start", "stop", "restart", "update", "kill", "force-restart", "check-update", "help-status", "help-start", "help-stop", "help-restart", "unlock", "force-unlock", "config-apply", "stage", "handover",
        "freeze", "thaw", "setup", "epoch", "fresh-world", "group-fresh-world", "update-offline", "update-unsaved",
        "translator-status", "translator-start", "translator-stop", "transfer-agents-status", "transfer-agent-start", "transfer-agent-stop", "transfer-agent-restart",
        "maintenance", "maintenance-status", "match-mainland", "clear-travel-hold"];

    // code/modules/persistence/functions.dm epoch_names, as shard_group.py EPOCH_NAMES; index = ordinal_age.
    public static readonly string[] EpochNames = ["5000 B.C.", "313 B.C.", "1013", "1713", "1873", "1903", "1943", "1969", "2013", "2026"];
    // shard_group.py ids, never starting with "-" so one cannot read as an option.
    private static readonly System.Text.RegularExpressions.Regex RegionId = new("^[a-z0-9][a-z0-9_-]{0,31}$");

    // shard_group.py for every region of the group, or one (a region id as shard_group.py names it);
    // again only the action name and that id come from the caller.
    // epoch: the ordinal to advance the whole group to ("epoch" only, never with a region; every region follows the mainland).
    // group-fresh-world: every region at once, confirmed with the exact group id (shard_group.py checks it matches).
    public static ProcessStartInfo GroupStep(HostControl control, string action, string? region = null, int? epoch = null, string? confirmRegion = null, string? confirmGroup = null) {
        var group = control.Group ?? throw new InvalidOperationException("No region group configured.");
        if (!GroupActions.Contains(action)) throw new ArgumentException("Unsupported group action.", nameof(action));
        if (region != null && !RegionId.IsMatch(region)) throw new ArgumentException("Not a region id.", nameof(region));
        if (action == "clear-travel-hold" && region == null)
            throw new ArgumentException("Clearing a travel hold acts on one region.", nameof(region));
        if ((action is "transfer-agent-start" or "transfer-agent-stop" or "transfer-agent-restart") && region == null)
            throw new ArgumentException("Managing a transfer agent acts on one region.", nameof(region));
        if (action == "transfer-agents-status" && region != null)
            throw new ArgumentException("The transfer agent status reports the whole group.", nameof(region));
        if (action == "match-mainland" && region != null)
            throw new ArgumentException("Matching the mainland acts on the whole group.", nameof(region));
        if ((action == "epoch") != (epoch != null) || (action == "epoch" && region != null) || epoch is < 0 || epoch >= EpochNames.Length)
            throw new ArgumentException("epoch takes one epoch for the whole group.", nameof(epoch));
        if (action == "fresh-world" ? region == null || confirmRegion != region : confirmRegion != null)
            throw new ArgumentException("Fresh world requires an exact selected-region confirmation.", nameof(confirmRegion));
        if (action == "group-fresh-world" ? region != null || confirmGroup == null || !RegionId.IsMatch(confirmGroup) : confirmGroup != null)
            throw new ArgumentException("The group fresh world acts on every region and needs the group id typed exactly.", nameof(confirmGroup));
        var step = new ProcessStartInfo(control.Python) { UseShellExecute = false, CreateNoWindow = true,
            WorkingDirectory = Path.GetDirectoryName(group.ShardScript)!, RedirectStandardInput = true, RedirectStandardOutput = true, RedirectStandardError = true };
        foreach (var argument in new[] { "-I", "-B", group.ShardScript, "--config", group.Config, action }) step.ArgumentList.Add(argument);
        if (region != null) { step.ArgumentList.Add("--region"); step.ArgumentList.Add(region); }
        if (confirmRegion != null) { step.ArgumentList.Add("--confirm-region"); step.ArgumentList.Add(confirmRegion); }
        if (confirmGroup != null) { step.ArgumentList.Add("--confirm-group"); step.ArgumentList.Add(confirmGroup); }
        if (epoch is { } ordinal) { step.ArgumentList.Add("--epoch"); step.ArgumentList.Add(ordinal.ToString(CultureInfo.InvariantCulture)); }
        // The hold card's button is the operator's go-ahead; shard_group.py still refuses while travel is in flight.
        if (action == "clear-travel-hold") step.ArgumentList.Add("--apply");
        return step.WithLimit(ActionLimit(action));
    }

    // deploy.bat (resume: "deploy.bat continue", which carries on from waiting for the save; regions: only
    // those region ids, none for every region; skipWarning: "deploy.bat skip-warning", which hands each region over
    // without the players' countdown, even with players online), restart-host.bat, or "restart-host.bat start"
    // (start-host: bring the host service back after a script was cut short), run by cmd.exe with its output read
    // line by line.
    public static ProcessStartInfo GroupScriptStep(HostControl control, string script, bool resume = false, IReadOnlyList<string>? regions = null,
            bool skipWarning = false) {
        var group = control.Group ?? throw new InvalidOperationException("No region group configured.");
        var path = script switch {
            "deploy" => group.Deploy,
            "restart-host" => group.RestartHost,
            // restart-host.bat start: only starts the host service task (a no-op while it runs).
            "start-host" => group.RestartHost,
            _ => throw new ArgumentException("Unsupported group script.", nameof(script)),
        };
        if ((resume || regions is { Count: > 0 } || skipWarning) && script != "deploy")
            throw new ArgumentException("Only deploy can continue, choose regions or skip the players' countdown.", nameof(script));
        if (regions != null && regions.Any(region => !RegionId.IsMatch(region))) throw new ArgumentException("Not a region id.", nameof(regions));
        // Scripts from before CIV13_GROUP_CONFIG act on the group in settings.bat. Naming the regions makes such a
        // deploy.bat stop ("no region station in the group") instead of deploying the main world.
        if (group.Beside && script == "deploy" && regions is not { Count: > 0 })
            throw new ArgumentException("A deploy of a group beside the main one names its regions.", nameof(regions));
        var step = new ProcessStartInfo(Path.Combine(Environment.SystemDirectory, "cmd.exe")) { UseShellExecute = false, CreateNoWindow = true,
            WorkingDirectory = Path.GetDirectoryName(path)!, RedirectStandardInput = true, RedirectStandardOutput = true, RedirectStandardError = true };
        foreach (var argument in new[] { "/d", "/c", path }) step.ArgumentList.Add(argument);
        if (resume) step.ArgumentList.Add("continue");
        if (skipWarning) step.ArgumentList.Add("skip-warning");
        if (script == "start-host") step.ArgumentList.Add("start");
        // The .bat files read the main group from settings.bat; _env.bat takes this one instead.
        if (group.Beside) step.Environment["CIV13_GROUP_CONFIG"] = group.Config;
        foreach (var region in regions ?? []) step.ArgumentList.Add(region);
        return step.WithLimit(GroupScriptLimit(script));
    }

    public const string MainWorld = "Main world";

    // The groups the host service runs: host.json's own, then each group config its "also_serve" names (the
    // persistent station, shard_group.py add-station). They use the same checkout, scripts and host service.
    // Problems: one line for each that cannot be read, which never holds the main group back.
    public static (IReadOnlyList<ServedGroup> Groups, IReadOnlyList<string> Problems) ServedGroups(HostGroup main) {
        var groups = new List<ServedGroup> { new(MainWorld, main) };
        var problems = new List<string>();
        var paths = new List<string>();
        try {
            using var document = JsonDocument.Parse(File.ReadAllText(main.Config));
            if (document.RootElement.ValueKind == JsonValueKind.Object && document.RootElement.TryGetProperty("also_serve", out var list) && list.ValueKind == JsonValueKind.Array)
                paths.AddRange(list.EnumerateArray().Where(item => item.ValueKind == JsonValueKind.String).Select(item => item.GetString()!));
        } catch (Exception e) when (e is IOException or UnauthorizedAccessException or JsonException) { } // reported where its regions are read
        foreach (var path in paths) {
            try {
                if (!Path.IsPathFullyQualified(path)) throw new InvalidDataException("also_serve needs an absolute path.");
                var group = main with { Config = Path.GetFullPath(path), Beside = true };
                if (groups.Any(known => string.Equals(known.Group.Config, group.Config, StringComparison.OrdinalIgnoreCase))) continue;
                var regions = GroupRegions(group);
                groups.Add(new ServedGroup(regions.Count == 1 ? regions[0].Name : Path.GetFileNameWithoutExtension(group.Config), group));
            } catch (Exception e) when (e is IOException or UnauthorizedAccessException or JsonException or InvalidDataException or ArgumentException or NotSupportedException) {
                problems.Add("The server in " + path + " is not shown: " + e.Message);
            }
        }
        return (groups, problems);
    }

    // The profile the Host server tab acts through while it shows that group.
    public static HostProfile Showing(HostProfile main, HostGroup group) =>
        group.Beside && main.Control is { } control ? main with { Control = control with { Group = group } } : main;

    // Port and TransferPort are the region's game and travel agent ports from the group config (0 when absent).
    public sealed record GroupRegion(string Id, string Name, bool Mainland, int Port = 0, int TransferPort = 0);

    // host.json's own server is one of the group's regions when a region listens on its port (on the earth
    // group that is the Gateway's 1714). Its single-server entry is then a leftover copy of that region's
    // row pointing at an older config, so the launcher neither reads its status nor offers its start, stop
    // or update: every region has its own row on the board (2026-11-29).
    public static bool ServerIsRegion(HostProfile profile, IReadOnlyList<GroupRegion> regions) =>
        profile.Control?.Group != null && regions.Any(region => region.Port > 0 && region.Port == profile.Port);

    // Automatic refresh uses the host's private snapshot when it is fresh and at least
    // as recent as the last accepted status. Otherwise run live status. This file is
    // presentation only, and never authorizes an operation.
    public static (int Exit, string Output, DateTimeOffset? SampledAt) GroupStatus(HostControl control, bool live,
        Func<ProcessStartInfo, (int Exit, string Output)>? run = null, DateTimeOffset? now = null, DateTimeOffset? notBefore = null) {
        if (!live && control.Group is { } group && ReadGroupStatusSnapshot(group, now ?? DateTimeOffset.UtcNow) is { } cached &&
                (notBefore is null || cached.SampledAt >= notBefore.Value))
            return (0, cached.Output, cached.SampledAt);
        var (exit, output) = (run ?? RunCaptured)(GroupStep(control, "status"));
        return (exit, output, null);
    }

    private static (string Output, DateTimeOffset SampledAt)? ReadGroupStatusSnapshot(HostGroup group, DateTimeOffset now) {
        const int MaxSnapshotBytes = 8 * 1024 * 1024;
        const int FreshForSeconds = 20;
        try {
            byte[] config = File.ReadAllBytes(group.Config);
            // shard_group.py accepts BOM-prefixed configs and hashes the original bytes.
            int bom = config.AsSpan().StartsWith(new byte[] { 0xef, 0xbb, 0xbf }) ? 3 : 0;
            using var settings = JsonDocument.Parse(config.AsMemory(bom));
            if (settings.RootElement.ValueKind != JsonValueKind.Object ||
                Str(settings.RootElement, "root") is not { Length: > 0 } root || !Path.IsPathFullyQualified(root))
                return null;
            using var stream = new FileStream(Path.Combine(root, "launcher-host-status.json"),
                FileMode.Open, FileAccess.Read, FileShare.ReadWrite | FileShare.Delete);
            if (stream.Length is <= 0 or > MaxSnapshotBytes) return null;
            using var snapshot = JsonDocument.Parse(stream);
            var record = snapshot.RootElement;
            long seconds = now.ToUnixTimeSeconds();
            if (record.ValueKind != JsonValueKind.Object ||
                !record.TryGetProperty("schema", out var schema) || schema.ValueKind != JsonValueKind.Number ||
                !schema.TryGetInt32(out var version) || version != 1 ||
                !record.TryGetProperty("sampled_at", out var stamp) || stamp.ValueKind != JsonValueKind.Number ||
                !stamp.TryGetInt64(out var sampled) || sampled < seconds - FreshForSeconds || sampled > seconds + 2 ||
                !string.Equals(Str(record, "config_sha256"), Convert.ToHexString(SHA256.HashData(config)), StringComparison.OrdinalIgnoreCase) ||
                !record.TryGetProperty("status", out var report) || report.ValueKind != JsonValueKind.Object || !Bool(report, "ok") ||
                !string.Equals(Str(report, "group"), Str(settings.RootElement, "group"), StringComparison.Ordinal) ||
                !report.TryGetProperty("regions", out var regions) || regions.ValueKind != JsonValueKind.Object ||
                !regions.EnumerateObject().Any() || regions.EnumerateObject().Any(region => region.Value.ValueKind != JsonValueKind.Object))
                return null;
            return (report.GetRawText(), DateTimeOffset.FromUnixTimeSeconds(sampled));
        } catch (Exception error) when (error is IOException or UnauthorizedAccessException or JsonException or ArgumentException or NotSupportedException) {
            return null;
        }
    }

    // The regions of the group config (control.group), in its order, for choosing which ones to update.
    // The mainland is the config's "mainland", or the first region, as shard_group.py decides it.
    public static IReadOnlyList<GroupRegion> GroupRegions(HostGroup group) {
        using var document = JsonDocument.Parse(File.ReadAllText(group.Config));
        var json = document.RootElement;
        if (json.ValueKind != JsonValueKind.Object || !json.TryGetProperty("regions", out var list) || list.ValueKind != JsonValueKind.Array)
            throw new InvalidDataException("The group config lists no regions.");
        var found = new List<(string Id, string Name, int Port, int TransferPort)>();
        foreach (var region in list.EnumerateArray().Take(MaxRegions)) {
            if (region.ValueKind != JsonValueKind.Object || Str(region, "id") is not { } id || !RegionId.IsMatch(id)) continue;
            found.Add((id, Clean(Str(region, "name") ?? id), OptionalPort(region, "port"), OptionalPort(region, "transfer_port")));
        }
        if (found.Count == 0) throw new InvalidDataException("The group config lists no regions.");
        var mainland = Str(json, "mainland") ?? found[0].Id;
        return found.Select(region => new GroupRegion(region.Id, region.Name, region.Id == mainland, region.Port, region.TransferPort)).ToList();
    }

    private static int OptionalPort(JsonElement json, string name) =>
        json.TryGetProperty(name, out var value) && value.ValueKind == JsonValueKind.Number && value.TryGetInt32(out var port) && port is > 0 and < 65536 ? port : 0;

    // A region's world log in its worktree (<group root>/<id>/logs/world.log, as shard_group.py region_dir
    // places it), or null when the group config names no root. The id is checked like every other region id.
    public static string? RegionLog(HostGroup group, string region) {
        if (!RegionId.IsMatch(region)) throw new ArgumentException("Not a region id.", nameof(region));
        using var document = JsonDocument.Parse(File.ReadAllText(group.Config));
        if (document.RootElement.ValueKind != JsonValueKind.Object || Str(document.RootElement, "root") is not { Length: > 0 } root) return null;
        return Path.Combine(Path.GetFullPath(root), region, "logs", "world.log");
    }

    // deploy.bat's exit code when a region did not save and is still running (the others stay stopped).
    public const int DeployUnsaved = 3;

    public static ControlAnswer RunGroup(HostControl control, string action, Func<ProcessStartInfo, (int Exit, string Output)>? run = null, string? region = null, int? epoch = null, string? confirmRegion = null, string? confirmGroup = null) {
        var (exit, output) = (run ?? RunCaptured)(GroupStep(control, action, region, epoch, confirmRegion, confirmGroup));
        return ParseGroup(action, exit, output);
    }

    public sealed record UnsavedRegion(string Id, string Name, string Reason);

    // After deploy.bat exits with DeployUnsaved: the regions still running with no save under way, from
    // shard_group.py status, each with why: the stop's refusal from deploy's own output (the JSON line
    // shard_group.py stop printed) or the failed save's error, as wait_group.py decides it.
    public static IReadOnlyList<UnsavedRegion> UnsavedRegions(string statusOutput, string deployOutput) {
        var refusals = new Dictionary<string, string>();
        foreach (var text in deployOutput.Split('\n').Select(part => part.Trim()).Where(part => part.StartsWith('{'))) {
            try {
                using var answer = JsonDocument.Parse(text);
                if (answer.RootElement.ValueKind == JsonValueKind.Object && answer.RootElement.TryGetProperty("refused", out var refused)
                        && refused.ValueKind == JsonValueKind.Object)
                    foreach (var entry in refused.EnumerateObject())
                        if (entry.Value.ValueKind == JsonValueKind.String) refusals[entry.Name] = entry.Value.GetString()!;
            } catch (JsonException) { }
        }
        var found = new List<UnsavedRegion>();
        var line = statusOutput.Split('\n').Select(text => text.Trim()).LastOrDefault(text => text.StartsWith('{')) ?? "";
        try {
            using var document = JsonDocument.Parse(line);
            if (!document.RootElement.TryGetProperty("regions", out var regions) || regions.ValueKind != JsonValueKind.Object) return found;
            foreach (var region in regions.EnumerateObject().Take(MaxRegions)) {
                var entry = region.Value;
                if (entry.ValueKind != JsonValueKind.Object || !RegionId.IsMatch(region.Name) || !Bool(entry, "listening") || Bool(entry, "busy")) continue;
                string? error = null;
                if (entry.TryGetProperty("operation", out var operation) && operation.ValueKind == JsonValueKind.Object)
                    error = Str(operation, "error") is { Length: > 0 } failed ? failed : null;
                var reason = refusals.TryGetValue(region.Name, out var refusal) ? "its save was refused: " + refusal
                    : error ?? "it is still running and not saving";
                found.Add(new UnsavedRegion(region.Name, Clean(Str(entry, "name") ?? region.Name), reason.Length > 300 ? reason[..300] : reason));
            }
        } catch (JsonException) { }
        return found;
    }

    // shard_group.py answers {"ok", "regions": {id: status}} for status, and {"ok", "accepted": {id: ...},
    // "refused": {id: reason}} (or "refused": "reason" for the whole group) for an action.
    public static ControlAnswer ParseGroup(string action, int exit, string output) {
        var line = output.Split('\n').Select(text => text.Trim()).LastOrDefault(text => text.StartsWith('{')) ?? "";
        JsonDocument document;
        try { document = JsonDocument.Parse(line); }
        catch (JsonException) { return new ControlAnswer(false, $"The group script gave no answer (exit {exit}).", false); }
        using (document) {
            var json = document.RootElement;
            if (json.ValueKind != JsonValueKind.Object || !json.TryGetProperty("ok", out var ok) || ok.ValueKind is not (JsonValueKind.True or JsonValueKind.False))
                return new ControlAnswer(false, $"The group script gave no answer (exit {exit}).", false);
            var refused = Refusals(json);
            if (!ok.GetBoolean())
                return new ControlAnswer(false, "Refused: " + (refused ?? Str(json, "error") ?? "no reason given"), false);
            if (action == "status") {
                var busy = false;
                var regions = new List<string>();
                if (json.TryGetProperty("regions", out var list) && list.ValueKind == JsonValueKind.Object) {
                    foreach (var region in list.EnumerateObject().Take(MaxRegions)) {
                        if (region.Value.ValueKind != JsonValueKind.Object) continue;
                        var entry = region.Value;
                        busy |= Bool(entry, "busy");
                        var text = Clean(Str(entry, "name") ?? region.Name) + ": " + Lower(Str(entry, "state") ?? "unknown");
                        if (entry.TryGetProperty("world", out var world) && world.ValueKind == JsonValueKind.Object
                                && world.TryGetProperty("clients", out var clients) && Count(clients) is { } online)
                            text += $", {online} players";
                        if (entry.TryGetProperty("operation", out var operation) && operation.ValueKind == JsonValueKind.Object
                                && Str(operation, "action") is { } last && Str(operation, "phase") is { } phase) {
                            text += $", last {Lower(last)} ({Words(phase)})";
                            if (Str(operation, "error") is { Length: > 0 } failed) text += ": " + failed;
                        }
                        text += RegionDetails(entry);
                        regions.Add(text);
                    }
                }
                var summary = regions.Count == 0 ? "The group has no regions." : "Group: " + string.Join("; ", regions) + ".";
                // Present only when the group has travel (transfer ports): the coordinator moves characters between regions.
                if (json.TryGetProperty("coordinator", out var coordinator) && coordinator.ValueKind is JsonValueKind.True or JsonValueKind.False)
                    summary += coordinator.GetBoolean() ? " Travel coordinator running." : " Travel coordinator is not running (a start or restart starts it).";
                if (json.TryGetProperty("maintenance", out var maintenance) && maintenance.ValueKind == JsonValueKind.Object
                        && DescribeMaintenance(maintenance) is { Length: > 0 } daily)
                    summary += " " + daily;
                return new ControlAnswer(true, summary, busy);
            }
            if (action == "maintenance-status")
                return new ControlAnswer(true, DescribeMaintenance(json) is { Length: > 0 } daily ? daily : "Daily maintenance: no status yet.", false);
            if (action == "match-mainland")
                return Bool(json, "accepted") && Str(json, "action") == action
                    ? new ControlAnswer(true, "Mainland match requested. The Host tab shows the pinned build and progress; the mainland and Gateway stay on their current builds.", true)
                    : new ControlAnswer(false, "The host did not accept a mainland match.", false);
            if (action == "maintenance")
                return new ControlAnswer(true, "Daily maintenance started: updating the mainland first, then building and handing the other regions over to its running revision. The gateway stays on its port. Its progress shows on the status line.", true);
            if (action is "unlock" or "force-unlock") {
                var lines = new List<string>();
                if (json.TryGetProperty("done", out var done) && done.ValueKind == JsonValueKind.Object)
                    foreach (var region in done.EnumerateObject().Take(MaxRegions))
                        if (region.Value.ValueKind == JsonValueKind.Object) lines.Add(Clean(region.Name) + ": " + DescribeUnlock(region.Value));
                if (refused != null) lines.Add("Refused: " + refused + ".");
                return new ControlAnswer(lines.Count > 0, lines.Count == 0 ? "The group script did not check any region." : string.Join(" ", lines), false);
            }
            if (action == "config-apply") {
                // {"done": {id: {"copied": [paths], "running": bool}}, "refused": {id: reason}}
                var lines = new List<string>();
                if (json.TryGetProperty("done", out var done) && done.ValueKind == JsonValueKind.Object)
                    foreach (var region in done.EnumerateObject().Take(MaxRegions)) {
                        if (region.Value.ValueKind != JsonValueKind.Object) continue;
                        var count = region.Value.TryGetProperty("copied", out var copied) && copied.ValueKind == JsonValueKind.Array ? copied.GetArrayLength() : 0;
                        lines.Add(Clean(region.Name) + ": " + (count == 0 ? "already current" : count == 1 ? "1 file written" : $"{count} files written")
                            + (Bool(region.Value, "running") ? " (running: used from its next restart)." : "."));
                    }
                if (refused != null) lines.Add("Refused: " + refused + ".");
                return new ControlAnswer(lines.Count > 0, lines.Count == 0 ? "The group script did not apply the settings to any region." : string.Join(" ", lines), false);
            }
            if (action is "freeze" or "thaw") {
                // {"done": {id: {"frozen": true, ...} | {"thawed": true, ...}}, "refused": {id: reason}}
                var done = json.TryGetProperty("done", out var doneJson) && doneJson.ValueKind == JsonValueKind.Object
                    ? doneJson.EnumerateObject().Take(MaxRegions).Select(entry => Clean(entry.Name)).ToList() : [];
                if (done.Count == 0) return new ControlAnswer(false, refused != null ? "Refused: " + refused : "The group script did not " + action + " any region.", false);
                var text = (action == "freeze" ? "Asleep now (a join or travel wakes it): " : "Woken: ") + string.Join(", ", done) + ".";
                return new ControlAnswer(true, refused != null ? text + " Refused: " + refused + "." : text, false);
            }
            if (action == "epoch") {
                // {"epoch": ordinal, "name", "mainland", "regions": {id: "set" | "current" | why not}}
                var name = json.TryGetProperty("epoch", out var ordinal) && ordinal.ValueKind == JsonValueKind.Number && ordinal.TryGetInt32(out var index)
                    && index >= 0 && index < EpochNames.Length ? EpochNames[index] : "the chosen epoch";
                var lines = new List<string>();
                if (json.TryGetProperty("regions", out var done) && done.ValueKind == JsonValueKind.Object)
                    foreach (var region in done.EnumerateObject().Take(MaxRegions)) {
                        var state = region.Value.ValueKind == JsonValueKind.String ? Short(region.Value.GetString()!) : "no answer";
                        lines.Add(Clean(region.Name) + ": " + (state == "set" ? "now " + name : state == "current" ? "already at " + name + " or later" : state));
                    }
                return new ControlAnswer(lines.Count > 0, lines.Count == 0 ? "The group script changed no region's epoch."
                    : "Epoch " + name + ": " + string.Join("; ", lines) + ".", false);
            }
            if (action == "update-offline") {
                // {"accepted": {id: {"state": "stopped" | "cold" | "asleep", "already_staging"?}}, "skipped": {id: why}}
                var lines = new List<string>();
                if (json.TryGetProperty("accepted", out var chosen) && chosen.ValueKind == JsonValueKind.Object)
                    foreach (var region in chosen.EnumerateObject().Take(MaxRegions)) {
                        var state = region.Value.ValueKind == JsonValueKind.Object && Str(region.Value, "state") is { } known ? Lower(known) : "stopped";
                        lines.Add(Clean(region.Name) + (state == "asleep" ? " (asleep: installs while it sleeps)" : " (" + state + ": installs once built)"));
                    }
                var left = new List<string>();
                if (json.TryGetProperty("skipped", out var skipped) && skipped.ValueKind == JsonValueKind.Object)
                    foreach (var region in skipped.EnumerateObject().Take(MaxRegions))
                        left.Add(Clean(region.Name) + " (" + (region.Value.ValueKind == JsonValueKind.String ? Short(region.Value.GetString()!) : "skipped") + ")");
                var text = lines.Count == 0 ? "No region needed updating while stopped or asleep."
                    : "Building the latest update, one region at a time, for " + string.Join(", ", lines) + ".";
                if (left.Count > 0) text += " Left alone: " + string.Join(", ", left) + ".";
                return new ControlAnswer(true, text, lines.Count > 0);
            }
            if (action == "clear-travel-hold") {
                // {"region", "hold", "cleared": true, "backup", "ledger": {...}}
                var which = Str(json, "region") is { } held ? Clean(held) : "the region";
                return Bool(json, "cleared")
                    ? new ControlAnswer(true, "Cleared the travel hold of " + which + " (the travel store was backed up first). Next: Restart " + which + " so its world picks it up.", false)
                    : new ControlAnswer(false, "The group script did not clear the travel hold of " + which + ".", false);
            }
            if (action == "setup") {
                // {"revision", "created": [ids], "regions": [ids], "region", "running": [ids], "enrolled": [...]}
                var created = json.TryGetProperty("created", out var made) && made.ValueKind == JsonValueKind.Array
                    ? made.EnumerateArray().Take(MaxRegions).Where(item => item.ValueKind == JsonValueKind.String).Select(item => Clean(item.GetString()!)).ToList() : [];
                var which = Str(json, "region") is { } one ? Clean(one) : "every region";
                var text = created.Count > 0 ? "Set up " + string.Join(", ", created) + "." : "Refreshed the config of " + which + ".";
                if (json.TryGetProperty("enrolled", out var enrolled) && enrolled.ValueKind == JsonValueKind.Array && enrolled.GetArrayLength() > 0)
                    text += " Enrolled it for travel with the running agents.";
                if (json.TryGetProperty("running", out var running) && running.ValueKind == JsonValueKind.Array && running.GetArrayLength() > 0)
                    text += " Running regions learn about it at their next restart.";
                return new ControlAnswer(true, text + " Next: Update, then Start.", false);
            }
            // kill finishes at once and lists the regions it stopped under "done"; the others hand off to a worker.
            var acceptedName = action == "kill" ? "done" : "accepted";
            var accepted = json.TryGetProperty(acceptedName, out var acceptedJson) && acceptedJson.ValueKind == JsonValueKind.Object
                ? acceptedJson.EnumerateObject().Select(entry => Clean(entry.Name)).ToList() : [];
            if (accepted.Count == 0) return new ControlAnswer(false, "The group script did not accept " + action + ".", false);
            if (action == "kill") {
                var stopped = "Force-stopped " + string.Join(", ", accepted) + " without saving; the next start loads the last completed save.";
                return new ControlAnswer(true, refused != null ? stopped + " Refused: " + refused + "." : stopped, false);
            }
            var message = action switch {
                "force-restart" => "Force-restarting (no save) and starting from the last completed save:",
                "update-unsaved" => "Building the update first; once it is ready each world is ended without saving, its last completed save is backed up, and it starts on the new build from that save:",
                "fresh-world" => "Archiving the old world and starting the installed build fresh:",
                "group-fresh-world" => "Archived every region's world and travel state; starting fresh:",
                "start" => "Starting",
                "stop" => "Saving, then stopping",
                "restart" => "Saving, then restarting",
                "stage" => "Building the update beside",
                "handover" => "Handing over to the new build (the old world saves one level at a time, holding only the level being saved, the new one loads the save, then players reconnect):",
                _ => "Checking out and compiling",
            } + " " + string.Join(", ", accepted) + "...";
            if (action == "update" && acceptedJson.ValueKind == JsonValueKind.Object) {
                // An asleep region is not woken: {"action": "stage" | "update", "state": "asleep"} (RegionHost.update_asleep).
                var asleep = acceptedJson.EnumerateObject().Where(entry => entry.Value.ValueKind == JsonValueKind.Object && Str(entry.Value, "state") == "asleep")
                    .Select(entry => Clean(entry.Name)).ToList();
                if (asleep.Count > 0)
                    message += " Asleep, so not woken: " + string.Join(", ", asleep) + " (the update builds while it sleeps, then it starts on it at its next wake).";
            }
            if (refused != null) message += " Refused: " + refused + ".";
            return new ControlAnswer(true, message, true);
        }
    }

    // A region's staged build ("stage": {"phase", "error", "pending"}) and a standby world loading beside it
    // during a handover ("standby": {"port", "listening"}), for the group status line.
    public static string DescribeStage(JsonElement entry) {
        var text = "";
        if (entry.TryGetProperty("stage", out var stage) && stage.ValueKind == JsonValueKind.Object && Str(stage, "phase") is { } phase) {
            text = phase switch {
                // update-offline could not copy it in (the region started while it built): it waits for a restart.
                "ready" => !Bool(stage, "pending") ? "" : Str(stage, "install") is { } install && install.StartsWith("not installed")
                    ? ", update built (" + Short(install) + ")" : ", update built (ready to hand over)",
                "current" => "",
                "failed" => ", update build failed" + (Str(stage, "error") is { Length: > 0 } failed ? ": " + failed : ""),
                _ => ", building update (" + Words(phase) + ")",
            };
        }
        if (entry.TryGetProperty("standby", out var standby) && standby.ValueKind == JsonValueKind.Object)
            text += Bool(standby, "listening") ? ", new build running beside it" : ", new build starting beside it";
        return text;
    }

    // The group status's "maintenance" (scripts/shard-group/daily_maintenance.py status): the daily time and next start,
    // a run under way, or how the last run ended. Empty when there is nothing to say.
    public static string DescribeMaintenance(JsonElement maintenance) {
        if (maintenance.ValueKind != JsonValueKind.Object) return "";
        if (!Bool(maintenance, "persistent")) return "Daily maintenance: not used (this group updates between rounds).";
        var text = Bool(maintenance, "enabled") && Str(maintenance, "next") is { } next && DailyStamp(next) is { } when
            ? "Daily maintenance next at " + when + "." : "Daily maintenance off.";
        if (!maintenance.TryGetProperty("last", out var last) || last.ValueKind != JsonValueKind.Object) return text;
        var phase = Str(last, "phase") is { } known ? Words(known) : "";
        var revision = Str(last, "revision") is { Length: 40 } full && full.All(Uri.IsHexDigit) ? " onto " + full[..8] : "";
        var day = Str(last, "day") is { } stamp && DailyStamp(stamp + " 00:00") is { } valid ? valid[..10] : "";
        var match = Str(last, "mode") == "match-mainland";
        if (Bool(maintenance, "running")) return text + (match ? " Matching the mainland" : " Running now") + revision + (phase.Length > 0 ? " (" + phase + ")" : "") + ".";
        if (phase.Length == 0) return text;
        text += (match ? " Last mainland match" : " Last run") + (day.Length > 0 ? " " + day : "") + revision + ": " + phase;
        if (Str(last, "error") is { Length: > 0 } error) text += ": " + Short(error);
        else if (last.TryGetProperty("result", out var result) && result.ValueKind == JsonValueKind.Object
                && result.TryGetProperty("problems", out var problems) && problems.ValueKind == JsonValueKind.Object) {
            var names = problems.EnumerateObject().Take(MaxRegions)
                .Select(entry => Clean(entry.Name) + " (" + (entry.Value.ValueKind == JsonValueKind.String ? Short(entry.Value.GetString()!) : "see the log") + ")").ToList();
            if (names.Count > 0) text += ": " + string.Join(", ", names);
        }
        return text + ".";
    }

    // "YYYY-MM-DD HH:MM" from the host's own clock, checked before it is shown.
    private static string? DailyStamp(string text) =>
        DateTime.TryParseExact(text, "yyyy-MM-dd HH:mm", CultureInfo.InvariantCulture, DateTimeStyles.None, out var at)
            ? at.ToString("yyyy-MM-dd HH:mm", CultureInfo.InvariantCulture) : null;

    // Lowercase letters, apostrophes and single spaces only (64 at most), for a phase name shown in a line.
    private static string Words(string text) {
        var kept = new string(text.Take(64).Select(c => char.IsAsciiLetterLower(c) || c == '\'' ? c : ' ').ToArray());
        return string.Join(' ', kept.Split(' ', StringSplitOptions.RemoveEmptyEntries));
    }

    // The rest of one region's shard_group.py status, after its state, players and last action: its port, the
    // staged build and standby (DescribeStage), the watchdog's record, the travel agent and whether the world
    // answers as this region. Empty when there is nothing to add.
    public static string RegionDetails(JsonElement entry) {
        var text = OptionalPort(entry, "port") is > 0 and var port ? ", port " + port : "";
        text += DescribeStage(entry);
        var parts = new List<string>();
        if (entry.TryGetProperty("watchdog", out var watchdog) && watchdog.ValueKind == JsonValueKind.Object) {
            var restarts = watchdog.TryGetProperty("restarts", out var list) && list.ValueKind == JsonValueKind.Array ? list.GetArrayLength() : 0;
            var last = Str(watchdog, "last_event") is { } kind ? Lower(kind) : "a crash";
            if (watchdog.TryGetProperty("gave_up", out _))
                parts.Add($"watchdog gave up after repeated restarts ({last}); start it by hand");
            // A refusal only matters while the region is down: once it runs again it is out of date.
            else if (!Bool(entry, "listening") && Str(watchdog, "last_refusal") is { Length: > 0 } refusal)
                parts.Add("watchdog could not restart it: " + Short(refusal));
            else if (Bool(watchdog, "cold"))
                parts.Add("watchdog left it asleep (low memory)");
            else if (restarts > 0)
                parts.Add($"watchdog restarted it {restarts} time{(restarts == 1 ? "" : "s")} recently (last: {last})");
        }
        if (entry.TryGetProperty("transfer_agent", out var agent) && agent.ValueKind == JsonValueKind.False) parts.Add("travel agent not running");
        if (entry.TryGetProperty("region_view", out var view) && view.ValueKind == JsonValueKind.Object) {
            if (Str(view, "error") != null) parts.Add("not answering as this region");
            else if (view.TryGetProperty("epoch", out var epoch) && epoch.ValueKind == JsonValueKind.Object && epoch.TryGetProperty("ordinal", out var ordinal)
                    && ordinal.ValueKind == JsonValueKind.Number && ordinal.TryGetInt32(out var index) && index >= 0 && index < EpochNames.Length)
                parts.Add("epoch " + EpochNames[index]);
            // TDM Barracks and battle regions: what the battle is doing.
            if (Str(view, "error") == null && Str(view, "battle_phase") is { Length: > 0 } phase)
                parts.Add("battle " + BattlePhase(phase));
            // Characters kept in this land while their players are at an event region.
            if (Str(view, "error") == null && EventAway(view) is > 0 and var away)
                parts.Add(AwayText(away));
        }
        if (Str(entry, "kind") == "EVENT") parts.Insert(0, "event region");
        if (Str(entry, "kind") == "GATEWAY") parts.Insert(0, "gateway");
        if (SlotText(entry) is { } slot) parts.Insert(0, slot);
        if (LandText(entry) is { } land) parts.Add(land);
        return parts.Count == 0 ? text : text + ", " + string.Join(", ", parts);
    }

    // shard_group.py status "slot" (docs/expedition-slots.md, docs/multi-depth-mining.md): what an expedition
    // slot holds, a land across the sea or a mine, or nothing. Null for every other region.
    public static string? SlotText(JsonElement entry) {
        if (!entry.TryGetProperty("slot", out var slot) || slot.ValueKind != JsonValueKind.Object) return null;
        static string Clean(string? text) => new((text ?? "").Where(c => char.IsLetterOrDigit(c) || c is '-' or '_' or ',').Take(32).ToArray());
        static int? Number(JsonElement value, string name) =>
            value.TryGetProperty(name, out var n) && n.ValueKind == JsonValueKind.Number && n.TryGetInt32(out var i) && i is > 0 and < 100 ? i : null;
        switch (Str(slot, "state")) {
            case "FREE": return "free expedition slot";
            case "LAND": return Clean(Str(slot, "key")) is { Length: > 0 } key ? "land across the sea (" + key + ")" : "land across the sea";
            case "MINE" when Str(slot, "flavor") is "ruin_survey" or "ruin_expedition" or "ruin_deep":
                // A buried ruin (docs/treasure-maps/README.md) rides the mine slots: one floor, no depths.
                var tier = Str(slot, "flavor") switch { "ruin_survey" => "survey", "ruin_expedition" => "expedition", _ => "deep reliquary" };
                var ruin = (Clean(Str(slot, "mine")) is { Length: > 0 } ruinId ? ruinId + ", " : "") + "buried ruin (" + tier + ")";
                return Clean(Str(slot, "origin")) is { Length: > 0 } under ? ruin + ", under " + under : ruin;
            case "MINE":
                var flavor = Str(slot, "flavor") switch { "pit" => "pit mine", "deep" => "deep shaft", "drift" => "drift mine", _ => "mine" };
                var text = Clean(Str(slot, "mine")) is { Length: > 0 } id ? id + ", " + flavor : flavor;
                if (Number(slot, "top_depth") is { } top && Number(slot, "floors") is { } floors)
                    text += floors == 1 ? ", depth " + top : ", depths " + top + "-" + (top + floors - 1);
                if (Clean(Str(slot, "origin")) is { Length: > 0 } origin) text += ", under " + origin;
                return text;
            case "DAMAGED": return "slot record damaged";
            default: return null;
        }
    }

    // shard_group.py status "land" (docs/land-stages.md): the land's settlement stage, how many accounts
    // live there and any change the coordinator suggests. Null for the mainland and when there is none.
    public static string? LandText(JsonElement entry) {
        if (!entry.TryGetProperty("land", out var land) || land.ValueKind != JsonValueKind.Object) return null;
        var stage = Str(land, "stage") switch {
            "CLOSED" => "unexplored land",
            "FRONTIER" => "frontier land",
            "COLONY" => "colonised land",
            "OPEN" => "settled land",
            _ => null,
        };
        if (stage == null) return null;
        if (land.TryGetProperty("paused", out var paused) && paused.ValueKind == JsonValueKind.True) stage += " (new starts paused)";
        if (land.TryGetProperty("readiness", out var ready) && ready.ValueKind == JsonValueKind.Object) {
            if (ready.TryGetProperty("homes", out var homes) && homes.ValueKind == JsonValueKind.Number && homes.TryGetInt32(out var count) && count > 0)
                stage += count == 1 ? ", 1 home" : ", " + count + " homes";
            var suggest = Str(ready, "suggest") switch {
                "OPEN" => "ready to settle",
                "PAUSE" => "consider pausing new starts",
                "RESUME" => "ready to resume new starts",
                _ => null,
            };
            if (suggest != null) stage += ", " + suggest;
        }
        return stage;
    }

    // shard_group.py region_view event_away (code/modules/persistence/region_event.dm), or null.
    public static int? EventAway(JsonElement view) =>
        view.TryGetProperty("event_away", out var value) && value.ValueKind == JsonValueKind.Number && value.TryGetInt32(out var count) && count >= 0 ? count : null;
    public static string AwayText(int away) => away == 1 ? "1 player away at an event" : away + " players away at an event";

    // shard_group.py region_view battle_phase (code/modules/tdm_barracks): plain words for the Host tab.
    public static string BattlePhase(string phase) => phase switch {
        "pregame" => "forming",
        "playing" => "in progress",
        "finished" => "over, map vote",
        "returning" => "sending players back",
        "rotating" => "building the next map",
        "starting" => "starting up",
        _ => Clean(phase),
    };

    private static string Short(string text) => text.Length > 200 ? text[..200] : text;

    // {"removed": [names], "forced", "server_running", "save": generation | "save_refused": reason,
    //  "stage_cleared": a failed update build record was forgotten (shard_group.py RegionHost.unlock)}
    public static string DescribeUnlock(JsonElement json) {
        var removed = json.TryGetProperty("removed", out var list) && list.ValueKind == JsonValueKind.Array ? list.GetArrayLength() : 0;
        var text = removed == 0 ? "no lock files." : $"removed {removed} lock file{(removed == 1 ? "" : "s")}.";
        if (Str(json, "save_refused") is { Length: > 0 } refusal) text += " The save still does not load: " + refusal + ".";
        else if (json.TryGetProperty("save", out _)) text += " The save is ready to load.";
        if (Bool(json, "stage_cleared")) text += " Cleared an old failed update build message.";
        return text;
    }

    private static string? Refusals(JsonElement json) {
        if (!json.TryGetProperty("refused", out var refused)) return null;
        if (refused.ValueKind == JsonValueKind.String) return refused.GetString();
        if (refused.ValueKind != JsonValueKind.Object) return null;
        var reasons = refused.EnumerateObject()
            .Select(entry => Clean(entry.Name) + ": " + (entry.Value.ValueKind == JsonValueKind.String ? entry.Value.GetString() : "refused")).ToList();
        return reasons.Count == 0 ? null : string.Join("; ", reasons);
    }

    private static string Lower(string text) => new(text.Where(char.IsAsciiLetterLower).ToArray());

    // Letters, marks and digits in any script, cut to 64 characters (runes), never mid-character.
    private static string Clean(string name) => string.Concat(name.EnumerateRunes().Where(r => Rune.IsLetterOrDigit(r)
        || Rune.GetUnicodeCategory(r) is UnicodeCategory.NonSpacingMark or UnicodeCategory.SpacingCombiningMark or UnicodeCategory.EnclosingMark
        || (r.IsAscii && " -'().".Contains((char)r.Value))).Take(64).Select(r => r.ToString()));

    // Same wording as the bot's hoststatus line.
    public static string Describe(JsonElement status) {
        var parts = new List<string> { Str(status, "state") switch {
            "asleep" => "Server is asleep (frozen in memory; a join or travel wakes it).",
            "cold" => "Server is asleep (stopped after its last save; a launcher wake or travel starts it).",
            _ => Bool(status, "listening") ? "Server port is open." : "Server is not running.",
        } };
        if (status.TryGetProperty("world", out var world) && world.ValueKind == JsonValueKind.Object) {
            // The world's own answer is passed through, and DM writes TRUE as 1: a ready world read "World not ready."
            parts.Add(Flag(world, "ready") ? "World ready." : "World not ready.");
            if (world.TryGetProperty("clients", out var clients) && Count(clients) is { } online) parts.Add($"{online} players.");
            if (Str(world, "error") is { Length: > 0 } error) parts.Add("Error: " + error + ".");
        }
        if (status.TryGetProperty("operation", out var operation) && operation.ValueKind == JsonValueKind.Object
                && Str(operation, "action") is { } last && Str(operation, "phase") is { } phase) {
            var text = $"Last action: {last} ({phase})";
            if (Str(operation, "error") is { Length: > 0 } failed) text += ": " + failed;
            parts.Add(text + ".");
            if (Str(operation, "archive") is { Length: > 0 } archive) parts.Add("Recovery archive: " + archive + ".");
            if (Str(operation, "validation") is { Length: > 0 } validation) parts.Add(validation + ".");
        }
        var line = string.Join(" ", parts);
        // A region host (Civ13 scripts/shard-group) also lists every region of its group.
        var regions = new List<string>();
        if (status.TryGetProperty("regions", out var list) && list.ValueKind == JsonValueKind.Array) {
            foreach (var region in list.EnumerateArray().Take(MaxRegions)) {
                if (region.ValueKind != JsonValueKind.Object || Str(region, "name") is not { } name || Str(region, "state") is not { } state) continue;
                var clean = Clean(name);
                var players = region.TryGetProperty("players", out var count) && Count(count) is { } online ? $", {online} players" : "";
                regions.Add($"{clean}: {Lower(state)}{players}");
            }
        }
        return regions.Count == 0 ? line : line + "\nRegions: " + string.Join("; ", regions) + ".";
    }

    private static string? Str(JsonElement json, string name) =>
        json.TryGetProperty(name, out var value) && value.ValueKind == JsonValueKind.String ? value.GetString() : null;
    private static bool Bool(JsonElement json, string name) =>
        json.TryGetProperty(name, out var value) && value.ValueKind == JsonValueKind.True;
    // A flag that started in a world (DM's json_encode has no booleans, so TRUE arrives as 1).
    private static bool Flag(JsonElement json, string name) =>
        json.TryGetProperty(name, out var value) && (value.ValueKind == JsonValueKind.True
            || (value.ValueKind == JsonValueKind.Number && value.TryGetDouble(out var number) && number != 0));
    // A whole number, or null (2.5 is no count): GetInt32 throws on 2.0e0 or 2.5, and that took the whole status line with it.
    private static int? Count(JsonElement value) =>
        value.ValueKind == JsonValueKind.Number && value.TryGetDouble(out var number) && number >= 0 && number <= int.MaxValue
            && number == Math.Floor(number) ? (int)number : null;

    // Starts whatever is not already listening; returns one line per component for the console.
    public static IReadOnlyList<string> Run(HostProfile host, string byondBin, Func<int, bool> listening, Action<ProcessStartInfo> start,
            Func<ProcessStartInfo, (int Exit, string Output)>? run = null) {
        var report = new List<string>();
        if (listening(host.Port)) report.Add($"DreamDaemon is already running on port {host.Port}; not updating a live world.");
        else if (host.Control is { } control) {
            var answer = RunControl(control, "start", run);
            report.Add(answer.Message);
            if (!answer.Ok) return report;
        } else {
            if (host.Update != null) {
                foreach (var step in UpdateSteps(host, byondBin)) {
                    var name = Path.GetFileName(step.FileName) + " " + step.ArgumentList[0];
                    var (exit, output) = (run ?? RunCaptured)(step);
                    var compile = Path.GetFileName(step.FileName).Equals("dm.exe", StringComparison.OrdinalIgnoreCase);
                    if (exit != 0 || (compile && !System.Text.RegularExpressions.Regex.IsMatch(output,
                            @"(?im)^[^\r\n]+\.dmb - 0 errors, 0 warnings(?: \([^()\r\n]*\))?[ \t]*\r?$"))) {
                        var tail = output.Trim().Split('\n').LastOrDefault()?.Trim() ?? "";
                        report.Add($"Update failed at {name} (exit {exit}): {tail}. DreamDaemon was not started.");
                        return report;
                    }
                }
                report.Add($"Updated to origin/{host.Update.Branch} and rebuilt {host.World}.");
            }
            Directory.CreateDirectory(Path.Combine(host.GameDirectory, "logs"));
            start(DaemonStart(host, byondBin));
            report.Add($"Started DreamDaemon: {host.World} on port {host.Port} (public).");
        }
        if (host.Bot is { } bot) {
            if (listening(bot.HttpPort)) report.Add($"Civilizationbot is already running (port {bot.HttpPort}).");
            else {
                start(BotStart(bot));
                report.Add("Started the Civilizationbot supervisor.");
            }
        }
        return report;
    }

    public static bool Listening(int port) {
        using var client = new TcpClient();
        try { return client.ConnectAsync("127.0.0.1", port).Wait(TimeSpan.FromSeconds(1)) && client.Connected; }
        catch (AggregateException) { return false; }
    }

    private static string Text(JsonElement json, string name) =>
        json.ValueKind == JsonValueKind.Object && json.TryGetProperty(name, out var value)
            && value.ValueKind == JsonValueKind.String && value.GetString() is { Length: > 0 } text
            ? text : throw new InvalidDataException($"host.json requires {name}.");
    private static int Port(JsonElement json, string name) =>
        json.ValueKind == JsonValueKind.Object && json.TryGetProperty(name, out var value)
            && value.ValueKind == JsonValueKind.Number && value.TryGetInt32(out var port) && port is >= 1 and <= 65535
            ? port : throw new InvalidDataException($"{name} must be a port from 1 to 65535.");
    private static string AbsoluteDirectory(string path, string name) =>
        Path.IsPathFullyQualified(path) && Directory.Exists(path) ? Path.GetFullPath(path) : throw new InvalidDataException($"host.json {name} must be an existing absolute folder.");
    private static string AbsoluteFile(string path, string name) =>
        Path.IsPathFullyQualified(path) && File.Exists(path) ? Path.GetFullPath(path) : throw new InvalidDataException($"host.json {name} must be an existing absolute file.");
}
