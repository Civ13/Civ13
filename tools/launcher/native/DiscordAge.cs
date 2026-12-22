using System.Text.Json;

namespace Civ13.Launcher;

// Discord's minimum age (docs/discord-age.md). Before any Discord social
// feature - the Join button companion, friends and messages, Discord sign-in,
// voice chat and team chat, which give the player a Discord account of their
// own - the player confirms they meet Discord's minimum age: 13, or higher
// where their country sets a higher age. A "no" keeps all of them off. The
// answer stays in the launcher data folder (discord-age.json) and nowhere else;
// joins carry only civ13_age=1 when it is a yes, so the game can tell the bot.
public enum DiscordAgeAnswer { Unknown, Confirmed, Declined }

public static class DiscordAge {
    public const string FileName = "discord-age.json";
    public const string Question =
        "Discord's chat features (friends, messages, voice and team chat) are only for people who meet Discord's minimum age: " +
        "13, or older where your country sets a higher age.";
    public const string DeclinedText =
        "Discord features are off because you said you do not meet Discord's minimum age. " +
        "You can still play; in-game chat and OOC work as always.";

    public static DiscordAgeAnswer Load(string root) {
        try {
            var path = Path.Combine(root, FileName);
            if (!File.Exists(path) || new FileInfo(path).Length > 4096) return DiscordAgeAnswer.Unknown;
            using var json = JsonDocument.Parse(File.ReadAllText(path));
            var r = json.RootElement;
            if (r.ValueKind != JsonValueKind.Object || !r.TryGetProperty("schema", out var s) || s.ValueKind != JsonValueKind.Number ||
                !s.TryGetInt32(out var schema) || schema != 1 || !r.TryGetProperty("meets_minimum_age", out var a)) return DiscordAgeAnswer.Unknown;
            return a.ValueKind switch { JsonValueKind.True => DiscordAgeAnswer.Confirmed, JsonValueKind.False => DiscordAgeAnswer.Declined, _ => DiscordAgeAnswer.Unknown };
        } catch (Exception e) when (e is IOException or UnauthorizedAccessException or JsonException) { return DiscordAgeAnswer.Unknown; }
    }

    public static bool Confirmed(string root) => Load(root) == DiscordAgeAnswer.Confirmed;

    // Unknown forgets the answer so the question comes back.
    public static void Save(string root, DiscordAgeAnswer answer) {
        var path = Path.Combine(root, FileName);
        if (answer == DiscordAgeAnswer.Unknown) {
            if (File.Exists(path)) File.Delete(path);
            return;
        }
        Directory.CreateDirectory(root);
        var temp = path + ".tmp";
        File.WriteAllText(temp, JsonSerializer.Serialize(new {
            schema = 1, meets_minimum_age = answer == DiscordAgeAnswer.Confirmed, answered = DateTimeOffset.UtcNow.ToString("yyyy-MM-dd")
        }));
        File.Move(temp, path, true);
    }
}
