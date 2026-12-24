using System.Drawing;
using System.Drawing.Imaging;
using System.Text.Json;
using System.Windows.Forms;

namespace Civ13.Launcher.Gui;

// Civ13.exe --render-tabs <launcher data folder> <output folder>: draws the hosting tabs to PNG files so a
// change to how the launcher looks can be reviewed without a host. It builds the same window from that
// folder's host.json, asks its scripts for status and update checks only (tests/render/host_fixture.py
// makes a pretend setup that answers in every state), and skips launcher updates, BYOND and public networking.
internal sealed partial class LauncherWindow {
    public static int RenderTabs(string root, string output, Version version) {
        var exit = 1;
        var thread = new Thread(() => {
            // 96 DPI whatever the screen, so two renders of the same change are comparable.
            Application.SetHighDpiMode(HighDpiMode.DpiUnaware);
            Application.EnableVisualStyles();
            Application.SetCompatibleTextRenderingDefault(false);
            var fixture = new PlayRefreshFixture();
            using var window = new LauncherWindow(root, version, output, fixture, () => fixture.GatewayTick) {
                StartPosition = FormStartPosition.Manual, Location = new Point(-20000, -20000), ShowInTaskbar = false,
            };
            Application.ThreadException += (_, e) => { Console.Error.WriteLine("Render failed: " + e.Exception.Message); window.Close(); };
            Application.Run(window);
            exit = window.renderExit;
        });
        thread.SetApartmentState(ApartmentState.STA);
        thread.Start();
        thread.Join();
        return exit;
    }

    private Rectangle RenderBounds(Bitmap image, Control control) {
        // DrawToBitmap includes the non-client frame, unlike PointToClient.
        var start = control.PointToScreen(Point.Empty);
        start.Offset(-Left, -Top);
        return Rectangle.Intersect(new Rectangle(start, control.ClientSize), new Rectangle(0, 0, image.Width, image.Height));
    }

    private void VerifyDarkSurfaces(Bitmap image, TabPage page) {
        int canvas = 0, content = 0;
        var bounds = RenderBounds(image, page);
        for (var y = bounds.Top; y < bounds.Bottom; y += 16)
            for (var x = bounds.Left; x < bounds.Right; x += 16) {
                var pixel = image.GetPixel(x, y).ToArgb();
                if (pixel == LauncherSkin.Canvas.ToArgb()) canvas++;
                if (pixel == LauncherSkin.Surface.ToArgb() || pixel == LauncherSkin.Raised.ToArgb()) content++;
            }
        if (canvas < 10 || content < 5)
            throw new InvalidOperationException($"Dark surfaces missing from the {page.Text} render.");
        var logArea = RenderBounds(image, log);
        var logSurface = 0;
        for (var y = logArea.Top; y < logArea.Bottom; y += 16)
            for (var x = logArea.Left; x < logArea.Right; x += 16)
                if (image.GetPixel(x, y).ToArgb() == LauncherSkin.Surface.ToArgb()) logSurface++;
        if (logSurface < 10) throw new InvalidOperationException("The launcher log is not using the dark skin.");
    }

    private void VerifyDisabledButtonInk(Bitmap image) {
        var button = signInButton;
        if (button.Enabled) return;
        var bounds = RenderBounds(image, button);
        var ink = LauncherSkin.Muted;
        var samples = 0;
        for (var y = bounds.Top; y < bounds.Bottom; y++)
            for (var x = bounds.Left; x < bounds.Right; x++) {
                var pixel = image.GetPixel(x, y);
                // Allow modest antialiasing variation; neither the native rim nor the raised surface is this color.
                if (Math.Abs(pixel.R - ink.R) < 12 && Math.Abs(pixel.G - ink.G) < 12
                    && Math.Abs(pixel.B - ink.B) < 12 && ++samples >= 4) return;
            }
        throw new InvalidOperationException("Disabled buttons are not using readable dark-mode ink.");
    }

    private int renderExit = 1;

    private sealed class PlayRefreshFixture : IServerDiscovery {
        private bool initial = true;
        internal bool ShowDormant { get; set; }
        internal GameTarget? LastWake { get; private set; }
        internal long GatewayTick { get; set; }
        internal int GatewayChecks { get; private set; }
        internal Func<Task<string?>> GatewayReply { get; set; } = () => Task.FromResult<string?>("awake");

