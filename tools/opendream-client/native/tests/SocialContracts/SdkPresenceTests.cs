using System.Buffers.Binary;
using System.Text;
using Civ13.Launcher;
using Civ13.Launcher.Social;

// PublishJoin/Join wire additions, the transport's join handling and the
// SdkPresence route (companion first, RPC-pipe fallback) over in-memory
// channels and a fake process factory. No process, pipe or SDK opens.
internal static class SdkPresenceTests {
    private static int assertions;
    private static void Check(bool value, string message) { assertions++; if (!value) throw new Exception(message); }
    private static void Refused(Action action) {
        assertions++;
        try { action(); } catch (Exception e) when (e is ArgumentException or FormatException) { return; }
        throw new Exception("Invalid companion input was accepted.");
    }
    private sealed class Clock : TimeProvider {
        internal long Milliseconds = 0;
        public override long TimestampFrequency => 1000;
        public override long GetTimestamp() => Milliseconds;
        public override DateTimeOffset GetUtcNow() => DateTimeOffset.UnixEpoch.AddMilliseconds(Milliseconds);
    }
    // Synthetic peer: answers Hello with Ready and every publication with the
    // configured result; Join frames are queued by the test.
    private sealed class Channel : ICompanionPresenceChannel {
        internal readonly Queue<byte> Incoming = new();
        internal readonly List<CompanionFrame> Sent = [];
        internal bool Open = true;
        internal byte Answer;
        public bool IsOpen => Open;
        public bool TryWrite(ReadOnlySpan<byte> bytes) {
            if (!Open) return false;
            var h = CompanionWire.Header(bytes);
            var frame = new CompanionFrame(h.Op, h.Id, bytes[20..].ToArray());
            Sent.Add(frame);
            if (frame.Op == CompanionOp.Hello) Reply(CompanionOp.Ready, frame.Id, frame.Payload);
            if (frame.Op is CompanionOp.Publish or CompanionOp.PublishJoin) Reply(CompanionOp.Result, frame.Id, [Answer]);
            return true;
        }
        public int Read(Span<byte> destination) {
            var count = Math.Min(destination.Length, Incoming.Count);
            for (var i = 0; i < count; i++) destination[i] = Incoming.Dequeue();
            return count;
        }
        internal void Reply(CompanionOp op, ulong id, byte[] payload) {
            foreach (var value in CompanionWire.Encode(op, id, payload)) Incoming.Enqueue(value);
        }
        internal void Join(ulong id, string secret) => Reply(CompanionOp.Join, id, [CompanionWire.JoinVersion, .. Encoding.ASCII.GetBytes(secret)]);
        public void Dispose() => Open = false;
    }
    private sealed class Lease(Guid session, Channel channel) : ICompanionProcessLease {
        internal bool Stopped;
        public Guid Session => session;
        public int WireVersion => 1;
        public ICompanionPresenceChannel Channel => channel;
        public bool HasExited => Stopped;
        public bool ResourcesSettled => Stopped;
        public void RequestStop() { Stopped = true; channel.Open = false; }
        public void RequestTermination() => Stopped = true;
        public void Dispose() { }
    }
    private sealed class Factory(Channel channel, bool fail = false) : ICompanionProcessFactory {
        internal Lease? Started;
        public Task<ICompanionProcessLease> StartAsync(CompanionLaunchTicket ticket, CancellationToken cancellation) {
            if (fail) return Task.FromException<ICompanionProcessLease>(new IOException("offline start refused"));
            Started = new Lease(ticket.Session, channel);
            return Task.FromResult<ICompanionProcessLease>(Started);
        }
    }
    private sealed class Pipe : ILauncherPresence {
        internal readonly List<string> Calls = [];
        public void Browsing() => Calls.Add("browsing");
        public void Playing(GameServer server, DateTimeOffset since) => Calls.Add("playing " + server.Name);
        public void Clear() => Calls.Add("clear");
        public void Dispose() => Calls.Add("dispose");
    }
    private static CompanionProfile Profile() => new(new("Civ13.com", 1714), "1562126764849897544");
    private static GameServer Server(string provider = "ValZarGaming", int port = 1714, int players = 12) =>
        new(new(provider, port), players, "NOMADS_GAIA", "Nomads", "", "abc-1234", null, DateTimeOffset.UnixEpoch);
    private static PresenceParty Party() => new("civ13-vzg-1714", JoinIntent.SecretFor(new("ValZarGaming", 1714))!, 12, 100);

