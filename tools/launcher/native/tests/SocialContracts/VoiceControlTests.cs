using System.Text;
using Civ13.Launcher;

// Voice controls and voice-app errors: the --chat 2 lines the launcher reads
// (companion/voice/voice_controls.hpp writes them), one run of the voice app,
// one game's voice session with Retry, older voice apps, and the
// civ13-voice.json level. No process, Discord or network: runs are fed lines
// and exit codes by hand, and "starting" the voice app is a fake.
internal static class VoiceControlTests {
    private static int assertions;
    private static void Check(bool value, string message) { assertions++; if (!value) throw new Exception(message); }
    private static string B64(string text) => Convert.ToBase64String(Encoding.UTF8.GetBytes(text));

    public static int Run() {
        assertions = 0;
        Wire();
        Problems();
        RunLines();
        OlderVoiceApp();
        Session();
        Levels();
        return assertions;
    }

    private static void Wire() {
        Check(VoiceWire.Parse("C13V 2 voice waiting") is VoiceStateEvent { State: VoiceState.Waiting }, "waiting");
        Check(VoiceWire.Parse("C13V 2 voice connecting") is VoiceStateEvent { State: VoiceState.Connecting }, "connecting");
        Check(VoiceWire.Parse("C13V 2 voice connected") is VoiceStateEvent { State: VoiceState.Connected }, "connected");
        Check(VoiceWire.Parse("C13V 2 voice disconnected") is VoiceStateEvent { State: VoiceState.Disconnected }, "disconnected");
        Check(VoiceWire.Parse("C13V 2 voice left") is VoiceStateEvent { State: VoiceState.Left }, "left");
        Check(VoiceWire.Parse("C13V 2 settings 1 0 150") is VoiceSettingsEvent { Muted: true, Deafened: false, Volume: 150 }, "settings");
        Check(VoiceWire.Parse("C13V 2 speaking 0 r 1 " + B64("Val")) is VoiceSpeakingEvent { Id: 0, Team: false, On: true, Name: "Val" }, "you talking in region voice");
        Check(VoiceWire.Parse("C13V 2 speaking 4 t 0 " + B64("Hans")) is VoiceSpeakingEvent { Id: 4, Team: true, On: false, Name: "Hans" }, "team radio speaker stopped");
        Check((VoiceWire.Parse("C13V 2 speaking 1 r 1 " + B64("a\nb")) as VoiceSpeakingEvent)?.Name == "a b", "names lose control characters");
        Check(VoiceWire.Parse("C13V 2 error token_unreachable " + B64("no answer")) is VoiceErrorEvent { Code: "token_unreachable", Text: "no answer" }, "error line");
        Check(VoiceWire.Parse("C13V 2 transport rigmesh") is VoiceTransportEvent { Mode: "rigmesh" }, "transport rigmesh");
        Check(VoiceWire.Parse("C13V 2 transport hybrid") is VoiceTransportEvent { Mode: "hybrid" }, "transport hybrid");
        Check(VoiceWire.Parse("C13V 2 transport discord") is VoiceTransportEvent { Mode: "discord" }, "transport discord");
        Check(VoiceWire.Parse("C13V 2 transport invalid") == null, "unknown transport rejected");
        foreach (var bad in new[] {
            "Voice connected.", "C13V 1 voice connected", "C13V 2 voice", "C13V 2 voice dancing", "C13V 2 settings 2 0 100", "C13V 2 settings 1 0 201",
            "C13V 2 settings 1 0 -1", "C13V 2 settings 1 0", "C13V 2 speaking x r 1 " + B64("A"), "C13V 2 speaking 1 q 1 " + B64("A"),
            "C13V 2 speaking 1 r 2 " + B64("A"), "C13V 2 speaking 1 r 1 " + B64("  "), "C13V 2 speaking 1 r 1 !!!!", "C13V 2 error boom " + B64("x"),
            "C13V 2 error discord", "C13V 2 hello", "C13V 2 team -", "C13V 2 error discord " + new string('A', 4000), "", null
        })
            Check(VoiceWire.Parse(bad) == null, "rejected: " + (bad == null ? "null" : bad.Length > 40 ? bad[..40] : bad));
        Check(VoiceWire.MuteCommand(true) == "mute 1" && VoiceWire.MuteCommand(false) == "mute 0", "mute command");
        Check(VoiceWire.DeafenCommand(true) == "deafen 1", "deafen command");
        Check(VoiceWire.VolumeCommand(85) == "volume 85" && VoiceWire.VolumeCommand(500) == "volume 200" && VoiceWire.VolumeCommand(-5) == "volume 0", "volume command, clamped");
        Check(VoiceWire.LeaveCommand == "leave" && VoiceWire.RetryCommand == "retry", "leave and retry");
    }

