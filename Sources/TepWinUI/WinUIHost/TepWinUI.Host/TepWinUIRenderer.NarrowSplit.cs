using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Media;
using TepWinUI.Core;

namespace TepWinUI.Host;

// In a narrow window a NavigationSplitView shows one column, which the app or the last selection says, with a way back.
public sealed partial class TepWinUIRenderer
{
    /// <summary>Less than this, as for the size class.</summary>
    private const double NarrowBelowWidth = 600;

    /// <summary>The split views in a narrow window, with the column that each shows: "sidebar", "content" or "detail".</summary>
    private readonly Dictionary<NavigationView, string> _narrowSplits = new();

    private static string? NarrowColumn(NavigationView nav, TepWinUIWidgetNode node)
    {
        if (nav.XamlRoot is not { Size.Width: > 0 and < NarrowBelowWidth } || node.SplitColumns?.Split('+') is not { Length: > 1 } roles) return null;
        var role = roles[Math.Clamp(node.CompactColumn ?? 0, 0, roles.Length - 1)];
        return role == "content" && node.ContentColumnWidth == 0 ? "detail" : role;
    }

    /// <summary>Whether another column shows than before.</summary>
    private bool SyncNarrowSplit(NavigationView nav, TepWinUIWidgetNode node)
    {
        var column = NarrowColumn(nav, node);
        if (column == _narrowSplits.GetValueOrDefault(nav)) return false;
        // The pane's own state is noted while it is still beside the detail.
        if (nav.PaneDisplayMode == NavigationViewPaneDisplayMode.Left && nav.IsPaneToggleButtonVisible) _foldedPanes[nav] = !nav.IsPaneOpen;
        if (column is null) _narrowSplits.Remove(nav);
        else _narrowSplits[nav] = column;
        if (node.SplitColumns is { } columns) SetSplitColumns(nav, node, columns, node.SafeChildren);
        return true;
    }

    /// <summary>The sidebar is the pane over the whole width; for another column the pane is closed.</summary>
    private bool ApplyNarrowPane(NavigationView nav)
    {
        var column = _narrowSplits.GetValueOrDefault(nav);
        // What is beside the sidebar is neither laid out in no width nor reached with Tab.
        if (PartOf(nav, "ContentGrid") is { } beside) beside.Visibility = column == "sidebar" ? Visibility.Collapsed : Visibility.Visible;
        if (column is null) return false;
        nav.IsPaneToggleButtonVisible = false;
        nav.PaneDisplayMode = column == "sidebar" ? NavigationViewPaneDisplayMode.Left : NavigationViewPaneDisplayMode.LeftMinimal;
        if (column == "sidebar") nav.OpenPaneLength = nav.ActualWidth;
        nav.IsPaneOpen = column == "sidebar";
        return true;
    }

    // A column under its title row, for a split view in a narrow window.
    private readonly Dictionary<NavigationView, Grid> _narrowHosts = new();

    // The stacks at whose first page Back leaves the column, with the split view it is in.
    private readonly Dictionary<ulong, ulong> _columnBacks = new();

    private void ShowAlone(NavigationView nav, ulong split, UIElement? column)
    {
        if (!_narrowHosts.TryGetValue(nav, out var host))
        {
            _narrowHosts[nav] = host = new Grid { Padding = new Thickness(0, 8, 0, 0) };
            host.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });
            host.RowDefinitions.Add(new RowDefinition { Height = new GridLength(1, GridUnitType.Star) });
        }
        if (host.Children.Count != 2 || !ReferenceEquals(host.Children[1], column))
        {
            host.Children.Clear();
            // Out of the window the columns' own host no longer says that it is the parent of what is in it.
            if (_splitContentHosts.TryGetValue(nav, out var columns)) while (columns.Children.Count > 2) columns.Children.RemoveAt(2); // the rule and title stay
            host.Children.Add(NavigationHeaderFor(split));
            if (column is not null)
            {
                DetachFromParent(column);
                Grid.SetRow((FrameworkElement)column, 1);
                Grid.SetColumn((FrameworkElement)column, 0);
                Grid.SetRowSpan((FrameworkElement)column, 1);
                host.Children.Add(column);
            }
        }
        if (!ReferenceEquals(nav.Content, host)) nav.Content = host;
    }

    /// <summary>The way back to the column before is in the title row of the stack in the one that shows, or else in one of its own.</summary>
    private void SyncColumnBacks()
    {
        _columnBacks.Clear();
        if (_narrowSplits.Count == 0) return;
        foreach (var node in _store.Nodes.Values)
        {
            if (node.Kind != "navigationSplitView" || node.CompactColumn is not > 0 ||
                !TryGetContentElement(node.Handle, out var element) || element is not NavigationView nav ||
                !_narrowSplits.TryGetValue(nav, out var column)) continue;
            var shown = column == "content" ? SplitColumn(node, "content", -1) : DetailColumnOf(node);
            _columnBacks[(shown is { } root ? StackIn(root, 0) : null) ?? node.Handle] = node.Handle;
        }
    }

    private ulong? StackIn(ulong handle, int depth)
    {
        if (depth > 32 || !_store.Nodes.TryGetValue(handle, out var node) || node.Opacity <= 0) return null;
        if (node.Kind == "navigationStack") return handle;
        if (node.Kind is "navigationSplitView" or "tabView" or "list" or "table") return null;
        foreach (var child in node.SafeChildren) if (StackIn(child, depth + 1) is { } found) return found;
        return null;
    }

    private static FrameworkElement? PartOf(DependencyObject view, string name, int depth = 0)
    {
        for (var i = 0; depth < 12 && i < VisualTreeHelper.GetChildrenCount(view); i++)
        {
            var child = VisualTreeHelper.GetChild(view, i);
            if (child is FrameworkElement { Name: var own } part && own == name) return part;
            if (PartOf(child, name, depth + 1) is { } found) return found;
        }
        return null;
    }
}
