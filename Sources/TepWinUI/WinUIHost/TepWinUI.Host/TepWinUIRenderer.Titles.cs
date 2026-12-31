using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using TepWinUI.Core;

namespace TepWinUI.Host;

/// <summary>
/// What goes with the title of a page: <c>.toolbarTitleMenu</c>, <c>.toolbarTitleAlignment</c>, <c>.navigationSubtitle</c>,
/// <c>.toolbarBackground</c> and <c>.navigationBarBackButtonHidden</c>.
/// </summary>
public sealed partial class TepWinUIRenderer
{
    private sealed record TitleParts(ulong? Menu, bool IsCentered, string? Subtitle = null, string? Bar = null, bool HidesBack = false, string? BarScheme = null, string? BarText = null);

    private static readonly TitleParts PlainTitle = new(null, false);

    // By the stack or split view that shows the title. Empty in an app that uses neither.
    private readonly Dictionary<ulong, TitleParts> _titleParts = new();
    // The menus that are beside a title, and the toolbars they are from.
    private readonly Dictionary<ulong, ulong> _titleMenus = new();
    // Headers of split views with two columns, for titles that are more than a text.
    private readonly Dictionary<NavigationView, TepTitleRow> _splitTitleRows = new();

    /// <summary>
    /// Runs once per batch, before toolbars share their items: a menu beside a title isn't one of
    /// them. Without a title it stays in the row, so it can still be opened.
    /// </summary>
    private void SyncTitleParts()
    {
        _titleParts.Clear();
        var menus = new Dictionary<ulong, ulong>();
        if (_store.Nodes.Values.Any(n => n.TitleAlignment is not null || n.ToolbarPlacement == "titleMenu" ||
            n.NavigationSubtitle is not null || n.BarBackgroundHex is not null || n.BarForegroundHex is not null || n.HidesBackButton is not null))
        {
            foreach (var node in _store.Nodes.Values)
            {
                ulong? page = node.Kind switch
                {
                    "navigationStack" => node.SafeChildren.Where(c => FindNavigationTitle(c, 0) is not null).Cast<ulong?>().FirstOrDefault(),
                    "navigationSplitView" => DetailColumnOf(node) is { } detail && FindNavigationTitle(detail, 1) is not null ? detail : null,
                    _ => null,
                };
                // A page without a title can still color its bar, or hide the way back.
                var hasTitle = page is not null;
                page ??= node.Kind switch
                {
                    "navigationStack" => node.SafeChildren.Cast<ulong?>().FirstOrDefault(),
                    "navigationSplitView" => DetailColumnOf(node),
                    _ => null,
                };
                if (page is not { } root) continue;
                string? alignment = null;
                (ulong Menu, ulong Toolbar)? menu = null;
                FindTitleParts(root, node.Kind == "navigationStack" ? 0 : 1, ref alignment, ref menu);
                if (!hasTitle) menu = null;
                if (menu is { } found) menus[found.Menu] = found.Toolbar;
                _titleParts[node.Handle] = new TitleParts(menu?.Menu, alignment == "center",
                    FirstInPage(root, n => string.IsNullOrEmpty(n.NavigationSubtitle) ? null : n.NavigationSubtitle),
                    FirstInPage(root, n => n.BarBackgroundHex),
                    FirstInPage(root, n => n.HidesBackButton?.ToString()) == bool.TrueString,
                    FirstInPage(root, n => n.BarColorScheme),
                    FirstInPage(root, n => n.BarForegroundHex));
            }
        }

        var given = _titleMenus.Where(m => !menus.ContainsKey(m.Key)).ToList();
        var taken = menus.Where(m => !_titleMenus.ContainsKey(m.Key)).ToList();
        foreach (var (menu, _) in given) _titleMenus.Remove(menu);
        foreach (var (menu, toolbar) in taken) _titleMenus[menu] = toolbar;
        foreach (var (menu, toolbar) in given)
        {
            if (!_elements.TryGetValue(menu, out var element)) continue;
            foreach (var row in TitleRows()) if (ReferenceEquals(row.Menu, element)) row.SetMenu(null);
            SetPlainMenu(menu, false);
            if (_store.Nodes.TryGetValue(toolbar, out var node) && ToolbarHostOf(toolbar) is { } host) SetToolbarChildren(host, node.SafeChildren);
        }
        foreach (var (menu, toolbar) in taken)
        {
            if (!_elements.TryGetValue(menu, out var element) || ToolbarHostOf(toolbar) is not { } host) continue;
            TakeBack(element);
            TakeFromRow(host, element);
            HideEmptyToolbarBar(host);
        }
    }

