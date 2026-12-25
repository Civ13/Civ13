using System.Net;
using System.Net.Sockets;
using System.Security.Cryptography;
using System.Text;
using System.Text.Json;
using System.Text.RegularExpressions;

namespace Civ13.Launcher;

// Where the player is now, for Discord presence (Civ13
// code/modules/launcher_presence/launcher_presence.dm). Every region behind a
// host's relay shares one public port, so the joined world's name goes stale
// as soon as the player travels. When the joined world's status says it
// answers (launcher_presence), each join gets a fresh random key: it goes to
// the game in the join link, the game carries it on every region link, and the
// launcher asks with a hash of it which region and map the player is on. The
// answer never names the BYOND key, character or position.
public static class GamePresence {
    public static readonly TimeSpan Interval = TimeSpan.FromSeconds(30);
    public static readonly TimeSpan Timeout = TimeSpan.FromSeconds(3);
    public const int MaxBytes = 1024;
    private static readonly Regex KeyShape = new("^[A-Za-z0-9_-]{32,64}$", RegexOptions.CultureInvariant);
    private static readonly Regex TopicParamShape = new("^[a-z][a-z0-9_]{0,39}$", RegexOptions.CultureInvariant);
    private static readonly UTF8Encoding StrictUtf8 = new(false, true);

    public sealed record Place(string Region, string Map);

    // One join: the verified address and port the game started on, and its key.
    public sealed record Session(IPAddress Address, int Port, string Key) {
        public string PollId => GamePresence.PollId(Key);
    }

    public static bool ValidKey(string? key) => key != null && KeyShape.IsMatch(key);

    // 32 random bytes, base64url without padding: 43 characters.
    public static string NewKey() =>
        Convert.ToBase64String(RandomNumberGenerator.GetBytes(32)).TrimEnd('=').Replace('+', '-').Replace('/', '_');

    // What the world matches an ask against: sha1 of a label and the key.
    public static string PollId(string key, string saltPrefix = "civ13-presence:") {
        if (!ValidKey(key)) throw new IOException("Presence key is malformed.");
        if (string.IsNullOrEmpty(saltPrefix)) throw new IOException("Presence salt prefix is malformed.");
        return Convert.ToHexString(SHA1.HashData(Encoding.ASCII.GetBytes(saltPrefix + key))).ToLowerInvariant();
    }

    public static string Topic(string pollId, string topicParam = "civ13_presence") {
        if (pollId.Length != 40 || pollId.Any(c => !Uri.IsHexDigit(c) || char.IsUpper(c))) throw new IOException("Presence poll id is malformed.");
        if (!TopicParamShape.IsMatch(topicParam)) throw new IOException("Presence topic parameter is malformed.");
        return "?" + topicParam + "=" + pollId;
    }

    // The world's answer: a Place when it knows where the player is, null when
    // it does not (yet). Throws IOException for anything else, such as a world
    // without this topic, so the caller stops asking.
    internal static Place? Parse(ReadOnlyMemory<byte> packet) {
        var bytes = packet.Span;
        if (bytes.Length is < 8 or > MaxBytes || bytes[0] != 0 || bytes[1] != 0x83 ||
            ((bytes[2] << 8) | bytes[3]) + 4 != bytes.Length || bytes[4] != 0x06 || bytes[^1] != 0)
            throw new IOException("Invalid presence answer.");
        var json = packet.Slice(5, packet.Length - 6);
        try {
            StrictUtf8.GetCharCount(json.Span);
            using var document = JsonDocument.Parse(json, new JsonDocumentOptions { MaxDepth = 4 });
            var root = document.RootElement;
            if (root.ValueKind != JsonValueKind.Object || !root.TryGetProperty("v", out var v) || !v.TryGetInt32(out var version) || version != 1 ||
                !root.TryGetProperty("found", out var found) || !found.TryGetInt32(out var isFound) || isFound is < 0 or > 1)
                throw new IOException("Unsupported presence answer.");
            if (isFound == 0) return null;
            var place = new Place(Text(root, "region"), Text(root, "map"));
            return place.Region.Length == 0 && place.Map.Length == 0 ? null : place;
        } catch (Exception error) when (error is JsonException or DecoderFallbackException or InvalidOperationException) {
            throw new IOException("Invalid presence answer.", error);
        }
    }

    private static string Text(JsonElement root, string name) {
        if (!root.TryGetProperty(name, out var value)) return "";
        if (value.ValueKind != JsonValueKind.String) throw new IOException("Invalid presence " + name + ".");
        var text = new string(value.GetString()!.Select(c => char.IsControl(c) ? ' ' : c).ToArray()).Trim();
        return text.Length <= 64 ? text : text[..64];
    }

    // An empty answer is the world's limiter (asked too soon): not known yet.
    public static async Task<Place?> Ask(Session session, CancellationToken token = default) {
        using var deadline = CancellationTokenSource.CreateLinkedTokenSource(token);
        deadline.CancelAfter(Timeout);
        using var client = new TcpClient(AddressFamily.InterNetwork) { NoDelay = true };
        await client.ConnectAsync(session.Address, session.Port, deadline.Token);
        await using var stream = client.GetStream();
        await stream.WriteAsync(MidiKeyboard.Packet(Topic(session.PollId)), deadline.Token);
        var packet = await ByondStatus.ReadResponse(stream, deadline.Token);
        if (packet.Length == 6 && packet.Span[4] == 0x06) return null; // ""
        return Parse(packet);
    }

    // Discord's two lines: what and where. The server comes from the join (the
    // host is the same for every region behind it); region and map from the
    // last answer, else the joined world's map as before.
    public static (string Details, string State) Lines(GameServer joined, Place? place, string gameName = "Civ13") {
        if (place == null) return ("Playing " + gameName, DiscordPresence.ServerLine(joined));
        var details = "Playing " + gameName + " on " + joined.Host;
        var region = place.Region;
        var map = place.Map;
        string state;
        if (region.Length == 0) state = "Map: " + map;
        else if (map.Length == 0 || string.Equals(map, region, StringComparison.OrdinalIgnoreCase)) state = "Region: " + region;
        else state = "Region: " + region + " - Map: " + map;
        return (details, state);
    }
}
