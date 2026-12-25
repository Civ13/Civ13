using System.Diagnostics;
using System.Security.Cryptography;
using System.Text;
using System.Text.Json;
using System.Text.Json.Nodes;

namespace Civ13.Launcher.WebPanel;

// One thing the phone may ask for. Target is a region id, "server" (host.json's single server), "all" (every
// region of the group), "group", "bot" or "translator". Arg is only used by "ack" (the manager finding and escalation time, "<id>@<since>").
public sealed record PanelAction(string Id, string Label, string Target, string? Arg = null, bool Caution = false) {
    public JsonObject ToJson() => new() { ["id"] = Id, ["label"] = Label, ["target"] = Target, ["arg"] = Arg, ["caution"] = Caution };
}

// What the phone can do (Val 2026-12-06: everyday actions from the phone; destructive ones stay on the desktop).
// Phone: start, save and stop, save and restart, save-update-restart with the players' countdown, sleep, wake,
// update while down, build the update now, clear a travel hold, acknowledge a manager escalation, restart the host
// service (worlds keep running), the bot's start/stop/restart and the chat translator's start/stop. For every region
// at once (Val 2026-12-20, the Host tab's All regions row): run the daily maintenance now, start the stopped regions,
// build the update beside every region, update the offline regions, match the gateway's build, and pause or resume
// the manager's automatic fixes. None of these kicks anyone without the players' countdown.
// Desktop only, never offered or accepted here: kill, force restart, update without saving, fresh world, whole-group
// fresh world, epoch, config apply, unlock and force unlock, region setup, skipping the players' countdown,
// force-stopping regions that did not save during an update, and stopping, restarting or deploying every region at
// once (that takes the Gateway down outside its hour; the daily maintenance is the phone's way to update everything).
// The Gateway (Val's rule: it stays on 1714 and is only taken down in the 3 AM ET maintenance hour) can be started
// or woken any time, but stopped, restarted, updated or put to sleep from the phone only from 03:00 to 03:59 ET.
public static class PanelCatalog {
    public static readonly string[] RegionActions = ["start", "stop", "restart", "deploy", "freeze", "thaw", "update", "stage", "clear-travel-hold"];
    public static readonly string[] GatewayQuiet = ["start", "thaw", "clear-travel-hold"];
    public static readonly string[] ServerActions = ["start", "stop", "restart", "update"];
    public static readonly string[] AllActions = ["maintenance", "start", "stage", "update-offline", "match-mainland"];

    public static string Label(string id) => id switch {
        "start" => "Start", "stop" => "Save and stop", "restart" => "Save and restart", "deploy" => "Save, update and restart",
        "freeze" => "Sleep", "thaw" => "Wake", "update" => "Update while down", "stage" => "Build update now",
        "clear-travel-hold" => "Clear travel hold", "ack" => "Acknowledge", "restart-host" => "Restart host service",
        "bot-start" => "Start bot", "bot-stop" => "Stop bot", "bot-restart" => "Restart bot",
        "translator-start" => "Start translator", "translator-stop" => "Stop translator",
        "maintenance" => "Run daily maintenance now", "update-offline" => "Update offline regions", "match-mainland" => "Match gateway build",
        "manager-pause" => "Pause automatic fixes", "manager-resume" => "Resume automatic fixes", _ => id,
    };

    public static bool Caution(string id) => id is "stop" or "restart" or "deploy" or "bot-stop" or "bot-restart" or "restart-host" or "maintenance" or "match-mainland";

    // Labels for the All regions row, where the region words differ from one region's.
    public static string AllLabel(string id) => id switch {
        "start" => "Start stopped regions", "stage" => "Build update everywhere", _ => Label(id),
    };

    public static string Question(PanelAction action, string targetName) => (action.Id, action.Target) switch {
        ("start", "all") => "Start every stopped region? Running and asleep regions are left as they are.",
        ("stage", "all") => "Build the latest update beside every region while the worlds keep running? Nobody is kicked.",
        _ => QuestionFor(action, targetName),
    };

