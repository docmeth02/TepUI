using System.Globalization;
using System.Text;
using System.Text.Json;
using Microsoft.UI.Xaml.Media;
using Windows.Foundation;

namespace TepWinUI.Host;

/// <summary>Turns the elements of a Path on the wire into one geometry, so a path is filled and stroked as a whole.</summary>
internal static class TepCanvasGeometry
{
    /// <summary>The geometry of a wire path, or null when it draws nothing.</summary>
    public static PathGeometry? From(JsonElement elements, bool isEvenOdd = false) => TextOf(elements, isEvenOdd) is { } text ? Make(text) : null;

    /// <summary>
    /// A geometry of its own, as one can only be in one place. WinUI makes it of a text at once; its figures and
    /// segments one by one take many times as long, and a canvas that is resized makes them at each step.
    /// </summary>
    public static PathGeometry Make(string text) =>
        text.Length == 0 ? new PathGeometry() : (PathGeometry)Microsoft.UI.Xaml.Markup.XamlBindingHelper.ConvertValue(typeof(Geometry), text);

    /// <summary>A wire path in the language of Path.Data, or null when it draws nothing.</summary>
    public static string? TextOf(JsonElement elements, bool isEvenOdd = false)
    {
        // Overlapping subpaths fill together, as in SwiftUI; WinUI's default leaves holes.
        var text = new StringBuilder(isEvenOdd ? "F0" : "F1");
        var empty = text.Length;
        var isInFigure = false;
        var (current, first) = (new Point(), new Point());

        void Add(char command, params ReadOnlySpan<double> numbers)
        {
            text.Append(command);
            foreach (var number in numbers) text.Append(' ').Append(number.ToString("0.######", CultureInfo.InvariantCulture));
        }

        void Begin(Point at)
        {
            Add('M', at.X, at.Y);
            (isInFigure, current, first) = (true, at, at);
        }

        void Continue()
        {
            if (!isInFigure) Begin(current);
        }

        void AddArc(Point to, double radiusX, double radiusY, bool clockwise) => Add('A', radiusX, radiusY, 0, 0, clockwise ? 1 : 0, to.X, to.Y);

        void Close()
        {
            text.Append('Z');
            (isInFigure, current) = (false, first); // what follows starts a figure of its own, from here
        }

        foreach (var element in elements.EnumerateArray())
        {
            if (element.TryGetProperty("move", out var move))
            {
                Begin(PointIn(move, "to"));
            }
            else if (element.TryGetProperty("line", out var line))
            {
                Continue();
                current = PointIn(line, "to");
                Add('L', current.X, current.Y);
            }
            else if (element.TryGetProperty("quadCurve", out var quad))
            {
                Continue();
                var control = PointIn(quad, "control");
                current = PointIn(quad, "to");
                Add('Q', control.X, control.Y, current.X, current.Y);
            }
            else if (element.TryGetProperty("curve", out var curve))
            {
                Continue();
                var (one, two) = (PointIn(curve, "control1"), PointIn(curve, "control2"));
                current = PointIn(curve, "to");
                Add('C', one.X, one.Y, two.X, two.Y, current.X, current.Y);
            }
            else if (element.TryGetProperty("arc", out var arc))
            {
                var center = PointIn(arc, "center");
                var radius = Math.Max(arc.GetProperty("radius").GetDouble(), 0);
                var start = arc.GetProperty("startAngleRadians").GetDouble();
                var sweep = arc.GetProperty("endAngleRadians").GetDouble() - start;
                var clockwise = arc.GetProperty("clockwise").GetBoolean();
                if (clockwise && sweep <= 0) sweep += 2 * Math.PI;
                if (!clockwise && sweep >= 0) sweep -= 2 * Math.PI;
                sweep = Math.Clamp(sweep, -2 * Math.PI, 2 * Math.PI);
                Point At(double angle) => new(center.X + Math.Cos(angle) * radius, center.Y + Math.Sin(angle) * radius);

                // An arc continues the figure it is in with a line to where it starts.
                var from = At(start);
                if (isInFigure) Add('L', from.X, from.Y);
                else Begin(from);
                // In halves: an arc segment cannot end where it starts, as a full circle does.
                AddArc(At(start + sweep / 2), radius, radius, sweep > 0);
                current = At(start + sweep);
                AddArc(current, radius, radius, sweep > 0);
            }
            else if (element.TryGetProperty("closeSubpath", out _))
            {
                if (isInFigure) Close();
            }
            else if (element.TryGetProperty("rect", out var rect))
            {
                AddRoundedRect(RectIn(rect), 0);
            }
            else if (element.TryGetProperty("roundedRect", out var rounded))
            {
                AddRoundedRect(RectIn(rounded), CornerRadius(rounded));
            }
            else if (element.TryGetProperty("ellipse", out var ellipse))
            {
                var box = RectIn(ellipse);
                var middle = box.Y + box.Height / 2;
                Begin(new Point(box.Left, middle));
                AddArc(new Point(box.Right, middle), box.Width / 2, box.Height / 2, clockwise: true);
                AddArc(new Point(box.Left, middle), box.Width / 2, box.Height / 2, clockwise: true);
                Close();
            }
        }
        return text.Length == empty ? null : text.ToString();

        void AddRoundedRect(Rect box, double cornerRadius)
        {
            var r = Math.Clamp(cornerRadius, 0, Math.Min(box.Width, box.Height) / 2);
            Begin(new Point(box.Left + r, box.Top));
            void Corner(double x, double y)
            {
                if (r > 0) AddArc(new Point(x, y), r, r, clockwise: true);
            }
            Add('L', box.Right - r, box.Top);
            Corner(box.Right, box.Top + r);
            Add('L', box.Right, box.Bottom - r);
            Corner(box.Right - r, box.Bottom);
            Add('L', box.Left + r, box.Bottom);
            Corner(box.Left, box.Bottom - r);
            if (r > 0) Add('L', box.Left, box.Top + r);
            Corner(box.Left + r, box.Top);
            Close();
        }
    }

