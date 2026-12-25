using System.Diagnostics;
using System.IO.Compression;
using System.Security.Cryptography;
using System.Text;
using System.Text.Json;

namespace Civ13.Launcher.ViewRender;

// Draws a character's view from a world's appearance dump (Civ13 agent_view_dump / discord_view) as a PNG, with
// byond-devtools' "ingame --dump" renderer under Node 22. The renderer is a pinned byond-devtools commit kept in
// <launcher root>\byond-devtools\<commit>: only its src\ folder and package.json, checked against a hash of those
// files before every first use. Icons are read from the game checkout (host.json "game_directory"), never the dump.
// One picture is drawn at a time; a short queue waits, anything past it is told to try again.
public sealed record RenderResult(int Status, byte[]? Png, string? Error) {
    public static RenderResult Fail(int status, string error) => new(status, null, error);
}

// What runs node: (file, arguments, working folder, time limit) -> exit code and the end of stderr.
public delegate Task<(int Exit, string Error)> RenderRunner(string file, IReadOnlyList<string> arguments, string workingDirectory, TimeSpan limit, CancellationToken cancel);

public sealed class ViewRenderer {
    // civ13/byond-devtools main on 2026-12-21. Bump both together: TreeHash over src/** and package.json of that commit.
    public const string DevtoolsCommit = "6ad45bc125203e6800467e90d58efaad0dd923fb";
    public const string DevtoolsTreeHash = "152a059ee1be45d1569a45997e2de8d8f898f1c074a5fa8e519d6dc5a9e203af";
    public const string DevtoolsFolder = "byond-devtools";
    public const int NodeMajor = 22;
    public const int MaxDumpBytes = 8 * 1024 * 1024;
    public const int MaxPngBytes = 16 * 1024 * 1024;
    public const int MaxArchiveBytes = 64 * 1024 * 1024;
    public const int MaxWaiting = 3;
    public static readonly TimeSpan RenderLimit = TimeSpan.FromSeconds(30);
    public static string ArchiveUrl(string commit) => "https://codeload.github.com/civ13/byond-devtools/zip/" + commit;

    private readonly string launcherRoot;
    private readonly string gameDirectory;
    private readonly Func<string?> findNode;
    private readonly Func<string, CancellationToken, Task<byte[]>> download;
    private readonly RenderRunner run;
    private readonly string commit;
    private readonly string treeHash;
    private readonly SemaphoreSlim one = new(1, 1);
    private readonly SemaphoreSlim fetching = new(1, 1);
    private int waiting;
    private string? devtools;

    public ViewRenderer(string launcherRoot, string gameDirectory, Func<string?>? findNode = null,
            Func<string, CancellationToken, Task<byte[]>>? download = null, RenderRunner? run = null,
            string commit = DevtoolsCommit, string treeHash = DevtoolsTreeHash) {
        this.launcherRoot = launcherRoot;
        this.gameDirectory = gameDirectory;
        this.findNode = findNode ?? (() => FindNode(Environment.GetEnvironmentVariable));
        this.download = download ?? Download;
        this.run = run ?? Run;
        this.commit = commit;
        this.treeHash = treeHash;
    }

    // The folder the pinned renderer lives in.
    public string DevtoolsDirectory => Path.Combine(launcherRoot, DevtoolsFolder, commit);

    public async Task<RenderResult> Render(byte[] dump, CancellationToken cancel) {
        if (dump.Length == 0 || dump.Length > MaxDumpBytes) return RenderResult.Fail(413, $"The view must be 1 byte to {MaxDumpBytes / (1024 * 1024)} MB.");
        if (!LooksLikeDump(dump)) return RenderResult.Fail(400, "That is not a view dump (an object with region, icon_size, appearances, icons and cells).");
        if (Interlocked.Increment(ref waiting) > MaxWaiting + 1) {
            Interlocked.Decrement(ref waiting);
            return RenderResult.Fail(503, "Busy drawing other views. Try again in a moment.");
        }
        try {
            await one.WaitAsync(cancel);
            try { return await Draw(dump, cancel); }
            finally { one.Release(); }
        } catch (OperationCanceledException) when (cancel.IsCancellationRequested) {
            return RenderResult.Fail(503, "Stopped.");
        } finally { Interlocked.Decrement(ref waiting); }
    }

