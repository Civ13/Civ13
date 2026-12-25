using System.ComponentModel;
using System.Drawing;
using System.Windows.Forms;
using Civ13.ServerManagement.Mesh;

namespace Civ13.Launcher.Gui;

// Mesh tab: runs BSM's local rigmesh sidecar (tools/mesh-node) over 127.0.0.1 loopback IPC,
// manages explicit pairing/revocation/tunnels/emergency-stop, and previews advisory placement proposals.
internal sealed partial class LauncherWindow {
    private readonly OwnedBot ownedMesh = new("mesh node");
    private HostMesh? meshProfile;
    private string? meshConfigProblem;
    private TabPage? meshPage;
    private StatusLine? meshState;
    private ListView? meshPeers;
    private TextBox? meshDetails;
    private Button? meshStart, meshStop, meshRefreshButton, meshDoctor;
    private Button? meshPairBegin, meshPairAccept, meshRevoke, meshSyncTunnels, meshEstop;
    private System.Windows.Forms.Timer? meshPoll;
    private MeshStatus? meshStatus;
    private bool meshBusy, meshWasOwned, meshShowingSpecial;
    private Task meshRefresh = Task.CompletedTask;

    private TabPage BuildMeshPage(HostProfile profile) {
        meshProfile = profile.Mesh;
        meshConfigProblem = profile.MeshProblem;
        var page = meshPage = new TabPage("Mesh") { Padding = new Padding(16, 12, 16, 12), BackColor = UiChrome.LightCanvas };
        var layout = new TableLayoutPanel { Dock = DockStyle.Fill, ColumnCount = 1, BackColor = Color.Transparent };
        layout.ColumnStyles.Add(new ColumnStyle(SizeType.Percent, 100));
        layout.Controls.Add(UiChrome.PageHeader(this, "Mesh", "Local rigmesh sidecar over loopback IPC, peer pairing, tunnels, and placement preview."));

        var topCard = new CardPanel { Dock = DockStyle.Fill, AutoSize = true, Margin = new Padding(0, 0, 0, 8), Padding = new Padding(14, 10, 14, 10) };
        var meta = new TableLayoutPanel { Dock = DockStyle.Fill, AutoSize = true, ColumnCount = 2, Margin = Padding.Empty, BackColor = Color.Transparent };
        meta.ColumnStyles.Add(new ColumnStyle(SizeType.AutoSize));
        meta.ColumnStyles.Add(new ColumnStyle(SizeType.Percent, 100));
        var rowCount = 0;
        void Row(string name, string value) {
            meta.Controls.Add(new Label { Text = name, AutoSize = true, Font = new Font(Font, FontStyle.Bold), Margin = new Padding(0, 2, 12, 2), BackColor = Color.Transparent });
            meta.Controls.Add(new Label { Text = value, AutoSize = true, Margin = new Padding(0, 2, 0, 2), BackColor = Color.Transparent });
            rowCount++;
        }
        if (profile.Mesh is { } mesh) {
            Row("Node folder", mesh.Root);
            Row("PHP", mesh.Php ?? "Host PHP (bot.php or PATH, 8.6+ with sodium), else pinned portable PHP");
            Row("State folder", LocalMesh.StateDir(root));
            Row("Network", "Loopback IPC (127.0.0.1); paired peers require explicit pairing and scopes");
        } else {
            Row("Configuration", "host.json mesh could not be loaded (hosting is unaffected)");
            Row("State folder", LocalMesh.StateDir(root));
        }

        meshState = new StatusLine { Margin = new Padding(0, 8, 0, 4) };
        meta.Controls.Add(meshState);
        meta.SetColumnSpan(meshState, 2);

        var buttons = new FlowLayoutPanel { AutoSize = true, Margin = Padding.Empty, BackColor = Color.Transparent };
        meshStart = new Button { Text = "Start", AutoSize = true, Enabled = false, Margin = new Padding(0, 4, 6, 2) };
        UiChrome.MakePrimary(meshStart);
        meshStart.Click += async (_, _) => await StartMesh();
        meshStop = new Button { Text = "Stop", AutoSize = true, Enabled = false, Margin = new Padding(0, 4, 6, 2) };
        meshStop.Click += async (_, _) => await StopMesh(confirm: true);
        meshRefreshButton = new Button { Text = "Refresh", AutoSize = true, Enabled = false, Margin = new Padding(0, 4, 6, 2) };
        meshRefreshButton.Click += async (_, _) => { meshShowingSpecial = false; await RefreshMesh(); };
        meshDoctor = new Button { Text = "Doctor", AutoSize = true, Enabled = false, Margin = new Padding(0, 4, 6, 2) };
        meshDoctor.Click += async (_, _) => await RunMeshDoctor();
        buttons.Controls.Add(meshStart);
        buttons.Controls.Add(meshStop);
        buttons.Controls.Add(meshRefreshButton);
        buttons.Controls.Add(meshDoctor);
        meta.Controls.Add(buttons);
        meta.SetColumnSpan(buttons, 2);

        var controlButtons = new FlowLayoutPanel { AutoSize = true, Margin = Padding.Empty, BackColor = Color.Transparent };
        meshPairBegin = new Button { Text = "Pair begin...", AutoSize = true, Enabled = false, Margin = new Padding(0, 2, 6, 2) };
        meshPairBegin.Click += async (_, _) => await BeginMeshPair();
        meshPairAccept = new Button { Text = "Pair accept...", AutoSize = true, Enabled = false, Margin = new Padding(0, 2, 6, 2) };
        meshPairAccept.Click += async (_, _) => await AcceptMeshPair();
        meshRevoke = new Button { Text = "Revoke...", AutoSize = true, Enabled = false, Margin = new Padding(0, 2, 6, 2) };
        meshRevoke.Click += async (_, _) => await RevokeMeshPeer();
        meshSyncTunnels = new Button { Text = "Sync tunnels", AutoSize = true, Enabled = false, Margin = new Padding(0, 2, 6, 2) };
        meshSyncTunnels.Click += async (_, _) => await SyncMeshTunnels();
        meshEstop = new Button { Text = "Emergency stop...", AutoSize = true, Enabled = false, Margin = new Padding(0, 2, 0, 2) };
        UiChrome.MakeDanger(meshEstop);
        meshEstop.Click += async (_, _) => await EmergencyStopMesh();
        controlButtons.Controls.Add(meshPairBegin);
        controlButtons.Controls.Add(meshPairAccept);
        controlButtons.Controls.Add(meshRevoke);
        controlButtons.Controls.Add(meshSyncTunnels);
        controlButtons.Controls.Add(meshEstop);
        meta.Controls.Add(controlButtons);
        meta.SetColumnSpan(controlButtons, 2);
        for (var row = 0; row < rowCount + 3; row++) meta.RowStyles.Add(new RowStyle(SizeType.AutoSize));
        topCard.Controls.Add(meta);
        layout.Controls.Add(topCard);

        layout.Controls.Add(UiChrome.SectionLabel(this, "Paired peers"));

        meshPeers = new ListView {
            View = View.Details, FullRowSelect = true, MultiSelect = false, HideSelection = false,
            HeaderStyle = ColumnHeaderStyle.Nonclickable, Dock = DockStyle.Fill, Height = 88, MinimumSize = new Size(0, 88),
            Margin = Padding.Empty, BorderStyle = BorderStyle.None, AccessibleName = "Paired mesh peers"
        };
        meshPeers.Columns.Add("Peer ID", 170);
        meshPeers.Columns.Add("State", 90);
        meshPeers.Columns.Add("Scopes", 180);
        meshPeers.Columns.Add("Label", 160);
        meshPeers.ClientSizeChanged += (_, _) => {
            if (meshPeers.Columns.Count == 0) return;
            var used = 0;
            for (var i = 0; i < meshPeers.Columns.Count - 1; i++) used += meshPeers.Columns[i].Width;
            meshPeers.Columns[^1].Width = Math.Max(120, meshPeers.ClientSize.Width - used);
        };
        var peersCard = new CardPanel { Dock = DockStyle.Fill, Margin = new Padding(0, 0, 0, 6), Padding = new Padding(1) };
        peersCard.Controls.Add(meshPeers);
        layout.Controls.Add(peersCard);

        meshDetails = new TextBox {
            Dock = DockStyle.Fill, Multiline = true, ReadOnly = true, ScrollBars = ScrollBars.Both, WordWrap = false,
            Font = new Font(FontFamily.GenericMonospace, 9f), BorderStyle = BorderStyle.None, AccessibleName = "Mesh status, tunnels and placement preview"
        };
        var detailsCard = new CardPanel { Dock = DockStyle.Fill, Margin = Padding.Empty, Padding = new Padding(1) };
        detailsCard.Controls.Add(meshDetails);
        layout.Controls.Add(detailsCard);

        layout.RowStyles.Add(new RowStyle(SizeType.AutoSize));
        layout.RowStyles.Add(new RowStyle(SizeType.AutoSize));
        layout.RowStyles.Add(new RowStyle(SizeType.AutoSize));
        layout.RowStyles.Add(new RowStyle(SizeType.Absolute, 96));
        layout.RowStyles.Add(new RowStyle(SizeType.Percent, 100));
        page.Controls.Add(layout);

        if (meshConfigProblem != null) {
            meshState.Set(Tone.Bad, Glyph.Alert, "Problem", meshConfigProblem);
            navRail.SetStatus(page, Tone.Bad);
            meshDetails.Text = BuildMeshOverview([meshConfigProblem]);
            UpdateMeshButtons();
        } else if (meshProfile is { Enabled: false }) {
            meshState.Set(Tone.Idle, Glyph.Dash, "Disabled", "host.json mesh.enabled is false. Set it to true to run the node from this launcher.");
            navRail.SetStatus(page, Tone.Idle);
            meshDetails.Text = BuildMeshOverview(["Mesh node is disabled in host.json."]);
            UpdateMeshButtons();
        } else if (meshProfile is { Enabled: true }) {
            meshState.Set(Tone.Idle, Glyph.Arc, "Checking", "");
            meshDetails.Text = BuildMeshOverview([]);
            if (!renderMode) {
                meshPoll = new System.Windows.Forms.Timer { Interval = 5000, Enabled = true };
                meshPoll.Tick += async (_, _) => {
                    if (tabs.SelectedTab == page || ownedMesh.Running || meshWasOwned) await RefreshMesh();
                };
                page.Enter += async (_, _) => await RefreshMesh();
                _ = StartMeshOnOpen();
            } else {
                _ = RefreshMesh();
            }
        }
        return page;
    }

