using TepWinUI.Core;
using Xunit;

namespace TepWinUI.Core.Tests;

public class WindowPlacementTests
{
    private static readonly (int, int, int, int) Work = (0, 0, 1920, 1140);

    [Fact]
    public void ANewWindowStepsAside()
    {
        Assert.Equal((100, 80), WindowPlacement.StepAside((100, 80, 900, 700), [(400, 80)], 60, Work));
        Assert.Equal((160, 140), WindowPlacement.StepAside((100, 80, 900, 700), [(103, 78)], 60, Work));
        Assert.Equal((220, 200), WindowPlacement.StepAside((100, 80, 900, 700), [(100, 80), (160, 140)], 60, Work));
    }

    [Fact]
    public void ANewWindowWithoutRoomStepsToTheEdge()
    {
        // The first is as far right as it goes, and nearly as high as the display.
        Assert.Equal((0, 0), WindowPlacement.StepAside((128, 7, 1792, 1121), [(128, 7)], 60, Work));
        Assert.Equal((60, 0), WindowPlacement.StepAside((128, 7, 1792, 1121), [(128, 7), (0, 0)], 60, Work));
    }

    [Fact]
    public void AWindowThatFillsTheDisplayStays() =>
        Assert.Equal((0, 0), WindowPlacement.StepAside((0, 0, 1920, 1140), [(0, 0)], 60, Work));

    [Fact]
    public void AFrameOnTheDisplayStays() =>
        Assert.Equal((100, 80, 900, 700), WindowPlacement.Fit((100, 80, 900, 700), Work));

    [Fact]
    public void AFrameOverTheEdgeMovesBack() =>
        Assert.Equal((150, 30, 1770, 1110), WindowPlacement.Fit((182, 182, 1770, 1110), Work));

    [Fact]
    public void AFrameLargerThanTheDisplayShrinks() =>
        Assert.Equal((0, 0, 1920, 1140), WindowPlacement.Fit((50, 50, 2600, 1500), Work));

    [Fact]
    public void ADisplayToTheLeftHasNegativeCoordinates() =>
        Assert.Equal((-1920, 0, 1000, 800), WindowPlacement.Fit((-2000, -20, 1000, 800), (-1920, 0, 1920, 1040)));

    [Theory]
    [InlineData(WindowSide.Leading, false, 300, 250)]
    [InlineData(WindowSide.Trailing, false, 1100, 250)]
    [InlineData(WindowSide.Leading, true, 1100, 250)]
    [InlineData(WindowSide.Above, false, 700, 100)]
    [InlineData(WindowSide.Below, false, 700, 500)]
    [InlineData(WindowSide.InPlace, false, 600, 200)]
    public void A_window_goes_to_a_side_of_another(WindowSide side, bool isRightToLeft, int x, int y) =>
        Assert.Equal((x, y), WindowPlacement.Beside((600, 200, 500, 300), side, side is WindowSide.Above or WindowSide.Below ? (300, 100) : (300, 200), Work, isRightToLeft));

    [Fact]
    public void Without_room_it_goes_to_the_other_side_if_there_is_some()
    {
        Assert.Equal((1000, 0), WindowPlacement.Beside((100, 0, 900, 700), WindowSide.Leading, (300, 700), Work, false));
        Assert.Equal((700, 0), WindowPlacement.Beside((1000, 0, 900, 700), WindowSide.Trailing, (300, 700), Work, false));
        // None on either: the side that was asked for, and Fit brings it back onto the display.
        Assert.Equal((-200, 0), WindowPlacement.Beside((100, 0, 1750, 700), WindowSide.Leading, (300, 700), Work, false));
    }
}
