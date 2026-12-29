using TepWinUI.Core;
using Xunit;

namespace TepWinUI.Core.Tests;

public class IncomingLinksTests
{
    private readonly IncomingLinks _links = new(["sample", "sample-auth"]);
    private readonly List<string> _delivered = [];

    [Fact]
    public void ALinkWaitsForTheAppAndArrivesOnce()
    {
        _links.Receive("sample://item/1");
        _links.Connect(_delivered.Add);
        _links.Receive("sample://item/2");
        _links.Connect(_delivered.Add);
        Assert.Equal(["sample://item/1", "sample://item/2"], _delivered);
    }

    [Theory]
    [InlineData("\"C:\\Program Files\\Sample App\\Sample.exe\" \"sample://item/1?q=a%20b\"", "sample://item/1?q=a%20b")]
    [InlineData("Sample.exe SAMPLE-AUTH:done", "SAMPLE-AUTH:done")]
    [InlineData("Sample.exe \"sample://item/1\" --flag sample://item/2", "sample://item/1")]
    public void TheCommandLineCarriesTheLink(string commandLine, string expected)
    {
        _links.Connect(_delivered.Add);
        _links.ReceiveCommandLine(commandLine);
        Assert.Equal([expected], _delivered);
    }

    [Fact]
    public void FilesArriveAsLinksToThem()
    {
        var folder = Directory.CreateTempSubdirectory("tep files #1").FullName;
        try
        {
            var (program, page, second) = (Path.Combine(folder, "Sample.exe"), Path.Combine(folder, "My page 100%.txt"), Path.Combine(folder, "b.txt"));
            foreach (var path in new[] { program, page, second }) File.WriteAllText(path, "");
            var files = new IncomingLinks(["sample"], opensFiles: true);
            files.ReceiveCommandLine($"\"{program}\" \"{page}\" \"{second}\" --theme \"{second}\" \"{folder}\" \"{page}.gone\" b.txt");
            files.Connect(_delivered.Add);
            Assert.Equal([page, second], _delivered.Select(link => new Uri(link).LocalPath));
            Assert.All(_delivered, link => Assert.StartsWith("file:///", link));

            // An app that takes only links gets none.
            _delivered.Clear();
            _links.Connect(_delivered.Add);
            _links.ReceiveCommandLine($"\"{program}\" \"{page}\"");
            _links.ReceiveFile(page);
            Assert.Empty(_delivered);
        }
        finally
        {
            Directory.Delete(folder, true);
        }
    }

    [Theory]
    [InlineData("C:\\sample.exe")]
    [InlineData("Sample.exe other://item/1")]
    [InlineData("Sample.exe samples://item/1")]
    [InlineData("")]
    [InlineData(null)]
    public void AnythingElseIsNotALink(string? commandLine)
    {
        _links.Connect(_delivered.Add);
        _links.ReceiveCommandLine(commandLine);
        _links.Receive(commandLine);
        Assert.Empty(_delivered);
    }
}
