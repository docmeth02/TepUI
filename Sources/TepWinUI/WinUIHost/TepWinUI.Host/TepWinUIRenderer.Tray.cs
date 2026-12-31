using TepWinUI.Core;

namespace TepWinUI.Host;

/// <summary>Each <c>MenuBarExtra</c> as an icon in the taskbar's notification area.</summary>
public sealed partial class TepWinUIRenderer
{
    // Every window of the app has the app's extras, and one of them shows them.
    private static readonly List<TepWinUIRenderer> s_withExtras = new();

    // By title: a widget of the core stands for the extra after it once one is gone.
    private readonly Dictionary<string, TepTrayIcon> _tray = new();

    private void SyncTray()
    {
        var extras = _store.Nodes.Values.Where(n => n.CommandMenuRole == "extra").ToList();
        if (extras.Count == 0 && _tray.Count == 0 && !s_withExtras.Contains(this)) return;
        if (extras.Count == 0) s_withExtras.Remove(this);
        else if (!s_withExtras.Contains(this)) s_withExtras.Add(this);
        foreach (var gone in _tray.Keys.Except(extras.Select(e => e.Title ?? string.Empty)).ToList())
        {
            _tray.Remove(gone, out var icon);
            icon!.Dispose();
        }
        foreach (var extra in extras)
        {
            var (handle, title) = (extra.Handle, extra.Title ?? string.Empty);
            if (!_tray.TryGetValue(title, out var icon))
            {
                if (TepTrayIcon.Shown.Any(i => i.Title == title)) continue; // another window's
                _tray[title] = icon = new TepTrayIcon();
            }
            icon.Rows = () => TrayRows(handle);
            icon.Clicked = extra.ExtraOpensWindow ? () => TrayRows(handle).FirstOrDefault(r => r.Choose is not null)?.Choose!() : null;
            icon.Show(title, extra.ExtraGlyph);
        }
    }

    /// <summary>As the window closes. Another window of the app takes them over.</summary>
    internal void RemoveTray()
    {
        s_withExtras.Remove(this);
        if (_tray.Count == 0) return;
        foreach (var icon in _tray.Values) icon.Dispose();
        _tray.Clear();
        s_withExtras.FirstOrDefault()?.SyncTray();
    }

    private List<TepTrayIcon.Row> TrayRows(ulong menu, int depth = 0)
    {
        var rows = new List<TepTrayIcon.Row>();
        if (depth > 16 || !_store.Nodes.TryGetValue(menu, out var parent)) return rows;
        // A line only between other rows.
        void Line()
        {
            if (rows.Count > 0 && !rows[^1].IsLine) rows.Add(new(string.Empty, IsLine: true));
        }
        var endsSection = false;
        foreach (var handle in MenuParts(parent).Items)
        {
            if (!_store.Nodes.TryGetValue(handle, out var node)) continue;
            var h = handle;
            var title = MenuItemTitle(node);
            if (title.Length == 0) title = node.AutomationName ?? string.Empty;
            if (endsSection || node.Kind == "section") Line();
            endsSection = false;
            switch (node.Kind)
            {
                case "button" or "navigationLink" or "link":
                    rows.Add(new(title, !node.IsDisabled, Choose: () => _events.SendClick(h)));
                    break;
                case "toggle":
                    rows.Add(new(title, !node.IsDisabled, node.IsOn, Choose: () => _events.SendBoolChanged(h, !node.IsOn)));
                    break;
                case "picker":
                    var choices = (node.Options ?? Array.Empty<string>()).Select((option, i) => new TepTrayIcon.Row(
                        option, !node.IsDisabled, i == node.SelectedIndex, IsChoice: true, Choose: () => _events.SendSelectionChanged(h, i))).ToList();
                    if (node.PickerStyle == "inline" || string.IsNullOrEmpty(node.Title)) rows.AddRange(choices);
                    else rows.Add(new(node.Title, !node.IsDisabled, Rows: choices));
                    break;
                case "divider":
                    Line();
                    break;
                case "menu":
                    var label = MenuParts(node).Label is { } l && _store.Nodes.TryGetValue(l, out var found) ? found : null;
                    rows.Add(new(label is null ? title : label.Text ?? MenuItemTitle(label), !node.IsDisabled, Rows: TrayRows(h, depth + 1)));
                    break;
                case "text":
                    rows.Add(new(node.Text ?? string.Empty, IsEnabled: false));
                    break;
                case "section":
                    if (!string.IsNullOrEmpty(node.Title)) rows.Add(new(node.Title, IsEnabled: false));
                    rows.AddRange(TrayRows(h, depth + 1));
                    endsSection = true;
                    break;
                default:
                    rows.AddRange(TrayRows(h, depth + 1)); // stacks, groups
                    break;
            }
        }
        if (rows.Count > 0 && rows[^1].IsLine) rows.RemoveAt(rows.Count - 1);
        return rows;
    }
}
