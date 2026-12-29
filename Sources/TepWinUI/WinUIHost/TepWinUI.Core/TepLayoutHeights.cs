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
        return Math.Max(Least, Math.Min(offered, Most));
    }
}

/// <summary>The sizes that a custom Layout asked one of its views about; an infinite width stands for none.</summary>
public sealed class TepAskedSizes(IReadOnlyList<(double Width, double Height)> sizes) : IEquatable<TepAskedSizes>
{
    public IReadOnlyList<(double Width, double Height)> Sizes { get; } = sizes;

    internal static TepAskedSizes? Parse(JsonElement node)
    {
        if (!node.TryGetProperty("askedSizes", out var list) || list.ValueKind != JsonValueKind.Array) return null;
        var sides = list.EnumerateArray().Select(side => side.GetDouble()).ToArray();
        return new(sides.Chunk(2).Where(size => size.Length == 2).Select(size => (size[0] < 0 ? double.PositiveInfinity : size[0], size[1])).ToList());
    }

    public bool Equals(TepAskedSizes? other) => other is not null && Sizes.SequenceEqual(other.Sizes);
    public override bool Equals(object? other) => Equals(other as TepAskedSizes);
    public override int GetHashCode() => Sizes.Count == 0 ? 0 : HashCode.Combine(Sizes.Count, Sizes[0]);
}

/// <summary>The size a view has in the slot <c>Handle</c> when it is offered one that its layout asked about.</summary>
public readonly record struct TepSizeAnswer(ulong Handle, double AskedWidth, double AskedHeight, double Width, double Height);
