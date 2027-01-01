using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Media;
using System.Runtime.CompilerServices;
using TepWinUI.Core;

namespace TepWinUI.Host;

public sealed partial class TepWinUIRenderer
{
    private readonly System.Runtime.CompilerServices.ConditionalWeakTable<DropDownButton, object> _hiddenMenuIndicators = new();

    /// <summary>
    /// .menuIndicator(.hidden): collapse the DropDownButton's own chevron (its template's
    /// "ChevronIcon"), for a menu whose label draws its own. Applied again once the template loads.
    /// </summary>
    private void SetMenuIndicatorHidden(DropDownButton button, bool hidden)
    {
        if (hidden) _hiddenMenuIndicators.AddOrUpdate(button, true);
        else _hiddenMenuIndicators.Remove(button);
        if (!ApplyMenuIndicator(button) && hidden)
        {
            void OnLoaded(object sender, RoutedEventArgs e)
            {
                button.Loaded -= OnLoaded;
                ApplyMenuIndicator(button);
            }
            button.Loaded += OnLoaded;
        }
    }

    private bool ApplyMenuIndicator(DropDownButton button)
    {
        var hidden = _hiddenMenuIndicators.TryGetValue(button, out _);
        var found = false;
        foreach (var part in Descendants(button))
        {
            if (part is FrameworkElement { Name: "ChevronIcon" or "ChevronTextBlock" } chevron)
            {
                chevron.Visibility = hidden ? Visibility.Collapsed : Visibility.Visible;
                found = true;
            }
        }
        return found;
    }

    internal static IEnumerable<DependencyObject> Descendants(DependencyObject root)
    {
        var count = Microsoft.UI.Xaml.Media.VisualTreeHelper.GetChildrenCount(root);
        for (var i = 0; i < count; i++)
        {
            var child = Microsoft.UI.Xaml.Media.VisualTreeHelper.GetChild(root, i);
            yield return child;
            foreach (var nested in Descendants(child)) yield return nested;
        }
    }

    // Per MenuBarItem: a signature of the items it was last built from, so an unchanged menu
    // (and an open one) isn't rebuilt every batch.
    private readonly Dictionary<MenuBarItem, string> _commandMenuSignatures = new();

