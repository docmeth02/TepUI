using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Input;
using Microsoft.UI.Xaml.Media;

namespace TepWinUI.Host;

/// <summary>
/// Tab goes past a view at opacity 0, such as a page kept behind another one. For WinUI only a collapsed view is
/// out of the way, and the person would step through controls that nobody can see. What the app gives the focus
/// itself still gets it: a view can be at opacity 0 only until it is measured.
/// </summary>
internal static class TepHiddenFocus
{
    private static readonly DependencyProperty IsFollowedProperty = DependencyProperty.RegisterAttached(
        "IsFollowed", typeof(bool), typeof(TepHiddenFocus), new PropertyMetadata(false));

    /// <summary>For a view that is at opacity 0 now. It stays followed, and can come and go.</summary>
    public static void Follow(UIElement view)
    {
        if ((bool)view.GetValue(IsFollowedProperty)) return;
        view.SetValue(IsFollowedProperty, true);
        view.GettingFocus += (_, e) =>
        {
            if (view.Opacity > 0 || e.Direction is not (FocusNavigationDirection.Next or FocusNavigationDirection.Previous)) return;
            // A view in this one that is hidden too may have sent it on, out of here.
            if (!IsInside(e.NewFocusedElement, view)) return;
            if (Beyond(view, null, e.Direction == FocusNavigationDirection.Next) is { } next) e.TrySetNewFocusedElement(next);
        };
    }

    /// <summary>The next stop after a view, or before it, within another one or in the whole window.</summary>
    private static DependencyObject? Beyond(DependencyObject view, DependencyObject? limit, bool isForward)
    {
        for (var at = view; !ReferenceEquals(at, limit) && VisualTreeHelper.GetParent(at) is { } parent; at = parent)
        {
            // A view is a stop before what is in it.
            if (!isForward && !ReferenceEquals(at, view) && IsStop(at)) return at;
            var count = VisualTreeHelper.GetChildrenCount(parent);
            var index = 0;
            while (index < count && !ReferenceEquals(VisualTreeHelper.GetChild(parent, index), at)) index++;
            for (index += isForward ? 1 : -1; index >= 0 && index < count; index += isForward ? 1 : -1)
            {
                if (StopIn(VisualTreeHelper.GetChild(parent, index), isForward) is { } stop) return stop;
            }
            // Tab stays in a dialog: around to its other end.
            if (parent is UIElement { TabFocusNavigation: KeyboardNavigationMode.Cycle }) return StopIn(parent, isForward);
            if (limit is null && VisualTreeHelper.GetParent(parent) is null) return StopIn(parent, isForward);
        }
        return null;
    }

    private static DependencyObject? StopIn(DependencyObject scope, bool isForward)
    {
        if (scope is not UIElement { Visibility: Visibility.Visible, Opacity: > 0 }) return null;
        if (isForward && IsStop(scope)) return scope;
        var found = isForward ? FocusManager.FindFirstFocusableElement(scope) : FocusManager.FindLastFocusableElement(scope);
        while (found is not null && HiddenAround(found, scope) is { } hidden) found = Beyond(hidden, scope, isForward);
        return found ?? (IsStop(scope) ? scope : null);
    }

    private static bool IsStop(DependencyObject view) =>
        view is UIElement { IsTabStop: true, Visibility: Visibility.Visible, Opacity: > 0 }
            and not Microsoft.UI.Xaml.Controls.Control { IsEnabled: false };

    /// <summary>The outermost view at opacity 0 that a view is in.</summary>
    private static DependencyObject? HiddenAround(DependencyObject view, DependencyObject scope)
    {
        DependencyObject? hidden = null;
        for (DependencyObject? at = view; at is not null && !ReferenceEquals(at, scope); at = VisualTreeHelper.GetParent(at))
        {
            if (at is UIElement { Opacity: <= 0 }) hidden = at;
        }
        return hidden;
    }

    private static bool IsInside(DependencyObject? view, DependencyObject other)
    {
        while (view is not null && !ReferenceEquals(view, other)) view = VisualTreeHelper.GetParent(view);
        return view is not null;
    }
}
