using System.Collections.Concurrent;
using System.Diagnostics;
using System.Globalization;
using System.Text;

namespace Civ13.Launcher;

// Voice controls and voice-app errors (footer "Voice", Gui/VoiceDialog.cs).
// A voice app whose voice\civ13-voice.json declares "team_chat": 2 starts
// with --chat 2: besides team chat (TeamChat.cs) it takes mute, deafen,
// volume, leave and retry on stdin and reports its state, who is talking and
// errors on stdout (protocol: companion/voice/voice_controls.hpp). The
// launcher also reads its exit code. An older voice app (level 1) gets
// --chat 1 and is never sent these commands. Nothing here is logged; the
// voice key stays in the restart closure in memory only.
public enum VoiceState { Starting, Waiting, Connecting, Connected, Disconnected, Left, Stopped }

public sealed record VoiceSpeaker(int Id, bool Team, string Name);

public enum VoiceProblemKind { RuntimeMissing, ServiceUnreachable, ServiceRefused, SignIn, Discord, GameGone, StartFailed, Stopped }
public sealed record VoiceProblem(VoiceProblemKind Kind, string Text);

// What Retry does for a problem.
public enum VoiceRetry {
    None,      // nothing to retry (the game closed, or no problem)
    Ask,       // the voice app still runs: ask the voice service again now ("retry")
    Restart,   // start the voice app again for the same game, with the same key
    Reinstall, // reinstall the voice app (VoiceInstaller), then restart it
}

public abstract record VoiceEvent;
public sealed record VoiceStateEvent(VoiceState State) : VoiceEvent;
public sealed record VoiceSettingsEvent(bool Muted, bool Deafened, int Volume) : VoiceEvent;
public sealed record VoiceSpeakingEvent(int Id, bool Team, bool On, string Name) : VoiceEvent;
public sealed record VoiceErrorEvent(string Code, string Text) : VoiceEvent;
public sealed record VoiceTransportEvent(string Mode) : VoiceEvent;

public static class VoiceWire {
    public const int Version = 2;
    public const int MaxVolume = 200;
    private const string Prefix = "C13V 2 ";
    private static readonly UTF8Encoding Strict = new(false, true);
    private static readonly string[] ErrorCodes = ["token_unreachable", "token_refused", "signin", "discord"];

    public static string MuteCommand(bool on) => "mute " + (on ? "1" : "0");
    public static string DeafenCommand(bool on) => "deafen " + (on ? "1" : "0");
    public static string VolumeCommand(int percent) => "volume " + Math.Clamp(percent, 0, MaxVolume).ToString(CultureInfo.InvariantCulture);
    public const string LeaveCommand = "leave";
    public const string RetryCommand = "retry";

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

    // One stdout line of a level 2 voice app. Team chat lines, status lines
    // and anything malformed give null.
    public static VoiceEvent? Parse(string? line) {
        if (line == null || !line.StartsWith(Prefix, StringComparison.Ordinal) || line.Length > 2048) return null;
        var parts = line[Prefix.Length..].Split(' ');
        switch (parts[0]) {
            case "voice" when parts.Length == 2:
                return parts[1] switch {
                    "waiting" => new VoiceStateEvent(VoiceState.Waiting),
                    "connecting" => new VoiceStateEvent(VoiceState.Connecting),
                    "connected" => new VoiceStateEvent(VoiceState.Connected),
                    "disconnected" => new VoiceStateEvent(VoiceState.Disconnected),
                    "left" => new VoiceStateEvent(VoiceState.Left),
                    _ => null
                };
            case "settings" when parts.Length == 4:
                if (parts[1] is not ("0" or "1") || parts[2] is not ("0" or "1")) return null;
                if (!int.TryParse(parts[3], NumberStyles.None, CultureInfo.InvariantCulture, out var volume) || volume > MaxVolume) return null;
                return new VoiceSettingsEvent(parts[1] == "1", parts[2] == "1", volume);
            case "speaking" when parts.Length == 5:
                if (!int.TryParse(parts[1], NumberStyles.None, CultureInfo.InvariantCulture, out var id) || id > 100000) return null;
                if (parts[2] is not ("r" or "t") || parts[3] is not ("0" or "1")) return null;
                var name = Text(parts[4], TeamChatWire.MaxName);
                if (string.IsNullOrWhiteSpace(name)) return null;
                return new VoiceSpeakingEvent(id, parts[2] == "t", parts[3] == "1", name);
            case "transport" when parts.Length == 2:
                return parts[1] is "discord" or "rigmesh" or "hybrid" ? new VoiceTransportEvent(parts[1]) : null;
            case "error" when parts.Length == 3:
                if (!ErrorCodes.Contains(parts[1])) return null;
                var text = Text(parts[2], 200);
                return text == null ? null : new VoiceErrorEvent(parts[1], text.Trim());
            default:
                return null;
        }
    }

