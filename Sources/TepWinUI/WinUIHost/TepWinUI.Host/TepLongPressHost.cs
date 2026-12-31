using System.Runtime.CompilerServices;
using Microsoft.UI.Dispatching;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Controls.Primitives;
using Microsoft.UI.Xaml.Input;
using Microsoft.UI.Xaml.Media;
using TepWinUI.Core;
using Windows.Foundation;

namespace TepWinUI.Host;

/// <summary>
/// Container for a SwiftUI <c>onLongPressGesture</c>: the left button, a finger or a pen stays down
/// in one place for a time. Hit-testable over its whole area.
/// </summary>
public sealed class TepLongPressHost : Grid
{
    /// <summary>How far the pointer may go meanwhile, as in SwiftUI.</summary>
    private const double MaximumDistance = 10;

    private readonly Action _onLongPress;
    private readonly Action<bool> _onPressingChanged;
    private DispatcherQueueTimer? _timer;
    private Point? _start;
    private (Pointer Pointer, DependencyObject? Source)? _pressed;

    /// <summary>Set for <c>.highPriorityGesture</c>: it takes the touch from the controls inside once it was long enough.</summary>
    internal TepFirstGesture? First { get; set; }

    public TepLongPressHost(Action onLongPress, Action<bool> onPressingChanged)
    {
        (_onLongPress, _onPressingChanged) = (onLongPress, onPressingChanged);
        Background = new SolidColorBrush(Microsoft.UI.Colors.Transparent); // transparent but hit-testable
        IsHoldingEnabled = false; // else a finger that stays also opens a menu
        void Hear(RoutedEvent what, Action<PointerRoutedEventArgs> act) => AddHandler(what, new PointerEventHandler((_, e) =>
        {
            if (!e.Handled || First is not null) act(e); // a control inside has handled it
        }), handledEventsToo: true);
        Hear(PointerPressedEvent, e =>
        {
            var point = e.GetCurrentPoint(this);
            if (point.Properties.IsRightButtonPressed || point.Properties.IsMiddleButtonPressed) return;
            _pressed = (e.Pointer, e.OriginalSource as DependencyObject);
            Begin(point.Position);
        });
        Hear(PointerMovedEvent, e => Move(e.GetCurrentPoint(this).Position));
        Hear(PointerReleasedEvent, _ => End());
        PointerExited += (_, _) => End();
        PointerCanceled += (_, _) => End();
        PointerCaptureLost += (_, e) =>
        {
            if (First is null || ReferenceEquals(e.OriginalSource, this)) End(); // else it was taken from a control inside
        };
        Unloaded += (_, _) => End();
    }

    /// <summary>For how long, in seconds.</summary>
    public double Duration { get; set; } = 0.5;

    public void Begin(Point at)
    {
        End();
        _start = at;
        _onPressingChanged(true);
        _timer ??= NewTimer();
        _timer.Interval = TimeSpan.FromSeconds(Math.Max(0, Duration));
        _timer.Start();
    }

    public void Move(Point to)
    {
        if (_start is { } start && Math.Max(Math.Abs(to.X - start.X), Math.Abs(to.Y - start.Y)) > MaximumDistance) End();
    }

    /// <summary>The pointer is up, or no longer in its place.</summary>
    public void End()
    {
        if (_start is null) return;
        _start = null;
        _timer?.Stop();
        _onPressingChanged(false);
    }

    private DispatcherQueueTimer NewTimer()
    {
        var timer = DispatcherQueue.CreateTimer();
        timer.IsRepeating = false;
        timer.OnTick(() =>
        {
            if (_start is null) return;
            if (First is { } first) first.Win(_pressed?.Pointer, _pressed?.Source);
            _onLongPress();
        });
        return timer;
    }
}

public sealed partial class TepWinUIRenderer
{
    private FrameworkElement CreateLongPressHost(ulong handle) => new TepLongPressHost(
        () => _events.SendLongPress(handle),
        isPressed => TellPress(handle, isPressed));

