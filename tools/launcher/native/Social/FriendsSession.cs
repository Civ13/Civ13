namespace Civ13.Launcher.Social;

// What the Friends window shows: the companion's social state, friends and
// their presence, and recent direct messages per friend with unread counts.
// Fed from SdkPresence.Pump on the UI thread; nothing here touches the network
// or a file, and nothing is logged. Messages live only in memory and only for
// this launcher session.
public sealed class FriendsSession {
    public const int MaxLines = 100;
    private readonly Dictionary<ulong, FriendInfo> friends = [];
    private readonly Dictionary<ulong, List<DirectMessage>> conversations = [];
    private readonly Dictionary<ulong, int> unread = [];
    private readonly Dictionary<ulong, (ulong To, string Text)> pending = [];
    private readonly HashSet<ulong> ticketSenders;
    private readonly Func<SocialMode, bool> request;
    private readonly Func<ulong, string, ulong> send;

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

    internal FriendsSession(IEnumerable<ulong> ticketSenders, Func<SocialMode, bool> request, Func<ulong, string, ulong> send) {
        this.ticketSenders = [.. ticketSenders];
        this.request = request; this.send = send;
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
