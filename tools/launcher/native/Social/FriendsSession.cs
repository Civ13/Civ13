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
//
// With the relations extension it also holds pending friend requests and
// blocks, and sends friend requests, accept, decline, cancel, remove, block and
// unblock. Ignore is the launcher's own (IgnoreList). Outgoing messages have a
// state of their own: waiting while Discord reconnects (at most MaxQueued, in
// memory only), sending, or not sent with Retry.
public sealed class FriendsSession {
    public const int MaxInvites = 16;
    public const int MaxLines = 100;
    // Outgoing messages waiting for Discord, and every unsent line kept.
    public const int MaxQueued = 20, MaxOutbox = 40;
    // A message waits this long for Discord to reconnect, then is not sent.
    public static readonly TimeSpan QueueTimeout = TimeSpan.FromMinutes(2);
    private readonly Dictionary<ulong, FriendInfo> friends = [];
    private readonly Dictionary<ulong, List<DirectMessage>> conversations = [];
    private readonly Dictionary<ulong, int> unread = [];
    // Request id to the outbox line it sends.
    private readonly Dictionary<ulong, ulong> pending = [];
    private readonly List<Outgoing> outbox = [];
    private ulong nextLocal;
    private readonly HashSet<ulong> ticketSenders;
    private readonly Func<SocialMode, bool> request;
    private readonly Func<ulong, string, ulong> send;
    private readonly Func<InviteActionKind, ulong, string, ulong>? act;
    private readonly Func<RelationActionKind, ulong, string, ulong>? relate;
    private readonly IgnoreList ignored;
    private readonly TimeProvider clock;
    private readonly Dictionary<ulong, RelationInfo> relations = [];
    // What each outstanding relation request was for, to word its answer.
    private readonly Dictionary<ulong, (RelationActionKind Action, ulong Target, string Name)> relating = [];
    private bool loaded, forgetting;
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
    // The outcome of a friend request, remove, block or the like, in words.
    public event Action<string>? RelationNotice;

    // act is null for a companion without the invites extension, relate for
    // one without the relations extension.
    internal FriendsSession(IEnumerable<ulong> ticketSenders, Func<SocialMode, bool> request, Func<ulong, string, ulong> send,
        Func<InviteActionKind, ulong, string, ulong>? act = null, Func<RelationActionKind, ulong, string, ulong>? relate = null,
        IgnoreList? ignored = null, TimeProvider? clock = null) {
        this.ticketSenders = [.. ticketSenders];
        this.request = request; this.send = send; this.act = act; this.relate = relate;
        this.ignored = ignored ?? new IgnoreList(); this.clock = clock ?? TimeProvider.System;
    }

    // What the friends list shows: nothing (signed out), a loading line, a
    // failure with Retry, or the friends. Loading lasts until the companion's
    // first full list (relations extension) or Ready (older companions); a
    // reconnect keeps showing the friends already known.
    public FriendsView View => State switch {
        SocialState.Failed => FriendsView.LoadFailed,
        SocialState.Ready when loaded => FriendsView.Shown,
        SocialState.Ready or SocialState.SigningIn or SocialState.Connecting => friends.Count > 0 && loaded ? FriendsView.Shown : FriendsView.Loading,
        _ => FriendsView.None,
    };
    // Retry after "Couldn't load friends": sign in again (a saved sign-in first).
    public bool Retry() => request(SocialMode.MayAsk);

    public bool RelationsAvailable => relate != null && State == SocialState.Ready;
    public RelationInfo? Relation(ulong id) => relations.GetValueOrDefault(id);
    // Pending requests both ways; incoming ones from ignored users are hidden.
    public IEnumerable<RelationInfo> Requests => relations.Values
        .Where(r => !r.Blocked && (r.Outgoing || (r.Incoming && !ignored.Contains(r.Id))))
        .OrderByDescending(r => r.Incoming).ThenBy(r => r.Name, StringComparer.CurrentCultureIgnoreCase);
    public bool IsBlocked(ulong id) => relations.GetValueOrDefault(id)?.Blocked == true;
    public bool IsIgnored(ulong id) => ignored.Contains(id);
    // A relation request for this user is waiting for Discord's answer.
    public bool Busy(ulong id) => relating.Values.Any(r => r.Target == id);
    public string NameOf(ulong id) => Friend(id)?.Name ?? Relation(id)?.Name ?? outbox.FirstOrDefault(o => o.To == id)?.Name ??
        (IsTicketSender(id) ? "Civ13 tickets" : "Discord user");
    public ContactGroup Group(ulong id) {
        if (IsBlocked(id)) return ContactGroup.Blocked;
        var f = Friend(id);
        return f == null ? ContactGroup.Other : f.DiscordFriend ? ContactGroup.Discord : ContactGroup.Civ13;
    }