    private static string QuestionFor(PanelAction action, string targetName) => action.Id switch {
        "start" => $"Start {targetName}?",
        "stop" => $"Save {targetName}, then stop it? Players there are kicked until it starts again.",
        "restart" => $"Save {targetName}, then restart it on the build it has? Players there are kicked until it is back.",
        "deploy" => $"Update {targetName} to the latest master? Players there get the usual countdown, then it saves and restarts on the new build. If it cannot save, nothing is force-stopped: it is started again and you can decide on the PC.",
        "freeze" => $"Put {targetName} to sleep? Only an empty, saved world sleeps; a join or travel wakes it.",
        "thaw" => $"Wake {targetName}?",
        "update" => $"Build the latest update for {targetName} while it is stopped or asleep? It is not started or woken.",
        "stage" => $"Build the latest update beside {targetName} while it keeps running? Nobody is kicked.",
        "clear-travel-hold" => $"Clear the travel hold on {targetName}? The host still refuses while travel is in flight.",
        "ack" => $"Acknowledge the manager's alert on {targetName}? It stops showing until it happens again.",
        "restart-host" => "Restart the host service? The worlds keep running.",
        "bot-start" => "Start Civilizationbot?",
        "bot-stop" => "Stop Civilizationbot? It saves and closes; Discord commands stop until it starts again.",
        "bot-restart" => "Restart Civilizationbot? Discord commands pause for a moment.",
        "translator-start" => "Start the chat translator?",
        "translator-stop" => "Stop the chat translator? Chat stays untranslated until it starts again.",
        "maintenance" => "Run the daily maintenance now? The latest master is prepared in the background while everyone keeps playing; if it cannot be prepared for any region, nothing changes anywhere. Players in every occupied region then see the same countdown, and each running region saves and switches over, one after another. Asleep and stopped regions get the update without being started. The gateway stays on its port.",
        "update-offline" => "Update every region that is not running, so each is ready when it starts? Running regions are left alone and nobody is kicked.",
        "match-mainland" => "Bring the other regions up to the exact build the gateway runs now? The gateway keeps running. If a region is newer or cannot be checked, nothing changes. Occupied regions get the players' countdown before switching; stopped regions update without being started.",
        "manager-pause" => "Pause the manager's automatic fixes? Status checks continue; nothing is fixed on its own until you resume.",
        "manager-resume" => "Resume the manager's automatic fixes?",
        _ => action.Label + "?",
    };

    // True from 03:00 to 03:59 in New York, the daily maintenance hour.
    public static bool MaintenanceHour(DateTimeOffset now) {
        TimeZoneInfo zone;
        try { zone = TimeZoneInfo.FindSystemTimeZoneById("America/New_York"); }
        catch (Exception e) when (e is TimeZoneNotFoundException or InvalidTimeZoneException) {
            try { zone = TimeZoneInfo.FindSystemTimeZoneById("Eastern Standard Time"); }
            catch (Exception f) when (f is TimeZoneNotFoundException or InvalidTimeZoneException) { return false; }
        }
        return TimeZoneInfo.ConvertTime(now, zone).Hour == 3;
    }

    // The actions one region card offers now: by its state, plus its problems' own fixes that are phone actions.
    public static IReadOnlyList<PanelAction> ForRegion(RegionCard card, bool gateway, DateTimeOffset now) {
        if (card.Id == "server") return ForServer(card);
        var ids = card.Run switch {
            RegionRun.Running => new List<string> { "deploy", "restart", "stop", "freeze" },
            RegionRun.Asleep => ["thaw", "update", "stop"],
            RegionRun.Stopped => ["start", "update"],
            _ => [],
        };
        var acks = new List<PanelAction>();
        foreach (var problem in card.Problems)
            foreach (var fix in problem.Fixes) {
                if (ManagerAdvice.ParseAck(fix.Action) is { } ack) {
                    var arg = ack.Finding + "@" + ack.Since.ToString("O");
                    if (!acks.Any(item => item.Arg == arg)) acks.Add(new PanelAction("ack", Label("ack"), card.Id, arg));
                } else if (!fix.Group && RegionActions.Contains(fix.Action) && !ids.Contains(fix.Action)) ids.Insert(0, fix.Action);
            }
        if (gateway && !MaintenanceHour(now)) ids.RemoveAll(id => !GatewayQuiet.Contains(id));
        return [.. ids.Select(id => new PanelAction(id, Label(id), card.Id, null, Caution(id))), .. acks];
    }