    private string BuildMeshOverview(IReadOnlyList<string> statusDetails) {
        var lines = new List<string>(statusDetails);
        if (lines.Count > 0) lines.Add("");
        var tunnels = LocalMesh.PlanTunnels(host?.Control);
        lines.Add(tunnels.Header);
        foreach (var warning in tunnels.Warnings) lines.Add("  warning: " + warning);
        foreach (var line in tunnels.Lines) lines.Add("  " + line);
        lines.Add("");
        lines.Add("Placement proposals (advisory):");
        foreach (var line in LocalMesh.FormatPlacementPreview(host?.Control)) lines.Add("  " + line);
        return string.Join(Environment.NewLine, lines);
    }

    private async Task StartMeshOnOpen() {
        await RefreshMesh();
        if (meshBusy || ownedMesh.Running || meshStatus?.Running == true) return;
        await StartMesh();
    }

    private void UpdateMeshButtons() {
        var enabled = meshProfile is { Enabled: true } && meshConfigProblem == null;
        var running = meshStatus?.Running ?? false;
        if (meshStart != null) meshStart.Enabled = enabled && !meshBusy && !running && !ownedMesh.Running;
        if (meshStop != null) meshStop.Enabled = enabled && !meshBusy && (running || ownedMesh.Running);
        if (meshRefreshButton != null) meshRefreshButton.Enabled = enabled && !meshBusy;
        if (meshDoctor != null) meshDoctor.Enabled = enabled && !meshBusy && running;
        if (meshPairBegin != null) meshPairBegin.Enabled = enabled && !meshBusy && running;
        if (meshPairAccept != null) meshPairAccept.Enabled = enabled && !meshBusy && running;
        if (meshRevoke != null) meshRevoke.Enabled = enabled && !meshBusy && running;
        if (meshSyncTunnels != null) meshSyncTunnels.Enabled = enabled && !meshBusy && running;
        if (meshEstop != null) meshEstop.Enabled = enabled && !meshBusy && running;
    }

