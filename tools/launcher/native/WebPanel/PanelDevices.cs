using System.Security.Cryptography;
using System.Text;
using System.Text.Json;
using System.Text.Json.Nodes;

namespace Civ13.Launcher.WebPanel;

// Operator: set on the desktop only (Phone panel > Operator, or --web-panel --operator <id> on|off); lets the phone
// use the operator page, which reads players, objects and values in the worlds. New phones start without it.
public sealed record PanelDevice(string Id, string Name, DateTimeOffset Paired, bool Operator = false);

// Paired phones and the one open pairing code, both in the panel's state folder.
// A pairing code is 8 digits, good for 5 minutes and 5 tries, and is stored only as a hash. Pairing gives the phone a
// random 256-bit device key (an HttpOnly cookie); devices.json keeps only its SHA-256, so the file cannot sign anyone in.
// Revoking deletes the device's row; the panel reads devices.json on each request, so it takes effect at once.
public static class PanelDevices {
    public const string DevicesFile = "devices.json";
    public const string PairingFile = "pairing.json";
    public const int MaxDevices = 16;
    public const int MaxTries = 5;
    public static readonly TimeSpan CodeLifetime = TimeSpan.FromMinutes(5);
    private static readonly object Gate = new();

    public enum PairResult { Paired, WrongCode, NoCode, TooManyTries, Full }

    public static string StartPairing(string stateDir, DateTimeOffset now) {
        var code = RandomNumberGenerator.GetInt32(0, 100_000_000).ToString("D8", System.Globalization.CultureInfo.InvariantCulture);
        lock (Gate) {
            Directory.CreateDirectory(stateDir);
            Write(Path.Combine(stateDir, PairingFile), new JsonObject {
                ["schema"] = 1, ["code_sha256"] = Hash(code), ["expires"] = (now + CodeLifetime).ToUnixTimeSeconds(), ["tries"] = 0,
            });
        }
        return code;
    }

    // True while a pairing code is open: the certificate download listens only then.
    public static bool PairingOpen(string stateDir, DateTimeOffset now) {
        lock (Gate) return ReadPairing(stateDir, now) != null;
    }

    public static (PairResult Result, string? Token, PanelDevice? Device) Pair(string stateDir, string code, string name, DateTimeOffset now) {
        lock (Gate) {
            var pairingPath = Path.Combine(stateDir, PairingFile);
            if (ReadPairing(stateDir, now) is not { } pairing) return (PairResult.NoCode, null, null);
            var tries = pairing["tries"]!.GetValue<int>() + 1;
            if (code.Length != 8 || !code.All(char.IsAsciiDigit)
                    || !CryptographicOperations.FixedTimeEquals(Encoding.ASCII.GetBytes(Hash(code)), Encoding.ASCII.GetBytes(pairing["code_sha256"]!.GetValue<string>()))) {
                if (tries >= MaxTries) { File.Delete(pairingPath); return (PairResult.TooManyTries, null, null); }
                pairing["tries"] = tries;
                Write(pairingPath, pairing);
                return (PairResult.WrongCode, null, null);
            }
            // A right code is spent whatever happens next.
            File.Delete(pairingPath);
            var devices = ReadDevices(stateDir);
            if (devices.Count >= MaxDevices) return (PairResult.Full, null, null);
            var token = Convert.ToBase64String(RandomNumberGenerator.GetBytes(32)).TrimEnd('=').Replace('+', '-').Replace('/', '_');
            var device = new PanelDevice(Convert.ToHexString(RandomNumberGenerator.GetBytes(4)).ToLowerInvariant(), CleanName(name), now);
            devices.Add(new JsonObject {
                ["id"] = device.Id, ["name"] = device.Name, ["paired"] = now.ToUnixTimeSeconds(), ["key_sha256"] = Hash(token),
            });
            WriteDevices(stateDir, devices);
            return (PairResult.Paired, token, device);
        }
    }

    // The paired device a cookie's key belongs to, or null.
    public static PanelDevice? Find(string stateDir, string? token) {
        if (token is not { Length: 43 } || !token.All(c => char.IsAsciiLetterOrDigit(c) || c is '-' or '_')) return null;
        var hash = Encoding.ASCII.GetBytes(Hash(token));
        lock (Gate) {
            PanelDevice? found = null;
            foreach (var row in ReadDevices(stateDir))
                if (row is JsonObject device && device["key_sha256"]?.GetValue<string>() is { } stored
                        && CryptographicOperations.FixedTimeEquals(hash, Encoding.ASCII.GetBytes(stored)))
                    found = ToDevice(device);
            return found;
        }
    }