    private async Task<RenderResult> Draw(byte[] dump, CancellationToken cancel) {
        if (!Directory.Exists(gameDirectory)) return RenderResult.Fail(503, "The game folder in host.json is missing, so there are no icons to draw with.");
        if (findNode() is not { } node) return RenderResult.Fail(503, $"Node.js {NodeMajor} or newer is not installed on this PC (it draws the views).");
        string tools;
        try { tools = await Devtools(cancel); }
        catch (Exception e) when (e is IOException or InvalidDataException or HttpRequestException or UnauthorizedAccessException or TaskCanceledException) {
            return RenderResult.Fail(503, "The view renderer could not be set up: " + e.Message);
        }
        var work = Path.Combine(Path.GetTempPath(), "civ13-view-" + Guid.NewGuid().ToString("N"));
        Directory.CreateDirectory(work);
        try {
            var dumpPath = Path.Combine(work, "view.json");
            var pngPath = Path.Combine(work, "view.png");
            await File.WriteAllBytesAsync(dumpPath, dump, cancel);
            var (exit, error) = await run(node, [Path.Combine(tools, "src", "cli.js"), "ingame", "--root", gameDirectory, "--dump", dumpPath, "--out", pngPath],
                work, RenderLimit, cancel);
            if (exit != 0 || !File.Exists(pngPath)) return RenderResult.Fail(500, "The renderer failed: " + Clip(LastLine(error), 300));
            var length = new FileInfo(pngPath).Length;
            if (length < 8 || length > MaxPngBytes) return RenderResult.Fail(500, "The renderer made no usable picture.");
            var png = await File.ReadAllBytesAsync(pngPath, cancel);
            return png.AsSpan(0, 8).SequenceEqual(PngSignature) ? new RenderResult(200, png, null) : RenderResult.Fail(500, "The renderer made no usable picture.");
        } finally {
            try { Directory.Delete(work, true); } catch (Exception e) when (e is IOException or UnauthorizedAccessException) { }
        }
    }

