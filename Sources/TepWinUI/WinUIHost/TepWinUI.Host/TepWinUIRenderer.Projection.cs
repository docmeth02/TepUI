using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Media;
using Microsoft.UI.Xaml.Media.Media3D;
using TepWinUI.Core;
using Windows.Foundation;

namespace TepWinUI.Host;

public sealed partial class TepWinUIRenderer
{
    /// <summary>
    /// Draws a view through a matrix, about its top left corner. One without perspective turns, leans and scales
    /// the view as its other transforms do, so its places and clicks follow.
    /// </summary>
    private static void SyncProjection(UIElement view, TepWinUIWidgetNode node)
    {
        var isMirrored = TepPlaces.NeedsMirroredMoves(view, node);
        if (node.Projection is not { Count: 9 } m)
        {
            // .rotation3DEffect. WinUI turns the other way around, and always sees from the same distance.
            SetOptional(view, UIElement.ProjectionProperty, node.RotationX is null or 0 && node.RotationY is null or 0 ? null : new PlaneProjection
            {
                RotationX = -(node.RotationX ?? 0),
                RotationY = (node.RotationY ?? 0) * (isMirrored ? 1 : -1),
                CenterOfRotationX = isMirrored ? 1 - (node.AnchorX ?? 0.5) : node.AnchorX ?? 0.5,
                CenterOfRotationY = node.AnchorY ?? 0.5,
            });
            return;
        }
        if (m[2] != 0 || m[5] != 0 || m[8] != 1)
        {
            SetOptional(view, UIElement.ProjectionProperty, new Matrix3DProjection
            {
                ProjectionMatrix = new Matrix3D(m[0], m[1], 0, m[2], m[3], m[4], 0, m[5], 0, 0, 1, 0, m[6], m[7], 0, m[8]),
            });
            return;
        }
        SetOptional(view, UIElement.ProjectionProperty, null);
        var way = isMirrored ? -1 : 1;
        var (a, b, c, d) = (m[0], m[1] * way, m[3] * way, m[4]);
        var across = Math.Sqrt(a * a + b * b);
        var down = across == 0 ? 0 : (a * d - b * c) / across;
        SetOptional(view, UIElement.RenderTransformOriginProperty, new Point(isMirrored ? 1 : 0, 0));
        SetOptional(view, UIElement.RenderTransformProperty, new CompositeTransform
        {
            ScaleX = across,
            ScaleY = down,
            SkewX = down == 0 ? 0 : Math.Atan2((a * c + b * d) / across, down) * 180 / Math.PI,
            Rotation = Math.Atan2(b, a) * 180 / Math.PI,
            TranslateX = (m[6] + (node.OffsetX ?? 0)) * way,
            TranslateY = m[7] + (node.OffsetY ?? 0),
        });
    }
}
