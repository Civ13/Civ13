using System.ComponentModel;
using System.Drawing;
using System.Windows.Forms;

namespace Civ13.Launcher.Gui;

// Mesh tab: runs BSM's local rigmesh sidecar (tools/mesh-node) over 127.0.0.1 loopback IPC only,
// and shows its status and doctor report. Networking stays off until pairing is added.
internal sealed partial class LauncherWindow {
    private readonly OwnedBot ownedMesh = new("mesh node");
    private HostMesh? meshProfile;
    private string? meshConfigProblem;
    private StatusLine? meshState;
    private TextBox? meshDetails;
    private Button? meshStart, meshStop, meshRefreshButton, meshDoctor;
    private System.Windows.Forms.Timer? meshPoll;
    private MeshStatus? meshStatus;
    private bool meshBusy, meshWasOwned, meshShowingDoctor;
    private Task meshRefresh = Task.CompletedTask;

    private TabPage BuildMeshPage(HostProfile profile) {
        meshProfile = profile.Mesh;
        meshConfigProblem = profile.MeshProblem;
        var page = new TabPage("Mesh") { Padding = new Padding(10) };
        var layout = new TableLayoutPanel { Dock = DockStyle.Fill, ColumnCount = 2 };
        layout.ColumnStyles.Add(new ColumnStyle(SizeType.AutoSize));
        layout.ColumnStyles.Add(new ColumnStyle(SizeType.Percent, 100));
        var rowCount = 0;
        void Row(string name, string value) {
            layout.Controls.Add(new Label { Text = name, AutoSize = true, Font = new Font(Font, FontStyle.Bold), Margin = new Padding(0, 3, 12, 3) });
            layout.Controls.Add(new Label { Text = value, AutoSize = true, Margin = new Padding(0, 3, 0, 3) });
            rowCount++;
        }
        if (profile.Mesh is { } mesh) {
            Row("Node folder", mesh.Root);
            Row("PHP", mesh.Php ?? "Host PHP (bot.php or PATH, 8.6+ with sodium), else pinned portable PHP");
            Row("State folder", LocalMesh.StateDir(root));
            Row("Network", "Loopback only (127.0.0.1); peers stay off until pairing is added");
        } else {
            Row("Configuration", "host.json mesh could not be loaded (hosting is unaffected)");
            Row("State folder", LocalMesh.StateDir(root));
        }
        meshState = new StatusLine { Margin = new Padding(0, 10, 0, 6) };
        layout.Controls.Add(meshState);
        layout.SetColumnSpan(meshState, 2);
        var buttons = new FlowLayoutPanel { AutoSize = true, Margin = new Padding(0) };
        meshStart = new Button { Text = "Start", AutoSize = true, Enabled = false, Margin = new Padding(0, 6, 0, 6) };
        meshStart.Click += async (_, _) => await StartMesh();
        meshStop = new Button { Text = "Stop", AutoSize = true, Enabled = false, Margin = new Padding(8, 6, 0, 6) };
        meshStop.Click += async (_, _) => await StopMesh(confirm: true);
        meshRefreshButton = new Button { Text = "Refresh", AutoSize = true, Enabled = false, Margin = new Padding(8, 6, 0, 6) };
        meshRefreshButton.Click += async (_, _) => { meshShowingDoctor = false; await RefreshMesh(); };
        meshDoctor = new Button { Text = "Doctor", AutoSize = true, Enabled = false, Margin = new Padding(8, 6, 0, 6) };
        meshDoctor.Click += async (_, _) => await RunMeshDoctor();
        buttons.Controls.Add(meshStart);
        buttons.Controls.Add(meshStop);
        buttons.Controls.Add(meshRefreshButton);
        buttons.Controls.Add(meshDoctor);
        layout.Controls.Add(buttons);
        layout.SetColumnSpan(buttons, 2);
        meshDetails = new TextBox {
            Dock = DockStyle.Fill, Multiline = true, ReadOnly = true, ScrollBars = ScrollBars.Both, WordWrap = false,
            Font = new Font(FontFamily.GenericMonospace, 9f)
        };
        layout.Controls.Add(meshDetails);
        layout.SetColumnSpan(meshDetails, 2);
        for (var row = 0; row < rowCount + 2; row++) layout.RowStyles.Add(new RowStyle(SizeType.AutoSize));
        layout.RowStyles.Add(new RowStyle(SizeType.Percent, 100));
        page.Controls.Add(layout);

        if (meshConfigProblem != null) {
            meshState.Set(Tone.Bad, Glyph.Alert, "Problem", meshConfigProblem);
            meshDetails.Text = meshConfigProblem;
            UpdateMeshButtons();
        } else if (meshProfile is { Enabled: false }) {
            meshState.Set(Tone.Idle, Glyph.Dash, "Disabled", "host.json mesh.enabled is false. Set it to true to run the node from this launcher.");
            meshDetails.Text = "Mesh node is disabled in host.json.";
            UpdateMeshButtons();
        } else if (meshProfile is { Enabled: true }) {
            meshState.Set(Tone.Idle, Glyph.Arc, "Checking", "");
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
    }

    private Task RefreshMesh() {
        if (meshBusy || meshProfile is not { Enabled: true } || meshState == null || !meshRefresh.IsCompleted) return Task.CompletedTask;
        return meshRefresh = ReadMeshStatus();
    }

    private async Task ReadMeshStatus() {
        if (meshState == null) return;
        MeshStatus status;
        try {
            status = await LocalMesh.Status(LocalMesh.StateDir(root));
        } catch (Exception e) when (e is IOException or TimeoutException or System.Net.Sockets.SocketException or InvalidDataException) {
            status = new MeshStatus(false, "Not answering", [e.Message]);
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
        if (!meshShowingDoctor && meshDetails != null)
            meshDetails.Text = string.Join(Environment.NewLine, status.Details);
        UpdateMeshButtons();
    }

    private async Task StartMesh() {
        if (meshBusy || meshProfile is not { Enabled: true } mesh || meshState == null) return;
        meshBusy = true;
        meshShowingDoctor = false;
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
        meshShowingDoctor = false;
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
            meshShowingDoctor = true;
            meshDetails.Text = "Doctor report:" + Environment.NewLine + string.Join(Environment.NewLine, lines);
        } catch (Exception e) when (e is IOException or TimeoutException or System.Net.Sockets.SocketException or InvalidDataException) {
            meshShowingDoctor = true;
            meshDetails.Text = "Doctor failed: " + e.Message;
        } finally {
            meshBusy = false;
            UpdateMeshButtons();
        }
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
