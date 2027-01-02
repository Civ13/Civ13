using System.Buffers.Binary;
using System.Text;
using Civ13.Launcher.Social;

// Relations extension (friend requests, remove, block), the launcher's own
// ignore list, the friends loading states and the direct-message outbox, over
// in-memory channels and fakes. No process, pipe or SDK opens.
internal static partial class SdkPresenceTests {
    private static byte[] RelationFrame(ulong id, RelationType discord, RelationType game, string name, bool provisional = false) {
        var n = Encoding.UTF8.GetBytes(name);
        return [SocialWire.RelationVersion, (byte)discord, (byte)game, (byte)(provisional ? 1 : 0), .. U64(id), (byte)n.Length, .. n];
    }
    private static byte[] RelationResultFrame(ulong request, RelationOutcome outcome) => [SocialWire.RelationVersion, (byte)outcome, .. U64(request)];

    private static void RelationsWire() {
        Check(SocialWire.Relations(true).SequenceEqual(new byte[] { 1, 1 }) && SocialWire.Relations(false).SequenceEqual(new byte[] { 1, 0 }), "Relations layout changed.");
        var block = SocialWire.RelationAction(RelationActionKind.Block, 7, 9);
        Check(block.Length == 18 && block[0] == 1 && block[1] == 9 && BinaryPrimitives.ReadUInt64LittleEndian(block.AsSpan(2)) == 7 &&
              BinaryPrimitives.ReadUInt64LittleEndian(block.AsSpan(10)) == 9, "Block layout changed.");
        var byName = SocialWire.RelationAction(RelationActionKind.AddDiscordFriendByName, 3, 0, "river.stone");
        Check(byName[1] == 4 && BinaryPrimitives.ReadUInt64LittleEndian(byName.AsSpan(10)) == 0 && Encoding.ASCII.GetString(byName, 18, byName.Length - 18) == "river.stone",
              "By-name request layout changed.");
        Check(SocialWire.ValidUsername("ab") && SocialWire.ValidUsername(new string('a', 32)) && !SocialWire.ValidUsername("a") &&
              !SocialWire.ValidUsername(new string('a', 33)) && !SocialWire.ValidUsername("a b") && !SocialWire.ValidUsername("café") &&
              !SocialWire.ValidUsername(null), "Username bounds changed.");
        Refused(() => SocialWire.RelationAction(RelationActionKind.Block, 0, 9)); Refused(() => SocialWire.RelationAction(RelationActionKind.Block, 1, 0));
        Refused(() => SocialWire.RelationAction(RelationActionKind.Block, 1, 9, "name")); Refused(() => SocialWire.RelationAction(RelationActionKind.AddGameFriendByName, 1, 9, "name"));
        Refused(() => SocialWire.RelationAction(RelationActionKind.AddGameFriendByName, 1, 0, "x")); Refused(() => SocialWire.RelationAction((RelationActionKind)11, 1, 9));
        var r = ((RelationUpdate)SocialWire.Decode(CompanionOp.Relation, RelationFrame(5, RelationType.PendingIncoming, RelationType.None, "Juniper"))).Relation;
        Check(r.Id == 5 && r.Incoming && !r.Outgoing && !r.Blocked && !r.Gone && r.Name == "Juniper" && !r.Provisional, "Relation decode changed.");
        var blocked = ((RelationUpdate)SocialWire.Decode(CompanionOp.Relation, RelationFrame(6, RelationType.Blocked, RelationType.None, "Pax"))).Relation;
        var outgoing = ((RelationUpdate)SocialWire.Decode(CompanionOp.Relation, RelationFrame(7, RelationType.None, RelationType.PendingOutgoing, "Wren", true))).Relation;
        var gone = ((RelationUpdate)SocialWire.Decode(CompanionOp.Relation, RelationFrame(8, RelationType.None, RelationType.None, "8"))).Relation;
        Check(blocked.Blocked && outgoing.Outgoing && outgoing.Provisional && gone.Gone, "Relation types did not decode.");
        var result = (RelationResultUpdate)SocialWire.Decode(CompanionOp.RelationResult, RelationResultFrame(9, RelationOutcome.Gone));
        Check(result.Request == 9 && result.Outcome == RelationOutcome.Gone, "Relation result decode changed.");
        Check(SocialWire.Decode(CompanionOp.RelationsLoaded, [1]) is RelationsLoadedUpdate, "Loaded marker decode changed.");
        foreach (var (op, payload) in new (CompanionOp, byte[])[] {
            (CompanionOp.Relation, RelationFrame(0, RelationType.Friend, RelationType.None, "x")),
            (CompanionOp.Relation, RelationFrame(5, (RelationType)5, RelationType.None, "x")),
            (CompanionOp.Relation, RelationFrame(5, RelationType.None, (RelationType)6, "x")),
            (CompanionOp.Relation, RelationFrame(5, RelationType.Friend, RelationType.None, "")),
            (CompanionOp.Relation, [.. RelationFrame(5, RelationType.Friend, RelationType.None, "x"), 0]),
            (CompanionOp.Relation, [1, 1, 0, 2, .. U64(5), 1, (byte)'x']),
            (CompanionOp.Relation, RelationFrame(5, RelationType.Friend, RelationType.None, "a\u0001")),
            (CompanionOp.RelationResult, RelationResultFrame(0, RelationOutcome.Done)), (CompanionOp.RelationResult, [1, 4, .. U64(1)]),
            (CompanionOp.RelationsLoaded, [1, 0]), (CompanionOp.RelationsLoaded, [2]) })
            Refused(() => SocialWire.Decode(op, payload));
    }

