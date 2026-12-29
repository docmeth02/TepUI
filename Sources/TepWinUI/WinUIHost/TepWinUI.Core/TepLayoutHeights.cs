using System.Text.Json;

namespace TepWinUI.Core;

/// <summary>
/// How high a custom Layout is that asked for the height it is offered: its answers to 0, to no height and to an
/// infinite one, and the height it was last offered with its answer to that.
/// </summary>
public sealed record TepLayoutHeights(double Least, double Ideal, double Most, double Offered, double Answer)
{
    internal static TepLayoutHeights? Parse(JsonElement node)
    {
        if (!node.TryGetProperty("layoutHeights", out var list) || list.ValueKind != JsonValueKind.Array || list.GetArrayLength() != 5) return null;
        double At(int index) => list[index].GetDouble() is var height && height < 0 ? double.PositiveInfinity : height;
        return new(At(0), At(1), At(2), At(3), At(4));
    }

    /// <summary>
    /// The layout's height in the offered one. For one that it hasn't answered yet, it is what its limits allow.
    /// </summary>
    public double For(double offered)
    {
        if (double.IsInfinity(offered)) return double.IsInfinity(Ideal) ? 0 : Ideal;
        if (Math.Abs(offered - Offered) < 0.5) return Math.Min(Answer, offered);
        return Math.Min(offered, double.IsInfinity(Most) ? offered : Most);
    }
}
