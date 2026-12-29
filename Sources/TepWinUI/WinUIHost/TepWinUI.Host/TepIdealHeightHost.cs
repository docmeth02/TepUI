using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using TepWinUI.Core;
using Windows.Foundation;

namespace TepWinUI.Host;

/// <summary>
/// Hosts a custom Layout's subview: its content is measured with unbounded height, as when a
/// SwiftUI Layout proposes only a width, so views that fill the space they are offered take
/// their ideal height instead of the height the container was last given. If the layout placed the view with a
/// height, it is laid out in that one then.
/// </summary>
public sealed class TepIdealHeightHost : Grid
{
    private double? _placedHeight;
    private bool _fillsHeight;

    /// <summary>The height that the layout placed the view with, if that isn't its ideal one.</summary>
    public double? PlacedHeight
    {
        get => _placedHeight;
        set { if (_placedHeight != value) { _placedHeight = value; InvalidateMeasure(); } }
    }

    /// <summary>Whether the view takes all the height it is offered.</summary>
    public bool FillsHeight
    {
        get => _fillsHeight;
        set { if (_fillsHeight != value) { _fillsHeight = value; if (_placedHeight is not null) InvalidateMeasure(); } }
    }

    /// <summary>Whether the view takes all the width it is offered.</summary>
    public bool FillsWidth { get; set; }

    private TepAskedSizes? _asked;

    /// <summary>Other sizes that the layout wants to know the view's size for.</summary>
    public TepAskedSizes? Asked
    {
        get => _asked;
        set { if (!Equals(_asked, value)) { _asked = value; InvalidateMeasure(); } }
    }

    /// <summary>Raised with each asked size and the view's size for it, whenever the view is measured.</summary>
    public event Action<(double Width, double Height), Size>? Answered;

    /// <summary>The view's height at this width with no limit.</summary>
    public double IdealHeight { get; private set; }

    /// <summary>How much wider the view would be with no limit to its height, as a square is.</summary>
    public double WidthLostToHeight { get; private set; }

    /// <summary>Raised when <see cref="IdealHeight"/> has changed.</summary>
    public event Action? IdealHeightChanged;

    protected override Size MeasureOverride(Size availableSize)
    {
        var ideal = base.MeasureOverride(new Size(availableSize.Width, double.PositiveInfinity));
        WidthLostToHeight = 0;
        if (Math.Abs(ideal.Height - IdealHeight) >= 0.5)
        {
            IdealHeight = ideal.Height;
            IdealHeightChanged?.Invoke();
        }
        var isAsked = _asked is { Sizes.Count: > 0 } && Answered is not null;
        if (!isAsked && !IsLimited(PlacedHeight)) return ideal;
        // Lines of text, controls and fixed frames aren't cut: they reach past the height, as in a stack.
        var least = this.ChildrenNow().Select(TepStackLayoutPanel.LeastHeight).DefaultIfEmpty(0).Max();
        if (isAsked)
        {
            foreach (var asked in _asked!.Sizes)
            {
                var answer = Take(asked.Width, asked.Height);
                Answered!(asked, new Size(FillsWidth && !double.IsInfinity(asked.Width) ? asked.Width : answer.Width, answer.Height));
            }
        }
        // Last, as the view is arranged in what it was measured with.
        if (!IsLimited(PlacedHeight)) return base.MeasureOverride(new Size(availableSize.Width, double.PositiveInfinity));
        var placed = Take(availableSize.Width, PlacedHeight!.Value);
        WidthLostToHeight = Math.Max(ideal.Width - placed.Width, 0);
        return placed;

        bool IsLimited(double? placed) => placed is { } limit && (FillsHeight || ideal.Height > limit + 0.5);

        Size Take(double width, double offered)
        {
            var height = Math.Max(offered, least);
            var size = base.MeasureOverride(new Size(width, height));
            return new Size(size.Width, FillsHeight ? height : size.Height);
        }
    }
}
