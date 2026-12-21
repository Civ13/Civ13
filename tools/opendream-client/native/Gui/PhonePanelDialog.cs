using System.Drawing;
using System.Windows.Forms;
using Civ13.Launcher.WebPanel;

namespace Civ13.Launcher.Gui;

// Host server tab > "Phone panel…" (WebPanel/PanelHost.cs): whether the phone control panel runs, starting and
// stopping it, pairing a phone, the paired phones, the verbs operator phones may run and the firewall line. The window owns the PanelHost, so the
// panel keeps running after this dialog closes. Nothing here touches a server.
internal sealed class PhonePanelDialog : Form {
    private const int ContentWidth = 540;
    private const string GiveOperator = "Give operator page…";
    private const string TakeOperator = "Take operator page…";
    private const string Example = "{\"schema\": 1, \"enabled\": true}";
    private readonly string root;
    private readonly PanelHost panel;
    private readonly Action<string> hostLine;
    private readonly Label state = new() { AutoSize = true, MaximumSize = new Size(ContentWidth, 0), Margin = new Padding(0, 0, 0, 6) };
    private readonly Button start = new() { Text = "Start", AutoSize = true, AccessibleName = "Start the phone panel" };
    private readonly Button stop = new() { Text = "Stop", AutoSize = true, AccessibleName = "Stop the phone panel" };
    private readonly Button pair = new() { Text = "Pair a phone…", AutoSize = true, AccessibleName = "Pair a phone" };
    private readonly FlowLayoutPanel setup = new() { FlowDirection = FlowDirection.TopDown, WrapContents = false, AutoSize = true, Margin = new Padding(0, 6, 0, 0) };
    private readonly ListView phones = new() {
        View = View.Details, FullRowSelect = true, MultiSelect = false, HideSelection = false, HeaderStyle = ColumnHeaderStyle.Nonclickable,
        Width = ContentWidth, Height = 104, Margin = new Padding(0, 3, 0, 3), AccessibleName = "Paired phones"
    };
    private readonly Button remove = new() { Text = "Remove…", AutoSize = true, Enabled = false, AccessibleName = "Remove the selected phone" };
    private readonly Button operatorPage = new() { Text = GiveOperator, AutoSize = true, Enabled = false, AccessibleName = "Give the selected phone the operator page" };
    private readonly Button refresh = new() { Text = "Refresh", AutoSize = true, AccessibleName = "Refresh the paired phones" };
    private readonly Button verbs = new() { Text = "Phone verbs…", AutoSize = true, AccessibleName = "Choose the admin verbs operator phones may run" };
    private readonly TextBox firewall = new() {
        Multiline = true, ReadOnly = true, WordWrap = true, Width = ContentWidth, Height = 58, Margin = new Padding(0, 3, 0, 3),
        Font = new Font(FontFamily.GenericMonospace, 9f), AccessibleName = "Windows Firewall command"
    };
    private readonly Button copyFirewall = new() { Text = "Copy command", AutoSize = true, AccessibleName = "Copy the Windows Firewall command" };
    private readonly Label result = new() { AutoSize = true, MaximumSize = new Size(ContentWidth, 0), Margin = new Padding(0, 6, 0, 0) };
    private readonly System.Windows.Forms.Timer watch = new() { Interval = 2000 };
    private bool busy;

