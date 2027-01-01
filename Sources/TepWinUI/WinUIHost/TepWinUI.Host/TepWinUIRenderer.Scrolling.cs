using Microsoft.UI.Dispatching;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Media;
using Windows.Foundation;

namespace TepWinUI.Host;

// ScrollViewReader.scrollTo and .scrollPosition: the app says which widget to show.
public sealed partial class TepWinUIRenderer
{
    private readonly List<(ulong Handle, double? X, double? Y, bool OnlyClosest)> _pendingScrolls = new();
    private int _scrollsAskedFor;
    /// <summary>The number of the newest scroll that each scroll view has done: an older one that had to wait doesn't undo it.</summary>
    private readonly System.Runtime.CompilerServices.ConditionalWeakTable<ScrollViewer, System.Runtime.CompilerServices.StrongBox<int>> _newestScrolls = new();

    /// <summary>Where a scroll view starts and stays (.defaultScrollAnchor), until someone scrolls away.</summary>
    private sealed class ScrollHold
    {
        public double? X, Y;
        /// <summary>Where it starts, if that isn't where it stays (.sizeChanges); null once it has.</summary>
        public (double X, double Y)? Start;
        public bool IsAtX = true, IsAtY = true;
        /// <summary>Asked for, but not shown yet: the view is not where it will be.</summary>
        public bool IsMoving;
    }

    private readonly System.Runtime.CompilerServices.ConditionalWeakTable<ScrollViewer, ScrollHold> _scrollHolds = new();

    /// <summary>
    /// <c>scrollDisabled</c>: the wheel, touch, keys and bars do nothing. The content keeps its room,
    /// and the app can still scroll it.
    /// </summary>
    private static void DisableScrolling(ScrollViewer scroller)
    {
        (scroller.HorizontalScrollMode, scroller.VerticalScrollMode) = (ScrollMode.Disabled, ScrollMode.Disabled);
        if (scroller.HorizontalScrollBarVisibility == ScrollBarVisibility.Auto) scroller.HorizontalScrollBarVisibility = ScrollBarVisibility.Hidden;
        if (scroller.VerticalScrollBarVisibility == ScrollBarVisibility.Auto) scroller.VerticalScrollBarVisibility = ScrollBarVisibility.Hidden;
    }

    private void HoldScroll(ScrollViewer scroller, double? startX, double? startY, double? heldX, double? heldY)
    {
        var (x, y) = (heldX ?? startX, heldY ?? startY);
        if (_scrollHolds.TryGetValue(scroller, out var known))
        {
            (known.X, known.Y) = (x, y);
            return;
        }
        if (x is null && y is null) return;
        var hold = new ScrollHold { X = x, Y = y, Start = heldX is null && heldY is null ? null : (startX ?? 0, startY ?? 0) };
        _scrollHolds.Add(scroller, hold);
        // These change with the content's size as well as the view's own.
        scroller.RegisterPropertyChangedCallback(ScrollViewer.ScrollableHeightProperty, (_, _) => Queue());
        scroller.RegisterPropertyChangedCallback(ScrollViewer.ScrollableWidthProperty, (_, _) => Queue());
        if (hold.Start is not null) scroller.SizeChanged += (_, _) => Queue(); // content that fits changes neither
        scroller.ViewChanged += (_, e) =>
        {
            if (hold.IsMoving)
            {
                if (!e.IsIntermediate) hold.IsMoving = false;
                return;
            }
            hold.IsAtX = hold.X is not { } atX || Math.Abs(scroller.HorizontalOffset - scroller.ScrollableWidth * atX) <= 2;
            hold.IsAtY = hold.Y is not { } atY || Math.Abs(scroller.VerticalOffset - scroller.ScrollableHeight * atY) <= 2;
        };
        Queue();

        // Out of the layout pass, which the view cannot be moved in.
        void Queue() => scroller.DispatcherQueue.Enqueue(() =>
        {
            if (hold.Start is { } start)
            {
                if (scroller.ViewportHeight <= 0 || scroller.ViewportWidth <= 0) return; // not laid out yet
                hold.Start = null;
                var (left, top) = (scroller.ScrollableWidth * start.X, scroller.ScrollableHeight * start.Y);
                hold.IsAtX = hold.X is not { } heldAtX || Math.Abs(left - scroller.ScrollableWidth * heldAtX) <= 2;
                hold.IsAtY = hold.Y is not { } heldAtY || Math.Abs(top - scroller.ScrollableHeight * heldAtY) <= 2;
                if (Math.Abs(scroller.HorizontalOffset - left) >= 0.5 || Math.Abs(scroller.VerticalOffset - top) >= 0.5)
                    hold.IsMoving = scroller.ChangeView(left, top, null, disableAnimation: true);
                return;
            }
            double? toX = hold.IsAtX && hold.X is { } atX ? scroller.ScrollableWidth * atX : null;
            double? toY = hold.IsAtY && hold.Y is { } atY ? scroller.ScrollableHeight * atY : null;
            var isThere = (toX is not { } x || Math.Abs(scroller.HorizontalOffset - x) < 0.5)
                && (toY is not { } y || Math.Abs(scroller.VerticalOffset - y) < 0.5);
            if (!isThere) hold.IsMoving = scroller.ChangeView(toX, toY, null, disableAnimation: true);
        });
    }

