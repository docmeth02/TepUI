namespace TepWinUI.Core;

/// <summary>
/// The app waits for a picture of a view in the middle of its own work, while the UI thread goes on. Until
/// the picture is there only its session may reach the app. What the others have to say waits, in its order.
/// </summary>
public sealed class TepPictureTurns
{
    private readonly Stack<ulong> _drawn = new();
    private readonly List<Action> _held = [];

    /// <summary>Whether the app can't be reached from the window of this session now.</summary>
    public bool IsClosedTo(ulong session) => _drawn.TryPeek(out var drawn) && drawn != session;

    public bool HasHeld => _held.Count > 0;

    /// <summary>A picture can need another one, such as a canvas in it for its symbols.</summary>
    public void Draw(ulong session, Action draw)
    {
        _drawn.Push(session);
        try { draw(); }
        finally { _drawn.Pop(); }
    }

    /// <summary>Whether the call has to wait. Then it is made later. If not, those that waited have been made.</summary>
    public bool Holds(ulong session, Action call)
    {
        if (IsClosedTo(session))
        {
            _held.Add(call);
            return true;
        }
        Release();
        return false;
    }

    /// <summary>Makes the calls that waited. One that still has to waits again.</summary>
    public void Release()
    {
        if (_held.Count == 0) return;
        var calls = _held.ToArray();
        _held.Clear();
        foreach (var call in calls) call();
    }
}