    public static IReadOnlyList<PanelDevice> List(string stateDir) {
        lock (Gate) return [.. ReadDevices(stateDir).OfType<JsonObject>().Select(ToDevice)];
    }

    public static bool Revoke(string stateDir, string id) {
        lock (Gate) {
            var devices = ReadDevices(stateDir);
            var match = devices.OfType<JsonObject>().FirstOrDefault(device => device["id"]?.GetValue<string>() == id);
            if (match == null) return false;
            devices.Remove(match);
            WriteDevices(stateDir, devices);
            return true;
        }
    }

    // Gives or takes the operator page from one paired phone. False when no phone has that id.
    public static bool SetOperator(string stateDir, string id, bool on) {
        lock (Gate) {
            var devices = ReadDevices(stateDir);
            if (devices.OfType<JsonObject>().FirstOrDefault(device => device["id"]?.GetValue<string>() == id) is not { } match) return false;
            match["operator"] = on;
            WriteDevices(stateDir, devices);
            return true;
        }
    }

    public static string CleanName(string name) {
        var clean = new string(name.Where(c => !char.IsControl(c) && c is not ('<' or '>' or '"' or '&')).ToArray()).Trim();
        if (clean.Length > 40) clean = clean[..40].Trim();
        return clean.Length == 0 ? "Phone" : clean;
    }

    private static PanelDevice ToDevice(JsonObject device) => new(device["id"]!.GetValue<string>(), device["name"]!.GetValue<string>(),
        DateTimeOffset.FromUnixTimeSeconds(device["paired"]!.GetValue<long>()),
        device["operator"] is JsonValue flag && flag.TryGetValue<bool>(out var on) && on);

    private static JsonObject? ReadPairing(string stateDir, DateTimeOffset now) {
        var path = Path.Combine(stateDir, PairingFile);
        try {
            if (!File.Exists(path)) return null;
            if (JsonNode.Parse(File.ReadAllText(path)) is JsonObject pairing && pairing["schema"]?.GetValue<int>() == 1
                    && pairing["code_sha256"]?.GetValue<string>() is { Length: 64 } && pairing["tries"]?.GetValue<int>() is >= 0 and < MaxTries
                    && pairing["expires"]?.GetValue<long>() is { } expires && expires > now.ToUnixTimeSeconds()
                    && expires <= (now + CodeLifetime).ToUnixTimeSeconds() + 5)
                return pairing;
            File.Delete(path);
        } catch (Exception error) when (error is JsonException or InvalidOperationException or FormatException) {
            File.Delete(path);
        }
        return null;
    }

    private static JsonArray ReadDevices(string stateDir) {
        var path = Path.Combine(stateDir, DevicesFile);
        if (!File.Exists(path)) return [];
        if (JsonNode.Parse(File.ReadAllText(path)) is not JsonObject root || root["schema"]?.GetValue<int>() != 1 || root["devices"] is not JsonArray devices)
            throw new InvalidDataException(DevicesFile + " is not a schema 1 device list.");
        var copy = new JsonArray();
        foreach (var device in devices)
            if (device is JsonObject row && row["id"]?.GetValue<string>() is { Length: 8 } && row["name"]?.GetValue<string>() is { }
                    && row["key_sha256"]?.GetValue<string>() is { Length: 64 } && row["paired"]?.GetValue<long>() is { })
                copy.Add(row.DeepClone());
        return copy;
    }

    private static void WriteDevices(string stateDir, JsonArray devices) {
        Directory.CreateDirectory(stateDir);
        Write(Path.Combine(stateDir, DevicesFile), new JsonObject { ["schema"] = 1, ["devices"] = devices });
    }

    private static void Write(string path, JsonNode json) {
        var temporary = path + ".tmp";
        File.WriteAllText(temporary, json.ToJsonString(new JsonSerializerOptions { WriteIndented = true }));
        File.Move(temporary, path, true);
    }

    private static string Hash(string text) => Convert.ToHexString(SHA256.HashData(Encoding.UTF8.GetBytes(text))).ToLowerInvariant();
}
