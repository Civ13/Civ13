using System.Diagnostics;
using System.Drawing;
using System.Windows.Forms;

namespace Civ13.Launcher.Gui;

// Operations page: surfaces every host configuration, automation, policy, telemetry and
// diagnostic tool as organized cards instead of burying them inside a 20-item More menu.
internal sealed partial class LauncherWindow {
    private TabPage? operationsPage;

    private TabPage BuildOperationsPage(HostProfile profile) {
        var page = operationsPage = new TabPage("Operations") { Padding = new Padding(16, 12, 16, 12), AutoScroll = true, BackColor = UiChrome.LightCanvas };
        var rootPanel = new TableLayoutPanel {
            Dock = DockStyle.Top, AutoSize = true, ColumnCount = 1, Margin = Padding.Empty, BackColor = Color.Transparent,
        };
        rootPanel.ColumnStyles.Add(new ColumnStyle(SizeType.Percent, 100));

        var refreshBtn = new Button { Text = "Check status", AutoSize = true, Margin = new Padding(0, 2, 6, 2) };
        refreshBtn.Click += async (_, _) => await RefreshHostState();
        var backBtn = new Button { Text = "Back to Host board", AutoSize = true, Margin = new Padding(0, 2, 0, 2) };
        backBtn.Click += (_, _) => { if (hostPage != null) tabs.SelectedTab = hostPage; };
        rootPanel.Controls.Add(UiChrome.PageHeader(this, "Operations", "Configuration, maintenance policies, telemetry and diagnostics for this host.", refreshBtn, backBtn));

        CardPanel OpCard(string title, string description, params (string Label, Func<Task> Run, HostGate? Gate, bool Primary, bool Danger)[] actions) {
            var card = new CardPanel { Dock = DockStyle.Fill, Margin = new Padding(0, 0, 8, 8), Padding = new Padding(12, 10, 12, 10) };
            var stack = new TableLayoutPanel { Dock = DockStyle.Fill, AutoSize = true, ColumnCount = 1, BackColor = Color.Transparent };
            stack.ColumnStyles.Add(new ColumnStyle(SizeType.Percent, 100));
            stack.Controls.Add(new Label {
                Text = title, AutoSize = true, UseMnemonic = false, Font = new Font(Font, FontStyle.Bold),
                Margin = new Padding(0, 0, 0, 2), BackColor = Color.Transparent,
            });
            var desc = new Label {
                Text = description, AutoSize = true, UseMnemonic = false, ForeColor = StatusPaint.Muted,
                Font = new Font(Font.FontFamily, 8.75f), Margin = new Padding(0, 0, 0, 8),
                BackColor = Color.Transparent, MaximumSize = new Size(LogicalToDeviceUnits(380), 0),
            };
            stack.Controls.Add(desc);
            var btns = new FlowLayoutPanel { AutoSize = true, Margin = Padding.Empty, BackColor = Color.Transparent };
            foreach (var (label, run, gate, primary, danger) in actions) {
                var button = new Button { Text = label, AutoSize = true, UseMnemonic = false, Margin = new Padding(0, 0, 6, 2) };
                button.Click += async (_, _) => await run();
                if (primary) UiChrome.MakePrimary(button);
                else if (danger) UiChrome.MakeDanger(button);
                if (gate is { } g) hostActions.Add((button, g));
                btns.Controls.Add(button);
            }
            stack.Controls.Add(btns);
            card.Controls.Add(stack);
            return card;
        }

        void AddSection(string name, params CardPanel[] cards) {
            rootPanel.Controls.Add(UiChrome.SectionLabel(this, name));
            var grid = UiChrome.MakePairGrid();
            for (var i = 0; i < cards.Length; i++) {
                if (i % 2 == 1) cards[i].Margin = new Padding(0, 0, 0, 8);
                grid.Controls.Add(cards[i], i % 2, i / 2);
            }
            rootPanel.Controls.Add(grid);
        }

        AddSection("Configuration & Networking",
            OpCard("Host settings", "Adjust shard group paths, region tuning, and shared host parameters.",
                ("Open host settings…", () => { ShowHostSettings(); return Task.CompletedTask; }, null, false, false)),
            OpCard("Front door & ports", "Choose which region players join first and inspect every port in the group.",
                ("Front door & ports…", () => {
                    if (host?.Control is not { Group: not null } control) return Task.CompletedTask;
                    var bot = control.Group.Beside ? null : host?.Bot;
                    using var dialog = new FrontDoorDialog(control, bot?.Profile, HostLine, bot != null ? RestartBotForFrontDoor : null);
                    LauncherSkin.Show(dialog, this);
                    return Task.CompletedTask;
                }, null, false, false)),
            OpCard("Hub names & overlays", "Manage BYOND hub titles and overlay settings across regions.",
                ("Hub names…", () => { ShowHubNames(); return Task.CompletedTask; }, null, false, false)),
            OpCard("Start region", "Pick the default starting region for new players joining the cluster.",
                ("Start region…", () => { ShowStartRegion(); return Task.CompletedTask; }, null, false, false)),
            OpCard("Travel & ready lands", "Configure automatic waking and which lands stay warm for travellers.",
                ("Travel & ready lands…", () => { ShowTravelStarts(); return Task.CompletedTask; }, null, false, false)));

        AddSection("Automation & Maintenance",
            OpCard("Automatic fixes", "Self-healing manager checks stay active; pause or resume automated recovery actions.",
                ("Pause", () => { ManagerCommand("pause"); return Task.CompletedTask; }, null, false, false),
                ("Resume", () => { ManagerCommand("resume"); return Task.CompletedTask; }, null, false, false)),
            OpCard("Daily maintenance", "Schedule or trigger daily maintenance across all hosted regions.",
                ("Schedule…", () => { ShowDailyMaintenance(); return Task.CompletedTask; }, null, false, false),
                ("Run now", () => GroupAction("maintenance", "Run daily maintenance now"), HostGate.All, false, false)),
            OpCard("Players' warning & auto-update", "Set the shutdown countdown shown to players and when idle worlds update.",
                ("Players' warning…", () => { ShowShutdownWarning(); return Task.CompletedTask; }, null, false, false),
                ("Update when empty…", () => { ShowUpdateWhenEmpty(); return Task.CompletedTask; }, null, false, false)),
            OpCard("Host service & epoch", "Restart the background host service, advance the epoch, or match the gateway build.",
                ("Restart host service", () => GroupAction("restart-host", "Restart host service"), HostGate.AllIdle, false, false),
                ("Match gateway…", () => GroupAction("match-mainland", "Match gateway build"), HostGate.All, false, false),
                ("Advance epoch…", AdvanceEpoch, HostGate.AllIdle, false, true)));

        AddSection("Telemetry, Records & Diagnostics",
            OpCard("Phone panel", "Manage LAN HTTPS pairing, paired mobile/tablet devices, and operator access.",
                ("Open Phone panel…", () => { ShowPhonePanel(profile); return Task.CompletedTask; }, null, true, false)),
            OpCard("AI characters", "Inspect, stop, restart, and read logs for Ada and other autopilot runs.",
                ("AI characters…", () => {
                    if (host?.Control is not { Group: not null } control) return Task.CompletedTask;
                    using var dialog = new AgentRunsDialog(control);
                    LauncherSkin.Show(dialog, this);
                    return Task.CompletedTask;
                }, null, false, false)),
            OpCard("Player activity", "Read-only host activity summary across every region in the group.",
                ("Player activity…", () => {
                    if (host?.Control is not { Group: not null } control) return Task.CompletedTask;
                    using var dialog = new PlayerActivityDialog(control);
                    LauncherSkin.Show(dialog, this);
                    return Task.CompletedTask;
                }, null, false, false)),
            OpCard("Player records", "Read-only shared notes, warnings, bans, watchlist, and memos.",
                ("Player records…", () => {
                    if (host?.Control is not { Group: not null } control) return Task.CompletedTask;
                    using var dialog = new PlayerRecordsDialog(control);
                    LauncherSkin.Show(dialog, this);
                    return Task.CompletedTask;
                }, null, false, false)),
            OpCard("Windows process check", "Experimental read-only WMI health check and elevated one-click repairs.",
                ("Run WMI check…", () => {
                    using var dialog = new WmiHealthDialog(root);
                    LauncherSkin.Show(dialog, this);
                    return Task.CompletedTask;
                }, null, false, false)),
            OpCard("Setup & data folder", "View the resolved host.json configuration or open the local launcher folder.",
                ("Setup details", () => {
                    MessageBox.Show(this, SetupDetails(profile, servedGroups), "Host server setup", MessageBoxButtons.OK, MessageBoxIcon.Information);
                    return Task.CompletedTask;
                }, null, false, false),
                ("Data folder", () => { Open(new ProcessStartInfo(root) { UseShellExecute = true }, "the launcher data folder"); return Task.CompletedTask; }, null, false, false)));

        page.Controls.Add(rootPanel);
        return page;
    }
}