        public Task<ServerSnapshot> Fetch(string provider) {
            var targets = ServerCatalog.Candidates(provider);
            if (initial) {
                initial = false;
                return Task.FromResult(new ServerSnapshot(targets.Select(target => new GameServer(target, 0, "Gaia", "Nomads",
                    "", "", null, new DateTimeOffset(2026, 12, 3, 12, 0, 0, TimeSpan.Zero))).ToArray(), 0));
            }
            if (ShowDormant)
                return Task.FromResult(new ServerSnapshot([], 1, Dormant: [new(targets[1], "asleep", 0, "Gaia", "Nomads", null, 15)]));
            return Task.FromResult(new ServerSnapshot([], 1) { RoutedTargets = [targets[1]] });
        }

        public Task<VerifiedGameServer> Recheck(GameServer selected) =>
            Task.FromException<VerifiedGameServer>(new TopicWaitException(TimeSpan.FromMinutes(2)));

        public Task<string?> CheckGateway(string provider) {
            GatewayChecks++;
            return GatewayReply();
        }

        public Task<VerifiedGameServer> WakeAndVerify(DormantServer server, Action<string> progress,
            CancellationToken token = default, Func<Task>? prepareJoin = null) {
            LastWake = server.Target;
            return Task.FromException<VerifiedGameServer>(new TopicWaitException(TimeSpan.FromMinutes(2)));
        }
    }

    private void VerifyPlayRefresh() {
        tabs.SelectedIndex = 0;
        valRadio.Checked = true;
        if (serverList.Items.Count != 2) throw new InvalidOperationException("Play did not list both directly answering worlds.");
        refreshButton.PerformClick();
        if (serverList.Items.Count != 1 || serverList.Items[0].Tag is not GameServer gate || gate.Port != ServerCatalog.GatePort(gate.Provider) ||
            !serverList.Items[0].SubItems[^1].Text.StartsWith("Not responding; last seen ", StringComparison.Ordinal))
            throw new InvalidOperationException("Play Refresh did not remove the withheld world and keep the gate's last-seen row.");
    }

    private async Task VerifyPlayPendingReselection() {
        var fixture = (PlayRefreshFixture)discovery;
        fixture.ShowDormant = true;
        refreshButton.PerformClick();
        var sleeping = serverList.Items.Cast<ListViewItem>().SingleOrDefault(item => item.Tag is DormantServer);
        if (Selected() is not { } gate || sleeping == null)
            throw new InvalidOperationException("Play did not keep its selected gate beside the sleeping world.");

        byond = "fixture"; // The fake discovery never returns a successful verification or launches BYOND.
        UpdateJoinButton();
        joinButton.PerformClick();
        if (pending != gate || !cancelButton.Visible || joinButton.Enabled)
            throw new InvalidOperationException("The gate recheck did not enter its wait state.");
        await VerifyGatewayCheck(fixture, gate);
        cancelButton.PerformClick();
        if (pending != null || waitTimer.Enabled || !joinButton.Enabled || Selected() != gate)
            throw new InvalidOperationException("Cancel did not clear the wait and keep the gate selected.");

        joinButton.PerformClick();
        if (pending != gate) throw new InvalidOperationException("The fixture did not start a second gate recheck.");
        serverList.SelectedItems[0].Selected = false;
        sleeping.Selected = true;
        if (SelectedDormant() is not { } chosen || pending != null || cancelButton.Visible || waitTimer.Enabled ||
            joinButton.Text != "Wake and join" || !joinButton.Enabled)
            throw new InvalidOperationException("Selecting a sleeping world left the previous gate recheck pending.");
        joinButton.PerformClick();
        if (fixture.LastWake != chosen.Target)
            throw new InvalidOperationException("Wake and join did not act on the selected sleeping world.");
        officialRadio.Checked = true;
        if (gatewayCheckButton.Visible)
            throw new InvalidOperationException("The Gateway check appeared for a provider without a gateway.");
    }