    // The voice app's own error line as a problem for the window.
    public static VoiceProblem Problem(VoiceErrorEvent e) => e.Code switch {
        "token_unreachable" => new VoiceProblem(VoiceProblemKind.ServiceUnreachable, "Voice chat could not reach Civ13's voice service."),
        "token_refused" => new VoiceProblem(VoiceProblemKind.ServiceRefused, "Civ13's voice service did not give this game a voice sign-in" + Reason(e.Text) + "."),
        "signin" => new VoiceProblem(VoiceProblemKind.SignIn, "Discord did not accept the voice sign-in" + Reason(e.Text) + "."),
        _ => new VoiceProblem(VoiceProblemKind.Discord, "Discord voice disconnected" + Reason(e.Text) + "."),
    };

    private static string Reason(string text) => string.IsNullOrWhiteSpace(text) ? "" : " (" + (text.Length > 80 ? text[..80] : text) + ")";

    // A voice app that ended, as a problem; null when it ended normally.
    // exitCode null: it could not be read. left: the player chose Leave voice.
    public static VoiceProblem? ExitProblem(int? exitCode, bool left) => exitCode switch {
        0 when left => null,
        0 => new VoiceProblem(VoiceProblemKind.Stopped, "Voice chat stopped."),
        8 => new VoiceProblem(VoiceProblemKind.RuntimeMissing, "Voice chat needs reinstalling: the Discord voice runtime is missing."),
        7 => new VoiceProblem(VoiceProblemKind.GameGone, "Voice chat stopped: the game no longer knew this voice connection."),
        2 => new VoiceProblem(VoiceProblemKind.StartFailed, "Voice chat could not start (exit code 2)."),
        null => new VoiceProblem(VoiceProblemKind.Stopped, "Voice chat stopped."),
        _ => new VoiceProblem(VoiceProblemKind.Stopped, $"Voice chat stopped (exit code {exitCode.Value.ToString(CultureInfo.InvariantCulture)})."),
    };

    // running: the voice app still runs. gameRunning: the game it serves does.
    public static VoiceRetry RetryFor(VoiceProblem? problem, bool running, bool gameRunning) {
        if (problem == null || !gameRunning) return VoiceRetry.None;
        if (problem.Kind == VoiceProblemKind.RuntimeMissing) return running ? VoiceRetry.None : VoiceRetry.Reinstall;
        if (running) return problem.Kind is VoiceProblemKind.ServiceUnreachable or VoiceProblemKind.ServiceRefused ? VoiceRetry.Ask : VoiceRetry.Restart;
        return VoiceRetry.Restart;
    }
}

// One run of the voice app: its stdout, its stdin and how it ended. Team chat
// lines go to Chat; voice lines are applied here. Thread rules as in
// TeamChatSession: Receive from any thread, Pump on the UI thread.
public sealed class VoiceRun : IDisposable {
    private readonly ConcurrentQueue<string> incoming = new();
    private readonly Func<string, bool> write;
    private readonly Action? close;
    private readonly Dictionary<(int, bool), VoiceSpeaker> speaking = [];
    private int? exitCode;

    // The chat level this run was started with: 1 team chat, 2 also controls.
    public int Level { get; }
    public TeamChatSession Chat { get; }
    // The voice app answered with a version 2 hello: it takes the controls.
    public bool Controls { get; private set; }
    public VoiceState State { get; private set; } = VoiceState.Starting;
    public string Transport { get; private set; } = "";
    public bool Muted { get; private set; }
    public bool Deafened { get; private set; }
    public int Volume { get; private set; } = 100;
    public VoiceProblem? Problem { get; private set; }
    public bool Ended { get; private set; }
    public int? ExitCode => exitCode;
    public IReadOnlyList<VoiceSpeaker> Speaking => speaking.Values.OrderBy(s => s.Id).ToList();
    public event Action? Arrived;
    public event Action? Changed;

    internal VoiceRun(int level, Func<string, bool> write, Action? close = null) {
        Level = level; this.write = write; this.close = close;
        Chat = new TeamChatSession(write);
    }