    private void TellPress(ulong handle, bool isPressed)
    {
        if (!_store.Nodes.TryGetValue(handle, out var node) || !node.TracksPresses) return;
        // A pressed button that the app disables is let go in the middle of the app's update.
        if (_isApplyingProperties) DispatcherQueue.GetForCurrentThread().Enqueue(() => _events.SendBoolChanged(handle, isPressed));
        else _events.SendBoolChanged(handle, isPressed);
    }

    /// <summary>A button of an app's own style is told when it is held down, with the mouse, a finger or the space bar.</summary>
    private void TellPresses(ButtonBase button, ulong handle) =>
        button.RegisterPropertyChangedCallback(ButtonBase.IsPressedProperty, (_, _) => TellPress(handle, button.IsPressed));

    /// <summary>The controls that got the focus because the app asked for it, or has heard that they have it.</summary>
    private readonly ConditionalWeakTable<UIElement, object> _focused = new();

    /// <summary>
    /// <c>.focused</c> and <c>.searchFocused</c>. Only a change of what the app says moves the focus: a control
    /// that lost it, for example to a suggestion that is clicked, doesn't take it back with the next update, and
    /// one that the app never said this of keeps the focus that the person gave it.
    /// </summary>
    private void SyncFocus(UIElement control, bool isFocused)
    {
        var has = HoldsFocus(control);
        if (isFocused)
        {
            if (_focused.TryGetValue(control, out _)) return;
            if (has || control.Focus(FocusState.Programmatic)) _focused.Add(control, control);
            // One that isn't on the screen yet can't have it, so it is asked again.
            else if (control is FrameworkElement { IsLoaded: false } coming && _awaited.TryAdd(coming, coming)) coming.Loaded += OnAwaitedLoaded;
        }
        else
        {
            if (control is FrameworkElement awaited && _awaited.Remove(awaited)) awaited.Loaded -= OnAwaitedLoaded;
            if (_focused.Remove(control) && has) GiveUpFocus(control);
        }
    }

    /// <summary>The views that get the focus when they are on the screen. Until then a window gives it to its first one.</summary>
    private readonly ConditionalWeakTable<FrameworkElement, object> _awaited = new();

    private void OnAwaitedLoaded(object sender, RoutedEventArgs e)
    {
        var view = (FrameworkElement)sender;
        view.Loaded -= OnAwaitedLoaded;
        if (_awaited.Remove(view)) SyncFocus(view, isFocused: true);
    }

    /// <summary>
    /// A text field that is disabled loses the focus and doesn't get it back when it is enabled, and so does any
    /// control that the app says has it: its state becomes false. Others keep it, see <see cref="TepLostFocus"/>.
    /// </summary>
    private void SyncEnabled(Control control, TepWinUIWidgetNode node)
    {
        var tellsItself = control is TextBox or PasswordBox or RichEditBox or AutoSuggestBox;
        if (node.IsDisabled && control.IsEnabled && (tellsItself || node.IsFocused) && HoldsFocus(control))
        {
            GiveUpFocus(control);
            if (!tellsItself && !HoldsFocus(control)) control.DispatcherQueue.Enqueue(() => _events.SendFocusChanged(node.Handle, false));
        }
        control.IsEnabled = !node.IsDisabled;
    }

    private static bool HasFocus(UIElement control) => control.FocusState != FocusState.Unfocused
        || (control is AutoSuggestBox box && FieldIn(box) is { FocusState: not FocusState.Unfocused });

    /// <summary>WinUI can't take the focus from a control, only give it to another: here to one around it.</summary>
    private static void GiveUpFocus(UIElement control)
    {
        for (var parent = VisualTreeHelper.GetParent(control); parent is not null; parent = VisualTreeHelper.GetParent(parent))
        {
            if (parent is not UIElement around || parent is TextBox or AutoSuggestBox or ButtonBase) continue;
            var (wasStop, hadVisuals) = (around.IsTabStop, around.UseSystemFocusVisuals);
            (around.IsTabStop, around.UseSystemFocusVisuals) = (true, false);
            var moved = around.Focus(FocusState.Programmatic);
            (around.IsTabStop, around.UseSystemFocusVisuals) = (wasStop, hadVisuals);
            if (moved) return;
        }
    }
}