    public PhonePanelDialog(string root, PanelHost panel, Action<string> hostLine) {
        this.root = root;
        this.panel = panel;
        this.hostLine = hostLine;
        Text = "Phone panel";
        StartPosition = FormStartPosition.CenterParent;
        AutoScaleMode = AutoScaleMode.Dpi;
        Font = new Font("Segoe UI", 9.75f);
        AutoSize = true;
        AutoSizeMode = AutoSizeMode.GrowAndShrink;
        FormBorderStyle = FormBorderStyle.FixedDialog;
        MinimizeBox = MaximizeBox = false;
        state.Font = new Font(Font, FontStyle.Bold);

        var layout = new TableLayoutPanel { AutoSize = true, ColumnCount = 1, Padding = new Padding(12) };
        layout.Controls.Add(Note("Shows the Host tab's region board on a phone on the home Wi-Fi. Stopping the panel never touches a server.",
            new Padding(0, 0, 0, 8)));
        layout.Controls.Add(state);
        var run = new FlowLayoutPanel { AutoSize = true, Margin = new Padding(0) };
        run.Controls.Add(start);
        run.Controls.Add(stop);
        run.Controls.Add(pair);
        layout.Controls.Add(run);

        // Shown only while web-panel.json turns the panel off.
        setup.Controls.Add(Note(PanelSettings.FileName + " in the launcher folder turns the panel off. Delete it, or change it to this, " +
            "then press Start:", new Padding(0)));
        setup.Controls.Add(new TextBox {
            ReadOnly = true, Width = ContentWidth, Text = Example, Font = new Font(FontFamily.GenericMonospace, 9f),
            Margin = new Padding(0, 3, 0, 3), AccessibleName = "Example " + PanelSettings.FileName
        });
        var folder = new Button { Text = "Open launcher folder", AutoSize = true, Margin = new Padding(0, 3, 6, 3) };
        setup.Controls.Add(folder);
        layout.Controls.Add(setup);

        layout.Controls.Add(Heading("Paired phones"));
        phones.Columns.Add("Name", 180);
        phones.Columns.Add("Paired", 150);
        phones.Columns.Add("Operator", 80);
        phones.Columns.Add("Id", 110);
        layout.Controls.Add(phones);
        var manage = new FlowLayoutPanel { AutoSize = true, Margin = new Padding(0) };
        manage.Controls.Add(operatorPage);
        manage.Controls.Add(remove);
        manage.Controls.Add(refresh);
        manage.Controls.Add(verbs);
        layout.Controls.Add(manage);

        layout.Controls.Add(Heading("Windows Firewall"));
        layout.Controls.Add(Note("Run this once from an administrator prompt. The home network must be set to Private in Windows.", new Padding(0)));
        layout.Controls.Add(firewall);
        layout.Controls.Add(copyFirewall);

        layout.Controls.Add(result);
        var close = new Button { Text = "Close", AutoSize = true, DialogResult = DialogResult.Cancel, Anchor = AnchorStyles.Right, Margin = new Padding(3, 8, 0, 0) };
        layout.Controls.Add(close);
        Controls.Add(layout);
        CancelButton = close;

        start.Click += async (_, _) => await Run(starting: true);
        stop.Click += async (_, _) => await Run(starting: false);
        pair.Click += (_, _) => Pair();
        folder.Click += (_, _) => {
            try {
                Directory.CreateDirectory(root);
                System.Diagnostics.Process.Start(new System.Diagnostics.ProcessStartInfo(root) { UseShellExecute = true })?.Dispose();
            } catch (Exception e) when (e is IOException or UnauthorizedAccessException or System.ComponentModel.Win32Exception) {
                result.Text = "Could not open " + root + ": " + e.Message;
            }
        };
        phones.SelectedIndexChanged += (_, _) => ShowSelection();
        phones.KeyDown += (_, e) => { if (e.KeyCode == Keys.Delete && remove.Enabled) { e.Handled = true; Remove(); } };
        remove.Click += (_, _) => Remove();
        operatorPage.Click += (_, _) => Operator();
        refresh.Click += (_, _) => { result.Text = ""; ShowPhones(); };
        verbs.Click += (_, _) => Verbs();
        copyFirewall.Click += (_, _) => Copy(firewall.Text, "The firewall command");
        // The panel can stop by itself (its port is lost); keep the state line true while the dialog is open.
        watch.Tick += (_, _) => { if (!busy) ShowState(); };
        Shown += (_, _) => { ShowState(); ShowPhones(); watch.Start(); };
        FormClosed += (_, _) => watch.Dispose();
    }

    private static Label Note(string text, Padding margin) => new() { Text = text, AutoSize = true, MaximumSize = new Size(ContentWidth, 0), Margin = margin };
    private Label Heading(string text) => new() { Text = text, AutoSize = true, Font = new Font(Font, FontStyle.Bold), Margin = new Padding(0, 12, 0, 0) };