    private static void RelationsTransport() {
        var clock = new Clock();
        // A launcher that never turns relations on gets no relation frames: one arriving closes.
        var plain = new Channel(); var plainTransport = new CompanionPresenceTransport(Profile(), plain, clock);
        plainTransport.RequestSocial(SocialMode.SavedSignIn); plainTransport.Publish(new("D", "S"), _ => { });
        for (var i = 0; i < 3; i++) plainTransport.RunCallbacks();
        Check(!plain.Sent.Any(f => f.Op == CompanionOp.Relations) && plainTransport.SendRelationAction(RelationActionKind.Block, 5) == 0,
              "Relations were used without being asked.");
        plain.Reply(CompanionOp.RelationsLoaded, 1, [1]); plainTransport.RunCallbacks();
        Check(!plain.Open, "An unrequested relation frame was accepted.");

        // Relations need social: without it, nothing is sent.
        var lone = new Channel(); var loneTransport = new CompanionPresenceTransport(Profile(), lone, clock);
        loneTransport.RequestRelations(true); loneTransport.Publish(new("D", "S"), _ => { });
        for (var i = 0; i < 3; i++) loneTransport.RunCallbacks();
        Check(!lone.Sent.Any(f => f.Op == CompanionOp.Relations), "Relations were requested without a social session.");

        var channel = new Channel(); var transport = new CompanionPresenceTransport(Profile(), channel, clock);
        transport.RequestSocial(SocialMode.SavedSignIn); transport.RequestInvites(true); transport.RequestRelations(true);
        transport.Publish(new("D", "S"), _ => { });
        for (var i = 0; i < 3; i++) transport.RunCallbacks();
        var order = channel.Sent.Select(f => f.Op).Where(o => o is CompanionOp.Social or CompanionOp.Invites or CompanionOp.Relations).ToList();
        Check(order.SequenceEqual([CompanionOp.Social, CompanionOp.Invites, CompanionOp.Relations]) &&
              channel.Sent.Last(f => f.Op == CompanionOp.Relations).Payload.SequenceEqual(new byte[] { 1, 1 }),
              "Relations were not requested once, after the social mode.");
        channel.Reply(CompanionOp.SocialStatus, 1, StatusFrame(SocialState.Ready, 7, "Me"));
        channel.Reply(CompanionOp.Relation, 2, RelationFrame(5, RelationType.PendingIncoming, RelationType.None, "Juniper"));
        channel.Join(3, "j");
        channel.Reply(CompanionOp.RelationsLoaded, 4, [1]);
        transport.RunCallbacks();
        var updates = new List<SocialUpdate>();
        while (transport.TryTakeSocial(out var u)) updates.Add(u!);
        Check(updates.Count == 3 && updates[1] is RelationUpdate && updates[2] is RelationsLoadedUpdate && transport.TryTakeJoin(out _),
              "Relation frames did not share the peer's ids with social and join frames.");
        var request = transport.SendRelationAction(RelationActionKind.Accept, 5);
        var sent = channel.Sent.Last();
        Check(request == 1 && sent.Op == CompanionOp.RelationAction && sent.Payload[1] == (byte)RelationActionKind.Accept &&
              BinaryPrimitives.ReadUInt64LittleEndian(sent.Payload.AsSpan(2)) == request && BinaryPrimitives.ReadUInt64LittleEndian(sent.Payload.AsSpan(10)) == 5,
              "RelationAction did not carry its request and target.");
        Check(transport.SendRelationAction(RelationActionKind.Block, 0) == 0 && transport.SendRelationAction(RelationActionKind.AddGameFriendByName, 0, "a b") == 0,
              "An invalid relation action was sent.");
        Check(transport.SendRelationAction(RelationActionKind.AddGameFriendByName, 0, "river.stone") == 2, "Relation request ids did not increase.");
        channel.Reply(CompanionOp.RelationResult, 4, RelationResultFrame(1, RelationOutcome.Done)); transport.RunCallbacks();
        Check(!channel.Open, "A replayed relation frame id was accepted.");
    }