    private static void Secrets() {
        foreach (var provider in new[] { "Civ13.com", "ValZarGaming" })
            foreach (var port in new[] { 1714, 1715 }) {
                var target = new GameTarget(provider, port);
                var secret = JoinIntent.SecretFor(target)!;
                Check(JoinIntent.Parse(Encoding.ASCII.GetBytes(secret)).Target == target, "Join secret did not round-trip to its server.");
                Check(CompanionWire.Ascii(secret, CompanionWire.MaxJoinSecret), "Join secret exceeds wire bounds.");
                Check(!secret.Contains(ServerCatalog.Host(provider), StringComparison.OrdinalIgnoreCase), "Join secret carried an address.");
            }
        Check(JoinIntent.SecretFor(new("Civ13.com", 1716)) == null, "Uncatalogued server became joinable.");
    }

    private static void Wire() {
        var bytes = CompanionWire.Presence(new("Playing Civ13", "NOMADS_GAIA on civ13.com", Party()));
        Check(bytes[0] == 1 && bytes[1] == 13 && bytes[2] == 24 && bytes[3] == 14 && bytes[4] == Party().JoinSecret.Length, "PublishJoin lengths changed.");
        Check(BinaryPrimitives.ReadUInt16LittleEndian(bytes.AsSpan(5)) == 12 && BinaryPrimitives.ReadUInt16LittleEndian(bytes.AsSpan(7)) == 100, "Party size layout changed.");
        Check(Encoding.ASCII.GetString(bytes, 9 + 13 + 24, 14) == "civ13-vzg-1714", "Party id misplaced.");
        Check(Encoding.ASCII.GetString(bytes, bytes.Length - Party().JoinSecret.Length, Party().JoinSecret.Length) == Party().JoinSecret, "Join secret misplaced.");
        Check(CompanionWire.Presence(new("D", "S")).Length == 4, "Plain Publish layout changed.");
        foreach (var party in new[] {
            Party() with { Size = 100 }, Party() with { Size = 0 }, Party() with { Max = 1001, Size = 1 },
            Party() with { Id = "" }, Party() with { Id = new string('p', 33) }, Party() with { Id = "café" },
            Party() with { JoinSecret = new string('j', 65) }, Party() with { JoinSecret = "line\nfeed" } })
            Refused(() => CompanionWire.Presence(new("D", "S", party)));
        Refused(() => CompanionWire.Presence(new(new string('d', 96), new string('s', 96), Party() with { Id = new string('p', 32), JoinSecret = new string('j', 64) })));
    }

    private static CompanionPresenceTransport Negotiated(Channel channel, Clock clock, LauncherPresence presence, out List<PresenceTransportResult> results) {
        var transport = new CompanionPresenceTransport(Profile(), channel, clock); var settled = new List<PresenceTransportResult>();
        transport.Publish(presence, settled.Add);
        for (var i = 0; i < 10 && settled.Count == 0; i++) transport.RunCallbacks();
        results = settled;
        return transport;
    }