    private void FindTitleParts(ulong handle, int depth, ref string? alignment, ref (ulong Menu, ulong Toolbar)? menu)
    {
        if (depth > 32 || !_store.Nodes.TryGetValue(handle, out var node) || node.Opacity <= 0) return;
        alignment ??= node.TitleAlignment;
        if (node.Kind is "navigationSplitView" or "tabView" or "list" or "table" or "menu" || depth > 0 && node.Kind == "navigationStack") return;
        foreach (var child in IsPresentationKind(node.Kind) ? node.SafeChildren.Take(1) : node.SafeChildren)
        {
            if (node.Kind == "toolbar" && _store.Nodes.TryGetValue(child, out var item) && item.ToolbarPlacement is { } placement)
            {
                if (placement == "titleMenu") menu ??= (child, handle);
                continue;
            }
            FindTitleParts(child, depth + 1, ref alignment, ref menu);
        }
    }

    /// <summary>What the outermost view of a page says that says it: not one in a page or presentation of its own.</summary>
    private string? FirstInPage(ulong handle, Func<TepWinUIWidgetNode, string?> says, int depth = 0)
    {
        if (depth > 32 || !_store.Nodes.TryGetValue(handle, out var node) || node.Opacity <= 0) return null;
        if (says(node) is { } said) return said;
        if (node.Kind is "navigationSplitView" or "navigationStack" or "tabView" or "list" or "table" or "menu") return null;
        foreach (var child in IsPresentationKind(node.Kind) ? node.SafeChildren.Take(1) : node.SafeChildren)
        {
            if (FirstInPage(child, says, depth + 1) is { } found) return found;
        }
        return null;
    }

    /// <summary>
    /// The room around a page's title, and its color: a colored row goes from edge to edge, so the room is inside it.
    /// </summary>
    private static void SetHeaderRoom(NavigationHeader header, double top)
    {
        var bar = BrushFrom(header.Bar);
        header.Row.Background = bar;
        header.Row.Margin = bar is null ? new Thickness(16, top, 16, 8) : new Thickness(0, 0, 0, 8);
        header.Row.Padding = bar is null ? new Thickness(0) : new Thickness(16, Math.Max(top, 8), 16, 8);
    }

    private static readonly string[] BackForegroundKeys = { "ButtonForeground", "ButtonForegroundPointerOver", "ButtonForegroundPressed" };

    /// <summary>
    /// <c>.toolbarColorScheme</c> is the theme of a title's row, but only of one with a color: on the window's own, light text
    /// could be on a light bar. <c>.toolbarForegroundStyle</c> is a color for its texts and the way back.
    /// </summary>
    private static void SetHeaderText(NavigationHeader header, TitleParts parts)
    {
        var theme = parts is { Bar: not null, BarScheme: { } scheme } ? scheme == "dark" ? ElementTheme.Dark : ElementTheme.Light : ElementTheme.Default;
        if (header.Row.RequestedTheme != theme) header.Row.RequestedTheme = theme;
        if (header.Text == parts.BarText) return;
        header.Text = parts.BarText;
        header.Title.Color = BrushFrom(parts.BarText);
        foreach (var key in BackForegroundKeys)
        {
            if (BrushFrom(parts.BarText) is { } color) header.Back.Resources[key] = color;
            else header.Back.Resources.Remove(key);
        }
        SetOptional(header.Back, Control.ForegroundProperty, BrushFrom(parts.BarText));
    }

