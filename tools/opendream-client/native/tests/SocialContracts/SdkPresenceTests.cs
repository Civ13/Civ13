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
        public void Playing(GameServer server, DateTimeOffset since, GamePresence.Place? place = null) => Calls.Add("playing " + server.Name + (place == null ? "" : " in " + place.Region));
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
        // Region and map from the game keep the joined server's Join.
        var placed = SdkPresence.Activity(Server(), new GamePresence.Place("Gaia", "Nomads Gaia"));
        Check(placed.Details == "Playing Civ13 on " + Server().Host && placed.State == "Region: Gaia - Map: Nomads Gaia", "Region and map did not reach the SDK activity.");
        Check(placed.Party == SdkPresence.Activity(Server()).Party, "Following the region changed the Join party.");
    }

    // Peer-side social payloads, laid out as the companion's peer.cpp encodes them.
    private static byte[] U64(ulong n) { var b = new byte[8]; BinaryPrimitives.WriteUInt64LittleEndian(b, n); return b; }
    private static byte[] StatusFrame(SocialState state, ulong self = 0, string name = "") =>
        [SocialWire.Version, (byte)state, .. U64(self), (byte)Encoding.UTF8.GetByteCount(name), .. Encoding.UTF8.GetBytes(name)];
    private static byte[] FriendFrame(ulong id, byte flags, byte status, string name, string place = "", string party = "") {
        var n = Encoding.UTF8.GetBytes(name); var p = Encoding.UTF8.GetBytes(place); var q = Encoding.ASCII.GetBytes(party);
        return [SocialWire.Version, flags, status, .. U64(id), (byte)n.Length, (byte)p.Length, (byte)q.Length, .. n, .. p, .. q];
    }
    private static byte[] DmFrame(ulong author, ulong other, ulong sent, byte flags, string text) =>
        [SocialWire.Version, flags, .. U64(author), .. U64(other), .. U64(sent), .. Encoding.UTF8.GetBytes(text)];

    private static void FriendsWire() {
        Check(SocialWire.Mode(SocialMode.MayAsk).SequenceEqual(new byte[] { 1, 2 }), "Social mode layout changed.");
        var dm = SocialWire.SendDm(9, 3, "hi é");
        Check(dm[0] == 1 && BinaryPrimitives.ReadUInt64LittleEndian(dm.AsSpan(1)) == 9 && BinaryPrimitives.ReadUInt64LittleEndian(dm.AsSpan(9)) == 3 &&
              Encoding.UTF8.GetString(dm, 17, dm.Length - 17) == "hi é", "SendDm layout changed.");
        Check(SocialWire.ValidDm(new string('x', 200)) && !SocialWire.ValidDm(new string('x', 201)) && !SocialWire.ValidDm("") &&
              !SocialWire.ValidDm("a\nb") && !SocialWire.ValidDm(new string('é', 101)), "DM text bounds changed.");
        Refused(() => SocialWire.SendDm(0, 1, "x")); Refused(() => SocialWire.SendDm(1, 0, "x"));
        var status = (SocialStatusUpdate)SocialWire.Decode(CompanionOp.SocialStatus, StatusFrame(SocialState.Ready, 7, "Me"));
        Check(status.State == SocialState.Ready && status.Self == 7 && status.Name == "Me", "Social status decode changed.");
        var friend = ((FriendUpdate)SocialWire.Decode(CompanionOp.FriendUpdate, FriendFrame(5, 1 | 4, 0, "Ada", "Civ13.com 1714", "civ13-official-1715"))).Friend;
        Check(friend.Id == 5 && friend.DiscordFriend && !friend.GameFriend && friend.Provisional && friend.Online && friend.Name == "Ada" &&
              friend.JoinTarget?.Target == new GameTarget("Civ13.com", 1715), "Friend decode changed.");
        var hidden = ((FriendUpdate)SocialWire.Decode(CompanionOp.FriendUpdate, FriendFrame(6, 2, 5, "Bo", "", "other-game"))).Friend;
        Check(!hidden.Online && hidden.JoinTarget == null, "An unknown status or party was shown online or joinable.");
        var message = ((DirectMessageUpdate)SocialWire.Decode(CompanionOp.Dm, DmFrame(5, 5, 1000, 2, "hello"))).Message;
        Check(message.Author == 5 && !message.Outgoing && message.Shortened && message.Sent == DateTimeOffset.FromUnixTimeMilliseconds(1000) && message.Text == "hello", "DM decode changed.");
        foreach (var (op, payload) in new (CompanionOp, byte[])[] {
            (CompanionOp.SocialStatus, [2, 5, .. U64(0), 0]), (CompanionOp.SocialStatus, StatusFrame((SocialState)9)),
            (CompanionOp.SocialStatus, [.. StatusFrame(SocialState.Ready, 1, "x"), 0]),
            (CompanionOp.FriendUpdate, FriendFrame(0, 1, 0, "x")), (CompanionOp.FriendUpdate, FriendFrame(5, 1, 0, "")),
            (CompanionOp.FriendUpdate, FriendFrame(5, 1, 0, "a\u0001")), (CompanionOp.FriendUpdate, FriendFrame(5, 1, 0, "x", "", new string('p', 33))),
            (CompanionOp.FriendUpdate, FriendFrame(5, 9, 0, "x")), (CompanionOp.FriendRemoved, [1, .. U64(0)]),
            (CompanionOp.DmResult, [1, 2, .. U64(1)]), (CompanionOp.Dm, DmFrame(0, 5, 1, 0, "x")), (CompanionOp.Dm, DmFrame(5, 5, 1, 0, "")),
            (CompanionOp.Dm, DmFrame(5, 5, 1, 0, new string('x', 201))), (CompanionOp.Dm, [.. DmFrame(5, 5, 1, 0, "x")[..^1], 0xff]) })
            Refused(() => SocialWire.Decode(op, payload));
        Check(JoinIntent.FromPartyId("civ13-vzg-1714")?.Target == new GameTarget("ValZarGaming", 1714) &&
              JoinIntent.FromPartyId("civ13-") == null && JoinIntent.FromPartyId("civ13-official-1716") == null && JoinIntent.FromPartyId(null) == null,
              "Friend party ids did not map to catalog servers only.");
    }

    private static void FriendsTransport() {
        var clock = new Clock();
        // A launcher that never asks for social gets no social frames: one arriving closes.
        var plain = new Channel(); var plainTransport = Negotiated(plain, clock, new("D", "S"), out _);
        Check(!plain.Sent.Any(f => f.Op == CompanionOp.Social), "Social was requested without being asked.");
        Check(plainTransport.SendDirectMessage(5, "hi") == 0, "A DM was sent without a social session.");
        plain.Reply(CompanionOp.SocialStatus, 1, StatusFrame(SocialState.Ready)); plainTransport.RunCallbacks();
        Check(!plain.Open, "An unrequested social frame was accepted.");

        // Requested before Ready: sent once negotiated, latest mode only.
        var channel = new Channel(); var transport = new CompanionPresenceTransport(Profile(), channel, clock);
        transport.RequestSocial(SocialMode.SavedSignIn); transport.RequestSocial(SocialMode.MayAsk);
        transport.Publish(new("D", "S"), _ => { });
        for (var i = 0; i < 3; i++) transport.RunCallbacks();
        var asks = channel.Sent.Where(f => f.Op == CompanionOp.Social).ToList();
        Check(asks.Count == 1 && asks[0].Payload.SequenceEqual(new byte[] { 1, 2 }), "Social mode was not sent once after Ready.");
        channel.Reply(CompanionOp.SocialStatus, 1, StatusFrame(SocialState.Ready, 7, "Me"));
        channel.Reply(CompanionOp.FriendUpdate, 2, FriendFrame(5, 1, 0, "Ada"));
        channel.Join(3, "j");
        channel.Reply(CompanionOp.Dm, 4, DmFrame(5, 5, 1, 0, "hello"));
        transport.RunCallbacks();
        var updates = new List<SocialUpdate>();
        while (transport.TryTakeSocial(out var u)) updates.Add(u!);
        Check(updates.Count == 3 && updates[0] is SocialStatusUpdate && updates[1] is FriendUpdate && updates[2] is DirectMessageUpdate &&
              transport.TryTakeJoin(out _), "Social and join frames did not share the peer's ids.");
        var request = transport.SendDirectMessage(5, "see you");
        var sent = channel.Sent.Last();
        Check(request == 1 && sent.Op == CompanionOp.SendDm && BinaryPrimitives.ReadUInt64LittleEndian(sent.Payload.AsSpan(9)) == request, "SendDm did not carry its request id.");
        Check(transport.SendDirectMessage(5, new string('x', 201)) == 0 && transport.SendDirectMessage(0, "x") == 0, "An invalid DM was sent.");
        // Peer ids keep increasing across joins and social frames.
        channel.Reply(CompanionOp.DmResult, 4, [1, 1, .. U64(request)]); transport.RunCallbacks();
        Check(!channel.Open, "A replayed social frame id was accepted.");
    }

    private sealed class Ids { internal ulong Next = 0; internal readonly List<SocialMode> Modes = []; internal readonly List<(ulong, string)> Sent = []; }
    private static FriendsSession Session(Ids ids) => new([471400168973926430UL], m => { ids.Modes.Add(m); return true; },
        (to, text) => { ids.Sent.Add((to, text)); return ++ids.Next; });

    private static void FriendsModel() {
        var ids = new Ids(); var session = Session(ids);
        var changes = 0; var notices = new List<DirectMessage>(); var failures = new List<(ulong, string)>();
        session.Changed += () => changes++; session.TicketNotice += notices.Add; session.SendFailed += (to, t) => failures.Add((to, t));
        Check(!session.Send(5, "hi") && ids.Sent.Count == 0, "A DM was sent before sign-in.");
        Check(session.SignIn() && ids.Modes.SequenceEqual([SocialMode.MayAsk]), "Sign in did not ask the companion.");
        session.Apply(new SocialStatusUpdate(SocialState.Ready, 7, "Me"));
        session.Apply(new FriendUpdate(new FriendInfo(5, true, false, false, FriendStatus.Online, "Ada", "Civ13.com 1714", "civ13-official-1714")));
        session.Apply(new FriendUpdate(new FriendInfo(6, false, true, true, FriendStatus.Offline, "Bo", "", "")));
        Check(session.State == SocialState.Ready && session.SelfName == "Me" && session.Friends.Count == 2 && changes == 3, "Friends were not tracked.");
        var hello = new DirectMessage(5, 5, DateTimeOffset.UnixEpoch, false, false, "hello");
        session.Apply(new DirectMessageUpdate(hello)); session.Apply(new DirectMessageUpdate(hello));
        Check(session.Conversation(5).Count == 1 && session.Unread(5) == 1 && session.TotalUnread == 1, "A repeated DM was counted twice.");
        session.MarkRead(5);
        Check(session.Unread(5) == 0 && session.TotalUnread == 0, "Reading did not clear unread.");
        Check(session.Send(5, "on my way") && ids.Sent.Single() == (5UL, "on my way"), "Send did not reach the companion.");
        Check(!session.Send(5, new string('x', 201)) && !session.Send(0, "x"), "An invalid DM was queued.");
        session.Apply(new DirectMessageUpdate(new DirectMessage(7, 5, DateTimeOffset.UnixEpoch.AddSeconds(1), true, false, "on my way")));
        Check(session.Conversation(5).Count == 2 && session.Unread(5) == 0, "An outgoing echo counted as unread.");
        session.Apply(new DirectMessageResult(1, false));
        Check(failures.SequenceEqual([(5UL, "on my way")]), "A failed send was not reported.");
        session.Apply(new DirectMessageResult(1, false));
        Check(failures.Count == 1, "A send result was reported twice.");
        // A DM from the Civ13 bot is a ticket-reply notice, listed even though not a friend.
        var notice = new DirectMessage(471400168973926430UL, 471400168973926430UL, DateTimeOffset.UnixEpoch, false, false, "An admin replied to your ticket");
        session.Apply(new DirectMessageUpdate(notice));
        Check(notices.SequenceEqual([notice]) && session.Contacts.Contains(471400168973926430UL) && session.IsTicketSender(471400168973926430UL), "Ticket notice was not raised.");
        session.Apply(new DirectMessageUpdate(new DirectMessage(9, 9, DateTimeOffset.UnixEpoch, false, false, "spam")));
        Check(notices.Count == 1, "Another sender raised a ticket notice.");
        for (var i = 0; i < FriendsSession.MaxLines + 20; i++)
            session.Apply(new DirectMessageUpdate(new DirectMessage(5, 5, DateTimeOffset.UnixEpoch.AddMinutes(i + 1), false, false, "m" + i)));
        Check(session.Conversation(5).Count == FriendsSession.MaxLines && session.Conversation(5)[^1].Text == "m119", "Conversation history was not bounded.");
        session.Apply(new FriendRemovedUpdate(6));
        Check(session.Friend(6) == null && session.Friends.Count == 1, "Unfriend was not applied.");
        // Signing out forgets everything shown.
        session.Apply(new SocialStatusUpdate(SocialState.SignedOut, 0, ""));
        Check(session.Friends.Count == 0 && session.TotalUnread == 0 && !session.Contacts.Any() && session.Self == 0, "Sign out kept friends or messages.");
        session.Unavailable();
        Check(session.State == SocialState.Unsupported, "Companion loss did not mark friends unavailable.");
    }

    private static void FriendsRoute() {
        var clock = new Clock(); var channel = new Channel(); var factory = new Factory(channel); var pipe = new Pipe();
        var presence = new SdkPresence(Profile(), factory, clock, () => pipe, _ => { }, [471400168973926430UL]);
        presence.Browsing();
        for (var i = 0; i < 5; i++) presence.Pump();
        var ask = channel.Sent.Single(f => f.Op == CompanionOp.Social);
        Check(ask.Payload[1] == (byte)SocialMode.SavedSignIn, "The launcher asked to sign in without the player pressing Sign in.");
        channel.Reply(CompanionOp.SocialStatus, 1, StatusFrame(SocialState.Ready, 7, "Me"));
        channel.Reply(CompanionOp.FriendUpdate, 2, FriendFrame(5, 1, 0, "Ada", "Civ13.com 1714", "civ13-official-1714"));
        presence.Pump();
        Check(presence.Social!.State == SocialState.Ready && presence.Social.Friend(5)?.JoinTarget != null, "Friends did not reach the window model.");
        Check(presence.Social.Send(5, "hi") && channel.Sent.Last().Op == CompanionOp.SendDm, "A DM did not reach the companion.");
        Check(presence.Social.SignIn() && channel.Sent.Last().Payload.SequenceEqual(new byte[] { 1, 2 }), "Sign in did not ask the companion.");
        presence.Dispose();
        // Without the manifest's social level: no session and no Social frame.
        var plain = new Channel(); var plainPresence = new SdkPresence(Profile(), new Factory(plain), clock, () => new Pipe(), _ => { });
        plainPresence.Browsing();
        for (var i = 0; i < 5; i++) plainPresence.Pump();
        Check(plainPresence.Social == null && !plain.Sent.Any(f => f.Op == CompanionOp.Social), "A companion without social got a social request.");
        plainPresence.Dispose();
        // A companion that fails mid-session: friends go unavailable, presence falls back.
        var failing = new Channel { Answer = 2 }; var failingPresence = new SdkPresence(Profile(), new Factory(failing), clock, () => new Pipe(), _ => { }, []);
        failingPresence.Playing(Server(), DateTimeOffset.UnixEpoch);
        for (var i = 0; i < 5; i++) failingPresence.Pump();
        Check(!failingPresence.UsingCompanion && failingPresence.Social!.State == SocialState.Unsupported && !failingPresence.Social.SignIn(), "Friends outlived the companion.");
        failingPresence.Dispose();
    }

    private static void FriendsSettings() {
        var folder = Path.Combine(Path.GetTempPath(), "civ13-friends-" + Guid.NewGuid().ToString("N"));
        Directory.CreateDirectory(Path.Combine(folder, SdkPresence.Folder));
        try {
            Check(PresenceSettings.Load(folder).NoticeSenders.SequenceEqual(PresenceSettings.DefaultTicketNoticeSenders), "Default ticket senders changed.");
            File.WriteAllText(Path.Combine(folder, PresenceSettings.FileName), "{\"ticket_notice_senders\":[\"123456789012345678\",\"bad\",5]}");
            Check(PresenceSettings.Load(folder).NoticeSenders.SequenceEqual([123456789012345678UL]), "ticket_notice_senders was not read strictly.");
            var manifest = Path.Combine(folder, SdkPresence.Folder, SdkPresence.Manifest);
            Check(!SdkPresence.DeclaresSocial(folder), "A missing manifest declared social.");
            File.WriteAllText(manifest, "{\"schema\":1,\"social\":1}");
            Check(SdkPresence.DeclaresSocial(folder), "The manifest's social level was ignored.");
            foreach (var bad in new[] { "{\"social\":0}", "{\"social\":\"1\"}", "[1]", "not json" }) {
                File.WriteAllText(manifest, bad);
                Check(!SdkPresence.DeclaresSocial(folder), "A malformed manifest declared social: " + bad);
            }
        } finally { Directory.Delete(folder, true); }
    }

    internal static int Run() {
        assertions = 0; Secrets(); Wire(); Transport(); Route(); SettingsAndText();
        FriendsWire(); FriendsTransport(); FriendsModel(); FriendsRoute(); FriendsSettings();
        return assertions;
    }
}