    private async Task VerifyGatewayCheck(PlayRefreshFixture fixture, GameServer gate) {
        var directReady = pendingReadyUtc;
        var response = new TaskCompletionSource<string?>();
        fixture.GatewayReply = () => response.Task;
        gatewayCheckButton.PerformClick();
        gatewayCheckButton.PerformClick();
        try {
            if (fixture.GatewayChecks != 1 || gatewayCheckButton.Enabled || refreshButton.Enabled || pending != gate)
                throw new InvalidOperationException("The Gateway check overlapped another request or disturbed the pending join.");
        } finally { response.SetResult("awake"); }
        await Task.Yield();
        if (!gatewayCheckButton.Enabled || gatewayCheckStatus.Text != "Host reports Gateway awake." ||
                pending != gate || pendingReadyUtc != directReady || joinButton.Enabled || fixture.LastWake != null)
            throw new InvalidOperationException("The Gateway result altered direct eligibility or woke a world.");

        fixture.GatewayReply = () => Task.FromException<string?>(new IOException("Controlled host failure"));
        fixture.GatewayTick += 1_999;
        gatewayCheckButton.PerformClick();
        if (fixture.GatewayChecks != 1) throw new InvalidOperationException("Gateway debounce allowed an early retry.");
        fixture.GatewayTick++;
        gatewayCheckButton.PerformClick();
        if (fixture.GatewayChecks != 2 || gatewayCheckStatus.Text != "Gateway status unavailable.")
            throw new InvalidOperationException("Gateway did not retry after two seconds or report an unavailable host.");

        fixture.GatewayReply = () => Task.FromResult<string?>("stopped");
        fixture.GatewayTick += 4_999;
        gatewayCheckButton.PerformClick();
        if (fixture.GatewayChecks != 2) throw new InvalidOperationException("Gateway failure backoff allowed an early retry.");
        fixture.GatewayTick++;
        gatewayCheckButton.PerformClick();
        if (fixture.GatewayChecks != 3 || gatewayCheckStatus.Text != "Host reports Gateway stopped." || pending != gate)
            throw new InvalidOperationException("Gateway did not retry after five seconds or changed the selected join.");
    }

    private async Task VerifyTranslatorRefresh(HostControl control) {
        await translatorRefresh;
        var delayed = new TaskCompletionSource<TranslatorStatus>(TaskCreationOptions.RunContinuationsAsynchronously);
        var running = LocalTranslator.ParseStatus(0, """{"ok":true,"configured":true,"running":true,"answering":true,"pid":77,"port":55581}""");
        var stopped = LocalTranslator.ParseStatus(0, """{"ok":true,"configured":true,"running":false,"stopped":true}""");
        var checks = 0;
        Task<TranslatorStatus> Read() => ++checks == 1 ? delayed.Task : Task.FromResult(stopped);
        var first = RefreshTranslator(control, Read);
        try {
            var tick = RefreshTranslator(control, Read);
            if (checks != 1 || !tick.IsCompletedSuccessfully)
                throw new InvalidOperationException("Translator started a second status check while the first was pending.");
        } finally { delayed.TrySetResult(running); }
        await first;
        await RefreshTranslator(control, Read);
        if (checks != 2 || translatorStatus is not { Stopped: true, Running: false })
            throw new InvalidOperationException("Translator did not apply the next status after its pending check completed.");
    }

    private async Task VerifyTransferAgentsRefresh(HostControl control) {
        await transferAgentsRefresh;
        var delayed = new TaskCompletionSource<TransferAgentsStatus>(TaskCreationOptions.RunContinuationsAsynchronously);
        var running = LocalTransferAgents.ParseStatus(0, """{"ok":true,"configured":true,"coordinator":true,"regions":{"gaia":{"name":"Gaia","port":1814,"running":true,"pid":77,"pids":[77],"answering":true,"active":0,"pending":0,"journal":1,"log":"C:/none/agent.log"}}}""");
        var stopped = LocalTransferAgents.ParseStatus(0, """{"ok":true,"configured":true,"coordinator":true,"regions":{"gaia":{"name":"Gaia","port":1814,"running":false,"stopped":true}}}""");
        var checks = 0;
        Task<TransferAgentsStatus> Read() => ++checks == 1 ? delayed.Task : Task.FromResult(stopped);
        var first = RefreshTransferAgents(control, Read);
        try {
            var tick = RefreshTransferAgents(control, Read);
            if (checks != 1 || !tick.IsCompletedSuccessfully)
                throw new InvalidOperationException("Transfer agents started a second status check while the first was pending.");
        } finally { delayed.TrySetResult(running); }
        await first;
        await RefreshTransferAgents(control, Read);
        if (checks != 2 || transferAgentsStatus is not { Regions.Count: 1 }
                || transferAgentsStatus.Regions[0] is not { Stopped: true, Running: false })
            throw new InvalidOperationException("Transfer agents did not apply the next status after its pending check completed.");
    }

