using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Windows.Foundation;

namespace TepWinUI.Host;

/// <summary>
/// The layers of a ZStack. In a frame larger than they need, they keep their places to each other, and the frame's
/// alignment places them as one block, as in SwiftUI; a plain Grid would align each of them with the frame.
/// </summary>
internal class TepLayersPanel : Grid
{
    private double? _blockX, _blockY;
    private Size _needed;

    /// <summary>
    /// Where the block sits along each axis: 0 at the leading edge or top, 1 at the far end. Null where the Grid's own
    /// places are right: without a frame, with a layer that fills it, or with the layers' own alignment. That costs nothing per layer.
    /// </summary>
    public void SetBlockPosition(double? x, double? y)
    {
        if ((_blockX, _blockY) == (x, y)) return;
        (_blockX, _blockY) = (x, y);
        InvalidateArrange();
    }

    protected override Microsoft.UI.Xaml.Automation.Peers.AutomationPeer OnCreateAutomationPeer() => TepReadingOrder.PeerFor(this) ?? base.OnCreateAutomationPeer();

    protected override Size MeasureOverride(Size availableSize) => _needed = base.MeasureOverride(availableSize);

    protected override Size ArrangeOverride(Size finalSize)
    {
        var size = base.ArrangeOverride(finalSize);
        var spareWidth = _blockX is null ? 0 : Math.Max(0, finalSize.Width - _needed.Width);
        var spareHeight = _blockY is null ? 0 : Math.Max(0, finalSize.Height - _needed.Height);
        if (spareWidth == 0 && spareHeight == 0) return size;
        double left = Padding.Left + BorderThickness.Left, top = Padding.Top + BorderThickness.Top;
        var block = new Rect(left + spareWidth * (_blockX ?? 0), top + spareHeight * (_blockY ?? 0),
            Math.Max(0, finalSize.Width - spareWidth - left - Padding.Right - BorderThickness.Right),
            Math.Max(0, finalSize.Height - spareHeight - top - Padding.Bottom - BorderThickness.Bottom));
        foreach (var layer in this.ChildrenNow()) layer.Arrange(block);
        return size;
    }
}