    private static IReadOnlyList<PanelAction> ForServer(RegionCard card) {
        var ids = card.Run switch {
            RegionRun.Running => new[] { "restart", "stop" },
            RegionRun.Stopped => ["start", "update"],
            _ => [],
        };
        return [.. ids.Select(id => new PanelAction(id, Label(id), "server", null, Caution(id)))];
    }
}

public sealed record PanelReceipt(string Id, string Device, string Label, string Target, string Result, string Message, DateTimeOffset At, DateTimeOffset? Finished, string? DeviceId = null) {
    public JsonObject ToJson() {
        var json = new JsonObject {
            ["id"] = Id, ["device"] = Device, ["label"] = Label, ["target"] = Target, ["result"] = Result, ["message"] = Message,
            ["at"] = At.UtcDateTime.ToString("O"), ["finished"] = Finished?.UtcDateTime.ToString("O"),
        };
        if (DeviceId != null) json["device_id"] = DeviceId;
        return json;
    }
}

// Receipts of phone actions, one file each in the panel's state folder. A receipt is written ("running") before the
// action is sent, so a repeated tap of the same confirmation returns it instead of sending the action again.
// Results: running, done (the host accepted or finished it), refused (the host or the panel said no), failed
// (it went wrong), unknown (the panel stopped while it ran: check the PC). Receipts are a history, never authority.
public sealed class PanelReceipts(string stateDir) {
    public const int Keep = 200;
    private readonly string dir = Path.Combine(stateDir, "receipts");
    private readonly object gate = new();

    public static string IdOf(string confirmation) => Convert.ToHexString(SHA256.HashData(Encoding.ASCII.GetBytes(confirmation))).ToLowerInvariant()[..32];

    public PanelReceipt? Find(string id) {
        lock (gate) {
            var path = Path.Combine(dir, id + ".json");
            return File.Exists(path) ? Parse(File.ReadAllText(path)) : null;
        }
    }

    public void Save(PanelReceipt receipt) {
        lock (gate) {
            Directory.CreateDirectory(dir);
            var path = Path.Combine(dir, receipt.Id + ".json");
            File.WriteAllText(path + ".tmp", receipt.ToJson().ToJsonString());
            File.Move(path + ".tmp", path, true);
            var files = new DirectoryInfo(dir).GetFiles("*.json").OrderByDescending(file => file.LastWriteTimeUtc).ToList();
            foreach (var old in files.Skip(Keep)) old.Delete();
        }
    }

    public IReadOnlyList<PanelReceipt> Recent(int count = 20) {
        lock (gate) {
            if (!Directory.Exists(dir)) return [];
            return [.. new DirectoryInfo(dir).GetFiles("*.json").Select(file => {
                try { return Parse(File.ReadAllText(file.FullName)); } catch (Exception e) when (e is IOException or JsonException) { return null; }
            }).OfType<PanelReceipt>().OrderByDescending(receipt => receipt.At).Take(count)];
        }
    }

    // At start: receipts still "running" belong to a panel that stopped while they ran.
    public int MarkInterrupted(DateTimeOffset now) {
        var marked = 0;
        foreach (var receipt in Recent(Keep).Where(receipt => receipt.Result == "running")) {
            Save(receipt with { Result = "unknown", Message = "The panel stopped while this ran. Check the result on the PC.", Finished = now });
            marked++;
        }
        return marked;
    }

    private static PanelReceipt? Parse(string text) {
        if (JsonNode.Parse(text) is not JsonObject json) return null;
        string S(string name) => json[name] is JsonValue value && value.TryGetValue<string>(out var parsed) ? parsed : "";
        if (!DateTimeOffset.TryParse(S("at"), System.Globalization.CultureInfo.InvariantCulture, System.Globalization.DateTimeStyles.RoundtripKind, out var at))
            return null;
        DateTimeOffset? finished = null;
        if (json["finished"] is JsonValue finVal && finVal.TryGetValue<string>(out var finText)
                && DateTimeOffset.TryParse(finText, System.Globalization.CultureInfo.InvariantCulture, System.Globalization.DateTimeStyles.RoundtripKind, out var parsedFin))
            finished = parsedFin;
        var deviceId = json["device_id"] is JsonValue idVal && idVal.TryGetValue<string>(out var did) && did.Length > 0 ? did : null;
        return new PanelReceipt(S("id"), S("device"), S("label"), S("target"), S("result"), S("message"), at, finished, deviceId);
    }
}