    private sealed class Relates { internal ulong Next; internal readonly List<(RelationActionKind, ulong, string)> Sent = []; internal bool Refuse; }
    private static FriendsSession RelationSession(Relates relates, IgnoreList? ignored = null, Clock? clock = null, List<SocialMode>? modes = null,
        List<(ulong, string)>? messages = null) {
        ulong dm = 0;
        return new FriendsSession([471400168973926430UL], m => { modes?.Add(m); return true; }, (to, text) => { messages?.Add((to, text)); return ++dm; },
            (_, _, _) => 0, (action, target, name) => { if (relates.Refuse) return 0; relates.Sent.Add((action, target, name)); return ++relates.Next; },
            ignored ?? new IgnoreList(), clock ?? new Clock());
    }

    private static void RelationsModel() {
        var relates = new Relates(); var session = RelationSession(relates);
        var notices = new List<string>(); session.RelationNotice += notices.Add;
        Check(!session.RelationsAvailable && session.Block(5) == InviteText.NotReady && relates.Sent.Count == 0, "Relation actions worked before sign-in.");
        session.Apply(new SocialStatusUpdate(SocialState.Ready, 7, "Rowan"));
        var discordFriend = new FriendInfo(10, true, false, false, FriendStatus.Online, "Alder", "", "");
        var civ13Friend = new FriendInfo(11, false, true, true, FriendStatus.Offline, "Birch", "", "");
        var gameFriend = new FriendInfo(12, false, true, false, FriendStatus.Online, "Cedar", "", "");
        foreach (var f in new[] { discordFriend, civ13Friend, gameFriend }) session.Apply(new FriendUpdate(f));
        session.Apply(new RelationUpdate(new RelationInfo(10, RelationType.Friend, RelationType.None, false, "Alder")));
        session.Apply(new RelationUpdate(new RelationInfo(20, RelationType.PendingIncoming, RelationType.None, false, "Juniper")));
        session.Apply(new RelationUpdate(new RelationInfo(21, RelationType.None, RelationType.PendingIncoming, false, "Larch")));
        session.Apply(new RelationUpdate(new RelationInfo(22, RelationType.None, RelationType.PendingOutgoing, true, "Wren")));
        session.Apply(new RelationUpdate(new RelationInfo(23, RelationType.Blocked, RelationType.None, false, "Pax")));
        // Requests: incoming first; blocked users listed in a group of their own.
        var requests = session.Requests.ToList();
        Check(requests.Select(r => r.Id).SequenceEqual([20UL, 21UL, 22UL]), "Pending requests were not listed incoming first.");
        Check(RelationText.Request(requests[0]) == "Juniper wants to be your Discord friend" && RelationText.Request(requests[1]) == "Larch wants to be your Civ13 friend" &&
              RelationText.Request(requests[2]) == "Friend request sent to Wren (Civ13)", "Request words changed.");
        Check(session.Group(10) == ContactGroup.Discord && session.Group(11) == ContactGroup.Civ13 && session.Group(12) == ContactGroup.Civ13 &&
              session.Group(23) == ContactGroup.Blocked && session.Group(99) == ContactGroup.Other, "Contacts were not grouped.");
        Check(session.Contacts.Contains(23UL) && !session.Contacts.Contains(20UL) && session.NameOf(23) == "Pax", "A blocked user was not listed by name.");
        // Accept: busy until Discord answers, then worded; a second action waits.
        Check(session.AcceptRequest(20) == "Accepting Juniper's friend request..." && relates.Sent.Last() == (RelationActionKind.Accept, 20UL, ""),
              "Accept did not reach the companion.");
        Check(session.Busy(20) && session.DeclineRequest(20) == RelationText.Busy("Juniper") && relates.Sent.Count == 1, "A second action was sent while one waited.");
        session.Apply(new RelationResultUpdate(1, RelationOutcome.Done));
        Check(!session.Busy(20) && notices.Last() == "You and Juniper are now friends.", "Accepted request words changed.");
        session.Apply(new RelationResultUpdate(1, RelationOutcome.Done));
        Check(notices.Count == 1, "A relation result was reported twice.");
        session.Apply(new RelationUpdate(new RelationInfo(20, RelationType.Friend, RelationType.None, false, "Juniper")));
        Check(session.Requests.Count() == 2, "An accepted request stayed listed.");
        // Decline, cancel and the other outcomes.
        session.DeclineRequest(21); session.Apply(new RelationResultUpdate(relates.Next, RelationOutcome.Failed));
        Check(notices.Last() == "Discord did not decline Larch's friend request.", "Failed decline words changed.");
        session.CancelRequest(22); session.Apply(new RelationResultUpdate(relates.Next, RelationOutcome.Gone));
        Check(notices.Last() == "That friend request is no longer there.", "Gone request words changed.");
        session.Apply(new RelationUpdate(new RelationInfo(22, RelationType.None, RelationType.None, false, "22")));
        Check(session.Relation(22) == null, "A removed relationship stayed.");
        // Remove and block: words for the confirmation and the outcome.
        Check(RelationText.ConfirmRemove("Alder", true).Contains("on Discord") && !RelationText.ConfirmRemove("Birch", false).Contains("Discord") &&
              RelationText.ConfirmBlock("Cedar").StartsWith("Block Cedar?"), "Confirmation words changed.");
        session.RemoveFriend(10); session.Apply(new RelationResultUpdate(relates.Next, RelationOutcome.Done));
        Check(relates.Sent.Last() == (RelationActionKind.Remove, 10UL, "") && notices.Last() == "Removed Alder from your friends.", "Remove did not reach the companion.");
        session.Block(12); session.Apply(new RelationResultUpdate(relates.Next, RelationOutcome.Done));
        Check(relates.Sent.Last() == (RelationActionKind.Block, 12UL, "") && notices.Last() == "Blocked Cedar. They can't message you.", "Block words changed.");
        session.Unblock(23); session.Apply(new RelationResultUpdate(relates.Next, RelationOutcome.SignedOut));
        Check(relates.Sent.Last() == (RelationActionKind.Unblock, 23UL, "") && notices.Last() == "Discord is reconnecting. Try again in a moment.", "Unblock words changed.");
        // Add friend: by username, or the other kind for someone listed.
        Check(session.AddFriend("a b", true) == RelationText.BadUsername && session.AddFriend("@river.stone", true) == "Sending a Discord friend request to river.stone...",
              "Add friend by username did not check the name.");
        Check(relates.Sent.Last() == (RelationActionKind.AddDiscordFriendByName, 0UL, "river.stone"), "A by-name request did not carry the username.");
        session.Apply(new RelationResultUpdate(relates.Next, RelationOutcome.Failed));
        Check(notices.Last() == "Discord did not send the friend request. Check the username \"river.stone\".", "Failed by-name words changed.");
        session.AddFriend("river.stone", false);
        Check(relates.Sent.Last().Item1 == RelationActionKind.AddGameFriendByName, "A Civ13 request by username was not sent.");
        session.Apply(new FriendUpdate(discordFriend));
        Check(session.CanAddCiv13Friend(10) && !session.CanAddDiscordFriend(10) && session.CanAddDiscordFriend(12) && !session.CanAddDiscordFriend(11),
              "Add as Civ13 friend / Add on Discord were offered to the wrong people.");
        session.AddCiv13Friend(10);
        Check(relates.Sent.Last() == (RelationActionKind.AddGameFriend, 10UL, "") && !session.CanAddCiv13Friend(10), "Add as Civ13 friend did not wait for Discord.");
        session.AddDiscordFriend(12);
        Check(relates.Sent.Last() == (RelationActionKind.AddDiscordFriend, 12UL, ""), "Add on Discord did not reach the companion.");
        relates.Refuse = true;
        Check(session.Block(11) == InviteText.NotNow, "A refused action was not reported.");
        relates.Refuse = false;
        // Blocked: no compose, no send.
        Check(!session.CanMessage(23) && !session.Send(23, "hi") && session.CanMessage(10) && !session.CanMessage(471400168973926430UL),
              "A blocked person could be messaged.");
        Check(session.ConversationNote(10) == RelationText.SyncsWithDiscord && session.ConversationNote(11) == RelationText.StaysInCiv13 &&
              session.ConversationNote(22) == RelationText.SyncsWithDiscord, "Conversation notes changed.");
        // Ignore: messages, invites and friend requests from them are hidden, and it persists in memory here.
        Check(session.SetIgnored(12, true) == RelationText.Ignored("Cedar") && session.IsIgnored(12), "Ignore was not kept.");
        session.Apply(new DirectMessageUpdate(new DirectMessage(12, 12, DateTimeOffset.UnixEpoch, false, false, "hey")));
        Check(session.Conversation(12).Count == 0 && session.Unread(12) == 0, "An ignored user's message was shown.");
        session.Apply(new RelationUpdate(new RelationInfo(12, RelationType.PendingIncoming, RelationType.Friend, false, "Cedar")));
        Check(!session.Requests.Any(r => r.Id == 12), "An ignored user's friend request was shown.");
        Check(session.SetIgnored(12, false) == RelationText.Unignored("Cedar") && session.Requests.Any(r => r.Id == 12), "Unignore did not show the request again.");
        // Sign out forgets requests and blocks.
        session.Apply(new SocialStatusUpdate(SocialState.SignedOut, 0, ""));
        Check(!session.Requests.Any() && session.Relation(23) == null && !session.Busy(10) && !session.RelationsAvailable, "Sign out kept relations.");
        // A companion without the relations extension offers none of this.
        var plain = new FriendsSession([], _ => true, (_, _) => 1);
        plain.Apply(new SocialStatusUpdate(SocialState.Ready, 7, "Me"));
        Check(!plain.RelationsAvailable && plain.Block(5) == InviteText.NotReady && plain.View == FriendsView.Shown, "Relations appeared without the extension.");
    }

