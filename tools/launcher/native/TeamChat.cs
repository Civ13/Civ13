using System.Collections.Concurrent;
using System.Diagnostics;
using System.Globalization;
using System.Text;

namespace Civ13.Launcher;

// Team chat through the voice app (civ13-voice.exe --chat 1): the
// out-of-character text chat of the team lobby the voice app is in. Civ13's
// bot posts the game's Team OOC lines there as each speaker, and carries what
// launcher players write back into the game. Only voice apps whose
// voice\civ13-voice.json declares team_chat get --chat; older ones start
// exactly as before. Lines live in memory for this game only and are never
// logged (protocol: companion/voice/team_chat.hpp).
public enum TeamModerationAction { Show, Hide, Blur, Replace }
public sealed record TeamLine(DateTimeOffset Sent, string Name, string Text, bool Own, bool FromGame, bool Shortened,
    ulong MessageId = 0, bool Blurred = false);

public abstract record TeamChatEvent;
public sealed record TeamChatHello : TeamChatEvent;
public sealed record TeamChatTeam(string? Team) : TeamChatEvent;
public sealed record TeamChatLine(TeamLine Line) : TeamChatEvent;
public sealed record TeamChatModeration(ulong MessageId, TeamModerationAction Action, TeamLine Line) : TeamChatEvent;
public sealed record TeamChatSent(ulong Request, bool Ok) : TeamChatEvent;

public static class TeamChatWire {
    public const int Version = 1;
    public const int MaxChars = 1024;
    public const int MaxName = 64;
    // Version 2 voice apps (VoiceControl.cs) send the same team chat lines.
    private const string Prefix = "C13V 1 ", Prefix2 = "C13V 2 ";
    private static readonly UTF8Encoding Strict = new(false, true);

    // 1 to 1024 characters, no control characters, not only spaces.
    public static bool ValidText(string? text) {
        if (string.IsNullOrWhiteSpace(text)) return false;
        var count = 0;
        for (var i = 0; i < text.Length; i++) {
            if (char.IsHighSurrogate(text[i])) {
                if (i + 1 >= text.Length || !char.IsLowSurrogate(text[i + 1])) return false;
                i++;
            } else if (char.IsLowSurrogate(text[i]) || char.IsControl(text[i])) return false;
            if (++count > MaxChars) return false;
        }
        return true;
    }

    public static string SendCommand(ulong request, string text) =>
        "send " + request.ToString(CultureInfo.InvariantCulture) + " " + Convert.ToBase64String(Strict.GetBytes(text));

    private static string? Text(string field, int limit) {
        try {
            if (field.Length > limit * 4 * 4 / 3 + 8) return null;
            var text = Strict.GetString(Convert.FromBase64String(field));
            var builder = new StringBuilder(text.Length);
            foreach (var c in text) builder.Append(char.IsControl(c) ? ' ' : c);
            return builder.ToString();
        } catch (Exception e) when (e is FormatException or DecoderFallbackException) {
            return null;
        }
    }

    // One stdout line of the voice app. Status lines and anything malformed
    // give null and are dropped unread.
    public static TeamChatEvent? Parse(string? line) {
        if (line == null || !(line.StartsWith(Prefix, StringComparison.Ordinal) || line.StartsWith(Prefix2, StringComparison.Ordinal)) || line.Length > 16384) return null;
        var parts = line[Prefix.Length..].Split(' ');
        switch (parts[0]) {
            case "hello" when parts.Length == 1:
                return new TeamChatHello();
            case "team" when parts.Length == 2:
                if (parts[1] == "-") return new TeamChatTeam(null);
                var team = Text(parts[1], MaxName);
                return string.IsNullOrWhiteSpace(team) ? null : new TeamChatTeam(team);
            case "sent" when parts.Length == 3:
                if (!ulong.TryParse(parts[1], NumberStyles.None, CultureInfo.InvariantCulture, out var request) || request == 0) return null;
                return parts[2] switch { "1" => new TeamChatSent(request, true), "0" => new TeamChatSent(request, false), _ => null };
            case "line" when parts.Length == 5:
                if (!uint.TryParse(parts[1], NumberStyles.None, CultureInfo.InvariantCulture, out var flags) || flags > 7) return null;
                if (!long.TryParse(parts[2], NumberStyles.None, CultureInfo.InvariantCulture, out var sent)) return null;
                var name = Text(parts[3], MaxName);
                var text = Text(parts[4], MaxChars);
                if (string.IsNullOrWhiteSpace(name) || text == null) return null;
                DateTimeOffset when;
                try { when = DateTimeOffset.FromUnixTimeMilliseconds(sent); } catch (ArgumentOutOfRangeException) { return null; }
                return new TeamChatLine(new TeamLine(when, name, text, (flags & 1) != 0, (flags & 2) != 0, (flags & 4) != 0));
            case "mod" when parts.Length == 7: {
                if (!ulong.TryParse(parts[1], NumberStyles.None, CultureInfo.InvariantCulture, out var id) || id == 0) return null;
                TeamModerationAction? action = parts[2] switch {
                    "show" => TeamModerationAction.Show,
                    "hide" => TeamModerationAction.Hide,
                    "blur" => TeamModerationAction.Blur,
                    "replace" => TeamModerationAction.Replace,
                    _ => null,
                };
                if (action == null) return null;
                if (!uint.TryParse(parts[3], NumberStyles.None, CultureInfo.InvariantCulture, out var modFlags) || modFlags > 7) return null;
                if (!long.TryParse(parts[4], NumberStyles.None, CultureInfo.InvariantCulture, out var modSent)) return null;
                var modName = Text(parts[5], MaxName);
                if (string.IsNullOrWhiteSpace(modName)) return null;
                var hideText = action is TeamModerationAction.Hide or TeamModerationAction.Blur;
                string? modText;
                if (parts[6] == "-") {
                    if (!hideText) return null;
                    modText = "";
                } else {
                    modText = Text(parts[6], MaxChars);
                    if (modText == null) return null;
                }
                DateTimeOffset modWhen;
                try { modWhen = DateTimeOffset.FromUnixTimeMilliseconds(modSent); } catch (ArgumentOutOfRangeException) { return null; }
                return new TeamChatModeration(id, action.Value, new TeamLine(
                    modWhen, modName, hideText ? "" : modText, (modFlags & 1) != 0, (modFlags & 2) != 0, (modFlags & 4) != 0,
                    id, action == TeamModerationAction.Blur));
            }
            default:
                return null;
        }
    }
}

