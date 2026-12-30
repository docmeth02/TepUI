using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using TepWinUI.Core;

namespace TepWinUI.Host;

public sealed partial class TepWinUIRenderer
{
    /// <summary>
    /// A circle is as wide as the shorter side of its room, in the middle. Unless the app says that both sides
    /// are the same, a border of its own inside the shape's draws it: rounded, the shape itself would be a pill.
    /// </summary>
    private static Border? CircleIn(Border shape, TepWinUIWidgetNode node)
    {
        var wantsOwn = node.ShapeKind == "circle" && !(node.Width is { } width && node.Height == width);
        if (shape.Child is Border { Tag: "circle" } circle)
        {
            if (wantsOwn) return circle;
            shape.Child = null;
            return null;
        }
        if (!wantsOwn || shape.Child is not null) return null;
        circle = new Border { Tag = "circle", HorizontalAlignment = HorizontalAlignment.Center, VerticalAlignment = VerticalAlignment.Center };
        void Fit(double width, double height) => circle.Width = circle.Height = Math.Min(width, height);
        Fit(shape.ActualWidth, shape.ActualHeight);
        shape.SizeChanged += (_, e) => Fit(e.NewSize.Width, e.NewSize.Height);
        // It was a pill, or another shape, before.
        SetOptional(shape, Border.BackgroundProperty, null);
        SetOptional(shape, Border.BorderBrushProperty, null);
        SetOptional(shape, Border.BorderThicknessProperty, null);
        shape.Child = circle;
        return circle;
    }
}
