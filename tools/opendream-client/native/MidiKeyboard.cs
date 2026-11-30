using System.Collections.Concurrent;
using System.Diagnostics;
using System.Globalization;
using System.Net;
using System.Net.Sockets;
using System.Runtime.InteropServices;
using System.Security.Cryptography;
using System.Text;
using System.Text.RegularExpressions;

namespace Civ13.Launcher;

// MIDI keyboards (code/game/objects/items/devices/instrument_midi.dm).
// BYOND 516's built-in browser refuses Web MIDI, so the launcher reads the
// keyboard itself. When this computer has a MIDI input, each join gets a fresh
// random key: it goes to the game in the join link and to a helper copy of the
// launcher (--midi) on stdin, and nowhere else. The helper opens every MIDI
// input (a real keyboard, or VMPK through a virtual cable such as loopMIDI),
// and sends each note or chord to that world as a topic carrying only a hash
// of the key. It closes with the game. A missing or failing keyboard never
// stops the game from joining.
public static class MidiKeyboard {
    public const string Option = "--midi";
    public const int MaxNotes = 10; // per topic, the same as a chord in the game
    public static readonly TimeSpan ChordWindow = TimeSpan.FromMilliseconds(12);
    private static readonly Regex KeyShape = new("^[A-Za-z0-9_-]{32,64}$", RegexOptions.CultureInvariant);

    public static bool ValidKey(string? key) => key != null && KeyShape.IsMatch(key);

    // 32 random bytes, base64url without padding: 43 characters.
    public static string NewKey() =>
        Convert.ToBase64String(RandomNumberGenerator.GetBytes(32)).TrimEnd('=').Replace('+', '-').Replace('/', '_');

    // What the world matches a note topic against: sha1 of a label and the key.
    public static string PollId(string key) {
        if (!ValidKey(key)) throw new IOException("MIDI key is malformed.");
        return Convert.ToHexString(SHA1.HashData(Encoding.ASCII.GetBytes("civ13-midi:" + key))).ToLowerInvariant();
    }

    // "?civ13_midi=<id>&n=60,64,67" for up to MaxNotes note numbers 0-127.
    public static string Topic(string pollId, IReadOnlyList<int> notes) {
        if (pollId.Length != 40 || pollId.Any(c => !Uri.IsHexDigit(c) || char.IsUpper(c))) throw new IOException("MIDI poll id is malformed.");
        if (notes.Count is 0 or > MaxNotes || notes.Any(n => n is < 0 or > 127)) throw new IOException("MIDI notes are out of range.");
        return "?civ13_midi=" + pollId + "&n=" + string.Join(",", notes.Select(n => n.ToString(CultureInfo.InvariantCulture)));
    }

    // A BYOND world topic request frame for one query.
    public static byte[] Packet(string query) {
        var text = Encoding.ASCII.GetBytes(query + "\0");
        var request = new byte[9 + text.Length];
        request[1] = 0x83;
        var length = text.Length + 5;
        request[2] = (byte)(length >> 8); request[3] = (byte)length;
        text.CopyTo(request, 9);
        return request;
    }

    // The note number of a short MIDI message when it is a note-on with a
    // velocity above zero, else -1. Status in the low byte, then two data bytes.
    public static int NoteOn(uint message) {
        var status = message & 0xF0;
        var note = (int)((message >> 8) & 0x7F);
        var velocity = (message >> 16) & 0x7F;
        return status == 0x90 && velocity > 0 ? note : -1;
    }

    // Number of MIDI inputs on this computer (0 when none, or not Windows).
    public static int InputCount() {
        if (!OperatingSystem.IsWindows()) return 0;
        try { return (int)Native.midiInGetNumDevs(); } catch (Exception e) when (e is DllNotFoundException or EntryPointNotFoundException) { return 0; }
    }

    // The helper for a game just started: this launcher again, with the same
    // verified address and port, watching that Dream Seeker. The key goes on stdin.
    public static ProcessStartInfo HelperStart(VerifiedGameServer verified, string launcherExe, int gamePid) {
        var server = verified.Status;
        server.Target.Validate();
        var address = verified.Endpoint.Validate(server.Host);
        var start = new ProcessStartInfo(launcherExe) {
            UseShellExecute = false, CreateNoWindow = true, RedirectStandardInput = true,
            WorkingDirectory = Path.GetDirectoryName(launcherExe)!
        };
        foreach (var arg in new[] { Option, "--host", address.ToString(), "--port", server.Port.ToString(CultureInfo.InvariantCulture),
            "--watch-pid", gamePid.ToString(CultureInfo.InvariantCulture) })
            start.ArgumentList.Add(arg);
        return start;
    }

    // Starts the helper for a game that just started. Returns null, with a
    // note on output, when it cannot start; the game keeps running.
    public static Process? Start(VerifiedGameServer verified, Process game, string key, TextWriter output) {
        try {
            var exe = Environment.ProcessPath ?? throw new IOException("Launcher path unavailable.");
            var helper = Process.Start(HelperStart(verified, exe, game.Id)) ?? throw new IOException("The MIDI helper did not start.");
            helper.StandardInput.WriteLine(key);
            helper.StandardInput.Close();
            output.WriteLine("MIDI keyboard on: hold an instrument, or stand at a piano, and play.");
            return helper;
        } catch (Exception e) when (e is IOException or System.ComponentModel.Win32Exception or InvalidOperationException) {
            output.WriteLine("MIDI keyboard unavailable: " + e.Message + " The game is unaffected.");
            return null;
        }
    }

