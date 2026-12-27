using TepWinUI.Core;
using Xunit;

namespace TepWinUI.Core.Tests;

public sealed class AccessLettersTests
{
    [Theory]
    [InlineData("File,Edit,View", "F,E,V")]
    [InlineData("Copy,Cut,Paste", "C,U,P")]                  // any letter, when the first is taken
    [InlineData("Save,Save As", "S,A")]                      // another word's first letter goes before those
    [InlineData("Close All,Copy,Open", "C,P,O")]             // first letters go before all others
    [InlineData("10 Minutes,\u2026 Edit,édition", "1,E,É")] // digits, and the title's own letters
    [InlineData("A,a,", "A,-,-")]                            // none left
    [InlineData("\u6587\u4EF6,\u6587\u4EF6 (F)", "-,F")]     // needs an input method, unless a letter is given
    public void TakesALetterOfEachTitleOnce(string titles, string expected)
        => Assert.Equal(expected, string.Join(",", AccessLetters.For(titles.Split(',')).Select(l => l ?? "-")));

    [Fact]
    public void LeavesTheLettersOfShortcuts() => Assert.Equal(new[] { "I", "E" }, AccessLetters.For(new[] { "File", "Edit" }, "f"));
}
