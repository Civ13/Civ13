using System.ComponentModel;
using System.Diagnostics;
using System.Drawing;
using System.Windows.Forms;

namespace Civ13.Launcher.Gui;

// Player help tab: status and controls for the group's one "Ask for help" service, which answers in
// every region. Stop asks it to finish the answers in progress and stay stopped until Start.
// Closing the launcher leaves the host service and its help service running.
internal sealed partial class LauncherWindow {
    private TabPage? helpPage;
    private StatusLine? helpState;
    private TextBox? helpLog;
    private Button? helpStart, helpStop, helpRestart;
    private HelpStatus? helpStatus;
    private bool helpBusy;

    private TabPage BuildHelpPage(HostControl control) {
        var page = helpPage = new TabPage("Player help") { Padding = new Padding(16, 12, 16, 12), BackColor = UiChrome.LightCanvas };
        var layout = new TableLayoutPanel { Dock = DockStyle.Fill, ColumnCount = 1, BackColor = Color.Transparent };
        layout.ColumnStyles.Add(new ColumnStyle(SizeType.Percent, 100));
        layout.Controls.Add(UiChrome.PageHeader(this, "Player help", "\"Ask for help\" answers players through the local model. Managed by the host service."));

        var controlCard = new CardPanel { Dock = DockStyle.Fill, AutoSize = true, Margin = new Padding(0, 0, 0, 8), Padding = new Padding(12, 8, 12, 8) };
        var controlStack = new TableLayoutPanel { Dock = DockStyle.Fill, AutoSize = true, ColumnCount = 1, Margin = Padding.Empty, BackColor = Color.Transparent };
        controlStack.ColumnStyles.Add(new ColumnStyle(SizeType.Percent, 100));
        helpState = new StatusLine { Margin = new Padding(0, 0, 0, 4) };
        helpState.Set(Tone.Idle, Glyph.Arc, "Checking", "");
        controlStack.Controls.Add(helpState);
        var buttons = new FlowLayoutPanel { AutoSize = true, Margin = Padding.Empty, BackColor = Color.Transparent };
        helpStart = new Button { Text = "Start", AutoSize = true, Enabled = false, Margin = new Padding(0, 4, 6, 2) };
        UiChrome.MakePrimary(helpStart);
        helpStart.Click += async (_, _) => await RunHelp(control, "help-start");
        helpStop = new Button { Text = "Stop", AutoSize = true, Enabled = false, Margin = new Padding(0, 4, 6, 2) };
        helpStop.Click += async (_, _) => {
            if (MessageBox.Show(this, "Stop player help? Players in every region are told help is unavailable until it is started again.", "Civ13 Launcher",
                    MessageBoxButtons.OKCancel, MessageBoxIcon.Question) == DialogResult.OK) await RunHelp(control, "help-stop");
        };
        helpRestart = new Button { Text = "Restart", AutoSize = true, Enabled = false, Margin = new Padding(0, 4, 6, 2) };
        helpRestart.Click += async (_, _) => {
            if (MessageBox.Show(this, "Restart player help? Answers in progress finish first; players get a busy reply for a moment.", "Civ13 Launcher",
                    MessageBoxButtons.OKCancel, MessageBoxIcon.Question) == DialogResult.OK) await RunHelp(control, "help-restart");
        };
        buttons.Controls.Add(helpStart);
        buttons.Controls.Add(helpStop);
        buttons.Controls.Add(helpRestart);
        var folder = new LinkLabel { Text = "Open log folder", AutoSize = true, Margin = new Padding(10, 9, 0, 2) };
        folder.LinkClicked += (_, _) => {
            if (helpStatus?.Service?.Log is { } log && Path.GetDirectoryName(log) is { } dir && Directory.Exists(dir))
                Open(new ProcessStartInfo(dir) { UseShellExecute = true }, "the player help log folder");
        };
        buttons.Controls.Add(folder);
        controlStack.Controls.Add(buttons);
        controlCard.Controls.Add(controlStack);
        layout.Controls.Add(controlCard);

        helpLog = new TextBox { Dock = DockStyle.Fill, Multiline = true, ReadOnly = true, ScrollBars = ScrollBars.Both, WordWrap = false,
            Font = new Font(FontFamily.GenericMonospace, 9f), BorderStyle = BorderStyle.None };
        var logCard = new CardPanel { Dock = DockStyle.Fill, Margin = Padding.Empty, Padding = new Padding(1) };
        logCard.Controls.Add(helpLog);
        layout.Controls.Add(logCard);
        for (var row = 0; row < 2; row++) layout.RowStyles.Add(new RowStyle(SizeType.AutoSize));
        layout.RowStyles.Add(new RowStyle(SizeType.Percent, 100));
        page.Controls.Add(layout);
        var poll = new System.Windows.Forms.Timer { Interval = 5000, Enabled = true };
        poll.Tick += async (_, _) => { if (tabs.SelectedTab == page) { await RefreshHelp(control); RefreshHelpLog(false); } };
        page.Enter += async (_, _) => { await RefreshHelp(control); RefreshHelpLog(true); };
        _ = RefreshHelp(control);
        return page;
    }

