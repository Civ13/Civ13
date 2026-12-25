using System.ComponentModel;
using System.Diagnostics;
using System.Drawing;
using System.Text.Json;
using System.Windows.Forms;

namespace Civ13.Launcher.Gui;

// Window front-end for the same launcher steps as the text menu (--console):
// launcher update check, BYOND setup, public server status and joining, BYOND sign in,
// community links, optional local hosting and server management (the Host server tab).
internal sealed partial class LauncherWindow : Form {
    private static readonly Color HeaderBack = UiChrome.HeaderLight;
    private static readonly Color HeaderText = Color.FromArgb(236, 239, 243);
    private static readonly Color HeaderMuted = Color.FromArgb(170, 182, 198);

    private readonly string root;
    private readonly Version version;
    private readonly bool renderMode;
    private readonly ReleaseTransport transport;
    private readonly WindowsByondDesktop desktop = new();
    private readonly IServerDiscovery discovery;
    private readonly Func<long> gatewayClock;
    private long gatewayCheckAfter = long.MinValue;
    private const long GatewayRecheckMs = 2_000, GatewayFailureBackoffMs = 5_000;
    private string? byond;
    // What the Host server tab shows and acts on: hostMain, or hostMain with the group picked in groupPicker.
    private HostProfile? host;
    // Servers found this session, per provider. Unresponsive direct targets keep their last-seen
    // row. Targets withheld by routing rules leave the list.
    private readonly Dictionary<string, Dictionary<GameTarget, KnownServer>> known = new();
    // Instances the host reports asleep or waking, per provider. Display data and a
    // wake target only; joining one wakes it and then verifies the game port directly.
    private readonly Dictionary<string, Dictionary<GameTarget, DormantServer>> dormant = new();
    private GameServer? pending;
    private DateTime pendingReadyUtc;
    private bool startupDone;
    private bool busy;

    private readonly Label statusLabel = new() { AutoSize = true, ForeColor = HeaderMuted, Text = "Starting..." };
    private readonly Button signInButton = new() { Text = "BYOND sign in", AutoSize = true, Enabled = false, FlatStyle = FlatStyle.System };
    private readonly Button setupButton = new() { Text = "Set up BYOND", AutoSize = true, Visible = false, FlatStyle = FlatStyle.System };
    private readonly CheckBox darkMode = new() { Text = "Dark mode", AutoSize = true, Anchor = AnchorStyles.Left, ForeColor = HeaderText };
    private readonly DeckTabControl tabs = new() { Dock = DockStyle.Fill };
    private readonly NavRail navRail = new();
    private readonly Label logPreview = new() { AutoSize = false, AutoEllipsis = true, Dock = DockStyle.Fill, TextAlign = ContentAlignment.MiddleLeft, UseMnemonic = false, Text = "Ready", Margin = new Padding(8, 0, 8, 0), ForeColor = StatusPaint.Muted };
    private readonly Button logToggle = new() { Text = "Expand ▲", AutoSize = true, Margin = new Padding(4, 2, 0, 2) };
    private Panel? logDrawer;
    private bool logExpanded;
    private readonly RadioButton officialRadio = new() { Text = "Civ13.com", AutoSize = true, Enabled = false };
    private readonly RadioButton valRadio = new() { Text = "ValZarGaming.com", AutoSize = true, Enabled = false };
    private readonly Button refreshButton = new() { Text = "Refresh", AutoSize = true, Enabled = false };
    private readonly Button gatewayCheckButton = new() { Text = "Check Gateway", AutoSize = true, Visible = false };
    private readonly Label gatewayCheckStatus = new() { AutoSize = true, Visible = false, Margin = new Padding(4, 6, 0, 0) };
    private readonly ListView serverList = new() {
        Dock = DockStyle.Fill, View = View.Details, FullRowSelect = true, MultiSelect = false, HideSelection = false
    };
    private readonly Label notesLabel = new() { AutoSize = true, Dock = DockStyle.Fill, Padding = new Padding(0, 6, 0, 0) };
    private readonly Label joinStatus = new() { AutoSize = true, Anchor = AnchorStyles.Left };
    private readonly Button joinButton = new() { Text = "Join", AutoSize = true, Enabled = false, MinimumSize = new Size(110, 0) };
    private readonly Button cancelButton = new() { Text = "Cancel", AutoSize = true, Visible = false };
    private readonly System.Windows.Forms.Timer waitTimer = new() { Interval = 1000 };
    private readonly TextBox log = new() {
        Dock = DockStyle.Fill, Multiline = true, ReadOnly = true, ScrollBars = ScrollBars.Vertical,
        Font = new Font(FontFamily.GenericMonospace, 9f), BorderStyle = BorderStyle.None
    };
    // Opens the Host server tab when host.json configures it, else the read-only registered-instances view.
    private readonly LinkLabel manageLink = new() { Text = "Registered instances (read-only)", AutoSize = true, Enabled = false };
    private TabPage? hostPage;
    // The phone control panel (WebPanel): started with the window when web-panel.json exists, managed in PhonePanelDialog.
    private WebPanel.PanelHost? phonePanel;
    private ViewRender.RenderService? viewPictures;
    private RegionBoardView? hostBoard;
    // The plain-text status, as the launcher log records it when an action settles.
    private string hostStateText = "";
    // The last status lines the board was drawn from, kept so a later update check can redraw it.
    private string serverStatusOutput = "", groupStatusOutput = "";
    private string? hostStatusProblem;
    // Experimental WMI watch (WmiHealth, off unless experimental.json turns it on): the last warning, if any.
    private string? wmiWarning;
    private DateTime wmiCheckedAt = DateTime.MinValue;
    private bool wmiChecking;
    private static readonly TimeSpan WmiCheckEvery = TimeSpan.FromMinutes(10);
    private bool? plainRunning;
    private DateTime hostCheckedAt;
    private DateTimeOffset? lastGroupStatusAt;
    private bool hostRefreshing, hostRefreshAgain, hostRefreshLive;
    private IReadOnlyDictionary<string, int>? regionsBehind;
    private string? mainlandRegion;
    private bool controlInGroup = true;
    private Button? hostStart;
    // The groups this host runs (LocalHosting.ServedGroups). With one, the picker and its row stay hidden.
    private HostProfile? hostMain;
    private IReadOnlyList<ServedGroup> servedGroups = [];
    private readonly ComboBox groupPicker = new() { DropDownStyle = ComboBoxStyle.DropDownList, Width = 190, Margin = new Padding(0, 4, 8, 3), AccessibleName = "Server" };
    private readonly Label otherGroups = new() { AutoSize = true, Margin = new Padding(0, 9, 0, 3) };
    private FlowLayoutPanel? groupRow;
    private Action<IReadOnlyList<LocalHosting.GroupRegion>>? fillRegions;
    private bool fillingGroups, readingOtherGroups;
    private ILauncherPresence? presence;
    // Drives SdkPresence on the UI thread; only runs while the companion route is in use.
    private readonly System.Windows.Forms.Timer presencePump = new() { Interval = 100 };
    private PresenceSettings presenceSettings = new(false, null);
    private readonly CheckBox discordBox = new() { Text = "Show on Discord", AutoSize = true, Visible = false, Margin = new Padding(0, 1, 14, 0) };
    // One-click Social SDK companion: installs civ13-social.zip from this launcher's release and turns on sdk_presence.
    private readonly CheckBox joinButtonBox = new() { Text = "Show Join button on Discord", AutoSize = true, Visible = false, Margin = new Padding(0, 1, 14, 0) };
    private bool companionBusy;
    // The voice app (VoiceInstaller.cs): installed from this launcher's release and kept in step with it.
    private readonly CheckBox voiceBox = new() { Text = "Voice chat", AutoSize = true, Visible = false, Margin = new Padding(0, 1, 14, 0) };
    private bool voiceBusy;
    // Friends and messages through the Social SDK companion; shown only when it declares them.
    private readonly LinkLabel friendsLink = new() { Text = "Friends", AutoSize = true, Visible = false, Margin = new Padding(0, 3, 14, 0) };
    private FriendsDialog? friendsDialog;
    private Social.FriendsSession? friendsSession;
    // The newest incoming Discord invite or join request, with Accept / Decline links.
    private readonly LinkLabel inviteLink = new() { AutoSize = true, Visible = false, Margin = new Padding(0, 3, 14, 0) };
    private ulong shownInvite;
    // Discord started this launcher for a Join (--from-discord, RegisterLaunchCommand).
    private bool startedByDiscord;
    // Team chat through the voice app; shown only while it is in a team lobby.
    private readonly LinkLabel teamChatLink = new() { Text = "Team chat", AutoSize = true, Visible = false, Margin = new Padding(0, 3, 14, 0) };
    private TeamChatDialog? teamChatDialog;
    private TeamChatSession? teamChat;
    // Voice controls and voice-app errors for the running game (VoiceControl.cs); shown while there is something to show.
    private readonly LinkLabel voiceLink = new() { Text = "Voice", AutoSize = true, Visible = false, Margin = new Padding(0, 3, 14, 0) };
    private VoiceDialog? voiceDialog;
    private VoiceSession? voiceSession;
    // Optional Discord sign-in for Civ13 accounts; on unless discord.json turns the sign-in service off.
    private DiscordSignIn? signIn;
    private HttpClient? signInHttp;
    // The one Discord entry (DiscordLink.cs): age question, link and unlink. Always shown.
    private readonly LinkLabel discordLink = new() { Text = "Discord", AutoSize = true, Margin = new Padding(0, 3, 14, 0) };
    private DiscordLink? discordState;
    private DiscordDialog? discordDialog;
    // Discord's minimum age confirmed (DiscordAge.cs): every Discord feature waits for it.
    private bool ageConfirmed;
    // What an action waits for. Region: the chosen region is idle. All: nothing (the group script skips a
    // busy region itself). AllIdle: every region is idle. Server: host.json's own server is idle. A Rescue
    // action (force stop) stays offered while its target is busy, because that is when a hung world needs it.
    private enum HostGate { Region, RegionStartStop, RegionRescue, All, AllIdle, Server, ServerRescue }
    private readonly List<(Button Button, HostGate Gate)> hostActions = [];
    private readonly List<(ToolStripItem Item, HostGate Gate)> hostMenuActions = [];
    private System.Windows.Forms.Timer? hostPoll, hostIdlePoll;
    // The self-healing manager of each group, by its config (ManagerWiring.cs): hosted here when no headless
    // Civ13.exe --manage holds its lock, otherwise this window only shows its state and sends it commands.
    private readonly Dictionary<string, (string StateDir, ManagerHost? Manager)> managers = new(StringComparer.OrdinalIgnoreCase);
    // The shown group's records, or null without a group.
    private string? ManagerStateDir => host?.Control?.Group is { } group && managers.TryGetValue(group.Config, out var entry) ? entry.StateDir : null;
    private readonly HashSet<string> managerLinesShown = [];
    private bool hostControlBusy;
    private bool groupScriptRunning, groupDeployBuilding;
    private CancellationTokenSource? groupScriptCancel;
    private Button? hostScriptCancel;
    // Busy is tracked per region, so one region's start or save never locks the others' buttons.
    // busyRegions: regions the last status says run an action or a handover. actingRegions: regions a
    // launcher request is being sent for right now. actingAll: an every-region request is being sent.
    // actingWhole: an action that needs the whole group (epoch, group fresh world) is running.
    private IReadOnlySet<string> busyRegions = new HashSet<string>();
    private readonly HashSet<string> actingRegions = [];
    private int actingAll, actingWhole;
    private bool serverBusy, actingServer;
    private int lastBusyRegions;
    private long? seenMaintenanceFinished;
    private Func<string>? chosenRegion;

    public static int Run(string root, Version version, bool fromDiscord = false) {
        var thread = new Thread(() => {
            ConsoleWindow.ReleaseIfOwned();
            Application.SetHighDpiMode(HighDpiMode.PerMonitorV2);
            Application.EnableVisualStyles();
            Application.SetCompatibleTextRenderingDefault(false);
            Application.SetUnhandledExceptionMode(UnhandledExceptionMode.CatchException);
            // Start-menu entry so Windows search (and computer use) can open the portable launcher.
            if (StartMenuShortcut.Ensure() is { } shortcutProblem) Console.WriteLine(shortcutProblem);
            using var window = new LauncherWindow(root, version) { startedByDiscord = fromDiscord };
            Application.ThreadException += (_, e) => window.ReportError("Unexpected error", e.Exception);
            Application.Run(window);
        });
        thread.SetApartmentState(ApartmentState.STA);
        thread.Start();
        thread.Join();
        return 0;
    }

    private LauncherWindow(string root, Version version, string? renderTo = null, IServerDiscovery? discovery = null,
        Func<long>? gatewayClock = null) {
        this.root = root;
        this.version = version;
        renderMode = renderTo != null;
        this.discovery = discovery ?? new ServerDiscovery();
        this.gatewayClock = gatewayClock ?? (() => Environment.TickCount64);
        transport = new ReleaseTransport(new HttpClientHandler { AllowAutoRedirect = false }, Console.WriteLine);
        Text = "Civ13 Server Manager " + version.ToString(3);
        AutoScaleMode = AutoScaleMode.Dpi;
        Font = new Font("Segoe UI", 9.75f);
        StartPosition = FormStartPosition.CenterScreen;
        MinimumSize = new Size(900, 620);
        Size = new Size(1240, 860);
        try { Icon = Icon.ExtractAssociatedIcon(Environment.ProcessPath ?? ""); } catch (Exception e) when (e is ArgumentException or IOException) { }

        var workspace = new TableLayoutPanel { Dock = DockStyle.Fill, ColumnCount = 2, RowCount = 1, Margin = Padding.Empty, Padding = Padding.Empty };
        workspace.ColumnStyles.Add(new ColumnStyle(SizeType.Absolute, LogicalToDeviceUnits(212)));
        workspace.ColumnStyles.Add(new ColumnStyle(SizeType.Percent, 100));
        workspace.RowStyles.Add(new RowStyle(SizeType.Percent, 100));
        navRail.Dock = DockStyle.Fill;
        navRail.Margin = Padding.Empty;
        tabs.Dock = DockStyle.Fill;
        tabs.Margin = Padding.Empty;
        workspace.Controls.Add(navRail, 0, 0);
        workspace.Controls.Add(tabs, 1, 0);
        navRail.SelectedChanged += page => { if (tabs.TabPages.Contains(page)) tabs.SelectedTab = page; };
        tabs.SelectedIndexChanged += (_, _) => navRail.SyncSelection(tabs.SelectedTab);

        var drawer = BuildLogDrawer();
        tabs.TabPages.Add(BuildPlayPage());
        RebuildNavRail();

        Controls.Add(workspace);
        Controls.Add(drawer);
        Controls.Add(BuildFooter());
        Controls.Add(BuildHeader());
        darkMode.Checked = LauncherSkin.Load(root);
        LauncherSkin.Choose(darkMode.Checked);
        LauncherSkin.Apply(this);
        var effectiveDark = LauncherSkin.Dark;
        void ReapplySkin() {
            effectiveDark = LauncherSkin.Dark;
            foreach (var form in Application.OpenForms.Cast<Form>().ToArray()) LauncherSkin.Apply(form);
            RefreshPlayStatusColors();
            navRail.Invalidate();
        }
        // High Contrast changes the system colors at runtime. Reapply all open launcher
        // forms on the UI thread without altering the player's stored preference.
        SystemColorsChanged += (_, _) => { if (effectiveDark != LauncherSkin.Dark) ReapplySkin(); };
        darkMode.CheckedChanged += (_, _) => {
            LauncherSkin.Choose(darkMode.Checked);
            ReapplySkin();
            if (renderTo != null) return; // A visual review must never rewrite the launcher preference.
            try { LauncherSkin.Save(root, darkMode.Checked); }
            catch (Exception e) when (e is IOException or UnauthorizedAccessException) {
                // The selected appearance still works for this session.
                ReportError("Could not save launcher appearance", e);
            }
        };
        if (renderTo == null) Shown += async (_, _) => await Startup();
        else Shown += async (_, _) => await RenderTabsTo(renderTo);
        FormClosing += async (_, e) => await StopBotBeforeClosing(e);
        FormClosed += (_, _) => { phonePanel?.Dispose(); viewPictures?.Dispose(); foreach (var (_, manager) in managers.Values) manager?.Dispose(); waitTimer.Dispose(); hostPoll?.Dispose(); hostIdlePoll?.Dispose(); transport.Dispose(); signInHttp?.Dispose(); teamChat?.Dispose(); voiceSession?.Dispose(); presencePump.Dispose(); presence?.Clear(); presence?.Dispose(); ownedBot.Dispose(); StopMeshOnClose(); };
        waitTimer.Tick += (_, _) => UpdatePendingWait();
    }

    private Control BuildHeader() {
        var header = new TableLayoutPanel {
            Dock = DockStyle.Top, AutoSize = true, BackColor = HeaderBack, ColumnCount = 2, RowCount = 2, Padding = new Padding(16, 10, 16, 10)
        };
        header.ColumnStyles.Add(new ColumnStyle(SizeType.Percent, 100));
        header.ColumnStyles.Add(new ColumnStyle(SizeType.AutoSize));
        var titleRow = new FlowLayoutPanel { AutoSize = true, WrapContents = false, Margin = Padding.Empty, BackColor = Color.Transparent };
        var title = new Label {
            Text = "Civ13 Server Manager", AutoSize = true, ForeColor = HeaderText, Font = new Font("Segoe UI Semibold", 15.5f), Margin = new Padding(0, 0, 10, 0)
        };
        var badge = new Label {
            Text = "v" + version.ToString(3), AutoSize = true, ForeColor = LauncherSkin.Accent,
            Font = new Font("Segoe UI Semibold", 8.5f), Margin = new Padding(0, 7, 0, 0), BackColor = Color.Transparent
        };
        titleRow.Controls.Add(title);
        titleRow.Controls.Add(badge);
        var buttons = new FlowLayoutPanel { AutoSize = true, WrapContents = false, Anchor = AnchorStyles.Right, Margin = new Padding(0, 4, 0, 0) };
        signInButton.Click += (_, _) => { if (byond != null) Program.StartByondPager(byond); };
        setupButton.Click += async (_, _) => await SetUpByond();
        buttons.Controls.Add(darkMode);
        buttons.Controls.Add(setupButton);
        buttons.Controls.Add(signInButton);
        header.Controls.Add(titleRow, 0, 0);
        header.Controls.Add(buttons, 1, 0);
        header.SetRowSpan(buttons, 2);
        header.Controls.Add(statusLabel, 0, 1);
        return header;
    }

    private Control BuildLogDrawer() {
        var drawer = logDrawer = new Panel { Dock = DockStyle.Bottom, Height = LogicalToDeviceUnits(renderMode ? 124 : 34), Margin = Padding.Empty };
        var bar = new TableLayoutPanel {
            Dock = DockStyle.Top, Height = LogicalToDeviceUnits(34), ColumnCount = 4, RowCount = 1,
            Padding = new Padding(12, 3, 12, 3), Margin = Padding.Empty
        };
        bar.ColumnStyles.Add(new ColumnStyle(SizeType.AutoSize));
        bar.ColumnStyles.Add(new ColumnStyle(SizeType.Percent, 100));
        bar.ColumnStyles.Add(new ColumnStyle(SizeType.AutoSize));
        bar.ColumnStyles.Add(new ColumnStyle(SizeType.AutoSize));
        bar.Controls.Add(new Label {
            Text = "Activity log", AutoSize = true, Font = new Font(Font, FontStyle.Bold), Margin = new Padding(0, 5, 4, 0)
        }, 0, 0);
        bar.Controls.Add(logPreview, 1, 0);
        var copyBtn = new Button { Text = "Copy", AutoSize = true, Margin = new Padding(4, 2, 4, 2) };
        copyBtn.Click += (_, _) => {
            if (log.TextLength > 0) try { Clipboard.SetText(log.Text); } catch (System.Runtime.InteropServices.ExternalException) { }
        };
        bar.Controls.Add(copyBtn, 2, 0);
        logToggle.Click += (_, _) => SetLogExpanded(!logExpanded);
        bar.Controls.Add(logToggle, 3, 0);
        bar.Paint += (_, e) => {
            using var pen = new Pen(StatusPaint.Line);
            e.Graphics.DrawLine(pen, 0, 0, bar.ClientSize.Width, 0);
            if (logExpanded) e.Graphics.DrawLine(pen, 0, bar.ClientSize.Height - 1, bar.ClientSize.Width, bar.ClientSize.Height - 1);
        };
        var body = new Panel { Dock = DockStyle.Fill, Padding = new Padding(10, 4, 10, 6) };
        body.Controls.Add(log);
        drawer.Controls.Add(body);
        drawer.Controls.Add(bar);
        logExpanded = renderMode;
        logToggle.Text = logExpanded ? "Collapse ▼" : "Expand ▲";
        log.TextChanged += (_, _) => {
            var lines = log.Lines;
            for (var i = lines.Length - 1; i >= 0; i--) {
                var line = lines[i].Trim();
                if (line.Length > 0) { logPreview.Text = line.Replace('\r', ' ').Replace('\n', ' '); return; }
            }
        };
        return drawer;
    }