    private static void Problems() {
        Check(VoiceWire.ExitProblem(8, false) is { Kind: VoiceProblemKind.RuntimeMissing } missing && missing.Text.StartsWith("Voice chat needs reinstalling"), "exit 8: reinstall");
        Check(VoiceWire.ExitProblem(0, true) == null, "Leave voice is not a problem");
        Check(VoiceWire.ExitProblem(0, false)?.Text == "Voice chat stopped.", "an unexpected clean exit");
        Check(VoiceWire.ExitProblem(7, false)?.Kind == VoiceProblemKind.GameGone, "exit 7: the game forgot the key");
        Check(VoiceWire.ExitProblem(2, false)?.Kind == VoiceProblemKind.StartFailed, "exit 2: could not start");
        Check(VoiceWire.ExitProblem(-1073741819, false)?.Text == "Voice chat stopped (exit code -1073741819).", "any other exit with its code");
        Check(VoiceWire.ExitProblem(null, false)?.Text == "Voice chat stopped.", "exit code unknown");
        Check(VoiceWire.Problem(new VoiceErrorEvent("token_unreachable", "no answer")).Text == "Voice chat could not reach Civ13's voice service.", "service unreachable text");
        Check(VoiceWire.Problem(new VoiceErrorEvent("token_refused", "HTTP 403")) is { Kind: VoiceProblemKind.ServiceRefused, Text: "Civ13's voice service did not give this game a voice sign-in (HTTP 403)." }, "service refused text");
        Check(VoiceWire.Problem(new VoiceErrorEvent("signin", "")).Text == "Discord did not accept the voice sign-in.", "sign-in text without a reason");
        Check(VoiceWire.Problem(new VoiceErrorEvent("discord", "ConnectionFailed")).Text == "Discord voice disconnected (ConnectionFailed).", "Discord text");
        Check(VoiceWire.Problem(new VoiceErrorEvent("discord", new string('x', 150))).Text.Length < 130, "long reasons are cut");

        var unreachable = new VoiceProblem(VoiceProblemKind.ServiceUnreachable, "x");
        var runtime = new VoiceProblem(VoiceProblemKind.RuntimeMissing, "x");
        var stopped = new VoiceProblem(VoiceProblemKind.Stopped, "x");
        var discord = new VoiceProblem(VoiceProblemKind.Discord, "x");
        Check(VoiceWire.RetryFor(null, true, true) == VoiceRetry.None, "no problem, no Retry");
        Check(VoiceWire.RetryFor(unreachable, true, true) == VoiceRetry.Ask, "a running voice app asks the service again");
        Check(VoiceWire.RetryFor(unreachable, false, true) == VoiceRetry.Restart, "a stopped one starts again");
        Check(VoiceWire.RetryFor(runtime, false, true) == VoiceRetry.Reinstall, "missing runtime: reinstall, then start");
        Check(VoiceWire.RetryFor(stopped, false, true) == VoiceRetry.Restart, "stopped: start again");
        Check(VoiceWire.RetryFor(discord, true, true) == VoiceRetry.Restart, "Discord trouble while running: start again");
        foreach (var p in new[] { unreachable, runtime, stopped, discord })
            Check(VoiceWire.RetryFor(p, false, false) == VoiceRetry.None, "no Retry once the game closed: " + p.Kind);
    }

    private static VoiceRun NewRun(List<string> written, int level = 2) => new(level, command => { written.Add(command); return true; });