    private static void LoadingStates() {
        var relates = new Relates(); var modes = new List<SocialMode>(); var session = RelationSession(relates, modes: modes);
        Check(session.View == FriendsView.None, "Signed out showed a friends view.");
        session.Apply(new SocialStatusUpdate(SocialState.Connecting, 0, ""));
        Check(session.View == FriendsView.Loading, "Connecting did not show Loading friends.");
        session.Apply(new SocialStatusUpdate(SocialState.Ready, 7, "Rowan"));
        session.Apply(new FriendUpdate(new FriendInfo(10, true, false, false, FriendStatus.Online, "Alder", "", "")));
        Check(session.View == FriendsView.Loading, "Friends showed before the first full list.");
        session.Apply(new RelationsLoadedUpdate());
        Check(session.View == FriendsView.Shown, "The loaded marker did not show friends.");
        // Reconnecting keeps the list; a failure offers Retry, which signs in again.
        session.Apply(new SocialStatusUpdate(SocialState.Connecting, 0, ""));
        Check(session.View == FriendsView.Shown, "A reconnect hid known friends.");
        session.Apply(new SocialStatusUpdate(SocialState.Failed, 0, ""));
        Check(session.View == FriendsView.LoadFailed && session.Retry() && modes.Last() == SocialMode.MayAsk, "Couldn't load friends had no Retry.");
        session.Apply(new SocialStatusUpdate(SocialState.SignedOut, 0, ""));
        session.Apply(new SocialStatusUpdate(SocialState.Ready, 7, "Rowan"));
        Check(session.View == FriendsView.Loading, "A new sign-in did not load again.");
        Check(RelationText.Loading == "Loading friends..." && RelationText.LoadFailed == "Couldn't load friends.", "Loading words changed.");
    }

