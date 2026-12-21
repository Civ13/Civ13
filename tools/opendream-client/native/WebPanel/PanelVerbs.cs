using System.Text.Json;
using System.Text.Json.Nodes;
using System.Text.RegularExpressions;

namespace Civ13.Launcher.WebPanel;

// The admin verbs an operator phone may run, set on the PC only (Phone panel > Verbs..., or
// --web-panel --verb add <name> [target|number|text ...] / --verb remove <name> / --verbs). Stored in the panel's
// state folder as operator-verbs.json; the panel reads it on each request. A verb runs only when it is in this list,
// the world still offers it to the panel agent, and its name passes Refused(): verbs that delete, spawn, kick or ban,
// restart, send messages, call procs or change permissions never run from a phone, whatever the list says.
public sealed record PanelVerb(string Verb, IReadOnlyList<string> Args) {
    public string Label => PanelVerbs.Label(Verb);
}

public static partial class PanelVerbs {
    public const string FileName = "operator-verbs.json";
    public const int MaxVerbs = 32;
    public const int MaxArgs = 4;
    public static readonly string[] Kinds = ["target", "number", "text"];
    private static readonly object Gate = new();
    // Whole words of a verb's name that keep it off the phone.
    private static readonly string[] RefusedWords = ["del", "delete", "kick", "ban", "unban", "restart", "reboot", "shutdown", "spawn", "create",
        "narrate", "announce", "say", "dsay", "pm", "message", "msg", "subtle", "memo", "call", "proc", "sdql", "debug", "permissions",
        "deadmin", "gib", "smite", "explode", "explosion", "bomb"];
    private static readonly string[] RefusedParts = ["delete", "spawn", "restart", "reboot", "shutdown", "announce", "narrate", "message",
        "kick", "sdql", "permission", "deadmin", "callproc", "call_proc"];

    [GeneratedRegex(@"^[A-Za-z_][A-Za-z0-9_]{0,63}$")]
    private static partial Regex NamePattern();
    // Splits snake_case and camelCase names into words.
    [GeneratedRegex(@"_+|(?<=[a-z0-9])(?=[A-Z])")]
    private static partial Regex WordBreak();

    // Why a verb never runs from a phone, or null.
    public static string? Refused(string verb) {
        if (!NamePattern().IsMatch(verb)) return "Give the verb's own name, such as cmd_admin_clean_player (letters, digits and _).";
        var words = WordBreak().Split(verb).Where(word => word.Length > 0).Select(word => word.ToLowerInvariant());
        var lower = verb.ToLowerInvariant();
        if (words.Any(word => RefusedWords.Contains(word)) || RefusedParts.Any(lower.Contains))
            return verb + " deletes, spawns, kicks or bans, restarts, sends messages, calls procs or changes permissions, so it never runs from a phone.";
        return null;
    }

    public static string Label(string verb) {
        var text = verb;
        foreach (var prefix in new[] { "cmd_admin_", "admin_", "cmd_" }) if (text.StartsWith(prefix, StringComparison.Ordinal)) { text = text[prefix.Length..]; break; }
        text = text.Replace('_', ' ').Trim();
        return text.Length == 0 ? verb : char.ToUpperInvariant(text[0]) + text[1..];
    }

    public static IReadOnlyList<PanelVerb> List(string stateDir) {
        lock (Gate) return Read(stateDir);
    }

    public static string? Add(string stateDir, string verb, IReadOnlyList<string> args) {
        if (Refused(verb) is { } why) return why;
        if (args.Count > MaxArgs || args.Any(kind => !Kinds.Contains(kind))) return "Each argument is one of: target (the object the phone is looking at), number or text; at most " + MaxArgs + ".";
        lock (Gate) {
            var verbs = Read(stateDir).Where(each => each.Verb != verb).ToList();
            if (verbs.Count >= MaxVerbs) return "The phone can have at most " + MaxVerbs + " verbs.";
            verbs.Add(new PanelVerb(verb, [.. args]));
            Write(stateDir, verbs);
        }
        return null;
    }

    public static bool Remove(string stateDir, string verb) {
        lock (Gate) {
            var verbs = Read(stateDir).ToList();
            if (verbs.RemoveAll(each => each.Verb == verb) == 0) return false;
            Write(stateDir, verbs);
            return true;
        }
    }

    private static List<PanelVerb> Read(string stateDir) {
        var path = Path.Combine(stateDir, FileName);
        try {
            if (!File.Exists(path) || JsonNode.Parse(File.ReadAllText(path)) is not JsonObject json || json["verbs"] is not JsonArray rows) return [];
            var verbs = new List<PanelVerb>();
            foreach (var row in rows) {
                if (row is not JsonObject item || item["verb"] is not JsonValue name || !name.TryGetValue<string>(out var verb) || Refused(verb) != null) continue;
                var args = item["args"] is JsonArray list ? list.Select(kind => kind is JsonValue value && value.TryGetValue<string>(out var text) ? text : "").ToList() : [];
                if (args.Count > MaxArgs || args.Any(kind => !Kinds.Contains(kind)) || verbs.Any(each => each.Verb == verb)) continue;
                verbs.Add(new PanelVerb(verb, args));
                if (verbs.Count >= MaxVerbs) break;
            }
            return verbs;
        } catch (Exception e) when (e is IOException or UnauthorizedAccessException or JsonException) { return []; }
    }

    private static void Write(string stateDir, List<PanelVerb> verbs) {
        Directory.CreateDirectory(stateDir);
        var path = Path.Combine(stateDir, FileName);
        var json = new JsonObject {
            ["schema"] = 1,
            ["verbs"] = new JsonArray([.. verbs.Select(each => (JsonNode)new JsonObject { ["verb"] = each.Verb, ["args"] = new JsonArray([.. each.Args.Select(kind => (JsonNode)JsonValue.Create(kind)!)]) })]),
        };
        File.WriteAllText(path + ".tmp", json.ToJsonString(new JsonSerializerOptions { WriteIndented = true }));
        File.Move(path + ".tmp", path, true);
    }
}
