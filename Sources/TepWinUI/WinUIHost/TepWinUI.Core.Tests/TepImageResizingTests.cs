using TepWinUI.Core;
using Xunit;

namespace TepWinUI.Core.Tests;

public class TepImageResizingTests
{
    /// <summary>12 by 12 points: green says the column, red the row.</summary>
    private static TepPixels Image(int scale)
    {
        var side = 12 * scale;
        var pixels = new byte[side * side * 4];
        for (var y = 0; y < side; y++) for (var x = 0; x < side; x++)
            new byte[] { 0, (byte)(20 * (x / scale)), (byte)(20 * (y / scale)), 255 }.CopyTo(pixels, (y * side + x) * 4);
        return new(pixels, side, side);
    }

    /// <summary>The column of the image that is in each point across 30, and the row in each down 20.</summary>
    private static (int[] Across, int[] Down) Shown(TepImageResizing resizing, int scale = 1, double density = 1)
    {
        var drawn = resizing.Draw(Image(scale), scale, (int)(30 * density), (int)(20 * density), density, isSharp: true);
        int At(double x, double y, int channel) => (drawn.Bgra[((int)(y * density) * drawn.Width + (int)(x * density)) * 4 + channel] + 10) / 20;
        return (Enumerable.Range(0, 30).Select(x => At(x + 0.5, 10.2, 1)).ToArray(), Enumerable.Range(0, 20).Select(y => At(15.2, y + 0.5, 2)).ToArray());
    }

    private static void Expect((int[] Across, int[] Down) shown, Func<int, int> across, Func<int, int> down)
    {
        Assert.Equal(Enumerable.Range(0, 30).Select(across), shown.Across);
        Assert.Equal(Enumerable.Range(0, 20).Select(down), shown.Down);
    }

    // These are what SwiftUI draws on macOS 27.
    [Theory]
    [InlineData(1)]
    [InlineData(2)]
    public void TilesRepeatFromTheCorner(double density)
    {
        Expect(Shown(new(IsTiled: true), density: density), x => x % 12, y => y % 12);
        Expect(Shown(new(IsTiled: true, X: 0.25, Y: 0.5, Width: 0.5, Height: 0.5), density: density), x => 3 + (x + 3) % 6, y => 6 + y % 6);
        Expect(Shown(new(IsTiled: true, Scale: 2), density: density), x => x / 2 % 12, y => y / 2);
    }

    [Theory]
    [InlineData(1)]
    [InlineData(1.5)]
    [InlineData(2)]
    public void CapsKeepTheirSize(double density)
    {
        Expect(Shown(new(2, 3, 4, 5, IsTiled: true), scale: 2, density),
            x => x < 3 ? x : x < 25 ? 3 + (x - 3) % 4 : x - 18, y => y < 2 ? y : y < 16 ? 2 + (y - 2) % 6 : y - 8);
        var (across, down) = Shown(new(2, 3, 4, 5), density: density);
        Assert.Equal([0, 1, 2], across[..3]);
        Assert.Equal([7, 8, 9, 10, 11], across[25..]);
        Assert.Equal([0, 1], down[..2]);
        Assert.Equal([8, 9, 10, 11], down[16..]);
        Assert.Equal(across.Order(), across);
    }

    [Fact]
    public void CapsShrinkOnlyWithoutRoom()
    {
        var drawn = new TepImageResizing(Leading: 6, Trailing: 6).Draw(Image(1), 1, 6, 1, 1, isSharp: true);
        Assert.Equal([1, 3, 5, 7, 9, 11], Enumerable.Range(0, 6).Select(x => drawn.Bgra[x * 4 + 1] / 20));
    }

    [Fact]
    public void AnImageMadeSmallerMixesAllOfItsPixels()
    {
        var stripes = new TepPixels([0, 0, 0, 255, 200, 200, 200, 255, 0, 0, 0, 255, 200, 200, 200, 255], 4, 1);
        Assert.Equal([100, 100, 100, 255], new TepImageResizing().Draw(stripes, 1, 1, 1, 1, isSharp: false).Bgra);
    }

    [Fact]
    public void ATintKeepsTheShape() =>
        Assert.Equal([15, 10, 5, 25, 0, 0, 0, 0], new TepPixels([0, 0, 50, 50, 0, 0, 0, 0], 2, 1).Tinted(51, 102, 153, 0.5).Bgra);
}
