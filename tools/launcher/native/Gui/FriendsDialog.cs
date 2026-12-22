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
internal sealed class FriendsDialog : Form {
    private readonly FriendsSession social;
    private readonly Action<JoinIntent> join;
    private readonly Label status = new() { AutoSize = true, MaximumSize = new Size(620, 0), Margin = new Padding(3, 4, 0, 6) };
    private readonly Button signIn = new() { Text = "Sign in with Discord", AutoSize = true };
    private readonly ListView list = new() {
        View = View.Details, FullRowSelect = true, MultiSelect = false, HideSelection = false, Width = 620, Height = 200
    };
    private readonly Button joinButton = new() { Text = "Join", AutoSize = true, Enabled = false };
    private readonly Button inviteButton = new() { Text = "Invite", AutoSize = true, Enabled = false, Visible = false };
    private readonly Button askButton = new() { Text = "Ask to join", AutoSize = true, Enabled = false, Visible = false };
    private readonly FlowLayoutPanel invitesPanel = new() { FlowDirection = FlowDirection.TopDown, AutoSize = true, WrapContents = false, Margin = new Padding(0), Visible = false };
    private readonly ListView invitesList = new() {
        View = View.Details, FullRowSelect = true, MultiSelect = false, HideSelection = false, Width = 620, Height = 72,
        HeaderStyle = ColumnHeaderStyle.None
    };
    private readonly Button acceptButton = new() { Text = "Accept", AutoSize = true, Enabled = false };
    private readonly Button declineButton = new() { Text = "Decline", AutoSize = true, Enabled = false };
    private readonly TextBox history = new() { Multiline = true, ReadOnly = true, ScrollBars = ScrollBars.Vertical, Width = 620, Height = 170 };
    private readonly TextBox input = new() { Width = 540, MaxLength = 200, PlaceholderText = "Message (200 characters at most)" };
    private readonly Button send = new() { Text = "Send", AutoSize = true, Enabled = false };
    private readonly Label hint = new() { AutoSize = true, MaximumSize = new Size(620, 0), Margin = new Padding(3, 4, 0, 0) };
    private ulong selected;
    // Whose default hint is showing: a refresh keeps an outcome (sent, failed) in place.
    private ulong? hinted;
    private bool refreshing;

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
        invitesList.Columns.Add("Invite", 596);
        var answers = new FlowLayoutPanel { AutoSize = true, WrapContents = false, Margin = new Padding(0) };
        answers.Controls.Add(acceptButton); answers.Controls.Add(declineButton);
        invitesPanel.Controls.Add(new Label { Text = "Invites and join requests:", AutoSize = true, Margin = new Padding(3, 4, 0, 2) });
        invitesPanel.Controls.Add(invitesList); invitesPanel.Controls.Add(answers);
        var actions = new FlowLayoutPanel { AutoSize = true, WrapContents = false, Margin = new Padding(0) };
        actions.Controls.Add(joinButton); actions.Controls.Add(inviteButton); actions.Controls.Add(askButton);
        var compose = new FlowLayoutPanel { AutoSize = true, WrapContents = false, Margin = new Padding(0) };
        compose.Controls.Add(input); compose.Controls.Add(send);
        layout.Controls.AddRange([top, invitesPanel, list, actions, history, compose, hint]);
        Controls.Add(layout);
        AcceptButton = send;

