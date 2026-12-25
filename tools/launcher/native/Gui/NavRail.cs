using System.Drawing;
using System.Drawing.Drawing2D;
using System.Windows.Forms;

namespace Civ13.Launcher.Gui;

// Grouped left navigation rail with live status dots, accent selection indicator and keyboard support.
internal sealed class NavRail : Control {
    private sealed record NavEntry(string Section, TabPage Page);

    private readonly List<NavEntry> entries = [];
    private readonly Dictionary<TabPage, Tone> statuses = [];
    private readonly List<(Rectangle Bounds, TabPage Page)> hitBoxes = [];
    private TabPage? selected;
    private TabPage? hovered;
    private Font? sectionFont, itemFont, activeFont;

    internal event Action<TabPage>? SelectedChanged;

    public NavRail() {
        SetStyle(ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer | ControlStyles.UserPaint | ControlStyles.ResizeRedraw | ControlStyles.Selectable, true);
        Dock = DockStyle.Left;
        TabStop = true;
        AccessibleName = "Navigation";
        AccessibleRole = AccessibleRole.PageTabList;
        Width = LogicalToDeviceUnits(212);
    }

    internal void SetPages(IEnumerable<(string Section, TabPage Page)> pages) {
        entries.Clear();
        entries.AddRange(pages.Select(p => new NavEntry(p.Section, p.Page)));
        Invalidate();
    }

    internal void SyncSelection(TabPage? page) {
        if (selected == page) return;
        selected = page;
        Invalidate();
    }

    internal void SetStatus(TabPage? page, Tone? tone) {
        if (page == null) return;
        if (tone == null) {
            if (statuses.Remove(page)) Invalidate();
            return;
        }
        if (statuses.TryGetValue(page, out var existing) && existing == tone.Value) return;
        statuses[page] = tone.Value;
        Invalidate();
    }

    protected override void OnFontChanged(EventArgs e) {
        base.OnFontChanged(e);
        DisposeFonts();
        Invalidate();
    }

    protected override void Dispose(bool disposing) {
        if (disposing) DisposeFonts();
        base.Dispose(disposing);
    }

    private void DisposeFonts() {
        sectionFont?.Dispose(); sectionFont = null;
        itemFont?.Dispose(); itemFont = null;
        activeFont?.Dispose(); activeFont = null;
    }

    private void EnsureFonts() {
        sectionFont ??= new Font(Font.FontFamily, 7.5f, FontStyle.Bold);
        itemFont ??= new Font(Font.FontFamily, 9.5f, FontStyle.Regular);
        activeFont ??= new Font(Font.FontFamily, 9.5f, FontStyle.Bold);
    }

