using Microsoft.UI.Input;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Input;
using Windows.Foundation;

namespace TepWinUI.Host;

/// <summary>
/// Views side by side, or one above the other, with a line between each two that the pointer drags.
/// At first they share the room equally, within their least and greatest lengths.
/// </summary>
internal sealed class TepSplitPanel : Panel
{
    private const double Line = 1, Reach = 8;

    private readonly bool _isRow;
    private readonly List<FrameworkElement> _parts = new();
    private readonly List<Handle> _handles = new();
    /// <summary>What a drag made of each part's length. They share a new room in the same proportions.</summary>
    private readonly Dictionary<FrameworkElement, double> _dragged = new();
    private double[] _lengths = Array.Empty<double>();

    public TepSplitPanel(Orientation orientation) => _isRow = orientation == Orientation.Horizontal;

    public void SetParts(IReadOnlyList<UIElement> parts, Action<UIElement> detach)
    {
        var views = parts.OfType<FrameworkElement>().ToList();
        if (views.SequenceEqual(_parts)) return;
        foreach (var gone in _parts.Except(views)) { Children.Remove(gone); _dragged.Remove(gone); }
        foreach (var added in views.Except(_parts)) { detach(added); Children.Add(added); }
        _parts.Clear();
        _parts.AddRange(views);
        while (_handles.Count > Math.Max(0, _parts.Count - 1))
        {
            Children.Remove(_handles[^1]);
            _handles.RemoveAt(_handles.Count - 1);
        }
        while (_handles.Count < _parts.Count - 1)
        {
            var index = _handles.Count;
            var handle = new Handle(_isRow, by => Drag(index, by));
            Canvas.SetZIndex(handle, 1);
            _handles.Add(handle);
            Children.Add(handle);
        }
        InvalidateMeasure();
    }

    private double Main(Size size) => _isRow ? size.Width : size.Height;
    private double Cross(Size size) => _isRow ? size.Height : size.Width;
    private Size MakeSize(double main, double cross) => _isRow ? new(main, cross) : new(cross, main);
    private double Least(FrameworkElement part) => Fixed(part) ?? (_isRow ? part.MinWidth : part.MinHeight);
    private double Most(FrameworkElement part) => Fixed(part) ?? (_isRow ? part.MaxWidth : part.MaxHeight);
    private double? Fixed(FrameworkElement part) => (_isRow ? part.Width : part.Height) is var own && double.IsNaN(own) ? null : own;

    /// <summary>Shares the room by weight. A part that would be shorter than its least or longer than its greatest length gets that.</summary>
    private double[] Share(double room)
    {
        var lengths = new double[_parts.Count];
        var weights = _parts.Select(p => _dragged.TryGetValue(p, out var length) ? Math.Max(length, 0.001) : double.NaN).ToArray();
        var known = weights.Where(w => !double.IsNaN(w)).DefaultIfEmpty(1).Average();
        for (var i = 0; i < weights.Length; i++) if (double.IsNaN(weights[i])) weights[i] = known;
        var open = Enumerable.Range(0, _parts.Count).ToList();
        while (open.Count > 0)
        {
            var unit = Math.Max(0, room) / open.Sum(i => weights[i]);
            var tooShort = open.Where(i => unit * weights[i] < Least(_parts[i])).ToList();
            var settled = tooShort.Count > 0 ? tooShort : open.Where(i => unit * weights[i] > Most(_parts[i])).ToList();
            if (settled.Count == 0)
            {
                foreach (var i in open) lengths[i] = unit * weights[i];
                break;
            }
            foreach (var i in settled)
            {
                lengths[i] = tooShort.Count > 0 ? Least(_parts[i]) : Most(_parts[i]);
                room -= lengths[i];
                open.Remove(i);
            }
        }
        return lengths;
    }

    private void Drag(int index, double by)
    {
        if (index + 1 >= _lengths.Length) return;
        var (before, after) = (_parts[index], _parts[index + 1]);
        var (first, second) = (_lengths[index], _lengths[index + 1]);
        by = Math.Min(by, Math.Min(Most(before) - first, second - Least(after)));
        by = Math.Max(by, Math.Max(Least(before) - first, second - Most(after)));
        for (var i = 0; i < _parts.Count; i++) _dragged[_parts[i]] = _lengths[i];
        _dragged[before] = first + by;
        _dragged[after] = second - by;
        InvalidateMeasure();
    }

    protected override Size MeasureOverride(Size availableSize)
    {
        var (main, cross) = (Main(availableSize), Cross(availableSize));
        var lines = Line * _handles.Count;
        if (double.IsInfinity(main))
        {
            foreach (var part in _parts) part.Measure(availableSize);
            main = _parts.Sum(p => Main(p.DesiredSize)) + lines;
        }
        _lengths = Share(main - lines);
        for (var i = 0; i < _parts.Count; i++) _parts[i].Measure(MakeSize(_lengths[i], cross));
        foreach (var handle in _handles) handle.Measure(MakeSize(Reach, cross));
        return MakeSize(main, double.IsInfinity(cross) ? _parts.Select(p => Cross(p.DesiredSize)).DefaultIfEmpty(0).Max() : cross);
    }

    protected override Size ArrangeOverride(Size finalSize)
    {
        _lengths = Share(Main(finalSize) - Line * _handles.Count);
        double at = 0;
        Rect Place(double start, double length) => _isRow ? new(start, 0, length, finalSize.Height) : new(0, start, finalSize.Width, length);
        for (var i = 0; i < _parts.Count; i++)
        {
            _parts[i].Arrange(Place(at, _lengths[i]));
            at += _lengths[i];
            if (i < _handles.Count) _handles[i].Arrange(Place(at + Line / 2 - Reach / 2, Reach));
            at += Line;
        }
        return finalSize;
    }

    /// <summary>The line between two parts, in the middle of what the pointer can take hold of.</summary>
    private sealed class Handle : Grid
    {
        private readonly bool _isRow;
        private double? _last;

        public Handle(bool isRow, Action<double> drag)
        {
            _isRow = isRow;
            Background = new Microsoft.UI.Xaml.Media.SolidColorBrush(Microsoft.UI.Colors.Transparent);
            ProtectedCursor = InputSystemCursor.Create(isRow ? InputSystemCursorShape.SizeWestEast : InputSystemCursorShape.SizeNorthSouth);
            var line = TepWinUIRenderer.ThemedBorder("DividerStrokeColorDefaultBrush");
            line.IsHitTestVisible = false;
            if (isRow) { line.Width = Line; line.HorizontalAlignment = HorizontalAlignment.Center; }
            else { line.Height = Line; line.VerticalAlignment = VerticalAlignment.Center; }
            Children.Add(line);
            PointerPressed += (_, e) => { if (CapturePointer(e.Pointer)) { _last = At(e); e.Handled = true; } };
            PointerMoved += (_, e) =>
            {
                if (_last is not { } last) return;
                var now = At(e);
                _last = now;
                drag(now - last);
                e.Handled = true;
            };
            PointerReleased += (_, e) => { _last = null; ReleasePointerCapture(e.Pointer); };
            PointerCaptureLost += (_, _) => _last = null;
        }

        private double At(PointerRoutedEventArgs e)
        {
            var point = e.GetCurrentPoint(XamlRoot?.Content).Position;
            return _isRow ? point.X : point.Y;
        }
    }
}