    private static void RunLines() {
        var written = new List<string>();
        var run = NewRun(written);
        var changes = 0;
        run.Changed += () => changes++;
        Check(!run.SetMuted(true) && written.Count == 0, "nothing is sent before the hello");
        run.Receive("Voice connected."); // a status line
        run.Receive("C13V 2 hello");
        run.Receive("C13V 2 voice waiting");
        run.Receive("C13V 2 settings 0 0 100");
        run.Pump();
        Check(run.Controls && run.Chat.Supported && run.State == VoiceState.Waiting && changes == 1, "the version 2 hello turns on controls and team chat");
        Check(run.SetMuted(true) && run.SetDeafened(false) && run.SetVolume(140) && run.Leave() && run.AskAgain(), "commands go out");
        Check(written.SequenceEqual(["mute 1", "deafen 0", "volume 140", "leave", "retry"]), "command lines");

        run.Receive("C13V 2 error token_unreachable " + B64("no answer"));
        run.Pump();
        Check(run.Problem?.Kind == VoiceProblemKind.ServiceUnreachable, "the service problem shows");
        run.Receive("C13V 2 voice connecting");
        run.Receive("C13V 2 voice connected");
        run.Receive("C13V 2 settings 1 0 140");
        run.Receive("C13V 2 speaking 0 r 1 " + B64("Val"));
        run.Receive("C13V 2 speaking 3 t 1 " + B64("Hans"));
        run.Receive("C13V 2 speaking 2 r 1 " + B64("Fritz"));
        run.Receive("C13V 2 team " + B64("GERMAN"));
        run.Receive("C13V 2 line 0 1700000000000 " + B64("Hans") + " " + B64("on me"));
        run.Pump();
        Check(run.Problem == null && run.State == VoiceState.Connected, "getting through clears the service problem");
        Check(run.Muted && !run.Deafened && run.Volume == 140, "the voice app's settings");
        Check(run.Speaking.Select(s => s.Id + (s.Team ? "t" : "r") + s.Name).SequenceEqual(["0rVal", "2rFritz", "3tHans"]), "who is talking, in order");
        Check(run.Chat.Team == "GERMAN" && run.Chat.Lines.Count == 1 && run.Chat.Lines[0].Text == "on me", "team chat lines still reach team chat");
        run.Receive("C13V 2 speaking 3 t 0 " + B64("Hans"));
        run.Pump();
        Check(run.Speaking.Count == 2 && run.Speaking.All(s => s.Name != "Hans"), "a speaker stops");
        run.Receive("C13V 2 voice disconnected");
        run.Pump();
        Check(run.Speaking.Count == 0, "disconnecting clears who is talking");

        run.Receive("C13V 2 voice left");
        run.End(0);
        run.Pump();
        Check(run.Ended && run.State == VoiceState.Left && run.Problem == null && run.Chat.Ended, "Leave voice ends cleanly");
        Check(!run.SetMuted(false) && written.Count == 5, "nothing is sent after the end");

        var crashed = NewRun([]);
        crashed.Receive("C13V 2 hello");
        crashed.End(8);
        crashed.Pump();
        Check(crashed.Ended && crashed.State == VoiceState.Stopped && crashed.Problem?.Kind == VoiceProblemKind.RuntimeMissing && crashed.ExitCode == 8, "exit 8 shows as needs reinstalling");
    }

    private static void OlderVoiceApp() {
        // A level 1 voice app: team chat only, no controls, never sent a control command.
        var written = new List<string>();
        var run = NewRun(written, 1);
        run.Receive("C13V 1 hello");
        run.Receive("C13V 1 team " + B64("BRITISH"));
        run.Pump();
        Check(!run.Controls && run.Chat.Supported && run.Chat.Team == "BRITISH", "level 1: team chat without controls");
        Check(!run.SetMuted(true) && !run.Leave() && written.Count == 0, "level 1: no control command is written");
        // Even if a level 1 start somehow answered with version 2, it was not asked for controls.
        var odd = NewRun(written, 1);
        odd.Receive("C13V 2 hello");
        odd.Pump();
        Check(!odd.Controls, "controls need both the declaration and the hello");
        run.End(8);
        run.Pump();
        Check(run.Problem?.Kind == VoiceProblemKind.RuntimeMissing, "a level 1 app's exit code is still reported");
    }

