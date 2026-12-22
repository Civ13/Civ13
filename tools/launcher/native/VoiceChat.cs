using System.Diagnostics;
using System.Security.Cryptography;
using System.Text.RegularExpressions;

namespace Civ13.Launcher;

// Optional launcher voice chat (issue #5122 Phase 3, docs/launcher-voice-plan.md).
// Voice is on when the voice app is installed beside the launcher in
// voice\civ13-voice.exe (the Discord Social SDK runtime ships with it, never
// with the launcher). Each join gets a fresh random key: it goes to the game
// in the join link and to the voice app on stdin, and nowhere else. A voice
// app that is missing, blocked or failing never stops the game from joining.
public static class VoiceChat {
    public const string Folder = "voice";
    public const string Executable = "civ13-voice.exe";
    // Written by Build-VoiceProto.ps1 beside the voice app: {"schema":1,"team_chat":1}.
    public const string Manifest = "civ13-voice.json";
    private static readonly Regex KeyShape = new("^[A-Za-z0-9_-]{32,64}$", RegexOptions.CultureInvariant);

    public static bool ValidKey(string? key) => key != null && KeyShape.IsMatch(key);

    // 32 random bytes, base64url without padding: 43 characters.
    public static string NewKey() =>
        Convert.ToBase64String(RandomNumberGenerator.GetBytes(32)).TrimEnd('=').Replace('+', '-').Replace('/', '_');

    public static string? Installed(string? launcherDirectory = null) {
        var root = launcherDirectory ?? AppContext.BaseDirectory;
        var exe = Path.Combine(root, Folder, Executable);
        return File.Exists(exe) ? exe : null;
    }

    // Whether the installed voice app takes --chat 1 (team chat, TeamChat.cs).
    public static bool DeclaresTeamChat(string voiceExe) {
        try {
            var path = Path.Combine(Path.GetDirectoryName(voiceExe)!, Manifest);
            if (!File.Exists(path) || new FileInfo(path).Length > 4096) return false;
            using var json = System.Text.Json.JsonDocument.Parse(File.ReadAllText(path));
            var root = json.RootElement;
            return root.ValueKind == System.Text.Json.JsonValueKind.Object &&
                root.TryGetProperty("schema", out var schema) && schema.ValueKind == System.Text.Json.JsonValueKind.Number && schema.TryGetInt32(out var s) && s == 1 &&
                root.TryGetProperty("team_chat", out var v) && v.ValueKind == System.Text.Json.JsonValueKind.Number && v.TryGetInt32(out var level) && level >= TeamChatWire.Version;
        } catch (Exception e) when (e is IOException or UnauthorizedAccessException or ArgumentException or System.Text.Json.JsonException) { return false; }
    }

    // Starts the voice app for a game that just started. Returns null, with a
    // note on output, when voice cannot start; the game keeps running.
    // With teamChat its stdin stays open for chat commands and its stdout is
    // the caller's to read (TeamChatSession.Attach).
    public static Process? Start(VerifiedGameServer verified, string exe, Process game, string key, TextWriter output, bool teamChat = false) {
        try {
            var voice = Process.Start(ServerCatalog.VoiceStart(verified, exe, game.Id, teamChat));
            if (voice == null) throw new IOException("Voice chat did not start.");
            voice.StandardInput.WriteLine(key);
            if (teamChat) voice.StandardInput.Flush();
            else voice.StandardInput.Close();
            output.WriteLine("Voice chat on: hold F5 to talk to players in sight, F6 for team radio. Change them in OOC > Keybindings." +
                (teamChat ? " Team chat opens from the launcher while you are on a team." : ""));
            return voice;
        } catch (Exception e) when (e is IOException or System.ComponentModel.Win32Exception or InvalidOperationException) {
            output.WriteLine("Voice chat unavailable: " + e.Message + " The game is unaffected.");
            return null;
        }
    }
}
