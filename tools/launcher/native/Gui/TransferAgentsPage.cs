using System.ComponentModel;
using System.Diagnostics;
using System.Drawing;
using System.Windows.Forms;

namespace Civ13.Launcher.Gui;

// Transfer agents tab: one loopback agent per region (tools/transfer_storage/agent.py)
// that moves players, cargo and radio between regions. The host service keeps them
// running; Stop keeps the selected one stopped until Start, while travel to and from
// its region waits. Like the Player help and Translator tabs, closing the launcher
// leaves them with the host service.
internal sealed partial class LauncherWindow {
    private TabPage? transferAgentsPage;
    private StatusLine? transferAgentsState;
    private ListView? transferAgentsList;
    private TextBox? transferAgentsLog;
    private Button? transferAgentsStart, transferAgentsStop, transferAgentsRestart, transferAgentsClearHold;
    private TransferAgentsStatus? transferAgentsStatus;
    private bool transferAgentsBusy;
    private bool transferAgentsFilling;
    private string? transferAgentsSelected;
    private Task transferAgentsRefresh = Task.CompletedTask;

    private TabPage BuildTransferAgentsPage(HostControl control) {
        var page = transferAgentsPage = new TabPage("Transfer agents") { Padding = new Padding(16, 12, 16, 12), BackColor = UiChrome.LightCanvas };
        var layout = new TableLayoutPanel { Dock = DockStyle.Fill, ColumnCount = 1, BackColor = Color.Transparent };
        layout.ColumnStyles.Add(new ColumnStyle(SizeType.Percent, 100));
        layout.Controls.Add(UiChrome.PageHeader(this, "Transfer agents", "Loopback agents moving players, cargo, and radio between regions."));

        var controlCard = new CardPanel { Dock = DockStyle.Fill, AutoSize = true, Margin = new Padding(0, 0, 0, 8), Padding = new Padding(12, 8, 12, 8) };
        var controlStack = new TableLayoutPanel { Dock = DockStyle.Fill, AutoSize = true, ColumnCount = 1, Margin = Padding.Empty, BackColor = Color.Transparent };
        controlStack.ColumnStyles.Add(new ColumnStyle(SizeType.Percent, 100));
        transferAgentsState = new StatusLine { Margin = new Padding(0, 0, 0, 4) };
        transferAgentsState.Set(Tone.Idle, Glyph.Arc, "Checking", "");
        controlStack.Controls.Add(transferAgentsState);
        var buttons = new FlowLayoutPanel { AutoSize = true, Margin = Padding.Empty, BackColor = Color.Transparent };
        transferAgentsStart = new Button { Text = "Start", AutoSize = true, Enabled = false, Margin = new Padding(0, 4, 6, 2) };
        UiChrome.MakePrimary(transferAgentsStart);
        transferAgentsStart.Click += async (_, _) => {
            if (SelectedTransferAgent() is not { } region) return;
            await RunTransferAgent(control, "transfer-agent-start", region);
        };
        transferAgentsStop = new Button { Text = "Stop", AutoSize = true, Enabled = false, Margin = new Padding(0, 4, 6, 2) };
        transferAgentsStop.Click += async (_, _) => {
            if (SelectedTransferAgent() is not { } region) return;
            if (MessageBox.Show(this, $"Stop the transfer agent for {region.Name}? Players cannot travel to or from this region " +
                    "until it is started again. The host service leaves it stopped until Start.",
                    "Civ13 Launcher", MessageBoxButtons.OKCancel, MessageBoxIcon.Question) == DialogResult.OK)
                await RunTransferAgent(control, "transfer-agent-stop", region);
        };
        transferAgentsRestart = new Button { Text = "Restart", AutoSize = true, Enabled = false, Margin = new Padding(0, 4, 6, 2) };
        transferAgentsRestart.Click += async (_, _) => {
            if (SelectedTransferAgent() is not { } region) return;
            if (MessageBox.Show(this, $"Restart the transfer agent for {region.Name}? Travel to and from it waits for a few seconds while it starts again.",
                    "Civ13 Launcher", MessageBoxButtons.OKCancel, MessageBoxIcon.Question) == DialogResult.OK)
                await RunTransferAgent(control, "transfer-agent-restart", region);
        };
        transferAgentsClearHold = new Button { Text = "Clear travel hold...", AutoSize = true, Enabled = false, Margin = new Padding(0, 4, 6, 2) };
        transferAgentsClearHold.Click += async (_, _) => {
            if (SelectedTransferAgent() is not { } region) return;
            if (MessageBox.Show(this, $"Clear the travel hold for {region.Name}? The travel store is backed up first, and the hold is lifted " +
                    "only when no transfer is in flight. The region must then be restarted from the Host server tab so its world picks it up.",
                    "Civ13 Launcher", MessageBoxButtons.OKCancel, MessageBoxIcon.Question) == DialogResult.OK)
                await RunTransferAgent(control, "clear-travel-hold", region);
        };
        buttons.Controls.Add(transferAgentsStart);
        buttons.Controls.Add(transferAgentsStop);
        buttons.Controls.Add(transferAgentsRestart);
        buttons.Controls.Add(transferAgentsClearHold);
        var folder = new LinkLabel { Text = "Open log folder", AutoSize = true, Margin = new Padding(10, 9, 0, 2) };
        folder.LinkClicked += (_, _) => {
            if (SelectedTransferAgent()?.Log is { } log && Path.GetDirectoryName(log) is { } dir && Directory.Exists(dir))
                Open(new ProcessStartInfo(dir) { UseShellExecute = true }, "the transfer agent log folder");
        };
        buttons.Controls.Add(folder);
        controlStack.Controls.Add(buttons);
        controlCard.Controls.Add(controlStack);
        layout.Controls.Add(controlCard);

        transferAgentsList = new ListView { Dock = DockStyle.Fill, View = View.Details, FullRowSelect = true, MultiSelect = false,
            HideSelection = false, HeaderStyle = ColumnHeaderStyle.Nonclickable, UseCompatibleStateImageBehavior = false, ShowItemToolTips = true, BorderStyle = BorderStyle.None };
        transferAgentsList.Columns.Add("Region", 140);
        transferAgentsList.Columns.Add("Status", 130);
        transferAgentsList.Columns.Add("Port", 60);
        transferAgentsList.Columns.Add("PID", 80);
        transferAgentsList.Columns.Add("Transfers", 190);
        transferAgentsList.Columns.Add("Hold / notes", 320);
        transferAgentsList.ClientSizeChanged += (_, _) => {
            if (transferAgentsList.Columns.Count == 0) return;
            var used = 0;
            for (var i = 0; i < transferAgentsList.Columns.Count - 1; i++) used += transferAgentsList.Columns[i].Width;
            transferAgentsList.Columns[^1].Width = Math.Max(120, transferAgentsList.ClientSize.Width - used);
        };
        transferAgentsList.SelectedIndexChanged += (_, _) => {
            if (transferAgentsFilling) return;
            transferAgentsSelected = SelectedTransferAgent()?.Id;
            UpdateTransferAgentsButtons();
            RefreshTransferAgentsLog(true);
        };
        var listCard = new CardPanel { Dock = DockStyle.Fill, Margin = new Padding(0, 0, 0, 6), Padding = new Padding(1) };
        listCard.Controls.Add(transferAgentsList);
        layout.Controls.Add(listCard);
        layout.Controls.Add(UiChrome.SectionLabel(this, "Agent log (last lines of selected region)"));
        transferAgentsLog = new TextBox { Dock = DockStyle.Fill, Multiline = true, ReadOnly = true, ScrollBars = ScrollBars.Both, WordWrap = false,
            Font = new Font(FontFamily.GenericMonospace, 9f), BorderStyle = BorderStyle.None };
        var logCard = new CardPanel { Dock = DockStyle.Fill, Margin = Padding.Empty, Padding = new Padding(1) };
        logCard.Controls.Add(transferAgentsLog);
        layout.Controls.Add(logCard);
        layout.RowStyles.Add(new RowStyle(SizeType.AutoSize));
        layout.RowStyles.Add(new RowStyle(SizeType.AutoSize));
        layout.RowStyles.Add(new RowStyle(SizeType.Percent, 58));
        layout.RowStyles.Add(new RowStyle(SizeType.AutoSize));
        layout.RowStyles.Add(new RowStyle(SizeType.Percent, 42));
        page.Controls.Add(layout);
        var poll = new System.Windows.Forms.Timer { Interval = 5000, Enabled = true };
        poll.Tick += async (_, _) => { if (tabs.SelectedTab == page) { await RefreshTransferAgents(control); RefreshTransferAgentsLog(false); } };
        page.Enter += async (_, _) => { await RefreshTransferAgents(control); RefreshTransferAgentsLog(true); };
        _ = RefreshTransferAgents(control);
        return page;
    }

