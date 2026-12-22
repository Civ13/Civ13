using System.Globalization;
using System.Text.Json;

namespace Civ13.Launcher.Social;

// Ignore is the launcher's own: the Social SDK has none. An ignored user's new
// direct messages, invites and friend requests are hidden in Civ13 and raise no
// notification; Discord is not told and nothing is blocked there. The list is
// Discord user ids only, kept in discord-ignored.json in the launcher data
// folder (%LOCALAPPDATA%\Civ13), and never logged.
public sealed class IgnoreList {
    public const string FileName = "discord-ignored.json";
    public const int MaxEntries = 1000;
    private const long MaxBytes = 64 * 1024;
    private readonly string? path;
    private readonly HashSet<ulong> ids = [];

    // path null keeps the list in memory only (tests, or no data folder).
    public IgnoreList(string? path = null) {
        this.path = path;
        Load();
    }
    public static IgnoreList ForRoot(string root) => new(Path.Combine(root, FileName));

    public bool Contains(ulong id) => ids.Contains(id);
    public IReadOnlyCollection<ulong> Ids => ids;

    // Changes the list now; false when it could not be saved (it still lasts
    // for this launcher session).
    public bool Set(ulong id, bool ignored) {
        if (id == 0) return false;
        var changed = ignored ? ids.Count < MaxEntries && ids.Add(id) : ids.Remove(id);
        return !changed || Save();
    }

    private void Load() {
        if (path == null) return;
        try {
            if (!File.Exists(path) || new FileInfo(path).Length > MaxBytes) return;
            using var json = JsonDocument.Parse(File.ReadAllText(path));
            if (json.RootElement.ValueKind != JsonValueKind.Object || !json.RootElement.TryGetProperty("ignored", out var list) ||
                list.ValueKind != JsonValueKind.Array) return;
            foreach (var item in list.EnumerateArray()) {
                if (ids.Count >= MaxEntries) break;
                if (item.ValueKind == JsonValueKind.String &&
                    ulong.TryParse(item.GetString(), NumberStyles.None, CultureInfo.InvariantCulture, out var id) && id != 0)
                    ids.Add(id);
            }
        } catch (Exception e) when (e is IOException or UnauthorizedAccessException or JsonException or ArgumentException) { }
    }

    private bool Save() {
        if (path == null) return true;
        try {
            Directory.CreateDirectory(Path.GetDirectoryName(Path.GetFullPath(path))!);
            var body = JsonSerializer.Serialize(new { schema = 1, ignored = ids.Order().Select(i => i.ToString(CultureInfo.InvariantCulture)) });
            var temp = path + ".tmp";
            File.WriteAllText(temp, body);
            File.Move(temp, path, true);
            return true;
        } catch (Exception e) when (e is IOException or UnauthorizedAccessException or ArgumentException or NotSupportedException) { return false; }
    }
}