    // Tab views whose bar the shown page hides.
    private readonly HashSet<NavigationView> _hiddenTabBars = new();

    /// <summary><c>.toolbar(.hidden, for: .tabBar)</c> on the shown page hides the tabs above it. A sidebar of tabs stays.</summary>
    private void SyncTabBars()
    {
        if (_hiddenTabBars.Count == 0 && !_store.Nodes.Values.Any(n => n.HidesTabBar)) return;
        _hiddenTabBars.Clear();
        foreach (var node in _store.Nodes.Values)
        {
            if (node.Kind != "tabView" || !TryGetContentElement(node.Handle, out var element) || element is not NavigationView nav) continue;
            if (node.SafeChildren.Count > 0 && HidesTabBar(node.SafeChildren[0], 0)) _hiddenTabBars.Add(nav);
            ShowTabBar(nav);
        }
    }

    private void ShowTabBar(NavigationView nav) =>
        nav.IsPaneVisible = nav.PaneDisplayMode != NavigationViewPaneDisplayMode.Top || !_hiddenTabBars.Contains(nav);

    private bool HidesTabBar(ulong handle, int depth)
    {
        if (depth > 64 || !_store.Nodes.TryGetValue(handle, out var node) || node.Opacity <= 0) return false;
        if (node.HidesTabBar) return true;
        if (node.Kind is "tabView" or "menu") return false;
        return (IsPresentationKind(node.Kind) ? node.SafeChildren.Take(1) : node.SafeChildren).Any(c => HidesTabBar(c, depth + 1));
    }

    private bool _hidesBottomBars;

    /// <summary><c>.toolbar(.hidden, for: .bottomBar)</c> on a page hides the items below it.</summary>
    private void SyncBottomBars()
    {
        var hides = _store.Nodes.Values.Any(n => n.HidesBottomBar);
        if (!hides && !_hidesBottomBars) return;
        _hidesBottomBars = hides;
        foreach (var node in _store.Nodes.Values)
        {
            if (node.Kind != "toolbar" || ToolbarHostOf(node.Handle) is not { } host || host.Children[2] is not StackPanel bottom) continue;
            bottom.Visibility = bottom.Children.Count > 0 && !HidesBottomBar(node.Handle, 0) ? Visibility.Visible : Visibility.Collapsed;
        }
    }

    private bool HidesBottomBar(ulong handle, int depth)
    {
        if (depth > 64 || !_store.Nodes.TryGetValue(handle, out var node) || node.Opacity <= 0) return false;
        if (node.HidesBottomBar) return true;
        if (node.Kind is "navigationStack" or "menu") return false;
        return (IsPresentationKind(node.Kind) ? node.SafeChildren.Take(1) : node.SafeChildren).Any(c => HidesBottomBar(c, depth + 1));
    }

    /// <summary>The title of the page that the window shows changed; null if the page has none.</summary>
    public event Action<string?>? PageTitleChanged;
    private string? _pageTitle;

    private void SyncPageTitle()
    {
        var title = _store.RootHandle is { } root ? FindPageTitle(root, 0) : null;
        if (title == _pageTitle) return;
        _pageTitle = title;
        PageTitleChanged?.Invoke(title);
    }