    /// <summary>The box and corners of a path that is a single rectangle, to which WinUI can clip directly.</summary>
    public static (Rect Box, double Radius)? RoundedRectOf(JsonElement elements)
    {
        if (elements.GetArrayLength() != 1) return null;
        if (!elements[0].TryGetProperty("roundedRect", out var rounded)) return elements[0].TryGetProperty("rect", out var rect) ? (RectIn(rect), 0) : null;
        var box = RectIn(rounded);
        return (box, Math.Clamp(CornerRadius(rounded), 0, Math.Min(box.Width, box.Height) / 2));
    }

    /// <summary>The boxes of a path of several rectangles and nothing else, unless they are so many that a view for each would be slow.</summary>
    public static List<Rect>? RectsOf(JsonElement elements)
    {
        if (elements.GetArrayLength() is < 2 or > 500) return null;
        var boxes = new List<Rect>();
        foreach (var element in elements.EnumerateArray())
        {
            if (!element.TryGetProperty("rect", out var rect)) return null;
            boxes.Add(RectIn(rect));
        }
        return boxes;
    }

    private static double CornerRadius(JsonElement rounded) => rounded.TryGetProperty("cornerRadius", out var radius) ? radius.GetDouble() : 0;

    public static Point PointIn(JsonElement element, string name)
    {
        var point = element.GetProperty(name);
        return new Point(point.GetProperty("x").GetDouble(), point.GetProperty("y").GetDouble());
    }

    public static Rect RectIn(JsonElement element, string name = "_0")
    {
        var rect = element.GetProperty(name);
        var origin = rect.GetProperty("origin");
        var size = rect.GetProperty("size");
        return new Rect(origin.GetProperty("x").GetDouble(), origin.GetProperty("y").GetDouble(),
            Math.Max(size.GetProperty("width").GetDouble(), 0), Math.Max(size.GetProperty("height").GetDouble(), 0));
    }
}
