using Microsoft.UI.Xaml.Controls;
using Windows.Foundation;

namespace TepWinUI.Host;

/// <summary>
/// Hosts a ViewThatFits: reports the size its parent offers it (the proposal SwiftUI decides from), rounded, whenever
/// that size changes. If not even the last view fits, that one reaches past the host; WinUI would cut it off.
/// </summary>
public sealed class TepProposalHost : Grid
{
    private Size? _reported;

    /// <summary>Raised with the newly offered size. Its height is 0 if it is unlimited. An unlimited width isn't reported.</summary>
    public event Action<Size>? ProposalChanged;

    protected override Size MeasureOverride(Size availableSize)
    {
        if (!double.IsInfinity(availableSize.Width))
        {
            var offered = new Size(Math.Round(availableSize.Width), double.IsInfinity(availableSize.Height) ? 0 : Math.Round(availableSize.Height));
            if (offered != _reported)
            {
                _reported = offered;
                ProposalChanged?.Invoke(offered);
            }
        }
        var size = base.MeasureOverride(availableSize);
        foreach (var child in this.ChildrenNow())
        {
            var least = TepModifiedViewPanel.Fixed(child);
            if (least.Width > availableSize.Width + 0.5 || least.Height > availableSize.Height + 0.5)
                child.Measure(new Size(Math.Max(availableSize.Width, least.Width), Math.Max(availableSize.Height, least.Height)));
        }
        return size;
    }

    protected override Size ArrangeOverride(Size finalSize)
    {
        var (x, y) = (TepModifiedViewPanel.Fraction(HorizontalAlignment), TepModifiedViewPanel.Fraction(VerticalAlignment));
        foreach (var child in this.ChildrenNow())
        {
            double width = Math.Max(finalSize.Width, child.DesiredSize.Width), height = Math.Max(finalSize.Height, child.DesiredSize.Height);
            child.Arrange(new Rect((finalSize.Width - width) * x, (finalSize.Height - height) * y, width, height));
        }
        return finalSize;
    }
}