    private static void Session() {
        var running = true;
        var starts = 0;
        var runs = new List<(VoiceRun Run, List<string> Written)>();
        VoiceRun? Start() {
            starts++;
            var written = new List<string>();
            var run = NewRun(written);
            runs.Add((run, written));
            return run;
        }
        var first = Start();
        var chats = new List<TeamChatSession>();
        var voice = new VoiceSession(Start, () => running, null, first);
        voice.ChatStarted += chats.Add;
        Check(voice.Run == first && starts == 1 && !voice.Visible, "nothing to show before the hello");
        first!.Receive("C13V 2 hello");
        first.Receive("C13V 2 voice waiting");
        first.Receive("C13V 2 settings 0 0 100");
        voice.Pump();
        Check(voice.Visible && voice.Controls && voice.State == VoiceState.Waiting, "the Voice link shows with controls");
        voice.SetMuted(true);
        voice.SetVolume(60);
        Check(runs[0].Written.SequenceEqual(["mute 1", "volume 60"]) && voice.Muted && voice.Volume == 60, "choices go to the voice app");

        // The voice app dies: Retry starts it again for the same game, and the choices follow.
        first.End(-1073741819);
        voice.Pump();
        Check(voice.Problem?.Text == "Voice chat stopped (exit code -1073741819)." && voice.Retry == VoiceRetry.Restart, "a crash offers Retry");
        Check(voice.RetryNow(() => Task.FromResult<string?>(null)).GetAwaiter().GetResult() && starts == 2 && voice.Run == runs[1].Run, "Retry starts the voice app again");
        Check(chats.Count == 1 && chats[0] == runs[1].Run.Chat, "the new run's team chat replaces the old one");
        Check(voice.Problem == null, "a fresh run has no problem yet");
        runs[1].Run.Receive("C13V 2 hello");
        runs[1].Run.Receive("C13V 2 settings 0 0 100");
        voice.Pump();
        Check(runs[1].Written.SequenceEqual(["mute 1", "volume 60"]), "the player's choices are sent again to the new run");

        // The service cannot be reached: Retry asks the running app again.
        runs[1].Run.Receive("C13V 2 error token_refused " + B64("HTTP 503"));
        voice.Pump();
        Check(voice.Retry == VoiceRetry.Ask && voice.RetryNow(() => throw new Exception("no reinstall")).GetAwaiter().GetResult(), "Retry asks again");
        Check(runs[1].Written[^1] == "retry" && starts == 2, "no restart for a service problem");

        // The runtime is missing: Retry reinstalls, then starts again.
        runs[1].Run.End(8);
        voice.Pump();
        Check(voice.Retry == VoiceRetry.Reinstall, "exit 8 offers reinstall");
        var reinstalled = 0;
        Check(voice.RetryNow(() => { reinstalled++; return Task.FromResult<string?>(null); }).GetAwaiter().GetResult() && reinstalled == 1 && starts == 3,
            "reinstall then start");
        runs[2].Run.End(8);
        voice.Pump();
        Check(!voice.RetryNow(() => Task.FromResult<string?>("offline")).GetAwaiter().GetResult() && starts == 3, "a failed reinstall does not start");
        Check(voice.Problem?.Text == "Voice chat could not be reinstalled: offline" && voice.Retry == VoiceRetry.Reinstall, "the failure shows with Retry");

        // Leave voice, then Join voice again for the same game.
        voice.Restart();
        var current = runs[^1];
        current.Run.Receive("C13V 2 hello");
        voice.Pump();
        Check(voice.Leave() && current.Written.Contains("leave"), "Leave voice");
        current.Run.Receive("C13V 2 voice left");
        current.Run.End(0);
        voice.Pump();
        Check(voice.CanJoin && voice.Problem == null && voice.Retry == VoiceRetry.None && voice.Visible, "after leaving, Join voice is offered");

        // The game closes: nothing to show or retry.
        running = false;
        Check(!voice.Visible && !voice.CanJoin && voice.Retry == VoiceRetry.None && !voice.Restart(), "a closed game has no voice");

        // A voice app that did not start at all.
        running = true;
        var failing = new VoiceSession(() => null, () => running, null, null);
        Check(failing.Problem?.Kind == VoiceProblemKind.StartFailed && failing.Retry == VoiceRetry.Restart && failing.Visible, "a failed start offers Retry");
        Check(!failing.RetryNow(() => Task.FromResult<string?>(null)).GetAwaiter().GetResult() && failing.Problem != null, "and keeps the problem if it fails again");
        var disposed = false;
        new VoiceSession(() => null, () => running, () => disposed = true, null).Dispose();
        Check(disposed, "the session releases its game handle");
    }

    private static void Levels() {
        var dir = Path.Combine(Path.GetTempPath(), "civ13-voicectl-" + Guid.NewGuid().ToString("N"));
        Directory.CreateDirectory(dir);
        try {
            var exe = Path.Combine(dir, VoiceChat.Executable);
            var manifest = Path.Combine(dir, VoiceChat.Manifest);
            Check(VoiceChat.DeclaredLevel(exe) == 0, "no manifest: level 0, started as before");
            foreach (var (json, want) in new[] {
                ("{\"schema\":1,\"team_chat\":1}", 1), ("{\"schema\":1,\"team_chat\":2}", 2), ("{\"schema\":1,\"team_chat\":7}", 2),
                ("{\"schema\":1,\"team_chat\":0}", 0), ("{\"schema\":2,\"team_chat\":2}", 0), ("{\"schema\":1,\"team_chat\":\"2\"}", 0), ("not json", 0)
            }) {
                File.WriteAllText(manifest, json);
                Check(VoiceChat.DeclaredLevel(exe) == want, "level of " + json);
                Check(VoiceChat.DeclaresTeamChat(exe) == want >= 1, "team chat of " + json);
            }
        } finally {
            Directory.Delete(dir, true);
        }
    }
}
