using TepWinUI.Core;
using Xunit;

namespace TepWinUI.Core.Tests;

public class ResizePacerTests
{
    private static TimeSpan Ms(double ms) => TimeSpan.FromMilliseconds(ms);

    [Fact]
    public void AQuickAppGetsEverySize()
    {
        var pacer = new ResizePacer();
        pacer.Resized(Ms(1000));
        Assert.Equal(TimeSpan.Zero, pacer.Delay(Ms(1000)));
        pacer.Sent(Ms(10));
        pacer.Resized(Ms(1016));
        Assert.Equal(TimeSpan.Zero, pacer.Delay(Ms(1016)));
    }

    [Fact]
    public void ASlowAppWaitsForTheDragToRest()
    {
        var pacer = new ResizePacer();
        pacer.Sent(Ms(200));
        pacer.Resized(Ms(1000));
        Assert.Equal(ResizePacer.Rest, pacer.Delay(Ms(1000)));
        pacer.Resized(Ms(1030)); // still dragging: the wait starts again
        Assert.Equal(Ms(100), pacer.Delay(Ms(1050)));
        Assert.Equal(TimeSpan.Zero, pacer.Delay(Ms(1150)));
    }

    [Fact]
    public void SizesOfAQuickAppAreOverdueAfterAWhileInTheQueue()
    {
        var pacer = new ResizePacer();
        pacer.Sent(Ms(10));
        pacer.Resized(Ms(1190));
        Assert.False(pacer.IsOverdue(queuedAt: Ms(1000), Ms(1190)));
        pacer.Resized(Ms(1200));
        Assert.True(pacer.IsOverdue(queuedAt: Ms(1000), Ms(1200)));
    }

    [Fact]
    public void SizesThatWaitForTheDragToRestAreNeverOverdue()
    {
        var pacer = new ResizePacer();
        pacer.Sent(Ms(101));
        for (var now = 1000; now <= 3000; now += 16)
        {
            pacer.Resized(Ms(now));
            Assert.False(pacer.IsOverdue(queuedAt: Ms(1000), Ms(now)));
        }
    }

    [Fact]
    public void SizesThatNoResizeCausedAreNotHeldBack()
    {
        var pacer = new ResizePacer();
        pacer.Sent(Ms(500));
        Assert.Equal(TimeSpan.Zero, pacer.Delay(Ms(1000)));
        pacer.Resized(Ms(1000));
        Assert.Equal(TimeSpan.Zero, pacer.Delay(Ms(5000)));
    }

    [Fact]
    public void ALayoutThatChangesOnceDoesNotTellHowLongAStepTakes()
    {
        var pacer = new ResizePacer();
        pacer.Sent(Ms(10));
        pacer.Sent(Ms(200), broughtViews: true);
        pacer.Resized(Ms(1000));
        Assert.Equal(TimeSpan.Zero, pacer.Delay(Ms(1000)));
        pacer.Sent(Ms(200), broughtViews: true); // it does if every step brings other views
        Assert.Equal(ResizePacer.Rest, pacer.Delay(Ms(1000)));
        pacer.Sent(Ms(10));
        Assert.Equal(TimeSpan.Zero, pacer.Delay(Ms(1000)));
    }

    [Fact]
    public void StepsThatAreFarApartAreStillOneDrag()
    {
        var pacer = new ResizePacer();
        pacer.Sent(Ms(200));
        pacer.Resized(Ms(1000));
        pacer.Resized(Ms(1110));
        pacer.Resized(Ms(1130));
        Assert.Equal(Ms(130), pacer.Delay(Ms(1330))); // three times the slowest step, 110 ms
        pacer.Resized(Ms(1700));
        Assert.Equal(Ms(600), pacer.Delay(Ms(1700))); // but never very long
        pacer.Resized(Ms(9000)); // another drag
        Assert.Equal(ResizePacer.Rest, pacer.Delay(Ms(9000)));
    }

    [Fact]
    public void AViewHasOneFirstSizeAndOneMoreIfASideWasMissing()
    {
        Assert.False(ResizePacer.IsFirstSize(null, 0, 0));
        Assert.True(ResizePacer.IsFirstSize(null, 428, 577));
        Assert.True(ResizePacer.IsFirstSize((0, 0), 428, 577));
        Assert.True(ResizePacer.IsFirstSize(null, 428, 0));
        Assert.False(ResizePacer.IsFirstSize((428, 0), 430, 0));
        Assert.True(ResizePacer.IsFirstSize((428, 0), 430, 577));
        Assert.False(ResizePacer.IsFirstSize((428, 577), 430, 577));
        Assert.False(ResizePacer.IsFirstSize((428, 577), 430, 0));
    }

