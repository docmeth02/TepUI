namespace TepWinUI.Core;

/// <summary>As in <c>tepui_winui_place</c>.</summary>
public enum WindowSide { Leading, Trailing, Above, Below, InPlace }

/// <summary>Where a window goes so that all of it is on its display.</summary>
public static class WindowPlacement
{
    /// <summary>
    /// The frame moved, and shrunk if it must be, to lie inside the work area (the display
    /// without the taskbar). A frame that already does is returned as it is. All in pixels.
    /// </summary>
    public static (int X, int Y, int Width, int Height) Fit(
        (int X, int Y, int Width, int Height) frame, (int X, int Y, int Width, int Height) workArea)
    {
        var width = Math.Min(frame.Width, workArea.Width);
        var height = Math.Min(frame.Height, workArea.Height);
        return (Math.Clamp(frame.X, workArea.X, workArea.X + workArea.Width - width),
                Math.Clamp(frame.Y, workArea.Y, workArea.Y + workArea.Height - height), width, height);
    }

    /// <summary>
    /// The top left corner of a window beside another one, in the middle of that side. Where there is no room, and there
    /// is on the other side, it goes there. All in pixels.
    /// </summary>
    public static (int X, int Y) Beside(
        (int X, int Y, int Width, int Height) other, WindowSide side, (int Width, int Height) size,
        (int X, int Y, int Width, int Height) workArea, bool isRightToLeft)
    {
        if (side == WindowSide.InPlace) return (other.X, other.Y);
        var isAcross = side is WindowSide.Leading or WindowSide.Trailing;
        var (start, length, own, from, room) = isAcross
            ? (other.X, other.Width, size.Width, workArea.X, workArea.Width) : (other.Y, other.Height, size.Height, workArea.Y, workArea.Height);
        var (before, after) = (start - own, start + length);
        var isBefore = side == WindowSide.Above || isAcross && side == WindowSide.Leading != isRightToLeft;
        var (fitsBefore, fitsAfter) = (before >= from, after + own <= from + room);
        var at = (isBefore ? fitsBefore || !fitsAfter : !fitsAfter && fitsBefore) ? before : after;
        return isAcross ? (at, other.Y + (other.Height - size.Height) / 2) : (other.X + (other.Width - size.Width) / 2, at);
    }

    /// <summary>
    /// Where a new window goes so that it isn't exactly over another: down and to the right by a title bar until no other
    /// one starts there. Where it would leave the work area it starts again from that edge. All in pixels.
    /// </summary>
    public static (int X, int Y) StepAside(
        (int X, int Y, int Width, int Height) frame, IReadOnlyCollection<(int X, int Y)> others, int step,
        (int X, int Y, int Width, int Height) workArea)
    {
        var (x, y) = (frame.X, frame.Y);
        for (var tries = 0; tries < 50; tries++)
        {
            if (!others.Any(o => Math.Abs(o.X - x) < step / 2 && Math.Abs(o.Y - y) < step / 2)) return (x, y);
            x += step;
            y += step;
            if (x + frame.Width > workArea.X + workArea.Width) x = workArea.X;
            if (y + frame.Height > workArea.Y + workArea.Height) y = workArea.Y;
        }
        return (frame.X, frame.Y); // no room beside them: a window that fills the display
    }
}