    // --midi --host <IPv4> --port <n> --watch-pid <pid>, with the key on stdin.
    public static int Run(string[] args, TextReader input) {
        if (args.Length != 7 || args[0] != Option || args[1] != "--host" || args[3] != "--port" || args[5] != "--watch-pid" ||
            !IPAddress.TryParse(args[2], out var address) || !Connection.IsPublicIPv4(address) && !IPAddress.IsLoopback(address) ||
            !int.TryParse(args[4], NumberStyles.None, CultureInfo.InvariantCulture, out var port) || port is < 1 or > 65535 ||
            !int.TryParse(args[6], NumberStyles.None, CultureInfo.InvariantCulture, out var pid))
            throw new ArgumentException("Usage: --midi --host <IPv4> --port <port> --watch-pid <pid>, with the key on stdin.");
        var key = input.ReadLine();
        if (!ValidKey(key)) throw new IOException("MIDI key is malformed.");
        if (!OperatingSystem.IsWindows()) return 0;
        using var game = Process.GetProcessById(pid);
        using var reader = new Reader();
        if (reader.Open() == 0) return 0;
        var sender = new Sender(address, port, PollId(key!));
        while (!game.HasExited) {
            var chord = reader.Next(TimeSpan.FromSeconds(1));
            if (chord.Count == 0) continue;
            if (!sender.Send(chord)) break; // the world no longer knows this key
        }
        return 0;
    }

    // Sends notes, one topic per chord, and stops once the world keeps
    // answering that it does not know the key (the player left that world).
    private sealed class Sender(IPAddress address, int port, string pollId) {
        private int unknown;

        public bool Send(IReadOnlyList<int> notes) {
            try {
                var answer = Exchange(Packet(Topic(pollId, notes)));
                unknown = answer == "-1" ? unknown + 1 : 0;
            } catch (Exception e) when (e is IOException or SocketException or OperationCanceledException) {
                // A dropped note is not worth a retry: it would sound late.
            }
            return unknown < 20;
        }

        private string Exchange(byte[] request) {
            using var cancel = new CancellationTokenSource(TimeSpan.FromSeconds(2));
            using var client = new TcpClient(AddressFamily.InterNetwork) { NoDelay = true };
            client.ConnectAsync(address, port, cancel.Token).AsTask().GetAwaiter().GetResult();
            using var stream = client.GetStream();
            stream.WriteAsync(request, cancel.Token).AsTask().GetAwaiter().GetResult();
            var packet = ByondStatus.ReadResponse(stream, cancel.Token).GetAwaiter().GetResult().Span;
            // Text answers are type 0x06, null-terminated.
            return packet.Length > 6 && packet[4] == 0x06 ? Encoding.ASCII.GetString(packet[5..^1]) : "";
        }
    }

    // Every MIDI input on this computer, opened with a callback that queues
    // note-on numbers. Next() gathers the notes of one chord.
    private sealed class Reader : IDisposable {
        private readonly BlockingCollection<int> notes = new(256);
        private readonly List<IntPtr> handles = [];
        private readonly Native.MidiInProc callback;

        public Reader() { callback = OnMessage; }

        public int Open() {
            var count = Native.midiInGetNumDevs();
            for (uint id = 0; id < count; id++) {
                if (Native.midiInOpen(out var handle, id, callback, IntPtr.Zero, Native.CallbackFunction) != 0) continue;
                if (Native.midiInStart(handle) != 0) { Native.midiInClose(handle); continue; }
                handles.Add(handle);
            }
            return handles.Count;
        }

        private void OnMessage(IntPtr handle, uint message, IntPtr instance, IntPtr param1, IntPtr param2) {
            if (message != Native.MimData) return;
            var note = NoteOn((uint)param1.ToInt64());
            if (note >= 0) notes.TryAdd(note);
        }

        public List<int> Next(TimeSpan wait) {
            var chord = new List<int>();
            if (!notes.TryTake(out var first, wait)) return chord;
            chord.Add(first);
            var until = Stopwatch.GetTimestamp() + (long)(ChordWindow.TotalSeconds * Stopwatch.Frequency);
            while (chord.Count < MaxNotes) {
                var left = until - Stopwatch.GetTimestamp();
                if (left <= 0 || !notes.TryTake(out var more, TimeSpan.FromSeconds((double)left / Stopwatch.Frequency))) break;
                chord.Add(more);
            }
            return chord;
        }

        public void Dispose() {
            foreach (var handle in handles) {
                Native.midiInStop(handle);
                Native.midiInReset(handle);
                Native.midiInClose(handle);
            }
            handles.Clear();
            GC.KeepAlive(callback);
        }
    }

    private static class Native {
        public const uint CallbackFunction = 0x00030000;
        public const uint MimData = 0x3C3;
        public delegate void MidiInProc(IntPtr handle, uint message, IntPtr instance, IntPtr param1, IntPtr param2);
        [DllImport("winmm.dll")] public static extern uint midiInGetNumDevs();
        [DllImport("winmm.dll")] public static extern uint midiInOpen(out IntPtr handle, uint deviceId, MidiInProc callback, IntPtr instance, uint flags);
        [DllImport("winmm.dll")] public static extern uint midiInStart(IntPtr handle);
        [DllImport("winmm.dll")] public static extern uint midiInStop(IntPtr handle);
        [DllImport("winmm.dll")] public static extern uint midiInReset(IntPtr handle);
        [DllImport("winmm.dll")] public static extern uint midiInClose(IntPtr handle);
    }
}