    protected override void OnPaint(PaintEventArgs e) {
        base.OnPaint(e);
        EnsureFonts();
        var g = e.Graphics;
        g.SmoothingMode = SmoothingMode.AntiAlias;

        var dark = LauncherSkin.Dark;
        var bg = dark ? Color.FromArgb(22, 27, 34) : Color.FromArgb(236, 240, 246);
        var hoverBg = dark ? Color.FromArgb(35, 43, 54) : Color.FromArgb(225, 232, 242);
        var selBg = dark ? Color.FromArgb(40, 56, 78) : Color.White;
        var selBar = dark ? UiChrome.PrimaryDark : UiChrome.PrimaryLight;
        var ink = dark ? LauncherSkin.Ink : Color.FromArgb(28, 33, 40);
        var muted = dark ? LauncherSkin.Muted : Color.FromArgb(92, 102, 116);
        var border = StatusPaint.Line;

        using (var bgBrush = new SolidBrush(bg)) g.FillRectangle(bgBrush, ClientRectangle);
        using (var linePen = new Pen(border)) g.DrawLine(linePen, ClientSize.Width - 1, 0, ClientSize.Width - 1, ClientSize.Height);

        hitBoxes.Clear();
        var padX = LogicalToDeviceUnits(12);
        var rowH = LogicalToDeviceUnits(34);
        var sectionH = LogicalToDeviceUnits(24);
        var topPad = LogicalToDeviceUnits(8);
        var dotSize = LogicalToDeviceUnits(8);
        var barW = LogicalToDeviceUnits(3);
        var y = topPad;
        string? lastSection = null;

        foreach (var entry in entries) {
            if (entry.Section != lastSection) {
                if (lastSection != null) y += LogicalToDeviceUnits(8);
                var sRect = new Rectangle(padX, y, ClientSize.Width - padX * 2, sectionH);
                TextRenderer.DrawText(g, entry.Section.ToUpperInvariant(), sectionFont!, sRect, muted,
                    TextFormatFlags.Left | TextFormatFlags.VerticalCenter | TextFormatFlags.NoPrefix | TextFormatFlags.EndEllipsis);
                y += sectionH;
                lastSection = entry.Section;
            }

            var isSel = entry.Page == selected;
            var isHov = entry.Page == hovered && !isSel;
            var itemRect = new Rectangle(LogicalToDeviceUnits(6), y, ClientSize.Width - LogicalToDeviceUnits(13), rowH);
            hitBoxes.Add((itemRect, entry.Page));

            if (isSel || isHov) {
                using var path = StatusPaint.Rounded(itemRect, LogicalToDeviceUnits(5));
                using var fill = new SolidBrush(isSel ? selBg : hoverBg);
                g.FillPath(fill, path);
                if (isSel && !dark) {
                    using var rim = new Pen(border);
                    g.DrawPath(rim, path);
                }
            }
            if (isSel) {
                using var bar = new SolidBrush(selBar);
                g.FillRectangle(bar, itemRect.X, itemRect.Y + LogicalToDeviceUnits(6), barW, itemRect.Height - LogicalToDeviceUnits(12));
            }

            var hasDot = statuses.TryGetValue(entry.Page, out var tone);
            var textLeft = itemRect.X + LogicalToDeviceUnits(12);
            var textRight = itemRect.Right - LogicalToDeviceUnits(hasDot ? 22 : 10);
            var tRect = new Rectangle(textLeft, itemRect.Y, Math.Max(0, textRight - textLeft), itemRect.Height);
            TextRenderer.DrawText(g, entry.Page.Text, isSel ? activeFont! : itemFont!, tRect, isSel ? (dark ? Color.White : Color.FromArgb(15, 23, 42)) : ink,
                TextFormatFlags.Left | TextFormatFlags.VerticalCenter | TextFormatFlags.EndEllipsis | TextFormatFlags.NoPrefix);

            if (hasDot) {
                var dx = itemRect.Right - LogicalToDeviceUnits(14);
                var dy = itemRect.Y + (itemRect.Height - dotSize) / 2;
                using var dotBrush = new SolidBrush(StatusPaint.Fore(tone));
                g.FillEllipse(dotBrush, dx, dy, dotSize, dotSize);
            }

            y += rowH + LogicalToDeviceUnits(2);
        }

        if (Focused) {
            var active = hitBoxes.FirstOrDefault(h => h.Page == selected);
            if (active.Page != null) {
                var focusRect = Rectangle.Inflate(active.Bounds, -1, -1);
                ControlPaint.DrawFocusRectangle(g, focusRect, ink, selBg);
            }
        }
    }

    protected override void OnMouseMove(MouseEventArgs e) {
        base.OnMouseMove(e);
        var hit = hitBoxes.FirstOrDefault(h => h.Bounds.Contains(e.Location)).Page;
        if (hit != hovered) {
            hovered = hit;
            Cursor = hit != null ? Cursors.Hand : Cursors.Default;
            Invalidate();
        }
    }

    protected override void OnMouseLeave(EventArgs e) {
        base.OnMouseLeave(e);
        if (hovered != null) {
            hovered = null;
            Cursor = Cursors.Default;
            Invalidate();
        }
    }

    protected override void OnMouseClick(MouseEventArgs e) {
        base.OnMouseClick(e);
        if (e.Button != MouseButtons.Left) return;
        var hit = hitBoxes.FirstOrDefault(h => h.Bounds.Contains(e.Location)).Page;
        if (hit != null) {
            Focus();
            Select(hit);
        }
    }

    protected override bool IsInputKey(Keys keyData) =>
        keyData is Keys.Up or Keys.Down or Keys.Home or Keys.End or Keys.Enter or Keys.Space || base.IsInputKey(keyData);

    protected override void OnKeyDown(KeyEventArgs e) {
        base.OnKeyDown(e);
        if (entries.Count == 0) return;
        var idx = entries.FindIndex(x => x.Page == selected);
        if (e.KeyCode == Keys.Down) { Select(entries[Math.Min(entries.Count - 1, idx + 1)].Page); e.Handled = true; }
        else if (e.KeyCode == Keys.Up) { Select(entries[Math.Max(0, idx - 1)].Page); e.Handled = true; }
        else if (e.KeyCode == Keys.Home) { Select(entries[0].Page); e.Handled = true; }
        else if (e.KeyCode == Keys.End) { Select(entries[^1].Page); e.Handled = true; }
    }

    private void Select(TabPage page) {
        if (selected == page) return;
        selected = page;
        Invalidate();
        SelectedChanged?.Invoke(page);
    }
}
