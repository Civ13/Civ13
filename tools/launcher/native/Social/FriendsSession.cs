namespace Civ13.Launcher.Social;

// What the Friends window shows: the companion's social state, friends and
// their presence, and recent direct messages per friend with unread counts.
// Fed from SdkPresence.Pump on the UI thread; nothing here touches the network
// or a file, and nothing is logged. Messages live only in memory and only for
// this launcher session.
//
// With the invites extension it also holds incoming Discord invites and
// Ask-to-Join requests (Accept / Decline) and sends invites and asks for a
// selected friend. Decline only dismisses here; Discord is not told.
public sealed class FriendsSession {
    public const int MaxInvites = 16;
    public const int MaxLines = 100;
    private readonly Dictionary<ulong, FriendInfo> friends = [];
    private readonly Dictionary<ulong, List<DirectMessage>> conversations = [];
    private readonly Dictionary<ulong, int> unread = [];
    private readonly Dictionary<ulong, (ulong To, string Text)> pending = [];
    private readonly HashSet<ulong> ticketSenders;
    private readonly Func<SocialMode, bool> request;
    private readonly Func<ulong, string, ulong> send;
    private readonly Func<InviteActionKind, ulong, string, ulong>? act;
    private readonly SortedDictionary<ulong, InviteInfo> invites = [];
    // What each outstanding invite request was for, to word its answer.
    private readonly Dictionary<ulong, (InviteActionKind Action, string Name, ulong Friend, InviteInfo? Invite, bool Reachable)> asked = [];

    public SocialState State { get; private set; } = SocialState.Off;
    public ulong Self { get; private set; }
    public string SelfName { get; private set; } = "";
    public IReadOnlyCollection<FriendInfo> Friends => friends.Values;
    public int TotalUnread => unread.Values.Sum();
    // Raised after any change, for the window and the Friends button badge.
    public event Action? Changed;
    // A direct message from a Civ13 bot account (ticket_notice_senders): an
    // admin replied to the player's ticket. The text is Discord's, shown as is.
    public event Action<DirectMessage>? TicketNotice;
    public event Action<ulong, string>? SendFailed;
    // A new incoming invite or join request, for the footer line.
    public event Action<InviteInfo>? InviteArrived;
    // The outcome of an Accept, Invite or Ask to join, in words.
    public event Action<string>? InviteNotice;

    // act is null for a companion without the invites extension.
    internal FriendsSession(IEnumerable<ulong> ticketSenders, Func<SocialMode, bool> request, Func<ulong, string, ulong> send,
        Func<InviteActionKind, ulong, string, ulong>? act = null) {
        this.ticketSenders = [.. ticketSenders];
        this.request = request; this.send = send; this.act = act;
    }

    public bool InvitesAvailable => act != null && State == SocialState.Ready;
    // The player is in a game friends can join (a catalog server with a party).
    public bool Playing { get; private set; }
    public IReadOnlyCollection<InviteInfo> Invites => invites.Values;
    public InviteInfo? Invite(ulong id) => invites.GetValueOrDefault(id);
    public bool CanInvite(ulong friend) => InvitesAvailable && Playing && friends.ContainsKey(friend);
    public bool CanAskToJoin(ulong friend) => InvitesAvailable && Friend(friend)?.JoinTarget != null;

    internal void SetPlaying(bool playing) {
        if (Playing == playing) return;
        Playing = playing; Changed?.Invoke();
    }

    // Each returns the words to show now; the answer follows as InviteNotice.
    public string Accept(ulong id) {
        if (!invites.TryGetValue(id, out var invite)) return InviteText.Expired;
        if (!InvitesAvailable) return InviteText.NotReady;
        var requestId = act!(InviteActionKind.Accept, id, "");
        if (requestId == 0) return InviteText.NotNow;
        asked[requestId] = (InviteActionKind.Accept, invite.Name, invite.Sender, invite, true);
        invites.Remove(id); Changed?.Invoke();
        return InviteText.Accepting(invite);
    }

    public void Decline(ulong id) {
        if (invites.Remove(id)) Changed?.Invoke();
    }