    private void SetLogExpanded(bool expanded) {
        logExpanded = expanded;
        if (logDrawer != null) logDrawer.Height = LogicalToDeviceUnits(expanded ? 156 : 34);
        logToggle.Text = expanded ? "Collapse ▼" : "Expand ▲";
    }

    private TabPage BuildPlayPage() {
        var page = new TabPage("Play") { Padding = new Padding(16, 12, 16, 12), BackColor = UiChrome.LightCanvas };
        var layout = new TableLayoutPanel { Dock = DockStyle.Fill, ColumnCount = 1, RowCount = 5 };
        layout.RowStyles.Add(new RowStyle(SizeType.AutoSize));
        layout.RowStyles.Add(new RowStyle(SizeType.AutoSize));
        layout.RowStyles.Add(new RowStyle(SizeType.Percent, 100));
        layout.RowStyles.Add(new RowStyle(SizeType.AutoSize));
        layout.RowStyles.Add(new RowStyle(SizeType.AutoSize));

        layout.Controls.Add(UiChrome.PageHeader(this, "Play", "Browse public servers and join with verified game addresses."), 0, 0);

        var toolbarCard = new CardPanel { Dock = DockStyle.Fill, AutoSize = true, Margin = new Padding(0, 0, 0, 8), Padding = new Padding(12, 7, 12, 7) };
        var providers = new FlowLayoutPanel { AutoSize = true, Dock = DockStyle.Fill, WrapContents = false, Margin = Padding.Empty, BackColor = Color.Transparent };
        providers.Controls.Add(new Label { Text = "Server list:", AutoSize = true, Font = new Font(Font, FontStyle.Bold), Margin = new Padding(0, 6, 8, 0), BackColor = Color.Transparent });
        providers.Controls.Add(officialRadio);
        providers.Controls.Add(valRadio);
        providers.Controls.Add(refreshButton);
        providers.Controls.Add(gatewayCheckButton);
        providers.Controls.Add(gatewayCheckStatus);
        officialRadio.Margin = valRadio.Margin = new Padding(0, 4, 14, 0);
        officialRadio.CheckedChanged += async (_, _) => { if (officialRadio.Checked) await Fetch(); };
        valRadio.CheckedChanged += async (_, _) => { if (valRadio.Checked) await Fetch(); };
        refreshButton.Click += async (_, _) => await Fetch();
        gatewayCheckButton.Click += async (_, _) => await CheckGateway();
        toolbarCard.Controls.Add(providers);

        foreach (var (name, width) in new[] { ("Server", 180), ("Players", 66), ("Map", 140), ("Mode", 115), ("Epoch", 95),
            ("Round", 80), ("Elapsed", 74), ("Status", 160) })
            serverList.Columns.Add(name, LogicalToDeviceUnits(width));
        serverList.SelectedIndexChanged += (_, _) => {
            if (pending != null && (Selected()?.Target ?? SelectedDormant()?.Target) is { } target && target != pending.Target)
                CancelPending();
            UpdateJoinButton();
        };
        serverList.ItemActivate += async (_, _) => await Join();
        // Let the last column take the remaining width so the list never scrolls sideways.
        serverList.ClientSizeChanged += (_, _) => FillLastColumn();

        var listCard = new CardPanel { Dock = DockStyle.Fill, Margin = new Padding(0, 0, 0, 6), Padding = new Padding(1) };
        listCard.Controls.Add(serverList);

        var actions = new TableLayoutPanel { Dock = DockStyle.Fill, AutoSize = true, ColumnCount = 3, Margin = new Padding(0, 6, 0, 0) };
        actions.ColumnStyles.Add(new ColumnStyle(SizeType.Percent, 100));
        actions.ColumnStyles.Add(new ColumnStyle(SizeType.AutoSize));
        actions.ColumnStyles.Add(new ColumnStyle(SizeType.AutoSize));
        actions.Controls.Add(joinStatus, 0, 0);
        actions.Controls.Add(cancelButton, 1, 0);
        UiChrome.MakePrimary(joinButton);
        actions.Controls.Add(joinButton, 2, 0);
        joinButton.Click += async (_, _) => await Join();
        cancelButton.Click += (_, _) => CancelPending();

        notesLabel.Text = "Choose a server list. The game address is verified again before joining.";
        layout.Controls.Add(toolbarCard, 0, 1);
        layout.Controls.Add(listCard, 0, 2);
        layout.Controls.Add(notesLabel, 0, 3);
        layout.Controls.Add(actions, 0, 4);
        page.Controls.Add(layout);
        notesLabel.SizeChanged += (_, _) => notesLabel.MaximumSize = new Size(layout.ClientSize.Width, 0);
        return page;
    }

    private Control BuildFooter() {
        var footer = new TableLayoutPanel { Dock = DockStyle.Bottom, AutoSize = true, ColumnCount = 2, Padding = new Padding(12, 6, 12, 7) };
        footer.Paint += (_, e) => {
            using var pen = new Pen(StatusPaint.Line);
            e.Graphics.DrawLine(pen, 0, 0, footer.ClientSize.Width, 0);
        };
        footer.ColumnStyles.Add(new ColumnStyle(SizeType.Percent, 100));
        footer.ColumnStyles.Add(new ColumnStyle(SizeType.AutoSize));
        var community = new FlowLayoutPanel { AutoSize = true, WrapContents = false, Margin = new Padding(0) };
        community.Controls.Add(new Label { Text = "Community:", AutoSize = true, Margin = new Padding(0, 3, 6, 0) });
        foreach (var (key, link) in CommunityLinks.Items) {
            var label = new LinkLabel { Text = link.Label, AutoSize = true, Margin = new Padding(0, 3, 14, 0) };
            label.LinkClicked += (_, _) => CommunityLinks.TryOpen(key, start => { using var browser = Process.Start(start); }, Console.Out);
            community.Controls.Add(label);
        }
        // Operator tools stay out of the main view.
        var tools = new FlowLayoutPanel { AutoSize = true, WrapContents = false, Margin = new Padding(0), Anchor = AnchorStyles.Right };
        discordLink.LinkClicked += (_, _) => ShowDiscord();
        tools.Controls.Add(discordLink);
        discordBox.CheckedChanged += (_, _) => SetDiscordPresence(discordBox.Checked, true);
        tools.Controls.Add(discordBox);
        joinButtonBox.CheckedChanged += async (_, _) => await SetCompanion(joinButtonBox.Checked);
        tools.Controls.Add(joinButtonBox);
        voiceBox.CheckedChanged += async (_, _) => await SetVoice(voiceBox.Checked);
        tools.Controls.Add(voiceBox);
        friendsLink.LinkClicked += (_, _) => ShowFriends();
        inviteLink.LinkClicked += (_, e) => AnswerInvite(e.Link?.LinkData as string);
        tools.Controls.Add(friendsLink);
        tools.Controls.Add(inviteLink);
        teamChatLink.LinkClicked += (_, _) => ShowTeamChat();
        tools.Controls.Add(teamChatLink);
        voiceLink.LinkClicked += (_, _) => ShowVoice();
        tools.Controls.Add(voiceLink);
        var dataFolder = new LinkLabel { Text = "Launcher data folder", AutoSize = true, Margin = new Padding(0, 3, 14, 0) };
        dataFolder.LinkClicked += (_, _) => Open(new ProcessStartInfo(root) { UseShellExecute = true }, "the launcher data folder");
        manageLink.Margin = new Padding(0, 3, 0, 0);
        manageLink.LinkClicked += (_, _) => {
            if (hostPage != null) { tabs.SelectedTab = hostPage; return; }
            using var dialog = new ManagementDialog();
            LauncherSkin.Show(dialog, this);
        };
        tools.Controls.Add(dataFolder);
        tools.Controls.Add(manageLink);
        footer.Controls.Add(community, 0, 0);
        footer.Controls.Add(tools, 1, 0);
        return footer;
    }

    private TabPage BuildHostPage(HostProfile profile) {
        var page = new TabPage("Host server") { Padding = new Padding(14, 10, 14, 10), BackColor = UiChrome.LightCanvas };
        var group = profile.Control?.Group;
        // Plain docked 3-zone layout (add Fill first, then Bottom/Top/spacers) with explicit Height=0
        // on AutoSize containers so RegionBoardView gets every remaining vertical pixel.
        var rootPanel = new Panel { Dock = DockStyle.Fill, Margin = Padding.Empty, BackColor = Color.Transparent };

        // --- Zone 2: Center Board Card (RegionBoardView keeps Surface/White contract for RenderTabs) ---
        hostBoard = new RegionBoardView { Choosable = group != null, Dismissed = new DismissedProblems(root) };
        hostBoard.FixRequested += RunFix;
        var boardCard = new CardPanel { Dock = DockStyle.Fill, Margin = Padding.Empty, Padding = new Padding(1) };
        boardCard.Controls.Add(hostBoard);
        rootPanel.Controls.Add(boardCard);

        // --- Zone 3: Bottom Selected Region / Server Action Card ---
        var bottomSpacer = new Panel { Dock = DockStyle.Bottom, Height = LogicalToDeviceUnits(8), BackColor = Color.Transparent };
        var bottomCard = new CardPanel { Dock = DockStyle.Bottom, AutoSize = true, AutoSizeMode = AutoSizeMode.GrowAndShrink, Size = Size.Empty, Margin = Padding.Empty, Padding = new Padding(12, 6, 12, 6) };
        var bottomStack = new FlowLayoutPanel { Dock = DockStyle.Top, FlowDirection = FlowDirection.TopDown, WrapContents = false, AutoSize = true, AutoSizeMode = AutoSizeMode.GrowAndShrink, Size = Size.Empty, Margin = Padding.Empty, Padding = Padding.Empty, BackColor = Color.Transparent };
        if (group != null) {
            var regionRow = new FlowLayoutPanel { AutoSize = true, AutoSizeMode = AutoSizeMode.GrowAndShrink, Size = Size.Empty, WrapContents = true, Margin = Padding.Empty, Padding = Padding.Empty, BackColor = Color.Transparent };
            regionRow.Controls.Add(new Label {
                Text = "Region:", AutoSize = false, Width = LogicalToDeviceUnits(54), Height = LogicalToDeviceUnits(26),
                TextAlign = ContentAlignment.MiddleLeft, Font = new Font(Font, FontStyle.Bold), ForeColor = StatusPaint.Muted,
                Margin = new Padding(0, 3, 4, 3), BackColor = Color.Transparent
            });
            BuildRegionRow(group, regionRow);
            bottomStack.Controls.Add(regionRow);
        }
        // When host.json's server is one of the regions, the region row already acts on it; otherwise show this server's own controls.
        var ownRow = group == null || !controlInGroup;
        if (ownRow) {
            var server = new FlowLayoutPanel { AutoSize = true, AutoSizeMode = AutoSizeMode.GrowAndShrink, Size = Size.Empty, WrapContents = true, Margin = new Padding(0, group != null ? 4 : 0, 0, 0), Padding = Padding.Empty, BackColor = Color.Transparent };
            server.Controls.Add(new Label {
                Text = group == null ? "Server:" : "This server:", AutoSize = false, Width = LogicalToDeviceUnits(82), Height = LogicalToDeviceUnits(26),
                TextAlign = ContentAlignment.MiddleLeft, Font = new Font(Font, FontStyle.Bold), ForeColor = StatusPaint.Muted,
                Margin = new Padding(0, 3, 4, 3), BackColor = Color.Transparent
            });
            hostStart = new Button { Text = "Start server", AutoSize = true, Enabled = false, Margin = new Padding(0, 3, 6, 3) };
            UiChrome.MakePrimary(hostStart);
            hostStart.Click += async (_, _) => await StartHosting();
            server.Controls.Add(hostStart);
            if (profile.Control != null) {
                var daily = new[] { ("Save and stop", "stop"), ("Restart", "restart"), ("Update", "update") };
                var forceful = new[] { ("Update and restart without saving…", "update-unsaved"), ("Force stop", "kill"), ("Force restart", "force-restart"),
                    ("Clear lock files", "unlock"), ("Force clear lock files", "force-unlock") };
                var menu = new List<(string, Func<Task>?, HostGate?)>();
                foreach (var (text, action) in daily) {
                    if (group == null) server.Controls.Add(HostButton(text, () => HostAction(action, text), HostGate.Server));
                    else menu.Add((text, () => HostAction(action, text), HostGate.Server));
                }
                if (menu.Count > 0) menu.Add(("-", null, null));
                foreach (var (text, action) in forceful) menu.Add((text, () => HostAction(action, text), action == "kill" ? HostGate.ServerRescue : HostGate.Server));
                var worldLogBtn = new Button { Text = "World log", AutoSize = true, Margin = new Padding(0, 3, 6, 3) };
                worldLogBtn.Click += (_, _) => Open(new ProcessStartInfo(Path.Combine(profile.GameDirectory, "logs", "world.log")) { UseShellExecute = true }, "the world log");
                server.Controls.Add(worldLogBtn);
                server.Controls.Add(MoreButton([.. menu]));
            }
            bottomStack.Controls.Add(server);
        }
        bottomCard.Controls.Add(bottomStack);
        bottomCard.SizeChanged += (_, _) => {
            var innerW = Math.Max(200, bottomCard.ClientSize.Width - bottomCard.Padding.Horizontal);
            foreach (Control c in bottomStack.Controls) c.MaximumSize = new Size(innerW, 0);
        };
        rootPanel.Controls.Add(bottomSpacer);
        rootPanel.Controls.Add(bottomCard);

        // --- Zone 1: Top Command Card (header + quick controls + fleet lifecycle bar) ---
        var topSpacer = new Panel { Dock = DockStyle.Top, Height = LogicalToDeviceUnits(8), BackColor = Color.Transparent };
        var topCard = new CardPanel { Dock = DockStyle.Top, AutoSize = true, AutoSizeMode = AutoSizeMode.GrowAndShrink, Size = Size.Empty, Margin = Padding.Empty, Padding = new Padding(12, 8, 12, 8) };
        var topStack = new TableLayoutPanel { Dock = DockStyle.Top, AutoSize = true, AutoSizeMode = AutoSizeMode.GrowAndShrink, Size = Size.Empty, ColumnCount = 1, Margin = Padding.Empty, BackColor = Color.Transparent };
        topStack.ColumnStyles.Add(new ColumnStyle(SizeType.Percent, 100));

        var quickRight = new List<Control>();
        var refresh = new Button { Text = "Check status", AutoSize = true, Margin = new Padding(0, 2, 6, 2) };
        refresh.Click += async (_, _) => await RefreshHostState();
        quickRight.Add(refresh);
        if (profile.Control != null) {
            var phone = new Button { Text = "Phone panel…", AutoSize = true, Margin = new Padding(0, 2, 6, 2), AccessibleName = "Phone panel" };
            phone.Click += (_, _) => ShowPhonePanel(profile);
            quickRight.Add(phone);
        }
        if (group != null) {
            var opsBtn = new Button { Text = "Operations…", AutoSize = true, Margin = new Padding(0, 2, 6, 2), AccessibleName = "Operations" };
            opsBtn.Click += (_, _) => { if (operationsPage != null) tabs.SelectedTab = operationsPage; };
            quickRight.Add(opsBtn);
        }
        var details = new LinkLabel { Text = "Setup details", AutoSize = true, Margin = new Padding(4, 7, 0, 2) };
        details.LinkClicked += (_, _) => MessageBox.Show(this, SetupDetails(profile, servedGroups), "Host server setup", MessageBoxButtons.OK, MessageBoxIcon.Information);
        quickRight.Add(details);
        topStack.RowStyles.Add(new RowStyle(SizeType.AutoSize));
        topStack.Controls.Add(UiChrome.PageHeader(this, "Host server", "Manage regions, fleet lifecycle, and live host health.", [.. quickRight]));

        if (group != null) {
            groupRow = new FlowLayoutPanel { AutoSize = true, AutoSizeMode = AutoSizeMode.GrowAndShrink, Size = Size.Empty, Dock = DockStyle.Top, Margin = new Padding(0, 0, 0, 4), Padding = Padding.Empty, BackColor = Color.Transparent, Visible = false };
            groupRow.Controls.Add(new Label { Text = "Server:", AutoSize = true, Font = new Font(Font, FontStyle.Bold), Margin = new Padding(0, 7, 6, 2), BackColor = Color.Transparent });
            groupRow.Controls.Add(groupPicker);
            otherGroups.MaximumSize = new Size(LogicalToDeviceUnits(720), 0);
            groupRow.Controls.Add(otherGroups);
            groupPicker.SelectedIndexChanged += (_, _) => { if (!fillingGroups && groupPicker.SelectedIndex >= 0) ShowGroup(servedGroups[groupPicker.SelectedIndex]); };
            topStack.RowStyles.Add(new RowStyle(SizeType.AutoSize));
            topStack.Controls.Add(groupRow);

            var all = new FlowLayoutPanel { AutoSize = true, AutoSizeMode = AutoSizeMode.GrowAndShrink, Size = Size.Empty, Dock = DockStyle.Top, Margin = Padding.Empty, Padding = new Padding(0, 2, 0, 0), BackColor = Color.Transparent };
            all.Controls.Add(new Label {
                Text = "All regions:", AutoSize = false, Width = LogicalToDeviceUnits(82), Height = LogicalToDeviceUnits(26),
                TextAlign = ContentAlignment.MiddleLeft, Font = new Font(Font, FontStyle.Bold), ForeColor = StatusPaint.Muted,
                Margin = new Padding(0, 3, 4, 3), BackColor = Color.Transparent
            });
            foreach (var (text, action) in new[] { ("Start", "start"), ("Save and stop", "stop"), ("Restart", "restart"),
                    ("Update offline", "update-offline"), ("Save, update and restart", "deploy") }) {
                var btn = HostButton(text, () => GroupAction(action, text), HostGate.All);
                if (action == "deploy") UiChrome.MakePrimary(btn);
                all.Controls.Add(btn);
            }
            all.Controls.Add(MoreButton(
                ("Build update", () => GroupAction("stage", "Build update"), HostGate.All),
                ("Update (stopped and asleep)", () => GroupAction("update", "Update"), HostGate.All),
                ("Run daily maintenance now", () => GroupAction("maintenance", "Run daily maintenance now"), HostGate.All),
                ("Match gateway build…", () => GroupAction("match-mainland", "Match gateway build"), HostGate.All),
                ("Restart host service", () => GroupAction("restart-host", "Restart host service"), HostGate.AllIdle),
                ("Station server…", SetUpStation, HostGate.AllIdle),
                ("-", null, null),
                ("Update and restart without saving…", () => GroupAction("update-unsaved", "Update and restart without saving"), HostGate.All),
                ("Force stop", () => GroupAction("kill", "Force stop"), HostGate.All),
                ("Force restart", () => GroupAction("force-restart", "Force restart"), HostGate.All),
                ("Clear lock files", () => GroupAction("unlock", "Clear lock files"), HostGate.All),
                ("Force clear lock files", () => GroupAction("force-unlock", "Force clear lock files"), HostGate.All),
                ("Fresh world (all regions)…", GroupFreshWorld, HostGate.AllIdle)));
            // Shown only while deploy.bat or restart-host.bat runs; never gated, so a hung script can always be ended.
            hostScriptCancel = new Button { Text = "Cancel running script", AutoSize = true, Margin = new Padding(0, 3, 6, 3), Visible = false };
            UiChrome.MakeDanger(hostScriptCancel);
            hostScriptCancel.Click += (_, _) => CancelGroupScript();
            all.Controls.Add(hostScriptCancel);
            topStack.RowStyles.Add(new RowStyle(SizeType.AutoSize));
            topStack.Controls.Add(all);
        }
        topCard.Controls.Add(topStack);
        rootPanel.Controls.Add(topSpacer);
        rootPanel.Controls.Add(topCard);

        page.Controls.Add(rootPanel);
        if (group != null) ReadGroups(true);
        if (profile.Control != null) {
            // Group actions poll faster too (ApplyHostGates), so the timer does not depend on the server's own buttons.
            hostPoll = new System.Windows.Forms.Timer { Interval = 5000 };
            hostPoll.Tick += async (_, _) => await RefreshHostState(live: false);
        }
        page.Enter += async (_, _) => await RefreshHostState(live: false);
        // While the tab is open the board follows the servers by itself; a running action polls faster (hostPoll).
        hostIdlePoll = new System.Windows.Forms.Timer { Interval = 30000, Enabled = true };
        hostIdlePoll.Tick += async (_, _) => {
            if (tabs.SelectedTab == page && !hostControlBusy && WindowState != FormWindowState.Minimized)
                await RefreshHostState(live: false);
        };
        return page;
    }

