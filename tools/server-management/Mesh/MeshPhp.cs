using System.Text.Json;
using System.Text.RegularExpressions;

namespace Civ13.ServerManagement.Mesh;

// What one PHP interpreter said about itself.
public sealed record PhpProbe(string Path, string Source, Version? Version, bool Sodium, string? Problem) {
    public bool Suitable => Problem == null;
}

// Picks the PHP that runs the mesh node. rigmesh needs PHP 8.6 or newer with ext-sodium.
// Order: host.json mesh.php if set (the operator's choice is final: an unsuitable one is reported,
// never silently replaced), else the host's own PHP (host.json bot.php, then php on PATH).
// A pinned download for hosts with no suitable PHP is a later step.
public static class MeshPhp {
    public static readonly Version Minimum = new(8, 6);
    // One JSON line; -n is not used because sodium is often loaded through php.ini.
    public static readonly string[] ProbeArgs = ["-r", "echo json_encode(['version' => PHP_VERSION, 'sodium' => extension_loaded('sodium')]), PHP_EOL;"];
    private static readonly Regex Leading = new(@"^(\d+)\.(\d+)(?:\.(\d+))?", RegexOptions.CultureInvariant);

    public static IReadOnlyList<(string Path, string Source)> Candidates(string? meshPhp, string? botPhp, string? pathVariable, bool windows) {
        if (!string.IsNullOrWhiteSpace(meshPhp)) return [(meshPhp, "host.json mesh.php")];
        var list = new List<(string, string)>();
        var seen = new HashSet<string>(windows ? StringComparer.OrdinalIgnoreCase : StringComparer.Ordinal);
        if (!string.IsNullOrWhiteSpace(botPhp) && seen.Add(System.IO.Path.GetFullPath(botPhp))) list.Add((botPhp, "host.json bot.php"));
        var name = windows ? "php.exe" : "php";
        foreach (var dir in (pathVariable ?? "").Split(System.IO.Path.PathSeparator, StringSplitOptions.RemoveEmptyEntries | StringSplitOptions.TrimEntries)) {
            if (!System.IO.Path.IsPathFullyQualified(dir)) continue; // a relative PATH entry depends on the working folder
            var candidate = System.IO.Path.Combine(dir, name);
            if (File.Exists(candidate) && seen.Add(System.IO.Path.GetFullPath(candidate))) list.Add((candidate, "PATH"));
        }
        return list;
    }

    public static PhpProbe ParseProbe(string path, string source, int exit, string stdout) {
        PhpProbe Bad(string why, Version? version = null) => new(path, source, version, false, why);
        var line = stdout.Split('\n').Select(t => t.Trim()).LastOrDefault(t => t.StartsWith('{'));
        if (line == null) return Bad($"no answer (exit {exit})");
        try {
            using var document = JsonDocument.Parse(line);
            var json = document.RootElement;
            var text = json.ValueKind == JsonValueKind.Object && json.TryGetProperty("version", out var v) && v.ValueKind == JsonValueKind.String ? v.GetString() : null;
            var match = text == null ? null : Leading.Match(text);
            if (match is not { Success: true }) return Bad("no PHP version in its answer");
            var version = new Version(int.Parse(match.Groups[1].Value), int.Parse(match.Groups[2].Value), match.Groups[3].Success ? int.Parse(match.Groups[3].Value) : 0);
            var sodium = json.TryGetProperty("sodium", out var s) && s.ValueKind == JsonValueKind.True;
            if (version < Minimum) return Bad($"PHP {version} is older than {Minimum}", version);
            if (!sodium) return new PhpProbe(path, source, version, false, "the sodium extension is not loaded");
            return new PhpProbe(path, source, version, true, null);
        } catch (JsonException) { return Bad($"no answer (exit {exit})"); }
    }

    // The first suitable candidate, plus every probe for the launcher to show when none fits.
    public static (PhpProbe? Chosen, IReadOnlyList<PhpProbe> Tried) Choose(IEnumerable<(string Path, string Source)> candidates, Func<string, string, PhpProbe> probe) {
        var tried = new List<PhpProbe>();
        foreach (var (path, source) in candidates) {
            var result = File.Exists(path) ? probe(path, source) : new PhpProbe(path, source, null, false, "file not found");
            tried.Add(result);
            if (result.Suitable) return (result, tried);
        }
        return (null, tried);
    }
}