public sealed class TeamChatSession : IDisposable {
    public const int MaxLines = 200;
    public const int MaxPending = 4;
    private readonly ConcurrentQueue<string> incoming = new();
    private readonly Func<string, bool> write;
    private readonly Action? close;
    private readonly List<TeamLine> lines = [];
    private readonly Dictionary<ulong, string> pending = [];
    private ulong nextRequest;
    private string? lastTeam;

    // The voice app spoke the protocol (its hello arrived).
    public bool Supported { get; private set; }
    // The team lobby the voice app is in now; null when none.
    public string? Team { get; private set; }
    public bool Ended { get; private set; }
    public int Unread { get; private set; }
    public IReadOnlyList<TeamLine> Lines => lines;
    // Raised on the UI thread after Pump applied something.
    public event Action? Changed;
    public event Action<string>? SendFailed;
    // Raised on the reader thread: call Pump on the UI thread.
    public event Action? Arrived;

    internal TeamChatSession(Func<string, bool> write, Action? close = null) {
        this.write = write; this.close = close;
    }

    // Reads the voice app's stdout on a thread of its own and writes commands
    // to its stdin. The launcher keeps this session for the game's lifetime.
    public static TeamChatSession Attach(Process voice) {
        var input = voice.StandardInput;
        var session = new TeamChatSession(command => {
            try { input.WriteLine(command); input.Flush(); return true; }
            catch (Exception e) when (e is IOException or ObjectDisposedException or InvalidOperationException) { return false; }
        }, () => {
            try { input.Close(); } catch (Exception e) when (e is IOException or ObjectDisposedException) { }
            voice.Dispose();
        });
        var output = voice.StandardOutput;
        var reader = new Thread(() => {
            try {
                while (output.ReadLine() is { } line) session.Receive(line);
            } catch (Exception e) when (e is IOException or ObjectDisposedException or InvalidOperationException) { }
            session.Receive(null);
        }) { IsBackground = true, Name = "Team chat" };
        reader.Start();
        return session;
    }

    // From any thread. Null marks the end of the voice app's output.
    internal void Receive(string? line) {
        if (line == null) incoming.Enqueue("\n");
        else if (TeamChatWire.Parse(line) == null) return; // status lines are dropped unread
        else incoming.Enqueue(line);
        Arrived?.Invoke();
    }

    public void Pump() {
        var changed = false;
        while (incoming.TryDequeue(out var line)) {
            if (line == "\n") {
                Ended = true; Team = null;
                foreach (var text in pending.Values) SendFailed?.Invoke(text);
                pending.Clear();
                changed = true;
                continue;
            }
            if (TeamChatWire.Parse(line) is { } e) { Apply(e); changed = true; }
        }
        if (changed) Changed?.Invoke();
    }

    internal void Apply(TeamChatEvent e) {
        switch (e) {
            case TeamChatHello: Supported = true; break;
            case TeamChatTeam team:
                // Another team's lines never carry over.
                if (team.Team != null && team.Team != lastTeam) { lines.Clear(); Unread = 0; lastTeam = team.Team; }
                Team = team.Team;
                break;
            case TeamChatLine line:
                if (Team == null) break;
                lines.Add(line.Line);
                if (lines.Count > MaxLines) lines.RemoveRange(0, lines.Count - MaxLines);
                if (!line.Line.Own) Unread++;
                break;
            case TeamChatModeration mod: {
                if (Team == null) break;
                var idx = lines.FindIndex(l => l.MessageId == mod.MessageId);
                if (idx < 0)
                    idx = lines.FindIndex(l => l.MessageId == 0 && l.Sent == mod.Line.Sent && l.Name == mod.Line.Name);
                if (mod.Action == TeamModerationAction.Hide) {
                    if (idx >= 0) {
                        var removed = lines[idx];
                        lines.RemoveAt(idx);
                        if (!removed.Own && Unread > 0) Unread--;
                    }
                    break;
                }
                if (idx >= 0) {
                    lines[idx] = mod.Line;
                    break;
                }
                lines.Add(mod.Line);
                if (lines.Count > MaxLines) lines.RemoveRange(0, lines.Count - MaxLines);
                if (!mod.Line.Own) Unread++;
                break;
            }
            case TeamChatSent sent:
                if (pending.Remove(sent.Request, out var text) && !sent.Ok) SendFailed?.Invoke(text);
                break;
        }
    }

    public void MarkRead() {
        if (Unread == 0) return;
        Unread = 0;
        Changed?.Invoke();
    }

    // False when it cannot go now: no team, too long, too many waiting, or the
    // voice app has closed. Your own line appears once Discord echoes it.
    public bool Send(string text) {
        if (Ended || Team == null || !TeamChatWire.ValidText(text) || pending.Count >= MaxPending) return false;
        var request = ++nextRequest;
        if (!write(TeamChatWire.SendCommand(request, text))) return false;
        pending[request] = text;
        return true;
    }

    public void Dispose() => close?.Invoke();
}