    private void ShowState() {
        var configured = PanelHost.Configured(root);
        var text = panel.Running ? "Running at " + panel.Settings?.Origin
            : !configured ? "Off: " + PanelSettings.FileName + " turns it off"
            : panel.Problem ?? "Off.";
        if (state.Text != text) state.Text = text;
        start.Enabled = !busy && !panel.Running;
        stop.Enabled = !busy && panel.Running;
        pair.Enabled = !busy && configured;
        setup.Visible = !configured;
        // A multiline box shows no placeholder, so the hint is its text and Copy waits for the real command.
        var command = panel.FirewallCommand;
        var shown = command ?? "Shown once the panel runs (press Start).";
        if (firewall.Text != shown) firewall.Text = shown;
        copyFirewall.Enabled = command != null;
    }

    private void ShowPhones() {
        var chosen = phones.SelectedItems.Count == 1 ? phones.SelectedItems[0].Name : null;
        phones.BeginUpdate();
        try {
            phones.Items.Clear();
            foreach (var device in panel.Devices()) {
                var item = new ListViewItem(device.Name) { Name = device.Id };
                item.SubItems.Add(device.Paired.ToLocalTime().ToString("g"));
                item.SubItems.Add(device.Operator ? "Yes" : "");
                item.SubItems.Add(device.Id);
                item.Tag = device.Operator;
                phones.Items.Add(item);
                if (device.Id == chosen) item.Selected = true;
            }
        } catch (Exception e) when (e is IOException or UnauthorizedAccessException or InvalidDataException or System.Text.Json.JsonException
                or InvalidOperationException or FormatException) {
            result.Text = "Could not read the paired phones: " + e.Message;
        } finally { phones.EndUpdate(); }
        ShowSelection();
    }

    // The two buttons act on the selected phone; the operator button says which way it goes.
    private void ShowSelection() {
        var one = !busy && phones.SelectedItems.Count == 1;
        remove.Enabled = one;
        operatorPage.Enabled = one;
        var has = phones.SelectedItems.Count == 1 && phones.SelectedItems[0].Tag is true;
        var text = has ? TakeOperator : GiveOperator;
        if (operatorPage.Text != text) {
            operatorPage.Text = text;
            operatorPage.AccessibleName = has ? "Take the operator page from the selected phone" : "Give the selected phone the operator page";
        }
    }

    // Start waits on the certificate and Stop on the listener (up to 5 seconds), so both run off the UI thread.
    private async Task Run(bool starting) {
        busy = true;
        ShowState();
        ShowSelection();
        result.Text = starting ? "Starting…" : "Stopping…";
        try {
            if (starting) {
                var started = await Task.Run(panel.Start);
                var line = started ? $"Phone panel on {panel.Settings?.Origin}." : "Phone panel: " + (panel.Problem ?? "not started.");
                hostLine(line);
                result.Text = started ? "" : "Not started; see the line above.";
            } else {
                await Task.Run(panel.Stop);
                hostLine("Phone panel stopped.");
                result.Text = "";
            }
        } finally {
            busy = false;
            if (!IsDisposed) { ShowState(); ShowPhones(); }
        }
    }

    private void Remove() {
        if (phones.SelectedItems.Count != 1) return;
        var item = phones.SelectedItems[0];
        var (id, name) = (item.Name, item.Text);
        if (MessageBox.Show(this, $"Remove {name} ({id})?\n\nIt is signed out at once and must be paired again to use the panel.", Text,
                MessageBoxButtons.YesNo, MessageBoxIcon.Warning, MessageBoxDefaultButton.Button2) != DialogResult.Yes) return;
        try {
            var removed = panel.Revoke(id);
            result.Text = removed ? $"Removed {name} ({id})." : $"{name} ({id}) was already removed.";
            if (removed) hostLine($"Phone panel: removed the phone {name} ({id}).");
        } catch (Exception e) when (e is IOException or UnauthorizedAccessException or InvalidDataException or System.Text.Json.JsonException) {
            result.Text = "Not removed: " + e.Message;
        }
        ShowPhones();
        phones.Focus();
    }