    // Pairing, paired phones and the firewall line for the phone panel. Opening it never starts the panel.
    private void ShowPhonePanel(HostProfile profile) {
        phonePanel ??= new WebPanel.PanelHost(root, profile, Console.Out, viewPictures?.Renderer);
        using var dialog = new PhonePanelDialog(root, phonePanel, HostLine);
        LauncherSkin.Show(dialog, this);
    }

    // Starts the phone panel with the window when it is set up (web-panel.json and server control). Never in a visual review.
    private void StartPhonePanel(HostProfile profile) {
        if (profile.Control == null || !WebPanel.PanelHost.Configured(root)) return;
        phonePanel = new WebPanel.PanelHost(root, profile, Console.Out, viewPictures?.Renderer);
        HostLine(phonePanel.Start() ? $"Phone panel on {phonePanel.Settings?.Origin}." : "Phone panel: " + (phonePanel.Problem ?? "not started."));
    }

    // The local picture service the bot asks for Discord view pictures; the phone panel draws with its renderer. Never in a visual review.
    private void StartViewPictures(HostProfile profile) {
        if (profile.Control?.Group == null) return;
        var (service, line) = ViewRender.RenderService.StartFor(root, profile, Console.Out);
        viewPictures = service;
        Console.WriteLine(line);
    }

    // What host.json set up, kept out of the way of the status board.
    private static string SetupDetails(HostProfile profile, IReadOnlyList<ServedGroup> groups) {
        var lines = new List<string> {
            "Game folder: " + profile.GameDirectory,
            "World: " + profile.World + " on port " + profile.Port + " (listed publicly on the BYOND hub)",
        };
        if (profile.Control is { } control) lines.Add("Control: save-safe start, stop, restart and update through " + Path.GetFileName(control.Script));
        if (profile.Control?.Group is { } group) lines.Add("Region group: " + group.Config + " (every region, deploy and the host service). " +
            "If the world above is one of its regions, it is shown and run as that region.");
        else lines.Add("Update before start: " + (profile.Update is { } update ? $"fast-forward to origin/{update.Branch} and rebuild" : "off"));
        foreach (var served in groups.Where(served => served.Group.Beside)) lines.Add(served.Name + ": " + served.Group.Config + " (a server of its own, run by the same host service)");
        lines.Add("Civilizationbot: " + (profile.Bot != null ? "started with the server if it is not running; see the Civilizationbot tab" : "not configured"));
        return string.Join(Environment.NewLine + Environment.NewLine, lines);
    }

    // A host action button: disabled only while what it acts on is busy (ApplyHostGates).
    private Button HostButton(string text, Func<Task> run, HostGate gate) {
        var button = new Button { Text = text, AutoSize = true, Margin = new Padding(0, 3, 6, 3) };
        button.Click += async (_, _) => await run();
        hostActions.Add((button, gate));
        return button;
    }

    // "More": the rarer and the forceful actions, so each row shows only what is used every day.
    // An item named "-" is a separator; an item with a gate is disabled while what it acts on is busy.
    private Button MoreButton(params (string Text, Func<Task>? Run, HostGate? Gate)[] items) {
        var menu = new ContextMenuStrip { ShowImageMargin = false };
        menu.Opening += (_, _) => LauncherSkin.Apply(menu);
        foreach (var (text, run, gate) in items) {
            if (run == null) { menu.Items.Add(new ToolStripSeparator()); continue; }
            var item = new ToolStripMenuItem(text);
            item.Click += async (_, _) => await run();
            if (gate is { } gated) hostMenuActions.Add((item, gated));
            menu.Items.Add(item);
        }
        var button = new Button { Text = "More ▾", AutoSize = true, Margin = new Padding(0, 3, 6, 3) };
        button.Click += (_, _) => menu.Show(button, new Point(0, button.Height));
        button.Disposed += (_, _) => menu.Dispose();
        return button;
    }

