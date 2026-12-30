using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Automation.Peers;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Media;

namespace TepWinUI.Host;

/// <summary>
/// <c>.accessibilitySortPriority</c>: a screen reader goes through the views of a stack in this order, those of a higher
/// priority first and equal ones as they are shown. UI Automation has no such property, only the order in which an
/// element lists its children, so a stack with such views has an element of its own. It isn't one to stop at.
/// </summary>
internal static class TepReadingOrder
{
    public static readonly DependencyProperty PriorityProperty = DependencyProperty.RegisterAttached(
        "Priority", typeof(double), typeof(TepReadingOrder), new PropertyMetadata(0.0));

    /// <summary>Nearly all apps have none, and then nothing is looked for.</summary>
    private static bool _isUsed;

    public static void SetPriority(UIElement view, double? priority)
    {
        if (priority is { } wanted)
        {
            _isUsed = true;
            if ((double)view.GetValue(PriorityProperty) != wanted) view.SetValue(PriorityProperty, wanted);
        }
        else if (_isUsed) view.ClearValue(PriorityProperty);
    }

    /// <summary>The stack's own element, or null where the usual one does.</summary>
    public static AutomationPeer? PeerFor(Panel stack) => _isUsed && HasPriorityInside(stack) ? new Peer(stack) : null;

    private static bool IsStack(DependencyObject view) => view is TepStackLayoutPanel or TepLayersPanel;

    /// <summary>What is in a stack inside of this one has its order there.</summary>
    private static bool HasPriorityInside(DependencyObject view)
    {
        for (var i = 0; i < VisualTreeHelper.GetChildrenCount(view); i++)
        {
            var child = VisualTreeHelper.GetChild(view, i);
            if ((double)child.GetValue(PriorityProperty) != 0 || !IsStack(child) && HasPriorityInside(child)) return true;
        }
        return false;
    }

    private sealed class Peer(Panel stack) : FrameworkElementAutomationPeer(stack)
    {
        private bool HasName => GetName() is { Length: > 0 };

        protected override bool IsControlElementCore() => HasName && base.IsControlElementCore();

        protected override bool IsContentElementCore() => HasName && base.IsContentElementCore();

        protected override IList<AutomationPeer>? GetChildrenCore() =>
            // OrderByDescending keeps the order of equal ones.
            base.GetChildrenCore()?.OrderByDescending(child => (child as FrameworkElementAutomationPeer)?.Owner is { } view ? PriorityOf(view) : 0).ToList();

        /// <summary>The priority can be on a view around the one that is read, such as its padding.</summary>
        private double PriorityOf(DependencyObject view)
        {
            for (var at = view; at is not null && !ReferenceEquals(at, Owner); at = VisualTreeHelper.GetParent(at))
            {
                if ((double)at.GetValue(PriorityProperty) is var priority && priority != 0) return priority;
            }
            return 0;
        }
    }
}