    private static void Transport() {
        var channel = new Channel(); var clock = new Clock();
        var transport = Negotiated(channel, clock, new("Playing Civ13", "NOMADS_GAIA on civ13.com", Party()), out var results);
        Check(results.SequenceEqual([PresenceTransportResult.Accepted]), "Joinable publication did not settle accepted.");
        Check(channel.Sent.Count(f => f.Op == CompanionOp.PublishJoin) == 1 && !channel.Sent.Any(f => f.Op == CompanionOp.Publish), "Party did not select PublishJoin.");
        Check(!transport.TryTakeJoin(out _), "A join appeared from nowhere.");
        channel.Join(1, "first"); channel.Join(2, "latest");
        transport.RunCallbacks(); transport.RunCallbacks();
        Check(transport.TryTakeJoin(out var secret) && Encoding.ASCII.GetString(secret) == "latest", "Latest join secret was not kept.");
        Check(!transport.TryTakeJoin(out _), "A join secret was delivered twice.");
        // Join IDs must increase; a replay closes the session.
        channel.Join(2, "replayed"); transport.RunCallbacks();
        Check(!channel.Open && !transport.TryTakeJoin(out _), "Replayed join ID was accepted.");

        foreach (var payload in new byte[][] { [], [1], [2, (byte)'x'], [1, 0x01], [1, .. Encoding.ASCII.GetBytes(new string('j', 65))] }) {
            var bad = new Channel(); var badTransport = Negotiated(bad, clock, new("D", "S"), out _);
            bad.Reply(CompanionOp.Join, 1, payload); badTransport.RunCallbacks();
            Check(!bad.Open && !badTransport.TryTakeJoin(out _), "Malformed join frame was accepted.");
        }
        // Before negotiation the peer cannot hand over a join.
        var early = new Channel(); var earlyTransport = new CompanionPresenceTransport(Profile(), early, clock);
        earlyTransport.Publish(new("D", "S"), _ => { });
        early.Incoming.Clear(); early.Join(1, "early"); earlyTransport.RunCallbacks();
        Check(!early.Open, "Join before Ready was accepted.");
    }

    private static void Route() {
        // Companion route: Browsing, then Playing with a party, then a Join.
        var clock = new Clock(); var channel = new Channel(); var factory = new Factory(channel); var pipe = new Pipe(); var log = new List<string>();
        var joins = new List<JoinIntent>();
        var presence = new SdkPresence(Profile(), factory, clock, () => pipe, log.Add);
        presence.JoinRequested += joins.Add;
        presence.Browsing();
        for (var i = 0; i < 5; i++) presence.Pump();
        Check(presence.UsingCompanion && pipe.Calls.Count == 0, "Companion route fell back without a failure.");
        var browsing = channel.Sent.Single(f => f.Op == CompanionOp.Publish);
        Check(Encoding.UTF8.GetString(browsing.Payload, 2, browsing.Payload[0]) == "In the launcher", "Browsing text changed.");
        presence.Playing(Server(), DateTimeOffset.UnixEpoch);
        for (var i = 0; i < 5; i++) presence.Pump();
        var playing = channel.Sent.Single(f => f.Op == CompanionOp.PublishJoin).Payload;
        Check(Encoding.UTF8.GetString(playing, 9 + playing[1], playing[2]) == DiscordPresence.ServerLine(Server()), "Playing line changed.");
        Check(BinaryPrimitives.ReadUInt16LittleEndian(playing.AsSpan(5)) == 12, "Party size was not the player count.");
        var text = Encoding.UTF8.GetString(playing);
        Check(!text.Contains("ticket", StringComparison.OrdinalIgnoreCase) && !text.Contains("ckey", StringComparison.OrdinalIgnoreCase), "Presence carried account data.");
        presence.Playing(Server(), DateTimeOffset.UnixEpoch); presence.Pump();
        Check(channel.Sent.Count(f => f.Op == CompanionOp.PublishJoin) == 1, "Unchanged presence was republished.");
        channel.Join(1, JoinIntent.SecretFor(new("Civ13.com", 1715))!);
        presence.Pump();
        Check(joins.Count == 1 && joins[0].Target == new GameTarget("Civ13.com", 1715), "Join callback did not reach the launcher.");
        channel.Join(2, "{\"v\":1,\"target\":\"elsewhere-1714\"}");
        presence.Pump();
        Check(joins.Count == 1 && log.Any(l => l.Contains("does not list")), "Unknown join target was not ignored.");
        presence.Clear(); presence.Pump();
        Check(channel.Sent.Last().Op == CompanionOp.Clear, "Clear did not reach the companion.");
        presence.Dispose();
        Check(factory.Started!.Stopped && channel.Sent.Any(f => f.Op == CompanionOp.Stop), "Dispose left the companion running.");

        // A companion that cannot start: the RPC pipe takes over with the last call.
        var refusedPipe = new Pipe(); var refusedLog = new List<string>();
        var refused = new SdkPresence(Profile(), new Factory(new Channel(), fail: true), clock, () => refusedPipe, refusedLog.Add);
        refused.Browsing();
        for (var i = 0; i < 3; i++) refused.Pump();
        Check(!refused.UsingCompanion && refusedPipe.Calls.SequenceEqual(["browsing"]), "Start failure did not fall back to the pipe.");
        refused.Playing(Server(), DateTimeOffset.UnixEpoch);
        Check(refusedPipe.Calls.Last() == "playing " + Server().Name, "Fallback did not receive later presence.");
        Check(refusedLog.Count(l => l.Contains("using the Discord app's presence")) == 1, "Fallback was not logged once.");
        refused.Dispose();
        Check(refusedPipe.Calls.TakeLast(2).SequenceEqual(["clear", "dispose"]), "Fallback was not cleared on dispose.");

        // Discord refusing the activity also falls back.
        var failing = new Channel { Answer = 2 }; var failingPipe = new Pipe();
        var failed = new SdkPresence(Profile(), new Factory(failing), clock, () => failingPipe, _ => { });
        failed.Playing(Server(), DateTimeOffset.UnixEpoch);
        for (var i = 0; i < 5; i++) failed.Pump();
        Check(!failed.UsingCompanion && failingPipe.Calls.SequenceEqual(["playing " + Server().Name]), "Refused activity did not fall back.");
        failed.Dispose();
    }

