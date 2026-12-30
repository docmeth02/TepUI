using System.Runtime.CompilerServices;
using Microsoft.UI.Composition;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Hosting;
using Microsoft.UI.Xaml.Media;
using Windows.Foundation;

namespace TepWinUI.Host;

/// <summary>What a view is in the stack of a section. The pinned ones stay in view while the scroll view shows any of the section.</summary>
public enum TepPin { None, Header, Footer, PinnedHeader, PinnedFooter }

// pinnedViews: a header stays at the start of the scroll view until the end of its rows pushes it out, a footer at
// its end from the start of its rows on (measured with Apple's).
public sealed partial class TepStackLayoutPanel
{
    public static readonly DependencyProperty PinProperty = DependencyProperty.RegisterAttached(
        "Pin", typeof(TepPin), typeof(TepStackLayoutPanel), new PropertyMetadata(TepPin.None));

    public static TepPin GetPin(UIElement element) => (TepPin)element.GetValue(PinProperty);

    private static bool IsPinned(UIElement element) => GetPin(element) is TepPin.PinnedHeader or TepPin.PinnedFooter;

    public static void SetPin(UIElement element, TepPin value)
    {
        if (GetPin(element) == value) return;
        element.SetValue(PinProperty, value);
        Canvas.SetZIndex(element, IsPinned(element) ? 1 : 0);
        if (element is not FrameworkElement view) return;
        view.Loaded -= OnPinLoaded;
        if (IsPinned(view)) view.Loaded += OnPinLoaded;
        if (view.IsLoaded && IsPinned(view)) (view.Parent as TepStackLayoutPanel)?.WatchPins();
    }

    private static void OnPinLoaded(object sender, RoutedEventArgs e) => ((sender as FrameworkElement)?.Parent as TepStackLayoutPanel)?.WatchPins();

    /// <summary>
    /// What the compositor moves the view by as it scrolls, without waiting for this thread. Clicks and Narrator find
    /// the view where it shows.
    /// </summary>
    private sealed class Pinned
    {
        public CompositionPropertySet? Values;
        public ScrollViewer? Scroller;
        public (double Start, double Room, double Page) Known;
    }

    private readonly ConditionalWeakTable<UIElement, Pinned> _pinned = new();
    private bool _watchesPins;

    private void WatchPins()
    {
        if (!_watchesPins)
        {
            _watchesPins = true;
            // Also when the section moves in the scroll view, as when something above it gets longer.
            EffectiveViewportChanged += (_, _) => MovePins();
            SizeChanged += (_, _) => MovePins();
        }
        MovePins();
    }

    private void MovePins()
    {
        var pins = Children.Where(IsPinned).Cast<FrameworkElement>().ToList();
        if (pins.Count == 0 || XamlRoot is null || ScrollerAlong() is not { } scroller) return;
        if (scroller.Content is not UIElement content || VisualTreeHelper.GetParent(content) is not UIElement port) return;
        var offset = IsVertical ? scroller.VerticalOffset : scroller.HorizontalOffset;
        var page = IsVertical ? scroller.ViewportHeight : scroller.ViewportWidth;
        var origin = TransformToVisual(port).TransformPoint(new Point(0, 0));
        // From the right, WinUI counts the offset from there too; the point is counted from the left.
        var isMirrored = !IsVertical && FlowDirection == FlowDirection.RightToLeft;
        var own = (IsVertical ? origin.Y : isMirrored && port is FrameworkElement { FlowDirection: FlowDirection.LeftToRight } ? page - origin.X : origin.X) + offset;
        double Length(FrameworkElement view) => IsVertical ? view.ActualHeight : view.ActualWidth;
        double Place(FrameworkElement view) => IsVertical ? view.ActualOffset.Y : view.ActualOffset.X;
        var visible = Children.OfType<FrameworkElement>().Where(c => c.Visibility == Visibility.Visible).ToList();
        foreach (var view in pins)
        {
            var isHeader = GetPin(view) == TepPin.PinnedHeader;
            var rows = visible.Where(c => GetPin(c) == TepPin.None).ToList();
            var room = rows.Count == 0 ? 0 : isHeader ? rows.Max(r => Place(r) + Length(r)) - Place(view) - Length(view) : Place(view) - rows.Min(Place);
            room = Math.Max(0, room);
            var start = own + Place(view);
            if (isMirrored)
            {
                // The compositor counts from the left.
                var shift = isHeader ? Math.Clamp(offset - start, 0, room) : Math.Clamp(offset + page - start - Length(view), -room, 0);
                view.RenderTransform = new TranslateTransform { X = shift };
                continue;
            }
            var pin = _pinned.GetOrCreateValue(view);
            if (pin.Scroller != scroller) Follow(view, pin, scroller, isHeader);
            var known = (isHeader ? start : start + Length(view), room, page);
            if (pin.Known != known)
            {
                pin.Known = known;
                pin.Values!.InsertScalar("Start", (float)known.Item1);
                pin.Values.InsertScalar("Room", (float)room);
                pin.Values.InsertScalar("Page", (float)page);
            }
        }
    }

    private void Follow(UIElement view, Pinned pin, ScrollViewer scroller, bool isHeader)
    {
        ElementCompositionPreview.SetIsTranslationEnabled(view, true);
        var visual = ElementCompositionPreview.GetElementVisual(view);
        if (pin.Values is null)
        {
            pin.Values = visual.Compositor.CreatePropertySet();
            foreach (var name in new[] { "Start", "Room", "Page" }) pin.Values.InsertScalar(name, 0);
        }
        pin.Scroller = scroller;
        var axis = IsVertical ? "Y" : "X";
        var follow = visual.Compositor.CreateExpressionAnimation(isHeader
            ? $"Clamp(-s.Translation.{axis} - p.Start, 0, p.Room)"
            : $"Clamp(p.Page - s.Translation.{axis} - p.Start, -p.Room, 0)");
        follow.SetReferenceParameter("s", ElementCompositionPreview.GetScrollViewerManipulationPropertySet(scroller));
        follow.SetReferenceParameter("p", pin.Values);
        visual.StartAnimation($"Translation.{axis}", follow);
    }

    private ScrollViewer? ScrollerAlong()
    {
        for (var at = VisualTreeHelper.GetParent(this); at is not null; at = VisualTreeHelper.GetParent(at))
        {
            // By its bar: the mode is also off where the app has disabled scrolling.
            if (at is ScrollViewer s && (IsVertical ? s.VerticalScrollBarVisibility : s.HorizontalScrollBarVisibility) != ScrollBarVisibility.Disabled) return s;
        }
        return null;
    }
}