    // Friend requests by Discord username, or for someone already listed.
    public string AddFriend(string username, bool discord) {
        var name = username.Trim().TrimStart('@');
        if (!SocialWire.ValidUsername(name)) return RelationText.BadUsername;
        return Relate(discord ? RelationActionKind.AddDiscordFriendByName : RelationActionKind.AddGameFriendByName, 0, name, name);
    }
    // A Discord friend becomes a Civ13 friend too, or a Civ13 friend is added on Discord.
    public bool CanAddCiv13Friend(ulong id) => RelationsAvailable && Friend(id) is { DiscordFriend: true, GameFriend: false } && !Busy(id) &&
        Relation(id)?.Game is not RelationType.PendingOutgoing;
    public bool CanAddDiscordFriend(ulong id) => RelationsAvailable && Friend(id) is { DiscordFriend: false, Provisional: false } && !Busy(id) &&
        Relation(id)?.Discord is not RelationType.PendingOutgoing;
    public string AddCiv13Friend(ulong id) => Relate(RelationActionKind.AddGameFriend, id);
    public string AddDiscordFriend(ulong id) => Relate(RelationActionKind.AddDiscordFriend, id);
    public string AcceptRequest(ulong id) => Relate(RelationActionKind.Accept, id);
    public string DeclineRequest(ulong id) => Relate(RelationActionKind.Decline, id);
    public string CancelRequest(ulong id) => Relate(RelationActionKind.Cancel, id);
    public string RemoveFriend(ulong id) => Relate(RelationActionKind.Remove, id);
    public string Block(ulong id) => Relate(RelationActionKind.Block, id);
    public string Unblock(ulong id) => Relate(RelationActionKind.Unblock, id);

    private string Relate(RelationActionKind action, ulong target, string username = "", string? shown = null) {
        var name = shown ?? NameOf(target);
        if (!RelationsAvailable) return InviteText.NotReady;
        if (target != 0 && Busy(target)) return RelationText.Busy(name);
        var requestId = relate!(action, target, username);
        if (requestId == 0) return InviteText.NotNow;
        relating[requestId] = (action, target, name);
        Changed?.Invoke();
        return RelationText.Working(action, name);
    }

    // Ignore and Unignore: the launcher's own, saved in discord-ignored.json.
    public string SetIgnored(ulong id, bool value) {
        if (id == 0) return "";
        var saved = ignored.Set(id, value);
        if (value) unread.Remove(id);
        Changed?.Invoke();
        var name = NameOf(id);
        return (value ? RelationText.Ignored(name) : RelationText.Unignored(name)) + (saved ? "" : RelationText.NotSaved);
    }

    // Blocked either way (Discord reports a block as the relationship type):
    // nothing can be sent. Ticket replies are answered in the ticket thread.
    public bool CanMessage(ulong id) => id != 0 && !IsBlocked(id) && !IsTicketSender(id);
    public string ConversationNote(ulong id) =>
        Friend(id)?.Provisional == true || Relation(id)?.Provisional == true ? RelationText.StaysInCiv13 : RelationText.SyncsWithDiscord;
    public IReadOnlyList<OutgoingMessage> Outbox(ulong id) => outbox.Where(o => o.To == id).Select(o => o.Snapshot()).ToList();
    public int Queued => outbox.Count(o => o.State == OutgoingState.Waiting);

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
    // Everyone the player has messages with, friends or not (a bot, for one),
    // and blocked users, so they can be unblocked.
    public IEnumerable<ulong> Contacts => friends.Keys.Union(conversations.Keys).Union(outbox.Select(o => o.To))
        .Union(relations.Values.Where(r => r.Blocked).Select(r => r.Id));

    public void MarkRead(ulong id) {
        if (unread.Remove(id)) Changed?.Invoke();
    }
    public bool SignIn() => request(SocialMode.MayAsk);
    // The player's own sign-out forgets everything, unsent messages too.
    public bool SignOut() {
        var asked = request(SocialMode.SignOut);
        forgetting |= asked;
        return asked;
    }

