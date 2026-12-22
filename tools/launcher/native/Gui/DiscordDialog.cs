using System.Drawing;
using System.Windows.Forms;

namespace Civ13.Launcher.Gui;

// The footer "Discord" window (DiscordLink.cs): the minimum-age question first,
// then what linking does with "Sign in with Discord" and "Not now", and once
// linked, Unlink. Every outcome (declined, failed, unlinked) is shown here in
// words, with Retry where it fits.
internal sealed class DiscordDialog : Form {
    private readonly DiscordLink link;
    private readonly Action? showFriends;
    private readonly Label heading = new() { AutoSize = true, MaximumSize = new Size(520, 0), Margin = new Padding(3, 4, 0, 8), Font = new Font(SystemFonts.MessageBoxFont ?? SystemFonts.DefaultFont, FontStyle.Bold) };
    private readonly Label body = new() { AutoSize = true, MaximumSize = new Size(520, 0), Margin = new Padding(3, 0, 0, 8) };
    private readonly Label notice = new() { AutoSize = true, MaximumSize = new Size(520, 0), Margin = new Padding(3, 4, 0, 8) };
    private readonly Button primary = new() { AutoSize = true };
    private readonly Button secondary = new() { AutoSize = true };
    private readonly Button friends = new() { Text = "Friends", AutoSize = true };
    private readonly LinkLabel changeAge = new() { Text = "Change my age answer", AutoSize = true, Margin = new Padding(3, 8, 0, 0) };

    public DiscordDialog(DiscordLink link, Action? showFriends) {
        this.link = link; this.showFriends = showFriends;
        Text = "Discord";
        FormBorderStyle = FormBorderStyle.FixedDialog;
        MaximizeBox = false; MinimizeBox = false;
        StartPosition = FormStartPosition.CenterParent;
        AutoSize = true; AutoSizeMode = AutoSizeMode.GrowAndShrink;
        var layout = new FlowLayoutPanel { FlowDirection = FlowDirection.TopDown, AutoSize = true, WrapContents = false, Padding = new Padding(12) };
        var buttons = new FlowLayoutPanel { AutoSize = true, WrapContents = false, Margin = new Padding(0) };
        buttons.Controls.AddRange([primary, secondary, friends]);
        layout.Controls.AddRange([heading, body, notice, buttons, changeAge]);
        Controls.Add(layout);
        primary.Click += async (_, _) => await Primary();
        secondary.Click += async (_, _) => await Secondary();
        friends.Click += (_, _) => { showFriends?.Invoke(); Close(); };
        changeAge.LinkClicked += (_, _) => link.ForgetAge();
        link.Changed += Refresh;
        FormClosed += (_, _) => link.Changed -= Refresh;
        Refresh();
    }

    private async Task Primary() {
        switch (link.Step) {
            case DiscordLinkStep.AskAge: await link.AnswerAge(true); break;
            case DiscordLinkStep.NotLinked: await link.Link(); break;
            case DiscordLinkStep.Linked: Close(); break;
        }
    }

    private async Task Secondary() {
        switch (link.Step) {
            case DiscordLinkStep.AskAge: await link.AnswerAge(false); break;
            case DiscordLinkStep.Linked: await link.Unlink(); break;
            default: Close(); break;
        }
    }

    private new void Refresh() {
        if (IsDisposed) return;
        var step = link.Step;
        notice.Text = link.Notice;
        notice.Visible = link.Notice.Length > 0;
        friends.Visible = step == DiscordLinkStep.Linked && link.SocialLinked && showFriends != null;
        changeAge.Visible = step is not DiscordLinkStep.AskAge;
        primary.Visible = secondary.Visible = true;
        primary.Enabled = secondary.Enabled = true;
        switch (step) {
            case DiscordLinkStep.AskAge:
                heading.Text = "Before you use Discord features";
                body.Text = DiscordAge.Question + "\n\nDo you meet Discord's minimum age where you live? The answer stays on this computer.";
                primary.Text = "Yes, I meet it"; secondary.Text = "No";
                break;
            case DiscordLinkStep.AgeDeclined:
                heading.Text = "Discord features are off";
                body.Text = DiscordAge.DeclinedText;
                notice.Visible = false;
                primary.Visible = false; secondary.Text = "Close";
                break;
            case DiscordLinkStep.NotLinked:
                heading.Text = "Link your Discord account";
                body.Text = link.CanLink ? DiscordLink.Explain
                    : "Discord sign-in is not available in this launcher. Turn on \"Show Join button on Discord\" for friends and messages.";
                primary.Text = link.CanRetry ? "Retry" : "Sign in with Discord";
                primary.Enabled = link.CanLink;
                secondary.Text = "Not now";
                break;
            case DiscordLinkStep.Linking:
                heading.Text = "Linking your Discord account";
                body.Text = "Finish in the browser or the Discord window that opened. You can close this window; linking carries on.";
                primary.Visible = false; secondary.Text = "Close";
                break;
            case DiscordLinkStep.Linked:
                heading.Text = link.SocialName is { Length: > 0 } name ? "Linked to Discord as " + name : "Linked to Discord";
                body.Text = (link.AccountLinked ? "Civ13 servers see your Discord account when you join.\n" : "") +
                    (link.SocialLinked ? "Friends and direct messages are on; messages sync with Discord.\n" : "") +
                    "Unlink removes Civ13's access in Discord and clears friends and messages here.";
                primary.Text = "Close"; secondary.Text = "Unlink";
                break;
        }
    }
}