    // The picker shows the second group, everything on the tab follows it, and the main world comes back as it was.
    private async Task VerifyServerGroups(string output) {
        async Task Shows(int index, string region) {
            groupPicker.SelectedIndex = index;
            for (var pass = 0; pass < 300 && (hostRefreshing || hostBoard?.Cards.Any(card => card.Id == region) != true); pass++) { Application.DoEvents(); await Task.Delay(100); }
            var expected = LocalHosting.GroupRegions(servedGroups[index].Group);
            if (hostBoard == null || host?.Control?.Group != servedGroups[index].Group || chosenRegion?.Invoke() != expected[0].Id
                    || mainlandRegion != expected.FirstOrDefault(entry => entry.Mainland)?.Id || !hostBoard.Cards.Select(card => card.Id).SequenceEqual(expected.Select(entry => entry.Id)))
                throw new InvalidOperationException($"The Host server tab does not show {servedGroups[index].Name} alone.");
        }
        tabs.SelectedTab = hostPage;
        var main = hostBoard!.Cards[0].Id;
        await Shows(1, "station");
        using (var image = new Bitmap(Width, Height)) {
            DrawToBitmap(image, new Rectangle(0, 0, Width, Height));
            image.Save(Path.Combine(output, "hostserver-station.png"), ImageFormat.Png);
        }
        await Shows(0, main);
        if (!ReferenceEquals(host, hostMain)) throw new InvalidOperationException("The main world is not the one host.json names.");
    }

