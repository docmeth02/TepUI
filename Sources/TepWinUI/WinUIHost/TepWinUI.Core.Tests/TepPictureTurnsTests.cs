using TepWinUI.Core;
using Xunit;

namespace TepWinUI.Core.Tests;

public sealed class TepPictureTurnsTests
{
    [Fact]
    public void OnlyTheDrawnSessionReachesTheAppAndTheOthersFollowInTheirOrder()
    {
        var turns = new TepPictureTurns();
        var heard = new List<string>();
        void Say(ulong session, string what)
        {
            if (!turns.Holds(session, () => Say(session, what))) heard.Add($"{session} {what}");
        }

        Say(1, "before");
        turns.Draw(7, () =>
        {
            Say(1, "click");
            Say(7, "size");
            turns.Draw(8, () =>
            {
                Say(7, "place");
                Say(8, "size");
                Say(2, "wake");
                Assert.True(turns.IsClosedTo(7));
            });
            Say(7, "more");
            Say(1, "text");
        });
        Assert.Equal(new[] { "1 before", "7 size", "8 size", "7 place", "7 more" }, heard);
        Assert.True(turns.HasHeld);
        Say(1, "next");
        Assert.Equal(new[] { "1 click", "2 wake", "1 text", "1 next" }, heard.Skip(5));
        Assert.False(turns.HasHeld);
    }

    [Fact]
    public void AFailedPictureLetsTheOthersOn()
    {
        var turns = new TepPictureTurns();
        Assert.Throws<InvalidOperationException>(() => turns.Draw(7, () => throw new InvalidOperationException()));
        Assert.False(turns.IsClosedTo(1));
    }
}
