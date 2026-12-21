using System.IO.Compression;
using System.Net.Http.Headers;
using System.Text.Json;
using System.Text.RegularExpressions;

namespace Civ13.Launcher.Social;

// The SHA-256 GitHub records for a release asset, or null when the release or
// the asset is missing. Never a download of the asset itself.
public interface IReleaseRecord {
    Task<string?> AssetSha256(string tag, string asset);
}

// GitHub's release API (the asset's "digest"). Public, read-only and anonymous:
// no token. Requests carry a plain client name, nothing about the player.
public sealed class GitHubReleaseRecord : IReleaseRecord, IDisposable {
    private const string Repository = "valzargaming/byond-server-manager";
    private readonly HttpClient http;
    public GitHubReleaseRecord() : this(new HttpClientHandler { AllowAutoRedirect = false }) { }
    internal GitHubReleaseRecord(HttpMessageHandler handler) {
        http = new HttpClient(handler) { Timeout = TimeSpan.FromSeconds(20) };
        http.DefaultRequestHeaders.UserAgent.Add(new ProductInfoHeaderValue("Civ13-Launcher", "1"));
        http.DefaultRequestHeaders.Accept.Add(new MediaTypeWithQualityHeaderValue("application/vnd.github+json"));
    }
    public async Task<string?> AssetSha256(string tag, string asset) {
        if (!Regex.IsMatch(tag, "^launcher-v[0-9]+\\.[0-9]+\\.[0-9]+$")) throw new ArgumentException("Not a launcher release tag.", nameof(tag));
        using var response = await http.GetAsync($"https://api.github.com/repos/{Repository}/releases/tags/{tag}", HttpCompletionOption.ResponseHeadersRead);
        if (response.StatusCode == System.Net.HttpStatusCode.NotFound) return null;
        response.EnsureSuccessStatusCode();
        if (response.Content.Headers.ContentLength > 1 << 20) throw new InvalidDataException("Release record too large.");
        var text = await response.Content.ReadAsStringAsync();
        if (text.Length > 1 << 20) throw new InvalidDataException("Release record too large.");
        return CompanionInstaller.DigestFrom(text, tag, asset);
    }
    public void Dispose() => http.Dispose();
}

// "Show Join button on Discord": installs the Social SDK companion from this
// launcher's own release (launcher-v<version>/civ13-social.zip) into social\
// beside Civ13.exe, or removes it. The zip must match the SHA-256 GitHub
// records for that asset, and may hold only the companion's known files.
// Settings (discord.json "sdk_presence") are the caller's: see
// PresenceSettings.SaveSdkPresence. The caller stops the companion first.
public static class CompanionInstaller {
    public const string Asset = "civ13-social.zip";
    public const string Repository = "valzargaming/byond-server-manager";
    private const long MaxFile = 64L << 20, MaxTotal = 160L << 20;
    // Everything a civ13-social.zip may contain; the first two are required.
    internal static readonly string[] Files = [SdkPresence.Executable, "discord_partner_sdk.dll", "License-Notices.txt", "civ13-social.json"];

    public static string Tag(string version) =>
        Regex.IsMatch(version, "^[0-9]+\\.[0-9]+\\.[0-9]+$") ? "launcher-v" + version : throw new ArgumentException("Not a release version.", nameof(version));
    public static string Url(string version) => $"https://github.com/{Repository}/releases/download/{Tag(version)}/{Asset}";

    // The asset's "sha256:<hex>" digest from a release API response, checked.
    internal static string? DigestFrom(string json, string tag, string asset) {
        using var document = JsonDocument.Parse(json, new JsonDocumentOptions { MaxDepth = 16 });
        var root = document.RootElement;
        if (root.ValueKind != JsonValueKind.Object || !root.TryGetProperty("tag_name", out var name) || name.GetString() != tag ||
            (root.TryGetProperty("draft", out var draft) && draft.ValueKind == JsonValueKind.True) ||
            !root.TryGetProperty("assets", out var assets) || assets.ValueKind != JsonValueKind.Array) return null;
        foreach (var item in assets.EnumerateArray()) {
            if (item.ValueKind != JsonValueKind.Object || !item.TryGetProperty("name", out var n) || n.GetString() != asset) continue;
            if (!item.TryGetProperty("digest", out var d) || d.ValueKind != JsonValueKind.String) return null;
            var digest = d.GetString()!;
            return digest.StartsWith("sha256:", StringComparison.Ordinal) && digest.Length == 71 && digest[7..].All(Uri.IsHexDigit)
                ? digest[7..].ToLowerInvariant() : null;
        }
        return null;
    }

