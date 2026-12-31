using Microsoft.UI.Dispatching;
using Microsoft.UI.Input;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Automation;
using Microsoft.UI.Xaml.Automation.Peers;
using Microsoft.UI.Xaml.Automation.Provider;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Controls.Primitives;
using Microsoft.UI.Xaml.Input;
using Microsoft.UI.Xaml.Media;
using Windows.Foundation;

namespace TepWinUI.Host;

/// <summary>
/// <c>.highPriorityGesture</c>. WinUI tells the innermost view of a press first, and a button is clicked before the
/// views around it hear of the release. So the gesture's host takes the pointer from a button when that is pressed,
/// and presses it itself once the gesture has failed. The gestures of the views inside ask the host.
/// </summary>
internal sealed class TepFirstGesture
{
    /// <summary>How far the pointer may go in a tap or a long press.</summary>
    private const double Still = 10;

    private static readonly DependencyProperty Own =
        DependencyProperty.RegisterAttached("FirstGesture", typeof(object), typeof(TepFirstGesture), new PropertyMetadata(null));

    private readonly FrameworkElement _host;
    private DispatcherQueueTimer? _wait;
    private uint? _pointer;
    private Point _start;
    private UIElement? _button; // that the pointer was taken from
    private bool _hasWon; // since the last press
    private readonly List<Action> _otherwise = new();

    public bool IsOn { get; set; }

    /// <summary>A tap in its place. Returns whether that was the last one the gesture waits for.</summary>
    public Func<Point, bool>? Tapped { get; set; }

    /// <summary>Whether a tap has to wait for another one.</summary>
    public Func<bool> WaitsForMore { get; set; } = () => false;

    /// <summary>How far a drag goes before it is one; null for none.</summary>
    public Func<double?> DragDistance { get; set; } = () => null;

    public Action<string, Point, Point>? Dragged { get; set; }

    private TepFirstGesture(FrameworkElement host)
    {
        _host = host;
        host.AddHandler(UIElement.PointerPressedEvent, new PointerEventHandler((_, e) => Press(e)), handledEventsToo: true);
        host.AddHandler(UIElement.PointerMovedEvent, new PointerEventHandler((_, e) => Move(e)), handledEventsToo: true);
        host.AddHandler(UIElement.PointerReleasedEvent, new PointerEventHandler((_, e) => Release(e)), handledEventsToo: true);
        host.PointerCanceled += (_, e) => Cancel(e);
        host.PointerCaptureLost += (_, e) => Cancel(e);
        host.Unloaded += (_, _) =>
        {
            (_pointer, _button) = (null, null);
            _otherwise.Clear();
            _wait?.Stop();
        };
    }

    public static bool IsOnAt(FrameworkElement host) => host.GetValue(Own) is TepFirstGesture { IsOn: true };

    public static TepFirstGesture On(FrameworkElement host)
    {
        if (host.GetValue(Own) is TepFirstGesture known) return known;
        var made = new TepFirstGesture(host);
        host.SetValue(Own, made);
        return made;
    }

    /// <summary>
    /// For a tap of a view inside: whether a gesture around it goes first. Then <paramref name="act"/> is called if that
    /// fails, and not at all if it has got the touch.
    /// </summary>
    public static bool Precedes(DependencyObject inner, Action act)
    {
        for (var at = VisualTreeHelper.GetParent(inner); at is not null; at = VisualTreeHelper.GetParent(at))
        {
            if (at.GetValue(Own) is not TepFirstGesture { IsOn: true } first) continue;
            if (first._hasWon) return true;
            if (first._wait is not { IsRunning: true }) continue;
            first._otherwise.Add(act);
            return true;
        }
        return false;
    }

    private bool _isDragging;

    private void Press(PointerRoutedEventArgs e)
    {
        var at = e.GetCurrentPoint(_host);
        if (!IsOn || _pointer is not null || at.Properties.IsRightButtonPressed || at.Properties.IsMiddleButtonPressed || at.Properties.IsBarrelButtonPressed) return;
        (_pointer, _start, _hasWon, _isDragging) = (e.Pointer.PointerId, at.Position, false, false);
        _button = Tapped is null && DragDistance() is null ? null : ButtonAt(e.OriginalSource as DependencyObject);
        if (_button is not null && Tapped is not null) Take(e);
        if (DragDistance() is <= 0) Begin(e);
    }

