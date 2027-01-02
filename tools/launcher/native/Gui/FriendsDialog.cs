using System.Drawing;
using System.Windows.Forms;
using Civ13.Launcher.Social;

namespace Civ13.Launcher.Gui;

// Friends (footer "Friends"): who is online and where, Join for a friend in a
// listed Civ13 server, and a simple direct-message view per friend. Shown only
// when the Social SDK companion declares friends and messages; it signs in with
// the player's own Discord account inside the companion, never in the launcher.
// Messages stay in memory for this launcher session and are not logged.
// With the invites extension: incoming invites and Ask-to-Join requests with
// Accept / Decline, and Invite / Ask to join for the selected friend.
// With the relations extension: friend requests (Accept / Decline / Cancel),
// Add friend, Remove friend and Block, with a confirmation for Remove and
// Block. Ignore is the launcher's own. Discord friends and Civ13 friends are
// listed in groups of their own. Unsent messages show "Waiting to send" or
// "Not sent" with Retry.
internal sealed class FriendsDialog : Form {
    private readonly FriendsSession social;
    private readonly Action<JoinIntent> join;
    private readonly Label status = new() { AutoSize = true, MaximumSize = new Size(620, 0), Margin = new Padding(3, 4, 0, 6) };
    private readonly Button signIn = new() { Text = "Sign in with Discord", AutoSize = true };
    private readonly FlowLayoutPanel loadPanel = new() { AutoSize = true, WrapContents = false, Margin = new Padding(0), Visible = false };
    private readonly Label loadLabel = new() { AutoSize = true, Margin = new Padding(3, 7, 6, 0) };
    private readonly Button retryLoad = new() { Text = "Retry", AutoSize = true, Visible = false };
    private readonly ListView list = new() {
        View = View.Details, FullRowSelect = true, MultiSelect = false, HideSelection = false, Width = 620, Height = 200
    };
    private readonly Button joinButton = new() { Text = "Join", AutoSize = true, Enabled = false };
    private readonly Button inviteButton = new() { Text = "Invite", AutoSize = true, Enabled = false, Visible = false };
    private readonly Button askButton = new() { Text = "Ask to join", AutoSize = true, Enabled = false, Visible = false };
    private readonly FlowLayoutPanel manage = new() { AutoSize = true, WrapContents = false, Margin = new Padding(0), Visible = false };
    private readonly Button addFriend = new() { Text = "Add friend...", AutoSize = true, Visible = false };
    private readonly Button befriend = new() { Text = "Add as Civ13 friend", AutoSize = true, Visible = false };
    private readonly Button removeButton = new() { Text = "Remove friend", AutoSize = true, Enabled = false, Visible = false };
    private readonly Button blockButton = new() { Text = "Block", AutoSize = true, Enabled = false, Visible = false };
    private readonly Button ignoreButton = new() { Text = "Ignore", AutoSize = true, Enabled = false };
    private readonly FlowLayoutPanel invitesPanel = new() { FlowDirection = FlowDirection.TopDown, AutoSize = true, WrapContents = false, Margin = new Padding(0), Visible = false };
    private readonly ListView invitesList = new() {
        View = View.Details, FullRowSelect = true, MultiSelect = false, HideSelection = false, Width = 620, Height = 72,
        HeaderStyle = ColumnHeaderStyle.None
    };
    private readonly Button acceptButton = new() { Text = "Accept", AutoSize = true, Enabled = false };
    private readonly Button declineButton = new() { Text = "Decline", AutoSize = true, Enabled = false };
    private readonly FlowLayoutPanel requestsPanel = new() { FlowDirection = FlowDirection.TopDown, AutoSize = true, WrapContents = false, Margin = new Padding(0), Visible = false };
    private readonly ListView requestsList = new() {
        View = View.Details, FullRowSelect = true, MultiSelect = false, HideSelection = false, Width = 620, Height = 72,
        HeaderStyle = ColumnHeaderStyle.None
    };
    private readonly Button acceptRequest = new() { Text = "Accept", AutoSize = true, Enabled = false };
    private readonly Button declineRequest = new() { Text = "Decline", AutoSize = true, Enabled = false };
    private readonly Button cancelRequest = new() { Text = "Cancel request", AutoSize = true, Enabled = false };
    private readonly Label note = new() { AutoSize = true, MaximumSize = new Size(620, 0), Margin = new Padding(3, 6, 0, 2) };
    private readonly TextBox history = new() { Multiline = true, ReadOnly = true, ScrollBars = ScrollBars.Vertical, Width = 620, Height = 170 };
    private readonly FlowLayoutPanel unsentPanel = new() { AutoSize = true, WrapContents = false, Margin = new Padding(0), Visible = false };
    private readonly Label unsentLabel = new() { AutoSize = true, Margin = new Padding(3, 7, 6, 0) };
    private readonly Button retrySend = new() { Text = "Retry", AutoSize = true };
    private readonly TextBox input = new() { Width = 540, MaxLength = 200, PlaceholderText = MessagePlaceholder };
    private readonly Button send = new() { Text = "Send", AutoSize = true, Enabled = false };
    private readonly Label hint = new() { AutoSize = true, MaximumSize = new Size(620, 0), Margin = new Padding(3, 4, 0, 0) };
    private const string MessagePlaceholder = "Message (200 characters at most)";
    private ulong selected;
    // Whose default hint is showing: a refresh keeps an outcome (sent, failed) in place.
    private ulong? hinted;
    private bool refreshing;
    private Font? groupFont;