    public static string Folder(string launcherDirectory) => Path.Combine(launcherDirectory, SdkPresence.Folder);

    // Downloads, checks and installs; returns a line for the log. Throws
    // InvalidDataException (mismatch, bad zip, no companion in the release) or
    // IOException/HttpRequestException; the existing install, if any, is kept.
    public static async Task<string> Install(string launcherDirectory, string version, ITransport transport, IReleaseRecord record) {
        var tag = Tag(version);
        var expected = await record.AssetSha256(tag, Asset).ConfigureAwait(false)
            ?? throw new InvalidDataException($"Release {tag} has no Discord companion yet.");
        Cleanup(launcherDirectory);
        var stage = Path.Combine(launcherDirectory, "social-stage-" + Guid.NewGuid().ToString("N"));
        Directory.CreateDirectory(stage);
        try {
            var zip = Path.Combine(stage, Asset);
            await transport.Download(Url(version), zip).ConfigureAwait(false);
            Updater.CheckHash(zip, expected);
            var unpacked = Path.Combine(stage, SdkPresence.Folder);
            Extract(zip, unpacked);
            Swap(launcherDirectory, unpacked);
            return $"Installed the Discord companion from {tag} (sha256 {expected[..12]}...).";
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
                throw new InvalidDataException("The companion download holds an unexpected file.");
            if (entry.Length > MaxFile || (total += entry.Length) > MaxTotal)
                throw new InvalidDataException("The companion download is too large.");
            var target = Path.Combine(destination, Files.First(f => f.Equals(name, StringComparison.OrdinalIgnoreCase)));
            using (var input = entry.Open())
            using (var output = new FileStream(target, FileMode.CreateNew)) {
                var buffer = new byte[81920];
                long written = 0;
                int read;
                while ((read = input.Read(buffer)) > 0) {
                    if ((written += read) > entry.Length) throw new InvalidDataException("The companion download is corrupt.");
                    output.Write(buffer, 0, read);
                }
            }
        }
        if (!seen.Contains(Files[0]) || !seen.Contains(Files[1]))
            throw new InvalidDataException("The companion download is incomplete.");
    }

    // Replaces social\ with the unpacked folder; the old one comes back if the move fails.
    private static void Swap(string launcherDirectory, string unpacked) {
        var folder = Folder(launcherDirectory);
        string? old = null;
        if (Directory.Exists(folder)) {
            old = Path.Combine(launcherDirectory, "social-old-" + Guid.NewGuid().ToString("N"));
            Move(folder, old);
        }
        try { Directory.Move(unpacked, folder); }
        catch {
            if (old != null && !Directory.Exists(folder)) Directory.Move(old, folder);
            throw;
        }
        if (old != null) TryDelete(old);
    }

    // Removes social\ (the caller has stopped the companion). Returns whether
    // anything was there. The player's Discord sign-in is kept elsewhere
    // (%LOCALAPPDATA%\Civ13\discord-social) and is not touched.
    public static bool Remove(string launcherDirectory) {
        var folder = Folder(launcherDirectory);
        Cleanup(launcherDirectory);
        if (!Directory.Exists(folder)) return false;
        var gone = Path.Combine(launcherDirectory, "social-old-" + Guid.NewGuid().ToString("N"));
        Move(folder, gone); // Fails while a file is still in use; social\ then stays whole.
        TryDelete(gone);
        return true;
    }

    // A companion that was just stopped can hold its files for a moment.
    private static void Move(string from, string to) {
        for (var attempt = 1; ; attempt++) {
            try { Directory.Move(from, to); return; }
            catch (Exception e) when (attempt < 10 && e is IOException or UnauthorizedAccessException) { Thread.Sleep(200); }
        }
    }

    // Leftovers of an install that was interrupted.
    private static void Cleanup(string launcherDirectory) {
        try {
            foreach (var dir in Directory.EnumerateDirectories(launcherDirectory, "social-*"))
                if (Path.GetFileName(dir) is { } name && (name.StartsWith("social-stage-", StringComparison.Ordinal) || name.StartsWith("social-old-", StringComparison.Ordinal)))
                    TryDelete(dir);
        } catch (Exception e) when (e is IOException or UnauthorizedAccessException) { }
    }

    private static void TryDelete(string path) {
        try { if (Directory.Exists(path)) Directory.Delete(path, true); }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException) { }
    }
}