    private Task RefreshMesh() {
        if (meshBusy || meshProfile is not { Enabled: true } || meshState == null || !meshRefresh.IsCompleted) return Task.CompletedTask;
        return meshRefresh = ReadMeshStatus();
    }

    private async Task ReadMeshStatus() {
        if (meshState == null) return;
        var stateDir = LocalMesh.StateDir(root);
        MeshStatus status;
        try {
            status = await LocalMesh.Status(stateDir);
        } catch (Exception e) when (e is IOException or TimeoutException or System.Net.Sockets.SocketException or InvalidDataException) {
            status = new MeshStatus(false, "Not answering", [e.Message]);
        }
        IReadOnlyList<MeshPeerSummary>? peers = null;
        if (status.Running && !renderMode) {
            var (control, _) = LocalMesh.ControlClient(stateDir, TimeSpan.FromSeconds(5));
            if (control != null) {
                try {
                    var res = await control.Peers();
                    if (res.Ok && res.Value != null) peers = res.Value;
                } catch (Exception e) when (e is IOException or TimeoutException or System.Net.Sockets.SocketException or InvalidDataException) {
                    // Older sidecars may not implement bsm.peers yet.
                }
            }
        }
        if (meshBusy) return;
        meshStatus = status;
        if (meshWasOwned && !ownedMesh.Running) {
            meshWasOwned = false;
            var errors = ownedMesh.Errors;
            Console.WriteLine($"Mesh node stopped (exit {ownedMesh.ExitCode?.ToString() ?? "unknown"})." + (errors.Length > 0 ? " " + errors : ""));
        }
        var detail = status.Details.Count > 0 ? string.Join("; ", status.Details) : "";
        var (tone, glyph, pill, text) = status.Running
            ? (Tone.Good, Glyph.Dot, "Running", ownedMesh.Running ? "Running, started by this launcher. It stops when the launcher closes." : "Running on 127.0.0.1.")
            : status.Summary == "Not answering"
                ? (Tone.Bad, Glyph.Alert, "Not answering", detail.Length > 0 ? detail : "The mesh node is not answering.")
                : (Tone.Idle, Glyph.Ring, "Stopped", detail.Length > 0 ? detail : "Not running.");
        meshState.Set(tone, glyph, pill, text);
        if (meshPage != null) navRail.SetStatus(meshPage, tone);
        if (peers != null) UpdatePeerList(peers);
        else if (!status.Running && meshPeers != null) meshPeers.Items.Clear();
        if (!meshShowingSpecial && meshDetails != null)
            meshDetails.Text = BuildMeshOverview(status.Details);
        UpdateMeshButtons();
    }

