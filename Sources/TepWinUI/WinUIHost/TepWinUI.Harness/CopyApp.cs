using Microsoft.UI.Xaml;
using TepWinUI.Host;

namespace TepWinUI.Harness;

/// <summary>
/// A small app that runs once and takes a while to end, for the "startagain" scenario. It says what
/// happens to it by making empty files named after its process, and closes when it finds one.
/// </summary>
public sealed class CopyApp(string folder) : TepWinUIApplication
{
    public static int Run(string key, string folder)
    {
        RunSingleInstance(key, new[] { "harness" }, () => new CopyApp(folder), opensFiles: true);
        return 0;
    }

    protected override void OnTepLaunched(LaunchActivatedEventArgs args)
    {
        void Say(string what) => File.WriteAllText(PathOf(what), "");
        string PathOf(string what) => Path.Combine(folder, $"{Environment.ProcessId}.{what}");
        if (Directory.GetFiles(folder, "*.closed").Any(IsStillRunning)) Say("early");
        var window = OpenSessionWindow("Copy", Scenarios.Get("firstwindow").CreateSession());
        window.Closed += (_, _) =>
        {
            Say("closed");
            Thread.Sleep(2000); // an app that has much to put away
        };
        window.Activate();
        Say("window");
        var context = new HarnessContext(window.RootHost, []);
        var timer = window.DispatcherQueue.CreateTimer();
        timer.Interval = TimeSpan.FromMilliseconds(100);
        timer.Tick += (_, _) =>
        {
            if (context.HasText("The last link came to page 1")) Say("link");
            if (context.HasText("The last link came to page 1 with My page.txt")) Say("file");
            if (File.Exists(PathOf("throw")))
            {
                timer.Stop();
                static void Fail() => throw new InvalidOperationException("Thrown for a check");
                static async void FailLater() { await Task.Delay(50); Fail(); }
                switch (File.ReadAllText(PathOf("throw")))
                {
                    case "event":
                        window.RootHost.SizeChanged += (_, _) => Fail();
                        window.AppWindow.Resize(new(700, 700));
                        break;
                    case "queued": window.DispatcherQueue.Enqueue(Fail); break;
                    case "timer":
                        var failing = window.DispatcherQueue.CreateTimer();
                        failing.Interval = TimeSpan.FromMilliseconds(50);
                        failing.OnTick(Fail);
                        failing.Start();
                        break;
                    case "async": FailLater(); break;
                }
            }
            if (!File.Exists(PathOf("close"))) return;
            timer.Stop();
            window.Close();
        };
        timer.Start();
    }

    private static bool IsStillRunning(string closed)
    {
        try
        {
            using var process = System.Diagnostics.Process.GetProcessById(int.Parse(Path.GetFileName(closed).Split('.')[0]));
            return !process.HasExited;
        }
        catch (ArgumentException)
        {
            return false;
        }
    }
}