// How the panel reaches the host: the same steps the launcher window runs. Tests replace these.
public sealed record PanelRunners(Func<ProcessStartInfo, (int Exit, string Output)> Captured, Func<ProcessStartInfo, Action<string>, int> Streamed,
        BotCommand.Hooks Bot, Func<string, string, string?, string?, DateTimeOffset?, string> Manager) {
    public static PanelRunners System { get; } = new(LocalHosting.RunCaptured, (step, line) => LocalHosting.RunStreamed(step, line),
        BotCommand.System, (dir, cmd, region, finding, since) => ManagerCommands.Write(dir, cmd, region, finding, null, since));
}

// The panel's backend: the board with each card's actions, confirmations (60 seconds, one per phone, bound to the
// phone and the exact action) and the dispatch of a confirmed action through the host scripts in the background.
public sealed class PanelBackend : IPanelBackend, IPanelOperator {
    public static readonly TimeSpan ConfirmFor = TimeSpan.FromSeconds(60);
    private readonly HostProfile host;
    private readonly PanelBoard board;
    private readonly PanelReceipts receipts;
    private readonly PanelRunners runners;
    private readonly Func<DateTimeOffset> now;
    private readonly TextWriter? log;
    private readonly object gate = new();
    private readonly Dictionary<string, (string Token, PanelAction Action, DateTimeOffset Expires)> pending = [];
    private readonly HashSet<string> busy = [];
    private readonly List<Task> running = [];
    private readonly PanelOperator operatorPage;

    public PanelBackend(HostProfile host, string stateDir, PanelRunners? runners = null, Func<DateTimeOffset>? clock = null, TextWriter? log = null,
            OperatorTransport? operatorTransport = null, Func<TimeSpan, Task>? operatorPause = null, ViewDraw? draw = null) {
        this.host = host;
        this.runners = runners ?? PanelRunners.System;
        now = clock ?? (() => DateTimeOffset.UtcNow);
        this.log = log;
        receipts = new PanelReceipts(stateDir);
        board = new PanelBoard(host, this.runners, now);
        operatorPage = new PanelOperator(host, operatorTransport, now, log).WithReceipts(receipts).WithVerbs(stateDir, operatorPause).WithViews(draw);
        receipts.MarkInterrupted(now());
    }

    public PanelBoard Board => board;

    public PanelOperator OperatorPage => operatorPage;

    // The operator page: {"read": false} lists the regions; otherwise one read (PanelOperator.Read).
    public Task<PanelResponse> Operator(PanelDevice device, JsonObject body) {
        if (!device.Operator) return Task.FromResult(PanelResponse.Error(403, "This phone does not have the operator page. Turn it on in the launcher on the PC."));
        if (body["action"] is null) return Task.FromResult(PanelResponse.Json(200, operatorPage.RegionList()));
        return (body["action"] is JsonValue kind && kind.TryGetValue<string>(out var step) ? step : "") switch {
            "change" => operatorPage.PrepareChange(device, body),
            "confirm-change" => operatorPage.ConfirmChange(device, body),
            "verbs" => operatorPage.Verbs(device, body),
            "run-verb" => operatorPage.PrepareVerb(device, body),
            "confirm-verb" => operatorPage.ConfirmVerb(device, body),
            "view" => Task.FromResult(operatorPage.View(device, body)),
            "view-result" => Task.FromResult(operatorPage.ViewResult(device, body)),
            _ => operatorPage.Read(device, body),
        };
    }

    // Waits for every dispatched action (tests).
    public Task Idle() { lock (gate) return Task.WhenAll(running.ToArray()); }