    private async Task RefreshHelp(HostControl control) {
        if (helpState == null) return;
        HelpStatus status;
        try {
            var (exit, output) = await Task.Run(() => LocalHosting.RunCaptured(LocalHosting.GroupStep(control, "help-status")));
            status = LocalHelp.ParseStatus(exit, output);
        } catch (Exception e) when (e is Win32Exception or IOException or InvalidOperationException) {
            status = new HelpStatus(false, false, false, null, e.Message);
        }
        helpStatus = status;
        if (!helpBusy) {
            var (tone, glyph, pill) = !status.Ok ? (Tone.Bad, Glyph.Alert, "Unavailable")
                : !status.Configured ? (Tone.Idle, Glyph.Dash, "Not set up")
                : status.Stopped ? status.Running ? (Tone.Busy, Glyph.Arc, "Stopping") : (Tone.Idle, Glyph.Ring, "Stopped")
                : status.Service is { Starting: true, Running: true } ? (Tone.Busy, Glyph.Arc, "Starting")
                : status.Service is { Stale: true } ? (Tone.Bad, Glyph.Alert, "Not answering")
                : status.Service is { Running: true, Answering: 0 } ? (Tone.Busy, Glyph.Arc, "No regions answering")
                : status.Running ? (Tone.Good, Glyph.Dot, "Running")
                : (Tone.Bad, Glyph.Alert, "Not running");
            helpState.Set(tone, glyph, pill, status.Describe());
            if (helpPage != null) navRail.SetStatus(helpPage, tone);
        }
        UpdateHelpButtons();
    }

    private void UpdateHelpButtons() {
        var status = helpStatus;
        var usable = !helpBusy && status is { Ok: true, Configured: true };
        if (helpStart != null) helpStart.Enabled = usable && (status!.Stopped || !status.Running);
        if (helpStop != null) helpStop.Enabled = usable && (!status!.Stopped || status.Running);
        if (helpRestart != null) helpRestart.Enabled = usable && status!.Running && !status.Stopped;
    }

    private void RefreshHelpLog(bool force) {
        if (helpLog == null || helpStatus == null) return;
        var path = helpStatus.Service?.Log;
        string text;
        try { text = path == null ? "" : LocalBot.Tail(path); }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException) { text = "Could not read the log: " + e.Message; }
        if (!force && text == helpLog.Text) return;
        var atEnd = force || helpLog.SelectionStart >= helpLog.TextLength - 1;
        helpLog.Text = text;
        if (atEnd) { helpLog.SelectionStart = helpLog.TextLength; helpLog.ScrollToCaret(); }
    }

    private async Task RunHelp(HostControl control, string action) {
        if (helpBusy || helpState == null) return;
        helpBusy = true;
        UpdateHelpButtons();
        helpState.Set(Tone.Busy, Glyph.Arc, "Working", action == "help-stop" ? "Stopping player help (waits for answers in progress)..."
            : action == "help-restart" ? "Restarting player help (waits for answers in progress)..." : "Starting player help...");
        string line;
        try {
            var (exit, output) = await Task.Run(() => LocalHosting.RunCaptured(LocalHosting.GroupStep(control, action)));
            line = LocalHelp.DescribeAction(action, exit, output);
        } catch (Exception e) when (e is Win32Exception or IOException or InvalidOperationException) { line = "Player help: " + e.Message; }
        Console.WriteLine(line);
        helpBusy = false;
        await RefreshHelp(control);
        helpState.SetDetail(line + Environment.NewLine + helpState.Detail);
        RefreshHelpLog(true);
    }
}