    public FriendsDialog(FriendsSession social, Action<JoinIntent> join) {
        this.social = social; this.join = join;
        Text = "Friends";
        FormBorderStyle = FormBorderStyle.FixedDialog;
        MaximizeBox = false; MinimizeBox = true;
        StartPosition = FormStartPosition.CenterParent;
        AutoSize = true; AutoSizeMode = AutoSizeMode.GrowAndShrink;
        list.Columns.Add("Friend", 170); list.Columns.Add("Status", 80); list.Columns.Add("Playing", 290); list.Columns.Add("Unread", 60);
        var layout = new FlowLayoutPanel { FlowDirection = FlowDirection.TopDown, AutoSize = true, WrapContents = false, Padding = new Padding(10) };
        var top = new FlowLayoutPanel { AutoSize = true, WrapContents = false, Margin = new Padding(0) };
        top.Controls.Add(status); top.Controls.Add(signIn);
        loadPanel.Controls.Add(loadLabel); loadPanel.Controls.Add(retryLoad);
        invitesList.Columns.Add("Invite", 596);
        var answers = new FlowLayoutPanel { AutoSize = true, WrapContents = false, Margin = new Padding(0) };
        answers.Controls.Add(acceptButton); answers.Controls.Add(declineButton);
        invitesPanel.Controls.Add(new Label { Text = "Invites and join requests:", AutoSize = true, Margin = new Padding(3, 4, 0, 2) });
        invitesPanel.Controls.Add(invitesList); invitesPanel.Controls.Add(answers);
        requestsList.Columns.Add("Request", 596);
        var requestAnswers = new FlowLayoutPanel { AutoSize = true, WrapContents = false, Margin = new Padding(0) };
        requestAnswers.Controls.AddRange([acceptRequest, declineRequest, cancelRequest]);
        requestsPanel.Controls.Add(new Label { Text = "Friend requests:", AutoSize = true, Margin = new Padding(3, 4, 0, 2) });
        requestsPanel.Controls.Add(requestsList); requestsPanel.Controls.Add(requestAnswers);
        var actions = new FlowLayoutPanel { AutoSize = true, WrapContents = false, Margin = new Padding(0) };
        actions.Controls.Add(joinButton); actions.Controls.Add(inviteButton); actions.Controls.Add(askButton);
        manage.Controls.AddRange([addFriend, befriend, removeButton, blockButton, ignoreButton]);
        unsentPanel.Controls.Add(unsentLabel); unsentPanel.Controls.Add(retrySend);
        var compose = new FlowLayoutPanel { AutoSize = true, WrapContents = false, Margin = new Padding(0) };
        compose.Controls.Add(input); compose.Controls.Add(send);
        layout.Controls.AddRange([top, invitesPanel, requestsPanel, loadPanel, list, actions, manage, note, history, unsentPanel, compose, hint]);
        Controls.Add(layout);
        AcceptButton = send;

        signIn.Click += (_, _) => {
            var ok = social.State == SocialState.Ready ? social.SignOut() : social.SignIn();
            if (!ok) hint.Text = "The Discord companion is not running right now.";
            else if (social.State != SocialState.Ready) hint.Text = "Discord asks you to allow Civ13 in the Discord app or your browser.";
        };
        retryLoad.Click += (_, _) => { hint.Text = social.Retry() ? "Connecting to Discord again..." : "The Discord companion is not running right now."; };
        list.SelectedIndexChanged += (_, _) => { if (!refreshing) Select(list.SelectedItems.Count == 1 && list.SelectedItems[0].Tag is ulong id ? id : 0); };
        list.DoubleClick += (_, _) => JoinSelected();
        joinButton.Click += (_, _) => JoinSelected();
        inviteButton.Click += (_, _) => { if (selected != 0) hint.Text = social.InviteFriend(selected); };
        askButton.Click += (_, _) => { if (selected != 0) hint.Text = social.AskToJoin(selected); };
        invitesList.SelectedIndexChanged += (_, _) => UpdateAnswers();
        acceptButton.Click += (_, _) => { if (SelectedInvite() is { } id) hint.Text = social.Accept(id); };
        declineButton.Click += (_, _) => { if (SelectedInvite() is { } id) social.Decline(id); };
        requestsList.SelectedIndexChanged += (_, _) => UpdateRequestAnswers();
        acceptRequest.Click += (_, _) => { if (SelectedRequest() is { } id) hint.Text = social.AcceptRequest(id); };
        declineRequest.Click += (_, _) => { if (SelectedRequest() is { } id) hint.Text = social.DeclineRequest(id); };
        cancelRequest.Click += (_, _) => { if (SelectedRequest() is { } id) hint.Text = social.CancelRequest(id); };
        addFriend.Click += (_, _) => AddFriend();
        befriend.Click += (_, _) => {
            if (selected == 0) return;
            hint.Text = social.CanAddCiv13Friend(selected) ? social.AddCiv13Friend(selected) : social.AddDiscordFriend(selected);
        };
        removeButton.Click += (_, _) => RemoveSelected();
        blockButton.Click += (_, _) => BlockSelected();
        ignoreButton.Click += (_, _) => { if (selected != 0) hint.Text = social.SetIgnored(selected, !social.IsIgnored(selected)); };
        retrySend.Click += (_, _) => {
            if (selected == 0) return;
            hint.Text = social.RetryAll(selected) > 0 ? "Sending again..." : "Could not send right now. Try again when Discord is connected.";
        };
        input.TextChanged += (_, _) => UpdateSend();
        send.Click += (_, _) => Send();
        social.Changed += Refresh;
        social.SendFailed += Failed;
        social.InviteNotice += Notice;
        social.RelationNotice += Notice;
        FormClosed += (_, _) => {
            social.Changed -= Refresh; social.SendFailed -= Failed; social.InviteNotice -= Notice; social.RelationNotice -= Notice;
            groupFont?.Dispose();
        };
        Refresh();
    }

