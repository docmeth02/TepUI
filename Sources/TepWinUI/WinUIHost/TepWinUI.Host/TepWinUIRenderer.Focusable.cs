using System.Runtime.CompilerServices;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Automation;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Controls.Primitives;
using Microsoft.UI.Xaml.Input;
using Microsoft.UI.Xaml.Media;
using TepWinUI.Core;

namespace TepWinUI.Host;

public sealed partial class TepWinUIRenderer
{
    /// <summary>The views that were focusable at some time, which have their event handlers.</summary>
    private readonly ConditionalWeakTable<UIElement, object> _focusableViews = new();

    /// <summary>
    /// <c>.focusable()</c> on a view that isn't a control, or one that only holds others: a stop for Tab before the controls in it, with the
    /// system's focus frame. Its own keys come to the <c>.onKeyPress</c> around it.
    /// </summary>
    private void SyncFocusable(UIElement view, TepWinUIWidgetNode node)
    {
        var isKnown = _focusableViews.TryGetValue(view, out _);
        if (!node.IsFocusable && !isKnown)
        {
            if (view is Control) SyncFocus(view, node.IsFocused);
            return;
        }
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

    /// <summary>The controls whose focus the app hears of, besides text fields, which always tell.</summary>
    private readonly ConditionalWeakTable<UIElement, object> _followedControls = new();

    /// <summary><c>.focused</c> on a button or another control: the state follows the person who tabs to it or clicks it.</summary>
    private void FollowControlFocus(Control control, TepWinUIWidgetNode node)
    {
        if (!node.HasFocusState || control is TextBox or PasswordBox or RichEditBox or AutoSuggestBox) return;
        if (!_followedControls.TryAdd(control, control)) return;
        var (handle, hadFocus) = (node.Handle, false);
        // These events also come from its parts, such as the field of a stepper, and a moment after the
        // change. So what counts is where the focus is then.
        void Tell()
        {
            if (_isApplyingProperties || HasFocusInside(control) == hadFocus) return;
            if (hadFocus && TepLostFocus.IsAway(control, Tell)) return;
            hadFocus = !hadFocus;
            _events.SendFocusChanged(handle, hadFocus);
        }
        control.GotFocus += (_, _) => Tell();
        control.LostFocus += (_, _) => Tell();
    }

    /// <summary>Whether a control has the focus, or a part of one whose focus the app hears of.</summary>
    private bool HoldsFocus(UIElement control) =>
        HasFocus(control) || _followedControls.TryGetValue(control, out _) && HasFocusInside(control);

    /// <summary>Whether a control or a part of it has the focus. The options of a picker that is open are such a part.</summary>
    private static bool HasFocusInside(UIElement control)
    {
        if (control is ComboBox { IsDropDownOpen: true }) return true;
        if (control.XamlRoot is not { } window) return false;
        var at = FocusManager.GetFocusedElement(window) as DependencyObject;
        while (at is not null && !ReferenceEquals(at, control)) at = VisualTreeHelper.GetParent(at);
        return at is not null;
    }

    private void FollowFocus(UIElement view, ulong handle)
    {
        // These events also come from what is inside.
        void Tell(object source, bool isFocused)
        {
            if (_isApplyingProperties || !ReferenceEquals(source, view)) return;
            if (!isFocused && TepLostFocus.IsAway(view, () => _events.SendFocusChanged(handle, false))) return;
            _events.SendFocusChanged(handle, isFocused);
        }
        view.GettingFocus += (_, e) =>
        {
            if (ReferenceEquals(e.NewFocusedElement, view) && view is FrameworkElement named) NameByFirstText(named, handle);
        };
        // When the button comes up, a scroll view around what was pressed takes the focus, or gives it to the first
        // control in it, such as a text field. The view keeps it until then.
        var isPressed = false;
        view.LosingFocus += (_, e) =>
        {
            if (isPressed && ReferenceEquals(e.OldFocusedElement, view) && e.FocusState == FocusState.Pointer) e.TryCancel();
        };
        view.GotFocus += (_, e) => Tell(e.OriginalSource, true);
        view.LostFocus += (_, e) => Tell(e.OriginalSource, false);
        // At the press, as the controls of Windows. A gesture in it may have handled the event, and others still get it.
        view.AddHandler(UIElement.PointerPressedEvent, new PointerEventHandler((_, e) =>
        {
            if (!view.IsTabStop || !_store.Nodes.TryGetValue(handle, out var node) || !node.TakesFocusOnClick) return;
            if (TakesFocusItself(e.OriginalSource as DependencyObject, view)) return;
            view.Focus(FocusState.Pointer);
            isPressed = true;
        }), handledEventsToo: true);
        PointerEventHandler ended = (_, _) => view.DispatcherQueue.TryEnqueue(() => isPressed = false);
        view.AddHandler(UIElement.PointerReleasedEvent, ended, handledEventsToo: true);
        view.AddHandler(UIElement.PointerCanceledEvent, ended, handledEventsToo: true);
        // When the button came up elsewhere.
        view.PointerEntered += (_, _) => isPressed = false;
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

    /// <summary>
    /// Whether something between what was pressed and the view takes the press: another focusable view, or a control.
    /// Those that only hold others, such as a scroll view or the parts of a split view, don't.
    /// </summary>
    private bool TakesFocusItself(DependencyObject? pressed, UIElement view)
    {
        for (var at = pressed; at is not null && !ReferenceEquals(at, view); at = VisualTreeHelper.GetParent(at))
        {
            if (at is ScrollViewer scroll && !_focusableViews.TryGetValue(scroll, out _)) continue;
            if (at is UIElement { IsTabStop: true } or ButtonBase or RangeBase or Thumb) return true;
        }
        return false;
    }
}
