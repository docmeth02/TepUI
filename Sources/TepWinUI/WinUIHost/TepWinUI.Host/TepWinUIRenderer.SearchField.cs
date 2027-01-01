using System.Runtime.CompilerServices;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Input;
using Microsoft.UI.Xaml.Media;
using TepWinUI.Core;

namespace TepWinUI.Host;

/// <summary>What is selected in the field of a <c>.searchable</c>, and a field that is a button until it is used.</summary>
public sealed partial class TepWinUIRenderer
{
    /// <summary>In the place of a search field that isn't used. Its own type, to tell it from what is searched.</summary>
    private sealed class TepSearchButton : Button
    {
    }

    // The field in each box that tells what is selected in it.
    private readonly ConditionalWeakTable<AutoSuggestBox, TextBox> _searchFields = new();

    private void SetUpSearchField(ulong handle, AutoSuggestBox search)
    {
        // The field in the box is there once the box has been on the screen.
        search.Loaded += (_, _) => FollowSearchField(handle, search, hasNewText: true);
        search.GotFocus += (_, _) => FollowSearchField(handle, search, hasNewText: false);
        // The focus is on its way to another view, or to another part of the box.
        search.LostFocus += (_, _) => search.DispatcherQueue.Enqueue(() =>
        {
            if (search.Parent is Grid host && _store.Nodes.TryGetValue(handle, out var node)) FoldSearchField(host, search, node);
        });
    }

    private void FollowSearchField(ulong handle, AutoSuggestBox search, bool hasNewText)
    {
        if (!_store.Nodes.TryGetValue(handle, out var node) || FieldIn(search) is not { } field) return;
        if (!_searchFields.TryGetValue(search, out var known) || !ReferenceEquals(known, field))
        {
            _searchFields.AddOrUpdate(search, field);
            _reportsNow.AddOrUpdate(field, () => ReportText(handle, search, field.Text));
            field.SelectionChanged += (_, _) => QueueSelectionReport(handle, field, search);
        }
        if (!hasNewText)
        {
            ApplyTextSelection(field, node, hasNewText: false);
            return;
        }
        // The field gets the text of the box a moment later.
        search.DispatcherQueue.Enqueue(() =>
        {
            if (_store.Nodes.TryGetValue(handle, out var now)) ApplyTextSelection(field, now, hasNewText: true);
        });
    }

    /// <summary>
    /// Ctrl+F goes to the search field, as in Windows' own apps, and selects what is in it. The window has this
    /// shortcut. It is off while there is no such field or the app has a command of its own with these keys, as
    /// Windows looks no further once a shortcut fits, whatever that does.
    /// </summary>
    internal KeyboardAccelerator Find => _find ??= MakeFind();
    private KeyboardAccelerator? _find;

    private KeyboardAccelerator MakeFind()
    {
        var find = new KeyboardAccelerator { Key = Windows.System.VirtualKey.F, Modifiers = Windows.System.VirtualKeyModifiers.Control, IsEnabled = false };
        find.Invoked += (_, e) =>
        {
            foreach (var node in _store.Nodes.Values)
            {
                if (node.Kind != "searchBar" || !_elements.TryGetValue(node.Handle, out var element)) continue;
                if (element is not Grid { Children: [AutoSuggestBox { IsEnabled: true } search, ..] } host || !IsShown(host)) continue;
                e.Handled = true;
                host.DispatcherQueue.Enqueue(() =>
                {
                    if (host.Children.OfType<TepSearchButton>().FirstOrDefault() is { } button) ShowSearchField(search, button);
                    search.Focus(FocusState.Keyboard);
                    FieldIn(search)?.SelectAll();
                });
                return;
            }
        };
        return find;

        static bool IsShown(FrameworkElement element)
        {
            if (element.ActualWidth <= 0) return false;
            for (DependencyObject? at = element; at is not null; at = VisualTreeHelper.GetParent(at))
                if (at is UIElement { Visibility: Visibility.Collapsed }) return false;
            return true;
        }
    }

    private void SyncFind()
    {
        bool hasField = false, hasOwn = false;
        foreach (var node in _store.Nodes.Values)
        {
            hasField |= node.Kind == "searchBar";
            hasOwn |= node is { AcceleratorKey: "f" or "F", IsDisabled: false } && node.AcceleratorModifiers is ["Control"];
        }
        if (Find.IsEnabled != (hasField && !hasOwn)) Find.IsEnabled = !Find.IsEnabled;
    }

    /// <summary>With <c>.searchToolbarBehavior(.minimize)</c> only a button is there while the field is empty and not used.</summary>
    private void FoldSearchField(Grid host, AutoSuggestBox search, TepWinUIWidgetNode node)
    {
        var button = host.Children.OfType<TepSearchButton>().FirstOrDefault();
        var isFolded = node.IsSearchMinimized && string.IsNullOrEmpty(node.Text) && search.Text.Length == 0 && !node.IsFocused && !HasFocusWithin(search);
        if (isFolded && button is null)
        {
            button = new TepSearchButton
            {
                Content = new FontIcon { FontFamily = SegoeIcons, Glyph = "\uE721", FontSize = 16 },
                HorizontalAlignment = HorizontalAlignment.Right,
                Margin = search.Margin,
                MinHeight = 32, // as the field, so that the page stays where it is
            };
            button.Click += (_, _) =>
            {
                ShowSearchField(search, button);
                search.Focus(FocusState.Programmatic);
            };
            host.Children.Insert(1, button);
        }
        if (button is null) return;
        Microsoft.UI.Xaml.Automation.AutomationProperties.SetName(button, search.PlaceholderText);
        ToolTipService.SetToolTip(button, search.PlaceholderText);
        button.IsEnabled = search.IsEnabled;
        if (!isFolded)
        {
            ShowSearchField(search, button);
            return;
        }
        search.Visibility = Visibility.Collapsed;
        button.Visibility = Visibility.Visible;
    }

    private static void ShowSearchField(AutoSuggestBox search, Button button)
    {
        if (search.Visibility == Visibility.Visible) return;
        search.Visibility = Visibility.Visible;
        search.UpdateLayout(); // it can't have the focus before
        button.Visibility = Visibility.Collapsed;
    }

    /// <summary>Also when a button in the box has it.</summary>
    private static bool HasFocusWithin(UIElement element)
    {
        if (element.XamlRoot is not { } root) return false;
        for (var at = FocusManager.GetFocusedElement(root) as DependencyObject; at is not null; at = VisualTreeHelper.GetParent(at))
        {
            if (ReferenceEquals(at, element)) return true;
        }
        return false;
    }
}