    public string InviteFriend(ulong friend) {
        var f = Friend(friend);
        if (f == null || !InvitesAvailable) return InviteText.NotReady;
        if (!Playing) return InviteText.NotPlaying;
        var requestId = act!(InviteActionKind.SendInvite, friend, InviteText.Message);
        if (requestId == 0) return InviteText.NotNow;
        // Online in Civ13 sees it there; otherwise Discord holds it for them.
        asked[requestId] = (InviteActionKind.SendInvite, f.Name, friend, null, f.Online && f.JoinTarget != null);
        return InviteText.Inviting(f.Name);
    }

    public string AskToJoin(ulong friend) {
        var f = Friend(friend);
        if (f == null || !InvitesAvailable) return InviteText.NotReady;
        if (f.JoinTarget == null) return InviteText.GameEnded(f.Name);
        var requestId = act!(InviteActionKind.AskToJoin, friend, "");
        if (requestId == 0) return InviteText.NotNow;
        asked[requestId] = (InviteActionKind.AskToJoin, f.Name, friend, null, true);
        return InviteText.Asking(f.Name);
    }

    public bool IsTicketSender(ulong id) => ticketSenders.Contains(id);
    public IReadOnlyList<DirectMessage> Conversation(ulong id) => conversations.TryGetValue(id, out var lines) ? lines : [];
    public int Unread(ulong id) => unread.GetValueOrDefault(id);
    public FriendInfo? Friend(ulong id) => friends.GetValueOrDefault(id);
    // Everyone the player has messages with, friends or not (a bot, for one).
    public IEnumerable<ulong> Contacts => friends.Keys.Union(conversations.Keys);

    public void MarkRead(ulong id) {
        if (unread.Remove(id)) Changed?.Invoke();
    }
    public bool SignIn() => request(SocialMode.MayAsk);
    public bool SignOut() => request(SocialMode.SignOut);

    // Queues a message; false when it cannot be sent now (not signed in, too
    // long, or the companion is busy). The outgoing copy appears once Discord
    // echoes it back as a created message.
    public bool Send(ulong to, string text) {
        if (State != SocialState.Ready || to == 0 || !SocialWire.ValidDm(text)) return false;
        var id = send(to, text);
        if (id == 0) return false;
        pending[id] = (to, text);
        return true;
    }

    internal void Apply(SocialUpdate update) {
        switch (update) {
            case SocialStatusUpdate status:
                State = status.State;
                if (status.State == SocialState.Ready) { Self = status.Self; SelfName = status.Name; }
                else if (status.State is SocialState.Off or SocialState.SignedOut or SocialState.Unsupported) {
                    Self = 0; SelfName = ""; friends.Clear(); conversations.Clear(); unread.Clear(); pending.Clear();
                    invites.Clear(); asked.Clear();
                }
                break;
            case InviteUpdate i: {
                // One per sender and kind: the newer replaces the older.
                foreach (var old in invites.Values.Where(v => v.Sender == i.Invite.Sender && v.Kind == i.Invite.Kind).ToList()) invites.Remove(old.Id);
                invites[i.Invite.Id] = i.Invite;
                while (invites.Count > MaxInvites) invites.Remove(invites.Keys.First());
                Changed?.Invoke();
                InviteArrived?.Invoke(i.Invite);
                return;
            }
            case InviteRemovedUpdate r: invites.Remove(r.Id); break;
            case InviteResultUpdate result:
                if (asked.Remove(result.Request, out var what)) {
                    // A friend whose party went away since: their game has ended.
                    var gone = what.Action == InviteActionKind.AskToJoin && Friend(what.Friend)?.JoinTarget == null;
                    InviteNotice?.Invoke(InviteText.Outcome(what.Action, what.Name, what.Invite, result.Outcome, what.Reachable, gone));
                }
                break;
            case FriendUpdate f: friends[f.Friend.Id] = f.Friend; break;
            case FriendRemovedUpdate r: friends.Remove(r.Id); break;
            case DirectMessageResult result:
                if (pending.Remove(result.Request, out var sent) && !result.Ok) SendFailed?.Invoke(sent.To, sent.Text);
                break;
            case DirectMessageUpdate dm: {
                var m = dm.Message;
                if (!conversations.TryGetValue(m.Other, out var lines)) conversations[m.Other] = lines = [];
                // Discord may report a message twice (a send and its echo).
                if (lines.Any(l => l.Author == m.Author && l.Sent == m.Sent && l.Text == m.Text)) break;
                lines.Add(m);
                if (lines.Count > MaxLines) lines.RemoveRange(0, lines.Count - MaxLines);
                if (!m.Outgoing) {
                    unread[m.Other] = unread.GetValueOrDefault(m.Other) + 1;
                    if (ticketSenders.Contains(m.Author)) TicketNotice?.Invoke(m);
                }
                break;
            }
        }
        Changed?.Invoke();
    }