    private async Task RenderTabsTo(string output) {
        var console = Console.Out;
        try {
            Console.SetOut(ConsoleBridge.LogWriter(log));
            host = LocalHosting.Load(root) ?? throw new InvalidDataException("No host.json in " + root + ".");
            AddHostTabs(host);
            startupDone = true;
            SetStatus($"Launcher {version.ToString(3)}  |  Drawn from {Path.Combine(root, LocalHosting.FileName)}");
            await RefreshHostState();
            await CheckAllUpdates();
            await RefreshHostState();
            if (botProfile != null) await RefreshBot();
            if (host.Control is { Group: not null } helpControl) await RefreshHelp(helpControl);
            if (host.Control is { Group: not null } transferControl) await RefreshTransferAgents(transferControl);
            if (darkMode.Checked && !SystemInformation.HighContrast) {
                // The dark fixture starts from its persisted setting, then exercises the same
                // toggle used by players after the host tabs and their child controls exist.
                if (BackColor != LauncherSkin.Canvas || hostBoard?.BackColor != LauncherSkin.Surface)
                    throw new InvalidOperationException("The stored dark skin did not reach the host board.");
                darkMode.Checked = false;
                if (BackColor == LauncherSkin.Canvas || hostBoard?.BackColor != Color.White
                    || tabs.DrawMode != TabDrawMode.Normal || serverList.OwnerDraw || darkMode.ForeColor != HeaderText)
                    throw new InvalidOperationException("The standard skin was not restored.");
                darkMode.Checked = true;
                if (!LauncherSkin.Load(root) || BackColor != LauncherSkin.Canvas || hostBoard?.BackColor != LauncherSkin.Surface
                    || tabs.DrawMode != TabDrawMode.OwnerDrawFixed || !serverList.OwnerDraw)
                    throw new InvalidOperationException("The dark skin could not be reapplied.");

                var scratch = Directory.CreateTempSubdirectory("ci-launcher-appearance-");
                try {
                    if (LauncherSkin.Load(scratch.FullName))
                        throw new InvalidOperationException("The standard skin should be the default.");
                    File.WriteAllText(Path.Combine(scratch.FullName, LauncherSkin.FileName), "unsupported");
                    if (LauncherSkin.Load(scratch.FullName))
                        throw new InvalidOperationException("An unknown appearance must not enable the dark skin.");
                    LauncherSkin.Save(scratch.FullName, true);
                    if (!LauncherSkin.Load(scratch.FullName))
                        throw new InvalidOperationException("The dark skin preference did not round-trip.");
                    LauncherSkin.Save(scratch.FullName, false);
                    if (LauncherSkin.Load(scratch.FullName))
                        throw new InvalidOperationException("The standard skin preference did not round-trip.");
                } finally {
                    scratch.Delete(true);
                }
            }
            Directory.CreateDirectory(output);
            var written = new List<string>();
            foreach (TabPage page in tabs.TabPages) {
                tabs.SelectedTab = page;
                // Let the tab lay out and paint before it is copied.
                for (var pass = 0; pass < 5; pass++) { Application.DoEvents(); await Task.Delay(100); }
                using var image = new Bitmap(Width, Height);
                DrawToBitmap(image, new Rectangle(0, 0, Width, Height));
                if (LauncherSkin.Dark) {
                    VerifyDarkSurfaces(image, page);
                    if (page == tabs.TabPages[0]) VerifyDisabledButtonInk(image);
                }
                var name = new string(page.Text.ToLowerInvariant().Where(char.IsAsciiLetterLower).ToArray()) + ".png";
                image.Save(Path.Combine(output, name), ImageFormat.Png);
                written.Add(name);
            }
            if (servedGroups.Count > 1) {
                await VerifyServerGroups(output);
                console.WriteLine("Host server group picker verified.");
            }
            VerifyPlayRefresh();
            await VerifyPlayPendingReselection();
            if (host.Control is { Group: not null } control) {
                await VerifyTranslatorRefresh(control);
                await VerifyTransferAgentsRefresh(control);
                using var records = new PlayerRecordsDialog(control);
                await records.VerifyReportRefresh();
                console.WriteLine("Player records refresh verified.");
            }
            Console.SetOut(console);
            Console.WriteLine("Play Refresh routing verified.");
            Console.WriteLine("Play pending Join reselection verified.");
            Console.WriteLine("Play Gateway check, 2s debounce and 5s failure backoff verified.");
            if (LauncherSkin.Dark) Console.WriteLine("Dark skin rendering verified.");
            Console.WriteLine("Rendered " + string.Join(", ", written) + " to " + output);
            renderExit = 0;
        } catch (Exception e) when (e is IOException or UnauthorizedAccessException or InvalidDataException or JsonException or System.ComponentModel.Win32Exception
                or InvalidOperationException or System.Runtime.InteropServices.ExternalException) {
            Console.SetOut(console);
            Console.Error.WriteLine("Render failed: " + e.Message);
        } finally {
            Close();
        }
    }
}

internal sealed partial class PlayerRecordsDialog {
    internal async Task VerifyReportRefresh() {
        await Fill("Player fixture-one", () => new(true, null, "Fixture one", 0, null));
        if (report.Text != "Fixture one" || !copy.Enabled)
            throw new InvalidOperationException("The successful Player records result could not be copied.");

        var answer = new TaskCompletionSource<PlayerRecords.Answer>(TaskCreationOptions.RunContinuationsAsynchronously);
        var refresh = Fill("Player fixture-two", () => answer.Task.GetAwaiter().GetResult());
        var staleWhileReading = report.TextLength > 0 || copy.Enabled;
        answer.SetResult(new(false, "The fixture lookup failed.", "", 0, null));
        await refresh;
        if (staleWhileReading || summary.Text != "The fixture lookup failed." || report.TextLength > 0 || copy.Enabled)
            throw new InvalidOperationException("Player records left an old result available during or after a failed lookup.");

        await Fill("Player fixture-three", () => new(true, null, "Fixture three", 0, null));
        if (report.Text != "Fixture three" || !copy.Enabled)
            throw new InvalidOperationException("Player records could not show a successful result after a failed lookup.");
        await Fill("Player fixture-four", () => throw new IOException("Fixture read failed."));
        if (!summary.Text.Contains("Fixture read failed.") || report.TextLength > 0 || copy.Enabled)
            throw new InvalidOperationException("Player records left an old result available after a read error.");
    }
}
