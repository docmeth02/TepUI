using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Input;
using VirtualKey = Windows.System.VirtualKey;

namespace TepWinUI.Host;

public sealed partial class TepWinUIRenderer
{
    /// <summary>Whether someone has pressed a key or the mouse in the window.</summary>
    private bool _isWindowUsed;

    /// <summary>
    /// WinUI focuses the first control of a new window as if someone had come to it with the keyboard, with the
    /// thick frame. The focus stays there, and the frame shows from the first key on. A dialog that is open from the
    /// start needs this of its own, as it isn't in the window's content.
    /// </summary>
    internal void HideFocusFrameUntilUsed(UIElement content)
    {
        if (_isWindowUsed) return;
        PointerEventHandler? press = null;
        press = (_, _) => Stop();
        content.PreviewKeyDown += OnKey;
        content.AddHandler(UIElement.PointerPressedEvent, press, handledEventsToo: true);
        content.GotFocus += OnGotFocus;

        void OnGotFocus(object sender, RoutedEventArgs e)
        {
            if (_isWindowUsed)
            {
                Stop();
            }
            // Not Programmatic: WinUI makes that Keyboard again unless a pointer was used last.
            else if (e.OriginalSource is UIElement { FocusState: FocusState.Keyboard, UseSystemFocusVisuals: true } first)
            {
                first.Focus(FocusState.Pointer);
            }
        }
        void OnKey(object sender, KeyRoutedEventArgs e)
        {
            if (e.Key is VirtualKey.Shift or VirtualKey.Control or VirtualKey.Menu or VirtualKey.LeftWindows or VirtualKey.RightWindows) return;
            var isFirst = !_isWindowUsed;
            Stop();
            if (isFirst && FocusManager.GetFocusedElement(content.XamlRoot) is UIElement { FocusState: FocusState.Pointer } first) first.Focus(FocusState.Keyboard);
        }
        void Stop()
        {
            _isWindowUsed = true;
            content.PreviewKeyDown -= OnKey;
            content.RemoveHandler(UIElement.PointerPressedEvent, press);
            content.GotFocus -= OnGotFocus;
        }
    }
}