    // Gives or takes the operator page (WebPanel/PanelOperator.cs): reads in the running worlds, set only here on the PC.
    private void Operator() {
        if (phones.SelectedItems.Count != 1) return;
        var item = phones.SelectedItems[0];
        var (id, name) = (item.Name, item.Text);
        var give = item.Tag is not true;
        var question = give
            ? $"Give {name} ({id}) the operator page?\n\nIt lets this phone look up players, objects and their values in the running worlds. " +
              "It is read only, and each lookup is logged on the world under the phone's name."
            : $"Take the operator page from {name} ({id})?\n\nIt keeps the region board and its actions.";
        if (MessageBox.Show(this, question, Text, MessageBoxButtons.YesNo, give ? MessageBoxIcon.Warning : MessageBoxIcon.Question,
                MessageBoxDefaultButton.Button2) != DialogResult.Yes) return;
        try {
            var changed = panel.SetOperator(id, give);
            result.Text = !changed ? $"{name} ({id}) is no longer paired."
                : give ? $"{name} ({id}) has the operator page. Reload the page on the phone to see it."
                : $"{name} ({id}) no longer has the operator page.";
            if (changed) hostLine(give ? $"Phone panel: gave the phone {name} ({id}) the operator page." : $"Phone panel: took the operator page from the phone {name} ({id}).");
        } catch (Exception e) when (e is IOException or UnauthorizedAccessException or InvalidDataException or System.Text.Json.JsonException) {
            result.Text = "Not changed: " + e.Message;
        }
        ShowPhones();
        phones.Focus();
    }