    // One region of the group, chosen on the board or in the list: the same shard_group.py actions with
    // --region, plus sleep and wake, staging, the handover deploy for just this region (deploy.bat REGION),
    // applying host settings and setting a region up (a new one added to the group config, or a refresh).
    private void BuildRegionRow(HostGroup group, FlowLayoutPanel row) {
        IReadOnlyList<LocalHosting.GroupRegion> regions;
        try { regions = LocalHosting.GroupRegions(group); }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException or JsonException or InvalidDataException) {
            row.Controls.Add(new Label { Text = "Regions unavailable: " + e.Message + " Next: check the group config that host.json names, then reopen the launcher.",
                AutoSize = true, MaximumSize = new Size(LogicalToDeviceUnits(720), 0), Margin = new Padding(0, 9, 0, 3) });
            return;
        }
        var picker = new ComboBox { DropDownStyle = ComboBoxStyle.DropDownList, Width = 150, Margin = new Padding(0, 4, 6, 3) };
        void Fill(string? keep) {
            picker.Items.Clear();
            foreach (var region in regions) {
                var ports = region.Port > 0 ? " - port " + region.Port + (region.TransferPort > 0 ? ", travel " + region.TransferPort : "") : "";
                picker.Items.Add(region.Name + (region.Mainland && !Alone(regions) ? " (mainland)" : "") + ports);
            }
            var index = keep == null ? 0 : regions.ToList().FindIndex(region => region.Id == keep);
            picker.SelectedIndex = Math.Max(0, index);
            mainlandRegion = regions.FirstOrDefault(region => region.Mainland)?.Id;
            // host.json's own server is normally one of the main group's regions; if not, the board lists it too.
            controlInGroup = host is not { } profile || profile.Control?.Group is { Beside: true } || LocalHosting.ServerIsRegion(profile, regions);
        }
        fillRegions = list => { regions = list; Fill(null); };
        string Chosen() => regions[Math.Max(0, picker.SelectedIndex)].Id;
        Fill(null);
        // Re-read the group config each time the list opens, so a region just added to it can be set up.
        picker.DropDown += (_, _) => {
            try { var keep = Chosen(); regions = LocalHosting.GroupRegions(host?.Control?.Group ?? group); Fill(keep); }
            catch (Exception e) when (e is IOException or UnauthorizedAccessException or JsonException or InvalidDataException) { HostLine("Could not re-read the regions: " + e.Message); }
        };
        // The list and the board show the same choice.
        picker.SelectedIndexChanged += (_, _) => { if (hostBoard != null) hostBoard.Selected = Chosen(); ApplyHostGates(); };
        chosenRegion = Chosen;
        if (hostBoard != null) {
            hostBoard.Selected = Chosen();
            hostBoard.Chosen += id => {
                var index = regions.ToList().FindIndex(region => region.Id == id);
                if (index >= 0 && index < picker.Items.Count) picker.SelectedIndex = index;
            };
        }
        row.Controls.Add(picker);
        foreach (var (text, action) in new[] { ("Start", "start"), ("Stop", "stop"), ("Restart", "restart"), ("Update", "update"), ("Sleep", "freeze"), ("Wake", "thaw") })
            row.Controls.Add(HostButton(text, () => GroupAction(action, text, Chosen()),
                action is "start" or "stop" ? HostGate.RegionStartStop : HostGate.Region));
        var playersBtn = new Button { Text = "Players…", AutoSize = true, Margin = new Padding(0, 3, 6, 3) };
        playersBtn.Click += (_, _) => {
            if (host?.Control is not { Group: not null } control) return;
            var chosen = regions[Math.Max(0, picker.SelectedIndex)];
            using var dialog = new PlayersDialog(control, chosen.Id, chosen.Name, HostLine);
            LauncherSkin.Show(dialog, this);
        };
        row.Controls.Add(playersBtn);
        var worldLogBtn = new Button { Text = "World log", AutoSize = true, Margin = new Padding(0, 3, 6, 3) };
        worldLogBtn.Click += (_, _) => OpenWorldLog(Chosen());
        row.Controls.Add(worldLogBtn);
        var menu = new List<(string, Func<Task>?, HostGate?)>();
        foreach (var (text, action) in new[] { ("Save, update and restart", "deploy"), ("Build update", "stage"), ("Apply host settings", "config-apply"), ("Set up", "setup") })
            menu.Add((text, () => GroupAction(action, text, Chosen()), HostGate.Region));
        menu.Add(("-", null, null));
        foreach (var (text, action) in new[] { ("Update and restart without saving…", "update-unsaved"), ("Force stop", "kill"), ("Force restart", "force-restart"), ("Clear lock files", "unlock"),
                ("Force clear lock files", "force-unlock"), ("Fresh world…", "fresh-world") })
            menu.Add((text, () => GroupAction(action, text, Chosen()), action == "kill" ? HostGate.RegionRescue : HostGate.Region));
        row.Controls.Add(MoreButton([.. menu]));
    }

    // The station is the only world of its group: calling it the mainland would say nothing.
    private bool Alone(IReadOnlyList<LocalHosting.GroupRegion> regions) => regions.Count == 1 && host?.Control?.Group is { Beside: true };

    private async Task Startup() {
        Console.SetOut(ConsoleBridge.LogWriter(log));
        Console.SetError(Console.Out);
        FileStream? owner = null;
        try {
            owner = Updater.Lock(root);
            Console.WriteLine("Civ13 Launcher " + version.ToString(3));
            SetStatus("Checking for launcher updates...");
            if (await Program.CheckLauncherUpdate(transport, version, root)) {
                // The update helper waits for this process to exit; never block it with a dialog.
                SetStatus("Launcher update downloaded. Restarting...");
                owner.Dispose();
                owner = null;
                Close();
                return;
            }
            await EnsureByond();
        } catch (IOException e) {
            Console.WriteLine(e.Message);
            SetStatus(e.Message);
            MessageBox.Show(this, e.Message, "Civ13 Launcher", MessageBoxButtons.OK, MessageBoxIcon.Warning);
        } finally { owner?.Dispose(); }
        try { host = LocalHosting.Load(root); }
        catch (Exception e) when (e is InvalidDataException or JsonException or IOException) { Console.WriteLine("Local hosting disabled: " + e.Message); }
        if (host != null) {
            AddHostTabs(host);
            StartViewPictures(host);
            StartPhonePanel(host);
            if (host.Control != null || host.Bot != null) _ = CheckAllUpdates();
        }
        ageConfirmed = DiscordAge.Confirmed(root);
        if (OperatingSystem.IsWindows()) {
            voiceBusy = true; // Showing the saved state is not a click.
            voiceBox.Checked = VoiceChat.Installed() != null;
            voiceBusy = false;
            voiceBox.Visible = ageConfirmed;
            _ = UpdateVoice();
        }
        presenceSettings = PresenceSettings.Load(root);
        if (presenceSettings.ApplicationId != null) {
            discordBox.Checked = presenceSettings.ShowActivity;
            discordBox.Visible = ageConfirmed;
            if (OperatingSystem.IsWindows()) {
                companionBusy = true; // Showing the saved state is not a click.
                joinButtonBox.Checked = presenceSettings.SdkPresence && Social.SdkPresence.Installed() != null;
                companionBusy = false;
                joinButtonBox.Visible = ageConfirmed;
            }
            SetDiscordPresence(presenceSettings.ShowActivity, false);
        }
        if (DiscordSignInSettings.Load(root) is { } signInSettings) {
            signInHttp = new HttpClient(new HttpClientHandler { AllowAutoRedirect = false });
            signIn = new DiscordSignIn(signInSettings, root, signInHttp, url => {
                try { using var browser = Process.Start(new ProcessStartInfo(url.AbsoluteUri) { UseShellExecute = true }); return true; }
                catch (Exception e) when (e is System.ComponentModel.Win32Exception or InvalidOperationException) { return false; }
            });
        }
        discordState = new DiscordLink(root, signIn, () => friendsSession);
        discordState.Changed += DiscordChanged;
        UpdateDiscordLink();
        // Someone who used Discord features before the age question learns why they paused.
        if (!ageConfirmed && DiscordAge.Load(root) == DiscordAgeAnswer.Unknown &&
            (signIn?.SignedIn == true || VoiceChat.Installed() != null || presenceSettings.SdkPresence || presenceSettings.ShowActivity && presenceSettings.ApplicationId != null))
            notesLabel.Text = "Discord features (presence, Join button, friends, voice and team chat) wait for one question: click Discord at the bottom.";
        // Discord started the launcher for a Join: say why nothing happens when the join cannot arrive.
        if (startedByDiscord) {
            if (!ageConfirmed) notesLabel.Text = Social.InviteText.StartedForJoinWithoutAge;
            else if (presence is not Social.SdkPresence) notesLabel.Text = Social.InviteText.StartedForJoinWithoutCompanion;
        }
        startupDone = true;
        if (hostPage != null) manageLink.Text = "Server management";
        manageLink.Enabled = true;
        UpdateReadiness();
    }

    private void RebuildNavRail() {
        var items = new List<(string Section, TabPage Page)>();
        foreach (TabPage page in tabs.TabPages) {
            var section = page.Text switch {
                "Host server" or "Operations" => "Server Management",
                var t when t.StartsWith("Updates", StringComparison.Ordinal) => "Server Management",
                "Civilizationbot" or "Player help" or "Translator" or "Transfer agents" or "Mesh" => "Services",
                _ => "Player",
            };
            items.Add((section, page));
        }
        var order = new Dictionary<string, int> { ["Server Management"] = 0, ["Services"] = 1, ["Player"] = 2 };
        items.Sort((a, b) => order[a.Section].CompareTo(order[b.Section]));
        navRail.SetPages(items);
        navRail.SyncSelection(tabs.SelectedTab);
    }

    private void AddHostTabs(HostProfile profile) {
        hostMain = profile;
        tabs.TabPages.Add(hostPage = BuildHostPage(profile));
        if (profile.Control is { Group: not null }) tabs.TabPages.Add(BuildOperationsPage(profile));
        if (profile.Bot is { } bot) tabs.TabPages.Add(BuildBotPage(bot));
        if (profile.Control is { Group: not null } helpControl) tabs.TabPages.Add(BuildHelpPage(helpControl));
        if (profile.Control is { Group: not null } translatorControl) tabs.TabPages.Add(BuildTranslatorPage(translatorControl));
        if (profile.Control is { Group: not null } transferAgentsControl) tabs.TabPages.Add(BuildTransferAgentsPage(transferAgentsControl));
        if (profile.Mesh != null || profile.MeshProblem != null) tabs.TabPages.Add(BuildMeshPage(profile));
        if (profile.Control != null || profile.Bot != null) tabs.TabPages.Add(BuildUpdatesPage(profile));
        RebuildNavRail();
        if (!renderMode && hostPage != null) tabs.SelectedTab = hostPage;
    }

    private async Task EnsureByond() {
        var requirement = Program.RequiredByond();
        SetStatus($"Checking for BYOND {requirement.Version}...");
        using var byondTransport = new ByondTransport();
        try {
            byond = await Byond.Ensure(requirement, root, byondTransport, new GuiByondDesktop(this, desktop, requirement));
            Console.WriteLine("BYOND " + requirement.Version + " available at " + byond);
            Console.WriteLine("Sign in to your BYOND account in the BYOND Pager before joining.");
        } catch (Exception e) when (e is IOException or HttpRequestException or InvalidDataException or OperationCanceledException or Win32Exception or UnauthorizedAccessException) {
            byond = null;
            Console.WriteLine("BYOND setup unavailable: " + e.Message);
        }
    }

    private async Task SetUpByond() {
        setupButton.Enabled = false;
        try {
            using var owner = Updater.Lock(root);
            await EnsureByond();
        } catch (IOException e) {
            Console.WriteLine(e.Message);
        } finally {
            setupButton.Enabled = true;
            UpdateReadiness();
        }
    }

    private void UpdateReadiness() {
        var requirement = Program.RequiredByond();
        var ready = byond != null;
        if (ready) SetStatus($"Launcher {version.ToString(3)}  |  BYOND {requirement.Version} ready. Sign in to your BYOND account before joining.");
        else SetStatus($"Launcher {version.ToString(3)}  |  BYOND {requirement.Version} is required to join. Use Set up BYOND to retry.");
        signInButton.Enabled = ready;
        setupButton.Visible = startupDone && !ready;
        officialRadio.Enabled = valRadio.Enabled = startupDone && !busy;
        refreshButton.Enabled = startupDone && !busy && Provider != null;
        UpdateGatewayCheckButton();
        if (hostStart != null) hostStart.Enabled = ready;
        UpdateJoinButton();
    }

    private string? Provider => officialRadio.Checked ? "Civ13.com" : valRadio.Checked ? "ValZarGaming" : null;

    private void UpdateGatewayCheckButton() {
        var available = Provider is { } provider && ServerCatalog.GatePort(provider).HasValue;
        gatewayCheckButton.Visible = gatewayCheckStatus.Visible = available;
        gatewayCheckButton.Enabled = available && startupDone && !busy;
        if (!available) gatewayCheckStatus.Text = "";
    }

    private async Task CheckGateway() {
        if (busy || !startupDone || Provider is not { } provider || !ServerCatalog.GatePort(provider).HasValue ||
                gatewayClock() < gatewayCheckAfter) return;
        SetBusy(true);
        gatewayCheckStatus.Text = "Checking Gateway...";
        string? state = null;
        try {
            state = await discovery.CheckGateway(provider);
        } catch (IOException) {
            // Keep this read-only check separate from the selected game's join verification.
        } finally {
            gatewayCheckAfter = gatewayClock() + (state == null ? GatewayFailureBackoffMs : GatewayRecheckMs);
            gatewayCheckStatus.Text = state switch {
                "awake" => "Host reports Gateway awake.",
                "asleep" => "Host reports Gateway asleep.",
                "waking" => "Host reports Gateway waking.",
                "stopped" => "Host reports Gateway stopped.",
                _ => "Gateway status unavailable.",
            };
            SetBusy(false);
        }
    }

    private async Task Fetch() {
        if (Provider is not { } provider) return;
        CancelPending();
        SetBusy(true);
        notesLabel.Text = $"Checking {provider} servers... A sleeping server can take up to 15 seconds to wake.";
        var servers = KnownFor(provider);
        Populate();
        try {
            var snapshot = await discovery.Fetch(provider);
            var sleeping = DormantFor(provider);
            sleeping.Clear();
            foreach (var server in snapshot.Dormant ?? []) sleeping[server.Target] = server;
            ServerBrowser.UpdateKnownServers(servers, snapshot);
            using var notes = new StringWriter();
            notes.WriteLine($"{provider} - recent BYOND status. The game address is verified again before joining.");
            ServerBrowser.WriteNotes(notes, snapshot);
            notesLabel.Text = notes.ToString().TrimEnd();
        } catch (IOException) {
            foreach (var entry in servers.Values) entry.Status = "Check failed; " + entry.LastSeen;
            notesLabel.Text = $"{provider} status checks failed. No servers can be verified. Try Refresh shortly.";
        } finally {
            Populate();
            SetBusy(false);
        }
    }

    private Dictionary<GameTarget, KnownServer> KnownFor(string provider) {
        if (!known.TryGetValue(provider, out var servers)) known[provider] = servers = new();
        return servers;
    }

    private Dictionary<GameTarget, DormantServer> DormantFor(string provider) {
        if (!dormant.TryGetValue(provider, out var servers)) dormant[provider] = servers = new();
        return servers;
    }

    internal static string DormantStatus(DormantServer server) {
        var state = server.State == "waking" ? "Waking" : "Asleep";
        var age = server.CachedAgeSeconds is { } seconds ? ", last seen " + ServerBrowser.Age(seconds) + " ago" : "";
        return $"{state}; wakes on join (~{ServerBrowser.Age(server.WakeEstimateSeconds)}){age}";
    }

    private void Populate() {
        var keep = Selected()?.Target ?? SelectedDormant()?.Target;
        serverList.BeginUpdate();
        serverList.Items.Clear();
        if (Provider is { } provider) {
            var sleeping = DormantFor(provider);
            var rows = new List<(int Port, ListViewItem Item, GameTarget Target)>();
            foreach (var entry in KnownFor(provider).Values) {
                var server = entry.Server;
                if (sleeping.ContainsKey(server.Target)) continue;
                rows.Add((server.Port, new ListViewItem([server.Name, server.Players.ToString(), ServerBrowser.Display(server.Map),
                    ServerBrowser.Display(server.Mode), server.Epoch.Length == 0 ? "-" : server.Epoch, ServerBrowser.Display(server.RoundId),
                    ServerBrowser.Elapsed(server), entry.Status]) { Tag = server }, server.Target));
            }
            foreach (var server in sleeping.Values)
                rows.Add((server.Target.Port, new ListViewItem([server.Name, server.Players.ToString(), ServerBrowser.Display(server.Map),
                    ServerBrowser.Display(server.Mode), "-", "-", "-", DormantStatus(server)]) { Tag = server }, server.Target));
            foreach (var row in rows.OrderBy(row => row.Port)) {
                // The status column says at a glance which servers answered, sleep or failed.
                row.Item.UseItemStyleForSubItems = false;
                row.Item.SubItems[^1].ForeColor = PlayStatusColor(row.Item.SubItems[^1].Text);
                serverList.Items.Add(row.Item);
                if (row.Target == keep) row.Item.Selected = true;
            }
        }
        if (serverList.SelectedItems.Count == 0 && serverList.Items.Count == 1) serverList.Items[0].Selected = true;
        serverList.EndUpdate();
        UpdateJoinButton();
    }

    private void RefreshPlayStatusColors() {
        foreach (ListViewItem item in serverList.Items)
            item.SubItems[^1].ForeColor = PlayStatusColor(item.SubItems[^1].Text);
    }

    internal static Color PlayStatusColor(string status) =>
        status.StartsWith("Not responding") || status.StartsWith("Check failed") || status.StartsWith("Could not verify") ? StatusPaint.Fore(Tone.Bad)
        : status.StartsWith("Asleep") ? StatusPaint.Fore(Tone.Info)
        : status.StartsWith("Waking") || status.StartsWith("Next check") || status.StartsWith("Checks paused") ? StatusPaint.Fore(Tone.Busy)
        : status.StartsWith("Checked") ? StatusPaint.Fore(Tone.Good) : StatusPaint.Muted;

    private void MarkUnverified(GameServer server, string status) {
        if (KnownFor(server.Provider).TryGetValue(server.Target, out var entry)) entry.Status = status + "; " + entry.LastSeen;
        Populate();
    }

    private void FillLastColumn() {
        if (serverList.Columns.Count == 0) return;
        var used = 0;
        for (var index = 0; index < serverList.Columns.Count - 1; index++) used += serverList.Columns[index].Width;
        serverList.Columns[^1].Width = Math.Max(LogicalToDeviceUnits(120), serverList.ClientSize.Width - used - 1);
    }

    private GameServer? Selected() => serverList.SelectedItems.Count == 1 ? serverList.SelectedItems[0].Tag as GameServer : null;
    private DormantServer? SelectedDormant() => serverList.SelectedItems.Count == 1 ? serverList.SelectedItems[0].Tag as DormantServer : null;

    // Wake and join: thaw through the host, then the same direct verification as Join.
    private async Task WakeAndJoin(DormantServer selected) {
        if (byond == null) return;
        SetBusy(true);
        try {
            string? ticket = null;
            var verified = await discovery.WakeAndVerify(selected, message => joinStatus.Text = message,
                prepareJoin: ageConfirmed && signIn?.SignedIn == true ? async () => { ticket = await JoinTicket(selected.Target.Port); } : null);
            DormantFor(selected.Provider).Remove(selected.Target);
            KnownFor(selected.Provider)[selected.Target] = new KnownServer(verified.Status, $"Checked {verified.Status.CheckedAt:HH:mm:ss} UTC");
            Populate();
            var game = Program.StartNativeGame(verified, byond, desktop, Console.Out, out var followed, ticket, AttachVoice, ageConfirmed);
            WatchGame(game, verified.Status, followed);
            joinStatus.Text = $"Started BYOND for {selected.Name}.";
        } catch (TopicWaitException wait) {
            joinStatus.Text = "";
            notesLabel.Text = $"{selected.Name} is waking. Wait {wait.Seconds} seconds, then Refresh and join. No automatic check will run.";
        } catch (TopicPacingException) {
            joinStatus.Text = "";
            notesLabel.Text = "Public checks paused: shared request timing could not be verified. Local timing state needs review.";
        } catch (IOException error) {
            joinStatus.Text = "";
            notesLabel.Text = error.Message;
            Console.WriteLine($"Could not join {selected.Name}: {error.Message}");
        } finally {
            SetBusy(false);
        }
    }

    private async Task Join() {
        if (pending == null && SelectedDormant() is { } sleeping) {
            if (byond != null && joinButton.Enabled) await WakeAndJoin(sleeping);
            return;
        }
        var selected = pending ?? Selected();
        if (selected == null || byond == null || !joinButton.Enabled) return;
        SetBusy(true);
        joinStatus.Text = $"Verifying {selected.Name}...";
        try {
            // The ticket comes first: the recheck's answer is only fresh for a short while.
            var ticket = await JoinTicket(selected.Target.Port);
            var verified = await discovery.Recheck(selected);
            var game = Program.StartNativeGame(verified, byond, desktop, Console.Out, out var followed, ticket, AttachVoice, ageConfirmed);
            WatchGame(game, verified.Status, followed);
            pending = null;
            if (KnownFor(selected.Provider).TryGetValue(selected.Target, out var entry)) {
                entry.Server = verified.Status;
                entry.Status = $"Checked {verified.Status.CheckedAt:HH:mm:ss} UTC";
                Populate();
            }
            joinStatus.Text = $"Started BYOND for {selected.Name}.";
        } catch (TopicWaitException wait) {
            pending = selected;
            pendingReadyUtc = DateTime.UtcNow.AddSeconds(wait.Seconds);
            Console.WriteLine($"Wait {wait.Seconds} seconds before rechecking {selected.Name}.");
            Console.WriteLine("No automatic check will run. Wall-clock spacing cannot prove server game time advanced or clear a ban.");
            waitTimer.Start();
        } catch (TopicPacingException) {
            pending = null;
            joinStatus.Text = "";
            MarkUnverified(selected, "Checks paused");
            notesLabel.Text = "Public checks paused: shared request timing could not be verified. Local timing state needs review.";
        } catch (IOException error) {
            // Do not turn a failed recheck into another immediate status sweep; only Refresh probes again.
            pending = null;
            joinStatus.Text = "";
            MarkUnverified(selected, "Could not verify");
            notesLabel.Text = error.Message;
            Console.WriteLine($"Could not join {selected.Name}: {error.Message}");
        } finally {
            SetBusy(false);
            UpdatePendingWait();
        }
    }

    private void UpdatePendingWait() {
        if (pending == null) {
            waitTimer.Stop();
            cancelButton.Visible = false;
            joinButton.Text = SelectedDormant() != null ? "Wake and join" : "Join";
            UpdateJoinButton();
            return;
        }
        var remaining = (int)Math.Ceiling((pendingReadyUtc - DateTime.UtcNow).TotalSeconds);
        cancelButton.Visible = true;
        joinButton.Text = "Recheck and join";
        if (remaining > 0) joinStatus.Text = $"Wait {remaining} seconds before rechecking {pending.Name}. No automatic check will run.";
        else {
            waitTimer.Stop();
            joinStatus.Text = $"Ready to recheck {pending.Name}. Press Recheck and join, or Cancel.";
        }
        UpdateJoinButton();
    }

    private void CancelPending() {
        if (pending == null) return;
        pending = null;
        joinStatus.Text = "";
        UpdatePendingWait();
    }

    private void UpdateJoinButton() {
        var waiting = pending != null && DateTime.UtcNow < pendingReadyUtc;
        joinButton.Enabled = byond != null && !busy && !waiting && (pending != null || Selected() != null || SelectedDormant() != null);
        if (pending == null) joinButton.Text = SelectedDormant() != null ? "Wake and join" : "Join";
    }

    private void SetBusy(bool value) {
        // No second status request starts until the in-flight one finishes.
        busy = value;
        officialRadio.Enabled = valRadio.Enabled = !busy && startupDone;
        refreshButton.Enabled = !busy && startupDone && Provider != null;
        UpdateGatewayCheckButton();
        UseWaitCursor = busy;
        UpdateJoinButton();
    }

    private async Task RefreshHostState(bool live = true) {
        if (host == null || hostBoard == null) return;
        // One check at a time; a request that arrives meanwhile runs once more afterwards so it never shows older news.
        if (hostRefreshing) { hostRefreshAgain = true; hostRefreshLive |= live; return; }
        hostRefreshing = true;
        try {
            do {
                hostRefreshAgain = false;
                hostRefreshLive = false;
                await ReadHostState(host, live);
                live = hostRefreshLive;
            } while (hostRefreshAgain);
        } finally { hostRefreshing = false; }
    }

    private async Task WatchWmi(bool now) {
        if (wmiChecking || !WmiHealth.Enabled(root) || (!now && DateTime.Now - wmiCheckedAt < WmiCheckEvery)) return;
        wmiChecking = true;
        try {
            var diagnosis = await Task.Run(() => WmiHealth.Check());
            wmiCheckedAt = DateTime.Now;
            var warning = diagnosis.NeedsHelp ? "Windows' process service (WMI): " + diagnosis.Summary + " All regions > More > Windows process check." : null;
            if (warning != wmiWarning) {
                wmiWarning = warning;
                if (warning != null) HostLine(warning);
            }
        } finally { wmiChecking = false; }
    }

    private async Task ReadHostState(HostProfile profile, bool live) {
        if (profile.Control is { } control) {
            ControlAnswer answer;
            // host.json's server is one of the regions: the group status below answers for it, and its own
            // older config would only report a stale server (LocalHosting.ServerIsRegion).
            if (control.Group != null && controlInGroup) {
                answer = new ControlAnswer(true, "", false);
                serverStatusOutput = "";
            } else try {
                var (exit, output) = await Task.Run(() => LocalHosting.RunCaptured(LocalHosting.ControlStep(control, "status")));
                answer = LocalHosting.ParseControl("status", exit, output);
                serverStatusOutput = answer.Ok ? output : "";
            } catch (Exception e) when (e is Win32Exception or IOException or InvalidOperationException) {
                answer = new ControlAnswer(false, "Status unavailable: " + e.Message, false);
                serverStatusOutput = "";
            }
            if (!ReferenceEquals(profile, host)) return; // another group is shown by now; its own read follows
            serverBusy = answer.Busy;
            var text = answer.Message;
            hostStatusProblem = answer.Ok ? null : answer.Message;
            DateTimeOffset? groupSample = null;
            if (control.Group != null) {
                ControlAnswer group;
                try {
                    var previous = lastGroupStatusAt;
                    var (exit, output, sampledAt) = await Task.Run(() => LocalHosting.GroupStatus(control, live, notBefore: previous));
                    if (!ReferenceEquals(profile, host)) return;
                    groupSample = sampledAt;
                    group = LocalHosting.ParseGroup("status", exit, output);
                    groupStatusOutput = group.Ok ? output : "";
                    // A failed check cannot displace the last successful observation.
                    if (group.Ok) lastGroupStatusAt = sampledAt ?? DateTimeOffset.UtcNow;
                } catch (Exception e) when (e is Win32Exception or IOException or InvalidOperationException) {
                    if (!ReferenceEquals(profile, host)) return;
                    group = new ControlAnswer(false, "Group status unavailable: " + e.Message, false);
                    groupStatusOutput = "";
                }
                text = text.Length == 0 ? group.Message : text + Environment.NewLine + group.Message;
                // A failed read keeps the last answer; a failed row keeps just that region's lock.
                if (group.Ok) busyRegions = HostBoard.BusyRegions(groupStatusOutput, busyRegions);
                if (group.Ok && !control.Group.Beside) FollowMaintenance(groupStatusOutput);
                _ = ReadOtherGroups();
                // The group config can change while the launcher is open (a new mainland), so the
                // board re-reads it with each status instead of keeping the one read at start.
                try { mainlandRegion = LocalHosting.GroupRegions(control.Group).FirstOrDefault(region => region.Mainland)?.Id ?? mainlandRegion; }
                catch (Exception e) when (e is IOException or UnauthorizedAccessException or JsonException or InvalidDataException) { }
                if (!group.Ok) hostStatusProblem = group.Message;
                else if (hostStatusProblem != null) hostStatusProblem = "This server: " + hostStatusProblem;
            }
            hostStateText = text;
            hostCheckedAt = groupSample?.LocalDateTime ?? DateTime.Now;
            // A status read that timed out is the usual first sign of a broken WMI; check it at once then.
            var timedOut = hostStatusProblem?.Contains("did not answer within", StringComparison.Ordinal) == true;
            _ = WatchWmi(timedOut);
            if (wmiWarning != null) hostStatusProblem = hostStatusProblem == null ? wmiWarning : hostStatusProblem + Environment.NewLine + wmiWarning;
            ShowBoard();
            ApplyHostGates();
            return;
        }
        var port = profile.Port;
        var running = await Task.Run(() => LocalHosting.Listening(port));
        plainRunning = running;
        hostStateText = running ? $"DreamDaemon is running on port {port}." : $"DreamDaemon is not running on port {port}.";
        hostCheckedAt = DateTime.Now;
        ShowBoard();
    }

    // The main world's daily maintenance: once a run ends, the bot is started if it is stopped.
    private void FollowMaintenance(string status) {
        if (HostBoard.MaintenanceFinished(status) is not long finished) return;
        // A run that ended since the last look, or within the last half hour when the window opens.
        if (finished > (seenMaintenanceFinished ?? DateTimeOffset.UtcNow.AddMinutes(-30).ToUnixTimeSeconds()))
            _ = StartBotAfterMaintenance();
        seenMaintenanceFinished = finished;
    }

    // Reads which groups this host runs, starts a manager for each and fills the picker, which shows only when
    // there is a choice. first: the launcher just opened, so what cannot be read is reported.
    private void ReadGroups(bool first = false) {
        if (hostMain?.Control is not { Group: { } main } control) return;
        var (groups, problems) = LocalHosting.ServedGroups(main);
        if (first) foreach (var problem in problems) HostLine(problem);
        servedGroups = groups;
        foreach (var served in groups) StartManager(control with { Group = served.Group }, served);
        fillingGroups = true;
        groupPicker.Items.Clear();
        foreach (var served in groups) groupPicker.Items.Add(served.Name);
        groupPicker.SelectedIndex = groups.ToList().FindIndex(served => served.Group.Config == host?.Control?.Group?.Config);
        fillingGroups = false;
        if (groupRow != null) groupRow.Visible = groups.Count > 1;
        ShowUpdatesGroup();
    }

    // Shows another group on this tab: every button, window and setting then acts on it (host.Control.Group).
    private void ShowGroup(ServedGroup served) {
        if (hostMain is not { } main || host?.Control?.Group?.Config == served.Group.Config) return;
        IReadOnlyList<LocalHosting.GroupRegion> regions;
        try { regions = LocalHosting.GroupRegions(served.Group); }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException or JsonException or InvalidDataException) {
            HostLine($"Could not show {served.Name}: {e.Message}");
            ReadGroups();
            return;
        }
        host = LocalHosting.Showing(main, served.Group);
        // Nothing read from the other group may stay on the board or hold a button.
        serverStatusOutput = groupStatusOutput = hostStateText = "";
        hostStatusProblem = null;
        lastGroupStatusAt = null;
        hostCheckedAt = default;
        regionsBehind = null;
        serverCheck = null;
        busyRegions = new HashSet<string>();
        lastBusyRegions = 0;
        serverBusy = hostControlBusy = false;
        otherGroups.Text = "";
        fillRegions?.Invoke(regions);
        hostBoard?.ShowCards([], null, "");
        hostBoard?.ShowMessage($"Checking {served.Name}...", false);
        ShowUpdatesGroup();
        ApplyHostGates();
        _ = RefreshHostState(live: false);
        _ = CheckAllUpdates();
    }

    // One line on the groups that are not shown, so trouble there is not missed, and the main world's maintenance is
    // still followed. A fresh snapshot of the host service answers without running a script.
    private async Task ReadOtherGroups() {
        if (servedGroups.Count < 2 || readingOtherGroups || hostMain?.Control is not { } control) return;
        readingOtherGroups = true;
        var shown = host;
        try {
            var lines = new List<string>();
            foreach (var served in servedGroups.Where(served => served.Group.Config != shown?.Control?.Group?.Config).ToList()) {
                var output = "";
                try { (_, output, _) = await Task.Run(() => LocalHosting.GroupStatus(control with { Group = served.Group }, false)); }
                catch (Exception e) when (e is Win32Exception or IOException or InvalidOperationException) { }
                var cards = HostBoard.Regions(output, null);
                lines.Add(served.Name + ": " + (cards.Count == 0 ? "no status" : string.Join(", ", HostBoard.Summary(cards).Select(count => count.Text))) + ".");
                if (!served.Group.Beside) FollowMaintenance(output);
            }
            if (ReferenceEquals(shown, host)) otherGroups.Text = string.Join(" ", lines);
        } finally { readingOtherGroups = false; }
    }

    // All regions > More > "Station server…": the persistent station as a server of its own beside the main world.
    // The host script says what it will do first; it leaves the station stopped and the main world running.
    private async Task SetUpStation() {
        if (hostMain?.Control is not { Group: not null } control || groupScriptRunning) return;
        const string Title = "Station server";
        ServedGroup? station = null;
        groupScriptRunning = true;
        ApplyHostGates();
        try {
            HostLine("Checking the station server...");
            var plan = await Task.Run(() => GroupPorts.RunAddStation(control, false));
            if (!plan.Ok || plan.Problems.Count > 0) {
                MessageBox.Show(this, GroupPorts.Describe(plan), Title, MessageBoxButtons.OK, MessageBoxIcon.Information);
                return;
            }
            if (!plan.Already) {
                if (MessageBox.Show(this, "Run the persistent orbital station as a server of its own beside the main world?" + Environment.NewLine + Environment.NewLine +
                        GroupPorts.Describe(plan) + Environment.NewLine + "The host service is then restarted, which leaves the worlds running.",
                        Title, MessageBoxButtons.OKCancel, MessageBoxIcon.Question) != DialogResult.OK) return;
                HostLine("Setting up the station server; making its folder can take a few minutes...");
                var done = await Task.Run(() => GroupPorts.RunAddStation(control, true));
                if (!done.Ok || !done.Accepted) { HostLine("The station server was not set up. " + GroupPorts.Describe(done)); return; }
                var (exit, _) = await RunGroupScript(control, "restart-host", false);
                HostLine(exit == 0 ? "The station server is set up. Press Start to build and start it."
                    : $"The station server is set up, but the host service did not restart (exit {exit}). Use Restart host service, then Start.");
            }
            ReadGroups();
            station = servedGroups.FirstOrDefault(served => served.Group.Beside && LocalHosting.GroupRegions(served.Group).Any(region => region.Id == "station"));
            if (plan.Already) HostLine(string.Join(" ", plan.Steps));
        } catch (Exception e) when (e is Win32Exception or IOException or InvalidOperationException or UnauthorizedAccessException or JsonException or InvalidDataException) {
            HostLine("Station server: " + e.Message);
        } finally {
            groupScriptRunning = false;
            ApplyHostGates();
        }
        // The picker's change shows it.
        if (station != null) groupPicker.SelectedIndex = servedGroups.ToList().IndexOf(station);
    }

    // Draws the board from the last status lines and the last update check.
    private void ShowBoard() {
        if (host == null || hostBoard == null || hostCheckedAt == default) return;
        var cards = new List<RegionCard>();
        bool? coordinator = null;
        int? serverBehind = serverCheck is { Ok: true, IsIncomplete: false } check ? check.Behind : null;
        if (host.Control is { Group: not null }) {
            if (!controlInGroup && HostBoard.Server(host.World, serverStatusOutput, null) is { } own) cards.Add(own);
            cards.AddRange(HostBoard.Regions(groupStatusOutput, regionsBehind, mainlandRegion));
            coordinator = HostBoard.Coordinator(groupStatusOutput);
        } else if (host.Control != null) {
            if (HostBoard.Server(host.World, serverStatusOutput, serverBehind) is { } own) cards.Add(own);
        } else if (plainRunning is { } running) {
            cards.Add(new RegionCard("server", host.World, false, running ? RegionRun.Running : RegionRun.Stopped, running ? "Running" : "Stopped",
                null, RegionBuild.Unknown, "Not checked", null, "port " + host.Port, null));
        }
        // A failed check keeps the last rows under its message rather than blanking the board.
        // Only a status that answered can tell that a dismissed problem has gone away.
        if (ManagerStateDir is { } managerState) {
            var (withManager, other) = ManagerAdvice.Merge(cards, ManagerView.TryRead(managerState));
            cards = [.. withManager];
            foreach (var line in other) if (managerLinesShown.Add(line)) HostLine(line);
        }
        if (hostStatusProblem == null) hostBoard.Dismissed?.Prune(cards);
        if (cards.Count > 0 || hostStatusProblem == null) hostBoard.ShowCards(cards, coordinator, "Checked " + hostCheckedAt.ToString("T"));
        if (hostStatusProblem != null) hostBoard.ShowMessage(hostStatusProblem, true);
        if (hostPage != null) {
            var tone = hostStatusProblem != null || cards.Any(c => c.Problems.Count > 0) ? Tone.Bad
                : cards.Any(c => c.Run == RegionRun.Working) ? Tone.Busy
                : cards.Any(c => c.Run == RegionRun.Running) ? Tone.Good : Tone.Idle;
            navRail.SetStatus(hostPage, tone);
        }
    }

    private async Task StartHosting() {
        if (host == null || byond == null || hostStart == null) return;
        var profile = host;
        var bin = byond;
        actingServer = true;
        ApplyHostGates();
        try {
            if (profile.Update != null && !await Task.Run(() => LocalHosting.Listening(profile.Port)))
                HostLine($"Updating to origin/{profile.Update.Branch} and rebuilding {profile.World}; this can take a few minutes...");
            // The bot supervisor is started by this window, not detached, so it stops when the launcher closes.
            var botWanted = false;
            var lines = await Task.Run(() => LocalHosting.Run(profile, bin, LocalHosting.Listening, start => {
                if (profile.Bot is { } bot && start.FileName == bot.Php) botWanted = true;
                else { using var process = Process.Start(start); }
            }));
            foreach (var line in lines) HostLine(line);
            if (botWanted) await StartBot();
        } catch (Exception e) when (e is Win32Exception or IOException or InvalidOperationException) {
            HostLine("Local hosting failed: " + e.Message);
        } finally {
            actingServer = false;
            ApplyHostGates();
            await RefreshHostState();
        }
    }

    // Update and restart without saving (Val, 2026-11-13): destructive, so the question says what is lost and what is kept.
    private static string UnsavedQuestion(string target) => $"Update and restart {target} WITHOUT SAVING? " +
        "Anything players did since the last completed save is lost. Nothing is wiped: the last completed save is backed up, " +
        "the update is built first while the world keeps running (a failed build stops nothing), then the world is ended " +
        "and starts on the new build from that save. Players are kicked until it is back. Stopped and asleep regions are left alone.";

    private const string UnlockQuestion = "Check the save for BYOND lock files (left when a world is killed) and remove them? "
        + "Only worlds that are stopped with no action running are touched.";
    private const string ForceUnlockQuestion = "Remove BYOND lock files even from a world that looks running? Use this only when its "
        + "dd.exe is gone. Removing a lock a running world holds can corrupt its save.";

    // Accepted actions finish in the script's worker; the timer follows them until they settle.
    private async Task HostAction(string action, string label) {
        if (host?.Control is not { } control) return;
        var forced = action is "kill" or "force-restart" or "force-unlock" or "update-unsaved";
        var question = action switch {
            "update-unsaved" => UnsavedQuestion("the server"),
            "unlock" => UnlockQuestion,
            "force-unlock" => ForceUnlockQuestion,
            _ => forced ? label + " the server? It is ended at once WITHOUT saving: anything since the last completed save is lost. Use this only for a server that hangs."
                : label + " the server? Players are saved and can rejoin when it is back.",
        };
        if (action != "update" && MessageBox.Show(this, question, "Civ13 Launcher",
                MessageBoxButtons.OKCancel, forced ? MessageBoxIcon.Warning : MessageBoxIcon.Question,
                action == "update-unsaved" ? MessageBoxDefaultButton.Button2 : MessageBoxDefaultButton.Button1) != DialogResult.OK) return;
        actingServer = true;
        ApplyHostGates();
        try {
            var answer = await Task.Run(() => LocalHosting.RunControl(control, action));
            HostLine(answer.Message);
        } catch (Exception e) when (e is Win32Exception or IOException or InvalidOperationException) {
            HostLine(label + " failed: " + e.Message);
        } finally {
            // An accepted action holds the server's lock by now, so the status read keeps it busy until it settles.
            actingServer = false;
            await RefreshHostState();
        }
    }

    // Group actions run shard_group.py for every region; deploy and restart-host run their .bat in a
    // hidden cmd.exe and stream its lines here. Nothing opens a console window or takes focus.
    // region: one region id (the One region row), or null for every region.
    // confirmed: the operator already answered one question for several regions (RunFix).
    private async Task GroupAction(string action, string label, string? region = null, bool confirmed = false) {
        if (host?.Control is not { } control || control.Group == null) return;
        var target = region == null ? "every region" : "region " + region;
        var question = action switch {
            "update" => $"Check out and compile the group's revision in {(region == null ? "every stopped or asleep region" : target + " (it must be stopped or asleep)")}? " +
                "An asleep region keeps sleeping while the update builds beside it, then is stopped from its save and starts on the new build at its next wake.",
            "update-offline" => "Update every region that is not running to the latest master, so each is ready when it starts? " +
                "Running regions are left alone: nobody is kicked and no world is stopped or woken. Stopped regions build it one at a time " +
                "and install it; asleep regions build it while they sleep, then are stopped from their save and start on it at their next wake. " +
                "The status line shows each region's progress.",
            "stage" => $"Build the latest update beside {target} while the worlds keep running? Nobody is kicked. " +
                "Save, update and restart then only has to hand each running region over; a region that is asleep or empty gets it on its own.",
            "restart-host" => "Restart the host service? The worlds keep running.",
            "match-mainland" => "Bring the other regions up to the exact build the Gateway is running now (the mainland's, in a group " +
                "without a Gateway)? The Gateway stays running. If a region is already newer, diverged, or cannot be verified, the match stops " +
                "before making changes. Eligible builds are prepared first. Occupied regions get a warning before switching; stopped " +
                "regions take the update without being started. This is a one-time sync, not a change to automatic updates.",
            "maintenance" => "Run the daily maintenance now? The latest master is prepared in the background while everyone keeps playing; " +
                "if it cannot be prepared for any region, nothing changes anywhere. Players in every occupied region then see the same " +
                "countdown, and each running region saves and switches to the update, one after another (its players are moved across " +
                "automatically). Regions that are asleep or stopped get the update without being started. The gateway stays on its port.",
            "unlock" => UnlockQuestion,
            "force-unlock" => ForceUnlockQuestion,
            "freeze" => $"Put {target} to sleep now? Only an empty, saved world sleeps; a join or travel wakes it.",
            "thaw" => $"Wake {target} from sleep?",
            "config-apply" => $"Write the overlays' host settings into {target}? A running world uses them from its next restart.",
            "setup" => $"Create or refresh {target}'s folder and config? It must be stopped. A region newly added to the group config is set up "
                + "and enrolled for travel with the running regions, which keep running.",
            "update-unsaved" => UnsavedQuestion(target),
            "kill" or "force-restart" => $"{label} {target}? It is ended at once WITHOUT saving: anything since its last completed save is lost. Use this only for a server that hangs.",
            "restart" => $"{label} {target}? It saves, stops and starts on the build it has, so players are kicked until it is back. " +
                "To move players over without kicking them, use Save, update and restart: it builds the latest master beside the running world, " +
                "and players keep playing on the old world (held only while their own level saves) until the new one has loaded the save.",
            _ => $"{label} {target}? Players are saved and can rejoin when it is back.",
        };
        if (action is "stop" or "restart") question += " " + WarningNote();
        if (region == null && action is "start" or "stop" or "restart" or "update" or "stage" && BusyNames() is { Length: > 0 } skipped)
            question += $" Busy now and left alone: {skipped}.";
        if (action == "fresh-world") { if (region != null) await FreshWorld(region); return; }
        if (action == "deploy") { await ChooseAndDeploy(label, region == null ? null : [region]); return; }
        if (!confirmed && MessageBox.Show(this, question, "Civ13 Launcher", MessageBoxButtons.OKCancel,
                action is "force-unlock" or "update-unsaved" ? MessageBoxIcon.Warning : MessageBoxIcon.Question,
                action == "update-unsaved" ? MessageBoxDefaultButton.Button2 : MessageBoxDefaultButton.Button1) != DialogResult.OK) return;
        if (action == "restart-host") {
            groupScriptRunning = true;
            ApplyHostGates();
            HostLine(label + "...");
            try {
                var (exit, _) = await RunGroupScript(control, action, false);
                HostLine(exit == 0 ? label + " finished." : $"{label} stopped with exit code {exit}; see the lines above.");
            } catch (Exception e) when (e is Win32Exception or IOException or InvalidOperationException) {
                HostLine(label + " failed: " + e.Message);
            } finally {
                groupScriptRunning = false;
                await RefreshHostState();
            }
            return;
        }
        // The rollout might have reached handover while the confirmation was open.
        if (region != null && (action is "start" or "stop") && groupScriptRunning && !PriorityControlsDuringDeploy(region)) {
            HostLine(label + " was not sent: the deployment is no longer only building updates.");
            return;
        }
        // Only what this request acts on is locked while it is sent: the one region, or the All regions row.
        if (region != null && !actingRegions.Add(region)) return;
        if (region == null) actingAll++;
        ApplyHostGates();
        try {
            if (action == "setup") HostLine($"Setting up {target}; fetching and making its worktree can take a minute...");
            var answer = await Task.Run(() => LocalHosting.RunGroup(control, action, null, region));
            HostLine(answer.Message);
        } catch (Exception e) when (e is Win32Exception or IOException or InvalidOperationException) {
            HostLine(label + " failed: " + e.Message);
        } finally {
            if (region != null) actingRegions.Remove(region);
            else actingAll--;
            // An accepted action holds its region's lock by now, so the status read keeps that region busy until it settles.
            await RefreshHostState();
        }
    }

    // A fix button on the board: cards is the row it was pressed on, every region sharing the problem (the board's
    // group banner), or nothing for the board's own lines. Each runs the same action, with the same question and
    // locks, as the button of that name below the board; several regions get one question, then each in turn.
    // The board discards the returned task, so a failure is reported here rather than lost.
    private async Task RunFix(IReadOnlyList<RegionCard> cards, RegionFix fix) {
        try { await RunFixNow(cards, fix); }
        catch (Exception e) when (e is Win32Exception or IOException or InvalidOperationException or UnauthorizedAccessException) { HostLine(fix.Label + " failed: " + e.Message); }
    }

    private async Task RunFixNow(IReadOnlyList<RegionCard> cards, RegionFix fix) {
        if (host == null) return;
        if (fix.Action.StartsWith(ManagerAdvice.AckPrefix, StringComparison.Ordinal)) {
            if (ManagerAdvice.ParseAck(fix.Action) is { } ack) foreach (var card in cards) ManagerCommand("ack", card.Id, ack.Finding, ack.Since);
            return;
        }
        switch (fix.Action) {
            case RegionFix.CheckStatus: await RefreshHostState(); return;
            case RegionFix.RestartHost: await GroupAction("restart-host", "Restart host service"); return;
            case RegionFix.OpenLog:
                if (cards.Count > 0) OpenWorldLog(cards[0].Id);
                return;
        }
        if (cards.Count == 0) return;
        if (cards is [{ Id: "server" }]) {
            if (fix.Action == "start") await StartHosting();
            else await HostAction(fix.Action, fix.Label);
            return;
        }
        if (cards.Count == 1) { await GroupAction(fix.Action, fix.Label, cards[0].Id); return; }
        var ids = cards.Select(card => card.Id).Where(id => id != "server").Distinct().ToList();
        if (fix.Action == "deploy") { await ChooseAndDeploy(fix.Label, ids); return; }
        var names = string.Join(", ", cards.Select(card => card.Name));
        if (MessageBox.Show(this, $"{fix.Label} these {ids.Count} regions: {names}? Each gets the same request as its own {fix.Label} button, one after another.",
                "Civ13 Launcher", MessageBoxButtons.OKCancel, MessageBoxIcon.Question) != DialogResult.OK) return;
        foreach (var id in ids) await GroupAction(fix.Action, fix.Label, id, true);
    }

    // A region's world log, or host.json's own server's.
    private void OpenWorldLog(string id) {
        if (host == null) return;
        if (id == "server" || host.Control?.Group is not { } group) {
            Open(new ProcessStartInfo(Path.Combine(host.GameDirectory, "logs", "world.log")) { UseShellExecute = true }, "the world log");
            return;
        }
        string? path;
        try { path = LocalHosting.RegionLog(group, id); }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException or JsonException) { HostLine("Could not read " + group.Config + ": " + e.Message); return; }
        if (path == null) { HostLine("The group config names no root folder."); return; }
        Open(new ProcessStartInfo(path) { UseShellExecute = true }, "the world log");
    }

    // The names of the regions an every-region action would skip, for its question.
    private string BusyNames() {
        var busy = busyRegions.Concat(actingRegions).Distinct()
            .Select(id => hostBoard?.Cards.FirstOrDefault(card => card.Id == id)?.Name ?? id).ToList();
        return string.Join(", ", busy);
    }

    private async Task FreshWorld(string region) {
        if (host?.Control is not { Group: not null } control) return;
        using var dialog = new Form { Text = "Start a fresh world: " + region, FormBorderStyle = FormBorderStyle.FixedDialog,
            MinimizeBox = false, MaximizeBox = false, StartPosition = FormStartPosition.CenterParent,
            AutoSize = true, AutoSizeMode = AutoSizeMode.GrowAndShrink, Padding = new Padding(12) };
        var layout = new FlowLayoutPanel { FlowDirection = FlowDirection.TopDown, AutoSize = true, WrapContents = false };
        layout.Controls.Add(new Label { Text = "Use Save and stop first. This archives this region's map save, backups and rollback, " +
            "then starts its existing build on a fresh map. Buildings, factions, local player-built transits, saved bodies and their inventory " +
            "are removed from the active world. Account preferences/notes, bans, settings, reputation and raid cooldowns remain. " +
            "Linked transfer groups and separate extraction/vehicle storage are refused: use Fresh world (all regions) for those. " +
            "Nothing is permanently deleted; recovery is manual from the archive reported in the host log. " +
            "Type the exact region id to confirm: " + region,
            MaximumSize = new Size(480, 0), AutoSize = true });
        var confirmation = new TextBox { Width = 300 };
        var go = new Button { Text = "Archive world and start fresh", DialogResult = DialogResult.OK, AutoSize = true, Enabled = false };
        confirmation.TextChanged += (_, _) => go.Enabled = confirmation.Text == region;
        layout.Controls.Add(confirmation);
        layout.Controls.Add(go);
        var cancel = new Button { Text = "Cancel", DialogResult = DialogResult.Cancel, AutoSize = true };
        layout.Controls.Add(cancel);
        dialog.Controls.Add(layout);
        dialog.CancelButton = cancel;
        if (LauncherSkin.Show(dialog, this) != DialogResult.OK || confirmation.Text != region) return;
        if (!actingRegions.Add(region)) return;
        ApplyHostGates();
        try {
            var answer = await Task.Run(() => LocalHosting.RunGroup(control, "fresh-world", null, region, null, region));
            HostLine(answer.Message);
        } catch (Exception e) when (e is Win32Exception or IOException or InvalidOperationException) {
            HostLine("Fresh world refused: " + e.Message);
        } finally {
            actingRegions.Remove(region);
            await RefreshHostState();
        }
    }

    // The group id from the group config ("group"), which the group fresh world must be confirmed with.
    private static string? GroupId(HostGroup group) {
        try {
            using var document = JsonDocument.Parse(File.ReadAllText(group.Config));
            return document.RootElement.TryGetProperty("group", out var id) && id.ValueKind == JsonValueKind.String ? id.GetString() : null;
        } catch (Exception e) when (e is IOException or UnauthorizedAccessException or JsonException) {
            return null;
        }
    }

    // Fresh world for every region of a linked group at once (shard_group.py group-fresh-world).
    private async Task GroupFreshWorld() {
        if (host?.Control is not { Group: { } group } control) return;
        var id = GroupId(group);
        if (id == null) { HostLine("Fresh world (all regions) refused: the group config has no group id."); return; }
        using var dialog = new Form { Text = "Start a fresh world in every region", FormBorderStyle = FormBorderStyle.FixedDialog,
            MinimizeBox = false, MaximizeBox = false, StartPosition = FormStartPosition.CenterParent,
            AutoSize = true, AutoSizeMode = AutoSizeMode.GrowAndShrink, Padding = new Padding(12) };
        var layout = new FlowLayoutPanel { FlowDirection = FlowDirection.TopDown, AutoSize = true, WrapContents = false };
        layout.Controls.Add(new Label { Text = "Use Save and stop on every region first. This stops the travel agents and coordinator, archives every " +
            "region's map save, backups, rollback, travel store and extraction/vehicle-key stores plus the group's coordinator store, then starts every region on a fresh map. " +
            "Every character, building and faction, travellers in flight and account home worlds are reset. Accounts, bans and settings remain. " +
            "Nothing is permanently deleted; recovery is manual from the archive under the group folder. " +
            "Type the exact group id to confirm: " + id,
            MaximumSize = new Size(480, 0), AutoSize = true });
        var confirmation = new TextBox { Width = 300 };
        var go = new Button { Text = "Archive every region and start fresh", DialogResult = DialogResult.OK, AutoSize = true, Enabled = false };
        confirmation.TextChanged += (_, _) => go.Enabled = confirmation.Text == id;
        layout.Controls.Add(confirmation);
        layout.Controls.Add(go);
        var cancel = new Button { Text = "Cancel", DialogResult = DialogResult.Cancel, AutoSize = true };
        layout.Controls.Add(cancel);
        dialog.Controls.Add(layout);
        dialog.CancelButton = cancel;
        if (LauncherSkin.Show(dialog, this) != DialogResult.OK || confirmation.Text != id) return;
        actingWhole++;
        ApplyHostGates();
        try {
            var answer = await Task.Run(() => LocalHosting.RunGroup(control, "group-fresh-world", null, null, null, null, id));
            HostLine(answer.Message);
        } catch (Exception e) when (e is Win32Exception or IOException or InvalidOperationException or ArgumentException) {
            HostLine("Fresh world (all regions) refused: " + e.Message);
        } finally {
            actingWhole--;
            await RefreshHostState();
        }
    }

    // Advance epoch: the mainland takes the chosen epoch live (no restart), then every awake region; the
    // others follow the mainland when they next run (shard_group.py epoch). Epochs only move forward.
    private async Task AdvanceEpoch() {
        if (host?.Control is not { Group: not null } control) return;
        using var dialog = new Form { Text = "Advance epoch", FormBorderStyle = FormBorderStyle.FixedDialog, MinimizeBox = false, MaximizeBox = false,
            StartPosition = FormStartPosition.CenterParent, AutoSize = true, AutoSizeMode = AutoSizeMode.GrowAndShrink, Padding = new Padding(12) };
        var layout = new FlowLayoutPanel { FlowDirection = FlowDirection.TopDown, AutoSize = true, WrapContents = false };
        layout.Controls.Add(new Label { Text = "Move every region to this epoch now, with no restart. The mainland changes first and every running " +
            "region with it; a region that is asleep or stopped catches up when it next runs. Epochs only move forward: a region already " +
            "there or later keeps its own. Players see the change announced. This cannot be undone from the launcher.",
            MaximumSize = new Size(460, 0), AutoSize = true, Margin = new Padding(0, 0, 0, 8) });
        var picker = new ComboBox { DropDownStyle = ComboBoxStyle.DropDownList, Width = 200 };
        picker.Items.AddRange(LocalHosting.EpochNames);
        layout.Controls.Add(picker);
        var buttons = new FlowLayoutPanel { FlowDirection = FlowDirection.RightToLeft, AutoSize = true, Width = 460, Margin = new Padding(0, 8, 0, 0) };
        var cancel = new Button { Text = "Cancel", DialogResult = DialogResult.Cancel, AutoSize = true };
        var go = new Button { Text = "Advance", DialogResult = DialogResult.OK, AutoSize = true, Enabled = false };
        picker.SelectedIndexChanged += (_, _) => go.Enabled = picker.SelectedIndex >= 0;
        buttons.Controls.Add(cancel);
        buttons.Controls.Add(go);
        layout.Controls.Add(buttons);
        dialog.Controls.Add(layout);
        dialog.AcceptButton = go;
        dialog.CancelButton = cancel;
        if (LauncherSkin.Show(dialog, this) != DialogResult.OK || picker.SelectedIndex < 0) return;
        var ordinal = picker.SelectedIndex;
        actingWhole++;
        ApplyHostGates();
        try {
            HostLine("Advancing every region to the epoch " + LocalHosting.EpochNames[ordinal] + "...");
            HostLine((await Task.Run(() => LocalHosting.RunGroup(control, "epoch", null, null, ordinal))).Message);
        } catch (Exception e) when (e is Win32Exception or IOException or InvalidOperationException) {
            HostLine("Advance epoch failed: " + e.Message);
        } finally {
            actingWhole--;
            await RefreshHostState();
        }
    }

    // The host's own config files in the group's overlays (HostSettingsDialog); not tied to a running action.
    private void ShowHostSettings() {
        if (host?.Control is not { } control || OverlayLocations() is not { } locations) return;
        using var dialog = new HostSettingsDialog(control, locations);
        LauncherSkin.Show(dialog, this);
    }

    // How long players online are warned (chat countdown, Status tab and Discord) before Save and stop,
    // Restart or Save, update and restart saves a region. Stored in the group config; applies to the next action.
    private void ShowShutdownWarning() {
        if (host?.Control?.Group is not { } group) return;
        int current;
        try { current = HostSettings.ShutdownWarningSeconds(group); }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException or System.Text.Json.JsonException) {
            HostLine("Could not read " + group.Config + ": " + e.Message);
            return;
        }
        using var dialog = new Form { Text = "Players' warning", FormBorderStyle = FormBorderStyle.FixedDialog, MinimizeBox = false, MaximizeBox = false,
            StartPosition = FormStartPosition.CenterParent, AutoSize = true, AutoSizeMode = AutoSizeMode.GrowAndShrink, Padding = new Padding(12) };
        var layout = new FlowLayoutPanel { FlowDirection = FlowDirection.TopDown, AutoSize = true, WrapContents = false };
        layout.Controls.Add(new Label { AutoSize = true, MaximumSize = new Size(460, 0), Margin = new Padding(0, 0, 0, 8),
            Text = "Before Save and stop, Restart or Save, update and restart saves a region with players online, they get this long a " +
                "countdown in chat and on the Status tab, and Discord is told. Admins can call it off in game with Cancel Planned Restart. " +
                "0 saves at once. Applies from the next action; the worlds keep running." });
        var row = new FlowLayoutPanel { AutoSize = true, Margin = new Padding(0) };
        var minutes = new NumericUpDown { Minimum = 0, Maximum = HostSettings.MaxShutdownWarningSeconds / 60, DecimalPlaces = 1, Increment = 0.5m,
            Value = Math.Min(HostSettings.MaxShutdownWarningSeconds / 60, current / 60m), Width = 70 };
        row.Controls.Add(minutes);
        row.Controls.Add(new Label { Text = "minutes", AutoSize = true, Margin = new Padding(6, 6, 0, 0) });
        layout.Controls.Add(row);
        var buttons = new FlowLayoutPanel { AutoSize = true, Margin = new Padding(0, 10, 0, 0) };
        var save = new Button { Text = "Save", AutoSize = true, DialogResult = DialogResult.OK };
        var cancel = new Button { Text = "Cancel", AutoSize = true, DialogResult = DialogResult.Cancel };
        buttons.Controls.Add(save);
        buttons.Controls.Add(cancel);
        layout.Controls.Add(buttons);
        dialog.Controls.Add(layout);
        dialog.AcceptButton = save;
        dialog.CancelButton = cancel;
        if (LauncherSkin.Show(dialog, this) != DialogResult.OK) return;
        var seconds = (int)Math.Round(minutes.Value * 60);
        try {
            HostSettings.SetShutdownWarningSeconds(group, seconds);
            HostLine(seconds == 0 ? "Players' warning off: saves start at once." : "Players' warning set to " + seconds + " seconds.");
        } catch (Exception e) when (e is IOException or UnauthorizedAccessException or System.Text.Json.JsonException or InvalidDataException) {
            HostLine("Could not save the players' warning: " + e.Message);
        }
    }

    // Update when empty (group config update_when_empty): once the last player leaves a region and it has saved,
    // the host service builds the latest master beside it and attempts a standby handover. Applies at the next check.
    private void ShowUpdateWhenEmpty() {
        if (host?.Control?.Group is not { } group) return;
        bool current, follows;
        try { current = HostSettings.UpdateWhenEmpty(group); follows = HostSettings.FollowsRemote(group); }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException or System.Text.Json.JsonException) {
            HostLine("Could not read " + group.Config + ": " + e.Message);
            return;
        }
        using var dialog = new Form { Text = "Update when empty", FormBorderStyle = FormBorderStyle.FixedDialog, MinimizeBox = false, MaximizeBox = false,
            StartPosition = FormStartPosition.CenterParent, AutoSize = true, AutoSizeMode = AutoSizeMode.GrowAndShrink, Padding = new Padding(12) };
        var layout = new FlowLayoutPanel { FlowDirection = FlowDirection.TopDown, AutoSize = true, WrapContents = false };
        layout.Controls.Add(new Label { AutoSize = true, MaximumSize = new Size(460, 0), Margin = new Padding(0, 0, 0, 8),
            Text = "When the last player leaves a region and it has saved, the host service checks for new commits (every few minutes). " +
                "If there are any, it builds them beside the running world, then hands the region over: the save is backed up, the new " +
                "build loads it beside the old world, and only a load that succeeds takes over. A save the new code cannot read leaves the " +
                "old world running. Players who join once the update has started do not stop it: they are warned, saved with the world " +
                "and reconnected to the new build. " +
                "The mainland keeps its existing build while asleep or recovering and updates only through a standby handover. " +
                "Mainlands without save or handover support defer automatic updates. " +
                "It never wipes a world. A TDM group, which does not save, updates between rounds: the battle takes the update with " +
                "its next map, and an empty non-mainland barracks restarts onto it." +
                (follows ? "" : " This group does not fetch yet, so turning it on also sets it to follow origin/master.") });
        var enabled = new CheckBox { Text = "Update regions when they are empty", AutoSize = true, Checked = current };
        layout.Controls.Add(enabled);
        var buttons = new FlowLayoutPanel { AutoSize = true, Margin = new Padding(0, 10, 0, 0) };
        var save = new Button { Text = "Save", AutoSize = true, DialogResult = DialogResult.OK };
        var cancel = new Button { Text = "Cancel", AutoSize = true, DialogResult = DialogResult.Cancel };
        buttons.Controls.Add(save);
        buttons.Controls.Add(cancel);
        layout.Controls.Add(buttons);
        dialog.Controls.Add(layout);
        dialog.AcceptButton = save;
        dialog.CancelButton = cancel;
        if (LauncherSkin.Show(dialog, this) != DialogResult.OK) return;
        try {
            var followed = HostSettings.SetUpdateWhenEmpty(group, enabled.Checked);
            HostLine(!enabled.Checked ? "Update when empty off: regions take updates only from Save, update and restart or Update offline regions."
                : "Update when empty on: regions move onto new commits once empty and saved." + (followed ? " The group now follows origin/master." : ""));
        } catch (Exception e) when (e is IOException or UnauthorizedAccessException or System.Text.Json.JsonException or InvalidDataException) {
            HostLine("Could not save Update when empty: " + e.Message);
        }
    }

    // Daily maintenance (group config "maintenance", scripts/shard-group/daily_maintenance.py): once a day at a set host time every
    // region moves onto one build together. The host service starts it, so it runs while the launcher is closed.
    private void ShowDailyMaintenance() {
        if (host?.Control?.Group is not { } group) return;
        HostSettings.Maintenance current;
        try { current = HostSettings.DailyMaintenance(group); }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException or System.Text.Json.JsonException or InvalidDataException) {
            HostLine("Could not read " + group.Config + ": " + e.Message);
            return;
        }
        using var dialog = new Form { Text = "Daily maintenance", FormBorderStyle = FormBorderStyle.FixedDialog, MinimizeBox = false, MaximizeBox = false,
            StartPosition = FormStartPosition.CenterParent, AutoSize = true, AutoSizeMode = AutoSizeMode.GrowAndShrink, Padding = new Padding(12) };
        var layout = new FlowLayoutPanel { FlowDirection = FlowDirection.TopDown, AutoSize = true, WrapContents = false };
        layout.Controls.Add(new Label { AutoSize = true, MaximumSize = new Size(460, 0), Margin = new Padding(0, 0, 0, 8),
            Text = current.Persistent
                ? "Once a day, at the time below (this computer's clock), every region is updated to the latest master together.\n\n" +
                    "The update is prepared in the background while everyone keeps playing. If it cannot be prepared for any region, " +
                    "nothing changes anywhere that day.\n\n" +
                    "Players in every occupied region then see the same countdown. When it ends, each running region saves and switches " +
                    "to the update, one after another, and its players are moved across automatically. Regions that are asleep or " +
                    "stopped get the update without being started. The gateway stays on its port.\n\n" +
                    "An admin who uses Cancel Planned Restart in the game keeps that region as it is until the next day. If this computer " +
                    "is off at the set time, maintenance still runs up to 90 minutes late; after that it waits for the next day.\n\n" +
                    "The quietest hours on this host have been 01:00 to 05:00."
                : "This group does not save (TDM), so daily maintenance is not used. Its battle updates between rounds and its barracks when empty." });
        var enabled = new CheckBox { Text = "Run daily maintenance", AutoSize = true, Checked = current.Enabled, Enabled = current.Persistent };
        layout.Controls.Add(enabled);
        // Labels anchored Left only are centred on the row's height, so they line up with the boxes at any DPI.
        var row = new FlowLayoutPanel { AutoSize = true, WrapContents = false, Margin = new Padding(0, 6, 0, 0), Enabled = current.Persistent };
        row.Controls.Add(new Label { Text = "Time (24-hour)", AutoSize = true, Anchor = AnchorStyles.Left, Margin = new Padding(0, 0, 6, 0) });
        var parts = current.Time.Split(':');
        var time = new DateTimePicker { Format = DateTimePickerFormat.Custom, CustomFormat = "HH:mm", ShowUpDown = true, Width = LogicalToDeviceUnits(80),
            Value = DateTime.Today.AddHours(int.Parse(parts[0], System.Globalization.CultureInfo.InvariantCulture)).AddMinutes(int.Parse(parts[1], System.Globalization.CultureInfo.InvariantCulture)) };
        row.Controls.Add(time);
        row.Controls.Add(new Label { Text = "Players' countdown (minutes)", AutoSize = true, Anchor = AnchorStyles.Left, Margin = new Padding(16, 0, 6, 0) });
        var warning = new NumericUpDown { Minimum = 0, Maximum = HostSettings.MaxMaintenanceWarningMinutes, Value = current.WarningMinutes, Width = LogicalToDeviceUnits(60) };
        row.Controls.Add(warning);
        layout.Controls.Add(row);
        var buttons = new FlowLayoutPanel { AutoSize = true, Margin = new Padding(0, 10, 0, 0) };
        var save = new Button { Text = "Save", AutoSize = true, DialogResult = DialogResult.OK, Enabled = current.Persistent };
        var cancel = new Button { Text = "Cancel", AutoSize = true, DialogResult = DialogResult.Cancel };
        buttons.Controls.Add(save);
        buttons.Controls.Add(cancel);
        layout.Controls.Add(buttons);
        dialog.Controls.Add(layout);
        dialog.AcceptButton = save;
        dialog.CancelButton = cancel;
        if (LauncherSkin.Show(dialog, this) != DialogResult.OK) return;
        var chosen = time.Value.ToString("HH:mm", System.Globalization.CultureInfo.InvariantCulture);
        try {
            HostSettings.SetDailyMaintenance(group, enabled.Checked, chosen, (int)warning.Value);
            HostLine(enabled.Checked ? $"Daily maintenance on at {chosen} with a {(int)warning.Value}-minute countdown; the host service applies it within a minute."
                : "Daily maintenance off: regions take updates only when empty or from Save, update and restart.");
        } catch (Exception e) when (e is IOException or UnauthorizedAccessException or System.Text.Json.JsonException or InvalidDataException) {
            HostLine("Could not save Daily maintenance: " + e.Message);
        }
    }

    // Start region (group config start_region): where brand-new characters start, and fallen ones whose bed does not
    // keep their home. Existing homes stay where they are. The mainland keeps the era, the bot link and moon returns.
    private void ShowStartRegion() {
        if (host?.Control?.Group is not { } group) return;
        (string Mainland, string Current, IReadOnlyList<HostSettings.StartChoice> Choices) start;
        try { start = HostSettings.StartRegion(group); }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException or System.Text.Json.JsonException or InvalidDataException) {
            HostLine("Could not read " + group.Config + ": " + e.Message);
            return;
        }
        using var dialog = new Form { Text = "Start region", FormBorderStyle = FormBorderStyle.FixedDialog, MinimizeBox = false, MaximizeBox = false,
            StartPosition = FormStartPosition.CenterParent, AutoSize = true, AutoSizeMode = AutoSizeMode.GrowAndShrink, Padding = new Padding(12) };
        var layout = new FlowLayoutPanel { FlowDirection = FlowDirection.TopDown, AutoSize = true, WrapContents = false };
        layout.Controls.Add(new Label { AutoSize = true, MaximumSize = new Size(460, 0), Margin = new Padding(0, 0, 0, 8),
            Text = "Brand-new players start here, and so does anyone whose character died without a bed that keeps their home. " +
                "Players who already live in a land keep it. The mainland still sets the era and stays the bot's region. " +
                "Applies within a minute or two; the worlds keep running." });
        var picker = new ComboBox { DropDownStyle = ComboBoxStyle.DropDownList, Width = 260 };
        foreach (var choice in start.Choices)
            picker.Items.Add(choice.Name + (choice.Id == start.Mainland ? " (mainland)" : ""));
        picker.SelectedIndex = Math.Max(0, start.Choices.ToList().FindIndex(choice => choice.Id == start.Current));
        layout.Controls.Add(picker);
        var buttons = new FlowLayoutPanel { AutoSize = true, Margin = new Padding(0, 10, 0, 0) };
        var save = new Button { Text = "Save", AutoSize = true, DialogResult = DialogResult.OK };
        var cancel = new Button { Text = "Cancel", AutoSize = true, DialogResult = DialogResult.Cancel };
        buttons.Controls.Add(save);
        buttons.Controls.Add(cancel);
        layout.Controls.Add(buttons);
        dialog.Controls.Add(layout);
        dialog.AcceptButton = save;
        dialog.CancelButton = cancel;
        if (LauncherSkin.Show(dialog, this) != DialogResult.OK || picker.SelectedIndex < 0 || picker.SelectedIndex >= start.Choices.Count) return;
        var picked = start.Choices[picker.SelectedIndex];
        if (picked.Id == start.Current) return;
        try {
            HostSettings.SetStartRegion(group, picked.Id);
            HostLine("Start region set to " + picked.Name + ": new players start there from the host service's next check.");
        } catch (Exception e) when (e is IOException or UnauthorizedAccessException or System.Text.Json.JsonException or InvalidDataException) {
            HostLine("Could not save the start region: " + e.Message);
        }
    }

    // Travel starts (group config keep_down per region): a traveller bound for a land that is not running starts it,
    // unless it is kept down here. Saved at once; the host reads it at each traveller's request, so no world restarts.
    private void ShowTravelStarts() {
        if (host?.Control?.Group is not { } group) return;
        IReadOnlyList<HostSettings.TravelStart> regions;
        (bool On, int ColdAfterMinutes) ready;
        try { regions = HostSettings.TravelStarts(group); ready = HostSettings.Readiness(group); }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException or System.Text.Json.JsonException or InvalidDataException) {
            HostLine("Could not read " + group.Config + ": " + e.Message);
            return;
        }
        using var dialog = new Form { Text = "Travel and ready lands", FormBorderStyle = FormBorderStyle.FixedDialog, MinimizeBox = false, MaximizeBox = false,
            StartPosition = FormStartPosition.CenterParent, AutoSize = true, AutoSizeMode = AutoSizeMode.GrowAndShrink, Padding = new Padding(12) };
        var layout = new FlowLayoutPanel { FlowDirection = FlowDirection.TopDown, AutoSize = true, WrapContents = false };
        layout.Controls.Add(new Label { AutoSize = true, MaximumSize = new Size(460, 0), Margin = new Padding(0, 0, 0, 8),
            Text = "When a player travels to a land that is not running, the host starts it for them (building it first if it is " +
                "behind, one build at a time) and tells them it is being prepared. Untick a land to keep it down: travellers " +
                "to it are turned back until you start it yourself. Sleeping lands still wake as before." });
        var list = new CheckedListBox { CheckOnClick = true, Width = 300, IntegralHeight = false };
        foreach (var region in regions)
            list.Items.Add(region.Name, !region.KeptDown);
        list.Height = Math.Max(1, Math.Min(regions.Count, 16)) * list.ItemHeight + 8;
        layout.Controls.Add(list);
        // Ready lands: suspended next to players, cold storage when nobody is next door (ready_neighbours, cold_after_minutes).
        var keepReady = new CheckBox { AutoSize = true, Checked = ready.On, Margin = new Padding(0, 10, 0, 0),
            Text = "Keep lands next to players ready to wake in seconds" };
        layout.Controls.Add(keepReady);
        layout.Controls.Add(new Label { AutoSize = true, MaximumSize = new Size(460, 0), Margin = new Padding(0, 2, 0, 6),
            Text = "A land next to one with players stays suspended in memory, and one in cold storage is started ahead. " +
                "Gaia and the oceans around it are always kept ready. Kept-down lands are never started ahead." });
        var coldRow = new FlowLayoutPanel { AutoSize = true, WrapContents = false, Margin = new Padding(0) };
        coldRow.Controls.Add(new Label { AutoSize = true, Text = "Cold storage after", Margin = new Padding(0, 6, 4, 0) });
        var coldAfter = new NumericUpDown { Minimum = 0, Maximum = HostSettings.MaxColdAfterMinutes, Value = ready.ColdAfterMinutes, Width = 70 };
        coldRow.Controls.Add(coldAfter);
        coldRow.Controls.Add(new Label { AutoSize = true, Text = "minutes with nobody next door (0 = never)", Margin = new Padding(4, 6, 0, 0) });
        layout.Controls.Add(coldRow);
        keepReady.CheckedChanged += (_, _) => coldRow.Enabled = keepReady.Checked;
        coldRow.Enabled = keepReady.Checked;
        var buttons = new FlowLayoutPanel { AutoSize = true, Margin = new Padding(0, 10, 0, 0) };
        var save = new Button { Text = "Save", AutoSize = true, DialogResult = DialogResult.OK };
        var cancel = new Button { Text = "Cancel", AutoSize = true, DialogResult = DialogResult.Cancel };
        buttons.Controls.Add(save);
        buttons.Controls.Add(cancel);
        layout.Controls.Add(buttons);
        dialog.Controls.Add(layout);
        dialog.AcceptButton = save;
        dialog.CancelButton = cancel;
        if (LauncherSkin.Show(dialog, this) != DialogResult.OK) return;
        var minutes = (int)coldAfter.Value;
        if (keepReady.Checked != ready.On || minutes != ready.ColdAfterMinutes) {
            try {
                HostSettings.SetReadiness(group, keepReady.Checked, minutes);
                HostLine(!keepReady.Checked ? "Ready lands off: lands sleep and wake on their own timers again."
                    : "Ready lands on: lands next to players stay ready" + (minutes == 0 ? "; none go to cold storage." : ", and lands with nobody next door go to cold storage after " + minutes + " minutes."));
            } catch (Exception e) when (e is IOException or UnauthorizedAccessException or System.Text.Json.JsonException or InvalidDataException) {
                HostLine("Could not save ready lands: " + e.Message);
            }
        }
        var kept = regions.Where((region, index) => !list.GetItemChecked(index)).Select(region => region.Id).ToList();
        if (kept.SequenceEqual(regions.Where(region => region.KeptDown).Select(region => region.Id))) return;
        try {
            HostSettings.SetKeptDown(group, kept);
            HostLine(kept.Count == 0 ? "Travel starts on for every land: travellers start any land that is not running."
                : "Travel starts: " + string.Join(", ", regions.Where(region => kept.Contains(region.Id)).Select(region => region.Name))
                    + " kept down - travellers are turned back until you start " + (kept.Count == 1 ? "it" : "them") + ".");
        } catch (Exception e) when (e is IOException or UnauthorizedAccessException or System.Text.Json.JsonException or InvalidDataException) {
            HostLine("Could not save travel starts: " + e.Message);
        }
    }

    // The name each region shows on the BYOND hub (SERVER_NAME in its overlay), as its own window.
    private void ShowHubNames() {
        if (host?.Control is not { } control || OverlayLocations() is not { } locations) return;
        using var dialog = new HubNamesDialog(control, locations);
        LauncherSkin.Show(dialog, this);
    }

    private IReadOnlyList<HostSettings.Location>? OverlayLocations() {
        if (host?.Control is not { Group: { } group }) return null;
        IReadOnlyList<HostSettings.Location> locations;
        try { locations = HostSettings.Locations(group); }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException or System.Text.Json.JsonException) {
            HostLine("Could not read the overlays from " + group.Config + ": " + e.Message);
            return null;
        }
        if (locations.Count == 0) {
            HostLine("The group config names no overlay folder. Add \"overlay\" (for every region) or a region's \"overlay\" to " + group.Config + " first.");
            return null;
        }
        return locations;
    }

    // One sentence on the players' countdown, for the stop, restart and deploy questions.
    private string WarningNote() {
        if (host?.Control?.Group is not { } group) return "";
        try {
            var seconds = HostSettings.ShutdownWarningSeconds(group);
            return seconds == 0 ? "Players' warning is off, so the save starts at once."
                : $"Players online first get a {seconds}-second countdown in game and on Discord (Players' warning).";
        } catch (Exception e) when (e is IOException or UnauthorizedAccessException or System.Text.Json.JsonException) {
            return "";
        }
    }

    private const string DeployQuestion = "Update the ticked regions without stopping them. The Gateway (in a persistent group without one, the mainland) " +
        "updates first if selected; other regions never update past its build. Each new build starts beside the running world, " +
        "loads its save and takes over so players can reconnect. Anything done after a level was saved is not carried over. " +
        "If the save or load fails, the old world carries on. A region from before handovers is saved, stopped and started instead, once. " +
        "Regions that are asleep get the staged build when they wake; regions left unticked keep running.";

    // Asks which regions to update (all ticked, or only `only` from the One region row; the mainland is
    // marked), then deploys them.
    // only: the regions to tick (the One region row's region, or the regions sharing a problem on the board).
    private async Task ChooseAndDeploy(string label, IReadOnlyCollection<string>? only = null) {
        if (host?.Control?.Group is not { } group) return;
        IReadOnlyList<LocalHosting.GroupRegion> regions;
        try { regions = LocalHosting.GroupRegions(group); }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException or System.Text.Json.JsonException or InvalidDataException) {
            HostLine("Could not read the regions from " + group.Config + ": " + e.Message);
            return;
        }
        using var dialog = new Form { Text = label, FormBorderStyle = FormBorderStyle.FixedDialog, MinimizeBox = false, MaximizeBox = false,
            StartPosition = FormStartPosition.CenterParent, AutoSize = true, AutoSizeMode = AutoSizeMode.GrowAndShrink, Padding = new Padding(12) };
        var layout = new FlowLayoutPanel { FlowDirection = FlowDirection.TopDown, AutoSize = true, WrapContents = false };
        layout.Controls.Add(new Label { Text = (DeployQuestion + " " + WarningNote()).Trim(), MaximumSize = new Size(460, 0), AutoSize = true, Margin = new Padding(0, 0, 0, 8) });
        var list = new CheckedListBox { CheckOnClick = true, Width = 460, Height = Math.Min(16, regions.Count) * 20 + 8, IntegralHeight = false };
        // A region in the middle of its own action is left unticked: the others need not wait for it.
        bool Busy(string id) => busyRegions.Contains(id) || actingRegions.Contains(id);
        foreach (var region in regions)
            list.Items.Add(region.Name + (region.Mainland && !Alone(regions) ? " (mainland)" : "") + (Busy(region.Id) ? " (busy now)" : ""),
                only == null ? !Busy(region.Id) : only.Contains(region.Id));
        layout.Controls.Add(list);
        // Val (2026-12-04): update now, even with players online, without waiting out the countdown.
        var skipWarning = new CheckBox { Text = "Skip the players' countdown: save and hand over at once, even with players online",
            AutoSize = true, MaximumSize = new Size(460, 0), Margin = new Padding(0, 8, 0, 0) };
        layout.Controls.Add(skipWarning);
        var buttons = new FlowLayoutPanel { FlowDirection = FlowDirection.RightToLeft, AutoSize = true, Width = 460, Margin = new Padding(0, 8, 0, 0) };
        var cancel = new Button { Text = "Cancel", DialogResult = DialogResult.Cancel, AutoSize = true };
        var go = new Button { Text = label, DialogResult = DialogResult.OK, AutoSize = true };
        buttons.Controls.Add(cancel);
        buttons.Controls.Add(go);
        layout.Controls.Add(buttons);
        dialog.Controls.Add(layout);
        dialog.AcceptButton = go;
        dialog.CancelButton = cancel;
        go.Enabled = list.CheckedIndices.Count > 0;
        // ItemCheck fires before the box changes, so count the pending state.
        list.ItemCheck += (_, e) => go.Enabled = list.CheckedIndices.Count + (e.NewValue == CheckState.Checked ? 1 : 0) - (e.CurrentValue == CheckState.Checked ? 1 : 0) > 0;
        if (LauncherSkin.Show(dialog, this) != DialogResult.OK || list.CheckedIndices.Count == 0) return;
        var chosen = list.CheckedIndices.Cast<int>().Select(index => regions[index].Id).ToList();
        // Every region ticked runs the whole group, so a region added to the config later is never skipped.
        // From the One region row the ids stay explicit, so a region added meanwhile is never pulled in; a group
        // beside the main one always names them (GroupScriptStep).
        await DeployGroup(label, only == null && chosen.Count == regions.Count && !group.Beside ? [] : chosen, skipWarning.Checked);
    }

    // The whole update (deploy.bat): pull, stage the build beside the running worlds, then once every build is
    // ready hand each running region over to it (scripts/shard-group handover) and restart the host service.
    // The exit-3 loop below belonged to the stop-and-start deploy; a handover never leaves a world stopped,
    // so deploy.bat no longer returns it. It stays for an older deploy.bat on the host.
    // The Host tab's group status line shows each region's staged build and a standby loading beside it.
    // A region whose world does not save (refused because it is busy, or the save failed) is still running
    // when deploy.bat stops at the save step; nothing has been updated yet. The operator then chooses:
    // force-stop those regions without a save and carry on, or start the regions that did stop again.
    // skipWarning: no players' countdown before each save (deploy.bat skip-warning).
    private async Task DeployGroup(string label, IReadOnlyList<string> regions, bool skipWarning = false) {
        if (host?.Control is not { } control || control.Group == null || groupScriptRunning) return;
        SelectHostTab();
        groupScriptRunning = true;
        ApplyHostGates();
        ShowServerUpdateBusy();
        var which = regions.Count == 0 ? "every region" : string.Join(", ", regions);
        HostLine($"{label}: {which}" + (skipWarning ? " (no players' countdown)" : "") + "...");
        try {
            var (exit, output) = await RunGroupScript(control, "deploy", false, regions, skipWarning);
            while (exit == LocalHosting.DeployUnsaved) {
                var (_, status) = await Task.Run(() => LocalHosting.RunCaptured(LocalHosting.GroupStep(control, "status")));
                // Regions left out of the deploy keep running on purpose.
                var unsaved = LocalHosting.UnsavedRegions(status, output).Where(region => regions.Count == 0 || regions.Contains(region.Id)).ToList();
                if (unsaved.Count == 0) break;
                var names = string.Join(Environment.NewLine, unsaved.Select(region => "  " + region.Name + ": " + region.Reason));
                HostLine("Did not save, still running:" + Environment.NewLine + names);
                var choice = MessageBox.Show(this,
                    "These regions did not save, so they are still running and nothing has been updated yet:" + Environment.NewLine + Environment.NewLine +
                    names + Environment.NewLine + Environment.NewLine +
                    "Yes: force-stop them WITHOUT saving and carry on with the update. They go back to their last completed save, " +
                    "so anything played there since then is lost." + Environment.NewLine +
                    "No: cancel the update and start the regions that already stopped again.",
                    "Civ13 Launcher", MessageBoxButtons.YesNo, MessageBoxIcon.Warning, MessageBoxDefaultButton.Button2);
                if (choice != DialogResult.Yes) {
                    HostLine("Update cancelled. Starting the regions that stopped again...");
                    if (regions.Count == 0) HostLine((await Task.Run(() => LocalHosting.RunGroup(control, "start"))).Message);
                    else foreach (var region in regions) HostLine((await Task.Run(() => LocalHosting.RunGroup(control, "start", null, region))).Message);
                    return;
                }
                foreach (var region in unsaved)
                    HostLine((await Task.Run(() => LocalHosting.RunGroup(control, "kill", null, region.Id))).Message);
                HostLine("Carrying on with the update...");
                (exit, output) = await RunGroupScript(control, "deploy", true, regions);
            }
            HostLine(exit == 0 ? label + " finished." : $"{label} stopped with exit code {exit}; see the lines above.");
        } catch (Exception e) when (e is Win32Exception or IOException or InvalidOperationException) {
            HostLine(label + " failed: " + e.Message);
        } finally {
            groupScriptRunning = false;
            await RefreshHostState();
            await CheckAllUpdates();
        }
    }

    // Runs deploy.bat or restart-host.bat, streaming each line to the Host tab; returns its exit code and output.
    // The script has a time limit (LocalHosting.GroupScriptLimit) and the Cancel button ends it, so a script
    // that hangs never locks the Host tab until the launcher is closed.
    private async Task<(int Exit, string Output)> RunGroupScript(HostControl control, string script, bool resume, IReadOnlyList<string>? regions = null,
            bool skipWarning = false) {
        var output = new System.Text.StringBuilder();
        using var cancel = new CancellationTokenSource();
        groupScriptCancel = cancel;
        ShowGroupScriptCancel();
        try {
            var exit = await Task.Run(() => LocalHosting.RunStreamed(LocalHosting.GroupScriptStep(control, script, resume, regions, skipWarning), text => {
                lock (output) output.AppendLine(text);
                HostLine(text);
                try { BeginInvoke(() => {
                    if (script == "deploy" && ReferenceEquals(groupScriptCancel, cancel) && !cancel.IsCancellationRequested) {
                        var building = HostBoard.DeployBuilding(groupDeployBuilding, text);
                        if (building != groupDeployBuilding) {
                            groupDeployBuilding = building;
                            ApplyHostGates();
                        }
                    }
                }); } catch (InvalidOperationException) { } // the window closed
            }, cancel.Token));
            lock (output) return (exit, output.ToString());
        } catch (IOException e) when (e is LocalHosting.StepTimedOut or LocalHosting.StepCancelled) {
            groupDeployBuilding = false;
            ApplyHostGates();
            // Both scripts end the host service task before they start it again (deploy.bat in its last step).
            // Cut short between the two, the service would stay down until the next logon: start it, which
            // does nothing while it runs. This step has its own limit and is not tied to the cancelled one.
            var service = "";
            try {
                var exit = await Task.Run(() => LocalHosting.RunStreamed(LocalHosting.GroupScriptStep(control, "start-host"), _ => { }));
                if (exit != 0) service = $" The host service could not be started again (exit {exit}): use Restart host service.";
            } catch (Exception x) when (x is Win32Exception or IOException or InvalidOperationException) {
                service = " The host service could not be started again (" + x.Message + "): use Restart host service.";
            }
            // Ending the script ends neither a world nor work it already handed to a worker.
            throw new IOException(e.Message + " No world was stopped by this. A build or handover it already asked for carries on: " +
                "wait for the board to settle, then run the action again." + service, e);
        } finally {
            groupScriptCancel = null;
            groupDeployBuilding = false;
            ApplyHostGates();
            ShowGroupScriptCancel();
        }
    }

    // The Cancel button shows only while deploy.bat or restart-host.bat runs.
    private void ShowGroupScriptCancel() {
        if (hostScriptCancel == null) return;
        hostScriptCancel.Visible = groupScriptCancel != null;
        hostScriptCancel.Enabled = groupScriptCancel != null;
    }

    private void CancelGroupScript() {
        if (groupScriptCancel is not { } cancel) return;
        if (MessageBox.Show(this,
                "Cancel the running script? It is ended where it stands. No world is stopped by this, and a build or handover it already asked for " +
                "carries on. Use this for a script that hangs; a normal update can sit quietly for many minutes while it builds.",
                "Civ13 Launcher", MessageBoxButtons.YesNo, MessageBoxIcon.Warning, MessageBoxDefaultButton.Button2) != DialogResult.Yes) return;
        // It may have finished while the question was open.
        if (!ReferenceEquals(groupScriptCancel, cancel)) return;
        hostScriptCancel!.Enabled = false;
        groupDeployBuilding = false;
        ApplyHostGates();
        HostLine("Cancelling the running script...");
        try { cancel.Cancel(); } catch (ObjectDisposedException) { }
    }

    private bool PriorityControlsDuringDeploy(string region) =>
        groupDeployBuilding && actingWhole == 0 && !actingRegions.Contains(region) && !busyRegions.Contains(region)
        && HostBoard.IsPriorityRegion(groupStatusOutput, region);

    // Enables each host action by what it acts on, from the last status and the requests being sent now.
    // Whole-group changes and actual handovers still lock conflicting actions. Only the two
    // priority regions' Start/Stop controls are exempt while deploy is building beside them.
    private void ApplyHostGates() {
        var locked = groupScriptRunning || actingWhole > 0;
        var region = chosenRegion?.Invoke();
        var regionActing = region != null && actingRegions.Contains(region);
        var regionBusy = regionActing || (region != null && busyRegions.Contains(region));
        var ownBusy = serverBusy || actingServer;
        var anyBusy = locked || ownBusy || actingAll > 0 || actingRegions.Count > 0 || busyRegions.Count > 0;
        bool Open(HostGate gate) => gate == HostGate.RegionStartStop
            ? !regionBusy && (!locked || (region != null && PriorityControlsDuringDeploy(region)))
            : !locked && gate switch {
            HostGate.Region => !regionBusy,
            HostGate.RegionRescue => !regionActing,
            HostGate.All => actingAll == 0,
            HostGate.AllIdle => !anyBusy,
            HostGate.Server => !ownBusy,
            HostGate.ServerRescue => !actingServer,
            _ => false,
        };
        foreach (var (button, gate) in hostActions) button.Enabled = Open(gate);
        // The board's own fix buttons follow the same locks, per region.
        hostBoard?.SetGates(busyRegions.Concat(actingRegions).ToHashSet(), locked, anyBusy);
        foreach (var (item, gate) in hostMenuActions) item.Enabled = Open(gate);
        if (hostStart != null) hostStart.Enabled = !locked && !ownBusy && byond != null;
        var settled = hostControlBusy && !anyBusy;
        if (settled && hostStateText.Length > 0) HostLine(hostStateText);
        hostControlBusy = anyBusy;
        // The faster poll follows whatever is still working.
        if (hostPoll != null) hostPoll.Enabled = anyBusy;
        // An action that just finished may have changed a build: refresh the board's build column.
        // So may one region finishing while others still work.
        if (settled || (!locked && busyRegions.Count < lastBusyRegions)) _ = CheckAllUpdates();
        lastBusyRegions = busyRegions.Count;
    }

    private static string LauncherVersion() {
        var v = System.Reflection.Assembly.GetExecutingAssembly().GetName().Version!;
        return $"{v.Major}.{v.Minor}.{v.Build}";
    }

    // "Voice chat": install the voice app from this launcher's release, or
    // remove it. A running game's voice app holds its files: removal then
    // fails and says so, and nothing is lost.
    private async Task SetVoice(bool on) {
        if (voiceBusy) return;
        voiceBusy = true;
        voiceBox.Enabled = false;
        var directory = AppContext.BaseDirectory;
        try {
            if (on) {
                notesLabel.Text = "Downloading the voice app...";
                using var transport = new ReleaseTransport();
                using var record = new Social.GitHubReleaseRecord();
                Console.WriteLine(await VoiceInstaller.Install(directory, LauncherVersion(), transport, record));
                notesLabel.Text = "Voice chat is on from your next join: hold F5 to talk to players in sight, F6 for team radio.";
            } else {
                if (await Task.Run(() => VoiceInstaller.Remove(directory))) Console.WriteLine("Removed the voice app.");
                notesLabel.Text = "Voice chat is off.";
            }
        } catch (Exception e) when (e is IOException or UnauthorizedAccessException or InvalidDataException or HttpRequestException
            or TaskCanceledException or JsonException or ArgumentException) {
            Console.WriteLine("Voice app " + (on ? "install" : "removal") + " failed: " + e.Message);
            notesLabel.Text = on ? "Could not set up voice chat: " + e.Message
                : "Could not remove the voice app (close the game first): " + e.Message;
        } finally {
            voiceBox.Checked = VoiceChat.Installed() != null;
            voiceBox.Enabled = true;
            voiceBusy = false;
        }
    }

    // Keeps a voice app this launcher installed in step with the launcher's
    // own release. A hand-made voice\ (no install stamp) is never touched.
    private async Task UpdateVoice() {
        var directory = AppContext.BaseDirectory;
        string version;
        try {
            version = LauncherVersion();
            if (!VoiceInstaller.NeedsUpdate(directory, version)) return;
        } catch (ArgumentException) { return; }
        voiceBusy = true;
        voiceBox.Enabled = false;
        try {
            using var transport = new ReleaseTransport();
            using var record = new Social.GitHubReleaseRecord();
            Console.WriteLine(await VoiceInstaller.Install(directory, version, transport, record));
        } catch (Exception e) when (e is IOException or UnauthorizedAccessException or InvalidDataException or HttpRequestException
            or TaskCanceledException or JsonException or ArgumentException) {
            Console.WriteLine("Voice app update skipped: " + e.Message + " The installed voice app keeps working.");
        } finally {
            if (!IsDisposed) {
                voiceBox.Checked = VoiceChat.Installed() != null;
                voiceBox.Enabled = true;
            }
            voiceBusy = false;
        }
    }

    // "Show Join button on Discord": install or remove the Social SDK companion
    // (Social/CompanionInstaller.cs) and save sdk_presence. The companion is
    // stopped first; presence restarts by whichever route is then in use.
    private async Task SetCompanion(bool on) {
        if (companionBusy) return;
        companionBusy = true;
        joinButtonBox.Enabled = false;
        var directory = AppContext.BaseDirectory;
        var showing = discordBox.Checked;
        SetDiscordPresence(false, false); // Stops the companion if it runs
        try {
            if (on) {
                var v = System.Reflection.Assembly.GetExecutingAssembly().GetName().Version!;
                notesLabel.Text = "Downloading the Discord companion for the Join button...";
                using var transport = new ReleaseTransport();
                using var record = new Social.GitHubReleaseRecord();
                Console.WriteLine(await Social.CompanionInstaller.Install(directory, $"{v.Major}.{v.Minor}.{v.Build}", transport, record));
                PresenceSettings.SaveSdkPresence(root, true);
                notesLabel.Text = "Discord now shows a Join button while you play. Friends can join you from your profile.";
            } else {
                PresenceSettings.SaveSdkPresence(root, false);
                if (Social.CompanionInstaller.Remove(directory)) Console.WriteLine("Removed the Discord companion.");
                notesLabel.Text = "The Join button is off; Discord shows what you play without it.";
            }
        } catch (Exception e) when (e is IOException or UnauthorizedAccessException or InvalidDataException or HttpRequestException
            or TaskCanceledException or JsonException or ArgumentException) {
            Console.WriteLine("Discord companion " + (on ? "install" : "removal") + " failed: " + e.Message);
            notesLabel.Text = on ? "Could not set up the Discord Join button: " + e.Message : "Could not remove the Discord companion: " + e.Message;
            if (on) { try { PresenceSettings.SaveSdkPresence(root, false); } catch (Exception s) when (s is IOException or UnauthorizedAccessException) { } }
        } finally {
            presenceSettings = PresenceSettings.Load(root);
            joinButtonBox.Checked = presenceSettings.SdkPresence && Social.SdkPresence.Installed() != null;
            joinButtonBox.Enabled = true;
            companionBusy = false;
            SetDiscordPresence(showing, false);
        }
    }

    // Turning it off clears the activity at once; the choice is kept in discord.json.
    private void SetDiscordPresence(bool show, bool save) {
        if (save) {
            try { PresenceSettings.SaveShowActivity(root, show); }
            catch (Exception e) when (e is IOException or UnauthorizedAccessException) { Console.WriteLine("Could not save the Discord setting: " + e.Message); }
        }
        if (!show || presenceSettings.ApplicationId == null || !ageConfirmed) {
            presencePump.Stop();
            AttachFriends(null);
            presence?.Clear();
            presence?.Dispose();
            presence = null;
            return;
        }
        if (presence == null) {
            presence = Social.SdkPresence.Create(presenceSettings, Console.WriteLine, intent => _ = JoinFromDiscord(intent), dataRoot: root);
            if (presence is Social.SdkPresence sdkPresence) {
                AttachFriends(sdkPresence.Social);
                presencePump.Tick -= PumpPresence;
                presencePump.Tick += PumpPresence;
                presencePump.Start();
            }
        }
        presence.Browsing();
    }

    private void AttachFriends(Social.FriendsSession? session) {
        if (friendsSession != null) {
            friendsSession.Changed -= UpdateFriendsLink; friendsSession.TicketNotice -= ShowTicketNotice;
            friendsSession.InviteNotice -= ShowInviteNotice;
        }
        friendsDialog?.Close();
        friendsDialog = null;
        friendsSession = session;
        if (session != null) { session.Changed += UpdateFriendsLink; session.TicketNotice += ShowTicketNotice; session.InviteNotice += ShowInviteNotice; }
        UpdateFriendsLink();
    }

    private void UpdateFriendsLink() {
        var session = friendsSession;
        friendsLink.Visible = session != null && session.State != Social.SocialState.Unsupported;
        UpdateInviteLink();
        if (session == null) return;
        var online = session.Friends.Count(f => f.Online);
        var unread = session.TotalUnread;
        friendsLink.Text = "Friends" + (online > 0 ? $" ({online} online)" : "") + (unread > 0 ? $" - {unread} new" : "");
    }

    // The bot's DM after an admin answered the player's ticket. Only that it
    // arrived is shown here; the message itself is in Friends and in Discord.
    private void ShowTicketNotice(Social.DirectMessage message) {
        if (IsDisposed) return;
        notesLabel.Text = "An admin replied to your ticket. Open Friends or Discord to read it.";
    }

    // "Alex asks to join you - Accept / Decline" for the newest invite; the rest wait in Friends.
    private void UpdateInviteLink() {
        if (IsDisposed) return;
        var invite = friendsSession is { InvitesAvailable: true } s ? s.Invites.LastOrDefault() : null;
        inviteLink.Visible = invite != null;
        if (invite == null) { shownInvite = 0; return; }
        if (invite.Id == shownInvite) return;
        shownInvite = invite.Id;
        var text = Social.InviteText.Incoming(invite) + " - ";
        inviteLink.Text = text + "Accept / Decline";
        inviteLink.Links.Clear();
        inviteLink.Links.Add(text.Length, "Accept".Length, "accept");
        inviteLink.Links.Add(text.Length + "Accept / ".Length, "Decline".Length, "decline");
    }

    private void AnswerInvite(string? answer) {
        if (friendsSession is not { } session || session.Invite(shownInvite) is not { } invite) return;
        if (answer == "accept") notesLabel.Text = session.Accept(invite.Id);
        else if (answer == "decline") session.Decline(invite.Id);
    }

    private void ShowInviteNotice(string text) {
        if (IsDisposed) return;
        notesLabel.Text = text;
    }

    // A new game's voice (team chat, and controls with a level 2 voice app).
    // The previous game's voice, if any, is closed: only the newest game's
    // team and voice are shown.
    private void AttachVoice(VoiceSession session) {
        var old = voiceSession;
        voiceSession = session;
        voiceDialog?.Close();
        voiceDialog = null;
        old?.Dispose();
        session.Arrived += () => {
            try { BeginInvoke(() => { if (ReferenceEquals(voiceSession, session)) session.Pump(); }); }
            catch (Exception e) when (e is InvalidOperationException or ObjectDisposedException) { }
        };
        // Retry starts a new run of the voice app, with a team chat of its own.
        session.ChatStarted += chat => { if (ReferenceEquals(voiceSession, session)) AttachTeamChat(chat); };
        session.Changed += UpdateVoiceLink;
        if (session.Run != null) AttachTeamChat(session.Run.Chat);
        UpdateVoiceLink();
    }

    // The current voice app run's team chat; the window's pump reads it (VoiceSession.Pump).
    private void AttachTeamChat(TeamChatSession session) {
        var old = teamChat;
        teamChat = session;
        teamChatDialog?.Close();
        teamChatDialog = null;
        old?.Dispose();
        session.Changed += UpdateTeamChatLink;
        UpdateTeamChatLink();
    }

    private void UpdateVoiceLink() {
        if (IsDisposed) return;
        var session = voiceSession;
        // The game closed and its voice app with it: nothing more to show.
        if (session is { GameRunning: false, Run: null or { Ended: true } }) {
            voiceDialog?.Close();
            session.Dispose();
            voiceSession = session = null;
        }
        voiceLink.Visible = session?.Visible == true;
        if (session == null || !voiceLink.Visible) return;
        voiceLink.Text = session.Problem != null ? "Voice - problem" : session.Deafened ? "Voice - deafened" : session.Muted ? "Voice - muted" : "Voice";
    }

    private void ShowVoice() {
        if (voiceSession == null) return;
        if (voiceDialog is { IsDisposed: false }) { voiceDialog.Activate(); return; }
        voiceDialog = new VoiceDialog(voiceSession, ReinstallVoice);
        LauncherSkin.Apply(voiceDialog);
        voiceDialog.FormClosed += (_, _) => voiceDialog = null;
        voiceDialog.Show(this);
    }

    // Voice Retry after "needs reinstalling": the same install as the Voice
    // chat box. Null when it worked, else why not.
    private async Task<string?> ReinstallVoice() {
        if (voiceBusy) return "the voice app is already being updated.";
        voiceBusy = true;
        voiceBox.Enabled = false;
        try {
            using var transport = new ReleaseTransport();
            using var record = new Social.GitHubReleaseRecord();
            Console.WriteLine(await VoiceInstaller.Install(AppContext.BaseDirectory, LauncherVersion(), transport, record));
            return null;
        } catch (Exception e) when (e is IOException or UnauthorizedAccessException or InvalidDataException or HttpRequestException
            or TaskCanceledException or JsonException or ArgumentException) {
            Console.WriteLine("Voice app reinstall failed: " + e.Message);
            return e.Message;
        } finally {
            if (!IsDisposed) {
                voiceBox.Checked = VoiceChat.Installed() != null;
                voiceBox.Enabled = true;
            }
            voiceBusy = false;
        }
    }

    private void UpdateTeamChatLink() {
        if (IsDisposed) return;
        var session = teamChat;
        if (session is { Ended: true }) {
            teamChatDialog?.Close();
            session.Dispose();
            teamChat = session = null;
        }
        teamChatLink.Visible = session?.Team != null;
        if (session?.Team == null) return;
        teamChatLink.Text = "Team chat" + (session.Unread > 0 ? $" - {session.Unread} new" : "");
    }

    private void ShowTeamChat() {
        if (teamChat?.Team == null) return;
        if (teamChatDialog is { IsDisposed: false }) { teamChatDialog.Activate(); return; }
        teamChatDialog = new TeamChatDialog(teamChat);
        LauncherSkin.Apply(teamChatDialog);
        teamChatDialog.FormClosed += (_, _) => teamChatDialog = null;
        teamChatDialog.Show(this);
    }

    private void ShowFriends() {
        if (friendsSession == null) return;
        if (friendsDialog is { IsDisposed: false }) { friendsDialog.Activate(); return; }
        friendsDialog = new FriendsDialog(friendsSession, intent => _ = JoinFromDiscord(intent));
        LauncherSkin.Apply(friendsDialog);
        friendsDialog.FormClosed += (_, _) => friendsDialog = null;
        friendsDialog.Show(this);
    }

    private void PumpPresence(object? sender, EventArgs e) {
        if (presence is Social.SdkPresence sdk) sdk.Pump();
        else presencePump.Stop();
    }

    // A Join clicked in Discord (SDK presence only): the same Refresh, selection
    // and Join path as the Join button, for the catalog server the secret names.
    private async Task JoinFromDiscord(Social.JoinIntent intent) {
        if (IsDisposed) return;
        if (WindowState == FormWindowState.Minimized) WindowState = FormWindowState.Normal;
        Activate();
        var target = intent.Target;
        Console.WriteLine($"Discord asked to join {target.Name}.");
        if (byond == null || busy || !startupDone) {
            notesLabel.Text = $"Discord asked to join {target.Name}. The launcher is busy: choose it and press Join when ready.";
            return;
        }
        var radio = target.Provider == "Civ13.com" ? officialRadio : valRadio;
        if (radio.Checked) await Fetch();
        else {
            radio.Checked = true; // Starts the same Fetch as clicking it.
            for (var waited = 0; busy && waited < 300; waited++) await Task.Delay(100);
        }
        if (busy) return;
        foreach (ListViewItem item in serverList.Items) {
            var rowTarget = item.Tag switch { GameServer server => server.Target, DormantServer sleeping => sleeping.Target, _ => null };
            if (rowTarget == target) { serverList.SelectedItems.Clear(); item.Selected = true; item.EnsureVisible(); break; }
        }
        if (Selected()?.Target != target && SelectedDormant()?.Target != target) {
            notesLabel.Text = $"Discord asked to join {target.Name}, but it is not answering right now. Try Refresh shortly.";
            return;
        }
        UpdateJoinButton();
        await Join();
    }

    // "Playing" lasts while that DreamSeeker runs, then the launcher goes back to browsing.
    // With a presence session it follows the player's region and map as they travel.
    private async void WatchGame(Process game, GameServer server, GamePresence.Session? session = null) {
        using (game) {
            var since = DateTimeOffset.UtcNow;
            presence?.Playing(server, since);
            using var stop = new CancellationTokenSource();
            var follow = session == null ? Task.CompletedTask : FollowPlayer(server, since, session, stop.Token);
            try { await game.WaitForExitAsync(); }
            catch (InvalidOperationException) { return; }
            finally {
                stop.Cancel();
                try { await follow; } catch (OperationCanceledException) { }
            }
        }
        if (!IsDisposed) presence?.Browsing();
        // A voice app that never started leaves nothing to tell the window the game closed.
        if (!IsDisposed) UpdateVoiceLink();
    }

    // Asks the world where the player is every GamePresence.Interval and updates
    // Discord when that changes. A world that does not answer the ask properly
    // is not asked again for this game; a missed answer keeps the last place.
    private async Task FollowPlayer(GameServer server, DateTimeOffset since, GamePresence.Session session, CancellationToken token) {
        GamePresence.Place? shown = null;
        var delay = TimeSpan.FromSeconds(5); // the first answer once the game has had time to connect
        while (!token.IsCancellationRequested) {
            await Task.Delay(delay, token);
            delay = GamePresence.Interval;
            GamePresence.Place? place;
            try { place = await GamePresence.Ask(session, token); }
            catch (IOException e) { Console.WriteLine("Discord presence stops following regions: " + e.Message); return; }
            catch (Exception e) when (e is System.Net.Sockets.SocketException || e is OperationCanceledException && !token.IsCancellationRequested) { continue; }
            if (place == null || place == shown || IsDisposed) continue;
            shown = place;
            presence?.Playing(server, since, place);
        }
    }

    // Host action results go to the launcher log under the tabs, which every tab shares.
    private void HostLine(string line) => Console.WriteLine(line);

    // Runs the manager in this window unless a headless one already does; either way the board shows its state.
    private void StartManager(HostControl control, ServedGroup served) {
        if (managers.ContainsKey(served.Group.Config)) return;
        var what = served.Group.Beside ? $"Automatic fixes for {served.Name}" : "Automatic fixes";
        try {
            var stateDir = ManagerPaths.StateDir(control);
            Civ13.ServerManagement.Mesh.IMeshClient? mesh = hostMain?.Mesh is { Enabled: true }
                ? new Civ13.ServerManagement.Mesh.DynamicMeshClient(LocalMesh.StateDir(root), Civ13.ServerManagement.Manager.Limits.Long)
                : null;
            var manager = ManagerHost.Start(control, mesh: mesh);
            managers[served.Group.Config] = (stateDir, manager);
            HostLine(manager != null ? what + ": this launcher runs the manager (records in " + ManagerPaths.Folder(stateDir) + ")."
                : what + ": another manager runs (Civ13.exe --manage or another window); this window shows its state.");
        } catch (Exception e) when (e is IOException or InvalidDataException or System.Text.Json.JsonException or UnauthorizedAccessException) {
            HostLine(what + " unavailable: " + e.Message);
        }
    }

    private void ManagerCommand(string cmd, string? region = null, string? finding = null, DateTimeOffset? since = null) {
        if (ManagerStateDir is not { } stateDir) { HostLine("Automatic fixes are not set up for this host."); return; }
        try {
            ManagerCommands.Write(stateDir, cmd, region, finding, since: since);
            HostLine(cmd switch { "pause" => "Automatic fixes paused; status checks continue.", "resume" => "Automatic fixes resumed.",
                _ => $"Acknowledged {finding} on {region}." });
        } catch (Exception e) when (e is IOException or UnauthorizedAccessException or ArgumentException) { HostLine("Manager command failed: " + e.Message); }
    }

    private void UpdateDiscordLink() {
        discordLink.Text = discordState?.Step switch {
            DiscordLinkStep.AskAge => "Discord",
            DiscordLinkStep.AgeDeclined => "Discord (off)",
            DiscordLinkStep.Linked => "Discord (linked)",
            DiscordLinkStep.Linking => "Discord (linking...)",
            _ => "Discord",
        };
    }

    private void ShowDiscord() {
        if (discordState == null) return;
        if (discordDialog is { IsDisposed: false }) { discordDialog.Activate(); return; }
        discordDialog = new DiscordDialog(discordState, () => ShowFriends());
        LauncherSkin.Apply(discordDialog);
        discordDialog.FormClosed += (_, _) => discordDialog = null;
        discordDialog.Show(this);
    }

    // The age answer turns the Discord toggles, presence and the companion on or off.
    private void DiscordChanged() {
        if (IsDisposed || discordState == null) return;
        var confirmed = discordState.Age == DiscordAgeAnswer.Confirmed;
        if (confirmed != ageConfirmed) {
            ageConfirmed = confirmed;
            Console.WriteLine(confirmed ? "Discord features are available." : "Discord features are off until Discord's minimum age is confirmed.");
            if (OperatingSystem.IsWindows()) voiceBox.Visible = confirmed;
            if (presenceSettings.ApplicationId != null) {
                discordBox.Visible = confirmed;
                if (OperatingSystem.IsWindows()) joinButtonBox.Visible = confirmed;
                SetDiscordPresence(discordBox.Checked, false);
            }
        }
        UpdateDiscordLink();
    }

    // Discord is optional: any sign-in failure joins with the BYOND key alone.
    private async Task<string?> JoinTicket(int port) {
        if (!ageConfirmed || signIn?.SignedIn != true) return null;
        try { return await signIn.JoinTicket(port); }
        catch (DiscordSignInException e) {
            Console.WriteLine("Joining without Discord sign-in: " + e.Message);
            UpdateDiscordLink();
            return null;
        }
    }

    private void Open(ProcessStartInfo start, string what) => Open(() => { using var process = Process.Start(start); }, what);
    private void Open(Action start, string what) {
        try { start(); }
        catch (Exception e) when (e is Win32Exception or InvalidOperationException or IOException) {
            Console.WriteLine($"Could not open {what}: {e.Message}");
        }
    }

    private void SetStatus(string text) => statusLabel.Text = text;

    private void ReportError(string title, Exception error) {
        Console.WriteLine(title + ": " + error.Message);
        MessageBox.Show(this, error.Message, title, MessageBoxButtons.OK, MessageBoxIcon.Error);
    }
}