    /// <summary>
    /// The <c>.navigationTitle</c> of what is shown, for the window: unlike the title that heads a page, also one inside
    /// a nested stack, split view (its detail) or tab view (its selected tab). What covers the page doesn't count.
    /// </summary>
    private string? FindPageTitle(ulong handle, int depth)
    {
        if (depth > 64 || !_store.Nodes.TryGetValue(handle, out var node) || node.Opacity <= 0) return null;
        if (!string.IsNullOrEmpty(node.NavigationTitle)) return node.NavigationTitle;
        if (node.Kind == "navigationSplitView")
        {
            foreach (var column in new[] { DetailColumnOf(node), SplitColumn(node, "content", -1) })
            {
                if (column is { } shown && FindPageTitle(shown, depth + 1) is { } title) return title;
            }
            return null;
        }
        // The first child is what a presentation is over, and the page of the selected tab.
        var isFirstOnly = node.Kind is "tabView" or "contextMenu" || PresentationKinds.Contains(node.Kind);
        foreach (var child in isFirstOnly ? node.SafeChildren.Take(1) : node.SafeChildren)
        {
            if (FindPageTitle(child, depth + 1) is { } title) return title;
        }
        return null;
    }

    private static ulong? SplitColumn(TepWinUIWidgetNode split, string role, int fallback)
    {
        // By role when the split names its columns.
        var index = split.SplitColumns is { } roles ? Array.IndexOf(roles.Split('+'), role) : fallback;
        return index >= 0 && index < split.SafeChildren.Count ? split.SafeChildren[index] : null;
    }

    private static ulong? DetailColumnOf(TepWinUIWidgetNode split) =>
        SplitColumn(split, "detail", 1) is { } detail && detail != SplitColumn(split, "sidebar", 0) ? detail : null;

    private IEnumerable<TepTitleRow> TitleRows() =>
        _navigationHeaders.Values.Select(h => h.Title).Concat(_splitTitleRows.Values).Concat(_splitDetailTitles.Values).Concat(_splitBarTitles.Values.Select(t => t.Title));

    /// <summary>Gives a title its menu and its place.</summary>
    private void ApplyTitleParts(TepTitleRow row, TitleParts parts)
    {
        var menu = parts.Menu is { } handle ? _elements.GetValueOrDefault(handle) : null;
        if (menu is not null && !ReferenceEquals(row.Menu, menu))
        {
            foreach (var other in TitleRows()) if (ReferenceEquals(other.Menu, menu)) other.SetMenu(null);
        }
        row.SetMenu(menu);
        row.SetSubtitle(parts.Subtitle);
        if (menu is not null) SetPlainMenu(parts.Menu!.Value, true);
        row.HorizontalAlignment = parts.IsCentered ? HorizontalAlignment.Center : HorizontalAlignment.Left;
    }

    /// <summary>Only an arrow beside the title. Under the mouse it has the background of any button.</summary>
    private void SetPlainMenu(ulong item, bool isPlain)
    {
        while (_store.Nodes.TryGetValue(item, out var node) && node.Kind != "menu" && node.SafeChildren.Count == 1) item = node.SafeChildren[0];
        if (!TryGetContentElement(item, out var element) || element is not DropDownButton button) return;
        if (!isPlain)
        {
            button.ClearValue(Control.BackgroundProperty);
            button.ClearValue(Control.BorderBrushProperty);
            button.ClearValue(Control.PaddingProperty);
        }
        else if (button.ReadLocalValue(Control.BackgroundProperty) == DependencyProperty.UnsetValue)
        {
            button.Background = button.BorderBrush = new Microsoft.UI.Xaml.Media.SolidColorBrush(Microsoft.UI.Colors.Transparent);
            button.Padding = new Thickness(8, 5, 8, 6);
        }
    }

    /// <summary>What a split view shows as its header: a text, unless something goes with it.</summary>
    private object? SplitHeader(NavigationView nav, string? title, TitleParts parts)
    {
        if (title is null || parts is { Menu: null, IsCentered: false, Subtitle: null })
        {
            if (_splitTitleRows.Remove(nav, out var old)) old.SetMenu(null);
            return title;
        }
        if (!_splitTitleRows.TryGetValue(nav, out var row)) _splitTitleRows[nav] = row = new TepTitleRow(null);
        row.Title.Text = title;
        ApplyTitleParts(row, parts);
        return row;
    }
}