    // Reads the voice app's stdout on a thread of its own; its exit code once it ends.
    public static VoiceRun Attach(Process voice, int level) {
        var input = voice.StandardInput;
        var run = new VoiceRun(level, command => {
            try { input.WriteLine(command); input.Flush(); return true; }
            catch (Exception e) when (e is IOException or ObjectDisposedException or InvalidOperationException) { return false; }
        }, () => {
            try { input.Close(); } catch (Exception e) when (e is IOException or ObjectDisposedException) { }
            voice.Dispose();
        });
        var output = voice.StandardOutput;
        var reader = new Thread(() => {
            try {
                while (output.ReadLine() is { } line) run.Receive(line);
            } catch (Exception e) when (e is IOException or ObjectDisposedException or InvalidOperationException) { }
            int? code = null;
            try { if (voice.WaitForExit(5000)) code = voice.ExitCode; }
            catch (Exception e) when (e is InvalidOperationException or System.ComponentModel.Win32Exception) { }
            run.End(code);
        }) { IsBackground = true, Name = "Voice app" };
        reader.Start();
        return run;
    }

    // From any thread. Status lines are dropped unread.
    internal void Receive(string line) {
        // The version 2 hello is both: team chat is supported and so are the controls.
        var voice = line == "C13V 2 hello" || VoiceWire.Parse(line) != null;
        var chat = TeamChatWire.Parse(line) != null;
        if (!voice && !chat) return;
        if (voice) incoming.Enqueue(line);
        if (chat) Chat.Receive(line);
        Arrived?.Invoke();
    }

    // From any thread: the voice app's output ended and it exited with code.
    internal void End(int? code) {
        exitCode = code;
        incoming.Enqueue("\n");
        Chat.Receive(null);
        Arrived?.Invoke();
    }

    public void Pump() {
        Chat.Pump();
        var changed = false;
        while (incoming.TryDequeue(out var line)) {
            changed = true;
            if (line == "\n") {
                Ended = true;
                speaking.Clear();
                var left = State == VoiceState.Left;
                State = left ? VoiceState.Left : VoiceState.Stopped;
                Problem = VoiceWire.ExitProblem(exitCode, left) ?? Problem;
                if (left) Problem = null;
                continue;
            }
            if (line == "C13V 2 hello") { Controls = Level >= VoiceWire.Version; continue; }
            if (VoiceWire.Parse(line) is { } e) Apply(e);
        }
        if (changed) Changed?.Invoke();
    }

    internal void Apply(VoiceEvent e) {
        switch (e) {
            case VoiceStateEvent s:
                State = s.State;
                if (s.State != VoiceState.Connected) speaking.Clear();
                // Progress clears a voice service problem: the voice app got through.
                if (s.State is VoiceState.Connecting or VoiceState.Connected &&
                    Problem?.Kind is VoiceProblemKind.ServiceUnreachable or VoiceProblemKind.ServiceRefused or VoiceProblemKind.SignIn or VoiceProblemKind.Discord)
                    Problem = null;
                break;
            case VoiceSettingsEvent s:
                Muted = s.Muted; Deafened = s.Deafened; Volume = s.Volume;
                break;
            case VoiceSpeakingEvent s:
                if (s.On) speaking[(s.Id, s.Team)] = new VoiceSpeaker(s.Id, s.Team, s.Name);
                else speaking.Remove((s.Id, s.Team));
                break;
            case VoiceErrorEvent error:
                Problem = VoiceWire.Problem(error);
                break;
            case VoiceTransportEvent transport:
                Transport = transport.Mode;
                break;
        }
    }

    // Commands go only to a voice app that said it takes them.
    private bool Command(string command) => Controls && !Ended && write(command);
    public bool SetMuted(bool on) => Command(VoiceWire.MuteCommand(on));
    public bool SetDeafened(bool on) => Command(VoiceWire.DeafenCommand(on));
    public bool SetVolume(int percent) => Command(VoiceWire.VolumeCommand(percent));
    public bool Leave() => Command(VoiceWire.LeaveCommand);
    public bool AskAgain() => Command(VoiceWire.RetryCommand);

    public void Dispose() => close?.Invoke();
}

// One game's voice: the current run of the voice app and the way to start it
// again for the same game. The launcher keeps it for the game's lifetime.
public sealed class VoiceSession : IDisposable {
    private readonly Func<VoiceRun?> start;
    private readonly Func<bool> gameRunning;
    private readonly Action? close;
    private bool reinstalling;