    private void UpdatePeerList(IReadOnlyList<MeshPeerSummary> peers) {
        if (meshPeers == null) return;
        var selectedId = meshPeers.SelectedItems.Count > 0 ? meshPeers.SelectedItems[0].Text : null;
        meshPeers.BeginUpdate();
        try {
            meshPeers.Items.Clear();
            foreach (var peer in peers) {
                var item = new ListViewItem(peer.PeerId);
                item.SubItems.Add(peer.Connected ? "connected" : "offline");
                item.SubItems.Add(peer.Scopes.Count > 0 ? string.Join(",", peer.Scopes) : "none");
                item.SubItems.Add(peer.Label ?? "");
                meshPeers.Items.Add(item);
                if (selectedId != null && string.Equals(peer.PeerId, selectedId, StringComparison.Ordinal))
                    item.Selected = true;
            }
        } finally {
            meshPeers.EndUpdate();
        }
    }

    private async Task StartMesh() {
        if (meshBusy || meshProfile is not { Enabled: true } mesh || meshState == null) return;
        meshBusy = true;
        meshShowingSpecial = false;
        UpdateMeshButtons();
        try {
            if (ownedMesh.Running) {
                Console.WriteLine("Mesh node is already running from this launcher.");
                return;
            }
            var state = LocalMesh.StateDir(root);
            meshState.Set(Tone.Busy, Glyph.Arc, "Checking PHP", "Looking for PHP 8.6+ with sodium...");
            var (chosen, tried, downloaded) = await LocalMesh.EnsurePhp(mesh, hostMain?.Bot, state, Program.RequiredMeshPhp(),
                onStatus: msg => {
                    if (!IsDisposed && IsHandleCreated)
                        BeginInvoke(() => meshState?.Set(Tone.Busy, Glyph.Arc, "Setting up PHP", msg));
                });
            if (chosen == null) {
                var msg = LocalMesh.DescribeNoPhp(tried);
                Console.WriteLine("Mesh node: " + msg);
                meshState.Set(Tone.Bad, Glyph.Alert, "PHP required", msg);
                if (meshDetails != null) meshDetails.Text = msg;
                return;
            }
            if (downloaded)
                Console.WriteLine($"Mesh node: installed pinned portable PHP {chosen.Version} at {chosen.Path}.");
            ownedMesh.Start(LocalMesh.Serve(mesh, chosen.Path, state));
            meshWasOwned = true;
            meshState.Set(Tone.Busy, Glyph.Arc, "Starting", "Starting rigmesh node with " + chosen.Path + "...");
            var ready = await LocalMesh.WaitReady(state, () => ownedMesh.Running);
            meshStatus = ready;
            if (!ready.Running) {
                var lines = new List<string> { ready.Summary };
                lines.AddRange(ready.Details);
                var errors = ownedMesh.Errors;
                if (errors.Length > 0) lines.Add(errors);
                if (meshDetails != null) meshDetails.Text = string.Join(Environment.NewLine, lines);
                meshState.Set(Tone.Bad, Glyph.Alert, "Failed", ready.Summary);
                Console.WriteLine("Mesh node did not start: " + string.Join("; ", lines));
                if (!ownedMesh.Running) meshWasOwned = false;
            } else {
                Console.WriteLine("Mesh node started.");
            }
        } catch (Exception e) when (e is Win32Exception or IOException or InvalidOperationException or InvalidDataException or HttpRequestException) {
            Console.WriteLine("Mesh node: " + e.Message);
            meshState.Set(Tone.Bad, Glyph.Alert, "Failed", e.Message);
            if (meshDetails != null) meshDetails.Text = e.Message;
        } finally {
            try { await meshRefresh; } catch (Exception) { }
            meshBusy = false;
            if (meshStatus?.Running == true) await RefreshMesh();
            else UpdateMeshButtons();
        }
    }

