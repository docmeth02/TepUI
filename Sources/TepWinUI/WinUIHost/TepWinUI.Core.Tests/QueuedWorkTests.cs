using System.Runtime.CompilerServices;
using System.Text.RegularExpressions;
using Xunit;

namespace TepWinUI.Core.Tests;

public class QueuedWorkTests
{
    private static string Here([CallerFilePath] string path = "") => Path.GetDirectoryName(path)!;

    [Fact]
    public void QueuedWorkAndTimersPutTheirErrorsOnRecord()
    {
        var host = Path.Combine(Here(), "..", "TepWinUI.Host");
        var raw = Directory.GetFiles(host, "*.cs")
            .Where(file => Path.GetFileName(file) != "TepQueuedWork.cs")
            .SelectMany(file => File.ReadLines(file).Select((line, i) => (Place: $"{Path.GetFileName(file)}:{i + 1}", Line: line)))
            .Where(l => Regex.IsMatch(l.Line, @"\.TryEnqueue\(|\.Tick \+=|new DispatcherQueueSynchronizationContext"))
            .Select(l => l.Place)
            .ToList();
        Assert.True(raw.Count == 0, "Use Enqueue and OnTick of TepQueuedWork: WinUI tells nobody of an error there. " + string.Join(", ", raw));
    }
}