    // The admin verbs operator phones may run (WebPanel/PanelVerbs.cs), kept in the panel's state folder. The panel reads
    // the list on each request, so a change here needs no restart.
    private void Verbs() {
        const string none = "(none)";
        var stateDir = panel.StateDir;
        using var show = new Form {
            Text = "Phone verbs", StartPosition = FormStartPosition.CenterParent, AutoScaleMode = AutoScaleMode.Dpi, Font = Font,
            FormBorderStyle = FormBorderStyle.FixedDialog, MinimizeBox = false, MaximizeBox = false, AutoSize = true, AutoSizeMode = AutoSizeMode.GrowAndShrink
        };
        var layout = new TableLayoutPanel { AutoSize = true, ColumnCount = 1, Padding = new Padding(12) };
        layout.Controls.Add(Note("Admin verbs a phone with the operator page may run. Verbs that delete, spawn, kick or ban, restart, send messages, " +
            "call procs or change permissions are always refused. The world must also allow the verb. Every run asks for a confirm on the phone " +
            "and is logged under the phone's name.", new Padding(0, 0, 0, 8)));
        var list = new ListView {
            View = View.Details, FullRowSelect = true, MultiSelect = false, HideSelection = false, HeaderStyle = ColumnHeaderStyle.Nonclickable,
            Width = ContentWidth, Height = 150, Margin = new Padding(0, 3, 0, 3), AccessibleName = "Verbs phones may run"
        };
        list.Columns.Add("Verb", 220);
        list.Columns.Add("Arguments", 150);
        list.Columns.Add("Shown on the phone as", 150);
        layout.Controls.Add(list);
        var drop = new Button { Text = "Remove", AutoSize = true, Enabled = false, AccessibleName = "Remove the selected verb" };
        layout.Controls.Add(drop);

        layout.Controls.Add(Heading("Add a verb"));
        layout.Controls.Add(Note("The verb's own name, such as cmd_admin_clean_player, and what it asks for, in order. Target is the object, " +
            "player or map tile the phone picks. Adding a verb that is already listed replaces its arguments.", new Padding(0, 0, 0, 3)));
        var name = new TextBox { Width = 300, MaxLength = 64, Margin = new Padding(0, 3, 0, 3), AccessibleName = "Verb name" };
        layout.Controls.Add(name);
        var kinds = new FlowLayoutPanel { AutoSize = true, Margin = new Padding(0) };
        var choices = new List<ComboBox>();
        for (var index = 0; index < PanelVerbs.MaxArgs; index++) {
            var choice = new ComboBox { DropDownStyle = ComboBoxStyle.DropDownList, Width = 100, Margin = new Padding(0, 3, 6, 3), AccessibleName = "Argument " + (index + 1) };
            choice.Items.Add(none);
            foreach (var kind in PanelVerbs.Kinds) choice.Items.Add(kind);
            choice.SelectedIndex = 0;
            choices.Add(choice);
            kinds.Controls.Add(choice);
        }
        layout.Controls.Add(kinds);
        var add = new Button { Text = "Add", AutoSize = true, AccessibleName = "Add the verb" };
        layout.Controls.Add(add);
        var said = new Label { AutoSize = true, MaximumSize = new Size(ContentWidth, 0), Margin = new Padding(0, 6, 0, 0) };
        layout.Controls.Add(said);
        var done = new Button { Text = "Close", AutoSize = true, DialogResult = DialogResult.Cancel, Anchor = AnchorStyles.Right, Margin = new Padding(3, 8, 0, 0) };
        layout.Controls.Add(done);
        show.Controls.Add(layout);
        show.AcceptButton = add;
        show.CancelButton = done;

        void Fill() {
            list.BeginUpdate();
            try {
                list.Items.Clear();
                foreach (var verb in PanelVerbs.List(stateDir)) {
                    var item = new ListViewItem(verb.Verb) { Name = verb.Verb };
                    item.SubItems.Add(verb.Args.Count == 0 ? "none" : string.Join(", ", verb.Args));
                    item.SubItems.Add(verb.Label);
                    list.Items.Add(item);
                }
            } finally { list.EndUpdate(); }
            drop.Enabled = false;
        }
        list.SelectedIndexChanged += (_, _) => drop.Enabled = list.SelectedItems.Count == 1;
        add.Click += (_, _) => {
            var verb = name.Text.Trim();
            var args = choices.Where(choice => choice.SelectedIndex > 0).Select(choice => (string)choice.SelectedItem!).ToList();
            try {
                if (PanelVerbs.Add(stateDir, verb, args) is { } refused) {
                    said.Text = refused;
                    name.Focus();
                    return;
                }
            } catch (Exception e) when (e is IOException or UnauthorizedAccessException) {
                said.Text = "Not added: " + e.Message;
                return;
            }
            var shown = verb + (args.Count > 0 ? " (" + string.Join(", ", args) + ")" : "");
            said.Text = "Phones with the operator page may run " + shown + ".";
            hostLine("Phone panel: operator phones may run the verb " + shown + ".");
            name.Text = "";
            foreach (var choice in choices) choice.SelectedIndex = 0;
            Fill();
            name.Focus();
        };
        drop.Click += (_, _) => {
            if (list.SelectedItems.Count != 1) return;
            var verb = list.SelectedItems[0].Name;
            try {
                var removed = PanelVerbs.Remove(stateDir, verb);
                said.Text = removed ? verb + " is off the phone's list." : verb + " was already removed.";
                if (removed) hostLine("Phone panel: operator phones may no longer run the verb " + verb + ".");
            } catch (Exception e) when (e is IOException or UnauthorizedAccessException) {
                said.Text = "Not removed: " + e.Message;
            }
            Fill();
            list.Focus();
        };
        list.KeyDown += (_, e) => { if (e.KeyCode == Keys.Delete && drop.Enabled) { e.Handled = true; drop.PerformClick(); } };
        show.Shown += (_, _) => { Fill(); name.Select(); };
        LauncherSkin.Show(show, this);
    }

    private void Copy(string text, string what) {
        if (text.Length == 0) return;
        try {
            Clipboard.SetText(text);
            result.Text = what + " is on the clipboard.";
        } catch (System.Runtime.InteropServices.ExternalException e) {
            result.Text = "Could not copy: " + e.Message;
        }
    }

