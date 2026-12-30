using System.Runtime.CompilerServices;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Automation;
using Microsoft.UI.Xaml.Automation.Peers;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Input;
using Microsoft.UI.Xaml.Media;
using TepWinUI.Core;

namespace TepWinUI.Host;

public sealed partial class TepWinUIRenderer
{
    private sealed class SpokenFocus
    {
        /// <summary>The action's place, whether the app wants the view to have the focus, and whether it has it.</summary>
        public int Index;
        public bool Wants, Has;
    }

    private readonly ConditionalWeakTable<UIElement, SpokenFocus> _spokenFocus = new();

    /// <summary>
    /// <c>.accessibilityFocused</c>. The screen readers of Windows follow the keyboard's focus and have none of their own that
    /// a program could move. So the view gets that one, and a text can have it for as long as it does. Where the person
    /// moves on without the keyboard's focus, as over texts in Narrator's scan mode, no program hears of it.
    /// </summary>
    private void SyncScreenReaderFocus(TepWinUIWidgetNode node, UIElement view)
    {
        var index = node.AccessibilityActions?.ToList().FindIndex(a => a.StartsWith("focus:", StringComparison.Ordinal)) ?? -1;
        if (index < 0) return;
        if (!_spokenFocus.TryGetValue(view, out var focus))
        {
            _spokenFocus.Add(view, focus = new());
            var (handle, known) = (node.Handle, focus);
            void Tell()
            {
                // Told a moment after the change, so what counts is where the focus is then.
                if (HasFocusInside(view) == known.Has) return;
                if (known.Has && TepLostFocus.IsAway(view, Tell)) return;
                known.Has = !known.Has;
                known.Wants = known.Has;
                _events.SendAccessibilityAction(handle, known.Index, known.Has);
            }
            view.GotFocus += (_, _) => view.DispatcherQueue.TryEnqueue(Tell);
            view.LostFocus += (_, _) => view.DispatcherQueue.TryEnqueue(Tell);
        }
        focus.Index = index;
        var wants = node.AccessibilityActions![index] == "focus:true";
        if (wants == focus.Wants) return;
        focus.Wants = wants;
        if (!wants)
        {
            if (HasFocusInside(view) && FocusManager.GetFocusedElement(view.XamlRoot) is UIElement focused) GiveUpFocus(focused);
            return;
        }
        // After the update, when all views have come, and what is around this one is in the window.
        view.DispatcherQueue.TryEnqueue(Microsoft.UI.Dispatching.DispatcherQueuePriority.Low, () =>
        {
            if (!focus.Wants || focus.Has) return;
            if (TepWinUIApplication.HasScreenReader && FocusForReading(view)) return;
            // Without a screen reader nothing has its focus.
            focus.Wants = false;
            _events.SendAccessibilityAction(node.Handle, focus.Index, false);
        });
    }

    private static bool FocusForReading(UIElement view)
    {
        if (FirstRead(view) is not { } read) return false;
        if (read.IsTabStop) return read.Focus(FocusState.Programmatic);
        read.IsTabStop = true;
        if (!read.Focus(FocusState.Programmatic))
        {
            read.IsTabStop = false;
            return false;
        }
        void Left(object sender, RoutedEventArgs e)
        {
            if (HasFocus(read)) return;
            read.LostFocus -= Left;
            read.IsTabStop = false;
        }
        read.LostFocus += Left;
        return true;
    }

    /// <summary>The view, or the first in it that a screen reader stops at.</summary>
    private static UIElement? FirstRead(DependencyObject view)
    {
        if (view is UIElement { Visibility: Visibility.Collapsed }) return null;
        if (view is UIElement element && AutomationProperties.GetAccessibilityView(element) != AccessibilityView.Raw &&
            (element is Control { IsTabStop: true, IsEnabled: true } or TextBlock { Text.Length: > 0 } or TepActionHost ||
             AutomationProperties.GetName(element) is { Length: > 0 })) return element;
        for (var i = 0; i < VisualTreeHelper.GetChildrenCount(view); i++)
        {
            if (FirstRead(VisualTreeHelper.GetChild(view, i)) is { } inside) return inside;
        }
        return null;
    }
}