    private static string StatusText(FriendInfo f) => f.Status switch {
        FriendStatus.Online => "Online", FriendStatus.Idle => "Idle", FriendStatus.DoNotDisturb => "Busy",
        FriendStatus.Streaming => "Streaming", _ => "Offline"
    };

    private string NameOf(ulong id) => social.NameOf(id);

    private static string GroupTitle(ContactGroup group) => group switch {
        ContactGroup.Discord => "Discord friends",
        ContactGroup.Civ13 => "Civ13 friends",
        ContactGroup.Blocked => "Blocked",
        _ => "Other messages",
    };

    private new void Refresh() {
        if (IsDisposed) return;
        status.Text = social.State switch {
            SocialState.Ready => "Signed in to Discord as " + social.SelfName + ".",
            SocialState.SigningIn => "Signing in to Discord...",
            SocialState.Connecting => "Connecting to Discord...",
            SocialState.SignedOut or SocialState.Off => "Sign in with Discord to see your friends and messages here.",
            SocialState.Failed => "Discord did not connect. Try signing in again.",
            _ => "Friends are not available: the Discord companion is not running."
        };
        signIn.Text = social.State == SocialState.Ready ? "Sign out" : "Sign in with Discord";
        signIn.Enabled = social.State is not (SocialState.Unsupported or SocialState.SigningIn or SocialState.Connecting);
        var view = social.View;
        loadPanel.Visible = view is FriendsView.Loading or FriendsView.LoadFailed;
        loadLabel.Text = view == FriendsView.LoadFailed ? RelationText.LoadFailed : RelationText.Loading;
        retryLoad.Visible = view == FriendsView.LoadFailed;
        refreshing = true;
        list.BeginUpdate();
        list.Items.Clear();
        if (view is FriendsView.Shown or FriendsView.LoadFailed) {
            // Grouped: Discord friends, Civ13 friends, others with messages, blocked.
            var rows = social.Contacts
                .Select(id => (Id: id, Friend: social.Friend(id), Group: social.Group(id)))
                .OrderBy(r => r.Group)
                .ThenByDescending(r => social.Unread(r.Id) > 0)
                .ThenByDescending(r => r.Friend?.JoinTarget != null)
                .ThenByDescending(r => r.Friend?.Online == true)
                .ThenBy(r => NameOf(r.Id), StringComparer.CurrentCultureIgnoreCase)
                .ToList();
            foreach (var group in rows.GroupBy(r => r.Group)) {
                list.Items.Add(new ListViewItem([GroupTitle(group.Key) + " (" + group.Count() + ")", "", "", ""]) {
                    Font = groupFont ??= new Font(list.Font, FontStyle.Bold)
                });
                foreach (var (id, friend, _) in group) {
                    var unread = social.Unread(id);
                    var label = NameOf(id) + (friend?.Provisional == true ? " (Civ13 only)" : "") + (social.IsIgnored(id) ? " (ignored)" : "");
                    var item = new ListViewItem([label, friend == null ? "" : StatusText(friend), friend?.Place ?? "", unread > 0 ? unread.ToString() : ""]) { Tag = id };
                    if (id == selected) item.Selected = true;
                    list.Items.Add(item);
                }
            }
        }
        list.EndUpdate();
        RefreshInvites();
        RefreshRequests();
        refreshing = false;
        if (selected != 0 && !social.Contacts.Contains(selected)) Select(0);
        else ShowConversation();
    }

