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

internal static class FileIo {
    private const int Attempts = 10;
    private const int DelayMs = 25;

    internal static void WriteAtomic(string path, string content) {
        Directory.CreateDirectory(Path.GetDirectoryName(path)!);
        var tmp = path + "." + Guid.NewGuid().ToString("N") + ".tmp";
        try {
            File.WriteAllText(tmp, content);
            for (var attempt = 1; ; attempt++) {
                try { File.Move(tmp, path, overwrite: true); return; }
                catch (Exception e) when (e is IOException or UnauthorizedAccessException && attempt < Attempts && File.Exists(tmp)) {
                    Thread.Sleep(DelayMs);
                }
            }
        } finally {
            try { if (File.Exists(tmp)) File.Delete(tmp); }
            catch (Exception e) when (e is IOException or UnauthorizedAccessException) { }
        }
    }

    internal static string ReadTextRetry(string path) {
        for (var attempt = 1; ; attempt++) {
            try {
                using var stream = new FileStream(path, FileMode.Open, FileAccess.Read, FileShare.ReadWrite | FileShare.Delete);
                using var reader = new StreamReader(stream);
                return reader.ReadToEnd();
            } catch (Exception e) when (e is IOException or UnauthorizedAccessException && attempt < Attempts && File.Exists(path)) {
                Thread.Sleep(DelayMs);
            }
        }
    }

    internal static void AppendLineRetry(string path, string line, long rotateBytes) {
        Directory.CreateDirectory(Path.GetDirectoryName(path)!);
        for (var attempt = 1; ; attempt++) {
            try {
                if (File.Exists(path) && new FileInfo(path).Length >= rotateBytes) File.Move(path, path + ".1", overwrite: true);
                using var stream = new FileStream(path, FileMode.Append, FileAccess.Write, FileShare.ReadWrite | FileShare.Delete);
                using var writer = new StreamWriter(stream);
                writer.Write(line);
                return;
            } catch (Exception e) when (e is IOException or UnauthorizedAccessException && attempt < Attempts) {
                Thread.Sleep(DelayMs);
            }
        }
    }
}

public sealed class Journal(string stateDir, long rotateBytes = 5 * 1024 * 1024) {
    public string Path { get; } = ManagerFiles.Journal(stateDir);
    public void Append(JournalLine line) =>
        FileIo.AppendLineRetry(Path, JsonSerializer.Serialize(line, ManagerFiles.Json) + "\n", rotateBytes);
}

public sealed record StateFinding(string Id, string Class, string Decision, int Attempts, DateTimeOffset FirstSeen, DateTimeOffset? NextAt, string? Step);
public sealed record StateRegion(IReadOnlyList<StateFinding> Findings);
public sealed record StateEscalation(string Region, string Id, string Step, DateTimeOffset Since);
public sealed record ManagerState(int Schema, int Pid, DateTimeOffset Started, long Tick, bool Paused,
    IReadOnlyDictionary<string, StateRegion> Regions, IReadOnlyList<StateEscalation> Escalations);

public static class StateFile {
    public static void Write(string stateDir, ManagerState state) =>
        FileIo.WriteAtomic(ManagerFiles.State(stateDir), JsonSerializer.Serialize(state, ManagerFiles.Json));

    public static ManagerState? Read(string stateDir) {
        var path = ManagerFiles.State(stateDir);
        if (!File.Exists(path)) return null;
        try {
            var s = JsonSerializer.Deserialize<ManagerState>(FileIo.ReadTextRetry(path), ManagerFiles.Json);
            return s?.Schema == 1 ? s : null;
        } catch (Exception e) when (e is JsonException or IOException or UnauthorizedAccessException) { return null; }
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
        FileIo.WriteAtomic(path, JsonSerializer.Serialize(cmd, ManagerFiles.Json));
        return path;
    }
    // Consumes and deletes every command; malformed ones are deleted and reported as null entries.
    // Files temporarily locked by a writer are left in place for the next tick instead of dropped.
    public static List<(string File, ManagerCommand? Cmd)> Drain(string stateDir) {
        var dir = ManagerFiles.Commands(stateDir);
        var list = new List<(string, ManagerCommand?)>();
        if (!Directory.Exists(dir)) return list;
        foreach (var file in Directory.GetFiles(dir, "*.json").OrderBy(f => File.GetLastWriteTimeUtc(f)).ThenBy(f => f, StringComparer.Ordinal)) {
            ManagerCommand? cmd = null;
            string raw;
            try { raw = FileIo.ReadTextRetry(file); }
            catch (Exception e) when (e is IOException or UnauthorizedAccessException) { continue; }
            try { cmd = JsonSerializer.Deserialize<ManagerCommand>(raw, ManagerFiles.Json); } catch (JsonException) { }
            if (cmd != null && (cmd.Schema != 1 || !Known.Contains(cmd.Cmd))) cmd = null;
            try {
                File.Delete(file);
            } catch (Exception e) when (e is IOException or UnauthorizedAccessException) {
                continue;
            }
            if (File.Exists(file)) continue;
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
