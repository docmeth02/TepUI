using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using TepWinUI.Core;
using Windows.Foundation;

namespace TepWinUI.Host;

/// <summary>
/// The container of a custom Layout, which says itself where its views are. One that asks for the height it is
/// offered hears it from here, and is as high as it answered: its views alone would make the container as high
/// as the lowest of them reaches.
/// </summary>
internal sealed class TepLayoutPanel : TepLayersPanel
{
    private TepLayoutHeights? _heights;
    private double _offered = double.NaN;

    /// <summary>Null for a layout that has the same height whatever it is offered.</summary>
    public TepLayoutHeights? Heights
    {
        get => _heights;
        set
        {
            if (_heights == value) return;
            _heights = value;
            if (value is null) _offered = double.NaN;
            InvalidateMeasure();
        }
    }

    private double? _wantedWidth;

    /// <summary>
    /// How much width the layout can use, if it said so: it takes that where there is room. Its views alone would keep
    /// it as narrow as they were last placed.
    /// </summary>
    public double? WantedWidth
    {
        get => _wantedWidth;
        set { if (_wantedWidth != value) { _wantedWidth = value; InvalidateMeasure(); } }
    }

    private double WidthIn(double available, double views) =>
        _wantedWidth is { } wanted ? Math.Max(views, Math.Min(available, wanted)) : views;

    /// <summary>The height this was last offered, rounded; 0 if it is unlimited. Null if the layout doesn't ask.</summary>
    public double? OfferedHeight => double.IsNaN(_offered) ? null : _offered;

    /// <summary>Raised when <see cref="OfferedHeight"/> has changed.</summary>
    public event Action? OfferChanged;

    protected override Size MeasureOverride(Size availableSize)
    {
        if (_heights is not { } heights)
        {
            var size = base.MeasureOverride(availableSize);
            return new Size(WidthIn(availableSize.Width, size.Width), size.Height);
        }
        var isUnlimited = double.IsInfinity(availableSize.Height);
        var offered = isUnlimited ? 0 : Math.Max(1, Math.Round(availableSize.Height));
        if (offered != _offered)
        {
            _offered = offered;
            OfferChanged?.Invoke();
        }
        var width = base.MeasureOverride(new Size(availableSize.Width, double.PositiveInfinity)).Width;
        width = WidthIn(availableSize.Width, width);
        return new Size(width, isUnlimited ? heights.For(double.PositiveInfinity) : Math.Min(availableSize.Height, heights.For(offered)));
    }

    protected override Size ArrangeOverride(Size finalSize)
    {
        if (_heights is null) return base.ArrangeOverride(finalSize);
        // A view can reach past the layout. WinUI cuts off what is higher than its place.
        foreach (var view in this.ChildrenNow())
            view.Arrange(new Rect(0, 0, finalSize.Width, Math.Max(finalSize.Height, view.DesiredSize.Height)));
        return finalSize;
    }
}
