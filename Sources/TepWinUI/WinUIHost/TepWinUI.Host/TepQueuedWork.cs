using Microsoft.UI.Dispatching;

namespace TepWinUI.Host;

/// <summary>
/// Work for later on the UI thread. An error in it ends the app, as everywhere, but WinUI tells nobody of it
/// (<see cref="Microsoft.UI.Xaml.Application.UnhandledException"/> is for its events). So it is put on record here first.
/// </summary>
internal static class TepQueuedWork
{
    // The names differ from WinUI's, which would be taken instead.
    internal static bool Enqueue(this DispatcherQueue queue, Action work) => queue.TryEnqueue(() => Do(work));

    internal static bool Enqueue(this DispatcherQueue queue, DispatcherQueuePriority priority, Action work) => queue.TryEnqueue(priority, () => Do(work));

    internal static void OnTick(this DispatcherQueueTimer timer, Action work) => timer.Tick += (_, _) => Do(work);

    private static void Do(Action work)
    {
        try { work(); }
        catch (Exception error) when (Note(error)) { }
    }

    /// <summary>Catches nothing: the error goes on from where it was.</summary>
    private static bool Note(Exception error)
    {
        TepWinUIApplication.Record(error);
        return false;
    }

    /// <summary>What follows an <c>await</c> comes back to the UI thread through this, and an error in an <c>async</c> handler does too.</summary>
    internal sealed class Context(DispatcherQueue queue) : SynchronizationContext
    {
        public override void Post(SendOrPostCallback d, object? state) => queue.Enqueue(() => d(state));
        public override void Send(SendOrPostCallback d, object? state) => throw new NotSupportedException();
        public override SynchronizationContext CreateCopy() => new Context(queue);
    }
}