    private void Move(PointerRoutedEventArgs e)
    {
        if (_pointer != e.Pointer.PointerId) return;
        var at = e.GetCurrentPoint(_host).Position;
        if (!_isDragging)
        {
            if (DragDistance() is not { } least) return;
            if (Distance(at) < least)
            {
                // No click any more, though not a drag yet.
                if (_button is not null && Distance(at) > Still) { Take(e); _button = null; }
                return;
            }
            Begin(e);
        }
        Dragged?.Invoke("changed", _start, at);
        e.Handled = true;
    }

    private void Begin(PointerRoutedEventArgs e)
    {
        _isDragging = _hasWon = true;
        _button = null;
        Take(e);
        if (DragDistance() is <= 0) Dragged?.Invoke("changed", _start, _start);
    }

    private void Release(PointerRoutedEventArgs e)
    {
        if (_pointer != e.Pointer.PointerId) return;
        var (at, button, dragged) = (e.GetCurrentPoint(_host).Position, _button, _isDragging);
        (_pointer, _button, _isDragging) = (null, null, false);
        _host.ReleasePointerCapture(e.Pointer);
        if (dragged) { Dragged?.Invoke("ended", _start, at); return; }
        if (Tapped is null || Distance(at) > Still) return;
        if (Tapped(at))
        {
            _hasWon = true;
            _wait?.Stop();
            _otherwise.Clear();
            return;
        }
        if (button is not null) _otherwise.Add(() => PressButton(button));
        if (!WaitsForMore()) return;
        if (_wait is null)
        {
            _wait = _host.DispatcherQueue.CreateTimer();
            _wait.IsRepeating = false;
            _wait.OnTick(() =>
            {
                var acts = _otherwise.ToArray();
                _otherwise.Clear();
                foreach (var act in acts) act();
            });
        }
        _wait.Stop();
        _wait.Interval = TimeSpan.FromMilliseconds(GetDoubleClickTime());
        _wait.Start();
    }

    private void Cancel(PointerRoutedEventArgs e)
    {
        // A control inside that loses the pointer tells of it here too.
        if (_pointer != e.Pointer.PointerId || !ReferenceEquals(e.OriginalSource, _host)) return;
        var dragged = _isDragging;
        (_pointer, _button, _isDragging) = (null, null, false);
        if (dragged) Dragged?.Invoke("cancelled", _start, e.GetCurrentPoint(_host).Position);
    }

    /// <summary>The gesture has the touch from here on; for one that tells the time itself, as a long press does.</summary>
    public void Win(Pointer? pointer, DependencyObject? pressed)
    {
        _hasWon = true;
        if (pointer is not null) Take(pointer, pressed);
    }

    private void Take(PointerRoutedEventArgs e) => Take(e.Pointer, e.OriginalSource as DependencyObject);

    private void Take(Pointer pointer, DependencyObject? pressed)
    {
        for (var at = pressed; at is not null && !ReferenceEquals(at, _host); at = VisualTreeHelper.GetParent(at))
            (at as UIElement)?.ReleasePointerCapture(pointer);
        _host.CapturePointer(pointer);
    }

    private double Distance(Point at) => Math.Sqrt(Math.Pow(at.X - _start.X, 2) + Math.Pow(at.Y - _start.Y, 2));

    private UIElement? ButtonAt(DependencyObject? pressed)
    {
        for (var at = pressed; at is not null && !ReferenceEquals(at, _host); at = VisualTreeHelper.GetParent(at))
            if (at is ButtonBase and not RepeatButton or ToggleSwitch) return (UIElement)at;
        return null;
    }

    private static void PressButton(UIElement button)
    {
        if (button is Control { IsEnabled: false } || FrameworkElementAutomationPeer.CreatePeerForElement(button) is not { } peer) return;
        if (peer.GetPattern(PatternInterface.Toggle) is IToggleProvider toggle) toggle.Toggle();
        else if (peer.GetPattern(PatternInterface.SelectionItem) is ISelectionItemProvider choice) choice.Select();
        else if (peer.GetPattern(PatternInterface.Invoke) is IInvokeProvider pressed) pressed.Invoke();
    }

    [System.Runtime.InteropServices.DllImport("user32.dll")]
    private static extern uint GetDoubleClickTime();
}
