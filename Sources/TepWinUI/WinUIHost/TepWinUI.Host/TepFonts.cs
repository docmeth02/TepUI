using System.Collections.Concurrent;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Media;

namespace TepWinUI.Host;

/// <summary>The fonts that an app names: files of its own, and families that the PC may have.</summary>
internal static class TepFonts
{
    // The usual font for characters and names that there aren't. The second one is for PCs without the first.
    private const string Usual = "Segoe UI Variable, Segoe UI";

    private static readonly ConcurrentDictionary<string, string> Sources = new();

    /// <param name="name">A family, or <c>path#family</c> for a file.</param>
    public static FontFamily Family(string name) => new(Sources.GetOrAdd(name, SourceOf));

    public static Windows.UI.Text.FontStretch Stretch(string name) => Enum.Parse<Windows.UI.Text.FontStretch>(name);

    /// <summary>For small capitals by their name in CSS. A font without them shows its usual letters.</summary>
    public static FontCapitals Capitals(string name) => name switch
    {
        "small-caps" => FontCapitals.SmallCaps,
        "unicase" => FontCapitals.Unicase,
        _ => FontCapitals.AllSmallCaps,
    };

    // The height of a line by font and size. All windows are of one thread.
    private static readonly Dictionary<(string? Family, double Size), double> LineHeights = new();

    /// <summary>The usual height of lines and <paramref name="spacing"/>, which is less than nothing for a tight font.</summary>
    public static double? LineHeight(double size, string? family, double? spacing)
    {
        if (spacing is not double more) return null;
        if (!LineHeights.TryGetValue((family, size), out var usual))
        {
            // How high one is depends on the font and the scale of the screen. WinUI rounds the height of all lines together.
            const int lines = 10;
            var text = new Microsoft.UI.Xaml.Controls.TextBlock
            {
                Text = string.Join("\n", Enumerable.Repeat("x", lines)), FontSize = size, IsTextScaleFactorEnabled = false,
            };
            if (family is not null) text.FontFamily = Family(family);
            text.Measure(new Windows.Foundation.Size(double.PositiveInfinity, double.PositiveInfinity));
            usual = text.DesiredSize.Height / lines;
            LineHeights[(family, size)] = usual;
        }
        return Math.Max(1, usual + more);
    }

    /// <summary>As <c>fluentFontStretch</c> in Swift, for a width of <c>Font.Width</c>.</summary>
    public static Windows.UI.Text.FontStretch Stretch(double width) => width switch
    {
        <= -0.375 => Windows.UI.Text.FontStretch.Condensed,
        < 0 => Windows.UI.Text.FontStretch.SemiCondensed,
        > 0 => Windows.UI.Text.FontStretch.SemiExpanded,
        _ => Windows.UI.Text.FontStretch.Normal,
    };

    /// <summary>
    /// WinUI finds a file only below the app's folder, by its path from there. It shows its default font for
    /// others, and doesn't say so.
    /// </summary>
    internal static string SourceOf(string name)
    {
        var end = name.LastIndexOf('#');
        if (end < 0 || !Path.IsPathFullyQualified(name[..end])) return name == "Segoe UI Variable" ? name : $"{name}, {Usual}";
        var path = Path.GetRelativePath(AppContext.BaseDirectory, name[..end]);
        if (Path.IsPathRooted(path) || path.StartsWith("..", StringComparison.Ordinal))
        {
            System.Diagnostics.Trace.WriteLine($"TepUI: the font {name} is not in the app's folder, so the default font is shown.");
            return Usual;
        }
        var parts = path.Split(Path.DirectorySeparatorChar, Path.AltDirectorySeparatorChar).Select(Uri.EscapeDataString);
        return $"ms-appx:///{string.Join('/', parts)}{name[end..]}, {Usual}";
    }
}
