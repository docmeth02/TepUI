using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using TepWinUI.Core;
using Windows.Foundation;

namespace TepWinUI.Host;

internal static class TepPlaces
{
    /// <summary>
    /// A place in a view as SwiftUI counts it: from the left, also where the view goes from right to left. WinUI counts
    /// from the right there.
    /// </summary>
    internal static Point FromLeft(this FrameworkElement view, Point at) =>
        view.FlowDirection == FlowDirection.RightToLeft ? new(view.ActualWidth - at.X, at.Y) : at;

    /// <summary>What is drawn in it stays as it is from right to left, where WinUI would mirror it.</summary>
    internal static bool IsNeverMirrored(FrameworkElement view, TepWinUIWidgetNode node) => view is Image or TepDrawnPicture || node.Kind == "canvas";

    /// <summary>
    /// Whether the view itself is one of those, among others from right to left: WinUI then doesn't mirror its offset
    /// and the way it turns either.
    /// </summary>
    internal static bool NeedsMirroredMoves(UIElement view, TepWinUIWidgetNode node) =>
        node.LayoutDirection == "rightToLeft" && view is FrameworkElement element && IsNeverMirrored(element, node);
}