    private void RefreshInvites() {
        var keep = SelectedInvite();
        invitesPanel.Visible = social.InvitesAvailable && social.Invites.Count > 0;
        invitesList.BeginUpdate();
        invitesList.Items.Clear();
        foreach (var invite in social.Invites.Reverse())
            invitesList.Items.Add(new ListViewItem(InviteText.Incoming(invite)) { Tag = invite.Id, Selected = invite.Id == keep });
        if (invitesList.SelectedItems.Count == 0 && invitesList.Items.Count > 0) invitesList.Items[0].Selected = true;
        invitesList.EndUpdate();
        UpdateAnswers();
    }

    private void RefreshRequests() {
        var keep = SelectedRequest();
        var requests = social.RelationsAvailable ? social.Requests.ToList() : [];
        requestsPanel.Visible = requests.Count > 0;
        requestsList.BeginUpdate();
        requestsList.Items.Clear();
        foreach (var r in requests)
            requestsList.Items.Add(new ListViewItem(RelationText.Request(r) + (social.Busy(r.Id) ? " - waiting for Discord" : "")) {
                Tag = r.Id, Selected = r.Id == keep
            });
        if (requestsList.SelectedItems.Count == 0 && requestsList.Items.Count > 0) requestsList.Items[0].Selected = true;
        requestsList.EndUpdate();
        UpdateRequestAnswers();
    }

    private ulong? SelectedInvite() => invitesList.SelectedItems.Count == 1 && invitesList.SelectedItems[0].Tag is ulong id ? id : null;
    private ulong? SelectedRequest() => requestsList.SelectedItems.Count == 1 && requestsList.SelectedItems[0].Tag is ulong id ? id : null;

    private void UpdateAnswers() {
        var any = SelectedInvite() is { } id && social.Invite(id) != null;
        acceptButton.Enabled = declineButton.Enabled = any;
        var request = any && social.Invite(SelectedInvite()!.Value)?.Kind == InviteKind.JoinRequest;
        acceptButton.Text = any && !request ? "Accept and join" : "Accept";
    }