    /// <summary>
    /// A window's .commands (strata-637.23): a Grid with a MenuBar in its first row and the
    /// window's content filling the rest.
    /// </summary>
    private static Grid CreateCommandMenuHost()
    {
        var host = new Grid();
        host.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });
        host.RowDefinitions.Add(new RowDefinition { Height = new GridLength(1, GridUnitType.Star) });
        host.Children.Add(new MenuBar());
        return host;
    }

    private void SetCommandMenuHostChildren(Grid host, IReadOnlyList<ulong> childHandles)
    {
        var bar = host.Children.OfType<MenuBar>().First();
        bar.Items.Clear();
        for (var i = host.Children.Count - 1; i >= 0; i--)
        {
            if (host.Children[i] is not MenuBar) host.Children.RemoveAt(i);
        }
        foreach (var handle in childHandles)
        {
            if (!_elements.TryGetValue(handle, out var element) || _store.Nodes.TryGetValue(handle, out var node) && node.CommandMenuRole == "extra") continue;
            if (element is MenuBarItem item) bar.Items.Add(item);
            else
            {
                Grid.SetRow((FrameworkElement)element, 1);
                host.Children.Add(element);
            }
        }
        bar.Visibility = bar.Items.Count > 0 ? Visibility.Visible : Visibility.Collapsed;
    }

    /// <summary>
    /// Builds each command menu's items from its child views: Button → MenuFlyoutItem (its click
    /// and .keyboardShortcut), Toggle → ToggleMenuFlyoutItem, Divider → separator, Menu →
    /// submenu, Text → a disabled caption. Stacks and groups are flattened. The window content
    /// below the bar is placed like a root view: centered unless it takes the space.
    /// </summary>
    private void SyncCommandMenus()
    {
        MenuBar? bar = null;
        var withAlt = new List<char>();
        foreach (var node in _store.Nodes.Values)
        {
            if (node.AcceleratorModifiers is ["Menu"] && node.AcceleratorKey is { Length: > 0 } key) withAlt.Add(key[0]);
            if (node.CommandMenuRole == "bar" && node.Children is { } children)
            {
                if (_elements.TryGetValue(node.Handle, out var host) && host is Grid grid) bar = grid.Children.OfType<MenuBar>().FirstOrDefault();
                foreach (var child in children)
                {
                    if (_elements.TryGetValue(child, out var el) && el is FrameworkElement fe && el is not MenuBarItem)
                    {
                        fe.HorizontalAlignment = IsGreedy(child, horizontal: true) ? HorizontalAlignment.Stretch : HorizontalAlignment.Center;
                        fe.VerticalAlignment = IsGreedy(child, horizontal: false) ? VerticalAlignment.Stretch : VerticalAlignment.Center;
                    }
                }
            }
            if (node.CommandMenuRole != "menu" || !_elements.TryGetValue(node.Handle, out var element) || element is not MenuBarItem menu) continue;
            var signature = MenuSignature(node.SafeChildren);
            if (_commandMenuSignatures.TryGetValue(menu, out var last) && last == signature) continue;
            _commandMenuSignatures[menu] = signature;
            var listenAgain = LetGoOfShortcuts(menu);
            // Not Clear(): MenuBarItem tells the menu that it opens only of single items, which would keep the old ones.
            while (menu.Items.Count > 0) menu.Items.RemoveAt(menu.Items.Count - 1);
            AddMenuItems(menu.Items, node.SafeChildren, depth: 0);
            SetAccessLetters(menu.Items);
            FocusFirstItemWhenOpen(menu);
            listenAgain();
        }
        if (bar is not null) SetAccessLetters(bar, withAlt);
    }

    /// <summary>Alt and a letter open a menu; a letter in an open menu runs an item. An app's shortcuts with Alt keep theirs.</summary>
    private static void SetAccessLetters(MenuBar bar, IEnumerable<char> taken)
    {
        var letters = AccessLetters.For(bar.Items.Select(i => i.Title ?? string.Empty).ToList(), taken);
        for (var i = 0; i < letters.Count; i++)
        {
            if (bar.Items[i].AccessKey != (letters[i] ?? string.Empty)) bar.Items[i].AccessKey = letters[i] ?? string.Empty;
        }
    }

    private static void SetAccessLetters(IList<MenuFlyoutItemBase> items)
    {
        var letters = AccessLetters.For(items.Select(i => i switch { MenuFlyoutItem item => item.Text, MenuFlyoutSubItem menu => menu.Text, _ => string.Empty }).ToList());
        for (var i = 0; i < letters.Count; i++)
        {
            items[i].AccessKey = letters[i] ?? string.Empty;
            if (items[i] is MenuFlyoutSubItem menu) SetAccessLetters(menu.Items);
        }
    }

    /// <summary>
    /// An open menu has the focus on its first item, for the arrow keys and the items' letters. WinUI means it to, but
    /// now and then leaves the focus on the pop-up, where keys do nothing.
    /// </summary>
    private static void FocusFirstItemWhenOpen(MenuBarItem menu)
    {
        if (menu.Items.Count == 0) return;
        var item = menu.Items[0];
        item.Loaded += (_, _) => item.DispatcherQueue.Enqueue(Microsoft.UI.Dispatching.DispatcherQueuePriority.Low, () =>
        {
            if (!item.IsLoaded || Microsoft.UI.Xaml.Input.FocusManager.GetFocusedElement(item.XamlRoot) is not Microsoft.UI.Xaml.Controls.Primitives.Popup) return;
            menu.Items.FirstOrDefault(i => i is (MenuFlyoutItem or MenuFlyoutSubItem) && i.IsEnabled)?.Focus(FocusState.Programmatic);
        });
    }

    /// <summary>
    /// WinUI listens for the shortcuts of the items that a menu has when it is given to its button, and not for those
    /// of items added later. So a menu whose items change is taken from the button and given back: by what this
    /// returns, or once the menu closes if it is open.
    /// </summary>
    private Action LetGoOfShortcuts(MenuBarItem menu)
    {
        if (Descendants(menu).OfType<Button>().FirstOrDefault(b => b.ContextFlyout is not null) is not { ContextFlyout: { } flyout } button)
        {
            return () => { }; // not shown yet: the menu gets its button with these items
        }
        if (!flyout.IsOpen)
        {
            button.ContextFlyout = null;
            return () => button.ContextFlyout = flyout;
        }
        return () =>
        {
            if (!_changedWhileOpen.Add(flyout)) return;
            void OnClosed(object? sender, object e)
            {
                flyout.Closed -= OnClosed;
                _changedWhileOpen.Remove(flyout);
                button.ContextFlyout = null;
                button.ContextFlyout = flyout;
            }
            flyout.Closed += OnClosed;
        };
    }

    private readonly HashSet<Microsoft.UI.Xaml.Controls.Primitives.FlyoutBase> _changedWhileOpen = [];

    private string MenuSignature(IEnumerable<ulong> handles)
    {
        var sb = new System.Text.StringBuilder();
        void Walk(IEnumerable<ulong> hs, int depth)
        {
            if (depth > 16) return;
            foreach (var h in hs)
            {
                if (!_store.Nodes.TryGetValue(h, out var n)) continue;
                sb.Append(h).Append(':').Append(n.Kind).Append(':').Append(MenuItemTitle(n)).Append(':')
                  .Append(n.IsOn).Append(':').Append(n.IsDisabled).Append(':').Append(n.AcceleratorKey)
                  .Append(':').Append(string.Join('+', n.AcceleratorModifiers ?? Array.Empty<string>()))
                  .Append(':').Append(n.FluentIcon).Append(n.FluentGlyph).Append(':').Append(n.ButtonRole).Append(':').Append(n.AutomationName)
                  .Append(':').Append(n.SelectedIndex).Append(':').AppendJoin('\u001f', n.Options ?? Array.Empty<string>()).Append('[');
                Walk(n.SafeChildren, depth + 1);
                sb.Append(']');
            }
        }
        Walk(handles, 0);
        return sb.ToString();
    }

    /// <summary>A button's title, or the text of its label views.</summary>
    private string MenuItemTitle(TepWinUIWidgetNode node)
    {
        if (!string.IsNullOrEmpty(node.Title)) return node.Title!;
        foreach (var child in node.SafeChildren)
        {
            if (_store.Nodes.TryGetValue(child, out var c))
            {
                if (c.Kind == "text" && !string.IsNullOrEmpty(c.Text)) return c.Text!;
                var nested = MenuItemTitle(c);
                if (nested.Length > 0) return nested;
            }
        }
        return string.Empty;
    }

    /// <summary>A menu's own items, and its label when that is a view (the last child).</summary>
    private static (IEnumerable<ulong> Items, ulong? Label) MenuParts(TepWinUIWidgetNode menu)
    {
        var children = menu.SafeChildren;
        return menu.CommandMenuRole is null && string.IsNullOrEmpty(menu.Title) && children.Count > 0
            ? (children.Take(children.Count - 1), children[^1])
            : (children, null);
    }

    private void AddMenuItems(IList<MenuFlyoutItemBase> items, IEnumerable<ulong> handles, int depth)
    {
        if (depth > 16) return;
        if (depth == 0) _endsSection.Clear();
        foreach (var handle in handles)
        {
            if (!_store.Nodes.TryGetValue(handle, out var node)) continue;
            var h = handle;
            // A section is set apart by lines: one before it, and one before whatever follows it.
            if (items.Count > 0 && items[^1] is not MenuFlyoutSeparator && (node.Kind == "section" || _endsSection.Contains(items[^1])) && node.Kind != "divider")
            {
                items.Add(new MenuFlyoutSeparator());
            }
            switch (node.Kind)
            {
                case "button":
                case "navigationLink":
                case "link":
                {
                    var item = new MenuFlyoutItem { Text = MenuItemTitle(node), IsEnabled = !node.IsDisabled, Icon = MenuItemIcon(node, 0) };
                    item.Click += (_, _) => Choose(h, () => _events.SendClick(h)); // a link's goes to the view's openURL
                    ApplyKeyboardAccelerator(item, node.AcceleratorKey, node.AcceleratorModifiers);
                    ShowShortcutOnly(item);
                    if (node.ButtonRole == "destructive" && item.IsEnabled) item.Foreground = ThemeBrush("SystemFillColorCriticalBrush", OwnThemeOf(h));
                    AddMenuItem(items, item, node);
                    break;
                }
                case "toggle":
                {
                    var item = new ToggleMenuFlyoutItem { Text = MenuItemTitle(node), IsChecked = node.IsOn, IsEnabled = !node.IsDisabled, Icon = MenuItemIcon(node, 0) };
                    item.Click += (_, _) => Choose(h, () => _events.SendBoolChanged(h, item.IsChecked));
                    ApplyKeyboardAccelerator(item, node.AcceleratorKey, node.AcceleratorModifiers);
                    ShowShortcutOnly(item);
                    AddMenuItem(items, item, node);
                    break;
                }
                case "picker":
                {
                    var target = items;
                    if (node.PickerStyle != "inline" && !string.IsNullOrEmpty(node.Title))
                    {
                        var choices = new MenuFlyoutSubItem { Text = node.Title, IsEnabled = !node.IsDisabled };
                        AddMenuItem(items, choices, node);
                        target = choices.Items;
                    }
                    for (var i = 0; i < (node.Options?.Count ?? 0); i++)
                    {
                        var index = i;
                        var choice = new RadioMenuFlyoutItem { Text = node.Options![i], GroupName = $"picker{h}", IsChecked = i == node.SelectedIndex, IsEnabled = !node.IsDisabled };
                        choice.Click += (_, _) => Choose(h, () => _events.SendSelectionChanged(h, index));
                        target.Add(choice);
                    }
                    break;
                }
                case "divider":
                    if (items.Count > 0 && items[^1] is not MenuFlyoutSeparator) items.Add(new MenuFlyoutSeparator());
                    break;
                case "menu":
                {
                    var (inside, label) = MenuParts(node);
                    var labelNode = label is { } l && _store.Nodes.TryGetValue(l, out var found) ? found : null;
                    var sub = new MenuFlyoutSubItem
                    {
                        Text = labelNode is null ? MenuItemTitle(node) : labelNode.Kind == "text" ? labelNode.Text ?? string.Empty : MenuItemTitle(labelNode),
                        Icon = MenuItemIcon(labelNode ?? node, 0),
                        IsEnabled = !node.IsDisabled,
                    };
                    AddMenuItems(sub.Items, inside, depth + 1);
                    AddMenuItem(items, sub, node);
                    break;
                }
                case "text":
                    items.Add(new MenuFlyoutItem { Text = node.Text ?? string.Empty, IsEnabled = false });
                    break;
                case "section":
                {
                    if (!string.IsNullOrEmpty(node.Title)) items.Add(new MenuFlyoutItem { Text = node.Title, IsEnabled = false });
                    var before = items.Count;
                    AddMenuItems(items, node.SafeChildren, depth + 1);
                    if (items.Count > before) _endsSection.Add(items[^1]);
                    break;
                }
                case var kind when IsPresentationKind(kind):
                    // The view it is attached to; what it presents shows over the menu's owner.
                    if (_menuBeingFilled is { } owner) _menuPresenters[h] = owner;
                    AddMenuItems(items, node.SafeChildren.Take(1), depth + 1);
                    break;
                default:
                    AddMenuItems(items, node.SafeChildren, depth + 1); // stacks, groups
                    break;
            }
        }
    }

    // Whether the item that was just chosen keeps its menu open.
    private bool _keepsMenuOpen;

    /// <summary>WinUI closes the menu once the item's Click is over: <c>.menuActionDismissBehavior(.disabled)</c> cancels that.</summary>
    private void Choose(ulong handle, Action send)
    {
        _keepsMenuOpen = _store.Nodes.TryGetValue(handle, out var node) && node.KeepsMenuOpen;
        // An item of the menu bar, or one run by its shortcut, closes no menu of ours.
        if (_keepsMenuOpen) Microsoft.UI.Dispatching.DispatcherQueue.GetForCurrentThread().Enqueue(() => _keepsMenuOpen = false);
        send();
    }

    // Views on menu items aren't in the window: what they present shows from the menu's owner.
    private readonly Dictionary<ulong, FrameworkElement> _menuPresenters = new();
    private FrameworkElement? _menuBeingFilled;

    /// <summary>
    /// The shortcut of an item in a context menu is written in the menu, but the keys don't run it: until the menu
    /// has been open once nobody knows of the item, and it would be odd if they did from then on.
    /// </summary>
    private void ShowShortcutOnly(MenuFlyoutItem item)
    {
        if (_menuBeingFilled is not Grid) return;
        foreach (var accelerator in item.KeyboardAccelerators) accelerator.IsEnabled = false;
    }

    // The last item of each section, in the menu being filled.
    private readonly HashSet<MenuFlyoutItemBase> _endsSection = new();

    private static void AddMenuItem(IList<MenuFlyoutItemBase> items, MenuFlyoutItemBase item, TepWinUIWidgetNode node)
    {
        if (!string.IsNullOrEmpty(node.AutomationName)) Microsoft.UI.Xaml.Automation.AutomationProperties.SetName(item, node.AutomationName);
        items.Add(item);
    }

    /// <summary>The symbol of a menu item: its own, or the first in its label.</summary>
    private FontIcon? MenuItemIcon(TepWinUIWidgetNode node, int depth)
    {
        if (!string.IsNullOrEmpty(node.FluentGlyph) || !string.IsNullOrEmpty(node.FluentIcon))
        {
            var icon = new FontIcon();
            SetSymbol(icon, node.FluentIcon, node.FluentGlyph);
            return icon;
        }
        if (depth > 8 || node.Kind == "menu") return null;
        foreach (var child in node.SafeChildren)
        {
            if (_store.Nodes.TryGetValue(child, out var part) && MenuItemIcon(part, depth + 1) is { } found) return found;
        }
        return null;
    }

    // MARK: - Menu and .contextMenu

    /// <summary>
    /// The menu of each Menu and .contextMenu, and what is in it. This holds on to the menu: its button does so only in
    /// WinUI, and a garbage collection would take what .NET knows it by, so that every menu is filled again after it.
    /// </summary>
    private readonly Dictionary<ulong, (MenuFlyout Menu, string Signature)> _filledMenus = new();

    /// <summary>How often a menu was filled, for tests.</summary>
    internal int MenuFills { get; private set; }

    // Menus whose children changed since the last pass.
    private readonly HashSet<ulong> _changedMenus = new();

    /// <summary>
    /// Gives each Menu and .contextMenu its flyout: the platform's menu where every view in it has
    /// an item to stand for it, or else a pop-up holding the views themselves.
    /// </summary>
    private void SyncMenus()
    {
        _menuAround.Clear();
        foreach (var node in _store.Nodes.Values)
            if (MenuOfSameView(node) is { } inner) _menuAround[inner.Handle] = node.Handle;
        foreach (var node in _store.Nodes.Values)
        {
            var isMenu = node.Kind == "menu" && node.CommandMenuRole is null;
            if (!isMenu && node.Kind is not ("contextMenu" or "swipeActions")) continue;
            if (!TryGetContentElement(node.Handle, out var element) || element is not FrameworkElement owner) continue;
            var changed = _changedMenus.Contains(node.Handle);
            if (isMenu && node.Options is { Count: > 0 }) continue;
            var current = isMenu ? (owner as DropDownButton)?.Flyout : owner.ContextFlyout;
            if (_menuAround.ContainsKey(node.Handle))
            {
                _filledMenus.Remove(node.Handle);
                if (current is not null) SetMenuFlyout(owner, isMenu, null);
                continue;
            }
            List<List<ulong>> groups = [isMenu ? MenuParts(node).Items.ToList() : node.SafeChildren.Skip(1).ToList()];
            if (!isMenu && MenuOfSameView(node) is not null) groups = GroupsOfRightClick(node, out changed);
            var handles = groups.SelectMany(g => g).ToList();

            if (handles.Count > 0 && !handles.All(h => HasMenuItem(h, 0)))
            {
                _filledMenus.Remove(node.Handle);
                if (changed || current is not Flyout) SetMenuFlyout(owner, isMenu, TellingOfSwipeActions(ViewsFlyout(handles), node.Handle));
                continue;
            }
            if (handles.Count == 0)
            {
                _filledMenus.Remove(node.Handle);
                if (current is not null) SetMenuFlyout(owner, isMenu, null);
                continue;
            }
            var signature = MenuSignature(handles);
            var menu = current as MenuFlyout;
            if (menu is not null && _filledMenus.TryGetValue(node.Handle, out var filled) && filled.Signature == signature && ReferenceEquals(filled.Menu, menu)) continue;
            if (menu is null)
            {
                menu = new MenuFlyout();
                menu.Closing += (_, e) =>
                {
                    e.Cancel = _keepsMenuOpen;
                    _keepsMenuOpen = false;
                };
                if (isMenu) menu.Placement = Microsoft.UI.Xaml.Controls.Primitives.FlyoutPlacementMode.BottomEdgeAlignedLeft;
                TellingOfSwipeActions(menu, node.Handle);
                SetMenuFlyout(owner, isMenu, menu);
            }
            _filledMenus[node.Handle] = (menu, signature);
            MenuFills++;
            menu.Items.Clear();
            _menuBeingFilled = owner;
            foreach (var group in groups)
            {
                if (menu.Items.Count > 0 && menu.Items[^1] is not MenuFlyoutSeparator) menu.Items.Add(new MenuFlyoutSeparator());
                AddMenuItems(menu.Items, group, depth: 0);
            }
            _menuBeingFilled = null;
            while (menu.Items.Count > 0 && menu.Items[^1] is MenuFlyoutSeparator) menu.Items.RemoveAt(menu.Items.Count - 1);
            if (!isMenu && menu.Items.Count == 0) SetMenuFlyout(owner, isMenu, null);
        }
        _changedMenus.Clear();
    }

    /// <summary>
    /// The .contextMenu or .swipeActions right inside another one. A right-click opens a single menu, so the outer one
    /// has the items of both.
    /// </summary>
    private TepWinUIWidgetNode? MenuOfSameView(TepWinUIWidgetNode node) =>
        node.Kind is "contextMenu" or "swipeActions" && node.SafeChildren.Count > 0 && _store.Nodes.TryGetValue(node.SafeChildren[0], out var inner) &&
        inner.Kind is "contextMenu" or "swipeActions" ? inner : null;

    /// <summary>The items of the .contextMenu, of which the innermost counts, and then those of each .swipeActions.</summary>
    private List<List<ulong>> GroupsOfRightClick(TepWinUIWidgetNode outermost, out bool changed)
    {
        List<ulong> menu = [];
        List<List<ulong>> actions = [];
        changed = false;
        for (var node = outermost; node is not null; node = MenuOfSameView(node))
        {
            changed |= _changedMenus.Contains(node.Handle);
            var items = node.SafeChildren.Skip(1).ToList();
            if (node.Kind == "contextMenu") menu = items;
            else actions.Insert(0, items);
        }
        return [menu, .. actions];
    }

    /// <summary>Says when the menu shows the actions of a .swipeActions, and when they are gone again.</summary>
    private T TellingOfSwipeActions<T>(T flyout, ulong outermost) where T : Microsoft.UI.Xaml.Controls.Primitives.FlyoutBase
    {
        void Tell(bool isShown)
        {
            List<ulong> swipes = [];
            for (var node = _store.Nodes.GetValueOrDefault(outermost); node is not null; node = MenuOfSameView(node))
                if (node.Kind == "swipeActions") swipes.Add(node.Handle);
            foreach (var each in swipes) _events.SendHoverChanged(each, isShown);
        }
        flyout.Opened += (_, _) => Tell(true);
        flyout.Closed += (_, _) => Tell(false);
        return flyout;
    }

    // The one around each .contextMenu or .swipeActions that is inside another one.
    private readonly Dictionary<ulong, ulong> _menuAround = new();

    /// <summary>Has all items made that a right-click on the view shows, and says whether any weren't, and which node has the menu.</summary>
    private (bool Any, ulong Owner) FillRightClick(ulong handle)
    {
        while (_menuAround.TryGetValue(handle, out var outer)) handle = outer;
        List<ulong> unfilled = [];
        for (var node = _store.Nodes.GetValueOrDefault(handle); node is not null; node = MenuOfSameView(node))
            if (node.FillsWhenOpened) unfilled.Add(node.Handle);
        foreach (var each in unfilled) _events.SendBoolChanged(each, true); // the items are there when this returns
        return (unfilled.Count > 0, handle);
    }

    /// <summary>Holds the content of a .contextMenu or .swipeActions; what is in the menu is made when it first opens.</summary>
    private Grid CreateContextHost(ulong handle)
    {
        var host = new Grid();
        _contextHosts.AddOrUpdate(host, handle);
        host.ContextRequested += (_, e) =>
        {
            if (e.Handled || FillRightClick(handle) is not (true, var owner)) return;
            // WinUI looked for the menu of this view before this, so the first time it doesn't show it itself. One around
            // it that has the menu is still to come.
            if (owner != handle || host.ContextFlyout is not { } menu) return;
            if (e.TryGetPosition(host, out var at)) menu.ShowAt(host, new() { Position = at });
            else menu.ShowAt(host);
            e.Handled = true;
        };
        return host;
    }

    private readonly ConditionalWeakTable<FrameworkElement, object> _contextHosts = new();

    private bool OpenContextMenu(FrameworkElement host, ulong handle, Windows.Foundation.Point at)
    {
        if (FillRightClick(handle).Owner != handle || host.ContextFlyout is not { } menu) return false;
        menu.ShowAt(host, new() { Position = at });
        return true;
    }

    /// <summary>
    /// Text that can be selected has a menu of its own, which is only of use for what is selected in it.
    /// Else that of the view around it opens.
    /// </summary>
    private void OfferMenuAround(FrameworkElement text, Func<string> selected, ContextMenuEventArgs e)
    {
        if (e.Handled || selected().Length > 0) return;
        for (DependencyObject? around = text; around is not null; around = VisualTreeHelper.GetParent(around))
        {
            if (around is not FrameworkElement host || !_contextHosts.TryGetValue(host, out var handle)) continue;
            // The place is that in the window.
            var at = text.XamlRoot.Content.TransformToVisual(host).TransformPoint(new(e.CursorLeft, e.CursorTop));
            if (!OpenContextMenu(host, (ulong)handle, at)) continue;
            e.Handled = true;
            return;
        }
    }

    private static void SetMenuFlyout(FrameworkElement owner, bool isMenu, Microsoft.UI.Xaml.Controls.Primitives.FlyoutBase? flyout)
    {
        ReleaseMenuViews(owner);
        if (!isMenu) owner.ContextFlyout = flyout;
        else if (owner is DropDownButton button) button.Flyout = flyout;
    }

    /// <summary>A pop-up owns the views in it even while it is closed, and they can't go elsewhere until it lets go.</summary>
    private static void ReleaseMenuViews(FrameworkElement owner)
    {
        if (((owner as DropDownButton)?.Flyout ?? owner.ContextFlyout) is Flyout { Content: Panel views }) views.Children.Clear();
    }

    private bool HasMenuItem(ulong handle, int depth)
    {
        if (depth > 16 || !_store.Nodes.TryGetValue(handle, out var node)) return true;
        return node.Kind switch
        {
            "button" or "navigationLink" or "link" or "toggle" or "divider" or "text" or "image" or "spacer" => true,
            "picker" => node.Options is { Count: > 0 },
            "menu" => MenuParts(node).Items.All(h => HasMenuItem(h, depth + 1)),
            "group" => node.GestureKind is null && node.SafeChildren.All(h => HasMenuItem(h, depth + 1)),
            "section" or "vStack" or "hStack" => node.SafeChildren.All(h => HasMenuItem(h, depth + 1)),
            var kind when IsPresentationKind(kind) => node.SafeChildren.Take(1).All(h => HasMenuItem(h, depth + 1)),
            _ => false,
        };
    }

    private Flyout ViewsFlyout(IEnumerable<ulong> handles)
    {
        var views = new StackPanel { Orientation = Orientation.Vertical, Spacing = 4, MinWidth = 160 };
        foreach (var handle in handles)
        {
            if (!_elements.TryGetValue(handle, out var view)) continue;
            DetachFromParent(view);
            views.Children.Add(view);
            // Choosing a menu item closes the menu, as in SwiftUI.
            foreach (var button in EnumerateButtons(view))
            {
                button.Click -= HideMenuOnClick;
                button.Click += HideMenuOnClick;
            }
        }
        return new Flyout { Content = views };
    }
}
