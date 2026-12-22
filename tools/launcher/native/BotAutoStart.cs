using System.Text.Json;

namespace Civ13.Launcher;

// "Start Civilizationbot when the launcher opens", kept in bot-autostart.json in the launcher data folder
// ({"enabled":true}). Off when the file is missing or unreadable, so existing hosts change nothing until
// the operator ticks the box on the Civilizationbot tab or runs Civ13.exe --bot auto-start on.
public static class BotAutoStart {
    public const string FileName = "bot-autostart.json";

    public static bool Enabled(string root) {
        try {
            using var document = JsonDocument.Parse(File.ReadAllText(Path.Combine(root, FileName)));
            return document.RootElement.ValueKind == JsonValueKind.Object &&
                document.RootElement.TryGetProperty("enabled", out var enabled) && enabled.ValueKind == JsonValueKind.True;
        } catch (Exception e) when (e is IOException or UnauthorizedAccessException or JsonException) {
            return false;
        }
    }

    public static void Set(string root, bool enabled) {
        Directory.CreateDirectory(root);
        Updater.AtomicText(Path.Combine(root, FileName), JsonSerializer.Serialize(new { enabled }));
    }

    // Whether the window should start the bot now: only on a status answer that says it is not running
    // and no stop request is waiting. A bot already running (here or elsewhere) is left alone, and a
    // status that could not be read never starts a second copy.
    public static bool ShouldStart(bool enabled, BotStatus? status) =>
        enabled && status is { Ok: true, Running: false, StopPending: false };
}