    private static void IgnorePersistence() {
        var folder = Path.Combine(Path.GetTempPath(), "civ13-ignore-" + Guid.NewGuid().ToString("N"));
        try {
            var list = IgnoreList.ForRoot(folder);
            Check(list.Ids.Count == 0 && list.Set(123456789012345678UL, true) && list.Set(5, true) && !list.Set(0, true), "Ignore did not save.");
            var path = Path.Combine(folder, IgnoreList.FileName);
            var text = File.ReadAllText(path);
            Check(text.Contains("\"123456789012345678\"") && text.Contains("\"schema\":1"), "discord-ignored.json layout changed.");
            var again = IgnoreList.ForRoot(folder);
            Check(again.Contains(123456789012345678UL) && again.Contains(5) && again.Ids.Count == 2, "Ignore did not persist.");
            Check(again.Set(5, false) && !IgnoreList.ForRoot(folder).Contains(5), "Unignore did not persist.");
            // A session reads it: an ignored sender's invite is hidden.
            var session = RelationSession(new Relates(), IgnoreList.ForRoot(folder));
            var arrived = 0; session.InviteArrived += _ => arrived++;
            session.Apply(new SocialStatusUpdate(SocialState.Ready, 7, "Rowan"));
            session.Apply(new InviteUpdate(new InviteInfo(1, InviteKind.Join, 123456789012345678UL, "Hazel", "")));
            Check(arrived == 0 && session.Invites.Count == 0 && session.IsIgnored(123456789012345678UL), "An ignored sender's invite was shown.");
            foreach (var bad in new[] { "not json", "[1]", "{\"ignored\":5}", "{\"ignored\":[5,\"x\",\"0\",\"-1\"]}" }) {
                File.WriteAllText(path, bad);
                Check(IgnoreList.ForRoot(folder).Ids.Count == 0, "A malformed ignore list was read: " + bad);
            }
            File.WriteAllText(path, "{\"schema\":1,\"ignored\":[\"7\"]}");
            Check(IgnoreList.ForRoot(folder).Contains(7), "A valid ignore list was not read.");
            var memory = new IgnoreList();
            for (ulong i = 1; i <= IgnoreList.MaxEntries + 5; i++) memory.Set(i, true);
            Check(memory.Ids.Count == IgnoreList.MaxEntries, "The ignore list was not bounded.");
        } finally { if (Directory.Exists(folder)) Directory.Delete(folder, true); }
    }