    [Fact]
    public void ANewLayoutGetsItsFirstSizesInADrag()
    {
        var pacer = new ResizePacer();
        pacer.Sent(Ms(200));
        pacer.Resized(Ms(1000));
        Assert.True(pacer.TakesFirstSizes(Ms(1000)));
        pacer.SentFirstSizes(Ms(1090), Ms(90));
        Assert.True(pacer.TakesFirstSizes(Ms(1090))); // the readers inside the new ones
        Assert.Equal(ResizePacer.Rest, pacer.Delay(Ms(1000))); // the others wait as before
    }

    [Fact]
    public void FirstSizesAllAlongADragTakeAQuarterOfItsTime()
    {
        var pacer = new ResizePacer();
        double now = 0, spent = 0;
        while (now < 10_000)
        {
            if (pacer.TakesFirstSizes(Ms(now)))
            {
                now += 40;
                spent += 40;
                pacer.SentFirstSizes(Ms(now), Ms(40));
            }
            else now += 16;
        }
        Assert.InRange(spent, 2300, 2800);
    }

    [Fact]
    public void ExpensiveFirstSizesGoOnceAndThenWait()
    {
        var pacer = new ResizePacer();
        pacer.SentFirstSizes(Ms(400), Ms(400));
        Assert.False(pacer.TakesFirstSizes(Ms(400)));
        Assert.False(pacer.TakesFirstSizes(Ms(1300)));
        Assert.True(pacer.TakesFirstSizes(Ms(1500)));
    }

    [Fact]
    public void AFirstStepThatIsALittleSlowGetsAnother()
    {
        var pacer = new ResizePacer();
        pacer.Resized(Ms(1000));
        pacer.Sent(Ms(45));
        Assert.Equal(TimeSpan.Zero, pacer.Delay(Ms(1000)));
        pacer.Sent(Ms(24)); // and the drag goes on
        pacer.Sent(Ms(45));
        Assert.Equal(TimeSpan.Zero, pacer.Delay(Ms(1000)));
        pacer.Sent(Ms(45), now: Ms(1000)); // two in a row are no exception
        Assert.Equal(ResizePacer.Rest, pacer.Delay(Ms(1000)));
        pacer.Sent(Ms(45), now: Ms(1000)); // nor is the one at the drag's end
        Assert.Equal(ResizePacer.Rest, pacer.Delay(Ms(1000)));
    }

    [Fact]
    public void OneSlowStepAmongQuickOnesDoesNotDecide()
    {
        var pacer = new ResizePacer();
        pacer.Resized(Ms(1000));
        pacer.Sent(Ms(13), now: Ms(1000));
        pacer.Sent(Ms(76), now: Ms(1000), took: Ms(90));
        Assert.Equal(TimeSpan.Zero, pacer.Delay(Ms(1000)));
        pacer.Sent(Ms(76), now: Ms(1000)); // but two in a row do
        Assert.Equal(ResizePacer.Rest, pacer.Delay(Ms(1000)));

        pacer.Sent(Ms(13), now: Ms(1000));
        pacer.Sent(Ms(141), now: Ms(1000)); // and one that would be felt as a halt
        Assert.Equal(ResizePacer.Rest, pacer.Delay(Ms(1000)));

        pacer.Sent(Ms(13), now: Ms(1000));
        pacer.Sent(Ms(20), resizedWindow: false, broughtViews: true, newPage: true); // quick was another page
        pacer.Sent(Ms(76), now: Ms(1000));
        Assert.Equal(ResizePacer.Rest, pacer.Delay(Ms(1000)));
    }

    [Fact]
    public void AStepThatIsMuchTooSlowGetsNoOther()
    {
        var pacer = new ResizePacer();
        pacer.Resized(Ms(1000));
        pacer.Sent(Ms(61), now: Ms(1000));
        Assert.Equal(ResizePacer.Rest, pacer.Delay(Ms(1000)));
    }

    /// <summary>A hand that moves on for five seconds, a step every 20 ms unless the app holds the window up.</summary>
    private static (int Sizes, int Steps) Drag(ResizePacer pacer, double cost, double? took = null, bool broughtViews = false)
    {
        double now = 10_000, queued = now;
        int sizes = 0, steps = 0;
        while (now < 15_000)
        {
            pacer.Resized(Ms(now));
            steps++;
            var isDue = pacer.Delay(Ms(now)) == TimeSpan.Zero;
            Assert.True(isDue || !pacer.IsOverdue(Ms(queued), Ms(now)));
            if (isDue)
            {
                now += took ?? cost;
                sizes++;
                pacer.Sent(Ms(cost), broughtViews: broughtViews, now: Ms(now), took: Ms(took ?? cost));
                queued = now;
            }
            now += 20;
        }
        return (sizes, steps);
    }

    [Theory]
    [InlineData(45, 18, 24)]
    [InlineData(69, 12, 16)]
    [InlineData(71, 0, 0)]
    [InlineData(400, 0, 0)]
    public void AnAppThatIsALittleSlowGetsSizesForAShareOfTheDrag(double cost, int fewest, int most)
    {
        var pacer = new ResizePacer();
        pacer.Sent(Ms(cost), now: Ms(1000));
        pacer.Sent(Ms(cost), now: Ms(2000));
        var (sizes, steps) = Drag(pacer, cost);
        Assert.InRange(sizes, fewest, most);
        Assert.InRange(steps, 195, 250);
    }

