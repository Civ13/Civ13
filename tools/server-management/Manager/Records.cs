using System.Text.Json;
using System.Text.Json.Serialization;

namespace Civ13.ServerManagement.Manager;

public static class ManagerFiles {
    public static string Dir(string stateDir) => Path.Combine(stateDir, "manager");
    public static string Journal(string stateDir) => Path.Combine(Dir(stateDir), "journal.jsonl");
    public static string State(string stateDir) => Path.Combine(Dir(stateDir), "state.json");
    public static string Lock(string stateDir) => Path.Combine(Dir(stateDir), "manager.lock");
    public static string Commands(string stateDir) => Path.Combine(Dir(stateDir), "commands");
    internal static readonly JsonSerializerOptions Json = new() { PropertyNamingPolicy = JsonNamingPolicy.SnakeCaseLower, DefaultIgnoreCondition = JsonIgnoreCondition.Never };
}

public sealed record JournalLine(DateTimeOffset Ts, string Region, string Finding, string Class, string Decision, string? Action, string? Result, string? Detail);

public sealed class Journal(string stateDir, long rotateBytes = 5 * 1024 * 1024) {
    public string Path { get; } = ManagerFiles.Journal(stateDir);
    public void Append(JournalLine line) {
        Directory.CreateDirectory(System.IO.Path.GetDirectoryName(Path)!);
        if (File.Exists(Path) && new FileInfo(Path).Length >= rotateBytes) File.Move(Path, Path + ".1", overwrite: true);
        File.AppendAllText(Path, JsonSerializer.Serialize(line, ManagerFiles.Json) + "\n");
    }
}

public sealed record StateFinding(string Id, string Class, string Decision, int Attempts, DateTimeOffset FirstSeen, DateTimeOffset? NextAt, string? Step);
public sealed record StateRegion(IReadOnlyList<StateFinding> Findings);
public sealed record StateEscalation(string Region, string Id, string Step, DateTimeOffset Since);
public sealed record ManagerState(int Schema, int Pid, DateTimeOffset Started, long Tick, bool Paused,
    IReadOnlyDictionary<string, StateRegion> Regions, IReadOnlyList<StateEscalation> Escalations);

public static class StateFile {
    public static void Write(string stateDir, ManagerState state) {
        var path = ManagerFiles.State(stateDir);
        Directory.CreateDirectory(Path.GetDirectoryName(path)!);
        var tmp = path + ".tmp";
        File.WriteAllText(tmp, JsonSerializer.Serialize(state, ManagerFiles.Json));
        File.Move(tmp, path, overwrite: true);
    }
    public static ManagerState? Read(string stateDir) {
        var path = ManagerFiles.State(stateDir);
        if (!File.Exists(path)) return null;
        try {
            var s = JsonSerializer.Deserialize<ManagerState>(File.ReadAllText(path), ManagerFiles.Json);
            return s?.Schema == 1 ? s : null;
        } catch (JsonException) { return null; }
    }
}

// Since: for ack, the escalation's "since" from state.json; an ack for an older escalation is rejected.
public sealed record ManagerCommand(int Schema, string Cmd, string? Region, string? Finding, string? Fix, DateTimeOffset? Since = null);

public static class Commands {
    static readonly HashSet<string> Known = ["ack", "pause", "resume", "run_fix"];
    // Written by the GUI; tmp+rename so the manager never reads half a file.
    public static string Send(string stateDir, ManagerCommand cmd) {
        var dir = ManagerFiles.Commands(stateDir);
        Directory.CreateDirectory(dir);
        var path = Path.Combine(dir, Guid.NewGuid().ToString("N") + ".json");
        File.WriteAllText(path + ".tmp", JsonSerializer.Serialize(cmd, ManagerFiles.Json));
        File.Move(path + ".tmp", path);
        return path;
    }
    // Consumes and deletes every command; malformed ones are deleted and reported as null entries.
    public static List<(string File, ManagerCommand? Cmd)> Drain(string stateDir) {
        var dir = ManagerFiles.Commands(stateDir);
        var list = new List<(string, ManagerCommand?)>();
        if (!Directory.Exists(dir)) return list;
        foreach (var file in Directory.GetFiles(dir, "*.json").OrderBy(f => File.GetLastWriteTimeUtc(f)).ThenBy(f => f, StringComparer.Ordinal)) {
            ManagerCommand? cmd = null;
            try { cmd = JsonSerializer.Deserialize<ManagerCommand>(File.ReadAllText(file), ManagerFiles.Json); } catch (Exception e) when (e is JsonException or IOException) { }
            if (cmd != null && (cmd.Schema != 1 || !Known.Contains(cmd.Cmd))) cmd = null;
            try { File.Delete(file); } catch (IOException) { }
            list.Add((Path.GetFileName(file), cmd));
        }
        return list;
    }
}

// OS-handle lock (FileShare.None): it dies with its holder, nothing to go stale.
public sealed class ManagerLock : IDisposable {
    readonly FileStream stream;
    ManagerLock(FileStream s) { stream = s; }
    public static ManagerLock? TryAcquire(string stateDir) {
        var path = ManagerFiles.Lock(stateDir);
        Directory.CreateDirectory(Path.GetDirectoryName(path)!);
        try {
            var s = new FileStream(path, FileMode.OpenOrCreate, FileAccess.ReadWrite, FileShare.None);
            s.SetLength(0);
            var bytes = System.Text.Encoding.UTF8.GetBytes(Environment.ProcessId.ToString());
            s.Write(bytes); s.Flush();
            return new ManagerLock(s);
        } catch (IOException) { return null; }
    }
    public void Dispose() => stream.Dispose();
}
