using System.Text.Json;
using TepWinUI.Core;
using Xunit;

namespace TepWinUI.Core.Tests;

public class SharedContentTests
{
    [Fact]
    public void ALinkGoesAsOneAndAsText()
    {
        var content = SharedContent.From(["Look at this", "https://example.com/a?b=1"])!;
        Assert.Equal("Look at this", content.Title);
        Assert.Equal("Look at this\nhttps://example.com/a?b=1", content.Text);
        Assert.Equal(new Uri("https://example.com/a?b=1"), content.WebLink);
        Assert.Empty(content.Files);
    }

    [Fact]
    public void AFileGoesAsAFile()
    {
        var content = SharedContent.From([new Uri(@"C:\Some folder\Plan 1.pdf").AbsoluteUri])!;
        Assert.Equal([@"C:\Some folder\Plan 1.pdf"], content.Files);
        Assert.Equal("Plan 1.pdf", content.Title);
        Assert.Null(content.Text);
        Assert.Null(content.WebLink);
    }

    [Fact]
    public void APathInAWordIsNoFile()
    {
        var content = SharedContent.From([@"C:\Some folder\Plan 1.pdf"])!;
        Assert.Empty(content.Files);
        Assert.Equal(@"C:\Some folder\Plan 1.pdf", content.Text);
    }

    [Fact]
    public void ThereIsAlwaysATitleAndItIsShort()
    {
        Assert.Equal("One", SharedContent.From(["One\nTwo"])!.Title);
        var title = SharedContent.From([new string('a', 300)])!.Title;
        Assert.Equal(80, title.Length);
        Assert.Null(SharedContent.From(["", " "]));
    }

    [Fact]
    public void TheCommandCarriesTheItems()
    {
        var command = JsonSerializer.Deserialize<TepWinUIHostCommand>("""{"action":"share","id":"","sessionID":3,"shared":["a","b"]}""")!;
        Assert.Equal(3ul, command.SessionId);
        Assert.Equal(["a", "b"], command.Shared!);
    }
}
