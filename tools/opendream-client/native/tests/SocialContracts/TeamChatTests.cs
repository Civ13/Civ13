using System.Diagnostics;
using System.Text;
using Civ13.Launcher;

// Team chat through the voice app: the stdout/stdin protocol the launcher
// reads (companion/voice/team_chat.hpp writes it), the session the window
// shows, the voice\civ13-voice.json declaration, and one real child process
// standing in for the voice app. No Discord, no network.
internal static class TeamChatTests {
    private static int assertions;
    private static void Check(bool value, string message) { assertions++; if (!value) throw new Exception(message); }
    private static string B64(string text) => Convert.ToBase64String(Encoding.UTF8.GetBytes(text));

    public static int Run() {
        assertions = 0;
        Wire();
        Session();
        Manifest();
        if (OperatingSystem.IsWindows()) ChildProcess();
        return assertions;
    }

    private static void Wire() {
        Check(TeamChatWire.Parse("C13V 1 hello") is TeamChatHello, "hello");
        Check(TeamChatWire.Parse("C13V 1 team -") is TeamChatTeam { Team: null }, "no team");
        Check(TeamChatWire.Parse("C13V 1 team " + B64("GERMAN")) is TeamChatTeam { Team: "GERMAN" }, "a team");
        Check(TeamChatWire.Parse("C13V 1 sent 12 1") is TeamChatSent { Request: 12, Ok: true }, "sent ok");
        Check(TeamChatWire.Parse("C13V 1 sent 12 0") is TeamChatSent { Request: 12, Ok: false }, "sent failed");
        var line = TeamChatWire.Parse("C13V 1 line 3 1700000000000 " + B64("Hans") + " " + B64("Hold the line ✓")) as TeamChatLine;
        Check(line != null && line.Line.Name == "Hans" && line.Line.Text == "Hold the line ✓" && line.Line.Own && line.Line.FromGame &&
              !line.Line.Shortened && line.Line.Sent == DateTimeOffset.FromUnixTimeMilliseconds(1700000000000), "a line with its flags and time");
        Check((TeamChatWire.Parse("C13V 1 line 4 1 " + B64("A") + " " + B64("x")) as TeamChatLine)?.Line.Shortened == true, "a shortened line");
        Check((TeamChatWire.Parse("C13V 1 line 0 1 " + B64("A") + " " + B64("a\nb")) as TeamChatLine)?.Line.Text == "a b", "control characters never reach the window");
        foreach (var bad in new[] {
            "Voice connected.", "Joined team radio.", "C13V 2 hello", "C13V 1 hello extra", "C13V 1 team", "C13V 1 team !!!!",
            "C13V 1 team " + B64("   "), "C13V 1 sent 0 1", "C13V 1 sent x 1", "C13V 1 sent 1 2", "C13V 1 line 8 1 " + B64("A") + " " + B64("x"),
            "C13V 1 line 0 -1 " + B64("A") + " " + B64("x"), "C13V 1 line 0 1 " + B64("") + " " + B64("x"),
            "C13V 1 line 0 1 " + Convert.ToBase64String([0xff, 0xfe]) + " " + B64("x"), "C13V 1 line 0 1 QQ== " + new string('A', 20000), "", null
        })
            Check(TeamChatWire.Parse(bad) == null, "rejected: " + (bad == null ? "null" : bad.Length > 40 ? bad[..40] : bad));

        Check(TeamChatWire.ValidText("on my way"), "plain text");
        Check(TeamChatWire.ValidText(new string('a', 1024)) && !TeamChatWire.ValidText(new string('a', 1025)), "1024 characters at most");
        Check(TeamChatWire.ValidText(string.Concat(Enumerable.Repeat("\U0001F3B2", 1024))), "the limit counts characters, not UTF-16 units");
        Check(!TeamChatWire.ValidText("") && !TeamChatWire.ValidText("   ") && !TeamChatWire.ValidText(null), "empty and blank");
        Check(!TeamChatWire.ValidText("a\nb") && !TeamChatWire.ValidText("a\tb") && !TeamChatWire.ValidText("bad \ud800"), "control characters and lone surrogates");
        Check(TeamChatWire.SendCommand(7, "hi ✓") == "send 7 " + B64("hi ✓"), "send command");
    }

