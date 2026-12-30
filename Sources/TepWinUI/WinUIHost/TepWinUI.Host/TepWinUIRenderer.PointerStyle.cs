using System.Runtime.CompilerServices;
using System.Runtime.InteropServices;
using Microsoft.UI.Input;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Media;
using TepWinUI.Core;

namespace TepWinUI.Host;

// .pointerStyle, .pointerVisibility(.hidden) and NSCursor: how the mouse's pointer looks over a view.
public sealed partial class TepWinUIRenderer
{
    private readonly HashSet<ulong> _pointerStyles = new();
    private static readonly Dictionary<string, InputCursor?> Cursors = new();

    private void SyncPointerStyle(UIElement view, TepWinUIWidgetNode node)
    {
        if (node.PointerStyle is not { } style)
        {
            // Only what was set here: some controls have a pointer of their own.
            if (_pointerStyles.Remove(node.Handle)) SetProtectedCursor(view, null);
            return;
        }
        _pointerStyles.Add(node.Handle);
        if (!Cursors.TryGetValue(style, out var cursor)) Cursors[style] = cursor = MakeCursor(style);
        SetProtectedCursor(view, cursor);
        TakePointerEverywhere(view);
    }

    /// <summary>Hit testing needs a background; a transparent one changes nothing visible. An update can have taken it away.</summary>
    private static void TakePointerEverywhere(UIElement element)
    {
        switch (element)
        {
            case Panel { Background: null } panel: panel.Background = new SolidColorBrush(Microsoft.UI.Colors.Transparent); break;
            case Border { Background: null } border: border.Background = new SolidColorBrush(Microsoft.UI.Colors.Transparent); break;
        }
    }

    /// <summary>Windows has no pointers for zooming, and none for a hand that holds something: there it shows the one for moving.</summary>
    private static InputCursor? MakeCursor(string style) => style switch
    {
        "none" => MakeEmptyCursor(),
        "link" => InputSystemCursor.Create(InputSystemCursorShape.Hand),
        "horizontalText" or "verticalText" => InputSystemCursor.Create(InputSystemCursorShape.IBeam),
        "grabIdle" or "grabActive" => InputSystemCursor.Create(InputSystemCursorShape.SizeAll),
        "rowResize" => InputSystemCursor.Create(InputSystemCursorShape.SizeNorthSouth),
        "columnResize" => InputSystemCursor.Create(InputSystemCursorShape.SizeWestEast),
        "frameResize" => InputSystemCursor.Create(InputSystemCursorShape.SizeNorthwestSoutheast),
        "rectSelection" => InputSystemCursor.Create(InputSystemCursorShape.Cross),
        _ => InputSystemCursor.Create(InputSystemCursorShape.Arrow),
    };

    /// <summary>WinUI has no way to hide the pointer but one with nothing drawn on it.</summary>
    private static unsafe InputCursor? MakeEmptyCursor()
    {
        const int size = 32;
        var and = new byte[size * size / 8];
        Array.Fill(and, (byte)0xFF);
        var handle = CreateCursor(0, 0, 0, size, size, and, new byte[and.Length]);
        if (handle == 0) return null;
        using var factory = WinRT.ActivationFactory.Get("Microsoft.UI.Input.InputCursor");
        var iid = new Guid("ac6f5065-90c4-46ce-beb7-05e138e54117"); // IInputCursorStaticsInterop
        if (Marshal.QueryInterface(factory.ThisPtr, in iid, out var statics) < 0) return null;
        try
        {
            // After the three functions of IUnknown and the three of IInspectable.
            var create = (delegate* unmanaged[Stdcall]<nint, nint, nint*, int>)(*(void***)statics)[6];
            nint made = 0;
            if (create(statics, handle, &made) < 0 || made == 0) return null;
            try { return InputCursor.FromAbi(made); }
            finally { Marshal.Release(made); }
        }
        finally { Marshal.Release(statics); }
    }

    // WinUI lets only an element's own class say this.
    [UnsafeAccessor(UnsafeAccessorKind.Method, Name = "set_ProtectedCursor")]
    private static extern void SetProtectedCursor(UIElement element, InputCursor? cursor);

    [DllImport("user32.dll")]
    private static extern nint CreateCursor(nint instance, int hotX, int hotY, int width, int height, byte[] and, byte[] xor);
}