    private static readonly byte[] PngSignature = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A];

    // A cheap shape check before node sees it: one JSON object with the dump's top-level keys.
    public static bool LooksLikeDump(byte[] dump) {
        try {
            using var document = JsonDocument.Parse(dump, new JsonDocumentOptions { MaxDepth = 256 });
            var top = document.RootElement;
            if (top.ValueKind != JsonValueKind.Object) return false;
            return top.TryGetProperty("region", out var region) && region.ValueKind == JsonValueKind.Array
                && top.TryGetProperty("icon_size", out var size) && size.ValueKind == JsonValueKind.Number
                && new[] { "appearances", "icons", "cells" }.All(key => top.TryGetProperty(key, out var list) && list.ValueKind == JsonValueKind.Array);
        } catch (JsonException) { return false; }
    }

    // The checked renderer folder: verified once per launcher run, fetched and checked when missing or changed.
    public async Task<string> Devtools(CancellationToken cancel) {
        if (devtools != null) return devtools;
        await fetching.WaitAsync(cancel);
        try {
            if (devtools != null) return devtools;
            var target = DevtoolsDirectory;
            if (Directory.Exists(target) && TreeHash(target) == treeHash) return devtools = target;
            var archive = await download(ArchiveUrl(commit), cancel);
            if (archive.Length > MaxArchiveBytes) throw new InvalidDataException("The renderer download is too large.");
            var parent = Path.Combine(launcherRoot, DevtoolsFolder);
            Directory.CreateDirectory(parent);
            var staging = Path.Combine(parent, ".staging-" + Guid.NewGuid().ToString("N"));
            try {
                Extract(archive, staging);
                var got = TreeHash(staging);
                if (got != treeHash) throw new InvalidDataException($"The renderer download does not match its pin (got {got[..12]}, want {treeHash[..Math.Min(12, treeHash.Length)]}).");
                string? backup = null;
                if (Directory.Exists(target)) {
                    backup = Path.Combine(parent, ".backup-" + Guid.NewGuid().ToString("N"));
                    Directory.Move(target, backup);
                }
                try {
                    Directory.Move(staging, target);
                } catch {
                    if (backup != null && Directory.Exists(backup) && !Directory.Exists(target)) {
                        try { Directory.Move(backup, target); } catch (Exception e) when (e is IOException or UnauthorizedAccessException) { }
                    }
                    throw;
                }
                if (backup != null && Directory.Exists(backup)) {
                    try { Directory.Delete(backup, true); } catch (Exception e) when (e is IOException or UnauthorizedAccessException) { }
                }
            } finally {
                if (Directory.Exists(staging)) try { Directory.Delete(staging, true); } catch (Exception e) when (e is IOException or UnauthorizedAccessException) { }
            }
            return devtools = target;
        } finally { fetching.Release(); }
    }

    // Keeps only <top>/src/** and <top>/package.json of a GitHub source zip, refusing odd names.
    public static void Extract(byte[] archive, string into) {
        using var zip = new ZipArchive(new MemoryStream(archive), ZipArchiveMode.Read);
        Directory.CreateDirectory(into);
        long total = 0;
        var buffer = new byte[81920];
        foreach (var entry in zip.Entries) {
            var name = entry.FullName.Replace('\\', '/');
            var cut = name.IndexOf('/');
            if (cut <= 0) continue;
            var inner = name[(cut + 1)..];
            if (inner != "package.json" && !inner.StartsWith("src/", StringComparison.Ordinal)) continue;
            if (inner.EndsWith('/')) continue;
            if (inner.Split('/').Any(part => part is "" or "." or ".." || part.Any(c => !(char.IsAsciiLetterOrDigit(c) || c is '-' or '_' or '.'))))
                throw new InvalidDataException("The renderer download has an unexpected file name: " + Clip(inner, 80));
            if (entry.Length > MaxArchiveBytes) throw new InvalidDataException("The renderer download is too large.");
            var path = Path.GetFullPath(Path.Combine(into, inner.Replace('/', Path.DirectorySeparatorChar)));
            if (!path.StartsWith(Path.GetFullPath(into) + Path.DirectorySeparatorChar, StringComparison.Ordinal)) throw new InvalidDataException("The renderer download leaves its folder.");
            Directory.CreateDirectory(Path.GetDirectoryName(path)!);
            // Enforce actual decompressed byte limits instead of trusting zip header entry.Length.
            long entryBytes = 0;
            try {
                using var input = entry.Open();
                using var output = new FileStream(path, FileMode.CreateNew, FileAccess.Write, FileShare.None);
                int read;
                while ((read = input.Read(buffer, 0, buffer.Length)) > 0) {
                    entryBytes += read;
                    total += read;
                    if (entryBytes > MaxArchiveBytes || total > MaxArchiveBytes)
                        throw new InvalidDataException("The renderer download is too large.");
                    output.Write(buffer, 0, read);
                }
            } catch {
                try { if (File.Exists(path)) File.Delete(path); } catch (Exception e) when (e is IOException or UnauthorizedAccessException) { }
                throw;
            }
        }
    }

    // SHA-256 over every file (sorted by relative path, '/' separators): "<path>\n<length>\n" then its bytes.
    public static string TreeHash(string folder) {
        using var hash = IncrementalHash.CreateHash(HashAlgorithmName.SHA256);
        var files = Directory.EnumerateFiles(folder, "*", SearchOption.AllDirectories)
            .Select(path => (Path: path, Relative: Path.GetRelativePath(folder, path).Replace(Path.DirectorySeparatorChar, '/')))
            .OrderBy(file => file.Relative, StringComparer.Ordinal);
        foreach (var (path, relative) in files) {
            var bytes = File.ReadAllBytes(path);
            hash.AppendData(Encoding.UTF8.GetBytes(relative + "\n" + bytes.Length + "\n"));
            hash.AppendData(bytes);
        }
        return Convert.ToHexString(hash.GetHashAndReset()).ToLowerInvariant();
    }

    // node on PATH, then the installer's default folder; only a major version of NodeMajor or newer counts.
    public static string? FindNode(Func<string, string?> environment, Func<string, int?>? major = null) {
        major ??= NodeVersion;
        var name = OperatingSystem.IsWindows() ? "node.exe" : "node";
        var places = (environment("PATH") ?? "").Split(Path.PathSeparator, StringSplitOptions.RemoveEmptyEntries | StringSplitOptions.TrimEntries)
            .Select(folder => Path.Combine(folder.Trim('"'), name)).ToList();
        foreach (var variable in new[] { "ProgramFiles", "ProgramW6432" })
            if (environment(variable) is { Length: > 0 } programs) places.Add(Path.Combine(programs, "nodejs", name));
        foreach (var place in places.Distinct(StringComparer.OrdinalIgnoreCase)) {
            if (!Path.IsPathFullyQualified(place) || !File.Exists(place)) continue;
            if (major(place) is { } found && found >= NodeMajor) return place;
        }
        return null;
    }

    private static int? NodeVersion(string node) {
        try {
            var start = new ProcessStartInfo(node) { RedirectStandardOutput = true, RedirectStandardError = true, UseShellExecute = false, CreateNoWindow = true };
            start.ArgumentList.Add("--version");
            using var process = Process.Start(start);
            if (process == null) return null;
            var stdout = Drain(process.StandardOutput);
            var stderr = Drain(process.StandardError);
            if (!process.WaitForExit(5000)) { try { process.Kill(true); } catch (InvalidOperationException) { } return null; }
            if (!Task.WhenAll(stdout, stderr).Wait(1000)) return null;
            return stdout.IsCompletedSuccessfully ? ParseNodeMajor(stdout.GetAwaiter().GetResult()) : null;
        } catch (Exception e) when (e is System.ComponentModel.Win32Exception or IOException or InvalidOperationException or AggregateException) { return null; }
    }

    public static int? ParseNodeMajor(string text) {
        var line = text.Trim();
        if (!line.StartsWith('v')) return null;
        var dot = line.IndexOf('.');
        return int.TryParse(dot > 1 ? line[1..dot] : line[1..], System.Globalization.NumberStyles.None, System.Globalization.CultureInfo.InvariantCulture, out var major) ? major : null;
    }

    private static async Task<byte[]> Download(string url, CancellationToken cancel) {
        using var http = new HttpClient { Timeout = TimeSpan.FromSeconds(60) };
        http.DefaultRequestHeaders.UserAgent.ParseAdd("Civ13-Launcher");
        using var response = await http.GetAsync(url, HttpCompletionOption.ResponseHeadersRead, cancel);
        response.EnsureSuccessStatusCode();
        if (response.Content.Headers.ContentLength is > MaxArchiveBytes) throw new InvalidDataException("The renderer download is too large.");
        await using var stream = await response.Content.ReadAsStreamAsync(cancel);
        using var memory = new MemoryStream();
        var buffer = new byte[81920];
        int read;
        while ((read = await stream.ReadAsync(buffer, cancel)) > 0) {
            if (memory.Length + read > MaxArchiveBytes) throw new InvalidDataException("The renderer download is too large.");
            memory.Write(buffer, 0, read);
        }
        return memory.ToArray();
    }

    private static async Task<(int Exit, string Error)> Run(string file, IReadOnlyList<string> arguments, string workingDirectory, TimeSpan limit, CancellationToken cancel) {
        var start = new ProcessStartInfo(file) {
            WorkingDirectory = workingDirectory, UseShellExecute = false, CreateNoWindow = true,
            RedirectStandardOutput = true, RedirectStandardError = true,
        };
        foreach (var argument in arguments) start.ArgumentList.Add(argument);
        using var process = Process.Start(start) ?? throw new IOException("node did not start.");
        var output = Drain(process.StandardOutput);
        var error = Drain(process.StandardError);
        using var timer = CancellationTokenSource.CreateLinkedTokenSource(cancel);
        timer.CancelAfter(limit);
        try { await process.WaitForExitAsync(timer.Token); }
        catch (OperationCanceledException) {
            try { process.Kill(true); } catch (InvalidOperationException) { }
            if (cancel.IsCancellationRequested) throw;
            return (-1, "it took longer than " + (int)limit.TotalSeconds + " seconds");
        }
        await output;
        return (process.ExitCode, await error);
    }

    // Reads a stream to the end, keeping only its last 4 KiB.
    private static async Task<string> Drain(StreamReader reader) {
        var kept = new StringBuilder();
        var buffer = new char[4096];
        int read;
        while ((read = await reader.ReadAsync(buffer)) > 0) {
            kept.Append(buffer, 0, read);
            if (kept.Length > 8192) kept.Remove(0, kept.Length - 4096);
        }
        return kept.ToString();
    }

    private static string LastLine(string text) {
        var lines = text.Split('\n', StringSplitOptions.RemoveEmptyEntries | StringSplitOptions.TrimEntries);
        return lines.Length == 0 ? "no message" : lines[^1];
    }

    private static string Clip(string text, int most) => text.Length <= most ? text : text[..most] + "...";
}