    private async Task StopMesh(bool confirm) {
        if (meshBusy || meshProfile is not { Enabled: true } || meshState == null) return;
        if (confirm && MessageBox.Show(this, "Stop the local rigmesh node?", "Civ13 Launcher",
                MessageBoxButtons.OKCancel, MessageBoxIcon.Question) != DialogResult.OK) return;
        meshBusy = true;
        meshShowingSpecial = false;
        UpdateMeshButtons();
        meshState.Set(Tone.Busy, Glyph.Arc, "Stopping", "Asking the rigmesh node to stop...");
        try {
            await LocalMesh.Shutdown(LocalMesh.StateDir(root));
            if (ownedMesh.Running) await ownedMesh.WaitForExit(LocalMesh.StopLimit);
            if (!ownedMesh.Running) meshWasOwned = false;
        } catch (Exception e) when (e is Win32Exception or IOException or InvalidOperationException) {
            Console.WriteLine("Mesh node: " + e.Message);
        } finally {
            try { await meshRefresh; } catch (Exception) { }
            meshBusy = false;
            await RefreshMesh();
        }
    }

    private async Task RunMeshDoctor() {
        if (meshBusy || meshProfile is not { Enabled: true } || meshDetails == null) return;
        meshBusy = true;
        UpdateMeshButtons();
        try {
            var lines = await LocalMesh.Doctor(LocalMesh.StateDir(root));
            meshShowingSpecial = true;
            meshDetails.Text = "Doctor report:" + Environment.NewLine + string.Join(Environment.NewLine, lines);
        } catch (Exception e) when (e is IOException or TimeoutException or System.Net.Sockets.SocketException or InvalidDataException) {
            meshShowingSpecial = true;
            meshDetails.Text = "Doctor failed: " + e.Message;
        } finally {
            meshBusy = false;
            UpdateMeshButtons();
        }
    }

    private async Task BeginMeshPair() {
        if (meshBusy || meshDetails == null) return;
        var (control, problem) = LocalMesh.ControlClient(LocalMesh.StateDir(root));
        if (control == null) { ShowMeshError(problem ?? "Mesh node is not running."); return; }

        using var dialog = new Form {
            Text = "Begin mesh pairing", StartPosition = FormStartPosition.CenterParent,
            AutoScaleMode = AutoScaleMode.Dpi, Font = new Font("Segoe UI", 9.75f),
            AutoSize = true, AutoSizeMode = AutoSizeMode.GrowAndShrink,
            FormBorderStyle = FormBorderStyle.FixedDialog, MinimizeBox = false, MaximizeBox = false,
        };
        var layout = new TableLayoutPanel { AutoSize = true, ColumnCount = 1, Padding = new Padding(12) };
        layout.Controls.Add(new Label { Text = "Choose scopes and lifetime for the single-use pairing token:", AutoSize = true, Margin = new Padding(0, 0, 0, 6) });
        var observe = new CheckBox { Text = "observe (read status and diagnose)", Checked = true, AutoSize = true };
        var lifecycle = new CheckBox { Text = "lifecycle (start, stop, restart, freeze, thaw)", Checked = false, AutoSize = true };
        var controlScope = new CheckBox { Text = "control (heal and safe manager fixes)", Checked = false, AutoSize = true };
        layout.Controls.Add(observe);
        layout.Controls.Add(lifecycle);
        layout.Controls.Add(controlScope);
        var ttlRow = new FlowLayoutPanel { AutoSize = true, Margin = new Padding(0, 6, 0, 6) };
        ttlRow.Controls.Add(new Label { Text = "Expires in (seconds):", AutoSize = true, Margin = new Padding(0, 4, 6, 0) });
        var ttl = new NumericUpDown { Minimum = 30, Maximum = 3600, Value = 300, Width = 80 };
        ttlRow.Controls.Add(ttl);
        layout.Controls.Add(ttlRow);
        var actions = new FlowLayoutPanel { AutoSize = true, FlowDirection = FlowDirection.RightToLeft, Dock = DockStyle.Fill };
        var cancel = new Button { Text = "Cancel", DialogResult = DialogResult.Cancel, AutoSize = true };
        var ok = new Button { Text = "Generate token", DialogResult = DialogResult.OK, AutoSize = true };
        actions.Controls.Add(cancel);
        actions.Controls.Add(ok);
        layout.Controls.Add(actions);
        dialog.Controls.Add(layout);
        dialog.AcceptButton = ok;
        dialog.CancelButton = cancel;
        LauncherSkin.Apply(dialog);
        if (dialog.ShowDialog(this) != DialogResult.OK) return;

        var scopes = SelectedScopes(observe, lifecycle, controlScope);
        if (scopes.Count == 0) { ShowMeshError("Select at least one scope."); return; }

        meshBusy = true;
        UpdateMeshButtons();
        try {
            var res = await control.PairBegin(scopes, (int)ttl.Value);
            if (!res.Ok || res.Value == null) { ShowMeshError("Pair begin failed: " + (res.Error ?? "unknown error")); return; }
            ShowPairingTokenDialog(res.Value);
        } catch (Exception e) when (e is IOException or TimeoutException or System.Net.Sockets.SocketException or InvalidDataException or ArgumentException) {
            ShowMeshError("Pair begin failed: " + e.Message);
        } finally {
            meshBusy = false;
            UpdateMeshButtons();
        }
    }