    // The companion went away: nothing social is available for this session.
    internal void Unavailable() {
        if (State == SocialState.Unsupported) return;
        Apply(new SocialStatusUpdate(SocialState.Unsupported, 0, ""));
    }
}

// The words for invites and Ask to Join, kept here so tests can check them.
public static class InviteText {
    // The short plain message sent with an invite.
    public const string Message = "Join me in Civ13!";
    public const string Expired = "That invite has expired.";
    public const string NotReady = "Sign in with Discord in Friends first.";
    public const string NotNow = "Could not reach Discord right now. Try again in a moment.";
    public const string NotPlaying = "Join a server first, then invite friends to it.";
    // Discord opened the launcher for a join, but the age question is not answered yes.
    public const string StartedForJoinWithoutAge =
        "Discord opened Civ13 to join a friend, but Discord features are off until you answer the age question: click Discord at the bottom. " +
        "Or pick the server and press Join.";
    public const string StartedForJoinWithoutCompanion =
        "Discord opened Civ13 to join a friend, but \"Show Join button on Discord\" is off here, so the join cannot arrive. " +
        "Turn it on, or pick the server and press Join.";

    private static string Where(InviteInfo invite) => invite.JoinTarget is { } t ? "Civ13 on " + t.Target.Name : "Civ13";
    public static string Incoming(InviteInfo invite) => invite.Kind == InviteKind.JoinRequest
        ? invite.Name + " asks to join you"
        : invite.Name + " invited you to " + Where(invite);
    public static string Accepting(InviteInfo invite) => invite.Kind == InviteKind.JoinRequest
        ? "Letting " + invite.Name + " join you..."
        : "Accepting " + invite.Name + "'s invite...";
    public static string Inviting(string name) => "Inviting " + name + "...";
    public static string Asking(string name) => "Asking " + name + " to let you join...";
    public static string GameEnded(string name) => name + "'s game has ended; there is nothing to join right now.";
    public static string ClosedGame(string name) => name + " will see the invite in Discord; Discord opens Civ13 for them if it is closed.";

    public static string Outcome(InviteActionKind action, string name, InviteInfo? invite, InviteOutcome outcome, bool reachable, bool gameEnded) {
        if (outcome == InviteOutcome.SignedOut) return "Discord is reconnecting. Try again in a moment.";
        return action switch {
            InviteActionKind.Accept when invite?.Kind == InviteKind.JoinRequest => outcome switch {
                InviteOutcome.Done => name + " can join you now: Discord sends them an invite.",
                InviteOutcome.Gone => Expired,
                _ => "Discord did not send your answer to " + name + ".",
            },
            InviteActionKind.Accept => outcome switch {
                InviteOutcome.Done => "Joining " + name + "'s game...",
                InviteOutcome.Gone => Expired,
                _ => "Discord could not accept " + name + "'s invite. It may have expired.",
            },
            InviteActionKind.SendInvite => outcome == InviteOutcome.Done
                ? reachable ? "Invite sent to " + name + "." : ClosedGame(name)
                : "Discord did not send the invite to " + name + ".",
            _ => outcome == InviteOutcome.Done
                ? "Asked " + name + " to let you join. You join when they accept."
                : gameEnded ? GameEnded(name) : "Discord did not send your request to " + name + ".",
        };
    }
}
