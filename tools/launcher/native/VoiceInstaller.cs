using System.IO.Compression;
using System.Text.Json;
using Civ13.Launcher.Social;

namespace Civ13.Launcher;

// "Voice chat" (footer box): installs the voice app from this launcher's own
// release (launcher-v<version>/civ13-voice.zip, built and attached by the
// release workflow) into voice\ beside Civ13.exe, keeps it in step with the
// launcher, or removes it. The zip must match the SHA-256 GitHub records for
// that asset and may hold only the voice app's known files.
//
// The launcher writes voice\civ13-voice-installed.json after an install. Only
// a folder carrying that stamp is ever updated or replaced automatically: a
// voice app someone unpacked by hand is left exactly as it is.
public static class VoiceInstaller {
    public const string Asset = "civ13-voice.zip";
    public const string Stamp = "civ13-voice-installed.json";
    private const long MaxFile = 64L << 20, MaxTotal = 160L << 20;
    // Everything a civ13-voice.zip may contain; civ13-voice.exe is required.
    // discord_partner_sdk.dll is optional (standalone Rigmesh voice needs no SDK).
    internal static readonly string[] Files = [VoiceChat.Executable, "discord_partner_sdk.dll", "License-Notices.txt", VoiceChat.Manifest];

    public static string Url(string version) => $"https://github.com/{CompanionInstaller.Repository}/releases/download/{CompanionInstaller.Tag(version)}/{Asset}";
    public static string Folder(string launcherDirectory) => Path.Combine(launcherDirectory, VoiceChat.Folder);

    // The release tag the launcher installed from, or null for no install or
    // a hand-made one.
    public static string? InstalledTag(string launcherDirectory) {
        try {
            var path = Path.Combine(Folder(launcherDirectory), Stamp);
            if (!File.Exists(path) || new FileInfo(path).Length > 4096) return null;
            using var json = JsonDocument.Parse(File.ReadAllText(path));
            var root = json.RootElement;
            return root.ValueKind == JsonValueKind.Object && root.TryGetProperty("schema", out var s) && s.ValueKind == JsonValueKind.Number &&
                   s.TryGetInt32(out var schema) && schema == 1 && root.TryGetProperty("tag", out var t) && t.ValueKind == JsonValueKind.String &&
                   t.GetString() is { } tag && tag.StartsWith("launcher-v", StringComparison.Ordinal)
                ? tag : null;
        } catch (Exception e) when (e is IOException or UnauthorizedAccessException or JsonException) { return null; }
    }

    // Whether this launcher should refresh the voice app it installed earlier:
    // only a launcher-made install from another release.
    public static bool NeedsUpdate(string launcherDirectory, string version) =>
        InstalledTag(launcherDirectory) is { } tag && tag != CompanionInstaller.Tag(version) &&
        File.Exists(Path.Combine(Folder(launcherDirectory), VoiceChat.Executable));

    // Downloads, checks and installs; returns a line for the log. Throws
    // InvalidDataException (mismatch, bad zip, no voice app in the release) or
    // IOException/HttpRequestException; the existing voice\, if any, is kept.
    // A running voice app holds its files, so the swap then fails and the old
    // folder stays; the next launcher start tries again.
    public static async Task<string> Install(string launcherDirectory, string version, ITransport transport, IReleaseRecord record) {
        var tag = CompanionInstaller.Tag(version);
        var expected = await record.AssetSha256(tag, Asset).ConfigureAwait(false)
            ?? throw new InvalidDataException($"Release {tag} has no voice app yet.");
        Cleanup(launcherDirectory);
        var stage = Path.Combine(launcherDirectory, "voice-stage-" + Guid.NewGuid().ToString("N"));
        Directory.CreateDirectory(stage);
        try {
            var zip = Path.Combine(stage, Asset);
            await transport.Download(Url(version), zip).ConfigureAwait(false);
            Updater.CheckHash(zip, expected);
            var unpacked = Path.Combine(stage, VoiceChat.Folder);
            Extract(zip, unpacked);
            File.WriteAllText(Path.Combine(unpacked, Stamp), JsonSerializer.Serialize(new { schema = 1, tag, sha256 = expected }));
            Swap(launcherDirectory, unpacked);
            return $"Installed the voice app from {tag} (sha256 {expected[..12]}...).";
        } finally {
            TryDelete(stage);
        }
    }