    private static void MessageQueue() {
        var clock = new Clock(); var sent = new List<(ulong, string)>(); var failures = new List<(ulong, string)>();
        var session = RelationSession(new Relates(), clock: clock, messages: sent);
        session.SendFailed += (to, text) => failures.Add((to, text));
        session.Apply(new SocialStatusUpdate(SocialState.Ready, 7, "Rowan"));
        session.Apply(new FriendUpdate(new FriendInfo(10, true, false, false, FriendStatus.Online, "Alder", "", "")));
        session.Apply(new RelationsLoadedUpdate());
        // Failed send: the line stays as Not sent, Retry sends the same text.
        Check(session.Send(10, "first") && session.Outbox(10).Single().State == OutgoingState.Sending, "A sent line did not show as sending.");
        session.Apply(new DirectMessageResult(1, false));
        var failed = session.Outbox(10).Single();
        Check(failed.State == OutgoingState.Failed && failed.Text == "first" && failures.Single() == (10UL, "first"), "A failed send was not kept as Not sent.");
        Check(session.RetryMessage(failed.Local) && sent.Last() == (10UL, "first") && session.Outbox(10).Single().State == OutgoingState.Sending,
              "Retry did not send the same text.");
        session.Apply(new DirectMessageResult(2, true));
        Check(session.Outbox(10).Count == 0 && session.Conversation(10).Single() is { Local: true, Outgoing: true, Text: "first" }, "A sent line was not shown.");
        session.Apply(new DirectMessageUpdate(new DirectMessage(7, 10, DateTimeOffset.UnixEpoch.AddSeconds(5), true, false, "first")));
        Check(session.Conversation(10).Single() is { Local: false, Text: "first" }, "Discord's echo did not replace the local copy.");
        // Offline: queued in order while reconnecting, sent in order when ready.
        session.Apply(new SocialStatusUpdate(SocialState.Connecting, 0, ""));
        var before = sent.Count;
        Check(session.Send(10, "one") && session.Send(10, "two") && sent.Count == before, "A message was sent while reconnecting.");
        Check(session.Outbox(10).All(o => o.State == OutgoingState.Waiting) && session.Queued == 2, "Queued lines did not wait.");
        for (var i = 2; i < FriendsSession.MaxQueued; i++) Check(session.Send(10, "q" + i), "The queue refused before its bound.");
        Check(!session.Send(10, "over") && session.Queued == FriendsSession.MaxQueued, "The queue was not bounded.");
        session.Apply(new SocialStatusUpdate(SocialState.Ready, 7, "Rowan"));
        Check(sent.Skip(before).Select(s => s.Item2).Take(3).SequenceEqual(["one", "two", "q2"]) && sent.Count == before + FriendsSession.MaxQueued &&
              session.Queued == 0, "Queued messages were not sent in order.");
        foreach (var o in session.Outbox(10)) session.Apply(new DirectMessageUpdate(new DirectMessage(7, 10, DateTimeOffset.UnixEpoch.AddMinutes(1 + (long)o.Local), true, false, o.Text)));
        Check(session.Outbox(10).Count == 0, "Echoes did not clear sending lines.");
        // A message that waits too long is not sent; Retry queues it again.
        session.Apply(new SocialStatusUpdate(SocialState.Connecting, 0, ""));
        session.Send(10, "late");
        clock.Milliseconds += (long)FriendsSession.QueueTimeout.TotalMilliseconds - 1; session.Tick();
        Check(session.Outbox(10).Single().State == OutgoingState.Waiting, "A queued message gave up early.");
        clock.Milliseconds += 1; session.Tick();
        var late = session.Outbox(10).Single();
        Check(late.State == OutgoingState.Failed, "A queued message waited forever.");
        Check(session.RetryMessage(late.Local) && session.Outbox(10).Single().State == OutgoingState.Waiting, "Retry while reconnecting did not queue again.");
        // Discord signs the player out by itself: waiting lines are not sent, and stay with Retry.
        session.Apply(new SocialStatusUpdate(SocialState.SignedOut, 0, ""));
        Check(session.Outbox(10).Single().State == OutgoingState.Failed && session.Contacts.Contains(10UL) && session.NameOf(10) == "Alder" &&
              !session.Send(10, "no") && !session.RetryMessage(late.Local), "A companion sign-out lost or kept sending unsent lines.");
        session.Apply(new SocialStatusUpdate(SocialState.Ready, 7, "Rowan"));
        Check(session.RetryAll(10) == 1 && sent.Last() == (10UL, "late"), "Retry after signing in again did not send.");
        // Failed connection: give up on everything waiting.
        session.Apply(new SocialStatusUpdate(SocialState.Connecting, 0, ""));
        session.Send(10, "lost");
        session.Apply(new SocialStatusUpdate(SocialState.Failed, 0, ""));
        Check(session.Outbox(10).Where(o => o.Text == "lost").All(o => o.State == OutgoingState.Failed), "A failed connection kept lines waiting.");
        // The player's own sign-out forgets unsent lines.
        Check(session.SignOut(), "Sign out did not ask the companion.");
        session.Apply(new SocialStatusUpdate(SocialState.SignedOut, 0, ""));
        Check(session.Outbox(10).Count == 0 && !session.Contacts.Any(), "Sign out kept unsent messages.");
        // Not signed in at all: nothing is queued.
        Check(!session.Send(10, "x") && session.Queued == 0, "A message was queued while signed out.");
        Check(RelationText.Waiting == "Waiting to send" && RelationText.NotSent == "Not sent" && RelationText.CantMessage == "You can't message this person.",
              "Message state words changed.");
    }

