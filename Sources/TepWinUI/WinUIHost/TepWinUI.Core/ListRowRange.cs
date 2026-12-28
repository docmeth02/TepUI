namespace TepWinUI.Core;

/// <summary>The rows of a list that a selection with Shift takes in.</summary>
public static class ListRowRange
{
    /// <summary>
    /// The numbers of the rows from one to another, in the order in which the list shows them. The
    /// numbers themselves say only which row was there first. Only the row clicked if the other is gone.
    /// </summary>
    /// <param name="numberOf">The number of a row; null for what isn't a row, whose children may be.</param>
    public static List<int> Between(
        ulong list, int anchor, int clicked, Func<ulong, IReadOnlyList<ulong>> childrenOf, Func<ulong, int?> numberOf)
    {
        var shown = Shown(list, childrenOf, view => numberOf(view) is not null).Select(view => numberOf(view)!.Value).ToList();
        var (from, to) = (shown.IndexOf(anchor), shown.IndexOf(clicked));
        if (from < 0 || to < 0) return [clicked];
        return shown.GetRange(Math.Min(from, to), Math.Abs(from - to) + 1);
    }

    /// <summary>
    /// The rows of a selection once its end has moved. <paramref name="rows"/> are those selected so far,
    /// from where it began, and <paramref name="moved"/> are those from its old end to the new one or the
    /// other way round.
    /// </summary>
    public static List<int> Extended(List<int> rows, List<int> moved)
    {
        var path = moved[0] == rows[^1] ? moved : [.. Enumerable.Reverse(moved)];
        if (path[0] != rows[^1]) return [path[^1]]; // its old end is gone too
        var back = rows.IndexOf(path[^1]);
        return back >= 0 ? rows.GetRange(0, back + 1) : [.. rows, .. path.Skip(1)];
    }

    /// <summary>The rows of a list, in the order in which it shows them. What isn't a row may hold some.</summary>
    public static IEnumerable<ulong> Shown(ulong list, Func<ulong, IReadOnlyList<ulong>> childrenOf, Func<ulong, bool> isRow)
    {
        var next = new Stack<ulong>();
        void Push(ulong parent)
        {
            var children = childrenOf(parent);
            for (var i = children.Count - 1; i >= 0; i--) next.Push(children[i]);
        }
        Push(list);
        while (next.TryPop(out var view))
        {
            if (isRow(view)) yield return view;
            else Push(view);
        }
    }
}
