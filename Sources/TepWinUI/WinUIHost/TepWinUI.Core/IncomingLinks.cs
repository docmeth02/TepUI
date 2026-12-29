using System.Text.RegularExpressions;

namespace TepWinUI.Core;

/// <summary>
/// Links and files that other programs open in this app, held until the Swift library can take them.
/// Links arrive on any thread; <see cref="Connect"/>'s deliver runs on the thread it is given.
/// </summary>
/// <param name="schemes">The schemes the app declares; a link with another one is not for it.</param>
/// <param name="opensFiles">Whether it takes files. Any kind: a person can choose the app for one that it didn't declare.</param>
public sealed partial class IncomingLinks(IEnumerable<string> schemes, bool opensFiles = false)
{
    private readonly string[] _schemes = [.. schemes];
    private readonly object _lock = new();
    private readonly List<string> _waiting = [];
    private Action<string>? _deliver;

    public void Receive(string? link)
    {
        if (link is not null && IsOurs(link)) Pass(link);
    }

    /// <summary>A file arrives as a link to it, as on other systems.</summary>
    public void ReceiveFile(string? path)
    {
        if (opensFiles && Path.IsPathFullyQualified(path ?? "") && File.Exists(path)) Pass(new Uri(path).AbsoluteUri);
    }

    private void Pass(string link)
    {
        Action<string>? deliver;
        lock (_lock)
        {
            deliver = _deliver;
            if (deliver is null) _waiting.Add(link);
        }
        deliver?.Invoke(link);
    }

    /// <summary>
    /// The link, or the files, in the command line a registered program is started with ("app.exe" "scheme:…").
    /// </summary>
    public void ReceiveCommandLine(string? commandLine)
    {
        // A path can't hold a quote, so there is none to unescape.
        var words = Word().Matches(commandLine ?? "").Select(word => word.Value.Trim('"')).ToList();
        if (words.FirstOrDefault(IsOurs) is { } link)
        {
            Receive(link);
            return;
        }
        for (var i = 0; i < words.Count; i++)
        {
            // Not the program itself, which comes first, nor what belongs to an option.
            var isProgram = i == 0 && words[i].EndsWith(".exe", StringComparison.OrdinalIgnoreCase);
            if (!isProgram && (i == 0 || !words[i - 1].StartsWith("--"))) ReceiveFile(words[i]);
        }
    }

    [GeneratedRegex("\"[^\"]*\"|[^\\s\"]+")]
    private static partial Regex Word();

    public void Connect(Action<string> deliver)
    {
        string[] waiting;
        lock (_lock)
        {
            _deliver = deliver;
            waiting = [.. _waiting];
            _waiting.Clear();
        }
        foreach (var link in waiting) deliver(link);
    }

    private bool IsOurs(string link) =>
        _schemes.Any(scheme => link.StartsWith(scheme + ":", StringComparison.OrdinalIgnoreCase)) &&
        Uri.TryCreate(link, UriKind.Absolute, out _);
}