        signIn.Click += (_, _) => {
            var ok = social.State == SocialState.Ready ? social.SignOut() : social.SignIn();
            if (!ok) hint.Text = "The Discord companion is not running right now.";
            else if (social.State != SocialState.Ready) hint.Text = "Discord asks you to allow Civ13 in the Discord app or your browser.";
        };
        list.SelectedIndexChanged += (_, _) => { if (!refreshing) Select(list.SelectedItems.Count == 1 && list.SelectedItems[0].Tag is ulong id ? id : 0); };
        list.DoubleClick += (_, _) => JoinSelected();
        joinButton.Click += (_, _) => JoinSelected();
        inviteButton.Click += (_, _) => { if (selected != 0) hint.Text = social.InviteFriend(selected); };
        askButton.Click += (_, _) => { if (selected != 0) hint.Text = social.AskToJoin(selected); };
        invitesList.SelectedIndexChanged += (_, _) => UpdateAnswers();
        acceptButton.Click += (_, _) => { if (SelectedInvite() is { } id) hint.Text = social.Accept(id); };
        declineButton.Click += (_, _) => { if (SelectedInvite() is { } id) social.Decline(id); };
        input.TextChanged += (_, _) => UpdateSend();
        send.Click += (_, _) => Send();
        social.Changed += Refresh;
        social.SendFailed += Failed;
        social.InviteNotice += Notice;
        FormClosed += (_, _) => { social.Changed -= Refresh; social.SendFailed -= Failed; social.InviteNotice -= Notice; };
        Refresh();
    }

    private static string StatusText(FriendInfo f) => f.Status switch {
        FriendStatus.Online => "Online", FriendStatus.Idle => "Idle", FriendStatus.DoNotDisturb => "Busy",
        FriendStatus.Streaming => "Streaming", _ => "Offline"
    };

    private string NameOf(ulong id) =>
        social.Friend(id)?.Name ?? (social.IsTicketSender(id) ? "Civ13 tickets" : "Discord user");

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
        refreshing = true;
        list.BeginUpdate();
        list.Items.Clear();
        var rows = social.Contacts
            .Select(id => (Id: id, Friend: social.Friend(id)))
            .OrderByDescending(r => social.Unread(r.Id) > 0)
            .ThenByDescending(r => r.Friend?.JoinTarget != null)
            .ThenByDescending(r => r.Friend?.Online == true)
            .ThenBy(r => NameOf(r.Id), StringComparer.CurrentCultureIgnoreCase);
        foreach (var (id, friend) in rows) {
            var unread = social.Unread(id);
            var item = new ListViewItem([NameOf(id) + (friend?.Provisional == true ? " (Civ13 only)" : ""),
                friend == null ? "" : StatusText(friend), friend?.Place ?? "", unread > 0 ? unread.ToString() : ""]) { Tag = id };
            if (id == selected) item.Selected = true;
            list.Items.Add(item);
        }
        list.EndUpdate();
        RefreshInvites();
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

    private ulong? SelectedInvite() => invitesList.SelectedItems.Count == 1 && invitesList.SelectedItems[0].Tag is ulong id ? id : null;

    private void UpdateAnswers() {
        var any = SelectedInvite() is { } id && social.Invite(id) != null;
        acceptButton.Enabled = declineButton.Enabled = any;
        var request = any && social.Invite(SelectedInvite()!.Value)?.Kind == InviteKind.JoinRequest;
        acceptButton.Text = any && !request ? "Accept and join" : "Accept";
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
        if (selected == 0) {
            history.Text = "";
            if (hinted != 0) { hint.Text = "Choose a friend to see your messages."; hinted = 0; }
            UpdateSend(); return;
        }
        var lines = social.Conversation(selected).Select(m =>
            $"[{m.Sent.ToLocalTime():HH:mm}] {(m.Outgoing ? "You" : NameOf(selected))}: {m.Text}{(m.Shortened ? " (shortened)" : "")}");
        history.Text = string.Join(Environment.NewLine, lines);
        history.SelectionStart = history.TextLength; history.ScrollToCaret();
        if (hinted != selected) {
            hinted = selected;
            hint.Text = social.IsTicketSender(selected)
                ? "Ticket replies from Civ13's bot. Answer in your ticket thread on Discord."
                : "Messages also show in Discord. Only this session's messages are listed here.";
        }
        UpdateSend();
    }

    private void UpdateSend() =>
        send.Enabled = social.State == SocialState.Ready && selected != 0 && !social.IsTicketSender(selected) &&
                       input.Text.Trim().Length > 0;

    private void Send() {
        var text = input.Text.Trim();
        if (!send.Enabled) return;
        if (!SocialWire.ValidDm(text)) { hint.Text = "That message is too long or has characters Discord will not take."; return; }
        if (social.Send(selected, text)) input.Clear();
        else hint.Text = "Could not send right now. Try again in a moment.";
    }

    private void Failed(ulong to, string text) {
        if (IsDisposed) return;
        hint.Text = "Discord did not deliver your message to " + NameOf(to) + ".";
        if (to == selected && input.TextLength == 0) input.Text = text;
    }

    private void JoinSelected() {
        if (social.Friend(selected)?.JoinTarget is { } target) join(target);
    }
}