    public async Task<JsonObject> Status() {
        var snapshot = await board.Read();
        var json = (JsonObject)snapshot.Json.DeepClone();
        var at = now();
        foreach (var region in json["regions"]!.AsArray().OfType<JsonObject>()) {
            if (region["id"] is not JsonValue idVal || !idVal.TryGetValue<string>(out var regionId)) continue;
            var card = snapshot.Cards.First(card => card.Id == regionId);
            region["actions"] = new JsonArray([.. PanelCatalog.ForRegion(card, snapshot.Gateways.Contains(card.Id), at).Select(action => (JsonNode)action.ToJson())]);
        }
        json["extras"] = new JsonArray([.. Extras(snapshot).Select(extra => (JsonNode)extra)]);
        json["receipts"] = new JsonArray([.. receipts.Recent().Select(receipt => (JsonNode)receipt.ToJson())]);
        return json;
    }

    // The rows beside the regions: every region at once, the host service, the bot and the chat translator.
    private IEnumerable<JsonObject> Extras(PanelSnapshot snapshot) {
        if (host.Control?.Group != null && snapshot.Cards.Count > 0)
            yield return Extra("all", "All regions", snapshot.Maintenance?.Text ?? "", null, [.. AllRegions(snapshot.Maintenance)]);
        if (host.Control?.Group is { } group) {
            List<PanelAction> service = [new("restart-host", PanelCatalog.Label("restart-host"), "group", null, true)];
            if (ManagerDir() != null) service.AddRange([Act("manager-pause", "group"), Act("manager-resume", "group")]);
            yield return Extra("group", "Host service", "The service that runs the regions' scripts.", null, service);
        }
        if (snapshot.Bot is { } bot)
            yield return Extra("bot", "Civilizationbot", bot.Text, bot.Running, bot.Running is true ? [Act("bot-restart", "bot"), Act("bot-stop", "bot")]
                : bot.Running is false ? [Act("bot-start", "bot")] : []);
        if (snapshot.Translator is { } translator)
            yield return Extra("translator", "Chat translator", translator.Text, translator.Running, translator.Running is true ? [Act("translator-stop", "translator")]
                : translator.Running is false ? [Act("translator-start", "translator")] : []);
    }

    // Daily maintenance and the gateway match only when the group saves and neither is already running.
    private static IEnumerable<PanelAction> AllRegions(MaintenanceState? maintenance) {
        foreach (var id in PanelCatalog.AllActions) {
            if (id is "maintenance" or "match-mainland" && maintenance is not { Persistent: true, Running: false }) continue;
            yield return new PanelAction(id, PanelCatalog.AllLabel(id), "all", null, PanelCatalog.Caution(id));
        }
    }

    // The manager's state folder, or null when automatic fixes are not set up for this host.
    private string? ManagerDir() {
        if (host.Control is not { Group: not null } control) return null;
        try { return ManagerPaths.StateDir(control); }
        catch (Exception e) when (e is IOException or InvalidDataException or JsonException or UnauthorizedAccessException) { return null; }
    }

    private static PanelAction Act(string id, string target) => new(id, PanelCatalog.Label(id), target, null, PanelCatalog.Caution(id));

    private static JsonObject Extra(string id, string name, string text, bool? running, IReadOnlyList<PanelAction> actions) => new() {
        ["id"] = id, ["name"] = name, ["text"] = text, ["running"] = running,
        ["actions"] = new JsonArray([.. actions.Select(action => (JsonNode)action.ToJson())]),
    };

    public async Task<PanelResponse> Prepare(PanelDevice device, JsonObject body) {
        if (Text(body, "action") is not { } id || Text(body, "target") is not { } target) return PanelResponse.Error(400, "Send an action and a target.");
        var arg = Text(body, "arg");
        var snapshot = await board.Read();
        var offered = Offered(snapshot).FirstOrDefault(action => action.Id == id && action.Target == target && action.Arg == arg);
        if (offered == null) return PanelResponse.Error(409, "That action is not available for it right now. Refresh and try again.");
        var token = Convert.ToHexString(RandomNumberGenerator.GetBytes(32)).ToLowerInvariant();
        lock (gate) pending[device.Id] = (token, offered, now() + ConfirmFor); // a new question replaces the phone's last one
        return PanelResponse.Json(200, new JsonObject {
            ["confirmation"] = token, ["label"] = offered.Label, ["question"] = PanelCatalog.Question(offered, NameOf(snapshot, target)),
            ["caution"] = offered.Caution, ["expiresIn"] = (int)ConfirmFor.TotalSeconds,
        });
    }

