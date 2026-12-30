using System.Security.Cryptography;
using System.Text;
using System.Text.Json;
using System.Text.Json.Nodes;
using System.Text.RegularExpressions;

namespace Civ13.ServerManagement.Manager.Cli;

public static class PayloadSanitizer {
    public const int MinTokenLength = 16;
    public const int MaxTokenFileBytes = 512;

    // Keys that carry host filesystem paths or credentials and must never leave the host via HTTP or edge status pushes.
    private static readonly HashSet<string> StrippedObjectKeys = new(StringComparer.OrdinalIgnoreCase) {
        "config", "_path", "path", "root", "state_dir", "repository", "overlay",
        "token", "token_file", "peer_token_file", "secret", "webhook", "webhook_key",
        "credentials", "password", "api_key", "private_key", "byond_bin", "compiler", "daemon", "rust_g",
    };

    private static readonly Regex WindowsPathPattern = new(@"(?:\b[A-Za-z]:[\\/](?:[^\s\x00-\x1f\x7f""'<>|*?\[\]]+)|\\\\[A-Za-z0-9._-]+\\[^\s\x00-\x1f\x7f""'<>|*?\[\]]+)", RegexOptions.CultureInvariant);
    private static readonly Regex UnixSensitivePathPattern = new(@"(?<![A-Za-z0-9:])/(?:home|root|opt|var|etc|srv|mnt|tmp|usr|run|data|private|proc|sys)(?:/[^\s\x00-\x1f\x7f""'<>:,;)\[\]\\]+)+", RegexOptions.CultureInvariant);
    private static readonly Regex SecretTokenPattern = new(
        @"(?:Bearer\s+[A-Za-z0-9._~+/=-]+|gh[pousr]_[A-Za-z0-9_]{16,}|github_pat_[A-Za-z0-9_]{16,}|(?:x-status-token|authorization|access_key_id|secret_access_key|token|secret|password|webhook_key|api_key)\s*[=:]\s*[^\s,;""']+)",
        RegexOptions.IgnoreCase | RegexOptions.CultureInvariant);

    public static string ReadSecretTokenFile(string tokenFilePath, string optionName) {
        if (string.IsNullOrWhiteSpace(tokenFilePath))
            throw new ArgumentException($"{optionName} path is required.");
        var fullPath = Path.GetFullPath(tokenFilePath);
        var info = new FileInfo(fullPath);
        if (!info.Exists)
            throw new FileNotFoundException($"Token file for {optionName} does not exist.");
        if (info.Length <= 0 || info.Length > MaxTokenFileBytes)
            throw new InvalidDataException($"Token file for {optionName} must be 1 to {MaxTokenFileBytes} bytes.");
        var token = File.ReadAllText(fullPath, Encoding.UTF8).Trim();
        if (token.Length < MinTokenLength || token.Length > 256 || token.Any(c => char.IsControl(c) || char.IsWhiteSpace(c)))
            throw new InvalidDataException($"Token in {optionName} must be {MinTokenLength} to 256 non-whitespace characters.");
        return token;
    }

    // Constant-time comparison using SHA-256 digests so neither content nor token length leaks via timing.
    public static bool VerifyTokenConstantTime(string? candidate, string expectedToken) {
        if (string.IsNullOrEmpty(candidate) || candidate.Length > 512 || string.IsNullOrEmpty(expectedToken))
            return false;
        Span<byte> candidateHash = stackalloc byte[32];
        Span<byte> expectedHash = stackalloc byte[32];
        var candidateBytes = Encoding.UTF8.GetBytes(candidate);
        var expectedBytes = Encoding.UTF8.GetBytes(expectedToken);
        SHA256.HashData(candidateBytes, candidateHash);
        SHA256.HashData(expectedBytes, expectedHash);
        return CryptographicOperations.FixedTimeEquals(candidateHash, expectedHash);
    }

    public static string RedactText(string? input, int maxLength = 400) {
        if (string.IsNullOrEmpty(input)) return "";
        var redacted = SecretTokenPattern.Replace(input, "[redacted-secret]");
        redacted = WindowsPathPattern.Replace(redacted, "[path]");
        redacted = UnixSensitivePathPattern.Replace(redacted, "[path]");
        if (redacted.Length > maxLength)
            redacted = ClipOnRuneBoundary(redacted, maxLength);
        return redacted;
    }

    public static JsonNode? SanitizeJsonElement(JsonElement element, int depth = 0) {
        if (depth > 8) return null;
        switch (element.ValueKind) {
            case JsonValueKind.Object: {
                var obj = new JsonObject();
                foreach (var prop in element.EnumerateObject()) {
                    if (StrippedObjectKeys.Contains(prop.Name)) continue;
                    obj[prop.Name] = SanitizeJsonElement(prop.Value, depth + 1);
                }
                return obj;
            }
            case JsonValueKind.Array: {
                var arr = new JsonArray();
                foreach (var item in element.EnumerateArray())
                    arr.Add(SanitizeJsonElement(item, depth + 1));
                return arr;
            }
            case JsonValueKind.String:
                return JsonValue.Create(RedactText(element.GetString(), 500));
            case JsonValueKind.Number:
                if (element.TryGetInt32(out var i32)) return JsonValue.Create(i32);
                if (element.TryGetInt64(out var l)) return JsonValue.Create(l);
                if (element.TryGetDouble(out var d)) return JsonValue.Create(d);
                return null;
            case JsonValueKind.True:
                return JsonValue.Create(true);
            case JsonValueKind.False:
                return JsonValue.Create(false);
            default:
                return null;
        }
    }

