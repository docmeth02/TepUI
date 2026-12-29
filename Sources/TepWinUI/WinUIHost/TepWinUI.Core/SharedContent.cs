namespace TepWinUI.Core;

/// <summary>What an app offers to other apps, sorted into what Windows tells apart.</summary>
/// <param name="Title">The heading of the system's share window, which shows nothing without one.</param>
/// <param name="Text">Everything but the files, a line each, for apps that take words.</param>
/// <param name="WebLink">The first link to a page, for apps that take links.</param>
/// <param name="Files">Paths of files.</param>
public sealed record SharedContent(string Title, string? Text, Uri? WebLink, IReadOnlyList<string> Files)
{
    private const int LongestTitle = 80;

    /// <summary>Null when there is nothing to offer.</summary>
    /// <param name="items">Texts and links; a file comes as a file: link.</param>
    public static SharedContent? From(IEnumerable<string> items)
    {
        var texts = new List<string>();
        var files = new List<string>();
        Uri? link = null;
        foreach (var item in items.Where(i => !string.IsNullOrWhiteSpace(i)))
        {
            var uri = Uri.TryCreate(item.Trim(), UriKind.Absolute, out var parsed) ? parsed : null;
            // A path without a scheme is a text: only the app can say that it means the file.
            if (uri is { IsFile: true } && item.TrimStart().StartsWith("file:", StringComparison.OrdinalIgnoreCase))
            {
                files.Add(uri.LocalPath);
                continue;
            }
            if (uri?.Scheme is "http" or "https") link ??= uri;
            texts.Add(item);
        }
        if (texts.Count == 0 && files.Count == 0) return null;
        var title = texts.Count > 0 ? texts[0].Trim().Split('\n', 2)[0].Trim() : Path.GetFileName(files[0]);
        if (title.Length > LongestTitle) title = title[..(LongestTitle - 1)].TrimEnd() + "\u2026";
        return new SharedContent(title, texts.Count > 0 ? string.Join("\n", texts) : null, link, files);
    }
}