    /// <summary>After a batch, in which the widget to scroll to may have been made.</summary>
    private void PerformScrolls()
    {
        if (_pendingScrolls.Count == 0) return;
        var scrolls = _pendingScrolls.ToList();
        _pendingScrolls.Clear();
        foreach (var (handle, x, y, onlyClosest) in scrolls)
        {
            if (!_elements.TryGetValue(handle, out var target) || target is not FrameworkElement element) continue;
            var number = ++_scrollsAskedFor;
            if (!element.IsLoaded && element.XamlRoot is null)
            {
                // Asked for before the first layout (.onAppear).
                element.Loaded += OnLoaded;
                void OnLoaded(object sender, RoutedEventArgs e)
                {
                    element.Loaded -= OnLoaded;
                    element.DispatcherQueue.Enqueue(() => ScrollTo(element, number, x, y, onlyClosest, animated: false));
                }
                continue;
            }
            ScrollTo(element, number, x, y, onlyClosest, animated: _store.BatchAnimationName is not null);
        }
    }

    private void ScrollTo(FrameworkElement element, int number, double? x, double? y, bool onlyClosest, bool animated)
    {
        element.UpdateLayout();
        if (LazyPanelAround(element) is not { } panel)
        {
            ScrollIntoView(element, number, x, y, onlyClosest, animated);
            return;
        }
        // Measures the rows just built, so the space before them has its height before the list
        // scrolls. It jumps: the rows on the way there are not built.
        foreach (var group in _lazyPlaceholders.Values.Where(p => ReferenceEquals(p.Element.Parent, panel)).GroupBy(p => p.Rows.Group).ToList())
        {
            LayOutLazyRows(panel, group.FirstOrDefault(p => p.Rows.IsLeading).Element, group.FirstOrDefault(p => !p.Rows.IsLeading).Element, group.First().Rows);
        }
        ScrollIntoView(element, number, x, y, onlyClosest, animated: false);
        // The list then builds the rows around it, which are not all as tall as estimated.
        element.DispatcherQueue.Enqueue(DispatcherQueuePriority.Low, () =>
        {
            if (element.XamlRoot is not null) ScrollIntoView(element, number, x, y, onlyClosest, animated: false);
        });
    }

    /// <summary>The panel of a lazily built list that the element is in, if any.</summary>
    private Panel? LazyPanelAround(DependencyObject element)
    {
        if (_lazyPlaceholders.Count == 0) return null;
        for (var at = VisualTreeHelper.GetParent(element); at is not null; at = VisualTreeHelper.GetParent(at))
        {
            if (at is Panel panel && _lazyPlaceholders.Values.Any(p => ReferenceEquals(p.Element.Parent, panel))) return panel;
        }
        return null;
    }

    /// <summary>
    /// Scrolls the closest scroll view, and those around it if that doesn't show the element yet, except for those that something asked for later
    /// has scrolled already.
    /// </summary>
    private void ScrollIntoView(FrameworkElement element, int number, double? x, double? y, bool onlyClosest, bool animated)
    {
        element.UpdateLayout();
        // Where the element is once the scrolling so far has ended.
        var pending = new Point();
        for (var at = VisualTreeHelper.GetParent(element); at is not null; at = VisualTreeHelper.GetParent(at))
        {
            if (at is not ScrollViewer { Content: UIElement content } scroller || VisualTreeHelper.GetParent(content) is not UIElement viewport) continue;
            var newest = _newestScrolls.GetOrCreateValue(scroller);
            if (newest.Value > number)
            {
                if (onlyClosest) break;
                (x, y) = (null, null); // the anchor is for the closest one
                continue;
            }
            newest.Value = number;
            // A view's padding is its element's margin.
            var pad = element.Margin;
            var bounds = element.TransformToVisual(viewport).TransformBounds(new Rect(
                -pad.Left, -pad.Top,
                Math.Max(0, element.ActualWidth + pad.Left + pad.Right), Math.Max(0, element.ActualHeight + pad.Top + pad.Bottom)));
            // A view that was just moved has its new offset at once, but its content is where it was until the next frame.
            var place = content.TransformToVisual(viewport).TransformBounds(new Rect(0, 0, content.RenderSize.Width, content.RenderSize.Height));
            var margin = (content as FrameworkElement)?.Margin ?? default;
            var shownX = scroller.ScrollableWidth > 0 ? margin.Left - place.X : scroller.HorizontalOffset;
            var shownY = scroller.ScrollableHeight > 0 ? margin.Top - place.Y : scroller.VerticalOffset;
            var left = Offset(scroller.HorizontalOffset, bounds.X + pending.X + shownX - scroller.HorizontalOffset, bounds.Width, scroller.ViewportWidth, scroller.ScrollableWidth, x);
            var top = Offset(scroller.VerticalOffset, bounds.Y + pending.Y + shownY - scroller.VerticalOffset, bounds.Height, scroller.ViewportHeight, scroller.ScrollableHeight, y);
            pending = new Point(pending.X + shownX - left, pending.Y + shownY - top);
            var isMoving = scroller.ChangeView(left, top, null, disableAnimation: !animated);
            if (_scrollHolds.TryGetValue(scroller, out var hold) && scroller.ViewportHeight > 0)
            {
                // At once: content that grows before the view has moved would pull it back.
                hold.Start = null;
                hold.IsAtX = hold.X is not { } atX || Math.Abs(left - scroller.ScrollableWidth * atX) <= 2;
                hold.IsAtY = hold.Y is not { } atY || Math.Abs(top - scroller.ScrollableHeight * atY) <= 2;
                hold.IsMoving = isMoving;
            }
            if (onlyClosest) break;
            (x, y) = (null, null);
        }
        if (!animated) element.UpdateLayout();

        static double Offset(double current, double start, double length, double viewport, double scrollable, double? anchor)
        {
            var wanted = anchor is double a ? current + start + a * (length - viewport)
                : start < 0 || length > viewport ? current + start
                : start + length > viewport ? current + start + length - viewport
                : current;
            return Math.Clamp(wanted, 0, Math.Max(0, scrollable));
        }
    }
}