    [Fact]
    public void WhatTheLayoutTakesAfterwardsCountsToo()
    {
        var pacer = new ResizePacer();
        pacer.Sent(Ms(61), now: Ms(1000), took: Ms(130));
        Assert.Equal(0, Drag(pacer, 61, 130).Sizes);
        // It says nothing about another page, whether a click or the window's size brought that.
        pacer.Sent(Ms(61), broughtViews: true, newPage: true, now: Ms(2000), took: Ms(130));
        Assert.True(Drag(pacer, 61).Sizes > 0);
    }

    [Fact]
    public void APageWhereEveryStepBringsViewsIsJudgedByThem()
    {
        var pacer = new ResizePacer();
        pacer.Sent(Ms(61), broughtViews: true, now: Ms(1000), took: Ms(150));
        pacer.Sent(Ms(61), broughtViews: true, now: Ms(2000), took: Ms(150));
        Assert.Equal(0, Drag(pacer, 61, 150, broughtViews: true).Sizes);
        pacer.Sent(Ms(61), broughtViews: true, now: Ms(3000), took: Ms(61));
        Assert.True(Drag(pacer, 61, broughtViews: true).Sizes > 0);
    }

    [Fact]
    public void AStepThatBroughtViewsIsPaidForAndTheDragGoesOn()
    {
        var pacer = new ResizePacer();
        pacer.Sent(Ms(61), now: Ms(1000));
        pacer.Sent(Ms(200), broughtViews: true, now: Ms(2000));
        for (var now = 2000; now < 2800; now += 20)
        {
            pacer.Resized(Ms(now));
            Assert.NotEqual(TimeSpan.Zero, pacer.Delay(Ms(now)));
        }
        pacer.Resized(Ms(2800));
        Assert.Equal(TimeSpan.Zero, pacer.Delay(Ms(2800)));
    }

    [Fact]
    public void ADragThatRestsDoesNotWaitForTheShare()
    {
        var pacer = new ResizePacer();
        pacer.Sent(Ms(90), now: Ms(1000)); // its next turn is at 1360
        pacer.Resized(Ms(1010));
        Assert.Equal(ResizePacer.Rest, pacer.Delay(Ms(1010)));
        Assert.Equal(TimeSpan.Zero, pacer.Delay(Ms(1130)));
    }

    [Fact]
    public void ASmallUpdateDoesNotTellHowLongAStepTakes()
    {
        var pacer = new ResizePacer();
        pacer.Sent(Ms(1000));
        pacer.Sent(Ms(9), resizedWindow: false); // one text's size
        pacer.Resized(Ms(5000));
        Assert.Equal(ResizePacer.Rest, pacer.Delay(Ms(5000)));
    }

    [Fact]
    public void AnUpdateBetweenStepsThatTakesLongCounts()
    {
        var pacer = new ResizePacer();
        pacer.Sent(Ms(5));
        pacer.Sent(Ms(180), resizedWindow: false);
        pacer.Resized(Ms(1000));
        Assert.Equal(ResizePacer.Rest, pacer.Delay(Ms(1000)));
    }

    [Theory]
    [InlineData(1300, true)] // a page of charts, whose next size took 1,000 ms
    [InlineData(100, false)]
    public void ANewPageIsJudgedByTheTimeItTookToBuild(double cost, bool waits)
    {
        var pacer = new ResizePacer();
        pacer.Sent(Ms(waits ? 5 : 500)); // the page before
        pacer.Sent(Ms(cost), resizedWindow: false, broughtViews: true, newPage: true);
        pacer.Sent(Ms(2), resizedWindow: false);
        pacer.Resized(Ms(5000));
        Assert.Equal(waits ? ResizePacer.Rest : TimeSpan.Zero, pacer.Delay(Ms(5000)));
    }

    [Fact]
    public void AFewNewViewsAreNotANewPage()
    {
        var pacer = new ResizePacer();
        pacer.Sent(Ms(500));
        pacer.Sent(Ms(20), resizedWindow: false, broughtViews: true); // a popover's
        pacer.Sent(Ms(20), resizedWindow: false, broughtViews: true);
        pacer.Resized(Ms(5000));
        Assert.Equal(ResizePacer.Rest, pacer.Delay(Ms(5000)));
    }

    [Fact]
    public void AnAppThatBecameQuickGetsThemAgain()
    {
        var pacer = new ResizePacer();
        pacer.Sent(Ms(200));
        pacer.Sent(Ms(5));
        pacer.Resized(Ms(1000));
        Assert.Equal(TimeSpan.Zero, pacer.Delay(Ms(1000)));
    }
}