    private static void RelationsRoute() {
        var clock = new Clock(); var channel = new Channel();
        var presence = new SdkPresence(Profile(), new Factory(channel), clock, () => new Pipe(), _ => { }, [], invites: true, relations: true);
        presence.Browsing();
        for (var i = 0; i < 5; i++) presence.Pump();
        Check(channel.Sent.Count(f => f.Op == CompanionOp.Relations) == 1, "A level-3 companion was not asked for relations.");
        channel.Reply(CompanionOp.SocialStatus, 1, StatusFrame(SocialState.Ready, 7, "Rowan"));
        channel.Reply(CompanionOp.Relation, 2, RelationFrame(5, RelationType.PendingIncoming, RelationType.None, "Juniper"));
        channel.Reply(CompanionOp.RelationsLoaded, 3, [1]);
        presence.Pump();
        var social = presence.Social!;
        Check(social.View == FriendsView.Shown && social.Requests.Single().Name == "Juniper", "A friend request did not reach the window model.");
        social.AcceptRequest(5);
        var action = channel.Sent.Last();
        Check(action.Op == CompanionOp.RelationAction && action.Payload[1] == (byte)RelationActionKind.Accept, "Accept did not reach the companion.");
        string? notice = null; social.RelationNotice += t => notice = t;
        channel.Reply(CompanionOp.RelationResult, 4, RelationResultFrame(1, RelationOutcome.Done));
        presence.Pump();
        Check(notice == "You and Juniper are now friends.", "The relation result did not reach the window model.");
        presence.Dispose();
        // A level-2 companion: no relations op and no actions.
        var plain = new Channel();
        var plainPresence = new SdkPresence(Profile(), new Factory(plain), clock, () => new Pipe(), _ => { }, [], invites: true);
        plainPresence.Browsing();
        for (var i = 0; i < 5; i++) plainPresence.Pump();
        plain.Reply(CompanionOp.SocialStatus, 1, StatusFrame(SocialState.Ready, 7, "Me")); plainPresence.Pump();
        Check(!plain.Sent.Any(f => f.Op == CompanionOp.Relations) && !plainPresence.Social!.RelationsAvailable &&
              plainPresence.Social.View == FriendsView.Shown, "A level-2 companion got relation requests or never loaded.");
        plainPresence.Dispose();
        // The manifest's level 3.
        var folder = Path.Combine(Path.GetTempPath(), "civ13-relations-" + Guid.NewGuid().ToString("N"));
        Directory.CreateDirectory(Path.Combine(folder, SdkPresence.Folder));
        try {
            var manifest = Path.Combine(folder, SdkPresence.Folder, SdkPresence.Manifest);
            File.WriteAllText(manifest, "{\"schema\":1,\"social\":2}");
            Check(SdkPresence.DeclaresInvites(folder) && !SdkPresence.DeclaresRelations(folder), "Level 2 declared relations.");
            File.WriteAllText(manifest, "{\"schema\":1,\"social\":3}");
            Check(SdkPresence.SocialLevel(folder) == 3 && SdkPresence.DeclaresInvites(folder) && SdkPresence.DeclaresRelations(folder) &&
                !SdkPresence.DeclaresModeration(folder), "Level 3 was not read.");
            File.WriteAllText(manifest, "{\"schema\":1,\"social\":4}");
            Check(SdkPresence.SocialLevel(folder) == 4 && SdkPresence.DeclaresModeration(folder), "Level 4 was not read.");
        } finally { Directory.Delete(folder, true); }

        // Server-side DM moderation (social level 4): transport, wire and FriendsSession.
        var modChan = new Channel();
        var modPresence = new SdkPresence(Profile(), new Factory(modChan), clock, () => new Pipe(), _ => { }, [], invites: true, relations: true, moderation: true);
        modPresence.Browsing();
        for (var i = 0; i < 5; i++) modPresence.Pump();
        Check(modChan.Sent.Any(f => f.Op == CompanionOp.Moderation && f.Payload.SequenceEqual(new byte[] { 1, 1 })), "Level 4 did not request moderation.");
        modChan.Reply(CompanionOp.SocialStatus, 1, StatusFrame(SocialState.Ready, 7, "Me"));
        modPresence.Pump();
        static byte[] ModDmFrame(ModerationAction action, ulong msgId, ulong author, ulong other, ulong sent, string text, byte flags = 0) {
            var body = System.Text.Encoding.UTF8.GetBytes(text);
            var p = new byte[35 + body.Length];
            p[0] = SocialWire.ModerationVersion; p[1] = flags; p[2] = (byte)action;
            System.Buffers.Binary.BinaryPrimitives.WriteUInt64LittleEndian(p.AsSpan(3), msgId);
            System.Buffers.Binary.BinaryPrimitives.WriteUInt64LittleEndian(p.AsSpan(11), author);
            System.Buffers.Binary.BinaryPrimitives.WriteUInt64LittleEndian(p.AsSpan(19), other);
            System.Buffers.Binary.BinaryPrimitives.WriteUInt64LittleEndian(p.AsSpan(27), sent);
            body.CopyTo(p, 35);
            return p;
        }
        modChan.Reply(CompanionOp.DmModerated, 2, ModDmFrame(ModerationAction.Show, 901, 42, 42, 1700000000000UL, "hello"));
        modPresence.Pump();
        var conv = modPresence.Social!.Conversation(42);
        Check(conv.Count == 1 && conv[0].MessageId == 901 && conv[0].Text == "hello" && conv[0].Moderation == ModerationAction.Show &&
            modPresence.Social.Unread(42) == 1, "Moderated DM show did not arrive.");
        modChan.Reply(CompanionOp.DmModerated, 3, ModDmFrame(ModerationAction.Replace, 901, 42, 42, 1700000000000UL, "Be kind!"));
        modPresence.Pump();
        conv = modPresence.Social.Conversation(42);
        Check(conv.Count == 1 && conv[0].Text == "Be kind!" && conv[0].Moderation == ModerationAction.Replace &&
            modPresence.Social.Unread(42) == 1, "Moderated DM replace did not update in place.");
        modChan.Reply(CompanionOp.DmModerated, 4, ModDmFrame(ModerationAction.Blur, 901, 42, 42, 1700000000000UL, ""));
        modPresence.Pump();
        conv = modPresence.Social.Conversation(42);
        Check(conv.Count == 1 && conv[0].Moderation == ModerationAction.Blur && conv[0].Text == "", "Moderated DM blur did not update in place.");
        modChan.Reply(CompanionOp.DmModerated, 5, ModDmFrame(ModerationAction.Show, 901, 42, 42, 1700000000000UL, "edited clean"));
        modPresence.Pump();
        conv = modPresence.Social.Conversation(42);
        Check(conv.Count == 1 && conv[0].Moderation == ModerationAction.Show && conv[0].Text == "edited clean" &&
            modPresence.Social.Unread(42) == 1, "Moderated DM edit did not re-show without inflating unread.");
        modChan.Reply(CompanionOp.DmModerated, 6, ModDmFrame(ModerationAction.Hide, 901, 42, 42, 1700000000000UL, ""));
        modPresence.Pump();
        Check(modPresence.Social.Conversation(42).Count == 0 && modPresence.Social.Unread(42) == 0, "Moderated DM hide did not remove message and decrement unread.");
        modPresence.Dispose();
    }
}