    private void ShowPairingTokenDialog(MeshPairOffer offer) {
        using var dialog = new Form {
            Text = "Single-use pairing token", StartPosition = FormStartPosition.CenterParent,
            AutoScaleMode = AutoScaleMode.Dpi, Font = new Font("Segoe UI", 9.75f),
            AutoSize = true, AutoSizeMode = AutoSizeMode.GrowAndShrink,
            FormBorderStyle = FormBorderStyle.FixedDialog, MinimizeBox = false, MaximizeBox = false,
        };
        var layout = new TableLayoutPanel { AutoSize = true, ColumnCount = 1, Padding = new Padding(12) };
        layout.Controls.Add(new Label {
            Text = "Share this token only out of band. It is never saved or logged by the launcher.",
            AutoSize = true, MaximumSize = new Size(460, 0), Margin = new Padding(0, 0, 0, 6)
        });
        var tokenBox = new TextBox {
            ReadOnly = true, Width = 460, Text = offer.Token,
            Font = new Font(FontFamily.GenericMonospace, 9f), AccessibleName = "Pairing token"
        };
        layout.Controls.Add(tokenBox);
        layout.Controls.Add(new Label { Text = "Scopes: " + string.Join(", ", offer.Scopes), AutoSize = true, Margin = new Padding(0, 6, 0, 2) });
        if (offer.ExpiresUnix is { } exp)
            layout.Controls.Add(new Label { Text = "Expires: " + DateTimeOffset.FromUnixTimeSeconds(exp).ToLocalTime().ToString("u"), AutoSize = true });
        if (offer.Address != null)
            layout.Controls.Add(new Label { Text = "Address: " + offer.Address, AutoSize = true });
        var actions = new FlowLayoutPanel { AutoSize = true, Margin = new Padding(0, 8, 0, 0) };
        var copy = new Button { Text = "Copy token", AutoSize = true };
        copy.Click += (_, _) => Clipboard.SetText(tokenBox.Text);
        var close = new Button { Text = "Close", DialogResult = DialogResult.OK, AutoSize = true, Margin = new Padding(8, 0, 0, 0) };
        actions.Controls.Add(copy);
        actions.Controls.Add(close);
        layout.Controls.Add(actions);
        dialog.Controls.Add(layout);
        dialog.AcceptButton = close;
        LauncherSkin.Apply(dialog);
        dialog.ShowDialog(this);
        tokenBox.Text = "";
    }