    private static void SettingsAndText() {
        var folder = Path.Combine(Path.GetTempPath(), "civ13-sdk-presence-" + Guid.NewGuid().ToString("N"));
        Directory.CreateDirectory(folder);
        try {
            Check(!PresenceSettings.Load(folder).SdkPresence, "SDK presence was on by default.");
            File.WriteAllText(Path.Combine(folder, PresenceSettings.FileName), "{\"sdk_presence\":true}");
            Check(PresenceSettings.Load(folder).SdkPresence, "sdk_presence was ignored.");
            File.WriteAllText(Path.Combine(folder, PresenceSettings.FileName), "{\"sdk_presence\":\"yes\"}");
            Check(!PresenceSettings.Load(folder).SdkPresence, "A non-boolean sdk_presence turned it on.");
            PresenceSettings.SaveShowActivity(folder, false);
            Check(File.ReadAllText(Path.Combine(folder, PresenceSettings.FileName)).Contains("sdk_presence"), "Saving show_activity dropped sdk_presence.");
            Check(SdkPresence.Installed(folder) == null, "A missing companion was reported installed.");
            // Opted in but not installed: the existing RPC-pipe presence, unchanged.
            var log = new List<string>();
            using var route = SdkPresence.Create(new PresenceSettings(true, PresenceSettings.BuiltInApplicationId, true), log.Add, _ => { }, folder);
            Check(route is DiscordPresence && log.Single().Contains("not installed"), "Missing companion did not fall back to the pipe.");
            using var off = SdkPresence.Create(new PresenceSettings(true, PresenceSettings.BuiltInApplicationId, false), log.Add, _ => { }, folder);
            Check(off is DiscordPresence && log.Count == 1, "Setting off did not keep the pipe route silently.");
        } finally { Directory.Delete(folder, true); }
        Check(SdkPresence.Fit("a\nb") == "a b" && SdkPresence.Fit("") == "Civ13", "Control characters reached wire text.");
        Check(Encoding.UTF8.GetByteCount(SdkPresence.Fit(new string('é', 80))) <= 96, "Fit exceeded the wire bound.");
        Check(SdkPresence.Activity(Server(players: 0)).Party!.Size == 1, "An empty server made an empty party.");
        Check(SdkPresence.Activity(Server(players: 150)).Party!.Max == 151, "A full party hid the Join button.");
        Check(SdkPresence.Activity(Server("Civ13.com", 1716)).Party == null, "Uncatalogued server became joinable.");
    }

    internal static int Run() {
        assertions = 0; Secrets(); Wire(); Transport(); Route(); SettingsAndText();
        return assertions;
    }
}
