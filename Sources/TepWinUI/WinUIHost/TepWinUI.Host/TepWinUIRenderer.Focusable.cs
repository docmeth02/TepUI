using System.Runtime.CompilerServices;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Automation;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Input;
using Microsoft.UI.Xaml.Media;
using TepWinUI.Core;

namespace TepWinUI.Host;

public sealed partial class TepWinUIRenderer
{
    /// <summary>The views that were focusable at some time, which have their event handlers.</summary>
    private readonly ConditionalWeakTable<UIElement, object> _focusableViews = new();

    /// <summary>
    /// <c>.focusable()</c> on a view that isn't a control: a stop for Tab before the controls in it, with the
    /// system's focus frame. Its own keys come to the <c>.onKeyPress</c> around it.
    /// </summary>
    private void SyncFocusable(UIElement view, TepWinUIWidgetNode node)
    {
        var isKnown = _focusableViews.TryGetValue(view, out _);
        if (!node.IsFocusable && !isKnown) return;
        if (!isKnown)
        {
            _focusableViews.Add(view, view);
            FollowFocus(view, node.Handle);
            if (view is FrameworkElement coming) coming.Loaded += (_, _) => NameByFirstText(coming, node.Handle);
        }
        if (view is FrameworkElement { IsLoaded: true } shown) NameByFirstText(shown, node.Handle);
        var canHaveFocus = node.IsFocusable && !node.IsDisabled;
        if (!canHaveFocus && HasFocus(view))
        {
            GiveUpFocus(view);
            _focused.Remove(view);
            // Nothing is passed on while an update is applied.
            if (!HasFocus(view)) view.DispatcherQueue.TryEnqueue(() => _events.SendFocusChanged(node.Handle, false));
        }
        (view.IsTabStop, view.UseSystemFocusVisuals) = (canHaveFocus, canHaveFocus && !node.HidesFocusEffect);
        if (canHaveFocus) SyncFocus(view, node.IsFocused);
    }

    private void FollowFocus(UIElement view, ulong handle)
    {
        // These events also come from what is inside.
        void Tell(object source, bool isFocused)
        {
            if (!_isApplyingProperties && ReferenceEquals(source, view)) _events.SendFocusChanged(handle, isFocused);
        }
        view.GettingFocus += (_, e) =>
        {
            if (ReferenceEquals(e.NewFocusedElement, view) && view is FrameworkElement named) NameByFirstText(named, handle);
        };
        // A scroll view takes the focus when the button comes up over something that isn't a control.
        view.LosingFocus += (_, e) =>
        {
            if (ReferenceEquals(e.OldFocusedElement, view) && e.FocusState == FocusState.Pointer
                && e.NewFocusedElement is ScrollViewer around && IsWithin(view, around)) e.TryCancel();
        };
        view.GotFocus += (_, e) => Tell(e.OriginalSource, true);
        view.LostFocus += (_, e) => Tell(e.OriginalSource, false);
        // At the press, as the controls of Windows. A gesture in it may have handled the event, and others still get it.
        view.AddHandler(UIElement.PointerPressedEvent, new PointerEventHandler((_, e) =>
        {
            if (view.IsTabStop && _store.Nodes.TryGetValue(handle, out var node) && node.TakesFocusOnClick && !TakesFocusItself(e.OriginalSource as DependencyObject, view)) view.Focus(FocusState.Pointer);
        }), handledEventsToo: true);
    }

    /// <summary>
    /// Screen readers find a panel only when it has a name. Without a label of the app that is its first text, but
    /// not around controls: a whole page would be read as what happens to come first in it.
    /// </summary>
    private void NameByFirstText(FrameworkElement view, ulong handle)
    {
        if (view is not Panel || !_store.Nodes.TryGetValue(handle, out var node) || !node.IsFocusable) return;
        if (!string.IsNullOrEmpty(node.AutomationName)) return;
        SetOptional(view, AutomationProperties.NameProperty, HasStopInside(view) ? null : FirstText(view));
    }

    private static bool HasStopInside(DependencyObject view)
    {
        for (var i = 0; i < VisualTreeHelper.GetChildrenCount(view); i++)
        {
            var child = VisualTreeHelper.GetChild(view, i);
            if (child is Control or UIElement { IsTabStop: true } || HasStopInside(child)) return true;
        }
        return false;
    }

    private static string? FirstText(DependencyObject view)
    {
        if (view is TextBlock { Visibility: Visibility.Visible } block && !string.IsNullOrWhiteSpace(block.Text)) return block.Text;
        for (var i = 0; i < VisualTreeHelper.GetChildrenCount(view); i++)
        {
            if (FirstText(VisualTreeHelper.GetChild(view, i)) is { } text) return text;
        }
        return null;
    }

    /// <summary>Whether a control, or another focusable view, lies between what was pressed and the view.</summary>
    private static bool TakesFocusItself(DependencyObject? pressed, UIElement view)
    {
        for (var at = pressed; at is not null && !ReferenceEquals(at, view); at = VisualTreeHelper.GetParent(at))
        {
            if (at is Control or UIElement { IsTabStop: true }) return true;
        }
        return false;
    }
}
