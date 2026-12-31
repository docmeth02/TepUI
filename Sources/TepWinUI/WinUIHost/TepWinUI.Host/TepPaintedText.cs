using System.Text.Json;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Documents;
using Microsoft.UI.Xaml.Media;
using Windows.Foundation;

namespace TepWinUI.Host;

public sealed partial class TepWinUIRenderer
{
    /// <summary>
    /// The gradients of parts of a text. Each lies over the box around all parts that have the same one, which is known
    /// once the lines are laid out and changes when they are broken elsewhere.
    /// </summary>
    private sealed class TepPaintedText
    {
        private static readonly DependencyProperty Own =
            DependencyProperty.RegisterAttached("PaintedText", typeof(object), typeof(TepPaintedText), new PropertyMetadata(null));

        private readonly FrameworkElement _block;
        private List<(Run Part, string Paint, string Stops, TextHighlighter? Highlighter)> _parts = new();
        private bool _waits;

        private TepPaintedText(FrameworkElement block)
        {
            _block = block;
            block.SizeChanged += (_, _) => Wait();
        }

        public static void Show(FrameworkElement block, List<(Run Part, string Paint, string Stops, TextHighlighter? Highlighter)> parts)
        {
            var own = block.GetValue(Own) as TepPaintedText;
            if (own is null && parts.Count == 0) return;
            if (own is null) block.SetValue(Own, own = new(block));
            own._parts = parts;
            own.Wait();
        }

        private void Wait()
        {
            if (_waits || _parts.Count == 0) return;
            _waits = true;
            _block.LayoutUpdated += LaidOut;
        }

        private void LaidOut(object? sender, object e)
        {
            if (_block.ActualWidth <= 0 && _parts.Count > 0) return;
            _block.LayoutUpdated -= LaidOut;
            _waits = false;
            foreach (var same in _parts.GroupBy(p => (p.Paint, p.Stops)))
            {
                var box = Rect.Empty;
                foreach (var (part, _, _, _) in same) box.Union(BoxOf(part));
                if (box.IsEmpty || box.Width <= 0 || BrushFor(same.Key.Paint, same.Key.Stops, box) is not { } brush) continue;
                foreach (var (part, _, _, highlighter) in same)
                {
                    part.Foreground = brush;
                    if (highlighter is not null) highlighter.Foreground = brush; // it draws the text anew
                }
            }
        }

        private static Rect BoxOf(Run part)
        {
            var box = Rect.Empty;
            for (var i = 0; i <= part.Text.Length; i++)
            {
                if (part.ContentStart.GetPositionAtOffset(i, LogicalDirection.Forward) is not { } at) break;
                // The edge of the character before it: at the end of a line the one after is already on the next.
                if (i > 0) box.Union(at.GetCharacterRect(LogicalDirection.Backward));
                if (i < part.Text.Length) box.Union(at.GetCharacterRect(LogicalDirection.Forward));
            }
            return box;
        }

        private Brush? BrushFor(string paintJson, string stopsJson, Rect box)
        {
            using var paintDocument = JsonDocument.Parse(paintJson);
            using var stopsDocument = JsonDocument.Parse(stopsJson);
            var stops = new List<GradientStop>();
            foreach (var stop in stopsDocument.RootElement.EnumerateArray())
                if (TryParseColor(stop.GetProperty("colorHex").GetString(), out var color)) stops.Add(new GradientStop { Color = color, Offset = Number(stop, "location") });
            if (stops.Count == 0) return null;
            var paint = paintDocument.RootElement.GetProperty("paint");
            Point Placed(string name)
            {
                var part = TepCanvasGeometry.PointIn(paint, name);
                return new(box.X + part.X * box.Width, box.Y + part.Y * box.Height);
            }
            var start = Placed("start");
            switch (paint.GetProperty("kind").GetString())
            {
                case "linear":
                    // Parts of the whole text: absolute places would be taken for pixels here, not points.
                    Point Part(Point at) => new(at.X / Whole.Width, at.Y / Whole.Height);
                    var linear = new LinearGradientBrush { StartPoint = Part(start), EndPoint = Part(Placed("end")) };
                    stops.ForEach(linear.GradientStops.Add);
                    return linear;
                case "radial":
                    var isElliptical = paintDocument.RootElement.TryGetProperty("isElliptical", out var its) && its.ValueKind == JsonValueKind.True;
                    var across = Math.Max(Number(paint, "radius") * (isElliptical ? box.Width : 1), 0.001);
                    var down = Math.Max(isElliptical ? across * box.Height / box.Width : across * Number(paint, "yScale", 1), 0.001);
                    // Text takes no radial brush, but a picture. That one covers the whole text.
                    return PictureBrush(stops, Whole, at => Math.Min(Math.Sqrt(Math.Pow((at.X - start.X) / across, 2) + Math.Pow((at.Y - start.Y) / down, 2)), 0.99999));
                case "angular":
                    return AngularBrush(stops, start, Number(paint, "angle"), Whole);
                default:
                    return new SolidColorBrush(stops[0].Color);
            }
        }

        private Rect Whole => new(0, 0, Math.Max(_block.ActualWidth, 1), Math.Max(_block.ActualHeight, 1));
    }
}