    private Task RefreshTransferAgents(HostControl control, Func<Task<TransferAgentsStatus>>? read = null) {
        if (transferAgentsBusy || !transferAgentsRefresh.IsCompleted) return Task.CompletedTask;
        return transferAgentsRefresh = ReadTransferAgentsStatus(control, read);
    }

    private async Task ReadTransferAgentsStatus(HostControl control, Func<Task<TransferAgentsStatus>>? read) {
        if (transferAgentsState == null) return;
        TransferAgentsStatus status;
        try {
            if (read != null) status = await read();
            else {
                var (exit, output) = await Task.Run(() => LocalHosting.RunCaptured(LocalHosting.GroupStep(control, "transfer-agents-status")));
                status = LocalTransferAgents.ParseStatus(exit, output);
            }
        } catch (Exception e) when (e is Win32Exception or IOException or InvalidOperationException) {
            status = new TransferAgentsStatus(false, false, false, [], e.Message);
        }
        transferAgentsStatus = status;
        if (!transferAgentsBusy) {
            var (tone, glyph, pill) = TransferAgentsLook(status);
            transferAgentsState.Set(tone, glyph, pill, status.Describe());
            if (transferAgentsPage != null) navRail.SetStatus(transferAgentsPage, tone);
        }
        FillTransferAgentsList();
        UpdateTransferAgentsButtons();
        RefreshTransferAgentsLog(false);
    }

