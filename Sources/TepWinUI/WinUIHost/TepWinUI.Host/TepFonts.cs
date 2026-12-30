using System.Collections.Concurrent;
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