    public PanelResponse Act(PanelDevice device, JsonObject body) {
        if (Text(body, "confirmation") is not { Length: 64 } token || !token.All(char.IsAsciiHexDigitLower)) return PanelResponse.Error(400, "Send the confirmation.");
        var id = PanelReceipts.IdOf(token);
        lock (gate) {
            if (receipts.Find(id) is { } done) {
                if (done.DeviceId != device.Id) return PanelResponse.Error(403, "That confirmation belongs to another phone.");
                return PanelResponse.Json(200, done.ToJson()); // a repeated tap never sends the action again
            }
            if (!pending.TryGetValue(device.Id, out var mine) || mine.Token != token || now() >= mine.Expires)
                return PanelResponse.Error(410, "That confirmation has expired. Tap the action again.");
            var action = mine.Action;
            // One phone action at a time per target, and one deploy or host-service restart at a time for the group.
            // A busy answer keeps the confirmation, so the same tap can be sent again once the other action ends.
            string[] lanes = action.Id is "deploy" or "restart-host" || action.Target == "all" ? [action.Target, "group-script"] : [action.Target];
            if (lanes.Any(busy.Contains))
                return PanelResponse.Error(409, "Something sent from the phone is still running for it. Wait for it to finish.");
            pending.Remove(device.Id);
            foreach (var item in lanes) busy.Add(item);
            var receipt = new PanelReceipt(id, device.Name, action.Label, action.Target, "running", "Sent.", now(), null, device.Id);
            try {
                receipts.Save(receipt); // reserved before anything is sent
                log?.WriteLine($"Panel: {device.Name} asked for {action.Label} ({action.Target}).");
                var task = Task.Run(() => Dispatch(action, receipt, lanes));
                running.Add(task);
                running.RemoveAll(item => item.IsCompleted);
                return PanelResponse.Json(200, receipt.ToJson());
            } catch {
                foreach (var item in lanes) busy.Remove(item);
                throw;
            }
        }
    }

    public JsonObject Receipts() => new() { ["receipts"] = new JsonArray([.. receipts.Recent().Select(receipt => (JsonNode)receipt.ToJson())]) };

    private void Dispatch(PanelAction action, PanelReceipt receipt, string[] lanes) {
        string result, message;
        try {
            try {
                (result, message) = Run(action, text => receipts.Save(receipt with { Message = text }));
            } catch (Exception e) when (e is IOException or InvalidOperationException or ArgumentException or UnauthorizedAccessException or System.ComponentModel.Win32Exception or FormatException) {
                (result, message) = ("failed", e.Message);
            } finally {
                board.Invalidate();
            }
            receipts.Save(receipt with { Result = result, Message = message, Finished = now() });
            log?.WriteLine($"Panel: {action.Label} ({action.Target}): {result}. {message}");
        } catch (Exception e) {
            log?.WriteLine($"Panel: {action.Label} ({action.Target}): receipt update failed: {e.Message}");
        } finally {
            lock (gate) foreach (var item in lanes) busy.Remove(item);
        }
    }