    private static (Tone Tone, Glyph Glyph, string Pill) TransferAgentsLook(TransferAgentsStatus status) {
        if (!status.Ok) return (Tone.Bad, Glyph.Alert, "Unavailable");
        if (!status.Configured || status.Regions.Count == 0) return (Tone.Idle, Glyph.Dash, "Not set up");
        var coordinatorDown = !status.Coordinator;
        var missing = status.Regions.Any(region => !region.Running && !region.Stopped && !region.Starting);
        if (coordinatorDown || missing || status.Regions.Any(region => region.Unanswered || region.HoldReason != null))
            return (Tone.Bad, Glyph.Alert, "Needs attention");
        if (status.Regions.Any(region => region.Running && region.Stopped)) return (Tone.Busy, Glyph.Arc, "Stopping");
        if (status.Regions.Any(region => region.Running && !region.Answering)) return (Tone.Busy, Glyph.Arc, "Starting");
        if (status.Regions.Any(region => region.Outdated)) return (Tone.Busy, Glyph.Arc, "Restart needed");
        if (status.Regions.All(region => region.Stopped && !region.Running)) return (Tone.Idle, Glyph.Ring, "Stopped");
        if (status.Regions.Any(region => region.Stopped && !region.Running)) return (Tone.Idle, Glyph.Ring, "Partly stopped");
        if (status.Regions.Any(region => region.Starting)) return (Tone.Busy, Glyph.Arc, "Starting");
        return (Tone.Good, Glyph.Dot, "Running");
    }

    private TransferAgentRegion? SelectedTransferAgent() {
        if (transferAgentsList == null || transferAgentsList.SelectedItems.Count == 0) return null;
        return transferAgentsList.SelectedItems[0].Tag as TransferAgentRegion;
    }