    public VoiceRun? Run { get; private set; }
    // The player's choices, sent again to every new run.
    public bool Muted { get; private set; }
    public bool Deafened { get; private set; }
    public int Volume { get; private set; } = 100;
    // Set when a start failed outright (no run to read).
    public VoiceProblem? StartProblem { get; private set; }
    public bool GameRunning => gameRunning();
    // Raised on the UI thread after something changed.
    public event Action? Changed;
    // Raised on a reader thread: call Pump on the UI thread.
    public event Action? Arrived;
    // A new run started: its team chat replaces the old one.
    public event Action<TeamChatSession>? ChatStarted;

    // start: starts the voice app for this game with the same key, or null.
    internal VoiceSession(Func<VoiceRun?> start, Func<bool> gameRunning, Action? close = null, VoiceRun? first = null) {
        this.start = start; this.gameRunning = gameRunning; this.close = close;
        if (first != null) Adopt(first);
        else StartProblem = new VoiceProblem(VoiceProblemKind.StartFailed, "Voice chat could not start.");
    }

    // Whether the window has anything to show: controls, or a problem.
    public bool Visible => gameRunning() && (Problem != null || Run is { Controls: true, Ended: false } || Run?.State == VoiceState.Left);
    public bool Controls => Run is { Controls: true, Ended: false };
    public VoiceState State => Run?.State ?? VoiceState.Stopped;
    public string Transport => Run?.Transport ?? "";
    public VoiceProblem? Problem => reinstalling ? null : Run?.Problem ?? StartProblem;
    public IReadOnlyList<VoiceSpeaker> Speaking => Run?.Speaking ?? [];
    public bool Busy => reinstalling;
    public VoiceRetry Retry => VoiceWire.RetryFor(Problem, Run is { Ended: false }, gameRunning());
    // After Leave voice: the voice app closed and can be started again.
    public bool CanJoin => Run is { Ended: true, State: VoiceState.Left } && gameRunning();

    private void Adopt(VoiceRun run) {
        var old = Run;
        Run = run;
        StartProblem = null;
        old?.Dispose();
        run.Arrived += () => Arrived?.Invoke();
        var sent = false;
        run.Changed += () => {
            if (!ReferenceEquals(Run, run)) return;
            // The choices go to a new run once, as soon as it says it takes them.
            if (!sent && run.Controls && !run.Ended) { sent = true; SendChoices(run); }
            Changed?.Invoke();
        };
        ChatStarted?.Invoke(run.Chat);
    }

    private void SendChoices(VoiceRun run) {
        if (run.Muted != Muted) run.SetMuted(Muted);
        if (run.Deafened != Deafened) run.SetDeafened(Deafened);
        if (run.Volume != Volume) run.SetVolume(Volume);
    }

    public void Pump() => Run?.Pump();

    public void SetMuted(bool on) { Muted = on; Run?.SetMuted(on); }
    public void SetDeafened(bool on) { Deafened = on; Run?.SetDeafened(on); }
    public void SetVolume(int percent) { Volume = Math.Clamp(percent, 0, VoiceWire.MaxVolume); Run?.SetVolume(Volume); }
    public bool Leave() => Run?.Leave() == true;

    // Starts the voice app again for the same game (Retry or Join voice).
    public bool Restart() {
        if (!gameRunning()) return false;
        var run = start();
        if (run == null) {
            Run?.Dispose();
            Run = null;
            StartProblem = new VoiceProblem(VoiceProblemKind.StartFailed, "Voice chat could not start.");
            Changed?.Invoke();
            return false;
        }
        Adopt(run);
        Changed?.Invoke();
        return true;
    }

    // Retry for the current problem. reinstall runs VoiceInstaller and
    // returns null on success or a line saying why it failed.
    public async Task<bool> RetryNow(Func<Task<string?>> reinstall) {
        switch (Retry) {
            case VoiceRetry.Ask:
                return Run?.AskAgain() == true;
            case VoiceRetry.Restart:
                return Restart();
            case VoiceRetry.Reinstall:
                reinstalling = true;
                Changed?.Invoke();
                string? failed;
                try { failed = await reinstall(); }
                finally { reinstalling = false; }
                if (failed != null) {
                    StartProblem = new VoiceProblem(VoiceProblemKind.RuntimeMissing, "Voice chat could not be reinstalled: " + failed);
                    Run?.Dispose();
                    Run = null;
                    Changed?.Invoke();
                    return false;
                }
                return Restart();
            default:
                return false;
        }
    }

    public void Dispose() {
        Run?.Dispose();
        close?.Invoke();
    }
}