    private async Task AcceptMeshPair() {
        if (meshBusy) return;
        var (control, problem) = LocalMesh.ControlClient(LocalMesh.StateDir(root));
        if (control == null) { ShowMeshError(problem ?? "Mesh node is not running."); return; }

        using var dialog = new Form {
            Text = "Accept mesh pairing", StartPosition = FormStartPosition.CenterParent,
            AutoScaleMode = AutoScaleMode.Dpi, Font = new Font("Segoe UI", 9.75f),
            AutoSize = true, AutoSizeMode = AutoSizeMode.GrowAndShrink,
            FormBorderStyle = FormBorderStyle.FixedDialog, MinimizeBox = false, MaximizeBox = false,
        };
        var layout = new TableLayoutPanel { AutoSize = true, ColumnCount = 1, Padding = new Padding(12) };
        layout.Controls.Add(new Label { Text = "Pairing token (single-use):", AutoSize = true });
        var tokenBox = new TextBox { Width = 420, UseSystemPasswordChar = true, AccessibleName = "Pairing token" };
        layout.Controls.Add(tokenBox);
        layout.Controls.Add(new Label { Text = "Peer public key (base64 Ed25519):", AutoSize = true, Margin = new Padding(0, 6, 0, 0) });
        var publicKeyBox = new TextBox { Width = 420, Font = new Font(FontFamily.GenericMonospace, 9f), AccessibleName = "Peer public key" };
        layout.Controls.Add(publicKeyBox);
        layout.Controls.Add(new Label { Text = "Peer address (optional host:port):", AutoSize = true, Margin = new Padding(0, 6, 0, 0) });
        var addressBox = new TextBox { Width = 420, AccessibleName = "Peer address" };
        layout.Controls.Add(addressBox);
        layout.Controls.Add(new Label { Text = "Scopes granted to the peer:", AutoSize = true, Margin = new Padding(0, 6, 0, 2) });
        var observe = new CheckBox { Text = "observe", Checked = true, AutoSize = true };
        var lifecycle = new CheckBox { Text = "lifecycle", Checked = false, AutoSize = true };
        var controlScope = new CheckBox { Text = "control", Checked = false, AutoSize = true };
        layout.Controls.Add(observe);
        layout.Controls.Add(lifecycle);
        layout.Controls.Add(controlScope);
        var actions = new FlowLayoutPanel { AutoSize = true, FlowDirection = FlowDirection.RightToLeft, Dock = DockStyle.Fill, Margin = new Padding(0, 8, 0, 0) };
        var cancel = new Button { Text = "Cancel", DialogResult = DialogResult.Cancel, AutoSize = true };
        var ok = new Button { Text = "Accept pairing", DialogResult = DialogResult.OK, AutoSize = true };
        actions.Controls.Add(cancel);
        actions.Controls.Add(ok);
        layout.Controls.Add(actions);
        dialog.Controls.Add(layout);
        dialog.AcceptButton = ok;
        dialog.CancelButton = cancel;
        LauncherSkin.Apply(dialog);
        var accepted = dialog.ShowDialog(this) == DialogResult.OK;
        var token = tokenBox.Text.Trim();
        var publicKey = publicKeyBox.Text.Trim();
        var address = string.IsNullOrWhiteSpace(addressBox.Text) ? null : addressBox.Text.Trim();
        tokenBox.Text = "";
        publicKeyBox.Text = "";
        if (!accepted) return;

        if (string.IsNullOrEmpty(publicKey)) { ShowMeshError("Enter the peer's base64 Ed25519 public key."); return; }
        var scopes = SelectedScopes(observe, lifecycle, controlScope);
        if (scopes.Count == 0) { ShowMeshError("Select at least one scope."); return; }

        meshBusy = true;
        UpdateMeshButtons();
        try {
            var res = await control.PairAccept(token, address, scopes, publicKey);
            if (!res.Ok) { ShowMeshError("Pair accept failed: " + (res.Error ?? "unknown error")); return; }
            Console.WriteLine("Mesh pairing accepted (scopes: " + string.Join(",", scopes) + ").");
        } catch (Exception e) when (e is IOException or TimeoutException or System.Net.Sockets.SocketException or InvalidDataException or ArgumentException) {
            ShowMeshError("Pair accept failed: " + e.Message);
        } finally {
            meshBusy = false;
            await RefreshMesh();
        }
    }

    private async Task RevokeMeshPeer() {
        if (meshBusy) return;
        var (control, problem) = LocalMesh.ControlClient(LocalMesh.StateDir(root));
        if (control == null) { ShowMeshError(problem ?? "Mesh node is not running."); return; }
        var peerId = meshPeers?.SelectedItems.Count > 0 ? meshPeers.SelectedItems[0].Text : PromptMeshText("Revoke mesh peer", "Peer ID to revoke:");
        if (string.IsNullOrWhiteSpace(peerId)) return;
        peerId = peerId.Trim();
        if (MessageBox.Show(this, $"Revoke peer '{peerId}'?", "Civ13 Launcher",
                MessageBoxButtons.OKCancel, MessageBoxIcon.Warning) != DialogResult.OK) return;

        meshBusy = true;
        UpdateMeshButtons();
        try {
            var res = await control.Revoke(peerId);
            if (!res.Ok) { ShowMeshError("Revoke failed: " + (res.Error ?? "unknown error")); return; }
            Console.WriteLine("Revoked mesh peer " + peerId + ".");
        } catch (Exception e) when (e is IOException or TimeoutException or System.Net.Sockets.SocketException or InvalidDataException or ArgumentException) {
            ShowMeshError("Revoke failed: " + e.Message);
        } finally {
            meshBusy = false;
            await RefreshMesh();
        }
    }