    // Sends a message, or queues it while Discord connects or reconnects;
    // false when it cannot be taken at all (signed out, blocked, too long, or
    // MaxQueued already waiting). It shows as an outgoing line with its state
    // until Discord echoes it back.
    public bool Send(ulong to, string text) {
        if (!CanMessage(to) || !SocialWire.ValidDm(text)) return false;
        var now = State == SocialState.Ready;
        if (!now && (!Reconnecting || Queued >= MaxQueued)) return false;
        var line = new Outgoing(++nextLocal, to, NameOf(to), text, clock.GetUtcNow());
        outbox.Add(line);
        Trim();
        if (now) Dispatch(line);
        Changed?.Invoke();
        return true;
    }
    private bool Reconnecting => State is SocialState.Connecting or SocialState.SigningIn;

    // Sends a "Not sent" line again with the same text: now when Discord is
    // ready, or waiting while it reconnects.
    public bool RetryMessage(ulong local) {
        var line = outbox.FirstOrDefault(o => o.Local == local);
        if (line is not { State: OutgoingState.Failed } || !CanMessage(line.To)) return false;
        if (State == SocialState.Ready) Dispatch(line);
        else if (Reconnecting && Queued < MaxQueued) { line.State = OutgoingState.Waiting; line.Queued = clock.GetUtcNow(); }
        else return false;
        Changed?.Invoke();
        return true;
    }
    // Every unsent line to one person, oldest first.
    public int RetryAll(ulong to) => outbox.Where(o => o.To == to && o.State == OutgoingState.Failed).ToList().Count(o => RetryMessage(o.Local));

    // Called with the pump: a message that waited too long is not sent.
    internal void Tick() {
        if (outbox.Count == 0) return;
        var now = clock.GetUtcNow(); var changed = false;
        foreach (var line in outbox.Where(o => o.State == OutgoingState.Waiting && now - o.Queued >= QueueTimeout)) {
            line.State = OutgoingState.Failed; changed = true;
        }
        if (changed) Changed?.Invoke();
    }

    private void Dispatch(Outgoing line) {
        var id = CanMessage(line.To) ? send(line.To, line.Text) : 0;
        if (id == 0) { line.State = OutgoingState.Failed; return; }
        line.State = OutgoingState.Sending;
        pending[id] = line.Local;
    }
    // Keeps the outbox bounded: the oldest unsent lines go first.
    private void Trim() {
        while (outbox.Count > MaxOutbox) {
            var old = outbox.FirstOrDefault(o => o.State == OutgoingState.Failed) ?? outbox[0];
            outbox.Remove(old);
        }
    }
    // Discord is gone for now: waiting and sending lines are not sent.
    private void GiveUp() {
        foreach (var line in outbox.Where(o => o.State != OutgoingState.Failed)) line.State = OutgoingState.Failed;
        pending.Clear();
    }