    // Only the known files, flat, within size limits; the exe and DLL required.
    internal static void Extract(string zip, string destination) {
        Directory.CreateDirectory(destination);
        using var archive = ZipFile.OpenRead(zip);
        var seen = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
        long total = 0;
        foreach (var entry in archive.Entries) {
            if (entry.FullName.EndsWith('/') && entry.Length == 0) continue; // A folder entry from some zip tools
            var name = entry.FullName;
            if (!Files.Contains(name, StringComparer.OrdinalIgnoreCase) || !seen.Add(name))
                throw new InvalidDataException("The voice download holds an unexpected file.");
            if (entry.Length > MaxFile || (total += entry.Length) > MaxTotal)
                throw new InvalidDataException("The voice download is too large.");
            var target = Path.Combine(destination, Files.First(f => f.Equals(name, StringComparison.OrdinalIgnoreCase)));
            using (var input = entry.Open())
            using (var output = new FileStream(target, FileMode.CreateNew)) {
                var buffer = new byte[81920];
                long written = 0;
                int read;
                while ((read = input.Read(buffer)) > 0) {
                    if ((written += read) > entry.Length) throw new InvalidDataException("The voice download is corrupt.");
                    output.Write(buffer, 0, read);
                }
            }
        }
        if (!seen.Contains(Files[0]))
            throw new InvalidDataException("The voice download is incomplete.");
    }

    // Replaces voice\ with the unpacked folder; the old one comes back if the move fails.
    private static void Swap(string launcherDirectory, string unpacked) {
        var folder = Folder(launcherDirectory);
        string? old = null;
        if (Directory.Exists(folder)) {
            old = Path.Combine(launcherDirectory, "voice-old-" + Guid.NewGuid().ToString("N"));
            Move(folder, old);
        }
        try { Directory.Move(unpacked, folder); }
        catch {
            if (old != null && !Directory.Exists(folder)) Directory.Move(old, folder);
            throw;
        }
        if (old != null) TryDelete(old);
    }

    // Removes voice\. Returns whether anything was there. Fails, leaving it
    // whole, while the voice app is running.
    public static bool Remove(string launcherDirectory) {
        var folder = Folder(launcherDirectory);
        Cleanup(launcherDirectory);
        if (!Directory.Exists(folder)) return false;
        var gone = Path.Combine(launcherDirectory, "voice-old-" + Guid.NewGuid().ToString("N"));
        Move(folder, gone);
        TryDelete(gone);
        return true;
    }

    private static void Move(string from, string to) {
        for (var attempt = 1; ; attempt++) {
            try { Directory.Move(from, to); return; }
            catch (Exception e) when (attempt < 10 && e is IOException or UnauthorizedAccessException) { Thread.Sleep(200); }
        }
    }

    // Leftovers of an install that was interrupted.
    private static void Cleanup(string launcherDirectory) {
        try {
            foreach (var dir in Directory.EnumerateDirectories(launcherDirectory, "voice-*"))
                if (Path.GetFileName(dir) is { } name && (name.StartsWith("voice-stage-", StringComparison.Ordinal) || name.StartsWith("voice-old-", StringComparison.Ordinal)))
                    TryDelete(dir);
        } catch (Exception e) when (e is IOException or UnauthorizedAccessException) { }
    }

    private static void TryDelete(string path) {
        try { if (Directory.Exists(path)) Directory.Delete(path, true); }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException) { }
    }
}