    private async Task SyncMeshTunnels() {
        if (meshBusy || meshDetails == null) return;
        var (control, problem) = LocalMesh.ControlClient(LocalMesh.StateDir(root));
        if (control == null) { ShowMeshError(problem ?? "Mesh node is not running."); return; }
        var plan = LocalMesh.PlanTunnels(host?.Control);

        meshBusy = true;
        UpdateMeshButtons();
        try {
            var res = await control.SyncTunnels(plan.Specs);
            var lines = new List<string>();
            foreach (var warning in plan.Warnings) lines.Add("warning: " + warning);
            if (!res.Ok || res.Value == null) {
                lines.Add("Sync tunnels failed: " + (res.Error ?? "unknown error"));
            } else {
                lines.Add($"Synced {plan.Specs.Count} tunnel(s).");
                foreach (var t in res.Value)
                    lines.Add($"  {t.Purpose} {t.RegionId} 127.0.0.1:{t.LocalPort} -> {t.PeerId}:{t.RemotePort} ({(t.Active ? "active" : "inactive")})" + (t.Error != null ? " " + t.Error : ""));
            }
            meshShowingSpecial = true;
            meshDetails.Text = string.Join(Environment.NewLine, lines);
        } catch (Exception e) when (e is IOException or TimeoutException or System.Net.Sockets.SocketException or InvalidDataException or ArgumentException) {
            meshShowingSpecial = true;
            meshDetails.Text = "Sync tunnels failed: " + e.Message;
        } finally {
            meshBusy = false;
            UpdateMeshButtons();
        }
    }

    private async Task EmergencyStopMesh() {
        if (meshBusy) return;
        var (control, problem) = LocalMesh.ControlClient(LocalMesh.StateDir(root));
        if (control == null) { ShowMeshError(problem ?? "Mesh node is not running."); return; }
        var reason = PromptMeshText("Mesh emergency stop", "Optional reason (stops all remote mesh traffic):");
        if (reason == null) return;
        if (MessageBox.Show(this, "Activate mesh emergency stop now?", "Civ13 Launcher",
                MessageBoxButtons.OKCancel, MessageBoxIcon.Warning) != DialogResult.OK) return;

        meshBusy = true;
        UpdateMeshButtons();
        try {
            var res = await control.EmergencyStop(string.IsNullOrWhiteSpace(reason) ? null : reason.Trim());
            if (!res.Ok) { ShowMeshError("Emergency stop failed: " + (res.Error ?? "unknown error")); return; }
            Console.WriteLine("Mesh emergency stop activated.");
        } catch (Exception e) when (e is IOException or TimeoutException or System.Net.Sockets.SocketException or InvalidDataException) {
            ShowMeshError("Emergency stop failed: " + e.Message);
        } finally {
            meshBusy = false;
            await RefreshMesh();
        }
    }

    private string? PromptMeshText(string title, string label) {
        using var dialog = new Form {
            Text = title, StartPosition = FormStartPosition.CenterParent,
            AutoScaleMode = AutoScaleMode.Dpi, Font = new Font("Segoe UI", 9.75f),
            AutoSize = true, AutoSizeMode = AutoSizeMode.GrowAndShrink,
            FormBorderStyle = FormBorderStyle.FixedDialog, MinimizeBox = false, MaximizeBox = false,
        };
        var layout = new TableLayoutPanel { AutoSize = true, ColumnCount = 1, Padding = new Padding(12) };
        layout.Controls.Add(new Label { Text = label, AutoSize = true });
        var input = new TextBox { Width = 360 };
        layout.Controls.Add(input);
        var actions = new FlowLayoutPanel { AutoSize = true, FlowDirection = FlowDirection.RightToLeft, Dock = DockStyle.Fill, Margin = new Padding(0, 8, 0, 0) };
        var cancel = new Button { Text = "Cancel", DialogResult = DialogResult.Cancel, AutoSize = true };
        var ok = new Button { Text = "OK", DialogResult = DialogResult.OK, AutoSize = true };
        actions.Controls.Add(cancel);
        actions.Controls.Add(ok);
        layout.Controls.Add(actions);
        dialog.Controls.Add(layout);
        dialog.AcceptButton = ok;
        dialog.CancelButton = cancel;
        LauncherSkin.Apply(dialog);
        return dialog.ShowDialog(this) == DialogResult.OK ? input.Text : null;
    }

    private static List<string> SelectedScopes(CheckBox observe, CheckBox lifecycle, CheckBox controlScope) {
        var scopes = new List<string>();
        if (observe.Checked) scopes.Add(MeshScopes.Observe);
        if (lifecycle.Checked) scopes.Add(MeshScopes.Lifecycle);
        if (controlScope.Checked) scopes.Add(MeshScopes.Control);
        return scopes;
    }

    private void ShowMeshError(string message) {
        Console.WriteLine("Mesh: " + message);
        MessageBox.Show(this, message, "Civ13 Launcher", MessageBoxButtons.OK, MessageBoxIcon.Warning);
    }

    private void StopMeshOnClose() {
        meshPoll?.Dispose();
        if (ownedMesh.Running) {
            var state = LocalMesh.StateDir(root);
            try {
                Task.Run(async () => {
                    await LocalMesh.Shutdown(state);
                    await ownedMesh.WaitForExit(TimeSpan.FromSeconds(2));
                }).Wait(TimeSpan.FromSeconds(3));
            } catch (AggregateException) { }
        }
        ownedMesh.Dispose();
    }
}