    internal void Apply(SocialUpdate update) {
        switch (update) {
            case SocialStatusUpdate status:
                State = status.State;
                if (status.State == SocialState.Ready) {
                    Self = status.Self; SelfName = status.Name;
                    if (relate == null) loaded = true; // An older companion sends no marker.
                    foreach (var line in outbox.Where(o => o.State == OutgoingState.Waiting).ToList()) Dispatch(line);
                } else if (status.State is SocialState.Off or SocialState.SignedOut or SocialState.Unsupported) {
                    Self = 0; SelfName = ""; friends.Clear(); conversations.Clear(); unread.Clear();
                    invites.Clear(); asked.Clear(); relations.Clear(); relating.Clear(); loaded = false;
                    GiveUp();
                    // Signed out by the player (or Discord turned off): unsent lines go too.
                    if (forgetting || status.State == SocialState.Off) outbox.Clear();
                    if (status.State != SocialState.Unsupported) forgetting = false;
                } else if (status.State == SocialState.Failed) {
                    GiveUp(); relating.Clear();
                }
                break;
            case InviteUpdate i: {
                // Hidden for an ignored sender: no line, no footer notice.
                if (ignored.Contains(i.Invite.Sender)) return;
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
            case RelationUpdate r:
                if (r.Relation.Gone) relations.Remove(r.Relation.Id);
                else relations[r.Relation.Id] = r.Relation;
                break;
            case RelationsLoadedUpdate: loaded = true; break;
            case RelationResultUpdate result:
                if (relating.Remove(result.Request, out var did))
                    RelationNotice?.Invoke(RelationText.Outcome(did.Action, did.Name, result.Outcome));
                break;
            case DirectMessageResult result: {
                if (!pending.Remove(result.Request, out var local)) break;
                var line = outbox.FirstOrDefault(o => o.Local == local);
                if (line == null) break;
                if (!result.Ok) {
                    line.State = OutgoingState.Failed;
                    SendFailed?.Invoke(line.To, line.Text);
                    break;
                }
                outbox.Remove(line);
                // Shown as sent until Discord's echo replaces it.
                if (!conversations.TryGetValue(line.To, out var shown)) conversations[line.To] = shown = [];
                if (!shown.TakeLast(5).Any(l => l.Outgoing && !l.Local && l.Text == line.Text)) {
                    shown.Add(new DirectMessage(Self, line.To, clock.GetUtcNow(), true, false, line.Text, true));
                    if (shown.Count > MaxLines) shown.RemoveRange(0, shown.Count - MaxLines);
                }
                break;
            }
            case DirectMessageUpdate dm: {
                var m = dm.Message;
                // An ignored user's new messages are hidden and raise nothing.
                if (!m.Outgoing && ignored.Contains(m.Author)) return;
                if (!conversations.TryGetValue(m.Other, out var lines)) conversations[m.Other] = lines = [];
                // Discord may report a message twice (a send and its echo).
                if (lines.Any(l => l.Author == m.Author && l.Sent == m.Sent && l.Text == m.Text)) break;
                if (m.Outgoing) {
                    // The echo of a line sent from here: it replaces the local copy.
                    var copy = lines.FindIndex(l => l.Local && l.Text == m.Text);
                    if (copy >= 0) { lines[copy] = m; break; }
                    var sending = outbox.FirstOrDefault(o => o.To == m.Other && o.State == OutgoingState.Sending && o.Text == m.Text);
                    if (sending != null) {
                        outbox.Remove(sending);
                        foreach (var key in pending.Where(p => p.Value == sending.Local).Select(p => p.Key).ToList()) pending.Remove(key);
                    }
                }
                lines.Add(m);
                if (lines.Count > MaxLines) lines.RemoveRange(0, lines.Count - MaxLines);
                if (!m.Outgoing) {
                    unread[m.Other] = unread.GetValueOrDefault(m.Other) + 1;
                    if (ticketSenders.Contains(m.Author)) TicketNotice?.Invoke(m);
                }
                break;
            }
            case DirectMessageModerationUpdate dm: {
                var m = dm.Message;
                if (!m.Outgoing && ignored.Contains(m.Author)) return;
                conversations.TryGetValue(m.Other, out var lines);
                var existing = lines?.FindIndex(l => l.MessageId == m.MessageId) ?? -1;
                if (m.Moderation == ModerationAction.Hide) {
                    if (lines != null && existing >= 0) {
                        lines.RemoveAt(existing);
                        if (!m.Outgoing && unread.TryGetValue(m.Other, out var count) && count > 0) {
                            if (count == 1) unread.Remove(m.Other);
                            else unread[m.Other] = count - 1;
                        }
                    }
                    break;
                }
                if (lines == null) conversations[m.Other] = lines = [];
                if (existing >= 0) {
                    lines[existing] = m;
                    break;
                }
                if (m.Outgoing) {
                    var copy = lines.FindIndex(l => l.Local && l.Text == m.Text);
                    if (copy >= 0) { lines[copy] = m; break; }
                    var sending = outbox.FirstOrDefault(o => o.To == m.Other && o.State == OutgoingState.Sending && o.Text == m.Text);
                    if (sending != null) {
                        outbox.Remove(sending);
                        foreach (var key in pending.Where(p => p.Value == sending.Local).Select(p => p.Key).ToList()) pending.Remove(key);
                    }
                }
                lines.Add(m);
                if (lines.Count > MaxLines) lines.RemoveRange(0, lines.Count - MaxLines);
                if (!m.Outgoing) {
                    unread[m.Other] = unread.GetValueOrDefault(m.Other) + 1;
                    if (m.Moderation == ModerationAction.Show && ticketSenders.Contains(m.Author)) TicketNotice?.Invoke(m);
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

public enum FriendsView { None, Loading, LoadFailed, Shown }
// Where a contact is listed: Discord friends, Civ13 friends (game friends who
// are not Discord friends, provisional accounts among them), others with
// messages, and blocked users.
public enum ContactGroup { Discord, Civ13, Other, Blocked }
public enum OutgoingState { Waiting, Sending, Failed }
public sealed record OutgoingMessage(ulong Local, ulong To, string Text, OutgoingState State, DateTimeOffset Queued);

internal sealed class Outgoing(ulong local, ulong to, string name, string text, DateTimeOffset queued) {
    public ulong Local { get; } = local;
    public ulong To { get; } = to;
    public string Name { get; } = name;
    public string Text { get; } = text;
    public OutgoingState State { get; set; } = OutgoingState.Waiting;
    public DateTimeOffset Queued { get; set; } = queued;
    public OutgoingMessage Snapshot() => new(Local, To, Text, State, Queued);
}

// The words for friend requests, remove, block, ignore and message states.
public static class RelationText {
    public const string Loading = "Loading friends...";
    public const string LoadFailed = "Couldn't load friends.";
    public const string CantMessage = "You can't message this person.";
    public const string SyncsWithDiscord = "This conversation syncs with Discord.";
    public const string StaysInCiv13 = "This conversation stays in Civ13.";
    public const string Waiting = "Waiting to send";
    public const string Sending = "Sending...";
    public const string NotSent = "Not sent";
    public const string QueueFull = "Too many messages are waiting to send. Wait until Discord reconnects.";
    public const string BadUsername = "Type a Discord username: 2 to 32 letters, numbers, dots or underscores, without spaces.";
    public const string NotSaved = " Could not save this, so it lasts until you close Civ13.";

    public static string Request(RelationInfo r) => r.Incoming
        ? r.Name + (r.Discord == RelationType.PendingIncoming ? " wants to be your Discord friend" : " wants to be your Civ13 friend")
        : "Friend request sent to " + r.Name + (r.Discord == RelationType.PendingOutgoing ? " (Discord)" : " (Civ13)");
    public static string Busy(string name) => "Still waiting for Discord about " + name + ".";
    public static string Ignored(string name) => "Ignoring " + name + ": their messages, invites and friend requests are hidden in Civ13. Discord is not told.";
    public static string Unignored(string name) => "No longer ignoring " + name + ".";
    public static string ConfirmRemove(string name, bool discordFriend) => discordFriend
        ? "Remove " + name + " from your friends? This also removes them as a friend on Discord."
        : "Remove " + name + " from your Civ13 friends?";
    public static string ConfirmBlock(string name) =>
        "Block " + name + "? They are removed from your friends and can't message you, on Discord too.";

    public static string Working(RelationActionKind action, string name) => action switch {
        RelationActionKind.Accept => "Accepting " + name + "'s friend request...",
        RelationActionKind.Decline => "Declining " + name + "'s friend request...",
        RelationActionKind.Cancel => "Cancelling your friend request to " + name + "...",
        RelationActionKind.Remove => "Removing " + name + "...",
        RelationActionKind.Block => "Blocking " + name + "...",
        RelationActionKind.Unblock => "Unblocking " + name + "...",
        RelationActionKind.AddDiscordFriend or RelationActionKind.AddDiscordFriendByName => "Sending a Discord friend request to " + name + "...",
        _ => "Sending a Civ13 friend request to " + name + "...",
    };

    public static string Outcome(RelationActionKind action, string name, RelationOutcome outcome) {
        if (outcome == RelationOutcome.SignedOut) return "Discord is reconnecting. Try again in a moment.";
        if (outcome == RelationOutcome.Gone)
            return action == RelationActionKind.Remove ? name + " is not on your friends list any more." : "That friend request is no longer there.";
        var done = outcome == RelationOutcome.Done;
        return action switch {
            RelationActionKind.Accept => done ? "You and " + name + " are now friends." : "Discord did not accept " + name + "'s friend request.",
            RelationActionKind.Decline => done ? "Declined " + name + "'s friend request." : "Discord did not decline " + name + "'s friend request.",
            RelationActionKind.Cancel => done ? "Cancelled your friend request to " + name + "." : "Discord did not cancel the friend request to " + name + ".",
            RelationActionKind.Remove => done ? "Removed " + name + " from your friends." : "Discord did not remove " + name + ".",
            RelationActionKind.Block => done ? "Blocked " + name + ". They can't message you." : "Discord did not block " + name + ".",
            RelationActionKind.Unblock => done ? "Unblocked " + name + "." : "Discord did not unblock " + name + ".",
            RelationActionKind.AddGameFriendByName or RelationActionKind.AddDiscordFriendByName => done
                ? "Friend request sent to " + name + "."
                : "Discord did not send the friend request. Check the username \"" + name + "\".",
            _ => done ? "Friend request sent to " + name + "." : "Discord did not send the friend request to " + name + ".",
        };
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
