using System.Runtime.InteropServices;
using Microsoft.UI.Dispatching;
using Microsoft.UI.Windowing;
using TepWinUI.Core;

namespace TepWinUI.Host;

// A window opens as the person left it, as on a Mac. Only its first opening has the size that the app gives it.
public sealed partial class TepWinUIWindow
{
    private bool _hasKeptFrame, _isShowing, _wasShown;
    private (double X, double Y, double Width, double Height, bool IsMaximized)? _lastFrame;
    private DispatcherQueueTimer? _frameTimer;

    /// <summary>Whether the size and place that the app asks for don't count, as the person has chosen others.</summary>
    private bool IgnoresFirstSize => _hasKeptFrame && !_wasShown;

    /// <summary>Call it before the window is first shown.</summary>
    internal void TakeKeptFrame()
    {
        if (_nativeBridge is null) return;
        AppWindow.Changed += OnFrameChanged;
        if (_nativeBridge.KeptFrame is not { } kept) return;
        // On its display first: the size in pixels depends on that one.
        AppWindow.Move(new((int)kept.X, (int)kept.Y));
        var scale = Math.Max(1, GetDpiForWindow(Handle) / 96.0);
        var work = DisplayArea.GetFromWindowId(AppWindow.Id, DisplayAreaFallback.Nearest).WorkArea;
        var (x, y, width, height) = WindowPlacement.Fit(
            ((int)kept.X, (int)kept.Y, (int)Math.Round(kept.Width * scale), (int)Math.Round(kept.Height * scale)), (work.X, work.Y, work.Width, work.Height));
        AppWindow.MoveAndResize(new(x, y, width, height));
        if (kept.IsMaximized && AppWindow.Presenter is OverlappedPresenter presenter) presenter.Maximize();
        _hasKeptFrame = true;
    }

    private void OnFrameChanged(AppWindow window, AppWindowChangedEventArgs args)
    {
        if (!window.IsVisible) return;
        if (!_wasShown)
        {
            if (_isShowing) return;
            _isShowing = true;
            // Maximizing shows it too, before the program has given it a size: after the code that opens it.
            _ = DispatcherQueue.TryEnqueue(() =>
            {
                _wasShown = true;
                _lastFrame = CurrentFrame(); // what the app chose isn't kept: a later version of it can choose another
            });
            return;
        }
        if (!args.DidPositionChange && !args.DidSizeChange && !args.DidPresenterChange) return;
        if (_frameTimer is null)
        {
            _frameTimer = DispatcherQueue.CreateTimer();
            _frameTimer.Interval = TimeSpan.FromMilliseconds(400);
            _frameTimer.IsRepeating = false;
            _frameTimer.Tick += (_, _) => KeepFrame();
        }
        _frameTimer.Start(); // again from the start, while it is moved
    }

    /// <summary>Call it before the window goes, too: it may just have been moved.</summary>
    internal void KeepFrame()
    {
        _frameTimer?.Stop();
        if (!_wasShown || CurrentFrame() is not { } frame || frame == _lastFrame) return;
        _lastFrame = frame;
        if (_nativeBridge is not null) _nativeBridge.KeptFrame = frame;
    }

    /// <summary>The window's frame when it is neither maximized nor minimized, also while it is.</summary>
    private (double X, double Y, double Width, double Height, bool IsMaximized)? CurrentFrame()
    {
        if (AppWindow.Presenter is not OverlappedPresenter) return null; // full screen: as it was before
        var placed = new WINDOWPLACEMENT { length = Marshal.SizeOf<WINDOWPLACEMENT>() };
        if (!GetWindowPlacement(Handle, ref placed)) return null;
        var area = DisplayArea.GetFromWindowId(AppWindow.Id, DisplayAreaFallback.Nearest);
        // It leaves out a taskbar at the left or the top.
        var (left, top) = (area.WorkArea.X - area.OuterBounds.X, area.WorkArea.Y - area.OuterBounds.Y);
        var scale = Math.Max(1, GetDpiForWindow(Handle) / 96.0);
        var isMaximized = placed.showCmd == SW_SHOWMAXIMIZED || (placed.showCmd == SW_SHOWMINIMIZED && (placed.flags & WPF_RESTORETOMAXIMIZED) != 0);
        return (placed.left + left, placed.top + top, (placed.right - placed.left) / scale, (placed.bottom - placed.top) / scale, isMaximized);
    }

    private const int SW_SHOWMINIMIZED = 2, SW_SHOWMAXIMIZED = 3, WPF_RESTORETOMAXIMIZED = 2;

    [StructLayout(LayoutKind.Sequential)]
    private struct WINDOWPLACEMENT
    {
        public int length, flags, showCmd, minX, minY, maxX, maxY, left, top, right, bottom;
    }

    [DllImport("user32.dll")]
    private static extern bool GetWindowPlacement(nint hwnd, ref WINDOWPLACEMENT placement);
}