    // Projects <state_dir>/manager/journal.jsonl through Core's LogProjection with bounded lines and redaction.
    public static LogView ProjectJournal(string groupId, string stateDir, int requestedTailLines, out int totalAvailableLines) {
        var clampedLines = Math.Clamp(requestedTailLines, 1, LogRequest.LineLimit);
        var binding = BuildDeterministicBinding(groupId);
        var request = new LogRequest(binding, "manager_journal", clampedLines, LogRequest.CharacterLimit);
        const string clockScope = "bsm_manager_journal_v1";
        const long nowMs = 1_000;
        const long maxAgeMs = 60_000;

        var journalPath = ManagerFiles.Journal(stateDir);
        var rotatedPath = journalPath + ".1";
        var rawLines = new List<string>();
        try {
            if (File.Exists(rotatedPath))
                rawLines.AddRange(ReadLastLinesBounded(rotatedPath, clampedLines + 1));
            if (File.Exists(journalPath))
                rawLines.AddRange(ReadLastLinesBounded(journalPath, clampedLines + 1));
        } catch (UnauthorizedAccessException) {
            totalAvailableLines = 0;
            var deniedObs = new LogObservation(request, clockScope, nowMs, nowMs, LogReadKind.Denied, null, false);
            return LogProjection.Project(request, deniedObs, clockScope, nowMs, maxAgeMs);
        } catch (IOException) {
            totalAvailableLines = 0;
            var unavailableObs = new LogObservation(request, clockScope, nowMs, nowMs, LogReadKind.Unavailable, null, false);
            return LogProjection.Project(request, unavailableObs, clockScope, nowMs, maxAgeMs);
        }

        rawLines.RemoveAll(string.IsNullOrWhiteSpace);
        totalAvailableLines = rawLines.Count;
        var hasEarlier = rawLines.Count > clampedLines;
        var page = hasEarlier ? rawLines.Skip(rawLines.Count - clampedLines).ToList() : rawLines;

        var sanitizedCandidates = new List<string>(page.Count);
        var inputTruncated = false;
        foreach (var raw in page) {
            var sanitized = SanitizeJournalLine(raw);
            if (sanitized.Length > LogRequest.InputLineLimit) {
                sanitized = ClipOnRuneBoundary(sanitized, LogRequest.InputLineLimit);
                inputTruncated = true;
            }
            sanitizedCandidates.Add(sanitized);
        }

        // Select the newest sanitized rows that fit LogRequest.CharacterLimit in chronological order
        // so LogProjection never drops the latest journal events when older rows consume the budget.
        var keptReverse = new List<string>(sanitizedCandidates.Count);
        var remainingChars = LogRequest.CharacterLimit;
        var omittedByBudget = false;
        for (var idx = sanitizedCandidates.Count - 1; idx >= 0; idx--) {
            var candidate = sanitizedCandidates[idx];
            var projectedLen = MeasureProjectedDisplayLength(candidate);
            if (projectedLen <= remainingChars) {
                keptReverse.Add(candidate);
                remainingChars -= projectedLen;
            } else if (keptReverse.Count == 0) {
                // Single newest row exceeds the total character budget: clip its tail to fit.
                keptReverse.Add(ClipToProjectedBudget(candidate, remainingChars));
                inputTruncated = true;
                if (idx > 0) omittedByBudget = true;
                break;
            } else {
                omittedByBudget = true;
                break;
            }
        }
        keptReverse.Reverse();
        var sanitizedPage = keptReverse;
        if (omittedByBudget)
            hasEarlier = true;

        var nextCursor = new LogCursor(binding, "manager_journal", "gen_1", totalAvailableLines);
        var observation = new LogObservation(
            request,
            clockScope,
            SampleMilliseconds: nowMs,
            CompletedMilliseconds: nowMs,
            Kind: LogReadKind.Available,
            Lines: sanitizedPage,
            HasEarlier: hasEarlier,
            InputTruncated: inputTruncated,
            HasMore: false,
            PendingFragment: false,
            NextCursor: nextCursor);

        return LogProjection.Project(request, observation, clockScope, nowMs, maxAgeMs);
    }

