using System.Drawing;
using System.Windows.Forms;

namespace Civ13.Launcher.Gui;

// Team chat (footer "Team chat"): the out-of-character chat of the team the
// player is on, through the voice app's team lobby. The game's Team OOC lines
// show here too, posted by Civ13's bot as each speaker. Same controls as the
// Friends window. Lines stay in memory for this game and are not logged.
internal sealed class TeamChatDialog : Form {
    private readonly TeamChatSession chat;
    private readonly Label status = new() { AutoSize = true, MaximumSize = new Size(620, 0), Margin = new Padding(3, 4, 0, 6) };
    private readonly TextBox history = new() { Multiline = true, ReadOnly = true, ScrollBars = ScrollBars.Vertical, Width = 620, Height = 300 };
    private readonly TextBox input = new() { Width = 540, MaxLength = TeamChatWire.MaxChars, PlaceholderText = "Message your team (1024 characters at most)" };
    private readonly Button send = new() { Text = "Send", AutoSize = true, Enabled = false };
    private readonly Label hint = new() { AutoSize = true, MaximumSize = new Size(620, 0), Margin = new Padding(3, 4, 0, 0) };

    public TeamChatDialog(TeamChatSession chat) {
        this.chat = chat;
        Text = "Team chat";
        FormBorderStyle = FormBorderStyle.FixedDialog;
        MaximizeBox = false; MinimizeBox = true;
        StartPosition = FormStartPosition.CenterParent;
        AutoSize = true; AutoSizeMode = AutoSizeMode.GrowAndShrink;
        var layout = new FlowLayoutPanel { FlowDirection = FlowDirection.TopDown, AutoSize = true, WrapContents = false, Padding = new Padding(10) };
        var compose = new FlowLayoutPanel { AutoSize = true, WrapContents = false, Margin = new Padding(0) };
        compose.Controls.Add(input); compose.Controls.Add(send);
        layout.Controls.AddRange([status, history, compose, hint]);
        Controls.Add(layout);
        AcceptButton = send;
        hint.Text = "Out of character. Your team sees these lines in game (OOC > Team OOC) and here.";
        input.TextChanged += (_, _) => UpdateSend();
        send.Click += (_, _) => Send();
        chat.Changed += Refresh;
        chat.SendFailed += Failed;
        Activated += (_, _) => chat.MarkRead();
        FormClosed += (_, _) => { chat.Changed -= Refresh; chat.SendFailed -= Failed; };
        Refresh();
    }

    private new void Refresh() {
        if (IsDisposed) return;
        status.Text = chat.Team != null ? "Team: " + chat.Team : "You are not on a team right now.";
        var lines = chat.Lines.Select(l => {
            var body = l.Blurred ? "[Message hidden by moderation]" : l.Text + (l.Shortened ? " (shortened)" : "");
            return $"[{l.Sent.ToLocalTime():HH:mm}] {(l.Own ? "You" : l.Name)}{(l.FromGame ? " (in game)" : "")}: {body}";
        });
        history.Text = string.Join(Environment.NewLine, lines);
        history.SelectionStart = history.TextLength; history.ScrollToCaret();
        if (ContainsFocus) chat.MarkRead();
        UpdateSend();
    }

    private void UpdateSend() => send.Enabled = chat.Team != null && !chat.Ended && input.Text.Trim().Length > 0;

    private void Send() {
        var text = input.Text.Trim();
        if (!send.Enabled) return;
        if (!TeamChatWire.ValidText(text)) { hint.Text = "That line is too long or has characters Discord will not take."; return; }
        if (chat.Send(text)) input.Clear();
        else hint.Text = "Could not send right now. Try again in a moment.";
    }

    private void Failed(string text) {
        if (IsDisposed) return;
        hint.Text = "Discord did not deliver your line. Wait a few seconds and try again.";
        if (input.TextLength == 0) input.Text = text;
    }
}
