using System.Drawing;
using System.Windows.Forms;

namespace Civ13.Launcher.Gui;

// Hides the native Win32 horizontal tab strip so navigation lives in NavRail while
// keeping TabControl's TabPages, SelectedTab and DrawMode contracts intact.
internal sealed class DeckTabControl : TabControl {
    private const int TcmAdjustRect = 0x1328;

    public DeckTabControl() {
        Dock = DockStyle.Fill;
        Appearance = TabAppearance.FlatButtons;
        ItemSize = new Size(0, 1);
        SizeMode = TabSizeMode.Fixed;
        Multiline = true;
        Margin = System.Windows.Forms.Padding.Empty;
        Padding = Point.Empty;
    }

    protected override void WndProc(ref Message m) {
        if (m.Msg == TcmAdjustRect && !DesignMode && m.LParam != IntPtr.Zero && m.WParam == IntPtr.Zero) {
            // Leave m.LParam untouched so Win32/WinForms keeps the exact caller coordinate space
            // with zero tab header and zero inset border regardless of parent X/Y offset.
            m.Result = (IntPtr)1;
            return;
        }
        base.WndProc(ref m);
    }
}

// A bordered surface container giving pages clear visual hierarchy in both light and dark modes.
internal sealed class CardPanel : Panel {
    public CardPanel() {
        SetStyle(ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer | ControlStyles.ResizeRedraw, true);
        Padding = new Padding(12, 10, 12, 10);
        Margin = new Padding(0, 0, 0, 8);
        BackColor = Color.White;
    }

    protected override void OnPaint(PaintEventArgs e) {
        base.OnPaint(e);
        if (ClientSize.Width < 2 || ClientSize.Height < 2) return;
        using var pen = new Pen(StatusPaint.Line);
        e.Graphics.DrawRectangle(pen, 0, 0, ClientSize.Width - 1, ClientSize.Height - 1);
    }
}

internal static class UiChrome {
    internal const string PrimaryTag = "primary";
    internal const string DangerTag = "danger";

    internal static readonly Color PrimaryLight = Color.FromArgb(29, 78, 216);
    internal static readonly Color PrimaryDark = Color.FromArgb(59, 130, 246);
    internal static readonly Color DangerLight = Color.FromArgb(170, 32, 24);
    internal static readonly Color DangerDark = Color.FromArgb(255, 171, 167);
    internal static readonly Color LightCanvas = Color.FromArgb(244, 246, 249);
    internal static readonly Color LightBorder = Color.FromArgb(222, 226, 232);
    internal static readonly Color HeaderDark = Color.FromArgb(20, 25, 32);
    internal static readonly Color HeaderLight = Color.FromArgb(28, 36, 46);

    internal static Button MakePrimary(Button button) {
        button.Tag = PrimaryTag;
        ApplyButtonRole(button);
        return button;
    }

    internal static Button MakeDanger(Button button) {
        button.Tag = DangerTag;
        ApplyButtonRole(button);
        return button;
    }

    internal static void ApplyButtonRole(Button button) {
        var role = button.Tag as string;
        if (role != PrimaryTag && role != DangerTag) return;
        button.FlatStyle = FlatStyle.Flat;
        button.UseVisualStyleBackColor = false;
        if (role == PrimaryTag) {
            var accent = LauncherSkin.Dark ? PrimaryDark : PrimaryLight;
            button.BackColor = button.Enabled ? accent : (LauncherSkin.Dark ? LauncherSkin.Raised : Color.FromArgb(226, 232, 240));
            button.ForeColor = button.Enabled ? Color.White : StatusPaint.Disabled;
            button.FlatAppearance.BorderSize = 1;
            button.FlatAppearance.BorderColor = button.Enabled ? accent : StatusPaint.ButtonEdge;
            button.Font = new Font(button.Font, FontStyle.Bold);
        } else {
            var danger = LauncherSkin.Dark ? DangerDark : DangerLight;
            button.BackColor = button.Enabled
                ? (LauncherSkin.Dark ? LauncherSkin.Problem : Color.FromArgb(255, 245, 244))
                : (LauncherSkin.Dark ? LauncherSkin.Raised : Color.FromArgb(241, 245, 249));
            button.ForeColor = button.Enabled ? danger : StatusPaint.Disabled;
            button.FlatAppearance.BorderSize = 1;
            button.FlatAppearance.BorderColor = button.Enabled ? danger : StatusPaint.ButtonEdge;
        }
    }

    internal static Control PageHeader(Control owner, string title, string subtitle, params Control[] rightActions) {
        var header = new TableLayoutPanel {
            Dock = DockStyle.Top, AutoSize = true, ColumnCount = 2, RowCount = 1,
            Margin = new Padding(0, 0, 0, 8), Padding = new Padding(0, 0, 0, 8),
            BackColor = Color.Transparent,
        };
        header.ColumnStyles.Add(new ColumnStyle(SizeType.Percent, 100));
        header.ColumnStyles.Add(new ColumnStyle(SizeType.AutoSize));

        var left = new TableLayoutPanel {
            AutoSize = true, Dock = DockStyle.Fill, ColumnCount = 1, RowCount = 2,
            Margin = Padding.Empty, BackColor = Color.Transparent,
        };
        left.ColumnStyles.Add(new ColumnStyle(SizeType.Percent, 100));
        var titleLabel = new Label {
            Text = title, AutoSize = true, Margin = new Padding(0, 0, 0, 1),
            Font = new Font(owner.Font.FontFamily, 13.5f, FontStyle.Bold),
            BackColor = Color.Transparent,
        };
        var subLabel = new Label {
            Text = subtitle, AutoSize = true, Margin = Padding.Empty,
            Font = new Font(owner.Font.FontFamily, 9f),
            ForeColor = StatusPaint.Muted,
            BackColor = Color.Transparent,
        };
        left.Controls.Add(titleLabel, 0, 0);
        left.Controls.Add(subLabel, 0, 1);
        header.Controls.Add(left, 0, 0);

        if (rightActions.Length > 0) {
            var actions = new FlowLayoutPanel {
                AutoSize = true, WrapContents = false, Anchor = AnchorStyles.Right | AnchorStyles.Top,
                Margin = new Padding(8, 2, 0, 0), BackColor = Color.Transparent,
            };
            foreach (var action in rightActions) actions.Controls.Add(action);
            header.Controls.Add(actions, 1, 0);
        }

        header.Paint += (_, e) => {
            using var pen = new Pen(StatusPaint.Line);
            e.Graphics.DrawLine(pen, 0, header.ClientSize.Height - 1, header.ClientSize.Width, header.ClientSize.Height - 1);
        };
        return header;
    }

    internal static Label SectionLabel(Control owner, string text) => new() {
        Text = text.ToUpperInvariant(),
        AutoSize = true,
        UseMnemonic = false,
        Font = new Font(owner.Font.FontFamily, 7.75f, FontStyle.Bold),
        ForeColor = StatusPaint.Muted,
        Margin = new Padding(0, 10, 0, 4),
        BackColor = Color.Transparent,
    };

    internal static TableLayoutPanel MakePairGrid() {
        var grid = new TableLayoutPanel {
            AutoSize = true, Dock = DockStyle.Top, ColumnCount = 2,
            Margin = Padding.Empty, BackColor = Color.Transparent,
        };
        grid.ColumnStyles.Add(new ColumnStyle(SizeType.Percent, 50));
        grid.ColumnStyles.Add(new ColumnStyle(SizeType.Percent, 50));
        return grid;
    }
}