    private static int MeasureProjectedDisplayLength(string line) {
        var total = 0;
        for (var i = 0; i < line.Length;) {
            if (Rune.DecodeFromUtf16(line.AsSpan(i), out var rune, out var consumed) != System.Buffers.OperationStatus.Done)
                return LogRequest.CharacterLimit + 1;
            i += consumed;
            var category = Rune.GetUnicodeCategory(rune);
            total += rune.Value == '\\' ? 2
                : category is System.Globalization.UnicodeCategory.Control or System.Globalization.UnicodeCategory.Format
                    or System.Globalization.UnicodeCategory.LineSeparator or System.Globalization.UnicodeCategory.ParagraphSeparator
                    ? (rune.Value <= 0xffff ? 6 : 10)
                    : rune.Utf16SequenceLength;
        }
        return total;
    }

    private static string ClipToProjectedBudget(string line, int maxChars) {
        var sb = new StringBuilder();
        var used = 0;
        for (var i = 0; i < line.Length;) {
            if (Rune.DecodeFromUtf16(line.AsSpan(i), out var rune, out var consumed) != System.Buffers.OperationStatus.Done)
                break;
            var category = Rune.GetUnicodeCategory(rune);
            var len = rune.Value == '\\' ? 2
                : category is System.Globalization.UnicodeCategory.Control or System.Globalization.UnicodeCategory.Format
                    or System.Globalization.UnicodeCategory.LineSeparator or System.Globalization.UnicodeCategory.ParagraphSeparator
                    ? (rune.Value <= 0xffff ? 6 : 10)
                    : rune.Utf16SequenceLength;
            if (used + len > maxChars) break;
            sb.Append(line.AsSpan(i, consumed));
            used += len;
            i += consumed;
        }
        return sb.ToString();
    }

    private static string SanitizeJournalLine(string rawJsonLine) {
        try {
            using var doc = JsonDocument.Parse(rawJsonLine);
            if (doc.RootElement.ValueKind == JsonValueKind.Object) {
                var clean = new JsonObject();
                foreach (var prop in doc.RootElement.EnumerateObject()) {
                    if (StrippedObjectKeys.Contains(prop.Name)) continue;
                    clean[prop.Name] = prop.Value.ValueKind == JsonValueKind.String
                        ? JsonValue.Create(RedactText(prop.Value.GetString(), 400))
                        : SanitizeJsonElement(prop.Value, 1);
                }
                return clean.ToJsonString();
            }
        } catch (JsonException) { }
        return RedactText(rawJsonLine, LogRequest.InputLineLimit);
    }

    private static InstanceBinding BuildDeterministicBinding(string groupId) {
        var safeToken = MakeSafeToken(groupId);
        var hashBytes = SHA256.HashData(Encoding.UTF8.GetBytes("bsm-journal:" + safeToken));
        var guidBytes = new byte[16];
        Array.Copy(hashBytes, guidBytes, 16);
        // Ensure non-empty RFC 4122 v4-shaped deterministic UUID.
        guidBytes[6] = (byte)((guidBytes[6] & 0x0F) | 0x40);
        guidBytes[8] = (byte)((guidBytes[8] & 0x3F) | 0x80);
        var uuid = new Guid(guidBytes).ToString("D");
        var hexHash = Convert.ToHexString(hashBytes).ToLowerInvariant();
        return new InstanceBinding(uuid, "local_host", safeToken, 1, hexHash, InstanceKind.Shard);
    }

    private static string MakeSafeToken(string raw) {
        if (string.IsNullOrWhiteSpace(raw)) return "default_group";
        var sb = new StringBuilder(Math.Min(raw.Length, 64));
        foreach (var ch in raw) {
            if (sb.Length >= 64) break;
            if (ch is >= 'a' and <= 'z' or >= 'A' and <= 'Z' or >= '0' and <= '9' or '_' or '-')
                sb.Append(ch);
            else
                sb.Append('_');
        }
        return sb.Length > 0 ? sb.ToString() : "default_group";
    }

    private static List<string> ReadLastLinesBounded(string path, int keepCount) {
        // Journal rotates at 5 MB; read tail lines cleanly with ReadWrite|Delete sharing so concurrent appends/rotations never block.
        var queue = new Queue<string>(keepCount + 1);
        using var fs = new FileStream(path, FileMode.Open, FileAccess.Read, FileShare.ReadWrite | FileShare.Delete);
        // Seek within the last 256 KiB if the file is large so reading tail lines is O(1) even near 5 MB rotation.
        const long maxTailBytes = 256 * 1024;
        var skipFirstPartialLine = false;
        if (fs.Length > maxTailBytes) {
            fs.Seek(-maxTailBytes, SeekOrigin.End);
            skipFirstPartialLine = true;
        }
        using var reader = new StreamReader(fs, Encoding.UTF8, detectEncodingFromByteOrderMarks: true);
        if (skipFirstPartialLine)
            reader.ReadLine();
        while (reader.ReadLine() is { } line) {
            if (queue.Count >= keepCount) queue.Dequeue();
            queue.Enqueue(line);
        }
        return [.. queue];
    }

    public static string ClipOnRuneBoundary(string text, int maxUtf16Units) {
        if (text.Length <= maxUtf16Units) return text;
        var end = maxUtf16Units;
        if (end > 0 && char.IsHighSurrogate(text[end - 1]))
            end--;
        return text[..end];
    }
}