    private static void Session() {
        var written = new List<string>();
        var accept = true;
        var chat = new TeamChatSession(command => { if (accept) written.Add(command); return accept; });
        var changes = 0; var failed = new List<string>(); var arrived = 0;
        chat.Changed += () => changes++;
        chat.SendFailed += failed.Add;
        chat.Arrived += () => arrived++;

        chat.Receive("C13V 1 hello");
        chat.Receive("Voice connected.");
        Check(arrived == 1, "status lines are dropped without waking the window");
        chat.Pump();
        Check(chat.Supported && chat.Team == null && changes == 1, "hello, no team yet");
        Check(!chat.Send("hi") && written.Count == 0, "no sends without a team");

        chat.Receive("C13V 1 line 0 1 " + B64("A") + " " + B64("before a team"));
        chat.Receive("C13V 1 team " + B64("GERMAN"));
        chat.Receive("C13V 1 line 2 2 " + B64("Hans") + " " + B64("from the game"));
        chat.Pump();
        Check(chat.Team == "GERMAN" && chat.Lines.Count == 1 && chat.Lines[0].FromGame && chat.Unread == 1, "team lines are kept and counted");

        Check(chat.Send("on my way") && written[^1] == TeamChatWire.SendCommand(1, "on my way"), "a send is numbered and written");
        chat.Receive("C13V 1 line 1 3 " + B64("Me") + " " + B64("on my way"));
        chat.Receive("C13V 1 sent 1 1");
        chat.Pump();
        Check(chat.Lines.Count == 2 && chat.Lines[1].Own && chat.Unread == 1 && failed.Count == 0, "your own echo is not unread");

        Check(chat.Send("lost"), "second send");
        chat.Receive("C13V 1 sent 2 0");
        chat.Pump();
        Check(failed.SequenceEqual(["lost"]), "a refused send gives its text back");
        chat.Receive("C13V 1 sent 99 0");
        chat.Pump();
        Check(failed.Count == 1, "an unknown request is ignored");

        Check(!chat.Send(new string('a', 1025)) && !chat.Send("a\nb"), "invalid lines are not written");
        for (var i = 0; i < TeamChatSession.MaxPending; i++) Check(chat.Send("x" + i), "waiting send " + i);
        Check(!chat.Send("one too many"), "at most four sends wait");
        foreach (var r in new ulong[] { 3, 4, 5, 6 }) chat.Receive($"C13V 1 sent {r} 1");
        chat.Pump();
        accept = false;
        Check(!chat.Send("pipe closed"), "a closed pipe refuses the send");
        accept = true;

        chat.MarkRead();
        Check(chat.Unread == 0, "read");
        for (var i = 0; i < TeamChatSession.MaxLines + 10; i++) chat.Receive($"C13V 1 line 0 {i} {B64("A")} {B64("n" + i)}");
        chat.Pump();
        Check(chat.Lines.Count == TeamChatSession.MaxLines && chat.Lines[^1].Text == "n" + (TeamChatSession.MaxLines + 9), "200 lines at most, newest kept");

        chat.Receive("C13V 1 team -");
        chat.Pump();
        Check(chat.Team == null && chat.Lines.Count == TeamChatSession.MaxLines && !chat.Send("x"), "leaving the team stops sends");
        chat.Receive("C13V 1 line 0 9 " + B64("A") + " " + B64("late"));
        chat.Pump();
        Check(chat.Lines[^1].Text != "late", "no lines are taken without a team");
        chat.Receive("C13V 1 team " + B64("GERMAN"));
        chat.Pump();
        Check(chat.Lines.Count == TeamChatSession.MaxLines, "rejoining the same team keeps its lines");
        chat.Receive("C13V 1 team " + B64("BRITISH"));
        chat.Pump();
        Check(chat.Team == "BRITISH" && chat.Lines.Count == 0 && chat.Unread == 0, "another team's lines never carry over");

        Check(chat.Send("bye"), "send before the end");
        chat.Receive(null);
        chat.Pump();
        Check(chat.Ended && chat.Team == null && failed[^1] == "bye" && !chat.Send("x"), "the voice app closing ends the session and returns waiting lines");
    }

    private static void Manifest() {
        var dir = Path.Combine(Path.GetTempPath(), "civ13-teamchat-" + Guid.NewGuid().ToString("N"));
        Directory.CreateDirectory(dir);
        try {
            var exe = Path.Combine(dir, VoiceChat.Executable);
            var manifest = Path.Combine(dir, VoiceChat.Manifest);
            Check(!VoiceChat.DeclaresTeamChat(exe), "no manifest, no team chat (older voice apps start as before)");
            foreach (var (json, want) in new[] {
                ("{\"schema\":1,\"team_chat\":1}", true), ("{\"schema\":1,\"team_chat\":2}", true), ("{\"schema\":1}", false),
                ("{\"schema\":2,\"team_chat\":1}", false), ("{\"schema\":1,\"team_chat\":\"1\"}", false), ("{\"schema\":1,\"team_chat\":0}", false),
                ("[1]", false), ("not json", false)
            }) {
                File.WriteAllText(manifest, json);
                Check(VoiceChat.DeclaresTeamChat(exe) == want, "manifest " + json);
            }
            File.WriteAllText(manifest, "{\"schema\":1,\"team_chat\":1," + new string(' ', 5000) + "}");
            Check(!VoiceChat.DeclaresTeamChat(exe), "an oversized manifest is ignored");
        } finally {
            Directory.Delete(dir, true);
        }
    }

    // A real child process speaking the protocol, as civ13-voice.exe does:
    // status lines mixed in, then the end of its output.
    private static void ChildProcess() {
        var team = B64("GERMAN");
        var text = B64("hi");
        var start = new ProcessStartInfo(Path.Combine(Environment.SystemDirectory, "cmd.exe")) {
            UseShellExecute = false, CreateNoWindow = true, RedirectStandardInput = true, RedirectStandardOutput = true,
            StandardOutputEncoding = Encoding.ASCII
        };
        foreach (var arg in new[] { "/d", "/c", $"echo C13V 1 hello& echo Voice connected.& echo C13V 1 team {team}& echo C13V 1 line 0 5 {text} {text}& set /p line=& echo C13V 1 sent 1 1" })
            start.ArgumentList.Add(arg);
        var process = Process.Start(start)!;
        var chat = TeamChatSession.Attach(process);
        using var arrived = new SemaphoreSlim(0);
        chat.Arrived += () => arrived.Release();
        var deadline = DateTime.UtcNow.AddSeconds(15);
        while (chat.Team == null && DateTime.UtcNow < deadline) { arrived.Wait(200); chat.Pump(); }
        Check(chat.Supported && chat.Team == "GERMAN", "the child's hello and team arrive through stdout");
        while (chat.Lines.Count == 0 && DateTime.UtcNow < deadline) { arrived.Wait(200); chat.Pump(); }
        Check(chat.Lines.Count == 1 && chat.Lines[0].Text == "hi", "a line arrives; the status line is skipped");
        Check(chat.Send("hello team"), "a send goes to the child's stdin");
        while (!chat.Ended && DateTime.UtcNow < deadline) { arrived.Wait(200); chat.Pump(); }
        Check(chat.Ended, "the child's exit ends the session");
        chat.Dispose();
    }
}