    private void UpdateRequestAnswers() {
        var r = SelectedRequest() is { } id ? social.Relation(id) : null;
        var free = r != null && !social.Busy(r.Id);
        acceptRequest.Enabled = declineRequest.Enabled = free && r!.Incoming;
        cancelRequest.Enabled = free && r!.Outgoing && !r.Incoming;
    }

    private void Notice(string text) {
        if (!IsDisposed) hint.Text = text;
    }

    private void Select(ulong id) {
        selected = id;
        if (id != 0) social.MarkRead(id); // Raises Changed, which refreshes.
        ShowConversation();
    }

    private void ShowConversation() {
        var friend = selected == 0 ? null : social.Friend(selected);
        var target = friend?.JoinTarget;
        joinButton.Enabled = target != null;
        joinButton.Text = target != null ? "Join " + target.Target.Name : "Join";
        inviteButton.Visible = askButton.Visible = social.InvitesAvailable;
        inviteButton.Enabled = friend != null && social.CanInvite(friend.Id);
        askButton.Enabled = friend != null && social.CanAskToJoin(friend.Id);
        UpdateManage(friend);
        if (selected == 0) {
            history.Text = "";
            note.Text = "";
            unsentPanel.Visible = false;
            if (hinted != 0) { hint.Text = "Choose a friend to see your messages."; hinted = 0; }
            UpdateSend(); return;
        }
        var lines = social.Conversation(selected).Select(m => {
            var body = m.Moderation == ModerationAction.Blur ? "[Message hidden by moderation]" : m.Text + (m.Shortened ? " (shortened)" : "");
            return $"[{m.Sent.ToLocalTime():HH:mm}] {(m.Outgoing ? "You" : NameOf(selected))}: {body}";
        }).ToList();
        var outbox = social.Outbox(selected);
        lines.AddRange(outbox.Select(o => $"[{o.Queued.ToLocalTime():HH:mm}] You: {o.Text} ({o.State switch {
            OutgoingState.Waiting => RelationText.Waiting, OutgoingState.Sending => RelationText.Sending, _ => RelationText.NotSent
        }})"));
        history.Text = string.Join(Environment.NewLine, lines);
        history.SelectionStart = history.TextLength; history.ScrollToCaret();
        note.Text = social.IsTicketSender(selected) ? "" : social.ConversationNote(selected) +
            (social.IsIgnored(selected) ? " You ignore this person: their new messages and invites are hidden." : "");
        var failed = outbox.Count(o => o.State == OutgoingState.Failed);
        unsentPanel.Visible = failed > 0;
        unsentLabel.Text = failed == 1 ? "1 message was not sent." : failed + " messages were not sent.";
        if (hinted != selected) {
            hinted = selected;
            hint.Text = social.IsTicketSender(selected)
                ? "Ticket replies from Civ13's bot. Answer in your ticket thread on Discord."
                : social.IsBlocked(selected) ? RelationText.CantMessage
                : "Messages also show in Discord. Only this session's messages are listed here.";
        }
        UpdateSend();
    }

    private void UpdateManage(FriendInfo? friend) {
        var signedIn = social.State == SocialState.Ready;
        var relations = social.RelationsAvailable;
        manage.Visible = signedIn;
        addFriend.Visible = relations;
        var id = selected;
        var busy = id != 0 && social.Busy(id);
        var blocked = id != 0 && social.IsBlocked(id);
        befriend.Visible = id != 0 && (social.CanAddCiv13Friend(id) || social.CanAddDiscordFriend(id));
        befriend.Text = id != 0 && social.CanAddCiv13Friend(id) ? "Add as Civ13 friend" : "Add on Discord";
        removeButton.Visible = blockButton.Visible = relations;
        removeButton.Enabled = !busy && friend != null && (friend.DiscordFriend || friend.GameFriend);
        blockButton.Enabled = !busy && id != 0 && !social.IsTicketSender(id);
        blockButton.Text = blocked ? "Unblock" : "Block";
        ignoreButton.Enabled = id != 0 && !social.IsTicketSender(id);
        ignoreButton.Text = id != 0 && social.IsIgnored(id) ? "Unignore" : "Ignore";
    }

    private void UpdateSend() {
        var canMessage = selected != 0 && social.CanMessage(selected);
        var blocked = selected != 0 && social.IsBlocked(selected);
        input.Enabled = !blocked;
        input.PlaceholderText = blocked ? RelationText.CantMessage : MessagePlaceholder;
        // While Discord reconnects a message waits and is sent once it is back.
        send.Enabled = canMessage && social.State is SocialState.Ready or SocialState.Connecting or SocialState.SigningIn &&
                       input.Text.Trim().Length > 0;
    }

    private void Send() {
        var text = input.Text.Trim();
        if (!send.Enabled) return;
        if (!SocialWire.ValidDm(text)) { hint.Text = "That message is too long or has characters Discord will not take."; return; }
        if (social.Send(selected, text)) {
            input.Clear();
            if (social.State != SocialState.Ready) hint.Text = "Discord is reconnecting. Your message is sent when it is back.";
        } else hint.Text = social.Queued >= FriendsSession.MaxQueued ? RelationText.QueueFull : "Could not send right now. Try again in a moment.";
    }

    private void Failed(ulong to, string text) {
        if (IsDisposed) return;
        hint.Text = "Discord did not deliver your message to " + NameOf(to) + ". Press Retry to send it again.";
    }

    private void AddFriend() {
        using var ask = new Form {
            Text = "Add friend", FormBorderStyle = FormBorderStyle.FixedDialog, MaximizeBox = false, MinimizeBox = false,
            StartPosition = FormStartPosition.CenterParent, AutoSize = true, AutoSizeMode = AutoSizeMode.GrowAndShrink, ShowInTaskbar = false
        };
        var panel = new FlowLayoutPanel { FlowDirection = FlowDirection.TopDown, AutoSize = true, WrapContents = false, Padding = new Padding(10) };
        var name = new TextBox { Width = 320, MaxLength = SocialWire.MaxUsername + 1, PlaceholderText = "Discord username" };
        var buttons = new FlowLayoutPanel { AutoSize = true, WrapContents = false, Margin = new Padding(0) };
        var discord = new Button { Text = "Send Discord request", AutoSize = true, DialogResult = DialogResult.Yes };
        var civ13 = new Button { Text = "Send Civ13 request", AutoSize = true, DialogResult = DialogResult.No };
        var cancel = new Button { Text = "Cancel", AutoSize = true, DialogResult = DialogResult.Cancel };
        buttons.Controls.AddRange([discord, civ13, cancel]);
        panel.Controls.Add(new Label {
            Text = "A Discord friend request adds them on Discord too. A Civ13 request makes you friends in Civ13 only.",
            AutoSize = true, MaximumSize = new Size(420, 0), Margin = new Padding(3, 0, 0, 6)
        });
        panel.Controls.Add(name); panel.Controls.Add(buttons);
        ask.Controls.Add(panel);
        ask.AcceptButton = discord; ask.CancelButton = cancel;
        LauncherSkin.Apply(ask);
        var answer = ask.ShowDialog(this);
        if (answer is DialogResult.Yes or DialogResult.No) hint.Text = social.AddFriend(name.Text, answer == DialogResult.Yes);
    }

    private void RemoveSelected() {
        if (social.Friend(selected) is not { } friend) return;
        if (MessageBox.Show(this, RelationText.ConfirmRemove(friend.Name, friend.DiscordFriend), "Remove friend",
                MessageBoxButtons.YesNo, MessageBoxIcon.Question, MessageBoxDefaultButton.Button2) != DialogResult.Yes) return;
        hint.Text = social.RemoveFriend(friend.Id);
    }

    private void BlockSelected() {
        if (selected == 0) return;
        if (social.IsBlocked(selected)) { hint.Text = social.Unblock(selected); return; }
        var name = NameOf(selected);
        if (MessageBox.Show(this, RelationText.ConfirmBlock(name), "Block",
                MessageBoxButtons.YesNo, MessageBoxIcon.Warning, MessageBoxDefaultButton.Button2) != DialogResult.Yes) return;
        hint.Text = social.Block(selected);
    }

    private void JoinSelected() {
        if (social.Friend(selected)?.JoinTarget is { } target) join(target);
    }
}