    private void FillTransferAgentsList() {
        if (transferAgentsList == null) return;
        var regions = transferAgentsStatus?.Regions ?? [];
        var wanted = transferAgentsSelected;
        transferAgentsFilling = true;
        transferAgentsList.BeginUpdate();
        try {
            transferAgentsList.Items.Clear();
            ListViewItem? chosen = null, first = null;
            foreach (var region in regions) {
                var item = new ListViewItem([region.Name, region.StatusText, region.Port.ToString(), region.PidText,
                    region.TransferText, region.NoteText]) {
                    Tag = region,
                    ToolTipText = $"{region.Name} ({region.Id}), port {region.Port}\n{region.StatusText}" +
                        (region.NoteText.Length > 0 ? "\n" + region.NoteText : "")
                };
                transferAgentsList.Items.Add(item);
                first ??= item;
                if (region.Id == wanted) chosen = item;
            }
            var target = chosen ?? first;
            if (target != null) target.Selected = true;
            transferAgentsSelected = target?.Tag is TransferAgentRegion selected ? selected.Id : null;
        } finally {
            transferAgentsList.EndUpdate();
            transferAgentsFilling = false;
        }
    }

    private void UpdateTransferAgentsButtons() {
        var status = transferAgentsStatus;
        var selected = SelectedTransferAgent();
        var usable = !transferAgentsBusy && status is { Ok: true, Configured: true } && selected != null;
        if (transferAgentsStart != null)
            transferAgentsStart.Enabled = usable && !selected!.Starting && (selected.Stopped || !selected.Running);
        if (transferAgentsStop != null)
            transferAgentsStop.Enabled = usable && (selected!.Running || selected.Starting);
        if (transferAgentsRestart != null)
            transferAgentsRestart.Enabled = usable && (selected!.Running || selected.Starting);
        if (transferAgentsClearHold != null)
            transferAgentsClearHold.Enabled = usable && selected!.HoldReason is { } hold
                && hold.StartsWith("rollback", StringComparison.OrdinalIgnoreCase);
    }

    private void RefreshTransferAgentsLog(bool force) {
        if (transferAgentsLog == null) return;
        var path = SelectedTransferAgent()?.Log;
        if (path == null) {
            if (transferAgentsLog.TextLength > 0) transferAgentsLog.Clear();
            return;
        }
        string text;
        try { text = File.Exists(path) ? LocalBot.Tail(path) : ""; }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException) { text = "Could not read the log: " + e.Message; }
        if (!force && text == transferAgentsLog.Text) return;
        var atEnd = force || transferAgentsLog.SelectionStart >= transferAgentsLog.TextLength - 1;
        transferAgentsLog.Text = text;
        if (atEnd) { transferAgentsLog.SelectionStart = transferAgentsLog.TextLength; transferAgentsLog.ScrollToCaret(); }
    }

    private async Task RunTransferAgent(HostControl control, string action, TransferAgentRegion region) {
        if (transferAgentsBusy || transferAgentsState == null) return;
        transferAgentsBusy = true;
        UpdateTransferAgentsButtons();
        var working = action switch {
            "transfer-agent-start" => $"Starting the transfer agent for {region.Name}...",
            "transfer-agent-stop" => $"Stopping the transfer agent for {region.Name}...",
            "transfer-agent-restart" => $"Restarting the transfer agent for {region.Name}...",
            _ => $"Clearing the travel hold for {region.Name} (backing up its travel store first)..."
        };
        transferAgentsState.Set(Tone.Busy, Glyph.Arc, "Working", working);
        string line;
        try {
            var (exit, output) = await Task.Run(() => LocalHosting.RunCaptured(LocalHosting.GroupStep(control, action, region.Id)));
            line = action == "clear-travel-hold"
                ? LocalHosting.ParseGroup(action, exit, output).Message
                : LocalTransferAgents.DescribeAction(action, region.Name, exit, output);
        } catch (Exception e) when (e is Win32Exception or IOException or InvalidOperationException) {
            line = "Transfer agent: " + e.Message;
        }
        Console.WriteLine(line);
        // Discard an earlier poll's display while the action is still busy, then ask for fresh status.
        try { await transferAgentsRefresh; }
        finally { transferAgentsBusy = false; }
        await RefreshTransferAgents(control);
        transferAgentsState.SetDetail(line + Environment.NewLine + transferAgentsState.Detail);
        RefreshTransferAgentsLog(true);
    }
}
