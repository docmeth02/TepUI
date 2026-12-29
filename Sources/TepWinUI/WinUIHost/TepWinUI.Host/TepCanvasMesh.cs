using System.Runtime.InteropServices.WindowsRuntime;
using System.Text.Json;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Media;
using Microsoft.UI.Xaml.Media.Imaging;
using Color = Windows.UI.Color;

namespace TepWinUI.Host;

/// <summary>A mesh of colors in a canvas (CanvasMesh in Swift). No brush of XAML's has one, so its pixels are made here.</summary>
internal static class TepCanvasMesh
{
    /// <summary>At most as many pixels along a side. A larger mesh is stretched, which its soft colors don't show.</summary>
    private const int Most = 1024;

    /// <summary><paramref name="scale"/> is how many pixels a point has.</summary>
    public static Image? Draw(JsonElement mesh, IReadOnlyList<Color> colors, double scale)
    {
        int columns = mesh.GetProperty("columns").GetInt32(), rows = mesh.GetProperty("rows").GetInt32(), steps = mesh.GetProperty("steps").GetInt32();
        var isSmooth = mesh.GetProperty("isSmooth").GetBoolean();
        var corners = mesh.GetProperty("corners").EnumerateArray().Select(c => c.GetDouble()).ToArray();
        int across = (columns - 1) * steps + 1, down = (rows - 1) * steps + 1;
        if (columns < 2 || rows < 2 || steps < 1 || corners.Length < 2 * across * down || colors.Count < columns * rows) return null;

        var (left, top, right, bottom) = (double.MaxValue, double.MaxValue, double.MinValue, double.MinValue);
        for (var i = 0; i < 2 * across * down; i += 2)
        {
            (left, right) = (Math.Min(left, corners[i]), Math.Max(right, corners[i]));
            (top, bottom) = (Math.Min(top, corners[i + 1]), Math.Max(bottom, corners[i + 1]));
        }
        if (!(right > left && bottom > top)) return null;
        var (width, height) = ((int)Math.Clamp(Math.Ceiling((right - left) * scale), 1, Most), (int)Math.Clamp(Math.Ceiling((bottom - top) * scale), 1, Most));

        // Blue, green, red and opacity, with the colors multiplied by it: as a bitmap has them.
        (int From, double Part) Mix(int at)
        {
            var part = (double)(at % steps) / steps;
            return (at / steps, isSmooth ? part * part * (3 - 2 * part) : part);
        }
        var given = colors.Select(c => new[] { c.B * c.A / 255.0, c.G * c.A / 255.0, c.R * c.A / 255.0, c.A }).ToArray();
        var points = new (double X, double Y, double[] Color)[across * down];
        for (var y = 0; y < down; y++)
        {
            var (row, below) = Mix(y);
            var nextRow = Math.Min(row + 1, rows - 1);
            for (var x = 0; x < across; x++)
            {
                var (column, beside) = Mix(x);
                var nextColumn = Math.Min(column + 1, columns - 1);
                var (a, b, c, d) = (given[row * columns + column], given[row * columns + nextColumn], given[nextRow * columns + column], given[nextRow * columns + nextColumn]);
                var color = new double[4];
                for (var i = 0; i < 4; i++) color[i] = (a[i] * (1 - beside) + b[i] * beside) * (1 - below) + (c[i] * (1 - beside) + d[i] * beside) * below;
                var at = y * across + x;
                points[at] = ((corners[2 * at] - left) / (right - left) * width, (corners[2 * at + 1] - top) / (bottom - top) * height, color);
            }
        }

        var pixels = new byte[4 * width * height];
        for (var y = 0; y < down - 1; y++)
        {
            for (var x = 0; x < across - 1; x++)
            {
                var at = y * across + x;
                Fill(pixels, width, height, points[at], points[at + 1], points[at + across]);
                Fill(pixels, width, height, points[at + 1], points[at + across + 1], points[at + across]);
            }
        }
        var bitmap = new WriteableBitmap(width, height);
        pixels.CopyTo(0, bitmap.PixelBuffer, 0, pixels.Length);
        bitmap.Invalidate();
        var image = new Image { Source = bitmap, Width = right - left, Height = bottom - top, Stretch = Stretch.Fill };
        Canvas.SetLeft(image, left);
        Canvas.SetTop(image, top);
        return image;
    }

    /// <summary>Every pixel whose middle is in the triangle, or on its edge: two that share one leave no line between them.</summary>
    private static void Fill(
        byte[] pixels, int width, int height, (double X, double Y, double[] Color) a, (double X, double Y, double[] Color) b, (double X, double Y, double[] Color) c)
    {
        var area = (b.X - a.X) * (c.Y - a.Y) - (c.X - a.X) * (b.Y - a.Y);
        if (Math.Abs(area) < 1e-9) return;
        var (fromY, toY) = ((int)Math.Max(0, Math.Floor(Math.Min(a.Y, Math.Min(b.Y, c.Y)))), (int)Math.Min(height - 1, Math.Ceiling(Math.Max(a.Y, Math.Max(b.Y, c.Y)))));
        var (fromX, toX) = ((int)Math.Max(0, Math.Floor(Math.Min(a.X, Math.Min(b.X, c.X)))), (int)Math.Min(width - 1, Math.Ceiling(Math.Max(a.X, Math.Max(b.X, c.X)))));
        for (var y = fromY; y <= toY; y++)
        {
            for (var x = fromX; x <= toX; x++)
            {
                var (px, py) = (x + 0.5, y + 0.5);
                var ofB = ((px - a.X) * (c.Y - a.Y) - (c.X - a.X) * (py - a.Y)) / area;
                var ofC = ((b.X - a.X) * (py - a.Y) - (px - a.X) * (b.Y - a.Y)) / area;
                var ofA = 1 - ofB - ofC;
                if (ofA < -1e-6 || ofB < -1e-6 || ofC < -1e-6) continue;
                var at = 4 * (y * width + x);
                for (var i = 0; i < 4; i++) pixels[at + i] = (byte)Math.Clamp(Math.Round(a.Color[i] * ofA + b.Color[i] * ofB + c.Color[i] * ofC), 0, 255);
            }
        }
    }
}
