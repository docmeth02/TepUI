using System.Runtime.CompilerServices;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Media;
using TepWinUI.Core;

namespace TepWinUI.Host;

public sealed partial class TepWinUIRenderer
{
    /// <summary>Where a view is moved to: by its offset, and by a share of its own size.</summary>
    private sealed class Shift
    {
        public double OffsetX, OffsetY, ShareX, ShareY;
    }

    private readonly ConditionalWeakTable<FrameworkElement, Shift> _shifts = new();

    /// <summary>
    /// A move by a share of the view's own size, as when it comes in from an edge. A new size moves it in the
    /// same layout pass, so it is never drawn in between.
    /// </summary>
    private void SyncShift(UIElement view, TepWinUIWidgetNode node)
    {
        if (view is not FrameworkElement element) return;
        if (!_shifts.TryGetValue(element, out var shift))
        {
            if ((node.ShiftX ?? 0) == 0 && (node.ShiftY ?? 0) == 0) return;
            _shifts.Add(element, shift = new Shift());
            element.SizeChanged += (_, _) => Place(element, shift);
        }
        var way = TepPlaces.NeedsMirroredMoves(view, node) ? -1 : 1;
        (shift.OffsetX, shift.OffsetY, shift.ShareX, shift.ShareY) = ((node.OffsetX ?? 0) * way, node.OffsetY ?? 0, (node.ShiftX ?? 0) * way, node.ShiftY ?? 0);
        Place(element, shift);

        static void Place(FrameworkElement element, Shift shift)
        {
            if (element.RenderTransform is not CompositeTransform transform) return;
            // A view's padding is part of its size, and is the element's margin here.
            var (margin, size) = (element.Margin, element.ActualSize);
            transform.TranslateX = shift.OffsetX + shift.ShareX * (size.X + margin.Left + margin.Right);
            transform.TranslateY = shift.OffsetY + shift.ShareY * (size.Y + margin.Top + margin.Bottom);
        }
    }
}
