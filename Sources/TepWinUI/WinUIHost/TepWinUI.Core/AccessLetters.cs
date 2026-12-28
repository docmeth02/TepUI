namespace TepWinUI.Core;

/// <summary>The letters that open a menu, or run an item of one, after Alt.</summary>
public static class AccessLetters
{
    /// <summary>
    /// One letter for each title, taken from the title and different from the others and from <paramref name="taken"/>;
    /// null where none is left. The first letter goes before the first of another word, and that before the rest.
    /// </summary>
    public static IReadOnlyList<string?> For(IReadOnlyList<string> titles, IEnumerable<char>? taken = null)
    {
        var used = new HashSet<char>((taken ?? []).Select(char.ToUpperInvariant));
        var letters = new string?[titles.Count];
        foreach (var candidates in new Func<string, IEnumerable<char>>[] { t => Typed(t).Take(1), Initials, Typed })
        {
            for (var i = 0; i < titles.Count; i++)
            {
                if (letters[i] is not null) continue;
                foreach (var letter in candidates(titles[i]))
                {
                    if (!used.Add(letter)) continue;
                    letters[i] = letter.ToString();
                    break;
                }
            }
        }
        return letters;
    }

    /// <summary>What one key can type: not the letters of a script that is typed through an input method.</summary>
    private static IEnumerable<char> Typed(string title) =>
        title.Where(c => char.IsLetterOrDigit(c) && c < '\u2E80').Select(char.ToUpperInvariant);

    private static IEnumerable<char> Initials(string title) =>
        title.Split((char[]?)null, StringSplitOptions.RemoveEmptyEntries).SelectMany(word => Typed(word).Take(1));
}
