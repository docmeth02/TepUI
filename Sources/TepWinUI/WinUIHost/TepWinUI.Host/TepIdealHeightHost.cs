using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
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

    /// <summary>The view's height at this width with no limit.</summary>
    public double IdealHeight { get; private set; }

    /// <summary>Raised when <see cref="IdealHeight"/> has changed.</summary>
    public event Action? IdealHeightChanged;

    protected override Size MeasureOverride(Size availableSize)
    {
        var ideal = base.MeasureOverride(new Size(availableSize.Width, double.PositiveInfinity));
        if (Math.Abs(ideal.Height - IdealHeight) >= 0.5)
        {
            IdealHeight = ideal.Height;
            IdealHeightChanged?.Invoke();
        }
        if (PlacedHeight is not { } placed || !FillsHeight && ideal.Height <= placed + 0.5) return ideal;
        // Lines of text, controls and fixed frames aren't cut: they reach past the height, as in a stack.
        var height = Math.Max(placed, this.ChildrenNow().Select(TepStackLayoutPanel.LeastHeight).DefaultIfEmpty(0).Max());
        var size = base.MeasureOverride(new Size(availableSize.Width, height));
        return new Size(size.Width, FillsHeight ? height : size.Height);
    }
}