    private (string Result, string Message) Run(PanelAction action, Action<string> progress) {
        var control = host.Control;
        static (string, string) From(ControlAnswer answer) => (answer.Ok ? "done" : "refused", answer.Message);
        switch (action.Id) {
            case "bot-start" or "bot-stop" or "bot-restart": {
                var output = new StringWriter();
                var exit = BotCommand.Run(action.Id[4..], host.Bot ?? throw new InvalidOperationException("No bot is configured."), output, runners.Bot).GetAwaiter().GetResult();
                return (exit == 0 ? "done" : "refused", output.ToString().Trim().Replace(Environment.NewLine, " "));
            }
            case "translator-start" or "translator-stop": {
                var (exit, output) = runners.Captured(LocalHosting.GroupStep(control!, action.Id));
                var text = LocalTranslator.DescribeAction(action.Id, exit, output);
                return (exit == 0 && LastOk(output) ? "done" : "refused", text);
            }
            case "ack": {
                var at = action.Arg!.IndexOf('@');
                var since = DateTimeOffset.Parse(action.Arg[(at + 1)..], System.Globalization.CultureInfo.InvariantCulture, System.Globalization.DateTimeStyles.RoundtripKind);
                runners.Manager(ManagerPaths.StateDir(control!), "ack", action.Target, action.Arg[..at], since);
                return ("done", "Acknowledged. The manager reads it on its next check.");
            }
            case "restart-host": {
                var exit = runners.Streamed(LocalHosting.GroupScriptStep(control!, "restart-host"), progress);
                return (exit == 0 ? "done" : "failed", exit == 0 ? "Host service restarted; the worlds kept running." : $"Restart host service stopped with exit code {exit}. Check the PC.");
            }
            case "deploy": return Deploy(control!, action.Target, progress);
            case "manager-pause" or "manager-resume": {
                var dir = ManagerDir() ?? throw new InvalidOperationException("Automatic fixes are not set up for this host.");
                runners.Manager(dir, action.Id[8..], null, null, null);
                return ("done", action.Id == "manager-pause" ? "Automatic fixes paused; status checks continue." : "Automatic fixes resumed.");
            }
        }
        if (action.Target == "all") return From(LocalHosting.RunGroup(control!, action.Id, runners.Captured));
        if (action.Target == "server") return From(LocalHosting.RunControl(control!, action.Id, runners.Captured));
        return From(LocalHosting.RunGroup(control!, action.Id, runners.Captured, action.Target));
    }

    // Save, update and restart for one region, with the players' countdown. A region that did not save is never
    // force-stopped from the phone: the update is cancelled and the region started again, as the window's "No" does.
    private (string, string) Deploy(HostControl control, string region, Action<string> progress) {
        var output = new StringBuilder();
        var exit = runners.Streamed(LocalHosting.GroupScriptStep(control, "deploy", false, [region]), line => {
            output.AppendLine(line);
            if (line.Trim().Length > 0 && !line.TrimStart().StartsWith('{')) progress(line.Trim().Length > 200 ? line.Trim()[..200] : line.Trim());
        });
        if (exit == 0) return ("done", "Update finished.");
        if (exit == LocalHosting.DeployUnsaved) {
            var start = LocalHosting.RunGroup(control, "start", runners.Captured, region);
            return ("refused", "It did not save, so nothing was force-stopped and the update was cancelled. " + (start.Ok ? "It is starting again." : "Starting it again failed: " + start.Message) + " Decide on the PC.");
        }
        return ("failed", $"The update stopped with exit code {exit}. Check the Host tab on the PC.");
    }

    private static bool LastOk(string output) {
        var line = output.Split('\n').Select(text => text.Trim()).LastOrDefault(text => text.StartsWith('{'));
        try { return line != null && JsonNode.Parse(line) is JsonObject json && json["ok"] is JsonValue ok && ok.TryGetValue<bool>(out var value) && value; }
        catch (JsonException) { return false; }
    }

    private IEnumerable<PanelAction> Offered(PanelSnapshot snapshot) {
        var at = now();
        foreach (var card in snapshot.Cards)
            foreach (var action in PanelCatalog.ForRegion(card, snapshot.Gateways.Contains(card.Id), at)) yield return action;
        foreach (var extra in Extras(snapshot))
            foreach (var node in extra["actions"]!.AsArray().OfType<JsonObject>())
                if (node["id"] is JsonValue idVal && idVal.TryGetValue<string>(out var id)
                        && node["label"] is JsonValue labelVal && labelVal.TryGetValue<string>(out var label)
                        && node["target"] is JsonValue targetVal && targetVal.TryGetValue<string>(out var target)) {
                    var caution = node["caution"] is JsonValue cautionVal && cautionVal.TryGetValue<bool>(out var c) && c;
                    yield return new PanelAction(id, label, target, null, caution);
                }
    }

    private static string NameOf(PanelSnapshot snapshot, string target) => target switch {
        "group" => "the host service", "all" => "every region", "bot" => "Civilizationbot", "translator" => "the chat translator",
        _ => snapshot.Cards.FirstOrDefault(card => card.Id == target)?.Name ?? target,
    };

    private static string? Text(JsonObject body, string name) =>
        body[name] is JsonValue value && value.TryGetValue<string>(out var text) && text.Length is > 0 and <= 120 ? text : null;
}
