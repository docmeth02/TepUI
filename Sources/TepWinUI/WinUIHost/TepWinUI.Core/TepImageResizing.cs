using System.Numerics;
using System.Text.Json;

namespace TepWinUI.Core;

/// <summary>Pixels as WinUI takes them: BGRA, premultiplied.</summary>
public sealed record TepPixels(byte[] Bgra, int Width, int Height)
{
    /// <summary>The same shape in one color.</summary>
    public TepPixels Tinted(byte red, byte green, byte blue, double opacity)
    {
        var tinted = new byte[Bgra.Length];
        for (var i = 0; i < Bgra.Length; i += 4)
        {
            var alpha = Bgra[i + 3] * Math.Clamp(opacity, 0, 1);
            if (alpha == 0) continue;
            tinted[i] = (byte)Math.Round(blue * alpha / 255);
            tinted[i + 1] = (byte)Math.Round(green * alpha / 255);
            tinted[i + 2] = (byte)Math.Round(red * alpha / 255);
            tinted[i + 3] = (byte)Math.Round(alpha);
        }
        return new(tinted, Width, Height);
    }
}

/// <summary>
/// How an image fills a size that isn't its own (Swift's ImageResizing): its caps, in points, keep their size, and the
/// rest stretches, or repeats from the top leading corner. X to Height are the part of the image that is used.
/// </summary>
public sealed record TepImageResizing(
    double Top = 0, double Leading = 0, double Bottom = 0, double Trailing = 0, bool IsTiled = false,
    double X = 0, double Y = 0, double Width = 1, double Height = 1, double Scale = 1)
{
    internal static TepImageResizing? Parse(JsonElement node)
    {
        if (!node.TryGetProperty("imageResizing", out var el) || el.ValueKind != JsonValueKind.Object) return null;
        double Number(string name, double usual = 0) => el.TryGetProperty(name, out var v) && v.ValueKind == JsonValueKind.Number ? v.GetDouble() : usual;
        return new(Number("top"), Number("leading"), Number("bottom"), Number("trailing"),
            el.TryGetProperty("isTiled", out var tiled) && tiled.ValueKind == JsonValueKind.True,
            Number("x"), Number("y"), Number("width", 1), Number("height", 1), Number("scale", 1));
    }

    /// <summary>The image in <paramref name="width"/> by <paramref name="height"/> pixels, with <paramref name="density"/> of them to a point.</summary>
    /// <param name="ownDensity">How many of the image's pixels are a point.</param>
    public TepPixels Draw(TepPixels image, double ownDensity, int width, int height, double density, bool isSharp)
    {
        var columns = Along(image.Width, ownDensity, X, Width, Leading, Trailing, width, density, isSharp);
        var rows = Along(image.Height, ownDensity, Y, Height, Top, Bottom, height, density, isSharp);
        var drawn = new byte[width * height * 4];
        // In a window's size this takes a while, so all processors do a part.
        var bands = width * height < 65536 ? 1 : Math.Min(Environment.ProcessorCount, 16);
        if (bands == 1) DrawRows(0, height);
        else Parallel.For(0, bands, band => DrawRows(height * band / bands, height * (band + 1) / bands));
        return new(drawn, width, height);

        void DrawRows(int from, int to)
        {
            // Rows that show the same of the image are drawn across once.
            var across = new Dictionary<int, float[]>();
            float[] Across(int row)
            {
                if (across.TryGetValue(row, out var known)) return known;
                var line = new float[width * 4];
                var start = row * image.Width * 4;
                for (var x = 0; x < width; x++)
                {
                    var (first, weights) = columns[x];
                    for (var i = 0; i < weights.Length; i++)
                    {
                        var at = start + (first + i) * 4;
                        for (var c = 0; c < 4; c++) line[x * 4 + c] += image.Bgra[at + c] * weights[i];
                    }
                }
                if (across.Count > 64) across.Clear();
                return across[row] = line;
            }
            var sum = new float[width * 4];
            for (var y = from; y < to; y++)
            {
                var (first, weights) = rows[y];
                var target = drawn.AsSpan(y * width * 4, width * 4);
                if (y > from && rows[y - 1].First == first && rows[y - 1].Weights.AsSpan().SequenceEqual(weights))
                {
                    drawn.AsSpan((y - 1) * width * 4, width * 4).CopyTo(target);
                    continue;
                }
                Array.Clear(sum);
                for (var i = 0; i < weights.Length; i++)
                {
                    var line = Across(first + i);
                    var weight = new Vector<float>(weights[i]);
                    var x = 0;
                    for (; x <= sum.Length - Vector<float>.Count; x += Vector<float>.Count)
                        (new Vector<float>(sum, x) + new Vector<float>(line, x) * weight).CopyTo(sum, x);
                    for (; x < sum.Length; x++) sum[x] += line[x] * weights[i];
                }
                for (var x = 0; x < sum.Length; x++) target[x] = (byte)Math.Min(sum[x] + 0.5f, 255);
            }
        }
    }

    /// <summary>For each pixel along a side, which of the image's it shows and how much of each. None is empty.</summary>
    private (int First, float[] Weights)[] Along(
        int own, double ownDensity, double origin, double part, double before, double after, int length, double density, bool isSharp)
    {
        var all = length / density;
        double zoom = (Scale > 0 ? Scale : 1) / ownDensity, from = origin * own, to = (origin + part) * own;
        var first = Math.Min(before * ownDensity, to - from);
        var last = Math.Min(after * ownDensity, to - from - first);
        var room = (first + last) * zoom > all ? all / ((first + last) * zoom) : 1;
        double start = first * zoom * room, end = all - last * zoom * room, middle = (to - last - from - first) * zoom;
        var tile = IsTiled ? middle : end - start;
        var shift = IsTiled && first == 0 && tile > 0 ? from * zoom % tile : 0;

        var shown = new (int, float[])[length];
        for (var i = 0; i < length; i++)
        {
            var at = (i + 0.5) / density;
            double pixel, step; // where in the image, and how much of it a pixel here covers
            if (at < start) (pixel, step) = (from + at * first / start, first / start);
            else if (at >= end) (pixel, step) = (to - (all - at) * last / (all - end), last / (all - end));
            else if (tile <= 0 || to - last <= from + first) { shown[i] = (0, []); continue; }
            else
            {
                var into = at - start - shift;
                into -= Math.Floor(into / tile) * tile;
                step = (to - last - from - first) / tile;
                pixel = from + first + into * step;
            }
            shown[i] = Weights(pixel, step / density, own, isSharp);
        }
        return shown;
    }

    private static (int, float[]) Weights(double pixel, double step, int own, bool isSharp)
    {
        // The small part more is for a middle that is just between two pixels.
        if (isSharp) return (Math.Clamp((int)Math.Floor(pixel + 1e-6), 0, own - 1), [1]);
        // Enlarged, a pixel mixes its two neighbors; made smaller, all that it covers.
        var reach = Math.Max(step, 1);
        double low = pixel - reach / 2, high = pixel + reach / 2;
        int first = Math.Clamp((int)Math.Floor(low), 0, own - 1), last = Math.Clamp((int)Math.Ceiling(high) - 1, first, own - 1);
        var weights = new float[last - first + 1];
        for (var i = (int)Math.Floor(low); i < high; i++)
        {
            var covered = Math.Min(high, i + 1) - Math.Max(low, i);
            if (covered > 0) weights[Math.Clamp(i, first, last) - first] += (float)(covered / reach);
        }
        return (first, weights);
    }
}