    // Opens a pairing code and shows it with what to do on the phone. Closing the window does not cancel the code.
    private void Pair() {
        PanelPairing pairing;
        try {
            Cursor = Cursors.WaitCursor;
            pairing = panel.Pair();
        } catch (Exception e) when (e is IOException or UnauthorizedAccessException or InvalidDataException or System.Text.Json.JsonException
                or System.Security.Cryptography.CryptographicException) {
            result.Text = "No pairing code: " + e.Message;
            return;
        } finally { Cursor = Cursors.Default; }
        var until = DateTime.Now + PanelDevices.CodeLifetime;
        result.Text = panel.Running ? "" : "The panel is not running here, so a phone can pair only if it runs elsewhere on this PC.";

        using var show = new Form {
            Text = "Pair a phone", StartPosition = FormStartPosition.CenterParent, AutoScaleMode = AutoScaleMode.Dpi, Font = Font,
            FormBorderStyle = FormBorderStyle.FixedDialog, MinimizeBox = false, MaximizeBox = false, AutoSize = true, AutoSizeMode = AutoSizeMode.GrowAndShrink
        };
        var layout = new TableLayoutPanel { AutoSize = true, ColumnCount = 3, Padding = new Padding(12) };
        void Whole(Control control) { layout.Controls.Add(control); layout.SetColumnSpan(control, 3); }
        Whole(new Label {
            Text = pairing.Code[..4] + " " + pairing.Code[4..], AutoSize = true, Font = new Font("Segoe UI Semibold", 26f), Margin = new Padding(0),
            AccessibleName = "Pairing code " + string.Join(" ", pairing.Code.ToCharArray())
        });
        Whole(Note($"Good for 5 minutes (until {until:t}) and {PanelDevices.MaxTries} tries. The phone must be on the home Wi-Fi.", new Padding(0, 0, 0, 8)));
        var certificate = pairing.NewCertificate
            ? "A new certificate was made just now, so every phone installs it again, also phones paired before."
            : "First time only: a phone that already has the certificate goes to step 3.";
        Whole(Note(
            "1. On the phone, open the certificate address and install the certificate as a trusted certificate authority (CA). " + certificate + Environment.NewLine +
            "     iPhone: Settings > Profile Downloaded > Install, then Settings > General > About > Certificate Trust Settings and turn it on." + Environment.NewLine +
            "     Android: Settings > Security > Encryption & credentials > Install a certificate > CA certificate." + Environment.NewLine +
            "2. Check that the certificate's SHA-256 fingerprint is the one below." + Environment.NewLine +
            "3. Open the panel address, enter the code and a name for the phone, and bookmark the page.", new Padding(0, 0, 0, 8)));
        var copied = new Label { AutoSize = true, MaximumSize = new Size(ContentWidth, 0), Margin = new Padding(0, 6, 0, 0) };
        void Address(string caption, string value) {
            layout.Controls.Add(new Label { Text = caption, AutoSize = true, Anchor = AnchorStyles.Left, Margin = new Padding(0, 3, 6, 3) });
            layout.Controls.Add(new TextBox { ReadOnly = true, Text = value, Width = 300, Anchor = AnchorStyles.Left, AccessibleName = caption });
            var copy = new Button { Text = "Copy", AutoSize = true, Anchor = AnchorStyles.Left, AccessibleName = "Copy the " + caption.ToLowerInvariant() };
            copy.Click += (_, _) => {
                try {
                    Clipboard.SetText(value);
                    copied.Text = "The " + caption.ToLowerInvariant() + " is on the clipboard.";
                } catch (System.Runtime.InteropServices.ExternalException e) {
                    copied.Text = "Could not copy: " + e.Message;
                }
            };
            layout.Controls.Add(copy);
        }
        Address("Certificate address", pairing.CertificateAddress);
        Address("Panel address", pairing.Origin);
        Whole(new Label { Text = "Certificate fingerprint (SHA-256)", AutoSize = true, Margin = new Padding(0, 8, 0, 0) });
        Whole(new TextBox {
            ReadOnly = true, Text = pairing.Fingerprint, Width = ContentWidth, Font = new Font(FontFamily.GenericMonospace, 9f),
            Margin = new Padding(0, 3, 0, 3), AccessibleName = "Certificate fingerprint (SHA-256)"
        });
        Whole(copied);
        var done = new Button { Text = "Close", AutoSize = true, DialogResult = DialogResult.Cancel, Anchor = AnchorStyles.Right, Margin = new Padding(3, 8, 0, 0) };
        Whole(done);
        show.Controls.Add(layout);
        show.AcceptButton = show.CancelButton = done;
        show.Shown += (_, _) => done.Select();
        LauncherSkin.Show(show, this);
        // The phone has usually paired by now.
        ShowState();
        ShowPhones();
    }
}
